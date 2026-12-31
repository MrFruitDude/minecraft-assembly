; What the window sent while a tick waited: _cl_keep and _cl_events of client.s, with a window and screens of our own.
; sh build/t_wait/keep.sh
.include "test.inc"
.include "contract.inc"
.zerofill __DATA,__bss,is,IS_SIZE,3
.zerofill __DATA,__bss,at,4,2
.zerofill __DATA,__bss,n,4,2
.zerofill __DATA,__bss,took,4,2             ; the screens take every key
.zerofill __DATA,__bss,seen,4*1024,3          ; codes in the order they came
.zerofill __DATA,__bss,nseen,4,2
.text
.p2align 2
FN _win_event                               ; n events left: type and code from the list
    ADR x9, at
    ldr w10, [x9]
    ADR x11, n
    ldr w11, [x11]
    cmp w10, w11
    b.hs 1f
    ADR x12, evs
    add x12, x12, w10, uxtw #3
    ldp w12, w13, [x12]
    stp w12, w13, [x0]
    stp xzr, xzr, [x0, #8]
    fmov s0, #2.0
    str s0, [x0, #IE_LINES]
    add w10, w10, #1
    str w10, [x9]
    mov w0, #1
    ret
1:  mov w0, #0
    ret
note:
    ADR x9, nseen
    ldr w10, [x9]
    ADR x11, seen
    str w0, [x11, w10, uxtw #2]
    add w10, w10, #1
    str w10, [x9]
    ADR x9, took
    ldr w0, [x9]
    ret
FN _ui_key
    b note
FN _ui_char
    b note
FN _ui_mouse
    b note
FN _ui_scroll
    mov w0, #99
    b note
.section __TEXT,__const
.p2align 2
evs:
    .long IE_KEY, 53, IE_REPEAT, 13, IE_CHAR, 97, IE_DOWN, 1, IE_SCROLL, 0      ; came while the tick waited
    .long IE_KEY, 18, IE_DOWN, 0                                                ; in the frame after it
.text
.p2align 2
.macro BATCH from, to
    ADR x9, at
    mov w10, #\from
    str w10, [x9]
    ADR x9, n
    mov w10, #\to
    str w10, [x9]
.endm
.macro SEEN i, v, name
    ADR x9, seen
    ldr w9, [x9, #4*\i]
    IS "\name", w9, #\v
.endm
.macro COUNTS v, name
    ADR x9, nseen
    ldr w9, [x9]
    IS "\name", w9, #\v
.endm
.macro IS name, r, v
    mov w10, \r
    mov w11, \v
    cmp w10, w11
    mov x20, x10
    cset w0, eq
    CHECK "\name", x20
.endm
FN _main
    ENTER 16
    BATCH 0, 5
    CKCALL _cl_keep
    COUNTS 0, "nothing is handled while it waits"
    BATCH 5, 7
    ADR x0, is
    CKCALL _cl_events
    COUNTS 6, "all but the repeated key"
    SEEN 0, 53, "Escape first"
    SEEN 1, 97, "then the letter"
    SEEN 2, 1, "the right button"
    SEEN 3, 99, "the wheel"
    SEEN 4, 18, "then what is new"
    SEEN 5, 0, "in its order"
    ADR x19, is
    ldrb w9, [x19, #IS_PRESSED+53/8]
    IS "Escape is pressed for the world", w9, #(1 << (53 & 7))
    ldrb w9, [x19, #IS_PRESSED+18/8]
    IS "and the number key", w9, #(1 << (18 & 7))
    ldr w9, [x19, #IS_BPRESSED]
    IS "both buttons", w9, #3
    ldr s0, [x19, #IS_SCROLL]
    fcvtzs w9, s0
    IS "the wheel's lines", w9, #2
    BATCH 7, 7
    ADR x0, is
    CKCALL _cl_events
    COUNTS 6, "each only once"
    ldr w9, [x19, #IS_BPRESSED]
    IS "nothing pressed in the next frame", w9, #0
    mov w19, #0                     ; more than fit: 300 times 4
1:  BATCH 0, 5
    CKCALL _cl_keep
    add w19, w19, #1
    cmp w19, #300
    b.lo 1b
    ADR x9, nseen
    str wzr, [x9]
    BATCH 7, 7
    ADR x0, is
    CKCALL _cl_events
    COUNTS 512, "512 at most"
    CSTR x0, "keep"
    bl _t_done
    LEAVE
