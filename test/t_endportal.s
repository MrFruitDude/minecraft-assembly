; src/endportal.s on made-up worlds of 17x17x256 blocks. test/endportal_check.py makes them and compares every call of "set
; block" with a second version.   build/t_feat/t_endportal jobs.bin > made.bin       building: sh test/t_feat.sh t_endportal
; Job: i32 op (0 level, 1 ground, 2 place, 3 ensure, 4 open, 5 platform), a, x, y, z, x0, z0, top (0: no EO_TOP, else 1000 + its answer); then
; u16 states [256][17 z][17 x] from x0, 0, z0. Output: i32 result, x, y, z, calls; per call i32 x, y, z, state, flags.
.include "test.inc"
.include "endportal.inc"
.set JB_SIZE, 32 + 2*256*289
.zerofill __DATA,__bss,job,8,3
.zerofill __DATA,__bss,log,20*4096,3
.zerofill __DATA,__bss,nlog,8,3
.zerofill __DATA,__bss,air,8,3
.zerofill __DATA,__bss,outf,8,3
.text
; Lat(w1 x, w2 y, w3 z) -> x9 address of the state, or 0
Lat:
    ADR x9, job
    ldr x9, [x9]
    ldp w10, w11, [x9, #20]
    sub w1, w1, w10
    sub w3, w3, w11
    cmp w2, #256
    ccmp w1, #17, #2, lo
    ccmp w3, #17, #2, lo
    b.hs 1f
    mov w10, #17
    madd w10, w2, w10, w3
    mov w11, #17
    madd w10, w10, w11, w1
    add x9, x9, #32
    add x9, x9, w10, uxtw #1
    ret
1:  mov x9, #0
    ret
.macro SCRATCH                      ; a caller must not count on these
    MOV32 x10, 0xdeadbeef
.irp r, 1,2,3,4,5,6,7,8,9,11,12,13,14,15
    mov x\r, x10
.endr
.endm
Lcheckctx:
    cmp x0, #77
    b.ne 1f
    ret
1:  CSTR x0, "wrong context"
    b _rt_panic
Lget:
    stp x29, x30, [sp, #-16]!
    bl Lcheckctx
    bl Lat
    ADR x10, air
    cmp x9, #0
    csel x9, x9, x10, ne
    ldrh w0, [x9]
    SCRATCH
    ldp x29, x30, [sp], #16
    ret
Lset:
    stp x29, x30, [sp, #-16]!
    bl Lcheckctx
    ADR x9, nlog
    ldr x10, [x9]
    add x11, x10, #1
    str x11, [x9]
    ADR x9, log
    mov w11, #20
    madd x9, x10, x11, x9
    stp w1, w2, [x9]
    stp w3, w4, [x9, #8]
    str w5, [x9, #16]
    bl Lat
    cbz x9, 1f
    strh w4, [x9]
1:  SCRATCH
    ldp x29, x30, [sp], #16
    ret
Ltop:                               ; the height the job asks for: top - 1000
    stp x29, x30, [sp, #-16]!
    bl Lcheckctx
    ADR x9, job
    ldr x9, [x9]
    ldr w0, [x9, #28]
    sub w0, w0, #1000
    SCRATCH
    ldp x29, x30, [sp], #16
    ret
FN _main
    ENTER 96
    ldr x20, [x1, #8]
    mov w0, #1
    bl _dup
    CSTR x1, "wb"
    bl _fdopen
    ADR x9, outf
    str x0, [x9]
    mov w0, #2
    mov w1, #1
    bl _dup2
    mov x0, x20
    add x1, sp, #64
    bl _rt_read_file
    mov x20, x0
    ldr x9, [sp, #64]
    add x21, x0, x9
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    CSTR x0, "minecraft:air"
    bl _st_find
    ADR x9, air
    strh w0, [x9]
1:  cmp x20, x21
    b.hs 9f
    ADR x9, job
    str x20, [x9]
    ADR x9, nlog
    str xzr, [x9]
    mov x9, #77
    ADR x10, Lget
    ADR x11, Lset
    ADR x12, Ltop
    ldr w13, [x20, #28]
    cmp w13, #0
    csel x12, x12, xzr, ne
    stp x9, x10, [sp]
    stp x11, x12, [sp, #16]
    ldp w10, w11, [x20, #8]         ; place
    stp w10, w11, [sp, #36]
    ldr w12, [x20, #16]
    str w12, [sp, #44]
    str wzr, [sp, #32]
    mov x0, sp
    ldp w9, w4, [x20]
    cbz w9, 20f
    cmp w9, #2
    b.lo 21f
    b.eq 22f
    cmp w9, #4
    b.lo 23f
    b.eq 24f
    CKCALL _eport_platform
    b 8f
20: CKCALL _eport_level
    b 8f
21: CKCALL _eport_ground
    b 8f
22: mov w1, w10
    mov w2, w11
    mov w3, w12
    CKCALL _eport_place
    mov w0, #0
    b 8f
23: mov w1, w4
    add x2, sp, #36
    CKCALL _eport_ensure
    b 8f
24: mov w1, w4
    add x2, sp, #36
    CKCALL _eport_open
    mov w0, #0
8:  str w0, [sp, #32]
    ADR x9, nlog
    ldr x22, [x9]
    str w22, [sp, #48]
    ADR x23, outf
    add x0, sp, #32
    mov x1, #20
    mov x2, #1
    ldr x3, [x23]
    bl _fwrite
    ADR x0, log
    mov x1, #20
    mov x2, x22
    ldr x3, [x23]
    bl _fwrite
    MOV32 x9, JB_SIZE
    add x20, x20, x9
    b 1b
9:  ADR x9, outf
    ldr x0, [x9]
    bl _fclose
    mov w0, #0
    LEAVE
