//! host_trace.bin: hostile mobs of Horizon's mob AI harness, tick by tick (its mob_ai_probe example
//! reduced to one mob without block entities).
use crate::{
    out::Out,
    world::{Resources, player},
};
use horizon_client::{
    chunk::{Chunk, HEIGHT, MIN_Y},
    light::{LightTables, apply_lighting, light_chunk},
    mobs::{Mob, MobEvent, PlayerView, Seen, Species, Who, breeze, monster_brain, seen_grid::SeenGrid},
    world::World,
};
use horizon_core::{geometry::Vec3, random::RandomSource};
use std::{collections::BTreeMap, path::Path, sync::Arc};

/// The flat world of the harness: bedrock, two of dirt, grass; feet at y = -60. `build` adds blocks before the light.
pub fn flat(res: &Resources, tables: &LightTables, build: impl FnOnce(&mut World)) -> World {
    let mut world = World::new(res.state("air"), 0);
    let layers = ["bedrock", "dirt", "dirt", "grass_block"].map(|n| res.registry.default_state(&format!("minecraft:{n}")).unwrap());
    let plains = res.biomes.id("minecraft:plains");
    for cz in -6..=6 {
        for cx in -6..=6 {
            let mut chunk = Chunk::empty(cx, cz);
            for qy in 0..HEIGHT / 4 {
                for q in 0..16 {
                    chunk.set_biome_cell(q % 4, qy, q / 4, plains);
                }
            }
            world.chunks.insert((cx, cz), Arc::new(chunk));
            for at in 0..256 {
                for (y, layer) in layers.iter().enumerate() {
                    world
                        .set(cx * 16 + at % 16, MIN_Y + y as i32, cz * 16 + at / 16, *layer)
                        .unwrap();
                }
            }
        }
    }
    build(&mut world);
    let lit: Vec<_> = world
        .chunks
        .keys()
        .map(|&(x, z)| {
            let region: [[Option<&Chunk>; 3]; 3] = std::array::from_fn(|dz| {
                std::array::from_fn(|dx| {
                    world.chunks.get(&(x + dx as i32 - 1, z + dz as i32 - 1)).map(|c| &**c)
                })
            });
            let mut c = (*world.chunks[&(x, z)]).clone();
            apply_lighting(&mut c, light_chunk(&region, tables, true));
            c.lit = true;
            ((x, z), c)
        })
        .collect();
    for (k, c) in lit {
        world.chunks.insert(k, Arc::new(c));
    }
    world.day_time = 6000;
    world.game_time = 1000;
    world
}

fn hit(e: &MobEvent) -> f32 {
    match e {
        MobEvent::AttackPlayer(amount, ..)
        | MobEvent::AttackPlayerWithEffect { amount, .. }
        | MobEvent::DamagePlayer { amount, .. } => *amount,
        _ => 0.0,
    }
}

pub fn dump(res: &Resources, root: &str, dir: &str) {
    let mut runs = Vec::new();
    for (scenario, species) in ["zombie", "skeleton", "creeper", "spider"].iter().enumerate() {
        runs.extend((1..=4).map(|seed| (scenario as u32, *species, seed, 200)));
    }
    runs.push((4, "skeleton", 32, 120));
    runs.extend((1..=4).map(|seed| (5, "zombie", seed, 200)));
    let out = rows(res, root, &runs);
    let (checked, wrong) = compare(&out.0, &runs, root, dir);
    assert!(wrong.is_empty(), "{wrong:?}");
    println!("host: {checked} ticks agree with mob_ai_probe");
    out.save(dir, "host_trace.bin", 128);
}

/// docs/oracle/hostile.md 3: host_nether.bin, and the finalize of its three species in host_final2.bin.
pub fn nether(res: &Resources, root: &str, dir: &str) {
    let mut runs = Vec::new();
    for (scenario, species) in (6..).zip(NETHER) {
        runs.extend((1..=4).map(|seed| (scenario, species, seed, 400)));
    }
    let all = rows(res, root, &runs);
    let (checked, wrong) = compare(&all.0, &runs, root, dir);
    let mut out = Out::default();
    for row in all.0.chunks(128).filter(|r| !wrong.contains_key(&format!("s{}_{}", word(r, 0), word(r, 4)))) {
        out.0.extend_from_slice(row);
    }
    for (name, why) in &wrong {
        println!("host_nether: {name} is left out, Horizon's mob_ai_probe differs: {why}");
    }
    println!("host_nether: {checked} ticks agree with mob_ai_probe");
    out.save(dir, "host_nether.bin", 128);
    crate::spawn::finals(res, root, dir, 26, &NETHER, "host_final2.bin");
}

const NETHER: [&str; 3] = ["zoglin", "breeze", "shulker"];
/// Scenario, species, seed, ticks.
type Run = (u32, &'static str, i64, u32);

fn rows(res: &Resources, root: &str, runs: &[Run]) -> Out {
    let tables = LightTables::load(Path::new(root), res.registry, &res.facts).unwrap();
    let mut out = Out::default();
    for &(scenario, species, seed, ticks) in runs {
        let mut world = flat(res, &tables, |world| {
            let stone = res.state("stone");
            for (y, z) in (-60..=-58).flat_map(|y| (-3..=3).map(move |z| (y, z))).filter(|_| scenario == 5) {
                world.set(3, y, z, stone).unwrap();
            }
        });
        let kind = Arc::new(res.types.types[&format!("minecraft:{species}")].clone());
        let mut m = Mob::new(100_000, kind, Vec3::new(0.5, -60.0, 0.5), 0.0);
        m.persistent = true;
        m.random.set_seed(seed);
        // What mob_ai_probe draws again once the random is seeded.
        if monster_brain::has_brain(m.species()) {
            monster_brain::init(&mut m, seed);
        }
        // Without a player of its own the harness has one 5000 blocks east.
        let at = if scenario == 4 { Vec3::new(5000.0, -60.0, 0.0) } else { Vec3::new(6.5, -60.0, 0.5) };
        let target = PlayerView { look: [0.0, 0.0, 1.0], ..player(at) };
        let mut level = horizon_client::health::TestLevel::new(0);
        for tick in 1..=ticks {
            world.game_time += 1;
            let mut events = Vec::new();
            let path = m.ai.nav.path.as_ref().map(|p| (p.nodes.clone(), p.target));
            let (pose, peek) = (breeze::pose(&m), m.extra.counter);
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
            let now = m.ai.nav.path.as_ref().map(|p| (p.nodes.clone(), p.target));
            let damage: f32 = events.iter().map(hit).sum();
            let any = |f: fn(&MobEvent) -> bool| u32::from(events.iter().any(f));
            let start = out.0.len();
            out.u32(scenario);
            out.u32(seed as u32);
            out.u32(tick);
            out.u32(
                u32::from(m.on_ground)
                    | u32::from(m.horizontal_collision) << 1
                    | u32::from(m.is_aggressive()) << 2
                    | u32::from(m.ai.target == Some(Who::Player)) << 3
                    | u32::from(m.alive() && !m.removed) << 4
                    | u32::from(m.extra.using_item > 0) << 5,
            );
            out.v3([m.position.x, m.position.y, m.position.z]);
            out.v3([m.velocity.x, m.velocity.y, m.velocity.z]);
            out.f32(m.yaw);
            out.f32(m.head_yaw);
            out.f32(m.head_pitch);
            out.f32(m.health);
            let shot = any(|e| matches!(e, MobEvent::Projectile(..)));
            let (swell, special) = match m.species() {
                Species::Breeze => {
                    let now = breeze::pose(&m);
                    let begins = |p| u32::from(now == p && pose != p);
                    let landed = u32::from(pose == breeze::LONG_JUMPING && now != pose);
                    let bits = shot | begins(breeze::LONG_JUMPING) << 1 | landed << 2 | begins(breeze::SLIDING) << 3;
                    (i32::from(now), Some(bits))
                }
                Species::Shulker => {
                    let teleported = any(|e| matches!(e, MobEvent::LevelEvent { id: 2016, .. }));
                    let bits = shot | teleported << 1 | u32::from(m.extra.counter != peek) << 2;
                    (m.extra.counter as i32, Some(bits))
                }
                _ => (m.swell, None),
            };
            out.i32(swell);
            out.i32(m.fire_ticks);
            out.i32(m.extra.using_item);
            out.u32(special.unwrap_or(
                u32::from(damage > 0.0)
                    | any(|e| matches!(e, MobEvent::BowShot { .. })) << 1
                    | any(|e| matches!(e, MobEvent::Explode(..))) << 2
                    | u32::from(now.is_some() && now != path) << 3,
            ));
            out.u64(m.random.state() as u64);
            out.f32(damage);
            out.u32(0);
            // The fields of the request end at 120.
            out.fixed(&[], 16);
            assert_eq!(out.0.len() - start, 128);
        }
    }
    out
}

fn word(row: &[u8], at: usize) -> u32 {
    u32::from_le_bytes(row[at..at + 4].try_into().unwrap())
}
fn long(row: &[u8], at: usize) -> u64 {
    u64::from_le_bytes(row[at..at + 8].try_into().unwrap())
}

/// Every row against Horizon's own mob_ai_probe on the same scenarios: position, motion, health and
/// random state.
fn compare(rows: &[u8], runs: &[Run], root: &str, dir: &str) -> (usize, BTreeMap<String, String>) {
    let mut text = String::new();
    for (scenario, species, seed, ticks) in runs.iter().copied() {
        text += &format!("scenario s{scenario}_{seed} ticks={ticks}\norigin 0 0\n");
        if scenario != 4 {
            text += "player 6.5 -60 0.5\n";
        }
        if scenario == 5 {
            text += "fill 3 -60 -3 3 -58 3 minecraft:stone\n";
        }
        text += &format!("mob minecraft:{species} 0.5 -60 0.5 0 {seed} persistent\nend\n");
    }
    check(rows, &text, 76, 96, root, dir)
}

/// The rows (128 bytes, `hp` and `rng` say where health and random state are) of the scenarios `s<number>_<seed>` in
/// `text` against Horizon's mob_ai_probe: the ticks that agree, and per run that does not the first difference.
pub fn check(rows: &[u8], text: &str, hp: usize, rng: usize, root: &str, dir: &str) -> (usize, BTreeMap<String, String>) {
    let input = format!("{dir}/host.in");
    std::fs::write(&input, text).unwrap();
    let answer = crate::probes::run(
        || crate::mob_ai_probe::main().unwrap(),
        &[root, &input, &format!("{dir}/host.tmp")],
    );
    std::fs::remove_file(&input).unwrap();
    let (mut run, mut checked, mut wrong) = (String::new(), 0, BTreeMap::new());
    let rows: std::collections::HashMap<(String, u32), &[u8]> = rows
        .chunks(128)
        .map(|r| ((format!("s{}_{}", word(r, 0), word(r, 4)), word(r, 8)), r))
        .collect();
    for line in answer.lines() {
        if let Some(name) = line.strip_prefix("== ") {
            run = name.to_owned();
            continue;
        }
        let mut fields = line.split('\t');
        let head = fields.next().unwrap();
        let tick: u32 = head.split(' ').next().unwrap().parse().unwrap();
        if tick == 0 || head.contains("sound") {
            continue;
        }
        let Some(row) = rows.get(&(run.clone(), tick)).copied() else { continue };
        if head.contains("removed") {
            if word(row, 12) & 16 != 0 {
                wrong.entry(run.clone()).or_insert(format!("tick {tick}: gone in the probe only"));
            }
            continue;
        }
        for field in fields {
            let (key, value) = field.split_once(' ').unwrap();
            let hex = |s: &str| u64::from_str_radix(s, 16).unwrap();
            let same = match key {
                "p" => value.split(',').enumerate().all(|(i, v)| hex(v) == long(row, 16 + i * 8)),
                "v" => value.split(',').enumerate().all(|(i, v)| hex(v) == long(row, 40 + i * 8)),
                "hp" => hex(value) == u64::from(word(row, hp)),
                "rng" => hex(value) == long(row, rng),
                _ => continue,
            };
            if !same {
                wrong.entry(run.clone()).or_insert(format!("tick {tick}: {key} differs"));
            }
        }
        checked += usize::from(!wrong.contains_key(&run));
    }
    (checked, wrong)
}
