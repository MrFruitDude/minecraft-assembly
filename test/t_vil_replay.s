; Horizon's villagers and iron golems tick by tick against the whole game: every module as it is linked, with an entry of
; its own instead of main.s. The recording is build/fixtures2/vil_trace.txt.gz (docs/oracle/villager.md), the scenes are
; docs/oracle/villager.scn. test/vil_replay.sh packs both, links and runs. The world is built as in t_animal_land.s.
; Compared in every tick, bit for bit: position, motion, turn, health, age, the state of the mob's own random; of a villager
; also activity, profession, level, food, experience, reputation, sleep and what it carries.
.include "test.inc"
.include "parity.inc"
.set AI_DEFS_ONLY, 1
.include "../aicore.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.set VILLAGER_DEFS_ONLY, 1
.include "../villager.s"
.set R, 6                               ; chunks around the middle, as in the probe
.set P_AGE, EN_DATA0+12
.set NW_SIZE, 32
.set NV_SIZE, 48
.set MOBS, 64
.ifndef BX_LVL
.set BX_LVL, 80                          ; blk.inc
.endif
; vilbrain.s
.set BR_ACT, 8
.set BR_LIVE, 44
.set BR_ASLEEP, 208
.set BR_M, 256
.set M_SIZE, 64
.set M_TTL, 0
.set M_ON, 8
.set M_X, 12
.set M_V, 16
.set M_COUNT, 29
; a packed scene: its head, blocks of SB_SIZE, mobs of SM_SIZE, hits of 16, rows of R_SIZE
.set SC_N, 0
.set SC_TICKS, 4
.set SC_TIME, 8
.set SC_FLAGS, 12                       ; 1 rain, 2 thunder, 4 creative, 8 it has a player, 16 the day goes on
.set SC_DIFF, 16
.set SC_BLOCKS, 20
.set SC_MOBS, 24
.set SC_HITS, 28
.set SC_ROWS, 32
.set SC_PLAYER, 40
.set SC_NAME, 64
.set SC_HAND, 128
.set SC_SIZE, 192
.set SB_TICK, 24                        ; 0 = there from the start
.set SB_STATE, 32
.set SB_SIZE, 160
.set SM_POS, 40
.set SM_YAW, 64
.set SM_SEED, 68
.set SM_FLAGS, 72                       ; 1 without AI, 2 a villager
.set SM_NBT, 80
.set SM_SIZE, 592
.set R_FLAGS, 12                        ; 4 gone
.set R_POS, 16
.set R_VEL, 40
.set R_YAW, 64
.set R_HP, 80
.set R_AGE, 84
.set R_RNG, 88
.set R_ACT, 96
.set R_PROF, 100
.set R_LEVEL, 104
.set R_FOOD, 108
.set R_XP, 112
.set R_REP, 116
.set R_SLEEP, 120
.set R_CARRY, 124
.set R_MEMS, 128                       ; bit n: it remembers slot n
.set R_SIZE, 160
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,mobs,MOBS*8,3
.zerofill __DATA,__bss,known,4,2        ; of mobs
.zerofill __DATA,__bss,layer,16,2
.zerofill __DATA,__bss,near9,72,3
.zerofill __DATA,__bss,vtype,8,2        ; villager, iron golem
.zerofill __DATA,__bss,phit,4,2
.section __DATA,__const
.p2align 2
memmask: .long 0x17efe0ff               ; MASK of vil_scenes.py: the lists are not compared
.section __TEXT,__const
layers: .asciz "minecraft:bedrock"
        .asciz "minecraft:dirt"
        .asciz "minecraft:dirt"
        .asciz "minecraft:grass_block"
.p2align 3
uuid:   .long 0, 0x1234, 0, 0x5678      ; as NBT has it
memnames:
        .ascii "home    job     meet    pot     golem   slept   woken   worked  second  mobs    visible babies  players vplayer aplayer walk    "
        .ascii "look    interactbreed   path    doors   bed     hurt    hurtby  hostile hide    bell    item    noreach "
.p2align 2
; what is compared: offset in the row, bits (1 a float, 4 or 8 bytes), name
.macro FIELD off, size, name
    .long \off, \size
    .asciz "\name"
    .balign 16
.endm
.p2align 4
fields:
    FIELD R_ACT, 4, "activit"
    FIELD R_RNG, 8, "random"
    FIELD R_POS, 9, "x"
    FIELD R_POS+8, 9, "y"
    FIELD R_POS+16, 9, "z"
    FIELD R_VEL, 9, "vel x"
    FIELD R_VEL+8, 9, "vel y"
    FIELD R_VEL+16, 9, "vel z"
    FIELD R_YAW, 5, "yaw"
    FIELD R_YAW+4, 5, "pitch"
    FIELD R_YAW+8, 5, "head"
    FIELD R_YAW+12, 5, "body"
    FIELD R_HP, 5, "health"
    FIELD R_AGE, 4, "age"
    FIELD R_PROF, 4, "job"
    FIELD R_LEVEL, 4, "level"
    FIELD R_FOOD, 4, "food"
    FIELD R_XP, 4, "xp"
    FIELD R_REP, 4, "reputat"
    FIELD R_SLEEP, 4, "asleep"
    FIELD R_CARRY, 4, "carries"
    FIELD R_MEMS, 6, "remembe"
    .long 0, 0
.text

; land(): the flat world of the probe, lit by nobody yet
land:
    ENTER
    mov w19, #-R
1:  mov w20, #-R
2:  mov w0, w19
    mov w1, w20
    bl _world_remove
    bl _chunk_free
    mov w0, w19
    mov w1, w20
    bl _chunk_new
    mov x21, x0
    mov w9, #CS_LIT
    str w9, [x21, #CH_STATE]
    bl _world_insert
    mov w22, #0
3:  mov w23, #0
4:  ADR x0, _lvl_main
    and w9, w23, #15
    add w1, w9, w19, lsl #4
    sub w2, w22, #64
    lsr w9, w23, #4
    add w3, w9, w20, lsl #4
    ADR x9, layer
    ldr w4, [x9, w22, uxtw #2]
    bl _lvl_put
    add w23, w23, #1
    cmp w23, #256
    b.lo 4b
    add w22, w22, #1
    cmp w22, #4
    b.lo 3b
    mov w9, #BIOME_PLAINS
    dup v0.16b, w9
    add x10, x21, #CH_BIOME
    mov w11, #16
5:  str q0, [x10], #16
    subs w11, w11, #1
    b.ne 5b
    add w20, w20, #1
    cmp w20, #R
    b.le 2b
    add w19, w19, #1
    cmp w19, #R
    b.le 1b
    LEAVE

; light(): every chunk but the outermost
light:
    ENTER
    mov w19, #-R+1
1:  mov w20, #-R+1
2:  ADR x21, near9
    mov w22, #0
3:  mov w9, #3
    udiv w10, w22, w9
    msub w11, w10, w9, w22
    add w0, w19, w11
    sub w0, w0, #1
    add w1, w20, w10
    sub w1, w1, #1
    bl _world_get_chunk
    str x0, [x21, w22, uxtw #3]
    add w22, w22, #1
    cmp w22, #9
    b.lo 3b
    mov x0, x21
    bl _light_chunk
    add w20, w20, #1
    cmp w20, #R
    b.lt 2b
    add w19, w19, #1
    cmp w19, #R
    b.lt 1b
    LEAVE

; build(const SB*, w1 UPD_* flags, -1 = while the world is made): a box of one state
build:
    ENTER
    mov x19, x0
    mov w25, w1
    add x0, x19, #SB_STATE
    bl _st_find
    mov w20, w0
    cmn w0, #1
    b.ne 1f
    add x0, x19, #SB_STATE
    bl _puts
    CSTR x0, "replay: unknown block"
    bl _rt_panic
1:  ldr w21, [x19]
2:  ldr w22, [x19, #4]
3:  ldr w23, [x19, #8]
4:  ADR x0, _lvl_main
    mov w1, w21
    mov w2, w22
    mov w3, w23
    mov w4, w20
    tbz w25, #31, 5f
    bl _lvl_put
    b 6f
5:  mov w5, w25                         ; the probe has no neighbours that answer and no loot
    bl _lvl_raw_set
6:  add w23, w23, #1
    ldr w9, [x19, #20]
    cmp w23, w9
    b.le 4b
    add w22, w22, #1
    ldr w9, [x19, #16]
    cmp w22, w9
    b.le 3b
    add w21, w21, #1
    ldr w9, [x19, #12]
    cmp w21, w9
    b.le 2b
    LEAVE

; person(const SC*): the player, who never moves
person:
    ENTER
    mov x19, x0
    ldp d0, d1, [x19, #SC_PLAYER]
    ldr d2, [x19, #SC_PLAYER+16]
    ADR x9, pl
    stp d0, d1, [x9, #PL_POS]
    str d2, [x9, #PL_POS+16]
    stp d0, d1, [x9, #PL_PREV]
    str d2, [x9, #PL_PREV+16]
    MOV32 w10, 0x3fcf5c29               ; 1.62
    str w10, [x9, #PL_EYE]
    ldr w12, [x19, #SC_FLAGS]
    ubfx w12, w12, #2, #1
    mov w13, #GM_CREATIVE
    cmp w12, #0
    csel w13, w13, wzr, ne
    str w13, [x9, #PL_MODE]
    ADR x20, _ai_player
    movi v3.2d, #0
    mov x10, x20
    mov w11, #10
1:  str q3, [x10], #16
    subs w11, w11, #1
    b.ne 1b
    mov w10, #(TIF_ALIVE | TIF_PLAYER | TIF_PRESENT)
    orr w10, w10, w12, lsl #2           ; TIF_CREATIVE
    str w10, [x20, #PV_FLAGS]
    fmov s3, #20.0
    str s3, [x20, #PV_HEALTH]
    str d0, [x20, #PV_POS]
    str d1, [x20, #PV_POS+8]
    str d2, [x20, #PV_POS+16]
    MOV64 x10, 0x3fd3333333333333       ; 0.3
    fmov d4, x10
    MOV64 x10, 0x3ffccccccccccccd       ; 1.8
    fmov d5, x10
    fsub d16, d0, d4
    fadd d17, d0, d4
    fsub d18, d2, d4
    fadd d19, d2, d4
    fadd d20, d1, d5
    stp d16, d1, [x20, #PV_BOX]
    stp d18, d17, [x20, #PV_BOX+16]
    stp d20, d19, [x20, #PV_BOX+32]
    MOV32 w10, 0x3fcf5c29
    fmov s6, w10
    fcvt d6, s6
    fadd d6, d1, d6
    str d6, [x20, #PV_EYEY]
    fmov d6, #1.0
    str d6, [x20, #PV_VIS]
    ADR x10, _lvl_main
    str x10, [x20, #PV_LEVEL]
    MOV32 w10, 0x7fffffff
    str w10, [x20, #PV_ID]
    ldrb w9, [x19, #SC_HAND]
    cbz w9, 2f
    add x0, x19, #SC_HAND
    bl _item_find
    str w0, [x20, #PV_MAIN]
2:  LEAVE

; place(const SM*) -> x0 EN*
place:
    ENTER NW_SIZE+NV_SIZE
    mov x19, x0
    bl _ent_find
    mov w1, w0
    ADR x0, _lvl_main
    ldp d0, d1, [x19, #SM_POS]
    ldr d2, [x19, #SM_POS+16]
    bl _ent_spawn
    cbnz x0, 1f
    mov x0, x19
    bl _puts
    CSTR x0, "replay: unknown mob"
    bl _rt_panic
1:  mov x20, x0
    ldr w9, [x19, #SM_YAW]
    str w9, [x20, #EN_YAW]
    str w9, [x20, #EN_PYAW]
    str w9, [x20, #EN_HEADYAW]
    str w9, [x20, #EN_BODYYAW]
    ldr w9, [x20, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x20, #EN_FLAGS]
    ldr w21, [x19, #SM_FLAGS]
    tbz w21, #0, 2f
    ldr w9, [x20, #E_PF]
    orr w9, w9, #PF_NOAI
    str w9, [x20, #E_PF]
2:  tbz w21, #1, 3f
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    add x0, x19, #SM_NBT
    mov x1, sp
    bl _snbt_compound
    cbz w0, 8f
    add x0, sp, #NW_SIZE
    ldp x1, x2, [sp]
    bl _nbtr_root
    cbz w0, 8f
    mov x0, x20
    add x1, sp, #NW_SIZE
    bl _vil_nbt_read
3:  mov x0, x20
    ldr w1, [x19, #SM_SEED]
    bl seed
    mov x0, x20
    LEAVE
8:  add x0, x19, #SM_NBT
    bl _puts
    CSTR x0, "replay: its data do not parse"
    bl _rt_panic

; seed(EN*, w1): its own random, and a villager's brain made from it
seed:
    ENTER
    mov x19, x0
    mov w20, w1
    add x0, x0, #EN_RNG
    sxtw x1, w1
    bl _lr_seed
    ldr w9, [x19, #EN_TYPE]
    ADR x10, vtype
    ldr w10, [x10]
    cmp w9, w10
    b.ne 9f
    mov x0, x19
    sxtw x1, w20
    bl _vbr_start
9:  LEAVE

; row(EN*, out): the mob as the recording has it
row:
    ENTER
    mov x19, x0
    mov x20, x1
    ldp x9, x10, [x0, #EN_POS]
    ldr x11, [x0, #EN_POS+16]
    stp x9, x10, [x1, #R_POS]
    str x11, [x1, #R_POS+16]
    ldp x9, x10, [x0, #EN_VEL]
    ldr x11, [x0, #EN_VEL+16]
    stp x9, x10, [x1, #R_VEL]
    str x11, [x1, #R_VEL+16]
    ldr w9, [x0, #EN_YAW]
    ldr w10, [x0, #EN_PITCH]
    stp w9, w10, [x1, #R_YAW]
    ldr w9, [x0, #EN_HEADYAW]
    ldr w10, [x0, #EN_BODYYAW]
    stp w9, w10, [x1, #R_YAW+8]
    ldr w9, [x0, #EN_HEALTH]
    str w9, [x1, #R_HP]
    ldr x9, [x0, #EN_RNG]
    str x9, [x1, #R_RNG]
    str wzr, [x1, #R_MEMS]
    str wzr, [x1, #R_AGE]
    mov w9, #-2
    stp w9, wzr, [x1, #R_ACT]
    stp xzr, xzr, [x1, #R_LEVEL]
    stp wzr, wzr, [x1, #R_SLEEP]
    ldr w9, [x0, #EN_TYPE]
    ADR x10, vtype
    ldr w10, [x10]
    cmp w9, w10
    b.ne 9f
    ldr w9, [x0, #P_AGE]
    str w9, [x1, #R_AGE]
    ldrb w9, [x0, #P_VAR2]
    ldrb w10, [x0, #P_COLOR]
    cmp w10, #0
    csinc w10, w10, wzr, ne
    stp w9, w10, [x1, #R_PROF]
    bl _vil_data
    mov x21, x0
    ldr w9, [x0, #TD_FOOD]
    ldr w10, [x0, #TD_XP]
    stp w9, w10, [x20, #R_FOOD]
    mov w12, #0
    ldr w9, [x0, #TD_INVN]
    add x10, x0, #TD_INV
1:  cbz w9, 2f
    ldr w11, [x10, #SK_COUNT]
    add w12, w12, w11
    add x10, x10, #SK_SIZE
    sub w9, w9, #1
    b 1b
2:  str w12, [x20, #R_CARRY]
    mov x0, x19
    bl _vil_reputation
    str w0, [x20, #R_REP]
    mov x0, x19
    bl _vbr_asleep
    cmp w0, #0
    cset w0, ne
    str w0, [x20, #R_SLEEP]
    ldr x9, [x21, #TD_BR]
    ldr w10, [x9, #BR_ACT]
    str w10, [x20, #R_ACT]
    ; the lists are left out: Horizon's are there and empty, or not there
    add x9, x9, #BR_M
    mov w10, #0
    mov w14, #0
3:  ldr w11, [x9, #M_ON]
    cmp w11, #0
    cset w11, ne
    lsl w11, w11, w10
    orr w14, w14, w11
    add x9, x9, #M_SIZE
    add w10, w10, #1
    cmp w10, #M_COUNT
    b.lo 3b
    ADR x9, memmask
    ldr w13, [x9]
    and w14, w14, w13
    str w14, [x20, #R_MEMS]
9:  LEAVE

; memories(EN*): what a villager remembers, for whoever looks for the mistake
memories:
    ENTER 80
    bl _vil_data
    ldr x19, [x0, #TD_BR]
    cbz x19, 9f
    add x19, x19, #BR_M
    ADR x20, memnames
    mov w21, #M_COUNT
1:  ldr w9, [x19, #M_ON]
    cbz w9, 2f
    ldr x9, [x19, #M_TTL]
    ldr w10, [x19, #M_X]
    ldp w11, w12, [x19, #M_V]
    ldp w13, w14, [x19, #M_V+8]
    ldp w15, w16, [x19, #M_V+16]
    sxtw x11, w11
    sxtw x12, w12
    sxtw x13, w13
    stp x20, x9, [sp]
    stp x10, x11, [sp, #16]
    stp x12, x13, [sp, #32]
    stp x14, x15, [sp, #48]
    str x16, [sp, #64]
    CSTR x0, "      ours   %.8s for %llx kind %d: %d %d %d  %x %x %x\n"
    bl _printf
2:  add x19, x19, #M_SIZE
    add x20, x20, #8
    subs w21, w21, #1
    b.ne 1b
9:  LEAVE

; compare(const row *ours, const row *theirs, SC*, EN*) -> 1 the same, else it says what differs
compare:
    ENTER 64
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x24, x3
    mov w28, #1
    ADR x22, fields
1:  ldp w9, w10, [x22]
    cbz w10, 9f
    add x23, x22, #8
    cmp w9, #R_RNG                      ; what a dead mob's random is no longer decides anything: a zombie of ours rolls for its
    b.ne 11f                            ; idle sound before it burns to death, one of Horizon's after it, if it lives. Villagers and
    ldr w11, [x20, #R_HP]               ; golems are compared to the end
    cbnz w11, 11f
    ldr w11, [x24, #EN_TYPE]
    ADR x12, vtype
    ldp w12, w13, [x12]
    cmp w11, w12
    ccmp w11, w13, #4, ne
    b.ne 8f
11: tbnz w10, #3, 2f
    ldr w11, [x19, w9, uxtw]
    ldr w12, [x20, w9, uxtw]
    b 3f
2:  ldr x11, [x19, w9, uxtw]
    ldr x12, [x20, w9, uxtw]
3:  cmp x11, x12
    b.eq 8f
    stp x10, x11, [sp, #32]
    str x12, [sp, #48]
    cbz w28, 7f                         ; the scene is named once
    add x9, x21, #SC_NAME
    ldp w10, w11, [x20, #4]
    stp x9, x10, [sp]
    str x11, [sp, #16]
    CSTR x0, "@ %s %d %d\n"
    bl _printf
7:  mov w28, #0
    ldp x10, x11, [sp, #32]
    ldr x12, [sp, #48]
    str x23, [sp]
    stp x11, x12, [sp, #8]
    CSTR x0, "      %-8s %llx, should be %llx\n"
    tbz w10, #0, 71f
    tbz w10, #3, 70f
    fmov d0, x11
    fmov d1, x12
    b 72f
70: fmov s0, w11
    fmov s1, w12
    fcvt d0, s0
    fcvt d1, s1
72: stp d0, d1, [sp, #8]
    CSTR x0, "      %-8s %.17g, should be %.17g\n"
71: bl _printf
8:  add x22, x22, #16
    b 1b
9:  cbnz w28, 91f
    ldr w9, [x24, #EN_TYPE]
    ADR x10, vtype
    ldr w10, [x10]
    cmp w9, w10
    b.ne 91f
    mov x0, x24
    bl memories
91: mov w0, w28
    LEAVE

; born(EN*, 0): _ent_each: a mob that was not there before the tick joins the others, seeded as in the probe
born:
    ENTER
    mov x19, x0
    ldr w9, [x0, #EN_TYPE]              ; the probe has nothing else
    ADR x10, vtype
    ldp w10, w11, [x10]
    cmp w9, w10
    ccmp w9, w11, #4, ne
    b.ne 9f
    ADR x20, mobs
    ADR x21, known
    ldr w9, [x21]
    mov w10, #0
1:  cmp w10, w9
    b.hs 2f
    ldr x11, [x20, w10, uxtw #3]
    cmp x11, x0
    b.eq 9f
    add w10, w10, #1
    b 1b
2:  cmp w9, #MOBS
    b.hs 9f
    str x0, [x20, w9, uxtw #3]
    add w10, w9, #1
    str w10, [x21]
    mov w10, #7919
    mov w11, #1000
    madd w1, w9, w10, w11
    bl seed
9:  LEAVE

; clock(SC*, w1 tick): the day and what the mobs' world says of it
clock:
    ENTER
    mov x19, x0
    ADR x22, _lvl_main
    ldrsw x9, [x19, #SC_TIME]
    ldr w10, [x19, #SC_FLAGS]
    tbz w10, #4, 1f
    add x9, x9, w1, uxtw
1:  str x9, [x22, #LVL_DAYTIME]
    mov x10, #24000
    udiv x11, x9, x10
    msub x20, x11, x10, x9
    mov x0, x22
    bl _al_darken
    ADR x9, _ai_world
    mov x11, #12000                     ; the probe's daylight asks the clock alone, not the weather
    cmp x20, x11
    cset w10, lo
    orr w10, w10, #AWF_GRIEF
    mov w11, #-63
    stp w10, w11, [x9]
    str w0, [x9, #AW_DARKEN]
    LEAVE

; quiet(): no offers are made there, so none here either: that would draw random numbers
quiet:
    ENTER
    ADR x19, mobs
    ADR x20, known
    ldr w20, [x20]
1:  cbz w20, 9f
    sub w20, w20, #1
    ldr x0, [x19, w20, uxtw #3]
    cbz x0, 1b
    ldr w9, [x0, #EN_TYPE]
    ADR x10, vtype
    ldr w10, [x10]
    cmp w9, w10
    b.ne 1b
    bl _vil_data
    ldr w9, [x0, #TD_FLAGS]
    orr w9, w9, #TDF_OFFERS
    str w9, [x0, #TD_FLAGS]
    b 1b
9:  LEAVE

; nogossip(): a hit is gossip in Horizon's game (combat.rs), which its probe has not got
nogossip:
    ENTER
    ADR x19, mobs
    ADR x20, known
    ldr w20, [x20]
1:  cbz w20, 9f
    sub w20, w20, #1
    ldr x21, [x19, w20, uxtw #3]
    cbz x21, 1b
    ldr w9, [x21, #EN_TYPE]
    ADR x10, vtype
    ldr w10, [x10]
    cmp w9, w10
    b.ne 1b
    ldr x9, [x21, #EN_AI]
    cbz x9, 1b
    ldr w22, [x9, #AI_HURTBYAGE]
    mov x0, x21
    bl _vil_data
    str w22, [x0, #TD_HURTAGE]
    b 1b
9:  LEAVE

; play(const SC*) -> x0 the scene after it. One scene
play:
    ENTER 160+16
    mov x19, x0
    ADR x0, _lvl_main
    bl _ent_clear
    bl land
    add x20, x19, #SC_SIZE
    str x20, [sp, #160]                 ; the blocks
    ldr w21, [x19, #SC_BLOCKS]
1:  cbz w21, 2f
    ldr w9, [x20, #SB_TICK]
    cbnz w9, 11f
    mov x0, x20
    mov w1, #-1
    bl build
11: add x20, x20, #SB_SIZE
    sub w21, w21, #1
    b 1b
2:  ADR x22, _lvl_main
    ldr w9, [x22, #LVL_FLAGS]           ; there is a sky
    orr w9, w9, #1
    str w9, [x22, #LVL_FLAGS]
    bl light
    mov x9, #1000
    str x9, [x22, #LVL_TIME]
    ldr w9, [x19, #SC_DIFF]
    str w9, [x22, #LVL_DIFFICULTY]
    ldr w9, [x19, #SC_FLAGS]
    fmov s0, #1.0
    fmov s1, wzr
    tst w9, #1
    fcsel s2, s0, s1, ne
    tst w9, #2
    fcsel s3, s0, s1, ne
    stp s2, s3, [x22, #LVL_RAIN]
    add x0, x22, #LVL_RNG
    mov x1, #0
    bl _lr_seed
    mov x0, x19
    mov w1, #0
    bl clock
    mov x0, x19
    bl person
    ADR x9, _ent_g
    MOV32 w10, 99999
    str w10, [x9, #G_NEXTID]
    mov w10, #1                         ; the probe's dead leave nothing
    str w10, [x9, #G_LUTRULE]
    ADR x23, mobs
    mov x0, x23
    mov x1, #MOBS*8
    bl _bzero
    ldr w21, [x19, #SC_MOBS]
    ADR x9, known
    str w21, [x9]
3:  mov x0, x20
    bl place
    str x0, [x23], #8
    add x20, x20, #SM_SIZE
    subs w21, w21, #1
    b.ne 3b
    mov x24, x20                        ; the hits
    ldr w9, [x19, #SC_HITS]
    add x20, x20, w9, uxtw #4           ; the rows
    ldr w9, [x19, #SC_ROWS]
    mov w10, #R_SIZE
    umaddl x25, w9, w10, x20            ; their end
    mov w26, #1                         ; still the same
    mov w27, #0                         ; tick
    b 7f
4:  add w27, w27, #1
    ldr x23, [sp, #160]                 ; blocks that change
    ldr w21, [x19, #SC_BLOCKS]
41: cbz w21, 42f
    ldr w9, [x23, #SB_TICK]
    cmp w9, w27
    b.ne 43f
    mov x0, x23
    mov w1, #2
    bl build
43: add x23, x23, #SB_SIZE
    sub w21, w21, #1
    b 41b
42: ldr x9, [x22, #LVL_TIME]
    add x9, x9, #1
    str x9, [x22, #LVL_TIME]
    mov x0, x19
    mov w1, w27
    bl clock
    bl quiet
    ADR x9, _sv_vit                     ; the probe's player feels every hit and never dies
    stp wzr, wzr, [x9, #VT_INVUL]
    fmov s0, #20.0
    str s0, [x9, #VT_HEALTH]
    ldr w21, [x19, #SC_HITS]
5:  cbz w21, 6f
    sub w21, w21, #1
    add x9, x24, w21, uxtw #4
    ldp w10, w11, [x9]
    cmp w10, w27
    b.ne 5b
    ADR x9, mobs
    ldr x0, [x9, w11, uxtw #3]
    cbz x0, 5b
    ADR x9, phit
    ldr w1, [x9]
    fmov s0, #1.0
    mov x2, #1
    bl _ent_hurt
    b 5b
6:  bl nogossip
    mov x0, x22                         ; checkDespawn: near a player they do not grow idle
    ADR x1, _ai_player+PV_POS
    mov w2, #1
    bl _spawn_despawn_all
    mov x0, x22
    CKCALL _ent_tick_all
    mov x0, x22
    ADR x1, born
    mov x2, #0
    bl _ent_each
7:  cmp x20, x25
    b.hs 9f
    ldr w9, [x20, #4]
    cmp w9, w27
    b.ne 4b
    ldr w10, [x20, #8]
    ADR x9, mobs
    cmp w10, #MOBS
    b.hs 74f
    ldr x21, [x9, w10, uxtw #3]
    mov x28, x20
    add x20, x20, #R_SIZE
    cbnz x21, 72f
    ldr w10, [x28, #R_FLAGS]            ; gone here and there, or never born here
    tbnz w10, #2, 7b
    mov w10, #0
    mov w11, #1
    b 8f
74: add x20, x20, #R_SIZE
    b 7b
72: ldr w10, [x28, #R_FLAGS]
    ldr w11, [x21, #EN_FLAGS]
    ubfx w11, w11, #15, #1              ; EF2_REMOVED
    ubfx w10, w10, #2, #1
    cmp w10, w11
    b.ne 8f
    cbnz w10, 71f
    mov x0, x21
    mov x1, sp
    bl row
    mov x0, sp
    mov x1, x28
    mov x2, x19
    mov x3, x21
    bl compare
    cbnz w0, 7b
    mov w26, #0
    b 9f
71: ldr w10, [x28, #8]                  ; gone in both: nothing more to compare
    ADR x9, mobs
    str xzr, [x9, w10, uxtw #3]
    b 7b
8:  add x9, x19, #SC_NAME
    stp x9, x27, [sp]
    ldr w9, [x28, #8]
    str x9, [sp, #16]
    stp x10, x11, [sp, #24]
    CSTR x0, "@ %s %d %d\n      gone there: %d, missing here: %d\n"
    bl _printf
    mov w26, #0
9:  add x9, x19, #SC_NAME
    ldr w10, [x19, #SC_TICKS]
    stp x9, x27, [sp]
    str x10, [sp, #16]
    CSTR x0, "%-24s %5d of %5d ticks\n"
    bl _printf
    mov w0, w26
    ldr w9, [x19]
    CHECK "scene", x9
    mov x0, x25
    LEAVE

; the entry in place of main: argv[1] = the packed scenes
.globl _vil_replay
_vil_replay:
    ENTER 32
    ldr x19, [x1, #8]
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init                     ; opens the pack
    cbz w0, 1f
    CSTR x0, "vil_replay: SKIP, no build/pack/26.4.1.pack"
    bl _puts
    mov w0, #0
    LEAVE
1:  bl _jm_init
    bl _dm_init
    bl _name_init
    bl _sv_init
    cbnz w0, 8f
    ADR x0, _spawn_biome_fn
    bl _gen_biome_hook
    bl _al_init
    cbz w0, 11f
8:  CSTR x0, "replay: the data pack is not complete"
    bl _rt_panic
11:
    ADR x20, layer
    ADR x21, layers
2:  mov x0, x21
    bl _st_find
    str w0, [x20], #4
    mov x0, x21
    bl _strlen
    add x21, x21, x0
    add x21, x21, #1
    ADR x9, layer+16
    cmp x20, x9
    b.lo 2b
    CSTR x0, "minecraft:villager"
    bl _ent_find
    ADR x9, vtype
    str w0, [x9]
    CSTR x0, "minecraft:iron_golem"
    bl _ent_find
    ADR x9, vtype
    str w0, [x9, #4]
    ADR x9, _bx                         ; blocks that change have a world
    ADR x10, _lvl_main
    str x10, [x9, #BX_LVL]
    ADR x0, uuid                        ; EN_UUID's two u64 from the four ints
    ldp w9, w10, [x0]
    orr x9, x10, x9, lsl #32
    ldp w10, w11, [x0, #8]
    orr x10, x11, x10, lsl #32
    ADR x11, _passive_player_uuid
    stp x9, x10, [x11]
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:player_attack"
    bl _reg_find
    ADR x9, phit
    str w0, [x9]
    ADR x0, _sv_inv
    bl _inv_clear
    ADR x0, _sv_vit
    bl _vit_init
    ADR x0, pl
    ADR x1, _lvl_main
    ADR x2, _sv_inv
    bl _vit_bind
    ADR x0, pl
    ADR x1, _sv_vit
    ADR x2, _sv_inv
    ADR x3, _lvl_main
    bl _ent_set_player
    ADR x0, pl
    ADR x1, _lvl_main
    bl _al_enter
    ADR x0, pl
    ADR x1, _lvl_main
    ADR x2, _sv_vit
    ADR x3, _sv_inv
    bl _iu_enter
    mov x0, x19
    mov x1, sp
    bl _rt_read_file
    cbz x0, 9f
    ldr w20, [x0]
    add x21, x0, #16
3:  cbz w20, 9f
    mov x0, x21
    bl play
    mov x21, x0
    sub w20, w20, #1
    b 3b
9:  mov x0, #0
    bl _fflush
    CSTR x0, "vil_replay"
    bl _t_done
    LEAVE
