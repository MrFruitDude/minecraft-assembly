; For the tests of modules that post game events: keeps the first sixteen of them. Needs macros.inc, harness CHECK, ge.inc.
; GEZERO forgets them. GEIS "what", n, GE_x, source register or 0 | 1, state register or #-1, x, y, z checks the nth; the
; registers may not be x9-x13. GECOUNT "what", GE_x, how many were posted of that kind.
.include "ge.inc"
.set GR_SIZE, 48
.zerofill __DATA,__bss,ge_n,4,2
.zerofill __DATA,__bss,ge_rec,16*GR_SIZE,3
.text
.p2align 2
.globl _ge_post
_ge_post:                               ; (LVL*, w1 GE_x, x2 source, x3 owner, w4 state, d0-d2)
    ADR x9, ge_n
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    cmp w10, #16
    b.hs 1f
    ADR x9, ge_rec
    mov w11, #GR_SIZE
    umaddl x9, w10, w11, x9
    stp w1, w4, [x9]
    stp x2, x3, [x9, #8]
    stp d0, d1, [x9, #24]
    str d2, [x9, #40]
1:  mov w0, #0
    ; what a call may change
    mov x1, #-1
    mov x2, #-1
    mov x3, #-1
    mov x4, #-1
    mov x5, #-1
    mov x6, #-1
    mov x7, #-1
    fmov d0, x1
    fmov d1, x1
    fmov d2, x1
    fmov d3, x1
    ret
.macro GEZERO
    ADR x9, ge_n
    str wzr, [x9]
.endm
.macro GEIS what, n, ev, src, state, x, y, z
    ADR x9, ge_n
    ldr w10, [x9]
    cmp w10, #\n
    cset w13, hi
    ADR x9, ge_rec + \n*GR_SIZE
    ldp w10, w11, [x9]
    cmp w10, #\ev
    ccmp w13, #1, #0, eq
    cset w13, eq
    mov w12, \state
    cmp w11, w12
    ccmp w13, #1, #0, eq
    cset w13, eq
    ldp x10, x11, [x9, #8]
    mov x12, \src
    cmp x10, x12
    ccmp x11, #0, #0, eq
    ccmp w13, #1, #0, eq
    cset w13, eq
    ldp d0, d1, [x9, #24]
    ldr d2, [x9, #40]
    ldr d3, 7790f
    ldr d4, 7790f+8
    ldr d5, 7790f+16
    fcmp d0, d3
    fccmp d1, d4, #0, eq
    fccmp d2, d5, #0, eq
    ccmp w13, #1, #0, eq
    cset w0, eq
    b 7791f
    .p2align 3
7790: .double \x, \y, \z
7791:
    CHECK "\what", #0
.endm
.macro GECOUNT what, ev, n
    ADR x9, ge_n
    ldr w9, [x9]
    ADR x10, ge_rec
    mov w12, #0
7792: cbz w9, 7793f
    ldr w11, [x10], #GR_SIZE
    cmp w11, #\ev
    cinc w12, w12, eq
    sub w9, w9, #1
    b 7792b
7793: cmp w12, #\n
    cset w0, eq
    CHECK "\what", #0
.endm
