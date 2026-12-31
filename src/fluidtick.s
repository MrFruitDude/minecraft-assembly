; Water and lava: spreading, source creation, waterlogging, lava meeting water, fire from lava.
; Ported from reference/horizon/crates/horizon-world/src/level/fluids.rs (FlowingFluid, WaterFluid, LavaFluid,
; LiquidBlock, SimpleWaterloggedBlock). Which way a fluid pushes entities is _ent_flow in entity.s.
; A fluid state is what FLU gives: low byte 1 water 2 lava, high byte amount | 128 falling, 8 = source.
.include "blk.inc"
.include "ge.inc"
.include "sculkweak.inc"
.text

; ================================================================ which way fluid can go
; ft_wall(w0 direction, w1 state it comes from, w2 state it goes to) -> 1 when their shapes leave a gap
; (FlowingFluid.canPassThroughWall). Results by shape pair are kept in ft_cache.
.set FTC, 4096
ft_wall:
    PRO
    mov w19, w0
    mov w20, w1
    mov w21, w2
    STREC x9, w20
    STREC x10, w21
    ldr w11, [x9, #ST_FLAGS]
    ldr w12, [x10, #ST_FLAGS]
    ldrh w22, [x9, #ST_COLL]
    ldrh w23, [x10, #ST_COLL]
    ; shapes that depend on the level count as empty, scaffolding as its stable shape
    BEH x9, w20
    ldrb w13, [x9, #BH_FLAGS]
    BEH x9, w21
    ldrb w14, [x9, #BH_FLAGS]
    tbnz w13, #BF_DYNAMIC, 1f
    tbz w14, #BF_DYNAMIC, 3f
1:  NBLK w15, scaffolding
    tbz w13, #BF_DYNAMIC, 2f
    bic w11, w11, #SF_COLLIDES|SF_FULLCOLL
    mov w22, #0xffff
    BLKOF w9, w20
    cmp w9, w15
    b.ne 2f
    orr w11, w11, #SF_COLLIDES
    mov w22, #0xfffe
2:  tbz w14, #BF_DYNAMIC, 3f
    bic w12, w12, #SF_COLLIDES|SF_FULLCOLL
    mov w23, #0xffff
    BLKOF w9, w21
    cmp w9, w15
    b.ne 3f
    orr w12, w12, #SF_COLLIDES
    mov w23, #0xfffe
3:  orr w9, w11, w12
    tst w9, #SF_FULLCOLL
    b.ne Lret0
    tst w9, #SF_COLLIDES
    b.eq Lret1
    ; the one on the low side shows its high face, the other its low face
    tbnz w19, #0, 4f
    mov w9, w22
    mov w22, w23
    mov w23, w9
4:  lsr w24, w19, #1            ; 0 y, 1 z, 2 x
    orr w9, w22, w23, lsl #16
    orr x25, x9, x24, lsl #32
    orr x25, x25, #1<<40        ; key, never 0
    eor w10, w22, w23, lsl #5
    add w10, w10, w24, lsl #10
    and w10, w10, #FTC-1
    ADR x26, ft_cache
    add x26, x26, w10, uxtw #3
    ldr x9, [x26]
    and x10, x9, #~(1<<63)
    cmp x10, x25
    b.ne 5f
    lsr x0, x9, #63
    b Lret
5:  ; gather the rectangles both faces have, then see whether they cover the unit square
    ADR x27, ft_rects
    mov w0, w22
    mov w1, #1
    mov w2, w24
    mov x3, x27
    bl ft_face
    mov w1, #0
    mov x3, x0
    mov w0, w23
    mov w2, w24
    bl ft_face
    mov x1, x0
    mov x0, x27
    movi d0, #0
    movi d1, #0
    fmov d2, #1.0
    fmov d3, #1.0
    bl ft_open
    orr x9, x25, x0, lsl #63
    str x9, [x26]
    b Lret
.zerofill __DATA,__bss,ft_cache,FTC*8,3
.zerofill __DATA,__bss,ft_rects,32*128,3
; ft_face(w0 shape, w1 1 = the face at 1, 0 = at 0, w2 axis 0 y 1 z 2 x, x3 out) -> x0 end: {a0, b0, a1, b1}
; for each box that reaches that face. Leaf.
ft_face:
    mov w9, #0xffff
    cmp w0, w9
    b.eq 9f
    mov w9, #0xfffe
    cmp w0, w9
    b.ne 1f
    ADR x10, ft_scaff
    mov w11, #5
    b 2f
1:  ldr x10, [x28, #BX_SH]
    add x10, x10, w0, uxtw #3
    ldp w12, w11, [x10]
    ldr x10, [x28, #BX_BOX]
    mov w13, #48
    umaddl x10, w12, w13, x10
2:  cbz w11, 9f
    ldr d4, ft_eps
    fmov d5, #1.0
    fsub d5, d5, d4
    ; offsets of the axis and of the two others in a box
    mov w12, #8
    mov w13, #0
    mov w14, #16
    cbz w2, 3f
    mov w12, #16
    mov w14, #8
    cmp w2, #1
    b.eq 3f
    mov w12, #0
    mov w13, #8
    mov w14, #16
3:  add x15, x10, w12, uxtw
    cbz w1, 4f
    ldr d0, [x15, #24]
    fcmp d0, d5
    b.lt 6f
    b 5f
4:  ldr d0, [x15]
    fcmp d0, d4
    b.gt 6f
5:  add x15, x10, w13, uxtw
    ldr d0, [x15]
    ldr d2, [x15, #24]
    add x15, x10, w14, uxtw
    ldr d1, [x15]
    ldr d3, [x15, #24]
    stp d0, d1, [x3], #16
    stp d2, d3, [x3], #16
6:  add x10, x10, #48
    subs w11, w11, #1
    b.ne 3b
9:  mov x0, x3
    ret
.p2align 3
ft_eps: .double 1.0e-7
; ft_open(x0 rectangles, x1 their end, d0 a0, d1 b0, d2 a1, d3 b1) -> 1 when part of that area is free
ft_open:
    ldr d6, ft_eps
    fsub d4, d2, d0
    fcmp d4, d6
    b.le 8f                     ; too thin to count
    fsub d4, d3, d1
    fcmp d4, d6
    b.le 8f
1:  cmp x0, x1
    b.hs 9f
    ldp d16, d17, [x0]
    ldp d18, d19, [x0, #16]
    add x0, x0, #32
    fcmp d16, d2
    b.ge 1b
    fcmp d18, d0
    b.le 1b
    fcmp d17, d3
    b.ge 1b
    fcmp d19, d1
    b.le 1b
    ; cut it away: what is left of it, right of it, before it and behind it
    stp x29, x30, [sp, #-96]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    fmax d20, d16, d0
    fmin d21, d18, d2
    stp d0, d1, [sp, #32]
    stp d2, d3, [sp, #48]
    stp d20, d21, [sp, #64]
    stp d17, d19, [sp, #80]
    fmov d2, d20
    bl ft_open
    cbnz w0, 7f
    ldp x0, x1, [sp, #16]
    ldp d4, d1, [sp, #32]
    ldp d2, d3, [sp, #48]
    ldr d0, [sp, #72]
    bl ft_open
    cbnz w0, 7f
    ldp x0, x1, [sp, #16]
    ldr d1, [sp, #40]
    ldp d0, d2, [sp, #64]
    ldr d3, [sp, #80]
    bl ft_open
    cbnz w0, 7f
    ldp x0, x1, [sp, #16]
    ldr d3, [sp, #56]
    ldp d0, d2, [sp, #64]
    ldr d1, [sp, #88]
    bl ft_open
7:  ldp x29, x30, [sp], #96
    ret
8:  mov w0, #0
    ret
9:  mov w0, #1
    ret
.section __DATA,__data
.p2align 3
; dynamic_support.rs scaffolding_stable_shape: a plate on four legs
ft_scaff:
    .double 0, 0.875, 0, 1, 1, 1
    .double 0, 0, 0, 0.125, 1, 0.125
    .double 0.875, 0, 0, 1, 1, 0.125
    .double 0.875, 0, 0.875, 1, 1, 1
    .double 0, 0, 0.875, 0.125, 1, 1
.text

; _bx_container(w0 state) -> 1 when it is a LiquidBlockContainer or can be waterlogged
FN _bx_container
    BEH x9, w0
    ldrh w9, [x9, #BH_IFACE]
    mov w10, #(1<<BI_WATERLOG)|(1<<BI_CONTAINER)
    tst w9, w10
    cset w0, ne
    ret
; _bx_canplaceliq(w0 state, w1 fluid, w2 creative) -> canPlaceLiquid of such a block: still water only
FN _bx_canplaceliq
    PRO
    mov w20, w0
    mov w21, w1
    mov w22, w2
    BISA w20, Kelp, Lret0
    BISA w20, KelpPlant, Lret0
    BISA w20, Seagrass, Lret0
    BISA w20, TallSeagrass, Lret0
    BNISA w20, Barrier, 1f
    cbz w22, Lret0
1:  BNISA w20, Slab, 2f
    GP w20, type
    cmp w0, #SLAB_DOUBLE
    b.eq Lret0
2:  mov w9, #0x801
    cmp w21, w9
    cset w0, eq
    b Lret
; ft_holdany(w0 state) -> fluid may go there at all. ft_holdthis(w0 state, w1 fluid) -> this one may
ft_holdany:
    PRO
    mov w20, w0
    bl _bx_container
    cbnz w0, Lret
    mov w0, w20
    mov w1, #T_washed_away_by_fluids
    bl _bx_tag
    b Lret
ft_holdthis:
    PRO
    mov w20, w0
    mov w21, w1
    bl _bx_container
    cbz w0, Lret1
    mov w0, w20
    mov w1, w21
    mov w2, #0
    bl _bx_canplaceliq
    b Lret
; ft_maybe(w0 kind, w1 direction, w2 state from, w3 state to) -> canMaybePassThrough
ft_maybe:
    PRO
    mov w19, w1
    mov w20, w2
    mov w21, w3
    FLU w9, w21
    orr w10, w0, #0x800
    cmp w9, w10
    b.eq Lret0
    mov w0, w21
    bl ft_holdany
    cbz w0, Lret0
    mov w0, w19
    mov w1, w20
    mov w2, w21
    bl ft_wall
    b Lret
; ft_hole(w0 kind, w1 state, w2 state below) -> isWaterHole: fluid can fall there
ft_hole:
    PRO
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w0, #DD
    mov w1, w20
    mov w2, w21
    bl ft_wall
    cbz w0, Lret0
    FLU w9, w21
    and w9, w9, #0xff
    cmp w9, w19
    b.eq Lret1
    mov w0, w21
    bl ft_holdany
    cbz w0, Lret0
    mov w0, w21
    orr w1, w19, #0x100
    bl ft_holdthis
    b Lret
; ft_dropoff(w0 kind) -> w0 lost per block, w1 how far slopes are searched. Lava is fast in the nether. Leaf
ft_dropoff:
    ldr x9, [x28, #BX_LVL]
    ldr w9, [x9, #LVL_DIM]
    cmp w0, #1
    b.eq 1f
    cmp w9, #1
    b.eq 1f
    mov w0, #2
    mov w1, #2
    ret
1:  mov w0, #1
    mov w1, #4
    ret
; _bx_fluiddelay(w0 kind) -> w0 ticks between steps: water 5, lava 30, in the nether 10. Leaf
FN _bx_fluiddelay
    ldr x9, [x28, #BX_LVL]
    ldr w9, [x9, #LVL_DIM]
    cmp w0, #1
    b.eq 1f
    mov w0, #30
    mov w10, #10
    cmp w9, #1
    csel w0, w10, w0, eq
    ret
1:  mov w0, #5
    ret

; ft_new(w0 kind, x1 P, w2 state there) -> w0 the fluid that belongs there (FlowingFluid.getNewLiquid)
ft_new:
    PRO
    mov w27, w0
    mov x19, x1
    mov w20, w2
    mov w21, #0                 ; highest amount
    mov w22, #0                 ; sources
    mov w1, #GR_WATERSOURCE
    cmp w27, #1
    mov w9, #GR_LAVASOURCE
    csel w1, w1, w9, eq
    bl _bx_rule
    mov w23, w0
    mov w24, #DN
1:  GETN x19, w24
    mov w25, w0
    FLU w26, w25
    and w9, w26, #0xff
    cmp w9, w27
    b.ne 2f
    mov w0, w24
    mov w1, w20
    mov w2, w25
    bl ft_wall
    cbz w0, 2f
    lsr w9, w26, #8
    cmp w9, #8
    cset w10, eq
    cmp w23, #0
    csel w10, wzr, w10, eq
    add w22, w22, w10
    and w9, w9, #0x7f
    cmp w9, w21
    csel w21, w9, w21, gt
2:  add w24, w24, #1
    cmp w24, #6
    b.lo 1b
    cmp w22, #2
    b.lt 3f
    GETI x19, DD
    orr w9, w27, #0x800
    FLU w10, w0
    cmp w10, w9
    b.eq 21f
    BNSF w0, SF_LEGACYSOLID, 3f
21: orr w0, w27, #0x800
    b Lret
3:  GETI x19, DU
    mov w25, w0
    FLU w9, w25
    and w9, w9, #0xff
    cmp w9, w27
    b.ne 4f
    mov w0, #DU
    mov w1, w20
    mov w2, w25
    bl ft_wall
    cbz w0, 4f
    mov w9, #0x8800
    orr w0, w27, w9
    b Lret
4:  mov w0, w27
    bl ft_dropoff
    subs w9, w21, w0
    b.le Lret0
    orr w0, w27, w9, lsl #8
    b Lret

; ================================================================ slopes
; What one search has seen, 11 by 11 around the block: state + 1, hole (0 unknown, 1 no, 2 yes), depth
.set FTN, 11
.zerofill __DATA,__bss,ft_states,FTN*FTN*4,3
.zerofill __DATA,__bss,ft_holes,(FTN*FTN+7)&~7,3
.zerofill __DATA,__bss,ft_depth,(FTN*FTN+7)&~7,3
.zerofill __DATA,__bss,ft_origin,8,3
; ft_index(x0 P) -> w0 cell. Leaf: every search stays inside. Uses x1-x3, x16
ft_index:
    ADR x1, ft_origin
    ldr x1, [x1]
    sub x1, x0, x1              ; packed difference
    add x1, x1, #5, lsl #12
    mov x2, #5
    add x1, x1, x2, lsl #38
    asr x2, x1, #38
    ubfx x3, x1, #12, #26
    mov w0, #FTN
    madd w0, w2, w0, w3
    ret
; ft_cstate(x0 P) -> w0 state, kept
ft_cstate:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl ft_index
    ADR x1, ft_states
    add x1, x1, w0, uxtw #2
    ldr w0, [x1]
    cbnz w0, 1f
    str x1, [sp, #24]
    ldr x0, [sp, #16]
    bl _bx_get
    add w0, w0, #1
    ldr x1, [sp, #24]
    str w0, [x1]
1:  sub w0, w0, #1
    ldp x29, x30, [sp], #32
    ret
; ft_chole(w0 kind, x1 P) -> 1 when fluid falls there, kept
ft_chole:
    PRO
    mov w21, w0
    mov x19, x1
    mov x0, x19
    bl ft_index
    ADR x9, ft_holes
    add x22, x9, w0, uxtw
    ldrb w0, [x22]
    cbnz w0, 1f
    mov x0, x19
    bl ft_cstate
    mov w20, w0
    GETI x19, DD
    mov w2, w0
    mov w1, w20
    mov w0, w21
    bl ft_hole
    add w0, w0, #1
    strb w0, [x22]
1:  sub w0, w0, #1
    b Lret
; ft_slope(w0 kind, x1 P, w2 pass, w3 direction it came from, w4 state there, w5 limit) -> w0 steps to the
; nearest hole, limit when none is nearer (FlowingFluid.getSlopeDistance)
ft_slope:
    PRO 16
    mov w27, w0
    mov x19, x1
    mov w21, w2
    mov w22, w3
    mov w20, w4
    mov w23, w5                 ; lowest
    cmp w21, w23
    b.ge 9f
    mov w24, #0
1:  ADR x9, _bx_horiz
    ldrb w25, [x9, w24, uxtw]
    cmp w25, w22
    b.eq 8f
    NB x26, x19, w25
    mov x0, x26
    bl ft_cstate
    str w0, [sp]
    mov w3, w0
    mov w0, w27
    mov w1, w25
    mov w2, w20
    bl ft_maybe
    cbz w0, 8f
    ldr w0, [sp]
    orr w1, w27, #0x100
    bl ft_holdthis
    cbz w0, 8f
    mov w0, w27
    mov x1, x26
    bl ft_chole
    cbnz w0, 7f
    add w9, w21, #1
    cmp w9, w23
    b.ge 8f
    mov w0, w27
    bl ft_dropoff
    cmp w21, w1
    b.ge 8f
    mov x0, x26
    bl ft_index
    ADR x9, ft_depth
    ldrb w10, [x9, w0, uxtw]
    cmp w10, w21
    b.ls 8f
    strb w21, [x9, w0, uxtw]
    mov w0, w27
    mov x1, x26
    add w2, w21, #1
    eor w3, w25, #1
    ldr w4, [sp]
    mov w5, w23
    bl ft_slope
    cmp w0, w23
    csel w23, w0, w23, lt
8:  add w24, w24, #1
    cmp w24, #4
    b.lo 1b
9:  mov w0, w23
    b Lret
7:  mov w0, w21
    b Lret
; ft_targets(w0 kind, x1 P, w2 state, x3 out u32[4] by direction - 2): fluid each side gets | 1 << 31, 0 none
; (FlowingFluid.getSpread)
ft_targets:
    PRO 32
    mov w27, w0
    mov x19, x1
    mov w20, w2
    mov x21, x3
    stp xzr, xzr, [x21]
    mov w22, #1000              ; lowest
    mov w23, #0
    str wzr, [sp, #8]           ; nothing kept yet
1:  ADR x9, _bx_horiz
    ldrb w24, [x9, w23, uxtw]
    NB x25, x19, w24
    GET x25
    mov w26, w0
    mov w0, w27
    mov w1, w24
    mov w2, w20
    mov w3, w26
    bl ft_maybe
    cbz w0, 8f
    mov w0, w27
    mov x1, x25
    mov w2, w26
    bl ft_new
    str w0, [sp]
    mov w1, w0
    mov w0, w26
    bl ft_holdthis
    cbz w0, 8f
    ldr w9, [sp, #8]
    cbnz w9, 2f
    mov w9, #1
    str w9, [sp, #8]
    ADR x9, ft_origin
    str x19, [x9]
    ADR x0, ft_states
    mov w1, #0
    mov x2, #FTN*FTN*4
    bl _memset
    ADR x0, ft_holes
    mov w1, #0
    mov x2, #FTN*FTN
    bl _memset
2:  mov w0, w27
    mov x1, x25
    bl ft_chole
    eor w10, w0, #1
    cbnz w0, 3f                 ; distance 0
    cbz w22, 3f                 ; 1: a hole was nearer
    ADR x0, ft_depth
    mov w1, #0xff
    mov x2, #FTN*FTN
    bl _memset
    mov x0, x25
    bl ft_index
    ADR x9, ft_depth
    strb wzr, [x9, w0, uxtw]
    add w5, w22, #1
    mov w9, #1000
    cmp w5, w9
    csel w5, w5, w9, lt
    mov w0, w27
    mov x1, x25
    mov w2, #1
    eor w3, w24, #1
    mov w4, w26
    bl ft_slope
    mov w10, w0
3:  cmp w10, w22
    b.gt 8f
    b.eq 4f
    stp xzr, xzr, [x21]
4:  mov w22, w10
    FLU w0, w26
    mov x1, x25
    ldr w2, [sp]
    mov w3, w24
    bl ft_replaced
    cbz w0, 8f
    ldr w9, [sp]
    orr w9, w9, #1<<31          ; taken, whatever it is
    sub w10, w24, #2
    str w9, [x21, w10, uxtw #2]
8:  add w23, w23, #1
    cmp w23, #4
    b.lo 1b
    b Lret
; ft_replaced(w0 fluid there, x1 P, w2 new fluid, w3 direction) -> FluidState.canBeReplacedWith
ft_replaced:
    PRO
    and w9, w0, #0xff
    cbz w9, Lret1
    and w10, w2, #0xff
    cmp w9, #1
    b.ne 1f
    cmp w3, #DD                 ; water: by lava from above
    b.ne Lret0
    cmp w10, #1
    cset w0, ne
    b Lret
1:  cmp w10, #1                 ; lava: by water where it is high
    b.ne Lret0
    mov w19, w0
    mov x0, x1
    mov w1, w19
    bl ft_height
    LF s1, 0.44444445
    fcmp s0, s1
    cset w0, ge
    b Lret
; ft_height(x0 P, w1 fluid there) -> s0 FluidState.getHeight
ft_height:
    PRO
    mov w20, w1
    GETI x0, DU
    FLU w9, w0
    eor w9, w9, w20
    tst w9, #0xff
    fmov s0, #1.0
    b.eq Lret
    ubfx w9, w20, #8, #7
    scvtf s0, w9
    fmov s1, #9.0
    fdiv s0, s0, s1
    b Lret

; ================================================================ spreading
; ft_to(w0 kind, x1 P, w2 state there, w3 direction it flowed, w4 fluid): FlowingFluid.spreadTo
ft_to:
    PRO
    mov w27, w0
    mov x19, x1
    mov w20, w2
    mov w21, w3
    mov w22, w4
    cmp w27, #2
    b.ne 2f
    cmp w21, #DD
    b.ne 2f
    BNFTAG w20, water, 2f
    ; lava from above turns water into stone
    BNISA w20, Liquid, 1f
    DEFN w1, stone
    mov x0, x19
    bl _bx_set3
1:  mov x0, x19
    mov w1, #1501
    mov w2, #0
    bl _bx_levent
    b Lret
2:  mov w0, w20
    bl _bx_container
    cbz w0, 3f
    mov x0, x19
    mov w1, w20
    mov w2, w22
    mov w3, #0
    bl _bx_placeliquid
    b Lret
3:  BSF w20, SF_AIR, 5f
    cmp w27, #2
    b.ne 4f
    mov x0, x19
    mov w1, #1501
    mov w2, #0
    bl _bx_levent
4:  mov x0, x19
    mov w1, #1
    bl _bx_destroy
5:  mov w0, w22
    bl _bx_legacy
    mov w1, w0
    mov x0, x19
    bl _bx_set3
    b Lret
; ft_sides(w0 kind, x1 P, w2 state, w3 fluid): spreadToSides
ft_sides:
    PRO 16
    mov w27, w0
    mov x19, x1
    mov w20, w2
    mov w21, w3
    tbnz w21, #15, 1f           ; falling: always
    bl ft_dropoff
    ubfx w9, w21, #8, #7
    cmp w9, w0
    b.le Lret
1:  mov w0, w27
    mov x1, x19
    mov w2, w20
    mov x3, sp
    bl ft_targets
    mov w22, #0
2:  ldr w23, [sp, w22, uxtw #2]
    cbz w23, 3f
    add w24, w22, #2
    NB x25, x19, w24
    GET x25
    mov w2, w0
    mov w0, w27
    mov x1, x25
    mov w3, w24
    and w4, w23, #0x7fffffff
    bl ft_to
3:  add w22, w22, #1
    cmp w22, #4
    b.lo 2b
    b Lret
; ft_spread(w0 kind, x1 P, w2 state, w3 fluid): FlowingFluid.spread
ft_spread:
    PRO
    mov w27, w0
    mov x19, x1
    mov w20, w2
    mov w21, w3
    cbz w21, Lret
    NBI x22, x19, DD
    GET x22
    mov w23, w0
    mov w0, w27
    mov w1, #DD
    mov w2, w20
    mov w3, w23
    bl ft_maybe
    cbz w0, 3f
    mov w0, w27
    mov x1, x22
    mov w2, w23
    bl ft_new
    mov w24, w0
    FLU w0, w23
    mov x1, x22
    mov w2, w24
    mov w3, #DD
    bl ft_replaced
    cbz w0, 3f
    mov w0, w23
    mov w1, w24
    bl ft_holdthis
    cbz w0, 3f
    mov w0, w27
    mov x1, x22
    mov w2, w23
    mov w3, #DD
    mov w4, w24
    bl ft_to
    ; between three sources it goes to the sides as well
    mov w24, #DN
    mov w25, #0
    orr w26, w27, #0x800
2:  GETN x19, w24
    FLU w9, w0
    cmp w9, w26
    cinc w25, w25, eq
    add w24, w24, #1
    cmp w24, #6
    b.lo 2b
    cmp w25, #3
    b.lt Lret
    b 4f
3:  lsr w9, w21, #8
    cmp w9, #8
    b.eq 4f
    mov w0, w27
    mov w1, w20
    mov w2, w23
    bl ft_hole
    cbnz w0, Lret
4:  mov w0, w27
    mov x1, x19
    mov w2, w20
    mov w3, w21
    bl ft_sides
    b Lret
; _bx_fluidtick(x0 P): FlowingFluid.tick of the fluid there
FN _bx_fluidtick
    PRO
    mov x19, x0
    GET x19
    mov w20, w0
    FLU w21, w20
    cbz w21, Lret
    and w27, w21, #0xff
    lsr w9, w21, #8
    cmp w9, #8
    b.eq 5f
    mov w0, w27
    mov x1, x19
    mov w2, w20
    bl ft_new
    mov w22, w0
    mov w0, w27
    bl _bx_fluiddelay
    mov w23, w0
    ; lava that rises takes four times as long, three times out of four
    cmp w27, #2
    b.ne 1f
    cbz w22, 1f
    orr w9, w21, w22
    tbnz w9, #15, 1f
    mov x0, x19
    mov w1, w22
    bl ft_height
    str s0, [sp, #-16]!
    mov x0, x19
    mov w1, w21
    bl ft_height
    ldr s1, [sp], #16
    fcmp s1, s0
    b.le 1f
    mov w1, #4
    bl _bx_rand
    cbz w0, 1f
    lsl w23, w23, #2
1:  cbnz w22, 2f
    mov w21, #0
    ldr w20, [x28, #BX_AIRST]
    mov x0, x19
    mov w1, w20
    bl _bx_set3
    b 5f
2:  cmp w22, w21
    b.eq 5f
    mov w21, w22
    mov w0, w21
    bl _bx_legacy
    mov w20, w0
    mov x0, x19
    mov w1, w20
    bl _bx_set3
    mov x0, x19
    mov w1, w27
    mov w2, w23
    bl _bx_ftick
5:  mov w0, w27
    mov x1, x19
    mov w2, w20
    mov w3, w21
    bl ft_spread
    b Lret
; _blk_fluid(LVL*, w1 x, w2 y, w3 z, w4 1 water 2 lava): a fluid tick is due. Slot 2 of _lvl_hooks.
FN _blk_fluid
    BXENTER
    PK x19, w1, w2, w3
    mov w20, w4
    GET x19
    FLU w9, w0
    and w9, w9, #0xff
    cmp w9, w20
    b.ne 1f
    mov x0, x19
    bl _bx_fluidtick
1:  LEAVE

; ================================================================ liquid blocks and waterlogging
; _bx_liquidchanged(x0 P, w1 state): LiquidBlock.onPlace and neighborChanged: harden, or a tick and a column
FN _bx_liquidchanged
    PRO
    ARGS
    mov x0, x19
    mov w1, w20
    bl ft_flows
    cbz w0, 1f
    FLU w21, w20
    and w0, w21, #0xff
    bl _bx_fluiddelay
    mov w2, w0
    and w1, w21, #0xff
    mov x0, x19
    bl _bx_ftick
1:  mov w0, w20
    bl _bx_canbubble
    cbz w0, Lret
    GETI x19, DD
    mov w2, w0
    mov x0, x19
    mov w1, w20
    bl _bx_trybubble
    b Lret
; ft_flows(x0 P, w1 state) -> 1 when it stays liquid (LiquidBlock.shouldSpreadLiquid)
ft_flows:
    PRO
    ARGS
    FLU w21, w20
    and w9, w21, #0xff
    cmp w9, #1
    b.eq 5f
    cmp w9, #2
    b.ne Lret1
    GETI x19, DD
    BLKOF w9, w0
    NBLK w10, soul_soil
    cmp w9, w10
    cset w22, eq
    ADR x23, ft_flowdirs
1:  ldrb w24, [x23], #1
    cmp w24, #0xff
    b.eq Lret1
    GETN x19, w24
    mov w25, w0
    BFTAG w25, water, 2f
    cbz w22, 1b
    BNEB w25, blue_ice, 1b
    DEFN w1, basalt
    b 3f
2:  GET x19
    FLU w9, w0
    lsr w9, w9, #8
    DEFN w1, obsidian
    DEFN w10, cobblestone
    cmp w9, #8
    csel w1, w1, w10, eq
3:  mov x0, x19
    bl _bx_set3
    mov x0, x19
    mov w1, #1501
    mov w2, #0
    bl _bx_levent
    b Lret0
5:  mov w24, #DN                ; water beside blue ice freezes
6:  GETN x19, w24
    BEQB w0, blue_ice, 7f
    add w24, w24, #1
    cmp w24, #6
    b.lo 6b
    b Lret1
7:  DEFN w1, brittle_ice
    mov x0, x19
    bl _bx_set3
    b Lret0
.section __TEXT,__const
ft_flowdirs: .byte DU, DN, DS, DW, DE, 0xff     ; opposite of LiquidBlock.POSSIBLE_FLOW_DIRECTIONS
.text
.p2align 2

; _bx_placeliquid(x0 P, w1 state, w2 fluid, w3 creative) -> 1 placed (SimpleWaterloggedBlock.placeLiquid and the
; overrides of candles, campfires and dried ghasts)
FN _bx_placeliquid
    PRO
    ARGS
    mov w23, w3
    mov w0, w20
    mov w1, w21
    mov w2, w23
    bl _bx_canplaceliq
    cbz w0, Lret0
    GP w20, waterlogged
    cbnz w0, Lret0              ; full already, or no such property
    mov w24, w20
    SP w24, waterlogged, #1
    BISA w20, Candle, 1f
    mov w25, #SND_entity_generic_extinguish_fire
    BISA w20, Campfire, 2f
    b 3f
1:  mov w25, #SND_block_candle_extinguish
2:  GP w20, lit
    cmp w0, #1
    b.ne 3f
    SP w24, lit, #0
    mov x0, x19
    mov w1, w25
    bl _bx_snd
    GEV x19, block_change
3:  mov x0, x19
    mov w1, w24
    bl _bx_set3
    mov x0, x19
    mov w1, #1
    mov w2, #5
    bl _bx_ftick
    BNISA w20, DriedGhast, Lret1
    mov x0, x19
    mov w1, #SND_block_dried_ghast_place_in_water
    bl _bx_snd
    b Lret1
; _bx_pickup(x0 P, w1 state, w2 creative) -> 1 when a bucket or sponge took something (BucketPickup.pickupBlock)
FN _bx_pickup
    PRO
    ARGS
    BNISA w20, Liquid, 1f
    GP w20, level
    cbnz w0, Lret0
    b 3f
1:  BEH x9, w20
    ldrh w9, [x9, #BH_IFACE]
    tbz w9, #BI_WATERLOG, 2f
    GP w20, waterlogged
    tbnz w0, #31, 2f
    cbz w0, Lret0
    BNISA w20, Barrier, 11f
    cbz w21, Lret0
11: mov w1, w20
    SP w1, waterlogged, #0
    mov x0, x19
    mov w1, w1
    bl _bx_set3
    mov x0, x19
    mov w1, w20
    bl _bx_survive
    cbnz w0, Lret1
    mov x0, x19
    mov w1, #1
    bl _bx_destroy
    b Lret1
2:  BEQB w20, bubble_column, 3f
    BNEB w20, powder_snow, Lret0
3:  ldr w1, [x28, #BX_AIRST]
    mov x0, x19
    mov w2, #11
    bl _bx_set
    BNEB w20, powder_snow, Lret1
    mov x0, x19
    mov w1, #2001
    mov w2, w20
    bl _bx_levent
    b Lret1

; ================================================================ lava sets things on fire
; _bx_lavarandom(x0 P): LavaFluid.randomTick
FN _bx_lavarandom
    PRO
    mov x19, x0
    mov w1, #GR_FIRETICK
    bl _bx_rule
    cbz w0, Lret
    mov w1, #3
    bl _bx_rand
    mov w21, w0
    cbz w21, 5f
    mov x22, x19
1:  mov w2, #1
    bl ft_jitter
    mov x22, x0
    bl _bx_loaded
    cbz w0, Lret
    GET x22
    mov w23, w0
    BNSF w23, SF_AIR, 4f
    mov w24, #0
2:  NB x0, x22, w24
    bl ft_flammable
    cbnz w0, 3f
    add w24, w24, #1
    cmp w24, #6
    b.lo 2b
    subs w21, w21, #1
    b.ne 1b
    b Lret
3:  mov x0, x22
    bl _bx_fireat
    mov w1, w0
    mov x0, x22
    bl _bx_set3
    b Lret
4:  BTAG w23, blocks_lava_fire_spread, Lret
    subs w21, w21, #1
    b.ne 1b
    b Lret
5:  mov w21, #3
6:  mov x22, x19
    mov w2, #0
    bl ft_jitter
    mov x23, x0
    bl _bx_loaded
    cbz w0, Lret
    GETI x23, DU
    BNSF w0, SF_AIR, 7f
    mov x0, x23
    bl ft_flammable
    cbz w0, 7f
    mov x0, x23
    bl _bx_fireat
    mov w1, w0
    NBI x0, x23, DU
    bl _bx_set3
7:  subs w21, w21, #1
    b.ne 6b
    b Lret
ft_jitter:                      ; (x22 P, w2 up) -> x0 P moved up to one block along x and z
    PRO
    mov w25, w2
    mov w1, #3
    bl _bx_rand
    sub w26, w0, #1
    mov w1, #3
    bl _bx_rand
    sub w3, w0, #1
    mov x0, x22
    mov w1, w26
    mov w2, w25
    bl _bx_offs
    b Lret
ft_flammable:                   ; (x0 P) -> LavaFluid.isFlammable
    PRO
    mov x19, x0
    bl _bx_loaded
    cbz w0, Lret0
    GET x19
    FLGS w9, w0
    tst w9, #SF_BURNS
    cset w0, ne
    b Lret
EXITS
