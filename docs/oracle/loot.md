# Fixtures wanted by loot.s and mining.s

Output: `build/fixtures2/loot_blocks.bin`, `loot_fill.bin`, `loot_entities.bin`, `loot_xp.bin`, `mine_speed.bin`.
Little-endian, no header, fixed-size records, record count = file size / record size. Floats as raw bits.
All ids are vanilla registry ids (the ones in `build/pack/26.4.1.pack`): block states, items, entity types.
Enchantments and tables are data driven, so they are written as `h64(name)`: FNV-1a 64 (offset basis
0xcbf29ce484222325, prime 0x100000001b3) over the full id, for example `minecraft:blocks/stone`.
Every table is the plain vanilla one, no mods, no datapacks.

The final random state matters as much as the drops: it proves the draw order. `rng` below is always the
48-bit state of the `LegacyRandom` after the roll, in a u64 (the scrambled state itself, not a further draw).

## Drop (12 bytes), used by the first three files
`u16 item; u16 count; u16 damage; u16 ncomp; u32 comp`
Stacks as they leave the table after `split_stacks` (maximum stack size applied), in order. `ncomp` = number of
changed components apart from damage. `comp` = sum (wrapping, u32) over the enchantments of the stack, stored
ones included, of `low32(h64(enchantment id)) * level`, plus `low32(h64(potion id))` if it has potion contents.

## loot_blocks.bin (128 bytes per record)
`Items::roll_block_table` (`crates/horizon-items/src/items.rs`), one `LegacyRandom::new(seed)` per record.
For every block with a loot table, for its default state and the states `first + k * count / 8`, k = 0..7
(duplicates left out), every tool and seed 1, 2, 12345:

| tool | stack |
|---|---|
| 0 | none |
| 1 | diamond_pickaxe |
| 2 | diamond_pickaxe, silk_touch 1 |
| 3 | diamond_pickaxe, fortune 1 |
| 4 | diamond_pickaxe, fortune 3 |
| 5 | shears |
| 6 | none, explosion radius 4.0 |

Broken by a player at 0.5, 64.5, 0.5, luck 0, no block entity, no biome.
Location checks (`tall_grass`, `large_fern`) see this column: the block above has the same block with `half=upper`,
the block below the same block with `half=lower`, whatever half was broken.

`u32 state; u32 tool; u32 seed; u32 ndrops; u64 rng; u64 h64(table); Drop drops[8]` (the first 8, rest zero)

## loot_fill.bin (408 bytes per record)
Container fill as in `crates/horizon-world/src/loot/fill.rs`: every table below `chests/`, 27 empty slots,
`LegacyRandom::new(seed)`, seeds 1..=8, luck 0, biome `minecraft:plains`, origin 0.5, 64.5, 0.5.
Exploration maps count as found, as Horizon's table engine has it: they stay the item they are, `ncomp` not raised.
`u64 h64(table); u32 seed; u32 nslots_filled; u64 rng; Drop slots[27]; u8 pad[60]` (empty slot = zeros)

## loot_entities.bin (136 bytes per record)
Every table below `entities/`, `gameplay/` and `shearing/`, `LegacyRandom::new(seed)`, seeds 1..=8, in these contexts:

| ctx | |
|---|---|
| 0 | no attacker, not killed by a player, `this` = adult, not burning, of the table's type if there is one |
| 1 | killed by a player with a diamond_sword, looting 0 |
| 2 | killed by a player with a diamond_sword, looting 3 |
| 3 | as 1, `this` is on fire |

Leave out a table whose conditions need facts that are not listed here (sheep colour, variants, cube size), or
write it with the default the code uses and tell me in a line below this table.
`u64 h64(table); u32 ctx; u32 seed; u32 ndrops; u32 pad; u64 rng; Drop drops[8]; u8 pad[8]`

## loot_xp.bin (24 bytes per record)
`BreakExperience` (`crates/horizon-world/src/level/removal.rs`) for every block that has one:
`u32 block id; u32 kind (0 uniform, 1 constant, 2 spawner); i32 min; i32 max; u32 value; u32 pad`,
`value` = the experience drawn from `LegacyRandom::new(7)` without silk touch.

## mine_speed.bin (24 bytes per record)
`crates/horizon-items/src/mining.rs`, progress per tick for the default state of every block, on the ground, dry, no
effects, for tools 0 none, 1 wooden_pickaxe, 2 stone_pickaxe, 3 iron_pickaxe, 4 diamond_pickaxe, 5 netherite_pickaxe,
6 golden_pickaxe, 7 diamond_axe, 8 diamond_shovel, 9 diamond_hoe, 10 shears, 11 diamond_sword:
`u32 state; u32 tool; f32 tool speed; u32 correct for drops; f32 progress; u32 pad`
