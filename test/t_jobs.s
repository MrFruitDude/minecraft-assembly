; Tests for jobs.s. Every wait has a deadline, so a lost wakeup or deadlock shows as a failure.
;   tools/t.sh jobs
.include "test.inc"

.set NORDER, 20000                  ; jobs in the order test
.set NSUM, 50000                    ; jobs in the sum test
.set NPING, 20000                   ; one-at-a-time jobs in the wakeup test
.set NBUSY, 5000                    ; jobs queued when shutting down
.set NCYCLES, 100
.set TREE_DEPTH, 12
.set BIG_STACK, 900*1024

.zerofill __DATA,__bss,gate,8,3     ; job_gate waits until this is nonzero
.zerofill __DATA,__bss,counter,8,3
.zerofill __DATA,__bss,started,8,3
.zerofill __DATA,__bss,total,8,3
.zerofill __DATA,__bss,log,NORDER*8,3
.zerofill __DATA,__bss,polled,NORDER*8,3
.zerofill __DATA,__bss,seen,NSUM,3

; ---- Jobs ----

; Blocks its worker until the gate opens
.text
.p2align 2
job_gate:
    stp x29, x30, [sp, #-16]!
1:  ADR x9, gate
    ldar x9, [x9]
    cbnz x9, 2f
    mov w0, #100
    bl _usleep
    b 1b
2:  mov x0, #0
    ldp x29, x30, [sp], #16
    ret

; Appends a0 to the log. Single worker only. Returns a0 + a1.
.p2align 2
job_log:
    ADR x9, counter
    ldr x10, [x9]
    ADR x11, log
    str x0, [x11, x10, lsl #3]
    add x10, x10, #1
    str x10, [x9]
    add x0, x0, x1
    ret

; Adds a0 to `total` and 1 to `counter`. Returns a0 * a1.
.p2align 2
job_sum:
    ADR x9, total
    ldadd x0, x10, [x9]
    ADR x9, counter
    mov x10, #1
    ldadd x10, x11, [x9]
    mul x0, x0, x1
    ret

; Submits two children until a0 is 0
.p2align 2
job_tree:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    ADR x9, counter
    mov x10, #1
    ldadd x10, x11, [x9]
    cbz x0, 2f
    sub x19, x0, #1
    mov w20, #2
1:  ADR x0, job_tree
    mov x1, x19
    mov x2, #0
    mov x3, #0
    and w4, w19, #3
    bl _jobs_submit
    sub w20, w20, #1
    cbnz w20, 1b
2:  mov x0, #1
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Slow job: counts its start and its end
.p2align 2
job_slow:
    stp x29, x30, [sp, #-16]!
    ADR x9, started
    mov x10, #1
    ldadd x10, x11, [x9]
    mov w0, #200
    bl _usleep
    ADR x9, counter
    mov x10, #1
    ldadd x10, x11, [x9]
    mov x0, #7
    ldp x29, x30, [sp], #16
    ret

; Fills every register the ABI lets a function change, and changes and restores the others.
; Returns a0 ^ a1.
.p2align 2
job_trash:
    ENTER
    eor x0, x0, x1
    MOV64 x1, 0xdeadbeefdeadbeef
    .irp n, 2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,19,20,21,22,23,24,25,26,27,28
    mov x\n, x1
    .endr
    .irp n, 0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31
    dup v\n\().2d, x1
    .endr
    LEAVE

; Uses 900 KB of stack. Returns 1 if sp was aligned, the thread is user-initiated and its stack
; is at least 1 MB.
.p2align 2
job_stack:
    ENTER BIG_STACK
    tst x29, #15
    cset w19, eq
    mov x9, sp                      ; touch every page from the top down
    add x10, x9, #BIG_STACK & ~0xfff
1:  sub x10, x10, #4096
    str xzr, [x10]
    cmp x10, x9
    b.hi 1b
    bl _qos_class_self
    cmp w0, #0x19
    csel w19, w19, wzr, eq
    bl _pthread_self
    bl _pthread_get_stacksize_np
    mov x9, #0x100000
    cmp x0, x9
    cset w0, hs
    and w0, w0, w19
    LEAVE

; ---- Helpers ----

; poll_n(x0 count, x1 fn(const JB*, index) or NULL) -> jobs polled. Gives up after 20 seconds.
.p2align 2
poll_n:
    ENTER JB_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, #0
    bl _rt_time_ns
    MOV64 x9, 20000000000
    add x22, x0, x9
1:  cmp x21, x19
    b.hs 9f
    mov x0, sp
    bl _jobs_poll
    cbz w0, 2f
    cbz x20, 3f
    mov x0, sp
    mov x1, x21
    blr x20
3:  add x21, x21, #1
    b 1b
2:  bl _rt_time_ns
    cmp x0, x22
    b.lo 1b
9:  mov x0, x21
    LEAVE

.p2align 2
reset:
    ADR x9, gate
    str xzr, [x9]
    ADR x9, counter
    str xzr, [x9]
    ADR x9, started
    str xzr, [x9]
    ADR x9, total
    str xzr, [x9]
    ret

; Order test: keep a0, and check every other field. tag = ~a0, a1 = 3 * a0, result = 4 * a0
.p2align 2
visit_order:
    stp x29, x30, [sp, #-16]!
    ldr x9, [x0, #JB_A0]
    ADR x10, polled
    sub x11, x1, #1                 ; job 0 was the gate
    cbz x1, 1f
    str x9, [x10, x11, lsl #3]
    ldr x10, [x0, #JB_FN]
    ADR x11, job_log
    cmp x10, x11
    ldr x10, [x0, #JB_A1]
    add x11, x9, x9, lsl #1
    ccmp x10, x11, #0, eq
    ldr x10, [x0, #JB_TAG]
    mvn x11, x9
    ccmp x10, x11, #0, eq
    ldr x10, [x0, #JB_RESULT]
    lsl x11, x9, #2
    ccmp x10, x11, #0, eq
    cset x0, eq
    CHECK "job record", x9
1:  ldp x29, x30, [sp], #16
    ret

; Sum test: each tag once, result = a0 * 3
.p2align 2
visit_sum:
    stp x29, x30, [sp, #-16]!
    ldr x9, [x0, #JB_TAG]
    ADR x10, seen
    ldrb w11, [x10, x9]
    add w12, w11, #1
    strb w12, [x10, x9]
    ldr x12, [x0, #JB_RESULT]
    add x13, x9, x9, lsl #1
    cmp x12, x13
    ccmp w11, #0, #0, eq
    cset x0, eq
    CHECK "sum result, each tag once", x9
    ldp x29, x30, [sp], #16
    ret

FN _main
    ENTER 64

    ; Before init: nothing to poll, submits are refused
    mov x0, sp
    CKCALL _jobs_poll
    cmp w0, #0
    cset x0, eq
    CHECK "poll before init", #0
    ADR x0, job_sum
    mov w4, #0
    CKCALL _jobs_submit
    mov w19, w0
    CKCALL _jobs_pending
    orr x0, x0, x19
    cmp x0, #0
    cset x0, eq
    CHECK "submit before init is refused", #0

    ; ---- Order. One worker is held at a gate while the queues fill, priorities mixed ----
    mov w0, #1
    CKCALL _jobs_init
    cmp w0, #1
    cset x0, eq
    CHECK "one worker", #0
    ADR x0, job_gate
    mov x1, #0
    mov x2, #0
    mov x3, #0
    mov w4, #0
    CKCALL _jobs_submit
    mov x19, #0
1:  ADR x0, job_log
    mov x1, x19
    add x2, x19, x19, lsl #1
    mvn x3, x19
    and w4, w19, #3
    eor w4, w4, #3                  ; 3, 2, 1, 0, 3, ...
    CKCALL _jobs_submit
    add x19, x19, #1
    mov w9, #NORDER
    cmp x19, x9
    b.lo 1b
    CKCALL _jobs_pending
    mov w9, #NORDER+1
    cmp x0, x9
    cset x0, eq
    CHECK "pending with a full queue", #0
    ADR x9, gate
    mov x10, #1
    stlr x10, [x9]
    mov w0, #NORDER+1
    ADR x1, visit_order
    bl poll_n
    mov w9, #NORDER+1
    cmp x0, x9
    cset x0, eq
    CHECK "order: all polled", x0
    ; Expect i = 3, 7, 11, ... (priority 0), then 2, 6, ..., then 1, 5, ..., then 0, 4, ...
    ADR x20, log
    ADR x21, polled
    mov x19, #0
    mov x22, #3
2:  mov x23, x22
3:  ldr x9, [x20, x19, lsl #3]
    ldr x10, [x21, x19, lsl #3]
    cmp x9, x23
    ccmp x10, x23, #0, eq
    cset x0, eq
    CHECK "run and poll order", x19
    add x19, x19, #1
    add x23, x23, #4
    mov w9, #NORDER
    cmp x23, x9
    b.lo 3b
    sub x22, x22, #1
    tbz x22, #63, 2b
    mov w9, #NORDER
    cmp x19, x9
    cset x0, eq
    CHECK "order: count", x19
    CKCALL _jobs_pending
    cmp x0, #0
    cset x0, eq
    CHECK "nothing pending", #0

    ; A priority out of range counts as 3
    ADR x0, job_sum
    mov x1, #1
    mov x2, #1
    mov w4, #-1
    CKCALL _jobs_submit
    mov x0, #1
    mov x1, #0
    bl poll_n
    cmp x0, #1
    cset x0, eq
    CHECK "priority out of range", #0

    ; ---- A job may change every register, use 900 KB of stack, and runs at the right QoS ----
    mov x19, #0
1:  ADR x0, job_trash
    mov x1, x19
    mov x2, #0x55
    mov x3, #0
    mov w4, #1
    CKCALL _jobs_submit
    add x19, x19, #1
    cmp x19, #100
    b.lo 1b
    mov x20, #0
2:  mov x0, #1
    ADR x1, visit_trash
    bl poll_n
    cmp x0, #1
    cset x0, eq
    CHECK "job that uses all registers", x20
    add x20, x20, #1
    cmp x20, #100
    b.lo 2b
    ADR x0, job_stack
    mov w4, #0
    CKCALL _jobs_submit
    mov x0, #1
    ADR x1, visit_one
    bl poll_n
    cmp x0, #1
    cset x0, eq
    CHECK "stack job ran", #0
    CKCALL _jobs_shutdown

    ; ---- Many workers: sums, and each job exactly once ----
    bl reset
    mov w0, #12
    CKCALL _jobs_init
    cmp w0, #12
    cset x0, eq
    CHECK "twelve workers", #0
    mov w0, #3                      ; a second init changes nothing
    CKCALL _jobs_init
    cmp w0, #12
    cset x0, eq
    CHECK "init twice", #0
    mov x19, #0
1:  ADR x0, job_sum
    mov x1, x19
    mov x2, #3
    mov x3, x19
    and w4, w19, #3
    CKCALL _jobs_submit
    add x19, x19, #1
    MOV32 x9, NSUM
    cmp x19, x9
    b.lo 1b
    MOV32 x0, NSUM
    ADR x1, visit_sum
    bl poll_n
    MOV32 x9, NSUM
    cmp x0, x9
    cset x0, eq
    CHECK "sum: all polled", #0
    ADR x9, total
    ldr x9, [x9]
    MOV64 x10, NSUM*(NSUM-1)/2
    cmp x9, x10
    cset x0, eq
    CHECK "sum: total", x9

    ; ---- Jobs that submit jobs: 2^(depth+1) - 1 of them ----
    bl reset
    ADR x0, job_tree
    mov x1, #TREE_DEPTH
    mov x2, #0
    mov x3, #0
    mov w4, #0
    CKCALL _jobs_submit
    mov w0, #(2 << TREE_DEPTH) - 1
    mov x1, #0
    bl poll_n
    mov w9, #(2 << TREE_DEPTH) - 1
    ADR x10, counter
    ldr x10, [x10]
    cmp x0, x9
    ccmp x10, x9, #0, eq
    cset x0, eq
    CHECK "job tree", x10
    CKCALL _jobs_pending
    cmp x0, #0
    cset x0, eq
    CHECK "job tree: nothing pending", #0

    ; ---- One job at a time: every submit has to wake a sleeping worker ----
    mov x19, #0
1:  ADR x0, job_sum
    mov x1, #1
    mov x2, #1
    mov x3, #0
    mov w4, #2
    CKCALL _jobs_submit
    mov x0, #1
    mov x1, #0
    bl poll_n
    cmp x0, #1
    cset x20, eq
    mov x0, x20
    CHECK "lost wakeup", x19
    cbz x20, 2f
    add x19, x19, #1
    mov w9, #NPING
    cmp x19, x9
    b.lo 1b
2:  CKCALL _jobs_shutdown

    ; ---- Shutdown while busy: running jobs finish, queued ones never run ----
    bl reset
    mov w0, #4
    CKCALL _jobs_init
    mov x19, #0
1:  ADR x0, job_slow
    mov x1, #0
    mov x2, #0
    mov x3, #0
    and w4, w19, #3
    CKCALL _jobs_submit
    add x19, x19, #1
    mov w9, #NBUSY
    cmp x19, x9
    b.lo 1b
    mov w20, #10000                 ; wait until some are running, at most a second or so
2:  mov w0, #100
    bl _usleep
    ADR x9, started
    ldr x9, [x9]
    cmp x9, #8
    b.hs 3f
    subs w20, w20, #1
    b.ne 2b
3:  CKCALL _jobs_shutdown
    ADR x9, started
    ldr x20, [x9]
    ADR x9, counter
    ldr x21, [x9]
    cmp x20, x21
    cset x0, eq
    CHECK "running jobs finished", x20
    mov w9, #NBUSY
    cmp x20, #4
    ccmp x20, x9, #2, hs
    cset x0, lo
    CHECK "some ran, some were dropped", x20
    CKCALL _jobs_pending
    cmp x0, x20
    cset x0, eq
    CHECK "pending is what finished", x0
    ADR x0, job_slow
    mov w4, #0
    CKCALL _jobs_submit
    cmp w0, #0
    cset x0, eq
    CHECK "submit after shutdown is refused", #0
    mov x0, x20
    mov x1, #0
    bl poll_n
    cmp x0, x20
    cset x0, eq
    CHECK "finished jobs can be polled after shutdown", x0
    mov x0, sp
    CKCALL _jobs_poll
    mov w19, w0
    CKCALL _jobs_pending
    orr x0, x0, x19
    cmp x0, #0
    cset x0, eq
    CHECK "empty after shutdown", #0
    mov w0, #5000
    bl _usleep
    ADR x9, started
    ldr x9, [x9]
    cmp x9, x20
    cset x0, eq
    CHECK "nothing runs after shutdown", x9
    CKCALL _jobs_shutdown           ; twice is fine

    ; ---- 100 cycles: drained, stopped with work queued, and stopped at once, in turn ----
    mov x19, #0
1:  bl reset
    mov w0, #8
    CKCALL _jobs_init
    mov w9, #3
    udiv w10, w19, w9
    msub w22, w10, w9, w19
    cmp w22, #2
    b.eq 5f
    mov x20, #0
2:  ADR x0, job_sum
    mov x1, x20
    mov x2, #1
    mov x3, #0
    and w4, w20, #3
    CKCALL _jobs_submit
    add x20, x20, #1
    cmp x20, #300
    b.lo 2b
    cbnz w22, 5f
    mov x0, #300
    mov x1, #0
    bl poll_n
    ADR x9, total
    ldr x9, [x9]
    MOV32 x10, 300*299/2
    cmp x0, #300
    ccmp x9, x10, #0, eq
    cset x0, eq
    CHECK "cycle drained", x19
5:  CKCALL _jobs_shutdown
    ; Leftovers equal the jobs that ran. Leave some unpolled for the next init to clean up.
    CKCALL _jobs_pending
    ADR x9, counter
    ldr x9, [x9]
    mov x10, #300
    cmp w22, #0
    csel x10, x10, xzr, eq
    sub x9, x9, x10
    cmp x0, x9
    cset x0, eq
    CHECK "cycle leftovers", x19
    add x19, x19, #1
    cmp x19, #NCYCLES
    b.lo 1b

    ; ---- Default thread count, and init clears old leftovers ----
    mov w0, #0
    CKCALL _jobs_init
    mov w19, w0
    mov w0, #58                     ; _SC_NPROCESSORS_ONLN
    bl _sysconf
    subs x0, x0, #2
    mov x9, #1
    csel x0, x0, x9, gt
    cmp x0, x19
    cset x0, eq
    CHECK "default thread count", x19
    CKCALL _jobs_pending
    cmp x0, #0
    cset x0, eq
    CHECK "clean after init", #0
    CKCALL _jobs_shutdown

    CSTR x0, "jobs"
    bl _t_done
    LEAVE

; result = a0 ^ a1
.p2align 2
visit_trash:
    stp x29, x30, [sp, #-16]!
    ldp x9, x10, [x0, #JB_A0]
    ldr x11, [x0, #JB_RESULT]
    eor x12, x9, x10
    cmp x11, x12
    cset x0, eq
    CHECK "result of a job that uses all registers", x9
    ldp x29, x30, [sp], #16
    ret

.p2align 2
visit_one:
    stp x29, x30, [sp, #-16]!
    ldr x9, [x0, #JB_RESULT]
    cmp w9, #1
    cset x0, eq
    CHECK "stack, alignment and QoS of a worker", #0
    ldp x29, x30, [sp], #16
    ret
