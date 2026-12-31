; An empty world.s for tests that link player.s or ray.s but keep their entities on test/stub_level.s: those two name
; _lvl_main and the block access of world.s, whose _lvl_get and _lvl_light would collide with the small level.
; All weak, so a test or another stand-in may bring its own.
.include "macros.inc"
.include "parity.inc"
.macro EMPTY name
    FN \name
    .weak_definition \name
    mov x0, #0
    ret
.endm
.text
    nop                             ; ld takes a weak symbol at the very start of an object for a strong one
    EMPTY _world_get_block          ; (x, y, z) -> state: air
    EMPTY _world_set_block
    EMPTY _world_get_chunk          ; (cx, cz) -> NULL: not loaded
.data
.p2align 4
.globl _lvl_main
.weak_definition _lvl_main
_lvl_main: .space LVL_SIZE
