; mip.s. Alone: its tables and simple pictures. With "-": pictures from standard input, for test/mip_ref.py, each
; {u32 side, MS, side * side RGBA}, ended by side 0; the levels go to standard output.
.include "test.inc"
.include "mip.inc"
.zerofill __DATA,__bss,head,4,2
.zerofill __DATA,__bss,ms,MS_SIZE,3
.zerofill __DATA,__bss,pic,0x40000,4
.zerofill __DATA,__bss,out,0x60000,4
.zerofill __DATA,__bss,tmp,0x50000,4
.text
.p2align 2
; get(x0 to, x1 bytes) -> w0 1 when they were there
get:
    ENTER
    mov x2, x1
    mov x1, #1
    GOT x9, ___stdinp
    ldr x3, [x9]
    bl _fread
    LEAVE
pipe:
    ENTER
1:  ADR x0, head
    mov x1, #4
    bl get
    cbz w0, 9f
    ADR x9, head
    ldr w19, [x9]
    cbz w19, 9f
    ADR x0, ms
    mov x1, #MS_SIZE
    bl get
    mul w20, w19, w19
    lsl w20, w20, #2
    ADR x0, pic
    mov x1, x20
    bl get
    ADR x0, pic
    mov w1, w19
    ADR x2, ms
    ADR x3, out
    ADR x4, tmp
    CKCALL _mip_chain
    mov w21, #0                     ; bytes of all levels
2:  mul w9, w19, w19
    add w21, w21, w9, lsl #2
    lsr w19, w19, #1
    cbnz w19, 2b
    ADR x0, out
    mov x1, #1
    mov x2, x21
    GOT x9, ___stdoutp
    ldr x3, [x9]
    bl _fwrite
    b 1b
9:  GOT x9, ___stdoutp
    ldr x0, [x9]
    bl _fflush
    LEAVE

FN _main
    ENTER
    mov w19, w0
    CKCALL _mip_open
    cmp w19, #1
    b.eq 1f
    bl pipe
    mov w0, #0
    LEAVE
1:  ; one colour stays nearly what it is, all 256 greys (1024 linear steps are too few for the darkest)
    mov w20, #0
2:  mov w9, #0x0101
    movk w9, #1, lsl #16
    mul w21, w20, w9
    orr w21, w21, #0xff000000
    ADR x9, pic
    mov w10, #256
3:  str w21, [x9], #4
    subs w10, w10, #1
    b.ne 3b
    ADR x9, ms
    mov w10, #16
    stp w10, wzr, [x9]
    str xzr, [x9, #MS_BIAS]
    ADR x0, pic
    mov w1, #16
    ADR x2, ms
    ADR x3, out
    ADR x4, tmp
    CKCALL _mip_chain
    ADR x9, out
    ldr w22, [x9, #(340 * 4)]       ; the last level
    ldr w23, [x9, #(256 * 4)]       ; the first smaller one
    and w22, w22, #255
    and w23, w23, #255
    sub w22, w22, w20
    sub w23, w23, w20
    cmp w22, #0
    cneg w22, w22, lt
    cmp w23, #0
    cneg w23, w23, lt
    cmp w22, #2
    ccmp w23, #2, #0, ls
    cset w0, ls
    CHECK "one grey", x20
    add w20, w20, #1
    cmp w20, #256
    b.lo 2b
    CSTR x0, "mip"
    bl _t_done
    LEAVE
