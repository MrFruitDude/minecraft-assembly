; Section mesher: the visible faces of 16x16x16 blocks with Horizon's smooth light.
;
; For whoever reads the vertices:
; - MV_SKY and MV_BLK are 0..255: light level * 17, so averaged light keeps its fractions. The
;   shader divides by 255.
; - MV_AO 4..0 are Horizon's brightness 1.0, 0.8, 0.6, 0.4, 0.2 (0.2 + 0.2 * ao).
; - MV_FACE picks the directional shade. Plants and torches are not shaded by direction in
;   Horizon, so all their quads say FACE_UP. It is not the geometric normal there.
; - MVF_WAVE_WATER and MVF_WAVE_PLANT are per vertex: set only on the vertices that move.
;   The other flags are the same on all four.
;
; Method: copy the states and light around the section into a window on the stack, turn states into
; render ids and attribute bits (_st_fast), find the cells that can show anything with one bit mask per row, then
; emit their faces from vertex templates.
;
; The window has a border of 2 blocks, as in Horizon (Padded): whether light passes around a
; corner is read two blocks out from the face.
;
; Differences from Horizon: liquids are flat at 14/16 (no slopes, flow direction or overlay
; texture; corners still rise to a full block beside a higher column, so no gaps open), plants
; are not moved off the block centre and textures are not turned at random. Horizon never turns the
; quad diagonal for occlusion; API.md asks for it.
;
; Shapes: a render id below NUM_OLD is drawn by the templates here, RID_MODEL by the function given to
; _mesh_set_models (docs/PARITY-mesh.md). All fluid states are drawn as full sources.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "wormhole.inc"

; Window: P cells along x, rows along z, layers along y, starting at -2,-2,-2
.set P, 20
.set PP, P*P
.set N3, P*P*P

; Stack frame
.set F_IDS, 0
.set F_ATT, N3
.set F_LGT, 2*N3
.set F_OPM, 3*N3            ; u64[18][18]: opaque cells of a row, 4 bits per cell
.set F_OUT, F_OPM + 18*18*8
.set F_OBASE, F_OUT + 16    ; buffer start, then the last write position with room for a block
.set F_OLIM, F_OBASE + 8
.set F_TBASE, F_OBASE + 16
.set F_TLIM, F_TBASE + 8
.set F_LH, F_TBASE + 16     ; u16[4]: liquid height at NW, SW, SE, NE
.set F_LQ, F_LH + 16        ; one liquid quad
.set F_POS, F_LQ + 64       ; v30 of the block
.set F_WX, F_POS + 16       ; i32 world position of the section, x y z
.set F_CELL, F_WX + 16      ; pointer to the block in F_STA
.set F_QP, F_CELL + 16      ; quad pointer, quads left in the run
.set F_RUN, F_QP + 16       ; next run, runs left
.set F_MQ, F_RUN + 16
.set F_FLU, F_MQ + MQ_SIZE  ; the render id again, but OB_WATER for a wet model
.set F_STA, F_FLU + N3      ; u16 states
.set F_NBR, F_STA + 2*N3    ; the nine chunks
.set F_TTAG, F_NBR + 8      ; u8[4]: 1 + the layer a plane of F_TINT was made for, 0 for none yet
.set F_RGB, F_NBR + 16      ; v31 of a model quad
.set F_TINT, F_RGB + 16     ; u32[4][256]: blended grass, foliage, water and dry foliage colours by z<<4|x
.set F_SIZE, F_TINT + 4*1024

.set BLOCK_MAX, MESH_MAXQ + 16  ; more quads than one block can make (a liquid makes 11)
.set FIRST_CAP, 1024        ; quads in a new buffer

.if F_SIZE & 15
    .error "the frame is not a multiple of 16"
.endif
.zerofill __DATA,__bss,model_fn,8,3
.zerofill __DATA,__bss,tint_fn,8,3
.globl _mesh_veil
.zerofill __DATA,__common,_mesh_veil,8,3    ; 0, or two VE* of wormhole.inc: blocks that are drawn as others. Any thread reads them

; Layers with biomes of their own: 0 while a column has one biome, 12 once each 4x4x4 cell has, 15 with the zoom
.set TINT_LAYERS, 0

; TINT_* -> bytes red, green, blue, 255. The biome tints are those of the plains, for a mesher without tint_fn.
.macro RGB c
    .long ((\c) >> 16 & 255) | ((\c) & 0xff00) | ((\c) & 255) << 16 | 0xff000000
.endm
.section __DATA,__data
.p2align 2
tints:
    RGB 0xffffff
    RGB 0x91bd59
    RGB 0x77ab2f
    RGB 0x3f76e4
    RGB 0x80a755
    RGB 0x619961
    RGB 0xa26a2d
    RGB 0xe0c71c
    RGB 0x208030
.rept 256-9
    RGB 0xffffff
.endr
.text

.section __TEXT,__const
.p2align 4
; Vertex templates: MV records with position, face, uv and per-vertex flags filled in
.macro V x, y, z, face, u, v, flags=0
    .short (\x)*16, (\y)*16, (\z)*16
    .byte \face, 0, \u, \v
    .short 0, 0
    .byte 0, \flags
.endm
; One face of a box in 1/16 block. Vertex order and uv corners as in Horizon's bake.rs.
.macro BF face, x0, y0, z0, x1, y1, z1, u0, v0, u1, v1, mark
.if \face == FACE_DOWN
    V \x0, \y0, \z1, \mark, \u0, \v0
    V \x0, \y0, \z0, \mark, \u0, \v1
    V \x1, \y0, \z0, \mark, \u1, \v1
    V \x1, \y0, \z1, \mark, \u1, \v0
.elseif \face == FACE_UP
    V \x0, \y1, \z0, \mark, \u0, \v0
    V \x0, \y1, \z1, \mark, \u0, \v1
    V \x1, \y1, \z1, \mark, \u1, \v1
    V \x1, \y1, \z0, \mark, \u1, \v0
.elseif \face == FACE_NORTH
    V \x1, \y1, \z0, \mark, \u0, \v0
    V \x1, \y0, \z0, \mark, \u0, \v1
    V \x0, \y0, \z0, \mark, \u1, \v1
    V \x0, \y1, \z0, \mark, \u1, \v0
.elseif \face == FACE_SOUTH
    V \x0, \y1, \z1, \mark, \u0, \v0
    V \x0, \y0, \z1, \mark, \u0, \v1
    V \x1, \y0, \z1, \mark, \u1, \v1
    V \x1, \y1, \z1, \mark, \u1, \v0
.elseif \face == FACE_WEST
    V \x0, \y1, \z0, \mark, \u0, \v0
    V \x0, \y0, \z0, \mark, \u0, \v1
    V \x0, \y0, \z1, \mark, \u1, \v1
    V \x0, \y1, \z1, \mark, \u1, \v0
.else
    V \x1, \y1, \z1, \mark, \u0, \v0
    V \x1, \y0, \z1, \mark, \u0, \v1
    V \x1, \y0, \z0, \mark, \u1, \v1
    V \x1, \y1, \z0, \mark, \u1, \v0
.endif
.endm
; A box as wide as the block and h/16 high
.macro FULLBOX h
    BF FACE_DOWN,  0,0,0, 16,\h,16, 0,0,16,16, FACE_DOWN
    BF FACE_UP,    0,0,0, 16,\h,16, 0,0,16,16, FACE_UP
    BF FACE_NORTH, 0,0,0, 16,\h,16, 0,16-\h,16,16, FACE_NORTH
    BF FACE_SOUTH, 0,0,0, 16,\h,16, 0,16-\h,16,16, FACE_SOUTH
    BF FACE_WEST,  0,0,0, 16,\h,16, 0,16-\h,16,16, FACE_WEST
    BF FACE_EAST,  0,0,0, 16,\h,16, 0,16-\h,16,16, FACE_EAST
.endm
t_cube: FULLBOX 16
t_slab: FULLBOX 8
t_snow: FULLBOX 2
; The sides are as wide as the block: their tile is clear at the edges except for spines
t_cactus:
    BF FACE_DOWN,  0,0,0, 16,16,16, 0,0,16,16, FACE_DOWN
    BF FACE_UP,    0,0,0, 16,16,16, 0,0,16,16, FACE_UP
    BF FACE_NORTH, 0,0,1, 16,16,15, 0,0,16,16, FACE_NORTH
    BF FACE_SOUTH, 0,0,1, 16,16,15, 0,0,16,16, FACE_SOUTH
    BF FACE_WEST,  1,0,0, 15,16,16, 0,0,16,16, FACE_WEST
    BF FACE_EAST,  1,0,0, 15,16,16, 0,0,16,16, FACE_EAST
t_torch:
    BF FACE_DOWN,  7,0,7, 9,10,9, 7,13,9,15, FACE_UP
    BF FACE_UP,    7,0,7, 9,10,9, 7,6,9,8,   FACE_UP
    BF FACE_NORTH, 7,0,7, 9,10,9, 7,6,9,16,  FACE_UP
    BF FACE_SOUTH, 7,0,7, 9,10,9, 7,6,9,16,  FACE_UP
    BF FACE_WEST,  7,0,7, 9,10,9, 7,6,9,16,  FACE_UP
    BF FACE_EAST,  7,0,7, 9,10,9, 7,6,9,16,  FACE_UP
; Two diagonal planes from 0.8/16 to 15.2/16, each once per side
.macro CROSSQ xa, za, xb, zb
    .short \xa, 256, \za
    .byte FACE_UP, 0, 0, 0
    .short 0, 0
    .byte 0, MVF_WAVE_PLANT
    .short \xa, 0, \za
    .byte FACE_UP, 0, 0, 16
    .short 0, 0
    .byte 0, 0
    .short \xb, 0, \zb
    .byte FACE_UP, 0, 16, 16
    .short 0, 0
    .byte 0, 0
    .short \xb, 256, \zb
    .byte FACE_UP, 0, 16, 0
    .short 0, 0
    .byte 0, MVF_WAVE_PLANT
.endm
t_cross:
    CROSSQ 13, 13, 243, 243
    CROSSQ 243, 243, 13, 13
    CROSSQ 13, 243, 243, 13
    CROSSQ 243, 13, 13, 243

; Smooth light samples of a face (lighting.rs: Adjacency, Samples), 48 bytes per face.
; Offsets: the four side cells 0..3, the diagonals 02 03 12 13, then the sides one step further out.
; Then for vertices 0..3 which samples they average: side, side, diagonal, and the centre in lane 8.
.set C_down, -PP
.set C_up, PP
.set C_north, -P
.set C_south, P
.set C_west, -1
.set C_east, 1
; Corner k of the Rust uses sides KA, KB and diagonal KD
.set KA0, 3
.set KB0, 0
.set KD0, 5
.set KA1, 2
.set KB1, 0
.set KD1, 4
.set KA2, 2
.set KB2, 1
.set KD2, 6
.set KA3, 3
.set KB3, 1
.set KD3, 7
.macro AO n, a, b, c, d, k0, k1, k2, k3
    .short C_\a, C_\b, C_\c, C_\d
    .short C_\a+C_\c, C_\a+C_\d, C_\b+C_\c, C_\b+C_\d
    .short C_\a+C_\n, C_\b+C_\n, C_\c+C_\n, C_\d+C_\n
    .short 0, 0, 0, 0
    .byte KA\k0, KA\k1, KA\k2, KA\k3
    .byte KB\k0, KB\k1, KB\k2, KB\k3
    .byte KD\k0, KD\k1, KD\k2, KD\k3
    .byte 8, 8, 8, 8
.endm
ao_faces:
    AO down,  west, east, north, south, 0, 1, 2, 3
    AO up,    east, west, north, south, 2, 3, 0, 1
    AO north, up, down, east, west,     1, 2, 3, 0
    AO south, west, east, down, up,     0, 1, 2, 3
    AO west,  up, down, north, south,   1, 2, 3, 0
    AO east,  down, up, north, south,   3, 0, 1, 2
; For the diagonals in lanes 4..7: the two outer cells that can let light through
ao_outer:
    .byte 255,255,255,255, 0,0,1,1, 255,255,255,255,255,255,255,255
    .byte 255,255,255,255, 2,3,2,3, 255,255,255,255,255,255,255,255
; The vertex below each vertex of a side face: for occlusion bytes, then for light pairs
ao_below:
    .byte 1,1,2,2, 255,255,255,255
    .byte 2,3,2,3,4,5,4,5
steps:
    .long C_down, C_up, C_north, C_south, C_west, C_east

; Per shape and face: attribute bits of the neighbour that hide the face, 1 if the face lies on
; the block's side (light is then sampled outside), height in 1/8 block of the upper vertices
; for side faces lower than a block (else 8), 1 if the same block also hides it.
d_opaque:
    .byte MA_OPAQUE,1,8,0, MA_OPAQUE|MA_BOTTOM,1,8,0
    .byte MA_OPAQUE,1,8,0, MA_OPAQUE,1,8,0, MA_OPAQUE,1,8,0, MA_OPAQUE,1,8,0
d_leaves:
    .byte MA_OPAQUE,1,8,0, MA_OPAQUE,1,8,0
    .byte MA_OPAQUE,1,8,0, MA_OPAQUE,1,8,0, MA_OPAQUE,1,8,0, MA_OPAQUE,1,8,0
d_glass:
    .byte MA_OPAQUE,1,8,1, MA_OPAQUE,1,8,1
    .byte MA_OPAQUE,1,8,1, MA_OPAQUE,1,8,1, MA_OPAQUE,1,8,1, MA_OPAQUE,1,8,1
d_slab:
    .byte MA_OPAQUE,1,8,0, 0,0,8,0
    .byte MA_COVER8,1,4,0, MA_COVER8,1,4,0, MA_COVER8,1,4,0, MA_COVER8,1,4,0
d_snow:
    .byte MA_OPAQUE,1,8,0, 0,0,8,0
    .byte MA_COVER2,1,1,0, MA_COVER2,1,1,0, MA_COVER2,1,1,0, MA_COVER2,1,1,0
d_cactus:
    .byte MA_OPAQUE,1,8,1, MA_OPAQUE,1,8,1
    .byte 0,0,8,0, 0,0,8,0, 0,0,8,0, 0,0,8,0
d_torch:
    .byte MA_OPAQUE,1,8,0, 0,0,8,0
    .byte 0,0,8,0, 0,0,8,0, 0,0,8,0, 0,0,8,0

; Liquid corners NW, SW, SE, NE: the two cells beside the corner and the one across it
liq_corners:
    .short C_west, C_north, C_west+C_north, 0
    .short C_west, C_south, C_west+C_south, 0
    .short C_east, C_south, C_east+C_south, 0
    .short C_east, C_north, C_east+C_north, 0
liq_ring:
    .short -P-1, -P, -P+1, -1, 1, P-1, P, P+1
; Liquid faces by face id. Per vertex x, z (1/256), corner height to use or 4 for the bottom,
; u, v (255: from the height). Sides and bottom sit 1/256 inside so they do not flicker against glass.
.macro LV x, z, c, u, v
    .short \x, \z
    .byte \c, \u, \v, 0
.endm
liq_faces:
    LV 0,0,4,0,0
    LV 256,0,4,16,0
    LV 256,256,4,16,16
    LV 0,256,4,0,16

    LV 0,0,0,0,0
    LV 0,256,1,0,16
    LV 256,256,2,16,16
    LV 256,0,3,16,0

    LV 0,1,0,0,255
    LV 256,1,3,16,255
    LV 256,1,4,16,16
    LV 0,1,4,0,16

    LV 256,255,2,0,255
    LV 0,255,1,16,255
    LV 0,255,4,16,16
    LV 256,255,4,0,16

    LV 1,256,1,0,255
    LV 1,0,0,16,255
    LV 1,0,4,16,16
    LV 1,256,4,0,16

    LV 255,0,3,0,255
    LV 255,256,2,16,255
    LV 255,256,4,16,16
    LV 255,0,4,0,16

; r = sp + off for offsets over 12 bits
.macro FRAME r, off
    add \r, sp, #((\off) >> 12), lsl #12
    add \r, \r, #((\off) & 0xfff)
.endm

; _mesh_set_models(fn or NULL, w1 mode 0..2): who draws which states, see docs/PARITY-mesh.md.
; Main thread, while no mesh job runs. Needs _blocks_init before.
FN _mesh_set_models
    ADR x9, model_fn
    str x0, [x9]
    cmp x0, #0
    csel w0, wzr, w1, eq
    b _st_set_render

; _mesh_set_tints(fn or NULL, u32 fixed[256] or NULL): fn(chunk *n[9], w1 plane, u32 out[256], w3 world y) gives
; the blended colours of a layer by z<<4|x, plane 0 grass, 1 foliage, 2 water, 3 dry foliage. fixed: bytes red,
; green, blue, 255 by TINT_*. Main thread, while no mesh job runs.
FN _mesh_set_tints
    ADR x9, tint_fn
    str x0, [x9]
    cbz x1, 1f
    ADR x0, tints
    mov x2, #1024
    b _memcpy
1:  ret

; _mesh_set_fluids(w0 water, w1 lava): their tiles in MV_LAYER, else those of the old atlas. As above.
.section __DATA,__data
.p2align 2
fluid_tiles: .short T_WATER, T_LAVA
.text
.p2align 2
FN _mesh_set_fluids
    ADR x9, fluid_tiles
    strh w0, [x9]
    strh w1, [x9, #2]
    ret

; _mesh_section(chunk *n[9], w1 section from the bottom, MO *out). All nine chunks must exist.
; Registers while emitting: x19 translucent and x28 opaque write position, x20 cell in the id
; window, x21 its attribute, x22 its light, x23 block record, x24 cells left in the row,
; x25 row in the id window, x26 row in F_OPM, w27 y<<4|z.
FN _mesh_section
    ENTER F_SIZE
    stp xzr, xzr, [x2]
    stp xzr, xzr, [x2, #16]
    FRAME x9, F_OUT
    str x2, [x9]
    FRAME x9, F_NBR
    stp x0, xzr, [x9]               ; and F_TTAG
    ldr x9, [x0, #4*8]
    ldp w10, w11, [x9]              ; CH_X, CH_Z
    ldr x12, [x9, #CH_LVL]
    ldp w13, w21, [x12, #LVL_MINY]  ; w21 = layers of the level
    ldr w22, [x9, #CH_LFLAGS]
    sbfx w22, w22, #0, #1
    and w22, w22, #0xF0             ; w22 = light above it
    cmp w1, w21, lsr #4
    b.hs Lreturn
    lsl w10, w10, #4
    lsl w11, w11, #4
    add w13, w13, w1, lsl #4
    FRAME x12, F_WX
    stp w10, w13, [x12]
    str w11, [x12, #8]

    ; Nothing to do for a section of air
    uxtw x1, w1
    ldr x9, [x0, #4*8]
    add x9, x9, #CH_BLOCKS
    add x9, x9, x1, lsl #13
    mov w10, #128
1:  ldp q0, q1, [x9], #32
    ldp q2, q3, [x9], #32
    orr v0.16b, v0.16b, v1.16b
    orr v2.16b, v2.16b, v3.16b
    orr v0.16b, v0.16b, v2.16b
    umaxv b0, v0.16b
    fmov w11, s0
    cbnz w11, Lfill
    subs w10, w10, #1
    b.ne 1b
    b Lreturn

    ; Copy the window. x9 state destination, x10 light destination, w11 storage layer, w12 layers left
Lfill:
    FRAME x9, F_STA
    FRAME x10, F_LGT
    lsl w11, w1, #4
    sub w11, w11, #2
    mov w12, #P
Llayer:
    cmp w11, w21
    b.lo 3f
    ; Outside the level: open air above, dark bedrock below
    OLDST 14, OB_BEDROCK
    mov w13, w22
    cmp w11, #0
    csel w14, w14, wzr, lt
    csel w13, wzr, w13, lt
    dup v0.8h, w14
    dup v1.16b, w13
    mov w13, #PP/16
2:  stp q0, q0, [x9], #32
    str q1, [x10], #16
    subs w13, w13, #1
    b.ne 2b
    b 6f
    ; Three runs of rows: the last 2 of the north chunks, 16 of the middle, 2 of the south ones
3:  mov x13, x0
    mov w14, #14*16
    mov w15, #2
4:  ldp x3, x4, [x13], #16
    ldr x5, [x13], #8
    lsl w16, w11, #8
    add x14, x14, x16
    MOV32 x6, CH_LIGHT
    add x6, x6, x14
    add x7, x4, x6
    add x8, x5, x6
    add x6, x3, x6
    lsl x14, x14, #1
    add x14, x14, #CH_BLOCKS
    add x3, x3, x14
    add x4, x4, x14
    add x5, x5, x14
5:  ldr w16, [x3, #28]
    ldp q0, q1, [x4], #32
    ldr w17, [x5], #32
    str w16, [x9], #4
    stp q0, q1, [x9], #32
    str w17, [x9], #4
    ldrh w16, [x6, #14]
    ldr q0, [x7], #16
    ldrh w17, [x8], #16
    strh w16, [x10], #2
    str q0, [x10], #16
    strh w17, [x10], #2
    add x3, x3, #32
    add x6, x6, #16
    subs w15, w15, #1
    b.ne 5b
    mov w14, #0                     ; the next run starts at z = 0
    sub x16, x13, x0
    mov w17, #2
    cmp x16, #3*8
    mov w15, #16
    csel w15, w15, w17, eq
    cmp x16, #9*8
    b.ne 4b
6:  add w11, w11, #1
    subs w12, w12, #1
    b.ne Llayer
    adrp x9, _mesh_veil@PAGE
    ldr x9, [x9, _mesh_veil@PAGEOFF]
    cbnz x9, Lveil
Lveiled:

    ; States to render ids and attributes, and block light raised to what the block itself emits
    ADR x8, _st_fast
    ldr x8, [x8]
    FRAME x9, F_STA
    mov x10, sp
    FRAME x11, F_LGT
    FRAME x14, F_FLU
    movi v24.16b, #0xF0
    movi v25.16b, #0x0F
    movi v26.16b, #RID_MODEL_WET
    movi v27.16b, #OB_WATER
    movi v28.16b, #RID_MODEL
    mov w12, #N3/16
1:  ldp q0, q1, [x9], #32
    dup v2.8h, v0.h[0]
    cmeq v3.8h, v0.8h, v2.8h
    cmeq v4.8h, v1.8h, v2.8h
    and v3.16b, v3.16b, v4.16b
    uminv b3, v3.16b
    fmov w13, s3
    cbz w13, 2f
    ldurh w13, [x9, #-32]           ; mostly 16 times the same
    ldr w13, [x8, x13, lsl #2]
    fmov s16, w13
    dup v19.16b, v16.b[FS_RENDER]
    dup v18.16b, v16.b[FS_ATTR]
    dup v16.16b, v16.b[FS_LIGHT]
    b 3f
2:
.irp r, 4, 5, 6, 7
.irp i, 0, 1, 2, 3
    ldurh w13, [x9, #-32+2*(4*(\r-4)+\i)]
    add x13, x8, x13, lsl #2
    ld1 {v\r\().s}[\i], [x13]
.endr
.endr
    ; Four bytes per state: light, old id, attributes, render id
    uzp1 v16.16b, v4.16b, v5.16b
    uzp1 v17.16b, v6.16b, v7.16b
    uzp2 v18.16b, v4.16b, v5.16b
    uzp2 v19.16b, v6.16b, v7.16b
    uzp2 v3.16b, v16.16b, v17.16b
    uzp1 v16.16b, v16.16b, v17.16b
    uzp2 v19.16b, v18.16b, v19.16b
    mov v18.16b, v3.16b
3:  ldr q1, [x11]
    add x13, x10, #N3 & 0xff000
    str q18, [x13, #N3 & 0xfff]
    cmeq v5.16b, v19.16b, v26.16b
    mov v6.16b, v19.16b
    bit v6.16b, v27.16b, v5.16b
    str q6, [x14], #16
    str q19, [x10], #16
    ushr v3.16b, v16.16b, #4
    and v4.16b, v1.16b, v25.16b
    and v1.16b, v1.16b, v24.16b
    umax v4.16b, v4.16b, v3.16b
    orr v1.16b, v1.16b, v4.16b
    str q1, [x11], #16
    subs w12, w12, #1
    b.ne 1b
.if FS_LIGHT | (FS_ATTR-2) | (FS_RENDER-3)
    .error "the bytes of _st_fast are taken apart in their order"
.endif

    ; Opaque cells of the rows y, z = -1..16
    FRAME x9, F_ATT + PP + P + 2
    FRAME x10, F_OPM
    movi v1.16b, #MA_OPAQUE
    mov w11, #18
1:  mov w12, #18
2:  ldr q0, [x9]
    add x9, x9, #P
    cmtst v0.16b, v0.16b, v1.16b
    shrn v0.8b, v0.8h, #4
    str d0, [x10], #8
    subs w12, w12, #1
    b.ne 2b
    add x9, x9, #2*P
    subs w11, w11, #1
    b.ne 1b

    mov x19, #0
    mov x28, #0
    str xzr, [sp, #F_OBASE]
    str xzr, [sp, #F_OLIM]
    str xzr, [sp, #F_TBASE]
    str xzr, [sp, #F_TLIM]
    add x25, sp, #2*PP + 2*P + 2
    FRAME x26, F_OPM + 18*8 + 8
    mov w27, #0

    ; One row: cells that are not air and not enclosed by six opaque blocks
Lrow:
    ldr q0, [x25]
    cmtst v1.16b, v0.16b, v0.16b
    shrn v1.8b, v1.8h, #4
    fmov x9, d1
    cbz x9, Lrow_next
    mov w10, #N3
    add x10, x25, x10
    ldurb w11, [x10, #-1]
    ldrb w12, [x10, #16]
    and x11, x11, #MA_OPAQUE
    ldr x13, [x26]
    orr x11, x11, x13, lsl #4
    lsr x13, x13, #4
    orr x13, x13, x12, lsl #60
    and x11, x11, x13
    ldr x13, [x26, #-8]
    and x11, x11, x13
    ldr x13, [x26, #8]
    and x11, x11, x13
    ldr x13, [x26, #-18*8]
    and x11, x11, x13
    ldr x13, [x26, #18*8]
    and x11, x11, x13
    bic x24, x9, x11
    ands x24, x24, #0x1111111111111111
    b.eq Lrow_next
    ; Drop liquid, glass and ice between six of the same
    ldr q7, [x10]
    movi v6.16b, #MA_SELF
    cmtst v7.16b, v7.16b, v6.16b
    movi v6.16b, #RID_MODEL_WET     ; two models are not the same block
    cmhs v6.16b, v0.16b, v6.16b
    bic v7.16b, v7.16b, v6.16b
    ldur q1, [x25, #-1]
    ldur q2, [x25, #1]
    ldur q3, [x25, #-P]
    ldur q4, [x25, #P]
    sub x11, x25, #PP
    ldr q5, [x11]
    ldr q6, [x25, #PP]
.irp r, 1, 2, 3, 4, 5, 6
    cmeq v\r\().16b, v\r\().16b, v0.16b
    and v7.16b, v7.16b, v\r\().16b
.endr
    shrn v7.8b, v7.8h, #4
    fmov x11, d7
    bics x24, x24, x11
    b.eq Lrow_next

    ; One block
Lcell:
    rbit x9, x24
    clz x9, x9
    lsr x9, x9, #2
    sub x10, x24, #1
    and x24, x24, x10
    add x20, x25, x9
    mov w6, #N3
    add x21, x20, x6
    add x22, x21, x6
    ; Position in 1/256 block, added to every template
    movi v30.2d, #0
    lsl w9, w9, #8
    mov v30.h[0], w9
    and w10, w27, #0xF0
    lsl w10, w10, #4
    mov v30.h[1], w10
    ubfiz w10, w27, #8, #4
    mov v30.h[2], w10
    ldrb w2, [x20]
    cmp w2, #RID_MODEL_WET
    b.hs Lmodel
    ; A built-in shape. w2 = its id
Lbuiltin:
    ADR x23, _block_props
    add x23, x23, x2, lsl #5
    ; Buffer by render layer, with room for the block
    ldrb w9, [x23, #BP_LAYER]
    cmp w9, #RL_TRANS
    b.eq 2f
    ldr x10, [sp, #F_OLIM]
    cmp x28, x10
    b.lo 1f
    str q30, [sp, #F_LQ]
    mov x1, x28
    add x0, sp, #(F_OBASE >> 12), lsl #12
    add x0, x0, #(F_OBASE & 0xfff)
    bl grow
    mov x28, x0
    ldr q30, [sp, #F_LQ]
1:  mov x8, x28
    b 3f
2:  ldr x10, [sp, #F_TLIM]
    cmp x19, x10
    b.lo 1f
    str q30, [sp, #F_LQ]
    mov x1, x19
    add x0, sp, #(F_TBASE >> 12), lsl #12
    add x0, x0, #(F_TBASE & 0xfff)
    bl grow
    mov x19, x0
    ldr q30, [sp, #F_LQ]
1:  mov x8, x19
3:  ldrb w1, [x23, #BP_TINT]
    movi v31.16b, #255
    cbz w1, 4f
    bl tint_of
4:
    ; From here to Lcell_done there are no outside calls: x0-x17 hold
    ; w1 flags<<8, w2 id, w5 emission, w6 N3, x8 write position, and v31 the tint
    mov w6, #N3
    ADR x9, _block_props
    sub x2, x23, x9
    lsr x2, x2, #5
    mov x9, sp
    sub x9, x20, x9
    FRAME x10, F_STA
    ldrh w9, [x10, x9, lsl #1]
    STFAST 5, 9, FS_LIGHT
    lsr w5, w5, #4
    ldrb w9, [x23, #BP_LAYER]
    cmp w9, #RL_CUTOUT
    mov w1, #MVF_CUTOUT << 8
    csel w1, w1, wzr, eq
    ldrb w9, [x23, #BP_SHAPE]
    cmp w9, #SH_CUBE
    b.eq Lcube
    cmp w9, #SH_LIQUID
    b.eq Lliquid
    cmp w9, #SH_CROSS
    b.eq Lcross
    ADR x3, d_slab
    ADR x4, t_slab
    cmp w9, #SH_SLAB
    b.eq Lbox
    ADR x3, d_snow
    ADR x4, t_snow
    cmp w9, #SH_SNOW
    b.eq Lbox
    ADR x3, d_cactus
    ADR x4, t_cactus
    cmp w9, #SH_CACTUS
    b.eq Lbox
    ADR x3, d_torch
    ADR x4, t_torch
    cmp w9, #SH_TORCH
    b.eq Lbox
    b Lcell_next
Lcube:
    ldr w9, [x23, #BP_FLAGS]
    ADR x3, d_opaque
    ADR x4, t_cube
    tbnz w9, #1, Lbox               ; BF_OPAQUE
    ADR x3, d_glass
    tst w9, #BF_SAMECULL
    b.ne Lbox
    ADR x3, d_leaves

    ; Six faces of a box: x3 rules, x4 templates
Lbox:
    mov x12, #0
    mov v29.16b, v31.16b
Lface:
    ADR x9, steps
    ldrsw x13, [x9, x12, lsl #2]
    ldr w7, [x3, x12, lsl #2]
    ldrb w9, [x21, x13]
    and w9, w9, w7                  ; the mask is the low byte
    tst w9, #0xff
    b.ne Lface_next
    tbz w7, #24, 1f
    ldrb w9, [x20, x13]
    cmp w9, w2
    b.eq Lface_next
1:  ubfx w15, w7, #8, #1
    ubfx w17, w7, #16, #4
    ; Only the top of a grass block is tinted
    add x9, x23, x12
    ldrb w9, [x9, #BP_TEX]
    mov v30.h[5], w9
    mov v30.h[7], w1
    cmp w2, #OB_GRASS_BLOCK
    b.ne 1f
    movi v31.16b, #255
    cmp w9, #T_GRASS_TOP
    b.ne 1f
    mov v31.16b, v29.16b
1:  add x14, x4, x12, lsl #6
    cbnz w5, 2f
    bl smooth
    b Lface_next
    ; Blocks that emit light are lit evenly: from outside or their own cell, at least their own
2:  ldrb w10, [x22]
    cbz w15, 3f
    ldrb w10, [x22, x13]
    and w9, w10, #15
    and w10, w10, #0xF0
    cmp w9, w5
    csel w9, w9, w5, hi
    orr w10, w10, w9
3:  bl flat
Lface_next:
    add x12, x12, #1
    cmp x12, #6
    b.ne Lface
    b Lcell_done

    ; Plants: two planes seen from both sides, lit by their own cell
Lcross:
    ldrb w9, [x23, #BP_TEX+FACE_NORTH]
    mov v30.h[5], w9
    mov v30.h[7], w1
    ADR x14, t_cross
    ldrb w10, [x22]
    mov w12, #4
1:  bl flat
    add x14, x14, #64
    subs w12, w12, #1
    b.ne 1b

Lcell_done:
    ldrb w9, [x23, #BP_LAYER]
    cmp w9, #RL_TRANS
    csel x19, x8, x19, eq
    csel x28, x28, x8, eq
Lcell_next:
    cbnz x24, Lcell
Lrow_next:
    add x25, x25, #P
    add x26, x26, #8
    add w27, w27, #1
    tst w27, #15
    b.ne Lrow
    add x25, x25, #4*P
    add x26, x26, #16
    cmp w27, #256
    b.ne Lrow

    ; Results
    ldr x20, [sp, #F_OUT]
    ldr x0, [sp, #F_OBASE]
    mov x1, x28
    add x2, x20, #MO_OBUF
    bl fit
    ldr x0, [sp, #F_TBASE]
    mov x1, x19
    add x2, x20, #MO_TBUF
    bl fit
Lreturn:
    LEAVE

    ; Blocks of the window that are drawn as others. One that is not opaque any more had no light in its cell: it takes the brighter of the
    ; two cells before and behind it, which are never hidden themselves. Light is only read up to one block out, where both are in the window. At its
    ; edge the two bytes come from elsewhere in the frame, and nobody reads the result
Lveil:
    FRAME x10, F_NBR
    ldr x10, [x10]
    ldr x10, [x10, #4*8]
    ldr w10, [x10, #CH_DIM]
    FRAME x11, F_WX
    ldp w1, w2, [x11]
    ldr w3, [x11, #8]
    sub w1, w1, #2
    sub w2, w2, #2
    sub w3, w3, #2
    FRAME x4, F_STA
    FRAME x5, F_LGT
    ADR x15, _st_fast
    ldr x15, [x15]
    mov w11, #2
1:  ldr x12, [x9], #8
    cbz x12, 5f
    ldp w13, w14, [x12]             ; VE_DIM, VE_N
    cmp w13, w10
    b.ne 5f
    cbz w14, 5f
    ldr w13, [x12, #VE_STEP]
    mov w0, #P
    cmp w13, #0
    csinc w0, w0, wzr, eq           ; x0 = one step along the normal
    add x12, x12, #VE_CELLS
2:  ldp w6, w7, [x12]
    ldr w8, [x12, #8]
    ldrh w16, [x12, #12]
    ldrh w17, [x12, #14]
    add x12, x12, #VE_CELL
    sub w6, w6, w1
    sub w7, w7, w2
    sub w8, w8, w3
    cmp w6, #P
    ccmp w7, #P, #2, lo
    ccmp w8, #P, #2, lo
    b.hs 4f
    mov w13, #P
    madd w8, w7, w13, w8
    madd w6, w8, w13, w6
    ldrh w7, [x4, x6, lsl #1]
    cmp w7, w16
    b.ne 4f                         ; it is another block meanwhile
    strh w17, [x4, x6, lsl #1]
    ldr w7, [x15, x17, lsl #2]
    tbnz w7, #8*FS_ATTR, 4f         ; MA_OPAQUE
    ldrb w7, [x5, x6]
    and w8, w7, #0xF0
    and w7, w7, #15
    sub x16, x6, x0
    add x17, x6, x0
.irp r, 16, 17
    ldrb w13, [x5, x\r]
    and w\r, w13, #0xF0
    and w13, w13, #15
    cmp w8, w\r
    csel w8, w8, w\r, hi
    cmp w7, w13
    csel w7, w7, w13, hi
.endr
    orr w7, w7, w8
    strb w7, [x5, x6]
4:  subs w14, w14, #1
    b.ne 2b
5:  subs w11, w11, #1
    b.ne 1b
    b Lveiled
.if VE_N != 4 || MA_OPAQUE != 1
    .error "Lveil reads them together"
.endif

    ; A state drawn by model_fn. x5 = quad record, x4 = quads left, both kept in F_QP over calls
Lmodel:
    FRAME x9, F_POS
    str q30, [x9]
    mov x10, sp
    sub x10, x20, x10
    FRAME x11, F_STA
    add x11, x11, x10, lsl #1
    str x11, [x9, #F_CELL-F_POS]
    ldrh w0, [x11]
    ldp w1, w2, [x9, #F_WX-F_POS]
    ldr w3, [x9, #F_WX-F_POS+8]
    umov w10, v30.h[0]
    umov w11, v30.h[1]
    umov w12, v30.h[2]
    add w1, w1, w10, lsr #8
    add w2, w2, w11, lsr #8
    add w3, w3, w12, lsr #8
    FRAME x4, F_MQ
    ADR x9, model_fn
    ldr x9, [x9]
    cbz x9, Lcell_next
    blr x9
    ; Room for a block in both buffers
    ldr x9, [sp, #F_OLIM]
    cmp x28, x9
    b.lo 1f
    mov x1, x28
    add x0, sp, #(F_OBASE >> 12), lsl #12
    add x0, x0, #(F_OBASE & 0xfff)
    bl grow
    mov x28, x0
1:  FRAME x9, F_MQ
    ldr w10, [x9, #MQ_RUNS]
    cmp w10, #MQ_MAXRUN
    b.hi 8f
    FRAME x11, F_RUN
    add x12, x9, #MQ_RUN0
    stp x12, x10, [x11]
    ; The jitter joins the block's position
    FRAME x11, F_POS
    ldr q0, [x11]
    ldr w12, [x9, #MQ_OFF]
    ldrh w13, [x9, #MQ_OFF+4]
    movi v1.2d, #0
    mov v1.s[0], w12
    mov v1.h[2], w13
    add v0.8h, v0.8h, v1.8h
    str q0, [x11]
    mov w12, #MESH_MAXQ             ; quads this block may still make
    str w12, [x11, #F_WX-F_POS+12]
2:  FRAME x11, F_RUN
    ldp x12, x10, [x11]
    cbz x10, 8f
    sub x10, x10, #1
    ldp x5, x4, [x12], #16
    stp x12, x10, [x11]
    cbz x4, 2b
3:  ldrb w2, [x5, #BQ_CULL]
    cmp w2, #6
    b.hs 4f
    ADR x9, steps
    ldrsw x13, [x9, x2, lsl #2]
    ldrb w9, [x21, x13]
    tbnz w9, #0, 7f                 ; MA_OPAQUE
    FRAME x9, F_CELL
    stp x5, x4, [x9, #F_QP-F_CELL]
    ldr x9, [x9]
    ldrh w0, [x9]
    ldrh w1, [x9, x13, lsl #1]
    cbz w1, 4f
    bl _st_hides
    FRAME x9, F_QP
    ldp x5, x4, [x9]
    cbnz w0, 7f
4:  FRAME x9, F_WX
    ldr w10, [x9, #12]
    subs w10, w10, #1
    b.mi 8f
    str w10, [x9, #12]
    ldrb w1, [x5, #BQ_TINT]
    movi v31.16b, #255
    cbz w1, 9f
    bl tint_of
9:
    ; Four vertices without light into F_LQ
    ldrb w3, [x5, #BQ_FLAGS]
    ldrb w12, [x5, #BQ_FACE]
    ldrh w9, [x5, #BQ_TILE]
    ldrb w11, [x5, #BQ_LAYER]
    mov w7, #(MVF_CUTOUT | MVF_FINE_UV) << 8
    mov w13, #MVF_FINE_UV << 8
    cmp w11, #RL_CUTOUT
    csel w7, w7, w13, eq
    movi v17.2d, #0
    mov v17.h[5], w9
    mov v17.h[7], w7
    mov w9, #FACE_UP
    lsr w10, w3, #5                 ; BQF_SHADEDIR: not always the side the light comes from
    tst w3, #BQF_SHADE
    csel w9, w10, w9, ne
    mov v17.b[MV_FACE], w9
    FRAME x14, F_LQ
.irp i, 0, 1, 2, 3
    mov v18.16b, v17.16b
    ldr w9, [x5, #BQ_POS+6*\i]
    ldrh w10, [x5, #BQ_POS+6*\i+4]
    ldrb w11, [x5, #BQ_UV+2*\i]
    ldrb w7, [x5, #BQ_UV+2*\i+1]
    mov v18.s[0], w9
    mov v18.h[2], w10
    mov v18.b[MV_U], w11
    mov v18.b[MV_V], w7
    str q18, [x14, #16*\i]
.endr
    FRAME x9, F_POS
    ldr q30, [x9]
    ldrb w9, [x5, #BQ_LAYER]
    cmp w9, #RL_TRANS
    b.eq 5f
    mov x8, x28
    bl model_quad
    mov x28, x8
    b 7f
5:  ldr x9, [sp, #F_TLIM]
    cmp x19, x9
    b.lo 6f
    FRAME x9, F_QP
    stp x5, x4, [x9]
    str q31, [x9, #F_RGB-F_QP]
    mov x1, x19
    add x0, sp, #(F_TBASE >> 12), lsl #12
    add x0, x0, #(F_TBASE & 0xfff)
    bl grow
    mov x19, x0
    FRAME x9, F_QP
    ldp x5, x4, [x9]
    ldr q31, [x9, #F_RGB-F_QP]
    ldrb w3, [x5, #BQ_FLAGS]
    ldrb w12, [x5, #BQ_FACE]
    FRAME x14, F_LQ
    FRAME x9, F_POS
    ldr q30, [x9]
6:  mov x8, x19
    bl model_quad
    mov x19, x8
7:  add x5, x5, #BQ_SIZE
    subs x4, x4, #1
    b.ne 3b
    b 2b
    ; Water in the block
8:  ldrb w2, [x20]
    cmp w2, #RID_MODEL_WET
    b.ne Lcell_next
    mov w2, #OB_WATER
    movi v30.2d, #0
    mov x9, sp
    sub x9, x20, x9
    sub w9, w9, #2*PP + 2*P + 2     ; cell to x: rows are P wide
    mov w10, #P
    udiv w11, w9, w10
    msub w9, w11, w10, w9
    lsl w9, w9, #8
    mov v30.h[0], w9
    and w10, w27, #0xF0
    lsl w10, w10, #4
    mov v30.h[1], w10
    ubfiz w10, w27, #8, #4
    mov v30.h[2], w10
    b Lbuiltin

; tint_of(w1 TINT_*) -> v31 = the colour of the block x20 of row x25: bytes red, green, blue, 255. Keeps all but
; x9-x11 and x16. A layer of biome colours is made when its first block asks for it.
tint_of:
    ADR x9, tints
    add x9, x9, w1, uxtw #2
    ldr s31, [x9]
    sub w10, w1, #1
    cmp w10, #TINT_DRYFOLIAGE-1
    b.hi 9f
    mov w9, #0x27                   ; grass, foliage, water, dry foliage
    lsr w9, w9, w10
    tbz w9, #0, 9f
    ADR x9, tint_fn
    ldr x9, [x9]
    cbz x9, 9f
    mov w9, #3
    cmp w10, w9
    csel w10, w10, w9, lo           ; the plane
    FRAME x11, F_TTAG
    ldrb w16, [x11, w10, uxtw]
.if TINT_LAYERS
    ubfx w9, w27, #4, #4
    and w9, w9, #TINT_LAYERS
    add w9, w9, #1
.else
    mov w9, #1
.endif
    cmp w9, w16
    b.ne 2f
    ; z<<4|x of the block
3:  add x11, x11, #F_TINT-F_TTAG
    add x11, x11, x10, lsl #10
    sub x9, x20, x25
    bfi w9, w27, #4, #4
    ldr s31, [x11, w9, uxtw #2]
9:  ret
2:  strb w9, [x11, w10, uxtw]
    stp x29, x30, [sp, #-112]!
    mov x29, sp
    stp x2, x3, [sp, #16]
    stp x4, x5, [sp, #32]
    stp x8, x12, [sp, #48]
    str q30, [sp, #64]
    stp x10, x11, [sp, #80]
    str x1, [sp, #96]
    FRAME x9, 112 + F_WX
    ldr w3, [x9, #4]
    ubfx w9, w27, #4, #4
    add w3, w3, w9
    mov w1, w10
    ldr x0, [x11, #F_NBR-F_TTAG]
    add x2, x11, #F_TINT-F_TTAG
    add x2, x2, x10, lsl #10
    ADR x9, tint_fn
    ldr x9, [x9]
    blr x9
    ldp x10, x11, [sp, #80]
    ldr x1, [sp, #96]
    ldr q30, [sp, #64]
    ldp x8, x12, [sp, #48]
    ldp x4, x5, [sp, #32]
    ldp x2, x3, [sp, #16]
    ldp x29, x30, [sp], #112
    b 3b

; One model quad: x5 record, w3 its flags, x12 its face, x14 vertices, x8 write position.
; Keeps x4 and x5.
model_quad:
    mov x17, x30
    ADR x9, steps
    ldrsw x13, [x9, x12, lsl #2]
    ubfx w15, w3, #2, #1            ; BQF_EDGE
    mov x6, #N3
    tbnz w3, #1, 1f                 ; BQF_AO
    ; Flat: the light in front of the block's side, or its own
    ldrb w10, [x22]
    ldrb w9, [x22, x13]
    cmp w15, #0
    csel w10, w10, w9, eq
    ubfx w7, w10, #4, #4
    and w9, w10, #15
    orr w7, w7, w9, lsl #8
    add w7, w7, w7, lsl #4          ; * 17
    dup v2.4h, w7
    movi v0.8b, #4
    b 3f
1:  bl corners
    ; Where the vertices lie on the face: v3 from corner 0 to 3, v4 from corner 0 to 1, 0..256
    ld3 {v16.4h, v17.4h, v18.4h}, [x5]
    movi v5.2d, #0
    mov w9, #256
    dup v6.4h, w9
.irp r, 16, 17, 18
    smax v\r\().4h, v\r\().4h, v5.4h
    smin v\r\().4h, v\r\().4h, v6.4h
.endr
    cmp w12, #FACE_UP
    b.hi 2f
    mov v3.8b, v16.8b
    mov v4.8b, v18.8b
    b.eq 4f
    sub v4.4h, v6.4h, v18.4h
    b 4f
2:  sub v4.4h, v6.4h, v17.4h
    mov v3.8b, v16.8b
    cmp w12, #FACE_SOUTH
    b.eq 4f
    mov v3.8b, v18.8b
    cmp w12, #FACE_WEST
    b.eq 4f
    sub v3.4h, v6.4h, v18.4h
    b.hi 4f
    sub v3.4h, v6.4h, v16.4h
4:  sub v5.4h, v6.4h, v3.4h
    sub v6.4h, v6.4h, v4.4h
    umull v16.4s, v5.4h, v6.4h      ; weights of the corners
    umull v17.4s, v5.4h, v4.4h
    umull v18.4s, v3.4h, v4.4h
    umull v19.4s, v3.4h, v6.4h
    uzp1 v3.8b, v2.8b, v2.8b        ; sky
    uzp2 v4.8b, v2.8b, v2.8b        ; block
.irp r, 0, 3, 4
    ushll v\r\().8h, v\r\().8b, #0
    ushll v\r\().4s, v\r\().4h, #0
    mul v5.4s, v16.4s, v\r\().s[0]
    mla v5.4s, v17.4s, v\r\().s[1]
    mla v5.4s, v18.4s, v\r\().s[2]
    mla v5.4s, v19.4s, v\r\().s[3]
    rshrn v\r\().4h, v5.4s, #16
    xtn v\r\().8b, v\r\().8h
.endr
    zip1 v2.8b, v3.8b, v4.8b
    ; At least the light the model gives itself
3:  ldrb w9, [x5, #BQ_EMIT]
    cbz w9, 5f
    add w9, w9, w9, lsl #4
    lsl w9, w9, #8
    dup v3.4h, w9
    umax v2.8b, v2.8b, v3.8b
5:  mov x30, x17
    b quad

; Liquids. The top lies at BP_HEIGHT, or fills the block under the same liquid. A corner touching
; a cell that is filled that way rises too (fluid.rs calculateAverageHeight), which closes the gap
; between columns of different height.
Lliquid:
    ; Among fluids x20 is the cell in F_FLU, and x6 the way from there to the attributes
    FRAME x9, F_FLU
    mov x10, sp
    sub x20, x20, x10
    add x20, x20, x9
    mov x6, #(N3-F_FLU)
    ADR x9, fluid_tiles
    cmp w2, #OB_WATER
    cset w3, ne
    ldrh w9, [x9, w3, uxtw #1]
    mov v30.h[5], w9
    ldrb w3, [x23, #BP_LAYER]
    cmp w3, #RL_TRANS
    cset w3, eq                     ; w3 = MVF_WAVE_WATER for water, 0 for lava
    orr w1, w1, #MVF_FLUID << 8
    cbz w5, 1f
    orr w1, w1, #MVF_EMISSIVE << 8
1:  mov v30.h[7], w1
    add x7, x20, #PP                ; the layer above
    ldrb w4, [x23, #BP_HEIGHT]
    lsl w4, w4, #4
    FRAME x11, F_LH
    mov w12, #4                     ; corners that are not full
    ldrb w9, [x7]
    cmp w9, w2
    b.ne 2f
    mov w9, #256
    dup v0.4h, w9
    str d0, [x11]
    mov w12, #0
    b 4f
    ; w14, w15: side cells hold the liquid. w16: any reason to rise
2:  ADR x10, liq_corners
    mov w13, #4
3:  ldrsh x9, [x10], #2
    ldrb w14, [x20, x9]
    ldrb w16, [x7, x9]
    cmp w14, w2
    cset w14, eq
    ccmp w16, w2, #0, eq
    cset w16, eq
    ldrsh x9, [x10], #2
    ldrb w15, [x20, x9]
    ldrb w17, [x7, x9]
    cmp w15, w2
    cset w15, eq
    ccmp w17, w2, #0, eq
    cset w17, eq
    orr w16, w16, w17
    orr w14, w14, w15
    ldrsh x9, [x10], #4
    ldrb w15, [x20, x9]
    ldrb w17, [x7, x9]
    cmp w15, w2
    ccmp w17, w2, #0, eq
    cset w17, eq
    and w17, w17, w14
    orr w16, w16, w17
    cmp w16, #0
    mov w9, #256
    csel w9, w9, w4, ne
    strh w9, [x11], #2
    sub w12, w12, w16
    subs w13, w13, #1
    b.ne 3b
4:  mov w4, w12                     ; from here w4 = corners below full height

    ; Light: the brighter of the cell and the one above, per channel
.macro MAXLIGHT d, a, b, t1, t2
    and \t1, \a, #0xF0
    and \t2, \b, #0xF0
    cmp \t1, \t2
    csel \t1, \t1, \t2, hi
    and \a, \a, #15
    and \b, \b, #15
    cmp \a, \b
    csel \a, \a, \b, hi
    orr \d, \t1, \a
.endm
    ldrb w9, [x22]
    ldrb w11, [x22, #PP]
    MAXLIGHT w10, w9, w11, w12, w13

    ; Top: hidden by the same liquid, or by an opaque block it touches everywhere
    ldrb w9, [x7]
    cmp w9, w2
    b.eq 5f
    add x11, x7, x6                 ; attributes above
    ldrb w9, [x11]
    eor w9, w9, #MA_OPAQUE           ; now MA_OPAQUE means open
    and w9, w9, #MA_OPAQUE
    orr w12, w9, w4
    cbz w12, 5f
    ; Its underside shows unless opaque blocks or the liquid close all nine cells above
    mov w15, w9
    ADR x12, liq_ring
    mov w13, #8
1:  ldrsh x14, [x12], #2
    ldrb w9, [x7, x14]
    ldrb w16, [x11, x14]
    cmp w9, w2
    b.eq 2f
    tst w16, #MA_OPAQUE
    csinc w15, w15, wzr, ne
2:  subs w13, w13, #1
    b.ne 1b
    mov w12, #FACE_UP
    bl liquid_face
5:
    ; Bottom, lit by the cell below and this one. w0 = its height, also where the sides end
    mov w0, #0
    sub x9, x20, #PP
    ldrb w11, [x9]
    cmp w11, w2
    b.eq 6f
    ldrb w11, [x9, x6]
    tbnz w11, #0, 6f
    mov w0, #1
    mov w17, w10
    sub x9, x22, #PP
    ldrb w9, [x9]
    ldrb w11, [x22]
    MAXLIGHT w10, w9, w11, w12, w13
    mov w4, w17                     ; keep the light of the sides
    mov w12, #FACE_DOWN
    mov w15, #0
    bl liquid_face
    mov w10, w4
6:
    ; Sides, seen from inside too unless they lie against glass, ice or leaves
    mov w12, #FACE_NORTH
7:  ADR x9, steps
    ldrsw x13, [x9, w12, uxtw #2]
    ldrb w9, [x20, x13]
    cmp w9, w2
    b.eq 8f
    ldrb w9, [x21, x13]
    tbnz w9, #0, 8f
    tst w9, #MA_CLEAR
    cset w15, eq
    bl liquid_face
8:  add w12, w12, #1
    cmp w12, #6
    b.ne 7b
    b Lcell_done

; One liquid face, and its back if w15. w12 face, w10 light byte, w3 wave flag, w0 bottom height,
; heights in F_LH. Clobbers x7, x9, x11, x13, x14, x16, x17.
liquid_face:
    mov x17, x30
    FRAME x14, F_LQ
    ADR x9, liq_faces
    add x9, x9, x12, lsl #5
    mov w13, #4
1:  ldrsh w7, [x9], #2
    strh w7, [x14, #MV_X]
    ldrsh w7, [x9], #2
    strh w7, [x14, #MV_Z]
    ldrb w7, [x9], #1
    mov w11, w0
    mov w16, #0
    cmp w7, #4
    b.eq 2f
    FRAME x16, F_LH
    ldrh w11, [x16, w7, uxtw #1]
    cmp w11, #256
    csel w16, w3, wzr, ne           ; the moving surface
2:  strh w11, [x14, #MV_Y]
    lsl w16, w16, #8
    strh w16, [x14, #MV_TINT]       ; MV_FLAGS, quad fills MV_TINT
    strh w12, [x14, #MV_FACE]
    ldrb w7, [x9], #1
    strb w7, [x14, #MV_U]
    ldrb w7, [x9], #2
    cmp w7, #255
    b.ne 3f
    mov w7, #256
    sub w7, w7, w11
    lsr w7, w7, #4
3:  strb w7, [x14, #MV_V]
    strh wzr, [x14, #MV_LAYER]
    strh wzr, [x14, #MV_SKY]
    add x14, x14, #MV_SIZE
    subs w13, w13, #1
    b.ne 1b
    sub x14, x14, #4*MV_SIZE
    bl flat
    cbz w15, 4f
    mov v24.16b, v20.16b
    mov v25.16b, v23.16b
    mov v26.16b, v22.16b
    mov v27.16b, v21.16b
    mov v24.b[MV_TINT], v31.b[0]
    mov v25.b[MV_TINT], v31.b[1]
    mov v26.b[MV_TINT], v31.b[2]
    mov v27.b[MV_TINT], v31.b[3]
    st1 {v24.16b-v27.16b}, [x8], #64
4:  add x7, x20, #PP
    ret x17

; One quad with Horizon's smooth light and occlusion (lighting.rs compute_ao).
; x12 face, x13 step out of the face, x14 template, w15 1 if the face lies on the block's side,
; w17 height of the upper vertices in 1/8. Clobbers x7, x9-x11, x16.
smooth:
    mov x0, x30
    bl corners
    mov x30, x0
    cmp w17, #8
    b.eq quad
    ; A side lower than the block: its upper vertices lie between the block's corners
    ADR x7, ao_below
    ldp d6, d7, [x7]
    tbl v6.8b, {v0.16b}, v6.8b
    tbl v7.8b, {v2.16b}, v7.8b
    dup v3.8b, w17
    movi v4.8b, #8
    sub v4.8b, v4.8b, v3.8b
    umull v5.8h, v0.8b, v3.8b
    umlal v5.8h, v6.8b, v4.8b
    rshrn v0.8b, v5.8h, #3
    umull v5.8h, v2.8b, v3.8b
    umlal v5.8h, v7.8b, v4.8b
    rshrn v2.8b, v5.8h, #3
    b quad

; Smooth light at the corners of face x12, in the order of the templates: v0 = occlusion bytes, v2 = pairs
; of sky and block light. x13 step out of the face, w15 1 if the face lies on the block's side.
; Clobbers x7, x9-x11, x16, v0-v7, v16.
corners:
    ; Centre: the cell in front. A face inside the block takes the shade of its own cell, and
    ; its light too when the cell in front is opaque. x16 = where the sides are counted from.
    add x16, x21, x13
    ldrb w9, [x16]
    ldrb w10, [x22, x13]
    cbnz w15, 1f
    ldrb w11, [x22]
    tst w9, #MA_OPAQUE
    csel w10, w11, w10, ne
    ldrb w9, [x21]
    mov x16, x21
1:  ADR x11, ao_faces
    add x7, x12, x12, lsl #1
    add x11, x11, x7, lsl #4
    ; v0 attributes and v1 light of the eight cells around the centre
    movi v0.2d, #0
    movi v1.2d, #0
.irp i, 0, 1, 2, 3, 4, 5, 6, 7
    ldrsh x7, [x11, #2*\i]
    add x7, x16, x7
    ld1 {v0.b}[\i], [x7]
    add x7, x7, x6
    ld1 {v1.b}[\i], [x7]
.endr
    ; A diagonal between two sides that are opaque one step further out counts as side 0
    movi v2.2d, #0
.irp i, 0, 1, 2, 3
    ldrsh x7, [x11, #16+2*\i]
    add x7, x16, x7
    ld1 {v2.b}[\i], [x7]
.endr
    ADR x7, ao_outer
    ldp q3, q4, [x7]
    tbl v3.16b, {v2.16b}, v3.16b
    tbl v4.16b, {v2.16b}, v4.16b
    and v3.16b, v3.16b, v4.16b
    movi v4.16b, #MA_OPAQUE
    cmtst v3.16b, v3.16b, v4.16b
    dup v4.16b, v0.b[0]
    dup v5.16b, v1.b[0]
    bit v0.16b, v4.16b, v3.16b
    bit v1.16b, v5.16b, v3.16b
    mov v0.b[8], w9
    mov v1.b[8], w10
    ; Unless the centre is dark, black samples take its light and skyless ones its sky light
    ushr v2.16b, v1.16b, #4
    movi v3.16b, #15
    and v3.16b, v1.16b, v3.16b
    lsr w7, w10, #4
    and w9, w10, #15
    cmp w7, #2
    ccmp w9, #2, #2, ls
    b.ls 2f
    cmeq v4.16b, v1.16b, #0
    cmeq v5.16b, v2.16b, #0
    dup v6.16b, w7
    dup v7.16b, w9
    bit v2.16b, v6.16b, v5.16b
    bit v3.16b, v7.16b, v4.16b
2:  ; Per vertex: sum of two sides, a diagonal and the centre
    ushr v0.16b, v0.16b, #1         ; MA_DARK
    movi v4.16b, #1
    and v0.16b, v0.16b, v4.16b
    ldr q16, [x11, #32]
.irp r, 0, 2, 3
    tbl v\r\().16b, {v\r\().16b}, v16.16b
    ext v4.16b, v\r\().16b, v\r\().16b, #8
    add v\r\().8b, v\r\().8b, v4.8b
    ext v4.8b, v\r\().8b, v\r\().8b, #4
    add v\r\().8b, v\r\().8b, v4.8b
.endr
    movi v4.8b, #4
    uqsub v0.8b, v4.8b, v0.8b
    zip1 v2.8b, v2.8b, v3.8b        ; sky, block per vertex
    movi v4.8b, #17
    umull v2.8h, v2.8b, v4.8b
    rshrn v2.8b, v2.8h, #2
    ret

; One quad with the light byte w10 on all vertices and no occlusion. x14 template.
; Clobbers x7, x9, x11, x16.
flat:
    ubfx w7, w10, #4, #4
    and w9, w10, #15
    orr w7, w7, w9, lsl #8
    add w7, w7, w7, lsl #4          ; * 17
    dup v2.4h, w7
    movi v0.8b, #4
; Writes template x14 plus v30, occlusion bytes v0 and light pairs v2 to x8. Starts at vertex 1
; when that diagonal is the brighter one. Leaves the vertices in v20-v23. The quad has one tint, the bytes of
; v31: red, green, blue and 255 lie in MV_TINT of its vertices as they are stored.
quad:
    ld1 {v20.16b-v23.16b}, [x14]
.irp i, 0, 1, 2, 3
    add v2\i\().8h, v2\i\().8h, v30.8h
    mov v2\i\().b[MV_AO], v0.b[\i]
    mov v2\i\().h[MV_SKY/2], v2.h[\i]
.endr
    fmov w7, s0
    and w9, w7, #0x00ff00ff
    ubfx w16, w7, #8, #24
    and w16, w16, #0x00ff00ff
    add w9, w9, w9, lsr #16
    add w16, w16, w16, lsr #16
    and w9, w9, #0xff
    and w16, w16, #0xff
    cmp w9, w16
    b.lo 1f
.irp i, 0, 1, 2, 3
    mov v2\i\().b[MV_TINT], v31.b[\i]
.endr
    st1 {v20.16b-v23.16b}, [x8], #64
    ret
1:  mov v24.16b, v20.16b
    mov v21.b[MV_TINT], v31.b[0]
    mov v22.b[MV_TINT], v31.b[1]
    mov v23.b[MV_TINT], v31.b[2]
    mov v24.b[MV_TINT], v31.b[3]
    st1 {v21.16b-v24.16b}, [x8], #64
    ret

; fit(x0 buffer, x1 its end, x2 {buffer, quads} of the result): the quads in memory of just their size, because hundreds of sections can
; wait for their upload at once and most have a quarter of what a buffer starts with. The buffer is freed. None: nothing is written
fit:
    ENTER
    mov x19, x0
    mov x21, x2
    subs x20, x1, x0
    b.eq 1f
    mov x0, x20
    bl _malloc
    cbz x0, 2f
    lsr x9, x20, #6
    stp x0, x9, [x21]
    mov x1, x19
    mov x2, x20
    bl _memcpy
1:  mov x0, x19
    bl _free
    LEAVE
2:  lsr x9, x20, #6                 ; then as it is
    stp x19, x9, [x21]
    LEAVE

; grow(x0 = &{start, limit}, x1 write position) -> new write position
grow:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    ldp x0, x9, [x19]
    sub x20, x1, x0
    sub x9, x9, x0
    mov x11, #(BLOCK_MAX-1)*64
    add x9, x9, x11
    lsl x9, x9, #1
    mov x10, #FIRST_CAP*64
    cmp x0, #0
    csel x21, x10, x9, eq
    mov x1, x21
    bl _realloc
    cbz x0, 1f
    add x9, x0, x21
    mov x11, #(BLOCK_MAX-1)*64
    sub x9, x9, x11
    stp x0, x9, [x19]
    add x0, x0, x20
    ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret
1:  CSTR x0, "out of memory for a mesh"
    b _rt_panic
