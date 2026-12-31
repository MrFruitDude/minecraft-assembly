; Job system: worker threads, four FIFO priority queues, and a finished list for the main thread.
; One mutex guards everything in `jobs`. Workers sleep on one condition variable, and always check
; the queues under the mutex before sleeping, so a wakeup cannot get lost.
.include "macros.inc"
.include "contract.inc"

; Layout of the state block
.set J_MUTEX, 0
.set J_COND, 64
.set J_HEAD, 112                    ; first queued node per priority
.set J_TAIL, 144                    ; last queued node per priority, valid when the head is not NULL
.set J_FREE, 176                    ; unused nodes
.set J_FINHEAD, 184                 ; finished nodes in completion order
.set J_FINTAIL, 192
.set J_PENDING, 200                 ; submitted, not yet polled or dropped
.set J_BLOCKS, 208                  ; allocated node blocks
.set J_RUN, 216                     ; u32: 1 between init and shutdown
.set J_NTHREADS, 220
.set J_THREADS, 224                 ; pthread_t[MAX_THREADS]
.set MAX_THREADS, 64
.set NLEVELS, 4

; A node is a JB record plus a link
.set ND_NEXT, JB_SIZE
.set ND_SIZE, 64
; Nodes come in blocks: 64 bytes of header (next block), then the nodes. Freed only as a whole.
.set BLOCK_NODES, 255
.set BLOCK_SIZE, 64 + BLOCK_NODES*ND_SIZE

.set SC_NPROCESSORS_ONLN, 58
.set QOS_USER_INITIATED, 0x19
.set STACK_BYTES, 0x100000

.section __DATA,__data
.p2align 4
jobs:
    .quad 0x32AAABA7                ; PTHREAD_MUTEX_INITIALIZER
    .zero 56
    .quad 0x3CB0B1BB                ; PTHREAD_COND_INITIALIZER
    .zero 40
    .zero J_THREADS + MAX_THREADS*8 - J_HEAD

; _jobs_init(w0 threads, 0 = CPU count - 2) -> w0 number of workers. Main thread.
; Does nothing when already running.
FN _jobs_init
    ENTER 64                        ; pthread_attr_t
    mov w20, w0
    ADR x19, jobs
    ldr w0, [x19, #J_NTHREADS]
    cbnz w0, 9f
    bl free_blocks                  ; finished jobs of an earlier run that nobody polled
    cmp w20, #0
    b.gt 1f
    mov w0, #SC_NPROCESSORS_ONLN
    bl _sysconf
    sub w20, w0, #2
    cmp w20, #1
    csinc w20, w20, wzr, ge
1:  mov w9, #MAX_THREADS
    cmp w20, w9
    csel w20, w20, w9, lt

    mov x0, x19
    bl _pthread_mutex_lock
    mov w9, #1
    str w9, [x19, #J_RUN]
    mov x0, x19
    bl _pthread_mutex_unlock

    mov x0, sp
    bl _pthread_attr_init
    mov x0, sp
    mov x1, #STACK_BYTES
    bl _pthread_attr_setstacksize
    mov x0, sp
    mov w1, #QOS_USER_INITIATED
    mov w2, #0
    bl _pthread_attr_set_qos_class_np
    ; Start the workers. Fewer than asked for is fine, none is not.
    mov w21, #0
    add x22, x19, #J_THREADS
2:  add x0, x22, w21, uxtw #3
    mov x1, sp
    ADR x2, worker
    mov x3, #0
    bl _pthread_create
    cbnz w0, 3f
    add w21, w21, #1
    cmp w21, w20
    b.lo 2b
3:  mov x0, sp
    bl _pthread_attr_destroy
    str w21, [x19, #J_NTHREADS]
    mov w0, w21
    cbnz w0, 9f
    CSTR x0, "cannot start a worker thread"
    bl _rt_panic
9:  LEAVE

; free_blocks(): forgets every node and frees their memory. No worker may be running.
.p2align 2
free_blocks:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    ADR x19, jobs
    ldr x20, [x19, #J_BLOCKS]
    stp xzr, xzr, [x19, #J_FREE]    ; J_FREE, J_FINHEAD
    stp xzr, xzr, [x19, #J_FINTAIL] ; J_FINTAIL, J_PENDING
    str xzr, [x19, #J_BLOCKS]
1:  cbz x20, 2f
    mov x0, x20
    ldr x20, [x20]
    bl _rt_free
    b 1b
2:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; worker(unused): pthread entry. Everything it keeps across a job is in callee-saved registers.
.p2align 2
worker:
    ENTER
    ADR x19, jobs
    add x20, x19, #J_HEAD
    mov x0, x19
    bl _pthread_mutex_lock
    ; The mutex is held here. Take the first node of the lowest non-empty level.
1:  ldr w9, [x19, #J_RUN]
    cbz w9, 8f
    mov x10, #0
2:  ldr x21, [x20, x10, lsl #3]
    cbnz x21, 3f
    add x10, x10, #1
    cmp x10, #NLEVELS
    b.lo 2b
    add x0, x19, #J_COND
    mov x1, x19
    bl _pthread_cond_wait
    b 1b
3:  ldr x11, [x21, #ND_NEXT]
    str x11, [x20, x10, lsl #3]
    mov x0, x19
    bl _pthread_mutex_unlock

    ldr w0, [x21, #JB_DIM]          ; what it finds by dimension is where it was submitted
    bl _dim_as
    ldp x9, x0, [x21, #JB_FN]
    ldr x1, [x21, #JB_A1]
    blr x9
    str x0, [x21, #JB_RESULT]

    ; Append to the finished list
    mov x0, x19
    bl _pthread_mutex_lock
    str xzr, [x21, #ND_NEXT]
    ldp x9, x10, [x19, #J_FINHEAD]
    add x11, x10, #ND_NEXT
    add x12, x19, #J_FINHEAD
    cmp x9, #0
    csel x11, x12, x11, eq
    str x21, [x19, #J_FINTAIL]
    stlr x21, [x11]                 ; _jobs_poll peeks at the head without the mutex
    b 1b
8:  mov x0, x19
    bl _pthread_mutex_unlock
    mov x0, #0
    LEAVE

; _jobs_submit(fn, a0, a1, tag, w4 priority 0..3) -> 1, or 0 when the workers are stopped (the job
; is dropped). Any thread, also from inside a job.
FN _jobs_submit
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    mov x20, x0
    mov x21, x1
    mov x22, x2
    mov x23, x3
    mov w9, #NLEVELS-1
    cmp w4, w9
    csel w24, w4, w9, ls
    bl _dim_here
    str w0, [sp, #64]
    ADR x19, jobs
    mov x0, x19
    bl _pthread_mutex_lock
    ldr w9, [x19, #J_RUN]
    cbz w9, 8f
    ldr x0, [x19, #J_FREE]
    cbnz x0, 3f

    ; No free node: get a block and chain its nodes
    MOV32 x0, BLOCK_SIZE
    bl _rt_alloc
    ldr x9, [x19, #J_BLOCKS]
    str x9, [x0]
    str x0, [x19, #J_BLOCKS]
    add x0, x0, #64
    mov x9, x0
    mov w10, #BLOCK_NODES-1
2:  add x11, x9, #ND_SIZE
    str x11, [x9, #ND_NEXT]
    mov x9, x11
    subs w10, w10, #1
    b.ne 2b

3:  ldr x9, [x0, #ND_NEXT]
    str x9, [x19, #J_FREE]
    stp x20, x21, [x0, #JB_FN]
    stp x22, x23, [x0, #JB_A1]
    ldr w9, [sp, #64]
    str w9, [x0, #JB_DIM]
    str xzr, [x0, #ND_NEXT]
    ; Append to the queue of its level
    add x9, x19, w24, uxtw #3
    ldr x10, [x9, #J_HEAD]
    ldr x11, [x9, #J_TAIL]
    str x0, [x9, #J_TAIL]
    cbz x10, 4f
    str x0, [x11, #ND_NEXT]
    b 5f
4:  str x0, [x9, #J_HEAD]
5:  ldr x9, [x19, #J_PENDING]
    add x9, x9, #1
    str x9, [x19, #J_PENDING]
    mov x0, x19
    bl _pthread_mutex_unlock
    add x0, x19, #J_COND
    bl _pthread_cond_signal
    mov w0, #1
    b 9f
8:  mov x0, x19
    bl _pthread_mutex_unlock
    mov w0, #0
9:  ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x23, x24, [sp, #48]
    ldp x29, x30, [sp], #80
    ret

; _jobs_poll(JB *out) -> 1 and the job that finished first, or 0. Main thread.
; Still hands out finished jobs after _jobs_shutdown.
FN _jobs_poll
    ADR x9, jobs
    add x9, x9, #J_FINHEAD
    ldar x9, [x9]
    cbnz x9, 1f                     ; nothing finished: skip the mutex
    mov w0, #0
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x20, x0
    ADR x19, jobs
    mov x0, x19
    bl _pthread_mutex_lock
    ; Only this thread removes from the list, so the head is still there
    ldr x9, [x19, #J_FINHEAD]
    ldr x10, [x9, #ND_NEXT]
    str x10, [x19, #J_FINHEAD]
    ldp q0, q1, [x9]
    ldr q2, [x9, #32]
    stp q0, q1, [x20]
    str q2, [x20, #32]
    ldr x10, [x19, #J_FREE]
    str x10, [x9, #ND_NEXT]
    str x9, [x19, #J_FREE]
    ldr x10, [x19, #J_PENDING]
    sub x10, x10, #1
    str x10, [x19, #J_PENDING]
    mov x0, x19
    bl _pthread_mutex_unlock
    mov w0, #1
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _jobs_pending() -> submitted jobs not yet polled (queued, running or finished)
FN _jobs_pending
    ADR x9, jobs
    add x9, x9, #J_PENDING
    ldar x0, [x9]
    ret

; _jobs_shutdown(): lets running jobs finish, drops queued ones and joins the workers. Main thread,
; never from a job. Jobs that finished can still be polled until the next _jobs_init.
FN _jobs_shutdown
    ENTER
    ADR x19, jobs
    mov x0, x19
    bl _pthread_mutex_lock
    str wzr, [x19, #J_RUN]
    mov x0, x19
    bl _pthread_mutex_unlock
    add x0, x19, #J_COND
    bl _pthread_cond_broadcast
    ldr w20, [x19, #J_NTHREADS]
    add x21, x19, #J_THREADS
1:  cbz w20, 2f
    ldr x0, [x21], #8
    mov x1, #0
    bl _pthread_join
    sub w20, w20, #1
    b 1b
2:  str wzr, [x19, #J_NTHREADS]
    ; Drop what is still queued. The nodes go away with their blocks.
    ldr x9, [x19, #J_PENDING]
    mov x10, #0
    add x11, x19, #J_HEAD
3:  ldr x12, [x11, x10, lsl #3]
    str xzr, [x11, x10, lsl #3]
4:  cbz x12, 5f
    ldr x12, [x12, #ND_NEXT]
    sub x9, x9, #1
    b 4b
5:  add x10, x10, #1
    cmp x10, #NLEVELS
    b.lo 3b
    str x9, [x19, #J_PENDING]
    ldr x9, [x19, #J_FINHEAD]
    cbnz x9, 9f
    bl free_blocks
9:  LEAVE
