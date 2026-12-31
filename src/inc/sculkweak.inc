; For a module that tells sculk.s what happened and is also linked without it, in its own test: calls that do nothing then.
; sculk.s has the real ones, and what the arguments are. ge.inc has the GE_* they take.
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                             ; the linker takes the first label of a section as a strong one, weak or not
.irp f, _ge_act, _ge_post, _bx_ge, _bx_ge0, _sculk_be_free, _sculk_be_save, _sculk_tick, _sculk_mob_died, _sculk_player_write, _sculk_player_read
    .globl \f
    .weak_definition \f
\f:
    mov w0, #0
    ret
.endr
.irp f, _sculk_xp, _sculk_player_died
    .globl \f
    .weak_definition \f
\f:
    mov w0, w1                          ; nothing takes the experience
    ret
.endr
.text
.p2align 2
