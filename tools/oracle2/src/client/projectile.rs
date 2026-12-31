//! proj_math.bin, proj_shoot.bin, proj_arrow.bin, proj_thrown.bin, expl_blocks.bin and expl_seen.bin
//! (docs/oracle/projectile.md).
use crate::{out::Out, world::Resources};
use horizon_client::{
    arrows::{self, ArrowScene},
    blocks::Fluid,
    collisions::SceneCollisions,
    items::ItemStack,
    projectiles::{Projectile, ProjectileKind},
    world::World,
};
use horizon_core::{
    geometry::{
        Vec3, VoxelShape,
        trig::{self, atan2},
    },
    java_hash_map::{JavaHashMap, JavaKey},
    position::BlockPos,
    random::{EntityRandom, LegacyRandom, RandomSource},
};
use horizon_world::{
    collision_context::{CollisionContext, CollisionEntity, CollisionItem, EntityContextKind},
    entity_obstruction::EntityIdentity,
    registry::BlockStateId,
    world_ray::{RayBlockMode, RayFluidMode, RayWorld, clip_world},
};
use std::{cmp::Ordering, io};

/// The game's own `ProjWorld`, cut out of its source by harness.py.
mod game_world {
    use horizon_client::{
        collisions::SceneCollisions,
        mobs::{MobWorld, Who},
        projectiles::{ProjectileWorld, border_stop},
    };
    use horizon_core::{
        geometry::{Aabb, Vec3, traverse_blocks},
        position::BlockPos,
    };
    include!(concat!(env!("ORACLE2_IN"), "/proj_world.rs"));
}
use game_world::ProjWorld;

fn terrain(res: &Resources) -> World {
    let mut world = res.empty(-8..=8);
    let boxes: [(&str, [i32; 6]); 7] = [
        ("stone", [-24, 24, 0, 0, -24, 24]),
        ("dirt", [-24, 24, 1, 3, -24, 24]),
        ("stone", [20, 20, 4, 20, -24, 24]),
        ("stone_slab[type=bottom,waterlogged=false]", [8, 9, 4, 4, -24, 24]),
        ("oak_fence", [14, 14, 4, 4, 0, 0]),
        ("obsidian", [-6, -6, 4, 8, -3, 3]),
        ("water[level=0]", [-16, -10, 1, 3, -4, 4]),
    ];
    for (name, [x0, x1, y0, y1, z0, z1]) in boxes {
        let state = res.state(name);
        for x in x0..=x1 {
            for y in y0..=y1 {
                for z in z0..=z1 {
                    world.set(x, y, z, state).unwrap();
                }
            }
        }
    }
    world
}

fn math(dir: &str) {
    let mut out = Out::default();
    for i in 0..257 {
        // The tables of trig.rs are private: the same two calls that fill them.
        let a = trig::fdlibm_asin(f64::from(i) / 256.0);
        out.v3([f64::from(i) / 256.0, a, horizon_core::jmath::cos(a)]);
    }
    let mut rng = LegacyRandom::new(1);
    for _ in 0..4096 {
        let y = rng.next_double() * 20.0 - 10.0;
        let x = rng.next_double() * 20.0 - 10.0;
        out.v3([y, x, atan2(y, x)]);
    }
    out.save(dir, "proj_math.bin", 24);
}

fn arrow() -> ProjectileKind {
    ProjectileKind::Arrow { base_damage: 2.0, critical: false, effect: None }
}
fn own(seed: i64) -> EntityRandom {
    EntityRandom::own(LegacyRandom::new(seed))
}

fn shoot(dir: &str) {
    let mut out = Out::default();
    for seed in 0..256i32 {
        let mut p = Projectile::new(arrow(), Vec3::ZERO, None).with_entity_random(own(seed.into()));
        let (pitch, yaw) = ((seed * 7 % 181 - 90) as f32, (seed * 37 % 360 - 180) as f32);
        let speed = if seed % 2 == 0 { 3.0 } else { 1.5 };
        p.shoot_from_rotation(pitch, yaw, 0.0, speed, 1.0, Vec3::new(0.1, -0.2, 0.05), seed % 4 == 0);
        out.u32(seed as u32);
        out.u32(0);
        out.v3([p.velocity.x, p.velocity.y, p.velocity.z]);
        out.f32(p.yaw);
        out.f32(p.pitch);
        out.u64(p.random.0.state());
    }
    out.save(dir, "proj_shoot.bin", 48);
}

/// The 80-byte record of proj_arrow.bin and proj_thrown.bin.
fn row(out: &mut Out, scenario: u32, tick: u32, p: &Projectile, gone: bool) {
    let a = p.arrow.as_deref();
    out.u32(scenario);
    out.u32(tick);
    out.v3([p.position.x, p.position.y, p.position.z]);
    out.v3([p.velocity.x, p.velocity.y, p.velocity.z]);
    out.f32(p.yaw);
    out.f32(p.pitch);
    out.i32(a.map_or(0, |a| a.shake));
    out.u32(
        u32::from(a.is_some_and(|a| a.in_ground))
            | u32::from(a.map_or(p.touching_water, |a| a.was_touching_water)) << 1
            | u32::from(gone) << 2,
    );
    out.u64(p.random.0.state());
}

fn arrows(res: &Resources, dir: &str) {
    let mut out = Out::default();
    let air = res.state("air");
    let starts: [([f64; 3], [f64; 3]); 8] = [
        ([0.5, 30.0, 0.5], [1.5, 1.0, 0.3]),
        ([0.5, 10.0, 0.5], [3.0, 0.1, 0.0]),
        ([0.5, 8.0, 0.5], [0.8, 0.2, 0.0]),
        ([10.5, 5.2, 0.5], [1.0, 0.0, 0.0]),
        ([-8.5, 6.0, 0.5], [-0.6, -0.4, 0.0]),
        ([0.5, 6.0, 0.5], [-2.0, 0.0, 0.0]),
        ([0.5, 10.0, 0.5], [3.0, 0.1, 0.0]),
        ([0.5, 30.0, 0.5], [1.5, 1.0, 0.3]),
    ];
    for (n, (at, v)) in starts.into_iter().enumerate() {
        let mut world = terrain(res);
        let kind = if n == 7 { ProjectileKind::Trident { critical: false } } else { arrow() };
        let mut p = Projectile::new(kind, Vec3::new(at[0], at[1], at[2]), None).with_entity_random(own(7));
        p.velocity = Vec3::new(v[0], v[1], v[2]);
        let item = if n == 7 { "minecraft:trident" } else { "minecraft:arrow" };
        p.arrow.as_mut().unwrap().set_item(&ItemStack::new(item, 1));
        let mut gone = false;
        for tick in 1..=100 {
            if n == 6 && tick == 20 {
                for y in 4..=20 {
                    for z in -24..=24 {
                        world.set(20, y, z, air).unwrap();
                    }
                }
            }
            if !gone {
                let no_rain = |_| false;
                let scene = ArrowScene {
                    world: &world,
                    registry: res.registry,
                    facts: &res.facts,
                    collision: &res.collision,
                    fluids: &res.motion.fluids,
                    loop_context: crate::test_resources::server_loop_context(),
                    raining: &no_rain,
                    mob_griefing: true,
                    tnt_explodes: true,
                    mob_hooks: None,
                    owners: &(),
                    can_harm_player: &(),
                    border: None,
                    portals: None,
                };
                gone = !arrows::tick(&mut p, &scene, &[]).0;
                p.arrow.as_mut().unwrap().events.clear();
            }
            row(&mut out, n as u32, tick, &p, gone);
        }
    }
    out.save(dir, "proj_arrow.bin", 80);
}

fn thrown(res: &Resources, dir: &str) {
    let mut out = Out::default();
    let world = terrain(res);
    let potion = || ProjectileKind::Potion(Box::new(ItemStack::new("minecraft:splash_potion", 1)), false);
    // Scenario 10, the firework rocket, is not a Projectile in Horizon and is left out.
    let kinds = [
        (0, ProjectileKind::Snowball),
        (1, ProjectileKind::ExperienceBottle),
        (2, potion()),
        (3, ProjectileKind::LlamaSpit),
        (4, ProjectileKind::SmallFireball),
        (5, ProjectileKind::LargeFireball { power: 1 }),
        (6, ProjectileKind::WitherSkull { dangerous: false }),
        (7, ProjectileKind::WitherSkull { dangerous: true }),
        (8, ProjectileKind::WindCharge),
        (9, ProjectileKind::DragonFireball),
        (11, ProjectileKind::Snowball),
    ];
    for (n, kind) in kinds {
        let pool = n == 11;
        let at = if pool { Vec3::new(-8.5, 6.0, 0.5) } else { Vec3::new(0.5, 30.0, 0.5) };
        let mut p = Projectile::new(kind, at, None).with_entity_random(own(7));
        p.velocity = if pool { Vec3::new(-0.6, -0.4, 0.0) } else { Vec3::new(0.7, 0.4, -0.2) };
        let mut gone = false;
        for tick in 1..=100 {
            if !gone {
                let view = res.view(&world, None, &[], i64::from(tick));
                gone = !p.tick(&ProjWorld { w: &view, targets: &[], border: None }).0;
            }
            row(&mut out, n, tick, &p, gone);
        }
    }
    out.save(dir, "proj_thrown.bin", 80);
}

/// `BlockPos` with Java's `Vec3i.hashCode` and `compareTo`, as in Horizon's explosion.rs.
#[derive(Clone, Copy, PartialEq, Eq)]
struct Key([i32; 3]);
impl JavaKey for Key {
    fn java_hash(&self) -> i32 {
        let [x, y, z] = self.0;
        y.wrapping_add(z.wrapping_mul(31)).wrapping_mul(31).wrapping_add(x)
    }
    fn comparable_compare(&self, other: &Self) -> Option<Ordering> {
        let ([x, y, z], [ox, oy, oz]) = (self.0, other.0);
        Some(y.cmp(&oy).then(z.cmp(&oz)).then(x.cmp(&ox)))
    }
    fn tie_break(&self, _: &Self) -> Ordering {
        Ordering::Less
    }
}

/// `ServerExplosion.calculateExplodedPositions`: the step by step version that Horizon's test
/// `rays_reusing_their_last_block_explode_what_each_step_did` holds its faster one to.
fn cells(res: &Resources, world: &World, random: &mut LegacyRandom, center: [f64; 3], radius: f32) -> Vec<[i32; 3]> {
    let mut set: JavaHashMap<Key, ()> = JavaHashMap::default();
    for xx in 0..16 {
        for yy in 0..16 {
            for zz in 0..16 {
                if ![xx, yy, zz].iter().any(|v| *v == 0 || *v == 15) {
                    continue;
                }
                let d = [xx, yy, zz].map(|v| f64::from(v as f32 / 15.0 * 2.0 - 1.0));
                let length = (d[0] * d[0] + d[1] * d[1] + d[2] * d[2]).sqrt();
                let d = d.map(|v| v / length);
                let mut power = radius * (0.7 + random.next_float() * 0.6);
                let mut at = center;
                while power > 0.0 {
                    let pos = at.map(|v| v.floor() as i32);
                    if !(world.bottom_y()..world.top_y()).contains(&pos[1]) {
                        break;
                    }
                    let state = world.block(pos[0], pos[1], pos[2]);
                    let f = res.facts.get(state);
                    if !res.facts.is_air(state) || f.fluid != Fluid::None {
                        let fluid = if f.fluid != Fluid::None { 100.0f32 } else { 0.0 };
                        power -= (f.explosion_resistance.max(fluid) + 0.3) * 0.3;
                    }
                    if power > 0.0 {
                        set.put(Key(pos), ());
                    }
                    for k in 0..3 {
                        at[k] += d[k] * f64::from(0.3f32);
                    }
                    power -= 0.225_000_01;
                }
            }
        }
    }
    set.entries().map(|(k, ())| k.0).collect()
}

fn blasts(res: &Resources, dir: &str) {
    let mut out = Out::default();
    let runs = [
        ([0.5, 4.0612, 0.5], 4.0, false),
        ([0.5, 5.5, 0.5], 3.0, false),
        ([-4.3, 6.1, 0.2], 6.0, false),
        ([18.9, 9.5, 0.5], 1.0, true),
        ([-9.5, 4.5, 0.5], 5.0, true),
        ([0.5, 4.5, 0.5], 7.0, false),
    ];
    let (air, fire) = (res.state("air"), res.state("fire"));
    for (n, (center, radius, burns)) in runs.into_iter().enumerate() {
        for seed in 1..=4 {
            let mut world = terrain(res);
            let mut random = LegacyRandom::new(seed);
            let mut targets = cells(res, &world, &mut random, center, radius);
            let mut write = |p: [i32; 3], kind: u32| {
                out.u32(n as u32);
                out.u32(seed as u32);
                p.iter().for_each(|v| out.i32(*v));
                out.u32(kind);
            };
            // explosion_block_step: Util.shuffle, then every block, then the fire. Drops draw from
            // their own random sequences.
            for i in (2..=targets.len()).rev() {
                targets.swap(i - 1, random.next_int_bound(i as i32).unwrap() as usize);
            }
            for p in &targets {
                write(*p, 0);
                world.set(p[0], p[1], p[2], air).unwrap();
            }
            for p in targets.iter().filter(|_| burns) {
                if random.next_int_bound(3).unwrap() == 0
                    && res.facts.is_air(world.block(p[0], p[1], p[2]))
                    && res.facts.get(world.block(p[0], p[1] - 1, p[2])).solid_render
                {
                    write(*p, 1);
                    world.set(p[0], p[1], p[2], fire).unwrap();
                }
            }
            let s = random.state();
            write([s as i32, (s >> 32) as i32, targets.len() as i32], 2);
        }
    }
    out.save(dir, "expl_blocks.bin", 24);
}

/// Horizon's `ColliderRays` of explosion.rs without its options.
struct Rays<'a> {
    scene: SceneCollisions<'a, 'static>,
    context: CollisionContext<'static>,
}
impl RayWorld for Rays<'_> {
    type Error = io::Error;
    type Block = BlockStateId;
    type Fluid = ();
    fn block_state(&mut self, p: BlockPos) -> io::Result<BlockStateId> {
        Ok(self.scene.world.block(p.x, p.y, p.z))
    }
    fn fluid_state(&mut self, _: BlockPos) -> io::Result<()> {
        Ok(())
    }
    fn block_shape(&mut self, state: BlockStateId, p: BlockPos, _: RayBlockMode) -> io::Result<VoxelShape> {
        let binding = self.scene.binding;
        binding
            .collision_shape_with_context(&mut self.scene, state, p, &self.context)
            .map_err(|e| io::Error::other(format!("{e:?}")))
    }
    fn interaction_shape(&mut self, _: BlockStateId, _: BlockPos) -> io::Result<VoxelShape> {
        Ok(VoxelShape::empty())
    }
    fn fluid_is_source(&mut self, (): ()) -> io::Result<bool> {
        Ok(false)
    }
    fn fluid_is_empty(&mut self, (): ()) -> io::Result<bool> {
        Ok(true)
    }
    fn fluid_is_water(&mut self, (): ()) -> io::Result<bool> {
        Ok(false)
    }
    fn fluid_shape(&mut self, (): (), _: BlockPos) -> io::Result<VoxelShape> {
        Ok(VoxelShape::empty())
    }
}

/// `ServerExplosion.getSeenPercent` (explosion.rs `seen_percent_rays`, its plain path).
fn seen(res: &Resources, world: &World, center: [f64; 3], min: [f64; 3], max: [f64; 3]) -> f32 {
    let step = [0, 1, 2].map(|k| 1.0 / ((max[k] - min[k]) * 2.0 + 1.0));
    let offset = [0, 2].map(|k: usize| (1.0 - (1.0 / step[k]).floor() * step[k]) / 2.0);
    let mut rays = Rays {
        scene: SceneCollisions { world, binding: &res.collision, subject: None },
        context: CollisionContext::for_entity(
            CollisionEntity {
                identity: EntityIdentity(0),
                kind: EntityContextKind::None,
                y: min[1],
                descending: false,
                main_hand: Some(CollisionItem::EMPTY),
            },
            false,
        ),
    };
    let to = Vec3::new(center[0], center[1], center[2]);
    let (mut hits, mut count) = (0, 0);
    let mut xx = 0.0;
    while xx <= 1.0 {
        let mut yy = 0.0;
        while yy <= 1.0 {
            let mut zz = 0.0;
            while zz <= 1.0 {
                let from = Vec3::new(
                    min[0] + (max[0] - min[0]) * xx + offset[0],
                    min[1] + (max[1] - min[1]) * yy,
                    min[2] + (max[2] - min[2]) * zz + offset[1],
                );
                hits += i32::from(
                    clip_world(&mut rays, from, to, RayBlockMode::Collider, RayFluidMode::None, 4096)
                        .is_ok_and(|r| r.miss),
                );
                count += 1;
                zz += step[2];
            }
            yy += step[1];
        }
        xx += step[0];
    }
    hits as f32 / count as f32
}

fn exposure(res: &Resources, dir: &str) {
    let mut out = Out::default();
    let world = terrain(res);
    let mut rng = LegacyRandom::new(3);
    let (center, diameter) = ([0.5, 5.0, 0.5], 8.0);
    for _ in 0..1024 {
        let x = rng.next_double() * 16.0 - 8.0;
        let y = 4.0 + rng.next_double() * 4.0;
        let z = rng.next_double() * 16.0 - 8.0;
        let (w, h) = (f64::from(0.6f32) / 2.0, f64::from(1.8f32));
        let far = |p: [f64; 3]| {
            let d = [p[0] - center[0], p[1] - center[1], p[2] - center[2]];
            (d, (d[0] * d[0] + d[1] * d[1] + d[2] * d[2]).sqrt())
        };
        // blast_hit and explosion_hurt_player: distance to the feet, direction to the eyes.
        let dist = far([x, y, z]).1 / diameter;
        let (mut share, mut damage, mut push) = (0.0, 0.0, [0.0; 3]);
        if dist <= 1.0 {
            share = seen(res, &world, center, [x - w, y, z - w], [x + w, y + h, z + w]);
            let pow = (1.0 - dist) * f64::from(share);
            damage = ((pow * pow + pow) / 2.0 * 7.0 * diameter + 1.0) as f32;
            let (d, length) = far([x, y + f64::from(1.62f32), z]);
            if length >= 1.0e-4 {
                push = d.map(|v| v / length * pow);
            }
        }
        out.v3([x, y, z]);
        out.f32(share);
        out.f32(damage);
        out.v3(push);
        out.u64(0);
        out.u64(0);
    }
    out.save(dir, "expl_seen.bin", 72);
}

pub fn dump(res: &Resources, dir: &str) {
    let _ = trig::sine_table();
    blasts(res, dir);
    exposure(res, dir);
    arrows(res, dir);
    math(dir);
    shoot(dir);
    thrown(res, dir);
}
