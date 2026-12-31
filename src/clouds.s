; The clouds: the player's own clouds.png as cells of 12 x 4 x 12 blocks around the eye, fancy (boxes) or fast (flat).
; Source: reference/horizon/crates/horizon-client-render/src/clouds.rs. A list of faces is built when the eye reaches
; another group of 4 x 4 cells, passes the clouds' top or bottom, or moves a cell inside them; else only the place and
; the colours change. The nearest cells come first, and the faces write depth, so nothing blends twice.
;
; _clouds_init(void) -> 0, or -1 when the picture is missing (then there are no clouds). After _assets_open.
; _clouds_frame(x0 const FP*, x1 const SK*, w2 fast, w3 range in chunks, x4 game time, s0 partial tick) -> CD* of sky.inc.
;   After FP_CAMX..Z are set. SK_CLOUD and SK_CLOUDY are read.
; _clouds_set(x0 const u8 *rgba, w1 width, w2 height): another picture. For _clouds_init and the test.
; _clouds_other(void): the other of two lists from now on, for a second place: over a wormhole's far mouth (wormhole.s) are other clouds than
;   over the player. Whoever has drawn there calls it again. CD_GEN tells them apart.
; Main thread only.
.include "macros.inc"
.include "contract.inc"
.include "sky.inc"

.set SNAP, 4                    ; SNAP_CELLS
.set MARGIN, SNAP+2             ; MARGIN_CELLS
.set RANGE_MAX, 128             ; chunks, options.s
.set RMAX, 171+MARGIN           ; ceil(128 * 16 / 12) + MARGIN
.set FILLED, 0x80

.set K_CELLX, 0                 ; what the list was built for: MeshKey
.set K_CELLZ, 4
.set K_RADIUS, 8
.set K_FAST, 12
.set K_TOP, 16
.set K_BOTTOM, 20
.set K_SUBX, 24
.set K_SUBZ, 28

.zerofill __DATA,__bss,cd,CD_SIZE,4
.zerofill __DATA,__bss,wrapx,(2*RMAX+1)*4,3
.zerofill __DATA,__bss,wrapz,(2*RMAX+1)*4,3
.section __DATA,__data
.p2align 4
key:    .long 0, 0, -1, 0, 0, 0, 0, 0
mask:   .quad 0                 ; u8[h][w]: FILLED and bits 2..5 where north, south, west, east are empty
mask_w: .long 0, 0              ; and its height
cells:  .quad 0                 ; i16 x, z: CellIter
ncells: .long 0
cells_r: .long -1
; the same of the one that rests: key, cells, ncells, cells_r, cd
.p2align 4
rest_key:   .long 0, 0, -1, 0, 0, 0, 0, 0
rest_cells: .quad 0
            .long 0, -1
rest_cd:    .space CD_GEN
            .long 0x80000000
            .space CD_SIZE - CD_GEN - 4
.section __TEXT,__const
.p2align 4
shades: .float 1.0, 0.7, 0.8, 0.9

FN _clouds_init
    ENTER 16
    CSTR x0, "assets/minecraft/textures/environment/clouds.png"
    add x1, sp, #8
    bl _assets_read
    mov w20, #-1
    cbz x0, 9f
    mov x19, x0
    ldr x1, [sp, #8]
    mov x2, sp
    add x3, sp, #4
    bl _png_decode
    mov x21, x0
    mov x0, x19
    bl _free
    cbz x21, 9f
    mov x0, x21
    ldp w1, w2, [sp]
    bl _clouds_set
    mov x0, x21
    bl _free
    mov w20, #0
9:  mov w0, w20
    LEAVE

FN _clouds_set
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    ADR x22, mask
    ldr x0, [x22]
    bl _free
    umull x0, w20, w21
    mov x1, #1
    bl _calloc
    str x0, [x22]
    stp w20, w21, [x22, #8]
    ADR x9, key                     ; the next frame builds the list again
    mov w10, #-1
    str w10, [x9, #K_RADIUS]
    ADR x9, rest_key
    str w10, [x9, #K_RADIUS]
    cbz x0, 9f
    ; CloudMask::build, filled from alpha 10 on (load_clouds in game.rs)
    mov w1, #0                      ; z
1:  cmp w1, #0
    sub w3, w1, #1
    sub w4, w21, #1
    csel w3, w4, w3, eq             ; the row to the north
    add w4, w1, #1
    cmp w4, w21
    csel w4, wzr, w4, eq            ; to the south
    umull x5, w1, w20
    umull x3, w3, w20
    umull x4, w4, w20
    mov w2, #0
2:  add x6, x5, w2, uxtw
    add x9, x19, x6, lsl #2
    ldrb w9, [x9, #3]
    cmp w9, #10
    b.lo 4f
    cmp w2, #0
    sub w7, w2, #1
    sub w8, w20, #1
    csel w7, w8, w7, eq
    add w8, w2, #1
    cmp w8, w20
    csel w8, wzr, w8, eq
    mov w10, #FILLED
.macro SIDE row, col, bit
    add x9, \row, \col, uxtw
    add x9, x19, x9, lsl #2
    ldrb w9, [x9, #3]
    orr w11, w10, #1<<\bit
    cmp w9, #10
    csel w10, w11, w10, lo
.endm
    SIDE x3, w2, 2
    SIDE x4, w2, 3
    SIDE x5, w7, 4
    SIDE x5, w8, 5
    strb w10, [x0, x6]
4:  add w2, w2, #1
    cmp w2, w20
    b.lo 2b
    add w1, w1, #1
    cmp w1, w21
    b.lo 1b
9:  LEAVE

; Lcells(w0 radius): CellIter, rings of equal |x| + |z| from the inside out, and room for the faces. Leaf but for malloc
Lcells:
    ENTER
    mov w19, w0
    ADR x20, cells
    ldr x0, [x20]
    bl _free
    ADR x21, cd
    ldr x0, [x21, #CD_QUADS]
    bl _free
    add w22, w19, w19
    add w22, w22, #1
    mul w22, w22, w22               ; no more cells than the square has
    lsl x0, x22, #2
    bl _malloc
    str x0, [x20]
    CSTR x9, "no memory for the clouds"
    cbz x0, 8f
    mov x1, x0
    mul w9, w19, w19                ; r2
    mov w2, #0                      ; ring
1:  neg w3, w2                      ; x
2:  cmp w3, #0
    cneg w4, w3, mi
    sub w4, w2, w4                  ; z
    cmp w4, w19
    b.gt 4f
    mul w5, w3, w3
    madd w5, w4, w4, w5
    cmp w5, w9
    b.gt 4f
    neg w6, w4
    strh w3, [x1]
    strh w6, [x1, #2]
    add x1, x1, #4
    cbz w4, 4f
    strh w3, [x1]
    strh w4, [x1, #2]
    add x1, x1, #4
4:  add w3, w3, #1
    cmp w3, w2
    b.le 2b
    add w2, w2, #1
    cmp w2, w19, lsl #1
    b.le 1b
    sub x1, x1, x0
    lsr x1, x1, #2
    stp w1, w19, [x20, #8]
    ; a cell shows four faces at most: top, bottom and two sides; the nine around the eye their insides as well
    add x0, x1, #16
    lsl x0, x0, #4
    bl _malloc
    str x0, [x21, #CD_QUADS]
    CSTR x9, "no memory for the clouds"
    cbz x0, 8f
    LEAVE
8:  mov x0, x9
    bl _rt_panic

; Lwrap(x0 u32 out[], w1 first cell, w2 how many, w3 size, w4 step): the picture repeats
Lwrap:
    sdiv w5, w1, w3
    msub w5, w5, w3, w1
    add w6, w5, w3
    cmp w5, #0
    csel w5, w6, w5, lt
1:  mul w6, w5, w4
    str w6, [x0], #4
    add w5, w5, #1
    cmp w5, w3
    csel w5, wzr, w5, eq
    subs w2, w2, #1
    b.ne 1b
    ret

FN _clouds_other
    ADR x9, key
    ADR x10, rest_key
    ldp q0, q1, [x9]
    ldp q2, q3, [x10]
    stp q2, q3, [x9]
    stp q0, q1, [x10]
    ADR x9, cells
    ldp x11, x12, [x9]                  ; ncells and cells_r
    ldp x13, x14, [x10, #32]
    stp x13, x14, [x9]
    stp x11, x12, [x10, #32]
    ADR x9, cd
    ADR x10, rest_cd
    mov w11, #CD_SIZE/16
1:  ldr q0, [x9]
    ldr q1, [x10]
    str q1, [x9], #16
    str q0, [x10], #16
    subs w11, w11, #1
    b.ne 1b
    ret

FN _clouds_frame
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov w21, w2
    ADR x22, cd
    str wzr, [x22, #CD_NQUADS]
    ADR x9, mask
    ldr x10, [x9]
    cbz x10, 9f
    ldp w23, w24, [x9, #8]
    ; Input::state. How far they have moved: 400 ticks a cell
    mov w9, #400
    umull x9, w23, w9
    sdiv x10, x4, x9
    msub x10, x10, x9, x4
    add x11, x10, x9
    cmp x10, #0
    csel x10, x11, x10, lt
    fcvt d1, s0
    scvtf d0, x10
    ucvtf d2, w23
    ucvtf d3, w24
    fmov d4, #12.0
    fadd d0, d0, d1
    MOV64 x9, 0x3f9eb851fcb32aa0    ; 0.030000001
    fmov d1, x9
    fmul d0, d0, d1
    ldr d1, [x19, #FP_CAMX]
    fadd d0, d1, d0                 ; x
    ldr d1, [x19, #FP_CAMZ]
    MOV64 x9, 0x400fae147ae147ae    ; 3.96
    fmov d5, x9
    fadd d1, d1, d5                 ; z
    fmul d2, d2, d4                 ; size of the picture in blocks
    fmul d3, d3, d4
.macro WRAP v, size                 ; v -= floor(v / size) * size
    fdiv d5, \v, \size
    frintm d5, d5
    fmul d5, d5, \size
    fsub \v, \v, d5
.endm
    WRAP d0, d2
    WRAP d1, d3
    fdiv d2, d0, d4
    fdiv d3, d1, d4
    fcvtms w9, d2                   ; the cell the eye is in
    fcvtms w10, d3
    and w11, w9, #~(SNAP-1)         ; neither is below 0
    and w12, w10, #~(SNAP-1)
    scvtf d2, w11
    scvtf d3, w12
    fmsub d2, d2, d4, d0            ; exact: whole numbers below 2^53 and a rest without rounding
    fmsub d3, d3, d4, d1
    fcvt s2, d2
    fcvt s3, d3
    fneg s2, s2
    fneg s3, s3
    ldr s4, [x20, #SK_CLOUDY]
    fcvt d4, s4
    ldr d5, [x19, #FP_CAMY]
    fsub d4, d4, d5
    fcvt s4, d4                     ; bottom
    str s2, [x22, #CD_AT]
    str s4, [x22, #CD_AT+4]
    str s3, [x22, #CD_AT+8]
    str wzr, [x22, #CD_AT+12]
    fcmp s4, #0.0
    cset w13, ls                    ; the tops show
    fmov s5, #4.0
    fadd s5, s4, s5
    fcmp s5, #0.0
    cset w14, ge                    ; the bottoms
    sub w15, w9, w11
    sub w16, w10, w12
    tst w13, w14
    csel w15, w15, wzr, ne          ; insides are seen from inside alone
    csel w16, w16, wzr, ne
    cmp w21, #0
    csel w13, wzr, w13, ne
    csel w14, wzr, w14, ne
    csel w15, wzr, w15, ne
    csel w16, wzr, w16, ne
    ; radius_cells: the range over 12, rounded up, and the margin
    mov w17, #RANGE_MAX
    cmp w3, w17
    csel w3, w17, w3, gt
    lsl w3, w3, #4
    add w3, w3, #11
    mov w17, #12
    udiv w3, w3, w17
    add w25, w3, #MARGIN
    stp w11, w12, [sp]
    stp w25, w21, [sp, #8]
    stp w13, w14, [sp, #16]
    stp w15, w16, [sp, #24]
    ; colours: [1, 0.7, 0.8, 0.9] times it, in whole 255ths
    ldr q0, [x20, #SK_CLOUD]
    ADR x9, shades
    ldr q1, [x9]
    movi v2.4s, #0
    fmov v3.4s, #1.0
    MOV32 w9, 0x437f0000
    dup v4.4s, w9
    add x9, x22, #CD_COLORS
.irp i, 0, 1, 2, 3
    fmul v5.4s, v0.4s, v1.s[\i]
    mov v5.s[3], v0.s[3]
    fmax v5.4s, v5.4s, v2.4s
    fmin v5.4s, v5.4s, v3.4s
    fmul v5.4s, v5.4s, v4.4s
    fcvtzu v5.4s, v5.4s
    ucvtf v5.4s, v5.4s
    fdiv v5.4s, v5.4s, v4.4s
    str q5, [x9], #16
.endr
    ldp q0, q1, [sp]
    ADR x9, key
    ldp q2, q3, [x9]
    cmeq v2.4s, v2.4s, v0.4s
    cmeq v3.4s, v3.4s, v1.4s
    and v2.16b, v2.16b, v3.16b
    uminv s2, v2.4s
    fmov w10, s2
    cbnz w10, 8f
    stp q0, q1, [x9]
    ADR x9, cells_r
    ldr w9, [x9]
    cmp w9, w25
    b.eq 2f
    mov w0, w25
    bl Lcells
2:  ldr w1, [sp, #K_CELLX]
    sub w1, w1, w25
    add w26, w25, w25
    add w26, w26, #1
    mov w2, w26
    mov w3, w23
    mov w4, #1
    ADR x0, wrapx
    bl Lwrap
    ldr w1, [sp, #K_CELLZ]
    sub w1, w1, w25
    mov w2, w26
    mov w3, w24
    mov w4, w23
    ADR x0, wrapz
    bl Lwrap
    bl Lbuild
8:  ldr w9, [x22, #CD_COUNT]
    str w9, [x22, #CD_NQUADS]
9:  mov x0, x22
    LEAVE

; Lbuild: the faces of all filled cells, nearest first. x22 cd, w25 radius, the key at [sp]. Leaf
Lbuild:
    ADR x0, cells
    ldr w1, [x0, #8]
    ldr x0, [x0]
    add x1, x0, w1, uxtw #2
    ldr x2, [x22, #CD_QUADS]
    mov x17, x2
    ADR x3, mask
    ldr x3, [x3]
    ADR x4, wrapx
    add x4, x4, w25, uxtw #2        ; so that cell 0 is at 0
    ADR x5, wrapz
    add x5, x5, w25, uxtw #2
    ldp w6, w7, [sp, #K_TOP]
    ldp w8, w16, [sp, #K_SUBX]
    ldr w15, [sp, #K_FAST]
1:  ldrsh x9, [x0], #2
    ldrsh x10, [x0], #2
    ldr w11, [x4, x9, lsl #2]
    ldr w12, [x5, x10, lsl #2]
    add w11, w11, w12
    ldrb w11, [x3, w11, uxtw]
    cbz w11, 7f
    lsl w12, w9, #18                ; Quad::packed
    bfi w12, w10, #4, #14
    cbnz w15, 6f
    str w12, [x2]                   ; emit_fancy_cell. 0 top
    add x2, x2, w6, uxtw #2
    add w13, w12, #1
    str w13, [x2]                   ; 1 bottom
    add x2, x2, w7, uxtw #2
    sub w9, w9, w8
    sub w10, w10, w16
    ; 2..5 north, south, west, east: open, and turned to the eye
.macro OPEN bit, v, cc
    cmp \v, #0
    ubfx w14, w11, #\bit, #1
    csel w14, w14, wzr, \cc
    add w13, w12, #\bit
    str w13, [x2]
    add x2, x2, w14, uxtw #2
.endm
    OPEN 2, w10, gt
    OPEN 3, w10, lt
    OPEN 4, w9, gt
    OPEN 5, w9, lt
    add w9, w9, #1
    add w10, w10, #1
    cmp w9, #2
    ccmp w10, #2, #2, ls
    b.hi 7f
.irp f, 6, 7, 8, 9, 10, 11
    add w13, w12, #\f
    str w13, [x2], #4
.endr
    b 7f
6:  add w13, w12, #12               ; emit_flat_cell: seen from below and from above
    add w14, w12, #13
    stp w13, w14, [x2], #8
7:  cmp x0, x1
    b.lo 1b
    sub x2, x2, x17
    lsr x2, x2, #2
    str w2, [x22, #CD_COUNT]
    ldr w9, [x22, #CD_GEN]
    add w9, w9, #1
    str w9, [x22, #CD_GEN]
    ret
