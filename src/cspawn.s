; A level's custom spawners: the wandering trader's clock, pillager patrols, cats and village sieges.
; Ported from reference/horizon crates/horizon-gameplay/src/{wandering_trader,cat_spawner,village_siege}.rs,
; horizon-client/src/patrol.rs, game/mobs/custom_spawners.rs. docs/PARITY-raid.md is the manual. Main thread only.
;
;   _csp_init()                     once, from _rdr_init
;   _csp_tick(LVL*, const PL*)      once a tick after natural spawning, before the entities. All four are the overworld's
;   _csp_save()                     wandering_trader.dat, when it changed. While the world is still open
;   _csp_leave()                    the world closes: its clocks go
;
; Every draw comes from the level's random in the order the reference makes them. There is one player: a draw of one of n
; players is still made.
.set AI_DEFS_ONLY, 1
.include "../aicore.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"

.set SE_DARKEN, 0               ; _spawn_env, spawn.s
.set SE_RULES, 16
.set SB_COLL, 16
.set SB_MBNL, 27
.set RSN_NATURAL, 0
.set RSN_PATROL, 5
.set RSN_EVENT, 7
.set RK_PILLAGER, 1             ; raiders.s
.set NW_BUF, 0
.set NW_SIZE, 32
.set NV_SIZE, 48
.set DATA_VERSION, 5141
.set EARLY_GAME, 120000         ; timeline/early_game: no patrols before this tick of the overworld's clock
.set MAXPOI, 1024

.set CS_READY, 0
.set CS_LOADED, 4               ; the trader's file has been read
.set CS_DIRTY, 8
.set CS_TICKS, 12               ; ticks to the next look at the clock
.set CS_DELAY, 16
.set CS_CHANCE, 20
.set CS_PATROL, 24              ; ticks to the next patrol
.set CS_CAT, 28
.set CS_TONIGHT, 32             ; the siege: this night has one
.set CS_SETUP, 36
.set CS_ZOMBIES, 40
.set CS_NEXT, 44
.set CS_SPOT, 48                ; i32[3]
.set CS_BLOCK, 60               ; i32[3] the player's block
.set CS_ALIVE, 72
.set CS_SPECT, 76
.set CS_TTRADER, 80             ; ids
.set CS_TCAT, 84
.set CS_TZOMBIE, 88
.set CS_TPILLAGER, 92
.set CS_RPATROL, 96             ; rules
.set CS_RTRADER, 100
.set CS_GBEDS, 104              ; tags
.set CS_GSIEGE, 108
.set CS_GVOID, 112
.set CS_BELL, 116               ; the first state of a bell
.set CS_NBELL, 120
.set CS_SIZE, 128
.zerofill __DATA,__bss,cs,CS_SIZE,3
.zerofill __DATA,__bss,cs_pois,MAXPOI*12,2

.macro CENTER n=0                       ; x19 LVL*, x28 cs
    ENTER \n
    ADR x28, cs
.endm
; w9 = the clock off, a tick less. In a test build `spawning 100` lets the clocks run a hundred times as fast
.macro CLOCK off
    ldr w9, [x28, #\off]
.ifdef HARNESS
    ADR x10, _al_spawning
    ldr w10, [x10]
    cmp w10, #3
    csinc w10, w10, wzr, hs
    sub w9, w9, w10
.else
    sub w9, w9, #1
.endif
    str w9, [x28, #\off]
    cmp w9, #0
.endm
.macro RB n                             ; w0 = the level's nextInt(n)
    add x0, x19, #LVL_RNG
    mov w1, #\n
    bl _lr_bound
.endm

.section __TEXT,__const
.p2align 2
cs_360:     .float 360.0
cs_tau:     .float 6.2831855
.text
.p2align 2

; ================================================================ what the level says
; setup(x19): spawn.s reads this level from now on
setup:
    mov x0, x19
    mov x1, #0
    mov w2, #0
    b _spawn_setup
; rule(w9 index) -> w0 0 or 1; a rule that is not known counts as on. Leaf
rule:
    mov w0, #1
    tbnz w9, #31, 1f
    ADR x10, _sv_rules
    ldr w0, [x10, w9, uxtw #2]
    cmp w0, #0
    cset w0, ne
1:  ret
; bright() -> flags: lt when Level.isBrightOutside (the overworld has no fixed time). Leaf
bright:
    ADR x9, _spawn_env
    ldr w9, [x9, #SE_DARKEN]
    cmp w9, #4
    ret
; around(x19, w1 x, w2 z) -> w0 1: hasChunksAt 10 blocks to every side
around:
    ENTER
    mov x19, x0
    sub w20, w1, #10
    asr w20, w20, #4
    add w21, w1, #10
    asr w21, w21, #4
    sub w22, w2, #10
    asr w22, w22, #4
    add w23, w2, #10
    asr w23, w23, #4
1:  mov w24, w22
2:  mov x0, x19
    lsl w1, w20, #4
    lsl w2, w24, #4
    bl _lvl_loaded
    cbz w0, 9f
    add w24, w24, #1
    cmp w24, w23
    b.le 2b
    add w20, w20, #1
    cmp w20, w21
    b.le 1b
    mov w0, #1
9:  LEAVE
; top(x0 LVL*, w1 x, w2 z) -> w0 y: MOTION_BLOCKING_NO_LEAVES. The map with leaves is never lower
top:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    bl _lvl_height
    mov w22, w0
    bl _spawn_state_table
    mov x23, x0
1:  ldr w9, [x19, #LVL_MINY]
    cmp w22, w9
    b.le 2f
    mov x0, x19
    mov w1, w20
    sub w2, w22, #1
    mov w3, w21
    bl _lvl_get
    ldr x9, [x23, w0, uxtw #3]
    tbnz x9, #SB_MBNL, 2f
    sub w22, w22, #1
    b 1b
2:  mov w0, w22
    LEAVE
; tagged(x19, w1-w3 block, w4 tag) -> w0: the biome there is in the tag
tagged:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w4, [sp, #16]
    mov x0, x19
    ADR x9, _spawn_biome_fn
    ldr x9, [x9]
    blr x9
    mov w1, w0
    ldr w0, [sp, #16]
    bl _tag_has
    ldp x29, x30, [sp], #32
    ret

; make(x19 LVL*, w0 type, d0-d2, s3 yaw, w1 reason) -> EN* or 0: EntityType.create and finalizeSpawn, not persistent
make:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str w1, [sp, #16]
    str s3, [sp, #20]
    str x20, [sp, #24]
    mov w1, w0
    mov x0, x19
    bl _ent_spawn
    cbz x0, 9f
    mov x20, x0
    ldr s3, [sp, #20]
    bl turn
    mov x0, x20
    mov x1, x19
    ldr w2, [sp, #16]
    mov x3, #0
    bl _spawn_finalize_any
    mov x0, x20
9:  ldr x20, [sp, #24]
    ldp x29, x30, [sp], #48
    ret
; turn(x0 EN*, s3 yaw): every yaw of it, looking level. Leaf
turn:
    str s3, [x0, #EN_YAW]
    str wzr, [x0, #EN_PITCH]
    str s3, [x0, #EN_HEADYAW]
    str s3, [x0, #EN_BODYYAW]
    str s3, [x0, #EN_PYAW]
    str wzr, [x0, #EN_PPITCH]
    str s3, [x0, #EN_PHEADYAW]
    str s3, [x0, #EN_PBODYYAW]
    ret
; facing(x19) -> s3: the level's nextFloat * 360
facing:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x19, #LVL_RNG
    bl _lr_float
    ADR x9, cs_360
    ldr s1, [x9]
    fmul s3, s0, s1
    ldp x29, x30, [sp], #16
    ret
; middle(w0 x, w1 y, w2 z) -> d0-d2 the middle of the block's floor. Leaf
middle:
    fmov d3, #0.5
    scvtf d0, w0
    fadd d0, d0, d3
    scvtf d1, w1
    scvtf d2, w2
    fadd d2, d2, d3
    ret

; ================================================================ PatrolSpawner
.set PT_MEMBERS, 0                      ; i32[3] each
.set PT_FRAME, 160
patrol:
    CENTER PT_FRAME
    ADR x9, _spawn_env
    ldr w9, [x9, #SE_RULES]
    and w9, w9, #3
    cmp w9, #3
    b.ne 9f
    ldr w9, [x28, #CS_RPATROL]
    bl rule
    cbz w0, 9f
    CLOCK CS_PATROL
    b.gt 9f
    RB 1200
    ldr w9, [x28, #CS_PATROL]
    mov w10, #12000
    add w9, w9, w10
    add w9, w9, w0
    str w9, [x28, #CS_PATROL]
    bl bright
    b.ge 9f
    RB 5
    cbnz w0, 9f
    RB 1                                ; which player
    ldr w9, [x28, #CS_SPECT]
    cbnz w9, 9f
    mov x0, x19
    ldp w1, w2, [x28, #CS_BLOCK]
    ldr w3, [x28, #CS_BLOCK+8]
    bl _vil_sections
    cmp w0, #2
    b.le 9f
.irp r, w21, w23                        ; 24 to 47 blocks to a side
    RB 24
    add \r, w0, #24
    add x0, x19, #LVL_RNG
    bl _lr_bool
    cmp w0, #0
    cneg \r, \r, ne
.endr
    ldp w9, w22, [x28, #CS_BLOCK]
    ldr w10, [x28, #CS_BLOCK+8]
    add w21, w21, w9
    add w23, w23, w10
    mov x0, x19
    mov w1, w21
    mov w2, w23
    bl around
    cbz w0, 9f
    bl patrol_may
    cbz w0, 9f
    mov x0, x19
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _spawn_difficulty
    fcvtps w24, s0
    add w24, w24, #1                    ; how many
    bl setup
    mov w25, #0                         ; which
    mov w26, #0                         ; how many can be there
1:  cmp w25, w24
    b.ge 5f
    mov x0, x19
    mov w1, w21
    mov w2, w23
    bl top
    mov w22, w0
    ldr w0, [x28, #CS_TPILLAGER]
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _spawn_empty_ok
    cbz w0, 3f
    ldr w0, [x28, #CS_TPILLAGER]
    mov w1, w21
    mov w2, w22
    mov w3, w23
    mov w4, #RSN_PATROL
    bl _spawn_rules
    cbz w0, 3f
    ldr w9, [x19, #LVL_DIFFICULTY]
    cbz w9, 3f                          ; peaceful makes no monster
    mov w9, #12
    mov x10, sp
    umaddl x9, w26, w9, x10
    stp w21, w22, [x9]
    str w23, [x9, #8]
    add w26, w26, #1
    b 4f
3:  cbz w25, 5f                         ; without a leader nobody comes
4:
.irp r, w21, w23
    RB 5
    add \r, \r, w0
    RB 5
    sub \r, \r, w0
.endr
    add w25, w25, #1
    b 1b
5:  mov w25, #0                         ; only now they are made: the first is the captain
6:  cmp w25, w26
    b.hs 9f
    mov w9, #12
    mov x10, sp
    umaddl x9, w25, w9, x10
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    scvtf d0, w10
    scvtf d1, w11
    scvtf d2, w12
    mov x0, x19
    mov w1, #RK_PILLAGER
    cmp w25, #0
    cset w2, eq
    mov w3, #RSN_PATROL
    bl _rdr_spawn
    add w25, w25, #1
    b 6b
9:  LEAVE

; patrol_may(x19, w21-w23 block) -> w0: EnvironmentAttributes.CAN_PILLAGER_PATROL_SPAWN: what the biome says, and not in
; the early game
patrol_may:
    ENTER (JV_SIZE+176+15)&-16
    ldr x9, [x19, #LVL_DAYTIME]
    MOV32 x10, EARLY_GAME
    mov w0, #0
    cmp x9, x10
    b.lt 9f
    mov x0, x19
    mov w1, w21
    mov w2, w22
    mov w3, w23
    ADR x9, _spawn_biome_fn
    ldr x9, [x9]
    blr x9
    mov w20, w0
    mov w0, #SEC_BIOMES
    mov x1, #0
    bl _pack_sec
    cbz x0, 8f
    add x0, x0, x20, lsl #6             ; BI_SIZE
    ldr w0, [x0, #BI_NAME]
    bl _pack_str
    mov x20, x0
    mov w1, #':'
    bl _strchr
    cmp x0, #0
    csinc x20, x20, x0, eq
    add x0, sp, #JV_SIZE+16
    mov x1, #160
    CSTR x2, "worldgen/biome/%s"
    sub sp, sp, #16
    str x20, [sp]
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #JV_SIZE+16
    add x1, sp, #JV_SIZE
    bl _json_file
    cbz x0, 8f
    ldr x1, [sp, #JV_SIZE]
    CSTR x2, "attributes|minecraft:gameplay/can_pillager_patrol_spawn"
    mov x3, sp
    bl _json_find
    cmp w0, #1
    b.ne 8f
    ldr w9, [sp, #JV_TYPE]
    cmp w9, #'f'
    cset w0, ne
    b 9f
8:  mov w0, #1
9:  LEAVE

; ================================================================ CatSpawner
.set CA_BOX, 0                          ; f64[6]
.set CA_COUNT, 48
.set CA_TYPE, 52
.set CA_FRAME, 64
cat:
    CENTER CA_FRAME
    CLOCK CS_CAT
    b.gt 9f
    mov w9, #1200
    str w9, [x28, #CS_CAT]
    ldr w9, [x28, #CS_ALIVE]
    cbz w9, 9f
    RB 1
.irp r, w21, w23                        ; 8 to 31 blocks to a side
    RB 24
    add \r, w0, #8
    add x0, x19, #LVL_RNG
    bl _lr_bool
    cmp w0, #0
    cneg \r, \r, ne
.endr
    ldp w9, w22, [x28, #CS_BLOCK]
    ldr w10, [x28, #CS_BLOCK+8]
    add w21, w21, w9
    add w23, w23, w10
    mov x0, x19
    mov w1, w21
    mov w2, w23
    bl around
    cbz w0, 9f
    bl setup
    ldr w0, [x28, #CS_TCAT]
    tbnz w0, #31, 9f
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _spawn_place_ok
    cbz w0, 9f
    mov x0, x19
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _vil_sections
    cmp w0, #2
    b.gt 9f                             ; swamp huts: the running world does not know its structures
    mov x0, x19                         ; more than four beds somebody sleeps in within 48 blocks
    mov w1, w21
    mov w2, w22
    mov w3, w23
    ADR x4, cs_pois
    mov w5, #MAXPOI
    bl _vil_pois
    mov w24, w0
    ADR x25, cs_pois
    mov w26, #0
1:  cbz w24, 3f
    sub w24, w24, #1
    ldp w1, w2, [x25]
    ldr w3, [x25, #8]
    add x25, x25, #12
    sub w9, w1, w21
    sub w10, w2, w22
    sub w11, w3, w23
    mul w9, w9, w9
    madd w9, w10, w10, w9
    madd w9, w11, w11, w9
    cmp w9, #2304
    b.gt 1b
    mov x0, x19
    bl _lvl_get
    STATEREC 9, 0, 10
    ldrh w1, [x9, #ST_BLOCK]
    ldr w0, [x28, #CS_GBEDS]
    bl _tag_has
    add w26, w26, w0
    b 1b
3:  cmp w26, #4
    b.le 9f
    mov w9, #48                         ; and fewer than five cats
    sub w10, w21, w9
    sub w11, w23, w9
    scvtf d0, w10
    sub w10, w22, #8
    scvtf d1, w10
    scvtf d2, w11
    add w10, w21, #49
    add w11, w23, #49
    scvtf d3, w10
    add w10, w22, #9
    scvtf d4, w10
    scvtf d5, w11
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    ldr w9, [x28, #CS_TCAT]
    stp wzr, w9, [sp, #CA_COUNT]
    mov x0, x19
    ADR x1, cat_near
    mov x2, sp
    bl _ent_each
    ldr w0, [sp, #CA_COUNT]
    cmp w0, #5
    b.hs 9f
    mov w0, w21
    mov w1, w22
    mov w2, w23
    bl middle
    movi d3, #0
    ldr w0, [x28, #CS_TCAT]
    mov w1, #RSN_NATURAL
    bl make
9:  LEAVE
; for _ent_each: the cats that touch the box are counted
cat_near:                               ; (EN*, x1 the frame above)
    ldr w9, [x0, #EN_TYPE]
    ldr w10, [x1, #CA_TYPE]
    cmp w9, w10
    b.ne 9f
    ldr w9, [x0, #EN_FLAGS]
    mov w10, #(EF2_ALIVE | EF2_REMOVED)
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
    b.ne 9f
    str x30, [sp, #-16]!
    mov x15, x1
    BOXOF x0
    ldr x30, [sp], #16
    ldp d16, d17, [x15]
    ldp d18, d19, [x15, #16]
    ldp d20, d21, [x15, #32]
    fcmp d0, d19                        ; the least of one below the most of the other
    b.pl 9f
    fcmp d1, d20
    b.pl 9f
    fcmp d2, d21
    b.pl 9f
    fcmp d16, d3
    b.pl 9f
    fcmp d17, d4
    b.pl 9f
    fcmp d18, d5
    b.pl 9f
    ldr w9, [x15, #CA_COUNT]
    add w9, w9, #1
    str w9, [x15, #CA_COUNT]
9:  ret

; ================================================================ VillageSiege
siege:
    CENTER 16
    bl bright
    b.lt 1f
    ADR x9, _spawn_env
    ldr w9, [x9, #SE_RULES]
    and w9, w9, #3
    cmp w9, #3
    b.eq 2f
1:  stp wzr, wzr, [x28, #CS_TONIGHT]
    b 9f
2:  ldr x9, [x19, #LVL_DAYTIME]         ; ClockTimeMarkers.ROLL_VILLAGE_SIEGE
    mov x10, #24000
    sdiv x11, x9, x10
    msub x9, x11, x10, x9
    mov x10, #18000
    cmp x9, x10
    b.ne 3f
    RB 10
    cmp w0, #0
    cset w9, eq
    str w9, [x28, #CS_TONIGHT]
3:  ldp w9, w10, [x28, #CS_TONIGHT]
    cbz w9, 9f
    cbnz w10, 6f
    ldr w9, [x28, #CS_SPECT]            ; tryToSetupSiege
    cbnz w9, 9f
    ldp w21, w22, [x28, #CS_BLOCK]
    ldr w23, [x28, #CS_BLOCK+8]
    mov x0, x19
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _vil_sections
    cmp w0, #1
    b.gt 9f
    mov w1, w21
    mov w2, w22
    mov w3, w23
    ldr w4, [x28, #CS_GSIEGE]
    bl tagged
    cbnz w0, 9f
    mov w24, #10
4:  add x0, x19, #LVL_RNG
    bl _lr_float
    ADR x9, cs_tau
    ldr s1, [x9]
    fmul s0, s0, s1
    fcvt d8, s0
    fmov d0, d8
    bl _jm_cos
    bl floor32
    add w25, w21, w0
    fmov d0, d8
    bl _jm_sin
    bl floor32
    add w26, w23, w0
    mov w0, w25
    mov w1, w26
    mov x2, sp
    bl siege_spot
    cbz w0, 5f
    stp w25, w22, [x28, #CS_SPOT]
    str w26, [x28, #CS_SPOT+8]
    mov w9, #20
    stp w9, wzr, [x28, #CS_ZOMBIES]
    b 51f
5:  subs w24, w24, #1
    b.ne 4b
51: mov w9, #1                          ; also when no place was found
    str w9, [x28, #CS_SETUP]
6:  ldr w9, [x28, #CS_NEXT]
    cmp w9, #0
    b.le 7f
    sub w9, w9, #1
    str w9, [x28, #CS_NEXT]
    b 9f
7:  mov w9, #2
    str w9, [x28, #CS_NEXT]
    ldr w9, [x28, #CS_ZOMBIES]
    cmp w9, #0
    b.gt 8f
    str wzr, [x28, #CS_TONIGHT]
    b 9f
8:  sub w9, w9, #1
    str w9, [x28, #CS_ZOMBIES]
    ldr w0, [x28, #CS_SPOT]
    ldr w1, [x28, #CS_SPOT+8]
    mov x2, sp
    bl siege_spot
    cbz w0, 9f
    movi d0, #0                         ; it is finalized at the world's origin, and only then stands at its place
    movi d1, #0
    movi d2, #0
    movi d3, #0
    ldr w0, [x28, #CS_TZOMBIE]
    mov w1, #RSN_EVENT
    bl make
    cbz x0, 9f
    mov x20, x0
    bl facing
    mov x0, x20
    bl turn
    ldp w0, w1, [sp]
    ldr w2, [sp, #8]
    bl middle
    stp d0, d1, [x20, #EN_PREV]
    str d2, [x20, #EN_PREV+16]
    mov x0, x20
    bl _ent_set_pos
9:  LEAVE
; floor32(s0) -> w0 floor(s0 * 32). Leaf
floor32:
    mov w9, #0x42000000
    fmov s1, w9
    fmul s0, s0, s1
    fcvtms w0, s0
    ret
; siege_spot(x19, w0 x, w1 z, x2 i32 out[3]) -> w0 1: findRandomSpawnPos
siege_spot:
    CENTER
    mov w20, w0
    mov w21, w1
    mov x22, x2
    bl setup
    mov w23, #10
1:  RB 16
    add w24, w20, w0
    sub w24, w24, #8
    RB 16
    add w25, w21, w0
    sub w25, w25, #8
    mov x0, x19
    mov w1, w24
    mov w2, w25
    bl _lvl_loaded
    cbz w0, 2f
    mov x0, x19
    mov w1, w24
    mov w2, w25
    ADR x9, _spawn_surface_fn
    ldr x9, [x9]
    blr x9
    mov w26, w0
    mov x0, x19
    mov w1, w24
    mov w2, w26
    mov w3, w25
    bl _vil_sections
    cmp w0, #1
    b.gt 2f
    ldr w0, [x28, #CS_TZOMBIE]
    mov w1, w24
    mov w2, w26
    mov w3, w25
    mov w4, #RSN_EVENT
    bl _spawn_rules
    cbz w0, 2f
    stp w24, w26, [x22]
    str w25, [x22, #8]
    mov w0, #1
    LEAVE
2:  subs w23, w23, #1
    b.ne 1b
    mov w0, #0
    LEAVE

; ================================================================ WanderingTraderSpawner
.set TR_REF, 0                          ; i32[3] what it walks to: a bell or the player
.set TR_POS, 16                         ; i32[3]
trader:
    CENTER 32
    ldr w9, [x28, #CS_RTRADER]
    bl rule
    cbz w0, 9f
    ldr w9, [x28, #CS_LOADED]
    cbnz w9, 1f
    bl trader_load
1:  CLOCK CS_TICKS
    b.gt 9f
    mov w10, #1200
    str w10, [x28, #CS_TICKS]
    mov w11, #1
    str w11, [x28, #CS_DIRTY]
    ldr w9, [x28, #CS_DELAY]
    sub w9, w9, w10
    str w9, [x28, #CS_DELAY]
    cmp w9, #0
    b.gt 9f
    mov w9, #24000
    str w9, [x28, #CS_DELAY]
    ldr w20, [x28, #CS_CHANCE]
    add w9, w20, #25
    mov w10, #25
    cmp w9, w10
    csel w9, w9, w10, gt
    mov w10, #75
    cmp w9, w10
    csel w9, w9, w10, lt
    str w9, [x28, #CS_CHANCE]
    RB 100
    cmp w0, w20
    b.gt 9f
    ldr w9, [x28, #CS_ALIVE]            ; nobody lives: that counts as a visit
    cbz w9, 8f
    RB 1
    RB 10
    cbnz w0, 9f
    ldr x9, [x28, #CS_BLOCK]
    ldr w10, [x28, #CS_BLOCK+8]
    str x9, [sp, #TR_REF]
    str w10, [sp, #TR_REF+8]
    mov x0, x19
    add x1, sp, #TR_REF
    bl bell
    add x0, sp, #TR_REF
    mov w1, #48
    add x2, sp, #TR_POS
    bl near
    cbz w0, 9f
    bl _spawn_state_table               ; hasEnoughSpace: nothing with a collision shape in 2 by 3 by 2
    mov x20, x0
    mov w21, #0
2:  ldp w1, w2, [sp, #TR_POS]
    ldr w3, [sp, #TR_POS+8]
    and w9, w21, #1
    add w1, w1, w9
    ubfx w9, w21, #1, #1
    add w3, w3, w9
    add w2, w2, w21, lsr #2
    mov x0, x19
    bl _lvl_get
    ldr x9, [x20, w0, uxtw #3]
    tbnz x9, #SB_COLL, 9f
    add w21, w21, #1
    cmp w21, #12
    b.lo 2b
    ldp w1, w2, [sp, #TR_POS]
    ldr w3, [sp, #TR_POS+8]
    ldr w4, [x28, #CS_GVOID]
    bl tagged
    cbnz w0, 9f
    bl facing
    ldp w0, w1, [sp, #TR_POS]
    ldr w2, [sp, #TR_POS+8]
    fmov s7, s3
    bl middle
    fmov s3, s7
    ldr w0, [x28, #CS_TTRADER]
    mov w1, #RSN_EVENT
    bl make
    cbz x0, 9f
    mov x20, x0
    ADR x9, _csp_llama_fn
    ldr x9, [x9]
    cbz x9, 4f
    mov w21, #2                         ; two llamas on its leads
3:  ldp d0, d1, [x20, #EN_POS]
    ldr d2, [x20, #EN_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    stp w9, w10, [sp, #TR_POS]
    str w11, [sp, #TR_POS+8]
    add x0, sp, #TR_POS
    mov w1, #4
    add x2, sp, #TR_POS
    bl near
    cbz w0, 31f
    bl facing
    ldp w0, w1, [sp, #TR_POS]
    ldr w2, [sp, #TR_POS+8]
    fmov s7, s3
    bl middle
    fmov s3, s7
    mov x0, x19
    mov x1, x20
    ADR x9, _csp_llama_fn
    ldr x9, [x9]
    blr x9
31: subs w21, w21, #1
    b.ne 3b
4:  mov x0, x20
    add x1, sp, #TR_REF
    bl _trd_visit
8:  mov w9, #25
    str w9, [x28, #CS_CHANCE]
9:  LEAVE
.zerofill __DATA,__common,_csp_llama_fn,8,3     ; fn(LVL*, EN *trader, d0-d2 place, s3 yaw) or 0: a grown trader llama on its lead
.globl _csp_llama_fn

; near(x19 LVL*, x0 const i32 ref[3], w1 radius, x2 i32 out[3]) -> w0 1: findSpawnPositionNear
near:
    CENTER
    ldr w20, [x0]
    ldr w21, [x0, #8]
    mov w22, w1
    mov x23, x2
    bl setup
    mov w24, #10
1:  add x0, x19, #LVL_RNG
    lsl w1, w22, #1
    bl _lr_bound
    add w25, w20, w0
    sub w25, w25, w22
    add x0, x19, #LVL_RNG
    lsl w1, w22, #1
    bl _lr_bound
    add w26, w21, w0
    sub w26, w26, w22
    mov x0, x19
    mov w1, w25
    mov w2, w26
    bl _lvl_loaded
    cbz w0, 2f
    mov x0, x19
    mov w1, w25
    mov w2, w26
    bl top
    mov w27, w0
    ldr w0, [x28, #CS_TTRADER]
    mov w1, w25
    mov w2, w27
    mov w3, w26
    bl _spawn_place_ok
    cbz w0, 2f
    stp w25, w27, [x23]
    str w26, [x23, #8]
    mov w0, #1
    LEAVE
2:  subs w24, w24, #1
    b.ne 1b
    mov w0, #0
    LEAVE

; bell(LVL*, x1 i32 pos[3]): PoiManager.find: the first bell within 48 blocks of pos goes there, or it stays. Chunks from
; the north-west, x fastest; their sections from the bottom; inside a section the order of a java.util.HashSet
.set BE_R2, 2304
bell:
    ENTER 16
    mov x19, x0
    mov x20, x1
    ADR x28, cs
    ldr w9, [x28, #CS_NBELL]
    cbz w9, 9f
    mov w21, #-4                        ; dz
1:  mov w22, #-4                        ; dx
2:  ldr w9, [x20]
    ldr w10, [x20, #8]
    asr w9, w9, #4
    asr w10, w10, #4
    add w23, w9, w22
    add w24, w10, w21
    mov x0, x19
    mov w1, w23
    mov w2, w24
    bl _lvl_chunk
    cbz x0, 6f
    ldr w9, [x0, #CH_STATE]
    cmp w9, #CS_GENERATED
    b.lo 6f
    mov x25, x0
    mov w26, #0                         ; which section
3:  ldr w9, [x19, #LVL_MINY]
    add w9, w9, w26, lsl #4             ; its lowest block
    ldr w10, [x25, #CH_MAXY]
    cmp w9, w10
    b.gt 6f
    ldr w11, [x19, #LVL_HEIGHT]
    cmp w11, w26, lsl #4
    b.le 6f
    add x0, x25, #CH_BLOCKS
    add x0, x0, x26, lsl #13
    bl count_bells
    cbz w0, 5f
    mov w10, #16                        ; the size of the table
4:  lsl w11, w0, #2
    add w12, w10, w10, lsl #1
    cmp w11, w12
    b.ls 41f
    lsl w10, w10, #1
    b 4b
41: sub w10, w10, #1                    ; the least bucket, the first of equals
    mov w11, #-1                        ; best bucket (unsigned: none)
    mov w12, #0                         ; cell
    ldp w13, w14, [x28, #CS_BELL]
    ldr w17, [x19, #LVL_MINY]
    add w17, w17, w26, lsl #4
    add x16, x25, #CH_BLOCKS
    add x16, x16, x26, lsl #13
42: ldrh w15, [x16, w12, uxtw #1]
    sub w15, w15, w13
    cmp w15, w14
    b.hs 44f
    and w1, w12, #15
    add w1, w1, w23, lsl #4
    ubfx w3, w12, #4, #4
    add w3, w3, w24, lsl #4
    add w2, w17, w12, lsr #8
    ldp w4, w5, [x20]
    ldr w6, [x20, #8]
    sub w4, w4, w1
    sub w5, w5, w2
    sub w6, w6, w3
    mul w4, w4, w4
    madd w4, w5, w5, w4
    madd w4, w6, w6, w4
    cmp w4, #BE_R2
    b.gt 44f
    lsl w4, w3, #5                      ; Vec3i.hashCode: (y + z * 31) * 31 + x
    sub w4, w4, w3
    add w4, w4, w2
    lsl w5, w4, #5
    sub w4, w5, w4
    add w4, w4, w1
    eor w4, w4, w4, lsr #16
    and w4, w4, w10
    cmp w4, w11
    b.hs 44f
    mov w11, w4
    stp w1, w2, [sp]
    str w3, [sp, #8]
44: add w12, w12, #1
    cmp w12, #4096
    b.lo 42b
    cmn w11, #1
    b.eq 5f
    ldr x9, [sp]
    ldr w10, [sp, #8]
    str x9, [x20]
    str w10, [x20, #8]
    b 9f
5:  add w26, w26, #1
    b 3b
6:  add w22, w22, #1
    cmp w22, #4
    b.le 2b
    add w21, w21, #1
    cmp w21, #4
    b.le 1b
9:  LEAVE
; count_bells(x0 const u16[4096]) -> w0 how many. Leaf, x28 cs
count_bells:
    ldp w9, w10, [x28, #CS_BELL]
    dup v0.8h, w9
    dup v1.8h, w10
    movi v2.2d, #0
    mov w11, #4096/32
1:  ldp q4, q5, [x0], #32
    ldp q6, q7, [x0], #32
.irp n, 4, 5, 6, 7
    sub v\n\().8h, v\n\().8h, v0.8h
    cmhi v\n\().8h, v1.8h, v\n\().8h
.endr
    add v4.8h, v4.8h, v5.8h             ; -1 for each
    add v6.8h, v6.8h, v7.8h
    add v4.8h, v4.8h, v6.8h
    sub v2.8h, v2.8h, v4.8h
    subs w11, w11, #1
    b.ne 1b
    uaddlv s0, v2.8h
    fmov w0, s0
    ret

; ================================================================ data/minecraft/wandering_trader.dat
.set PATHCAP, 1024
.zerofill __DATA,__bss,cs_path,PATHCAP,3
.zerofill __DATA,__bss,cs_dir,PATHCAP,3
trader_load:
    CENTER NV_SIZE*3+16
    mov w9, #1
    str w9, [x28, #CS_LOADED]
    str wzr, [x28, #CS_DIRTY]
    mov w9, #24000
    mov w10, #25
    stp w9, w10, [x28, #CS_DELAY]
    ADR x0, cs_dir
    mov x1, #PATHCAP
    mov w2, #SP_DATA
    mov x3, #0
    bl _save_path
    ADR x0, cs_path
    mov x1, #PATHCAP
    mov w2, #SP_DATA
    CSTR x3, "wandering_trader.dat"
    bl _save_path
    tbnz w0, #31, 9f
    ADR x0, cs_path
    add x1, sp, #NV_SIZE*3
    bl _rt_read_file
    cbz x0, 9f
    mov x21, x0
    ldr x1, [sp, #NV_SIZE*3]
    add x2, sp, #NV_SIZE*3+8
    mov x3, #0x100000
    bl _nbt_inflate
    mov x22, x0
    mov x0, x21
    bl _rt_free
    cbz x22, 9f
    mov x0, sp
    mov x1, x22
    ldr x2, [sp, #NV_SIZE*3+8]
    bl _nbtr_root
    cbz w0, 8f
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "data"
    bl _nbtr_get
    cbz w0, 8f
.macro LOADINT name, off
    add x0, sp, #NV_SIZE*2
    add x1, sp, #NV_SIZE
    CSTR x2, "\name"
    bl _nbtr_get
    cmp w0, #3                          ; an Int and nothing else
    b.ne 81f
    add x0, sp, #NV_SIZE*2
    bl _nbtr_int
    str w0, [x28, #\off]
81:
.endm
    LOADINT "spawn_delay", CS_DELAY
    LOADINT "spawn_chance", CS_CHANCE
8:  mov x0, x22
    bl _rt_free
9:  LEAVE

FN _csp_save
    CENTER NW_SIZE+16
    ldp w9, w10, [x28, #CS_LOADED]
    cbz w9, 9f
    cbz w10, 9f
    ADR x9, cs_path
    ldrb w9, [x9]
    cbz w9, 9f
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "data"
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "spawn_delay"
    ldrsw x2, [x28, #CS_DELAY]
    bl _nbtw_int
    mov x0, sp
    CSTR x1, "spawn_chance"
    ldrsw x2, [x28, #CS_CHANCE]
    bl _nbtw_int
    mov x0, sp
    bl _nbtw_end
    mov x0, sp
    CSTR x1, "DataVersion"
    mov w2, #DATA_VERSION
    bl _nbtw_int
    mov x0, sp
    bl _nbtw_end
    ldp x0, x1, [sp, #NW_BUF]
    add x2, sp, #NW_SIZE
    mov w3, #1
    mov x4, #0
    bl _nbt_deflate
    mov x19, x0
    mov x0, sp
    bl _nbtw_free
    cbz x19, 9f
    ADR x0, cs_dir
    bl _rt_mkdirs
    ADR x0, cs_path
    mov x1, x19
    ldr x2, [sp, #NW_SIZE]
    bl _rt_write_file
    mov w20, w0
    mov x0, x19
    bl _rt_free
    cbnz w20, 9f
    str wzr, [x28, #CS_DIRTY]
9:  LEAVE

; ================================================================ the start, the end, the tick
FN _csp_leave
    ADR x9, cs
    stp wzr, wzr, [x9, #CS_LOADED]
    mov w10, #1200
    str w10, [x9, #CS_TICKS]
    stp wzr, wzr, [x9, #CS_PATROL]
    stp wzr, wzr, [x9, #CS_TONIGHT]
    stp wzr, wzr, [x9, #CS_ZOMBIES]
    ADR x9, cs_path
    strb wzr, [x9]
    ret

.section __DATA,__const
.p2align 3
.macro LOOKED fn, off, name
    .section __TEXT,__cstring,cstring_literals
881: .asciz "minecraft:\name"
    .section __DATA,__const
    .quad \fn, \off, 881b
.endm
cs_ids:
    LOOKED _ent_find, CS_TTRADER, "wandering_trader"
    LOOKED _ent_find, CS_TCAT, "cat"
    LOOKED _ent_find, CS_TZOMBIE, "zombie"
    LOOKED _ent_find, CS_TPILLAGER, "pillager"
    LOOKED _blk_find, CS_BELL, "bell"
    .quad 0
.text
FN _csp_init
    CENTER
    ldr w9, [x28, #CS_READY]
    cbnz w9, 9f
    ADR x19, cs_ids
1:  ldp x20, x21, [x19], #16
    cbz x20, 2f
    ldr x0, [x19], #8
    blr x20
    str w0, [x28, x21]
    b 1b
2:  CSTR x0, "spawn_patrols"
    bl _rule_find
    str w0, [x28, #CS_RPATROL]
    CSTR x0, "spawn_wandering_traders"
    bl _rule_find
    str w0, [x28, #CS_RTRADER]
.macro TAGGED reg, name, off
    mov w0, #\reg
    CSTR x1, "minecraft:\name"
    bl _tag_find
    str w0, [x28, #\off]
.endm
    TAGGED 0, "beds", CS_GBEDS
    TAGGED 4, "without_zombie_sieges", CS_GSIEGE
    TAGGED 4, "without_wandering_trader_spawns", CS_GVOID
    bl _spawn_state_table               ; the states of a bell stand together
    ldr w20, [x28, #CS_BELL]
    mov w9, #0
    mov w10, #-1
    mov w11, #0
3:  cmp w9, w1
    b.hs 4f
    STATEREC 12, 9, 13
    ldrh w12, [x12, #ST_BLOCK]
    cmp w12, w20
    b.ne 31f
    cmn w10, #1
    csel w10, w9, w10, eq
    add w11, w11, #1
31: add w9, w9, #1
    b 3b
4:  stp w10, w11, [x28, #CS_BELL]
    bl _csp_leave
    mov w9, #1
    str w9, [x28, #CS_READY]
9:  LEAVE

FN _csp_tick
    CENTER
    mov x19, x0
    ldr w9, [x28, #CS_READY]
    cbz w9, 9f
    ldr w9, [x19, #LVL_DIM]
    cbnz w9, 9f
    ADR x9, _spawn_env
    ldr w9, [x9, #SE_RULES]
    tbz w9, #0, 9f                      ; spawn_mobs
    ldp d0, d1, [x1, #PL_POS]
    ldr d2, [x1, #PL_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    stp w9, w10, [x28, #CS_BLOCK]
    str w11, [x28, #CS_BLOCK+8]
    ADR x9, _sv_dead
    ldr w9, [x9]
    cmp w9, #0
    cset w9, eq
    ldr w10, [x1, #PL_MODE]
    cmp w10, #GM_SPECTATOR
    cset w10, eq
    stp w9, w10, [x28, #CS_ALIVE]
    bl trader
    bl patrol
    bl cat
    bl siege
9:  LEAVE
