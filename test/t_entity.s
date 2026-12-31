;   tools/t.sh entity ../test/stub_piston player blocks jmath rng nbt ../test/stub_level ../test/stub_world ../test/stub_pack \
;     ../test/stub_inv
; Entities on the flat stub level: the pool, movement, fluids, living travel, damage. Their NBT is
; entsave.s's. Expected values are Horizon's own 200-tick runs (build/fixtures2/ent_living.bin), hand
; arithmetic, values in Horizon's tests, or _phys_step (checked against Horizon's fixture in t_player.s).
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.include "test.inc"
DCONSTS

; stub_pack.s states
.set S_AIR, 0
.set S_STONE, 1
.set S_SLAB, 2
.set S_WATER, 3
.set S_ICE, 4
.set S_WATER1, 5
.set S_FALLING, 12
.set S_LAVA, 13
.set S_COBWEB, 14
.set S_SLIME, 15
.set S_SOUL, 16
.set S_HONEY, 17
.set S_LADDER, 18
.set S_BUBDOWN, 19
.set S_BUBUP, 20
.set S_FENCE, 21
.set S_SAND, 22
.set S_HAY, 23
.set S_FIRE, 24
.set S_MAGMA, 25
.set S_POWDER, 26

.macro SETB x, y, z, s
    ADR x0, _stub_level
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    mov w4, #\s
    mov w5, #0
    bl _lvl_set
.endm
; fills x0..x1, y0..y1, z0..z1
.macro FILL x0, y0, z0, x1, y1, z1, s
    ADR x9, Lfillargs
    MOV32 w10, \x0
    MOV32 w11, \y0
    stp w10, w11, [x9]
    MOV32 w10, \z0
    MOV32 w11, \x1
    stp w10, w11, [x9, #8]
    MOV32 w10, \y1
    MOV32 w11, \z1
    stp w10, w11, [x9, #16]
    mov w10, #\s
    str w10, [x9, #24]
    bl Lfill
.endm
.macro DBL d, v
    .section __TEXT,__literal8,8byte_literals
    .p2align 3
Ldbl\@: .double \v
    .text
    adrp x17, Ldbl\@@PAGE
    ldr \d, [x17, Ldbl\@@PAGEOFF]
.endm
; x19 = a new entity of the type at the position
.macro SPAWN type, x, y, z
    CSTR x0, "minecraft:\type"
    bl _ent_find
    mov w1, w0
    ADR x0, _stub_level
    DBL d0, \x
    DBL d1, \y
    DBL d2, \z
    CKCALL _ent_spawn
    mov x19, x0
.endm
; d register \d has the bits of constant \v
.macro EQD name, d, v
    fmov x9, \d
    DBL d31, \v
    fmov x10, d31
    cmp x9, x10
    cset w0, eq
    CHECK "\name", x9
.endm
.macro EQW name, w, v
    MOV32 w10, \v
    mov w11, \w
    cmp w11, w10
    cset w9, eq
    mov w0, w9
    CHECK "\name", x11
.endm

FN _main
    ENTER 512
    bl _jm_init
    ADR x9, _ent_g
    mov x10, #7
    str x10, [x9, #G_SEED]
    bl _stub_reset
    CKCALL _ent_init
    CHECK "init", x0
    bl Tpool
    bl Tgrid
    bl Tcollide
    bl Tsupport
    bl Tfluid
    bl Ttravel
    bl Tfall
    bl Thurt
    bl Tpush
    bl Tmore
    bl Tfixliving
    CSTR x0, "entity"
    bl _t_done
    LEAVE

Lfill:
    ENTER
    ADR x19, Lfillargs
    ldr w20, [x19]
1:  ldr w9, [x19, #12]
    cmp w20, w9
    b.gt 9f
    ldr w21, [x19, #4]
2:  ldr w9, [x19, #16]
    cmp w21, w9
    b.gt 5f
    ldr w22, [x19, #8]
3:  ldr w9, [x19, #20]
    cmp w22, w9
    b.gt 4f
    ADR x0, _stub_level
    mov w1, w20
    mov w2, w21
    mov w3, w22
    ldr w4, [x19, #24]
    bl _lvl_set
    add w22, w22, #1
    b 3b
4:  add w21, w21, #1
    b 2b
5:  add w20, w20, #1
    b 1b
9:  LEAVE

; every entity gone, all air
Lreset:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, _stub_level
    CKCALL _ent_clear
    bl _stub_reset
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- pool
Lcountone:
    ldr w9, [x1]
    add w9, w9, #1
    str w9, [x1]
    ldr w9, [x1, #4]                ; ids rise in joining order
    ldr w10, [x0, #EN_ID]
    cmp w10, w9
    b.gt 1f
    str wzr, [x1]
1:  str w10, [x1, #4]
    ret
; removes itself and spawns another
Lchurn:
    ENTER
    mov x19, x0
    mov x20, x1
    bl _ent_remove
    mov x0, x19
    bl _ent_remove
    ldr x0, [x19, #EN_LEVEL]
    ldr w1, [x19, #EN_TYPE]
    ldr d0, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS+8]
    ldr d2, [x19, #EN_POS+16]
    bl _ent_spawn
    ldr w9, [x20]
    add w9, w9, #1
    str w9, [x20]
    LEAVE

Tpool:
    ENTER 64
    bl Lreset
    SPAWN cow, -1.5, 3, 2.25
    cmp x19, #0
    cset w0, ne
    CHECK "spawn", x19
    ldr w20, [x19, #EN_ID]
    mov w0, w20
    CKCALL _ent_by_id
    cmp x0, x19
    cset w0, eq
    CHECK "by id", x20
    ldr s0, [x19, #EN_HEALTH]
    fmov s1, #10.0
    fcmp s0, s1
    cset w0, eq
    CHECK "health from the type", x20
    ldr x9, [x19, #EN_UUID]
    lsr x9, x9, #12
    and x9, x9, #15
    EQW "uuid version 4", w9, 4
    ldr x9, [x19, #EN_UUID+8]
    lsr x9, x9, #62
    EQW "uuid variant", w9, 2
    mov x0, x19
    mov w1, #7777
    CKCALL _ent_set_id
    mov w0, #7777
    bl _ent_by_id
    cmp x0, x19
    cset w0, eq
    CHECK "found by its new id", x0
    mov w0, w20
    bl _ent_by_id
    cmp x0, #0
    cset w0, eq
    CHECK "not by the old one", x0
    ; someone targets it, then it goes
    mov x21, x19
    SPAWN zombie, 5, 3, 5
    str x21, [x19, #EN_TARGET]
    mov x0, x21
    CKCALL _ent_remove
    ldr x9, [x19, #EN_TARGET]
    cmp x9, #0
    cset w0, eq
    CHECK "a removed target is forgotten", x9
    ; 200 more (over three slabs), counted in order, then churned inside the loop
    mov w22, #199
1:  SPAWN cow, 1, 1, 1
    subs w22, w22, #1
    b.ne 1b
    stp wzr, wzr, [sp]
    ADR x0, _stub_level
    ADR x1, Lcountone
    mov x2, sp
    CKCALL _ent_each
    ldr w9, [sp]
    EQW "each visits all in order", w9, 200
    stp wzr, wzr, [sp]
    ADR x0, _stub_level
    ADR x1, Lchurn
    mov x2, sp
    CKCALL _ent_each
    ldr w9, [sp]
    EQW "a loop skips what it spawns", w9, 200
    stp wzr, wzr, [sp]
    ADR x0, _stub_level
    ADR x1, Lcountone
    mov x2, sp
    bl _ent_each
    ldr w9, [sp]
    EQW "as many after the churn", w9, 200
    ADR x0, _stub_level
    mov w1, #999
    CKCALL _ent_spawn
    cmp x0, #0
    cset w0, eq
    CHECK "unknown type", x0
    bl Lreset
    ADR x9, _stub_level
    ldr x9, [x9, #LVL_ENTS]
    ldr w9, [x9, #LE_COUNT]
    EQW "clear", w9, 0
    LEAVE

; ---------------------------------------------------------------- _ent_in_box against a plain walk
; 1000 entities in x, z -32..32. 300 random boxes. The plain walk here is written on its own.
Tgrid:
    ENTER 16480
    bl Lreset
    ADR x28, Lrng
    mov x0, x28
    mov x1, #99
    bl _lr_seed
    mov w22, #1000
1:  bl Lrand64                      ; -32..32
    fmov d8, d0
    bl Lrand64
    fmov d9, d0
    CSTR x0, "minecraft:cow"
    tbz w22, #0, 2f
    CSTR x0, "minecraft:item"
2:  bl _ent_find
    mov w1, w0
    ADR x0, _stub_level
    fmov d0, d8
    fmov d1, #4.0
    fmov d2, d9
    bl _ent_spawn
    tst w22, #7                     ; some move after they are filed
    b.ne 3f
    mov x20, x0
    bl Lrand64
    fmov d8, d0
    bl Lrand64
    fmov d2, d0
    fmov d0, d8
    fmov d1, #5.0
    mov x0, x20
    CKCALL _ent_set_pos
3:  subs w22, w22, #1
    b.ne 1b
    mov w22, #300
4:  bl Lrand64
    fmov d8, d0
    bl Lrand64
    fmov d9, d0
    mov x0, x28
    bl _lr_double
    fmov d1, #8.0
    fmul d0, d0, d1
    tst w22, #15                    ; now and then a huge one
    b.ne 5f
    fmul d0, d0, d1
5:  fadd d3, d8, d0
    fadd d5, d9, d0
    stp d8, d1, [sp]
    fmov d1, #4.5
    str d1, [sp, #8]
    stp d9, d3, [sp, #16]
    fmov d4, #6.0
    stp d4, d5, [sp, #32]
    ADR x0, _stub_level
    mov x1, sp
    add x2, sp, #64
    mov w3, #1000
    CKCALL _ent_in_box
    mov w23, w0
    ; the plain walk
    ADR x9, _stub_level
    ldr x9, [x9, #LVL_ENTS]
    ldr x24, [x9, #LE_HEAD]
    mov w25, #0
    mov w26, #1
6:  cbz x24, 8f
    BOXOF x24
    add x9, sp, #8192
    STBOX x9, 64
    add x9, x9, #64
    mov x10, sp
    MISS x9, x10, 7f
    cmp w25, w23
    b.hs 61f
    add x9, sp, #64
    ldr x9, [x9, w25, uxtw #3]
    cmp x9, x24
    b.eq 62f
61: mov w26, #0
62: add w25, w25, #1
7:  ldr x24, [x24, #E_LNEXT]
    b 6b
8:  cmp w25, w23
    csel w0, w26, wzr, eq
    CHECK "in box", x22
    ; a cap keeps the first ones
    ldr x27, [sp, #64]
    cbz w23, 9f
    ADR x0, _stub_level
    mov x1, sp
    add x2, sp, #64
    mov w3, #1
    bl _ent_in_box
    ldr x9, [sp, #64]
    cmp x9, x27
    ccmp w0, #1, #0, eq
    cset w0, eq
    CHECK "in box, one wanted", x22
9:  subs w22, w22, #1
    b.ne 4b
    bl Lreset
    LEAVE
Lrand64:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x28
    bl _lr_double
    mov w9, #64
    scvtf d1, w9
    fmul d0, d0, d1
    mov w9, #32
    scvtf d1, w9
    fsub d0, d0, d1
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- collision
; Random blocks and moves: _ent_collide with a step of 0.6 must give what _phys_step gives over all
; the boxes around (it filters them itself).
Tcollide:
    ENTER 62000
    bl Lreset
    ADR x28, Lrng
    mov w22, #0                     ; a field of slabs, soul sand, fences, stone and honey
1:  mov x0, x28
    mov w1, #14
    bl _lr_bound
    ADR x9, Lfield
    ldrb w4, [x9, w0, uxtw]
    and w1, w22, #15
    ubfx w3, w22, #4, #4
    lsr w2, w22, #8
    sub w1, w1, #8                  ; negative coordinates too
    sub w3, w3, #8
    ADR x0, _stub_level
    bl _lvl_set
    add w22, w22, #1
    cmp w22, #16*16*3
    b.lo 1b
    SPAWN zombie, 0, 0, 0
    mov w22, #3000
2:  bl Lrand64
    fmov d1, #8.0
    fdiv d8, d0, d1                 ; -4..4
    bl Lrand64
    fmov d1, #8.0
    fdiv d9, d0, d1
    bl Lrand64
    fmov d1, #16.0
    fdiv d10, d0, d1
    fmov d1, #2.0
    fadd d10, d10, d1               ; 0..4
    tst w22, #1                     ; often exactly on a face
    b.ne 3f
    fmov d1, #2.0
    fmul d10, d10, d1
    frintm d10, d10
    fdiv d10, d10, d1
3:  mov x0, x19
    fmov d0, d8
    fmov d1, d10
    fmov d2, d9
    bl _ent_set_pos
    bl Lrand64
    fmov d1, #20.0
    fdiv d11, d0, d1
    bl Lrand64
    fmov d1, #20.0
    fdiv d12, d0, d1
    bl Lrand64
    fmov d1, #20.0
    fdiv d13, d0, d1
    stp d11, d12, [sp]
    str d13, [sp, #16]
    ubfx w24, w22, #1, #1
    ldr w9, [x19, #EN_FLAGS]
    bfi w9, w24, #1, #1
    str w9, [x19, #EN_FLAGS]
    mov x0, x19
    mov x1, sp
    add x2, sp, #32
    CKCALL _ent_collide
    BOXOF x19
    STBOX sp, 64
    fmov d6, #3.0                   ; far more than it can touch
    fneg d6, d6
    DEFLATE
    STBOX sp, 112
    ADR x0, _stub_level
    add x1, sp, #112
    add x2, sp, #160
    mov w3, #1280
    mov x4, #0
    CKCALL _ent_boxes
    mov w4, w0
    add x0, sp, #160
    mov w9, #1280
    mov w10, #48
    umaddl x25, w9, w10, x0
    mov x0, x25
    add x1, sp, #64
    mov x2, sp
    add x3, sp, #160
    mov w5, w24
    bl _phys_step
    ldp x9, x10, [sp, #32]
    ldr x11, [sp, #48]
    ldp x12, x13, [x25]
    ldr x14, [x25, #16]
    cmp x9, x12
    ccmp x10, x13, #0, eq
    ccmp x11, x14, #0, eq
    cset w0, eq
    CHECK "collide and step", x22
    subs w22, w22, #1
    b.ne 2b
    ; a cow with a step of 1 walks up a whole block, an item with none stops at a slab
    bl Lreset
    FILL -3, 0, -3, 3, 0, 3, S_STONE
    SETB 1, 1, 0, S_STONE
    SPAWN cow, 0.4, 1, 0.5
    fmov s0, #1.0
    str s0, [x19, #E_STEP]
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_GROUND
    str w9, [x19, #EN_FLAGS]
    DBL d0, 0.5
    movi d1, #0
    stp d0, d1, [sp]
    str d1, [sp, #16]
    mov x0, x19
    mov x1, sp
    add x2, sp, #32
    CKCALL _ent_collide
    ldr d0, [sp, #32]
    EQD "a step of 1: x", d0, 0.5
    ldr d0, [sp, #40]
    EQD "a step of 1: y", d0, 1.0
    str wzr, [x19, #E_STEP]
    mov x0, x19
    mov x1, sp
    add x2, sp, #32
    bl _ent_collide
    ldr d0, [sp, #40]
    EQD "no step: y", d0, 0.0
    ; 1 - (0.4 + 0.9f/2): the wall stops the box
    ldr d0, [sp, #32]
    BOXOF x19
    fmov d1, #1.0
    fsub d1, d1, d3
    ldr d0, [sp, #32]
    fcmp d0, d1
    cset w0, eq
    CHECK "no step: x", x0
    LEAVE
Lfield: .byte 0, 0, 0, 0, 0, 0, 0, S_SLAB, S_SOUL, S_FENCE, S_STONE, S_HONEY, S_LADDER, S_SLAB
.p2align 2


; d value within 1e-12
.macro NEARD name, d, v
    fmov d30, \d
    DBL d31, \v
    fsub d30, d30, d31
    fabs d30, d30
    DBL d31, 1.0e-12
    fcmp d30, d31
    cset w0, mi
    fmov x9, \d
    CHECK "\name", x9
.endm
; f32 register against a float literal's bits
.macro EQS name, s, bits
    fmov w9, \s
    EQW "\name", w9, \bits
.endm
.macro NEARS name, s, v
    fcvt d30, \s
    DBL d31, \v
    fsub d30, d30, d31
    fabs d30, d30
    DBL d31, 2.0e-6
    fcmp d30, d31
    cset w0, mi
    fmov w9, \s
    CHECK "\name", x9
.endm
.macro FLAGW name, reg, mask, want
    MOV32 w10, \mask
    and w9, \reg, w10
    EQW "\name", w9, \want
.endm
; as after a tick on the ground: the flag and gravity's speed
.macro GROUND
    DBL d0, -0.0784000015258789
    str d0, [x19, #EN_VEL+8]
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_GROUND
    str w9, [x19, #EN_FLAGS]
.endm
; the living tick, with Linput as its AI, \n times
.macro TICKS n
    mov w0, #\n
    bl Lticks
.endm
Lticks:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x20, [sp, #16]
    mov w20, w0
1:  mov x0, x19
    ADR x1, Linput
    CKCALL _ent_living_tick
    subs w20, w20, #1
    b.ne 1b
    ldr x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; forward from Lfwd, speed from Lspeed, jumping from Ljumping
Linput:
    ADR x9, Lfwd
    ldp w10, w11, [x9]
    ldr w1, [x9, #8]
    str w10, [x0, #EN_MOVE+8]
    str w11, [x0, #EN_SPEED]
    b _ent_set_jumping
.macro INPUT fwd, speed, jump
    ADR x9, Lfwd
    MOV32 w10, \fwd
    MOV32 w11, \speed
    stp w10, w11, [x9]
    mov w10, #\jump
    str w10, [x9, #8]
.endm
.set ONE, 0x3f800000
.set F02, 0x3e4ccccd

; ---------------------------------------------------------------- the block below
Tsupport:
    ENTER 64
    bl Lreset
    FILL -3, 0, -3, 3, 0, 3, S_STONE
    SETB 0, 0, 0, S_ICE
    SETB 2, 0, 0, S_SOUL
    SETB 2, 0, 2, S_FENCE
    SETB -2, 0, -2, S_HONEY
    SPAWN zombie, 0.5, 1, 0.5
    INPUT 0, 0, 0
    TICKS 2                         ; the first one has no speed yet, so nothing stops it
    ldr w9, [x19, #EN_FLAGS]
    FLAGW "lands flat", w9, (EF2_GROUND | EF2_VCOLLIDE | EF2_HCOLLIDE), (EF2_GROUND | EF2_VCOLLIDE)
    mov x0, x19
    fmov s0, #0.5
    CKCALL _ent_friction
    EQS "ice", s0, 0x3f7ae148
    ; its centre over air, its box still on stone beside: that block counts
    SETB 0, 0, 0, S_AIR
    mov x0, x19
    DBL d0, 0.8
    DBL d1, 1.0
    DBL d2, 0.5
    bl _ent_set_pos
    GROUND
    TICKS 1
    mov x0, x19
    LITS s0, F_0_500001
    mov x1, sp
    CKCALL _ent_on_pos
    EQW "the supporting block", w0, S_STONE
    ldr w9, [sp]
    EQW "beside the centre", w9, 1
    ; soul sand: 0.4, honey: 0.4, stone: 1
    mov x0, x19
    CKCALL _ent_speed_factor
    EQS "stone", s0, ONE
    mov x0, x19
    DBL d0, 2.5
    DBL d1, 0.875
    DBL d2, 0.5
    bl _ent_set_pos
    TICKS 1
    mov x0, x19
    bl _ent_speed_factor
    EQS "soul sand", s0, 0x3ecccccd
    ldr d0, [x19, #EN_POS+8]
    EQD "stands in soul sand", d0, 0.875
    ; a fence: 1.5 high, and the block 0.2 below the feet is the fence itself
    mov x0, x19
    DBL d0, 2.5
    DBL d1, 1.5
    DBL d2, 2.5
    bl _ent_set_pos
    TICKS 1
    ldr d0, [x19, #EN_POS+8]
    EQD "stands on a fence", d0, 1.5
    mov x0, x19
    LITS s0, F_0_2
    mov x1, sp
    bl _ent_on_pos
    EQW "on a fence", w0, S_FENCE
    LEAVE

; ---------------------------------------------------------------- water and lava
Tfluid:
    ENTER 64
    bl Lreset
    FILL -5, 0, -5, 5, 0, 5, S_STONE
    SETB 0, 1, 0, S_WATER
    SETB 1, 1, 0, S_WATER1
    ADR x0, _stub_level
    mov w1, #0
    mov w2, #1
    mov w3, #0
    mov x4, sp
    CKCALL _ent_flow
    ldr d0, [sp]
    NEARD "flows to the lower one", d0, 1.0
    ldr d0, [sp, #16]
    EQD "and not sideways", d0, 0.0
    SPAWN cow, 0.5, 1, 0.5
    mov x0, x19
    CKCALL _ent_fluids
    ldr w9, [x19, #EN_FLAGS]
    FLAGW "in water", w9, (EF2_INWATER | EF2_INLAVA), EF2_INWATER
    ldr d0, [x19, #EN_VEL]
    NEARD "pushed by 0.014", d0, 0.014
    ldr d0, [x19, #E_WATERH]
    fcvt s0, d0
    NEARS "height 8/9", s0, 0.8888889
    ldr w9, [x19, #E_PF]
    FLAGW "eyes above", w9, PF_EYEW, 0
    ; a cow over both blocks still gets 0.014: the direction counts, not the sum
    str xzr, [x19, #EN_VEL]
    mov x0, x19
    DBL d0, 1.0
    DBL d1, 1.0
    DBL d2, 0.5
    bl _ent_set_pos
    mov x0, x19
    bl _ent_fluids
    ldr d0, [x19, #EN_VEL]
    NEARD "two blocks push as one", d0, 0.014
    ; deep still water: eyes under
    FILL -2, 1, -2, 2, 4, 2, S_WATER
    str xzr, [x19, #EN_VEL]
    mov x0, x19
    bl _ent_fluids
    ldr d0, [x19, #EN_VEL]
    EQD "still water", d0, 0.0
    ldr w9, [x19, #E_PF]
    FLAGW "eyes under", w9, PF_EYEW, PF_EYEW
    ; lava
    FILL -5, 1, -5, 5, 4, 5, S_LAVA
    mov x0, x19
    bl _ent_fluids
    ldr w9, [x19, #EN_FLAGS]
    FLAGW "in lava", w9, (EF2_INWATER | EF2_INLAVA), EF2_INLAVA
    LEAVE

; ---------------------------------------------------------------- travel
; Expected numbers: build/t_entity/expect.py's model of the formulas, with f32 where Rust has it.
Ttravel:
    ENTER 64
    INPUT 0, 0, 0
    bl Lreset
    SPAWN cow, 0.5, 40, 0.5
    TICKS 20
    ldr d0, [x19, #EN_POS+8]
    NEARD "fall: y after 20", d0, 26.748835837131125
    ldr d0, [x19, #EN_VEL+8]
    EQD "fall: speed after 20", d0, -1.302977000006099
    ldr d0, [x19, #EN_FALL]
    NEARD "fall: distance after 20", d0, 13.251164162868875
    ldr w9, [x19, #EN_AGE]
    EQW "age", w9, 20

    ; walking on stone and on ice
    bl Lreset
    FILL -3, 0, -3, 3, 0, 20, S_STONE
    SPAWN cow, 0.5, 1, 0.5
    GROUND
    INPUT ONE, F02, 0
    TICKS 1
    ldr d0, [x19, #EN_POS+16]
    EQD "stone: z after 1", d0, 0.7000000029802322
    TICKS 9
    ldr d0, [x19, #EN_POS+16]
    EQD "stone: z after 10", d0, 4.376735545869016
    ldr d0, [x19, #EN_VEL+16]
    EQD "stone: speed after 10", d0, 0.23996233783780677
    ldr d0, [x19, #EN_POS+8]
    EQD "stone: y", d0, 1.0
    ldr s0, [x19, #EN_LIMBSPD]
    fmov s1, #1.0
    fcmp s0, s1
    cset w0, le
    fmov s1, #0.75
    fcmp s0, s1
    csel w0, w0, wzr, gt
    CHECK "legs swing", x0
    bl Lreset
    FILL -3, 0, -3, 3, 0, 20, S_ICE
    SPAWN cow, 0.5, 1, 0.5
    GROUND
    TICKS 10
    ldr d0, [x19, #EN_POS+16]
    EQD "ice: z after 10", d0, 2.358178080532167
    ldr d0, [x19, #EN_VEL+16]
    EQD "ice: speed after 10", d0, 0.25793763872852565

    ; jump: 0.42 up, ten ticks until the next one
    bl Lreset
    FILL -3, 0, -3, 3, 0, 20, S_STONE
    SPAWN cow, 0.5, 1, 0.5
    GROUND
    INPUT 0, F02, 1
    TICKS 1
    ldr d0, [x19, #EN_POS+8]
    EQD "jump: y after 1", d0, 1.4199999868869781
    ldr w9, [x19, #E_JDELAY]
    EQW "jump: delay", w9, 10
    ldr w9, [x19, #EN_FLAGS]
    FLAGW "jump: in the air", w9, EF2_GROUND, 0
    TICKS 5
    ldr d0, [x19, #EN_POS+8]
    fmov d1, #2.0
    fcmp d0, d1
    cset w0, gt
    CHECK "jump: over a block", x0

    ; a wall: stops, collides
    bl Lreset
    FILL -3, 0, -3, 3, 0, 20, S_STONE
    FILL -3, 1, 2, 3, 3, 2, S_STONE
    SPAWN cow, 0.5, 1, 0.5
    GROUND
    INPUT ONE, F02, 0
    TICKS 10
    ldr w9, [x19, #EN_FLAGS]
    FLAGW "wall", w9, (EF2_HCOLLIDE | EF2_GROUND), (EF2_HCOLLIDE | EF2_GROUND)
    ldr d0, [x19, #EN_POS+16]
    NEARD "wall: z", d0, 1.550000011920929
    ; half a block is a step, on the way
    SETB 0, 1, 2, S_SLAB
    SETB 0, 2, 2, S_AIR
    SETB 0, 3, 2, S_AIR
    FILL -1, 1, 2, 1, 1, 2, S_SLAB
    FILL -1, 2, 2, 1, 3, 2, S_AIR
    TICKS 3
    ldr d0, [x19, #EN_POS+8]
    EQD "step: y", d0, 1.5

    ; a ladder: slides down at 0.15, climbs at 0.2 against the wall
    bl Lreset
    FILL -3, 1, 1, 3, 30, 1, S_STONE
    FILL 0, 1, 0, 0, 30, 0, S_LADDER
    SPAWN zombie, 0.5, 20, 0.3
    INPUT 0, F02, 0
    TICKS 10
    ldr d8, [x19, #EN_POS+8]
    TICKS 1
    ldr d0, [x19, #EN_POS+8]
    fsub d0, d0, d8
    NEARD "ladder: down", d0, -0.15000000596046448
    ldr d0, [x19, #EN_FALL]
    fmov d1, #0.5
    fcmp d0, d1
    cset w0, mi
    CHECK "ladder: no fall", x0
    INPUT ONE, F02, 0
    TICKS 10
    ldr d8, [x19, #EN_POS+8]
    TICKS 1
    ldr d0, [x19, #EN_POS+8]
    fsub d0, d0, d8
    NEARD "ladder: up", d0, 0.11760000228881837

    ; still water, eyes under: sinks by g/16 a tick, drag 0.8
    bl Lreset
    FILL -3, 0, -3, 3, 30, 3, S_WATER
    SPAWN cow, 0.5, 20, 0.5
    INPUT 0, F02, 0
    TICKS 1
    ldr d0, [x19, #EN_VEL+8]
    EQD "water: speed after 1", d0, -0.005
    TICKS 1
    ldr d0, [x19, #EN_VEL+8]
    NEARD "water: speed after 2", d0, -0.00900000005960465
    ldr d0, [x19, #EN_POS+8]
    NEARD "water: y after 2", d0, 19.995
    ldr w9, [x19, #EN_AIR]
    EQW "water: air", w9, 298
    INPUT 0, F02, 1                 ; swims up: +0.04 before the move
    TICKS 1
    ldr d0, [x19, #EN_POS+8]
    NEARD "water: up", d0, 20.02599999904632
    ; drowning
    INPUT 0, F02, 0
    mov w9, #-19
    str w9, [x19, #EN_AIR]
    TICKS 1
    ldr w9, [x19, #EN_AIR]
    EQW "drowning: air", w9, 0
    ldr s0, [x19, #EN_HEALTH]
    EQS "drowning: 2 damage", s0, 0x41000000

    ; lava: half the speed, a quarter of the gravity, 4 damage, 300 ticks of fire
    bl Lreset
    FILL -3, 0, -3, 3, 30, 3, S_LAVA
    SPAWN cow, 0.5, 20, 0.5
    TICKS 1
    ldr d0, [x19, #EN_VEL+8]
    EQD "lava: speed after 1", d0, -0.02
    ldr s0, [x19, #EN_HEALTH]
    EQS "lava: health", s0, 0x40c00000
    ldr w9, [x19, #EN_FIRE]
    EQW "lava: fire", w9, 300
    SPAWN blaze, 0.5, 20, 0.5
    TICKS 1
    ldr s0, [x19, #EN_HEALTH]
    ldr s1, [x19, #EN_MAXHP]
    fcmp s0, s1
    cset w0, eq
    CHECK "a blaze likes it", x0

    ; cobweb: a quarter of the way down is a twentieth
    bl Lreset
    SETB 0, 10, 0, S_COBWEB
    SPAWN cow, 0.5, 10.2, 0.5
    DBL d0, -0.4
    str d0, [x19, #EN_VEL+8]
    fmov d0, #5.0
    str d0, [x19, #EN_FALL]
    TICKS 1                         ; meets it
    ldr d0, [x19, #EN_FALL]
    EQD "cobweb: no fall", d0, 0.0
    ldr d8, [x19, #EN_POS+8]
    ldr d9, [x19, #EN_VEL+8]
    TICKS 1
    ldr d0, [x19, #EN_POS+8]
    fsub d0, d0, d8
    LITSD 1, F_0_05
    fmul d1, d1, d9
    fsub d0, d0, d1
    NEARD "cobweb: a twentieth", d0, 0.0
    ldr d0, [x19, #EN_VEL+8]
    NEARD "cobweb: speed gone", d0, -0.0784000015258789

    ; bubble column
    bl Lreset
    FILL 0, 0, 0, 0, 30, 0, S_BUBUP
    SPAWN zombie, 0.5, 10, 0.5
    TICKS 40
    ldr d0, [x19, #EN_POS+8]
    fmov d1, #20.0
    fcmp d0, d1
    cset w0, gt
    CHECK "bubbles lift", x0
    LEAVE

; ---------------------------------------------------------------- falls
Tfall:
    ENTER 64
    INPUT 0, 0, 0
    ; ten blocks onto stone, hay, slime
    adr x20, Lfalls
1:  bl Lreset
    ADR x9, Lfillargs
    MOV32 w10, -3
    stp w10, wzr, [x9]
    mov w11, #3
    stp w10, w11, [x9, #8]
    stp wzr, w11, [x9, #16]
    ldr w10, [x20]
    str w10, [x9, #24]
    bl Lfill
    SPAWN cow, 0.5, 11, 0.5
    mov w22, #60
2:  TICKS 1
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_VCOLLIDE
    b.ne 3f
    subs w22, w22, #1
    b.ne 2b
3:  ldr s0, [x19, #EN_HEALTH]
    ldr s1, [x20, #4]
    fcmp s0, s1
    cset w0, eq
    ldr w9, [x20]
    CHECK "ten blocks down", x9
    ldr d0, [x19, #EN_FALL]
    EQD "landed", d0, 0.0
    ldr d0, [x19, #EN_VEL+8]
    fcmp d0, #0.0
    cset w9, gt
    ldr w10, [x20, #8]
    cmp w9, w10
    cset w0, eq
    ldr w9, [x20]
    CHECK "bounce", x9
    add x20, x20, #12
    ldr w9, [x20]
    cbnz w9, 1b
    ; the same with a jump boost of 2: two blocks more are safe. Slow falling: none
    SPAWN cow, 0.5, 11, 0.5
    ADR x9, _ent_g
    ldr w1, [x9, #G_XJUMP]
    mov x0, x19
    mov w2, #1
    mov w3, #-1
    mov w4, #0
    CKCALL _ent_add_effect
    mov x0, x19
    fmov d0, #10.0
    fmov s1, #1.0
    ADR x9, _ent_g
    ldr w1, [x9, #G_DFALL]
    CKCALL _ent_fall_damage
    ldr s0, [x19, #EN_HEALTH]
    EQS "jump boost softens", s0, 0x40a00000
    LEAVE
.p2align 2
Lfalls: .long S_STONE, 0x40400000, 0        ; 10 - 7
    .long S_HAY, 0x41100000, 0              ; 10 - floor(7 * 0.2)
    .long S_HONEY, 0x41100000, 0
    .long S_SLIME, 0x41200000, 1
    .long 0

; ---------------------------------------------------------------- damage
.macro HURT type, amount, who
    ADR x9, _ent_g
    ldr w1, [x9, #\type]
    fmov s0, #\amount
    mov x2, \who
    mov x0, x19
    CKCALL _ent_hurt
.endm
Thurt:
    ENTER 64
    bl Lreset
    FILL -5, 0, -5, 5, 0, 5, S_STONE
    CSTR x0, "minecraft:zombie"
    bl _ent_find
    mov w20, w0
    mov x1, #0
    mov x2, #0
    ADR x3, Londeath
    CKCALL _ent_register
    ADR x9, _ent_g
    ADR x10, Lonhook
    str x10, [x9, #G_DEATHHOOK]
    ADR x9, Lcounts
    stp xzr, xzr, [x9]
    str xzr, [x9, #16]
    SPAWN zombie, 0.5, 1, 0.5
    GROUND
    ; armor 2 against 5: max(2 - 5/2, 0.4) / 25 off
    CSTR x0, "minecraft:mob_attack"
    bl Ldmg
    mov w21, w0
    mov x0, x19
    mov w1, w21
    fmov s0, #5.0
    mov x2, #0
    CKCALL _ent_hurt
    EQW "hurt", w0, 1
    ldr s0, [x19, #EN_HEALTH]
    NEARS "armor", s0, 15.08
    ldr w9, [x19, #EN_HURTTIME]
    EQW "hurt time", w9, 10
    ldr w9, [x19, #EN_INVUL]
    EQW "invulnerable time", w9, 20
    ; weaker in the cooldown: nothing. Stronger: the difference, 2 against armor 2: 1/25 off
    mov x0, x19
    mov w1, w21
    fmov s0, #3.0
    mov x2, #0
    bl _ent_hurt
    EQW "cooldown", w0, 0
    str xzr, [x19, #EN_VEL]
    mov x0, x19
    mov w1, w21
    fmov s0, #7.0
    mov x2, #0
    bl _ent_hurt
    ldr s0, [x19, #EN_HEALTH]
    NEARS "the difference", s0, 13.16
    ldr d0, [x19, #EN_VEL]
    EQD "no second push", d0, 0.0
    INPUT 0, 0, 0
    TICKS 10
    ldr w9, [x19, #EN_INVUL]
    EQW "cooldown runs", w9, 10
    ldr w9, [x19, #EN_HURTTIME]
    EQW "hurt time runs", w9, 0
    ; Resistance II: 0.6 of it; fall damage goes past armor
    ADR x9, _ent_g
    ldr w1, [x9, #G_XRESIST]
    mov x0, x19
    mov w2, #1
    mov w3, #100
    mov w4, #0
    bl _ent_add_effect
    fmov s0, #20.0
    str s0, [x19, #EN_HEALTH]
    HURT G_DFALL, 10.0, xzr
    ldr s0, [x19, #EN_HEALTH]
    NEARS "resistance", s0, 14.0
    ; absorption first
    TICKS 10
    fmov s0, #4.0
    str s0, [x19, #EN_ABSORB]
    HURT G_DFALL, 10.0, xzr
    ldr s0, [x19, #EN_HEALTH]
    NEARS "absorption", s0, 12.0
    ldr s0, [x19, #EN_ABSORB]
    NEARS "absorption used up", s0, 0.0
    ; an iron helmet: 2 more armor
    TICKS 10
    mov x0, x19
    ADR x9, _ent_g
    ldr w1, [x9, #G_XRESIST]
    CKCALL _ent_remove_effect
    EQW "effect gone", w0, 1
    mov w9, #5
    mov w10, #1
    str w9, [x19, #EN_EQUIP+5*SK_SIZE]
    str w10, [x19, #EN_EQUIP+5*SK_SIZE+SK_COUNT]
    mov x0, x19
    CKCALL _ent_armor
    EQS "worn armor counts", s0, 0x40800000
    str wzr, [x19, #EN_EQUIP+5*SK_SIZE+SK_COUNT]

    ; knockback from someone at +x: 0.4 away, up to 0.4 up
    SPAWN cow, 2.5, 1, 0.5
    mov x22, x19
    SPAWN zombie, 0.5, 1, 0.5
    mov x23, x19
    GROUND
    mov x0, x19
    mov w1, w21
    fmov s0, #1.0
    mov x2, x22
    bl _ent_hurt
    ldr d0, [x19, #EN_VEL]
    NEARD "knockback x", d0, -0.4000000059604645
    ldr d0, [x19, #EN_VEL+8]
    NEARD "knockback y", d0, 0.36080000519752506
    ldr d0, [x19, #EN_VEL+16]
    EQD "knockback z", d0, 0.0

    ; death: hooks once, then 20 ticks, then gone
    ADR x9, Lcounts
    stp xzr, xzr, [x9]
    HURT G_DVOID, 30.0, x22
    ldr w9, [x19, #EN_FLAGS]
    FLAGW "dead", w9, EF2_ALIVE, 0
    HURT G_DVOID, 30.0, x22
    EQW "a dead one is not hurt", w0, 0
    ADR x9, Lcounts
    ldr w9, [x9]
    EQW "type's death once", w9, 1
    ADR x9, Lcounts
    ldr w9, [x9, #4]
    EQW "death hook once", w9, 1
    ldr w24, [x19, #EN_ID]
    TICKS 19
    ldr w9, [x19, #EN_DEATHTIME]
    EQW "death time", w9, 19
    TICKS 1
    mov w0, w24
    bl _ent_by_id
    cmp x0, #0
    cset w0, eq
    CHECK "gone after 20", x24

    ; fire: 1 damage every 20 ticks, water puts it out
    SPAWN cow, 0.5, 1, 0.5
    mov w9, #45
    str w9, [x19, #EN_FIRE]
    TICKS 5
    ldr s0, [x19, #EN_HEALTH]
    EQS "fire: 40 left", s0, 0x41200000
    TICKS 1
    ldr s0, [x19, #EN_HEALTH]
    EQS "fire: burns", s0, 0x41100000
    ldr w9, [x19, #EN_FIRE]
    EQW "fire: runs", w9, 39
    SETB 0, 1, 0, S_WATER
    TICKS 1
    ldr w9, [x19, #EN_FIRE]
    EQW "fire: out in water", w9, 0
    ; standing in a fire block: 160 ticks, one damage
    SETB 0, 1, 0, S_FIRE
    str wzr, [x19, #EN_INVUL]
    TICKS 1
    ldr w9, [x19, #EN_FIRE]
    EQW "fire block", w9, 160
    ldr s0, [x19, #EN_HEALTH]
    EQS "fire block: damage", s0, 0x41000000
    ; poison I: every 25 ticks, never the last point
    SETB 0, 1, 0, S_AIR
    str wzr, [x19, #EN_FIRE]
    ADR x9, _ent_g
    ldr w1, [x9, #G_XPOISON]
    mov x0, x19
    mov w2, #0
    mov w3, #100
    mov w4, #0
    bl _ent_add_effect
    EQW "poisoned", w0, 1
    str wzr, [x19, #EN_INVUL]
    ldr s8, [x19, #EN_HEALTH]
    TICKS 100
    ldr s0, [x19, #EN_HEALTH]
    fsub s0, s8, s0
    EQS "poison: 4 in 100 ticks", s0, 0x40800000
    ldr w9, [x19, #E_NEFF]
    EQW "poison over", w9, 0

    ; the void: 64 below the world
    mov x0, x19
    fmov s0, #10.0
    str s0, [x19, #EN_HEALTH]
    DBL d0, 0.5
    DBL d1, -128.5
    DBL d2, 0.5
    bl _ent_set_pos
    TICKS 1
    ldr s0, [x19, #EN_HEALTH]
    EQS "void", s0, 0x40c00000

    ; buried: 1 damage
    SPAWN cow, 0.5, 1, 0.5
    FILL -2, 1, -2, 2, 3, 2, S_STONE
    TICKS 1
    ldr s0, [x19, #EN_HEALTH]
    EQS "suffocates", s0, 0x41100000
    LEAVE
; x0 name -> w0 damage type id
Ldmg:
    mov x1, x0
    CSTR x0, "minecraft:damage_type"
    b _reg_find
Londeath:
    ADR x9, Lcounts
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
Lonhook:
    ADR x9, Lcounts
    ldr w10, [x9, #4]
    add w10, w10, #1
    str w10, [x9, #4]
    ret

; ---------------------------------------------------------------- pushing, AI hooks
Tpush:
    ENTER 64
    INPUT 0, 0, 0
    bl Lreset
    SPAWN cow, 0.25, 1, 0.5
    mov x20, x19
    SPAWN cow, 0.75, 1, 0.5
    mov x0, x19
    CKCALL _ent_push
    ; 0.5 apart: 0.5 / sqrt 0.5 * 0.05
    ldr d0, [x19, #EN_VEL]
    NEARD "pushed apart", d0, 0.03535533958580446
    ldr d0, [x20, #EN_VEL]
    NEARD "and the other", d0, -0.03535533958580446
    ; the player, through PL_VEL
    str xzr, [x19, #EN_VEL]
    ADR x0, Lplayer
    ldr x9, [x19, #EN_POS]
    DBL d0, 1.25
    str d0, [x0, #PL_POS]
    fmov d0, #1.0
    str d0, [x0, #PL_POS+8]
    fmov d0, #0.5
    str d0, [x0, #PL_POS+16]
    MOV32 w9, 0x3fcf5c29
    str w9, [x0, #PL_EYE]
    mov x1, #0
    mov x2, #0
    ADR x3, _stub_level
    CKCALL _ent_set_player
    mov x0, x20
    bl _ent_remove
    mov x0, x19
    bl _ent_push
    ADR x9, Lplayer
    ldr d0, [x9, #PL_VEL]
    NEARD "the player is pushed", d0, 0.03535533958580446
    mov x0, #0
    mov x1, #0
    mov x2, #0
    mov x3, #0
    bl _ent_set_player
    ; more than 24 in one place: some are squeezed
    bl Lreset
    mov w22, #30
1:  SPAWN cow, 0.5, 1, 0.5
    subs w22, w22, #1
    b.ne 1b
    mov w22, #60
2:  mov x0, x19
    bl _ent_push
    subs w22, w22, #1
    b.ne 2b
    ldr s0, [x19, #EN_HEALTH]
    fmov s1, #10.0
    fcmp s0, s1
    cset w0, mi
    CHECK "cramming", x0
    ; a mob with EN_AI runs aicore.s, here the counters below
    bl Lreset
    FILL -5, 0, -5, 5, 0, 5, S_STONE
    SPAWN cow, 0.5, 1, 0.5
    ADR x9, Lfakeai
    str x9, [x19, #EN_AI]
    ADR x9, Laicalls
    stp xzr, xzr, [x9]
    str xzr, [x9, #16]
    ADR x0, _stub_level
    CKCALL _ent_tick_all
    HURT G_DFALL, 1.0, xzr
    ADR x9, Laicalls
    ldp w10, w11, [x9]
    ldp w12, w13, [x9, #8]
    add w10, w10, w11, lsl #4
    add w10, w10, w12, lsl #8
    add w10, w10, w13, lsl #12
    mov w9, w10
    EQW "begin, step, body, on_hurt", w9, 0x1111
    mov x0, x19
    bl _ent_remove
    ADR x9, Laicalls
    ldr w9, [x9, #16]
    EQW "free", w9, 1
    LEAVE

; these stand in for aicore.s and must win against the weak ones in entity.s
.macro AICOUNT name, n
FN \name
    ADR x9, Laicalls
    ldr w10, [x9, #4*\n]
    add w10, w10, #1
    str w10, [x9, #4*\n]
    ret
.endm
AICOUNT _ai_begin, 0
AICOUNT _ai_step, 1
AICOUNT _ai_body, 2
AICOUNT _ai_on_hurt, 3
AICOUNT _ai_free, 4

.zerofill __DATA,__bss,Lfwd,16,4
.zerofill __DATA,__bss,Lcounts,32,4
.zerofill __DATA,__bss,Laicalls,32,4
.zerofill __DATA,__bss,Lfakeai,4096,4
.zerofill __DATA,__bss,Lplayer,PL_SIZE,4
.zerofill __DATA,__bss,Lrng,32,4
.zerofill __DATA,__bss,Lfillargs,32,4

; ---------------------------------------------------------------- more, by hand
Tmore:
    ENTER 16
    bl Lreset                       ; a sprinting jump adds 0.2 ahead
    FILL -4, 0, -4, 4, 0, 4, S_STONE
    SPAWN cow, 0.5, 1.0, 0.5
    str wzr, [x19, #EN_YAW]
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_SPRINT
    str w9, [x19, #EN_FLAGS]
    mov x0, x19
    CKCALL _ent_jump
    ldr d0, [x19, #EN_VEL+16]
    NEARD "sprint jump south", d0, 0.2
    ldr d0, [x19, #EN_VEL+8]
    LITSD 1, 0x3ed70a3d             ; 0.42
    fcmp d0, d1
    cset w0, eq
    CHECK "sprint jump up", x0
    stp xzr, xzr, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+16]
    MOV32 w9, 0x42b40000            ; 90
    str w9, [x19, #EN_YAW]
    mov x0, x19
    CKCALL _ent_jump
    ldr d0, [x19, #EN_VEL]
    NEARD "sprint jump west", d0, -0.2

    ; a layer below 0.4 counts by its height. Amounts 2 north of 3, 3, 4, 2 in a row: the 3 flows
    ; (-1, -1) / sqrt 2 and counts a third, the 4 flows (1, 0) and counts whole
    bl Lreset
    FILL -4, 0, -4, 4, 0, 4, S_STONE
    SETB 0, 1, 0, (S_WATER1 + 4)
    SETB 1, 1, 0, (S_WATER1 + 3)
    SETB 0, 1, -1, (S_WATER1 + 5)
    SETB 2, 1, 0, (S_WATER1 + 5)
    SPAWN item, 1.0, 1.0, 0.5
    mov x0, x19
    CKCALL _ent_fluids
    ldr d0, [x19, #EN_VEL]
    DBL d1, 0.0133780
    fabd d0, d0, d1
    DBL d1, 0.000001
    fcmp d0, d1
    cset w0, mi
    CHECK "shallow current, x", x0
    ldr d0, [x19, #EN_VEL+16]
    DBL d1, -0.0041257
    fabd d0, d0, d1
    DBL d1, 0.000001
    fcmp d0, d1
    cset w0, mi
    CHECK "shallow current, z", x0

    ; a swing: 1 when it starts, six ticks without a spear (the weak _em_swing_ticks), then 0
    bl Lreset
    FILL -4, 0, -4, 4, 0, 4, S_STONE
    SPAWN cow, 0.5, 1.0, 0.5
    mov w9, #1
    str w9, [x19, #EN_SWING]
    TICKS 5
    ldr w9, [x19, #EN_SWING]
    cmp w9, #6
    cset w0, eq
    CHECK "swings still", x9
    TICKS 1
    ldr w9, [x19, #EN_SWING]
    cmp w9, #0
    cset w0, eq
    CHECK "swung", x9
    LEAVE

; ---------------------------------------------------------------- Horizon's living runs
; build/fixtures2/ent_living.bin (docs/oracle/entity.md): a cow with fixed inputs, 6 x 200 ticks.
.section __TEXT,__const
.p2align 3
Llivestart:                         ; x, y, z; then f32 yaw, xxa, zza, speed
    .double 0.5, 1.0, 0.5
    .float 0.0, 0.0, 0.2, 0.2
    .double 0.5, 6.0, 0.5
    .float -90.0, 0.0, 0.2, 0.2
    .double -2.5, 1.0, 2.5
    .float 90.0, 0.0, 0.2, 0.2
    .double 9.5, 1.0, -6.5
    .float -75.0, 0.1, 0.25, 0.25
    .double -10.5, 0.2, -0.5
    .float 30.0, 0.0, 0.2, 0.2
    .double 0.5, 1.0, -9.5
    .float 200.0, 0.15, 0.15, 0.3
.text
.zerofill __DATA,__bss,Llivenow,16,3     ; the scenario's record, u32 scenario, u32 tick
; _ent_living_tick's input function
Lliveinput:
    ADR x9, Llivenow
    ldr x10, [x9]
    ldp w11, w12, [x9, #8]
    ldp s0, s1, [x10, #24]
    ldp s2, s3, [x10, #32]
    str s0, [x0, #EN_YAW]
    str s1, [x0, #EN_MOVE]
    str wzr, [x0, #EN_MOVE+4]
    str s2, [x0, #EN_MOVE+8]
    str s3, [x0, #EN_SPEED]
    mov w1, #0
    cmp w11, #3
    b.lo 1f
    mov w1, #1
    cmp w11, #5
    b.lo 1f
    mov w13, #40
    udiv w14, w12, w13
    msub w14, w14, w13, w12
    sub w14, w14, #20
    cmp w14, #10
    cset w1, lo
1:  b _ent_set_jumping

; compares \n words of the record with the entity
.macro SAMEW name, rec, off, n
    mov w9, #1
    .set Lk, 0
    .rept \n
    ldr w10, [x20, #\rec+Lk]
    ldr w11, [x19, #\off+Lk]
    cmp w10, w11
    csel w9, w9, wzr, eq
    .set Lk, Lk+4
    .endr
    mov w0, w9
    and w27, w27, w9
    CHECK "\name (scenario*1000+tick)", x26
.endm
Tfixliving:
    ENTER 32
    CSTR x0, "build/fixtures2/ent_living.bin"
    mov x1, sp
    bl _rt_read_file
    cbnz x0, 1f
    CSTR x0, "SKIP entity: build/fixtures2/ent_living.bin is missing"
    bl _rt_log
    LEAVE
1:  mov x20, x0
    ldr x9, [sp]
    add x21, x20, x9
2:  cmp x20, x21
    b.hs 9f
    ldp w22, w23, [x20]
    cmp w23, #1
    b.ne 3f
    bl Lreset
    FILL -24, 0, -24, 24, 0, 24, S_STONE
    FILL 4, 0, -24, 8, 0, 24, S_ICE
    FILL -6, 1, -24, -5, 1, 24, S_SLAB
    FILL 12, 1, -24, 12, 3, 24, S_STONE
    FILL -13, -2, -5, -8, -1, 4, S_STONE
    FILL -12, -1, -4, -9, 0, 3, S_WATER
    SPAWN cow, 0.5, 1.0, 0.5
    ADR x9, Llivestart
    mov w10, #40
    umaddl x24, w22, w10, x9
    ADR x9, Llivenow
    str x24, [x9]
    ldp d0, d1, [x24]
    ldr d2, [x24, #16]
    mov x0, x19
    bl _ent_set_pos
    ldp s0, s1, [x20, #112]
    ldr s2, [x20, #124]
    mov x0, x19
    bl _ent_set_size
    ldr w9, [x20, #120]
    str w9, [x19, #E_STEP]
    ldr x9, [x20, #128]
    str x9, [x19, #E_GRAV]
    ldr w9, [x24, #24]
    str w9, [x19, #EN_YAW]
    ldr w9, [x19, #E_PF]
    orr w9, w9, #PF_INVULN
    str w9, [x19, #E_PF]
    mov w25, #0
3:  mov w9, #1000
    madd w26, w22, w9, w23
    cbnz w25, 8f
    ADR x9, Llivenow
    stp w22, w23, [x9, #8]
    mov x0, x19
    ADR x1, Lliveinput
    CKCALL _ent_living_tick
    mov w27, #1
    SAMEW "living position", 8, EN_POS, 6
    SAMEW "living motion", 32, EN_VEL, 6
    SAMEW "living fall distance", 56, EN_FALL, 2
    SAMEW "living water height", 64, E_WATERH, 2
    SAMEW "living lava height", 72, E_LAVAH, 2
    SAMEW "living limbs", 80, EN_LIMB, 3
    SAMEW "living jump delay", 92, E_JDELAY, 1
    ldr w9, [x20, #108]
    ldr w10, [x19, #EN_FLAGS]
    ubfx w11, w10, #1, #5           ; GROUND HCOLLIDE VCOLLIDE INWATER INLAVA
    ldr w12, [x19, #E_PF]
    ubfx w12, w12, #1, #1           ; PF_SUP
    orr w11, w11, w12, lsl #5
    cmp w9, w11
    cset w0, eq
    and w27, w27, w0
    CHECK "living flags (scenario*1000+tick)", x26
    ldr w9, [x20, #108]
    tbz w9, #5, 4f
    SAMEW "living supporting block", 96, E_SUP, 3
4:  cbnz w27, 8f
    mov w25, #1
8:  add x20, x20, #136
    b 2b
9:  LEAVE
