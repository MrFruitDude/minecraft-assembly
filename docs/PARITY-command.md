# Commands and options

`src/command.s` parses, suggests and runs commands. `src/options.s` keeps options.txt, the key bindings and the game rules. Layouts: `src/inc/command.inc` (messages, parsed arguments, callbacks). Everything is for the main thread.

## Setting up
```
_jm_init, _pack_open              first
_cmd_init()                       once: links the command tree, looks up names, adds one node per game rule
_cmd_new() -> CX*                 a parser with 16 MB of memory that is only touched when used
_cmd_run(CX*, KC*, CS*, text, w4 level) -> x0 result, w1 1 done or 0 failed
_cmd_suggest(CX*, text up to the caret, w2 level, KC*) -> count; _cmd_sugg(CX*, i) -> cstr; _cmd_sugg_start(CX*) -> byte it replaces from
_msg_text(KM*, buf, bytes) -> length
```
Level: 4 for a player who may use everything, 0 with commands off, 2 for a command block. Everything a CX hands out (messages, arguments, suggestions) lives until its next call. A callback must not call `_cmd_run` with the same CX: make a second one for that.

## CS: who runs it
Fill in 80 bytes: `CS_ENT` handle or 0, `CS_X/Y/Z` feet, `CS_YAW/PITCH` f32, `CS_DIM` "minecraft:overworld", `CS_NAME` shown when there is no entity, the rest 0. `CS_SILENT` 1 drops the feedback (not errors). `execute` works on copies.

## KC: what the game connects
A table of function pointers, `KC_OP + 8 * K_N` bytes. The first field is a pointer of your own that every callback gets as x0. **A NULL entry is allowed:** a command that needs it says `command.failed` and nothing else happens, so it can be filled in bit by bit.

| Entry | Call | Gives |
|---|---|---|
| `KC_LIST` | w1 list `L_*`, w2 i | cstr, NULL past the end. `L_DIMS` is needed for `in` and `if dimension` |
| `KC_LOOK` | w1 0 block 1 point, x2 f64[3] | 1 when the player looks at something (suggestions only) |
| `KC_ENTS` | w1 i | handle of the i-th entity of all levels, 0 past the end. **Players first**, then in the order they came |
| `KC_VIEW` | x1 handle, x2 KE* (zeroed) | 1 with the entity's data, 0 when it is gone |
| `KC_TEST` | x1 handle, x2 SF* | 1 when a filter fits that only the game can judge: tag, team, nbt, scores, advancements, predicate. Ignore `SF_NEG`, command.s turns the answer round |
| `KC_SAY` | x1 reader or 0, x2 KM*, w3 `SAY_*` | shows a message |
| `KC_RULES` | not a call: i32* from `_rules_init` | |
| `KC_GET` | x1 dimension, w2-w4 x y z | state, -1 not loaded, -2 above or below the world |
| `KC_SET` | the same, w5 state, x6 NBT text or NULL, w7 `BM_*` | 1 when something changed. `BM_DESTROY`: only break what is there, with drops |
| `KC_HOOK` | x1 CX*, x2 CS*, w3 `C_*`, x4 last AV* | the result of a command that command.s only parses; `HOOK_NO` when it cannot, or `_cmd_fail(CX*, KM*)` for its own error. An operation (`KC_OP`) that finds it cannot do what is asked ends the command with `_cmd_abort(CX*, cstr)`, which does not come back |
| `KC_OP + 8*K_x` | x1 handle, x2 QA* | the operations; each has its line in command.inc |

A handle is any u64 but 0 (a pointer or an id). `QA_D` is always the dimension meant. Relations between them:
- Loot: `K_LOOT` rolls and keeps the stacks, `K_LOOTAT` puts them somewhere one by one.
- Slots have vanilla's numbers (`container.0` 0, `weapon.mainhand` 98, `armor.head` 103 ...), for `K_ITEMGET` and `K_ITEMSET`.
- Clone copies block entities through `K_COPYBE`; without it only states are copied.
- `K_UPDATE` tells the neighbours after `fill` and `clone` have set everything; without it no neighbour hears of it, so `KC_SET` may update by itself.
- `K_CLOCK`: 26.4 has named clocks (`minecraft:overworld`). `CLK_*` say what is wanted.
- `K_STORE`: `execute store`, once per target after the command.

## Messages
KM: a translation key and up to 8 arguments (`KM_N`, then u64 type and value each). `_msg_text` gives plain text from the language section with `%s`, `%1$s` and `%%`; numbers are written as Java writes them. For colours, walk the arguments yourself and get the text with `_msg_lang(key)`, not `_lang_get`: the game renames keys of its language file when it loads it (`lang/deprecated.json`: 165 renamed, 477 removed), the pack does not until its builder calls `tools/pack/lang_fix.py`, and nine of the names used here are among them. `_msg_lang` works with both kinds of pack. An error with a place in the line comes as two calls: `SAY_ERR`, then `SAY_PLACE` with the text before it, the wrong rest and the whole line.

Who sees it: `SAY_ALL` for everybody (say, me), `SAY_WHISPER` one reader, gray italic (msg), `SAY_TO` one reader (your game mode was changed).

## For a hook
`_cmd_av(AV*, name)` finds an argument in the same context, `_cmd_arg(CX*, name)` in the last one, `_cmd_avname(AV*)` its name, `_cmd_ents(CX*, AV*)` -> {handle, distance squared}[], w1 count. Values: whole numbers, booleans, times, enums in `AV_I`; floats and doubles as f64 bits in `AV_I`; texts as cstr in `AV_I`; places in `AV_X/Y/Z` with the relative bits in `AV_F`; blocks and items with the id in `AV_I` and the name in `AV_X` or `AV_P`.

`version` is answered here: ten lines, values from Horizon's version.rs, also with send_command_feedback off.

What only the hook can do: `teammsg`; `execute if score|data|predicate|function|stopwatch` (the hook gives how many for `data`, 1 or 0 for the others); slots given as a slot source.

## The tree, for a client
`_cmd_node_rec(i) -> ND*` (0 past the end), `_cmd_node_net(ND*) -> x0 the argument type's network name, w1 NP_* (which properties follow), x2 their value, x3 the name of the suggestions it asks the server for or 0, x4 the name to send`. The names are vanilla's, also where the table here has another one (`targetPos` for the blocks of data, item and store). ND_* and NP_* are in command.inc. The packet itself: `_cmd_packet`, docs/PARITY-gamecmd.md. The children of `datapack` and `scoreboard players` stand in vanilla's order.

## Options
```
_opt_new() -> OPT*, _opt_free, _opt_load(OPT*, path), _opt_save(OPT*, path), _opt_parse, _opt_text, _opt_reset
_opt_find(key) -> index, _opt_i/_opt_d/_opt_s(OPT*, i), _opt_set_i/_opt_set_d/_opt_set_s/_opt_set_text
_key_count, _key_info, _key_opt(i), _opt_key(OPT*, i) -> macOS key code, 256 + button or -1, _opt_conflicts
_rule_count, _rule_find(name), _rule_info(i) -> RL*, _rules_init(i32*), _rule_set(i32*, i, value)
```
Load and save refuse any path with `.minecraft/` or `/minecraft/` in it: the player's own files stay untouched. Give a path in our own data folder.

## Tests
`tools/t.sh command options jmath` uses the small made-up pack `test/stub_cmd.s`. `ASFLAGS="-Wa,-defsym,REALPACK=1" tools/t.sh command options jmath pack` runs the commands with the real pack and looks up every message. `tools/t.sh options`.

## Simplified
- Components of items, particle options, text components and inline modifiers and loot tables are accepted as any valid SNBT: a wrong field gives no error here. The game gets the text, so the error comes when the command runs, not while it is read.
- Text components (`src/compres.s`, `_comp_text(cstr SNBT, x1 for whom or 0) -> tag, bytes`): tellraw, title, and names, prefixes, suffixes and fixed number formats of scores and teams put in what selectors, scores and data say, with their separators, `interpret` and `plain`; a wrong selector is refused before anything is said, also deep inside. `hover_event`, `click_event` and `insertion` stay, also in `extra` and `with`, and tellraw hands them to the chat (chatlink.s). Values of Horizon's text_commands_tests.rs and about 40 worked by hand: `Words` in test/t_func.s, 14 planted bugs seen.
- Not resolved: signs with commands of an operator and text displays when they are loaded; `item name` and `item lore` with an entity. A guest of an open world gets a tellraw as text with colors, without hover and click. As in Horizon only names of mobs and the dragon have the team's style, the hover and the UUID; the game gives them to every entity. Display names are compared byte for byte.
- A chat line is cut at about 1024 bytes.
- `/recipe` counts recipes, not displays. An entity's name in a message is plain text.
- Item predicates: the positions of errors and the suggestions are coarser.
- `\N{name}` in SNBT takes any name. `type=#tag` with an unknown tag finds nothing.
- Selectors in say, me and msg become plain text; an item's own name is not shown in `[name]`.
- Clone: no pass of barriers before the copy and no copied scheduled ticks; copied barriers count.
- Random order (`@r`, `sort=random`) uses the system's generator, not the level's.
- A command that starts more than `max_command_sequence_length` others fails; vanilla stops silently.
- `options_fixes` for options.txt older than data version 5141 are not ported.

## Missing
bossbar, compute, stopwatch, `datapack create`, random, ride, rotate, spectate, tick, forceload, fillbiome, spreadplayers and the server's own commands.

## /place (`src/placecmd.s`)
`_plc_run(CX*, w1 C_PLACE_*, x2 LVL*, w3 the source is in it)`, for `gc_hook` of gamecmd.s; `_plc_list(user, list, w2 i)` names the game's templates.
Horizon: `administration/commands/place.rs`. The placing is `_grow_feature` (grow.s), `_sg_place_jigsaw` and `_sg_place_structure` (sgplace.s),
`_tm_get` and `_tm_place` (strblock.s), all weak: without sgplace.s in `MODS` those two forms fail. Simpler than Horizon:
- `feature`: one written out as SNBT gives `command.failed`. A feature reaches 32 blocks down and 64 up and brings no entities (an End spike has no crystals). One the
  generator does not know says `commands.place.feature.failed` in place of `command.failed`.
- `template`: only the game's own names are suggested; those saved in the world work but have to be typed.
- `jigsaw`, `structure`: the order of the chances, as told at the top of sgplace.s.

`test/e2e_place.py` (29 checks, 2 s): an igloo from a template block by block in 4 turns and mirrors, one from `structure` by its counts of blocks, the golem of a
jigsaw pool also from a command block, an oak, and what is not loaded. Not tested: a function, `structure` from a command block.

`/raid`, `/warden_spawn_tracker`, `/spawn_armor_trims` and `/serverpack` are unknown on purpose: Horizon registers them only in its developer tree (`vanilla.rs`, `build_with(true)`), and the game uses `build_with(false)`. A test build (HARNESS) has `/raid`, permission 3, with raiders.s's `_raid_command` behind it.

## Against Horizon's own recordings
975 rows of `test/t_command.s` (all but those of `/dialog` and `/place`, which are read off the source) stand beside `docs/oracle/command.md`'s recording (`build/fixtures2/command_parse.jsonl`): 969 have the same end,
error and place. The other 6 are no faults of either: 4 name recipes or advancements the recording's registry had not loaded, 2 hold an emoji, which
the recording counts as two units. Of 49 completions 6 differ only in tooltips or the leading `/`.
