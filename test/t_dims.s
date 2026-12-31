; Decorates chunks of the real terrain of any dimension, without structures: for each job fresh terrain of 3x3 chunks, then
; only the middle one is decorated. test/dim_check.py makes the jobs and compares the result with a second version.
;   build/t_feat/t_dims jobs.bin > made.bin          building: sh test/t_feat.sh t_dims
; Jobs of 32 bytes: i64 seed; i32 dim, cx, cz; i32 0[3]. The world is made anew when seed or dimension change, and the
; one before is freed first, as when a player changes dimension.
; Output per job: 64 bytes: i64 seed; i32 dim, cx, cz, lowest y, layers, features stopped by an error, changed blocks,
; effects, bytes of the effects, KB the world takes by now; i64 ns of the decoration; i64 bytes in use before the world was made. Then the terrain
; u16[9][layers*256], u16 biome[6*6*layers/4] (PC_QUARTS of the middle), u64 biomes[9][4] (PC_BIOSET), the changed
; blocks {i32 x; i16 y; u16 state; i32 z} and the effects as in build/t_feat/out.bin (test/feat_cases.py).
.include "test.inc"
.include "parity.inc"
.include "worldgen.inc"
.include "feature.inc"
.zerofill __DATA,__bss,tab,72,3
.zerofill __DATA,__bss,before,9*196608,4
.zerofill __DATA,__bss,_sb_dummy,8,3
.text
.include "dims.inc"
; Leffects(x19 out, x20 PC*) -> x19, adds to w21
Lpx:                                ; x9 PX*, w10 kind
    stp x29, x30, [sp, #-32]!
    stp x9, x10, [sp, #16]
1:  ldr x9, [sp, #16]
    cbz x9, 2f
    ldr x10, [x9, #PX_NEXT]
    str x10, [sp, #16]
    ldr w10, [sp, #24]
    ldr x2, [x9, #PX_LEN]
    stp w10, w2, [x19]
    ldp w11, w12, [x9, #PX_X]
    ldr w13, [x9, #PX_Z]
    stp w11, w12, [x19, #8]
    stp w13, wzr, [x19, #16]
    ldr x1, [x9, #PX_DATA]
    add x0, x19, #24
    add x10, x2, #7
    and x10, x10, #~7
    add x19, x0, x10
    add w21, w21, #1
    bl _memcpy
    b 1b
2:  ldp x29, x30, [sp], #32
    ret
Lticks:                             ; x9 TICK*, w10 count, w11 kind
    cbz w10, 2f
1:  stp w11, wzr, [x19]
    ldp w12, w13, [x9, #TICK_X]
    ldr w14, [x9, #TICK_Z]
    stp w12, w13, [x19, #8]
    ldp w12, w13, [x9, #TICK_KIND]  ; kind, delay
    cmp w11, #2
    lsl w15, w13, #8
    add w15, w15, w12
    csel w13, w15, w13, eq
    stp w14, w13, [x19, #16]
    add x19, x19, #24
    add w21, w21, #1
    add x9, x9, #TICK_SIZE
    subs w10, w10, #1
    b.ne 1b
2:  ret
Leffects:
    stp x29, x30, [sp, #-16]!
    ldr x9, [x20, #PC_BTICKS]
    ldr w10, [x20, #PC_NBT]
    mov w11, #1
    bl Lticks
    ldr x9, [x20, #PC_FTICKS]
    ldr w10, [x20, #PC_NFT]
    mov w11, #2
    bl Lticks
    mov w9, #0                      ; marks
    mov x10, #PC_MARKS
    add x10, x20, x10
3:  ldrb w11, [x10, w9, uxtw]
    cbz w11, 5f
    mov w12, #0
4:  lsr w13, w11, w12
    tbz w13, #0, 41f
    mov w13, #3
    stp w13, wzr, [x19]
    add w14, w12, w9, lsl #3
    ldp w15, w16, [x20, #PC_X]
    and w13, w14, #15
    add w15, w13, w15, lsl #4
    ubfx w13, w14, #4, #4
    add w16, w13, w16, lsl #4
    ldr w13, [x20, #PC_MINY]
    add w13, w13, w14, lsr #8
    stp w15, w13, [x19, #8]
    stp w16, wzr, [x19, #16]
    add x19, x19, #24
    add w21, w21, #1
41: add w12, w12, #1
    cmp w12, #8
    b.ne 4b
5:  add w9, w9, #1
    cmp w9, #3, lsl #12
    b.ne 3b
    ldr x9, [x20, #PC_BE]
    mov x10, #100
    bl Lpx
    ldr x9, [x20, #PC_ENT]
    mov x10, #101
    bl Lpx
    ldp x29, x30, [sp], #16
    ret

; Lput(x0 data, x1 bytes): to the output
Lput:
    mov x2, x1
    mov x1, #1
    ADR x9, outf
    ldr x3, [x9]
    b _fwrite
.zerofill __DATA,__bss,outf,8,3
.set H_SIZE, 64
.set M_JOB, 64
.set M_JOBEND, 72
.set M_SEED, 80
.set M_DIM, 88
.set M_DW, 96
.set M_OUT, 104
.set M_USED, 112
FN _main
    ENTER 224
    ldr x20, [x1, #8]
    mov w0, #1                      ; messages go to stderr, the result to the old stdout
    bl _dup
    CSTR x1, "wb"
    bl _fdopen
    ADR x9, outf
    str x0, [x9]
    mov w0, #2
    mov w1, #1
    bl _dup2
    mov x0, x20
    add x1, sp, #M_JOBEND
    bl _rt_read_file
    ldr x9, [sp, #M_JOBEND]
    add x9, x0, x9
    stp x0, x9, [sp, #M_JOB]
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    str xzr, [sp, #M_DW]
    MOV32 x0, 32000000
    bl _malloc
    str x0, [sp, #M_OUT]
    ADR x21, tab
    mov w22, #9
1:  mov x0, #1
    MOV32 x1, PC_SIZE
    bl _calloc
    str x0, [x21], #8
    subs w22, w22, #1
    b.ne 1b
Ljob:
    ldp x20, x9, [sp, #M_JOB]
    cmp x20, x9
    b.hs Lend
    ldr x21, [x20]
    ldr w22, [x20, #8]
    ldr x9, [sp, #M_DW]
    cbz x9, 2f
    ldr x10, [sp, #M_SEED]
    ldr w11, [sp, #M_DIM]
    cmp x10, x21
    ccmp w11, w22, #0, eq
    b.eq 3f
    bl _wa_close
2:  str x21, [sp, #M_SEED]
    str w22, [sp, #M_DIM]
    mov x0, #0                      ; every zone
    add x1, sp, #160
    bl _malloc_zone_statistics
    ldr x9, [sp, #160 + 8]          ; size_in_use
    str x9, [sp, #M_USED]
    bl _wa_open
    mov x0, x21
    mov w1, w22
    mov x2, #0
    mov x3, #0
    bl _wg_make
    mov x19, x0
    bl _tpl_make
    mov x0, x19
    bl _dc_make
    mov x0, x19
    bl _wt_new
    bl _dc_new
    str x0, [sp, #M_DW]
3:  ; terrain
    ADR x23, tab
    mov w24, #0
4:  mov w9, #3
    udiv w10, w24, w9
    msub w11, w10, w9, w24
    ldp w2, w3, [x20, #12]
    add w2, w2, w11
    sub w2, w2, #1
    add w3, w3, w10
    sub w3, w3, #1
    ldr x0, [x23, w24, uxtw #3]
    ldr x1, [sp, #M_DW]
    bl Lproto
    ldr x9, [x23, w24, uxtw #3]
    MOV32 x10, PC_BLOCKS
    add x1, x9, x10
    ADR x0, before
    MOV32 w10, 196608
    umaddl x0, w24, w10, x0
    ldr w2, [x9, #PC_HEIGHT]
    lsl x2, x2, #9
    bl _memcpy
    add w24, w24, #1
    cmp w24, #9
    b.ne 4b
    mov w0, #8
    bl _clock_gettime_nsec_np
    mov x25, x0
    ldr x0, [sp, #M_DW]
    ldp w1, w2, [x20, #12]
    mov x3, x23
    bl _dc_chunk
    mov w0, #8
    bl _clock_gettime_nsec_np
    sub x25, x0, x25
    mov x0, #0
    add x1, sp, #160
    bl _malloc_zone_statistics
    ldr x9, [sp, #160 + 8]
    ldr x10, [sp, #M_USED]
    sub x9, x9, x10
    lsr x9, x9, #10                 ; KB of this world
    str x9, [sp, #200]
    ; the head
    str x21, [sp]
    ldp w1, w2, [x20, #12]
    stp w22, w1, [sp, #8]
    str w2, [sp, #16]
    ldr x9, [x23, #4*8]
    ldp w10, w26, [x9, #PC_MINY]
    stp w10, w26, [sp, #20]
    ldr x9, [sp, #M_DW]
    ldr w9, [x9, #DW_ERRS]
    str w9, [sp, #28]
    str x25, [sp, #48]
    ldr x9, [sp, #M_USED]
    str x9, [sp, #56]
    ; changed blocks
    ldr x19, [sp, #M_OUT]
    mov x28, x19
    mov w24, #0
5:  ldr x9, [x23, w24, uxtw #3]
    ldp w14, w15, [x9, #PC_X]
    ldr w16, [x9, #PC_MINY]
    MOV32 x10, PC_BLOCKS
    add x9, x9, x10
    ADR x10, before
    MOV32 w11, 196608
    umaddl x10, w24, w11, x10
    lsl w11, w26, #8
    mov w12, #0
6:  ldrh w13, [x9], #2
    ldrh w17, [x10], #2
    cmp w13, w17
    b.eq 7f
    and w17, w12, #15
    add w17, w17, w14, lsl #4
    add w0, w16, w12, lsr #8
    stp w17, w0, [x19]
    strh w13, [x19, #6]
    ubfx w0, w12, #4, #4
    add w0, w0, w15, lsl #4
    str w0, [x19, #8]
    add x19, x19, #12
7:  add w12, w12, #1
    cmp w12, w11
    b.ne 6b
    add w24, w24, #1
    cmp w24, #9
    b.ne 5b
    sub x9, x19, x28
    mov w10, #12
    udiv w9, w9, w10
    str w9, [sp, #32]
    mov x27, x19
    mov w21, #0
    mov w24, #0
8:  ADR x9, tab
    ldr x20, [x9, w24, uxtw #3]
    bl Leffects
    add w24, w24, #1
    cmp w24, #9
    b.ne 8b
    sub x9, x19, x27
    stp w21, w9, [sp, #36]
    ldr w9, [sp, #200]
    str w9, [sp, #44]
    ; out
    mov x0, sp
    mov x1, #H_SIZE
    bl Lput
    mov w24, #0
9:  ADR x0, before
    MOV32 w10, 196608
    umaddl x0, w24, w10, x0
    lsl w1, w26, #9
    bl Lput
    add w24, w24, #1
    cmp w24, #9
    b.ne 9b
    ldr x0, [x23, #4*8]
    add x0, x0, #PC_QUARTS
    mov w1, #18                     ; 6*6*2 bytes a row of quarters, layers/4 rows
    mul w1, w1, w26
    bl Lput
    mov w24, #0
10: ldr x0, [x23, w24, uxtw #3]
    add x0, x0, #PC_BIOSET
    mov x1, #32
    bl Lput
    add w24, w24, #1
    cmp w24, #9
    b.ne 10b
    mov x0, x28
    sub x1, x19, x28
    bl Lput
    ldr x9, [sp, #M_JOB]
    add x9, x9, #32
    str x9, [sp, #M_JOB]
    b Ljob
Lend:
    ADR x9, outf
    ldr x0, [x9]
    bl _fclose
    mov w0, #0
    LEAVE
