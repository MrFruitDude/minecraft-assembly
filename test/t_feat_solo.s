; Runs the features of Horizon's fixtures on real terrain and writes what they changed, for test/feat_solo.py:
;   fc_solo.bin    one placed feature alone           -> build/t_fc/solo.bin
;   fc_chunks.bin  whole chunks, one or nine of them  -> build/t_fc/chunks.bin, each record followed by the six heightmaps
;   fc_order.bin, fc_math.bin                          -> build/t_fc/order.bin, math.bin
; The terrain is this program's own, without structures (structure.s must not be linked). Formats: docs/oracle/features.md.
; Building: mkdir -p build/t_fc && sh test/t_feat.sh t_feat_solo && build/t_feat/t_feat_solo
.include "test.inc"
.include "parity.inc"
.include "worldgen.inc"
.include "feature.inc"
.include "featpriv.inc"
.set NMAX, 25
.set ROOM, 64 << 20
.zerofill __DATA,__bss,grid,NMAX*8,3        ; PC*, z then x
.zerofill __DATA,__bss,fresh,NMAX*8,3       ; the same as they were before any feature
.zerofill __DATA,__bss,tab,72,3
.zerofill __DATA,__bss,worlds,24*16,3       ; {i64 seed, u64 dim + 1, DW*}
.zerofill __DATA,__bss,_sb_dummy,8,3
.zerofill __DATA,__bss,marks,384*32,4
.zerofill __DATA,__bss,mask,384*32,4
.zerofill __DATA,__bss,g_out,8,3
.zerofill __DATA,__bss,g_n,4,2              ; chunks along a side: 3 or 5
.zerofill __DATA,__bss,g_key,32,3           ; seed, dim, cx, cz of the grid
.text
; x0 path -> x0 bytes or 0, x1 size
Lload:
    ENTER 16
    mov x1, sp
    bl _rt_read_file
    ldr x1, [sp]
    LEAVE
; Lmap(x0 names of 128 bytes, x1 bytes) -> x0 u32[] state ids
Lmap:
    ENTER
    mov x19, x0
    lsr x20, x1, #7
    lsl x0, x20, #2
    add x0, x0, #16
    bl _malloc
    mov x21, x0
    mov x22, #0
1:  cmp x22, x20
    b.hs 2f
    add x0, x19, x22, lsl #7
    ldrb w9, [x0]
    cbz w9, 2f
    bl _st_find
    str w0, [x21, x22, lsl #2]
    mvn w0, w0
    lsr w0, w0, #31
    CHECK "state in the pack", x22
    add x22, x22, #1
    b 1b
2:  mov x0, x21
    LEAVE
; Lworld(x0 seed, w1 dim) -> x0 DW*
Lworld:
    ENTER
    mov x20, x0
    add x21, x1, #1
    ADR x22, worlds
1:  ldp x9, x10, [x22]
    cbz x10, 2f
    cmp x9, x20
    ccmp x10, x21, #0, eq
    b.eq 3f
    add x22, x22, #24
    b 1b
2:  stp x20, x21, [x22]
    bl _wa_open
    mov x0, x20
    sub w1, w21, #1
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
    str x0, [x22, #16]
3:  ldr x0, [x22, #16]
    LEAVE
; Lprime(x0 PC*, x1 DD*): the six maps
Lprime:
    ldr x2, [x1, #DD_OPQ]
    ldp w3, w4, [x0, #PC_MINY]
    MOV32 x5, PC_BLOCKS
    add x5, x0, x5
    add x6, x0, #PC_MAPS
    mov w7, #0                      ; map
1:  mov w8, #0                      ; column
2:  mov w9, w4
3:  cbz w9, 4f
    sub w10, w9, #1
    lsl w10, w10, #8
    add w10, w10, w8
    ldrh w10, [x5, w10, uxtw #1]
    ldrb w10, [x2, x10]
    lsr w10, w10, w7
    tbnz w10, #0, 4f
    sub w9, w9, #1
    b 3b
4:  add w9, w9, w3
    strh w9, [x6], #2
    add w8, w8, #1
    cmp w8, #256
    b.ne 2b
    add w7, w7, #1
    cmp w7, #6
    b.ne 1b
    ret
; Leffects(x19 out, x20 PC*) -> x19, adds to w21: ticks, marks, block entities and entities as the raw records of
; test/feat_cases.py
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


; Lproto(x0 PC*, x1 DW*, w2 x, w3 z): terrain without structures, heightmaps and biomes. The rest of the chunk is 0.
Lproto:
    ENTER
    mov x19, x0
    mov x26, x1
    mov w20, w2
    mov w21, w3
    MOV32 x1, PC_SIZE
    bl _bzero
    stp w20, w21, [x19, #PC_X]
    ldr x9, [x26, #DW_WG]
    ldp w10, w11, [x9, #WG_DMINY]
    stp w10, w11, [x19, #PC_MINY]
    ldr x22, [x26, #DW_WT]
    mov x0, x22
    mov w1, w20
    mov w2, w21
    add x3, x19, #PC_BLOCKS
    ADR x4, marks
    ADR x5, mask
    bl _wg_chunk
    mov x0, x19
    ldr x1, [x26, #DW_DD]
    bl Lprime
    mov x0, x22
    add x1, x19, #PC_QUARTS
    bl _cm_quarts
    ldr w11, [x19, #PC_HEIGHT]
    lsr w11, w11, #2
    add x9, x19, #PC_BIOSET
    mov w12, #1
5:  mov w13, #1
6:  mov w14, #6
    madd w14, w12, w14, w13
    mul w14, w14, w11
    add x10, x19, #PC_QUARTS
    add x14, x10, x14, lsl #1
    mov w15, w11
7:  ldrh w16, [x14], #2
    lsr w17, w16, #6
    mov x0, #1
    lsl x0, x0, x16
    ldr x1, [x9, w17, uxtw #3]
    orr x1, x1, x0
    str x1, [x9, w17, uxtw #3]
    subs w15, w15, #1
    b.ne 7b
    add w13, w13, #1
    cmp w13, #5
    b.ne 6b
    add w12, w12, #1
    cmp w12, #5
    b.ne 5b
    LEAVE

; Lgrid(x0 seed, w1 dim, w2 cx, w3 cz, w4 side) -> x0 DW*: the side*side chunks around cx, cz as fresh terrain
Lgrid:
    ENTER 32
    stp x0, x1, [sp]
    stp w2, w3, [sp, #16]
    str w4, [sp, #24]
    mov x20, x0
    mov w21, w1
    mov w22, w2
    mov w23, w3
    mov w24, w4
    bl Lworld
    mov x19, x0
    mul w25, w24, w24
    ADR x9, g_key
    ldp x10, x11, [x9]
    ldp w12, w13, [x9, #16]
    ldr w14, [x9, #24]
    cmp x10, x20
    ccmp w11, w21, #0, eq
    ccmp w12, w22, #0, eq
    ccmp w13, w23, #0, eq
    ccmp w14, w24, #0, eq
    b.eq 3f
    str x20, [x9]
    str x21, [x9, #8]
    stp w22, w23, [x9, #16]
    str w24, [x9, #24]
    ADR x9, g_n
    str w24, [x9]
    mov w26, #0
2:  udiv w9, w26, w24
    msub w10, w9, w24, w26
    lsr w11, w24, #1
    sub w2, w22, w11
    add w2, w2, w10
    sub w3, w23, w11
    add w3, w3, w9
    ADR x9, fresh
    ldr x0, [x9, w26, uxtw #3]
    mov x1, x19
    bl Lproto
    add w26, w26, #1
    cmp w26, w25
    b.ne 2b
3:  mov w26, #0
4:  ADR x9, fresh
    ldr x1, [x9, w26, uxtw #3]
    ADR x9, grid
    ldr x0, [x9, w26, uxtw #3]
    ldr x20, [x0, #PC_BTICKS]
    ldr x21, [x0, #PC_FTICKS]
    MOV32 x2, PC_SIZE
    bl _memcpy
    mov x0, x20
    bl _free
    mov x0, x21
    bl _free
    add w26, w26, #1
    cmp w26, w25
    b.ne 4b
    mov x0, x19
    LEAVE

; Ltab(w0 dx, w1 dz): tab = the nine chunks around the one at dx, dz (from 0) of the grid. Leaf.
Ltab:
    ADR x9, g_n
    ldr w9, [x9]
    ADR x10, grid
    ADR x11, tab
    sub w0, w0, #1
    sub w1, w1, #1
    mov w12, #0
1:  mov w13, #0
2:  add w14, w1, w12
    madd w14, w14, w9, w0
    add w14, w14, w13
    ldr x14, [x10, w14, uxtw #3]
    str x14, [x11], #8
    add w13, w13, #1
    cmp w13, #3
    b.ne 2b
    add w12, w12, #1
    cmp w12, #3
    b.ne 1b
    ret

; Ldiff(x0 record of 48 bytes, w1 offset of its two counts): appends the changed blocks and the effects of the grid
; -> x0 end
Ldiff:
    ENTER
    mov x27, x0
    mov w28, w1
    add x19, x0, #48
    ADR x9, g_n
    ldr w9, [x9]
    mul w25, w9, w9
    mov w21, #0
    mov w26, #0
1:  ADR x9, grid
    ldr x20, [x9, w26, uxtw #3]
    ADR x9, fresh
    ldr x23, [x9, w26, uxtw #3]
    add x10, x20, #PC_BLOCKS
    add x11, x23, #PC_BLOCKS
    ldr w12, [x20, #PC_HEIGHT]
    lsl w12, w12, #8
    mov w13, #0
2:  add x16, x10, w13, uxtw #1
    add x17, x11, w13, uxtw #1
    ldp q0, q1, [x16]
    ldp q2, q3, [x17]
    cmeq v0.8h, v0.8h, v2.8h
    cmeq v1.8h, v1.8h, v3.8h
    and v0.16b, v0.16b, v1.16b
    uminv b0, v0.16b
    fmov w14, s0
    cbnz w14, 4f
    mov w14, #0
3:  ldrh w0, [x16, w14, uxtw #1]
    ldrh w1, [x17, w14, uxtw #1]
    cmp w0, w1
    b.eq 31f
    ldp w2, w3, [x20, #PC_X]
    add w2, w14, w2, lsl #4
    ubfx w4, w13, #4, #4
    add w3, w4, w3, lsl #4
    ldr w4, [x20, #PC_MINY]
    add w4, w4, w13, lsr #8
    str w2, [x19]
    strh w4, [x19, #4]
    strh w0, [x19, #6]
    str w3, [x19, #8]
    add x19, x19, #12
    add w21, w21, #1
31: add w14, w14, #1
    cmp w14, #16
    b.ne 3b
4:  add w13, w13, #16
    cmp w13, w12
    b.ne 2b
    add w26, w26, #1
    cmp w26, w25
    b.ne 1b
    str w21, [x27, w28, uxtw]
    mov w21, #0
    mov w26, #0
5:  ADR x9, grid
    ldr x20, [x9, w26, uxtw #3]
    bl Leffects
    add w26, w26, #1
    cmp w26, w25
    b.ne 5b
    add w28, w28, #4
    str w21, [x27, w28, uxtw]
    mov x0, x19
    LEAVE

; Lput(x0 end): writes from g_out to end into the file x28
Lput:
    ADR x9, g_out
    ldr x9, [x9]
    sub x2, x0, x9
    mov x0, x9
    mov x1, #1
    mov x3, x28
    b _fwrite

Lsolo:                              ; ---- one feature alone
    ENTER 16
    CSTR x0, "build/fixtures2/fc_solo.bin"
    bl Lload
    cbz x0, 9f
    mov x20, x0
    add x21, x0, x1
    CSTR x0, "build/t_fc/solo.bin"
    CSTR x1, "wb"
    bl _fopen
    mov x28, x0
    mov x27, #0
1:  ldr x0, [x20]
    ldrh w1, [x20, #16]
    ldp w2, w3, [x20, #24]
    mov w4, #3
    bl Lgrid
    mov x19, x0
    mov w0, #1
    mov w1, #1
    bl Ltab
    mov x0, x19
    ldp w1, w2, [x20, #24]
    ADR x3, tab
    bl _dc_begin
    ldrh w22, [x20, #18]
    ldr w23, [x20, #20]
    str w22, [x19, #DW_STEP]
    mov x0, x19
    mov w1, w23
    mov w2, w22
    bl _dc_seed
    ldr x9, [x19, #DW_DD]
    ldr x9, [x9, #DD_STEPS]
    add x9, x9, w22, uxtw #4
    ldr w10, [x9, #DS_N]
    cmp w23, w10
    cset w0, lo
    CHECK "feature index", x27
    ldr x9, [x19, #DW_DD]
    ldr x9, [x9, #DD_STEPS]
    add x9, x9, w22, uxtw #4
    ldr x9, [x9, #DS_LIST]
    ldr x1, [x9, w23, uxtw #3]
    mov x0, x19
    ldp w2, w4, [x19, #DW_CX]
    lsl w2, w2, #4
    lsl w4, w4, #4
    ldr w3, [x19, #DW_MINY]
    and w3, w3, #~15
    CKCALL _dc_run
    cmp w0, #0
    mov w9, #2
    csel w24, w1, w9, ne
    ADR x26, g_out
    ldr x26, [x26]
    ldp q0, q1, [x20]
    ldr q2, [x20, #32]
    stp q0, q1, [x26]
    str q2, [x26, #32]
    str w24, [x26, #32]
    add x0, x19, #DW_RND
    bl _wr_long
    str x0, [x26, #8]
    mov x0, x26
    mov w1, #36
    bl Ldiff
    bl Lput
    ldp w9, w10, [x20, #36]
    mov w11, #12
    umaddl x20, w9, w11, x20
    add x20, x20, #48
    add x20, x20, x10, lsl #5
    add x27, x27, #1
    cmp x20, x21
    b.lo 1b
    mov x0, x28
    bl _fclose
    str x27, [sp]
    CSTR x0, "features alone: %ld\n"
    bl _printf
9:  LEAVE

Lchunks:                            ; ---- whole chunks
    ENTER 16
    CSTR x0, "build/fixtures2/fc_chunks.bin"
    bl Lload
    cbz x0, 9f
    mov x20, x0
    add x21, x0, x1
    CSTR x0, "build/t_fc/chunks.bin"
    CSTR x1, "wb"
    bl _fopen
    mov x28, x0
    mov x27, #0
1:  ldr x0, [x20]
    ldrh w1, [x20, #8]
    ldp w2, w3, [x20, #12]
    ldrh w9, [x20, #10]
    cmp w9, #0
    mov w4, #3
    mov w10, #5
    csel w4, w10, w4, ne
    bl Lgrid
    mov x19, x0
    mov w25, #0                     ; stopped features
    ADR x9, g_n
    ldr w26, [x9]
    sub w26, w26, #2                ; decorated chunks along a side
    mov w24, #0
2:  mov w23, #0
3:  add w0, w23, #1
    add w1, w24, #1
    bl Ltab
    mov x0, x19
    ldp w1, w2, [x20, #12]
    lsr w9, w26, #1
    sub w1, w1, w9
    add w1, w1, w23
    sub w2, w2, w9
    add w2, w2, w24
    ADR x3, tab
    CKCALL _dc_chunk
    ldr w9, [x19, #DW_ERRS]
    add w25, w25, w9
    add w23, w23, #1
    cmp w23, w26
    b.ne 3b
    add w24, w24, #1
    cmp w24, w26
    b.ne 2b
    ADR x22, g_out
    ldr x22, [x22]
    ldp q0, q1, [x20]
    ldr q2, [x20, #32]
    stp q0, q1, [x22]
    str q2, [x22, #32]
    str w25, [x22, #28]
    mov x0, x22
    mov w1, #20
    bl Ldiff
    mov x22, x0
    ADR x9, g_n
    ldr w9, [x9]
    mul w9, w9, w9
    lsr w9, w9, #1
    ADR x10, grid
    ldr x1, [x10, w9, uxtw #3]
    add x1, x1, #PC_MAPS
    mov x2, #3072
    bl _memcpy
    add x0, x22, #3072
    bl Lput
    ldp w9, w10, [x20, #20]
    mov w11, #12
    umaddl x20, w9, w11, x20
    add x20, x20, #48
    add x20, x20, x10, lsl #5
    add x27, x27, #1
    cmp x20, x21
    b.lo 1b
    mov x0, x28
    bl _fclose
    str x27, [sp]
    CSTR x0, "areas decorated: %ld\n"
    bl _printf
9:  LEAVE

Lorder:                             ; ---- u16 dim, u16 step, u32 index, char name[72]
    ENTER 80
    CSTR x0, "build/t_fc/order.bin"
    CSTR x1, "wb"
    bl _fopen
    mov x28, x0
    mov w20, #0                     ; dimension
1:  mov x0, #0
    mov w1, w20
    bl Lworld
    ldr x19, [x0, #DW_DD]
    mov w21, #0                     ; step
2:  ldr w9, [x19, #DD_NSTEPS]
    cmp w21, w9
    b.hs 5f
    ldr x22, [x19, #DD_STEPS]
    add x22, x22, w21, uxtw #4
    mov w23, #0                     ; index
3:  ldr w9, [x22, #DS_N]
    cmp w23, w9
    b.hs 4f
    strh w20, [sp]
    strh w21, [sp, #2]
    str w23, [sp, #4]
    ldr x9, [x22, #DS_LIST]
    ldr x9, [x9, w23, uxtw #3]
    ldr x1, [x9, #PF_NAME]
    CSTR x9, "(none)"
    cmp x1, #0
    csel x1, x9, x1, eq
    add x0, sp, #8
    mov x2, #72
    bl _strncpy
    mov x0, sp
    mov x1, #80
    mov x2, #1
    mov x3, x28
    bl _fwrite
    add w23, w23, #1
    b 3b
4:  add w21, w21, #1
    b 2b
5:  add w20, w20, #1
    cmp w20, #3
    b.ne 1b
    mov x0, x28
    bl _fclose
    LEAVE

Lmath:                              ; ---- the fixture with our results
    ENTER
    CSTR x0, "build/fixtures2/fc_math.bin"
    bl Lload
    cbz x0, 9f
    mov x19, x0
    mov x20, x0
    add x21, x0, x1
1:  ldr w9, [x20]
    ldr d0, [x20, #8]
    cmp w9, #1
    b.hi 3f
    b.eq 2f
    bl _jm_sin
    fcvt d0, s0
    b 8f
2:  bl _jm_cos
    fcvt d0, s0
    b 8f
3:  cmp w9, #3
    b.hi 5f
    b.eq 4f
    bl _fj_sin
    b 8f
4:  bl _fj_cos
    b 8f
5:  cmp w9, #5
    b.eq 6f
    fmul d0, d0, d0                 ; feat_tree.s squares instead of pow(x, 2)
    b 8f
6:  fsqrt d0, d0
8:  str d0, [x20, #16]
    add x20, x20, #24
    cmp x20, x21
    b.lo 1b
    CSTR x0, "build/t_fc/math.bin"
    CSTR x1, "wb"
    bl _fopen
    mov x22, x0
    mov x0, x19
    sub x1, x21, x19
    mov x2, #1
    mov x3, x22
    bl _fwrite
    mov x0, x22
    bl _fclose
9:  LEAVE

FN _main
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP all: no data pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    MOV32 x0, ROOM
    bl _malloc
    ADR x9, g_out
    str x0, [x9]
    ADR x19, grid
    ADR x20, fresh
    mov w21, #NMAX
2:  mov x0, #1
    MOV32 x1, PC_SIZE
    bl _calloc
    str x0, [x19], #8
    mov x0, #1
    MOV32 x1, PC_SIZE
    bl _calloc
    str x0, [x20], #8
    subs w21, w21, #1
    b.ne 2b
    CSTR x0, "build/fixtures2/fc_states.bin"
    bl Lload
    cbz x0, 3f
    lsr x20, x1, #7
    bl Lmap
    mov x19, x0
    CSTR x0, "build/t_fc/map.bin"
    CSTR x1, "wb"
    bl _fopen
    mov x21, x0
    mov x0, x19
    mov x1, #4
    mov x2, x20
    mov x3, x21
    bl _fwrite
    mov x0, x21
    bl _fclose
3:  bl Lmath
    bl Lorder
    bl Lsolo
    bl Lchunks
    CSTR x0, "feat_solo"
    bl _t_done
    LEAVE
