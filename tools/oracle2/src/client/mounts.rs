//! veh_mounts.bin and veh_dismount.txt (docs/oracle/mount.md): the other animals a player rides, and where a rider
//! gets off. `Game::tick_mount_riding`, `position_rider` and the dismount search are private to the game; harness.py
//! cuts them out of its source unchanged, and `game` below holds the few things of `Game` they read. The animal's own
//! tick is the library's `Mob::tick`.
use crate::{
    out::Out,
    world::{Resources, player},
};
use horizon_client::{
    items::ItemStack,
    mobs::{
        Mob, PlayerView, Seen, Species, equine,
        finalize::{self, Attr},
        riders,
        seen_grid::SeenGrid,
    },
    pose::Pose,
    sprint::Keys,
    world::World,
};
use horizon_core::{geometry::Vec3, random::RandomSource};
use std::{fmt::Write, sync::Arc};

#[allow(dead_code)]
mod game {
    use horizon_client::{
        blocks::{BlockFacts, Fluid},
        collisions::{SceneCollisions, no_collision_empty},
        items::ItemStack,
        mobs::{Mob, Species, equine},
        motion::PlayerMotion,
        pose::{Dimensions, Pose},
        sprint::Keys,
        world::World,
        worldborder::WorldBorder,
    };
    use horizon_core::{
        geometry::{Aabb, Axis, Vec3, VoxelShape, trig},
        position::BlockPos,
    };
    use horizon_world::{
        block_collision::BlockCollisionRegistry, collision_context::CollisionContext, registry::BlockStateId,
    };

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
    #[derive(Default)]
    pub struct Settings {
        pub main_hand_left: bool,
    }
    pub struct Remote {
        passenger_index: usize,
    }
    pub struct Res<'a>(pub &'a BlockFacts);
    impl Res<'_> {
        fn facts(&self) -> &BlockFacts {
            self.0
        }
    }
    /// One animal and the player on it.
    pub struct Game<'a> {
        pub world: World,
        pub res: Res<'a>,
        pub collision: &'a BlockCollisionRegistry<'static>,
        pub border: WorldBorder,
        pub mobs: Vec<Mob>,
        pub mount: MountState,
        pub player: Option<PlayerMotion>,
        pub riding: Option<u32>,
        pub posed_rider: Option<u32>,
        pub previous_position: Vec3,
        pub yaw: f32,
        pub pitch: f32,
        pub main: Option<ItemStack>,
        pub offhand: Option<ItemStack>,
        pub keys: NoKeys,
        pub lan_acting: Option<()>,
        pub remote: Option<Remote>,
        pub settings: Settings,
    }
    impl Game<'_> {
        fn mount_index(&self) -> Option<usize> {
            let id = self.riding?;
            self.mobs.iter().position(|m| m.id == id)
        }
        fn eye_position(&self) -> Option<[f64; 3]> {
            let p = self.player.as_ref()?;
            Some([p.position.x, p.position.y + f64::from(p.dimensions.eye_height), p.position.z])
        }
        fn held(&self) -> Option<&ItemStack> {
            self.main.as_ref()
        }
        fn seated_passengers(&self, _: u32) -> Vec<u32> {
            vec![0]
        }
        fn native_may_leave(&self, _: u32) -> bool {
            true
        }
        fn dismount_in_portal(&mut self, _: Vec3) -> bool {
            false
        }
        fn dismount_happy_ghast(&mut self, _: u32) {
            unreachable!("nobody leaves the ghast")
        }
        pub fn ride(&mut self, keys: Keys) {
            assert!(self.tick_mount_riding(keys));
        }
        /// The player gets off; the pose is None where the search found nothing.
        pub fn leave(&mut self) -> (Vec3, Option<Pose>) {
            let found =
                self.mount_player_dismount(&Mount::of(&self.mobs[0]), self.yaw, self.player.as_ref().unwrap());
            self.dismount_mount();
            assert_eq!(self.player.as_ref().unwrap().position, found.0);
            found
        }
    }
    include!(concat!(env!("ORACLE2_IN"), "/mount_cut.rs"));
}
use game::{Game, NoKeys, Res};

const ID: u32 = 100_000;

fn fill(world: &mut World, res: &Resources, boxes: &[(&str, [i32; 6])]) {
    for (name, [x0, x1, y0, y1, z0, z1]) in boxes {
        let state = res.state(name);
        for x in *x0..=*x1 {
            for y in *y0..=*y1 {
                for z in *z0..=*z1 {
                    world.set(x, y, z, state).unwrap();
                }
            }
        }
    }
}

fn terrain(res: &Resources, wet: bool) -> World {
    let mut world = res.empty(-4..=4);
    let floor = [
        ("stone", [-31, 31, 0, 0, -31, 31]),
        ("stone_slab[type=bottom]", [-4, 4, 1, 1, 6, 6]),
        ("stone", [-4, 4, 1, 1, 7, 9]),
        ("stone", [12, 28, -1, -1, -28, 28]),
        ("lava[level=0]", [12, 28, 0, 0, -28, 28]),
    ];
    if wet {
        // The slabs and the step stand in the water: they are set after it.
        fill(&mut world, res, &[("water[level=0]", [-31, 31, 1, 12, -31, 31])]);
    }
    fill(&mut world, res, &floor);
    world
}

fn game<'a>(res: &'a Resources, world: World, m: Mob) -> Game<'a> {
    let (yaw, at) = (m.yaw, m.position);
    let mut game = Game {
        world,
        res: Res(&res.facts),
        collision: &res.collision,
        border: Default::default(),
        riding: Some(m.id),
        mobs: vec![m],
        mount: Default::default(),
        player: Some(horizon_client::motion::PlayerMotion::new(&res.motion, at).unwrap()),
        posed_rider: None,
        previous_position: at,
        yaw,
        pitch: 0.0,
        main: None,
        offhand: None,
        keys: NoKeys,
        lan_acting: None,
        remote: None,
        settings: Default::default(),
    };
    game.position_rider();
    game
}

fn animal(res: &Resources, kind: &str, at: [f64; 3], yaw: f32) -> Mob {
    let kind = Arc::new(res.types.types[&format!("minecraft:{kind}")].clone());
    let mut m = Mob::new(ID, kind, Vec3::new(at[0], at[1], at[2]), yaw);
    m.persistent = true;
    match m.species() {
        Species::Pig | Species::Strider => m.extra.set_saddled(true),
        Species::HappyGhast => m.extra.set_body(Some("minecraft:white_harness".into())),
        Species::Llama => m.extra.tame = true,
        _ => {
            m.extra.tame = true;
            m.extra.set_saddled(true);
        }
    }
    m
}

const ANIMALS: [(&str, [f64; 3], Option<f64>, Option<f64>); 10] = [
    ("pig", [0.5, 1.0, -20.3], Some(0.25), None),
    ("strider", [20.5, 1.0, -20.3], Some(0.175), None),
    ("strider", [0.5, 1.0, -20.3], Some(0.175), None),
    ("donkey", [0.31, 1.0, -20.2], Some(0.175), Some(0.5)),
    ("camel", [0.31, 1.0, -20.2], Some(0.09), Some(0.42)),
    ("skeleton_horse", [0.31, 1.0, -20.2], Some(0.2), Some(0.7)),
    ("llama", [0.31, 1.0, -20.2], None, None),
    ("nautilus", [0.31, 5.0, -20.2], Some(1.0), None),
    ("happy_ghast", [0.31, 6.0, -20.2], None, None),
    ("horse", [0.31, 1.0, -20.2], Some(0.225), Some(0.7)),
];

/// One ride. The mobs see the player on the animal's back (`near`) or 5000 blocks away.
fn ride(res: &Resources, world: &mut Option<World>, n: usize, seed: i64, near: bool) -> Vec<u8> {
    const TURNS: [u32; 10] = [4, 5, 20, 4, 2, 8, 9, 22, 0, 4];
    let (kind, at, speed, jump) = ANIMALS[n];
    let mut m = animal(res, kind, at, 37.5);
    if let Some(speed) = speed {
        finalize::set_base(&mut m, Attr::MovementSpeed, speed);
        assert_eq!(m.movement_speed(), speed);
    }
    if let Some(jump) = jump {
        equine::set_jump_strength(&mut m, jump);
        assert_eq!(m.attrs.jump_strength, jump);
    }
    if kind == "happy_ghast" {
        finalize::set_base(&mut m, Attr::FlyingSpeed, 0.05);
    }
    m.health = 20.0;
    m.random.set_seed(seed);
    let mut ground = world.take().unwrap();
    ground.game_time = 1000;
    let mut game = game(res, ground, m);
    game.main = match n {
        0 => Some(ItemStack::new("minecraft:carrot_on_a_stick", 1)),
        1 | 2 => Some(ItemStack::new("minecraft:warped_fungus_on_a_stick", 1)),
        _ => None,
    };
    let mut level = horizon_client::health::TestLevel::new(0);
    let mut out = Out::default();
    for t in 0..200u32 {
        let k = if n < 3 { 0 } else { TURNS[(t / 13 % 10) as usize] };
        let sprint = n == 4 && t % 50 < 25;
        if n < 2 && t == 20 {
            let m = &mut game.mobs[0];
            assert!(equine::boost(m));
            m.extra.counter2 = 273;
        }
        game.yaw = 37.5 + 1.9 * t as f32;
        game.pitch = (20.0 * (f64::from(t) / 15.0).sin()) as f32;
        game.ride(Keys {
            left: k & 1 != 0,
            right: k & 2 != 0,
            forward: k & 4 != 0,
            backward: k & 8 != 0,
            jump: k & 16 != 0,
            sprint,
            ..Keys::default()
        });
        let thrown = game.riding.is_none();
        game.world.game_time += 1;
        let seat = game.player.as_ref().unwrap().position;
        let mut target: PlayerView = player(if near { seat } else { Vec3::new(5000.0, 1.0, 0.0) });
        target.riding = near && !thrown;
        target.passenger = near && !thrown;
        target.riding_vehicle = (near && !thrown).then_some(ID);
        let m = &mut game.mobs[0];
        let mut events = Vec::new();
        let snapshot: Vec<Seen> = vec![m.seen(Some(target.uuid), &res.items)];
        let grid = SeenGrid::new(snapshot.iter().map(|e| e.bounds));
        let mut w = res.view(&game.world, Some(&target), &snapshot, game.world.game_time);
        w.player_identity = None;
        w.others_grid = Some(&grid);
        let mut pushes = horizon_client::mobs::PendingPushes::default();
        horizon_client::mobs::apply_mob_pushes(m, &mut pushes);
        let stays = m.tick(&w, &mut level.level(), &mut events);
        horizon_client::mobs::take_mob_pushes(&mut events, 0, &mut pushes);
        horizon_client::mobs::apply_mob_pushes(m, &mut pushes);
        horizon_client::mobs::ai::update_data_before_sync(m);
        drop(w);
        if !stays {
            println!("mounts: scenario {n} is gone at tick {t}");
            break;
        }
        game.position_rider();
        let seat = game.player.as_ref().unwrap().position;
        let m = &game.mobs[0];
        let horse = equine::is_equine(m.species());
        let boosted = matches!(m.species(), Species::Pig | Species::Strider) && m.extra.counter2 > 0;
        let dashes = matches!(m.species(), Species::Camel | Species::Nautilus);
        out.u32(n as u32);
        out.u32(t);
        out.v3([m.position.x, m.position.y, m.position.z]);
        out.v3([m.velocity.x, m.velocity.y, m.velocity.z]);
        out.v3([seat.x, seat.y, seat.z]);
        out.f32(m.yaw);
        out.f32(if horse { m.anim.v[equine::STAND] } else { 0.0 });
        out.f32(game.mount.jump_scale);
        out.u32(k | u32::from(sprint) << 6);
        out.u32(m.on_ground.into());
        out.u32(if horse { m.extra.counter as u32 } else { 0 });
        out.u32(if boosted { m.extra.counter as u32 } else { 0 });
        out.u32(if dashes { m.extra.anim_ticks as u32 } else { 0 });
        out.u32(thrown.into());
        out.u32(0);
        if thrown {
            break;
        }
    }
    *world = Some(game.world);
    out.0
}

const SIZE: usize = 120;

/// Records two rides have in common from the start.
fn common(a: &[u8], b: &[u8]) -> usize {
    a.chunks(SIZE).zip(b.chunks(SIZE)).take_while(|(a, b)| a == b).count()
}

fn rides(res: &Resources, dir: &str) {
    let (mut dry, mut wet) = (Some(terrain(res, false)), Some(terrain(res, true)));
    let mut out = Out::default();
    for (n, (kind, ..)) in ANIMALS.iter().enumerate() {
        let world = if matches!(n, 5 | 7 | 9) { &mut wet } else { &mut dry };
        // No drawn number may show: the ride kept is the one that most other seeds share, up to where they part.
        let all: Vec<_> = (1..=16).map(|seed| ride(res, world, n, seed, true)).collect();
        let shared = |i: usize| {
            let mut same: Vec<_> = (0..all.len()).filter(|&j| j != i).map(|j| common(&all[i], &all[j])).collect();
            same.sort_unstable_by(|a, b| b.cmp(a));
            // At least three other seeds give the same.
            same[2]
        };
        let best = (0..all.len()).rev().max_by_key(|&i| shared(i)).unwrap();
        let far = ride(res, world, n, best as i64 + 1, false);
        let (seeds, view) = (shared(best), common(&all[best], &far));
        let kept = seeds.min(view);
        let same = all.iter().filter(|o| common(o, &all[best]) >= kept).count();
        println!(
            "mounts: {n} {kind}: seed {}, {} ticks, kept {kept} (equal for {same} of 16 seeds; seeds part at {seeds}, a far player at {view})",
            best + 1,
            all[best].len() / SIZE
        );
        out.0.extend_from_slice(&all[best][..kept * SIZE]);
    }
    out.save(dir, "veh_mounts.bin", SIZE);
}

/// `case animal x y z pose`; the first eight lines are the request's, on a horse.
fn dismounts(res: &Resources, dir: &str) {
    let walls = [
        ("stone", [-2, 2, 1, 3, -2, -2]),
        ("stone", [-2, 2, 1, 3, 2, 2]),
        ("stone", [-2, -2, 1, 3, -2, 2]),
        ("stone", [2, 2, 1, 3, -2, 2]),
    ];
    let roof: Vec<_> = walls.into_iter().chain([("stone_slab[type=top]", [-1, 1, 2, 2, -1, 1])]).collect();
    let cases: [&[(&str, [i32; 6])]; 10] = [
        &[],
        &[("stone", [-2, 0, 1, 2, -2, 2])],
        &[("stone_slab[type=bottom]", [-2, 2, 1, 1, -2, 2]), ("air", [0, 0, 1, 1, 0, 0])],
        &[("oak_fence", [-2, -2, 1, 1, -2, 2])],
        &[("stone", [-2, -1, -3, -3, -2, 2]), ("air", [-2, -1, -2, 0, -2, 2])],
        &[("lava[level=0]", [-2, -2, 0, 0, -2, 2])],
        &walls,
        &roof,
        &[("oak_fence", [-1, -1, 1, 1, -2, 2])],
        &[("lava[level=0]", [-1, -1, 0, 0, -2, 2])],
    ];
    let mut text = String::new();
    let mut line = 0;
    for kind in ["horse", "pig", "strider"] {
        for boxes in &cases {
            let mut world = res.empty(-1..=1);
            fill(&mut world, res, &[("stone", [-12, 12, 0, 0, -12, 12])]);
            fill(&mut world, res, boxes);
            let mut game = game(res, world, animal(res, kind, [0.5, 1.0, 0.5], 0.0));
            let seen = [game.mobs[0].seen(None, &res.items)];
            let (at, pose) = game.leave();
            if pose == Some(Pose::Standing) {
                // The library's own search for a mob of the player's size.
                let w = res.view(&game.world, None, &seen, 1000);
                let (other, _) = riders::dismount_location(&w, &seen[0], 0.6, 1.8, 0.0, false);
                assert_eq!(at, other, "case {line}");
            }
            let pose = match pose {
                Some(Pose::Standing) => "standing",
                Some(Pose::Crouching) => "crouching",
                Some(Pose::Swimming) => "swimming",
                _ => "none",
            };
            writeln!(text, "{line} {kind} {:.17} {:.17} {:.17} {pose}", at.x, at.y, at.z).unwrap();
            line += 1;
        }
    }
    std::fs::write(format!("{dir}/veh_dismount.txt"), text).unwrap();
}

pub fn dump(res: &Resources, dir: &str) {
    dismounts(res, dir);
    rides(res, dir);
}
