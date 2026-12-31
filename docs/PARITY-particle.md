# Particles (src/particle.s, src/partwire.s)

Horizon commit 20fba7c. `hr/` is `reference/horizon/crates/horizon-client-render/src`, `hc/` is `horizon-client/src`.
`particle.s` makes, moves and draws them and knows nothing of the game; `partwire.s` joins it to the game.

## Where it comes from

| What | Horizon | Here |
|---|---|---|
| The engine: limits, the 129 types, movement, light, quads | `hr/particles.rs`, `hr/particles/*.rs` | `_pt_add`, `_pt_create`, `_pt_tick`, `_pt_quads` |
| Blocks around the player (random display ticks) | `hc/animate_tick.rs` | `_pt_animate`, `_pt_campfire` |
| Level events | `hc/game/interface/level_particles.rs`, `hc/game/blocks/*` | `_pt_level_event` |
| Breaking and hitting a block | `hc/game/blocks/block_particles.rs` | `_pt_break`, `_pt_crack` |
| Explosions | `hr/particles/explosions.rs` | `_pt_explosion`, `_pt_on_explode` |
| Server packets | `hc/game/network/lan_particles.rs` | `_pt_on_particles`, `_pt_packet` |
| Entity events, effects, sprint, landing, eating | `hc/game/mobs/*`, `hr/effects.rs`, `hc/game/interface/client_ambient.rs` | `_pt_entity_event`, `_pt_swirl`, `_pt_sprint`, `_pt_land`, `_pt_eat` |
| Splash | `horizon-world/src/water_splash.rs` | `_pt_splash` |

Limits as in Horizon: 16,384 alive, thinned out above 12,288; the option all / decreased / minimal; 32 blocks away at most
unless the type or the packet says otherwise. Pictures and lists are read from the player's own jar at start.

## Interface for main.s

- `_pw_init()` after `_gfx_init`, `_cl_init`, `_passive_init` and whatever sets `_ent_gone_fn`.
- `_pw_tick(PL *, HT * or 0)` once a game tick, `_pw_quads(FP *, PL *, s0 partial tick)` once a frame before the frame is
  sent, `_pw_leave()` when a world is left, `_pw_hit(EN *, w1 bits of _combat_last)` after the player's hit.
- `_pw_reload()` between two frames after `_model_init`, for another resource pack. Living particles vanish.
- `_pt_level(w0)`: the option, 0 all, 1 decreased, 2 minimal. `_pt_count()` -> how many live.
- Hooks it sets itself: `_se_particles_fn`, `_passive_event_fn`, `_blk_note_fn`, `_blk_ore_fn`, `_ent_gone_fn` (chained),
  `XC_FX` of the explosions. All other exports are described where they stand in `particle.s`.
- `PQ` is 64 bytes per quad: centre from the camera, tile or atlas, corners, colour, light, UV.

## Tests

`D="../test/stub_level blocks pack player jmath rng assets json model textures"`; the Python parts run with
`uv run --no-project --with pillow --with numpy python3`.

- `tools/t.sh particle $D`, then `test/particle_ref.py`: a second implementation in Python. 654 scenarios, 162,984
  states and 15,761 quads, bit by bit. Atlas the same as in the jar.
- `test/emit_ref.py write`, `TN=emit tools/t.sh particle $D`, `test/emit_ref.py` (after the first test, whose
  `dump.bin` it reads): the emitters against a second implementation: which particles, all their numbers, the state of
  the four randoms after it, the sounds. 95 groups of cases, 282,687 particles of 127 types, 1,715 sounds, no
  difference. Not seen: `item_snowball` (not in this version's registry) and `elder_guardian` (a face, no particle).
  The two implementations are by the same author, from Horizon's source: a passage read wrongly twice would not show.
- Not compared: `_pt_elder`, event 3015 with a vault, honey (entity events 53 and 54), and all of `partwire.s` (when
  dust, crumbs, swirls and landing dust are made, the rain test). `partwire.s` was only watched in the game.
- `test/ptpack.py`, `TN=ptpack`: odd resource packs (large, broken, too many pictures), with guarded malloc. The tables
  have no guard; that nothing writes past them rests on the limits in the code.
- `TN=ptbench`: cost.
- `sh test/ptoff.sh`: a level without the player (`_pt_off`) shows nothing, not even a tick later. Needs `level-b1.patch` and
  `level-b1-particle.patch`.

## Cost (M-series MacBook, one run on 2026-12-28 before the last changes to atlas and lists, stub level)

| Alive | Tick | Frame, all drawn | Frame, only those in view |
|---|---|---|---|
| 0 | 3 ns | 1 ns | 1 ns |
| 1,000 | 7.7 µs | 6.1 µs | 3.4 µs (283 quads) |
| 16,019 | 133 µs | 107 µs | 64.5 µs (4,656 quads) |

Random blocks around the player: 18 to 20 µs per tick. Start: 11 ms. Memory: 8.9 MB, 8 MB of it the records, and 2 MB for
the quads. Nothing is computed or sent when nothing lives.

## Left out or simpler

- Not done: warden digging, cracks by a creative player on a server. Ravagers have no particles of their steps in Horizon.
- Trial spawners and vaults make their own in `trial.s`: read against `trial_visuals.rs`, the same conditions, numbers and
  order. They draw from a random of their own there, not from the level's.
- Witch (`_pt_witch`, entity event 15): Horizon shows it only on a server's client, Minecraft also in its own world, and so
  do we, there with the engine's random. Needs `witch-spit.patch` in `hostile.s`.
- Llama spit (`_pt_spit`): for a server's by `_pw_spawned` (same patch, `remote.s`). Llamas do not spit in our own worlds
  yet; whoever makes them spit calls `_pw_spawned(EN *)` once the spit has its velocity.
- Sculk bloom: the souls are made in `sculk.s`, charges on their way and their end by level event 3006.
- Effects and sprint dust of all other creatures come from `pw_other` in `partwire.s` (order and randoms as in
  `client_ambient.rs`); it knows `E_NEFF` and `E_EFF` of `entity.s` by number. On a server they have no effects yet: `remote.s`
  drops the list that `_pt_sw_read` reads.
- Glow squids' sparks and ink and the trail of a fast dolphin come through `_awater_pt_fn`.
- `pw_other` passes 3 and 4: breezes (`_pt_breeze`) and thrown eyes of ender (`_pt_eye`), before the sprint dust as in
  Horizon. They read `HD_A` and `HD_FUSE` of `hostile.s` and `EY_SET` of `itemuse.s` by number (`M_POSE`, `M_JUMPED`,
  `M_EYESET`). A summoned eye without a target leaves no trail, as in Horizon. On a server neither is tested.
- Noxious gas does not look for a free line of sight. The far sound of a firework has no delay.
- Light is looked up once per tick. Items in server packets show their default look.
- Smoke of the food on a campfire is made as soon as `blockent.s` gives campfires four slots (`BE_NITEMS` 4); it has no
  row for them yet. Gateways show no faces (0).
- Rain on a block is `_wx_rain_at` of `weather.s`; without that module it is always dry.
- The upper half of tall grass takes the colour at its own block. Blocks as debris of an explosion have no options.
- The pitch of level events that are only a sound is made by `soundev.s`; here the draws are kept in step.
- `x` to the power of 3 goes through libm's `pow`.
- `_pt_sw_read` (a server's effect particles on an entity) is compared, but nobody calls it yet. Of dust it keeps the
  colour, not the size.
- Records: 32,768 living and waiting together. More than that in one tick are lost (`G_LOST`). At most 64 trackers, 32
  explosions a tick with 16 kinds of debris, 16 fireworks.
- Resource packs: 768 pictures; one 2048 wide or more, or with a frame taller than 512, is left out.
