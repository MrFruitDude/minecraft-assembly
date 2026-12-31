; Helpers of feat_misc.s: exact sin/cos/pow, Java's HashSet<BlockPos> order.
; Run: python3 -I test/feat_pset.py; sh test/t_feat.sh t_feat && build/t_feat/t_feat
; build/fixtures2/f2_math.bin (docs/oracle/features2.md) adds Horizon's own values when it is there.
.include "test.inc"
.include "featpriv.inc"
.set SCRATCH, 1 << 20
.zerofill __DATA,__bss,dw,8192,4        ; a DW with nothing but scratch
.zerofill __DATA,__bss,scratch,SCRATCH,4
.zerofill __DATA,__bss,set,PS_SIZE,4
.zerofill __DATA,__bss,order,16384,4

.section __DATA,__const
.p2align 3
; fn (0 sin, 1 cos), x, Java's result: horizon-core/src/jmath/fdlibm.rs, JDK 25 on aarch64
Lvec:
    .quad 0, 0x404921fcfcc2b2f1, 0x3f0a87e85d5af49d
    .quad 1, 0x3fd33333d22b3d20, 0x3fee921dbcb1c922
    .quad 0, 0xc1262ac2ad35bfa3, 0xbfefbacd8d55fb04
    .quad 1, 0x412136d51041526e, 0x3e3dc3d8bd377c4d
    .quad 0, 0xbfe1b3f7fec43873, 0xbfe0d04fc1a57b1d
    .quad 1, 0x401e6ba3a2f24963, 0x3fcf86e6398c69d5
    .quad 1, 0x400f271ce0981ec5, 0xbfe75bfc80508df7
Lvec_end:
.p2align 3
L43: .quad 0x3ff5555555555555       ; 1.3333333333333333
L23: .quad 0x3fe5555555555555       ; 0.6666666666666666
.text

; x0 = path -> x0 bytes or 0 (prints SKIP), x1 = size
Lload:
    ENTER 16
    mov x19, x0
    mov x1, sp
    bl _rt_read_file
    mov x20, x0
    cbnz x0, 1f
    str x19, [sp]
    CSTR x0, "SKIP %s\n"
    bl _printf
1:  mov x0, x20
    ldr x1, [sp]
    LEAVE

; w0 fn, d0 x -> d0
Lfn:
    stp x29, x30, [sp, #-16]!
    cmp w0, #1
    b.lo 1f
    b.eq 2f
    ADR x9, L43
    ADR x10, L23
    cmp w0, #2
    csel x9, x9, x10, eq
    ldr d1, [x9]
    CKCALL _fj_pow
    b 3f
1:  CKCALL _fj_sin
    b 3f
2:  CKCALL _fj_cos
3:  ldp x29, x30, [sp], #16
    ret

FN _main
    ENTER 32
    ADR x19, Lvec
    mov x20, #0
1:  ldr w0, [x19]
    ldr d0, [x19, #8]
    bl Lfn
    fmov x0, d0
    ldr x1, [x19, #16]
    cmp x0, x1
    cset x0, eq
    CHECK "Java's sin and cos", x20
    add x19, x19, #24
    add x20, x20, #1
    cmp x20, #7
    b.lo 1b

    ; within an ulp of the system's libm over the ranges in use: catches typos before the oracle does
    mov w20, #1
2:  ucvtf d8, w20
    mov w9, #4096
    ucvtf d9, w9
    fdiv d8, d8, d9                 ; 1/4096 .. 8
    mov w21, #0
3:  mov w0, w21
    fmov d0, d8
    bl Lfn
    fmov d10, d0
    fmov d0, d8
    cbz w21, 31f
    cmp w21, #1
    b.eq 32f
    ADR x9, L43
    ADR x10, L23
    cmp w21, #2
    csel x9, x9, x10, eq
    ldr d1, [x9]
    bl _pow
    b 33f
31: bl _sin
    b 33f
32: bl _cos
33: fmov x9, d0
    fmov x10, d10
    subs x9, x9, x10
    cneg x9, x9, mi
    cmp x9, #1
    cset x0, ls
    orr x1, x20, x21, lsl #32
    CHECK "an ulp around libm", x1
    add w21, w21, #1
    cmp w21, #4
    b.lo 3b
    add w20, w20, #1
    cmp w20, #8, lsl #12
    b.ls 2b

    CSTR x0, "build/fixtures2/f2_math.bin"
    bl Lload
    cbz x0, 5f
    mov x19, x0
    mov x9, #24
    udiv x22, x1, x9
    mov x20, #0
4:  ldr w0, [x19]
    ldr d0, [x19, #8]
    bl Lfn
    fmov x0, d0
    ldr x1, [x19, #16]
    cmp x0, x1
    cset x0, eq
    CHECK "Horizon's math", x20
    add x19, x19, #24
    add x20, x20, #1
    cmp x20, x22
    b.lo 4b
    str x22, [sp]
    CSTR x0, "ran  f2_math.bin (%ld values)\n"
    bl _printf
5:
    CSTR x0, "build/t_feat/pset.bin"
    bl Lload
    cbz x0, 9f
    mov x19, x0
    add x23, x0, x1
    mov x24, #0                     ; case
6:  ADR x0, dw
    ADR x9, scratch
    add x10, x9, #SCRATCH
    str x9, [x0, #DW_TMPTOP]
    str x10, [x0, #DW_TMPTOP+8]
    mov x1, x0
    ADR x0, set
    CKCALL _ps_init
    ADR x20, set
    ldr w21, [x19]
    add x19, x19, #8
61: ldp w1, w2, [x19]
    ldr w3, [x19, #8]
    mov x0, x20
    bl _ps_has
    mov w25, w0
    ldp w1, w2, [x19]
    ldr w3, [x19, #8]
    mov x0, x20
    CKCALL _ps_add
    add w0, w0, w25
    cmp w0, #1
    cset x0, eq
    CHECK "add and has agree", x24
    add x19, x19, #12
    subs w21, w21, #1
    b.ne 61b
    ldr w21, [x19], #4
    ldr w0, [x20, #PS_N]
    cmp w0, w21
    cset x0, eq
    CHECK "size", x24
    mov x0, x20
    ADR x1, order
    bl _ps_list
    cmp w0, w21
    cset w25, eq                    ; still in order
    ADR x26, order
62: cbz w21, 63f
    ldp x9, x10, [x26], #16
    ldr x11, [x19]
    ldr w12, [x19, #8]
    cmp x9, x11
    ccmp w10, w12, #0, eq
    csel w25, w25, wzr, eq
    add x19, x19, #12
    sub w21, w21, #1
    b 62b
63: mov w0, w25
    CHECK "Java's order", x24
    add x24, x24, #1
    cmp x19, x23
    b.lo 6b
    str x24, [sp]
    CSTR x0, "ran  pset.bin (%ld sets)\n"
    bl _printf
9:  CSTR x0, "feat"
    bl _t_done
    LEAVE
