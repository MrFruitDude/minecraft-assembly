# Scoreboard and teams

`src/score.s`: objectives, scores, display slots and teams, one store for a world of our own and for a server's. Main thread only. Ported from `reference/horizon`: `horizon-client-core/src/scoreboard.rs`, `fastutil_order.rs`, `horizon-client/src/game/interface/scoreboard/mod.rs`, `game/network/remote/scoreboard.rs`, `horizon-client-render/src/hud_overlays.rs` (sidebar), `tab_list.rs`. Record offsets: `src/inc/score.inc`.

**Status: in the game (main.s, remote.s, the sidebar and the commands use it). Statistics feed it through stats.s: `PARITY-stats.md`.**

## Interface

"Text" below is a finished UTF-8 cstr with section-sign codes for its styles, as `_text_*` and the name tags take it. It is good until the next call of the same function. A `who` is a score holder's name as cstr: a player's name, or an entity's UUID as text (`_sb_who`).

### Life (main.s, remote.s)
```
_sb_init()                    once, after _pack_open and the language
_sb_open() -> 1 loaded 0 new  a world of our own is entered, after _save_load_level: empties the board, reads scoreboard.dat
_sb_save() -> 0 or -1         where the world is saved. Does nothing on a server or when nothing changed
_sb_reset()                   reset_scoreboard: empty, belongs to nobody. On joining a server, leaving one, leaving a world (after _sb_save)
_sb_tick(VT*)                 once per tick in a world of our own: health, food, air, armor, xp, level
_sb_version                   .long, changes with everything that can change a drawing. Rebuild only then
```
### From packets (remote.s). x0 = the packet's fields as play.s hands them to its handlers
```
_sb_on_objective(fields)      109 set_objective       -> 1, or 0: past Horizon's limits, leave the server
_sb_on_team(fields)           112 set_player_team     -> 1 or 0
_sb_on_score(fields)          113 set_score           -> 1 or 0
_sb_on_unscore(fields)        81  reset_score
_sb_on_display(fields)        101 set_display_objective, all 19 slots
```
They replace `Lon_team`, `Lon_objective`, `Lon_score`, `Lon_unscore`, `Lon_display`, `Lboard_clear` and the TM, MB, OB, SC records of remote.s.
### For drawing
```
_sb_sidebar(SBL *out) -> x0 title or 0, w1 lines 0..15
                              top to bottom. The slot of the player's team color comes first, then `sidebar`.
                              SBL: 0 name (team style included), 8 score ("" = blank, then no ": " gap), 16 i32 value; SBL_SIZE 24
_sb_list_kind() -> 0 no list objective, 1 numbers, 2 hearts
_sb_list(who) -> x0 text or 0 when there is no score, w1 value       hearts: use the value
_sb_below(who) -> text or 0   the line below a name: score, space, objective
_sb_name(who, name or 0) -> text       prefix, name, suffix in the team's color; name 0 = who. Without a team: the name itself
_sb_team_of(who) -> TM* or 0  TM_NAME cstr (sort the player list by it, _sb_cmp16), TM_COLOR 0..15 or -1
_sb_cmp16(a, b) -> <0 0 >0    UTF-16 order (team names); _sb_cmpi(a, b) the same ignoring case (player names)
_sb_who(EN*) -> cstr          an entity's holder name; a server's players are asked by name
_sb_me                        char[128], the player's own name: "Player", or what remote.s writes there on joining
```
Order of the player list: list order descending, spectators last, `_sb_cmp16` of the team names ("" without one), `_sb_cmpi` of the names.
### Rules (combat, pushing, name tags, death messages)
```
_sb_may_hurt(own, other) -> 1/0           Entity.doTeamsAllowDamage
_sb_may_push(own, other) -> 1/0           collision rules; not whether `other` is pushable at all
_sb_invisible(who, viewer, w2 spectating, w3 invisible) -> 1/0
_sb_shows_name(who, viewer, w2 seen) -> 1 shown, 0 hidden, -1 no team: the usual rules decide
_sb_hears_death(dying, other) -> 1/0
```
### Counting. All return at once while there is no objective, and on a server
```
_sb_stat(w0 SBT_*, w1 id, w2 n)           a statistic: SBT_MINED block id; CRAFTED USED BROKEN PICKED_UP DROPPED item id;
                                          KILLED KILLED_BY entity type; CUSTOM index from _sb_custom
_sb_custom("jump") -> index or -1         at init
_sb_died()                                the player died: deathCount
_sb_killed(EN*)                           the player killed it: totalKillCount, playerKillCount, teamkill., killedByTeam.
_sb_gone(EN*)                             an entity is destroyed, not unloaded: its scores and team go
```
### For commands (gamecmd.s)
`_sb_criterion`, `_sb_objective`, `_sb_add_objective`, `_sb_del_objective`, `_sb_display`, `_sb_score`, `_sb_score_new`, `_sb_set`, `_sb_unscore`, `_sb_team`, `_sb_add_team`, `_sb_del_team`, `_sb_join`, `_sb_leave`, `_sb_member`, `_sb_next`, `_sb_index`, `_sb_comp`, `_sb_comp_free`, `_sb_literal`, `_sb_display_name`, `_sb_touch`, `_sb_pack`, `_sb_unpack`: described in src/score.s. `_sb_next` goes through objectives, holders or teams, in the table's order (`SBN_LIST`) or in the order Java streams them (`SBN_STREAM`), which is also the saved order.

Two promises to remote.s: `_sb_reset` never touches `_sb_me`; only `_sb_init` writes "Player" there. `_sb_shows_name`'s `seen` is the opposite of `_sb_invisible`, so spectators and friendly invisible team mates are in it already.

## State

### What main.s does
`_sb_init` after `_gc_init`; `_sb_open` after `_gc_enter`; `_sb_save` beside `_save_level`; `_sb_reset` before `_save_close`; `_sb_tick` after `_sv_tick`; `_ent_gone_fn` = `_sb_gone`; `_vit_died_fn` = `_stat_died`, which calls `_sb_died`.

### Where the criteria count
| Criterion | From |
|---|---|
| totalKillCount, playerKillCount, teamkill., killedByTeam. | gamecmd.s `Lcredit` -> `_sb_killed` |
| deathCount | `_stat_died` |
| an entity's scores and team end | `_ent_remove` -> `_sb_gone`; `_ent_forget` (unloading) keeps them |
| mined: used: broken: crafted: picked_up: dropped: killed: killed_by: custom: | `_stat_add` only, see `PARITY-stats.md` for what is not counted yet |

### Tested
- `tools/t.sh score nbt netbuf pack`: 0 failures. Orders of 3 tables with 1, 2 and 4 byte names, nine names in one bucket, membership, all rules, the 15 highest of more sidebar lines, number formats, list and below name, counting, packets, the limit of 1024 objectives, memory back at 0 after a reset.
- The packed board equals 632 bytes that `tools/score_order.py` builds. That script is a second port of the same Rust source and checks itself against the values in Horizon's own tests first. So for Horizon's test cases the order is Horizon's; for the rest two ports agree. No file of the original game has been compared (`docs/oracle/score.md`).
- `rm -rf build/t_score/world; TN=scoresave tools/t.sh score save world blocks nbt netbuf pack`: 0 failures. With the real save.s: an empty board makes no file; objective, slot, score, team and member come back; after the last ones are removed and saved they stay gone.
- In the game: `test/t_scorecmd.s` (commands) and `build/t_gamecmd` run it linked with everything. Not tested against a real server.

### Simplified or missing
- Texts are turned into section-sign codes when they are set. A color outside the 16 becomes the nearest one, and a changed language does not reach texts already set. Hover and click are dropped for drawing but stay in the file.
- Components are written as they came, only `{"text": x}` becomes a plain string. Horizon normalises more (color case, separators, hover), so such a file can differ in bytes, not in meaning.
- The limit of 64 MiB counts the allocated bytes of objectives, teams and members, and of the texts of scores, which Horizon leaves out; the charge per record is not Horizon's exact one.
- A tamed animal does not take its owner's team.
