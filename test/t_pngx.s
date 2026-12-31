; _png_decode on many pictures, for test/png_run.py: standard input {u32 bytes, u32 lax, the file}, ended by 0 bytes;
; standard output {u32 width, height, RGBA}, 0 and 0 when it is refused
.include "test.inc"
.zerofill __DATA,__bss,head,8,3
.zerofill __DATA,__bss,size,8,3
.text
.p2align 2
nothing:
    mov x0, #0
    ret
FN _main
    ENTER
1:  ADR x0, head
    mov x1, #1
    mov x2, #8
    GOT x9, ___stdinp
    ldr x3, [x9]
    bl _fread
    ADR x9, head
    ldp w19, w20, [x9]
    cbz w19, 9f
    ADR x9, _assets_over            ; as with resource packs or without
    ADR x10, nothing
    cmp w20, #0
    csel x10, x10, xzr, ne
    str x10, [x9]
    mov x0, x19
    bl _malloc                      ; exactly as long as the file, for the guard pages
    mov x21, x0
    mov x1, #1
    mov x2, x19
    GOT x9, ___stdinp
    ldr x3, [x9]
    bl _fread
    mov x0, x21
    mov x1, x19
    ADR x2, size
    add x3, x2, #4
    CKCALL _png_decode
    mov x22, x0
    mov x0, x21
    bl _free
    ADR x0, size
    mov x1, #8
    bl put
    cbz x22, 1b
    ADR x9, size
    ldp w10, w11, [x9]
    umull x1, w10, w11
    lsl x1, x1, #2
    mov x0, x22
    bl put
    mov x0, x22
    bl _free
    b 1b
9:  GOT x9, ___stdoutp
    ldr x0, [x9]
    bl _fflush
    mov w0, #0
    LEAVE
put:
    ENTER
    mov x2, x1
    mov x1, #1
    GOT x9, ___stdoutp
    ldr x3, [x9]
    bl _fwrite
    LEAVE
