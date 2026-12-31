# explode.s and projectile.s

Tested against stubs for entities, vitals and the level, Horizon's own test values and Python models. Compared with Horizon, 0 differences (`TN=projectile_oracle tools/t.sh projectile explode pack rng jmath ray player ../test/stub_piston blocks ../test/stub_world`): 24 creeper and TNT blasts, 1024 exposures, 256 shots, 8 arrow and 11 thrown flights, 4096 atan2 pairs. No recording for shulker bullets and rocket flight. A rocket's splash (sound only) is missing. Signatures are in the comments above each `FN`. hostile.s's `_explode_as` call and HA layout match (checked by reading both sides).

- `_explode(LVL*, w1 flags, EN *source, XC* or 0, d0-d2 centre, s3 power)` -> broken cells. `_explode_as(LVL*, w1 XK cause, EN*, XC* or 0, d0-d2, s3 power or 0)`: TNT, creepers, bed, anchor, crystal, wither, skulls, fireball, wind charges, TNT minecart
- `_tnt_prime(LVL*, x, y, z, w4 fuse, w5 owner, d0 direction)`, `_tnt_light(LVL*, x, y, z, w4 owner)`, `_tnt_tick`
- `_proj_new`, `_proj_throw(LVL*, w1 type, PS*, s0 pitch offset, s1 speed, s2 uncertainty)`, `_proj_shoot`, `_proj_shoot_from`, `_proj_shooter(EN*, PS*)`, `_proj_set_arrow(EN*, Power, Punch, Flame, Piercing, critical, pickup)`, `_proj_set_item`, `_proj_mob_arrow(EN*, HA*)`, `_proj_hurl`, `_proj_bullet`, `_proj_rocket`, `_proj_boost(vel, look)`, `_proj_tick`, `_proj_hurt`, `_proj_touch(EN*, w1 creative, w2 player id)` -> 0 leave, 1 give, 2 remove only, `_cloud_spawn`

## What main.s must do
1. After `_pack_open`, `_jm_init`, `_ent_init`: `_proj_init` (it calls `_xpl_init`).
2. Set `_xpl_player_id`, and `_xpl_cb` to an XC whose XC_PLAYER points at an XP. Refresh XP every tick, then add XP_PUSH to the player's velocity and clear it.
3. `_hostile_arrow = _proj_mob_arrow`. Keep `_xpl_rules` in step with the game rules.
4. Fill `_proj_hooks`: PH_EFFECTS (potions), PH_XP (bottles), PH_TELEPORT (pearls), else those do nothing. Knockback resistance is 0 without XC_KBRES and PH_KBRES.
5. `_proj_touch` for arrows near the player. 1: give EN_STACK and remove the arrow. 2: only remove it.
6. Gliding with a rocket: `_proj_boost` each tick.

## Not there
Fishing bobber (it is in `fishing.s`), a loyal trident dropping when its owner is gone, team rules, shield blocking. A potion's cloud makes its own particles (`Lct_puffs`, Horizon's `cloud_client_tick`, checked in `t_projectile.s`; its random numbers are not the game's). Other particles, stars and block reactions (target, bell, candles, pots) are hooks. Simplified: rain on an arrow ignores the biome, `_xpl_move` has no world border, entity collision or stuck blocks, searches stop at about 255 entities. The wither spawn's power of 7 has no source line in Horizon.
