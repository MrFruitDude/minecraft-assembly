//! Expected values for climbing, scaffolding, powder snow and cobwebs in src/player.s, worked out by Horizon's own
//! kernels: living_air.rs, entity_move.rs, edge_backoff.rs and horizon-core's collision and sweep. Test tooling only.
//! What is written by hand here is what those kernels ask of the world: which block is where, its shape, and the
//! player's fields, after horizon-client/src/motion.rs, motion/ladder.rs, motion/fluids.rs, motion/environment.rs and
//! pose.rs. Water comes from entity_fluid.rs and living_fluid.rs, sprinting from sprint.rs, as they are.
//!   sed -e '/^use /d' -e '/^#.horizon_mod/d' -e '/^\/\/!/d' -e '/InputQuirks.isQuitShortcutDown/,$d' reference/horizon/crates/horizon-client-input/src/input.rs > build/gm/oracle/input_part.rs
//!   { echo 'use horizon_core::geometry::{Vec3, trig};'; C=reference/horizon/crates/horizon-client/src
//!     sed -n '/^pub(crate) fn fall_flying_movement/,/^}/p' $C/motion.rs | sed 's/horizon_world::view_direction/crate::view_direction/'
//!     sed -n '/^pub(super) fn fly_into_wall_damage/,/^}/p' $C/motion/environment.rs; } > build/gm/oracle/glide_part.rs
//!   { echo 'use horizon_core::{geometry::{Aabb, Axis, Vec3}, position::BlockPos};'; W=reference/horizon/crates/horizon-world/src
//!     sed -n '/^pub fn compare_positions/,/^}/p' $W/ground_support.rs
//!     sed -n '/^#.derive(Clone, Copy, Debug, Default, PartialEq, Eq)/,$p' $W/ground_support.rs; } > build/gm/oracle/ground_part.rs
//!   { echo 'use horizon_core::geometry::Vec3;'; sed -n '/^pub struct BubbleColumn/,/^}/p' $C/motion/fluids.rs
//!     sed -n '/^impl BubbleColumn/,/^}/p' $C/motion/fluids.rs; } > build/gm/oracle/bubble_part.rs
//!   rustc +1.99.0 --edition 2024 -O -C lto=fat test/climb_oracle.rs --extern horizon_core=<rlib> --extern libm=<rlib> -L dependency=<its folder> -o build/gm/oracle/climb
//!   build/gm/oracle/climb test/fixtures/climb.bin test/fixtures/swim.bin test/fixtures/glide.bin test/fixtures/effects.bin test/fixtures/bounce.bin
//! File: u32 count; per case: f64 x, y, z; f32 yaw; u32 boots, blocks, ticks; blocks * {i32 x, y, z; u32 kind};
//! ticks * {u32 input (bits 8 and up: an item in use that leaves 0.2, 0.5, 0 or 1 of the speed), ground; f64 x, y, z, vx, vy, vz, fall}. Under it all lies stone at y = 63.
//! swim.bin has the same head and blocks; ticks * {u32 input, state (1 ground, 2 sprints, 4 swims, 8 in water, pose id
//! << 8); f32 pitch; u32 0; the seven f64}.
//! glide.bin likewise; ticks * {u32 input (4096: no usable glider, 8192: a Riptide spin begins), state (also 16 glides); f32 pitch, yaw; u32 ticks of
//! gliding, times the glider wore so far; the seven f64; f64 damage from walls so far}.
//! effects.bin likewise, with currents; ticks * {u32 input, state (32: in lava); f32 pitch, yaw; u32 effects (Fx::bits), 0; the seven f64; f64 what
//! multiplies the walking speed}.
//! bounce.bin is effects.bin with a table behind its first u32: u32 how many, n * {f64 of player.s _player_attr (Attr), f64 what is added
//! to the walking speed}. The u32 behind a tick's effects is its row << 8 and what the tick did (sig: 4 slid down honey, 16 over a soul
//! speed block, 32 landed from a fall).
#![allow(dead_code, clippy::all)]
use horizon_core::geometry::{Aabb, Vec3, VoxelShape, sweep_intersected_blocks, try_resolve_step_movement};
use horizon_core::position::BlockPos;

mod registry {
    #[derive(Clone, Copy, Debug)]
    pub struct BlockStateId(pub u32);
}
mod movement_emission {
    #[derive(Clone, Copy, Debug)]
    pub struct MovementEmission;
    impl MovementEmission {
        pub fn anything(self) -> bool { false }
    }
}
#[path = "../reference/horizon/crates/horizon-world/src/edge_backoff.rs"]
mod edge_backoff;
#[path = "../reference/horizon/crates/horizon-world/src/entity_move.rs"]
mod entity_move;
#[path = "../reference/horizon/crates/horizon-world/src/living_air.rs"]
mod living_air;
#[path = "../reference/horizon/crates/horizon-world/src/living_fluid.rs"]
mod living_fluid;
#[path = "../reference/horizon/crates/horizon-world/src/move_gate.rs"]
mod move_gate;
#[path = "../reference/horizon/crates/horizon-world/src/entity_fluid.rs"]
mod entity_fluid;
#[path = "../reference/horizon/crates/horizon-world/src/swimming.rs"]
mod swimming;
#[path = "../reference/horizon/crates/horizon-world/src/view_direction.rs"]
mod view_direction;
#[path = "../reference/horizon/crates/horizon-client/src/sprint.rs"]
mod sprint;
#[path = "../reference/horizon/crates/horizon-world/src/entity_fluid_tick.rs"]
mod entity_fluid_tick;
#[path = "../reference/horizon/crates/horizon-world/src/fluid_flow.rs"]
mod fluid_flow;
#[path = "../reference/horizon/crates/horizon-world/src/living_motion.rs"]
mod living_motion;
#[path = "../reference/horizon/crates/horizon-world/src/movement_support.rs"]
mod movement_support;
#[path = "../reference/horizon/crates/horizon-world/src/movement_restitution.rs"]
mod movement_restitution;
/// The two types entity_fluid.rs takes from fluid.rs, which itself needs the block registry
mod fluid {
    #[derive(Clone, Copy, Debug, PartialEq, Eq)]
    pub enum FluidKind { Empty, FlowingWater, Water, FlowingLava, Lava, Mod(u16), ModFlowing(u16) }
    impl FluidKind {
        pub fn same_family(self, o: Self) -> bool {
            use FluidKind::*;
            let f = |k| match k { Empty => 0u32, FlowingWater | Water => 1, FlowingLava | Lava => 2, Mod(a) | ModFlowing(a) => 3 + u32::from(a) };
            f(self) == f(o)
        }
    }
    #[derive(Clone, Copy, Debug)]
    pub struct FluidState { pub kind: FluidKind, pub amount: u8, pub falling: bool }
    impl FluidState {
        pub fn kind(self) -> FluidKind { self.kind }
        pub fn falling(self) -> bool { self.falling }
        pub fn own_height(self) -> f32 { f32::from(self.amount) / 9.0 }
        pub fn is_source(self) -> bool { matches!(self.kind, FluidKind::Water | FluidKind::Lava) }
    }
}
// horizon-client-input/src/input.rs without its lines about winit and the quit shortcut: see the build line
#[path = "../build/gm/oracle/input_part.rs"]
mod input;
// motion.rs fall_flying_movement and environment.rs fly_into_wall_damage, cut out by the second build line
#[path = "../build/gm/oracle/glide_part.rs"]
mod glide;
// ground_support.rs without its block scan, fluids.rs BubbleColumn, cut out by the third and fourth
#[path = "../build/gm/oracle/ground_part.rs"]
mod ground_part;
#[path = "../build/gm/oracle/bubble_part.rs"]
mod bubble;
use entity_move::*;
use living_air::LivingAirWorld;
use move_gate::MoveGate;

// kinds: test/t_player_climb.s has the same list
const STONE: u32 = 0;
const LADDER_N: u32 = 1; // facing north: on the south side of its cell
const LADDER_S: u32 = 2;
const VINE: u32 = 3;
const TRAP_N: u32 = 4; // open, facing north
const TRAP_S: u32 = 5;
const SCAF: u32 = 6; // distance 0
const SCAF_LOW: u32 = 7; // distance 1, bottom
const SCAF_MID: u32 = 8; // distance 1, not bottom
const SNOW: u32 = 9;
const WEB: u32 = 10;
const BERRY: u32 = 11;
const WATER: u32 = 12; // a source
const FLOW: u32 = 12; // + 1 to 7: water of that level
const FALLING: u32 = 20;
const LAVA: u32 = 21;
const LAVA_FLOW: u32 = 22; // level 2
const UP: u32 = 23; // bubble columns
const DRAG: u32 = 24;
const SOUL: u32 = 25;
const HONEY: u32 = 26;
const ICE: u32 = 27;
const SLIME: u32 = 28;
const BED: u32 = 29; // facing north, the foot
const SHELF: u32 = 30; // a shelf mushroom, age 1, facing south
const SOUL_SOIL: u32 = 31;
const AIR: u32 = 99;
const WATER_TAG: entity_fluid::FluidTagId = entity_fluid::FluidTagId(1);
const LAVA_TAG: entity_fluid::FluidTagId = entity_fluid::FluidTagId(2);

/// What effects, boots and the dimension do to movement
#[derive(Clone, Copy)]
struct Fx { mult: f64, add: f64, jump: Option<i32>, levit: Option<i32>, slowfall: bool, dolphin: bool, depth: u32, fast_lava: bool, weaving: bool, attr: Attr }
const NO_FX: Fx = Fx { mult: 1.0, add: 0.0, jump: None, levit: None, slowfall: false, dolphin: false, depth: 0, fast_lava: false, weaving: false, attr: PLAIN };
/// The attributes a server can set, in the order of player.s _player_attr
#[derive(Clone, Copy)]
struct Attr { step: f64, gravity: f64, jump: f64, scale: f64, sneak: f64, friction: f64, drag: f64, efficiency: f64, water: f64, bounce: f64 }
const PLAIN: Attr = Attr { step: 0.6f32 as f64, gravity: 0.08, jump: 0.42f32 as f64, scale: 1.0, sneak: 0.3f32 as f64, friction: 1.0, drag: 1.0, efficiency: 0.0, water: f64::NAN, bounce: 0.0 };
impl Fx {
    /// jump amplifier + 1, levitation + 1 << 8, slow falling 1 << 16, dolphin 1 << 17, Depth Strider << 18, fast lava 1 << 20, freezing 1 << 21, Weaving 1 << 22
    fn bits(self) -> u32 {
        let a = |v: Option<i32>| v.map_or(0, |v| v as u32 + 1);
        a(self.jump) | a(self.levit) << 8 | u32::from(self.slowfall) << 16 | u32::from(self.dolphin) << 17 | self.depth << 18
            | u32::from(self.fast_lava) << 20 | u32::from(self.add != 0.0) << 21 | u32::from(self.weaving) << 22
    }
    // enchantment/depth_strider.json: a third per level, the attribute ends at 1
    fn efficiency(self) -> f64 {
        if !self.attr.water.is_nan() { return self.attr.water }
        if self.depth == 0 { return 0.0 }
        f64::from(0.33333334f32 + 0.33333334f32 * (self.depth - 1) as f32).clamp(0.0, 1.0)
    }
}

const FWD: u32 = 1;
const BACK: u32 = 2;
const LEFT: u32 = 4;
const JUMP: u32 = 16;
const SNEAK: u32 = 32;
const SPRINT: u32 = 64;
const USE: u32 = 256; // times 1 to 4
const NO_GLIDER: u32 = 4096;
const FEATHER: u32 = 16384; // Slow Falling, in glide.bin
const SPIN: u32 = 8192; // Riptide takes the player along: 20 ticks, and a push of 1 up and 1 south

type R<T> = Result<T, ()>;
struct W<'a> {
    blocks: &'a [([i32; 3], u32)],
    pos: Vec3,
    vel: Vec3,
    yaw: f32,
    ground: bool,
    flags: CollisionFlags,
    stuck: Vec3,
    fall: f64,
    shift: bool,
    pose: i32, // Pose.id
    pitch: f32,
    swimming: bool,
    glider: bool, // one is worn
    gliding: bool,
    ending: bool, // glide_ending
    was_jumping: bool,
    glide_ticks: i32,
    wear: u32,
    spin: i32, // auto_spin_attack_ticks
    hits: f64, // fly_into_wall damage so far
    sprinting: bool,
    sprint_state: sprint::SprintState,
    in_water: bool,
    in_lava: bool,
    currents: bool, // whether they push
    sig: u32,
    fx: Fx,
    gs: ground_part::GroundState,
    fluids: entity_fluid::EntityFluidInteraction,
    jumping: bool,
    delay: i32,
    snow: bool,
    was_snow: bool,
    boots: bool,
    input: [f32; 2],
    history: MovementHistory,
}
fn at(p: Vec3) -> BlockPos { BlockPos::containing(p) }
fn bx(a: [f64; 6]) -> Aabb { Aabb::new(Vec3::new(a[0], a[1], a[2]), Vec3::new(a[3], a[4], a[5])) }
impl W<'_> {
    fn block(&self, p: BlockPos) -> u32 {
        if p.y == 63 { return STONE }
        self.blocks.iter().rev().find(|b| b.0 == [p.x, p.y, p.z]).map_or(AIR, |b| b.1)
    }
    fn bounds(&self, p: Vec3) -> Aabb { self.pose_bounds(p, self.pose) }
    // pose.rs Pose::dimensions
    fn eye_height(&self) -> f32 { self.fx.attr.scale as f32 * match self.pose { 0 => 1.62, 5 => 1.27, _ => 0.4 } }
    fn fits(&self, pose: i32) -> bool {
        self.collect(self.pose_bounds(self.pos, pose).deflate(Vec3::new(1.0e-7, 1.0e-7, 1.0e-7))).is_empty()
    }
    fn state_at(&self, p: BlockPos) -> fluid::FluidState {
        use fluid::FluidKind::*;
        let (kind, amount, falling) = match self.block(p) {
            WATER | UP | DRAG => (Water, 8, false),
            k @ 13..=19 => (FlowingWater, 8 - (k - FLOW) as u8, false),
            FALLING => (FlowingWater, 8, true),
            LAVA => (Lava, 8, false),
            LAVA_FLOW => (FlowingLava, 6, false),
            _ => (Empty, 0, false),
        };
        fluid::FluidState { kind, amount, falling }
    }
    fn water_at(&self, p: BlockPos) -> bool { self.state_at(p).kind.same_family(fluid::FluidKind::Water) }
    fn liquid_at(&self, p: BlockPos) -> bool { self.state_at(p).kind != fluid::FluidKind::Empty }
    // motion.rs speed: the attribute, with set_sprint_modifier's 0.3f of the total
    fn attr_speed(&self) -> f32 {
        ((f64::from(0.1f32) + self.fx.add) * self.fx.mult * if self.sprinting { 1.0 + f64::from(0.3f32) } else { 1.0 }) as f32
    }
    fn location(&self) -> movement_support::MovementLocation {
        movement_support::MovementLocation { position: self.pos, block_position: at(self.pos), supporting_block: self.gs.supporting_block }
    }
    fn floats(&self) -> bool { self.fx.slowfall || self.fx.levit.is_some() }
    // ground_support.rs find_supporting_block over these shapes
    fn supporting(&self, q: Aabb) -> Option<BlockPos> {
        let (a, b) = (q.min_position(), q.max_position());
        let mut best = None;
        let mut closest = f64::MAX;
        for x in a.x.floor() as i32..=b.x.floor() as i32 {
            for y in a.y.floor() as i32 - 1..=b.y.floor() as i32 {
                for z in a.z.floor() as i32..=b.z.floor() as i32 {
                    let p = BlockPos::new(x, y, z);
                    if !self.shape(self.block(p), p).iter().any(|s| s.intersects(q)) { continue }
                    let d = [f64::from(x) + 0.5 - self.pos.x, f64::from(y) + 0.5 - self.pos.y, f64::from(z) + 0.5 - self.pos.z];
                    let d = d[0] * d[0] + d[1] * d[1] + d[2] * d[2];
                    if d < closest || d == closest && best.is_none_or(|o| ground_part::compare_positions(o, p) < 0) { best = Some(p); closest = d }
                }
            }
        }
        best
    }
    fn width(&self) -> f32 { 0.6f32 * self.fx.attr.scale as f32 }
    fn pose_bounds(&self, p: Vec3, pose: i32) -> Aabb {
        let h = f64::from(self.width() / 2.0);
        let t = f64::from(self.fx.attr.scale as f32 * match pose { 0 => 1.8f32, 5 => 1.5f32, _ => 0.6f32 });
        bx([p.x - h, p.y, p.z - h, p.x + h, p.y + t, p.z + h])
    }
    fn shape(&self, k: u32, p: BlockPos) -> Vec<Aabb> {
        let e = f64::from(1.0e-5f32);
        let above = |top: f64| self.pos.y > f64::from(p.y) + top - e;
        let full = [0., 0., 0., 1., 1., 1.];
        let t = 3.0 / 16.0;
        let v: Vec<[f64; 6]> = match k {
            STONE | ICE | SLIME | SOUL_SOIL => vec![full],
            SOUL => vec![[0., 0., 0., 1., 0.875, 1.]],
            HONEY => vec![[0.0625, 0., 0.0625, 0.9375, 0.9375, 0.9375]],
            BED => vec![[0., 0., 13. / 16., t, 9. / 16., 1.], [13. / 16., 0., 13. / 16., 1., 9. / 16., 1.], [0., t, 0., 1., 9. / 16., 13. / 16.], [t, t, 13. / 16., 13. / 16., 9. / 16., 1.]],
            SHELF => vec![[0.25, 0.375, 0., 0.75, 0.6875, 0.375], [0.0625, 0.5, 0., 0.25, 0.6875, 0.625], [0.25, 0.5, 0.375, 0.9375, 0.6875, 0.625], [0.75, 0.5, 0., 0.9375, 0.6875, 0.375]],
            LADDER_N | TRAP_N => vec![[0., 0., 1. - t, 1., 1., 1.]],
            LADDER_S | TRAP_S => vec![[0., 0., 0., 1., 1., t]],
            SCAF | SCAF_LOW | SCAF_MID => {
                if above(1.0) && !self.shift {
                    vec![[0., 0.875, 0., 1., 1., 1.], [0., 0., 0., 0.125, 1., 0.125], [0.875, 0., 0., 1., 1., 0.125],
                         [0.875, 0., 0.875, 1., 1., 1.], [0., 0., 0.875, 0.125, 1., 1.]]
                } else if k == SCAF_LOW && above(0.0) { vec![[0., 0., 0., 1., 0.125, 1.]] } else { vec![] }
            }
            SNOW => {
                if self.fall > 2.5 { vec![[0., 0., 0., 1., f64::from(0.9f32), 1.]] }
                else if self.boots && above(1.0) && !self.shift { vec![full] } else { vec![] }
            }
            _ => vec![],
        };
        v.into_iter().map(|b| bx([b[0] + p.x as f64, b[1] + p.y as f64, b[2] + p.z as f64,
                                  b[3] + p.x as f64, b[4] + p.y as f64, b[5] + p.z as f64])).collect()
    }
    fn collect(&self, q: Aabb) -> Vec<VoxelShape> {
        let (a, b) = (q.min_position(), q.max_position());
        let mut out = vec![];
        for x in a.x.floor() as i32..=b.x.floor() as i32 {
            for y in a.y.floor() as i32 - 1..=b.y.floor() as i32 {
                for z in a.z.floor() as i32..=b.z.floor() as i32 {
                    let p = BlockPos::new(x, y, z);
                    for s in self.shape(self.block(p), p) {
                        if s.intersects(q) { out.push(VoxelShape::from_box(s).unwrap()) }
                    }
                }
            }
        }
        out
    }
    fn cells(b: Aabb, mut f: impl FnMut(BlockPos) -> bool) -> bool {
        let (a, b) = (b.min_position(), b.max_position());
        (a.x.floor() as i32..=b.x.floor() as i32).any(|x| (a.y.floor() as i32..=b.y.floor() as i32)
            .any(|y| (a.z.floor() as i32..=b.z.floor() as i32).any(|z| f(BlockPos::new(x, y, z)))))
    }
    fn wet(&self, b: Aabb) -> bool { Self::cells(b, |p| self.water_at(p)) }
    // climbing.rs on_climbable with ladder.rs's answers
    fn climbable(&self) -> bool {
        let p = at(self.pos);
        let below = self.block(BlockPos::new(p.x, p.y - 1, p.z));
        match self.block(p) {
            LADDER_N | LADDER_S | VINE | SCAF | SCAF_LOW | SCAF_MID => true,
            TRAP_N => below == LADDER_N,
            TRAP_S => below == LADDER_S,
            _ => false,
        }
    }
    fn stuck_in(&mut self, v: Vec3) { self.fall = 0.0; self.stuck = v; }
    fn under(&mut self, offset: f32) -> u32 {
        let (p, s) = (self.pos, self.gs.supporting_block);
        let p = movement_support::support_position(self, p, s, offset).unwrap();
        self.block(p)
    }
    // block_contact.rs sweep_movement_segments and PlayerInside::entity_inside; before them SlimeBlock.stepOn
    fn inside(&mut self) {
        if self.ground && self.under(movement_support::LEGACY_SUPPORT_OFFSET) == SLIME && !self.shift {
            let y = self.vel.y.abs();
            if y < 0.1 { let k = 0.4 + y * 0.2; self.vel.x *= k; self.vel.z *= k }
        }
        let records: Vec<_> = self.history.records().iter().copied().collect();
        self.history.clear();
        let records = if records.is_empty() { vec![MovementRecord { from: self.pos, to: self.pos, original: None }] } else { records };
        let mut visited = std::collections::HashSet::new();
        for m in records {
            let d = m.to.subtract(m.from);
            let mut segs = vec![];
            let mut from = m.from;
            match m.original {
                Some(o) if d.length_squared() > 0.0 => for a in o.step_order() {
                    let s = d.component(a);
                    if s != 0.0 {
                        use horizon_core::geometry::{Axis, Direction};
                        let to = from.relative(match a { Axis::X => Direction::East, Axis::Y => Direction::Up, Axis::Z => Direction::South }, s);
                        segs.push((from, to));
                        from = to;
                    }
                },
                _ => segs.push((m.from, m.to)),
            }
            for (from, to) in segs {
                let small = self.bounds(to).deflate(Vec3::new(1.0e-5, 1.0e-5, 1.0e-5));
                let mut hits = vec![];
                sweep_intersected_blocks(from, to, small, 1_000_000, |p, _| { hits.push(p); true }).unwrap();
                let far = 0.999_990_000_000_252_6_f64; // block_contact.rs sweep_inside_blocks
                let moved_far = from.distance_squared(to) > far * far;
                for p in hits {
                    let k = self.block(p);
                    if matches!(k, WEB | BERRY | UP | DRAG) && !visited.insert(p.pack()) { continue }
                    match k {
                        // environment.rs bubble_column_inside
                        UP | DRAG => if moved_far || small.intersects(Aabb::block(p)) {
                            let above = BlockPos::new(p.x, p.y + 1, p.z);
                            let surface = !self.liquid_at(above) && self.shape(self.block(above), above).is_empty();
                            if (bubble::BubbleColumn { drag: k == DRAG, surface }).push(&mut self.vel) { self.fall = 0.0 }
                        },
                        SNOW => {
                            let s = self.shape(SNOW, p);
                            if s.len() == 1 && s[0].max_position().y < f64::from(p.y + 1)
                                && !self.bounds(from).collided_along_vector(to.subtract(from), &s) { continue }
                            self.snow = true;
                            if self.block(at(self.pos)) == SNOW {
                                self.stuck_in(Vec3::new(f64::from(0.9_f32), 1.5, f64::from(0.9_f32)));
                            }
                        }
                        // motion.rs honey_block_inside
                        HONEY => {
                            let (at, v) = (self.pos, self.vel);
                            let old = v.y / f64::from(0.98_f32) + 0.08;
                            if self.ground || at.y > f64::from(p.y) + 0.9375 - 1.0e-7 || old >= -0.08 { continue }
                            let dx = (f64::from(p.x) + 0.5 - at.x).abs();
                            let dz = (f64::from(p.z) + 0.5 - at.z).abs();
                            let overlap = 0.4375 + f64::from(self.width() / 2.0);
                            if !(dx + 1.0e-7 > overlap || dz + 1.0e-7 > overlap) { continue }
                            let y = (-0.05 - 0.08) * f64::from(0.98_f32);
                            self.vel = if old < -0.13 { let k = -0.05 / old; Vec3::new(v.x * k, y, v.z * k) } else { Vec3::new(v.x, y, v.z) };
                            self.fall = 0.0;
                            self.sig |= 4;
                        }
                        WEB if self.fx.weaving => self.stuck_in(Vec3::new(0.5, 0.25, 0.5)),
                        WEB => self.stuck_in(Vec3::new(0.25, f64::from(0.05_f32), 0.25)),
                        BERRY => self.stuck_in(Vec3::new(f64::from(0.8_f32), 0.75, f64::from(0.8_f32))),
                        _ => {}
                    }
                }
            }
        }
    }
    // the parts of local_tick, player_movement_tick_with_fluids and dry_tick a walker and swimmer meets
    fn tick(&mut self, input: u32) {
        self.sig = 0;
        if input & SPIN != 0 { self.spin = 20; self.vel.y += 1.0; self.vel.z += 1.0 }
        // fluid_base_tick
        let under = self.fluids.is_eye_in_fluid(&Tags, WATER_TAG);
        let mut fluids = std::mem::take(&mut self.fluids);
        entity_fluid_tick::update(&mut fluids, self, 1_000_000).map_err(|_| ()).unwrap();
        self.in_water = fluids.is_in_fluid(&Tags, WATER_TAG);
        self.in_lava = fluids.is_in_fluid(&Tags, LAVA_TAG);
        self.fluids = fluids;
        self.swimming = self.sprinting && if self.swimming { self.in_water } else { under && self.water_at(at(self.pos)) };
        // update_local_crouching, moving_slowly_in
        let crouching = if self.swimming { false } else if self.shift { self.fits(5) } else { !self.fits(0) && self.fits(5) };
        let slow = crouching || (self.pose == 3 || !self.gliding && self.pose == 1) && !self.in_water;
        let keys = sprint::Keys { forward: input & FWD != 0, backward: input & BACK != 0, left: input & LEFT != 0,
            jump: input & JUMP != 0, shift: input & SNEAK != 0, sprint: input & SPRINT != 0, ..Default::default() };
        let conditions = sprint::Conditions { sprinting: self.sprinting, enough_food: true, shallow_water: self.in_water && !under,
            on_ground: self.ground, horizontal_collision: self.flags.horizontal, minor_horizontal_collision: self.flags.minor,
            moving_slowly: slow, in_water: self.in_water, under_water: under, swimming: self.swimming, fall_flying: self.gliding, ..Default::default() };
        let mut state = self.sprint_state;
        // the double tap is main.s's: a window of 0
        state.tick(keys, conditions, 0, |v| { self.sprinting = v; Ok::<(), ()>(()) }).unwrap();
        self.sprint_state = state;
        self.was_snow = std::mem::take(&mut self.snow);
        self.shift = input & SNEAK != 0;
        self.jumping = input & JUMP != 0;
        let b = |m: u32| f32::from(u8::from(input & m != 0));
        let raw = [b(LEFT), b(FWD) - b(BACK)];
        // player_movement_tick_with_fluids: how a glide starts and ends
        if self.glider { self.fx.slowfall = input & FEATHER != 0 }
        let glider = self.glider && input & NO_GLIDER == 0 && self.fx.levit.is_none();
        let input = input & !(NO_GLIDER | SPIN | FEATHER);
        let was_jumping = std::mem::replace(&mut self.was_jumping, self.jumping);
        if std::mem::take(&mut self.ending) { self.gliding = false }
        if self.jumping && !was_jumping && !self.climbable() && !self.gliding && glider && !self.ground && !self.in_water && !self.in_lava { self.gliding = true }
        if self.gliding {
            if self.vel.y > -0.5 && self.fall > 1.0 { self.fall = 1.0 }
            if !(glider && !self.ground) { self.ending = true }
            else if (self.glide_ticks + 1) % 10 == 0 && ((self.glide_ticks + 1) / 10) % 2 == 0 { self.wear += 1 }
        }
        let using = [None, Some(0.2), Some(0.5), Some(0.0), Some(1.0)][(input >> 8) as usize];
        let dir = input::modify_input(input::keyboard_direction(raw[1] > 0.0, raw[1] < 0.0, raw[0] > 0.0, false), using,
            slow.then_some(self.fx.attr.sneak as f32));
        self.input = dir;
        if self.shift && self.in_water { self.vel.y += f64::from(-0.04f32) } // goDownInWater
        if self.delay > 0 { self.delay -= 1 }
        if self.floats() { self.fall = 0.0 } // dry_tick
        let v = &mut self.vel;
        if v.x * v.x + v.z * v.z < 9.0e-6 { (v.x, v.z) = (0.0, 0.0) }
        if v.y.abs() < 0.003 { v.y = 0.0 }
        // jump_phase
        let lava = self.fluids.fluid_height(&Tags, LAVA_TAG);
        let deep = if self.in_lava { lava } else { self.fluids.fluid_height(&Tags, WATER_TAG) };
        let wet = self.in_water && deep > 0.0;
        let threshold = swimming::fluid_jump_threshold(self.eye_height());
        if !self.jumping { self.delay = 0 } else if wet && !(self.ground && deep <= threshold)
            || self.in_lava && !(self.ground && lava <= threshold) {
            self.vel.y += f64::from(0.04f32);
        } else if (self.ground || wet && deep <= threshold) && self.delay == 0 {
            living_motion::jump_from_ground(self).unwrap();
            self.delay = 10;
        }
        // player_travel
        if self.swimming {
            let look = view_direction::view_vector(self.pitch, self.yaw).y;
            let near = at(Vec3::new(self.pos.x, self.pos.y + 1.0 - 0.1, self.pos.z));
            if look <= 0.0 || self.jumping || self.liquid_at(near) {
                let blend = if look < -0.2 { 0.085 } else { 0.06 };
                self.vel.y += (look - self.vel.y) * blend;
            }
        }
        let y = self.pos.y;
        let mut gate = MoveGate::new();
        let way = Vec3::new(f64::from(dir[0]), 0.0, f64::from(dir[1]));
        let from = self.bounds(self.pos);
        if self.in_water || self.in_lava { living_fluid::travel_in_fluid(self, &mut gate, way).unwrap() }
        else if self.gliding {
            // living_travel, travel_fall_flying
            if self.climbable() { living_air::travel_in_air(self, &mut gate, way).unwrap(); self.gliding = false }
            else {
                let before = (self.vel.x * self.vel.x + self.vel.z * self.vel.z).sqrt();
                let gravity = living_motion::effective_gravity(self).unwrap();
                self.vel = glide::fall_flying_movement(self.vel, self.pitch, self.yaw, gravity);
                move_entity(self, MoverType::SelfMovement, self.vel).unwrap();
                if self.flags.horizontal {
                    let dmg = glide::fly_into_wall_damage(before, (self.vel.x * self.vel.x + self.vel.z * self.vel.z).sqrt());
                    if dmg > 0.0 { self.hits += f64::from(dmg) }
                }
            }
        }
        else { living_air::travel_in_air(self, &mut gate, way).unwrap() }
        self.inside();
        // update_soul_speed_block
        if matches!(self.under(movement_support::MOVEMENT_SUPPORT_OFFSET), SOUL | SOUL_SOIL) { self.sig |= 16 }
        // dry_tick, check_auto_spin_attack without anyone to hit
        if self.spin > 0 { self.spin = if self.flags.horizontal { 0 } else { self.spin - 1 } }
        self.glide_ticks = if self.gliding { self.glide_ticks + 1 } else { 0 };
        // check_fall_damage, fall_damage.rs accumulate_fall_distance
        let dy = self.pos.y - y;
        if self.floats() { self.fall = 0.0 }
        if dy < 0.0 { self.fall -= dy }
        // water anywhere on the way ends the fall
        let swept = from.union_bounds(self.bounds(self.pos)).deflate(Vec3::new(0.001, 0.001, 0.001));
        self.fall *= f64::from(if self.wet(swept) { 0.0 } else { self.fluids.fall_distance_multiplier() });
        if self.ground { if self.fall > 0.0 { self.sig |= 32 } self.fall = 0.0 }
        // update_player_pose
        let desired = if self.swimming { 3 } else if self.gliding { 1 } else if self.spin > 0 { 4 } else if self.shift { 5 } else { 0 };
        if self.fits(desired) { self.pose = desired }
        else if self.fits(3) { self.pose = if self.fits(5) { 5 } else { 3 } }
    }
}
impl LivingAirWorld for W<'_> {
    type Error = ();
    fn movement_support_position(&mut self) -> R<BlockPos> {
        let (p, s) = (self.pos, self.gs.supporting_block);
        movement_support::support_position(self, p, s, movement_support::MOVEMENT_SUPPORT_OFFSET)
    }
    fn on_ground(&mut self) -> R<bool> { Ok(self.ground) }
    fn block_friction(&mut self, p: BlockPos) -> R<f32> { Ok(match self.block(p) { ICE => 0.98, SLIME => 0.8, _ => 0.6 }) }
    fn friction_modifier(&mut self) -> R<f64> { Ok(self.fx.attr.friction) }
    fn speed(&mut self) -> R<f32> { Ok(self.attr_speed()) }
    fn flying_speed(&mut self) -> R<f32> { Ok(if self.sprinting { 0.025999999 } else { 0.02 }) }
    fn yaw(&mut self) -> R<f32> { Ok(self.yaw) }
    fn velocity(&self) -> Vec3 { self.vel }
    fn set_velocity(&mut self, v: Vec3) -> R<()> { self.vel = v; Ok(()) }
    fn on_climbable(&mut self) -> R<bool> { Ok(self.climbable()) }
    fn reset_fall_distance(&mut self) -> R<()> { self.fall = 0.0; Ok(()) }
    fn in_scaffolding(&mut self) -> R<bool> { Ok(matches!(self.block(at(self.pos)), SCAF | SCAF_LOW | SCAF_MID)) }
    fn suppressing_ladder_slide(&mut self) -> R<bool> { Ok(self.shift) }
    fn is_player_class(&self) -> bool { true }
    fn move_self(&mut self, _: &mut MoveGate, v: Vec3) -> R<()> { move_entity(self, MoverType::SelfMovement, v) }
    fn horizontal_collision(&self) -> bool { self.flags.horizontal }
    fn jumping(&self) -> bool { self.jumping }
    fn was_in_powder_snow(&self) -> bool { self.was_snow }
    fn can_walk_powder_snow(&mut self) -> R<bool> { Ok(self.boots) }
    fn levitation_amplifier(&mut self) -> R<Option<i32>> { Ok(self.fx.levit) }
    fn is_client_side(&mut self) -> R<bool> { Ok(false) }
    fn has_chunk_at(&mut self, _: BlockPos) -> R<bool> { Ok(true) }
    fn effective_gravity(&mut self) -> R<f64> { living_motion::effective_gravity(self) }
    fn y(&self) -> f64 { self.pos.y }
    fn minimum_y(&mut self) -> R<i32> { Ok(-64) }
    fn discard_friction(&mut self) -> R<bool> { Ok(false) }
    fn air_drag_modifier(&mut self) -> R<f64> { Ok(self.fx.attr.drag) }
    fn omnidirectional_air_mover(&mut self) -> R<bool> { Ok(false) }
}
impl living_motion::LivingMotionWorld for W<'_> {
    type Error = ();
    fn velocity(&self) -> Vec3 { self.vel }
    fn set_velocity(&mut self, v: Vec3) -> R<()> { self.vel = v; Ok(()) }
    fn jump_strength(&mut self) -> R<f64> { Ok(self.fx.attr.jump) }
    fn block_jump_factor(&mut self) -> R<f32> { let l = self.location(); movement_support::block_jump_factor(self, l) }
    fn has_jump_boost(&mut self) -> R<bool> { Ok(self.fx.jump.is_some()) }
    fn jump_boost_amplifier(&mut self) -> R<i32> { self.fx.jump.ok_or(()) }
    fn sprinting(&mut self) -> R<bool> { Ok(self.sprinting) }
    fn yaw(&mut self) -> R<f32> { Ok(self.yaw) }
    fn mark_needs_sync(&mut self) {}
    fn no_gravity(&mut self) -> R<bool> { Ok(false) }
    fn gravity_attribute(&mut self) -> R<f64> { Ok(self.fx.attr.gravity) }
    fn has_slow_falling(&mut self) -> R<bool> { Ok(self.fx.slowfall) }
    fn controlling_passenger_is_player(&mut self) -> R<bool> { Ok(false) }
    fn speed(&mut self) -> R<f32> { Ok(self.attr_speed()) }
    fn omnidirectional_air_mover(&mut self) -> R<bool> { Ok(false) }
    fn air_drag_modifier(&mut self) -> R<f64> { Ok(self.fx.attr.drag) }
}
impl movement_support::MovementBlockWorld for W<'_> {
    type Error = ();
    type State = u32;
    fn block_state(&mut self, p: BlockPos) -> R<u32> { Ok(self.block(p)) }
    fn is_fence(&mut self, _: u32) -> R<bool> { Ok(false) }
    fn is_wall(&mut self, _: u32) -> R<bool> { Ok(false) }
    fn is_fence_gate(&mut self, _: u32) -> R<bool> { Ok(false) }
    fn is_water(&mut self, k: u32) -> R<bool> { Ok((WATER..=FALLING).contains(&k)) }
    fn is_bubble_column(&mut self, k: u32) -> R<bool> { Ok(k == UP || k == DRAG) }
    fn jump_factor(&mut self, k: u32) -> R<f32> { Ok(if k == HONEY { 0.5 } else { 1.0 }) }
    fn speed_factor(&mut self, k: u32) -> R<f32> { Ok(if k == HONEY || k == SOUL { 0.4 } else { 1.0 }) }
}
impl fluid_flow::FluidFlowWorld for W<'_> {
    type Error = ();
    type Block = u32;
    fn fluid(&mut self, p: BlockPos) -> R<fluid::FluidState> { Ok(self.state_at(p)) }
    fn block(&mut self, p: BlockPos) -> R<u32> { Ok(W::block(self, p)) }
    fn blocks_fluid_flow(&self, k: u32) -> bool { matches!(k, STONE | SOUL | HONEY | ICE | SLIME | SOUL_SOIL) }
    fn is_ice_class(&self, k: u32) -> bool { k == ICE }
    fn is_face_sturdy(&mut self, k: u32, _: BlockPos, _: horizon_core::geometry::Direction) -> R<bool> { Ok(matches!(k, STONE | SOUL | ICE)) }
}
impl entity_fluid::CurrentTarget for W<'_> {
    type Error = ();
    fn is_player_class(&self) -> bool { true }
    fn velocity(&mut self) -> R<Vec3> { Ok(self.vel) }
    fn add_delta_movement(&mut self, d: Vec3) -> R<()> { self.vel = self.vel.add_vector(d); Ok(()) }
}
impl entity_fluid_tick::EntityFluidTickWorld for W<'_> {
    fn is_pushed_by_fluid(&mut self) -> R<bool> { Ok(self.currents) }
    fn first_tick(&self) -> bool { true } // no splashes
    fn water_splash(&mut self, _: Option<BlockPos>) -> R<()> { Ok(()) }
}
struct Tags;
impl entity_fluid::FluidMembership for Tags {
    fn fluid_in_tag(&self, f: fluid::FluidKind, t: entity_fluid::FluidTagId) -> bool { f.same_family(if t == WATER_TAG { fluid::FluidKind::Water } else { fluid::FluidKind::Lava }) }
}
impl entity_fluid::FluidMembership for W<'_> {
    fn fluid_in_tag(&self, f: fluid::FluidKind, t: entity_fluid::FluidTagId) -> bool { Tags.fluid_in_tag(f, t) }
}
impl entity_fluid::FluidInteractionWorld for W<'_> {
    type Error = ();
    type Chunk = ();
    fn interaction_box(&mut self) -> R<Option<Aabb>> { Ok(Some(self.bounds(self.pos).deflate(Vec3::new(0.001, 0.001, 0.001)))) }
    fn loaded_chunk(&mut self, _: i32, _: i32) -> R<Option<()>> { Ok(Some(())) }
    fn chunk_sections(&mut self, _: ()) -> R<entity_fluid::FluidSections<'_>> { Ok(entity_fluid::FluidSections { minimum_section_y: -4, has_fluid: &[true; 24] }) }
    fn bounding_box_min_y(&self) -> f64 { self.pos.y }
    fn block_x(&self) -> i32 { at(self.pos).x }
    fn eye_y(&mut self) -> R<f64> { Ok(self.pos.y + f64::from(self.eye_height())) }
    fn block_z(&self) -> i32 { at(self.pos).z }
    fn fluid_state(&mut self, p: BlockPos) -> R<fluid::FluidState> { Ok(self.state_at(p)) }
    // fluid.rs height_at, camera_height_at: full under the same fluid; the eyes see a source full under a solid block too
    fn fluid_height(&mut self, s: fluid::FluidState, p: BlockPos) -> R<f32> {
        Ok(if self.state_at(BlockPos::new(p.x, p.y + 1, p.z)).kind.same_family(s.kind) { 1.0 } else { s.own_height() })
    }
    fn camera_height(&mut self, s: fluid::FluidState, p: BlockPos) -> R<f32> {
        if s.is_source() && matches!(self.block(BlockPos::new(p.x, p.y + 1, p.z)), STONE | SOUL | ICE) { Ok(1.0) }
        else { entity_fluid::FluidInteractionWorld::fluid_height(self, s, p) }
    }
    fn flow(&mut self, s: fluid::FluidState, p: BlockPos) -> R<Vec3> { fluid_flow::flow_at(self, s, p) }
    // motion/fluids.rs flow_scale
    fn flow_scale(&mut self, f: fluid::FluidKind) -> R<f64> {
        Ok(if f.same_family(fluid::FluidKind::Water) { 0.014 } else if self.fx.fast_lava { 0.007 } else { 0.0023333333333333335 })
    }
}
impl living_fluid::LivingFluidWorld for W<'_> {
    fn in_water(&mut self) -> R<bool> { Ok(self.in_water) }
    fn sprinting(&mut self) -> R<bool> { Ok(self.sprinting) }
    fn water_slow_down(&mut self) -> R<f32> { Ok(0.8) }
    fn water_movement_efficiency(&mut self) -> R<f64> { Ok(self.fx.efficiency()) }
    fn dolphins_grace(&mut self) -> R<bool> { Ok(self.fx.dolphin) }
    fn fluid_height(&mut self, _: living_fluid::TravelFluidTag) -> R<f64> { Ok(self.fluids.fluid_height(&Tags, LAVA_TAG)) }
    fn fluid_jump_threshold(&mut self) -> R<f64> { Ok(swimming::fluid_jump_threshold(self.eye_height())) }
    fn is_free(&mut self, v: Vec3) -> R<bool> { let b = self.bounds(self.pos).move_by(v); Ok(self.collect(b).is_empty() && !Self::cells(b, |p| self.liquid_at(p))) }
    fn is_vehicle(&mut self) -> R<bool> { Ok(false) }
    fn can_float_while_ridden(&mut self) -> R<bool> { Ok(false) }
    fn swimming(&mut self) -> R<bool> { Ok(self.swimming) }
}
impl edge_backoff::EdgeBackoffWorld for W<'_> {
    type Error = ();
    fn max_up_step(&mut self) -> R<f32> { Ok(self.fx.attr.step as f32) }
    fn staying_on_ground_surface(&mut self) -> R<bool> { Ok(self.shift) }
    fn on_ground(&mut self) -> R<bool> { Ok(self.ground) }
    fn no_collision(&mut self, b: Aabb) -> R<bool> { Ok(self.collect(b).is_empty()) }
}
impl EntityMoveWorld for W<'_> {
    type Error = ();
    fn no_physics(&self) -> bool { false }
    fn position(&self) -> Vec3 { self.pos }
    fn set_position(&mut self, p: Vec3) -> R<()> { self.pos = p; Ok(()) }
    fn record_movement(&mut self, _: MoverType, _: Vec3) -> R<()> { Ok(()) }
    fn collision_flags(&self) -> CollisionFlags { self.flags }
    fn set_collision_flags(&mut self, f: CollisionFlags) { self.flags = f }
    fn limit_piston_movement(&mut self, v: Vec3) -> R<Vec3> { Ok(v) }
    fn stuck_multiplier(&self) -> Vec3 { self.stuck }
    fn set_stuck_multiplier(&mut self, v: Vec3) { self.stuck = v }
    fn velocity(&mut self) -> R<Vec3> { Ok(self.vel) }
    fn set_velocity(&mut self, v: Vec3) -> R<()> { self.vel = v; Ok(()) }
    fn back_off_edge(&mut self, v: Vec3, _: MoverType) -> R<Vec3> {
        let input = edge_backoff::EdgeBackoffInput { movement: v, bounds: self.bounds(self.pos), flying: false,
            self_or_player: true, fall_distance: self.fall, query_budget: 10000 };
        edge_backoff::back_off_from_edge(self, input).map_err(|_| ())
    }
    fn collide(&mut self, v: Vec3) -> R<Vec3> {
        let b = self.bounds(self.pos);
        let g = self.ground;
        try_resolve_step_movement(v, b, self.fx.attr.step as f32, g, |q| Ok(self.collect(q)))
    }
    fn movement_history(&mut self) -> &mut MovementHistory { &mut self.history }
    fn locally_authoritative(&mut self) -> R<bool> { Ok(true) }
    fn set_on_ground_with_movement(&mut self, below: bool, h: bool, m: Vec3) -> R<()> {
        self.ground = below;
        let mut gs = self.gs;
        let r = gs.set_with_movement(below, h, self.bounds(self.pos), Some(m), |q| Ok(self.supporting(q)));
        self.gs = gs;
        r
    }
    // motion.rs horizontal_collision_minor
    fn minor_horizontal_collision(&mut self, m: Vec3) -> R<bool> {
        use horizon_core::geometry::trig;
        let rad = self.yaw * (std::f32::consts::PI / 180.0);
        let (sin, cos) = (f64::from(trig::sin(f64::from(rad))), f64::from(trig::cos(f64::from(rad))));
        let (x, z) = (f64::from(self.input[0]), f64::from(self.input[1]));
        let (gx, gz) = (x * cos - z * sin, z * cos + x * sin);
        let (a, b) = (gx * gx + gz * gz, m.x * m.x + m.z * m.z);
        if a < f64::from(1.0e-5_f32) || b < f64::from(1.0e-5_f32) { return Ok(false) }
        Ok(horizon_core::jmath::acos((gx * m.x + gz * m.z) / (a * b).sqrt()) < f64::from(0.13962634_f32))
    }
    fn legacy_on_position(&mut self) -> R<BlockPos> { let (p, s) = (self.pos, self.gs.supporting_block); movement_support::support_position(self, p, s, movement_support::LEGACY_SUPPORT_OFFSET) }
    fn block_state(&mut self, p: BlockPos) -> R<registry::BlockStateId> { Ok(registry::BlockStateId(self.block(p))) }
    fn can_simulate(&mut self) -> R<bool> { Ok(true) }
    fn restitute(&mut self, block: registry::BlockStateId, x: bool, z: bool, resolved: Vec3) -> R<()> {
        let input = movement_restitution::RestitutionInput { block, collided_x: x, collided_z: z, vertical_collision: self.flags.vertical,
            collision_below: self.flags.below, living: true, resolved_movement: resolved, fall_distance: self.fall };
        movement_restitution::restitute_movement(self, input)
    }
    fn client_side(&mut self) -> R<bool> { Ok(false) }
    fn movement_emission(&mut self) -> R<movement_emission::MovementEmission> { Ok(movement_emission::MovementEmission) }
    fn passenger(&mut self) -> R<bool> { Ok(false) }
    fn apply_movement_emission(&mut self, _: movement_emission::MovementEmission, _: Vec3, _: BlockPos, _: registry::BlockStateId) -> R<()> { Ok(()) }
    fn block_speed_factor(&mut self) -> R<f32> { let (l, g) = (self.location(), self.gliding); movement_support::player_block_speed_factor(self, l, g, self.fx.attr.efficiency as f32) }
}

// motion.rs impl RestitutionWorld
impl movement_restitution::RestitutionWorld for W<'_> {
    type Error = ();
    fn suppressing_bounce(&mut self) -> R<bool> { Ok(self.shift) }
    fn entity_bounciness(&mut self) -> R<f64> { Ok(self.fx.attr.bounce) }
    fn velocity(&mut self) -> R<Vec3> { Ok(self.vel) }
    fn effective_gravity(&mut self) -> R<f64> { living_motion::effective_gravity(self) }
    fn block_suppresses_bounce(&mut self, k: registry::BlockStateId) -> R<bool> { Ok(k.0 == HONEY) }
    fn block_bounce_restitution(&mut self, k: registry::BlockStateId) -> R<f32> { Ok(match k.0 { SLIME => 1.0, BED | SHELF => 0.75, _ => 0.0 }) }
    fn air_drag(&mut self) -> R<f32> { living_motion::air_drag(self) }
    fn movement_support_position(&mut self) -> R<BlockPos> { Ok(at(self.pos)) }
    fn bounce_on(&mut self, _: registry::BlockStateId, _: BlockPos, _: f64, v: Vec3) -> R<Vec3> { Ok(v) }
    fn bounce_event(&mut self) -> R<()> { Ok(()) }
    fn mark_position_for_sync(&mut self) {}
    fn set_velocity(&mut self, v: Vec3) -> R<()> { self.vel = v; Ok(()) }
}
struct Case { name: &'static str, pos: [f64; 3], yaw: f32, boots: bool, blocks: Vec<([i32; 3], u32)>, keys: Vec<(u32, u32)> }
fn column(x: i32, z: i32, y0: i32, y1: i32, k: u32) -> Vec<([i32; 3], u32)> { (y0..=y1).map(|y| ([x, y, z], k)).collect() }
fn block(x: [i32; 2], y: [i32; 2], z: [i32; 2], k: u32) -> Vec<([i32; 3], u32)> {
    let mut v = vec![];
    for a in x[0]..=x[1] { for b in y[0]..=y[1] { for c in z[0]..=z[1] { v.push(([a, b, c], k)) } } }
    v
}
fn cases() -> Vec<Case> {
    // a wall of stone to the south, z = 1, 6 high, with something on it
    let wall = |k: u32| { let mut v = block([-1, 1], [64, 69], [1, 1], STONE); v.extend(column(0, 0, 64, 69, k)); v };
    let mut v = vec![];
    let mut c = |name, pos, yaw, boots, blocks: Vec<([i32; 3], u32)>, keys: &[(u32, u32)]| v.push(Case { name, pos, yaw, boots, blocks, keys: keys.to_vec() });
    c("ladder up and over", [0.5, 64.0, -0.7], 0.0, false, wall(LADDER_N), &[(FWD, 90)]);
    c("ladder down", [0.5, 69.5, 0.4], 0.0, false, wall(LADDER_N), &[(0, 60)]);
    c("ladder holding still", [0.5, 68.3, 0.4], 0.0, false, wall(LADDER_N), &[(0, 10), (SNEAK, 30), (0, 10), (SNEAK | FWD, 20)]);
    c("ladder by jumping", [0.5, 64.0, 0.3], 0.0, false, wall(LADDER_N), &[(JUMP, 40), (0, 20)]);
    c("ladder sideways", [0.45, 66.0, 0.4], 37.0, false, wall(LADDER_N), &[(LEFT | FWD, 25), (LEFT | BACK, 15)]);
    c("vine", [0.4, 64.0, 0.1], 11.0, false, wall(VINE), &[(FWD, 60), (0, 10), (SNEAK, 10), (BACK, 30)]);
    c("caught by a ladder", [0.5, 90.0, 0.4], 0.0, false, wall(LADDER_N), &[(0, 100)]);
    let mut b = wall(LADDER_N);
    b.push(([0, 69, 0], TRAP_N));
    c("open trapdoor over a ladder", [0.5, 64.0, 0.3], 0.0, false, b.clone(), &[(FWD, 80)]);
    b.push(([0, 69, 0], TRAP_S));
    c("open trapdoor facing away", [0.5, 64.0, 0.45], 0.0, false, b, &[(FWD, 80)]);
    let mut b = block([-1, 1], [64, 69], [1, 1], STONE);
    b.push(([0, 66, 0], TRAP_N));
    c("open trapdoor over nothing", [0.5, 66.2, 0.4], 0.0, false, b, &[(FWD, 30)]);
    let tower = |k| { let mut v = column(0, 0, 64, 68, SCAF); v.extend(block([1, 3], [68, 68], [0, 0], k)); v };
    c("scaffolding up, across, down", [0.5, 64.0, 0.5], -90.0, false, tower(SCAF_LOW), &[(JUMP, 40), (0, 20), (FWD, 25), (0, 5), (SNEAK, 40)]);
    c("scaffolding down", [0.5, 69.0, 0.5], -90.0, false, tower(SCAF_LOW), &[(0, 5), (SNEAK, 25), (0, 15), (SNEAK, 40)]);
    c("scaffolding without a floor", [2.5, 69.0, 0.5], -90.0, false, tower(SCAF_MID), &[(0, 5), (SNEAK, 40)]);
    c("the floor of hanging scaffolding", [2.5, 68.2, 0.5], -90.0, false, tower(SCAF_LOW), &[(0, 10), (JUMP, 20), (0, 10), (SNEAK, 40)]);
    c("landing on scaffolding", [0.5, 80.0, 0.5], 0.0, false, tower(SCAF_LOW), &[(0, 60)]);
    let snow = || block([-3, 3], [64, 67], [-3, 3], SNOW);
    c("sinking into powder snow", [0.5, 68.0, 0.5], 20.0, false, snow(), &[(0, 30), (FWD, 30), (JUMP, 10), (0, 40)]);
    c("falling into powder snow", [0.5, 75.0, 0.5], 20.0, false, snow(), &[(0, 60)]);
    c("boots on powder snow", [0.5, 68.0, 0.5], 20.0, true, snow(), &[(FWD, 10), (0, 5), (SNEAK, 30), (0, 10), (JUMP, 60), (FWD, 20)]);
    c("boots, a deep fall", [0.5, 75.0, 0.5], 20.0, true, snow(), &[(0, 60), (JUMP, 50)]);
    c("beside powder snow", [0.5, 64.0, -5.0], 0.0, false, snow(), &[(FWD, 60)]);
    c("cobweb", [0.5, 70.0, 0.5], 30.0, false, block([-1, 1], [64, 67], [-1, 1], WEB), &[(0, 40), (FWD, 60), (JUMP, 20)]);
    c("berry bushes", [0.5, 64.0, -4.0], 0.0, false, block([-1, 1], [64, 64], [-2, 2], BERRY), &[(FWD, 60), (JUMP | FWD, 30)]);
    c("eating while walking", [0.5, 64.0, 0.5], 33.0, false, vec![], &[(FWD, 15), (USE | FWD, 30), (USE | LEFT | FWD, 15), (FWD | LEFT, 10), (USE | BACK, 10), (USE | SNEAK | FWD, 20), (USE | JUMP | FWD, 20)]);
    c("items of other speeds", [0.5, 64.0, 0.5], -71.0, false, vec![], &[(2 * USE | FWD, 20), (2 * USE | LEFT | BACK, 15), (3 * USE | FWD, 15), (4 * USE | FWD | LEFT, 20), (2 * USE | SNEAK | LEFT, 20)]);
    c("eating on a ladder", [0.5, 64.0, 0.3], 0.0, false, wall(LADDER_N), &[(USE | FWD, 60)]);
    v
}
/// swim.bin: keys, pitch, ticks
struct Swim { name: &'static str, pos: [f64; 3], yaw: f32, blocks: Vec<([i32; 3], u32)>, keys: Vec<(u32, f32, u32)> }
fn swims() -> Vec<Swim> {
    let mut v = vec![];
    let mut c = |name, pos, yaw, blocks: Vec<([i32; 3], u32)>, keys: &[(u32, f32, u32)]| v.push(Swim { name, pos, yaw, blocks, keys: keys.to_vec() });
    // a basin of stone, water from 64 to 69 in it, walls up to 69
    let pool = || { let mut v = block([-5, 5], [64, 69], [-5, 14], STONE); v.extend(block([-4, 4], [64, 69], [-4, 13], WATER)); v };
    const R: u32 = FWD | SPRINT;
    c("sprinting on land", [0.5, 64.0, 0.5], 25.0, vec![], &[(FWD, 0.0, 5), (R, 0.0, 15), (FWD, 0.0, 10), (R | JUMP, 0.0, 30), (FWD | LEFT, 0.0, 10), (0, 0.0, 10), (R | SNEAK, 0.0, 10), (R, 0.0, 10), (SNEAK | FWD, 0.0, 10)]);
    c("sprinting into a wall", [0.5, 64.0, -2.0], 5.0, block([-3, 3], [64, 66], [2, 2], STONE), &[(R, 0.0, 30), (FWD, 0.0, 5)]);
    c("grazing a wall", [0.5, 64.0, 0.5], 4.0, block([-1, -1], [64, 66], [-3, 14], STONE), &[(R, 0.0, 45)]);
    c("wading and diving", [0.5, 70.0, -3.5], 0.0, pool(), &[(0, 0.0, 25), (R, 10.0, 60), (R, 60.0, 20), (R, -40.0, 30), (0, -40.0, 10)]);
    c("swimming down and up", [0.5, 66.0, -3.5], 3.0, pool(), &[(0, 0.0, 3), (R, 30.0, 25), (R, 5.0, 20), (R, -30.0, 60), (R | JUMP, -30.0, 20)]);
    c("at the surface", [0.5, 68.0, -3.5], -4.0, pool(), &[(0, 0.0, 2), (R, 0.0, 20), (R, -20.0, 30), (R | JUMP, 0.0, 40), (R, 12.0, 40)]);
    c("out on a bank", [0.5, 67.5, 8.0], 0.0, { let mut v = pool(); v.extend(block([-5, 5], [69, 69], [14, 18], STONE)); v }, &[(0, 0.0, 2), (R, -5.0, 60), (R | JUMP, -5.0, 40)]);
    c("a swimmer that lets go", [0.5, 67.0, -3.5], 0.0, pool(), &[(0, 0.0, 2), (R, 0.0, 15), (SPRINT, 0.0, 5), (R, 0.0, 15), (SNEAK, 0.0, 20), (BACK, 0.0, 5), (R | SNEAK, 0.0, 15)]);
    c("sideways with an item", [0.5, 67.0, -3.5], 15.0, pool(), &[(0, 0.0, 2), (R, 0.0, 10), (USE | R | LEFT, 0.0, 20), (R | LEFT, -10.0, 15)]);
    // a tunnel one high: water, then dry, then the open
    let tunnel = || { let mut v = pool(); v.extend(block([-3, 3], [64, 70], [14, 24], STONE)); v.extend(block([0, 0], [64, 64], [14, 24], AIR));
        v.extend(block([0, 0], [64, 64], [14, 16], WATER)); v };
    c("through a tunnel", [0.5, 64.2, 8.5], 0.0, tunnel(), &[(0, 0.0, 2), (R, 0.0, 70), (FWD, 0.0, 60), (R, 0.0, 40), (R | JUMP, 0.0, 30), (SNEAK | FWD, 0.0, 15), (0, 0.0, 10)]);
    c("crawling and stopping", [0.5, 64.2, 11.5], 0.0, tunnel(), &[(0, 0.0, 2), (R, 0.0, 45), (0, 0.0, 10), (BACK, 0.0, 30), (JUMP, 0.0, 20)]);
    // slabs of room: 1.6 high crouches, and coming out stands up
    c("under a low ceiling", [0.5, 64.0, 0.5], 0.0, { let mut v = block([-1, 1], [65, 67], [3, 6], STONE); v.push(([0, 65, 8], STONE)); v }, &[(R, 0.0, 20), (FWD | SNEAK, 0.0, 30)]);
    c("falling into a pool", [0.5, 85.0, 0.5], 0.0, pool(), &[(0, 0.0, 40), (R, 40.0, 30), (JUMP, 0.0, 60)]);
    // the eyes in water and the feet dry: a sprint, and no swimming until the feet are in it too
    c("water at head height", [0.5, 64.0, 0.5], 0.0, { let mut v = block([-2, 2], [65, 66], [2, 12], WATER); v.extend(block([-2, 2], [64, 64], [8, 12], WATER)); v }, &[(R, 0.0, 70), (FWD, 0.0, 20)]);
    c("a pool of one block", [0.5, 64.0, 0.5], 0.0, block([-4, 4], [64, 64], [2, 9], WATER).into_iter().chain(block([-5, 5], [64, 64], [10, 10], STONE)).chain(block([-5, -5], [64, 64], [1, 10], STONE)).chain(block([5, 5], [64, 64], [1, 10], STONE)).collect(), &[(R, 0.0, 60), (R | JUMP, 0.0, 30)]);
    v
}
/// glide.bin: keys, pitch, yaw, ticks
struct Glide { name: &'static str, pos: [f64; 3], blocks: Vec<([i32; 3], u32)>, keys: Vec<(u32, f32, f32, u32)> }
fn glides() -> Vec<Glide> {
    let mut v = vec![];
    let mut c = |name, pos, blocks: Vec<([i32; 3], u32)>, keys: &[(u32, f32, f32, u32)]| v.push(Glide { name, pos, blocks, keys: keys.to_vec() });
    let tower = |y: i32| block([-1, 1], [y, y], [-8, 0], STONE);
    const R: u32 = FWD | SPRINT;
    c("off a tower and down", [0.5, 97.0, -2.5], tower(96), &[(FWD, 0.0, 0.0, 22), (FWD | JUMP, 0.0, 0.0, 3), (FWD, 5.0, 0.0, 30), (0, 35.0, 10.0, 12), (0, -25.0, 20.0, 20), (LEFT, 10.0, 160.0, 40), (0, 3.0, 200.0, 160), (FWD, 0.0, 200.0, 20)]);
    c("steep looks", [0.5, 150.0, -2.5], tower(149), &[(R, 0.0, 0.0, 22), (R | JUMP, 0.0, 0.0, 2), (0, 90.0, 0.0, 8), (0, -90.0, 0.0, 15), (0, 44.9, 45.0, 6), (0, 45.1, 45.0, 6), (0, 60.0, 90.0, 6), (0, -46.0, 100.0, 15), (0, 17.1, -120.0, 12), (0, 17.3, -170.0, 12), (0, -80.0, 77.0, 8), (0, 0.0, 77.0, 60)]);
    c("a hop on landing", [0.5, 72.0, -2.5], tower(71), &[(R, 0.0, 0.0, 20), (R | JUMP, 0.0, 0.0, 2), (R, 20.0, 0.0, 8), (R, -10.0, 0.0, 6), (R | JUMP, 10.0, 0.0, 30), (R, 10.0, 0.0, 10), (R | JUMP, 10.0, 0.0, 4), (R, 10.0, 0.0, 20)]);
    c("into a wall", [0.5, 97.0, -2.5], { let mut v = tower(96); v.extend(block([-4, 4], [64, 100], [28, 28], STONE)); v }, &[(R, 0.0, 0.0, 22), (R | JUMP, 0.0, 0.0, 2), (0, 50.0, 0.0, 14), (0, -5.0, 0.0, 40), (0, 0.0, 180.0, 60)]);
    c("along a wall", [0.5, 90.0, -2.5], { let mut v = tower(89); v.extend(block([2, 2], [64, 91], [1, 40], STONE)); v }, &[(R, 0.0, 0.0, 22), (R | JUMP, 0.0, 0.0, 2), (0, 20.0, -20.0, 40), (0, 0.0, -70.0, 40)]);
    c("into water", [0.5, 85.0, -2.5], { let mut v = tower(84); v.extend(block([-5, 5], [64, 69], [4, 30], STONE)); v.extend(block([-4, 4], [64, 69], [5, 29], WATER)); v }, &[(R, 0.0, 0.0, 22), (R | JUMP, 0.0, 0.0, 2), (R, 40.0, 0.0, 40), (JUMP, 0.0, 0.0, 50), (0, 0.0, 0.0, 5), (R | JUMP, 0.0, 0.0, 30)]);
    c("caught by a ladder", [0.5, 85.0, -2.5], { let mut v = tower(84); v.extend(block([-2, 2], [64, 90], [9, 9], STONE)); v.extend(block([-2, 2], [64, 90], [8, 8], LADDER_N)); v }, &[(R, 0.0, 0.0, 22), (R | JUMP, 0.0, 0.0, 2), (0, 20.0, 0.0, 40), (JUMP, 0.0, 0.0, 10), (0, 0.0, 0.0, 10)]);
    c("a glider that breaks", [0.5, 97.0, -2.5], tower(96), &[(R, 0.0, 0.0, 22), (R | JUMP, 0.0, 0.0, 2), (0, 5.0, 0.0, 30), (NO_GLIDER, 5.0, 0.0, 10), (NO_GLIDER | JUMP, 5.0, 0.0, 5), (0, 5.0, 0.0, 3), (JUMP, 5.0, 0.0, 30), (SNEAK, 5.0, 0.0, 60)]);
    c("a key held from the ground", [0.5, 97.0, -2.5], tower(96), &[(0, 0.0, 0.0, 2), (R | JUMP, 0.0, 0.0, 26), (R, 0.0, 0.0, 2), (R | JUMP, 0.0, 0.0, 8), (R, -8.0, 0.0, 30)]);
    c("into a low tunnel", [0.5, 70.0, -2.5], { let mut v = tower(69); v.extend(block([-3, 3], [64, 72], [16, 26], STONE)); v.extend(block([-3, 3], [66, 66], [16, 26], AIR)); v }, &[(R, 0.0, 0.0, 22), (R | JUMP, 0.0, 0.0, 2), (R, 14.0, 0.0, 40), (R, 0.0, 0.0, 60), (0, 0.0, 0.0, 5)]);
    const N: u32 = NO_GLIDER;
    c("riptide from the ground", [0.5, 64.0, -2.5], vec![], &[(N, 0.0, 0.0, 3), (N | SPIN, 0.0, 0.0, 1), (N, 0.0, 0.0, 30), (N | SNEAK | SPIN, 0.0, 0.0, 1), (N | SNEAK, 0.0, 0.0, 40)]);
    c("riptide against a wall", [0.5, 64.0, -2.5], block([-1, 1], [64, 70], [4, 4], STONE), &[(N, 0.0, 0.0, 3), (N | SPIN, 0.0, 0.0, 1), (N, 0.0, 0.0, 30)]);
    c("riptide under a ceiling", [0.5, 64.0, -2.5], block([-1, 1], [65, 65], [-1, 12], STONE), &[(N, 0.0, 0.0, 3), (N | SPIN, 0.0, 0.0, 1), (N, 0.0, 0.0, 25), (N | FWD, 0.0, 0.0, 60)]);
    c("riptide into a glide", [0.5, 64.0, -2.5], vec![], &[(0, 0.0, 0.0, 3), (SPIN, 0.0, 0.0, 1), (0, 0.0, 0.0, 6), (JUMP, 0.0, 0.0, 2), (0, 0.0, 0.0, 20)]);
    c("a long fall first", [0.5, 170.0, -2.5], tower(169), &[(FWD, 0.0, 0.0, 60), (JUMP, 0.0, 0.0, 2), (0, 0.0, 0.0, 40), (0, 80.0, 0.0, 60), (0, 0.0, 0.0, 40)]);
    const F: u32 = FEATHER;
    c("a glide with slow falling", [0.5, 97.0, -2.5], tower(96), &[(R, 0.0, 0.0, 22), (F | JUMP, 0.0, 0.0, 2), (F, 5.0, 0.0, 40), (F, 60.0, 20.0, 20), (F, -30.0, 20.0, 30), (0, 10.0, 20.0, 10), (F, 10.0, 20.0, 40), (F | SNEAK, 80.0, 20.0, 60)]);
    v
}
/// effects.bin: keys, pitch, yaw, effects, ticks
struct Effects { name: String, pos: [f64; 3], blocks: Vec<([i32; 3], u32)>, keys: Vec<(u32, f32, f32, Fx, u32)> }
fn effects() -> Vec<Effects> {
    let mut v = vec![];
    let mut c = |name: &str, pos, blocks: Vec<([i32; 3], u32)>, keys: &[(u32, f32, f32, Fx, u32)]| v.push(Effects { name: name.into(), pos, blocks, keys: keys.to_vec() });
    const N: Fx = NO_FX;
    const R: u32 = FWD | SPRINT;
    let speed = |a: i32| Fx { mult: 1.0 + 0.2 * f64::from(a + 1), ..N };
    let slow = |a: i32| Fx { mult: 1.0 - 0.15 * f64::from(a + 1), ..N };
    let jump = |a: i32| Fx { jump: Some(a), ..N };
    let levit = |a: i32| Fx { levit: Some(a), ..N };
    let feather = Fx { slowfall: true, ..N };
    let depth = |d: u32| Fx { depth: d, ..N };
    let dolphin = Fx { dolphin: true, ..N };
    let pool = |k: u32| { let mut v = block([-5, 5], [64, 69], [-5, 14], STONE); v.extend(block([-4, 4], [64, 69], [-4, 13], k)); v };
    c("speed", [0.5, 64.0, 0.5], vec![], &[(FWD, 0.0, 20.0, speed(1), 20), (R, 0.0, 20.0, speed(1), 20), (R | JUMP, 0.0, 20.0, speed(4), 30), (FWD | SNEAK, 0.0, -50.0, speed(0), 20), (0, 0.0, 0.0, speed(0), 5)]);
    c("slowness", [0.5, 64.0, 0.5], vec![], &[(FWD, 0.0, 20.0, slow(0), 20), (R, 0.0, 20.0, slow(3), 20), (R | JUMP, 0.0, 20.0, slow(1), 30), (FWD | LEFT, 0.0, 0.0, slow(6), 10), (FWD, 0.0, 0.0, Fx { mult: 1.4 * 0.7, ..N }, 10)]);
    c("freezing", [0.5, 64.0, 0.5], vec![], &[(FWD, 0.0, 20.0, Fx { add: f64::from(-0.05f32), ..N }, 20), (R, 0.0, 20.0, Fx { add: f64::from(-0.05f32), mult: 1.2, ..N }, 20)]);
    c("jump boost", [0.5, 64.0, 0.5], block([3, 3], [64, 65], [-2, 12], STONE), &[(JUMP, 0.0, 0.0, jump(0), 40), (JUMP, 0.0, 0.0, jump(1), 40), (R | JUMP, 0.0, 0.0, jump(9), 60), (JUMP | FWD, 0.0, -90.0, jump(1), 40), (JUMP, 0.0, 0.0, Fx { slowfall: true, ..jump(2) }, 60)]);
    c("levitation", [0.5, 64.0, 0.5], vec![], &[(0, 0.0, 0.0, levit(0), 40), (FWD, 0.0, 30.0, levit(5), 40), (R, 0.0, 30.0, N, 20), (SNEAK, 0.0, 30.0, levit(0), 20), (0, 0.0, 30.0, N, 60)]);
    c("levitation under a ceiling", [0.5, 64.0, 0.5], block([-3, 3], [70, 70], [-3, 6], STONE), &[(0, 0.0, 0.0, levit(2), 60), (FWD, 0.0, 0.0, levit(2), 60)]);
    c("levitation out of water", [0.5, 65.0, 0.5], pool(WATER), &[(0, 0.0, 0.0, levit(3), 80), (0, 0.0, 0.0, N, 40)]);
    c("slow falling", [0.5, 90.0, 0.5], vec![], &[(0, 0.0, 0.0, feather, 60), (FWD, 0.0, 0.0, feather, 60), (0, 0.0, 0.0, N, 10), (0, 0.0, 0.0, feather, 60), (R | JUMP, 0.0, 0.0, feather, 80)]);
    c("slow falling into water", [0.5, 74.0, 0.5], pool(WATER), &[(0, 0.0, 0.0, feather, 120), (R, 20.0, 0.0, feather, 40), (JUMP, 0.0, 0.0, feather, 40), (0, 0.0, 0.0, feather, 40), (0, 0.0, 0.0, N, 20)]);
    let mut b = block([-1, 1], [64, 72], [1, 1], STONE); b.extend(column(0, 0, 64, 72, LADDER_N));
    c("slow falling on a ladder", [0.5, 72.0, 0.4], b, &[(0, 0.0, 0.0, feather, 40), (FWD, 0.0, 0.0, feather, 30), (0, 0.0, 0.0, levit(1), 20)]);
    // a stream along z: a source at -8, then levels 1 to 7
    let stream = |x: [i32; 2]| { let mut v = block([x[0] - 1, x[1] + 1], [64, 65], [-9, 0], STONE); v.extend(block([x[0], x[1]], [65, 65], [-8, 0], AIR));
        v.extend(block(x, [64, 64], [-8, -8], WATER)); for i in 1..=7 { v.extend(block(x, [64, 64], [i - 8, i - 8], FLOW + i as u32)) } v.extend(block(x, [64, 64], [0, 0], AIR)); v };
    c("a stream", [0.5, 64.0, -7.5], stream([0, 0]), &[(0, 0.0, 0.0, N, 120)]);
    c("against a stream", [0.6, 64.0, -2.5], stream([0, 1]), &[(FWD, 0.0, 170.0, N, 60), (SNEAK, 0.0, 170.0, N, 30), (R, 0.0, 180.0, N, 40), (JUMP, 0.0, 180.0, N, 40)]);
    c("a stream with depth strider", [0.5, 64.0, -7.5], stream([0, 1]), &[(0, 0.0, 0.0, depth(3), 40), (FWD, 0.0, 200.0, depth(3), 40), (FWD, 0.0, 200.0, depth(1), 40)]);
    let mut b = pool(AIR); b.extend(block([0, 0], [64, 74], [0, 0], FALLING)); b.extend(block([1, 1], [64, 75], [0, 0], STONE)); b.push(([0, 75, 0], WATER));
    for (x, z, l) in [(-1, 0, 1), (0, 1, 1), (0, -1, 1), (-2, 0, 2), (-1, 1, 2), (-1, -1, 2), (0, 2, 2), (0, -2, 2)] { b.push(([x, 64, z], FLOW + l)) }
    c("a waterfall", [0.5, 73.0, 0.5], b.clone(), &[(0, 0.0, 0.0, N, 60), (JUMP, 0.0, 0.0, N, 100), (FWD | JUMP, 0.0, 90.0, N, 60)]);
    c("beside a waterfall", [-0.2, 74.0, 0.3], b, &[(0, 0.0, 0.0, N, 60), (FWD, 0.0, -90.0, N, 20), (JUMP, 0.0, 0.0, N, 40), (0, 0.0, 0.0, N, 20)]);
    let mut b = block([-1, 1], [64, 66], [-3, 8], STONE); b.extend(block([0, 0], [64, 65], [-2, 7], FLOW + 2)); b.extend(block([0, 0], [64, 64], [3, 7], WATER)); b.extend(block([0, 0], [65, 65], [3, 7], FLOW + 3));
    c("a covered brook", [0.5, 64.0, -0.5], b, &[(0, 0.0, 0.0, N, 3), (R, 0.0, 0.0, N, 60), (R, 0.0, 180.0, N, 60)]);
    c("lava", [0.5, 71.0, 0.5], pool(LAVA), &[(0, 0.0, 0.0, N, 40), (FWD, 0.0, 0.0, N, 30), (JUMP, 0.0, 0.0, N, 60), (R | JUMP, 0.0, 0.0, N, 60), (0, 0.0, 0.0, feather, 30), (SNEAK, 0.0, 0.0, N, 10)]);
    let mut b = block([-3, 3], [64, 64], [-3, 6], STONE); b.extend(block([-2, 2], [64, 64], [-2, 1], LAVA)); b.extend(block([-2, 2], [64, 64], [2, 5], LAVA_FLOW));
    c("a lava stream", [0.5, 64.0, 1.4], b.clone(), &[(0, 0.0, 0.0, N, 60), (FWD | JUMP, 0.0, 180.0, N, 30), (0, 0.0, 0.0, N, 20)]);
    c("a fast lava stream", [0.5, 64.0, 1.4], b, &[(0, 0.0, 0.0, Fx { fast_lava: true, ..N }, 60), (FWD, 0.0, 180.0, Fx { fast_lava: true, ..N }, 30)]);
    let tube = |k: u32| { let mut v = pool(WATER); v.extend(block([0, 1], [64, 69], [0, 1], k)); v };
    c("a bubble column up", [0.5, 64.5, 0.5], tube(UP), &[(0, 0.0, 0.0, N, 120), (JUMP, 0.0, 0.0, N, 20), (SNEAK, 0.0, 0.0, N, 40)]);
    c("into a bubble column", [0.7, 65.5, -2.5], tube(UP), &[(0, 0.0, 0.0, N, 2), (R, 0.0, 5.0, N, 60), (R, 60.0, 185.0, N, 40)]);
    c("at a column's corner", [-0.25, 66.0, -0.25], tube(UP), &[(0, 0.0, 0.0, N, 40), (LEFT, 0.0, 0.0, N, 30), (0, 0.0, 0.0, feather, 30)]);
    c("a bubble column down", [1.0, 69.5, 1.0], tube(DRAG), &[(0, 0.0, 0.0, N, 60), (JUMP, 0.0, 0.0, N, 60), (R, -60.0, 0.0, N, 60)]);
    c("falling into a column", [0.5, 110.0, 0.5], tube(UP), &[(0, 0.0, 0.0, N, 140)]);
    c("falling into a whirlpool", [0.8, 110.0, 1.3], tube(DRAG), &[(0, 0.0, 0.0, N, 140)]);
    c("a covered column", [0.5, 64.5, 0.5], { let mut v = tube(UP); v.extend(block([0, 1], [70, 70], [0, 1], STONE)); v }, &[(0, 0.0, 0.0, N, 60), (FWD, 0.0, 0.0, N, 40)]);
    for d in 1..=3 {
        c(&format!("depth strider {d}"), [0.5, 64.0, -3.5], pool(WATER), &[(0, 0.0, 0.0, depth(d), 3), (FWD, 0.0, 0.0, depth(d), 25), (R, 0.0, 180.0, depth(d), 30), (FWD | JUMP, 0.0, 10.0, depth(d), 30), (FWD, 0.0, 200.0, Fx { mult: 1.4, ..depth(d) }, 40)]);
    }
    c("dolphin's grace", [0.5, 66.0, -3.5], pool(WATER), &[(0, 0.0, 0.0, dolphin, 3), (R, 0.0, 0.0, dolphin, 30), (FWD, 0.0, 180.0, dolphin, 30), (R, 10.0, 0.0, Fx { depth: 3, ..dolphin }, 30), (R, 10.0, 180.0, N, 20)]);
    let row = |k: u32| { let mut v = block([-3, 3], [64, 64], [-4, 20], STONE); v.extend(block([0, 0], [64, 64], [0, 16], k)); v };
    for (name, k) in [("soul sand", SOUL), ("honey", HONEY), ("ice", ICE)] {
        c(name, [0.5, 65.0, 2.5], row(k), &[(FWD, 0.0, 0.0, N, 30), (R, 0.0, 0.0, N, 20), (R | JUMP, 0.0, 0.0, N, 30), (0, 0.0, 0.0, N, 10), (FWD, 0.0, 180.0, speed(1), 30)]);
        c(&format!("along the edge of {name}"), [1.1, 65.0, 1.5], row(k), &[(FWD, 0.0, 4.0, N, 60), (FWD | JUMP, 0.0, 176.0, jump(0), 30), (LEFT, 0.0, 0.0, N, 6), (BACK | LEFT, 0.0, 0.0, N, 30)]);
        c(&format!("off a step of {name}"), [0.5, 66.0, 0.5], { let mut v = row(STONE); v.extend(block([0, 0], [65, 65], [0, 3], k)); v }, &[(FWD, 0.0, 0.0, N, 60), (FWD | SNEAK, 0.0, 180.0, N, 20)]);
    }
    // whatever comes: random ground, pools, keys, looks and effects
    let mut seed = 0x9e3779b97f4a7c15u64;
    let mut rnd = |n: u32| { seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17; (seed >> 33) as u32 % n };
    for i in 0..60 {
        let mut b = block([-7, 7], [64, 68], [-7, 7], AIR);
        for x in -7..=7i32 { for z in -7..=7i32 {
            let edge = x.abs() == 7 || z.abs() == 7;
            let ground = if edge { STONE } else { [STONE, STONE, STONE, SOUL, ICE, ICE, WATER, WATER, FLOW + 1, FLOW + 3, FLOW + 5, UP, DRAG][rnd(13) as usize] };
            let ground = if i % 6 == 5 && ground >= WATER { [LAVA, LAVA_FLOW][rnd(2) as usize] } else { ground };
            for y in 64..=if edge { 67 } else { 65 } { b.push(([x, y, z], ground)) }
            if !edge && rnd(3) == 0 { b.push(([x, 66, z], if i % 6 == 5 { STONE } else { [STONE, WATER, FALLING, FLOW + 2, FLOW + 7, ICE, SOUL, UP][rnd(8) as usize] })) }
            if !edge && rnd(12) == 0 { b.push(([x, 67, z], if i % 6 == 5 { STONE } else { [STONE, FALLING][rnd(2) as usize] })) }
        } }
        let mut keys = vec![];
        for _ in 0..12 {
            let k = [FWD, FWD, R, R, R, 0, BACK, LEFT][rnd(8) as usize] | [0, 0, JUMP, JUMP, SNEAK, LEFT][rnd(6) as usize];
            let mut fx = N;
            match rnd(9) { 0 => fx.mult = 1.4, 1 => fx.jump = Some(rnd(4) as i32), 2 => fx.levit = Some(rnd(3) as i32), 3 => fx.slowfall = true, 4 => fx.dolphin = true, 5 => fx.depth = 1 + rnd(3), _ => {} }
            if rnd(4) == 0 { fx.depth = 3; fx.mult = 0.85 }
            keys.push((k, rnd(180) as f32 - 90.0, rnd(360) as f32 - 180.0, fx, 5 + rnd(25)));
        }
        c(&format!("random {i}"), [f64::from(rnd(100)) / 10.0 - 5.0, 70.0, f64::from(rnd(100)) / 10.0 - 5.0], b, &keys);
    }
    v
}
fn bounces() -> Vec<Effects> {
    let mut v = vec![];
    let mut c = |name: &str, pos, blocks: Vec<([i32; 3], u32)>, keys: &[(u32, f32, f32, Fx, u32)]| v.push(Effects { name: name.into(), pos, blocks, keys: keys.to_vec() });
    const N: Fx = NO_FX;
    const R: u32 = FWD | SPRINT;
    let feather = Fx { slowfall: true, ..N };
    let with = |attr: Attr| Fx { attr, ..N };
    let floor = |k: u32| block([-6, 6], [64, 64], [-6, 20], k);
    for (name, k) in [("slime", SLIME), ("a bed", BED), ("a shelf mushroom", SHELF), ("honey", HONEY)] {
        c(&format!("a fall on {name}"), [0.5, 74.0, 0.4], floor(k), &[(0, 0.0, 0.0, N, 260)]);
        c(&format!("a high fall on {name}"), [0.5, 130.0, 0.4], floor(k), &[(0, 0.0, 0.0, N, 300)]);
        c(&format!("a hop on {name}"), [0.5, 65.0, 0.4], floor(k), &[(0, 0.0, 0.0, N, 5), (JUMP, 0.0, 0.0, N, 1), (0, 0.0, 0.0, N, 60), (JUMP, 0.0, 0.0, N, 60)]);
        c(&format!("sneaking on {name}"), [0.5, 72.0, 0.4], floor(k), &[(SNEAK, 0.0, 0.0, N, 60), (0, 0.0, 0.0, N, 10), (JUMP, 0.0, 0.0, N, 3), (SNEAK, 0.0, 0.0, N, 20), (SNEAK | FWD, 0.0, 0.0, N, 20)]);
        c(&format!("sneak pressed over {name}"), [0.5, 76.0, 0.4], floor(k), &[(0, 0.0, 0.0, N, 40), (SNEAK, 0.0, 0.0, N, 60)]);
        c(&format!("walking on {name}"), [0.5, 65.0, 0.4], floor(k), &[(FWD, 0.0, 0.0, N, 30), (R, 0.0, 30.0, N, 30), (FWD | SNEAK, 0.0, 190.0, N, 20), (R | JUMP, 0.0, 180.0, N, 60), (0, 0.0, 0.0, N, 40)]);
        c(&format!("jumping along {name}"), [0.5, 70.0, -4.5], floor(k), &[(R | JUMP, 0.0, 0.0, N, 100), (R | JUMP, 0.0, 170.0, Fx { jump: Some(1), ..N }, 100)]);
        c(&format!("slowly on {name}"), [0.5, 74.0, 0.4], floor(k), &[(0, 0.0, 0.0, feather, 160), (JUMP, 0.0, 0.0, feather, 60)]);
        c(&format!("under a roof on {name}"), [0.5, 69.0, 0.4], { let mut b = floor(k); b.extend(block([-6, 6], [71, 71], [-6, 20], STONE)); b }, &[(0, 0.0, 0.0, N, 60), (JUMP, 0.0, 0.0, N, 40), (FWD | JUMP, 0.0, 0.0, N, 60)]);
        for (i, z) in [2.31, 2.0, 1.75, 1.69, 1.5, 1.2].into_iter().enumerate() {
            for (other, o) in [("stone", STONE), ("honey", HONEY), ("slime", SLIME)] {
                let mut b = floor(o);
                b.extend(block([-6, 6], [64, 64], [-6, 1], k));
                c(&format!("{name} beside {other} {i}"), [0.5, 73.0, z], b, &[(0, 0.0, 0.0, N, 60), (FWD, 0.0, 180.0, N, 20), (R | JUMP, 0.0, 0.0, N, 40)]);
            }
        }
        let mut b = floor(k); b.extend(block([-6, 6], [64, 68], [4, 4], STONE));
        c(&format!("at a wall on {name}"), [0.5, 73.0, 2.4], b, &[(R, 0.0, 10.0, N, 60), (R | JUMP, 0.0, -20.0, N, 60)]);
    }
    c("slime in water", [0.5, 75.0, 0.5], { let mut b = floor(SLIME); b.extend(block([-2, 2], [65, 66], [-2, 2], WATER)); b }, &[(0, 0.0, 0.0, N, 100)]);
    c("levitation off slime", [0.5, 70.0, 0.5], floor(SLIME), &[(0, 0.0, 0.0, N, 13), (0, 0.0, 0.0, Fx { levit: Some(0), ..N }, 40), (0, 0.0, 0.0, N, 60)]);
    // honey: down its sides
    let wall = |x: [i32; 2], z: [i32; 2]| block(x, [66, 90], z, HONEY);
    for (name, pos, b) in [("honey ahead", [0.5, 90.0, 0.7], wall([-1, 1], [1, 1])), ("a pillar of honey", [0.5, 92.0, 0.69], wall([0, 0], [1, 1])),
        ("a corner of honey", [0.7, 91.0, 0.7], { let mut b = wall([-1, 1], [1, 1]); b.extend(wall([1, 1], [-1, 1])); b })] {
        c(name, pos, b.clone(), &[(FWD, 0.0, 0.0, N, 120), (JUMP | FWD, 0.0, 0.0, N, 60)]);
        c(&format!("{name}, late"), pos, b.clone(), &[(0, 0.0, 0.0, N, 8), (FWD, 0.0, 0.0, N, 60), (0, 0.0, 0.0, N, 15), (FWD | LEFT, 0.0, 0.0, N, 60)]);
        c(&format!("{name}, sneaking"), pos, b.clone(), &[(FWD | SNEAK, 0.0, 0.0, N, 60), (FWD | LEFT | SNEAK, 0.0, 0.0, N, 60)]);
        c(&format!("{name}, slowly"), pos, b.clone(), &[(FWD, 0.0, 0.0, feather, 60), (R, 0.0, -30.0, N, 60)]);
        c(&format!("{name}, larger"), [pos[0], pos[1], 0.1], b, &[(FWD, 0.0, 0.0, with(Attr { scale: 1.3, ..PLAIN }), 90), (FWD, 0.0, -40.0, with(Attr { scale: 1.3, ..PLAIN }), 60)]);
    }
    c("a leap at honey", [0.5, 80.0, -3.5], { let mut b = wall([-3, 3], [1, 1]); b.extend(block([-1, 1], [79, 79], [-6, -2], STONE)); b }, &[(R | JUMP, 0.0, 0.0, N, 80), (R | JUMP, 0.0, 90.0, N, 40)]);
    c("webs with weaving", [0.5, 72.0, 0.5], block([-3, 3], [64, 67], [-3, 8], WEB), &[(0, 0.0, 0.0, Fx { weaving: true, ..N }, 60), (FWD | JUMP, 0.0, 0.0, Fx { weaving: true, ..N }, 40), (FWD, 0.0, 0.0, N, 40)]);
    // soul speed: what the boots change is the added speed and the efficiency
    let soul = |l: u32| { let m = f64::from(0.0405f32 + 0.0105f32 * (l - 1) as f32); Fx { add: m, attr: Attr { efficiency: 1.0, ..PLAIN }, ..N } };
    for (name, k) in [("soul sand", SOUL), ("soul soil", SOUL_SOIL), ("honey", HONEY)] {
        for l in 1..=3 { c(&format!("soul speed {l} on {name}"), [0.5, 65.0, -4.5], floor(k), &[(FWD, 0.0, 0.0, soul(l), 30), (R, 0.0, 20.0, soul(l), 20), (R | JUMP, 0.0, -20.0, soul(l), 30), (FWD | SNEAK, 0.0, 180.0, soul(l), 20), (FWD, 0.0, 180.0, N, 20)]); }
        c(&format!("half an efficiency on {name}"), [0.5, 65.0, -4.5], floor(k), &[(R, 0.0, 0.0, with(Attr { efficiency: 0.3, ..PLAIN }), 60)]);
    }
    for i in 1..=3 {
        let s = f64::from(0.3f32) + f64::from(0.15f32 * i as f32);
        c(&format!("swift sneak {i}"), [0.5, 65.0, -4.5], floor(STONE), &[(FWD | SNEAK, 0.0, 0.0, with(Attr { sneak: s, ..PLAIN }), 40), (FWD | LEFT | SNEAK, 0.0, 180.0, with(Attr { sneak: s, ..PLAIN }), 40)]);
    }
    let steps = { let mut b = floor(STONE); b.extend(block([-6, 6], [65, 65], [2, 20], STONE)); b.extend(block([-6, 6], [66, 67], [6, 20], STONE)); b.extend(block([-6, 6], [65, 65], [-6, -5], HONEY)); b };
    for (name, a) in [("step height 1", Attr { step: 1.0, ..PLAIN }), ("step height 2.1", Attr { step: 2.1, ..PLAIN }), ("no step height", Attr { step: 0.0, ..PLAIN }), ("low gravity", Attr { gravity: 0.03, ..PLAIN }), ("no gravity", Attr { gravity: 0.0, ..PLAIN }),
        ("high gravity", Attr { gravity: 0.13, ..PLAIN }), ("jump strength", Attr { jump: 0.7, ..PLAIN }), ("scale 0.5", Attr { scale: 0.5, ..PLAIN }), ("scale 1.3", Attr { scale: 1.3, ..PLAIN }),
        ("scale 2.7", Attr { scale: 2.7, step: 1.3, ..PLAIN }), ("friction 0.3", Attr { friction: 0.3, ..PLAIN }), ("friction 2", Attr { friction: 2.0, ..PLAIN }), ("drag 0", Attr { drag: 0.0, ..PLAIN }), ("drag 3", Attr { drag: 3.0, ..PLAIN }),
        ("bounciness 0.6", Attr { bounce: 0.6, ..PLAIN }), ("bounciness 1", Attr { bounce: 1.0, ..PLAIN })] {
        c(name, [0.5, 70.0, -3.5], steps.clone(), &[(0, 0.0, 0.0, with(a), 20), (R, 0.0, 0.0, with(a), 60), (R | JUMP, 0.0, 180.0, with(a), 60), (FWD | SNEAK, 0.0, 30.0, with(a), 30)]);
        c(&format!("{name}, slime"), [0.5, 80.0, -3.5], floor(SLIME), &[(0, 0.0, 0.0, with(a), 80), (R, 0.0, 0.0, with(a), 40), (R | JUMP, 0.0, 180.0, with(a), 60), (FWD | SNEAK, 0.0, 30.0, with(a), 30)]);
        c(&format!("{name}, swimming"), [0.5, 68.0, 0.5], { let mut b = block([-6, 6], [64, 69], [-6, 20], STONE); b.extend(block([-5, 5], [64, 68], [-5, 19], WATER)); b }, &[(0, 0.0, 0.0, with(a), 20), (R, 30.0, 0.0, with(a), 40), (R | JUMP, 0.0, 180.0, with(a), 40), (FWD | SNEAK, 0.0, 30.0, with(Attr { water: 0.45, ..a }), 30)]);
        c(&format!("{name}, in lava"), [0.5, 68.0, 0.5], { let mut b = block([-6, 6], [64, 69], [-6, 20], STONE); b.extend(block([-5, 5], [64, 68], [-5, 19], LAVA)); b }, &[(0, 0.0, 0.0, with(a), 20), (R, 30.0, 0.0, with(a), 40), (R | JUMP, 0.0, 180.0, with(a), 40), (FWD | SNEAK, 0.0, 30.0, with(Attr { water: 0.45, ..a }), 30)]);
    }
    // whatever comes
    let mut seed = 0xd1b54a32d192ed03u64;
    let mut rnd = |n: u32| { seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17; (seed >> 33) as u32 % n };
    for i in 0..60 {
        let mut b = vec![];
        for x in -7..=7i32 { for z in -7..=7i32 {
            let edge = x.abs() == 7 || z.abs() == 7;
            for y in 64..=if edge { 71 } else { 65 } { b.push(([x, y, z], if edge { [STONE, HONEY][(i % 2) as usize] } else { [STONE, SOUL, SOUL_SOIL, SLIME, SLIME, SLIME, HONEY, HONEY, BED, SHELF, ICE][rnd(11) as usize] })) }
            if !edge && rnd(5) == 0 { for y in 66..=66 + rnd(4) as i32 { b.push(([x, y, z], [HONEY, HONEY, HONEY, SLIME, BED, SHELF, SOUL, WEB][rnd(8) as usize])) } }
        } }
        let mut keys = vec![];
        for _ in 0..12 {
            let k = [FWD, FWD, R, R, R, 0, BACK, LEFT][rnd(8) as usize] | [0, 0, JUMP, JUMP, SNEAK, LEFT][rnd(6) as usize];
            let mut fx = N;
            match rnd(10) { 0 => fx.mult = 1.4, 1 => fx.jump = Some(rnd(4) as i32), 2 => fx.levit = Some(rnd(2) as i32), 3 => fx.slowfall = true, 4 => fx.weaving = true, 5 | 6 => fx = soul(1 + rnd(3)), _ => {} }
            if i % 4 == 3 { fx.attr.scale = [1.0, 0.7, 1.1][rnd(3) as usize]; fx.attr.bounce = [0.0, 0.0, 0.4][rnd(3) as usize]; fx.attr.drag = [1.0, 0.5, 1.7][rnd(3) as usize]; fx.attr.step = [0.6f32 as f64, 1.0][rnd(2) as usize] }
            keys.push((k, rnd(180) as f32 - 90.0, rnd(360) as f32 - 180.0, fx, 5 + rnd(25)));
        }
        c(&format!("random {i}"), [f64::from(rnd(100)) / 10.0 - 5.0, 72.0 + f64::from(rnd(12)), f64::from(rnd(100)) / 10.0 - 5.0], b, &keys);
    }
    v
}
fn world(blocks: &[([i32; 3], u32)], p: [f64; 3], yaw: f32, boots: bool) -> W<'_> {
    let zero = Vec3::new(0.0, 0.0, 0.0);
    W { blocks, pos: Vec3::new(p[0], p[1], p[2]), vel: zero, yaw, ground: false,
        flags: CollisionFlags::default(), stuck: zero, fall: 0.0, shift: false, pose: 0, pitch: 0.0, swimming: false, glider: false, gliding: false, ending: false, was_jumping: false, glide_ticks: 0, wear: 0, spin: 0, hits: 0.0, sprinting: false,
        sprint_state: Default::default(), in_water: false, in_lava: false, currents: false, sig: 0, fx: NO_FX, gs: Default::default(), fluids: Default::default(), jumping: false, delay: 0,
        snow: false, was_snow: false, boots, input: [0.0; 2], history: MovementHistory::new() }
}
fn head(out: &mut Vec<u8>, p: [f64; 3], yaw: f32, boots: bool, blocks: &[([i32; 3], u32)], ticks: u32) {
    for p in p { out.extend(p.to_le_bytes()) }
    out.extend(yaw.to_le_bytes());
    for v in [u32::from(boots), blocks.len() as u32, ticks] { out.extend(v.to_le_bytes()) }
    for (p, k) in blocks { for v in p { out.extend(v.to_le_bytes()) } out.extend(k.to_le_bytes()) }
}
fn main() {
    let mut out: Vec<u8> = vec![];
    let list = cases();
    out.extend((list.len() as u32).to_le_bytes());
    let mut n = 0;
    for c in &list {
        let mut w = world(&c.blocks, c.pos, c.yaw, c.boots);
        head(&mut out, c.pos, c.yaw, c.boots, &c.blocks, c.keys.iter().map(|k| k.1).sum());
        let (mut lo, mut hi) = (f64::MAX, f64::MIN);
        for (keys, count) in &c.keys {
            for _ in 0..*count {
                w.tick(*keys);
                out.extend(keys.to_le_bytes());
                out.extend(u32::from(w.ground).to_le_bytes());
                for v in [w.pos.x, w.pos.y, w.pos.z, w.vel.x, w.vel.y, w.vel.z, w.fall] { out.extend(v.to_le_bytes()) }
                lo = lo.min(w.pos.y); hi = hi.max(w.pos.y);
                n += 1;
            }
        }
        println!("{:30} y {lo:.3}..{hi:.3} ends {:.3} {:.3} {:.3} ground {}", c.name, w.pos.x, w.pos.y, w.pos.z, w.ground);
    }
    println!("{} cases, {n} ticks", list.len());
    std::fs::write(std::env::args().nth(1).unwrap(), out).unwrap();

    let mut out: Vec<u8> = vec![];
    let list = swims();
    out.extend((list.len() as u32).to_le_bytes());
    let mut n = 0;
    for c in &list {
        let mut w = world(&c.blocks, c.pos, c.yaw, false);
        head(&mut out, c.pos, c.yaw, false, &c.blocks, c.keys.iter().map(|k| k.2).sum());
        let mut seen = String::new();
        for (keys, pitch, count) in &c.keys {
            w.pitch = *pitch;
            for _ in 0..*count {
                w.tick(*keys);
                let state = u32::from(w.ground) | u32::from(w.sprinting) << 1 | u32::from(w.swimming) << 2 | u32::from(w.in_water) << 3 | (w.pose as u32) << 8;
                out.extend(keys.to_le_bytes());
                out.extend(state.to_le_bytes());
                out.extend(pitch.to_le_bytes());
                out.extend(0u32.to_le_bytes());
                for v in [w.pos.x, w.pos.y, w.pos.z, w.vel.x, w.vel.y, w.vel.z, w.fall] { out.extend(v.to_le_bytes()) }
                let s = format!("{}{}{} ", if w.sprinting { "r" } else { "" }, if w.swimming { "s" } else if w.in_water { "w" } else { "" }, w.pose);
                if !seen.ends_with(&format!(" {s}")) && seen != s { seen += &s }
                n += 1;
            }
        }
        println!("{:24} ends {:.3} {:.3} {:.3}  {seen}", c.name, w.pos.x, w.pos.y, w.pos.z);
    }
    println!("{} cases, {n} ticks", list.len());
    std::fs::write(std::env::args().nth(2).unwrap(), out).unwrap();

    let mut out: Vec<u8> = vec![];
    let list = glides();
    out.extend((list.len() as u32).to_le_bytes());
    let mut n = 0;
    for c in &list {
        let mut w = world(&c.blocks, c.pos, 0.0, false);
        w.glider = true;
        head(&mut out, c.pos, 0.0, false, &c.blocks, c.keys.iter().map(|k| k.3).sum());
        let mut seen = String::new();
        let mut most = 0;
        for (keys, pitch, yaw, count) in &c.keys {
            (w.pitch, w.yaw) = (*pitch, *yaw);
            for _ in 0..*count {
                w.tick(*keys);
                let state = u32::from(w.ground) | u32::from(w.sprinting) << 1 | u32::from(w.swimming) << 2 | u32::from(w.in_water) << 3 | u32::from(w.gliding) << 4 | (w.pose as u32) << 8;
                for v in [*keys, state, pitch.to_bits(), yaw.to_bits(), w.glide_ticks as u32, w.wear] { out.extend(v.to_le_bytes()) }
                for v in [w.pos.x, w.pos.y, w.pos.z, w.vel.x, w.vel.y, w.vel.z, w.fall, w.hits] { out.extend(v.to_le_bytes()) }
                let s = format!("{}{}{}{} ", if w.ground { "_" } else { "" }, if w.gliding { "g" } else { "" }, if w.swimming { "s" } else if w.in_water { "w" } else { "" }, w.pose);
                if !seen.ends_with(&format!(" {s}")) && seen != s { seen += &s }
                most = most.max(w.glide_ticks);
                n += 1;
            }
        }
        println!("{:26} ends {:.3} {:.3} {:.3} wear {} hits {:.2} longest {most}  {seen}", c.name, w.pos.x, w.pos.y, w.pos.z, w.wear, w.hits);
    }
    println!("{} cases, {n} ticks", list.len());
    std::fs::write(std::env::args().nth(3).unwrap(), out).unwrap();

    let mut out: Vec<u8> = vec![];
    let list = effects();
    out.extend((list.len() as u32).to_le_bytes());
    let mut n = 0;
    for c in &list {
        let mut w = world(&c.blocks, c.pos, 0.0, false);
        w.currents = true;
        head(&mut out, c.pos, 0.0, false, &c.blocks, c.keys.iter().map(|k| k.4).sum());
        let mut seen = String::new();
        let (mut lo, mut hi) = (f64::MAX, f64::MIN);
        for (keys, pitch, yaw, fx, count) in &c.keys {
            (w.pitch, w.yaw, w.fx) = (*pitch, *yaw, *fx);
            for _ in 0..*count {
                w.tick(*keys);
                let state = u32::from(w.ground) | u32::from(w.sprinting) << 1 | u32::from(w.swimming) << 2 | u32::from(w.in_water) << 3 | u32::from(w.in_lava) << 5 | (w.pose as u32) << 8;
                for v in [*keys, state, pitch.to_bits(), yaw.to_bits(), fx.bits(), 0] { out.extend(v.to_le_bytes()) }
                for v in [w.pos.x, w.pos.y, w.pos.z, w.vel.x, w.vel.y, w.vel.z, w.fall, fx.mult] { out.extend(v.to_le_bytes()) }
                let s = format!("{}{}{} ", if w.ground { "_" } else { "" }, if w.swimming { "s" } else if w.in_water { "w" } else if w.in_lava { "l" } else { "" }, w.pose);
                if !seen.ends_with(&format!(" {s}")) && seen != s { seen += &s }
                lo = lo.min(w.pos.y); hi = hi.max(w.pos.y);
                n += 1;
            }
        }
        seen.truncate(60);
        println!("{:28} y {lo:.2}..{hi:.2} ends {:.3} {:.3} {:.3}  {seen}", c.name, w.pos.x, w.pos.y, w.pos.z);
    }
    println!("{} cases, {n} ticks", list.len());
    std::fs::write(std::env::args().nth(4).unwrap(), out).unwrap();

    let mut out: Vec<u8> = vec![];
    let list = bounces();
    let mut table: Vec<[u64; 11]> = vec![];
    let mut n = 0;
    for c in &list {
        let mut w = world(&c.blocks, c.pos, 0.0, false);
        w.currents = true;
        head(&mut out, c.pos, 0.0, false, &c.blocks, c.keys.iter().map(|k| k.4).sum());
        let (mut lo, mut hi, mut sigs, mut ups, mut stood) = (f64::MAX, f64::MIN, [0; 6], 0, 0);
        for (keys, pitch, yaw, fx, count) in &c.keys {
            (w.pitch, w.yaw, w.fx) = (*pitch, *yaw, *fx);
            let a = fx.attr;
            let a = [a.step, a.gravity, a.jump, a.scale, a.sneak, a.friction, a.drag, a.efficiency, a.water, a.bounce, fx.add].map(f64::to_bits);
            let row = table.iter().position(|t| *t == a).unwrap_or_else(|| { table.push(a); table.len() - 1 }) as u32;
            for _ in 0..*count {
                w.tick(*keys);
                let state = u32::from(w.ground) | u32::from(w.sprinting) << 1 | u32::from(w.swimming) << 2 | u32::from(w.in_water) << 3 | u32::from(w.in_lava) << 5 | (w.pose as u32) << 8;
                for v in [*keys, state, pitch.to_bits(), yaw.to_bits(), fx.bits(), w.sig | row << 8] { out.extend(v.to_le_bytes()) }
                for v in [w.pos.x, w.pos.y, w.pos.z, w.vel.x, w.vel.y, w.vel.z, w.fall, fx.mult] { out.extend(v.to_le_bytes()) }
                for i in 0..6 { sigs[i] += w.sig >> i & 1 }
                stood += u32::from(w.ground);
                ups += u32::from(w.ground && w.vel.y > 0.0);
                lo = lo.min(w.pos.y); hi = hi.max(w.pos.y);
                n += 1;
            }
        }
        println!("{:34} y {lo:.2}..{hi:.2} ends {:.3} {:.3} {:.3} bounced {ups} stood {stood} honey {} soul {} landed {}", c.name, w.pos.x, w.pos.y, w.pos.z, sigs[2], sigs[4], sigs[5]);
    }
    println!("{} cases, {n} ticks", list.len());
    let mut all = vec![];
    for v in [list.len() as u32, table.len() as u32] { all.extend(v.to_le_bytes()) }
    for v in table.iter().flatten() { all.extend(v.to_le_bytes()) }
    all.extend(out);
    std::fs::write(std::env::args().nth(5).unwrap(), all).unwrap();
}
