# Spawning and saved entities (`src/spawn.s`, `src/entsave.s`)

Main thread only, except `_entsave_write`. The running world is joined to both by `src/entworld.s`: PARITY-entworld.md. The words used for proof below:
**model** = compared with a second implementation written in Python from Horizon's Rust source; **table** = the case and
its answer are in Horizon's own tests; **hand** = the answer was worked out from the Rust rule; **data** = compared with
the player's jar; **recorded** = Horizon's own answers for the same input (`build/fixtures2/`), every record compared.

| Recording | Records | Wrong | What it covers |
|---|---|---|---|
| `spawn_difficulty.bin` | 600 | 0 | effective and special difficulty, by bits |
| `spawn_order.bin` | 123 passes | 0 | chunk order before and after the shuffle, and the next random |
| `spawn_rules.bin` | 7,774 | 0 | position, rules, room, empty space, signal blocks, and how many random steps the rules take |
| `spawn_chunk/` | 300 | 0 | whole passes: caps, local cap, each try, test and spawn (position and yaw by bits), next random |

Those four are exact as far as they reach. Not in them: world borders, slime chunks from the 121st case on, rule cases whose number
of steps the harness cannot tell (106), what `_passive_finalize_g` and `_hostile_finalize` draw (the recorder's
finalizer draws nothing), phantoms, spawner blocks and despawning. The recorder's small baby sizes are copied in the
test, but no recorded answer depends on them. The recordings use the pack's `horizon/spawn_states`; with the derived
flags 508 of the rules and 1 of the 300 chunks are wrong, so keep the pack current.

Two things of the recorder are repeated in `test/spawn_rec.inc`: light is the case's number in every dimension, and
the finalizer draws nothing but leaves a fixed baby size (`neutral_box` in `natural_spawn_fixture.rs`).

## spawn.s: exports
| Function | Meaning |
|---|---|
| `_spawn_init(void)` | Once, after `_pack_open` |
| `_spawn_reset(void)` | Another world is opened: forgets chunks followed, inhabited times, countdowns |
| `_spawn_tick(LVL*, const double *players, w2 n)` | One tick of natural spawning, phantoms included |
| `_spawn_despawn_all(LVL*, players, w2 n)` | `checkDespawn` of every mob. Before the entities tick |
| `_spawn_despawn(EN*, players, w2 n)` -> w0 | The same question for one mob, 1 = it goes |
| `_spawn_chunk_animals(LVL*, w1 cx, w2 cz)` | Animals of a chunk that was just generated, once, when it has blocks and light |
| `_spawn_difficulty(LVL*, w1 x, w2 y, w3 z)` -> s0 | Effective regional difficulty at a block |
| `_spawn_difficulty_of(w0 base, x1 clock, x2 inhabited, s0 moon)` -> s0, `_spawn_special(s0)` -> s0 | The bare formulas |
| `_spawn_moon_phase(x0 clock)` -> w0 | 0..7 |
| `_spawn_inhabited(LVL*, w1 cx, w2 cz)` -> x0, `_spawn_set_inhabited(.., x3)` | A chunk's `InhabitedTime`, for the chunk's save record |
| `_spawn_spawner_init(BE*, w1 type or -1)`, `_load(BE*, NV*)`, `_save(BE*, NW*)`, `_tick(BE*, players, w2 n)` -> w0 mobs made | Monster spawner blocks. Only the unit test uses them now: the game's spawners are in trial.s |
| `_spawn_clear(w0 type, w1 1 = entities count, d0-d2)` -> 1 when the type's spawn box is free; `_spawn_fits(w0 type, w1 1 = walk target counts, d0-d2, s3 scale)` -> 1 when the mob may stand there | trial.s, for spawners. They rest on `Lbox`, `Lcollides`, `Lsolid`, `Lwalk` and `Lroom`: a change there has to keep both working |
| `_spawn_finalize_any(EN*, LVL*, w2 reason, x3 group)` | Default of `_spawn_finalize_fn`: `_passive_finalize_g` for what `_passive_owns`, else `_hostile_finalize` |
| `_spawn_structure(cstr id)` -> SO* or 0 | A structure's `spawn_overrides`. At init: reads JSON and allocates |
| `_spawn_structure_pick({SO*, u32 in a piece, u32 in the box}[], w1 n, w2 category, w3 bricks below)` -> x0, w1 | The answer for `_spawn_structure_fn` |
| `_spawn_use_states(const u16*, w1 n)`, `_spawn_use_placements(text, len)` | Replace derived tables by exported ones, see below |

`players` holds 3 doubles each, without spectators. The index is the player's identity: keep it stable.
The rest of the exports (`_spawn_setup`, `_spawn_count`, `_spawn_rules`, `_spawn_in_chunk`, `_spawn_at`, `_spawn_species`,
...) are the single steps, for tests and commands. `_spawn_trace_fn` (NULL) tells a test each step.

### `_spawn_env`: what LVL has no field for. Set before every `_spawn_tick`
| Offset | Type | Meaning | Default |
|---|---|---|---|
| 0 | i32 | sky darken 0..11 of the level about to tick, -1 = estimated from the time of day | -1 |
| 4 | i32[3] | sea level by `LVL_DIM` | 63, 32, 0 |
| 16 | u32 | game rules: 1 spawn mobs, 2 spawn monsters, 4 phantoms | 7 |
| 20 | u32 | 1 = the overworld's spawn point below is set (nothing spawns within 24 blocks of it) | 0 |
| 24 | i32[3] | the spawn point | |
| 36 | u32 | the `LVL_DIM` it is in | 0 |
| 40 | const i32* | ticks since each player slept (phantoms after 72000), NULL = 0 | NULL |
| 48 | const u32* | per player 1 = creative, NULL = all survival | NULL |

### Hooks (function pointers, all with a default)
| Symbol | Signature | Default |
|---|---|---|
| `_spawn_biome_fn` | (LVL*, x, y, z) -> vanilla biome id | the default knows the surface only; in the game main.s puts `_gen_biome` of worldgen.s there, which knows the biome at x, y, z |
| `_spawn_surface_fn` | (LVL*, x, z) -> y above the highest block that is not air | looks down from the chunk's highest block (`CH_MAXY`); `_spawn_surface_scan` is the slow one for comparison |
| `_spawn_finalize_fn` | (EN*, LVL*, w2 reason, x3 group) | `_spawn_finalize_any`. The group is 32 bytes a pack shares, zeroed before its first member; NULL for spawner blocks and phantoms |
| `_spawn_structure_fn` | (LVL*, w1 category, x, y, z, w5 nether bricks below) -> x0 list, w1 count | structure.s sets `_sg_spawns` here once a world is generated; without it biome lists only. Seen in the game (seed 1234): guardians and no other monster in a monument's box, pillagers with crossbows at an outpost. Fortress and swamp hut: test/e2e_structure.py |
| `_spawn_strike_fn` | (LVL*, cx, cz) | none: no lightning |

Also writable: `_spawn_limits` (i32[8], the caps by category).

### Exported tables that replace derived ones
The pack has both (checked 28 December 2026). Vanilla computes some block answers in code. Without help they are derived from shapes and tags, and differ from vanilla
in: valid spawn 65 states (16 blocks), valid spawn on ice 57 (14), conductor 216 (41), and 19 species' placement.
`_spawn_init` reads two optional texts of the data pack, and with them there are 0 differences in 37,840 states:
- `horizon/spawn_states`: u16 little-endian per block state, the flags of `mob-data.json` (see `_spawn_use_states`).
- `horizon/spawn_placements`: JSON, `{"minecraft:cod":{"placement":"in_water","heightmap":"motion_blocking_no_leaves"}}`.

### Spawner state in `BE_DATA`
i32 at +0 delay, +4 min delay, +8 max delay, +12 count, +16 nearby cap, +20 player range, +24 spawn range; u32 +28
entity type + 1 (0 = empty), u32 +32 number of potentials, ptr +40 `{u32 type + 1, i32 weight}[]`, malloc'd.

## spawn.s: what is there
| Part | Proof |
|---|---|
| Caps by loaded chunks, local cap per player | recorded |
| Chunk order and shuffle | recorded; model: 600 ticks with 226 spawns, same types and positions |
| Pack positions, distance to players and to the spawn, weights, spawn costs, structures' lists | recorded |
| Spawn lists, costs, creature probability of all biomes | data: 68 biomes, 837 entries, no difference |
| Species' rules, placements, light tests per dimension | recorded |
| Shared group bytes, finalizer by species; living shulkers are solid for packs, new chunks and spawner blocks, boats for spawner blocks | hand |
| Biome of a column (`CH_BIOME` 0 to 9 old terrain, from 10 on pack id + 10) to that biome's lists | data: all 68 biomes, 837 entries, through the default `_spawn_biome_fn` (`Lt_biomes`, `test/biome_lists.py`) |
| Slime chunks | recorded, see above; model |
| Regional difficulty | recorded |
| Moon, despawning (instant, random, idle time, persistence) | hand |
| Animals of new chunks | recorded; model: 213 animals |
| Phantoms, spawner blocks | hand |
| 200,000 ticks | none within 24 blocks, none in a block; at most 73 monsters by the local cap of 70 (it is asked before a pack of up to 4) in the ticks observed, 186,230 ticks at 70 or more |

**Time** per tick, one player, 289 chunks, on stand-in levels: 14 us at the cap, 31 us below. In the
real game 43 us with the default `_spawn_surface_fn`, 575 us with `_spawn_surface_scan`.

## spawn.s: simplified or missing
- No world border and no mod hooks.
- Cave biomes: the running game sees them, through `_gen_biome` (worldgen.s). `test/e2e_animal_water.py`, part lush, of the
  water animals' agent had axolotls spawn in a flooded cave filled with lush_caves. Dripstone caves and the deep dark go the same way, not
  tried. Without worldgen.s (module tests) and in worlds of our older terrain the default is used: one biome per column, that of the surface.
- By reading both sources, not measured: Horizon zooms saved biomes too (natural_spawning.rs `zoomed`), but for a chunk with saved biomes `_gen_biome` asks `_save_biome` with the block itself, without the
  zoom (`_cl_zoom`) it uses for generated ones. Borders between biomes may lie a few blocks off there. worldgen.s's owner has to look.
- Chunks with a loaded neighbour count as ticking; chunks loaded by anything but players are not modelled.
- Every survival player counts for "a player is near"; at most 64 players and 4096 spawn costs per pass.
- Light settings of a dimension are constants by `LVL_DIM`. A custom dimension gets the overworld's.
- Persistence is only `EF2_PERSIST`: whoever names, tames, leashes or mounts a mob must set it.
- Spawner blocks keep only the entity id of their data: no equipment, position or `custom_spawn_rules`.
- Tropical fish always come as a school. Horizon and vanilla end the pack when one is not (`isMaxGroupSizeReached`,
  `natural_spawning.rs`); the recorder always schools, so the recordings do not show it. Trial spawners, patrols, traders, cats, sieges and wardens are not here.
- In the nether and the end the finalisation of generated animals is seeded from the region random's next long.
- `_hostile_finalize` draws from `LVL_RNG`. That follows vanilla, but only while `_ent_spawn` draws nothing from it.
- `hostile.s` computes the difficulty itself from `_hostile_inhabited`. Point that at the chunk's inhabited time, or
  let it call `_spawn_difficulty`.

## entsave.s: exports
| Function | Meaning |
|---|---|
| `_entsave_init()` -> 0/-1 | Once, after `_pack_open`. Registers items, orbs, falling blocks, TNT, arrows, tridents, thrown items, fireballs, skulls, wind charges, spit, shulker bullets, rockets, eyes of ender and clouds |
| `_entsave_register(w0 type, x1 read, x2 write, w3 flags)` | A species' own tags. Later calls replace earlier ones |
| `_entsave_register_named("zombie husk", read, write, w3 flags)` -> count | The same for several names, one space apart |
| flag 1, flag 129 | 1 (ESF_HOSTILE): attributes live in EN_EXTRA as in hostile.s. 129 (with ESF_OWN): EN_EXTRA is the species' own (evoker, illusioner, vex) |
| `_entsave_open(LVL*)` -> 0/-1 | After `_save_init`. Makes the folders `entities` and `asm_chunks` and finishes a save that was cut short. One level at a time: -1 while another is open |
| `_entsave_player(u8 ids[2][16])` | Before `_entsave_open`, with what `_save_owner_ids` gives: sets `_entsave_player_uuid`, and what belongs to the second UUID goes to the first as chunks load |
| `_entsave_load(LVL*, w1 cx, w2 cz)` -> n | Entities that appeared; -1 damaged, -2 unreadable: then nothing is written over it |
| `_entsave_save(LVL*, cx, cz)`, `_entsave_save_all(LVL*)` -> 0/-1 | Queue the record(s) that changed |
| `_entsave_unload(LVL*, cx, cz)` -> 0/-1 | Queues, then removes the chunk's entities |
| `_entsave_seal()` | Main thread. Everything queued so far is one batch: after a crash all of it is there or none |
| `_entsave_write()` -> 0/-1 | Any thread. Compresses and writes the sealed batches in order. On failure the rest stays queued |
| `_entsave_flush()` -> 0/-1 | Main thread. Both |
| `_entsave_put_side(LVL*, w1 rx, w2 rz, x3 bytes, x4 len)`, `_entsave_get_side(LVL*, rx, rz, u64 *len)` | A file of `asm_chunks/` that belongs to the batch |
| `_entsave_record(path, w1 slot, out[2])` -> 1/0/-1 | One record of any region file, unpacked |
| `_entsave_file(buf, LVL*, w2 SP_*, x3 name format, w4, w5)` -> 0/-1 | Every path of entsave.s and entworld.s, from `_save_path` of save.s |
| `_entsave_step_fn` (data) | Tests: called with 1 to 4 between the steps of a write |
| `_entsave_kept(LVL*, cx, cz)` -> n | Entities of the chunk that wait as NBT |
| `_entsave_reset()` | Leaves the world: flushes, forgets everything |

`read(EN*, const NV *compound)` runs after the common tags, `write(EN*, NW*)` into the open compound.

| Flag | Meaning |
|---|---|
| 1 | hand and loot bits as in hostile.s (`EN_DATA0+8`: 4 left handed, 16 picks up loot) |
| 2 | left handed as in passive.s (`EN_DATA0+8`: 32) |
| 4 | read answers 1, or 0 = this one stays NBT |
| 8 | always stays NBT |

Data: `_entsave_player_uuid` (16 bytes like `EN_UUID`: whose arrows are the player's), `_entsave_player_id` (0x7fffffff),
`_entsave_owner_fn` (two pointers, 0; with more than one player: +0 fn(EN*, u64 out[2]) -> 1 when out is the owner's UUID to save, +8 fn(EN*, x1, x2 UUID) -> value for `EN_OWNER`; 0 = as without it),
`_entsave_follow_fn` (0; set it to aicore.s's `_nav_visits`: called when a load changes `AI_FOLLOW`),
`_entsave_lost` (records over 1 MB that were not written; the older one stays on disk).

**A new UUID of the player** (`entity_nbt.rs migrate_player_uuid`): every array of four ints in a loaded chunk that equals the old
UUID becomes the new one, at any depth, also in entities that stay NBT. `t_entsave.s` has the tags of Horizon's own test
(Owner, Thrower, angry_at, a list, a compound), an array of five ints that only starts like it, somebody else's UUID, and
the case of two equal UUIDs, where nothing changes. `t_entpassive.s` does it with tame wolves and cats of passive.s.

### What is kept
- An unknown type, or a known one that is not alive and has no functions (painting, minecart), stays as its bytes.
- An item entity whose item is unknown stays as its bytes.
- A tag that no writer wrote is copied from the loaded compound, unless its absence means something (NoGravity, NoAI, ...).
- Living types without functions appear with the common tags and keep the rest.
- `horizon:finalize`, which the generator writes, goes when the mob is loaded, and `_spawn_finalize_fn` runs once (reason 6, STRUCTURE), before its passengers. In a /summon it only goes.
- A UUID that is already in the level is not loaded twice. Entities that enter a chunk not loaded yet are merged with it.

### State it reads and writes
| Type | Fields |
|---|---|
| all | position, motion, rotation, UUID, fall distance, fire, air, ground, `EF2_*`, invulnerable, silent, portal cooldown as loaded |
| living | health, highest health (as `attributes`), absorption, hurt and death time, frozen, effects, six equipment slots, NoAI, persistence |
| hostile.s's types (flag 1) | also follow range, knockback resistance, reinforcement chance and attack damage, `EN_EXTRA` +0..+24 |
| passive.s's types (flag 2) | also `EN_EXTRA` +32, finalizeSpawn's share of the follow range, as vanilla's modifier `random_spawn_bonus` |
| item, orb, falling block | `itement.s`'s layout: `EN_DATA0`, `EN_EXTRA`, `EN_PICKUP`, `EN_STACK` |
| TNT | `EN_DATA0` fuse |
| arrow, trident, thrown | `projectile.s`'s `PJ_*`, `EN_STACK`, `EN_OWNER` |

These offsets belong to `hostile.s`, `passive.s`, `itement.s`, `explode.s` and `projectile.s`. entsave.s repeats them, so moving one
there breaks saves without an error. Treat them as published.

A live attribute that is not its type's own value is saved as the `base` of its entry. A loaded entry that still gives
the live value keeps its modifiers. If the species writes an `attributes` list itself (the horse), the lists are merged.

Two tags are our own, for arrows: `horizon_asm:punch` and `horizon_asm:effect`. Vanilla ignores them.

### Tested (`test/t_entsave.s`, real entity, item, pack; second run with the real hostile.s, aicore.s and projectile.s)
- Zombie (baby, gear, effects, flags, conversion timers), item, arrow in a log, orb, anvil and TNT come back equal.
- 60 zombies, husks, skeletons and creepers from `_hostile_finalize` come back with the same flags, gear and rolled
  attributes, three times in a row, one of them a leader. The same test fails on the version without attributes.
- `test/t_entpassive.s`: 14 animal species with the real passive.s, 6 of each (plain, young, in love, tame, sheared,
  hurt, ...), come back equal three times in a row, follow range included.
- Falling blocks: `HurtEntities` without a tag is 1 for the three anvils and 0 for sand; numbers count by their low byte.
- Tag names and types against a list taken from Horizon's `entity_nbt.rs`.
- A hand-made record with an unknown type, an unknown item, unknown tags and a leader's modifiers; a species with its own
  `attributes`; negative chunks and region borders; an emptied chunk loses its record; a damaged record stays as it is.
- Fireballs, a wither skull, a wind charge, spit, shulker bullets, a rocket, an eye, clouds and a loyal trident from a record written
  by hand after `entity_nbt.rs`, `potions.rs` and `end.rs`: their values once loaded, the tags after a save, the values once more.
  The breeze's wind charge and the dragon's fireball go the same way without a check of their own. In the game (`test/e2e_shots.py`)
  `/summon` makes all ten kinds, and the seven that hang in the air (not spit, bullet and eye) are there again after closing.
- 40 rounds of growing and shrinking records in one file, 634 zombies back.
- A separate Python parser read the zombie, item and arrow record and the file of the 40 rounds: every record parses to
  its last byte, no sector is used twice, no tag appears twice.

Time: 3 to 5 us per zombie to encode, 3 to 17 ms to write 6 chunks (flush it from a job).

### Simplified or missing
- Live entities without functions here or registered are **not saved**. Cushions, leash knots and interactions are not in the game.
- A cloud's `potion_contents` go back as they came; Horizon writes them out effect by effect. `DurationOnUse` survives as loaded and
  does nothing. Dragon's breath is not saved, as in Horizon.
- An eye of ender that is loaded has no target: it shatters after its 81 ticks, also one that was thrown.
- A rocket is tied to nobody after loading. The item a player shot a projectile with, and whom an arrow has pierced, are not saved.
- Riders stay as NBT inside their vehicle: not lost, but not visible until riding exists.
- Attributes that are not in the table above, weaker effects hidden under stronger ones, an unusual TNT power or block, a
  falling block's block entity, and a spectral arrow's duration only survive as loaded; the game does not act on them.
- Records of older versions are read as they are: no DataFixers.

## What main.s does
1. After `_pack_open`: `_jm_init`, `_proj_init`, `_ent_init`, `_itement_init`, `_ai_init`, then `_hostile_init` (it crashes without the AI's init), the
   other species, `_spawn_init` (needs passive.s linked), `_entsave_init`, then
   `_entsave_register_named("zombie husk ...", _hostile_nbt_read, _hostile_nbt_write, 1)` and
   `_entsave_register_named("pig cow ...", _passive_nbt_read, _passive_nbt_write, 2)` (all 14 names: PARITY-passive.md).
   Set `_entsave_follow_fn` to `_nav_visits`.
2. The rest is entworld.s: see PARITY-entworld.md. Each tick and level: fill `_spawn_env`; `_ew_tick`; `_spawn_tick`;
   `_spawn_despawn_all`; entity ticks; spawner block entities are trial.s's. Not in a multiplayer client.

## Tests
```
tools/t.sh spawn ../test/stub_spawn rng json nbt
ASFLAGS="-Wa,-defsym,REALPACK=1" tools/t.sh spawn ../test/stub_spawn rng json nbt pack
python3 -I test/biome_lists.py      # after that run: every biome's lists against the player's own game file
ASFLAGS="-Wa,-defsym,SCAN=1" tools/t.sh spawn ../test/stub_spawn rng json nbt      # times the slow scan
tools/t.sh entsave entity item pack rng nbt json jmath ../test/stub_level
tools/t.sh entworld entsave entity item pack rng nbt json jmath ../test/stub_level
```
`-Wa,-defsym,NOSOAK=1` leaves the 200,000 ticks out. The recordings are read by `test/spawn_rec.inc`; the last two need
REALPACK. The animals' save test has its command in the head of `test/t_entpassive.s`. The run with the real hostile.s, aicore.s and projectile.s is in the head of `test/t_entsave.s`.

## Names (for `src/entname.s`)

| Call | What it does |
|---|---|
| `_entsave_tag(EN*, key, const NV* or 0)` | sets or removes one key of the entity's kept compound, so it is saved. Keeps `EF2_NAMED` and `EF2_NAMESHOWN` right for `CustomName` and `CustomNameVisible` |
| `_entsave_name_slot(EN*) -> x0` | where the converted name may be kept, 0 when the entity has no compound |
| `_entsave_name_free` | pointer to the function that frees such a name, called when it changes, the entity goes or the world closes |

Axolotl, cod, pufferfish, salmon, tadpole and tropical fish with a name do not vanish far from the player (`SPF_NAMED`).

## Compared with what Horizon's server wrote
`test/entoracle.py` with `test/t_entoracle.s` puts every entity of `build/mpserver/*/server/world` (1160 of 28 kinds, written by Horizon)
through this game's load and save, and once more after living for a tick. Key names, tag types and values come back the same, except:
- Two armor stands lose `Dimension` and `HurtByTimestamp`; armor stands get `LeftHanded`, `CanPickUpLoot` and `PersistenceRequired`, which
  Horizon does not write for them. A rotation of 360 becomes 0.
- Cushions are not in the game yet, and the item frame could not be made there, because its wall was missing.
- It found a mistake: evoker, illusioner and vex lost their spell time and life time to attributes (needs `entsave-own-illager.patch`).
Not compared, because those files have none: an arrow, a burning baby zombie.
