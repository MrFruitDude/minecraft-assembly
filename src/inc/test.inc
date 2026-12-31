; For test/t_*.s
.include "macros.inc"
.include "contract.inc"
; Call with ABI checking. Arguments as for a normal bl. Clobbers x16, x17.
.macro CKCALL f
    adrp x16, \f@PAGE
    add x16, x16, \f@PAGEOFF
    bl _ck_call
.endm
; x0 = pass flag. Records a failure under a name and an index register.
.macro CHECK name, idx
    mov x2, \idx
    CSTR x1, "\name"
    bl _t_check
.endm
