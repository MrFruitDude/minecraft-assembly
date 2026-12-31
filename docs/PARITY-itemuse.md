# Using items in the air and on mobs (`src/itemuse.s`)

Bow, crossbow, trident, snowball, eggs, ender pearl, ender eye, splash and lingering potion, experience bottle, wind charge, firework rocket,
ice ball, spawn eggs, buckets and glass bottles, water bottle on dirt, item cooldowns, name tag, golden apple on a zombie villager. It passes on
to others: spears (`spear.s`), bundles (`bundle.s`), the goat horn, the fishing rod (`fishing.s`).
Eating, drinking and the shield are in `vitals.s`; tools, fire charge and flint on blocks in `blockplace.s`. Main thread, one local player.

## Exports
| Function | Meaning |
|---|---|
| `_iu_init(void)` | once, after `_pack_open`, `_vit_init`, `_proj_init`, `_hostile_init`. Looks up every name; sets `_proj_hooks`, `_hostile_place`, `_hostile_cured` |
| `_iu_enter(PL*, LVL*, VT*, IV*)` | a world is entered |
| `_iu_start(w0 hand, const HT* or NULL)` -> w0 | 0 not mine, 1 used: swing, 2 drawing, 3 refused: no eating with it either, but the other hand may act. Consumes, wears and exchanges the stack itself |
| `_iu_tick(void)` | every tick, before `_vit_tick`, also with nothing held: cooldowns, crossbow, spin, what the player's armour tells mobs |
| `_iu_stop(void)` -> w0 | button up: shoots. 1 = a draw ended. Safe every tick |
| `_iu_cancel(void)` | the draw ends without a shot |
| `_iu_state(out)` | i32 kind (0 none, 1 bow, 2 crossbow, 3 trident, 4 Riptide spin), i32 hand, i32 ticks, f32 pull 0..1 |
| `_iu_seat` | table {address, bytes}, ended by 0: what of the state is the player's. `serve.s` lets a guest's take its place (`docs/seat.txt`). The use of a spear is part of it |
| `_iu_jab(void)` -> w0 | a left click, before anything else it does: 0 no spear in the main hand, 1 jabbed: swing, 2 nothing happens (`docs/PARITY-spear.md`) |
| `_iu_spear(void)` -> w0 | 1 = the main hand holds a spear: it mines nothing |
| `_iu_mob(EN*, w1 hand)` -> w0 | 1 = the click is used up. Before `_passive_interact` |
| `_iu_name(const EN*)` -> cstr or 0 | its name as plain text, from `entname.s` |
| `_iu_set_name(EN*, const SK*)` -> w0 | 1 when the stack has a custom name, which is the mob's now (mobs out of buckets, `animal_water.s`) |
| `_iu_cooldown(const SK*, s0 partial)` -> s0 | 1..0, the white cover in the hotbar |
| `_iu_cooldown_start(const SK*)` | for items used elsewhere |
| `_iu_aims(const SK*)` -> w0 | 0 = a bucket or bottle that finds nothing to use, so the other hand has its turn. Changes nothing; `remote.s` asks |
| `_iu_ate(void)` -> w0 | right after `_vit_tick`: what the bite that just ended does. Chorus fruit: teleport and cooldown. 1 = the player was moved |
| `_iu_potion(0, const SK*, EI out[16])` -> w0, w1 | number of effects, -1 plain water; colour |
| `_iu_shot_dir(double out[3], s0 yaw, s1 pitch, s2 angle)`, `_iu_riptide_push(double out[3], s0 pitch, s1 yaw, s2 strength)` | the two formulas, for tests |

`_proj_hooks` filled: EFFECTS, XP, TELEPORT, DEFLECT (`_hostile_deflect`), BLOCKHIT (target, bell, amethyst, pot, chorus flower, dripleaf, dripstone, fire), DOUSE, HATCH, KBRES.
Empty: FX (particles). `_hostile_gaze` and `_hostile_gold` are kept every tick.

## What the others must do
- `Makefile`: `itemuse` in `MODS`.
- `main.s`: `Luse` does nothing while `_vit_using` says an item is in use, before it clicks a mob (Horizon `hand.rs`: `if self.using.is_some() break`). Else the held button feeds a pig with the carrot being eaten.
- `survive.s`: `_sv_use` asks `_iu_start` before `_vit_use_start`; `_sv_tick` calls `_iu_tick` before `_vit_tick`; `_sv_use_end` calls `_iu_stop`, `_sv_swap` `_iu_cancel`, both before `_vit_use_stop`; `_sv_enter` calls `_iu_enter`.
- `alive.s`: `_iu_init` in `_al_init` after `_veh_init` and before `_boss_init`; `_iu_mob` in `_al_interact`, which returns 2 when a mob is in front and does nothing.
- `main.s`: after a 2, `_sv_use(NULL)`: with a mob in front an item is used in the air, never on the block behind (Horizon `item_actions.rs`). Buckets, bottles and eggs then cast their own ray, which goes through mobs.
- `blkgame.s` does buckets, tools and fire charges on a block. In the air `_iu_start` comes before `_bg_use_air`: with a mob in front only `_iu_start` looks for a nearer block behind it.
- `survive.s`: `_sv_tick` calls `_iu_ate` right after `_vit_tick`. Without it chorus fruit only feeds.
- `structure.s`: `_sg_nearest_stronghold` says where an ender eye flies. Without it (weak stand-in) none is thrown, nor by a guest in another's world: a guest has no generator, the host would have to answer.
- `entmodel.s` asks `_iu_state` for the Riptide pose of the hand (`Litem_spin`).
- `stand.s` asks `_iu_cooldown` for the hotbar's cover and `_iu_name` for the name.
- `trial.s`: `_trial_egg` gives a spawner the egg's kind.

## Tested
`test/t_itemuse.s` with the real modules (`tools/t.sh itemuse ...`, the list is in its head). Expected values: Horizon's unit
tests where named, else worked out by hand from its source. **There is no recording of Horizon for this file**, so nothing here is proven bit for bit.
- From Horizon's tests: cooldown fractions (1, 0.5, 0.475), crossbow `shot_direction`.
- Bow: arrow choice (off hand first, spectral stays spectral), speed 3, critical, 10 ticks of draw, Infinity, Power V damage, Punch, Flame, three arrows with Multishot at 10 degrees, wear, breaking, cancelling by slot and swap.
- Crossbow: loaded at 25, 15 (Quick Charge II) and 10 ticks (III), three sounds, speed 3.15, Multishot, rocket at 1.6 with three wear.
- Trident: 9 ticks are too few, 10 fly at 2.5; Loyalty; Riptide only when wet, push 3.0 for level III, lift 1.2, 19 ticks of spin.
- Potions: effects, colours, healing splash, water puts out candle, campfire and fire, cloud. Pearl: 5 damage, no fall damage, not when dead. Experience, chicks.
- Fluids: source and flowing water, nearer block or pool, creative, waterlogged slab, dragon breath 3.0 to 2.5, mud, fish from a bucket.
- Eggs: heights on floor, slab, grass, beside, under a block, in water; spawner; peaceful. Mobs: name tag, 14 kinds of young, cure 3,600 to 6,000 ticks, villager with yaw, age and name kept.
- Eyes in the water: a point 0.001 of the way along decides, as in Horizon's shared `VoxelShape::clip`; 2 mm under the surface looking up misses, 10 mm hits. (Horizon's bucket code says 1e-7 in `clip_start_source`; the two disagree.)
- Chorus fruit: 16 tries with three draws each from the level's random, the way down to the ground, the two block tags, fluids, no room, cooldown (landing places from a separate `java.util.Random` in Python).
- Ender eye: place and motion bit for bit after 2, 40, 80 and 81 ticks for a far, a near and a negative place, pitch, drop or splinters, against `test/t_itemuse_eye_ref.py`; held button, off hand with enchantments, creative, no stronghold, portal frames, a summoned one.
- 36 deliberate errors (one at a time in a copy of the file), all found; for the ender eye 27 more, all found but one: without `Leye_hurt` the general rules do not hurt it either.

In the running game (own build with the lines above, offscreen, zombie 10 to 14 blocks away): bow 20 to 0 health in three shots, 3 arrows used,
3 wear; crossbow 20 to 11.1; trident 20 to 12.1; six snowballs in 21 ticks with the button held; three pearls in 41 ticks;
pearl moves 8.6 blocks; experience 0 to 0.857; a chick from an egg; one golden apple of three is gone after 40 ticks with the button held; bucket out and back,
bottle filled, cow and rocket placed; young pig from its egg; death in the middle of a draw; a bucket poured through a pig, no stone placed through it.

Wind charge at a pig 8 blocks away: 30 of 40 throws hit (1 damage and a push), 10 pass through it. That is Horizon's rule, not a miss: the target's box grows by (age - 2) / 20, and a charge that stops 0.15 to 0.2 before the box is inside the grown box a tick later, where `Aabb::clip` (horizon-core geometry/mod.rs, faces ahead of the start only) finds no entry. `t_itemuse` checks the three cases (hit at age 5, never, hit at age 6) against Horizon's `hit_margin`.
A loaded crossbow with the button held for 60 ticks does not fire; it needs a new press.

Not tried in the game: anything enchanted, potions with contents, name tag, cure (the script can only give plain items), off hand.

## Simplified or missing
- **Numbers without proof:** cooldown of wind charge and chorus fruit are the pack's, not compared.
- **Bow, crossbow, trident:** no spawned-projectile enchantment effects or statistics. Riptide's spin hits for 8 without enchantments or sweep; it ends at walls; its lift looks at blocks only; rain ignores the biome.
- **Ender eye:** no trail. No advancement or statistic. Its flight is not saved; Horizon's is not either, but a loaded one keeps its `Item` there. A press on a frame is `blkgame.s`'s. Not tried in the game.
- **Rocket:** no boost while gliding. **Lead:** not there, `passive.s` has no leash. **Boats, armour stands, item frames:** not here.
- **Eggs and fish buckets:** of `entity_data` only `id` counts, no variant, size or custom data. The animal's call comes a tick late. An egg's foal copies its parent's speed and jump.
- **Off hand on mobs:** `_iu_mob` takes it, but `_al_interact` only asks for the main hand; Horizon gives both a turn.
- **Name tag:** the plain text only, not saved, not drawn, 128 at most.
- **Cure:** the villager has no job, level, trades, gossip or type, and what the zombie had picked up does not drop.
- **Potions:** water with custom effects counts as a potion with effects.
- **Bottle at a dragon's cloud:** the player's box is 1.8 or 1.5 high, by the height of the eyes.
- Adventure mode's `can_break` and `can_place_on`, spawn protection: no. At most 32 cooldowns run at once.
- **Chorus fruit:** no world border, boats and shulkers are not in the way, no portal particles (event 46), the protection from a wind charge's fall stays.
- Particles are not drawn; their random draws are made.
