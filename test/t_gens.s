; Several generators at once (worldgen.s _gen_open, _gen_close and what takes a GEN*). Every chunk must have the blocks, heights,
; biomes, marks and block entities it has when its generator is alone.
;   T_ARG1 seed, T_ARG2 T_ARG3 chunk, T_ARG4 rounds, T_DIR an empty folder for the files of unfinished chunks
.include "test.inc"
.include "parity.inc"
.include "worldgen.inc"
.set THREADS, 6
.set SPOTS, 16                  ; areas of `again`
.set AGAIN, 300
.set N, 25
.set SETS, 4                    ; 0: 5x5, 1: 5x5 forty chunks away, 2: the 9 in the middle of 0, 3: the 24 three away from its middle
.set GJ_GEN, 0
.set GJ_NEXT, 8                 ; u32
.set GJ_DIM, 12
.set GJ_CX, 16
.set GJ_CZ, 20
.set GJ_MODE, 24                ; u32 1: the names without a GEN*, by _dim_here
.set GJ_SET, 28
.set GJ_OUT, 32                 ; u64* hashes
.set GJ_NT, 40                  ; u32
.set GJ_THREADS, 48
.set GJ_SIZE, 48 + THREADS*8
.zerofill __DATA,__bss,spot,SPOTS*12,3
.zerofill __DATA,__bss,jobs,3*GJ_SIZE,4
.zerofill __DATA,__bss,want,3*SETS*N*8,3
.zerofill __DATA,__bss,got,3*SETS*N*8,3
.zerofill __DATA,__bss,gen,3*8,3
.zerofill __DATA,__bss,arg,4*8,3
.zerofill __DATA,__bss,attr,64,4
.zerofill __DATA,__bss,path,1024,3
.section __DATA,__const
.p2align 3
names: .quad Ln1, Ln2, Ln3, Ln4
.section __TEXT,__cstring
Ln1: .asciz "T_ARG1"
Ln2: .asciz "T_ARG2"
Ln3: .asciz "T_ARG3"
Ln4: .asciz "T_ARG4"
.text

.macro PRINT text, a, b=xzr, c=xzr, d=xzr
    mov x9, \a
    mov x10, \b
    mov x11, \c
    mov x12, \d
    sub sp, sp, #32
    stp x9, x10, [sp]
    stp x11, x12, [sp, #16]
    CSTR x0, "\text\n"
    bl _printf
    add sp, sp, #32
.endm

; mix(x0 h, x1 bytes, x2 length) -> h. Leaf
mix:
    MOV64 x3, 0x100000001b3
1:  cmp x2, #8
    b.lo 2f
    ldr x4, [x1], #8
    eor x0, x0, x4
    mul x0, x0, x3
    eor x0, x0, x0, lsr #29
    sub x2, x2, #8
    b 1b
2:  cbz x2, 3f
    ldrb w4, [x1], #1
    eor x0, x0, x4
    mul x0, x0, x3
    sub x2, x2, #1
    b 2b
3:  ret

; hash(chunk*) -> x0
hash:
    ENTER
    mov x19, x0
    MOV64 x0, 0xcbf29ce484222325
    add x1, x19, #CH_HEIGHT
    mov x2, #512+256
    bl mix
    add x1, x19, #CH_BLOCKS
    MOV32 x2, WORLD_H*512
    bl mix
    ldr x9, [x19, #CH_SIDE]
    cbz x9, 1f
    ldr x2, [x9]
    add x1, x9, #8
    bl mix
1:  LEAVE

; coord(GJ*, w1 number) -> w0 x, w1 z, w2 1, or w2 0: no more
coord:
    ldr w9, [x0, #GJ_SET]
    ldp w10, w11, [x0, #GJ_CX]
    mov w2, #1
    cmp w9, #2
    b.eq 2f
    b.hi 3f
    mov w12, #5
    mov w13, #25
    mov w14, #2
0:  cmp w1, w13
    b.hs 9f
    udiv w3, w1, w12
    msub w4, w3, w12, w1
    sub w3, w3, w14
    sub w4, w4, w14
    add w0, w10, w4
    add w1, w11, w3
    ret
2:  mov w12, #3
    mov w13, #9
    mov w14, #1
    b 0b
3:  cmp w1, #24                     ; four sides of six
    b.hs 9f
    mov w12, #6
    udiv w3, w1, w12
    msub w4, w3, w12, w1
    sub w4, w4, #3                  ; -3 to 2 along the side
    mov w5, #-3
4:  cbz w3, 5f                      ; a quarter turn: x, z = -z, x
    neg w6, w5
    mov w5, w4
    mov w4, w6
    sub w3, w3, #1
    b 4b
5:  add w0, w10, w4
    add w1, w11, w5
    ret
9:  mov w2, #0
    ret

; work(GJ*): one thread
work:
    ENTER
    mov x19, x0
    ldr w9, [x19, #GJ_MODE]
    cbz w9, 1f
    ldr w0, [x19, #GJ_DIM]
    bl _dim_as
1:  add x9, x19, #GJ_NEXT
    mov w10, #1
    ldaddal w10, w20, [x9]
    mov x0, x19
    mov w1, w20
    bl coord
    cbz w2, 9f
    mov w24, w0
    mov w25, w1
    bl _chunk_new
    mov x21, x0
    ldr w9, [x19, #GJ_MODE]
    cbnz w9, 2f
    ldr x0, [x19, #GJ_GEN]
    mov x1, x21
    bl _gen_chunk_of
    b 3f
2:  bl _gen_chunk
3:  mov x22, #1                     ; it did not come
    cbz w0, 5f
    mov x0, x21
    bl hash
    mov x22, x0
    tst w20, #7                     ; the biomes of some
    b.ne 5f
    MOV32 x1, WORLD_H*512
    mov x0, #1
    bl _calloc
    mov x23, x0
    ldr w9, [x19, #GJ_MODE]
    cbnz w9, 4f
    ldr x0, [x19, #GJ_GEN]
    mov w1, w24
    mov w2, w25
    mov x3, x23
    bl _gen_biomes_of
    b 41f
4:  mov w0, w24
    mov w1, w25
    mov x2, x23
    bl _gen_biomes
41: mov w9, w0
    mov x0, x22
    mov x22, #2                     ; no biomes
    cbz w9, 42f
    mov x1, x23
    MOV32 x2, WORLD_H*512
    bl mix
    mov x22, x0
42: mov x0, x23
    bl _free
5:  ldr x9, [x19, #GJ_OUT]
    str x22, [x9, w20, uxtw #3]
    mov x0, x21
    bl _chunk_free
    b 1b
9:  mov x0, #0
    LEAVE

; go(w0 dim, w1 set, w2 mode, w3 threads, x4 want or got): starts the chunks of a set in gen[dim]
go:
    ENTER
    ADR x19, jobs
    mov w9, #GJ_SIZE
    umaddl x19, w0, w9, x19
    ADR x9, gen
    ldr x9, [x9, w0, uxtw #3]
    str x9, [x19, #GJ_GEN]
    stp wzr, w0, [x19, #GJ_NEXT]
    stp w2, w1, [x19, #GJ_MODE]
    str w3, [x19, #GJ_NT]
    mov w9, #SETS
    madd w9, w0, w9, w1
    mov w10, #N*8
    umaddl x9, w9, w10, x4
    str x9, [x19, #GJ_OUT]
    ADR x9, arg
    ldr w10, [x9, #8]
    ldr w11, [x9, #16]
    cmp w1, #1
    add w12, w10, #40
    csel w10, w12, w10, eq
    stp w10, w11, [x19, #GJ_CX]
    mov w1, w10
    mov w2, w11
    mov w3, #3
    ldr x0, [x19, #GJ_GEN]
    bl _gen_center_of
    mov w20, #0
1:  add x0, x19, #GJ_THREADS
    add x0, x0, w20, uxtw #3
    ADR x1, attr
    ADR x2, work
    mov x3, x19
    bl _pthread_create
    add w20, w20, #1
    ldr w9, [x19, #GJ_NT]
    cmp w20, w9
    b.lo 1b
    LEAVE
; end(w0 dim): waits for them
end:
    ENTER
    ADR x19, jobs
    mov w9, #GJ_SIZE
    umaddl x19, w0, w9, x19
    mov w20, #0
1:  add x9, x19, #GJ_THREADS
    ldr x0, [x9, w20, uxtw #3]
    mov x1, #0
    bl _pthread_join
    add w20, w20, #1
    ldr w9, [x19, #GJ_NT]
    cmp w20, w9
    b.lo 1b
    LEAVE
; open(w0 dim), shut(w0 dim)
open:
    ENTER
    mov w19, w0
    ADR x9, arg
    ldr x0, [x9]
    mov w1, w19
    CKCALL _gen_open
    ADR x9, gen
    str x0, [x9, w19, uxtw #3]
    cmp x0, #0
    cset x0, ne
    CHECK "a generator opens", x19
    LEAVE
shut:
    ADR x9, gen
    add x9, x9, w0, uxtw #3
    ldr x0, [x9]
    str xzr, [x9]
    b _gen_close
; store(w0 dim): its file. anew(w0 dim): an empty one
anew:
    mov w1, #1
    b 0f
store:
    mov w1, #0
0:  ENTER 32
    mov w19, w0
    mov w20, w1
    CSTR x0, "T_DIR"
    bl _getenv
    stp x0, x19, [sp]
    ADR x0, path
    mov x1, #1024
    CSTR x2, "%s/unfinished%d.bin"
    bl _snprintf
    cbz w20, 1f
    ADR x0, path
    bl _unlink
1:  ADR x9, gen
    ldr x0, [x9, w19, uxtw #3]
    ADR x1, path
    CKCALL _gen_store_of
    cmp w0, #0
    cset x0, eq
    CHECK "its file", x19
    LEAVE
; again(): every open generator makes another order, many times, while they work: those of areas that change their radius
; around the player, in the middle of the player's own, which goes first
again:
    ENTER
    mov w19, #3*AGAIN
1:  mov w9, #3
    udiv w10, w19, w9
    msub w10, w10, w9, w19
    ADR x9, gen
    ldr x0, [x9, w10, uxtw #3]
    cbz x0, 2f
    ADR x1, spot
    ADR x9, arg
    ldr w10, [x9, #8]
    ldr w11, [x9, #16]
    and w9, w19, #1
    add w9, w9, #1
    mov x2, x1
    mov w12, #SPOTS
3:  stp w10, w11, [x2], #8
    str w9, [x2], #4
    subs w12, w12, #1
    b.ne 3b
    mov w2, #SPOTS
    bl _gen_areas_of
2:  mov w0, #20
    bl _usleep
    subs w19, w19, #1
    b.ne 1b
    LEAVE

; same(w0 dim, w1 set): got as want? Then got is cleared
same:
    ENTER
    mov w9, #SETS
    madd w19, w0, w9, w1
    mov w10, #N*8
    ADR x20, want
    umaddl x20, w19, w10, x20
    ADR x21, got
    umaddl x21, w19, w10, x21
    mov w22, #0
    mov w23, #0
1:  ldr x9, [x20], #8
    ldr x10, [x21]
    str xzr, [x21], #8
    cmp x9, x10
    cinc w23, w23, ne
    add w22, w22, #1
    cmp w22, #N
    b.ne 1b
    cmp w23, #0
    cset x0, eq
    add x24, x23, x19, lsl #8       ; 256*(4*dim + set) + how many
    CHECK "the chunks are those of a generator alone", x24
    LEAVE

FN _main
    ENTER 48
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
    ADR x0, attr
    bl _pthread_attr_init
    ADR x0, attr
    mov x1, #0x800000
    bl _pthread_attr_setstacksize
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    cbnz w0, 99f
    bl _jm_init

    ; each alone, a new world for each set. 2 and 3 with the file of unfinished chunks, as together: a mineshaft made anew has
    ; forgotten that it has its spawner (in the game _sg_flush and save.s keep that)
    mov w19, #0
3:  mov w20, #0
4:  mov w0, w19
    bl open
    cbnz w20, 5f
    ADR x9, arg
    ldr x0, [x9]
    mov w1, w19
    bl _gen_open
    cmp x0, #0
    cset x0, eq
    CHECK "a dimension opens once", x19
5:  cmp w20, #2
    b.lo 7f
    mov w0, w19
    b.hi 6f
    bl anew
    b 7f
6:  bl store
7:  mov w0, w19
    mov w1, w20
    mov w2, #0
    mov w3, #4
    ADR x4, want
    bl go
    mov w0, w19
    bl end
    mov w0, w19
    bl shut
    add w20, w20, #1
    cmp w20, #SETS
    b.ne 4b
    ; none of them stale, no two alike
    ADR x9, want
    mov w10, #SETS*N*8
    umaddl x9, w19, w10, x9
    mov w22, #0
    mov w23, #0
6:  ldr x10, [x9], #8
    cmp x10, #2
    cinc w23, w23, ls
    add w22, w22, #1
    cmp w22, #2*N
    b.ne 6b
    cmp w23, #0
    cset x0, eq
    CHECK "alone every chunk comes", x23
    add w19, w19, #1
    cmp w19, #3
    b.ne 3b

    ; together
    mov w19, #0
10: ADR x9, arg
    ldr w9, [x9, #24]
    cmp w19, w9
    b.hs 20f
    mov w9, #3
    udiv w10, w19, w9
    msub w20, w10, w9, w19          ; A
    add w21, w20, #1
    cmp w21, #3
    csel w21, wzr, w21, eq          ; B
    add w22, w21, #1
    cmp w22, #3
    csel w22, wzr, w22, eq          ; C
    and w23, w19, #1
    ADR x24, got
.macro GO dim, set, threads
    mov w0, \dim
    mov w1, #\set
    mov w2, w23
    mov w3, #\threads
    mov x4, x24
    bl go
.endm
.macro DO f, dim
    mov w0, \dim
    bl \f
.endm
    DO open, w20
    GO w20, 0, 2
    DO open, w21                    ; while A works
    GO w21, 0, 3
    ADR x9, gen
    ldr x0, [x9, w21, uxtw #3]
    ADR x9, _dim_place              ; and the level in place
    str w21, [x9]
    bl _gen_use                     ; what A allocates now must not go with B
    DO open, w22
    GO w22, 0, 3
    bl again
    DO end, w21
    DO shut, w21                    ; A and C may still work
    DO end, w20
    GO w20, 1, 6                    ; more workers for A, new structures, since B is gone
    DO open, w21
    GO w21, 1, 4
    ADR x9, gen
    ldr x0, [x9, w22, uxtw #3]
    ADR x9, _dim_place              ; and the level in place
    str w22, [x9]
    bl _gen_use
    bl again
    DO end, w22
    DO shut, w22
    DO end, w20
    DO shut, w20
    DO end, w21
    DO shut, w21
    mov w0, w20
    mov w1, #0
    bl same
    mov w0, w20
    mov w1, #1
    bl same
    mov w0, w21
    mov w1, #0
    bl same
    mov w0, w21
    mov w1, #1
    bl same
    mov w0, w22
    mov w1, #0
    bl same
    add w19, w19, #1
    b 10b

    ; two with files, closed and opened again
20: mov w23, #0
    ADR x24, got
    DO open, #0
    DO open, #1
    DO anew, #0
    DO anew, #1
    GO #0, 2, 2
    GO #1, 2, 2
    DO end, #0
    DO end, #1
    DO shut, #0
    DO shut, #1
    DO open, #1
    DO open, #0
    DO store, #1
    DO store, #0
    GO #0, 3, 3
    GO #1, 3, 3
    DO end, #0
    DO end, #1
    mov w19, #0
21: ADR x9, gen
    ldr x0, [x9, w19, uxtw #3]
    mov x1, sp
    bl _gen_stats_of
    ldr w20, [sp, #24]
    PRINT "dimension %lld: %lld unfinished chunks read back", x19, x20
    cmp w20, #0
    cset x0, ne
    CHECK "its file held some", x19
    mov w0, w19
    mov w1, #2
    bl same
    mov w0, w19
    mov w1, #3
    bl same
    add w19, w19, #1
    cmp w19, #2
    b.ne 21b

    ; who lends, who is meant. 0 and 1 are open, 2 is not
    ADR x9, gen
    ldp x27, x28, [x9]
    mov x0, x27
    bl _gen_lend_of
    mov x20, x1
    ldr x9, [x0, #WT_WG]
    ldr x10, [x27]
    cmp x9, x10
    cset x0, eq
    CHECK "a worker of the one that was asked", xzr
    mov x0, x28
    bl _gen_use
    mov x0, x20
    bl _gen_return
    mov x0, x28
    bl _gen_lend_of
    mov x21, x1
    mov x0, x27
    bl _gen_lend_of                 ; one inside the other
    mov x22, x1
    cmp x22, x20
    cset x0, eq
    CHECK "a worker went back to its own", xzr
    cmp x21, x20
    cset x0, ne
    CHECK "not to the one running by then", xzr
    mov x0, x22
    bl _gen_return
    mov x0, x21
    bl _gen_return
    mov x0, #0
    bl _wa_as
    cmp x0, #0
    cset x0, eq
    CHECK "the thread has no zone left", xzr
    ADR x9, _dim_place
    mov w10, #1
    str w10, [x9]
    bl _gen_world                   ; nobody has said which dimension
    ldr x9, [x28]
    cmp x0, x9
    cset x0, eq
    CHECK "_gen_world: the level in place", xzr
    mov w19, #0
22: mov w0, w19
    bl _dim_as
    bl _gen_world
    mov x20, x0
    ADR x9, gen
    ldr x9, [x9, w19, uxtw #3]
    cbz x9, 23f
    ldr x9, [x9]
23: cmp x20, x9
    cset x0, eq
    CHECK "_gen_world: the one of the dimension", x19
    bl _gen_lend
    mov x20, x1
    ADR x9, gen
    ldr x9, [x9, w19, uxtw #3]
    cbz x9, 24f
    ldr x9, [x9]
    ldr x0, [x0, #WT_WG]
24: cmp x0, x9
    cset x0, eq
    CHECK "_gen_lend: the one of the dimension", x19
    cbz x20, 25f
    mov x0, x20
    bl _gen_return
25: add w19, w19, #1
    cmp w19, #3
    b.ne 22b
    mov w0, #-1
    bl _dim_as
    ADR x9, arg
    ldr x0, [x9]
    mov w1, #0
    bl _gen_init_dim                ; 0 is open beside the running one
    cmp w0, #0
    cset x0, eq
    CHECK "_gen_init_dim refuses what is open", xzr
    bl _gen_world
    ldr x9, [x28]
    cmp x0, x9
    cset x0, eq
    CHECK "and the running one goes on", xzr
    bl _gen_free
    bl _gen_world
    cmp x0, #0
    cset x0, eq
    CHECK "none is running", xzr
    ldr x0, [x27]
    cmp x0, #0
    cset x0, ne
    CHECK "the other one is still open", xzr
    DO shut, #0
    mov w0, #60000                  ; timers that are still on their way
    bl _usleep
99: CSTR x0, "gens"
    bl _t_done
    LEAVE
