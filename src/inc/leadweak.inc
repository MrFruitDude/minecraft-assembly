; For a module that asks about leads and is also linked without lead.s, in its own test: nobody is on one then.
; lead.s has the real ones, and what the arguments are.
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                             ; the linker takes the first label of a section as a strong one, weak or not
.irp f, _lead_on, _lead_set, _lead_drop, _lead_cut, _lead_let_go, _lead_tick, _lead_use, _lead_fence, _lead_fence_item, _lead_shears, _lead_write, _lead_read, _lead_gone, _lead_init
    .globl \f
    .weak_definition \f
\f:
.endr
    mov w0, #0
    ret
.globl _lead_keeps
.weak_definition _lead_keeps
_lead_keeps:                            ; this one answers in w9
    mov w9, #0
    ret
.text
.p2align 2
