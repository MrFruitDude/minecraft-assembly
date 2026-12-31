; Block states: tables made from the data pack at start, block boxes, and the 50 blocks of the first version.
;
; Everything in the world is a vanilla block state id (u16). Its properties are the ST record of the pack
; (_st_rec, or the STATEREC macro). Loops over many cells use _st_fast, one u32 per state (FS_*).
; _old_state and FS_OLD connect states with the small OB_* ids that the generator, the picker, script
; commands and the built-in shapes of the mesher still use.
;
; The tables are written once by _blocks_init, and by _st_set_render before the first section is meshed.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"

.globl _st_base, _st_fast, _st_count, _old_state, _sh_faces
.zerofill __DATA,__common,_st_base,8,3      ; ST records
.zerofill __DATA,__common,_st_fast,8,3      ; u32 per state
.zerofill __DATA,__common,_sh_faces,8,3     ; per shape and face, u16[16]: which 1/16 cells of the block's side it covers
.zerofill __DATA,__common,_st_count,4,2
.zerofill __DATA,__common,_old_state,128,4      ; room for 64, terrain.s loads it as a whole
.zerofill __DATA,__bss,shapes,8,3
.zerofill __DATA,__bss,boxes,8,3

.section __DATA,__const
.p2align 3
.globl _block_props
_block_props:

.set blk_next, 0
; One block. Must be used in id order.
.macro BLK id, name, flags, shape, light, opac, layer, down, up, north, south, west, east, tint, height, hard, fric
.if \id - blk_next
    .error "block table out of order at \name"
.endif
.set blk_next, blk_next + 1
    .section __TEXT,__cstring,cstring_literals
Lname\@: .asciz "\name"
    .section __DATA,__const
    .long \flags
    .byte \shape, \light, \opac, \layer
    .byte \down, \up, \north, \south, \west, \east
    .byte \tint, \height
    .float \hard
    .float \fric
    .quad Lname\@
.endm
; Full opaque cube with one texture for the sides
.macro CUBE id, name, down, up, side, hard, tint=TINT_NONE, light=0
    BLK \id, "\name", BF_SOLID|BF_OPAQUE|BF_SELECTABLE, SH_CUBE, \light, 15, RL_OPAQUE, \down, \up, \side, \side, \side, \side, \tint, 16, \hard, 0.6
.endm
; Full opaque cube with one texture
.macro CUBE1 id, name, tex, hard, light=0
    CUBE \id, "\name", \tex, \tex, \tex, \hard, TINT_NONE, \light
.endm
; Full cube one can see through
.macro CLEAR id, name, tex, flags, opac, layer, tint, hard, fric
    BLK \id, "\name", BF_SOLID|BF_SELECTABLE|\flags, SH_CUBE, 0, \opac, \layer, \tex, \tex, \tex, \tex, \tex, \tex, \tint, 16, \hard, \fric
.endm
.macro LIQUID id, name, tex, light, layer, tint
    BLK \id, "\name", BF_LIQUID|BF_REPLACEABLE|BF_SAMECULL, SH_LIQUID, \light, 1, \layer, \tex, \tex, \tex, \tex, \tex, \tex, \tint, 14, 100.0, 0.6
.endm
; Small thing standing on the block below: no collision, breaks at once
.macro PLANT id, name, shape, tex, flags, light, tint, height
    BLK \id, "\name", BF_SELECTABLE|BF_SUPPORT|\flags, \shape, \light, 0, RL_CUTOUT, \tex, \tex, \tex, \tex, \tex, \tex, \tint, \height, 0.0, 0.6
.endm

BLK    OB_AIR, "minecraft:air", BF_REPLACEABLE, SH_NONE, 0, 0, RL_OPAQUE, 0, 0, 0, 0, 0, 0, TINT_NONE, 0, 0.0, 0.6
CUBE1  OB_STONE, "minecraft:stone", T_STONE, 1.5
CUBE   OB_GRASS_BLOCK, "minecraft:grass_block", T_DIRT, T_GRASS_TOP, T_GRASS_SIDE, 0.6, TINT_GRASS
CUBE1  OB_DIRT, "minecraft:dirt", T_DIRT, 0.5
CUBE1  OB_COBBLESTONE, "minecraft:cobblestone", T_COBBLESTONE, 2.0
CUBE1  OB_OAK_PLANKS, "minecraft:oak_planks", T_OAK_PLANKS, 2.0
CUBE1  OB_BEDROCK, "minecraft:bedrock", T_BEDROCK, -1.0
LIQUID OB_WATER, "minecraft:water", T_WATER, 0, RL_TRANS, TINT_WATER
CUBE1  OB_SAND, "minecraft:sand", T_SAND, 0.5
CUBE1  OB_GRAVEL, "minecraft:gravel", T_GRAVEL, 0.6
CUBE   OB_OAK_LOG, "minecraft:oak_log", T_OAK_LOG_TOP, T_OAK_LOG_TOP, T_OAK_LOG_SIDE, 2.0
CLEAR  OB_OAK_LEAVES, "minecraft:oak_leaves", T_OAK_LEAVES, 0, 1, RL_CUTOUT, TINT_FOLIAGE, 0.2, 0.6
CLEAR  OB_GLASS, "minecraft:glass", T_GLASS, BF_SAMECULL, 0, RL_CUTOUT, TINT_NONE, 0.3, 0.6
CUBE1  OB_COAL_ORE, "minecraft:coal_ore", T_COAL_ORE, 3.0
CUBE1  OB_IRON_ORE, "minecraft:iron_ore", T_IRON_ORE, 3.0
CUBE1  OB_GOLD_ORE, "minecraft:gold_ore", T_GOLD_ORE, 3.0
CUBE1  OB_DIAMOND_ORE, "minecraft:diamond_ore", T_DIAMOND_ORE, 3.0
CUBE1  OB_REDSTONE_ORE, "minecraft:redstone_ore", T_REDSTONE_ORE, 3.0
CUBE1  OB_LAPIS_ORE, "minecraft:lapis_ore", T_LAPIS_ORE, 3.0
CUBE   OB_SANDSTONE, "minecraft:sandstone", T_SANDSTONE_BOTTOM, T_SANDSTONE_TOP, T_SANDSTONE_SIDE, 0.8
CUBE1  OB_SNOW_BLOCK, "minecraft:snow_block", T_SNOW, 0.2
CLEAR  OB_ICE, "minecraft:ice", T_ICE, BF_SAMECULL, 1, RL_TRANS, TINT_NONE, 0.5, 0.98
CUBE1  OB_CLAY, "minecraft:clay", T_CLAY, 0.6
CUBE   OB_DEEPSLATE, "minecraft:deepslate", T_DEEPSLATE_TOP, T_DEEPSLATE_TOP, T_DEEPSLATE_SIDE, 3.0
LIQUID OB_LAVA, "minecraft:lava", T_LAVA, 15, RL_OPAQUE, TINT_NONE
CUBE1  OB_BRICKS, "minecraft:bricks", T_BRICKS, 2.0
CUBE1  OB_STONE_BRICKS, "minecraft:stone_bricks", T_STONE_BRICKS, 1.5
PLANT  OB_TORCH, "minecraft:torch", SH_TORCH, T_TORCH, 0, 14, TINT_NONE, 10
PLANT  OB_SHORT_GRASS, "minecraft:short_grass", SH_CROSS, T_SHORT_GRASS, BF_REPLACEABLE, 0, TINT_GRASS, 13
PLANT  OB_DANDELION, "minecraft:dandelion", SH_CROSS, T_DANDELION, 0, 0, TINT_NONE, 10
PLANT  OB_POPPY, "minecraft:poppy", SH_CROSS, T_POPPY, 0, 0, TINT_NONE, 10
BLK    OB_CACTUS, "minecraft:cactus", BF_SOLID|BF_SELECTABLE|BF_SUPPORT, SH_CACTUS, 0, 0, RL_CUTOUT, T_CACTUS_BOTTOM, T_CACTUS_TOP, T_CACTUS_SIDE, T_CACTUS_SIDE, T_CACTUS_SIDE, T_CACTUS_SIDE, TINT_NONE, 16, 0.4, 0.6
BLK    OB_OAK_SLAB, "minecraft:oak_slab", BF_SOLID|BF_SELECTABLE, SH_SLAB, 0, 0, RL_OPAQUE, T_OAK_PLANKS, T_OAK_PLANKS, T_SLAB_SIDE, T_SLAB_SIDE, T_SLAB_SIDE, T_SLAB_SIDE, TINT_NONE, 8, 2.0, 0.6
CUBE1  OB_GLOWSTONE, "minecraft:glowstone", T_GLOWSTONE, 0.3, 15
BLK    OB_CRAFTING_TABLE, "minecraft:crafting_table", BF_SOLID|BF_OPAQUE|BF_SELECTABLE, SH_CUBE, 0, 15, RL_OPAQUE, T_OAK_PLANKS, T_CRAFTING_TOP, T_CRAFTING_FRONT, T_CRAFTING_SIDE, T_CRAFTING_FRONT, T_CRAFTING_SIDE, TINT_NONE, 16, 2.5, 0.6
CUBE1  OB_WHITE_WOOL, "minecraft:white_wool", T_WHITE_WOOL, 0.8
CUBE1  OB_RED_WOOL, "minecraft:red_wool", T_RED_WOOL, 0.8
CUBE1  OB_BLUE_WOOL, "minecraft:blue_wool", T_BLUE_WOOL, 0.8
CUBE1  OB_GREEN_WOOL, "minecraft:green_wool", T_GREEN_WOOL, 0.8
CUBE1  OB_YELLOW_WOOL, "minecraft:yellow_wool", T_YELLOW_WOOL, 0.8
CUBE   OB_BIRCH_LOG, "minecraft:birch_log", T_BIRCH_LOG_TOP, T_BIRCH_LOG_TOP, T_BIRCH_LOG_SIDE, 2.0
CLEAR  OB_BIRCH_LEAVES, "minecraft:birch_leaves", T_BIRCH_LEAVES, 0, 1, RL_CUTOUT, TINT_BIRCH, 0.2, 0.6
CUBE   OB_SPRUCE_LOG, "minecraft:spruce_log", T_SPRUCE_LOG_TOP, T_SPRUCE_LOG_TOP, T_SPRUCE_LOG_SIDE, 2.0
CLEAR  OB_SPRUCE_LEAVES, "minecraft:spruce_leaves", T_SPRUCE_LEAVES, 0, 1, RL_CUTOUT, TINT_SPRUCE, 0.2, 0.6
CUBE   OB_SNOWY_GRASS, "horizon_asm:snowy_grass", T_DIRT, T_SNOW, T_SNOWY_GRASS_SIDE, 0.6
BLK    OB_SNOW, "minecraft:snow", BF_REPLACEABLE|BF_SELECTABLE|BF_SUPPORT, SH_SNOW, 0, 0, RL_OPAQUE, T_SNOW, T_SNOW, T_SNOW, T_SNOW, T_SNOW, T_SNOW, TINT_NONE, 2, 0.1, 0.6
CUBE1  OB_OBSIDIAN, "minecraft:obsidian", T_OBSIDIAN, 50.0
CUBE   OB_BOOKSHELF, "minecraft:bookshelf", T_OAK_PLANKS, T_OAK_PLANKS, T_BOOKSHELF, 1.5
CUBE1  OB_COPPER_ORE, "minecraft:copper_ore", T_COPPER_ORE, 3.0
BLK    OB_PUMPKIN, "minecraft:pumpkin", BF_SOLID|BF_OPAQUE|BF_SELECTABLE, SH_CUBE, 0, 15, RL_OPAQUE, T_PUMPKIN_TOP, T_PUMPKIN_TOP, T_PUMPKIN_FACE, T_PUMPKIN_SIDE, T_PUMPKIN_SIDE, T_PUMPKIN_SIDE, TINT_NONE, 16, 1.0, 0.6

.if blk_next - NUM_OLD
    .error "block table does not have NUM_OLD rows"
.endif


.macro EXACT id, text
    .section __TEXT,__cstring,cstring_literals
Lex\@: .asciz "\text"
    .section __DATA,__const
    .quad \id, Lex\@
.endm
.section __DATA,__const
.p2align 3
; Old ids that are not the default state of the block they are named after
old_exact:
    ; Leaves of generated trees must not decay: their distance is not computed
    EXACT OB_OAK_LEAVES, "minecraft:oak_leaves[persistent=true]"
    EXACT OB_BIRCH_LEAVES, "minecraft:birch_leaves[persistent=true]"
    EXACT OB_SPRUCE_LEAVES, "minecraft:spruce_leaves[persistent=true]"
    EXACT OB_SNOWY_GRASS, "minecraft:grass_block[snowy=true]"
    .quad -1, 0

; Block classes with rules of their own. CR_BRIGHT: getShadeBrightness is 1, CR_DARK: 0.2, CR_LAYERS: 0.2
; with all layers (Horizon mesher.rs, "getShadeBrightness overrides"); CR_SELF: HalfTransparentBlock and
; what extends it hide the faces between two of the same block (skipRendering).
.set CR_BRIGHT, 1
.set CR_DARK, 2
.set CR_LAYERS, 4
.set CR_SELF, 8
.macro RULE bits, text
    .section __TEXT,__cstring,cstring_literals
Lru\@: .asciz "\text"
    .section __DATA,__const
    .quad \bits, Lru\@
.endm
class_rules:
    RULE CR_BRIGHT|CR_SELF, "TransparentBlock"
    RULE CR_BRIGHT|CR_SELF, "StainedGlassBlock"
    RULE CR_BRIGHT|CR_SELF, "TintedGlassBlock"
    RULE CR_BRIGHT|CR_SELF, "WaterloggedTransparentBlock"
    RULE CR_BRIGHT|CR_SELF, "WeatheringCopperGrateBlock"
    RULE CR_BRIGHT, "BarrierBlock"
    RULE CR_BRIGHT, "LightBlock"
    RULE CR_BRIGHT, "StructureVoidBlock"
    RULE CR_DARK, "SoulSandBlock"
    RULE CR_DARK, "MudBlock"
    RULE CR_LAYERS, "SnowLayerBlock"
    RULE CR_SELF, "HalfTransparentBlock"
    RULE CR_SELF, "IceBlock"
    RULE CR_SELF, "FrostedIceBlock"
    RULE CR_SELF, "SlimeBlock"
    RULE CR_SELF, "HoneyBlock"
    .quad 0, 0

.text
.if ST_SIZE - 48
    .error "ST_SIZE is not 48"
.endif

; _blocks_init(cstr pack path) -> 0, or -1 if the pack cannot be opened or misses one of our blocks.
; Main thread, once, before any other thread runs and before anything else that touches blocks.
FN _blocks_init
    ENTER 32
    bl _pack_open
    cbnz w0, 8f
    mov w0, #SEC_STATES
    mov x1, sp
    bl _pack_sec
    cbz x0, 8f
    ADR x9, _st_base
    str x0, [x9]
    mov x19, x0
    ldr x9, [sp]
    mov x10, #ST_SIZE
    udiv x20, x9, x10               ; x20 = states
    ADR x9, _st_count
    str w20, [x9]
    lsr x9, x20, #16
    cbnz x9, 8f
    ldr w9, [x19, #ST_FLAGS]        ; many places take state 0 for air
    tbz w9, #11, 8f                 ; SF_AIR
    mov w0, #SEC_BOXES
    mov x1, #0
    bl _pack_sec
    ADR x9, boxes
    str x0, [x9]
    mov w0, #SEC_SHAPES
    mov x1, sp
    bl _pack_sec
    ADR x9, shapes
    str x0, [x9]
    ldr x1, [sp]
    lsr x1, x1, #3
    bl face_masks
    cbnz w0, 8f
    lsl x0, x20, #2
    bl _rt_alloc
    ADR x9, _st_fast
    str x0, [x9]
    mov x21, x0

    ; Light, attributes, and no old id yet
    mov w0, #SEC_BLOCKS
    add x1, sp, #8
    bl _pack_sec
    mov x22, x0
    ldr x23, [sp, #8]
    lsr x23, x23, #6                ; BK_SIZE
1:  ldr w0, [x22, #BK_CLASS]
    bl _pack_str
    bl class_bits
    mov w24, w0
    ldp w25, w26, [x22, #BK_FIRST]
    add w26, w26, w25               ; end
2:  mov w0, w25
    mov w1, w24
    sub w2, w26, w25
    bl attributes
    mov w9, #48
    umaddl x9, w25, w9, x19
    ldrb w10, [x9, #ST_LIGHT]
    ldrb w11, [x9, #ST_DAMP]
    mov w12, #15
    cmp w10, #15
    csel w10, w10, w12, ls
    cmp w11, #15
    csel w11, w11, w12, ls
    orr w10, w11, w10, lsl #4
    orr w10, w10, #0xff << (8*FS_OLD)
    orr w10, w10, w0, lsl #(8*FS_ATTR)
    str w10, [x21, w25, uxtw #2]
    add w25, w25, #1
    cmp w25, w26
    b.lo 2b
    add x22, x22, #BK_SIZE
    subs x23, x23, #1
    b.ne 1b

    ; The old ids: all states of a block carry its id
    ADR x22, _block_props
    ADR x23, _old_state
    mov w24, #0
3:  cmp w24, #OB_SNOWY_GRASS
    b.eq 5f
    ldr x0, [x22, #BP_NAME]
    bl _blk_find
    tbnz w0, #31, 8f
    mov w25, w0
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    add x0, x0, x25, lsl #6
    ldr w9, [x0, #BK_DEFAULT]
    strh w9, [x23, w24, uxtw #1]
    ldp w10, w11, [x0, #BK_FIRST]
4:  add x12, x21, w10, uxtw #2
    strb w24, [x12, #FS_OLD]
    add w10, w10, #1
    subs w11, w11, #1
    b.ne 4b
5:  add x22, x22, #BP_SIZE
    add w24, w24, #1
    cmp w24, #NUM_OLD
    b.ne 3b
    ADR x22, old_exact
6:  ldr x24, [x22], #8
    ldr x0, [x22], #8
    tbnz x24, #63, 7f
    bl _st_find
    tbnz w0, #31, 8f
    strh w0, [x23, x24, lsl #1]
    cmp w24, #OB_SNOWY_GRASS
    b.ne 6b
    add x12, x21, w0, uxtw #2
    strb w24, [x12, #FS_OLD]
    b 6b
7:  mov w0, #0
    bl _st_set_render
    mov w0, #0
    b 9f
8:  mov w0, #-1
9:  LEAVE

; class_bits(cstr) -> CR_* of a block class
class_bits:
    ADR x9, class_rules
1:  ldp x10, x11, [x9], #16
    cbz x10, 3f
    mov x12, x0
2:  ldrb w13, [x11], #1
    ldrb w14, [x12], #1
    cmp w13, w14
    b.ne 1b
    cbnz w13, 2b
3:  mov x0, x10
    ret

; attributes(w0 state, w1 CR_* of its class, w2 states left in the block, this one included) -> MA_*. Leaf.
attributes:
    STATEREC 3, 0, 4
    ldr w4, [x3, #ST_FLAGS]
    mov w0, #0
    ; Shade
    tst w1, #CR_DARK
    b.ne 1f
    tst w1, #CR_BRIGHT
    b.ne 2f
    tst w1, #CR_LAYERS
    b.eq 3f
    cmp w2, #1                      ; the last state has all 8 layers
    b.eq 1f
    b 2f
3:  tst w4, #SF_FULLCOLL
    b.eq 2f
1:  orr w0, w0, #MA_DARK
2:  tst w1, #CR_SELF
    b.ne 1f
    ldrb w5, [x3, #ST_FLUID]        ; a fluid's own block: nothing to touch or select
    cbz w5, 2f
    ldrh w5, [x3, #ST_OUTL]
    ADR x6, shapes
    ldr x6, [x6]
    add x6, x6, x5, lsl #3
    ldr w6, [x6, #4]
    cbnz w6, 2f
1:  orr w0, w0, #MA_SELF
2:  tst w4, #SF_SOLIDRENDER
    b.eq 1f
    mov w5, #MA_OPAQUE|MA_COVER8|MA_COVER2
    orr w0, w0, w5
    ret
1:  tst w4, #SF_FULLCOLL
    b.eq 1f
    orr w0, w0, #MA_CLEAR
1:  tst w4, #SF_OCCLUDES
    b.eq 9f
    tst w4, #SF_SHAPEOCC
    b.eq 1f
    orr w0, w0, #MA_SHAPED
    ; What it covers: the rows of its face masks. Row 0 of a side is the lowest.
1:  ldrh w5, [x3, #ST_OUTL]
    ADR x6, _sh_faces
    ldr x6, [x6]
    mov w7, #6*32
    umaddl x6, w5, w7, x6
    ldp q0, q1, [x6]                ; FACE_DOWN is 0
    and v0.16b, v0.16b, v1.16b
    uminv h0, v0.8h
    fmov w7, s0
    MOV32 w5, 0xffff
    cmp w7, w5
    b.ne 1f
    orr w0, w0, #MA_BOTTOM
1:  mov w7, #FACE_NORTH
    mov w8, w5
    mov w9, w5
2:  add x10, x6, x7, lsl #5
    ldr q0, [x10]                   ; rows 0..7
    ldr w11, [x10]                  ; rows 0 and 1
    uminv h0, v0.8h
    fmov w12, s0
    and w8, w8, w12
    and w9, w9, w11
    and w9, w9, w11, lsr #16
    add w7, w7, #1
    cmp w7, #6
    b.ne 2b
    orr w10, w0, #MA_COVER8
    cmp w8, w5
    csel w0, w10, w0, eq
    orr w10, w0, #MA_COVER2
    cmp w9, w5
    csel w0, w10, w0, eq
9:  ret

; face_masks(x0 SH records, x1 count) -> 0, or -1 if a shape has more than BOX_MAX boxes.
; A mask row is y for the sides and x for bottom and top; bit = x for north and south, else z.
; A cell counts as covered when the box covers its middle.
face_masks:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w9, #6*32
    mul x0, x1, x9
    bl _rt_alloc
    ADR x9, _sh_faces
    str x0, [x9]
    ADR x21, boxes
    ldr x21, [x21]
    fmov d16, #16.0
    fmov d17, #0.5
1:  cbz x20, 8f
    ldp w22, w23, [x19], #8
    cmp w23, #BOX_MAX
    b.hi 7f
    mov w9, #48
    umaddl x22, w22, w9, x21
2:  cbz w23, 6f
    ; w1-w3 first, w4-w6 end cell per axis
.irp i, 0, 1, 2
    ldr d0, [x22, #8*\i]
    fmadd d0, d0, d16, d17
    fcvtms w9, d0
    cmp w9, #0
    csel w9, w9, wzr, gt
    ldr d1, [x22, #24+8*\i]
    fmadd d1, d1, d16, d17
    fcvtms w10, d1
    mov w11, #16
    cmp w10, #16
    csel w10, w10, w11, lt
.if \i == 0
    mov w1, w9
    mov w4, w10
.elseif \i == 1
    mov w2, w9
    mov w5, w10
.else
    mov w3, w9
    mov w6, w10
.endif
.endr
    add x22, x22, #48
    ; \edge: the box reaches the side. Rows \r0..\r1, bits \b0..\b1
.macro SIDE face, reg, edge, r0, r1, b0, b1
    cmp \reg, #\edge
    b.ne 5f
    mov w9, #-1
    lsl w10, w9, \b0
    lsl w11, w9, \b1
    bic w10, w10, w11
    add x12, x0, #32*\face
    mov w13, \r0
4:  cmp w13, \r1
    b.ge 5f
    ldrh w14, [x12, w13, uxtw #1]
    orr w14, w14, w10
    strh w14, [x12, w13, uxtw #1]
    add w13, w13, #1
    b 4b
5:
.endm
    SIDE FACE_DOWN,  w2, 0,  w1, w4, w3, w6
    SIDE FACE_UP,    w5, 16, w1, w4, w3, w6
    SIDE FACE_NORTH, w3, 0,  w2, w5, w1, w4
    SIDE FACE_SOUTH, w6, 16, w2, w5, w1, w4
    SIDE FACE_WEST,  w1, 0,  w2, w5, w3, w6
    SIDE FACE_EAST,  w4, 16, w2, w5, w3, w6
    sub w23, w23, #1
    b 2b
6:  add x0, x0, #6*32
    sub x20, x20, #1
    b 1b
7:  mov w0, #-1
    b 9f
8:  mov w0, #0
9:  LEAVE

; _st_set_render(w0 mode): chooses who draws each state (FS_RENDER), see docs/PARITY-mesh.md.
; Main thread, while no mesh job runs.
FN _st_set_render
    ADR x1, _st_fast
    ldr x1, [x1]
    ADR x2, _st_base
    ldr x2, [x2]
    ADR x3, _st_count
    ldr w3, [x3]
    ADR x4, _old_state
    ADR x14, shapes
    ldr x14, [x14]
    mov w5, #0                      ; state
1:  ldrb w6, [x1, #FS_OLD]
    ldr w7, [x2, #ST_FLAGS]
    mov w8, #RID_NONE
    tbnz w7, #11, 7f                ; SF_AIR
    ; A fluid's own block
    ldrb w9, [x2, #ST_FLUID]
    cbz w9, 2f
    ldrh w10, [x2, #ST_OUTL]
    add x10, x14, x10, lsl #3
    ldr w10, [x10, #4]
    cbnz w10, 2f
    ldrb w10, [x2, #ST_RENDER]      ; bubble columns and the like count too: they are 1, invisible
    cmp w10, #1
    b.ne 2f
    mov w8, #OB_WATER
    mov w10, #OB_LAVA
    cmp w9, #1
    csel w8, w8, w10, eq
    b 7f
2:  cmp w0, #2
    b.eq 6f
    ; A state looks like the built-in shape if it is the very one, or if nothing visible differs: the
    ; other leaves, the ages of a cactus, and lit redstone ore
    cmp w6, #NUM_OLD
    b.hs 5f
    ldrh w9, [x4, w6, uxtw #1]
    cmp w9, w5
    b.eq 4f
    cmp w6, #OB_OAK_LEAVES
    b.eq 4f
    cmp w6, #OB_BIRCH_LEAVES
    b.eq 4f
    cmp w6, #OB_SPRUCE_LEAVES
    b.eq 4f
    cmp w6, #OB_CACTUS
    b.eq 4f
    cmp w6, #OB_REDSTONE_ORE
    b.ne 5f
4:  mov w8, w6
    b 7f
5:  cmp w0, #1
    b.eq 6f
    tst w7, #SF_SOLIDRENDER
    mov w9, #OB_STONE
    csel w8, w9, w8, ne
    ; Without models our own blocks keep the closest shape there is
    cmp w6, #NUM_OLD
    b.hs 7f
    mov w9, #OB_OAK_PLANKS
    cmp w6, #OB_OAK_SLAB
    csel w8, w9, w6, eq
    mov w9, #OB_SNOW_BLOCK
    cmp w6, #OB_SNOW
    csel w8, w9, w8, eq
    tst w7, #SF_SOLIDRENDER
    csel w8, w8, w6, ne
    b 7f
6:  mov w8, #RID_MODEL
    ldrb w9, [x2, #ST_RENDER]
    cmp w9, #1
    csel w8, wzr, w8, eq
    ldrb w9, [x2, #ST_FLUID]
    cmp w9, #1
    mov w9, #RID_MODEL_WET
    csel w8, w9, w8, eq
7:  strb w8, [x1, #FS_RENDER]
    add x1, x1, #4
    add x2, x2, #ST_SIZE
    add w5, w5, #1
    cmp w5, w3
    b.ne 1b
    ret

; _st_hides(w0 state, w1 neighbour state, w2 face of the first) -> 1 if that face cannot be seen:
; Block.shouldRenderFace, with the outline as occlusion shape. MT, leaf.
FN _st_hides
    mov w2, w2
    ADR x3, _st_fast
    ldr x3, [x3]
    ldr w4, [x3, w1, uxtw #2]
    tbnz w4, #(8*FS_ATTR), 8f       ; MA_OPAQUE
    STATEREC 5, 0, 7
    STATEREC 6, 1, 7
    ldrh w8, [x5, #ST_BLOCK]
    ldrh w9, [x6, #ST_BLOCK]
    cmp w8, w9
    b.ne 1f
    tbnz w4, #(8*FS_ATTR+4), 8f     ; MA_SELF
1:  ldr w8, [x5, #ST_FLAGS]
    ldr w9, [x6, #ST_FLAGS]
    and w8, w8, w9
    tbz w8, #2, 9f                  ; SF_OCCLUDES
    ldrh w8, [x5, #ST_OUTL]
    ldrh w9, [x6, #ST_OUTL]
    ADR x3, _sh_faces
    ldr x3, [x3]
    mov w10, #6*32
    umaddl x8, w8, w10, x3
    umaddl x9, w9, w10, x3
    add x8, x8, x2, lsl #5
    eor w2, w2, #1
    add x9, x9, x2, lsl #5
    ldp q0, q1, [x8]
    ldp q2, q3, [x9]
    orr v4.16b, v0.16b, v1.16b
    bic v0.16b, v0.16b, v2.16b
    bic v1.16b, v1.16b, v3.16b
    orr v0.16b, v0.16b, v1.16b
    umaxv b4, v4.16b
    umaxv b0, v0.16b
    fmov w8, s4
    fmov w9, s0
    cbz w8, 9f                      ; nothing on that side: always drawn
    cbnz w9, 9f
8:  mov w0, #1
    ret
9:  mov w0, #0
    ret

; Writes the boxes of the shape whose index is at \field of state w1's record, moved to block (w2,w3,w4),
; to x0: six doubles each. Returns their number. Sums of 1/16 parts and block coordinates are exact.
.macro BOXES field
    ADR x9, _st_count
    ldr w9, [x9]
    cmp w1, w9
    b.hs 8f
    STATEREC 5, 1, 6
    ldrh w5, [x5, #\field]
    ADR x6, shapes
    ldr x6, [x6]
    add x6, x6, x5, lsl #3
    ldp w7, w8, [x6]
    cbz w8, 8f
    ADR x6, boxes
    ldr x6, [x6]
    mov w9, #48
    umaddl x6, w7, w9, x6
    scvtf d0, w2
    scvtf d1, w3
    scvtf d2, w4
    mov w9, w8
1:  ldp d3, d4, [x6]
    ldp d5, d6, [x6, #16]
    ldp d7, d16, [x6, #32]
    add x6, x6, #48
    fadd d3, d3, d0
    fadd d4, d4, d1
    fadd d5, d5, d2
    fadd d6, d6, d0
    fadd d7, d7, d1
    fadd d16, d16, d2
    stp d3, d4, [x0]
    stp d5, d6, [x0, #16]
    stp d7, d16, [x0, #32]
    add x0, x0, #48
    subs w9, w9, #1
    b.ne 1b
    mov w0, w8
    ret
8:  mov w0, #0
    ret
.endm

; _block_boxes(double *out, w1 state, w2 x, w3 y, w4 z) -> number of collision boxes, 0..BOX_MAX. MT, leaf.
FN _block_boxes
    BOXES ST_COLL

; _block_outline(double *out, w1 state, w2 x, w3 y, w4 z) -> number of selection boxes, 0..BOX_MAX. MT, leaf.
FN _block_outline
    BOXES ST_OUTL

; _block_by_name(cstr) -> state: the default one of a block, also by the names only the first version
; used ("horizon_asm:snowy_grass"), or -1
FN _block_by_name
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _blk_find
    tbnz w0, #31, 1f
    str w0, [sp, #24]
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    ldr w9, [sp, #24]
    add x0, x0, x9, lsl #6
    ldr w0, [x0, #BK_DEFAULT]
    b 9f
1:  ldr x0, [sp, #16]
    ADR x1, _block_props+BP_NAME
    mov w2, #0
2:  ldr x3, [x1], #BP_SIZE
    mov x4, x0
3:  ldrb w5, [x3], #1
    ldrb w6, [x4], #1
    cmp w5, w6
    b.ne 4f
    cbnz w5, 3b
    ADR x3, _old_state
    ldrh w0, [x3, w2, uxtw #1]
    b 9f
4:  add w2, w2, #1
    cmp w2, #NUM_OLD
    b.ne 2b
    mov w0, #-1
9:  ldp x29, x30, [sp], #32
    ret
