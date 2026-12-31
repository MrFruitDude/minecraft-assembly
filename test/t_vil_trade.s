; Restocking, demand, special prices and the first payment over many days, against Horizon's own Trader:
; build/fixtures2/vil_trade.bin (docs/oracle/villager.md, 2). 64 seeds of 200 steps, four offers.
;   test/vil_replay.sh OBJECTS trade
.include "test.inc"
.include "parity.inc"
.set VILLAGER_DEFS_ONLY, 1
.include "../villager.s"
.set STEPS, 200
.set SEEDS, 64
.set RSIZE, 112
.set N, 4
.zerofill __DATA,__bss,td,TD_SIZE,4
.zerofill __DATA,__bss,ofs,N*OF_SIZE,4
.zerofill __DATA,__bss,rnd,32,3
.section __TEXT,__const
.p2align 2
made:   .long 1, 12, 0x3d4ccccd, 4, 16, 0x3e4ccccd, 20, 3, 0x3d4ccccd, 64, 1, 0x3e4ccccd   ; cost, most uses, multiplier
.text
.globl _vil_trade
_vil_trade:
    ENTER RSIZE + 16
    ; x19 theirs, x20 seed, w21 step, x22 time, w23 records that differ, w24 reputation, w25 hero, w26 should
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    cbz w0, 1f
    CSTR x0, "vil_trade: SKIP, no build/pack/26.4.1.pack"
    bl _puts
    b 91f
1:  CSTR x0, "build/fixtures2/vil_trade.bin"
    add x1, sp, #RSIZE
    bl _rt_read_file
    cbnz x0, 2f
    CSTR x0, "vil_trade: SKIP, no build/fixtures2/vil_trade.bin"
    bl _puts
    b 91f
2:  mov x19, x0
    ldr x9, [sp, #RSIZE]
    MOV64 x10, STEPS*SEEDS*RSIZE
    cmp x9, x10
    cset w0, eq
    CHECK "vil_trade.bin has all its records", 0
    mov w23, #0
    mov x20, #1
3:  ADR x0, rnd
    mov x1, x20
    bl _lr_seed
    ADR x0, td
    mov x1, #TD_SIZE
    bl _bzero
    ADR x0, ofs
    mov x1, #N*OF_SIZE
    bl _bzero
    ADR x9, td
    ADR x10, ofs
    str x10, [x9, #TD_LIST+OL_PTR]
    mov w11, #N
    stp w11, w11, [x9, #TD_LIST+OL_N]
    CSTR x0, "minecraft:emerald"
    bl _item_find
    ADR x10, ofs
    ADR x11, made
    mov w12, #N
4:  ldp w13, w14, [x11], #8
    ldr w15, [x11], #4
    stp w0, w13, [x10, #OF_A+SK_ITEM]
    str w14, [x10, #OF_MAX]
    str w15, [x10, #OF_MULT]
    add x10, x10, #OF_SIZE
    subs w12, w12, #1
    b.ne 4b
    mov x22, #0
    mov w21, #0
5:  mov w9, #10
    udiv w10, w21, w9
    msub w10, w10, w9, w21
    mov w1, #6000
    mov w11, #40000
    cmp w10, #9
    csel w1, w11, w1, eq
    ADR x0, rnd
    bl _lr_bound
    add x22, x22, w0, uxtw
    add x22, x22, #1
    ADR x27, ofs
    mov w28, #N
6:  ldr w1, [x27, #OF_MAX]
    add w1, w1, #1
    ADR x0, rnd
    bl _lr_bound
    ldp w9, w10, [x27, #OF_USES]        ; uses, most
    add w9, w9, w0
    cmp w9, w10
    csel w9, w9, w10, lt
    str w9, [x27, #OF_USES]
    add x27, x27, #OF_SIZE
    subs w28, w28, #1
    b.ne 6b
    ADR x0, td
    mov x1, x22
    mov x9, #24000
    udiv x2, x22, x9
    bl _vil_should_restock
    mov w26, w0
    cbz w0, 7f
    ADR x0, td
    mov x1, x22
    bl _vil_restock
7:  ADR x0, rnd
    mov w1, #151
    bl _lr_bound
    sub w24, w0, #50
    ADR x0, rnd
    mov w1, #3
    bl _lr_bound
    mov w25, #-1
    cbnz w0, 8f
    ADR x0, rnd
    mov w1, #5
    bl _lr_bound
    mov w25, w0
8:  ADR x0, ofs
    mov w1, #N
    mov w2, w24
    mov w3, w25
    bl _vil_prices
    ; ours, as they wrote theirs
    ADR x9, td
    ldr x10, [x9, #TD_LAST]
    ldr x11, [x9, #TD_CHECK]
    ldr w12, [x9, #TD_TODAY]
    stp x22, x10, [sp]
    str x11, [sp, #16]
    stp w12, w26, [sp, #24]
    stp w24, w25, [sp, #32]
    ADR x27, ofs
    add x28, sp, #40
9:  ldr w9, [x27, #OF_USES]
    ldr w10, [x27, #OF_DEMAND]
    ldr w11, [x27, #OF_SPECIAL]
    stp w9, w10, [x28]
    str w11, [x28, #8]
    mov x0, x27
    bl _vil_cost_a
    str w0, [x28, #12]
    add x27, x27, #OF_SIZE
    add x28, x28, #16
    add x9, sp, #104
    cmp x28, x9
    b.lo 9b
    ADR x9, rnd
    ldr x9, [x9]
    str x9, [sp, #104]
    mov x0, sp
    mov x1, x19
    mov x2, #RSIZE
    bl _memcmp
    cbz w0, 12f
    add w23, w23, #1
    cmp w23, #3
    b.hi 12f
    mov w28, #0                         ; the first few, word by word
10: ldr w9, [sp, w28, uxtw #2]
    ldr w10, [x19, w28, uxtw #2]
    cmp w9, w10
    b.eq 11f
    sub sp, sp, #48
    stp x20, x21, [sp]
    stp x28, x9, [sp, #16]
    str x10, [sp, #32]
    CSTR x0, "seed %d step %d word %d: %d, should be %d\n"
    bl _printf
    add sp, sp, #48
11: add w28, w28, #1
    cmp w28, #RSIZE/4
    b.lo 10b
12: add x19, x19, #RSIZE
    add w21, w21, #1
    cmp w21, #STEPS
    b.lo 5b
    add x20, x20, #1
    cmp x20, #SEEDS
    b.ls 3b
    cmp w23, #0
    cset w0, eq
    CHECK "12800 steps of restocking, demand and prices as Horizon's", 0
91: mov x0, #0
    bl _fflush
    CSTR x0, "vil_trade"
    bl _t_done
    LEAVE
