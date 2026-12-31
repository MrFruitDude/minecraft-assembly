; vterrain.s: noise fill with the real aquifer against the oracle's wg_blocks (stage 0), and time per chunk.
;   tools/t.sh vterrain density noise rng pack
.include "test.inc"
.include "worldgen.inc"
.include "test/wgtest.inc"
.zerofill __DATA,__bss,blocks,98304*2,4
.zerofill __DATA,__bss,sums,3*32,4              ; per dimension {equal, blocks, chunks equal, chunks}
.section __DATA,__const
.p2align 3
rocks: .quad Lr0, Lr1, Lr2
dimn: .quad Ld0, Ld1, Ld2
.section __TEXT,__cstring,cstring_literals
Lr0: .asciz "minecraft:stone"
Lr1: .asciz "minecraft:netherrack"
Lr2: .asciz "minecraft:end_stone"
Ld0: .asciz "overworld"
Ld1: .asciz "nether"
Ld2: .asciz "end"
.text
Linit:
    ret

FN _main
    ENTER 32
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP all: no data pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  mov w19, #0
2:  mov w0, w19
    bl Ttime
    add w19, w19, #1
    cmp w19, #3
    b.ne 2b
    bl Tblocks
    CSTR x0, "vterrain"
    bl _t_done
    LEAVE

; w0 = dimension: 8 x 8 chunks, printing time and what they hold
Ttime:
    ENTER 64
    mov w20, w0
    mov x0, #1234
    mov w1, w20
    bl Lworld
    mov x21, x0
    mov x22, x1
    ADR x9, rocks
    ldr x0, [x9, w20, uxtw #3]
    bl _st_find
    mov w23, w0
    movi d8, #0
    mov x26, #0
    mov x27, #0
    mov x25, #0                     ; fluid blocks
    mov x24, #0
1:  bl _rt_time_ns
    mov x28, x0
    mov x0, x22
    and w1, w24, #7
    lsr w2, w24, #3
    sub w2, w2, #60
    CKCALL _wt_begin
    bl _rt_time_ns
    sub x9, x0, x28
    add x26, x26, x9
    mov x28, x0
    mov x0, x22
    ADR x1, blocks
    mov w2, w23
    CKCALL _vt_fill
    bl _rt_time_ns
    sub x9, x0, x28
    add x27, x27, x9
    ADR x9, blocks
    ldr w10, [x21, #WG_HEIGHT]
    lsl w10, w10, #8
    ldr w11, [x21, #WG_WATER]
    ldr w12, [x21, #WG_LAVA]
2:  ldrh w13, [x9], #2
    cmp w13, w11
    ccmp w13, w12, #4, ne
    cinc x25, x25, eq
    subs w10, w10, #1
    b.ne 2b
    add w24, w24, #1
    cmp w24, #64
    b.ne 1b
    ADR x9, dimn
    ldr x9, [x9, w20, uxtw #3]
    lsr x26, x26, #6
    lsr x27, x27, #6
    lsr x25, x25, #6
    stp x9, x26, [sp]
    stp x27, x25, [sp, #16]
    CSTR x0, "%s: density and aquifer grid %ld ns, fill %ld ns, %ld fluid blocks per chunk\n"
    bl _printf
    LEAVE

Tblocks:
    ENTER 64
    bl Lstates
    cbz w0, 9f
    CSTR x0, "wg_blocks.bin"
    MOV32 w1, 196640
    bl Lfx2
    cbz x0, 9f
    mov x19, x0
    mov x20, x1
    mov x28, #0
1:  ldr w9, [x19, #20]
    cbnz w9, 3f
    ldr x0, [x19]
    ldr w1, [x19, #8]
    bl Lworld
    mov x22, x1
    mov x0, x22
    ldp w1, w2, [x19, #12]
    CKCALL _wt_begin
    ldr w9, [x19, #8]
    ADR x10, rocks
    ldr x0, [x10, w9, uxtw #3]
    bl _st_find
    mov w2, w0
    mov x0, x22
    ADR x1, blocks
    CKCALL _vt_fill
    ADR x0, blocks
    mov x1, x19
    bl Lsame
    ldr w9, [x19, #8]
    ADR x10, sums
    add x10, x10, x9, lsl #5
    ldp x11, x12, [x10]
    add x11, x11, x0
    add x12, x12, x1
    stp x11, x12, [x10]
    ldp x11, x12, [x10, #16]
    cmp w2, #0
    cinc x11, x11, lt
    add x12, x12, #1
    stp x11, x12, [x10, #16]
    mov w23, w2
    tbnz w2, #31, 2f
    ; say where the first ones differ
    cmp x28, #8
    b.ge 2f
    add x28, x28, #1
    ADR x9, blocks
    ldrh w9, [x9, w23, uxtw #1]
    add x10, x19, #32
    ldrh w10, [x10, w23, uxtw #1]
    ADR x11, wg_map
    ldr w10, [x11, w10, uxtw #2]
    ldr w11, [x19, #8]
    ldp w12, w13, [x19, #12]
    sxtw x12, w12
    sxtw x13, w13
    stp x11, x12, [sp]
    stp x13, x23, [sp, #16]
    stp x9, x10, [sp, #32]
    CSTR x0, "  dimension %ld chunk %ld %ld: index %ld is %ld, not %ld\n"
    bl _printf
2:  lsr w0, w23, #31
    CHECK "stage 0", x20
3:  MOV32 w9, 196640
    add x19, x19, x9
    subs x20, x20, #1
    b.ne 1b
    mov w19, #0
4:  ADR x9, dimn
    ldr x9, [x9, w19, uxtw #3]
    ADR x10, sums
    add x10, x10, x19, lsl #5
    ldp x11, x12, [x10]
    ldp x13, x14, [x10, #16]
    stp x9, x11, [sp]
    stp x12, x13, [sp, #16]
    str x14, [sp, #32]
    CSTR x0, "%s stage 0: %ld of %ld blocks match, %ld of %ld chunks whole\n"
    bl _printf
    add w19, w19, #1
    cmp w19, #3
    b.ne 4b
9:  LEAVE
