# Entities of the running world (`src/entworld.s`, with `src/entsave.s`)

Joins the saved entities with the chunks that come and go around the player. It polls the chunk map once per tick, so
stream.s and world.s need no change.

## Exports
| Function | When |
|---|---|
| `_ew_open(LVL*)` -> 0/-1 | After `_sv_enter` and `_save_init`, before `_save_load_level` |
| `_ew_tick(LVL*, const PL*)` | Every tick, before `_spawn_tick` and the entities' ticks |
| `_ew_save(LVL*, w1 wait)` -> 0/-1 | Autosave (0: a job writes) and quit (1: on disk when it returns) |
| `_ew_status()` -> 1 writing, 0 saved, -1 failed | A failed batch stays in memory and is tried again after 200 ticks |
| `_ew_close(LVL*)` -> 0/-1 | In `_sv_leave`, before `_ent_clear`. -1: the last changes are not on disk. Without an open world it only forgets the fight in the End |
| `_ew_born(LVL*, w1 cx, w2 cz, const NV *list)` -> how many appeared, -1 | The entities the generator gave a new chunk, once it is in the map, main thread, between ticks. Once in a chunk's life: later calls give 0. -1: not in the map. When the batch with them is on disk, the "entities" list goes from the chunk's own record (`_save_entry_set`), so that no other program loads them again |
| `_ew_here(LVL*, w1 cx, w2 cz)` -> 1 | The chunk's own entities (saved or born) are in the level |
| `_ew_batch_fn`: `fn(LVL*)` or 0 | Runs in every `_ew_save` (also `_ew_close`), before the batch is sealed: calls `_entsave_put_file` |
| `_drg_save(LVL*)`, `_drg_leave()` (endfight.s, weak here) | The fight in the End: the first in every `_ew_save` after `_ew_batch_fn`, so nobody else has to call it; the second in `_ew_close` after the last batch, also without an open world |
| `_entsave_put_file(LVL*, name below the world's folder, malloc'd bytes, length)` -> 0/-1 | The whole file joins the batch; length 0 removes it. Its folder must exist. -1: the bytes stay the caller's. No CKCALL inside a CKCALL when testing it |
| `_entsave_recover(LVL*)` -> 0/-1 | Before a world opens, after `_save_dim` for each dimension: finishes its journal. Only while no level is open |
| `_ew_slept()` | The player died. Beds need no call: `_ew_tick` reads `_bg_sleeping` |
| `_ew_nbt_write(NW*)`, `_ew_nbt_read(const NV*)` | In the player's compound: `horizon_asm:time_since_rest` |

`_ew_distance` (12 chunks, vanilla's default simulation distance) may follow the option. `_ew_rest` counts the ticks.

## Rules
- Entities appear when their chunk has its blocks and is within `_ew_distance`; within 8 chunks at once, farther ones for
  0.5 ms per tick and not while a save is being written (a load would wait for the disk). They go when the chunk leaves the map or is
  more than 2 chunks farther away.
- `_ew_open` takes the player's UUID from `_save_owner_ids` and gives it to entsave.s (arrows) and passive.s (pets).
- An entity in a chunk whose entities are not loaded loads that chunk. If the chunk is not in the map it is saved there and goes.
- Animals of a new chunk come once in the life of the world, when it has light and spawning is on.

## Files
They lie beside `region/` in the overworld's folder, `<world>/dimensions/minecraft/overworld/` (`_save_path`).

`asm_chunks/c.<rx>.<rz>.bin`, one per region: `MCASMCH1`, u64[1024] (bit 63 animals placed, bit 62 born, rest InhabitedTime) in the order of the region's header, u64 hash
(`_rt_hash64`) of all that. Bit 63: the animals were placed. Bits 0 to 62: `InhabitedTime`. This also covers chunks that are never
written to `region/` because nothing changed in them.

`asm_chunks/journal` exists only while a batch is written: `MCASMJ01`, number of parts, bytes, hash, then every
changed record and file in full. It appears complete or not at all; then the parts go to their places; then it is deleted. `_entsave_open`
finishes one that was left behind. A batch of one part needs no journal.

| Case | What happens |
|---|---|
| Chunk in `region/` with status `minecraft:full` and an `InhabitedTime`, no number of ours | another program made it: no new animals, its time is taken over |
| Damaged file of ours | logged; no new animals in that region |
| Damaged record in `entities/` or `region/` | left as it is; no new animals in that chunk |

## Tested
- `test/t_entworld.s` (real entsave, entity, item, pack; own chunk map): new, unloaded, returning and replaced chunks, a jump by the
  width of the map, walking off the map, dead mobs stay dead, saves while a job runs, other programs' chunks, damage, a
  folder that refuses writes, the rest counter. A forked copy is killed with `kill -9` at each step of a save: every time the
  old world or the new one, never a mix. Breaking the module in 11 ways that change its behaviour makes the test fail each time.
- The real game, `kill -9` at random moments during autosaves (`build/t_entworld/kill.py`, mobs do not despawn there): 100 kills, each
  time the 165 mobs were exactly those of one complete save, by the bits of their positions. 77 kills left a journal, which the next start
  finished. One left half a `journal.tmp`; since then `_entsave_open` removes those (tested, and with that very world). With the journal
  switched off, 19 of 20 kills left a mix.
- A world in the layout before 26.4.1 is moved by `_save_init` and keeps every mob and number.
- The real game: worlds A, B, A, B through the title keep their own mobs; six times the files were exactly the mobs at
  leaving (positions by bits). Whoever is gone 12 ticks later was a cod past 64 or a bat past 128 blocks: despawned.
- `_spawn_surface_fn` against the slow scan in the game: 139,520 columns, no difference.

**Time** (M-series, 289 to 533 chunks): `_ew_tick` 6 us, first tick of a world 13 to 17 ms, autosave 1 ms on the main thread,
the write at quit 22 to 90 ms. `_spawn_tick` in the game 43 us, with the old surface search 575 us.

`_ew_born` and `_entsave_put_file`: test/t_entworld.s, also in the run that is killed at every step of a save (file, born
entities, walking mob and region numbers are all new or all old; every second time through `_entsave_recover`).

## Different from Horizon, simplified or missing
- Horizon and vanilla lose the `InhabitedTime` of an unload when nothing else in the chunk changed. Here it is kept.
- `InhabitedTime` is not in the chunk record that save.s writes, so other programs do not see it. If save.s ever writes it, `Lforeign` needs another
  mark, or our own chunks count as another program's.
- Another program that opens our world generates the unchanged chunks again, with new animals.
- Blocks and entities are two saves. A kill between them can leave a block and the item it dropped, or neither.
- Vanilla keeps time since rest in `stats/<uuid>.json`; that file is not read or written.
- One level at a time. A second one needs the slots and regions per level.
