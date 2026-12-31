# Oracle request: menu clicks

For `menu.s`. One file, `build/fixtures2/menu_clicks.bin`. Little-endian, no header, fixed-size records, every
pad byte 0. Nothing in it goes into the repo. `test/t_menu.s` reads it with the real pack and prints SKIP
without it.

## Program
Horizon's own `crates/horizon-client/examples/probe/menu_fixture.rs` already runs click sequences on
`horizon_client::menu::Menu` (`Menu::click`, `Menu::settle`), and `tools/test_menu_click_parity.py` has the
random generator. Only the output format is new: binary records in place of its text lines. Build it with the
target directory in a scratch folder, never in `reference/horizon`. Prepared resources, server side, no hooks.

## `menu_clicks.bin`, 12928 bytes per record, 2000 records of 16 clicks
| Offset | Content |
|---|---|
| 0 | u32 menu: 0 inventory, 1 crafting table, 2 chest, 3 furnace, 4 blast furnace, 5 smoker, 6 dispenser, 7 hopper, 8 shulker box |
| 4 | u32 rows (chest 1 to 6, else 0) |
| 8 | u32 creative (0 or 1) |
| 12 | u32 number of slots of the menu |
| 16 | u32 selected hotbar slot; 12 bytes 0 |
| 32 | 16 clicks of 8 bytes: i16 slot, i16 button, i16 mode, i16 result (0, or -1 where `click` returned an error) |
| 160 | 16 drops of 16 bytes, one per click: u32 number of stacks dropped, u32 their total count, u32 item of the first, u32 0 |
| 416 | 17 states of 736 bytes: before the first click, then after each click |

- Mode: 0 PICKUP, 1 QUICK_MOVE, 2 SWAP, 3 CLONE, 4 THROW, 5 QUICK_CRAFT, 6 PICKUP_ALL.
- A state is 92 stacks of 8 bytes: menu slots 0 to 89 (0 beyond the menu's last slot), 90 the carried stack,
  91 the player's offhand (0 for the inventory menu, where it is slot 45).
- A stack is u16 item, u16 count, u16 damage, u16 components. Item = registry id, the same as the pack's
  `SEC_ITEMS`; an empty stack is all 0. Components: 0 none besides damage; 1 `custom_name` "Bob" (a string
  tag); 2 `enchantments {"minecraft:binding_curse": 1}`; 3 `potion_contents {potion: "minecraft:water"}`;
  65535 anything else (the test then compares item, count and damage only).
- State 0 is after the crafting result was computed (`settle`).

## Cases
- `random.Random(26)`. Menus in turn over all 14 (chests count six times). Creative in every fourth record.
- Slots: density 0.25, 0.5 or 0.95 per record. Stacks from the generator's `COMMON` list (85 %) or all items;
  counts 1, 2, full, full - 1 or random; random damage on 30 % of damageable items. **No bundles**: `menu.s`
  does not have their click rules yet. One stack in seven gets components 1, armour also 2, potions 3.
- Crafting menus: in two of three records the grid holds a random crafting recipe that fits, counts 1 to 5.
- Clicks: every mode, slots uniform plus -999 (8 %) and the slot after the last (1 %); slot 0 of crafting
  menus and slot 2 of furnaces three times as likely; whole drags (start, 2 to 5 slots, end) of all three
  types, some broken off by another click. Buttons 0 and 1; SWAP 0 to 8 and 40.
- A record whose click panics or returns an error keeps the state of before that click and goes on.
