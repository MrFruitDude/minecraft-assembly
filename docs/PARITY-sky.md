# Sky, fog and light of the day, clouds, lightning, beams and portals (src/sky.s, clouds.s, lightning.s, beams.s)

Horizon commit 20fba7c. Paths are below `reference/horizon/crates`; `hr/` is `horizon-client-render/src`, `hw/` is
`horizon-world/src`, `hc/` is `horizon-client/src/game`.

## Where each number comes from

| What | Horizon | Here |
|---|---|---|
| Colours, light factor, star brightness, angles by the clock | pack `timeline/day`, `timeline/moon`; `hw/environment_timeline.rs` | `Ltrackload`, `Lclock`, `Lease` |
| Constants of a dimension | pack `dimension_type/*`; defaults `hw/environment_attributes.rs` | `Ldim` |
| Sky, fog and water fog by biome | `biomecol.s` (`_bc_camera`) | read when the eye moved or a tick passed |
| Rain and thunder over all of it | `hw/environment_system.rs` `weather_maps` | `Ltables`, `Lweather` |
| Fog colour and distances | `hr/fog.rs` `setup_fog` | `_sky_eval` |
| What the eye is in | `hr/fog.rs` `camera_fog_type`, `hr/camera.rs` `NearPlane` | `Lfogtype`, `Lfluid` |
| Light map | `hr/gfx.rs` `vanilla_lightmap_pixels`, `lightmap_table` | `Llightmap` |
| Flicker, water vision, rain fog, darkness | `hr/fog.rs`, `hc/blocks/sculk.rs` | `Lsky_tick`, once a tick |
| Sun, moon | `hc/interface/frame_geometry.rs` `celestial_geometry` | `Lcelestial`, `body_vs` |
| Stars | `hr/gfx/stars.rs` | `_sky_stars`, once |
| Sunrise fan | `hr/gfx/sunrise_fan.rs` | `Lcelestial`, `fan_vs` |
| Sky disc, dark disc | `hr/terrain.wgsl` `disc_distance`, `sky_fog`, `fs_dark_disc` | `disc_vs`, `disc_fs` |
| End sky | `hr/gfx/end_sky.rs` | `endsky_vs` |
| Colour of the clouds | `hr/clouds.rs` `Input::state` | `_sky_eval` |
| Shape of the clouds: cells of 12 x 4 x 12 from the player's `clouds.png`, fancy and fast, faces 1.0 above, 0.7 below, 0.8 north and south, 0.9 west and east | `hr/clouds.rs` | `clouds.s`, `cloud_vs` |
| Shape and colour of a bolt | `hr/gfx/lightning.rs` `geometry` | `_bolt_mesh`, `bolt_vs` |
| Life of a bolt, fire, rods, copper, damage, conversions, where one strikes | `hc/entities/lightning.rs` | `lightning.s` |

The clock is the whole number `LVL_DAYTIME`, as in Horizon: colours and angles step once a tick, not once a frame.| Beacon beam: sections by the glass, turning core 0.2, glow 0.25 at 32 of 255, wider beyond 96 blocks, 2048 high | `hr/block_entity_render.rs` `beam_at`, `hc/blocks/beacon.rs` `beacon_geometry` | `beams.s`, `beam_vs` |
| End portal and gateway surfaces, 15 and 16 layers | `hr/block_entity_render.rs` `portal_cube`, `hr/entity.wgsl` | `beams.s`, `portal_fs` |
| Gateway beam, its age and cooldown | `hr/block_entity_render.rs` `gateway_beam`, `hr/block_entity_anim.rs` `EndGateway` | `beams.s` |

Sun, moon and end sky pictures come from the player's own install through `_assets_read`.

Order after the terrain, as in `hr/gfx.rs` `draw_features_after_terrain`: translucent terrain, see-through particles, clouds, rain
and snow (`weather.s`, not mine), names, hand. Bolts come with the entities, so clouds are drawn over them.

## Interface

- `_sky_init()` -> 0, or -1 when the pack lacks the timelines or a dimension type. After `_pack_open`, `_assets_open`,
  `_gfx_init` and `_cl_init`, which calls `_bc_init`.
- `_sky_frame(FP*, const PL*, const LVL*, w3 client ticks, w4 render distance in chunks, s0 seconds, s1 partial tick)`
  once `FP_VIEWPROJ` and `FP_CAMX..Z` are set. It fills `FP_SKY` (`SK` of `src/inc/sky.inc`) and still fills `FP_FOG`,
  `FP_SKYTOP`, `FP_SUNDIR`, `FP_DAY` (the sky light factor), `FP_TIME`, `FP_FOGSTART`, `FP_FOGEND` and `FP_CLOUD` (`CD` of
  `sky.inc`, 0 = no clouds).
- `_sky_far()`, `_sky_reload()`: how far the clouds reach (for the far plane); sun, moon, clouds and end sky again, for a new
  resource pack.
- `_bolt_init()` after `_al_init`; `_bolt_spawn(LVL*, w1 only to be seen, d0-d2)`; `_bolt_frame(FP*, LVL*, w2 tick, w3 render
  distance)` after `_sky_frame`; `_bolt_target`, `_bolt_mesh`. `_bolt_trap_fn(LVL*, x, y, z)`: puts down the skeleton trap's
  horse; while nobody sets it there are no traps.
- `_beam_init()` after the blocks, `_assets_open` and `_gfx_init`; `_beam_frame(FP*, LVL*, w2 tick, w3 render distance, s0 partial
  tick)` once the camera is set; `_beam_reload()` for a new resource pack. `_beam_gate_used(BE*)` -> 1 when it was ready: whoever
  sends somebody through a gateway calls it, and whoever gets block event 1 of one from a server. A beacon needs its tick
  (`_be_beacon_fn`, work2.patch): without it there are no levels and no beam.
- `_sky_eval(const SI*, SK*)`: the sums alone. `_sky_stars(f32 out[1500][4][3])` -> count.
- For others to set: `_sky_flash` (u32 ticks a lightning lights the sky, 2 for each bolt; counts itself down),
  `_sky_boss` (f32 0..1, a boss bar that darkens), `_sky_bossfog` (u32, one that makes fog), `_sky_flat` (u32).
- `FP_SKY` = NULL (menus, tests): full light everywhere, the frame is cleared to `FP_FOG`, fog from `FP_FOGSTART` to
  `FP_FOGEND`.
- Shaders: `light_color(sky, blk, u)` reads the light map. `apply_fog(c, dist, u)` takes the two distances of
  `fog_dist(world)`, which the vertex shader should pass on; `apply_fog(c, world, u)` still works.
- Nobody may call `_bc_tick` any more (sky.patch takes the call out of main.s): `sky.s` keeps the water vision, because
  Horizon lights the light map with it too. With both, the water's fog would be brightened twice.

## Cost

- The frame is cleared to the fog colour, which costs nothing on a tile renderer. The sky is drawn after solid terrain
  and before entities, so only pixels that show sky run a shader. The disc ends where the fog has swallowed it.
- The clock's tracks are evaluated when the day time changes, the light map when one of its inputs does, biomes when
  the eye moves or a tick passes, options once a tick. No lookup by name after `_sky_init` but the options.

## Against Horizon's own picture

Release a397cae (no difference to 20fba7c in sky, clouds and lightning), seed 42, 8 chunks, 1708 x 960, the same views.
Middle half of the picture, which Horizon's vignette leaves alone:

- Noon, midnight, moon, dusk away from the sun and to the side: no pixel is more than 4 of 255 off, the mean is under 1.1. Straight up
  at the sun 15% of them are off by more, darker in Horizon; its vignette is stronger in that picture.
- Towards the sun at dusk and dawn the pictures differ, because Horizon tints the fog by where the player looks and its
  free camera left the player looking south. With that direction the reference gives Horizon's colours but for its vignette.
- Clouds, fancy and fast, at tick 305: the same cells in the same places, night 0.2% of the pixels off by more than 4. They
  are grey from below at noon in Horizon too (0.7), white in fast mode.
- Bolts: same look by day and at night, both end at 64 blocks at 8 chunks.
- Horizon darkens the edge of the picture (vignette), even with the HUD hidden. Ours does not; that is the HUD's.

- Beacons (plain, and through red and blue glass; near, from below, at night), a field of End portal and a block of gateways from
  three places, a gateway's beam at the same age: looked at side by side, same shapes, colours and places. The scrolling of the
  pictures was at another tick, so no pixel count. The gateway's edge lies on the same pixel row.

## Left out

- Beams: a gateway's age is not written back when the chunk is saved; test instance blocks; at most 1024 beacons, portal blocks and gateways together.
- The End flash does not wait for the end credits, which our game does not have. Its picture and its light are in; see "Checked".
- Lightning: the horse of a skeleton trap (needs `_bolt_trap_fn`), what a converted mob keeps besides place and motion
  (effects, riders, lead, silence, age), the sculk event, cushions; at most 32 bolts are drawn; the column of a
  weather strike comes from a sequence of its own. Deserts and snow are only spared once `FX_RAINAT` is `_wx_rain_at`.
- A biome of the Nether or the End that sets a sky colour (none in the pack does), and server dimensions with attributes
  of their own: they get the overworld's.
- Horizon's own extras: HDR, distant terrain fog, `fog:false`, resource packs that replace the light map or fog.
- Ambient occlusion and emissive blocks are not touched. Of the faces' shades only those that look up and down change, by the
  dimension's `cardinal_light` (`mesher/lighting.rs` `cardinal`): `"nether"` has 0.9 for both. It is bit 8 of `LVL_FLAGS`, set by
  `_dim_set` for our own dimensions and by `remote.s` for a server's; `sky.s` makes `SK_FACES` of it, `client.s` the light on models.
  Sides of water and lava take the shade of a top as well, in whole bytes (`MVF_FLUID`, `mesher/fluid.rs` `fluid_shade`).
- Falling and pushed blocks have the overworld's shades in the Nether in Horizon too (`minecarts.rs` `emit_model_faces` has fixed
  ones), and its block particles ask for the Nether only for the colours of mods. Ours are the same.

## Maps as they are seen

`src/inc/mapdraw.inc`, included by `entmodel.s`, whose matrices and quads it uses. What a map shows comes from `maps.s`
(`src/inc/maps.inc`); without that module every map is a blank sheet. Sources: `game/blocks/maps/mod.rs`, `first_person.rs`,
`game/entities/frames.rs`, `horizon-client-render/src/hud.rs`.

- A stack with `minecraft:map_id` is held in both hands when the other one is empty, else in its own, with the arms, the
  swing, and the sheet that has a checkerboard for a known map and is blank for an unknown one.
- A map in an item frame fills the block's side, in quarter turns, lit as the frame is; in a glow frame with light of its own.
- Markers in the order of `maps.s`, only some of them in a frame. A named banner has its name below it.
- 256 maps have a place on a page of their own, 2048 x 2048, that is made when the first one is seen (16 MB). With more in
  one picture the rest is not drawn, as in Horizon. A picture is handed over again only when `MD_REV` has changed.

Different: the light of a glow frame's map is block light 13, Horizon's is 13 and an eighth (210 of 240). Maps in the
hands of other players, and in the third person, are drawn as the item, as in Horizon.

## Checked

- `test/t_sky.s` against `test/sky_ref.py`, a separate port in Python: 428 cases bit for bit, each with its 256 entries of
  the light map (noon, dusk, night, midnight, dawn, sunrise, each dry, in rain and in thunder; 8 moon phases; water, lava,
  powder snow; blindness, darkness, night vision; 3 dimensions; the End flash; 360 at random), and all 780 stars. The tick by tick part
  of `_sky_frame` is checked by its behaviour, not against the port.
- Pixels of the disc, the fan and the dark disc along their rays, in 16 rendered skies without clouds: within 2 of 255
  everywhere further than 24 degrees from the sun and the moon, whose glow lies over them, but for 5 single pixels of
  about 11000, which are probably stars.
- The End flash: 26,805 ticks of its clock (from 0, before 0, far ahead, standing still) bit for bit against the port: when it
  starts, how long it lasts, where it is, how bright. Light, turn and picture brightness are among the cases above. The sound
  starts once, 30 ticks later, ten blocks from the eye, and moves along (with stand-ins for `soundev.s`; not listened to). In
  the game, two flashes at their brightest are where the numbers say, in the middle of the view, and the ground turns pink.
- `test/t_clouds.s` against `test/clouds_ref.py`: 130 cases, 909,593 faces bit for bit. A new list at range 128 takes 0.22 ms.
- `test/t_lightning.s` against `test/lightning_ref.py`: 64 shapes and 360 bolts tick by tick with their fires, bit for bit.
  Rods, copper, targets, damage, conversions, the player, 2000 weather strikes and a server's bolt on the game's own modules,
  each against what `lightning.rs` says, and the two sounds of a bolt with their volumes and pitches. `test/t_gfx.s` has the pixels of clouds and bolts.
- Lightning and advancements (`_adv_bolt`, `_adv_channeled`), and Channeling of the player's trident (`items/trident.rs`
  `channel_lightning`, `channel_rod_hit`; the calls are in `projectile.s`): `test/t_lightning.s` has the edges of the box of
  bystanders; `test/e2e_lightning.py` plays it in the game (2 seconds): fire or a struck villager do not count, 15 away does,
  15.5 does not; a bolt from someone hit or from a rod, none without a storm, from a plain trident, under a roof or from stone.
  Tridents of drowned never call lightning, as in Horizon; those of guests in a shared world do not either, in Horizon they do.
  At most 512 entities near a bolt are looked at.
- `test/t_beams.s` against `test/beams_ref.py`: 218 gateways and 200 beacons bit for bit, faces hidden by neighbours, distances, the
  gateway's clock. `test/t_gfx.s` has the pixels: core, glow, a portal before the beam in it, a layer of stars, no inner sides.
- Collecting beacons and gateways happens once a tick, frames in between cost nothing (42 ns at most). Median of 1001 ticks,
  4096 loaded chunks, measured twice: 0.9 us at render distance 8, 1.8 at 12, 3.0 at 16, 13.7 at 31 with one block entity in
  every chunk; 71 us at 31 with eight in every chunk (99%: 101 us). None of them was a beacon with a beam.
- `test/t_mapdraw.s` against `test/mapdraw_ref.py`: 400 hands and 192 item frames, every corner of sheet, map, markers and arms
  within 0.0001 blocks. The port's arms are first compared with seven matrices of the original that `first_person.rs`
  keeps. Then places on the page, pictures handed over, names of banners.
- Item frames beside Horizon's own pictures of the same world (1708x960): four turns, a glow frame, an unknown map, one on the
  floor, by day and by night. The maps are the same but for markers that Horizon had taken over from a stack in the hand.
- Sun and all 8 phases of the moon, pixel by pixel along their rays: corners, turn and UVs as in `celestial_geometry`, the
  pictures from the install, added by alpha. All within 0.5 of 255, so size, direction and lit side are right. A
  mirrored picture or the next phase fails.
- The port and `sky.s` come from one reading of the Rust code: what was misread there would be wrong in both.
- One frame costs 83 ns of CPU within a tick and 625-750 ns on a new one.
- In the game (offscreen harness, 854x480, 12 chunks), sky above the clouds against the port with the biome's colour from
  the pack: taiga at noon, dusk both ways and midnight, snowy plains, ocean and plains at noon, ocean in thunder. All
  pixels of the upper part, more than 24 degrees from sun and moon, within 1 of 255. Near a border the colour lies
  between those of the biomes. A desert's colour was not seen unmixed.
- Looked at in the game, beside the old sky: noon, dusk and dawn towards and away from the sun, midnight, moon, rain,
  thunder, night vision, blindness, darkness with the pulse of its light, lava, powder snow, water after 1, 100 and 700 ticks.
- Frame times of two flights each, old and new sky by turns: medians 0.229-0.235 and 0.232-0.238 ms
  over land, 0.038-0.043 and 0.034-0.046 ms with only sky in view: the same within noise, on a busy machine.
- Nether and End in the game against pictures of Horizon's release of the same world, 1708x960, 8 chunks, noon, spectator: five
  Nether biomes forward and up, the outer End in three directions, the main island with the dragon. Three of the ten Nether
  pictures do not count: lava ran on in ours in two, chat lines were in the way in the third. In the middle half of the others
  the mean differs by at most 0.6 of 255. Pixels there that differ by more than 4: the End 0.01-3.2%, the Nether 2.4-9.3%, and
  16.8% looking up in the warped forest, where the means of 8x8 pixels differ by 0.7 in the median: fine detail (dropped items
  in Horizon's picture, particles, edges of textures, the lava's animation), not light or fog.
- Found this way and put right: floors and ceilings of the Nether (0.9 instead of 1 and 0.5); a loaded column of the void took
  the plains' fog (`save.s`, "the lowest cells are those of the dimension"; new in `test/t_save.s`); the sides of lava, in every
  dimension, had no shade of their own (`mesher/fluid.rs`; median red of a lava fall 129 before, 105 now, Horizon 102).
- The corners of Horizon's End pictures are darker. Looking up (`e_up`) that is its vignette, which it draws with the HUD hidden
  too: ours times (1 - 0.204 * `misc/vignette`) leaves 0.1 of 255 on average (0.9 without). Looking out over the edge (`e_out`)
  it is **not** explained: the vignette does not make the two alike (1.7 of 255 left, 1.6 without; 11% of the pixels in the
  middle differ by more than 4). Horizon's picture has a purple glow there, perhaps another moment of the End's flash. Not proven.
- Found while looking for it: the light of the End's sky followed the overworld's day in ours. It is always 15 there and 4 in the
  Nether (`weather.rs` `sky_darken`, `gameplay/sky_light_level`), and neither is ever "bright outside" (`has_fixed_time`):
  `_al_darken` and `AWF_BRIGHT` in `alive.s`, checked in `test/t_dimension.s`.
- Left: Horizon shows a few chunks more in the corners of its range.
- Dimensions of a server: `test/remote_dims.py` logs the client in to a small server of its own on 127.0.0.1 with nine dimension
  types (vanilla by name, with and without data, `cardinal_light` default, nether, absent, unknown). Not tried on a real one.
- Maps in the hands above the Nether's roof, beside Horizon: the sword is the same within 2 of 255 in every pixel, the shield in
  98.3%. The paper lies in the same place; its edge was not told apart from what is behind it. What the map shows was not
  compared in this light, because `maps.s` was not in the build.
