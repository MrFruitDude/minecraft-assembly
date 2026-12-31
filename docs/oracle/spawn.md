# Fixtures and data wanted by spawn.s and entsave.s

Output goes to `build/fixtures2/`, never into the repo (some of it comes from the player's data).
Little-endian, no header, fixed-size records unless a file says otherwise. Floats as raw bits. Block states are
global state ids, entity types and biomes registry ids, all of 26.4.1 (the ids of the data pack).
Ordered by what blocks a claim of exactness first.

**State on 28 December 2026:** 1 to 5 are there and compared, 0 differences (docs/PARITY-spawn.md). 6 is still open.

## 1. Data for the pack (owner: pack)
Vanilla computes these in code, so no worldgen JSON holds them. The exporter's `mob-data.json` already has both; they
only need to become texts that `_json_file` finds. spawn.s reads them when they are there and derives them otherwise
(derived values differ in 3 flags and 19 placements, see docs/PARITY-spawn.md).

1. `horizon/spawn_placements`: JSON,
   `{"minecraft:cod":{"placement":"in_water","heightmap":"motion_blocking_no_leaves"},...}`,
   placement one of `on_ground`, `in_water`, `in_lava`, `no_restrictions`, heightmap one of `world_surface`,
   `motion_blocking`, `motion_blocking_no_leaves`, `ocean_floor`.
2. `horizon/spawn_states`: one u16 little-endian per block state id. Bits: 1 land path, 8 valid spawn, 16 the same for
   leaf standers, 32 for ice standers, 64 redstone conductor, 128 valid empty spawn, 2048 signal source.

## 2. spawn_rules.bin (from `tools/test_spawn_rules_parity.py`)
The cases of `corpus()`, `empty_spawn_cases()` and `obstruction_cases()` with vanilla's answers (`server.txt`), or
Horizon's `spawn_rules_fixture` output where Java cannot run. World: one column, air except `cells`.

Record (152 bytes):
`u32 type; u32 mode` (0 rules, 1 obstruction, 2 empty spawn)`; u32 reason` (0 natural, 1 chunk generation, 2 spawner,
3 trial spawner, 4 reinforcement, 5 patrol)`; u32 dim` (0, 1, 2)`; i32 x, y, z; i32 sky, block; i32 darken; u32 thunder;
u32 difficulty; i32 sea; i32 surface; f32 slime_chance; u32 biome; i64 random_seed; i64 world_seed; u32 has_player;
u32 player_is_target; f64 player[3]; u32 cells[6]` (states at y-1, y, y+1, y+2, y+3 and one spare 0)`;
u32 answer` (bit 0 position ok, bit 1 rules ok, bit 2 obstruction ok, bit 3 empty ok)`; u32 draws` (number of random steps).
Leave out the border cases.

## 3. spawn_order.bin (from `tools/test_spawn_chunk_order_parity.py`)
A stream of u32 words for all `CASES`. Operations: `1 id x y z` join, `2 id x y z` move, `3 id` leave,
`4 seed_lo seed_hi n` pass, followed by n pairs `x z` in key-set order, n pairs after the shuffle and the
random's next `nextInt()`. `0` ends a case.

## 4. spawn_chunk.bin (from `tools/test_natural_spawn_parity.py`)
Worlds are too big for fixed records. One text file per case, `spawn_chunk/<n>.txt`, with the harness's input line and
the vanilla output line below it, is fine. 300 cases are enough: 100 `chunk/`, 150 `pos/` and `target/`, 50 `gen/`,
no borders. Finalization must not draw (the oracle already gives it its own random).

## 5. spawn_difficulty.bin
Record (32 bytes): `i64 overworld_time; i64 inhabited; f32 moon_brightness; u32 difficulty; f32 effective; f32 special`.
All combinations of time {0, 71999, 72000, 400000, 1512000, 9000000}, inhabited {0, 1, 1800000, 3600000, 7200000},
moon {0, 0.25, 0.5, 0.75, 1} and difficulty 0..3, by `LocalDifficulty::new`.

## 6. entities/r.0.0.mca and entities.txt
One region file written by Horizon's `SaveDir` for chunk (0, 0) with: a zombie (baby, on fire, iron sword in the main
hand, absorption 2), an item (3 `minecraft:diamond`, age 100, pickup delay 7, with a thrower), an arrow stuck in stone
(critical, pierce 2, damage 3.5, owner the player), a cow with a custom name and one passenger. Plus `entities.txt`,
the same record as SNBT, so key names and tag types can be compared.
