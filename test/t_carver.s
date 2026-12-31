; carver.s and whole chunks: the carving mask (wg_mask), finished blocks (wg_blocks stage 3), fluid updates (wg_post)
; and the top of the world (wg_heights) against the oracle, and the time for one chunk from nothing.
;   tools/t.sh carver climate surface vterrain density noise rng jmath pack json
.include "test.inc"
.include "parity.inc"
.include "worldgen.inc"
.include "test/wgtest.inc"
.include "test/wgbiome.inc"
.zerofill __DATA,__bss,blocks,98304*2,4
.zerofill __DATA,__bss,marks,12288,4
.zerofill __DATA,__bss,mask,12288,4
.zerofill __DATA,__bss,sums,3*32,4              ; per dimension {equal, all, chunks equal, chunks}
.section __DATA,__const
.p2align 3
dimn: .quad Ld0, Ld1, Ld2
.section __TEXT,__cstring,cstring_literals
Ld0: .asciz "overworld"
Ld1: .asciz "nether"
Ld2: .asciz "end"
.text
Linit:
    ENTER
    mov x19, x0
    bl Lclimate
    mov x0, x19
    CKCALL _sf_init
    mov x0, x19
    CKCALL _cv_init
    LEAVE

FN _main
    ENTER 32
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP all: no data pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  bl _jm_init
    mov w19, #0
2:  mov w0, w19
    bl Ttime
    add w19, w19, #1
    cmp w19, #4
    b.ne 2b
    bl Tmake
    bl Tthreads
    bl Tmask
    bl Tblocks
    bl Tpost
    bl Theights
    CSTR x0, "carver"
    bl _t_done
    LEAVE

; x0 = seed, w1 dimension, w2 cx, w3 cz: fills mask, blocks and marks -> x0 WG*
Lchunk:
    ENTER
    mov w20, w2
    mov w21, w3
    bl Lworld
    mov x19, x0
    mov x22, x1
    mov x0, x22
    mov w1, w20
    mov w2, w21
    ADR x3, blocks
    ADR x4, marks
    ADR x5, mask
    CKCALL _wg_chunk
    mov x0, x19
    LEAVE

Ttime:
    ENTER 64
    mov w20, w0
    mov w23, #60
    cmp w0, #3                     ; 3 = the end again, chunks of the main island
    csel w23, wzr, w23, eq
    mov w9, #2
    csel w20, w9, w20, eq
    movi d8, #0
    mov x24, #0
    mov x25, #0
    mov x26, #0
    mov x27, #0
    mov x0, #1234
    mov w1, w20
    bl Lworld
    mov x22, x1
1:  and w9, w24, #7
    lsr w10, w24, #3
    sub w10, w10, w23
    bl _rt_time_ns
    mov x28, x0
    mov x0, x22
    and w1, w24, #7
    lsr w2, w24, #3
    sub w2, w2, w23
    ADR x3, mask
    CKCALL _cv_mask
    add x27, x27, x0
    bl _rt_time_ns
    sub x9, x0, x28
    add x25, x25, x9
    bl _rt_time_ns
    mov x28, x0
    mov x0, #1234
    mov w1, w20
    and w2, w24, #7
    lsr w3, w24, #3
    sub w3, w3, w23
    bl Lchunk
    bl _rt_time_ns
    sub x9, x0, x28
    add x26, x26, x9
    add w24, w24, #1
    cmp w24, #64
    b.ne 1b
    ADR x9, dimn
    ldr x9, [x9, w20, uxtw #3]
    lsr x25, x25, #6
    lsr x26, x26, #6
    lsr x27, x27, #6
    stp x9, x25, [sp]
    stp x27, x26, [sp, #16]
    CSTR x0, "%s: carving mask %ld ns (%ld blocks), whole chunk %ld ns\n"
    bl _printf
    LEAVE

; adds to the dimension w0's sums: x1 equal, x2 all
Lsum:
    ADR x10, sums
    add x10, x10, x0, lsl #5
    ldp x11, x12, [x10]
    add x11, x11, x1
    add x12, x12, x2
    stp x11, x12, [x10]
    ldp x11, x12, [x10, #16]
    cmp x1, x2
    cinc x11, x11, eq
    add x12, x12, #1
    stp x11, x12, [x10, #16]
    ret
; x0 = title: prints the sums and clears them
Lsums:
    ENTER 64
    mov x20, x0
    mov w19, #0
1:  ADR x10, sums
    add x10, x10, x19, lsl #5
    ldp x11, x12, [x10]
    ldp x13, x14, [x10, #16]
    stp xzr, xzr, [x10]
    stp xzr, xzr, [x10, #16]
    ADR x9, dimn
    ldr x9, [x9, w19, uxtw #3]
    cbz x14, 2f
    stp x20, x9, [sp]
    stp x11, x12, [sp, #16]
    stp x13, x14, [sp, #32]
    CSTR x0, "%s, %s: %ld of %ld match, %ld of %ld chunks whole\n"
    bl _printf
2:  add w19, w19, #1
    cmp w19, #3
    b.ne 1b
    LEAVE

Tmask:
    ENTER
    CSTR x0, "wg_mask.bin"
    mov x1, #12320
    bl Lfx2
    cbz x0, 9f
    mov x19, x0
    mov x20, x1
1:  ldr x0, [x19]
    ldr w1, [x19, #8]
    bl Lworld
    mov x0, x1
    ldp w1, w2, [x19, #12]
    ADR x3, mask
    CKCALL _cv_mask
    ldr w9, [x19, #24]
    lsl w9, w9, #5
    ADR x10, mask
    add x11, x19, #32
    mov x1, #0
    lsl x2, x9, #3
2:  ldr x12, [x10], #8
    ldr x13, [x11], #8
    eor x12, x12, x13
    fmov d0, x12
    cnt v0.8b, v0.8b
    addv b0, v0.8b
    fmov w12, s0
    add x1, x1, x12
    subs w9, w9, #8
    b.ne 2b
    sub x1, x2, x1
    cmp x1, x2
    cset w21, eq
    ldr w0, [x19, #8]
    bl Lsum
    mov w0, w21
    CHECK "carving mask", x20
    mov w9, #12320
    add x19, x19, x9
    subs x20, x20, #1
    b.ne 1b
    CSTR x0, "carving mask"
    bl Lsums
9:  LEAVE

Tblocks:
    ENTER 80
    bl Lstates
    cbz w0, 9f
    CSTR x0, "wg_blocks.bin"
    MOV32 w1, 196640
    bl Lfx2
    cbz x0, 9f
    mov x19, x0
    mov x20, x1
    mov x28, #0
1:  ldr w9, [x19, #20]
    cmp w9, #3
    b.ne 3f
    ldr x0, [x19]
    ldp w1, w2, [x19, #8]
    ldr w3, [x19, #16]
    bl Lchunk
    ADR x0, blocks
    mov x1, x19
    bl Lsame
    mov w23, w2
    mov x2, x1
    mov x1, x0
    ldr w0, [x19, #8]
    bl Lsum
    tbnz w23, #31, 2f
    ; where the first ones differ
    ldr w9, [x19, #28]
    lsl w9, w9, #8
    mov w24, #0
4:  ADR x10, blocks
    ldrh w10, [x10, w24, uxtw #1]
    add x11, x19, #32
    ldrh w11, [x11, w24, uxtw #1]
    ADR x12, wg_map
    ldr w12, [x12, w11, uxtw #2]
    cmp w10, w12
    b.eq 5f
    cmp x28, #40
    b.ge 5f
    add x28, x28, #1
    str x9, [sp, #64]
    stp x10, x12, [sp, #48]
    ldpsw x10, x11, [x19, #8]
    ldrsw x12, [x19, #16]
    and x13, x24, #15
    ldrsw x14, [x19, #24]
    add x14, x14, x24, lsr #8
    ubfx x15, x24, #4, #4
    stp x10, x11, [sp]
    stp x12, x13, [sp, #16]
    stp x14, x15, [sp, #32]
    CSTR x0, "  dimension %ld chunk %ld %ld: x %ld y %ld z %ld is %ld, not %ld\n"
    bl _printf
    ldr x9, [sp, #64]
5:  add w24, w24, #1
    cmp w24, w9
    b.ne 4b
2:  lsr w0, w23, #31
    CHECK "finished chunk", x20
3:  MOV32 w9, 196640
    add x19, x19, x9
    subs x20, x20, #1
    b.ne 1b
    CSTR x0, "blocks of stage 3"
    bl Lsums
9:  LEAVE

Tpost:
    ENTER 32
    CSTR x0, "wg_post.bin"
    mov x1, #16416
    bl Lfx2
    cbz x0, 9f
    mov x19, x0
    mov x20, x1
1:  ldr x0, [x19]
    ldp w1, w2, [x19, #8]
    ldr w3, [x19, #16]
    bl Lchunk
    ldr w21, [x19, #20]             ; marks expected
    mov w22, #0                     ; found among ours
    mov w23, #0                     ; ours
    ADR x9, marks
    ldr w10, [x0, #WG_DHEIGHT]
    lsl w10, w10, #2
2:  ldr d0, [x9], #8
    cnt v0.8b, v0.8b
    addv b0, v0.8b
    fmov w11, s0
    add w23, w23, w11
    subs w10, w10, #1
    b.ne 2b
    ADR x9, marks
    add x10, x19, #32
    mov w11, w21
3:  cbz w11, 4f
    ldr w12, [x10], #4
    lsr w13, w12, #3
    ldrb w13, [x9, x13]
    and w12, w12, #7
    lsr w13, w13, w12
    and w13, w13, #1
    add w22, w22, w13
    sub w11, w11, #1
    b 3b
4:  ldr w0, [x19, #8]
    mov w1, w22
    cmp w21, w23
    csel w2, w21, w23, gt
    bl Lsum
    cmp w22, w21
    ccmp w23, w21, #0, eq
    cset w0, eq
    CHECK "fluid updates", x20
    mov w9, #16416
    add x19, x19, x9
    subs x20, x20, #1
    b.ne 1b
    CSTR x0, "fluid updates"
    bl Lsums
9:  LEAVE

Theights:
    ENTER 32
    CSTR x0, "wg_heights.bin"
    mov x1, #2080
    bl Lfx2
    cbz x0, 9f
    mov x19, x0
    mov x20, x1
1:  ldr x0, [x19]
    ldp w1, w2, [x19, #8]
    ldr w3, [x19, #16]
    bl Lchunk
    ldr w21, [x0, #WG_DHEIGHT]
    ldr w22, [x0, #WG_DMINY]
    ldr w23, [x0, #WG_AIR]
    mov w24, #0
    mov x1, #0
2:  mov w9, w21
    ADR x10, blocks
    add x10, x10, x24, lsl #1
3:  cbz w9, 4f
    sub w11, w9, #1
    lsl w12, w11, #9
    ldrh w12, [x10, x12]
    cmp w12, w23
    b.ne 4f
    mov w9, w11
    b 3b
4:  add w9, w9, w22
    add x10, x19, #32
    ldrsh w10, [x10, x24, lsl #1]
    cmp w9, w10
    cinc x1, x1, eq
    add w24, w24, #1
    cmp w24, #256
    b.ne 2b
    cmp x1, #256
    cset w25, eq
    mov x2, #256
    ldr w0, [x19, #8]
    bl Lsum
    mov w0, w25
    CHECK "top of the world", x20
    add x19, x19, #2080
    subs x20, x20, #1
    b.ne 1b
    CSTR x0, "top of the world"
    bl Lsums
9:  LEAVE

; four threads with a worker each make the same 64 chunks, starting at different ones: all must agree, whatever the
; worker's caches hold
.zerofill __DATA,__bss,sumsof,4*64*8,4
.zerofill __DATA,__bss,tids,4*8,3
Tthreads:
    ENTER 32
    mov w19, #0
1:  mov x0, #-99
    mov w1, w19
    bl Lworld
    str x0, [sp]
    mov w20, #0
2:  ADR x9, tids
    add x0, x9, x20, lsl #3
    mov x1, #0
    ADR x2, Lthread
    ldr x3, [sp]
    orr x3, x3, x20, lsl #56
    bl _pthread_create
    add w20, w20, #1
    cmp w20, #4
    b.ne 2b
    mov w20, #0
3:  ADR x9, tids
    ldr x0, [x9, x20, lsl #3]
    mov x1, #0
    bl _pthread_join
    add w20, w20, #1
    cmp w20, #4
    b.ne 3b
    mov w20, #0
    mov w21, #0
    ADR x9, sumsof
4:  ldr x10, [x9, x20, lsl #3]
    and w11, w20, #63
    ldr x11, [x9, x11, lsl #3]
    cmp x10, x11
    cinc w21, w21, ne
    add w20, w20, #1
    cmp w20, #256
    b.ne 4b
    cmp w21, #0
    cset w0, eq
    CHECK "four threads agree", x19
    add w19, w19, #1
    cmp w19, #3
    b.ne 1b
    LEAVE
; x0 = WG* | thread << 56
Lthread:
    ENTER
    lsr x20, x0, #56
    and x19, x0, #0xffffffffffffff
    mov x0, x19
    bl _wt_new
    mov x21, x0
    ldr w22, [x19, #WG_DHEIGHT]
    lsl w0, w22, #10
    bl _malloc
    mov x23, x0
    mov w24, #0
1:  add w9, w24, w20, lsl #4
    and w25, w9, #63
    mov x0, x21
    and w1, w25, #7
    lsr w2, w25, #3
    mov x3, x23
    lsl w9, w22, #9
    add x4, x23, x9
    lsl w9, w22, #5
    add x5, x4, x9
    bl _wg_chunk
    ; blocks and marks as one number
    lsl w9, w22, #9
    add w9, w9, w22, lsl #5
    mov x10, x23
    mov x11, #0
    MOV64 x12, 0x9e3779b97f4a7c15
2:  ldr x13, [x10], #8
    eor x11, x11, x13
    mul x11, x11, x12
    ror x11, x11, #29
    subs w9, w9, #8
    b.ne 2b
    ADR x9, sumsof
    add x9, x9, x20, lsl #9
    str x11, [x9, x25, lsl #3]
    add w24, w24, #1
    cmp w24, #64
    b.ne 1b
    mov x0, x23
    bl _free
    mov x0, #0
    LEAVE

; _wg_make, the one call the game needs, gives the generator the tests put together from its parts
.zerofill __DATA,__bss,again,98304*2,4
Tmake:
    ENTER 32
    ADR x0, Lcf0
    mov x1, sp
    bl _rt_read_file
    cbz x0, 9f
    bl _free                        ; only the sign that Horizon's data is here: the game reads the pack
    mov x2, #0
    mov x3, #0
    mov x0, #-99
    mov w1, #0
    CKCALL _wg_make
    CKCALL _wt_new
    ADR x3, again
    ADR x4, marks
    ADR x5, mask
    mov w1, #3
    mov w2, #-5
    CKCALL _wg_chunk
    mov x0, #-99
    mov w1, #0
    mov w2, #3
    mov w3, #-5
    bl Lchunk
    ADR x0, again
    ADR x1, blocks
    MOV32 w2, 98304*2
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "_wg_make", xzr
    LEAVE
9:  CSTR x0, "SKIP _wg_make: no biome report\n"
    bl _printf
    LEAVE
