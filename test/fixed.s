; Time stands still and chance is the same every time, for tests that compare two runs (test/set_same.py). Built as a library and put in with
; DYLD_INSERT_LIBRARIES: clang -arch arm64 -dynamiclib -I src/inc -I src test/fixed.s -o fixed.dylib
; Chance on the main thread is one row of numbers. On other threads it is another one, which they take from in whatever order they come.
.include "macros.inc"
.set NOW, 1700000000
.data
.p2align 3
rows: .quad 1, 0x100000001                  ; the main thread's, the others'
.text
; next() -> x0. Leaves x1.. x8 alone
next:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x1, x2, [sp, #16]
    stp x3, x4, [sp, #32]
    stp x5, x6, [sp, #48]
    stp x7, x8, [sp, #64]
    bl _pthread_main_np
    ADR x9, rows
    cmp w0, #0
    add x10, x9, #8
    csel x9, x9, x10, ne
    MOV64 x10, 0x9e3779b97f4a7c15
    ldaddal x10, x11, [x9]
    eor x11, x11, x11, lsr #30
    MOV64 x10, 0xbf58476d1ce4e5b9
    mul x11, x11, x10
    eor x11, x11, x11, lsr #27
    MOV64 x10, 0x94d049bb133111eb
    mul x11, x11, x10
    eor x0, x11, x11, lsr #31
    ldp x1, x2, [sp, #16]
    ldp x3, x4, [sp, #32]
    ldp x5, x6, [sp, #48]
    ldp x7, x8, [sp, #64]
    ldp x29, x30, [sp], #80
    ret
FN _fixed_random
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl next
    lsr x0, x0, #32
    ldp x29, x30, [sp], #16
    ret
FN _fixed_uniform
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, w0
    bl next
    lsr x0, x0, #32
    cbz w1, 1f
    udiv w9, w0, w1
    msub w0, w9, w1, w0
1:  ldp x29, x30, [sp], #16
    ret
FN _fixed_buf
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x2, x0
1:  cbz x1, 3f
    bl next
    mov w3, #8
2:  strb w0, [x2], #1
    lsr x0, x0, #8
    subs x1, x1, #1
    b.eq 3f
    subs w3, w3, #1
    b.ne 2b
    b 1b
3:  ldp x29, x30, [sp], #16
    ret
FN _fixed_time
    MOV32 x9, NOW
    cbz x0, 1f
    str x9, [x0]
1:  mov x0, x9
    ret
FN _fixed_timeofday
    MOV32 x9, NOW
    cbz x0, 1f
    stp x9, xzr, [x0]
1:  mov w0, #0
    ret
FN _fixed_gettime
    cbz w0, 1f                              ; only the clock on the wall
    b _clock_gettime
1:
    MOV32 x9, NOW
    stp x9, xzr, [x1]
    ret
.section __DATA,__interpose,interposing
.p2align 3
.quad _fixed_random, _arc4random
.quad _fixed_uniform, _arc4random_uniform
.quad _fixed_buf, _arc4random_buf
.quad _fixed_time, _time
.quad _fixed_timeofday, _gettimeofday
.quad _fixed_gettime, _clock_gettime
