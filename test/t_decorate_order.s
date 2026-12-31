; build/t_decorate/t_decorate_order cx cz distance: the order of decoration (_gen_order of worldgen.s), "x z" a line, for
; test/deco_order.py -o
.include "test.inc"
.zerofill __DATA,__bss,out,300*300*8,3
.text
FN _main
    ENTER 32
    mov x19, x1
    ldr x0, [x19, #8]
    bl _atoi
    mov w20, w0
    ldr x0, [x19, #16]
    bl _atoi
    mov w21, w0
    ldr x0, [x19, #24]
    bl _atoi
    mov w2, w0
    mov w0, w20
    mov w1, w21
    ADR x3, out
    CKCALL _gen_order
    mov w22, w0
    ADR x23, out
1:  cbz w22, 2f
    ldpsw x9, x10, [x23], #8
    sub sp, sp, #16
    stp x9, x10, [sp]
    CSTR x0, "%ld %ld\n"
    bl _printf
    add sp, sp, #16
    sub w22, w22, #1
    b 1b
2:  mov w0, #0
    LEAVE
