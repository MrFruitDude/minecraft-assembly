; redstone.s against Horizon's recorded answers. See docs/oracle/blocks.md.
;   tools/t.sh redstone blockplace blocktick fluidtick pack rng jmath ../test/stub_blocks
.include "test.inc"
FN _main
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    bl _sb_init
    tbnz w0, #31, 9f
    CSTR x0, "redstone"
    bl _sb_run
    mov w19, w0
    cmp w0, #1
    cset w0, lt
    CHECK "redstone cases", x19
    b 8f
9:  CSTR x0, "SKIP redstone: no pack\n"
    bl _printf
8:  CSTR x0, "redstone"
    bl _t_done
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
