; Micro-benchmarks of the exact functions, the assembly side. bench/rust and bench/java do the same
; work on the same inputs with Horizon's crates and with the game's own classes.
;
;   micro NAME ROUNDS WARM_MS      run from the project folder (reads test/fixtures)
;
; Prints "check NAME MISMATCHES" (results against the fixtures, untimed), then per round
; "round NAME NANOSECONDS CALLS SUM". The sum is a wrapping 64-bit sum of the raw result bits, so
; equal sums in all three programs mean equal results.
.include "macros.inc"
.include "contract.inc"

.set SEED, 42

; One benchmark: name, init() -> mismatches, reset() before each round, pass() -> sum,
; calls per pass, passes per round. Keep the numbers equal in bench/rust/src/main.rs and bench/java/Micro.java.
.set T_NAME, 0
.set T_INIT, 8
.set T_RESET, 16
.set T_PASS, 24
.set T_CALLS, 32
.set T_PASSES, 40
.set T_SIZE, 48
.macro BENCH name, tag, reset, calls, passes
    .section __TEXT,__cstring,cstring_literals
Lname_\tag: .asciz "\name"
    .section __DATA,__const
    .quad Lname_\tag, Linit_\tag, \reset, Lpass_\tag, \calls, \passes
.endm
.section __DATA,__const
    .p2align 3
benches:
    BENCH "xoro_long", long, Lreset_rng, 100000, 1000
    BENCH "xoro_gauss", gauss, Lreset_rng, 100000, 100
    BENCH "perlin_get3", perlin, Lreset_none, 2048, 5000
    BENCH "normal_get3", normal, Lreset_none, 512, 1000
    BENCH "aabb_clip", clip, Lreset_none, 2048, 5000
    BENCH "traverse", trav, Lreset_none, 1024, 1000
    BENCH "collide", coll, Lreset_none, 512, 200
benches_end:
amps:   .double 1, 1, 2, 2, 2, 1, 1, 1, 1

.zerofill __DATA,__bss,rng,XR_SIZE,4
.zerofill __DATA,__bss,perlin,PN_SIZE,4
.zerofill __DATA,__bss,normal,NN_SIZE,4
.zerofill __DATA,__bss,recs,8,3             ; the loaded fixture records
.text

; x0 = fixture bytes, from byte \skip on, also stored in recs
.macro LOAD file, skip
    CSTR x0, "test/fixtures/\file"
    mov x1, sp
    bl _rt_read_file
    cbz x0, Lno_fixture
    MOV32 w9, \skip
    add x0, x0, x9
    ADR x9, recs
    str x0, [x9]
.endm
; adds 1 to the mismatches in x21 unless the two registers are equal
.macro SAME a, b
    cmp \a, \b
    cinc x21, x21, ne
.endm

Lno_fixture:
    CSTR x0, "a fixture is missing; run from the project folder"
    bl _rt_panic

Lreset_rng:
    ADR x0, rng
    mov x1, #SEED
    b _xr_seed
Lreset_none:
    ret

; ---- xoroshiro next_long and gaussian. Fixture record 3 of rng_xoro.bin has seed 42.
Linit_long:
    ENTER 16
    LOAD "rng_xoro.bin", 3*264
    add x19, x0, #8
    mov x20, #8
    mov x21, #0
    bl Lreset_rng
1:  ADR x0, rng
    bl _xr_long
    ldr x9, [x19], #8
    SAME x0, x9
    subs x20, x20, #1
    b.ne 1b
    mov x0, x21
    LEAVE
Lpass_long:
    ENTER
    ADR x19, rng
    MOV32 w20, 100000
    mov x21, #0
1:  mov x0, x19
    bl _xr_long
    add x21, x21, x0
    subs w20, w20, #1
    b.ne 1b
    mov x0, x21
    LEAVE

Linit_gauss:
    ENTER 16
    LOAD "rng_xoro.bin", 3*264
    add x19, x0, #200
    mov x20, #8
    mov x21, #0
    bl Lreset_rng
1:  ADR x0, rng
    bl _xr_gauss
    fmov x0, d0
    ldr x9, [x19], #8
    SAME x0, x9
    subs x20, x20, #1
    b.ne 1b
    mov x0, x21
    LEAVE
Lpass_gauss:
    ENTER
    ADR x19, rng
    MOV32 w20, 100000
    mov x21, #0
1:  mov x0, x19
    bl _xr_gauss
    fmov x9, d0
    add x21, x21, x9
    subs w20, w20, #1
    b.ne 1b
    mov x0, x21
    LEAVE

; ---- Perlin noise with 3 coordinates: the 2048 points of seed 42
Linit_perlin:
    ENTER 16
    LOAD "perlin.bin", 2048*40
    mov x19, x0
    bl Lreset_rng
    ADR x0, perlin
    ADR x1, rng
    bl _perlin_init
    mov w20, #2048
    mov x21, #0
1:  ADR x0, perlin
    ldp d0, d1, [x19, #8]
    ldr d2, [x19, #24]
    bl _perlin_get3
    fmov w0, s0
    ldr w9, [x19, #32]
    SAME w0, w9
    add x19, x19, #40
    subs w20, w20, #1
    b.ne 1b
    mov x0, x21
    LEAVE
Lpass_perlin:
    ENTER
    ADR x19, recs
    ldr x19, [x19]
    mov w20, #2048
    mov x21, #0
    ADR x22, perlin
1:  mov x0, x22
    ldp d0, d1, [x19, #8]
    ldr d2, [x19, #24]
    bl _perlin_get3
    fmov w9, s0
    add x21, x21, x9
    add x19, x19, #40
    subs w20, w20, #1
    b.ne 1b
    mov x0, x21
    LEAVE

; ---- normal noise, 18 layers: config 0 with seed 42, 512 points
Linit_normal:
    ENTER 16
    LOAD "normal.bin", 512*48
    mov x19, x0
    bl Lreset_rng
    ADR x0, normal
    ADR x1, rng
    mov w2, #-9
    ADR x3, amps
    mov w4, #9
    bl _normal_init
    mov w20, #512
    mov x21, #0
1:  ADR x0, normal
    ldp d0, d1, [x19, #16]
    ldr d2, [x19, #32]
    bl _normal_get3
    fmov w0, s0
    ldr w9, [x19, #40]
    SAME w0, w9
    add x19, x19, #48
    subs w20, w20, #1
    b.ne 1b
    mov x0, x21
    LEAVE
Lpass_normal:
    ENTER
    ADR x19, recs
    ldr x19, [x19]
    mov w20, #512
    mov x21, #0
    ADR x22, normal
1:  mov x0, x22
    ldp d0, d1, [x19, #16]
    ldr d2, [x19, #32]
    bl _normal_get3
    fmov w9, s0
    add x21, x21, x9
    add x19, x19, #48
    subs w20, w20, #1
    b.ne 1b
    mov x0, x21
    LEAVE

; ---- ray against a box. A miss counts 1.
Linit_clip:
    ENTER 48
    LOAD "clip.bin", 0
    mov x19, x0
    mov w20, #2048
    mov x21, #0
1:  mov x0, x19
    add x1, x19, #48
    add x2, x19, #72
    mov x3, sp
    bl _aabb_clip
    ldr x9, [x19, #96]
    cmp w0, #0
    cset w10, ge
    SAME x9, x10
    cbz w10, 2f
    ldp x9, x10, [sp]
    ldp x11, x12, [x19, #104]
    SAME x9, x11
    SAME x10, x12
    ldr x9, [sp, #16]
    ldr x11, [x19, #120]
    SAME x9, x11
2:  add x19, x19, #128
    subs w20, w20, #1
    b.ne 1b
    mov x0, x21
    LEAVE
Lpass_clip:
    ENTER 32
    ADR x19, recs
    ldr x19, [x19]
    mov w20, #2048
    mov x21, #0
1:  mov x0, x19
    add x1, x19, #48
    add x2, x19, #72
    mov x3, sp
    bl _aabb_clip
    tbnz w0, #31, 2f
    ldp x9, x10, [sp]
    ldr x11, [sp, #16]
    add x21, x21, x9
    add x21, x21, x10
    add x21, x21, x11
    b 3f
2:  add x21, x21, #1
3:  add x19, x19, #128
    subs w20, w20, #1
    b.ne 1b
    mov x0, x21
    LEAVE

; ---- block traversal: the visitor adds x + 3y + 5z of every block to *ctx
Lvisit:
    ldr x9, [x0]
    sxtw x2, w2
    sxtw x3, w3
    add x2, x2, x2, lsl #1
    add x3, x3, x3, lsl #2
    add x9, x9, w1, sxtw
    add x9, x9, x2
    add x9, x9, x3
    str x9, [x0]
    mov x0, #0
    ret
Linit_trav:                             ; compares that sum per ray
    ENTER 16
    LOAD "traverse.bin", 0
    mov x19, x0
    mov w20, #1024
    mov x21, #0
1:  str xzr, [sp]
    mov x0, x19
    add x1, x19, #24
    ADR x2, Lvisit
    mov x3, sp
    bl _ray_traverse
    ldr w22, [x19, #48]
    add x23, x19, #56
    str xzr, [sp, #8]
2:  cbz w22, 3f
    add x0, sp, #8
    ldp w1, w2, [x23]
    ldr w3, [x23, #8]
    bl Lvisit
    add x23, x23, #12
    sub w22, w22, #1
    b 2b
3:  ldp x9, x10, [sp]
    SAME x9, x10
    add x19, x19, #440
    subs w20, w20, #1
    b.ne 1b
    mov x0, x21
    LEAVE
Lpass_trav:
    ENTER 16
    ADR x19, recs
    ldr x19, [x19]
    mov w20, #1024
    str xzr, [sp]
    ADR x22, Lvisit
1:  mov x0, x19
    add x1, x19, #24
    mov x2, x22
    mov x3, sp
    bl _ray_traverse
    add x19, x19, #440
    subs w20, w20, #1
    b.ne 1b
    ldr x0, [sp]
    LEAVE

; ---- a moving player box against up to 24 block boxes, without the step-up
Linit_coll:
    ENTER 32
    LOAD "collide.bin", 0
    mov x19, x0
    mov w20, #512
    mov x21, #0
1:  mov x0, sp
    mov x1, x19
    add x2, x19, #48
    add x3, x19, #80
    ldr w4, [x19, #76]
    bl _phys_collide
    add x12, x19, #1232
    ldp x9, x10, [sp]
    ldp x13, x14, [x12]
    SAME x9, x13
    SAME x10, x14
    ldr x9, [sp, #16]
    ldr x13, [x12, #16]
    SAME x9, x13
    add x19, x19, #1280
    subs w20, w20, #1
    b.ne 1b
    mov x0, x21
    LEAVE
Lpass_coll:
    ENTER 32
    ADR x19, recs
    ldr x19, [x19]
    mov w20, #512
    mov x21, #0
1:  mov x0, sp
    mov x1, x19
    add x2, x19, #48
    add x3, x19, #80
    ldr w4, [x19, #76]
    bl _phys_collide
    ldp x9, x10, [sp]
    ldr x11, [sp, #16]
    add x21, x21, x9
    add x21, x21, x10
    add x21, x21, x11
    add x19, x19, #1280
    subs w20, w20, #1
    b.ne 1b
    mov x0, x21
    LEAVE

; Lround(x19 = bench) -> x0 nanoseconds, x1 sum
Lround:
    stp x29, x30, [sp, #-48]!
    stp x24, x25, [sp, #16]
    str x26, [sp, #32]
    ldr x9, [x19, #T_RESET]
    blr x9
    ldr x24, [x19, #T_PASSES]
    mov x25, #0
    bl _rt_time_ns
    mov x26, x0
1:  ldr x9, [x19, #T_PASS]
    blr x9
    add x25, x25, x0
    subs x24, x24, #1
    b.ne 1b
    bl _rt_time_ns
    sub x0, x0, x26
    mov x1, x25
    ldp x24, x25, [sp, #16]
    ldr x26, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

FN _main
    ENTER 48
    cmp w0, #4
    b.ne 9f
    mov x20, x1
    ADR x19, benches
1:  ldr x0, [x19, #T_NAME]
    ldr x1, [x20, #8]
    bl _strcmp
    cbz w0, 2f
    add x19, x19, #T_SIZE
    ADR x9, benches_end
    cmp x19, x9
    b.lo 1b
9:  CSTR x0, "usage: micro NAME ROUNDS WARM_MS"
    bl _puts
    mov w0, #2
    b 8f
2:  ldr x0, [x20, #16]
    bl _atoi
    mov w21, w0
    ldr x0, [x20, #24]
    bl _atoi
    MOV32 w9, 1000000
    umull x22, w0, w9
    ldr x9, [x19, #T_INIT]
    blr x9
    ldr x9, [x19, #T_NAME]
    stp x9, x0, [sp]
    CSTR x0, "check %s %ld\n"
    bl _printf
    bl _rt_time_ns                      ; warm up: whole rounds until the time is over
    add x22, x22, x0
3:  bl Lround
    bl _rt_time_ns
    cmp x0, x22
    b.lo 3b
4:  bl Lround
    ldr x9, [x19, #T_NAME]
    ldr x10, [x19, #T_CALLS]
    ldr x11, [x19, #T_PASSES]
    mul x10, x10, x11
    stp x9, x0, [sp]
    stp x10, x1, [sp, #16]
    CSTR x0, "round %s %ld %ld %016lx\n"
    bl _printf
    subs w21, w21, #1
    b.gt 4b
    mov w0, #0
8:  LEAVE
