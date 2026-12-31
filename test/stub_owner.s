; Stands in for auth.s where a test decides who owns the game: _owner is what _auth_is_owner says.
.include "macros.inc"
.data
.p2align 2
.globl _owner
_owner: .long 1
FN _auth_is_owner
    ADR x9, _owner
    ldr w0, [x9]
    ret
