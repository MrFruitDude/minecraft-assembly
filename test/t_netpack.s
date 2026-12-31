; net.s with srvpack.s and respack.s: a server that offers resource packs. Run: python3 -I test/netpack_run.py
; RP_HOME: the game's folder. NP_PORT, NP_NAME: whom to join as whom. NP_ANSWER: 1 yes, 0 no, 2 nobody can ask.
; Prints what the player is asked, and why the connection ended.
.include "test.inc"
.include "respack.inc"
.include "srvpack.inc"
.zerofill __DATA,__bss,rl,4,2
.zerofill __DATA,__bss,want,4,2
.text
.macro PRINT fmt, a=xzr, b=xzr, c=xzr
    stp \c, xzr, [sp, #-16]!
    stp \a, \b, [sp, #-16]!
    CSTR x0, "\fmt"
    bl _printf
    add sp, sp, #32
.endm
.p2align 2
nojar:
    mov x0, #0
    ret
FN _rl_start
    ADR x9, rl
    mov w10, #2
    str w10, [x9]
    ret
FN _rl_state
    ADR x9, rl
    ldr w0, [x9]
    ret
FN _rl_server_failed
    mov w0, #0
    ret
number: ; number(x0 name) -> w0
    stp x29, x30, [sp, #-16]!
    bl _getenv
    cbz x0, 1f
    bl _atoi
1:  ldp x29, x30, [sp], #16
    ret
FN _main
    ENTER 176
    ADR x9, _rp_jar_fn
    ADR x10, nojar
    str x10, [x9]
    CSTR x0, "NP_PORT"
    bl number
    mov w20, w0
    cbnz w0, 1f
    CSTR x0, "netpack"
    bl _t_done
    LEAVE
1:  ADR x9, _net_view_distance      ; what the mock looks for
    mov w10, #7
    str w10, [x9]
    CSTR x0, "NP_ANSWER"
    bl number
    mov w21, w0
    cmp w0, #2
    cset w9, ne
    ADR x10, _srp_can_ask
    str w9, [x10]
    CSTR x0, "RP_HOME"
    bl _getenv
    mov x1, #0
    bl _rp_init
    CSTR x0, "NP_NAME"
    bl _getenv
    mov x2, x0
    CSTR x0, "127.0.0.1"
    mov w1, w20
    CKCALL _net_connect
    mov w19, #0                     ; the last question
    mov w22, #20000
2:  CKCALL _srp_tick
    ADR x9, rl
    ldr w10, [x9]
    cbz w10, 3f
    sub w10, w10, #1
    str w10, [x9]
    cbnz w10, 3f
    bl _rp_apply
3:  mov x0, sp
    add x1, sp, #8
    add x2, sp, #16
    CKCALL _net_poll
    cbnz w0, 3b
    add x0, sp, #32
    add x1, sp, #48
    mov x2, #64
    stp xzr, xzr, [sp, #48]
    CKCALL _srp_ask
    cbz w0, 4f
    cmp w0, w19
    b.eq 4f
    mov w19, w0
    ldp w23, w24, [sp, #32]
    ldr x25, [sp, #40]
    PRINT "ask =%d %d %lld ", x23, x24, x25
    add x26, sp, #48
35: cbz x25, 36f
    sub x25, x25, #1
    ldrb w23, [x26], #1
    PRINT "%02x", x23
    b 35b
36: PRINT "\n"
    mov w0, w21
    CKCALL _srp_answer
    cbz w0, 4f
    PRINT "leave =1\n"
    b 5f
4:  bl _net_state
    cmp w0, #5
    b.eq 5f
    mov w0, #1000
    bl _usleep
    subs w22, w22, #1
    b.ne 2b
    PRINT "stuck =1\n"
5:  bl _net_error
    mov x20, x0
    PRINT "end =%s\n", x20
    CKCALL _net_close
    mov w22, #50
6:  bl _srp_tick
    ADR x9, rl
    str wzr, [x9]
    mov w0, #1000
    bl _usleep
    subs w22, w22, #1
    b.ne 6b
    bl _rp_servers
    mov w20, w0
    PRINT "left =%d\n", x20
    mov w0, #0
    LEAVE
