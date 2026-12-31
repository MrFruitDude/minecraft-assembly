; _save_path of save.s for tests without it: the folder in Lsp_root (a cstr) has region, entities and asm_chunks.
.data
.p2align 3
Lsp_names: .quad Lsp_e, Lsp_e, Lsp_r, Lsp_n, Lsp_a
Lsp_root: .quad 0
.section __TEXT,__cstring,cstring_literals
Lsp_e: .asciz ""
Lsp_r: .asciz "/region"
Lsp_n: .asciz "/entities"
Lsp_a: .asciz "/asm_chunks"
Lsp_s: .asciz "/"
Lsp_f: .asciz "%s%s%s%s"
.text
.p2align 2
.globl _save_path
_save_path:                         ; (out, x1 cap, w2 SP_*, x3 file or 0) -> length
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    ADR x9, Lsp_root
    ldr x9, [x9]
    ADR x10, Lsp_names
    ldr x10, [x10, w2, uxtw #3]
    ADR x11, Lsp_s
    ADR x12, Lsp_e
    cmp x3, #0
    csel x11, x12, x11, eq
    csel x3, x12, x3, eq
    sub sp, sp, #32
    stp x9, x10, [sp]
    stp x11, x3, [sp, #16]
    ADR x2, Lsp_f
    bl _snprintf
    mov sp, x29
    sxtw x0, w0
    ldp x29, x30, [sp], #48
    ret

; redstone.s for tests without it: no piston moves. Weak, so that a stub or redstone.s itself goes first.
.section __DATA,__data
.p2align 2
.globl _blk_npistons
.weak_definition _blk_npistons
_blk_npistons: .long 0
.text
.p2align 2
.globl _blk_pistonboxes
.weak_definition _blk_pistonboxes
_blk_pistonboxes:
    mov w0, #0
    ret
