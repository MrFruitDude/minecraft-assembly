; A small level for unit tests: the _lvl_* interface of docs/PARITY.md over a flat array of u16 states,
; x and z -32..31, y -64..63. Everything starts as state 0 (air). Link it instead of level.s.
.include "macros.inc"
.include "parity.inc"

; w1 x, w2 y, w3 z -> x9 = cell index, carry set (b.hs) when outside
.macro CELL
    add w9, w1, #32
    add w10, w2, #64
    add w11, w3, #32
    lsr w12, w9, #6
    orr w12, w12, w10, lsr #7
    orr w12, w12, w11, lsr #6
    add w10, w11, w10, lsl #6
    add w9, w9, w10, lsl #6
    cmp w12, #1             ; carry set when any coordinate was out of range
.endm


; _lvl_get(LVL*, x, y, z) -> state
FN _lvl_get
    CELL
    b.hs 1f
    ADR x10, Lcells
    ldrh w0, [x10, w9, uxtw #1]
    ret
1:  mov w0, #0
    ret

; _lvl_set(LVL*, x, y, z, state, flags) -> old state or -1
FN _lvl_set
    CELL
    b.hs 1f
    ADR x10, Lcells
    ldrh w0, [x10, w9, uxtw #1]
    strh w4, [x10, w9, uxtw #1]
    ret
1:  mov w0, #-1
    ret

; _lvl_loaded(LVL*, x, z) -> 1 inside the array
FN _lvl_loaded
    add w9, w1, #32
    add w10, w2, #32
    orr w9, w9, w10
    cmp w9, #64
    cset w0, lo
    ret

; _lvl_light(LVL*, x, y, z) -> _stub_light, 0xF0 unless a test changes it
FN _lvl_light
    ADR x9, _stub_light
    ldr w0, [x9]
    ret

; _lvl_height(LVL*, x, z) -> y above the highest cell that is not state 0, or -64
FN _lvl_height
    mov w3, w2
    mov w2, #63
1:  CELL
    b.hs 3f
    ADR x10, Lcells
    ldrh w0, [x10, w9, uxtw #1]
    cbnz w0, 2f
    sub w2, w2, #1
    cmp w2, #-64
    b.ge 1b
2:  add w0, w2, #1
    ret
3:  mov w0, #-64
    ret

; _lvl_be(...) -> the block entity a test put into _stub_be, else NULL
FN _lvl_be
    ADR x9, _stub_be
    ldr x0, [x9]
    ret

FN _lvl_schedule
    ADR x9, _stub_calls
    b Lcount
FN _lvl_sound
    ADR x9, _stub_calls+4
    b Lcount
FN _lvl_event
    ADR x9, _stub_calls+8
Lcount:
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret

; _stub_reset(): all air, counters and block entity cleared, light 0xF0
FN _stub_reset
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, Lcells
    mov w1, #0
    mov w2, #(64*128*64*2)
    bl _memset
    ADR x9, _stub_calls
    str xzr, [x9]
    str wzr, [x9, #8]
    ADR x9, _stub_be
    str xzr, [x9]
    ADR x9, _stub_light
    mov w10, #0xF0
    str w10, [x9]
    ldp x29, x30, [sp], #16
    ret

.data
.p2align 4
.globl _stub_level
_stub_level:
    .long -64, 128, 0, 1        ; min y, height, overworld, simulated here
    .long 1, 2                  ; has skylight, normal difficulty
    .quad 0, 0                  ; game time, day time
    .long 0, 0                  ; rain, thunder
    .quad 1234, 0               ; seed
    .quad 0x5DEECE66D ^ 42, 0, 0, 0   ; level random, Java seed 42
    .quad 0, 0
    .space LVL_SIZE - 112
.globl _stub_light
_stub_light: .long 0xF0
.p2align 3
.globl _stub_be
_stub_be: .quad 0
.globl _stub_calls              ; u32 schedule, sound, event
_stub_calls: .long 0, 0, 0
.zerofill __DATA,__bss,Lcells,64*128*64*2,4
