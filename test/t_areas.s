; _gen_areas (worldgen.s): ground around several players. The chunks around A and around B, each made in a world with a player there
; alone, must come out again when the player stands at A and B is another area, made in turn; and nothing of B without the area.
;   zsh build/t_worldgen/ar.sh SEED AX AZ BX BZ [DIM]       links the real decorator; T_ARG1.. hold the numbers
.include "test.inc"
.include "parity.inc"
.set N, 9
.zerofill __DATA,__bss,want,2*N*8,3
.zerofill __DATA,__bss,arg,6*8,3
.zerofill __DATA,__bss,list,16,3
.text
.irp n, 1, 2, 3, 4, 5, 6
.section __TEXT,__cstring
Ln\n: .asciz "T_ARG\n"
.text
.endr
.section __DATA,__const
.p2align 3
names: .quad Ln1, Ln2, Ln3, Ln4, Ln5, Ln6
.text
; one(w0 area 0 A, 1 B, w1 number) -> x0 chunk or 0
one:
    ENTER
    ADR x9, arg
    add x9, x9, w0, uxtw #4
    ldr w20, [x9, #8]
    ldr w21, [x9, #16]
    mov w9, #3
    udiv w10, w1, w9
    msub w11, w10, w9, w1
    add w20, w20, w11
    sub w20, w20, #1
    add w21, w21, w10
    sub w21, w21, #1
    mov w0, w20
    mov w1, w21
    bl _chunk_new
    mov x19, x0
    bl _gen_chunk
    cbnz w0, 1f
    mov x0, x19
    bl _chunk_free
    mov x19, #0
1:  mov x0, x19
    LEAVE
; open(): a new session of the seed
open:
    ENTER
    ADR x9, arg
    ldr w0, [x9, #40]
    bl _dim_as                      ; what _gen_chunk goes by
    ADR x9, arg
    ldr x0, [x9]
    ldr w1, [x9, #40]
    bl _gen_init_dim
    CHECK "the generator starts", x0
    LEAVE
; at(w0 area): the player stands there
at:
    ADR x9, arg
    add x9, x9, w0, uxtw #4
    ldr w0, [x9, #8]
    ldr w1, [x9, #16]
    mov w2, #3
    b _gen_center
; same(x0 chunk, w1 area, w2 number)
same:
    ENTER
    mov x19, x0
    mov w9, #N
    madd w9, w1, w9, w2
    mov w22, w9
    ADR x10, want
    ldr x20, [x10, w9, uxtw #3]
    cmp x0, #0
    cset w0, ne
    CHECK "with both: a chunk comes", x22
    cbz x19, 9f
    add x0, x19, #CH_BLOCKS
    add x1, x20, #CH_BLOCKS
    MOV32 x2, WORLD_H*512
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "with both: the same blocks as alone", x22
    mov x0, x19
    bl _chunk_free
9:  LEAVE
FN _main
    ENTER
    mov w19, #0
1:  ADR x9, names
    ldr x0, [x9, w19, uxtw #3]
    bl _getenv
    cbz x0, 2f
    mov x1, #0
    mov w2, #10
    bl _strtoll
2:  ADR x9, arg
    str x0, [x9, w19, uxtw #3]
    add w19, w19, #1
    cmp w19, #6
    b.ne 1b
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    cbnz w0, 9f
    bl _jm_init
    mov w20, #0                     ; each alone
3:  bl open
    mov w0, w20
    bl at
    mov w21, #0
4:  mov w0, w20
    mov w1, w21
    bl one
    mov w9, #N
    madd w9, w20, w9, w21
    ADR x10, want
    str x0, [x10, w9, uxtw #3]
    cmp x0, #0
    cset w0, ne
    CHECK "alone: a chunk comes", x21
    add w21, w21, #1
    cmp w21, #N
    b.ne 4b
    bl _gen_free
    add w20, w20, #1
    cmp w20, #2
    b.ne 3b
    bl open                         ; both
    mov w0, #0
    bl at
    mov w0, #1
    mov w1, #4
    bl one
    cmp x0, #0
    cset w0, eq
    CHECK "without the area nothing comes there", xzr
    ADR x0, list
    ADR x9, arg
    ldr w10, [x9, #24]
    ldr w11, [x9, #32]
    mov w12, #3
    stp w10, w11, [x0]
    str w12, [x0, #8]
    mov w1, #1
    bl _gen_areas
    mov w21, #0
5:  mov w0, #1
    mov w1, w21
    bl one
    mov w1, #1
    mov w2, w21
    bl same
    mov w0, #0
    mov w1, w21
    bl one
    mov w1, #0
    mov w2, w21
    bl same
    add w21, w21, #1
    cmp w21, #N
    b.ne 5b
    ADR x0, list
    mov w1, #0
    bl _gen_areas
    mov w0, #1
    mov w1, #4
    bl one
    cmp x0, #0
    cset w0, eq
    CHECK "nor when it is taken away again", xzr
    bl _gen_free
    CSTR x0, "areas"
    bl _t_done
    LEAVE
9:  CSTR x0, "SKIP areas: no pack\n"
    bl _printf
    mov w0, #0
    LEAVE
