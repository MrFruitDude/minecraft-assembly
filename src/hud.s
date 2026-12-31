; HUD: crosshair, hotbar, hearts, item name, F3 text and the block picker, as one list of quads.
;
; What the shader must do with an HV vertex
;   x,y     drawable pixels from the top left, y down. No depth, no culling, draw in buffer order.
;   order   top-left, bottom-left, bottom-right, top-right: indices 0,1,2, 0,2,3. Every quad is a
;           parallelogram, so u,v interpolate linearly without a seam. The icons are skewed quads.
;   layer   tile id 0..NUM_TILES-1: u,v are 0..16 texels of that tile, uv/16 is the normalized
;           coordinate. Output texel * color. Sample nearest and mip level 0.
;           HL_FONT: u,v are texels of the 128x48 font image, uv/(128,48). Nearest. Output the
;           color with its alpha multiplied by the font texel.
;           HL_SOLID: output the color. u,v are 0.
;   color   RGBA8, R in the lowest byte, straight (not premultiplied) alpha.
;           Blend src*a + dst*(1-a). Colors are meant for direct display, like the tiles.
; FP_HUD points into one static buffer that the next _hud_build overwrites: _gfx_frame has to copy it.
; FP_HUDQUADS is written as 64 bits.
;
; Field types the contract leaves open. HS_MX, HS_MY, HS_FPS, HS_NAMETIMER and PL_HEALTH may be i32 or
; f32: `num` tells them apart by their bits. HS_OPEN, HS_DEBUG, HS_HITID, HS_LIGHT, HS_BIOME, HS_HOVER,
; PL_SLOT, PL_MODE are i32, HS_STATS is the u32[4] of _stream_stats, HS_SEED an i64. PL_HOTBAR and
; HS_HITID are block states, HS_HOVER is an OB_* id: the picker still offers the 50 blocks of the first
; version, and only those have icons.
;
; Look: dark slate panels, and one warm torchlight yellow for whatever is selected or hovered.
; Sizes are in GUI pixels (S drawable pixels, S = 1..4) unless a comment says px.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"

.set MAX_QUADS, 4096
.zerofill __DATA,__bss,hud_verts,MAX_QUADS*4*HV_SIZE,4

.data
.p2align 2
.globl _hud_max_quads
_hud_max_quads: .long MAX_QUADS     ; quads used at most. Tests lower it, larger values are clamped.

; Colors, written 0xAABBGGRR
.set C_WHITE,   0xffffffff
.set C_OUTLINE, 0xe6100d0c          ; near-black edge
.set C_BAR,     0xc8453d38          ; hotbar body, terrain shows through a little
.set C_PANEL,   0xf43a332f          ; picker body
.set C_WELL,    0xa0191614          ; sunken slot
.set C_LIP,     0x38ffffff          ; light on the lower edge of a slot
.set C_TORCH,   0xff57c4ff          ; selection, #FFC457
.set C_TORCHHI, 0xffc2ecff          ; its top edge, #FFECC2
.set C_HOVER,   0x5057c4ff
.set C_DIM,     0x99100c0a
.set C_LINE,    0x90141110          ; behind F3 text
.set C_QUIET,   0xffbdb6b0          ; prompt text
.set C_CROSS,   0xe6ffffff
.set C_CROSSBG, 0x99000000

; Layout
.set BAR_W, 182
.set BAR_H, 22
.set BAR_UP, 24                     ; bar top above the lower screen edge
.set CELL, 20
.set COLS, 9
.set ROWS, (NUM_OLD-1+COLS-1)/COLS
.set PK_PAD, 7
.set PK_HEAD, 14                    ; header line with the block name
.set PK_H, PK_PAD+PK_HEAD+ROWS*CELL+PK_PAD
.set LINE_H, 10

.section __TEXT,__const
.p2align 2
; Per tint the vertex color for the top (1.0), left (0.8) and right (0.6) face
.macro TINTROW r, g, b
    .long 0xff000000 | (\b << 16) | (\g << 8) | \r
    .long 0xff000000 | ((\b*4/5) << 16) | ((\g*4/5) << 8) | (\r*4/5)
    .long 0xff000000 | ((\b*3/5) << 16) | ((\g*3/5) << 8) | (\r*3/5)
.endm
tints:                              ; the same colors as the terrain shader, so an icon matches its block
    TINTROW 0xff, 0xff, 0xff        ; none
    TINTROW 0x91, 0xbd, 0x59        ; grass
    TINTROW 0x77, 0xab, 0x2f        ; foliage (oak)
    TINTROW 0x3f, 0x76, 0xe4        ; water
    TINTROW 0x80, 0xa7, 0x55        ; birch
    TINTROW 0x61, 0x99, 0x61        ; spruce

.section __DATA,__const
.p2align 3
biomes: .quad n_ocean, n_beach, n_plains, n_forest, n_birch, n_taiga, n_desert, n_snowy, n_mount, n_swamp
.set NUM_BIOMES, 10
facings: .quad n_south, n_west, n_north, n_east
.section __TEXT,__cstring,cstring_literals
n_ocean:  .asciz "Ocean"
n_beach:  .asciz "Beach"
n_plains: .asciz "Plains"
n_forest: .asciz "Forest"
n_birch:  .asciz "Birch Forest"
n_taiga:  .asciz "Taiga"
n_desert: .asciz "Desert"
n_snowy:  .asciz "Snowy Plains"
n_mount:  .asciz "Mountains"
n_swamp:  .asciz "Swamp"
n_unknown: .asciz "unknown"
n_south:  .asciz "south (+Z)"
n_west:   .asciz "west (-X)"
n_north:  .asciz "north (-Z)"
n_east:   .asciz "east (+X)"
.text

; Registers shared by every function below, set up by _hud_build:
;   x19 FP, x20 PL, x21 HS, w22 S, w23 width px, w24 height px, x25 next vertex, x26 buffer end
; The drawing helpers quad, boxq, rect and frame keep all x registers except w5, w6, w9 and lr.

; d = n GUI pixels
.macro GS d, n
    mov w9, #\n
    mul \d, w9, w22
.endm
; d = base + n GUI pixels
.macro GA d, base, n
    mov w9, #\n
    madd \d, w9, w22, \base
.endm

; quad: one parallelogram. s0,s1 top left, s2,s3 bottom left, s4,s5 top right (px), s16,s17 u,v at the
; top left, s18,s19 at the bottom right, w5 color, w6 layer. Drops the quad when the buffer is full.
; Clobbers v6, v7. The only code that writes vertices.
.p2align 2
quad:
    cmp x25, x26
    b.hs 1f
    fsub s6, s2, s0                 ; bottom right = bottom left + top right - top left
    fadd s6, s6, s4
    fsub s7, s3, s1
    fadd s7, s7, s5
    stp s0, s1, [x25, #HV_X]
    stp s16, s17, [x25, #HV_U]
    stp w5, w6, [x25, #HV_COLOR]
    stp s2, s3, [x25, #HV_SIZE+HV_X]
    stp s16, s19, [x25, #HV_SIZE+HV_U]
    stp w5, w6, [x25, #HV_SIZE+HV_COLOR]
    stp s6, s7, [x25, #2*HV_SIZE+HV_X]
    stp s18, s19, [x25, #2*HV_SIZE+HV_U]
    stp w5, w6, [x25, #2*HV_SIZE+HV_COLOR]
    stp s4, s5, [x25, #3*HV_SIZE+HV_X]
    stp s18, s17, [x25, #3*HV_SIZE+HV_U]
    stp w5, w6, [x25, #3*HV_SIZE+HV_COLOR]
    add x25, x25, #4*HV_SIZE
1:  ret

; boxq: upright quad. w0 x, w1 y, w2 width, w3 height (px), rest as for quad.
boxq:
    scvtf s0, w0
    scvtf s1, w1
    fmov s2, s0
    add w9, w1, w3
    scvtf s3, w9
    add w9, w0, w2
    scvtf s4, w9
    fmov s5, s1
    b quad

; rect: plain rectangle. w0 x, w1 y, w2 width, w3 height (px), w4 color.
rect:
    movi d16, #0
    movi d17, #0
    movi d18, #0
    movi d19, #0
    mov w5, w4
    mov w6, #HL_SOLID
    b boxq

; frame: hollow rectangle that does not overlap itself. As rect, w7 = thickness (px).
frame:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp x2, x3, [sp, #32]
    mov w3, w7
    bl rect                         ; top
    ldr w3, [sp, #40]
    add w1, w1, w3
    sub w1, w1, w7
    mov w3, w7
    bl rect                         ; bottom
    ldp x0, x1, [sp, #16]
    ldr w3, [sp, #40]
    add w1, w1, w7
    sub w3, w3, w7, lsl #1
    mov w2, w7
    bl rect                         ; left
    ldr w2, [sp, #32]
    add w0, w0, w2
    sub w0, w0, w7
    mov w2, w7
    bl rect                         ; right
    ldp x0, x1, [sp, #16]
    ldp x2, x3, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; num: w0 = bits of an i32 or f32 -> s0. An i32 within +-8 million is a denormal or a NaN as a float.
num:
    mov w9, #0x800000
    add w10, w0, w9
    fmov s0, w0
    cmp w10, w9, lsl #1
    b.hs 1f
    scvtf s0, w0
1:  ret

; text_width: x0 string -> w0 width in GUI pixels, without the gap after the last glyph.
text_width:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x27, x28, [sp, #16]
    mov x27, x0
    mov w28, #0
1:  ldrb w0, [x27], #1
    cbz w0, 2f
    bl _font_width
    add w28, w28, w0
    b 1b
2:  subs w0, w28, #1
    csel w0, wzr, w0, mi
    ldp x27, x28, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; text: w0 x px, w1 y px, x2 string, w3 color. Each glyph over its shadow, one GUI pixel down and right.
text:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x27, [sp, #32]
    str x28, [sp, #48]
    mov x19, x2
    mov w20, w0
    mov w21, w1
    mov w27, w3
1:  ldrb w28, [x19], #1
    cbz w28, 4f
    sub w9, w28, #32
    cmp w9, #95
    mov w10, #'?'
    csel w28, w28, w10, lo
    cmp w28, #' '
    b.eq 3f
    sub w9, w28, #32                ; cell in the font image
    and w10, w9, #15
    lsr w11, w9, #4
    lsl w10, w10, #3
    lsl w11, w11, #3
    scvtf s16, w10
    scvtf s17, w11
    fmov s6, #8.0
    fadd s18, s16, s6
    fadd s19, s17, s6
    mov w6, #HL_FONT
    and w5, w27, #0xfcfcfcfc        ; shadow: a quarter of the color, same alpha
    lsr w5, w5, #2
    and w5, w5, #0x00ffffff
    and w9, w27, #0xff000000
    orr w5, w5, w9
    add w0, w20, w22
    add w1, w21, w22
    lsl w2, w22, #3
    mov w3, w2
    bl boxq
    mov w5, w27
    mov w0, w20
    mov w1, w21
    bl boxq
3:  mov w0, w28
    bl _font_width
    madd w20, w0, w22, w20
    b 1b
4:  ldp x19, x20, [sp, #16]
    ldp x21, x27, [sp, #32]
    ldr x28, [sp, #48]
    ldp x29, x30, [sp], #64
    ret

; block_name: x0 buffer of 64 bytes, w1 state -> x0. "minecraft:oak_planks" becomes "Oak Planks".
block_name:
    strb wzr, [x0]
    ADR x9, _st_count
    ldr w9, [x9]
    cmp w1, w9
    b.hs 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    STATEREC 9, 1, 10
    ldrh w9, [x9, #ST_BLOCK]
    str x9, [sp, #24]
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    ldr x9, [sp, #24]
    add x0, x0, x9, lsl #6          ; BK_SIZE
    ldr w0, [x0, #BK_NAME]
    bl _pack_str
    mov x9, x0
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    mov x10, x9                     ; start after the namespace, if there is one
1:  ldrb w11, [x10], #1
    cbz w11, 2f
    cmp w11, #':'
    b.ne 1b
    mov x9, x10
2:  mov x12, x0
    add x13, x0, #63
    mov w14, #1                     ; next letter starts a word
3:  ldrb w11, [x9], #1
    cbz w11, 5f
    cmp x12, x13
    b.hs 5f
    cmp w11, #'_'
    b.ne 4f
    mov w11, #' '
4:  sub w15, w11, #'a'
    cmp w15, #26
    ccmp w14, #0, #4, lo            ; lower case at a word start
    b.eq 6f
    sub w11, w11, #32
6:  strb w11, [x12], #1
    cmp w11, #' '
    cset w14, eq
    b 3b
5:  strb wzr, [x12]
9:  ret

; icon: OB_* block w2 in the 16x16 box at w0 x, w1 y (px). Cubes, slabs and other boxes are three skewed
; quads as high as BP_HEIGHT, plants and torches the flat tile. Air and bad ids draw nothing.
icon:
    sub w9, w2, #1
    cmp w9, #NUM_OLD-1
    b.hs 9f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x10, _block_props
    mov w9, #BP_SIZE
    umaddl x10, w2, w9, x10
    ldrb w11, [x10, #BP_SHAPE]
    cbz w11, 8f
    ADR x12, tints
    ldrb w13, [x10, #BP_TINT]
    cmp w13, #TINT_SPRUCE
    csel w13, w13, wzr, ls
    add w9, w13, w13, lsl #1
    add x13, x12, w9, uxtw #2       ; x13 top colors, x12 side colors
    movi d16, #0
    movi d17, #0
    fmov s18, #16.0
    fmov s19, #16.0
    cmp w11, #SH_CROSS
    ccmp w11, #SH_TORCH, #4, ne
    b.ne 1f
    ldr w5, [x13]
    ldrb w6, [x10, #BP_TEX+FACE_NORTH]
    lsl w2, w22, #4
    mov w3, w2
    bl boxq
    b 8f
1:  ldrb w9, [x10, #BP_TINT]        ; the sides of a grass block are drawn in color, only its top is grey
    cmp w9, #TINT_GRASS
    csel x12, x12, x13, eq
    ldrb w14, [x10, #BP_HEIGHT]     ; 1..16, anything else is a full cube
    sub w9, w14, #1
    cmp w9, #16
    mov w9, #16
    csel w14, w14, w9, lo
    ; Projection, seen from 30 degrees above: half width 7, half depth 3.5, full height 8.5.
    GS w2, 7                        ; half width px
    lsr w3, w2, #1                  ; half depth px
    GS w4, 17
    lsr w4, w4, #1                  ; full height px
    lsl w15, w22, #4                ; center the full cube in the box, lower blocks stand on its floor
    sub w15, w15, w4
    sub w15, w15, w3, lsl #1
    asr w15, w15, #1
    add w1, w1, w22, lsl #4
    sub w1, w1, w15                 ; front lower corner
    add w0, w0, w22, lsl #3         ; middle
    mul w4, w4, w14
    add w4, w4, #8
    lsr w4, w4, #4                  ; height of this block px
    sub w9, w1, w4
    scvtf s23, w9                   ; y of the top face's front corner
    sub w9, w9, w3
    scvtf s22, w9                   ; its left and right corners
    sub w9, w9, w3
    scvtf s21, w9                   ; its back corner
    scvtf s25, w0                   ; x: left, middle, right
    sub w9, w0, w2
    scvtf s24, w9
    add w9, w0, w2
    scvtf s26, w9
    scvtf s27, w4
    cmp w11, #SH_LIQUID             ; water is see-through: twice, or it sinks into the dark slot
    cset w11, eq
2:  movi d17, #0
    fmov s0, s24                    ; top: left, front, right, back
    fmov s1, s22
    fmov s2, s25
    fmov s3, s23
    fmov s4, s25
    fmov s5, s21
    ldr w5, [x13]
    ldrb w6, [x10, #BP_TEX+FACE_UP]
    bl quad
    mov w9, #16                     ; sides show the lower part of the tile
    sub w9, w9, w14
    scvtf s17, w9
    fmov s0, s24                    ; left
    fmov s1, s22
    fmov s2, s24
    fadd s3, s22, s27
    fmov s4, s25
    fmov s5, s23
    ldr w5, [x12, #4]
    ldrb w6, [x10, #BP_TEX+FACE_NORTH]
    bl quad
    fmov s0, s25                    ; right
    fmov s1, s23
    fmov s2, s25
    fadd s3, s23, s27
    fmov s4, s26
    fmov s5, s22
    ldr w5, [x12, #8]
    ldrb w6, [x10, #BP_TEX+FACE_EAST]
    bl quad
    subs w11, w11, #1
    b.eq 2b
8:  ldp x29, x30, [sp], #16
9:  ret

; well: sunken 18x18 slot at w0 x, w1 y (px). Keeps w0, w1.
well:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    GS w2, 18
    GS w3, 17
    MOV32 w4, C_WELL
    bl rect
    add w1, w1, w3
    mov w3, w22
    MOV32 w4, C_LIP
    bl rect
    ldr w1, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; crosshair: a 9x9 plus in the middle, with a thin dark edge so it shows on snow and sky.
crosshair:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x27, [sp, #16]
    sub w0, w23, w22
    sub w1, w24, w22
    asr w10, w0, #1                 ; upper left of the center pixel
    asr w11, w1, #1
    lsr w12, w22, #1                ; edge px, none at scale 1
    MOV32 w4, C_CROSSBG
    mov w27, #2
1:  sub w0, w10, w22, lsl #2        ; horizontal bar
    sub w0, w0, w12
    sub w1, w11, w12
    GS w2, 9
    add w2, w2, w12, lsl #1
    add w3, w22, w12, lsl #1
    bl rect
    add w13, w1, w3                 ; end of the bar
    sub w14, w1, w22, lsl #2        ; arms without the part the bar covers
    sub w0, w10, w12
    mov w2, w3
    mov w1, w14
    lsl w3, w22, #2
    bl rect
    mov w1, w13
    bl rect
    mov w12, #0
    MOV32 w4, C_CROSS
    subs w27, w27, #1
    b.ne 1b
    ldr x27, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; hotbar: nine slots at the bottom center.
hotbar:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x27, x28, [sp, #16]
    GS w2, BAR_W
    sub w0, w23, w2
    asr w0, w0, #1
    GS w1, BAR_UP
    sub w1, w24, w1
    stp w0, w1, [sp, #32]
    GS w3, BAR_H
    mov w7, w22
    MOV32 w4, C_OUTLINE
    bl frame
    add w0, w0, w22
    add w1, w1, w22
    sub w2, w2, w22, lsl #1
    sub w3, w3, w22, lsl #1
    MOV32 w4, C_BAR
    bl rect
    mov w27, #0
    ldp w0, w1, [sp, #32]
    add w28, w0, w22, lsl #1        ; x of the slot
1:  mov w0, w28
    ldr w1, [sp, #36]
    add w1, w1, w22, lsl #1
    bl well
    add x9, x20, #PL_HOTBAR
    ldrh w2, [x9, w27, uxtw #1]
    ADR x16, _st_count
    ldr w16, [x16]
    cmp w2, w16
    csel w2, w2, wzr, lo
    STFAST 16, 2, FS_OLD
    mov w2, w16
    add w0, w28, w22
    ldr w1, [sp, #36]
    GA w1, w1, 3
    bl icon
    GA w28, w28, CELL
    add w27, w27, #1
    cmp w27, #9
    b.ne 1b

    ; The selected slot gets a lit frame around its well that stands out over the bar. Last, because
    ; it covers the edge of the next slot.
    ldr w10, [x20, #PL_SLOT]
    cmp w10, #9
    b.hs 2f
    ldp w0, w1, [sp, #32]
    GS w9, CELL
    madd w0, w10, w9, w0
    sub w0, w0, w22
    sub w1, w1, w22
    GS w2, 24
    mov w3, w2
    mov w7, w22
    MOV32 w4, C_OUTLINE
    bl frame
    add w0, w0, w22
    add w1, w1, w22
    GS w2, 22
    mov w3, w2
    lsl w7, w22, #1
    MOV32 w4, C_TORCH
    bl frame
    mov w3, w22
    MOV32 w4, C_TORCHHI
    bl rect
2:  ldp x27, x28, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; hearts: ten over the left half of the bar, health 0..20. A heart is 16 texels at a whole number of
; pixels per texel, so it stays crisp at every scale. -> w0 y px of their top edge.
hearts:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x27, x28, [sp, #16]
    add w9, w22, #1
    lsr w9, w9, #1
    lsl w28, w9, #4                 ; size px
    GS w0, BAR_W
    sub w0, w23, w0
    asr w0, w0, #1
    GS w1, BAR_UP+2
    sub w1, w24, w1
    sub w1, w1, w28
    stp w0, w1, [sp, #32]
    ldr w0, [x20, #PL_HEALTH]
    bl num
    fcvtps w27, s0                  ; half hearts left, a started one counts
    ldp w0, w1, [sp, #32]
    mov w10, #10
1:  mov w2, w28
    mov w3, w28
    movi d16, #0
    movi d17, #0
    fmov s18, #16.0
    fmov s19, #16.0
    mov w5, #-1
    mov w6, #T_HEART_EMPTY
    bl boxq
    cmp w27, #1
    b.lt 3f
    b.gt 2f
    lsr w2, w28, #1                 ; left half only
    fmov s18, #8.0
2:  mov w6, #T_HEART
    bl boxq
3:  sub w27, w27, #2
    add w0, w0, w28
    subs w10, w10, #1
    b.ne 1b
    ldr w0, [sp, #36]
    ldp x27, x28, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; held_name: name of the selected block above w0 (y px), gone when HS_NAMETIMER reaches 0. It fades
; during the last second.
held_name:
    stp x29, x30, [sp, #-112]!
    mov x29, sp
    stp x27, x28, [sp, #16]
    str w0, [sp, #96]
    ldr w0, [x21, #HS_NAMETIMER]
    bl num
    mov w9, #255
    scvtf s1, w9
    fmul s0, s0, s1
    fcvtzs w28, s0
    cmp w28, w9
    csel w28, w28, w9, lt
    cmp w28, #4                     ; also when negative
    b.lt 9f
    ldr w9, [x20, #PL_SLOT]
    cmp w9, #9
    b.hs 9f
    add x10, x20, #PL_HOTBAR
    ldrh w1, [x10, w9, uxtw #1]
    cbz w1, 9f
    add x0, sp, #32
    bl block_name
    add x0, sp, #32
    bl text_width
    mul w2, w0, w22
    sub w0, w23, w2
    asr w27, w0, #1                 ; text x
    ldr w1, [sp, #96]
    GA w1, w1, -12                  ; text y
    str w1, [sp, #96]
    GA w0, w27, -3                  ; a dark plate that fades along: white text is lost on snow without it
    GA w1, w1, -2
    GA w2, w2, 6
    GS w3, 12
    lsr w9, w28, #1
    MOV32 w4, C_LINE & 0xffffff
    bfi w4, w9, #24, #8
    bl rect
    mov w0, w27
    ldr w1, [sp, #96]
    add x2, sp, #32
    mov w3, #0xffffff
    bfi w3, w28, #24, #8
    bl text
9:  ldp x27, x28, [sp, #16]
    ldp x29, x30, [sp], #112
    ret

; debug_line: x0 string on its own dark strip at y = w28 px, then w28 moves down one line.
debug_line:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl text_width
    add w9, w0, #4
    mul w2, w9, w22
    lsl w0, w22, #1
    mov w1, w28
    GS w3, LINE_H
    MOV32 w4, C_LINE
    bl rect
    lsl w0, w22, #2
    add w1, w28, w22
    ldr x2, [sp, #16]
    mov w3, #-1
    bl text
    GA w28, w28, LINE_H
    ldp x29, x30, [sp], #32
    ret

; Formats the arguments already stored at [sp] and draws the line. Buffer at sp+64, 128 bytes.
.macro LINE fmt
    add x0, sp, #64
    mov x1, #128
    CSTR x2, "\fmt"
    bl _snprintf
    add x0, sp, #64
    bl debug_line
.endm

; debug_text: the F3 block at the top left.
debug_text:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x27, x28, [sp, #16]
    sub sp, sp, #256
    lsl w28, w22, #1

    ldr w0, [x21, #HS_FPS]
    bl num
    fcvtns w9, s0
    str x9, [sp]
    LINE "Horizon in assembly, %d fps"

    ldp d0, d1, [x20, #PL_POS]
    ldr d2, [x20, #PL_POS+16]
    stp d0, d1, [sp]
    str d2, [sp, #16]
    LINE "XYZ: %.3f / %.3f / %.3f"

    ldr d0, [x20, #PL_POS]          ; floor and arithmetic shift, right for negative positions too
    ldr d1, [x20, #PL_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    asr w11, w9, #4
    asr w12, w10, #4
    and w9, w9, #15
    and w10, w10, #15
    stp x11, x12, [sp]
    stp x9, x10, [sp, #16]
    LINE "Chunk: %d %d, block %d %d inside"

    ldr s0, [x20, #PL_YAW]
    mov w9, #90
    scvtf s1, w9
    fdiv s2, s0, s1
    fmov s3, #0.5
    fadd s2, s2, s3
    fcvtms w9, s2
    and w9, w9, #3
    ADR x10, facings
    ldr x10, [x10, w9, uxtw #3]
    fadd s1, s1, s1                 ; yaw into -180..180
    fadd s2, s0, s1
    fadd s3, s1, s1
    fdiv s2, s2, s3
    frintm s2, s2
    fmul s2, s2, s3
    fsub s0, s0, s2
    fcvt d0, s0
    ldr s1, [x20, #PL_PITCH]
    fcvt d1, s1
    str x10, [sp]
    stp d0, d1, [sp, #8]
    LINE "Facing: %s, yaw %.1f, pitch %.1f"

    ldr w9, [x21, #HS_LIGHT]
    ubfx w10, w9, #4, #4
    and w9, w9, #15
    stp x10, x9, [sp]
    LINE "Light: %d sky, %d block"

    ldr w9, [x21, #HS_BIOME]
    ADR x10, biomes
    ADR x11, n_unknown
    cmp w9, #NUM_BIOMES
    b.hs 1f
    ldr x11, [x10, w9, uxtw #3]
1:  str x11, [sp]
    LINE "Biome: %s"

    ldr w1, [x21, #HS_HITID]        ; block under the crosshair, if any
    cbz w1, 2f
    ADR x9, _st_count
    ldr w9, [x9]
    cmp w1, w9
    b.hs 2f
    add x0, sp, #192
    bl block_name
    str x0, [sp]
    LINE "Looking at: %s"

2:  ldp w9, w10, [x21, #HS_STATS]
    stp x9, x10, [sp]
    LINE "Chunks: %u loaded, %u jobs waiting"
    ldp w9, w10, [x21, #HS_STATS+8]
    stp x9, x10, [sp]
    LINE "Drawn: %u sections, %u quads"

    ldr x9, [x21, #HS_SEED]
    str x9, [sp]
    LINE "Seed: %lld"
    add sp, sp, #256
    ldp x27, x28, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; picker_grid: -> w0 x, w1 y px of the first cell. Centered in the space above the hotbar.
picker_grid:
    GS w0, COLS*CELL
    sub w0, w23, w0
    asr w0, w0, #1
    GS w1, BAR_UP+PK_H
    sub w1, w24, w1
    asr w1, w1, #1
    GA w1, w1, PK_PAD+PK_HEAD
    ret

; picker_hover: -> w0 id of the cell under HS_MX, HS_MY, or -1.
picker_hover:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr w0, [x21, #HS_MX]
    bl num
    fcvtms w11, s0
    ldr w0, [x21, #HS_MY]
    bl num
    fcvtms w12, s0
    bl picker_grid
    subs w11, w11, w0
    b.lt 1f
    subs w12, w12, w1
    b.lt 1f
    GS w10, CELL
    udiv w11, w11, w10
    udiv w12, w12, w10
    cmp w11, #COLS
    b.hs 1f
    cmp w12, #ROWS
    b.hs 1f
    mov w9, #COLS
    madd w0, w12, w9, w11
    add w0, w0, #1                  ; air has no cell
    cmp w0, #NUM_OLD
    b.lo 2f
1:  mov w0, #-1
2:  ldp x29, x30, [sp], #32
    ret

; picker: panel with one cell per block. The header names the hovered block.
picker:
    stp x29, x30, [sp, #-128]!
    mov x29, sp
    stp x27, x28, [sp, #16]
    bl picker_grid
    stp w0, w1, [sp, #32]
    GA w0, w0, -PK_PAD
    GA w1, w1, -(PK_PAD+PK_HEAD)
    GS w2, COLS*CELL+2*PK_PAD
    GS w3, PK_H
    MOV32 w4, C_PANEL
    bl rect
    mov w7, w22
    MOV32 w4, C_OUTLINE
    bl frame
    add w0, w0, w22                 ; light on the upper edge
    add w1, w1, w22
    sub w2, w2, w22, lsl #1
    mov w3, w22
    MOV32 w4, C_LIP
    bl rect

    ldr w1, [x21, #HS_HOVER]
    tbnz w1, #31, 1f
    ADR x9, _old_state
    ldrh w1, [x9, w1, uxtw #1]
    add x0, sp, #48
    bl block_name
    mov w3, #-1
    b 2f
1:  sub sp, sp, #16
    ldr w9, [x20, #PL_SLOT]
    add w9, w9, #1
    str x9, [sp]
    add x0, sp, #16+48
    mov x1, #64
    CSTR x2, "Pick a block for slot %d"
    bl _snprintf
    add sp, sp, #16
    MOV32 w3, C_QUIET
2:  ldp w0, w1, [sp, #32]
    add w0, w0, w22
    GA w1, w1, -(PK_HEAD-2)
    add x2, sp, #48
    bl text

    mov w27, #0
3:  mov w9, #COLS
    udiv w10, w27, w9
    msub w11, w10, w9, w27
    GS w12, CELL
    ldp w0, w1, [sp, #32]
    madd w0, w11, w12, w0
    madd w1, w10, w12, w1
    add w0, w0, w22
    add w1, w1, w22
    bl well
    add w28, w27, #1
    ldr w9, [x21, #HS_HOVER]
    cmp w9, w28
    b.ne 4f
    GS w2, 18
    mov w3, w2
    MOV32 w4, C_HOVER
    bl rect
    sub w0, w0, w22                 ; ring in the gap between the cells
    sub w1, w1, w22
    GS w2, CELL
    mov w3, w2
    mov w7, w22
    MOV32 w4, C_TORCH
    bl frame
    add w0, w0, w22
    add w1, w1, w22
4:  add w0, w0, w22
    add w1, w1, w22
    mov w2, w28
    bl icon
    add w27, w27, #1
    cmp w27, #ROWS*COLS
    b.ne 3b
    ldp x27, x28, [sp, #16]
    ldp x29, x30, [sp], #128
    ret

; _hud_build(FP*, const PL*, w2 width, w3 height, HS*): fills the quad list for this frame, sets FP_HUD,
; FP_HUDQUADS and HS_HOVER. Main thread only.
FN _hud_build
    ENTER 0
    mov x19, x0
    mov x20, x1
    mov x21, x4
    mov w23, w2
    mov w24, w3
    mov w9, #320                    ; S = clamp(min(width/320, height/240), 1, 4)
    udiv w9, w2, w9
    mov w10, #240
    udiv w10, w3, w10
    cmp w9, w10
    csel w9, w9, w10, lo
    mov w10, #4
    cmp w9, w10
    csel w9, w9, w10, lo
    cmp w9, #1
    csinc w22, w9, wzr, hi
    ADR x25, hud_verts
    ADR x9, _hud_max_quads
    ldr w9, [x9]
    mov w10, #MAX_QUADS
    cmp w9, w10
    csel w9, w9, w10, lo
    mov w10, #4*HV_SIZE
    umaddl x26, w9, w10, x25
    str x25, [x19, #FP_HUD]

    mov w0, #-1                     ; hover first: it must not depend on room in the buffer
    ldr w27, [x21, #HS_OPEN]
    cbz w27, 1f
    bl picker_hover
1:  str w0, [x21, #HS_HOVER]

    cbnz w27, 2f
    bl crosshair
2:  ldr w9, [x21, #HS_DEBUG]
    cbz w9, 3f
    bl debug_text
3:  cbz w27, 4f                     ; dim the world and the text, not the hotbar: a pick lands there
    mov w0, #0
    mov w1, #0
    mov w2, w23
    mov w3, w24
    MOV32 w4, C_DIM
    bl rect
    bl picker
    bl hotbar
    b 6f
4:  bl hotbar
    GS w0, BAR_UP
    sub w0, w24, w0
    ldr w9, [x20, #PL_MODE]
    cmp w9, #GM_SURVIVAL
    b.ne 5f
    bl hearts
5:  bl held_name

6:  ldr x9, [x19, #FP_HUD]
    sub x9, x25, x9
    mov x10, #4*HV_SIZE
    udiv x9, x9, x10
    str x9, [x19, #FP_HUDQUADS]
    LEAVE
