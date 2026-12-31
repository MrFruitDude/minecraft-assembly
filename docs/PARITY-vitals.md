# vitals.s and combat.s

Every compared value of Horizon's recordings (`docs/oracle/vitals.md`: armor, food, hurt, effects, launch, fall) matches. `build/t_vitals/first/` holds an older set that cannot be recorded again: keep it. Melee against a mob has no recording. Runs with the real entity.s and itement.s (`test/t_vitent.s`). Signatures are in the comments above each `FN`.

## vitals.s
- Setup: `_vit_init(VT*)` (runs `_combat_init`), `_vit_bind(PL*, LVL*, IV*)`, `_vit_seed(i64)`, `_vit_on_death(fn, ctx)`, `_vit_rules(bits: 1 keepInventory, 2 no regen, 4 no fall, 8 no drowning, 16 no fire, 32 no freezing)`
- Tick: `_vit_tick(VT*, PL*, LVL*)`, or `_vit_pre` and `_vit_post(VT*)`
- Damage: `_vit_hurt(VT*, w1 type, s0, x2 EN*|1|0)`, `_vit_hurt_from(.., x3 position)` for projectiles and blasts, `_vit_heal`, `_vit_knockback`, `_vit_ignite`, `_vit_land`
- Food and use: `_vit_exhaust`, `_vit_eat(VT*, SK*)` -> remainder id, `_vit_potion`, `_vit_use_start(VT*, hand)`, `_vit_use_stop` -> ticks, `_vit_using` -> 0 none, 1 eat, 2 block, 3 draw
- Effects: `_vit_effect(VT*, id)` -> amplifier or -1, `_vit_effect_add/remove`, `_vit_effects_clear`
- `_vit_attr(VT*, w1)` -> d0: 0 speed multiplier, 1 attack speed, 2 attack damage, 3 max health, 4 max absorption, 5 safe fall, 6 luck, 7 dig factor, 8 armor, 9 toughness, 10 knockback resistance
- XP, respawn, save: `_vit_xp_add`, `_vit_xp_levels`, `_vit_xp_reward`, `_vit_respawn(VT*, PL*)`, `_vit_nbt_write(NW*, VT*)`, `_vit_nbt_read(VT*, NV*)`

## combat.s
- `_combat_attack(VT*, PL*, IV*, LVL*, EN*)`, `_combat_last` -> 1 crit, 2 magic, 4 sweep, 8 sprint knockback, 16 weapon broke
- `_combat_pick(LVL*, eye, dir, d0, EN**)`, `_combat_reach(PL*)`, `_combat_block`, `_combat_bow_power(ticks)`, `_combat_launch(out[6], PL*, LR*, kind, s0)`: 0 bow, 1 crossbow, 2 rocket, 3 trident, 4 snowball/egg/pearl/wind charge, 5 splash potion, 6 XP bottle

## What main.s must do
1. `_pack_open`, `_jm_init`, `_vit_init`, `_vit_bind`, then set `_hostile_vt`.
2. Each tick `_player_tick`, then `_vit_tick`. Remove player.s's own landing damage: VT_HEALTH overwrites PL_HEALTH.
3. Feed `_vit_attr` into walking and digging speed, slow the player while `_vit_using()` is not 0.
4. Attack: `_combat_pick` with `_combat_reach`, compare with the targeted block's distance, `_combat_attack`. Arm swing and particles are main's.
5. Use: `_vit_use_start`, `_vit_use_stop`. Death: spawn the `_vit_xp_reward` orbs before `_vit_respawn`.
6. `_vit_nbt_write/read`; save.s already writes `Health` and `horizon_asm:fall`, avoid duplicates.

## Not there
Thorns on the player's armor (Horizon: `game/items/combat.rs`, `post_attack`), waking when hurt in bed, Spears, attack_range, minimum_attack_charge, mace smash, riptide spin, suspicious stew, ominous bottle, chorus teleport (caller), bed fall reduction, rain putting out fire, climbing check for crits, vehicles in picking, statistics. Respawn dimension, angles and forced flag are saved as overworld/0/0/false.
