# item.s and menu.s

Every destination stack must be valid (zeroed or in use). Compared with Horizon: 420 records with 6720 clicks on all 14 menus and 7 modes, 0 differences (few of them finish a drag that changes something).

## item.s
- Components: `_item_comp_retain(CM*)`, `_item_comp_release(CM*)`, `_item_comp_set(SK*, NV*)`, `_item_comp_get(SK*, key, NV*)` -> type or 0
- Stacks: `_item_empty`, `_item_clear`, `_item_tidy(SK*)`, `_item_set(SK*, item, n)`, `_item_copy`, `_item_move(dst, src)`, `_item_swap`, `_item_same(a, b)`, `_item_split(dst, src, n)`, `_item_merge(dst, src, limit)` -> moved, `_item_consume(SK*, n, creative)`
- Rules: `_item_max`, `_item_maxdmg`, `_item_damageable`, `_item_damaged`, `_item_stackable`, `_item_enchanted`, `_item_ench_level(SK*, id)`, `_item_fuel` -> ticks, `_item_eqslot` -> w0 slot, w1 wearable by a player, `_item_hurt(SK*, n, flags)` -> 0, 1, or 2 = broke
- Inventory: `_inv_add(IV*, SK*)` -> 1 if all went in, `_inv_give(IV*, SK*, creative)` (a creative player loses the rest), `_inv_free`, `_inv_find`, `_inv_count`, `_inv_swap`, `_inv_hotbar`, `_inv_pick`, `_inv_add_pick`, `_inv_remove`, `_inv_consume`, `_inv_clear`
- NBT: `_item_nbt_write/read`, `_items_nbt_write/read`, `_inv_nbt_write/read`

## menu.s
- `_menu_open(MN*, kind, IV*, BE*, LVL*)` -> 1 or 0; `_menu_open_pair(MN*, IV*, BE*, BE*, LVL*)` double chest; `_menu_open_items(MN*, kind, IV*, SK *a, na, SK *b, nb, LVL*)` ender chest and server containers
- `_menu_set_drop(MN*, fn, ctx)`: `fn(const SK*, ctx)` only borrows the stack
- `_menu_click(MN*, slot, button, mode)` -> -1 for no such slot, else bits: 1 changed, 2 furnace input is another item, 4 equip sound, 8 crafted
- `_menu_quick_move_all(MN*, slot, SK *moved)`, `_menu_changed(MN*)`, `_menu_close(MN*, fn, ctx)`, `_menu_taken(MN*)` for XP, `_menu_recipe(MN*)`
- For the screen: `_menu_takes_one`, `_menu_can_pick_all`, `_menu_drag_accepts`, `_menu_drag_preview`, `_menu_creative_fill(MN*, SK*, n)`, `_menu_creative_layout(MN*)`
- Private state: MN bytes 1952..1987.

## What main.s must do
1. `_pack_open`, then `_recipe_init`.
2. After every `_menu_open*`: `_menu_set_drop`, or thrown items vanish; then MN_FLAGS (1 = creative) and MN_ID.
3. After a click: bit 2 restarts cooking, bit 4 plays the equip sound; furnace XP from `_menu_taken`.
4. `_menu_changed` after each furnace tick and after changing the grid from outside.
5. Close a menu before freeing its block entity or reusing the MN.

## Not there
Bundle clicks, crafted-item statistics, limited crafting, mod hooks. Enchantment effects on durability are the caller's job. `damage:0` on an item without durability is lost. Ids missing from the pack are lost when read.
