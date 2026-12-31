//! docs/oracle/path.md: block path types, searches on random terrain, goals and controls.
use crate::{
    data::Below,
    out::Out,
    world::{Resources, player},
};
use horizon_client::{
    health::TestLevel,
    mobs::{
        Mob, MobWorld,
        data::PathComputationType,
        goals::{
            Cx, Float, Goal, LookAtPlayer, MeleeAttack, NearestTarget, RandomLookAround, Stroll,
        },
        path::{Evaluator, Finder, PATH_TYPES, PathMob, PathType},
    },
    world::World,
};
use horizon_core::{
    geometry::{Vec3, trig},
    random::{EntityRandom, LegacyRandom, RandomSource, XoroshiroRandom},
};
use horizon_world::registry::BlockStateId;
use std::sync::Arc;

const PALETTE: [&str; 24] = [
    "air", "stone", "water", "lava", "stone_slab[type=bottom]", "oak_leaves", "cactus", "fire",
    "oak_fence", "oak_fence_gate", "oak_door[half=lower]", "oak_door[half=upper]",
    "iron_door[half=lower]", "iron_door[half=upper]", "magma_block", "white_carpet", "rail",
    "honey_block", "powder_snow", "oak_trapdoor", "cobblestone_wall", "campfire",
    "sweet_berry_bush[age=3]", "oak_door[half=lower,open=true]",
];
const TERRAINS: usize = 48;
type Terrain = [u8; 32 * 16 * 32];

fn at(x: usize, y: usize, z: usize) -> usize {
    (y * 32 + z) * 32 + x
}

fn terrain(rng: &mut XoroshiroRandom) -> Terrain {
    let mut t = [0u8; 32 * 16 * 32];
    let mut floor = [[0usize; 32]; 32];
    for z in 0..32 {
        for x in 0..32 {
            let from = match (x, z) {
                (0, 0) => 3,
                (0, _) => floor[z - 1][0] as i32,
                (_, 0) => floor[0][x - 1] as i32,
                _ if rng.below(2) == 0 => floor[z][x - 1] as i32,
                _ => floor[z - 1][x] as i32,
            };
            let step = if rng.below(3) == 0 { rng.below(3) - 1 } else { 0 };
            floor[z][x] = (from + step).clamp(2, 8) as usize;
            (0..=floor[z][x]).for_each(|y| t[at(x, y, z)] = 1);
        }
    }
    for pool in 0..4 {
        let (w, d) = (3 + rng.below(4) as usize, 3 + rng.below(4) as usize);
        let (x0, z0) = (rng.below(32 - w as i32) as usize, rng.below(32 - d as i32) as usize);
        let top = floor[z0][x0];
        if top == 99 {
            continue; // inside an earlier pool
        }
        for z in z0..z0 + d {
            for x in x0..x0 + w {
                (top + 1..16).for_each(|y| t[at(x, y, z)] = 0);
                (0..top - 1).for_each(|y| t[at(x, y, z)] = 1);
                (top - 1..=top).for_each(|y| t[at(x, y, z)] = if pool == 3 { 3 } else { 2 });
                floor[z][x] = 99;
            }
        }
    }
    for z in 0..32 {
        for x in 0..32 {
            let y = floor[z][x] + 1;
            if y > 13 {
                continue;
            }
            if rng.below(1024) < 40 {
                t[at(x, y, z)] = 1;
                t[at(x, y + 1, z)] = 1;
            } else if rng.below(100) < 12 {
                let block = 3 + rng.below(21) as u8;
                let (low, high) = match block {
                    3 | 10 | 11 => (10, 11),
                    12 | 13 => (12, 13),
                    23 => (23, 11),
                    other => (other, 0),
                };
                t[at(x, y, z)] = low;
                t[at(x, y + 1, z)] = high;
            }
        }
    }
    t
}

fn build(r: &Resources, palette: &[BlockStateId], t: &Terrain) -> World {
    let mut world = r.empty(-2..=1);
    for y in 0..16 {
        for z in 0..32 {
            for x in 0..32 {
                let block = t[at(x, y, z)];
                if block != 0 {
                    let (x, z) = (x as i32 - 16, z as i32 - 16);
                    world.set(x, y as i32, z, palette[block as usize]).unwrap();
                }
            }
        }
    }
    world
}

pub fn dump(r: &Resources, dir: &str) {
    let mut out = Out::default();
    for id in 0..r.registry.len() as u32 {
        let id = BlockStateId(id);
        let s = r.data.state(id);
        out.u8(s.path as u8);
        let kinds = [PathComputationType::Land, PathComputationType::Water, PathComputationType::Air];
        out.u8((0..3).map(|i| u8::from(r.data.block_pathfindable(id, kinds[i])) << i).sum());
        out.u16(0);
        out.f32(s.top);
    }
    out.save(dir, "path_states.bin", 8);

    let mut rng = XoroshiroRandom::new(7001);
    let palette: Vec<_> = PALETTE.iter().map(|p| r.state(p)).collect();
    let terrains: Vec<_> = (0..TERRAINS).map(|_| terrain(&mut rng)).collect();
    let mut bytes = Out::default();
    terrains.iter().for_each(|t| bytes.0.extend(t));
    bytes.save(dir, "path_terrain.bin", 32 * 16 * 32);

    let mut cases = Out::default();
    for (n, t) in terrains.iter().enumerate() {
        let world = build(r, &palette, t);
        let w = r.view(&world, None, &[], 0);
        for case in 0..40 {
            search(&w, n as u32, case, &mut rng, &mut cases);
        }
    }
    cases.save(dir, "path_cases.bin", 1184);

    let mut out = Out::default();
    let marks = [0.0, 1e-9, 1.0, 1e6, -0.0, -1e-9, -1.0, -1e6];
    for i in 0..20000 {
        let (y, x) = if i < 64 {
            (marks[i / 8], marks[i % 8])
        } else {
            (rng.next_double() * 200.0 - 100.0, rng.next_double() * 200.0 - 100.0)
        };
        out.f64(y);
        out.f64(x);
        out.f32(trig::atan2_degrees(y, x));
    }
    out.save(dir, "ai_atan2.bin", 20);

    let mut out = Out::default();
    for scenario in 0..2 {
        for (n, t) in terrains.iter().take(4).enumerate() {
            steps(r, &build(r, &palette, t), scenario, n as u32, &mut out);
        }
    }
    out.save(dir, "ai_steps.bin", 128);
}

fn search(w: &MobWorld, terrain: u32, case: usize, rng: &mut XoroshiroRandom, out: &mut Out) {
    let kind = case % 4;
    let bit = |rng: &mut XoroshiroRandom| rng.below(2) == 0;
    let (breach, shallow) = (kind == 1 && bit(rng), kind == 3 && bit(rng));
    let evaluator = match kind {
        0 => Evaluator::Walk,
        1 => Evaluator::Swim { breach },
        2 => Evaluator::Fly,
        _ => Evaluator::Amphibious { prefers_shallow: shallow },
    };
    let free = |rng: &mut XoroshiroRandom| {
        [rng.below(30) - 15, 1 + rng.below(13), rng.below(30) - 15]
    };
    // A cell the kind can stand in, if a hundred tries find one.
    let good = |rng: &mut XoroshiroRandom| {
        let mut p = free(rng);
        for _ in 0..400 {
            let t = w.path_type_static(p[0], p[1], p[2]);
            if match kind {
                1 => t == PathType::Water,
                3 => t == PathType::Water || t == PathType::Walkable,
                _ => t == PathType::Walkable,
            } {
                break;
            }
            p = free(rng);
        }
        p
    };
    let start = if case % 3 == 2 { free(rng) } else { good(rng) };
    let targets: Vec<_> = (0..1 + rng.below(2))
        .map(|_| if rng.below(4) == 0 { free(rng) } else { good(rng) })
        .collect();
    let mut malus = [None; PATH_TYPES];
    malus[PathType::Water as usize] = match kind {
        1 | 3 => Some(0.0),
        2 if case % 8 == 2 => Some(-1.0),
        _ => None,
    };
    let mob = PathMob {
        position: Vec3::new(
            f64::from(start[0]) + 0.3 + rng.next_double() * 0.4,
            f64::from(start[1]),
            f64::from(start[2]) + 0.3 + rng.next_double() * 0.4,
        ),
        width: [0.4, 0.6, 0.9, 1.4, 2.0][rng.below(5) as usize],
        height: [0.6, 0.9, 1.8, 2.7][rng.below(4) as usize],
        on_ground: rng.below(4) != 0,
        in_water: kind == 1 || w.path_type_static(start[0], start[1], start[2]) == PathType::Water,
        max_up_step: [0.6, 1.0][rng.below(2) as usize],
        max_fall_distance: 3 + rng.below(3),
        malus,
        can_float: bit(rng),
        can_open_doors: bit(rng),
        can_pass_doors: bit(rng),
        can_walk_over_fences: rng.below(4) == 0,
        stands_on_lava: rng.below(8) == 0,
        home: (rng.below(8) == 0).then(|| free(rng)),
    };
    let flat = rng.below(4) == 0;
    let reach = rng.below(3);
    let max_len = 8.0 + rng.below(41) as f32;
    let max_visited = [64, 256, 512, 1024][rng.below(4) as usize];
    let seed = rng.next_long();
    let mut random = EntityRandom::own(LegacyRandom::new(seed));
    let path = Finder::new(w, &mob, evaluator)
        .horizontal_step_cost(flat)
        .with_random(&mut random)
        .find(&targets, max_len, reach, max_visited);

    let flags = [
        mob.on_ground, mob.in_water, mob.can_float, mob.can_open_doors, mob.can_pass_doors,
        mob.can_walk_over_fences, mob.stands_on_lava, mob.home.is_some(), flat, breach, shallow,
    ];
    out.u32(terrain);
    out.u32(kind as u32);
    out.u32(flags.iter().enumerate().map(|(i, f)| u32::from(*f) << i).sum());
    out.i32(reach);
    out.f32(max_len);
    out.i32(max_visited);
    out.f32(mob.width);
    out.f32(mob.height);
    out.f32(mob.max_up_step);
    out.i32(mob.max_fall_distance);
    out.f32(malus[PathType::Water as usize].unwrap_or(f32::NAN));
    out.u32(targets.len() as u32);
    out.i64(seed);
    out.f64(mob.position.x);
    out.f64(mob.position.y);
    out.f64(mob.position.z);
    mob.home.unwrap_or_default().iter().for_each(|v| out.i32(*v));
    (0..2).for_each(|i| targets.get(i).copied().unwrap_or_default().iter().for_each(|v| out.i32(*v)));
    out.i32(0);
    let nodes = path.as_ref().map_or(&[][..], |p| &p.nodes[..]);
    out.u32(u32::from(path.is_some()));
    out.u32(path.as_ref().map_or(0, |p| u32::from(p.reached)));
    out.u32(nodes.len() as u32);
    out.f32(path.as_ref().map_or(0.0, |p| p.dist_to_target));
    path.as_ref().map_or([0; 3], |p| p.target).iter().for_each(|v| out.i32(*v));
    out.u32(0);
    out.i64(random.next_long());
    for i in 0..64 {
        let n = nodes.get(i);
        out.i32(n.map_or(0, |n| n.x));
        out.i32(n.map_or(0, |n| n.y));
        out.i32(n.map_or(0, |n| n.z));
        out.u32(n.map_or(0, |n| n.kind as u32));
    }
}

fn steps(r: &Resources, world: &World, scenario: u32, terrain: u32, out: &mut Out) {
    let y = {
        let w = r.view(world, None, &[], 0);
        (0..16).rev().find(|y| w.path_type_static(0, *y, 0) == PathType::Walkable)
            .or_else(|| (0..16).rev().find(|y| w.solid(0, *y - 1, 0)))
            .unwrap()
    };
    let start = Vec3::new(0.5, f64::from(y), 0.5);
    let player = player(Vec3::new(start.x + 5.0, start.y, start.z + 3.0));
    let kind = Arc::new(r.types.types[["minecraft:cow", "minecraft:zombie"][scenario as usize]].clone());
    let random = EntityRandom::own(LegacyRandom::new(i64::from(terrain) + 7));
    let mut m = Mob::with_random(2, kind, start, 0.0, random);
    m.on_ground = true;
    m.age = 0;
    m.ai.goals.clear();
    m.ai.targets.clear();
    let mut names: [Vec<&'static str>; 2] = Default::default();
    let mut add = |m: &mut Mob, target: bool, priority: i32, goal: Box<dyn Goal>| {
        names[usize::from(target)].push(goal.name());
        if target { &mut m.ai.targets } else { &mut m.ai.goals }.add_boxed(priority, goal);
    };
    if scenario == 0 {
        add(&mut m, false, 0, Box::new(Float));
        add(&mut m, false, 5, Box::new(Stroll::avoiding_water(1.0)));
        add(&mut m, false, 6, Box::new(LookAtPlayer::new(6.0)));
        add(&mut m, false, 7, Box::new(RandomLookAround::default()));
    } else {
        add(&mut m, false, 2, Box::new(MeleeAttack::new(1.0, false).zombie()));
        add(&mut m, false, 7, Box::new(Stroll::avoiding_water(1.0)));
        add(&mut m, false, 8, Box::new(LookAtPlayer::new(8.0)));
        add(&mut m, false, 8, Box::new(RandomLookAround::default()));
        add(&mut m, true, 2, Box::new(NearestTarget::player(true)));
    }
    let mut level = TestLevel::new(0);
    let mut events = Vec::new();
    row(&m, scenario, terrain, 0, &names, out);
    for tick in 1..=2000u32 {
        m.previous = m.position;
        m.previous_yaw = m.yaw;
        m.previous_body_yaw = m.body_yaw;
        m.previous_head_yaw = m.head_yaw;
        m.previous_head_pitch = m.head_pitch;
        m.age += 1;
        m.ai.seen_cache.clear();
        let w = r.view(world, Some(&player), &[], i64::from(tick));
        let mut targets = std::mem::take(&mut m.ai.targets);
        let mut goals = std::mem::take(&mut m.ai.goals);
        {
            let mut level = level.level();
            let mut cx = Cx { w: &w, level: &mut level, events: &mut events };
            if (i64::from(m.age) + i64::from(m.id)) % 2 != 0 && m.age > 1 {
                targets.tick_running(&mut m, &mut cx, false);
                goals.tick_running(&mut m, &mut cx, false);
            } else {
                targets.tick(&mut m, &mut cx);
                goals.tick(&mut m, &mut cx);
            }
        }
        m.ai.targets = targets;
        m.ai.goals = goals;
        m.nav_tick(&w);
        m.move_control_tick(&w, &mut events);
        m.look_control_tick();
        m.jump_control_tick();
        if let Some(n) = m.ai.nav.path.as_ref().filter(|p| !p.is_done()).map(|p| p.next_node()) {
            let (x, z) = (f64::from(n.x) + 0.5, f64::from(n.z) + 0.5);
            let (dx, dz) = (x - m.position.x, z - m.position.z);
            let l = (dx * dx + dz * dz).sqrt();
            if l > 0.15 {
                m.position.x += dx / l * 0.15;
                m.position.z += dz / l * 0.15;
            } else {
                m.position = Vec3::new(x, f64::from(n.y), z);
            }
        }
        m.body_rotation_tick();
        events.clear();
        row(&m, scenario, terrain, tick, &names, out);
    }
}

fn row(m: &Mob, scenario: u32, terrain: u32, tick: u32, names: &[Vec<&'static str>; 2], out: &mut Out) {
    let start = out.0.len();
    out.u32(scenario);
    out.u32(terrain);
    out.u32(tick);
    let walking = m.ai.nav.path.as_ref().is_some_and(|p| !p.is_done());
    let flags = [m.ai.jumping, m.ai.aggressive, walking, m.ai.target.is_some()];
    out.u32(flags.iter().enumerate().map(|(i, f)| u32::from(*f) << i).sum());
    [m.position.x, m.position.y, m.position.z].iter().for_each(|v| out.f64(*v));
    m.ai.mov.wanted.iter().for_each(|v| out.f64(*v));
    for v in [m.yaw, m.head_pitch, m.head_yaw, m.body_yaw, m.ai.speed, m.ai.xxa, m.ai.yya, m.ai.zza] {
        out.f32(v);
    }
    out.u64(m.random.clone().state());
    for (selector, names) in [&m.ai.goals, &m.ai.targets].into_iter().zip(names) {
        let running = selector.running_names();
        out.u32(names.iter().enumerate().map(|(i, n)| u32::from(running.contains(n)) << i).sum());
    }
    out.0.resize(start + 128, 0);
}
