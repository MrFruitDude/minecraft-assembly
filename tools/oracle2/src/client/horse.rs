//! veh_horse.bin (docs/oracle/vehicle.md): a ridden horse. `Game::tick_mount_riding` and the jump bar are private
//! to the game; harness.py cuts them out of its source unchanged, and `game` below holds the few things of `Game`
//! they read. The horse's own tick is the library's `Mob::tick`.
use crate::{
    out::Out,
    world::{Resources, player},
};
use horizon_client::{
    mobs::{
        Mob, PlayerView, Seen, equine,
        finalize::{self, Attr},
        seen_grid::SeenGrid,
    },
    sprint::Keys,
    world::World,
};
use horizon_core::{geometry::Vec3, random::RandomSource};
use std::sync::Arc;

mod game {
    use horizon_client::{
        items::ItemStack,
        mobs::{Mob, Species, equine},
        sprint::Keys,
    };
    use horizon_core::geometry::Vec3;

    pub enum Action {
        Sprint,
    }
    pub struct NoKeys;
    impl NoKeys {
        fn held(&self, _: Action) -> bool {
            false
        }
    }
    #[derive(Default)]
    pub struct MountState {
        pub jump_ticks: i32,
        pub jump_scale: f32,
        pub was_jumping: bool,
    }
    /// The player rides the only mob, with empty hands.
    pub struct Game {
        pub mobs: Vec<Mob>,
        pub mount: MountState,
        pub yaw: f32,
        pub pitch: f32,
        pub offhand: Option<ItemStack>,
        pub keys: NoKeys,
        pub lan_acting: Option<()>,
    }
    impl Game {
        fn mount_index(&self) -> Option<usize> {
            Some(0)
        }
        fn dismount_mount(&mut self) {
            unreachable!("the rider stays on");
        }
        /// There is no water in the terrain.
        fn rider_eyes_in_water(&self) -> bool {
            false
        }
        fn held(&self) -> Option<&ItemStack> {
            None
        }
        pub fn ride(&mut self, keys: Keys) {
            assert!(self.tick_mount_riding(keys));
        }
        /// `position_rider` for a horse.
        pub fn seat(&self) -> Vec3 {
            let m = &self.mobs[0];
            let at = seat_of(m, horizon_client::mobs::riders::type_attachment(m));
            let rear = turned(equine::rear_offset(m), m.yaw);
            Vec3::new(at.x + rear.x, at.y + rear.y, at.z + rear.z)
        }
    }
    include!(concat!(env!("ORACLE2_IN"), "/horse_cut.rs"));
}
use game::{Game, NoKeys};

fn terrain(res: &Resources) -> World {
    let mut world = res.empty(-4..=4);
    for (name, [x0, x1, y0, y1, z0, z1]) in [
        ("stone", [-40, 40, 0, 0, -40, 40]),
        ("stone_slab[type=bottom]", [-4, 4, 1, 1, 6, 6]),
        ("stone", [-4, 4, 1, 1, 7, 9]),
        ("ice", [10, 14, 0, 0, -40, 40]),
        ("soul_sand", [-14, -10, 0, 0, -40, 40]),
    ] {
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

/// All scenarios. The mobs see the player on the horse's back (`near`) or 5000 blocks away; both must give the same.
fn run(res: &Resources, near: bool) -> Out {
    const TURNS: [u32; 10] = [4, 5, 20, 4, 2, 8, 9, 22, 0, 4];
    let turns = |t: u32| TURNS[(t / 13 % 10) as usize];
    let scenarios: [([f64; 3], f32, f32, bool); 4] = [
        ([0.5, 1.0, 0.5], 0.0, 0.0, false),
        ([0.31, 1.0, -20.2], 37.5, 3.7, true),
        ([12.3, 1.0, -20.2], 12.0, 0.0, true),
        ([-12.3, 1.0, -20.2], -9.0, 0.0, true),
    ];
    let mut out = Out::default();
    for (n, (at, yaw, turn, turning)) in scenarios.into_iter().enumerate() {
        let mut world = terrain(res);
        world.game_time = 1000;
        let kind = Arc::new(res.types.types["minecraft:horse"].clone());
        let mut m = Mob::new(100_000, kind, Vec3::new(at[0], at[1], at[2]), yaw);
        m.persistent = true;
        m.extra.tame = true;
        m.extra.set_saddled(true);
        m.health = 20.0;
        finalize::set_base(&mut m, Attr::MovementSpeed, 0.225);
        equine::set_jump_strength(&mut m, 0.7);
        assert_eq!(m.movement_speed(), 0.225);
        assert_eq!(m.attrs.jump_strength, 0.7);
        m.random.set_seed(n as i64 + 1);
        let mut game = Game {
            mobs: vec![m],
            mount: Default::default(),
            yaw,
            pitch: 0.0,
            offhand: None,
            keys: NoKeys,
            lan_acting: None,
        };
        let mut level = horizon_client::health::TestLevel::new(0);
        for t in 0..200 {
            let k = if turning { turns(t) } else { 4 };
            game.yaw = yaw + turn * t as f32;
            game.ride(Keys {
                left: k & 1 != 0,
                right: k & 2 != 0,
                forward: k & 4 != 0,
                backward: k & 8 != 0,
                jump: k & 16 != 0,
                ..Keys::default()
            });
            world.game_time += 1;
            let mut target: PlayerView = player(if near { game.seat() } else { Vec3::new(5000.0, 1.0, 0.0) });
            target.riding = near;
            target.passenger = near;
            target.riding_vehicle = near.then_some(100_000);
            let m = &mut game.mobs[0];
            let mut events = Vec::new();
            let snapshot: Vec<Seen> = vec![m.seen(Some(target.uuid), &res.items)];
            let grid = SeenGrid::new(snapshot.iter().map(|e| e.bounds));
            let mut w = res.view(&world, Some(&target), &snapshot, world.game_time);
            w.player_identity = None;
            w.others_grid = Some(&grid);
            let mut pushes = horizon_client::mobs::PendingPushes::default();
            horizon_client::mobs::apply_mob_pushes(m, &mut pushes);
            assert!(m.tick(&w, &mut level.level(), &mut events), "the horse stays");
            horizon_client::mobs::take_mob_pushes(&mut events, 0, &mut pushes);
            horizon_client::mobs::apply_mob_pushes(m, &mut pushes);
            horizon_client::mobs::ai::update_data_before_sync(m);
            assert!(m.rider.is_some() && !m.extra.flag, "it neither bucks nor grazes");
            let seat = game.seat();
            let m = &game.mobs[0];
            out.u32(n as u32);
            out.u32(t);
            out.v3([m.position.x, m.position.y, m.position.z]);
            out.v3([m.velocity.x, m.velocity.y, m.velocity.z]);
            out.v3([seat.x, seat.y, seat.z]);
            out.f32(m.anim.v[equine::STAND]);
            out.f32(game.mount.jump_scale);
            out.u32(k);
            out.u32(m.on_ground.into());
            out.u32(m.extra.counter as u32);
        }
    }
    out
}

pub fn dump(res: &Resources, dir: &str) {
    let (near, far) = (run(res, true), run(res, false));
    let differs = near.0.chunks(100).zip(far.0.chunks(100)).position(|(a, b)| a != b);
    assert_eq!(differs, None, "the player on its back moves the horse, from this record on");
    near.save(dir, "veh_horse.bin", 100);
}
