# Data packs: functions, schedules, predicates

`src/func.s` reads the packs of a world and runs functions and schedules, `src/predicate.s` answers predicates. Main thread only. Both work on the trees of `src/nbtree.s`. Sources: Horizon's `functions.rs`, `datapack.rs`, `advancements.rs`, `loot/level_checks.rs`, `codec.rs`.

## Interface
gamecmd.s calls all of it; nobody else has to.
```
_fn_load()  _fn_clear()                 a world is entered, left
_fn_save() -> w0 0/-1                   data/minecraft/scheduled_events.dat
_fn_run(CX*, w1 C_*) -> x0 or HOOK_NO   function, schedule, reload, datapack; execute if|unless function|predicate
_fn_tick()  _fn_due(x0 time)            #tick and #load; what is scheduled
_fn_call(cstr id, CS*)                  one function, as that source (rewards)
_fn_list(w1 L_*, w2 i) -> cstr/0        names for suggestions
_fn_pred(cstr id) -> NT*/0              a predicate of a pack
_pred_if(cstr id or "{...}", CS*) -> w0 1, 0, -1 unknown
_pred_sel(cstr id, x1 handle) -> w0     predicate= of a selector
_pred_nbt(cstr SNBT, x1 handle) -> w0   nbt= of a selector
_pred_check(cstr SNBT, buf, n) -> w0 1, or 0 and why it cannot be one
```
New in gamecmd.s: `_gc_player()`, `_gc_kc()`, `_gc_now()`, `_gc_server(CS*)`, `_gc_swap(CX*, w1)`, `_gc_forget()`; `_gc_ent_put` writes the player too; `execute on vehicle|controller|passengers`. New in command.s: `_cmd_slots(word)`, `_cx_from()`.

## What works
`function` (names, #tags, `{arguments}`, `with block|entity|storage`), macro lines, `return`, `return run`, `return fail`, `execute store` around and inside functions, `schedule function|clear`, `reload`, `datapack list|enable|disable`, `#minecraft:load`, `#minecraft:tick`, `replace` and `required` in tags, folders and zips.

Predicates: all_of, any_of, inverted, references, random_chance, entity_scores, entity_properties, location_check, weather_check, time_check. Entities: entity_type, location, stepping_on, movement_affected_by, distance, movement, flags, equipment, slots, vehicle, passenger, targeted_entity, effects, nbt, team, entity_tags, periodic_tick, player (gamemode, level, food, recipes, advancements), sheep, cube_mob, components `custom_name`, predicates `custom_name`, `custom_data`, `villager/variant`. Places: position, dimension, biomes, light, can_see_sky, block (state ranges, nbt), fluid.

## Tested
`test/t_func.s` (`ASFLAGS=-Ibuild/gen TN=func tools/t.sh <MODS without main>`):
- 143 lines at the console of a real server, replayed tick for tick with the same packs: every answer, score and chat line is the same. The rows (`build/t_func/func.rows`, from `test/fn_rows.py`) hold the game's texts and stay in `build/`.
- By hand: a zip hides a folder's file, replacing tags, store in and around a function, an empty tag is neither true nor false, a reload in a running function, schedules saved and read again, and about 90 predicates that hold or fail on mobs that differ in one thing.
- The player's advancements in a predicate are checked only when the pack has `mcasm/advancements`. Today's pack has not, so that part has **not run**.
- Not run in the real game yet.

## As in Horizon, unlike what one may expect
- random_chance is drawn only in the predicate the command itself holds. In one that is named inside it, and in selectors, it fails.
- entity_scores fails in selectors. Conditions that need a block, a tool or a killer fail in commands.
- A predicate that names one that is missing, or itself, never holds.

## Simplified or missing
- These fail always: `structures`, `smokey`, the `state` of a fluid, a player's `stats`, `looking_at` and `input`, lightning, raider, fishing hook, named number providers, other components and component predicates of entities. An unknown key fails too.
- `periodic_tick` of the player fails. For the player `stepping_on` and `movement_affected_by` look at the block under the feet, not at the one that carries them.
- Item predicates go through the item tests of `/clear`; docs/PARITY-gamecmd.md lists those that are refused.
- Inline predicates are checked for their type and terms while typing, not for the fields of each type.
- Which packs are on or off is in level.dat (`DataPacks`, by `_save_level_get` and `_save_packs_fn`); packs of experiments stay in it as they were, but do nothing.
- No overlays, feature packs, `datapack create` or allowed_symlinks. Packs give functions, function tags and predicates, nothing else.

## Changes in the Makefile
`build/patches/func.patch`: MODS gets `func predicate`. main.s needs nothing.
