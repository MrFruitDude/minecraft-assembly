//! Fixture for test/t_fishing.s: casts and whole lives of hooks, worked out by Horizon's own tick_fishing_extracted, catching_fish
//! and client_hook_step, which run here unchanged on a stand-in for its Game with the same fields. Test tooling only. Built and
//! run by test/fishing_oracle.py, which cuts the functions out of the source.
//!
//! File, little endian: u32 casts, scenes, catches, 0. A cast: {u64 seed of the level's entities; f64 eyes[3]; f32 yaw, pitch; f64 place[3],
//! speed[3]; u64 its random afterwards}. A scene: SC below, then its fills {i32 from[3], to[3]; u32 KINDS, 0}, its targets
//! {u32 what (WHAT), vehicle (a target + 1), the tick it is gone in or 0, 0; f64 place[3], way in a tick[3]} and its ticks TK.
//! Behind the casts the catches: {u64 random; f64 hook[3], who fishes[3]; f64 speed of what is caught[3], of a hooked thing that went
//! 0.1 -0.2 0.3 before[3]; u32 orbs[4]; u64 the random after them}.
#![allow(dead_code, unused_variables, unused_imports)]
use horizon_core::{
    geometry::{Aabb, Axis, BlockHit, Direction, Vec3, VoxelShape, traverse_blocks, trig},
    position::BlockPos,
    random::{LegacyRandom, RandomSource},
};
/// The hook's random is a LegacyRandom behind a name of its own
pub type EntityRandom = LegacyRandom;

mod log { macro_rules! error { ($($t:tt)*) => { panic!($($t)*) } } pub(crate) use error; }
mod horizon_world { pub mod entity_move { pub enum MoverType { SelfMovement } } }
mod horizon_client {
    pub mod projectiles {
        use crate::*;
        pub enum Hit { None, Entity { who: mobs::Who, at: Vec3 }, Block { pos: [i32; 3], face: [i32; 3], at: Vec3 } }
        use crate::horizon_client::mobs;
        include!("../build/gm/oracle/fish_border.rs");
    }
    pub mod mobs {
        #[derive(Clone, Copy, PartialEq)] pub enum Who { Player, Mob(u32) }
        #[derive(Clone, Copy, PartialEq)] pub enum Species { Breeze, Cow }
    }
    pub mod entities { pub struct ItemEntity; impl ItemEntity { pub const WIDTH: f64 = 0.25; } }
    pub mod move_gate {
        use crate::*;
        pub struct Gate(Vec3);
        impl Gate { pub fn delta(&self) -> Vec3 { self.0 } }
        pub fn armed(_: &(), _: u32, _: &str, _: crate::horizon_world::entity_move::MoverType, v: Vec3) -> Gate { Gate(v) }
        /// Entity.collide over the blocks near it, with horizon-core's own arithmetic
        pub fn scene_resolve(_: &mut Gate, s: &mut SceneCollisions, b: Aabb, v: Vec3, step: f32, ground: bool) -> Result<Vec3, ()> {
            Ok(horizon_core::geometry::try_resolve_step_movement(v, b, step, ground, |r| {
                let (lo, hi) = (r.min_position(), r.max_position());
                let mut out = vec![];
                for y in lo.y.floor() as i32 - 1..=hi.y.floor() as i32 { for z in lo.z.floor() as i32..=hi.z.floor() as i32 { for x in lo.x.floor() as i32..=hi.x.floor() as i32 {
                    let k = s.world.block(x, y, z);
                    // BlockCollisions: only what the box reaches into, a full block by any amount, others by more than 1e-7
                    let e = if k == 1 || k == 9 { 0.0 } else { 1.0e-7 };
                    let o = Vec3::new(f64::from(x), f64::from(y), f64::from(z));
                    let meets = |q: &VoxelShape| { let b = q.moved(o).bounds().unwrap(); let (l, h) = (b.min_position(), b.max_position());
                        l.x + e < hi.x && h.x - e > lo.x && l.y + e < hi.y && h.y - e > lo.y && l.z + e < hi.z && h.z - e > lo.z };
                    if let Some(q) = shape(k).filter(meets) { out.push(q.moved(Vec3::new(f64::from(x), f64::from(y), f64::from(z)))) }
                } } }
                Ok::<_, std::convert::Infallible>(out)
            }).unwrap())
        }
    }
}
mod boats { pub const HEIGHT: f64 = 0.5625; }
mod minecarts { pub const HEIGHT: f64 = 0.7f32 as f64; pub type Minecart = crate::Thing; }
mod tnt { pub struct PrimedTnt; impl PrimedTnt { pub const SIZE: f64 = 0.98f32 as f64; } }
mod native_hooks { pub struct NativeFishingMedium { pub surface: f64, pub loot_table: Option<String>, pub lure_ticks: Option<(i32, i32)> } }
mod lan_particles {
    pub struct QueuedParticle { pub dimension: i32, pub options: crate::ParticleOptions, pub state: Option<()>, pub at: [f64; 3], pub spread: [f64; 3], pub speed: [f64; 3], pub count: i32, pub randomization: i32, pub force: bool }
}

const KINDS: usize = 11; // as Lstates in t_fishing.s
#[derive(PartialEq, Clone, Copy)]
pub enum Fluid { Empty, Water }
pub struct Fact { pub fluid: Fluid, pub fluid_level: u8, pub fluid_falling: bool, pub full_collision: bool, pub legacy_solid: bool, pub name: String }
pub struct Facts(Vec<Fact>);
impl Facts { pub fn get(&self, k: usize) -> &Fact { &self.0[k] } pub fn is_air(&self, k: usize) -> bool { k == 0 || k == 10 } }
fn facts() -> Facts {
    let f = |name: &str, level: u8, falling, full, solid| Fact { fluid: if level > 0 { Fluid::Water } else { Fluid::Empty }, fluid_level: level, fluid_falling: falling,
        full_collision: full, legacy_solid: solid, name: format!("minecraft:{name}") };
    Facts(vec![f("air", 0, false, false, false), f("stone", 0, false, true, true), f("water", 8, false, false, false), f("water", 5, false, false, false),
        f("water", 8, true, false, false), f("lily_pad", 0, false, false, false), f("stone_slab", 0, false, false, true), f("stone_slab", 8, false, false, true),
        f("seagrass", 8, false, false, false), f("ice", 0, false, true, true), f("cave_air", 0, false, false, false)])
}
fn cuboid(a: [f64; 3], b: [f64; 3]) -> VoxelShape { VoxelShape::from_grid([vec![a[0], b[0]], vec![a[1], b[1]], vec![a[2], b[2]]], &[true]).unwrap() }
fn shape(k: usize) -> Option<VoxelShape> {
    match k { 1 | 9 => Some(VoxelShape::block()), 5 => Some(cuboid([0.0625, 0.0, 0.0625], [0.9375, 0.09375, 0.9375])), 6 | 7 => Some(cuboid([0.0; 3], [1.0, 0.5, 1.0])), _ => None }
}
pub struct Shapes;
impl Shapes { fn collision_shape(&self, _: &mut SceneCollisions, k: usize, _: [i32; 3]) -> Result<VoxelShape, ()> { Ok(shape(k).unwrap_or_else(VoxelShape::empty)) } }
pub struct SceneCollisions<'a> { pub world: &'a World, pub binding: &'a Shapes, pub subject: Option<()> }

pub type Fill = ([i32; 3], [i32; 3], usize);
pub struct World { fills: Vec<Fill>, pub game_time: i64, sky: u8 }
impl World {
    pub fn block(&self, x: i32, y: i32, z: i32) -> usize {
        let p = [x, y, z];
        self.fills.iter().rev().find(|f| (0..3).all(|i| p[i] >= f.0[i] && p[i] <= f.1[i])).map_or(0, |f| f.2)
    }
    fn light(&self, _: i32, _: i32, _: i32) -> u8 { self.sky << 4 }
}
pub struct Weather(bool);
impl Weather { fn is_raining_at(&self, _: (), _: BlockPos) -> bool { self.0 } }

#[derive(Clone, Copy, Debug)]
pub enum ParticleType { Bubble, Fishing, Splash }
#[derive(Clone, Copy)]
pub struct ParticleOptions(ParticleType);
impl ParticleOptions { fn simple(k: ParticleType) -> Self { Self(k) } }
/// What it lets others see and hear, folded into a number: t_fishing.s does the same
#[derive(Default)]
pub struct Shown(u64);
impl Shown {
    fn mix(&mut self, x: u64) { self.0 = (self.0 ^ x).wrapping_mul(0x100000001b3).rotate_left(23) }
    fn at(&mut self, p: [f64; 3]) { for x in p { self.mix(x.to_bits()) } }
    fn send_particles(&mut self, o: &ParticleOptions, at: [f64; 3], spread: [f64; 3], speed: f64, count: u32) {
        self.mix(1 + o.0 as u64); self.at(at);
        for x in spread { self.mix(u64::from((x as f32).to_bits())) }
        self.mix(u64::from((speed as f32).to_bits())); self.mix(u64::from(count));
    }
}
thread_local!(static SOUNDS: std::cell::RefCell<Vec<(u64, [f64; 3], f32, f32)>> = Default::default());
pub struct Audio;
impl Audio { fn play(&mut self, name: &str, at: Option<[f64; 3]>, volume: f32, pitch: f32) {
    let k = match name { "minecraft:entity.fishing_bobber.splash" => 11, "minecraft:entity.breeze.deflect" => 12, _ => panic!("{name}") };
    SOUNDS.with(|s| s.borrow_mut().push((k, at.unwrap(), volume, pitch)));
} }

/// A mob, a stand, a boat, a cart, an item or TNT, whichever list it is in
#[derive(Clone)]
pub struct Thing { pub id: u32, pub position: Vec3, pub extra: Extra, pub health: f32, pub marker: bool, pub vehicle: Option<u32>, w: f32, h: f32, breeze: bool }
#[derive(Clone)]
pub struct Extra { pub mount: Option<u32> }
impl Thing {
    fn alive(&self) -> bool { true }
    pub fn bounds(&self) -> Aabb { boxed(self.position, self.w, self.h) }
    fn height(&self) -> f32 { self.h }
    fn species(&self) -> horizon_client::mobs::Species { if self.breeze { horizon_client::mobs::Species::Breeze } else { horizon_client::mobs::Species::Cow } }
}
fn boxed(p: Vec3, w: f32, h: f32) -> Aabb { let r = f64::from(w / 2.0); Aabb::new(Vec3::new(p.x - r, p.y, p.z - r), Vec3::new(p.x + r, p.y + f64::from(h), p.z + r)) }
#[derive(Default)]
pub struct Creatures { hook_targets: Vec<HookTarget> }
pub struct Guest { conn: u32, vehicle: Option<u32>, entity_id: i32 }
pub struct Hub { guests: Vec<Guest> }
pub struct Lan { hub: Hub }
pub struct Life; impl Life { fn dead_or_dying(&self) -> bool { false } }
pub struct Dimensions { height: f32 }
pub struct Player { position: Vec3, health: Life, dimensions: Dimensions }
pub struct View { bounds: Aabb }
pub struct Remote { entity_id: i32 }
pub struct Bounds([f64; 4]); impl Bounds { fn bounds(&self) -> [f64; 4] { self.0 } }
pub struct Res(Facts); impl Res { fn facts(&self) -> &Facts { &self.0 } }
pub struct Dim; impl Dim { fn id(&self) -> i32 { 0 } }
pub struct ProjectileHitter { id: u32, owner: Option<horizon_client::mobs::Who>, guest: Option<u32>, arrow: bool, kind: &'static str, position: Vec3 }
pub struct Game {
    player: Option<Player>, lan_acting: Option<u32>, lan: Option<Lan>, lan_acting_uuid: Option<u32>, lan_acting_name: Option<String>, remote: Option<Remote>,
    mobs: Vec<Thing>, armor_stands: Vec<Thing>, boats: Vec<Thing>, carts: Vec<Thing>, dropped: Vec<Thing>, tnts: Vec<Thing>, creatures: Creatures,
    world: World, res: Res, collision: &'static Shapes, border: Bounds, weather: Weather, audio: Audio, particles: Shown, dim: Dim, loop_context: (),
    owner: (u32, Option<u32>), on: Vec<(u32, u32)>, landed: Vec<[f64; 3]>,
}
impl Game {
    fn spectator(&self) -> bool { false }
    fn holds_rod(&self) -> bool { true }
    fn refresh_hook_targets(&mut self) {}
    fn hook_medium(&mut self, _: u32, _: Vec3, _: Option<Vec3>) -> Option<native_hooks::NativeFishingMedium> { None }
    fn hook_owner(&self) -> (u32, Option<u32>) { self.owner }
    fn hook_root_vehicle(&self, id: u32, v: Option<u32>) -> u32 {
        let up = |id| self.on.iter().find(|r| r.0 == id).map(|r| r.1);
        let (mut root, mut next) = (id, v.or_else(|| up(id)));
        while let Some(v) = next { root = v; next = up(v) }
        root
    }
    fn player_view(&self) -> Option<View> { self.player.as_ref().map(|p| View { bounds: boxed(p.position, 0.6, 1.8) }) }
    fn with_level<T>(&mut self, f: impl FnOnce(&Weather, (), ()) -> T) -> T { f(&self.weather, (), ()) }
    fn lan_send_particles(&mut self, _: lan_particles::QueuedParticle) {}
    fn native_player_fish(&mut self, _: u32, _: &str, _: i32, _: &mut bool) {}
    fn fishing_impact(&mut self, h: Hook, _: horizon_client::projectiles::Hit) -> Option<(Hook, bool)> { Some((h, false)) }
    fn projectile_landed_event(&mut self, _: u32, _: Option<horizon_client::mobs::Who>, at: [f64; 3]) { self.landed.push(at) }
    fn projectile_block_impact(&mut self, _: &ProjectileHitter, _: [i32; 3], _: Vec3, _: [i32; 3]) -> Result<(), String> { Ok(()) }
    fn target_block_hit(&mut self, _: &ProjectileHitter, _: impl Fn(&Game) -> Option<()>, _: [i32; 3], _: Vec3, _: [i32; 3]) {}
    fn hook_nbt(&self, _: &Hook) {}
    fn entity_powder_snow_particles(&mut self, _: Vec3, _: Vec3, _: Aabb, _: Vec3, _: bool) {}
}
/// fishing.rs says super:: for the modules of game
mod fishing {
    use super::*;
    include!("../build/gm/oracle/fish.rs");
    pub fn cast(seed: u64, eye: [f64; 3], yaw: f32, pitch: f32) -> ([f64; 3], [f64; 3], u64) {
        // entity.s _ent_spawn: the next seed of the level's entities, and a UUID out of the random (save.rs insecure_uuid)
        let s = seed.wrapping_add(0x9e3779b97f4a7c15);
        let s = (s ^ s >> 30).wrapping_mul(0xbf58476d1ce4e5b9);
        let mut r = LegacyRandom::new((s ^ s >> 27) as i64);
        r.next_long(); r.next_long();
        let (s, c, y) = cast_direction(yaw, pitch);
        let at = [eye[0] - f64::from(s) * 0.3, eye[1], eye[2] - f64::from(c) * 0.3]; // Hook::cast
        let v = cast_velocity(s, c, y, &mut r);
        (at, [v.x, v.y, v.z], state(&r))
    }
    pub fn state(r: &LegacyRandom) -> u64 { let (s, _): (u64, Option<f64>) = r.into(); s }

    /// {what, w, h}: t_fishing.s has the same list of names
    pub const WHAT: [(f32, f32); 9] = [(0.9, 1.4), (0.6, 1.77), (0.6, 1.8), (0.5, 1.975), (1.375, 0.5625), (0.98, 0.7), (0.25, 0.25), (0.98, 0.98), (0.6, 1.8)];
    #[derive(Clone, Default)]
    pub struct Target { pub what: usize, pub on: usize, pub gone: i32, pub at: [f64; 3], pub way: [f64; 3] }
    #[derive(Clone)]
    pub struct Scene {
        pub fills: Vec<Fill>, pub targets: Vec<Target>, pub ticks: i32, pub client: bool, pub guest: bool, pub owner: [f64; 3], pub owner_on: usize, pub border: Option<[f64; 4]>,
        pub sky: u8, pub rain: bool, pub time: i64, pub seed: i64, pub uuid: [i32; 4], pub at: [f64; 3], pub v: [f64; 3], pub state: u32, pub nibble: i32, pub lured: i32,
        pub wait: i32, pub angle: f32, pub lure: i32, pub age: i32, pub ground: bool, pub out: i32, pub open: bool, pub left: bool, pub life: i32,
    }
    const ME: u32 = 900; // whoever casts, and 901 the local player when that is somebody else
    pub fn run(s: &Scene, o: &mut Vec<u8>) -> [u32; 12] {
        let v3 = |a: [f64; 3]| Vec3::new(a[0], a[1], a[2]);
        macro_rules! w { ($($x:expr),*) => {{ $( o.extend_from_slice(&$x.to_le_bytes()); )* }} }
        w!(s.fills.len() as u32, s.targets.len() as u32, s.ticks, u32::from(s.client) | u32::from(s.guest) << 1);
        for x in s.owner.into_iter().chain(s.border.unwrap_or([0.0; 4])) { w!(x) }
        w!(u32::from(s.border.is_some()), u32::from(s.sky) << 4, u32::from(s.rain), s.owner_on as u32, s.time);
        let mut h = Hook { uuid: s.uuid, caster: None, id: 1, position: v3(s.at), previous: v3(s.at), velocity: v3(s.v), state: if s.state == 0 { State::Flying } else { State::Bobbing },
            left_owner: s.left, last_deflected_by: None, needs_sync: false, tick_count: s.age, life: s.life, on_ground: s.ground, nibble: s.nibble, time_until_lured: s.lured,
            time_until_hooked: s.wait, fish_angle: s.angle, out_of_water: s.out, open_water: s.open, luck: 0, lure: s.lure, medium: None, random: LegacyRandom::new(s.seed) };
        w!(state(&h.random), (s.uuid[2] as u32 as u64) << 32 | s.uuid[3] as u32 as u64);
        for x in s.at.into_iter().chain(s.v) { w!(x) }
        w!(s.state, s.nibble, s.lured, s.wait, s.angle, s.lure, s.age, u32::from(s.ground), s.out, u32::from(s.open), u32::from(s.left), s.life);
        for f in &s.fills { for x in f.0.into_iter().chain(f.1) { w!(x) } w!(f.2 as u32, 0u32) }
        for t in &s.targets { w!(t.what as u32, t.on as u32, t.gone, 0u32); for x in t.at.into_iter().chain(t.way) { w!(x) } }
        let id = |i: usize| 100 + i as u32;
        let mut on: Vec<_> = s.targets.iter().enumerate().filter(|t| t.1.on > 0).map(|(i, t)| (id(i), id(t.on - 1))).collect();
        if s.owner_on > 0 { on.push((ME, id(s.owner_on - 1))) }
        let guest = s.guest.then_some(5u32);
        let mut g = Game { player: Some(Player { position: v3(s.owner), health: Life, dimensions: Dimensions { height: 1.8 } }), lan_acting: guest, lan: None, lan_acting_uuid: None, lan_acting_name: None,
            remote: None, mobs: vec![], armor_stands: vec![], boats: vec![], carts: vec![], dropped: vec![], tnts: vec![], creatures: Creatures::default(),
            world: World { fills: s.fills.clone(), game_time: s.time, sky: s.sky }, res: Res(facts()), collision: &Shapes, border: Bounds(s.border.unwrap_or([-3e7, -3e7, 3e7, 3e7])), weather: Weather(s.rain), audio: Audio,
            particles: Shown::default(), dim: Dim, loop_context: (), owner: (ME, None), on, landed: vec![] };
        let mut at: Vec<_> = s.targets.iter().map(|t| v3(t.at)).collect();
        let mut seen = [0u32; 12];
        for tick in 0..s.ticks {
            for l in [&mut g.mobs, &mut g.armor_stands, &mut g.boats, &mut g.carts, &mut g.dropped, &mut g.tnts] { l.clear() }
            g.creatures.hook_targets.clear();
            for (i, t) in s.targets.iter().enumerate() {
                if t.gone > 0 && tick + 1 >= t.gone { continue }
                if tick > 0 { at[i] = at[i].add_vector(v3(t.way)) }
                let mount = g.on.iter().find(|r| r.0 == id(i)).map(|r| r.1);
                let k = Thing { id: id(i), position: at[i], extra: Extra { mount }, health: 20.0, marker: false, vehicle: mount, w: WHAT[t.what].0, h: WHAT[t.what].1, breeze: t.what == 1 };
                match t.what {
                    0 | 1 => g.mobs.push(k),
                    2 | 8 => { let b = k.bounds(); g.creatures.hook_targets.push(HookTarget { id: id(i), conn: if t.what == 8 { None } else { Some(50 + i as u32) }, bounds: b }) }
                    3 => g.armor_stands.push(k), 4 => g.boats.push(k), 5 => g.carts.push(k), 6 => g.dropped.push(k), _ => g.tnts.push(k),
                }
            }
            // who casts is never their own target; for a guest's hook the local player (None) may be one
            if !s.guest { for t in &mut g.creatures.hook_targets { assert!(t.conn.is_some()) } }
            g.particles.0 = 0; g.landed.clear();
            let was = h.state;
            let alive = if s.client {
                let (p, v, st, gr) = g.client_hook_step(1, None, (h.position, h.velocity, h.state, h.on_ground), &mut h.random);
                h.position = p; h.velocity = v; h.state = st; h.on_ground = gr; true
            } else {
                // a guest has conn 5 here; Horizon's own player is None and never in the list with None as owner
                match g.tick_fishing_extracted(h.clone()) { Some(n) => { h = n; true } None => false }
            };
            let sounds = SOUNDS.with(|q| std::mem::take(&mut *q.borrow_mut()));
            let mut m = Shown::default();
            for (k, p, v, pitch) in &sounds { m.mix(*k); m.at(*p); m.mix(u64::from(v.to_bits())); m.mix(u64::from(pitch.to_bits())) }
            for p in &g.landed { m.mix(21); m.at(*p) }
            let hooked = if let State::Hooked(i) = h.state { i - 99 } else { 0 };
            for x in [h.position.x, h.position.y, h.position.z, h.velocity.x, h.velocity.y, h.velocity.z] { w!(x) }
            w!(state(&h.random), g.particles.0, m.0);
            let st = match h.state { State::Flying => 0u32, State::Bobbing => 1, State::Hooked(_) => 2 };
            w!(u32::from(alive), st, u32::from(h.on_ground), h.nibble, h.time_until_lured, h.time_until_hooked, h.fish_angle, h.out_of_water, u32::from(h.open_water),
                u32::from(h.left_owner), h.life, hooked);
            for (i, b) in [true, st == 0, st == 1, st == 2, h.on_ground, h.nibble > 0, !sounds.is_empty(), g.particles.0 != 0, !g.landed.is_empty(), st == 1 && !h.open_water, !alive,
                was != h.state && st == 0].into_iter().enumerate() { seen[i] += u32::from(b) }
            g.world.game_time += 1;
            if !alive { let left = s.ticks - tick - 1; for _ in 0..left { o.extend_from_slice(&[0u8; TK]) } break }
        }
        seen
    }
    /// Four stacks reeled in, and one thing pulled
    pub fn reel(seed: i64, at: [f64; 3], owner: [f64; 3], o: &mut Vec<u8>) {
        let (at, owner) = (Vec3::new(at[0], at[1], at[2]), Vec3::new(owner[0], owner[1], owner[2]));
        let mut h = Hook { uuid: [0; 4], caster: None, id: 1, position: at, previous: at, velocity: Vec3::ZERO, state: State::Bobbing, left_owner: true, last_deflected_by: None, needs_sync: false,
            tick_count: 9, life: 0, on_ground: false, nibble: 5, time_until_lured: 0, time_until_hooked: 0, fish_angle: 0.0, out_of_water: 0, open_water: true, luck: 0, lure: 0, medium: None,
            random: LegacyRandom::new(seed) };
        o.extend(state(&h.random).to_le_bytes());
        let (mut v, mut xp) = ([0.0; 3], [0; 4]);
        for x in &mut xp { (v, *x) = caught(owner, &mut h) }
        let p = pull_hooked(Vec3::new(0.1, -0.2, 0.3), at, owner);
        for x in [at.x, at.y, at.z, owner.x, owner.y, owner.z, v[0], v[1], v[2], p.x, p.y, p.z] { o.extend(x.to_le_bytes()) }
        for x in xp { o.extend(x.to_le_bytes()) }
        o.extend(state(&h.random).to_le_bytes());
    }
    const TK: usize = 9 * 8 + 12 * 4;
}
use fishing::*;

fn main() {
    let mut q = 0x9e3779b97f4a7c15u64;
    let mut rnd = move |n: u32| -> i32 { q ^= q << 13; q ^= q >> 7; q ^= q << 17; ((q >> 33) as u32 % n) as i32 };
    let mut o = vec![];
    let mut casts = 0u32;
    for i in 0..400u64 {
        let yaw = match i { 0 => 0.0, 1 => 90.0, 2 => 180.0, 3 => -90.0, _ => (rnd(72000) - 36000) as f32 / 97.0 };
        let pitch = match i { 4 => 90.0, 5 => -90.0, 6 => 0.0, 7 => 89.99, _ => (rnd(18001) - 9000) as f32 / 100.0 };
        let eye = [f64::from(rnd(4000)) / 7.0 - 280.0, 60.0 + f64::from(rnd(3000)) / 300.0 + f64::from(1.62f32), f64::from(rnd(4000)) / 7.0 - 280.0];
        let seed = i.wrapping_mul(0x1234567) + 7;
        let (p, v, r) = cast(seed, eye, yaw, pitch);
        o.extend(seed.to_le_bytes());
        for x in eye { o.extend(x.to_le_bytes()) }
        o.extend(yaw.to_le_bytes()); o.extend(pitch.to_le_bytes());
        for x in p.into_iter().chain(v) { o.extend(x.to_le_bytes()) }
        o.extend(r.to_le_bytes()); casts += 1;
    }
    let reels = 200u32;
    for i in 0..reels {
        let mut p = || [f64::from(rnd(2000)) / 77.0 - 13.0, 60.0 + f64::from(rnd(900)) / 71.0, f64::from(rnd(2000)) / 77.0 - 13.0];
        let (a, b) = (p(), p());
        reel(i64::from(i) * 7919, a, b, &mut o);
    }
    let base = Scene { fills: vec![], targets: vec![], ticks: 60, client: false, guest: false, owner: [0.5, 2.0, 0.5], owner_on: 0, border: None, sky: 15, rain: false, time: 1000, seed: 1,
        uuid: [1, 2, 3, 4], at: [0.5, 3.6, 0.8], v: [0.0, 0.1, 0.9], state: 0, nibble: 0, lured: 0, wait: 0, angle: 0.0, lure: 0, age: 0, ground: false, out: 0, open: true, left: false, life: 0 };
    let mut all: Vec<(&str, Scene)> = vec![];
    // a sea five deep whose surface is at y 0, and what may lie in it or on it
    let sea = |deep: i32| vec![([-20, -8, -20], [20, -deep - 1, 20], 1usize), ([-20, -deep, -20], [20, -1, 20], 2)];
    for i in 0..40 {
        let mut s = base.clone();
        s.fills = sea([5, 2, 1, 3][i as usize % 4]);
        s.owner = [0.5, 1.0, -6.5]; s.at = [0.5 + f64::from(rnd(100)) / 60.0, 2.5, -6.2]; s.v = [f64::from(rnd(200) - 100) / 900.0, 0.12, 0.4 + f64::from(rnd(100)) / 300.0];
        s.seed = [0, 1, 42, 123456789, -1][i as usize % 5] + i64::from(i / 5) * 1000; s.time = i64::from(rnd(1 << 20)); s.ticks = 700;
        s.uuid = [rnd(1 << 30), rnd(1 << 30), rnd(1 << 30).wrapping_sub(1 << 30), rnd(1 << 30).wrapping_mul(-3)];
        s.rain = i % 3 == 1; s.sky = if i % 4 == 2 { 3 } else { 15 }; s.lure = [0, 100, 200, 300, 520][i as usize % 5];
        for _ in 0..[0, 1, 0, 3][i as usize / 2 % 4] {
            let (x, z, k) = (rnd(9) - 3, rnd(9) - 5, [5, 8, 7, 9, 3, 4, 6, 10][rnd(8) as usize]);
            let y = match k { 5 | 10 => 0, 6 => rnd(2) - 1, _ => -1 - rnd(3) };
            s.fills.push(([x, y, z], [x, y, z], k as usize));
        }
        all.push(("sea", s));
    }
    all.truncate(25);
    // every phase of the fish from its beginning
    for i in 0..40 {
        let mut s = base.clone();
        s.fills = sea(4); s.state = 1; s.at = [0.3, -0.2, 0.7]; s.v = [0.1, 0.03, -0.2]; s.left = true; s.age = 40; s.ticks = 90; s.owner = [0.5, 1.0, -4.0];
        s.seed = [0, 1, 42, 123456789, -1][i as usize / 5 % 5] + i64::from(i / 25) * 77; s.nibble = if i % 5 == 4 { 2 + rnd(20) } else { 0 };
        s.lured = if i % 5 == 1 { 2 + rnd(70) } else { 0 }; s.wait = [0, 0, 3, 1 + rnd(60), 0][i as usize % 5]; s.angle = 12.5 + i as f32; s.sky = 15 - (i % 2) as u8 * 4; s.rain = i % 3 == 0;
        s.time = 5000 + i64::from(i); s.uuid = [i, 7, 1 << i % 31, -i];
        all.push(("fish", s));
    }
    // open water: one block of each kind in each layer around the hook, at an edge of the 5 by 5 or just past it
    for i in 0..60 {
        let mut s = all[26].1.clone();
        let (k, y) = (1 + i % 10, [-2, -1, 0, 1, 2, 3][i as usize / 10]);
        let (x, z) = [(2, 0), (-2, 1), (0, 2), (1, -2), (3, 0), (0, -3)][i as usize * 7 % 6];
        s.fills.push(([x, y, z], [x, y, z], k as usize)); s.nibble = 0; s.wait = 0; s.lured = 200; s.ticks = 12; s.v = [0.0; 3]; s.at = [0.5, -0.1, 0.5]; s.wait = 90; s.open = true;
        all.push(("layers", s));
    }
    // shallow, flowing and falling water, a pond in a cave, the edge of the sea
    for i in 0..24 {
        let mut s = base.clone();
        s.fills = vec![([-9, -3, -9], [9, -2, 9], 1), ([-9, -1, -9], [9, -1, 9], [2, 3, 4, 8, 7, 2][i as usize % 6])];
        if i % 6 == 5 { s.fills.push(([-9, 2, -9], [9, 2, 9], 1)); s.fills.push(([1, -1, -9], [9, -1, 9], 1)) }
        s.v = [f64::from(rnd(100)) / 500.0, -0.1, 0.1 + f64::from(rnd(100)) / 200.0]; s.at = [-0.4, 1.4, -2.0 - f64::from(rnd(20)) / 10.0]; s.ticks = 160; s.seed = i64::from(i) * 31; s.owner = [0.5, 1.0, -4.0];
        all.push(("shallow", s));
    }
    // onto land: floors, steps, walls, straight down and up
    for i in 0..40 {
        let mut s = base.clone();
        s.fills = vec![([-20, -2, -20], [20, -1, 20], 1), ([-20, 0, 4], [20, 0, 20], 1), ([5, 0, -20], [5, 4, 20], [1, 6, 5][i as usize % 3])];
        if i % 4 == 1 { s.fills.push(([-3, 0, 2], [3, 3, 2], [1, 6, 7, 9][i as usize / 4 % 4])) }
        s.owner = [0.5, 0.0, 0.5]; s.at = [0.5, f64::from(1.62f32), 0.8]; s.ticks = 80; s.seed = i64::from(i) * 17 + 3;
        s.v = [f64::from(rnd(300) - 150) / 150.0, f64::from(rnd(300) - 170) / 200.0, f64::from(rnd(300) - 100) / 170.0];
        if i == 7 { s.v = [0.0, -1.1, 0.0] } if i == 8 { s.v = [0.0, 1.3, 0.0] } if i == 9 { s.v = [0.0; 3] }
        all.push(("land", s));
    }
    // it lies there for a minute, and one that is too far away
    { let mut s = base.clone(); s.fills = vec![([-20, -2, -20], [20, -1, 20], 1)]; s.at = [0.5, 0.0, 3.5]; s.v = [0.0, -0.1, 0.0]; s.life = 1100; s.ground = true; s.ticks = 130; s.owner = [0.5, 0.0, 0.5]; all.push(("old", s.clone())); s.life = 1198; s.at[1] = 0.3; all.push(("old", s.clone())); s.life = 1199; all.push(("old", s)); }
    { let mut s = base.clone(); s.owner = [0.5, 2.0, -25.0]; s.v = [0.0, 0.9, 1.4]; s.ticks = 40; s.at = [0.5, 3.0, 0.0]; all.push(("far", s)); }
    // the border, from inside and from outside
    for i in 0..16 {
        let mut s = base.clone();
        s.fills = vec![([-20, -2, -20], [20, -1, 20], 1)];
        if i % 4 == 3 { s.fills.push(([-9, 0, 6], [9, 5, 6], 1)) }
        s.border = Some([[-6.0, -6.0, 6.0, 6.0], [-5.25, -7.5, 3.1, 8.2], [-3.0, 2.0, 3.0, 9.0], [-6.0, -6.0, 6.5, 6.0]][i as usize % 4]);
        s.v = [f64::from(rnd(300) - 150) / 120.0, 0.4, f64::from(rnd(200) + 60) / 150.0]; s.seed = i64::from(i); s.ticks = 60;
        all.push(("border", s));
    }
    // things in the way: every kind, alone and in crowds, walking off, gone after a while, and what who fishes rides
    for i in 0..120 {
        let mut s = base.clone();
        s.fills = vec![([-20, -2, -20], [20, -1, 20], 1)];
        s.owner = [0.5, 0.0, 0.5]; s.at = [0.5, f64::from(1.62f32), 0.75]; s.seed = i64::from(i) * 5; s.ticks = 50;
        s.guest = i % 5 == 4;
        let what = |i: i32| -> usize { let w = (i % 9) as usize; w };
        s.v = [f64::from(rnd(80) - 40) / 400.0, f64::from(rnd(100) - 70) / 300.0, 0.5 + f64::from(rnd(100)) / 120.0];
        let n = [1, 1, 2, 5, 12][rnd(5) as usize];
        for j in 0..n {
            let mut w = if j == 0 { what(i) } else { rnd(8) as usize };
            if w == 8 && !s.guest { w = 0 } // the local player is a target of a guest's hook only
            let y = if rnd(3) == 0 { f64::from(rnd(20)) / 10.0 } else { 0.0 };
            let z = if i < 60 { 2.5 + f64::from(rnd(40)) / 10.0 } else { 0.2 + f64::from(rnd(30)) / 10.0 };
            let mut t = Target { what: w, on: 0, gone: if rnd(3) == 0 { 6 + rnd(20) } else { 0 }, at: [0.5 + f64::from(rnd(100) - 50) / 80.0, y, z], way: [0.0; 3] };
            if rnd(3) == 0 { t.way = [f64::from(rnd(20) - 10) / 100.0, 0.0, f64::from(rnd(20)) / 100.0] }
            s.targets.push(t);
        }
        if i >= 60 && i % 2 == 0 { // in a boat, a cart or on a mob, with a passenger behind and a dropped item in it
            let r = [4, 5, 0][rnd(3) as usize];
            let v = s.targets.len() + 1;
            s.targets.push(Target { what: r, at: [0.5, 0.0, 0.5 + f64::from(rnd(3)) / 4.0], ..Default::default() }); s.owner_on = v;
            s.targets.push(Target { what: [0, 2, 3, 0][rnd(4) as usize], on: v, at: [0.5, 0.4, 1.1], ..Default::default() });
            if rnd(2) == 0 { s.targets.push(Target { what: 6, on: v, at: [0.5, 1.4, 1.6], ..Default::default() }) }
        }
        all.push(("things", s));
    }
    let land = vec![([-20, -2, -20], [20, -1, 20], 1usize)];
    // a breeze that comes after the hook it has turned back; two breezes
    for i in 0..12 {
        let mut s = base.clone();
        s.fills = land.clone(); s.owner = [0.5, 0.0, 0.5]; s.at = [0.5, 1.4, 0.75]; s.v = [0.0, 0.1, 0.9 + f64::from(i) / 20.0]; s.ticks = 25; s.age = i % 9; s.seed = i64::from(i);
        s.targets.push(Target { what: 1, at: [0.5, 0.2, 3.6], way: [0.0, 0.0, -0.25 - f64::from(i % 4) / 8.0], ..Default::default() });
        if i % 3 == 2 { s.targets.push(Target { what: 1, at: [0.5, 0.2, -2.0], way: [0.0, 0.0, 0.3], ..Default::default() }) }
        all.push(("breeze", s));
    }
    // one that falls on a breeze: thrown up, and the second time it falls through
    for i in 0..6 {
        let mut s = base.clone();
        s.fills = land.clone(); s.owner = [0.5, 0.0, -4.5]; s.at = [0.4, 3.0 + f64::from(i) / 3.0, 0.5]; s.v = [0.0, -0.1, 0.0]; s.ticks = 50; s.seed = 70 + i64::from(i);
        s.targets.push(Target { what: 1, at: [0.5, 0.0, 0.5], ..Default::default() });
        all.push(("breeze", s));
    }
    // things whose near side lies on the last hundred thousandth before the border
    for i in 0..8 {
        let mut s = base.clone();
        s.fills = land.clone(); s.border = Some([-6.0, -6.0, 6.0, 6.0]); s.owner = [0.5, 0.0, 0.5]; s.at = [0.5, 1.4, 0.75]; s.v = [0.0, 0.1, 1.6]; s.ticks = 12; s.age = 10; s.seed = 80 + i64::from(i);
        s.targets.push(Target { what: 0, at: [0.5, 0.2, 6.75 - 1.15e-5 + f64::from(i) * 5e-7], ..Default::default() });
        all.push(("border", s));
    }
    // two things whose near sides are in one plane: which of them is caught
    for i in 0..12 {
        let mut s = base.clone();
        s.fills = land.clone(); s.owner = [0.5, 0.0, 0.5]; s.at = [0.5, 1.4, 0.75]; s.v = [0.0, -0.05, 0.8]; s.ticks = 12; s.age = i % 5 * 2; s.guest = i % 6 > 3;
        let (a, b, y) = [(7, 5, 0.6), (5, 7, 0.6), (2, 1, 0.0), (1, 2, 0.0), (8, 2, 0.0), (1, 8, 0.0)][i as usize % 6];
        for w in [a, b] { s.targets.push(Target { what: w, at: [0.5, y, 4.0 + f64::from(i / 6)], ..Default::default() }) }
        all.push(("twins", s));
    }
    // a guest's hook and the local player: caught, on the same vehicle, walking off, leaving
    for i in 0..24 {
        let mut s = base.clone();
        s.fills = land.clone(); s.guest = true; s.owner = [0.5, 0.0, 0.5]; s.at = [0.5, 1.4, 0.75]; s.v = [0.0, 0.0, 0.3 + f64::from(i % 5) / 5.0]; s.ticks = 20; s.seed = i64::from(i);
        s.targets.push(Target { what: 8, at: [0.5, 0.0, 1.9 + f64::from(i % 7) / 2.0], way: [0.02 * f64::from(i % 3), 0.0, 0.05], gone: if i % 4 == 3 { 12 } else { 0 }, on: if i % 2 == 0 { 2 } else { 0 } });
        if i % 2 == 0 { s.targets.push(Target { what: 4, at: [0.5, 0.0, 0.5], ..Default::default() }); s.owner_on = if i % 4 == 0 { 2 } else { 0 } }
        all.push(("local", s));
    }
    // slow casts from a vehicle, with those who ride along in front of it
    for i in 0..60 {
        let mut s = base.clone();
        s.fills = land.clone(); s.owner = [0.5, 0.0, 0.5]; s.at = [0.5, 1.2, 0.75 + f64::from(rnd(10)) / 20.0]; s.ticks = 25; s.seed = i64::from(i); s.owner_on = 1;
        s.v = [f64::from(rnd(20) - 10) / 90.0, f64::from(rnd(40) - 15) / 100.0, f64::from(rnd(90)) / 80.0];
        s.targets.push(Target { what: [4, 5, 0][i as usize % 3], at: [0.5, -0.4, 0.5], way: [0.0, 0.0, -f64::from(rnd(3)) / 20.0], ..Default::default() });
        s.targets.push(Target { what: [0, 2, 3, 7][i as usize % 4], on: 1, at: [0.5, 0.0, 2.0 + f64::from(rnd(24)) / 20.0], way: [0.0, 0.0, f64::from(rnd(5) - 2) / 40.0], ..Default::default() });
        if i % 2 == 0 { s.targets.push(Target { what: 6, on: 1, at: [0.5, 1.0, 3.5], ..Default::default() }) }
        all.push(("riders", s));
    }
    // one that floats high in the air, out of the water that is no more, and comes down into the sea
    for i in 0..8 {
        let mut s = base.clone();
        s.fills = sea(3); s.state = 1; s.owner = [0.5, 1.0, -4.0]; s.at = [0.5, 1.0 + f64::from(i) * 2.0, 0.5]; s.v = [0.02, 0.0, 0.01]; s.ticks = 120; s.lured = 150; s.out = i % 3 * 5; s.seed = 9 + i64::from(i);
        all.push(("air", s));
    }
    // a server's hooks between two packets
    for i in 0..60 {
        let mut s = all[[0, 3, 7, 25, 28, 125, 129, 133, 137, 149, 151, 155, 156, 157, 193, 194, 196][i as usize % 17]].1.clone();
        s.client = true; s.targets.clear(); s.seed += i64::from(i); s.ticks = 70; s.lure = 0;
        if i % 6 == 5 { s.v = [0.0; 3]; s.ground = i % 12 == 11 }
        all.push(("client", s));
    }
    let mut out = casts.to_le_bytes().to_vec(); out.extend((all.len() as u32).to_le_bytes()); out.extend(reels.to_le_bytes()); out.extend([0; 4]); out.extend(o);
    let mut sum = std::collections::BTreeMap::<&str, [u32; 12]>::new();
    for (name, s) in &all { let r = run(s, &mut out); let e = sum.entry(name).or_default(); for i in 0..12 { e[i] += r[i] } }
    std::fs::write(std::env::args().nth(1).unwrap(), &out).unwrap();
    println!("{casts} casts, {} scenes, {} bytes\n{:9}{}", all.len(), out.len(), "", ["ticks", "fly", "bob", "hold", "ground", "bite", "sounds", "sprays", "landed", "closed", "gone", "let go"].map(|s| format!("{s:>7}")).concat());
    for (k, v) in sum { println!("{k:9}{}", v.map(|x| format!("{x:7}")).concat()) }
}
