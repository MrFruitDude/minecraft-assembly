; The water and air animals against recordings of Horizon, tick by tick: build/fixtures2/aw_trace.bin, 128 bytes a tick, asked
; for in docs/oracle/animal_water.md, made by tools/oracle2/src/client/water.rs. Each run goes on after a difference; the
; first one is told. With -defsym DUMP=1 what this side did is written to build/t_animal_water/aw_mine.bin.
;   TN=animal_water_trace and the modules of t_animal_water_ghast.s, with mobstep and projectile: a stroke in water draws
;   two numbers, and the angles come from the game's own table
.set AWATER_DEFS_ONLY, 1
.include "test.inc"
.include "parity.inc"
.include "../animal_water.s"
.set BRAIN_DEFS_ONLY, 1
.include "../animal_water_brain.s"
.set ANIMAL_DEFS_ONLY, 1
.include "../animal_land_ops.s"
.include "../../test/animal_water_help.inc"
.include "../../test/stub_ai.s"
.set RUNS, 16
.section __TEXT,__fallback,regular,pure_instructions
    .long 0
.irp f, _explode_as, _tnt_light, _tnt_tick, _vit_heal, _xpl_box, _xpl_boxes, _xpl_cb, _xpl_eye, _xpl_fire, _xpl_init, _xpl_move, _xpl_player_id, _xpl_ray, _xpl_rules
    .globl \f
    .weak_definition \f
\f:
.endr
    mov w0, #0
    ret
.text
.p2align 2
FN _hostile_brightness                  ; hostile.s's: the light at the eyes
    stp x29, x30, [sp, #-16]!
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    ldr x9, [x0, #EN_AI]
    ldr s3, [x9, #AI_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    ldr x0, [x0, #EN_LEVEL]
    bl _ai_brightness
    ldp x29, x30, [sp], #16
    ret
.section __TEXT,__cstring,cstring_literals
.irp n, tropical_fish, pufferfish, glow_squid, cod, axolotl, tadpole, dolphin, frog, allay, nautilus, zombie_nautilus, happy_ghast
Ln_\n: .asciz "minecraft:\n"
.endr
.section __DATA,__const
.p2align 3
.macro RUN name, x, y, kind=0           ; kind 1 fish of a school, 2 axolotl, 3 tadpole, 4 ghast, 5 ghastling
    .quad Ln_\name
    .double \x, \y
    .quad \kind
.endm
runs:
    RUN tropical_fish, 0.5, -57.5, 1
    RUN tropical_fish, 12.5, -60, 1
    RUN pufferfish, 0.5, -57.5
    RUN glow_squid, 0.5, -57.5
    RUN glow_squid, 12.5, -60
    RUN cod, 0.5, -57.5, 1
    RUN axolotl, 0.5, -57.5, 2
    RUN axolotl, 12.5, -60, 2
    RUN tadpole, 0.5, -57.5, 3
    RUN dolphin, 0.5, -57.5
    RUN frog, 12.5, -60
    RUN allay, 12.5, -58
    RUN nautilus, 0.5, -57.5
    RUN zombie_nautilus, 0.5, -57.5
    RUN happy_ghast, 12.5, -50, 4
    RUN happy_ghast, 12.5, -50, 5
brains: .quad 0, 0, _brain_axolotl, _brain_tadpole, _brain_ghastling, _brain_ghastling
near:   .double 5000, -60, 0            ; where the player is: far, by the pufferfish, by the cod
        .double 1.5, -58, 0.5
        .double 6.5, -58, 0.5
.section __TEXT,__const
fields: .ascii "flags\0\0\0x\0\0\0\0\0\0\0y\0\0\0\0\0\0\0z\0\0\0\0\0\0\0vx\0\0\0\0\0\0vy\0\0\0\0\0\0vz\0\0\0\0\0\0"
        .ascii "yaw\0\0\0\0\0body yawhead yawpitch\0\0\0health\0\0air\0\0\0\0\0own 0\0\0\0own 1\0\0\0own 2\0\0\0own 3\0\0\0"
        .ascii "random\0\0"
.text
.p2align 2
; layer(w0 y, x1 name, w2 half its side): one layer around 0, 0; -32 to 31 when that is 32
layer:
    ENTER
    mov w19, w0
    mov w20, w2
    mov x0, x1
    bl _st_find
    mov w21, w0
    neg w22, w20
1:  neg w23, w20
2:  ADR x0, _stub_level
    mov w1, w22
    mov w2, w19
    mov w3, w23
    mov w4, w21
    mov w5, #0
    bl _lvl_set                         ; outside of the level nothing happens
    add w23, w23, #1
    cmp w23, w20
    b.le 2b
    add w22, w22, #1
    cmp w22, w20
    b.le 1b
    LEAVE

.macro LAYER y, name, half
    mov w0, #\y
    CSTR x1, "minecraft:\name"
    mov w2, #\half
    bl layer
.endm
.set COD_FLOCKT, EN_EXTRA+60            ; passive.s's U_FLOCKT
; flockdelay(x19 EN*): FollowFlockLeaderGoal.nextStartTick once more, by hand: (200 + r(200) % 20 + 1) / 2
flockdelay:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x19, #EN_RNG
    mov w1, #200
    bl _lr_bound
    mov w9, #20
    udiv w10, w0, w9
    msub w0, w10, w9, w0
    add w0, w0, #201
    lsr w0, w0, #1
    ldr x9, [x19, #EN_AI]
    add x9, x9, #UA_FLOCKT
    add x10, x19, #COD_FLOCKT
    cmp w25, #5                         ; the cod keeps it where passive.s does
    csel x9, x10, x9, eq
    str w0, [x9]
    ldp x29, x30, [sp], #16
    ret

; The recorder's world is wider than the stub's and has real light. These stand in for the stub's weak ones
FN _lvl_get
    add w9, w1, #96                 ; its 13 by 13 chunks
    add w10, w3, #96
    mov w11, #208
    cmp w9, w11
    ccmp w10, w11, #2, lo
    b.hs 1f
    add w9, w1, #32
    add w10, w3, #32
    orr w9, w9, w10
    cmp w9, #64
    b.lo 2f
    add w9, w2, #64                 ; outside of the array: the four layers
    cmp w9, #4
    b.hs 1f
    mov w1, wzr
    mov w3, #20
2:  b _sreal_get
1:  mov w0, #0
    ret
FN _lvl_loaded
    add w9, w1, #96
    add w10, w2, #96
    mov w11, #208
    cmp w9, w11
    ccmp w10, w11, #2, lo
    cset w0, lo
    ret
FN _lvl_height
    add w9, w1, #32
    add w10, w2, #32
    orr w9, w9, w10
    cmp w9, #64
    b.hs 1f
    b _sreal_height
1:  mov w0, #-60
    ret
; sky light only: 15 above everything, one less for every block of water above, none in solid ground
FN _lvl_light
    add w9, w1, #8
    add w10, w3, #8
    cmp w9, #17
    ccmp w10, #17, #2, lo
    b.hs 2f
    mov w9, #-54                    ; the basin: water from -60 to -55
    subs w9, w9, w2
    b.le 3f
    cmp w9, #6
    b.gt 4f
    mov w0, #15
    sub w0, w0, w9
    lsl w0, w0, #4
    ret
2:  add w9, w1, #9
    add w10, w3, #9
    cmp w9, #19
    ccmp w10, #19, #2, lo
    mov w9, #-60
    mov w10, #-54                   ; its rim
    csel w9, w10, w9, lo
    cmp w2, w9
    b.lt 4f
3:  mov w0, #0xF0
    ret
4:  mov w0, #0
    ret

; build/fixtures2/aw_final.bin: Horizon's finalize of four animals in a row, 13 species, 64 seeds. Its records of 48 bytes:
; species, seed, member, flags (1 left handed, 2 alone, 4 has a leader), three variants, age, the bonus of the follow
; range, the shared random's state afterwards
.section __DATA,__const
.p2align 3
kinds:
.irp n, tropical_fish, pufferfish, glow_squid, 0, 0, axolotl, dolphin, frog, tadpole, nautilus, zombie_nautilus, happy_ghast, allay
.ifc \n,0
    .quad 0                             ; cod and salmon are passive.s's
.else
    .quad Ln_\n
.endif
.endr
.text
.p2align 2
.macro SAME r, want, name          ; of species w22, which the message counts
    cmp \r, \want
    cset w0, eq
    CHECK "\name", x22
.endm
packs:
    ENTER 48
    CSTR x0, "aw_final.bin"
    add x1, sp, #32
    bl _ai_load
    cbz x0, 99f
    mov x20, x0
    ldr x21, [sp, #32]
    add x21, x21, x20
    mov w28, #0                         ; compared
    adrp x9, _passive_biome_fn@PAGE
    str xzr, [x9, _passive_biome_fn@PAGEOFF]
1:  ldp w22, w23, [x20]
    ldr w24, [x20, #8]
    ADR x9, kinds
    ldr x27, [x9, w22, uxtw #3]
    cbz x27, 8f
    cbnz w24, 2f
    ADR x0, _stub_level
    bl _ent_clear
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    ADR x9, _stub_level
    add x0, x9, #LVL_RNG
    mov w1, w23
    bl _lr_seed
2:  mov x0, x27
    bl _ent_find
    mov w1, w0
    ADR x0, _stub_level
    fmov d0, #0.5
    mov x9, #64
    scvtf d1, x9
    fmov d2, #0.5
    bl _ent_spawn
    mov x19, x0
    ADR x1, _stub_level
    mov w2, #0                          ; natural
    mov x3, sp
    CKCALL _awater_finalize_g
    ldr w9, [x19, #W_DFLAGS]
    ubfx w25, w9, #1, #1
    cbnz w22, 3f
    ldr w9, [x19, #W_U]
    orr w25, w25, w9, lsl #1
    ldr x9, [x19, #EN_AI]
    ldr x9, [x9, #UA_LEADER+WH_WHO]
    cmp x9, #0
    cset w9, ne
    orr w25, w25, w9, lsl #2
3:  ldr w9, [x20, #12]
    SAME w25, w9, "hand, alone and leader"
    cbnz w22, 4f
    ldr w10, [x19, #TF_PATTERN]
    ldr w11, [x19, #TF_SHAPE]
    add w11, w11, w11, lsl #1
    add w25, w10, w11, lsl #1
    ldr w9, [x20, #16]
    SAME w25, w9, "the pattern"
    ldr w25, [x19, #TF_BASE]
    ldr w9, [x20, #20]
    SAME w25, w9, "the colour of the body"
    ldr w25, [x19, #TF_DYE]
    ldr w9, [x20, #24]
    SAME w25, w9, "the colour of the pattern"
    b 5f
4:  mov w9, #((1 << 5) | (1 << 7) | (1 << 10)) ; axolotl, frog, zombie nautilus
    lsr w9, w9, w22
    tbz w9, #0, 5f
    ldr w25, [x19, #EN_DATA0]
    ldr w9, [x20, #16]
    SAME w25, w9, "the variant"
5:  ldr w25, [x19, #W_AGE]
    ldr w9, [x20, #28]
    SAME w25, w9, "the age"
    ldr x25, [x19, #W_FOLLOW]
    ldr x9, [x20, #32]
    SAME x25, x9, "how much farther it sees"
    ADR x9, _stub_level
    ldr x25, [x9, #LVL_RNG]
    ldr x9, [x20, #40]
    SAME x25, x9, "the random afterwards"
    add w28, w28, #1
8:  add x20, x20, #48
    cmp x20, x21
    b.lo 1b
    EQ w28, 2816, "11 species of 64 seeds and four animals"
99: LEAVE

FN _main
    ENTER 176
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP animal_water_trace: no data pack"
    bl _puts
    b 99f
1:  CSTR x0, "aw_trace.bin"
    add x1, sp, #160
    bl _ai_load
    cbz x0, 99f
    mov x20, x0
    ldr x21, [sp, #160]
    add x21, x21, x20
    bl setup
    CKCALL _proj_init
.ifdef DUMP
    CSTR x0, "build/t_animal_water/aw_mine.bin"
    CSTR x1, "wb"
    bl _fopen
    str x0, [sp, #168]
.endif
new:
    ldp w25, w26, [x20]                 ; scenario, seed
    ADR x0, _stub_level
    bl _ent_clear
    bl _stub_clear
    bl _stub_reset
    LAYER -64, bedrock, 32
    LAYER -63, dirt, 32
    LAYER -62, dirt, 32
    LAYER -61, grass_block, 32
.irp y, -60, -59, -58, -57, -56, -55
    LAYER \y, stone, 9
    LAYER \y, water, 8
.endr
    ADR x9, _stub_level
    mov w10, #2
    str w10, [x9, #LVL_DIFFICULTY]
    mov x10, #6000
    str x10, [x9, #LVL_DAYTIME]
    mov x10, #1000
    str x10, [x9, #LVL_TIME]
    add x0, x9, #LVL_RNG
    mov x1, #0
    bl _lr_seed
    ADR x9, _ai_world
    mov w10, #(AWF_BRIGHT | AWF_GRIEF)
    mov w11, #-63
    stp w10, w11, [x9]
    ADR x10, near
    cmp w25, #2
    cset w11, eq
    cmp w25, #5
    mov w12, #2
    csel w11, w12, w11, eq
    mov w12, #24
    umaddl x10, w11, w12, x10
    ldp d0, d1, [x10]
    ldr d2, [x10, #16]
    mov w0, #TIF_PLAYER
    bl playerat
    ADR x9, _ai_player                  ; eyes as an f32 above the feet, and the box of an f32
    ldr d1, [x9, #PV_POS+8]
    FS s3, 0x3fcf5c29
    fcvt d3, s3
    fadd d3, d1, d3
    str d3, [x9, #PV_EYEY]
    ADR x9, _ent_g
    MOV32 w10, 99999
    str w10, [x9, #G_NEXTID]            ; the animal is number 100000
    ADR x22, runs
    ubfiz x9, x25, #5, #32
    add x22, x22, x9
    ldr x0, [x22]
    ldp d0, d1, [x22, #8]
    fmov d2, #0.5
    bl spawn
    mov x19, x0
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x19, #EN_FLAGS]
    ldr x23, [x22, #24]
    cmp x23, #5
    b.ne 1f
    mov x0, x19
    mov w1, #-24000
    bl _awater_set_age
1:  add x0, x19, #EN_RNG
    mov w1, w26
    bl _lr_seed
    cmp x23, #1                         ; what the recorder draws again
    b.lo 3f
    b.hi 2f
    bl flockdelay
    b 3f
2:  ADR x9, brains
    ldr x1, [x9, x23, lsl #3]
    ldr w24, [x19, #EN_ID]
    str w26, [x19, #EN_ID]              ; its gates shuffle by the seed here
    mov x0, x19
    bl _brain_init
    str w24, [x19, #EN_ID]
3:  cmp w25, #3                         ; a squid's first speed comes from before the seed
    ccmp w25, #4, #4, ne
    b.ne 4f
    ldr w9, [x20, #92]
    str w9, [x19, #GS_TSPD]
4:  mov w27, #0                         ; ticks until the first difference, w28 1 after it
    mov w28, #0
tick:
    ADR x9, _stub_level
    ldr x10, [x9, #LVL_TIME]
    add x10, x10, #1
    str x10, [x9, #LVL_TIME]
    ADR x9, _ai_player                  ; checkDespawn (spawn.s in the game): a player within 32 blocks
    ldp d0, d1, [x9, #PV_POS]
    ldr d2, [x9, #PV_POS+16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    MOV32 w10, 1024
    scvtf d1, w10
    fcmp d0, d1
    b.pl 1f
    str wzr, [x19, #EN_NOACTION]
1:  ADR x0, _stub_level
    CKCALL _ent_tick_all
    mov x24, sp
    ldp q0, q1, [x20]
    stp q0, q1, [x24]
    ldr w9, [x19, #EN_FLAGS]
    ubfx w22, w9, #1, #1                ; on the ground
    ubfx w10, w9, #2, #1
    orr w22, w22, w10, lsl #1           ; against a wall
    tst w9, #EF2_INWATER
    cset w10, ne
    orr w22, w22, w10, lsl #2
    mov w11, #EF2_REMOVED
    and w10, w9, #1
    tst w9, w11
    csel w10, w10, wzr, eq
    orr w22, w22, w10, lsl #4
    tst w9, #EF2_BABY
    cset w10, ne
    orr w22, w22, w10, lsl #5
    ldr x9, [x19, #EN_AI]
    cbz x9, 1f
    mov w10, #(AI_PATH+PH_HAS)
    ldr w10, [x9, x10]
    cmp w10, #0
    cset w10, ne
    orr w22, w22, w10, lsl #3
1:  str w22, [x24, #12]
    ldp q0, q1, [x19, #EN_POS]          ; the position ends with something else
    ldr x9, [x19, #EN_POS+16]
    str q0, [x24, #16]
    str x9, [x24, #32]
    ldr q0, [x19, #EN_VEL]
    ldr x9, [x19, #EN_VEL+16]
    str q0, [x24, #40]
    str x9, [x24, #56]
    ldr w9, [x19, #EN_YAW]
    ldr w10, [x19, #EN_BODYYAW]
    stp w9, w10, [x24, #64]
    ldr w9, [x19, #EN_HEADYAW]
    ldr w10, [x19, #EN_PITCH]
    stp w9, w10, [x24, #72]
    ldr w9, [x19, #EN_HEALTH]
    ldr w10, [x19, #EN_AIR]
    stp w9, w10, [x24, #80]
    stp xzr, xzr, [x24, #88]
    cmp w25, #2
    b.ne 2f
    ldr w9, [x19, #EN_DATA0]
    ldr w10, [x19, #PU_INFLATE]
    stp w9, w10, [x24, #88]
    ldr w9, [x19, #PU_DEFLATE]
    str w9, [x24, #96]
2:  cmp w25, #3
    ccmp w25, #4, #4, ne
    b.ne 3f
    ldr w9, [x19, #GS_MOVE]
    ldr w10, [x19, #GS_TSPD]
    stp w9, w10, [x24, #88]
    ldr w9, [x19, #GS_RSPD]
    ldr w10, [x19, #GS_XROT]
    stp w9, w10, [x24, #96]
3:  ldr x9, [x19, #EN_RNG]
    str x9, [x24, #104]
    ADR x9, _stub_level
    ldr x9, [x9, #LVL_RNG]
    str x9, [x24, #112]
    str xzr, [x24, #120]
.ifdef DUMP
    mov x0, x24
    mov x1, #128
    mov x2, #1
    ldr x3, [sp, #168]
    bl _fwrite
.endif
    cbnz w28, 7f
    mov w9, #12
4:  ldr w11, [x24, w9, uxtw]
    ldr w12, [x20, w9, uxtw]
    cmp w11, w12
    b.eq 41f
    sub w10, w9, #64                    ; an angle of -0 is one of 0
    cmp w10, #12
    b.hi 5f
    orr w10, w11, w12
    mov w13, #0x80000000
    cmp w10, w13
    b.ne 5f
41:
    add w9, w9, #4
    cmp w9, #112
    b.lo 4b
    add w27, w27, #1
    b 7f
5:  mov w28, #1
    sub w10, w9, #16                    ; the field's name
    lsr w10, w10, #3
    add w10, w10, #1
    cmp w9, #12
    csel w10, wzr, w10, eq
    sub w13, w9, #64
    lsr w13, w13, #2
    add w13, w13, #7
    cmp w9, #64
    csel w10, w13, w10, hs
    cmp w9, #104
    mov w13, #17
    csel w10, w13, w10, hs
    ADR x13, fields
    add x13, x13, w10, uxtw #3
    ldr w0, [x20, #8]
    sub sp, sp, #64
    stp x25, x26, [sp]
    stp x0, x13, [sp, #16]
    stp x11, x12, [sp, #32]
    CSTR x0, "  scenario %lld seed %lld: tick %lld differs in %.8s: %llx, should be %llx\n"
    bl _printf
    add sp, sp, #64
7:  add x20, x20, #128
    cmp x20, x21
    b.hs 8f
    ldp w0, w1, [x20]
    cmp w0, w25
    ccmp w1, w26, #0, eq
    b.eq tick
8:  cmp w28, #0
    cset w0, eq
    CHECK "as in Horizon", x25
    cmp x20, x21
    b.lo new
.ifdef DUMP
    ldr x0, [sp, #168]
    bl _fclose
.endif
    bl packs
99: CSTR x0, "animal_water_trace"
    bl _t_done
    LEAVE
