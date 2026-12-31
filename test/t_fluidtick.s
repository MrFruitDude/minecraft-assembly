; fluidtick.s against Horizon's answers: 12,000 single fluid ticks and 1,500 scenes run for many ticks. See docs/oracle/blocks.md.
;   tools/t.sh fluidtick blockplace blocktick redstone pack rng jmath ../test/stub_blocks
.include "test.inc"
FN _main
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    bl _sb_init
    tbnz w0, #31, 9f
    CSTR x0, "fluid"
    bl _sb_run
    mov w19, w0
    cmp w0, #1
    cset w0, lt
    CHECK "fluid cases", x19
    b 8f
9:  CSTR x0, "SKIP fluidtick: no pack\n"
    bl _printf
8:  CSTR x0, "fluidtick"
    bl _t_done
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
