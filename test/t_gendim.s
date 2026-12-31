; Finished chunks of any dimension from the game's generator (worldgen.s: _gen_init_dim, _gen_chunk, _gen_biomes) against the
; same chunks put together here: terrain of a wide area, then every chunk decorated in the order _gen_order says. Checks the
; place of the dimension in a chunk that always starts at y -64, and air above and below.
;   build/t_feat/t_gendim DIM SEED CX CZ [DIM SEED CX CZ ...]       building: sh test/t_feat.sh t_gendim
;   With structures: X="structure jigsaw pieces" sh test/t_feat.sh t_gendim
.include "test.inc"
.include "parity.inc"
.include "worldgen.inc"
.include "feature.inc"
.set R, 3                           ; view distance
.set SIDE, 17                       ; of the terrain, around the centre
.zerofill __DATA,__bss,chunks,72,3
.zerofill __DATA,__bss,protos,SIDE*SIDE*8,3
.zerofill __DATA,__bss,ord,8*4096,3
.zerofill __DATA,__bss,biomes,196608,4
.zerofill __DATA,__bss,tab,72,3
.zerofill __DATA,__bss,_sb_dummy,8,3
.include "dims.inc"
; proto(w0 x, w1 z, w21 cx, w22 cz) -> x9 address of its PC*
Lat:
    sub w9, w0, w21
    add w9, w9, #SIDE/2
    sub w10, w1, w22
    add w10, w10, #SIDE/2
    cmp w9, #SIDE
    ccmp w10, #SIDE, #2, lo
    b.hs 1f
    mov w11, #SIDE
    madd w9, w10, w11, w9
    ADR x10, protos
    add x9, x10, x9, lsl #3
    ret
1:  CSTR x0, "t_gendim: the order leaves the terrain"
    b _rt_panic
.set M_ARG, 16
.set M_SEED, 24
.set M_DW, 32
.set M_BAD, 40
.set M_SOLID, 44
.set M_NS, 48
.set M_N, 56
.set M_OUTSIDE, 60
FN _main
    ENTER 96
    add x9, x1, #8
    str x9, [sp, #M_ARG]
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
Lnext:
.irp q, 20, 19, 21, 22              ; dim, seed, cx, cz
    ldr x9, [sp, #M_ARG]
    ldr x0, [x9], #8
    str x9, [sp, #M_ARG]
    cbz x0, Lend
    mov x1, #0
    mov w2, #10
    bl _strtoll
    mov x\q, x0
.endr
    str x19, [sp, #M_SEED]
    ; the game's way
    mov w0, w20
    bl _dim_as                      ; what _gen_chunk and _gen_biomes go by
    mov x0, x19
    mov w1, w20
    CKCALL _gen_init_dim
    cmp w0, #1
    cset w0, eq
    CHECK "there is a generator", x20
    mov x0, x19
    mov w1, #3
    CKCALL _gen_init_dim
    cmp w0, #0
    cset w0, eq
    CHECK "none for a fourth dimension", x20
    mov w0, w20
    CKCALL _gen_has
    mov w23, w0
    mov w0, #3
    CKCALL _gen_has
    cmp w23, #1
    ccmp w0, #0, #0, eq
    cset w0, eq
    CHECK "_gen_has says the same", x20
    mov w0, w21
    mov w1, w22
    mov w2, #R
    bl _gen_center
    mov w0, #8
    bl _clock_gettime_nsec_np
    mov x25, x0
    mov w23, #0
1:  mov w9, #3
    udiv w10, w23, w9
    msub w11, w10, w9, w23
    add w0, w21, w11
    sub w0, w0, #1
    add w1, w22, w10
    sub w1, w1, #1
    bl _chunk_new
    ADR x9, chunks
    str x0, [x9, w23, uxtw #3]
    mov x24, x0
    mov w10, #1                     ; as a damaged save may leave them
    add x9, x24, #CH_BLOCKS
    strh w10, [x9, #10]
    MOV32 x11, 384*512 - 2
    strh w10, [x9, x11]
    CKCALL _gen_chunk
    CHECK "made", x23
    add w23, w23, #1
    cmp w23, #9
    b.ne 1b
    mov w0, #8
    bl _clock_gettime_nsec_np
    sub x25, x0, x25
    str x25, [sp, #M_NS]
    ADR x0, biomes
    mov w1, #255
    MOV32 x2, 196608
    bl _memset
    mov w0, w21
    mov w1, w22
    ADR x2, biomes
    CKCALL _gen_biomes
    CHECK "biomes made", x20
    mov w0, w21
    mov w1, w22
    mov w2, #R
    ADR x3, ord
    bl _gen_order
    str w0, [sp, #M_N]
    bl _gen_free
    ; by hand
    bl _wa_open
    mov x0, x19
    mov w1, w20
    mov x2, #0
    mov x3, #0
    bl _wg_make
    mov x19, x0
    bl _tpl_make
    mov x0, x19
    GOT x16, _sg_make
    blr x16
    mov x0, x19
    bl _dc_make
    mov x0, x19
    bl _wt_new
    bl _dc_new
    str x0, [sp, #M_DW]
    sub w23, w22, #SIDE/2
2:  sub w24, w21, #SIDE/2
3:  mov w0, w24
    mov w1, w23
    bl Lat
    ldr x0, [x9]
    cbnz x0, 4f
    mov x25, x9
    mov x0, #1
    MOV32 x1, PC_SIZE
    bl _calloc
    str x0, [x25]
4:  ldr x1, [sp, #M_DW]
    mov w2, w24
    mov w3, w23
    bl Lproto
    add w24, w24, #1
    add w9, w21, #SIDE/2
    cmp w24, w9
    b.le 3b
    add w23, w23, #1
    add w9, w22, #SIDE/2
    cmp w23, w9
    b.le 2b
    ADR x25, ord
    ldr w26, [sp, #M_N]
5:  mov w23, #0
6:  mov w9, #3
    udiv w10, w23, w9
    msub w11, w10, w9, w23
    ldp w0, w1, [x25]
    add w0, w0, w11
    sub w0, w0, #1
    add w1, w1, w10
    sub w1, w1, #1
    bl Lat
    ldr x9, [x9]
    ADR x10, tab
    str x9, [x10, w23, uxtw #3]
    add w23, w23, #1
    cmp w23, #9
    b.ne 6b
    ldr x0, [sp, #M_DW]
    ldp w1, w2, [x25], #8
    ADR x3, tab
    bl _dc_chunk
    subs w26, w26, #1
    b.ne 5b
    ; compare
    str xzr, [sp, #M_BAD]
    str wzr, [sp, #M_OUTSIDE]
    mov w23, #0
7:  mov w9, #3
    udiv w10, w23, w9
    msub w11, w10, w9, w23
    add w0, w21, w11
    sub w0, w0, #1
    add w1, w22, w10
    sub w1, w1, #1
    bl Lat
    ldr x24, [x9]
    ADR x9, chunks
    ldr x25, [x9, w23, uxtw #3]
    ldp w10, w11, [x24, #PC_MINY]
    mov w12, #-64                   ; y
    add x13, x25, #CH_BLOCKS
    add x14, x24, #PC_BLOCKS
    add w11, w10, w11
    ldp w15, w16, [sp, #M_BAD]
    ldr w17, [sp, #M_OUTSIDE]
8:  mov w9, #256
81: ldrh w0, [x13], #2
    cmp w12, w10
    ccmp w12, w11, #0, ge
    b.ge 82f
    ldrh w1, [x14], #2
    cmp w0, w1
    cinc w15, w15, ne
    cmp w0, #0
    cinc w16, w16, ne
    b 83f
82: cmp w0, #0
    cinc w17, w17, ne
83: subs w9, w9, #1
    b.ne 81b
    add w12, w12, #1
    cmp w12, #320
    b.ne 8b
    stp w15, w16, [sp, #M_BAD]
    str w17, [sp, #M_OUTSIDE]
    mov x0, x25
    bl _chunk_free
    add w23, w23, #1
    cmp w23, #9
    b.ne 7b
    ldr w9, [sp, #M_BAD]
    cmp w9, #0
    cset w0, eq
    CHECK "blocks", x20
    ldr w9, [sp, #M_OUTSIDE]
    cmp w9, #0
    cset w0, eq
    CHECK "air outside", x20
    ; the biomes of the middle
    mov w0, w21
    mov w1, w22
    bl Lat
    ldr x24, [x9]
    ldr w26, [x24, #PC_MINY]
    mov x0, x24
    ldr x1, [sp, #M_DW]
    mov w2, w21
    mov w3, w22
    bl Lproto
    ldr w27, [x24, #PC_HEIGHT]
    add w27, w27, w26
    ldr x25, [sp, #M_DW]
    ldr x25, [x25, #DW_WT]
    mov w23, #-64
    ADR x28, biomes
    mov w24, #0                     ; wrong
9:  mov w20, #0
91: ldrh w19, [x28], #2
    mov w0, #0xffff
    cmp w23, w26
    ccmp w23, w27, #0, ge
    b.ge 92f
    mov x0, x25
    and w1, w20, #15
    add w1, w1, w21, lsl #4
    mov w2, w23
    lsr w3, w20, #4
    add w3, w3, w22, lsl #4
    bl _cl_at
92: cmp w0, w19
    cinc w24, w24, ne
    add w20, w20, #1
    cmp w20, #256
    b.ne 91b
    add w23, w23, #1
    cmp w23, #320
    b.ne 9b
    cmp w24, #0
    cset w0, eq
    CHECK "biomes", x24
    ldp w9, w10, [sp, #M_BAD]
    ldr x11, [sp, #M_NS]
    ldr w12, [sp, #M_N]
    ldr x13, [sp, #M_SEED]
    sub sp, sp, #64
    stp x13, x21, [sp]
    stp x22, x10, [sp, #16]
    stp x9, x24, [sp, #32]
    stp x12, x11, [sp, #48]
    CSTR x0, "seed %ld, chunk %d %d: 9 chunks, %d blocks not air, %d unequal, %d biomes unequal; %d decorations, %ld ns\n"
    bl _printf
    add sp, sp, #64
    bl _wa_close
    b Lnext
Lend:
    CSTR x0, "gendim"
    bl _t_done
    LEAVE
