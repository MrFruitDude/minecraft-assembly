# Statistics

`src/stats.s`: vanilla's statistics of the player, in `players/stats/<uuid>.json` of the world. Ported from `reference/horizon`: `horizon-gameplay/src/stats.rs`, `horizon-client/src/game/interface/stats.rs`, and the award sites in `horizon-client/src/game/`. Every change goes on to `_sb_stat`, so scoreboard criteria count with it; nothing else may call `_sb_stat`. On a server all calls do nothing.

Numbers: `SBT_*` (types) in `score.inc`, `STC_*` (custom statistics) in `stats.inc`. A module that is also linked without stats.s includes `statweak.inc` at its end.

## Interface
```
_stat_init()                      once, after _gc_init and _sb_init
_stat_open(cstr player's name) -> 1 when a file was read      after _sb_open
_stat_save() -> 0 or -1           beside _sb_save
_stat_close()                     after _sb_reset
_stat_tick(PL*, w1 STT_*)         every tick, after _player_tick: times and distances
_stat_paused()                    a tick in which the world stands still
_stat_add(w0 SBT_*, w1 id, w2 n)  any statistic. _stat_custom(w0 STC_*, w1 n) a custom one
_stat_reset(type, id), _stat_get(type, id) -> w0 value, w1 1 = has an entry
_stat_json(u64 *len) -> malloc'd text of the file

; for the places where something happens
_stat_used(w0 item)   _stat_broke(w0 item)   _stat_crafted(w0 item, w1 n)
_stat_dropped(const SK*)          thrown by hand: item count and "drop"
_stat_taken(EN*, w1 item, w2 n)   goes into _itement_taken
_stat_tenths(w0 STC_*, s0 amount) damage, in tenths
_stat_fall(d0 blocks)             from 2 blocks on, in cm
_stat_opened(w0 block)            its menu was opened
_stat_died(w0 entity type or -1)  goes into _vit_died_fn; calls _sb_died
```

## The patch: `build/patches/stats.patch`
main.s (life cycle, tick, death, pause; `Ldied` goes), survive.s, vitals.s, combat.s, menu.s, mining.s (new `_mine_tool`), `stats` in MODS. `_combat_block` also answers in w1 whether the shield was asked at all: Horizon counts it as used from behind too.

## Tested
- `tools/t.sh stats score blocks json nbt netbuf pack`: 0 failures. Cases of Horizon's own tests are marked H, the others are worked out by hand.
- `python3 test/e2e_stats.py build/e2e_stats` (`E2E_BIN` = a test build with the patch): the real game with keys and mouse; mined, used, picked up, placed, crafted with click and shift, taken from a furnace, dropped, jump, fall 400 cm, damage 5 with Resistance II = 30 taken and 20 resisted, absorption, food, armour, shield from both sides, totem, damage dealt 70 + 30, a kill, 50 ticks of play time, leaving, loading again, death. All passed.
- With the patch the owners' suites for combat, vitals, vithurt, mining and menu (real pack) have 0 failures.
- No file written by the original game was compared.

## Not counted yet, for the owners of these places
| Statistic | Where |
|---|---|
| used: bow, crossbow, trident, fishing rod, thrown things that answer "started" | where the item is let go or thrown (itemuse.s) |
| used and custom of cauldrons, composter, flower pot, note block, bell, cake, campfire, jukebox, lectern | where `_bg_*` answers 2 instead of 1 |
| sleep_in_bed; animals_bred; fish_caught; talked_to_villager, traded_with_villager; enchant_item; target_hit; raid_trigger, raid_win | the module that does it: `_stat_custom(STC_*, 1)` |
| damage_dealt_resisted, damage_dealt_absorbed | entity.s, when mobs have both |
| swim, aviate, horse, boat, minecart distances | `_stat_tick` once those exist |

A station opened through survive.s `Lopened` is counted already; any other way to open a block's menu calls `_stat_opened(block)`.

## Simplified
- Files of old versions are not upgraded: `play_one_minute` of 1.16 stays under its old name. Unknown entries are kept.
- A damaged file is set aside and a new one begins; one that cannot be read is never overwritten.
