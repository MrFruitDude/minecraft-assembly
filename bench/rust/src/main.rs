//! The Rust side of bench/micro.s: same inputs, same calls, same sums, with Horizon's horizon-core.
//! `micro NAME ROUNDS WARM_MS` from the project folder. Keep the numbers equal to the table in micro.s.
use horizon_core::geometry::{Aabb, Vec3, VoxelShape, resolve_shape_movement, traverse_blocks};
use horizon_core::noise::{Noise, NormalNoise, PerlinNoise};
use horizon_core::position::BlockPos;
use horizon_core::random::{RandomSource, XoroshiroRandom};
use std::hint::black_box;
use std::time::Instant;

const SEED: i64 = 42;

struct Rec<'a>(&'a [u8]);
impl Rec<'_> {
    fn i32(&self, at: usize) -> i32 { i32::from_le_bytes(self.0[at..at + 4].try_into().unwrap()) }
    fn u32(&self, at: usize) -> u32 { self.i32(at) as u32 }
    fn u64(&self, at: usize) -> u64 { u64::from_le_bytes(self.0[at..at + 8].try_into().unwrap()) }
    fn f64(&self, at: usize) -> f64 { f64::from_bits(self.u64(at)) }
    fn v3(&self, at: usize) -> Vec3 { Vec3::new(self.f64(at), self.f64(at + 8), self.f64(at + 16)) }
}
fn records<T>(name: &str, size: usize, skip: usize, count: usize, f: impl Fn(Rec) -> T) -> Vec<T> {
    let bytes = std::fs::read(format!("test/fixtures/{name}")).expect("fixture; run from the project folder");
    bytes.chunks_exact(size).skip(skip).take(count).map(|b| f(Rec(b))).collect()
}
fn bits(v: Vec3) -> u64 {
    v.x.to_bits().wrapping_add(v.y.to_bits()).wrapping_add(v.z.to_bits())
}
fn cell(p: BlockPos) -> u64 { (p.x as i64 + 3 * p.y as i64 + 5 * p.z as i64) as u64 }

struct Args { name: String, rounds: usize, warm_ms: u128 }

/// `pass` does `calls` calls and returns their sum; `state` makes a fresh state for every round.
fn run<S>(a: &Args, mismatches: usize, calls: u64, passes: u64, state: impl Fn() -> S, mut pass: impl FnMut(&mut S) -> u64) {
    println!("check {} {mismatches}", a.name);
    let mut round = || {
        let mut s = black_box(state());
        let mut sum = 0u64;
        let t = Instant::now();
        for _ in 0..passes { sum = sum.wrapping_add(black_box(pass(&mut s))) }
        (t.elapsed().as_nanos(), sum)
    };
    let t = Instant::now();
    loop {
        round();
        if t.elapsed().as_millis() >= a.warm_ms { break }
    }
    for _ in 0..a.rounds {
        let (ns, sum) = round();
        println!("round {} {ns} {} {sum:016x}", a.name, calls * passes);
    }
}

fn main() {
    let v: Vec<String> = std::env::args().collect();
    if v.len() != 4 { eprintln!("usage: micro NAME ROUNDS WARM_MS"); std::process::exit(2) }
    let a = Args { name: v[1].clone(), rounds: v[2].parse().unwrap(), warm_ms: v[3].parse().unwrap() };
    let rng = || XoroshiroRandom::new(SEED);
    match a.name.as_str() {
        "xoro_long" => {
            let want = records("rng_xoro.bin", 264, 3, 1, |r| std::array::from_fn::<u64, 8, _>(|i| r.u64(8 + i * 8)))[0];
            let mut r = rng();
            let bad = want.iter().filter(|w| r.next_long() as u64 != **w).count();
            run(&a, bad, 100_000, 1000, rng, |r| {
                let mut sum = 0u64;
                for _ in 0..100_000 { sum = sum.wrapping_add(r.next_long() as u64) }
                sum
            });
        }
        "xoro_gauss" => {
            let want = records("rng_xoro.bin", 264, 3, 1, |r| std::array::from_fn::<u64, 8, _>(|i| r.u64(200 + i * 8)))[0];
            let mut r = rng();
            let bad = want.iter().filter(|w| r.next_gaussian().to_bits() != **w).count();
            run(&a, bad, 100_000, 100, rng, |r| {
                let mut sum = 0u64;
                for _ in 0..100_000 { sum = sum.wrapping_add(r.next_gaussian().to_bits()) }
                sum
            });
        }
        "perlin_get3" => {
            let n = PerlinNoise::new(&mut rng());
            let want = records("perlin.bin", 40, 2048, 2048, |r| (r.v3(8), r.u32(32)));
            let bad = want.iter().filter(|(p, w)| n.get3(p.x, p.y, p.z).to_bits() != *w).count();
            let points: Vec<Vec3> = want.iter().map(|w| w.0).collect();
            run(&a, bad, 2048, 5000, || (), |_| {
                let mut sum = 0u64;
                for p in black_box(&points[..]) { sum = sum.wrapping_add(n.get3(p.x, p.y, p.z).to_bits() as u64) }
                sum
            });
        }
        "normal_get3" => {
            let n = NormalNoise::create_parity(-9, &[1.0, 1.0, 2.0, 2.0, 2.0, 1.0, 1.0, 1.0, 1.0]).unwrap().create(&mut rng()).unwrap();
            assert_eq!(n.layers().len(), 18);
            let want = records("normal.bin", 48, 512, 512, |r| (r.v3(16), r.u32(40)));
            let bad = want.iter().filter(|(p, w)| n.get3(p.x, p.y, p.z).to_bits() != *w).count();
            let points: Vec<Vec3> = want.iter().map(|w| w.0).collect();
            run(&a, bad, 512, 1000, || (), |_| {
                let mut sum = 0u64;
                for p in black_box(&points[..]) { sum = sum.wrapping_add(n.get3(p.x, p.y, p.z).to_bits() as u64) }
                sum
            });
        }
        "aabb_clip" => {
            let want = records("clip.bin", 128, 0, 2048, |r| {
                (Aabb::new(r.v3(0), r.v3(24)), r.v3(48), r.v3(72), (r.u64(96) != 0).then(|| bits(r.v3(104))))
            });
            let bad = want.iter().filter(|(b, s, e, w)| b.clip(*s, *e).map(bits) != *w).count();
            let input: Vec<(Aabb, Vec3, Vec3)> = want.iter().map(|w| (w.0, w.1, w.2)).collect();
            run(&a, bad, 2048, 5000, || (), |_| {
                let mut sum = 0u64;
                for (b, s, e) in black_box(&input[..]) { sum = sum.wrapping_add(b.clip(*s, *e).map_or(1, bits)) }
                sum
            });
        }
        "traverse" => {
            let want = records("traverse.bin", 440, 0, 1024, |r| {
                let cells = (0..r.i32(48) as usize).map(|i| cell(BlockPos::new(r.i32(56 + i * 12), r.i32(60 + i * 12), r.i32(64 + i * 12))));
                (r.v3(0), r.v3(24), cells.fold(0u64, u64::wrapping_add))
            });
            let ray = |s: Vec3, e: Vec3, sum: &mut u64| {
                let _ = traverse_blocks(s, e, usize::MAX, |p| { *sum = sum.wrapping_add(cell(p)); None::<()> });
            };
            let bad = want.iter().filter(|(s, e, w)| { let mut sum = 0; ray(*s, *e, &mut sum); sum != *w }).count();
            let input: Vec<(Vec3, Vec3)> = want.iter().map(|w| (w.0, w.1)).collect();
            run(&a, bad, 1024, 1000, || (), |_| {
                let mut sum = 0u64;
                for (s, e) in black_box(&input[..]) { ray(*s, *e, &mut sum) }
                sum
            });
        }
        "collide" => {
            // Shapes as the game makes them: the shared full cube or a half slab, moved to its block.
            let slab = VoxelShape::from_cube([1, 2, 1], &[true, false]).unwrap();
            let want = records("collide.bin", 1280, 0, 512, |r| {
                let shapes: Vec<VoxelShape> = (0..r.i32(76) as usize).map(|i| {
                    let (lo, hi) = (r.v3(80 + i * 48), r.v3(104 + i * 48));
                    if hi.y - lo.y == 1.0 { VoxelShape::block().moved(lo) } else { slab.moved(lo) }
                }).collect();
                (Aabb::new(r.v3(0), r.v3(24)), r.v3(48), shapes, bits(r.v3(1232)))
            });
            let input: Vec<(Aabb, Vec3, Vec<&VoxelShape>)> = want.iter().map(|w| (w.0, w.1, w.2.iter().collect())).collect();
            let bad = input.iter().zip(&want).filter(|((b, m, s), w)| bits(resolve_shape_movement(*m, *b, s)) != w.3).count();
            run(&a, bad, 512, 200, || (), |_| {
                let mut sum = 0u64;
                for (b, m, s) in black_box(&input[..]) { sum = sum.wrapping_add(bits(resolve_shape_movement(*m, *b, s))) }
                sum
            });
        }
        n => { eprintln!("no benchmark {n}"); std::process::exit(2) }
    }
}
