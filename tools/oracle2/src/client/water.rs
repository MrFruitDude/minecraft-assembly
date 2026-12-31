//! docs/oracle/animal_water.md: aw_trace.bin, water and air animals tick by tick in the world of `host.rs` with a
//! basin, and aw_final.bin, the finalize of packs of four (in `spawn.rs`).
use crate::{
    host::{check, flat},
    out::Out,
    world::{Resources, player},
};
use horizon_client::{
    light::LightTables,
    mobs::{Mob, PlayerView, Seen, Species, seen_grid::SeenGrid},
    world::World,
};
use horizon_core::{geometry::Vec3, random::RandomSource};
use std::{
    panic::{AssertUnwindSafe, catch_unwind},
    path::Path,
    sync::Arc,
};

const BASIN: [f64; 3] = [0.5, -57.5, 0.5];
const GRASS: [f64; 3] = [12.5, -60.0, 0.5];
const HIGH: [f64; 3] = [12.5, -50.0, 0.5];
type Scenario = (&'static str, [f64; 3], Option<[f64; 3]>, u32);
/// Species, start, player (none = 5000 blocks east), ticks.
const SCENARIOS: [Scenario; 16] = [
    ("tropical_fish", BASIN, None, 300),
    ("tropical_fish", GRASS, None, 60),
    ("pufferfish", BASIN, Some([1.5, -58.0, 0.5]), 300),
    ("glow_squid", BASIN, None, 300),
    ("glow_squid", GRASS, None, 60),
    ("cod", BASIN, Some([6.5, -58.0, 0.5]), 300),
    ("axolotl", BASIN, None, 400),
    ("axolotl", GRASS, None, 400),
    ("tadpole", BASIN, None, 400),
    ("dolphin", BASIN, None, 400),
    ("frog", GRASS, None, 400),
    ("allay", [12.5, -58.0, 0.5], None, 400),
    ("nautilus", BASIN, None, 400),
    ("zombie_nautilus", BASIN, None, 400),
    ("happy_ghast", HIGH, None, 400),
    ("happy_ghast", HIGH, None, 400),
];
/// The happy ghast that is a baby.
const BABY: usize = 15;

fn basin(res: &Resources, world: &mut World) {
    for (name, r) in [("stone", 9), ("water[level=0]", 8)] {
        let state = res.state(name);
        for y in -60..=-55 {
            for (x, z) in (-r..=r).flat_map(|x| (-r..=r).map(move |z| (x, z))) {
                world.set(x, y, z, state).unwrap();
            }
        }
    }
}

fn run(res: &Resources, tables: &LightTables, n: usize, seed: i64) -> Out {
    let (species, start, near, ticks) = SCENARIOS[n];
    let mut world = flat(res, tables, |world| basin(res, world));
    let kind = Arc::new(res.types.types[&format!("minecraft:{species}")].clone());
    let mut m = Mob::new(100_000, kind, Vec3::new(start[0], start[1], start[2]), 0.0);
    if n == BABY {
        m.extra.age = -24000;
    }
    m.persistent = true;
    m.random.set_seed(seed);
    // What mob_ai_probe draws again once the random is seeded.
    if matches!(m.species(), Species::Cod | Species::Salmon | Species::TropicalFish) {
        let delay = horizon_client::mobs::aquatic::FollowFlockLeader::next_start_tick(&mut m);
        m.ai.goals.set_start_delay("FollowFlockLeaderGoal", delay);
    }
    if horizon_client::mobs::animal_brain::kind_of(&m).is_some() {
        horizon_client::mobs::animal_brain::init(&mut m, seed);
    }
    let [x, y, z] = near.unwrap_or([5000.0, -60.0, 0.0]);
    let target = PlayerView { look: [0.0, 0.0, 1.0], ..player(Vec3::new(x, y, z)) };
    let mut level = horizon_client::health::TestLevel::new(0);
    let mut out = Out::default();
    for tick in 1..=ticks {
        world.game_time += 1;
        let mut events = Vec::new();
        if !m.removed {
            let snapshot: Vec<Seen> = vec![m.seen(Some(target.uuid), &res.items)];
            let grid = SeenGrid::new(snapshot.iter().map(|e| e.bounds));
            let mut w = res.view(&world, Some(&target), &snapshot, world.game_time);
            w.player_identity = None;
            w.others_grid = Some(&grid);
            w.monsters_burn = true;
            w.sea_level = -63;
            let mut pushes = horizon_client::mobs::PendingPushes::default();
            horizon_client::mobs::apply_mob_pushes(&mut m, &mut pushes);
            let alive = m.tick(&w, &mut level.level(), &mut events);
            horizon_client::mobs::take_mob_pushes(&mut events, 0, &mut pushes);
            m.removed |= !alive;
            horizon_client::mobs::apply_mob_pushes(&mut m, &mut pushes);
            horizon_client::mobs::ai::update_data_before_sync(&mut m);
        }
        let begin = out.0.len();
        out.u32(n as u32);
        out.u32(seed as u32);
        out.u32(tick);
        out.u32(
            u32::from(m.on_ground)
                | u32::from(m.horizontal_collision) << 1
                | u32::from(m.fluids.in_water) << 2
                | u32::from(m.ai.nav.path.is_some()) << 3
                | u32::from(m.alive() && !m.removed) << 4
                | u32::from(m.is_baby()) << 5,
        );
        out.v3([m.position.x, m.position.y, m.position.z]);
        out.v3([m.velocity.x, m.velocity.y, m.velocity.z]);
        [m.yaw, m.body_yaw, m.head_yaw, m.head_pitch, m.health].iter().for_each(|v| out.f32(*v));
        out.i32(m.air);
        match m.species() {
            Species::Pufferfish => [m.extra.size as i32, m.extra.counter as i32, m.extra.counter2 as i32, 0]
                .iter()
                .for_each(|v| out.i32(*v)),
            // Horizon's slots: 0 tentacle movement, 4 its speed, 5 rotate speed, 2 body rotation x.
            Species::Squid | Species::GlowSquid => [0, 4, 5, 2].iter().for_each(|i| out.f32(m.anim.v[*i])),
            _ => out.fixed(&[], 16),
        }
        out.u64(m.random.state() as u64);
        out.u64(level.random().state() as u64);
        out.u64(0);
        assert_eq!(out.0.len() - begin, 128);
    }
    out
}

pub fn dump(res: &Resources, root: &str, dir: &str) {
    let tables = LightTables::load(Path::new(root), res.registry, &res.facts).unwrap();
    let (mut runs, mut text, mut all) = (Vec::new(), String::new(), Vec::new());
    for (n, (species, start, near, ticks)) in SCENARIOS.iter().enumerate() {
        for seed in 1..=2 {
            let name = format!("s{n}_{seed}");
            let Ok(rows) = catch_unwind(AssertUnwindSafe(|| run(res, &tables, n, seed))) else {
                println!("aw_trace: {name} ({species}) does not run in the harness and is left out");
                continue;
            };
            text += &format!("scenario {name} ticks={ticks}\norigin 0 0\n");
            if let Some([x, y, z]) = near {
                text += &format!("player {x} {y} {z}\n");
            }
            text += "fill -9 -60 -9 9 -55 9 minecraft:stone\nfill -8 -60 -8 8 -55 8 minecraft:water[level=0]\n";
            let [x, y, z] = start;
            let baby = if n == BABY { " baby" } else { "" };
            text += &format!("mob minecraft:{species} {x} {y} {z} 0 {seed} persistent{baby}\nend\n");
            all.extend_from_slice(&rows.0);
            runs.push((name, *species, rows));
        }
    }
    let (checked, wrong) = check(&all, &text, 80, 104, root, dir);
    let mut out = Out::default();
    for (name, species, rows) in &runs {
        match wrong.get(name) {
            Some(why) => println!("aw_trace: {name} ({species}) is left out, Horizon's mob_ai_probe differs: {why}"),
            None => out.0.extend_from_slice(&rows.0),
        }
    }
    println!("aw_trace: {checked} ticks agree with mob_ai_probe");
    out.save(dir, "aw_trace.bin", 128);
    crate::spawn::packs(res, root, dir);
}
