; _gen_areas (worldgen.s) with areas that share their places in the table of unfinished chunks: 64 chunks apart, and many of them.
; Every chunk must be the one it is with a player there alone, and nothing may be made twice.
;   zsh build/t_worldgen/far/one.sh SEED X Z [DIM]          links the real decorator; T_ARG1.. hold the numbers
.include "test.inc"
.include "parity.inc"
.set P, 6                       ; places, 9 chunks each
.set JOBS, P*9
.set MANY, 1000
.set S, 12                      ; of MANY: those looked at
.set THREADS, 3
.zerofill __DATA,__bss,want,JOBS*8,3
.zerofill __DATA,__bss,wantm,2*S*8,3
.zerofill __DATA,__bss,arg,4*8,3
.zerofill __DATA,__bss,list,MANY*12,3
.zerofill __DATA,__bss,stats,32,3
.zerofill __DATA,__bss,next,8,3     ; job, and how many differ
.zerofill __DATA,__bss,stop,8,3
.zerofill __DATA,__bss,tids,8*8,3
.section __TEXT,__cstring
.irp n, 1, 2, 3, 4
Ln\n: .asciz "T_ARG\n"
.endr
.section __DATA,__const
.p2align 3
names: .quad Ln1, Ln2, Ln3, Ln4
off: .long 0, 0, 64, 0, 0, 64, -64, 64, 128, 0, 320, -192     ; the player is at the first
.text
; hash(w0 x, w1 z) -> x0 of the chunk's blocks, 0: none came
hash:
    ENTER
    bl _chunk_new
    mov x19, x0
    bl _gen_chunk
    mov x20, #0
    cbz w0, 2f
    mov x20, #1
    add x9, x19, #CH_BLOCKS
    MOV32 x10, WORLD_H*64
    MOV64 x11, 0x9e3779b97f4a7c15
1:  ldr x12, [x9], #8
    eor x20, x20, x12
    mul x20, x20, x11
    ror x20, x20, #29
    subs x10, x10, #1
    b.ne 1b
2:  mov x0, x19
    bl _chunk_free
    mov x0, x20
    LEAVE
; job(w0 number: 9*place + chunk) -> w0 x, w1 z. Leaf
job:
    mov w9, #9
    udiv w10, w0, w9
    msub w11, w10, w9, w0
    ADR x12, off
    add x12, x12, w10, uxtw #3
    ldp w0, w1, [x12]
    ADR x12, arg
    ldr w13, [x12, #8]
    ldr w14, [x12, #16]
    add w0, w0, w13
    add w1, w1, w14
    mov w9, #3
    udiv w10, w11, w9
    msub w11, w10, w9, w11
    add w0, w0, w11
    sub w0, w0, #1
    add w1, w1, w10
    sub w1, w1, #1
    ret
; many(w0 number, w1 layout: 0 all on one place of the table, 1 spread) -> w0 x, w1 z. Leaf
many:
    and w9, w0, #31
    lsr w10, w0, #5
    sub w9, w9, #40                 ; away from the places of `off`
    sub w10, w10, #40
    mov w11, #64
    mov w12, #37
    cmp w1, #0
    csel w11, w11, w12, eq
    ADR x12, arg
    ldr w13, [x12, #8]
    ldr w14, [x12, #16]
    madd w0, w9, w11, w13
    madd w1, w10, w11, w14
    ret
open:
    ENTER
    ADR x19, arg
    ldr w0, [x19, #24]
    bl _dim_as
    ldr x0, [x19]
    ldr w1, [x19, #24]
    bl _gen_init_dim
    CHECK "the generator starts", x0
    LEAVE
; at(w0 place): the player
at:
    ENTER
    mov w9, #9
    mul w0, w0, w9
    add w0, w0, #4
    bl job
    mov w2, #3
    bl _gen_center
    LEAVE
; areas(w0 extra 0 or 1): places 1.., and one more far away on the same place of the table
areas:
    ENTER
    mov w21, w0
    ADR x19, list
    mov w20, #1
1:  mov w9, #9
    mul w0, w20, w9
    add w0, w0, #4
    bl job
    stp w0, w1, [x19], #8
    mov w9, #3
    str w9, [x19], #4
    add w20, w20, #1
    cmp w20, #P
    b.ne 1b
    mov w0, #4
    bl job
    add w0, w0, #64*7
    stp w0, w1, [x19]
    mov w9, #3
    mul w9, w9, w21
    str w9, [x19, #8]
    ADR x0, list
    mov w1, #P
    bl _gen_areas
    LEAVE
; clock() -> x0 us
clock:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, #4
    bl _clock_gettime_nsec_np
    mov x9, #1000
    udiv x0, x0, x9
    ldp x29, x30, [sp], #16
    ret
; worker: the jobs in an order that mixes the places
worker:
    ENTER
    ADR x9, arg
    ldr w0, [x9, #24]
    bl _dim_as
1:  ADR x19, next
    mov w9, #1
    ldaddal w9, w20, [x19]
    cmp w20, #JOBS
    b.hs 9f
    mov w9, #P
    udiv w10, w20, w9
    msub w11, w10, w9, w20
    mov w9, #9
    madd w20, w11, w9, w10
    mov w0, w20
    bl job
    bl hash
    ADR x9, want
    ldr x9, [x9, w20, uxtw #3]
    cmp x0, x9
    cset w9, ne
    add x10, x19, #4
    ldaddal w9, w9, [x10]
    b 1b
9:  mov x0, #0
    LEAVE
; visitor: wants chunks of the extra area, which comes and goes
visitor:
    ENTER
    ADR x9, arg
    ldr w0, [x9, #24]
    bl _dim_as
    ADR x19, stop
    mov w20, #0
1:  ldr w9, [x19]
    cbnz w9, 9f
    mov w0, w20
    bl job
    add w0, w0, #64*7
    bl hash
    add w20, w20, #1
    cmp w20, #9
    csel w20, w20, wzr, lo
    mov w0, #300
    bl _usleep
    b 1b
9:  mov x0, #0
    LEAVE
FN _main
    ENTER 16
    mov w19, #0
1:  ADR x9, names
    ldr x0, [x9, w19, uxtw #3]
    bl _getenv
    cbz x0, 2f
    mov x1, #0
    mov w2, #10
    bl _strtoll
2:  ADR x9, arg
    str x0, [x9, w19, uxtw #3]
    add w19, w19, #1
    cmp w19, #4
    b.ne 1b
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    cbnz w0, 9f
    bl _jm_init
    ; each place alone: the player goes from one to the next
    bl open
    bl clock
    mov x24, x0
    mov w20, #0
3:  mov w0, w20
    bl at
    mov w21, #0
4:  mov w9, #9
    madd w22, w20, w9, w21
    mov w0, w22
    bl job
    bl hash
    ADR x9, want
    str x0, [x9, w22, uxtw #3]
    cmp x0, #0
    cset x0, ne
    CHECK "alone: a chunk comes", x22
    add w21, w21, #1
    cmp w21, #9
    b.ne 4b
    add w20, w20, #1
    cmp w20, #P
    b.ne 3b
    bl clock
    sub x24, x0, x24
    ADR x0, stats
    bl _gen_stats
    ADR x9, stats
    ldp w25, w26, [x9, #8]          ; made, decorations
    bl _gen_free
    ADR x9, want                    ; for the comparison with another build of worldgen.s
    mov w10, #JOBS
    mov x11, #0
41: ldr x12, [x9], #8
    eor x11, x12, x11, ror #7
    subs w10, w10, #1
    b.ne 41b
    CSTR x0, "alone: all chunks %016llx\n"
    sub sp, sp, #16
    str x11, [sp]
    bl _printf
    add sp, sp, #16
    ; one area that goes from place to place
    bl open
    mov w0, #0
    bl at
    mov w20, #9
42: mov w9, #9
    udiv w10, w20, w9
    msub w11, w10, w9, w20
    cbnz w11, 43f
    add w0, w20, #4
    bl job
    ADR x9, list
    stp w0, w1, [x9]
    mov w10, #3
    str w10, [x9, #8]
    mov x0, x9
    mov w1, #1
    bl _gen_areas
43: mov w0, w20
    bl job
    bl hash
    ADR x9, want
    ldr x9, [x9, w20, uxtw #3]
    cmp x0, x9
    cset x0, eq
    CHECK "an area that moved: the chunks are those of a player alone", x20
    add w20, w20, #1
    cmp w20, #JOBS
    b.ne 42b
    bl _gen_free
    ; all at once, in turn
    bl open
    mov w0, #0
    bl at
    mov w0, #0
    bl areas
    bl clock
    mov x23, x0
    mov w20, #0
    mov w27, #0
5:  mov w9, #P
    udiv w10, w20, w9
    msub w11, w10, w9, w20
    mov w9, #9
    madd w22, w11, w9, w10
    mov w0, w22
    bl job
    bl hash
    ADR x9, want
    ldr x9, [x9, w22, uxtw #3]
    cmp x0, x9
    cinc w27, w27, ne
    add w20, w20, #1
    cmp w20, #JOBS
    b.ne 5b
    bl clock
    sub x23, x0, x23
    cmp w27, #0
    cset x0, eq
    CHECK "together: the chunks are those of a player alone", x27
    ADR x0, stats
    bl _gen_stats
    ADR x9, stats
    ldp w21, w22, [x9, #8]
    ldp w28, w20, [x9, #16]
    cmp w21, w25
    cset x0, eq
    CHECK "together: none is made twice", x21
    cmp w22, w26
    cset x0, eq
    CHECK "together: none is decorated twice", x22
    orr w0, w28, w20
    cmp w0, #0
    cset x0, eq
    CHECK "together: none is lost", x28
    CSTR x0, "alone %u protos, %llu us; together %u, %llu us\n"
    sub sp, sp, #32
    stp x25, x24, [sp]
    stp x21, x23, [sp, #16]
    bl _printf
    add sp, sp, #32
    bl _gen_free
    ADR x9, names
    CSTR x0, "FAR_SHORT"            ; the old one takes nine areas at most
    bl _getenv
    cbnz x0, 8f
    ; with threads, while another area on the same place of the table comes and goes
    bl open
    mov w0, #0
    bl at
    mov w0, #1
    bl areas
    ADR x22, tids
    mov w20, #0
6:  add x0, x22, w20, uxtw #3
    mov x1, #0
    ADR x2, worker
    ADR x9, visitor
    cmp w20, #THREADS
    csel x2, x2, x9, ne
    mov x3, #0
    bl _pthread_create
    add w20, w20, #1
    cmp w20, #THREADS + 1
    b.ne 6b
    ADR x21, next
61: mov w0, #700
    bl _usleep
    and w0, w20, #1
    bl areas
    add w20, w20, #1
    ldr w9, [x21]
    cmp w9, #JOBS
    b.lo 61b
    ADR x9, stop
    mov w10, #1
    str w10, [x9]
    mov w0, #0                      ; a visitor that waits must get away
    bl areas
    mov w20, #0
62: ldr x0, [x22, w20, uxtw #3]
    mov x1, #0
    bl _pthread_join
    add w20, w20, #1
    cmp w20, #THREADS + 1
    b.ne 62b
    ldr w20, [x21, #4]
    cmp w20, #0
    cset x0, eq
    CHECK "threads: the chunks are those of a player alone", x20
    bl _gen_free
    ; MANY areas in two layouts
    mov w25, #0
7:  bl open
    bl clock
    mov x24, x0
    mov w20, #0
71: mov w9, #83
    mul w0, w20, w9
    mov w1, w25
    bl many
    mov w21, w0
    mov w22, w1
    mov w2, #2
    bl _gen_center
    mov w0, w21
    mov w1, w22
    bl hash
    mov w9, #S
    madd w9, w25, w9, w20
    ADR x10, wantm
    str x0, [x10, w9, uxtw #3]
    cmp x0, #0
    cset x0, ne
    CHECK "alone: one of many comes", x20
    add w20, w20, #1
    cmp w20, #S
    b.ne 71b
    bl clock
    sub x24, x0, x24
    bl _gen_free
    bl open
    mov w0, #0
    bl at
    mov w20, #0
    ADR x19, list
72: mov w0, w20
    mov w1, w25
    bl many
    stp w0, w1, [x19], #8
    mov w9, #2
    str w9, [x19], #4
    add w20, w20, #1
    cmp w20, #MANY
    b.ne 72b
    bl clock
    mov x23, x0
    ADR x0, list
    mov w1, #MANY
    bl _gen_areas
    mov w20, #0
73: mov w9, #83
    mul w0, w20, w9
    mov w1, w25
    bl many
    bl hash
    mov w9, #S
    madd w9, w25, w9, w20
    ADR x10, wantm
    ldr x9, [x10, w9, uxtw #3]
    cmp x0, x9
    cset x0, eq
    CHECK "one of many is the one of a player alone", x20
    add w20, w20, #1
    cmp w20, #S
    b.ne 73b
    bl clock
    sub x23, x0, x23
    CSTR x0, "%u areas, layout %u: alone %llu us, among them %llu us\n"
    sub sp, sp, #32
    mov w9, #MANY
    stp x9, x25, [sp]
    stp x24, x23, [sp, #16]
    bl _printf
    add sp, sp, #32
    bl _gen_free
    add w25, w25, #1
    cmp w25, #2
    b.ne 7b
8:  CSTR x0, "far"
    bl _t_done
    LEAVE
9:  CSTR x0, "SKIP far: no pack\n"
    bl _printf
    mov w0, #0
    LEAVE
