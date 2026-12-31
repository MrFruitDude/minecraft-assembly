; For a module that asks what /attribute changed and is also linked without gamecmd.s, in its own test: the value stays then.
; gamecmd.s has the real ones, and what the arguments are.
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                             ; the linker takes the first label of a section as a strong one, weak or not
.irp f, _gc_attr, _gc_attr_mob
    .globl \f
    .weak_definition \f
\f:
    ret
.endr
.text
.p2align 2
