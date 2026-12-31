# Spears (`src/spear.s`)

What a spear does in a hand: the charge while the use button is held, the jab of a left click with Lunge, and the mobs that charge with one.
How it looks is in `entmodel.s`. Ported from Horizon's `spear.rs`, `game/items/spear.rs`, `spear_dragon.rs`, `post_piercing_attack` of
`enchant_effects.rs` and `mobs/spear_use.rs`. Main thread. The state of a player's use lies in `Liu` of `itemuse.s`, which the table `_iu_seat` covers.

## Exports
| Function | Meaning |
|---|---|
| `_spear_init(void)` | ids and Lunge's numbers from the pack. `_iu_init` calls it |
| `_spear_of(const SK* or 0)` -> x0 | the kind of spear, 0 = none. Leaf, x9-x12 |
| `_spear_use`, `_spear_charge`, `_spear_jab` | begin, one tick, left click: only for `itemuse.s` |
| `_spear_mob_tick(EN*, const f64 moved[3] or 0)` | a mob's spear, from `_hostile_tick`. moved: its last step, which is its speed |
| `_gl_spear`, `_gl_piglin_spear` | goal records: zombies and zombified piglins, piglins |
| `_spear_reach`, `_spear_ray`, `_spear_meets`, `_spear_impulse` | the geometry, for the tests |

New in `itemuse.s`: `_iu_jab(void)` -> w0: 0 no spear in the main hand, go on as always; 1 jabbed, swing the arm; 2 nothing happens, no swing.
`_iu_spear(void)` -> w0 1: the main hand holds one, no block is mined. A host asks `_iu_jab` for a guest's left click while the
guest's state is in place (`_iu_seat`). New in `hostile.s`: `_hostile_shielded(EN*)` and `_hostile_attack(EN*)` -> s0.

## What the others must do
- `Makefile`: `spear` in `MODS`.
- `build/patches/spearuse-*.patch` for `aicore.s`, `vitals.s`, `survive.s`, `main.s`, `entmodel.s`. `aicore.s` must come with the module (it
  exports `_ai_rand_land_between`). `entmodel.s` is joined from pieces: its owner takes the patch over there. The parts in `hostile.s` and
  `itemuse.s` are in, and do nothing without the module.

## Ported
- **Charge:** each kind's delay, times, speeds and multiplier; the least and greatest reach and the margin, a block in between, all that the way
  meets; damage by the speed against the target, push and throwing riders off, each target once in 10 ticks; Sharpness and its like, Fire Aspect,
  wear, sounds, the "spear mobs" advancement. Walking and sprinting are as fast as without it.
- **Jab:** everything in reach, only with full strength; Lunge with its cost in hunger and wear.
- **Mobs:** zombies and zombified piglins run up, lower the spear, run through and back off 9 to 11 blocks; piglins do it in the order of their
  brain. A shield stops the blow.

## Simplified or missing
- A mob's spear hits the local player and other mobs, not guests.
- `kinetic_weapon`, `piercing_weapon`, `weapon` and `damage_type` that a command puts on a stack: kinds are known by their names. `attack_range` counts.
- `attack_knockback` as an attribute of mobs. Hearts as particles. An axolotl's own sound when it is stabbed.
- A shot that refuses to turn is not pushed: only a wind charge refuses, and its `push` does nothing.

## Tested
`sh test/spear_run.sh OBJECTS [SOURCES]` links every module of the game and runs `test/t_spear.s`. The table of kinds and Lunge's push come from
`test/spear_use_ref.py`, which reads Horizon's source; damage is worked out by hand. 0 failures. `Tdragon`, `Tshots` and the end of `Tseveral`
set up what Horizon's `spear_dragon_tests.rs` and `spear_projectile_tests.rs` do and expect the same numbers: a jab at every part of the dragon,
a charge at the dragon once, crystals, a wind charge that turns, a fresh one that does not, a fireball, the attacker's slowdown. `Tswallow` is a
stab within the half second after another blow, `Tlunge` the conditions of the dart, `Ttower` a mob that charges on top of others. A
zombie and a piglin fight a player who stands still, and a player walks and sprints at a pig with the real `_player_tick` and `_sv_tick`.
Those scenes found six faults, now gone: a jab pushed the whole dragon, a charge hit its head instead of its body, what carried the
player's mount could be stabbed, a mob stabbed a player further down its own tower, a slow charge at a fireball left no contact, and a player's fresh wind charge could be turned (`projectile.s`).

Not tested: the tag of what cannot be thrown off (only `interaction`, which does not live, has it), the click in `main.s`, how a mob's lowered spear looks.

In the game: `test/e2e_spear.py`. In three runs 16 of 19 checks passed each time. Two of the other three were mistakes in the test; the third was a fault: who was thrown off stayed in the air where it had sat. It now goes beside what it rode (`_veh_off`), which `test/t_spear.s` checks for a player's charge and a mob's. With that and the test corrected, all 19 passed: once on the live files, twice with the waiting shulker, mount and piglin patches.
