; For a module that counts statistics and is also linked without stats.s, in its own test: calls that do nothing then.
; stats.s has the real ones, and what the arguments are.
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                             ; the linker takes the first label of a section as a strong one, weak or not
.irp f, _stat_add, _stat_custom, _stat_used, _stat_broke, _stat_dropped, _stat_crafted, _stat_tenths, _stat_fall, _stat_opened
    .globl \f
    .weak_definition \f
\f:
    ret
.endr
.text
.p2align 2
