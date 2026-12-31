//! ent_items.bin, ent_orbs.bin, ent_tnt.bin, ent_living.bin: the layouts and scenarios of docs/oracle/entity.md.
use crate::{out::Out, world::Resources};
use horizon_client::{
    entities::{ExperienceOrb, ItemEntity, fall_reset_hit, update_entity_fluids},
    health::TestLevel,
    items::ItemStack,
    mobs::Mob,
    motion::bubble_column_push_over,
    world::World,
};
use horizon_core::{
    geometry::{Vec3, border::BorderGeometry},
    random::{EntityRandom, LegacyRandom, RandomSource},
};
use horizon_gameplay::tnt::PrimedTnt;
use std::sync::Arc;

fn terrain(r: &Resources) -> World {
    let mut world = r.empty(-3..=3);
    let mut fill = |state: &str, x: [i32; 2], y: [i32; 2], z: [i32; 2]| {
        let state = r.state(state);
        for x in x[0]..=x[1] {
            for y in y[0]..=y[1] {
                for z in z[0]..=z[1] {
                    world.set(x, y, z, state).unwrap();
                }
            }
        }
    };
    fill("stone", [-24, 24], [0, 0], [-24, 24]);
    fill("ice", [4, 8], [0, 0], [-24, 24]);
    fill("stone_slab[type=bottom,waterlogged=false]", [-6, -5], [1, 1], [-24, 24]);
    fill("stone", [12, 12], [1, 3], [-24, 24]);
    fill("stone", [-13, -8], [-2, -2], [-5, 4]);
    fill("stone", [-13, -8], [-1, -1], [-5, 4]);
    fill("water[level=0]", [-12, -9], [-1, 0], [-4, 3]);
    world
}

fn vec(v: [f64; 3]) -> Vec3 {
    Vec3::new(v[0], v[1], v[2])
}
fn put(out: &mut Out, v: Vec3) {
    out.v3([v.x, v.y, v.z]);
}
fn border() -> BorderGeometry {
    BorderGeometry::new([0.0, 0.0], 59_999_968.0, 29_999_984).unwrap()
}

/// `game::entities::entity::Entity::push_by_fluid`.
fn item_fluid(r: &Resources, world: &World, item: &mut ItemEntity) -> (f64, f64) {
    let (bounds, at, eye) = (item.bounds(), item.position, item.fluid_eye_y());
    let (water, lava, _) =
        update_entity_fluids(bounds, at, eye, &mut item.velocity, world, &r.motion.fluids, &r.context);
    (water, lava)
}

/// One item tick: `move_alone` of Horizon's game/entities/ahead.rs (a private function of its
/// game crate), the same calls in the same order. Whether the item had no physics, and lives.
fn item_tick(r: &Resources, world: &World, border: &BorderGeometry, item: &mut ItemEntity) -> (bool, bool) {
    let no_physics = item.inside_block(world, &r.collision, &[], Some(border));
    let escape = no_physics.then(|| item.random.next_float() * 0.2 + 0.1);
    let before = item.velocity;
    let heights = item_fluid(r, world, item);
    item.water_entry(heights.0 > 0.0, item.ticks == 0, before, &mut |_| {});
    item.lava_fall(heights.1 > 0.0);
    let mut step = item.tick_move_before_block_effects(
        world, &r.facts, &r.collision, escape.is_some(), escape, heights, &[], Some(border), Some(&r.motion.blocks), &r.context,
    );
    item.check_fall(&mut step, |fall, from, moved| {
        if fall == 0.0 || moved.length_squared() < 1.0 {
            return fall;
        }
        let reset = &r.motion.fall_reset;
        let tagged = |p: horizon_core::position::BlockPos| reset.contains(&*r.facts.get(world.block(p.x, p.y, p.z)).name);
        if fall_reset_hit(&r.context, world, &r.motion.fluids, tagged, from, moved) { 0.0 } else { fall }
    });
    item.finish_move_block_effects(world, &r.facts, no_physics, Some(&r.motion.blocks), step, &r.context);
    let bounds = item.bounds();
    bubble_column_push_over(world, r.registry, &r.facts, &r.collision, bounds, &mut item.velocity, |_| {});
    let alive = item.tick_settle(world, &r.facts, no_physics, step, Some(&r.motion.blocks), &r.context);
    let before = item.velocity;
    let (water, _) = item_fluid(r, world, item);
    item.water_entry(water > 0.0, false, before, &mut |_| {});
    (no_physics, alive)
}

fn items(r: &Resources, world: &World, dir: &str) {
    let start = [
        ([0.5, 5.0, 0.5], [0.1, 0.2, 0.05]),
        ([2.3, 1.5, -3.7], [0.35, 0.1, 0.0]),
        ([-3.5, 2.5, 6.5], [-0.2, 0.0, 0.03]),
        ([-10.4, 3.0, -0.6], [0.02, 0.0, 0.05]),
        ([10.7, 2.2, 1.5], [0.4, 0.3, 0.1]),
        ([23.6, 1.6, 0.5], [0.3, 0.1, 0.0]),
    ];
    let border = border();
    let mut out = Out::default();
    for (scenario, (at, velocity)) in start.into_iter().enumerate() {
        let mut item = ItemEntity::new(1, ItemStack::new("minecraft:stone", 1), vec(at), vec(velocity), 0.0);
        item.pickup_delay = 10;
        item.random = EntityRandom::own(LegacyRandom::new(7));
        let (mut no_physics, mut alive) = (false, true);
        for tick in 1..=200u32 {
            if alive {
                (no_physics, alive) = item_tick(r, world, &border, &mut item);
                // Entity.checkBelowWorld: 64 below the level's bottom.
                alive &= item.position.y >= -128.0;
            }
            out.u32(scenario as u32);
            out.u32(tick);
            put(&mut out, item.position);
            put(&mut out, item.velocity);
            out.f64(item.fall_distance);
            out.i32(item.age);
            out.u32(
                u32::from(item.on_ground)
                    | u32::from(item.was_touching_water) << 1
                    | u32::from(no_physics) << 2
                    | u32::from(!alive) << 3,
            );
        }
    }
    out.save(dir, "ent_items.bin", 80);
}

fn orbs(r: &Resources, world: &World, dir: &str) {
    let start = [
        ([0.5, 4.0, 0.5], [0.1, 0.2, -0.05], None),
        ([-10.5, 2.0, -0.5], [0.0; 3], None),
        ([1.5, 1.0, 5.5], [0.0; 3], Some([6.5, 1.8, 7.5])),
    ];
    let border = border();
    let mut out = Out::default();
    for (scenario, (at, velocity, player)) in start.into_iter().enumerate() {
        let mut orb = ExperienceOrb::new(1, vec(at), vec(velocity), 7);
        let mut random = LegacyRandom::new(7);
        let mut alive = true;
        for tick in 1..=200u32 {
            if alive {
                alive = orb
                    .tick_among(
                        world, &r.facts, &r.collision, player, true, &mut || random.next_float(), Some(&border),
                        &r.motion.fluids, &r.context, &mut |_, _| {}, &[],
                    )
                    .0;
            }
            out.u32(scenario as u32);
            out.u32(tick);
            put(&mut out, orb.position);
            put(&mut out, orb.velocity);
            out.i32(orb.age);
            out.u32(u32::from(orb.on_ground) | u32::from(!alive) << 3);
            out.u64(0);
        }
    }
    out.save(dir, "ent_orbs.bin", 72);
}

fn tnt(r: &Resources, world: &World, dir: &str) {
    let start = [
        ([0.5, 3.0, 0.5], [0.02, f64::from(0.2f32), 0.01]),
        ([-10.5, 1.5, -0.5], [0.0; 3]),
    ];
    let border = border();
    let mut out = Out::default();
    for (scenario, (at, velocity)) in start.into_iter().enumerate() {
        let mut tnt = PrimedTnt {
            attachment_lifetime: Default::default(),
            rotation: [0.0; 2],
            join: Default::default(),
            id: 1,
            position: vec(at),
            previous: vec(at),
            velocity: vec(velocity),
            ticks: 0,
            fuse: 80,
            on_ground: false,
            support: Default::default(),
            fall_distance: 0.0,
            stuck: Vec3::ZERO,
            in_water: false,
            owner: None,
            guest: None,
            primer: None,
            no_gravity: false,
            power: 4.0,
            used_portal: false,
            block_state: None,
            size_answer: None,
        };
        for tick in 1..=80u32 {
            tnt.tick(
                world, &r.collision, &r.assets, &r.facts, &r.motion.fluids, &r.context, Some(&border), Some(&r.motion.blocks),
            )
            .unwrap();
            out.u32(scenario as u32);
            out.u32(tick);
            put(&mut out, tnt.position);
            put(&mut out, tnt.velocity);
            out.i32(tnt.fuse);
            out.u32(u32::from(tnt.on_ground) | u32::from(tnt.in_water) << 1);
            out.u64(0);
        }
    }
    out.save(dir, "ent_tnt.bin", 72);
}

/// The numbered steps of the request. `Mob::update_fluids` is private: its calls are repeated here
/// without the splash, which only makes sounds and particles.
fn living(r: &Resources, world: &World, dir: &str) {
    let start: [([f64; 3], f32, [f32; 2], f32); 6] = [
        ([0.5, 1.0, 0.5], 0.0, [0.0, 0.2], 0.2),
        ([0.5, 6.0, 0.5], -90.0, [0.0, 0.2], 0.2),
        ([-2.5, 1.0, 2.5], 90.0, [0.0, 0.2], 0.2),
        ([9.5, 1.0, -6.5], -75.0, [0.1, 0.25], 0.25),
        ([-10.5, 0.2, -0.5], 30.0, [0.0, 0.2], 0.2),
        ([0.5, 1.0, -9.5], 200.0, [0.15, 0.15], 0.3),
    ];
    let kind = Arc::new(r.types.types["minecraft:cow"].clone());
    let mut out = Out::default();
    for (scenario, (at, yaw, [xxa, zza], speed)) in start.into_iter().enumerate() {
        let mut m = Mob::new(1, kind.clone(), vec(at), yaw);
        m.random.set_seed(7);
        m.invulnerable_flag = true;
        let mut level = TestLevel::new(0);
        let mut events = Vec::new();
        for tick in 1..=200u32 {
            let w = r.view(world, None, &[], i64::from(tick));
            m.previous = m.position;
            m.previous_yaw = m.yaw;
            m.fluids = w.fluids(m.bounds(), m.eye_y());
            if m.fluids.in_water || m.fluids.in_lava {
                m.velocity = w.pushed_by_currents(m.bounds(), m.velocity);
            }
            if m.fluids.in_water {
                m.fall_distance = 0.0;
            }
            if m.ai.no_jump_delay > 0 {
                m.ai.no_jump_delay -= 1;
            }
            // drop_tiny_motion
            let tiny = |v: f64| if v.abs() < 0.003 { 0.0 } else { v };
            m.velocity = Vec3::new(tiny(m.velocity.x), tiny(m.velocity.y), tiny(m.velocity.z));
            m.ai.xxa = xxa;
            m.ai.yya = 0.0;
            m.ai.zza = zza;
            m.ai.speed = speed;
            m.yaw = yaw;
            m.ai.jumping = match scenario {
                3 | 4 => true,
                5 => (20..30).contains(&(tick % 40)),
                _ => false,
            };
            m.ai.nav.can_float = true;
            m.handle_jumping(&w);
            let input = Vec3::new(f64::from(m.ai.xxa), f64::from(m.ai.yya), f64::from(m.ai.zza));
            m.travel(&w, &mut level.level(), input, &mut events);
            m.apply_effects_from_blocks(&w, &mut events);
            m.update_walk_animation();
            events.clear();
            out.u32(scenario as u32);
            out.u32(tick);
            put(&mut out, m.position);
            put(&mut out, m.velocity);
            out.f64(m.fall_distance);
            out.f64(m.fluids.water);
            out.f64(m.fluids.lava);
            out.f32(m.limb_position);
            out.f32(m.limb_speed);
            out.f32(m.previous_limb_speed);
            out.i32(m.ai.no_jump_delay);
            for v in m.supporting.unwrap_or_default() {
                out.i32(v);
            }
            out.u32(
                u32::from(m.on_ground)
                    | u32::from(m.horizontal_collision) << 1
                    | u32::from(m.vertical_collision) << 2
                    | u32::from(m.fluids.in_water) << 3
                    | u32::from(m.fluids.in_lava) << 4
                    | u32::from(m.supporting.is_some()) << 5,
            );
            out.f32(m.width());
            out.f32(m.height());
            out.f32(m.max_up_step(&r.motion.attributes));
            out.f32(m.eye_height() as f32);
            out.f64(m.gravity());
        }
    }
    out.save(dir, "ent_living.bin", 136);
}

pub fn dump(r: &Resources, dir: &str) {
    let world = terrain(r);
    items(r, &world, dir);
    orbs(r, &world, dir);
    tnt(r, &world, dir);
    living(r, &world, dir);
}
