; Tests for respack.s. Run: python3 -I test/respack_run.py
; (tools/t.sh respack assets font options json  alone checks what happens without any pack.)
; With RP_HOME set this carries out the lines of standard input and prints what comes back; the packs, the lines and the
; right answers are in respack_run.py. RP_HOME/jar stands in for the game's own file.
;   init                   scan   apply  commit  cancel  clear  save  lists
;   select ROW   unselect ROW   move ROW UP(-1)/DOWN(1)
;   read PATH    layers PATH    hides PATH    find PREFIX    size PATH    icon SIDE ROW
;   threads PATH           eight threads read it while the main one applies again
.include "test.inc"
.include "respack.inc"
.zerofill __DATA,__bss,home,8,3
.zerofill __DATA,__bss,opts,8,3
.zerofill __DATA,__bss,line,4096,3
.zerofill __DATA,__bss,stop,4,2
.zerofill __DATA,__bss,odd,4,2
.text
.macro PRINT fmt, a=xzr, b=xzr, c=xzr, d=xzr
    stp \c, \d, [sp, #-16]!
    stp \a, \b, [sp, #-16]!
    CSTR x0, "\fmt"
    bl _printf
    add sp, sp, #32
.endm
.p2align 2
; the stand-in for the jar
jar:
    ENTER 1040
    mov x19, x1
    ADR x9, home
    ldr x9, [x9]
    stp x9, x0, [sp, #-16]!
    add x0, sp, #16
    mov x1, #1024
    CSTR x2, "%s/jar/%s"
    bl _snprintf
    add sp, sp, #16
    mov x0, sp
    add x1, sp, #1024
    bl _rt_read_file
    cbz x0, 1f
    ldr x9, [sp, #1024]
    cbz x19, 1f
    str x9, [x19]
1:  LEAVE

; show(x0 bytes or 0, x1 size): its text and frees it
show:
    ENTER 80
    mov x19, x0
    mov x20, x1
    cbnz x0, 1f
    PRINT " -"
    LEAVE
1:  mov w21, #0
    mov x22, sp
2:  cmp x21, x20
    b.hs 3f
    cmp x21, #60
    b.hs 3f
    ldrb w9, [x19, x21]
    sub w10, w9, #33
    cmp w10, #94
    mov w11, #'?'
    csel w9, w9, w11, lo
    strb w9, [x22, x21]
    add x21, x21, #1
    b 2b
3:  strb wzr, [x22, x21]
    ldrb w9, [x19, x20]             ; the NUL behind it
    cmp w9, #0
    mov x9, #0
    csel x20, x20, x9, eq
    PRINT " %ld:%s", x20, x22
    mov x0, x19
    bl _free
    LEAVE

each:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    PRINT " %s", x1
    ldp x29, x30, [sp], #16
    ret

thread:
    ENTER 16
    mov x19, x0
1:  ADR x9, stop
    ldar w9, [x9]
    cbnz w9, 9f
    mov x0, x19
    mov x1, sp
    bl _rp_read
    cbz x0, 2f
    ldr x1, [sp]
    cbz x1, 2f
    bl _free
    b 1b
2:  ADR x9, odd
    mov w10, #1
    str w10, [x9]
    b 1b
9:  mov x0, #0
    LEAVE

lists:
    ENTER
    mov w19, #0
1:  mov w20, #0
2:  mov w0, w19
    mov w1, w20
    CKCALL _rp_info
    cbz x0, 3f
    ldp w22, w23, [x0, #RI_COMPAT]
    ldp x24, x25, [x0]
    ldr x26, [x0, #RI_DESC]
    sub sp, sp, #48
    stp x24, x25, [sp]
    stp x26, x22, [sp, #16]
    str x23, [sp, #32]
    CSTR x0, " [%s|%s|%s|%d|%d]"
    bl _printf
    add sp, sp, #48
    add w20, w20, #1
    b 2b
3:  mov w0, w19
    CKCALL _rp_count
    cmp w0, w20
    b.eq 4f
    PRINT " count?"
4:  PRINT "\n"
    add w19, w19, #1
    cmp w19, #2
    b.lo 1b
    LEAVE

.macro IS word, to
    mov x0, x19
    CSTR x1, "\word"
    bl _strcmp
    cbz w0, \to
.endm
script:
    ENTER 160
1:  ADR x19, line
    GOT x9, ___stdinp
    ldr x2, [x9]
    mov x0, x19
    mov w1, #4096
    bl _fgets
    cbz x0, 9f
    mov x0, x19
    CSTR x1, "\n"
    bl _strcspn
    strb wzr, [x19, x0]
    PRINT "%s =", x19
    mov x0, x19
    mov w1, #' '
    bl _strchr
    cbz x0, 2f
    strb wzr, [x0], #1
2:  mov x20, x0                     ; what follows the word
    IS "read", Lread
    IS "layers", Llayers
    IS "hides", Lhides
    IS "find", Lfind
    IS "size", Lsize
    IS "icon", Licon
    IS "threads", Lthreads
    IS "lists", Llists
    IS "select", Lselect
    IS "unselect", Lunselect
    IS "move", Lmove
    IS "init", Linit
    IS "scan", Lscan
    IS "apply", Lapply
    IS "commit", Lcommit
    IS "cancel", Lcancel
    IS "clear", Lclear
    IS "save", Lsave
    PRINT " ?"
Lend:
    PRINT "\n"
    b 1b
9:  LEAVE
Lnum:                               ; w0 the answer
    mov w9, w0
    PRINT " %d", x9
    b Lend
Lread:
    mov x0, x20
    mov x1, sp
    CKCALL _rp_read
    ldr x1, [sp]
    bl show
    b Lend
Llayers:
    mov x0, x20
    CKCALL _rp_layers
    mov w22, w0
    mov w21, #0
1:  cmp w21, w22
    b.hs Lend
    mov x0, x20
    mov w1, w21
    mov x2, sp
    CKCALL _rp_layer
    ldr x1, [sp]
    bl show
    add w21, w21, #1
    b 1b
Lhides:
    mov x0, x20
    CKCALL _rp_hides
    b Lnum
Lfind:
    mov x0, x20
    ADR x1, each
    mov x2, #0
    CKCALL _rp_list
    b Lend
Lsize:
    stp xzr, xzr, [sp]
    mov x0, x20
    mov x1, sp
    add x2, sp, #8
    CKCALL _rp_jar_size
    mov w9, w0
    ldr w10, [sp]
    ldr w11, [sp, #8]
    PRINT " %d %d %d", x9, x10, x11
    b Lend
Licon:
    mov x0, x20
    bl _atoi
    mov w21, w0
    add x0, x20, #2
    bl _atoi
    mov w1, w0
    mov w0, w21
    mov x2, sp
    add x3, sp, #8
    CKCALL _rp_icon
    cbz x0, 1f
    bl _free
    ldr w10, [sp]
    ldr w11, [sp, #8]
    PRINT " %dx%d", x10, x11
    b Lend
1:  PRINT " -"
    b Lend
Lthreads:
    mov w21, #0
    ADR x9, stop
    str wzr, [x9]
1:  add x0, sp, w21, uxtw #3
    mov x1, #0
    ADR x2, thread
    mov x3, x20
    bl _pthread_create
    add w21, w21, #1
    cmp w21, #8
    b.lo 1b
    mov w22, #200
2:  bl _rp_apply
    subs w22, w22, #1
    b.ne 2b
    ADR x9, stop
    mov w10, #1
    stlr w10, [x9]
3:  sub w21, w21, #1
    ldr x0, [sp, w21, uxtw #3]
    mov x1, #0
    bl _pthread_join
    cbnz w21, 3b
    ADR x9, odd
    ldr w0, [x9]
    b Lnum
Llists:
    bl lists
    b Lend
Lselect:
    mov x0, x20
    bl _atoi
    CKCALL _rp_select
    b Lnum
Lunselect:
    mov x0, x20
    bl _atoi
    CKCALL _rp_unselect
    b Lnum
Lmove:
    mov x0, x20
    bl _atoi
    mov w21, w0
    mov x0, x20
    mov w1, #' '
    bl _strchr
    bl _atoi
    mov w1, w0
    mov w0, w21
    CKCALL _rp_move
    b Lnum
Linit:
    ADR x0, home
    ldr x0, [x0]
    ADR x1, opts
    ldr x1, [x1]
    CKCALL _rp_init
    b Lnum
Lscan:
    CKCALL _rp_scan
    b Lend
Lapply:
    CKCALL _rp_apply
    mov w21, w0
    CKCALL _rp_active
    cmp w0, w21
    csinv w0, w0, wzr, eq
    b Lnum
Lcommit:
    CKCALL _rp_commit
    b Lnum
Lcancel:
    CKCALL _rp_cancel
    b Lend
Lclear:
    CKCALL _rp_clear
    b Lnum
Lsave:
    bl optpath
    mov x1, x0
    ADR x0, opts
    ldr x0, [x0]
    bl _opt_save
    b Lnum

optpath:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, home
    ldr x9, [x9]
    ADR x0, line
    add x0, x0, #2048
    stp x9, xzr, [sp, #-16]!
    mov x1, #2048
    CSTR x2, "%s/options.txt"
    bl _snprintf
    add sp, sp, #16
    ADR x0, line
    add x0, x0, #2048
    ldp x29, x30, [sp], #16
    ret

.globl _main
.p2align 2
_main:
    ENTER 16
    bl _opt_new
    ADR x9, opts
    str x0, [x9]
    CSTR x0, "RP_HOME"
    bl _getenv
    ADR x9, home
    str x0, [x9]
    cbz x0, 1f
    ADR x9, _rp_jar_fn
    ADR x10, jar
    str x10, [x9]
    bl optpath
    mov x1, x0
    ADR x0, opts
    ldr x0, [x0]
    bl _opt_load
    bl script
    GOT x9, _t_failures
    ldr x0, [x9]
    LEAVE
1:  ; nobody chose anything
    CSTR x0, "/nonexistent"
    ADR x1, opts
    ldr x1, [x1]
    CKCALL _rp_init
    cmp w0, #0
    cset x0, eq
    CHECK "no pack", #0
    ADR x9, _assets_over
    ldr x9, [x9]
    cmp x9, #0
    cset x0, eq
    CHECK "nothing in between", #0
    CSTR x0, "assets/minecraft/none"
    mov x1, sp
    CKCALL _rp_read
    cmp x0, #0
    cset x0, eq
    CHECK "a file nobody has", #0
    CSTR x0, "assets/minecraft/none"
    CKCALL _rp_layers
    cmp w0, #1
    cset x0, eq
    CHECK "one layer, the jar", #0
    CSTR x0, "respack"
    bl _t_done
    LEAVE
