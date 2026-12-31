//! `oracle dump <dir>` writes the fixtures described in docs/FIXTURES.md.
//! `oracle region <r.x.z.mca>` reads a region file our assembly wrote, with Horizon's own reader.
use horizon_core::geometry::{Aabb, Vec3, VoxelShape, resolve_shape_movement, resolve_step_movement, traverse_blocks, trig};
use horizon_core::nbt::{Limits, NamedTag, Tag, write_named};
use horizon_core::noise::{Noise, NormalNoise, PerlinNoise, SimplexNoise};
use horizon_core::position::{BlockPos, ChunkPos};
use horizon_core::random::{LegacyRandom, PositionalRandom, RandomSource, WorldgenRandom, XoroshiroRandom};
use std::path::Path;

#[derive(Default)]
struct Out(Vec<u8>);
impl Out {
    fn u32(&mut self, v: u32) { self.0.extend(v.to_le_bytes()) }
    fn i32(&mut self, v: i32) { self.0.extend(v.to_le_bytes()) }
    fn i64(&mut self, v: i64) { self.0.extend(v.to_le_bytes()) }
    fn f32(&mut self, v: f32) { self.0.extend(v.to_le_bytes()) }
    fn f64(&mut self, v: f64) { self.0.extend(v.to_le_bytes()) }
    fn v3(&mut self, v: Vec3) { self.f64(v.x); self.f64(v.y); self.f64(v.z) }
    fn bb(&mut self, b: Aabb) { self.v3(b.min_position()); self.v3(b.max_position()) }
    fn save(self, dir: &Path, name: &str) {
        std::fs::write(dir.join(name), &self.0).unwrap();
        println!("{name}: {} bytes", self.0.len());
    }
}

const SEEDS: [i64; 16] = [0, 1, -1, 42, 12345, -98765, 1 << 40, i64::MIN, i64::MAX, 2151901553968352745,
    8091867987493326313, 7, 1234567890123, -55555555555, 99, 31337];
const BOUNDS: [i32; 8] = [1, 2, 3, 7, 10, 100, 256, 1_000_003];

fn stream<R: RandomSource>(o: &mut Out, make: impl Fn(i64) -> R) {
    for s in SEEDS {
        o.i64(s);
        let mut r = make(s);
        for _ in 0..8 { o.i64(r.next_long()) }
        let mut r = make(s);
        for b in BOUNDS { o.i32(r.next_int_bound(b).unwrap()) }
        let mut r = make(s);
        for _ in 0..8 { o.f32(r.next_float()) }
        let mut r = make(s);
        for _ in 0..8 { o.f64(r.next_double()) }
        let mut r = make(s);
        for _ in 0..8 { o.f64(r.next_gaussian()) }
    }
}

fn span(r: &mut XoroshiroRandom, half: f64) -> f64 { (r.next_double() * 2.0 - 1.0) * half }
fn vec(r: &mut XoroshiroRandom, half: f64) -> Vec3 { Vec3::new(span(r, half), span(r, half), span(r, half)) }

fn dump(dir: &Path) {
    let mut o = Out::default(); stream(&mut o, XoroshiroRandom::new); o.save(dir, "rng_xoro.bin");
    let mut o = Out::default(); stream(&mut o, LegacyRandom::new); o.save(dir, "rng_legacy.bin");

    let mut r = XoroshiroRandom::new(777);
    let mut o = Out::default();
    for i in 0..512 {
        let seed = SEEDS[i % 16];
        let (x, y, z) = (r.next_int() >> 6, r.next_int() >> 20, r.next_int() >> 6);
        o.i64(seed); o.i32(x); o.i32(y); o.i32(z); o.i32(0);
        o.i64(XoroshiroRandom::new(seed).fork_positional().at(BlockPos::new(x, y, z)).next_long());
    }
    o.save(dir, "rng_at.bin");

    let mut o = Out::default();
    for name in ["octave_-7", "octave_0", "octave_-10", "minecraft:terrain", "a", "minecraft:cave_layer"] {
        for seed in SEEDS {
            let mut n = [0u8; 24]; n[..name.len()].copy_from_slice(name.as_bytes());
            o.i64(seed); o.0.extend(n);
            let mut c = XoroshiroRandom::new(seed).fork_positional().from_hash_of(name);
            o.i64(c.next_long()); o.i64(c.next_long());
        }
    }
    o.save(dir, "rng_hash.bin");

    let mut o = Out::default();
    for i in 0..512 {
        let seed = SEEDS[i % 16];
        let (x, z) = ((r.next_int() >> 12) * 16, (r.next_int() >> 12) * 16);
        let mut w = WorldgenRandom::new(XoroshiroRandom::new(0));
        let deco = w.set_decoration_seed(seed, x, z);
        o.i64(seed); o.i32(x); o.i32(z); o.i64(deco);
        w.set_feature_seed(deco, 3, 9);
        for b in [16, 16, 5, 100] { o.i32(w.next_int_bound(b).unwrap()) }
        o.f32(w.next_float()); o.u32(0); o.f64(w.next_double());
    }
    o.save(dir, "rng_decoration.bin");

    let mut o = Out::default();
    for v in trig::sine_table() { o.f32(*v) }
    o.save(dir, "sine_table.bin");
    let mut o = Out::default();
    for i in 0..4096 {
        let a = match i { 0 => 0.0, 1 => -0.0, 2 => std::f64::consts::PI, 3 => -std::f64::consts::FRAC_PI_2, _ => span(&mut r, 1000.0) };
        o.f64(a); o.f32(trig::sin(a)); o.f32(trig::cos(a));
    }
    o.save(dir, "trig.bin");
    let mut o = Out::default();
    for i in 0..2048 {
        let v = match i { 0 => 0.0, 1 => -0.0, 2 => -1.0, 3 => 1e300, 4 => -1e300, 5 => f64::NAN, 6 => -0.5, 7 => 2147483647.5, _ => span(&mut r, 40000.0) };
        o.f64(v); o.i32(horizon_core::jmath::floor_i32(v)); o.i32(0);
    }
    o.save(dir, "floor.bin");
    let mut o = Out::default();
    for _ in 0..1024 {
        let (p, y) = (span(&mut r, 90.0) as f32, span(&mut r, 720.0) as f32);
        o.f32(p); o.f32(y); o.v3(Vec3::direction_from_rotation(p, y));
    }
    o.save(dir, "look.bin");

    let mut o = Out::default();
    let mut s2 = Out::default();
    for seed in [0i64, 42, -98765, 1 << 40] {
        let n = PerlinNoise::new(&mut XoroshiroRandom::new(seed));
        for i in 0..2048 {
            let half = if i % 8 == 0 { 5.0e7 } else { 3000.0 };
            let mut p = vec(&mut r, half);
            if i % 4 == 1 { p.y = 0.0 }
            if i % 16 == 3 { p = Vec3::new(p.x.floor(), p.y.floor(), p.z.floor()) }
            o.i64(seed); o.v3(p); o.f32(n.get3(p.x, p.y, p.z)); o.f32(n.get2(p.x, p.z));
        }
        let n = SimplexNoise::new(&mut XoroshiroRandom::new(seed));
        for _ in 0..1024 {
            let p = vec(&mut r, 3000.0);
            s2.i64(seed); s2.f64(p.x); s2.f64(p.z); s2.f64(n.get2_f64(p.x, p.z));
        }
    }
    o.save(dir, "perlin.bin"); s2.save(dir, "simplex.bin");

    let mut o = Out::default();
    let cfgs: [(i32, &[f64]); 5] = [
        (-9, &[1.0, 1.0, 2.0, 2.0, 2.0, 1.0, 1.0, 1.0, 1.0]),
        (-7, &[1.0, 1.0, 1.0, 1.0]),
        (-3, &[1.0]),
        (-8, &[1.0, 0.0, 0.0, 1.0]),
        (-6, &[1.0, 1.0]),
    ];
    for (id, (base, amps)) in cfgs.iter().enumerate() {
        for seed in [0i64, 42, -98765] {
            let n = NormalNoise::create_parity(*base, amps).unwrap();
            let s = n.create(&mut XoroshiroRandom::new(seed)).unwrap();
            for i in 0..512 {
                let mut p = vec(&mut r, 20000.0);
                if i % 4 == 1 { p.y = 0.0 }
                o.i64(seed); o.u32(id as u32); o.u32(0); o.v3(p);
                o.f32(s.get3(p.x, p.y, p.z)); o.f32(s.get2(p.x, p.z));
            }
        }
    }
    o.save(dir, "normal.bin");

    // Rays through a box, and the order in which a ray visits blocks.
    let mut o = Out::default();
    for _ in 0..2048 {
        let (a, b) = (vec(&mut r, 2.0), vec(&mut r, 2.0));
        let bb = Aabb::new(a, b);
        let (s, e) = (vec(&mut r, 4.0), vec(&mut r, 4.0));
        let hit = bb.clip(s, e);
        o.bb(bb); o.v3(s); o.v3(e); o.i64(hit.is_some() as i64); o.v3(hit.unwrap_or(Vec3::ZERO));
    }
    o.save(dir, "clip.bin");
    let mut o = Out::default();
    for i in 0..1024 {
        let s = vec(&mut r, 100.0);
        let mut e = s.add_vector(vec(&mut r, 6.0));
        if i % 8 == 0 { e.x = s.x }
        if i % 8 == 1 { e = Vec3::new(s.x, e.y, s.z) }
        let mut seen = Vec::new();
        let _ = traverse_blocks(s, e, 1000, |p| { seen.push(p); None::<()> });
        assert!(seen.len() <= 32);
        o.v3(s); o.v3(e); o.i32(seen.len() as i32); o.i32(0);
        seen.resize(32, BlockPos::new(0, 0, 0));
        for p in seen { o.i32(p.x); o.i32(p.y); o.i32(p.z) }
    }
    o.save(dir, "traverse.bin");

    // Player-sized box against up to 24 full blocks near its feet: plain and with 0.6 step-up.
    let mut o = Out::default();
    for i in 0..4096 {
        let at = Vec3::new(8.0 + span(&mut r, 1.0), 64.0 + if i % 2 == 0 { 0.0 } else { r.next_double() * 0.6 }, 8.0 + span(&mut r, 1.0));
        let bb = Aabb::new(Vec3::new(at.x - 0.3, at.y, at.z - 0.3), Vec3::new(at.x + 0.3, at.y + 1.8, at.z + 0.3));
        let mv = Vec3::new(span(&mut r, 0.9), if i % 5 == 0 { 0.0 } else { span(&mut r, 0.9) }, span(&mut r, 0.9));
        let ground = i % 3 != 0;
        let mut cells = Vec::new();
        for _ in 0..24 {
            let c = [6 + r.next_int_bound(5).unwrap(), 62 + r.next_int_bound(5).unwrap(), 6 + r.next_int_bound(5).unwrap()];
            // Every third cell is a bottom slab, so step-up has something to climb.
            let h = if r.next_int_bound(3).unwrap() == 0 { 0.5 } else { 1.0 };
            let b = Aabb::new(Vec3::new(c[0] as f64, c[1] as f64, c[2] as f64), Vec3::new(c[0] as f64 + 1.0, c[1] as f64 + h, c[2] as f64 + 1.0));
            if !b.intersects(bb) && !cells.iter().any(|(d, _)| *d == c) { cells.push((c, b)) }
        }
        cells.sort_by_key(|(c, _)| (c[1], c[2], c[0]));
        let shapes: Vec<VoxelShape> = cells.iter().map(|(c, b)| {
            let h = b.max_position().y - c[1] as f64;
            VoxelShape::from_grid([vec![0.0, 1.0], vec![0.0, h], vec![0.0, 1.0]], &[true]).unwrap()
                .moved(Vec3::new(c[0] as f64, c[1] as f64, c[2] as f64))
        }).collect();
        let all: Vec<&VoxelShape> = shapes.iter().collect();
        let plain = resolve_shape_movement(mv, bb, &all);
        let step = resolve_step_movement(mv, bb, 0.6, ground, |b| {
            // Vanilla collects blocks whose box intersects the query, grown by the collision epsilon.
            cells.iter().zip(&shapes).filter(|((_, c), _)| c.intersects(b)).map(|(_, s)| s).collect()
        });
        o.bb(bb); o.v3(mv); o.i32(ground as i32); o.i32(cells.len() as i32);
        for k in 0..24 { o.bb(cells.get(k).map_or(Aabb::new(Vec3::ZERO, Vec3::ZERO), |c| c.1)) }
        o.v3(plain); o.v3(step);
    }
    o.save(dir, "collide.bin");

    let mut o = Out::default();
    for i in 0..2048 {
        let input = if i % 7 == 0 { Vec3::ZERO } else { Vec3::new([-0.98f32, 0.0, 0.98][i % 3] as f64, 0.0, [0.98f32, 0.0, -0.98, 0.294][i % 4] as f64) };
        let (speed, yaw) = ((r.next_double() * 0.2) as f32, span(&mut r, 720.0) as f32);
        o.v3(input); o.f32(speed); o.f32(yaw);
        o.v3(horizon_world::living_air::input_vector(input, speed, yaw));
    }
    o.save(dir, "input_vector.bin");

    let tag = Tag::compound([
        ("DataVersion", Tag::Int(4321)), ("b", Tag::Byte(-5)), ("s", Tag::Short(-1234)), ("l", Tag::Long(i64::MIN + 9)),
        ("f", Tag::Float(1.5f32.to_bits())), ("d", Tag::Double((-2.25f64).to_bits())),
        ("name", Tag::String("minecraft:stone".into())),
        ("bytes", Tag::ByteArray((0..=255).collect())), ("ints", Tag::IntArray(vec![1, -2, 3])),
        ("longs", Tag::LongArray(vec![1, -2, i64::MAX])),
        ("list", Tag::List((0..4).map(|i| Tag::compound([("Y", Tag::Byte(i)), ("n", Tag::Int(i as i32 * 1000))])).collect())),
        ("empty", Tag::List(vec![])),
    ]);
    std::fs::write(dir.join("sample.nbt"), write_named(&NamedTag { name: "".into(), tag }, Limits::chunks()).unwrap()).unwrap();
}

fn region(path: &str) {
    let mut file = horizon_world::region::RegionFile::open(path).expect("Horizon opens the region");
    let list: Vec<(ChunkPos, u32)> = file.chunks().collect();
    println!("chunks {}", list.len());
    for (pos, _) in list {
        let nbt = file.read_nbt(pos).expect("chunk reads").expect("chunk present");
        let chunk = horizon_world::chunk::ChunkData::new(nbt).expect("chunk parses");
        assert_eq!((chunk.position().x, chunk.position().z), (pos.x, pos.z));
        let mut hash = 0xcbf29ce484222325u64;
        let mut solid = 0;
        for y in -64..320 { for z in 0..16 { for x in 0..16 {
            let b = chunk.block(BlockPos::new(pos.x * 16 + x, y, pos.z * 16 + z)).expect("block reads");
            let name = b.map_or("minecraft:air".to_string(), |b| b.name);
            if name != "minecraft:air" { solid += 1 }
            for c in name.bytes().chain([0]) { hash = (hash ^ c as u64).wrapping_mul(0x100000001b3) }
        }}}
        println!("chunk {} {} solid {solid} names {hash:016x}", pos.x, pos.z);
    }
}

fn main() {
    let a: Vec<String> = std::env::args().collect();
    match a.get(1).map(String::as_str) {
        Some("dump") => dump(Path::new(&a[2])),
        Some("region") => region(&a[2]),
        _ => { eprintln!("usage: oracle dump <dir> | region <file.mca>"); std::process::exit(2) }
    }
}
