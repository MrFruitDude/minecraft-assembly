; Biome colours on nine chunks of mixed biomes: every plane against _bc_tint, which adds up block by block, and a
; file with planes and camera colours for test/biomecol_check.py, which has the noise, the blend and the weights
; of its own. Needs build/pack/26.4.1.pack.
;   TN=biomecol sh tools/t.sh biomecol density noise rng model assets font mesher blocks pack nbt level world light jmath jobs json gfx save
;   python3 test/biomecol_check.py
.include "test.inc"
.include "parity.inc"

.set CX, -3                     ; the middle chunk
.set CZ, 5
.zerofill __DATA,__bss,NB,72,3
.zerofill __DATA,__bss,plane,1024,4
.zerofill __DATA,__bss,outf,8,3
.zerofill __DATA,__bss,cam,48,4
.zerofill __DATA,__bss,times,8*1001,3
.zerofill __DATA,__bss,lcg,8,3
.section __TEXT,__const
.p2align 3
eyes:   .double -41.3, 70.2, 88.9,  -48.0, 64.0, 80.0,  -33.99, 12.5, 95.5,  -2000.5, 70.0, 3.0
.text

; rnd(w0 n) -> w0 0..n-1. Keeps all but x9-x11
rnd:
    ADR x9, lcg
    ldr x10, [x9]
    MOV64 x11, 0x5851f42d4c957f2d
    mul x10, x10, x11
    add x10, x10, #1033
    str x10, [x9]
    lsr x10, x10, #40
    udiv w11, w10, w0
    msub w0, w11, w0, w10
    ret

; write(x0 data, x1 bytes)
write:
    mov x2, x1
    mov x1, #1
    ADR x3, outf
    ldr x3, [x3]
    b _fwrite

; fill(w0 kinds): a biome for each 4x4 columns. 1: only plains. 2: plains and swamp. Else that many
fill:
    ENTER
    mov w19, w0
    mov w20, #0
1:  ADR x9, NB
    ldr x21, [x9, w20, uxtw #3]
    add x21, x21, #CH_BIOME
    mov w22, #0
2:  mov w0, #BIOME_PLAINS
    cmp w19, #1
    b.eq 3f
    mov w0, w19
    bl rnd
    cmp w19, #2
    b.ne 3f
    cmp w0, #0
    mov w9, #BIOME_SWAMP
    mov w10, #BIOME_PLAINS
    csel w0, w9, w10, ne
3:  mov w23, #0
4:  and w9, w22, #3                 ; cell x, z
    lsr w10, w22, #2
    and w11, w23, #3
    lsr w12, w23, #2
    add w9, w11, w9, lsl #2
    add w10, w12, w10, lsl #2
    add w9, w9, w10, lsl #4
    strb w0, [x21, w9, uxtw]
    add w23, w23, #1
    cmp w23, #16
    b.ne 4b
    add w22, w22, #1
    cmp w22, #16
    b.ne 2b
    add w20, w20, #1
    cmp w20, #9
    b.ne 1b
    LEAVE

; planes(w0 radius): the four planes against _bc_tint -> blocks that differ. Writes them to the file
planes:
    ENTER
    mov w19, w0
    bl _bc_set_blend
    mov w20, #0
    mov w25, #0
1:  ADR x0, NB
    mov w1, w20
    ADR x2, plane
    mov w3, #64
    CKCALL _bc_plane
    ADR x0, plane
    mov x1, #1024
    bl write
    mov w21, #0
2:  and w0, w21, #15
    add w0, w0, #CX*16
    mov w1, #64
    lsr w2, w21, #4
    add w2, w2, #CZ*16
    cmp w20, #3
    add w3, w20, #1
    mov w9, #TINT_DRYFOLIAGE
    csel w3, w9, w3, eq
    CKCALL _bc_tint
    ADR x9, plane
    ldr w9, [x9, w21, uxtw #2]
    rev w9, w9
    ror w9, w9, #8                  ; 255, red, green, blue
    orr w0, w0, #0xff000000
    cmp w0, w9
    cinc w25, w25, ne
    add w21, w21, #1
    cmp w21, #256
    b.ne 2b
    add w20, w20, #1
    cmp w20, #4
    b.ne 1b
    mov w0, w25
    LEAVE

; speed(cstr name, w1 plane): median of 1001 planes
speed:
    ENTER 32
    mov x23, x0
    mov w24, w1
    ADR x20, times
    mov w21, #1001
1:  bl _rt_time_ns
    mov x22, x0
    mov w19, #10
2:  ADR x0, NB
    mov w1, w24
    ADR x2, plane
    mov w3, #64
    bl _bc_plane
    subs w19, w19, #1
    b.ne 2b
    bl _rt_time_ns
    sub x0, x0, x22
    str x0, [x20], #8
    subs w21, w21, #1
    b.ne 1b
    ADR x0, times
    mov x1, #1001
    mov x2, #8
    ADR x3, compare
    bl _qsort
    ADR x9, times
    ldr x9, [x9, #500*8]
    mov x10, #10
    udiv x9, x9, x10
    stp x23, x9, [sp]
    CSTR x0, "%s: median %ld ns a plane\n"
    bl _printf
    LEAVE
compare:
    ldr x0, [x0]
    ldr x1, [x1]
    cmp x0, x1
    cset w0, hi
    csinv w0, w0, wzr, hs
    ret

FN _main
    ENTER 32
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP: no build/pack/26.4.1.pack"
    bl _puts
    mov w0, #0
    LEAVE
1:  bl _rt_time_ns
    mov x19, x0
    CKCALL _bc_init
    mov w20, w0
    bl _rt_time_ns
    sub x9, x0, x19
    str x9, [sp]
    CSTR x0, "_bc_init: %ld ns\n"
    bl _printf
    cmp w20, #0
    cset x0, eq
    CHECK "init", x20
    ADR x9, lcg
    mov x10, #77
    str x10, [x9]
    ; Nine chunks in the world
    mov w20, #0
2:  mov w9, #3
    udiv w1, w20, w9
    msub w0, w1, w9, w20
    add w0, w0, #CX-1
    add w1, w1, #CZ-1
    bl _chunk_new
    ADR x9, NB
    str x0, [x9, w20, uxtw #3]
    bl _world_insert
    add w20, w20, #1
    cmp w20, #9
    b.ne 2b
    CSTR x0, "build/t_biomecol/out.bin"
    CSTR x1, "wb"
    bl _fopen
    ADR x9, outf
    str x0, [x9]

    ; Fixed tints as the baker has them, and Horizon's plains
.irp c, 1, 2, 3
    mov w0, #\c
    mov w1, #0
    mov w2, #0
    mov w3, #TINT_SPRUCE
    CKCALL _bc_tint
.endr
    MOV32 w9, 0x619961
    cmp w0, w9
    cset x0, eq
    CHECK "spruce", x0

    ; 0 kinds = all of ours and the pack's: 75
.irp kinds, 1, 2, 10, 75
    mov w0, #\kinds
    bl fill
    mov w20, #0
3:  ADR x9, NB
    ldr x0, [x9, w20, uxtw #3]
    add x0, x0, #CH_BIOME
    mov x1, #256
    bl write
    add w20, w20, #1
    cmp w20, #9
    b.ne 3b
    mov w20, #0
4:  mov w0, w20
    bl planes
    mov w21, w0
    cmp w0, #0
    cset x0, eq
    CHECK "planes, \kinds kinds of biome", x21
    add w20, w20, #1
    cmp w20, #8
    b.ne 4b
    ; The camera at four places, the last without chunks; 0, 50 and more ticks in water
    mov w20, #0
5:  ADR x0, eyes
    mov w9, #24
    umaddl x0, w20, w9, x0
    ADR x1, cam
    CKCALL _bc_camera
    ADR x0, cam
    mov x1, #48
    bl write
    mov w22, #50
6:  mov w0, #1
    mov w1, #0
    CKCALL _bc_tick
    subs w22, w22, #1
    b.ne 6b
    add w20, w20, #1
    cmp w20, #4
    b.ne 5b
    mov w22, #20                    ; and out again
7:  mov w0, #0
    mov w1, #0
    bl _bc_tick
    subs w22, w22, #1
    b.ne 7b
.endr
    ; All the way: 600 ticks
    mov w22, #61
8:  mov w0, #1
    mov w1, #1
    bl _bc_tick
    subs w22, w22, #1
    b.ne 8b
    ADR x0, eyes
    ADR x1, cam
    bl _bc_camera
    ADR x0, cam
    mov x1, #48
    bl write
    ADR x9, outf
    ldr x0, [x9]
    bl _fclose

    mov w0, #9
    bl _bc_set_blend
    mov w0, #7
    CKCALL _bc_set_blend
    mov w20, w0
    cmp w0, #0
    cset x0, eq
    CHECK "a radius over 7 is 7", x20
    mov w0, #2
    CKCALL _bc_set_blend
    mov w20, w0
    cmp w0, #1
    cset x0, eq
    CHECK "a new radius is told", x20

.macro SPEED text, kinds, plane
    mov w0, #\kinds
    bl fill
    CSTR x0, "\text"
    mov w1, #\plane
    bl speed
.endm
    SPEED "one biome", 1, 0
    SPEED "ten biomes, foliage", 10, 1
    SPEED "half swamp, grass", 2, 0
    mov w0, #7
    bl _bc_set_blend
    SPEED "ten biomes, radius 7", 10, 1
    CSTR x0, "biomecol"
    bl _t_done
    LEAVE
