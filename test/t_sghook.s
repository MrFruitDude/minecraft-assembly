; A line for the test build: sgplace POOL|structure TARGET|NAME LEVELS X Y Z KEEP  ->  what _sg_place_jigsaw or _sg_place_structure said
; test/sg_place.py links it with a copy of main.s that knows the word
.include "macros.inc"
.include "contract.inc"
.text
FN _sg_hook                         ; (line)
    ENTER 1088
    add x9, sp, #64
    add x10, sp, #576
    add x11, sp, #48
    add x12, sp, #32
    add x13, x12, #4
    add x14, x12, #8
    add x15, sp, #52
    sub sp, sp, #64
    stp x9, x10, [sp]
    stp x11, x12, [sp, #16]
    stp x13, x14, [sp, #32]
    str x15, [sp, #48]
    CSTR x1, "%*s %500s %500s %d %d %d %d %d"
    bl _sscanf
    add sp, sp, #64
    cmp w0, #7
    mov w0, #-9
    b.ne 9f
    add x0, sp, #64
    CSTR x1, "structure"
    bl _strcmp
    cbz w0, 1f
    ADR x0, _lvl_main
    add x1, sp, #64
    add x2, sp, #576
    ldr w3, [sp, #48]
    add x4, sp, #32
    ldr w5, [sp, #52]
    bl _sg_place_jigsaw
    b 9f
1:  bl _gen_world
    add x1, sp, #576
    bl _sg_find
    mov w1, w0
    mov w0, #-8
    tbnz w1, #31, 9f
    ADR x0, _lvl_main
    ldr w2, [sp, #32]
    ldr w3, [sp, #40]
    asr w2, w2, #4
    asr w3, w3, #4
    bl _sg_place_structure
9:  LEAVE
