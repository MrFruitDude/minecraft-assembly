# Hostile mobs (`src/hostile.s`)

33 species: zombie, husk, drowned, zombie villager, zombified piglin, skeleton, stray, bogged, parched, wither skeleton,
creeper, spider, cave spider, slime, magma cube, enderman, witch, silverfish, phantom, pillager, vindicator, piglin,
hoglin, zoglin, blaze, ghast, guardian, breeze, shulker, elder guardian (`elder.s`), frostbite, endermite, piglin brute. The minds of
piglins, brutes and hoglins are in `piglin.s` (`docs/PARITY-piglin.md`). Ravager, evoker, vex and illusioner are in `raiders.s`, which also wraps
the ticks of pillager, vindicator and witch and keeps a pointer for those at EN 632. Everything runs on the main thread.

## Exports
| Function | Meaning |
|---|---|
| `_hostile_init(void)` | once, after `_pack_open`, `_jm_init`, `_ent_init`, `_ai_init`, `_proj_init`. Looks up every name, registers every species |
| `_hostile_finalize(EN*, LVL*, w2 reason)` | a new mob's baby chance, gear, size and rolled attributes. Not for a loaded one. Draws from `LVL_RNG` and the mob's own random |
| `_hostile_effective(LVL*)` -> s0, `_hostile_special(LVL*)` -> s0 | local difficulty from `_hostile_inhabited`, and its special multiplier |
| `_hostile_brightness(EN*)` -> s0 | light at its eyes as brightness 0..1 |
| `_hostile_keeps(EN*)` -> w9 | asked by `spawn.s`, which lets mobs vanish: see its head |
| `_hostile_forgive(EN*)` | `gamecmd.s`, when the player dies: an enderman or zombified piglin is no longer after them |
| `_hostile_tick(EN*)`, `_hostile_hurt(EN*, w1 type, s0 amount, x2 who)` -> w0, `_hostile_death(EN*, w1 type, x2 who)` | registered with `_ent_register`; nobody else calls them |
| `_hostile_xp(EN*)` -> w0 | experience it gives. Draws from its own random when it wears something |
| `_hostile_nbt_write(EN*, NW*)`, `_hostile_nbt_read(EN*, const NV*)` | the species' own fields, in and out of the open compound |
| `_hostile_cure(EN*, w1 ticks)` -> w0 | starts the cure of a zombie villager, 0 = it is none |
| `_hostile_ambient(EN*)` | its call, now. For a mob out of a spawn egg |
| `_hostile_has_young(w0 type)` -> w0 | 1 = this species has young |
| `_hostile_egg_baby(EN *child, EN *parent)` | makes the child young, for a spawn egg used on its own kind |
| `_hostile_deflect(ctx, target, EN* projectile)` -> w0 | for `PH_DEFLECT`, set by `itemuse.s`: a breeze turns back all but wind charges. Plays the sound |
| `_hostile_atan2(d0 y, d1 x)` -> d0 | fdlibm's atan2, which is Java's |

`reason` is vanilla's EntitySpawnReason (`horizon-mod-vocab/src/world/types.rs`): 0 natural, 1 chunk generation,
2 spawner, 3 trial spawner, 4 reinforcement, 5 patrol, 6 structure, 7 event, 8 command, 9 spawn egg, 10 mob summoned,
11 conversion, 12 breeding, 13 triggered, 14 jockey, 15 dispenser, 16 bucket, 17 load, 18 dimension travel.

Goals (`GL`, usable by other species): `_gl_swell`, `_gl_spider_attack`, `_gl_break_egg`, `_gl_crossbow`,
`_gl_drowned_{water,trident,melee,beach,up}`, `_gl_cube_{float,attack,turn,hop}`,
`_gl_ender_{freeze,look,take,leave}`, `_gl_witch_heal`, `_gl_silver_{wake,merge}`,
`_gl_phantom_{target,strategy,circle,sweep}`, `_gl_blaze_attack`, `_gl_ghast_{float,look,shoot}`, `_gl_guardian_{attack,stroll}`,
`_gl_shulker_{attack,peek}`. The breeze has no goals but a brain of its own, in `AI_USER`.

## What main.s must do
| Variable | Set it to | Without it |
|---|---|---|
| `_hostile_vt` | VT* of the player | nothing hurts the player |
| `_hostile_arrow` | `_proj_mob_arrow` | bows and crossbows shoot nothing |
| `_hostile_difficulty` | `_spawn_difficulty`, once. `_hostile_inhabited` is then not needed | own formula with `_hostile_inhabited` (i64 ticks), 0 unless written |
| `_hostile_push` | fn(d0, d1, d2): add to PL_VEL | a hoglin does not throw the player |
| `_hostile_biome` | fn(LVL*, w1 x, w2 y, w3 z) -> biome id or -1 | every zombie villager is of the plains |
| `_xpl_cb` | XC with XC_PLAYER = an XP kept up to date every tick | arrows, fireballs and blasts miss the player |
| `_proj_hooks` | PH_EFFECTS reads the potion in the stack | a witch's potions do nothing |
| `_hostile_gaze`, `_hostile_gold` | set by `itemuse.s`. u32, 1 = wears a gaze disguise, piglin-safe armour | 0 |
| `_hostile_place` | set by `itemuse.s`. fn(LVL*, w1-w3, w4 state) -> state, or -1 when it cannot stay: updateFromNeighbourShapes, canSurvive | an enderman's block keeps its state |
| `_hostile_cured` | set by `itemuse.s`. fn(EN*) -> 1 when it put the villager there | a cure never ends |
| `_hostile_enchant` | set by `mobench.s` (`_mobench_init`). fn(SK*, LR*, s0 special, w2 provider): 0 mob_spawn_equipment, 1 pillager_spawn_crossbow | spawned gear is never enchanted |

Also:
- A golden apple on a zombie villager with weakness: `_hostile_cure(EN*, 3600 + nextInt(2401))`. `_iu_mob` does it.
- Register `_hostile_nbt_read` and `_hostile_nbt_write` with entsave.s for every name but the elder guardian's.
- Death hook: when `HD_FLAGS` has 524288 (a ghast's own fireball killed it), give loot.s `LC_DAMAGE` = `minecraft:fireball`; the hook gets `minecraft:thrown`.
- Set `_entsave_follow_fn` to `_nav_visits` for loaded mobs. hostile.s calls it whenever it sets the follow range itself.

Weak stand-ins in hostile.s, so that it links alone: `_rdr_heals`, `_veh_of`, `_veh_unlink`, `_ge_post`, `_bg_shove`, `_entsave_nbt`, `_name_copy`, `_name_plain`, `_port_border`, `_xpl_player_id`.

## State offsets (published; entsave.s, spawn.s and the renderer repeat them, so they do not move)
| Offset | Name | Type | Species: meaning |
|---|---|---|---|
| 280 | HD_A | i32 | creeper: swell 0..30. slime, magma cube, phantom: size. enderman: carried block state, 0 none. zombies, skeleton: conversion ticks left + 1, 0 none. zombie villager: cure ticks left + 1. witch: ticks left of its drink. silverfish: ticks to its call. ghast: power. piglin, hoglin: ticks outside the nether |
| 284 | HD_B | i32 | creeper: swell a tick ago. zombies, skeleton: ticks under water, in powder snow. zombie villager: level. witch: its potion. blaze: ticks to the next height. ghast: ticks to the next push. guardian: beam ticks |
| 288 | HD_FLAGS | u32 | all: HDF, below |
| 292 | HD_C | i32 | zombie villager: profession + 1. hoglin: headbutt ticks left, 10 at a hit. cubes: f32 squish |
| 296 | HD_D | i32 | zombies: ticks in powder snow. zombie villager: type. cubes: f32 squish a tick ago |
| 300 | HD_E | i32 | zombies: that conversion's ticks left + 1. cubes: f32 target squish |
| 304 | HD_FUSE | i32 | creeper: fuse, 30 |
| 308 | HD_RADIUS | i32 | creeper: blast radius, 3 |
| 560 | HX_FOLLOW | f64 | follow range with what spawning rolled; also in AI_FOLLOW |
| 568 | HX_KBRES | f64 | knockback resistance, likewise; also in E_KBRES |
| 576 | HX_REINF | f64 | reinforcement chance |
| 584 | HX_ATTACK | f32 | attack damage without the weapon |
| 588 | HX_DIR, HX_SHIELD | i32 | creeper: swell direction; everybody else: the EN_AGE from which it can be hurt again (`invulnerable_time`, `_hostile_shield`) |
| 592 | HX_AMB | i32 | ambient sound timer |
| 596 | HX_SPEC | u32 | species index + 1, 0 = not set up yet |
| 600 | HX_EFFECT | u32 | spider: 1 speed, 2 strength, 3 regeneration, 4 invisibility |
| 608 | HX_FALL | f64 | fall distance before the living tick |
| 616 | HX_EGG | i32 | ticks on a turtle egg |
| 624 | HX_TMP | f32[2] | while NBT is read |

| | | | **breeze:** 280 pose (0 stands, 1 shoots, 2 inhales, 3 jumps, 4 slides). Age + 1 at which it began to: 284 idle, 292 slide, 296 slide back, 300 inhale, 304 jump, 308 shoot; 0 = not now |
| | | | **shulker:** 280 colour 0-15, 16 none. 284 the face it clings to, 0 down to 5 east. 292 how far it wants to open, percent. 296, 300 f32 how far it is open, now and a tick ago |

HDF: 1 charged creeper, loaded crossbow, blaze on fire, ghast's mouth open, guardian's beam on. 2 ignited creeper.
4 left handed. 8 breaks doors. 16 picks up loot. 32 angry (enderman, zombified piglin). 64 patrol leader. 128 sheared
bogged. 256 climbing spider. 512 crossbow being drawn. 1024 cube was on the ground. 2048 enderman stared at. 4096 drowned
looks for land. 8192 drowned swims. 16384 witch drinks. 32768 shulker: `E_ARMOR` holds the 20 of a shut shell. 65536 silverfish gone into a stone. 131072 phantom dives.
262144 guardian swims. 524288 ghast hit by its own fireball. 1048576 immune to zombification. 2097152 piglin cannot
hunt. 4194304 vindicator Johnny. 8388608 piglin, brute or hoglin fights. 16777216 piglin dances.

A zombie villager's `Xp`, offers and gossip are kept beside it by `vilfolk.s`; it stays loaded when it has any.

312: piglins, brutes and hoglins keep the number of their record in `piglin.s` there. 316 is not used. A guardian's target is `EN_TARGET`, its beam is flag 1 with its ticks at 284.

Villager type: 0 plains, 1 desert, 2 jungle, 3 savanna, 4 snow, 5 swamp, 6 taiga. Profession: 0 none, 1 armorer, 2 butcher,
3 cartographer, 4 cleric, 5 farmer, 6 fisherman, 7 fletcher, 8 leatherworker, 9 librarian, 10 mason, 11 nitwit, 12 shepherd,
13 toolsmith, 14 weaponsmith. Witch's potion: 1 water breathing, 2 fire resistance, 3 healing, 4 swiftness.

For the renderer (`entmodel.s`): a zombie villager's `ED_D0` is 296, `ED_D1` is 292 - 1, `ED_D2` is 284, and it shakes while
280 > 0; `Lin_zvillager` does not map them yet. Husks and drowned also shake while 300 > 0, converting piglins and hoglins
outside the nether too; the renderer does not do that yet.

Lost in a save, because they are in `AI_USER`: ticks of anger towards a UUID, a phantom's flight, a blaze's height.

`HA`, what `_hostile_arrow` gets: 0 f64[3] start, 24 f64[3] direction, 48 f32 speed, 52 f32 uncertainty, 56 f64[2] base
damage terms, 72 u32 effect id + 1 or 0, 76 i32 its ticks, 80 u32 fire ticks, 84 u32 0 arrow 1 trident, 88 const SK* or 0. Size 96.

## Tested
Compared with recordings of Horizon, bit for bit:
- `host_final.bin`: 9,574 of 9,984 spawns, all 26 species, 11 fields (flags, size, items, attributes, health, both random states, effect). The other 410 have an enchanted item: with `REAL_ENCH` (second command in the test's head) they are compared too, with the number of enchantments, and agree. The records are 120 bytes apart, not 128 as FIXTURES2.md says.
- `host_trace.bin` with the real modules: all 4,120 ticks of zombie, skeleton without a bow, creeper, spider, a burning skeleton and a zombie behind a wall. Position, velocity, rotations, health, fire, random (`test/t_aitrace.s`); swell, 67 hits with their damage, 4 explosion ticks (`test/t_hostile.s`).
- `host_final2.bin`: all 1,152 spawns of zoglin, breeze and shulker, the same fields.
- `host_nether.bin` with the real modules and Java's sine: all 4,800 ticks of zoglin, breeze and shulker against a player (`test/t_hostbrain.s`). Flags, position, velocity, rotations, health, fire, random, the breeze's pose, how far the shulker wants to open, the zoglin's hits with their damage, 48 shots. Not in the recording: how the zoglin throws the player, flying shots, a teleport of the shulker (none happens).

With the real entity, aicore, path, projectile, explode, vitals, combat and item (`test/t_hostile.s`; bounds by hand):
- Zombie round a pit: target on tick 9, first hit 118, then every 20 ticks, 3 damage. Skeleton: first shot 31, every 60 ticks on normal, 40 on hard, 7 to 13 blocks away. Creeper: swells from 59, blast on 89. Spider: up a wall by tick 87, hit on 94. Zombie in the sun: on fire on 29, dead on 360; not with a helmet.
- Three zombified piglins: hitting one makes all three angry.
- Zoglin with the real modules: hits every 41 ticks, 16 as a baby.
- 25 species (all but the cave spider) for 1,200 ticks next to the player: all hurt the player except enderman and zombified piglin, as it should be. That says they work, not that the numbers are Horizon's. The witch's potions are harming ones by a hook of the test.

With stand-ins, expected values from a separate Python transcription of the Rust or by hand: slime and magma cube hops and
splits, enderman teleports, stare and blocks, witch, phantom and guardian flight, blaze and ghast shots, crossbow timing of pillager and
piglin over 300 ticks with every draw, hoglin's throw, zombified piglin's anger and speed, conversions (901, 441, 301
ticks), the cure with iron bars, reinforcements, hit effects, experience, despawning, NBT of 22 cases,
the words of cubes, hoglin and zombie villager that the renderer reads; hoglin to zoglin after 300 ticks with nausea, the zoglin's prey, throw, sounds and young;
one crossbow in 300 enchanted again (6,000 pillagers). A split's halves take name, silence, invulnerability and NoAI; only "Johnny" makes a Johnny (with a stand-in for `entname.s`). Ten deliberate errors in the zoglin's code, all found. `test/t_entsave.s` also passes with the real hostile.s.

**Breeze** (`test/t_breeze.s`): 28 scenes of 2,000 ticks against `test/t_breeze_ref.py`, a second transcription of `breeze.rs` and `monster_brain.rs`:
pose, memories, behaviours, both randoms, place, way, looks, shots, every sound, and what it asks of the path finder and the lines of sight.
Also ladders, slippery ground, levitation, the thud of a fall, `atan2` at its seams, damage and deflection.
**Shulker** (`test/t_shulker.s`): 37 scenes of 400 ticks against `test/t_shulker_ref.py`: lid, armour, randoms, teleports, head, box, goals, sounds, events, bullets, whom the lid moves.
Deliberate errors, one at a time: 602 of 659 found in the breeze, 340 of 376 in the shulker. Not found in the breeze and not harmless: three branches no scene
reaches (a jump that ends while it still inhales, a view that begins inside the second box of a block's shape, a slide away that would bring
it nearer) and the head's yaw of the tick before, which the test does not compare. Those were compared with the Rust by reading only.
Both run on stand-ins (`stub_worldlog.s`, `stub_hostile.s`); the recording above covers four seeds of one scene.
With the real modules (`t_hostile.s`) only whether they work: the breeze takes its poses, jumps, lands and shoots; the shulker opens, shoots, hits,
takes the wall when its floor goes, and teleports to a place that holds it when the wall goes too.
In the game: `test/e2e_breeze.py`, passed three times in a row with the waiting shulker patches, and three times with the mount patches on top. The scene in which an opening lid pushes a pig and the player came later. With it everything passed again: once with the shulker patches alone, three times with the shulker, mount and piglin patches.

Not tested: a drowned's own goals beyond hurting the player, pillager and vindicator against villagers, turtle eggs, silverfish in stones
with the real level.

## Simplified or missing
- **Everywhere:** no riding or jockeys. Conversion keeps the entity id. No particles. No drop chances (experience counts picked-up items). Rain ignores the biome. No `ClimbOnTopOfPowderSnow`. No group data between pack members. Teams are ignored.
- **Zombies:** no walk through villages. Spears are in `spear.s` (`docs/PARITY-spear.md`). Reinforcements use the overworld's light rules and a rough test of the ground. A turtle egg is eaten at the goal's block. Drowned: no slow travel under water, libm `atan2`.
- **Zombie villager:** the player who cures it is not saved.
- **Creeper:** no effect cloud.
- **Cubes:** hurt and death volume 1.0. Magma cubes have no lava jump. Team and portal cooldown do not pass to a split's halves.
- **Enderman:** no world border or entity collisions when it teleports, no event 46, endermites are not checked for reach. Who it is angry at is not saved.
- **Witch, pillager, vindicator:** raids, patrols, doors, holding ground and raider NBT are not here but in `raiders.s` (`docs/PARITY-raid.md`).
- **Breeze:** crumbs and trail are not drawn. The threshold for swimming (`Lswimdepth`) comes with `shulker-entity.patch`.
- **Shulker:** with `shulker-*.patch` its box opens to all six sides (`_ent_set_lid`, `PF_LID` in `entity.s`), for whoever aims, sweeps, places a
  block or looks for room; with `shulker-solid.patch` on top of `mounts-2.patch` one stands on it, is stopped by it and by its lid, and leaves it when it
  teleports. Left: jumping out of a fluid does not ask for solid entities; its lid leaves paintings and frames alone; it never defends a team; no slide
  of the model after a teleport.
- **Crossbows:** no Quick Charge or Multishot. The loaded arrow is a flag, not a component. `_proj_mob_arrow` draws a triangle that Horizon's crossbow arrow does not.
- **Phantom:** sees only the local player. **Guardian:** libm `sin` and `cos`, no event 21, no flop sound, no home, tail and spikes do not move.
- **Blaze, ghast:** shot sounds go through level events 1018, 1015, 1016.
- **Zombified piglin:** the two delays are drawn at the end of the tick in which it gets a target.
- **Piglin:** a door goal stands in for InteractWithDoor. **Hoglin:** attack knockback is 1.0, because ET has no such field. The rest is in `docs/PARITY-piglin.md`.

## Enchanted gear (`src/mobench.s`)
`_mobench_init()` -> 0 or -1, after `_loot_init`, `_work_init` and `_hostile_init`. `_mobench(SK*, LR*, s0 special, w2 ME_*)`: all seven
providers of the game, `EnchantmentHelper.enchantItemFromProvider`. 0 `mob_spawn_equipment`, 1 `pillager_spawn_crossbow`,
2 and 3 `raid/pillager_post_wave_3` and `_5`, 4 and 5 `raid/vindicator` and `_post_wave_5`, 6 `enderman_loot_drop`. `raiders.s` asks for 2 to 5,
`mobgear.s` for 6. The values are constants in the file: the pack does not carry `enchantment_provider`, so a data pack cannot change them.
It uses `_loot_ench_select_lr` (new in `loot.s`: the choice of `_loot_ench_select` from an `LR`) and `_work_ench_apply`.
`test/t_mobench.s`: 1,152 cases against a Python reference that reads the player's jar: every enchantment, its level, the random's state.
Eight deliberate errors in it and in `loot.s`, all found.

## Tests
The commands are in the heads of `test/t_hostile.s`, `test/t_hostbrain.s`, `test/t_breeze.s` and `test/t_shulker.s`. The last two hold the tables their Python files make. Without `build/pack/26.4.1.pack` it skips; without `build/fixtures2` only the recordings do.
