# itement.s (dropped items, orbs, falling blocks)

Compared with Horizon bit for bit, 200 ticks each: 6 item runs, 3 orb runs, 6 cow runs (entity.s). Falling blocks and merging by rule. Saving is in entsave.s.

- `_itement_init()`, `_ent_drop(LVL*, const SK*, d0-d2)` -> EN* or 0 (copies the stack, delay 10, random throw), `_item_throw(LVL*, const SK*, const PL*, w3 any direction)` (delay 40)
- `_item_pop(LVL*, x, y, z, w4 item, w5 count, w6 dir or -1)`, `_item_pop_stack(LVL*, x, y, z, x4 SK*, w5 dir or -1)`
- `_xp_spawn(LVL*, w1 points, d0-d2)`, `_xp_one`, `_fall_spawn(LVL*, x, y, z, w4 state, s0 damage per block or -1)`, `_itement_pickups(LVL*)`
- `_itement_uuid` (16 bytes); hooks `_itement_taken(EN*, item, count)`, `_itement_survive(LVL*, x, y, z, state)`
- What is picked up flies to its taker: `_itement_pickups` calls `_take_fn` (`take.inc`) for a whole stack or an orb, not for a part. `_itement_pop(const EN*)`, in `_take_pop`: the sound of a pickup by anybody else, at the thing. `test/t_itement.s` Ttake; 9 planted mistakes, all noticed

## What main.s must do
1. `_itement_init` before saved entities load.
2. Each tick: set G_PFLAGS (EPF_SPECTATOR 1, EPF_CLIMBING 2, EPF_CREATIVE 4), `_ent_tick_all`, then `_itement_pickups`.
3. `_ent_set_player`; the player's UUID goes to `_itement_uuid`.
4. `_blk_fx[FX_FALL] = _fall_spawn`, `_blk_fx[FX_POP] = _item_pop`, `_passive_orb_fn = _xp_spawn`.

## Not there
Contents of a destroyed container item, fire resistance from a component, Mending, block-entity data of falling blocks, world border, solid entities (boats, shulkers), riding, leashes, bouncing on beds (no data in the pack), enchantment protection, armor wear, totems and blocking of mobs. Not tested: honey slide, spider climbing, freezing, rain, farmland, levitation, regeneration, wither.
