# Oracle request: recipe and blockent

For `recipe.s` and `blockent.s`. All files go to `build/fixtures2/`. Little-endian, no header, fixed-size records, every pad byte 0. Items are written as registry item ids (the same ids as the pack's `SEC_ITEMS`), recipes as the index into the pack's `SEC_RECIPES`, -1 = none. Partial delivery helps, in the order below.

## Ingredient order
`recipe.s` reads the pack as [PARITY-pack.md](../PARITY-pack.md) describes it ("Recipes"). For the special recipes the order is `SPECIAL` in the pack's `build.py`, which differs from `Special::ingredients()` in Horizon: firework_star is fuel, dye, trail, twinkle, burst, creeper, large_ball, star, and firework_star_fade is target, dye. Where a record below lays out "ingredient n", use the pack's order.

## 1. `rc_grid.bin`, 200 bytes
What the crafting grid makes, for random grids. `Recipes::find_with_dimensions(context, crafter, grid, 3, 3, 3, &|_| None)`.
- i32 recipe; u32 result item; i32 result count; i32 result damage; u32 cells[9] (item id, 0 empty); i32 counts[9]; i32 damages[9]; u32 remainder item[9] (`Recipes::remainders`); i32 remainder count[9]; u32 0.
- `mix(n)`: `n *= 0x9E3779B97F4A7C15; n ^= n >> 32; n *= 0xD6E8FEB86659FD93; n ^= n >> 32` (u64, wrapping).
- Records 0..19999: record `i` takes crafting recipe `mix(4i) % number of crafting recipes`, lays out its first matching item per ingredient (item number `mix(4i+1) % list length` of each ingredient's list) at offset `mix(4i+2)` among the offsets that fit, mirrored when bit 40 of `mix(4i+2)` is set. When `i % 4 == 3` one random occupied cell is replaced by item `1 + mix(4i+3) % (items - 1)`; when `i % 4 == 2` one random occupied cell is emptied. Counts 1 to 3 from further bits, damages 0.
- Records 20000..21999: repair pairs: two damageable items (the same item in 3 of 4) at random cells with random damages below their maximum, counts 1.

## 2. `rc_place.bin`, 1024 bytes
`Menu::place_recipe` in a crafting table (3x3) and in the inventory (2x2), items without components, `order: None`.
- u32 recipe; u32 grid size (2 or 3); u32 use_max; u32 creative; u32 result (0 `Nothing`, 1 `Ghost`); u32 selected; u32 0[2]; then before: inv item u16[36], inv count u8[36], grid item u16[9], grid count u8[9]; after: the same four; pad to 1024.
- 4000 records: a random crafting recipe with a placement, an inventory of 36 slots where 12 random ones hold items its ingredients accept (counts 1 to 64, capped at the stack size) and 12 hold random other items, the grid empty in half of them and holding the recipe itself or random items in the rest.

## 3. `be_furnace.bin`, 64 bytes
`furnace.rs`, `tick_to_burn` on one furnace per run, one record after every tick.
- u16 run; u16 tick; u16 kind (0 smelting, 1 blasting, 2 smoking); u16 lit after; u32 items[3]; i32 counts[3]; i32 lit left; i32 lit total; i32 cook progress; i32 cook total; f32 speed multiplier; i32 recipes used in total; pad.
- 60 runs of 450 ticks: random inputs with a recipe (and 6 runs with an input that has none), fuels coal, stick, lava_bucket, bamboo, dried_kelp_block, blaze_rod, random counts 1 to 8, output empty, matching, full or of another item. In half of the runs the input is replaced through `set_input` at tick 130.

## 4. `be_hopper.bin`, 128 bytes
One hopper with a chest above and a chest below it, 200 ticks per run, 40 runs: u16 run; u16 tick; i32 cooldown; u32 hopper item[5]; i32 hopper count[5]; u32 above: occupied slots, i32 total count; u32 below: occupied slots, i32 total count; pad to 128. The chests start with 0 to 6 random stacks.
