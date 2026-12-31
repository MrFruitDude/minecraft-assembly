# Commands in the running game

`src/gamecmd.s` connects `command.s` (docs/PARITY-command.md) to the real modules. `src/snbt.s` turns NBT text into NBT bytes. Main thread only. Tests: `test/t_gamecmd.s` (all modules but main, no window), `test/t_snbt.s`.

## Interface
```
_gc_init()                        once, after _sv_init, _al_init and _cl_init
_gc_enter(PL*, LVL*)              a world is entered. After _sv_world_load: it hands the loaded rules to the modules
_gc_leave()                       the world closes; until the next _gc_enter every line is ignored
_gc_line(cstr)                    a line the player sent: "/..." is a command (level 2 when WS_COMMANDS is set, else 0), else chat
_gc_say_fn                        .quad fn(cstr, w1 rgb): where output goes. 0 = nowhere
_gc_chat(cstr, w1 rgb)            a ready one for _gc_say_fn: _ui_chat with red and gray as font codes
_gc_suggest(cstr) -> count        for the text up to the caret, slash included
_gc_suggestion(w0 i) -> cstr      _gc_suggest_start() -> byte the suggestion replaces from
_gc_tick(LVL*)                    once per tick before _lvl_tick: clocks (LVL_DAYTIME) and weather. Not LVL_TIME. Does nothing without a world of our own
_gc_apply_rules()                 after anyone but a command wrote to _sv_rules
_gc_respawn_point(world f64[3], out f64[3]) -> 1 own spawn point, 0 the world's (WS_SPAWN, or `world` when none is set)
_gc_defmode                       .long, /defaultgamemode
_gc_clock_read(w0 0 overworld 1 End, const NV* or 0)      _gc_clock_write(w0 the same, NW* or 0 to ask) -> 1: wstate.s, world_clocks.dat
_gc_tags_read(EN* or 0 the player, const NV*) -> 1 all taken      _gc_tags_write(EN* or 0, NW*): entsave.s, "Tags"
_gc_attr(w0 number, d0 value) -> d0      _gc_attr_mob(EN*, w1 number, d0 value) -> d0: a value with what /attribute did to it
_gc_attr_load(EN*, const NV *compound)   after a species has read it: records of what its "attributes" say beyond its type
_gc_attr_merge(const EN*, x1 NV *own, x2 buffer) -> x0 buffer: the records in front of the list the species wrote
_gc_attr_count(w0 EN_ID or 0) -> w0 how many records someone has. For the tests
_gc_seat                          table {pointer, bytes}, 0 at the end: what a seat swaps
_gc_turn(w0 a guest's entity id)  the player's tags and attributes and that guest's change places in the tables. Twice is as before
_gc_none()                        in a guest's turn, before they go for good: no tags, no changed attributes any more
_gc_body_tick()                   once a tick for the player whose turn it is: a new body after a death loses the modifiers
_side_start(BG*, fn, arg) -> 1/0  _side_done(BG*) -> 1/0      _side_join(BG*)      locate.s: any function on a thread of its own
_gc_popt                          u64[16], then the options: the last particle packet /particle sent (for tests)
_snbt_compound(cstr, NW*) -> 1/0  _snbt_value(cstr, NW*, name) -> type/0  _snbt_comps("[a=1,!b]", NW*) -> 1/0
_comp_ids(const NV* patch, NW* out) -> 1/0        an item's components once more, every id inside them with its namespace
_loc_start(w0 0 structure 1 biome, x1 name or wanted biomes, x2 from) -> 1 it looks      locate.s: a search on its own thread
_loc_poll() -> 1 answer ready      _loc_take(out)      _loc_stop()       _gen_free calls _loc_stop first (worldgen.s)
```

## What works
Checked against the state of the modules, with numbers worked out by hand: give (with components), clear, kill, tp (with rotation, relative), summon (with NBT), setblock (states, NBT, keep, destroy), fill (plain, hollow, over the limit), clone with block entities, time (set, add, pause, resume, rate, markers), weather, gamemode, effect, xp, damage, difficulty, gamerule, enchant, item replace, tag, attribute (get, base, modifiers), spawnpoint, setworldspawn, seed, loot (mine, give), tellraw, locate biome and execute if biome, execute (as, if block, positioned over, summon).

Also: particle (its options as packet bytes), item modify, version (ten lines), defaultgamemode, scoreboard, team, trigger, teammsg, execute store and execute if score (`docs/PARITY-score.md`).

Run once and their answer read, but not checked by state: say, me, msg, list, help, title, playsound, stopsound, loot insert/replace/kill/fish, clone masked/filtered/move, fill outline/replace, execute at/if entity/blocks/items/loaded/dimension/facing/align/anchored/rotated.

## Works in part
| What | Limit |
|---|---|
| summon | types nobody has code for are refused. Ones with health but no mind appear and stand still. NBT goes through `_entsave_summon`, so what entsave.s reads counts and other keys stay in the entity's compound |
| attribute, the player | 11 attributes, no gravity, scale, reach or step_height among them. |
| attribute, mobs | max_health, movement_speed, attack_damage (hostile types only), armor, armor_toughness, knockback_resistance, follow_range, spawn_reinforcements. Base and modifiers of all of them are saved and loaded (`_gc_attr_load`, `_gc_attr_merge`), also those a file of the game has, which `/attribute` can then remove. An animal's `random_spawn_bonus` on the follow range stays a modifier, so (16 + 2) * 1.5 = 27. What another module adds to a value by itself is no modifier here and counts as base once `/attribute` changed that value: the spawn bonuses of hostile types (as in PARITY-spawn.md), the health of a slime by its size. The base of the speed of a slime, magma cube and ravager is not saved: their modules set it. The 20 armor of a shut shulker come from its `Peek`; its modifier `covered` is read, not written. At most 256 changed attributes and 8 modifiers on each; when a chunk brings more, the rest have the values of their type. Modifiers that come from an item are not found by `modifier value get` |
| item modify | set_count, limit_count, set_damage, set_name, set_lore, set_enchantments, set_potion, set_custom_data, set_components, toggle_tooltips, filtered, sequence, lists, discard, set_item, furnace_smelt; constant, uniform and binomial numbers; random_chance, inverted, all_of, any_of. enchant_randomly and enchant_with_levels (loot.s chooses, work.s applies). The others are refused by name (exploration_map, copy_*, set_contents, modify_contents, set_fireworks). Text in names and lore is not resolved, unknown components in set_components are kept |
| `/item ... block`, `/loot insert` | how many slots a block has is `_be_slots`'s answer (blockent.s, weak: BE_NITEMS): a campfire is no container |
| ids in item components | may stand without `minecraft:` in `/give`, `/item ... with` and `set_components`: enchantments, attributes, effects, potions, tags (`#planks`), sounds, items in containers and bundles with their own components. A level outside 1 to 255 leaves that enchantment out without a word, as Horizon does. Horizon completes some of them only when it reads them, so a saved item can say `minecraft:stone` here and `stone` there: the same id. The same holds for items in the NBT of `/summon`, `/data` and `/setblock`: item.s completes them when it reads one (`_comp_full`, 363 ns for one that is complete already). Not done: ids inside `~` predicates of `can_break` and `lock` |
| item tests | refused by name: `~` tests of potion_contents, container, bundle_contents, firework_explosion, fireworks, book contents, attribute_modifiers, trim, jukebox_playable and variants; a bare `id~`; components the pack has no default for. Omitted default fields of a component are not filled in |
| particle | only the first wrong field is reported, Horizon joins all. A vibration to an entity without source_entity has another message |
| tp to another dimension | the player through `_dim_can` and `_dim_go`, everything else through `_dim_send` (dimension.s, weak: refused without it) |
| locate structure, locate biome | `src/locate.s`, over the generator, so also where no chunk was made yet. Same answers as a real Horizon server for 162 biome searches (two seeds, three dimensions) and 102 structure searches. A typed `/locate structure` or `biome` is looked for on its own thread while the game goes on; the answer counts from where it was typed. A second one takes the place of the first. Leaving the world or the dimension's generator ends it. Beside a search the longest typed line or tick took 48 us. Measured with seed 1234: 0.46 s for the longest of the recorded structures, 1.1 s for a biome, 55 s for a structure that is nowhere (`ruined_portal_nether` in the Overworld; an earlier 1.42 s was wrong); 41 s with a skip function that refuses every start, which only maps pass, on their own thread. One whose biomes the dimension lacks is now answered at once. To be looked at again when worlds of a single biome or flat ones can be opened: there more structures are nowhere. In `/execute`, functions and command blocks, and for dolphins, the game waits for the answer. A world without a generator: biomes in loaded chunks, no structures |
| locate poi | loaded chunks only, as Horizon. 105 recorded steps (90 of them questions): the same but for 6, where Horizon misses the nearest one: it looks at a section only for the first wanted state of its palette. Vanilla finds the nearest, and so do we. On the main thread: 21 to 22 ms in 33 x 33 chunks of stone up to 64 with none (t_locate) |
| advancement | `src/advcmd.s` on advance.s: grant and revoke, only, from, until, through, everything, single criteria, suggestions, selector option `advancements=`. The replies equal those of a real 26.4.1 server in 20 recorded steps (`test/adv_steps.py`; without colors, which the recording lacks). Does nothing until the pack has the row `mcasm/advancements` |
| item | the ender chest is refused |
| effect on a mob | instant health and harming are applied once |
| time | overworld and the_end have a clock, the nether has none |

A refused command prints one red line that says why, and changes nothing.

## Missing
`execute if stopwatch`. Data: `src/datacmd.s`, all of `/data` (247 recorded rows); the player's data can be read, not written, as in the game; an entity that /data changes is made anew under the same id. Functions, packs, predicates: docs/PARITY-func.md. Commands that command.s does not know at all are listed in PARITY-command.md.

## What is saved
The player's tags and attributes go with its file (`_save_hooks` 5 and 6). wstate.s and entsave.s also ask this module for:
| What | Where | Source |
|---|---|---|
| rate, partial_tick, paused of the overworld and the_end, the_end's ticks | world_clocks.dat; what a new clock has is left out | chat.rs load_world_state, save_world_state |
| command tags of entities | "Tags" of the entity, none written when there are none | Entity.saveWithoutId |

A clock of the_end that was never saved begins at the world's age. An entity has at most 1024 tags (persist.rs).

The default game mode is **not** kept, as in Horizon: `sync_level` (game.rs) writes the player's own mode into GameType with every save, and so does save.s. Nobody joins these worlds yet, so nothing uses it.

Tested: the round trip through real files with a second NBT reader (`test/gamecmd_check.py`), End clock as in Horizon's `end_clock_tests.rs`; an entity through `_entsave_put` and `_entsave_summon`. `test/e2e_keep.py` does it in the real game with a chunk's file.

## Rule -> variable
`_sv_rules` holds the values. A command changes them there and here at once; `_gc_enter` does it for loaded ones.
| Rule | Variable |
|---|---|
| advance_time, advance_weather | read by `_gc_tick` |
| mob_drops | `_passive_mob_drops`; hostile mobs through `G_LUTRULE` during their death hook |
| block_drops | `GR_BLOCKDROPS`, `_ent_g+G_LUTRULE` (inverted) |
| entity_drops | `_ie_nodrops` (inverted) |
| water_source_conversion, lava_source_conversion | `GR_WATERSOURCE`, `GR_LAVASOURCE` |
| tnt_explodes | `GR_TNT`, `_xpl_rules` bit `XR_TNT` |
| max_snow_accumulation_height, spread_vines, random_tick_speed | `GR_SNOWLAYERS`, `GR_VINES`, `GR_RANDOMTICK` |
| fire_spread_radius_around_player | `GR_FIRETICK` = not 0. The radius itself is not used |
| mob_griefing | `_ent_g+G_GRIEF`, `_passive_mob_griefing`, `XR_GRIEF` |
| block/mob/tnt_explosion_drop_decay | `XR_BLOCKDECAY`, `XR_MOBDECAY`, `XR_TNTDECAY` |
| spawn_mobs, spawn_monsters, spawn_phantoms | `_spawn_env+16` bits 1, 2, 4; spawn_monsters also `XR_NOMONSTERS` (inverted) |
| max_entity_cramming | `_ent_g+G_CRAMMING` |
| universal_anger | `_ai_world+AW_FLAGS`, bit `AWF_UNIANGER`, which the mobs asked already |
| forgive_dead_players | `_gc_off` bit `RB_FORGIVE`. `_gc_player_died(LVL*, const f64 at[3])`, called by survive.s: wolves, iron golems, endermen, zombified piglins, bees and polar bears in a box of 32, 10 and 32 blocks around the place forget the player |
| projectiles_can_break_blocks | `RB_SHOTS_BREAK`, asked in itemuse.s where a shot hits a decorated pot, a chorus flower or a dripstone |
| ender_pearls_vanish_on_death | `RB_PEARLS_VANISH`, asked in projectile.s. The host's only |
| global_sound_events | `RB_GLOBAL_SOUNDS`, asked in soundev.s for the events 1023, 1028 and 1038 |
| respawn_radius | `_spf_radius` (spawnfind.s) |
| pvp | `RB_PVP`. Nobody asks it yet: guests cannot hurt each other |
| keep_inventory, natural_health_regeneration, fall/drowning/fire/freeze_damage | `_vit_rules` |

Tested off and on at the variable or by what happens: all but natural_health_regeneration, drowning/fire/freeze_damage and block/mob_explosion_drop_decay, which are only wired.

`GR_*` are asked through `_blk_fx[FX_GAMERULE]`, which `_gc_enter` sets. `max_block_modifications` is read by command.s itself. The bits of `_gc_off` (`rules.inc`) are set while a rule is off, so 0 is vanilla's default; a module asks with `RULE_OFF reg, bit, label`. `max_minecart_speed` exists in Horizon only with the feature pack `minecart_improvements`, which is not here, so it cannot be set. Some rules are read from `_sv_rules` by the module itself with `_rule_find`. **No variable yet:** every rule not in this table: it can be set and is saved, but nothing reads it.

## Changes in the Makefile and main.s
Done, kept as a description.
0. MODS: add `command gamecmd snbt`.
1. After `_cl_init`: `bl _gc_init`, then `ADR x9,_gc_say_fn; ADR x10,_gc_chat; str x10,[x9]`.
2. Where a world has started (after `_sv_world_load` and once WS_SPAWN is set): `add x0,x19,#G_PL; ADR x1,_lvl_main; bl _gc_enter`. `bl _gc_leave` beside `_sv_leave`.
3. In `Ltick_end`, replace the five lines from `ADR x10, _sv_rules` to `str x9, [x0, #LVL_DAYTIME]` by `bl _gc_tick; ADR x0, _lvl_main`. `_gc_tick` counts advance_time itself, so both together would run time twice.
4. `Lchat`: in the player's own world only `b _gc_line` (it prints the `<name>` too). On a server the line goes to the server.
5. `Lrespawn`: `add x0,x19,#G_SPAWN; mov x1,sp; bl _gc_respawn_point` and take the place from `[sp]` instead of `G_SPAWN`. Call it before `_player_init`.
6. A new world needs `WS_COMMANDS` = 1 when cheats are on. It is 0 by default, and then every operator command is unknown.
7. `Lsky` asks only the rule advance_time whether the clock stands still. `/time pause` and `/time rate` are not seen there, so the sky may move a little between ticks.

## Language names
`tools/pack/lang_fix.py` does what the game does with `lang/deprecated.json` (477 names removed, 165 renamed; the 8805 texts become 8281). In `tools/pack/build.py`, `lang(x)`, behind the line that reads en_us.json:
```
    from lang_fix import lang_fix
    j = lang_fix(j, json.loads(x.read('assets/minecraft/lang/deprecated.json')))
```
`tools/pack/check.py` needs the same two lines (with `jar.read`) behind its `lang = ...`, or its language check fails. Of the names used in `src/`, only command.s (works with both) and `selectWorld.allowCommands` in screens.s (gets the newer text) are touched.

## Hosting a world
With guests every one of them has turns: all variables of the player are that player's then (serve.s, `_gc_seat`, docs/seat.txt). A player's
handle is `H_PLAYER | who`, `who` as in `_srv_who`: the entity id of the body, 0 the host. With one player nothing of this runs.
- From serve.s, with weak fallbacks for one player: `_srv_players`, `_srv_as`, `_srv_name`, `_srv_uuid`, `_srv_show` (comment above them in
  gamecmd.s). For serve.s: `_gc_line_as(cstr, level)` runs a line, `_gc_suggest_as(cstr, level) -> n` with `_gc_suggestion`,
  `_gc_suggest_start` and then `_gc_suggest_done()` (the host's own list stays), `_cmd_packet(level, WB*) -> 1` the body of
  ClientboundCommandsPacket. Text has no `/` in front: with one it is a command nobody knows (guest_command).
- What is done to a player runs in that player's turn: `OPTURN` in gamecmd.s, `INTURN` of command.inc for other modules (`_gc_turn_call`).
  An error in there is caught (`_cmd_catch`) and goes on outside (`_cmd_rethrow`), so that no turn is left in the middle.
- Scores: `_gc_board(handle)` is the name on the board, `_sb_me` itself for the player whose turn it is.
- What a guest sees goes through `_srv_show(who, kind, data)`: `K_*` with its QA, `SHOW_LINE`, `SHOW_DIALOG`, `SHOW_NODIALOG`.
- Selectors find the host, then the guests as they joined, then entities; a guest's body (`EF2_REMOTE`) is not a second one.
- /advancement and /recipe go through all targets and count as Tracker and advancement_subject do. /list without rights is unknown.
- The tree: argument types by horizon-command/src/network.rs, completions by lan/command_suggestions.rs, children of the root in the order of
  lan/command_order.rs, numbers breadth first. Only commands we have are in it.
Simplified or missing:
- Other operators are not told what a command did (sendCommandFeedback to operators).
- /locate of a guest answers at once, in the same tick; the host's goes on over several.
- `/damage ... by <host>` from a guest's turn names nobody: the host has no body. /tp of a guest into another dimension is refused.
- A guest has no advancements yet: `_adv_hold` stops advance.s in that turn, so /advancement changes nothing there and `advancements=` finds none.
- The completions of `/scoreboard players enable <selector>` look only at the player whose turn it is.
- The tree has 0 for the context keys of loot tables, predicates, modifiers and slot sources: only the data generator's report has them,
  and it is not there. Only a tree without rights could be compared with a recorded one.
- /publish and /unpublish are not here.
Tests: `test/t_gamecmd_guests.inc`, in t_gamecmd.s with `-defsym GUESTS=1`: two stand-in guests in the real modules, serve.s assembled with its own
`_srv_players`, `_srv_as`, `_srv_name`, `_srv_uuid` and `_srv_show` renamed (sed, see the head of the file). It writes the trees that
`test/t_cmdtree.py` compares with Horizon's recorded one and with its source. `test/guests.sh` does all
of it in one ticket. With real clients: test/e2e_serve.py, part `commands`, which comes with serve.s's step D.

## In the real game
`test/e2e_commands.py` (short form 15 checks in 1.6 s, `all` 28 in 4.8 s) and `test/e2e_rules.py` (each rule of the table on and off).
Not covered: a rule or component that only a feature pack or a data pack brings; sounds that only a resource pack names. Written both ways in
one patch (`enchantments` and `minecraft:enchantments`), Horizon lets the last key of the alphabet count; so do we up to the letter m, after it
the first in the text counts.
