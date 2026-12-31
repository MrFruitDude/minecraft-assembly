; Renders offscreen, reads the BMPs back and checks pixels worked out by hand:
;   tools/t.sh gfx jmath
; Pictures to look at: build/t_gfx/{order,day,night,water}.bmp
.include "test.inc"
.include "sky.inc"
.include "beams.inc"

.set TILES, 81
.set MESH_BYTES, 0x100000
.zerofill __DATA,__bss,atlas,TILES*1024,4
.zerofill __DATA,__bss,font,128*48,4
.zerofill __DATA,__bss,mesh,MESH_BYTES,4
.zerofill __DATA,__bss,list,2048*DR_SIZE,4
.zerofill __DATA,__bss,tlist,16*DR_SIZE,4
.zerofill __DATA,__bss,ents,4096,4
.zerofill __DATA,__bss,hud,65536,4
.zerofill __DATA,__bss,params,FP_SIZE,4
.zerofill __DATA,__bss,skyblock,SK_SIZE,4
.zerofill __DATA,__bss,mats,192,4
.zerofill __DATA,__bss,shot,8,3       ; the BMP last read back
.section __DATA,__data
.p2align 4
clouds:                               ; CD of sky.inc
    .float -6.0, -2.0, 10.0, 0.0
    .float 0.0, 1.0, 0.0, 0.5,  0.0, 0.0, 1.0, 0.5,  1.0, 0.0, 0.0, 0.5,  0.0, 0.0, 0.0, 0.5
    .quad cloud_quads
    .long 3, 1, 3, 0, 0, 0
cloud_quads:
    .long 3, 2, 1<<4|2

glassy:                               ; PQ: half there, white, before the clouds
    .float 0, 0, 5
    .long 0x40000000|T_STONE
    .float 1, 1, 0
    .long 0x80ffffff
    .float 1, -1, 0
    .long 240
    .float 0, 0, 1, 1
whites: .long -1
beamlist:                             ; Beam: red, turned to 45 degrees, 0.2 and 0.8 wide, before the clouds
    .float -0.5, -1, 4,  1,  0, 2
    .long 0xff0000
    .float 40, 0.2, 0.8
portallist:                           ; Portal: a whole block round the beam
    .float -0.5, -0.5, 4,  0,  0, 1
    .long 63, 0
bolts:                                ; two quads, 4 and 6 away, the second seen from behind
    .float -1,-1,4,  1,-1,4,  1,1,4,  -1,1,4
    .float -1,-1,6,  -1,1,6,  1,1,6,  1,-1,6

.section __TEXT,__const
.p2align 2
; Corners of a unit cube's faces, counter-clockwise from outside: x | y<<1 | z<<2
corners:
    .byte 0,1,5,4,  6,7,3,2,  1,0,2,3,  4,5,7,6,  0,4,6,2,  5,1,3,7
; Edges of the outline box, corner pairs
edges:
    .byte 0,1, 1,5, 5,4, 4,0, 2,3, 3,7, 7,6, 6,2, 0,2, 1,3, 5,7, 4,6
.text

; FP field = float constant. x19 = params.
.macro FSET off, v
    .section __TEXT,__const
    .p2align 2
Lf\@: .float \v
    .text
    adrp x9, Lf\@@PAGE
    ldr s16, [x9, Lf\@@PAGEOFF]
    str s16, [x19, #\off]
.endm
.macro FLOAT r, v
    .section __TEXT,__const
    .p2align 2
Lf\@: .float \v
    .text
    adrp x9, Lf\@@PAGE
    ldr \r, [x9, Lf\@@PAGEOFF]
.endm
.macro VEC off, x, y, z
    FSET \off, \x
    FSET (\off+4), \y
    FSET (\off+8), \z
.endm
; A draw record in list l at index i
.macro PUT l, i, x, y, z, quads, handle
    ADR x10, \l
    add x10, x10, #\i*DR_SIZE
    FLOAT s0, \x
    FLOAT s1, \y
    FLOAT s2, \z
    stp s0, s1, [x10]
    str s2, [x10, #8]
    mov w9, \quads
    str w9, [x10, #DR_QUADS]
    str \handle, [x10, #DR_BUF]
.endm
.macro COUNTS n, t
    mov w9, #\n
    str w9, [x19, #FP_NDRAWS]
    mov w9, #\t
    str w9, [x19, #FP_NTDRAWS]
.endm
.macro PIX name, x, y, rgb, tol=1
    mov w0, #\x
    mov w1, #\y
    MOV32 w2, \rgb
    mov w3, #\tol
    bl Lpixel_is
    CHECK "\name", #\x
.endm
.macro SHOOT path
    mov x0, x19
    CKCALL _gfx_frame
    CSTR x0, "build/t_gfx/\path"
    bl Lshoot
.endm

; Lshoot(path): capture and read back
Lshoot:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    CKCALL _gfx_capture
    cmp w0, #0
    cset x0, eq
    CHECK "capture", #0
    adrp x9, shot@PAGE
    ldr x0, [x9, shot@PAGEOFF]
    bl _free
    mov x0, x19
    mov x1, #0
    bl _rt_read_file
    adrp x9, shot@PAGE
    str x0, [x9, shot@PAGEOFF]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lpixel(w0 x, w1 y) -> w0 0xAARRGGBB
Lpixel:
    adrp x9, shot@PAGE
    ldr x9, [x9, shot@PAGEOFF]
    ldr w10, [x9, #18]
    madd w10, w10, w1, w0
    add x9, x9, #54
    ldr w0, [x9, w10, uxtw #2]
    ret

; Lpixel_is(w0 x, w1 y, w2 rgb, w3 tolerance per channel) -> 1 if it matches. Prints a mismatch.
Lpixel_is:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    str x2, [sp, #32]
    bl Lpixel
    mov w4, #0
    mov w5, #3
    mov w6, w0
    mov w7, w2
1:  and w8, w6, #255
    and w9, w7, #255
    subs w8, w8, w9
    cneg w8, w8, mi
    cmp w8, w3
    cinc w4, w4, hi
    lsr w6, w6, #8
    lsr w7, w7, #8
    subs w5, w5, #1
    b.ne 1b
    cbz w4, 2f
    ldp x8, x9, [sp, #16]
    ldr x10, [sp, #32]
    sub sp, sp, #32
    stp x8, x9, [sp]
    and x0, x0, #0xffffff
    stp x0, x10, [sp, #16]
    CSTR x0, "pixel %d,%d is %06lx, expected %06lx\n"
    bl _printf
    mov sp, x29
    mov x0, #0
    b 3f
2:  mov x0, #1
3:  ldp x29, x30, [sp], #48
    ret

; Lface(x0 MV*, w1 face, w2 x|y<<8|z<<16, w3 layer, w4 sky|blk<<8|tint<<16|flags<<24, w5 ao) -> x0
Lface:
    ADR x6, corners
    add x6, x6, w1, uxtw #2
    mov w7, #0
1:  ldrb w8, [x6, w7, uxtw]
    ubfx w9, w2, #0, #8
    ubfx w10, w2, #8, #8
    ubfx w11, w2, #16, #8
    and w12, w8, #1
    add w9, w9, w12
    ubfx w12, w8, #1, #1
    add w10, w10, w12
    ubfx w12, w8, #2, #1
    add w11, w11, w12
    lsl w9, w9, #8
    lsl w10, w10, #8
    lsl w11, w11, #8
    strh w9, [x0]
    strh w10, [x0, #2]
    strh w11, [x0, #4]
    strb w1, [x0, #MV_FACE]
    strb w5, [x0, #MV_AO]
    ; u,v: 0,16  16,16  16,0  0,0
    cmp w7, #1
    mov w12, #16
    ccmp w7, #2, #4, ne
    csel w9, w12, wzr, eq
    cmp w7, #2
    csel w10, w12, wzr, lo
    strb w9, [x0, #MV_U]
    strb w10, [x0, #MV_V]
    strh w3, [x0, #MV_LAYER]
    str w4, [x0, #MV_SKY]
    add x0, x0, #MV_SIZE
    add w7, w7, #1
    cmp w7, #4
    b.lo 1b
    ; w4 names a TINT_*: its plains colour goes into the tint bytes of vertices 0, 1, 2
    ubfx w9, w4, #16, #8
    ADR x10, tint_rgb
    ldr w9, [x10, w9, uxtw #2]
    ubfx w10, w9, #16, #8
    strb w10, [x0, #MV_TINT-4*MV_SIZE]
    ubfx w10, w9, #8, #8
    strb w10, [x0, #MV_TINT-3*MV_SIZE]
    strb w9, [x0, #MV_TINT-2*MV_SIZE]
    ret
.section __TEXT,__const
.p2align 2
tint_rgb: .long 0xffffff, 0x91bd59, 0x77ab2f, 0x3f76e4
.text
.p2align 2

; Lcube(x0 MV*, w2 position, w3 layer, w4 attributes) -> x0
Lcube:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov w19, #0
1:  mov w1, w19
    mov w5, #4
    bl Lface
    add w19, w19, #1
    cmp w19, #6
    b.lo 1b
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lupload(x0 end of the vertices in mesh) -> x0 handle, w1 quads
Lupload:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ADR x9, mesh
    sub x1, x0, x9
    lsr x1, x1, #6
    str x1, [sp, #16]
    mov x0, x9
    CKCALL _gfx_mesh_upload
    ldr x1, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; w0 = one quad mesh. Usage: ONE face, layer, attributes, ao -> x0 handle
.macro ONE face, layer, attr, ao=4
    ADR x0, mesh
    mov w1, #\face
    mov w2, #0
    mov w3, #\layer
    MOV32 w4, \attr
    mov w5, #\ao
    bl Lface
    bl Lupload
.endm

; Lcamera(s0 fovy, s1 aspect, s2 pitch, s3 yaw): fills FP_VIEWPROJ and FP_INVVP. near 0.05, far 512
Lcamera:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp s2, s3, [sp, #16]
    ADR x0, mats
    FLOAT s2, 0.05
    FLOAT s3, 512.0
    bl _mat_perspective
    ADR x0, mats+64
    ldp s0, s1, [sp, #16]
    bl _mat_view
    add x0, x19, #FP_VIEWPROJ
    ADR x1, mats
    add x2, x1, #64
    bl _mat_mul
    add x0, x19, #FP_INVVP
    add x1, x19, #FP_VIEWPROJ
    bl _mat_inverse
    ldp x29, x30, [sp], #32
    ret

; Lentity_quad(x0 EV*, s0 x, s1 y, s2 z, s3 size, w1 layer, w2 color, w3 light) -> x0. Faces north.
Lentity_quad:
    mov w4, #0
1:  cmp w4, #1
    ccmp w4, #2, #4, ne
    fmov s6, wzr
    fcsel s4, s3, s6, eq            ; x: 0, size, size, 0
    cmp w4, #2
    fcsel s5, s3, s6, hs            ; y: 0, 0, size, size
    fadd s4, s4, s0
    fadd s5, s5, s1
    stp s4, s5, [x0]
    str s2, [x0, #EV_Z]
    fmov s7, #16.0
    cmp w4, #1
    ccmp w4, #2, #4, ne
    fcsel s4, s7, s6, eq
    cmp w4, #2
    fcsel s5, s6, s7, hs
    stp s4, s5, [x0, #EV_U]
    stp w1, w2, [x0, #EV_LAYER]
    str w3, [x0, #EV_LIGHT]
    add x0, x0, #EV_SIZE
    add w4, w4, #1
    cmp w4, #4
    b.lo 1b
    ret

; Lhud_quad(x0 HV*, w1 x, w2 y, w3 size px, w4 layer, w5 color, w6 texels across) -> x0
Lhud_quad:
    mov w7, #0
1:  cmp w7, #1
    ccmp w7, #2, #4, ne
    csel w8, w3, wzr, eq
    csel w10, w6, wzr, eq
    cmp w7, #2
    csel w9, w3, wzr, hs
    csel w11, w6, wzr, hs
    add w8, w8, w1
    add w9, w9, w2
    ucvtf s0, w8
    ucvtf s1, w9
    ucvtf s2, w10
    ucvtf s3, w11
    stp s0, s1, [x0]
    stp s2, s3, [x0, #HV_U]
    stp w5, w4, [x0, #HV_COLOR]
    add x0, x0, #HV_SIZE
    add w7, w7, #1
    cmp w7, #4
    b.lo 1b
    ret

; Llines(x0 LV*, s0 x, s1 y, s2 z, w1 color): the 12 edges of a unit cube, 24 vertices
Llines:
    ADR x2, edges
    mov w3, #0
1:  ldrb w4, [x2, w3, uxtw]
    and w5, w4, #1
    ubfx w6, w4, #1, #1
    ubfx w7, w4, #2, #1
    ucvtf s3, w5
    ucvtf s4, w6
    ucvtf s5, w7
    fadd s3, s3, s0
    fadd s4, s4, s1
    fadd s5, s5, s2
    stp s3, s4, [x0]
    str s5, [x0, #8]
    str w1, [x0, #LV_COLOR]
    add x0, x0, #LV_SIZE
    add w3, w3, #1
    cmp w3, #24
    b.lo 1b
    ret

; Fills one tile of the atlas: TILE index, 0xAABBGGRR
.macro TILE i, color
    ADR x0, atlas
    add x0, x0, #(\i*1024)&0xfff
    add x0, x0, #(\i*1024)>>12, lsl #12
    MOV32 w1, \color
    bl Lfill
.endm
Lfill:
    mov w2, #256
1:  str w1, [x0], #4
    subs w2, w2, #1
    b.ne 1b
    ret

; The test atlas. Solid tiles make shading easy to predict, patterns show orientation.
Lmake_atlas:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    TILE T_STONE, 0xffffffff
    TILE T_DIRT, 0xff0000ff
    TILE T_WATER, 0x80ffffff
    TILE T_SUN, 0xff80e0ff
    TILE T_MOON, 0xffe0d8d0
    TILE T_SAND, 0xffa0d0e0
    ; T_GRASS_TOP: red = 16x, green = 16y, blue 128
    ADR x0, atlas+T_GRASS_TOP*1024
    ; T_GLASS: opaque rim, clear inside. T_SHORT_GRASS: stripes. T_OAK_PLANKS: grey checks, dark top left
    ADR x1, atlas+T_GLASS*1024
    ADR x2, atlas+T_SHORT_GRASS*1024
    ADR x3, atlas+T_OAK_PLANKS*1024
    ADR x4, atlas+T_GRASS_SIDE*1024
    mov w5, #0
1:  and w6, w5, #15                 ; x
    lsr w7, w5, #4                  ; y
    lsl w8, w6, #4
    orr w8, w8, w7, lsl #12
    MOV32 w9, 0xff800000
    orr w8, w8, w9
    str w8, [x0], #4
    sub w8, w6, #1
    sub w9, w7, #1
    cmp w8, #14
    ccmp w9, #14, #2, lo
    MOV32 w9, 0xfff0e0c0
    csel w8, wzr, w9, lo
    str w8, [x1], #4
    MOV32 w9, 0xffb0b0b0
    tst w6, #2
    csel w8, w9, wzr, eq
    cmp w7, #4
    csel w8, w8, wzr, hs
    str w8, [x2], #4
    eor w8, w6, w7
    MOV32 w9, 0xffb0b0b0
    MOV32 w10, 0xff909090
    tst w8, #4
    csel w8, w9, w10, eq
    orr w9, w6, w7
    cmp w9, #4
    MOV32 w10, 0xff202020
    csel w8, w8, w10, hs
    str w8, [x3], #4
    eor w8, w6, w7
    MOV32 w9, 0xffb8b8b8
    MOV32 w10, 0xffa0a0a0
    tst w8, #1
    csel w8, w9, w10, eq
    str w8, [x4], #4
    add w5, w5, #1
    cmp w5, #256
    b.lo 1b
    ; Font: a checkerboard of single pixels, white where x+y is even
    ADR x0, font
    mov w5, #0
2:  eor w6, w5, w5, lsr #7
    tst w6, #1
    csetm w6, eq
    strb w6, [x0], #1
    add w5, w5, #1
    mov w9, #128*48
    cmp w5, w9
    b.lo 2b
    ldp x29, x30, [sp], #16
    ret

; Llandscape: fills mesh with one 16x16 section of ground, a pool, pillars, glass and plants.
; -> x0 end. The pool's surface is a separate mesh, see Lpool.
Llandscape:
    ENTER
    ADR x20, mesh
    mov w21, #0                     ; x
1:  mov w22, #0                     ; z
2:  ; Block light falls off from a lamp at 12,12
    sub w9, w21, #12
    cmp w9, #0
    cneg w9, w9, lt
    sub w10, w22, #12
    cmp w10, #0
    cneg w10, w10, lt
    add w9, w9, w10
    mov w10, #14
    subs w9, w10, w9
    csel w9, w9, wzr, gt
    mov w10, #17
    mul w9, w9, w10
    mov w23, #255
    orr w23, w23, w9, lsl #8        ; sky, block
    sub w9, w21, #3
    sub w10, w22, #3
    cmp w9, #6
    ccmp w10, #6, #2, lo
    b.lo 3f
    orr w4, w23, #TINT_GRASS<<16
    mov w3, #T_GRASS_SIDE
    mov w9, #3                      ; ground is the top of y = 3
    b 4f
3:  mov w4, w23
    mov w3, #T_SAND
    mov w9, #1
4:  orr w2, w21, w9, lsl #8
    orr w2, w2, w22, lsl #16
    mov x0, x20
    mov w1, #FACE_UP
    mov w5, #4
    bl Lface
    mov x20, x0
    ; Plants on one diagonal: two faces of a cube with a waving, cutout texture
    add w9, w21, w22
    cmp w9, #14
    b.ne 5f
    cmp w21, #9
    b.lo 5f
    MOV32 w9, (TINT_GRASS<<16)|((MVF_CUTOUT|MVF_WAVE_PLANT)<<24)
    orr w4, w23, w9
    orr w2, w21, #4<<8
    orr w2, w2, w22, lsl #16
    mov w3, #T_SHORT_GRASS
    mov w1, #FACE_NORTH
    mov w5, #4
    bl Lface
    mov w1, #FACE_SOUTH
    mov w5, #4
    bl Lface
    mov x20, x0
5:  add w22, w22, #1
    cmp w22, #16
    b.lo 2b
    add w21, w21, #1
    cmp w21, #16
    b.lo 1b
    mov x0, x20
.macro BLOCK x, y, z, layer, attr
    MOV32 w2, \x|(\y<<8)|(\z<<16)
    mov w3, #\layer
    MOV32 w4, \attr
    bl Lcube
.endm
    BLOCK 1, 4, 12, T_OAK_PLANKS, 0xff
    BLOCK 1, 5, 12, T_OAK_PLANKS, 0xff
    BLOCK 2, 4, 12, T_DIRT, 0xff
    BLOCK 12, 4, 12, T_SAND, 0xffff|(MVF_EMISSIVE<<24)
    BLOCK 6, 4, 13, T_GLASS, 0xff|(MVF_CUTOUT<<24)
    BLOCK 7, 4, 13, T_GLASS, 0xff|(MVF_CUTOUT<<24)
    ; Walls of the pool, y 2 and 3
    mov w21, #3
6:  mov w22, #2
7:  mov w4, #0xc0
    mov w3, #T_OAK_PLANKS
    mov w1, #FACE_EAST
    mov w2, #2
    orr w2, w2, w22, lsl #8
    orr w2, w2, w21, lsl #16
    mov w5, #2
    bl Lface
    mov w1, #FACE_WEST
    mov w2, #9
    orr w2, w2, w22, lsl #8
    orr w2, w2, w21, lsl #16
    bl Lface
    mov w1, #FACE_SOUTH
    mov w2, w21
    orr w2, w2, w22, lsl #8
    orr w2, w2, #2<<16
    bl Lface
    mov w1, #FACE_NORTH
    mov w2, w21
    orr w2, w2, w22, lsl #8
    mov w9, #9
    orr w2, w2, w9, lsl #16
    bl Lface
    add w22, w22, #1
    cmp w22, #4
    b.lo 7b
    add w21, w21, #1
    cmp w21, #9
    b.lo 6b
    LEAVE

; Lpool: the water surface of the pool, waving -> x0 end
Lpool:
    ENTER
    ADR x0, mesh
    mov w21, #3
1:  mov w22, #3
2:  mov w1, #FACE_UP
    orr w2, w21, #3<<8
    orr w2, w2, w22, lsl #16
    mov w3, #T_WATER
    MOV32 w4, 0xff|(TINT_WATER<<16)|(MVF_WAVE_WATER<<24)
    mov w5, #4
    bl Lface
    add w22, w22, #1
    cmp w22, #9
    b.lo 2b
    add w21, w21, #1
    cmp w21, #9
    b.lo 1b
    LEAVE

; Lfootprint() -> physical memory of this process in bytes
Lfootprint:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    sub sp, sp, #128
    bl _getpid
    mov w1, #0                      ; RUSAGE_INFO_V0
    mov x2, sp
    bl _proc_pid_rusage
    ldr x0, [sp, #72]               ; ri_phys_footprint
    mov sp, x29
    ldp x29, x30, [sp], #16
    ret

FN _main
    ENTER 64
    CSTR x0, "build/t_gfx"
    bl _rt_mkdirs
    ADR x19, params
    mov x0, #0
    mov w1, #64
    mov w2, #64
    CKCALL _gfx_init
    mov w20, w0
    cmp w0, #0
    cset x0, eq
    CHECK "init", #0
    cbz w20, 1f
    CSTR x0, "gfx"
    bl _t_done
    LEAVE
1:  CSTR x0, "build/t_gfx/none.bmp"
    CKCALL _gfx_capture
    cmn w0, #1
    cset x0, eq
    CHECK "capture before any frame", #0
    mov w0, #256
    mov w1, #256
    CKCALL _gfx_resize
    bl Lmake_atlas
    ADR x0, atlas
    mov w1, #TILES
    CKCALL _gfx_set_atlas
    ADR x0, font
    mov w1, #128
    mov w2, #48
    CKCALL _gfx_set_font
    ADR x0, mesh
    mov w1, #0
    CKCALL _gfx_mesh_upload
    cmp x0, #0
    cset x0, eq
    CHECK "empty mesh", #0
    mov x0, #0
    CKCALL _gfx_mesh_free

    ; ---- 1: predictable pixels. 90 degree view along +Z, 256x256, noon, fog far away.
    VEC FP_FOG, 0.2, 0.4, 0.6
    VEC FP_SKYTOP, 0.2, 0.4, 0.6
    VEC FP_SUNDIR, 0.0, 1.0, 0.0
    FSET FP_DAY, 1.0
    FSET FP_FOGSTART, 1000.0
    FSET FP_FOGEND, 2000.0
    MOV64 x9, 0x4072c00000000000    ; y = 300.0
    str x9, [x19, #FP_CAMY]
    FLOAT s0, 1.5707963
    fmov s1, #1.0
    fmov s2, wzr
    fmov s3, wzr
    bl Lcamera
    ; Nothing but sky: every count 0 and every pointer NULL
    SHOOT empty.bmp
    PIX "sky only", 128, 100, 0x336699
    PIX "sky corner", 0, 0, 0x336699

    ; One degenerate list, with visible quads on both sides of a u16
    ; index split and in the last batch. baseVertex must reach all of them.
    mov x0, #0x400000                ; 65,536 * 64
    bl _rt_alloc
    mov x20, x0
.macro MARK i, column
    mov w9, #\i
    add x0, x20, x9, lsl #6
    mov w1, #FACE_NORTH
    mov w2, #\column
    mov w3, #T_DIRT
    mov w4, #0xff
    mov w5, #4
    bl Lface
.endm
    MARK 0, 0
    MARK 16382, 1
    MARK 16383, 2
    MARK 32765, 3
    MARK 32766, 4
    MARK 65535, 5
    mov x0, x20
    mov w1, #65536
    CKCALL _gfx_mesh_upload
    mov x21, x0
    mov x0, x20
    bl _rt_free
    ADR x9, list
    str x9, [x19, #FP_DRAWS]
    COUNTS 1, 0
    PUT list, 0, -4.0, -0.5, 8.0, #16383, x21
    SHOOT split.bmp
    PIX "last quad of first batch", 168, 128, 0xcc0000
    PIX "next batch excluded", 152, 128, 0x336699
    PUT list, 0, -4.0, -0.5, 8.0, #16384, x21
    SHOOT split.bmp
    PIX "one quad in next batch", 152, 128, 0xcc0000
    PIX "short last batch", 136, 128, 0x336699
    PUT list, 0, -4.0, -0.5, 8.0, #65536, x21
    SHOOT split.bmp
    PIX "first quad", 184, 128, 0xcc0000
    PIX "last quad in second batch", 136, 128, 0xcc0000
    PIX "first quad in third batch", 120, 128, 0xcc0000
    PIX "last quad in fifth batch", 104, 128, 0xcc0000
    mov x0, x21
    CKCALL _gfx_mesh_free
    COUNTS 0, 0
    str xzr, [x19, #FP_DRAWS]

    ; Meshes. Everything faces north, towards the camera.
    ONE FACE_NORTH, T_DIRT, 0xff
    str x0, [sp]                    ; red
    ONE FACE_SOUTH, T_SAND, 0xff
    str x0, [sp, #8]                ; seen from behind
    ONE FACE_NORTH, T_WATER, 0xff
    str x0, [sp, #16]               ; half-transparent white
    ONE FACE_NORTH, T_GLASS, 0xff|(MVF_CUTOUT<<24)
    str x0, [sp, #24]
    ONE FACE_NORTH, T_STONE, 0xff, 1
    str x0, [sp, #32]               ; darkest corner shade
    ONE FACE_NORTH, T_STONE, 0x00
    str x0, [sp, #40]               ; no light
    ; A white wall of 8x8 blocks
    ADR x0, mesh
    mov w20, #0
2:  and w9, w20, #7
    lsr w10, w20, #3
    orr w2, w9, w10, lsl #8
    mov w1, #FACE_NORTH
    mov w3, #T_STONE
    mov w4, #0xff
    mov w5, #4
    bl Lface
    add w20, w20, #1
    cmp w20, #64
    b.lo 2b
    bl Lupload
    str x0, [sp, #48]

    ADR x9, list
    str x9, [x19, #FP_DRAWS]
    ADR x9, tlist
    str x9, [x19, #FP_TDRAWS]
    ; Red at distance 4 covers pixels 112..143, the wall at distance 8 covers 64..191
    ldr x20, [sp, #48]
    ldr x21, [sp]
    ldr x22, [sp, #8]
    PUT list, 0, -4.0, -4.0, 8.0, #64, x20
    PUT list, 1, -0.5, -0.5, 4.0, #1, x21
    PUT list, 2, -0.5, -0.5, 1.0, #1, x22
    COUNTS 3, 0
    SHOOT order.bmp
    PIX "far first", 128, 128, 0xcc0000
    PIX "left edge inside", 112, 128, 0xcc0000
    PIX "left edge outside", 111, 128, 0xcccccc
    PIX "right edge inside", 143, 128, 0xcc0000
    PIX "right edge outside", 144, 128, 0xcccccc
    PIX "top edge inside", 128, 112, 0xcc0000
    PIX "top edge outside", 128, 111, 0xcccccc
    PIX "wall edge", 64, 64, 0xcccccc
    PIX "sky beside the wall", 63, 64, 0x336699
    PUT list, 1, -4.0, -4.0, 8.0, #64, x20
    PUT list, 0, -0.5, -0.5, 4.0, #1, x21
    SHOOT order.bmp
    PIX "near first", 128, 128, 0xcc0000
    PIX "near first, wall", 100, 128, 0xcccccc

    ; Fog: the wall is 8 away, halfway between 4 and 12
    FSET FP_FOGSTART, 4.0
    FSET FP_FOGEND, 12.0
    COUNTS 1, 0
    PUT list, 0, -4.0, -4.0, 8.0, #64, x20
    SHOOT order.bmp
    PIX "half fog", 128, 128, 0x7f99b3, 2
    FSET FP_FOGEND, 7.0
    SHOOT order.bmp
    PIX "full fog", 128, 128, 0x336699
    FSET FP_FOGSTART, 1000.0
    FSET FP_FOGEND, 2000.0

    ; Shading: ao 1 leaves 40%, no light what the light map says: 13 of 255. Screen x grows towards -X when looking at +Z.
    ADR x9, skyblock
    str x9, [x19, #FP_SKY]
    ldr q0, [x19, #FP_FOG]
    str q0, [x9, #SK_CLEAR]
    fmov s0, #0.5
    fmov s1, #1.0
    add x10, x9, #SK_FACES
    stp s0, s1, [x10]
    add x9, x9, #SK_LIGHTMAP
    MOV32 w10, 0xff0d0d0d
    str w10, [x9], #4
    mov w10, #-1
    mov w11, #255
1:  str w10, [x9], #4
    subs w11, w11, #1
    b.ne 1b
    ldr x22, [sp, #32]
    ldr x23, [sp, #40]
    ldr x24, [sp, #24]
    PUT list, 1, 0.5, -0.5, 4.0, #1, x22        ; pixels 80..111
    PUT list, 2, -1.5, -0.5, 4.0, #1, x23       ; 144..175
    PUT list, 3, -0.5, -0.5, 4.0, #1, x24       ; glass in the middle
    COUNTS 4, 0
    SHOOT order.bmp
    PIX "ao", 96, 128, 0x525252
    PIX "dark", 160, 128, 0x0a0a0a
    PIX "through the glass", 128, 128, 0xcccccc
    PIX "glass rim", 112, 128, 0x9ab3c0
    ADR x9, skyblock+SK_LIGHTMAP+15*64
    MOV32 w10, 0xff2d1e0f           ; full sky light at night: 15, 30, 45
    str w10, [x9]
    SHOOT order.bmp
    PIX "sky light at night", 60+30, 90, 0x0c1824
    ; The Nether's shades, 0.9 up: a side of water or lava has 0.8 * 0.9 in bytes, any other 0.8
    ADR x9, skyblock+SK_LIGHTMAP+15*64
    mov w10, #-1
    str w10, [x9]
    FLOAT s0, 0.9
    ADR x9, skyblock+SK_FACES
    stp s0, s0, [x9]
    ONE FACE_NORTH, T_STONE, 0xff|(MVF_FLUID<<24)
    mov x22, x0
    PUT list, 1, 0.5, -0.5, 4.0, #1, x22
    SHOOT order.bmp
    PIX "side of a fluid in the Nether", 96, 128, 0xb8b8b8
    PIX "the wall beside it", 70, 70, 0xcccccc
    fmov s1, #1.0
    fmov s0, #0.5
    ADR x9, skyblock+SK_FACES
    stp s0, s1, [x9]
    SHOOT order.bmp
    PIX "side of a fluid elsewhere", 96, 128, 0xcccccc
    str xzr, [x19, #FP_SKY]

    ; Translucent white over red: half each. Behind the red block nothing shows.
    ldr x22, [sp, #16]
    PUT list, 1, -0.5, -0.5, 4.0, #1, x21
    COUNTS 2, 2
    PUT tlist, 0, -0.5, -0.5, 6.0, #1, x22
    PUT tlist, 1, -0.5, -0.5, 3.0, #0, x22
    SHOOT order.bmp
    PIX "translucent behind", 128, 128, 0xcc0000
    PUT tlist, 1, -0.5, -0.5, 3.0, #1, x22
    SHOOT order.bmp
    PIX "translucent in front", 128, 128, 0xcc6666

    ; Clouds: the north sides of two cells, one behind the other, red and half there, 12 wide and 4 high from 10 on.
    ; The south side of the first looks away.
    ADR x9, skyblock
    str x9, [x19, #FP_SKY]
    ADR x10, clouds
    str x10, [x19, #FP_CLOUD]
    MOV32 w10, 0x4e6e6b28           ; they end 1e9 away
    str w10, [x9, #SK_CLOUDEND]
    add x9, x9, #SK_LIGHTMAP+15*64
    mov w10, #-1
    str w10, [x9]
    COUNTS 2, 0
    SHOOT order.bmp
    PIX "cloud, blended once", 60, 128, 0x99334c
    PIX "cloud above its top", 60, 101, 0x336699
    PIX "cloud beside", 49, 128, 0x336699
    PIX "cloud behind a block", 128, 128, 0xcc0000
    COUNTS 0, 2
    SHOOT order.bmp
    PIX "cloud behind water", 109, 128, 0x7f99b2
    COUNTS 0, 1
    PUT tlist, 0, -0.5, -0.5, 20.0, #1, x22
    SHOOT order.bmp
    PIX "cloud before water", 128, 128, 0xbf4c59
    COUNTS 0, 0
    ADR x9, glassy                  ; gfx.rs: see-through particles first, with depth, so no cloud covers one that is nearer
    str x9, [x19, #FP_PARTS]
    mov w9, #1
    str w9, [x19, #FP_GLASSQUADS]
    SHOOT order.bmp
    PIX "see-through particle before a cloud", 128, 128, 0x99b3cc
    PIX "the cloud beside it", 60, 128, 0x99334c
    str wzr, [x19, #FP_GLASSQUADS]
    ADR x9, skyblock
    MOV32 w10, 0x41a00000           ; they end at 20, the corners are 11.83 away
    str w10, [x9, #SK_CLOUDEND]
    COUNTS 0, 0
    SHOOT order.bmp
    PIX "cloud fades", 128, 128, 0x5d517a
    ADR x9, clouds                  ; another list
    mov w10, #1
    str w10, [x9, #CD_NQUADS]
    mov w10, #2
    str w10, [x9, #CD_GEN]
    ldr x10, [x9, #CD_QUADS]
    mov w11, #1<<4|2
    str w11, [x10]
    SHOOT order.bmp
    PIX "a new list of clouds", 60, 128, 0x336699
    ADR x9, clouds
    str wzr, [x9, #CD_NQUADS]
    SHOOT order.bmp
    PIX "no cloud", 128, 128, 0x336699
    str xzr, [x19, #FP_CLOUD]
    str xzr, [x19, #FP_SKY]

    ; Lightning adds 114, 114, 127 times 76 / 255 (hr/gfx/lightning.rs): 34, 34, 38. From both sides, and none hides another
    ADR x9, bolts
    str x9, [x19, #FP_BOLTS]
    mov w9, #1
    str w9, [x19, #FP_BOLTQUADS]
    SHOOT order.bmp
    PIX "bolt", 128, 128, 0x5588bf
    PIX "beside the bolt", 20, 128, 0x336699
    mov w9, #2
    str w9, [x19, #FP_BOLTQUADS]
    SHOOT order.bmp
    PIX "bolt before bolt", 128, 128, 0x77aae5
    COUNTS 2, 0                     ; the red block between them
    PUT list, 1, -0.5, -0.5, 5.0, #1, x21
    SHOOT order.bmp
    PIX "bolt before a block", 128, 128, 0xee2226
    COUNTS 0, 0
    mov w9, #1
    str w9, [x19, #FP_BOLTQUADS]
    FSET FP_FOGSTART, 4.0           ; the corners are 4.2426 away: a quarter of fog takes 7/16 of the light
    FSET FP_FOGEND, 4.970563
    SHOOT order.bmp
    PIX "bolt in fog", 128, 128, 0x4679ae
    FSET FP_FOGSTART, 1000.0
    FSET FP_FOGEND, 2000.0
    str wzr, [x19, #FP_BOLTQUADS]
    SHOOT order.bmp
    PIX "no bolt", 128, 128, 0x336699

    ; Beams and portals (block_entity_render.rs, entity.wgsl): one texel each, white
    mov w20, #0
70: mov w0, w20
    ADR x1, whites
    mov w2, #1
    mov w3, #1
    CKCALL _gfx_set_beam
    add w20, w20, #1
    cmp w20, #4
    b.ne 70b
    ADR x9, beamlist
    str x9, [x19, #FP_BEAMS]
    ADR x9, portallist
    str x9, [x19, #FP_PORTALS]
    mov w9, #1
    str w9, [x19, #FP_NBEAM]
    SHOOT order.bmp
    PIX "a beam's core", 128, 128, 0xff0000
    PIX "its glow alone: 32 of 255, one wall", 110, 128, 0x4d5986
    PIX "beside the beam", 94, 128, 0x336699
    PIX "above its end", 128, 80, 0x336699
    mov w9, #1
    str w9, [x19, #FP_NPORTAL]
    SHOOT order.bmp
    PIX "a portal hides the beam in it", 128, 128, 0x06191c     ; portal_color(0) of end_sky alone
    PIX "and the beam shows above it", 128, 100, 0xff0000
    str wzr, [x19, #FP_NBEAM]
    ADR x9, portallist
    mov w10, #1
    str w10, [x9, #PI_LAYERS]
    SHOOT order.bmp
    PIX "one layer of stars", 128, 128, 0x0b3239                ; the same colour once more
    ADR x9, portallist
    mov w10, #0x3b                  ; all but the north side: we look at its back from within, which is not there
    str w10, [x9, #PI_FACES]
    SHOOT order.bmp
    PIX "no inner sides", 128, 128, 0x336699
    str wzr, [x19, #FP_NPORTAL]
    COUNTS 2, 2
    PUT list, 1, -0.5, -0.5, 4.0, #1, x21
    PUT tlist, 0, -0.5, -0.5, 6.0, #1, x22

    ; Its back stays hidden: a mesh that wants both sides has both
    ADR x0, mesh
    mov w1, #FACE_SOUTH
    mov w2, #0
    mov w3, #T_WATER
    mov w4, #0xff
    mov w5, #4
    bl Lface
    bl Lupload
    PUT tlist, 1, -0.5, -0.5, 2.0, #1, x0
    SHOOT order.bmp
    PIX "translucent back face", 128, 128, 0xcc0000
    ldr x0, [x19, #FP_TDRAWS]
    ldr x0, [x0, #DR_SIZE+DR_BUF]
    CKCALL _gfx_mesh_free

    ; Entities: opaque green in front, half green flush with the red block, one hidden behind the wall
    ADR x0, ents
    str x0, [x19, #FP_ENT]
    FLOAT s0, 1.0
    FLOAT s1, 1.0
    FLOAT s2, 4.0
    FLOAT s3, 1.0
    mov w1, #T_STONE
    MOV32 w2, 0xff00ff00
    mov w3, #0xf0
    bl Lentity_quad                 ; pixels 64..95 across, 64..95 down
    FLOAT s0, -0.5
    FLOAT s1, -0.5
    MOV32 w2, 0x8000ff00
    bl Lentity_quad
    FLOAT s2, 9.0
    MOV32 w1, HL_SOLID
    MOV32 w2, 0xffff00ff
    FLOAT s0, 2.0
    bl Lentity_quad
    mov w9, #3
    str w9, [x19, #FP_ENTQUADS]
    COUNTS 2, 0
    ; Lines: a cube around the red block
    ADR x0, ents+2048
    str x0, [x19, #FP_LINES]
    FLOAT s0, -2.5
    FLOAT s1, -0.5
    FLOAT s2, 4.0
    MOV32 w1, 0xff000000
    bl Llines
    mov w9, #24
    str w9, [x19, #FP_NLINES]
    ; HUD: a 16x16 tile at 10,20, a half blue square, 8x8 font pixels
    ADR x0, hud
    str x0, [x19, #FP_HUD]
    mov w1, #10
    mov w2, #20
    mov w3, #16
    mov w4, #T_GRASS_TOP
    mov w5, #-1
    mov w6, #16
    bl Lhud_quad
    mov w1, #180
    mov w2, #180
    mov w3, #10
    MOV32 w4, HL_SOLID
    MOV32 w5, 0x80ff0000
    bl Lhud_quad
    mov w1, #40
    mov w2, #20
    mov w3, #8
    MOV32 w4, HL_FONT
    MOV32 w5, 0xff00ffff
    mov w6, #8
    bl Lhud_quad
    mov w9, #3
    str w9, [x19, #FP_HUDQUADS]
    SHOOT order.bmp
    PIX "entity", 80, 80, 0x00ff00
    PIX "overlay on a face", 128, 128, 0x668000
    PIX "entity behind the wall", 72, 124, 0xcccccc
    ; The outline's near face has its vertical edges at x = 176 and 208
    PIX "outline edge", 176, 120, 0x000000
    PIX "outline inside", 186, 120, 0xcccccc
    PIX "HUD blend", 185, 185, 0x6666e6
    PIX "HUD blend edge", 189, 189, 0x6666e6
    PIX "HUD blend outside", 190, 189, 0xcccccc
    PIX "font on", 40, 20, 0xffff00
    PIX "font off", 41, 20, 0x336699
    PIX "font on, next row", 41, 21, 0xffff00
    ; The tile must come out texel for texel
    mov w20, #0
3:  and w21, w20, #15
    lsr w22, w20, #4
    add w0, w21, #10
    add w1, w22, #20
    lsl w2, w21, #20                ; red = 16x
    orr w2, w2, w22, lsl #12        ; green = 16y
    orr w2, w2, #0x80
    mov w3, #0
    bl Lpixel_is
    CHECK "HUD tile", x20
    add w20, w20, #1
    cmp w20, #256
    b.lo 3b

    ; Pixel to pixel in a non-square size too
    mov w0, #333
    mov w1, #211
    CKCALL _gfx_resize
    SHOOT order.bmp
    PIX "HUD after resize", 10, 20, 0x000080, 0
    PIX "HUD after resize, last texel", 25, 35, 0xf0f080, 0
    PIX "HUD after resize, outside", 26, 35, 0x336699, 0

    ; Meshes may go while a frame still uses them
    mov x0, x19
    CKCALL _gfx_frame
    mov x20, sp
    mov w21, #7
4:  ldr x0, [x20], #8
    CKCALL _gfx_mesh_free
    subs w21, w21, #1
    b.ne 4b

    ; ---- 2: a scene to look at, 960x600
    mov w0, #960
    mov w1, #600
    CKCALL _gfx_resize
    bl Llandscape
    bl Lupload
    mov x20, x0
    mov w21, w1
    bl Lpool
    bl Lupload
    mov x22, x0
    mov w23, w1
    ; 9x9 sections around the camera, which stands at 8, 7, -2 of the middle one
    ADR x10, list
    ADR x11, tlist
    mov w12, #0
5:  mov w13, #9
    udiv w14, w12, w13
    msub w15, w14, w13, w12
    sub w14, w14, #4
    sub w15, w15, #4
    lsl w14, w14, #4
    lsl w15, w15, #4
    sub w14, w14, #8
    add w15, w15, #2
    scvtf s0, w14
    scvtf s2, w15
    fmov s1, #-7.0
    stp s0, s1, [x10]
    str s2, [x10, #8]
    str w21, [x10, #DR_QUADS]
    str x20, [x10, #DR_BUF]
    add x10, x10, #DR_SIZE
    ; Water only in the middle row, far to near
    sub w14, w12, #36
    cmp w14, #9
    b.hs 6f
    mov w9, #8
    sub w14, w9, w14
    add x14, x11, x14, lsl #5
    stp s0, s1, [x14]
    str s2, [x14, #8]
    str w23, [x14, #DR_QUADS]
    str x22, [x14, #DR_BUF]
6:  add w12, w12, #1
    cmp w12, #81
    b.lo 5b
    COUNTS 81, 9
    ; A sprite standing on the ground, an outline around the wooden block at 1,5,12
    ADR x0, ents
    FLOAT s0, 1.0
    FLOAT s1, -3.0
    FLOAT s2, 9.0
    FLOAT s3, 1.5
    mov w1, #T_OAK_PLANKS
    MOV32 w2, 0xffa0a0ff
    mov w3, #0xf0
    bl Lentity_quad
    mov w9, #1
    str w9, [x19, #FP_ENTQUADS]
    ADR x0, ents+2048
    FLOAT s0, -7.0
    FLOAT s1, -2.0
    FLOAT s2, 14.0
    MOV32 w1, 0xc0000000
    bl Llines
    ; HUD: nine slots at the bottom
    ADR x0, hud
    mov w20, #0
7:  mov w9, #44
    mov w10, #282
    madd w24, w20, w9, w10
    mov w1, w24
    mov w2, #550
    mov w3, #40
    MOV32 w4, HL_SOLID
    MOV32 w5, 0x80000000
    mov w6, #16
    bl Lhud_quad
    add w1, w24, #4
    mov w2, #554
    mov w3, #32
    mov w4, w20
    mov w5, #-1
    mov w6, #16
    bl Lhud_quad
    add w20, w20, #1
    cmp w20, #9
    b.lo 7b
    mov w9, #18
    str w9, [x19, #FP_HUDQUADS]
    ; Far from the origin
    MOV64 x9, 0x415e848000000000    ; 8000000.0
    str x9, [x19, #FP_CAMX]
    str x9, [x19, #FP_CAMZ]
    MOV64 x9, 0x4051c00000000000    ; 71.0
    str x9, [x19, #FP_CAMY]
    VEC FP_FOG, 0.75, 0.85, 1.0
    VEC FP_SKYTOP, 0.47, 0.65, 1.0
    VEC FP_SUNDIR, 0.35, 0.45, 0.82
    FSET FP_FOGSTART, 45.0
    FSET FP_FOGEND, 64.0
    FSET FP_TIME, 3.0
    FLOAT s0, 1.2217305
    FLOAT s1, 1.6
    FLOAT s2, 3.0
    fmov s3, wzr
    bl Lcamera
    SHOOT day.bmp
    ; Night, with the moon in view
    VEC FP_FOG, 0.03, 0.04, 0.08
    VEC FP_SKYTOP, 0.01, 0.01, 0.03
    VEC FP_SUNDIR, -0.35, -0.45, -0.82
    FSET FP_DAY, 0.15
    SHOOT night.bmp
    FSET FP_DAY, 1.0
    SHOOT water.bmp
    ; The horizon and far ground are the same blue
    mov w0, #480
    mov w1, #20
    bl Lpixel
    and w20, w0, #0xffffff
    mov w0, #10
    mov w1, #300
    mov w2, w20
    mov w3, #1
    bl Lpixel_is
    CHECK "fog at the horizon", #0
    mov x0, x22
    bl _gfx_mesh_free

    ; ---- 3: 2000 draws of 2000 meshes at 1920x1080, 600 frames, one mesh replaced per frame
    mov w0, #1920
    mov w1, #1080
    CKCALL _gfx_resize
    COUNTS 2000, 0
    bl Llandscape
    ADR x9, mesh
    sub x21, x0, x9
    lsr x21, x21, #6                ; quads
    ADR x20, list
    mov w22, #0
8:  ADR x0, mesh
    mov w1, w21
    bl _gfx_mesh_upload
    str x0, [x20, #DR_BUF]
    str w21, [x20, #DR_QUADS]
    mov w9, #45
    udiv w10, w22, w9
    msub w11, w10, w9, w22
    sub w10, w10, #22
    sub w11, w11, #22
    lsl w10, w10, #4
    lsl w11, w11, #4
    scvtf s0, w10
    scvtf s2, w11
    fmov s1, #-9.0
    stp s0, s1, [x20]
    str s2, [x20, #8]
    add x20, x20, #DR_SIZE
    add w22, w22, #1
    cmp w22, #2000
    b.lo 8b
    FSET FP_FOGSTART, 200.0
    FSET FP_FOGEND, 350.0
    fmov d8, xzr                    ; GPU ms
    mov x23, #0                     ; ns inside _gfx_frame, minus waiting: smallest seen
    mov x24, #-1
    mov w22, #0
9:  cmp w22, #60
    b.ne 10f
    bl Lfootprint
    mov x25, x0
    bl _rt_time_ns
    mov x26, x0
10: ADR x20, list
    and w9, w22, #1023
    add x20, x20, x9, lsl #5
    ldr x0, [x20, #DR_BUF]
    bl _gfx_mesh_free
    ADR x0, mesh
    mov w1, w21
    bl _gfx_mesh_upload
    str x0, [x20, #DR_BUF]
    ; Let the GPU finish now and then, so the smallest time is encoding alone
    and w9, w22, #15
    cbnz w9, 11f
    MOV32 w0, 60000
    bl _usleep
11: bl _rt_time_ns
    mov x20, x0
    mov x0, x19
    bl _gfx_frame
    bl _rt_time_ns
    sub x0, x0, x20
    cmp x0, x24
    csel x24, x0, x24, lo
    adrp x9, _gfx_gpu_ms@PAGE
    ldr d0, [x9, _gfx_gpu_ms@PAGEOFF]
    fadd d8, d8, d0
    add w22, w22, #1
    cmp w22, #600
    b.lo 9b
    bl _rt_time_ns
    sub x26, x0, x26
    bl Lfootprint
    sub x27, x0, x25                ; growth over 540 frames
    scvtf d0, x24
    MOV32 w9, 1000000
    scvtf d9, w9
    fdiv d0, d0, d9
    mov w9, #600
    scvtf d1, w9
    fdiv d1, d8, d1
    scvtf d2, x26
    fdiv d2, d2, d9
    mov w9, #540
    scvtf d3, w9
    fdiv d2, d2, d3
    sub sp, sp, #48
    stp d0, d1, [sp]
    str d2, [sp, #16]
    asr x9, x25, #10
    asr x10, x27, #10
    stp x9, x10, [sp, #24]
    CSTR x0, "2000 draws: encode %.3f ms, gpu %.3f ms, frame %.3f ms, footprint %ld KB, growth %ld KB\n"
    bl _printf
    add sp, sp, #48
    mov x9, #0x400000
    cmp x27, x9
    cset x0, lt
    CHECK "memory stays flat", x27
    CSTR x0, "build/t_gfx/many.bmp"
    bl Lshoot

    ; ---- 4: the window's path, on a layer that no window shows. Such a layer may run out of
    ; drawables, then a frame is skipped after a second.
    CLS x0, CAMetalLayer
    MSG "new"
    mov x20, x0
    mov w1, #320
    mov w2, #200
    CKCALL _gfx_init
    cmp w0, #0
    cset x0, eq
    CHECK "init with a layer", #0
    COUNTS 100, 0
    mov w22, #0
    mov w23, #0                     ; frames drawn
12: cmp w22, #2
    b.ne 13f
    mov x0, x20                     ; the window changes the size before we hear of it
    mov x9, #400
    scvtf d0, x9
    scvtf d1, x9
    MSG "setDrawableSize:"
13: mov x0, x19
    CKCALL _gfx_frame
    cmp w0, #0
    cinc w23, w23, eq
    add w22, w22, #1
    cmp w22, #6
    b.lo 12b
    cmp w23, #3
    cset x0, hs
    CHECK "frames on a layer", x23
    CSTR x0, "build/t_gfx/none.bmp"
    CKCALL _gfx_capture
    cmn w0, #1
    cset x0, eq
    CHECK "no capture from a layer", #0
    CSTR x0, "gfx"
    bl _t_done
    LEAVE
