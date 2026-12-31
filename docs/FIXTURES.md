# Fixtures

`tools/oracle` links Horizon's own crates and writes `test/fixtures/*.bin`. Little-endian, fixed-size records, no header. Record count = file size / record size.

| File | Record |
|---|---|
| rng_xoro.bin, rng_legacy.bin | 264 bytes: i64 seed; then, each from a freshly seeded generator: i64[8] long; i32[8] bound with bounds 1,2,3,7,10,100,256,1000003; f32[8] float; f64[8] double; f64[8] gaussian |
| rng_at.bin | 32: i64 seed; i32 x,y,z,0; i64 = Xoroshiro(seed).fork_positional().at(x,y,z).next_long() |
| rng_hash.bin | 48: i64 seed; char name[24]; i64[2] = first two longs of fork_positional().from_hash_of(name) |
| rng_decoration.bin | 56: i64 seed; i32 x,z; i64 deco = set_decoration_seed(seed,x,z); then after set_feature_seed(deco,3,9): i32[4] bound(16,16,5,100); f32 float; u32 0; f64 double |
| sine_table.bin | f32[65536] |
| trig.bin | 16: f64 angle; f32 sin; f32 cos |
| floor.bin | 16: f64; i32 floor; i32 0 |
| look.bin | 32: f32 pitch, yaw; f64[3] |
| input_vector.bin | 56: f64[3] input; f32 speed, yaw; f64[3] out |
| perlin.bin | 40: i64 seed (table from Xoroshiro(seed)); f64 x,y,z; f32 get3(x,y,z); f32 get2(x,z). Sorted by seed |
| simplex.bin | 32: i64 seed; f64 x,y; f64 get2_f64. Sorted by seed |
| normal.bin | 48: i64 seed; u32 config, 0; f64 x,y,z; f32 get3; f32 get2(x,z). Configs (base octave, amplitudes): 0: -9 [1,1,2,2,2,1,1,1,1]; 1: -7 [1,1,1,1]; 2: -3 [1]; 3: -8 [1,0,0,1]; 4: -6 [1,1] |
| clip.bin | 128: f64[6] box; f64[3] start; f64[3] end; i64 hit; f64[3] point |
| traverse.bin | 440: f64[3] start; f64[3] end; i32 count, 0; i32[32][3] blocks |
| collide.bin | 1280: f64[6] box; f64[3] move; i32 on_ground, n; f64[24][6] boxes; f64[3] plain; f64[3] step. Boxes are unit cubes or half slabs |
| sample.nbt | uncompressed NBT with one tag of each kind |
