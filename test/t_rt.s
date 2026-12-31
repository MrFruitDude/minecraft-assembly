;   tools/t.sh rt
.include "test.inc"
FN _main
    ENTER 64
    mov x0, sp
    MOV64 x1, -9223372036854775807
    CKCALL _rt_itoa
    cmp x0, #20
    cset x0, eq
    CHECK "itoa length", #0
    mov x0, sp
    CSTR x1, "-9223372036854775807"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "itoa text", #0
    mov x0, sp
    mov x1, #0
    CKCALL _rt_itoa
    ldrh w9, [sp]
    cmp w9, #'0'
    cset x0, eq
    CHECK "itoa zero", #0
    mov x0, sp
    fmov d0, #-2.5
    mov w1, #2
    CKCALL _rt_ftoa
    mov x0, sp
    CSTR x1, "-2.50"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "ftoa", #0
    CSTR x0, "build/t_rt/a/b"
    CKCALL _rt_mkdirs
    CSTR x0, "build/t_rt/a/b/f"
    CSTR x1, "hello"
    mov x2, #5
    CKCALL _rt_write_file
    cmp w0, #0
    cset x0, eq
    CHECK "write", #0
    CSTR x0, "build/t_rt/a/b/f"
    add x1, sp, #32
    CKCALL _rt_read_file
    CSTR x1, "hello"
    bl _strcmp
    ldr x9, [sp, #32]
    cmp x9, #5
    ccmp w0, #0, #0, eq
    cset x0, eq
    CHECK "read back", #0
    CSTR x0, "nope/nope"
    add x1, sp, #32
    CKCALL _rt_read_file
    cmp x0, #0
    cset x0, eq
    CHECK "missing file", #0
    CSTR x0, "a"
    mov x1, #1
    CKCALL _rt_hash64
    MOV64 x9, 0xaf63dc4c8601ec8c
    cmp x0, x9
    cset x0, eq
    CHECK "fnv1a", #0
    CSTR x0, "rt"
    bl _t_done
    LEAVE
