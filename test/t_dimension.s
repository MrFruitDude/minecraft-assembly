; The limits of the three dimensions against the pack's own files, read here with Python:
;   ASFLAGS=-Ibuild/gen tools/t.sh dimension MODS
.include "test.inc"
.include "parity.inc"
.zerofill __DATA,__bss,lvl,LVL_SIZE,4
.text
FN _main
    ENTER 80
    mov w0, #60
    bl _alarm
    CSTR x0, "build/pack/26.4.1.pack"
    mov w1, #4
    bl _access
    cbz w0, 1f
    CSTR x0, "dimension: SKIP, no build/pack\n"
    bl _printf
    mov w0, #0
    b 9f
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    CSTR x0, "mkdir -p build/t_dimension"
    bl _system
    CSTR x0, "build/t_dimension/got"
    CSTR x1, "w"
    bl _fopen
    mov x21, x0
    mov w20, #0
2:  ADR x0, lvl
    mov w1, w20
    CKCALL _dim_set
    cmp w0, #0
    cset x0, eq
    CHECK "the pack has it", x20
    ADR x9, lvl
    ldr w10, [x9, #LVL_DIM]
    ldr w11, [x9, #LVL_FLAGS]
    ldrsw x12, [x9, #LVL_DMINY]
    ldrsw x13, [x9, #LVL_DHEIGHT]
    ldrsw x14, [x9, #LVL_LOGICAL]
    ldr s0, [x9, #LVL_AMBIENT]
    fcvt d0, s0
    ldr d1, [x9, #LVL_SCALE]
    stp x10, x11, [sp]
    stp x12, x13, [sp, #16]
    str x14, [sp, #32]
    stp d0, d1, [sp, #40]
    ; weather.rs sky_darken at midnight in a thunderstorm and at noon
    ADR x0, lvl
    mov w9, #18000
    str x9, [x0, #LVL_DAYTIME]
    fmov s0, #1.0
    stp s0, s0, [x0, #LVL_RAIN]
    bl _al_darken
    mov w22, w0
    ADR x0, lvl
    mov w9, #6000
    str x9, [x0, #LVL_DAYTIME]
    str xzr, [x0, #LVL_RAIN]
    bl _al_darken
    bfi w22, w0, #8, #8
    MOV32 w9, 0x00000b
    MOV32 w10, 0x000b0b
    cmp w20, #1
    csel w9, w10, w9, eq
    csel w9, wzr, w9, hi
    cmp w9, w22
    cset x0, eq
    CHECK "sky darken", x22
    mov x0, x21
    CSTR x1, "%lld %lld %lld %lld %lld %.6f %.6f\n"
    bl _fprintf
    add w20, w20, #1
    cmp w20, #3
    b.lo 2b
    mov x0, x21
    bl _fclose
    ADR x0, lvl
    mov w1, #3
    CKCALL _dim_set
    cmn w0, #1
    cset x0, eq
    CHECK "there is no fourth", #0
    ADR x9, lvl
    ldr w9, [x9, #LVL_DIM]
    cmp w9, #2
    cset x0, eq
    CHECK "and the third stays", #0
    ; dimension_type.rs OVERWORLD, NETHER, END
    CSTR x0, "printf '0 1 -64 384 384 0.000000 1.000000\n1 14 0 256 128 0.100000 8.000000\n2 1 0 256 256 0.250000 1.000000\n' | diff - build/t_dimension/got >&2"
    bl _system
    cmp w0, #0
    cset x0, eq
    CHECK "their values", #0
    ; The level the program starts with has the overworld's before anybody asks
    ADR x9, _lvl_main
    ldr q0, [x9, #LVL_DMINY]
    ldr d1, [x9, #LVL_SCALE]
    ADR x19, lvl
    str q0, [sp, #48]
    str d1, [sp, #64]
    mov x0, x19
    mov w1, #0
    bl _dim_set
    ldr q2, [x19, #LVL_DMINY]
    ldr d3, [x19, #LVL_SCALE]
    ldr q0, [sp, #48]
    ldr d1, [sp, #64]
    cmeq v0.2d, v0.2d, v2.2d
    uminv b0, v0.16b
    fmov w9, s0
    fcmp d1, d3
    ccmp w9, #0, #4, eq
    cset x0, ne
    CHECK "the level at the start", #0
    CSTR x0, "dimension"
    bl _t_done
9:  LEAVE
