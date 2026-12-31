; Mesher tests. The centre chunk's coordinates are used throughout: x and z from -16 to 31 reach
; into the neighbours. Section 4 starts at y 0, so there world y is also the height in the section.
;   tools/t.sh mesher world blocks pack
.include "test.inc"
.include "testold.inc"

.zerofill __DATA,__bss,NB,72,3          ; the nine chunks
.zerofill __DATA,__bss,M,MO_SIZE,3      ; the last mesh
.zerofill __DATA,__bss,times,8*2001,3
.zerofill __DATA,__bss,stats0,32,3
.zerofill __DATA,__bss,stats1,32,3

.macro PUT x, y, z, id
    mov w0, #\x
    mov w1, #\y
    mov w2, #\z
    mov w3, #\id
    bl put
.endm
.macro LIGHT x, y, z, l
    mov w0, #\x
    mov w1, #\y
    mov w2, #\z
    mov w3, #\l
    bl putl
.endm
.macro MESH sect=4
    mov w0, #\sect
    bl mesh
.endm
; Quad counts, and NULL exactly for the empty buffers
.macro COUNT name, o, t
    ADR x9, M
    ldp x10, x11, [x9, #MO_OBUF]
    ldp x12, x13, [x9, #MO_TBUF]
    cmp x10, #0
    cset w14, ne
    cmp x11, #0
    cset w15, ne
    eor w14, w14, w15
    cmp x12, #0
    cset w15, ne
    cmp x13, #0
    cset w16, ne
    eor w15, w15, w16
    orr w14, w14, w15
    mov w15, #\o
    mov w16, #\t
    cmp x11, x15
    ccmp x13, x16, #0, eq
    ccmp w14, #0, #0, eq
    cset x0, eq
    add x9, x13, x11, lsl #16       ; the index shows opaque<<16 | translucent
    CHECK "\name", x9
.endm
; All quads of a buffer face away from the point (1/256 block): \want of them
.macro OUTWARD name, buf, cx, cy, cz, want
    ADR x9, M
    ldp x0, x1, [x9, #\buf]
    mov w2, #\cx
    mov w3, #\cy
    mov w4, #\cz
    bl outward
    mov x9, x0
    cmp x0, #\want
    cset x0, eq
    CHECK "\name", x9
.endm
; A byte or halfword field of the vertex of a face at a position (1/256 block)
.macro VERT name, buf, face, x, y, z, field, want
    ADR x9, M
    ldp x0, x1, [x9, #\buf]
    mov w2, #\face
    mov w3, #\x
    mov w4, #\y
    mov w5, #\z
    bl find
    mov x9, #-1
    cbz x0, 91f
    ldrb w9, [x0, #\field]
91: cmp x9, #\want
    cset x0, eq
    CHECK "\name", x9
.endm

; The tint of the quad with that vertex, 0xRRGGBB: the tint bytes of its vertices 0, 1 and 2. Vertex 3 has 255
.macro TINT name, buf, face, x, y, z, want
    ADR x9, M
    ldp x0, x1, [x9, #\buf]
    mov w2, #\face
    mov w3, #\x
    mov w4, #\y
    mov w5, #\z
    bl find
    mov x9, #-1
    cbz x0, 91f
    ADR x10, M
    ldr x10, [x10, #\buf]
    sub x11, x0, x10
    and x11, x11, #~63
    add x10, x10, x11
    ldrb w9, [x10, #MV_TINT+2*MV_SIZE]
    ldrb w11, [x10, #MV_TINT+MV_SIZE]
    ldrb w12, [x10, #MV_TINT]
    ldrb w13, [x10, #MV_TINT+3*MV_SIZE]
    orr w9, w9, w11, lsl #8
    orr w9, w9, w12, lsl #16
    eor w13, w13, #255
    orr w9, w9, w13, lsl #24
91: MOV64 x10, \want
    cmp x9, x10
    cset x0, eq
    CHECK "\name", x9
.endm

; put, putl (w0 x, w1 y, w2 z, w3 value). get(w0, w1, w2) -> w0 id, w1 light
.macro CELLPTR
    add w9, w0, #16
    lsr w9, w9, #4
    add w10, w2, #16
    lsr w10, w10, #4
    add w10, w10, w10, lsl #1
    add w9, w9, w10
    ADR x10, NB
    ldr x9, [x10, w9, uxtw #3]
    add x9, x9, #CH_BLOCKS
    add w10, w1, #64
    lsl w10, w10, #8
    bfi w10, w2, #4, #4
    bfi w10, w0, #0, #4
    add x9, x9, x10
.endm
put:
    CELLPTR
    ADR x11, _old_state
    ldrh w11, [x11, w3, uxtw #1]
    strh w11, [x9, x10]             ; two bytes per block
    ret
putl:
    CELLPTR
    add x9, x9, #(CH_LIGHT-CH_BLOCKS) >> 12, lsl #12
    strb w3, [x9]
    ret
get:
    CELLPTR
    ldrh w11, [x9, x10]
    STFAST 0, 11, FS_OLD
    add x9, x9, #(CH_LIGHT-CH_BLOCKS) >> 12, lsl #12
    ldrb w1, [x9]
    ret

; Air everywhere, sky light 15
reset:
    ENTER
    ADR x19, NB
    mov w20, #9
1:  ldr x21, [x19], #8
    add x0, x21, #CH_BLOCKS
    mov w1, #0
    MOV32 x2, 2*98304
    bl _memset
    add x0, x21, #CH_BLOCKS
    add x0, x0, #(CH_LIGHT-CH_BLOCKS) >> 12, lsl #12
    mov w1, #0xF0
    MOV32 x2, 98304
    bl _memset
    subs w20, w20, #1
    b.ne 1b
    LEAVE

free_mesh:
    ENTER
    ADR x19, M
    ldr x0, [x19, #MO_OBUF]
    bl _free
    ldr x0, [x19, #MO_TBUF]
    bl _free
    stp xzr, xzr, [x19]
    stp xzr, xzr, [x19, #16]
    LEAVE
mesh:
    ENTER
    mov w20, w0
    bl free_mesh
    ADR x2, M
    mov x9, #-1                     ; must be overwritten
    stp x9, x9, [x2]
    stp x9, x9, [x2, #16]
    ADR x0, NB
    mov w1, w20
    CKCALL _mesh_section
    LEAVE

; find(x0 buffer, x1 quads, w2 face, w3 x, w4 y, w5 z) -> first such vertex or 0
find:
    lsl x1, x1, #2
1:  cbz x1, 3f
    ldrb w9, [x0, #MV_FACE]
    ldrsh w10, [x0, #MV_X]
    ldrsh w11, [x0, #MV_Y]
    ldrsh w12, [x0, #MV_Z]
    cmp w9, w2
    ccmp w10, w3, #0, eq
    ccmp w11, w4, #0, eq
    ccmp w12, w5, #0, eq
    b.eq 2f
    add x0, x0, #MV_SIZE
    sub x1, x1, #1
    b 1b
3:  mov x0, #0
2:  ret

; outward(x0 buffer, x1 quads, w2, w3, w4 point) -> quads whose two triangles both face away
.macro TRI p, a, b, c, out
    ldrsh w5, [\p, #\a*16]
    ldrsh w6, [\p, #\a*16+2]
    ldrsh w7, [\p, #\a*16+4]
    ldrsh w9, [\p, #\b*16]
    ldrsh w10, [\p, #\b*16+2]
    ldrsh w11, [\p, #\b*16+4]
    ldrsh w12, [\p, #\c*16]
    ldrsh w13, [\p, #\c*16+2]
    ldrsh w14, [\p, #\c*16+4]
    sub w9, w9, w5
    sub w10, w10, w6
    sub w11, w11, w7
    sub w12, w12, w5
    sub w13, w13, w6
    sub w14, w14, w7
    sub w5, w5, w2
    sub w6, w6, w3
    sub w7, w7, w4
    mul w15, w10, w14
    msub w15, w11, w13, w15         ; normal x = by*cz - bz*cy
    smull x15, w15, w5
    mul w16, w11, w12
    msub w16, w9, w14, w16
    smaddl x15, w16, w6, x15
    mul w16, w9, w13
    msub w16, w10, w12, w16
    smaddl x15, w16, w7, x15
    cmp x15, #0
    cset \out, gt
.endm
outward:
    mov x8, #0
1:  cbz x1, 2f
    TRI x0, 0, 1, 2, w17
    add x8, x8, x17
    TRI x0, 0, 2, 3, w17
    add x8, x8, x17
    add x0, x0, #64
    sub x1, x1, #1
    b 1b
2:  tst x8, #1                      ; both triangles of a quad agree
    mov x9, #-1
    lsr x0, x8, #1
    csel x0, x0, x9, eq
    ret

; check_cube_quad(x0 quad) -> 1 if it is a whole block face with the right winding and the uv of
; Horizon's default_uv: up u=x v=z, down u=x v=1-z, north u=1-x, south u=x, west u=z, east u=1-z,
; sides v=1-y. Also 1 only if the shared diagonal 0-2 is not the darker one.
check_cube_quad:
    ENTER 16
    mov x19, x0
    ldrb w20, [x0, #MV_FACE]
    ; w21 normal axis, w22, w23 the next two in x y z order
    mov w21, #1
    cmp w20, #2
    b.lo 1f
    mov w21, #2
    cmp w20, #4
    b.lo 1f
    mov w21, #0
1:  add w22, w21, #1
    cmp w22, #3
    csel w22, wzr, w22, eq
    add w23, w22, #1
    cmp w23, #3
    csel w23, wzr, w23, eq
    ldp q0, q1, [x0]
    ldp q2, q3, [x0, #32]
    smin v4.8h, v0.8h, v1.8h
    smin v5.8h, v2.8h, v3.8h
    smin v4.8h, v4.8h, v5.8h
    smax v6.8h, v0.8h, v1.8h
    smax v5.8h, v2.8h, v3.8h
    smax v6.8h, v6.8h, v5.8h
    sub v6.8h, v6.8h, v4.8h
    str d6, [sp]
    str d4, [sp, #8]
    mov x24, sp
    ldrh w9, [x24, w21, uxtw #1]
    ldrh w10, [x24, w22, uxtw #1]
    ldrh w11, [x24, w23, uxtw #1]
    mov w12, #256
    cmp w9, #0
    ccmp w10, w12, #0, eq
    ccmp w11, w12, #0, eq
    b.ne 9f
    ; Winding of 0,1,2 and 0,2,3: the area along the normal axis is +-256*256
    mov w25, #1
2:  add x26, x19, w25, uxtw #4      ; vertex i, i+1
.macro EDGE r, p, ax
    ldrsh \r, [\p, \ax, uxtw #1]
    ldrsh w16, [x19, \ax, uxtw #1]
    sub \r, \r, w16
.endm
    EDGE w9, x26, w22
    EDGE w10, x26, w23
    add x26, x26, #16
    EDGE w11, x26, w22
    EDGE w12, x26, w23
    mul w13, w9, w12
    msub w13, w10, w11, w13
    tst w20, #1
    cneg w13, w13, eq
    cmp w13, #0x10000
    b.ne 9f
    add w25, w25, #1
    cmp w25, #3
    b.ne 2b
    ; uv
    ldrsh w1, [sp, #8]
    ldrsh w2, [sp, #10]
    ldrsh w3, [sp, #12]
    mov w25, #0
3:  add x26, x19, w25, uxtw #4
    ldrb w9, [x26, #MV_FACE]
    cmp w9, w20
    b.ne 9f
    ldrsh w4, [x26, #MV_X]
    ldrsh w5, [x26, #MV_Y]
    ldrsh w6, [x26, #MV_Z]
    sub w4, w4, w1
    sub w5, w5, w2
    sub w6, w6, w3
    lsr w4, w4, #4
    lsr w5, w5, #4
    lsr w6, w6, #4
    mov w16, #16
    sub w11, w16, w5                ; v = 1-y
    mov w10, w4                     ; u = x
    cmp w20, #FACE_UP
    csel w11, w6, w11, eq
    sub w12, w16, w6
    cmp w20, #FACE_DOWN
    csel w11, w12, w11, eq
    cmp w20, #FACE_EAST
    csel w10, w12, w10, eq
    cmp w20, #FACE_WEST
    csel w10, w6, w10, eq
    sub w12, w16, w4
    cmp w20, #FACE_NORTH
    csel w10, w12, w10, eq
    ldrb w12, [x26, #MV_U]
    ldrb w13, [x26, #MV_V]
    cmp w10, w12
    ccmp w11, w13, #0, eq
    b.ne 9f
    add w25, w25, #1
    cmp w25, #4
    b.ne 3b
    ldrb w9, [x19, #MV_AO]
    ldrb w10, [x19, #MV_AO+16]
    ldrb w11, [x19, #MV_AO+32]
    ldrb w12, [x19, #MV_AO+48]
    add w9, w9, w11
    add w10, w10, w12
    cmp w9, w10
    cset x0, hs
    b 8f
9:  mov x0, #0
8:  LEAVE

; check_light(x0 quad of a whole block face) -> 1 if occlusion and light of its vertices are what
; the rule in lighting.rs gives, worked out here cell by cell from coordinates.
; Frame: words. 0 front cell, 16 normal, 32 step 1, 48 step 2, 64 scratch, 80 step of side 0
.section __TEXT,__const
normals: .long 0,-1,0,0, 0,1,0,0, 0,0,-1,0, 0,0,1,0, -1,0,0,0, 1,0,0,0
side0: .byte FACE_WEST, FACE_EAST, FACE_UP, FACE_WEST, FACE_UP, FACE_DOWN
.text
; w0, w1 = id, light of the cell front + a + b
.macro CELL a, b
    ldr q0, [sp]
    ldr q1, [sp, #\a]
    add v0.4s, v0.4s, v1.4s
.if \b
    ldr q1, [sp, #\b]
    add v0.4s, v0.4s, v1.4s
.endif
    str q0, [sp, #64]
    ldp w0, w1, [sp, #64]
    ldr w2, [sp, #72]
    bl get
.endm
; Adds the sample (w0, w1) to the sums w21 dark, w22 sky, w23 block. Centre light in w24
.macro SAMPLE
    cmp w0, #B_STONE
    ccmp w0, #B_OAK_LEAVES, #4, ne
    ccmp w0, #B_ICE, #4, ne
    cinc w21, w21, eq
    lsr w9, w24, #4
    and w10, w24, #15
    cmp w9, #2
    ccmp w10, #2, #2, ls
    b.ls 81f
    cbnz w1, 80f
    mov w1, w24
80: tst w1, #0xF0
    b.ne 81f
    and w11, w24, #0xF0
    orr w1, w1, w11
81: add w22, w22, w1, lsr #4
    and w1, w1, #15
    add w23, w23, w1
.endm
check_light:
    ENTER 96
    mov x19, x0
    ldrb w20, [x0, #MV_FACE]
    ADR x9, normals
    ldr q2, [x9, w20, uxtw #4]
    str q2, [sp, #16]
    ADR x10, side0
    ldrb w10, [x10, w20, uxtw]
    ldr q3, [x9, w10, uxtw #4]
    str q3, [sp, #80]
    ; The front cell: the face's middle, half a block further
    ldp d4, d5, [x0]
    ldr d5, [x0, #32]
    saddl v4.4s, v4.4h, v5.4h       ; vertices 0 and 2 are opposite: twice the middle
    shl v5.4s, v2.4s, #8
    add v4.4s, v4.4s, v5.4s
    mov v4.s[3], wzr
    sshr v5.4s, v4.4s, #9           ; / 512
    str q5, [sp]
    ; w25 vertex
    mov w25, #0
1:  add x26, x19, w25, uxtw #4
    ; Steps from the middle to the vertex, one per tangent axis
    movi v0.4s, #0
    str q0, [sp, #32]
    str q0, [sp, #48]
    ldr d4, [x19]
    ldr d5, [x19, #32]
    saddl v4.4s, v4.4h, v5.4h
    ldr d5, [x26]
    sshll v5.4s, v5.4h, #1
    sub v4.4s, v5.4s, v4.4s         ; -256, 0 or 256 per axis
    str q4, [sp, #64]
    mov w9, #0                      ; axis
    mov x10, #32
2:  add x12, sp, #64
    ldr w11, [x12, w9, uxtw #2]
    cbz w11, 3f
    asr w11, w11, #8
    add x12, sp, x10
    str w11, [x12, w9, uxtw #2]
    mov x10, #48
3:  add w9, w9, #1
    cmp w9, #3
    b.ne 2b
    mov w21, #0
    mov w22, #0
    mov w23, #0
    ldp w0, w1, [sp]
    ldr w2, [sp, #8]
    bl get
    mov w24, w1
    SAMPLE
    CELL 32, 0
    SAMPLE
    CELL 48, 0
    SAMPLE
    CELL 16, 32
    cmp w0, #B_STONE
    cset w27, eq
    CELL 16, 48
    cmp w0, #B_STONE
    cset w9, eq
    tst w27, w9
    b.ne 4f
    CELL 32, 48
    b 5f
4:  CELL 80, 0
5:  SAMPLE
    mov w9, #4
    cmp w21, w9
    csel w21, w21, w9, lo
    sub w21, w9, w21
    mov w9, #17
    mov w10, #2
    madd w22, w22, w9, w10
    madd w23, w23, w9, w10
    lsr w22, w22, #2
    lsr w23, w23, #2
    ldrb w9, [x26, #MV_AO]
    ldrb w10, [x26, #MV_SKY]
    ldrb w11, [x26, #MV_BLK]
    cmp w9, w21
    ccmp w10, w22, #0, eq
    ccmp w11, w23, #0, eq
    b.ne 9f
    add w25, w25, #1
    cmp w25, #4
    b.ne 1b
    mov x0, #1
    b 8f
9:  mov x0, #0
8:  LEAVE

; Runs check_cube_quad over both buffers, and check_light too if w0
check_all:
    ENTER
    mov w23, w0
    ADR x19, M
    ldp x20, x21, [x19], #16
    mov w22, #2
1:  cbz x21, 3f
    mov x0, x20
    bl check_cube_quad
    CHECK "face shape, winding, uv", x21
    cbz w23, 2f
    mov x0, x20
    bl check_light
    CHECK "smooth light", x21
2:  add x20, x20, #64
    subs x21, x21, #1
    b.ne 1b
3:  ldp x20, x21, [x19], #16
    subs w22, w22, #1
    b.ne 1b
    LEAVE

; One block of an id at 5,7,9 in open air
.macro ONE id
    bl reset
    PUT 5, 7, 9, \id
    MESH
.endm
; Its middle in 1/256 block
.set CX, 5*256+128
.set CY, 7*256+128
.set CZ, 9*256+128

test_cubes:
    ENTER
    bl reset
    MESH
    COUNT "air", 0, 0
    ONE B_STONE
    COUNT "stone", 6, 0
    OUTWARD "stone outward", MO_OBUF, CX, CY, CZ, 6
    mov w0, #1
    bl check_all
    ; Each side once, at the right place, bright and lit
.irp f, FACE_DOWN, FACE_NORTH, FACE_WEST
    VERT "stone low corner", MO_OBUF, \f, 5*256, 7*256, 9*256, MV_AO, 4
.endr
.irp f, FACE_UP, FACE_SOUTH, FACE_EAST
    VERT "stone high corner", MO_OBUF, \f, 6*256, 8*256, 10*256, MV_SKY, 255
.endr
    VERT "stone block light", MO_OBUF, FACE_UP, 5*256, 8*256, 9*256, MV_BLK, 0
    VERT "stone tile", MO_OBUF, FACE_UP, 5*256, 8*256, 9*256, MV_LAYER, T_STONE
    VERT "stone flags", MO_OBUF, FACE_UP, 5*256, 8*256, 9*256, MV_FLAGS, 0
    PUT 6, 7, 9, B_STONE
    MESH
    COUNT "two stones along x", 10, 0
    mov w0, #1
    bl check_all
    PUT 6, 7, 9, B_AIR
    PUT 5, 8, 9, B_STONE
    MESH
    COUNT "two stones along y", 10, 0
    PUT 5, 8, 9, B_AIR
    PUT 5, 7, 10, B_STONE
    MESH
    COUNT "two stones along z", 10, 0

    ONE B_GLASS
    VERT "glass cutout", MO_OBUF, FACE_UP, 5*256, 8*256, 9*256, MV_FLAGS, MVF_CUTOUT
    PUT 6, 7, 9, B_GLASS
    MESH
    COUNT "glass beside glass", 10, 0
    PUT 6, 7, 9, B_STONE
    MESH
    COUNT "glass beside stone", 11, 0
    PUT 6, 7, 9, B_ICE
    MESH
    COUNT "glass beside ice", 6, 6
    PUT 5, 7, 9, B_ICE
    MESH
    COUNT "ice beside ice", 0, 10
    PUT 5, 7, 9, B_OAK_LEAVES
    PUT 6, 7, 9, B_OAK_LEAVES
    MESH
    COUNT "leaves beside leaves", 12, 0
    TINT "leaves tint", MO_OBUF, FACE_UP, 5*256, 8*256, 9*256, 0x77ab2f
    mov w0, #1
    bl check_all

    ONE B_GRASS_BLOCK
    COUNT "grass block", 6, 0
    TINT "grass top tint", MO_OBUF, FACE_UP, 5*256, 8*256, 9*256, 0x91bd59
    VERT "grass top tile", MO_OBUF, FACE_UP, 5*256, 8*256, 9*256, MV_LAYER, T_GRASS_TOP
    TINT "grass side tint", MO_OBUF, FACE_WEST, 5*256, 8*256, 9*256, 0xffffff
    VERT "grass side tile", MO_OBUF, FACE_WEST, 5*256, 8*256, 9*256, MV_LAYER, T_GRASS_SIDE
    TINT "grass bottom tint", MO_OBUF, FACE_DOWN, 5*256, 7*256, 9*256, 0xffffff
    VERT "grass bottom tile", MO_OBUF, FACE_DOWN, 5*256, 7*256, 9*256, MV_LAYER, T_DIRT

    ; Light sources are lit evenly by their own light, also beside a wall
    ONE B_GLOWSTONE
    PUT 4, 8, 9, B_STONE
    MESH
    VERT "glowstone light", MO_OBUF, FACE_UP, 5*256, 8*256, 9*256, MV_BLK, 255
    VERT "glowstone occlusion", MO_OBUF, FACE_UP, 5*256, 8*256, 9*256, MV_AO, 4
    LEAVE

test_shapes:
    ENTER
    ONE B_SHORT_GRASS
    COUNT "plant", 4, 0
    ; Each of the four planes faces a different corner of the block, so a point far out on one side
    ; sees two of them from behind
    OUTWARD "plant from +x", MO_OBUF, CX+2000, CY, CZ, 2
    OUTWARD "plant from -z", MO_OBUF, CX, CY, CZ-2000, 2
    OUTWARD "plant from +x -z", MO_OBUF, CX+3000, CY, CZ-1000, 2
    VERT "plant top moves", MO_OBUF, FACE_UP, 5*256+13, 8*256, 9*256+13, MV_FLAGS, MVF_CUTOUT|MVF_WAVE_PLANT
    VERT "plant top v", MO_OBUF, FACE_UP, 5*256+13, 8*256, 9*256+13, MV_V, 0
    VERT "plant foot stays", MO_OBUF, FACE_UP, 5*256+243, 7*256, 9*256+13, MV_FLAGS, MVF_CUTOUT
    VERT "plant foot v", MO_OBUF, FACE_UP, 5*256+243, 7*256, 9*256+13, MV_V, 16
    TINT "plant tint", MO_OBUF, FACE_UP, 5*256+13, 7*256, 9*256+243, 0x91bd59

    ONE B_OAK_SLAB
    COUNT "slab", 6, 0
    OUTWARD "slab outward", MO_OBUF, CX, 7*256+64, CZ, 6
    VERT "slab top", MO_OBUF, FACE_UP, 5*256, 7*256+128, 9*256, MV_LAYER, T_OAK_PLANKS
    VERT "slab side v top", MO_OBUF, FACE_EAST, 6*256, 7*256+128, 9*256, MV_V, 8
    VERT "slab side v foot", MO_OBUF, FACE_EAST, 6*256, 7*256, 9*256, MV_V, 16
    PUT 6, 7, 9, B_OAK_SLAB
    MESH
    COUNT "slab beside slab", 10, 0
    PUT 6, 7, 9, B_AIR
    PUT 5, 6, 9, B_STONE
    MESH
    COUNT "slab on stone", 10, 0
    PUT 5, 6, 9, B_GLASS
    MESH
    COUNT "slab on glass", 12, 0
    ; A side whose lower corners are darker: 3, 3, 15, 15 -> 153, upper 255, half way 204
    ONE B_OAK_SLAB
    LIGHT 4, 6, 8, 0x30
    LIGHT 5, 6, 8, 0x30
    LIGHT 6, 6, 8, 0x30
    MESH
    VERT "slab foot light", MO_OBUF, FACE_NORTH, 5*256, 7*256, 9*256, MV_SKY, 153
    VERT "slab side light", MO_OBUF, FACE_NORTH, 5*256, 7*256+128, 9*256, MV_SKY, 204
    ; Occlusion too: floor and diagonal dark at the foot 1, open above 3, half way 2
    PUT 4, 6, 8, B_STONE
    PUT 5, 6, 8, B_STONE
    PUT 6, 6, 8, B_STONE
    MESH
    VERT "slab foot occlusion", MO_OBUF, FACE_NORTH, 5*256, 7*256, 9*256, MV_AO, 2
    VERT "slab side occlusion", MO_OBUF, FACE_NORTH, 5*256, 7*256+128, 9*256, MV_AO, 3
    PUT 4, 6, 8, B_AIR
    PUT 5, 6, 8, B_AIR
    PUT 6, 6, 8, B_AIR
    PUT 5, 7, 9, B_SNOW
    MESH
    COUNT "snow", 6, 0
    OUTWARD "snow outward", MO_OBUF, CX, 7*256+16, CZ, 6
    VERT "snow side light", MO_OBUF, FACE_NORTH, 6*256, 7*256+32, 9*256, MV_SKY, 166
    VERT "snow side v", MO_OBUF, FACE_NORTH, 6*256, 7*256+32, 9*256, MV_V, 14

    ONE B_TORCH
    COUNT "torch", 6, 0
    OUTWARD "torch outward", MO_OBUF, CX, 7*256+80, CZ, 6
    VERT "torch light", MO_OBUF, FACE_UP, 5*256+112, 7*256+160, 9*256+112, MV_BLK, 238
    VERT "torch foot v", MO_OBUF, FACE_UP, 5*256+112, 7*256, 9*256+112, MV_SKY, 255
    PUT 5, 6, 9, B_STONE
    MESH
    COUNT "torch on stone", 11, 0

    ONE B_CACTUS
    COUNT "cactus", 6, 0
    OUTWARD "cactus outward", MO_OBUF, CX, CY, CZ, 6
    VERT "cactus west", MO_OBUF, FACE_WEST, 5*256+16, 7*256, 9*256, MV_V, 16
    VERT "cactus south", MO_OBUF, FACE_SOUTH, 5*256, 8*256, 9*256+240, MV_V, 0
    PUT 5, 8, 9, B_CACTUS
    PUT 6, 7, 9, B_STONE
    MESH
    COUNT "two cacti by stone", 10+6, 0
    LEAVE

test_liquids:
    ENTER
    ONE B_WATER
    COUNT "water", 0, 11
    OUTWARD "water front", MO_TBUF, CX, CY, CZ, 6
    VERT "water top height", MO_TBUF, FACE_UP, 5*256, 7*256+224, 9*256, MV_FLAGS, MVF_WAVE_WATER|MVF_FLUID
    TINT "water tint", MO_TBUF, FACE_UP, 5*256, 7*256+224, 9*256, 0x3f76e4
    VERT "water side top", MO_TBUF, FACE_WEST, 5*256+1, 7*256+224, 9*256, MV_FLAGS, MVF_WAVE_WATER|MVF_FLUID
    VERT "water side top v", MO_TBUF, FACE_WEST, 5*256+1, 7*256+224, 9*256, MV_V, 2
    VERT "water side foot", MO_TBUF, FACE_WEST, 5*256+1, 7*256+1, 9*256, MV_FLAGS, MVF_FLUID
    PUT 6, 7, 9, B_WATER
    MESH
    COUNT "water beside water", 0, 4+2+12
    PUT 6, 7, 9, B_GLASS
    MESH
    COUNT "water beside glass", 6, 10
    PUT 6, 7, 9, B_AIR
    PUT 5, 8, 9, B_WATER
    MESH
    COUNT "water on water", 0, 2+8+8+1
    VERT "lower water is full", MO_TBUF, FACE_WEST, 5*256+1, 8*256, 9*256, MV_FLAGS, MVF_FLUID
    ; Level water beside a higher column: the shared corners rise to meet it
    PUT 6, 7, 9, B_WATER
    PUT 5, 8, 9, B_AIR
    PUT 6, 8, 9, B_WATER
    MESH
    VERT "corner beside column", MO_TBUF, FACE_UP, 6*256, 8*256, 9*256, MV_FLAGS, MVF_FLUID
    VERT "corner beside column", MO_TBUF, FACE_UP, 6*256, 8*256, 10*256, MV_FLAGS, MVF_FLUID
    VERT "corner away from it", MO_TBUF, FACE_UP, 5*256, 7*256+224, 9*256, MV_FLAGS, MVF_WAVE_WATER|MVF_FLUID

    ; A pool in stone shows its surface only, from above and below
    bl reset
    mov w20, #6
1:  mov w0, #0
    mov w1, w20
    mov w3, #B_STONE
    bl layer
    add w20, w20, #1
    cmp w20, #8
    b.ne 1b
    PUT 5, 7, 9, B_WATER
    MESH
    ADR x9, M
    ldr x9, [x9, #MO_TQUADS]
    cmp x9, #2
    cset x0, eq
    CHECK "pool", x9
    ; Shut in by stone it is not drawn. Two such blocks show the surface in the 2/16 gap under
    ; the stone (fluid.rs: an opaque block hides only a full top), but not its back
    mov w1, #8
    mov w3, #B_STONE
    bl layer
    MESH
    ADR x9, M
    ldr x9, [x9, #MO_TQUADS]
    cmp x9, #0
    cset x0, eq
    CHECK "enclosed water", x9
    PUT 6, 7, 9, B_WATER
    MESH
    ADR x9, M
    ldr x9, [x9, #MO_TQUADS]
    cmp x9, #2
    cset x0, eq
    CHECK "covered pool", x9

    ONE B_LAVA
    COUNT "lava", 11, 0
    VERT "lava flags", MO_OBUF, FACE_UP, 5*256, 7*256+224, 9*256, MV_FLAGS, MVF_EMISSIVE|MVF_FLUID
    VERT "lava light", MO_OBUF, FACE_NORTH, 5*256, 7*256+1, 9*256+1, MV_BLK, 255
    LEAVE

; layer(w1 y, w3 id): one layer over all nine chunks
layer:
    ENTER
    ADR x19, NB
    mov w20, #9
    mov w21, w3
    add w22, w1, #64
    lsl w22, w22, #8
1:  ldr x0, [x19], #8
    mov x1, x22
    mov x2, #256
    mov w3, w21
    bl _o_fill
    subs w20, w20, #1
    b.ne 1b
    LEAVE

test_occlusion:
    ENTER
    ; A wall one block high west of the top face
    ONE B_STONE
    PUT 4, 8, 9, B_STONE
    MESH
    VERT "wall nw", MO_OBUF, FACE_UP, 5*256, 8*256, 9*256, MV_AO, 3
    VERT "wall sw", MO_OBUF, FACE_UP, 5*256, 8*256, 10*256, MV_AO, 3
    VERT "wall ne", MO_OBUF, FACE_UP, 6*256, 8*256, 9*256, MV_AO, 4
    VERT "wall se", MO_OBUF, FACE_UP, 6*256, 8*256, 10*256, MV_AO, 4
    ; Walls west and north, corner between them open, then closed
    PUT 5, 8, 8, B_STONE
    MESH
    VERT "corner open", MO_OBUF, FACE_UP, 5*256, 8*256, 9*256, MV_AO, 2
    PUT 4, 8, 8, B_STONE
    MESH
    VERT "corner closed", MO_OBUF, FACE_UP, 5*256, 8*256, 9*256, MV_AO, 1
    ; Two high, the corner cannot be seen around them and the east side stands in for it
    PUT 4, 9, 9, B_STONE
    PUT 5, 9, 8, B_STONE
    MESH
    VERT "corner behind walls", MO_OBUF, FACE_UP, 5*256, 8*256, 9*256, MV_AO, 2
    ; Glass casts no shade, leaves do
    ONE B_STONE
    PUT 4, 8, 9, B_GLASS
    MESH
    VERT "glass wall", MO_OBUF, FACE_UP, 5*256, 8*256, 9*256, MV_AO, 4
    PUT 4, 8, 9, B_OAK_LEAVES
    MESH
    VERT "leaves wall", MO_OBUF, FACE_UP, 5*256, 8*256, 9*256, MV_AO, 3

    ; Which vertex comes first: the dark one off the shared diagonal
    ONE B_STONE
    PUT 4, 8, 8, B_STONE
    MESH
    VERT "dark corner nw", MO_OBUF, FACE_UP, 5*256, 8*256, 9*256, MV_AO, 3
    mov w0, #1
    bl check_all
    PUT 4, 8, 8, B_AIR
    PUT 4, 8, 10, B_STONE
    MESH
    mov w0, #1
    bl check_all

    ; Averages: one of four samples at 11 -> (11+45)*17/4. Black takes the centre, no sky borrows it
    ONE B_STONE
    LIGHT 4, 8, 8, 0xB0
    MESH
    VERT "one darker sample", MO_OBUF, FACE_UP, 5*256, 8*256, 9*256, MV_SKY, 238
    VERT "others stay", MO_OBUF, FACE_UP, 6*256, 8*256, 9*256, MV_SKY, 255
    LIGHT 4, 8, 8, 0
    MESH
    VERT "black sample", MO_OBUF, FACE_UP, 5*256, 8*256, 9*256, MV_SKY, 255
    LIGHT 4, 8, 8, 0x0F
    MESH
    VERT "borrowed sky", MO_OBUF, FACE_UP, 5*256, 8*256, 9*256, MV_SKY, 255
    VERT "block light 15/4", MO_OBUF, FACE_UP, 5*256, 8*256, 9*256, MV_BLK, 64
    LEAVE

test_borders:
    ENTER
    ; A stone in every corner of the section: 8 * 6. x20 bits: x, y, z at the high end
    bl reset
    mov x20, #0
.macro CORNER                       ; w0-w2 = the corner cell, w4-w6 = outward steps
    tst x20, #1
    mov w9, #15
    mov w10, #1
    csel w0, w9, wzr, ne
    csneg w4, w10, w10, ne
    tst x20, #2
    csel w1, w9, wzr, ne
    csneg w5, w10, w10, ne
    tst x20, #4
    csel w2, w9, wzr, ne
    csneg w6, w10, w10, ne
.endm
1:  CORNER
    mov w3, #B_STONE
    bl put
    add x20, x20, #1
    cmp x20, #8
    b.ne 1b
    MESH
    COUNT "corners", 48, 0
    mov w0, #1
    bl check_all
    ; A stone diagonally across in the corner chunks, over and under the ends of the section, darkens
    ; exactly one vertex of the top or bottom face
    mov x20, #0
2:  CORNER
    add w0, w0, w4
    add w1, w1, w5
    add w2, w2, w6
    mov w3, #B_STONE
    bl put
    add x20, x20, #1
    cmp x20, #8
    b.ne 2b
    MESH
    COUNT "corners, diagonals", 48, 0
    mov w0, #1
    bl check_all
    mov x20, #0
3:  tst x20, #2
    cset w2, ne                     ; FACE_UP or FACE_DOWN
    mov w9, #16*256
    csel w4, w9, wzr, ne
    tst x20, #1
    csel w3, w9, wzr, ne
    tst x20, #4
    csel w5, w9, wzr, ne
    ADR x9, M
    ldp x0, x1, [x9]
    bl find
    cbz x0, 4f
    ldrb w9, [x0, #MV_AO]
    cmp w9, #3
    cset x0, eq
4:  CHECK "diagonal occlusion", x20
    add x20, x20, #1
    cmp x20, #8
    b.ne 3b
    ; Then neighbours along x, z and y: 8 faces go each time
    mov w21, #0
5:  mov x20, #0
6:  CORNER
    cmp w21, #0
    csel w4, w4, wzr, eq
    cmp w21, #1
    csel w6, w6, wzr, eq
    cmp w21, #2
    csel w5, w5, wzr, eq
    add w0, w0, w4
    add w1, w1, w5
    add w2, w2, w6
    mov w3, #B_STONE
    bl put
    add x20, x20, #1
    cmp x20, #8
    b.ne 6b
    MESH
    ADR x9, M
    ldr x9, [x9, #MO_OQUADS]
    mov w10, #40
    sub w10, w10, w21, lsl #3
    cmp x9, x10
    cset x0, eq
    CHECK "corners with neighbours", x9
    mov w0, #1
    bl check_all
    add w21, w21, #1
    cmp w21, #3
    b.ne 5b

    ; Walls two high at the section's upper north west corner: needs the second layer above
    bl reset
    PUT 0, 15, 0, B_STONE
    PUT -1, 16, 0, B_STONE
    PUT -1, 17, 0, B_STONE
    PUT 0, 16, -1, B_STONE
    PUT 0, 17, -1, B_STONE
    PUT -1, 16, -1, B_STONE
    MESH
    VERT "walls over the border", MO_OBUF, FACE_UP, 0, 16*256, 0, MV_AO, 2
    PUT 0, 17, -1, B_AIR
    PUT -1, 17, 0, B_AIR
    MESH
    VERT "low walls over the border", MO_OBUF, FACE_UP, 0, 16*256, 0, MV_AO, 1
    LEAVE

test_world_ends:
    ENTER
    bl reset
    PUT 5, -64, 9, B_STONE
    MESH 0
    COUNT "lowest block", 5, 0
    PUT 5, 319, 9, B_STONE
    LIGHT 5, 318, 9, 0
    MESH 23
    COUNT "highest block", 6, 0
    VERT "light above the world", MO_OBUF, FACE_UP, 5*256, 16*256, 9*256, MV_SKY, 255
    MESH 22
    COUNT "section below the top", 0, 0
    MESH 24
    COUNT "no such section", 0, 0

    ; Solid rock everywhere
    ADR x19, NB
    mov w20, #9
1:  ldr x0, [x19], #8
    mov x1, #0
    MOV32 x2, 98304
    mov w3, #B_STONE
    bl _o_fill
    subs w20, w20, #1
    b.ne 1b
    MESH
    COUNT "inside stone", 0, 0
    MESH 0
    COUNT "stone at the bottom", 0, 0
    MESH 23
    COUNT "stone at the top", 256, 0
    mov w0, #0
    bl check_all
    ; Slabs on top hide the faces, though no cell is enclosed: the buffer is given back
    mov w1, #16
    mov w3, #B_OAK_SLAB
    bl layer
    MESH
    COUNT "stone under slabs", 0, 0
    ADR x1, stats0
    mov x0, #0
    bl _malloc_zone_statistics
    mov w20, #200
2:  MESH
    subs w20, w20, #1
    b.ne 2b
    ADR x1, stats1
    mov x0, #0
    bl _malloc_zone_statistics
    ADR x9, stats0
    ADR x10, stats1
    ldr w9, [x9]
    ldr w10, [x10]
    sub w9, w10, w9
    cmp w9, #20
    cset x0, lt
    CHECK "leak without quads", x9

    ; Water and glass without end show nothing
    mov w21, #B_WATER
3:  ADR x19, NB
    mov w20, #9
4:  ldr x0, [x19], #8
    mov x1, #0
    MOV32 x2, 98304
    mov w3, w21
    bl _o_fill
    subs w20, w20, #1
    b.ne 4b
    MESH
    COUNT "all water or glass", 0, 0
    cmp w21, #B_GLASS
    mov w21, #B_GLASS
    b.ne 3b

    ; Leaves: every face of 4096 blocks, through several buffer sizes
    ADR x19, NB
    mov w20, #9
5:  ldr x0, [x19], #8
    mov x1, #0
    MOV32 x2, 98304
    mov w3, #B_OAK_LEAVES
    bl _o_fill
    subs w20, w20, #1
    b.ne 5b
    MESH
    COUNT "all leaves", 24576, 0
    mov w0, #1
    bl check_all
    LEAVE

; Random cubes and light in and around the section: every quad is checked against the rules, and
; their number against a count of the visible faces
.section __TEXT,__const
kinds: .byte B_AIR, B_STONE, B_STONE, B_GLASS, B_OAK_LEAVES, B_ICE, B_AIR, B_STONE
.text
test_random:
    ENTER
    mov w28, #0
1:  MOV32 w27, 12345
    add w27, w27, w28
    mov w19, #-3
    ; Light only where light can be: opaque cells get 0
2:  mov w20, #-3
3:  mov w21, #-3
4:  MOV32 w9, 1103515245
    MOV32 w10, 12345
    madd w27, w27, w9, w10
    ubfx w22, w27, #16, #3
    ADR x9, kinds
    ldrb w22, [x9, x22]
    mov w0, w21
    mov w1, w19
    mov w2, w20
    mov w3, w22
    bl put
    ubfx w3, w27, #20, #8
    cmp w22, #B_STONE
    csel w3, wzr, w3, eq
    mov w0, w21
    mov w1, w19
    mov w2, w20
    bl putl
    add w21, w21, #1
    cmp w21, #19
    b.ne 4b
    add w20, w20, #1
    cmp w20, #19
    b.ne 3b
    add w19, w19, #1
    cmp w19, #19
    b.ne 2b
    MESH
    mov w0, #1
    bl check_all
    ; w23 opaque buffer, w24 translucent
    mov w23, #0
    mov w24, #0
    mov w19, #0
5:  and w0, w19, #15
    lsr w1, w19, #8
    ubfx w2, w19, #4, #4
    bl get
    mov w22, w0
    cbz w0, 8f
    mov w20, #0
6:  ADR x9, normals
    add x9, x9, w20, uxtw #4
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    and w0, w19, #15
    lsr w1, w19, #8
    ubfx w2, w19, #4, #4
    add w0, w0, w10
    add w1, w1, w11
    add w2, w2, w12
    bl get
    cmp w0, #B_STONE
    b.eq 7f
    cmp w22, #B_OAK_LEAVES
    ccmp w0, w22, #0, ne
    b.eq 7f
    cmp w22, #B_ICE
    cinc w24, w24, eq
    cinc w23, w23, ne
7:  add w20, w20, #1
    cmp w20, #6
    b.ne 6b
8:  add w19, w19, #1
    cmp w19, #4096
    b.ne 5b
    ADR x9, M
    ldr x10, [x9, #MO_OQUADS]
    ldr x11, [x9, #MO_TQUADS]
    cmp x10, x23
    ccmp x11, x24, #0, eq
    cset x0, eq
    CHECK "random face count", x28
    add w28, w28, #1
    cmp w28, #8
    b.ne 1b
    LEAVE

; Rolling grassland with a pond, plants and a tree. Prints the median time of 2001 runs.
test_speed:
    ENTER 32
    bl reset
    mov w19, #-16                   ; x
1:  mov w20, #-16                   ; z
2:  ; Height 4..11 from two triangle waves of period 16 and 20
    add w9, w19, #32
    and w9, w9, #15
    sub w9, w9, #8
    cmp w9, #0
    cneg w9, w9, lt
    add w10, w20, #40
    mov w11, #20
    udiv w12, w10, w11
    msub w10, w12, w11, w10
    sub w10, w10, #10
    cmp w10, #0
    cneg w10, w10, lt
    add w9, w9, w10
    lsr w9, w9, #1
    add w21, w9, #3                 ; 3..12
    mov w22, #-3
3:  mov w0, w19
    mov w1, w22
    mov w2, w20
    mov w3, #B_STONE
    mov w9, #B_DIRT
    sub w10, w21, w22
    cmp w10, #3
    csel w3, w9, w3, lt
    mov w9, #B_GRASS_BLOCK
    cmp w10, #0
    csel w3, w9, w3, eq
    bl put
    mov w0, w19
    mov w1, w22
    mov w2, w20
    mov w3, #0
    bl putl
    add w22, w22, #1
    cmp w22, w21
    b.le 3b
    ; Water up to 5, a plant on every fifth column above it
4:  cmp w22, #5
    b.gt 5f
    mov w0, w19
    mov w1, w22
    mov w2, w20
    mov w3, #B_WATER
    bl put
    add w22, w22, #1
    b 4b
5:  cmp w21, #5
    b.le 6f
    add w9, w19, w20, lsl #1
    add w9, w9, #100
    mov w10, #5
    udiv w11, w9, w10
    msub w9, w11, w10, w9
    cbnz w9, 6f
    mov w0, w19
    mov w1, w22
    mov w2, w20
    mov w3, #B_SHORT_GRASS
    bl put
6:  add w20, w20, #1
    cmp w20, #32
    b.ne 2b
    add w19, w19, #1
    cmp w19, #32
    b.ne 1b
    ; Leaves 5x2x5
    mov w22, #0
7:  mov w9, #5
    udiv w10, w22, w9
    msub w0, w10, w9, w22
    udiv w1, w10, w9
    msub w2, w1, w9, w10
    add w0, w0, #1
    add w1, w1, #13
    add w2, w2, #9
    mov w3, #B_OAK_LEAVES
    bl put
    add w22, w22, #1
    cmp w22, #50
    b.ne 7b
    ADR x20, times
    mov w21, #2001
8:  bl free_mesh
    bl _rt_time_ns
    mov x22, x0
    ADR x0, NB
    mov w1, #4
    ADR x2, M
    bl _mesh_section
    bl _rt_time_ns
    sub x0, x0, x22
    str x0, [x20], #8
    subs w21, w21, #1
    b.ne 8b
    ADR x0, times
    mov x1, #2001
    mov x2, #8
    ADR x3, compare
    bl _qsort
    ADR x9, times
    ldr x10, [x9, #1000*8]
    ldr x11, [x9, #1980*8]
    ADR x12, M
    ldr x13, [x12, #MO_OQUADS]
    ldr x14, [x12, #MO_TQUADS]
    stp x13, x14, [sp]
    stp x10, x11, [sp, #16]
    mov x20, x10
    CSTR x0, "surface section: %ld opaque + %ld translucent quads, median %ld ns, 99%% under %ld ns\n"
    bl _printf
    MOV32 x9, 300000
    cmp x20, x9
    cset x0, lo
    CHECK "under 300 us", x20
    LEAVE
compare:
    ldr x0, [x0]
    ldr x1, [x1]
    cmp x0, x1
    cset w0, hi
    csinv w0, w0, wzr, hs
    ret

; Quads of a model module: a stand-in gives every block a top, shaded like a north side, and a glowing
; translucent north side without shade
.section __DATA,__const
.p2align 3
stand_in:
    .short 0,256,0, 0,256,256, 256,256,256, 256,256,0
    .byte 0,0, 0,128, 128,128, 128,0
    .byte FACE_UP, FACE_UP, RL_CUTOUT, 0
    .short 0xC123
    .byte BQF_SHADE | BQF_EDGE | FACE_NORTH << 5, 0
    .zero 8
    .short 256,256,0, 256,0,0, 0,0,0, 0,256,0
    .byte 0,0, 0,128, 128,128, 128,0
    .byte FACE_NORTH, 255, RL_TRANS, 0
    .short 0x4005
    .byte BQF_AO | BQF_EDGE | FACE_NORTH << 5, 15
    .zero 8
.text
.p2align 2
quads_of:
    mov w9, #1
    stp w9, wzr, [x4, #MQ_RUNS]
    mov w9, #16                     ; moved by 1/16 and 2/16
    mov w10, #32
    strh w9, [x4, #MQ_OFF]
    strh wzr, [x4, #MQ_OFF+2]
    strh w10, [x4, #MQ_OFF+4]
    ADR x9, stand_in
    mov x10, #2
    stp x9, x10, [x4, #MQ_RUN0]
    mov x0, #1
    ret
test_models:
    ENTER
    ADR x0, quads_of
    mov w1, #2
    CKCALL _mesh_set_models
    ONE B_OAK_SLAB
    COUNT "model quads", 1, 1
    VERT "model tile, low byte", MO_OBUF, FACE_NORTH, 5*256+16, 8*256, 9*256+32, MV_LAYER, 0x23
    VERT "model tile, high byte", MO_OBUF, FACE_NORTH, 5*256+16, 8*256, 9*256+32, MV_LAYER+1, 0xC1
    VERT "model layer", MO_OBUF, FACE_NORTH, 5*256+16, 8*256, 9*256+32, MV_FLAGS, MVF_CUTOUT|MVF_FINE_UV
    VERT "model uv, eighths of a texel", MO_OBUF, FACE_NORTH, 6*256+16, 8*256, 10*256+32, MV_U, 128
    VERT "model sky light", MO_OBUF, FACE_NORTH, 5*256+16, 8*256, 9*256+32, MV_SKY, 255
    VERT "no shade is like the top", MO_TBUF, FACE_UP, 6*256+16, 8*256, 9*256+32, MV_LAYER+1, 0x40
    VERT "model emission", MO_TBUF, FACE_UP, 6*256+16, 8*256, 9*256+32, MV_BLK, 255
    PUT 5, 8, 9, B_STONE            ; hides the top of the block below
    MESH
    COUNT "a model quad is culled", 1, 2
    mov x0, #0
    mov w1, #0
    CKCALL _mesh_set_models
    ONE B_STONE
    COUNT "built-in shapes again", 6, 0
    LEAVE

; Colours by block: the stand-in gives red x, green z, blue plane<<6 | world y
tints_of:
    ldr x9, [x0, #4*8]              ; the nine chunks arrive
    ldr x9, [x9]
    mov w10, #0
1:  and w11, w10, #15
    lsr w12, w10, #4
    orr w11, w11, w12, lsl #8
    and w13, w3, #63
    orr w13, w13, w1, lsl #6
    orr w11, w11, w13, lsl #16
    orr w11, w11, #0xff000000
    str w11, [x2, w10, uxtw #2]
    add w10, w10, #1
    cmp w10, #256
    b.ne 1b
    ADR x9, tint_calls
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ; Nothing the caller may not rely on survives
.irp r, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17
    mov x\r, #-1
.endr
.irp r, 0, 1, 2, 3, 4, 5, 6, 7, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31
    movi v\r\().16b, #0xA5
.endr
    ret
.zerofill __DATA,__bss,tint_calls,4,2
test_tints:
    ENTER
    ADR x0, tints_of
    mov x1, #0
    CKCALL _mesh_set_tints
    ONE B_GRASS_BLOCK
    COUNT "tinted grass block", 6, 0
    TINT "grass top by block", MO_OBUF, FACE_UP, 5*256, 8*256, 9*256, 0x050907
    TINT "grass side stays white", MO_OBUF, FACE_WEST, 5*256, 8*256, 9*256, 0xffffff
    TINT "grass south side stays white", MO_OBUF, FACE_SOUTH, 5*256, 8*256, 10*256, 0xffffff
    ONE B_WATER
    COUNT "tinted water", 0, 11
    TINT "water by block", MO_TBUF, FACE_UP, 5*256, 7*256+224, 9*256, 0x050987
    TINT "water side by block", MO_TBUF, FACE_WEST, 5*256+1, 7*256+1, 9*256, 0x050987
    ONE B_OAK_LEAVES
    TINT "leaves by block", MO_OBUF, FACE_DOWN, 5*256, 7*256, 9*256, 0x050947
    PUT 15, 7, 0, B_OAK_LEAVES
    PUT 0, 7, 15, B_SHORT_GRASS
    PUT 1, 7, 15, B_BIRCH_LEAVES
    PUT 3, 7, 3, B_STONE
    ADR x9, tint_calls
    str wzr, [x9]
    MESH
    TINT "leaves in a corner", MO_OBUF, FACE_UP, 15*256, 8*256, 0, 0x0f0047
    TINT "plant in the other", MO_OBUF, FACE_UP, 13, 7*256, 15*256+243, 0x000f07
    TINT "birch has one colour", MO_OBUF, FACE_UP, 1*256, 8*256, 15*256, 0x80a755
    TINT "stone has none", MO_OBUF, FACE_UP, 3*256, 8*256, 3*256, 0xffffff
    ADR x9, tint_calls
    ldr w9, [x9]
    cmp w9, #2
    cset w0, eq
    CHECK "a plane is made once, and only if needed", x9
    mov x0, #0
    mov x1, #0
    CKCALL _mesh_set_tints
    ONE B_GRASS_BLOCK
    TINT "plains again", MO_OBUF, FACE_UP, 5*256, 8*256, 9*256, 0x91bd59
    LEAVE

FN _main
    ENTER
    bl _o_init
    ADR x19, NB
    mov w20, #0
1:  mov w9, #3
    udiv w1, w20, w9
    msub w0, w1, w9, w20
    bl _chunk_new
    str x0, [x19], #8
    add w20, w20, #1
    cmp w20, #9
    b.ne 1b
    bl test_cubes
    bl test_shapes
    bl test_liquids
    bl test_occlusion
    bl test_borders
    bl test_world_ends
    bl test_random
    bl test_models
    bl test_tints
    bl test_speed
    CSTR x0, "mesher"
    bl _t_done
    LEAVE
