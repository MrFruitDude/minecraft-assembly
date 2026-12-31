# Fixtures wanted by enchfx.s and mace.s

Output: `build/fixtures2/efx_values.bin`, `efx_infested.bin`, and if practical `efx_smash.bin`. Little-endian, no header,
fixed-size records, record count = file size / record size, floats as raw bits. No world file and no player data is needed.
Most useful first. Until they exist the tests use numbers worked out by hand from the Rust source.

## 1. efx_values.bin: what the enchantments of the pack are worth
Function: `horizon_items::enchant::Enchantments::modify_value` with the vanilla registry, one enchantment on the stack,
`LegacyRandom::new(1)`.

| kind | component | enchantment, item | levels | start value | context |
|---|---|---|---|---|---|
| 0 | `minecraft:damage` | impaling, trident | 1..5 | 0, 8 | this = `minecraft:cod` |
| 1 | `minecraft:damage` | impaling, trident | 1..5 | 0, 8 | this = `minecraft:zombie` |
| 2 | `minecraft:smash_damage_per_fallen_block` | density, mace | 1..5 | 0 | damage type `minecraft:mace_smash`, direct |
| 3 | `minecraft:armor_effectiveness` | breach, mace | 1..4 | 1, 0.5, 0.2, 0.05 | direct attacker `minecraft:player` |
| 4 | `minecraft:repair_with_xp` | mending, iron_sword | 1 | 2, 6, 34, 4954, 16777218 | none |

Record, 16 bytes: `u32 kind; u32 level; f32 start; f32 result`

## 2. efx_infested.bin: silverfish out of an infested player
Function: `horizon_client::mobs::infested_silverfish(&mut LegacyRandom::new(seed), look)`, seeds 0..999, and per seed three
looks: (0, 0, 1), (0.6, -0.48, 0.64), (-0.8, 0.6, 0).

Record, 72 bytes: `u32 seed; u32 look (0..2); u32 silverfish (0..2); u32 0; f64 velocity[2][3] (0 when there is none);
u64 raw state of the random afterwards`

## 3. efx_smash.bin: only if a test inside the game crate is no trouble
Functions: `game::items::mace::{stack_smash_damage, smash_push}`.
Kind 0: a mace with Density 0..5, falls 1.6, 3, 3.1, 5, 8, 8.5, 23, 100.25. `a` = fall, `level` = Density, `out[0]` = damage as f64.
Kind 1: centre (0.5, 64, 0.5), start velocity (0.1, -0.2, 0.3), heavy 1 and 2 (in `level`), resistance 0 and 0.5 (in `a`),
the target at the centre plus each of (0, 0, 0), (1, 0, 0), (-1.5, 0.5, 2), (0, 3.4, 0), (2.5, 0, 2.5), (0, 0, -3.5); `index` numbers them.

Record, 48 bytes: `u32 kind; u32 level; u32 index; u32 0; f64 a; f64 out[3]`
