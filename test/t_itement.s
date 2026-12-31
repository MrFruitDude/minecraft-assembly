;   tools/t.sh itement entity ../test/stub_piston player blocks jmath rng nbt ../test/stub_level ../test/stub_world ../test/stub_pack \
;     ../test/stub_inv
; Item entities, experience orbs and falling blocks on the flat stub level.
; The 200-tick runs compare against Horizon's own functions (build/fixtures2/ent_items.bin and
; ent_orbs.bin, docs/oracle/entity.md), bit for bit. The other expected values are Horizon's rules or
; the values in its unit tests.
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.include "test.inc"
DCONSTS

; stub_pack.s states
.set S_STONE, 1
.set S_SLAB, 2
.set S_WATER, 3
.set S_ICE, 4
.set S_LAVA, 13
.set S_COBWEB, 14
.set S_SLIME, 15
.set S_SAND, 22
.set S_FIRE, 24
.set S_ANVIL, 27
.set S_CHIPPED, 28
.set S_DAMAGED, 29
.set S_POWDERC, 32
.set S_CONCRETE, 33
.set S_GRAVEL, 34
; itement.s's fields
.set IE_LIFE, EN_DATA0
.set IE_BITS, EN_DATA0+4
.set IE_TARGET, EN_EXTRA+16
.set OE_VALUE, EN_DATA0
.set OE_COUNT, EN_DATA0+4
.set OE_LIFE, EN_DATA0+8
.set FE_STATE, EN_DATA0
.set FE_BITS, EN_DATA0+4

.zerofill __DATA,__bss,Lfillargs,32,3
.zerofill __DATA,__bss,Lplayer,PL_SIZE,4
.zerofill __DATA,__bss,Lvit,VT_SIZE,4
.zerofill __DATA,__bss,Linv,64,4
.zerofill __DATA,__bss,Lstack,SK_SIZE,4
.zerofill __DATA,__bss,Lacc,64,4

.macro SETB x, y, z, s
    ADR x0, _stub_level
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    mov w4, #\s
    mov w5, #0
    bl _lvl_set
.endm
.macro GETB x, y, z
    ADR x0, _stub_level
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    bl _lvl_get
.endm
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
.macro EQD name, d, v
    fmov x9, \d
    DBL d31, \v
    fmov x10, d31
    cmp x9, x10
    cset w0, eq
    CHECK "\name", x9
.endm
.macro EQX name, d, bits
    fmov x9, \d
    MOV64 x10, \bits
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
; x19 = _ent_drop of \n of item \item, lying still
.macro DROP item, n, x, y, z
    ADR x1, Lstack
    mov w9, #\item
    mov w10, #\n
    stp w9, w10, [x1]
    ADR x0, _stub_level
    DBL d0, \x
    DBL d1, \y
    DBL d2, \z
    CKCALL _ent_drop
    mov x19, x0
    stp xzr, xzr, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+16]
.endm
.macro ORB value, x, y, z
    ADR x0, _stub_level
    mov w1, #\value
    DBL d0, \x
    DBL d1, \y
    DBL d2, \z
    CKCALL _xp_one
    mov x19, x0
    stp xzr, xzr, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+16]
.endm
; x19 = a falling block at the cell, s0 = \per
.macro FALL x, y, z, state, per=-1.0
    ADR x0, _stub_level
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    mov w4, #\state
    fmov s0, #\per
    CKCALL _fall_spawn
    mov x19, x0
.endm
.macro TICKS n
    mov w28, #\n
9900:
    ADR x0, _stub_level
    CKCALL _ent_tick_all
    subs w28, w28, #1
    b.ne 9900b
.endm
.macro PICKUPS
    ADR x0, _stub_level
    CKCALL _itement_pickups
.endm

FN _main
    ENTER 64
    bl _jm_init
    ADR x9, _ent_g
    mov x10, #7
    str x10, [x9, #G_SEED]
    bl _stub_reset
    CKCALL _itement_init
    CHECK "init", x0
    bl Tfixitems
    bl Tfixorbs
    bl Tdrop
    bl Tmerge
    bl Tlife
    bl Thazard
    bl Twater
    bl Tpickup
    bl Ttake
    bl Torb
    bl Tfalling
    bl Tanvil
    bl Tconcrete
    bl Tmany
    CSTR x0, "itement"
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

; no entities, no player, all air
Lreset:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, _stub_level
    CKCALL _ent_clear
    bl _stub_reset
    ADR x9, _ent_g
    stp xzr, xzr, [x9, #G_PLAYER]
    stp xzr, xzr, [x9, #G_INV]
    str wzr, [x9, #G_PFLAGS]
    str wzr, [x9, #G_LUTRULE]
    ADR x9, _ie_nodrops
    str wzr, [x9]
    ADR x9, _stub_inv_calls
    str xzr, [x9]
    ADR x9, _stub_vit
    stp xzr, xzr, [x9]
    ldp x29, x30, [sp], #16
    ret
; and a stone floor whose top is y = 1
Lfloor:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lreset
    FILL -24, 0, -24, 24, 0, 24, S_STONE
    ldp x29, x30, [sp], #16
    ret
; the terrain of docs/oracle/entity.md
Lterrain:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lfloor
    FILL 4, 0, -24, 8, 0, 24, S_ICE
    FILL -6, 1, -24, -5, 1, 24, S_SLAB
    FILL 12, 1, -24, 12, 3, 24, S_STONE
    FILL -13, -2, -5, -8, -1, 4, S_STONE
    FILL -12, -1, -4, -9, 0, 3, S_WATER
    ldp x29, x30, [sp], #16
    ret
; the player at d0-d2 with eyes s3 above, alive
Lputplayer:
    ADR x9, Lplayer
    stp d0, d1, [x9, #PL_POS]
    str d2, [x9, #PL_POS+16]
    str s3, [x9, #PL_EYE]
    ADR x10, Lvit
    fmov s4, #20.0
    str s4, [x10, #VT_HEALTH]
    ADR x11, _ent_g
    ADR x12, Linv
    ADR x13, _stub_level
    stp x9, x10, [x11, #G_PLAYER]
    stp x12, x13, [x11, #G_INV]
    ret

; Lsame(x0 record field, x1 EN* field, w2 doubles) -> w0 1 when bit-equal
Lsame:
    mov w9, #1
1:  ldr x10, [x0], #8
    ldr x11, [x1], #8
    cmp x10, x11
    csel w9, w9, wzr, eq
    subs w2, w2, #1
    b.ne 1b
    mov w0, w9
    ret

; ---------------------------------------------------------------- Horizon's runs
Tfixitems:
    ENTER 32
    CSTR x0, "build/fixtures2/ent_items.bin"
    mov x1, sp
    bl _rt_read_file
    cbnz x0, 1f
    CSTR x0, "SKIP itement: build/fixtures2/ent_items.bin is missing"
    bl _rt_log
    LEAVE
1:  mov x20, x0
    ldr x9, [sp]
    add x21, x20, x9
2:  cmp x20, x21
    b.hs 9f
    ldr w22, [x20]
    ldr w23, [x20, #4]
    cmp w23, #1
    b.ne 3f
    bl Lterrain
    DROP 1, 1, 0.5, 5.0, 0.5
    mov x0, x19
    mov w1, #1
    bl _ent_set_id
    ADR x9, Litemstart
    mov w10, #48
    umaddl x24, w22, w10, x9
    ldp d0, d1, [x24]
    ldr d2, [x24, #16]
    mov x0, x19
    bl _ent_set_pos
    ldp x9, x10, [x24, #24]
    ldr x11, [x24, #40]
    stp x9, x10, [x19, #EN_VEL]
    str x11, [x19, #EN_VEL+16]
    add x0, x19, #EN_RNG
    mov x1, #7
    bl _lr_seed
    mov w25, #0                     ; gone, or already wrong
3:  mov w9, #1000
    madd w26, w22, w9, w23
    cbnz w25, 8f
    mov x0, x19
    CKCALL _ent_tick
    ldr w9, [x20, #68]
    tst w9, #8
    b.eq 4f
    mov w25, #1                     ; the last tick of its life
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    cset w0, ne
    CHECK "item gone with Horizon's", x26
    b 8f
4:  add x0, x20, #8
    add x1, x19, #EN_POS
    mov w2, #3
    bl Lsame
    mov w27, w0
    CHECK "item position (scenario*1000+tick)", x26
    add x0, x20, #32
    add x1, x19, #EN_VEL
    mov w2, #3
    bl Lsame
    and w27, w27, w0
    CHECK "item motion (scenario*1000+tick)", x26
    add x0, x20, #56
    add x1, x19, #EN_FALL
    mov w2, #1
    bl Lsame
    and w27, w27, w0
    CHECK "item fall distance (scenario*1000+tick)", x26
    ldr w9, [x20, #64]
    ldr w10, [x19, #IE_LIFE]
    cmp w9, w10
    cset w0, eq
    and w27, w27, w0
    CHECK "item age (scenario*1000+tick)", x26
    ldr w9, [x20, #68]
    ldr w10, [x19, #EN_FLAGS]
    ubfx w11, w10, #1, #1           ; EF2_GROUND
    ubfx w12, w10, #4, #1           ; EF2_INWATER
    orr w11, w11, w12, lsl #1
    and w9, w9, #3
    cmp w9, w11
    cset w0, eq
    and w27, w27, w0
    CHECK "item ground and water (scenario*1000+tick)", x26
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    cset w0, eq
    and w27, w27, w0
    CHECK "item still there", x26
    cbnz w27, 8f
    mov w25, #1
8:  add x20, x20, #72
    b 2b
9:  LEAVE

Tfixorbs:
    ENTER 32
    CSTR x0, "build/fixtures2/ent_orbs.bin"
    mov x1, sp
    bl _rt_read_file
    cbnz x0, 1f
    CSTR x0, "SKIP itement: build/fixtures2/ent_orbs.bin is missing"
    bl _rt_log
    LEAVE
1:  mov x20, x0
    ldr x9, [sp]
    add x21, x20, x9
2:  cmp x20, x21
    b.hs 9f
    ldr w22, [x20]
    ldr w23, [x20, #4]
    cmp w23, #1
    b.ne 3f
    bl Lterrain
    ORB 7, 0.5, 4.0, 0.5
    mov x0, x19
    mov w1, #1
    bl _ent_set_id
    ADR x9, Lorbstart
    mov w10, #48
    umaddl x24, w22, w10, x9
    ldp d0, d1, [x24]
    ldr d2, [x24, #16]
    mov x0, x19
    bl _ent_set_pos
    ldp x9, x10, [x24, #24]
    ldr x11, [x24, #40]
    stp x9, x10, [x19, #EN_VEL]
    str x11, [x19, #EN_VEL+16]
    add x0, x19, #EN_RNG
    mov x1, #7
    bl _lr_seed
    cmp w22, #2
    b.ne 25f
    DBL d0, 6.5                     ; 1.3 + half of 1.0 is the 1.8 that Horizon was given
    DBL d1, 1.3
    DBL d2, 7.5
    fmov s3, #1.0
    bl Lputplayer
25: mov w25, #0
3:  mov w9, #1000
    madd w26, w22, w9, w23
    cbnz w25, 8f
    mov x0, x19
    CKCALL _ent_tick
    add x0, x20, #8
    add x1, x19, #EN_POS
    mov w2, #3
    bl Lsame
    mov w27, w0
    CHECK "orb position (scenario*1000+tick)", x26
    add x0, x20, #32
    add x1, x19, #EN_VEL
    mov w2, #3
    bl Lsame
    and w27, w27, w0
    CHECK "orb motion (scenario*1000+tick)", x26
    ldp w9, w12, [x20, #56]
    ldr w10, [x19, #OE_LIFE]
    ldr w11, [x19, #EN_FLAGS]
    ubfx w11, w11, #1, #1
    cmp w9, w10
    ccmp w11, w12, #0, eq
    cset w0, eq
    and w27, w27, w0
    CHECK "orb age and ground (scenario*1000+tick)", x26
    cbnz w27, 8f
    mov w25, #1
8:  add x20, x20, #72
    b 2b
9:  LEAVE

.section __TEXT,__const
.p2align 3
Litemstart:
    .double 0.5, 5.0, 0.5, 0.1, 0.2, 0.05
    .double 2.3, 1.5, -3.7, 0.35, 0.1, 0.0
    .double -3.5, 2.5, 6.5, -0.2, 0.0, 0.03
    .double -10.4, 3.0, -0.6, 0.02, 0.0, 0.05
    .double 10.7, 2.2, 1.5, 0.4, 0.3, 0.1
    .double 23.6, 1.6, 0.5, 0.3, 0.1, 0.0
Lorbstart:
    .double 0.5, 4.0, 0.5, 0.1, 0.2, -0.05
    .double -10.5, 2.0, -0.5, 0.0, 0.0, 0.0
    .double 1.5, 1.0, 5.5, 0.0, 0.0, 0.0
.text

; ---------------------------------------------------------------- dropping and throwing
Tdrop:
    ENTER 64
    bl Lreset
    ADR x1, Lstack                  ; nothing comes of nothing
    str xzr, [x1]
    ADR x0, _stub_level
    movi d0, #0
    movi d1, #0
    movi d2, #0
    CKCALL _ent_drop
    cmp x0, #0
    cset w0, eq
    CHECK "an empty stack drops nothing", x0
    ; the stack is copied and its components kept
    ADR x20, Lacc
    str xzr, [x20]
    str xzr, [x20, #8]
    ADR x1, Lstack
    mov w9, #1
    mov w10, #5
    stp w9, w10, [x1]
    str x20, [x1, #SK_COMP]
    ADR x0, _stub_level
    DBL d0, 0.5
    DBL d1, 3.0
    DBL d2, 0.5
    CKCALL _ent_drop
    mov x19, x0
    ADR x1, Lstack
    str xzr, [x1, #SK_COMP]
    ldr w9, [x20, #CM_REFS]
    EQW "components retained", w9, 1
    ldr w9, [x19, #EN_STACK+SK_COUNT]
    EQW "drop count", w9, 5
    ldr w9, [x19, #EN_PICKUP]
    EQW "drop delay", w9, 10
    ldr d0, [x19, #EN_VEL+8]
    EQD "drop vy", d0, 0.2
    mov w21, #0                     ; 200 drops: x and z within 0.1, not all the same way
    movi d8, #0
1:  DROP 1, 1, 0.5, 3.0, 0.5
    ADR x0, _stub_level             ; again, for its motion
    ADR x1, Lstack
    DBL d0, 0.5
    DBL d1, 3.0
    DBL d2, 0.5
    CKCALL _ent_drop
    ldr d0, [x0, #EN_VEL]
    ldr d1, [x0, #EN_VEL+16]
    fmaxnm d8, d8, d0
    fabs d0, d0
    fabs d1, d1
    fmaxnm d0, d0, d1
    LITD d2, Lp1
    fcmp d0, d2
    cset w0, ls
    CHECK "drop spread", x21
    add w21, w21, #1
    cmp w21, #200
    b.lo 1b
    LITD d2, Lp08
    fcmp d8, d2
    cset w0, gt
    CHECK "drop spread is used", x21

    ; thrown by the player straight ahead: yaw 0, pitch 0
    DBL d0, 0.5
    DBL d1, 1.0
    DBL d2, 0.5
    LITS s3, 0x3fcf5c29             ; 1.62
    bl Lputplayer
    ADR x9, Lplayer
    str xzr, [x9, #PL_YAW]
    ADR x0, _stub_level
    ADR x1, Lstack
    ADR x2, Lplayer
    mov w3, #0
    CKCALL _item_throw
    mov x19, x0
    ldr w9, [x19, #EN_PICKUP]
    EQW "throw delay", w9, 40
    ldr d0, [x19, #EN_POS+8]
    LITSD 1, 0x3fcf5c29
    fmov d2, #1.0
    fadd d1, d2, d1
    LITSD 2, F_0_3
    fsub d1, d1, d2
    fcmp d0, d1
    cset w0, eq
    CHECK "throw height", x0
    ldr d0, [x19, #EN_VEL+16]       ; 0.3 ahead, at most 0.02 beside
    LITD d1, Lp3
    fabd d0, d0, d1
    LITD d2, Lp02
    fcmp d0, d2
    cset w0, ls
    CHECK "throw ahead", x0
    ldr d0, [x19, #EN_VEL]
    fabs d0, d0
    fcmp d0, d2
    cset w0, ls
    CHECK "throw beside", x0
    ADR x0, _stub_level
    ADR x1, Lstack
    ADR x2, Lplayer
    mov w3, #1
    CKCALL _item_throw
    ldr d0, [x0, #EN_VEL+8]
    EQX "death throw vy", d0, 0x3fc99999a0000000

    ; popped off a block, and off its east side
    mov w21, #0
2:  ADR x0, _stub_level
    mov w1, #3
    mov w2, #4
    mov w3, #5
    mov w4, #1
    mov w5, #2
    mov w6, #-1
    CKCALL _item_pop
    ldp d0, d1, [x0, #EN_POS]
    DBL d2, 3.5
    fabd d0, d0, d2
    DBL d2, 4.375
    fabd d1, d1, d2
    fmaxnm d0, d0, d1
    fmov d2, #0.25
    fcmp d0, d2
    cset w0, ls
    CHECK "pop place", x21
    ADR x0, _stub_level
    mov w1, #3
    mov w2, #4
    mov w3, #5
    mov w4, #1
    mov w5, #2
    mov w6, #5
    CKCALL _item_pop
    mov x19, x0
    ldr d0, [x19, #EN_POS]
    EQD "pop east x", d0, 4.125
    ldr d0, [x19, #EN_VEL]
    EQD "pop east vx", d0, 0.1
    ldr d0, [x19, #EN_VEL+8]
    fcmp d0, #0.0
    cset w9, ge
    LITD d1, Lp1
    fcmp d0, d1
    cset w0, ls
    and w0, w0, w9
    CHECK "pop east vy", x21
    ADR x0, _stub_level
    mov w1, #3
    mov w2, #4
    mov w3, #5
    mov w4, #1
    mov w5, #2
    mov w6, #0
    CKCALL _item_pop
    mov x19, x0
    ldr d0, [x19, #EN_POS+8]
    EQD "pop down y", d0, 3.75
    ldr d0, [x19, #EN_VEL+8]
    EQD "pop down vy", d0, 0.0
    add w21, w21, #1
    cmp w21, #50
    b.lo 2b
    ADR x9, _ent_g
    mov w10, #1
    str w10, [x9, #G_LUTRULE]
    ADR x0, _stub_level
    mov w1, #3
    mov w2, #4
    mov w3, #5
    mov w4, #1
    mov w5, #2
    mov w6, #-1
    CKCALL _item_pop
    cmp x0, #0
    cset w0, eq
    CHECK "no pop with drops off", x0
    ADR x9, _ent_g                  ; that was block_drops; entity_drops has no say in it
    str wzr, [x9, #G_LUTRULE]
    ADR x9, _ie_nodrops
    mov w10, #1
    str w10, [x9]
    ADR x0, _stub_level
    mov w1, #3
    mov w2, #4
    mov w3, #5
    mov w4, #1
    mov w5, #2
    mov w6, #-1
    CKCALL _item_pop
    ADR x9, _ie_nodrops
    str wzr, [x9]
    cmp x0, #0
    cset w0, ne
    CHECK "pops with entity drops off", x0
    LEAVE

; ---------------------------------------------------------------- merging
Tmerge:
    ENTER
    bl Lfloor
    DROP 1, 10, 0.5, 1.0, 0.5
    mov x20, x19
    DROP 1, 20, 1.0, 1.0, 0.5       ; 0.5 away: in reach
    mov x21, x19
    DROP 1, 7, 2.5, 1.0, 0.5        ; 1.5 from the second: out of reach
    mov x22, x19
    DROP 2, 7, 0.5, 1.0, 0.9        ; sand
    mov x23, x19
    mov w9, #25
    str w9, [x20, #EN_PICKUP]
    TICKS 41
    ldr w9, [x20, #EN_FLAGS]
    ubfx w9, w9, #15, #1
    EQW "the smaller stack is gone", w9, 1
    ldr w9, [x21, #EN_STACK+SK_COUNT]
    EQW "merged count", w9, 30
    ldr w9, [x22, #EN_STACK+SK_COUNT]
    EQW "out of reach", w9, 7
    ldr w9, [x23, #EN_STACK+SK_COUNT]
    EQW "another item", w9, 7

    bl Lfloor                       ; not past a full stack, and only for the same player
    DROP 1, 40, 0.5, 1.0, 0.5
    mov x20, x19
    DROP 1, 30, 0.7, 1.0, 0.5
    mov x21, x19
    DROP 1, 2, 5.5, 1.0, 0.5
    mov x22, x19
    DROP 1, 3, 5.7, 1.0, 0.5
    mov x23, x19
    mov w9, #2
    str w9, [x23, #IE_BITS]
    DROP 1, 2, 9.5, 1.0, 0.5
    mov x24, x19
    mov w9, #32767
    str w9, [x24, #EN_PICKUP]
    DROP 1, 3, 9.7, 1.0, 0.5
    mov x25, x19
    TICKS 81
    ldr w9, [x20, #EN_STACK+SK_COUNT]
    EQW "no merge past 64", w9, 40
    ldr w9, [x22, #EN_STACK+SK_COUNT]
    EQW "no merge with another's", w9, 2
    ldr w9, [x24, #EN_STACK+SK_COUNT]
    EQW "no merge when never taken", w9, 2
    ldr w9, [x25, #EN_STACK+SK_COUNT]
    EQW "no merge into never taken", w9, 3
    LEAVE

; ---------------------------------------------------------------- 6000 ticks, the void
Tlife:
    ENTER
    bl Lfloor
    DROP 1, 1, 0.5, 1.0, 0.5
    mov x20, x19
    DROP 1, 1, 8.5, 1.0, 0.5
    mov w9, #-32768
    str w9, [x19, #IE_LIFE]
    mov w28, #5999
1:  mov x0, x20
    bl _ent_tick
    mov x0, x19
    bl _ent_tick
    subs w28, w28, #1
    b.ne 1b
    ldr w9, [x20, #EN_FLAGS]
    ubfx w9, w9, #15, #1
    EQW "there after 5999 ticks", w9, 0
    ldr w9, [x20, #IE_LIFE]
    EQW "age 5999", w9, 5999
    mov x0, x20
    bl _ent_tick
    ldr w9, [x20, #EN_FLAGS]
    ubfx w9, w9, #15, #1
    EQW "gone after 6000 ticks", w9, 1
    mov x0, x19
    bl _ent_tick
    ldr w9, [x19, #IE_LIFE]
    EQW "an unlimited one does not age", w9, -32768

    ; item_fall.rs: five ticks of a throw at y 300
    bl Lreset
    DROP 1, 1, 0.5, 300.0, 0.5
    LITD d0, Lp2
    str d0, [x19, #EN_VEL+8]
    TICKS 5
    ldr d0, [x19, #EN_FALL]
    EQD "fall after 5 ticks", d0, 0.00768476736732282
    LEAVE

; ---------------------------------------------------------------- lava, fire, damage
Thazard:
    ENTER
    bl Lfloor
    SETB 3, 1, 3, S_LAVA
    DROP 1, 1, 3.5, 1.2, 3.5
    mov x20, x19
    DROP 4, 1, 3.5, 1.2, 3.5        ; netherite floats and stays
    mov x21, x19
    TICKS 1
    ldr s0, [x20, #EN_HEALTH]
    fcvtzs w9, s0
    EQW "lava takes 4", w9, 1
    ldr w9, [x20, #EN_FIRE]
    EQW "lava burns for 300", w9, 300
    TICKS 1
    ldr w9, [x20, #EN_FLAGS]
    ubfx w9, w9, #15, #1
    EQW "lava destroys", w9, 1
    TICKS 60
    ldr w9, [x21, #EN_FLAGS]
    ubfx w9, w9, #15, #1
    EQW "netherite stays", w9, 0
    ldr w9, [x21, #EN_FIRE]
    EQW "netherite does not burn", w9, 0

    bl Lfloor
    SETB 3, 1, 3, S_FIRE
    DROP 1, 1, 3.5, 1.0, 3.5
    TICKS 1
    ldr s0, [x19, #EN_HEALTH]
    fcvtzs w9, s0
    EQW "fire takes 1", w9, 4
    ldr w9, [x19, #EN_FIRE]
    EQW "fire burns for 160", w9, 160
    TICKS 4
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #15, #1
    EQW "fire destroys", w9, 1

    bl Lfloor                       ; _ent_hurt reaches it: an explosion's blow
    DROP 1, 1, 3.5, 1.0, 3.5
    ADR x9, _ent_g
    ldr w1, [x9, #G_DGENERIC]
    fmov s0, #1.5
    mov x0, x19
    mov x2, #0
    CKCALL _ent_hurt
    ldr s0, [x19, #EN_HEALTH]       ; (int) (5 - 1.5)
    fcvtzs w9, s0
    EQW "hurt cuts to an int", w9, 3
    ADR x9, _ent_g
    ldr w1, [x9, #G_DGENERIC]
    fmov s0, #3.0
    mov x0, x19
    mov x2, #0
    CKCALL _ent_hurt
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #15, #1
    EQW "hurt destroys", w9, 1
    DROP 4, 1, 3.5, 1.0, 3.5
    ADR x9, _ent_g
    ldr w1, [x9, #G_DINFIRE]
    fmov s0, #9.0
    mov x0, x19
    mov x2, #0
    CKCALL _ent_hurt
    EQW "netherite ignores fire damage", w0, 0
    LEAVE

; ---------------------------------------------------------------- splashes, water on the way, cobwebs
; d0 within 1e-9 of \v
.macro NEARD name, d, v
    DBL d31, \v
    fabd d30, \d, d31
    DBL d31, 1.0e-9
    fcmp d30, d31
    cset w0, mi
    fmov x9, \d
    CHECK "\name", x9
.endm
Twater:
    ENTER
    bl Lfloor
    FILL -2, 1, -2, 2, 3, 2, S_WATER
    DROP 1, 1, 0.5, 2.0, 0.5
    TICKS 5
    ADR x9, _stub_calls
    ldr w9, [x9, #4]
    EQW "appearing in water is quiet", w9, 0
    DROP 1, 1, 0.5, 5.0, 0.5
    TICKS 30
    ADR x9, _stub_calls
    ldr w9, [x9, #4]
    EQW "falling into it splashes once", w9, 1

    bl Lfloor                       ; water that comes to an item lying there
    DROP 1, 1, 0.5, 1.0, 0.5
    TICKS 5
    SETB 0, 1, 0, S_WATER
    TICKS 1
    ADR x9, _stub_calls
    ldr w9, [x9, #4]
    EQW "water over a lying item splashes", w9, 1

    bl Lreset                       ; 3.04 down past one block of water: only this move counts
    SETB 0, 5, 0, S_WATER
    DROP 1, 1, 0.5, 6.5, 0.5
    fmov d0, #-3.0
    str d0, [x19, #EN_VEL+8]
    fmov d0, #10.0
    str d0, [x19, #EN_FALL]
    TICKS 1
    ldr d0, [x19, #EN_FALL]
    NEARD "water on the way ends the fall", d0, 3.04
    DROP 1, 1, 3.5, 6.5, 0.5
    fmov d0, #-3.0
    str d0, [x19, #EN_VEL+8]
    fmov d0, #10.0
    str d0, [x19, #EN_FALL]
    TICKS 1
    ldr d0, [x19, #EN_FALL]
    NEARD "air does not", d0, 13.04

    bl Lreset                       ; the web holds the next move: 0.0792 * 0.05 down, 0.196 * 0.25 along
    SETB 0, 5, 0, S_COBWEB
    DROP 1, 1, 0.3, 5.5, 0.5
    LITD d0, Lp2
    str d0, [x19, #EN_VEL]
    TICKS 1
    ldp d8, d9, [x19, #EN_POS]
    TICKS 1
    ldp d0, d1, [x19, #EN_POS]
    fsub d8, d0, d8
    fsub d9, d1, d9
    NEARD "web, along", d8, 0.049000000953674
    NEARD "web, down", d9, -0.003960000097
    ldr d0, [x19, #EN_VEL]
    NEARD "web ends the motion", d0, 0.0
    LEAVE

; ---------------------------------------------------------------- pickup
Tpickup:
    ENTER
    bl Lfloor
    DBL d0, 0.5
    DBL d1, 1.0
    DBL d2, 0.5
    LITS s3, 0x3fcf5c29
    bl Lputplayer
    DROP 1, 5, 1.5, 1.0, 0.5
    mov x20, x19
    DROP 1, 5, 2.0, 1.0, 0.5        ; its side at 1.875 is past 0.8 + 1
    mov x21, x19
    mov w22, #0
1:  TICKS 1
    PICKUPS
    add w22, w22, #1
    ADR x9, _stub_inv_calls
    ldr w9, [x9]
    cbnz w9, 2f
    cmp w22, #30
    b.lo 1b
2:  EQW "picked up in tick 10", w22, 10
    ldr w9, [x20, #EN_FLAGS]
    ubfx w9, w9, #15, #1
    EQW "picked up", w9, 1
    ldr w9, [x21, #EN_FLAGS]
    ubfx w9, w9, #15, #1
    EQW "too far", w9, 0
    ADR x9, _stub_calls
    ldr w9, [x9, #4]
    EQW "pickup sound", w9, 1

    DROP 1, 5, 0.5, 1.0, 0.5        ; half of it fits
    str wzr, [x19, #EN_PICKUP]
    ADR x9, _stub_inv_room
    mov w10, #2
    str w10, [x9]
    PICKUPS
    ldr w9, [x19, #EN_STACK+SK_COUNT]
    EQW "the rest stays", w9, 3
    ADR x9, _stub_calls
    ldr w9, [x9, #4]
    EQW "without a sound", w9, 1
    ADR x9, _stub_inv_room
    MOV32 w10, 0x7fffffff
    str w10, [x9]
    ADR x9, _ent_g                  ; spectators and the dead take nothing
    mov w10, #EPF_SPECTATOR
    str w10, [x9, #G_PFLAGS]
    PICKUPS
    ldr w9, [x19, #EN_STACK+SK_COUNT]
    EQW "a spectator takes nothing", w9, 3
    ADR x9, _ent_g
    str wzr, [x9, #G_PFLAGS]
    ADR x9, Lvit
    str wzr, [x9, #VT_HEALTH]
    PICKUPS
    ldr w9, [x19, #EN_STACK+SK_COUNT]
    EQW "the dead take nothing", w9, 3
    ADR x9, Lvit
    fmov s0, #1.0
    str s0, [x9, #VT_HEALTH]
    mov w9, #2                      ; meant for someone else
    str w9, [x19, #IE_BITS]
    mov x9, #1
    str x9, [x19, #IE_TARGET]
    PICKUPS
    ldr w9, [x19, #EN_STACK+SK_COUNT]
    EQW "another's item stays", w9, 3
    ADR x9, _itement_uuid           ; once it is ours, a creative player's full inventory swallows it
    mov x10, #1
    str x10, [x9]
    ADR x9, _ent_g
    mov w10, #EPF_CREATIVE
    str w10, [x9, #G_PFLAGS]
    ADR x9, _stub_inv_room
    str wzr, [x9]
    PICKUPS
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #15, #1
    EQW "creative swallows the rest", w9, 1
    ADR x9, _itement_uuid
    str xzr, [x9]
    ADR x9, _ent_g
    str wzr, [x9, #G_PFLAGS]
    ADR x9, _stub_inv_room
    MOV32 w10, 0x7fffffff
    str w10, [x9]
    DROP 1, 3, 0.5, 1.0, 0.5
    str wzr, [x19, #IE_BITS]
    mov w9, #32767
    str w9, [x19, #EN_PICKUP]
    TICKS 3
    ldr w9, [x19, #EN_PICKUP]
    EQW "never stays never", w9, 32767
    LEAVE

; ---------------------------------------------------------------- who takes it (take.inc)
.include "take.inc"
.zerofill __DATA,__bss,Lseen,64,3       ; calls, id, by, how many, SK count, 1 = already gone, the components
.zerofill __DATA,__bss,Lcomp,64,4
; stands in for _entm_take: notes the call and leaves nothing in the registers a call may use
Ltaker:
    ADR x9, Lseen
    ldr w10, [x9]
    add w10, w10, #1
    ldr w11, [x0, #EN_ID]
    stp w10, w11, [x9]
    stp w1, w3, [x9, #8]
    add x12, x0, #EN_STACK
    cmp x2, #0
    csel x12, x12, x2, eq
    ldr w12, [x12, #SK_COUNT]
    ldr w13, [x0, #EN_FLAGS]
    ubfx w13, w13, #15, #1
    stp w12, w13, [x9, #16]
    str xzr, [x9, #24]
    cbz x2, 1f
    ldr x12, [x2, #SK_COMP]
    str x12, [x9, #24]
1:  mov x9, #-1
    .irp r, 0,1,2,3,4,5,6,7,8,10,11,12,13,14,15,16,17
    mov x\r, x9
    .endr
    .irp r, 0,1,2,3,4,5,6,7,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31
    dup v\r\().2d, x9
    .endr
    ret
.macro SEEN name, off, v
    ADR x9, Lseen
    ldr w9, [x9, #\off]
    EQW "\name", w9, \v
.endm
Ttake:
    ENTER
    ADR x9, _take_pop               ; _itement_init filled it in
    ldr x9, [x9]
    cmp x9, #0
    cset w0, ne
    CHECK "a sound for it", x0
    ADR x9, _take_fn
    ADR x10, Ltaker
    str x10, [x9]
    bl Lfloor
    DBL d0, 0.5
    DBL d1, 1.0
    DBL d2, 0.5
    LITS s3, 0x3fcf5c29
    bl Lputplayer
    DROP 1, 5, 0.5, 1.0, 0.5        ; a whole stack with components
    str wzr, [x19, #EN_PICKUP]
    ADR x9, Lcomp
    mov w10, #1
    str w10, [x9, #CM_REFS]
    str x9, [x19, #EN_STACK+SK_COMP]
    ADR x9, _stub_calls
    ldr w20, [x9, #4]
    PICKUPS
    SEEN "one call for a stack", 0, 1
    ldr w20, [x19, #EN_ID]
    ADR x9, Lseen
    ldr w9, [x9, #4]
    cmp w9, w20
    cset w0, eq
    CHECK "of that item", x0
    SEEN "the player at the screen", 8, 0
    SEEN "all of it", 12, 0
    SEEN "with what it held", 16, 5
    SEEN "while it is still there", 20, 0
    ADR x9, Lseen
    ldr x9, [x9, #24]
    ADR x10, Lcomp
    cmp x9, x10
    cset w0, eq
    CHECK "and its components", x0
    ADR x9, Lcomp                   ; the item's own went with it, the stub's inventory takes none
    ldr w21, [x9, #CM_REFS]
    EQW "no hold is left over", w21, 0

    ADR x9, _srv_who                ; a guest's turn
    mov w10, #77
    str w10, [x9]
    DROP 1, 3, 0.5, 1.0, 0.5
    str wzr, [x19, #EN_PICKUP]
    PICKUPS
    SEEN "a guest's", 0, 2
    SEEN "by the guest's number", 8, 77
    DROP 1, 5, 0.5, 1.0, 0.5        ; two of five fit: nothing flies (ItemEntity.playerTouch)
    str wzr, [x19, #EN_PICKUP]
    ADR x9, _stub_inv_room
    mov w10, #2
    str w10, [x9]
    ADR x9, Lcomp
    mov w10, #1
    str w10, [x9, #CM_REFS]
    str x9, [x19, #EN_STACK+SK_COMP]
    PICKUPS
    ldr w9, [x19, #EN_STACK+SK_COUNT]
    EQW "two are in", w9, 3
    ADR x9, Lcomp
    ldr w9, [x9, #CM_REFS]
    EQW "one hold, the item's", w9, 1
    str xzr, [x19, #EN_STACK+SK_COMP]
    SEEN "a part flies nowhere", 0, 2
    ADR x9, _stub_inv_room
    MOV32 w10, 0x7fffffff
    str w10, [x9]
    bl Lfloor
    DBL d0, 0.5
    DBL d1, 1.0
    DBL d2, 0.5
    LITS s3, 0x3fcf5c29
    bl Lputplayer
    ORB 3, 0.5, 1.0, 0.5
    mov w22, #0
1:  PICKUPS                         ; within two ticks of the last one
    add w22, w22, #1
    cmp w22, #3
    b.lo 1b
    SEEN "an orb", 0, 3
    SEEN "by the guest too", 8, 77
    SEEN "still there as well", 20, 0
    ADR x9, _srv_who
    str wzr, [x9]
    ADR x9, _take_fn
    str xzr, [x9]
    ADR x9, _stub_calls             ; the sound on its own, for whoever else takes something
    ldr w20, [x9, #4]
    DROP 1, 1, 9.5, 1.0, 0.5
    TAKEPOP x19
    ADR x9, _stub_calls
    ldr w9, [x9, #4]
    sub w9, w9, w20
    EQW "it pops", w9, 1
    LEAVE

; ---------------------------------------------------------------- orbs
; adds up x0's orb: the value times the count, and the number of orbs
Lsum:
    ldr w9, [x0, #OE_VALUE]
    ldr w10, [x0, #OE_COUNT]
    madd w9, w9, w10, wzr
    ldp w11, w12, [x1]
    add w11, w11, w9
    add w12, w12, w10
    stp w11, w12, [x1]
    ldr w9, [x1, #8]                ; records
    add w9, w9, #1
    str w9, [x1, #8]
    ret
Torb:
    ENTER
    bl Lreset
    ADR x0, _stub_level             ; 2477 + 17 + 3 + 3
    mov w1, #2500
    DBL d0, 0.5
    DBL d1, 1.0
    DBL d2, 0.5
    CKCALL _xp_spawn
    ADR x9, Lacc
    stp xzr, xzr, [x9]
    ADR x0, _stub_level
    ADR x1, Lsum
    ADR x2, Lacc
    bl _ent_each
    ADR x9, Lacc
    ldp w20, w21, [x9]
    EQW "orbs hold the points", w20, 2500
    EQW "orbs of 2500", w21, 4

    ; 400 single points land in at most 40 orbs per value
    bl Lreset
    mov w22, #400
1:  ADR x0, _stub_level
    mov w1, #1
    DBL d0, 0.5
    DBL d1, 1.0
    DBL d2, 0.5
    CKCALL _xp_spawn
    subs w22, w22, #1
    b.ne 1b
    ADR x9, Lacc
    stp xzr, xzr, [x9]
    ADR x0, _stub_level
    ADR x1, Lsum
    ADR x2, Lacc
    bl _ent_each
    ADR x9, Lacc
    ldr w20, [x9]
    ldr w22, [x9, #8]
    EQW "400 points", w20, 400
    cmp w22, #41
    cset w0, lo
    CHECK "in at most 40 orbs", x22

    ; merging while they float: ids 40 apart
    bl Lfloor
    ORB 3, 0.5, 1.0, 0.5
    mov x20, x19
    ORB 3, 0.8, 1.0, 0.5
    mov x21, x19
    ORB 3, 0.9, 1.0, 0.5
    mov x22, x19
    mov x0, x20
    mov w1, #1000
    bl _ent_set_id
    mov x0, x21
    mov w1, #1080
    bl _ent_set_id
    mov x0, x22
    mov w1, #1081
    bl _ent_set_id
    TICKS 1
    ldr w9, [x20, #OE_COUNT]
    EQW "orbs merged", w9, 2
    ldr w9, [x21, #EN_FLAGS]
    ubfx w9, w9, #15, #1
    EQW "merged orb gone", w9, 1
    ldr w9, [x22, #OE_COUNT]
    EQW "other id stays", w9, 1

    ; the player: one orb every 2 ticks
    DBL d0, 0.5
    DBL d1, 1.0
    DBL d2, 0.5
    LITS s3, 0x3fcf5c29
    bl Lputplayer
    mov w23, #0
2:  PICKUPS
    add w23, w23, #1
    cmp w23, #10
    b.lo 2b
    ADR x9, _stub_vit
    ldp w20, w21, [x9]
    EQW "experience", w20, 9
    EQW "orbs taken", w21, 3
    ldr w9, [x22, #EN_FLAGS]
    ubfx w9, w9, #15, #1
    EQW "orb gone", w9, 1

    ; lives 6000 ticks
    bl Lfloor
    ORB 1, 0.5, 1.0, 0.5
    mov w9, #5998
    str w9, [x19, #OE_LIFE]
    TICKS 1
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #15, #1
    EQW "orb at 5999", w9, 0
    TICKS 1
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #15, #1
    EQW "orb at 6000", w9, 1

    ; entities.rs: one tick under water, from its unit test
    bl Lreset
    FILL -3, 0, -3, 3, 6, 3, S_WATER
    ORB 1, 0.5, 2.0, 0.5
    LITD d0, Lp1
    LITD d1, Lp01
    LITD d2, Lp2
    fneg d2, d2
    stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
    TICKS 1
    ldp d0, d1, [x19, #EN_VEL]
    LITSD 3, F_0_98                 ; the bits are those before the drag
    MOV64 x9, 0x3fb9581066666667
    fmov d4, x9
    fmul d4, d4, d3
    fcmp d0, d4
    cset w0, eq
    CHECK "orb under water, x", x0
    MOV64 x9, 0x3f85810625ae147b
    fmov d4, x9
    fmul d4, d4, d3
    fcmp d1, d4
    cset w0, eq
    CHECK "orb under water, y", x0
    LEAVE

; ---------------------------------------------------------------- falling blocks
; counts the item entities and their items: x1 = u32[2], and keeps the last one's item in [2]
Lcountitems:
    ldr w9, [x0, #EN_STACK+SK_COUNT]
    cbz w9, 1f
    ldp w10, w11, [x1]
    add w10, w10, #1
    add w11, w11, w9
    stp w10, w11, [x1]
    ldr w9, [x0, #EN_STACK+SK_ITEM]
    str w9, [x1, #8]
1:  ret
.macro ITEMS
    ADR x9, Lacc
    stp xzr, xzr, [x9]
    ADR x0, _stub_level
    ADR x1, Lcountitems
    ADR x2, Lacc
    bl _ent_each
    ADR x9, Lacc
.endm
; 1 = the rule is off: entity_drops, block_drops
.macro RULES noentity, noblock
    mov w10, #\noentity
    ADR x9, _ie_nodrops
    str w10, [x9]
    mov w10, #\noblock
    ADR x9, _ent_g
    str w10, [x9, #G_LUTRULE]
.endm
Tfalling:
    ENTER
    bl Lfloor
    FALL 2, 11, 2, S_SAND
    ldr d0, [x19, #EN_POS]
    EQD "falls from the middle", d0, 2.5
    TICKS 1
    ldr d0, [x19, #EN_POS+8]
    EQD "first tick y", d0, 10.96
    mov w20, #1
1:  TICKS 1
    add w20, w20, #1
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 2f
    cmp w20, #100
    b.lo 1b
2:  ; the way after n ticks: sum of v, v = (v - 0.04) * 0.98; 10 blocks are reached in tick 25
    movi d0, #0
    movi d1, #0
    mov w21, #0
    LITD d2, Lp04
    LITSD 3, F_0_98
    fmov d4, #10.0
3:  fsub d0, d0, d2
    fsub d1, d1, d0
    fmul d0, d0, d3
    add w21, w21, #1
    fcmp d1, d4
    b.lt 3b
    cmp w20, w21
    cset w0, eq
    CHECK "lands in the right tick", x20
    GETB 2, 1, 2
    EQW "sand placed", w0, S_SAND
    ITEMS
    ldr w9, [x9]
    EQW "no item", w9, 0

    bl Lfloor                       ; onto a slab: no room, so an item
    SETB 2, 1, 2, S_SLAB
    FALL 2, 5, 2, S_SAND
    TICKS 40
    GETB 2, 1, 2
    EQW "slab stays", w0, S_SLAB
    ITEMS
    ldp w20, w21, [x9]
    ldr w22, [x9, #8]
    EQW "one item", w20, 1
    EQW "one sand", w21, 1
    EQW "sand as an item", w22, 2

    ; the rule is entity_drops, falling_blocks.rs tick_one_falling
    bl Lfloor
    RULES 1, 0
    SETB 2, 1, 2, S_SLAB
    FALL 2, 5, 2, S_SAND
    TICKS 40
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #15, #1
    EQW "breaks with entity drops off", w9, 1
    ITEMS
    ldr w9, [x9]
    EQW "no item with entity drops off", w9, 0
    bl Lfloor                       ; and not block_drops
    RULES 0, 1
    SETB 2, 1, 2, S_SLAB
    FALL 2, 5, 2, S_SAND
    TICKS 40
    ITEMS
    ldr w9, [x9]
    EQW "an item with only block drops off", w9, 1
    bl Lfloor                       ; the sound of a broken anvil comes with its item, and goes with it
    SETB 2, 1, 2, S_SLAB
    FALL 2, 5, 2, S_ANVIL
    TICKS 40
    ITEMS
    ldr w9, [x9]
    EQW "an anvil without room is an item", w9, 1
    ADR x9, _stub_calls
    ldr w9, [x9, #8]
    EQW "and breaks aloud", w9, 1
    bl Lfloor
    RULES 1, 0
    SETB 2, 1, 2, S_SLAB
    FALL 2, 5, 2, S_ANVIL
    TICKS 40
    ITEMS
    ldr w9, [x9]
    EQW "no anvil with entity drops off", w9, 0
    ADR x9, _stub_calls
    ldr w9, [x9, #8]
    EQW "and no sound", w9, 0

    bl Lfloor                       ; two fall on each other
    FALL 2, 5, 2, S_SAND
    FALL 2, 6, 2, S_GRAVEL
    TICKS 40
    GETB 2, 1, 2
    EQW "sand below", w0, S_SAND
    GETB 2, 2, 2
    EQW "gravel above", w0, S_GRAVEL

    bl Lreset                       ; nothing below: past the bottom it becomes an item after 100 ticks
    FALL 2, 5, 2, S_SAND
    TICKS 100
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #15, #1
    EQW "still falling after 100", w9, 0
    TICKS 1
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #15, #1
    EQW "gone after 101", w9, 1
    ITEMS
    ldr w9, [x9]
    EQW "as an item", w9, 1
    bl Lreset                       ; and with entity drops off as nothing
    RULES 1, 0
    FALL 2, 5, 2, S_SAND
    TICKS 101
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #15, #1
    EQW "gone with entity drops off", w9, 1
    ITEMS
    ldr w9, [x9]
    EQW "and no item", w9, 0
    LEAVE

; ---------------------------------------------------------------- anvils
Tanvil:
    ENTER
    ; 4.98 blocks count as ceil(3.98) = 4 steps of 2, into a cow and the player
    bl Lfloor
    DBL d0, 2.5
    DBL d1, 1.0
    DBL d2, 2.5
    LITS s3, 0x3fcf5c29
    bl Lputplayer
    CSTR x0, "minecraft:cow"
    bl _ent_find
    mov w1, w0
    ADR x0, _stub_level
    DBL d0, 2.5
    DBL d1, 1.0
    DBL d2, 2.5
    CKCALL _ent_spawn
    mov x20, x0
    ldr s8, [x20, #EN_HEALTH]
    FALL 2, 6, 2, S_ANVIL, 2.0
    TICKS 30
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #15, #1
    EQW "anvil landed", w9, 1
    ldr s0, [x20, #EN_HEALTH]
    fsub s0, s8, s0
    fcvtzs w9, s0
    EQW "anvil hurts a cow", w9, 8
    ADR x9, _stub_vit
    ldr s0, [x9, #12]
    fcvtzs w9, s0
    EQW "anvil hurts the player", w9, 8
    ADR x9, _stub_calls
    ldr w9, [x9, #8]
    EQW "anvil event", w9, 1

    ; from 40 blocks every one wears: 0.05 + 39 * 0.05 is above 1
    bl Lfloor
    FALL 2, 41, 2, S_ANVIL, 2.0
    TICKS 70
    GETB 2, 1, 2
    EQW "anvil chipped", w0, S_CHIPPED
    bl Lfloor
    FALL 2, 41, 2, S_CHIPPED, 2.0
    TICKS 70
    GETB 2, 1, 2
    EQW "anvil damaged", w0, S_DAMAGED
    bl Lfloor
    FALL 2, 41, 2, S_DAMAGED, 2.0
    TICKS 70
    GETB 2, 1, 2
    EQW "anvil broken", w0, 0
    ITEMS
    ldr w9, [x9]
    EQW "a broken anvil drops nothing", w9, 0
    ADR x9, _stub_calls
    ldr w9, [x9, #8]
    EQW "broken anvil event", w9, 1

    bl Lfloor                       ; most is 40, and a fall of a block or less does nothing
    CSTR x0, "minecraft:cow"
    bl _ent_find
    mov w1, w0
    ADR x0, _stub_level
    DBL d0, 2.5
    DBL d1, 1.0
    DBL d2, 2.5
    CKCALL _ent_spawn
    mov x20, x0
    FALL 2, 2, 2, S_ANVIL, 2.0
    TICKS 12
    ldr s0, [x20, #EN_HEALTH]
    fsub s0, s8, s0
    fcvtzs w9, s0
    EQW "one block does not hurt", w9, 0
    LEAVE

; ---------------------------------------------------------------- concrete powder
Tconcrete:
    ENTER
    bl Lfloor
    FALL 2, 5, 2, S_POWDERC
    TICKS 30
    GETB 2, 1, 2
    EQW "powder stays dry", w0, S_POWDERC
    bl Lfloor                       ; sets in the water's top block, not at the bottom
    FILL -2, 1, -2, 5, 3, 5, S_WATER
    FALL 2, 8, 2, S_POWDERC
    TICKS 60
    GETB 2, 3, 2
    EQW "concrete in water", w0, S_CONCRETE
    GETB 2, 1, 2
    EQW "water below it", w0, S_WATER
    bl Lfloor                       ; beside water
    SETB 3, 1, 2, S_WATER
    FALL 2, 5, 2, S_POWDERC
    TICKS 30
    GETB 2, 1, 2
    EQW "concrete beside water", w0, S_CONCRETE
    bl Lfloor                       ; from high up it is fast: the first source on its way counts
    FILL -2, 1, -2, 5, 6, 5, S_WATER
    FALL 2, 60, 2, S_POWDERC
    TICKS 80
    GETB 2, 6, 2
    EQW "fast concrete sets at the surface", w0, S_CONCRETE
    bl Lfloor                       ; sand sinks
    FILL -2, 1, -2, 5, 3, 5, S_WATER
    FALL 2, 8, 2, S_SAND
    TICKS 80
    GETB 2, 1, 2
    EQW "sand sinks", w0, S_SAND
    LEAVE

; ---------------------------------------------------------------- 1000 entities, for the time only
Tmany:
    ENTER 160
    bl Lfloor
    mov w20, #0
1:  ADR x1, Lstack                  ; kinds alternate, so that few merge
    and w9, w20, #7
    add w9, w9, #1
    mov w10, #1
    stp w9, w10, [x1]
    ADR x0, _stub_level
    mov w9, #40
    udiv w10, w20, w9
    msub w11, w10, w9, w20
    sub w11, w11, #20
    sub w10, w10, #12
    scvtf d0, w11
    scvtf d2, w10
    fmov d1, #3.0
    bl _ent_drop
    add w20, w20, #1
    cmp w20, #1000
    b.lo 1b
    mov w0, #8                      ; CLOCK_UPTIME_RAW: ns
    bl _clock_gettime_nsec_np
    mov x21, x0
    mov w20, #100
2:  ADR x0, _stub_level
    bl _ent_tick_all
    subs w20, w20, #1
    b.ne 2b
    mov w0, #8
    bl _clock_gettime_nsec_np
    sub x21, x0, x21
    MOV32 w9, 100000
    udiv x21, x21, x9               ; us per tick
    ADR x9, _stub_level
    ldr x9, [x9, #LVL_ENTS]
    ldr w9, [x9, #LE_COUNT]
    stp x21, x9, [sp]
    add x0, sp, #32
    mov x1, #120
    CSTR x2, "  1000 items: %llu us a tick over 100 ticks, %llu left\n"
    bl _snprintf
    add x0, sp, #32
    bl _rt_log
    LEAVE
