; Block, mob, sky and HUD textures, drawn at startup. Each tile is a short list of drawing steps
; (24-byte records) that _tex_build runs over the 16x16 RGBA tile. The art below is our own.
.include "macros.inc"
.include "contract.inc"

; ---------------------------------------------------------------- drawing steps
; A record is: op, seven byte arguments, two pointers.
.set OP_END, 0
.set OP_FIELD, 1
.set OP_OCT, 2
.set OP_RANK, 3
.set OP_QUANT, 4
.set OP_SHADE, 5
.set OP_MUL, 6
.set OP_PAT, 7
.set OP_RECT, 8
.set OP_COPY, 9
.set OP_SPECK, 10
.set OP_RINGS, 11
.set OP_BRICK, 12
.set OP_CELLS, 13
.set OP_LINES, 14
.set OP_FRINGE, 15
.set OP_CRACK, 16
.set NUM_OPS, 17

.macro REC op, a=0, b=0, c=0, d=0, e=0, f=0, g=0, p=0, q=0
    .byte \op, \a, \b, \c, \d, \e, \f, \g
    .quad \p, \q
.endm
; Start the noise field, add an octave (cells of 2^lx by 2^ly pixels), rank the pixels 0..255.
; Ranking makes the share of each tone fixed, whatever the seed.
.macro FIELD
    REC OP_FIELD
.endm
.macro OCT seed, lx, ly, weight
    REC OP_OCT, \seed, \lx, \ly, \weight
.endm
.macro RANK
    REC OP_RANK
.endm
; Paint a rectangle with palette tones chosen by rank and a threshold table
.macro QUANT pal, thr, x=0, y=0, w=16, h=16
    REC OP_QUANT, 0, \x, \y, \w, \h, 0, 0, \pal, \thr
.endm
; Lighten or darken visible pixels by up to 2*amp, following the rank
.macro SHADE amp, x=0, y=0, w=16, h=16
    REC OP_SHADE, \amp, \x, \y, \w, \h
.endm
; Multiply visible pixels by factor/128
.macro MUL factor, x, y, w, h
    REC OP_MUL, \factor, \x, \y, \w, \h
.endm
; Paint a 16x16 character map. '.' leaves the pixel alone, 0-9 a-p pick a color.
.macro PAT art, pal, mirror=0, dx=0, dy=0
    REC OP_PAT, \mirror, \dx, \dy, 0, 0, 0, 0, \art, \pal
.endm
.macro BOX pal, idx, x, y, w, h
    REC OP_RECT, \idx, \x, \y, \w, \h, 0, 0, \pal
.endm
.macro COPY tile
    REC OP_COPY, \tile
.endm
; Single pixels of one color on visible pixels, chance in 256ths
.macro SPECK pal, idx, seed, chance
    REC OP_SPECK, \seed, \chance, \idx, 0, 0, 0, 0, \pal
.endm
; Growth rings with bark (colors 0, 1) on the border. rings: a color per distance step from the middle
.macro RINGS pal, rings
    REC OP_RINGS, 0, 0, 0, 0, 0, 0, 0, \pal, \rings
.endm
; Courses of bricks or boards. Colors: 0 bed joint, 1 side joint, 2 lower edge, 3-5 body, 6 upper edge.
; flags: 1 draws the upper edge, 2 the lower edge. offs: x offset per course.
.macro BRICK pal, offs, w, h, seed, flags
    REC OP_BRICK, \w, \h, \seed, \flags, 0, 0, 0, \pal, \offs
.endm
; Rounded stones around hand-placed points. Colors: 0 gap, 1 shadow ... 5 light. gap in 1/8 pixel.
.macro CELLS pal, pts, n, gap
    REC OP_CELLS, \n, \gap, 0, 0, 0, 0, 0, \pal, \pts
.endm
; One color per column (axis 0) or row (axis 1)
.macro LINES pal, map, axis
    REC OP_LINES, \axis, 0, 0, 0, 0, 0, 0, \pal, \map
.endm
; A cover hanging over the upper edge, with a depth per column, and its shadow
.macro FRINGE pal, depths
    REC OP_FRINGE, 0, 0, 0, 0, 0, 0, 0, \pal, \depths
.endm
; Crack stage n of the stage map
.macro CRACK n
    REC OP_CRACK, \n, 0, 0, 0, 0, 0, 0, a_crack, p_crack
.endm
.macro DONE
    REC OP_END
.endm
; Soft noise used by most natural materials: wide and flat, medium, and a little per pixel
.macro SOFT seed, w0=6, w1=5, w2=3
    FIELD
    OCT \seed, 2, 1, \w0
    OCT \seed+1, 1, 0, \w1
    OCT \seed+2, 0, 0, \w2
    RANK
.endm

; ---------------------------------------------------------------- interpreter
; Register use in the steps: x19 tile, x23 field (256 words), x24 ranks (256 bytes),
; w25-w27 hash constants, w0-w6 arguments a-g, x7 and x8 the pointers. x9-x17 are scratch.

; dst = src + delta, limited to 0..255. Clobbers flags.
.macro ADDSAT dst, src, delta
    adds \dst, \src, \delta
    csel \dst, wzr, \dst, mi
    cmp \dst, #255
    csinv \dst, \dst, wzr, ls
    and \dst, \dst, #255
.endm

; _tex_build(u8 *out): draws NUM_TILES tiles of 16*16*4 bytes. Same bytes every time.
FN _tex_build
    ENTER 1296
    mov x21, x0
    mov w22, #0
    mov x23, sp
    add x24, sp, #1024
    MOV32 w25, 0x9e3779b1
    MOV32 w26, 0x85ebca77
    MOV32 w27, 0xc2b2ae3d
Ltile:
    add x19, x21, x22, lsl #10
    movi v0.2d, #0                  ; start from a fully transparent tile
    mov x9, x19
    mov w10, #16
1:  stp q0, q0, [x9], #32
    stp q0, q0, [x9], #32
    subs w10, w10, #1
    b.ne 1b
    ADR x9, tiles
    ldr x20, [x9, w22, uxtw #3]
Lstep:
    ldrb w9, [x20]
    cbz w9, Lfinish
    ldrb w0, [x20, #1]
    ldrb w1, [x20, #2]
    ldrb w2, [x20, #3]
    ldrb w3, [x20, #4]
    ldrb w4, [x20, #5]
    ldp x7, x8, [x20, #8]
    ADR x10, ops
    ldr x9, [x10, w9, uxtw #3]
    blr x9
    add x20, x20, #24
    b Lstep

; Give transparent pixels the average visible color, so that mipmaps get no dark fringes
Lfinish:
    mov x10, #0                     ; sums of r, g, b and the count
    mov x11, #0
    mov x12, #0
    mov x13, #0
    mov x9, #0
1:  ldr w14, [x19, x9, lsl #2]
    lsr w15, w14, #24
    cbz w15, 2f
    and w15, w14, #0xff
    add x10, x10, x15
    ubfx w15, w14, #8, #8
    add x11, x11, x15
    ubfx w15, w14, #16, #8
    add x12, x12, x15
    add x13, x13, #1
2:  add x9, x9, #1
    cmp x9, #256
    b.ne 1b
    cmp x13, #256
    b.eq 5f
    udiv x10, x10, x13
    udiv x11, x11, x13
    udiv x12, x12, x13
    orr w10, w10, w11, lsl #8
    orr w10, w10, w12, lsl #16
    mov x9, #0
3:  ldr w14, [x19, x9, lsl #2]
    lsr w15, w14, #24
    cbnz w15, 4f
    str w10, [x19, x9, lsl #2]
4:  add x9, x9, #1
    cmp x9, #256
    b.ne 3b
5:  add w22, w22, #1
    cmp w22, #NUM_TILES
    b.ne Ltile
    LEAVE

; Lhash: (w10 x, w11 y, w12 seed) -> w13. Clobbers w14 only.
Lhash:
    mul w13, w10, w25
    mul w14, w11, w26
    eor w13, w13, w14, ror #7
    mul w14, w12, w27
    eor w13, w13, w14
    eor w13, w13, w13, lsr #15
    mul w13, w13, w25
    eor w13, w13, w13, lsr #13
    mul w13, w13, w26
    eor w13, w13, w13, lsr #16
    ret

Lop_field:
    movi v0.2d, #0
    mov x9, x23
    mov w10, #16
1:  stp q0, q0, [x9], #32
    stp q0, q0, [x9], #32
    subs w10, w10, #1
    b.ne 1b
    ret

; Octave of value noise: random corners, straight interpolation. Corner numbers wrap at the tile
; edge, so the result tiles. w0 seed, w1 log2 cell width, w2 log2 cell height, w3 weight.
Lop_oct:
    mov x15, x30
    mov w12, w0
    mov w9, #16
    lsr w8, w9, w1
    sub w8, w8, #1                  ; wrap masks for the corner numbers
    lsr w9, w9, w2
    sub w9, w9, #1
    mov w28, #0
1:  and w4, w28, #15                ; shift by the seed so octaves do not share corners
    add w4, w4, w0, lsl #1
    add w4, w4, w0
    and w4, w4, #15
    lsr w5, w28, #4
    add w5, w5, w0, lsl #2
    add w5, w5, w0
    and w5, w5, #15
    lsr w10, w4, w1                 ; corner and position inside the cell
    lsl w6, w10, w1
    sub w6, w4, w6
    lsr w11, w5, w2
    lsl w7, w11, w2
    sub w7, w5, w7
    mov w5, w10
    mov w4, #1
    lsl w4, w4, w1
    sub w4, w4, w6
    bl Lhash
    and w16, w13, #255
    mul w16, w16, w4
    add w10, w5, #1
    and w10, w10, w8
    bl Lhash
    and w13, w13, #255
    madd w16, w13, w6, w16
    add w11, w11, #1
    and w11, w11, w9
    bl Lhash
    and w13, w13, #255
    mul w17, w13, w6
    mov w10, w5
    bl Lhash
    and w13, w13, #255
    madd w17, w13, w4, w17
    mov w5, #1
    lsl w5, w5, w2
    sub w5, w5, w7
    mul w16, w16, w5
    madd w16, w17, w7, w16
    mul w16, w16, w3
    lsl w16, w16, #4
    lsr w16, w16, w1
    lsr w16, w16, w2
    ldr w17, [x23, w28, uxtw #2]
    add w17, w17, w16
    str w17, [x23, w28, uxtw #2]
    add w28, w28, #1
    cmp w28, #256
    b.ne 1b
    ret x15

; Rank of each field value among all 256, ties by position
Lop_rank:
    mov x9, #0
1:  ldr w10, [x23, x9, lsl #2]
    mov w11, #0
    mov x12, #0
2:  ldr w13, [x23, x12, lsl #2]
    cmp x12, x9
    cinc w14, w10, lo               ; earlier pixels also count when equal
    cmp w13, w14
    cinc w11, w11, lo
    add x12, x12, #1
    cmp x12, #256
    b.ne 2b
    strb w11, [x24, x9]
    add x9, x9, #1
    cmp x9, #256
    b.ne 1b
    ret

; Loop over the rectangle w1 x, w2 y, w3 width, w4 height. The body gets the pixel index in w10
; and branches to 3 to go on. Uses w5, w6, w9.
.macro RECT_BEGIN
    add w5, w2, w4
    add w6, w1, w3
1:  mov w9, w1
2:  add w10, w9, w2, lsl #4
.endm
.macro RECT_END
3:  add w9, w9, #1
    cmp w9, w6
    b.lo 2b
    add w2, w2, #1
    cmp w2, w5
    b.lo 1b
.endm
; w = palette[ first i with rank <= thr[i] ]. rank in w11, thr table in \thr. Clobbers x12, w13.
.macro TONE w, pal, thr
    mov x12, #0
7:  ldrb w13, [\thr, x12]
    cmp w11, w13
    add x12, x12, #1
    b.hi 7b
    add x12, \pal, x12, lsl #2
    ldur \w, [x12, #-4]
.endm

Lop_quant:
    RECT_BEGIN
    ldrb w11, [x24, w10, uxtw]
    TONE w14, x7, x8
    str w14, [x19, w10, uxtw #2]
    RECT_END
    ret

Lop_shade:
    ADR x8, shade_thr
    RECT_BEGIN
    add x15, x19, w10, uxtw #2
    ldrb w11, [x15, #3]
    cbz w11, 3f
    ldrb w11, [x24, w10, uxtw]
    mov x12, #0
4:  ldrb w13, [x8, x12]
    cmp w11, w13
    add x12, x12, #1
    b.hi 4b
    sub w12, w12, #3                ; step -2..2
    mul w12, w12, w0
.irp ch, 0, 1, 2
    ldrb w13, [x15, #\ch]
    ADDSAT w13, w13, w12
    strb w13, [x15, #\ch]
.endr
    RECT_END
    ret

Lop_mul:
    RECT_BEGIN
    add x15, x19, w10, uxtw #2
.irp ch, 0, 1, 2
    ldrb w13, [x15, #\ch]
    mul w13, w13, w0
    lsr w13, w13, #7
    ADDSAT w13, w13, wzr
    strb w13, [x15, #\ch]
.endr
    RECT_END
    ret

; w = color number of map character w. Letters go on from 10.
.macro DIGIT w
    sub \w, \w, #'0'
    cmp \w, #10
    b.lo 7f
    sub \w, \w, #('a' - '0' - 10)
7:
.endm

Lop_pat:
    mov w9, #0
1:  ldrb w10, [x7, w9, uxtw]
    cmp w10, #'.'
    b.eq 2f
    DIGIT w10
    ldr w10, [x8, w10, uxtw #2]
    and w11, w9, #15
    cmp w0, #0
    eor w12, w11, #15
    csel w11, w12, w11, ne
    add w11, w11, w1
    and w11, w11, #15
    add w12, w2, w9, lsr #4
    and w12, w12, #15
    add w11, w11, w12, lsl #4
    str w10, [x19, w11, uxtw #2]
2:  add w9, w9, #1
    cmp w9, #256
    b.ne 1b
    ret

Lop_rect:
    ldr w0, [x7, w0, uxtw #2]
    RECT_BEGIN
    str w0, [x19, w10, uxtw #2]
    RECT_END
    ret

Lop_copy:
    add x9, x21, x0, lsl #10
    mov x10, x19
    mov w11, #32
1:  ldp q0, q1, [x9], #32
    stp q0, q1, [x10], #32
    subs w11, w11, #1
    b.ne 1b
    ret

Lop_speck:
    mov x15, x30
    mov w12, w0
    ldr w2, [x7, w2, uxtw #2]
    mov w9, #0
1:  and w10, w9, #15
    lsr w11, w9, #4
    bl Lhash
    and w13, w13, #255
    cmp w13, w1
    b.hs 2f
    ldr w13, [x19, w9, uxtw #2]
    lsr w13, w13, #24
    cbz w13, 2f
    str w2, [x19, w9, uxtw #2]
2:  add w9, w9, #1
    cmp w9, #256
    b.ne 1b
    ret x15

; Distances run 1..15 in half pixels from the middle. Rings are squares with rounded corners,
; bent a little by the noise.
Lop_rings:
    mov w9, #0
1:  and w10, w9, #15
    lsl w10, w10, #1
    subs w10, w10, #15
    cneg w10, w10, mi
    lsr w11, w9, #4
    lsl w11, w11, #1
    subs w11, w11, #15
    cneg w11, w11, mi
    cmp w10, w11
    csel w12, w10, w11, hi          ; larger distance
    csel w13, w11, w10, hi
    ldrb w14, [x24, w9, uxtw]
    cmp w12, #15
    b.ne 2f
    lsr w10, w14, #7                ; bark: color 0 or 1
    b 3f
2:  add w10, w12, w12, lsl #1
    add w10, w10, w13
    lsr w10, w10, #2
    add w10, w10, w14, lsr #7
    ldrb w10, [x8, w10, uxtw]
    DIGIT w10
3:  ldr w10, [x7, w10, uxtw #2]
    str w10, [x19, w9, uxtw #2]
    add w9, w9, #1
    cmp w9, #256
    b.ne 1b
    ret

Lop_brick:
    mov x15, x30
    mov w12, w2
    mov w9, #0
1:  lsr w4, w9, #4
    udiv w11, w4, w1                ; course, and row inside it
    msub w4, w11, w1, w4
    ldrb w5, [x8, w11, uxtw]
    add w5, w5, w9
    and w5, w5, #15
    udiv w10, w5, w0                ; brick, and column inside it
    msub w5, w10, w0, w5
    mov w6, #0
    add w16, w4, #1
    cmp w16, w1
    b.eq 3f
    mov w6, #1
    add w16, w5, #1
    cmp w16, w0
    b.eq 3f
    bl Lhash
    and w13, w13, #255
    mov w6, #3
    cmp w13, #85
    cinc w6, w6, hs
    cmp w13, #170
    cinc w6, w6, hs
    tbz w3, #0, 2f
    cbnz w4, 2f
    mov w6, #6
2:  tbz w3, #1, 3f
    add w16, w4, #2
    cmp w16, w1
    b.ne 3f
    mov w6, #2
3:  ldr w6, [x7, w6, uxtw #2]
    str w6, [x19, w9, uxtw #2]
    add w9, w9, #1
    cmp w9, #256
    b.ne 1b
    ret x15

; For each pixel find the two nearest points (distances wrap around the tile). Nearly equal
; distances are the gap between stones. Stones are lit from the upper left.
Lop_cells:
    scvtf s7, w1
    fmov s6, #0.125
    fmul s7, s7, s6
    mov w9, #0
1:  mov w1, #0x7fff                 ; nearest, second nearest
    mov w2, #0x7fff
    mov w3, #0                      ; index and slope of the nearest
    mov w4, #0
    mov w5, #0
2:  add x10, x8, w5, uxtw #1
    ldrb w11, [x10]
    ldrb w12, [x10, #1]
    and w10, w9, #15
    sub w11, w10, w11
    add w11, w11, #8
    and w11, w11, #15
    sub w11, w11, #8
    lsr w10, w9, #4
    sub w12, w10, w12
    add w12, w12, #8
    and w12, w12, #15
    sub w12, w12, #8
    mul w13, w11, w11
    madd w13, w12, w12, w13
    cmp w13, w1
    b.hs 3f
    mov w2, w1
    mov w1, w13
    mov w3, w5
    add w4, w11, w12
    b 4f
3:  cmp w13, w2
    csel w2, w13, w2, lo
4:  add w5, w5, #1
    cmp w5, w0
    b.ne 2b
    scvtf s0, w1
    scvtf s1, w2
    fsqrt s0, s0
    fsqrt s1, s1
    fsub s0, s1, s0
    mov w6, #0
    fcmp s0, s7
    b.mi 5f
    mov w10, #3
    udiv w6, w3, w10
    msub w6, w6, w10, w3
    add w6, w6, #2
    cmn w4, #2
    cinc w6, w6, lt
    cmp w4, #2
    b.lt 5f
    sub w6, w6, #1
5:  ldr w6, [x7, w6, uxtw #2]
    str w6, [x19, w9, uxtw #2]
    add w9, w9, #1
    cmp w9, #256
    b.ne 1b
    ret

Lop_lines:
    mov w9, #0
1:  and w10, w9, #15
    lsr w11, w9, #4
    cmp w0, #0
    csel w10, w10, w11, eq
    ldrb w10, [x8, w10, uxtw]
    cmp w10, #'.'
    b.eq 2f
    DIGIT w10
    ldr w10, [x7, w10, uxtw #2]
    str w10, [x19, w9, uxtw #2]
2:  add w9, w9, #1
    cmp w9, #256
    b.ne 1b
    ret

Lop_fringe:
    ADR x6, thr4
    MOV32 w4, 0x7f7f7f
    MOV32 w5, 0x3f3f3f
    mov w9, #0
1:  and w10, w9, #15
    ldrb w10, [x8, w10, uxtw]
    sub w10, w10, #'0'
    cmp w10, w9, lsr #4
    b.lo 3f
    b.eq 2f
    ldrb w11, [x24, w9, uxtw]
    TONE w14, x7, x6
    str w14, [x19, w9, uxtw #2]
    b 3f
2:  ldr w10, [x19, w9, uxtw #2]     ; shadow below: 3/4 of the color, alpha kept
    and w11, w10, #0xff000000
    lsr w12, w10, #1
    and w12, w12, w4
    lsr w10, w10, #2
    and w10, w10, w5
    add w12, w12, w10
    orr w12, w12, w11
    str w12, [x19, w9, uxtw #2]
3:  add w9, w9, #1
    cmp w9, #256
    b.ne 1b
    ret

; Paints map digits up to stage w0. Color 0 is a fresh crack, 3 one that has been open for a while.
Lop_crack:
    mov w9, #0
1:  ldrb w10, [x7, w9, uxtw]
    cmp w10, #'.'
    b.eq 2f
    sub w10, w10, #'0'
    subs w10, w0, w10
    b.lo 2f
    cmp w10, #3
    mov w11, #3
    csel w10, w10, w11, lo
    ldr w10, [x8, w10, uxtw #2]
    str w10, [x19, w9, uxtw #2]
2:  add w9, w9, #1
    cmp w9, #256
    b.ne 1b
    ret

; ---------------------------------------------------------------- tables
.section __DATA,__const
.p2align 3
ops:
    .quad 0, Lop_field, Lop_oct, Lop_rank, Lop_quant, Lop_shade, Lop_mul, Lop_pat, Lop_rect
    .quad Lop_copy, Lop_speck, Lop_rings, Lop_brick, Lop_cells, Lop_lines, Lop_fringe, Lop_crack
.if . - ops != NUM_OPS*8
.error "ops table does not match the op numbers"
.endif

; Palettes: PAL takes 0xRRGGBB colors, dark to light, PALA the same with an alpha.
.macro PALA alpha, v:vararg
.irp c, \v
    .byte ((\c)>>16)&255, ((\c)>>8)&255, (\c)&255, \alpha
.endr
.endm
.macro PAL v:vararg
    PALA 255, \v
.endm


; Last rank of each tone
shade_thr: .byte 34, 98, 160, 224, 255
thr3:  .byte 80, 185, 255
thr4:  .byte 48, 138, 216, 255
thr5:  .byte 26, 88, 172, 232, 255
thr6:  .byte 18, 66, 134, 198, 240, 255
thr_leaf: .byte 44, 100, 160, 212, 244, 255
.p2align 2

p_stone:   PAL 0x707172, 0x7a7b7c, 0x838485, 0x8d8e8f
p_dirt:    PAL 0x5e432f, 0x725139, 0x835f44, 0x956f51
p_dirt2:   PAL 0xa98a6b, 0x7c7468, 0x4c3626
p_grass:   PAL 0x8e8e8e, 0x9f9f9f, 0xafafaf, 0xbfbfbf, 0xd0d0d0
p_fringe:  PAL 0x4f6a30, 0x5b7837, 0x67863f, 0x759647
p_snowf:   PAL 0xd3dde6, 0xe4ecf2, 0xf0f5f8, 0xfbfdfe
p_cobble:  PAL 0x4b4c4e, 0x67686a, 0x77787a, 0x858688, 0x949597, 0xa6a7a9
p_plank:   PAL 0x6b5230, 0x7d6139, 0x967748, 0xa88755, 0xaf8e5a, 0xb69660, 0xc3a36c
p_bedrock: PAL 0x262627, 0x3d3d3f, 0x575759, 0x77777a, 0x98989b
p_water:   PALA 170, 0xa6a6a6, 0xb4b4b4, 0xc2c2c2, 0xd6d6d6
p_sand:    PAL 0xcdbd8c, 0xd8c999, 0xe0d2a4, 0xe8dcb2
p_gravel:  PAL 0x5f5b59, 0x6e6966, 0x8d837b, 0x7b7a7c, 0x9a938e, 0xaaa5a0
p_oakbark: PAL 0x4a3820, 0x5c4729, 0x6d5633, 0x7f663e
p_oakring: PAL 0x4f3c23, 0x624c2d, 0x8f7041, 0xa88752, 0xbd9c63
p_glass:   PAL 0x8fb0b8, 0xb9d6db, 0xdff0f3, 0xffffff
p_sandst:  PAL 0xb8a673, 0xc9b884, 0xd6c793, 0xdfd1a0, 0xe8dcb0
p_snow:    PAL 0xe2ebf2, 0xecf3f7, 0xf5f9fb, 0xfdfefe
p_ice:     PALA 200, 0x8fb7ef, 0x99bff2, 0xa6c9f6, 0xcfe4fd
p_clay:    PAL 0x949aa8, 0x9ca2b0, 0xa4aab7, 0xadb3bf
p_deeps:   PAL 0x3b3b41, 0x48484e, 0x55555b, 0x646469
p_lava:    PAL 0xb93a08, 0xd1500d, 0xe06a14, 0xec8a21, 0xf6ae37, 0xfdd766
p_brick:   PAL 0xaaa096, 0xa0968c, 0x7d3f31, 0x8f4a39, 0x995241, 0xa35c49, 0xb16c57
p_sbrick:  PAL 0x515254, 0x5a5b5d, 0x68696b, 0x797a7b, 0x7e7f80, 0x838485, 0x979899
p_torch:   PAL 0x5a4526, 0x7a5e34, 0x9b7b48, 0xe8871e, 0xffd23f, 0xfff6b8
p_blade:   PAL 0x6c6c6c, 0x848484, 0xa2a2a2, 0xc0c0c0
p_dandel:  PAL 0x2f5c1f, 0x43792b, 0x5a9638, 0xd99a10, 0xf8c81c, 0xffe95c
p_poppy:   PAL 0x2f5c1f, 0x43792b, 0x5a9638, 0x9d1913, 0xd22a1f, 0xee5140, 0x231614
p_cactus:  PAL 0x2f5e22, 0x407a2d, 0x509038, 0x63a647, 0xe9e7c0
p_cactop:  PAL 0x3f762d, 0x579a3f, 0x6bb04e, 0x86c465, 0xe9e7c0
p_cacbot:  PAL 0x3f762d, 0xa99a63, 0xbfb078, 0xd1c48e, 0x8b7d4d
p_glow:    PAL 0x94622a, 0xb57c34, 0xd9a248, 0xeabf63, 0xf6d780, 0xfff3bf
p_craft:   PAL 0x3b2a18, 0x5f4526, 0xa07a49, 0xba935d, 0xc9ccd0, 0x8b9095, 0x7d5a30
p_wwool:   PAL 0xd6dadb, 0xe1e5e6, 0xebeeee, 0xf5f7f7
p_rwool:   PAL 0x8d211d, 0x9d2822, 0xab302a, 0xb93b33
p_bwool:   PAL 0x2c3288, 0x343b98, 0x3d45a7, 0x4953b5
p_gwool:   PAL 0x476317, 0x52711b, 0x5e8020, 0x6b8f29
p_ywool:   PAL 0xe0a81c, 0xecb725, 0xf5c531, 0xfbd34a
p_birch:   PAL 0xc4c5bf, 0xd3d4ce, 0xdfe0db, 0xe9eae6
p_birchm:  PAL 0x2f2e2b, 0x55534d, 0x9b9a92
p_birring: PAL 0xcfd0ca, 0xe0e1dc, 0xa58f61, 0xbda873, 0xcfbc88
p_sprbark: PAL 0x2b1b0e, 0x382514, 0x46301b, 0x563d24
p_sprring: PAL 0x2f1f10, 0x402a17, 0x614623, 0x785830, 0x8c6a3c
p_obsid:   PAL 0x0d0917, 0x161023, 0x211934, 0x33264d, 0x4d3b6e
p_shelf:   PAL 0x6b5230, 0xa88755, 0xbd9c66, 0xa8342b, 0x7a231d, 0x3c5da6, 0x2a4279, 0x4c8a3c, 0x35652a, 0xd8c99a, 0xa99a6c, 0x7b4a96, 0x57326c, 0x2a1d10, 0xe6bd4a
p_pump:    PAL 0x9c4f0c, 0xb9640f, 0xce7614, 0xde881c, 0xea9b2f
p_stem:    PAL 0x8a470b, 0x5d5a24, 0x7c7a33, 0x9d9a48
p_carve:   PAL 0x241003, 0x5e2b06, 0xf0b04a
p_crack:   PALA 150, 0x1c1c1c
           PALA 175, 0x161616
           PALA 200, 0x101010
           PALA 220, 0x0a0a0a
p_pig:     PAL 0xe08f8f, 0xe99c9b, 0xf0a9a7, 0xf5b5b2
p_pigf:    PAL 0x1a1416, 0x8b3f47, 0xd57c80, 0xd8747c, 0xf9cac5, 0xffffff
p_fleece:  PAL 0xcfcfca, 0xdddcd7, 0xe9e8e4, 0xf4f3f0
p_face:    PAL 0xc3a590, 0xcdb09b, 0xd6bba7
p_sheepf:  PAL 0x17130f, 0xffffff, 0xcfa593, 0xe08d8d, 0xb06464, 0xa88a75, 0xcfcfca, 0xe9e8e4, 0xf6f5f2
p_hoof:    PAL 0x3d302a, 0x4b3c35, 0x594941, 0x6a584e
p_sun:     PAL 0xffd35a, 0xffe07c, 0xffee9f, 0xfffbd6
           PALA 90, 0xffc648
p_moon:    PAL 0x9ea6b7, 0xb6becd, 0xcdd4e0, 0xe4e9f1
           PALA 60, 0xcdd4e0
p_cloud:   PAL 0xe6ebf2, 0xf4f7fa, 0xffffff
p_heart:   PAL 0x2a0507, 0x9a1016, 0xd51c22, 0xf2494a, 0xffc9c4
p_heart0:  PALA 230, 0x120c0c
           PALA 170, 0x2c2424, 0x332a2a, 0x3a3030, 0x3a3030

; ---------------------------------------------------------------- art
; Row of a map. Every row must have 16 characters.
.macro R s
9:  .ascii "\s"
.if . - 9b != 16
.error "map row is not 16 wide"
.endif
.endm

; Small tables: course offsets, ring colors, stripes, depths, stone points
o_plank:   .byte 0, 9, 4, 12
o_brick:   .byte 0, 4, 0, 4
o_sbrick:  .byte 0, 8
r_log:     .ascii "4433443324433223"
s_pump:    .ascii "0133101344310132"
s_cactus:  .ascii ".12320123201232."
s_sandst:  .ascii "4430322332232044"
d_grass:   .ascii "3432354332453234"
d_snow:    .ascii "4454345434554345"
c_cobble:  .byte 2,2, 8,1, 13,4, 6,6, 11,9, 1,8, 5,12, 14,14, 10,14
c_gravel:  .byte 1,1, 5,0, 10,1, 14,2, 3,4, 8,5, 12,5, 0,7, 5,8, 10,9, 15,10, 2,11, 7,12, 12,13, 4,14
c_glow:    .byte 2,1, 7,2, 12,1, 15,5, 4,6, 10,6, 1,10, 7,10, 13,10, 4,14, 10,14
.p2align 2

a_coal:
    R "................"
    R "..0110.........."
    R ".012210...0110.."
    R ".012110..012210."
    R "..0110...011110."
    R "..........0110.."
    R "................"
    R ".....0110......."
    R "....013210......"
    R "....011110..00.."
    R ".....0110..0210."
    R "...........0110."
    R "..00........00.."
    R ".0210..0110....."
    R ".0110.012210...."
    R "..00...0110....."
a_iron:
    R "................"
    R ".........0000..."
    R "..000...012320.."
    R ".012300..01110.."
    R ".0122320..000..."
    R "..001110........"
    R "....000.....00.."
    R "...........0230."
    R ".000......01220."
    R "013200.....010.."
    R "0122320....00..."
    R ".001110........."
    R "...000...0000..."
    R "........012320.."
    R "........0112210."
    R ".........00000.."
a_gold:
    R "................"
    R "...00......00..."
    R "..0230....0230.."
    R "..01230...0120.."
    R "...0110....00..."
    R "....00.........."
    R ".........000...."
    R ".00.....02330..."
    R "0230....012230.."
    R "0110.....01110.."
    R ".00.......000..."
    R "....000........."
    R "...02330....00.."
    R "...01220...0230."
    R "....010....0110."
    R ".....0......00.."
a_diamond:
    R "................"
    R "...00..........."
    R "..0320.....00..."
    R ".032210...0320.."
    R ".012110..032210."
    R "..0110...012110."
    R "...00.....0110.."
    R "......00...00..."
    R ".....0320......."
    R "....032210......"
    R "....012110..00.."
    R ".....0110..0320."
    R "..00..00...0210."
    R ".0320.......00.."
    R ".0210..........."
    R "..00............"
a_redst:
    R "................"
    R "..00....00......"
    R ".0210..0230..00."
    R ".0110..0110.0210"
    R "..00....00...00."
    R ".....00........."
    R "....0230...00..."
    R ".00.0110..0210.."
    R "0210.00...0110.."
    R ".00........00..."
    R "......00.....00."
    R "..00.0210...0230"
    R ".0230.00....0110"
    R ".0110....00..00."
    R "..00....0210...."
    R ".........00....."
a_lapis:
    R "................"
    R "..000......00..."
    R ".01230....0210.."
    R ".002110..012310."
    R "..0000...001100."
    R "..........000..."
    R "....00.........."
    R "...0210..00....."
    R "..012310.010...."
    R "..00110...0..00."
    R "....00......0210"
    R ".00........01230"
    R "0210...000..0010"
    R "0110..01210..00."
    R ".00...012310...."
    R ".......0000....."
a_copper:
    R "................"
    R "..000.....00...."
    R ".02330...0440..."
    R ".012240..01240.."
    R "..01140...0110.."
    R "...000.....00..."
    R "................"
    R "......0000......"
    R ".00..0233400...."
    R "0240.01222440..."
    R "0110..0111140..."
    R ".00....00000...."
    R "...........000.."
    R "..000.....02330."
    R ".02340....01240."
    R "..0110.....000.."
.p2align 2
p_coal:    PAL 0x5d5e60, 0x232426, 0x35373a, 0x55585c
p_iron:    PAL 0x66625f, 0xa5785c, 0xd3a384, 0xf0cdb2
p_gold:    PAL 0x68624f, 0xc98f16, 0xf6cc34, 0xfff29a
p_diam:    PAL 0x55706f, 0x1fa3a0, 0x4fe0d8, 0xd2fffa
p_reds:    PAL 0x664b4b, 0x920b0b, 0xdd1a14, 0xff7a68
p_lapis:   PAL 0x4d5468, 0x173b9c, 0x2b5bd0, 0x7b9ff2
p_copp:    PAL 0x635d58, 0xa84f2d, 0xdb7646, 0xf6a274, 0x46a383

a_ice:
    R "............3..."
    R "...........3...."
    R "..........3....."
    R "...3.....2......"
    R "..3............."
    R ".3..........2..."
    R "2..........3...."
    R "..........3...3."
    R ".....3...2...3.."
    R "....3.......2..."
    R "...3............"
    R "..2.........3..."
    R ".......3...3...."
    R "......3...2....."
    R ".....2.........."
    R ".............3.."
a_glass:
    R "1222222222222221"
    R "2..............1"
    R "2.....3........1"
    R "2....3...3.....1"
    R "2...3...3......1"
    R "2..3...3.......1"
    R "2.3...3........1"
    R "2....3.........1"
    R "2..............1"
    R "2............3.1"
    R "2...........3..1"
    R "2..........3...1"
    R "2.........3..3.1"
    R "2...........3..1"
    R "2..............1"
    R "1111111111111110"
a_torch:
    R "................"
    R "................"
    R "................"
    R "................"
    R "................"
    R "................"
    R ".......45......."
    R ".......34......."
    R ".......21......."
    R ".......20......."
    R ".......21......."
    R ".......10......."
    R ".......21......."
    R ".......20......."
    R ".......11......."
    R ".......10......."
a_blades:
    R "................"
    R "................"
    R "................"
    R "...........3...."
    R "....3......3...."
    R "....3.....32..3."
    R ".3..32....2...3."
    R ".3...2.3..2..32."
    R ".23..2.3.32..2.."
    R "..2..2.2.2..32.3"
    R "3.2..2121..32..2"
    R "2.21.1121.121.12"
    R ".1.1.111..11..1."
    R ".111.0110.10.11."
    R "..10.010.110.10."
    R "...0..00..0..0.."
a_dandel:
    R "................"
    R "................"
    R "................"
    R "................"
    R "................"
    R "................"
    R ".......44......."
    R ".....445544....."
    R ".....455554....."
    R ".....344443....."
    R "......3333......"
    R ".......2........"
    R "....2..1..2....."
    R "....12.1.21....."
    R ".....1211......."
    R "......01........"
a_poppy:
    R "................"
    R "................"
    R "................"
    R "................"
    R ".....55.55......"
    R "....5445445....."
    R "....4446444....."
    R "....3466643....."
    R ".....34643......"
    R "......333......."
    R ".......1........"
    R ".......2........"
    R "....2..1..2....."
    R "....12.1.21....."
    R ".....1211......."
    R "......01........"
a_spines:
    R "...4............"
    R "4............4.."
    R "........4......."
    R "...............4"
    R "...4............"
    R "4............4.."
    R "........4......."
    R "...............4"
    R "...4............"
    R "4............4.."
    R "........4......."
    R "...............4"
    R "...4............"
    R "4............4.."
    R "........4......."
    R "...............4"
a_cactop:
    R "................"
    R ".00000000000000."
    R ".0............0."
    R ".0..4......4..0."
    R ".0............0."
    R ".0............0."
    R ".0....3333....0."
    R ".0....3..3....0."
    R ".0....3..3....0."
    R ".0....3333....0."
    R ".0............0."
    R ".0............0."
    R ".0..4......4..0."
    R ".0............0."
    R ".00000000000000."
    R "................"
a_crafttop:
    R "0111111111111110"
    R "1333303333033331"
    R "1322203222032221"
    R "1322203222032221"
    R "1322203222032221"
    R "1000000000000001"
    R "1333303333033331"
    R "1322203222032221"
    R "1322203222032221"
    R "1322203222032221"
    R "1000000000000001"
    R "1333303333033331"
    R "1322203222032221"
    R "1322203222032221"
    R "1322203222032221"
    R "0111111111111110"
a_craftside:
    R "1111111111111111"
    R "3333333333333333"
    R "0000000000000000"
    R "1..............1"
    R "1.4445......44.1"
    R "1.4555.....445.1"
    R "1..60.....445..1"
    R "1..60....445...1"
    R "1..60...445....1"
    R "1..60...55.....1"
    R "1..60..60......1"
    R "1..60.60.......1"
    R "1..60.0........1"
    R "1..............1"
    R "1..............1"
    R "0000000000000000"
a_craftfront:
    R "1111111111111111"
    R "3333333333333333"
    R "0000000000000000"
    R "1..............1"
    R "1.666..........1"
    R "1.6.6444444444.1"
    R "1.6.6455555554.1"
    R "1.666050505050.1"
    R "1..............1"
    R "1..............1"
    R "1.4445.........1"
    R "1.45566666666..1"
    R "1.45500000000..1"
    R "1..55..........1"
    R "1..............1"
    R "0000000000000000"
a_birch:
    R "................"
    R "..0011.........."
    R "...2........01.."
    R "................"
    R "1.......2......0"
    R ".....2.00012...."
    R "................"
    R "...........2...."
    R ".110............"
    R "...2......1100.."
    R "...........2...."
    R ".....2.........."
    R "....0001........"
    R ".............110"
    R "1..............2"
    R "........201....."
a_shelf:
    R "2222222222222222"
    R "1111011111101111"
    R "dddddddddddddddd"
    R "34ddd56778ddd346"
    R "34bbc567789ad346"
    R "e4bbce677e9ad3e6"
    R "34eee56eee9ad346"
    R "34bbc567789ad346"
    R "2222222222222222"
    R "1110111111111011"
    R "dddddddddddddddd"
    R "ddd9a34ddd556ddd"
    R "7789a34bcd55678d"
    R "e789a34ecd5ee78d"
    R "7789ae4bcd55678d"
    R "7789a34bcd55678d"
a_stem:
    R "0......0......0."
    R ".0.....0.....0.."
    R "..0....0....0..."
    R "...0...0...0...."
    R "....0..0..0....."
    R ".....0000......."
    R ".....13320......"
    R "00000132210.0000"
    R ".....0122100...."
    R ".....0111100...."
    R "....0.0000......"
    R "...0...0..0....."
    R "..0....0...0...."
    R ".0.....0....0..."
    R "0......0.....0.."
    R ".......0......0."
a_carve:
    R "................"
    R "................"
    R "................"
    R "...1........1..."
    R "..100......001.."
    R ".10000....00001."
    R ".00000....00000."
    R ".22222....22222."
    R ".......10......."
    R ".......22......."
    R ".00..........00."
    R ".000.00..00.000."
    R ".00000000000000."
    R "..200000000002.."
    R "...2200220022..."
    R ".....22..22....."
a_crack:
    R ".6.......5....9."
    R "..6......5...9.."
    R "..65...44....8.."
    R "....5.4.....8..."
    R "9....53...77...."
    R ".99..3.2.7....88"
    R "...8.3..2...66.."
    R "....81.1.266...."
    R "55...100.2...9.."
    R "..544..01.3...9."
    R ".....2..1..33..9"
    R "7...2....2...44."
    R ".77.3....2..8..5"
    R "...73...6.3..8.."
    R "..9.4..6..3...8."
    R ".9...46...5....."
a_pigface:
    R "22............22"
    R "2..............2"
    R "................"
    R "................"
    R "................"
    R "................"
    R ".0055......5500."
    R ".0055......5500."
    R "................"
    R "....44444444...."
    R "....43333334...."
    R "....41133114...."
    R "....41133114...."
    R "....33333333...."
    R "................"
    R "................"
a_sheepface:
    R "8787878878787878"
    R "7878788787878787"
    R "8787667867766878"
    R "78667..67..67787"
    R "76............67"
    R "87............78"
    R "7.0011....1100.7"
    R "8.0011....1100.8"
    R "7..............7"
    R "8..............8"
    R "65.....22.....56"
    R ".....233332....."
    R ".....243342....."
    R "......2442......"
    R "................"
    R "5..............5"
a_sun:
    R "................"
    R "................"
    R "..444444444444.."
    R "..400000000004.."
    R "..401111111104.."
    R "..401222222104.."
    R "..401233332104.."
    R "..401233332104.."
    R "..401233332104.."
    R "..401233332104.."
    R "..401222222104.."
    R "..401111111104.."
    R "..400000000004.."
    R "..444444444444.."
    R "................"
    R "................"
a_moon:
    R "................"
    R "................"
    R "................"
    R "...4444444444..."
    R "...4233333324..."
    R "...4331133334..."
    R "...4310123334..."
    R "...4311233134..."
    R "...4333332234..."
    R "...4333113324..."
    R "...4231012324..."
    R "...4223112214..."
    R "...4444444444..."
    R "................"
    R "................"
    R "................"
a_cloud:
    R "................"
    R "....2222........"
    R "..22222222......"
    R "..2222222222...."
    R "..1122222222...."
    R "....11222211...."
    R "......1111......"
    R "............222."
    R "22........222222"
    R "222......2222222"
    R "221......1222222"
    R "11........112222"
    R "............1111"
    R "................"
    R "................"
    R "................"
a_heart:
    R "................"
    R "...0000..0000..."
    R "..034330022220.."
    R ".03443322222210."
    R ".03433322222210."
    R ".03333222222210."
    R ".02332222222110."
    R "..022222222110.."
    R "...0222222110..."
    R "....02222110...."
    R ".....022110....."
    R "......0110......"
    R ".......00......."
    R "................"
    R "................"
    R "................"
.p2align 3

; ---------------------------------------------------------------- tiles
; Stone with gems. The gem colors include the shadow around them.
.macro ORE n, art, pal
t\n: COPY T_STONE
    PAT \art, \pal
    DONE
.endm
.macro WOOL n, pal
t\n: FIELD
    OCT 41, 1, 1, 6
    OCT 42, 2, 2, 4
    OCT 43, 0, 0, 3
    RANK
    QUANT \pal, thr4
    DONE
.endm
.macro PLANKS
    BRICK p_plank, o_plank, 16, 4, 5, 0
    FIELD
    OCT 11, 2, 0, 6
    OCT 12, 3, 0, 5
    OCT 13, 0, 0, 1
    RANK
    SHADE 5
.endm
.macro BARK seed
    FIELD
    OCT \seed, 0, 2, 7
    OCT \seed+1, 1, 3, 4
    OCT \seed+2, 0, 0, 2
    RANK
.endm
.macro LOGTOP n, pal
t\n: SOFT 71
    RINGS \pal, r_log
    SHADE 2
    DONE
.endm
.macro BREAKING n, stage
t\n: CRACK \stage
    DONE
.endm

t0: SOFT 21                         ; stone
    QUANT p_stone, thr4
    DONE
t1: SOFT 31, 4, 5, 4                ; dirt
    QUANT p_dirt, thr4
    SPECK p_dirt2, 0, 3, 8
    SPECK p_dirt2, 1, 4, 5
    SPECK p_dirt2, 2, 5, 6
    DONE
t2: SOFT 51, 3, 5, 5                ; grass top
    QUANT p_grass, thr5
    DONE
t3: COPY T_DIRT                     ; grass side
    SOFT 51, 3, 5, 5
    FRINGE p_fringe, d_grass
    DONE
t4: CELLS p_cobble, c_cobble, 9, 7  ; cobblestone
    SOFT 61, 2, 5, 5
    SHADE 4
    DONE
t5: PLANKS
    DONE
t6: FIELD                           ; bedrock
    OCT 81, 1, 1, 7
    OCT 82, 2, 1, 5
    OCT 83, 0, 0, 2
    RANK
    QUANT p_bedrock, thr5
    DONE
t7: FIELD                           ; water
    OCT 91, 3, 1, 6
    OCT 92, 2, 0, 5
    OCT 93, 1, 1, 2
    RANK
    QUANT p_water, thr4
    DONE
t8: SOFT 101, 3, 4, 6               ; sand
    QUANT p_sand, thr4
    DONE
t9: CELLS p_gravel, c_gravel, 15, 5 ; gravel
    SOFT 111, 2, 5, 5
    SHADE 4
    DONE
t10: BARK 121                       ; oak log
    QUANT p_oakbark, thr4
    DONE
    LOGTOP 11, p_oakring
t12: FIELD                          ; oak leaves
    OCT 133, 1, 1, 4
    OCT 134, 0, 0, 6
    OCT 135, 1, 0, 3
    RANK
    QUANT p_leaf0, thr_leaf
    DONE
t13: PAT a_glass, p_glass
    DONE
    ORE 14, a_coal, p_coal
    ORE 15, a_iron, p_iron
    ORE 16, a_gold, p_gold
    ORE 17, a_diamond, p_diam
    ORE 18, a_redst, p_reds
    ORE 19, a_lapis, p_lapis
t20: LINES p_sandst, s_sandst, 1    ; sandstone side
    FIELD
    OCT 141, 2, 0, 6
    OCT 142, 1, 0, 4
    OCT 143, 0, 0, 2
    RANK
    SHADE 4
    DONE
t21: SOFT 151, 4, 4, 4              ; sandstone top
    QUANT p_sandst+4, thr4
    DONE
t22: SOFT 155, 5, 4, 3              ; sandstone bottom
    QUANT p_sandst, thr5
    DONE
t23: SOFT 161, 6, 4, 2              ; snow
    QUANT p_snow, thr4
    DONE
t24: FIELD                          ; ice
    OCT 171, 2, 2, 6
    OCT 172, 1, 1, 3
    RANK
    QUANT p_ice, thr3
    PAT a_ice, p_ice
    DONE
t25: SOFT 181, 7, 4, 1              ; clay
    QUANT p_clay, thr4
    DONE
t26: FIELD                          ; deepslate side
    OCT 191, 2, 0, 7
    OCT 192, 1, 1, 4
    OCT 193, 0, 0, 2
    RANK
    QUANT p_deeps, thr4
    DONE
t27: SOFT 195, 5, 5, 3              ; deepslate top
    QUANT p_deeps, thr4
    DONE
t28: FIELD                          ; lava
    OCT 206, 2, 1, 7
    OCT 208, 1, 1, 5
    OCT 203, 0, 0, 1
    RANK
    QUANT p_lava, thr6
    DONE
t29: BRICK p_brick, o_brick, 8, 4, 9, 2
    SOFT 211, 3, 5, 4
    SHADE 3
    DONE
t30: BRICK p_sbrick, o_sbrick, 16, 8, 10, 3
    SOFT 221
    SHADE 4
    DONE
t31: PAT a_torch, p_torch
    DONE
t32: PAT a_blades, p_blade
    DONE
t33: PAT a_dandel, p_dandel
    DONE
t34: PAT a_poppy, p_poppy
    DONE
t35: LINES p_cactus, s_cactus, 0
    BARK 231
    SHADE 3
    PAT a_spines, p_cactus
    DONE
t36: SOFT 235
    QUANT p_cactop+4, thr3, 1, 1, 14, 14
    PAT a_cactop, p_cactop
    DONE
t37: SOFT 236
    QUANT p_cacbot+4, thr3, 1, 1, 14, 14
    PAT a_cactop, p_cacbot
    DONE
t38: PLANKS                         ; slab side: the lower half gets a cut edge
    BOX p_plank, 6, 0, 8, 16, 1
    BOX p_plank, 6, 0, 0, 16, 1
    DONE
t39: CELLS p_glow, c_glow, 11, 5
    SOFT 241, 2, 5, 5
    SHADE 6
    DONE
t40: PAT a_crafttop, p_craft
    SOFT 251, 2, 2, 5
    SHADE 4
    DONE
t41: PLANKS
    MUL 116, 0, 0, 16, 16
    PAT a_craftside, p_craft
    DONE
t42: PLANKS
    MUL 116, 0, 0, 16, 16
    PAT a_craftfront, p_craft
    DONE
    WOOL 43, p_wwool
    WOOL 44, p_rwool
    WOOL 45, p_bwool
    WOOL 46, p_gwool
    WOOL 47, p_ywool
t48: FIELD                          ; birch log
    OCT 15, 1, 2, 5
    OCT 16, 2, 0, 5
    OCT 17, 0, 0, 2
    RANK
    QUANT p_birch, thr4
    PAT a_birch, p_birchm
    DONE
    LOGTOP 49, p_birring
t50: FIELD                          ; birch leaves
    OCT 25, 1, 1, 4
    OCT 26, 0, 0, 7
    RANK
    QUANT p_leaf0, thr_leaf
    DONE
t51: BARK 127                       ; spruce log
    QUANT p_sprbark, thr4
    DONE
    LOGTOP 52, p_sprring
t53: FIELD                          ; spruce leaves
    OCT 35, 0, 1, 7
    OCT 36, 1, 2, 4
    RANK
    QUANT p_leaf0, thr_leaf
    DONE
t54: COPY T_DIRT                    ; snowy grass side
    SOFT 161, 6, 4, 2
    FRINGE p_snowf, d_snow
    DONE
t55: FIELD                          ; obsidian
    OCT 45, 2, 2, 6
    OCT 46, 1, 1, 6
    OCT 47, 0, 0, 3
    RANK
    QUANT p_obsid, thr5
    DONE
t56: PAT a_shelf, p_shelf
    DONE
    ORE 57, a_copper, p_copp
t58: LINES p_pump, s_pump, 0
    BARK 55
    SHADE 4
    DONE
t59: SOFT 65
    QUANT p_pump+4, thr4
    PAT a_stem, p_stem
    DONE
t60: COPY T_PUMPKIN_SIDE
    PAT a_carve, p_carve
    DONE
    BREAKING 61, 0
    BREAKING 62, 1
    BREAKING 63, 2
    BREAKING 64, 3
    BREAKING 65, 4
    BREAKING 66, 5
    BREAKING 67, 6
    BREAKING 68, 7
    BREAKING 69, 8
    BREAKING 70, 9
t71: SOFT 75                        ; pig
    QUANT p_pig, thr4
    DONE
t72: COPY T_PIG_SKIN
    PAT a_pigface, p_pigf
    DONE
t73: FIELD                          ; sheep fleece
    OCT 85, 1, 1, 7
    OCT 86, 0, 0, 3
    RANK
    QUANT p_fleece, thr4
    DONE
t74: SOFT 95
    QUANT p_face, thr3
    PAT a_sheepface, p_sheepf
    DONE
t75: BARK 105                       ; hoof
    QUANT p_hoof, thr4
    BOX p_hoof, 0, 7, 8, 2, 8
    DONE
t76: PAT a_sun, p_sun
    DONE
t77: PAT a_moon, p_moon
    DONE
t78: PAT a_cloud, p_cloud
    DONE
t79: PAT a_heart, p_heart, 0, 0, 1
    DONE
t80: PAT a_heart, p_heart0, 0, 0, 1
    DONE

; Leaves: the lowest ranks are holes
.p2align 2
p_leaf0: PALA 0, 0
    PAL 0x5c5c5c, 0x787878, 0x929292, 0xadadad, 0xcacaca

.p2align 3
tiles:
.irp n, 0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31,32,33,34,35,36,37,38,39,40
    .quad t\n
.endr
.irp n, 41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,64,65,66,67,68,69,70,71,72,73,74,75,76,77,78,79,80
    .quad t\n
.endr
.if . - tiles != NUM_TILES*8
.error "tile table does not have NUM_TILES entries"
.endif
