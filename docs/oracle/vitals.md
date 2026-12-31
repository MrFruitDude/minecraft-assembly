# Fixtures wanted by vitals.s and combat.s

Output: `build/fixtures2/vit_food.bin`, `vit_armor.bin`, `vit_hurt.bin`, `vit_effects.bin`, `vit_attack.bin`,
`vit_launch.bin`. Little-endian, no header, fixed-size records, record count = file size / record size, floats as raw
bits. Names travel as crc32 of the full id (`minecraft:in_fire`), 0 = none. No world file and no player data is needed.
Readers: `test/t_vitals.s` (food, armour, fall, hurt, effects) and `test/t_combat.s` (launch); they print SKIP for a missing
file or another layout. `test/t_vithurt.s` and two more in `t_vitals.s` read the recorder's first files, kept in
`build/t_vitals/first`: that version of the recorder is gone, so they cannot be made again. `vit_attack.bin` has no recorder.
Most useful first. The probes in `horizon-world/examples/probe` already drive most of these functions.

What the tests cover today without them: numbers from Horizon's unit tests and hand arithmetic, one rule at a time.
What they cannot show: rounding over long runs, and the order of rules when several act in one tick.

## 1. vit_food.bin: 8 scenarios x 2000 ticks
Function: `horizon_world::food::FoodData::tick` with a world that heals and hurts a plain `f32` health (max 20).
`food_fixture.rs` has such a world. Natural regeneration on. Before each tick: `add_exhaustion(e)`.

| Scenario | food, saturation, health | difficulty | e per tick |
|---|---|---|---|
| 0 | 20, 5.0, 1.0 | normal | 0 |
| 1 | 20, 20.0, 1.0 | normal | 0 |
| 2 | 18, 0.0, 10.0 | normal | 0.01 |
| 3 | 20, 5.0, 20.0 | normal | 0.1 |
| 4 | 0, 0.0, 20.0 | easy | 0 |
| 5 | 0, 0.0, 20.0 | normal | 0 |
| 6 | 0, 0.0, 20.0 | hard | 0 |
| 7 | 6, 2.0, 15.0 | peaceful | 0.05 |

Record, 32 bytes, after the tick: `u32 scenario; u32 tick (1..); i32 food; f32 saturation; f32 exhaustion; i32 tick timer;
f32 health; u32 0`. For scenario 7 only `FoodData::tick`; the peaceful refill of the player tick is not part of it.

## 2. vit_armor.bin: damage after armour and after protection
Functions: `horizon_world::damage_reduction::{after_armor, after_magic}`, as `damage_reduction_fixture.rs` calls them.
Every combination of damage 0.5, 1, 3, 4.5, 7, 10, 19, 40, 100; armour 0, 1, 7, 15, 20, 30; toughness 0, 2, 8, 12;
protection points 0, 4, 10, 16, 20, 32; Resistance none, I, II, IV, V. The source is a plain one, no `bypasses_*` tag.

Record, 32 bytes: `f32 damage; f32 armour; f32 toughness; f32 points; i32 resistance amplifier (-1 none);
f32 after_armor; f32 after_magic of that; u32 0`

## 3. vit_hurt.bin: a player who is hit again and again
Function: `Game::hurt_player_equipment` (`game/items/item_durability.rs`), else `horizon_world::living_hurt::hurt_server`
as in `player_hurt_fixture.rs`. A survival player, 20 health, normal difficulty, food 17 (no regeneration), own random
`LegacyRandom::new(7)`, still in the air so that nothing else hurts. 200 ticks. On tick t of scenario s: count the
invulnerability down as the player tick does, then, if `t % step == 0`, one hit; at health <= 0 set it back to 20.

| Scenario | step | sources, taken in turn | amounts, taken in turn | worn |
|---|---|---|---|---|
| 0 | 1 | generic | 1, 3, 2, 5, 4 | nothing |
| 1 | 3 | mob_attack | 3, 7, 5 | full iron |
| 2 | 4 | in_fire, lava, fall | 1, 4, 9 | full diamond, Protection IV each |
| 3 | 4 | explosion, arrow, magic | 12, 6, 6 | full netherite, Blast Protection IV on the chest |
| 4 | 5 | drown, starve, freeze, out_of_world | 2, 1, 1, 4 | leather, absorption 8 at the start |
| 5 | 7 | mob_attack from the front | 2, 3, 6, 9 | shield raised since tick -10 |

Record, 48 bytes, after the tick: `u32 scenario; u32 tick; u32 hit (0 none, 1 taken, 2 refused); f32 health;
f32 absorption; i32 invulnerable ticks; f32 last hurt; i32 hurt time; i32 wear of helmet, chest, legs or shield, boots`
(4 x i32; scenario 5 puts the shield third).

## 4. vit_effects.bin: status effects on a player
Function: the player's own effect list (`horizon_world::active_effects`, `active_effect_tick`), applied through
`Game::give_player_effect(id, duration, amplifier)`; 20 health, food 17, 700 ticks each.

| Scenario | given (tick: effect, amplifier, duration) |
|---|---|
| 0 | 0: regeneration 0, 600; 50: regeneration 2, 100; 80: regeneration 1, 400 (hidden effects) |
| 1 | 0: poison 0, 500; 100: poison 1, 60 |
| 2 | 0: wither 1, 200; every 30: instant_health 0, 1 |
| 3 | 0: hunger 2, 600; 0: saturation 0, 1 |
| 4 | 0: absorption 1, 200; 100: absorption 0, 400; 300: health_boost 1, 100 |
| 5 | every tick: wither 0, 40 (what a wither rose does) |

Record, 48 bytes, after the tick: `u32 scenario; u32 tick; f32 health; f32 absorption; f32 max health; i32 food;
f32 saturation; f32 exhaustion; i32 amplifier of the scenario's first effect (-1 gone); i32 its duration; u32 0; u32 0`

## 5. vit_attack.bin: one blow at a mob
Function: `Player.attack` as `game/entities/melee.rs` does it on a mob. A zombie without equipment, 2 blocks ahead of a
player at yaw 30, the zombie standing on the ground, velocity 0, its random `LegacyRandom::new(7)`. A second zombie one
block beside it. Every combination of
- held: nothing, diamond_sword, iron_axe, stick
- enchantment: none, sharpness 5, smite 3, knockback 2, sweeping_edge 3, fire_aspect 1
- ticks since the last attack: 1, 5, 9, 11, 12, 30
- player: standing on the ground, sprinting on the ground, falling (fall distance 1, not on the ground)

Record, 96 bytes: `u32 held; u32 enchantment; u32 ticks; u32 player (indices above); f32 damage dealt to the first;
f32 damage dealt to the second; i32 fire ticks of the first; u32 bits (1 critical, 4 sweep, 8 sprint knockback);
f64 velocity of the first[3]; f64 velocity of the second[3]; i32 wear of the held item; u32 player still sprinting; u64 0`

## 6. vit_launch.bin: how thrown and shot things start
Function: `projectiles.rs` `Projectile::shoot_from_rotation` with the arguments each item uses. Random
`LegacyRandom::new(seed)` for seed 1..8, player at (0.5, 64, 0.5), eye height 1.62, velocity (0.1, -0.2, 0.05), once on
the ground and once in the air. Kinds: bow at 3, 10 and 20 ticks, crossbow arrow, crossbow rocket, trident, snowball,
splash potion, experience bottle. Yaw -170, -45, 0, 33.3, 90; pitch -90, -30, 0, 12.5, 90.

Record, 80 bytes: `u32 kind (order above, the bow's three first); u32 seed; f32 yaw; f32 pitch; u32 on ground; u32 0;
f64 pos[3]; f64 vel[3]; u64 random state after`
