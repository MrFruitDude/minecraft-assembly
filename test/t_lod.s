; lod.s without the game: plan, workers and store with stand-ins for the streamer, the models and the renderer. Every place in
; reach is under exactly one tile, at 64, 256 and 1,000 chunks, after a flight and after a change of the seed. Needs a Metal
; device for the buffers, draws nothing.
;   tools/t.sh lod lodgen surface climate vterrain density carver noise rng jmath pack json
.include "test.inc"
.include "parity.inc"
.include "worldgen.inc"
.set GRID, 2048         ; chunks on a side of the map
.comm _gfx_far_fn, 8, 3
.zerofill __DATA,__bss,packet,FP_SIZE,4
.zerofill __DATA,__bss,level,65536,4
.zerofill __DATA,__bss,list,16*16384,4
.zerofill __DATA,__bss,map,GRID*GRID,4          ; u8 tiles over a chunk
.zerofill __DATA,__bss,colours,8192,4
.zerofill __DATA,__bss,counts,32,4
.text
; the stand-ins
FN _stream_meshed                               ; 9 x 9 chunks around the camera
    mov w9, #0
1:  sub w10, w9, #28
    cmp w10, #9
    MOV64 x11, 0x1ff0000000
    csel x11, x11, xzr, lo
    str x11, [x0, w9, uxtw #3]
    add w9, w9, #1
    cmp w9, #64
    b.ne 1b
    ret
FN _model_quads
    mov x0, #0
    ret
FN _model_particle
    mov w0, #0
    ret
FN _model_tile_find
    mov w0, #0
    ret
FN _model_tile_side
    mov w0, #16
    ret
FN _model_tile_draw
    MOV32 w9, 0xff808080
    mov w10, #256
1:  str w9, [x1], #4
    subs w10, w10, #1
    b.ne 1b
    ret
FN _bc_colours
    ADR x0, colours
    ret

FN _main
    ENTER 32
    CSTR x0, "MCASM_LOD_LOG"
    CSTR x1, "1"
    mov w2, #1
    bl _setenv
    CSTR x0, "MCASM_LOD_WAIT"
    CSTR x1, "1"
    mov w2, #1
    bl _setenv
    CSTR x0, "MCASM_LOD"
    bl _unsetenv
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP all: no data pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  bl _jm_init
    ; off: nothing happens
    mov x19, #1234
    movi d8, #0
    movi d9, #0
    mov w20, #0
    bl Tframe
    GOT x9, _gfx_far_fn
    ldr x9, [x9]
    cmp x9, #0
    cset w0, eq
    CHECK "off draws nothing", xzr
    ADR x22, cases
2:  ldr w20, [x22]
    cbz w20, 3f
    ldp w9, w10, [x22, #4]
    ldr w19, [x22, #12]
    scvtf d8, w9
    scvtf d9, w10
    mov w0, w20
    CKCALL _lod_set
    bl Tframe
    bl Tcover
    mov w23, #5                     ; the renderer's frames, without an encoder: pages in quarantine come back
21: mov x0, #0
    ADR x1, packet
    CKCALL _lod_draw
    subs w23, w23, #1
    b.ne 21b
    add x22, x22, #16
    b 2b
3:  CKCALL _lod_stop
    CSTR x0, "lod"
    bl _t_done
    LEAVE
.section __TEXT,__const
.p2align 2
cases:                                          ; chunks, camera x and z, seed
    .long 64, 8, 8, 1234
    .long 64, 900, -700, 1234
    .long 256, 900, -700, 1234
    .long 256, -3000, 5000, 77
    .long 1000, -3000, 5000, 77
    .long 0
.text

; a frame at d8, 80, d9 in the world of seed x19
Tframe:
    ENTER
    ADR x0, packet
    mov w9, #80
    scvtf d0, w9
    str d8, [x0, #FP_CAMX]
    str d0, [x0, #FP_CAMY]
    str d9, [x0, #FP_CAMZ]
    ADR x1, level
    mov x2, x19
    mov w3, #0
    CKCALL _lod_frame
    LEAVE

; w20 = chunks: counts the tiles over each chunk
Tcover:
    ENTER
    ADR x0, map
    MOV32 x1, GRID*GRID
    bl _bzero
    ADR x0, list
    mov w1, #16384
    CKCALL _lod_drawn
    mov w21, w0
    mov w19, w0
    fcvtms w23, d8
    fcvtms w24, d9
    asr w23, w23, #4
    asr w24, w24, #4                ; the camera's chunk is the middle of the map
    ADR x22, list
    ADR x25, map
    mov w26, #1
    cbz w21, 5f
1:  ldp w9, w10, [x22], #8
    ldp w11, w12, [x22], #8
    asr w9, w9, #4
    asr w10, w10, #4
    lsr w11, w11, #4
    sub w9, w9, w23
    sub w10, w10, w24
    add w9, w9, #GRID/2
    add w10, w10, #GRID/2
    mov w13, #0
2:  add w14, w10, w13
    cmp w14, #GRID
    b.hs 4f
    mov w15, #0
3:  add w16, w9, w15
    cmp w16, #GRID
    b.hs 31f
    add w16, w16, w14, lsl #11
    ldrb w17, [x25, w16, uxtw]
    add w17, w17, #1
    strb w17, [x25, w16, uxtw]
31: add w15, w15, #1
    cmp w15, w11
    b.lo 3b
4:  add w13, w13, #1
    cmp w13, w11
    b.lo 2b
    subs w21, w21, #1
    b.ne 1b
5:  ; one everywhere in reach but near the full chunks, never two
    mov w27, #0                     ; wrong places
    sub w28, w20, #2
    mul w28, w28, w28
    mov w9, #0
6:  mov w10, #0
7:  add w11, w10, w9, lsl #11
    ldrb w12, [x25, w11, uxtw]
    sub w13, w10, #GRID/2
    sub w14, w9, #GRID/2
    cmp w12, #1
    b.hi 8f
    b.eq 9f
    add w15, w13, #4                ; none: under the full chunks or out of reach?
    add w16, w14, #4
    cmp w15, #9
    ccmp w16, #9, #2, lo
    b.lo 9f
    mul w15, w13, w13
    madd w15, w14, w14, w15
    cmp w15, w28
    b.hs 9f
8:  add w27, w27, #1
9:  add w10, w10, #1
    cmp w10, #GRID
    b.ne 7b
    add w9, w9, #1
    cmp w9, #GRID
    b.ne 6b
    cmp w27, #0
    cset w0, eq
    CHECK "places without one tile", x27
    ; the pages in use are at least what the drawn tiles need, and fit
    ADR x0, counts
    CKCALL _lod_stats
    ADR x9, counts
    ldp w9, w10, [x9, #8]
    mov x27, x9
    ADR x11, list
    mov w12, #0
    cbz w19, 11f
10: ldr w13, [x11, #12]
    add w13, w13, #63
    add w12, w12, w13, lsr #6
    add x11, x11, #16
    subs w19, w19, #1
    b.ne 10b
11: cmp w9, w12
    ccmp w9, w10, #2, hs
    cset w0, ls
    CHECK "pages in use", x27
    LEAVE
