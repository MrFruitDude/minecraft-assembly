; No moving pistons, for tests that link entity.s or player.s without redstone.s: both ask what a piston moves.
; Weak, so a test or the real redstone.s may bring its own.
.include "macros.inc"
.include "parity.inc"
.text
    nop                             ; ld takes a weak symbol at the very start of an object for a strong one
    FN _blk_pistonboxes             ; -> 0 boxes. Only called while _blk_npistons is not 0
    .weak_definition _blk_pistonboxes
    mov w0, #0
    ret
.data
.p2align 2
.globl _blk_npistons
.weak_definition _blk_npistons
_blk_npistons: .long 0
