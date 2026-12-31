//! veh_boat.bin (docs/oracle/vehicle.md): `Game::tick_boat` on fixed terrain. The function and its
//! helpers are private to the game; harness.py cuts them out of its source unchanged, and `game` below
//! holds the few things of `Game` they read: no other entities, no leads, no mods, the default border.
use crate::{out::Out, world::Resources};
use horizon_client::world::World;
use horizon_core::geometry::Vec3;

mod game {
    use horizon_client::{
        blocks::{BlockFacts, Fluid},
        collisions::{EntityCollisions, SceneCollisions},
        entity_rules::EntityRules,
        motion::MotionResources,
        world::World,
        worldborder::WorldBorder,
    };
    use horizon_core::{
        geometry::{Aabb, ShapeOp, Vec3, VoxelShape, trig},
        position::BlockPos,
        random::RandomSource,
    };
    pub use horizon_gameplay::boats::{Boat, Status};
    use horizon_world::{
        block_collision::BlockCollisionRegistry, collision_context::CollisionContext,
        movement_properties::BoundMovementProperties, native_load_context::LoopContext, registry::BlockStateId,
    };
    use std::f32::consts::PI;

    pub struct Res<'a> {
        pub facts: &'a BlockFacts,
        pub motion: &'a MotionResources,
    }
    impl Res<'_> {
        fn facts(&self) -> &BlockFacts {
            self.facts
        }
        fn motion(&self) -> &MotionResources {
            self.motion
        }
    }
    pub struct Audio;
    impl Audio {
        fn play(&mut self, _: &str, _: Option<[f64; 3]>, _: f32, _: f32) {}
        fn next_sound_seed(&mut self) {}
    }
    pub struct Game<'a> {
        pub world: World,
        pub res: Res<'a>,
        pub loop_context: &'a LoopContext,
        pub collision: &'a BlockCollisionRegistry<'static>,
        pub border: WorldBorder,
        pub ticks: u64,
        pub remote: Option<()>,
        pub audio: Audio,
    }
    impl Game<'_> {
        fn tick_boat_leash(&mut self, _: &mut Boat) {}
        fn boat_move_obstacles(&self, _: &Boat) -> Vec<Aabb> {
            Vec::new()
        }
        fn client_boat_bounds(&self, b: &Boat) -> Aabb {
            b.bounds()
        }
        fn boat_friction(&self, _: &Boat, _: BlockPos, _: BlockStateId, own: f32) -> f32 {
            own
        }
        fn world_movement(&self) -> &BoundMovementProperties {
            &self.res.motion.blocks
        }
        pub fn tick(&mut self, b: Boat, controlled: bool) -> Boat {
            self.tick_boat(b, controlled)
        }
    }
    impl Pushed for Boat {
        fn bounds(&self) -> Aabb {
            Boat::bounds(self)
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
    fn pick_view_vector(yaw: f32, pitch: f32) -> [f64; 3] {
        let v = horizon_world::view_direction::view_vector(pitch, yaw);
        [v.x, v.y, v.z]
    }
    include!(concat!(env!("ORACLE2_IN"), "/boat_cut.rs"));
}
use game::{Audio, Boat, Game, Res, Status};

fn terrain(res: &Resources) -> World {
    let mut world = res.empty(-4..=4);
    let mut boxes: Vec<(String, [i32; 6])> = vec![
        ("stone".into(), [-30, 30, 0, 0, -30, 30]),
        ("stone".into(), [-28, -6, -4, -4, -28, 28]),
        ("water[level=0]".into(), [-28, -6, -3, 0, -28, 28]),
        ("ice".into(), [4, 12, 0, 0, -28, 28]),
        ("stone".into(), [16, 16, 1, 4, -28, 28]),
        ("water[level=0]".into(), [18, 18, 1, 1, 10, 14]),
    ];
    boxes.extend((1..=6).map(|l| (format!("water[level={l}]"), [18 + l, 18 + l, 1, 1, 10, 14])));
    boxes.extend([
        ("stone".into(), [18, 25, 1, 2, 9, 9]),
        ("stone".into(), [18, 25, 1, 2, 15, 15]),
        ("water[level=1]".into(), [18, 25, 1, 5, -20, -12]),
        ("cobweb".into(), [-2, 0, 1, 1, 20, 22]),
        ("powder_snow".into(), [-2, 0, 1, 2, -22, -20]),
    ]);
    for (name, [x0, x1, y0, y1, z0, z1]) in boxes {
        let state = res.state(&name);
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

pub fn dump(res: &Resources, dir: &str) {
    const TURNS: [u32; 10] = [4, 5, 4, 6, 2, 1, 8, 10, 4, 0];
    let turns = |t: u32| TURNS[(t / 17 % 10) as usize];
    type Keys<'a> = &'a dyn Fn(u32) -> u32;
    let scenarios: [([f64; 3], f32, Keys, bool); 9] = [
        ([-17.3, 3.2, 1.7], 33.5, &turns, true),
        ([-17.5, 1.5, -20.25], 0.0, &|_| 0, false),
        ([6.4, 1.6, -20.3], -12.0, &|t| if t % 40 < 4 { 6 } else { 4 }, true),
        ([2.1, 1.0, 3.3], -88.0, &|_| 4, true),
        ([-12.2, 0.4, 9.6], -95.0, &|_| 4, true),
        ([-15.5, -2.8, 12.3], 200.0, &turns, true),
        ([19.7, 1.4, 12.4], 10.0, &|_| 0, false),
        ([-1.2, 1.3, 14.1], 3.0, &|_| 4, true),
        ([21.6, 1.7, -16.2], 40.0, &turns, true),
    ];
    let mut game = Game {
        world: terrain(res),
        res: Res { facts: &res.facts, motion: &res.motion },
        loop_context: &res.context,
        collision: &res.collision,
        border: Default::default(),
        ticks: 0,
        remote: None,
        audio: Audio,
    };
    let mut out = Out::default();
    for (n, (at, yaw, keys, controlled)) in scenarios.iter().enumerate() {
        let mut b = Boat::new(12, "oak".into(), Vec3::new(at[0], at[1], at[2]), *yaw);
        for t in 0..300 {
            game.ticks += 1;
            b = game.tick(b, *controlled);
            let k = keys(t);
            b.input = [1, 2, 4, 8].map(|bit| k & bit != 0);
            out.u32(n as u32);
            out.u32(t);
            out.v3([b.position.x, b.position.y, b.position.z]);
            out.v3([b.velocity.x, b.velocity.y, b.velocity.z]);
            out.f32(b.yaw);
            out.f32(b.delta_rotation);
            out.u32(match b.status {
                Status::InWater => 0,
                Status::UnderWater => 1,
                Status::UnderFlowingWater => 2,
                Status::OnLand => 3,
                Status::InAir => 4,
            });
            out.u32(k);
            out.u32(b.on_ground.into());
        }
    }
    out.save(dir, "veh_boat.bin", 76);
}
