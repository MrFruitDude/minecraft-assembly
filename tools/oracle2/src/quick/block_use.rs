//! Blocks used by hand, tools, buckets and bone meal: Horizon's own block_update_fixture.rs with other modes.
//! Made by build/t_blocks/mkprobe.py; cases from tools/blk_cases.py (docs/oracle/blocks.md).
use horizon_core::{
    geometry::{Aabb, BlockHit, Direction, Vec3},
    position::{BlockPos, ChunkPos},
    random::{LegacyRandom, RandomSource},
};
use serde_json::Value;
use std::{
    collections::{BTreeMap, HashMap},
    fmt::Write as _,
    io::{BufRead, Write},
    path::Path,
};
use {
    horizon_core::dimension::Dimension,
    horizon_world::{
        level::{
            Behaviours, BucketContent, PlayerContext, EntityQuery, GameRules, LevelAccess, LevelEvent, Ticks,
            data::load_registry,
            removal::{PreRemove, drop_item_stack, pre_remove},
        },
        registry::BlockStateId,
    },
};

struct Cells {
    border: Option<horizon_world::level::portal_travel::BorderBounds>,
    cells: HashMap<BlockPos, BlockStateId>,
    air: BlockStateId,
    random: LegacyRandom,
    time: i64,
    sky: i32,
    block: i32,
    raining: bool,
    thundering: bool,
    events: Vec<LevelEvent>,
    command_blocks: HashMap<BlockPos, bool>,
    opening_shulker: Option<(BlockPos, f32)>,
    lecterns_with_books: std::rc::Rc<std::collections::HashSet<BlockStateId>>,
    /// `preRemoveSideEffects` of each state's block entity.
    removals: std::rc::Rc<Vec<PreRemove>>,
    /// Entity boxes a case opts into with `entity_box`, for `count_entities`.
    entity_boxes: Vec<Aabb>,
}
impl horizon_world::level::BlockEntityNeighbors for Cells {}
impl LevelAccess for Cells {
    fn within_world_border(&self, pos: BlockPos) -> bool {
        self.border.is_none_or(|border| border.contains_block(pos))
    }
    fn block_state(&self, pos: BlockPos) -> BlockStateId {
        self.cells.get(&pos).copied().unwrap_or(self.air)
    }
    fn set_raw(&mut self, pos: BlockPos, state: BlockStateId) -> Option<BlockStateId> {
        let old = self.block_state(pos);
        if state == self.air {
            self.cells.remove(&pos);
        } else {
            self.cells.insert(pos, state);
        }
        Some(old)
    }
    fn is_loaded(&self, _pos: BlockPos) -> bool {
        true
    }
    /// Fresh block entities hold nothing, but a lectern whose state has a book
    /// reads page progress 1 of an empty book: signal 14.
    fn block_entity_analog_signal(
        &mut self,
        _pos: BlockPos,
        state: BlockStateId,
        _direction: Direction,
    ) -> i32 {
        if self.lecterns_with_books.contains(&state) {
            14
        } else {
            0
        }
    }
    /// A chest's fresh block entity: nobody has it open.
    fn recheck_container_openers(&mut self, _pos: BlockPos) -> Option<(i32, i32)> {
        Some((0, 0))
    }
    /// A fresh command block entity: unpowered and not automatic.
    fn set_command_block_powered(&mut self, pos: BlockPos, powered: bool) -> Option<(bool, bool)> {
        Some((
            self.command_blocks.insert(pos, powered).unwrap_or(false),
            false,
        ))
    }
    fn shulker_is_closed(&self, pos: BlockPos) -> Option<bool> {
        self.opening_shulker
            .filter(|&(at, _)| at == pos)
            .map(|_| false)
    }
    fn shulker_lid_progress(&self, pos: BlockPos) -> Option<f32> {
        self.opening_shulker
            .filter(|&(at, _)| at == pos)
            .map(|(_, progress)| progress)
    }
    fn random(&mut self) -> &mut LegacyRandom {
        &mut self.random
    }
    fn game_time(&self) -> i64 {
        self.time
    }
    fn block_light(&self, _pos: BlockPos) -> i32 {
        self.block
    }
    fn sky_light(&self, _pos: BlockPos) -> i32 {
        self.sky
    }
    fn is_raining(&self) -> bool {
        self.raining
    }
    fn is_thundering(&self) -> bool {
        self.thundering
    }
    fn is_raining_at(&self, _pos: BlockPos) -> bool {
        self.raining
    }
    fn dimension(&self) -> Dimension {
        Dimension::Overworld
    }
    fn game_rules(&self) -> GameRules {
        GameRules::default()
    }
    fn count_entities(&self, area: Aabb, _query: EntityQuery) -> usize {
        self.entity_boxes
            .iter()
            .filter(|b| area.intersects(**b))
            .count()
    }
    fn emit(&mut self, event: LevelEvent) {
        self.events.push(event);
    }
    /// The oracle level's block entities are fresh: containers spill only
    /// empty slots (which still draw their spot), a lectern whose state has a
    /// book drops its empty book, a fresh shrieker has no warning level.
    fn remove_block_entity(&mut self, pos: BlockPos, old: BlockStateId, side_effects: bool) -> u8 {
        let kind = self.removals.get(old.0 as usize).copied();
        if side_effects {
            let slots = match kind {
                Some(PreRemove::Contents { slots, .. }) => slots,
                Some(PreRemove::Campfire) => 4,
                Some(PreRemove::Lectern) if self.lecterns_with_books.contains(&old) => {
                    self.events.push(LevelEvent::BlockEvent {
                        pos,
                        state: old,
                        kind: "spawn_item",
                    });
                    0
                }
                _ => 0,
            };
            for _ in 0..slots {
                drop_item_stack(&mut self.random, pos, 0);
            }
        }
        // BlockEntity.setRemoved: a jukebox stops its (absent) song, a beacon
        // plays its deactivation.
        match kind {
            Some(PreRemove::Jukebox) => {
                self.events.push(LevelEvent::GameEvent {
                    pos,
                    event: "minecraft:jukebox_stop_play",
                    state: Some(old),
                    sourceless: true,
                });
                self.events.push(LevelEvent::LevelEvent {
                    id: 1011,
                    pos,
                    data: 0,
                    source: None,
                });
            }
            Some(PreRemove::Beacon) => self.events.push(LevelEvent::Sound {
                pos,
                sound: "minecraft:block.beacon.deactivate".into(),
                volume: 1.0,
                pitch: 1.0,
            }),
            _ => {}
        }
        0
    }
}

fn pos_of(value: &Value) -> BlockPos {
    let c: Vec<i32> = value
        .as_array()
        .unwrap()
        .iter()
        .map(|v| v.as_i64().unwrap() as i32)
        .collect();
    BlockPos::new(c[0], c[1], c[2])
}

fn hit_of(case: &Value, block: BlockPos) -> BlockHit {
    let h = |i: usize| case["hit"][i].as_f64().unwrap();
    BlockHit {
        location: Vec3::new(h(0), h(1), h(2)),
        direction: Direction::ALL[case["face"].as_u64().unwrap() as usize],
        block,
        inside: false,
    }
}

fn p(pos: BlockPos) -> String {
    format!("{},{},{}", pos.x, pos.y, pos.z)
}

fn summary(level: &Cells, before: &HashMap<BlockPos, BlockStateId>, out: &mut String) {
    let mut all: BTreeMap<(i32, i32, i32), ()> = BTreeMap::new();
    for pos in before.keys().chain(level.cells.keys()) {
        all.insert((pos.x, pos.y, pos.z), ());
    }
    for (x, y, z) in all.keys() {
        let pos = BlockPos::new(*x, *y, *z);
        let a = before.get(&pos).copied().unwrap_or(level.air);
        let b = level.block_state(pos);
        if a != b {
            let _ = writeln!(out, "set {} {}", p(pos), b.0);
        }
    }
}

/// resources: the prepared resource directory; cases: use.jsonl; output: use.txt
pub fn run(resources: &str, cases: &str, output: &str) -> Result<(), Box<dyn std::error::Error>> {
    let resources = Path::new(resources);
    let registry = load_registry(resources)?;
    let behaviours = Behaviours::load(&registry, resources)?;
    let air = registry.default_state("minecraft:air").unwrap();
    let lecterns_with_books: std::rc::Rc<std::collections::HashSet<BlockStateId>> =
        std::rc::Rc::new(
            (0..registry.len() as u32)
                .map(BlockStateId)
                .filter(|&id| {
                    registry.state(id).is_some_and(|s| {
                        s.name == "minecraft:lectern"
                            && s.properties.get("has_book").is_some_and(|v| v == "true")
                    })
                })
                .collect(),
        );
    let removals: std::rc::Rc<Vec<PreRemove>> = std::rc::Rc::new(
        (0..registry.len() as u32)
            .map(|id| {
                registry
                    .state(BlockStateId(id))
                    .map_or(PreRemove::Nothing, |_| {
                        pre_remove(&behaviours, BlockStateId(id))
                    })
            })
            .collect(),
    );
    let mut out = std::io::BufWriter::new(std::fs::File::create(output)?);
    for (index, line) in std::io::BufReader::new(std::fs::File::open(cases)?)
        .lines()
        .enumerate()
    {
        let line = line?;
        // A case that panics is written as "case N" and "panic", and the rest still runs.
        let done = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| -> Result<String, Box<dyn std::error::Error>> {
        let case: Value = serde_json::from_str(&line)?;
        let mut cells = HashMap::new();
        for cell in case["cells"].as_array().unwrap() {
            let c = cell.as_array().unwrap();
            let state = BlockStateId(c[3].as_i64().unwrap() as u32);
            if state != air {
                cells.insert(
                    BlockPos::new(
                        c[0].as_i64().unwrap() as i32,
                        c[1].as_i64().unwrap() as i32,
                        c[2].as_i64().unwrap() as i32,
                    ),
                    state,
                );
            }
        }
        let before = cells.clone();
        let light = case.get("light").and_then(|v| v.as_array());
        let mut level = Cells {
            border: case.get("border").map(|v| {
                let c = v.as_array().unwrap();
                let (x, z, size) = (
                    c[0].as_f64().unwrap(),
                    c[1].as_f64().unwrap(),
                    c[2].as_f64().unwrap(),
                );
                horizon_world::level::portal_travel::BorderBounds {
                    min_x: x - size / 2.0,
                    min_z: z - size / 2.0,
                    max_x: x + size / 2.0,
                    max_z: z + size / 2.0,
                }
            }),
            cells,
            air,
            random: LegacyRandom::new(case["seed"].as_i64().unwrap()),
            time: case.get("time").and_then(|v| v.as_i64()).unwrap_or(0),
            sky: light.map_or(15, |l| l[0].as_i64().unwrap() as i32),
            block: light.map_or(0, |l| l[1].as_i64().unwrap() as i32),
            raining: case
                .get("raining")
                .and_then(|v| v.as_bool())
                .unwrap_or(false),
            thundering: case
                .get("thundering")
                .and_then(|v| v.as_bool())
                .unwrap_or(false),
            events: Vec::new(),
            command_blocks: HashMap::new(),
            opening_shulker: None,
            lecterns_with_books: lecterns_with_books.clone(),
            removals: removals.clone(),
            entity_boxes: Vec::new(),
        };
        let mut ticks = Ticks::new(0);
        for x in -3..=3 {
            for z in -3..=3 {
                ticks.add_empty_chunk(ChunkPos::new(x, z))?;
            }
        }
        let mut result = format!("case {index}\n");
        let origin = pos_of(&case["pos"]);
        if let Some(box_) = case.get("entity_box") {
            let v = |i: usize| box_[i].as_f64().unwrap();
            level.entity_boxes.push(Aabb::new(
                Vec3::new(v(0), v(1), v(2)),
                Vec3::new(v(3), v(4), v(5)),
            ));
        }
        match case["mode"].as_str().unwrap() {
            "use" => {
                let state = level.block_state(origin);
                let respawn = case.get("respawn").and_then(|v| v.as_bool()).unwrap_or(false);
                let flag = |k: &str| case[k].as_bool().unwrap();
                let player = PlayerContext {
                    yaw: case["yaw"].as_f64().unwrap() as f32,
                    pitch: 0.0,
                    may_build: flag("may_build"),
                    can_eat: flag("can_eat"),
                    game_master: flag("master"),
                    respawn_point: respawn.then_some(origin),
                };
                let (r, branch) = behaviours.use_item_on_branch(
                    &mut level, &mut ticks, state, hit_of(&case, origin), player, case["item"].as_str(),
                );
                let _ = writeln!(result, "use {r:?} {branch:?}");
            }
            "attack" => {
                let note = behaviours.attack_block(&mut level, &mut ticks, origin);
                let _ = writeln!(result, "attack {note}");
            }
            "bonemeal" => {
                let face = hit_of(&case, origin).direction;
                let used = behaviours.use_bone_meal(&mut level, &mut ticks, origin, face, None, None);
                let _ = writeln!(result, "bonemeal {used}");
            }
            "pickup" => {
                let creative = case["creative"].as_bool().unwrap();
                let item = behaviours.bucket_pickup(&mut level, &mut ticks, origin, creative);
                let _ = writeln!(result, "pickup {}", item.unwrap_or("none"));
            }
            "empty" => {
                let flag = |k: &str| case[k].as_bool().unwrap();
                let (content, sound) = match case["content"].as_i64().unwrap() {
                    1 => (BucketContent::Fluid(horizon_world::fluid::FluidKind::Water), "minecraft:item.bucket.empty"),
                    2 => (BucketContent::Fluid(horizon_world::fluid::FluidKind::Lava), "minecraft:item.bucket.empty_lava"),
                    3 => (BucketContent::Powder, "minecraft:block.powder_snow.place"),
                    _ => (BucketContent::MobWater, "minecraft:item.bucket.empty_fish"),
                };
                let [x, y, z] = hit_of(&case, origin).direction.normal();
                let beside = flag("hit_result").then(|| origin.offset(x, y, z));
                let at = behaviours.bucket_empty(
                    &mut level, &mut ticks, origin, beside, content, sound, flag("sneak"), flag("creative"),
                );
                let _ = writeln!(result, "empty {}", at.map_or("none".to_owned(), p));
            }
            // Flint and steel on a block that it cannot light: `Game::use_item_on`'s fire on the clicked face.
            "fire" => {
                let forward = Direction::ALL[case["forward"].as_u64().unwrap() as usize];
                let ok = behaviours.fire_can_be_placed_at(&mut level, &mut ticks, origin, forward);
                let _ = writeln!(result, "fire {ok}");
                if ok {
                    let state = behaviours.fire_state_for(&mut level, &mut ticks, origin);
                    behaviours.set_block(&mut level, &mut ticks, origin, state, 3);
                }
            }
            other => panic!("unknown mode {other}"),
        }
        summary(&level, &before, &mut result);
        // Pending scheduled ticks, sorted as the oracle sorts its rows.
        let mut rows: Vec<String> = Vec::new();
        for x in -3..=3 {
            for z in -3..=3 {
                let chunk = ChunkPos::new(x, z);
                if let Some(c) = ticks.blocks.chunk(chunk) {
                    for t in c.queued().iter() {
                        let block = horizon_world::level::BlockId(t.kind.0 as u16);
                        rows.push(format!(
                            "bt {} {} {} {}",
                            p(t.pos),
                            behaviours.table.info(block).name,
                            t.trigger_tick - level.time,
                            t.priority as i32
                        ));
                    }
                }
                if let Some(c) = ticks.fluids.chunk(chunk) {
                    for t in c.queued().iter() {
                        // 26.4's fluid registry: flowing levels tick as their fluid.
                        let name = ["empty", "water", "water", "lava", "lava"][t.kind.0 as usize];
                        rows.push(format!(
                            "ft {} minecraft:{} {} {}",
                            p(t.pos),
                            name,
                            t.trigger_tick - level.time,
                            t.priority as i32
                        ));
                    }
                }
            }
        }
        rows.sort();
        for r in rows {
            result.push_str(&r);
            result.push('\n');
        }
        for event in &level.events {
            match event {
                LevelEvent::LevelEvent { id, pos, data, .. } => {
                    let _ = writeln!(result, "L {} {} {}", id, p(*pos), data);
                }
                LevelEvent::Sound { pos, sound, .. } => {
                    let _ = writeln!(result, "S {} {}", p(*pos), sound);
                }
                LevelEvent::DropResources { state, .. } => {
                    // `BlockBehaviour.getDrops` returns an empty list before
                    // asking the loot-table registry when `drops` is empty
                    // (`noLootTable()`): no `D` line matches vanilla.
                    if !behaviours.data(*state).no_loot {
                        let name = behaviours.table.name(*state);
                        let short = name.strip_prefix("minecraft:").unwrap_or(name);
                        // `Blocks.wallVariant` reuses the standing block's loot table.
                        let short = short.replacen("_wall_", "_", 1);
                        let short = short.strip_prefix("wall_").unwrap_or(&short);
                        let short = short.replacen("wall_", "", 1);
                        let _ = writeln!(result, "D minecraft:blocks/{short}");
                    }
                }
                // Block updates place no templates.
                LevelEvent::ContainerLootTable { .. } | LevelEvent::OperatorSignText { .. } => {}
                LevelEvent::FallingBlock { .. } => {
                    let _ = writeln!(result, "E minecraft:falling_block");
                }
                LevelEvent::PrimeTnt { .. } => {
                    let _ = writeln!(result, "E minecraft:tnt");
                }
                LevelEvent::BlockEvent {
                    kind: "spawn_item", ..
                } => {
                    let _ = writeln!(result, "E minecraft:item");
                }
                LevelEvent::GameEvent { pos, event, .. } => {
                    let _ = writeln!(result, "G {} {}", p(*pos), event);
                }
                // Dispensing from the fixture's empty block entities, as the
                // client does: the fail event, plus `block_activate` for a
                // dispenser or dropper (26.4 emits it for both on an empty
                // dispense); a crafter without a recipe only fails.
                LevelEvent::BlockEvent {
                    kind: "dispense",
                    pos,
                    state,
                } => match behaviours.table.name(*state) {
                    "minecraft:crafter" => {
                        let _ = writeln!(result, "L 1050 {} 0", p(*pos));
                    }
                    "minecraft:dispenser" | "minecraft:dropper" => {
                        let _ = writeln!(result, "L 1001 {} 0", p(*pos));
                        let _ = writeln!(result, "G {} minecraft:block_activate", p(*pos));
                    }
                    _ => {
                        let _ = writeln!(result, "L 1001 {} 0", p(*pos));
                    }
                },
                // DriedGhastBlock.spawnGhastling, as the client does it.
                LevelEvent::BlockEvent {
                    kind: "spawn_ghastling",
                    ..
                } => {
                    let _ = writeln!(result, "E minecraft:happy_ghast");
                    let _ = writeln!(result, "S entity minecraft:entity.ghastling.spawn");
                }
                // A fresh shrieker has warning level 0 and so never responds,
                // and no player is near enough for a portal to spawn a piglin.
                // A fresh command block has no command and is neither powered
                // nor always active: `CommandBlock.tick` changes nothing. A
                // fresh suspicious block was never brushed, so
                // `BrushableBlockEntity.checkReset` has nothing to reset. A
                // fresh structure block has no structure name, so its trigger
                // neither saves nor loads. A test block's trigger and reset
                // live on its block entity: `game/administration/test_blocks.rs` runs them.
                // `Block.pushEntitiesUp` lifts only the entities in the new
                // block's box, and these cases have none: nothing moves.
                LevelEvent::BlockEvent {
                    kind:
                        "shrieker_respond" | "portal_spawn" | "command_block" | "brushable"
                        | "structure_block" | "test_block" | "test_block_tick" | "push_entities_up",
                    ..
                } => {}
                LevelEvent::BlockEvent { kind, .. } => {
                    let _ = writeln!(result, "X {kind}");
                }
                // The client copy of a bell's ring: no level change.
                LevelEvent::BlockEntityEvent { .. } => {}
                LevelEvent::GrowTree { .. } => {
                    let _ = writeln!(result, "X grow_tree");
                }
                LevelEvent::PlaceFeature { feature, .. } => {
                    let _ = writeln!(result, "X feature {feature}");
                }
                LevelEvent::Player { pos, state, effect } => {
                    let _ = writeln!(result, "P {} {} {effect:?}", p(*pos), state.0);
                }
                // `Level.sendParticles`: the fixture draws no particles.
                LevelEvent::TrailParticle { .. } => {}
            }
        }
        for e in &ticks.block_events {
            let _ = writeln!(
                result,
                "B {} {} {} {}",
                p(e.pos),
                behaviours.table.info(e.block).name,
                e.param_a,
                e.param_b
            );
        }
        let _ = writeln!(result, "rng {}", level.random.next_long());
        Ok(result)
        }));
        match done {
            Ok(text) => out.write_all(text?.as_bytes())?,
            Err(_) => {
                eprintln!("blockuse: case {index} panicked");
                writeln!(out, "case {index}\npanic")?;
            }
        }
    }
    Ok(())
}
