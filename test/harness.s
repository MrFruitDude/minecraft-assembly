; Test harness. See docs/CONVENTIONS.md for how a test uses it.
.ifndef FAIL_MAX                ; how many failures are printed: ASFLAGS="-Wa,-defsym,FAIL_MAX=4095" for all
.set FAIL_MAX, 10
.endif
.include "macros.inc"
.zerofill __DATA,__bss,ck_save,256,4
.zerofill __DATA,__bss,_t_failures,8,3
.globl _t_failures

; _ck_call: call the function in x16 with x0-x8 and v0-v7 untouched. Fills every callee-saved
; register with a sentinel first and stops the test if the callee did not restore one, or moved sp.
; Main thread only.
FN _ck_call
    adrp x17, ck_save@PAGE
    add x17, x17, ck_save@PAGEOFF
    stp x19, x20, [x17]
    stp x21, x22, [x17, #16]
    stp x23, x24, [x17, #32]
    stp x25, x26, [x17, #48]
    stp x27, x28, [x17, #64]
    stp x29, x30, [x17, #80]
    stp d8, d9, [x17, #96]
    stp d10, d11, [x17, #112]
    stp d12, d13, [x17, #128]
    stp d14, d15, [x17, #144]
    mov x19, sp
    str x19, [x17, #160]
    MOV64 x19, 0x5a5a1234c0de0013
    add x20, x19, #1
    add x21, x19, #2
    add x22, x19, #3
    add x23, x19, #4
    add x24, x19, #5
    add x25, x19, #6
    add x26, x19, #7
    add x27, x19, #8
    add x28, x19, #9
    fmov d8, x19
    fmov d9, x20
    fmov d10, x21
    fmov d11, x22
    fmov d12, x23
    fmov d13, x24
    fmov d14, x25
    fmov d15, x26
    blr x16
    MOV64 x9, 0x5a5a1234c0de0013
    mov x10, #0
.macro CK reg, n
    add x11, x9, #\n
    eor x11, x11, \reg
    orr x10, x10, x11
.endm
    CK x19, 0
    CK x20, 1
    CK x21, 2
    CK x22, 3
    CK x23, 4
    CK x24, 5
    CK x25, 6
    CK x26, 7
    CK x27, 8
    CK x28, 9
.macro CKD reg, n
    fmov x12, \reg
    CK x12, \n
.endm
    CKD d8, 0
    CKD d9, 1
    CKD d10, 2
    CKD d11, 3
    CKD d12, 4
    CKD d13, 5
    CKD d14, 6
    CKD d15, 7
    adrp x17, ck_save@PAGE
    add x17, x17, ck_save@PAGEOFF
    ldr x11, [x17, #160]
    mov x12, sp
    eor x11, x11, x12
    orr x10, x10, x11
    ldp x19, x20, [x17]
    ldp x21, x22, [x17, #16]
    ldp x23, x24, [x17, #32]
    ldp x25, x26, [x17, #48]
    ldp x27, x28, [x17, #64]
    ldp x29, x30, [x17, #80]
    ldp d8, d9, [x17, #96]
    ldp d10, d11, [x17, #112]
    ldp d12, d13, [x17, #128]
    ldp d14, d15, [x17, #144]
    cbnz x10, 1f
    ret
1:  CSTR x0, "ABI: callee did not restore a callee-saved register or sp"
    b _rt_panic

; _t_fixture(name, u64 *size) -> bytes of test/fixtures/<name>. Stops if it is missing.
FN _t_fixture
    ENTER 528
    mov x19, x0
    mov x20, x1
    str x0, [sp]
    add x0, sp, #16
    mov x1, #512
    CSTR x2, "test/fixtures/%s"
    bl _snprintf
    add x0, sp, #16
    mov x1, x20
    bl _rt_read_file
    cbnz x0, 9f
    CSTR x0, "missing fixture "
    bl _rt_log
    mov x0, x19
    bl _rt_panic
9:  LEAVE

; _t_check(ok, name, index): prints the first 10 failures and counts them all
FN _t_check
    cbz x0, 1f
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    sub sp, sp, #16
    adrp x9, _t_failures@PAGE
    ldr x10, [x9, _t_failures@PAGEOFF]
    add x10, x10, #1
    str x10, [x9, _t_failures@PAGEOFF]
    cmp x10, #FAIL_MAX
    b.hi 2f
    stp x1, x2, [sp]
    CSTR x0, "FAIL %s at %ld\n"
    bl _printf
2:  mov sp, x29
    ldp x29, x30, [sp], #32
    ret

; _t_done(name) -> exit code for main
FN _t_done
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    sub sp, sp, #16
    adrp x9, _t_failures@PAGE
    ldr x10, [x9, _t_failures@PAGEOFF]
    str x10, [x29, #16]
    stp x0, x10, [sp]
    CSTR x0, "%s: %ld failures\n"
    bl _printf
    ldr x0, [x29, #16]
    cmp x0, #0
    cset w0, ne
    mov sp, x29
    ldp x29, x30, [sp], #32
    ret
