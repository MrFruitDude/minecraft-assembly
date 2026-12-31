//! A mob world on synthetic terrain: the setup of Horizon's path_ai_bench example.
use horizon_client::{
    assets::Assets,
    biome::Biomes,
    blocks::BlockFacts,
    chunk::Chunk,
    collisions,
    items::Items,
    mobs::{MobData, MobTypes, MobWorld, PlayerView, Seen, TargetInfo},
    motion::MotionResources,
    world::World,
};
use horizon_core::geometry::{Aabb, Vec3};
use horizon_world::{
    block_collision::BlockCollisionRegistry,
    native_load_context::{LoopContext, LoopSide},
    registry::{BlockRegistry, BlockStateId},
    suffocation::SuffocationRegistry,
};
use std::{collections::HashMap, path::Path, sync::Arc};

pub struct Resources {
    pub assets: Assets,
    pub registry: &'static BlockRegistry,
    pub facts: BlockFacts,
    pub motion: MotionResources,
    pub data: MobData,
    pub types: MobTypes,
    pub biomes: Biomes,
    pub items: Items,
    pub collision: Arc<BlockCollisionRegistry<'static>>,
    pub suffocation: SuffocationRegistry<'static>,
    pub context: Arc<LoopContext>,
    lid_openers: HashMap<(i32, i32, i32), i32>,
    stands: [(u32, TargetInfo); 0],
}

impl Resources {
    pub fn load(root: &str) -> Self {
        let root = Path::new(root);
        let assets = Assets::load(root).unwrap();
        let registry = assets.registry;
        let facts = BlockFacts::load(root, registry).unwrap();
        let motion = MotionResources::load(root, &assets).unwrap();
        let source = horizon_assets::resource_source::ResourceRoot::directory(root.to_path_buf());
        let defaults = horizon_world::item_defaults::read(root).unwrap();
        let none = horizon_world::loot::PackOverlay::NONE;
        let collision = Arc::new(collisions::load(root, registry).unwrap());
        Self {
            data: MobData::load(&source, &facts),
            types: MobTypes::load(root).unwrap(),
            biomes: Biomes::load(&source).unwrap(),
            items: Items::load(root, registry, &facts, &none, &defaults).unwrap(),
            suffocation: horizon_client::mobs::suffocation::bind(
                collision.clone(),
                &motion.causes_suffocation,
            )
            .unwrap(),
            context: crate::test_resources::loop_context(LoopSide::Server),
            lid_openers: HashMap::new(),
            stands: [],
            registry,
            facts,
            motion,
            collision,
            assets,
        }
    }

    /// The state `name` or `name[key=value,...]`: the given properties, defaults for the rest.
    pub fn state(&self, text: &str) -> BlockStateId {
        let (name, given) = text.split_once('[').unwrap_or((text, ""));
        let name = format!("minecraft:{name}");
        let default = self.registry.default_state(&name).unwrap();
        let mut want = self.registry.state(default).unwrap().properties.clone();
        for pair in given.trim_end_matches(']').split(',').filter(|p| !p.is_empty()) {
            let (k, v) = pair.split_once('=').unwrap();
            *want.get_mut(k).unwrap() = v.into();
        }
        (0..self.registry.len() as u32)
            .map(BlockStateId)
            .find(|id| {
                let s = self.registry.state(*id).unwrap();
                s.name == name && s.properties == want
            })
            .unwrap()
    }

    /// Loaded, empty chunks around the origin.
    pub fn empty(&self, chunks: std::ops::RangeInclusive<i32>) -> World {
        let mut world = World::new(self.registry.default_state("minecraft:air").unwrap(), 0);
        for x in chunks.clone() {
            for z in chunks.clone() {
                let mut chunk = Chunk::empty(x, z);
                chunk.lit = true;
                world.chunks.insert((x, z), Arc::new(chunk));
            }
        }
        world
    }

    pub fn view<'a>(
        &'a self,
        world: &'a World,
        player: Option<&PlayerView>,
        others: &'a [Seen],
        game_time: i64,
    ) -> MobWorld<'a> {
        MobWorld {
            mob_maps: horizon_client::neoforge_mob_maps::NeoForgeMobMaps::vanilla(),
            goal_host: None,
            teams: Default::default(),
            professions: horizon_client::mobs::villager::profession_table(),
            loop_context: &self.context,
            world,
            registry: self.registry,
            facts: &self.facts,
            fluid_tables: &self.motion.fluids,
            attributes: &self.motion.attributes,
            movement: &self.motion.blocks,
            climbing: &self.motion.climbing,
            collision: &self.collision,
            suffocation: &self.suffocation,
            data: &self.data,
            player: player.cloned(),
            player_identity: player.map(|p| (p.uuid, 9999)),
            player_selection: None,
            controlling_player_movement: None,
            nearest_player: player.map(|p| p.position),
            others,
            live_mobs: None,
            dragons: Vec::new(),
            armor_stands: &self.stands,
            leash_boats: &[],
            who_lookup: None,
            foreign: None,
            others_grid: None,
            others_index: None,
            passenger_objects: &[],
            others_villagers: None,
            village: None,
            species_slots: None,
            others_solid: None,
            solid_entities: &[],
            vehicles: None,
            daylight: true,
            monsters_burn: false,
            entity_tags: None,
            game_time,
            day_time: 6000,
            raining: false,
            thundering: false,
            level: horizon_core::LevelKey::OVERWORLD,
            block_tags: &self.items.block_tags,
            landing: &self.motion.landing,
            biomes: &self.biomes,
            behaviours: None,
            block_registries: None,
            enabled_features: None,
            api_level: None,
            mob_griefing: true,
            universal_anger: false,
            pvp: false,
            mob_drops: true,
            max_entity_cramming: 24,
            difficulty: horizon_client::mobs::spawning::LocalDifficulty::new(2, 6000, 0, 0.0),
            dimension_type: horizon_world::dimension_type::DimensionFacts::overworld(),
            world_seed: 0,
            sea_level: 63,
            items: Some(&self.items),
            lid_openers: &self.lid_openers,
            mod_effects: None,
            mob_hooks: None,
            asks_animal_tame: false,
            asks_living_destroy_block: false,
            asks_baby_spawn: false,
            asks_is_ladder: false,
            border: None,
            compact_tickets: None,
            section_writer: None,
        }
    }
}

/// A survival player standing at `position`.
pub fn player(position: Vec3) -> PlayerView {
    PlayerView {
        position,
        bounds: Aabb::new(
            Vec3::new(position.x - 0.3, position.y, position.z - 0.3),
            Vec3::new(position.x + 0.3, position.y + 1.8, position.z + 0.3),
        ),
        eye: [position.x, position.y + f64::from(1.62f32), position.z],
        alive: true,
        health: 20.0,
        invulnerable: false,
        entity_invulnerable: false,
        creative: false,
        sneaking: false,
        swimming: false,
        look: [0.0; 3],
        main_hand: None,
        off_hand: None,
        head: None,
        chest: None,
        legs: None,
        feet: None,
        armor_cover: 0.0,
        mob_visibility: Vec::new(),
        invisible: false,
        spectator: false,
        hidden: false,
        on_climbable: false,
        gold_armor: false,
        hurt_by: None,
        last_hurt: None,
        team: None,
        velocity: Vec3::ZERO,
        yaw: 0.0,
        sprinting: false,
        riding: false,
        hero: false,
        knockback_resistance: 0.0,
        effects: Vec::new(),
        uuid: [7, 8, 9, 10],
        allies: Default::default(),
        remote: false,
        sleeping: false,
        sleep_timer: 0,
        passenger: false,
        riding_vehicle: None,
        vehicle: None,
    }
}
