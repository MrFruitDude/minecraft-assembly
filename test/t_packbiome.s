; biomecol.s with the colour maps of resource packs, for "python3 -I test/respack_run.py colours": the chosen packs of
; RP_HOME, then the biome colours as they are to standard output, u32[8][256]
.include "test.inc"
.text
.p2align 2
FN _main
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    bl _assets_open
    bl _opt_new
    mov x19, x0
    CSTR x0, "RP_HOME"
    bl _getenv
    mov x20, x0
    CSTR x1, "options.txt"
    bl _chdir
    mov x0, x19
    CSTR x1, "options.txt"
    bl _opt_load
    CSTR x0, "."
    mov x1, x19
    bl _rp_init
    CKCALL _bc_init
    mov w19, w0
    CKCALL _bc_init                 ; as after another choice
    orr w19, w19, w0
    bl _bc_colours
    mov x1, #4
    mov x2, #2048
    GOT x9, ___stdoutp
    ldr x3, [x9]
    bl _fwrite
    GOT x9, ___stdoutp
    ldr x0, [x9]
    bl _fflush
    mov w0, w19
    LEAVE
