; What the generator holds in memory, per worker: SG_THREADS threads make the same 81 chunks (seed 1234, overworld, around SG_X,
; SG_Z), then the footprint of the process and what is allocated. The difference between two numbers of threads, by their
; difference, is what one worker holds. After _gen_pack: at rest. For docs/OPTIMISE.md, changes nothing.
;   sh test/sg_build.sh t_sgmem; SG_THREADS=8 build/t_sg/t_sgmem
.include "test.inc"
.include "parity.inc"
.include "worldgen.inc"
.set SIDE, 9
.set FLAVOR, 4                          ; <sys/resource.h>: RUSAGE_INFO_V4, ri_phys_footprint at 72, ri_lifetime_max_phys_footprint at 240
.set FOOT, 72
.set PEAK, 240
.zerofill __DATA,__bss,next,4,2
.zerofill __DATA,__bss,at,8,3
.zerofill __DATA,__bss,usage,512,3
.zerofill __DATA,__bss,zone,64,3
.zerofill __DATA,__bss,threads,8*64,3
.zerofill __DATA,__bss,gst,64,3
.text
Lnum:                                   ; x0 name -> x0
    ENTER
    bl _getenv
    cbz x0, 1f
    mov x1, #0
    mov w2, #10
    bl _strtoll
1:  LEAVE
; Ltell(x0 what): footprint and allocated bytes
Ltell:
    ENTER 32
    str x0, [sp]
    bl _getpid
    mov w1, #FLAVOR
    ADR x2, usage
    bl _proc_pid_rusage
    mov x0, #0
    ADR x1, zone
    bl _malloc_zone_statistics
    ADR x9, usage
    ldr x9, [x9, #FOOT]
    ADR x10, zone
    ldr x10, [x10, #8]
    lsr x9, x9, #10
    lsr x10, x10, #10
    stp x9, x10, [sp, #8]
    ADR x9, usage
    ldr x9, [x9, #PEAK]
    lsr x9, x9, #10
    str x9, [sp, #24]
    CSTR x0, "%-28s footprint %8ld KB   allocated %8ld KB   peak %8ld KB\n"
    bl _printf
    LEAVE
.p2align 2
Lthread:
    ENTER
    ADR x19, next
    ADR x20, at
1:  ldaxr w21, [x19]
    add w9, w21, #1
    stlxr w10, w9, [x19]
    cbnz w10, 1b
    cmp w21, #SIDE*SIDE
    b.hs 2f
    mov w9, #SIDE
    udiv w10, w21, w9
    msub w11, w10, w9, w21
    ldp w0, w1, [x20]
    add w0, w0, w11
    add w1, w1, w10
    sub w0, w0, #SIDE/2
    sub w1, w1, #SIDE/2
    bl _chunk_new
    mov x22, x0
    bl _gen_chunk
    CHECK "made", x21
    mov x0, x22
    bl _chunk_free
    b 1b
2:  mov x0, #0
    LEAVE
FN _main
    ENTER 32
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    cbnz w0, 9f
    bl _jm_init
    CSTR x0, "the block table"
    bl Ltell
    mov x0, #1234
    mov w1, #0
    bl _gen_init_dim
    CHECK "a generator", xzr
    CSTR x0, "SG_X"
    bl Lnum
    mov w25, w0
    CSTR x0, "SG_Z"
    bl Lnum
    mov w26, w0
    ADR x9, at
    stp w25, w26, [x9]
    mov w0, w25
    mov w1, w26
    mov w2, #SIDE/2
    bl _gen_center
    CSTR x0, "and the generator's tables"
    bl Ltell
    CSTR x0, "SG_THREADS"
    bl Lnum
    cmp x0, #1
    csinc x24, x0, xzr, hs
    ADR x23, threads
    mov w19, #0
1:  add x0, x23, w19, uxtw #3
    mov x1, #0
    ADR x2, Lthread
    mov x3, #0
    bl _pthread_create
    add w19, w19, #1
    cmp w19, w24
    b.ne 1b
    mov w19, #0
2:  ldr x0, [x23, w19, uxtw #3]
    mov x1, #0
    bl _pthread_join
    add w19, w19, #1
    cmp w19, w24
    b.ne 2b
    str x24, [sp]
    CSTR x0, "%ld threads made 81 chunks\n"
    bl _printf
    CSTR x0, "after them"
    bl Ltell
    ADR x0, gst
    bl _gen_stats
    ADR x9, gst
    ldp w10, w11, [x9]
    stp x10, x11, [sp]
    CSTR x0, "unfinished chunks held: %ld, at most %ld\n"
    bl _printf
    bl _gen_pack
    CSTR x0, "packed, at rest"
    bl Ltell
    bl _gen_free
    CSTR x0, "the generator is gone"
    bl Ltell
9:  CSTR x0, "sgmem"
    bl _t_done
    LEAVE
