; A small level for unit tests that also writes down what it is told: the interface of test/stub_level.s (link one or
; the other), and a running hash of every sound, level event and note in _stub_log.
; x and z -32..31, y -64..63. Everything starts as state 0 (air).
;   _stub_names: a test's list of sound names, 0 at the end (at most 32); _stub_names_init() looks them up. A sound goes
;     into the log as its place in the list, 255 when it is not there, then volume and pitch, then where.
;   _stub_note(x0, x1, x2, x3): four more words for the log. Keeps x19 up
.include "macros.inc"
.include "parity.inc"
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
.macro SUBR
    stp x29, x30, [sp, #-32]!
    mov x29, sp
.endm
FN _lvl_get
    CELL
    b.hs 1f
    ADR x10, Lcells
    ldrh w0, [x10, w9, uxtw #1]
    ret
1:  mov w0, #0
    ret
FN _lvl_set
    CELL
    b.hs 1f
    ADR x10, Lcells
    ldrh w0, [x10, w9, uxtw #1]
    strh w4, [x10, w9, uxtw #1]
    ret
1:  mov w0, #-1
    ret
FN _lvl_loaded
    add w9, w1, #32
    add w10, w2, #32
    orr w9, w9, w10
    cmp w9, #64
    cset w0, lo
    ret
FN _lvl_light
    ADR x9, _stub_light
    ldr w0, [x9]
    ret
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
FN _lvl_be
    ADR x9, _stub_be
    ldr x0, [x9]
    ret
FN _lvl_schedule
    ADR x9, _stub_calls
    b Lcount
; _lvl_sound(LVL*, w1 sound id, d0-d2 where, s3 volume, s4 pitch)
FN _lvl_sound
    SUBR
    ADR x9, Lids
    mov x0, #0
1:  ldr w10, [x9, x0, lsl #2]
    cmp w10, w1
    b.eq 2f
    add x0, x0, #1
    cmp x0, #32
    b.ne 1b
    mov x0, #255
2:  fmov w1, s3
    fmov w2, s4
    orr x1, x1, x2, lsl #32
    fmov x2, d0
    fmov x3, d1
    str d2, [sp, #16]
    bl _stub_note
    ldr x0, [sp, #16]
    mov x1, #0
    mov x2, #0
    mov x3, #0
    bl _stub_note
    ldp x29, x30, [sp], #32
    ADR x9, _stub_calls+4
    b Lcount
; _lvl_event(LVL*, w1 event, w2, w3, w4 where, w5 data)
FN _lvl_event
    SUBR
    mov w0, w1
    orr x1, x5, x2, lsl #32
    mov w2, w3
    mov w3, w4
    bl _stub_note
    ldp x29, x30, [sp], #32
    ADR x9, _stub_calls+8
Lcount:
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
; FNV over whole words
FN _stub_note
    ADR x9, _stub_log
    ldr x10, [x9]
    MOV64 x11, 0x100000001b3
    .irp r, 0, 1, 2, 3
    eor x10, x10, x\r
    mul x10, x10, x11
    .endr
    str x10, [x9]
    ret
FN _stub_names_init
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    ADR x9, _stub_names
    ldr x19, [x9]
    ADR x20, Lids
    mov x0, x20
    mov w1, #255
    mov x2, #128
    bl _memset
    cbz x19, 2f
1:  ldr x0, [x19], #8
    cbz x0, 2f
    bl _snd_find
    str w0, [x20], #4
    b 1b
2:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; _stub_reset(): all air, counters, log and block entity cleared, light 0xF0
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
    ADR x9, _stub_log
    MOV64 x10, 0xcbf29ce484222325
    str x10, [x9]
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
.globl _stub_be, _stub_log, _stub_names
_stub_be: .quad 0
_stub_log: .quad 0
_stub_names: .quad 0
.globl _stub_calls              ; u32 schedule, sound, event
_stub_calls: .long 0, 0, 0
.zerofill __DATA,__bss,Lids,128,3
.zerofill __DATA,__bss,Lcells,64*128*64*2,4
