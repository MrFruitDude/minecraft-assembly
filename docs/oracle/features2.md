# Oracle request: features 2

For `feat_misc.s`, `feat_cave.s`, `feat_nether.s`, `feat_end.s`. Files go to `build/fixtures2/` (never commit them). Little-endian, pad bytes 0. Disk is short: only changed blocks, all files together under 20 MB. **Deliver in the order of the table, each part as soon as it works.**

If `docs/oracle/features.md` (features core) defines a record for "one configured feature at one origin", use that record for both of us and only take the setups and the case list from here.

## How a case runs

A fresh region of 5x5 chunks around the chunk of the origin, filled by a formula (below), no terrain generator. Heightmaps primed, `write_zone` radius 1 around the origin's chunk, block bindings, world seed, dimension, generation context as in the real decoration, the same write function (heightmaps, block entities, postprocessing) as `generator_decoration.rs`.
Random: `WorldgenRandom::new(XoroshiroRandom::new(seed))`. Then **the configured feature is called directly** (file `worldgen/feature/<name>`), without placement modifiers of `placed_feature`.

## `f2_names.bin`, 64 bytes each: the feature name. `f2_states.bin`, 128 bytes each: `minecraft:name[prop=value,...]`, like `wg_states.bin`.

## `f2_cases.bin`, variable

- 80 bytes: i64 seed; i64 world_seed; i64 next (`next_long` of the same random right after the call: it shows a wrong number of draws even when the blocks agree); u16 feature; u16 setup; i32 x, y, z; u32 result (0, 1; 2 = error or panic); u32 blocks; u32 effects; u32 edits; u32 0[3].
- `edits` times 8 bytes: i8 dx, i8 dz, i16 dy (from the origin), u16 state, u16 0: set after the formula and before the heightmaps are primed.
- `blocks` times 12 bytes: i32 x, i16 y, u16 state, i32 z: every block that differs from before the call, sorted by y, z, x.
- `effects` times 32 bytes: u16 kind; u16 0; i32 x, y, z; i64 a; i64 b. Kinds in the order they happen: 1 block tick (a = delay), 2 fluid tick (a = delay, b = 0 water, 1 lava), 3 postprocessing mark, 4 loot table (a = seed, b = 0 simple_dungeon, 1 spawn_bonus_chest, 2 archaeology/desert_well), 5 spawner (a = 0 skeleton, 1 zombie, 2 spider), 6 gateway (a = exit packed x | z << 32 as u32 pairs, b = exit y | exact << 32, exit missing: a = b = -1), 7 end crystal (x, y, z = floor of its position, a = yaw as f32 bits, b = invulnerable).
  If ticks or marks cannot be had in order, sort them by kind, y, z, x and say so.

**Choosing seeds.** Count seed up from 1. Keep every case whose call changes at least one block until there are 12 (24 where the table says so) per row; also keep the first 3 that change nothing. Give up at seed 2000 and say so. Origin: x = 8 + 16 * (seed % 5) - 32 + (seed % 7), z = 3 + 16 * (seed % 3) - 16 + (seed % 11), y from the table. World seed = 1234, for `amethyst_geode` and `end_spike` in turn 0, 1, 1234, -99.

## Setups

`b = ((x >> 2) + (z >> 3)) & 3`, `c = ((x >> 3) + (z >> 2)) & 3` (arithmetic shifts). Everything not named is air. `deepslate` has axis=y. Overworld: y -64..319, sea level 63. Nether: dimension 0..255, generator height 128, sea level 32. End: 0..255, generator height 128, sea level 0.

| Id | Dim, biome | Blocks |
|---|---|---|
| 0 ground | overworld, plains | y = -64 bedrock; to -1 deepslate; to 65+b stone; 66+b..68+b dirt; 69+b grass_block. `top` = 70+b |
| 1 snow | overworld, ice_spikes | as 0, but from 50 up to 68+b packed_ice, 69+b snow_block. `top` = 70+b |
| 2 ocean | overworld, frozen_ocean | y = -64 bedrock; to 38+b stone; 39+b gravel; from 40+b to 62 water source. `top` = 40+b |
| 3 reef | overworld, warm_ocean | as 2 with sand for gravel |
| 4 cave | overworld, dripstone_caves | bedrock at -64; stone from 0 to 100, deepslate below 0; cavity of air from 20+b to 34+c. `floor` = 20+b (first air), `roof` = 34+c (last air) |
| 5 wet cave | overworld, lush_caves | as 4, water source from 20+b to 24 |
| 6 deep cave | overworld, deep_dark | as 4, cavity from -40+b to -26+c |
| 7 rock | overworld, plains | as 4 without cavity |
| 8 nether | nether, crimson_forest | y 0 and 127 bedrock; 1..30 lava source; from 31 to 39+b netherrack; cavity from 40+b to 70+c; netherrack above to 126. `floor` = 40+b, `roof` = 70+c |
| 9 crimson | as 8 | as 8 with crimson_nylium at 39+b |
| 10 warped | nether, warped_forest | as 8 with warped_nylium at 39+b |
| 11 basalt | nether, basalt_deltas | as 8, but from 31 to 39+b blackstone, and lava source at 39+b where b = 0 (so the surface is lava there) |
| 12 end | end, end_highlands | end_stone from 40 to 59+b. `top` = 60+b |
| 13 void | end, small_end_islands | empty |
| 14 ice | overworld, ice_spikes | as 1, but packed_ice at 69+b too (no snow): a crevasse cannot carve snow. `top` = 70+b |
| 15 sulfur cave | overworld, dripstone_caves | as 4 with sulfur for stone |
| 16 ice cave | overworld, ice_spikes | as 4 with packed_ice for stone |

## Cases

`E:` lists edits as dx,dy,dz state.

| # | Features | Setup | y |
|---|---|---|---|
| 1 | blue_ice | 2 | 58; E: 0,-1,0 packed_ice; 1,0,0 packed_ice |
| 2 | forest_rock (24), pile_hay, pile_ice, pile_melon, pile_pumpkin, pile_snow | 0 | top |
| 3 | bamboo_no_podzol, bamboo_some_podzol (24 each) | 0 | top |
| 4 | huge_brown_mushroom, huge_red_mushroom | 0 | top; E: 0,-1,0 mycelium |
| 5 | ice_spike (24) | 1 | top |
| 6 | ice_crevasse (24) | 14 | top |
| 7 | iceberg_packed, iceberg_blue (24 each) | 2 | 63 |
| 8 | lake_lava (24), sulfur_pool | 0 and 4 | top; floor |
| 9 | warm_ocean_vegetation (24) | 3 | top |
| 10 | vines | 7 | 60; E: 0,0,0 air; 0,1,0 air |
| 11 | bonus_chest, void_start_platform | 0 | top |
| 12 | desert_well, sulfur_spring | 0 | top |
| 13 | pointed_dripstone (24), dripstone_cluster (24), sulfur_spike, sulfur_spike_cluster (both setup 15), icicle_cluster (setup 16) | 4 | 27 |
| 14 | large_dripstone (24), large_icicle | 4 | 27 |
| 15 | glow_lichen, sculk_vein | 4 | floor and roof |
| 16 | sculk_patch_deep_dark (24), sculk_patch_ancient_city | 6 | floor |
| 17 | moss_patch, moss_patch_bonemeal, pale_moss_patch, pale_moss_patch_bonemeal, clay_with_dripleaves, clay_pool_with_dripleaves (24 each) | 4 | floor |
| 18 | moss_patch_ceiling (24) | 4 | roof |
| 19 | underwater_magma | 5 | 24 |
| 20 | rooted_azalea_tree, rooted_sulfur_spring | 4 | roof |
| 21 | amethyst_geode (24) | 7 | 30 |
| 22 | monster_room (24) | 4 | floor; if fewer than 12 place anything: setup 7 with a tunnel of air 3 wide (dx -1..1) and 3 high (dy 0..2) from dz 0 to 7 as edits |
| 23 | fossil_coal, fossil_diamonds | 7 | 40 |
| 24 | crimson_fungus, crimson_fungus_planted (24 each) | 9 | floor |
| 25 | warped_fungus, warped_fungus_planted | 10 | floor |
| 26 | delta (24), small_basalt_columns (24), large_basalt_columns (24) | 11 | floor |
| 27 | basalt_blobs, blackstone_blobs | 8 | 60 |
| 28 | basalt_pillar | 8 | roof |
| 29 | glowstone_extra | 8 | roof; E: 0,0,0 glowstone |
| 30 | weeping_vines | 8 | roof |
| 31 | chorus_plant (24) | 12 | top |
| 32 | end_island | 13 | 75 |
| 33 | end_gateway_delayed, end_gateway_return, end_platform, end_podium_active, end_podium_inactive | 12 | top (3 cases each are enough) |
| 34 | end_spike | 12 | top; one case per chunk that holds a spike, for each of the four world seeds, origin = the spike's centre |
| 35 | rooted_azalea_tree (24) | 0 | 50; E: air at dx -2..2, dy -2..0, dz -2..2 (75 edits; the origin touches the roof). Row 20 stands under stone and grows nothing; this one grows a tree, its root column and hanging roots |

## `f2_math.bin`, 24 bytes: u32 fn; u32 0; f64 x; f64 result

fn 0 `jmath::sin`, 1 `jmath::cos` (4096 values each: 2048 yaws as f32 widened, spread over -100..100, and 2048 over -7..7); 2 `pow(x, 4/3)`, 3 `pow(x, 2/3)` (2048 each, x spread over 0.001..2.0). Small and independent of everything else: please make it first.

## Report
Rows with too few placing cases, errors or panics, and anything the public interface does not allow.
