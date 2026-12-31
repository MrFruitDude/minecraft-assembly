; t_recreate.s: _rc_read of src/recreate.s on the folders named as arguments: prints what it found. test/recreate.py judges
.include "macros.inc"
.include "recreate.inc"
.zerofill __DATA,__bss,out,RC_SIZE,4
.zerofill __DATA,__bss,vals,512,3
.text
.p2align 2
.globl _t_recreate
_t_recreate:
    ENTER 80
    mov w19, w0
    mov x20, x1
1:  add x20, x20, #8
    subs w19, w19, #1
    b.le 9f
    ldr x0, [x20]
    ADR x1, out
    ADR x2, vals
    bl _rc_read
    ADR x21, out
    ldr x9, [x20]
    stp x9, x0, [sp]
    ldpsw x9, x10, [x21, #RC_MODE]
    stp x9, x10, [sp, #16]
    ldpsw x9, x10, [x21, #RC_CHEATS]
    stp x9, x10, [sp, #32]
    ldpsw x9, x10, [x21, #RC_STRUCT]
    stp x9, x10, [sp, #48]
    add x9, x21, #RC_SEED
    add x10, x21, #RC_NAME
    stp x9, x10, [sp, #64]
    CSTR x0, "W\t%s\t%d\t%d\t%d\t%d\t%d\t%d\t%d\t%s\t%s\n"
    bl _printf
    bl _rule_count
    mov w22, w0
    mov w23, #0
2:  mov w0, w23
    bl _rule_info
    ldr x9, [x0]
    ldr w10, [x0, #16]
    ADR x11, vals
    ldrsw x11, [x11, w23, uxtw #2]
    ldrsw x12, [x0, #20]
    ldrsw x13, [x0, #28]
    stp x9, x10, [sp]
    stp x11, x12, [sp, #16]
    str x13, [sp, #32]
    CSTR x0, "R\t%s\t%d\t%d\t%d\t%d\n"
    bl _printf
    add w23, w23, #1
    cmp w23, w22
    b.lo 2b
    b 1b
9:  mov w0, #0
    LEAVE
FN _lang_get                        ; netbuf.s has words to look up; none are needed here
    mov x0, #0
    ret
