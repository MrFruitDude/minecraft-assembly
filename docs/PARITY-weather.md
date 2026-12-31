# Rain and snow (src/weather.s)

Horizon commit 20fba7c. The cycle of rain and thunder, with its levels, is `_gc_tick` in `gamecmd.s`; the dark sky, fog and
clouds are `sky.s`; lightning is `lightning.s`. This file is what falls, and what it does.

## Where it comes from

| What | Horizon | Here |
|---|---|---|
| Columns: numbers of each column, movement, fade, light, order | `horizon-client-render/src/weather.rs`, `horizon-client/src/game/interface/frame_geometry.rs` | `_wx_columns`, `_wx_quads` |
| Splashes, smoke on hot blocks, the last one for the sound | `horizon-client/src/game/interface/render_tick.rs` | `_wx_tick`, then `_se_rain` |
| Rain, snow or nothing at a place | `horizon-world/src/worldgen/biome_temperature.rs` | `_wx_kind` (the temperature is `_dc_warmb` of `decorate.s`) |
| Is it raining on this block | `horizon-world/src/level/weather.rs` | `_wx_rain_at` |
| Ice, snow layers, cauldrons: which column, and when | the same file and `level/ticks.rs` | `_wx_chunk`, `_wx_precip`, then `_blk_precip` of `blocktick.s` |

## Interface

All through `partwire.s`, so `main.s` has nothing to call:

- `_pw_reload` -> `_wx_reload()`: pictures from the player's own jar or resource pack; the first call sets everything up.
- `_pw_tick` -> `_wx_tick(LVL *, const double eye[3])`, `_pw_quads` -> `_wx_quads(FP *, s0 partial tick)`, `_pw_leave` -> `_wx_leave()`.
- `level.s` calls `_lvl_chunk_fn(LVL *, chunk *, w2 random ticks)` for each chunk that ticks, before its sections. `_wx_reload` sets it.
- For others: `_wx_rain_at(LVL *, w1 x, w2 y, w3 z)` -> w0, fits `FX_RAINAT`. `_wx_kind` with the same arguments -> 0 nothing, 1 rain,
  2 snow. `_wx_can(LVL *)` -> w0 1 when this dimension has weather.
- `build/patches/weather.patch`: the pass in `gfx.s` and `world.metal` (after the see-through particles, before the names),
  `FP_WX` and `FP_WXQUADS`, the hook and `_lvl_random_pos` in `level.s`. Without it the file still assembles and draws nothing.

## Test

`sh test/weather.sh`: 3,576 calls in a world of made-up numbers against a second implementation in Python, bit by bit; every other
world has the sea of a flat one. 8,006 columns with all their numbers, 1,589 places for rain or snow, 1,611 for `_wx_rain_at`,
76,177 draws of `_wx_chunk` with 784 columns hit (179 freeze, 31 take snow), 214 splashes, 34 calls for the sound. No difference.
Both are by the same author from Horizon's source.
Stand-ins: heights, light, blocks, biomes, `_pt_add`, `_pt_top`, `_se_rain`, `_blk_precip`, `_bx_survive`.

In the game (29 December, offscreen, `/weather rain`, a private build with the patch): rain, splashes and smoke on magma are seen,
under a roof it is dry, at a border of biomes snow falls on one side and rain on the other, the sound is asked for. With
`random_tick_speed` 1000 the cold side got a snow layer and ice, its cauldron powder snow, the warm side's cauldron water, and the
water there stayed water. After `/weather clear` nothing falls. Looked at by eye, not compared with pictures of Horizon.

`python3 test/e2e_weather.py` plays it in the real game, offscreen, in about 20 s (three runs in a row passed, 54 checks each): rain, snow, a roof, cauldrons, farmland, ice, lightning,
a desert, and the particles about creatures. It takes the build in `E2E_BIN`, else the usual test build.

A trap: until 29 December the title's picture (`panorama` in `screens.s`) cleared 8 bytes too many and with them `_lvl_chunk_fn`, so
nothing happened on the ground in the game while every module test passed. `python3 test/overrun.py` finds such writes.

A trap: `partwire.s` holds empty stand-ins for the five `_wx_*` it calls. In the same section as the calls they were bound at once,
the real ones never ran, and the linker says nothing. They stand in `__fallback` now.

## Different from Horizon, or missing

- One rectangle per column. Horizon draws only the streaks inside it, which saves fill and looks the same.
- The camera's own column is left out: its width is 0 / 0 in vanilla, so nothing is seen of it there either.
- What falls in a column is looked up again when the camera changes its block row, or every 128 ticks. A biome changed by a
  command shows up to 6 seconds late.
- Sea level: 63 in our own worlds, on a server the one it names (`PM_SEALEVEL`), -63 in its flat worlds. We have no flat worlds of
  our own (`main.s` refuses them); whoever adds them must add their -63 to `warm` in `weather.s`.
- Horizon's own switch "Weather" is not there.
