; The same world with the same random numbers, SAME_TICKS game ticks with random ticks, weather, spawning and mobs: what comes out, as numbers.
; Two builds that should play alike print the same lines. SAME_DIR: where the world goes. Without build/pack: SKIP.
.include "test.inc"
.include "parity.inc"
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,ld,LD_SIZE,4
.zerofill __DATA,__bss,hash,32,3            ; blocks, block entities, entities, how many of those
.zerofill __DATA,__bss,path,512,3
.zerofill __DATA,__bss,dirs,8,3
.data
.p2align 3
rnd_state: .quad 0x123456789abcdef
.text
.macro IS v, name, idx=#0
    cmp w0, #\v
    cset x0, eq
    CHECK "\name", \idx
.endm
FN _arc4random
    ADR x9, rnd_state
    ldr x10, [x9]
    MOV64 x11, 6364136223846793005
    mul x10, x10, x11
    MOV64 x11, 1442695040888963407
    add x10, x10, x11
    str x10, [x9]
    lsr x0, x10, #33
    ret
FN _arc4random_uniform
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _arc4random
    ldr w9, [sp, #16]
    udiv w10, w0, w9
    msub w0, w10, w9, w0
    ldp x29, x30, [sp], #32
    ret
FN _arc4random_buf
    ENTER
    mov x19, x0
    mov x20, x1
1:  cbz x20, 9f
    bl _arc4random
    strb w0, [x19], #1
    sub x20, x20, #1
    b 1b
9:  LEAVE
; settle(): until every chunk around the player is there
settle:
    ENTER
    mov w19, #20000
1:  ADR x9, pl
    ldr d0, [x9, #PL_POS]
    ldr d1, [x9, #PL_POS+16]
    bl _stream_update
    bl _stream_ready
    cbnz w0, 9f
    mov w0, #1000
    bl _usleep
    subs w19, w19, #1
    b.ne 1b
    mov w0, #0
    CHECK "the chunks come", #0
9:  LEAVE


; mix(x0 hash number, x1 data, x2 bytes)
mix:
    ENTER
    ADR x19, hash
    add x19, x19, x0, lsl #3
    mov x0, x1
    mov x1, x2
    bl _rt_hash64
    ldr x9, [x19]
    MOV64 x10, 0x9e3779b97f4a7c15
    mul x9, x9, x10
    eor x9, x9, x9, lsr #29
    add x9, x9, x0
    str x9, [x19]
    LEAVE
an_entity:                                  ; a sum: the order in which chunks arrived does not count
    ENTER 64
    ldr w9, [x0, #EN_TYPE]
    str x9, [sp]
    ldp q0, q1, [x0, #EN_POS]
    str q0, [sp, #8]
    str d1, [sp, #24]
    ldr q0, [x0, #EN_VEL]
    ldr d1, [x0, #EN_VEL+16]
    str q0, [sp, #32]
    str d1, [sp, #48]
    mov x0, sp
    mov x1, #56
    bl _rt_hash64
    ADR x9, hash
    ldp x10, x11, [x9, #16]
    add x10, x10, x0
    add x11, x11, #1
    stp x10, x11, [x9, #16]
    LEAVE
; state(w0 ticks so far)
state:
    ENTER 64
    mov w25, w0
    ADR x9, hash
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    mov w19, #-8
1:  mov w20, #-8
2:  mov w0, w20
    mov w1, w19
    bl _world_get_chunk
    cbz x0, 4f
    mov x21, x0
    ldr w9, [x21, #CH_STATE]
    cmp w9, #CS_LIT
    b.lo 4f
    mov x0, #0
    add x1, x21, #CH_BLOCKS
    MOV32 x2, WORLD_H*512
    bl mix
    ldr x22, [x21, #CH_BE]
3:  cbz x22, 4f
    mov x0, x22                             ; place, kind and state
    mov x1, #20
    bl _rt_hash64
    ADR x9, hash
    ldr x10, [x9, #8]
    add x10, x10, x0
    str x10, [x9, #8]
    ldr x22, [x22, #BE_NEXT]
    b 3b
4:  add w20, w20, #1
    cmp w20, #8
    b.le 2b
    add w19, w19, #1
    cmp w19, #8
    b.le 1b
    ADR x0, _lvl_main
    ADR x1, an_entity
    mov x2, #0
    bl _ent_each
    ADR x9, hash
    ldp x10, x11, [x9]
    ldp x12, x13, [x9, #16]
    str x25, [sp]
    stp x10, x11, [sp, #8]
    stp x12, x13, [sp, #24]
    ADR x9, _lvl_main
    ldr x10, [x9, #LVL_RNG]
    str x10, [sp, #40]
    CSTR x0, "tick %lld: blocks %016llx block entities %016llx entities %016llx, %lld; random %016llx\n"
    bl _printf
    mov x0, #0
    bl _fflush
    LEAVE

FN _main
    ENTER 32
    CSTR x0, "DIM_OPEN"                     ; closed to players otherwise
    CSTR x1, "1"
    mov w2, #1
    bl _setenv
    mov w0, #200
    bl _alarm
    CSTR x0, "build/pack/26.4.1.pack"
    mov w1, #4
    bl _access
    cbz w0, 1f
    CSTR x0, "same: SKIP, no build/pack\n"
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
    mov x0, #0
    mov w1, #64
    mov w2, #64
    bl _gfx_init
    IS 0, "graphics"
    ; a world of its own
    CSTR x0, "SAME_DIR"
    bl _getenv
    ADR x9, dirs
    str x0, [x9]
    str x0, [sp]
    ADR x0, path
    mov x1, #512
    CSTR x2, "rm -rf %s; mkdir -p %s"
    ldr x9, [sp]
    str x9, [sp, #8]
    bl _snprintf
    ADR x0, path
    bl _system
    ADR x9, dirs
    ldr x0, [x9]
    bl _save_init
    IS 0, "the world opens"
    ADR x0, pl
    ADR x1, _lvl_main
    bl _sv_enter
    ADR x0, _lvl_main
    bl _ew_open
    IS 0, "and its entities"
    mov x0, #1234
    mov w1, #0
    bl _gen_init
    ADR x0, pl
    fmov d0, #4.5
    mov x9, #150
    scvtf d1, x9
    fmov d2, #4.5
    bl _player_init
    ADR x0, pl
    mov x1, #0
    mov w2, #GM_CREATIVE
    mov w3, #2
    mov w4, #0
    mov w5, #1
    bl _save_new
    mov w0, #5
    bl _stream_init
    bl settle
    mov w0, #0
    bl state
    ADR x9, _lvl_sim
    stp wzr, wzr, [x9]
    mov w10, #5
    str w10, [x9, #8]
    CSTR x0, "SAME_TICKS"
    bl _getenv
    bl _atoi
    mov w27, w0
    mov w26, #0
1:  ADR x0, _lvl_main
    mov x9, #14000                          ; night, for the monsters
    add x9, x9, x26
    str x9, [x0, #LVL_TIME]
    bl _sv_tick
    ADR x0, _lvl_main
    bl _lvl_tick
    ADR x0, _lvl_main
    bl _bg_tick
    bl settle
    add w26, w26, #1
    mov w9, #250
    udiv w10, w26, w9
    msub w10, w10, w9, w26
    cbnz w10, 2f
    mov w0, w26
    bl state
2:  cmp w26, w27
    b.lo 1b
    CSTR x0, "same"
    bl _t_done
9:  LEAVE
