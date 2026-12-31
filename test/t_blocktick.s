; blocktick.s against Horizon's answers: 48,000 neighbour and shape updates and 48,000 random and scheduled ticks. See docs/oracle/blocks.md.
;   tools/t.sh blocktick blockplace fluidtick redstone pack rng jmath ../test/stub_blocks
.include "test.inc"
FN _main
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    bl _sb_init
    tbnz w0, #31, 9f
    CSTR x0, "update"
    bl _sb_run
    mov w19, w0
    cmp w0, #1
    cset w0, lt
    CHECK "update cases", x19
    CSTR x0, "random"
    bl _sb_run
    mov w19, w0
    cmp w0, #1
    cset w0, lt
    CHECK "random cases", x19
    b 8f
9:  CSTR x0, "SKIP blocktick: no pack\n"
    bl _printf
8:  CSTR x0, "blocktick"
    bl _t_done
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
