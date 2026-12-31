; Shared macros. Darwin arm64: ';' starts a comment and '%%' separates statements on one line.
.ifndef MACROS_INC
.set MACROS_INC, 1

; Without this section dyld does not register our selectors and every MSG aborts.
.section __DATA,__objc_imageinfo,regular,no_dead_strip
    .long 0, 64
.text

; r = &s, for a symbol in this image
.macro ADR r, s
    adrp \r, \s@PAGE
    add  \r, \r, \s@PAGEOFF
.endm
; r = &s, for a symbol in a dylib (data or function pointer)
.macro GOT r, s
    adrp \r, \s@GOTPAGE
    ldr  \r, [\r, \s@GOTPAGEOFF]
.endm
; r = pointer to a literal C string
.macro CSTR r, text
    .section __TEXT,__cstring,cstring_literals
Lcstr\@:  .asciz "\text"
    .text
    adrp \r, Lcstr\@@PAGE
    add  \r, \r, Lcstr\@@PAGEOFF
.endm
; Objective-C call. Receiver in x0, arguments from x2 (floats from d0). The linker makes the
; selector stub, so nothing needs caching. Usage: MSG "setTexture:"
.macro MSG sel
    bl "_objc_msgSend$\sel"
.endm
; r = class object. Usage: CLS x0, NSString
.macro CLS r, name
    adrp \r, _OBJC_CLASS_$_\name@GOTPAGE
    ldr  \r, [\r, _OBJC_CLASS_$_\name@GOTPAGEOFF]
.endm
; r = any 64-bit constant
.macro MOV64 r, v
    movz \r, #((\v) & 0xffff)
    movk \r, #(((\v) >> 16) & 0xffff), lsl #16
    movk \r, #(((\v) >> 32) & 0xffff), lsl #32
    movk \r, #(((\v) >> 48) & 0xffff), lsl #48
.endm
.macro MOV32 r, v
    movz \r, #((\v) & 0xffff)
    movk \r, #(((\v) >> 16) & 0xffff), lsl #16
.endm

; Full prologue/epilogue: saves fp, lr, x19-x28, d8-d15 and reserves \locals bytes at [sp].
; \locals must be a multiple of 16. Leaf functions should skip this and use caller-saved registers.
.macro ENTER locals=0
    stp x29, x30, [sp, #-176]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    stp x25, x26, [sp, #64]
    stp x27, x28, [sp, #80]
    stp d8,  d9,  [sp, #96]
    stp d10, d11, [sp, #112]
    stp d12, d13, [sp, #128]
    stp d14, d15, [sp, #144]
.if \locals
    .if \locals > 4080
    sub sp, sp, #((\locals) >> 12), lsl #12
    .if (\locals) & 0xfff
    sub sp, sp, #((\locals) & 0xfff)
    .endif
    .else
    sub sp, sp, #\locals
    .endif
.endif
.endm
.macro LEAVE
    mov sp, x29
    ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x23, x24, [sp, #48]
    ldp x25, x26, [sp, #64]
    ldp x27, x28, [sp, #80]
    ldp d8,  d9,  [sp, #96]
    ldp d10, d11, [sp, #112]
    ldp d12, d13, [sp, #128]
    ldp d14, d15, [sp, #144]
    ldp x29, x30, [sp], #176
    ret
.endm
; Exported function header.
.macro FN name
    .text
    .p2align 2
    .globl \name
\name:
.endm
.endif
