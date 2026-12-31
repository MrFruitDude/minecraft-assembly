; Horizon's land animals tick by tick against the whole game: every module as it is linked, with an entry of its own
; instead of main.s. The recording is build/fixtures2/al_trace.bin (docs/oracle/animal_land.md), the scenes are
; docs/oracle/animal_land.scn. test/al_replay.sh packs both, links and runs:
;   test/al_replay.sh OBJECTS [scene name or beginning of one...]
; Compared in every tick, bit for bit: position, motion, turn, health, age and the state of the animal's own random.
.include "test.inc"
.include "parity.inc"
.set LAND_DEFS_ONLY, 1
.include "../animal_land.s"
.set R, 6                               ; chunks around the middle, as in the probe
.set BU_END, AI_USER+32                 ; animal_land_bee.s
.set BU_FLOWERCD, AI_USER+100
.set BU_NONECTAR, AI_USER+120
; a packed scene: its head, blocks of SB_SIZE, animals of SM_SIZE, hits of 16, rows of 128
.set SC_N, 0
.set SC_TICKS, 4
.set SC_TIME, 8
.set SC_FLAGS, 12                       ; 1 rain, 2 thunder, 4 creative, 8 it has a player
.set SC_DIFF, 16
.set SC_BLOCKS, 20
.set SC_MOBS, 24
.set SC_HITS, 28
.set SC_ROWS, 32
.set SC_WAIT, 36                       ; a fox's first wait before it may sleep: drawn before the probe seeds it
.set SC_PLAYER, 40
.set SC_NAME, 64
.set SC_HAND, 128
.set SC_SIZE, 192
.set SB_KIND, 24
.set SB_STATE, 32
.set SB_SLOTS, 128
.set SB_SIZE, 256
.set SM_POS, 40
.set SM_YAW, 64
.set SM_SEED, 68
.set SM_FLAGS, 72                       ; 1 baby, 2 without AI, 4 in love, 8 nectar, 16 the player's, 32 no wait
.set SM_COUNT, 76
.set SM_HAND, 80
.set SM_SIZE, 96
.set R_FLAGS, 12
.set R_POS, 16
.set R_VEL, 40
.set R_YAW, 64
.set R_HP, 80
.set R_AGE, 84
.set R_RNG, 88
.set R_BEE, 96
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,mobs,16*8,3
.zerofill __DATA,__bss,layer,16,2
.zerofill __DATA,__bss,near9,72,3
.zerofill __DATA,__bss,beetype,4,2
.zerofill __DATA,__bss,chicken,4,2
.zerofill __DATA,__bss,idle,256,4
.zerofill __DATA,__bss,phit,4,2
.section __TEXT,__const
layers: .asciz "minecraft:bedrock"
        .asciz "minecraft:dirt"
        .asciz "minecraft:dirt"
        .asciz "minecraft:grass_block"
.p2align 2
; what is compared: offset in the row, 8 or 4 bytes, name
.macro FIELD off, size, name
    .long \off, \size
    .asciz "\name"
    .balign 16
.endm
.p2align 4
fields:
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
    FIELD R_BEE+8, 4, "nonect"
    FIELD R_BEE+12, 4, "flower"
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

; build(const SB*): a box of one state. Hives and chests get their block entity
build:
    ENTER
    mov x19, x0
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
    ldr w9, [x19, #SB_KIND]
    cbnz w9, 5f
    bl _lvl_put
    b 6f
5:  mov w5, #0
    bl _lvl_set
    mov w0, w21
    mov w1, w22
    mov w2, w23
    add x3, x19, #SB_SLOTS
    bl fillbox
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

; stack(cstr "cobblestone*20,.." or "-", SK *out) -> x0 behind the comma, 0 at the end; w1 1 when there is an item
stack:
    ENTER 64
    mov x19, x0
    mov x20, x1
    stp xzr, xzr, [x20]
    stp xzr, xzr, [x20, #16]
    CSTR x9, "minecraft:"
    mov x10, sp
1:  ldrb w11, [x9], #1
    cbz w11, 2f
    strb w11, [x10], #1
    b 1b
2:  mov w21, #0
    mov w22, #0                         ; behind the star
3:  ldrb w11, [x19]
    cbz w11, 5f
    add x19, x19, #1
    cmp w11, #','
    b.eq 5f
    cmp w11, #'*'
    b.ne 4f
    mov w22, #1
    b 3b
4:  sub w12, w11, #'0'
    mov w13, #10
    madd w13, w21, w13, w12
    cmp w22, #0
    csel w21, w13, w21, ne
    b.ne 3b
    strb w11, [x10], #1
    b 3b
5:  strb wzr, [x10]
    cbz w22, 6f
    mov x0, sp
    bl _item_find
    mov w1, w0
    mov w2, w21
    mov x0, x20
    bl _item_set
6:  ldurb w9, [x19, #-1]
    cmp w9, #','
    csel x0, x19, xzr, eq
    mov w1, w22
    LEAVE

; fillbox(w0, w1, w2, x3 its slots as text): a chest's contents, slot by slot
fillbox:
    ENTER SK_SIZE
    ldrb w9, [x3]
    cbz w9, 9f
    mov x21, x3
    mov w3, w2
    mov w2, w1
    mov w1, w0
    ADR x0, _lvl_main
    bl _lvl_be
    cbz x0, 9f
    mov x19, x0
    mov w20, #0
1:  mov x0, x21
    mov x1, sp
    bl stack
    mov x21, x0
    cbz w1, 2f
    mov x0, x19
    mov w1, w20
    mov x2, sp
    bl _be_set_item
2:  add w20, w20, #1
    cbnz x21, 1b
9:  LEAVE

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
    ENTER 32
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
    CSTR x0, "replay: unknown animal"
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
    tbz w21, #1, 2f
    ldr w9, [x20, #E_PF]
    orr w9, w9, #PF_NOAI
    str w9, [x20, #E_PF]
2:  ldr w9, [x20, #EN_TYPE]             ; a chicken's constructor draws too, before the seed
    ADR x10, chicken
    ldr w10, [x10]
    cmp w9, w10
    b.ne 21f
    mov x0, x20
    bl _passive_new
21: ldr w0, [x20, #EN_TYPE]
    bl _animal_ops_of
    cbz x0, 5f
    mov x0, x20
    bl _land_new
    tbz w21, #0, 3f
    LROW x9, x20
    ldr w1, [x9, #LS_BABYAGE]
    mov x0, x20
    bl _land_set_age
3:  tbz w21, #2, 31f
    mov w9, #600
    str w9, [x20, #LX_LOVE]
31: tbz w21, #3, 4f
    ldr w9, [x20, #LD_FLAGS]
    orr w9, w9, #(1<<13)
    str w9, [x20, #LD_FLAGS]
4:  tbz w21, #4, 5f                     ; the player's, and with a pet's health as the probe gives it
    ldr w9, [x20, #EN_DATA0+8]
    mov w10, #(2 | 64)                  ; PB_TAME | PB_OWNED
    orr w9, w9, w10
    str w9, [x20, #EN_DATA0+8]
    ADR x9, _passive_player_uuid
    ldp x10, x11, [x9]
    str x10, [x20, #EN_EXTRA]
    str x11, [x20, #EN_EXTRA+8]
    MOV32 w9, 0x42200000                ; 40
    str w9, [x20, #EN_HEALTH]
    str w9, [x20, #EN_MAXHP]
5:  add x0, x20, #EN_RNG
    ldr w1, [x19, #SM_SEED]
    bl _lr_seed
    ldr w9, [x20, #EN_TYPE]
    ADR x10, beetype
    ldr w10, [x10]
    cmp w9, w10
    b.ne 6f
    LROW x9, x20                        ; a bee's waits are drawn again from the new seed
    ldr x9, [x9, #LS_NEW]
    mov x0, x20
    blr x9
6:  ldr w9, [x20, #EN_TYPE]             ; an armadillo's sensors wait anew too
    ADR x10, _land_armadillo
    ldr w10, [x10, #LS_TYPE]
    cmp w9, w10
    b.ne 61f
    mov x0, x20
    bl _armadillo_delay
61: ldr w9, [x20, #EN_TYPE]             ; a sniffer's brain is made anew, its gate shuffles by the seed
    ADR x10, _land_sniffer
    ldr w10, [x10, #LS_TYPE]
    cmp w9, w10
    b.ne 62f
    ldr w21, [x20, #EN_ID]
    ldr w9, [x19, #SM_SEED]
    str w9, [x20, #EN_ID]
    mov x0, x20
    bl _sniffer_brain
    str w21, [x20, #EN_ID]
62: ldr w9, [x20, #EN_TYPE]             ; a copper golem's too: its cooldown and its sensors' waits come from the seed
    ADR x10, _land_copper_golem
    ldr w10, [x10, #LS_TYPE]
    cmp w9, w10
    b.ne 63f
    ldr w22, [x20, #EN_ID]
    ldr w9, [x19, #SM_SEED]
    str w9, [x20, #EN_ID]
    mov x0, x20
    bl _golem_brain
    str w22, [x20, #EN_ID]
    tbz w21, #5, 63f
    mov x0, x20
    mov w1, #0
    bl _golem_cooldown
63: ldrb w9, [x19, #SM_HAND]
    cbz w9, 64f
    mov x0, sp
    CSTR x1, "minecraft:"
    ldr x9, [x1]
    ldrh w10, [x1, #8]
    str x9, [x0]
    strh w10, [x0, #8]
    ldr q0, [x19, #SM_HAND]
    stur q0, [x0, #10]
    strb wzr, [x0, #26]
    bl _item_find
    mov w1, w0
    ldr w2, [x19, #SM_COUNT]
    add x0, x20, #EN_EQUIP
    bl _item_set
64: ldr w0, [x20, #EN_TYPE]
    bl _animal_ops_of
    cbz x0, 7f
    mov x0, x20
    bl _land_sync
7:  mov x0, x20
    LEAVE

; row(EN*, out): the animal as the recording has it
row:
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
    str wzr, [x1, #R_AGE]
    stp xzr, xzr, [x1, #R_BEE]
    ldrb w9, [x0, #LX_SPEC]
    cbz w9, 1f
    ldr w9, [x0, #LX_AGE]
    str w9, [x1, #R_AGE]
    ldr w9, [x0, #EN_TYPE]
    ADR x10, beetype
    ldr w10, [x10]
    cmp w9, w10
    b.ne 1f
    LAI x12, x0
    ldr w9, [x12, #BU_NONECTAR]
    ldr w10, [x12, #BU_FLOWERCD]
    stp w9, w10, [x1, #R_BEE+8]
1:  ret

; compare(const row *ours, const row *theirs, SC*) -> 1 the same, else it says what differs
compare:
    ENTER 64
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w28, #1
    ADR x22, fields
1:  ldp w9, w10, [x22]
    cbz w10, 9f
    add x23, x22, #8
    tbnz w10, #3, 2f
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
    CSTR x0, "  %s: tick %d animal %d\n"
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
9:  mov w0, w28
    LEAVE

; play(const SC*) -> x0 the scene after it. One scene
play:
    ENTER 160
    mov x19, x0
    ADR x0, _lvl_main
    bl _ent_clear
    bl land
    add x20, x19, #SC_SIZE
    ldr w21, [x19, #SC_BLOCKS]
1:  cbz w21, 2f
    mov x0, x20
    bl build
    add x20, x20, #SB_SIZE
    sub w21, w21, #1
    b 1b
2:  ADR x22, _lvl_main
    ldr w9, [x22, #LVL_FLAGS]           ; there is a sky
    orr w9, w9, #1
    str w9, [x22, #LVL_FLAGS]
    bl light
    mov x9, #1000
    str x9, [x22, #LVL_TIME]
    ldrsw x9, [x19, #SC_TIME]
    str x9, [x22, #LVL_DAYTIME]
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
    mov x0, x22
    bl _al_darken
    ADR x9, _ai_world
    ldr w10, [x19, #SC_TIME]            ; the probe's daylight asks the clock alone, not the weather
    mov w11, #12000
    cmp w10, w11
    cset w10, lo
    orr w10, w10, #AWF_GRIEF
    mov w11, #-63
    stp w10, w11, [x9]
    str w0, [x9, #AW_DARKEN]
    mov x0, x19
    bl person
    ADR x9, _ent_g
    MOV32 w10, 99999
    str w10, [x9, #G_NEXTID]
    mov w10, #1                         ; the probe's dead leave nothing
    str w10, [x9, #G_LUTRULE]
    ADR x23, mobs
    ldr w21, [x19, #SC_MOBS]
3:  mov x0, x20
    bl place
    str x0, [x23], #8
    ldr w9, [x19, #SC_WAIT]
    cbz w9, 31f
    LAI x10, x0
    str w9, [x10, #AI_USER]             ; FU_SLEEP
31:
    add x20, x20, #SM_SIZE
    subs w21, w21, #1
    b.ne 3b
    mov x24, x20                        ; the hits
    ldr w9, [x19, #SC_HITS]
    add x20, x20, w9, uxtw #4           ; the rows
    ldr w9, [x19, #SC_ROWS]
    lsl x9, x9, #7
    add x25, x20, x9                    ; their end
    mov w26, #1                         ; still the same
    mov w27, #0                         ; tick
    b 7f
4:  add w27, w27, #1
    ldr x9, [x22, #LVL_TIME]
    add x9, x9, #1
    str x9, [x22, #LVL_TIME]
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
    ADR x9, phit
    ldr w1, [x9]
    fmov s0, #1.0
    mov x2, #1
    bl _ent_hurt
    b 5b
6:  mov x0, x22                         ; checkDespawn: near a player they do not grow idle
    ADR x1, _ai_player+PV_POS
    mov w2, #1
    bl _spawn_despawn_all
    mov x0, x22
    CKCALL _ent_tick_all
    bl hives
7:  cmp x20, x25
    b.hs 9f
    ldr w9, [x20, #4]
    cmp w9, w27
    b.ne 4b
    ldr w10, [x20, #8]
    ADR x9, mobs
    ldr x21, [x9, w10, uxtw #3]
    add x28, x20, #128
    mov x9, x20
    mov x20, x28
    mov x28, x9
    cbz x21, 7b
    ldr w10, [x28, #R_FLAGS]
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
    stp x9, x10, [sp, #16]
    str x11, [sp, #32]
    CSTR x0, "  %s: tick %d animal %d: gone %d here, should be the other way (%d)\n"
    bl _printf
    mov w26, #0
9:  add x9, x19, #SC_NAME
    ldr w10, [x19, #SC_TICKS]
    stp x9, x27, [sp]
    str x10, [sp, #16]
    CSTR x0, "%-24s %4d of %4d ticks\n"
    bl _printf
    mov w0, w26
    ldr w9, [x19]
    CHECK "scene", x9
    mov x0, x25
    LEAVE

; hives(): the block entities near the middle live their tick after the animals
hives:
    ENTER
    mov w19, #-1
1:  mov w20, #-1
2:  mov w0, w19
    mov w1, w20
    bl _world_get_chunk
    ldr x21, [x0, #CH_BE]
3:  cbz x21, 4f
    mov x0, x21
    ldr x21, [x21, #BE_NEXT]
    bl _be_tick
    b 3b
4:  add w20, w20, #1
    cmp w20, #1
    b.le 2b
    add w19, w19, #1
    cmp w19, #1
    b.le 1b
    LEAVE

; the entry in place of main: argv[1] = the packed scenes
; cube_launch(): how a blow sends a sulfur cube with a block flying, against Horizon's launch_tests.rs, to 1e-9
.set CLC, 176                           ; a CL of animal_land_cube.s, then the f64[3] that must come out
.set CLC_SIZE, 200
; powers, resistance, damage, aimed, direction, the attacker's feet, position, eye, look, result
.macro CLCASE h, v, res, dmg, aimed, dx, dz, fx, fy, fz, px, py, pz, ex, ey, ez, lx, ly, lz, rx, ry, rz
    .float \h, \v, \res, \dmg, 1.0, 0.5
    .long \aimed, 0
    .double \dx, \dz, \fx, \fy, \fz, \px, \py, \pz, \px, 64.25, \pz, \ex, \ey, \ez, \lx, \ly, \lz
    .quad 0
    .double \rx, \ry, \rz
.endm
.section __DATA,__const
.p2align 3
clcases:
    CLCASE 1.0, 0.6, 0.0, 5.0, 1, -3.0, 0.0, 0.5, 64.0, 0.5, 3.5, 64.0, 0.5, 0.5, 65.62, 0.5, 1.0, -0.1, 0.0, 0.8944272398948669, 0.536656379699707, 0.0
    CLCASE 1.0, 0.6, 0.25, 8.0, 1, -3.0, -1.0, 0.5, 64.0, 0.5, 3.5, 64.0, 1.5, 0.5, 65.62, 0.5, 0.95, -0.3, 0.2, 0.7427817078874951, 0.5091168880462646, 0.41021366273166254
    CLCASE 2.0, 1.0, 0.0, 6.0, 1, 3.0, -1.5, 10.5, 70.0, -3.5, 7.5, 64.0, -2.0, 10.5, 71.62, -3.5, -0.5, -0.7, 0.4, -1.1929407727201526, -2.939387798309326, 0.15097074302876648
    CLCASE 1.5, 0.8, 0.5, 4.0, 0, -2.0, 0.0, 0.5, 64.0, 0.5, 2.5, 64.0, 0.5, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.6000000238418579, 0.9600000143051147, 0.0
    CLCASE 1.0, 0.6, 0.0, 6.0, 1, -0.9, -0.1, -6.5, 64.0, 0.5, 3.5, 64.0, 0.5, -6.5, 65.62, 0.5, 1.0, -0.05, 0.1, 0.9786304145400577, 0.5878775954246521, -0.04777637082647719
    CLCASE 2.0, 1.0, 0.25, 5.0, 1, 0.7, -0.4, -9.5, 64.0, 6.5, 1.5, 64.0, -0.5, -9.5, 65.62, 6.5, 0.8, -0.2, -0.5, -0.38536417208735313, 2.012461280822754, 0.22692394483155873
clcend:
.text
.p2align 2
cube_launch:
    ENTER 32
    ADR x19, clcases
    mov w20, #0                         ; case * 3 + axis
1:  mov x0, x19
    mov x1, sp
    bl _cube_launch
    mov x21, #0
2:  add x9, x19, #CLC
    ldr d0, [x9, x21, lsl #3]
    ldr d1, [sp, x21, lsl #3]
    fabd d0, d0, d1
    ldr d1, clclose
    fcmp d0, d1
    cset w0, mi
    CSTR x1, "sulfur cube launch"
    mov w2, w20
    bl _t_check
    add w20, w20, #1
    add x21, x21, #1
    cmp x21, #3
    b.lo 2b
    add x19, x19, #CLC_SIZE
    ADR x9, clcend
    cmp x19, x9
    b.lo 1b
    LEAVE
.p2align 3
clclose: .double 1.0e-9

.set CBODY, EN_EQUIP+4*SK_SIZE
.set E_PF, 696
.set PF_NOAI, 2048
.set PF_INVULN, 1024
.set XR_TNT, 16
; cubenew(cstr item inside or 0, w1 1 = NoAI, d0 height) -> EN*: a grown sulfur cube of size 2 at 0.5, -20.5, far from the player
cubenew:
    ENTER
    mov x20, x0
    mov w21, w1
    fmov d8, d0
    CSTR x0, "minecraft:sulfur_cube"
    bl _ent_find
    mov w1, w0
    ADR x0, _lvl_main
    fmov d0, #0.5
    fmov d1, d8
    mov w9, #-20
    scvtf d2, w9
    fsub d2, d2, d0
    bl _ent_spawn
    mov x19, x0
    bl _land_new
    mov x0, x19
    mov w1, #-1
    bl _land_set_age
    mov x0, x19
    mov w1, #0
    bl _land_set_age                    ; ageBoundaryReached: size 2, healed
    ldr w9, [x19, #E_PF]
    orr w10, w9, #PF_NOAI
    cmp w21, #0
    csel w9, w10, w9, ne
    str w9, [x19, #E_PF]
    cbz x20, 1f
    mov x0, x20
    bl _item_find
    mov w1, w0
    add x0, x19, #CBODY
    mov w2, #1
    bl _item_set
1:  mov x0, x19
    LEAVE
.macro CUBE item, noai, y=-60.0
    CSTR x0, "minecraft:\item"
    mov w1, #\noai
    ldr d0, 7f
    b 8f
    .p2align 3
7:  .double \y
8:  bl cubenew
    mov x19, x0
.endm
; al_final(): build/fixtures2/al_final.bin, what Horizon's finalizeSpawn makes of packs of four: 64 seeds of 14 cases. docs/oracle/
; animal_land.md has the record
.set FR_FLAGS, 12
.set FR_VAR, 16                 ; i32[3]
.set FR_AGE, 28
.set FR_SIZE, 32
.set FR_HEALTH, 36              ; f32
.set FR_MAX, 40                 ; f64
.set FR_CTX, 48                 ; u64 random states
.set FR_OWN, 56
.section __TEXT,__const
fnames: .asciz "minecraft:bee\0minecraft:fox\0minecraft:panda\0minecraft:goat\0minecraft:parrot\0minecraft:turtle\0minecraft:polar_bear\0minecraft:mooshroom\0minecraft:ocelot\0minecraft:armadillo\0minecraft:sniffer\0minecraft:copper_golem\0minecraft:sulfur_cube\0minecraft:fox"
.p2align 2
.zerofill __DATA,__bss,fbiome,4,2
.zerofill __DATA,__bss,fgroup,64,3
.text
.p2align 2
finbiome:
    ADR x9, fbiome
    ldr w0, [x9]
    ret
al_final:
    ENTER 64
    CSTR x0, "build/fixtures2/al_final.bin"
    mov x1, sp
    bl _rt_read_file
    cbz x0, 9f
    mov x19, x0
    ldr x20, [sp]
    add x20, x19, x20
    ADR x9, _passive_biome_fn
    ldr x10, [x9]
    str x10, [sp, #8]
    ADR x10, finbiome
    str x10, [x9]
    ADR x21, _lvl_main
    ADR x0, _lvl_main
    bl _ent_clear
1:  ldr w22, [x19]                      ; species
    ldr w23, [x19, #8]                  ; which of the pack
    cbnz w23, 2f
    CSTR x0, "minecraft:worldgen/biome"
    CSTR x1, "minecraft:plains"
    cmp w22, #13
    b.ne 11f
    CSTR x1, "minecraft:snowy_taiga"
11: bl _reg_find
    ADR x9, fbiome
    str w0, [x9]
    mov x0, x21
    bl _ent_clear
    ADR x9, fgroup
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    ldr w1, [x19, #4]
    add x0, x21, #LVL_RNG
    bl _lr_seed
2:  ADR x24, fnames
    mov w25, w22
3:  cbz w25, 4f
    mov x0, x24
    bl _strlen
    add x24, x24, x0
    add x24, x24, #1
    sub w25, w25, #1
    b 3b
4:  ldr x26, [x21, #LVL_RNG]            ; the constructor may not touch it
    mov x0, x24
    bl _ent_find
    mov w1, w0
    mov x0, x21
    fmov d0, #0.5
    mov w9, #64
    scvtf d1, w9
    fmov d2, #0.5
    bl _ent_spawn
    mov x24, x0
    bl _land_new
    str x26, [x21, #LVL_RNG]
    ldr w9, [x19, #4]
    add w9, w9, #1000
    add w1, w9, w23
    add x0, x24, #EN_RNG
    bl _lr_seed
    mov x0, x24
    mov x1, x21
    mov w2, #0
    ADR x3, fgroup
    bl _land_finalize
    lsl w25, w22, #16                   ; the number of a failure: species, seed, member
    ldr w9, [x19, #4]
    orr w25, w25, w9, lsl #4
    orr w25, w25, w23
    ldr x9, [x21, #LVL_RNG]
    ldr x10, [x19, #FR_CTX]
    cmp x9, x10
    cset w0, eq
    CHECK "finalize: the level's random", x25
    ldr x9, [x24, #EN_RNG]
    ldr x10, [x19, #FR_OWN]
    cmp x9, x10
    cset w0, eq
    CHECK "finalize: its own random", x25
    ldr w26, [x19, #FR_FLAGS]
    ldr w9, [x24, #LD_FLAGS]
    tst w9, #LDF_LEFT
    cset w10, ne
    ldr w11, [x24, #EN_FLAGS]
    tst w11, #EF2_BABY
    cset w11, ne
    orr w10, w10, w11, lsl #1
    cmp w22, #3
    b.ne 5f
    ldrb w11, [x24, #(LX_OWN + 10)]     ; LX_SCREAM
    orr w10, w10, w11, lsl #2
    ubfx w11, w9, #13, #1
    orr w10, w10, w11, lsl #3
    ubfx w11, w9, #14, #1
    orr w10, w10, w11, lsl #4
5:  ldr w11, [x24, #(EN_EQUIP + SK_COUNT)]
    cmp w11, #0
    cset w11, gt
    orr w10, w10, w11, lsl #5
    cmp w10, w26
    cset w0, eq
    CHECK "finalize: hand, baby, horns, item", x25
    ldr w9, [x24, #LD_D0]
    cmp w22, #2
    b.eq 61f
    cmp w22, #1
    ccmp w22, #13, #4, ne
    ccmp w22, #4, #4, ne
    b.ne 6f
    ldr w10, [x19, #FR_VAR]
    cmp w9, w10
    b 62f
61: ldrb w9, [x24, #LX_OWN]             ; the panda's genes
    ldrb w10, [x24, #(LX_OWN + 1)]
    ldp w11, w12, [x19, #FR_VAR]
    cmp w9, w11
    ccmp w10, w12, #0, eq
62: cset w0, eq
    CHECK "finalize: the variant", x25
6:  mov w9, #(EN_EXTRA + 40)            ; LX_AGE
    ldr w9, [x24, x9]
    ldr w10, [x19, #FR_AGE]
    cmp w9, w10
    cset w0, eq
    CHECK "finalize: the age", x25
    ldr s8, [x24, #EN_HEALTH]
    ldr s0, [x19, #FR_HEALTH]           ; a weak panda's comes down to 10 with its first tick there, at once here
    ldr d1, [x19, #FR_MAX]
    fcvt s9, d1
    fminnm s0, s0, s9
    fcmp s8, s0
    cset w0, eq
    CHECK "finalize: the health", x25
    ldr s0, [x24, #(EN_HEALTH + 4)]
    fcmp s0, s9
    cset w0, eq
    CHECK "finalize: the most health", x25
    cmp w22, #12
    b.ne 7f
    ldr w9, [x24, #LD_D1]
    ldr w10, [x19, #FR_SIZE]
    cmp w9, w10
    cset w0, eq
    CHECK "finalize: a cube's size", x25
7:
    add x19, x19, #64
    cmp x19, x20
    b.lo 1b
    ADR x9, _passive_biome_fn
    ldr x10, [sp, #8]
    str x10, [x9]
    ADR x0, _lvl_main
    bl _ent_clear
9:  LEAVE

; view_rules(): _land_view points where _jm_look does, but for a step of the table
view_rules:
    ENTER 64
    mov w19, #-180
1:  mov w20, #-90
2:  scvtf s0, w20
    scvtf s1, w19
    mov x0, sp
    bl _land_view
    scvtf s0, w20
    scvtf s1, w19
    add x0, sp, #32
    bl _jm_look
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    ldp d3, d4, [sp, #32]
    ldr d5, [sp, #48]
    fabd d0, d0, d3
    fabd d1, d1, d4
    fabd d2, d2, d5
    fmax d0, d0, d1
    fmax d0, d0, d2
    LFD d1, 0x3f30000000000000          ; 1/4096
    fcmp d0, d1
    cset w0, mi
    sxtw x9, w20
    CHECK "the look vector", x9
    add w20, w20, #15
    cmp w20, #90
    b.le 2b
    add w19, w19, #15
    cmp w19, #180
    b.le 1b
    LEAVE

; ---------------------------------------------------------------- the cat of animal_land_cat.s
.set CB, EN_DATA0+8                     ; PB_* of passive.s: 2 tame, 4 told to sit, 8 the pose, 64 has an owner
.set CLYING, EN_EXTRA+40
.set CRELAX, EN_EXTRA+44
.zerofill __DATA,__bss,ccstate,GS_STATELEN,3
.zerofill __DATA,__bss,ccborder,32,3
.section __TEXT,__const
ccbeds: .asciz "minecraft:red_bed[facing=north,part=head]"      ; and where the foot of each lies
        .asciz "minecraft:red_bed[facing=south,part=head]"
        .asciz "minecraft:red_bed[facing=west,part=head]"
        .asciz "minecraft:red_bed[facing=east,part=head]"
.p2align 2
ccfoot: .long 0, 1,  0, -1,  1, 0,  -1, 0
.text
.p2align 2
.macro CATDO slot                       ; a function of the goal, for x19 with the state of ccstate
    mov x0, x19
    ldr x1, [x19, #EN_AI]
    ADR x2, ccstate
    mov x3, #0
    ADR x9, _gl_cat_relax
    ldr x9, [x9, #\slot]
    blr x9
.endm
.macro CATUSE want, name
    CATDO GL_USE
    cmp w0, #\want
    cset w0, eq
    CHECK "\name", #0
.endm
; catnew(w0 x, w1 z) -> EN*: the player's own cat on the grass
catnew:
    ENTER
    scvtf d8, w0
    scvtf d9, w1
    CSTR x0, "minecraft:cat"
    bl _ent_find
    mov w1, w0
    ADR x0, _lvl_main
    fmov d3, #0.5
    fadd d0, d8, d3
    fadd d2, d9, d3
    mov w9, #-60
    scvtf d1, w9
    bl _ent_spawn
    mov x19, x0
    bl _passive_new
    mov w9, #(2 | 64)
    str w9, [x19, #CB]
    ADR x9, _passive_player_uuid
    ldp x9, x10, [x9]
    add x11, x19, #LX_U1
    stp x9, x10, [x11]
    str wzr, [x19, #EN_BODYYAW]
    mov x0, x19
    LEAVE
; catfar(d0 how far east of the player's x) of x19: on the ground
catfar:
    ADR x9, _ai_player+PV_POS
    ldr d1, [x9]
    fadd d0, d0, d1
    ldr d2, [x9, #16]
    ldr d1, [x9, #8]
    stp d0, d1, [x19, #EN_POS]
    str d2, [x19, #EN_POS+16]
    mov x0, x19
    b _ent_moved
; catgifts() -> w0 how many items lie about, x1 the last of them
catgifts:
    ENTER 48 + 512
    CSTR x0, "minecraft:item"
    bl _ent_find
    mov w20, w0
    mov w9, #-90
    scvtf d0, w9
    fneg d1, d0
    stp d0, d0, [sp]
    stp d0, d1, [sp, #16]
    stp d1, d1, [sp, #32]
    ADR x0, _lvl_main
    mov x1, sp
    add x2, sp, #48
    mov w3, #64
    bl _ent_in_box
    mov w9, #0
    mov x1, #0
    add x10, sp, #48
1:  subs w0, w0, #1
    b.mi 2f
    ldr x11, [x10], #8
    ldr w12, [x11, #EN_TYPE]
    cmp w12, w20
    b.ne 1b
    add w9, w9, #1
    mov x1, x11
    b 1b
2:  mov w0, w9
    LEAVE

; cat_rules(): CatRelaxOnOwner and give_morning_gift, against arithmetic from tame.rs
cat_rules:
    ENTER 64
    ADR x0, _lvl_main
    bl _ent_clear
    bl land
    bl light
    ADR x9, _passive_player_uuid
    mov x10, #77
    stp x10, x10, [x9]
    ADR x9, _bg_sleeping
    mov w10, #1
    str w10, [x9]
    ADR x9, _ai_player
    ADR x10, _lvl_main
    str x10, [x9, #PV_LEVEL]
    fmov d0, #0.5
    MOV64 x10, 0xc04da80000000000       ; -59.3125: 0.6875 above the bed's floor
    fmov d1, x10
    str d0, [x9, #PV_POS]
    str d1, [x9, #PV_POS+8]
    str d0, [x9, #PV_POS+16]
    str d1, [x9, #PV_EYEY]
    mov w0, #3
    mov w1, #0
    bl catnew
    mov x19, x0
    ADR x20, ccbeds
    mov w21, #0
1:  mov x0, x20
    bl _st_find
    mov w4, w0
    ADR x0, _lvl_main
    mov w1, #0
    mov w2, #-60
    mov w3, #0
    bl _lvl_put
    CATDO GL_USE
    ADR x9, ccstate
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    ADR x13, ccfoot
    add x13, x13, x21, lsl #3
    ldp w14, w15, [x13]
    cmp w10, w14
    ccmp w12, w15, #0, eq
    add w11, w11, #60
    ccmp w11, #0, #0, eq
    ccmp w0, #1, #0, eq
    cset w0, eq
    CHECK "the place is the foot of the bed", x21
2:  ldrb w9, [x20], #1
    cbnz w9, 2b
    add w21, w21, #1
    cmp w21, #4
    b.lo 1b

    ADR x9, _bg_sleeping
    str wzr, [x9]
    CATUSE 0, "not while the owner is awake"
    CATDO GL_CONT
    cmp w0, #0
    cset w0, eq
    CHECK "it ends when the owner wakes", #0
    ADR x9, _bg_sleeping
    mov w10, #1
    str w10, [x9]
    mov w9, #(2 | 4 | 64)
    str w9, [x19, #CB]
    CATUSE 0, "not when told to sit"
    mov w9, #64
    str w9, [x19, #CB]
    CATUSE 0, "not a stray"
    mov w9, #2
    str w9, [x19, #CB]
    CATUSE 0, "not another player's"
    mov w9, #(2 | 64)
    str w9, [x19, #CB]
    fmov d0, #10.0
    bl catfar
    CATUSE 1, "from ten blocks away"
    fmov d0, #10.5
    bl catfar
    CATUSE 0, "not from farther"
    fmov d0, #3.0
    bl catfar

    mov w0, #-3                         ; another cat: 2.0 past the foot at -1 and its half width
    mov w1, #0
    bl catnew
    mov x22, x0
    CATUSE 1, "a cat that stands takes no place"
    mov w9, #1
    str w9, [x22, #CLYING]
    CATUSE 0, "one that lies does"
    CATDO GL_CONT
    cmp w0, #0
    cset w0, eq
    CHECK "and ends it", #0
    MOV64 x9, 0xc00b333333333333        ; -3.4: 0.2 further west its box ends before -3.0
    str x9, [x22, #EN_POS]
    mov x0, x22
    bl _ent_moved
    CATUSE 1, "not three blocks away"

    CATUSE 1, "again"
    ldr w9, [x19, #CB]
    orr w9, w9, #8
    str w9, [x19, #CB]
    CATDO GL_START
    ldr w9, [x19, #CB]
    cmp w9, #(2 | 64)
    cset w0, eq
    CHECK "it gets up", #0
    fmov d0, #3.0
    bl catfar
    CATDO GL_TICK
    ldr w9, [x19, #CLYING]
    ldr w10, [x19, #CRELAX]
    orr w9, w9, w10
    cmp w9, #0
    cset w0, eq
    CHECK "far from the owner it only walks", #0
    fmov d0, #1.5
    bl catfar
    mov w20, #1
3:  CATDO GL_TICK
    ldr w9, [x19, #CLYING]
    ldr w10, [x19, #CRELAX]
    cmp w20, #8
    cset w11, gt
    cmp w9, w11
    ccmp w10, w11, #4, eq               ; one or the other
    cset w0, ne
    CHECK "eight goal ticks beside the owner, then it lies", x20
    add w20, w20, #1
    cmp w20, #12
    b.lo 3b
    fmov d0, #2.0
    bl catfar
    CATDO GL_TICK
    ldr w9, [x19, #CLYING]
    cmp w9, #0
    cset w0, eq
    CHECK "2 blocks away it gets up again", #0

    ; mornings: 60 cats, each with a random of its own that the test draws from as well
    ADR x0, _lvl_main
    mov w1, #0
    mov w2, #-60
    mov w3, #0
    mov w4, #0
    bl _lvl_put
    ADR x9, _port_border
    ldp q0, q1, [x9]
    ADR x10, ccborder
    stp q0, q1, [x10]
    mov w20, #0
    mov w27, #0
4:  ADR x0, _lvl_main
    bl _ent_clear
    mov w0, #0
    mov w1, #0
    bl catnew
    mov x19, x0
    fmov d0, #0.25
    str d0, [x19, #EN_VEL]
    mov w9, #1
    str w9, [x19, #CLYING]
    str w9, [x19, #CRELAX]
    mov w9, #45                         ; the last 20: a border at 4.5 around the middle
    cmp w20, #40
    mov w10, #1000
    csel w9, w9, w10, hs
    scvtf d0, w9
    fmov d1, #10.0
    fdiv d0, d0, d1
    fneg d1, d0
    ADR x9, _port_border
    stp d1, d1, [x9]
    stp d0, d0, [x9, #16]
    add w1, w20, #100                   ; spread: the first numbers of neighbouring seeds are nearly the same
    MOV32 w9, 0x5deece6b
    umull x1, w1, w9
    add x0, x19, #EN_RNG
    bl _lr_seed
    add x9, x19, #EN_RNG                ; a copy
    ldp x10, x11, [x9]
    ldr x12, [x9, #16]
    stp x10, x11, [sp]
    str x12, [sp, #16]
    ADR x9, _bg_sleep_timer
    mov w10, #100
    str w10, [x9]
    ADR x9, _lvl_main
    mov w10, #361                       ; the last tick with gifts, and the first
    mov w11, #23667
    tst w20, #1
    csel w10, w10, w11, eq
    mov w11, #24000
    add w10, w10, w11
    str x10, [x9, #LVL_DAYTIME]
    CATDO GL_STOP
    bl catgifts
    mov w21, w0
    mov x22, x1
    mov x0, sp
    bl _lr_float
    MOV32 w9, 0x3f333333
    fmov s1, w9
    fcmp s0, s1
    cset w23, mi
    cmp w23, w21
    cset w0, eq
    CHECK "a gift in 7 of 10 mornings", x20
    add w27, w27, w23
    cbz w23, 6f
    cbz x22, 6f
    mov x0, sp
    mov w1, #11
    bl _lr_bound
    sub w24, w0, #5
    mov x0, sp
    mov w1, #5
    bl _lr_bound
    sub w25, w0, #2
    mov x0, sp
    mov w1, #11
    bl _lr_bound
    sub w26, w0, #5
    scvtf d0, w24                       ; where it lands: down on the grass; from below it stays where it was
    scvtf d1, w26
    cmp w20, #40
    b.lo 5f
    MOV32 w9, 0x3727c5ac
    fmov s2, w9
    fcvt d2, s2
    fmov d3, #4.5
    fsub d4, d3, d2
    fneg d3, d3
    fmin d0, d0, d4
    fmax d0, d0, d3
    fmin d1, d1, d4
    fmax d1, d1, d3
5:  fmov d2, #0.5
    cmp w25, #0
    fcsel d0, d0, d2, ge
    fcsel d1, d1, d2, ge
    ldr d3, [x19, #EN_POS]
    ldr d4, [x19, #EN_POS+16]
    fcmp d0, d3
    fccmp d1, d4, #0, eq
    cset w0, eq
    ldr d3, [x19, #EN_POS+8]
    mov w9, #-60
    scvtf d4, w9
    fcmp d3, d4
    csel w0, w0, wzr, eq
    CHECK "it hops within five blocks and the border", x20
    ldr d3, [x19, #EN_VEL]
    fmov d4, #0.25
    fcmp d3, d4
    cset w0, eq
    CHECK "and keeps its motion", x20
    frintm d0, d0
    frintm d1, d1
    fmov d2, #1.0
    fadd d1, d1, d2
    ldr d3, [x22, #EN_POS]
    ldr d4, [x22, #EN_POS+16]
    fcmp d0, d3
    fccmp d1, d4, #0, eq
    cset w0, eq
    CHECK "the gift lies a block before it", x20
6:  add x9, x19, #EN_RNG
    ldp x10, x11, [x9]
    ldp x12, x13, [sp]
    cmp x10, x12
    ccmp x11, x13, #0, eq
    ldr w9, [x19, #CLYING]
    ldr w10, [x19, #CRELAX]
    ccmp w9, #0, #0, eq
    ccmp w10, #0, #0, eq
    cset w0, eq
    CHECK "no other draw, and it is up", x20
    add w20, w20, #1
    cmp w20, #60
    b.lo 4b
    sub w9, w27, #32
    cmp w9, #20
    cset w0, ls
    sxtw x9, w27
    CHECK "about 42 gifts of 60", x9
    ADR x9, ccborder
    ldp q0, q1, [x9]
    ADR x9, _port_border
    stp q0, q1, [x9]

    mov w20, #0                         ; by day nothing, woken early not even a draw
7:  ADR x0, _lvl_main
    bl _ent_clear
    mov w0, #0
    mov w1, #0
    bl catnew
    mov x19, x0
    ldr x21, [x19, #EN_RNG]
    ADR x9, _lvl_main
    mov w10, #362
    mov w11, #23666
    cmp w20, #1
    csel w10, w11, w10, eq
    csel w10, w10, wzr, ls
    str x10, [x9, #LVL_DAYTIME]
    mov w10, #100
    mov w11, #99
    csel w10, w10, w11, ls
    ADR x9, _bg_sleep_timer
    str w10, [x9]
    CATDO GL_STOP
    bl catgifts
    ldr x9, [x19, #EN_RNG]
    cmp x9, x21
    cset w9, ne
    cmp w20, #1
    cset w10, ls
    cmp w9, w10
    ccmp w0, #0, #0, eq
    cset w0, eq
    CHECK "no gift by day or for a short night", x20
    add w20, w20, #1
    cmp w20, #3
    b.lo 7b
    ADR x9, _bg_sleeping
    str wzr, [x9]
    ADR x9, _bg_sleep_timer
    str wzr, [x9]
    ADR x0, _lvl_main
    bl _ent_clear
    LEAVE

; walk_rules(): the goals that walk to a block (a cat's bed and chest) go on while that place is good: they ask for the
; place they chose, and not after the longest stay
.section __DATA,__const
.p2align 3
wrpar: .double 1.0
    .long 8, 1, 0, 0
    .quad wrvalid
.text
.p2align 2
wrvalid:                                ; (EN*, w1 x, w2 y, w3 z): only 5 -60 7 is good
    add w2, w2, #60
    cmp w1, #5
    ccmp w2, #0, #0, eq
    ccmp w3, #7, #0, eq
    cset w0, eq
    ret
walk_rules:
    ENTER 64
    ADR x0, _lvl_main
    bl _ent_clear
    mov w0, #3
    mov w1, #0
    bl catnew
    mov x19, x0
    mov w20, #0
1:  stp xzr, xzr, [sp]
    mov w9, #10                         ; MB_TRY, MB_STAY, MB_POS
    mov w10, #1200
    stp w9, w10, [sp, #4]
    cmp w20, #4
    b.lo 2f
    mov w9, #1201                       ; too long
    str w9, [sp, #4]
2:  mov w9, #5
    mov w10, #-60
    stp w9, w10, [sp, #16]
    mov w9, #7
    and w10, w20, #1                    ; the odd ones: another place
    add w9, w9, w10
    str w9, [sp, #24]
    ADR x9, _gl_cat_lie
    ADR x10, _gl_cat_seat
    tst w20, #2
    csel x9, x9, x10, eq
    ldr x9, [x9, #GL_CONT]
    mov x0, x19
    ldr x1, [x19, #EN_AI]
    mov x2, sp
    ADR x3, wrpar
    blr x9
    cmp w20, #4
    cset w9, lo
    bic w9, w9, w20
    cmp w0, w9
    cset w0, eq
    CHECK "a walk to a block goes on while the place is good", x20
    add w20, w20, #1
    cmp w20, #8
    b.lo 1b
    ADR x0, _lvl_main
    bl _ent_clear
    LEAVE

; panda_rules(): bamboo lies there when a lazy panda appears: it must not start its goal in a tick in which it finds no way,
; or it stands beside its food until the goal ends by chance. Eight pandas, each with a random of its own
panda_rules:
    ENTER 64
    mov w20, #0
1:  ADR x0, _lvl_main
    bl _ent_clear
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    CSTR x0, "minecraft:bamboo"
    bl _item_find
    mov w1, w0
    mov x0, sp
    mov w2, #5
    bl _item_set
    ADR x0, _lvl_main
    mov x1, sp
    fmov d0, #10.5
    mov w9, #-60
    scvtf d1, w9
    fmov d2, #14.5
    bl _ent_drop
    mov x22, x0
    stp xzr, xzr, [x0, #EN_VEL]
    str xzr, [x0, #EN_VEL+16]
    str wzr, [x0, #EN_PICKUP]
    mov w21, #12
2:  bl anytick
    subs w21, w21, #1
    b.ne 2b
    CSTR x0, "minecraft:panda"
    bl _ent_find
    mov w1, w0
    ADR x0, _lvl_main
    fmov d0, #8.5
    mov w9, #-60
    scvtf d1, w9
    fmov d2, #12.5
    bl _ent_spawn
    mov x19, x0
    bl _land_new
    add w9, w20, #1
    MOV32 w10, 0x5deece6b
    umull x1, w9, w10
    add x0, x19, #EN_RNG
    bl _lr_seed
    mov w9, #1                          ; G_LAZY
    str w9, [x19, #LD_D0]
    mov w21, #200
    mov w22, #0                         ; whether it ever had it: one may be done eating by the end
3:  bl anytick
    ldr w9, [x19, #EN_EQUIP + SK_ITEM]
    orr w22, w22, w9
    subs w21, w21, #1
    b.ne 3b
    cmp w22, #0                         ; and it walked the bit to where it reaches it
    ldr d0, [x19, #EN_POS]
    fmov d1, #8.5
    fccmp d0, d1, #4, ne
    cset w0, ne
    CHECK "a lazy panda gets bamboo that lay there first", x20
    add w20, w20, #1
    cmp w20, #8
    b.lo 1b
    LEAVE
; anytick(): one tick of everything in the main level
anytick:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, _lvl_main
    ldr x9, [x0, #LVL_TIME]
    add x9, x9, #1
    str x9, [x0, #LVL_TIME]
    CKCALL _ent_tick_all
    ldp x29, x30, [sp], #16
    ret

; wolf_rules(): Horizon's wolf_armor_tests.rs with the piece's 11 points of armor (CombatRules.getDamageAfterAbsorb)
.section __TEXT,__cstring,cstring_literals
.irp n, mob_attack, thorns, freeze, dry_out, generic, magic, generic_kill
wd_\n: .asciz "minecraft:\n"
.endr
.section __DATA,__const
.p2align 3
; type, hit, how worn it is, how worn then (-1 gone), what the wolf loses
.macro WROW type, hit, before, after, loss
    .quad wd_\type
    .float \hit
    .long \before, \after
    .float \loss
.endm
wrows:
    WROW mob_attack, 24, 0, 22, 0           ; 24 * (1 - 2.2 / 25), rounded up
    WROW thorns, 24, 0, 6, 21.888           ; past it: a quarter of the whole hit
    WROW freeze, 8, 0, 0, 8                 ; past all armor
    WROW dry_out, 8, 0, 2, 5.76
    WROW generic, 8, 0, 8, 0
    WROW magic, 4, 0, 0, 4
    WROW generic_kill, 5, 0, 0, 5
    WROW generic, 1, 63, -1, 0
    WROW generic, 2147483648, 1, -1, 0
    WROW generic, 64, 0, -1, 0
    WROW thorns, 24, 60, -1, 21.888         ; the last two are one wolf
wrowlast:
    WROW mob_attack, 40, 0, -1, 16
wrowend:
.text
.p2align 2
wolf_rules:
    ENTER
    ADR x20, wrows
    mov w21, #0
1:  ADR x9, wrowlast
    cmp x20, x9
    b.eq 2f                             ; the wolf of the row before
    ADR x0, _lvl_main
    bl _ent_clear
    CSTR x0, "minecraft:wolf"
    bl _ent_find
    mov w1, w0
    ADR x0, _lvl_main
    fmov d0, #0.5
    mov w9, #-60
    scvtf d1, w9
    mov w9, #-20
    scvtf d2, w9
    bl _ent_spawn
    mov x19, x0
    bl _passive_new
    fmov s0, #20.0
    fadd s0, s0, s0
    stp s0, s0, [x19, #EN_HEALTH]
    CSTR x0, "minecraft:wolf_armor"
    bl _item_find
    mov w1, w0
    add x0, x19, #CBODY
    mov w2, #1
    bl _item_set
    ldr w9, [x20, #12]
    str w9, [x19, #(CBODY + SK_DAMAGE)]
2:  CSTR x0, "minecraft:damage_type"
    ldr x1, [x20]
    bl _reg_find
    mov w1, w0
    ldr s8, [x19, #EN_HEALTH]
    mov x0, x19
    ldr s0, [x20, #8]
    mov x2, #0
    bl _ent_hurt
    CHECK "a hit on an armored wolf lands", x21
    ldr s0, [x19, #EN_HEALTH]
    fsub s0, s8, s0
    ldr s1, [x20, #20]
    fabd s0, s0, s1
    ldr s1, wclose
    fcmp s0, s1
    cset w0, mi
    CHECK "what the wolf loses", x21
    ldr w9, [x19, #(CBODY + SK_COUNT)]
    ldr w10, [x19, #(CBODY + SK_DAMAGE)]
    cmp w9, #0
    csinv w10, w10, wzr, gt
    ldr w9, [x20, #16]
    cmp w9, w10
    cset w0, eq
    CHECK "what the armor loses", x21
    add x20, x20, #24
    add w21, w21, #1
    ADR x9, wrowend
    cmp x20, x9
    b.lo 1b
    LEAVE
wclose: .float 1.0e-4

; cube_rules(): Horizon's immune_tests.rs and tnt_rule_tests.rs, and a fall worked out from living.rs and
; movement_restitution.rs (test/cube_fall.py)
.section __TEXT,__const
cimmune: .asciz "minecraft:falling_anvil\0minecraft:falling_block\0minecraft:falling_stalactite\0minecraft:dry_out\0minecraft:spit\0minecraft:stalagmite\0minecraft:sulfur_cube_hot\0minecraft:wind_charge"
.text
.p2align 2
cube_rules:
    ENTER
    ADR x9, _xpl_cb                     ; a blast that only throws things about
    str xzr, [x9]
    ADR x0, _lvl_main
    bl _ent_clear
    bl land
    bl light
    ADR x20, cimmune
    mov w21, #0
1:  CSTR x0, "minecraft:damage_type"
    mov x1, x20
    bl _reg_find
    mov w22, w0
    CUBE dirt, 1
    bl cubehit
    cmp w0, #1
    fcmp s0, #0.0
    cset w9, eq
    and w0, w0, w9
    CHECK "a block in it takes the whole tag", x21
    mov x0, #0
    mov w1, #1
    fmov d0, #-30.0
    fmov d1, d0
    fadd d0, d0, d1
    bl cubenew
    mov x19, x0
    bl cubehit
    fmov s1, #1.0
    fcmp s0, s1
    cset w9, eq
    and w0, w0, w9
    CHECK "without one it hurts", x21
2:  ldrb w9, [x20], #1
    cbnz w9, 2b
    add w21, w21, #1
    cmp w21, #8
    b.lo 1b
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:magic"
    bl _reg_find
    mov w22, w0
    CUBE dirt, 1
    bl cubehit
    fmov s1, #1.0
    fcmp s0, s1
    cset w0, eq
    CHECK "magic hurts with one", #0

    mov w20, #1                         ; the fuse with and without AI
3:  CUBE tnt, 0
    cbz w20, 31f
    ldr w9, [x19, #E_PF]
    orr w9, w9, #PF_NOAI
    str w9, [x19, #E_PF]
31: mov w9, #4
    str w9, [x19, #LD_D2]
    mov w9, #100
    str w9, [x19, #LX_OWN+4]
    mov w9, #10
    strb w9, [x19, #LX_OWN+9]
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_NOGRAV
    str w9, [x19, #EN_FLAGS]
    mov w21, #2                         ; the fuse that must remain
4:  mov x0, x19
    bl _land_tick
    ldr w9, [x19, #LD_D2]
    add w10, w21, #1
    cmp w9, w10
    cset w0, eq
    CHECK "the fuse burns", x21
    add w10, w21, #97
    add w11, w21, #7
    mov w12, #100
    mov w13, #10
    cmp w20, #0
    csel w10, w12, w10, ne
    csel w11, w13, w11, ne
    ldr w9, [x19, #LX_OWN+4]
    ldrb w12, [x19, #LX_OWN+9]
    cmp w9, w10
    ccmp w12, w11, #0, eq
    cset w0, eq
    CHECK "the waits stand still without AI", x21
    subs w21, w21, #1
    b.ne 4b
    mov x0, x19
    bl _land_tick
    ldr w9, [x19, #EN_FLAGS]
    ubfx w0, w9, #15, #1
    CHECK "then it is gone", x20
    subs w20, w20, #1
    b.eq 3b

    CUBE tnt, 1                         ; no fuse while tnt_explodes is off
    ADR x23, _xpl_rules
    ldr w24, [x23]
    and w9, w24, #~XR_TNT
    str w9, [x23]
    ldr x20, [x19, #EN_RNG]
    mov x0, x19
    bl _land_new
    mov x0, x19
    bl cubetick
    ldr x20, [x19, #EN_RNG]
    mov x0, x19
    mov w1, #1
    bl _cube_prime
    str w24, [x23]
    ldr x9, [x19, #EN_RNG]
    ldr w10, [x19, #LD_D2]
    cmp x9, x20
    ccmp w0, #0, #0, eq
    ccmp w10, #0, #0, eq
    cset w0, le
    CHECK "no fuse with the rule off, and no draw", #0
    mov x0, x19
    mov w1, #0
    bl _cube_prime
    ldr w9, [x19, #E_PF]
    ldr w10, [x19, #LD_D2]
    ubfx w9, w9, #10, #1
    and w0, w0, w9
    cmp w10, #121
    cset w9, eq
    and w0, w0, w9
    CHECK "a fuse of 120, and it is invulnerable", #0

    ADR x0, _lvl_main                   ; without the holes of the blasts
    bl _ent_clear
    bl land
    bl light
    ADR x22, falls                      ; the falls
5:  ldr x0, [x22]
    mov w1, #0
    ldr d0, cfrom
    bl cubenew
    mov x19, x0
    ldr d0, cpush
    str d0, [x19, #EN_VEL]
    mov w21, #0
    add x23, x22, #8
6:  mov x0, x19
    bl _land_tick
    add w21, w21, #1
    ldr x9, [x23]
    cmp w9, w21
    b.ne 6b
    ldp d0, d1, [x19, #EN_POS]
    ldp d2, d3, [x23, #8]
    fabd d0, d0, d2
    fabd d1, d1, d3
    ldr d4, clclose
    fcmp d0, d4
    fccmp d1, d4, #0, mi
    cset w0, mi
    cbnz w0, 61f
    sub sp, sp, #32                     ; what it is instead
    ldp d0, d1, [x19, #EN_POS]
    str x21, [sp]
    stp d0, d1, [sp, #8]
    CSTR x0, "  tick %d: x %.17g y %.17g\n"
    bl _printf
    add sp, sp, #32
    mov w0, #0
61:
    CHECK "a fall and its bounces", x21
    add x23, x23, #24
    ldr x9, [x23]
    cbnz x9, 6b
    add x22, x23, #8
    ldr x9, [x22]
    cbnz x9, 5b
    LEAVE
.p2align 3
cfrom: .double -55.0
cpush: .double 0.3
; cubetick(x0 EN*), once
cubetick:
    b _land_tick
; cubehit(x19 EN*, w22 damage type) -> w0 its answer, s0 the health it cost
cubehit:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr s0, [x19, #EN_HEALTH]
    str s0, [sp, #16]
    mov x0, x19
    mov w1, w22
    fmov s0, #1.0
    mov x2, #0
    bl _ent_hurt
    ldr s0, [sp, #16]
    ldr s1, [x19, #EN_HEALTH]
    fsub s0, s0, s1
    ldp x29, x30, [sp], #32
    ret
.section __TEXT,__cstring,cstring_literals
cslime: .asciz "minecraft:oak_planks"
cwool: .asciz "minecraft:white_wool"
.section __DATA,__const
.p2align 3
; item, then tick and place until 0; test/cube_fall.py
falls:
    .quad cslime
    .quad 5
    .double 1.9973025171532857, -55.79968009025033
    .quad 10
    .double 3.4878795100427795, -58.59736140412703
    .quad 15
    .double 4.900631050182798, -57.95972937002632
    .quad 20
    .double 6.200581518268354, -56.16114439717269
    .quad 30
    .double 8.782991483734786, -58.563769237503784
    .quad 40
    .double 11.127566850926291, -56.84181528154105
    .quad 60
    .double 15.33270627755623, -57.620762431941415
    .quad 80
    .double 18.874925649803142, -59.87045167186944
    .quad 100
    .double 21.749319095302976, -58.737307187765104
    .quad 120
    .double 24.03816363036441, -59.217814130050485
    .quad 0
    .quad cwool
    .quad 5
    .double 1.5865614588532175, -55.74393300958376
    .quad 10
    .double 2.0355906163099564, -58.15735103389338
    .quad 15
    .double 2.2181231404612514, -58.725172373146385
    .quad 20
    .double 2.285606657101103, -57.197500725711784
    .quad 30
    .double 2.3166767310192236, -59.9487136977345
    .quad 40
    .double 2.3166767310192236, -58.427158627134396
    .quad 60
    .double 2.3166767310192236, -59.22013218111495
    .quad 80
    .double 2.3166767310192236, -59.51106485924684
    .quad 100
    .double 2.3166767310192236, -59.771265253669306
    .quad 120
    .double 2.3166767310192236, -59.92485942090777
    .quad 0
    .quad 0
.text
.p2align 2

.globl _al_replay
_al_replay:
    ENTER 32
    ldr x19, [x1, #8]
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init                     ; opens the pack
    cbz w0, 1f
    CSTR x0, "animal_land: SKIP, no build/pack/26.4.1.pack"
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
    cbnz w0, 8f
    bl cube_launch
    b 11f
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
    CSTR x0, "minecraft:bee"
    bl _ent_find
    ADR x9, beetype
    str w0, [x9]
    CSTR x0, "minecraft:chicken"
    bl _ent_find
    ADR x9, chicken
    str w0, [x9]
    ADR x0, idle
    mov w9, #-1
    str w9, [x0, #BE_TYPE]              ; hives let bees in from the first tick of any block entity on
    bl _bg_be_tick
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
9:  bl al_final
    bl view_rules
    bl wolf_rules
    bl cube_rules
    bl cat_rules
    bl walk_rules
    bl panda_rules
    mov x0, #0
    bl _fflush
    CSTR x0, "animal_land"
    bl _t_done
    LEAVE
