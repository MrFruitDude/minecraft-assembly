; Natural spawning: caps, chunk order, positions, every species' spawn rule, despawning, chunk
; animals, phantoms, regional difficulty and monster spawner blocks. Manual: docs/PARITY-spawn.md.
; Ported from reference/horizon crates/horizon-client/src: mobs/{spawn_selection,spawn_rules,spawning,
; spawner,ai}.rs, spawn_chunk_order.rs, game/mobs/natural_spawning.rs, game/interface/stats.rs and
; crates/horizon-client-core/src/fastutil_order.rs. Everything runs on the main thread.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.set ANIMAL_DEFS_ONLY, 1
.include "../animal_land_ops.s"

.set MAXPLAYERS, 64
.set NV_COUNT, 20       ; list length of a reader value (nbt.s)
.set MAXCHARGES, 4096
.set MAXTYPES, 256
.set MAXBIOMES, 256

; C: the pass's context, in x28 everywhere below
.set C_LVL, 0
.set C_RNG, 8           ; LR* or XR* the checks draw from
.set C_RKIND, 16        ; u32 0 = LR, 1 = XR
.set C_REASON, 20       ; u32 RS_*
.set C_PLAYERS, 24      ; f64[3] each, no spectators
.set C_NP, 32           ; u32
.set C_DARKEN, 36       ; i32 sky darken
.set C_THUNDER, 40      ; u32
.set C_SEA, 44          ; i32
.set C_DIM, 48          ; u32
.set C_DIFF, 52         ; u32
.set C_SLIME, 56        ; f32 surface slime chance
.set C_AMBIENT, 60      ; f32 ambient light
.set C_SV, 64           ; SV* of the level
.set C_SPAWNABLE, 72    ; u32 chunks in the counter
.set C_NCHARGE, 76      ; u32
.set C_MINY, 80         ; i32
.set C_TOPY, 84         ; i32 first y above the level
.set C_CX, 88           ; i32 the chunk being filled
.set C_CZ, 92
.set C_COUNTS, 96       ; i32[8]
.set C_PCOUNTS, 128     ; i32[8] for every player
.set C_GROUP, 128+MAXPLAYERS*32     ; what the finalizer gets as x3: C_GDATA inside a pack, else NULL
.set C_GDATA, C_GROUP+16             ; 32 bytes a pack's members share (vanilla's SpawnGroupData), 0 at its start
.set C_SIZE, C_GDATA+32

; SE: _spawn_env, what main.s knows and LVL has no field for
.set SE_DARKEN, 0       ; i32 sky darken 0..11 of the level about to tick, -1 = from the day time
.set SE_SEA, 4          ; i32[3] sea level by LVL_DIM
.set SE_RULES, 16       ; u32 1 spawn_mobs, 2 spawn_monsters, 4 spawn_phantoms
.set SE_HASSPAWN, 20    ; u32 the spawn point is set
.set SE_SPAWN, 24       ; i32[3]
.set SE_SPAWNDIM, 36    ; u32 the LVL_DIM it is in, 0 = the overworld
.set SE_REST, 40        ; const i32*: ticks since each player slept, NULL = 0
.set SE_PFLAGS, 48      ; const u32*: 1 = creative (no target), 2 crouching, 4 lying, NULL = all survival and standing
.set SE_SIZE, 64

; reasons, the numbers of hostile.s
.set RS_NATURAL, 0
.set RS_CHUNKGEN, 1
.set RS_SPAWNER, 2
.set RS_TRIAL, 3
.set RS_REINFORCE, 4

; SP: one entity type
.set SP_RULE, 0         ; u8 R_*
.set SP_TAG, 1          ; u8 SB_ bit of the ground tag, 0 = none
.set SP_WALK, 2         ; u8 W_*
.set SP_OBST, 3         ; u8 O_*
.set SP_PLACE, 4        ; u8 P_*
.set SP_HMAP, 5         ; u8 H_*
.set SP_CLUSTER, 6      ; u8
.set SP_IMMUNE, 7       ; u8 SB_ bit of the tag of dangers it ignores, 0 = none
.set SP_FLAGS, 8        ; u32 SPF_*
.set SP_CAT, 12         ; u8
.set SP_WIDTH, 16       ; f32
.set SP_HEIGHT, 20
.set SP_SCALE, 24       ; f32 room it needs, times its size
.set SP_SIZE, 32
.set SPF_HOSTILE, 1     ; not allowed in peaceful
.set SPF_FIRE, 2        ; fire immune
.set SPF_STAYS, 4       ; removeWhenFarAway is false
.set SPF_FAR, 8         ; canSpawnFarFromPlayer besides its category
.set SPF_LEAF, 16       ; may stand on leaves
.set SPF_ICE, 32        ; may stand on ice
.set SPF_X4, 64
.set SPF_X2, 128
.set SPF_KEEP, 256      ; despawning never touches it
.set SPF_LIVING, 512    ; category misc, but a mob
.set SPF_NAMED, 1024     ; stays once it has a custom name
.set SPF_CAT, 2048      ; despawns once it is 2400 ticks old
.set SPF_KNOWN, 4096
.set SPF_SHULKER, 8192  ; its box is solid
.set SPF_BOAT, 16384    ; so is this one's, for spawner blocks

; events for _spawn_trace_fn (tests)
.set TR_LOCAL, 1        ; w1 category, w2 1 = below the local cap
.set TR_START, 2        ; w1 category, w2-w4 position
.set TR_TRY, 3          ; w1 x, w2 z
.set TR_TEST, 4         ; w1 type, w2-w4 position, w5 1 = the spawn cost is paid
.set TR_SPAWN, 5        ; w1 type, d0-d2 position, s3 yaw
.set TR_COLUMN, 6       ; w1 x, w2 z
; calls _spawn_trace_fn with w0 = kind when one is set. The other arguments are in place already.
.macro TRACE kind
    ADR x9, _spawn_trace_fn
    ldr x9, [x9]
    cbz x9, 1901f
    mov w0, #\kind
    blr x9
1901:
.endm

.set P_GROUND, 0
.set P_WATER, 1
.set P_LAVA, 2
.set P_ANY, 3
.set H_MBNL, 0          ; motion blocking, no leaves
.set H_MB, 1
.set H_SURFACE, 2
.set H_OCEAN, 3
.set O_DEFAULT, 0       ; no liquid, no entity
.set O_ENTITY, 1        ; no entity
.set O_OCELOT, 2
.set O_LIQUID, 3        ; no liquid
.set W_ZERO, 0
.set W_ANIMAL, 1
.set W_MOOSHROOM, 2
.set W_TURTLE, 3
.set W_MONSTER, 4
.set W_GIANT, 5
.set W_GUARDIAN, 6
.set W_SILVER, 7

.set R_TRUE, 0
.set R_MOB, 1
.set R_MONSTER, 2
.set R_ANIMAL, 3        ; ground tag and light, spawners excused from the light
.set R_TAGBRIGHT, 4     ; ground tag and light
.set R_SURFWATER, 5
.set R_DROWNED, 6
.set R_GUARDIAN, 7
.set R_TROPICAL, 8
.set R_BAT, 9
.set R_SKYMONSTER, 10
.set R_NOPLAYER, 11
.set R_GHAST, 12
.set R_GLOWSQUID, 13
.set R_NAUTILUS, 14
.set R_OCELOT, 15
.set R_NOTWART, 16
.set R_PILLAGER, 17
.set R_POLAR, 18
.set R_SKELHORSE, 19
.set R_SLIME, 20
.set R_COLD, 21
.set R_STRIDER, 22
.set R_TURTLE, 23
.set R_AXOLOTL, 24
.set R_N, 25

; bits of the per-state table (u64 each)
.set SB_AIR, 1
.set SB_WATER, 2        ; holds water
.set SB_LAVA, 3
.set SB_COND, 4         ; redstone conductor
.set SB_VALID, 5        ; isValidSpawn for most mobs, for leaf and ice standers
.set SB_VLEAF, 6
.set SB_VICE, 7
.set SB_MAGMA, 8
.set SB_EMPTY, 9        ; isValidEmptySpawnBlock for a zombie
.set SB_BASE, 10        ; the same without the test for dangers
.set SB_BURN, 11
.set SB_OTHER, 12       ; wither rose, berry bush, cactus, powder snow
.set SB_LEAVES, 13
.set SB_GRASS, 14
.set SB_PATH, 15        ; pathfindable on land
.set SB_COLL, 16
.set SB_WBLOCK, 17      ; the block minecraft:water
.set SB_CLEAR, 18       ; canSeeSkyFromBelowWater passes it
.set SB_MYCELIUM, 19
.set SB_SAND, 20
.set SB_INFEST, 21
.set SB_WART, 23
.set SB_PSNOW, 24
.set SB_NBRICK, 25
.set SB_MB, 26          ; motion blocking height map
.set SB_MBNL, 27
.set SB_OCEAN, 28
.set SB_FIRE, 29        ; tag fire
.set SB_PREVENT, 30     ; tag prevent_mob_spawning_inside
.set SB_LIQ, 31         ; water, lava, bubble column blocks
.set SB_T_ANIMALS, 32
.set SB_T_ARMADILLO, 33
.set SB_T_AXOLOTL, 34
.set SB_T_BAT, 35
.set SB_T_CAMEL, 36
.set SB_T_FOX, 37
.set SB_T_FROG, 38
.set SB_T_GOAT, 39
.set SB_T_MOOSHROOM, 40
.set SB_T_PARROT, 41
.set SB_T_POLARALT, 42
.set SB_T_RABBIT, 43
.set SB_T_WOLF, 44
.set SB_LAVACAULDRON, 45
.set SB_CAMPFIRE, 46
.set SB_I_FOX, 48
.set SB_I_POLAR, 49
.set SB_I_SNOWGOLEM, 50
.set SB_I_STRAY, 51
.set SB_I_WITHER, 52
.set SB_I_WITHERSKEL, 53
.set SB_SIGNAL, 54
.set SB_NOSPAWN, 55     ; classes nothing stands on: glass, trapdoors
.set SB_ICE, 56

; SW: one spawn list entry
.set SW_TYPE, 0         ; u32
.set SW_CONST, 4        ; u32 the count is a constant, which draws nothing
.set SW_WEIGHT, 8       ; i32
.set SW_MIN, 12
.set SW_MAX, 16
.set SW_SIZE, 20
; BT: one biome
.set BT_LISTS, 0        ; 8 of {SW*, u32 count, i32 total weight}
.set BT_PROB, 128       ; f32
.set BT_TAGS, 132       ; u32 BB_*
.set BT_NCOST, 136      ; u32
.set BT_LOADED, 140     ; u32
.set BT_COSTS, 144      ; {u32 type, u32 0, f64 charge, f64 budget}[]
.set BT_SIZE, 160
.set BB_DROWNED, 0
.set BB_TROPICAL, 1
.set BB_POLAR, 2
.set BB_SLIME, 3
.set BB_COLD, 4
.set BB_FEWFISH, 5

; SV: what a level keeps between ticks
.set SV_TM, 0           ; tracker nodes: {i64 key, u8 level, u8 computed, u8 used, u8 0, u32 players}
.set SV_TMN, 8          ; u32 capacity, power of two
.set SV_TMC, 12         ; u32 used
.set SV_OK, 16          ; i64* slots of the Long2ByteOpenHashMap, 0 = empty
.set SV_ON, 24          ; u32
.set SV_OSIZE, 28       ; u32
.set SV_ONULL, 32       ; u32 holds the key 0
.set SV_FIRST, 36       ; u32 first queued level
.set SV_NSRC, 40        ; u32
.set SV_IH, 48          ; inhabited time: {i64 key, i64 ticks + 1}
.set SV_IHN, 56         ; u32
.set SV_IHC, 60         ; u32
.set SV_Q, 64           ; 10 of {i64*, u32 len, u32 cap}
.set SV_SRC, 224        ; i32[4] section and use mark of every player
.set SV_PHANTOM, SV_SRC+MAXPLAYERS*16   ; i32 ticks until the phantom spawner runs
.set SV_SIZE, SV_PHANTOM+16

; SM: a spawner block's state, at BE_DATA (spawner.rs)
.set SM_DELAY, BE_DATA      ; i32
.set SM_MIN, BE_DATA+4
.set SM_MAX, BE_DATA+8
.set SM_COUNT, BE_DATA+12
.set SM_NEARBY, BE_DATA+16
.set SM_PRANGE, BE_DATA+20
.set SM_RANGE, BE_DATA+24
.set SM_TYPE, BE_DATA+28    ; u32 entity type + 1, 0 = empty
.set SM_NPOT, BE_DATA+32    ; u32
.set SM_POT, BE_DATA+40     ; {u32 type + 1, i32 weight}*, malloc'd

; ================================================================ tables
.macro NAMED text, val              ; {cstr, u64}
    .section __TEXT,__cstring,cstring_literals
Lnm\@: .asciz "\text"
    .data
    .quad Lnm\@, \val
.endm
.macro SPEC name, rule, tag, walk, obst, place, hmap, cluster, immune, flags
    .section __TEXT,__cstring,cstring_literals
Lsn\@: .asciz "minecraft:\name"
    .data
    .quad Lsn\@
    .byte \rule, \tag, \walk, \obst, \place, \hmap, \cluster, \immune
    .quad \flags
.endm

.data
.p2align 3
; spawn_rules.rs placement_predicate, allowed_in_peaceful, fire_immune, immune_tag; spawn_selection.rs
; walk_target, obstruction, max_cluster_size, removed_when_far. The placement column is NOT in
; Horizon's sources (it is exported from the game): water and lava where the rule asks for them, else
; Horizon's default. The pack's text "horizon/spawn_placements" replaces it when present.
Lspecs:
SPEC allay, R_TRUE, 0, W_ZERO, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_STAYS|SPF_KEEP
SPEC armadillo, R_TAGBRIGHT, SB_T_ARMADILLO, W_ANIMAL, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_STAYS
SPEC axolotl, R_AXOLOTL, SB_T_AXOLOTL, W_ZERO, O_ENTITY, P_WATER, H_MBNL, 4, 0, SPF_NAMED
SPEC bat, R_BAT, SB_T_BAT, W_ZERO, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, 0
SPEC bee, R_TRUE, 0, W_ZERO, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_STAYS
SPEC blaze, R_MOB, 0, W_MONSTER, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE|SPF_FIRE
SPEC bogged, R_MONSTER, 0, W_MONSTER, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE
SPEC breeze, R_MOB, 0, W_MONSTER, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE
SPEC camel, R_TAGBRIGHT, SB_T_CAMEL, W_ANIMAL, O_DEFAULT, P_GROUND, H_MBNL, 6, 0, SPF_STAYS
SPEC camel_husk, R_SKYMONSTER, 0, W_ANIMAL, O_DEFAULT, P_GROUND, H_MBNL, 6, 0, 0
SPEC cat, R_ANIMAL, SB_T_ANIMALS, W_ANIMAL, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_STAYS|SPF_CAT
SPEC cave_spider, R_MONSTER, 0, W_MONSTER, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE
SPEC chicken, R_ANIMAL, SB_T_ANIMALS, W_ANIMAL, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_STAYS
SPEC cod, R_SURFWATER, 0, W_ZERO, O_ENTITY, P_WATER, H_MBNL, 8, 0, SPF_NAMED
SPEC copper_golem, R_TRUE, 0, W_ZERO, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_STAYS|SPF_KEEP|SPF_LIVING
SPEC cow, R_ANIMAL, SB_T_ANIMALS, W_ANIMAL, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_STAYS
SPEC creaking, R_MONSTER, 0, W_ZERO, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE
SPEC creeper, R_MONSTER, 0, W_MONSTER, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE
SPEC dolphin, R_SURFWATER, 0, W_ZERO, O_ENTITY, P_WATER, H_MBNL, 4, 0, 0
SPEC donkey, R_ANIMAL, SB_T_ANIMALS, W_ANIMAL, O_DEFAULT, P_GROUND, H_MBNL, 6, 0, SPF_STAYS
SPEC drowned, R_DROWNED, 0, W_MONSTER, O_ENTITY, P_WATER, H_MBNL, 4, 0, SPF_HOSTILE
SPEC elder_guardian, R_GUARDIAN, 0, W_GUARDIAN, O_ENTITY, P_WATER, H_MBNL, 4, 0, SPF_HOSTILE
SPEC ender_dragon, R_MOB, 0, W_ZERO, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_STAYS|SPF_KEEP
SPEC enderman, R_MONSTER, 0, W_ZERO, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE
SPEC endermite, R_NOPLAYER, 0, W_MONSTER, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE
SPEC evoker, R_MONSTER, 0, W_MONSTER, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE
SPEC fox, R_TAGBRIGHT, SB_T_FOX, W_ANIMAL, O_DEFAULT, P_GROUND, H_MBNL, 4, SB_I_FOX, SPF_STAYS
SPEC frog, R_TAGBRIGHT, SB_T_FROG, W_ANIMAL, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_STAYS
SPEC frostbite, R_COLD, 0, W_MONSTER, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE
SPEC ghast, R_GHAST, 0, W_ZERO, O_DEFAULT, P_GROUND, H_MBNL, 1, 0, SPF_HOSTILE|SPF_FIRE
SPEC giant, R_MONSTER, 0, W_GIANT, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE
SPEC glow_squid, R_GLOWSQUID, 0, W_ZERO, O_ENTITY, P_WATER, H_MBNL, 4, 0, 0
SPEC goat, R_TAGBRIGHT, SB_T_GOAT, W_ANIMAL, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_STAYS
SPEC guardian, R_GUARDIAN, 0, W_GUARDIAN, O_ENTITY, P_WATER, H_MBNL, 4, 0, SPF_HOSTILE
SPEC happy_ghast, R_ANIMAL, SB_T_ANIMALS, W_ZERO, O_DEFAULT, P_GROUND, H_MBNL, 1, 0, SPF_STAYS
SPEC hoglin, R_NOTWART, 0, W_ZERO, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE
SPEC horse, R_ANIMAL, SB_T_ANIMALS, W_ANIMAL, O_DEFAULT, P_GROUND, H_MBNL, 6, 0, SPF_STAYS
SPEC husk, R_SKYMONSTER, 0, W_MONSTER, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE
SPEC illusioner, R_MONSTER, 0, W_MONSTER, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE
SPEC iron_golem, R_MOB, 0, W_ZERO, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_STAYS|SPF_KEEP|SPF_LIVING
SPEC llama, R_ANIMAL, SB_T_ANIMALS, W_ANIMAL, O_DEFAULT, P_GROUND, H_MBNL, 6, 0, SPF_STAYS
SPEC magma_cube, R_TRUE, 0, W_ZERO, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE|SPF_FIRE|SPF_X4
SPEC mooshroom, R_TAGBRIGHT, SB_T_MOOSHROOM, W_MOOSHROOM, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_STAYS
SPEC mule, R_ANIMAL, SB_T_ANIMALS, W_ANIMAL, O_DEFAULT, P_GROUND, H_MBNL, 6, 0, SPF_STAYS
SPEC nautilus, R_NAUTILUS, 0, W_ZERO, O_ENTITY, P_WATER, H_MBNL, 4, 0, 0
SPEC ocelot, R_OCELOT, 0, W_ANIMAL, O_OCELOT, P_GROUND, H_MBNL, 4, 0, SPF_STAYS|SPF_LEAF|SPF_CAT
SPEC panda, R_ANIMAL, SB_T_ANIMALS, W_ANIMAL, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_STAYS
SPEC parched, R_SKYMONSTER, 0, W_MONSTER, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE
SPEC parrot, R_TAGBRIGHT, SB_T_PARROT, W_ANIMAL, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_STAYS|SPF_LEAF
SPEC phantom, R_MOB, 0, W_ZERO, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE
SPEC pig, R_ANIMAL, SB_T_ANIMALS, W_ANIMAL, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_STAYS
SPEC piglin, R_NOTWART, 0, W_MONSTER, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, 0
SPEC piglin_brute, R_TRUE, 0, W_MONSTER, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE
SPEC pillager, R_PILLAGER, 0, W_ZERO, O_DEFAULT, P_GROUND, H_MBNL, 1, 0, SPF_HOSTILE|SPF_FAR
SPEC polar_bear, R_POLAR, SB_T_ANIMALS, W_ANIMAL, O_DEFAULT, P_GROUND, H_MBNL, 4, SB_I_POLAR, SPF_STAYS|SPF_ICE
SPEC pufferfish, R_SURFWATER, 0, W_ZERO, O_ENTITY, P_WATER, H_MBNL, 8, 0, SPF_NAMED
SPEC rabbit, R_TAGBRIGHT, SB_T_RABBIT, W_ANIMAL, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_STAYS
SPEC ravager, R_MONSTER, 0, W_MONSTER, O_LIQUID, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE
SPEC salmon, R_SURFWATER, 0, W_ZERO, O_ENTITY, P_WATER, H_MBNL, 5, 0, SPF_NAMED
SPEC sheep, R_ANIMAL, SB_T_ANIMALS, W_ANIMAL, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_STAYS
SPEC shulker, R_MOB, 0, W_ZERO, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_SHULKER|SPF_FIRE|SPF_STAYS|SPF_KEEP|SPF_FAR
SPEC silverfish, R_NOPLAYER, 0, W_SILVER, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE
SPEC skeleton, R_MONSTER, 0, W_MONSTER, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE
SPEC skeleton_horse, R_SKELHORSE, SB_T_ANIMALS, W_ANIMAL, O_DEFAULT, P_GROUND, H_MBNL, 6, 0, SPF_STAYS
SPEC slime, R_SLIME, 0, W_ZERO, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE|SPF_X4
SPEC sniffer, R_TRUE, 0, W_ANIMAL, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_STAYS
SPEC snow_golem, R_MOB, 0, W_ZERO, O_DEFAULT, P_GROUND, H_MBNL, 4, SB_I_SNOWGOLEM, SPF_STAYS|SPF_KEEP|SPF_LIVING
SPEC spider, R_MONSTER, 0, W_MONSTER, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE
SPEC squid, R_SURFWATER, 0, W_ZERO, O_ENTITY, P_WATER, H_MBNL, 4, 0, 0
SPEC stray, R_COLD, 0, W_MONSTER, O_DEFAULT, P_GROUND, H_MBNL, 4, SB_I_STRAY, SPF_HOSTILE
SPEC strider, R_STRIDER, 0, W_ZERO, O_ENTITY, P_LAVA, H_MBNL, 4, 0, SPF_FIRE|SPF_STAYS
SPEC sulfur_cube, R_TRUE, 0, W_ZERO, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_X2
SPEC tadpole, R_TRUE, 0, W_ZERO, O_ENTITY, P_WATER, H_MBNL, 8, 0, SPF_NAMED
SPEC trader_llama, R_ANIMAL, SB_T_ANIMALS, W_ANIMAL, O_DEFAULT, P_GROUND, H_MBNL, 6, 0, SPF_STAYS
SPEC tropical_fish, R_TROPICAL, 0, W_ZERO, O_ENTITY, P_WATER, H_MBNL, 8, 0, SPF_NAMED
SPEC turtle, R_TURTLE, 0, W_TURTLE, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_STAYS
SPEC vex, R_MONSTER, 0, W_MONSTER, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE|SPF_FIRE
SPEC villager, R_MOB, 0, W_ZERO, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_STAYS|SPF_KEEP|SPF_LIVING
SPEC vindicator, R_MONSTER, 0, W_MONSTER, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE
SPEC wandering_trader, R_MOB, 0, W_ZERO, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_STAYS|SPF_KEEP
SPEC warden, R_MONSTER, 0, W_ZERO, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE|SPF_FIRE|SPF_STAYS|SPF_KEEP
SPEC witch, R_MONSTER, 0, W_MONSTER, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE
SPEC wither, R_MONSTER, 0, W_MONSTER, O_DEFAULT, P_GROUND, H_MBNL, 4, SB_I_WITHER, SPF_HOSTILE|SPF_FIRE|SPF_KEEP
SPEC wither_skeleton, R_MONSTER, 0, W_MONSTER, O_DEFAULT, P_GROUND, H_MBNL, 4, SB_I_WITHERSKEL, SPF_HOSTILE|SPF_FIRE
SPEC wolf, R_TAGBRIGHT, SB_T_WOLF, W_ANIMAL, O_DEFAULT, P_GROUND, H_MBNL, 8, 0, SPF_STAYS
SPEC zoglin, R_MOB, 0, W_MONSTER, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE|SPF_FIRE
SPEC zombie, R_MONSTER, 0, W_MONSTER, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE
SPEC zombie_horse, R_MONSTER, 0, W_ANIMAL, O_DEFAULT, P_GROUND, H_MBNL, 6, 0, 0
SPEC zombie_nautilus, R_TRUE, 0, W_ZERO, O_ENTITY, P_WATER, H_MBNL, 4, 0, 0
SPEC zombie_villager, R_MONSTER, 0, W_MONSTER, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE
SPEC zombified_piglin, R_NOTWART, 0, W_MONSTER, O_DEFAULT, P_GROUND, H_MBNL, 4, 0, SPF_HOSTILE|SPF_FIRE
    .quad 0

; block name -> bit
Lblockbits:
NAMED "minecraft:magma_block", SB_MAGMA
NAMED "minecraft:grass_block", SB_GRASS
NAMED "minecraft:water", SB_WBLOCK
NAMED "minecraft:water", SB_LIQ
NAMED "minecraft:lava", SB_LIQ
NAMED "minecraft:bubble_column", SB_LIQ
NAMED "minecraft:mycelium", SB_MYCELIUM
NAMED "minecraft:nether_wart_block", SB_WART
NAMED "minecraft:powder_snow", SB_PSNOW
NAMED "minecraft:powder_snow", SB_OTHER
NAMED "minecraft:wither_rose", SB_OTHER
NAMED "minecraft:sweet_berry_bush", SB_OTHER
NAMED "minecraft:cactus", SB_OTHER
NAMED "minecraft:nether_bricks", SB_NBRICK
NAMED "minecraft:lava_cauldron", SB_LAVACAULDRON
NAMED "minecraft:campfire", SB_CAMPFIRE
NAMED "minecraft:soul_campfire", SB_CAMPFIRE
NAMED "minecraft:ice", SB_ICE
NAMED "minecraft:stone", SB_INFEST
NAMED "minecraft:cobblestone", SB_INFEST
NAMED "minecraft:stone_bricks", SB_INFEST
NAMED "minecraft:mossy_stone_bricks", SB_INFEST
NAMED "minecraft:cracked_stone_bricks", SB_INFEST
NAMED "minecraft:chiseled_stone_bricks", SB_INFEST
NAMED "minecraft:deepslate", SB_INFEST
    .quad 0
; block tag -> bit
Ltagbits:
NAMED "minecraft:fire", SB_FIRE
NAMED "minecraft:prevent_mob_spawning_inside", SB_PREVENT
NAMED "minecraft:leaves", SB_LEAVES
NAMED "minecraft:sand", SB_SAND
NAMED "minecraft:blocks_motion_in_heightmap", SB_OCEAN
NAMED "minecraft:blocks_motion_in_heightmap_no_leaves", SB_MBNL
NAMED "minecraft:animals_spawnable_on", SB_T_ANIMALS
NAMED "minecraft:armadillo_spawnable_on", SB_T_ARMADILLO
NAMED "minecraft:axolotls_spawnable_on", SB_T_AXOLOTL
NAMED "minecraft:bats_spawnable_on", SB_T_BAT
NAMED "minecraft:camels_spawnable_on", SB_T_CAMEL
NAMED "minecraft:foxes_spawnable_on", SB_T_FOX
NAMED "minecraft:frogs_spawnable_on", SB_T_FROG
NAMED "minecraft:goats_spawnable_on", SB_T_GOAT
NAMED "minecraft:mooshrooms_spawnable_on", SB_T_MOOSHROOM
NAMED "minecraft:parrots_spawnable_on", SB_T_PARROT
NAMED "minecraft:polar_bears_spawnable_on_alternate", SB_T_POLARALT
NAMED "minecraft:rabbits_spawnable_on", SB_T_RABBIT
NAMED "minecraft:wolves_spawnable_on", SB_T_WOLF
NAMED "minecraft:fox_immune_to", SB_I_FOX
NAMED "minecraft:polar_bear_immune_to", SB_I_POLAR
NAMED "minecraft:snow_golem_immune_to", SB_I_SNOWGOLEM
NAMED "minecraft:stray_immune_to", SB_I_STRAY
NAMED "minecraft:wither_immune_to", SB_I_WITHER
NAMED "minecraft:wither_skeleton_immune_to", SB_I_WITHERSKEL
    .quad 0
; block class -> bit. Signal sources: Horizon's fallback list (mobs/data.rs).
Lclassbits:
NAMED "PressurePlateBlock", SB_SIGNAL
NAMED "WeightedPressurePlateBlock", SB_SIGNAL
NAMED "ButtonBlock", SB_SIGNAL
NAMED "DaylightDetectorBlock", SB_SIGNAL
NAMED "DetectorRailBlock", SB_SIGNAL
NAMED "RepeaterBlock", SB_SIGNAL
NAMED "ComparatorBlock", SB_SIGNAL
NAMED "JukeboxBlock", SB_SIGNAL
NAMED "LecternBlock", SB_SIGNAL
NAMED "LeverBlock", SB_SIGNAL
NAMED "LightningRodBlock", SB_SIGNAL
NAMED "WeatheringLightningRodBlock", SB_SIGNAL
NAMED "ObserverBlock", SB_SIGNAL
NAMED "PoweredBlock", SB_SIGNAL
NAMED "RedstoneTorchBlock", SB_SIGNAL
NAMED "RedstoneWallTorchBlock", SB_SIGNAL
NAMED "RedstoneWireBlock", SB_SIGNAL
NAMED "SculkSensorBlock", SB_SIGNAL
NAMED "CalibratedSculkSensorBlock", SB_SIGNAL
NAMED "TargetBlock", SB_SIGNAL
NAMED "TrappedChestBlock", SB_SIGNAL
NAMED "TripWireHookBlock", SB_SIGNAL
NAMED "TransparentBlock", SB_NOSPAWN
NAMED "StainedGlassBlock", SB_NOSPAWN
NAMED "TintedGlassBlock", SB_NOSPAWN
NAMED "TrapDoorBlock", SB_NOSPAWN
NAMED "WeatheringCopperTrapDoorBlock", SB_NOSPAWN
    .quad 0
Lbiometags:
NAMED "minecraft:more_frequent_drowned_spawns", BB_DROWNED
NAMED "minecraft:allows_tropical_fish_spawns_at_any_height", BB_TROPICAL
NAMED "minecraft:polar_bears_spawn_on_alternate_blocks", BB_POLAR
NAMED "minecraft:allows_surface_slime_spawns", BB_SLIME
NAMED "minecraft:spawns_cold_variants_underground", BB_COLD
NAMED "minecraft:reduce_water_ambient_spawns", BB_FEWFISH
    .quad 0
; BIOME_* of contract.inc -> vanilla biome
Loldbiomes:
NAMED "minecraft:ocean", 0
NAMED "minecraft:beach", 0
NAMED "minecraft:plains", 0
NAMED "minecraft:forest", 0
NAMED "minecraft:birch_forest", 0
NAMED "minecraft:taiga", 0
NAMED "minecraft:desert", 0
NAMED "minecraft:snowy_plains", 0
NAMED "minecraft:windswept_hills", 0
NAMED "minecraft:swamp", 0
Lplacenames:
NAMED "on_ground", P_GROUND
NAMED "in_water", P_WATER
NAMED "in_lava", P_LAVA
NAMED "no_restrictions", P_ANY
    .quad 0
Lhmapnames:
NAMED "motion_blocking_no_leaves", H_MBNL
NAMED "motion_blocking", H_MB
NAMED "world_surface", H_SURFACE
NAMED "ocean_floor", H_OCEAN
NAMED "MOTION_BLOCKING_NO_LEAVES", H_MBNL
NAMED "MOTION_BLOCKING", H_MB
NAMED "WORLD_SURFACE", H_SURFACE
NAMED "OCEAN_FLOOR", H_OCEAN
    .quad 0
; spawn_selection.rs fortress_enemies
Lfortnames:
NAMED "minecraft:blaze", 0
NAMED "minecraft:zombified_piglin", 0
NAMED "minecraft:wither_skeleton", 0
NAMED "minecraft:skeleton", 0
NAMED "minecraft:magma_cube", 0
.p2align 2
Lfortress:                          ; type (filled at init), constant, weight, min, max
    .long 0, 0, 10, 2, 3
    .long 0, 1, 5, 4, 4
    .long 0, 1, 8, 5, 5
    .long 0, 1, 2, 5, 5
    .long 0, 1, 3, 4, 4
.p2align 3
Lcatnames:
NAMED "monster", 0
NAMED "creature", 0
NAMED "ambient", 0
NAMED "axolotls", 0
NAMED "underground_water_creature", 0
NAMED "water_creature", 0
NAMED "water_ambient", 0
NAMED "misc", 0

.p2align 3
; SpawnLimits::VANILLA (horizon-mod-vocab/src/world/types.rs), misc -1. Writable: a server's own caps.
.globl _spawn_limits
_spawn_limits: .long 70, 10, 15, 5, 5, 5, 20, -1
.globl _spawn_env
_spawn_env:
    .long -1, 63, 32, 0, 7, 0, 0, 0, 0, 0
    .quad 0, 0
    .space 8
; Functions other modules may replace (all on the main thread)
.p2align 3
.globl _spawn_biome_fn, _spawn_surface_fn, _spawn_finalize_fn, _spawn_structure_fn, _spawn_strike_fn
_spawn_biome_fn:     .quad Lbiome_old      ; (LVL*, x, y, z) -> vanilla biome id
_spawn_surface_fn:   .quad Lsurface   ; (LVL*, x, z) -> y above the highest block that is not air
_spawn_finalize_fn:  .quad Lfinalize_own ; (EN*, LVL*, w2 reason, x3 the pack's 32 bytes or NULL)
_spawn_structure_fn: .quad 0  ; (LVL*, w1 category, x, y, z, w5 1 = nether bricks below) -> x0 SW list, w1 count; 0 = biome list
_spawn_strike_fn:    .quad 0  ; (LVL*, w1 cx, w2 cz): lightning strikes in the chunk
.globl _spawn_trace_fn
_spawn_trace_fn:     .quad 0  ; (w0 TR_*, ...), for tests

.zerofill __DATA,__bss,Lctx,C_SIZE,4
.zerofill __DATA,__bss,Lsp,MAXTYPES*SP_SIZE,4
.zerofill __DATA,__bss,Lbiomes,MAXBIOMES*BT_SIZE,4
.zerofill __DATA,__bss,Lsv,4*SV_SIZE,4
.zerofill __DATA,__bss,Lcharges,MAXCHARGES*32,4
.zerofill __DATA,__bss,Loldids,16*4,3
.zerofill __DATA,__bss,Lstflags,8,3        ; u64[] by state
.zerofill __DATA,__bss,Lnstates,8,3
.zerofill __DATA,__bss,Lstates,8,3
.zerofill __DATA,__bss,Lshapes,8,3
.zerofill __DATA,__bss,Lboxes,8,3
.zerofill __DATA,__bss,Lents,8,3
.zerofill __DATA,__bss,Lnents,8,3
.zerofill __DATA,__bss,Lcand,8,3           ; {i32 x, z}[] candidates of the pass
.zerofill __DATA,__bss,Lcandcap,8,3
.globl _spawn_ctx
.set _spawn_ctx, Lctx

; ================================================================ init
; _spawn_init(void). After _pack_open. Builds the species, block state and biome name tables.
FN _spawn_init
    ENTER 32
    ADR x28, Lctx
    mov w0, #SEC_STATES
    mov x1, sp
    bl _pack_sec
    ADR x9, Lstates
    str x0, [x9]
    ldr x20, [sp]
    mov x10, #ST_SIZE
    udiv x20, x20, x10
    ADR x9, Lnstates
    str x20, [x9]
    mov w0, #SEC_SHAPES
    mov x1, sp
    bl _pack_sec
    ADR x9, Lshapes
    str x0, [x9]
    mov w0, #SEC_BOXES
    mov x1, sp
    bl _pack_sec
    ADR x9, Lboxes
    str x0, [x9]
    mov w0, #SEC_ENTTYPES
    mov x1, sp
    bl _pack_sec
    ADR x9, Lents
    str x0, [x9]
    ldr x1, [sp]
    lsr x1, x1, #6
    mov x10, #MAXTYPES
    cmp x1, x10
    csel x1, x1, x10, lo
    ADR x9, Lnents
    str x1, [x9]
    bl Lstate_flags
    bl Lspecies
    ; the fortress list and the map of the old biomes
    ADR x19, Lfortnames
    ADR x20, Lfortress
    mov w21, #5
1:  ldr x0, [x19], #16
    bl _ent_find
    str w0, [x20], #SW_SIZE
    subs w21, w21, #1
    b.ne 1b
    ADR x19, Loldbiomes
    ADR x20, Loldids
    mov w21, #10
2:  ldr x0, [x19], #16
    bl _biome_find
    str w0, [x20], #4
    subs w21, w21, #1
    b.ne 2b
    CSTR x0, "minecraft:nether_wastes"
    bl _biome_find
    str w0, [x20], #4
    CSTR x0, "minecraft:the_end"
    bl _biome_find
    str w0, [x20]
    ADR x0, Lbiomes                 ; forget lists of an earlier init
    mov w1, #0
    MOV32 w2, MAXBIOMES*BT_SIZE
    bl _memset
    LEAVE

; block bits: ORs bit x[1] into the u64 of every block of table x0 -> uses x19 (bits by block)
; The per-state table. The pack has no flags for isValidSpawn, redstone conductors, signal sources and
; land pathfinding, so they are derived here (docs/PARITY-spawn.md says how). Only this function knows.
Lstate_flags:
    ENTER 32
    mov w0, #SEC_BLOCKS
    mov x1, sp
    bl _pack_sec
    mov x19, x0                     ; BK*
    ldr x20, [sp]
    lsr x20, x20, #6                ; blocks
    lsl x0, x20, #3
    bl _rt_alloc
    mov x21, x0                     ; u64 bits by block
    mov w1, #0
    lsl x2, x20, #3
    bl _memset
    ADR x22, Lblockbits
1:  ldr x0, [x22]
    cbz x0, 2f
    bl _blk_find
    tbnz w0, #31, 11f
    ldr x9, [x22, #8]
    mov x10, #1
    lsl x9, x10, x9
    ldr x10, [x21, w0, uxtw #3]
    orr x10, x10, x9
    str x10, [x21, w0, uxtw #3]
11: add x22, x22, #16
    b 1b
2:  ADR x22, Ltagbits
3:  ldr x1, [x22]
    cbz x1, 6f
    mov w0, #0
    bl _tag_find
    mov w23, w0
    tbnz w0, #31, 5f
    mov w24, #0
4:  mov w0, w23
    mov w1, w24
    bl _tag_has
    cbz w0, 41f
    ldr x9, [x22, #8]
    mov x10, #1
    lsl x9, x10, x9
    ldr x10, [x21, w24, uxtw #3]
    orr x10, x10, x9
    str x10, [x21, w24, uxtw #3]
41: add w24, w24, #1
    cmp w24, w20
    b.lo 4b
5:  add x22, x22, #16
    b 3b
6:  mov w24, #0                     ; classes
7:  add x9, x19, x24, lsl #6
    ldr w0, [x9, #BK_CLASS]
    bl _pack_str
    mov x25, x0
    ADR x22, Lclassbits
8:  ldr x1, [x22]
    cbz x1, 9f
    mov x0, x25
    bl _strcmp
    cbnz w0, 81f
    ldr x9, [x22, #8]
    mov x10, #1
    lsl x9, x10, x9
    ldr x10, [x21, w24, uxtw #3]
    orr x10, x10, x9
    str x10, [x21, w24, uxtw #3]
81: add x22, x22, #16
    b 8b
9:  add w24, w24, #1
    cmp w24, w20
    b.lo 7b
    ; states
    ADR x9, Lnstates
    ldr x22, [x9]
    ADR x9, Lstates
    ldr x23, [x9]
    ADR x24, Lstflags
    ldr x0, [x24]
    bl _free
    lsl x0, x22, #3
    bl _rt_alloc
    str x0, [x24]
    mov x24, x0
    mov x25, #0
Lsf_state:
    cmp x25, x22
    b.hs Lsf_done
    ldrh w9, [x23, #ST_BLOCK]
    ldr x10, [x21, x9, lsl #3]      ; x10 = bits
    ldr w11, [x23, #ST_FLAGS]
    ldrb w12, [x23, #ST_LIGHT]
    ldrb w13, [x23, #ST_FLUID]
    ldrb w14, [x23, #ST_STURDY]
    tst w11, #SF_AIR
    b.eq 1f
    orr x10, x10, #1<<SB_AIR
1:  cmp w13, #1
    b.ne 2f
    orr x10, x10, #1<<SB_WATER
2:  cmp w13, #2
    b.ne 3f
    orr x10, x10, #1<<SB_LAVA
3:  tst w11, #SF_COLLIDES
    b.eq 4f
    orr x10, x10, #1<<SB_COLL
4:  ; conductor: a full cube that occludes
    mov w15, #SF_FULLCOLL|SF_OCCLUDES
    and w16, w11, w15
    cmp w16, w15
    b.ne 5f
    orr x10, x10, #1<<SB_COND
5:  tst w11, #SF_FULLCOLL           ; land pathfinding: not a full cube
    b.ne 6f
    orr x10, x10, #1<<SB_PATH
6:  ; isValidSpawn's default: a sturdy top and light below 14
    tbz w14, #1, 7f
    cmp w12, #14
    b.hs 7f
    tst x10, #1<<SB_MAGMA
    b.ne 7f
    tbnz x10, #SB_NOSPAWN, 7f
    tbnz x10, #SB_LEAVES, 7f
    tbnz x10, #SB_ICE, 7f
    orr x10, x10, #1<<SB_VALID
    orr x10, x10, #1<<SB_VLEAF
    orr x10, x10, #1<<SB_VICE
7:  tbz x10, #SB_LEAVES, 8f
    orr x10, x10, #1<<SB_VLEAF
8:  tbz x10, #SB_ICE, 9f
    orr x10, x10, #1<<SB_VICE
9:  ; vanilla_burning_block: fire, lava, magma, lava cauldron, a lit campfire
    ubfx x15, x10, #SB_FIRE, #1
    ubfx x16, x10, #SB_MAGMA, #1
    orr x15, x15, x16
    ubfx x16, x10, #SB_LAVACAULDRON, #1
    orr x15, x15, x16
    ubfx x16, x10, #SB_LIQ, #1      ; the lava block
    ubfx x17, x10, #SB_LAVA, #1
    and x16, x16, x17
    orr x15, x15, x16
    cmp w12, #0
    cset x16, ne
    ubfx x17, x10, #SB_CAMPFIRE, #1
    and x16, x16, x17
    orr x15, x15, x16
    orr x10, x10, x15, lsl #SB_BURN
    ; nothing solid, no signal, no fluid, not kept free of mobs
    tst w11, #SF_FULLCOLL
    b.ne 10f
    cbnz w13, 10f
    tbnz x10, #SB_SIGNAL, 10f
    tbnz x10, #SB_PREVENT, 10f
    orr x10, x10, #1<<SB_BASE
    cbnz x15, 10f
    tbnz x10, #SB_OTHER, 10f
    orr x10, x10, #1<<SB_EMPTY
10: ldrb w12, [x23, #ST_DAMP]
    cbz w12, 11f
    tbz x10, #SB_LIQ, 12f
11: orr x10, x10, #1<<SB_CLEAR
12: ; height maps: the tags, or a fluid
    tbz x10, #SB_OCEAN, 13f
    orr x10, x10, #1<<SB_MB
13: cbz w13, 14f
    orr x10, x10, #1<<SB_MB
    orr x10, x10, #1<<SB_MBNL
14: str x10, [x24, x25, lsl #3]
    add x25, x25, #1
    add x23, x23, #ST_SIZE
    b Lsf_state
Lsf_done:
    mov x0, x21
    bl _free
    CSTR x0, "horizon/spawn_states" ; the game's own answers, when the pack has them
    mov x1, sp
    bl _json_file
    cbz x0, 1f
    ldr x1, [sp]
    lsr x1, x1, #1
    bl _spawn_use_states
1:  LEAVE

; _spawn_use_states(const u16 *flags, w1 states) -> w0 1 = taken: the exported answers of every state
; instead of the derived ones. Bits as in mobs/data.rs: 1 land path, 8 valid spawn, 16 for leaf
; standers, 32 for ice standers, 64 redstone conductor, 128 valid empty spawn, 2048 signal source.
FN _spawn_use_states
    ADR x9, Lnstates
    ldr x9, [x9]
    cmp x9, w1, uxtw
    mov x10, x0
    mov w0, #0
    b.ne 3f
    ADR x11, Lstflags
    ldr x11, [x11]
    adr x13, 9f
1:  cbz w1, 2f
    sub w1, w1, #1
    ldrh w12, [x10], #2
    ldr x14, [x11]
    mov w15, #0
4:  ldrb w16, [x13, w15, uxtw]      ; exported bit
    add w17, w15, #7
    ldrb w17, [x13, w17, uxtw]      ; ours
    lsr w16, w12, w16
    and x16, x16, #1
    lsl x16, x16, x17
    mov x9, #1
    lsl x9, x9, x17
    bic x14, x14, x9
    orr x14, x14, x16
    add w15, w15, #1
    cmp w15, #7
    b.lo 4b
    tbz x14, #SB_SIGNAL, 5f
    and x14, x14, #~(1<<SB_BASE)
5:  str x14, [x11], #8
    b 1b
2:  mov w0, #1
3:  ret
9:  .byte 0, 3, 4, 5, 6, 7, 11
    .byte SB_PATH, SB_VALID, SB_VLEAF, SB_VICE, SB_COND, SB_EMPTY, SB_SIGNAL
.p2align 2

; _spawn_state_table(void) -> x0 u64[] of SB_ bits by state id, x1 states
FN _spawn_state_table
    ADR x9, Lnstates
    ldr x1, [x9]
    ADR x9, Lstflags
    ldr x0, [x9]
    ret

; lookup(x0 text, x1 NAMED table) -> x0 value or -1
Llookup:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x1
1:  ldr x1, [x20]
    cbz x1, 2f
    mov x0, x19
    bl _strcmp
    cbz w0, 3f
    add x20, x20, #16
    b 1b
2:  mov x0, #-1
    b 4f
3:  ldr x0, [x20, #8]
4:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; SP records by entity type id
Lspecies:
    ENTER 256
    ADR x19, Lsp
    mov x0, x19
    mov w1, #0
    mov w2, #MAXTYPES*SP_SIZE
    bl _memset
    ADR x9, Lents
    ldr x20, [x9]
    ADR x9, Lnents
    ldr x21, [x9]
    mov x22, #0
1:  cmp x22, x21
    b.hs 2f
    add x9, x19, x22, lsl #5
    ldp s0, s1, [x20, #ET_WIDTH]
    stp s0, s1, [x9, #SP_WIDTH]
    fmov s2, #1.0
    str s2, [x9, #SP_SCALE]
    ldrb w10, [x20, #ET_CATEGORY]
    strb w10, [x9, #SP_CAT]
    mov w10, #4
    strb w10, [x9, #SP_CLUSTER]
    ldr w0, [x20, #ET_NAME]         ; boats and rafts
    bl _pack_str
    mov x23, x0
    bl _strlen
    cmp x0, #5
    b.lo 12f
    add x23, x23, x0
    sub x23, x23, #5
    mov x0, x23
    CSTR x1, "_boat"
    bl _strcmp
    cbz w0, 11f
    mov x0, x23
    CSTR x1, "_raft"
    bl _strcmp
    cbnz w0, 12f
11: add x9, x19, x22, lsl #5
    MOV32 w10, SPF_BOAT
    str w10, [x9, #SP_FLAGS]
12: add x20, x20, #ET_SIZE
    add x22, x22, #1
    b 1b
2:  ADR x20, Lspecs
3:  ldr x0, [x20]
    cbz x0, 9f
    bl _ent_find
    cmp w0, #MAXTYPES
    b.hs 8f
    add x21, x19, x0, lsl #5
    ldr x9, [x20, #8]
    str x9, [x21, #SP_RULE]
    ldr w9, [x20, #16]
    orr w9, w9, #SPF_KNOWN
    str w9, [x21, #SP_FLAGS]
    fmov s0, #4.0
    tst w9, #SPF_X4
    b.ne 4f
    fmov s0, #2.0
    tst w9, #SPF_X2
    b.eq 8f
4:  str s0, [x21, #SP_SCALE]
8:  add x20, x20, #24
    b 3b
9:  CSTR x0, "horizon/spawn_placements"
    mov x1, sp
    bl _json_file
    cbz x0, 10f
    ldr x1, [sp]
    bl _spawn_use_placements
10: LEAVE

; _spawn_use_placements(text, len) -> w0 types found: the game's own SpawnPlacements as JSON,
; {"minecraft:cod":{"placement":"in_water","heightmap":"motion_blocking_no_leaves"},...}
FN _spawn_use_placements
    ENTER
    mov x23, x0
    mov x24, x1
    mov w26, #0
    ADR x20, Lspecs
1:  ldr x0, [x20]
    cbz x0, 4f
    bl _ent_find
    cmp w0, #MAXTYPES
    b.hs 3f
    ADR x21, Lsp
    add x21, x21, x0, lsl #5
    ADR x25, Lplacenames
    CSTR x2, "%s|placement"
    bl Lplace_text
    tbnz x0, #63, 2f
    strb w0, [x21, #SP_PLACE]
    add w26, w26, #1
2:  ADR x25, Lhmapnames
    CSTR x2, "%s|heightmap"
    bl Lplace_text
    tbnz x0, #63, 3f
    strb w0, [x21, #SP_HMAP]
3:  add x20, x20, #24
    b 1b
4:  mov w0, w26
    LEAVE
; the value named by the text at path x2 of the placements (x23, x24), by table x25; x20 = the SPEC row
Lplace_text:
    stp x29, x30, [sp, #-224]!
    mov x29, sp
    sub sp, sp, #16
    ldr x9, [x20]
    str x9, [sp]
    add x0, x29, #48
    mov x1, #96
    bl _snprintf
    add sp, sp, #16
    mov x0, x23
    mov x1, x24
    add x2, x29, #48
    add x3, x29, #16
    bl _json_find
    cmp w0, #1
    b.ne 1f
    add x0, x29, #16
    add x1, x29, #144
    mov x2, #64
    bl _json_str
    tbnz x0, #63, 1f
    add x0, x29, #144
    mov x1, x25
    bl Llookup
    b 2f
1:  mov x0, #-1
2:  mov sp, x29
    ldp x29, x30, [sp], #224
    ret

; ================================================================ biomes
; _spawn_map_biome(w0 a value of CH_BIOME) -> the vanilla biome id: from 10 on it is one of the pack + 10, below that a
; biome of our old terrain
FN _spawn_map_biome
    subs w10, w0, #10
    b.hs 1f
    ADR x9, Loldids
    ldr w0, [x9, w0, uxtw #2]
    ret
1:  mov w0, w10
    ret

; biome_old(LVL*, x, y, z): the default _spawn_biome_fn. The chunk's own biome map in the overworld.
Lbiome_old:
    ldr w9, [x0, #LVL_DIM]
    cbnz w9, 2f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w3, [sp, #16]
    asr w0, w1, #4
    asr w1, w3, #4
    bl _world_get_chunk
    ldp w1, w3, [sp, #16]
    ldp x29, x30, [sp], #32
    mov w9, #BIOME_PLAINS
    cbz x0, 1f
    and w1, w1, #15
    and w3, w3, #15
    add w1, w1, w3, lsl #4
    add x0, x0, #CH_BIOME
    ldrb w9, [x0, w1, uxtw]
1:  mov w0, w9
    b _spawn_map_biome
2:  cmp w9, #1                      ; nether wastes, the end
    cset w9, ne
    add w9, w9, #10
    ADR x10, Loldids
    ldr w0, [x10, w9, uxtw #2]
    ret

; biome_at(w1 x, w2 y, w3 z) -> x0 BT*
Lbiome_at:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x0, [x28, #C_LVL]
    ADR x9, _spawn_biome_fn
    ldr x9, [x9]
    blr x9
    ldp x29, x30, [sp], #16
; biome_table(w0 biome id) -> x0 BT*, read on first use
Lbiome_table:
    cmp w0, #MAXBIOMES
    csel w0, w0, wzr, lo
    mov w9, #BT_SIZE
    ADR x10, Lbiomes
    umaddl x9, w0, w9, x10
    ldr w10, [x9, #BT_LOADED]
    cbz w10, Lbiome_load
    mov x0, x9
    ret

; biome_load(w0 id, x9 BT*) -> x0 BT*. Reads the biome's spawn lists from its JSON, once.
.set BL_JV, 0
.set BL_LIST, 32
.set BL_COUNT, 64
.set BL_F, 96
.set BL_LEN, 128
.set BL_TEXT, 144
Lbiome_load:
    ENTER 416
    mov w20, w0
    mov x19, x9
    mov w9, #1
    str w9, [x19, #BT_LOADED]
    MOV32 w9, 0x3dcccccd            ; creature_world_gen_spawn_probability's default, 0.1
    str w9, [x19, #BT_PROB]
    ; tags
    ADR x21, Lbiometags
1:  ldr x1, [x21]
    cbz x1, 3f
    mov w0, #4
    bl _tag_find
    mov w1, w20
    bl _tag_has
    ldr x9, [x21, #8]
    lsl w0, w0, w9
    ldr w10, [x19, #BT_TAGS]
    orr w10, w10, w0
    str w10, [x19, #BT_TAGS]
    add x21, x21, #16
    b 1b
3:  mov w0, #SEC_BIOMES
    add x1, sp, #BL_LEN
    bl _pack_sec
    ldr x9, [sp, #BL_LEN]
    lsr x9, x9, #6
    cmp x9, w20, uxtw
    b.ls Lbl_done
    add x9, x0, x20, lsl #6
    ldr w0, [x9, #BI_NAME]
    bl _pack_str
    mov x21, x0
    mov w1, #':'
    bl _strchr
    cmp x0, #0
    csinc x21, x21, x0, eq
    sub sp, sp, #16
    str x21, [sp]
    add x0, sp, #16+BL_TEXT
    mov x1, #256
    CSTR x2, "worldgen/biome/%s"
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #BL_TEXT
    add x1, sp, #BL_LEN
    bl _json_file
    cbz x0, Lbl_done
    mov x20, x0                     ; text
    mov x0, x20
    ldr x1, [sp, #BL_LEN]
    CSTR x2, "attributes|minecraft:gameplay/creature_world_gen_spawn_probability"
    mov x3, sp
    bl _json_find
    cmp w0, #1
    b.ne 4f
    ldr w9, [sp, #JV_TYPE]
    cmp w9, #'n'
    b.ne 4f
    ldr x0, [sp, #JV_PTR]
    mov x1, #0
    bl _strtof
    str s0, [x19, #BT_PROB]
4:  ; the attribute: with a modifier its value is under "argument"
    mov x0, x20
    ldr x1, [sp, #BL_LEN]
    CSTR x2, "attributes|minecraft:gameplay/natural_mob_spawns|argument"
    mov x3, sp
    bl _json_find
    cmp w0, #1
    b.eq 5f
    mov x0, x20
    ldr x1, [sp, #BL_LEN]
    CSTR x2, "attributes|minecraft:gameplay/natural_mob_spawns"
    mov x3, sp
    bl _json_find
    cmp w0, #1
    b.ne Lbl_done
5:  ldp x20, x21, [sp]              ; the value's text
    mov w22, #0                     ; category
Lbl_cat:
    ADR x9, Lcatnames
    add x9, x9, w22, uxtw #4
    ldr x9, [x9]
    sub sp, sp, #16
    str x9, [sp]
    add x0, sp, #16+BL_TEXT
    mov x1, #256
    CSTR x2, "spawns_by_category|%s"
    bl _snprintf
    add sp, sp, #16
    mov x0, x20
    mov x1, x21
    add x2, sp, #BL_TEXT
    add x3, sp, #BL_LIST
    bl _json_find
    cmp w0, #1
    b.ne Lbl_next
    ldp x0, x1, [sp, #BL_LIST]
    bl Lentries
    add x9, x19, w22, uxtw #4
    str x0, [x9]
    stp w1, w2, [x9, #8]
Lbl_next:
    add w22, w22, #1
    cmp w22, #8
    b.lo Lbl_cat
    ; spawn costs: looked up for every entity type, as the keys are not ours to guess
    mov x0, x20
    mov x1, x21
    CSTR x2, "spawn_costs"
    add x3, sp, #BL_LIST
    bl _json_find
    cmp w0, #1
    b.ne Lbl_done
    ldr x9, [sp, #BL_LIST+JV_LEN]
    cmp x9, #4                      ; {}
    b.lo Lbl_done
    mov w22, #0
    mov x25, #0
    mov w24, #0
Lbl_cost:
    ADR x9, Lnents
    ldr x9, [x9]
    cmp w22, w9
    b.hs Lbl_costs
    ADR x9, Lents
    ldr x9, [x9]
    add x9, x9, x22, lsl #6
    ldr w0, [x9, #ET_NAME]
    bl _pack_str
    mov x2, x0
    ldp x0, x1, [sp, #BL_LIST]
    add x3, sp, #BL_JV
    bl _json_find
    cmp w0, #1
    b.ne 3f
    add w1, w24, #1
    mov w9, #24
    umull x1, w1, w9
    mov x0, x25
    bl _realloc
    mov x25, x0
    mov w9, #24
    umaddl x23, w24, w9, x25
    add w24, w24, #1
    str x22, [x23]
    ldp x0, x1, [sp, #BL_JV]
    CSTR x2, "charge"
    bl Lbl_double
    str d0, [x23, #8]
    ldp x0, x1, [sp, #BL_JV]
    CSTR x2, "energy_budget"
    bl Lbl_double
    str d0, [x23, #16]
3:  add w22, w22, #1
    b Lbl_cost
Lbl_costs:
    str x25, [x19, #BT_COSTS]
    str w24, [x19, #BT_NCOST]
Lbl_done:
    mov x0, x19
    LEAVE
; entries(x0 text, x1 len of a JSON list of spawners) -> x0 SW* (malloc'd, 0 when empty), w1 entries, w2 total
; weight (biome.rs parse_entries)
Lentries:
    ENTER 416
    stp x0, x1, [sp, #BL_LIST]
    mov w23, #0                     ; entries read
    mov w24, #0                     ; entries kept
    mov x25, #0                     ; SW*
    mov w26, #0                     ; total weight
Len_entry:
    sub sp, sp, #16
    str x23, [sp]
    add x0, sp, #16+BL_TEXT
    mov x1, #32
    CSTR x2, "%d"
    bl _snprintf
    add sp, sp, #16
    ldp x0, x1, [sp, #BL_LIST]
    add x2, sp, #BL_TEXT
    add x3, sp, #BL_JV
    bl _json_find
    cmp w0, #1
    b.ne Len_done
    add w23, w23, #1
    ldp x0, x1, [sp, #BL_JV]
    CSTR x2, "type"
    add x3, sp, #BL_F
    bl _json_find
    cmp w0, #1
    b.ne Len_entry
    add x0, sp, #BL_F
    add x1, sp, #BL_TEXT
    mov x2, #128
    bl _json_str
    tbnz x0, #63, Len_entry
    add x0, sp, #BL_TEXT
    bl _ent_find
    tbnz w0, #31, Len_entry
    mov w27, w0
    add w1, w24, #1
    mov w9, #SW_SIZE
    umull x1, w1, w9
    mov x0, x25
    bl _realloc
    mov x25, x0
    mov w9, #SW_SIZE
    umaddl x9, w24, w9, x25
    str x9, [sp, #BL_LEN+8]
    add w24, w24, #1
    str w27, [x9, #SW_TYPE]
    ldp x0, x1, [sp, #BL_JV]
    CSTR x2, "weight"
    mov w3, #1
    bl Lbl_int
    ldr x9, [sp, #BL_LEN+8]
    str w0, [x9, #SW_WEIGHT]
    add w26, w26, w0
    ; the count: a number, a constant provider or a uniform one
    ldp x0, x1, [sp, #BL_JV]
    CSTR x2, "count|min_inclusive"
    mov w3, #-1
    bl Lbl_int
    tbnz w0, #31, 1f
    ldr x9, [sp, #BL_LEN+8]
    str w0, [x9, #SW_MIN]
    str wzr, [x9, #SW_CONST]
    ldp x0, x1, [sp, #BL_JV]
    CSTR x2, "count|max_inclusive"
    mov w3, #1
    bl Lbl_int
    ldr x9, [sp, #BL_LEN+8]
    str w0, [x9, #SW_MAX]
    b Len_entry
1:  ldp x0, x1, [sp, #BL_JV]
    CSTR x2, "count|value"
    mov w3, #-1
    bl Lbl_int
    tbz w0, #31, 2f
    ldp x0, x1, [sp, #BL_JV]
    CSTR x2, "count"
    mov w3, #1
    bl Lbl_int
2:  ldr x9, [sp, #BL_LEN+8]
    stp w0, w0, [x9, #SW_MIN]
    mov w10, #1
    str w10, [x9, #SW_CONST]
    b Len_entry
Len_done:
    mov x0, x25
    mov w1, w24
    mov w2, w26
    LEAVE

; (text, len, path, w3 default) -> w0 the whole number there
Lbl_int:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    str w3, [sp, #48]
    add x3, sp, #16
    bl _json_find
    cmp w0, #1
    b.ne 1f
    add x0, sp, #16
    add x1, sp, #40
    bl _json_u64
    cbz w0, 1f
    ldr w0, [sp, #40]
    b 2f
1:  ldr w0, [sp, #48]
2:  ldp x29, x30, [sp], #64
    ret
; (text, len, path) -> d0, 0 when absent
Lbl_double:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    add x3, sp, #16
    bl _json_find
    movi d0, #0
    cmp w0, #1
    b.ne 1f
    ldr w9, [sp, #16+JV_TYPE]
    cmp w9, #'n'
    b.ne 1f
    ldr x0, [sp, #16]
    mov x1, #0
    bl _strtod
1:  ldp x29, x30, [sp], #48
    ret

; ================================================================ structures
; SO: a structure's spawn_overrides (spawn_selection.rs StructureSpawns)
.set SO_HAS, 0          ; u8 bit per category: it has a list, which may be empty
.set SO_PIECE, 1        ; u8 bit per category: only inside a piece, else inside the whole box
.set SO_FORT, 2         ; u8 1 = the nether fortress
.set SO_LISTS, 8        ; 8 of {SW*, u32 count, i32 total}
.set SO_SIZE, 136
; _spawn_structure(cstr id) -> x0 SO* for _spawn_structure_pick, 0 = the pack has no such structure. For a
; module's init: it reads the structure's JSON and allocates.
FN _spawn_structure
    ENTER 416
    mov x19, x0
    mov w1, #':'
    bl _strchr
    cmp x0, #0
    csinc x21, x19, x0, eq
    sub sp, sp, #16
    str x21, [sp]
    add x0, sp, #16+BL_TEXT
    mov x1, #256
    CSTR x2, "worldgen/structure/%s"
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #BL_TEXT
    add x1, sp, #BL_LEN
    bl _json_file
    cbz x0, 9f
    mov x20, x0
    mov x0, #SO_SIZE
    bl _rt_alloc
    mov x19, x0
    mov w1, #0
    mov x2, #SO_SIZE
    bl _memset
    mov x0, x21
    CSTR x1, "fortress"
    bl _strcmp
    cmp w0, #0
    cset w9, eq
    strb w9, [x19, #SO_FORT]
    mov w22, #0
1:  ADR x9, Lcatnames
    add x9, x9, w22, uxtw #4
    ldr x9, [x9]
    str x9, [sp, #BL_F]
    sub sp, sp, #16
    str x9, [sp]
    add x0, sp, #16+BL_TEXT
    mov x1, #256
    CSTR x2, "spawn_overrides|%s|spawns"
    bl _snprintf
    add sp, sp, #16
    mov x0, x20
    ldr x1, [sp, #BL_LEN]
    add x2, sp, #BL_TEXT
    add x3, sp, #BL_LIST
    bl _json_find
    cmp w0, #1
    b.ne 3f
    mov w23, #1
    lsl w23, w23, w22
    ldrb w9, [x19, #SO_HAS]
    orr w9, w9, w23
    strb w9, [x19, #SO_HAS]
    ldp x0, x1, [sp, #BL_LIST]
    bl Lentries
    cmp x0, #0                      ; an empty list is still an answer, not "ask the biome"
    csel x0, x19, x0, eq
    add x9, x19, w22, uxtw #4
    str x0, [x9, #SO_LISTS]
    stp w1, w2, [x9, #SO_LISTS+8]
    sub sp, sp, #16
    ldr x9, [sp, #16+BL_F]
    str x9, [sp]
    add x0, sp, #16+BL_TEXT
    mov x1, #256
    CSTR x2, "spawn_overrides|%s|bounding_box"
    bl _snprintf
    add sp, sp, #16
    mov x0, x20
    ldr x1, [sp, #BL_LEN]
    add x2, sp, #BL_TEXT
    add x3, sp, #BL_JV
    bl _json_find
    cmp w0, #1
    b.ne 3f
    add x0, sp, #BL_JV
    add x1, sp, #BL_TEXT
    mov x2, #64
    bl _json_str
    tbnz x0, #63, 3f
    add x0, sp, #BL_TEXT
    CSTR x1, "piece"
    bl _strcmp
    cbnz w0, 3f
    ldrb w9, [x19, #SO_PIECE]
    orr w9, w9, w23
    strb w9, [x19, #SO_PIECE]
3:  add w22, w22, #1
    cmp w22, #8
    b.lo 1b
    mov x0, x19
9:  LEAVE
; _spawn_structure_pick(x0 {SO*, u32 in a piece, u32 in the box}[], w1 n, w2 category, w3 1 = nether bricks
; below) -> x0 SW* or 0 = the biome's list, w1 count: what _spawn_structure_fn answers for the structures that
; reach the position's chunk, in the chunk's order (spawn_selection.rs vanilla_mobs_with_weight)
FN _spawn_structure_pick
    cbnz w2, 3f
    cbz w3, 3f
    mov x9, x0                      ; monsters over a fortress's bricks
    mov w10, w1
1:  cbz w10, 3f
    ldr x11, [x9]
    ldr w12, [x9, #12]
    add x9, x9, #16
    sub w10, w10, #1
    cbz x11, 1b
    ldrb w11, [x11, #SO_FORT]
    tst w11, w12
    b.eq 1b
    b _spawn_fortress
3:  cbz w1, 5f
    ldr x11, [x0]
    ldp w12, w13, [x0, #8]
    add x0, x0, #16
    sub w1, w1, #1
    cbz x11, 3b
    ldrb w14, [x11, #SO_HAS]
    lsr w14, w14, w2
    tbz w14, #0, 3b
    ldrb w14, [x11, #SO_PIECE]
    lsr w14, w14, w2
    tst w14, #1
    csel w12, w12, w13, ne
    cbz w12, 3b
    add x11, x11, w2, uxtw #4
    ldr x0, [x11, #SO_LISTS]
    ldr w1, [x11, #SO_LISTS+8]
    ret
5:  mov x0, #0
    mov w1, #0
    ret

; ================================================================ reads of the level (x28 = C)
; blk(w1 x, w2 y, w3 z) -> x0 SB_ bits, w1 state
Lblk:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x0, [x28, #C_LVL]
    bl _lvl_get
    ldp x29, x30, [sp], #16
    ADR x9, Lstflags
    ldr x9, [x9]
    mov w1, w0
    ldr x0, [x9, w0, uxtw #3]
    ret
; light(w1 x, w2 y, w3 z) -> w0 sky (0 without a sky), w1 block
Llight:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x0, [x28, #C_LVL]
    bl _lvl_light
    ldp x29, x30, [sp], #16
    and w1, w0, #15
    ubfx w0, w0, #4, #4
    ldr x9, [x28, #C_LVL]
    ldr w9, [x9, #LVL_FLAGS]
    tst w9, #1
    csel w0, w0, wzr, ne
    ret
; raw(w1 x, w2 y, w3 z, w4 darken) -> w0 max(block, sky - darken)
Lraw:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w4, [sp, #16]
    bl Llight
    ldr w4, [sp, #16]
    sub w0, w0, w4
    cmp w0, w1
    csel w0, w0, w1, gt
    ldp x29, x30, [sp], #32
    ret
; the pass's random: LR or XR
Lrint:                              ; (w1 bound) -> w0
    ldr x0, [x28, #C_RNG]
    ldr w9, [x28, #C_RKIND]
    cbnz w9, 1f
    b _lr_bound
1:  b _xr_bound
Lrfloat:                            ; -> s0
    ldr x0, [x28, #C_RNG]
    ldr w9, [x28, #C_RKIND]
    cbnz w9, 1f
    b _lr_float
1:  b _xr_float
Lrbool:                             ; -> w0
    ldr x0, [x28, #C_RNG]
    ldr w9, [x28, #C_RKIND]
    cbnz w9, 1f
    b _lr_bool
1:  b _xr_bool

; surface(LVL*, x, z): WORLD_SURFACE: y above the highest block that is not air, the lowest y when there is none.
; From the chunk's highest block down the column. Without a chunk (tests) block by block.
Lsurface:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    str x2, [sp, #32]
    asr w1, w1, #4
    asr w2, w2, #4
    bl _lvl_chunk
    mov x3, x0
    ldp x0, x1, [sp, #16]
    ldr x2, [sp, #32]
    ldp x29, x30, [sp], #48
    cbz x3, _spawn_surface_scan
    ldr w9, [x0, #LVL_MINY]
    ldr w0, [x3, #CH_MAXY]
    add x3, x3, #CH_BLOCKS
    and w1, w1, #15
    bfi w1, w2, #4, #4
    add x3, x3, x1, lsl #1
    sub w10, w0, w9
    add x3, x3, x10, lsl #9         ; the cell at y = w0
    ADR x11, Lstflags
    ldr x11, [x11]
1:  cmp w0, w9
    b.le 2f
    sub x3, x3, #512
    ldrh w10, [x3]
    ldr x10, [x11, x10, lsl #3]
    tbz x10, #SB_AIR, 2f
    sub w0, w0, #1
    b 1b
2:  ret

; _spawn_surface_scan(LVL*, x, z): the same by looking down from the top of the level. Slow; tests compare with it.
FN _spawn_surface_scan
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    ldp w22, w9, [x19, #LVL_MINY]
    add w23, w22, w9                ; y above the block looked at
    ADR x24, Lstflags
    ldr x24, [x24]
1:  cmp w23, w22
    b.le 2f
    mov x0, x19
    mov w1, w20
    sub w2, w23, #1
    mov w3, w21
    bl _lvl_get
    ldr x9, [x24, w0, uxtw #3]
    tbz x9, #SB_AIR, 2f
    sub w23, w23, #1
    b 1b
2:  mov w0, w23
    LEAVE

; ================================================================ rules
; valid(x0 bits, x27 SP*) -> w0: BlockState.isValidSpawn for the type (spawn_rules.rs is_valid_spawn_state)
Lvalid:
    ldr w9, [x27, #SP_FLAGS]
    tbz x0, #SB_MAGMA, 1f
    ubfx w0, w9, #1, #1             ; SPF_FIRE
    ret
1:  mov w10, #SB_VALID
    mov w11, #SB_VLEAF
    tst w9, #SPF_LEAF
    csel w10, w11, w10, ne
    mov w11, #SB_VICE
    tst w9, #SPF_ICE
    csel w10, w11, w10, ne
    lsr x0, x0, x10
    and w0, w0, #1
    ret
; empty(x0 bits, x27 SP*) -> w0: NaturalSpawner.isValidEmptySpawnBlock (is_valid_empty_spawn_state)
Lempty:
    tbnz x0, #SB_EMPTY, 2f
    tst x0, #(1<<SB_BURN)|(1<<SB_OTHER)
    b.eq 1f
    tbz x0, #SB_BASE, 1f
    ldrb w10, [x27, #SP_IMMUNE]
    cbz w10, 3f
    lsr x11, x0, x10
    tbnz x11, #0, 2f
3:  tbnz x0, #SB_OTHER, 1f
    ldr w9, [x27, #SP_FLAGS]        ; burning only: fire immune types may
    ubfx w0, w9, #1, #1
    ret
1:  mov w0, #0
    ret
2:  mov w0, #1
    ret

; place(w1 x, w2 y, w3 z, x27 SP*) -> w0: SpawnPlacements.isSpawnPositionOk (is_spawn_position_ok)
Lplace:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    ldrb w9, [x27, #SP_PLACE]
    cmp w9, #P_ANY
    b.eq 8f
    cmp w9, #P_GROUND
    b.ne 2f
    sub w2, w2, #1
    bl Lblk
    bl Lvalid
    cbz w0, 9f
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    bl Lblk
    bl Lempty
    cbz w0, 9f
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    add w2, w2, #1
    bl Lblk
    bl Lempty
    b 9f
2:  bl Lblk
    ldrb w9, [x27, #SP_PLACE]
    cmp w9, #P_LAVA
    b.ne 3f
    ubfx x0, x0, #SB_LAVA, #1
    b 9f
3:  tbz x0, #SB_WATER, 7f
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    add w2, w2, #1
    bl Lblk
    ubfx x0, x0, #SB_COND, #1
    eor w0, w0, #1
    b 9f
7:  mov w0, #0
    b 9f
8:  mov w0, #1
9:  ldp x29, x30, [sp], #32
    ret

; rules(w0 type, w1 x, w2 y, w3 z) -> w0: SpawnPlacements.checkSpawnRules with C_REASON and C_RNG
; (spawn_rules.rs check_spawn_rules, placement_predicate). Every rule below sees
; w19 reason, w20 is a spawner, w21 ignores light, x22 bits of the block below, w24-w26 position,
; x27 SP*, and ends at Lyes, Lno or Lret (w0).
Lrules:
    ENTER
    mov w24, w1
    mov w25, w2
    mov w26, w3
    ADR x27, Lsp
    add x27, x27, x0, lsl #5
    ldr w9, [x27, #SP_FLAGS]
    ldr w10, [x28, #C_DIFF]
    cbnz w10, 1f
    tbnz w9, #0, Lno                ; SPF_HOSTILE in peaceful
1:  ldr w19, [x28, #C_REASON]
    sub w9, w19, #RS_SPAWNER
    cmp w9, #1
    cset w20, ls
    cmp w19, #RS_TRIAL
    cset w21, eq
    mov w1, w24
    sub w2, w25, #1
    mov w3, w26
    bl Lblk
    mov x22, x0
    ldrb w9, [x27, #SP_RULE]
    adr x10, Lruletab
    ldrsw x9, [x10, w9, uxtw #2]
    add x10, x10, x9
    br x10
.p2align 2
Lruletab:
    .long Lyes-Lruletab, Lr_mob-Lruletab, Lr_monster-Lruletab, Lr_animal-Lruletab
    .long Lr_tagbright-Lruletab, Lr_surfwater-Lruletab, Lr_drowned-Lruletab, Lr_guardian-Lruletab
    .long Lr_tropical-Lruletab, Lr_bat-Lruletab, Lr_skymonster-Lruletab, Lr_noplayer-Lruletab
    .long Lr_ghast-Lruletab, Lr_glowsquid-Lruletab, Lr_nautilus-Lruletab, Lr_ocelot-Lruletab
    .long Lr_notwart-Lruletab, Lr_pillager-Lruletab, Lr_polar-Lruletab, Lr_skelhorse-Lruletab
    .long Lr_slime-Lruletab, Lr_cold-Lruletab, Lr_strider-Lruletab, Lr_turtle-Lruletab
    .long Lr_axolotl-Lruletab
Lyes:
    mov w0, #1
Lret:
    LEAVE
Lno:
    mov w0, #0
    LEAVE

; dark() -> w0: Monster.isDarkEnoughToSpawn. The draws are part of the order.
Ldark:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl Llight
    stp w0, w1, [sp, #16]
    mov w1, #32
    bl Lrint
    ldp w10, w11, [sp, #16]
    cmp w10, w0
    b.gt 8f
    ldr w12, [x28, #C_DIM]
    cmp w12, #1                     ; monster_spawn_block_light_limit: 15 in the nether, 0 elsewhere
    b.eq 1f
    cbnz w11, 8f
1:  ldr w9, [x28, #C_THUNDER]
    ldr w13, [x28, #C_DARKEN]
    cmp w9, #0
    mov w9, #10
    csel w13, w9, w13, ne
    sub w10, w10, w13
    cmp w10, w11
    csel w10, w10, w11, gt
    str w10, [sp, #16]
    mov w0, #7                      ; monster_spawn_light_level: uniform 0..7, constant 7, constant 15
    cmp w12, #1
    b.eq 2f
    mov w0, #15
    b.hi 2f
    mov w1, #8
    bl Lrint
2:  ldr w10, [sp, #16]
    cmp w10, w0
    cset w0, le
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #32
    ret
; bright() -> w0: Animal.isBrightEnoughToSpawn
Lbright:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, w24
    mov w2, w25
    mov w3, w26
    mov w4, #0
    bl Lraw
    cmp w0, #8
    cset w0, gt
    ldp x29, x30, [sp], #16
    ret
; mob() -> w0: Mob.checkMobSpawnRules
Lmob:
    cbnz w20, 1f
    mov x0, x22
    b Lvalid
1:  mov w0, #1
    ret
; monster() -> w0: Monster.checkMonsterSpawnRules
Lmonster:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cbnz w21, 1f
    bl Ldark
    cbz w0, 2f
1:  bl Lmob
2:  ldp x29, x30, [sp], #16
    ret
; sees_sky(w2 y) -> w0, in the column
Lsees_sky:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, w24
    mov w3, w26
    bl Llight
    cmp w0, #15
    cset w0, ge
    ldp x29, x30, [sp], #16
    ret
; ground tag of the type below -> w0
Lground:
    ldrb w9, [x27, #SP_TAG]
    lsr x0, x22, x9
    and w0, w0, #1
    ret
; biome tag bit w0 at the position -> w0
Lbtag:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl Lbiome_at
    ldr w9, [x0, #BT_TAGS]
    ldr w10, [sp, #16]
    lsr w0, w9, w10
    and w0, w0, #1
    ldp x29, x30, [sp], #32
    ret
; here(w0 dy) -> x0 bits of the block dy above
Lhere:
    mov w1, w24
    add w2, w25, w0
    mov w3, w26
    b Lblk

Lr_mob:
    bl Lmob
    b Lret
Lr_monster:
    bl Lmonster
    b Lret
Lr_animal:                          ; Animal.checkAnimalSpawnRules
    bl Lground
    cbz w0, Lno
    cbnz w21, Lyes
    bl Lbright
    b Lret
Lr_tagbright:
    bl Lground
    cbz w0, Lno
    bl Lbright
    b Lret
Lr_axolotl:
    bl Lground
    b Lret
Lr_surfwater:                       ; checkSurfaceWaterAnimalSpawnRules
    ldr w9, [x28, #C_SEA]
    sub w10, w9, #13
    cmp w25, w10
    b.lt Lno
    cmp w25, w9
    b.gt Lno
Lwater_around:                      ; water below and the water block above
    tbz x22, #SB_WATER, Lno
    mov w0, #1
    bl Lhere
    ubfx x0, x0, #SB_WBLOCK, #1
    b Lret
Lr_nautilus:
    ldr w9, [x28, #C_SEA]
    sub w10, w9, #25
    cmp w25, w10
    b.lt Lno
    sub w10, w9, #5
    cmp w25, w10
    b.gt Lno
    b Lwater_around
Lr_tropical:
    tbz x22, #SB_WATER, Lno
    mov w0, #1
    bl Lhere
    tbz x0, #SB_WBLOCK, Lno
    mov w0, #BB_TROPICAL
    bl Lbtag
    cbnz w0, Lyes
    ldr w9, [x28, #C_SEA]
    sub w10, w9, #13
    cmp w25, w10
    b.lt Lno
    cmp w25, w9
    b.gt Lno
    b Lyes
Lr_drowned:                         ; Drowned.checkDrownedSpawnRules
    tbnz x22, #SB_WATER, 1f
    cbz w20, Lno
1:  mov w0, #BB_DROWNED
    bl Lbtag
    mov w23, w0
    mov w22, #0                     ; can spawn
    ldr w9, [x28, #C_DIFF]
    cbz w9, 3f
    cbnz w21, 2f
    bl Ldark
    cbz w0, 3f
2:  mov w22, #1
    cbnz w20, 3f
    mov w0, #0
    bl Lhere
    ubfx x22, x0, #SB_WATER, #1
3:  cbz w22, 4f
    cbnz w20, Lyes
    cmp w19, #RS_REINFORCE
    b.eq Lyes
4:  cbz w23, 5f
    mov w1, #15
    bl Lrint
    cbnz w0, Lno
    mov w0, w22
    b Lret
5:  mov w1, #40
    bl Lrint
    cbnz w0, Lno
    ldr w9, [x28, #C_SEA]
    sub w9, w9, #5
    cmp w25, w9
    b.ge Lno
    mov w0, w22
    b Lret
Lr_guardian:                        ; Guardian.checkGuardianSpawnRules
    mov w1, #20
    bl Lrint
    cbz w0, 3f
    ; canSeeSkyFromBelowWater
    ldr w19, [x28, #C_SEA]
    cmp w25, w19
    csel w2, w25, w19, ge
    bl Lsees_sky
    cbz w0, 3f                      ; no sky: fine
    cmp w25, w19
    b.ge Lno
    add w23, w25, #1
1:  cmp w23, w19
    b.ge Lno                        ; everything up to the sea lets the sky through
    mov w1, w24
    mov w2, w23
    mov w3, w26
    bl Lblk
    tbz x0, #SB_CLEAR, 3f
    add w23, w23, #1
    b 1b
3:  ldr w9, [x28, #C_DIFF]
    cbz w9, Lno
    tbz x22, #SB_WATER, Lno
    cbnz w20, Lyes
    mov w0, #0
    bl Lhere
    ubfx x0, x0, #SB_WATER, #1
    b Lret
Lr_bat:                             ; Bat.checkBatSpawnRules
    ldr x0, [x28, #C_LVL]
    mov w1, w24
    mov w2, w26
    ADR x9, _spawn_surface_fn
    ldr x9, [x9]
    blr x9
    cmp w25, w0
    b.ge Lno
    bl Lrbool
    cbnz w0, Lno
    mov w1, w24
    mov w2, w25
    mov w3, w26
    ldr w4, [x28, #C_DARKEN]
    bl Lraw
    mov w23, w0
    mov w1, #4
    bl Lrint
    cmp w23, w0
    b.gt Lno
    bl Lground
    cbz w0, Lno
    bl Lmob
    b Lret
Lr_skymonster:
    bl Lmonster
    cbz w0, Lno
    cbnz w20, Lyes
    mov w2, w25
    bl Lsees_sky
    b Lret
Lr_noplayer:                        ; Endermite, Silverfish
    bl Lmob
    cbz w0, Lno
    cbnz w20, Lyes
    ldr x9, [x28, #C_PLAYERS]
    ldr w10, [x28, #C_NP]
    ADR x11, _spawn_env
    ldr x11, [x11, #SE_PFLAGS]
    fmov d3, #0.5
    scvtf d0, w24
    fadd d0, d0, d3
    scvtf d1, w25
    fadd d1, d1, d3
    scvtf d2, w26
    fadd d2, d2, d3
    fmov d7, #25.0
1:  cbz w10, Lyes
    cbz x11, 2f
    ldr w12, [x11], #4
    tbnz w12, #0, 3f                ; creative
2:  ldp d4, d5, [x9]
    ldr d6, [x9, #16]
    fsub d4, d4, d0
    fsub d5, d5, d1
    fsub d6, d6, d2
    fmul d4, d4, d4
    fmul d5, d5, d5
    fmul d6, d6, d6
    fadd d4, d4, d5
    fadd d4, d4, d6
    fcmp d4, d7
    b.mi Lno
3:  add x9, x9, #24
    sub w10, w10, #1
    b 1b
Lr_ghast:
    ldr w9, [x28, #C_DIFF]
    cbz w9, Lno
    mov w1, #20
    bl Lrint
    cbnz w0, Lno
    bl Lmob
    b Lret
Lr_glowsquid:
    ldr w9, [x28, #C_SEA]
    sub w9, w9, #33
    cmp w25, w9
    b.gt Lno
    mov w1, w24
    mov w2, w25
    mov w3, w26
    mov w4, #0
    bl Lraw
    cbnz w0, Lno
    bl Lhere
    ubfx x0, x0, #SB_WBLOCK, #1
    b Lret
Lr_ocelot:
    mov w1, #3
    bl Lrint
    cmp w0, #0
    cset w0, ne
    b Lret
Lr_notwart:
    ubfx x0, x22, #SB_WART, #1
    eor w0, w0, #1
    b Lret
Lr_pillager:
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl Llight
    cmp w1, #8
    b.gt Lno
    bl Lmob
    b Lret
Lr_polar:
    mov w0, #BB_POLAR
    bl Lbtag
    cbz w0, Lr_animal
    tbz x22, #SB_T_POLARALT, Lno
    bl Lbright
    b Lret
Lr_skelhorse:
    cbz w20, Lr_animal
    cbnz w21, Lyes
    bl Lbright
    b Lret
Lr_cold:                            ; Monster.checkColdVariantSpawnRules
    bl Lmonster
    cbz w0, Lno
    mov w0, #BB_COLD
    bl Lbtag
    cbnz w0, Lyes
    cbnz w20, Lyes
    mov w23, w25
1:  add w23, w23, #1
    mov w1, w24
    mov w2, w23
    mov w3, w26
    bl Lblk
    tbnz x0, #SB_PSNOW, 1b
    sub w2, w23, #1
    bl Lsees_sky
    b Lret
Lr_strider:
    mov w23, w25
1:  add w23, w23, #1
    mov w1, w24
    mov w2, w23
    mov w3, w26
    bl Lblk
    tbnz x0, #SB_LAVA, 1b
    ubfx x0, x0, #SB_AIR, #1
    b Lret
Lr_turtle:
    ldr w9, [x28, #C_SEA]
    add w9, w9, #4
    cmp w25, w9
    b.ge Lno
    tbz x22, #SB_SAND, Lno
    bl Lbright
    b Lret
Lr_slime:                           ; Slime.checkSlimeSpawnRules (peaceful is out already)
    cbnz w20, Lr_mob
    mov w0, #BB_SLIME
    bl Lbtag
    cbz w0, 1f
    cmp w25, #50
    b.le 1f
    cmp w25, #70
    b.ge 1f
    bl Lrfloat
    ldr s1, [x28, #C_SLIME]
    fcmp s0, s1
    b.pl 1f
    mov w1, w24
    mov w2, w25
    mov w3, w26
    ldr w4, [x28, #C_DARKEN]
    bl Lraw
    mov w23, w0
    mov w1, #8
    bl Lrint
    cmp w23, w0
    b.le Lr_mob
1:  asr w1, w24, #4
    asr w2, w26, #4
    ldr x0, [x28, #C_LVL]
    ldr x0, [x0, #LVL_SEED]
    bl _spawn_slime_chunk
    mov w23, w0
    mov w1, #10
    bl Lrint
    cbnz w0, Lno
    cbz w23, Lno
    cmp w25, #40
    b.ge Lno
    b Lr_mob

; _spawn_slime_chunk(x0 seed, w1 cx, w2 cz) -> w0 1 = slimes spawn under y 40
; (horizon-core/src/random/worldgen.rs slime_chunk_random, salt 987234911)
FN _spawn_slime_chunk
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    MOV32 w9, 4987142
    mul w10, w1, w1
    mul w10, w10, w9
    add x0, x0, w10, sxtw
    MOV32 w9, 5947611
    mul w10, w1, w9
    add x0, x0, w10, sxtw
    MOV32 w9, 4392871
    mul w10, w2, w2
    sxtw x10, w10
    madd x0, x10, x9, x0
    MOV32 w9, 389711
    mul w10, w2, w9
    add x0, x0, w10, sxtw
    MOV32 w9, 987234911
    eor x1, x0, x9
    add x0, sp, #16
    bl _lr_seed
    add x0, sp, #16
    mov w1, #10
    bl _lr_bound
    cmp w0, #0
    cset w0, eq
    ldp x29, x30, [sp], #64
    ret

; ================================================================ room for the mob
; cost() -> s0: getPathfindingCostFromLightLevels at w24-w26 (spawn_selection.rs cost_from_light)
Lcost:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, w24
    mov w2, w25
    mov w3, w26
    ldr w4, [x28, #C_DARKEN]
    bl Lraw
    scvtf s0, w0
    fmov s1, #15.0
    fdiv s0, s0, s1                 ; v
    fmov s1, #3.0
    fmul s1, s1, s0
    fmov s2, #4.0
    fsub s1, s2, s1
    fdiv s0, s0, s1                 ; curved
    fmov s1, #1.0
    fsub s1, s1, s0
    ldr s2, [x28, #C_AMBIENT]
    fmul s1, s2, s1
    fadd s0, s0, s1
    fmov s1, #0.5
    fsub s0, s0, s1
    ldp x29, x30, [sp], #16
    ret
; walk(x27 SP*, w24-w26) -> w0: getWalkTargetValue(pos) >= 0 (mob_spawn_rules)
Lwalk:
    ldrb w9, [x27, #SP_WALK]
    cbz w9, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w9, [sp, #16]
    mov w0, #0                      ; the block that makes the value 10
    cmp w9, #W_GUARDIAN
    b.eq 2f
    mov w0, #-1
2:  bl Lhere
    ldr w9, [sp, #16]
    mov w10, #SB_GRASS
    cmp w9, #W_ANIMAL
    b.eq 3f
    mov w10, #SB_MYCELIUM
    cmp w9, #W_MOOSHROOM
    b.eq 3f
    mov w10, #SB_SAND
    cmp w9, #W_TURTLE
    b.eq 3f
    mov w10, #SB_WATER              ; 10 + cost is never below 0
    cmp w9, #W_GUARDIAN
    b.eq 3f
    mov w10, #SB_INFEST
    cmp w9, #W_SILVER
    b.ne 4f
3:  lsr x0, x0, x10
    tbnz x0, #0, 8f
4:  cmp w9, #W_TURTLE
    b.ne 5f
    mov w0, #0
    bl Lhere
    tbnz x0, #SB_WATER, 8f
5:  bl Lcost
    ldr w9, [sp, #16]
    cmp w9, #W_MONSTER
    b.eq 6f
    cmp w9, #W_GUARDIAN
    b.hs 6f
    fcmp s0, #0.0
    cset w0, ge
    b 9f
6:  fcmp s0, #0.0                   ; minus the cost
    cset w0, ls
    b 9f
8:  mov w0, #1
9:  ldp x29, x30, [sp], #32
    ret
1:  mov w0, #1
    ret

; box(x0 out f64[6], d0 x, d1 y, d2 z, x27 SP*, w1 1 = with the spawn scale): spawn_box, spawn_aabb
Lbox:
    ldp s3, s4, [x27, #SP_WIDTH]
    cbz w1, 1f
    ldr s5, [x27, #SP_SCALE]
    fmul s3, s5, s3
    fmul s4, s5, s4
1:  fmov s5, #2.0
    fdiv s3, s3, s5
    fcvt d3, s3
    fcvt d4, s4
    fsub d5, d0, d3
    fsub d6, d2, d3
    stp d5, d1, [x0]
    fadd d5, d0, d3
    stp d6, d5, [x0, #16]
    fadd d5, d1, d4
    fadd d6, d2, d3
    stp d5, d6, [x0, #32]
    ret

; collides(x0 const f64 box[6]) -> w0 1 = a block's collision shape is in the box. Shapes reach half a
; block into the cell above (fences), so the layer below is looked at too. Entities that are solid
; (shulkers, boats) are not.
Lcollides:
    ENTER 64
    ; the box less 1e-7 on every side
    MOV64 x9, 0x3e7ad7f29abcaf48
    fmov d7, x9
    ldp d0, d1, [x0]
    ldp d2, d3, [x0, #16]
    ldp d4, d5, [x0, #32]
    fadd d8, d0, d7
    fadd d9, d1, d7
    fadd d10, d2, d7
    fsub d11, d3, d7
    fsub d12, d4, d7
    fsub d13, d5, d7
    fcvtms w19, d8
    fcvtms w20, d9
    sub w20, w20, #1
    fcvtms w21, d10
    fcvtms w22, d11
    fcvtms w23, d12
    fcvtms w24, d13
    mov w25, w20                    ; y
1:  mov w26, w21                    ; z
2:  mov w27, w19                    ; x
3:  mov w1, w27
    mov w2, w25
    mov w3, w26
    bl Lblk
    tbz x0, #SB_COLL, 5f
    ADR x9, Lstates
    ldr x9, [x9]
    mov w10, #ST_SIZE
    umaddl x9, w1, w10, x9
    ldrh w9, [x9, #ST_COLL]
    ADR x10, Lshapes
    ldr x10, [x10]
    add x10, x10, w9, uxtw #3
    ldp w11, w12, [x10]             ; first box, count
    ADR x10, Lboxes
    ldr x10, [x10]
    mov w13, #48
    umaddl x10, w11, w13, x10
    scvtf d16, w27
    scvtf d17, w25
    scvtf d18, w26
4:  cbz w12, 5f
    ldp d0, d1, [x10]
    ldp d2, d3, [x10, #16]
    ldp d4, d5, [x10, #32]
    add x10, x10, #48
    sub w12, w12, #1
    fadd d0, d0, d16
    fcmp d0, d11
    b.ge 4b
    fadd d3, d3, d16
    fcmp d3, d8
    b.ls 4b
    fadd d1, d1, d17
    fcmp d1, d12
    b.ge 4b
    fadd d4, d4, d17
    fcmp d4, d9
    b.ls 4b
    fadd d2, d2, d18
    fcmp d2, d13
    b.ge 4b
    fadd d5, d5, d18
    fcmp d5, d10
    b.ls 4b
    mov w0, #1
    b 9f
5:  add w27, w27, #1
    cmp w27, w22
    b.le 3b
    add w26, w26, #1
    cmp w26, w24
    b.le 2b
    add w25, w25, #1
    cmp w25, w23
    b.le 1b
    mov w0, #0
9:  LEAVE

; solid(x0 const f64 box[6], w1 SPF_ bits) -> w0 1 = an entity with one of the bits is in the box, grown by
; 1e-7 (getEntityCollisions(null, box): living shulkers; spawner.rs no_spawner_collision: boats too)
Lsolid:
    ENTER 48+512
    mov w19, w1
    MOV64 x9, 0x3e7ad7f29abcaf48
    fmov d7, x9
    ldp d0, d1, [x0]
    ldp d2, d3, [x0, #16]
    ldp d4, d5, [x0, #32]
    fsub d0, d0, d7
    fsub d1, d1, d7
    fsub d2, d2, d7
    fadd d3, d3, d7
    fadd d4, d4, d7
    fadd d5, d5, d7
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    ldr x0, [x28, #C_LVL]
    mov x1, sp
    add x2, sp, #48
    mov w3, #64
    bl _ent_in_box
    add x9, sp, #48
    ADR x10, Lsp
1:  cbz w0, 3f
    sub w0, w0, #1
    ldr x11, [x9], #8
    ldr w12, [x11, #EN_FLAGS]
    tst w12, #EF2_REMOVED
    b.ne 1b
    ldr w12, [x11, #EN_TYPE]
    cmp w12, #MAXTYPES
    b.hs 1b
    add x12, x10, x12, lsl #5
    ldr w12, [x12, #SP_FLAGS]
    tst w12, w19
    b.eq 1b
    mov w0, #1
3:  LEAVE

; liquid(x0 const f64 box[6]) -> w0 1 = LevelReader.containsAnyLiquid
Lliquid:
    ENTER
    ldp d0, d1, [x0]
    ldp d2, d3, [x0, #16]
    ldp d4, d5, [x0, #32]
    fcvtms w19, d0
    fcvtms w20, d1
    fcvtms w21, d2
    fcvtms w22, d3
    fcvtms w23, d4
    fcvtms w24, d5
    mov w25, w20
1:  mov w26, w21
2:  mov w27, w19
3:  mov w1, w27
    mov w2, w25
    mov w3, w26
    bl Lblk
    tst x0, #(1<<SB_WATER)|(1<<SB_LAVA)
    b.ne 8f
    add w27, w27, #1
    cmp w27, w22
    b.le 3b
    add w26, w26, #1
    cmp w26, w24
    b.le 2b
    add w25, w25, #1
    cmp w25, w23
    b.le 1b
    mov w0, #0
    LEAVE
8:  mov w0, #1
    LEAVE

; free(x0 const f64 box[6]) -> w0 1 = no living entity or player in the box (Level.isUnobstructed).
; Mobs spawned before in this pass are in the level already.
Lfree:
    ENTER 512
    mov x19, x0
    mov x1, x0
    ldr x0, [x28, #C_LVL]
    mov x2, sp
    mov w3, #64
    bl _ent_in_box
    mov w20, w0
    mov x21, sp
    ADR x22, Lsp
1:  cbz w20, 3f
    ldr x9, [x21], #8
    sub w20, w20, #1
    ldr w10, [x9, #EN_FLAGS]
    tst w10, #EF2_REMOVED
    b.ne 1b
    ldr w10, [x9, #EN_TYPE]
    cmp w10, #MAXTYPES
    b.hs 1b
    add x10, x22, x10, lsl #5
    ldrb w11, [x10, #SP_CAT]
    cmp w11, #7
    b.ne 8f
    ldr w11, [x10, #SP_FLAGS]
    tst w11, #SPF_LIVING
    b.ne 8f
    b 1b
3:  ; the players, 0.6 wide and as high as their pose
    ldr x9, [x28, #C_PLAYERS]
    ldr w10, [x28, #C_NP]
    MOV32 w11, 0x3e99999a           ; 0.3f
    fmov s16, w11
    fcvt d16, s16
    ADR x11, _spawn_env
    ldr x11, [x11, #SE_PFLAGS]
    ldp d0, d1, [x19]
    ldp d2, d3, [x19, #16]
    ldp d4, d5, [x19, #32]
4:  cbz w10, 7f
    MOV32 w12, 0x3fe66666           ; 1.8f
    cbz x11, 42f
    ldr w13, [x11], #4
    tbz w13, #1, 41f
    MOV32 w12, 0x3fc00000           ; 1.5
41: tbz w13, #2, 42f
    MOV32 w12, 0x3f19999a           ; 0.6f
42: fmov s17, w12
    fcvt d17, s17
    ldp d18, d19, [x9]
    ldr d20, [x9, #16]
    add x9, x9, #24
    sub w10, w10, #1
    fsub d21, d18, d16
    fcmp d21, d3
    b.ge 4b
    fadd d21, d18, d16
    fcmp d21, d0
    b.ls 4b
    fcmp d19, d4
    b.ge 4b
    fadd d21, d19, d17
    fcmp d21, d1
    b.ls 4b
    fsub d21, d20, d16
    fcmp d21, d5
    b.ge 4b
    fadd d21, d20, d16
    fcmp d21, d2
    b.ls 4b
8:  mov w0, #0
    LEAVE
7:  mov w0, #1
    LEAVE

; room(x0 const f64 box[6], w1 1 = entities count, x27 SP*, w24-w26) -> w0: checkSpawnObstruction
; (spawn_selection.rs spawn_obstruction)
Lroom:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    str w1, [sp, #24]
    ldrb w9, [x27, #SP_OBST]
    cmp w9, #O_ENTITY
    b.eq 1f
    bl Lliquid
    cbnz w0, 7f
    ldrb w9, [x27, #SP_OBST]
    cmp w9, #O_LIQUID
    b.eq 8f
1:  ldr w1, [sp, #24]
    cbz w1, 2f
    ldr x0, [sp, #16]
    bl Lfree
    cbz w0, 7f
2:  ldrb w9, [x27, #SP_OBST]
    cmp w9, #O_OCELOT
    b.ne 8f
    ldr w9, [x28, #C_SEA]
    cmp w25, w9
    b.lt 7f
    mov w0, #-1
    bl Lhere
    tst x0, #(1<<SB_GRASS)|(1<<SB_LEAVES)
    b.ne 8f
7:  mov w0, #0
    b 9f
8:  mov w0, #1
9:  ldp x29, x30, [sp], #32
    ret

; ================================================================ caps and spawn costs
; near(w0 cx, w1 cz, x2 player) -> flags lo (mi) when the player is within 128 blocks of the chunk's
; middle (ChunkMap.euclideanDistanceSquared < 16384). Clobbers d0-d3.
.macro NEAR cx, cz, p
    lsl w9, \cx, #4
    add w9, w9, #8
    lsl w10, \cz, #4
    add w10, w10, #8
    scvtf d0, w9
    scvtf d1, w10
    ldr d2, [\p]
    ldr d3, [\p, #16]
    fsub d0, d0, d2
    fsub d1, d1, d3
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    mov x9, #0x40d0000000000000     ; 16384.0
    fmov d1, x9
    fcmp d0, d1
.endm

; add_local(w0 cx, w1 cz, w2 category): counts one mob for every player near its chunk
Ladd_local:
    ldr x11, [x28, #C_PLAYERS]
    ldr w12, [x28, #C_NP]
    add x13, x28, #C_PCOUNTS
    add x13, x13, w2, uxtw #2
1:  cbz w12, 3f
    NEAR w0, w1, x11
    b.pl 2f
    ldr w9, [x13]
    add w9, w9, #1
    str w9, [x13]
2:  add x11, x11, #24
    add x13, x13, #32
    sub w12, w12, #1
    b 1b
3:  ret
; _spawn_test_global(w0 category) -> w0: SpawnState.canSpawnForCategoryGlobal
Lcan_global:
    add x9, x28, #C_COUNTS
    ldr w9, [x9, w0, uxtw #2]
    ADR x10, _spawn_limits
    ldrsw x10, [x10, w0, uxtw #2]
    ldr w11, [x28, #C_SPAWNABLE]
    mul x10, x10, x11
    mov x11, #289
    sdiv x10, x10, x11
    cmp x10, w9, sxtw
    cset w0, gt
    ret
; can_local(w0 cx, w1 cz, w2 category) -> w0: LocalMobCapCalculator.canSpawn
Lcan_local:
    ldr x11, [x28, #C_PLAYERS]
    ldr w12, [x28, #C_NP]
    add x13, x28, #C_PCOUNTS
    add x13, x13, w2, uxtw #2
    ADR x14, _spawn_limits
    ldr w14, [x14, w2, uxtw #2]
1:  cbz w12, 3f
    NEAR w0, w1, x11
    b.pl 2f
    ldr w9, [x13]
    cmp w9, w14
    b.lt 4f
2:  add x11, x11, #24
    add x13, x13, #32
    sub w12, w12, #1
    b 1b
3:  mov w0, #0
    ret
4:  mov w0, #1
    ret

; cost_of(x0 BT*, w1 type) -> x0 {type, charge, budget}* or 0
Lcost_of:
    ldr w9, [x0, #BT_NCOST]
    ldr x0, [x0, #BT_COSTS]
1:  cbz w9, 2f
    ldr w10, [x0]
    cmp w10, w1
    b.eq 3f
    add x0, x0, #24
    sub w9, w9, #1
    b 1b
2:  mov x0, #0
3:  ret
; add_charge(w0 x, w1 y, w2 z, d0 charge)
Ladd_charge:
    fcmp d0, #0.0
    b.eq 1f
    ldr w9, [x28, #C_NCHARGE]
    mov w10, #MAXCHARGES
    cmp w9, w10
    b.hs 1f
    ADR x10, Lcharges
    add x10, x10, x9, lsl #5
    stp w0, w1, [x10]
    str w2, [x10, #8]
    str d0, [x10, #16]
    add w9, w9, #1
    str w9, [x28, #C_NCHARGE]
1:  ret
; can_pay(x0 cost*, w1 x, w2 y, w3 z) -> w0: PotentialCalculator.getPotentialEnergyChange <= budget
Lcan_pay:
    ldp d6, d7, [x0, #8]            ; charge, budget
    movi d0, #0
    fcmp d6, #0.0
    b.eq 3f
    ADR x9, Lcharges
    ldr w10, [x28, #C_NCHARGE]
1:  cbz w10, 2f
    ldp w11, w12, [x9]
    ldr w13, [x9, #8]
    ldr d5, [x9, #16]
    sub w11, w11, w1
    sub w12, w12, w2
    sub w13, w13, w3
    scvtf d1, w11
    scvtf d2, w12
    scvtf d3, w13
    fmul d1, d1, d1
    fmul d2, d2, d2
    fmul d3, d3, d3
    fadd d1, d1, d2
    fadd d1, d1, d3
    mov x11, #0x7ff0000000000000
    fmov d4, x11
    fcmp d1, #0.0
    b.eq 4f
    fsqrt d1, d1
    fdiv d4, d5, d1
4:  fadd d0, d0, d4
    add x9, x9, #32
    sub w10, w10, #1
    b 1b
2:  fmul d0, d0, d6
3:  fcmp d0, d7
    cset w0, ls
    ret

; count_one(EN*, ctx): one entity of NaturalSpawner.createState
Lcount_one:
    ldr w9, [x0, #EN_FLAGS]
    MOV32 w10, EF2_REMOVED|EF2_PERSIST
    tst w9, w10
    b.ne 1f
    ldr w10, [x0, #EN_TYPE]
    cmp w10, #MAXTYPES
    b.hs 1f
    ADR x11, Lsp
    add x11, x11, x10, lsl #5
    ldrb w12, [x11, #SP_CAT]
    cmp w12, #7
    b.lo 2f
1:  ret
2:  stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    str x28, [sp, #48]
    ADR x28, Lctx
    mov w19, w10
    mov w20, w12
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    fcvtms w21, d0
    fcvtms w22, d2
    fcvtms w9, d1
    str x9, [sp, #-16]!
    ldr x0, [x28, #C_LVL]
    mov w1, w21
    mov w2, w22
    bl _lvl_loaded
    cbz w0, 9f
    mov w1, w21
    ldr w2, [sp]
    mov w3, w22
    bl Lbiome_at
    mov w1, w19
    bl Lcost_of
    cbz x0, 3f
    ldr d0, [x0, #8]
    mov w0, w21
    ldr w1, [sp]
    mov w2, w22
    bl Ladd_charge
3:  asr w0, w21, #4
    asr w1, w22, #4
    mov w2, w20
    bl Ladd_local
    add x9, x28, #C_COUNTS
    ldr w10, [x9, w20, uxtw #2]
    add w10, w10, #1
    str w10, [x9, w20, uxtw #2]
9:  add sp, sp, #16
    ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldr x28, [sp, #48]
    ldp x29, x30, [sp], #64
    ret

; ================================================================ one chunk
; list(w0 category, w1 x, w2 y, w3 z) -> x0 SW*, w1 count, w2 total weight (mobsAt)
Llist:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    stp w2, w3, [sp, #24]
    ADR x9, _spawn_structure_fn
    ldr x9, [x9]
    cbz x9, 3f
    mov w5, #0
    cbnz w0, 1f
    sub w2, w2, #1
    bl Lblk
    ubfx x5, x0, #SB_NBRICK, #1
1:  ADR x9, _spawn_structure_fn
    ldr x9, [x9]
    ldr x0, [x28, #C_LVL]
    ldp w1, w2, [sp, #16]
    ldp w3, w4, [sp, #24]
    blr x9
    cbz x0, 3f
    mov w2, #0
    mov x9, x0
    mov w10, w1
2:  cbz w10, 9f
    ldr w11, [x9, #SW_WEIGHT]
    add w2, w2, w11
    add x9, x9, #SW_SIZE
    sub w10, w10, #1
    b 2b
3:  ldr w1, [sp, #20]
    ldp w2, w3, [sp, #24]
    bl Lbiome_at
    ldr w9, [sp, #16]
    add x9, x0, w9, uxtw #4
    ldr x0, [x9]
    ldp w1, w2, [x9, #8]
9:  ldp x29, x30, [sp], #48
    ret
; pick(x0 SW*, w1 count, w2 total) -> x0 SW* or 0: WeightedList.getRandom
Lpick:
    cmp w2, #0
    b.le 3f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    mov w1, w2
    bl Lrint
    ldp x9, x1, [sp, #16]
    ldp x29, x30, [sp], #32
1:  cbz w1, 3f
    ldr w10, [x9, #SW_WEIGHT]
    subs w0, w0, w10
    b.mi 2f
    add x9, x9, #SW_SIZE
    sub w1, w1, #1
    b 1b
2:  mov x0, x9
    ret
3:  mov x0, #0
    ret
; sample(x0 SW*) -> w0 pack size: a constant draws nothing
Lsample:
    ldp w9, w10, [x0, #SW_MIN]
    ldr w11, [x0, #SW_CONST]
    cbz w11, 1f
    mov w0, w9
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w9, [sp, #16]
    subs w10, w10, w9
    csel w10, w10, wzr, hs
    add w1, w10, #1
    bl Lrint
    ldr w9, [sp, #16]
    add w0, w0, w9
    ldp x29, x30, [sp], #32
    ret

; nearest(d0 x, d1 y, d2 z) -> d0 squared distance to the nearest player, infinite without one
Lnearest:
    ldr x9, [x28, #C_PLAYERS]
    ldr w10, [x28, #C_NP]
    mov x11, #0x7ff0000000000000
    fmov d3, x11
1:  cbz w10, 2f
    ldp d4, d5, [x9]
    ldr d6, [x9, #16]
    fsub d4, d4, d0
    fsub d5, d5, d1
    fsub d6, d6, d2
    fmul d4, d4, d4
    fmul d5, d5, d5
    fmul d6, d6, d6
    fadd d4, d4, d5
    fadd d4, d4, d6
    fcmp d4, d3
    fcsel d3, d4, d3, mi
    add x9, x9, #24
    sub w10, w10, #1
    b 1b
2:  fmov d0, d3
    ret

; make(w0 type, d0 x, d1 y, d2 z, s3 yaw) -> x0 EN* or 0: creates and finalizes the mob (C_REASON)
Lmake:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x19, [sp, #16]
    str s3, [sp, #24]
    mov w1, w0
    ldr x0, [x28, #C_LVL]
    bl _ent_spawn
    mov x19, x0
    cbz x0, 1f
    ldr s3, [sp, #24]
    str s3, [x19, #EN_YAW]
    str s3, [x19, #EN_HEADYAW]
    str s3, [x19, #EN_BODYYAW]
    ADR x9, _spawn_finalize_fn
    ldr x9, [x9]
    ldr x1, [x28, #C_LVL]
    ldr w2, [x28, #C_REASON]
    ldr x3, [x28, #C_GROUP]
    blr x9
1:  mov x0, x19
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.globl _awater_alone
.weak_definition _awater_alone
_awater_alone:                      ; without animal_water.s
    mov w0, #0
    ret
.globl _rdr_keeps
.weak_definition _rdr_keeps
_rdr_keeps:                         ; without raiders.s
    mov w9, #0
    ret
.globl _hostile_keeps
.weak_definition _hostile_keeps
_hostile_keeps:                     ; without hostile.s
    mov w9, #0
    ret
.globl _veh_of
.weak_definition _veh_of
_veh_of:                            ; without vehicle.s
    mov w0, #0
    ret
.text
.p2align 2
; _spawn_finalize_any(EN*, LVL*, w2 reason, x3 the pack's 32 bytes or NULL): animal_land*.s's and
; animal_water*.s's species, passive.s's or hostile.s's (which knows no pack and leaves every other type alone)
FN _spawn_finalize_any                  ; what /summon, eggs and spawners call: whoever stands in the pointer hears of it too
    ADR x9, _spawn_finalize_fn
    ldr x9, [x9]
    br x9
Lfinalize_own:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp x2, x3, [sp, #32]
    ldr w0, [x0, #EN_TYPE]
    bl _animal_ops_of
    cbz x0, 2f
    ldr x9, [x0, #AO_FINALIZE]
    cbz x9, 2f
    ldp x0, x1, [sp, #16]
    ldp x2, x3, [sp, #32]
    ldp x29, x30, [sp], #48
    br x9
2:  ldr x0, [sp, #16]
    ldr w0, [x0, #EN_TYPE]
    bl _passive_owns
    mov w9, w0
    ldp x0, x1, [sp, #16]
    ldp x2, x3, [sp, #32]
    ldp x29, x30, [sp], #48
    cbnz w9, 1f
    b _hostile_finalize
1:  b _passive_finalize_g

; category_chunk(w0 category): NaturalSpawner.spawnCategoryForChunk in C_CX, C_CZ
Lcategory_chunk:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov w19, w0
    mov w1, #16
    bl Lrint
    ldr w9, [x28, #C_CX]
    add w20, w0, w9, lsl #4
    mov w1, #16
    bl Lrint
    ldr w9, [x28, #C_CZ]
    add w21, w0, w9, lsl #4
    ldr x0, [x28, #C_LVL]
    mov w1, w20
    mov w2, w21
    ADR x9, _spawn_surface_fn
    ldr x9, [x9]
    blr x9
    ldr w9, [x28, #C_MINY]
    sub w1, w0, w9
    add w1, w1, #1
    bl Lrint
    ldr w9, [x28, #C_MINY]
    add w22, w9, w0
    mov w1, w19
    mov w2, w20
    mov w3, w22
    mov w4, w21
    TRACE TR_START
    ldr w9, [x28, #C_MINY]
    cmp w22, w9
    b.le 1f                         ; only above the lowest block
    mov w0, w19
    mov w1, w20
    mov w2, w22
    mov w3, w21
    bl Lposition
1:  ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; position(w0 category, w1 x, w2 y, w3 z): NaturalSpawner.spawnCategoryForPosition: three groups that
; wander from the start, each of one kind of mob
.set PO_BOX, 0          ; f64[6]
.set PO_X0, 48
.set PO_Z0, 52
.set PO_CAT, 56
.set PO_GROUPS, 60
.set PO_LL, 64
.set PO_MAX, 68
.set PO_PX, 72          ; where the entry was picked
.set PO_PZ, 76
.set PO_CLUSTER, 80
.set PO_YAW, 84
.set PO_EN, 88          ; the mob just made
.set PO_SIZE, 96
Lposition:
    ENTER PO_SIZE
    mov w24, w1
    mov w25, w2
    mov w26, w3
    stp w1, w3, [sp, #PO_X0]
    mov w9, #3
    stp w0, w9, [sp, #PO_CAT]
    str wzr, [sp, #PO_CLUSTER]
    bl Lblk
    tbnz x0, #SB_COND, Lpo_done
Lpo_group:
    ldr w9, [sp, #PO_GROUPS]
    subs w9, w9, #1
    b.mi Lpo_done
    str w9, [sp, #PO_GROUPS]
    ldp w24, w26, [sp, #PO_X0]
    mov x19, #0                     ; the group's entry
    bl Lnew_group
    bl Lrfloat
    fmov s1, #4.0
    fmul s0, s0, s1
    fcvtps w0, s0
    stp wzr, w0, [sp, #PO_LL]
Lpo_try:
    ldp w9, w10, [sp, #PO_LL]
    cmp w9, w10
    b.ge Lpo_group
    add w9, w9, #1
    str w9, [sp, #PO_LL]
    mov w1, #6
    bl Lrint
    add w24, w24, w0
    mov w1, #6
    bl Lrint
    sub w24, w24, w0
    mov w1, #6
    bl Lrint
    add w26, w26, w0
    mov w1, #6
    bl Lrint
    sub w26, w26, w0
    mov w1, w24
    mov w2, w26
    TRACE TR_TRY
    ldr w9, [x28, #C_NP]
    cbz w9, Lpo_try                 ; nobody to be near
    fmov d3, #0.5
    scvtf d8, w24
    fadd d8, d8, d3
    scvtf d9, w25
    scvtf d10, w26
    fadd d10, d10, d3
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl Lnearest
    fmov d11, d0                    ; squared distance
    ; isRightDistanceToPlayerAndSpawnPoint
    mov x9, #0x4082000000000000     ; 576.0
    fmov d7, x9
    fcmp d11, d7
    b.ls Lpo_try
    ADR x9, _spawn_env
    ldr w10, [x9, #SE_HASSPAWN]
    ldr w11, [x28, #C_DIM]
    ldr w12, [x9, #SE_SPAWNDIM]
    cbz w10, 1f
    cmp w11, w12
    b.ne 1f
    ldp w10, w11, [x9, #SE_SPAWN]
    ldr w12, [x9, #SE_SPAWN+8]
    fmov d3, #0.5
    scvtf d0, w10
    fadd d0, d0, d3
    fsub d0, d0, d8
    scvtf d1, w11
    fadd d1, d1, d3
    fsub d1, d1, d9
    scvtf d2, w12
    fadd d2, d2, d3
    fsub d2, d2, d10
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fcmp d0, d7
    b.mi Lpo_try
1:  ldp w9, w10, [x28, #C_CX]
    cmp w9, w24, asr #4
    b.ne 2f
    cmp w10, w26, asr #4
    b.eq 3f
2:  ldr x0, [x28, #C_LVL]
    mov w1, w24
    mov w2, w26
    bl _lvl_loaded
    cbz w0, Lpo_try
3:  cbnz x19, Lpo_have
    ; the first good try of a group picks its mob
    ldr w9, [sp, #PO_CAT]
    cmp w9, #6
    b.ne 4f
    mov w0, #BB_FEWFISH
    bl Lbtag
    cbz w0, 4f
    bl Lrfloat
    MOV32 w9, 0x3f7ae148            ; 0.98
    fmov s1, w9
    fcmp s0, s1
    b.mi Lpo_group
4:  ldr w0, [sp, #PO_CAT]
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl Llist
    bl Lpick
    cbz x0, Lpo_group
    mov x19, x0
    bl Lsample
    str w0, [sp, #PO_MAX]
    stp w24, w26, [sp, #PO_PX]
    ldr w20, [x19, #SW_TYPE]
    ADR x27, Lsp
    add x27, x27, x20, lsl #5
Lpo_have:
    ; isValidSpawnPostitionForType
    ldrb w21, [x27, #SP_CAT]
    cmp w21, #7
    b.eq Lpo_try
    mov x9, #0x40d0000000000000     ; 128 squared
    mov x10, #0x40b0000000000000    ; 64 squared
    cmp w21, #6
    csel x9, x10, x9, eq
    fmov d12, x9                    ; the type's despawn distance
    cmp w21, #1                     ; creatures and misc spawn at any distance
    b.eq 1f
    ldr w9, [x27, #SP_FLAGS]
    tst w9, #SPF_FAR
    b.ne 1f
    fcmp d11, d12
    b.gt Lpo_try
1:  mov w1, w24
    mov w2, w25
    mov w3, w26
    bl Lplace
    cbz w0, Lpo_try
    ldp w9, w10, [sp, #PO_PX]
    cmp w9, w24
    b.ne 2f
    cmp w10, w26
    b.eq 5f
2:  ldr w0, [sp, #PO_CAT]           ; elsewhere the list must hold the same entry
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl Llist
3:  cbz w1, Lpo_try
    cmp x0, x19
    b.eq 5f
    ldp w9, w10, [x0, #SW_TYPE]
    ldp w11, w12, [x19, #SW_TYPE]
    cmp w9, w11
    ccmp w10, w12, #0, eq
    ldp w9, w10, [x0, #SW_MIN]
    ldp w11, w12, [x19, #SW_MIN]
    ccmp w9, w11, #0, eq
    ccmp w10, w12, #0, eq
    b.eq 5f
    add x0, x0, #SW_SIZE
    sub w1, w1, #1
    b 3b
5:  mov w0, w20
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl Lrules
    cbz w0, Lpo_try
    mov x0, sp
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    mov w1, #1
    bl Lbox
    mov x0, sp
    bl Lcollides
    cbnz w0, Lpo_try
    mov x0, sp
    MOV32 w1, SPF_SHULKER
    bl Lsolid
    cbnz w0, Lpo_try
    ; the spawn cost
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl Lbiome_at
    mov w1, w20
    bl Lcost_of
    mov x22, x0
    cbz x0, 55f
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl Lcan_pay
    mov w23, w0
    b 56f
55: mov w23, #1
56: mov w1, w20
    mov w2, w24
    mov w3, w25
    mov w4, w26
    mov w5, w23
    TRACE TR_TEST
    cbz w23, Lpo_try
6:  bl Lrfloat
    mov w9, #0x43b40000             ; 360.0
    fmov s1, w9
    fmul s0, s0, s1
    str s0, [sp, #PO_YAW]
    fcmp d11, d12
    b.le 7f
    ldr w9, [x27, #SP_FLAGS]        ; would despawn at once
    tst w9, #SPF_STAYS
    b.eq Lpo_try
7:  bl Lwalk
    cbz w0, Lpo_try
    mov x0, sp
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    mov w1, #0
    bl Lbox
    mov x0, sp
    mov w1, #1
    bl Lroom
    cbz w0, Lpo_try
    mov w0, w20
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    ldr s3, [sp, #PO_YAW]
    bl Lmake
    cbz x0, Lpo_try
    str x0, [sp, #PO_EN]
    mov w1, w20
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    ldr s3, [sp, #PO_YAW]
    TRACE TR_SPAWN
    ; SpawnState.afterSpawn
    cbz x22, 8f
    ldr d0, [x22, #8]
    mov w0, w24
    mov w1, w25
    mov w2, w26
    bl Ladd_charge
8:  add x9, x28, #C_COUNTS
    ldr w10, [x9, w21, uxtw #2]
    add w10, w10, #1
    str w10, [x9, w21, uxtw #2]
    asr w0, w24, #4
    asr w1, w26, #4
    mov w2, w21
    bl Ladd_local
    ADR x9, _spawn_total
    ldr x10, [x9]
    add x10, x10, #1
    str x10, [x9]
    ldr w9, [sp, #PO_CLUSTER]
    add w9, w9, #1
    str w9, [sp, #PO_CLUSTER]
    ldrb w10, [x27, #SP_CLUSTER]
    cmp w9, w10
    b.hs Lpo_done
    ldr x0, [sp, #PO_EN]
    bl _awater_alone                ; TropicalFish.isMaxGroupSizeReached: a loner ends its group
    cbz w0, Lpo_try
    b Lpo_group
Lpo_done:
    str xzr, [x28, #C_GROUP]
    LEAVE
; new_group(): a pack begins, its shared 32 bytes are 0
Lnew_group:
    add x9, x28, #C_GDATA
    str x9, [x28, #C_GROUP]
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    ret
.zerofill __DATA,__common,_spawn_total,8,3
.globl _spawn_total                     ; u64 mobs spawned naturally since the start

; ================================================================ the chunk tracker
; FixedPlayerDistanceChunkTracker over DynamicGraphMinFixedPoint and LeveledPriorityQueue
; (mobs/spawn_chunk_order.rs): which chunks spawn, in the order vanilla's hash map lists them.
; x27 = SV*. Keys are ChunkPos.pack: x in the low half, z in the high half.
.set TN_KEY, 0
.set TN_LEVEL, 8        ; u8
.set TN_COMP, 9         ; u8 computed level, 255 = none
.set TN_USED, 10        ; u8
.set TN_PLAYERS, 12     ; u32
.set TN_SIZE, 16
.set T_LEVELS, 10
.set T_MAXDIST, 8

.macro PACK d, x, z                 ; w registers x and z -> x register d
    mov w\d, w\x
    orr x\d, x\d, x\z, lsl #32
.endm
; x0 = INVALID key
.macro INVALID r
    MOV32 \r, 1875066
    orr \r, \r, \r, lsl #32
.endm

; find(x0 key) -> x0 TN*, made when it is new. Valid until the next call.
Ltn:
    ldp w9, w10, [x27, #SV_TMN]
    lsl w11, w10, #1
    cmp w11, w9
    b.hs Ltn_grow
1:  ldr x12, [x27, #SV_TM]
    MOV64 x11, 0x9e3779b97f4a7c15
    mul x11, x0, x11
    lsr x11, x11, #32
    sub w13, w9, #1
2:  and w11, w11, w13
    add x14, x12, w11, uxtw #4
    ldrb w15, [x14, #TN_USED]
    cbz w15, 3f
    ldr x15, [x14]
    cmp x15, x0
    b.eq 4f
    add w11, w11, #1
    b 2b
3:  str x0, [x14]
    mov w15, #T_LEVELS
    strb w15, [x14, #TN_LEVEL]
    mov w15, #255
    strb w15, [x14, #TN_COMP]
    mov w15, #1
    strb w15, [x14, #TN_USED]
    str wzr, [x14, #TN_PLAYERS]
    add w10, w10, #1
    str w10, [x27, #SV_TMC]
4:  mov x0, x14
    ret
; Doubles the table, or keeps its size when most nodes are back at their defaults
Ltn_grow:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    str x0, [sp, #48]
    ldr x19, [x27, #SV_TM]
    ldr w20, [x27, #SV_TMN]
    mov w9, #0                      ; nodes that matter
    mov w10, #0
1:  cmp w10, w20
    b.hs 2f
    add x11, x19, w10, uxtw #4
    add w10, w10, #1
    bl Ltn_live
    add w9, w9, w12
    b 1b
2:  mov w21, #1024
3:  cmp w21, w9, lsl #2
    b.hi 4f
    lsl w21, w21, #1
    b 3b
4:  mov w0, w21
    mov w1, #TN_SIZE
    bl _calloc
    str x0, [x27, #SV_TM]
    stp w21, wzr, [x27, #SV_TMN]
    mov w22, #0
5:  cmp w22, w20
    b.hs 6f
    add x11, x19, w22, uxtw #4
    add w22, w22, #1
    bl Ltn_live
    cbz w12, 5b
    ldr x21, [x11, #8]
    ldr x0, [x11]
    bl Ltn
    str x21, [x0, #8]
    b 5b
6:  mov x0, x19
    bl _free
    ldr x0, [sp, #48]
    ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #64
    b Ltn
; live(x11 TN*) -> w12 1 = not at its defaults. Uses w13 only.
Ltn_live:
    mov w12, #0
    ldrb w13, [x11, #TN_USED]
    cbz w13, 1f
    ldrb w13, [x11, #TN_LEVEL]
    cmp w13, #T_LEVELS
    cset w12, ne
    ldrb w13, [x11, #TN_COMP]
    cmp w13, #255
    csinc w12, w12, wzr, eq
    ldr w13, [x11, #TN_PLAYERS]
    cmp w13, #0
    csinc w12, w12, wzr, eq
1:  ret

; ---- LeveledPriorityQueue: insertion ordered sets, one per level
; enqueue(x0 key, w1 level)
Lq_add:
    add x9, x27, #SV_Q
    add x9, x9, w1, uxtw #4
    ldr x10, [x9]
    ldp w11, w12, [x9, #8]
    mov w13, w11
1:  cbz w13, 2f
    sub w13, w13, #1
    ldr x14, [x10, w13, uxtw #3]
    cmp x14, x0
    b.ne 1b
    b 4f
2:  cmp w11, w12
    b.lo 3f
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x9, [sp, #16]
    str w1, [sp, #32]
    lsl w1, w12, #1
    cmp w1, #64
    mov w2, #64
    csel w1, w1, w2, hi
    str w1, [x9, #12]
    lsl x1, x1, #3
    mov x0, x10
    bl _realloc
    mov x10, x0
    ldp x0, x9, [sp, #16]
    ldr w1, [sp, #32]
    ldp x29, x30, [sp], #48
    str x10, [x9]
    ldr w11, [x9, #8]
3:  str x0, [x10, w11, uxtw #3]
    add w11, w11, #1
    str w11, [x9, #8]
4:  ldr w9, [x27, #SV_FIRST]
    cmp w1, w9
    b.hs 5f
    str w1, [x27, #SV_FIRST]
5:  ret
; dequeue(x0 key, w1 level, w2 upper)
Lq_del:
    add x9, x27, #SV_Q
    add x9, x9, w1, uxtw #4
    ldr x10, [x9]
    ldr w11, [x9, #8]
    mov w12, #0
1:  cmp w12, w11
    b.hs 3f
    ldr x13, [x10, w12, uxtw #3]
    add w12, w12, #1
    cmp x13, x0
    b.ne 1b
2:  cmp w12, w11                    ; close the gap
    b.hs 22f
    ldr x13, [x10, w12, uxtw #3]
    sub w14, w12, #1
    str x13, [x10, w14, uxtw #3]
    add w12, w12, #1
    b 2b
22: sub w11, w11, #1
    str w11, [x9, #8]
3:  cbnz w11, 4f
    ldr w9, [x27, #SV_FIRST]
    cmp w9, w1
    b.eq Lq_first
4:  ret
; checkFirstQueuedLevel(w2 upper)
Lq_first:
    ldr w9, [x27, #SV_FIRST]
    str w2, [x27, #SV_FIRST]
1:  add w9, w9, #1
    cmp w9, w2
    b.hs 2f
    add x10, x27, #SV_Q
    add x10, x10, w9, uxtw #4
    ldr w10, [x10, #8]
    cbz w10, 1b
    str w9, [x27, #SV_FIRST]
2:  ret

; ---- Long2ByteOpenHashMap's slots (horizon-client-core/src/fastutil_order.rs)
; slot(x0 key, x10 slots, w13 mask) -> w11 its first slot. Uses x12.
.macro OSLOT
    MOV64 x11, 0x9e3779b97f4a7c15
    mul x11, x0, x11
    eor x11, x11, x11, lsr #32
    eor x11, x11, x11, lsr #16
    and w11, w11, w13
.endm
; max_fill(w0 n) -> w0 min(ceil(n * 0.75), n - 1)
Lo_fill:
    add w9, w0, w0, lsl #1
    add w9, w9, #3
    lsr w9, w9, #2
    sub w0, w0, #1
    cmp w9, w0
    csel w0, w9, w0, lo
    ret
; insert(x0 key)
Lo_put:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cbnz x0, 1f
    ldr w9, [x27, #SV_ONULL]
    cbnz w9, 9f
    mov w9, #1
    str w9, [x27, #SV_ONULL]
    b 4f
1:  ldr x10, [x27, #SV_OK]
    ldr w13, [x27, #SV_ON]
    sub w13, w13, #1
    OSLOT
2:  ldr x12, [x10, w11, uxtw #3]
    cbz x12, 3f
    cmp x12, x0
    b.eq 9f
    add w11, w11, #1
    and w11, w11, w13
    b 2b
3:  str x0, [x10, w11, uxtw #3]
4:  ldr w0, [x27, #SV_ON]
    bl Lo_fill
    ldr w10, [x27, #SV_OSIZE]
    add w11, w10, #1
    str w11, [x27, #SV_OSIZE]
    cmp w10, w0
    b.lo 9f
    ; arraySize(size + 1, 0.75): the next power of two of ceil((size + 1) / 0.75)
    add w0, w11, #1
    lsl w0, w0, #2
    add w0, w0, #2
    mov w9, #3
    udiv w0, w0, w9
    mov w9, #2
5:  cmp w9, w0
    b.hs 6f
    lsl w9, w9, #1
    b 5b
6:  mov w0, w9
    bl Lo_rehash
9:  ldp x29, x30, [sp], #16
    ret
; rehash(w0 new n): the old keys go in from the last slot down
Lo_rehash:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str w0, [sp, #32]
    mov w1, #8
    bl _calloc
    mov x10, x0
    ldr x19, [x27, #SV_OK]
    ldr w20, [x27, #SV_ON]
    str x10, [x27, #SV_OK]
    ldr w13, [sp, #32]
    str w13, [x27, #SV_ON]
    sub w13, w13, #1
1:  cbz w20, 3f
    sub w20, w20, #1
    ldr x0, [x19, w20, uxtw #3]
    cbz x0, 1b
    OSLOT
2:  ldr x12, [x10, w11, uxtw #3]
    cbz x12, 22f
    add w11, w11, #1
    and w11, w11, w13
    b 2b
22: str x0, [x10, w11, uxtw #3]
    b 1b
3:  mov x0, x19
    bl _free
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
; remove(x0 key)
Lo_del:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cbnz x0, 1f
    ldr w9, [x27, #SV_ONULL]
    cbz w9, 9f
    str wzr, [x27, #SV_ONULL]
    b 7f
1:  ldr x10, [x27, #SV_OK]
    ldr w13, [x27, #SV_ON]
    sub w13, w13, #1
    OSLOT
2:  ldr x12, [x10, w11, uxtw #3]
    cbz x12, 9f
    cmp x12, x0
    b.eq 3f
    add w11, w11, #1
    and w11, w11, w13
    b 2b
3:  mov w15, w11                    ; shiftKeys: w14 = last, w15 = pos
33: mov w14, w15
4:  add w15, w15, #1
    and w15, w15, w13
    ldr x0, [x10, w15, uxtw #3]
    cbz x0, 6f
    OSLOT                           ; w11 = its own slot
    cmp w14, w15
    b.hi 5f
    cmp w14, w11                    ; last <= pos: last >= slot || slot > pos
    b.hs 55f
    cmp w11, w15
    b.hi 55f
    b 4b
5:  cmp w14, w11                    ; else last >= slot && slot > pos
    b.lo 4b
    cmp w11, w15
    b.ls 4b
55: str x0, [x10, w14, uxtw #3]
    b 33b
6:  str xzr, [x10, w14, uxtw #3]
7:  ldr w9, [x27, #SV_OSIZE]
    sub w9, w9, #1
    str w9, [x27, #SV_OSIZE]
    ldr w0, [x27, #SV_ON]
    cmp w0, #32
    b.ls 9f
    mov w10, w9
    bl Lo_fill
    cmp w10, w0, lsr #2
    b.hs 9f
    ldr w0, [x27, #SV_ON]
    lsr w0, w0, #1
    bl Lo_rehash
9:  ldp x29, x30, [sp], #16
    ret

; ---- DynamicGraphMinFixedPoint
; level_of(x0 key) -> w0
Lt_level:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Ltn
    ldrb w0, [x0, #TN_LEVEL]
    ldp x29, x30, [sp], #16
    ret
; set_level(x0 key, w1 level)
Lt_set:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    str w1, [sp, #24]
    bl Ltn
    ldr w1, [sp, #24]
    mov w9, #T_LEVELS
    cmp w1, #T_MAXDIST
    csel w9, w9, w1, hi
    strb w9, [x0, #TN_LEVEL]
    ldr x0, [sp, #16]
    b.hi 1f
    bl Lo_put
    b 2f
1:  bl Lo_del
2:  ldp x29, x30, [sp], #32
    ret
; from_neighbor(x0 from, x1 to, w2 level of from) -> w0
Lt_cost:
    INVALID x9
    cmp x0, x9
    b.eq 1f
    add w0, w2, #1
    ret
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x1
    bl Ltn
    ldr w9, [x0, #TN_PLAYERS]
    mov w10, #0x7fffffff
    cmp w9, #0
    csel w0, wzr, w10, ne
    ldp x29, x30, [sp], #16
    ret
; computed(x0 node, x1 known parent, w2 known level) -> w0 the least level of its neighbours
Lt_computed:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, #-1                    ; dx
1:  mov w23, #-1                    ; dz
2:  add w9, w19, w22
    lsr x10, x19, #32
    add w10, w10, w23
    PACK 24, 9, 10
    cmp x24, x19
    b.ne 3f
    INVALID x24
3:  cmp x24, x20
    b.eq 4f
    mov w2, #0
    cmp x24, x19
    INVALID x9
    cmp x24, x9
    b.eq 33f
    mov x0, x24
    bl Lt_level
    mov w2, w0
33: mov x0, x24
    mov x1, x19
    bl Lt_cost
    cmp w0, w21
    csel w21, w0, w21, lt
    cbz w21, 5f
4:  add w23, w23, #1
    cmp w23, #1
    b.le 2b
    add w22, w22, #1
    cmp w22, #1
    b.le 1b
5:  mov w0, w21
    LEAVE
; clamp w register to 0..9
.macro CL9 r
    cmp \r, #0
    csel \r, \r, wzr, gt
    mov w16, #9
    cmp \r, w16
    csel \r, \r, w16, lt
.endm
; edge(x0 from, x1 to, w2 new level, w3 level of to, w4 its computed level or 255, w5 decrease): checkEdge
Lt_edge:
    INVALID x9
    cmp x1, x9
    b.ne 1f
    ret
1:  ENTER
    mov x19, x1
    mov w20, w2
    mov w21, w3
    mov w22, w4
    CL9 w20
    CL9 w21
    mov w23, #0                     ; was consistent
    cmp w22, #255
    b.ne 2f
    mov w23, #1
    mov w22, w21
2:  cbz w5, 3f
    cmp w22, w20
    csel w24, w22, w20, lt
    b 4f
3:  mov x1, x0
    mov x0, x19
    mov w2, w20
    bl Lt_computed
    mov w24, w0
    CL9 w24
4:  cmp w21, w22
    csel w25, w21, w22, lt          ; old priority
    cmp w21, w24
    b.eq 6f
    csel w26, w21, w24, lt          ; new priority
    cmp w25, w26
    b.eq 5f
    cbnz w23, 5f
    mov x0, x19
    mov w1, w25
    mov w2, w26
    bl Lq_del
5:  mov x0, x19
    mov w1, w26
    bl Lq_add
    mov x0, x19
    bl Ltn
    strb w24, [x0, #TN_COMP]
    LEAVE
6:  cbnz w23, 7f
    mov x0, x19
    mov w1, w25
    mov w2, #T_LEVELS
    bl Lq_del
    mov x0, x19
    bl Ltn
    mov w9, #255
    strb w9, [x0, #TN_COMP]
7:  LEAVE
; update(x0 node, w1 level, w2 decrease): checkEdge from the source
Lt_update:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x0, [sp, #16]
    stp w1, w2, [sp, #24]
    bl Ltn
    ldrb w3, [x0, #TN_LEVEL]
    ldrb w4, [x0, #TN_COMP]
    INVALID x0
    ldr x1, [sp, #16]
    ldp w2, w5, [sp, #24]
    bl Lt_edge
    ldp x29, x30, [sp], #48
    ret
; neighbor(x0 from, x1 to, w2 level of from, w3 decrease): checkNeighbor
Lt_neighbor:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w3
    bl Lt_cost
    mov w22, w0
    CL9 w22                         ; level from the neighbour
    mov x0, x20
    bl Ltn
    ldrb w3, [x0, #TN_LEVEL]
    ldrb w4, [x0, #TN_COMP]
    mov x0, x19
    mov x1, x20
    cbz w21, 1f
    mov w2, w22
    mov w5, #1
    bl Lt_edge
    LEAVE
1:  mov w23, w4                     ; its old computed level
    cmp w4, #255
    b.ne 2f
    mov w23, w3
    CL9 w23
    mov w3, w23
2:  cmp w22, w23
    b.ne 3f
    mov w2, #9
    mov w5, #0
    bl Lt_edge
3:  LEAVE
; after(x0 node, w1 level, w2 decrease): checkNeighborsAfterUpdate
Lt_after:
    cbz w2, 1f
    cmp w1, #T_MAXDIST
    b.lt 1f
    ret
1:  ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, #-1
2:  mov w23, #-1
3:  add w9, w19, w22
    lsr x10, x19, #32
    add w10, w10, w23
    PACK 24, 9, 10
    cmp x24, x19
    b.eq 4f
    mov x0, x19
    mov x1, x24
    mov w2, w20
    mov w3, w21
    bl Lt_neighbor
4:  add w23, w23, #1
    cmp w23, #1
    b.le 3b
    add w22, w22, #1
    cmp w22, #1
    b.le 2b
    LEAVE
; run(): runUpdates until the queue is empty
Lt_run:
    ENTER
1:  ldr w9, [x27, #SV_FIRST]
    cmp w9, #T_LEVELS
    b.hs 9f
    ; removeFirstLong
    add x10, x27, #SV_Q
    add x10, x10, w9, uxtw #4
    ldr x11, [x10]
    ldr x19, [x11]
    mov x0, x19
    mov w1, w9
    mov w2, #T_LEVELS
    bl Lq_del
    mov x0, x19
    bl Ltn
    ldrb w20, [x0, #TN_LEVEL]
    ldrb w21, [x0, #TN_COMP]
    mov w9, #255
    strb w9, [x0, #TN_COMP]
    CL9 w20
    cmp w21, w20
    b.eq 1b
    b.hi 2f
    mov x0, x19
    mov w1, w21
    bl Lt_set
    mov x0, x19
    mov w1, w21
    mov w2, #1
    bl Lt_after
    b 1b
2:  mov x0, x19
    mov w1, #9
    bl Lt_set
    cmp w21, #9
    b.eq 3f
    mov w9, #9
    cmp w21, w9
    csel w1, w21, w9, lo
    mov x0, x19
    bl Lq_add
    mov x0, x19
    bl Ltn
    strb w21, [x0, #TN_COMP]
3:  mov x0, x19
    mov w1, w20
    mov w2, #0
    bl Lt_after
    b 1b
9:  LEAVE

; held(x0 chunk key, w1 +1 or -1): addPlayer and removePlayer of the tracker
Lt_held:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    str w1, [sp, #24]
    bl Ltn
    ldr w1, [sp, #24]
    ldr w9, [x0, #TN_PLAYERS]
    add w9, w9, w1
    str w9, [x0, #TN_PLAYERS]
    ldr x0, [sp, #16]
    tbnz w1, #31, 1f
    mov w1, #0
    mov w2, #1
    bl Lt_update
    b 2f
1:  cbnz w9, 2f
    mov w1, #0x7fffffff
    mov w2, #0
    bl Lt_update
2:  ldp x29, x30, [sp], #32
    ret

; t_place(x22 slot, w23-w25 section): a player joins or moves (SpawnChunkTracker::place)
Lt_place:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w9, [x22, #12]
    cbz w9, 2f
    ldp w9, w10, [x22]
    ldr w11, [x22, #8]
    cmp w9, w23
    ccmp w10, w24, #0, eq
    ccmp w11, w25, #0, eq
    b.eq 3f
    PACK 0, 9, 11
    mov w1, #-1
    bl Lt_held
2:  stp w23, w24, [x22]
    mov w9, #1
    stp w25, w9, [x22, #8]
    PACK 0, 23, 25
    mov w1, #1
    bl Lt_held
3:  ldp x29, x30, [sp], #16
    ret
; t_leave(x22 slot): the player there is gone
Lt_leave:
    ldr w9, [x22, #12]
    cbz w9, 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    str wzr, [x22, #12]
    ldr w9, [x22]
    ldr w11, [x22, #8]
    PACK 0, 9, 11
    mov w1, #-1
    bl Lt_held
    ldp x29, x30, [sp], #16
1:  ret

; track(): the players of C_PLAYERS and their sections (SpawnChunkOrder::update). A player is known by
; the place in the array.
Ltrack:
    ENTER
    ldr x19, [x28, #C_PLAYERS]
    ldr w20, [x28, #C_NP]
    mov w21, #0
    add x22, x27, #SV_SRC
1:  cmp w21, w20
    b.hs 4f
    ldp d0, d1, [x19]
    ldr d2, [x19, #16]
    add x19, x19, #24
    fcvtms w23, d0
    asr w23, w23, #4
    fcvtms w24, d1
    asr w24, w24, #4
    fcvtms w25, d2
    asr w25, w25, #4
    bl Lt_place
3:  add x22, x22, #16
    add w21, w21, #1
    b 1b
4:  ; those who left
    cmp w21, #MAXPLAYERS
    b.hs 6f
    bl Lt_leave
5:  add x22, x22, #16
    add w21, w21, #1
    b 4b
6:  bl Lt_run
    LEAVE

; ================================================================ inhabited time
; ihslot(x27 SV*, x0 key) -> x0 {key, ticks + 1}*, the free slot when it is new
Lih:
    ldr w9, [x27, #SV_IHN]
    cbz w9, 2f
    ldr x10, [x27, #SV_IH]
    MOV64 x11, 0x9e3779b97f4a7c15
    mul x11, x0, x11
    lsr x11, x11, #32
    sub w9, w9, #1
1:  and w11, w11, w9
    add x12, x10, w11, uxtw #4
    ldp x13, x14, [x12]
    cbz x14, 3f
    cmp x13, x0
    b.eq 3f
    add w11, w11, #1
    b 1b
2:  mov x12, #0
3:  mov x0, x12
    ret
; ihput(x27 SV*, x0 key, x1 ticks)
Lihput:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0
    mov x20, x1
    ldp w9, w10, [x27, #SV_IHN]
    cmp w9, w10, lsl #1
    b.hi 4f
    ; grow
    ldr x21, [x27, #SV_IH]
    mov w22, w9
    lsl w9, w9, #1
    cmp w9, #1024
    mov w10, #1024
    csel w0, w9, w10, hi
    str w0, [x27, #SV_IHN]
    mov w1, #16
    bl _calloc
    str x0, [x27, #SV_IH]
1:  cbz w22, 3f
    sub w22, w22, #1
    add x9, x21, w22, uxtw #4
    ldr x10, [x9, #8]
    cbz x10, 1b
    str x9, [sp, #48]
    ldr x0, [x9]
    bl Lih
    ldr x9, [sp, #48]
    ldp x9, x10, [x9]
    stp x9, x10, [x0]
    b 1b
3:  mov x0, x21
    bl _free
4:  mov x0, x19
    bl Lih
    ldr x9, [x0, #8]
    cbnz x9, 5f
    ldr w9, [x27, #SV_IHC]
    add w9, w9, #1
    str w9, [x27, #SV_IHC]
5:  add x9, x20, #1
    stp x19, x9, [x0]
    ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #64
    ret
; sv(x0 LVL*) -> x0 SV*
Lsv_of:
    ldr w9, [x0, #LVL_DIM]
    and w9, w9, #3
    ADR x0, Lsv
    mov w10, #SV_SIZE
    umaddl x0, w9, w10, x0
    ret
; _spawn_inhabited(LVL*, w1 cx, w2 cz) -> x0 ticks players have been near the chunk (save: InhabitedTime)
FN _spawn_inhabited
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x27, [sp, #16]
    bl Lsv_of
    mov x27, x0
    PACK 0, 1, 2
    bl Lih
    cbz x0, 1f
    ldr x0, [x0, #8]
    cbz x0, 1f
    sub x0, x0, #1
1:  ldr x27, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; _spawn_set_inhabited(LVL*, w1 cx, w2 cz, x3 ticks): after a chunk is loaded
FN _spawn_set_inhabited
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x27, [sp, #16]
    bl Lsv_of
    mov x27, x0
    PACK 0, 1, 2
    mov x1, x3
    bl Lihput
    ldr x27, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; _spawn_reset(void): another world is opened. Forgets trackers, inhabited times and countdowns.
FN _spawn_reset
    ENTER
    ADR x19, Lsv
    mov w20, #4
1:  ldr x0, [x19, #SV_TM]
    bl _free
    ldr x0, [x19, #SV_OK]
    bl _free
    ldr x0, [x19, #SV_IH]
    bl _free
    add x21, x19, #SV_Q
    mov w22, #T_LEVELS
2:  ldr x0, [x21], #16
    bl _free
    subs w22, w22, #1
    b.ne 2b
    mov x0, x19
    mov w1, #0
    MOV32 w2, SV_SIZE
    bl _memset
    MOV32 w9, SV_SIZE
    add x19, x19, x9
    subs w20, w20, #1
    b.ne 1b
    LEAVE

; ================================================================ difficulty
; _spawn_moon_phase(x0 clock) -> w0 0..7
FN _spawn_moon_phase
    mov x9, #24000
    sdiv x10, x0, x9
    msub x11, x10, x9, x0
    cmp x11, #0
    csetm x11, lt
    add x10, x10, x11
    and w0, w10, #7
    ret
; moon(x0 clock) -> s0 brightness
Lmoon:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _spawn_moon_phase
    adr x9, 1f
    ldr s0, [x9, w0, uxtw #2]
    ldp x29, x30, [sp], #16
    ret
1:  .float 1.0, 0.75, 0.5, 0.25, 0.0, 0.25, 0.5, 0.75

; _spawn_difficulty_of(w0 base 0..3, x1 clock, x2 inhabited, s0 moon) -> s0 effective difficulty
; (DifficultyInstance.calculateDifficulty; horizon-gameplay difficulty)
FN _spawn_difficulty_of
    movi d4, #0
    cbz w0, 9f
    scvtf s1, x1
    MOV32 w9, 0x478ca000            ; 72000
    fmov s2, w9
    fsub s1, s1, s2
    MOV32 w9, 0x49afc800            ; 1440000
    fmov s2, w9
    fdiv s1, s1, s2
    fmov s3, #1.0
    fmaxnm s1, s1, s4
    fminnm s1, s1, s3
    fmov s2, #0.25
    fmul s1, s1, s2                 ; global
    scvtf s5, x2
    MOV32 w9, 0x4a5bba00            ; 3600000
    fmov s6, w9
    fdiv s5, s5, s6
    fmaxnm s5, s5, s4
    fminnm s5, s5, s3
    fmov s6, #0.75
    cmp w0, #3
    fcsel s6, s3, s6, eq
    fmul s5, s5, s6
    fmul s0, s0, s2
    fmaxnm s0, s0, s4
    fminnm s0, s0, s1
    fadd s5, s5, s0                 ; local
    cmp w0, #1
    b.ne 1f
    fmov s6, #0.5
    fmul s5, s5, s6
1:  fmov s6, #0.75
    fadd s6, s6, s1
    fadd s6, s6, s5
    scvtf s0, w0
    fmul s0, s0, s6
    ret
9:  fmov s0, s4
    ret
; _spawn_difficulty(LVL*, w1 x, w2 y, w3 z) -> s0 effective difficulty at a block (getCurrentDifficultyAt)
FN _spawn_difficulty
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    asr w1, w1, #4
    asr w2, w3, #4
    bl _spawn_inhabited
    mov x20, x0
    fmov s0, #1.0                   ; no moon outside the overworld: phase 0
    ldr w9, [x19, #LVL_DIM]
    cbnz w9, 1f
    ldr x0, [x19, #LVL_DAYTIME]
    bl Lmoon
1:  ldr w0, [x19, #LVL_DIFFICULTY]
    ldr x1, [x19, #LVL_DAYTIME]
    mov x2, x20
    bl _spawn_difficulty_of
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
; _spawn_special(s0 effective) -> s0 0..1: getSpecialMultiplier
FN _spawn_special
    fmov s1, #2.0
    fcmp s0, s1
    b.mi 1f
    fmov s2, #4.0
    fcmp s0, s2
    b.gt 2f
    fsub s0, s0, s1
    fdiv s0, s0, s1
    ret
1:  movi d0, #0
    ret
2:  fmov s0, #1.0
    ret

; ================================================================ the tick
; _spawn_setup(LVL*, const double *players, w2 n) -> x0 C*: fills the context the checks read
FN _spawn_setup
    ENTER
    ADR x28, Lctx
    mov x19, x0
    str x0, [x28, #C_LVL]
    add x9, x0, #LVL_RNG
    str x9, [x28, #C_RNG]
    str wzr, [x28, #C_RKIND]
    str wzr, [x28, #C_REASON]
    mov w9, #MAXPLAYERS
    cmp w2, w9
    csel w2, w2, w9, lo
    str x1, [x28, #C_PLAYERS]
    str w2, [x28, #C_NP]
    str wzr, [x28, #C_NCHARGE]
    str xzr, [x28, #C_CX]
    str xzr, [x28, #C_GROUP]
    bl Lsv_of
    str x0, [x28, #C_SV]
    ldp w9, w10, [x19, #LVL_MINY]
    add w10, w9, w10
    stp w9, w10, [x28, #C_MINY]
    ldr w9, [x19, #LVL_DIFFICULTY]
    str w9, [x28, #C_DIFF]
    ldr w20, [x19, #LVL_DIM]
    str w20, [x28, #C_DIM]
    ADR x21, _spawn_env
    cmp w20, #2
    mov w10, #2
    csel w9, w20, w10, lo
    add x10, x21, #SE_SEA
    ldr w9, [x10, w9, uxtw #2]
    str w9, [x28, #C_SEA]
    ; ambient light 0, 0.1, 0.25
    mov w9, #0
    MOV32 w10, 0x3dcccccd
    cmp w20, #1
    csel w9, w10, w9, eq
    mov w10, #0x3e800000
    csel w9, w10, w9, hi
    str w9, [x28, #C_AMBIENT]
    ; Level.isThundering: thunder * rain > 0.9 under an open sky
    ldp s0, s1, [x19, #LVL_RAIN]
    fmul s0, s1, s0
    MOV32 w9, 0x3f666666
    fmov s1, w9
    fcmp s0, s1
    cset w9, gt
    ldr w10, [x19, #LVL_FLAGS]
    and w10, w10, #3
    cmp w10, #1
    csel w9, w9, wzr, eq
    str w9, [x28, #C_THUNDER]
    ldr w9, [x21, #SE_DARKEN]
    tbz w9, #31, 2f
    mov w9, #0                      ; not told: night from 13000 to 22999. An approximation.
    cbnz w20, 2f
    ldr x10, [x19, #LVL_DAYTIME]
    mov x11, #24000
    sdiv x12, x10, x11
    msub x10, x12, x11, x10
    mov x11, #13000
    sub x10, x10, x11
    mov x11, #10000
    cmp x10, x11
    mov w10, #11
    csel w9, w10, wzr, lo
2:  str w9, [x28, #C_DARKEN]
    str wzr, [x28, #C_SLIME]
    cbnz w20, 3f
    ldr x0, [x19, #LVL_DAYTIME]
    bl Lmoon
    fmov s1, #0.5
    fmul s0, s1, s0
    str s0, [x28, #C_SLIME]
3:  mov x0, x28
    LEAVE

; _spawn_count(void): counts the level's mobs for the caps (createState). After _spawn_setup.
FN _spawn_count
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, Lctx
    str wzr, [x9, #C_NCHARGE]
    add x0, x9, #C_COUNTS
    mov w1, #0
    mov w2, #32+MAXPLAYERS*32
    bl _memset
    ADR x9, Lctx
    ldr x0, [x9, #C_LVL]
    adr x1, Lcount_one
    mov x2, #0
    bl _ent_each
    ldp x29, x30, [sp], #16
    ret

; ready() -> x28 C*, x27 SV* with a tracker
Lt_ready:
    ADR x28, Lctx
    ldr x27, [x28, #C_SV]
    ldr w9, [x27, #SV_ON]
    cbnz w9, 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, #32
    str w0, [x27, #SV_ON]
    mov w1, #8
    bl _calloc
    str x0, [x27, #SV_OK]
    mov w9, #T_LEVELS
    str w9, [x27, #SV_FIRST]
    ldp x29, x30, [sp], #16
1:  ret
; _spawn_track_place(w0 slot, w1 section x, w2 y, w3 z), _spawn_track_leave(w0 slot), _spawn_track_run(void)
; -> w0 chunks: the steps of _spawn_track one by one, a player at a time. After _spawn_setup.
FN _spawn_track_place
    ENTER
    mov w23, w1
    mov w24, w2
    mov w25, w3
    mov w21, w0
    bl Lt_ready
    add x22, x27, #SV_SRC
    add x22, x22, x21, lsl #4
    bl Lt_place
    LEAVE
FN _spawn_track_leave
    ENTER
    mov w21, w0
    bl Lt_ready
    add x22, x27, #SV_SRC
    add x22, x22, x21, lsl #4
    bl Lt_leave
    LEAVE
FN _spawn_track_run
    ENTER
    bl Lt_ready
    bl Lt_run
    ldr w0, [x27, #SV_OSIZE]
    str w0, [x28, #C_SPAWNABLE]
    LEAVE
; _spawn_shuffle(x0 u64 list[], w1 n): Util.shuffle with the context's random
FN _spawn_shuffle
    ENTER
    ADR x28, Lctx
    mov x21, x0
    mov w22, w1
1:  cmp w22, #1
    b.le 2f
    mov w1, w22
    bl Lrint
    sub w22, w22, #1
    ldr x9, [x21, w22, uxtw #3]
    ldr x10, [x21, w0, uxtw #3]
    str x10, [x21, w22, uxtw #3]
    str x9, [x21, w0, uxtw #3]
    b 1b
2:  LEAVE

; _spawn_track(void) -> w0 chunks in the counter. After _spawn_setup: follows the players.
FN _spawn_track
    ENTER
    bl Lt_ready
    bl Ltrack
    ldr w0, [x27, #SV_OSIZE]
    str w0, [x28, #C_SPAWNABLE]
    LEAVE
; _spawn_chunks(i32 *out, w1 cap) -> w0: the counter's chunks {x, z} in vanilla's order, near a player or not
FN _spawn_chunks
    ADR x9, Lctx
    ldr x9, [x9, #C_SV]
    mov w10, #0
    ldr w11, [x9, #SV_ONULL]
    cbz w11, 1f
    cbz w1, 3f
    str xzr, [x0], #8
    mov w10, #1
1:  ldr w11, [x9, #SV_ON]
    ldr x12, [x9, #SV_OK]
2:  cbz w11, 3f
    sub w11, w11, #1
    ldr x13, [x12, w11, uxtw #3]
    cbz x13, 2b
    cmp w10, w1
    b.hs 3f
    str x13, [x0], #8
    add w10, w10, #1
    b 2b
3:  mov w0, w10
    ret

; _spawn_tick(LVL*, const double *players, w2 nplayers): one tick of natural spawning
; (ServerChunkCache.tickChunks and tickSpawningChunk's spawning part), then the phantom spawner.
; players: x, y, z of every player who is not a spectator. A player keeps the same place in the array.
.set TK_MASK, 0
FN _spawn_tick
    ENTER 16
    bl _spawn_setup
    mov x28, x0
    ldr x19, [x28, #C_LVL]
    bl _spawn_track
    ldr w9, [x28, #C_NP]
    cbz w9, Ltk_done
    ; the chunks near a player, in the counter's order
    ldr w20, [x28, #C_SPAWNABLE]
    ADR x21, Lcand
    ADR x22, Lcandcap
    ldr x9, [x22]
    cmp x9, x20
    b.hs 1f
    add x9, x20, #512
    str x9, [x22]
    lsl x1, x9, #3
    ldr x0, [x21]
    bl _realloc
    str x0, [x21]
1:  ldr x21, [x21]
    mov x0, x21
    mov w1, w20
    bl _spawn_chunks
    mov w20, w0
    mov w22, #0                     ; read
    mov w23, #0                     ; kept
2:  cmp w22, w20
    b.hs 5f
    ldr x24, [x21, w22, uxtw #3]
    add w22, w22, #1
    lsr x25, x24, #32
    ldr x11, [x28, #C_PLAYERS]
    ldr w12, [x28, #C_NP]
3:  NEAR w24, w25, x11
    b.mi 4f
    add x11, x11, #24
    subs w12, w12, #1
    b.ne 3b
    b 2b
4:  mov x0, x19
    lsl w1, w24, #4
    lsl w2, w25, #4
    bl _lvl_loaded
    cbz w0, 2b
    str x24, [x21, w23, uxtw #3]
    add w23, w23, #1
    ldr x27, [x28, #C_SV]           ; incrementInhabitedTime
    mov x0, x24
    bl Lih
    mov x1, #1
    cbz x0, 44f
    ldr x9, [x0, #8]                ; ticks + 1, or 0 for a new chunk
    cmp x9, #0
    csinc x1, x9, xzr, ne
44: mov x0, x24
    bl Lihput
    b 2b
5:  mov x0, x21
    mov w1, w23
    bl _spawn_shuffle
    bl _spawn_count
    str wzr, [sp, #TK_MASK]         ; the categories of this tick
    ADR x9, _spawn_env
    ldr w9, [x9, #SE_RULES]
    tbz w9, #0, 9f
    ubfx w0, w9, #1, #1
    ldr x9, [x19, #LVL_TIME]        ; creatures every 400th tick
    mov x10, #400
    sdiv x11, x9, x10
    msub x9, x11, x10, x9
    cmp x9, #0
    cset w1, eq
    bl _spawn_filter
    str w0, [sp, #TK_MASK]
9:  mov w22, #0
10: cmp w22, w23
    b.hs 14f
    ldr x9, [x21, w22, uxtw #3]
    add w22, w22, #1
    str x9, [x28, #C_CX]
    ldr w9, [x28, #C_THUNDER]
    cbz w9, 11f
    MOV32 w1, 100000
    bl Lrint
    cbnz w0, 11f
    ADR x9, _spawn_strike_fn
    ldr x9, [x9]
    cbz x9, 11f
    mov x0, x19
    ldp w1, w2, [x28, #C_CX]
    blr x9
11: ldp w0, w1, [x28, #C_CX]
    ldr w2, [sp, #TK_MASK]
    bl _spawn_in_chunk
    b 10b
14: bl Lphantoms
Ltk_done:
    LEAVE

; _spawn_filter(w0 monsters may, w1 persistent ones may) -> w0 a bit for every category that is below its cap
; (getFilteredSpawningCategories). After _spawn_count.
FN _spawn_filter
    ENTER
    ADR x28, Lctx
    mov w19, w0
    mov w20, w1
    mov w21, #0
    mov w22, #0
1:  cmp w21, #0
    ccmp w19, #0, #0, eq
    b.eq 2f                         ; category 0 without monsters
    cmp w21, #1
    ccmp w20, #0, #0, eq
    b.eq 2f
    mov w0, w21
    bl Lcan_global
    lsl w0, w0, w21
    orr w22, w22, w0
2:  add w21, w21, #1
    cmp w21, #7
    b.lo 1b
    mov w0, w22
    LEAVE
; _spawn_in_chunk(w0 cx, w1 cz, w2 category bits): NaturalSpawner.spawnForChunk. After _spawn_count.
FN _spawn_in_chunk
    ENTER
    ADR x28, Lctx
    stp w0, w1, [x28, #C_CX]
    mov w24, w2
    mov w25, #0
1:  lsr w9, w24, w25
    cbz w9, 3f
    tbz w9, #0, 2f
    ldp w0, w1, [x28, #C_CX]
    mov w2, w25
    bl Lcan_local
    mov w23, w0
    mov w1, w25
    mov w2, w0
    TRACE TR_LOCAL
    cbz w23, 2f
    mov w0, w25
    bl Lcategory_chunk
2:  add w25, w25, #1
    b 1b
3:  LEAVE
; _spawn_at(w0 category, w1 x, w2 y, w3 z): spawnCategoryForPosition in the context as it is. _spawn_setup
; makes (0, 0) the chunk that counts as loaded.
FN _spawn_at
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x28, [sp, #16]
    ADR x28, Lctx
    bl Lposition
    ldr x28, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; _spawn_room_ok(w0 type, w1 x, w2 y, w3 z, w4 1 = with the box of the spawn scale) -> w0 1 =
; checkSpawnObstruction lets the type stand at the block's middle. After _spawn_setup.
FN _spawn_room_ok
    ENTER 48
    ADR x28, Lctx
    ADR x27, Lsp
    add x27, x27, x0, lsl #5
    mov w24, w1
    mov w25, w2
    mov w26, w3
    fmov d3, #0.5
    scvtf d0, w1
    fadd d0, d0, d3
    scvtf d1, w2
    scvtf d2, w3
    fadd d2, d2, d3
    mov x0, sp
    mov w1, w4
    bl Lbox
    mov x0, sp
    mov w1, #1
    bl Lroom
    LEAVE
; _spawn_clear(w0 type, w1 1 = entities count, d0 x, d1 y, d2 z) -> w0 1 = no block's shape is in the type's spawn box there,
; and no solid entity (shulkers, boats) either (spawner.rs no_spawner_collision). After _spawn_setup.
FN _spawn_clear
    ENTER 48
    mov w24, w1
    ADR x28, Lctx
    ADR x27, Lsp
    add x27, x27, x0, lsl #5
    mov x0, sp
    mov w1, #1
    bl Lbox
    mov x0, sp
    bl Lcollides
    cbnz w0, 1f
    cbz w24, 1f
    mov x0, sp
    MOV32 w1, SPF_SHULKER|SPF_BOAT
    bl Lsolid
1:  eor w0, w0, #1
    LEAVE
; _spawn_fits(w0 type, w1 1 = its walk target counts too, d0 x, d1 y, d2 z, s3 scale of its box) -> w0 1 =
; checkSpawnObstruction (and checkSpawnRules) lets it stand exactly there. After _spawn_setup.
FN _spawn_fits
    ENTER 64
    ADR x28, Lctx
    ADR x27, Lsp
    add x27, x27, x0, lsl #5
    fcvtms w24, d0
    fcvtms w25, d1
    fcvtms w26, d2
    fmov s5, #0.5
    ldp s4, s6, [x27, #SP_WIDTH]
    fmul s4, s4, s3
    fmul s6, s6, s3
    fmul s4, s4, s5
    fcvt d3, s4
    fcvt d4, s6
    fsub d5, d0, d3
    stp d5, d1, [sp]
    fsub d5, d2, d3
    fadd d6, d0, d3
    stp d5, d6, [sp, #16]
    fadd d5, d1, d4
    fadd d6, d2, d3
    stp d5, d6, [sp, #32]
    cbz w1, 1f
    bl Lwalk
    cbz w0, 2f
1:  mov x0, sp
    mov w1, #1
    bl Lroom
2:  LEAVE
; _spawn_empty_ok(w0 type, w1 x, w2 y, w3 z) -> w0 1 = isValidEmptySpawnBlock for the type, w1 1 = the block
; is a signal source. After _spawn_setup.
FN _spawn_empty_ok
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x27, x28, [sp, #16]
    ADR x28, Lctx
    ADR x27, Lsp
    add x27, x27, x0, lsl #5
    bl Lblk
    str x0, [sp, #32]
    bl Lempty
    ldr x1, [sp, #32]
    ubfx x1, x1, #SB_SIGNAL, #1
    ldp x27, x28, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; _spawn_once(LVL*, players, w2 n, w3 category, w4 x, w5 y, w6 z): one start position of one category, no
; caps asked (tests)
FN _spawn_once
    ENTER 32
    stp w3, w4, [sp]
    stp w5, w6, [sp, #8]
    bl _spawn_setup
    mov x28, x0
    ldp w0, w1, [sp]
    ldp w2, w3, [sp, #8]
    asr w9, w1, #4
    asr w10, w3, #4
    stp w9, w10, [x28, #C_CX]
    bl Lposition
    LEAVE
; _spawn_rules(w0 type, w1 x, w2 y, w3 z, w4 reason) -> w0 1 = the type's spawn rule allows the block.
; After _spawn_setup; draws from the level's random (C_RNG).
FN _spawn_rules
    ADR x9, Lctx
    str w4, [x9, #C_REASON]
    stp x28, x30, [sp, #-16]!
    mov x28, x9
    bl Lrules
    str wzr, [x28, #C_REASON]
    ldp x28, x30, [sp], #16
    ret
; _spawn_place_ok(w0 type, w1 x, w2 y, w3 z) -> w0 1 = isSpawnPositionOk. After _spawn_setup.
FN _spawn_place_ok
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x27, x28, [sp, #16]
    ADR x28, Lctx
    ADR x27, Lsp
    add x27, x27, x0, lsl #5
    bl Lplace
    ldp x27, x28, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; _spawn_can_global(w0 category), _spawn_can_local(w0 cx, w1 cz, w2 category) -> w0. The caps, after
; _spawn_setup, _spawn_track and _spawn_count.
FN _spawn_can_global
    stp x28, x30, [sp, #-16]!
    ADR x28, Lctx
    bl Lcan_global
    ldp x28, x30, [sp], #16
    ret
FN _spawn_can_local
    stp x28, x30, [sp, #-16]!
    ADR x28, Lctx
    bl Lcan_local
    ldp x28, x30, [sp], #16
    ret
; _spawn_fortress(void) -> x0 the list of a nether fortress over nether bricks, w1 its length: what
; _spawn_structure_fn returns for category 0 inside a fortress with w5 = 1
FN _spawn_fortress
    ADR x0, Lfortress
    mov w1, #5
    ret

; _spawn_biome_list(w0 biome id, w1 category) -> x0 SW*, w1 entries, w2 total weight, x3 BT* of the biome
FN _spawn_biome_list
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    bl Lbiome_table
    ldr w1, [sp, #16]
    mov x3, x0
    add x9, x0, w1, uxtw #4
    ldr x0, [x9]
    ldp w1, w2, [x9, #8]
    ldp x29, x30, [sp], #32
    ret

; ================================================================ phantoms
; phantoms(): PhantomSpawner.tick (game/interface/stats.rs spawn_phantoms). In _spawn_tick's context.
Lphantoms:
    ENTER
    ADR x21, _spawn_env
    ldr w9, [x21, #SE_RULES]
    mvn w9, w9
    tst w9, #7
    b.ne Lph_done
    ldr w9, [x28, #C_DIM]
    cbnz w9, Lph_done
    ldr x19, [x28, #C_SV]
    MOV32 w9, SV_PHANTOM
    add x19, x19, x9
    ldr w9, [x19]
    sub w9, w9, #1
    str w9, [x19]
    cmp w9, #0
    b.gt Lph_done
    mov w1, #60
    bl Lrint
    add w0, w0, #60
    mov w9, #20
    ldr w10, [x19]
    madd w10, w0, w9, w10
    str w10, [x19]
    ldr w9, [x28, #C_DARKEN]
    cmp w9, #5
    b.lt Lph_done
    CSTR x0, "minecraft:phantom"
    bl _spawn_type
    tbnz w0, #31, Lph_done
    mov w20, w0
    ADR x27, Lsp
    add x27, x27, x20, lsl #5
    mov w22, #0                     ; player
Lph_player:
    ldr w9, [x28, #C_NP]
    cmp w22, w9
    b.hs Lph_done
    ldr x9, [x28, #C_PLAYERS]
    mov w10, #24
    umaddl x9, w22, w10, x9
    ldr x23, [x21, #SE_REST]
    cbz x23, 1f
    ldr w23, [x23, w22, uxtw #2]
1:  add w22, w22, #1
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    fcvtms w24, d0
    fcvtms w25, d1
    fcvtms w26, d2
    ldr w9, [x28, #C_SEA]
    cmp w25, w9
    b.lt Lph_player
    mov w2, w25
    bl Lsees_sky
    cbz w0, Lph_player
    ldr x0, [x28, #C_LVL]
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _spawn_difficulty
    fmov s8, s0
    bl Lrfloat
    fmov s1, #3.0
    fmul s0, s0, s1
    fcmp s8, s0
    b.ls Lph_player
    cmp w23, #1
    csinc w1, w23, wzr, gt
    bl Lrint
    MOV32 w9, 72000
    cmp w0, w9
    b.lt Lph_player
    mov w1, #15
    bl Lrint
    add w25, w25, w0
    add w25, w25, #20
    mov w1, #21
    bl Lrint
    add w24, w24, w0
    sub w24, w24, #10
    mov w1, #21
    bl Lrint
    add w26, w26, w0
    sub w26, w26, #10
    mov w0, #0
    bl Lhere
    bl Lempty
    cbz w0, Lph_player
    ldr w1, [x28, #C_DIFF]
    add w1, w1, #1
    bl Lrint
    add w23, w0, #1
2:  mov w0, w20
    fmov d3, #0.5
    scvtf d0, w24
    fadd d0, d0, d3
    scvtf d1, w25
    scvtf d2, w26
    fadd d2, d2, d3
    movi d3, #0
    bl Lmake
    subs w23, w23, #1
    b.ne 2b
    b Lph_player
Lph_done:
    LEAVE
; _spawn_species(w0 entity type) -> x0 SP*: the module's record of the type (docs/PARITY-spawn.md)
FN _spawn_species
    ADR x9, Lsp
    mov w0, w0
    add x0, x9, x0, lsl #5
    ret
; _spawn_type(cstr) -> w0 entity type id or -1 with a species record
FN _spawn_type
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _ent_find
    cmp w0, #MAXTYPES
    csinv w0, w0, wzr, lo
    ldp x29, x30, [sp], #16
    ret

; ================================================================ despawning
; _spawn_despawn(EN*, const double *players, w2 n) -> w0 1 = the mob goes. Mob.checkDespawn
; (mobs/ai.rs check_despawn_distance). Resets EN_NOACTION near a player; the mob's AI counts it up.
FN _spawn_despawn
    ldr w9, [x0, #EN_TYPE]
    cmp w9, #MAXTYPES
    b.hs Lds_stay
    ADR x10, Lsp
    add x10, x10, x9, lsl #5
    ldr w11, [x10, #SP_FLAGS]
    ldrb w12, [x10, #SP_CAT]
    cmp w12, #7
    b.ne 1f
    tst w11, #SPF_LIVING
    b.eq Lds_stay
1:  ldr x13, [x0, #EN_LEVEL]
    cbz x13, 2f
    ldr w13, [x13, #LVL_DIFFICULTY]
    cbnz w13, 2f
    tbnz w11, #0, Lds_go            ; hostile in peaceful
2:  cbz w2, Lds_stay
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    mov x9, #0x7ff0000000000000
    fmov d3, x9
3:  ldp d4, d5, [x1]
    ldr d6, [x1, #16]
    add x1, x1, #24
    fsub d4, d4, d0
    fsub d5, d5, d1
    fsub d6, d6, d2
    fmul d4, d4, d4
    fmul d5, d5, d5
    fmul d6, d6, d6
    fadd d4, d4, d5
    fadd d4, d4, d6
    fcmp d4, d3
    fcsel d3, d4, d3, mi
    subs w2, w2, #1
    b.ne 3b
    ; removeWhenFarAway
    mov w14, #1
    tst w11, #SPF_KEEP
    csel w14, wzr, w14, ne
    tst w11, #SPF_STAYS
    b.eq 4f
    mov w14, #0
    tst w11, #SPF_CAT               ; stray cats and ocelots after two minutes
    b.eq 4f
    ldr w9, [x0, #EN_AGE]
    cmp w9, #2400
    cset w14, hi
4:  ldr w15, [x0, #EN_FLAGS]
    tst w15, #EF2_PERSIST
    b.ne 6f
    str x30, [sp, #-16]!
    bl _lead_keeps
    ldr x30, [sp], #16
    cbnz w9, 6f
    stp x30, x0, [sp, #-32]!        ; riders.rs keeps_alive: what rides stays
    stp x11, x12, [sp, #16]
    ldr w0, [x0, #EN_ID]
    bl _veh_of
    mov w9, w0
    ldp x11, x12, [sp, #16]
    ldp x30, x0, [sp], #32
    cbnz w9, 6f
    cbnz w12, 41f                   ; of monsters: raiders in a raid stay, patrols within 128 blocks
    str x30, [sp, #-16]!
    bl _rdr_keeps
    ldr x30, [sp], #16
    tbnz w9, #0, 6f
    cmp w9, #0
    csel w14, w14, wzr, eq
    str x30, [sp, #-16]!            ; endermen with a block, zombie villagers with a trade or a cure
    bl _hostile_keeps
    ldr x30, [sp], #16
    tbnz w9, #0, 6f
    cmp w9, #0
    csel w14, w14, wzr, eq
41: tst w11, #SPF_NAMED             ; aquatic.rs named_keeps_it: a name of any kind keeps a fish or an axolotl
    and w9, w15, #(1<<16)           ; EF2_NAMED of entsave.s
    ccmp w9, #0, #4, ne
    csel w14, wzr, w14, ne
    mov x9, #0x40d0000000000000     ; 128 squared
    mov x10, #0x40b0000000000000    ; 64 squared
    cmp w12, #6
    csel x9, x10, x9, eq
    fmov d4, x9
    fcmp d3, d4
    b.le 5f
    cbnz w14, Lds_go
5:  ldr w9, [x0, #EN_NOACTION]
    cmp w9, #600
    b.le 6f
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x0, [sp, #16]
    str d3, [sp, #24]
    str w14, [sp, #32]
    add x0, x0, #EN_RNG
    mov w1, #800
    bl _lr_bound
    mov w9, w0
    ldr x0, [sp, #16]
    ldr d3, [sp, #24]
    ldr w14, [sp, #32]
    ldp x29, x30, [sp], #48
    cbnz w9, 6f
    mov x9, #0x4090000000000000     ; 32 squared
    fmov d4, x9
    fcmp d3, d4
    b.le 6f
    cbnz w14, Lds_go
6:  mov x9, #0x4090000000000000
    fmov d4, x9
    fcmp d3, d4
    b.pl Lds_stay
    str wzr, [x0, #EN_NOACTION]
Lds_stay:
    mov w0, #0
    ret
Lds_go:
    mov w0, #1
    ret
; _spawn_despawn_all(LVL*, const double *players, w2 n): checkDespawn for every mob, before they tick
FN _spawn_despawn_all
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x1, x2, [sp, #16]
    adr x1, 1f
    add x2, sp, #16
    bl _ent_each
    ldp x29, x30, [sp], #32
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x9, x1
    ldr x1, [x9]
    ldr w2, [x9, #8]
    bl _spawn_despawn
    cbz w0, 2f
    ldr x0, [sp, #16]
    bl _ent_remove
2:  ldp x29, x30, [sp], #32
    ret

; ================================================================ animals of a new chunk
; height(w0 H_*, w1 x, w2 z) -> w0 y above the highest block the map counts
Lheight:
    cmp w0, #H_SURFACE
    b.eq 5f
    ENTER
    mov w19, w0
    mov w24, w1
    mov w26, w2
    ldr x0, [x28, #C_LVL]
    bl _lvl_height
    mov w25, w0
    cmp w19, #H_MB
    b.eq 3f
    mov w9, #SB_MBNL
    mov w10, #SB_OCEAN
    cmp w19, #H_OCEAN
    csel w19, w10, w9, eq
2:  ldr w9, [x28, #C_MINY]          ; the other maps are never higher than this one
    cmp w25, w9
    b.le 3f
    mov w0, #-1
    bl Lhere
    lsr x0, x0, x19
    tbnz x0, #0, 3f
    sub w25, w25, #1
    b 2b
3:  mov w0, w25
    LEAVE
5:  ldr x0, [x28, #C_LVL]
    ADR x9, _spawn_surface_fn
    ldr x9, [x9]
    br x9

; region_random(LVL*, w1 cx, w2 cz): the random spawn rules see during generation, into Lregion and
; Lregkind (WorldGenRegion's "worldgen_region_random"; generator.rs)
.zerofill __DATA,__bss,Lregion,32,4
.zerofill __DATA,__bss,Lregkind,4,2
.zerofill __DATA,__bss,Llegacy,16,2         ; i32 by LVL_DIM: 0 not looked up, 1 xoroshiro, 2 legacy
Lregion_random:
    ENTER 128
    mov x19, x0
    lsl w20, w1, #4
    lsl w21, w2, #4
    ldr w9, [x19, #LVL_DIM]
    and w9, w9, #3
    ADR x22, Llegacy
    add x22, x22, w9, uxtw #2
    ldr w10, [x22]
    cbnz w10, 2f
    ; the dimension's noise settings say which kind of random the seed makes
    adr x11, 8f
    ldr w12, [x11, w9, uxtw #2]
    add x0, x11, w12, sxtw
    mov x1, sp
    bl _json_file
    mov w10, #1
    cbz x0, 1f
    ldr x1, [sp]
    CSTR x2, "legacy_random_source"
    add x3, sp, #16
    bl _json_find
    cmp w0, #1
    mov w10, #1
    b.ne 1f
    ldr w9, [sp, #16+JV_TYPE]
    cmp w9, #'t'
    cinc w10, w10, eq
1:  str w10, [x22]
2:  sub w10, w10, #1
    ADR x9, Lregkind
    eor w11, w10, #1
    str w11, [x9]
    ldr x1, [x19, #LVL_SEED]
    cbnz w10, 5f
    mov x0, sp                      ; xoroshiro
    bl _xr_seed
    mov x0, sp
    add x1, sp, #48
    bl _xr_fork_pos
    mov x0, sp
    add x1, sp, #48
    CSTR x2, "minecraft:worldgen_region_random"
    bl _xr_hash
    mov x0, sp
    add x1, sp, #48
    bl _xr_fork_pos
    ADR x0, Lregion
    add x1, sp, #48
    mov w2, w20
    mov w3, #0
    mov w4, w21
    bl _xr_at
    LEAVE
5:  mov x0, sp                      ; legacy
    bl _lr_seed
    mov x0, sp
    bl _lr_long
    CSTR x9, "minecraft:worldgen_region_random"
    mov w10, #0                     ; String.hashCode
6:  ldrb w11, [x9], #1
    cbz w11, 7f
    lsl w12, w10, #5
    sub w10, w12, w10
    add w10, w10, w11
    b 6b
7:  sxtw x10, w10
    eor x1, x0, x10
    mov x0, sp
    bl _lr_seed
    mov x0, sp
    bl _lr_long
    ; Mth.getSeed(x, 0, z)
    MOV32 w9, 3129871
    mul w9, w20, w9
    sxtw x9, w9
    MOV32 w10, 116129781
    sxtw x11, w21
    mul x10, x11, x10
    eor x9, x9, x10
    MOV32 w10, 42317861
    mul x11, x9, x9
    mul x11, x11, x10
    mov x10, #11
    madd x9, x9, x10, x11
    eor x1, x0, x9, asr #16
    ADR x0, Lregion
    bl _lr_seed
    LEAVE
.p2align 2
8:  .long 81f-8b, 82f-8b, 83f-8b, 81f-8b
81: .asciz "worldgen/noise_settings/overworld"
82: .asciz "worldgen/noise_settings/nether"
83: .asciz "worldgen/noise_settings/end"
.p2align 2

; use_region / use_own: which random the checks draw from
Luse_region:
    ADR x9, Lregion
    str x9, [x28, #C_RNG]
    ADR x9, Lregkind
    ldr w9, [x9]
    str w9, [x28, #C_RKIND]
    ret

; _spawn_chunk_animals(LVL*, w1 cx, w2 cz): packs of creatures on a chunk that was just generated
; (NaturalSpawner.spawnMobsForChunkGeneration). The chunk and its light must be in the level. Once per chunk.
.set CA_BOX, 0
.set CA_LR, 48          ; LR of the chunk's decoration seed
.set CA_X0, 80
.set CA_Z0, 84
.set CA_SX, 88
.set CA_SZ, 92
.set CA_BT, 96
.set CA_ENTRY, 104
.set CA_COUNT, 112
.set CA_TRIES, 116
.set CA_X, 120
.set CA_Z, 124
.set CA_SAVE, 128       ; LR
.set CA_YAW, 160
.set CA_SIZE, 176
FN _spawn_chunk_animals
    ENTER CA_SIZE
    mov x19, x0
    lsl w9, w1, #4
    lsl w10, w2, #4
    stp w9, w10, [sp, #CA_X0]
    ADR x9, _spawn_env
    ldr w9, [x9, #SE_RULES]
    tbz w9, #0, Lcw_done
    bl Lregion_random
    mov x0, x19
    mov x1, #0
    mov w2, #0
    bl _spawn_setup
    mov x28, x0
    str wzr, [x28, #C_DARKEN]       ; a region under generation: broad day, no weather
    str wzr, [x28, #C_THUNDER]
    mov w9, #RS_CHUNKGEN
    str w9, [x28, #C_REASON]
    ; WorldgenRandom.setDecorationSeed
    ldr x20, [x19, #LVL_SEED]
    add x0, sp, #CA_LR
    mov x1, x20
    bl _lr_seed
    add x0, sp, #CA_LR
    bl _lr_long
    orr x21, x0, #1
    add x0, sp, #CA_LR
    bl _lr_long
    orr x22, x0, #1
    ldp w9, w10, [sp, #CA_X0]
    sxtw x9, w9
    sxtw x10, w10
    mul x9, x9, x21
    madd x9, x10, x22, x9
    eor x1, x9, x20
    add x0, sp, #CA_LR
    bl _lr_seed
    ldp w0, w1, [sp, #CA_X0]
    asr w0, w0, #4
    asr w1, w1, #4
    add x2, sp, #CA_LR
    bl _spawn_animals
Lcw_done:
    LEAVE
; _spawn_animals(w0 cx, w1 cz, x2 LR*): spawnMobsForChunkGeneration itself with the random given. After
; _spawn_setup, C_REASON is set; the rules draw from the random _spawn_chunk_animals makes.
FN _spawn_animals
    ENTER CA_SIZE
    ADR x28, Lctx
    ldr x19, [x28, #C_LVL]
    lsl w9, w0, #4
    lsl w10, w1, #4
    stp w9, w10, [sp, #CA_X0]
    str x2, [sp, #CA_LR]
    ADR x9, _spawn_env
    ldr w9, [x9, #SE_RULES]
    tbz w9, #0, Lca_done
    ldp w1, w3, [sp, #CA_X0]
    ldr w2, [x28, #C_TOPY]
    sub w2, w2, #1
    bl Lbiome_at
    str x0, [sp, #CA_BT]
    ldr w9, [x0, #16+12]            ; total weight of its creatures
    cmp w9, #0
    b.le Lca_done
Lca_pack:
    ldr x0, [sp, #CA_LR]
    bl _lr_float
    ldr x9, [sp, #CA_BT]
    ldr s1, [x9, #BT_PROB]
    fcmp s0, s1
    b.pl Lca_done
    ldr x9, [sp, #CA_LR]
    str x9, [x28, #C_RNG]
    str wzr, [x28, #C_RKIND]
    ldr x9, [sp, #CA_BT]
    ldr x0, [x9, #16]
    ldp w1, w2, [x9, #24]
    bl Lpick
    cbz x0, Lca_pack
    bl Lnew_group                   ; keeps x0
    str x0, [sp, #CA_ENTRY]
    ldr w20, [x0, #SW_TYPE]
    ADR x27, Lsp
    add x27, x27, x20, lsl #5
    bl Lsample
    str w0, [sp, #CA_COUNT]
    ldp w21, w22, [sp, #CA_X0]
    mov w1, #16
    bl Lrint
    add w21, w21, w0
    mov w1, #16
    bl Lrint
    add w22, w22, w0
    stp w21, w22, [sp, #CA_SX]
Lca_mob:                            ; w21, w22 = x, z
    ldr w9, [sp, #CA_COUNT]
    subs w9, w9, #1
    b.mi Lca_pack
    str w9, [sp, #CA_COUNT]
    mov w9, #4
    str w9, [sp, #CA_TRIES]
Lca_try:
    ldr w9, [sp, #CA_TRIES]
    subs w9, w9, #1
    b.mi Lca_mob
    str w9, [sp, #CA_TRIES]
    mov w1, w21
    mov w2, w22
    TRACE TR_COLUMN
    ; getTopNonCollidingPos
    ldrb w0, [x27, #SP_HMAP]
    mov w1, w21
    mov w2, w22
    bl Lheight
    mov w23, w0
    ldr w9, [x19, #LVL_FLAGS]
    tbz w9, #1, 3f
1:  sub w23, w23, #1                ; under the ceiling: down to air, then to the floor
    ldr w9, [x28, #C_MINY]
    cmp w23, w9
    b.lt 3f
    mov w1, w21
    mov w2, w23
    mov w3, w22
    bl Lblk
    tbz x0, #SB_AIR, 1b
2:  sub w23, w23, #1
    mov w1, w21
    mov w2, w23
    mov w3, w22
    bl Lblk
    tbz x0, #SB_AIR, 3f
    ldr w9, [x28, #C_MINY]
    cmp w23, w9
    b.gt 2b
3:  ldrb w9, [x27, #SP_PLACE]
    cmp w9, #P_GROUND
    b.ne 4f
    mov w1, w21
    sub w2, w23, #1
    mov w3, w22
    bl Lblk
    ubfx x0, x0, #SB_PATH, #1
    sub w23, w23, w0
4:  mov w1, w21
    mov w2, w23
    mov w3, w22
    bl Lplace
    cbz w0, Lca_walk
    ; keep the whole mob in the chunk
    ldr s3, [x27, #SP_WIDTH]
    fcvt d3, s3
    ldp w9, w10, [sp, #CA_X0]
    fmov d4, #16.0
    scvtf d5, w9
    fadd d6, d5, d3
    fadd d7, d5, d4
    fsub d7, d7, d3
    scvtf d8, w21
    fcmp d8, d6
    fcsel d8, d6, d8, mi
    fcmp d8, d7
    fcsel d8, d7, d8, gt
    scvtf d5, w10
    fadd d6, d5, d3
    fadd d7, d5, d4
    fsub d7, d7, d3
    scvtf d10, w22
    fcmp d10, d6
    fcsel d10, d6, d10, mi
    fcmp d10, d7
    fcsel d10, d7, d10, gt
    scvtf d9, w23
    mov x0, sp
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    mov w1, #1
    bl Lbox
    mov x0, sp
    bl Lcollides
    cbnz w0, Lca_try                ; vanilla's continue: no step to the side
    mov x0, sp
    MOV32 w1, SPF_SHULKER
    bl Lsolid
    cbnz w0, Lca_try
    bl Luse_region
    fcvtms w24, d8
    mov w25, w23
    fcvtms w26, d10
    mov w0, w20
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl Lrules
    ldr x9, [sp, #CA_LR]
    str x9, [x28, #C_RNG]
    str wzr, [x28, #C_RKIND]
    cbz w0, Lca_try
    bl Lrfloat
    mov w9, #0x43b40000             ; 360.0
    fmov s1, w9
    fmul s0, s0, s1
    str s0, [sp, #CA_YAW]
    bl Lwalk
    cbz w0, Lca_walk
    mov x0, sp
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    mov w1, #0
    bl Lbox
    mov x0, sp
    mov w1, #0
    bl Lroom
    cbz w0, Lca_walk
    ; the finalizer draws from LVL_RNG: lend it the region's random. A legacy one goes back after, a
    ; xoroshiro one only seeds it (not vanilla's draws).
    add x9, x19, #LVL_RNG
    ldp q0, q1, [x9]
    stp q0, q1, [sp, #CA_SAVE]
    ADR x9, Lregkind
    ldr w9, [x9]
    cbnz w9, 5f
    ADR x9, Lregion
    ldp q0, q1, [x9]
    add x9, x19, #LVL_RNG
    stp q0, q1, [x9]
    b 6f
5:  ADR x0, Lregion
    bl _xr_long
    mov x1, x0
    add x0, x19, #LVL_RNG
    bl _lr_seed
6:  mov w0, w20
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    ldr s3, [sp, #CA_YAW]
    bl Lmake
    mov x24, x0
    ADR x9, Lregkind
    ldr w9, [x9]
    cbnz w9, 7f
    add x9, x19, #LVL_RNG
    ldp q0, q1, [x9]
    ADR x9, Lregion
    stp q0, q1, [x9]
7:  add x9, x19, #LVL_RNG
    ldp q0, q1, [sp, #CA_SAVE]
    stp q0, q1, [x9]
    cbz x24, Lca_walk
    str wzr, [sp, #CA_TRIES]        ; found its place
    mov w1, w20
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    ldr s3, [sp, #CA_YAW]
    TRACE TR_SPAWN
Lca_walk:
    mov w1, #5
    bl Lrint
    add w21, w21, w0
    mov w1, #5
    bl Lrint
    sub w21, w21, w0
    mov w1, #5
    bl Lrint
    add w22, w22, w0
    mov w1, #5
    bl Lrint
    sub w22, w22, w0
1:  ldp w9, w10, [sp, #CA_X0]
    sub w9, w21, w9
    sub w10, w22, w10
    cmp w9, #16
    ccmp w10, #16, #2, lo
    b.lo Lca_try
    ldp w21, w22, [sp, #CA_SX]
    mov w1, #5
    bl Lrint
    add w21, w21, w0
    mov w1, #5
    bl Lrint
    sub w21, w21, w0
    mov w1, #5
    bl Lrint
    add w22, w22, w0
    mov w1, #5
    bl Lrint
    sub w22, w22, w0
    b 1b
Lca_done:
    str xzr, [x28, #C_GROUP]
    LEAVE

; ================================================================ monster spawner blocks
; _spawn_spawner_init(BE*, w1 entity type or -1): BaseSpawner's defaults. BE_DATA holds SM_*.
FN _spawn_spawner_init
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    ldr x0, [x0, #SM_POT]
    ldp x9, x1, [sp, #16]
    mov w10, #20
    mov w11, #200
    stp w10, w11, [x9, #SM_DELAY]
    mov w10, #800
    mov w11, #4
    stp w10, w11, [x9, #SM_MAX]
    mov w10, #6
    mov w12, #16
    stp w10, w12, [x9, #SM_NEARBY]
    add w1, w1, #1
    stp w11, w1, [x9, #SM_RANGE]
    str wzr, [x9, #SM_NPOT]
    str xzr, [x9, #SM_POT]
    ldp x29, x30, [sp], #32
    ret
; spawner_type(NV* {entity{id}}) -> w0 type + 1, 0 = none or unknown
Lspawner_type:
    stp x29, x30, [sp, #-208]!
    mov x29, sp
    mov x1, x0
    add x0, sp, #16
    CSTR x2, "entity"
    bl _nbtr_get
    cbz w0, 1f
    add x0, sp, #16
    add x1, sp, #16
    CSTR x2, "id"
    bl _nbtr_get
    cmp w0, #8
    b.ne 1f
    add x0, sp, #16
    add x1, sp, #64
    mov x2, #128
    bl _nbtr_str
    add x0, sp, #64
    bl _ent_find
    add w0, w0, #1
    b 2f
1:  mov w0, #0
2:  ldp x29, x30, [sp], #208
    ret
; _spawn_spawner_load(BE*, const NV *tag): spawner.rs load. Of an entity's data only its id is kept.
.set SL_V, 0
.set SL_L, 48
.set SL_I, 96
.set SL_E, 128
FN _spawn_spawner_load
    ENTER 176
    mov x19, x0
    mov x20, x1
    mov w1, #-1
    bl _spawn_spawner_init
    adr x21, 8f
    add x22, x19, #SM_DELAY
    mov w23, #7
1:  mov x0, sp
    mov x1, x20
    ldrsw x9, [x21], #4
    adr x2, 8f
    add x2, x2, x9
    bl _nbtr_get
    cbz w0, 2f
    mov x0, sp
    bl _nbtr_int
    cmp w23, #7
    b.ne 11f
    sxth w0, w0                     ; Delay is a short
11: str w0, [x22]
2:  add x22, x22, #4
    subs w23, w23, #1
    b.ne 1b
    mov x0, sp
    mov x1, x20
    CSTR x2, "SpawnData"
    bl _nbtr_get
    cbz w0, 3f
    mov x0, sp
    bl Lspawner_type
    str w0, [x19, #SM_TYPE]
3:  add x0, sp, #SL_L
    mov x1, x20
    CSTR x2, "SpawnPotentials"
    bl _nbtr_get
    cmp w0, #9
    b.eq 4f
    ; no list: it is the spawn data alone, weight 1
    mov w0, #8
    bl _malloc
    str x0, [x19, #SM_POT]
    ldr w9, [x19, #SM_TYPE]
    mov w10, #1
    stp w9, w10, [x0]
    str w10, [x19, #SM_NPOT]
    LEAVE
4:  ldr w0, [sp, #SL_L+NV_COUNT]
    cbz w0, 7f
    add w0, w0, #1
    lsl x0, x0, #3
    bl _malloc
    str x0, [x19, #SM_POT]
    add x0, sp, #SL_I
    add x1, sp, #SL_L
    bl _nbtr_iter
5:  add x0, sp, #SL_I
    add x1, sp, #SL_E
    bl _nbtr_next
    cbz w0, 7f
    mov x0, sp
    add x1, sp, #SL_E
    CSTR x2, "weight"
    bl _nbtr_get
    cmp w0, #3
    b.ne 5b
    mov x0, sp
    bl _nbtr_int
    mov w24, w0
    tbnz w0, #31, 5b
    mov x0, sp
    add x1, sp, #SL_E
    CSTR x2, "data"
    bl _nbtr_get
    cbz w0, 5b
    mov x0, sp
    bl Lspawner_type
    ldr w9, [x19, #SM_NPOT]
    ldr x10, [x19, #SM_POT]
    add x10, x10, w9, uxtw #3
    stp w0, w24, [x10]
    add w9, w9, #1
    str w9, [x19, #SM_NPOT]
    b 5b
7:  LEAVE
.p2align 2
8:  .long 81f-8b, 82f-8b, 83f-8b, 84f-8b, 85f-8b, 86f-8b, 87f-8b
81: .asciz "Delay"
82: .asciz "MinSpawnDelay"
83: .asciz "MaxSpawnDelay"
84: .asciz "SpawnCount"
85: .asciz "MaxNearbyEntities"
86: .asciz "RequiredPlayerRange"
87: .asciz "SpawnRange"
.p2align 2
Lspawner_keys = 8b
; put_type(x0 NW*, w1 type + 1): {entity:{id}} into the open compound
Lput_type:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    str w1, [sp, #24]
    CSTR x1, "entity"
    bl _nbtw_begin
    ldr w9, [sp, #24]
    cbz w9, 1f
    sub w9, w9, #1
    ADR x10, Lents
    ldr x10, [x10]
    add x10, x10, x9, lsl #6
    ldr w0, [x10, #ET_NAME]
    bl _pack_str
    mov x2, x0
    ldr x0, [sp, #16]
    CSTR x1, "id"
    bl _nbtw_string
1:  ldr x0, [sp, #16]
    bl _nbtw_end
    ldp x29, x30, [sp], #32
    ret
; _spawn_spawner_save(BE*, NW*): the keys of spawner.rs save, into the open compound
FN _spawn_spawner_save
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x21, Lspawner_keys
    add x22, x19, #SM_DELAY
    mov w23, #0
1:  mov x0, x20
    ldrsw x9, [x21, w23, uxtw #2]
    add x1, x21, x9
    ldr w2, [x22], #4
    bl _nbtw_short
    add w23, w23, #1
    cmp w23, #7
    b.lo 1b
    ldr w9, [x19, #SM_TYPE]
    cbz w9, 2f
    mov x0, x20
    CSTR x1, "SpawnData"
    bl _nbtw_begin
    mov x0, x20
    ldr w1, [x19, #SM_TYPE]
    bl Lput_type
    mov x0, x20
    bl _nbtw_end
2:  mov x0, x20
    CSTR x1, "SpawnPotentials"
    mov w2, #10
    ldr w3, [x19, #SM_NPOT]
    bl _nbtw_list
    mov w23, #0
3:  ldr w9, [x19, #SM_NPOT]
    cmp w23, w9
    b.hs 4f
    ldr x9, [x19, #SM_POT]
    ldr x24, [x9, w23, uxtw #3]
    add w23, w23, #1
    mov x0, x20
    CSTR x1, "data"
    bl _nbtw_begin
    mov x0, x20
    mov w1, w24
    bl Lput_type
    mov x0, x20
    bl _nbtw_end
    mov x0, x20
    CSTR x1, "weight"
    lsr x2, x24, #32
    bl _nbtw_int
    mov x0, x20
    bl _nbtw_end                    ; the element
    b 3b
4:  LEAVE

; spawner_delay(x19 BE*, x28): BaseSpawner.delay
Lspawner_delay:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldp w9, w1, [x19, #SM_MIN]
    str w9, [x19, #SM_DELAY]
    subs w1, w1, w9
    b.le 1f
    bl Lrint
    ldr w9, [x19, #SM_MIN]
    add w0, w0, w9
    str w0, [x19, #SM_DELAY]
1:  bl Lspawner_pick
    ldr w9, [x19, #BE_FLAGS]
    orr w9, w9, #1
    str w9, [x19, #BE_FLAGS]
    ldp x29, x30, [sp], #16
    ret
; spawner_pick(x19 BE*): the next mob, drawn from the potentials
Lspawner_pick:
    ldr x9, [x19, #SM_POT]
    ldr w10, [x19, #SM_NPOT]
    mov w1, #0
1:  cbz w10, 2f
    sub w10, w10, #1
    add x11, x9, w10, uxtw #3
    ldr w11, [x11, #4]
    add w1, w1, w11
    b 1b
2:  cmp w1, #0
    b.le 4f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lrint
    ldp x29, x30, [sp], #16
    ldr x9, [x19, #SM_POT]
3:  ldp w10, w11, [x9], #8
    subs w0, w0, w11
    b.pl 3b
    str w10, [x19, #SM_TYPE]
4:  ret

; _spawn_spawner_tick(BE*, const double *players, w2 n) -> w0 mobs made (BaseSpawner.serverTick)
.set ST_BOX, 0
.set ST_OUT, 48         ; EN*[64]
.set ST_YAW, 560
.set ST_MADE, 564
.set ST_LEFT, 568
.set ST_LOCALS, 576
FN _spawn_spawner_tick
    ENTER ST_LOCALS
    mov x19, x0
    ldr x0, [x19, #BE_LEVEL]
    bl _spawn_setup
    mov x28, x0
    str wzr, [sp, #ST_MADE]
    mov w9, #RS_SPAWNER
    str w9, [x28, #C_REASON]
    ; a player within the range of the block's middle
    ldp w20, w21, [x19, #BE_POS]
    ldr w22, [x19, #BE_POS+8]
    fmov d3, #0.5
    scvtf d0, w20
    fadd d0, d0, d3
    scvtf d1, w21
    fadd d1, d1, d3
    scvtf d2, w22
    fadd d2, d2, d3
    bl Lnearest
    ldr w9, [x19, #SM_PRANGE]
    scvtf d1, w9
    fmul d1, d1, d1
    fcmp d0, d1
    b.pl Lst_done
    ldr w9, [x19, #SM_DELAY]
    cmn w9, #1
    b.ne 1f
    bl Lspawner_delay
1:  ldr w9, [x19, #SM_DELAY]
    cmp w9, #0
    b.le 2f
    sub w9, w9, #1
    str w9, [x19, #SM_DELAY]
    b Lst_done
2:  ldr w9, [x19, #SM_TYPE]
    cbnz w9, 3f
    bl Lspawner_pick
3:  ldr w9, [x19, #SM_COUNT]
    str w9, [sp, #ST_LEFT]
Lst_mob:
    ldr w9, [sp, #ST_LEFT]
    subs w9, w9, #1
    b.mi Lst_end
    str w9, [sp, #ST_LEFT]
    ldr w23, [x19, #SM_TYPE]
    sub w23, w23, #1
    cmp w23, #MAXTYPES
    b.hs Lst_delay                  ; no such entity
    ADR x27, Lsp
    add x27, x27, x23, lsl #5
    ldr w9, [x19, #SM_RANGE]
    scvtf d11, w9
    bl Lspread
    scvtf d8, w20
    fadd d8, d8, d0
    fmov d3, #0.5
    fadd d8, d8, d3
    mov w1, #3
    bl Lrint
    add w9, w21, w0
    sub w9, w9, #1
    scvtf d9, w9
    bl Lspread
    scvtf d10, w22
    fadd d10, d10, d0
    fmov d3, #0.5
    fadd d10, d10, d3
    mov x0, sp
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    mov w1, #1
    bl Lbox
    mov x0, sp
    bl Lcollides
    cbnz w0, Lst_mob
    mov x0, sp
    MOV32 w1, SPF_SHULKER|SPF_BOAT
    bl Lsolid
    cbnz w0, Lst_mob
    fcvtms w24, d8
    fcvtms w25, d9
    fcvtms w26, d10
    mov w0, w23
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl Lrules
    cbz w0, Lst_mob
    ; how many of the kind are around
    scvtf d0, w20
    scvtf d1, w21
    scvtf d2, w22
    fmov d4, #1.0
    fsub d3, d0, d11
    fsub d5, d1, d11
    stp d3, d5, [sp]
    fsub d3, d2, d11
    fadd d5, d0, d4
    fadd d5, d5, d11
    stp d3, d5, [sp, #16]
    fadd d3, d1, d4
    fadd d3, d3, d11
    fadd d5, d2, d4
    fadd d5, d5, d11
    stp d3, d5, [sp, #32]
    ldr x0, [x28, #C_LVL]
    mov x1, sp
    add x2, sp, #ST_OUT
    mov w3, #64
    bl _ent_in_box
    mov w9, #0
    add x10, sp, #ST_OUT
4:  cbz w0, 5f
    sub w0, w0, #1
    ldr x11, [x10], #8
    ldr w12, [x11, #EN_TYPE]
    cmp w12, w23
    cinc w9, w9, eq
    b 4b
5:  ldr w10, [x19, #SM_NEARBY]
    cmp w9, w10
    b.ge Lst_delay
    bl Lrfloat
    mov w9, #0x43b40000             ; 360.0
    fmov s1, w9
    fmul s0, s0, s1
    str s0, [sp, #ST_YAW]
    bl Lwalk
    cbz w0, Lst_mob
    mov x0, sp
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    mov w1, #0
    bl Lbox
    mov x0, sp
    mov w1, #1
    bl Lroom
    cbz w0, Lst_mob
    mov w0, w23
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    ldr s3, [sp, #ST_YAW]
    bl Lmake
    cbz x0, Lst_delay               ; the level would not take it
    ldr w9, [sp, #ST_MADE]
    add w9, w9, #1
    str w9, [sp, #ST_MADE]
    ldr x0, [x28, #C_LVL]
    mov w1, #2004                   ; flames around the block
    mov w2, w20
    mov w3, w21
    mov w4, w22
    mov w5, #0
    bl _lvl_event
    b Lst_mob
Lst_end:
    ldr w9, [sp, #ST_MADE]
    cbz w9, Lst_done
Lst_delay:
    bl Lspawner_delay
Lst_done:
    str wzr, [x28, #C_REASON]
    ldr w0, [sp, #ST_MADE]
    LEAVE
; spread(d11 range) -> d0 (nextDouble - nextDouble) * range
Lspread:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr x0, [x28, #C_RNG]
    bl _lr_double
    str d0, [sp, #16]
    ldr x0, [x28, #C_RNG]
    bl _lr_double
    ldr d1, [sp, #16]
    fsub d0, d1, d0
    fmul d0, d0, d11
    ldp x29, x30, [sp], #32
    ret

.include "leadweak.inc"
