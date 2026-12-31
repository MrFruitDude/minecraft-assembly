# Oracle request: worldgen

For `density.s`, `climate.s`, `vterrain.s`, `surface.s`, `carver.s`. All files go to `build/fixtures2/` (they derive from the player's data, never commit them). Little-endian, no header, fixed-size records, every pad byte 0. Floats are written as raw bits.

Priority: files 1 to 5 first (they unblock density), then 6 and 7 (blocks, biomes), then the rest. Partial delivery helps: write each file as soon as it works.

## Needs data that is not in the jar
`data/minecraft/worldgen/multi_noise_biome_source_parameter_list/*.json` only names a preset. The table itself comes from Mojang's data generator (`reports/biome_parameters/minecraft/{overworld,nether}.json`), which Horizon reads as `worldgen/biome_parameters/<name>.json` (`generator/data.rs`, `GeneratorData::load_with`). **To the pack agent as well:** please put both reports into the pack's JSON section as `reports/biome_parameters/overworld` and `reports/biome_parameters/nether`, unchanged. `climate.s` reads them with `_json_file`. Without them there are no overworld or nether biomes, so no surface or carver output either; density and the noise stage do not need them.

## Setup
- Follow `crates/horizon-world/examples/probe/material_stage_fixture.rs`, `fixture()`: it builds everything below from public functions only and runs the stages one after the other. `examples/density_router_bench.rs` shows the density-only part.
- Compile router and aquifer config into the **same** `DensityCompiler` (`new_seeded(graph, seed, legacy)`), as both do. Shared caches depend on it.
- No structures (`OverworldGenerator::without_structures`; for the nether and end `for_world(.., structures: false)`), no blender, no beardifier.
- `dim`: 0 overworld, 1 nether, 2 end (noise settings `minecraft:overworld`, `minecraft:nether`, `minecraft:end`).
- `SEEDS` = 0, 1, 1234, -99.
- `CHUNKS` (x, z), 20 of them: (0,0) (1,0) (0,1) (-1,-1) (7,-13) (-40,25) (100,100) (-128,64) (312,-7) (-512,-512) (1000,2000) (-1875,1250) (62,-310) (625,625) (-2500,40) (3,-900) (5000,-5000) (-31250,31250) (-8,8) (200,-200).
- Overworld: all seeds and chunks. Nether and end: all seeds, the first 6 chunks plus (100,100).
- "Fresh context" = a new `SamplerContext::cached()` for that one record. This matters: a scalar read after a volume read can return the volume's bits.

- Two heights exist outside the overworld. `min_y`/`height` of the **noise settings** (nether, end: 0/128) apply to files 1, 2, 3, 5 and to stages 0 to 2 of file 6 and file 10. `min_y`/`height` of the **dimension type** (nether, end: 0/256) apply to files 7, 12, 13 and stage 3 of file 6. The record always says which one it used.

## Points
`mix(n)`: `n *= 0x9E3779B97F4A7C15; n ^= n >> 32; n *= 0xD6E8FEB86659FD93; n ^= n >> 32` (u64, wrapping). Point `i` of a list: `x = (mix(3i) % 40001) - 20000`, `z = (mix(3i+1) % 40001) - 20000`, `y = min_y + mix(3i+2) % height`, except that every point with `i % 4 == 0` has x and z rounded down to a multiple of 4 and y to a multiple of 8.

## 1. `wg_scalar.bin`, 32 bytes
i64 seed; u16 dim; u16 field; i32 x, y, z; f32 value; u32 0.
`sampler.sample_value(fresh context, [x,y,z])`. Fields 0..7 = `RouterField` in the order temperature, vegetation, continents, erosion, depth, ridges, chunk_surface_level, final_density; 8..13 = `AquiferField::ALL` in its order (overworld only). 64 points each. Order: seed, dim, field, point.

## 2. `wg_volume.bin`, 16448 bytes
i64 seed; u16 dim; u16 field; u32 shape; i32 sizes[3]; i32 min[3]; i32 steps[3]; i32 count; i32 0[2]; f32 values[4096] (first `count` valid, in the volume's own order, the rest 0).
`sampler.sample_volume(fresh context, buffer, DensityVolume::new(sizes, min, steps))`, same fields. For chunks (0,0), (7,-13), (-1875,1250), bx = 16*cx, bz = 16*cz:

| shape | sizes | min | steps |
|---|---|---|---|
| 0 | 5, height/8+1, 5 | bx, min_y, bz | 4, 8, 4 |
| 1 | 4, height/4, 4 | bx, min_y, bz | 4, 4, 4 |
| 2 | 16, 16, 16 | bx, 48, bz | 1, 1, 1 |
| 3 | 3, 5, 2 | bx+1, 3, bz-2 | 7, 3, 5 |
| 4 | 9, 7, 6 | bx-3, 5, bz+1 | 1, 1, 1 |
| 5 | 1, 24, 1 | bx+5, 0, bz+9 | 1, 1, 1 |

## 3. `wg_named.bin`, 2232 bytes
char name[80]; i64 seed; i32 sizes[3] = 3, 6, 3; i32 min[3] = 16, 40, -32; i32 steps[3] = 4, 8, 4; i32 legacy; f32 volume[54]; f32 dense[343]; i32 0; 32 times { i32 x, y, z; f32 value }.
Every entry of `worldgen/density_function` by its registry name, compiled alone (`get_sampler` of a reference to it), seeds 0 and -99, `legacy` = 1 for names under `minecraft:nether/` and `minecraft:end/`, else 0. `volume` uses the volume in the record; `dense` uses sizes 7,7,7, min 13,61,-5, steps 1,1,1; the 32 scalars use the point list with min_y -64, height 384. A fresh context for each of `volume`, `dense` and every scalar. This finds the one node that is wrong.

## 4. `wg_noise.bin`, 560 bytes
char name[64]; i64 seed; i32 mode; i32 0; f32 point[8] = `get3` at points 0..7 times 0.37 (f64 multiply per axis); f32 range[2] = `NormalNoise::range()`; f32 pad[2]; f32 volume[108] = zeros, then `add_to_volume(sizes 3,12,3, min -7,-20,9, steps 1,1,1, xz_scale 0.7, y_scale 1.3, amplitude 1.0)`.
Every entry of `worldgen/noise`, seeds 0 and -99. `mode` 0: `definition.create(XoroshiroRandom::new(seed).fork_positional().from_hash_of(name))`. `mode` 1: the same from `LegacyRandom::new(seed)`. `mode` 2: `create_for_legacy_nether_biome(LegacyRandom::new(seed))`, for `minecraft:nether/temperature` and `minecraft:nether/vegetation` only.

## 5. `wg_final.bin`, 393248 bytes
i64 seed; i32 dim, cx, cz, height, min_y, 0; f32 density[98304] (first 256*height valid).
`final_density.sample_volume(fresh context, [16,height,16] at (16cx, min_y, 16cz), steps 1)`, the exact `sample_volume`, not `sample_terrain`. Seeds and chunks as above. About 47 MB.

## 6. `wg_blocks.bin`, 196640 bytes, and `wg_states.bin`, 128 bytes
i64 seed; i32 dim, cx, cz, stage, min_y, height; u16 state[98304], index `(y - min_y)*256 + (z&15)*16 + (x&15)` (first 256*height valid). `state` is an index into `wg_states.bin`, whose records are char name[128], such as `minecraft:oak_log[axis=x]`: all properties in the registry's order, only states that occur.
Stages:
- 0: after `fill_noise` with the real aquifer
- 1: then `build_surface`
- 2: then `carving_mask` + `apply_carving_mask` (same aquifer object, same context)
- 3: `OverworldGenerator::without_structures(..).worker().generate_proto(..)`, the fused path. This one is the truth. If 2 and 3 differ anywhere, say so in your report with one position.

If the biome reports are still missing, deliver stage 0 alone.

## 7. `wg_biomes.bin`, 3104 bytes, and `wg_biome_names.bin`, 64 bytes
i64 seed; i32 dim, cx, cz, min_y, height, 0; u16 biome[1536], index `(qy*4 + (z&3))*4 + (x&3)` with quart coordinates and qy from the bottom. `biome` is an index into `wg_biome_names.bin` (char name[64]). From `prepare_volume` + `sample_prepared` over the chunk's quarts, a fresh context and a fresh resolver per chunk, in the order `BiomeChunk::fill` asks for them (section by section, then x, y, z), as `biome_neighborhood` does: the climate search keeps its previous result, which can decide ties. Quarts above `height` are 0.

## 8. `wg_climate.bin`, 80 bytes
i64 seed; i32 dim; i32 biome; i32 quart[3]; i32 0; i64 target[6] (temperature, humidity, continentalness, erosion, depth, weirdness). Scalar path: `ClimateSampler::sample` and `resolver.sample`, a fresh context and a fresh resolver per record, 256 points (point list, coordinates >> 2). Overworld and nether.

## 9. `wg_zoom.bin`, 48 bytes
i64 seed; i64 obfuscated; i32 block[3]; i32 quart[3]; i64 0. `BiomeZoom::new(obfuscate_seed(seed))`, the quart it picks for a block, 512 points per seed.

## 10. `wg_mask.bin`, 12320 bytes
i64 seed; i32 dim, cx, cz, min_y, height, count; u8 mask[12288]: bit `i & 7` of byte `i >> 3`, `i` as in file 6. The mask from `carving_mask(pos, generation, false, ..)`; `count` = bits set. Overworld and nether.

## 11. `wg_surface.bin`, 40 bytes
i64 seed; i32 x, z; i32 depth = `MaterialSurface::surface_depth`; i32 preliminary = chunk_surface_level at (x, 0, z), scalar, fresh context, as i32 bits of the f32; f64 secondary = `surface_secondary`; u32 band = index into `wg_states.bin` of `band([x, 80, z])`; u32 0. Overworld, 256 points per seed.

## 12. `wg_heights.bin`, 2080 bytes
i64 seed; i32 dim, cx, cz, 0; i32 0[2]; i16 world_surface[256], ocean_floor[256], motion_blocking[256], motion_blocking_no_leaves[256], index z*16+x, the first free y. From the stage 3 chunk.

## 13. `wg_post.bin`, 16416 bytes
i64 seed; i32 dim, cx, cz, count; i32 0[2]; u32 pos[4096]: the stage 3 chunk's `postprocessing()` marks as index `i` from file 6, ascending, first `count` valid.

## 14. More chunks for file 6 (stages 0 and 3), 7, 10, 12 and 13
The twenty chunks above miss most rare terrain. A scan with the assembly version (`test/t_wgscan.s`) found it here. Please append these to the same files, same record layout, after the existing records:

| dim | seed | chunk | what is there |
|---|---|---|---|
| 0 | -99 | 633, 633 | copper vein, granite |
| 0 | -99 | -2532, 2743 | iron vein, tuff |
| 0 | 1 | 1899, 1899 | badlands, terracotta bands, red sand |
| 0 | 1 | -2110, -2954 | eroded badlands (pillars) |
| 0 | 1 | -2954, -2110 | frozen ocean, icebergs |
| 0 | 0 | -2321, -1899 | deep frozen ocean |
| 0 | 0 | -2110, -2743 | much lava |
| 0 | 1234 | -1899, -633 | sulfur caves |
| 0 | 0 | -20, -6 | a canyon starts here |
| 1 | 1234 | -2954, -211 | basalt deltas |
| 1 | -99 | -1688, -1266 | crimson forest |
| 2 | 0 | 1, 0 | main end island |
