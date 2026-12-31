//! veh_cart.bin (docs/oracle/vehicle.md): `Game::tick_cart` on the scene and starts of
//! build/t_vehicle/cart_ref.bin. As in boat.rs the functions are cut out of the game's source unchanged
//! (tick, track, move, push between carts); `game` holds what they read. The scene has only stone, soul
//! sand, water and rails, so nothing below answers for fire, cactus, plates, mobs, players or explosions.
use crate::{out::Out, world::Resources};
use horizon_client::items::ItemStack;
use horizon_core::geometry::Vec3;

mod game {
    use horizon_client::{
        blocks::BlockFacts, collisions::SceneCollisions, entity_rules::EntityRules, items::Items,
        motion::MotionResources, world::World, worldborder::WorldBorder,
    };
    use horizon_core::{
        geometry::{Aabb, Vec3, trig},
        random::RandomSource,
    };
    pub use horizon_gameplay::minecarts::*;
    use horizon_world::{
        block_collision::BlockCollisionRegistry, entity_move::MovementRecord,
        movement_properties::BoundMovementProperties, native_load_context::LoopContext,
        registry::BlockRegistry,
    };
    use std::ops::{Deref, Index};

    /// The furnace cart's smoke, not shown here.
    pub struct ParticleOptions;
    enum ParticleType {
        LargeSmoke,
        Smoke,
    }
    impl ParticleOptions {
        fn simple(_: ParticleType) -> Self {
            Self
        }
    }
    pub struct Particles;
    impl Particles {
        fn add(&mut self, _: &ParticleOptions, _: [f64; 3], _: [f64; 3]) {}
    }
    pub struct Res<'a> {
        pub facts: &'a BlockFacts,
        pub motion: &'a MotionResources,
        pub items: &'a Items,
        pub registry: &'a BlockRegistry,
    }
    impl Res<'_> {
        fn motion(&self) -> &MotionResources {
            self.motion
        }
    }
    pub struct Carts(pub Vec<Minecart>);
    impl Deref for Carts {
        type Target = [Minecart];
        fn deref(&self) -> &[Minecart] {
            &self.0
        }
    }
    impl Index<usize> for Carts {
        type Output = Minecart;
        fn index(&self, i: usize) -> &Minecart {
            &self.0[i]
        }
    }
    impl Carts {
        fn update<R>(&mut self, i: usize, f: impl FnOnce(&mut Minecart) -> R) -> R {
            f(&mut self.0[i])
        }
    }
    pub struct Game<'a> {
        pub world: World,
        pub res: Res<'a>,
        pub loop_context: &'a LoopContext,
        pub collision: &'a BlockCollisionRegistry<'static>,
        pub border: WorldBorder,
        pub ticks: u64,
        pub particles: Particles,
        pub carts: Carts,
        pub ridden: Vec<u32>,
    }
    #[allow(clippy::unused_self)]
    impl Game<'_> {
        /// Cart `i`'s turn, as `section_steps::tick` and `tick_riding` order it.
        pub fn turn(&mut self, i: usize, intent: [f64; 2], index: &mut CartIndex) {
            let mut cart = self.carts[i].clone();
            assert!(self.tick_cart(&mut cart, intent, i, index));
            index.moved(i, cart.bounds());
            self.store_cart_back(i, cart);
        }
        fn store_cart_back(&mut self, i: usize, cart: Minecart) -> bool {
            self.carts.0[i] = cart;
            true
        }
        fn name(&self, [x, y, z]: [i32; 3]) -> std::sync::Arc<str> {
            self.res.facts.get(self.world.block(x, y, z)).name.clone()
        }
        /// `Game::rail` without the tag and class tables: the scene's rails are named so.
        fn rail(&self, _: Option<u32>, x: i32, y: i32, z: i32) -> Option<Rail> {
            let name = self.name([x, y, z]);
            if !name.ends_with("rail") {
                return None;
            }
            let s = self.res.registry.state(self.world.block(x, y, z))?;
            Some(Rail {
                name,
                shape: Shape::parse(s.properties.get("shape").map_or("", String::as_str)),
                powered: s.properties.get("powered").is_some_and(|v| v == "true"),
            })
        }
        fn conductor(&self, x: i32, y: i32, z: i32) -> bool {
            matches!(&*self.name([x, y, z]), "minecraft:stone" | "minecraft:soul_sand")
        }
        /// The carts' part of `Game::cart_entity_collisions`; there is nothing else to run into.
        fn cart_entity_collisions(&self, c: &Minecart) -> Vec<Aabb> {
            let near = c.bounds().inflate(Vec3::new(2.0, 2.0, 2.0));
            match c.near_carts.as_ref().and_then(|n| n.meeting(near)) {
                Some(boxes) => boxes,
                None => {
                    let others = self.carts.iter().filter(|o| o.id != c.id);
                    others.map(Minecart::bounds).filter(|b| b.intersects(near)).collect()
                }
            }
        }
        fn cart_is_vehicle(&self, id: u32) -> bool {
            self.ridden.contains(&id)
        }
        fn items(&self) -> &Items {
            self.res.items
        }
        fn world_movement(&self) -> &BoundMovementProperties {
            &self.res.motion.blocks
        }
        fn cart_push_allowed(&self, _: &[Minecart], _: usize, near: &[u32]) -> Vec<bool> {
            vec![true; near.len()]
        }
        fn pickup_from_cart(&mut self, _: usize, _: &mut CartIndex) {}
        fn minecart_improvements(&self) -> bool {
            false
        }
        fn max_speed_new(&self, _: &Minecart) -> f64 {
            unreachable!()
        }
        fn adjust_cart_to_rails(_: &mut Minecart, _: [i32; 3], _: Shape) {
            unreachable!()
        }
        fn move_along_track_new(&mut self, _: &mut Minecart, _: [f64; 2]) {
            unreachable!()
        }
        fn new_cart_push_and_pickup(&mut self, _: &mut Minecart, _: bool, _: bool) -> bool {
            unreachable!()
        }
        fn note_cart_pass(&self, _: &Minecart, _: [i32; 3]) {}
        fn activate_cart(&mut self, _: &mut Minecart, _: bool) {
            unreachable!()
        }
        fn cart_block_effects(&self, _: &mut Minecart, _: Option<(Vec3, Option<Vec3>)>) {}
        fn cart_inside_blocks(&mut self, _: &mut Minecart, _: usize, _: Vec3, _: Vec3) {}
        /// Only the fall distance, which no motion reads.
        fn cart_fall(&mut self, _: &mut Minecart, _: MovementRecord, _: &[f64]) {}
        fn cart_loaded_on_fire(&self, _: u32) -> bool {
            false
        }
        fn in_rain(&self, _: Vec3, _: f64) -> bool {
            false
        }
        fn clear_cart_fire(&mut self, _: u32) {}
        fn entity_powder_snow_particles(&mut self, _: Vec3, _: Vec3, _: Aabb, _: Vec3, _: bool) {}
        fn explode_cart(&mut self, _: &mut Minecart, _: f64, _: Option<CartIgnition>) -> bool {
            unreachable!()
        }
        fn server_tick_spawner_of<T>(&mut self, _: (i32, i32, i32), _: &mut T, _: Option<u32>) {
            unreachable!()
        }
    }
    impl Pushed for Minecart {
        fn bounds(&self) -> Aabb {
            Minecart::bounds(self)
        }
        fn position(&self) -> Vec3 {
            self.position
        }
        fn fluid_eye_y(&self) -> f64 {
            self.position.y + self.eye_height()
        }
        fn velocity_mut(&mut self) -> &mut Vec3 {
            &mut self.velocity
        }
    }
    include!(concat!(env!("ORACLE2_IN"), "/cart_cut.rs"));
}
use game::{CartIndex, CartKind, Carts, Game, Minecart, Particles, Res};

const SHAPES: [&str; 10] = [
    "north_south", "east_west", "ascending_east", "ascending_west", "ascending_north", "ascending_south",
    "south_east", "south_west", "north_west", "north_east",
];

/// Reads the reference file from the front.
struct Input<'a>(&'a [u8]);
impl Input<'_> {
    fn take<const N: usize>(&mut self) -> [u8; N] {
        let (head, rest) = self.0.split_at(N);
        self.0 = rest;
        head.try_into().unwrap()
    }
    fn u32(&mut self) -> u32 {
        u32::from_le_bytes(self.take())
    }
    fn i32(&mut self) -> i32 {
        i32::from_le_bytes(self.take())
    }
    fn f32(&mut self) -> f32 {
        f32::from_le_bytes(self.take())
    }
    fn f64(&mut self) -> f64 {
        f64::from_le_bytes(self.take())
    }
    fn v3(&mut self) -> Vec3 {
        Vec3::new(self.f64(), self.f64(), self.f64())
    }
}

pub fn dump(res: &Resources, dir: &str) {
    let Ok(file) = std::fs::read(concat!(env!("ORACLE2_IN"), "/../t_vehicle/cart_ref.bin")) else {
        println!("veh_cart.bin: build/t_vehicle/cart_ref.bin is missing, run test/vehicle_ref.py");
        return;
    };
    let mut input = Input(&file);
    let mut out = Out::default();
    let mut world = res.empty(-4..=4);
    let blocks = input.u32();
    out.u32(blocks);
    let mut states = std::collections::HashMap::new();
    for _ in 0..blocks {
        let at = [input.i32(), input.i32(), input.i32()];
        let code = input.i32();
        at.iter().for_each(|v| out.i32(*v));
        out.i32(code);
        let state = *states.entry(code).or_insert_with(|| {
            let shape = |base: i32| SHAPES[(code - base) as usize];
            res.state(&match code {
                1 => "stone".into(),
                16 => "soul_sand".into(),
                3 => "water[level=0]".into(),
                5..=11 => format!("water[level={}]", code - 4),
                40..=49 => format!("rail[shape={}]", shape(40)),
                50..=59 => format!("powered_rail[powered=true,shape={}]", shape(50)),
                60..=69 => format!("powered_rail[powered=false,shape={}]", shape(60)),
                _ => panic!("unknown block code {code}"),
            })
        });
        world.set(at[0], at[1], at[2], state).unwrap();
    }
    let mut game = Game {
        world,
        res: Res { facts: &res.facts, motion: &res.motion, items: &res.items, registry: res.registry },
        loop_context: &res.context,
        collision: &res.collision,
        border: Default::default(),
        ticks: 0,
        particles: Particles,
        carts: Carts(Vec::new()),
        ridden: Vec::new(),
    };
    let runs = input.u32();
    out.u32(runs);
    for _ in 0..runs {
        let (carts, ticks) = (input.u32(), input.u32());
        out.u32(carts);
        out.u32(ticks);
        game.carts.0.clear();
        game.ridden.clear();
        let mut leans = Vec::new();
        for id in 1..=carts {
            let start = input.0;
            let position = input.v3();
            let velocity = input.v3();
            let lean = [input.f64(), input.f64()];
            let push = input.v3();
            let yaw = input.f32();
            let kind = [CartKind::Rideable, CartKind::Chest, CartKind::Furnace][input.u32() as usize];
            let (ridden, in_water, load) = (input.u32() != 0, input.u32() != 0, input.u32());
            out.0.extend(&start[..108]);
            let mut c = Minecart::new(id, kind, position);
            (c.velocity, c.push, c.in_water) = (velocity, push, in_water);
            (c.yaw, c.previous_yaw) = (yaw, yaw);
            if kind == CartKind::Furnace {
                c.fuel = 3600;
            }
            for (slot, left) in (0..load).step_by(64).enumerate() {
                c.items[slot] = Some(ItemStack::new("minecraft:stone", (load - left).min(64)));
            }
            game.carts.0.push(c);
            leans.push((lean, in_water));
            if ridden {
                game.ridden.push(id);
            }
        }
        for _ in 0..ticks {
            game.ticks += 1;
            // `tick_carts_now` shares one index among the carts; a ridden cart ticks with its own.
            let mut index = CartIndex { pass: game.ridden.is_empty(), ..Default::default() };
            for (i, (lean, in_water)) in leans.iter().enumerate() {
                // The scene has no water: the start's flag holds for the whole run, where Horizon asks the world.
                game.carts.0[i].in_water = *in_water;
                game.turn(i, *lean, &mut index);
                let c = &game.carts[i];
                out.v3([c.position.x, c.position.y, c.position.z]);
                out.v3([c.velocity.x, c.velocity.y, c.velocity.z]);
                out.f32(c.yaw);
                out.u32(u32::from(c.on_ground) | u32::from(c.flipped) << 1);
            }
        }
        // The author's own ticks, to be compared with these.
        input.0 = &input.0[(56 * carts * ticks) as usize..];
    }
    assert!(input.0.is_empty() && out.0.len() == file.len());
    out.save(dir, "veh_cart.bin", 1);
}
