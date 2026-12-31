//! play_interp.bin: a zombie, a player, a boat and an arrow as a client shows them between the server's
//! updates (docs/oracle/play.md). `SteppedInterpolation`, `Mob::body_rotation_tick`,
//! `Mob::update_walk_animation` and the packets are Horizon's. What is private to its game binary is
//! repeated here line by line from game/network/remote/{mod,apply_packet,entities,tick_entities}.rs.
use crate::{out::Out, world::Resources};
use horizon_client::{lan::tracking, mobs::Mob};
use horizon_core::geometry::Vec3;
use horizon_protocol::{
    buf::{pack_degrees, unpack_degrees},
    packets::play::{self, Clientbound as C},
};
use horizon_world::stepped_interpolation::{Pace, Path, PosRot, Start, SteppedInterpolation};
use std::sync::Arc;

const ID: i32 = 77;
const START: [f64; 3] = [10.5, 64.0, -3.25];
const KINDS: [&str; 4] = ["minecraft:zombie", "minecraft:player", "minecraft:oak_boat", "minecraft:arrow"];

fn wrap_degrees(a: f32) -> f32 {
    let a = a % 360.0;
    if a >= 180.0 { a - 360.0 } else if a < -180.0 { a + 360.0 } else { a }
}
fn rot_lerp(alpha: f32, from: f32, to: f32) -> f32 {
    let mut d = (to - from) % 360.0;
    if d >= 180.0 { d -= 360.0 } else if d < -180.0 { d += 360.0 }
    from + alpha * d
}
#[derive(Clone, Copy, PartialEq)]
enum Packet { Move, PositionSync, Teleport }
struct Lerp { target: [f64; 3], rotation: Option<(f32, f32)>, steps: u32 }

/// `m` holds the shown state of all four; only the first two are living entities.
struct Shown { kind: usize, m: Mob, handler: SteppedInterpolation, codec_base: [f64; 3], tracked: [f64; 3], head: (f32, u32), lerp: Option<Lerp> }
impl Shown {
    fn new(r: &Resources, kind: usize) -> Self {
        let (yaw, pitch, head) = (157.5, 11.25, 146.25);
        let mut m = Mob::new(ID as u32, Arc::new(r.types.types["minecraft:zombie"].clone()), Vec3::new(START[0], START[1], START[2]), yaw);
        (m.head_pitch, m.head_yaw, m.body_yaw) = (pitch, head, head);
        let handler = SteppedInterpolation::paced(tracking::settings(KINDS[kind]).1 as i32, Pace::Weighted);
        let handler = if kind == 1 { handler.over(3) } else { handler };
        Self { kind, m, handler, codec_base: START, tracked: START, head: (0.0, 0), lerp: None }
    }
    fn receive(&mut self, packet: &C) {
        match packet {
            C::MoveEntityPos(play::MoveEntityPos(m)) | C::MoveEntityPosRot(play::MoveEntityPosRot(m)) | C::MoveEntityRot(play::MoveEntityRot(m)) => {
                let base = self.codec_base;
                let path = m.delta.as_ref().map(|d| match d {
                    play::VecDelta::Linear(_) => Path::Linear(d.end(base)),
                    play::VecDelta::Stepped(steps, now) => {
                        let mut at = base;
                        Path::Stepped(steps.iter().map(|(delta, ticks)| { at = play::VecDelta::apply(at, *delta); (at, *ticks) }).collect(), *now)
                    }
                });
                if let Some(path) = &path { self.codec_base = path.end() }
                self.go(path, m.rotation.map(|(y, x)| (unpack_degrees(y), unpack_degrees(x))), Packet::Move);
            }
            C::EntityPositionSync(p) => {
                let path = match &p.path { play::PositionPath::Linear(at) => Path::Linear(*at), play::PositionPath::Stepped(s, now) => Path::Stepped(s.clone(), *now) };
                self.codec_base = path.end();
                self.head = (p.head_yaw, 3);
                self.go(Some(path), Some((p.yaw, p.pitch)), Packet::PositionSync);
            }
            C::TeleportEntity(p) => {
                let at = [play::relative::X, play::relative::Y, play::relative::Z];
                let to = [0, 1, 2].map(|i| if p.relatives & at[i] != 0 { self.tracked[i] + p.position[i] } else { p.position[i] });
                self.go(Some(Path::Linear(to)), Some((p.yaw, p.pitch)), Packet::Teleport);
            }
            C::RotateHead(p) => self.head = (unpack_degrees(p.head_yaw), 3),
            _ => panic!("not a movement"),
        }
    }
    /// `move_entity_body`.
    fn go(&mut self, path: Option<Path>, rotation: Option<(f32, f32)>, packet: Packet) {
        let to = path.as_ref().map(Path::end).unwrap_or(self.tracked);
        self.tracked = to;
        let m = &mut self.m;
        match self.kind {
            0 | 1 => {
                let entity = PosRot { position: [m.position.x, m.position.y, m.position.z], yaw: m.yaw, pitch: m.head_pitch };
                let from = match packet { Packet::Move => to, Packet::PositionSync => entity.position, Packet::Teleport => self.handler.heading(entity).position };
                let d = [0, 1, 2].map(|i| to[i] - from[i]);
                let put = if d[0] * d[0] + d[1] * d[1] + d[2] * d[2] > 4096.0 {
                    self.handler.cancel();
                    let (yaw, pitch) = rotation.unwrap_or((entity.yaw, entity.pitch));
                    Some(PosRot { position: to, yaw, pitch })
                } else {
                    match self.handler.interpolate_to(entity, path, rotation) { Start::Snap(at) => Some(at), _ => None }
                };
                if let Some(at) = put {
                    place(m, at);
                    m.previous = m.position;
                    m.previous_yaw = m.yaw;
                    m.previous_head_pitch = m.head_pitch;
                }
            }
            2 => {
                let rotation = rotation.or_else(|| self.lerp.as_ref().and_then(|l| l.rotation));
                self.lerp = Some(Lerp { target: to, rotation, steps: 3 });
            }
            // An arrow is put there at once. Its own flight is left out: it has no velocity here.
            _ => {
                if path.is_some() { m.position = Vec3::new(to[0], to[1], to[2]) }
                if let Some((yaw, pitch)) = rotation { (m.yaw, m.head_pitch) = (yaw, pitch) }
            }
        }
    }
    fn tick(&mut self) {
        let m = &mut self.m;
        m.previous = m.position;
        m.previous_yaw = m.yaw;
        if self.kind < 2 {
            if let Some(at) = self.handler.interpolate(1.0) { place(m, at) }
            let (yaw, steps) = &mut self.head;
            if *steps > 0 {
                m.head_yaw += wrap_degrees(*yaw - m.head_yaw) / *steps as f32;
                *steps -= 1;
            }
            if self.kind == 1 { player_body(m) } else { m.body_rotation_tick() }
            m.update_walk_animation();
        } else if let Some(l) = &mut self.lerp {
            if let Some((yaw, _)) = l.rotation { m.yaw = rot_lerp(1.0 / l.steps as f32, m.yaw, yaw) }
            let n = f64::from(l.steps);
            m.position = Vec3::new(m.position.x + (l.target[0] - m.position.x) / n, m.position.y + (l.target[1] - m.position.y) / n, m.position.z + (l.target[2] - m.position.z) / n);
            l.steps -= 1;
            if l.steps == 0 { self.lerp = None }
        }
    }
}
/// `place_interpolated`.
fn place(m: &mut Mob, at: PosRot) {
    m.position = Vec3::new(at.position[0], at.position[1], at.position[2]);
    m.yaw += wrap_degrees(at.yaw - m.yaw);
    m.head_pitch = (at.pitch % 360.0).clamp(-90.0, 90.0);
}
/// `remote_player_head_turn`.
fn player_body(m: &mut Mob) {
    let (dx, dz) = (m.position.x - m.previous.x, m.position.z - m.previous.z);
    let mut target = m.body_yaw;
    if (dx * dx + dz * dz) as f32 > 0.002_500_000_2 {
        let walk = (dz.atan2(dx) as f32).to_degrees() - 90.0;
        let facing = (wrap_degrees(m.yaw) - walk).abs();
        target = if 95.0 < facing && facing < 265.0 { walk - 180.0 } else { walk };
    }
    m.body_yaw += wrap_degrees(target - m.body_yaw) * 0.3;
    let head = wrap_degrees(m.yaw - m.body_yaw);
    if head.abs() > 50.0 { m.body_yaw += head - head.signum() * 50.0 }
}

fn step(d: [f64; 3]) -> [i16; 3] { d.map(|v| (v * 4096.0).round() as i16) }
/// The packet of a tick. Run 0 stays near; run 1 has the jumps of more than 64 blocks, a move that starts
/// at once and turns alone.
fn update(run: usize, tick: u32) -> Option<C> {
    let deg = pack_degrees;
    let moved = |delta, rotation: Option<(f32, f32)>| {
        let m = play::MoveEntity { id: ID, delta: Some(delta), rotation: rotation.map(|(y, x)| (deg(y), deg(x))), on_ground: true };
        Some(if rotation.is_some() { C::MoveEntityPosRot(play::MoveEntityPosRot(m)) } else { C::MoveEntityPos(play::MoveEntityPos(m)) })
    };
    let turned = |y: f32, x: f32| Some(C::MoveEntityRot(play::MoveEntityRot(play::MoveEntity { id: ID, delta: None, rotation: Some((deg(y), deg(x))), on_ground: true })));
    let head = |y: f32| Some(C::RotateHead(play::RotateHead { id: ID, head_yaw: deg(y) }));
    let linear = |x, y, z| play::VecDelta::Linear(step([x, y, z]));
    let sync = |at, yaw, head_yaw| Some(C::EntityPositionSync(play::EntityPositionSync { id: ID, path: play::PositionPath::Linear(at), yaw, pitch: -20.0, head_yaw, on_ground: true }));
    let teleport = |position, yaw, relatives| Some(C::TeleportEntity(play::TeleportEntity { id: ID, position, delta: [0.0; 3], yaw, pitch: 35.0, relatives, on_ground: false }));
    match (run, tick) {
        (0, 0) => moved(linear(0.21, 0.0, 0.13), None),
        (0, 1) => moved(linear(0.23, 0.0, -0.11), Some((172.0, 5.0))),
        (0, 3) => moved(linear(0.05, 0.42, 0.3), Some((-171.0, -12.0))),
        (0, 4) => moved(play::VecDelta::Stepped(vec![(step([0.2, 0.33, 0.0]), 1), (step([0.2, -0.1, 0.2]), 2), (step([-0.1, -0.65, 0.4]), 3)], false), None),
        (0, 9) => head(-165.0),
        (0, 10) => moved(linear(-0.4, 0.0, -0.3), Some((100.0, 0.0))),
        (0, 11) => moved(play::VecDelta::Stepped(vec![(step([-0.3, 0.0, 0.1]), 2), (step([-0.3, 0.0, 0.2]), 1)], false), Some((-95.0, 40.0))),
        (0, 20) => sync([13.0, 64.5, -2.0], 185.0, 200.0),
        (0, 30) => teleport([9.0, 66.0, -7.0], -30.0, 0),
        (1, 0) => turned(-160.0, 30.0),
        (1, 1) => head(170.0),
        (1, 3) => moved(linear(1.5, 0.0, 0.0), None),
        (1, 4) => moved(linear(1.5, 0.0, 0.5), None),
        (1, 9) => moved(play::VecDelta::Stepped(vec![(step([0.0, 0.5, 0.7]), 2), (step([0.0, 0.5, 0.7]), 2)], false), None),
        // Drops what is left of the move before.
        (1, 10) => moved(play::VecDelta::Stepped(vec![(step([0.6, 0.0, 0.0]), 1), (step([0.0, 0.0, 0.6]), 4)], true), Some((60.0, -45.0))),
        (1, 11) => sync([200.0, 70.0, -90.0], 75.0, -100.0),
        (1, 20) => teleport([1.5, 0.25, -2.0], 170.0, play::relative::X | play::relative::Y | play::relative::Z),
        (1, 30) => teleport([0.5, 80.0, 0.5], -179.0, 0),
        _ => None,
    }
}

/// 128 bytes: the layout of the request.
pub fn dump(r: &Resources, dir: &str) {
    let mut out = Out::default();
    for run in 0..2 {
        for kind in 0..KINDS.len() {
            let mut e = Shown::new(r, kind);
            for tick in 0..40 {
                let (mut id, mut body) = (-1, Vec::new());
                if let Some(p) = update(run, tick) {
                    (id, body) = (p.id(), p.encode());
                    // What the client works with is the packet as it was read.
                    let start = if id < 128 { 1 } else { 2 };
                    e.receive(&C::decode(id, &body[start..]).unwrap());
                }
                e.tick();
                let m = &e.m;
                let living = kind < 2;
                out.u32(kind as u32);
                out.u32(tick);
                out.u32(body.len() as u32);
                out.i32(id);
                out.v3([m.position.x, m.position.y, m.position.z]);
                out.f32(m.yaw);
                out.f32(m.head_pitch);
                for v in [m.head_yaw, m.body_yaw, m.limb_position, m.limb_speed] { out.f32(if living { v } else { 0.0 }) }
                out.fixed(&body, 64);
            }
        }
    }
    out.save(dir, "play_interp.bin", 128);
}
