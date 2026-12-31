; Chunks that share a slot of the map (CH_CHAIN), with every module of the game but main: sh test/lvljobs.sh OBJECTS chain
; Four places a multiple of 64 chunks apart, 3x3 chunks at each: nothing may be lost, whoever asks and whoever goes through all chunks.
; Writes to build/t_chain/w. Without build/pack: SKIP.
.include "test.inc"
.include "parity.inc"
.set N, 4
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,mid,N*8,3            ; the chunk in the middle of each place
.zerofill __DATA,__bss,all,N*9*8,3
.zerofill __DATA,__bss,seen,N*4,2
.zerofill __DATA,__bss,count,4,2
.section __DATA,__const
.p2align 2
at: .long 0, 0, 64, 0, 0, -64, -128, 64
.text
.macro IS v, name, idx=#0
    cmp w0, #\v
    cset x0, eq
    CHECK "\name", \idx
.endm
; \cx, \cz = the middle chunk of place \n
.macro AT n, cx, cz
    ADR x9, at
    add x9, x9, \n, lsl #3
    ldp \cx, \cz, [x9]
.endm
; w0, w1, w2 = its block at 3, 70, 3
.macro BLOCK n
    AT \n, w0, w2
    lsl w0, w0, #4
    add w0, w0, #3
    lsl w2, w2, #4
    add w2, w2, #3
    mov w1, #70
.endm

; found(): every one of the four, by every way to ask
found:
    ENTER 80
    mov x19, #0
1:  ADR x9, mid
    ldr x20, [x9, x19, lsl #3]
    AT x19, w0, w1
    CKCALL _world_get_chunk
    cmp x0, x20
    cset x0, eq
    CHECK "_world_get_chunk", x19
    AT x19, w1, w2
    ADR x0, _lvl_main
    CKCALL _lvl_chunk
    cmp x0, x20
    cset x0, eq
    CHECK "_lvl_chunk", x19
    BLOCK x19
    CKCALL _world_get_block
    sub w0, w0, w19
    cmp w0, #1
    cset x0, eq
    CHECK "_world_get_block", x19
    BLOCK x19
    CKCALL _world_get_light
    sub w0, w0, w19
    cmp w0, #1
    cset x0, eq
    CHECK "_world_get_light", x19
    AT x19, w0, w1
    mov x2, sp
    CKCALL _world_neighbors
    ldr x9, [sp, #32]
    cmp w0, #0
    ccmp x9, x20, #0, ne
    cset x0, eq
    CHECK "_world_neighbors", x19
    add x19, x19, #1
    cmp x19, #N
    b.lo 1b
    LEAVE

tick_seen:                                  ; _lvl_chunk_fn
    ADR x9, mid
    mov x10, #0
1:  ldr x11, [x9, x10, lsl #3]
    cmp x11, x1
    b.ne 2f
    ADR x12, seen
    ldr w13, [x12, x10, lsl #2]
    add w13, w13, #1
    str w13, [x12, x10, lsl #2]
2:  add x10, x10, #1
    cmp x10, #N
    b.lo 1b
    ret
tally:
    ldr w11, [x0, #EN_TYPE]
    cmp w11, w1
    b.ne 1f
    ADR x9, count
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
1:  ret
pigs:                                       ; -> w0
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, count
    str wzr, [x9]
    CSTR x0, "minecraft:pig"
    bl _ent_find
    mov w2, w0
    ADR x0, _lvl_main
    ADR x1, tally
    bl _ent_each
    ADR x9, count
    ldr w0, [x9]
    ldp x29, x30, [sp], #16
    ret
.macro PUMP
.rept 3
    ADR x0, _lvl_main
    mov w3, #0
    CKCALL _ew_pump
.endr
.endm

FN _main
    ENTER 32
    mov w0, #60
    bl _alarm
    CSTR x0, "build/pack/26.4.1.pack"
    mov w1, #4
    bl _access
    cbz w0, 1f
    CSTR x0, "chain: SKIP, no build/pack\n"
    bl _printf
    mov w0, #0
    b 9f
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    IS 0, "pack"
    bl _jm_init
    bl _dm_init
    bl _sv_init
    IS 0, "survive"
    bl _al_init
    IS 0, "alive"
    bl _book_init
    CSTR x0, "rm -rf build/t_chain/w; mkdir -p build/t_chain"
    bl _system
    CSTR x0, "build/t_chain/w"
    bl _save_init
    IS 0, "the world opens"
    ADR x0, pl
    ADR x1, _lvl_main
    bl _sv_enter
    ADR x0, _lvl_main
    bl _ew_open
    IS 0, "and its entities"
    ADR x0, pl
    fmov d0, #4.5
    mov x9, #80
    scvtf d1, x9
    fmov d2, #4.5
    bl _player_init
    ADR x0, pl
    mov x1, #0
    mov w2, #GM_CREATIVE
    mov w3, #0
    mov w4, #0
    mov w5, #1
    bl _save_new

    ; the chunks: stone, granite, polished granite and diorite, whatever they are called
    ADR x23, all
    mov x19, #0
2:  AT x19, w20, w21
    mov w22, #0
3:  mov w9, #3
    udiv w10, w22, w9
    msub w11, w10, w9, w22
    add w0, w20, w11
    sub w0, w0, #1
    add w1, w21, w10
    sub w1, w1, #1
    bl _chunk_new
    mov x24, x0
    str x24, [x23], #8
    CKCALL _world_add
    cmp x0, #0
    cset x0, eq
    CHECK "_world_add: nobody was at that place", x19
    mov w9, #CS_LIT
    str w9, [x24, #CH_STATE]
    cmp w22, #4
    b.ne 4f
    ADR x9, mid
    str x24, [x9, x19, lsl #3]
4:  add w22, w22, #1
    cmp w22, #9
    b.lo 3b
    add x19, x19, #1
    cmp x19, #N
    b.lo 2b
    mov x19, #0
5:  BLOCK x19
    add w3, w19, #1
    CKCALL _world_set_block
    cmn w0, #1
    cset x0, ne
    CHECK "_world_set_block", x19
    ADR x9, mid
    ldr x9, [x9, x19, lsl #3]
    MOV32 x10, CH_LIGHT + ((70 + 64) * 256 + 3 * 16 + 3)
    add w11, w19, #1
    strb w11, [x9, x10]
    add x19, x19, #1
    cmp x19, #N
    b.lo 5b
    bl found
    ; each of them first
    mov x20, #0
6:  ADR x9, mid
    ldr x0, [x9, x20, lsl #3]
    CKCALL _world_first
    ADR x9, mid
    ldr x0, [x9, x20, lsl #3]
    ADR x9, _world_chunks
    ldr x9, [x9]
    cmp x0, x9
    cset x0, eq
    CHECK "_world_first", x20
    bl found
    add x20, x20, #1
    cmp x20, #N
    b.lo 6b

    ; the level's tick goes through all: the generator's marks, the weather and random ticks
    mov x19, #0
7:  mov x0, #16
    bl _rt_alloc
    mov w9, #1
    str w9, [x0]
    MOV32 w9, ((70 + 64) * 256 + 3 * 16 + 3)
    str w9, [x0, #8]
    ADR x9, mid
    ldr x9, [x9, x19, lsl #3]
    str x0, [x9, #CH_POST]
    add x19, x19, #1
    cmp x19, #N
    b.lo 7b
    ADR x9, _pg_level
    ldr x9, [x9]
    mov w10, #1
    str w10, [x9]
    ADR x9, _lvl_chunk_fn
    ADR x10, tick_seen
    str x10, [x9]
    ADR x0, _lvl_main
    CKCALL _lvl_tick
    ADR x9, _lvl_chunk_fn
    str xzr, [x9]
    mov x19, #0
8:  ADR x9, seen
    ldr w0, [x9, x19, lsl #2]
    IS 1, "the random ticks come to each once", x19
    ADR x9, mid
    ldr x9, [x9, x19, lsl #3]
    ldr x0, [x9, #CH_POST]
    cmp x0, #0
    cset x0, eq
    CHECK "the generator's marks are handled in each", x19
    add x19, x19, #1
    cmp x19, #N
    b.lo 8b

    ; block entities
    mov x19, #0
11: CSTR x0, "minecraft:furnace"
    bl _st_find
    mov w4, w0
    BLOCK x19
    mov w3, w2
    mov w2, #72
    mov w1, w0
    ADR x0, _lvl_main
    mov w5, #3
    CKCALL _lvl_set
    BLOCK x19
    mov w3, w2
    mov w2, #72
    mov w1, w0
    ADR x0, _lvl_main
    CKCALL _lvl_be
    cmp x0, #0
    cset x20, ne
    cbz x0, 12f
    mov w9, #100
    stp w9, w9, [x0, #BE_DATA]
12: mov x0, x20
    CHECK "a furnace", x19
    add x19, x19, #1
    cmp x19, #N
    b.lo 11b
    bl _sv_tick
    mov x19, #0
13: BLOCK x19
    mov w3, w2
    mov w2, #72
    mov w1, w0
    ADR x0, _lvl_main
    bl _lvl_be
    ldr w0, [x0, #BE_DATA]
    IS 99, "each furnace burns one tick", x19
    add x19, x19, #1
    cmp x19, #N
    b.lo 13b

    ; entities: they come with their chunk, go with it and stay when another of the slot goes
    PUMP
    mov x19, #0
14: AT x19, w1, w2
    ADR x0, _lvl_main
    CKCALL _ew_here
    IS 1, "the entities of each are loaded", x19
    CSTR x0, "minecraft:pig"
    bl _ent_find
    mov w20, w0
    BLOCK x19
    scvtf d0, w0
    mov w9, #72
    scvtf d1, w9
    scvtf d2, w2
    mov w1, w20
    ADR x0, _lvl_main
    bl _ent_spawn
    add x19, x19, #1
    cmp x19, #N
    b.lo 14b
    bl pigs
    IS N, "one pig each"
    ADR x0, _lvl_main
    mov w1, #1
    CKCALL _ew_save
    IS 0, "saved"
    mov x19, #0
15: AT x19, w0, w1
    CKCALL _world_remove
    ADR x9, mid
    ldr x9, [x9, x19, lsl #3]
    cmp x0, x9
    cset x0, eq
    CHECK "_world_remove", x19
    PUMP
    bl pigs
    IS N-1, "its pig goes with it", x19
    mov x20, #0
16: AT x20, w1, w2
    ADR x0, _lvl_main
    CKCALL _ew_here
    cmp x20, x19
    cset w9, ne
    cmp w0, w9
    cset x0, eq
    CHECK "and no other", x20
    add x20, x20, #1
    cmp x20, #N
    b.lo 16b
    ADR x9, mid
    ldr x0, [x9, x19, lsl #3]
    CKCALL _world_add
    PUMP
    bl pigs
    IS N, "and comes back", x19
    bl found
    add x19, x19, #1
    cmp x19, #N
    b.lo 15b

    ; one of the same place takes the other's
    mov w0, #0
    mov w1, #-64
    bl _chunk_new
    mov x19, x0
    CKCALL _world_add
    ADR x9, mid
    ldr x10, [x9, #16]
    cmp x0, x10
    cset x0, eq
    CHECK "_world_add returns the chunk of the same place", #0
    mov w0, #0
    mov w1, #-64
    bl _world_get_chunk
    cmp x0, x19
    cset x0, eq
    CHECK "and takes its place", #0
    ADR x9, mid
    ldr x0, [x9, #16]
    ldr x9, [x0, #CH_CHAIN]
    cmp x9, #0
    cset x0, eq
    CHECK "nothing hangs on that any more", #0
    ADR x9, mid
    ldr x0, [x9, #16]
    CKCALL _world_add
    bl found
    ADR x0, _lvl_main
    bl _ew_close
    IS 0, "closed"
    bl _save_close
    mov x0, #0
    bl _fflush
    CSTR x0, "chain"
    bl _t_done
9:  LEAVE
