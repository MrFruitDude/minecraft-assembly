; Trees: placement, trunk placers, mangrove roots, the leaf distances and the update of the outer faces.
; After reference/horizon crates/horizon-world/src/worldgen/{tree.rs,tree/trunk.rs,tree_blocks.rs}.
; Foliage: feat_leaf.s. Decorators and fallen trees: feat_tdec.s. Interface: docs/PARITY-features.md.
.include "treepriv.inc"
.text

FEATURE "tree", tr_compile, tr_place

.section __TEXT,__const
.globl _tr_steps, _tr_horiz
_tr_steps:  .byte 0,-1,0,1, 0,1,0,1, 0,0,-1,2, 0,0,1,2, -1,0,0,0, 1,0,0,0     ; x, y, z, axis per direction
_tr_horiz:  .byte 2, 5, 3, 4                                                  ; N, E, S, W
.text

; ---------------------------------------------------------------------------------------------------
; Compile
; ---------------------------------------------------------------------------------------------------

.macro TK name, fn
    TYP "\name\()_trunk_placer", \fn
.endm
    .section __DATA,__const
    .p2align 3
tk_types:
    TK straight, tc_straight
    TK forking, tc_forking
    TK giant, tc_giant
    TK mega_jungle, tc_jungle
    TK dark_oak, tc_darkoak
    TK fancy, tc_fancy
    TK bending, tc_bending
    TK upwards_branching, tc_upwards
    TK cherry, tc_cherry
    TK poplar, tc_poplar
    TYPEND
.macro TKSET fn
    ADR x9, \fn
    str x9, [x0, #TC_TRUNK]
.endm
; The compile functions get (x0 TC*, x1 JN*, x2 DD*)
tc_straight: TKSET tk_straight
    ret
tc_forking: TKSET tk_forking
    ret
tc_giant: TKSET tk_giant
    ret
tc_jungle: TKSET tk_jungle
    ret
tc_darkoak: TKSET tk_darkoak
    ret
tc_fancy: TKSET tk_fancy
    ret
.macro TKIP key, n
    JARG x19, x20, "\key"
    bl _fc_int
    str x0, [x21, #TC_TP+8*\n]
.endm
.macro TKENTER fn
    TKSET \fn
    ENTER
    mov x21, x0
    mov x20, x1
    mov x19, x2
.endm
tc_bending:
    TKENTER tk_bending
    TKIP "bend_length", 0
    mov w22, #1
    JOPT x20, "min_height_for_leaves"
    cbz x0, 1f
    bl _jd_i32
    mov w22, w0
1:  str w22, [x21, #TC_TI]
    LEAVE
tc_upwards:
    TKENTER tk_upwards
    TKIP "extra_branch_steps", 0
    TKIP "extra_branch_length", 1
    JGET x20, "place_branch_per_log_probability", _jd_f32
    str s0, [x21, #TC_TI]
    JARG x19, x20, "can_grow_through"
    bl _fc_blocks
    str x0, [x21, #TC_GROW]
    LEAVE
tc_cherry:
    TKENTER tk_cherry
    TKIP "branch_count", 0
    TKIP "branch_horizontal_length", 1
    TKIP "branch_end_offset_from_top", 2
    mov x0, x20
    CSTR x1, "branch_start_offset_from_top"
    bl _jd_need
    mov x20, x0
    JGET x20, "min_inclusive", _jd_i32
    str w0, [x21, #TC_TI]
    JGET x20, "max_inclusive", _jd_i32
    str w0, [x21, #TC_TI+4]
    LEAVE
tc_poplar:
    TKENTER tk_poplar
    TKIP "trunk_height_above_branches", 0
    TKIP "branch_amount", 1
    LEAVE

; _tr_kind(x0 TC*, x1 JN* object, x2 DD*, x3 table, x4 cstr what): the compile function of the object's type
FN _tr_kind
    ENTER 32
    stp x0, x2, [sp]
    mov x20, x1
    mov x21, x3
    str x4, [sp, #16]
    mov x0, x20
    CSTR x1, "type"
    bl _jd_need
    mov x22, x0
1:  ldr x1, [x21]
    cbz x1, 2f
    mov x0, x22
    bl _jd_is
    cbnz w0, 3f
    add x21, x21, #16
    b 1b
2:  CSTR x0, "decoration: unknown "
    bl _rt_log
    ldr x0, [sp, #16]
    b _rt_panic
3:  ldr x16, [x21, #8]
    ldp x0, x2, [sp]
    mov x1, x20
    blr x16
    LEAVE

.macro OPTI key, dflt, at
    mov w22, #\dflt
    JOPT x23, "\key"
    cbz x0, 1f
    bl _jd_i32
    mov w22, w0
1:  str w22, [x21, #\at]
.endm
tr_compile:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w1, #TC_SIZE
    bl _fc_alloc
    mov x21, x0
.irp p, TRUNKP, LEAFP, BELOWP
.ifc \p, TRUNKP
    JARG x19, x20, "trunk_provider"
.endif
.ifc \p, LEAFP
    JARG x19, x20, "foliage_provider"
.endif
.ifc \p, BELOWP
    JARG x19, x20, "below_trunk_provider"
.endif
    bl _fc_prov
    str x0, [x21, #TC_\p]
.endr
    mov x0, x20
    CSTR x1, "trunk_placer"
    bl _jd_need
    mov x23, x0
    JGET x23, "base_height", _jd_i32
    str w0, [x21, #TC_BASE]
    JGET x23, "height_rand_a", _jd_i32
    add w0, w0, #1
    str w0, [x21, #TC_RANDA]
    JGET x23, "height_rand_b", _jd_i32
    add w0, w0, #1
    str w0, [x21, #TC_RANDB]
    mov x0, x21
    mov x1, x23
    mov x2, x19
    ADR x3, tk_types
    CSTR x4, "trunk placer"
    bl _tr_kind
    mov x0, x20
    CSTR x1, "foliage_placer"
    bl _jd_need
    mov x1, x0
    mov x0, x21
    mov x2, x19
    bl _tr_leafcomp
    ; minimum size
    mov x0, x20
    CSTR x1, "minimum_size"
    bl _jd_need
    mov x23, x0
    OPTI "min_clipped_height", 0x7fff, TC_CLIP
    OPTI "limit", 1, TC_LIMIT
    OPTI "upper_limit", 1, TC_ULIMIT
    OPTI "lower_size", 0, TC_LOW
    OPTI "upper_size", 1, TC_HIGH
    mov x0, x23
    CSTR x1, "type"
    bl _jd_need
    CSTR x1, "minecraft:two_layers_feature_size"
    bl _jd_is
    cbz w0, 2f
    ldr w9, [x21, #TC_HIGH]
    str w9, [x21, #TC_MID]          ; two layers: the same between as above
    b 3f
2:  OPTI "middle_size", 1, TC_MID
3:  JOPT x20, "ignore_vines"
    cbz x0, 4f
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_TRUE
    cset w9, eq
    str w9, [x21, #TC_NOVINES]
4:  JOPT x20, "root_placer"
    cbz x0, 5f
    mov x1, x0
    mov x0, x19
    bl rp_compile
    str x0, [x21, #TC_ROOT]
5:  mov x0, x20
    CSTR x1, "decorators"
    bl _jd_need
    mov x1, x0
    mov x0, x19
    bl _tr_decocomp
    str x0, [x21, #TC_DECOS]
    str w1, [x21, #TC_NDECO]
    mov x0, x21
    LEAVE

; rp_compile(DD*, JN*) -> RP*
rp_compile:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, x20
    CSTR x1, "type"
    bl _jd_need
    CSTR x1, "minecraft:mangrove_root_placer"
    bl _jd_is
    cbz w0, 9f
    mov x0, x19
    mov w1, #RP_SIZE
    bl _fc_alloc
    mov x21, x0
    JARG x19, x20, "trunk_offset_y"
    bl _fc_int
    str x0, [x21, #RP_OFFSET]
    JARG x19, x20, "root_provider"
    bl _fc_prov
    str x0, [x21, #RP_ROOTP]
    JOPT x20, "above_root_placement"
    cbz x0, 1f
    mov x22, x0
    JARG x19, x22, "above_root_provider"
    bl _fc_prov
    str x0, [x21, #RP_ABOVEP]
    JGET x22, "above_root_placement_chance", _jd_f32
    str s0, [x21, #RP_CHANCE]
1:  mov x0, x20
    CSTR x1, "mangrove_root_placement"
    bl _jd_need
    mov x22, x0
    JARG x19, x22, "can_grow_through"
    bl _fc_blocks
    str x0, [x21, #RP_GROW]
    JARG x19, x22, "muddy_roots_in"
    bl _fc_blocks
    str x0, [x21, #RP_MUDIN]
    JARG x19, x22, "muddy_roots_provider"
    bl _fc_prov
    str x0, [x21, #RP_MUDP]
    JGET x22, "max_root_width", _jd_i32
    str w0, [x21, #RP_WIDTH]
    JGET x22, "max_root_length", _jd_i32
    str w0, [x21, #RP_LENGTH]
    JGET x22, "random_skew_chance", _jd_f32
    str s0, [x21, #RP_SKEW]
    mov x0, x21
    LEAVE
9:  CSTR x0, "decoration: unknown root placer"
    b _rt_panic

; ---------------------------------------------------------------------------------------------------
; Helpers of all tree code (registers: treepriv.inc)
; ---------------------------------------------------------------------------------------------------

; _tr_step(w1, w2, w3 position, w4 direction) -> w1, w2, w3 one further. Uses x9, w10. Leaf.
FN _tr_step
    ADR x9, _tr_steps
    add x9, x9, w4, uxtw #2
    ldrsb w10, [x9]
    add w1, w1, w10
    ldrsb w10, [x9, #1]
    add w2, w2, w10
    ldrsb w10, [x9, #2]
    add w3, w3, w10
    ret

; _tr_set(x0 PS*, w1, w2, w3, w4 state): records the position and writes the block
FN _tr_set
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    stp w3, w4, [sp, #24]
    ldr w9, [x22, #TR_TRACK]
    cbz w9, 1f
    bl _ps_add
1:  ldp w1, w2, [sp, #16]
    ldp w3, w4, [sp, #24]
    mov x0, x19
    mov w5, #19
    ldp x29, x30, [sp], #32
    b _dc_set

; t_free(w0 state, w9 flags) -> w0 1 when a trunk may take the place (TrunkPlacer.validTreePos). Leaf.
t_free:
    mov w10, #(SFL_AIR | SFL_TREEREPL)
    tst w9, w10
    b.ne 1f
    ldr x11, [x21, #TC_GROW]
    cbz x11, 2f
    BSHAS x11, 0, 9, 10
    cset w0, ne
    ret
1:  mov w0, #1
    ret
2:  mov w0, #0
    ret

; _tr_axis(w0 state, w1 axis) -> w0: trySetValue(AXIS), for blocks with all three
FN _tr_axis
    SFLAGS 9, 0, x19
    tbz w9, #17, 1f                 ; SFL_AXIS3
    mov w2, w1
    mov w1, #K_axis
    b _bx_pset
1:  ret

; _tr_wet(w0 state, w1 0 or 1) -> w0: with waterlogged, where the block has it
FN _tr_wet
    SFLAGS 9, 0, x19
    tst w9, #SFL_WATERLOGGABLE
    b.eq 1f
    ubfx w10, w9, #29, #1           ; SFL_WATERLOGGED
    cmp w10, w1
    b.eq 1f
    mov w2, w1
    mov w1, #K_waterlogged
    b _bx_pset
1:  ret

; t_log(w1, w2, w3, w4 axis or -1) -> w0 1 placed (TrunkPlacer.placeLog)
t_log:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    stp w3, w4, [sp, #24]
    GETF
    bl t_free
    cbz w0, 2f
    mov x0, x19
    mov x1, x20
    ldr x2, [x21, #TC_TRUNKP]
    ldp w3, w4, [sp, #16]
    ldr w5, [sp, #24]
    bl _fe_state
    ldr w1, [sp, #28]
    tbnz w1, #31, 1f
    bl _tr_axis
1:  mov w4, w0
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    add x0, x22, #TR_TRUNKS
    bl _tr_set
    mov w0, #1
2:  ldp x29, x30, [sp], #32
    ret

; t_below(w1, w2, w3): the block under the trunk (placeBelowTrunkBlock)
t_below:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    mov w5, w3
    mov w4, w2
    mov w3, w1
    mov x0, x19
    mov x1, x20
    ldr x2, [x21, #TC_BELOWP]
    bl _fe_state_opt
    tbnz w0, #31, 1f
    mov w4, w0
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    add x0, x22, #TR_TRUNKS
    bl _tr_set
1:  ldp x29, x30, [sp], #32
    ret

; t_attach(w1, w2, w3, w4 radius offset, w5 double trunk): a place for foliage
t_attach:
    ldr w9, [x22, #TR_NATT]
    ldr w10, [x22, #TR_CAP]
    cmp w9, w10
    b.hs 1f
0:  ldr x10, [x22, #TR_ATT]
    mov w11, #AT_SIZE
    umaddl x10, w9, w11, x10
    stp w1, w2, [x10]
    stp w3, w4, [x10, #8]
    stp w5, wzr, [x10, #16]
    add w9, w9, #1
    str w9, [x22, #TR_NATT]
    ret
1:  ; twice the room
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w6, w1
    mov w7, w2
    lsl w8, w10, #1
    str w8, [x22, #TR_CAP]
    mov w9, #AT_SIZE
    mul w1, w8, w9
    mov x0, x19
    bl _dc_tmp                      ; keeps x2-x8
    ldr x9, [x22, #TR_ATT]
    str x0, [x22, #TR_ATT]
    ldr w10, [x22, #TR_NATT]
    mov w11, #AT_SIZE/8
    mul w10, w10, w11
2:  ldr x11, [x9], #8
    str x11, [x0], #8
    subs w10, w10, #1
    b.ne 2b
    mov w1, w6
    mov w2, w7
    ldr w9, [x22, #TR_NATT]
    ldp x29, x30, [sp], #16
    b 0b

; t_horizontal() -> w0 one of the four horizontal directions, one draw
t_horizontal:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    BOUND 4
    ADR x9, _tr_horiz
    ldrb w0, [x9, w0, uxtw]
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------------------------------------------
; Placement
; ---------------------------------------------------------------------------------------------------
; the scratch goes back at the end: a placed feature may place many trees in one run
tr_place:
    ENTER TR_SIZE+16
    ldr x9, [x0, #DW_TMPTOP]
    str x9, [sp, #TR_SIZE]
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, sp
    mov w23, w3
    mov w24, w4
    mov w25, w5
    ldr x28, [x19, #DW_BX]
    mov w9, #1
    stp w9, wzr, [x22, #TR_TRACK]
    ; height, foliage height and radius, in the order of their draws
    mov x0, x20
    ldr w1, [x21, #TC_RANDA]
    bl _dk_bound
    mov w26, w0
    mov x0, x20
    ldr w1, [x21, #TC_RANDB]
    bl _dk_bound
    add w26, w26, w0
    ldr w9, [x21, #TC_BASE]
    add w26, w26, w9                ; tree height
    ldr w0, [x21, #TC_FI]
    ldr x2, [x21, #TC_HEIGHTP]
    cbz x2, 1f
    mov x0, x19
    mov x1, x20
    bl _fe_int
    ldr w9, [x21, #TC_FKIND]
    cmp w9, #FK_SPRUCE
    b.ne 1f
    sub w0, w26, w0
    mov w9, #4
    cmp w0, w9
    csel w0, w0, w9, gt
1:  str w0, [x22, #TR_FH]
    sub w27, w26, w0                ; trunk height
    mov x0, x19
    mov x1, x20
    ldr x2, [x21, #TC_RADIUS]
    bl _fe_int
    str w0, [x22, #TR_LR]
    ldr w9, [x21, #TC_FKIND]
    cmp w9, #FK_PINE
    b.ne 2f
    add w9, w27, #1
    cmp w9, #1
    csinc w1, w9, wzr, gt
    mov x0, x20
    bl _dk_bound
    ldr w9, [x22, #TR_LR]
    add w9, w9, w0
    str w9, [x22, #TR_LR]
2:  mov w27, w24                    ; y of the trunk
    ldr x9, [x21, #TC_ROOT]
    cbz x9, 3f
    ldr x2, [x9, #RP_OFFSET]
    mov x0, x19
    mov x1, x20
    bl _fe_int
    add w27, w24, w0
3:  stp w23, w27, [x22, #TR_OX]
    str w25, [x22, #TR_OZ]
    cmp w24, w27
    csel w9, w24, w27, lt           ; lowest and highest y
    csel w10, w27, w24, lt
    add w10, w10, w26
    add w10, w10, #1
    ldp w11, w12, [x19, #DW_MINY]
    cmp w9, w11
    b.le 9f
    cmp w10, w12
    b.gt 9f
    mov w0, w26
    bl t_height
    str w0, [x22, #TR_TH]
    cmp w0, w26
    b.ge 4f
    ldr w9, [x21, #TC_CLIP]
    cmp w0, w9
    b.lt 9f
4:  ; the sets, now that something may be placed
    add x0, x22, #TR_ROOTS
    mov x1, x19
    bl _ps_init
    add x0, x22, #TR_TRUNKS
    mov x1, x19
    bl _ps_init
    add x0, x22, #TR_LEAVES
    mov x1, x19
    bl _ps_init
    add x0, x22, #TR_DECO
    mov x1, x19
    bl _ps_init
    mov w9, #32
    str w9, [x22, #TR_CAP]
    mov x0, x19
    mov w1, #32*AT_SIZE
    bl _dc_tmp
    str x0, [x22, #TR_ATT]
    ldr x9, [x21, #TC_ROOT]
    cbz x9, 5f
    mov w0, w24
    bl rt_place
    cbz w0, 9f
5:  ldr w0, [x22, #TR_TH]
    ldr x16, [x21, #TC_TRUNK]
    blr x16
    ; leaves at each attachment
    mov w23, #0
6:  ldr w9, [x22, #TR_NATT]
    cmp w23, w9
    b.hs 7f
    ldr x10, [x22, #TR_ATT]
    mov w11, #AT_SIZE
    umaddl x10, w23, w11, x10
    ldp w11, w12, [x10]
    ldp w13, w14, [x10, #8]
    ldr w15, [x10, #16]
    stp w11, w12, [x22, #TR_PX]
    str w13, [x22, #TR_PZ]
    stp w15, w14, [x22, #TR_DBL]
    mov x0, x19
    mov x1, x20
    ldr x2, [x21, #TC_OFFSET]
    bl _fe_int
    ldr x16, [x21, #TC_LEAF]
    blr x16
    add w23, w23, #1
    b 6b
7:  ldr w9, [x22, #TR_TRUNKS+PS_N]
    ldr w10, [x22, #TR_LEAVES+PS_N]
    orr w9, w9, w10
    cbz w9, 9f
    ldr w1, [x21, #TC_NDECO]
    cbz w1, 8f
    bl _tr_lists
    ldr x0, [x21, #TC_DECOS]
    ldr w1, [x21, #TC_NDECO]
    bl _tr_decorate
8:  bl t_finish
    mov w0, #1
    b 91f
9:  mov w0, #0
91: ldr x9, [sp, #TR_SIZE]
    str x9, [x19, #DW_TMPTOP]
    LEAVE

; t_height(w0 height) -> w0 the height that is free (getMaxFreeTreeHeight)
t_height:
    ENTER
    mov w23, w0
    mov w24, #0                     ; y
1:  add w9, w23, #1
    cmp w24, w9
    b.gt 8f
    ldp w9, w10, [x21, #TC_LIMIT]
    ldp w25, w11, [x21, #TC_LOW]
    ldr w12, [x21, #TC_HIGH]
    cmp w24, w9
    b.lt 2f
    sub w10, w23, w10
    cmp w24, w10
    csel w25, w12, w11, ge
2:  neg w26, w25                    ; x
3:  neg w27, w25                    ; z
4:  ORIGIN w1, w2, w3
    add w1, w1, w26
    add w2, w2, w24
    add w3, w3, w27
    GETF
    tbz w9, #5, 5f                  ; SFL_VINE
    ldr w10, [x21, #TC_NOVINES]
    cbz w10, 7f
5:  tbnz w9, #3, 6f                 ; SFL_LOGS
    bl t_free
    cbz w0, 7f
6:  add w27, w27, #1
    cmp w27, w25
    b.le 4b
    add w26, w26, #1
    cmp w26, w25
    b.le 3b
    add w24, w24, #1
    b 1b
7:  sub w0, w24, #2
    LEAVE
8:  mov w0, w23
    LEAVE

; ---------------------------------------------------------------------------------------------------
; Trunk placers: (w0 height)
; ---------------------------------------------------------------------------------------------------
.macro TKIN
    ENTER
    mov w26, w0
    ORIGIN w23, w24, w25
.endm
.macro BELOW dx, dz
    add w1, w23, #\dx
    sub w2, w24, #1
    add w3, w25, #\dz
    bl t_below
.endm

tk_straight:
    TKIN
    BELOW 0, 0
    mov w27, #0
1:  cmp w27, w26
    b.ge 2f
    mov w1, w23
    add w2, w24, w27
    mov w3, w25
    mov w4, #-1
    bl t_log
    add w27, w27, #1
    b 1b
2:  mov w1, w23
    add w2, w24, w26
    mov w3, w25
    mov w4, #0
    mov w5, #0
    bl t_attach
    LEAVE

; giant: placeLogIfFree also allows logs, but placeLog then refuses them
tk_giant:
    TKIN
    BELOW 0, 0
    BELOW 1, 0
    BELOW 0, 1
    BELOW 1, 1
    mov w27, #0
1:  cmp w27, w26
    b.ge 3f
.irp c, 0, 1, 2, 3                  ; (0,0) (1,0) (1,1) (0,1)
    add w1, w23, #((\c == 1) | (\c == 2)) & 1
    add w2, w24, w27
    add w3, w25, #(\c >> 1)
    mov w4, #-1
    bl t_log
.if \c == 0
    sub w9, w26, #1
    cmp w27, w9
    b.ge 2f
.endif
.endr
2:  add w27, w27, #1
    b 1b
3:  mov w1, w23
    add w2, w24, w26
    mov w3, w25
    mov w4, #0
    mov w5, #1
    bl t_attach
    LEAVE

tk_jungle:
    TKIN
    bl tk_giant
    BOUND 4
    sub w27, w26, #2
    sub w27, w27, w0                ; height of the branch
1:  cmp w27, w26, asr #1
    b.le 4f
    RFLOAT
    MOV32 w9, 0x40c90fdb            ; 2 PI
    fmov s1, w9
    fmul s0, s0, s1
    fcvt d10, s0
    fmov d0, d10
    bl _jm_cos
    fmov s8, s0
    fmov d0, d10
    bl _jm_sin
    fmov s9, s0
    mov w26, #0                     ; TR_TH has the height meanwhile
2:  scvtf s0, w26
    fmov s1, #1.5
    fmul s2, s8, s0
    fadd s2, s1, s2
    fcvtzs w1, s2
    fmul s2, s9, s0
    fadd s2, s1, s2
    fcvtzs w3, s2
    add w1, w23, w1
    add w3, w25, w3
    fmov s11, w1                    ; the last ones carry the leaves
    fmov s12, w3
    add w2, w24, w27
    sub w2, w2, #3
    add w2, w2, w26, lsr #1
    mov w4, #-1
    bl t_log
    add w26, w26, #1
    cmp w26, #5
    b.ne 2b
    ldr w26, [x22, #TR_TH]
    fmov w1, s11
    add w2, w24, w27
    fmov w3, s12
    mov w4, #-2
    mov w5, #0
    bl t_attach
    BOUND 4
    add w0, w0, #2
    sub w27, w27, w0
    b 1b
4:  LEAVE

; locals of the leaning ones: lean direction, height, steps, x, z, y above the last log and whether there was one
tk_forking:
    ENTER 32
    mov w26, w0
    ORIGIN w23, w24, w25
    BELOW 0, 0
    bl t_horizontal
    str w0, [sp]
    BOUND 4
    sub w9, w26, w0
    sub w9, w9, #1
    str w9, [sp, #4]
    BOUND 3
    mov w9, #3
    sub w9, w9, w0
    str w9, [sp, #8]
    str wzr, [sp, #16]
    mov w27, #0
1:  cmp w27, w26
    b.ge 3f
    ldp w9, w10, [sp, #4]
    cmp w27, w9
    ccmp w10, #0, #4, ge
    b.le 2f
    sub w10, w10, #1
    str w10, [sp, #8]
    mov w1, w23
    mov w2, w24
    mov w3, w25
    ldr w4, [sp]
    bl _tr_step
    mov w23, w1
    mov w25, w3
2:  mov w1, w23
    add w2, w24, w27
    mov w3, w25
    mov w4, #-1
    bl t_log
    cbz w0, 21f
    add w9, w24, w27
    add w9, w9, #1
    mov w10, #1
    stp w9, w10, [sp, #12]
21: add w27, w27, #1
    b 1b
3:  ldp w2, w9, [sp, #12]
    cbz w9, 4f
    mov w1, w23
    mov w3, w25
    mov w4, #1
    mov w5, #0
    bl t_attach
4:  ORIGIN w23, w24, w25
    bl t_horizontal
    ldr w9, [sp]
    cmp w0, w9
    b.eq 8f
    str w0, [sp]
    BOUND 2
    ldr w27, [sp, #4]
    sub w27, w27, w0
    sub w27, w27, #1                ; height above the ground
    BOUND 3
    add w0, w0, #1
    str w0, [sp, #8]
    str wzr, [sp, #16]
5:  ldr w9, [sp, #8]
    cmp w27, w26
    ccmp w9, #0, #4, lt
    b.le 7f
    cmp w27, #1
    b.lt 6f
    mov w1, w23
    mov w2, w24
    mov w3, w25
    ldr w4, [sp]
    bl _tr_step
    mov w23, w1
    mov w25, w3
    add w2, w24, w27
    mov w4, #-1
    bl t_log
    cbz w0, 6f
    add w9, w24, w27
    add w9, w9, #1
    mov w10, #1
    stp w9, w10, [sp, #12]
6:  add w27, w27, #1
    ldr w9, [sp, #8]
    sub w9, w9, #1
    str w9, [sp, #8]
    b 5b
7:  ldp w2, w9, [sp, #12]
    cbz w9, 8f
    mov w1, w23
    mov w3, w25
    mov w4, #0
    mov w5, #0
    bl t_attach
8:  LEAVE

tk_darkoak:
    ENTER 32
    mov w26, w0
    ORIGIN w23, w24, w25
    BELOW 0, 0
    BELOW 1, 0
    BELOW 0, 1
    BELOW 1, 1
    bl t_horizontal
    str w0, [sp]
    BOUND 4
    sub w9, w26, w0
    str w9, [sp, #4]
    BOUND 3
    mov w9, #2
    sub w9, w9, w0
    str w9, [sp, #8]
    mov w27, #0
1:  cmp w27, w26
    b.ge 3f
    ldp w9, w10, [sp, #4]
    cmp w27, w9
    ccmp w10, #0, #4, ge
    b.le 2f
    sub w10, w10, #1
    str w10, [sp, #8]
    mov w1, w23
    mov w2, w24
    mov w3, w25
    ldr w4, [sp]
    bl _tr_step
    mov w23, w1
    mov w25, w3
2:  mov w1, w23
    add w2, w24, w27
    mov w3, w25
    GETF
    tst w9, #(SFL_AIR | SFL_LEAVES)
    b.eq 21f
.irp c, 0, 1, 2, 3                  ; (0,0) (1,0) (0,1) (1,1)
    add w1, w23, #(\c & 1)
    add w2, w24, w27
    add w3, w25, #(\c >> 1)
    mov w4, #-1
    bl t_log
.endr
21: add w27, w27, #1
    b 1b
3:  add w2, w24, w26
    sub w2, w2, #1
    str w2, [sp, #12]               ; y of the leaves
    mov w1, w23
    mov w3, w25
    mov w4, #0
    mov w5, #1
    bl t_attach
    ORIGIN w23, w24, w25
    mov w26, #-1                    ; branches around the trunk
4:  mov w27, #-1
5:  cmp w26, #1
    ccmp w27, #1, #2, ls
    b.ls 7f                         ; the trunk itself
    BOUND 3
    cbnz w0, 7f
    BOUND 3
    add w0, w0, #2
    str w0, [sp, #16]
    str wzr, [sp, #20]
6:  ldp w9, w10, [sp, #16]
    cmp w10, w9
    b.ge 61f
    ldr w2, [sp, #12]
    sub w2, w2, w10
    sub w2, w2, #1
    add w10, w10, #1
    str w10, [sp, #20]
    add w1, w23, w26
    add w3, w25, w27
    mov w4, #-1
    bl t_log
    b 6b
61: add w1, w23, w26
    ldr w2, [sp, #12]
    add w3, w25, w27
    mov w4, #0
    mov w5, #0
    bl t_attach
7:  add w27, w27, #1
    cmp w27, #2
    b.le 5b
    add w26, w26, #1
    cmp w26, #2
    b.le 4b
    LEAVE

tk_bending:
    ENTER 16
    mov w26, w0
    ORIGIN w23, w24, w25
    bl t_horizontal
    str w0, [sp]
    BELOW 0, 0
    sub w26, w26, #1                ; log height
    mov w27, #0
1:  cmp w27, w26
    b.gt 3f
    BOUND 2
    add w9, w26, w0
    add w10, w27, #1
    cmp w10, w9
    b.lt 2f
    mov w1, w23
    mov w2, w24
    mov w3, w25
    ldr w4, [sp]
    bl _tr_step
    mov w23, w1
    mov w25, w3
2:  mov w1, w23
    mov w2, w24
    mov w3, w25
    mov w4, #-1
    bl t_log
    ldr w9, [x21, #TC_TI]
    cmp w27, w9
    b.lt 21f
    mov w1, w23
    mov w2, w24
    mov w3, w25
    mov w4, #0
    mov w5, #0
    bl t_attach
21: add w24, w24, #1
    add w27, w27, #1
    b 1b
3:  mov x0, x19
    mov x1, x20
    ldr x2, [x21, #TC_TP]
    bl _fe_int
    mov w27, w0
4:  tbnz w27, #31, 5f
    mov w1, w23
    mov w2, w24
    mov w3, w25
    mov w4, #-1
    bl t_log
    mov w1, w23
    mov w2, w24
    mov w3, w25
    mov w4, #0
    mov w5, #0
    bl t_attach
    mov w1, w23
    mov w2, w24
    mov w3, w25
    ldr w4, [sp]
    bl _tr_step
    mov w23, w1
    mov w25, w3
    sub w27, w27, #1
    b 4b
5:  LEAVE

tk_upwards:
    ENTER 16
    mov w26, w0
    ORIGIN w23, w24, w25
    mov w27, #0
1:  cmp w27, w26
    b.ge 9f
    mov w1, w23
    add w2, w24, w27
    mov w3, w25
    mov w4, #-1
    bl t_log
    cbz w0, 2f
    sub w9, w26, #1
    cmp w27, w9
    b.ge 2f
    RFLOAT
    ldr s1, [x21, #TC_TI]
    fcmp s0, s1
    b.pl 2f
    bl t_horizontal
    str w0, [sp]
    mov x0, x19
    mov x1, x20
    ldr x2, [x21, #TC_TP+8]
    bl _fe_int
    str w0, [sp, #4]
    mov x0, x19
    mov x1, x20
    ldr x2, [x21, #TC_TP+8]
    bl _fe_int
    ldr w9, [sp, #4]
    sub w9, w9, w0
    subs w9, w9, #1
    csel w9, w9, wzr, gt
    str w9, [sp, #4]                ; where the branch starts
    mov x0, x19
    mov x1, x20
    ldr x2, [x21, #TC_TP]
    bl _fe_int
    mov w3, w0
    ldp w1, w2, [sp]
    add w0, w24, w27
    bl tk_upbranch
2:  sub w9, w26, #1
    cmp w27, w9
    b.ne 3f
    mov w1, w23
    add w2, w24, w27
    add w2, w2, #1
    mov w3, w25
    mov w4, #0
    mov w5, #0
    bl t_attach
3:  add w27, w27, #1
    b 1b
9:  LEAVE
; tk_upbranch(w0 y of the log, w1 direction, w2 first step, w3 steps), with the caller's x23 x, x25 z, w26 height
tk_upbranch:
    ENTER 16
    stp w1, w3, [sp]
    mov w24, w0
    mov w27, w2                     ; index
    add w9, w24, w27
    str w9, [sp, #8]                ; height along the branch
1:  ldr w9, [sp, #4]
    cmp w27, w26
    ccmp w9, #0, #4, lt
    b.le 3f
    cmp w27, #1
    b.lt 2f
    mov w1, w23
    mov w3, w25
    ldr w4, [sp]
    bl _tr_step
    mov w23, w1
    mov w25, w3
    add w2, w24, w27
    str w2, [sp, #8]
    mov w4, #-1
    bl t_log
    ldr w9, [sp, #8]
    add w9, w9, w0
    str w9, [sp, #8]
    mov w1, w23
    add w2, w24, w27
    mov w3, w25
    mov w4, #0
    mov w5, #0
    bl t_attach
2:  add w27, w27, #1
    ldr w9, [sp, #4]
    sub w9, w9, #1
    str w9, [sp, #4]
    b 1b
3:  ldr w2, [sp, #8]
    sub w9, w2, w24
    cmp w9, #1
    b.le 4f
    mov w1, w23
    mov w3, w25
    mov w4, #0
    mov w5, #0
    bl t_attach
    mov w1, w23
    ldr w2, [sp, #8]
    sub w2, w2, #2
    mov w3, w25
    mov w4, #0
    mov w5, #0
    bl t_attach
4:  LEAVE

tk_cherry:
    ENTER 32
    mov w26, w0
    ORIGIN w23, w24, w25
    BELOW 0, 0
    mov x0, x20
    ldp w1, w2, [x21, #TC_TI]
    bl _wr_between
    sub w9, w26, #1
    adds w9, w9, w0
    csel w9, w9, wzr, gt
    str w9, [sp]                    ; first branch
    mov x0, x20
    ldp w1, w2, [x21, #TC_TI]
    sub w2, w2, #1
    bl _wr_between
    sub w9, w26, #1
    adds w9, w9, w0
    csel w9, w9, wzr, gt
    ldr w10, [sp]
    cmp w9, w10
    cinc w9, w9, ge
    str w9, [sp, #4]                ; second branch
    mov x0, x19
    mov x1, x20
    ldr x2, [x21, #TC_TP]
    bl _fe_int
    str w0, [sp, #8]                ; branches
    ldp w9, w10, [sp]
    cmp w9, w10
    csel w10, w9, w10, gt
    cmp w0, #2
    csel w9, w10, w9, ge
    add w9, w9, #1
    cmp w0, #3
    csel w9, w26, w9, eq
    str w9, [sp, #12]               ; trunk height
    mov w27, #0
1:  ldr w9, [sp, #12]
    cmp w27, w9
    b.ge 2f
    mov w1, w23
    add w2, w24, w27
    mov w3, w25
    mov w4, #-1
    bl t_log
    add w27, w27, #1
    b 1b
2:  ldp w9, w10, [sp, #8]
    cmp w9, #3
    b.ne 3f
    mov w1, w23
    add w2, w24, w10
    mov w3, w25
    mov w4, #0
    mov w5, #0
    bl t_attach
3:  bl t_horizontal
    mov w27, w0
    ldr w1, [sp]
    ldr w9, [sp, #12]
    sub w9, w9, #1
    cmp w1, w9
    cset w2, lt
    bl tk_cherrybranch
    ldr w9, [sp, #8]
    cmp w9, #2
    b.lt 4f
    eor w0, w27, #1                 ; the other way
    ldr w1, [sp, #4]
    ldr w9, [sp, #12]
    sub w9, w9, #1
    cmp w1, w9
    cset w2, lt
    bl tk_cherrybranch
4:  LEAVE
; tk_cherrybranch(w0 direction, w1 height of the branch, w2 the trunk goes on), with the caller's x23-x26
tk_cherrybranch:
    ENTER 48
    stp w0, w1, [sp]
    str w2, [sp, #8]
    ADR x9, _tr_steps
    add x9, x9, w0, uxtw #2
    ldrsb w9, [x9, #3]
    str w9, [sp, #12]               ; axis
    mov x0, x19
    mov x1, x20
    ldr x2, [x21, #TC_TP+16]
    bl _fe_int
    add w27, w26, w0
    sub w27, w27, #1                ; height of the end
    ldp w9, w10, [sp, #4]
    cmp w27, w9
    csinc w10, w10, wzr, ge         ; longer by one
    str w10, [sp, #8]
    mov x0, x19
    mov x1, x20
    ldr x2, [x21, #TC_TP+8]
    bl _fe_int
    ldr w10, [sp, #8]
    add w0, w0, w10
    ADR x9, _tr_steps
    ldr w11, [sp]
    add x9, x9, w11, uxtw #2
    ldrsb w11, [x9]
    ldrsb w12, [x9, #2]
    madd w11, w11, w0, w23
    madd w12, w12, w0, w25
    add w27, w24, w27
    stp w11, w27, [sp, #16]         ; the end
    str w12, [sp, #24]
    ldr w9, [sp, #4]
    add w24, w24, w9                ; x23, x24, x25: the log
    add w26, w10, #1
1:  mov w1, w23
    mov w2, w24
    mov w3, w25
    ldr w4, [sp]
    bl _tr_step
    mov w23, w1
    mov w25, w3
    ldr w4, [sp, #12]
    bl t_log
    subs w26, w26, #1
    b.ne 1b
    cmp w27, w24
    cset w26, gt                    ; up or down
2:  ldr w9, [sp, #16]
    ldr w10, [sp, #24]
    subs w9, w9, w23
    cneg w9, w9, mi
    subs w10, w10, w25
    cneg w10, w10, mi
    subs w11, w27, w24
    cneg w11, w11, mi
    add w9, w9, w10
    adds w9, w9, w11
    b.eq 4f
    scvtf s8, w11
    scvtf s0, w9
    fdiv s8, s8, s0
    RFLOAT
    mov w1, w23
    mov w2, w24
    mov w3, w25
    ldp w4, w9, [sp]
    ldr w5, [sp, #12]
    fcmp s0, s8
    b.pl 3f
    mov w4, w26
    mov w5, #-1
3:  bl _tr_step
    mov w23, w1
    mov w24, w2
    mov w25, w3
    mov w4, w5
    bl t_log
    b 2b
4:  ldp w1, w2, [sp, #16]
    add w2, w2, #1
    ldr w3, [sp, #24]
    mov w4, #0
    mov w5, #0
    bl t_attach
    LEAVE

tk_poplar:
    ENTER 32
    mov w26, w0
    ORIGIN w23, w24, w25
    BELOW 0, 0
    mov x0, x19
    mov x1, x20
    ldr x2, [x21, #TC_TP]
    bl _fe_int
    sub w9, w26, w0
    str w9, [sp, #24]               ; up to the branches
    mov w27, #0
1:  cmp w27, w26
    b.ge 6f
    mov w1, w23
    add w2, w24, w27
    mov w3, w25
    mov w4, #-1
    bl t_log
    mov w9, #0                      ; the six directions in a random order, also where nothing branches
2:  str w9, [sp, w9, uxtw #2]
    add w9, w9, #1
    cmp w9, #6
    b.ne 2b
    mov x0, x20
    mov x1, sp
    mov w2, #6
    mov w3, #4
    bl _dc_shuffle
    ldr w9, [sp, #24]
    sub w9, w9, #1
    cmp w9, w27
    b.ne 5f
    mov x0, x19
    mov x1, x20
    ldr x2, [x21, #TC_TP+8]
    bl _fe_int
    str w0, [sp, #28]
    mov x9, #0
3:  ldr w10, [sp, #28]
    cmp w10, #0
    b.le 5f
    cmp x9, #6
    b.eq 5f
    ldr w4, [sp, x9, lsl #2]
    add x9, x9, #1
    cmp w4, #2
    b.lo 3b                         ; up and down do not count
    sub w10, w10, #1
    str w10, [sp, #28]
    str x9, [x22, #TR_MIN]
    mov w1, w23
    add w2, w24, w27
    mov w3, w25
    bl _tr_step
    ldrsb w4, [x9, #3]
    bl t_log
    ldr x9, [x22, #TR_MIN]
    b 3b
5:  add w27, w27, #1
    b 1b
6:  mov w1, w23
    ldr w2, [sp, #24]
    add w2, w24, w2
    mov w3, w25
    mov w4, #0
    mov w5, #0
    bl t_attach
    LEAVE

; fancy: limbs to clusters of leaves. locals: limb ends i32[6], trunk top, count; then {x, y, z, base y} per cluster
.set FA_LIMB, 0
.set FA_TOP, 24
.set FA_N, 28
.set FA_LIST, 32
.set FA_MAX, 88
tk_fancy:
    ENTER FA_LIST+FA_MAX*16
    add w26, w0, #2                 ; height
    ORIGIN w23, w24, w25
    scvtf d0, w26
    MOV64 x9, 0x3fe3c6a7ef9db22d    ; 0.618
    fmov d1, x9
    fmul d0, d0, d1
    fcvtms w27, d0
    add w27, w24, w27
    str w27, [sp, #FA_TOP]
    BELOW 0, 0
    ; clusters per y: min(1, floor(1.382 + (height/13)^2)) is 1 for every height
    sub w27, w26, #5                ; relative y
    add w9, w24, w27
    ldr w10, [sp, #FA_TOP]
    stp w23, w9, [sp, #FA_LIST]
    stp w25, w10, [sp, #FA_LIST+8]
    mov w9, #1
    str w9, [sp, #FA_N]
1:  tbnz w27, #31, 5f
    ; treeShape
    scvtf s0, w27
    scvtf s1, w26
    MOV32 w9, 0x3e99999a            ; 0.3
    fmov s2, w9
    fmul s2, s1, s2
    fcmp s0, s2
    b.mi 4f
    fmov s2, #0.5
    fmul s1, s1, s2                 ; radius
    fsub s3, s1, s0                 ; adjacent
    fmul s4, s1, s1
    fmul s5, s3, s3
    fsub s4, s4, s5
    fsqrt s4, s4
    fcmp s3, #0.0
    b.eq 2f
    fabs s5, s3
    fcmp s5, s1
    fmul s8, s4, s2
    b.lt 3f
    movi d8, #0
    b 3f
2:  fmul s8, s1, s2
3:  RFLOAT
    fcvt d0, s0
    MOV64 x9, 0x3fd4fdf3b645a1cb    ; 0.328
    fmov d1, x9
    fadd d0, d0, d1
    fcvt d1, s8
    fmul d9, d1, d0                 ; radius of the cluster
    RFLOAT
    fadd s0, s0, s0
    fcvt d0, s0
    MOV64 x9, 0x400921fb54442d18    ; PI
    fmov d1, x9
    fmul d10, d0, d1
    fmov d0, d10
    bl _fj_sin
    fmov d11, d0
    fmov d0, d10
    bl _fj_cos
    fmov d1, #0.5
    fmul d2, d9, d11
    fadd d2, d2, d1
    fmul d3, d9, d0
    fadd d3, d3, d1
    fcvtms w9, d2
    fcvtms w11, d3
    add w9, w23, w9
    add w10, w24, w27
    sub w10, w10, #1
    add w11, w25, w11
    add w12, w10, #5
    stp w9, w10, [sp]
    stp w11, w9, [sp, #8]
    stp w12, w11, [sp, #16]
    mov x0, sp
    mov w1, #0
    bl tk_limb
    cbz w0, 4f
    ldp w9, w10, [sp]
    ldr w11, [sp, #8]
    sub w12, w23, w9
    sub w13, w25, w11
    mul w12, w12, w12
    madd w12, w13, w13, w12
    scvtf d0, w12
    fsqrt d0, d0
    MOV64 x14, 0x3fd8624dd2f1a9fc   ; 0.381
    fmov d1, x14
    fmul d0, d0, d1
    scvtf d1, w10
    fsub d0, d1, d0
    ldr w12, [sp, #FA_TOP]
    scvtf d1, w12
    fcvtzs w13, d0
    fcmp d0, d1
    csel w12, w12, w13, gt          ; y at the trunk
    stp w23, w12, [sp]
    stp w25, w9, [sp, #8]
    stp w10, w11, [sp, #16]
    mov x0, sp
    mov w1, #0
    bl tk_limb
    cbz w0, 4f
    ldr w9, [sp, #FA_N]
    cmp w9, #FA_MAX
    b.hs 4f
    add x10, sp, #FA_LIST
    add x10, x10, w9, uxtw #4
    add w9, w9, #1
    str w9, [sp, #FA_N]
    ldp w11, w12, [sp, #12]
    ldr w13, [sp, #20]
    ldr w14, [sp, #4]
    stp w11, w12, [x10]
    stp w13, w14, [x10, #8]
4:  sub w27, w27, #1
    b 1b
5:  ; the trunk, then the limbs
    stp w23, w24, [sp]
    stp w25, w23, [sp, #8]
    ldr w9, [sp, #FA_TOP]
    stp w9, w25, [sp, #16]
    mov x0, sp
    mov w1, #1
    bl tk_limb
    mov w27, #0
6:  ldr w9, [sp, #FA_N]
    cmp w27, w9
    b.hs 7f
    add x10, sp, #FA_LIST
    add x10, x10, w27, uxtw #4
    ldp w11, w12, [x10]
    ldp w13, w14, [x10, #8]
    stp w23, w14, [sp]
    stp w25, w11, [sp, #8]
    stp w12, w13, [sp, #16]
    add w27, w27, #1
    cmp w11, w23
    ccmp w12, w14, #0, eq
    ccmp w13, w25, #0, eq
    b.eq 6b
    sub w0, w14, w24
    bl tk_trim
    b.mi 6b
    mov x0, sp
    mov w1, #1
    bl tk_limb
    b 6b
7:  mov w27, #0
8:  ldr w9, [sp, #FA_N]
    cmp w27, w9
    b.hs 9f
    add x10, sp, #FA_LIST
    add x10, x10, w27, uxtw #4
    add w27, w27, #1
    ldp w1, w2, [x10]
    ldp w3, w14, [x10, #8]
    sub w0, w14, w24
    bl tk_trim
    b.mi 8b
    mov w4, #0
    mov w5, #0
    bl t_attach
    b 8b
9:  LEAVE
; flags of local y w0 against a fifth of the height w26: mi = too low (trimBranches). Uses x9, d0-d2.
tk_trim:
    scvtf d0, w0
    scvtf d1, w26
    MOV64 x9, 0x3fc999999999999a    ; 0.2
    fmov d2, x9
    fmul d1, d1, d2
    fcmp d0, d1
    ret
; tk_limb(x0 i32[6] from and to, w1 1: place it) -> w0 1 all free (makeLimb)
tk_limb:
    ENTER
    ldp w23, w24, [x0]
    ldp w25, w9, [x0, #8]
    ldp w10, w11, [x0, #16]
    str w1, [x22, #TR_MIN]
    subs w9, w9, w23
    cneg w12, w9, mi
    subs w10, w10, w24
    cneg w13, w10, mi
    subs w11, w11, w25
    cneg w14, w11, mi
    cmp w12, w13
    csel w12, w12, w13, gt
    cmp w12, w14
    csel w26, w12, w14, gt          ; steps
    orr w12, w26, w1
    cbz w12, 8f
    scvtf s8, w9
    scvtf s9, w10
    scvtf s10, w11
    scvtf s0, w26
    fdiv s8, s8, s0
    fdiv s9, s9, s0
    fdiv s10, s10, s0
    mov w27, #0
1:  scvtf s0, w27
    fmov s1, #0.5
    fmul s2, s0, s8
    fmul s3, s0, s9
    fmul s4, s0, s10
    fadd s2, s1, s2
    fadd s3, s1, s3
    fadd s4, s1, s4
    fcvtms w9, s2
    fcvtms w10, s3
    fcvtms w11, s4
    add w1, w23, w9
    add w2, w24, w10
    add w3, w25, w11
    ldr w12, [x22, #TR_MIN]
    cbz w12, 2f
    cmp w9, #0                      ; axis: the longer horizontal way, x when equal, else upright
    cneg w9, w9, mi
    cmp w11, #0
    cneg w11, w11, mi
    cmp w9, w11
    mov w4, #2
    csel w4, wzr, w4, ge
    orr w9, w9, w11
    cmp w9, #0
    csinc w4, w4, wzr, ne
    bl t_log
    b 3f
2:  GETF
    tbnz w9, #3, 3f                 ; SFL_LOGS
    bl t_free
    cbz w0, 9f
3:  add w27, w27, #1
    cmp w27, w26
    b.le 1b
8:  mov w0, #1
9:  LEAVE

; ---------------------------------------------------------------------------------------------------
; Mangrove roots
; ---------------------------------------------------------------------------------------------------

; rt_can(w1, w2, w3) -> w0 1 when a root may go there; x23 = RP*
rt_can:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    GETF
    ldp x29, x30, [sp], #16
    mov w10, #(SFL_AIR | SFL_TREEREPL)
    tst w9, w10
    b.ne 1f
    ldr x11, [x23, #RP_GROW]
    BSHAS x11, 0, 9, 10
    cset w0, ne
    ret
1:  mov w0, #1
    ret

; rt_put(x0 SP*, w1, w2, w3): samples the state, wet where there is water, and sets it as a root
rt_put:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    mov x2, x0
    mov w5, w3
    mov w4, w2
    mov w3, w1
    mov x0, x19
    mov x1, x20
    bl _fe_state
    str w0, [sp, #28]
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    GETF
    ubfx w1, w9, #8, #1             ; SFL_WATER
    ldr w0, [sp, #28]
    bl _tr_wet
    mov w4, w0
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    add x0, x22, #TR_ROOTS
    bl _tr_set
    ldp x29, x30, [sp], #32
    ret

; rt_place(w0 y of the ground) -> w0 1 when every root found its place (RootPlacer.placeRoots).
; locals: list, room for all roots
rt_place:
    ENTER 16
    ldr x23, [x21, #TC_ROOT]
    mov w26, w0
1:  ORIGIN w1, w9, w3
    cmp w26, w9
    b.ge 2f
    mov w2, w26
    bl rt_can
    cbz w0, 9f
    add w26, w26, #1
    b 1b
2:  ldr w9, [x23, #RP_LENGTH]
    add w9, w9, #4
    lsl w1, w9, #6                  ; four directions, 16 bytes each
    add w1, w1, #16
    mov x0, x19
    bl _dc_tmp
    str x0, [sp]
    mov x24, x0                     ; next free entry
    ORIGIN w1, w2, w3
    sub w2, w2, #1
    stp w1, w2, [x24], #16
    str w3, [x24, #-8]
    mov w25, #0
3:  ADR x9, _tr_horiz
    ldrb w26, [x9, w25, uxtw]
    ORIGIN w1, w2, w3
    mov w4, w26
    bl _tr_step
    mov x0, x24                     ; where this direction's list starts
    mov w4, #0
    mov w5, w26
    bl rt_grow
    cbz w0, 9f
    ORIGIN w1, w2, w3
    mov w4, w26
    bl _tr_step
    stp w1, w2, [x24], #16
    str w3, [x24, #-8]
    add w25, w25, #1
    cmp w25, #4
    b.ne 3b
    ldr x25, [sp]
4:  ; place them
    ldp w1, w2, [x25]
    ldr w3, [x25, #8]
    GETF
    ldr x11, [x23, #RP_MUDIN]
    BSHAS x11, 0, 9, 10
    b.eq 5f
    ldp w1, w2, [x25]
    ldr w3, [x25, #8]
    ldr x0, [x23, #RP_MUDP]
    bl rt_put
    b 6f
5:  ldp w1, w2, [x25]
    ldr w3, [x25, #8]
    bl rt_can
    cbz w0, 6f
    ldp w1, w2, [x25]
    ldr w3, [x25, #8]
    ldr x0, [x23, #RP_ROOTP]
    bl rt_put
    ldr x9, [x23, #RP_ABOVEP]
    cbz x9, 6f
    RFLOAT
    ldr s1, [x23, #RP_CHANCE]
    fcmp s0, s1
    b.pl 6f
    ldp w1, w2, [x25]
    ldr w3, [x25, #8]
    add w2, w2, #1
    GETF
    tbz w9, #0, 6f                  ; SFL_AIR
    ldp w1, w2, [x25]
    ldr w3, [x25, #8]
    add w2, w2, #1
    ldr x0, [x23, #RP_ABOVEP]
    bl rt_put
6:  add x25, x25, #16
    cmp x25, x24
    b.lo 4b
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; rt_grow(x0 start of the list, w1, w2, w3 position, w4 layer, w5 direction, x23 RP*, x24 end of the list)
; -> w0 1, x24 moved on; 0 when the root is too long (simulateRoots). Calls itself for every block of the root.
rt_grow:
    stp x29, x30, [sp, #-96]!
    mov x29, sp
    stp x25, x26, [sp, #16]
    stp x27, x0, [sp, #32]
    stp w1, w2, [sp, #48]
    stp w3, w4, [sp, #56]
    str w5, [sp, #64]
    ldr w9, [x23, #RP_LENGTH]
    cmp w4, w9
    b.eq 9f
    sub x10, x24, x0
    lsr x10, x10, #4
    cmp w10, w9
    b.gt 9f
    ; where it can go on (potentialRootPositions): bit 0 below, bit 1 beside, bit 2 below beside
    ORIGIN w9, w10, w11
    subs w9, w9, w1
    cneg w9, w9, mi
    subs w10, w10, w2
    cneg w10, w10, mi
    subs w11, w11, w3
    cneg w11, w11, mi
    add w9, w9, w10
    add w26, w9, w11                ; distance from the trunk
    ldr w27, [x23, #RP_WIDTH]
    mov w25, #1
    cmp w26, w27
    b.gt 2f
    RFLOAT
    ldr s1, [x23, #RP_SKEW]
    sub w9, w27, #3
    cmp w26, w9
    b.le 1f
    fcmp s0, s1
    mov w9, #5
    csel w25, w9, w25, mi
    b 2f
1:  fcmp s0, s1
    b.mi 2f
    XRN x12, x20
    tbz x12, #63, 2f
    mov w25, #2
2:  mov w26, #0
3:  lsr w9, w25, w26
    cbz w9, 8f
    tbz w9, #0, 5f
    ldp w1, w2, [sp, #48]
    ldr w3, [sp, #56]
    cbz w26, 4f
    ldr w4, [sp, #64]
    bl _tr_step
4:  cmp w26, #1
    cset w9, ne
    sub w2, w2, w9
    stp w1, w2, [sp, #72]
    str w3, [sp, #80]
    bl rt_can
    cbz w0, 5f
    ldp w1, w2, [sp, #72]
    ldr w3, [sp, #80]
    stp w1, w2, [x24], #16
    str w3, [x24, #-8]
    ldr x0, [sp, #40]
    ldp w4, w5, [sp, #60]
    add w4, w4, #1
    bl rt_grow
    cbz w0, 9f
5:  add w26, w26, #1
    b 3b
8:  mov w0, #1
    b 91f
9:  mov w0, #0
91: ldp x25, x26, [sp, #16]
    ldr x27, [sp, #32]
    ldp x29, x30, [sp], #96
    ret

; ---------------------------------------------------------------------------------------------------
; After the tree: leaf distances and the update of what touches it
; ---------------------------------------------------------------------------------------------------

; t_bounds(x0 PS*): widens TR_MIN and TR_MAX
t_bounds:
    ENTER
    ldr w23, [x0, #PS_N]
    cbz w23, 2f
    mov x24, x0
    ldr x25, [x19, #DW_TMPTOP]
    mov x0, x19
    lsl w1, w23, #4
    bl _dc_tmp
    mov x26, x0
    mov x1, x0
    mov x0, x24
    bl _ps_list
    ldr d0, [x22, #TR_MIN]
    ldr s1, [x22, #TR_MIN+8]
    mov v0.d[1], v1.d[0]
    ldr d2, [x22, #TR_MAX]
    ldr s3, [x22, #TR_MAX+8]
    mov v2.d[1], v3.d[0]
1:  ldr q4, [x26], #16
    smin v0.4s, v0.4s, v4.4s
    smax v2.4s, v2.4s, v4.4s
    subs w23, w23, #1
    b.ne 1b
    str d0, [x22, #TR_MIN]
    mov s1, v0.s[2]
    str s1, [x22, #TR_MIN+8]
    str d2, [x22, #TR_MAX]
    mov s3, v2.s[2]
    str s3, [x22, #TR_MAX+8]
    str x25, [x19, #DW_TMPTOP]
2:  LEAVE

; t_fill(x0 PS*, x1 out or NULL): marks the positions in the shape; writes them packed as x | y<<10 | z<<20
; x23 shape, w24, w25 its strides of x and y -> x0 behind the last
t_fill:
    ENTER
    ldr w26, [x0, #PS_N]
    mov x27, x1
    cbz w26, 2f
    str x0, [x22, #TR_LLOW]
    ldr x9, [x19, #DW_TMPTOP]
    str x9, [x22, #TR_LROOT]
    mov x0, x19
    lsl w1, w26, #4
    bl _dc_tmp
    mov x1, x0
    str x0, [x22, #TR_LLEAF]
    ldr x0, [x22, #TR_LLOW]
    bl _ps_list
    ldr x9, [x22, #TR_LLEAF]
    ldp w10, w11, [x22, #TR_MIN]
    ldr w12, [x22, #TR_MIN+8]
    mov w17, #1
1:  ldp w13, w14, [x9], #16
    ldr w15, [x9, #-8]
    sub w13, w13, w10
    sub w14, w14, w11
    sub w15, w15, w12
    madd w16, w13, w24, w15
    madd w16, w14, w25, w16
    strb w17, [x23, w16, uxtw]
    cbz x27, 11f
    orr w13, w13, w14, lsl #10
    orr w13, w13, w15, lsl #20
    str w13, [x27], #4
11: subs w26, w26, #1
    b.ne 1b
    ldr x9, [x22, #TR_LROOT]
    str x9, [x19, #DW_TMPTOP]
2:  mov x0, x27
    LEAVE

; t_finish(): updateLeaves and updateShapeAtEdge. locals: i32[3] size; segment ends
t_finish:
    ENTER 80
    MOV32 w9, 0x7fffffff
    MOV32 w10, 0x80000000
    stp w9, w9, [x22, #TR_MIN]
    str w9, [x22, #TR_MIN+8]
    stp w10, w10, [x22, #TR_MAX]
    str w10, [x22, #TR_MAX+8]
.irp s, TR_ROOTS, TR_TRUNKS, TR_LEAVES, TR_DECO
    add x0, x22, #\s
    bl t_bounds
.endr
    ldp w9, w10, [x22, #TR_MIN]
    ldr w11, [x22, #TR_MIN+8]
    ldp w12, w13, [x22, #TR_MAX]
    ldr w14, [x22, #TR_MAX+8]
    sub w12, w12, w9
    sub w13, w13, w10
    sub w14, w14, w11
    add w12, w12, #1
    add w13, w13, #1
    add w14, w14, #1
    cmp w12, w13
    csel w9, w12, w13, gt
    cmp w9, w14
    csel w9, w9, w14, gt
    cmp w9, #512
    b.gt 99f
    stp w12, w13, [sp]
    str w14, [sp, #8]
    mul w24, w13, w14               ; stride of x
    mov w25, w14                    ; stride of y
    mul w26, w24, w12               ; cells
    mov x0, x19
    add w1, w26, #15
    and w1, w1, #~15
    str w1, [sp, #12]
    bl _dc_tmp
    mov x23, x0
    ldr w1, [sp, #12]
1:  stp xzr, xzr, [x0], #16
    subs w1, w1, #16
    b.ne 1b
    ; the queue: every cell enters at most once, after the trunk
    ldr w9, [x22, #TR_TRUNKS+PS_N]
    add w1, w26, w9
    lsl w1, w1, #2
    mov x0, x19
    bl _dc_tmp
    str x0, [sp, #16]
    mov x1, x0
    add x0, x22, #TR_TRUNKS
    bl t_fill
    mov x26, x0                     ; end of the queue
    add x0, x22, #TR_DECO
    mov x1, #0
    bl t_fill
    add x0, x22, #TR_ROOTS
    mov x1, #0
    bl t_fill
    ; The present layer lies between [sp, 16] and [sp, 24] and is taken from its end; the next one grows behind
    ; it.
    str x26, [sp, #24]
    str x26, [sp, #32]              ; next to take: just before this
    mov w27, #1                     ; distance
2:  ldr x9, [sp, #32]
    ldr x10, [sp, #16]
    cmp x9, x10
    b.ne 3f
    ldr x10, [sp, #24]
    cmp x10, x26
    b.eq 7f
    str x10, [sp, #16]
    str x26, [sp, #24]
    mov x9, x26
    add w27, w27, #1
3:  ldr w10, [x9, #-4]!
    str x9, [sp, #32]
    and w11, w10, #1023
    ubfx w12, w10, #10, #10
    lsr w13, w10, #20
    stp w11, w12, [sp, #40]
    str w13, [sp, #48]
    str wzr, [sp, #52]              ; direction
4:  ldr w4, [sp, #52]
    ldp w1, w2, [sp, #40]
    ldr w3, [sp, #48]
    bl _tr_step
    ldp w9, w10, [sp]
    ldr w11, [sp, #8]
    cmp w1, w9
    ccmp w2, w10, #2, lo
    ccmp w3, w11, #2, lo
    b.hs 6f
    madd w12, w1, w24, w3
    madd w12, w2, w25, w12
    ldrb w13, [x23, w12, uxtw]
    cbnz w13, 6f
    str w12, [sp, #56]
    orr w13, w1, w2, lsl #10
    orr w13, w13, w3, lsl #20
    str w13, [sp, #60]
    ldp w9, w10, [x22, #TR_MIN]
    ldr w11, [x22, #TR_MIN+8]
    add w1, w1, w9
    add w2, w2, w10
    add w3, w3, w11
    stp w1, w2, [sp, #64]
    str w3, [sp, #72]
    GETF
    tbnz w9, #0, 6f                 ; SFL_AIR
    tbnz w9, #4, 6f                 ; SFL_KEEPLEAF
    mov w13, w0
    str w13, [sp, #76]
    mov w1, #K_distance
    bl _bx_pget
    cmp w0, #0
    b.le 6f
    cmp w0, w27
    b.lt 6f
    ldr w0, [sp, #76]
    mov w1, #K_distance
    mov w2, w27
    bl _bx_pset
    mov w4, w0
    ldp w1, w2, [sp, #64]
    ldr w3, [sp, #72]
    mov x0, x19
    mov w5, #19
    bl _dc_set
    ldp w12, w13, [sp, #56]
    mov w9, #1
    strb w9, [x23, w12, uxtw]
    cmp w27, #6
    b.ge 6f
    str w13, [x26], #4
6:  ldr w4, [sp, #52]
    add w4, w4, #1
    str w4, [sp, #52]
    cmp w4, #6
    b.ne 4b
    b 2b
7:  add x0, x22, #TR_LEAVES
    mov x1, #0
    bl t_fill
    ldp w0, w1, [sp]
    ldr w2, [sp, #8]
    mov x3, x23
    add x4, x22, #TR_MIN
    mov w5, #3
    bl _tr_edges
    LEAVE
99: mov x0, x19
    b _dc_fail

; _tr_edges(w0, w1, w2 size in x, y, z, x3 u8 cells [x][y][z], x4 i32[3] lowest corner, w5 UPD_*), x19 DW*:
; every outer face of the filled cells is updated (updateShapeAtEdge, in the order of forAllFaces)
FN _tr_edges
    ENTER 80
    stp w0, w1, [sp]
    str w2, [sp, #8]
    mov x20, x3
    mov x21, x4
    str w5, [sp, #12]
    mul w9, w1, w2                  ; strides
    stp w9, w2, [sp, #16]
    mov w9, #1
    str w9, [sp, #24]
    ADR x22, te_pass
    mov w23, #3
1:  ldrb w9, [x22]                  ; axes: outer, inner, line
    ldrb w10, [x22, #1]
    ldrb w11, [x22, #2]
    mov x12, sp
    add x13, sp, #16
    ldr w14, [x12, w9, uxtw #2]
    ldr w15, [x12, w10, uxtw #2]
    ldr w16, [x12, w11, uxtw #2]
    stp w14, w15, [sp, #32]
    str w16, [sp, #40]
    ldr w14, [x13, w9, uxtw #2]
    ldr w15, [x13, w10, uxtw #2]
    ldr w28, [x13, w11, uxtw #2]
    stp w14, w15, [sp, #44]
    mov w24, #0                     ; outer
2:  mov w25, #0                     ; inner
3:  ldp w14, w15, [sp, #44]
    mul w9, w24, w14
    madd w9, w25, w15, w9
    add x26, x20, w9, uxtw          ; cell
    mov w27, #0                     ; along the line; the cell before is in w15
    mov w15, #0
4:  ldr w16, [sp, #40]
    mov w14, #0
    cmp w27, w16
    b.eq 5f
    ldrb w14, [x26]
5:  cmp w14, w15
    b.eq 6f
    str w14, [sp, #52]
    ldrb w9, [x22]
    ldrb w10, [x22, #1]
    ldrb w11, [x22, #2]
    add x12, sp, #56
    str w24, [x12, w9, uxtw #2]
    str w25, [x12, w10, uxtw #2]
    cmp w14, #0
    cset w13, eq
    sub w16, w27, w13
    str w16, [x12, w11, uxtw #2]
    ldrb w4, [x22, #3]              ; the face before a cell; the one behind it has the next number
    add w4, w4, w13
    ldp w1, w2, [x12]
    ldr w3, [x12, #8]
    ldp w9, w10, [x21]
    ldr w11, [x21, #8]
    add w1, w1, w9
    add w2, w2, w10
    add w3, w3, w11
    ldr w5, [sp, #12]
    mov x0, x19
    bl _dc_shapeface
    ldr w14, [sp, #52]
6:  mov w15, w14
    add x26, x26, w28, uxtw
    ldr w16, [sp, #40]
    add w27, w27, #1
    cmp w27, w16
    b.le 4b
    ldr w15, [sp, #36]
    add w25, w25, #1
    cmp w25, w15
    b.lt 3b
    ldr w14, [sp, #32]
    add w24, w24, #1
    cmp w24, w14
    b.lt 2b
    add x22, x22, #4
    subs w23, w23, #1
    b.ne 1b
    LEAVE
.section __TEXT,__const
te_pass: .byte 0,1,2,2, 2,0,1,0, 1,2,0,4    ; outer, inner, line, face before (north, down, west)
.text
