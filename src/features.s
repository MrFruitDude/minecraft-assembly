; Ores, clay disks, trees, plants and snow for one chunk of base terrain.
;
; How chunks agree on what crosses their borders: every chunk replays the nine source chunks around
; it, always in the same order (z, then x). Whether something is placed, and every random draw it
; takes, depends only on the seed, its position and _terrain_surface, never on blocks of the chunk
; being written. Those blocks only decide about the single cell in front of us. Anything that can be
; skipped (a tree, a patch) therefore has a seed of its own, so skipping it shifts nothing else.
;
; Vein shape, tree placers and placement order follow Horizon's horizon-world/src/worldgen
; (ore_feature.rs, tree/trunk.rs, tree/foliage.rs, height_provider.rs, disk.rs, snow_freeze.rs).
; Horizon reads counts, sizes and heights from the game's data, so the tables below hold them.
;
; Registers shared by all local functions: x19 chunk, x20 world seed, x28 frame of _features_apply.
.include "macros.inc"
.include "contract.inc"

; Frame of _features_apply
.set F_RNG, 0                   ; XR: the stream in use
.set F_CELL, 32                 ; XR: air exposure draws of one vein
.set F_DECO, 64                 ; i64[9] decoration seed per source chunk
.set F_BX, 136                  ; i32 minimum block x, z of the chunk
.set F_BZ, 140
.set F_TOP, 144                 ; i32 y of the highest layer that is not all air
.set F_TMP, 148
.set F_Y0, 152                  ; i32 heights of a vein's two ends
.set F_Y1, 156
.set F_LX, 160                  ; i32 x, z of the tree whose leaves are being placed
.set F_LZ, 164
.set F_LEAF, 168                ; i32 its leaf block
.set F_CONIFER, 172             ; i32 1 for spruce and pine
.set F_COUNTS, 176              ; u8[9][10] trees per source chunk and biome
.set F_SPH, 288                 ; f64[64][4] x, y, z, radius
.set F_COL, F_SPH+2048          ; i32[256][2] lowest and highest cell per column of a vein
.set F_TOPS, F_COL+2048         ; i16[256] y of the topmost solid block, before trees
.set F_TREES, F_TOPS+512        ; TE[99]
.set TREE_TRIES, 11
.set NTREES, 9*TREE_TRIES
.set TE_SIZE, 64
.set FRAME, F_TREES+NTREES*TE_SIZE

; TE: a possible tree. x and z are relative to the chunk being written.
.set TE_X, 0
.set TE_Z, 4
.set TE_PICK, 8                 ; f32 draw that chooses the kind
.set TE_STATE, 12               ; TS_*
.set TE_GROUND, 16              ; y of the block below the trunk
.set TE_KIND, 20
.set TE_H, 24                   ; trunk height
.set TE_FH, 28                  ; foliage height
.set TE_LR, 32                  ; leaf radius
.set TE_REACH, 36               ; radius of the widest leaf layer
.set TE_TRY, 40                 ; number of the attempt in its source chunk
.set TE_SRC, 44
.set TE_SEED, 48                ; i64 seed of the shape
.set TE_KEEP, 56
.set TS_UNKNOWN, 0
.set TS_NO, 1
.set TS_YES, 2

.set K_OAK, 0
.set K_BIRCH, 1
.set K_SPRUCE, 2
.set K_PINE, 3
.set K_SWAMP, 4

; Decoration steps and feature indices for _wr_feature_seed. Horizon numbers features by a sort over
; all biomes, these are the positions within the plains list.
.set STEP_ORES, 6
.set STEP_PLANTS, 9
.set STEP_CELLS, 26             ; own seeds per vein
.set STEP_PATCH, 19             ; own seeds per patch
.set IX_CLAY, 27
.set IX_TREES, 3

.set MIN_GROUND, SEA_LEVEL-1    ; lowest ground whose top is out of the water
.set TREE_LINE, 104             ; highest ground with trees in the mountains

.section __TEXT,__const
.p2align 2
; ORE index, block, size, count, count kind, height kind, min y, max y, discard chance next to air
.set CK_FIXED, 0
.set CK_UPTO, 1                 ; 0..count
.set CK_ONE_IN, 2               ; one with chance 1/count
.set HK_UNIFORM, 0
.set HK_TRAPEZOID, 1
.set OR_INDEX, 0
.set OR_BLOCK, 4
.set OR_SPHERES, 8
.set OR_COUNT, 12
.set OR_CKIND, 16
.set OR_HKIND, 20
.set OR_MIN, 24
.set OR_MAX, 28
.set OR_DISCARD, 32
.set OR_REACH, 36               ; blocks from the origin to the edge of the scanned square
.set OR_RADIUS, 40              ; largest sphere radius, rounded up
.set OR_SIZE, 48
.macro ORE index, block, size, count, ckind, hkind, miny, maxy, discard
    .long \index, \block, \size, \count, \ckind, \hkind, \miny, \maxy
    .float \discard
    .long (\size+7)/8 + (\size+23)/16, (\size+23)/16, 0
.endm
ores:
    ORE 0,  OB_DIRT,         33, 7,  CK_FIXED,  HK_UNIFORM,   0,    160,  0.0
    ORE 1,  OB_GRAVEL,       33, 14, CK_FIXED,  HK_UNIFORM,   -64,  319,  0.0
    ORE 9,  OB_COAL_ORE,     17, 30, CK_FIXED,  HK_UNIFORM,   136,  319,  0.0
    ORE 10, OB_COAL_ORE,     17, 20, CK_FIXED,  HK_TRAPEZOID, 0,    192,  0.5
    ORE 11, OB_IRON_ORE,     9,  90, CK_FIXED,  HK_TRAPEZOID, 80,   384,  0.0
    ORE 12, OB_IRON_ORE,     9,  10, CK_FIXED,  HK_TRAPEZOID, -24,  56,   0.0
    ORE 13, OB_IRON_ORE,     4,  10, CK_FIXED,  HK_UNIFORM,   -64,  72,   0.0
    ORE 14, OB_GOLD_ORE,     9,  4,  CK_FIXED,  HK_TRAPEZOID, -64,  32,   0.5
    ORE 15, OB_GOLD_ORE,     9,  1,  CK_UPTO,   HK_UNIFORM,   -64,  -48,  0.5
    ORE 16, OB_REDSTONE_ORE, 8,  4,  CK_FIXED,  HK_UNIFORM,   -64,  15,   0.0
    ORE 17, OB_REDSTONE_ORE, 8,  8,  CK_FIXED,  HK_TRAPEZOID, -96,  -32,  0.0
    ORE 18, OB_DIAMOND_ORE,  4,  7,  CK_FIXED,  HK_TRAPEZOID, -144, 16,   0.5
    ORE 19, OB_DIAMOND_ORE,  8,  2,  CK_FIXED,  HK_UNIFORM,   -64,  -4,   0.5
    ORE 20, OB_DIAMOND_ORE,  12, 9,  CK_ONE_IN, HK_TRAPEZOID, -144, 16,   0.7
    ORE 21, OB_DIAMOND_ORE,  8,  4,  CK_FIXED,  HK_TRAPEZOID, -144, 16,   1.0
    ORE 22, OB_LAPIS_ORE,    7,  2,  CK_FIXED,  HK_TRAPEZOID, -32,  32,   0.0
    ORE 23, OB_LAPIS_ORE,    7,  4,  CK_FIXED,  HK_UNIFORM,   -64,  64,   1.0
    ORE 24, OB_COPPER_ORE,   10, 16, CK_FIXED,  HK_TRAPEZOID, -16,  112,  0.0
ores_end:

; Attempts per chunk by biome: base count, and n when one more comes with chance 1/n
tree_counts:
    .byte 0, 0,  0, 0,  0, 20,  10, 10,  10, 10,  10, 10,  0, 0,  0, 10,  0, 10,  2, 10
; By tree kind: base height, bounds of its two random additions, log, leaves
tree_kinds:
    .byte 4, 3, 1, OB_OAK_LOG, OB_OAK_LEAVES, 0, 0, 0
    .byte 5, 3, 1, OB_BIRCH_LOG, OB_BIRCH_LEAVES, 0, 0, 0
    .byte 5, 3, 2, OB_SPRUCE_LOG, OB_SPRUCE_LEAVES, 0, 0, 0
    .byte 6, 5, 1, OB_SPRUCE_LOG, OB_SPRUCE_LEAVES, 0, 0, 0
    .byte 5, 4, 1, OB_OAK_LOG, OB_OAK_LEAVES, 0, 0, 0

; Plant patches: index, most attempts, tries per patch, horizontal and vertical spread + 1, kind,
; chance of an attempt, then attempts per chunk by biome
.set PK_FLOWER, 0
.set PK_FLOWER_PLAINS, 1
.set PK_GRASS, 2
.set PK_PUMPKIN, 3
.set PK_CACTUS, 4
.set PR_INDEX, 0
.set PR_MOST, 4
.set PR_TRIES, 8
.set PR_XZ, 12
.set PR_Y, 16
.set PR_KIND, 20
.set PR_CHANCE, 24
.set PR_COUNTS, 28
.set PR_SIZE, 40
.p2align 2
patches:                         ; ocean beach plains forest birch taiga desert snowy mountains swamp
    .long 4, 4, 64, 7, 3, PK_FLOWER_PLAINS
    .float 0.03125
    .byte 0, 0, 4, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .long 5, 1, 64, 8, 4, PK_FLOWER
    .float 0.03125
    .byte 1, 1, 0, 1, 1, 1, 0, 1, 1, 0, 0, 0
    .long 6, 10, 32, 8, 4, PK_GRASS
    .float 1.0
    .byte 1, 1, 10, 2, 2, 1, 0, 1, 1, 5, 0, 0
    .long 7, 1, 96, 8, 4, PK_PUMPKIN
    .float 0.0033333333
    .byte 1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 0, 0
    .long 8, 1, 10, 8, 4, PK_CACTUS
    .float 0.16666667
    .byte 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0
patches_end:

; Lowest y that gets snow by biome: where base temperature - (y - 80) * 0.00125 < 0.15
.p2align 1
snow_from:
    .short 361, 601, 601, 521, 441, 161, 32767, -64, 121, 601
.text

; r = frame address of off
.macro FADDR r, off
    add \r, x28, #((\off) & 0xfff)
.if (\off) >> 12
    add \r, \r, #((\off) >> 12), lsl #12
.endif
.endm
; w0 = next draw below n from the shared stream
.macro BOUND n
    add x0, x28, #F_RNG
    mov w1, \n
    bl _wr_bound
.endm
; Sets eq when the id in \w is soil (grass, snowy grass or dirt). Clobbers w9.
.macro IS_SOIL w
    mov w9, #OB_SNOWY_GRASS
    cmp \w, #OB_GRASS_BLOCK
    ccmp \w, #OB_DIRT, #4, ne
    ccmp \w, w9, #4, ne
.endm
; wN = BP_FLAGS of the block id in xN. props holds _block_props, tmp is an x register.
.macro FLAGS tmp, n, props
    add \tmp, \props, x\n, lsl #5
    ldr w\n, [\tmp, #BP_FLAGS]
.endm
; w0 = minimum x, w1 = minimum z of source chunk src relative to this chunk
.macro SOURCE_XZ src
    mov w2, #3
    udiv w1, \src, w2
    msub w0, w1, w2, \src
    sub w0, w0, #1
    sub w1, w1, #1
    lsl w0, w0, #4
    lsl w1, w1, #4
.endm

; _features_apply(chunk*, i64 seed)
FN _features_apply
    ENTER FRAME
    mov x28, sp
    mov x19, x0
    mov x20, x1
    ldp w21, w22, [x19, #CH_X]
    lsl w0, w21, #4
    lsl w1, w22, #4
    stp w0, w1, [x28, #F_BX]
    ; Decoration seeds of the nine source chunks
    mov w23, #0
1:  SOURCE_XZ w23
    ldp w2, w3, [x28, #F_BX]
    add w2, w2, w0
    add w3, w3, w1
    add x0, x28, #F_RNG
    mov x1, x20
    bl _wr_decoration_seed
    add x1, x28, #F_DECO
    str x0, [x1, w23, uxtw #3]
    add w23, w23, #1
    cmp w23, #9
    b.lo 1b

    bl find_tops
    bl place_ores
    bl place_clay
    bl place_trees
    bl place_patches
    bl place_snow
    LEAVE

; find_tops: fills F_TOP and F_TOPS
find_tops:
    add x0, x19, #CH_BLOCKS
    MOV32 x1, (WORLD_H-1)*256
    add x0, x0, x1
    mov w2, #MAX_Y-1
1:  ld1 {v0.16b-v3.16b}, [x0], #64
    ld1 {v4.16b-v7.16b}, [x0], #64
    ld1 {v16.16b-v19.16b}, [x0], #64
    ld1 {v20.16b-v23.16b}, [x0], #64
    orr v0.16b, v0.16b, v1.16b
    orr v2.16b, v2.16b, v3.16b
    orr v4.16b, v4.16b, v5.16b
    orr v6.16b, v6.16b, v7.16b
    orr v16.16b, v16.16b, v17.16b
    orr v18.16b, v18.16b, v19.16b
    orr v20.16b, v20.16b, v21.16b
    orr v22.16b, v22.16b, v23.16b
    orr v0.16b, v0.16b, v2.16b
    orr v4.16b, v4.16b, v6.16b
    orr v16.16b, v16.16b, v18.16b
    orr v20.16b, v20.16b, v22.16b
    orr v0.16b, v0.16b, v4.16b
    orr v16.16b, v16.16b, v20.16b
    orr v0.16b, v0.16b, v16.16b
    umaxv b0, v0.16b
    fmov w3, s0
    sub x0, x0, #256
    cbnz w3, 2f
    sub x0, x0, #256
    sub w2, w2, #1
    cmp w2, #MIN_Y
    b.ge 1b
2:  str w2, [x28, #F_TOP]
    ; x0 = that layer. Walk down in each column to the first solid block.
    ADR x4, _block_props
    FADDR x5, F_TOPS
    mov w6, #256
3:  mov w7, w2
    mov x8, x0
4:  cmp w7, #MIN_Y
    b.lt 5f
    ldrb w9, [x8], #-256
    FLAGS x10, 9, x4
    sub w7, w7, #1
    tbz w9, #0, 4b                  ; BF_SOLID
    add w7, w7, #1
5:  strh w7, [x5], #2
    add x0, x0, #1
    subs w6, w6, #1
    b.ne 3b
    ret

; place_ores: replays every vein of the nine source chunks. The radii of a vein's spheres are drawn
; from the feature's stream even when the vein cannot touch this chunk.
place_ores:
    ENTER
    mov w21, #0                     ; source chunk
1:  ADR x22, ores
2:  add x0, x28, #F_DECO
    ldr x1, [x0, w21, uxtw #3]
    add x0, x28, #F_RNG
    ldr w2, [x22, #OR_INDEX]
    mov w3, #STEP_ORES
    bl _wr_feature_seed
    ldp w27, w1, [x22, #OR_COUNT]   ; count, count kind
    cbz w1, 5f
    cmp w1, #CK_ONE_IN
    b.eq 3f
    add w1, w27, #1
    BOUND w1
    mov w27, w0
    b 5f
3:  add x0, x28, #F_RNG
    bl _wr_float
    fmov s1, #1.0
    scvtf s2, w27
    fdiv s1, s1, s2
    fcmp s0, s1
    cset w27, mi
5:  mov w26, #0                     ; vein number
6:  cmp w26, w27
    b.ge 19f
    BOUND #16
    mov w23, w0
    BOUND #16
    mov w24, w0
    SOURCE_XZ w21
    ldp w2, w3, [x28, #F_BX]
    add w0, w0, w2
    add w1, w1, w3
    add w23, w23, w0                ; the vein's origin, world x and z
    add w24, w24, w1
    ldp w8, w9, [x22, #OR_MIN]
    ldr w10, [x22, #OR_HKIND]
    sub w25, w9, w8                 ; range
    cbnz w10, 7f
    add w1, w25, #1
    BOUND w1
    ldr w8, [x22, #OR_MIN]
    add w25, w0, w8
    b 8f
7:  add w1, w25, #1                 ; trapezoid without plateau: the sum of two halves
    lsr w2, w25, #1
    sub w1, w1, w2
    str w2, [x28, #F_TMP]
    BOUND w1
    mov w25, w0
    ldr w1, [x28, #F_TMP]
    add w1, w1, #1
    BOUND w1
    ldr w8, [x22, #OR_MIN]
    add w25, w25, w0
    add w25, w25, w8
8:  add x0, x28, #F_RNG
    bl _wr_float
    MOV32 w1, 0x40490fdb            ; pi
    fmov s1, w1
    fmul s8, s0, s1                 ; direction
    BOUND #3
    add w0, w0, w25
    sub w0, w0, #2
    str w0, [x28, #F_Y0]
    BOUND #3
    add w0, w0, w25
    sub w0, w0, #2
    str w0, [x28, #F_Y1]
    ; Does the scanned square touch this chunk, and the height range its blocks?
    ldp w0, w1, [x28, #F_BX]
    ldp w2, w3, [x22, #OR_REACH]
    sub w4, w23, w2
    sub w4, w4, w0                  ; first column, relative
    cmp w4, #15
    b.gt 12f
    add w4, w4, w2, lsl #1
    cmp w4, #0
    b.le 12f
    sub w4, w24, w2
    sub w4, w4, w1
    cmp w4, #15
    b.gt 12f
    add w4, w4, w2, lsl #1
    cmp w4, #0
    b.le 12f
    ldr w5, [x28, #F_TOP]
    sub w4, w25, #2
    sub w4, w4, w3
    cmp w4, w5
    b.gt 12f
    add w4, w25, w3
    cmp w4, #MIN_Y
    b.lt 12f
    bl place_vein
    b 14f
12: ldr w25, [x22, #OR_SPHERES]
13: add x0, x28, #F_RNG
    bl _wr_double
    subs w25, w25, #1
    b.ne 13b
14: add w26, w26, #1
    b 6b
19: add x22, x22, #OR_SIZE
    ADR x0, ores_end
    cmp x22, x0
    b.lo 2b
    add w21, w21, #1
    cmp w21, #9
    b.lo 1b
    LEAVE

; place_vein: one vein, from place_ores' registers: w21 source, x22 ore, w23/w24/w25 origin x, z, y,
; w26 vein number, s8 direction. OreFeature::do_place: a chain of spheres, turned into one range of
; cells per column. Works in world coordinates so that every chunk rounds the same way.
place_vein:
    ENTER
    ldr w27, [x22, #OR_SPHERES]
    ; Seed of the air exposure draws
    add x0, x28, #F_DECO
    ldr x1, [x0, w21, uxtw #3]
    add x0, x28, #F_CELL
    ldr w2, [x22, #OR_INDEX]
    add w2, w26, w2, lsl #10
    mov w3, #STEP_CELLS
    bl _wr_feature_seed
    ; The two ends
    scvtf s0, w27
    fmov s1, #8.0
    fdiv s0, s0, s1
    fcvt d14, s0                    ; spread
    fcvt d15, s8
    fmov d0, d15
    bl _sin
    fmul d10, d0, d14
    fmov d0, d15
    bl _cos
    fmul d11, d0, d14
    scvtf d0, w23
    scvtf d1, w24
    fadd d8, d0, d10                ; x0
    fsub d9, d0, d10                ; x1
    fadd d12, d1, d11               ; z0
    fsub d13, d1, d11               ; z1
    ldp w0, w1, [x28, #F_Y0]
    scvtf d10, w0                   ; y0
    scvtf d11, w1                   ; y1
    movi d14, #0                    ; largest radius
    scvtf d15, w27
    ; Spheres
    add x20, x28, #F_SPH
    mov w26, #0
1:  scvtf s0, w26
    scvtf s1, w27
    fdiv s0, s0, s1                 ; step
    str s0, [x28, #F_TMP]
    fcvt d0, s0
    fsub d1, d9, d8
    fmul d1, d0, d1
    fadd d1, d8, d1
    fsub d2, d11, d10
    fmul d2, d0, d2
    fadd d2, d10, d2
    fsub d3, d13, d12
    fmul d3, d0, d3
    fadd d3, d12, d3
    stp d1, d2, [x20]
    str d3, [x20, #16]
    add x0, x28, #F_RNG
    bl _wr_double
    fmul d0, d0, d15
    fmov d1, #16.0
    fdiv d0, d0, d1
    str d0, [x20, #24]
    MOV32 w1, 0x40490fdb
    fmov s1, w1
    ldr s0, [x28, #F_TMP]
    fmul s0, s1, s0
    fcvt d0, s0
    bl _jm_sin
    fmov s1, #1.0
    fadd s0, s0, s1
    fcvt d0, s0
    ldr d1, [x20, #24]
    fmul d0, d0, d1
    fmov d1, #1.0
    fadd d0, d0, d1
    fmov d1, #0.5
    fmul d0, d0, d1
    str d0, [x20, #24]
    fmaxnm d14, d14, d0
    add x20, x20, #32
    add w26, w26, #1
    cmp w26, w27
    b.lo 1b

    ; Drop spheres that lie inside another one. Centre distances are index gap * mean gap.
    fsub d0, d9, d8
    fsub d1, d11, d10
    fsub d2, d13, d12
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d0, d0
    fdiv d16, d0, d15               ; mean gap
    fmov d17, #-1.0
    add x0, x28, #F_SPH
    mov w1, #0                      ; i1
2:  add w2, w1, #1                  ; i2
    cmp w2, w27
    b.hs 6f
    add x3, x0, x1, lsl #5
    ldr d1, [x3, #24]
    fcmp d1, #0.0
    b.ls 5f
3:  add x4, x0, x2, lsl #5
    ldr d2, [x4, #24]
    fcmp d2, #0.0
    b.ls 4f
    sub w5, w2, w1
    scvtf d3, w5
    fmul d3, d3, d16                ; distance
    fsub d4, d1, d2
    fmul d5, d4, d4
    fmul d6, d3, d3
    fcmp d5, d6
    b.le 35f
    fcmp d4, #0.0
    b.le 34f
    str d17, [x4, #24]
    b 35f
34: str d17, [x3, #24]
    b 5f
35: fcmp d3, d14
    b.gt 5f
4:  add w2, w2, #1
    cmp w2, w27
    b.lo 3b
5:  add w1, w1, #1
    b 2b

    ; Column ranges. w23/w24 first column, w25 columns per side.
6:  ldr w0, [x22, #OR_REACH]
    sub w23, w23, w0
    sub w24, w24, w0
    lsl w25, w0, #1
    FADDR x9, F_COL
    mov w1, #0x7fffffff
    mov w2, #0x80000000
    mul w3, w25, w25
    mov x4, x9
7:  stp w1, w2, [x4], #8
    subs w3, w3, #1
    b.ne 7b
    fmov d20, #0.5
    add x0, x28, #F_SPH
    mov w1, w27
8:  ldp d0, d1, [x0]
    ldp d2, d3, [x0, #16]
    add x0, x0, #32
    fcmp d3, #0.0
    b.mi 13f
    add w10, w23, w25
    sub w10, w10, #1                ; last column in x, z
    add w11, w24, w25
    sub w11, w11, #1
    fsub d4, d0, d3
    fcvtms w2, d4
    cmp w2, w23
    csel w2, w2, w23, gt            ; x_lo
    fadd d4, d0, d3
    fcvtms w3, d4
    cmp w3, w2
    csel w3, w3, w2, gt
    cmp w3, w10
    csel w3, w3, w10, lt            ; x_hi
    fsub d4, d2, d3
    fcvtms w4, d4
    cmp w4, w24
    csel w4, w4, w24, gt            ; z_lo
    fadd d4, d2, d3
    fcvtms w5, d4
    cmp w5, w4
    csel w5, w5, w4, gt
    cmp w5, w11
    csel w5, w5, w11, lt            ; z_hi
    fmul d5, d3, d3                 ; r * r
9:  cmp w2, w3
    b.gt 13f
    scvtf d6, w2
    fadd d6, d6, d20
    fsub d6, d6, d0
    fmul d6, d6, d6
    fsub d6, d5, d6                 ; what is left of r * r for z and y
    fcmp d6, #0.0
    b.ls 12f
    sub w6, w2, w23
    mul w6, w6, w25
    sub w6, w6, w24
    mov w7, w4
10: cmp w7, w5
    b.gt 12f
    scvtf d7, w7
    fadd d7, d7, d20
    fsub d7, d7, d2
    fmul d7, d7, d7
    fsub d7, d6, d7
    fcmp d7, #0.0
    b.ls 11f
    fsqrt d7, d7
    fsub d16, d1, d20
    fsub d17, d16, d7
    fadd d18, d16, d7
    fcvtms w12, d17                 ; the cells whose centre is strictly inside
    add w12, w12, #1
    fcvtps w13, d18
    sub w13, w13, #1
    mov w14, #MIN_Y
    cmp w12, w14
    csel w12, w12, w14, gt
    mov w14, #MAX_Y-1
    cmp w13, w14
    csel w13, w13, w14, lt
    cmp w12, w13
    b.gt 11f
    add w14, w6, w7
    add x14, x9, w14, sxtw #3
    ldp w15, w16, [x14]
    cmp w12, w15
    csel w15, w12, w15, lt
    cmp w13, w16
    csel w16, w13, w16, gt
    stp w15, w16, [x14]
11: add w7, w7, #1
    b 10b
12: add w2, w2, #1
    b 9b
13: subs w1, w1, #1
    b.ne 8b

    ; Replace. With a chance of discarding, every cell of the vein takes a draw in a fixed order,
    ; inside this chunk or not, so all chunks see the same draws.
    ldp w0, w1, [x28, #F_BX]
    sub w23, w23, w0
    sub w24, w24, w1
    FADDR x20, F_COL
    ldr s9, [x22, #OR_DISCARD]
    fmov s10, #1.0
    mov w27, #0                     ; x offset
14: mov w26, #0                     ; z offset
15: ldr w21, [x20]                  ; y
    ldr w0, [x20, #4]
    cmp w21, w0
    b.gt 24f
    add w1, w23, w27
    add w2, w24, w26
    mov x25, #0                     ; the block's address, or 0 outside this chunk
    orr w3, w1, w2
    cmp w3, #15
    b.hi 16f
    add w3, w21, #64
    lsl w3, w3, #8
    orr w3, w3, w2, lsl #4
    orr w3, w3, w1
    add x25, x19, #CH_BLOCKS
    add x25, x25, x3
16: fcmp s9, #0.0
    b.eq 18f                        ; nothing is discarded
    fcmp s9, s10
    b.eq 17f                        ; always look for air
    add x0, x28, #F_CELL
    bl _wr_float
    fcmp s0, s9
    b.ge 18f
17: cbz x25, 22f
    bl touches_air
    cbnz w0, 21f
18: cbz x25, 22f
    ldrb w0, [x25]
    cmp w0, #OB_STONE
    ccmp w0, #OB_DEEPSLATE, #4, ne
    b.ne 21f
    ldr w0, [x22, #OR_BLOCK]
    strb w0, [x25]
21: add x25, x25, #256
22: ldr w0, [x20, #4]
    add w21, w21, #1
    cmp w21, w0
    b.le 16b
24: add x20, x20, #8
    ldr w0, [x22, #OR_REACH]
    lsl w0, w0, #1
    add w26, w26, #1
    cmp w26, w0
    b.lo 15b
    add w27, w27, #1
    cmp w27, w0
    b.lo 14b
    LEAVE

; touches_air: for the block at x25, height w21 -> w0 = 1 if a neighbour is air. Neighbours in
; other chunks are unknown and count as not air. Outside the world counts as air, as in Horizon.
touches_air:
    add x1, x19, #CH_BLOCKS
    sub x1, x25, x1
    mov w0, #1
    cmp w21, #MIN_Y
    b.eq 9f
    ldrb w2, [x25, #-256]
    cbz w2, 9f
    cmp w21, #MAX_Y-1
    b.eq 9f
    ldrb w2, [x25, #256]
    cbz w2, 9f
    tst x1, #15
    b.eq 1f
    ldrb w2, [x25, #-1]
    cbz w2, 9f
1:  mvn w3, w1
    tst w3, #15
    b.eq 2f
    ldrb w2, [x25, #1]
    cbz w2, 9f
2:  tst x1, #0xf0
    b.eq 3f
    ldrb w2, [x25, #-16]
    cbz w2, 9f
3:  tst w3, #0xf0
    b.eq 4f
    ldrb w2, [x25, #16]
    cbz w2, 9f
4:  mov w0, #0
9:  ret

; surface_at(w0 x, w1 z relative to the chunk) -> w0 y, w1 biome
surface_at:
    ldp w2, w3, [x28, #F_BX]
    add w0, w0, w2
    add w1, w1, w3
    b _terrain_surface

; place_clay: one disk per source chunk where the ground is under water
place_clay:
    ENTER
    mov w21, #0
1:  add x0, x28, #F_DECO
    ldr x1, [x0, w21, uxtw #3]
    add x0, x28, #F_RNG
    mov w2, #IX_CLAY
    mov w3, #STEP_ORES
    bl _wr_feature_seed
    BOUND #16
    mov w22, w0
    BOUND #16
    mov w23, w0
    BOUND #2
    add w24, w0, #2                 ; radius
    SOURCE_XZ w21
    add w22, w22, w0
    add w23, w23, w1
    add w0, w22, #3
    cmp w0, #15+6
    b.hi 9f
    add w0, w23, #3
    cmp w0, #15+6
    b.hi 9f
    mov w0, w22
    mov w1, w23
    bl surface_at
    cmp w0, #MIN_GROUND
    b.ge 9f
    add w25, w0, #1+64              ; layer of the centre
    neg w2, w24                     ; dz
2:  neg w3, w24                     ; dx
3:  mul w4, w2, w2
    madd w4, w3, w3, w4
    mul w5, w24, w24
    cmp w4, w5
    b.gt 6f
    add w4, w22, w3
    add w5, w23, w2
    orr w6, w4, w5
    cmp w6, #15
    b.hi 6f
    orr w4, w4, w5, lsl #4
    mov w6, #-1
4:  add w7, w25, w6
    cmp w7, #WORLD_H
    b.hs 5f
    add w7, w4, w7, lsl #8
    add x8, x19, #CH_BLOCKS
    ldrb w9, [x8, w7, uxtw]
    cmp w9, #OB_DIRT
    b.ne 5f
    mov w9, #OB_CLAY
    strb w9, [x8, w7, uxtw]
5:  add w6, w6, #1
    cmp w6, #1
    b.le 4b
6:  add w3, w3, #1
    cmp w3, w24
    b.le 3b
    add w2, w2, #1
    cmp w2, w24
    b.le 2b
9:  add w21, w21, #1
    cmp w21, #9
    b.lo 1b
    LEAVE

; place_trees: lists the attempts of all nine chunks, decides about those that can reach this one,
; then writes all leaves, and all trunks after them so that trunks always win.
place_trees:
    ENTER
    FADDR x22, F_TREES
    mov w21, #0
1:  add x0, x28, #F_DECO
    ldr x1, [x0, w21, uxtw #3]
    add x0, x28, #F_RNG
    mov w2, #IX_TREES
    mov w3, #STEP_PLANTS
    bl _wr_feature_seed
    ; Attempts per biome
    ADR x23, tree_counts
    add x24, x28, #F_COUNTS
    mov w0, #10
    umaddl x24, w21, w0, x24
    mov w25, #10
2:  ldrb w26, [x23], #1
    ldrb w27, [x23], #1
    BOUND w27                       ; 0 and no draw for a bound of 0
    add w0, w0, #1
    cmp w27, #0
    ccmp w0, w27, #0, ne
    cinc w26, w26, eq
    strb w26, [x24], #1
    subs w25, w25, #1
    b.ne 2b
    ; Positions
    mov w23, #0
3:  BOUND #16
    mov w24, w0
    BOUND #16
    mov w25, w0
    SOURCE_XZ w21
    add w24, w24, w0
    add w25, w25, w1
    stp w24, w25, [x22, #TE_X]
    add x0, x28, #F_RNG
    bl _wr_float
    str s0, [x22, #TE_PICK]
    str wzr, [x22, #TE_STATE]
    stp w23, w21, [x22, #TE_TRY]
    add x0, x28, #F_RNG
    bl _wr_long
    str x0, [x22, #TE_SEED]
    str wzr, [x22, #TE_KEEP]
    add x22, x22, #TE_SIZE
    add w23, w23, #1
    cmp w23, #TREE_TRIES
    b.lo 3b
    add w21, w21, #1
    cmp w21, #9
    b.lo 1b

    ; Leaves reach at most three blocks from the trunk
    FADDR x22, F_TREES
    mov w21, #NTREES
4:  ldp w0, w1, [x22, #TE_X]
    add w0, w0, #3
    add w1, w1, #3
    cmp w0, #15+6
    ccmp w1, #15+6, #2, ls
    b.hi 5f
    mov x0, x22
    bl tree_stands
    str w0, [x22, #TE_KEEP]
    cbz w0, 5f
    mov x0, x22
    bl grow_leaves
5:  add x22, x22, #TE_SIZE
    subs w21, w21, #1
    b.ne 4b

    FADDR x22, F_TREES
    mov w21, #NTREES
6:  ldr w0, [x22, #TE_KEEP]
    cbz w0, 8f
    ldp w0, w1, [x22, #TE_X]
    orr w2, w0, w1
    cmp w2, #15
    b.hi 8f
    orr w0, w0, w1, lsl #4
    ldr w1, [x22, #TE_GROUND]
    add w1, w1, #64
    orr w0, w0, w1, lsl #8
    add x1, x19, #CH_BLOCKS
    add x0, x1, w0, uxtw
    mov w2, #OB_DIRT
    strb w2, [x0]
    ldr w2, [x22, #TE_KIND]
    ADR x3, tree_kinds
    add x3, x3, x2, lsl #3
    ldrb w4, [x3, #3]
    ldr w5, [x22, #TE_H]
7:  add x0, x0, #256
    strb w4, [x0]                   ; everything above the topmost solid block is free
    subs w5, w5, #1
    b.ne 7b
8:  add x22, x22, #TE_SIZE
    subs w21, w21, #1
    b.ne 6b
    LEAVE

; tree_usable(x0 TE) -> w0 = 1 if its biome wants this attempt and the ground is dry. Then the
; shape is known too. Asks _terrain_surface once and remembers the answer.
tree_usable:
    ldr w1, [x0, #TE_STATE]
    cbz w1, 1f
    cmp w1, #TS_YES
    cset w0, eq
    ret
1:  ENTER
    mov x21, x0
    mov w1, #TS_NO
    str w1, [x21, #TE_STATE]
    ldp w0, w1, [x21, #TE_X]
    bl surface_at
    mov w23, w1
    str w0, [x21, #TE_GROUND]
    cmp w0, #MIN_GROUND
    b.lt 8f
    ; Mountains are bare higher up. Whether a neighbour chunk has rock or grass there is not known.
    cmp w1, #BIOME_MOUNTAINS
    mov w2, #TREE_LINE
    mov w3, #MAX_Y-32
    csel w2, w2, w3, eq
    cmp w0, w2
    b.gt 8f
    ldp w2, w3, [x21, #TE_TRY]
    add x4, x28, #F_COUNTS
    mov w5, #10
    umaddl x4, w3, w5, x4
    ldrb w4, [x4, w1, uxtw]
    cmp w2, w4
    b.hs 8f
    ldr s0, [x21, #TE_PICK]
    mov w22, #K_OAK
    cmp w1, #BIOME_FOREST
    b.eq 2f
    cmp w1, #BIOME_BIRCH_FOREST
    b.eq 3f
    cmp w1, #BIOME_TAIGA
    b.eq 4f
    cmp w1, #BIOME_SNOWY
    b.eq 5f
    cmp w1, #BIOME_MOUNTAINS
    b.eq 6f
    cmp w1, #BIOME_SWAMP
    b.ne 7f
    mov w22, #K_SWAMP
    b 7f
2:  MOV32 w3, 0x3e4ccccd            ; forest: a birch with chance 0.2
    fmov s1, w3
    fcmp s0, s1
    b.pl 7f
3:  mov w22, #K_BIRCH
    b 7f
4:  MOV32 w3, 0x3eaaaaab            ; taiga: a pine with chance 1/3
    fmov s1, w3
    fcmp s0, s1
    mov w22, #K_SPRUCE
    cinc w22, w22, mi
    b 7f
5:  mov w22, #K_SPRUCE
    b 7f
6:  MOV32 w3, 0x3f2a7efa            ; mountains: a spruce with chance 0.666
    fmov s1, w3
    fcmp s0, s1
    b.mi 5b
7:  str w22, [x21, #TE_KIND]
    mov x0, x21
    bl tree_shape
    mov w1, #TS_YES
    str w1, [x21, #TE_STATE]
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; tree_shape(x0 TE): starts the tree's own stream and draws height, foliage height and leaf radius
; in the order of TreeFeature::do_place. The foliage continues with the same stream.
tree_shape:
    ENTER
    mov x21, x0
    ldr x1, [x21, #TE_SEED]
    add x0, x28, #F_RNG
    mov w2, #0
    mov w3, #0
    bl _wr_feature_seed
    ldr w22, [x21, #TE_KIND]
    ADR x23, tree_kinds
    add x23, x23, x22, lsl #3
    ldrb w24, [x23]
    ldrb w1, [x23, #1]
    BOUND w1
    add w24, w24, w0
    ldrb w1, [x23, #2]
    BOUND w1
    add w24, w24, w0                ; trunk height
    mov w25, #3                     ; foliage height
    mov w26, #2                     ; leaf radius
    cmp w22, #K_SPRUCE
    b.eq 1f
    cmp w22, #K_PINE
    b.eq 2f
    cmp w22, #K_SWAMP
    cinc w26, w26, eq
    mov w27, w26
    b 9f
1:  BOUND #2
    sub w25, w24, #1
    sub w25, w25, w0
    cmp w25, #4
    mov w1, #4
    csel w25, w25, w1, gt
    BOUND #2
    add w26, w0, #2
    mov w27, w26
    b 9f
2:  BOUND #2
    add w25, w0, #3
    sub w1, w24, w25
    add w1, w1, #1
    BOUND w1
    add w26, w0, #1
    sub w27, w25, #1                ; the crown is too short for a larger radius
    cmp w26, w27
    csel w27, w26, w27, lt
9:  stp w24, w25, [x21, #TE_H]
    stp w26, w27, [x21, #TE_LR]
    LEAVE

; tree_stands(x0 TE) -> w0 = 1 if the tree grows. Seen the same way from every chunk.
tree_stands:
    ENTER
    mov x21, x0
    bl tree_usable
    cbz w0, 8f
    ; In vanilla a sapling position under an existing canopy fails, because the leaves are the
    ; ground there. Here an earlier usable attempt whose canopy covers this one wins.
    FADDR x22, F_TREES
1:  cmp x22, x21
    b.hs 3f
    ldp w0, w1, [x22, #TE_X]
    ldp w2, w3, [x21, #TE_X]
    subs w0, w0, w2
    cneg w23, w0, mi
    subs w1, w1, w3
    cneg w24, w1, mi
    cmp w23, #3
    ccmp w24, #3, #2, ls
    b.hi 2f
    mov x0, x22
    bl tree_usable
    cbz w0, 2f
    ldr w1, [x22, #TE_REACH]
    cmp w23, w1
    ccmp w24, w1, #2, ls
    b.hi 2f
    ldr w2, [x22, #TE_KIND]         ; the corners of a conifer are open
    sub w2, w2, #K_SPRUCE
    cmp w2, #1
    b.hi 8f
    cmp w23, w1
    ccmp w24, w1, #0, eq
    b.ne 8f
2:  add x22, x22, #TE_SIZE
    b 1b
    ; The minimum size check: from height 1 (conifers 2) on, one block (conifers 2) around the trunk
    ; must be free. The ground is a height field, so the four corners stand for the square.
3:  ldr w0, [x21, #TE_KIND]
    sub w0, w0, #K_SPRUCE
    cmp w0, #1
    mov w22, #1
    cinc w22, w22, ls
    ldr w23, [x21, #TE_GROUND]
    add w23, w23, w22               ; highest ground allowed there
    mov w24, #3
4:  ldp w0, w1, [x21, #TE_X]
    tst w24, #1
    cneg w2, w22, ne
    tst w24, #2
    cneg w3, w22, ne
    add w0, w0, w2
    add w1, w1, w3
    bl surface_at
    cmp w0, w23
    b.gt 8f
    subs w24, w24, #1
    b.pl 4b
    ; The trunk's own chunk also looks at the ground itself. It is solid by contract.
    ldp w0, w1, [x21, #TE_X]
    orr w2, w0, w1
    cmp w2, #15
    b.hi 7f
    orr w0, w0, w1, lsl #4
    FADDR x1, F_TOPS
    ldrsh w0, [x1, w0, uxtw #1]
    ldr w1, [x21, #TE_GROUND]
    cmp w0, w1
    b.ne 8f
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; grow_leaves(x0 TE): FoliagePlacer::create_foliage for the blob, spruce and pine placers
grow_leaves:
    ENTER
    mov x21, x0
    bl tree_shape
    ldp w22, w23, [x21, #TE_KIND]   ; kind, trunk height
    ldp w24, w25, [x21, #TE_FH]     ; foliage height, leaf radius
    ldr w0, [x21, #TE_GROUND]
    add w23, w23, w0
    add w23, w23, #1                ; y of the block above the trunk, layer 0
    ldp w0, w1, [x21, #TE_X]
    stp w0, w1, [x28, #F_LX]
    ADR x2, tree_kinds
    add x2, x2, x22, lsl #3
    ldrb w0, [x2, #4]
    sub w1, w22, #K_SPRUCE
    cmp w1, #1
    cset w1, ls
    stp w0, w1, [x28, #F_LEAF]
    cmp w22, #K_SPRUCE
    b.eq 3f
    cmp w22, #K_PINE
    b.eq 6f

    ; Blob: two narrow layers on top, two wide ones below
    mov w26, #0                     ; layer
1:  cmp w26, #-2
    sub w1, w25, #1
    cinc w1, w1, le
    mov w0, w26
    bl leaf_row
    sub w26, w26, #1
    adds w0, w26, w24
    b.pl 1b
    LEAVE

    ; Spruce: the radius grows downwards and falls back again and again
3:  BOUND #3
    mov w26, w0
    BOUND #2
    mov w27, w0                     ; radius
    mov w21, #1                     ; radius it falls back at
    mov w22, #0                     ; radius it falls back to
4:  mov w0, w26
    mov w1, w27
    bl leaf_row
    cmp w27, w21
    b.lt 5f
    mov w27, w22
    mov w22, #1
    add w21, w21, #1
    cmp w21, w25
    csel w21, w21, w25, lt
    b 55f
5:  add w27, w27, #1
55: sub w26, w26, #1
    adds w0, w26, w24
    b.pl 4b
    LEAVE

    ; Pine: a short cone whose last layer is drawn in
6:  mov w26, #1
    mov w27, #0
7:  mov w0, w26
    mov w1, w27
    bl leaf_row
    sub w0, w24, #2                 ; the layer above the last one is 2 - foliage height
    cmn w26, w0
    b.ne 8f
    cbz w27, 8f
    sub w27, w27, #1
    b 9f
8:  cmp w27, w25
    cinc w27, w27, lt
9:  sub w26, w26, #1
    add w0, w26, w24
    cmp w0, #1
    b.ge 7b
    LEAVE

; leaf_row(w0 layer, w1 radius), w23 = y of layer 0, tree in F_LX..F_CONIFER: one square of leaves.
; The corners of a blob layer are left to chance, and those draws are taken for every chunk.
leaf_row:
    ENTER
    mov w25, w0
    mov w24, w1
    add w0, w0, w23
    add w0, w0, #64
    add x26, x19, #CH_BLOCKS
    add x26, x26, x0, lsl #8        ; the layer's blocks. Trees stay well inside the world.
    ldr w27, [x28, #F_CONIFER]
    neg w21, w24                    ; dx
1:  neg w22, w24                    ; dz
2:  cmp w21, #0
    cneg w0, w21, lt
    cmp w22, #0
    cneg w1, w22, lt
    cmp w0, w24
    ccmp w1, w24, #0, eq
    b.ne 4f
    cbz w27, 3f
    cbnz w24, 5f
    b 4f
3:  BOUND #2
    cbz w0, 5f
    cbz w25, 5f
4:  ldp w0, w1, [x28, #F_LX]
    add w0, w0, w21
    add w1, w1, w22
    orr w2, w0, w1
    cmp w2, #15
    b.hi 5f
    orr w0, w0, w1, lsl #4
    ldrb w1, [x26, w0, uxtw]
    cbnz w1, 5f
    ldr w1, [x28, #F_LEAF]
    strb w1, [x26, w0, uxtw]
5:  add w22, w22, #1
    cmp w22, w24
    b.le 2b
    add w21, w21, #1
    cmp w21, w24
    b.le 1b
    LEAVE

; place_patches: flowers, grass, pumpkins, cactuses. A try sits on the ground of its own column.
; Vanilla tries at the height of the patch's centre plus a random offset, and on level ground only
; the tries with offset 0 land, so the offset is drawn and must be 0 here too.
place_patches:
    ENTER
    ADR x21, patches
1:  mov w22, #0                     ; source chunk
2:  mov w23, #0                     ; attempt
3:  add x0, x28, #F_DECO
    ldr x1, [x0, w22, uxtw #3]
    ldr w2, [x21, #PR_INDEX]
    add w2, w23, w2, lsl #6
    add x0, x28, #F_RNG
    mov w3, #STEP_PATCH
    bl _wr_feature_seed
    add x0, x28, #F_RNG
    bl _wr_float
    ldr s1, [x21, #PR_CHANCE]
    fcmp s0, s1
    b.pl 8f
    BOUND #16
    mov w24, w0
    BOUND #16
    mov w25, w0
    SOURCE_XZ w22
    add w24, w24, w0                ; centre
    add w25, w25, w1
    ldr w2, [x21, #PR_XZ]
    sub w2, w2, #1
    add w3, w2, w2
    add w3, w3, #15
    add w0, w24, w2
    cmp w0, w3
    b.hi 8f                         ; no try can reach this chunk
    add w0, w25, w2
    cmp w0, w3
    b.hi 8f
    ldr w26, [x21, #PR_TRIES]
4:  bl patch_try
    subs w26, w26, #1
    b.ne 4b
8:  add w23, w23, #1
    ldr w0, [x21, #PR_MOST]
    cmp w23, w0
    b.lo 3b
    add w22, w22, #1
    cmp w22, #9
    b.lo 2b
    add x21, x21, #PR_SIZE
    ADR x0, patches_end
    cmp x21, x0
    b.lo 1b
    LEAVE

; patch_try: one try of the patch in place_patches' registers: x21 row, w23 attempt, w24/w25 centre
patch_try:
    ENTER
    ldr w1, [x21, #PR_XZ]
    BOUND w1
    add w24, w24, w0
    ldr w1, [x21, #PR_XZ]
    BOUND w1
    sub w24, w24, w0                ; x
    ldr w1, [x21, #PR_Y]
    BOUND w1
    mov w27, w0
    ldr w1, [x21, #PR_Y]
    BOUND w1
    sub w27, w27, w0                ; height offset
    ldr w1, [x21, #PR_XZ]
    BOUND w1
    add w25, w25, w0
    ldr w1, [x21, #PR_XZ]
    BOUND w1
    sub w25, w25, w0                ; z
    ; Which flower, or how tall a cactus
    ldr w20, [x21, #PR_KIND]
    mov w22, #0
    cmp w20, #PK_GRASS
    b.eq 1f
    cmp w20, #PK_PUMPKIN
    b.eq 1f
    BOUND #3
    mov w22, w0
    cmp w20, #PK_CACTUS
    b.ne 1f
    add w1, w22, #1
    BOUND w1
    add w22, w0, #1
1:  cbnz w27, 9f
    orr w0, w24, w25
    cmp w0, #15
    b.hi 9f
    orr w26, w24, w25, lsl #4       ; column
    ; Does the biome of this column want the attempt?
    add x0, x19, #CH_BIOME
    ldrb w0, [x0, w26, uxtw]
    add x1, x21, #PR_COUNTS
    ldrb w0, [x1, w0, uxtw]
    cmp w23, w0
    b.hs 9f
    FADDR x0, F_TOPS
    ldrsh w0, [x0, w26, uxtw #1]
    add w0, w0, #64
    cmp w0, #WORLD_H-8
    b.hs 9f                         ; also when the column has no ground
    orr w0, w26, w0, lsl #8
    add x1, x19, #CH_BLOCKS
    add x0, x1, x0                  ; the ground
    ldrb w1, [x0, #256]
    cbnz w1, 9f
    ldrb w2, [x0]
    cmp w20, #PK_CACTUS
    b.eq 5f
    IS_SOIL w2
    b.ne 9f
    mov w1, #OB_SHORT_GRASS
    cmp w20, #PK_GRASS
    b.eq 4f
    b.hi 3f
    ; Flowers: two poppies to a dandelion, in the plains the other way round
    mov w1, #OB_POPPY
    mov w3, #OB_DANDELION
    cmp w20, #PK_FLOWER_PLAINS
    mov w4, #1
    cinc w4, w4, ne
    cmp w22, w4
    csel w1, w1, w3, lo
    b 4f
3:  mov w1, #OB_PUMPKIN              ; pumpkins only stand on grass
    cmp w2, #OB_DIRT
    b.eq 9f
4:  strb w1, [x0, #256]
    b 9f

    ; Cactus: on sand, nothing solid beside it. It stays off the chunk's edge so that all four sides
    ; can be seen.
5:  cmp w2, #OB_SAND
    b.ne 9f
    sub w1, w24, #1
    sub w2, w25, #1
    cmp w1, #13
    ccmp w2, #13, #2, ls
    b.hi 9f
    ADR x8, _block_props
    mov w7, #OB_CACTUS
6:  add x0, x0, #256
    ldrb w1, [x0]
    cbnz w1, 9f
    ldrb w1, [x0, #-1]
    ldrb w2, [x0, #1]
    ldrb w3, [x0, #-16]
    ldrb w4, [x0, #16]
    FLAGS x5, 1, x8
    FLAGS x5, 2, x8
    FLAGS x5, 3, x8
    FLAGS x5, 4, x8
    orr w1, w1, w2
    orr w3, w3, w4
    orr w1, w1, w3
    tbnz w1, #0, 9f                 ; BF_SOLID
    strb w7, [x0]
    subs w22, w22, #1
    b.ne 6b
9:  LEAVE

; place_snow: the snow of the freeze_top_layer feature, on the highest full block or leaves where it is
; cold enough. Grass under snow turns snowy. The base terrain already froze its water.
place_snow:
    ENTER
    ; Grass that no snow will cover must not look snowy
    FADDR x1, F_TOPS
    add x2, x19, #CH_BLOCKS
    mov w3, #0
1:  ldrsh w4, [x1], #2
    adds w4, w4, #64
    b.mi 2f
    orr w4, w3, w4, lsl #8
    ldrb w5, [x2, w4, uxtw]
    cmp w5, #OB_SNOWY_GRASS
    b.ne 2f
    mov w5, #OB_GRASS_BLOCK
    strb w5, [x2, w4, uxtw]
2:  add w3, w3, #1
    cmp w3, #256
    b.lo 1b

    bl find_tops                    ; now with trees
    FADDR x1, F_TOPS
    add x2, x19, #CH_BLOCKS
    add x3, x19, #CH_BIOME
    ADR x4, snow_from
    ADR x5, _block_props
    mov w6, #0                      ; column
3:  ldrsh w7, [x1], #2              ; highest solid block
    ldrb w8, [x3, w6, uxtw]
    ldrsh w8, [x4, w8, uxtw #1]     ; first y with snow
    add w9, w7, #1                  ; where the snow would lie
    cmp w9, w8
    b.lt 8f
    adds w9, w7, #64
    b.mi 8f
    cmp w9, #WORLD_H-1
    b.hs 8f
    orr w9, w6, w9, lsl #8
    add x9, x2, x9
    ldrb w10, [x9]
    add x11, x5, x10, lsl #5
    ldrb w11, [x11, #BP_SHAPE]
    cmp w11, #SH_CUBE
    b.ne 8f
    cmp w10, #OB_ICE
    b.eq 8f
    ldrb w11, [x9, #256]
    cmp w11, #OB_SNOW
    b.eq 6f
    cbnz w11, 8f
    mov w11, #OB_SNOW
    strb w11, [x9, #256]
6:  cmp w10, #OB_GRASS_BLOCK
    b.ne 8f
    mov w10, #OB_SNOWY_GRASS
    strb w10, [x9]
8:  add w6, w6, #1
    cmp w6, #256
    b.lo 3b
    LEAVE
