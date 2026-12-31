; blockplace.s: which state an item places (30,044 contexts) and whether every state survives (30,000 cases that also
; update the shape), against Horizon's answers. See docs/oracle/blocks.md.
;   tools/t.sh blockplace blocktick fluidtick redstone pack rng jmath ../test/stub_blocks
.include "test.inc"
FN _main
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    bl _sb_init
    tbnz w0, #31, 9f
    CSTR x0, "survive"
    bl _sb_run
    mov w19, w0
    cmp w0, #1
    cset w0, lt
    CHECK "survive cases", x19
    CSTR x0, "place"
    bl _sb_run
    mov w19, w0
    cmp w0, #1
    cset w0, lt
    CHECK "place cases", x19
    bl _sb_grow
    CSTR x0, "hand"
    bl _sb_run
    mov w19, w0
    cmp w0, #1
    cset w0, lt
    CHECK "hand-written cases", x19
    bl _sb_hand
    CSTR x0, "use"
    bl _sb_run
    mov w19, w0
    cmp w0, #1
    cset w0, lt
    CHECK "hand use cases", x19
    b 8f
9:  CSTR x0, "SKIP blockplace: no pack\n"
    bl _printf
8:  CSTR x0, "blockplace"
    bl _t_done
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
