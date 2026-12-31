; _save_load_proto on unfinished chunks of a real world. Every block must be what _save_load_chunk gives for the same chunk with
; the status "full", which lies 320 chunks farther east; kind, length and CRC-32 of the NBT are those tools/proto_cases.py worked out.
;   python3 tools/proto_cases.py REGION_FOLDER build/t_proto/world
;   PR_WORLD=build/t_proto/world ASFLAGS=-Ibuild/gen TN=proto tools/t.sh save level world blocks pack nbt gfx jmath jobs json rng light mesher
.include "test.inc"
.include "parity.inc"
.text
Lnew:                                   ; w0 x, w1 z -> a chunk whose blocks are all 7
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    MOV32 x0, CH_SIZE
    mov x1, #1
    bl _calloc
    ldp w9, w10, [sp, #16]
    stp w9, w10, [x0, #CH_X]
    add x9, x0, #CH_BLOCKS
    movi v0.8h, #7
    MOV32 w10, WORLD_H*512/32
1:  stp q0, q0, [x9], #32
    subs w10, w10, #1
    b.ne 1b
    ldp x29, x30, [sp], #32
    ret
FN _main
    ENTER 1056
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    cbnz w0, 9f
    CSTR x0, "PR_WORLD"
    bl _getenv
    cbz x0, 9f
    mov x19, x0
    bl _save_init
    cmp w0, #0
    cset x0, eq
    CHECK "the world opens", xzr
    str x19, [sp, #-16]!
    add x0, sp, #48
    mov x1, #1000
    CSTR x2, "%s/cases"
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #32
    add x1, sp, #16
    bl _rt_read_file
    mov x20, x0
    ldr x21, [sp, #16]
    add x21, x20, x21
    mov w22, #0
    mov w26, #0                     ; how many were handed over
1:  cmp x20, x21
    b.hs 7f
    ldp w0, w1, [x20]
    bl Lnew
    mov x23, x0
    mov x9, #-1
    stp x9, x9, [sp]
    mov x1, sp
    CKCALL _save_load_proto
    mov w24, w0
    ldr w9, [x20, #8]
    cmp w0, w9
    cset x0, eq
    CHECK "kind", x22
    cbz w24, 5f
    ldr w9, [x20, #12]
    ldr x10, [sp, #8]
    cmp x9, x10
    cset x0, eq
    CHECK "length of the NBT", x22
    mov x0, #0
    ldr x1, [sp]
    ldr w2, [sp, #8]
    bl _crc32
    ldr w9, [x20, #16]
    cmp w0, w9
    cset x0, eq
    CHECK "the NBT", x22
    ldr x0, [sp]
    bl _free
    ldp w0, w1, [x20]
    add w0, w0, #320
    bl Lnew
    mov x25, x0
    bl _save_load_chunk
    cmp w0, #1
    cset x0, eq
    CHECK "the finished one loads", x22
    add x0, x23, #CH_BLOCKS
    add x1, x25, #CH_BLOCKS
    MOV32 x2, WORLD_H*512
    bl _memcmp
    cmp w0, #0
    cset x0, eq
    CHECK "every block", x22
    ldr x0, [x25, #CH_SIDE]
    bl _free
    ldr x0, [x25, #CH_BIOMES]
    bl _free
    mov x0, x25
    bl _free
    add w26, w26, #1
    b 6f
5:  ldp x9, x10, [sp]               ; nothing was touched
    and x9, x9, x10
    cmn x9, #1
    cset x0, eq
    CHECK "no NBT", x22
    ldrh w9, [x23, #CH_BLOCKS]
    cmp w9, #7
    cset x0, eq
    CHECK "no blocks", x22
6:  mov x0, x23
    bl _free
    add x20, x20, #20
    add w22, w22, #1
    b 1b
7:  str x22, [sp, #-16]!
    str x26, [sp, #8]
    CSTR x0, "proto: %ld cases, %ld handed over\n"
    bl _printf
    add sp, sp, #16
    cmp w26, #80
    cset x0, hi
    CHECK "enough unfinished chunks", x26
    bl _save_close
    CSTR x0, "proto"
    bl _t_done
    LEAVE
9:  CSTR x0, "SKIP proto: no pack or no PR_WORLD\n"
    bl _printf
    mov w0, #0
    LEAVE
