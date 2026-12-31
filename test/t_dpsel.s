; t_dpsel.s: drives src/dpsel.s by lines of its input, test/dpsel.py judges what it prints
;   F fresh   O open   S look at the folder again   C agree   X cancel   D drop   P print   s N, u N choose, take off
;   U N, d N one up, one down   I WORLD install   T what _dps_new has, and it is taken   R WORLD ON,ON OFF,OFF re-create ("-" = none)
;   . prints a dot
.include "macros.inc"
.include "respack.inc"
.zerofill __DATA,__bss,tab,8,3
.zerofill __DATA,__bss,line,8,3
.zerofill __DATA,__bss,room,8,3
.zerofill __DATA,__bss,strs,2*8*64,3
.zerofill __DATA,__bss,nstr,8,3
.text
.p2align 2
.macro T i, a=0, b=0
    mov w0, \a
    mov w1, \b
    ADR x9, tab
    ldr x9, [x9]
    ldr x9, [x9, #8*\i]
    blr x9
.endm
.macro SAY fmt, a=xzr, b=xzr, c=xzr, d=xzr
    stp \c, \d, [sp, #-16]!
    stp \a, \b, [sp, #-16]!
    CSTR x0, "\fmt"
    bl _printf
    add sp, sp, #32
.endm
; split(x0 text or 0, w1 list): at its commas
split:
    ENTER 16
    mov w19, w1
    ADR x20, nstr
    str wzr, [x20, w19, uxtw #2]
    cbz x0, 9f
    ldrb w9, [x0]
    cmp w9, #'-'
    b.eq 9f
    str x0, [sp]
1:  mov x0, sp
    CSTR x1, ","
    bl _strsep
    cbz x0, 9f
    ldr w9, [x20, w19, uxtw #2]
    ADR x10, strs
    add x10, x10, w19, uxtw #3
    ubfiz x11, x19, #9, #1
    ADR x10, strs
    add x10, x10, x11
    str x0, [x10, w9, uxtw #3]
    add w9, w9, #1
    str w9, [x20, w19, uxtw #2]
    b 1b
9:  LEAVE
.globl _t_dpsel
_t_dpsel:
    ENTER 32
1:  ADR x0, line
    ADR x1, room
    GOT x2, ___stdinp
    ldr x2, [x2]
    bl _getline
    cmp x0, #0
    b.le 90f
    ADR x9, line
    ldr x19, [x9]
    add x9, x19, x0
    strb wzr, [x9, #-1]
    ldrb w20, [x19]
    add x21, x19, #2                ; what follows
    mov x0, x21
    cmp w20, #'F'
    b.eq 10f
    cmp w20, #'O'
    b.eq 11f
    cmp w20, #'S'
    b.eq 12f
    cmp w20, #'C'
    b.eq 13f
    cmp w20, #'X'
    b.eq 14f
    cmp w20, #'D'
    b.eq 15f
    cmp w20, #'P'
    b.eq 20f
    cmp w20, #'I'
    b.eq 16f
    cmp w20, #'T'
    b.eq 30f
    cmp w20, #'R'
    b.eq 40f
    cmp w20, #'.'
    b.eq 41f
    bl _atoi
    mov w22, w0
    cmp w20, #'s'
    b.eq 17f
    cmp w20, #'u'
    b.eq 18f
    mov w23, #-1
    cmp w20, #'d'
    csinc w23, w23, wzr, ne
    T 7, w22, w23
    b 19f
17: T 5, w22
    b 19f
18: T 6, w22
19: uxtw x9, w0
    SAY "= %d\n", x9
    b 1b
10: bl _dps_fresh
    b 1b
11: bl _dps_open
    bl _dps_on
    uxtw x9, w0
    SAY "on %d\n", x9
    b 1b
12: T 4
    b 1b
13: T 9
    bl _dps_on
    uxtw x9, w0
    SAY "on %d\n", x9
    b 1b
14: T 8
    b 1b
15: bl _dps_drop
    b 1b
16: bl _dps_install
    sxtw x9, w0
    SAY "install %d\n", x9
    b 1b
20: T 0                             ; the folder, then both lists
    SAY "dir %s\n", x0
    mov w23, #0
21: mov w24, #0
22: T 2, w23, w24
    cbz x0, 23f
    ldr x25, [x0, #RI_ID]
    ldp w26, w27, [x0, #RI_COMPAT]
    str x25, [sp]
    ADR x9, tab                     ; its picture
    ldr x9, [x9]
    ldr x9, [x9, #8*3]
    mov w0, w23
    mov w1, w24
    add x2, sp, #16
    add x3, sp, #20
    str xzr, [sp, #16]
    blr x9
    cbz x0, 25f
    bl _free
25: ldr w28, [sp, #16]
    SAY "%d %d %d %d", x23, x26, x27, x28
    SAY " %s\n", x25
    add w24, w24, #1
    b 22b
23: T 1, w23
    cmp w0, w24
    b.eq 24f
    SAY "count is wrong\n"
24: add w23, w23, #1
    cmp w23, #2
    b.lo 21b
    b 1b
30: mov w23, #0
31: mov w24, #0
32: mov w0, w23
    mov w1, w24
    bl _dps_new
    cbz x0, 33f
    SAY "new %d %s\n", x23, x0
    add w24, w24, #1
    b 32b
33: add w23, w23, #1
    cmp w23, #2
    b.lo 31b
    mov w0, #2
    bl _dps_new
    b 1b
40: str x21, [sp]
    mov x0, sp
    CSTR x1, " "
    bl _strsep
    mov x22, x0
    mov x0, sp
    CSTR x1, " "
    bl _strsep
    mov w1, #0
    bl split
    mov x0, sp
    CSTR x1, " "
    bl _strsep
    mov w1, #1
    bl split
    mov x0, x22
    ADR x1, strs
    add x3, x1, #512
    ADR x9, nstr
    ldp w2, w4, [x9]
    bl _dps_recreate
    b 1b
41: SAY ".\n"                     ; the end of an answer
    mov x0, #0
    bl _fflush
    b 1b
90: mov x0, #0
    bl _fflush
    mov w0, #0
    LEAVE
; in place of the game
FN _pku_source
    ADR x9, tab
    str x0, [x9]
    ret
FN _ui_resource_packs
    ret
FN _gui_tr
    ret
FN _toast_system                    ; the kind, the title and the text
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    uxtw x9, w0
    SAY "toast %d %s %s\n", x9, x1, x2
    ldp x29, x30, [sp], #16
    ret
.globl _font_widths
.zerofill __DATA,__common,_font_widths,4096,3
