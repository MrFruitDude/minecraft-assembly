; For tests: which variables of the program does a call change? Takes a picture of all writable data (__data, __bss,
; __common of every module) and afterwards lists the ranges that differ. test/seat.py gives them their names.
; Not seen: what lies behind malloc, except by the pointers to it.
.include "macros.inc"
.zerofill __DATA,__bss,md_copy,8*3,3
.zerofill __DATA,__bss,md_out,8,3
.zerofill __DATA,__bss,_md_off,4,2              ; u32 1 = _md_take and _md_diff do nothing
.globl _md_off
.data
.p2align 3
md_secs:
    .quad "section$start$__DATA$__data", "section$end$__DATA$__data"
    .quad "section$start$__DATA$__bss", "section$end$__DATA$__bss"
    .quad "section$start$__DATA$__common", "section$end$__DATA$__common"

; _md_open(cstr path) -> w0 0, or -1. The list goes there.
FN _md_open
    ENTER
    CSTR x1, "w"
    bl _fopen
    ADR x9, md_out
    str x0, [x9]
    cbz x0, 9f
    mov w19, #0
1:  ADR x20, md_secs
    add x20, x20, x19, lsl #4
    ldp x9, x10, [x20]
    sub x0, x10, x9
    add x0, x0, #16
    bl _malloc
    cbz x0, 9f
    ADR x9, md_copy
    str x0, [x9, x19, lsl #3]
    add w19, w19, #1
    cmp w19, #3
    b.ne 1b
    mov w0, #0
    LEAVE
9:  mov w0, #-1
    LEAVE

; _md_take(): the picture. md_copy itself does not change after _md_open.
FN _md_take
    ADR x9, _md_off
    ldr w9, [x9]
    cbz w9, 1f
    ret
1:  ENTER
    mov w19, #0
1:  ADR x20, md_secs
    add x20, x20, x19, lsl #4
    ldp x1, x10, [x20]
    sub x2, x10, x1
    add x2, x2, #7                  ; the last word whole: _md_diff compares words
    and x2, x2, #~7
    ADR x9, md_copy
    ldr x0, [x9, x19, lsl #3]
    bl _memcpy
    add w19, w19, #1
    cmp w19, #3
    b.ne 1b
    LEAVE

; _md_diff(cstr name) -> w0 how many ranges changed since the picture. Writes "= name", then "address length" of each,
; both in hex, addresses as nm shows them. A range is made of whole 4-byte words.
FN _md_diff
    ADR x9, _md_off
    ldr w9, [x9]
    cbz w9, 1f
    ret
1:  ENTER 32
    mov x19, x0
    mov w0, #0
    bl __dyld_get_image_vmaddr_slide
    mov x20, x0
    ADR x9, md_out
    ldr x21, [x9]
    str x19, [sp]
    mov x0, x21
    CSTR x1, "= %s\n"
    bl _fprintf
    mov w28, #0
    mov w22, #0
1:  ADR x9, md_secs
    add x9, x9, x22, lsl #4
    ldp x23, x24, [x9]              ; now, its end
    ADR x9, md_copy
    ldr x25, [x9, x22, lsl #3]
2:  sub x9, x24, x23
    cmp x9, #64
    b.lo 3f
    ldp q0, q1, [x23]               ; most of it is the same
    ldp q2, q3, [x23, #32]
    ldp q4, q5, [x25]
    ldp q6, q7, [x25, #32]
    cmeq v0.2d, v0.2d, v4.2d
    cmeq v1.2d, v1.2d, v5.2d
    cmeq v2.2d, v2.2d, v6.2d
    cmeq v3.2d, v3.2d, v7.2d
    and v0.16b, v0.16b, v1.16b
    and v2.16b, v2.16b, v3.16b
    and v0.16b, v0.16b, v2.16b
    uminv b0, v0.16b
    umov w9, v0.b[0]
    cbz w9, 3f
    add x23, x23, #64
    add x25, x25, #64
    b 2b
3:  mov w26, #16                    ; this piece word by word
4:  cmp x23, x24
    b.hs 7f
    ldr w9, [x23]
    ldr w10, [x25]
    cmp w9, w10
    b.eq 6f
    mov x27, x23                    ; a range begins
5:  add x23, x23, #4
    add x25, x25, #4
    cmp x23, x24
    b.hs 51f
    ldr w9, [x23]
    ldr w10, [x25]
    cmp w9, w10
    b.ne 5b
51: sub x9, x27, x20
    sub x10, x23, x27
    stp x9, x10, [sp]
    mov x0, x21
    CSTR x1, "%lx %lx\n"
    bl _fprintf
    add w28, w28, #1
    b 2b
6:  add x23, x23, #4
    add x25, x25, #4
    subs w26, w26, #1
    b.ne 4b
    b 2b
7:  add w22, w22, #1
    cmp w22, #3
    b.ne 1b
    mov x0, x21
    bl _fflush
    mov w0, w28
    LEAVE
