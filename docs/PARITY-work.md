# Workstations, maps and bundles

`src/work.s`: what the slots of a station take, what comes out, what it costs, what its buttons do; brewing and the beacon as block entities. `menu.s` knows slots and clicks and calls in through `_menu_work`. Ported from `reference/horizon/crates/horizon-client/src`: `stations.rs`, `menu.rs`, `game/blocks/stations.rs`. The interface is at the top of the file; the screens read `_work_wv` (`ui.inc`).

`maps.s`: what filled maps show, their numbers and files, banners, scaling, copying, locking. For those who draw: `src/inc/maps.inc`. From `game/blocks/maps/mod.rs`, `cartography.rs`.

`mapfind.s`: treasure and explorer maps, asked for by loot tables (`_loot_map_fn`) and cartographers (`_vil_env`). From `maps/mod.rs`, `vanillagen.rs`. Which structures were shown is kept in Horizon's own file `data/horizon_structure_references_minecraft_<dimension>.json`.

`bundle.s`: bundles: what fits, clicks, the chosen item, emptying by hand, what a destroyed one leaves. `src/inc/bundle.inc` is what a tooltip needs. From `horizon-items/src/bundle.rs`, `items/bundles.rs`, `blocks/stations.rs`, `blocks/block_breaking.rs`.

## State
| | Module test | In the game |
|---|---|---|
| Enchanting table, anvil, brewing stand | passed | passed, saved and loaded |
| Stonecutter, grindstone, smithing table, loom | passed | passed |
| Cartography table | passed | passed: larger, copied and locked maps |
| Beacon | passed | passed: layers, payment, powers, effect, saved and loaded; pictures of the beam plain, through red and blue glass, and stopped by stone |
| Lectern | passed | has its screen now (mountmenu.s, `e2e_read.py`, GUI's) |
| Maps | passed | passed: painted, larger on both tables, banner noted, saved and loaded |
| Maps in item frames (`_maps_unframed`, `_maps_crowded`) | passed | passed: marker gone with the map, 256 markers at most |
| Bundles: clicks, bar, emptying by hand, destroyed bundles and shulker boxes | passed | passed |
| Bundles: the wheel, the tooltip's contents | passed; layout by GUI (`TN=bundletip`) | passed (`test/e2e_bundletip.py`; it needs the test command `wheel`, `build/patches/wheel-main.patch`); pictures of empty, 3, 12, 14 stacks, full, hidden contents and every step of the wheel looked at |
| Bundles on a server (choice, use) | passed against Multiplayer's mock server (`test/remote_dims.py bundles`) | in `remote.s` and `play.s`; not seen on a live server |
| Select sounds of stonecutter and loom | passed | passed; on a server `remote.s` asks `_work_pick`: loom checked against the mock server, the stonecutter has no check there |
| Treasure and explorer maps | passed | passed: right places, saved and loaded; bought from a cartographer (`e2e_villagermap.py`, Villagers') |

## While a map is searched for
Horizon searches on its server thread: the world waits, the window goes on. Here only `_sg_locate` runs on a thread of its own; the tick that asked waits for it, 50 ms at first (`_mw_grace`), then it draws frames until the answer is there (`_mw_frame_fn`, which is `Lwait_frame` in main.s). Everything else, the random draws too, stays in its order on the main thread. In such a frame the player can look around and the window can change its size. It takes in no chunks and picks no block, because the tick may still use them. Keys and clicks are kept (`_cl_keep`, 512, no repeats) and count after the tick.

Leaving or closing the window waits for the end of the search and saves then, as in Horizon. Stopping it would save the chest without its map: its loot table is gone by then.

Different from Horizon: no walking, no Escape menu and no chat meanwhile (they come right after), no new chunks.

What the player types is kept for the start of the next tick (`Lsaid` in main.s), so the searches of `/loot` and `/locate` draw frames too; locate.s asks through `_mw_search`. A script says its lines at once, unless `waits` is on. Not so: lines of guests, which arrive outside a tick; `/locate biome` runs on the main thread, 0.02 s at most in five tries.

Times: 17 to 49 ms for a place nearby in the game. All others: `docs/OPTIMISE.md`.

## Tested
- `tools/t.sh work ...` (`test/t_work.s`): enchanting offers and results against recorded answers of the original game; the rest against Horizon's own test values (marked H) or worked out by hand.
- `TN=beacon tools/t.sh blockent work ...` (`test/t_beacon.s`): beacon and lectern.
- `test/t_maps.s` with `test/maps_model.py`: eleven maps of all scales over a made-up world, pixel by pixel against a second implementation; files written and read back.
- `test/t_mapfind.s` with `test/mapdraw_model.py`: the picture of a coast against a second implementation; search, components and the list of shown places against values worked out by hand. The structure search itself is structure.s and has its own test.
- `python3 test/e2e_wait.py OUT`: a chest and a cartographer with and without frames inside the tick. Test builds have `waits ON X Y MS` for scripts (off by default) and check after every such frame that level, entities, block entities nearby, player, menu, inventory and vitals are as before; `waitmap FILE` lists every changed variable of the program.
- `test/t_bundle.s` with `test/bundle_model.py`: 300,000 random clicks, choices, uses and pictures against a second implementation with exact fractions, every line equal, sounds and their pitch included.
- `python3 test/e2e_bundle.py OUT [once]`: bundles with the mouse and by hand, in lava, saved and loaded; the select sounds.
- `python3 test/e2e_mapframe.py OUT`: maps and item frames.
- `python3 test/e2e_say.py OUT`: `/loot` and `/locate` said at once and kept for the tick: same map, same distances, lines in their order, none lost at the end.
- `test/t_keep.s`: keys and clicks kept meanwhile.
- `python3 test/e2e_work.py OUT [enchant anvil brewing others beacon maps]` and `python3 test/e2e_treasure.py OUT` (`E2E_BIN` = a test build): the real game with mouse and keys. The second compares with what a real server answered to `/locate`.
- After `e2e_work.py` the save has the real advancements `story/enchant_item`, `nether/brew_potion`, `nether/create_beacon` and `nether/create_full_beacon`.

## Missing or simplified
- Starts that the original game's own maps have marked (`references` in its chunks) are not passed over; those Horizon noted are.
- A bundle inside a bundle forgets which of its items was chosen; Horizon remembers it until the world is closed.
- Mods' own bundle components are not known.
- Maps in item frames put their marker on the map only for guests of a shared world, as in Horizon.
- Decorations and map data that mods register are not kept.
- A server's maps: remote.s calls `_maps_remote` for packet 53; a run with a real server is Multiplayer's and still queued.
- Hosted worlds: a beacon gives guests its powers through `_srv_each` (serve.s; without it nothing happens). Pathfinding tested that and the loom with a guest.
- Hosted worlds: a guest's choice in a bundle does not reach `_bdl_select` yet (serve.s).
- Hosted worlds: `_maps_tick` runs for the host only, so guests' maps are not painted.
