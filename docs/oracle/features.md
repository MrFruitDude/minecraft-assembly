# Oracle request: features core

For `decorate.s`, `feat_ore.s`, `feat_tree.s`. Files go to `build/fixtures2/` (derived from the player's data, never commit them). Little-endian, no header, pad bytes 0. Disk is short: only changed blocks, all files together under 40 MB. **Deliver in the order given, each file as soon as it works.** Files 1 to 3 already unblock most of the work.

Horizon's own examples to start from: `examples/deco_order_bench.rs`, `probe/feature_sort_fixture.rs`, `probe/feature_graph_fixture.rs`, `probe/feature_placement_fixture.rs`, `probe/decoration_region_fixture.rs`, `structure_blocks.rs`.
`dim`: 0 overworld, 1 nether, 2 end. States are indices into `fc_states.bin` (128 bytes: `minecraft:name[prop=value,...]`, as `wg_states.bin`).

## 1. `fc_order.bin`, 80 bytes
u16 dim; u16 step; u32 index; char name[72] (`minecraft:ore_coal_upper`). The sorted placed features of every step, for the three vanilla dimensions: exactly the list whose position goes into `set_feature_seed`.

## 2. `fc_math.bin`, 24 bytes
u32 fn; u32 0; f64 x; f64 result. fn 0 `geometry::trig::sin`, 1 `geometry::trig::cos` (2048 each, x spread over -7..7, and x = f64(f32 pi * f32(i)/f32(n)) for n = 1..64, i = 0..n); 2 `jmath::sin`, 3 `jmath::cos` (2048 each over -7..7); 4 `pow(x, 1.5)`, 5 `sqrt` as the fancy trunk placer uses them, or whatever it calls: say which.

## 3. `fc_solo.bin`, variable: one placed feature alone on real terrain
Real terrain of the generator **without structures** (`generate_structures` false), 3x3 chunks at the terrain stage. For a chosen chunk take every placed feature that its decoration would select (biomes of the 3x3). For each of them: fresh terrain (or undo the previous changes), `random.set_feature_seed(decoration_seed, index, step)`, place it exactly as `decorate` does (with the biome check), nothing else before it.
- 48 bytes: i64 seed; i64 next (`next_long` of the same random right after); u16 dim; u16 step; u32 index; i32 cx, cz; u32 result (0, 1, 2 = error); u32 blocks; u32 effects; u32 0.
- `blocks` times 12 bytes: i32 x; i16 y; u16 state; i32 z: every block that differs from the terrain, sorted by y, z, x.
- `effects` times 32 bytes as in `docs/oracle/features2.md`: u16 kind; u16 0; i32 x, y, z; i64 a; i64 b. Kinds 1, 2, 3 as there, others may be left out (say so).

Chunks: per dim and seed (0, 1234, -99) walk outwards from (0,0) in rings and take a chunk when its centre biome has not been taken 2 times yet for that dim (over all seeds together); stop at 60 chunks per dim or ring 200. That gives nearly every biome twice.

## 4. `fc_case.bin`, variable: one configured feature at one origin
The record, seeds, setups and rules of `docs/oracle/features2.md` (`f2_cases.bin`, `f2_names.bin`), so the same program does both. Rows:

| # | Features | Setup | y |
|---|---|---|---|
| 1 | every feature of type `tree` (24 each) | 0; mangroves also 2; crimson and warped ones none | top |
| 2 | every feature of type `fallen_tree` (12 each) | 0 | top |
| 3 | every `ore` and `scattered_ore` (6 each) | 7 (nether ores 8) | 40 |
| 4 | every `disk`, `spring_feature` | 0, 2 and 4 | top; floor |
| 5 | every `simple_block`, `block_column`, `sequence`, `overlay` (6 each) | 0, 2, 4 and 8 | top; floor; for hanging ones (their direction is down) roof |
| 6 | `freeze_top_layer` | 1 and 2 | 0 |

Give up on a row at seed 300, and say which rows never placed anything.

## 5. `fc_chunks.bin`, variable: whole decorated chunks
Without structures. **Case A**: fresh 3x3 terrain, decorate only the centre. The chunks of file 3 (at most 40 overworld, 15 nether, 10 end). **Case B**: a fresh 5x5 area, decorate its inner 3x3 chunks in the order z then x ascending; 4 areas in the overworld (a forest, a mountain, an ocean and a jungle or swamp biome), 1 nether, 1 end.
- 48 bytes: i64 seed; u16 dim; u16 case (0 A, 1 B); i32 cx, cz (centre); u32 blocks; u32 effects; u32 failed (features stopped by an error); u32 0[4].
- `blocks` and `effects` as in file 3: the difference from the terrain over all chunks of the area.

## 6. `fc_maps.bin`, 40 bytes
i64 seed; u16 dim; u16 case; i32 x, z; i32 height[4] (WORLD_SURFACE, OCEAN_FLOOR, MOTION_BLOCKING, MOTION_BLOCKING_NO_LEAVES, first free y); u32 0: all 256 columns of the centre chunk after case A and after the last chunk of case B.

## Report
Counts per file, biomes never found, errors, and anything Horizon's public interface does not allow. If file 3 cannot be had through public functions, tell me first: it matters most, because it judges each feature without the ones that are not ported yet.
