# API

C calling convention. `x0..` pointers and 64-bit, `w0..` 32-bit, `d0..` double, `s0..` float. "MT" = callable from any thread at once.

## rt.s (done)
`_rt_alloc(size)`, `_rt_free(p)`, `_rt_panic(cstr)`, `_rt_log(cstr)`, `_rt_time_ns()`, `_rt_hash64(p, len)`, `_rt_read_file(path, u64*size)`, `_rt_write_file(path, p, len)`, `_rt_mkdirs(path)`, `_rt_itoa(buf, i64)`, `_rt_ftoa(buf, d0, w1 decimals)`. MT.
`_dim_here()` -> w0 the dimension that is meant (0 overworld, 1 nether, 2 end), for whatever finds files or sections by it: a worker gets the one its job was submitted in, any other thread `_dim_place`, the level in place. Never -1. Keeps x1-x7 and x10-x15. `_dim_as(w0 dimension, or -1)` -> what this thread had set before, to be handed back afterwards.

## jobs.s
- `_jobs_init(w0 threads)`; 0 = CPU count - 2, at least 1.
- `_jobs_submit(fn, a0, a1, tag, w4 priority)`: runs `result = fn(a0, a1)` on a worker. Lower priority runs first, FIFO within one of the 4 levels 0..3. Any thread. The job carries `_dim_here()` of the thread that submits it (JB_DIM), so it must not read `_dim_place` itself.
- `_jobs_poll(JB *out)` -> 1 and a finished job, or 0. Main thread.
- `_jobs_pending()` -> submitted jobs not yet polled.
- `_jobs_shutdown()`: finishes running jobs, drops queued ones, joins.

## jmath.s (exact, MT)
- `_jm_init()`: builds the 65536-entry sine table (libm `sin`, cast to f32, 4 pinned entries). Main thread, once, before the others.
- `_jm_sin(d0)`->s0, `_jm_cos(d0)`->s0. `_jm_floor(d0)`->w0 saturating, NaN 0. `_jm_floor64(d0)`->x0.
- `_jm_look(double out[3], s0 pitch, s1 yaw)`: direction_from_rotation. Degrees. Yaw 0 looks at +Z, 90 at -X, positive pitch looks down.
- `_jm_input_vector(double out[3], const double in[3], s0 speed, s1 yaw)`: living_air::input_vector.
- `_mat_mul(float out[16], a, b)`: out = a*b, column-major, out may alias. `_mat_inverse(out, m)`.
- `_mat_perspective(out, s0 fovy radians, s1 aspect, s2 near, s3 far)`: right-handed, Metal clip space, **reversed depth**: near maps to 1, far to 0.
- `_mat_view(out, s0 pitch, s1 yaw)`: rotation only, camera at the origin, degrees as above. World is camera-relative.
- `_frustum_extract(float out[24], const float viewproj[16])`: 6 planes a,b,c,d, inside when positive.
- `_frustum_box(planes, const float min[3], const float max[3])` -> 1 if possibly visible.

## rng.s (exact, MT)
- `_xr_seed(XR*, i64)`, `_xr_from_state(XR*, lo, hi)`, `_xr_long`->x0, `_xr_int`->w0, `_xr_bound(XR*, w1)`->w0, `_xr_bool`, `_xr_float`->s0, `_xr_double`->d0, `_xr_gauss`->d0.
- `_xr_fork_pos(XR*, u64 pos[2])`; `_xr_at(XR *out, const u64 pos[2], w2 x, w3 y, w4 z)`; `_xr_hash(XR *out, const u64 pos[2], cstr)` (MD5 of the name, `CC_MD5` from libSystem is fine).
- `_lr_seed`, `_lr_int`, `_lr_bound`, `_lr_long`, `_lr_bool`, `_lr_float`, `_lr_double`, `_lr_gauss` the same over LR.
- `_wr_decoration_seed(XR*, i64 seed, w2 x, w3 z)`->x0 and `_wr_feature_seed(XR*, i64 seed, w2 index, w3 step)`: WorldgenRandom over Xoroshiro. Its draws differ from plain Xoroshiro (32-bit `next_bits` based), so also `_wr_bound`, `_wr_float`, `_wr_double`, `_wr_long`.

## noise.s (exact, MT after init)
- `_perlin_init(PN*, XR*)`, `_perlin_get3(PN*, d0, d1, d2)`->s0, `_perlin_get2(PN*, d0 x, d1 z)`->s0.
- `_simplex_init(PN*, XR*)`, `_simplex_get2(PN*, d0, d1)`->d0.
- `_normal_init(NN*, XR*, w2 base_octave, const double *amps, w4 count)`: NormalNoise::create_parity + create. `_normal_get3(NN*, d0, d1, d2)`->s0, `_normal_get2(NN*, d0, d1)`->s0.

## blocks.s
A block in memory is a u16 global vanilla state id everywhere: CH_BLOCKS, PL_HOTBAR, HS_HITID, every argument called `state`. Air is 0. `_st_find`, `_st_with` and the names are in pack.s (PARITY-pack.md).
- `_blocks_init(cstr pack path)` -> 0 or -1. Main thread, once, before anything that touches blocks. Calls `_pack_open`.
- `_st_base` (ST records), `_st_count`, `_st_fast` (4 bytes per state: FS_LIGHT, FS_OLD, FS_ATTR, FS_RENDER). In assembly use the macros of contract.inc: `STATEREC r, state, tmp`, `STFAST r, state, FS_*`, `FLUIDOF r, state, tmp`. All need the state below `_st_count`.
- OB_* are the 50 blocks of the first version. `_old_state` maps OB_* to its state (macro `OLDST r, OB_X`), FS_OLD maps back (255 = none of them). The generator, icons, tiles and built-in shapes still use them; `_block_props` holds only what they need (tiles, tint, shape). Hardness, light, shapes and flags come from the pack.
- `_block_boxes(double *out, w1 state, w2 x, w3 y, w4 z)` -> number of collision boxes, 0..BOX_MAX (32), each min xyz, max xyz in world coordinates. `_block_outline(...)` the same for selection. MT.
- `_block_by_name(cstr)` -> default state or -1. `_st_hides(w0 state, w1 neighbour, w2 face)` -> 1 if that face cannot be seen. `_sh_faces`: per shape and face u16[16], the 1/16 cells it covers. MT.

## world.s
Storage only. The game changes blocks with `_lvl_set` (level.s); these are for loading and generating.
- `_lvl_main`: the overworld's LVL. `_lvl_chunk(LVL*, w1 cx, w2 cz)`, `_lvl_get(LVL*, x, y, z)`, `_lvl_light(LVL*, x, y, z)`, `_lvl_put(LVL*, x, y, z, w4 state)` -> old state or -1, `_lvl_chunk_new(LVL*, cx, cz)`. The `_world_*` names are the same on `_lvl_main`. CH_LVL is a chunk's level. A job must not read LVL_DIM or LVL_FLAGS through it, because another level may be in place meanwhile: `CH_DIM` and `CH_LFLAGS` are the chunk's own copies. LVL_MINY and LVL_HEIGHT are the same in all levels of ours. `_dim_park(w0 dim)`, `_dim_enter(w0 dim)` and `_dim_unpark(w0 dim)` (dimension.s) put another level's contents into the same variables and back. A module that keeps something of a level between two ticks lists it in a table `_<module>_level`: `.quad address, bytes`, ended by `.quad 0`. Such variables are for the main thread only: a worker would find another level's there. Locks never go into a table. `address, 8 + (1 << 32)` is a pointer to allocated memory that goes with the level. `_dim_load(w0 dim)`, `_dim_area(w0 dim, w1 slot, w2 cx, w3 cz, w4 radius)` and `_dim_drop(w0 dim, w1 even if changes are lost)` load, fill and save another level beside the player's; `_dim_each(x0 fn, w1 arg, w2 result so far)` calls fn(LVL*, arg) with each of them in place. `_ew_save(LVL*, w1 wait)` saves the entities of all levels that are loaded, whichever is in place, as one batch (`_entsave_seal`); `_dim_home(x0 fn, w1)` calls fn(LVL*, w1) with the player's level in place. `_tkt_add(w0 cx, w1 cz, w2 TKK_*)`, `_tkt_at(const f64 pos[3])` and `_tkt_rect(const RC*)` (ticket.s) let a place of the level in place go on without a player; `_tkt_reach(w1 cx, w2 cz)` -> w0 the level that gives a chunk (TKL_* in portal.inc). `_save_dimdat_read(NV*, name)` and `_save_dimdat_write(name, NW*)` are `_save_dat_*` for the dimension's own folder. `_dim_player` is where the player is, `_dim_place` which level is in place: they differ inside these calls, so what belongs to the player must not ask LVL_DIM there.
- Heights and limits come from LVL_MINY and LVL_HEIGHT (up to 384 layers). `_chunk_drop_fn`: called by `_chunk_free` before the memory goes.
- `_world_chunks`: MAP_DIM*MAP_DIM pointers, each to the first chunk of its slot; the others, whose places are a multiple of 64 chunks away, follow by CH_CHAIN (0 ends it). Whoever goes through all chunks has to follow it. `_world_get_chunk(w0 cx, w1 cz)` -> chunk or NULL. `_world_add(chunk)` puts one in and returns the one of the same place that was there, or NULL; `_world_first(chunk)` makes it the first of its slot; `_world_insert` replaces the whole slot and is for tests.
- `_world_insert(chunk)`, `_world_remove(w0 cx, w1 cz)` -> the chunk, not freed.
- `_chunk_new(w0 cx, w1 cz)` -> zeroed chunk with X, Z set. `_chunk_free(chunk)`. `_chunk_kept`, `_chunk_unkeep` `(chunk, x, y, z)`: block entities nobody could read (KE).
- `_world_get_block(w0 x, w1 y, w2 z)` -> state, 0 outside the world or in a missing chunk. `_world_get_light(...)` -> the light byte (sky<<4|block); 0xF0 above the world and in missing chunks.
- `_world_set_block(w0 x, w1 y, w2 z, w3 state)` -> old state or -1. A changed block sets CH_MODIFIED, updates CH_HEIGHT and CH_MAXY, and sets CH_DIRTY for its section and every touching section, including edges and corners. If emission or dampening (FS_LIGHT) changes, it sets CH_LDIRTY for each loaded chunk with a column within 14 horizontal steps of the edit (Manhattan distance). Pending lighting requests are preserved.
- `_chunk_rescan(chunk)`: recomputes CH_HEIGHT and CH_MAXY from the blocks. MT per chunk.
- `_world_neighbors(w0 cx, w1 cz, chunk *out[9])` -> 1 if all 9 exist and are at least CS_GENERATED. Index (dz+1)*3+(dx+1).
CH_HEIGHT[z*16+x] is i16: world y just above the highest block that dampens light, or MIN_Y. CH_MAXY is world y just above the highest non-air block, or MIN_Y.

## level.s
All on the main thread. The functions of PARITY.md, and:
- `_lvl_set` calls hook 0 if there is one, else `_lvl_raw_set` (same arguments): block, heights, light, meshes, the block entity (kept when only properties change, and within the tags copper_chests and copper_golem_statues), then hook 9. No neighbour updates of its own: that is the job of hook 0.
- `_lvl_hooks`: 10 functions or 0, filled once at start. 0 set, 1 block tick, 2 fluid tick, 3 random tick, 4 block event, 5 new block entity, 6 block entity removed, 7 sound, 8 level event, 9 block changed. Arguments: header of level.s.
- `_lvl_tick(LVL*)`: block ticks, fluid ticks, random ticks (3 per section), block events. `main.s` sets LVL_TIME and calls it once per game tick. Only chunks whose neighbours are loaded tick, and only within `_lvl_sim` (i32 chunk x, z, radius; 0 = everywhere). `_lvl_handling_tick` is 1 meanwhile. `_lvl_reset()` when a world has been left: drops waiting block events.
- `_lvl_schedule_pri(..., w6 priority -3..3)`, `_lvl_schedule_fluid(LVL*, x, y, z, w4 1 water or 2 lava, w5 delay)`, `_lvl_has_tick`, `_lvl_has_fluid_tick`, `_lvl_will_tick` `(LVL*, x, y, z, w4 kind)` -> 1 or 0. `_lvl_block_event(LVL*, x, y, z, w4 block, w5 a, w6 b)`.
- `_lvl_be_add(LVL*, BE*)` -> 1 or 0, `_lvl_be_remove(LVL*, x, y, z)`. Records come from malloc and belong to the level. New ones go to the end of the chunk's list. `_lvl_be_changed(BE*)`: call it after changing a block entity's contents, it marks the chunk for saving without meshing it again.
- `_lvl_ticks(const chunk*, w1 0 block or 1 fluid, u32 *n)` -> malloc'd TICK[n] or NULL, `_lvl_schedule_any(LVL*, x, y, z, w4 kind, w5 delay, w6 priority, w7 1 for a fluid)`: for saving.

## light.s
`_light_chunk(chunk *n[9])`: computes the light bytes of n[4] from the blocks of all nine, sky and block light, flood fill with vanilla's rule (level - max(1, dampening), sky light 15 falls straight down without loss through opacity 0). Light range is 15, so 3x3 chunks are enough and the result does not depend on order. Writes only n[4]. MT.

## mesher.s
`_mesh_set_models(fn or NULL, w1 mode)`: see PARITY-mesh.md. `_mesh_section(chunk *n[9], w1 section, MO *out)`: visible faces of one 16x16x16 section with smooth light and AO as in Horizon's mesher. MT. MV_U/MV_V are 0..16 texels. Counter-clockwise seen from outside, quad split along the brighter AO diagonal by rotating the quad's first vertex (index order 0,1,2, 0,2,3).

## biomecol.s (biome colours, as Horizon)
Colours of the player's own pack: `tools/pack` has already applied the colormaps, the biome's own colours (badlands, for example) and its grass rule. A resource pack with other colormaps counts too: its colours are worked out again when the pack is loaded (docs/PARITY-respack.md). Swamp grass has two colours, chosen per block by the biome information noise.
- `_bc_init()` -> 0, or -1 without biomes in the pack (then the plains' colours stay everywhere). Main thread, after `_pack_open`, before the first mesh job. Gives the mesher its colours through `_mesh_set_tints`. About 2 ms. Needs density.s (`_gr_seed`, `_pn_init`).
- `_bc_set_blend(w0 radius 0..7)` -> 1 if it is new: call `_stream_remesh_all()` then. Default 2, option `biomeBlendRadius`.
- `_bc_plane(chunk *n[9], w1 plane, u32 out[256], w3 world y)`: a layer of blended colours, bytes red, green, blue, 255 by z<<4|x. Plane 0 grass, 1 foliage, 2 water, 3 dry foliage. MT.
- `_bc_tint(w0 x, w1 y, w2 z, w3 TINT_*)` -> 0xRRGGBB for one block of the world, blended like its mesh; fixed tints as `_model_tint_rgb`. For particles, falling blocks and the like. Main thread.
- `_sky_init()` -> 0: the pack has no timelines. `_sky_frame(float *G_FP, PL*, LVL*, w3 ticks, w4 radius, s0, s1)`: every sky, fog and light value of a frame; see src/sky.s and docs/PARITY-sky.md. It calls `_bc_camera` itself.
- `_bc_tick(w0 eye in water, w1 spectator)`: water vision; the game does not call it any more, sky.s keeps its own. `_bc_camera(f64 eye[3], float out[12])`: once per frame. [0..2] sky, [4..6] fog, [8..10] water fog as bright as the eye has got used to it, all 0..1; [11] end of the water fog in blocks, which starts at -8. Horizon's 6x6x6 cells with Gaussian weights.
- `CH_BIOME` is a `BIOME_*`, or 10 + a biome id of the pack: a generator or a server can give real biomes per column without a change here. For biomes per 4x4x4 cell, `_bc_plane` and `column_biome` have to read the cell at a height, and `TINT_LAYERS` in mesher.s becomes 12, or 15 with the zoom.
- `_mesh_set_tints(fn or NULL, u32 fixed[256] or NULL)`: who makes the layers. NULL: the plains.
- Tests: `TN=biomecol sh tools/t.sh biomecol density noise rng model assets font mesher blocks pack nbt level world light jmath jobs json gfx save`, then `python3 test/biomecol_check.py`, a second implementation.

## gfx.s + src/shaders/world.metal
- `_gfx_init(CAMetalLayer *or NULL for offscreen, w1 width, w2 height)` -> 0. `_gfx_resize(w0, w1)`.
- `_gfx_set_atlas(const u8 *rgba, w1 layers)`: 16x16 tiles, makes mipmaps. `_gfx_set_font(const u8 *r8, w1 width, w2 height)`.
- `_gfx_mesh_upload(const MV*, w1 quads)` -> handle. `_gfx_mesh_free(handle or NULL)`; safe while the GPU still uses it.
- `_gfx_frame(const FP*)`: sky, clouds, opaque+cutout terrain, entities, outline, translucent terrain, HUD. One autorelease pool per frame. At most 3 frames in flight.
- `_gfx_capture(path)`: the last frame as a 32-bit BMP. Offscreen only. Waits for the GPU.

## win.s
- `_win_init(w0 width, w1 height, cstr title)` -> CAMetalLayer*. `_win_poll(IS*)`: drains events, never blocks. `_win_grab(w0 on)`: hides and captures the cursor. `_win_title(cstr)`.

## ray.s
- `_aabb_clip(const double box[6], const double start[3], const double end[3], double out[3])` -> face hit 0..5 or -1. **exact**
- `_ray_traverse(const double start[3], const double end[3], fn, ctx)`: calls `fn(ctx, w1 x, w2 y, w3 z)` per block until it returns nonzero, and returns that; 0 at the end. **exact**
- `_ray_pick(const double eye[3], const double dir[3], d0 reach, HT *out)` -> 1 and the hit. Uses `_block_outline`.
- `_edit_break(const HT*)` -> state broken or 0. Also breaks unsupported plants, torches and snow above. `_edit_place(const HT*, w1 state, const PL*)` -> 1 if placed: against the face, or into a replaceable block, never inside the player, supports checked.

## player.s
- `_phys_collide(double out[3], const double box[6], const double move[3], const double *boxes, w4 n)`: resolve_shape_movement. **exact**
- `_phys_step(double out[3], const double box[6], const double move[3], const double *boxes, w4 n, w5 on_ground)`: resolve_step_movement with step height 0.6 (as f32). **exact**
- `_player_init(PL*, d0 x, d1 y, d2 z)`, `_player_tick(PL*)`: one 20 Hz tick from PL_INPUT, walking, sprinting, sneaking (no walking off edges), jumping, water, lava, creative flight, fall damage in survival.

## textures.s, font.s
- `_tex_build(u8 *out)`: draws all NUM_TILES tiles, 16*16*4 bytes each, RGBA, deterministic.
- `_font_bits`: 96 glyphs from ASCII 32, 8 rows of 8 bits each, bit 7 left. `_font_build(u8 *out)`: 128x48 R8 image, 16 glyphs per row, 8x8 cells. `_font_width(w0 char)` -> advance in px (glyph width + 1).

## audio.s
`_audio_init(w0 enabled)`: 0 makes every call a no-op. `_audio_play(w0 sound, s0 volume, s1 pitch)`: never blocks. All sounds synthesized at init.

## nbt.s, save.s
- Writer: `_nbtw_*` over a growing buffer, `_nbtw_raw(NW*, ptr, x2 len)` for bytes as they are; reader: `_nbtr_*` over bytes with bounds checks on every read. The module defines the details.
- `_save_init(cstr dir)`, `_save_chunk(const chunk*)` -> 0, `_save_load_chunk(chunk*)` -> 1 loaded, 0 absent, -1 damaged (the region file was cloned first), -2 unreadable, another version, or a block or property value the data pack does not know: `_save_chunk` then refuses this chunk until a load succeeds. Anvil region files `r.X.Z.mca`, zlib, vanilla's chunk layout (`sections[].block_states.palette/data`), every state with its properties, readable by Horizon. MT (internal lock).
- One world at a time: `_save_init` opens it and takes `session.lock` (-2 when another program has it), `_save_close()` forgets everything about it and lets the lock go; twice is fine. With no world open every save returns -1. Leaving a world: last save, `_stream_shutdown` -> 0, `_lvl_reset`, `_save_close`. If the shutdown returns -1, chunks are still unsaved: the game keeps the world open (`_stream_init` again) and tells the player. `_stream_drop()` would give them up; opening another world without either would save them there.
- Folders as in 26.4.1: chunks in `dimensions/minecraft/overworld/region/`, the player in `players/data/<uuid>.dat`, seed and dimensions in `data/minecraft/world_gen_settings.dat`. `_save_path(out, x1 cap, w2 SP_*, x3 file name or NULL)` -> length or -1 is the only place that builds these paths (SP_* in contract.inc); `_save_dim_dir(buf of 1024)` is the short form of SP_DIM. `_save_init` moves the folders of our own older worlds (also when Minecraft 26.4.1 or Horizon saved them since), region last, and none when one has files in both places (-4); it may be killed at any point and goes on at the next start. -4: chunks in both layouts, nothing is moved. A world of another game changes only by `session.lock`, and by level.dat coming back from level.dat_old where a save was cut off.
- `_save_owner(const u8 uuid[16] or NULL, cstr name)` before `_save_init`: who plays. Big-endian UUID of the account, else offline_uuid(name). As in Horizon the player is the one level.dat names (`singleplayer_uuid`), else the owner's own file, else our older level.dat; `_save_load_level` -> 2 when there is none of them: seed, time and PL_MODE are loaded, the caller makes a new player. Saves always go to the owner's file; other players' files stay. The offline name's file moves to the account (`.dat_offline` stays). `_save_owner_ids()` -> both UUIDs, for what belongs to the player.
- level.dat and the player's file keep the version before as `level.dat_old` and `<uuid>.dat_old`.
- `_save_foreign()` after `_save_init`: 0 go on: ours, new, or saved by another game of this version (Minecraft 26.4.1, Horizon), whose data stays; 2 by another DataVersion, which only Minecraft can upgrade; 3 an overworld that is not the default type (flat, amplified...); -1 unreadable. 2, 3 and -1 must not be opened. It no longer returns 1.
- What a save does to a chunk that is on disk: only the blocks, block entities and ticks are ours. Every other entry stays as bytes, in the chunk and in its sections: structures, biomes, blending data, what mods add, sections beyond our height. Height maps and light would be wrong after a change, so they are left out and Minecraft and Horizon make them again. Saved biomes win over everything else. A new chunk gets those of `_gen_biomes(w0 cx, w1 cz, u16 *out)` (worldgen.s; a weak stub in save.s returns 0), one pack id per block in the order of CH_BLOCKS. Where that returns 0, for a finished chunk without biomes on disk and for one of our older generator (CH_BIOME below 10), every layer gets CH_BIOME.
- `_save_biome(chunk*, w1 x&15, w2 y, w3 z&15)` -> the pack id of the biome the chunk was loaded with, -1 when it brought none (new, or never saved). y is kept inside the world; a biome the pack does not have counts as plains. Only reads: any thread that has the chunk pinned. The data hangs at CH_BIOMES, a few bytes for a section with one biome, 0.5 to 2 KB for others, and goes with `_chunk_free`.
- An unfinished chunk of another game is replaced by ours but keeps its `structures` and `blending_data`. Left alone (-2, a change there is not saved): another DataVersion, `retrogen`, LZ4, blocks we do not know.
- A chunk of 256 sectors or more goes to `c.X.Z.mcc` beside the region, as in Minecraft: first the data under a temporary name, then the region's sectors, the rename, the header. It goes back into the region when it fits, and the file is deleted last. A stub without its file is a damaged chunk.
- `_save_new(PL*, cstr name, w2 mode, w3 difficulty, w4 hardcore, w5 cheats)`: a new world's settings, after `_player_init` and before the first `_save_level`. `_save_name(buf, cap)` -> length: the world's name. Mode: PL_MODE goes into `GameType` and `playerGameType`; the player's own wins when both are read.
- `_save_ws` (WS in contract.inc): day time, weather, difficulty, hardcore, cheats, world spawn. level.dat has the last four, `wstate.s` the rest: `_ws_load(rules, SQ*)` for every world, new ones too, `_ws_save(rules, SQ*)`, `_ws_to_level(LVL*)`, `_ws_from_level(LVL*)`; files data/minecraft/{world_clocks,weather,game_rules,random_sequences}.dat through `_save_dat_read` and `_save_dat_write`. A value a file does not have stays as the caller set it, so the defaults come first. The game's rules are `_sv_rules` (survive.s), for gamecmd.s too. Order when a world opens: `_sv_enter` (sets the defaults), `_sv_seed`, `_sv_world_load`, later `_gc_enter`.
- Entries of level.dat nobody here writes survive at every level (root, Data, difficulty_settings, WorldGenSettings, Player).
- Text: `_nbtw_string` takes UTF-8 and writes Java's modified UTF-8, `_nbtr_str` gives UTF-8 back. Code that puts strings into NBT bytes itself must use `_nbt_mutf8(dst, cstr, x2 cap)` -> length or -1: the reader (and Java) refuses a whole file with a 4-byte character in it.
- `_save_level(const LD*)`, `_save_load_level(LD*)` -> 1, 2 (above) or 0. 0 with `_save_elsewhere` (i32) = 1 Nether, 2 End or 3 another one: nothing is wrong, but the player is in a dimension that cannot be entered yet: `_dim_can(dim)` says so, and a weak stand-in says no to all but the overworld. With 1, `_save_pldim` is the player's dimension. `_save_dim(dim)` -> 0/-1: from here on `SP_DIM`, `SP_REGION`, `SP_ENTITIES`, `SP_ASM` and `SP_DIMDATA` are that dimension's, and so is the height of its chunks. `_save_player_nbt(NV *out)` -> 1 and the player compound that was loaded, or 0. Player keys nobody writes survive.
- `_save_player_put(NW*, const PL*)` -> 1: the player's file as `_save_level` would write it now, as a root compound in a writer that `_nbtw_init` has made; free it with `_nbtw_free`. With what hook 5 writes and the entries nobody here knows. Changes nothing. Main thread, a world is open.
- **Guests' files.** `_save_player_load(const u8 uuid[16], PL*)` -> 1 loaded; 2 loaded but for the place (it is in another dimension, or none is saved): put him where new players come in, and his next save writes that; 0 never here; -1 damaged, of another version, or the world's own player: refuse the login, as Horizon does. `_save_player_as(uuid, const PL*)` -> 0, or -1 and the file is as it was. `_save_player_drop()` frees what the first keeps, before the seat is freed. All three in the guest's turn, with the PL that is in then (HO_PL, not SG_PL), the first after everything of a new player is set (`seat_new`); the UUID big-endian (SG_UB, not SG_UUID). `_save_seat` and `_port_seat` (portal.s) have to be in serve.s's list before the first call: else the guest's file takes the place of the host's. test/guestfile.py compares.
- **The switch, for who plays along:** `_dim_leaving_fn(PL*)` before anything is saved, `_dim_arrived_fn(PL*, w1 0 he is there and may live, -1 it came to nothing)` once for each of the first, `_dim_busy()` -> 1 between them. When the world closes on the way the second does not come.
- `_save_level_get(NV *out, cstr key)` -> its type: that entry of `Data` in the level.dat that was loaded, 0 without one (a new world). A save does not change what it says; valid until the next load or `_save_close`. `_save_packs_fn` (0, or fn(NW*)): writes `DataPacks` into the open `Data` in place of the loaded entry, which otherwise stays.
- `_save_load_proto(chunk*, u64 out[2])` -> 1 an unfinished chunk with its terrain, 2 one that is decorated too, 0 none that generation could go on from. For the generator, any thread, after `_save_load_chunk` said 0. Fills `CH_BLOCKS` only; out = its NBT (free it) and the length. `test/t_proto.s`.
- `_save_find(cstr block, w1 cx, w2 cz, w3 r, i64 *out, w5 room)` -> how many blocks of that kind the saved chunks of the open dimension have within r chunks, their places packed as in blk.inc. Main thread, while no save runs. portal.s looks for exits with it.
- portal.s: `_port_tick(PL*)` once a tick after the player moved; `_port_centre` and `_port_arrive` are called by dimension.s. `_port_cool`: ticks until a portal takes the player again. `_port_may(w0 dimension)` -> 1 when the game rules let anybody go there.
- gateway.s: End gateways, called by portal.s, portalent.s and save.s; its calls are in its head. postgen.s: blocks the generator marked. `CH_POST` of a chunk, `_save_post(chunk*)` puts those left over into `CH_SIDE`, `_pg_tick(LVL*)` handles them once the chunk is lit and its 3x3 is there (level.s calls it).
- `_win_exit(PL*)` -> 1 when the credits are shown now, asked at the exit portal; `_port_home(PL*)` (portal.s) takes him home at their end. `_stream_where(cx, cz)` -> 0 on disk at most, 1 loading or not saved yet, 2 in the map.
- `DIMS_OPEN` (dimension.s): 1 the Nether, 2 the End, both are open. Test builds only: `DIM_OPEN` in the environment, 1 opens both, 0 closes both. A test that closes them sets it itself.
- portalent.s: everybody else. `_pe_open(LVL*)` before `_ew_open` and `_pe_close()` (dimension.s), `_pe_tick(LVL*)` once a tick before the entities move, `_pe_count()`: who waits for another dimension; `_pe_want()` -> w0 bit d: somebody waits for dimension d, which `_dim_pump` loads for them; `_pe_flew(EN*)`, `_pe_pearl(EN*)`: an ender pearl has moved, has landed (portalent.s); `_dim_send(EN*, const DT*)` sends one there (/tp). Rules and the other calls in its head and in PARITY-dimension.md.
- `_save_hooks`: 7 functions or 0, set before the first load: write, read and add a block entity, list and schedule ticks, write and read the player. Signatures: header of save.s. What no hook can read is kept as bytes and written back; a block entity only while its block stands.
- Block entities and ticks: `_save_adopt(chunk*)` creates those a load has found, once the chunk is in the map. `_save_snapshot(chunk*)` takes them down for the next `_save_chunk`, `_save_snapshot_drop(chunk*)` frees that. All three on the main thread; stream.s calls them. A block that needs a block entity and has none in the file (older games left out unopened chests) gets one at load.
- Against a world of Horizon: `ASFLAGS=-Ibuild/gen TN=foreign tools/t.sh save level world blocks pack nbt gfx jmath jobs json rng light mesher blockent recipe item` (test/foreign_check.py; FOREIGN_WORLD, FOREIGN_REGIONS="1.1").
- Layout, killed at every step, and players: `ASFLAGS=-Ibuild/gen TN=moves tools/t.sh save level world blocks pack nbt gfx jmath jobs json rng light mesher`.
- Tests: `TN=besave tools/t.sh stream world blocks pack jobs light mesher save nbt gfx jmath level blockent recipe item json rng`; two worlds in one run: `TN=worlds tools/t.sh save level world blocks pack nbt gfx jmath jobs json rng light mesher`.

## terrain.s
- `_gen_init(i64 seed)`. `_gen_chunk(chunk*)`: terrain, surface, water, caves, ores, plants and trees, biomes, then `_chunk_rescan`. MT, and a pure function of seed and position.
- `_terrain_base(chunk*)`: the same without ores, plants and trees. `_terrain_surface(w0 x, w1 z)` -> w0 y of the topmost solid block of the base terrain, w1 biome. Must agree with `_terrain_base` for every column.
## features.s
`_features_apply(chunk*, i64 seed)`: ores, trees, plants, snow. Reads neighbours only through `_terrain_surface`, so trees crossing borders come out the same from every side.

## stream.s
- In test builds, `_stream_light_jobs` counts submitted chunk lighting jobs since launch. The script command `lightjobs` reads the counter. `levelrng N` seeds the level's random stream independently of terrain generation.
- `_stream_init(w0 radius)`, `_stream_update(d0 x, d1 z)`: loads or generates, lights, meshes and unloads chunks around the player using jobs. Finished chunks go into the map for about 1 ms with each update, at least one of them, the nearest first (`_stream_take`: ns, for tests); those within 2 chunks of the player or a guest at once. The others wait in the list for results of other levels, still RS_LOADING, and nothing else of them is there before that. `_stream_flush` and `_stream_settle` take them all. `_stream_draws(FP*, const float planes[24])`: fills the draw lists, translucent back to front. `_stream_ready()` -> 1 when everything within the radius is meshed. `_stream_flush()`: saves modified chunks and waits; for quitting. `_stream_save_async()`: the workers save them, a few with each `_stream_update`, and it returns at once. `_stream_save_status()` -> 1 while that is under way, else how the last save ended, 0 or -1. `_stream_stats(u32 out[4])`: chunks, pending jobs, drawn sections, quads. `_stream_area(w0 slot 0..65535, w1 cx, w2 cz, w3 radius 1..24 or 0)` -> 0, or -1 while it is held back: a second place that is loaded and lit without meshes, slots 0 to 7 for guests, 8 for the level itself, from 9 on for tickets. The list grows as it is needed. There may be any number anywhere; -1 only without memory for the list, or while nothing runs. The first eight are looked through with each update, the others eight at a time in turn. Workers go by what is wanted in the dimension of their job, not by the level in place, and results for another dimension wait until its level is in place.

## hud.s
`_hud_build(FP*, const PL*, w2 width, w3 height, const HS*)`: crosshair, hotbar with block icons, hearts, debug text, inventory picker.

## mobs.s
`_mobs_init(seed)`, `_mobs_tick(PL*)`, `_mobs_build(FP*, s0 partial tick)`, `_mobs_attack(eye, dir, d0 reach)` -> 1.

## json.s (MT)
- `_json_find(const u8 *text, len, cstr path, JV *out)` -> 1 found, 0 absent, -1 malformed before it was found. Path parts are separated by `|`, numbers index arrays: `DisplayClaims|xui|0|uhs`. Keys may contain `/` and `.`.
- `_json_str(const JV*, char *out, cap)` -> length, unescaped (with \uXXXX as UTF-8) and NUL-terminated, or -1 if it is not a string or does not fit. `_json_u64(const JV*, u64 *out)` -> 1 or 0.
- `_json_quote(char *out, cap, cstr)` -> length of the text as a JSON string with quotes, or -1.

## http.s
`_http_send(cstr method, cstr url, cstr content_type or NULL, cstr bearer or NULL, const u8 *body, len, HR *out)` -> 0, or -1 without an answer. Blocking, worker threads only, HTTPS only (http://127.0.0.1 only with TEST_ENDPOINTS), 20 s timeout, no cookies, no cache, no redirects to other hosts. HR: status u32 at 0, body ptr at 8 (malloc), len at 16.

## aead.s (MT)
ChaCha20-Poly1305 (RFC 8439), no associated data. `_aead_seal(u8 *out, const u8 key[32], const u8 nonce[12], const u8 *in, len)`: writes len + 16 bytes. `_aead_open(u8 *out, key, nonce, const u8 *in, len including the tag)` -> 0, or -1 and nothing written to out when the tag is wrong. The tag compare takes constant time.

## auth.s
`_auth_start(cstr data_dir)`: starts the sign-in thread, which checks the saved account. `_auth_state(AS *out)`. `_auth_sign_in()`, `_auth_cancel()`, `_auth_sign_out()`. `_auth_is_owner()` -> 1 only while the state is AST_OWNER. After a start that trusts the saved answer, the thread asks the services again in the background: a "no" counts from the next start, no answer changes nothing. A sign-in with an account that may not play leaves the saved account as it was. Same steps and rules as Horizon's launcher/src/account.rs. Client ID: `MCASM_MSA_CLIENT_ID` in the environment, else the built-in one from `client_id.inc`.

## gate.s
`_gate_build(FP*, const AS*, const IS*, w3 width, w4 height, s0 time)` -> action: 0 none, 1 sign in, 2 open the link, 3 copy the code, 4 cancel, 5 quit, 6 sign out. Draws the sign-in screen as HUD quads.

## assets.s
- `_assets_open()` -> 0, or an error code; `_assets_error()` -> text for the player. Finds the player's own Minecraft 26.4.1 (`MCASM_MINECRAFT_DIR`, else ~/Library/Application Support/minecraft): any `versions/*/*.jar` whose SHA-1 is the official client's.
- `_assets_dir()` -> the Minecraft folder. `_assets_read(cstr entry, u64 *size)` -> malloc'd bytes of a jar entry or NULL. `_assets_tiles(u8 *rgba)`: replaces the tiles that `_tex_build` drew. `_assets_font(u8 *r8)`: replaces the font image and widths. `_assets_close()`.
- `_png_decode(const u8*, len, u32 *w, u32 *h)` -> malloc'd RGBA8 or NULL.
Nothing read from the player's install is ever written to disk.

## sounds.s
`_sounds_load(cstr minecraft_dir)`: decodes the player's own sound files (asset index 36 and assets/objects) and hands them to `_audio_set_sound(w0 id, w1 variant, const i16 *mono44k, w3 frames)`. Runs on a worker. `_audio_play` picks a random variant.

## main.s
Start: `_assets_open` must succeed, then the gate: the normal build shows `_gate_build` until `_auth_is_owner()`, the `LOCAL_INSTALL` build needs only the verified jar, the `HARNESS` build needs neither but requires `--offscreen`.
Arguments: `--world DIR`, `--seed N`, `--radius N`, `--pack FILE` (else `26.4.1.pack` in the data folder, then `build/pack/`), `--offscreen WxH`, `--script FILE`, `--creative`, `--no-audio`.

## Hosting: servenet.s, lanfind.s (nothing calls them yet; serve.s will)

Arguments are in each function's header, the design in PARITY-serve.md. A world is only opened for a signed-in owner.

- `servenet.s`: `_sn_open(SO)` -> port or -1 with `_sn_error`, `_sn_close`, `_sn_running`, `_sn_motd`, `_sn_conn(i)`, `_sn_state(i)`, `_sn_accept(i)`, `_sn_take(i, WB)`, `_sn_send(i, packet, len)`, `_sn_flush`, `_sn_kick(i, json)`, `_sn_release(i)`, `_sn_address`
- `lanfind.s`: `_lanf_start`, `_lanf_list`, `_lanf_shown`, `_lanf_stop`, `_lanf_announce`, `_lanf_announce_stop`

## Hosting (2026-12-29)

- `serve.s`: `_srv_share`, `_srv_open`, `_srv_close`, `_srv_dim`, `_srv_tick_begin`, `_srv_tick_end`, `_srv_chat`, `_srv_guest`, `_srv_active`, `_srv_error`
- `servechunk.s`: `_sc_lit`; `servenet.s`: `_sn_pending`; `stream.s`: `_stream_lit_fn`, `_stream_lit`
- `main.s`: `_world_share(w0 port or 0, w1 GM_*)`: opens the world being played. Called only when the player asks for it; nothing in the game calls it yet. Refused in `LOCAL_INSTALL` and without a signed-in owner.
- What guests cannot do yet: docs/PARITY-serve.md
