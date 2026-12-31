; entmodel.s: text, block and item displays, as the camera sees them.
; sh build/t_entmodel/disp.sh, or
;   python3 -I test/entdisp_ref.py > build/t_entdisp/rows.inc
;   MCASM_MINECRAFT_DIR=... TN=entdisp tools/t.sh entmodel assets font jmath rng pack model item nbt json gui text
; display.s stands aside: _disp_shown hands out what the test has written into `want`. Rows from test/entdisp_ref.py.
.include "test.inc"
.include "parity.inc"
.set DISPLAY_DEFS_ONLY, 1
.include "../display.s"
.macro FL r, v                          ; a float constant. Clobbers w17
    .section __TEXT,__literal4,4byte_literals
    .p2align 2
Lf\@: .float \v
    .text
    adrp x17, Lf\@@PAGE
    ldr \r, [x17, Lf\@@PAGEOFF]
.endm
.macro FCMPI r, v                       ; flags of \r against a constant. Clobbers s31
    FL s31, \v
    fcmp \r, s31
.endm
.set CAP, 4096
.set LAY_BARE, 1<<26
.set LAY_GUI, 1<<28
.set HV_N, 512
.zerofill __DATA,__bss,frame,FP_SIZE,4
.zerofill __DATA,__bss,verts,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,plain,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,ent,EN_SIZE,4
.zerofill __DATA,__bss,want,DSH_SIZE,4
.zerofill __DATA,__bss,lvl,LVL_SIZE,4
.zerofill __DATA,__bss,be,256,4
.zerofill __DATA,__bss,eo,32,4
.zerofill __DATA,__bss,types,12,2
.zerofill __DATA,__bss,ct,32,3
.zerofill __DATA,__bss,hv,HV_N*4*HV_SIZE,4
.zerofill __DATA,__bss,asked,8,2                ; yaw and pitch _disp_shown got
.zerofill __DATA,__bss,opts,8,2                 ; f32 entity distance, u32 render distance; 0: nobody to ask
.zerofill __DATA,__bss,floor,4,2                ; state of the blocks below y 64
.zerofill __DATA,__bss,glow,4,2
.zerofill __DATA,__bss,worst,4,2
.zerofill __DATA,__bss,nlines,4,2
.section __DATA,__const
.p2align 3
.include "build/t_entdisp/rows.inc"
.set B_POS, 64
.set B_N, 88
.set B_FACE, 96
.set B_SIZE, 192
.set T_SEEN, 88
.set T_M, 96
.set T_SIZE, 160
.section __TEXT,__const
.p2align 3
cam: .double 0.25, 66.5, -4.5
emc: .float 33, -12, 12, 7                      ; MC_YAW, MC_PITCH, MC_SKY, MC_BLOCK
    .long 0
eps: .float 0.00002
one: .float 1, 0, 0, 0,  0, 1, 0, 0,  0, 0, 1, 0,  0, 0, 0, 1
.text
FN _world_get_block
    mov w9, w0
    ADR x10, floor
    ldr w0, [x10]
    cmp w1, #64
    csel w0, w0, wzr, lt
    ret
FN _world_get_light
    mov w0, #0xA3
    ADR x10, floor
    ldr w10, [x10]
    cbz w10, 1f
    cmp w1, #64                         ; none inside the floor
    csel w0, w0, wzr, ge
1:  ret
FN _disp_shown
    ADR x9, asked
    stp s1, s2, [x9]
    mov x0, x1
    ADR x1, want
    mov x2, #DSH_SIZE
    stp x29, x30, [sp, #-16]!
    bl _memcpy
    mov w0, #1
    ldp x29, x30, [sp], #16
    ret
; the options, as client.s hands them out: entityDistanceScaling and renderDistance, nothing for another name
FN _cl_opt_d
    stp x29, x30, [sp, #-16]!
    CSTR x1, "entityDistanceScaling"
    bl _strcmp
    ADR x9, opts
    ldr s0, [x9]
    fcvt d0, s0
    movi d1, #0
    cmp w0, #0
    fcsel d0, d0, d1, eq
    ldp x29, x30, [sp], #16
    ret
FN _cl_opt_i
    stp x29, x30, [sp, #-16]!
    CSTR x1, "renderDistance"
    bl _strcmp
    ADR x9, opts
    ldr w9, [x9, #4]
    cmp w0, #0
    csel w0, w9, wzr, eq
    ldp x29, x30, [sp], #16
    ret
glows:
    ADR x9, glow
    ldr w0, [x9]
    ret

; new(w0 DK_*): an ordinary display at 0, 66, -8, straight
new:
    ENTER
    mov w20, w0
    ADR x19, want
    mov x0, x19
    mov x1, #DSH_SIZE
    bl _bzero
    ADR x9, one
    ldp q0, q1, [x9]
    ldp q2, q3, [x9, #32]
    stp q0, q1, [x19]
    stp q2, q3, [x19, #32]
    fmov d1, #-8.0
    mov w9, #66
    scvtf d0, w9
    str xzr, [x19, #DSH_POS]
    str d0, [x19, #DSH_POS+8]
    str d1, [x19, #DSH_POS+16]
    mov w9, #-1
    stp w9, w20, [x19, #DSH_BRIGHT]
    str w9, [x19, #DSH_GLOW]
    mov w10, #200
    mov w11, #0x40000000
    stp w10, w11, [x19, #DSH_LINEW]
    str w9, [x19, #DSH_OPAC]
    fmov s0, #1.0
    str s0, [x19, #DSH_SSTR]
    str s0, [x19, #DSH_RANGE]
    mov w9, #1
    str w9, [x19, #DSH_FINITE]
    ADR x21, ent
    mov x0, x21
    mov x1, #EN_SIZE
    bl _bzero
    ADR x9, types
    ldr w9, [x9, w20, uxtw #2]
    str w9, [x21, #EN_TYPE]
    mov w9, #7
    str w9, [x21, #EN_ID]
    ldp x9, x10, [x19, #DSH_POS]
    ldr x11, [x19, #DSH_POS+16]
    stp x9, x10, [x21, #EN_POS]
    str x11, [x21, #EN_POS+16]
    stp x9, x10, [x21, #EN_PREV]
    str x11, [x21, #EN_PREV+16]
    LEAVE
; says(x0 cstr)
says:
    ADR x9, ct
    str x0, [x9]
    ADR x10, want
    str x9, [x10, #DSH_TEXT]
    ret
; look() -> w0 quads in verts
look:
    stp x29, x30, [sp, #-16]!
    ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    ADR x3, ent
    ADR x4, emc
    fmov s0, #0.5
    CKCALL _entm_build
    ldp x29, x30, [sp], #16
    ret
start:
    ADR x0, eo
    b _entm_frame
finish:
    stp x29, x30, [sp, #-16]!
    ADR x0, frame
    CKCALL _entm_frame_end
    ldp x29, x30, [sp], #16
    ret
; frame1() -> w0 quads: a frame with this one alone
frame1:
    stp x29, x30, [sp, #-32]!
    bl start
    bl look
    str w0, [sp, #16]
    bl finish
    ldr w0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; near(x0 a, x1 b f32[3]) -> w0 1. Leaf
near:
    ldp s0, s1, [x0]
    ldr s2, [x0, #8]
    ldp s3, s4, [x1]
    ldr s5, [x1, #8]
    fabd s0, s0, s3
    fabd s1, s1, s4
    fabd s2, s2, s5
    fmax s0, s0, s1
    fmax s0, s0, s2
    ADR x9, eps
    ldr s1, [x9]
    fcmp s0, s1
    cset w0, ls
    b.hi 1f
    ADR x9, worst
    ldr s1, [x9]
    fmax s0, s0, s1
    str s0, [x9]
1:  ret

.macro IS text, val
    mov w9, #\val
    cmp w0, w9
    cset w0, eq
    CHECK "\text", #0
.endm
.macro FRAME field
    ADR x9, frame
    ldr w0, [x9, #\field]
.endm

test_blocks:
    ENTER 32
    ADR x19, b_rows
    mov w28, #0
1:  mov w0, #DK_BLOCK
    bl new
    CSTR x0, "minecraft:stone"
    bl _st_find
    ADR x20, want
    str w0, [x20, #DSH_STATE]
    ldp q0, q1, [x19]
    ldp q2, q3, [x19, #32]
    stp q0, q1, [x20]
    stp q2, q3, [x20, #32]
    ldr q0, [x19, #B_POS]
    ldr d1, [x19, #B_POS+16]
    str q0, [x20, #DSH_POS]
    str d1, [x20, #DSH_POS+16]
    bl frame1
    mov w21, w0
    ldr w22, [x19, #B_N]
    cmp w21, w22
    cset w0, eq
    CHECK "the sides that face the camera", x28
    ; each of them: its middle and its light
    mov w23, #0
    mov w24, #1                         ; all found
    mov w27, #1                         ; as bright
2:  cmp w23, w22
    b.hs 6f
    add x25, x19, #B_FACE
    add x25, x25, x23, lsl #4
    mov w26, #0
3:  cmp w26, w21
    b.hs 5f
    ADR x9, verts
    add x9, x9, x26, lsl #7
    movi v0.4s, #0
.irp i, 0, 1, 2, 3
    ldr q1, [x9, #\i*EV_SIZE]
    fadd v0.4s, v0.4s, v1.4s
.endr
    fmov v1.4s, #0.25
    fmul v0.4s, v0.4s, v1.4s
    str q0, [sp]
    mov x0, sp
    mov x1, x25
    bl near
    cbnz w0, 4f
    add w26, w26, #1
    b 3b
4:  ADR x9, verts
    add x9, x9, x26, lsl #7
    ldrb w10, [x9, #EV_COLOR]
    scvtf s0, w10
    ldr s1, [x25, #12]
    fabd s0, s0, s1
    FCMPI s0, 0.51
    csel w27, w27, wzr, ls
    ldr w10, [x9, #EV_LIGHT]
    cmp w10, #0xA3
    csel w27, w27, wzr, eq
    b 51f
5:  mov w24, #0
51: add w23, w23, #1
    b 2b
6:  mov w0, w24
    CHECK "where Horizon draws them", x28
    mov w0, w27
    CHECK "as bright as Horizon draws them", x28
    add x19, x19, #B_SIZE
    add w28, w28, #1
    cmp w28, #B_ROWS
    b.lo 1b
    LEAVE

.section __DATA,__const
.p2align 3
.macro STR s
    .section __TEXT,__cstring,cstring_literals
Lz\@: .asciz "\s"
    .section __DATA,__const
    .quad Lz\@
.endm
special:                                ; blocks that are drawn by their block entity as well
    .irp n, chest, trapped_chest, ender_chest, copper_chest, shulker_box, red_shulker_box, bell, skeleton_skull, player_wall_head, dragon_head, piglin_head, red_banner, blue_wall_banner, decorated_pot, conduit, enchanting_table, copper_golem_statue
    STR "minecraft:\n"
    .endr
    .quad 0
ordinary:
    .irp n, oak_sign, lectern, spawner, vault, trial_spawner, oak_hanging_sign, piston_head
    STR "minecraft:\n"
    .endr
    .quad 0
tinted:
    STR "minecraft:oak_leaves"
    .quad 0x48B518
    STR "minecraft:lily_pad"
    .quad 0x71C35C
    STR "minecraft:leaf_litter"
    .quad 0x5C3C32
    STR "minecraft:birch_leaves"
    .quad 0x80A755
    STR "minecraft:short_grass"
    .quad 0
    .quad 0
.text
; show(x0 name) -> w0 quads: that block at 14, 64, 2, where a banner in the world waves as one without a place does:
; 7 x + 9 y + 13 z is a multiple of 100 (banner_renderer's phase)
show:
    ENTER
    mov x19, x0
    mov w0, #DK_BLOCK
    bl new
    mov x0, x19
    bl _st_find
    ADR x20, want
    str w0, [x20, #DSH_STATE]
    fmov d0, #14.0
    mov w9, #64
    scvtf d1, w9
    fmov d2, #2.0
    stp d0, d1, [x20, #DSH_POS]
    str d2, [x20, #DSH_POS+16]
    MOV32 w9, 0x00C00070
    str w9, [x20, #DSH_BRIGHT]
    bl frame1
    LEAVE
; as_be(x0 name) -> w0 quads in plain: the same as a block entity in the world
as_be:
    ENTER
    bl _st_find
    ADR x9, be
    str w0, [x9, #BE_STATE]
    ADR x10, lvl
    str x10, [x9, #BE_LEVEL]
    mov w10, #14
    mov w11, #64
    stp w10, w11, [x9, #BE_POS]
    mov w10, #2
    str w10, [x9, #BE_POS+8]
    ADR x0, frame
    ADR x1, plain
    mov w2, #CAP
    ADR x3, be
    ADR x4, emc
    movi d0, #0
    bl _entm_build_be
    LEAVE
test_special:
    ENTER
    ADR x19, special
    mov w28, #0
1:  ldr x20, [x19], #8
    cbz x20, 4f
    mov x0, x20
    bl as_be
    mov w21, w0
    mov x0, x20
    bl show
    subs w22, w0, w21
    cset w0, hs
    cmp w21, #0
    csel w0, w0, wzr, ne
    CHECK "what its block entity's renderer draws", x28
    cbz w21, 1b
    tbnz w22, #31, 1b
    ; the last quads are those, corner by corner
    ADR x23, verts
    add x23, x23, x22, lsl #7
    ADR x24, plain
    lsl w25, w21, #2
    mov w26, #1
2:  mov x0, x23
    mov x1, x24
    bl near
    and w26, w26, w0
    ldp w9, w10, [x23, #EV_U]
    ldp w11, w12, [x24, #EV_U]
    cmp w9, w11
    ccmp w10, w12, #0, eq
    ldr w9, [x23, #EV_LAYER]
    ldr w10, [x24, #EV_LAYER]
    ccmp w9, w10, #0, eq
    csel w26, w26, wzr, eq
    ldrb w9, [x23, #EV_LIGHT]
    ldrb w10, [x24, #EV_LIGHT]
    cmp w9, w10
    csel w26, w26, wzr, eq
    add x23, x23, #EV_SIZE
    add x24, x24, #EV_SIZE
    subs w25, w25, #1
    b.ne 2b
    mov w0, w26
    CHECK "the same as in the world", x28
    add w28, w28, #1
    b 1b
4:  ADR x19, ordinary
5:  ldr x20, [x19], #8
    cbz x20, 6f
    mov x0, x20
    bl show
    ADR x9, verts
    mov w21, #1
51: cbz w0, 52f
    ldr w10, [x9, #EV_LAYER]
    tst w10, #1<<29                     ; LAY_TILE: only the block's own model
    csel w21, w21, wzr, ne
    add x9, x9, #4*EV_SIZE
    sub w0, w0, #1
    b 51b
52: mov w0, w21
    CHECK "nothing on top of its model", x28
    add w28, w28, #1
    b 5b
6:  ADR x19, tinted
    mov w28, #0
7:  ldp x20, x21, [x19], #16
    cbz x20, 9f
    cbnz x21, 71f
    bl map_grass
    mov w21, w0
71: mov x0, x20
    bl show
    cmp w0, #0
    cset w22, gt
    ADR x9, verts                       ; the colour over its light is the tint
    ldr w10, [x9, #EV_COLOR]
    ubfx w11, w21, #16, #8              ; red of ours
    and w12, w10, #255
    cmp w12, w11
    csel w22, w22, wzr, ls
    scvtf s0, w12
    scvtf s1, w11
    fdiv s0, s0, s1                     ; how bright
.irp sh, 8, 0
    ubfx w11, w21, #\sh, #8
  .if \sh == 8
    ubfx w12, w10, #8, #8
  .else
    ubfx w12, w10, #16, #8
  .endif
    scvtf s1, w11
    scvtf s2, w12
    fmul s1, s1, s0
    fabd s1, s1, s2
    FCMPI s1, 2.0
    csel w22, w22, wzr, ls
.endr
    mov w0, w22
    CHECK "the colour a tinted block has without a world", x28
    add w28, w28, #1
    b 7b
9:  LEAVE
; map_grass -> w0 0xRRGGBB in the middle of the colour map
map_grass:
    ENTER 32
    CSTR x0, "assets/minecraft/textures/colormap/grass.png"
    mov x1, sp
    bl _assets_read
    ldr x1, [sp]
    add x2, sp, #8
    add x3, sp, #12
    bl _png_decode
    MOV32 w9, (127*256+127)*4
    add x0, x0, x9
    ldrb w9, [x0]
    ldrb w10, [x0, #1]
    ldrb w0, [x0, #2]
    orr w0, w0, w10, lsl #8
    orr w0, w0, w9, lsl #16
    LEAVE

; box(w0 quads) -> s0-s2 lowest, s3-s5 highest corner in verts
box:
    ADR x9, verts
    lsl w0, w0, #2
    ldr q0, [x9]
    mov v3.16b, v0.16b
1:  cbz w0, 2f
    ldr q1, [x9], #EV_SIZE
    fmin v0.4s, v0.4s, v1.4s
    fmax v3.4s, v3.4s, v1.4s
    sub w0, w0, #1
    b 1b
2:  mov s1, v0.s[1]
    mov s2, v0.s[2]
    mov s4, v3.s[1]
    mov s5, v3.s[2]
    ret
.macro AT text, r, v, c                 ; \r is \v, relative to the camera's \c
    FL s16, \v
    FL s18, \c
    fsub s16, s16, s18
    fabd s16, \r, s16
    FCMPI s16, 0.0001
    cset w0, ls
    fmov d15, d0                        ; box's numbers stay
    stp d0, d1, [sp, #-48]!
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    CHECK "\text", x28
    ldp d2, d3, [sp, #16]
    ldp d4, d5, [sp, #32]
    ldp d0, d1, [sp], #48
.endm
test_items:
    ENTER
    mov w28, #0
1:  mov w0, #DK_ITEM
    bl new
    CSTR x0, "minecraft:stone"
    bl _item_find
    ADR x9, ent
    mov w10, #3
    stp w0, w10, [x9, #EN_STACK]
    ADR x9, want
    str w28, [x9, #DSH_CTX]
    bl frame1
    cmp w0, #6
    cset w0, eq
    CHECK "a block in the hand is six sides, however many there are", x28
    mov w0, #6
    bl box
    ; block/block.json: ground up 3/16 at 1/4, fixed 1/2, the head has none, first person right turned by 45 degrees at 0.4
    cbz w28, 2f
    cmp w28, #5
    b.eq 2f
    cmp w28, #7
    b.eq 3f
    cmp w28, #8
    b.eq 4f
    cmp w28, #4
    b.eq 5f
    b 6f
2:  AT "as large as a block", s0, -0.5, 0.25
    AT "its middle at the display", s1, 65.5, 66.5
    AT "its middle at the display, along z", s5, -7.5, -4.5
    b 6f
3:  AT "on the ground", s0, -0.125, 0.25
    AT "on the ground, up", s1, 66.0625, 66.5
    AT "on the ground, top", s4, 66.3125, 66.5
    b 6f
4:  AT "in a frame", s0, -0.25, 0.25
    AT "in a frame, top", s4, 66.25, 66.5
    b 6f
5:  AT "first person", s3, 0.28284271, 0.25
    AT "first person, top", s4, 66.2, 66.5
6:  add w28, w28, #1
    cmp w28, #10
    b.lo 1b
    ; which way round: the upper half of the item's stairs lies in the east, half a turn away
    CSTR x0, "minecraft:oak_stairs"
    bl _item_find
    ADR x9, ent
    str w0, [x9, #EN_STACK]
    ADR x9, want
    str wzr, [x9, #DSH_CTX]
    bl frame1
    lsl w0, w0, #2
    ADR x9, verts
    mov w19, #0
    mov w20, #1
    FL s2, -0.4                         ; only the top of the upper half, 0
    FL s3, -0.2499
11: cbz w0, 12f
    ldp s0, s1, [x9], #EV_SIZE
    sub w0, w0, #1
    fcmp s1, s2
    b.lt 11b
    add w19, w19, #1
    fcmp s0, s3
    csel w20, w20, wzr, lt
    b 11b
12: cmp w19, #0
    csel w0, w20, wzr, ne
    CHECK "half a turn round", #0
    ADR x9, ent
    str wzr, [x9, #EN_STACK+4]
    bl frame1
    IS "no stack, nothing", 0
    LEAVE

; point(s0 x, s1 y, s2 z of the text, x1 row's T_M; d8 width, d9 height in v8, v9) -> [x0] f32[3], with the polygon offset
; when w2 is 1
point:
    ldp q16, q17, [x1]
    ldp q18, q19, [x1, #32]
    fmov s3, #0.5
    fmov s4, #1.0
    fmsub s3, s8, s3, s4                ; 1 - w / 2
    fadd s0, s0, s3
    fsub s1, s1, s9
    fmla v19.4s, v16.4s, v0.s[0]
    fmla v19.4s, v17.4s, v1.s[0]
    fmla v19.4s, v18.4s, v2.s[0]
    cbz w2, 1f
    FL s3, 0.9999847412
    fmul v19.4s, v19.4s, v3.s[0]
1:  str q19, [x0]
    ret
; corners(x0 f32[4][4], x1 EV*) -> w0 1: a quad with those four corners, in any order
corners:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w23, #1
    mov w21, #0
1:  mov w22, #0
2:  add x0, x19, x21, lsl #4
    add x1, x20, x22, lsl #5
    bl near
    cbnz w0, 3f
    add w22, w22, #1
    cmp w22, #4
    b.lo 2b
    mov w23, #0
3:  add w21, w21, #1
    cmp w21, #4
    b.lo 1b
    mov w0, w23
    LEAVE
; line(x0 cstr, w1 flags) -> w0 quads in hv: the font's own, at 0, 0 of a page of its own
line:
    ENTER
    mov x19, x0
    mov w20, w1
    ADR x0, hv
    mov w1, #HV_N
    mov w2, #4096
    mov w3, #256
    mov w4, #1
    mov w5, #0
    mov w6, #0
    mov x7, #1
    bl _gui_begin
    mov x0, x19
    mov w1, #128
    mov w2, #128
    mov w3, #-1
    mov w4, w20
    bl _text_draw
    ADR x9, _gui
    ldr x9, [x9]
    ADR x10, hv
    sub x9, x9, x10
    mov w10, #4*HV_SIZE
    udiv x0, x9, x10
    LEAVE
; drawn(x0 cstr, w1 number of the line, w2 flags, x3 EV*, x4 row's T_M, s0 indent, w5 polygon offset) -> x0 EV* after it, or 0
drawn:
    ENTER 96
    fmov s10, s0
    str w5, [sp, #84]
    mov x21, x3
    mov x22, x4
    str w2, [sp, #80]
    mov w9, #10
    mul w9, w9, w1
    scvtf s11, w9
    mov w1, w2
    bl line
    mov w23, w0
    ADR x24, hv
    lsr w25, w23, #1                    ; the shadow's
    ldr w9, [sp, #80]
    tst w9, #1
    csel w25, w25, wzr, ne
    mov w28, #1
1:  cbz w23, 9f
    mov w26, #0
2:  mov w9, #HV_SIZE
    umaddl x9, w26, w9, x24
    ldp s0, s1, [x9, #HV_X]
    mov w10, #128
    scvtf s3, w10
    fsub s0, s0, s3
    fsub s1, s1, s3
    fadd s0, s0, s10
    fadd s1, s1, s11
    movi d2, #0
    ldr w9, [sp, #80]
    tbz w9, #0, 3f
    cbnz w25, 3f
    FL s2, 0.03
3:  add x0, sp, x26, lsl #4
    mov x1, x22
    ldr w2, [sp, #84]
    bl point
    add w26, w26, #1
    cmp w26, #4
    b.lo 2b
    mov x0, sp
    mov x1, x21
    bl corners
    and w28, w28, w0
    add x21, x21, #4*EV_SIZE
    add x24, x24, #4*HV_SIZE
    sub w23, w23, #1
    cmp w25, #0
    b.eq 1b
    sub w25, w25, #1
    b 1b
9:  cmp w28, #0
    csel x0, x21, xzr, ne
    LEAVE
; plate(x0 EV*, x1 row's T_M, w2 polygon offset) -> w0 1: the background is there
plate:
    ENTER 64
    mov x19, x0
    mov x20, x1
    mov w22, w2
    fmov s4, #1.0
    fadd s12, s8, s4
    fadd s13, s9, s4
    fmov s14, #-1.0
.irp i, 0, 1, 2, 3
  .if \i & 1
    fmov s0, s12
  .else
    fmov s0, s14
  .endif
  .if \i & 2
    fmov s1, s13
  .else
    fmov s1, s14
  .endif
    FL s2, -0.01
    add x0, sp, #\i*16
    mov x1, x20
    mov w2, w22
    bl point
.endr
    mov x0, sp
    mov x1, x19
    bl corners
    LEAVE

test_text:
    ENTER 16
    ADR x19, t_rows
    mov w28, #0
1:  mov w0, #DK_TEXT
    bl new
    CSTR x0, "Hologram\nof two"
    bl says
    ADR x20, want
    ldp q0, q1, [x19]
    ldp q2, q3, [x19, #32]
    stp q0, q1, [x20]
    stp q2, q3, [x20, #32]
    ldr q0, [x19, #B_POS]
    ldr d1, [x19, #B_POS+16]
    str q0, [x20, #DSH_POS]
    str d1, [x20, #DSH_POS+16]
    and w9, w28, #3                     ; shadow, over everything
    str w9, [x20, #DSH_FLAGS]
    and w10, w28, #1
    str w10, [sp]
    ubfx w10, w28, #1, #1
    str w10, [sp, #4]
    bl frame1
    mov w21, w0
    CSTR x0, "Hologram"
    bl _text_width
    mov w22, w0
    CSTR x0, "of two"
    bl _text_width
    mov w23, w0
    cmp w22, w23
    csel w24, w22, w23, hi
    scvtf s8, w24
    mov w9, #19
    scvtf s9, w9
    ldr w9, [x19, #T_SEEN]
    cbnz w9, 2f
    FRAME FP_FLATQUADS
    add w21, w21, w0
    FRAME FP_TAGQUADS
    adds w0, w21, w0
    cset w0, eq
    CHECK "nothing of a text from behind", x28
    b 8f
2:  ldr w25, [sp, #4]
    ADR x9, frame
    ldr x26, [x9, #FP_FLAT]
    ldr w0, [x9, #FP_FLATQUADS]
    ldr x27, [x9, #FP_TAGS]
    ldr w10, [x9, #FP_TAGQUADS]
    cbz w25, 3f
    cmp w21, #0                         ; over everything: all of it there
    ccmp w0, #0, #0, eq
    ccmp w10, #1, #4, eq
    cset w0, hi
    CHECK "a text over everything", x28
    mov x26, x27
    add x20, x27, #4*EV_SIZE
    ldr w9, [x20, #EV_LAYER]
    ldr w10, [x27, #EV_LAYER]
    and w9, w9, w10
    tst w9, #LAY_BARE
    cset w0, ne
    CHECK "with neither light nor fog", x28
    b 4f
3:  cmp w21, #0
    ccmp w0, #1, #0, ne
    ccmp w10, #0, #0, eq
    cset w0, eq
    CHECK "solid letters, a background that blends", x28
    ADR x20, verts
4:  mov x0, x26
    add x1, x19, #T_M
    eor w2, w25, #1
    bl plate
    CHECK "the background where Horizon draws it", x28
    ldr w0, [x26, #EV_COLOR]
    mov w9, #0x40000000
    cmp w0, w9
    cset w0, eq
    CHECK "the background's colour", x28
.irp n, 0, 1
  .if \n
    CSTR x0, "of two"
    scvtf s0, w23
  .else
    CSTR x0, "Hologram"
    scvtf s0, w22
  .endif
    fsub s0, s8, s0
    fmov s1, #0.5
    fmul s0, s0, s1
    mov w1, #\n
    ldr w2, [sp]
    mov x3, x20
    add x4, x19, #T_M
    eor w5, w25, #1
    bl drawn
    mov x20, x0
    cmp x0, #0
    cset w0, ne
    CHECK "its lines where Horizon draws them", x28
    cbz x20, 8f
.endr
8:  add x19, x19, #T_SIZE
    add w28, w28, #1
    cmp w28, #T_ROWS
    b.lo 1b
    LEAVE

; left_of(x0 EV*) -> s0 the leftmost x of a quad. Leaf
left_of:
    ldr s0, [x0]
.irp i, 1, 2, 3
    ldr s1, [x0, #\i*EV_SIZE]
    fmin s0, s0, s1
.endr
    ret
test_words:
    ENTER
    mov x28, #0
    ; Align: where the first letter of the short line begins. The row's matrix: 0.025 a unit
    mov w20, #0
1:  mov w0, #DK_TEXT
    bl new
    CSTR x0, "HHHHHHHH\nH"
    bl says
    ADR x9, want
    lsl w10, w20, #3                    ; 0, left 8, right 16, both 24
    str w10, [x9, #DSH_FLAGS]
    bl frame1
    IS "nine letters", 9
    ADR x0, verts
    bl left_of
    fmov s8, s0
    ADR x0, verts
    add x0, x0, #8*4*EV_SIZE
    bl left_of
    fsub s8, s0, s8
    CSTR x0, "HHHHHHHH"
    bl _text_width
    mov w21, w0
    CSTR x0, "H"
    bl _text_width
    sub w0, w21, w0
    scvtf s0, w0
    fmov s1, #0.5
    fmul s1, s0, s1
    cmp w20, #0
    fcsel s0, s1, s0, eq
    tst w20, #1
    movi d1, #0
    fcsel s0, s1, s0, ne
    FL s1, 0.025
    fmul s0, s0, s1
    fabd s0, s0, s8
    FCMPI s0, 0.0001
    cset w0, ls
    CHECK "left, right or in the middle", x20
    add w20, w20, #1
    cmp w20, #4
    b.lo 1b
    mov w0, #DK_TEXT
    bl new
    CSTR x0, "HHHH HHHH"
    bl says
    ADR x9, want
    mov w10, #40
    str w10, [x9, #DSH_LINEW]
    bl frame1
    IS "split at the width: no space drawn", 8
    ADR x9, verts
    ldr s0, [x9, #EV_Y]
    ldr s1, [x9, #4*4*EV_SIZE+EV_Y]
    fsub s0, s0, s1
    FL s1, 0.25
    fabd s0, s0, s1
    FCMPI s0, 0.0001
    cset w0, ls
    CHECK "ten units a line", #0
    ADR x9, want
    mov w10, #-5
    str w10, [x9, #DSH_LINEW]
    bl frame1
    IS "no width at all: a letter a line", 8
    ; opacity
    ADR x9, want
    mov w10, #200
    str w10, [x9, #DSH_LINEW]
    mov w10, #40
    str w10, [x9, #DSH_OPAC]
    bl frame1
    IS "nothing solid in a faint text", 0
    FRAME FP_FLATQUADS
    IS "it blends", 9
    ADR x9, frame
    ldr x9, [x9, #FP_FLAT]
    ldr w0, [x9, #4*EV_SIZE+EV_COLOR]
    MOV32 w9, 0x28FFFFFF
    cmp w0, w9
    cset w0, eq
    CHECK "as faint as it is", #0
    ADR x9, want
    mov w10, #25
    str w10, [x9, #DSH_OPAC]
    bl frame1
    FRAME FP_FLATQUADS
    IS "fainter than 0.1 is not there", 1
    ADR x9, want
    mov w10, #4                         ; the background of the options
    str w10, [x9, #DSH_FLAGS]
    str wzr, [x9, #DSH_BACK]
    bl frame1
    ADR x9, frame
    ldr x9, [x9, #FP_FLAT]
    ldr w0, [x9, #EV_COLOR]
    lsr w0, w0, #24
    IS "the plate of the options", 0x55
    ADR x9, want
    str wzr, [x9, #DSH_FLAGS]
    bl frame1
    FRAME FP_FLATQUADS
    IS "no background", 0
    ADR x9, want
    mov w10, #-1
    str w10, [x9, #DSH_OPAC]
    MOV32 w10, 0xFF102030
    str w10, [x9, #DSH_BACK]
    MOV32 w10, 0x002000F0
    str w10, [x9, #DSH_BRIGHT]
    bl frame1
    ADR x9, verts
    ldr w0, [x9, #EV_LIGHT]
    IS "the light it says", 0x2F
    ADR x9, frame
    ldr x9, [x9, #FP_FLAT]
    ldr w0, [x9, #EV_COLOR]
    MOV32 w9, 0xFF302010
    cmp w0, w9
    cset w0, eq
    CHECK "red first", #0
    CSTR x0, ""
    bl says
    bl frame1
    FRAME FP_FLATQUADS
    IS "no text, no background", 0
    ; view_range: 64 blocks times that, times the view scale (1 here)
    mov w0, #DK_TEXT
    bl new
    CSTR x0, "H"
    bl says
    ADR x9, want
    FL s0, 0.05                         ; 3.2 blocks; it is 3.5 and a bit away
    str s0, [x9, #DSH_RANGE]
    bl frame1
    IS "out of its range", 0
    ADR x9, want
    FL s0, 0.056                        ; 3.584; it is 3.544 away
    str s0, [x9, #DSH_RANGE]
    bl frame1
    IS "in its range", 1
    ; the view scale: it is 3.544 blocks away, and in sight up to 0.8 blocks times that
    ADR x9, want
    FL s0, 0.0125
    str s0, [x9, #DSH_RANGE]
    ADR x19, scales
    mov x28, #0
31: ADR x9, opts
    ldr x10, [x19], #8
    str x10, [x9]
    bl frame1
    ldr w9, [x19], #4
    cmp w0, w9
    cset w0, eq
    CHECK "render distance and entity distance", x28
    add w28, w28, #1
    cmp w28, #6
    b.lo 31b
    ADR x9, opts
    str xzr, [x9]
    ADR x9, want
    fmov s0, #1.0
    str s0, [x9, #DSH_RANGE]
    str wzr, [x9, #DSH_FINITE]
    bl frame1
    IS "no numbers, nothing", 0
    ADR x9, asked
    ldp s0, s1, [x9]
    ADR x9, emc
    ldp s2, s3, [x9]
    fcmp s0, s2
    fccmp s1, s3, #0, eq
    cset w0, eq
    CHECK "the camera's angles", #0
    LEAVE

; First come, first drawn, whatever order they are asked in
test_order:
    ENTER
    mov w0, #DK_TEXT
    bl new
    CSTR x0, "H"
    bl says
    ADR x19, want
    bl start
    ADR x20, orders
    mov w21, #7
1:  ldrb w9, [x20], #1
    str x9, [x19, #DSH_ORDER]
    orr w10, w9, #0xFF000000
    str w10, [x19, #DSH_BACK]
    mov w10, #40
    str w10, [x19, #DSH_OPAC]
    ubfx w10, w9, #0, #1                ; the odd ones over everything
    lsl w10, w10, #1
    str w10, [x19, #DSH_FLAGS]
    bl look
    subs w21, w21, #1
    b.ne 1b
    bl finish
    FRAME FP_FLATQUADS
    IS "the even ones", 6
    FRAME FP_TAGQUADS
    IS "the odd ones", 8
    ADR x9, frame
    ldr x20, [x9, #FP_FLAT]
    ldr x21, [x9, #FP_TAGS]
    mov w22, #1
    mov w23, #0
.irp n, 2, 8, 200
    ldrb w9, [x20, #EV_COLOR+2]
    cmp w9, #\n
    csel w22, w22, wzr, eq
    add x20, x20, #2*4*EV_SIZE
.endr
.irp n, 1, 3, 5, 9
    ldrb w9, [x21, #EV_COLOR+2]
    cmp w9, #\n
    csel w22, w22, wzr, eq
    add x21, x21, #2*4*EV_SIZE
.endr
    mov w0, w22
    CHECK "in the order they came", #0
    bl start
    bl finish
    FRAME FP_FLATQUADS
    IS "gone in the next frame", 0
    ; more than there is room for
    bl start
    mov w21, #3000
2:  mov w9, w21
    str x9, [x19, #DSH_ORDER]
    bl look
    subs w21, w21, #1
    b.ne 2b
    bl finish
    FRAME FP_FLATQUADS
    mov w20, w0
    FRAME FP_TAGQUADS
    add w0, w0, w20
    IS "no more than fit", 1024
    LEAVE
.section __TEXT,__const
.p2align 2
scales:                                 ; entity distance, render distance, seen. Scale by hand: clamp(rd / 8, 1, 2.5) * ed
    .float 1.7
    .long 20, 0                         ; 4.25: 3.4 blocks
    .float 1.8
    .long 20, 1                         ; 4.5: 3.6
    .float 1.8
    .long 40, 1                         ; no more than 2.5
    .float 1.7
    .long 40, 0
    .float 4.5
    .long 2, 1                          ; no less than 1
    .float 4.4
    .long 2, 0
orders: .byte 9, 2, 5, 200, 1, 8, 3
.text

test_around:
    ENTER
    ; the shadow, half a block wide each way on a floor at 64
    mov w0, #DK_BLOCK
    bl new
    CSTR x0, "minecraft:stone"
    bl _st_find
    ADR x9, floor
    str w0, [x9]
    ADR x19, want
    str w0, [x19, #DSH_STATE]
    mov w9, #64
    scvtf d0, w9
    str d0, [x19, #DSH_POS+8]
    ADR x9, eo
    mov w10, #1
    str w10, [x9]
    bl frame1
    FRAME FP_FLATQUADS
    IS "no radius, no shadow", 0
    fmov s0, #0.5
    str s0, [x19, #DSH_SRAD]
    bl frame1
    FRAME FP_FLATQUADS
    IS "a shadow over four blocks", 4
    fmov s0, #2.0
    str s0, [x19, #DSH_SRAD]
    bl frame1
    FRAME FP_FLATQUADS
    IS "a larger one", 16
    mov w9, #100
    scvtf s0, w9
    str s0, [x19, #DSH_SRAD]
    bl frame1
    FRAME FP_FLATQUADS
    IS "32 at most", 4096
    str wzr, [x19, #DSH_SSTR]
    bl frame1
    FRAME FP_FLATQUADS
    IS "of no strength", 0
    ; the next entity has its own
    fmov s0, #1.0
    str s0, [x19, #DSH_SSTR]
    str s0, [x19, #DSH_SRAD]
    bl start
    bl look
    ADR x9, ent
    ADR x10, types
    ldr w10, [x10, #DK_TEXT*4]
    str w10, [x9, #EN_TYPE]
    str xzr, [x19, #DSH_TEXT]
    str wzr, [x19, #DSH_FINITE]
    bl look
    bl finish
    FRAME FP_FLATQUADS
    IS "and nothing of one that is not in view", 4
    ADR x9, eo
    str wzr, [x9]
.ifdef FP_GLOW
    ; the outline
    ADR x0, glows
    bl _entm_set_glow
    mov w0, #DK_BLOCK
    bl new
    CSTR x0, "minecraft:stone"
    bl _st_find
    str w0, [x19, #DSH_STATE]
    ADR x20, glow
    mov w9, #-1
    str w9, [x20]
    MOV32 w9, 0x102030
    str w9, [x19, #DSH_GLOW]
    bl frame1
    FRAME FP_GLOWQUADS
    IS "a colour alone does not glow", 0
    MOV32 w9, 0xAABBCC
    str w9, [x20]
    bl frame1
    mov w21, w0
    FRAME FP_GLOWQUADS
    cmp w0, w21
    cset w0, eq
    CHECK "all of it glows", #0
    ADR x9, frame
    ldr x9, [x9, #FP_GLOW]
    ldr w0, [x9, #EV_COLOR]
    MOV32 w9, 0xFF302010
    cmp w0, w9
    cset w0, eq
    CHECK "in its own colour", #0
    mov w9, #-1
    str w9, [x19, #DSH_GLOW]
    bl frame1
    ADR x9, frame
    ldr x9, [x9, #FP_GLOW]
    ldr w0, [x9, #EV_COLOR]
    MOV32 w9, 0xFFCCBBAA
    cmp w0, w9
    cset w0, eq
    CHECK "or its team's", #0
    mov w0, #DK_TEXT
    bl new
    CSTR x0, "H"
    bl says
    bl frame1
    FRAME FP_GLOWQUADS
    IS "never a text", 0
    mov x0, #0
    bl _entm_set_glow
.endif
    LEAVE

FN _main
    ENTER
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbnz w0, 8f
    bl _assets_open
    cbnz w0, 8f
    bl _model_init
    cbnz w0, 8f
    bl _gui_open
    bl _text_open
    bl _entm_init
    cbnz w0, 8f
    ADR x0, _model_item
    ADR x1, _model_quads
    ADR x2, _model_tint_rgb
    bl _entm_set_models
    ADR x19, types
    CSTR x0, "minecraft:text_display"
    bl _ent_find
    str w0, [x19, #DK_TEXT*4]
    CSTR x0, "minecraft:block_display"
    bl _ent_find
    str w0, [x19, #DK_BLOCK*4]
    CSTR x0, "minecraft:item_display"
    bl _ent_find
    str w0, [x19, #DK_ITEM*4]
    ADR x9, eo
    mov w10, #0x55
    str w10, [x9, #4]                   ; EO_BACK
    ADR x9, frame
    ADR x10, cam
    ldr q0, [x10]
    ldr d1, [x10, #16]
    str q0, [x9, #FP_CAMX]
    str d1, [x9, #FP_CAMZ]
    bl test_blocks
    bl test_special
    bl test_items
    bl test_text
    bl test_words
    bl test_order
    bl test_around
    ADR x9, worst
    ldr s0, [x9]
    fcvt d0, s0
    sub sp, sp, #16
    str d0, [sp]
    CSTR x0, "worst corner %.2e\n"
    bl _printf
    add sp, sp, #16
    CSTR x0, "entdisp"
    bl _t_done
    LEAVE
8:  CSTR x0, "SKIP entdisp: needs the game's jar and build/pack/26.4.1.pack"
    bl _puts
    mov w0, #0
    LEAVE
