//! The world that features are placed in for docs/oracle/features.md and features2.md. Horizon's own decoration
//! world is private, so this one answers the same questions with the same public tables and Horizon's own
//! `TerrainRegion`, and keeps the changed blocks and the effects. `features.rs` compares it with
//! `GeneratorWorker::decorate` on whole chunks before anything made with it is saved.
use horizon_core::{
    biome::obfuscate_seed,
    geometry::{Axis, Direction, VoxelShape},
    nbt::{Compound, Tag},
    position::{BlockPos, ChunkPos},
    random::{LegacyRandom, PositionalRandom, RandomSource, XoroshiroRandom},
};
use horizon_world::{
    block_collision::{BlockCollisionRegistry, DynamicCollisionWorld, ShulkerCollisionState},
    block_properties::BlockPropertiesRegistry,
    block_support::{BlockSupportRegistry, SupportType},
    block_survival::{BlockSurvivalRegistry, SurvivalDefinitions, SurvivalRule, SurvivalWorld},
    collision::CachedCollisionRegistry,
    dynamic_support::DynamicSupportWorld,
    fluid::{FluidKind, FluidState},
    heightmap::HeightmapType,
    level::{Behaviours, BlockEntityNeighbors, BlockId, LevelAccess, Ticks},
    registry::{BlockRegistry, BlockStateId, BlockTableFile},
    worldgen::{
        anchor::WorldGenerationContext,
        biome::BiomeId,
        biome_chunk::{BiomeChunk, BiomeRegion},
        biome_temperature::BiomeTemperature,
        block_feature::FeatureBlockBindings,
        decoration::DecorationWorld,
        feature::{FeatureBlocks, FeatureWorld},
        feature_region::TerrainRegion,
        feature_sort::FeatureIdentity,
        generator::{GenBlockStates, GeneratorData},
        live::LiveFeatures,
        placement::{LayerBlock, PlacementContext, PlacementQueryError},
        tags::TagDefinitions,
        terrain::TerrainChunk,
        write_zone::GenerationWriteZone,
    },
};
use serde_json::Value;
use std::{
    collections::{BTreeMap, BTreeSet, HashMap},
    path::Path,
    sync::Arc,
};

pub type Chunk = TerrainChunk<'static, GenBlockStates>;
type Query<T> = Result<T, PlacementQueryError>;
type Texts = BTreeMap<String, String>;

pub struct Tables {
    pub registry: &'static BlockRegistry,
    pub data: Arc<GeneratorData>,
    pub live: LiveFeatures,
    pub blocks: FeatureBlocks,
    behaviours: Behaviours,
    properties: BlockPropertiesRegistry<'static>,
    support: Arc<BlockSupportRegistry<'static>>,
    collision: Arc<BlockCollisionRegistry<'static>>,
    survival: BlockSurvivalRegistry<'static>,
    bindings: FeatureBlockBindings<'static>,
    /// Blocks whose write marks their own position, or the one above, for postprocessing.
    mark_self: Vec<BlockStateId>,
    mark_above: Vec<BlockStateId>,
}

pub fn json(path: &Path) -> Value {
    serde_json::from_str(&std::fs::read_to_string(path).unwrap()).unwrap()
}
fn tags(path: &Path, known: impl Fn(&str) -> bool) -> BTreeMap<String, Vec<String>> {
    let mut all = TagDefinitions::default();
    let raw: Texts = serde_json::from_value(json(path)).unwrap();
    for (tag, text) in &raw {
        all.apply_json(tag, "vanilla", text).unwrap();
    }
    all.build(|id, _| known(id).then(|| id.to_owned())).ok().expect("tags").tags
}
/// The names of `survival-rules.json`, as `generator_blocks::rule` reads them.
fn rule(value: &Value) -> SurvivalRule {
    use SurvivalRule::*;
    let Some(name) = value.as_str() else {
        return GrowingPlantFamily {
            head: value["head"].as_str().unwrap().into(),
            body: value["body"].as_str().unwrap().into(),
            direction: if value["direction"] == "up" { Direction::Up } else { Direction::Down },
            kelp: value["kelp"].as_bool().unwrap_or(false),
        };
    };
    if let Some(tag) = name.strip_prefix("TagBelow:") {
        return TagBelow(tag.to_owned());
    }
    macro_rules! plain {
        ($($rule:ident)*) => { $(if name == stringify!($rule) { return $rule; })* };
    }
    plain!(CactusFlower Seagrass BubbleColumn RedstoneWire DoublePlant Door BigDripleaf BigDripleafStem Farmland Cocoa
        Crop GrowingPlant MangrovePropagule Speleothem Scaffolding PistonHead ChorusPlant ChorusFlower PitcherCrop
        Multiface Vine HangingMoss SnowLayer SeaPickle Fire Cactus Path Mushroom Bell SugarCane LilyPad Frogspawn
        SporeBlossom SmallDripleaf TallSeagrass Always SolidBelow SolidBehind NonAirBelow MossCarpet CenterBelow
        Lantern FullAbove FullBehind RigidOrCenterBelow RigidBelow FullBelow CenterAbove FaceAttached SupportsBamboo);
    panic!("unknown survival rule {name}")
}

impl Tables {
    pub fn load(root: &str) -> &'static Self {
        let root = Path::new(root);
        let dir = root.join("worldgen");
        let facts = std::fs::File::open(root.join("facts.json")).unwrap();
        let registry: &'static BlockRegistry = Box::leak(Box::new(BlockRegistry::from_facts_json(facts).unwrap()));
        let data = GeneratorData::load(&dir, registry).unwrap();
        let live = LiveFeatures::new(&data).unwrap().expect("feature resources");
        let behaviours = Behaviours::load(registry, root).unwrap();
        let block_tags = tags(&dir.join("block_tags.json"), |id| registry.default_state(id).is_some());
        let fluid_tags = tags(&dir.join("fluid_tags.json"), |_| true);
        let blocks = dir.join("blocks");
        let open = |name: &str| BlockTableFile::open(&blocks.join(name), registry).unwrap();
        let collisions =
            CachedCollisionRegistry::from_table(open("cached-collision.nbt").table("collision").unwrap()).unwrap();
        let properties =
            BlockPropertiesRegistry::from_table(open("block-properties.nbt").table("block property").unwrap(), &collisions)
                .unwrap();
        let support =
            Arc::new(BlockSupportRegistry::from_table(open("cached-support.nbt").table("support").unwrap()).unwrap());
        let collision = Arc::new(BlockCollisionRegistry::new(Arc::new(collisions)).unwrap());
        let extra = json(&blocks.join("survival-extra-definitions.json"));
        let rules: BTreeMap<String, Value> = serde_json::from_value(json(&blocks.join("survival-rules.json"))).unwrap();
        let definitions = SurvivalDefinitions {
            rules: rules.iter().map(|(name, value)| (name.clone(), rule(value))).collect(),
            ignition_odds: serde_json::from_value(extra["ignition_odds"].clone()).unwrap(),
            fence_gates: serde_json::from_value(extra["fence_gates"].clone()).unwrap(),
        };
        let survival = BlockSurvivalRegistry::new(
            registry,
            &properties,
            support.clone(),
            collision.clone(),
            &definitions,
            &block_tags,
            &fluid_tags,
            behaviours.states_asking_their_ground(),
        )
        .unwrap();
        let bindings = FeatureBlockBindings::with_tags(registry, BTreeSet::new(), &block_tags)
            .and_then(|b| b.with_fluid_tags(&fluid_tags))
            .unwrap();
        let states = |names: [&str; 2]| names.iter().map(|n| registry.default_state(n).unwrap()).collect();
        Box::leak(Box::new(Self {
            registry,
            live,
            blocks: FeatureBlocks::from_registry(registry).unwrap(),
            behaviours,
            properties,
            support,
            collision,
            survival,
            bindings,
            mark_self: states(["minecraft:brown_mushroom", "minecraft:red_mushroom"]),
            mark_above: states(["minecraft:soul_sand", "minecraft:magma_block"]),
            data,
        }))
    }
    pub fn name(&self, state: BlockStateId) -> &str {
        &self.registry.state(state).unwrap().name
    }
}

pub enum Biomes {
    One(BiomeId),
    Region(BiomeRegion<BiomeId>),
}
impl Biomes {
    pub fn region(chunks: Vec<BiomeChunk<BiomeId>>, seed: i64) -> Self {
        Self::Region(BiomeRegion::new(chunks, obfuscate_seed(seed)).unwrap())
    }
}

/// kind, x, y, z, a, b
pub type Effect = [i64; 6];
/// Per biome the placed features of its generation settings.
pub type Allowed = Arc<Vec<BTreeSet<u32>>>;

/// The level's own random, which is not the features': the sides of a pale moss carpet draw from it. As Horizon's
/// `region_random_at`: the nether and the end have the legacy one.
enum LevelRandom {
    New(XoroshiroRandom),
    Legacy(LegacyRandom),
}
impl LevelRandom {
    fn new(seed: i64, legacy: bool, center: ChunkPos) -> Self {
        fn start<R: RandomSource>(mut random: R, center: ChunkPos) -> R {
            let region = random.fork_positional().from_hash_of("minecraft:worldgen_region_random").fork_positional();
            region.at(BlockPos::new(center.x << 4, 0, center.z << 4))
        }
        if legacy {
            Self::Legacy(start(LegacyRandom::new(seed), center))
        } else {
            Self::New(start(XoroshiroRandom::new(seed), center))
        }
    }
}

pub struct World {
    t: &'static Tables,
    level_random: LevelRandom,
    /// World seed, whether the dimension has the legacy random, and the decorated chunk.
    level: (i64, bool, ChunkPos),
    pub region: TerrainRegion<'static, GenBlockStates>,
    biomes: Biomes,
    allowed: Allowed,
    zone: GenerationWriteZone,
    /// Lowest and one past the highest Y.
    build: (i32, i32),
    temperatures: BTreeMap<BiomeId, BiomeTemperature>,
    /// Every written position with the block it had before.
    pub old: HashMap<[i32; 3], BlockStateId>,
    pub effects: Vec<Effect>,
    pub block_entities: BTreeSet<[i32; 3]>,
}

fn failed(e: impl std::fmt::Display) -> PlacementQueryError {
    PlacementQueryError::Failed(e.to_string())
}
fn step(p: [i32; 3], direction: Direction) -> [i32; 3] {
    let n = direction.normal();
    [p[0] + n[0], p[1] + n[1], p[2] + n[2]]
}
fn at([x, y, z]: [i32; 3]) -> BlockPos {
    BlockPos::new(x, y, z)
}
fn text(nbt: &Compound, key: &str) -> String {
    match nbt.get(&key.into()) {
        Some(Tag::String(s)) => s.to_string_lossy().to_string(),
        _ => String::new(),
    }
}
fn loot(table: &str) -> i64 {
    let known = ["minecraft:chests/simple_dungeon", "minecraft:chests/spawn_bonus_chest", "minecraft:archaeology/desert_well"];
    known.iter().position(|k| *k == table).map_or(-1, |i| i as i64)
}

impl World {
    #[allow(clippy::too_many_arguments)]
    pub fn new(
        t: &'static Tables,
        chunks: Vec<Chunk>,
        generation: WorldGenerationContext,
        biomes: Biomes,
        allowed: Allowed,
        seed: i64,
        dimension: &str,
        center: ChunkPos,
    ) -> Self {
        let build = (chunks[0].min_y(), chunks[0].min_y() + chunks[0].height());
        let region = TerrainRegion::new(chunks, generation).and_then(|r| r.with_block_bindings(&t.bindings)).unwrap();
        let level = (seed, dimension != "minecraft:overworld", center);
        Self {
            t,
            level_random: LevelRandom::new(level.0, level.1, level.2),
            level,
            region: region.with_world_seed(seed).with_dimension(dimension),
            biomes,
            allowed,
            zone: GenerationWriteZone::new(center, 1),
            build,
            temperatures: BTreeMap::new(),
            old: HashMap::new(),
            effects: Vec::new(),
            block_entities: BTreeSet::new(),
        }
    }
    /// The level's random as at the start of a decoration.
    pub fn restart_level_random(&mut self) {
        self.level_random = LevelRandom::new(self.level.0, self.level.1, self.level.2);
    }
    fn effect(&mut self, kind: i64, [x, y, z]: [i32; 3], a: i64, b: i64) {
        self.effects.push([kind, x.into(), y.into(), z.into(), a, b]);
    }
    fn note(&mut self, p: [i32; 3]) -> Query<BlockStateId> {
        let old = self.region.block(p)?;
        self.old.entry(p).or_insert(old);
        Ok(old)
    }
    fn is_named(&self, p: [i32; 3], name: &str) -> Query<bool> {
        Ok(self.t.name(self.region.block(p)?) == name)
    }
    fn shape_update(
        &mut self,
        state: BlockStateId,
        p: [i32; 3],
        direction: Direction,
        neighbor_pos: [i32; 3],
        neighbor: BlockStateId,
    ) -> Query<BlockStateId> {
        let mut ticks = Ticks::new(0);
        let center = at(p).chunk();
        for dz in -1..=1 {
            for dx in -1..=1 {
                let _ = ticks.add_empty_chunk(ChunkPos::new(center.x + dx, center.z + dz));
            }
        }
        let t = self.t;
        let mut level = ShapeLevel { world: self, random: LegacyRandom::new(0) };
        let updated =
            t.behaviours.update_shape(&mut level, &mut ticks, state, at(p), direction, at(neighbor_pos), neighbor);
        // Blocks and fluids share one counter: the order the update asked in.
        let mut asked: Vec<_> = ticks.blocks.all_queued().map(|tick| (tick.sub_tick_order, false, tick)).collect();
        asked.extend(ticks.fluids.all_queued().map(|tick| (tick.sub_tick_order, true, tick)));
        asked.sort_by_key(|a| a.0);
        for (_, fluid, tick) in asked {
            let (p, delay) = ([tick.pos.x, tick.pos.y, tick.pos.z], tick.trigger_tick as i32);
            if fluid {
                if let Some(fluid) = FluidKind::from_tick_id(tick.kind.0) {
                    self.schedule_fluid_tick(p, fluid, delay)?;
                }
            } else {
                let state = t.behaviours.table.default_state(BlockId(tick.kind.0 as u16));
                self.schedule_block_tick(p, state, delay)?;
            }
        }
        Ok(updated)
    }
    fn updated_shape(
        &mut self,
        (state, p): (BlockStateId, [i32; 3]),
        direction: Direction,
        (neighbor, neighbor_pos): (BlockStateId, [i32; 3]),
    ) -> Query<BlockStateId> {
        if let Some(ticks) = self.t.behaviours.quiet_shape_update(state, neighbor) {
            if ticks {
                self.schedule_block_tick(p, state, 1)?;
            }
            return Ok(state);
        }
        self.shape_update(state, p, direction, neighbor_pos, neighbor)
    }
}

/// What a block's own shape rule may read of the region.
struct ShapeLevel<'w> {
    world: &'w World,
    random: LegacyRandom,
}
impl BlockEntityNeighbors for ShapeLevel<'_> {}
impl LevelAccess for ShapeLevel<'_> {
    fn block_state(&self, p: BlockPos) -> BlockStateId {
        self.world.region.block([p.x, p.y, p.z]).unwrap_or(BlockStateId(0))
    }
    fn set_raw(&mut self, _: BlockPos, _: BlockStateId) -> Option<BlockStateId> {
        None
    }
    fn is_loaded(&self, p: BlockPos) -> bool {
        self.world.region.block([p.x, p.y, p.z]).is_ok()
    }
    fn min_y(&self) -> i32 {
        self.world.build.0
    }
    fn max_y(&self) -> i32 {
        self.world.build.1
    }
    fn random(&mut self) -> &mut LegacyRandom {
        &mut self.random
    }
    fn game_time(&self) -> i64 {
        0
    }
    fn sky_light(&self, _: BlockPos) -> i32 {
        0
    }
}

impl DecorationWorld for World {
    type Error = PlacementQueryError;
    fn min_section_y(&mut self) -> Query<i32> {
        Ok(self.build.0 >> 4)
    }
    fn chunk_biomes(&mut self, chunk: ChunkPos) -> Query<Vec<BiomeId>> {
        match &self.biomes {
            Biomes::One(id) => Ok(vec![*id]),
            Biomes::Region(region) => region.present_in_chunk(chunk).map_err(failed),
        }
    }
    fn set_currently_generating(&mut self, _: Option<FeatureIdentity>) -> Query<()> {
        Ok(())
    }
}
impl FeatureWorld for World {
    type Error = PlacementQueryError;
    fn block(&mut self, p: [i32; 3]) -> Query<BlockStateId> {
        Ok(self.region.block(p)?)
    }
    fn set_block(&mut self, p: [i32; 3], state: BlockStateId, flags: i32) -> Query<bool> {
        if !self.zone.contains_block(at(p)) {
            return Ok(false);
        }
        let old = self.note(p)?;
        self.region.set_block_worldgen(p, state)?;
        if self.t.name(old) != self.t.name(state) {
            self.block_entities.remove(&p);
        }
        if flags & 16 == 0 {
            if self.t.mark_self.contains(&state) {
                self.mark_postprocessing(p)?;
            } else if self.t.mark_above.contains(&state) {
                self.mark_postprocessing([p[0], p[1].wrapping_add(1), p[2]])?;
            }
        }
        Ok(true)
    }
}
impl DynamicSupportWorld for World {
    type Error = PlacementQueryError;
    fn shulker_is_closed(&mut self, _: [i32; 3]) -> Query<Option<bool>> {
        Ok(None)
    }
    fn moving_piston_shape(&mut self, _: [i32; 3]) -> Query<Option<VoxelShape>> {
        Ok(None)
    }
}
impl DynamicCollisionWorld for World {
    fn shulker_collision_state(&mut self, _: [i32; 3]) -> Query<Option<ShulkerCollisionState>> {
        Ok(None)
    }
}
impl SurvivalWorld for World {
    fn fluid_state(&mut self, p: [i32; 3]) -> Query<FluidState> {
        PlacementContext::fluid_state(&mut self.region, p)
    }
    fn raw_brightness(&mut self, _: [i32; 3], _: i32) -> Query<i32> {
        Ok(0)
    }
    fn block_state(&mut self, p: [i32; 3]) -> Query<BlockStateId> {
        Ok(self.region.block(p)?)
    }
}
impl PlacementContext for World {
    fn block_registry(&self) -> Option<&BlockRegistry> {
        Some(self.t.registry)
    }
    fn generation(&self) -> WorldGenerationContext {
        self.region.generation()
    }
    fn min_y(&mut self) -> Query<i32> {
        self.region.min_y()
    }
    fn max_y(&mut self) -> Query<i32> {
        self.region.max_y()
    }
    fn height(&mut self, kind: HeightmapType, x: i32, z: i32) -> Query<i32> {
        self.region.height(kind, x, z)
    }
    fn sea_level(&mut self) -> Query<i32> {
        self.region.sea_level()
    }
    fn world_seed(&mut self) -> Query<i64> {
        self.region.world_seed()
    }
    fn dimension(&mut self) -> Query<&str> {
        self.region.dimension()
    }
    fn block_state(&mut self, p: [i32; 3]) -> Query<BlockStateId> {
        Ok(self.region.block(p)?)
    }
    fn block_matches_tag(&mut self, p: [i32; 3], tag: &str) -> Query<bool> {
        self.region.block_matches_tag(p, tag)
    }
    fn fluid_state(&mut self, p: [i32; 3]) -> Query<FluidState> {
        PlacementContext::fluid_state(&mut self.region, p)
    }
    fn water_at(&mut self, p: [i32; 3]) -> Query<bool> {
        self.region.water_at(p)
    }
    fn layer_block(&mut self, p: [i32; 3]) -> Query<LayerBlock> {
        self.region.layer_block(p)
    }
    fn block_brightness(&mut self, _: [i32; 3]) -> Query<i32> {
        Ok(0)
    }
    fn unobstructed_block(&mut self, _: [i32; 3]) -> Query<bool> {
        Ok(true)
    }
    fn next_world_boolean(&mut self) -> Query<bool> {
        Ok(match &mut self.level_random {
            LevelRandom::New(r) => r.next_boolean(),
            LevelRandom::Legacy(r) => r.next_boolean(),
        })
    }
    fn next_world_float(&mut self) -> Query<f32> {
        Ok(match &mut self.level_random {
            LevelRandom::New(r) => r.next_float(),
            LevelRandom::Legacy(r) => r.next_float(),
        })
    }
    fn next_world_int(&mut self, bound: i32) -> Query<i32> {
        let drawn = match &mut self.level_random {
            LevelRandom::New(r) => r.next_int_bound(bound),
            LevelRandom::Legacy(r) => r.next_int_bound(bound),
        };
        Ok(drawn.unwrap_or(0))
    }

    fn state_collision_empty(&mut self, state: BlockStateId, p: [i32; 3]) -> Query<bool> {
        let t = self.t;
        t.collision.collision_shape(self, state, p).map(|shape| shape.is_empty()).map_err(failed)
    }
    fn collision_full_block(&mut self, state: BlockStateId, p: [i32; 3]) -> Query<bool> {
        let t = self.t;
        let shape = t.collision.collision_shape(self, state, p).map_err(failed)?;
        let [nx, ny, nz] = shape.sizes();
        Ok(!shape.is_empty()
            && [Axis::X, Axis::Y, Axis::Z].into_iter().all(|a| shape.min(a) == 0.0 && shape.max(a) == 1.0)
            && (0..nx).all(|x| (0..ny).all(|y| (0..nz).all(|z| shape.is_full(x as i32, y as i32, z as i32)))))
    }
    fn can_occlude(&mut self, state: BlockStateId) -> Query<bool> {
        Ok(self.t.properties.definition(self.t.name(state)).is_some_and(|d| d.can_occlude))
    }
    fn attachment_at(&mut self, p: [i32; 3], direction: Direction) -> Query<bool> {
        let t = self.t;
        t.survival.can_attach_to(self, p, direction).map_err(failed)
    }
    fn block_survives(&mut self, state: BlockStateId, p: [i32; 3]) -> Query<bool> {
        let t = self.t;
        t.survival.can_survive(self, state, p).map_err(failed)
    }
    fn face_sturdy(&mut self, p: [i32; 3], direction: Direction) -> Query<bool> {
        let state = self.region.block(p)?;
        self.state_face_sturdy(state, p, direction)
    }
    fn state_face_sturdy(&mut self, state: BlockStateId, p: [i32; 3], direction: Direction) -> Query<bool> {
        let t = self.t;
        t.support.is_face_sturdy(self, state, p, direction, SupportType::Full).map_err(failed)
    }
    fn center_sturdy(&mut self, p: [i32; 3], direction: Direction) -> Query<bool> {
        let (t, state) = (self.t, self.region.block(p)?);
        t.support.is_face_sturdy(self, state, p, direction, SupportType::Center).map_err(failed)
    }

    fn update_shape_at_face(&mut self, p: [i32; 3], direction: Direction, flags: i32) -> Query<()> {
        let next = step(p, direction);
        let (state, neighbor) = (self.region.block(p)?, self.region.block(next)?);
        let new = self.updated_shape((state, p), direction, (neighbor, next))?;
        if new != state {
            self.set_block(p, new, flags & !1)?;
        }
        let new_neighbor = self.updated_shape((neighbor, next), direction.opposite(), (new, p))?;
        if new_neighbor != neighbor {
            self.set_block(next, new_neighbor, flags & !1)?;
        }
        Ok(())
    }
    fn update_from_neighbour_shapes(&mut self, p: [i32; 3], flags: i32) -> Query<()> {
        use Direction::*;
        let state = self.region.block(p)?;
        let mut new = state;
        for direction in [West, East, North, South, Down, Up] {
            let next = step(p, direction);
            let neighbor = self.region.block(next)?;
            new = self.shape_update(new, p, direction, next, neighbor)?;
        }
        if new != state {
            self.set_block(p, new, flags)?;
        }
        Ok(())
    }

    fn ensure_can_write(&mut self, p: [i32; 3]) -> Query<bool> {
        Ok(self.zone.contains_block(at(p)))
    }
    fn set_chunk_block(&mut self, p: [i32; 3], state: BlockStateId) -> Query<()> {
        self.note(p)?;
        self.region.set_block_worldgen(p, state)?;
        Ok(())
    }
    /// The section only, no heightmaps. The faster ways to write rows and runs are left to the trait's defaults.
    fn set_section_block(&mut self, p: [i32; 3], state: BlockStateId) -> Query<()> {
        self.note(p)?;
        let chunk = self.region.chunk_mut(p[0] >> 4, p[2] >> 4)?;
        chunk.set_block_raw(p[0], p[1], p[2], state).map_err(|e| failed(format!("{e:?}")))?;
        Ok(())
    }
    fn destroy_block_without_entity(&mut self, p: [i32; 3], _drop: bool) -> Query<bool> {
        let name = self.t.name(self.region.block(p)?);
        if matches!(name, "minecraft:air" | "minecraft:cave_air" | "minecraft:void_air") {
            return Ok(false);
        }
        let air = self.t.registry.default_state("minecraft:air").unwrap();
        self.set_block(p, air, 3)
    }

    fn biome_should_freeze(&mut self, biome: BiomeId, p: [i32; 3], require_edge: bool) -> Query<bool> {
        let t = self.t;
        let weather = t.live.biome_weather().ok_or(PlacementQueryError::Unavailable)?;
        let mut temperature = self.temperature(biome);
        let result = weather.should_freeze(self, &mut temperature, p, require_edge);
        self.temperatures.insert(biome, temperature);
        result
    }
    fn biome_should_snow(&mut self, biome: BiomeId, p: [i32; 3]) -> Query<bool> {
        let t = self.t;
        let weather = t.live.biome_weather().ok_or(PlacementQueryError::Unavailable)?;
        let mut temperature = self.temperature(biome);
        let result = weather.should_snow(self, &mut temperature, p);
        self.temperatures.insert(biome, temperature);
        result
    }
    fn noise_biome_is(&mut self, quart: [i32; 3], id: &str) -> Query<bool> {
        let biome = match &self.biomes {
            Biomes::One(id) => *id,
            Biomes::Region(region) => *region.noise_biome(quart).map_err(failed)?,
        };
        Ok(self.t.data.biome_name(biome) == id)
    }
    fn biome_identity(&mut self, p: [i32; 3]) -> Query<BiomeId> {
        match &self.biomes {
            Biomes::One(id) => Ok(*id),
            Biomes::Region(region) => {
                let y = p[1].clamp(self.build.0, self.build.1 - 1);
                region.biome(BlockPos::new(p[0], y, p[2])).copied().map_err(failed)
            }
        }
    }
    fn biome_name(&self, biome: BiomeId) -> Option<&str> {
        Some(self.t.data.biome_name(biome))
    }
    fn biome_allows_feature(&mut self, p: [i32; 3], feature: FeatureIdentity) -> Query<bool> {
        let biome = self.biome_identity(p)?;
        Ok(self.allowed.get(biome.0 as usize).is_some_and(|all| all.contains(&feature.0)))
    }

    fn schedule_block_tick(&mut self, p: [i32; 3], block: BlockStateId, delay: i32) -> Query<()> {
        self.region.schedule_block_tick(p, block, delay)?;
        self.effect(1, p, delay.into(), 0);
        Ok(())
    }
    fn schedule_fluid_tick(&mut self, p: [i32; 3], fluid: FluidKind, delay: i32) -> Query<()> {
        self.region.schedule_fluid_tick(p, fluid, delay)?;
        let lava = matches!(fluid, FluidKind::Lava | FluidKind::FlowingLava);
        self.effect(2, p, delay.into(), lava.into());
        Ok(())
    }
    fn mark_postprocessing(&mut self, p: [i32; 3]) -> Query<()> {
        self.region.mark_postprocessing(p)?;
        self.effect(3, p, 0, 0);
        Ok(())
    }
    fn set_block_entity_loot_table(&mut self, p: [i32; 3], table: &str, random: &mut impl RandomSource) -> Query<()> {
        let name = self.t.name(self.region.block(p)?);
        let short = name.strip_prefix("minecraft:").unwrap_or(name);
        let container = short.ends_with("shulker_box")
            || matches!(short, "chest" | "trapped_chest" | "barrel" | "dispenser" | "dropper" | "hopper" | "crafter")
            || short == "decorated_pot";
        if container {
            let seed = random.next_long();
            self.block_entities.insert(p);
            self.effect(4, p, seed, loot(table));
        }
        Ok(())
    }
    fn set_block_entity(&mut self, p: [i32; 3], nbt: Compound) -> Query<()> {
        self.block_entities.insert(p);
        let table = text(&nbt, "LootTable");
        if table.is_empty() {
            self.effect(9, p, 0, 0);
        } else {
            let seed = match nbt.get(&"LootTableSeed".into()) {
                Some(Tag::Long(seed)) => *seed,
                _ => 0,
            };
            self.effect(4, p, seed, loot(&table));
        }
        Ok(())
    }
    fn configure_spawner(&mut self, p: [i32; 3], entity: &str) -> Query<()> {
        if self.is_named(p, "minecraft:spawner")? {
            let known = ["minecraft:skeleton", "minecraft:zombie", "minecraft:spider"];
            self.block_entities.insert(p);
            self.effect(5, p, known.iter().position(|k| *k == entity).map_or(-1, |i| i as i64), 0);
        }
        Ok(())
    }
    fn configure_end_gateway(&mut self, p: [i32; 3], exit: [i32; 3], exact: bool) -> Query<()> {
        if self.is_named(p, "minecraft:end_gateway")? {
            let pair = |low: i32, high: i32| i64::from(low as u32) | i64::from(high) << 32;
            self.block_entities.insert(p);
            self.effect(6, p, pair(exit[0], exit[2]), pair(exit[1], exact.into()));
        }
        Ok(())
    }
    fn spawn_end_crystal(&mut self, p: [f64; 3], yaw: f32, _beam: Option<[i32; 3]>, invulnerable: bool) -> Query<()> {
        self.effect(7, p.map(|v| v.floor() as i32), yaw.to_bits().into(), invulnerable.into());
        Ok(())
    }
    fn store_beehive_occupants(&mut self, p: [i32; 3], ticks_in_hive: &[i32]) -> Query<()> {
        if self.is_named(p, "minecraft:bee_nest")? || self.is_named(p, "minecraft:beehive")? {
            self.block_entities.insert(p);
            for (i, ticks) in ticks_in_hive.iter().enumerate() {
                self.effect(8, p, i as i64, (*ticks).into());
            }
        }
        Ok(())
    }
}
impl World {
    fn temperature(&mut self, biome: BiomeId) -> BiomeTemperature {
        let t = self.t;
        let known = self.temperatures.remove(&biome);
        known.unwrap_or_else(|| BiomeTemperature::new(t.live.biome_temperature(biome).expect("a biome of the registry")))
    }
}
