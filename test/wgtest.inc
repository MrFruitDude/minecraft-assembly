; Shared by the worldgen tests that compare whole chunks: worlds by seed and dimension, the oracle's files and
; its block state numbering. Include after test.inc and worldgen.inc.
.zerofill __DATA,__bss,wg_worlds,32*32,4        ; {i64 seed, i32 dimension, i32 used, WG*, WT*}
.zerofill __DATA,__bss,wg_map,65536*4,4         ; oracle state -> state
.text
; x0 = file in build/fixtures2, x1 = record size -> x0 = bytes or 0 after a SKIP line, x1 = records
Lfx2:
    ENTER 544
    mov x19, x0
    mov x21, x1
    str x0, [sp]
    add x0, sp, #32
    mov x1, #512
    CSTR x2, "build/fixtures2/%s"
    bl _snprintf
    add x0, sp, #32
    add x1, sp, #16
    bl _rt_read_file
    mov x20, x0
    ldr x9, [sp, #16]
    udiv x22, x9, x21
    stp x19, x22, [sp]
    CSTR x0, "SKIP %s\n"
    cbz x20, 1f
    CSTR x0, "ran  %s (%ld records)\n"
1:  bl _printf
    mov x0, x20
    mov x1, x22
    LEAVE

; x0 = seed, w1 = dimension -> x0 = WG*, x1 = WT*, made on first use. INIT(WG*) runs once per generator.
Lworld:
    ENTER
    mov x19, x0
    mov w20, w1
    ADR x21, wg_worlds
1:  ldr w9, [x21, #12]
    cbz w9, 2f
    ldr x9, [x21]
    ldr w10, [x21, #8]
    cmp x9, x19
    ccmp w10, w20, #0, eq
    b.eq 3f
    add x21, x21, #32
    b 1b
2:  mov w9, #1
    stp w20, w9, [x21, #8]
    str x19, [x21]
    mov x0, x19
    mov w1, w20
    CKCALL _wg_new
    str x0, [x21, #16]
    bl Linit
    ldr x0, [x21, #16]
    CKCALL _wt_new
    str x0, [x21, #24]
3:  ldp x0, x1, [x21, #16]
    LEAVE

; fills wg_map from wg_states.bin -> w0 = 1 when it exists
Lstates:
    ENTER
    CSTR x0, "wg_states.bin"
    mov x1, #128
    bl Lfx2
    cbz x0, 9f
    mov x19, x0
    mov x20, x1
    ADR x21, wg_map
    mov x22, #0
1:  mov x0, x19
    bl _st_find
    str w0, [x21, x22, lsl #2]
    mvn w0, w0
    lsr w0, w0, #31
    CHECK "oracle state known", x22
    add x19, x19, #128
    add x22, x22, #1
    cmp x22, x20
    b.ne 1b
    mov w0, #1
9:  LEAVE

; x0 = our blocks, x1 = wg_blocks record -> x0 = blocks equal, x1 = blocks, w2 = first index that differs or -1
Lsame:
    ldr w9, [x1, #28]
    lsl w9, w9, #8
    add x1, x1, #32
    ADR x10, wg_map
    mov w11, #0
    mov w12, #0
    mov w2, #-1
1:  ldrh w13, [x0, w11, uxtw #1]
    ldrh w14, [x1, w11, uxtw #1]
    ldr w14, [x10, w14, uxtw #2]
    cmp w13, w14
    b.eq 2f
    cmn w2, #1
    csel w2, w11, w2, eq
    b 3f
2:  add w12, w12, #1
3:  add w11, w11, #1
    cmp w11, w9
    b.ne 1b
    mov w0, w12
    mov w1, w9
    ret
