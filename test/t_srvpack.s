; Tests for srvpack.s with respack.s. Run: python3 -I test/srvpack_run.py
; Alone it only checks what holds without any server. With RP_HOME set it carries out the lines of standard input; the
; web server, the packs and the right answers are in srvpack_run.py. Ids are single letters: 16 of them.
;   connect POLICY   local   world - DIR   push ID REQUIRED URL HASH TEXT   pop ID   popall   answer YES   leave
;   ask   settle   wait MS   replies   show   read PATH   select ROW   progress   max BYTES   quiet MS
.include "test.inc"
.include "respack.inc"
.include "srvpack.inc"
.zerofill __DATA,__bss,home,8,3
.zerofill __DATA,__bss,line,40960,3
.zerofill __DATA,__bss,w_id,64,3
.zerofill __DATA,__bss,w_url,36000,3
.zerofill __DATA,__bss,w_hash,256,3
.zerofill __DATA,__bss,w_text,256,3
.zerofill __DATA,__bss,rl,4,2
.zerofill __DATA,__bss,rl_bad,4,2
.zerofill __DATA,__bss,reloads,4,2
.zerofill __DATA,__bss,woken,4,2
.text
.macro PRINT fmt, a=xzr, b=xzr, c=xzr, d=xzr
    stp \c, \d, [sp, #-16]!
    stp \a, \b, [sp, #-16]!
    CSTR x0, "\fmt"
    bl _printf
    add sp, sp, #32
.endm
.macro ON text, to
    ADR x0, line
    CSTR x1, "\text"
    bl _strcmp
    cbz w0, \to
.endm
.p2align 2
nojar:
    mov x0, #0
    ret
wake:
    ADR x9, woken
    mov w10, #1
    str w10, [x9]
    ret

; what rpload.s does, without a game around it. A pack with assets/fail/fail.txt stands for one the models fail with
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
    ADR x9, rl_bad
    ldr w0, [x9]
    str wzr, [x9]
    ret
frame:
    ENTER 16
    bl _srp_tick
    ADR x19, rl
    ldr w9, [x19]
    cbz w9, 9f
    sub w9, w9, #1
    str w9, [x19]
    cbnz w9, 9f
    ADR x9, reloads
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    bl _rp_apply
    ADR x9, _rp_server_bad
    ldr w20, [x9]
    CSTR x0, "assets/fail/fail.txt"
    mov x1, sp
    bl _rp_read
    cmp x0, #0
    cinc w20, w20, ne
    bl _free
    cbz w20, 9f
    mov x0, #0
    mov w1, #0
    bl _rp_server
    bl _rp_apply
    ADR x9, rl_bad
    mov w10, #1
    str w10, [x9]
9:  LEAVE

; ident(x0 out): the id named by the first letter of w_id
ident:
    ADR x9, w_id
    ldrb w9, [x9]
    dup v0.16b, w9
    str q0, [x0]
    ret

FN _main
    ENTER 80
    ADR x9, _rp_jar_fn
    ADR x10, nojar
    str x10, [x9]
    ADR x9, _srp_wake
    ADR x10, wake
    str x10, [x9]
    CSTR x0, "RP_HOME"
    bl _getenv
    cbnz x0, 1f
    CKCALL _srp_tick
    CKCALL _srp_disconnect
    CKCALL _srp_tick
    CKCALL _srp_busy
    cmp w0, #0
    cset x0, eq
    CHECK "nothing to do without a server", #0
    mov x0, #0
    CKCALL _srp_ask
    cmp w0, #0
    cset x0, eq
    CHECK "no question without a server", #0
    mov x0, sp
    CKCALL _srp_reply
    cmn w0, #1
    cset x0, eq
    CHECK "no answer without a server", #0
    CSTR x0, "srvpack"
    bl _t_done
    LEAVE
1:  ADR x9, home
    str x0, [x9]
    ADR x9, _srp_can_ask
    mov w10, #1
    str w10, [x9]
    mov x1, #0
    bl _rp_init
next:
    bl _getchar                     ; the first letter, or the end
    cmn w0, #1
    b.eq quit
    mov w1, w0
    GOT x9, ___stdinp
    ldr x1, [x9]
    bl _ungetc
    ADR x9, line
    ADR x10, w_id
    ADR x11, w_url
    ADR x12, w_hash
    ADR x13, w_text
    strb wzr, [x10]
    strb wzr, [x11]
    strb wzr, [x12]
    strb wzr, [x13]
    sub sp, sp, #48
    stp x9, x10, [sp]
    stp x11, x12, [sp, #16]
    str x13, [sp, #32]
    CSTR x0, "%255[^\t\n]%*1[\t]%63[^\t\n]%*1[\t]%35999[^\t\n]%*1[\t]%255[^\t\n]%*1[\t]%255[^\t\n]"
    bl _scanf
    add sp, sp, #48
2:  bl _getchar
    cmp w0, #10
    ccmn w0, #1, #4, ne
    b.ne 2b
    ON "connect", c_connect
    ON "world", c_world
    ON "push", c_push
    ON "need", c_need
    ON "pop", c_pop
    ON "popall", c_popall
    ON "answer", c_answer
    ON "leave", c_leave
    ON "ask", c_ask
    ON "settle", c_settle
    ON "wait", c_wait
    ON "replies", c_replies
    ON "show", c_show
    ON "read", c_read
    ON "select", c_select
    ON "progress", c_progress
    ON "max", c_max
    ON "quiet", c_quiet
    ADR x9, line
    PRINT "unknown =%s\n", x9
    b next
quit:
    mov w0, #0
    LEAVE
num: ; num() -> w0: w_id as a number
    ADR x0, w_id
    b _atoi
c_connect:
    bl num
    mov w19, w0
    mov x0, sp
    ADR x9, w_id
    mov w10, #0x11
    dup v0.16b, w10
    str q0, [sp]
    mov w0, w19
    ADR x1, w_url
    mov x2, sp
    CKCALL _srp_connect
    b next
c_world:
    ADR x0, w_url
    CKCALL _srp_world
    b next
c_need:
    mov w3, #1
    b 1f
c_push:
    mov w3, #0
1:  mov x0, sp
    bl ident
    mov x0, sp
    ADR x1, w_url
    ADR x2, w_hash
    ADR x4, w_text
    mov x5, #0
2:  ldrb w9, [x4, x5]
    cbz w9, 3f
    add x5, x5, #1
    b 2b
3:  cmp x5, #0
    csel x4, x4, xzr, ne
    CKCALL _srp_push
    b next
c_pop:
    mov x0, sp
    bl ident
    mov x0, sp
    CKCALL _srp_pop
    b next
c_popall:
    mov x0, #0
    CKCALL _srp_pop
    b next
c_answer:
    bl num
    CKCALL _srp_answer
    mov w19, w0
    PRINT "answer =%d\n", x19
    b next
c_leave:
    CKCALL _srp_disconnect
    b next
c_ask:
    mov x0, sp
    add x1, sp, #16
    mov x2, #20
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #32]
    CKCALL _srp_ask
    cbz w0, 1f
    ldp w19, w20, [sp]
    ldr x21, [sp, #8]
    add x22, sp, #16
    PRINT "ask =%d %d %lld %s\n", x19, x20, x21, x22
    b next
1:  PRINT "ask =-\n"
    b next
c_settle:
    mov w19, #6000
1:  bl frame
    ADR x9, rl
    ldr w20, [x9]
    bl _srp_busy
    orr w0, w0, w20
    cbz w0, next
    mov w0, #1000
    bl _usleep
    subs w19, w19, #1
    b.ne 1b
    PRINT "stuck =1\n"
    b next
c_wait:
    bl num
    mov w19, w0
1:  cbz w19, next
    sub w19, w19, #1
    bl frame
    mov w0, #1000
    bl _usleep
    b 1b
c_replies:
    ADR x19, woken
    ldr w20, [x19]
    str wzr, [x19]
    PRINT "replies =%d", x20
1:  mov x0, sp
    CKCALL _srp_reply
    tbnz w0, #31, 2f
    mov w19, w0
    ldrb w20, [sp, #7]
    PRINT " %c%d", x20, x19
    b 1b
2:  PRINT "\n"
    b next
c_show:
    ADR x9, reloads
    ldr w19, [x9]
    bl _rp_active
    mov w20, w0
    PRINT "show =%d %d", x19, x20
    mov w19, #0
1:  mov w0, #1
    mov w1, w19
    bl _rp_info
    cbz x0, 2f
    ldr x20, [x0, #RI_ID]
    ldr w21, [x0, #RI_FLAGS]
    PRINT " %s:%d", x20, x21
    add w19, w19, #1
    b 1b
2:  PRINT "\n"
    b next
c_read:
    ADR x0, w_id
    mov x1, sp
    bl _rp_read
    cbz x0, 1f
    mov x19, x0
    PRINT "read =%s\n", x19
    mov x0, x19
    bl _free
    b next
1:  PRINT "read =-\n"
    b next
c_select:
    bl _rp_scan
    bl num
    bl _rp_select
    bl _rp_commit
    bl _rl_start
    b next
c_progress:
    mov x0, sp
    CKCALL _srp_progress
    cbz w0, 1f
    ldp w19, w20, [sp, #SRG_COUNT]
    ldp w21, w22, [sp, #SRG_FAILED]
    PRINT "progress =%d/%d %d %d", x19, x20, x21, x22
    ldp x19, x20, [sp]
    PRINT " %lld/%lld\n", x19, x20
    b next
1:  PRINT "progress =-\n"
    b next
c_max:
    ADR x0, w_id
    bl _atoll
    ADR x9, _srp_max
    str x0, [x9]
    b next
c_quiet:
    bl num
    scvtf d0, w0
    MOV64 x9, 1000
    scvtf d1, x9
    fdiv d0, d0, d1
    ADR x9, _srp_quiet
    str d0, [x9]
    b next
