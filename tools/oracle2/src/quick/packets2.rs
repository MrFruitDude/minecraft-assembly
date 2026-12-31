//! play_packets2.bin: the packets to the client that play_packets.bin leaves out (docs/oracle/play.md).
use crate::{
    out::Out,
    packets::{Gen, Row},
};
use horizon_core::{identifier::Identifier, nbt::Tag, random::{RandomSource, XoroshiroRandom}};
use horizon_protocol::{
    buf::Writer,
    chunk::{Paletted, Strategy},
    entity_data::{Particle, ParticleData, PositionSource, Profile, Value, serializer as ser},
    item::{Component, Stack, component},
    packets::{Empty, configuration as conf, login::Property, play::{self, Clientbound}, recipes},
};
use recipes::{HolderSet, RecipeDisplay, SlotDisplay, TrimPattern};

pub const RECORD: usize = 8192;
const INTS: usize = 256;
const FLOATS: usize = 64;
const TEXT: usize = 1024;
const BODY: usize = RECORD - 48 - INTS * 8 - FLOATS * 8 - TEXT;

/// As `Field` in packets.rs, but raw bytes give only their number.
trait Put {
    fn put(&self, r: &mut Row);
}
macro_rules! ints { ($($t:ty),*) => { $(impl Put for $t { fn put(&self, r: &mut Row) { r.ints.push(*self as i64) } })* } }
ints!(i8, i16, i32, i64, bool);
impl Put for f32 { fn put(&self, r: &mut Row) { r.floats.push(f64::from(*self)) } }
impl Put for f64 { fn put(&self, r: &mut Row) { r.floats.push(*self) } }
impl Put for u128 { fn put(&self, r: &mut Row) { r.ints.extend([(*self >> 64) as i64, *self as i64]) } }
impl Put for str { fn put(&self, r: &mut Row) { r.text.extend(self.as_bytes()); r.text.push(0) } }
impl Put for String { fn put(&self, r: &mut Row) { self.as_str().put(r) } }
impl Put for Identifier { fn put(&self, r: &mut Row) { self.to_string().put(r) } }
/// A string tag is a text; of any other tag the number of its bytes on the wire.
impl Put for Tag {
    fn put(&self, r: &mut Row) {
        if let Tag::String(s) = self { return s.to_string_lossy().put(r) }
        let mut w = Writer::new();
        w.nbt(self);
        r.ints.push(w.data.len() as i64);
    }
}
impl Put for Vec<u8> { fn put(&self, r: &mut Row) { r.ints.push(self.len() as i64) } }
impl<T: Put> Put for Option<T> { fn put(&self, r: &mut Row) { self.is_some().put(r); if let Some(v) = self { v.put(r) } } }
impl<T: Put> Put for Vec<T> { fn put(&self, r: &mut Row) { r.ints.push(self.len() as i64); self.iter().for_each(|v| v.put(r)) } }
impl<T: Put> Put for Box<T> { fn put(&self, r: &mut Row) { (**self).put(r) } }
impl<T: Put, const N: usize> Put for [T; N] { fn put(&self, r: &mut Row) { self.iter().for_each(|v| v.put(r)) } }
impl<A: Put, B: Put> Put for (A, B) { fn put(&self, r: &mut Row) { self.0.put(r); self.1.put(r) } }
impl<A: Put, B: Put, C: Put> Put for (A, B, C) { fn put(&self, r: &mut Row) { self.0.put(r); self.1.put(r); self.2.put(r) } }
impl<A: Put, B: Put, C: Put, D: Put> Put for (A, B, C, D) { fn put(&self, r: &mut Row) { self.0.put(r); self.1.put(r); self.2.put(r); self.3.put(r) } }
impl Put for Empty { fn put(&self, _: &mut Row) {} }
/// Item, count, then the damage component's value or -1.
impl Put for Stack {
    fn put(&self, r: &mut Row) {
        let damage = self.added.iter().find_map(|(_, c)| match c { Component::Int(d) => Some(*d), _ => None });
        r.ints.extend([i64::from(self.item), i64::from(self.count), i64::from(damage.unwrap_or(-1))]);
    }
}
impl Put for Component {
    fn put(&self, r: &mut Row) {
        match self { Component::Int(v) => v.put(r), _ => panic!("only int components are listed") }
    }
}
macro_rules! fields { ($($t:path { $($f:ident),* })*) => { $(impl Put for $t { fn put(&self, r: &mut Row) { $(self.$f.put(r);)* } })* } }
fields! {
    play::GlobalPos { dimension, pos }
    Property { name, value, signature }
    play::TeamParameters { display_name, prefix, suffix, name_tag_visibility, collision_rule, color, options }
    play::ChatTypeDecoration { translation_key, parameters, style }
    play::InlineChatType { chat, narration }
    play::ChatTypeBound { chat_type, name, target }
    play::LookAtEntity { id, anchor }
    play::ChunkBiomeData { pos, buffer }
    play::ExplosionParticle { particle, scaling, speed, weight }
    play::GameRuleEntry { name, value }
    play::MinecartStep { position, movement, yaw, pitch, weight }
    play::MapDecoration { kind, x, y, rot, name }
    play::MapPatch { width, height, start_x, start_y, colors }
    play::NetCost { item, count, components }
    play::NetOffer { cost_a, result, cost_b, out_of_stock, uses, max_uses, xp, special_price, price_multiplier, demand }
    play::AdvancementDisplay { title, description, icon, frame, show_toast, hidden, background }
    play::Advancement { id, parent, display, requirements, telemetry, x, y }
    play::DebugUpdate { subscription, value }
    play::DebugEvent { subscription, value }
    conf::TagEntry { name, ids }
    conf::RegistryTags { registry, tags }
    conf::ServerLink { kind, link }
    recipes::RecipeBookEntry { id, display, group, category, requirements, flags }
    Profile { name, uuid, properties, body, cape, elytra, slim }
}
/// The variant's number on the wire, then its content.
macro_rules! variants { ($t:path { $($p:pat => $n:expr, [$($f:expr),*]);* $(;)? }) => {
    impl Put for $t { fn put(&self, r: &mut Row) { use $t as E; match self { $($p => { r.ints.push($n); $($f.put(r);)* })* } } }
} }
variants!(play::BossAction {
    E::Add { name, progress, color, overlay, darken, music, fog } => 0, [name, progress, color, overlay, darken, music, fog];
    E::Remove => 1, [];
    E::UpdateProgress { progress } => 2, [progress];
    E::UpdateName { name } => 3, [name];
    E::UpdateStyle { color, overlay } => 4, [color, overlay];
    E::UpdateProperties { darken, music, fog } => 5, [darken, music, fog];
});
variants!(play::NumberFormat { E::Blank => 0, []; E::Styled(t) => 1, [t]; E::Fixed(t) => 2, [t] });
variants!(play::WaypointId { E::Uuid(u) => 1, [u]; E::Name(n) => 0, [n] });
variants!(play::WaypointTarget { E::Empty => 0, []; E::Block(p) => 1, [p]; E::Chunk(p) => 2, [p]; E::Azimuth(a) => 3, [a] });
variants!(conf::ServerLinkKind { E::Known(id) => 1, [id]; E::Custom(t) => 0, [t] });
variants!(PositionSource { E::Block(p) => 0, [p]; E::Entity { id, y_offset } => 1, [id, y_offset] });
variants!(SlotDisplay {
    E::Empty => 0, [];
    E::AnyFuel => 1, [];
    E::WithAnyPotion(d) => 2, [d];
    E::OnlyWithComponent(d, c) => 3, [d, c];
    E::Item(i) => 4, [i];
    E::ItemStack(s) => 5, [s];
    E::Tag(t) => 6, [t];
    E::Dyed { dye, target } => 7, [dye, target];
    E::SmithingTrim { base, material, pattern } => 8, [base, material, pattern];
    E::WithRemainder { input, remainder } => 9, [input, remainder];
    E::Composite(l) => 10, [l];
});
variants!(RecipeDisplay {
    E::Shapeless { ingredients, result, station } => 0, [ingredients, result, station];
    E::Shaped { width, height, ingredients, result, station } => 1, [width, height, ingredients, result, station];
    E::Furnace { ingredient, fuel, result, station, duration, experience } => 2, [ingredient, fuel, result, station, duration, experience];
    E::Stonecutter { input, result, station } => 3, [input, result, station];
    E::Smithing { template, base, addition, result, station } => 4, [template, base, addition, result, station];
});
/// Registry holders: the id, or -1 and the inline value.
macro_rules! holder { ($t:path { $id:pat => $i:expr; $direct:pat => [$($f:expr),*] }) => {
    impl Put for $t { fn put(&self, r: &mut Row) { use $t as E; match self { $id => $i.put(r), $direct => { r.ints.push(-1); $($f.put(r);)* } } } }
} }
holder!(play::ChatTypeHolder { E::Registry(i) => i; E::Direct(d) => [d] });
holder!(play::DialogHolder { E::Registry(i) => i; E::Direct(d) => [d] });
holder!(TrimPattern { E::Id(i) => i; E::Direct { asset, description, decal } => [asset, description, decal] });
/// 0 and the tag's name, or count + 1 and the ids.
impl Put for HolderSet {
    fn put(&self, r: &mut Row) {
        match self {
            HolderSet::Tag(name) => { r.ints.push(0); name.put(r) }
            HolderSet::Items(ids) => { r.ints.push(ids.len() as i64 + 1); ids.iter().for_each(|i| i.put(r)) }
        }
    }
}
impl Put for ParticleData {
    fn put(&self, r: &mut Row) {
        match self {
            Self::State(v) | Self::Color(v) | Self::Delay(v) | Self::Geyser(v) => v.put(r),
            Self::ColorScale(c, f) | Self::ColorPower(c, f) | Self::GeyserBase(c, f) => { c.put(r); f.put(r) }
            Self::ColorScale2(a, b, f) => { a.put(r); b.put(r); f.put(r) }
            Self::Scalar(f) => f.put(r),
            Self::Trail(at, c, d) => { at.put(r); c.put(r); d.put(r) }
            Self::Item(s) => s.put(r),
            Self::Vibration { source, ticks } => { source.put(r); ticks.put(r) }
            Self::Mod(_) | Self::ModData(..) => panic!("not in the game"),
        }
    }
}
/// Without a flag for `data`: whether there is any follows from the type.
impl Put for Particle { fn put(&self, r: &mut Row) { self.id.put(r); if let Some(d) = &self.data { d.put(r) } } }
impl Put for Value {
    fn put(&self, r: &mut Row) {
        match self {
            Self::Byte(v) => v.put(r),
            Self::Int(v) | Self::Id(v) => v.put(r),
            Self::Long(v) => v.put(r),
            Self::Float(v) => v.put(r),
            Self::String(v) => v.put(r),
            Self::Text(v) => v.put(r),
            Self::OptText(v) => v.put(r),
            Self::Item(v) => v.put(r),
            Self::Bool(v) => v.put(r),
            Self::Floats(v) => v.iter().for_each(|v| v.put(r)),
            Self::Pos(v) => v.put(r),
            Self::OptPos(v) => v.put(r),
            Self::OptUuid(v) => v.put(r),
            Self::OptGlobalPos(v) => v.put(r),
            Self::Ids(v) => v.iter().for_each(|v| v.put(r)),
            Self::Particle(v) => v.put(r),
            Self::Particles(v) => v.put(r),
            Self::Profile(v) => v.put(r),
            Self::VillagerType(_) => panic!("not sent"),
        }
    }
}

struct Dump { out: Out, seen: std::collections::BTreeMap<i32, usize> }
impl Dump {
    /// Encodes, checks that the bytes decode to the same packet, and writes the record.
    fn push(&mut self, p: Clientbound, row: Row) {
        let (name, id, body) = (p.name(), p.id(), p.encode());
        let mut head = Writer::new();
        head.varint(id);
        assert_eq!(&body[..head.data.len()], &head.data[..]);
        assert!(p.try_encode().is_ok(), "{name}: not valid");
        let back = Clientbound::decode(id, &body[head.data.len()..]).unwrap_or_else(|e| panic!("{name}: {e}"));
        assert_eq!(back.encode(), body, "{name}");
        assert_eq!(back, p, "{name}");
        assert!(row.ints.len() <= INTS && row.floats.len() <= FLOATS, "{name}: {} ints, {} floats", row.ints.len(), row.floats.len());
        let o = &mut self.out;
        o.fixed(name.as_bytes(), 32);
        o.u8(4);
        o.u8(0);
        o.i16(id as i16);
        for n in [body.len(), row.ints.len(), row.floats.len(), row.text.len()] { o.u16(n as u16) }
        o.u32(0);
        for i in 0..INTS { o.i64(row.ints.get(i).copied().unwrap_or(0)) }
        for i in 0..FLOATS { o.f64(row.floats.get(i).copied().unwrap_or(0.0)) }
        o.fixed(&row.text, TEXT);
        o.fixed(&body, BODY);
        *self.seen.entry(id).or_default() += 1;
    }
}
/// A packet whose fields are listed in the order given here.
macro_rules! c {
    ($d:ident, $v:ident) => { $d.push(Clientbound::$v(Empty), Row::default()) };
    ($d:ident, $v:ident $t:path { $($f:ident : $x:expr),* $(,)? }) => {{
        let p = { use $t as T; T { $($f: $x),* } };
        let mut row = Row::default();
        $(p.$f.put(&mut row);)*
        $d.push(Clientbound::$v(p), row);
    }};
}
/// A packet whose fields are listed by hand.
macro_rules! h { ($d:ident, $v:ident $p:expr, |$q:ident, $r:ident| $body:block) => {{
    let p = $p;
    let mut row = Row::default();
    { let ($q, $r) = (&p, &mut row); $body }
    $d.push(Clientbound::$v(p), row);
}} }

fn nbt(g: &mut Gen) -> Tag {
    Tag::compound([("n", Tag::Int(g.i())), ("s", g.t()), ("l", Tag::List((0..g.below(4)).map(|_| Tag::Long(g.l())).collect()))])
}
/// An item that is there, with or without a damage component.
fn item(g: &mut Gen) -> Stack { loop { if let Some(s) = g.stack() { return s } } }
fn sound(g: &mut Gen, inline: Option<bool>) -> (i32, Option<(String, Option<f32>)>) {
    match inline { None => (g.below(1800), None), Some(range) => (-1, Some((g.id(), range.then(|| g.f())))) }
}
fn display(g: &mut Gen, kind: i32) -> SlotDisplay {
    let sub = |g: &mut Gen| Box::new(SlotDisplay::Item(1 + g.below(1200)));
    match kind {
        0 => SlotDisplay::Empty,
        1 => SlotDisplay::AnyFuel,
        2 => SlotDisplay::WithAnyPotion(sub(g)),
        3 => SlotDisplay::OnlyWithComponent(sub(g), g.below(90)),
        4 => *sub(g),
        5 => SlotDisplay::ItemStack(item(g)),
        6 => SlotDisplay::Tag(holders(g)),
        7 => SlotDisplay::Dyed { dye: sub(g), target: sub(g) },
        8 => {
            let pattern = if g.b() { TrimPattern::Id(g.below(18)) } else { TrimPattern::Direct { asset: g.id(), description: g.t(), decal: g.b() } };
            SlotDisplay::SmithingTrim { base: sub(g), material: sub(g), pattern }
        }
        9 => SlotDisplay::WithRemainder { input: sub(g), remainder: sub(g) },
        _ => SlotDisplay::Composite((0..g.below(4)).map(|_| { let k = g.below(7); display(g, k) }).collect()),
    }
}
fn holders(g: &mut Gen) -> HolderSet { if g.b() { HolderSet::Tag(g.id()) } else { HolderSet::Items(g.many(4, |g| 1 + g.below(1200))) } }
fn recipe(g: &mut Gen, kind: i32, slot: i32) -> RecipeDisplay {
    // `slot` walks through the slot displays, so that all eleven occur.
    let mut next = slot;
    let mut s = |g: &mut Gen| { next += 1; display(g, (next - 1) % 11) };
    match kind {
        0 => RecipeDisplay::Shapeless { ingredients: (0..3).map(|_| s(g)).collect(), result: s(g), station: s(g) },
        1 => RecipeDisplay::Shaped { width: 2, height: 3, ingredients: (0..6).map(|_| s(g)).collect(), result: s(g), station: s(g) },
        2 => RecipeDisplay::Furnace { ingredient: s(g), fuel: s(g), result: s(g), station: s(g), duration: g.n(), experience: g.f() },
        3 => RecipeDisplay::Stonecutter { input: s(g), result: s(g), station: s(g) },
        _ => RecipeDisplay::Smithing { template: s(g), base: s(g), addition: s(g), result: s(g), station: s(g) },
    }
}
/// Every particle type with options (both sources of a vibration), then two without.
fn particles(g: &mut Gen) -> Vec<Particle> {
    let color = |g: &mut Gen| g.0.next_long() as i32;
    let mut list = Vec::new();
    for id in [1, 2, 37, 121, 125, 28, 47, 53, 21, 22, 23, 57, 15, 49, 83, 84, 115, 60, 58, 59, 59, 7, 10, 8, 9, 0, 40] {
        let data = match id {
            1 | 2 | 37 | 121 | 125 => ParticleData::State(g.below(30000)),
            28 | 47 | 53 => ParticleData::Color(color(g)),
            21 => ParticleData::ColorScale(color(g), g.f()),
            22 => ParticleData::ColorScale2(color(g), color(g), g.f()),
            23 | 57 => ParticleData::ColorPower(color(g), g.f()),
            15 | 49 | 83 | 84 => ParticleData::Scalar(g.f()),
            115 => ParticleData::Delay(g.n()),
            60 => ParticleData::Trail(g.v(), color(g), g.n()),
            58 => ParticleData::Item(item(g)),
            59 => {
                let source = if list.last().is_some_and(|p: &Particle| p.id == 59) { PositionSource::Entity { id: g.n(), y_offset: g.f() } } else { PositionSource::Block(g.pos()) };
                ParticleData::Vibration { source, ticks: g.n() }
            }
            7 | 10 => ParticleData::Geyser(g.i()),
            8 | 9 => ParticleData::GeyserBase(g.i(), g.f()),
            _ => { list.push(Particle { id, data: None }); continue }
        };
        list.push(Particle { id, data: Some(data) });
    }
    list
}
/// Two values of a serializer; of an optional one, first none, then some.
fn values(g: &mut Gen, kind: i32, list: &[Particle]) -> [Value; 2] {
    [false, true].map(|some| match kind {
        ser::BYTE => Value::Byte(g.byte()),
        ser::INT => Value::Int(g.i()),
        ser::LONG => Value::Long(g.l()),
        ser::FLOAT => Value::Float(g.f()),
        ser::STRING => Value::String(g.s()),
        ser::COMPONENT => Value::Text(g.t()),
        ser::OPTIONAL_COMPONENT => Value::OptText(some.then(|| g.t())),
        ser::ITEM_STACK => Value::Item(some.then(|| item(g))),
        ser::BOOLEAN => Value::Bool(some),
        ser::ROTATIONS | ser::VECTOR3 => Value::Floats(vec![g.f(), g.f(), g.f()]),
        ser::QUATERNION => Value::Floats(vec![g.f(), g.f(), g.f(), g.f()]),
        ser::BLOCK_POS => Value::Pos(g.pos()),
        ser::OPTIONAL_BLOCK_POS => Value::OptPos(some.then(|| g.pos())),
        ser::OPTIONAL_LIVING_ENTITY_REFERENCE => Value::OptUuid(some.then(|| g.u())),
        ser::OPTIONAL_GLOBAL_POS => Value::OptGlobalPos(some.then(|| g.global())),
        ser::VILLAGER_DATA => Value::Ids(vec![g.below(7), g.below(15), 1 + g.below(5)]),
        ser::PARTICLE => Value::Particle(list[g.below(list.len() as i32) as usize].clone()),
        ser::PARTICLES => Value::Particles(if some { list[17..22].to_vec() } else { vec![] }),
        // Whole (name and id) or only a name; the texture fields on both sides.
        ser::RESOLVABLE_PROFILE => Value::Profile(Box::new(Profile {
            name: Some("Steve".into()), uuid: some.then(|| g.u()), properties: properties(g),
            body: some.then(|| g.id()), cape: (!some).then(|| g.id()), elytra: some.then(|| g.id()), slim: (!some).then(|| g.b()),
        })),
        ser::BLOCK_STATE | ser::OPTIONAL_BLOCK_STATE => Value::Id(if some { g.below(30000) } else { 0 }),
        // The holder as it is on the wire, 1 + the id.
        ser::PAINTING_VARIANT => Value::Id(1 + g.below(50)),
        ser::OPTIONAL_UNSIGNED_INT => Value::Id(if some { 1 + g.n() } else { 0 }),
        _ => Value::Id(g.below(4)),
    })
}
fn properties(g: &mut Gen) -> Vec<Property> {
    let one = |g: &mut Gen, signed: bool| Property { name: "textures".into(), value: g.s(), signature: signed.then(|| g.s()) };
    vec![one(g, false), one(g, true)]
}
/// The argument types with properties, `variant` choosing between their forms.
fn argument(g: &mut Gen, name: &str, variant: i32) -> Option<Vec<u8>> {
    let mut w = Writer::new();
    let (min, max) = (variant & 1 != 0, variant & 2 != 0);
    match name {
        "minecraft:integer" | "minecraft:time" => { w.u8(variant as u8); if min { w.i32(g.i()) } if max { w.i32(g.i()) } }
        "minecraft:long" => { w.u8(variant as u8); if min { w.i64(g.l()) } if max { w.i64(g.l()) } }
        "minecraft:float" => { w.u8(variant as u8); if min { w.f32(g.f()) } if max { w.f32(g.f()) } }
        "minecraft:double" => { w.u8(variant as u8); if min { w.f64(g.d()) } if max { w.f64(g.d()) } }
        "minecraft:entity" => w.u8(variant as u8),
        "minecraft:score_holder" | "minecraft:vec2" | "minecraft:vec3" => w.bool(min),
        "minecraft:resource" | "minecraft:resource_or_tag" | "minecraft:resource_selector" => w.string(&g.id()),
        "minecraft:pattern" => { w.string("[a-z]+"); w.bool(min); if min { let t = g.t(); w.nbt(&t) } }
        n if play::ArgumentProperties::uses_context(n) => w.varint(g.below(30)),
        _ => return None,
    }
    Some(w.data)
}
impl Put for play::ArgumentProperties {
    fn put(&self, r: &mut Row) {
        match self {
            Self::None => {}
            Self::Integer { min, max } | Self::Time { min, max } => { min.put(r); max.put(r) }
            Self::Long { min, max } => { min.put(r); max.put(r) }
            Self::Float { min, max } => { min.put(r); max.put(r) }
            Self::Double { min, max } => { min.put(r); max.put(r) }
            Self::Entity { single, players_only } => { single.put(r); players_only.put(r) }
            Self::ScoreHolder { multiple } => multiple.put(r),
            Self::Context(id) => id.put(r),
            Self::Registry(name) => name.put(r),
            Self::Vec2 { center_correct } | Self::Vec3 { center_correct } => center_correct.put(r),
            Self::Pattern { pattern, error_message } => { pattern.put(r); error_message.put(r) }
        }
    }
}
/// Root, "a" (a literal, runs a command), an alias "b" redirected to it, then the arguments: the first
/// one below "a", each next one below the one before it.
fn commands(d: &mut Dump, g: &mut Gen, arguments: Vec<(i32, Vec<u8>)>) {
    use play::{CommandNode as Node, NodeSuggestions as S};
    let literal = |name: &str| Node { kind: 1, executable: false, restricted: false, children: vec![], redirect: None, name: name.into(), parser: None, suggestions: None };
    let mut nodes = vec![Node { kind: 0, children: vec![1, 2], ..literal("") }, Node { executable: true, children: vec![3], ..literal("a") }, Node { redirect: Some(1), restricted: true, ..literal("b") }];
    let n = arguments.len();
    for (i, parser) in arguments.into_iter().enumerate() {
        let suggestions = match g.below(7) {
            0..=3 => Some(S::Provider(play::SUGGESTION_TYPES[g.below(4) as usize].into())),
            4 => Some(S::Literal(vec!["x".into(), g.s()])),
            _ => None,
        };
        let children = if i + 1 < n { vec![i as i32 + 4] } else { vec![] };
        nodes.push(Node { kind: 2, executable: g.b(), restricted: g.b(), children, name: format!("p{i}"), parser: Some(parser), suggestions, ..literal("") });
    }
    h!(d, Commands play::Commands { nodes, root: 0 }, |p, r| {
        r.ints.push(p.nodes.len() as i64);
        for n in &p.nodes {
            r.ints.push(i64::from(n.kind));
            n.executable.put(r); n.restricted.put(r); n.children.put(r); n.redirect.put(r); n.name.put(r);
            if let Some((id, bytes)) = &n.parser { id.put(r); play::ArgumentProperties::decode(*id, bytes).unwrap().put(r) }
            match &n.suggestions {
                None => r.ints.push(0),
                Some(S::Provider(name)) => { r.ints.extend([1, play::SUGGESTION_TYPES.iter().position(|t| t == name).unwrap() as i64]) }
                Some(S::Literal(list)) => { r.ints.extend([1, 4]); list.put(r) }
            }
        }
        p.root.put(r);
    });
}

pub fn dump(dir: &str) {
    let mut out = Dump { out: Out::default(), seen: Default::default() };
    let d = &mut out;
    let g = &mut Gen(XoroshiroRandom::new(778));
    let list = particles(g);
    let signature = |g: &mut Gen| g.bytes(256);
    let packed = |g: &mut Gen, full: bool| if full { (-1, Some(g.bytes(256))) } else { (g.below(128), None) };
    let format = |g: &mut Gen, k: i32| match k { 0 => play::NumberFormat::Blank, 1 => play::NumberFormat::Styled(nbt(g)), _ => play::NumberFormat::Fixed(g.t()) };
    let bound = |g: &mut Gen, i: i32| {
        let part = |g: &mut Gen| play::ChatTypeDecoration { translation_key: g.id(), parameters: g.many(3, |g| g.below(3)), style: nbt(g) };
        let chat_type = if i % 2 == 0 { play::ChatTypeHolder::Registry(g.below(7)) } else { play::ChatTypeHolder::Direct(play::InlineChatType { chat: part(g), narration: part(g) }) };
        play::ChatTypeBound { chat_type, name: g.t(), target: (i % 4 > 1).then(|| g.t()) }
    };
    for i in 0..4 {
        // HUD.
        c!(d, AwardStats play::AwardStats { stats: g.many(6, |g| (g.below(9), g.n(), g.n())) });
        c!(d, ResetScore play::ResetScore { owner: g.s(), objective: (i % 2 == 0).then(|| g.s()) });
        c!(d, SetDisplayObjective play::SetDisplayObjective { slot: g.below(19), objective: g.s() });
        c!(d, SetScore play::SetScore { owner: g.s(), objective: g.s(), score: g.i(), display: (i % 2 == 0).then(|| g.t()), number_format: (i > 0).then(|| format(g, i - 1)) });
        // Chat.
        c!(d, CustomChatCompletions play::CustomChatCompletions { action: i % 3, entries: g.many(5, Gen::s) });
        h!(d, DeleteChat play::DeleteChat { signature: packed(g, i % 2 == 0) }, |p, r| { put_packed(&p.signature, r) });
        let chat_type = bound(g, i);
        c!(d, DisguisedChat play::DisguisedChat { message: g.t(), chat_type: chat_type });
        // Players.
        c!(d, PlayerInfoRemove play::PlayerInfoRemove { uuids: g.many(5, Gen::u) });
        c!(d, PlayerLookAt play::PlayerLookAt { from: i % 2, target: g.v(), entity: (i > 1).then(|| play::LookAtEntity { id: g.n(), anchor: i % 2 }) });
        // World.
        c!(d, BlockEntityData play::BlockEntityData { pos: g.pos(), kind: g.below(49), tag: nbt(g) });
        let chunks = g.many(3, |g| {
            let n = [1, 2, 3][g.below(3) as usize];
            let biomes = Paletted::from_values(&(0..4096).map(|_| g.below(n)).collect::<Vec<_>>(), Strategy::BlockBiomes, 7);
            play::ChunkBiomeData::from_biomes([g.below(4000) - 2000, g.below(4000) - 2000], &[biomes])
        });
        c!(d, ChunksBiomes play::ChunksBiomes { chunks: chunks });
        c!(d, AddTransientBlock play::AddTransientBlock { pos: g.pos(), state: g.below(30000) });
        c!(d, GameRuleValues play::GameRuleValues { entries: g.many(5, |g| play::GameRuleEntry { name: g.id(), value: g.s() }) });
        c!(d, GameTestHighlightPos play::GameTestHighlightPos { absolute: g.pos(), relative: g.pos() });
        c!(d, LowDiskSpaceWarning);
        c!(d, PostEffects play::PostEffects { effects: g.many(3, Gen::id) });
        c!(d, SelectAdvancementsTab play::SelectAdvancementsTab { tab: (i % 2 == 0).then(|| g.id()) });
        c!(d, SetBorderLerpSize play::SetBorderLerpSize { old_size: g.d(), new_size: g.d(), lerp_time: g.l() });
        c!(d, SetBorderWarningDelay play::SetBorderWarningDelay { delay: g.i() });
        c!(d, SetBorderWarningDistance play::SetBorderWarningDistance { blocks: g.i() });
        c!(d, StopSound play::StopSound { source: (i & 1 != 0).then(|| g.below(11)), sound: (i & 2 != 0).then(|| g.id()) });
        c!(d, TestInstanceBlockStatus play::TestInstanceBlockStatus { status: g.t(), size: (i % 2 == 0).then(|| [g.n(), g.n(), g.n()]) });
        let block_particles = g.many(3, |g| play::ExplosionParticle { particle: list[g.below(27) as usize].clone(), scaling: g.f(), speed: g.f(), weight: g.n() });
        h!(d, Explode play::Explode {
            center: g.v(), radius: g.f(), block_count: g.i(), particle: (i != 1).then(|| list[(i * 6) as usize].clone()),
            sound: (i > 0).then(|| sound(g, [None, None, Some(false), Some(true)][i as usize])), block_particles: block_particles
        }, |p, r| {
            p.center.put(r); p.radius.put(r); p.block_count.put(r);
            p.particle.put(r);
            p.sound.is_some().put(r);
            match &p.sound { None => {} Some((id, None)) => id.put(r), Some((_, Some(inline))) => { r.ints.push(-1); inline.put(r) } }
            p.block_particles.put(r);
        });
        // Entities.
        c!(d, MoveMinecartAlongTrack play::MoveMinecartAlongTrack { id: g.n(), steps: g.many(4, |g| play::MinecartStep { position: g.v(), movement: g.v(), yaw: g.byte(), pitch: g.byte(), weight: g.f() }) });
        c!(d, ProjectilePower play::ProjectilePower { id: g.n(), power: g.d() });
        // Items.
        c!(d, MountScreenOpen play::MountScreenOpen { container: g.below(100), columns: g.below(6), entity: g.i() });
        let decorations = (i % 2 == 0).then(|| g.many(4, |g| play::MapDecoration { kind: g.below(35), x: g.byte(), y: g.byte(), rot: g.below(16) as i8, name: g.b().then(|| g.t()) }));
        let patch = (i > 1).then(|| {
            let (width, height) = (1 + g.below(16), 1 + g.below(16));
            play::MapPatch { start_x: g.below(112), start_y: g.below(112), width, height, colors: g.bytes(width * height) }
        });
        c!(d, MapItemData play::MapItemData { map_id: g.n(), scale: g.below(5) as i8, locked: g.b(), decorations: decorations, patch: patch });
        let offers = g.many(4, |g| {
            let cost = |g: &mut Gen| play::NetCost { item: 1 + g.below(1200), count: 1 + g.below(64), components: g.b().then(|| (component::DAMAGE, Component::Int(g.below(500)))).into_iter().collect() };
            play::NetOffer { cost_a: cost(g), result: item(g), cost_b: g.b().then(|| cost(g)), out_of_stock: g.b(), uses: g.i(), max_uses: g.i(), xp: g.i(), special_price: g.i(), price_multiplier: g.f(), demand: g.i() }
        });
        c!(d, MerchantOffers play::MerchantOffers { container: g.below(100), offers: offers, level: g.below(6), xp: g.n(), show_progress: g.b(), can_restock: g.b() });
        c!(d, OpenBook play::OpenBook { hand: i % 2 });
        c!(d, OpenSignEditor play::OpenSignEditor { pos: g.pos(), front: i % 2 == 0 });
        c!(d, RecipeBookRemove recipes::RecipeBookRemove { ids: g.many(5, Gen::n) });
        c!(d, RecipeBookSettings recipes::RecipeBookSettings { books: [0; 4].map(|_| (g.b(), g.b())) });
        let added = (0..g.below(4)).map(|_| play::Advancement {
            id: g.id(), parent: g.b().then(|| g.id()),
            display: g.b().then(|| play::AdvancementDisplay { title: g.t(), description: g.t(), icon: item(g), frame: g.below(3), show_toast: g.b(), hidden: g.b(), background: g.b().then(|| g.id()) }),
            requirements: g.many(3, |g| g.many(3, Gen::s)), telemetry: g.b(), x: g.f(), y: g.f(),
        }).collect();
        c!(d, UpdateAdvancements play::UpdateAdvancements { reset: g.b(), added: added, removed: g.many(3, Gen::id), progress: g.many(3, |g| (g.id(), g.many(3, |g| (g.s(), g.b().then(|| g.l()))))), show: g.b() });
        c!(d, UpdateRecipes recipes::UpdateRecipes {
            properties: g.many(3, |g| (g.id(), g.many(5, |g| 1 + g.below(1200)))), stonecutter: (0..3).map(|k| (holders(g), display(g, (i * 3 + k) % 11))).collect() });
        // Connection.
        c!(d, CookieRequest conf::CookieRequest { key: g.id() });
        c!(d, CustomPayload conf::CustomPayload { channel: "test:thing".into(), data: g.bytes(i * 40) });
        c!(d, ResourcePackPop conf::ResourcePackPop { id: (i % 2 == 0).then(|| g.u()) });
        c!(d, ResourcePackPush conf::ResourcePackPush { id: g.u(), url: "https://example.net/a.zip".into(), hash: "0123456789abcdef0123456789abcdef01234567".into(), required: g.b(), prompt: (i % 2 == 0).then(|| g.t()) });
        c!(d, ServerData play::ServerData { motd: g.t(), icon: (i % 2 == 0).then(|| g.bytes(60)) });
        c!(d, StoreCookie conf::StoreCookie { key: g.id(), payload: g.bytes(i * 30) });
        c!(d, TagQuery play::TagQuery { transaction: g.n(), tag: nbt(g) });
        c!(d, Transfer conf::Transfer { host: "example.net".into(), port: 1 + g.below(65535), properties: g.many(3, |g| (g.s(), g.s())) });
        c!(d, UpdateTags conf::UpdateTags { registries: g.many(3, |g| conf::RegistryTags { registry: g.id(), tags: g.many(3, |g| conf::TagEntry { name: g.id(), ids: g.many(6, Gen::n) }) }) });
        c!(d, ServerLinks conf::ServerLinks { links: (0..i).map(|k| conf::ServerLink { kind: if k % 2 == 0 { conf::ServerLinkKind::Known(g.below(10)) } else { conf::ServerLinkKind::Custom(g.t()) }, link: "https://example.net/".into() }).collect() });
        c!(d, ClearDialog);
        c!(d, ShowDialog play::ShowDialog { dialog: if i % 2 == 0 { play::DialogHolder::Registry(g.below(5)) } else { play::DialogHolder::Direct(nbt(g)) } });
        // Debug.
        let update = |g: &mut Gen| play::DebugUpdate { subscription: 1 + g.below(14), value: (i % 2 == 0).then(|| g.bytes(12)) };
        let u = update(g);
        c!(d, DebugBlockValue play::DebugBlockValue { pos: g.pos(), update: u });
        let u = update(g);
        c!(d, DebugChunkValue play::DebugChunkValue { pos: [g.below(4000) - 2000, g.below(4000) - 2000], update: u });
        let u = update(g);
        c!(d, DebugEntityValue play::DebugEntityValue { entity_id: g.n(), update: u });
        c!(d, DebugEvent play::DebugEventPacket { event: play::DebugEvent { subscription: 1 + g.below(14), value: g.bytes(i * 9) } });
        c!(d, DebugSample play::DebugSample { sample: g.many(6, Gen::l), kind: 0 });
    }
    for i in 0..6 {
        let action = match i {
            0 => play::BossAction::Add { name: g.t(), progress: g.f(), color: g.below(7), overlay: g.below(5), darken: g.b(), music: g.b(), fog: g.b() },
            1 => play::BossAction::Remove,
            2 => play::BossAction::UpdateProgress { progress: g.f() },
            3 => play::BossAction::UpdateName { name: g.t() },
            4 => play::BossAction::UpdateStyle { color: g.below(7), overlay: g.below(5) },
            _ => play::BossAction::UpdateProperties { darken: true, music: false, fog: true },
        };
        c!(d, BossEvent play::BossEvent { id: g.u(), action: action });
    }
    // Methods 0 and 2 with no number format and each of the three, then method 1.
    for i in 0..9 {
        let method = if i == 8 { 1 } else { (i % 2 * 2) as i8 };
        c!(d, SetObjective play::SetObjective { name: g.s(), method: method, display: (i < 8).then(|| (g.t(), g.below(2), (i > 1).then(|| format(g, i / 2 - 1)))) });
    }
    for i in 0..10 {
        let method = i % 5;
        let parameters = (method == 0 || method == 2).then(|| play::TeamParameters {
            display_name: g.t(), prefix: g.t(), suffix: g.t(), name_tag_visibility: g.below(4), collision_rule: g.below(4), color: (i < 5).then(|| g.below(16)), options: g.below(4) as i8 });
        c!(d, SetPlayerTeam play::SetPlayerTeam { name: g.s(), method: method as i8, parameters: parameters, players: if method == 0 || method > 2 { g.many(4, Gen::s) } else { vec![] } });
    }
    // Three operations by four targets.
    for i in 0..12 {
        let target = match i % 4 {
            0 => play::WaypointTarget::Empty,
            1 => play::WaypointTarget::Block(g.pos()),
            2 => play::WaypointTarget::Chunk([g.below(4000) - 2000, g.below(4000) - 2000]),
            _ => play::WaypointTarget::Azimuth(g.f()),
        };
        let id = if g.b() { play::WaypointId::Uuid(g.u()) } else { play::WaypointId::Name(g.s()) };
        c!(d, TrackedWaypoint play::TrackedWaypoint { operation: i / 4, id: id, style: Identifier::parse(&g.id()).unwrap(), color: g.b().then(|| -16_777_216 | g.below(1 << 24)), target: target });
    }
    // Each filter kind with and without a signature, registered and inline chat types.
    for i in 0..12 {
        let kind = i % 3;
        let last_seen = (0..i % 4).map(|k| packed(g, k == 2)).collect();
        let chat_type = bound(g, i);
        h!(d, PlayerChat play::PlayerChat {
            global_index: g.n(), sender: g.u(), index: g.n(), signature: (i < 6).then(|| signature(g)), content: g.s(), timestamp: g.l(), salt: g.l(), last_seen: last_seen,
            unsigned_content: g.b().then(|| g.t()), filter: (kind, if kind == 2 { vec![g.l(), g.l()] } else { vec![] }), chat_type: chat_type
        }, |p, r| {
            p.global_index.put(r); p.sender.put(r); p.index.put(r); p.signature.put(r); p.content.put(r); p.timestamp.put(r); p.salt.put(r); r.ints.push(p.last_seen.len() as i64); p.last_seen.iter().for_each(|s| put_packed(s, r));
            p.unsigned_content.put(r); p.filter.0.put(r); if p.filter.0 == 2 { p.filter.1.put(r) } p.chat_type.put(r);
        });
    }
    // Each of the eight actions alone, all of them (both sides of the options), then the usual join.
    for i in 0..12 {
        let actions: u8 = if i < 8 { 1 << i } else if i < 11 { 255 } else { 0b0111_1101 };
        let has = |bit: u8| actions & bit != 0;
        let entries = (0..1 + i % 3).map(|k| play::PlayerInfo {
            uuid: g.u(), name: has(1).then(|| "Steve".into()), properties: if has(1) && k == 0 { properties(g) } else { vec![] },
            chat_session: (has(2) && (i + k) % 2 == 1).then(|| (g.u(), g.l(), g.bytes(20), g.bytes(30))),
            game_mode: has(4).then(|| g.below(4)), listed: has(8).then(|| g.b()), latency: has(16).then(|| g.n()),
            display_name: has(32).then(|| ((i + k) % 2 == 1).then(|| g.t())), list_order: has(64).then(|| g.i()), show_hat: has(128).then(|| g.b()),
        }).collect();
        h!(d, PlayerInfoUpdate play::PlayerInfoUpdate { actions, entries }, |p, r| {
            r.ints.extend([i64::from(p.actions), p.entries.len() as i64]);
            for e in &p.entries {
                e.uuid.put(r);
                if let Some(n) = &e.name { n.put(r); e.properties.put(r) }
                if p.actions & 2 != 0 { e.chat_session.put(r) }
                if let Some(v) = e.game_mode { v.put(r) }
                if let Some(v) = e.listed { v.put(r) }
                if let Some(v) = e.latency { v.put(r) }
                if let Some(v) = &e.display_name { v.put(r) }
                if let Some(v) = e.list_order { v.put(r) }
                if let Some(v) = e.show_hat { v.put(r) }
            }
        });
    }
    for p in &list {
        c!(d, LevelParticles play::LevelParticles {
            particle: p.clone(), override_limiter: g.b(), always_show: g.b(), pos: g.v(), dist: [g.f(), g.f(), g.f()], max_speed: [g.f(), g.f(), g.f()], count: g.i(), randomization: g.below(3)
        });
    }
    for kind in 0..=ser::DYE_COLOR {
        let [a, b] = values(g, kind, &list);
        h!(d, SetEntityData play::SetEntityData { id: g.n(), values: vec![(g.below(8) as u8, kind, a), (8 + g.below(20) as u8, kind, b)] }, |p, r| {
            p.id.put(r);
            r.ints.push(p.values.len() as i64);
            for (index, kind, value) in &p.values { r.ints.push(i64::from(*index)); kind.put(r); value.put(r) }
        });
    }
    let mut slot = 0;
    for kind in 0..10 {
        let shown = recipe(g, kind % 5, slot);
        slot += 5;
        c!(d, PlaceGhostRecipe recipes::PlaceGhostRecipe { container: g.below(100), display: shown });
        let entries = (0..1 + kind % 2).map(|k| recipes::RecipeBookEntry {
            id: g.n(), display: recipe(g, (kind + k) % 5, slot + k), group: g.below(5), category: g.below(13),
            requirements: g.b().then(|| g.many(3, holders)), flags: g.below(4) as i8,
        }).collect();
        c!(d, RecipeBookAdd recipes::RecipeBookAdd { entries: entries, replace: g.b() });
    }
    // Types with properties, four forms of each, six to a tree; then all others, sixteen to a tree.
    let (mut with, mut without) = (Vec::new(), Vec::new());
    for variant in 0..4 {
        for (id, name) in play::ARGUMENT_TYPES.iter().enumerate() {
            match argument(g, name, variant) {
                Some(bytes) => with.push((id as i32, bytes)),
                None if variant == 0 => without.push((id as i32, vec![])),
                None => {}
            }
        }
    }
    for tree in with.chunks(6) { commands(d, g, tree.to_vec()) }
    for tree in without.chunks(16) { commands(d, g, tree.to_vec()) }
    println!("play_packets2: {} packets: {:?}", out.seen.len(), out.seen);
    out.out.save(dir, "play_packets2.bin", RECORD);
}
/// Packed signatures: the index, or -1 and the bytes' number.
fn put_packed((index, full): &(i32, Option<Vec<u8>>), r: &mut Row) {
    index.put(r);
    if let Some(b) = full { b.put(r) }
}
