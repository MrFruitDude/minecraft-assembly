# recipe.s and blockent.s

Compared with Horizon, 0 differences: 10000 grids, 1200 book placements, cooking, stonecutting, smithing, fuel, 60 furnace runs of 450 ticks (`tools/oracle2/compare/recipe.sh`). Hoppers are checked against hand values only. Signatures are in the comments above each `FN`.

## recipe.s
- `_recipe_init()`, `_recipe_match(grid, w, h, SK *out or 0)` -> index or -1, `_recipe_match_hint(.., w4 recipe)`, `_recipe_test`, `_recipe_result(recipe, out)`, `_recipe_remainders(grid, cells, recipe, out)`, `_recipe_find(cstr)`, `_recipe_ing_ids`
- Stations: `_recipe_cook(RT_, SK*)`, `_recipe_fuel(item)`, `_recipe_stonecut(SK*, u32 *out, cap)`, `_recipe_smith(template, base, addition, out)`
- Book: `_recipe_stock_add(SB*, stacks, n, raw)` (SB: 520 zeroed bytes), `_recipe_can_craft`, `_recipe_book`, `_recipe_cells`, `_recipe_place(IV*, grid, w, h, recipe, flags 1 max|2 creative, drops, u32 *ndrops)` -> 0 nothing, 1 placed, 2 ghost

## blockent.s
- `_be_init`, `_be_create(LVL*, x, y, z, state)`, `_be_new(.., type)`, `_be_free`, `_be_set_name`, `_be_spill`, `_be_tick`
- Containers: `_be_halves(BE*, out[2])`, `_be_blocked`, `_be_signal`, `_be_set_item`, `_be_face_slots`, `_be_accepts`, `_be_insert`, `_be_loot`, `_be_loot_clear`
- Hoppers: `_be_hopper_tick`, `_be_hopper_item(BE*, EN*)`. Furnaces: `_be_furnace_tick(BE*, SK *drop)`, `_be_input_changed(BE*, SK *before or 0)`, `_be_furnace_xp(BE*, LR*, u32* or 0, cap)`
- Signs: `_be_sign_line`, `_be_sign_style`, `_be_sign_set`, `_be_sign_paint`, `_be_sign_wax`. NBT: `_be_id`, `_be_read`, `_be_load`, `_be_write`

## What main.s must do
1. `_pack_open`, `_recipe_init`, `_be_init`.
2. Each tick `_be_hopper_item` for moved item entities, then `_be_tick` once per block entity.
3. After writing a furnace's slot 0 directly (menus, `_recipe_place`): `_be_input_changed`.
4. When output is taken or a furnace breaks: `_be_furnace_xp`. `_be_spill` before `_be_free`.
5. Keep the block entity when only `lit` changes.
6. Hooks: `_recipe_map_scale_fn`, `_be_unpack_fn` (loot), `_be_changed_fn` (comparators, menus).

## Not there
Brewing, recipe book tabs, `minecraft:dye` result overrides, slots of brewing stand, crafter, jukebox, bookshelf, decorated pot and composter (their NBT passes through), container minecarts and boats, a cat on a chest, random spread of drops, a stack's own `cooking_fuel` speed. Hoppers never sleep, take at most 60 entities a try and pick items in join order, not Horizon's section order.
