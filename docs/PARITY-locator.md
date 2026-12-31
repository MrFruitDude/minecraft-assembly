# Locator bar

Source: `src/locator.s`. Horizon: `locator_bar.rs`, `gi/locator_bar.rs`.

## What it does

- Reads packet 142 (track, update, untrack; a block, a chunk or only a direction) into a table of 4,096 places.
- Shows a dot for every place within 60 degrees of the view, and an arrow when it is above or below the picture.
- Takes the dot pictures from the player's own files (`waypoint_style/*.json`), resource packs included, with the "missing" picture for a style that is not there.
- Picks the bar over the hotbar as Horizon does: places first, but the experience bar for 100 ticks after experience changed, and while an enchanting table or an anvil is open; a mount's jump bar when jumping.
- Creative players and spectators see it too.

In a world of one's own nothing sends places, so the bar never shows there. This is so in Horizon as well.

## Calls

| Call | When |
|---|---|
| `_loc_on_waypoint(ctx, fields, id)` | packet 142 (`rm_on` in remote.s) |
| `_loc_clear()` | leaving, a new connection, configuration; not on respawn |
| `_loc_tick()` | once a client tick while on a server |
| `_loc_camera(eye, fov)` | after `_view_camera` in main.s |
| `_loc_hud(part)` | from `_ui_hud`, through the pointer `_ui_loc` |
| `_loc_reload()` | after `_gui_reload` in rpload.s |

Wiring for main.s, rpload.s, screens.s and the Makefile: `build/patches/locator.patch`.

## Tests

`sh test/locator.sh` (about 8 s). `test/locator_ref.py` is a second implementation in Python.

| Compared | Count | Wrong |
|---|---|---|
| packets through the game's own decoder | 10,181 | 0 |
| views (27,563 dots and arrows) | 2,007 | 0 |
| colours | 1,511 | 0 |
| painted bars, 506 pictures texel by texel | 47 | 0 |
| ticks | 1,004 | 0 |
| which bar is on the HUD | 73 | 0 |

## Not tested

- The game itself with packet 142. `test/remote_dims.py` sends it from a stand-in server to the client's code without the game: places
  appear in the right order and colour, the player's own is hidden, and all are gone after configuration.

## Memory

About 0.9 MB of zeroed tables, only touched once a server sends places.
