//! Fixture for test/t_soul.s: when Soul Speed takes hold and lets go, wears the boots and shows, worked out by Horizon's own
//! tick_soul_speed and soul_speed_tick, which run here unchanged on a stand-in for its Game with the same fields. Test tooling only.
//!   E=reference/horizon/crates/horizon-client/src/game/items/enchant_effects.rs
//!   { echo 'impl Game {'; sed -n '/pub(super) fn tick_soul_speed/,/^    }$/p' $E | sed 's/pub(super) //'; echo '}'; } > build/gm/oracle/soul_tick.rs
//!   sed -n '/^pub(super) fn soul_speed_tick/,/^}/p' $E | sed -e 's/pub(super) //' -e '/wearer_random/s/impl RandomSource/random_source::Entity/' > build/gm/oracle/soul_show.rs
//! then build like climb_oracle.rs and run with the output file. File: u32 rows, 0; f64[6] the attribute sneaking_speed with Swift Sneak
//! 0 to 5; rows of {f64 place[3], place before[3], scale; u32 what (1 on the ground, 2 flies, 4 over a soul speed block, 8 landed,
//! 16 slid down honey), mode, level of the boots, how it came out (1 a soul, 2 its sound, 4 the sound of a slide, 8 its crumbs);
//! f64 added to the walking speed, movement efficiency; u32 times the boots wore so far; f32 pitch; f64 the soul's place[3], speed[3]}.
//! The level's random begins with the seed 1234, the player's with 987.
#![allow(dead_code)]
use horizon_core::{geometry::Vec3, position::BlockPos, random::{LegacyRandom, RandomSource}};
use std::cell::RefCell;

thread_local!(static WEARER: RefCell<LegacyRandom> = RefCell::new(LegacyRandom::new(987)));
mod random_source {
    use super::*;
    /// The player's own random, one and the same every time
    pub struct Entity(pub LegacyRandom);
    pub fn entity() -> Entity { Entity(WEARER.with(|w| w.borrow().clone())) }
    impl Drop for Entity { fn drop(&mut self) { WEARER.with(|w| *w.borrow_mut() = self.0.clone()) } }
    impl std::ops::Deref for Entity { type Target = LegacyRandom; fn deref(&self) -> &LegacyRandom { &self.0 } }
    impl std::ops::DerefMut for Entity { fn deref_mut(&mut self) -> &mut LegacyRandom { &mut self.0 } }
}
struct Ground { on_ground: bool }
struct Health { tick_count: i32 }
struct Dimensions { width: f32 }
#[derive(Default)]
struct Effects { on_soul_speed_block: bool, block: Option<BlockPos>, landed: bool, boots_level: u32, applied_level: u32 }
struct Player { client_side: bool, position: Vec3, old_position: Vec3, ground: Ground, flying: bool, health: Health, dimensions: Dimensions, location_effects: Effects, speed: f64, efficiency: f64 }
impl Player {
    fn set_modifier(&mut self, attribute: &str, _: &str, amount: f64, _: &str, on: bool) -> Result<(), ()> {
        *(if attribute == "minecraft:movement_speed" { &mut self.speed } else { &mut self.efficiency }) = if on { amount } else { 0.0 };
        Ok(())
    }
}
struct Boots(u32);
impl Boots { fn enchantment_level(&self, _: &str) -> u32 { self.0 } }
struct World { random: LegacyRandom }
struct Audio { pitch: Option<f32> }
impl Audio { fn play(&mut self, _: &str, _: Option<[f64; 3]>, _: f32, pitch: f32) { self.pitch = Some(pitch) } }
struct Stations { enchantments: () }
struct Game { player: Option<Player>, armor: [Option<Boots>; 4], riding: Option<()>, world: World, creative: bool, audio: Audio, stations: Stations, worn: u32 }
macro_rules! world_stations { ($g:expr) => { $g.stations } }
/// enchantment/soul_speed.json: linear base 0.0405, 0.0105 for each level above the first, and 1
fn soul_speed_modifiers(_: &(), level: u32) -> Vec<(String, String, f64, String)> {
    let add = |a: &str, n: f32| (a.to_owned(), String::new(), f64::from(n), "add_value".to_owned());
    vec![add("minecraft:movement_speed", 0.0405f32 + 0.0105f32 * (level - 1) as f32), add("minecraft:movement_efficiency", 1.0)]
}
impl Game {
    fn wear_boots(&mut self, n: u32) { self.worn += n }
    fn current_staff_vanished(&self) -> bool { false }
}
include!("../build/gm/oracle/soul_tick.rs");
include!("../build/gm/oracle/soul_show.rs");

fn main() {
    let mut out: Vec<u8> = vec![];
    let mut seed = 0x9e3779b97f4a7c15u64;
    let mut rnd = |n: u32| { seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17; (seed >> 33) as u32 % n };
    for l in 0..6 { out.extend((f64::from(0.3f32) + if l == 0 { 0.0 } else { f64::from(0.15f32 + 0.15f32 * (l - 1) as f32) }).min(1.0).to_le_bytes()) }
    let at = Vec3::new(0.5, 65.0, 0.5);
    let mut g = Game { player: Some(Player { client_side: false, position: at, old_position: at, ground: Ground { on_ground: true }, flying: false, health: Health { tick_count: 0 },
        dimensions: Dimensions { width: 0.6 }, location_effects: Effects::default(), speed: 0.0, efficiency: 0.0 }), armor: [None, None, None, None], riding: None,
        world: World { random: LegacyRandom::new(1234) }, creative: false, audio: Audio { pitch: None }, stations: Stations { enchantments: () }, worn: 0 };
    let (mut ground, mut soul, mut mode, mut boots, mut stands, mut scale) = (true, true, 0u32, 1u32, false, 1.0f64);
    const ROWS: u32 = 4000;
    for i in 0..ROWS {
        if rnd(if ground { 14 } else { 5 }) == 0 { ground = !ground }
        if rnd(if soul { 25 } else { 8 }) == 0 { soul = !soul }
        if rnd(if stands { 8 } else { 60 }) == 0 { stands = !stands }
        if rnd(if ground { 90 } else { 12 }) == 0 { boots = [0, 1, 1, 2, 2, 3, 3][rnd(7) as usize] }
        if rnd(300) == 0 { scale = [1.0, 0.7, 1.3][rnd(3) as usize] }
        let was = mode;
        if rnd(if mode == 0 { 90 } else { 12 }) == 0 { mode = [0, 1, 3, 3][rnd(4) as usize] }
        let fly = mode == 3 || mode == 1 && rnd(3) == 0;
        let landed = ground && rnd(20) == 0;
        let honey = rnd(6) == 0;
        let p = g.player.as_mut().unwrap();
        p.old_position = p.position;
        // a hair, a walk, a run, under the smallest step that counts, and now and then a fall
        let step = [0.1, 0.28, 0.9, 1.3, 1e-5, 1.4e-5][rnd(6) as usize];
        if !stands { p.position.x += step * f64::from(rnd(200) as i32 - 100) / 100.0; p.position.z += step * f64::from(rnd(200) as i32 - 90) / 100.0 }
        if rnd(30) == 0 { p.position.y += f64::from(rnd(3) as i32 - 1) }
        p.ground.on_ground = ground; p.flying = fly; p.health.tick_count = i as i32 + 1; p.dimensions.width = 0.6f32 * scale as f32;
        p.location_effects.on_soul_speed_block = soul; p.location_effects.landed = landed;
        g.creative = mode == 1; g.armor[3] = (boots > 0).then_some(Boots(boots)); g.audio.pitch = None;
        let mut how = 0;
        if honey { // motion.rs honey_block_inside
            if g.world.random.next_int_bound(5).unwrap() == 0 { how |= 4 }
            if g.world.random.next_int_bound(5).unwrap() == 0 { how |= 8 }
        }
        let shown = g.tick_soul_speed(was == 3 && mode != 3);
        let pitch = g.audio.pitch;
        let p = g.player.as_ref().unwrap();
        if shown.is_some() { how |= 1 }
        if pitch.is_some() { how |= 2 }
        let (sp, sv) = shown.unwrap_or(([0.0; 3], [0.0; 3]));
        for x in [p.position.x, p.position.y, p.position.z, p.old_position.x, p.old_position.y, p.old_position.z, scale] { out.extend(x.to_le_bytes()) }
        let what = u32::from(ground) | u32::from(fly) << 1 | u32::from(soul) << 2 | u32::from(landed) << 3 | u32::from(honey) << 4;
        for x in [what, mode, boots, how] { out.extend(x.to_le_bytes()) }
        for x in [p.speed, p.efficiency] { out.extend(x.to_le_bytes()) }
        out.extend(g.worn.to_le_bytes()); out.extend(pitch.unwrap_or(0.0).to_le_bytes());
        for x in sp.into_iter().chain(sv) { out.extend(x.to_le_bytes()) }
    }
    let mut all = ROWS.to_le_bytes().to_vec(); all.extend([0; 4]); all.extend(&out);
    std::fs::write(std::env::args().nth(1).unwrap(), all).unwrap();
    println!("{ROWS} rows, worn {}", g.worn);
}
