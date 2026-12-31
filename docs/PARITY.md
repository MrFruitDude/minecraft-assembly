# Parity with Horizon: design for the new modules

Read `docs/CONVENTIONS.md` and `docs/API.md` first. This file adds the second stage: all vanilla blocks, items, survival, crafting, enemies, multiplayer. `src/inc/parity.inc` holds the new layouts. Only the lead edits `contract.inc`, `parity.inc`, `macros.inc`, `main.s`, the `Makefile`, `API.md` and this file.

## Rules for this stage
- **The spec is `reference/horizon`** (commit 20fba7c, Minecraft 26.4.1, protocol 779), then its parity harnesses (`tools/test_*_parity.py`). `docs/architecture.md` there maps features to files. Never write ids, packet layouts, constants or formulas from memory: find them in the source and name the file you took them from in the function's header line.
- **You own only the files your brief names.** The tree is shared by many agents at once and is not committed: never run `git checkout`, `git stash`, `git clean` or `make clean`, and never delete or reformat files you did not create. Build only in your own `build/t_<module>/`.
- No cargo, no installs, no Java, no network, no windows, no subagents, unless your brief says so.
- Everything the game runs is assembly (and the Metal shader). Python and Java are for preparing data and for tests only.
- Nothing derived from the player's install goes into the repo. It lives in `build/` or the player's own folder.
- If something you depend on does not exist yet, code against the interface below and test with a stub under `test/stub_<name>.s` that you own. Put the real symbol names in your code.
- Say exactly what is ported, simplified and missing. Do not call something exact unless a fixture from Horizon or a value in its tests proves it.
- Report format: exports (signature, one line each), what you tested with which numbers, what is simplified or missing, what `main.s` must do to use it. Under 60 lines.

## Data pack
`build/pack/26.4.1.pack` (tests and development), later the player's data folder. `pack.s` maps it. Every id in memory is vanilla's registry id: block states, blocks, items, entity types, sounds. **Never hardcode a numeric id.** Look it up by name once at init and keep it in your module's data.

pack.s (all MT after `_pack_open`):
- `_pack_open(cstr path)` -> 0, or -1 (missing, wrong magic, version, or a section out of bounds)
- `_pack_sec(w0 section, u64 *bytes or NULL)` -> pointer
- `_pack_str(w0 offset)` -> cstr
- `_blk_find(cstr name)` -> block id or -1. `_item_find(cstr)`, `_ent_find(cstr)`, `_snd_find(cstr)`, `_eff_find(cstr)`, `_ench_find(cstr)`, `_biome_find(cstr)` likewise
- `_reg_find(cstr registry, cstr name)` -> id or -1. `_reg_name(cstr registry, w1 id)` -> cstr or NULL
- `_st_rec(w0 state)` -> ST*. `_item_rec(w0 item)` -> IT*
- `_st_find(cstr)` -> state id or -1, from `minecraft:oak_log[axis=x]`; missing properties take the default state's values
- `_st_get(w0 state, cstr prop)` -> value index or -1. `_st_get_str(w0 state, cstr prop)` -> cstr or NULL. `_st_with(w0 state, cstr prop, cstr value)` -> state, unchanged if it has no such property or value
- `_tag_find(w0 registry, cstr name)` -> TG index or -1. `_tag_has(w0 tag, w1 id)` -> 1 or 0 (binary search)
- `_lang_get(cstr key)` -> cstr or NULL
- `_json_file(cstr name, u64 *len)` -> text or NULL

String lookups are slow: do them at init, never per tick.

## Level (level.s, from the world migration)
- `_lvl_get(LVL*, w1 x, w2 y, w3 z)` -> state id; air outside the world or in missing chunks
- `_lvl_set(LVL*, w1 x, w2 y, w3 z, w4 state, w5 UPD_* flags)` -> old state or -1. The only way anything changes a block
- `_lvl_loaded(LVL*, w1 x, w2 z)` -> 1 or 0
- `_lvl_light(LVL*, w1 x, w2 y, w3 z)` -> sky<<4 | block
- `_lvl_height(LVL*, w1 x, w2 z)` -> y above the highest motion-blocking block
- `_lvl_be(LVL*, w1 x, w2 y, w3 z)` -> BE* or NULL
- `_lvl_schedule(LVL*, w1 x, w2 y, w3 z, w4 block, w5 delay)`: a scheduled tick
- `_lvl_sound(LVL*, w1 sound event id, d0 x, d1 y, d2 z, s3 volume, s4 pitch)`
- `_lvl_event(LVL*, w1 event, w2 x, w3 y, w4 z, w5 data)`: vanilla level events (particles, sounds)
`test/stub_level.s` provides all of these over a 64x128x64 array at x,z -32..31, y -64..63 for unit tests. It is the lead's: do not edit it. `_stub_level` is its LVL, `_stub_calls` counts sound, event and schedule calls.

## Items and entities
- item.s: `_item_comp_retain(CM*)`, `_item_comp_release(CM*)` (NULL is fine), `_item_same(const SK*, const SK*)` (item and components, damage included), `_item_max(const SK*)` -> stack limit
- entity.s: `_ent_spawn(LVL*, w1 type, d0 x, d1 y, d2 z)` -> EN* or NULL, `_ent_remove(EN*)`, `_ent_by_id(w0 id)`, `_ent_each(LVL*, fn, ctx)`, `_ent_in_box(LVL*, const double box[6], EN **out, w3 cap)` -> count, `_ent_hurt(EN*, w1 damage type id, s0 amount, EN *attacker or 1 for the player or 0)` -> 1 if it took damage, `_ent_drop(LVL*, const SK*, d0 x, d1 y, d2 z)` -> EN* item entity
- vitals.s: `_vit_hurt(VT*, w1 damage type id, s0 amount, EN *attacker)` -> 1 if damaged

## Oracle fixtures
One agent owns `tools/oracle2` and generates fixtures for everyone into `build/fixtures2/` (never the repo: some derive from the player's data). To request one, write `docs/oracle/<module>.md`: which Horizon function, which inputs, and the record layout you want (little-endian, fixed size). Keep working meanwhile. Tests print SKIP when a fixture is missing.
