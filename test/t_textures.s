; Textures and font. Besides the checks this writes pictures to look at:
;   build/t_textures/sheet.bmp   all tiles, 10 per row at 1x, then the font image
;   build/t_textures/tiled.bmp   each tile 2x2 and three times as large, with sample biome tints
; Transparent parts show a blue checkerboard.
;   tools/t.sh textures font
.include "test.inc"
.zerofill __DATA,__bss,tiles_a,NUM_TILES*1024,4
.zerofill __DATA,__bss,tiles_b,NUM_TILES*1024,4
.zerofill __DATA,__bss,font,128*48,4
.set TW, 1000                       ; tiled.bmp: 100 pixel cells, 10 by 9
.set TH, 900
.zerofill __DATA,__bss,pixels,54+TW*TH*4,4

.section __TEXT,__const
; What each tile must look like: o opaque, c cutout (alpha 0 and 255, nothing else),
; x sprite with soft edges (alpha 0 and something above), t translucent everywhere
kinds:
    .ascii "oooooootoo"             ; 0 stone .. 7 water
    .ascii "oocc" , "oooooo"        ; 10 log, 12 leaves, 13 glass, 14 ores
    .ascii "ooootooooo", "o"        ; 20 sandstone, 24 ice, 30 stone bricks
    .ascii "ccccccc", "oo"          ; 31 torch, plants, cactus, 38 slab
    .ascii "oooooooooo", "coocooooooo" ; 40, 50 birch leaves, 53 spruce leaves
    .ascii "xxxxxxxxxx", "ooooo"    ; 61 cracks, 71 mobs
    .ascii "xxccx"                  ; 76 sun, moon, cloud, hearts
kinds_end:
; Tiles the shader tints, with a sample tint for the picture
.p2align 2
tints:
    .long T_GRASS_TOP, 0x91bd59, T_SHORT_GRASS, 0x91bd59, T_OAK_LEAVES, 0x77ab2f
    .long T_BIRCH_LEAVES, 0x80a755, T_SPRUCE_LEAVES, 0x619961, T_WATER, 0x3f76e4, -1, 0

; write_bmp(path, w1 width, w2 height): pixels+54 as a 32-bit top-down BMP
FN _write_bmp
    ENTER
    ADR x9, pixels
    mul w10, w1, w2
    lsl w10, w10, #2
    mov w11, #0x4d42                ; "BM"
    strh w11, [x9]
    add w11, w10, #54
    stur w11, [x9, #2]
    mov w12, #54
    stur w12, [x9, #10]
    mov w12, #40
    stur w12, [x9, #14]
    stur w1, [x9, #18]
    neg w2, w2
    stur w2, [x9, #22]
    MOV32 w12, 0x200001             ; 1 plane, 32 bits
    stur w12, [x9, #26]
    stur w10, [x9, #34]
    mov x1, x9
    mov w2, w11
    bl _rt_write_file
    cmp w0, #0
    cset x0, eq
    CHECK "write picture", #0
    LEAVE

; blend(w0 RGBA, w1 x, w2 y, w3 tint 0xRRGGBB) -> BGRA over the checkerboard. Keeps x3-x8.
_blend:
    eor w9, w1, w2
    mov w10, #0x50
    mov w11, #0x68
    tst w9, #8
    csel w9, w10, w11, eq           ; backdrop red and green; blue is brighter
    add w10, w9, #0x30
    lsr w11, w0, #24
    mov w12, #255
    sub w12, w12, w11
    mov w17, #0xff000000
.macro CHAN from, back, to
    ubfx w13, w0, #\from, #8
    ubfx w14, w3, #\to, #8
    mul w13, w13, w14
    udiv w13, w13, w15
    mul w13, w13, w11
    madd w13, w12, \back, w13
    udiv w13, w13, w15
    orr w17, w17, w13, lsl #\to
.endm
    mov w15, #255
    CHAN 0, w9, 16
    CHAN 8, w9, 8
    CHAN 16, w10, 0
    mov w0, w17
    ret

; 1x sheet, 160 wide: 9 rows of tiles, then the 128x48 font
FN _draw_sheet
    ENTER
    ADR x19, pixels
    add x19, x19, #54
    ADR x20, tiles_a
    ADR x21, font
    mov w22, #0                     ; y
1:  mov w23, #0                     ; x
2:  mov w0, #0
    cmp w22, #144
    b.hs 3f
    lsr w9, w22, #4
    mov w10, #10
    lsr w11, w23, #4
    madd w9, w9, w10, w11           ; tile number
    cmp w9, #NUM_TILES
    b.hs 4f
    and w10, w22, #15
    and w11, w23, #15
    add w10, w11, w10, lsl #4
    add w10, w10, w9, lsl #8
    ldr w0, [x20, w10, uxtw #2]
    b 4f
3:  mov w0, #0xff000000
    cmp w23, #128
    b.hs 4f
    sub w9, w22, #144
    add w9, w23, w9, lsl #7
    ldrb w9, [x21, w9, uxtw]
    orr w0, w0, w9
    orr w0, w0, w9, lsl #8
    orr w0, w0, w9, lsl #16
4:  mov w1, w23
    mov w2, w22
    mov w3, #0xffffff
    bl _blend
    str w0, [x19], #4
    add w23, w23, #1
    cmp w23, #160
    b.ne 2b
    add w22, w22, #1
    cmp w22, #192
    b.ne 1b
    CSTR x0, "build/t_textures/sheet.bmp"
    mov w1, #160
    mov w2, #192
    bl _write_bmp
    LEAVE

; Each tile repeated 2x2 at 3x, so that seams show
FN _draw_tiled
    ENTER
    ADR x19, pixels
    add x19, x19, #54
    ADR x20, tiles_a
    mov w22, #0                     ; y
1:  mov w23, #0                     ; x
2:  mov w10, #100
    udiv w11, w22, w10              ; cell and position in it
    msub w12, w11, w10, w22
    udiv w13, w23, w10
    msub w14, w13, w10, w23
    mov w9, #10
    madd w9, w11, w9, w13
    mov w0, #0
    mov w3, #0xffffff
    cmp w9, #NUM_TILES
    b.hs 4f
    cmp w12, #96
    b.hs 4f
    cmp w14, #96
    b.hs 4f
    mov w10, #3
    udiv w12, w12, w10
    udiv w14, w14, w10
    and w12, w12, #15
    and w14, w14, #15
    add w12, w14, w12, lsl #4
    add w12, w12, w9, lsl #8
    ldr w0, [x20, w12, uxtw #2]
    ADR x10, tints
3:  ldp w11, w12, [x10], #8
    tbnz w11, #31, 4f
    cmp w11, w9
    b.ne 3b
    mov w3, w12
4:  mov w1, w23
    mov w2, w22
    bl _blend
    str w0, [x19], #4
    add w23, w23, #1
    cmp w23, #TW
    b.ne 2b
    add w22, w22, #1
    cmp w22, #TH
    b.ne 1b
    CSTR x0, "build/t_textures/tiled.bmp"
    mov w1, #TW
    mov w2, #TH
    bl _write_bmp
    LEAVE

FN _main
    ENTER 16
    ADR x0, tiles_a
    CKCALL _tex_build
    ADR x0, tiles_b                 ; the second target starts dirty: nothing may be left over
    mov w1, #0xa5
    MOV32 w2, NUM_TILES*1024
    bl _memset
    ADR x0, tiles_b
    CKCALL _tex_build
    ADR x0, tiles_a
    ADR x1, tiles_b
    MOV32 w2, NUM_TILES*1024
    bl _memcmp
    cmp w0, #0
    cset x0, eq
    CHECK "two builds are identical", #0

    ADR x9, kinds
    ADR x10, kinds_end
    sub x10, x10, x9
    cmp x10, #NUM_TILES
    cset x0, eq
    CHECK "kinds table length", x10

    ; Alpha per tile: count 0, 255 and the rest. Also count distinct neighbours, so no tile is blank.
    ADR x19, tiles_a
    ADR x20, kinds
    mov x21, #0
1:  mov w22, #0                     ; alpha 0
    mov w23, #0                     ; alpha 255
    mov w24, #0                     ; other
    mov w25, #0                     ; changes from pixel to pixel
    mov w26, #0
    mov w9, #0
2:  ldr w10, [x19], #4
    cmp w10, w26
    cinc w25, w25, ne
    mov w26, w10
    lsr w10, w10, #24
    cmp w10, #0
    cinc w22, w22, eq
    cmp w10, #255
    cinc w23, w23, eq
    add w9, w9, #1
    cmp w9, #256
    b.ne 2b
    sub w24, w9, w22
    sub w24, w24, w23
    cmp w25, #5
    cset x0, hs
    CHECK "tile has a picture", x21
    ldrb w9, [x20, x21]
    cmp w9, #'o'
    b.ne 3f
    cmp w23, #256
    cset x0, eq
    CHECK "opaque tile has full alpha", x21
    b 6f
3:  cmp w9, #'c'
    b.ne 4f
    cmp w22, #0
    ccmp w23, #0, #4, ne
    ccmp w24, #0, #0, ne
    cset x0, eq
    CHECK "cutout tile has alpha 0 and 255 only", x21
    b 6f
4:  cmp w9, #'x'
    b.ne 5f
    sub w9, w22, #1                 ; 1..255 of 256
    cmp w9, #255
    cset x0, lo
    CHECK "sprite is partly transparent", x21
    b 6f
5:  cmp w24, #256
    cset x0, eq
    CHECK "translucent tile is so everywhere", x21
6:  add x21, x21, #1
    cmp x21, #NUM_TILES
    b.ne 1b

    ; Water and ice alpha
    ADR x19, tiles_a
    mov x9, #T_WATER*1024+3
    ldrb w9, [x19, x9]
    cmp w9, #170
    cset x0, eq
    CHECK "water alpha", #0
    mov x9, #T_ICE*1024+3
    ldrb w9, [x19, x9]
    cmp w9, #200
    cset x0, eq
    CHECK "ice alpha", #0

    ; Tinted tiles are gray
    ADR x20, tints
1:  ldr w21, [x20], #8
    tbnz w21, #31, 3f
    add x9, x19, x21, lsl #10
    mov w10, #256
    mov w11, #0
2:  ldr w12, [x9], #4
    eor w13, w12, w12, lsr #8
    and w13, w13, #0xffff           ; r^g and g^b
    orr w11, w11, w13
    subs w10, w10, #1
    b.ne 2b
    cmp w11, #0
    cset x0, eq
    CHECK "tinted tile is gray", x21
    b 1b

    ; Each crack stage keeps the cracks of the one before and adds some
3:  mov x20, #T_BREAK_0
4:  add x9, x19, x20, lsl #10
    add x10, x9, #1024
    mov w11, #0                     ; lost, gained
    mov w12, #0
    mov w13, #256
5:  ldr w14, [x9], #4
    ldr w15, [x10], #4
    lsr w14, w14, #24
    lsr w15, w15, #24
    cmp w14, #0
    ccmp w15, #0, #0, ne            ; visible before, gone now
    cinc w11, w11, eq
    cmp w15, #0
    ccmp w14, #0, #0, ne
    cinc w12, w12, eq
    subs w13, w13, #1
    b.ne 5b
    cmp w11, #0
    ccmp w12, #0, #4, eq
    cset x0, ne
    CHECK "crack stage grows", x20
    add x20, x20, #1
    cmp x20, #T_BREAK_9
    b.ne 4b

    ; Font: image agrees with the bits, all printable characters have ink, widths by hand
    ADR x0, font
    CKCALL _font_build
    ADR x19, font
    ADR x20, _font_bits
    mov x21, #0                     ; glyph*64 + row*8 + column
1:  lsr x9, x21, #3
    ldrb w9, [x20, x9]
    and w10, w21, #7
    mov w11, #7
    sub w11, w11, w10
    lsr w9, w9, w11
    and w9, w9, #1
    ubfx w12, w21, #6, #4           ; glyph column
    add w10, w10, w12, lsl #3
    lsr w12, w21, #10               ; glyph row
    ubfx w13, w21, #3, #3
    add w12, w13, w12, lsl #3
    add w10, w10, w12, lsl #7
    ldrb w10, [x19, w10, uxtw]
    neg w9, w9
    and w9, w9, #255
    cmp w9, w10
    cset x0, eq
    CHECK "font image", x21
    add x21, x21, #1
    lsr x9, x21, #6
    cmp x9, #96
    b.ne 1b
    mov x21, #33
2:  sub x9, x21, #32
    ldr x9, [x20, x9, lsl #3]
    cmp x9, #0
    cset x0, ne
    CHECK "glyph has ink", x21
    add x21, x21, #1
    cmp x21, #128
    b.ne 2b
.macro WIDTH ch, w
    mov w0, #\ch
    CKCALL _font_width
    cmp w0, #\w
    cset x0, eq
    CHECK "font width", #\ch
.endm
    WIDTH 32, 4
    WIDTH 33, 2                     ; !
    WIDTH 64, 7                     ; @
    WIDTH 65, 6                     ; A
    WIDTH 73, 4                     ; I
    WIDTH 105, 2                    ; i
    WIDTH 127, 6
    WIDTH 0, 4
    WIDTH 31, 4
    WIDTH 128, 4
    WIDTH 255, 4

    bl _draw_sheet
    bl _draw_tiled
    CSTR x0, "textures"
    bl _t_done
    LEAVE
