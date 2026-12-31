; worldgen.s: the decoration order against a reference, whole chunks through _gen_chunk against the oracle, the
; store against a serial run with a decorator whose result depends on the order, and time and memory.
;   python3 build/t_worldgen/order.py     once, for the reference order
;   TN=worldgen tools/t.sh worldgen carver surface climate vterrain density rng noise jmath pack json world blocks nbt
.include "test.inc"
.include "parity.inc"
.include "worldgen.inc"
.set R, 4                           ; radius of the store's test
.set SIDE, 2*(R+4)+1                ; chunks with terrain
.set OUT, 2*(R+2)+1                 ; finished ones, corners aside
.zerofill __DATA,__bss,pairs,8*4096,4
.zerofill __DATA,__bss,wg_map,65536*4,4
.zerofill __DATA,__bss,sums,16,3
.zerofill __DATA,__bss,fake,8,3     ; the test's decorator is on
.zerofill __DATA,__bss,calls,8,3
.zerofill __DATA,__bss,base,8,3     ; u16* terrain of SIDE*SIDE chunks
.zerofill __DATA,__bss,result,OUT*OUT*8,3
.zerofill __DATA,__bss,todo,8,3
.zerofill __DATA,__bss,tids,16*8,3
.zerofill __DATA,__bss,usage,256,3
.zerofill __DATA,__bss,stats,32,3
.set FX0, 96
.set FZ0, 96
.set FW, 21
.set FH, 13
.text

; ---- the test's decorator. 64 places in the 3x3 chunks, from the chunk's position alone; each gets a number made from
; what stands there and the chunk, so every overlap shows which came first.
FN _dc_make
    ADR x9, fake
    ldr x9, [x9]
    str x9, [x0, #WG_DECO]
    ret
FN _dc_new
    ret
; put(x0 table of block arrays, w1 cx, w2 cz)
put:
    ADR x9, xorput
    ldr w9, [x9]
    cbnz w9, putx
    mov w9, w1
    orr x9, x9, x2, lsl #32
    MOV64 x10, 0x9e3779b97f4a7c15
    mul x9, x9, x10
    eor x9, x9, x9, lsr #29
    mov w11, #64
1:  mul x9, x9, x10
    eor x9, x9, x9, lsr #31
    ubfx x12, x9, #8, #16           ; 0..47 in x and z, 64 layers
    mov w13, #48
    and w14, w12, #255
    mul w14, w14, w13
    lsr w14, w14, #8
    lsr w15, w12, #8
    mul w15, w15, w13
    lsr w15, w15, #8
    lsr w3, w14, #4
    lsr w4, w15, #4
    add w4, w4, w4, lsl #1
    add w3, w3, w4
    ldr x3, [x0, w3, uxtw #3]
    and w14, w14, #15
    and w15, w15, #15
    ubfx x16, x9, #40, #2           ; few layers, so that many places coincide
    add w14, w14, w15, lsl #4
    add w14, w14, w16, lsl #8
    ldrh w15, [x3, w14, uxtw #1]
    mov w16, #31
    madd w15, w15, w16, w1
    madd w15, w15, w16, w2
    and w15, w15, #0x3fff
    strh w15, [x3, w14, uxtw #1]
    subs w11, w11, #1
    b.ne 1b
    ret
; the same places for every order of the decorations: each adds its own number to what is there
putx:
    mov w9, w1
    orr x9, x9, x2, lsl #32
    MOV64 x10, 0x9e3779b97f4a7c15
    mul x9, x9, x10
    eor x9, x9, x9, lsr #29
    mov w11, #64
1:  mul x9, x9, x10
    eor x9, x9, x9, lsr #31
    ubfx x12, x9, #8, #4            ; chunk of the table
    mov w13, #9
    mul w12, w12, w13
    lsr w12, w12, #4
    ldr x3, [x0, w12, uxtw #3]
    ubfx x14, x9, #20, #10
    ldrh w15, [x3, w14, uxtw #1]
    and w15, w15, #0x3fff
    ubfx x16, x9, #40, #14
    eor w15, w15, w16
    strh w15, [x3, w14, uxtw #1]
    subs w11, w11, #1
    b.ne 1b
    ret

; _save_load_chunk of the test: what Tfile has finished counts as saved
FN _save_load_chunk
    ADR x9, saved
    ldr x9, [x9]
    cbz x9, 1f
    ldp w10, w11, [x0, #CH_X]
    sub w10, w10, #FX0
    sub w11, w11, #FZ0
    cmp w10, #FW
    b.hs 1f
    cmp w11, #FH
    b.hs 1f
    mov w12, #FW
    madd w10, w11, w12, w10
    ADR x12, have
    ldrb w12, [x12, w10, uxtw]
    cbz w12, 1f
    MOV32 x2, WORLD_H*512
    umaddl x1, w10, w2, x9
    add x0, x0, #CH_BLOCKS
    stp x29, x30, [sp, #-16]!
    bl _memcpy
    ldp x29, x30, [sp], #16
    mov w0, #1
    ret
1:  mov w0, #0
    ret
FN _dc_chunk
    stp x29, x30, [sp, #-96]!
    mov x29, sp
    ADR x9, calls
1:  ldxr x10, [x9]
    add x10, x10, #1
    stxr w11, x10, [x9]
    cbnz w11, 1b
    mov w9, #0
    mov x11, #PC_BLOCKS
2:  ldr x10, [x3, x9, lsl #3]
    add x10, x10, x11
    add x12, sp, #16
    str x10, [x12, x9, lsl #3]
    add x9, x9, #1
    cmp x9, #9
    b.ne 2b
    add x0, sp, #16
    bl put
    ldp x29, x30, [sp], #96
    ret

FN _main
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP all: no data pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    bl Torder
    bl Tblocks
    bl Theights
    bl Tside
    bl Tstore
    bl Tcycle
    bl Tspawn
    bl Tbiome
    CSTR x0, "worldgen"
    bl _t_done
    LEAVE

Torder:
    ENTER 32
    CSTR x0, "build/t_worldgen/order.bin"
    add x1, sp, #16
    bl _rt_read_file
    cbnz x0, 1f
    CSTR x0, "SKIP order: no build/t_worldgen/order.bin\n"
    bl _printf
    b 9f
1:  mov x19, x0
    ldr x20, [sp, #16]
    add x20, x20, x19
    mov w21, #0
2:  cmp x19, x20
    b.hs 8f
    ldp w0, w1, [x19]
    ldp w2, w22, [x19, #8]
    ADR x3, pairs
    CKCALL _gen_order
    cmp w0, w22
    cset w0, eq
    CHECK "order: count", x21
    ADR x0, pairs
    add x1, x19, #16
    lsl x2, x22, #3
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "order: every place", x21
    add x19, x19, #16
    add x19, x19, x22, lsl #3
    add w21, w21, #1
    b 2b
8:  str x21, [sp]
    CSTR x0, "order: %ld centres compared\n"
    bl _printf
9:  LEAVE

; x0 = file in build/fixtures2, x1 = record size -> x0 bytes or 0, x1 records
Lfx2:
    ENTER 544
    mov x19, x0
    mov x21, x1
    str x0, [sp]
    add x0, sp, #32
    mov x1, #512
    CSTR x2, "build/fixtures2/%s"
    bl _snprintf
    add x0, sp, #32
    add x1, sp, #16
    bl _rt_read_file
    mov x20, x0
    ldr x9, [sp, #16]
    udiv x22, x9, x21
    stp x19, x22, [sp]
    CSTR x0, "SKIP %s\n"
    cbz x20, 1f
    CSTR x0, "ran  %s (%ld records)\n"
1:  bl _printf
    mov x0, x20
    mov x1, x22
    LEAVE

; x0 = seed, w1 cx, w2 cz -> x0 the finished chunk of the overworld
Lgen:
    ENTER
    mov w20, w1
    mov w21, w2
    CKCALL _gen_init
    mov w0, w20
    mov w1, w21
    bl _chunk_new
    mov x19, x0
    CKCALL _gen_chunk
    cmp w0, #1
    cset w0, eq
    CHECK "_gen_chunk says 1", x20
    mov x0, x19
    LEAVE

; every overworld record of wg_blocks of stage 3
Tblocks:
    ENTER 32
    CSTR x0, "wg_states.bin"
    mov x1, #128
    bl Lfx2
    cbz x0, 9f
    mov x19, x0
    mov x20, x1
    ADR x21, wg_map
1:  mov x0, x19
    bl _st_find
    str w0, [x21], #4
    add x19, x19, #128
    subs x20, x20, #1
    b.ne 1b
    CSTR x0, "wg_blocks.bin"
    MOV32 x1, 196640
    bl Lfx2
    cbz x0, 9f
    mov x19, x0
    mov x20, x1
    mov x23, #0                     ; blocks equal
    mov x24, #0                     ; blocks
2:  ldr w9, [x19, #8]
    ldr w10, [x19, #20]
    cmp w9, #0
    ccmp w10, #3, #0, eq
    b.ne 5f
    ldr x0, [x19]
    ldp w1, w2, [x19, #12]
    bl Lgen
    mov x22, x0
    add x9, x22, #CH_BLOCKS
    add x10, x19, #32
    ADR x11, wg_map
    MOV32 x12, 98304
    add x24, x24, x12
3:  ldrh w13, [x9], #2
    ldrh w14, [x10], #2
    ldr w14, [x11, w14, uxtw #2]
    cmp w13, w14
    cinc x23, x23, eq
    subs x12, x12, #1
    b.ne 3b
    ; the biomes are ones of the pack
    add x9, x22, #CH_BIOME
    mov w12, #256
    mov w15, #255
4:  ldrb w13, [x9], #1
    cmp w13, w15
    csel w15, w13, w15, lo
    subs w12, w12, #1
    b.ne 4b
    cmp w15, #10
    cset w0, hs
    CHECK "CH_BIOME is a biome of the pack", x20
    mov x0, x22
    bl _chunk_free
5:  MOV32 x9, 196640
    add x19, x19, x9
    subs x20, x20, #1
    b.ne 2b
    stp x23, x24, [sp]
    CSTR x0, "blocks through _gen_chunk: %ld of %ld match\n"
    bl _printf
    cmp x23, x24
    cset w0, eq
    CHECK "blocks through _gen_chunk", xzr
9:  LEAVE

; CH_SIDE of the chunks of wg_post.bin goes to build/t_worldgen/side.bin: {i32 record, i32 length, bytes}. sides.py
; beside it compares the ticks in it with the oracle's marks.
Tside:
    ENTER 32
    CSTR x0, "wg_post.bin"
    mov x1, #16416
    bl Lfx2
    cbz x0, 9f
    mov x19, x0
    mov x20, x1
    CSTR x0, "build/t_worldgen/side.bin"
    CSTR x1, "wb"
    bl _fopen
    mov x21, x0
    mov w22, #0
1:  ldr w9, [x19, #8]
    cbnz w9, 3f
    ldr x0, [x19]
    ldp w1, w2, [x19, #12]
    bl Lgen
    mov x23, x0
    ldr x24, [x23, #CH_SIDE]
    mov x25, #0
    cbz x24, 2f
    ldr x25, [x24], #8
2:  stp w22, w25, [sp]
    mov x0, sp
    mov x1, #8
    mov x2, #1
    mov x3, x21
    bl _fwrite
    mov x0, x24
    mov x1, #1
    mov x2, x25
    mov x3, x21
    cbz x25, 4f
    bl _fwrite
4:  mov x0, x23
    bl _chunk_free
3:  mov x9, #16416
    add x19, x19, x9
    add w22, w22, #1
    cmp w22, w20
    b.ne 1b
    mov x0, x21
    bl _fclose
9:  LEAVE

; the six heightmaps of the proto chunks, through a decorator that only looks
Theights:
    ENTER 32
    CSTR x0, "wg_heights.bin"
    mov x1, #2080
    bl Lfx2
    cbz x0, 9f
    mov x19, x0
    mov x20, x1
    mov x23, #0
    mov x24, #0
1:  ldr w9, [x19, #8]
    cbnz w9, 3f
    ldr x0, [x19]
    bl _gen_init
    ldp w0, w1, [x19, #12]
    CKCALL _gen_proto
    mov x21, x0
    mov w25, #0                     ; map of the record
2:  ADR x9, Lkinds
    add x9, x9, w25, uxtw #1
    ldrb w10, [x9]
    ldrb w11, [x9, #1]
    add x12, x21, #PC_MAPS
    add x13, x12, x10, lsl #9
    add x14, x12, x11, lsl #9
    add x15, x19, #32
    lsl w9, w25, #9
    add x15, x15, x9
    mov w16, #256
4:  ldrsh w9, [x13], #2
    ldrsh w10, [x14], #2
    ldrsh w11, [x15], #2
    cmp w9, w11
    ccmp w10, w11, #0, eq
    cinc x23, x23, eq
    add x24, x24, #1
    subs w16, w16, #1
    b.ne 4b
    add w25, w25, #1
    cmp w25, #4
    b.ne 2b
3:  add x19, x19, #2080
    subs x20, x20, #1
    b.ne 1b
    stp x23, x24, [sp]
    CSTR x0, "heightmaps of protos: %ld of %ld columns match\n"
    bl _printf
    cmp x23, x24
    cset w0, eq
    CHECK "heightmaps of protos", xzr
9:  LEAVE
Lkinds: .byte PH_SURFACE_WG, PH_SURFACE, PH_FLOOR_WG, PH_FLOOR, PH_MOTION, PH_MOTION, PH_NOLEAVES, PH_NOLEAVES

; hash(x0 blocks) -> x0
hash:
    MOV32 x9, WORLD_H*512
    mov x11, #0
    MOV64 x12, 0x9e3779b97f4a7c15
1:  ldr x13, [x0], #8
    eor x11, x11, x13
    mul x11, x11, x12
    ror x11, x11, #29
    subs x9, x9, #8
    b.ne 1b
    mov x0, x11
    ret

; The store with 1, 2, 4 and 8 threads against the decorations done one after another in vanilla's order
.set CX, 37
.set CZ, -12
Tstore:
    ENTER 128
    ; terrain alone
    MOV64 x19, 1891623539983467248
    mov x0, x19
    bl _gen_init
    MOV32 x0, SIDE*SIDE*WORLD_H*512
    bl _malloc
    ADR x9, base
    str x0, [x9]
    mov x20, x0
    mov w21, #0
1:  mov w9, #SIDE
    udiv w10, w21, w9
    msub w11, w10, w9, w21
    mov w12, #CX - R - 4
    add w0, w11, w12
    mov w12, #CZ - R - 4
    add w1, w10, w12
    bl _chunk_new
    mov x22, x0
    bl _gen_chunk
    mov x0, x20
    add x1, x22, #CH_BLOCKS
    MOV32 x2, WORLD_H*512
    add x20, x20, x2
    bl _memcpy
    mov x0, x22
    bl _chunk_free
    add w21, w21, #1
    cmp w21, #SIDE*SIDE
    b.ne 1b
    ; decorate it in order
    mov w0, #CX
    mov w1, #CZ
    mov w2, #R
    ADR x3, pairs
    bl _gen_order
    mov w23, w0
    ADR x24, pairs
    mov w25, #0                     ; decorations
2:  ldp w26, w27, [x24], #8
    sub w0, w26, #CX
    mov w1, #CZ
    sub w1, w27, w1
    mov w2, #3
    bl in_ring
    cbz w0, 5f
    add w25, w25, #1
    mov w21, #0
3:  mov w9, #3
    udiv w10, w21, w9
    msub w11, w10, w9, w21
    mov w12, #CX - R - 4 + 1
    add w11, w11, w26
    sub w11, w11, w12
    mov w12, #CZ - R - 4 + 1
    add w10, w10, w27
    sub w10, w10, w12
    mov w12, #SIDE
    madd w10, w10, w12, w11
    ADR x9, base
    ldr x9, [x9]
    MOV32 x12, WORLD_H*512
    umaddl x9, w10, w12, x9
    str x9, [sp, x21, lsl #3]
    add w21, w21, #1
    cmp w21, #9
    b.ne 3b
    mov x0, sp
    mov w1, w26
    mov w2, w27
    bl put
5:  subs w23, w23, #1
    b.ne 2b
    str x25, [sp]
    CSTR x0, "store: %ld decorations in the serial run\n"
    bl _printf
    ADR x9, fake
    mov w10, #1
    str x10, [x9]
    mov w26, #1                     ; threads
6:  mov x0, x19
    bl _gen_init
    ADR x9, calls
    str xzr, [x9]
    ADR x9, todo
    str xzr, [x9]
    ADR x0, result
    mov x1, #OUT*OUT*8
    bl _bzero
    mov w0, #CX
    mov w1, #CZ
    mov w2, #R
    CKCALL _gen_center
    bl _rt_time_ns
    mov x28, x0
    mov w21, #0
7:  ADR x9, tids
    add x0, x9, x21, lsl #3
    mov x1, #0
    ADR x2, worker
    mov x3, #0
    bl _pthread_create
    add w21, w21, #1
    cmp w21, w26
    b.ne 7b
    mov w21, #0
8:  ADR x9, tids
    ldr x0, [x9, x21, lsl #3]
    mov x1, #0
    bl _pthread_join
    add w21, w21, #1
    cmp w21, w26
    b.ne 8b
    bl _rt_time_ns
    sub x28, x0, x28
    ; compare
    mov w21, #0
    mov x22, #0                     ; equal
    mov x23, #0                     ; chunks
9:  mov w9, #OUT
    udiv w10, w21, w9
    msub w11, w10, w9, w21
    sub w0, w11, #R + 2
    sub w1, w10, #R + 2
    add w24, w11, #2
    add w27, w10, #2
    mov w2, #2
    bl in_ring
    cbz w0, 10f
    add x23, x23, #1
    mov w9, #SIDE
    madd w9, w27, w9, w24
    ADR x0, base
    ldr x0, [x0]
    MOV32 x12, WORLD_H*512
    umaddl x0, w9, w12, x0
    bl hash
    ADR x9, result
    ldr x9, [x9, x21, lsl #3]
    cmp x0, x9
    cinc x22, x22, eq
10: add w21, w21, #1
    cmp w21, #OUT*OUT
    b.ne 9b
    ADR x0, stats
    bl _gen_stats
    ADR x9, stats
    ldp w10, w11, [x9]
    ldp w12, w13, [x9, #8]
    udiv x14, x28, x23
    stp x26, x22, [sp]
    stp x23, x13, [sp, #16]
    stp x12, x11, [sp, #32]
    str x14, [sp, #48]
    CSTR x0, "store: %2ld threads: %ld of %ld chunks as in the serial run, %ld decorations, %ld protos made, %ld at once, %ld ns per chunk\n"
    bl _printf
    cmp x22, x23
    cset w0, eq
    CHECK "store: chunks as in the serial run", x26
    ADR x9, stats
    ldr w10, [x9, #12]
    cmp w10, w25
    cset w0, ls
    CHECK "store: no decoration twice", x26
    lsl w26, w26, #1
    cmp w26, #8
    b.ls 6b
    ADR x9, base
    ldr x0, [x9]
    bl _free
    bl Tmoving
    bl Tfile
    ADR x9, fake
    str xzr, [x9]
    LEAVE

; in_ring(w0 dx, w1 dz, w2 ring) of radius R
in_ring:
    cmp w0, #0
    cneg w0, w0, mi
    cmp w1, #0
    cneg w1, w1, mi
    subs w0, w0, w2
    csel w0, w0, wzr, pl
    subs w1, w1, w2
    csel w1, w1, wzr, pl
    mul w0, w0, w0
    madd w0, w1, w1, w0
    cmp w0, #R*R
    cset w0, ls
    ret

; takes the next place of `result` until there is none, in a shuffled order
worker:
    ENTER
1:  ADR x9, todo
2:  ldxr x10, [x9]
    add x11, x10, #1
    stxr w12, x11, [x9]
    cbnz w12, 2b
    cmp x10, #OUT*OUT
    b.hs 9f
    mov w11, #100                   ; no common factor with 169
    mul w10, w10, w11
    mov w11, #OUT*OUT
    udiv w12, w10, w11
    msub w19, w12, w11, w10
    mov w9, #OUT
    udiv w10, w19, w9
    msub w11, w10, w9, w19
    sub w20, w11, #R + 2
    sub w21, w10, #R + 2
    mov w0, w20
    mov w1, w21
    mov w2, #2
    bl in_ring
    cbz w0, 1b
    add w0, w20, #CX
    mov w1, #CZ
    add w1, w21, w1
    bl _chunk_new
    mov x22, x0
    bl _gen_chunk
    cbz w0, 3f
    add x0, x22, #CH_BLOCKS
    bl hash
    ADR x9, result
    str x0, [x9, x19, lsl #3]
3:  mov x0, x22
    bl _chunk_free
    b 1b
9:  mov x0, #0
    LEAVE

; Eight threads while the player walks and jumps: nothing hangs, memory stays bounded
.zerofill __DATA,__bss,where,8,3
.zerofill __DATA,__bss,stop,8,3
.zerofill __DATA,__bss,made,16,3
Tmoving:
    ENTER 64
    mov x0, #5
    bl _gen_init
    mov w0, #0
    mov w1, #0
    mov w2, #R
    bl _gen_center
    mov w21, #0
1:  ADR x9, tids
    add x0, x9, x21, lsl #3
    mov x1, #0
    ADR x2, walker
    mov x3, x21
    bl _pthread_create
    add w21, w21, #1
    cmp w21, #8
    b.ne 1b
    mov w20, #0                     ; steps
2:  mov w0, #30000
    bl _usleep
    add w20, w20, #1
    mov w21, w20
    mov w22, #0
    tst w20, #15                    ; now and then a jump, back again soon after
    b.ne 3f
    mov w21, #64
    mov w22, #64
3:  ADR x9, where
    orr x10, x21, x22, lsl #32
    str x10, [x9]
    mov w0, w21
    mov w1, w22
    mov w2, #R
    bl _gen_center
    bl _gen_pack                    ; in the middle of the work, too
    cmp w20, #48
    b.ne 2b
    ADR x9, stop
    mov w10, #1
    str x10, [x9]
    mov w21, #0
4:  ADR x9, tids
    ldr x0, [x9, x21, lsl #3]
    mov x1, #0
    bl _pthread_join
    add w21, w21, #1
    cmp w21, #8
    b.ne 4b
    ADR x0, stats
    bl _gen_stats
    ADR x9, stats
    ldp w10, w11, [x9]
    ldr w12, [x9, #16]
    ADR x9, made
    ldp x13, x14, [x9]
    stp x13, x14, [sp]
    stp x11, x12, [sp, #16]
    mov x20, x11
    CSTR x0, "moving: %ld chunks finished, %ld given up, %ld protos at once, %ld decorated ones dropped\n"
    bl _printf
    cmp w20, #2*SIDE*SIDE
    cset w0, ls
    CHECK "moving: protos stay bounded", x20
    LEAVE
walker:
    ENTER
    add x19, x0, #1
    MOV64 x23, 0x9e3779b97f4a7c15
1:  ADR x9, stop
    ldr x9, [x9]
    cbnz x9, 9f
    mul x19, x19, x23
    eor x19, x19, x19, lsr #31
    ADR x9, where
    ldp w20, w21, [x9]
    ubfx x10, x19, #10, #3
    ubfx x11, x19, #20, #3
    add w0, w20, w10
    sub w0, w0, #3
    add w1, w21, w11
    sub w1, w1, #3
    bl _chunk_new
    mov x22, x0
    bl _gen_chunk
    ADR x9, made
    cmp w0, #0
    add x10, x9, #8
    csel x9, x9, x10, ne
2:  ldxr x10, [x9]
    add x10, x10, #1
    stxr w11, x10, [x9]
    cbnz w11, 2b
    mov x0, x22
    bl _chunk_free
    b 1b
9:  mov x0, #0
    LEAVE

; Walk away from unfinished chunks, close the world, open it again and come back: each chunk must hold what each of the
; nine decorations around it adds, once.
.zerofill __DATA,__bss,saved,8,3
.zerofill __DATA,__bss,have,FW*FH,3
.zerofill __DATA,__bss,xorput,4,2
Tfile:
    ENTER 128
    ADR x9, xorput
    mov w10, #1
    str w10, [x9]
    MOV32 x0, FW*FH*WORLD_H*512
    bl _malloc
    ADR x9, saved
    str x0, [x9]
    CSTR x0, "build/t_worldgen/protos.bin"
    bl _unlink
    mov w28, #0                     ; visit
1:  tst w28, #1                     ; a new session every second visit
    b.ne 2f
    mov x0, #4711
    bl _gen_init
    CSTR x0, "build/t_worldgen/protos.bin"
    CKCALL _gen_store
    cmp w0, #0
    cset w0, eq
    CHECK "file: opens", x28
2:  ADR x9, visits
    add x9, x9, w28, uxtw #3
    ldp w20, w21, [x9]
    mov w0, w20
    mov w1, w21
    mov w2, #2
    bl _gen_center
    bl _gen_pack                    ; what the last visit left: most of it goes to the file packed
    mov w22, #0
3:  mov w9, #9
    udiv w10, w22, w9
    msub w11, w10, w9, w22
    add w24, w20, w11
    sub w24, w24, #4
    add w25, w21, w10
    sub w25, w25, #4
    subs w9, w11, #4
    cneg w9, w9, mi
    subs w9, w9, #2
    csel w9, w9, wzr, pl
    subs w10, w10, #4
    cneg w10, w10, mi
    subs w10, w10, #2
    csel w10, w10, wzr, pl
    mul w9, w9, w9
    madd w9, w10, w10, w9
    cmp w9, #4
    b.hi 5f
    sub w9, w24, #FX0
    sub w10, w25, #FZ0
    mov w11, #FW
    madd w26, w10, w11, w9
    ADR x9, have
    ldrb w9, [x9, w26, uxtw]
    cbnz w9, 5f
    mov w0, w24
    mov w1, w25
    bl _chunk_new
    mov x27, x0
    CKCALL _gen_chunk
    CHECK "file: chunk made", x26
    ADR x9, saved
    ldr x0, [x9]
    MOV32 x2, WORLD_H*512
    umaddl x0, w26, w2, x0
    add x1, x27, #CH_BLOCKS
    bl _memcpy
    ADR x9, have
    mov w10, #1
    strb w10, [x9, w26, uxtw]
    mov x0, x27
    bl _chunk_free
5:  add w22, w22, #1
    cmp w22, #81
    b.ne 3b
    ADR x0, stats
    bl _gen_stats
    ADR x9, stats
    ldp w10, w11, [x9, #16]
    ldr w12, [x9, #24]
    stp x28, x10, [sp]
    stp x11, x12, [sp, #16]
    tbz w28, #0, 6f
    bl _rt_time_ns
    mov x19, x0
    CKCALL _gen_free
    bl _rt_time_ns
    sub x9, x0, x19
    str x9, [sp, #32]
    CSTR x0, "file: visit %ld: %ld lost, %ld written, %ld read; closing the world took %ld ns\n"
    bl _printf
    b 7f
6:  CSTR x0, "file: visit %ld: %ld lost, %ld written, %ld read\n"
    bl _printf
7:  add w28, w28, #1
    cmp w28, #6
    b.ne 1b
    ; what they must hold: the terrain with the numbers of the nine around it
    ADR x9, fake
    str xzr, [x9]
    ADR x9, saved
    ldr x28, [x9]
    str xzr, [x9]
    mov x0, #4711
    bl _gen_init
    MOV32 x0, WORLD_H*512
    bl _malloc
    mov x23, x0
    mov w26, #0
    mov x19, #0                     ; chunks, right ones
    mov x20, #0
8:  ADR x9, have
    ldrb w9, [x9, w26, uxtw]
    cbz w9, 12f
    mov w9, #FW
    udiv w10, w26, w9
    msub w11, w10, w9, w26
    add w24, w11, #FX0
    add w25, w10, #FZ0
    mov w0, w24
    mov w1, w25
    bl _chunk_new
    mov x27, x0
    bl _gen_chunk
    mov w22, #0
9:  mov w9, #9                      ; the decoration of the chunk at w22 has this one at 8 - w22 of its table
10: subs w9, w9, #1
    str x23, [sp, w9, uxtw #3]
    b.ne 10b
    mov w9, #8
    sub w9, w9, w22
    add x10, x27, #CH_BLOCKS
    str x10, [sp, w9, uxtw #3]
    mov w9, #3
    udiv w10, w22, w9
    msub w11, w10, w9, w22
    add w1, w24, w11
    sub w1, w1, #1
    add w2, w25, w10
    sub w2, w2, #1
    mov x0, sp
    bl putx
    add w22, w22, #1
    cmp w22, #9
    b.ne 9b
    add x21, x27, #CH_BLOCKS
    MOV32 x2, WORLD_H*512
    umaddl x9, w26, w2, x28
    mov w10, #1024                  ; the layers they write to; every number leaves two bits of the state out
11: ldrh w11, [x21], #2
    ldrh w12, [x9], #2
    cmp w11, w12
    b.ne 13f
    subs w10, w10, #1
    b.ne 11b
    add x20, x20, #1
13: add x19, x19, #1
    mov x0, x27
    bl _chunk_free
12: add w26, w26, #1
    cmp w26, #FW*FH
    b.ne 8b
    stp x20, x19, [sp]
    CSTR x0, "file: %ld of %ld chunks hold every decoration around them once\n"
    bl _printf
    cmp x20, x19
    cset w0, eq
    CHECK "file: decorations", x20
    mov x0, x23
    bl _free
    mov x0, x28
    bl _free
    ADR x9, xorput
    str wzr, [x9]
    LEAVE
.section __TEXT,__const
.p2align 2
visits: .long 100,100, 112,100, 102,104, 108,101, 105,102, 111,103
.text

; Worlds one after another give their memory back; time for one
Tcycle:
    ENTER 64
    mov w19, #0
1:  bl _rt_time_ns
    mov x21, x0
    add x0, x19, #100
    bl _gen_init
    bl _rt_time_ns
    sub x21, x0, x21
    mov w20, #0
    bl _rt_time_ns
    mov x22, x0
2:  and w0, w20, #7
    lsr w1, w20, #3
    bl _chunk_new
    mov x23, x0
    bl _gen_chunk
    mov x0, x23
    bl _chunk_free
    add w20, w20, #1
    cmp w20, #64
    b.ne 2b
    bl _rt_time_ns
    sub x22, x0, x22
    lsr x22, x22, #6
    bl footprint
    stp x19, x21, [sp]
    stp x22, x0, [sp, #16]
    mov x24, x0
    CSTR x0, "world %ld: _gen_init %ld ns, %ld ns per chunk, %ld KB in use\n"
    bl _printf
    cmp w19, #1
    csel x25, x24, x25, eq
    add w19, w19, #1
    cmp w19, #8
    b.ne 1b
    add x25, x25, #4096
    cmp x24, x25
    cset w0, ls
    CHECK "worlds give their memory back", x24
    CKCALL _gen_free
    bl footprint
    str x0, [sp]
    CSTR x0, "no world: %ld KB in use\n"
    bl _printf
    LEAVE
; -> x0 KB of memory the process has in use (phys_footprint of proc_pid_rusage)
footprint:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _getpid
    mov w1, #0
    ADR x2, usage
    bl _proc_pid_rusage
    ADR x9, usage
    ldr x0, [x9, #72]
    lsr x0, x0, #10
    ldp x29, x30, [sp], #16
    ret

; The search for the world spawn. The player report in tools/test_world_spawn_parity.py gives vanilla's answer for the
; first seed (152 145); build/t_worldgen/spawns.bin (seed, x, y, z as i64), made from worlds Horizon itself created, the
; rest. Trees decide some columns, so without the decorator the list is only printed.
Tspawn:
    ENTER 64
    MOV64 x19, 1891623539983467248
    str x19, [sp, #32]
    mov x9, #152
    mov x10, #0
    stp x9, x10, [sp, #40]
    mov x9, #145
    str x9, [sp, #56]
    add x0, sp, #32
    mov w1, #0
    bl Lspawn1
    CSTR x0, "build/t_worldgen/spawns.bin"
    add x1, sp, #16
    bl _rt_read_file
    cbz x0, 9f
    mov x20, x0
    ldr x21, [sp, #16]
    add x21, x21, x20
1:  cmp x20, x21
    b.hs 9f
    mov x0, x20
    mov w1, #1
    bl Lspawn1
    add x20, x20, #32
    b 1b
9:  LEAVE
; (x0 = {seed, x, y, z}, w1 = y is known)
Lspawn1:
    ENTER 96
    mov x19, x0
    ldr x0, [x19]
    CKCALL _gen_init
    CKCALL _gen_origin
    stp w0, w1, [sp, #80]
    bl _mach_absolute_time
    mov x20, x0
    add x0, sp, #64
    mov w1, #8
    CKCALL _gen_spawn
    bl _mach_absolute_time
    sub x20, x0, x20
    ldpsw x9, x10, [sp, #80]
    ldpsw x11, x12, [sp, #64]
    ldrsw x13, [sp, #72]
    ldr x8, [x19]
    stp x8, x9, [sp]
    stp x10, x11, [sp, #16]
    stp x12, x13, [sp, #32]
    ldp x9, x10, [x19, #8]
    stp x9, x10, [sp, #48]
    ; room for the last two
    ldr x11, [x19, #24]
    CSTR x0, "spawn %ld: origin %ld %ld, spawn %ld %ld %ld, wanted %ld %ld"
    bl _printf
    ldr x9, [x19, #24]
    mov x10, #24
    mul x20, x20, x10
    mov x10, #576                   ; 24 MHz ticks to us
    udiv x20, x20, x10
    stp x9, x20, [sp]
    CSTR x0, " %ld (%ld us)\n"
    bl _printf
    LEAVE

; _gen_biome and _gen_biomes against the zoom and the chunk biomes that t_climate proves
.zerofill __DATA,__bss,b_lvl,LVL_SIZE,4
.zerofill __DATA,__bss,b_fn,8,3
.zerofill __DATA,__bss,b_out,384*256*2,4
.zerofill __DATA,__bss,b_seen,256*4,3
.section __DATA,__data
.p2align 2
b_saved: .long -1
.text
FN _save_biome
    ADR x9, b_saved
    ldr w0, [x9]
    ret
Lb_was:
    mov w0, #777
    ret
; b_want(x19 = WG*, x20 = WT*, w1 x, w2 y, w3 z) -> w0
Lb_want:
    ENTER 16
    mov x0, x19
    mov x4, sp
    bl _cl_zoom
    ldr w9, [sp]
    ldr w10, [sp, #8]
    asr w1, w9, #2
    asr w2, w10, #2
    mov x0, x20
    bl _cl_chunk
    ldp w9, w11, [sp]
    ldr w10, [sp, #8]
    and w9, w9, #3
    and w10, w10, #3
    add w11, w11, #16
    cmp w11, #95
    mov w12, #95
    csel w11, w11, w12, lt
    cmp w11, #0
    csel w11, w11, wzr, gt
    add w10, w10, w11, lsl #2
    add w9, w9, w10, lsl #2
    ldrh w0, [x0, w9, uxtw #1]
    LEAVE
Tbiome:
    ENTER 64
    ADR x0, b_fn
    ADR x9, Lb_was
    str x9, [x0]
    CKCALL _gen_biome_hook
    ADR x0, b_fn
    CKCALL _gen_biome_hook          ; twice does no harm
    MOV32 x0, 1234
    CKCALL _gen_init
    MOV32 x0, 1234
    mov w1, #0
    mov x2, #0
    mov x3, #0
    bl _wg_make
    mov x19, x0
    bl _wt_new
    mov x20, x0
    ; blocks along a walk through many chunks and all heights, some outside the world
    MOV32 x21, 60000
    mov w22, #0                     ; x
    mov w23, #0                     ; z
    mov w24, #0
    mov x25, #0                     ; wrong ones
    mov x26, #0                     ; time
1:  mov w9, #37
    mul w9, w21, w9
    mov w10, #420
    udiv w11, w9, w10
    msub w24, w11, w10, w9
    sub w24, w24, #80               ; y
    MOV32 w9, 48271
    mul w9, w21, w9
    ubfx w22, w9, #4, #9
    sub w22, w22, #256
    ubfx w23, w9, #14, #9
    sub w23, w23, #256
    bl _mach_absolute_time
    mov x27, x0
    ADR x0, b_lvl
    mov w1, w22
    mov w2, w24
    mov w3, w23
    ADR x9, b_fn
    ldr x9, [x9]
    blr x9
    mov w28, w0
    bl _mach_absolute_time
    sub x0, x0, x27
    add x26, x26, x0
    mov w1, w22
    mov w2, w24
    mov w3, w23
    bl Lb_want
    cmp w0, w28
    cinc x25, x25, ne
    ADR x9, b_seen
    and w10, w28, #255
    add x9, x9, w10, uxtw #2
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    subs w21, w21, #1
    b.ne 1b
    cmp x25, #0
    cset x0, eq
    CHECK "biomes of 60,000 blocks", x25
    mov x9, #1000
    mul x26, x26, x9
    mov x9, #24
    udiv x26, x26, x9
    MOV32 x9, 60000
    udiv x26, x26, x9
    str x26, [sp]
    CSTR x0, "biome: %ld ns for each question over 1,024 chunks, making them included\n"
    bl _printf
    ; the same questions again are answered from the table
    bl _mach_absolute_time
    mov x27, x0
    MOV32 w21, 100000
2:  ADR x0, b_lvl
    and w1, w21, #255
    ubfx w2, w21, #8, #7
    mov w3, #5
    bl _gen_biome
    subs w21, w21, #1
    b.ne 2b
    bl _mach_absolute_time
    sub x0, x0, x27
    mov x9, #24*100
    udiv x0, x0, x9
    str x0, [sp]
    CSTR x0, "biome: %ld ns once known\n"
    bl _printf
    ; far and wide, a block of every fourth chunk at three depths
    ADR x0, b_seen
    mov x1, #1024
    bl _bzero
    mov x25, #0
    mov w22, #-4096
11: mov w23, #-4096
12: mov w24, #-44
13: ADR x0, b_lvl
    mov w1, w22
    mov w2, w24
    mov w3, w23
    bl _gen_biome
    mov w28, w0
    mov w1, w22
    mov w2, w24
    mov w3, w23
    bl Lb_want
    cmp w0, w28
    cinc x25, x25, ne
    ADR x9, b_seen
    and w10, w28, #255
    add x9, x9, w10, uxtw #2
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    add w24, w24, #30
    cmp w24, #17
    b.lt 13b
    add w23, w23, #67
    cmp w23, #4096
    b.lt 12b
    add w22, w22, #67
    cmp w22, #4096
    b.lt 11b
    cmp x25, #0
    cset x0, eq
    CHECK "biomes underground, far and wide", x25
.irp bio, lush_caves, dripstone_caves, deep_dark
    CSTR x0, "minecraft:\bio"
    bl _biome_find
    ADR x9, b_seen
    ldr w10, [x9, w0, uxtw #2]
    str x10, [sp]
    cmp w10, #0
    cset x0, ne
    CHECK "\bio is somewhere", xzr
    CSTR x0, "biome: \bio met %ld times\n"
    bl _printf
.endr
    ; whole chunks as save.s asks for them
    mov w21, #0
    mov x25, #0
    mov x26, #0
3:  ADR x9, b_at
    add x9, x9, x21, lsl #3
    ldp w22, w23, [x9]
    bl _mach_absolute_time
    mov x27, x0
    mov w0, w22
    mov w1, w23
    ADR x2, b_out
    CKCALL _gen_biomes
    bl _mach_absolute_time
    sub x0, x0, x27
    add x26, x26, x0
    mov w24, #0
4:  and w1, w24, #15
    add w1, w1, w22, lsl #4
    ubfx w3, w24, #4, #4
    add w3, w3, w23, lsl #4
    lsr w2, w24, #8
    sub w2, w2, #64
    bl Lb_want
    ADR x9, b_out
    ldrh w9, [x9, w24, uxtw #1]
    cmp w0, w9
    cinc x25, x25, ne
    add w24, w24, #1
    MOV32 w9, 384*256
    cmp w24, w9
    b.ne 4b
    add w21, w21, #1
    cmp w21, #4
    b.ne 3b
    cmp x25, #0
    cset x0, eq
    CHECK "biomes of all blocks of 4 chunks", x25
    mov x9, #24*4
    udiv x26, x26, x9
    str x26, [sp]
    CSTR x0, "biome: %ld us for all blocks of a chunk\n"
    bl _printf
    ; who answers instead
    ADR x9, b_lvl
    mov w10, #1
    str w10, [x9, #LVL_DIM]
    mov x0, x9
    mov w1, #0
    mov w2, #0
    mov w3, #0
    bl _gen_biome
    cmp w0, #777
    cset x0, eq
    CHECK "another dimension asks the old function", xzr
    ADR x9, b_lvl
    str wzr, [x9, #LVL_DIM]
    bl _gen_free
    ADR x0, b_lvl
    mov w1, #0
    mov w2, #0
    mov w3, #0
    bl _gen_biome
    cmp w0, #777
    cset x0, eq
    CHECK "no generator: the old function", xzr
    mov w0, #0
    mov w1, #0
    ADR x2, b_out
    bl _gen_biomes
    cmp w0, #0
    cset x0, eq
    CHECK "no generator: no biomes to save", xzr
    LEAVE
.section __TEXT,__const
.p2align 2
b_at: .long 0, 0, -9, 4, 100, -37, -61, -250
.text
