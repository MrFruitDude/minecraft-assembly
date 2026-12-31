# Sound: soundev.s, ambient.s, sewalk.s, audio.s, sounds.s

Every sound event of the pack (2,049) by id, from the player's own `sounds.json`. Nothing of Mojang's is in the repo:
names, hashes and samples are read from the install at run time and stay in memory.

## Exports of soundev.s (game thread only)

Single sounds:
- `_se_init() -> w0` events with at least one file (2,042 of 2,049), 0 = no sound. Uses `_assets_dir()`. About 3 ms.
  `_se_init_dir(cstr dir)` the same for a folder. `_se_shutdown()` for tests.
- `_se_play(w0 event, w1 CAT_* or -1, d0-d2 position, s3 volume, s4 pitch) -> 1/0`. -1: the event's usual category.
- `_se_play_ui(w0 event, s0 volume, s1 pitch) -> 1/0`: no position, category UI. Also heard while paused. 0 and silent while `_srv_who` is not 0: then a guest has the turn (serve.s), and the click belongs to their screen.
- `_se_block(w0 state, w1 kind, d0-d2 position) -> 1/0`: 0 break, 1 step, 2 place, 3 hit, 4 fall, 5 step under water.
  Middle of the block for 0, 2, 3, the feet for 1, 4, 5.
- `_se_mob_volume(const EN*) -> s0`: a mob's own volume (getSoundVolume) for its hurt, death and ambient sounds, 1.0 for
  most. Checked by `test/t_mobvol.s`. entity.s calls it with `build/patches/mobvolume.patch`.
- `_se_lvl_sound`, `_se_lvl_event`: for slots 7 and 8 of `_lvl_hooks`, same arguments.
- `_se_particles_fn` (pointer, 0 at start): called for **every** level event with the original arguments, after the
  sound, also when sound is off.
- `_se_listener(const double eye[3], s0 yaw, s1 pitch)`: degrees, once a frame. It also starts sounds whose file came in,
  so call it in menus too.
- `_se_volume(w0 CAT_*, s0 0..1)`: also for what plays now. Works before `_se_init`.
- `_se_stop_all()`: on leaving a world. Ends everything: sounds, loops, songs, ambience, music.
- `_se_warm(w0 event)`: loads an event's files ahead. `_se_cache(x0 bytes, w1 files)`: limits, 8 MB and 1,024 files.

What goes on from tick to tick:
- `_se_tick(TK*)`: once a client tick (20 a second), **also on the title screen and while paused**. Fades, elytra, biome
  and underwater ambience, cave sounds, bubble columns, music. TK is in `sound.inc`.
- `_se_ent(w0 SK_*, w1 entity id, w2 SKF_*, d0-d2 position, s3 speed)`: once a tick, before `_se_tick`, for every entity
  that can hum. One that is not named in a tick falls silent.
- `_se_rain(LR*, w1 x, w2 y, w3 z, w4 camera block y, w5 height of the roof in the camera's column)`: once a tick in which
  rain splashed, with the place of the last splash and the generator the splashes used.
- `_se_start(w0 event, w1 CAT_* or -1, d0-d2 position, s3 volume, s4 pitch, w2 SEF_*) -> handle or 0`, then
  `_se_playing(h)`, `_se_stop(h)`, `_se_set(h, s0 volume, s1 pitch)`, `_se_move(h, d0-d2)`, `_se_fade(h, s0 factor, w1
  ticks)`. An old or made-up handle does nothing. Needs `_se_tick` for fades.
- `_se_song_fn`: pointer, number in level event 1010 -> name of the jukebox song. ambient.s puts one there that takes the
  server's registry `jukebox_song` while connected, else the pack's.
- Level event 1010 takes the song's number in that registry (the protocol's) or, past its end, the number of a sound
  event `music_disc.*` (what blkgame.s sends). 1011 stops the song at that block.

For tests: `_se_last`, `_se_stats`, `_se_seed`, `_se_event`, `_se_entry`, `_se_file`, `_se_pick`, `_se_busy`, `_se_stream`,
`_se_handle`, `_se_music`, `_se_ambience`, `_se_attributes`, `_se_music_step`.

`CAT_*` and the records shared with the mixer are in `src/inc/sound.inc`.

## ambient.s: what the game tells it once a tick

`_amb_init` after `_ent_init`; `_amb_tick(PL*, w1 TKF_*)` 20 times a second, always. Fills TK, names what hums to `_se_ent`,
then calls `_se_tick`. What hums, and the words of EN it is read from:

| Kind | When | Own worlds | Servers |
|---|---|---|---|
| carts | always | yes | yes, also the ride |
| bee | always; angry: EN_DATA0+36 > 0, on servers its bit 12 | yes | yes, with its anger (entity data 19, until the server's clock says so) and whether it is small |
| guardian, elder | EN_DATA0+8 bit 0 (HD_FLAGS); charge EN_DATA0+4 (HD_B) of 80 or 60 ticks | yes | yes |
| sniffer | no EN_TARGET, and EN_DATA0+36 bit 13 (searches) or EN_DATA0+4 not 0 (digs), as entmodel.s draws it | nobody writes them: no sniffer AI there yet | yes, from entity data 18 (4 searches, 5 digs) |
| happy ghast, nautilus, zombie nautilus | the player rides it: `_play_me` PM_VEHICLE | no: only boats can be ridden there so far | yes, as fast as the server last said: nothing steers a mount yet |

Silent entities (E_PF PF_SILENT) do not hum, on servers too (entity data 4). What servers say is written by remote.s.

## sewalk.s: the player's own movement

`_se_walk(PL*, d0-d2 where they were before the tick, w1 PL_FLAGS then)`: after every tick in which the player moved
themselves; while they ride something on a server it does nothing by itself. Plays footsteps, swimming and chimes, and keeps the distance walked. Starts anew
after `_se_stop_all`. `_se_walk_seed(x0)` and `_se_walked` (f32 walked, moved, next step) are for tests.

After `movement_emission.rs`: a step for each whole block of 0.6 times the way, also upwards on ladders, vines and
in powder snow; the block that carries the player sounds, also past its edge; fences, walls and gates are higher than their block;
carpets, snow and the like sound together with the muffled block below, leaf litter and the like instead of it;
under water a swim sound and the muffled step, swimming only the first; amethyst chimes at most once a second and gets
stronger; nothing while flying or sneaking on the ground. A step due in the air is heard on landing.

Different: the volume of a swim sound comes from the way moved in the tick, where Horizon has the velocity during the move
(the same unless a wall stops it). Moves of 8 blocks or more in a tick count as being put elsewhere and are silent. The
swimming pose is not known to player.s yet; Horizon makes no steps in it, only swim sounds. No flapping and no step game event.

## audio.s and sounds.s

- `_audio_init(w0)` opens the device, `_audio_init_offline` does not. `_audio_mix(i16 *out, w1 frames) -> 0` when all of it
  is silence. The synthesizer, `_audio_play` and the SND_* sounds are gone.
- `_audio_voice(AV*)`, `_audio_ctl_set/stop/done` (control blocks that steer a voice), `_audio_hold(w0 categories that stand
  still)`, `_audio_voices_used`, `_audio_voices_stop`, `_audio_listener`, `_audio_category`, `_audio_pan`.
- `_sounds_open/read/rewind/close`: a file piece by piece. `_sounds_file`, `_sounds_object`, `_sounds_index`, `_sc_*`.
- No locks or allocation in the callback: rings, and sequence locks with a bounded number of tries.

## How it works, after Horizon

- Choice: weights, references (`type: event`, weighing what their event weighs), a generator seeded per sound from the
  engine's, volume and pitch multiplied along the way. Files missing from the index are left out. One malformed entry
  voids the whole file, as in vanilla.
- Volume over 1 only reaches further. Pitch 0.5 to 2. Linear falloff to `max(volume, 1) * attenuation_distance`.
- Panning of OpenAL Soft: 0.596 per side in front, 0.404 behind, one side only from 60 degrees. Stereo files play as they
  are, without place or distance. Gains glide with 8 ms. A limiter instead of clipping. 247 voices and 8 streams, then
  new ones are dropped.
- Files load on one thread, checked against their SHA-1. A sound plays if its file is there within 100 ms, else it is
  dropped and the file stays for the next time. At most 64 files are on their way at once. The file unused for longest
  goes first, one that is being played never.
- Streamed files (music, songs, long loops) are never in memory as a whole: the loader looks at 8 rings of 16,384 frames
  every 100 ms. They start as soon as they are open, however long that takes, and loop without a gap.
- Music: `music.rs` tick for tick: delays, a track that replaces another, the slow fade when a biome turns it down (pale
  garden), credits > dragon > biome (creative, underwater) > game. The attributes of biome and dimension come from
  the pack's JSON.
- Ambience: `ambience.rs` tick for tick: loops of the Nether biomes fading over 40 ticks, additions, mood with the light at a
  random block, underwater enter, exit, loop and rare sounds, bubble columns.
- Loops: cart (outside, inside, under water), bee calm and angry, guardian beam, sniffer, happy ghast, nautilus, elytra.

## Level events

With sound: 1000-1002, 1004, 1009-1011, 1015-1035, 1038-1058, 1500-1503, 1505, 2001, 2006, 2020, 3000,
3001, 3006-3008, 3012-3016, 3018-3021. 1023, 1028 and 1038 are heard everywhere, from 2 blocks off the eye. All others go
to `_se_particles_fn` only.

## Cost

- Callback, per 512 frames (11.6 ms): nothing plays 0.02 us, and the system is told that it is silence. One sound 0.3 us, 32
  resampled at once 13 us, 32 out of hearing 0.2 us.
- Memory: 3 MB after `_se_init`, about 5 MB once the system's decoder is in use, up to 8 MB more of cached short sounds. The
  longest track (15 minutes, 152 MB decoded) takes up to about 6 MB when it starts and settles at about 1.5 MB. The peak comes
  back with every new track; it is the system's decoder.
- Streams in real time: 5 loops for 12 s, three of them at double speed, beside thousands of other files:
  no underrun, never less than 4,000 frames ahead.

## Simplified or missing

- No option for how often music plays, no "now playing" toast, and no end of a song's note particles (the jukebox's
  own countdown is the level's).
- A loop that cannot be heard has no voice; it is given up after a second in silence and begins again from its start. Horizon
  keeps it going in silence.
- Sounds further away than `max(reach, 16 * max(volume, 1)) + 8` blocks when they start are dropped. Vanilla's server does
  not send those; Horizon would start them silently.
- No reverb and no occlusion (Horizon extras, off in vanilla). No subtitles; `_se_last` has what they need.
- The random numbers for level events come from a generator of this module, not from the particles' one.
- Only `minecraft:` sounds are played by the game's own rules. Sounds of resource packs: docs/PARITY-respack.md.

## Tests

`tools/t.sh soundev audio jobs sounds pack rng json`, `tools/t.sh audio`, `tools/t.sh sounds`,
`tools/t.sh sewalk blocks pack rng json`, `tools/t.sh ambient pack`. Offline, nothing is played. They
run `test/sound_run.py`, which loads the modules as a library and compares them with rules worked out in Python: about 40 s.
With `ASFLAGS="-Wa,-defsym,ALLFILES=1"` the first one decodes every file that is not streamed instead (use the slot queue). Do
not run it twice at once, both use `build/t_soundev`. `test/soundev_ref.py` works out the expected events with its own reader and
generator and takes the category rules and most level events from Horizon's source. The soundev test starts 10
processes at once. It leaves none of the install's sounds in `build/`.
