//! docs/oracle/features2.md: configured features called directly. So far only the shared arithmetic.
use crate::out::Out;
use horizon_core::jmath;

pub fn math(dir: &str) {
    let mut out = Out::default();
    let mut row = |f: u32, x: f64, y: f64| {
        out.u32(f);
        out.u32(0);
        out.f64(x);
        out.f64(y);
    };
    // Evenly spread, as f32 like the game's angles.
    let spread = |from: f64, to: f64, i: u32| f64::from((from + (to - from) * f64::from(i) / 2047.0) as f32);
    for (id, f) in [(0, jmath::sin as fn(f64) -> f64), (1, jmath::cos as fn(f64) -> f64)] {
        for (from, to) in [(-100.0, 100.0), (-7.0, 7.0)] {
            for i in 0..2048 {
                let x = spread(from, to, i);
                row(id, x, f(x));
            }
        }
    }
    for (id, e) in [(2, 4.0 / 3.0), (3, 2.0 / 3.0)] {
        for i in 0..2048u32 {
            let x = 0.001 + (2.0 - 0.001) * f64::from(i) / 2047.0;
            row(id, x, jmath::pow(x, e));
        }
    }
    out.save(dir, "f2_math.bin", 24);
}
