//! play_packets.bin (one packet per record, fields and wire bytes), play_codec.bin (scalar codecs)
//! and play_frames.bin (framing and compression).
use crate::out::Out;
use horizon_core::{
    nbt::Tag,
    random::{RandomSource, XoroshiroRandom},
};
use horizon_protocol::{
    buf::{Codec, LpVec3, Writer, pack_block_pos, pack_degrees, unpack_degrees},
    crypto, frame,
    item::{Component, Hashed, Stack},
    packets::{Empty, configuration as conf, handshake, login, play, status},
};

pub const RECORD: usize = 1024;
const INTS: usize = 24;
const FLOATS: usize = 12;
const TEXT: usize = 160;
const BODY: usize = RECORD - 40 - INTS * 8 - FLOATS * 8 - TEXT;

/// A packet's fields in declared order, split by type.
#[derive(Default)]
pub(crate) struct Row {
    pub ints: Vec<i64>,
    pub floats: Vec<f64>,
    pub text: Vec<u8>,
}
trait Field {
    fn put(&self, r: &mut Row);
}
macro_rules! ints { ($($t:ty),*) => { $(impl Field for $t { fn put(&self, r: &mut Row) { r.ints.push(*self as i64) } })* } }
ints!(i8, u8, i16, u16, i32, i64, bool);
impl Field for f32 {
    fn put(&self, r: &mut Row) { r.floats.push(f64::from(*self)) }
}
impl Field for f64 {
    fn put(&self, r: &mut Row) { r.floats.push(*self) }
}
/// A UUID: the high half, then the low half.
impl Field for u128 {
    fn put(&self, r: &mut Row) { r.ints.extend([(*self >> 64) as i64, *self as i64]) }
}
/// Strings follow each other, each ended by a 0 byte.
impl Field for String {
    fn put(&self, r: &mut Row) {
        r.text.extend(self.as_bytes());
        r.text.push(0);
    }
}
/// Text components in these packets are plain NBT strings.
impl Field for Tag {
    fn put(&self, r: &mut Row) {
        match self {
            Tag::String(s) => s.to_string_lossy().put(r),
            _ => panic!("only string tags are listed"),
        }
    }
}
impl<T: Field> Field for Option<T> {
    fn put(&self, r: &mut Row) {
        self.is_some().put(r);
        if let Some(v) = self { v.put(r) }
    }
}
impl<T: Field> Field for Vec<T> {
    fn put(&self, r: &mut Row) {
        r.ints.push(self.len() as i64);
        self.iter().for_each(|v| v.put(r));
    }
}
impl<T: Field, const N: usize> Field for [T; N] {
    fn put(&self, r: &mut Row) { self.iter().for_each(|v| v.put(r)) }
}
impl<A: Field, B: Field> Field for (A, B) {
    fn put(&self, r: &mut Row) { self.0.put(r); self.1.put(r) }
}
/// Item, count, then the damage component's value or -1.
impl Field for Stack {
    fn put(&self, r: &mut Row) {
        let damage = self.added.iter().find_map(|(_, c)| match c { Component::Int(d) => Some(*d), _ => None });
        r.ints.extend([i64::from(self.item), i64::from(self.count), i64::from(damage.unwrap_or(-1))]);
    }
}
/// Item, count, then the number of added components and each (type, hash).
impl Field for Hashed {
    fn put(&self, r: &mut Row) { self.item.put(r); self.count.put(r); self.added.put(r) }
}
impl Field for Empty {
    fn put(&self, _: &mut Row) {}
}

struct Dump { out: Out, count: usize }
impl Dump {
    fn push(&mut self, name: &str, state: u32, dir: u32, id: i32, body: Vec<u8>, row: Row) {
        let o = &mut self.out;
        o.fixed(name.as_bytes(), 32);
        o.u8(state as u8);
        o.u8(dir as u8);
        o.i16(id as i16);
        o.u16(body.len() as u16);
        o.u8(row.ints.len() as u8);
        o.u8(row.floats.len() as u8);
        assert!(row.ints.len() <= INTS && row.floats.len() <= FLOATS, "{name}: too many fields");
        for i in 0..INTS { o.i64(row.ints.get(i).copied().unwrap_or(0)) }
        for i in 0..FLOATS { o.f64(row.floats.get(i).copied().unwrap_or(0.0)) }
        o.fixed(&row.text, TEXT);
        o.fixed(&body, BODY);
        self.count += 1;
    }
}

macro_rules! rec {
    ($d:ident, $state:expr, $dir:expr, $m:path, $e:ident :: $v:ident, $t:path { $($f:ident : $x:expr),* $(,)? }) => {{
        use $m as module;
        let p = { use $t as T; T { $($f: $x),* } };
        let mut row = Row::default();
        $(p.$f.put(&mut row);)*
        let p = module::$e::$v(p);
        let body = p.encode();
        // What is published decodes to the same packet.
        let id = p.id();
        let mut head = Writer::new();
        head.varint(id);
        assert_eq!(&body[..head.data.len()], &head.data[..]);
        assert!(module::$e::decode(id, &body[head.data.len()..]).is_ok(), stringify!($v));
        $d.push(stringify!($v), $state, $dir, id, body, row);
    }};
}
macro_rules! empty {
    ($d:ident, $state:expr, $dir:expr, $m:path, $e:ident :: $v:ident) => {{
        use $m as module;
        let p = module::$e::$v(Empty);
        $d.push(stringify!($v), $state, $dir, p.id(), p.encode(), Row::default());
    }};
}

pub(crate) struct Gen(pub XoroshiroRandom);
impl Gen {
    pub fn below(&mut self, n: i32) -> i32 { self.0.next_int_bound(n).unwrap() }
    /// An int whose VarInt length is spread over one to five bytes.
    pub fn i(&mut self) -> i32 {
        let bits = self.below(32);
        let v = (self.0.next_long() as u32 >> bits) as i32;
        if self.below(4) == 0 { v.wrapping_neg() } else { v }
    }
    /// An entity id or count: positive, one to three bytes.
    pub fn n(&mut self) -> i32 { let b = 1 + self.below(20); self.below(1 << b) }
    pub fn l(&mut self) -> i64 { let bits = self.below(64); self.0.next_long() >> bits }
    pub fn b(&mut self) -> bool { self.below(2) == 1 }
    pub fn byte(&mut self) -> i8 { self.below(256) as u8 as i8 }
    pub fn f(&mut self) -> f32 { (self.0.next_float() - 0.5) * 40.0 }
    pub fn d(&mut self) -> f64 { (self.0.next_double() - 0.5) * 4000.0 }
    pub fn yaw(&mut self) -> f32 { (self.0.next_float() - 0.5) * 720.0 }
    pub fn v(&mut self) -> [f64; 3] { [self.d(), self.d(), self.d()] }
    /// A velocity as the wire keeps it, so that decoding gives these bits.
    pub fn lp(&mut self) -> [f64; 3] {
        let s = [0.0, 0.1, 1.0, 9.0][self.below(4) as usize];
        LpVec3::quantize([0; 3].map(|_| (self.0.next_double() - 0.5) * s))
    }
    pub fn pos(&mut self) -> [i32; 3] {
        [self.below(60_000_000) - 30_000_000, self.below(4096) - 2048, self.below(60_000_000) - 30_000_000]
    }
    pub fn u(&mut self) -> u128 { (self.0.next_long() as u64 as u128) << 64 | self.0.next_long() as u64 as u128 }
    pub fn s(&mut self) -> String {
        ["Steve", "a", "Hello, world!", "héllo wörld", "日本語", "", "x y z", "0123456789abcdef"][self.below(8) as usize].into()
    }
    pub fn id(&mut self) -> String {
        ["minecraft:overworld", "minecraft:the_nether", "test:thing", "a:b/c_d-e.f"][self.below(4) as usize].into()
    }
    pub fn t(&mut self) -> Tag { let s = self.s(); Tag::String(s.as_str().into()) }
    pub fn bytes(&mut self, n: i32) -> Vec<u8> { (0..n).map(|_| self.below(256) as u8).collect() }
    /// Often empty; else an item with a count, sometimes with a damage component.
    pub fn stack(&mut self) -> Option<Stack> {
        if self.below(4) == 0 { return None }
        let mut s = Stack { item: 1 + self.below(1200), count: 1 + self.below(64), added: vec![], removed: vec![], wire: Default::default() };
        if self.b() {
            s.count = 1;
            s.added.push((horizon_protocol::item::component::DAMAGE, Component::Int(1 + self.below(1500))));
        }
        Some(s)
    }
    pub fn hashed(&mut self) -> Option<Hashed> {
        if self.below(4) == 0 { return None }
        let added = (0..self.below(3)).map(|i| (i * 3, self.0.next_long() as i32)).collect();
        Some(Hashed { item: 1 + self.below(1200), count: 1 + self.below(64), added, removed: vec![] })
    }
    pub fn many<T>(&mut self, max: i32, f: impl Fn(&mut Self) -> T) -> Vec<T> { (0..self.below(max + 1)).map(|_| f(self)).collect() }
    pub fn spawn(&mut self) -> play::SpawnInfo {
        let last_death = self.b().then(|| self.global());
        play::SpawnInfo {
            dimension_type: self.below(4), dimension: self.id(), game_type: self.below(4),
            previous_game_type: self.b().then(|| self.below(4)), flat: self.b(), last_death,
            portal_cooldown: self.n(), sea_level: 63,
        }
    }
    pub fn global(&mut self) -> play::GlobalPos { play::GlobalPos { dimension: self.id(), pos: self.pos() } }
    pub fn last_seen(&mut self) -> play::LastSeenUpdate {
        play::LastSeenUpdate { offset: self.below(20), acknowledged: [self.byte() as u8, self.byte() as u8, self.below(16) as u8], checksum: self.byte() }
    }
}
macro_rules! nested { ($t:path { $($f:ident),* }) => { impl Field for $t { fn put(&self, r: &mut Row) { $(self.$f.put(r);)* } } } }
nested!(play::GlobalPos { dimension, pos });
nested!(play::SpawnInfo { dimension_type, dimension, game_type, previous_game_type, flat, last_death, portal_cooldown, sea_level });
nested!(play::ClockState { clock, total_ticks, partial_tick, rate });
nested!(play::LastSeenUpdate { offset, acknowledged, checksum });
nested!(play::AttributeModifier { id, amount, operation });
nested!(play::AttributeSnapshot { attribute, base, modifiers });
nested!(login::GameProfile { uuid, name, properties });
nested!(login::Property { name, value, signature });
nested!(conf::KnownPack { namespace, id, version });
/// 0, then the end; or 1, the steps (position, ticks) and `start_immediately`.
impl Field for play::PositionPath {
    fn put(&self, r: &mut Row) {
        match self {
            Self::Linear(p) => { r.ints.push(0); p.put(r) }
            Self::Stepped(steps, now) => { r.ints.push(1); steps.put(r); now.put(r) }
        }
    }
}

const HS: u32 = 0;
const ST: u32 = 1;
const LG: u32 = 2;
const CF: u32 = 3;
const PL: u32 = 4;
const TO_CLIENT: u32 = 0;
const TO_SERVER: u32 = 1;

macro_rules! c { ($d:ident, $v:ident) => { empty!($d, PL, TO_CLIENT, play, Clientbound::$v) };
    ($d:ident, $v:ident $t:ident { $($r:tt)* }) => { rec!($d, PL, TO_CLIENT, play, Clientbound::$v, play::$t { $($r)* }) } }
macro_rules! s { ($d:ident, $v:ident) => { empty!($d, PL, TO_SERVER, play, Serverbound::$v) };
    ($d:ident, $v:ident $t:ident { $($r:tt)* }) => { rec!($d, PL, TO_SERVER, play, Serverbound::$v, play::$t { $($r)* }) } }

pub fn dump(dir: &str) {
    let mut d = Dump { out: Out::default(), count: 0 };
    let g = &mut Gen(XoroshiroRandom::new(777));
    for _ in 0..4 {
        rec!(d, HS, TO_SERVER, handshake, Serverbound::Intention, handshake::Intention { protocol: 779, host: g.s(), port: g.i() as u16, intent: 1 + g.below(3) });
        empty!(d, ST, TO_SERVER, status, Serverbound::StatusRequest);
        rec!(d, ST, TO_SERVER, status, Serverbound::PingRequest, status::Ping { time: g.l() });
        rec!(d, ST, TO_CLIENT, status, Clientbound::PongResponse, status::Ping { time: g.l() });
        rec!(d, ST, TO_CLIENT, status, Clientbound::StatusResponse, status::StatusResponse { json: g.s() });

        rec!(d, LG, TO_CLIENT, login, Clientbound::Disconnect, login::Disconnect { reason_json: g.s() });
        rec!(d, LG, TO_CLIENT, login, Clientbound::Key, login::Key { salt: g.l(), server_id: "".into(), public_key: g.bytes(8), should_authenticate: g.b() });
        rec!(d, LG, TO_CLIENT, login, Clientbound::SetupCompression, login::SetupCompression { threshold: g.i() });
        rec!(d, LG, TO_CLIENT, login, Clientbound::ApplyOptions, login::ApplyOptions { options: g.below(4) as u8 });
        rec!(d, LG, TO_CLIENT, login, Clientbound::LoginFinished, login::LoginFinished {
            profile: login::GameProfile { uuid: g.u(), name: "Steve".into(), properties: g.many(1, |g| login::Property { name: "textures".into(), value: g.s(), signature: g.b().then(|| g.s()) }) },
            session: g.u(), options: g.below(4) as u8 });
        rec!(d, LG, TO_CLIENT, login, Clientbound::CookieRequest, login::CookieRequest { key: g.id() });
        rec!(d, LG, TO_CLIENT, login, Clientbound::CustomQuery, login::CustomQuery { transaction: g.n(), channel: g.id(), data: g.bytes(5) });
        rec!(d, LG, TO_SERVER, login, Serverbound::Hello, login::ServerHello { name: "Steve".into(), uuid: g.u() });
        rec!(d, LG, TO_SERVER, login, Serverbound::CustomQueryAnswer, login::CustomQueryAnswer { transaction: g.n(), payload: g.b().then(|| g.bytes(4)) });
        rec!(d, LG, TO_SERVER, login, Serverbound::CookieResponse, login::CookieResponse { key: g.id(), payload: g.b().then(|| g.bytes(4)) });
        empty!(d, LG, TO_SERVER, login, Serverbound::LoginAcknowledged);
        empty!(d, LG, TO_SERVER, login, Serverbound::OptionsApplied);

        rec!(d, CF, TO_CLIENT, conf, Clientbound::Disconnect, conf::Disconnect { reason: g.t() });
        rec!(d, CF, TO_CLIENT, conf, Clientbound::KeepAlive, conf::KeepAlive { id: g.l() });
        rec!(d, CF, TO_CLIENT, conf, Clientbound::Ping, conf::Ping { id: g.i() });
        rec!(d, CF, TO_CLIENT, conf, Clientbound::UpdateEnabledFeatures, conf::UpdateEnabledFeatures { features: g.many(3, Gen::id) });
        rec!(d, CF, TO_CLIENT, conf, Clientbound::SelectKnownPacks, conf::SelectKnownPacks { packs: g.many(3, |g| conf::KnownPack { namespace: "minecraft".into(), id: g.s(), version: "26.4.1".into() }) });
        empty!(d, CF, TO_CLIENT, conf, Clientbound::FinishConfiguration);
        empty!(d, CF, TO_CLIENT, conf, Clientbound::ResetChat);
        let info = |g: &mut Gen| conf::ClientInformation {
            language: "en_us".into(), view_distance: g.byte(), chat_visibility: g.below(3), chat_colors: g.b(),
            model_customisation: g.byte() as u8, main_hand: g.below(2), text_filtering: g.b(), allows_listing: g.b(), particle_status: g.below(3) };
        let i = info(g);
        rec!(d, CF, TO_SERVER, conf, Serverbound::ClientInformation, conf::ClientInformation {
            language: i.language.clone(), view_distance: i.view_distance, chat_visibility: i.chat_visibility, chat_colors: i.chat_colors, model_customisation: i.model_customisation,
            main_hand: i.main_hand, text_filtering: i.text_filtering, allows_listing: i.allows_listing, particle_status: i.particle_status });
        rec!(d, CF, TO_SERVER, conf, Serverbound::KeepAlive, conf::KeepAlive { id: g.l() });
        rec!(d, CF, TO_SERVER, conf, Serverbound::Pong, conf::Ping { id: g.i() });
        rec!(d, CF, TO_SERVER, conf, Serverbound::SelectKnownPacks, conf::SelectKnownPacks { packs: g.many(3, |g| conf::KnownPack { namespace: "minecraft".into(), id: g.s(), version: "26.4.1".into() }) });
        empty!(d, CF, TO_SERVER, conf, Serverbound::FinishConfiguration);
        empty!(d, CF, TO_SERVER, conf, Serverbound::AcceptCodeOfConduct);

        // Play, to the client.
        c!(d, BundleDelimiter);
        c!(d, ChunkBatchStart);
        c!(d, PlayerCombatEnter);
        c!(d, StartConfiguration);
        c!(d, AddEntity AddEntity { id: g.n(), uuid: g.u(), kind: g.below(150), position: g.v(), velocity: g.lp(), pitch: g.byte(), yaw: g.byte(), head_yaw: g.byte(), data: g.n() });
        c!(d, AddEntityMotion AddEntityMotion { id: g.n(), impulse: g.lp() });
        c!(d, Animate Animate { id: g.n(), action: g.below(6) as u8 });
        c!(d, BlockChangedAck BlockChangedAck { sequence: g.n() });
        c!(d, BlockDestruction BlockDestruction { id: g.n(), pos: g.pos(), progress: g.below(11) as u8 });
        c!(d, BlockUpdate BlockUpdate { pos: g.pos(), state: g.below(30000) });
        c!(d, BlockEvent BlockEvent { pos: g.pos(), b0: g.byte() as u8, b1: g.byte() as u8, block: g.below(1100) });
        c!(d, ChangeDifficulty ChangeDifficulty { difficulty: g.below(4), locked: g.b() });
        c!(d, ChunkBatchFinished ChunkBatchFinished { size: g.n() });
        c!(d, ClearTitles Bool1 { value: g.b() });
        c!(d, ContainerClose ContainerClose { container: g.below(100) });
        c!(d, ContainerSetContent ContainerSetContent { container: g.below(100), state: g.n(), items: g.many(4, Gen::stack), carried: g.stack() });
        c!(d, ContainerSetData ContainerSetData { container: g.below(100), id: g.below(10) as i16, value: g.i() as i16 });
        c!(d, ContainerSetSlot ContainerSetSlot { container: g.below(100), state: g.n(), slot: g.below(90) as i16, item: g.stack() });
        c!(d, Cooldown Cooldown { group: g.id(), duration: g.n() });
        c!(d, DamageEvent DamageEvent { id: g.n(), source_type: g.below(50), cause: g.b().then(|| g.n()), direct: g.b().then(|| g.n()), position: g.b().then(|| g.v()) });
        rec!(d, PL, TO_CLIENT, play, Clientbound::Disconnect, conf::Disconnect { reason: g.t() });
        c!(d, EntityEvent EntityEvent { id: g.i(), event: g.byte() });
        c!(d, EntityPositionSync EntityPositionSync { id: g.n(), path: if g.b() { play::PositionPath::Linear(g.v()) } else { play::PositionPath::Stepped(g.many(2, |g| (g.v(), g.n())), g.b()) }, yaw: g.yaw(), pitch: g.yaw(), head_yaw: g.yaw(), on_ground: g.b() });
        c!(d, ForgetLevelChunk ForgetLevelChunk { pos: [g.i(), g.i()] });
        c!(d, GameEvent GameEvent { event: g.below(14) as u8, param: g.f() });
        c!(d, HurtAnimation HurtAnimation { id: g.n(), yaw: g.yaw() });
        c!(d, InitializeBorder InitializeBorder { center_x: g.d(), center_z: g.d(), old_size: g.d(), new_size: g.d(), lerp_time: g.l(), absolute_max_size: g.n(), warning_blocks: g.n(), warning_time: g.n() });
        rec!(d, PL, TO_CLIENT, play, Clientbound::KeepAlive, conf::KeepAlive { id: g.l() });
        c!(d, LevelEvent LevelEvent { kind: g.i(), pos: g.pos(), data: g.i(), global: g.b() });
        c!(d, Login Login { player_id: g.i(), hardcore: g.b(), levels: vec!["minecraft:overworld".into()], max_players: g.n(), chunk_radius: g.below(33), simulation_distance: g.below(33),
            reduced_debug_info: g.b(), show_death_screen: g.b(), limited_crafting: g.b(), spawn: g.spawn(), online_mode: g.b(), enforces_secure_chat: g.b() });
        c!(d, MoveVehicle MoveVehicle { position: g.v(), yaw: g.yaw(), pitch: g.yaw() });
        c!(d, OpenScreen OpenScreen { container: g.below(100), menu: g.below(25), title: g.t() });
        rec!(d, PL, TO_CLIENT, play, Clientbound::Ping, conf::Ping { id: g.i() });
        rec!(d, PL, TO_CLIENT, play, Clientbound::PongResponse, status::Ping { time: g.l() });
        c!(d, PlayerAbilities PlayerAbilities { flags: g.below(16) as i8, flying_speed: 0.05, walking_speed: 0.1 });
        c!(d, PlayerCombatEnd PlayerCombatEnd { duration: g.n() });
        c!(d, PlayerCombatKill PlayerCombatKill { id: g.n(), message: g.t() });
        c!(d, PlayerPosition PlayerPosition { teleport: g.n(), position: g.v(), delta: g.v(), yaw: g.yaw(), pitch: g.yaw(), relatives: g.below(512) });
        c!(d, PlayerRotation PlayerRotation { yaw: g.yaw(), relative_yaw: g.b(), pitch: g.yaw(), relative_pitch: g.b() });
        c!(d, RemoveEntities RemoveEntities { ids: g.many(6, Gen::n) });
        c!(d, RemoveMobEffect RemoveMobEffect { id: g.n(), effect: g.below(40) });
        c!(d, Respawn Respawn { spawn: g.spawn(), keep: g.below(4) as i8 });
        c!(d, RotateHead RotateHead { id: g.n(), head_yaw: g.byte() });
        c!(d, SectionBlocksUpdate SectionBlocksUpdate { section: [g.below(4000) - 2000, g.below(24) - 4, g.below(4000) - 2000], changes: g.many(5, |g| i64::from(g.below(30000)) << 12 | i64::from(g.below(4096))) });
        c!(d, SetActionBarText Text { text: g.t() });
        c!(d, SetTitleText Text { text: g.t() });
        c!(d, SetSubtitleText Text { text: g.t() });
        c!(d, SetTitlesAnimation TitlesAnimation { fade_in: g.i(), stay: g.i(), fade_out: g.i() });
        c!(d, SetBorderCenter SetBorderCenter { x: g.d(), z: g.d() });
        c!(d, SetBorderSize SetBorderSize { size: g.d() });
        c!(d, SetCamera SetCamera { camera_id: g.n() });
        c!(d, SetChunkCacheCenter SetChunkCacheCenter { x: g.i(), z: g.i() });
        c!(d, SetChunkCacheRadius Distance { distance: g.below(33) });
        c!(d, SetSimulationDistance Distance { distance: g.below(33) });
        c!(d, SetCursorItem SetCursorItem { item: g.stack() });
        c!(d, SetDefaultSpawnPosition SetDefaultSpawnPosition { pos: g.global(), yaw: g.yaw(), pitch: g.yaw() });
        c!(d, SetEntityMotion SetEntityMotion { id: g.n(), velocity: g.lp() });
        c!(d, SetEntityLink SetEntityLink { source: g.i(), dest: g.i() });
        c!(d, SetEquipment SetEquipment { id: g.n(), slots: (0..1 + g.below(3)).map(|i| (i as u8, g.stack())).collect() });
        c!(d, SetExperience SetExperience { progress: g.f(), level: g.n(), total: g.n() });
        c!(d, SetHealth SetHealth { health: g.f(), food: g.below(21), saturation: g.f() });
        c!(d, SetHeldSlot SetHeldSlot { slot: g.below(9) });
        c!(d, SetPassengers SetPassengers { vehicle: g.n(), passengers: g.many(4, Gen::n) });
        c!(d, SetPlayerInventory SetPlayerInventory { slot: g.below(41), item: g.stack() });
        c!(d, SetTime SetTime { game_time: g.l(), clocks: g.many(2, |g| play::ClockState { clock: g.below(3), total_ticks: g.l(), partial_tick: g.0.next_float(), rate: 1.0 }) });
        c!(d, Sound Sound { sound: (g.below(1800), None), source: g.below(10), x: g.i(), y: g.i(), z: g.i(), volume: g.f(), pitch: g.f(), seed: g.l() });
        c!(d, SoundEntity SoundEntity { sound: (g.below(1800), None), source: g.below(10), id: g.n(), volume: g.f(), pitch: g.f(), seed: g.l() });
        c!(d, SwingAnimation SwingAnimation { id: g.n(), hand: g.below(2), kind: g.below(3), duration: g.below(20) });
        c!(d, SystemChat SystemChat { content: g.t(), overlay: g.b() });
        c!(d, TabList TabList { header: g.t(), footer: g.t() });
        c!(d, TakeItemEntity TakeItemEntity { item: g.n(), player: g.n(), amount: g.below(65) });
        c!(d, TeleportEntity TeleportEntity { id: g.n(), position: g.v(), delta: g.v(), yaw: g.yaw(), pitch: g.yaw(), relatives: g.below(512), on_ground: g.b() });
        c!(d, TickingState TickingState { rate: g.f(), frozen: g.b() });
        c!(d, TickingStep TickingStep { steps: g.n() });
        c!(d, UpdateAttributes UpdateAttributes { id: g.n(), values: g.many(2, |g| play::AttributeSnapshot { attribute: g.below(35), base: g.d(), modifiers: g.many(2, |g| play::AttributeModifier { id: g.id(), amount: g.d(), operation: g.below(3) }) }) });
        c!(d, UpdateMobEffect UpdateMobEffect { id: g.n(), effect: g.below(40), amplifier: g.below(5), duration: g.i(), flags: g.below(16) as i8 });
        moves(&mut d, g);

        // Play, to the server.
        s!(d, ClientTickEnd);
        s!(d, ConfigurationAcknowledged);
        s!(d, PlayerLoaded);
        s!(d, Punch);
        s!(d, AcceptTeleportation AcceptTeleportation { id: g.n(), x: g.d(), y: g.d(), z: g.d(), yaw: g.yaw(), pitch: g.yaw() });
        s!(d, Attack Attack { id: g.n() });
        s!(d, ChangeGameMode ChangeGameMode { mode: g.below(4) });
        s!(d, ChangeDifficulty ChangeDifficultyRequest { difficulty: g.below(4) });
        s!(d, Chat Chat { message: g.s(), timestamp: g.l(), salt: g.l(), signature: None, last_seen: g.last_seen() });
        s!(d, ChatAck ChatAck { offset: g.n() });
        s!(d, ChatCommand ChatCommand { command: g.s() });
        s!(d, ChunkBatchReceived ChunkBatchReceived { chunks_per_tick: g.f() });
        s!(d, ClientCommand ClientCommand { action: g.below(3) });
        let i = info(g);
        rec!(d, PL, TO_SERVER, play, Serverbound::ClientInformation, conf::ClientInformation {
            language: i.language.clone(), view_distance: i.view_distance, chat_visibility: i.chat_visibility, chat_colors: i.chat_colors, model_customisation: i.model_customisation,
            main_hand: i.main_hand, text_filtering: i.text_filtering, allows_listing: i.allows_listing, particle_status: i.particle_status });
        s!(d, ContainerButtonClick ContainerButtonClick { container: g.below(100), button: g.below(20) });
        s!(d, ContainerClick ContainerClick { container: g.below(100), state: g.n(), slot: (g.below(92) - 1) as i16, button: g.below(11) as i8, input: g.below(7),
            changed: g.many(3, |g| (g.below(90) as i16, g.hashed())), carried: g.hashed() });
        s!(d, ContainerClose ContainerClose { container: g.below(100) });
        s!(d, ContainerSlotStateChanged ContainerSlotStateChanged { slot: g.below(9), container: g.below(100), enabled: g.b() });
        s!(d, Interact Interact { id: g.n(), hand: g.below(2), location: g.lp(), secondary: g.b() });
        rec!(d, PL, TO_SERVER, play, Serverbound::KeepAlive, conf::KeepAlive { id: g.l() });
        s!(d, MovePlayerPos MovePlayerPos { x: g.d(), y: g.d(), z: g.d(), flags: g.below(4) as u8 });
        s!(d, MovePlayerPosRot MovePlayerPosRot { x: g.d(), y: g.d(), z: g.d(), yaw: g.yaw(), pitch: g.yaw(), flags: g.below(4) as u8 });
        s!(d, MovePlayerRot MovePlayerRot { yaw: g.yaw(), pitch: g.yaw(), flags: g.below(4) as u8 });
        s!(d, MovePlayerStatus MovePlayerStatus { flags: g.below(4) as u8 });
        s!(d, MoveVehicle MoveVehicleRequest { position: g.v(), yaw: g.yaw(), pitch: g.yaw(), on_ground: g.b() });
        s!(d, PaddleBoat PaddleBoat { left: g.b(), right: g.b() });
        s!(d, PickItemFromBlock PickItemFromBlock { pos: g.pos(), include_data: g.b() });
        s!(d, PickItemFromEntity PickItemFromEntity { id: g.n(), include_data: g.b() });
        rec!(d, PL, TO_SERVER, play, Serverbound::PingRequest, status::Ping { time: g.l() });
        s!(d, PlayerAbilities PlayerAbilitiesRequest { flags: g.below(16) as i8 });
        s!(d, PlayerAction PlayerAction { action: g.below(7), pos: g.pos(), direction: g.below(6) as u8, sequence: g.n() });
        s!(d, PlayerCommand PlayerCommand { id: g.n(), action: g.below(8), data: g.below(101) });
        s!(d, PlayerInput PlayerInput { flags: g.below(128) as u8 });
        rec!(d, PL, TO_SERVER, play, Serverbound::Pong, conf::Ping { id: g.i() });
        s!(d, RenameItem RenameItem { name: g.s() });
        s!(d, SelectTrade SelectTrade { item: g.below(10) });
        s!(d, SetCarriedItem SetCarriedItem { slot: g.below(9) as i16 });
        s!(d, SetCreativeModeSlot SetCreativeModeSlot { slot: g.below(46) as i16, item: g.stack() });
        s!(d, SignUpdate SignUpdate { pos: g.pos(), lines: [g.s(), g.s(), g.s(), g.s()], front: g.b() });
        s!(d, UseItem UseItem { hand: g.below(2), sequence: g.n(), yaw: g.yaw(), pitch: g.yaw() });
        s!(d, UseItemOn UseItemOn { hand: g.below(2), pos: g.pos(), face: g.below(6), cursor: [g.0.next_float(), g.0.next_float(), g.0.next_float()], inside: g.b(), world_border: g.b(), sequence: g.n() });
    }
    d.out.save(dir, "play_packets.bin", RECORD);
    codecs(dir, g);
    frames(dir, g);
}

/// ints: id, on_ground, step count, then per step dx, dy, dz (and ticks when stepped), then yaw, pitch.
fn moves(d: &mut Dump, g: &mut Gen) {
    let short = |g: &mut Gen| [g.i() as i16, g.i() as i16, g.i() as i16];
    for kind in 0..3 {
        let stepped = g.below(3) == 0;
        let delta = (kind < 2).then(|| {
            if stepped { play::VecDelta::Stepped((0..1 + g.below(2)).map(|_| (short(g), g.n())).collect(), g.b()) } else { play::VecDelta::Linear(short(g)) }
        });
        let m = play::MoveEntity { id: g.n(), delta, rotation: (kind > 0).then(|| (g.byte(), g.byte())), on_ground: g.b() };
        let mut row = Row::default();
        m.id.put(&mut row);
        m.on_ground.put(&mut row);
        match &m.delta {
            None => {}
            Some(play::VecDelta::Linear(v)) => { row.ints.push(0); v.put(&mut row) }
            Some(play::VecDelta::Stepped(v, now)) => { v.put(&mut row); now.put(&mut row) }
        }
        if let Some(r) = m.rotation { r.put(&mut row) }
        let (name, p) = match kind {
            0 => ("MoveEntityPos", play::Clientbound::MoveEntityPos(play::MoveEntityPos(m))),
            1 => ("MoveEntityPosRot", play::Clientbound::MoveEntityPosRot(play::MoveEntityPosRot(m))),
            _ => ("MoveEntityRot", play::Clientbound::MoveEntityRot(play::MoveEntityRot(m))),
        };
        d.push(name, PL, TO_CLIENT, p.id(), p.encode(), row);
    }
}

/// 80 bytes: u32 kind; u32 len; u8 wire[24]; i64 ints[3]; f64 floats[3].
fn codecs(dir: &str, g: &mut Gen) {
    let mut out = Out::default();
    let mut row = |kind: u32, wire: &[u8], ints: [i64; 3], floats: [f64; 3]| {
        out.u32(kind);
        out.u32(wire.len() as u32);
        out.fixed(wire, 24);
        ints.iter().for_each(|v| out.i64(*v));
        out.v3(floats);
    };
    let edges = [0, 1, -1, 127, 128, 16383, 16384, 2097151, 2097152, 268435455, 268435456, i64::from(i32::MAX), i64::from(i32::MIN), i64::MAX, i64::MIN];
    for i in 0..256usize {
        let v = if i < edges.len() { edges[i] } else { g.l() };
        let mut w = Writer::new();
        w.varint(v as i32);
        row(0, &w.data, [i64::from(v as i32), 0, 0], [0.0; 3]);
        let mut w = Writer::new();
        w.varlong(v);
        row(1, &w.data, [v, 0, 0], [0.0; 3]);
        let p = g.pos();
        row(2, &pack_block_pos(p).to_be_bytes(), p.map(i64::from), [0.0; 3]);
        // Kind 3 gives the decoded vector, kind 4 the vector that was written.
        let scale = [1e-5, 0.01, 0.5, 3.9, 20.0, 1e4, 1e9][i % 7];
        let raw = [0; 3].map(|_| (g.0.next_double() - 0.5) * scale);
        let mut w = Writer::new();
        LpVec3::write(&raw, &mut w);
        row(3, &w.data, [0; 3], LpVec3::quantize(raw));
        row(4, &w.data, [0; 3], raw);
        let deg = g.yaw();
        let b = pack_degrees(deg);
        row(5, &[b as u8], [i64::from(b), 0, 0], [f64::from(deg), f64::from(unpack_degrees(b)), 0.0]);
        let base = g.v();
        let delta = [g.i() as i16, if i % 3 == 0 { 0 } else { g.i() as i16 }, g.i() as i16];
        row(6, &[], delta.map(i64::from), base);
        row(7, &[], delta.map(i64::from), play::VecDelta::apply(base, delta));
    }
    out.save(dir, "play_codec.bin", 80);

    // 96 bytes: char name[40]; u8 uuid[16] (big endian); char text[40].
    let mut out = Out::default();
    for name in ["Steve", "Alex", "a", "Notch", "0123456789abcdef", "jeb_", "Test_Player"] {
        let u = crypto::offline_uuid(name);
        out.fixed(name.as_bytes(), 40);
        out.0.extend(u.to_be_bytes());
        out.fixed(crypto::uuid_string(u).as_bytes(), 40);
    }
    out.save(dir, "play_uuid.bin", 96);
}

/// 4096 bytes: i32 threshold (-1 none); u32 body_len; u32 frame_len; u32 0; u8 body[2032]; u8 frame[2048].
/// Compressed bytes may differ between deflate implementations: check them by inflating.
fn frames(dir: &str, g: &mut Gen) {
    let mut out = Out::default();
    for i in 0..48 {
        let threshold = [None, Some(0), Some(64), Some(256)][i % 4];
        let n = [1, 5, 63, 64, 127, 128, 255, 256, 600, 1500, 2000, 300][i / 4];
        // Half random, half repetitive.
        let body: Vec<u8> = (0..n).map(|at| if at % 64 < 20 { g.below(256) as u8 } else { (at / 9) as u8 }).collect();
        let frame = frame::encode(&body, threshold).unwrap();
        out.i32(threshold.map_or(-1, |t| t as i32));
        out.u32(body.len() as u32);
        out.u32(frame.len() as u32);
        out.u32(0);
        out.fixed(&body, 2032);
        out.fixed(&frame, 2048);
    }
    out.save(dir, "play_frames.bin", 4096);
}
