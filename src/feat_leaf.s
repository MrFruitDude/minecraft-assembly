; Foliage of trees. After reference/horizon crates/horizon-world/src/worldgen/tree/foliage.rs.
; Placers: (w0 offset), with TR_PX.. the attachment, TR_DBL, TR_ROFF, TR_FH, TR_LR. Registers: treepriv.inc.
.include "treepriv.inc"
.text

.macro FT name, fn
    TYP "\name\()_foliage_placer", \fn
.endm
    .section __DATA,__const
    .p2align 3
tf_types:
    FT blob, fc_blob
    FT fancy, fc_fancy
    FT bush, fc_bush
    FT jungle, fc_jungle
    FT acacia, fc_acacia
    FT dark_oak, fc_darkoak
    FT spruce, fc_spruce
    FT pine, fc_pine
    FT mega_pine, fc_megapine
    FT random_spread, fc_spread
    FT cherry, fc_cherry
    FT poplar, fc_poplar
    TYPEND

; Compile functions: (x0 TC*, x1 JN*, x2 DD*)
.macro FCIN place, skip
    ENTER
    mov x21, x0
    mov x20, x1
    mov x19, x2
    ADR x9, \place
    ADR x10, \skip
    str x9, [x21, #TC_LEAF]
    str x10, [x21, #TC_SKIP]
.endm
.macro FCIP key, at
    JARG x19, x20, "\key"
    bl _fc_int
    str x0, [x21, #\at]
.endm
.macro FCI key
    JGET x20, "\key", _jd_i32
    str w0, [x21, #TC_FI]
.endm
.macro FCF key, n
    JGET x20, "\key", _jd_f32
    str s0, [x21, #TC_FF+4*\n]
.endm
.macro FCKIND k
    mov w9, #\k
    str w9, [x21, #TC_FKIND]
.endm
fc_blob:
    FCIN tf_blob, ts_blob
    FCI "height"
    LEAVE
fc_fancy:
    FCIN tf_fancy, ts_fancy
    FCI "height"
    LEAVE
fc_bush:
    FCIN tf_bush, ts_bush
    FCI "height"
    LEAVE
fc_jungle:
    FCIN tf_jungle, ts_mega
    FCI "height"
    LEAVE
fc_acacia:
    FCIN tf_acacia, ts_acacia
    LEAVE
fc_darkoak:
    FCIN tf_darkoak, ts_darkoak
    mov w9, #4
    str w9, [x21, #TC_FI]
    LEAVE
fc_spruce:
    FCIN tf_spruce, ts_corner
    FCIP "trunk_height", TC_HEIGHTP
    FCKIND FK_SPRUCE
    LEAVE
fc_pine:
    FCIN tf_pine, ts_corner
    FCIP "height", TC_HEIGHTP
    FCKIND FK_PINE
    LEAVE
fc_megapine:
    FCIN tf_megapine, ts_mega
    FCIP "crown_height", TC_HEIGHTP
    LEAVE
fc_spread:
    FCIN tf_spread, ts_corner
    FCIP "foliage_height", TC_HEIGHTP
    FCI "leaf_placement_attempts"
    LEAVE
fc_cherry:
    FCIN tf_cherry, ts_cherry
    FCIP "height", TC_HEIGHTP
    FCF "wide_bottom_layer_hole_chance", 0
    FCF "corner_hole_chance", 1
    FCF "hanging_leaves_chance", 2
    FCF "hanging_leaves_extension_chance", 3
    LEAVE
fc_poplar:
    FCIN tf_poplar, ts_poplar
    FCIP "height", TC_HEIGHTP
    FCF "side_hole_chance", 0
    LEAVE

; _tr_leafcomp(x0 TC*, x1 JN*, x2 DD*)
FN _tr_leafcomp
    ENTER
    mov x21, x0
    mov x20, x1
    mov x19, x2
    FCIP "radius", TC_RADIUS
    FCIP "offset", TC_OFFSET
    mov x0, x21
    mov x1, x20
    mov x2, x19
    ADR x3, tf_types
    CSTR x4, "foliage placer"
    bl _tr_kind
    LEAVE

; ---------------------------------------------------------------------------------------------------
; Leaves
; ---------------------------------------------------------------------------------------------------

; tl_leaf(w1, w2, w3) -> w0 1 placed (tryPlaceLeaf)
tl_leaf:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    GETF
    tbnz w9, #12, 8f                ; SFL_PERSISTENT
    mov w10, #(SFL_AIR | SFL_TREEREPL)
    tst w9, w10
    b.eq 8f
    str w9, [sp, #28]
    mov x0, x19
    mov x1, x20
    ldr x2, [x21, #TC_LEAFP]
    ldp w3, w4, [sp, #16]
    ldr w5, [sp, #24]
    bl _fe_state
    ldr w1, [sp, #28]
    ubfx w1, w1, #7, #1             ; SFL_WATERSRC
    bl _tr_wet
    mov w4, w0
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    add x0, x22, #TR_LEAVES
    bl _tr_set
    mov w0, #1
    ldp x29, x30, [sp], #32
    ret
8:  mov w0, #0
    ldp x29, x30, [sp], #32
    ret

; tl_row(w0 radius, w1 y): a square of leaves around TR_PX.. without what the corner rule leaves out
; (placeLeavesRow). Rules: (w1 dx, w2 y, w3 dz, w4 radius, w5 double, w6 and w7 dx and dz with their signs) -> w0 1
; skip; dx and dz count from the nearer half of a double trunk.
tl_row:
    ENTER
    mov w23, w0
    mov w24, w1
    neg w25, w23
    ldr w9, [x22, #TR_DBL]
    add w27, w23, w9
1:  cmp w25, w27
    b.gt 9f
    neg w26, w23
2:  cmp w26, w27
    b.gt 8f
    mov w6, w25
    mov w7, w26
    cmp w25, #0
    cneg w1, w25, mi
    cmp w26, #0
    cneg w3, w26, mi
    ldr w5, [x22, #TR_DBL]
    cbz w5, 3f
    subs w9, w25, #1
    cneg w9, w9, mi
    cmp w1, w9
    csel w1, w1, w9, lt
    subs w9, w26, #1
    cneg w9, w9, mi
    cmp w3, w9
    csel w3, w3, w9, lt
3:  mov w2, w24
    mov w4, w23
    ldr x16, [x21, #TC_SKIP]
    blr x16
    cbnz w0, 7f
    ldp w1, w2, [x22, #TR_PX]
    ldr w3, [x22, #TR_PZ]
    add w1, w1, w25
    add w2, w2, w24
    add w3, w3, w26
    bl tl_leaf
7:  add w26, w26, #1
    b 2b
8:  add w25, w25, #1
    b 1b
9:  LEAVE

; ---- corner rules ----
.macro ISCORNER else                ; goes on at a corner
    cmp w1, w4
    ccmp w3, w4, #0, eq
    b.ne \else
.endm
ts_blob:
    ISCORNER 8f
    mov w8, w2
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    BOUND 2                         ; keeps w8
    ldp x29, x30, [sp], #16
    cmp w0, #0
    ccmp w8, #0, #4, ne
    cset w0, eq
    ret
ts_bush:
    ISCORNER 8f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    BOUND 2
    ldp x29, x30, [sp], #16
    cmp w0, #0
    cset w0, eq
    ret
8:  mov w0, #0
    ret
ts_fancy:
    scvtf s0, w1
    scvtf s1, w3
    fmov s2, #0.5
    fadd s0, s0, s2
    fadd s1, s1, s2
    fmul s0, s0, s0
    fmul s1, s1, s1
    fadd s0, s0, s1
    mul w9, w4, w4
    scvtf s1, w9
    fcmp s0, s1
    cset w0, gt
    ret
ts_acacia:
    cbnz w2, ts_corner
    cmp w1, #0
    ccmp w3, #0, #4, ne
    b.eq 8b
    cmp w1, #1
    ccmp w3, #1, #0, le
    cset w0, gt
    ret
ts_corner:
    ISCORNER 8b
    cmp w4, #0
    cset w0, gt
    ret
ts_mega:
    add w9, w1, w3
    cmp w9, #7
    b.ge 1f
    mul w9, w1, w1
    madd w9, w3, w3, w9
    mul w10, w4, w4
    cmp w9, w10
    b.gt 1f
    mov w0, #0
    ret
1:  mov w0, #1
    ret
ts_darkoak:
    ; the middle row of a double trunk loses its four outer corners
    cbnz w2, 2f
    cbz w5, 3f
    neg w9, w4
    cmp w6, w9
    ccmp w6, w4, #0, ne             ; dx = -r or dx >= r
    b.lt 3f
    cmp w7, w9
    ccmp w7, w4, #0, ne
    b.lt 3f
    mov w0, #1
    ret
2:  cmn w2, #1
    b.ne 21f
    cbnz w5, 3f
    ISCORNER 3f
    mov w0, #1
    ret
21: cmp w2, #1
    b.ne 3f
    add w9, w1, w3
    lsl w10, w4, #1
    sub w10, w10, #2
    cmp w9, w10
    cset w0, gt
    ret
3:  mov w0, #0
    ret
ts_cherry:
    mov w8, #0
    cmp w1, w4
    ccmp w3, w4, #0, eq
    cset w8, eq                     ; corner
    cmn w2, #1
    b.ne 1f
    cmp w1, w4
    ccmp w3, w4, #4, ne
    b.ne 1f
    RFLOAT
    ldr s1, [x21, #TC_FF]
    fcmp s0, s1
    b.mi 5f
1:  cmp w4, #2
    b.le 2f
    cbnz w8, 5f
    add w9, w1, w3
    lsl w10, w4, #1
    sub w10, w10, #2
    cmp w9, w10
    b.gt 3f
    b 6f
2:  cbz w8, 6f
3:  RFLOAT
    ldr s1, [x21, #TC_FF+4]
    fcmp s0, s1
    b.mi 5f
6:  mov w0, #0
    ret
5:  mov w0, #1
    ret

; ---- placers ----
; w23 offset, w24 foliage height, w25 leaf radius, w26 radius offset
.macro TFIN locals=0
    ENTER \locals
    mov w23, w0
    ldp w24, w25, [x22, #TR_FH]
    ldr w26, [x22, #TR_ROFF]
.endm
.macro LIFT                         ; the rows count from the attachment moved up by the offset
    ldr w9, [x22, #TR_PY]
    add w9, w9, w23
    str w9, [x22, #TR_PY]
.endm

tf_blob:
    TFIN
    mov w27, w23
1:  sub w9, w23, w24
    cmp w27, w9
    b.lt 9f
    add w9, w27, w27, lsr #31
    add w0, w25, w26
    sub w0, w0, #1
    subs w0, w0, w9, asr #1
    csel w0, w0, wzr, gt
    mov w1, w27
    bl tl_row
    sub w27, w27, #1
    b 1b
9:  LEAVE

tf_fancy:
    TFIN
    mov w27, w23
1:  sub w9, w23, w24
    cmp w27, w9
    b.lt 9f
    ccmp w27, w23, #4, ne
    cinc w0, w25, ne
    mov w1, w27
    bl tl_row
    sub w27, w27, #1
    b 1b
9:  LEAVE

tf_bush:
    TFIN
    mov w27, w23
1:  sub w9, w23, w24
    cmp w27, w9
    b.lt 9f
    add w0, w25, w26
    sub w0, w0, #1
    sub w0, w0, w27
    mov w1, w27
    bl tl_row
    sub w27, w27, #1
    b 1b
9:  LEAVE

tf_acacia:
    TFIN
    LIFT
    add w0, w25, w26
    mvn w1, w24                     ; -1 - height
    bl tl_row
    sub w0, w25, #1
    neg w1, w24
    bl tl_row
    add w0, w25, w26
    sub w0, w0, #1
    mov w1, #0
    bl tl_row
    LEAVE

; locals: radius, its limit, what it falls back to
tf_spruce:
    TFIN 16
    BOUND 2
    mov w9, #1
    stp w0, w9, [sp]
    str wzr, [sp, #8]
    mov w27, w23
1:  cmn w27, w24
    b.mi 9f
    ldr w0, [sp]
    mov w1, w27
    bl tl_row
    ldp w9, w10, [sp]
    cmp w9, w10
    b.lt 2f
    ldr w9, [sp, #8]
    mov w11, #1
    str w11, [sp, #8]
    add w10, w10, #1
    add w11, w25, w26
    cmp w10, w11
    csel w10, w10, w11, lt
    stp w9, w10, [sp]
    b 3f
2:  add w9, w9, #1
    str w9, [sp]
3:  sub w27, w27, #1
    b 1b
9:  LEAVE

tf_pine:
    TFIN 16
    str wzr, [sp]
    mov w27, w23
1:  sub w9, w23, w24
    cmp w27, w9
    b.lt 9f
    ldr w0, [sp]
    mov w1, w27
    bl tl_row
    ldr w9, [sp]
    sub w10, w23, w24
    add w10, w10, #1
    cmp w9, #1
    ccmp w27, w10, #0, ge
    b.ne 2f
    sub w9, w9, #1
    b 3f
2:  add w10, w25, w26
    cmp w9, w10
    cinc w9, w9, lt
3:  str w9, [sp]
    sub w27, w27, #1
    b 1b
9:  LEAVE

; locals: the radius before, y of the attachment
tf_megapine:
    TFIN 16
    ldr w9, [x22, #TR_PY]
    stp wzr, w9, [sp]
    sub w27, w9, w24
    add w27, w27, w23
1:  ldr w9, [sp, #4]
    add w10, w9, w23
    cmp w27, w10
    b.gt 9f
    sub w9, w9, w27
    scvtf s0, w9
    scvtf s1, w24
    fdiv s0, s0, s1
    fmov s1, #3.5
    fmul s0, s0, s1
    fcvtms w10, s0
    add w10, w10, w25
    add w10, w10, w26               ; smooth
    ldr w11, [sp]
    str w10, [sp]
    mov w0, w10
    cmp w9, #0
    ccmp w10, w11, #0, gt
    b.ne 2f
    tbnz w27, #0, 2f
    add w0, w0, #1
2:  str w27, [x22, #TR_PY]
    mov w1, #0
    bl tl_row
    add w27, w27, #1
    b 1b
9:  LEAVE

tf_jungle:
    TFIN
    ldr w9, [x22, #TR_DBL]
    cbnz w9, 0f
    BOUND 2
    add w24, w0, #1
0:  mov w27, w23
1:  sub w9, w23, w24
    cmp w27, w9
    b.lt 9f
    add w0, w25, w26
    add w0, w0, #1
    sub w0, w0, w27
    mov w1, w27
    bl tl_row
    sub w27, w27, #1
    b 1b
9:  LEAVE

tf_darkoak:
    TFIN
    LIFT
    add w0, w25, #2
    mov w1, #-1
    bl tl_row
    ldr w9, [x22, #TR_DBL]
    cbz w9, 1f
    add w0, w25, #3
    mov w1, #0
    bl tl_row
    add w0, w25, #2
    mov w1, #1
    bl tl_row
    mov x0, x20
    bl _wr_bool
    cbz w0, 9f
    mov w0, w25
    mov w1, #2
    bl tl_row
    LEAVE
1:  add w0, w25, #1
    mov w1, #0
    bl tl_row
9:  LEAVE

tf_spread:
    TFIN 16
    ldr w27, [x21, #TC_FI]
1:  cbz w27, 9f
.irp c, 0, 1, 2
.if \c == 1
    mov w1, w24
.else
    mov w1, w25
.endif
    mov x0, x20
    bl _dk_bound                    ; keeps w1
    mov w23, w0
    mov x0, x20
    bl _dk_bound
    sub w0, w23, w0
    str w0, [sp, #4*\c]
.endr
    ldp w1, w2, [x22, #TR_PX]
    ldr w3, [x22, #TR_PZ]
    ldp w9, w10, [sp]
    ldr w11, [sp, #8]
    add w1, w1, w9
    add w2, w2, w10
    add w3, w3, w11
    bl tl_leaf
    sub w27, w27, #1
    b 1b
9:  LEAVE

tf_cherry:
    TFIN
    LIFT
    add w25, w25, w26
    sub w25, w25, #1                ; radius
    sub w0, w25, #2
    sub w1, w24, #3
    bl tl_row
    sub w0, w25, #1
    sub w1, w24, #4
    bl tl_row
    sub w27, w24, #5
1:  tbnz w27, #31, 2f
    mov w0, w25
    mov w1, w27
    bl tl_row
    sub w27, w27, #1
    b 1b
2:  mov w0, w25
    mov w1, #-1
    bl tl_hang
    sub w0, w25, #1
    mov w1, #-2
    bl tl_hang
    LEAVE

; tl_hang(w0 radius, w1 y): a row with leaves hanging from its edge (placeLeavesRowWithHangingLeavesBelow)
tl_hang:
    ENTER 32
    mov w23, w0
    mov w24, w1
    bl tl_row
    mov w25, #0
1:  ADR x9, _tr_horiz
    add x9, x9, w25, uxtw
    ldrb w10, [x9]                  ; along
    str w10, [sp]
    mov w4, w10
    ADR x11, tl_right
    ldrb w12, [x11, w10, uxtw]      ; to the edge: clockwise
    ADR x9, _tr_steps
    ldr w13, [x22, #TR_DBL]
    tst w12, #1                     ; east and south reach one further beside a double trunk
    csel w13, w13, wzr, ne
    add w13, w13, w23
    add x11, x9, w12, uxtw #2
    ldrsb w14, [x11]
    ldrsb w15, [x11, #2]
    ldp w1, w2, [x22, #TR_PX]
    ldr w3, [x22, #TR_PZ]
    add w2, w2, w24
    sub w2, w2, #1
    madd w1, w14, w13, w1
    madd w3, w15, w13, w3
    add x11, x9, w10, uxtw #2
    ldrsb w14, [x11]
    ldrsb w15, [x11, #2]
    msub w1, w14, w23, w1
    msub w3, w15, w23, w3
    stp w1, w2, [sp, #4]
    str w3, [sp, #12]
    neg w26, w23
    ldr w9, [x22, #TR_DBL]
    add w27, w23, w9
2:  cmp w26, w27
    b.ge 5f
    add x0, x22, #TR_LEAVES
    ldp w1, w2, [sp, #4]
    ldr w3, [sp, #12]
    add w2, w2, #1
    bl _ps_has
    cbz w0, 4f
    ldp w1, w2, [sp, #4]
    ldr w3, [sp, #12]
    ldr s8, [x21, #TC_FF+8]
    bl tl_extend
    cbz w0, 4f
    ldp w1, w2, [sp, #4]
    ldr w3, [sp, #12]
    sub w2, w2, #1
    ldr s8, [x21, #TC_FF+12]
    bl tl_extend
4:  ldp w1, w2, [sp, #4]
    ldr w3, [sp, #12]
    ldr w4, [sp]
    bl _tr_step
    stp w1, w2, [sp, #4]
    str w3, [sp, #12]
    add w26, w26, #1
    b 2b
5:  add w25, w25, #1
    cmp w25, #4
    b.ne 1b
    LEAVE
; tl_extend(w1, w2, w3, s8 chance) -> w0 1 placed: less than 7 from the log below the attachment (tryPlaceExtension)
tl_extend:
    ldp w9, w10, [x22, #TR_PX]
    ldr w11, [x22, #TR_PZ]
    sub w10, w10, #1
    subs w9, w9, w1
    cneg w9, w9, mi
    subs w10, w10, w2
    cneg w10, w10, mi
    subs w11, w11, w3
    cneg w11, w11, mi
    add w9, w9, w10
    add w9, w9, w11
    cmp w9, #7
    b.ge 1f
    RFLOAT
    fcmp s0, s8
    b.le tl_leaf
1:  mov w0, #0
    ret

tf_poplar:
    TFIN
    mov x0, x20
    bl _wr_bool
    str w0, [x22, #TR_POPLAR]
    LIFT
    add w25, w25, w26
    sub w25, w25, #1                ; radius
.irp k, 1, 2, 3
.if \k == 1
    sub w0, w25, #2
.else
    sub w0, w25, #1
.endif
    sub w1, w24, #\k
    bl tl_row
.endr
    sub w27, w24, #4
1:  cmp w27, #1
    b.lt 2f
    mov w0, w25
    mov w1, w27
    bl tl_row
    sub w27, w27, #1
    b 1b
2:  mov w0, w25
    sub w1, w24, #4
    bl tl_core
    sub w0, w25, #1
    mov w1, #0
    bl tl_row
    sub w0, w25, #2                 ; 1 or 2
    mov w9, #2
    cmp w0, w9
    csel w0, w0, w9, lt
    cmp w0, #1
    csinc w0, w0, wzr, gt
    mov w1, #-1
    bl tl_row
    LEAVE

; tl_cut(w6 dx, w7 dz, w4 radius, w2 y) -> w8 how much a corner loses, w10 1 in the two rows at the top. Uses
; w9, w11, w12
tl_cut:
    ldr w9, [x22, #TR_FH]
    sub w9, w9, w2
    sub w9, w9, #1
    cmp w9, #2
    cset w10, lo                    ; height-1 or height-2
    ; the small corners: both signs equal, or different without the flip
    ldr w9, [x22, #TR_POPLAR]
    cmp w9, #0
    cneg w11, w7, eq
    cmp w6, #0
    ccmp w11, #0, #4, gt
    cset w12, gt
    cmp w6, #0
    ccmp w11, #0, #0, lt
    cset w9, lt
    orr w12, w12, w9
    add w8, w4, w10
    sub w9, w4, #1
    cmp w12, #0
    csel w8, w9, w8, ne
    ret
; the poplar counts dx and dz from the first trunk also when there are two
ts_poplar:
    mov x13, x30
    bl tl_cut
    mov x30, x13
    cmp w6, #0
    cneg w1, w6, mi
    cmp w7, #0
    cneg w3, w7, mi
    cbz w10, 1f
    cmp w1, w4
    ccmp w3, w4, #4, ne
    b.eq 2f
1:  RFLOAT
    ldr s1, [x21, #TC_FF]
    fcmp s0, s1
    cinc w8, w8, ls
    add w9, w1, w3
    lsl w10, w4, #1
    sub w10, w10, w8
    cmp w9, w10
    cset w0, gt
    ret
2:  mov w0, #1
    ret
; tl_core(w0 radius, w1 y): leaves deep inside become logs (replaceLeavesWithLog)
tl_core:
    ENTER 32
    mov w23, w0
    mov w24, w1
    neg w25, w23
    ldr w9, [x22, #TR_DBL]
    add w27, w23, w9
1:  cmp w25, w27
    b.gt 9f
    neg w26, w23
2:  cmp w26, w27
    b.gt 8f
    mov w6, w25
    mov w7, w26
    mov w4, w23
    mov w2, w24
    bl tl_cut
    cmp w25, #0
    cneg w1, w25, mi
    cmp w26, #0
    cneg w3, w26, mi
    add w9, w1, w3
    lsl w10, w23, #1
    sub w10, w10, w8
    sub w10, w10, #2
    cmp w9, w10
    b.gt 7f
    ; on one of the axes, four or more from the edge
    sub w9, w23, w9
    cmp w9, #4
    b.lt 7f
    cmp w1, #0
    ccmp w3, #0, #4, ne
    b.ne 7f
    cmp w3, #0
    mov w9, #2
    csel w9, wzr, w9, eq
    str w9, [sp, #12]               ; axis x or z
    ldp w1, w2, [x22, #TR_PX]
    ldr w3, [x22, #TR_PZ]
    add w1, w1, w25
    add w2, w2, w24
    add w3, w3, w26
    stp w1, w2, [sp]
    str w3, [sp, #8]
    mov x0, x19
    bl _dc_get
    str w0, [sp, #16]
    mov x0, x19
    mov x1, x20
    ldr x2, [x21, #TC_LEAFP]
    ldp w3, w4, [sp]
    ldr w5, [sp, #8]
    bl _fe_state
    ldr w9, [sp, #16]
    cmp w0, w9
    b.ne 7f
    mov x0, x19
    mov x1, x20
    ldr x2, [x21, #TC_TRUNKP]
    ldp w3, w4, [sp]
    ldr w5, [sp, #8]
    bl _fe_state
    ldr w1, [sp, #12]
    bl _tr_axis
    mov w4, w0
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    add x0, x22, #TR_LEAVES
    bl _tr_set
7:  add w26, w26, #1
    b 2b
8:  add w25, w25, #1
    b 1b
9:  LEAVE
.section __TEXT,__const
tl_right: .byte 0, 1, 5, 4, 2, 3    ; clockwise of each direction
.text
