; Block table, boxes and names against values typed in by hand.
;   tools/t.sh blocks pack world
.include "test.inc"
.include "testold.inc"
.include "parity.inc"

.section __DATA,__const
.p2align 3
; All names in id order
names:
.macro N s
    .section __TEXT,__cstring,cstring_literals
Ln\@: .asciz "\s"
    .section __DATA,__const
    .quad Ln\@
.endm
.irp s, air,stone,grass_block,dirt,cobblestone,oak_planks,bedrock,water,sand,gravel,oak_log,oak_leaves,glass,coal_ore,iron_ore,gold_ore,diamond_ore,redstone_ore,lapis_ore,sandstone,snow_block,ice,clay,deepslate,lava,bricks,stone_bricks,torch,short_grass,dandelion,poppy,cactus,oak_slab,glowstone,crafting_table,white_wool,red_wool,blue_wool,green_wool,yellow_wool,birch_log,birch_leaves,spruce_log,spruce_leaves
    N "minecraft:\s"
.endr
    N "horizon_asm:snowy_grass"
.irp s, snow,obsidian,bookshelf,copper_ore,pumpkin
    N "minecraft:\s"
.endr

; Flag bit, then the set of ids that have it (bit n = id n)
.set LEAVES, (1<<11)|(1<<41)|(1<<43)
.set PLANTS, (1<<28)|(1<<29)|(1<<30)
.set LIQUIDS, (1<<7)|(1<<24)
.set ALL, (1<<50)-1
.set NOTFULL, 1|LIQUIDS|LEAVES|PLANTS|(1<<12)|(1<<21)|(1<<27)|(1<<31)|(1<<32)|(1<<45)
flag_sets:
    .quad BF_SOLID,       ALL & ~(1|LIQUIDS|PLANTS|(1<<27)|(1<<45))
    .quad BF_OPAQUE,      ALL & ~(NOTFULL)
    .quad BF_LIQUID,      LIQUIDS
    .quad BF_REPLACEABLE, 1|LIQUIDS|(1<<28)|(1<<45)
    .quad BF_SELECTABLE,  ALL & ~(1|LIQUIDS)
    .quad BF_SUPPORT,     PLANTS|(1<<27)|(1<<31)|(1<<45)
    .quad BF_SAMECULL,    LIQUIDS|(1<<12)|(1<<21)
    .quad 0

.p2align 2
hardness:
    .float 0, 1.5, 0.6, 0.5, 2, 2, -1, 100, 0.5, 0.6
    .float 2, 0.2, 0.3, 3, 3, 3, 3, 3, 3, 0.8
    .float 0.2, 0.5, 0.6, 3, 100, 2, 1.5, 0, 0, 0
    .float 0, 0.4, 2, 0.3, 2.5, 0.8, 0.8, 0.8, 0.8, 0.8
    .float 2, 0.2, 2, 0.2, 0.6, 0.1, 50, 1.5, 3, 1

.section __TEXT,__const
light:
    .byte 0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,15,0,0,14,0,0
    .byte 0,0,0,15,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,0,0
opacity:
    .byte 0,15,15,15,15,15,15,1,15,15
    .byte 15,1,0,15,15,15,15,15,15,15
    .byte 15,1,15,15,1,15,15,0,0,0
    .byte 0,0,0,15,15,15,15,15,15,15
    .byte 15,1,15,1,15,0,15,15,15,15
layer:                              ; 0 opaque, 1 cutout, 2 translucent
    .byte 0,0,0,0,0,0,0,2,0,0
    .byte 0,1,1,0,0,0,0,0,0,0
    .byte 0,2,0,0,0,0,0,1,1,1
    .byte 1,1,0,0,0,0,0,0,0,0
    .byte 0,1,0,1,0,0,0,0,0,0
shape:
    .byte 0,1,1,1,1,1,1,5,1,1
    .byte 1,1,1,1,1,1,1,1,1,1
    .byte 1,1,1,1,5,1,1,4,2,2
    .byte 2,6,3,1,1,1,1,1,1,1
    .byte 1,1,1,1,1,7,1,1,1,1
tint:
    .byte 0,0,1,0,0,0,0,3,0,0
    .byte 0,2,0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0,1,0
    .byte 0,0,0,0,0,0,0,0,0,0
    .byte 0,4,0,5,0,0,0,0,0,0
height:
    .byte 0,16,16,16,16,16,16,14,16,16
    .byte 16,16,16,16,16,16,16,16,16,16
    .byte 16,16,16,16,14,16,16,10,13,10
    .byte 10,16,8,16,16,16,16,16,16,16
    .byte 16,16,16,16,16,2,16,16,16,16
; Textures: down, up, north, south, west, east
tex:
.macro T6 t
    .byte \t, \t, \t, \t, \t, \t
.endm
.macro T3 dn, up, side
    .byte \dn, \up, \side, \side, \side, \side
.endm
    T6 0
    T6 T_STONE
    T3 T_DIRT, T_GRASS_TOP, T_GRASS_SIDE
    T6 T_DIRT
    T6 T_COBBLESTONE
    T6 T_OAK_PLANKS
    T6 T_BEDROCK
    T6 T_WATER
    T6 T_SAND
    T6 T_GRAVEL
    T3 T_OAK_LOG_TOP, T_OAK_LOG_TOP, T_OAK_LOG_SIDE
    T6 T_OAK_LEAVES
    T6 T_GLASS
    T6 T_COAL_ORE
    T6 T_IRON_ORE
    T6 T_GOLD_ORE
    T6 T_DIAMOND_ORE
    T6 T_REDSTONE_ORE
    T6 T_LAPIS_ORE
    T3 T_SANDSTONE_BOTTOM, T_SANDSTONE_TOP, T_SANDSTONE_SIDE
    T6 T_SNOW
    T6 T_ICE
    T6 T_CLAY
    T3 T_DEEPSLATE_TOP, T_DEEPSLATE_TOP, T_DEEPSLATE_SIDE
    T6 T_LAVA
    T6 T_BRICKS
    T6 T_STONE_BRICKS
    T6 T_TORCH
    T6 T_SHORT_GRASS
    T6 T_DANDELION
    T6 T_POPPY
    T3 T_CACTUS_BOTTOM, T_CACTUS_TOP, T_CACTUS_SIDE
    T3 T_OAK_PLANKS, T_OAK_PLANKS, T_SLAB_SIDE
    T6 T_GLOWSTONE
    .byte T_OAK_PLANKS, T_CRAFTING_TOP, T_CRAFTING_FRONT, T_CRAFTING_SIDE, T_CRAFTING_FRONT, T_CRAFTING_SIDE
    T6 T_WHITE_WOOL
    T6 T_RED_WOOL
    T6 T_BLUE_WOOL
    T6 T_GREEN_WOOL
    T6 T_YELLOW_WOOL
    T3 T_BIRCH_LOG_TOP, T_BIRCH_LOG_TOP, T_BIRCH_LOG_SIDE
    T6 T_BIRCH_LEAVES
    T3 T_SPRUCE_LOG_TOP, T_SPRUCE_LOG_TOP, T_SPRUCE_LOG_SIDE
    T6 T_SPRUCE_LEAVES
    T3 T_DIRT, T_SNOW, T_SNOWY_GRASS_SIDE
    T6 T_SNOW
    T6 T_OBSIDIAN
    T3 T_OAK_PLANKS, T_OAK_PLANKS, T_BOOKSHELF
    T6 T_COPPER_ORE
    .byte T_PUMPKIN_TOP, T_PUMPKIN_TOP, T_PUMPKIN_FACE, T_PUMPKIN_SIDE, T_PUMPKIN_SIDE, T_PUMPKIN_SIDE

; Boxes: function (0 collision, 1 outline), id, x, y, z, expected count, then the six doubles
.macro BOX fn, id, x, y, z, n, a=0, b=0, c=0, d=0, e=0, f=0
    .long \fn, \id, \x, \y, \z, \n
    .double \a, \b, \c, \d, \e, \f
.endm
.p2align 3
box_rows:
    BOX 0, B_STONE, 0, 0, 0, 1,  0.0, 0.0, 0.0, 1.0, 1.0, 1.0
    BOX 0, B_STONE, -3, 64, 5, 1,  -3.0, 64.0, 5.0, -2.0, 65.0, 6.0
    BOX 1, B_STONE, -3, -64, 5, 1,  -3.0, -64.0, 5.0, -2.0, -63.0, 6.0
    BOX 0, B_GLASS, 1, 2, 3, 1,  1.0, 2.0, 3.0, 2.0, 3.0, 4.0
    BOX 0, B_OAK_LEAVES, 1, 2, 3, 1,  1.0, 2.0, 3.0, 2.0, 3.0, 4.0
    BOX 0, B_OAK_SLAB, -1, 319, -16, 1,  -1.0, 319.0, -16.0, 0.0, 319.5, -15.0
    BOX 1, B_OAK_SLAB, -1, 319, -16, 1,  -1.0, 319.0, -16.0, 0.0, 319.5, -15.0
    BOX 0, B_CACTUS, -1, -64, 30000000, 1,  -0.9375, -64.0, 30000000.0625, -0.0625, -63.0625, 30000000.9375
    BOX 1, B_CACTUS, -1, -64, 30000000, 1,  -0.9375, -64.0, 30000000.0625, -0.0625, -63.0, 30000000.9375
    BOX 1, B_STONE, -2147483648, 0, 2147483647, 1,  -2147483648.0, 0.0, 2147483647.0, -2147483647.0, 1.0, 2147483648.0
    BOX 1, B_TORCH, 10, 20, 30, 1,  10.375, 20.0, 30.375, 10.625, 20.625, 30.625
    BOX 1, B_DANDELION, 0, 0, 0, 1,  0.3125, 0.0, 0.3125, 0.6875, 0.625, 0.6875
    BOX 1, B_POPPY, -1, 0, -1, 1,  -0.6875, 0.0, -0.6875, -0.3125, 0.625, -0.3125
    BOX 1, B_SHORT_GRASS, 0, 0, 0, 1,  0.125, 0.0, 0.125, 0.875, 0.8125, 0.875
    BOX 1, B_SNOW, 4, 5, 6, 1,  4.0, 5.0, 6.0, 5.0, 5.125, 7.0
    BOX 0, B_AIR, 0, 0, 0, 0
    BOX 1, B_AIR, 0, 0, 0, 0
    BOX 0, B_WATER, 0, 0, 0, 0
    BOX 1, B_WATER, 0, 0, 0, 0
    BOX 1, B_LAVA, 0, 0, 0, 0
    BOX 0, B_TORCH, 0, 0, 0, 0
    BOX 0, B_SNOW, 0, 0, 0, 0
    BOX 0, B_SHORT_GRASS, 0, 0, 0, 0
    BOX 0, 60000, 0, 0, 0, 0
    BOX 1, 65535, 0, 0, 0, 0
    BOX 1, -1, 0, 0, 0, 0
box_end:

; Checks one byte field of the record x20 against table[x19]
.macro BYTE what, field, table
    ADR x9, \table
    ldrb w9, [x9, x19]
    ldrb w10, [x20, #\field]
    cmp w9, w10
    cset x0, eq
    CHECK "\what", x19
.endm

FN _main
    ENTER 64
    bl _o_init
    mov x19, #0                     ; id
    ADR x20, _block_props           ; its record
1:  BYTE "shape", BP_SHAPE, shape
    BYTE "light", BP_LIGHT, light
    BYTE "opacity", BP_OPACITY, opacity
    BYTE "layer", BP_LAYER, layer
    BYTE "tint", BP_TINT, tint
    BYTE "height", BP_HEIGHT, height
    ADR x9, hardness
    ldr w9, [x9, x19, lsl #2]
    ldr w10, [x20, #BP_HARD]
    cmp w9, w10
    cset x0, eq
    CHECK "hardness", x19
    MOV32 w9, 0x3f19999a            ; 0.6
    MOV32 w10, 0x3f7ae148           ; 0.98
    cmp x19, #B_ICE
    csel w9, w10, w9, eq
    ldr w10, [x20, #BP_FRICTION]
    cmp w9, w10
    cset x0, eq
    CHECK "friction", x19
    ADR x0, tex
    mov w9, #6
    madd x0, x19, x9, x0
    add x1, x20, #BP_TEX
    mov x2, #6
    bl _memcmp
    cmp w0, #0
    cset x0, eq
    CHECK "textures", x19

    ADR x21, flag_sets
    mov w22, #0                     ; expected flags
2:  ldp x9, x10, [x21], #16
    cbz x9, 3f
    lsr x10, x10, x19
    tst x10, #1
    csel w9, w9, wzr, ne
    orr w22, w22, w9
    b 2b
3:  ldr w9, [x20, #BP_FLAGS]
    cmp w9, w22
    cset x0, eq
    CHECK "flags", x19

    ; Name in the record, name to id
    ADR x21, names
    ldr x21, [x21, x19, lsl #3]
    mov x0, x21
    ldr x1, [x20, #BP_NAME]
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "name", x19
    mov x0, x21
    CKCALL _block_by_name
    bl _o_id                        ; another state of the block for leaves
    cmp w0, w19
    cset x0, eq
    CHECK "by name", x19

    ; Exactly the solid blocks collide, exactly the selectable ones have an outline
    mov x0, sp
    ADR x9, _old_state
    ldrh w1, [x9, x19, lsl #1]
    mov w2, #0
    mov w3, #0
    mov w4, #0
    CKCALL _block_boxes
    ubfx w9, w22, #0, #1            ; BF_SOLID
    cmp w0, w9
    cset x0, eq
    CHECK "solid has a box", x19
    mov x0, sp
    ADR x9, _old_state
    ldrh w1, [x9, x19, lsl #1]
    mov w2, #0
    mov w3, #0
    mov w4, #0
    CKCALL _block_outline
    ubfx w9, w22, #4, #1            ; BF_SELECTABLE
    cmp w0, w9
    cset x0, eq
    CHECK "selectable has an outline", x19
    add x20, x20, #BP_SIZE
    add x19, x19, #1
    cmp x19, #50
    b.ne 1b

    ; Boxes. The upper halves of the integer arguments hold garbage on purpose.
    ADR x19, box_rows
    mov x20, #0
4:  movi v0.16b, #0x77              ; canary, must survive a 0 result
    stp q0, q0, [sp]
    str q0, [sp, #32]
    ldp w21, w1, [x19]
    ldp w2, w3, [x19, #8]
    ldr w4, [x19, #16]
    cmp w1, #NUM_BLOCKS
    b.hs 41f
    ADR x9, _old_state
    ldrh w1, [x9, w1, uxtw #1]
41: movk x1, #0xdead, lsl #48
    movk x2, #0xdead, lsl #48
    movk x3, #0xdead, lsl #48
    movk x4, #0xdead, lsl #48
    mov x0, sp
    cbnz w21, 5f
    CKCALL _block_boxes
    b 6f
5:  CKCALL _block_outline
6:  ldr w22, [x19, #20]
    cmp w0, w22
    cset x0, eq
    CHECK "box count", x20
    mov x0, sp
    cbz w22, 7f
    add x1, x19, #24
    mov x2, #48
    bl _memcmp
    cmp w0, #0
    cset x0, eq
    CHECK "box values", x20
    b 8f
7:  ldp x9, x10, [sp]
    MOV64 x11, 0x7777777777777777
    cmp x9, x11
    ccmp x10, x11, #0, eq
    cset x0, eq
    CHECK "no box, nothing written", x20
8:  add x20, x20, #1
    add x19, x19, #72
    ADR x9, box_end
    cmp x19, x9
    b.ne 4b

    ; Names that must not match
.macro NONAME s
    CSTR x0, "\s"
    CKCALL _block_by_name
    cmn w0, #1
    cset x0, eq
    CHECK "unknown name \s", #0
.endm
    NONAME ""
    NONAME "stone"
    NONAME "minecraft:ston"
    NONAME "minecraft:stone_"
    NONAME "minecraft:snowy_grass"
    bl test_pack
    bl test_boxes
    bl test_hides
    CSTR x0, "blocks"
    bl _t_done
    LEAVE

; The typed-in tables of our first blocks against the data pack
test_pack:
    ENTER
    mov x19, #0
1:  ADR x9, _old_state
    ldrh w20, [x9, x19, lsl #1]
    STATEREC 21, 20, 9
    ADR x9, hardness
    ldr s0, [x9, x19, lsl #2]
    ldr s1, [x21, #ST_HARD]
    fcmp s0, s1
    cset x0, eq
    CHECK "hardness in the pack", x19
    ADR x9, light
    ldrb w9, [x9, x19]
    ldrb w10, [x21, #ST_LIGHT]
    cmp w9, w10
    cset x0, eq
    CHECK "light in the pack", x19
    ADR x9, opacity
    ldrb w9, [x9, x19]
    ldrb w10, [x21, #ST_DAMP]
    cmp w9, w10
    cset x0, eq
    CHECK "dampening in the pack", x19
    add x19, x19, #1
    cmp x19, #NUM_BLOCKS
    b.ne 1b
    LEAVE

; Every state: at most BOX_MAX boxes, none empty, within a block and a half around the cell
test_boxes:
    ENTER 2*BOX_MAX*48
    mov w19, #0
    mov w24, #0                     ; the most boxes
    mov w25, #0                     ; states with several
1:  mov w20, #0
2:  mov x0, sp
    mov w1, w19
    mov w2, #0
    mov w3, #0
    mov w4, #0
    cbnz w20, 3f
    CKCALL _block_boxes
    b 4f
3:  CKCALL _block_outline
4:  mov w21, w0
    cmp w21, w24
    csel w24, w21, w24, hi
    cmp w21, #1
    cinc w25, w25, hi
    cmp w21, #BOX_MAX
    cset x0, ls
    CHECK "number of boxes", x19
    mov x22, sp
    fmov d16, #-0.5
    fmov d17, #1.5
5:  cbz w21, 7f
    mov w0, #1
.irp o, 0, 8, 16
    ldr d0, [x22, #\o]
    ldr d1, [x22, #\o+24]
    fcmp d0, d1
    csel w0, w0, wzr, mi
    fcmp d0, d16
    csel w0, w0, wzr, ge
    fcmp d1, d17
    csel w0, w0, wzr, ls
.endr
    uxtw x0, w0
    CHECK "a box", x19
    add x22, x22, #48
    sub w21, w21, #1
    b 5b
7:  add w20, w20, #1
    cmp w20, #2
    b.ne 2b
    add w19, w19, #1
    ADR x9, _st_count
    ldr w9, [x9]
    cmp w19, w9
    b.ne 1b
    stp x24, x25, [sp]
    CSTR x0, "  up to %ld boxes, %ld shapes with several\n"
    bl _printf
    ; Stairs: two boxes that fill three quarters
    CSTR x0, "minecraft:oak_stairs[facing=east,half=bottom,shape=straight]"
    bl _st_find
    mov w1, w0
    mov x0, sp
    mov w2, #-7
    mov w3, #70
    mov w4, #9
    CKCALL _block_boxes
    mov w20, w0
    cmp w0, #2
    cset x0, eq
    CHECK "stairs are two boxes", #0
    movi d3, #0
    mov x9, sp
8:  ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    ldp d4, d5, [x9, #24]
    ldr d6, [x9, #40]
    fsub d4, d4, d0
    fsub d5, d5, d1
    fsub d6, d6, d2
    fmul d4, d4, d5
    fmadd d3, d4, d6, d3
    add x9, x9, #48
    subs w20, w20, #1
    b.ne 8b
    fmov d0, #0.75
    fcmp d0, d3
    cset x0, eq
    CHECK "volume of stairs", #0
    ; A fence post is one and a half high to walk into, and one to look at
    CSTR x0, "minecraft:oak_fence"
    bl _st_find
    mov w19, w0
    mov w1, w0
    mov x0, sp
    mov w2, #0
    mov w3, #0
    mov w4, #0
    CKCALL _block_boxes
    ldr d0, [sp, #32]
    fmov d1, #1.5
    fcmp d0, d1
    cset x0, eq
    CHECK "a fence is 1.5 high", #0
    mov x0, sp
    mov w1, w19
    mov w2, #0
    mov w3, #0
    mov w4, #0
    CKCALL _block_outline
    ldr d0, [sp, #32]
    fmov d1, #1.0
    fcmp d0, d1
    cset x0, eq
    CHECK "its outline is 1 high", #0
    LEAVE

; Faces that a neighbour hides, by the rules of Block.shouldRenderFace
.macro HIDES a, b, face, want
    CSTR x0, "minecraft:\a"
    bl _st_find
    mov w19, w0
    CSTR x0, "minecraft:\b"
    bl _st_find
    mov w1, w0
    mov w0, w19
    mov w2, #\face
    CKCALL _st_hides
    cmp w0, #\want
    cset x0, eq
    CHECK "\a next to \b", #\face
.endm
test_hides:
    ENTER
    HIDES "stone", "stone", FACE_NORTH, 1
    HIDES "stone", "air", FACE_NORTH, 0
    HIDES "stone", "glass", FACE_NORTH, 0
    HIDES "glass", "glass", FACE_UP, 1
    HIDES "glass", "stone", FACE_UP, 1
    HIDES "oak_leaves", "oak_leaves", FACE_UP, 0
    HIDES "stone", "oak_slab[type=bottom]", FACE_UP, 1
    HIDES "stone", "oak_slab[type=bottom]", FACE_DOWN, 0
    HIDES "stone", "oak_slab[type=bottom]", FACE_NORTH, 0
    HIDES "oak_slab[type=bottom]", "oak_slab[type=bottom]", FACE_NORTH, 1
    HIDES "oak_slab[type=bottom]", "oak_slab[type=top]", FACE_NORTH, 0
    HIDES "oak_slab[type=bottom]", "stone", FACE_DOWN, 1
    HIDES "oak_slab[type=top]", "oak_stairs[half=top,facing=north]", FACE_WEST, 1
    HIDES "stone", "oak_stairs[facing=east,half=bottom,shape=straight]", FACE_WEST, 1
    HIDES "stone", "oak_stairs[facing=east,half=bottom,shape=straight]", FACE_EAST, 0
    LEAVE
