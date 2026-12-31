; Tree decorators and fallen trees.
; After reference/horizon crates/horizon-world/src/worldgen/tree/{decorator,fallen}.rs. Registers: treepriv.inc.
.include "treepriv.inc"
.text

FEATURE "fallen_tree", tf_compile, tf_place

    .section __DATA,__const
    .p2align 3
td_types:
    TYP "trunk_vine", dc_trunkvine
    TYP "leave_vine", dc_leavevine
    TYP "cocoa", dc_cocoa
    TYP "beehive", dc_beehive
    TYP "alter_ground", dc_alter
    TYP "attached_to_leaves", dc_onleaves
    TYP "attached_to_logs", dc_onlogs
    TYP "creaking_heart", dc_heart
    TYP "pale_moss", dc_palemoss
    TYP "place_on_ground", dc_onground
    TYP "shelf_mushroom", dc_shelf
    TYPEND

; ---------------------------------------------------------------------------------------------------
; Compile
; ---------------------------------------------------------------------------------------------------

; _tr_decocomp(DD*, JN* array) -> x0 object*[], w1 count
FN _tr_decocomp
    ENTER 16
    mov x19, x0
    mov x20, x1
    ldr w21, [x20, #JN_COUNT]
    lsl w1, w21, #3
    add w1, w1, #8
    bl _fc_alloc
    str x0, [sp]
    mov x22, x0
    ldr x20, [x20, #JN_CHILD]
1:  cbz x20, 2f
    mov x0, x19
    mov w1, #DO_SIZE
    bl _fc_alloc
    str x0, [x22], #8
    mov x1, x20
    mov x2, x19
    ADR x3, td_types
    CSTR x4, "tree decorator"
    bl _tr_kind
    ldr x20, [x20, #JN_NEXT]
    b 1b
2:  ldr x0, [sp]
    mov w1, w21
    LEAVE

; compile functions: (x0 DO*, x1 JN*, x2 DD*)
.macro DCIN fn
    ENTER
    mov x21, x0
    mov x20, x1
    mov x19, x2
    ADR x9, \fn
    str x9, [x21]
.endm
.macro DCF key, n
    JGET x20, "\key", _jd_f32
    str s0, [x21, #DO_F+4*\n]
.endm
.macro DCI key, n
    JGET x20, "\key", _jd_i32
    str w0, [x21, #DO_I+4*\n]
.endm
.macro DCIOPT key, dflt, n
    mov w22, #\dflt
    JOPT x20, "\key"
    cbz x0, 1f
    bl _jd_i32
    mov w22, w0
1:  str w22, [x21, #DO_I+4*\n]
.endm
.macro DCPROV key
    JARG x19, x20, "\key"
    bl _fc_prov
    str x0, [x21, #DO_PTR]
.endm
; w0 = the default state of a block, then with a property
.macro DST name
    CSTR x0, "minecraft:\name"
    bl _st_find
.endm
.macro DWITH prop, val
    CSTR x1, "\prop"
    CSTR x2, "\val"
    bl _st_with
.endm
; the list of directions
dc_dirs:
    ENTER
    mov x0, x20
    CSTR x1, "directions"
    bl _jd_need
    ldr w22, [x0, #JN_COUNT]
    sub w9, w22, #1
    cmp w9, #16
    b.hs 9f
    str w22, [x21, #DO_NDIR]
    add x23, x21, #DO_DIRS
    ldr x22, [x0, #JN_CHILD]
1:  cbz x22, 2f
    mov x0, x22
    bl _dk_dir
    strb w0, [x23], #1
    ldr x22, [x22, #JN_NEXT]
    b 1b
2:  LEAVE
9:  CSTR x0, "decoration: a decorator with no or too many directions"
    b _rt_panic
; vines on the side that looks at the tree, for the neighbours in the order west, east, north, south
dc_vines:
    ENTER
.irp n, 0, 1, 2, 3
    DST vine
.if \n == 0
    DWITH east, true
.elseif \n == 1
    DWITH west, true
.elseif \n == 2
    DWITH south, true
.else
    DWITH north, true
.endif
    str w0, [x21, #DO_ST+4*\n]
.endr
    LEAVE
dc_trunkvine:
    DCIN td_trunkvine
    bl dc_vines
    LEAVE
dc_leavevine:
    DCIN td_leavevine
    DCF "probability", 0
    bl dc_vines
    LEAVE
; states of the block w0 with facing = N, E, S, W at x23, one direction after the other
dc_facings:
    ENTER
    mov w24, w0
.irp d, north, east, south, west
    mov w0, w24
    DWITH facing, \d
    str w0, [x23], #4
.endr
    LEAVE
dc_cocoa:
    DCIN td_cocoa
    DCF "probability", 0
    add x23, x21, #DO_ST
.irp a, 0, 1, 2
    DST cocoa
    DWITH age, \a
    bl dc_facings
    add x23, x23, #16
.endr
    LEAVE
dc_shelf:
    DCIN td_shelf
    DCF "probability", 0
    add x23, x21, #DO_ST
.irp a, 0, 1
    DST shelf_mushroom
    DWITH age, \a
    bl dc_facings
    add x23, x23, #16
.endr
    LEAVE
dc_beehive:
    DCIN td_beehive
    DCF "probability", 0
    DST bee_nest
    DWITH facing, south
    str w0, [x21, #DO_ST]
    LEAVE
dc_alter:
    DCIN td_alter
    DCPROV "provider"
    LEAVE
dc_onleaves:
    DCIN td_onleaves
    DCF "probability", 0
    DCI "exclusion_radius_xz", 0
    DCI "exclusion_radius_y", 1
    DCI "required_empty_blocks", 2
    DCPROV "block_provider"
    bl dc_dirs
    LEAVE
dc_onlogs:
    DCIN td_onlogs
    DCF "probability", 0
    DCPROV "block_provider"
    bl dc_dirs
    LEAVE
dc_heart:
    DCIN td_heart
    DCF "probability", 0
    DST creaking_heart
    DWITH creaking_heart_state, dormant
    DWITH natural, true
    str w0, [x21, #DO_ST]
    LEAVE
dc_palemoss:
    DCIN td_palemoss
    DCF "leaves_probability", 0
    DCF "trunk_probability", 1
    DCF "ground_probability", 2
    mov x0, x19
    CSTR x1, "minecraft:pale_moss_patch"
    bl _fc_find_feature
    str x0, [x21, #DO_PTR]
    DST pale_hanging_moss
    DWITH tip, false
    str w0, [x21, #DO_ST]
    DST pale_hanging_moss
    DWITH tip, true
    str w0, [x21, #DO_ST+4]
    LEAVE
dc_onground:
    DCIN td_onground
    DCIOPT "tries", 128, 0
    DCIOPT "radius", 2, 1
    DCIOPT "height", 1, 2
    DCPROV "block_state_provider"
    LEAVE

; ---------------------------------------------------------------------------------------------------
; Lists
; ---------------------------------------------------------------------------------------------------

; td_sorted(x0 PS*, x1 where the pointer goes, x2 where the count goes): the positions in the set's order, stably
; sorted by y
td_sorted:
    ENTER 16
    mov x23, x0
    mov x24, x1
    ldr w25, [x0, #PS_N]
    str w25, [x2]
    str xzr, [x1]
    cbz w25, 9f
    mov x0, x19
    lsl w1, w25, #4
    bl _dc_tmp
    str x0, [x24]
    ldr x26, [x19, #DW_TMPTOP]      ; what follows is given back
    mov x0, x19
    lsl w1, w25, #4
    bl _dc_tmp
    mov x27, x0
    mov x1, x0
    mov x0, x23
    bl _ps_list
    ; counting sort
    ldr w9, [x27, #4]
    mov w10, w9                     ; lowest and highest
    mov x11, x27
    mov w12, w25
1:  ldr w13, [x11, #4]
    add x11, x11, #16
    cmp w13, w9
    csel w9, w13, w9, lt
    cmp w13, w10
    csel w10, w13, w10, gt
    subs w12, w12, #1
    b.ne 1b
    mov w23, w9
    sub w9, w10, w9
    add w28, w9, #2                 ; counters: one more than there are heights
    sub w9, w28, #1
    str w9, [sp]
    mov x0, x19
    lsl w1, w28, #2
    bl _dc_tmp
    mov x9, x0
2:  str wzr, [x9], #4
    subs w28, w28, #1
    b.ne 2b
    mov x11, x27
    mov w12, w25
3:  ldr w13, [x11, #4]
    add x11, x11, #16
    sub w13, w13, w23
    add x14, x0, w13, uxtw #2
    ldr w15, [x14]
    add w15, w15, #1
    str w15, [x14]
    subs w12, w12, #1
    b.ne 3b
    mov x9, x0                      ; counts -> first places
    mov w12, #0
    ldr w13, [sp]
4:  ldr w14, [x9]
    str w12, [x9], #4
    add w12, w12, w14
    subs w13, w13, #1
    b.ne 4b
    ldr x24, [x24]
    mov x11, x27
    mov w12, w25
5:  ldr q0, [x11], #16
    ldr w13, [x11, #-12]
    sub w13, w13, w23
    add x14, x0, w13, uxtw #2
    ldr w15, [x14]
    add w16, w15, #1
    str w16, [x14]
    add x16, x24, w15, uxtw #4
    str q0, [x16]
    subs w12, w12, #1
    b.ne 5b
    str x26, [x19, #DW_TMPTOP]
9:  LEAVE

; _tr_lists(): the lists of the decorators; TR_LLOW = the lowest logs or roots (getLowestTrunkOrRootOfTree)
FN _tr_lists
    ENTER
    add x0, x22, #TR_TRUNKS
    add x1, x22, #TR_LLOGS
    add x2, x22, #TR_NLOG
    bl td_sorted
    add x0, x22, #TR_LEAVES
    add x1, x22, #TR_LLEAF
    add x2, x22, #TR_NLEAF
    bl td_sorted
    add x0, x22, #TR_ROOTS
    add x1, x22, #TR_LROOT
    add x2, x22, #TR_NROOT
    bl td_sorted
    ldr x9, [x22, #TR_LLOGS]
    ldr w10, [x22, #TR_NLOG]
    ldr x11, [x22, #TR_LROOT]
    ldr w12, [x22, #TR_NROOT]
    cbz w12, 8f
    cbz w10, 7f
    ldr w13, [x9, #4]
    ldr w14, [x11, #4]
    cmp w13, w14
    b.ne 7f
    ; both
    add w23, w10, w12
    mov x0, x19
    lsl w1, w23, #4
    bl _dc_tmp
    str x0, [x22, #TR_LLOW]
    str w23, [x22, #TR_NLOW]
    ldr x9, [x22, #TR_LLOGS]
    ldr w10, [x22, #TR_NLOG]
1:  ldr q0, [x9], #16
    str q0, [x0], #16
    subs w10, w10, #1
    b.ne 1b
    ldr x9, [x22, #TR_LROOT]
    ldr w10, [x22, #TR_NROOT]
2:  ldr q0, [x9], #16
    str q0, [x0], #16
    subs w10, w10, #1
    b.ne 2b
    LEAVE
7:  mov x9, x11
    mov w10, w12
8:  str x9, [x22, #TR_LLOW]
    str w10, [x22, #TR_NLOW]
    LEAVE

; _tr_decorate(x0 object*[], w1 count)
FN _tr_decorate
    ENTER
    mov x23, x0
    mov w24, w1
; What a decorator takes of the scratch stays taken until the tree is done: the set of decorations grows there, too.
1:  cbz w24, 2f
    ldr x0, [x23], #8
    ldr x16, [x0]
    blr x16
    sub w24, w24, #1
    b 1b
2:  LEAVE

; td_set(w1, w2, w3, w4 state)
td_set:
    add x0, x22, #TR_DECO
    b _tr_set

; td_air(w1, w2, w3) -> w0 is it air. Keeps nothing.
td_air:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    GETF
    and w0, w9, #SFL_AIR
    ldp x29, x30, [sp], #16
    ret

; td_shuffled(x0 list, w1 count) -> x0 a shuffled copy
td_shuffled:
    ENTER
    mov x23, x0
    mov w24, w1
    cbz w24, 2f
    mov x0, x19
    lsl w1, w24, #4
    bl _dc_tmp
    mov x25, x0
    mov w9, w24
1:  ldr q0, [x23], #16
    str q0, [x0], #16
    subs w9, w9, #1
    b.ne 1b
    mov x0, x20
    mov x1, x25
    mov w2, w24
    mov w3, #16
    bl _dc_shuffle
2:  mov x0, x25
    LEAVE

; td_side(w1, w2, w3 position, x4 DO*) -> w1, w2, w3 beside it in one of the decorator's directions, w4 direction.
; One draw.
td_side:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    mov x5, x4
    mov x0, x20
    ldr w1, [x5, #DO_NDIR]
    bl _dk_bound
    add x5, x5, #DO_DIRS
    ldrb w4, [x5, w0, uxtw]
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    ldp x29, x30, [sp], #32
    b _tr_step

; ---------------------------------------------------------------------------------------------------
; Decorators: (x0 DO*)
; ---------------------------------------------------------------------------------------------------
.section __TEXT,__const
td_wens: .byte 4, 5, 2, 3           ; the order of vines
.text

; Walks a list: x24 entry, w25 left. The body starts at 1 and jumps to 7.
.macro EACH list, n
    ldr x24, [x22, #\list]
    ldr w25, [x22, #\n]
1:  cbz w25, 9f
.endm
.macro NEXTONE
7:  add x24, x24, #16
    sub w25, w25, #1
    b 1b
9:
.endm
.macro POS x, y, z
    ldp \x, \y, [x24]
    ldr \z, [x24, #8]
.endm

td_trunkvine:
    ENTER 16
    mov x23, x0
    EACH TR_LLOGS, TR_NLOG
    mov w26, #0
2:  BOUND 3
    cbz w0, 3f
    POS w1, w2, w3
    ADR x9, td_wens
    ldrb w4, [x9, w26, uxtw]
    bl _tr_step
    stp w1, w2, [sp]
    str w3, [sp, #8]
    bl td_air
    cbz w0, 3f
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    add x9, x23, #DO_ST
    ldr w4, [x9, w26, uxtw #2]
    bl td_set
3:  add w26, w26, #1
    cmp w26, #4
    b.ne 2b
    NEXTONE
    LEAVE

td_leavevine:
    ENTER 16
    mov x23, x0
    EACH TR_LLEAF, TR_NLEAF
    mov w26, #0
2:  RFLOAT
    ldr s1, [x23, #DO_F]
    fcmp s0, s1
    b.pl 5f
    POS w1, w2, w3
    ADR x9, td_wens
    ldrb w4, [x9, w26, uxtw]
    bl _tr_step
    stp w1, w2, [sp]
    str w3, [sp, #8]
    bl td_air
    cbz w0, 5f
    mov w27, #5                     ; one and up to four below; the fifth look down draws nothing
3:  ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    add x9, x23, #DO_ST
    ldr w4, [x9, w26, uxtw #2]
    bl td_set
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    sub w2, w2, #1
    str w2, [sp, #4]
    bl td_air
    cbz w0, 5f
    subs w27, w27, #1
    b.ne 3b
5:  add w26, w26, #1
    cmp w26, #4
    b.ne 2b
    NEXTONE
    LEAVE

td_cocoa:
    ENTER 16
    mov x23, x0
    RFLOAT
    ldr s1, [x23, #DO_F]
    fcmp s0, s1
    b.pl 9f
    ldr w9, [x22, #TR_NLOG]
    cbz w9, 9f
    ldr x9, [x22, #TR_LLOGS]
    ldr w27, [x9, #4]
    EACH TR_LLOGS, TR_NLOG
    ldr w9, [x24, #4]
    sub w9, w9, w27
    cmp w9, #2
    b.gt 7f
    mov w26, #0
2:  RFLOAT
    fmov s1, #0.25
    fcmp s0, s1
    b.gt 3f
    ADR x9, _tr_horiz
    ldrb w4, [x9, w26, uxtw]
    eor w4, w4, #1                  ; on the other side
    POS w1, w2, w3
    bl _tr_step
    stp w1, w2, [sp]
    str w3, [sp, #8]
    bl td_air
    cbz w0, 3f
    BOUND 3
    add w9, w26, w0, lsl #2
    add x10, x23, #DO_ST
    ldr w4, [x10, w9, uxtw #2]
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    bl td_set
3:  add w26, w26, #1
    cmp w26, #4
    b.ne 2b
    NEXTONE
    LEAVE

; alter_ground: circles of ground around the lowest logs
td_alter:
    ENTER
    mov x23, x0
    ldr w9, [x22, #TR_NLOW]
    cbz w9, 9f
    ldr x9, [x22, #TR_LLOW]
    ldr w26, [x9, #4]
    EACH TR_LLOW, TR_NLOW
    ldr w9, [x24, #4]
    cmp w9, w26
    b.ne 7f
.irp c, 0, 1, 2, 3                  ; (-1,-1) (2,-1) (-1,2) (2,2)
    POS w1, w2, w3
.if \c & 1
    add w1, w1, #2
.else
    sub w1, w1, #1
.endif
.if \c & 2
    add w3, w3, #2
.else
    sub w3, w3, #1
.endif
    mov x0, x23
    bl td_circle
.endr
    mov w27, #5
2:  BOUND 64
    and w9, w0, #7
    lsr w10, w0, #3
    sub w11, w9, #1
    sub w12, w10, #1
    cmp w11, #6
    ccmp w12, #6, #2, lo
    b.lo 3f                         ; not at the edge of the 8 x 8 square
    POS w1, w2, w3
    add w1, w1, w9
    sub w1, w1, #3
    add w3, w3, w10
    sub w3, w3, #3
    mov x0, x23
    bl td_circle
3:  subs w27, w27, #1
    b.ne 2b
    NEXTONE
    LEAVE
; td_circle(x0 DO*, w1, w2, w3): a 5x5 square without its corners
td_circle:
    ENTER 16
    ldr x23, [x0, #DO_PTR]
    stp w1, w2, [sp]
    str w3, [sp, #8]
    mov w24, #-2
1:  mov w25, #-2
2:  mul w9, w24, w24
    mul w10, w25, w25
    add w9, w9, w10
    cmp w9, #8
    b.eq 6f
    mov w26, #2                     ; from two above to three below
3:  ldp w3, w4, [sp]
    ldr w5, [sp, #8]
    add w3, w3, w24
    add w4, w4, w26
    add w5, w5, w25
    mov x0, x19
    mov x1, x20
    mov x2, x23
    bl _fe_state_opt
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    add w1, w1, w24
    add w2, w2, w26
    add w3, w3, w25
    tbnz w0, #31, 4f
    mov w4, w0
    bl td_set
    b 6f
4:  bl td_air
    cbnz w0, 5f
    tbnz w26, #31, 6f
5:  sub w26, w26, #1
    cmn w26, #3
    b.ge 3b
6:  add w25, w25, #1
    cmp w25, #2
    b.le 2b
    add w24, w24, #1
    cmp w24, #2
    b.le 1b
    LEAVE

; attached_to_leaves: locals: position; the blocks around earlier ones are out, kept as their centres
.set OL_CENT, 16                    ; centres i32[4], their number
.set OL_NC, 24
.set OL_DIR, 28
td_onleaves:
    ENTER 32
    mov x23, x0
    ldr x0, [x22, #TR_LLEAF]
    ldr w1, [x22, #TR_NLEAF]
    cbz w1, 9f
    mov w25, w1
    bl td_shuffled
    mov x24, x0
    mov x0, x19
    lsl w1, w25, #4
    bl _dc_tmp
    str x0, [sp, #OL_CENT]
    str wzr, [sp, #OL_NC]
1:  cbz w25, 9f
    POS w1, w2, w3
    mov x4, x23
    bl td_side
    stp w1, w2, [sp]
    stp w3, wzr, [sp, #8]
    str w4, [sp, #OL_DIR]
    ; near one that is there already?
    ldr x9, [sp, #OL_CENT]
    ldr w10, [sp, #OL_NC]
    ldp w11, w12, [x23, #DO_I]
2:  cbz w10, 3f
    ldp w13, w14, [x9], #16
    ldr w15, [x9, #-8]
    sub w10, w10, #1
    subs w13, w13, w1
    cneg w13, w13, mi
    subs w14, w14, w2
    cneg w14, w14, mi
    subs w15, w15, w3
    cneg w15, w15, mi
    cmp w13, w11
    ccmp w14, w12, #0, le
    ccmp w15, w11, #0, le
    b.gt 2b
    b 7f
3:  RFLOAT
    ldr s1, [x23, #DO_F]
    fcmp s0, s1
    b.pl 7f
    ldr w26, [x23, #DO_I+8]         ; empty blocks it needs
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    fmov s8, w1
    fmov s9, w2
    fmov s10, w3
4:  bl td_air
    cbz w0, 7f
    subs w26, w26, #1
    b.eq 5f
    fmov w1, s8
    fmov w2, s9
    fmov w3, s10
    ldr w4, [sp, #OL_DIR]
    bl _tr_step
    fmov s8, w1
    fmov s9, w2
    fmov s10, w3
    b 4b
5:  ldr x9, [sp, #OL_CENT]
    ldr w10, [sp, #OL_NC]
    ldr q0, [sp]
    add x9, x9, w10, uxtw #4
    str q0, [x9]
    add w10, w10, #1
    str w10, [sp, #OL_NC]
    bl td_provide
    NEXTONE
    LEAVE
; td_provide(x23 DO*, position at the caller's [sp]): a state of the decorator's provider
td_provide:
    ldp w3, w4, [sp]
    ldr w5, [sp, #8]
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w3, w4, [sp, #16]
    str w5, [sp, #24]
    mov x0, x19
    mov x1, x20
    ldr x2, [x23, #DO_PTR]
    bl _fe_state
    mov w4, w0
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    ldp x29, x30, [sp], #32
    b td_set

td_onlogs:
    ENTER 16
    mov x23, x0
    ldr x0, [x22, #TR_LLOGS]
    ldr w1, [x22, #TR_NLOG]
    cbz w1, 9f
    mov w25, w1
    bl td_shuffled
    mov x24, x0
1:  cbz w25, 9f
    POS w1, w2, w3
    mov x4, x23
    bl td_side
    stp w1, w2, [sp]
    str w3, [sp, #8]
    RFLOAT
    ldr s1, [x23, #DO_F]
    fcmp s0, s1
    b.gt 7f
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    bl td_air
    cbz w0, 7f
    bl td_provide
    NEXTONE
    LEAVE

td_heart:
    ENTER
    mov x23, x0
    ldr w25, [x22, #TR_NLOG]
    cbz w25, 9f
    RFLOAT
    ldr s1, [x23, #DO_F]
    fcmp s0, s1
    b.pl 9f
    ldr x0, [x22, #TR_LLOGS]
    mov w1, w25
    bl td_shuffled
    mov x24, x0
1:  cbz w25, 9f
    mov w26, #0
2:  POS w1, w2, w3
    mov w4, w26
    bl _tr_step
    GETF
    tst w9, #SFL_LOGS
    b.eq 7f
    add w26, w26, #1
    cmp w26, #6
    b.ne 2b
    POS w1, w2, w3
    ldr w4, [x23, #DO_ST]
    bl td_set
    b 9f
    NEXTONE
    LEAVE

td_palemoss:
    ENTER
    mov x23, x0
    ldr w25, [x22, #TR_NLOG]
    cbz w25, 9f
    ldr x0, [x22, #TR_LLOGS]
    mov w1, w25
    bl td_shuffled
    mov x24, x0                     ; the first of the lowest
1:  subs w25, w25, #1
    b.eq 2f
    add x0, x0, #16
    ldr w9, [x0, #4]
    ldr w10, [x24, #4]
    cmp w9, w10
    csel x24, x0, x24, lt
    b 1b
2:  RFLOAT
    ldr s1, [x23, #DO_F+8]
    fcmp s0, s1
    b.pl 3f
    ldr x2, [x23, #DO_PTR]
    cbz x2, 3f
    POS w3, w4, w5
    add w4, w4, #1
    mov x0, x19
    mov x1, x20
    bl _fe_feature
3:  ldr s8, [x23, #DO_F+4]
    ldr x24, [x22, #TR_LLOGS]
    ldr w25, [x22, #TR_NLOG]
    bl td_hanging
    ldr s8, [x23, #DO_F]
    ldr x24, [x22, #TR_LLEAF]
    ldr w25, [x22, #TR_NLEAF]
    bl td_hanging
9:  LEAVE
; td_hanging(x23 DO*, x24 list, w25 count, s8 chance): moss below the blocks
td_hanging:
    ENTER 16
1:  cbz w25, 9f
    RFLOAT
    fcmp s0, s8
    b.pl 7f
    POS w1, w2, w3
    sub w2, w2, #1
    stp w1, w2, [sp]
    str w3, [sp, #8]
    bl td_air
    cbz w0, 7f
2:  ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    sub w2, w2, #1
    bl td_air
    cbz w0, 3f
    RFLOAT
    fmov s1, #0.5
    fcmp s0, s1
    b.mi 3f
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    ldr w4, [x23, #DO_ST]
    bl td_set
    ldr w9, [sp, #4]
    sub w9, w9, #1
    str w9, [sp, #4]
    b 2b
3:  ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    ldr w4, [x23, #DO_ST+4]
    bl td_set
    NEXTONE
    LEAVE

; place_on_ground. locals: position; lowest x, y, z, highest x, y, z
td_onground:
    ENTER 48
    mov x23, x0
    ldr w25, [x22, #TR_NLOW]
    cbz w25, 9f
    ldr x24, [x22, #TR_LLOW]
    ldp w9, w26, [x24]
    ldr w11, [x24, #8]
    mov w10, w9
    mov w12, w11
1:  ldp w13, w14, [x24]
    ldr w15, [x24, #8]
    add x24, x24, #16
    cmp w14, w26
    b.ne 2f
    cmp w13, w9
    csel w9, w13, w9, lt
    cmp w13, w10
    csel w10, w13, w10, gt
    cmp w15, w11
    csel w11, w15, w11, lt
    cmp w15, w12
    csel w12, w15, w12, gt
2:  subs w25, w25, #1
    b.ne 1b
    ldp w13, w14, [x23, #DO_I+4]    ; radius, height
    sub w9, w9, w13
    add w10, w10, w13
    sub w11, w11, w13
    add w12, w12, w13
    sub w15, w26, w14
    add w16, w26, w14
    stp w9, w15, [sp, #16]
    str w11, [sp, #24]
    stp w10, w16, [sp, #28]
    str w12, [sp, #36]
    ldr w25, [x23, #DO_I]
3:  cbz w25, 9f
.irp a, 0, 4, 8
    mov x0, x20
    ldr w1, [sp, #16+\a]
    ldr w2, [sp, #28+\a]
    bl _wr_between
    str w0, [sp, #\a]
.endr
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    add w2, w2, #1
    GETF
    tbnz w9, #0, 4f                 ; SFL_AIR
    tbz w9, #5, 6f                  ; SFL_VINE
4:  ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    GETF
    tst w9, #SFL_SOLIDRENDER
    b.eq 6f
    mov x0, x19
    mov w1, #PH_NOLEAVES
    ldr w2, [sp]
    ldr w3, [sp, #8]
    bl _dc_heightat
    ldr w9, [sp, #4]
    add w9, w9, #1
    str w9, [sp, #4]
    cmp w0, w9
    b.gt 6f
    bl td_provide
6:  sub w25, w25, #1
    b 3b
9:  LEAVE

; beehive. locals: position, NBT
td_beehive:
    ENTER 512
    mov x23, x0
    ldr w25, [x22, #TR_NLOG]
    cbz w25, 9f
    RFLOAT
    ldr s1, [x23, #DO_F]
    fcmp s0, s1
    b.pl 9f
    ldr x24, [x22, #TR_LLOGS]
    ldr w26, [x24, #4]
    add w26, w26, #1                ; one above the first log
    ldr w9, [x22, #TR_NLEAF]
    cbz w9, 1f
    ldr x9, [x22, #TR_LLEAF]
    ldr w9, [x9, #4]
    sub w9, w9, #1
    cmp w9, w26
    csel w26, w9, w26, gt
    b 2f
1:  BOUND 3
    add w26, w26, w0
    add x9, x24, w25, uxtw #4
    ldr w9, [x9, #-12]
    cmp w26, w9
    csel w26, w26, w9, lt
2:  ; the places beside the logs at that height: east, south, west
    mov x0, x19
    mov w9, #48
    mul w1, w25, w9
    bl _dc_tmp
    mov x27, x0
    mov w9, #0
3:  ldp w10, w11, [x24], #16
    ldr w12, [x24, #-8]
    cmp w11, w26
    b.ne 4f
    add w13, w10, #1
    stp w13, w11, [x0], #48
    stp w12, wzr, [x0, #-40]
    add w13, w12, #1
    stp w10, w11, [x0, #-32]
    stp w13, wzr, [x0, #-24]
    sub w13, w10, #1
    stp w13, w11, [x0, #-16]
    stp w12, wzr, [x0, #-8]
    add w9, w9, #3
4:  subs w25, w25, #1
    b.ne 3b
    mov w25, w9
    cbz w25, 9f
    mov x24, x27
    mov x0, x20
    mov x1, x27
    mov w2, w25
    mov w3, #16
    bl _dc_shuffle
5:  cbz w25, 9f
    POS w1, w2, w3
    bl td_air
    cbz w0, 6f
    POS w1, w2, w3
    add w3, w3, #1
    bl td_air
    cbz w0, 6f
    POS w1, w2, w3
    ldr w4, [x23, #DO_ST]
    bl td_set
    POS w1, w2, w3
    mov x0, x19
    bl _dc_get
    ldr w9, [x23, #DO_ST]
    cmp w0, w9
    b.ne 9f
    bl td_bees
    b 9f
6:  add x24, x24, #16
    sub w25, w25, #1
    b 5b
9:  LEAVE
; td_bees(x24 position): the nest's block entity with two or three bees (Occupant.create)
td_bees:
    ENTER 512
    BOUND 2
    add w25, w0, #2
    mov w26, #0
1:  BOUND 599
    add x9, sp, #496
    str w0, [x9, w26, uxtw #2]
    add w26, w26, #1
    cmp w26, w25
    b.ne 1b
    mov x0, sp
    mov w1, #8
    CSTR x2, "id"
    bl _f2_ntag
    CSTR x1, "minecraft:beehive"
    bl _f2_nstr
    mov w1, #9
    CSTR x2, "bees"
    bl _f2_ntag
    mov w9, #10                     ; a list of compounds
    strb w9, [x0], #1
    rev w9, w25
    str w9, [x0], #4
    mov w26, #0
2:  mov w1, #10
    CSTR x2, "entity_data"
    bl _f2_ntag
    mov w1, #8
    CSTR x2, "id"
    bl _f2_ntag
    CSTR x1, "minecraft:bee"
    bl _f2_nstr
    strb wzr, [x0], #1
    mov w1, #3
    CSTR x2, "ticks_in_hive"
    bl _f2_ntag
    add x9, sp, #496
    ldr w9, [x9, w26, uxtw #2]
    rev w9, w9
    str w9, [x0], #4
    mov w1, #3
    CSTR x2, "min_ticks_in_hive"
    bl _f2_ntag
    mov w9, #600
    rev w9, w9
    str w9, [x0], #4
    strb wzr, [x0], #1
    add w26, w26, #1
    cmp w26, w25
    b.ne 2b
    strb wzr, [x0], #1
    mov x4, sp
    sub x5, x0, x4
    POS w1, w2, w3
    mov x0, x19
    bl _dc_be
    LEAVE

; shelf_mushroom. locals: position; two facings as numbers of N, E, S, W
td_shelf:
    ENTER 32
    mov x23, x0
    RFLOAT
    ldr s1, [x23, #DO_F]
    fcmp s0, s1
    b.pl 9f
    ldr w25, [x22, #TR_NLOG]
    cbz w25, 9f
    ldr x24, [x22, #TR_LLOGS]
    add x9, x24, w25, uxtw #4
    ldp w10, w11, [x24]
    ldp w12, w13, [x9, #-16]
    cmp w11, w13
    b.ne 4f
    ; lying: on both long sides
    cmp w10, w12
    mov w9, #1                      ; east and west, or north and south
    csel w9, wzr, w9, ne
    add w10, w9, #2
    stp w9, w10, [sp, #16]
1:  cbz w25, 9f
    mov w26, #0
2:  RFLOAT
    fmov s1, #0.25
    fcmp s0, s1
    b.gt 3f
    bl td_shelfpos
    bl td_shelfok
    cbz w0, 3f
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    bl td_shelfnear
    cbnz w0, 3f
    POS w1, w2, w3
    bl td_shelfnear
    cbnz w0, 3f
    bl td_shelfput
3:  add w26, w26, #1
    cmp w26, #2
    b.ne 2b
    NEXTONE
    LEAVE
4:  ; standing: two neighbouring sides, one to four above the lowest log
    mov w27, w11
    BOUND 4
    add w9, w0, #1
    and w9, w9, #3
    stp w0, w9, [sp, #16]
5:  cbz w25, 8f
    ldr w9, [x24, #4]
    sub w9, w9, w27
    sub w9, w9, #1
    cmp w9, #4
    b.hs 7f
    mov w26, #0
6:  RFLOAT
    fmov s1, #0.25
    fcmp s0, s1
    b.gt 61f
    bl td_shelfpos
    bl td_shelfok
    cbz w0, 61f
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    sub w2, w2, #1
    GETF
    tst w9, #SFL_SHELF
    b.ne 61f
    bl td_shelfput
    b 7f
61: add w26, w26, #1
    cmp w26, #2
    b.ne 6b
7:  add x24, x24, #16
    sub w25, w25, #1
    b 5b
8:  LEAVE
; These four share td_shelf's frame: position at [sp], facings at [sp, 16].
; td_shelfpos(): beside the log x24 on side w26
td_shelfpos:
    add x9, sp, #16
    ldr w9, [x9, w26, uxtw #2]
    ADR x10, _tr_horiz
    ldrb w4, [x10, w9, uxtw]
    POS w1, w2, w3
    mov x5, x30
    bl _tr_step
    mov x30, x5
    stp w1, w2, [sp]
    str w3, [sp, #8]
    ret
; td_shelfok() -> w0 1: replaceable, and no water there or beside it
td_shelfok:
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x24, [sp, #32]
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    GETF
    tst w9, #SFL_REPLACEABLE
    b.eq 8f
    mov w24, #1                     ; itself, then west, east, north, south in any order: nothing is drawn
1:  tst w9, #SFL_WATERBLOCK
    b.ne 8f
    add w24, w24, #1
    cmp w24, #6
    b.eq 7f
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    mov w4, w24
    bl _tr_step
    GETF
    b 1b
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  ldr x24, [sp, #32]
    ldp x29, x30, [sp], #48
    ret
; td_shelfnear(w1, w2, w3) -> w0 1 when a neighbour is such a mushroom
td_shelfnear:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x24, [sp, #32]
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    mov w24, #2
1:  ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    mov w4, w24
    bl _tr_step
    GETF
    ubfx w0, w9, #11, #1            ; SFL_SHELF
    cbnz w0, 2f
    add w24, w24, #1
    cmp w24, #6
    b.ne 1b
2:  ldr x24, [sp, #32]
    ldp x29, x30, [sp], #48
    ret
; td_shelfput(): the mushroom, with its age drawn
td_shelfput:
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    add x9, sp, #16
    ldr w4, [x9, w26, uxtw #2]
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    stp w3, w4, [sp, #24]
    BOUND 2
    ldp w1, w2, [sp, #16]
    ldp w3, w4, [sp, #24]
    add w4, w4, w0, lsl #2
    add x9, x23, #DO_ST
    ldr w4, [x9, w4, uxtw #2]
    ldp x29, x30, [sp], #32
    b td_set

; ---------------------------------------------------------------------------------------------------
; Fallen trees
; ---------------------------------------------------------------------------------------------------
.set TF_TRUNKP, 0                   ; SP*
.set TF_LENGTH, 8                   ; IP*
.set TF_STUMP, 16                   ; decorators and their number: stump, log
.set TF_NSTUMP, 24
.set TF_LOG, 32
.set TF_NLOG, 40
tf_compile:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w1, #48
    bl _fc_alloc
    mov x21, x0
    JARG x19, x20, "trunk_provider"
    bl _fc_prov
    str x0, [x21, #TF_TRUNKP]
    JARG x19, x20, "log_length"
    bl _fc_int
    str x0, [x21, #TF_LENGTH]
    JARG x19, x20, "stump_decorators"
    bl _tr_decocomp
    str x0, [x21, #TF_STUMP]
    str w1, [x21, #TF_NSTUMP]
    JARG x19, x20, "log_decorators"
    bl _tr_decocomp
    str x0, [x21, #TF_LOG]
    str w1, [x21, #TF_NLOG]
    mov x0, x21
    LEAVE

; tf_place: a stump, then a log lying near it. Frame: TR, then i32[4] stump, direction, length
tf_place:
    ENTER TR_SIZE+32
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, sp
    mov w23, w3
    mov w24, w4
    mov w25, w5
    ldr x28, [x19, #DW_BX]
    ldr x9, [x19, #DW_TMPTOP]
    str x9, [sp, #TR_SIZE+24]
    str wzr, [x22, #TR_TRACK]
    str xzr, [x22, #TR_LLEAF]
    str xzr, [x22, #TR_LROOT]
    str wzr, [x22, #TR_NLEAF]
    str wzr, [x22, #TR_NROOT]
    mov w1, w23
    mov w2, w24
    mov w3, w25
    mov w4, #-1
    bl tf_log
    add x0, sp, #TR_SIZE
    stp w23, w24, [x0]
    stp w25, wzr, [x0, #8]
    mov w1, #1
    ldr x2, [x21, #TF_STUMP]
    ldr w3, [x21, #TF_NSTUMP]
    bl tf_decorate
    BOUND 4
    ADR x9, _tr_horiz
    ldrb w26, [x9, w0, uxtw]
    mov x0, x19
    mov x1, x20
    ldr x2, [x21, #TF_LENGTH]
    bl _fe_int
    sub w27, w0, #2
    str w27, [sp, #TR_SIZE+16]
    BOUND 2
    add w27, w0, #2                 ; blocks away from the stump
1:  mov w1, w23
    mov w2, w24
    mov w3, w25
    mov w4, w26
    bl _tr_step
    mov w23, w1
    mov w25, w3
    subs w27, w27, #1
    b.ne 1b
    add w24, w24, #1
    mov w27, #6                     ; down to the ground
2:  mov w1, w23
    mov w2, w24
    mov w3, w25
    bl tf_free
    cbz w0, 3f
    mov w1, w23
    mov w2, w24
    mov w3, w25
    bl tf_ground
    cbnz w0, 4f
3:  sub w24, w24, #1
    subs w27, w27, #1
    b.ne 2b
4:  ; room for the whole log, with at most two blocks in a row without ground
    str w23, [sp, #TR_SIZE]
    str w25, [sp, #TR_SIZE+4]
    ldr w27, [sp, #TR_SIZE+16]
    str wzr, [sp, #TR_SIZE+8]
5:  cmp w27, #0
    b.le 6f
    mov w1, w23
    mov w2, w24
    mov w3, w25
    bl tf_free
    cbz w0, 9f
    mov w1, w23
    mov w2, w24
    mov w3, w25
    bl tf_ground
    ldr w9, [sp, #TR_SIZE+8]
    add w9, w9, #1
    cmp w0, #0
    csel w9, wzr, w9, ne
    str w9, [sp, #TR_SIZE+8]
    cmp w9, #2
    b.gt 9f
    mov w1, w23
    mov w2, w24
    mov w3, w25
    mov w4, w26
    bl _tr_step
    mov w23, w1
    mov w25, w3
    sub w27, w27, #1
    b 5b
6:  ldr w23, [sp, #TR_SIZE]
    ldr w25, [sp, #TR_SIZE+4]
    add x0, x22, #TR_TRUNKS
    mov x1, x19
    bl _ps_init
    ldr w27, [sp, #TR_SIZE+16]
7:  cmp w27, #0
    b.le 8f
    mov w1, w23
    mov w2, w24
    mov w3, w25
    ADR x9, _tr_steps
    add x9, x9, w26, uxtw #2
    ldrsb w4, [x9, #3]
    bl tf_log
    add x0, x22, #TR_TRUNKS
    mov w1, w23
    mov w2, w24
    mov w3, w25
    bl _ps_add
    mov w1, w23
    mov w2, w24
    mov w3, w25
    mov w4, w26
    bl _tr_step
    mov w23, w1
    mov w25, w3
    sub w27, w27, #1
    b 7b
8:  ldr w1, [x22, #TR_TRUNKS+PS_N]
    mov w23, w1
    mov x0, x19
    lsl w1, w1, #4
    add w1, w1, #16
    bl _dc_tmp
    mov x24, x0
    mov x1, x0
    add x0, x22, #TR_TRUNKS
    bl _ps_list
    mov x0, x24                     ; all at one height: nothing to sort
    mov w1, w23
    ldr x2, [x21, #TF_LOG]
    ldr w3, [x21, #TF_NLOG]
    bl tf_decorate
9:  ldr x9, [sp, #TR_SIZE+24]
    str x9, [x19, #DW_TMPTOP]
    mov w0, #1
    LEAVE
; tf_decorate(x0 logs, w1 count, x2 decorators, w3 count)
tf_decorate:
    cbz w3, 1f
    str x0, [x22, #TR_LLOGS]
    str w1, [x22, #TR_NLOG]
    str x0, [x22, #TR_LLOW]
    str w1, [x22, #TR_NLOW]
    mov x0, x2
    mov w1, w3
    b _tr_decorate
1:  ret
; tf_log(w1, w2, w3, w4 axis or -1): one log, whatever is there
tf_log:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    stp w3, w4, [sp, #24]
    mov w5, w3
    mov w4, w2
    mov w3, w1
    mov x0, x19
    mov x1, x20
    ldr x2, [x21, #TF_TRUNKP]
    bl _fe_state
    ldr w1, [sp, #28]
    tbnz w1, #31, 1f
    bl _tr_axis
1:  mov w4, w0
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    mov x0, x19
    mov w5, #3
    bl _dc_set
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    mov x0, x19
    ldp x29, x30, [sp], #32
    b _dc_markabove
; tf_free(w1, w2, w3) -> w0 is a trunk allowed there
tf_free:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    GETF
    mov w10, #(SFL_AIR | SFL_TREEREPL)
    tst w9, w10
    cset w0, ne
    ldp x29, x30, [sp], #16
    ret
; tf_ground(w1, w2, w3) -> w0 is the block below solid at its top
tf_ground:
    mov x0, x19
    sub w2, w2, #1
    mov w4, #1
    b _dc_sturdy
