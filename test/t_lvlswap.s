; Test of _dim_park, _dim_enter and _dim_unpark (dimension.s) with every module of the game but main.s: test/lvljobs.sh builds it.
; What the tables of the modules list is exchanged, whole and nothing else.
.include "test.inc"
.include "parity.inc"
.section __DATA,__const
.p2align 3
tabs: .quad _world_level, _lvl_level, _stream_level, _pg_level, _ew_level, _entsave_level, _blk_level, _bg_level, _sculk_level, _rdr_level, _dragon_level
    .quad _ef_level, 0
secs: .quad "section$start$__DATA$__data", "section$end$__DATA$__data"
    .quad "section$start$__DATA$__bss", "section$end$__DATA$__bss"
    .quad "section$start$__DATA$__common", "section$end$__DATA$__common"
.text
; each(w0 seed, w1 0 write, 1 compare, 2 all are 0) -> w0 words that differ, w1 how many there are
each:
    ADR x9, tabs
    mov w2, #0
    mov w3, #0
    MOV32 w8, 0x9E3779B1
1:  ldr x10, [x9], #8
    cbz x10, 9f
2:  ldr x11, [x10], #8
    cbz x11, 1b
    ldr w12, [x10], #8                      ; and a flag above it
3:  cbz x12, 2b
    sub x12, x12, #4
    add w3, w3, #1
    mul w0, w0, w8
    add w0, w0, #1
    cmp w1, #1
    b.eq 4f
    b.hi 5f
    str w0, [x11], #4
    b 3b
4:  ldr w13, [x11], #4
    cmp w13, w0
    cinc w2, w2, ne
    b 3b
5:  ldr w13, [x11], #4
    cmp w13, #0
    cinc w2, w2, ne
    b 3b
9:  mov w0, w2
    mov w1, w3
    ret

FN _main
    ENTER 32
    ADR x19, _dim_place
    ADR x20, _lvl_main
    mov w0, #1
    bl _dim_enter
    ldr w9, [x19]
    cmn w0, #1
    ccmp w9, #0, #0, eq
    cset w0, eq
    CHECK "no level aside: nothing happens", #0
    mov w0, #0
    bl _dim_park
    mov w21, w0
    mov w0, #3
    bl _dim_park
    and w21, w21, w0
    cmn w21, #1
    cset w0, eq
    CHECK "none for the dimension in place or a fourth", #0
    mov w0, #1
    bl _dim_park
    mov w21, w0
    mov w0, #1
    bl _dim_park
    orr w0, w0, w21
    cmp w0, #0
    cset w0, eq
    CHECK "an empty one, asked for twice", #0

    ldr x22, [x20, #LVL_MINY]
    mov w0, #7
    mov w1, #0
    bl each
    mov w23, w1                             ; words
    mov w0, #1
    bl _dim_enter
    ldr w9, [x19]
    cmp w0, #0
    ccmp w9, #1, #0, eq
    cset w0, eq
    CHECK "the other one is in place", #0
    mov w1, #2
    bl each
    cmp w0, #0
    ldr x9, [x20, #LVL_MINY]
    ccmp x9, x22, #0, eq
    cset w0, eq
    CHECK "empty, and the lowest block and height as before", #0
    mov w0, #99
    mov w1, #0
    bl each
    mov w0, #0
    bl _dim_enter
    mov w21, w0
    mov w0, #7
    mov w1, #1
    bl each
    cmp w0, #0
    ccmp w21, #1, #0, eq
    cset w0, eq
    CHECK "back: every word of the first", #0
    mov w0, #1
    bl _dim_enter
    mov w0, #99
    mov w1, #1
    bl each
    cmp w0, #0
    cset w0, eq
    CHECK "and every word of the second", #0

    ; there and back changes nothing in the whole program
    mov w24, #0
    mov w25, #0
1:  ADR x9, secs
    add x9, x9, x24, lsl #4
    ldp x26, x27, [x9]
    sub x27, x27, x26
    mov x0, x27
    bl _malloc
    mov x28, x0
    mov x1, x26
    mov x2, x27
    bl _memcpy
    mov w0, #0
    bl _dim_enter
    mov w0, #1
    bl _dim_enter
    mov x0, x28
    mov x1, x26
    mov x2, x27
    bl _memcmp
    orr w25, w25, w0
    mov x0, x28
    bl _free
    add w24, w24, #1
    cmp w24, #3
    b.ne 1b
    cmp w25, #0
    cset w0, eq
    CHECK "there and back: no other variable is different", #0

    bl _rt_time_ns
    mov x24, x0
    mov w25, #1000
2:  mov w0, #0
    bl _dim_enter
    mov w0, #1
    bl _dim_enter
    subs w25, w25, #1
    b.ne 2b
    bl _rt_time_ns
    sub x9, x0, x24
    mov x10, #1000
    udiv x9, x9, x10
    lsl w10, w23, #2
    stp x10, x9, [sp]
    CSTR x0, "  %d bytes, there and back %d ns\n"
    bl _printf
    mov w0, #1
    bl _dim_unpark
    mov w0, #0
    bl _dim_unpark
    mov w0, #0
    bl _dim_enter
    cmn w0, #1
    cset w0, eq
    CHECK "its memory is gone, and it with it", #0
    CSTR x0, "lvlswap"
    bl _t_done
    LEAVE
