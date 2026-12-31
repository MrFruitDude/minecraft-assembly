; HUD tests. Expected positions are worked out by hand from the layout in src/hud.s: scale S, bar 182x22
; whose top is 24 above the lower edge, picker cells of 20, panel 148 high centered above the bar.
; Also draws the quads with a small software rasterizer into build/t_hud to look at.
;   tools/t.sh hud blocks font textures pack world
.include "test.inc"
.include "testold.inc"

.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,hs,HS_SIZE,4
.zerofill __DATA,__bss,frame_params,FP_SIZE,4
.zerofill __DATA,__bss,atlas,NUM_TILES*1024,4
.zerofill __DATA,__bss,fontimg,128*48,4
.zerofill __DATA,__bss,textbuf,4096,4

.section __TEXT,__const
.p2align 2
; Hover cases: width, height, mouse x, y, expected block id
hover_cases:
    .long 1280, 720, 370, 165, 1    ; S=3: grid at 370,165, cell 60. First cell, all four corners
    .long 1280, 720, 429, 224, 1
    .long 1280, 720, 429, 165, 1
    .long 1280, 720, 370, 224, 1
    .long 1280, 720, 430, 165, 2
    .long 1280, 720, 370, 225, 10
    .long 1280, 720, 369, 165, -1
    .long 1280, 720, 370, 164, -1
    .long 1280, 720, 909, 165, 9    ; right edge of the first row
    .long 1280, 720, 910, 165, -1
    .long 1280, 720, 550, 465, 49   ; last block: column 3 of row 5
    .long 1280, 720, 609, 524, 49
    .long 1280, 720, 610, 465, -1   ; empty cells after it
    .long 1280, 720, 909, 524, -1
    .long 1280, 720, 550, 525, -1
    .long 1280, 720, -5, -5, -1
    .long 640, 480, 140, 110, 1     ; S=2: grid at 140,110, cell 40
    .long 640, 480, 139, 110, -1
    .long 640, 480, 299, 349, 49
    .long 640, 480, 300, 349, -1
    .long 2560, 1440, 920, 460, 1   ; S=4 (limit): grid at 920,460, cell 80
    .long 2560, 1440, 919, 460, -1
    .long 2560, 1440, 1239, 939, 49
    .long 2560, 1440, 1240, 939, -1
    .long 320, 240, 70, 55, 1       ; S=1: grid at 70,55, cell 20
    .long 320, 240, 149, 174, 49
    .long 200, 100, 0, 0, -1        ; smaller than the layout: scale stays 1
hover_end:
; Health bits, game mode, full or half hearts drawn, how many of them are half
heart_cases:
    .long 20, GM_SURVIVAL, 10, 0
    .long 13, GM_SURVIVAL, 7, 1
    .long 1, GM_SURVIVAL, 1, 1
    .long 0, GM_SURVIVAL, 0, 0
    .long -3, GM_SURVIVAL, 0, 0
    .long 0x40d00000, GM_SURVIVAL, 4, 1     ; 6.5 as a float: 7 halves
    .long 0x41a00000, GM_SURVIVAL, 10, 0    ; 20.0
    .long 0xbf800000, GM_SURVIVAL, 0, 0     ; -1.0
    .long 13, GM_CREATIVE, 0, 0
heart_end:
bar_items: .byte B_GRASS_BLOCK, B_STONE, B_OAK_SLAB, B_TORCH, B_OAK_PLANKS, B_WATER, B_OAK_LEAVES, B_GLASS, B_PUMPKIN
bar_more:  .byte B_SNOW, B_CACTUS, B_POPPY, B_CRAFTING_TABLE, B_BIRCH_LOG, B_LAVA, B_SHORT_GRASS, B_SNOWY_GRASS, B_ICE
.p2align 1
bar_bad:   .short 0, 65535, 65534, 40000, 0, 0, 0, 0, 0
.text

; set_bar(x9 player, x10 u8 old ids[9])
set_bar:
    add x12, x9, #PL_HOTBAR
    ADR x13, _old_state
    mov w14, #9
1:  ldrb w11, [x10], #1
    ldrh w11, [x13, w11, uxtw #1]
    strh w11, [x12], #2
    subs w14, w14, #1
    b.ne 1b
    ret

; defaults: creative, slot 0, the first bar, everything else off
defaults:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, pl
    mov x1, #PL_SIZE
    bl _bzero
    ADR x0, hs
    mov x1, #HS_SIZE
    bl _bzero
    ADR x9, pl
    mov w10, #GM_CREATIVE
    str w10, [x9, #PL_MODE]
    mov w10, #20
    str w10, [x9, #PL_HEALTH]
    ADR x10, bar_items
    bl set_bar
    ldp x29, x30, [sp], #16
    ret

; build: w0 width, w1 height -> x0 vertices, x1 quads, after checking every quad
build:
    ENTER 0
    mov w19, w0
    mov w20, w1
    mov w2, w0
    mov w3, w1
    ADR x0, frame_params
    ADR x1, pl
    ADR x4, hs
    CKCALL _hud_build
    ADR x9, frame_params
    ldr x21, [x9, #FP_HUD]
    ldr x22, [x9, #FP_HUDQUADS]
    mov x23, #0
    scvtf s12, w19
    scvtf s13, w20
1:  cmp x23, x22
    b.hs 9f
    mov x9, #4*HV_SIZE
    madd x24, x23, x9, x21
    mov w25, #0                     ; vertices: on screen, u,v inside their image, same color and layer
2:  mov w9, #HV_SIZE
    umaddl x26, w25, w9, x24
    ldp s0, s1, [x26, #HV_X]
    fcmp s0, #0.0
    cset w0, ge
    fcmp s1, #0.0
    csel w0, w0, wzr, ge
    fcmp s0, s12
    csel w0, w0, wzr, ls
    fcmp s1, s13
    csel w0, w0, wzr, ls
    cmp w19, #320                   ; the 200x100 case may stick out
    csinc w0, w0, wzr, hs
    CHECK "vertex on screen, quad", x23
    ldp w9, w10, [x26, #HV_COLOR]
    ldp w11, w12, [x24, #HV_COLOR]
    cmp w9, w11
    ccmp w10, w12, #0, eq
    cset w0, eq
    CHECK "one color and layer, quad", x23
    ldp s0, s1, [x26, #HV_U]
    ldr w10, [x24, #HV_LAYER]
    movi d2, #0                     ; allowed u and v
    movi d3, #0
    mov w0, #1
    mov w9, #HL_SOLID
    cmp w10, w9
    b.eq 3f
    mov w11, #128
    mov w12, #48
    mov w9, #HL_FONT
    cmp w10, w9
    b.eq 4f
    mov w11, #16
    mov w12, #16
    cmp w10, #NUM_TILES
    cset w0, lo
4:  scvtf s2, w11
    scvtf s3, w12
3:  fcmp s0, #0.0
    csel w0, w0, wzr, ge
    fcmp s1, #0.0
    csel w0, w0, wzr, ge
    fcmp s0, s2
    csel w0, w0, wzr, ls
    fcmp s1, s3
    csel w0, w0, wzr, ls
    CHECK "layer and u,v, quad", x23
    add w25, w25, #1
    cmp w25, #4
    b.ne 2b
    ldp s0, s1, [x24]               ; a parallelogram, not empty, wound tl bl br tr
    ldp s2, s3, [x24, #HV_SIZE]
    ldp s4, s5, [x24, #2*HV_SIZE]
    ldp s6, s7, [x24, #3*HV_SIZE]
    fadd s16, s0, s4
    fadd s17, s2, s6
    fcmp s16, s17
    cset w0, eq
    fadd s16, s1, s5
    fadd s17, s3, s7
    fcmp s16, s17
    csel w0, w0, wzr, eq
    fsub s2, s2, s0
    fsub s3, s3, s1
    fsub s6, s6, s0
    fsub s7, s7, s1
    fmul s16, s2, s7
    fmul s17, s3, s6
    fcmp s17, s16
    csel w0, w0, wzr, gt
    CHECK "shape and winding, quad", x23
    add x23, x23, #1
    b 1b
9:  mov x0, x21
    mov x1, x22
    LEAVE

; count_layer: w0 layer -> x0 quads with it in the current list, x1 those whose u ends at 8
count_layer:
    ADR x9, frame_params
    ldr x10, [x9, #FP_HUD]
    ldr x11, [x9, #FP_HUDQUADS]
    mov x12, #0
    mov x1, #0
1:  cbz x11, 2f
    ldr w13, [x10, #HV_LAYER]
    ldr s0, [x10, #2*HV_SIZE+HV_U]
    fmov s1, #8.0
    add x10, x10, #4*HV_SIZE
    sub x11, x11, #1
    cmp w13, w0
    b.ne 1b
    add x12, x12, #1
    fcmp s0, s1
    cinc x1, x1, eq
    b 1b
2:  mov x0, x12
    ret

; find: w0 layer, w1 color -> x0 first quad with both, or NULL
find:
    ADR x9, frame_params
    ldr x10, [x9, #FP_HUD]
    ldr x11, [x9, #FP_HUDQUADS]
1:  cbz x11, 2f
    ldp w12, w13, [x10, #HV_COLOR]
    cmp w13, w0
    ccmp w12, w1, #0, eq
    b.eq 3f
    add x10, x10, #4*HV_SIZE
    sub x11, x11, #1
    b 1b
2:  mov x10, #0
3:  mov x0, x10
    ret

; read_text -> x0 all text in the current list, without spaces. Every glyph quad follows its shadow.
read_text:
    ADR x9, frame_params
    ldr x10, [x9, #FP_HUD]
    ldr x11, [x9, #FP_HUDQUADS]
    ADR x0, textbuf
    mov x1, x0
    mov w2, #0
1:  cbz x11, 2f
    ldr w13, [x10, #HV_LAYER]
    ldp s0, s1, [x10, #HV_U]
    add x10, x10, #4*HV_SIZE
    sub x11, x11, #1
    mov w9, #HL_FONT
    cmp w13, w9
    b.ne 1b
    eor w2, w2, #1
    cbnz w2, 1b
    fcvtzs w12, s0
    fcvtzs w13, s1
    lsr w12, w12, #3
    add w12, w12, w13, lsl #1
    add w12, w12, #32
    strb w12, [x1], #1
    b 1b
2:  strb wzr, [x1]
    ret

.macro CHECKTEXT name, text
    bl read_text
    CSTR x1, "\text"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "\name", #0
.endm

; background: x0 image (RGB float), w1 width, w2 height, w3 kind: 0 sky over grass, 1 all snow
background:
    mov w4, #0
1:  mov w5, #0
2:  cbnz w3, 4f
    lsl w9, w4, #1
    cmp w9, w2
    b.hs 3f
    mov w10, #110                   ; sky, lighter downwards
    mov w11, #165
    mov w12, #245
    mov w13, #120
    mul w13, w13, w4
    udiv w13, w13, w2
    add w10, w10, w13
    add w11, w11, w13
    b 5f
3:  lsr w9, w5, #4                  ; ground: 16 px squares of varied green
    lsr w10, w4, #4
    mov w11, #7919
    mul w9, w9, w11
    mov w11, #6151
    madd w9, w10, w11, w9
    eor w9, w9, w9, lsr #5
    and w9, w9, #31
    add w10, w9, #80
    add w11, w9, #130
    add w12, w9, #50
    b 5f
4:  mov w10, #244
    mov w11, #249
    mov w12, #250
5:  scvtf s0, w10
    scvtf s1, w11
    scvtf s2, w12
    stp s0, s1, [x0], #8
    str s2, [x0], #4
    add w5, w5, #1
    cmp w5, w1
    b.ne 2b
    add w4, w4, #1
    cmp w4, w2
    b.ne 1b
    ret

; raster: x0 image, w1 width, w2 height, x3 vertices, x4 quads. What the shader does: pixel centers,
; nearest texel, texel * color, source-over blending.
raster:
    ENTER 0
    mov w5, #255
    scvtf s31, w5
    fmov s30, #0.5
1:  cbz x4, 9f
    ldp s0, s1, [x3]
    ldp s2, s3, [x3, #HV_SIZE]
    ldp s4, s5, [x3, #2*HV_SIZE]
    ldp s6, s7, [x3, #3*HV_SIZE]
    fmin s16, s0, s2                ; bounding box
    fmin s17, s4, s6
    fmin s16, s16, s17
    fcvtms w7, s16
    fmax s16, s0, s2
    fmax s17, s4, s6
    fmax s16, s16, s17
    fcvtps w8, s16
    fmin s16, s1, s3
    fmin s17, s5, s7
    fmin s16, s16, s17
    fcvtms w9, s16
    fmax s16, s1, s3
    fmax s17, s5, s7
    fmax s16, s16, s17
    fcvtps w10, s16
    bic w7, w7, w7, asr #31
    bic w9, w9, w9, asr #31
    cmp w8, w1
    csel w8, w8, w1, lt
    cmp w10, w2
    csel w10, w10, w2, lt
    fsub s2, s2, s0                 ; t axis: down the left edge
    fsub s3, s3, s1
    fsub s6, s6, s0                 ; s axis: along the top edge
    fsub s7, s7, s1
    fmul s16, s6, s3
    fmul s17, s7, s2
    fsub s18, s16, s17              ; determinant
    ldp s20, s21, [x3, #HV_U]
    ldp s22, s23, [x3, #2*HV_SIZE+HV_U]
    fsub s22, s22, s20
    fsub s23, s23, s21
    ldp w11, w12, [x3, #HV_COLOR]
    ubfx w13, w11, #0, #8
    ubfx w14, w11, #8, #8
    ubfx w15, w11, #16, #8
    lsr w16, w11, #24
    scvtf s8, w13
    scvtf s9, w14
    scvtf s10, w15
    scvtf s11, w16
    fdiv s11, s11, s31
2:  cmp w9, w10
    b.ge 8f
    mov w6, w7
3:  cmp w6, w8
    b.ge 7f
    scvtf s24, w6
    scvtf s25, w9
    fadd s24, s24, s30
    fadd s25, s25, s30
    fsub s24, s24, s0
    fsub s25, s25, s1
    fmul s26, s24, s3               ; s
    fmul s27, s25, s2
    fsub s26, s26, s27
    fdiv s26, s26, s18
    fmul s27, s25, s6               ; t
    fmul s28, s24, s7
    fsub s27, s27, s28
    fdiv s27, s27, s18
    fmov s29, #1.0
    fcmp s26, #0.0
    b.lt 6f
    fcmp s27, #0.0
    b.lt 6f
    fcmp s26, s29
    b.ge 6f
    fcmp s27, s29
    b.ge 6f
    fmul s26, s26, s22
    fadd s26, s26, s20
    fmul s27, s27, s23
    fadd s27, s27, s21
    fcvtzs w13, s26
    fcvtzs w14, s27
    fmov s12, s8
    fmov s13, s9
    fmov s14, s10
    fmov s15, s11
    tbnz w12, #17, 5f               ; solid
    tbnz w12, #16, 4f               ; font
    ADR x15, atlas
    add x15, x15, x12, lsl #10
    add w14, w13, w14, lsl #4
    add x15, x15, w14, uxtw #2
    ldrb w13, [x15]
    scvtf s26, w13
    fdiv s26, s26, s31
    fmul s12, s12, s26
    ldrb w13, [x15, #1]
    scvtf s26, w13
    fdiv s26, s26, s31
    fmul s13, s13, s26
    ldrb w13, [x15, #2]
    scvtf s26, w13
    fdiv s26, s26, s31
    fmul s14, s14, s26
    ldrb w13, [x15, #3]
    scvtf s26, w13
    fdiv s26, s26, s31
    fmul s15, s15, s26
    b 5f
4:  ADR x15, fontimg
    add w14, w13, w14, lsl #7
    ldrb w13, [x15, w14, uxtw]
    scvtf s26, w13
    fdiv s26, s26, s31
    fmul s15, s15, s26
5:  madd w13, w9, w1, w6            ; dst += (src - dst) * a
    mov w14, #12
    umaddl x15, w13, w14, x0
    ldp s24, s25, [x15]
    ldr s26, [x15, #8]
    fsub s12, s12, s24
    fsub s13, s13, s25
    fsub s14, s14, s26
    fmul s12, s12, s15
    fmul s13, s13, s15
    fmul s14, s14, s15
    fadd s24, s24, s12
    fadd s25, s25, s13
    fadd s26, s26, s14
    stp s24, s25, [x15]
    str s26, [x15, #8]
6:  add w6, w6, #1
    b 3b
7:  add w9, w9, #1
    b 2b
8:  add x3, x3, #4*HV_SIZE
    sub x4, x4, #1
    b 1b
9:  LEAVE

; write_bmp: x0 path, x1 float image, w2 width (a multiple of 4), w3 height. 24 bits, top row first.
write_bmp:
    ENTER 0
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    mul w23, w2, w3
    add w24, w23, w23, lsl #1       ; pixel bytes
    add x0, x24, #54
    bl _rt_alloc
    mov x25, x0
    mov w9, #0x4d42                 ; "BM"
    strh w9, [x25]
    add w9, w24, #54
    stur w9, [x25, #2]
    mov w9, #54
    stur w9, [x25, #10]
    mov w9, #40
    stur w9, [x25, #14]
    stur w21, [x25, #18]
    neg w9, w22                     ; negative height: top down
    stur w9, [x25, #22]
    MOV32 w9, 0x00180001            ; 1 plane, 24 bits
    stur w9, [x25, #26]
    add x9, x25, #54
1:  ldp s0, s1, [x20], #8
    ldr s2, [x20], #4
    fcvtns w10, s2
    fcvtns w11, s1
    fcvtns w12, s0
    strb w10, [x9], #1
    strb w11, [x9], #1
    strb w12, [x9], #1
    subs w23, w23, #1
    b.ne 1b
    mov x0, x19
    mov x1, x25
    add x2, x24, #54
    bl _rt_write_file
    cmp w0, #0
    cset x0, eq
    CHECK "write bmp", #0
    mov x0, x25
    bl _rt_free
    LEAVE

; shot: x0 path, w1 width, w2 height, w3 background: builds, checks, draws and saves the current state
shot:
    ENTER 0
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mul w0, w1, w2
    mov w9, #12
    umull x0, w0, w9
    bl _rt_alloc
    mov x23, x0
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl background
    mov w0, w20
    mov w1, w21
    bl build
    mov x3, x0
    mov x4, x1
    mov x0, x23
    mov w1, w20
    mov w2, w21
    bl raster
    mov x0, x19
    mov x1, x23
    mov w2, w20
    mov w3, w21
    bl write_bmp
    mov x0, x23
    bl _rt_free
    LEAVE

; debug_state: F3 on, far into the negative corner
debug_state:
    ADR x9, pl
    ADR x10, debug_pos
    ldp q0, q1, [x10]
    str q0, [x9, #PL_POS]
    str d1, [x9, #PL_POS+16]
    MOV32 w11, 0xc3480000           ; yaw -200 is 160: north
    str w11, [x9, #PL_YAW]
    MOV32 w11, 0x41480000           ; pitch 12.5
    str w11, [x9, #PL_PITCH]
    ADR x9, hs
    mov w11, #1
    str w11, [x9, #HS_DEBUG]
    mov w11, #144
    str w11, [x9, #HS_FPS]
    mov w11, #0xb7
    str w11, [x9, #HS_LIGHT]
    mov w11, #BIOME_BIRCH_FOREST
    str w11, [x9, #HS_BIOME]
    OLDST 11, B_COPPER_ORE
    str w11, [x9, #HS_HITID]
    mov w11, #289
    mov w12, #12
    stp w11, w12, [x9, #HS_STATS]
    mov w11, #1040
    MOV32 w12, 734210
    stp w11, w12, [x9, #HS_STATS+8]
    MOV64 x11, -4172144997902289642
    str x11, [x9, #HS_SEED]
    ret
.p2align 4
debug_pos: .double -0.25, 71.62, -1033.4375, 0.0

FN _main
    ENTER 0
    bl _o_init
    CSTR x0, "build/t_hud"
    bl _rt_mkdirs
    ADR x0, atlas
    bl _tex_build
    ADR x0, fontimg
    bl _font_build

    ; Hover, with the mouse as integers and as floats
    bl defaults
    ADR x19, hover_cases
    mov x20, #0
1:  ADR x21, hs
    mov w9, #1
    str w9, [x21, #HS_OPEN]
    ldp w0, w1, [x19]
    ldp w9, w10, [x19, #8]
    stp w9, w10, [x21, #HS_MX]
    bl build
    ldr w9, [x21, #HS_HOVER]
    ldr w10, [x19, #16]
    cmp w9, w10
    cset x0, eq
    CHECK "hover (int)", x20
    ldp w0, w1, [x19]
    ldp w9, w10, [x19, #8]
    scvtf s0, w9
    scvtf s1, w10
    stp s0, s1, [x21, #HS_MX]
    bl build
    ldr w9, [x21, #HS_HOVER]
    ldr w10, [x19, #16]
    cmp w9, w10
    cset x0, eq
    CHECK "hover (float)", x20
    add x19, x19, #20
    add x20, x20, #1
    ADR x9, hover_end
    cmp x19, x9
    b.lo 1b
    mov w9, #7                      ; closed: always -1, whatever was there
    str w9, [x21, #HS_HOVER]
    mov w9, #400
    mov w10, #200
    stp w9, w10, [x21, #HS_MX]
    str wzr, [x21, #HS_OPEN]
    mov w0, #1280
    mov w1, #720
    bl build
    ldr w9, [x21, #HS_HOVER]
    cmn w9, #1
    cset x0, eq
    CHECK "hover when closed", #0
    mov w0, #HL_FONT
    bl count_layer
    cmp x0, #0
    cset x0, eq
    CHECK "no text without a reason", #0

    ; Hearts
    ADR x19, heart_cases
    mov x20, #0
2:  ADR x9, pl
    ldp w10, w11, [x19]
    str w10, [x9, #PL_HEALTH]
    str w11, [x9, #PL_MODE]
    mov w0, #1280
    mov w1, #720
    bl build
    mov w0, #T_HEART
    bl count_layer
    ldp w9, w10, [x19, #8]
    cmp w0, w9
    ccmp w1, w10, #0, eq
    cset x0, eq
    CHECK "hearts, half hearts", x20
    mov w0, #T_HEART_EMPTY
    bl count_layer
    ldr w9, [x19, #4]
    cmp w9, #GM_SURVIVAL
    mov w10, #10
    csel w10, w10, wzr, eq
    cmp w0, w10
    cset x0, eq
    CHECK "heart outlines", x20
    add x19, x19, #16
    add x20, x20, #1
    ADR x9, heart_end
    cmp x19, x9
    b.lo 2b

    ; Selected slot 4 at S=3: bar at 367,648, slot well at 367+6+240 = 613, lit edge 6 px left of it
    bl defaults
    ADR x9, pl
    mov w10, #4
    str w10, [x9, #PL_SLOT]
    mov w0, #1280
    mov w1, #720
    bl build
    mov w0, #HL_SOLID
    MOV32 w1, 0xffc2ecff
    bl find
    cmp x0, #0
    b.eq 3f
    ldp s0, s1, [x0]
    fcvtzs w9, s0
    fcvtzs w10, s1
    cmp w9, #607
    mov w11, #648
    ccmp w10, w11, #0, eq
    cset x0, eq
3:  CHECK "selected slot", #4

    ; Icon colors: top 1, left 0.8, right 0.6. A slab is 13 px high where a cube is 25.
    mov w0, #T_STONE
    mov w1, #-1
    bl find
    cmp x0, #0
    cset x0, ne
    CHECK "stone top", #0
    mov w0, #T_STONE
    MOV32 w1, 0xffcccccc
    bl find
    cbz x0, 4f
    ldr s0, [x0, #HV_Y]
    ldr s1, [x0, #HV_SIZE+HV_Y]
    fsub s0, s1, s0
    fcvtzs w9, s0
    cmp w9, #25
    cset x0, eq
4:  CHECK "stone left", #0
    mov w0, #T_STONE
    MOV32 w1, 0xff999999
    bl find
    cmp x0, #0
    cset x0, ne
    CHECK "stone right", #0
    mov w0, #T_SLAB_SIDE
    MOV32 w1, 0xffcccccc
    bl find
    cbz x0, 5f
    ldr s0, [x0, #HV_Y]
    ldr s1, [x0, #HV_SIZE+HV_Y]
    fsub s0, s1, s0
    fcvtzs w9, s0
    cmp w9, #13
    cset x0, eq
5:  CHECK "slab left", #0
    mov w0, #T_GRASS_TOP
    MOV32 w1, 0xff59bd91
    bl find
    cmp x0, #0
    cset x0, ne
    CHECK "grass tint", #0
    mov w0, #T_TORCH
    bl count_layer
    cmp x0, #1
    cset x0, eq
    CHECK "torch is one flat tile", #0

    ; Name of the selected block: opaque, half gone, gone
    ADR x19, hs
    mov w9, #0x40000000             ; 2.0 s
    str w9, [x19, #HS_NAMETIMER]
    mov w0, #1280
    mov w1, #720
    bl build
    CHECKTEXT "name", "OakPlanks"
    mov w0, #HL_FONT
    mov w1, #-1
    bl find
    cmp x0, #0
    cset x0, ne
    CHECK "name opaque", #0
    mov w9, #0x3f000000             ; 0.5 s: 127
    str w9, [x19, #HS_NAMETIMER]
    mov w0, #1280
    mov w1, #720
    bl build
    mov w0, #HL_FONT
    MOV32 w1, 0x7fffffff
    bl find
    cmp x0, #0
    cset x0, ne
    CHECK "name fading", #0
    MOV32 w9, 0xbf000000            ; -0.5 s
    str w9, [x19, #HS_NAMETIMER]
    mov w0, #1280
    mov w1, #720
    bl build
    CHECKTEXT "name gone", ""

    ; Bad and empty slots draw nothing: same number of quads as a bar of air
    bl defaults
    ADR x20, pl
    stp xzr, xzr, [x20, #PL_HOTBAR]
    strh wzr, [x20, #PL_HOTBAR+16]
    mov w0, #1280
    mov w1, #720
    bl build
    mov x21, x1
    ADR x9, bar_bad
    ldr x9, [x9]
    str x9, [x20, #PL_HOTBAR]
    mov w0, #1280
    mov w1, #720
    bl build
    cmp x1, x21
    cset x0, eq
    CHECK "bad ids in the bar", #0

    ; F3 text. Floor of -0.25 is -1, so chunk -1 and 15 inside, -1033.4375 is chunk -65, 6 inside.
    bl defaults
    bl debug_state
    mov w0, #1280
    mov w1, #720
    bl build
    CHECKTEXT "F3", "Horizoninassembly,144fpsXYZ:-0.250/71.620/-1033.438Chunk:-1-65,block156insideFacing:north(-Z),yaw160.0,pitch12.5Light:11sky,7blockBiome:BirchForestLookingat:CopperOreChunks:289loaded,12jobswaitingDrawn:1040sections,734210quadsSeed:-4172144997902289642"

    ; Picker header
    bl defaults
    ADR x19, hs
    mov w9, #1
    str w9, [x19, #HS_OPEN]
    mov w0, #1280
    mov w1, #720
    bl build
    CHECKTEXT "picker prompt", "Pickablockforslot1"
    mov w9, #550
    mov w10, #465
    stp w9, w10, [x19, #HS_MX]
    mov w0, #1280
    mov w1, #720
    bl build
    CHECKTEXT "picker name", "Pumpkin"

    ; Full buffer: exactly 50 quads, the bytes after them untouched, hover still right
    ADR x20, _hud_max_quads
    mov w9, #50
    str w9, [x20]
    ADR x9, frame_params
    ldr x21, [x9, #FP_HUD]
    mov x9, #50*4*HV_SIZE
    add x21, x21, x9
    mov x0, x21
    mov w1, #0xa5
    mov x2, #9600
    bl _memset
    mov w0, #1280
    mov w1, #720
    bl build
    cmp x1, #50
    cset x0, eq
    CHECK "full buffer stops", #50
    mov x9, #0
    mov x0, #1
6:  ldrb w10, [x21, x9]
    cmp w10, #0xa5
    csel x0, x0, xzr, eq
    add x9, x9, #1
    cmp x9, #2400
    b.ne 6b
    CHECK "full buffer does not overflow", #0
    ldr w9, [x19, #HS_HOVER]
    cmp w9, #49
    cset x0, eq
    CHECK "hover with a full buffer", #0
    str wzr, [x20]
    mov w0, #1280
    mov w1, #720
    bl build
    cmp x1, #0
    cset x0, eq
    CHECK "no room at all", #0
    mov w9, #4096
    str w9, [x20]

    ; Pictures
    bl defaults
    ADR x20, pl
    str wzr, [x20, #PL_MODE]
    mov w9, #13
    str w9, [x20, #PL_HEALTH]
    mov w9, #2
    str w9, [x20, #PL_SLOT]
    mov w9, #0x40000000
    str w9, [x19, #HS_NAMETIMER]
.macro SHOT name, w, h, bg
    CSTR x0, "build/t_hud/\name\().bmp"
    mov w1, #\w
    mov w2, #\h
    mov w3, #\bg
    bl shot
.endm
    SHOT survival_1280, 1280, 720, 0
    SHOT survival_640, 640, 480, 0
    SHOT survival_2560, 2560, 1440, 0
    ADR x10, bar_more               ; the other shapes, on snow
    mov x9, x20
    bl set_bar
    mov w9, #8
    str w9, [x20, #PL_SLOT]
    SHOT snow_1280, 1280, 720, 1
    bl debug_state
    SHOT debug_1280, 1280, 720, 0
    SHOT debug_640, 640, 480, 1
    str wzr, [x19, #HS_DEBUG]
    mov w9, #1
    str w9, [x19, #HS_OPEN]
    mov w9, #660                    ; column 4, row 3: oak slab is id 32
    mov w10, #400
    stp w9, w10, [x19, #HS_MX]
    SHOT picker_1280, 1280, 720, 0
    mov w9, #0
    mov w10, #0
    stp w9, w10, [x19, #HS_MX]
    SHOT picker_640, 640, 480, 0
    SHOT picker_2560, 2560, 1440, 0

    CSTR x0, "hud"
    bl _t_done
    LEAVE
