; rplang.s for "python3 -I test/respack_run.py lang": the chosen packs of RP_HOME, then for each line of standard input
; "<key>" the text as "<key>=<text>", a line break in it as a tab. A line "!" reads the packs again
.include "test.inc"
.zerofill __DATA,__bss,line,4096,3
.text
.p2align 2
FN _main
    ENTER 32
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    bl _assets_open
    CSTR x0, "options.background.help"
    bl _lang_get
    bl _opt_new
    mov x19, x0
    CSTR x0, "RP_HOME"
    bl _getenv
    bl _chdir
    mov x0, x19
    CSTR x1, "options.txt"
    bl _opt_load
    CSTR x0, "."
    mov x1, x19
    bl _rp_init
    bl _rt_time_ns
    mov x20, x0
    CKCALL _lang_reload
    bl _rt_time_ns
    sub x0, x0, x20
    mov x9, #1000
    udiv x0, x0, x9
    ADR x9, _lang_over
    ldr x9, [x9]
    cmp x9, #0
    cset w9, ne
    stp x0, x9, [sp]
    CSTR x0, "us %lld on %lld\n"
    bl _printf
1:  GOT x9, ___stdinp
    ldr x2, [x9]
    ADR x0, line
    mov w1, #4096
    bl _fgets
    cbz x0, 9f
    ADR x0, line
    mov w1, #'\n'
    bl _strchr
    cbz x0, 2f
    strb wzr, [x0]
2:  ADR x0, line
    ldrb w9, [x0]
    cmp w9, #'!'
    b.ne 3f
    ADR x0, _lang_over
    ldr x20, [x0]
    CSTR x0, "again"
    bl _lang_get
    CKCALL _rp_apply
    CKCALL _lang_reload
    b 1b
3:  CKCALL _lang_get
    CSTR x9, "(null)"
    cmp x0, #0
    csel x20, x9, x0, eq
    ADR x9, line
    str x9, [sp]
    CSTR x0, "%s="
    bl _printf
4:  ldrb w0, [x20], #1
    cbz w0, 5f
    cmp w0, #'\n'
    mov w9, #'\t'
    csel w0, w9, w0, eq
    bl _putchar
    b 4b
5:  mov w0, #'\n'
    bl _putchar
    b 1b
9:  mov w0, #0
    LEAVE
