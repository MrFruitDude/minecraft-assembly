; Ores and the small features: ore, scattered_ore, disk, spring_feature, simple_block, block_column and
; freeze_top_layer. After reference/horizon crates/horizon-world/src/worldgen/{ore_feature,disk,spring,simple_block,
; block_column,snow_freeze}.rs and block_placement.rs.
; Interface: docs/PARITY-features.md.
.include "blk.inc"                  ; first: it has a PC_FLAGS and a PC_SIZE of its own
.include "featpriv.inc"
.text

FEATURE "ore", or_compile, or_place
FEATURE "scattered_ore", or_compile, so_place
FEATURE "disk", di_compile, di_place
FEATURE "spring_feature", sf_compile, sf_place
FEATURE "simple_block", sb_compile, sb_place
FEATURE "block_column", bc_compile, bc_place
FEATURE "freeze_top_layer", ft_compile, ft_place

.section __TEXT,__const
.p2align 2
or_six:   .long 0,-1,0, 0,1,0, 0,0,-1, 0,0,1, -1,0,0, 1,0,0      ; Direction.ALL
or_five:  .long -1,0,0, 1,0,0, 0,0,-1, 0,0,1, 0,-1,0             ; the spring's
.text

; ---------------------------------------------------------------------------------------------------
; Ores
; ---------------------------------------------------------------------------------------------------
.set OR_SIZE, 0         ; i32
.set OR_DISCARD, 4      ; f32
.set OR_N, 8            ; u32 targets
.set OR_KIND, 12        ; u32 1: a rule draws, 2: a rule asks for the height
.set OR_TARGETS, 16     ; {RT*, u32 state, u32 0}

or_compile:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, x20
    CSTR x1, "targets"
    bl _jd_need
    mov x22, x0
    ldr w23, [x22, #JN_COUNT]
    mov x0, x19
    lsl w1, w23, #4
    add w1, w1, #OR_TARGETS
    bl _fc_alloc
    mov x21, x0
    str w23, [x21, #OR_N]
    JGET x20, "size", _jd_i32
    cmp w0, #64
    b.hi or_bad
    str w0, [x21, #OR_SIZE]
    JGET x20, "discard_chance_on_air_exposure", _jd_f32
    str s0, [x21, #OR_DISCARD]
    mov x0, x22
    bl or_scan
    str w0, [x21, #OR_KIND]
    add x24, x21, #OR_TARGETS
    ldr x22, [x22, #JN_CHILD]
1:  cbz x22, 2f
    JARG x19, x22, "target"
    bl _fc_rule
    str x0, [x24]
    JARG x19, x22, "state"
    bl _fc_state
    str w0, [x24, #8]
    add x24, x24, #16
    ldr x22, [x22, #JN_NEXT]
    b 1b
2:  mov x0, x21
    LEAVE
or_bad:
    CSTR x0, "decoration: an ore's size is out of range"
    b _rt_panic

; or_scan(JN*) -> w0 OR_KIND of all rules below it
or_scan:
    ENTER
    mov x19, x0
    mov w20, #0
.irp t, random_block_match, random_blockstate_match, height_match
    mov x0, x19
    CSTR x1, "minecraft:\t"
    bl _jd_is
.ifc \t, height_match
    lsl w0, w0, #1
.endif
    orr w20, w20, w0
.endr
    ldrb w9, [x19, #JN_TYPE]
    cmp w9, #JT_ARR
    b.lo 2f
    ldr x21, [x19, #JN_CHILD]
1:  cbz x21, 2f
    mov x0, x21
    bl or_scan
    orr w20, w20, w0
    ldr x21, [x21, #JN_NEXT]
    b 1b
2:  mov w0, w20
    LEAVE

; or_match(x19 DW*, x20 XR*, x21 cfg, w0 state, w1 x, w2 y, w3 z) -> x0 the first target {RT*, state} whose rule
; accepts the block, or 0
or_match:
    ENTER
    mov w22, w0
    mov w23, w1
    mov w24, w2
    mov w25, w3
    ldr w26, [x21, #OR_N]
    add x27, x21, #OR_TARGETS
1:  cbz w26, 3f
    ldr x2, [x27]
    mov x0, x19
    mov x1, x20
    mov w3, w23
    mov w4, w24
    mov w5, w25
    mov w6, w22
    bl _fe_rule
    cbnz w0, 2f
    add x27, x27, #16
    sub w26, w26, #1
    b 1b
2:  mov x0, x27
    LEAVE
3:  mov x0, #0
    LEAVE

; or_open(x19 DW*, x20 XR*, x21 cfg, w1 x, w2 y, w3 z) -> w0 1 when the target may go there: the discard draw, or no
; air at the six sides
or_open:
    ldr s1, [x21, #OR_DISCARD]
    fcmp s1, #0.0
    b.ls 1f
    fmov s2, #1.0
    fcmp s1, s2
    b.ge 2f
    XRN x12, x20
    lsr x12, x12, #40
    ucvtf s0, w12
    movz w12, #0x3380, lsl #16      ; 2^-24
    fmov s2, w12
    fmul s0, s0, s2
    fcmp s0, s1
    b.lt 2f
1:  mov w0, #1
    ret
2:  ENTER
    mov w23, w1
    mov w24, w2
    mov w25, w3
    ADR x26, or_six
    mov w27, #6
3:  ldp w1, w2, [x26], #12
    ldr w3, [x26, #-4]
    add w1, w1, w23
    add w2, w2, w24
    add w3, w3, w25
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    tbnz w9, #0, 4f                 ; SFL_AIR
    subs w27, w27, #1
    b.ne 3b
    mov w0, #1
    LEAVE
4:  mov w0, #0
    LEAVE

; scattered_ore: single blocks around the origin
so_place:
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov x21, x2
    stp w3, w4, [sp]
    str w5, [sp, #8]
    mov x0, x20
    ldr w1, [x21, #OR_SIZE]
    add w1, w1, #1
    bl _wr_bound
    mov w22, w0
    mov w23, #0
1:  cmp w23, w22
    b.ge 9f
    mov w9, #7
    cmp w23, w9
    csel w9, w23, w9, lt
    scvtf s8, w9
    mov x24, #0
2:  mov x0, x20
    bl _wr_float
    fmov s9, s0
    mov x0, x20
    bl _wr_float
    fsub s0, s9, s0
    fmul s0, s0, s8
    fcvt d0, s0
    fmov d1, #0.5
    fadd d0, d0, d1
    fcvtms w9, d0
    ldr w10, [sp, x24, lsl #2]
    add w9, w9, w10
.if 1
    cmp x24, #1
    b.hi 23f
    b.eq 22f
    mov w25, w9
    b 24f
22: mov w26, w9
    b 24f
23: mov w27, w9
24:
.endif
    add x24, x24, #1
    cmp x24, #3
    b.ne 2b
    mov x0, x19
    mov w1, w25
    mov w2, w26
    mov w3, w27
    bl _dc_get
    mov w1, w25
    mov w2, w26
    mov w3, w27
    bl or_match
    cbz x0, 3f
    mov x28, x0
    mov w1, w25
    mov w2, w26
    mov w3, w27
    bl or_open
    cbz w0, 3f
    mov x0, x19
    mov w1, w25
    mov w2, w26
    mov w3, w27
    ldr w4, [x28, #8]
    mov w5, #2
    bl _dc_set
3:  add w23, w23, #1
    b 1b
9:  mov w0, #1
    LEAVE

; ore: a chain of spheres between two ends
.set SP_X, 0                    ; f64 centre and radius
.set SP_Y, 8
.set SP_Z, 16
.set SP_R, 24
.set SP_SIZE, 32
.set OL_XS, 0                   ; locals: i32 lowest x and z of the square, its side, y of the origin
.set OL_ZS, 4
.set OL_SIDE, 8
.set OL_PLACED, 12
.set OL_SPH, 16                 ; spheres
.set OL_COL, 24                 ; {i32 low, i32 high} per column, x*side + z
.set OL_ENDS, 32                ; f64 x0, y0, z0 and the differences to the other end
.set OL_MEMO, 80                ; {u32 key, u32 0, target*} by 16
.set OL_BYTES, OL_MEMO+16*16
or_place:
    ENTER OL_BYTES
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    mov x0, x20
    bl _wr_float
    MOV32 w9, 0x40490fdb            ; PI
    fmov s1, w9
    fmul s8, s0, s1                 ; direction
    ldr w25, [x21, #OR_SIZE]
    scvtf s9, w25
    fmov s1, #8.0
    fdiv s0, s9, s1
    fcvt d10, s0                    ; spread
    fmov s1, #16.0
    fdiv s0, s9, s1
    fadd s0, s0, s0
    fmov s1, #1.0
    fadd s0, s0, s1
    fmov s1, #0.5
    fmul s0, s0, s1
    fcvtps w26, s0                  ; largest radius
    mov x0, x20
    mov w1, #3
    bl _wr_bound
    add w9, w23, w0
    sub w9, w9, #2
    scvtf d11, w9                   ; y of the ends
    mov x0, x20
    mov w1, #3
    bl _wr_bound
    add w9, w23, w0
    sub w9, w9, #2
    scvtf d12, w9
    fcvtps w27, d10
    add w9, w27, w26
    sub w10, w22, w9
    sub w11, w24, w9
    lsl w28, w9, #1                 ; side
    stp w10, w11, [sp, #OL_XS]
    stp w28, wzr, [sp, #OL_SIDE]
    sub w9, w23, #2
    sub w26, w9, w26                ; lowest y
    ; any column whose floor is that high?
    mov x0, x19
    mov w1, w10
    mov w2, w11
    mov w3, w28
    mov w4, w26
    bl or_floor
    cbnz w0, 1f
    LEAVE
1:  ; the ends
    fcvt d0, s8
    bl _fj_sin
    fmov d13, d0
    fcvt d0, s8
    bl _fj_cos
    fmul d13, d13, d10
    fmul d14, d0, d10
    scvtf d0, w22
    scvtf d1, w24
    fadd d2, d0, d13                ; x0, x1, z0, z1
    fsub d3, d0, d13
    fadd d4, d1, d14
    fsub d5, d1, d14
    fsub d3, d3, d2
    fsub d6, d12, d11
    fsub d5, d5, d4
    stp d2, d11, [sp, #OL_ENDS]
    stp d4, d3, [sp, #OL_ENDS+16]
    stp d6, d5, [sp, #OL_ENDS+32]
    ; room for the spheres and the columns
    mov x0, x19
    mul w1, w28, w28
    lsl w1, w1, #3
    add w1, w1, w25, lsl #5
    bl _dc_tmp
    ubfiz x9, x25, #5, #32
    add x9, x0, x9
    stp x0, x9, [sp, #OL_SPH]
    mul w10, w28, w28
    mov x11, #0x7fffffff
    movk x11, #0x8000, lsl #48      ; low = max, high = min
2:  cbz w10, 3f
    str x11, [x9], #8
    sub w10, w10, #1
    b 2b
3:  ; the spheres
    mov x26, x0
    mov w27, #0
    movi d15, #0                    ; the largest radius
4:  cmp w27, w25
    b.ge 5f
    scvtf s8, w27
    fdiv s8, s8, s9
    fcvt d0, s8
    ldp d1, d2, [sp, #OL_ENDS]
    ldp d3, d4, [sp, #OL_ENDS+16]
    ldp d5, d6, [sp, #OL_ENDS+32]
    fmul d4, d0, d4
    fmul d5, d0, d5
    fmul d6, d0, d6
    fadd d1, d1, d4
    fadd d2, d2, d5
    fadd d3, d3, d6
    stp d1, d2, [x26]
    str d3, [x26, #SP_Z]
    mov x0, x20
    bl _wr_double
    scvtf d1, w25
    fmul d0, d0, d1
    fmov d1, #16.0
    fdiv d14, d0, d1
    MOV32 w9, 0x40490fdb
    fmov s1, w9
    fmul s0, s1, s8
    fcvt d0, s0
    bl _jm_sin
    fmov s1, #1.0
    fadd s0, s0, s1
    fcvt d0, s0
    fmul d0, d0, d14
    fmov d1, #1.0
    fadd d0, d0, d1
    fmov d1, #0.5
    fmul d0, d0, d1
    str d0, [x26, #SP_R]
    fcmp d0, d15
    fcsel d15, d0, d15, gt
    add x26, x26, #SP_SIZE
    add w27, w27, #1
    b 4b
5:  ; drop spheres inside others. The distance of two is their gap in the chain times the chain's length by the count
    ldr x26, [sp, #OL_SPH]
    cmp w25, #2
    b.lt 55f
    ldr d0, [sp, #OL_ENDS+24]
    ldp d1, d2, [sp, #OL_ENDS+32]
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d0, d0
    scvtf d1, w25
    fdiv d7, d0, d1
    fmov d6, #-1.0
    sub w9, w25, #1
    mov w10, #0
51: ubfiz x11, x10, #5, #32
    add x11, x26, x11
    ldr d1, [x11, #SP_R]
    fcmp d1, #0.0
    b.ls 54f
    mov w12, #1                     ; gap
    add x13, x11, #SP_SIZE
52: add w14, w10, w12
    cmp w14, w25
    b.ge 54f
    ldr d2, [x13, #SP_R]
    fcmp d2, #0.0
    b.ls 53f
    scvtf d3, w12
    fmul d3, d3, d7
    fsub d4, d1, d2
    fmul d5, d4, d4
    fmul d16, d3, d3
    fcmp d5, d16
    b.le 521f
    fcmp d4, #0.0
    b.le 522f
    str d6, [x13, #SP_R]
521:
    fcmp d3, d15
    b.gt 54f
53: add x13, x13, #SP_SIZE
    add w12, w12, #1
    b 52b
522:
    str d6, [x11, #SP_R]
54: add w10, w10, #1
    cmp w10, w9
    b.lt 51b
55: ; the cells of each column that a sphere reaches
    mov w27, w25
    ldp w1, w2, [sp, #OL_XS]
    ldr w3, [sp, #OL_SIDE]
    ldr x4, [sp, #OL_COL]
    add w5, w1, w3
    sub w5, w5, #1                  ; last x and z
    add w6, w2, w3
    sub w6, w6, #1
    ldp w7, w8, [x19, #DW_MINY]
    sub w8, w8, #1
    fmov d24, #0.5
6:  cbz w27, 7f
    sub w27, w27, #1
    ldp d0, d1, [x26]
    ldp d2, d3, [x26, #SP_Z]
    add x26, x26, #SP_SIZE
    fcmp d3, #0.0
    b.lt 6b
    fmul d4, d3, d3                 ; r*r
    fsub d5, d0, d3
    fcvtms w9, d5
    cmp w9, w1
    csel w9, w9, w1, gt             ; x from
    fsub d5, d2, d3
    fcvtms w10, d5
    cmp w10, w2
    csel w10, w10, w2, gt           ; z from
    cmp w9, w5
    ccmp w10, w6, #0, le
    b.gt or_fail
    fadd d5, d0, d3
    fcvtms w11, d5
    cmp w11, w9
    csel w11, w11, w9, gt
    cmp w11, w5
    csel w11, w11, w5, lt           ; x to
    fadd d5, d2, d3
    fcvtms w12, d5
    cmp w12, w10
    csel w12, w12, w10, gt
    cmp w12, w6
    csel w12, w12, w6, lt           ; z to
    fsub d1, d1, d24                ; cy - 0.5
61: scvtf d5, w9
    fadd d5, d5, d24
    fsub d5, d5, d0
    fmul d5, d5, d5
    fsub d5, d4, d5                 ; what is left of r*r
    fcmp d5, #0.0
    b.le 65f
    sub w13, w9, w1
    mul w13, w13, w3
    sub w14, w10, w2
    add w13, w13, w14
    add x13, x4, w13, sxtw #3
    mov w14, w10
62: scvtf d6, w14
    fadd d6, d6, d24
    fsub d6, d6, d2
    fmul d6, d6, d6
    fsub d6, d5, d6
    fcmp d6, #0.0
    b.le 64f
    fsqrt d6, d6
    fsub d7, d1, d6
    fcvtms w15, d7
    add w15, w15, #1
    cmp w15, w7
    csel w15, w15, w7, gt
    fadd d7, d1, d6
    fcvtps w16, d7
    sub w16, w16, #1
    cmp w16, w8
    csel w16, w16, w8, lt
    cmp w15, w16
    b.gt 64f
    ldp w17, w0, [x13]
    cmp w15, w17
    csel w15, w15, w17, lt
    cmp w16, w0
    csel w16, w16, w0, gt
    stp w15, w16, [x13]
64: add x13, x13, #8
    add w14, w14, #1
    cmp w14, w12
    b.le 62b
65: add w9, w9, #1
    cmp w9, w11
    b.le 61b
    b 6b
7:  ; every cell: the first rule that accepts the block decides
    add x9, sp, #OL_MEMO
    mov w10, #16
    mov x11, #-1
71: stp x11, xzr, [x9], #16
    subs w10, w10, #1
    b.ne 71b
    ldr x28, [sp, #OL_COL]
    mov w25, #0                     ; column
8:  ldr w9, [sp, #OL_SIDE]
    mul w10, w9, w9
    cmp w25, w10
    b.ge 9f
    ldp w22, w23, [x28], #8         ; cells from, to
    cmp w22, w23
    b.gt 88f
    udiv w10, w25, w9
    msub w11, w10, w9, w25
    ldp w12, w13, [sp, #OL_XS]
    add w24, w12, w10               ; x
    add w26, w13, w11               ; z
    ldp w9, w10, [x19, #DW_X0]
    sub w9, w24, w9
    sub w10, w26, w10
    cmp w9, #48
    b.hs 88f                        ; not writable
    cmp w10, #48
    b.hs 88f
    lsr w11, w10, #4
    add w11, w11, w11, lsl #1
    add w11, w11, w9, lsr #4
    add x12, x19, #DW_TAB
    ldr x12, [x12, w11, uxtw #3]    ; PC*
    and w9, w9, #15
    bfi w9, w10, #4, #4
    ldr w10, [x19, #DW_MINY]
    sub w10, w22, w10
    add w9, w9, w10, lsl #8
    add x27, x12, #PC_BLOCKS
    add x27, x27, w9, uxtw #1       ; the cell's block
    ldr w9, [x12, #PC_FLAGS]
    and w9, w9, #PCF_FULL
    str w9, [sp, #OL_ENDS]
81: ldrh w0, [x27]
    ldr w9, [x21, #OR_KIND]
    tbnz w9, #0, 84f
    ; answered before?
    tst w9, #2
    csel w10, w22, wzr, ne
    orr w10, w0, w10, lsl #16
    eor w11, w10, w10, lsr #16
    eor w11, w11, w11, lsr #4
    and w11, w11, #15
    add x12, sp, #OL_MEMO
    add x12, x12, w11, uxtw #4
    ldr w11, [x12, #4]
    ldr w13, [x12]
    cbnz w11, 82f
    cmp w13, w10
    b.ne 82f
    ldr x0, [x12, #8]
    b 85f
82: stp w10, wzr, [x12]
    str x12, [sp, #OL_ENDS+8]
    mov w1, w24
    mov w2, w22
    mov w3, w26
    bl or_match
    ldr x12, [sp, #OL_ENDS+8]
    str x0, [x12, #8]
    b 85f
84: mov w1, w24
    mov w2, w22
    mov w3, w26
    bl or_match
85: cbz x0, 87f
    str x0, [sp, #OL_ENDS+8]
    ldr s1, [x21, #OR_DISCARD]
    fcmp s1, #0.0
    b.ls 86f
    mov w1, w24
    mov w2, w22
    mov w3, w26
    bl or_open
    cbz w0, 87f
86: ldr x9, [sp, #OL_ENDS+8]
    ldr w9, [x9, #8]
    ldr w10, [sp, #OL_ENDS]
    cbnz w10, 861f
    strh w9, [x27]
861:
    mov w9, #1
    str w9, [sp, #OL_PLACED]
87: add x27, x27, #512
    add w22, w22, #1
    cmp w22, w23
    b.le 81b
88: add w25, w25, #1
    b 8b
9:  ldr w0, [sp, #OL_PLACED]
    LEAVE
or_fail:
    mov x0, x19
    b _dc_fail

; or_floor(DW*, w1 x, w2 z, w3 side, w4 y) -> w0 1 when a column of the square has its floor (OCEAN_FLOOR_WG) at y or
; higher
or_floor:
    ENTER
    mov x19, x0
    mov w20, w4
    ldp w9, w10, [x19, #DW_X0]
    sub w9, w1, w9
    sub w10, w2, w10
    mov w11, #48
    subs w11, w11, w3
    b.lt 5f
    cmp w9, w11
    ccmp w10, w11, #2, ls
    b.hi 5f
    ; whole square inside the nine chunks
    mov w12, w3                     ; rows
1:  lsr w13, w10, #4
    add w13, w13, w13, lsl #1       ; first table entry of the row
    and w14, w10, #15
    lsl w14, w14, #4
    mov w15, w9
    mov w16, w3
2:  add w17, w13, w15, lsr #4
    add x0, x19, #DW_TAB
    ldr x0, [x0, w17, uxtw #3]
    add x0, x0, #PC_MAPS+PH_FLOOR_WG*512
    and w17, w15, #15
    add w1, w14, w17
    add x0, x0, w1, uxtw #1
    mov w1, #16
    sub w1, w1, w17                 ; columns in this chunk
    cmp w1, w16
    csel w1, w1, w16, lo
    add w15, w15, w1
    sub w16, w16, w1
3:  ldrsh w2, [x0], #2
    cmp w2, w20
    b.ge 4f
    subs w1, w1, #1
    b.ne 3b
    cbnz w16, 2b
    add w10, w10, #1
    subs w12, w12, #1
    b.ne 1b
    mov w0, #0
    LEAVE
4:  mov w0, #1
    LEAVE
5:  ; reaches further: column by column, which stops the feature at a chunk that is not there
    mov w21, w1
    mov w22, w2
    add w23, w1, w3
    add w24, w2, w3
6:  cmp w21, w23
    b.ge 8f
    mov w25, w22
7:  cmp w25, w24
    b.ge 71f
    mov x0, x19
    mov w1, #PH_FLOOR_WG
    mov w2, w21
    mov w3, w25
    bl _dc_heightat
    cmp w20, w0
    b.le 4b
    add w25, w25, #1
    b 7b
71: add w21, w21, #1
    b 6b
8:  mov w0, #0
    LEAVE

; ---------------------------------------------------------------------------------------------------
; Disk
; ---------------------------------------------------------------------------------------------------
.set DI_PROV, 0
.set DI_TARGET, 8
.set DI_RADIUS, 16
.set DI_HALF, 24
di_compile:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w1, #32
    bl _fc_alloc
    mov x21, x0
    JARG x19, x20, "state_provider"
    bl _fc_prov
    str x0, [x21, #DI_PROV]
    JARG x19, x20, "target"
    bl _fc_pred
    str x0, [x21, #DI_TARGET]
    JARG x19, x20, "radius"
    bl _fc_int
    str x0, [x21, #DI_RADIUS]
    JGET x20, "half_height", _jd_i32
    str w0, [x21, #DI_HALF]
    mov x0, x21
    LEAVE
; locals: i32 origin x, y, z; dx, dz; radius^2; any
di_place:
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov x21, x2
    stp w3, w4, [sp]
    stp w5, wzr, [sp, #8]
    ldr x2, [x21, #DI_RADIUS]
    bl _fe_int
    mov w22, w0
    neg w24, w22                    ; dz
1:  cmp w24, w22
    b.gt 9f
    neg w23, w22                    ; dx
2:  cmp w23, w22
    b.gt 8f
    mul w9, w23, w23
    madd w9, w24, w24, w9
    mul w10, w22, w22
    cmp w9, w10
    b.gt 7f
    ldp w25, w26, [sp]
    ldr w27, [sp, #8]
    add w25, w25, w23
    add w27, w27, w24
    ldr w9, [x21, #DI_HALF]
    sub w10, w26, w9
    str w10, [sp, #16]              ; lowest y
    add w26, w26, w9
    mov w28, #0                     ; the block above was placed
3:  ldr w9, [sp, #16]
    sub w9, w9, #1
    cmp w26, w9
    b.le 7f
    mov x0, x19
    mov x1, x20
    ldr x2, [x21, #DI_TARGET]
    mov w3, w25
    mov w4, w26
    mov w5, w27
    bl _fe_pred
    cbz w0, 5f
    mov x0, x19
    mov x1, x20
    ldr x2, [x21, #DI_PROV]
    mov w3, w25
    mov w4, w26
    mov w5, w27
    bl _fe_state_opt
    tbnz w0, #31, 6f
    mov w4, w0
    mov x0, x19
    mov w1, w25
    mov w2, w26
    mov w3, w27
    mov w5, #2
    bl _dc_set
    cbnz w28, 4f
    mov x0, x19
    mov w1, w25
    mov w2, w26
    mov w3, w27
    bl _dc_markabove
4:  mov w28, #1
    str w28, [sp, #12]
    b 6f
5:  mov w28, #0
6:  sub w26, w26, #1
    b 3b
7:  add w23, w23, #1
    b 2b
8:  add w24, w24, #1
    b 1b
9:  ldr w0, [sp, #12]
    LEAVE

; _dc_markabove(DW*, x, y, z): marks up to two blocks above for post-processing, stops at air
; (markAboveForPostProcessing)
FN _dc_markabove
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, #2
1:  add w21, w21, #1
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _dc_get
    SFLAGS 9, 0, x19
    tbnz w9, #0, 2f                 ; SFL_AIR
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _dc_mark
    subs w23, w23, #1
    b.ne 1b
2:  LEAVE

; ---------------------------------------------------------------------------------------------------
; Spring
; ---------------------------------------------------------------------------------------------------
.set SF_VALID, 0
.set SF_STATE, 8
.set SF_KIND, 12                ; 1 water, 2 lava
.set SF_BELOW, 16
.set SF_ROCKS, 20
.set SF_HOLES, 24
sf_compile:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w1, #32
    bl _fc_alloc
    mov x21, x0
    JARG x19, x20, "valid_blocks"
    bl _fc_blocks
    str x0, [x21, #SF_VALID]
    ; a source of water or lava
    mov x0, x20
    CSTR x1, "state"
    bl _jd_need
    mov x22, x0
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_OBJ
    b.ne 1f
    CSTR x1, "id"
    bl _jd_need
    mov x22, x0
1:  mov w23, #1
    mov x0, x22
    CSTR x1, "minecraft:water"
    bl _jd_is
    ldr w24, [x19, #DD_WATER]
    cbnz w0, 2f
    mov w23, #2
    mov x0, x22
    CSTR x1, "minecraft:lava"
    bl _jd_is
    ldr w24, [x19, #DD_LAVA]
    cbnz w0, 2f
    CSTR x0, "decoration: a spring of a fluid that is not a source"
    b _rt_panic
2:  stp w24, w23, [x21, #SF_STATE]
    mov w22, #1
    JOPT x20, "requires_block_below"
    cbz x0, 3f
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_TRUE
    cset w22, eq
3:  str w22, [x21, #SF_BELOW]
.macro OPTINT key, dflt, at
    mov w22, #\dflt
    JOPT x20, "\key"
    cbz x0, 4f
    bl _jd_i32
    mov w22, w0
4:  str w22, [x21, #\at]
.endm
    OPTINT "rock_count", 4, SF_ROCKS
    OPTINT "hole_count", 1, SF_HOLES
    mov x0, x21
    LEAVE
sf_place:
    ENTER
    mov x19, x0
    mov x21, x2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    ldr x25, [x21, #SF_VALID]
    mov w1, w22
    add w2, w23, #1
    mov w3, w24
    bl _dc_get
    BSHAS x25, 0, 9, 10
    b.eq 8f
    ldr w9, [x21, #SF_BELOW]
    cbz w9, 1f
    mov x0, x19
    mov w1, w22
    sub w2, w23, #1
    mov w3, w24
    bl _dc_get
    BSHAS x25, 0, 9, 10
    b.eq 8f
1:  mov x0, x19
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl _dc_get
    SFLAGS 9, 0, x19
    tbnz w9, #0, 2f                 ; SFL_AIR
    BSHAS x25, 0, 9, 10
    b.eq 8f
2:  mov w26, #0                     ; rocks and holes
    mov w27, #0
    mov w28, #5
    ADR x20, or_five
3:  ldp w1, w2, [x20], #12
    ldr w3, [x20, #-4]
    add w1, w1, w22
    add w2, w2, w23
    add w3, w3, w24
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    and w9, w9, #SFL_AIR
    add w27, w27, w9
    BSHAS x25, 0, 9, 10
    cinc w26, w26, ne
    subs w28, w28, #1
    b.ne 3b
    ldp w9, w10, [x21, #SF_ROCKS]
    cmp w9, w26
    ccmp w10, w27, #0, eq
    b.ne 8f
    mov x0, x19
    mov w1, w22
    mov w2, w23
    mov w3, w24
    ldr w4, [x21, #SF_STATE]
    mov w5, #2
    bl _dc_set
    mov x0, x19
    mov w1, w22
    mov w2, w23
    mov w3, w24
    ldr w4, [x21, #SF_KIND]
    mov w5, #0
    bl _dc_ftick
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; ---------------------------------------------------------------------------------------------------
; Simple block
; ---------------------------------------------------------------------------------------------------
.set SB_PROV, 0
.set SB_TICK, 8
sb_compile:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w1, #16
    bl _fc_alloc
    mov x21, x0
    JARG x19, x20, "to_place"
    bl _fc_prov
    str x0, [x21, #SB_PROV]
    JOPT x20, "schedule_tick"
    cbz x0, 1f
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_TRUE
    cset w9, eq
    str w9, [x21, #SB_TICK]
1:  mov x0, x21
    LEAVE
sb_place:
    ENTER
    mov x19, x0
    mov x21, x2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    ldr x2, [x21, #SB_PROV]
    bl _fe_state_opt
    tbnz w0, #31, 9f
    mov w25, w0
    mov w4, w0
    mov x0, x19
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl _dc_survives
    cbz w0, 9f
    mov x0, x19
    mov w1, w22
    mov w2, w23
    mov w3, w24
    mov w4, w25
    mov w5, #2
    bl _dc_put
    cbz w0, 9f
    ldr w9, [x21, #SB_TICK]
    cbz w9, 8f
    mov x0, x19
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl _dc_get
    mov w4, w0
    mov x0, x19
    mov w1, w22
    mov w2, w23
    mov w3, w24
    mov w5, #1
    bl _dc_btick
8:  mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; _dc_put(DW*, x, y, z, w4 state, w5 UPD_*) -> w0 1 placed: a block with what belongs to it, both halves of a double
; plant and the sides of a pale moss carpet (block_placement.rs)
FN _dc_put
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    ldr x28, [x19, #DW_BX]
    mov w0, w23
    mov w1, #C_DoublePlant
    bl _bx_isa
    cbnz w0, 2f
    mov w0, w23
    mov w1, #C_MossyCarpet
    bl _bx_isa
    cbnz w0, 5f
    mov w4, w23
    mov w2, w21
1:  mov x0, x19
    mov w1, w20
    mov w3, w22
    mov w5, w24
    bl _dc_set
    mov w0, #1
    LEAVE
2:  ; a double plant: the upper half needs air, or something replaceable with the same fluid
    mov x0, x19
    mov w1, w20
    add w2, w21, #1
    mov w3, w22
    bl _dc_get
    SFLAGS 9, 0, x19
    tbnz w9, #0, 3f                 ; SFL_AIR
    SFLAGS 10, 23, x19
    eor w10, w10, w9
    MOV32 w11, SFL_WATER | SFL_LAVA | SFL_FLUID | SFL_FLUIDSRC | SFL_FLUID8
    tst w10, w11
    b.ne 4f
    tst w9, #SFL_REPLACEABLE
    b.eq 4f
3:  mov w25, #HALF_LOWER
31: mov w0, w23
    mov w1, #K_half
    mov w2, w25
    bl _bx_pset
    mov w26, w0
    SFLAGS 9, 23, x19
    tst w9, #SFL_WATERLOGGABLE
    b.eq 32f
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _dc_get
    SFLAGS 9, 0, x19
    tst w9, #SFL_WATER
    cset w2, ne
    mov w0, w26
    mov w1, #K_waterlogged
    bl _bx_pset
    mov w26, w0
32: mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w4, w26
    mov w5, w24
    bl _dc_set
    add w21, w21, #1
    cmp w25, #HALF_UPPER
    mov w25, #HALF_UPPER
    b.ne 31b
    mov w0, #1
    LEAVE
4:  mov w0, #0
    LEAVE
5:  ; pale moss carpet: sides, then perhaps one on top, then the sides again
    PK x27, w20, w21, w22
    BLKOF w0, w23
    DEFB w23, w0
    mov w0, w23
    mov x1, x27
    mov w2, #1
    bl _bx_mossyupd
    mov w26, w0
    mov w4, w0
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w5, w24
    bl _dc_set
    ; the top
    mov x0, x19
    mov w1, w20
    add w2, w21, #1
    mov w3, w22
    bl _dc_get
    mov w25, w0
    BLKOF w9, w25
    BLKOF w10, w23
    cmp w9, w10
    b.ne 51f
    mov w1, #K_bottom
    bl _bx_pget
    cbnz w0, 8f
    b 52f
51: SFLAGS 9, 25, x19
    tst w9, #SFL_REPLACEABLE
    b.eq 8f
52: mov w0, w23
    mov w1, #K_bottom
    mov w2, #0
    bl _bx_pset
    add x1, x27, #1                 ; the position above
    mov w2, #1
    bl _bx_mossyupd
    mov w23, w0
.irp d, DN, DE, DS, DW              ; each side stays with a draw of the level's random
    mov w0, w23
    mov w1, #\d
    bl _bx_dirval
    cbz w0, 6f
    add x0, x19, #DW_LRND
    bl _dc_lbool
    cbnz w0, 6f
    mov w0, w23
    mov w1, #\d
    mov w2, #WALL_NONE
    bl _bx_dirset
    mov w23, w0
6:
.endr
    mov w0, w23
    bl _bx_mossyfaces
    cbz w0, 8f
    cmp w23, w25
    b.eq 8f
    mov x0, x19
    mov w1, w20
    add w2, w21, #1
    mov w3, w22
    mov w4, w23
    mov w5, w24
    bl _dc_set
    mov w0, w26
    mov x1, x27
    mov w2, #1
    bl _bx_mossyupd
    mov w4, w0
    mov w2, w21
    b 1b
8:  mov w0, #1
    LEAVE

; _dc_lbool(GR*) -> w0 nextBoolean
FN _dc_lbool
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _gr_int
    ldr x9, [sp, #16]
    ldp x29, x30, [sp], #32
    ldr w9, [x9, #GR_KIND]
    lsr w10, w0, #31
    and w0, w0, #1
    cmp w9, #0
    csel w0, w0, w10, eq
    ret

; ---------------------------------------------------------------------------------------------------
; Block column
; ---------------------------------------------------------------------------------------------------
.set BC_PRED, 0
.set BC_N, 8
.set BC_DIR, 12
.set BC_TIP, 16
.set BC_LAYERS, 24              ; {IP*, SP*}
.set BC_MAX, 32
bc_compile:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, x20
    CSTR x1, "layers"
    bl _jd_need
    mov x22, x0
    ldr w23, [x22, #JN_COUNT]
    cmp w23, #BC_MAX
    b.hi 9f
    mov x0, x19
    lsl w1, w23, #4
    add w1, w1, #BC_LAYERS
    bl _fc_alloc
    mov x21, x0
    str w23, [x21, #BC_N]
    JARG x19, x20, "allowed_placement"
    bl _fc_pred
    str x0, [x21, #BC_PRED]
    JGET x20, "direction", _dk_dir
    str w0, [x21, #BC_DIR]
    mov x0, x20
    CSTR x1, "prioritize_tip"
    bl _jd_need
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_TRUE
    cset w9, eq
    str w9, [x21, #BC_TIP]
    add x24, x21, #BC_LAYERS
    ldr x22, [x22, #JN_CHILD]
1:  cbz x22, 2f
    JARG x19, x22, "height"
    bl _fc_int
    str x0, [x24], #8
    JARG x19, x22, "provider"
    bl _fc_prov
    str x0, [x24], #8
    ldr x22, [x22, #JN_NEXT]
    b 1b
2:  mov x0, x21
    LEAVE
9:  CSTR x0, "decoration: a block column with too many layers"
    b _rt_panic
; locals: i32 heights; step at 128
bc_place:
    ENTER 160
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    ldr w9, [x21, #BC_DIR]
    mov w10, #12
    ADR x11, or_six
    umaddl x9, w9, w10, x11
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    stp w10, w11, [sp, #128]
    str w12, [sp, #136]
    mov w25, #0                     ; layer
    mov w26, #0                     ; total
    add x27, x21, #BC_LAYERS
1:  ldr w9, [x21, #BC_N]
    cmp w25, w9
    b.hs 2f
    mov x0, x19
    mov x1, x20
    ldr x2, [x27], #16
    mov w3, w22
    mov w4, w23
    mov w5, w24
    bl _fe_int
    str w0, [sp, w25, uxtw #2]
    add w26, w26, w0
    add w25, w25, #1
    b 1b
2:  cbz w26, 9f
    ; how far the blocks ahead allow it
    stp w22, w23, [sp, #140]
    str w24, [sp, #148]
    mov w25, #0
3:  cmp w25, w26
    b.ge 6f
    ldp w9, w10, [sp, #128]
    ldr w11, [sp, #136]
    add w22, w22, w9
    add w23, w23, w10
    add w24, w24, w11
    mov x0, x19
    mov x1, x20
    ldr x2, [x21, #BC_PRED]
    mov w3, w22
    mov w4, w23
    mov w5, w24
    bl _fe_pred
    cbz w0, 4f
    add w25, w25, #1
    b 3b
4:  ; cut the rest off, from the first layers or from the last ones
    sub w9, w26, w25                ; to remove
    ldr w10, [x21, #BC_N]
    ldr w11, [x21, #BC_TIP]
    mov w12, #0
5:  cmp w12, w10
    b.hs 6f
    cmp w9, #0
    b.le 6f
    sub w13, w10, #1
    sub w13, w13, w12
    cmp w11, #0
    csel w13, w12, w13, ne
    ldr w14, [sp, w13, uxtw #2]
    cmp w14, w9
    csel w15, w14, w9, lt
    sub w9, w9, w15
    sub w14, w14, w15
    str w14, [sp, w13, uxtw #2]
    add w12, w12, #1
    b 5b
6:  ldp w22, w23, [sp, #140]
    ldr w24, [sp, #148]
    mov w25, #0
    add x27, x21, #BC_LAYERS
7:  ldr w9, [x21, #BC_N]
    cmp w25, w9
    b.hs 8f
    ldr w26, [sp, w25, uxtw #2]
71: cmp w26, #0
    b.le 72f
    mov x0, x19
    mov x1, x20
    ldr x2, [x27, #8]
    mov w3, w22
    mov w4, w23
    mov w5, w24
    bl _fe_state
    mov w4, w0
    mov x0, x19
    mov w1, w22
    mov w2, w23
    mov w3, w24
    mov w5, #2
    bl _dc_set
    ldp w9, w10, [sp, #128]
    ldr w11, [sp, #136]
    add w22, w22, w9
    add w23, w23, w10
    add w24, w24, w11
    sub w26, w26, #1
    b 71b
72: add x27, x27, #16
    add w25, w25, #1
    b 7b
8:  mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; ---------------------------------------------------------------------------------------------------
; Snow and ice
; ---------------------------------------------------------------------------------------------------
ft_compile:
    ENTER
    mov w1, #16
    bl _fc_alloc
    mov x19, x0
    CSTR x0, "minecraft:ice"
    bl _st_find
    str w0, [x19]
    CSTR x0, "minecraft:snow"
    bl _st_find
    str w0, [x19, #4]
    mov x0, x19
    LEAVE
ft_place:
    ENTER
    mov x19, x0
    mov x21, x2
    mov w22, w3
    mov w23, w5
    mov w24, #0                     ; dx*16 + dz
    ldr x28, [x19, #DW_BX]
1:  lsr w9, w24, #4
    and w10, w24, #15
    add w25, w22, w9
    add w26, w23, w10
    mov x0, x19
    mov w1, #PH_MOTION
    mov w2, w25
    mov w3, w26
    bl _dc_heightat
    mov w27, w0
    mov x0, x19
    mov w1, w25
    mov w2, w27
    mov w3, w26
    bl _dc_biome
    mov w20, w0
    mov w5, w0
    mov x0, x19
    mov w1, w25
    sub w2, w27, #1
    mov w3, w26
    mov w4, #0
    bl _dc_freezesb
    cbz w0, 2f
    mov x0, x19
    mov w1, w25
    sub w2, w27, #1
    mov w3, w26
    ldr w4, [x21]
    mov w5, #2
    bl _dc_set
2:  mov x0, x19
    mov w1, w25
    mov w2, w27
    mov w3, w26
    mov w4, w20
    bl _dc_snowsb
    cbz w0, 3f
    mov x0, x19
    mov w1, w25
    mov w2, w27
    mov w3, w26
    ldr w4, [x21, #4]
    mov w5, #2
    bl _dc_set
    mov x0, x19
    mov w1, w25
    sub w2, w27, #1
    mov w3, w26
    bl _dc_get
    mov w20, w0
    mov w1, #K_snowy
    mov w2, #1
    bl _bx_pset
    cmp w0, w20
    b.eq 3f                         ; no such property, or already snowy
    mov w4, w0
    mov x0, x19
    mov w1, w25
    sub w2, w27, #1
    mov w3, w26
    mov w5, #2
    bl _dc_set
3:  add w24, w24, #1
    cmp w24, #256
    b.ne 1b
    mov w0, #1
    LEAVE
