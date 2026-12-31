; Runs configured features at one origin in small worlds made by a formula and writes what changed.
; Input: build/fixtures2/f2_{names,states,cases}.bin (Horizon's), or build/t_feat/own_* when they are missing or an
; argument is given. Output: build/t_feat/out.bin, map.bin (state ids), ids.bin (block names by state id).
;   python3 -I test/feat_cases.py make && build/t_feat/t_feat_cases own && python3 -I test/feat_cases.py show
; Building: sh test/t_feat.sh t_feat_cases (see docs/PARITY-features2.md). Formats: docs/oracle/features2.md.
.include "test.inc"
.include "parity.inc"
.include "worldgen.inc"
.include "feature.inc"
.set COLUMNS, 384*2*16
.set SETUP, 72 + COLUMNS
.set ROOM, 80 + 885000*12 + 4000000
.zerofill __DATA,__bss,tab,72,3
.zerofill __DATA,__bss,worlds,24*16,3       ; {i64 seed, u64 dim + 1, DW*}
.zerofill __DATA,__bss,_sb_dummy,8,3
.zerofill __DATA,__bss,before,9*196608,4
.section __TEXT,__cstring,cstring_literals
Lfix_n: .asciz "build/fixtures2/f2_names.bin"
Lfix_s: .asciz "build/fixtures2/f2_states.bin"
Lfix_c: .asciz "build/fixtures2/f2_cases.bin"
Lown_n: .asciz "build/t_feat/own_names.bin"
Lown_s: .asciz "build/t_feat/own_states.bin"
Lown_c: .asciz "build/t_feat/own_cases.bin"
.text
; x0 path -> x0 bytes or 0, x1 size
Lload:
    ENTER 16
    mov x1, sp
    bl _rt_read_file
    ldr x1, [sp]
    LEAVE
; Lsave(x0 path, x1 data, x2 bytes)
Lsave:
    ENTER
    mov x19, x1
    mov x20, x2
    CSTR x1, "wb"
    bl _fopen
    mov x21, x0
    mov x0, x19
    mov x1, #1
    mov x2, x20
    mov x3, x21
    bl _fwrite
    mov x0, x21
    bl _fclose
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
; Lchunk(x0 PC*, x1 setup, x2 state map, w3 cx, w4 cz, x5 DW*)
Lchunk:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    stp w3, w4, [x19, #PC_X]
    ldp w9, w10, [x5, #DW_MINY]
    sub w10, w10, w9
    stp w9, w10, [x19, #PC_MINY]
    mov w22, w10                    ; layers
    str wzr, [x19, #PC_FLAGS]
    stp xzr, xzr, [x19, #PC_BE]
    str xzr, [x19, #PC_NBT]
    str xzr, [x19, #PC_NFT]
    stp xzr, xzr, [x19, #PC_BIOSET]
    stp xzr, xzr, [x19, #PC_BIOSET + 16]
    mov x0, #PC_MARKS
    add x0, x19, x0
    mov w1, #0
    mov x2, #12288
    bl _memset
    mov x0, x20
    bl _biome_find
    mov w9, #1
    lsr w10, w0, #6
    add x10, x19, w10, uxtw #3
    lsl x9, x9, x0
    str x9, [x10, #PC_BIOSET]
    add x9, x19, #PC_QUARTS
    mov w10, #(36*96)
1:  strh w0, [x9], #2
    subs w10, w10, #1
    b.ne 1b
    ldp w23, w24, [x19, #PC_X]
    lsl w23, w23, #4
    lsl w24, w24, #4
    MOV32 x25, PC_BLOCKS
    add x25, x19, x25
    mov w9, #0                      ; z * 16 + x
2:  and w10, w9, #15
    add w10, w10, w23
    lsr w11, w9, #4
    add w11, w11, w24
    asr w12, w10, #2
    add w12, w12, w11, asr #3
    and w12, w12, #3                ; b
    asr w13, w10, #3
    add w13, w13, w11, asr #2
    and w13, w13, #3                ; c
    add w12, w13, w12, lsl #2
    mov w13, #768
    umull x12, w12, w13
    add x12, x12, x20
    add x12, x12, #72
    add x13, x25, w9, uxtw #1
    mov w14, w22
3:  ldrh w15, [x12], #2
    ldr w15, [x21, w15, uxtw #2]
    strh w15, [x13]
    add x13, x13, #512
    subs w14, w14, #1
    b.ne 3b
    add w9, w9, #1
    cmp w9, #256
    b.ne 2b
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
; the guarded call: x1 = {CF*, x, y, z}
Lcall:
    ldp w3, w4, [x1, #8]
    ldr w5, [x1, #16]
    ldr x2, [x1]
    add x1, x0, #DW_RND
    b _fe_feature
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

; ids.bin: 128 bytes with the block's name per state
Lids:
    ENTER
    mov w0, #SEC_BLOCKS
    mov x1, sp
    mov x1, #0
    bl _pack_sec
    mov x19, x0
    mov x0, #1
    MOV32 x1, 128*65536
    bl _calloc
    mov x20, x0
    mov w21, #0                     ; states done
    CSTR x0, "minecraft:block"
    str x0, [x29, #160]
    mov w22, #0                     ; block
1:  ldr x0, [x29, #160]
    mov w1, w22
    bl _reg_name
    cbz x0, 3f
    mov x23, x0
    add x9, x19, x22, lsl #6
    ldp w24, w25, [x9, #BK_FIRST]
2:  add x0, x20, x24, lsl #7
    mov x1, x23
    mov x2, #127
    bl _strncpy
    add w24, w24, #1
    cmp w24, w21
    csel w21, w24, w21, hi
    subs w25, w25, #1
    b.ne 2b
    add w22, w22, #1
    b 1b
3:  CSTR x0, "build/t_feat/ids.bin"
    mov x1, x20
    lsl x2, x21, #7
    bl Lsave
    mov x0, x20
    bl _free
    LEAVE

.set M_NAMES, 0
.set M_MAP, 8
.set M_SETUPS, 16
.set M_SMAP, 24
.set M_END, 32
.set M_OUT, 40
.set M_CALL, 48                     ; CF*, x, y, z
.set M_FILE, 72
.set M_N, 80
.set M_START, 88
FN _main
    ENTER 128
    mov w28, w0                     ; more than 1: own cases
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
    bl Lids
    CSTR x0, "build/t_feat/setups.bin"
    bl Lload
    cbz x0, Lnone
    add x9, x0, #2, lsl #12         ; behind the 64 state names
    str x9, [sp, #M_SETUPS]
    mov x1, #8192
    bl Lmap
    str x0, [sp, #M_SMAP]
    cmp w28, #1
    b.gt 2f
    ADR x0, Lfix_c
    bl Lload
    cbz x0, 2f
    mov x20, x0
    add x9, x0, x1
    str x9, [sp, #M_END]
    ADR x0, Lfix_n
    bl Lload
    str x0, [sp, #M_NAMES]
    ADR x0, Lfix_s
    bl Lload
    b 3f
2:  CSTR x0, "own cases, nothing to compare with\n"
    bl _printf
    ADR x0, Lown_c
    bl Lload
    cbz x0, Lnone
    mov x20, x0
    add x9, x0, x1
    str x9, [sp, #M_END]
    ADR x0, Lown_n
    bl Lload
    str x0, [sp, #M_NAMES]
    ADR x0, Lown_s
    bl Lload
3:  mov x21, x1
    bl Lmap
    str x0, [sp, #M_MAP]
    mov x1, x0
    lsr x2, x21, #5
    CSTR x0, "build/t_feat/map.bin"
    bl Lsave
    MOV32 x0, ROOM
    bl _malloc
    str x0, [sp, #M_OUT]
    ADR x21, tab
    mov w22, #9
4:  mov x0, #1
    MOV32 x1, PC_SIZE
    bl _calloc
    str x0, [x21], #8
    subs w22, w22, #1
    b.ne 4b
    CSTR x0, "build/t_feat/out.bin"
    CSTR x1, "wb"
    bl _fopen
    str x0, [sp, #M_FILE]
    str xzr, [sp, #M_N]

Lcase:                              ; x20 = record
    ldrh w9, [x20, #26]
    mov w10, #SETUP & 0xffff
    umull x9, w9, w10
    ldr x10, [sp, #M_SETUPS]
    add x22, x10, x9                ; setup
    ldr x0, [x20, #8]
    ldr w1, [x22, #64]
    bl Lworld
    mov x19, x0
    ldr w9, [x20, #28]
    ldr w10, [x20, #36]
    asr w23, w9, #4
    asr w24, w10, #4
    mov w25, #0
1:  mov w9, #3
    udiv w10, w25, w9
    msub w11, w10, w9, w25
    add w3, w23, w11
    sub w3, w3, #1
    add w4, w24, w10
    sub w4, w4, #1
    ADR x9, tab
    ldr x0, [x9, x25, lsl #3]
    mov x1, x22
    ldr x2, [sp, #M_SMAP]
    mov x5, x19
    bl Lchunk
    add x25, x25, #1
    cmp x25, #9
    b.ne 1b
    mov x0, x19
    mov w1, w23
    mov w2, w24
    ADR x3, tab
    bl _dc_begin
; edits
    ldr w25, [x20, #52]
    add x26, x20, #80
2:  cbz w25, 3f
    ldrsb w1, [x26]
    ldrsb w3, [x26, #1]
    ldrsh w2, [x26, #2]
    ldrh w4, [x26, #4]
    ldr x9, [sp, #M_MAP]
    ldr w4, [x9, w4, uxtw #2]
    ldp w9, w10, [x20, #28]
    ldr w11, [x20, #36]
    add w1, w1, w9
    add w2, w2, w10
    add w3, w3, w11
    asr w9, w1, #4
    sub w9, w9, w23
    asr w10, w3, #4
    sub w10, w10, w24
    add w10, w10, w10, lsl #1
    add w9, w9, w10
    add w9, w9, #4
    ADR x10, tab
    ldr x9, [x10, w9, uxtw #3]
    ldr w10, [x9, #PC_MINY]
    sub w10, w2, w10
    and w1, w1, #15
    and w3, w3, #15
    lsl w10, w10, #8
    add w10, w10, w3, lsl #4
    add w10, w10, w1
    MOV32 x11, PC_BLOCKS
    add x9, x9, x11
    strh w4, [x9, w10, uxtw #1]
    add x26, x26, #8
    sub w25, w25, #1
    b 2b
3:  str x26, [x29, #160]            ; end of the edits
    mov x25, #0
4:  ADR x9, tab
    ldr x0, [x9, x25, lsl #3]
    ldr x1, [x19, #DW_DD]
    bl Lprime
    ADR x9, tab
    ldr x1, [x9, x25, lsl #3]
    MOV32 x2, PC_BLOCKS
    add x1, x1, x2
    MOV32 x2, 196608
    ADR x0, before
    madd x0, x25, x2, x0
    bl _memcpy
    add x25, x25, #1
    cmp x25, #9
    b.ne 4b
; the feature
    add x0, x19, #DW_RND
    str xzr, [x0, #XR_G]
    str xzr, [x0, #XR_HASG]
    ldr x1, [x20]
    bl _xr_seed
    ldrh w9, [x20, #24]
    ldr x1, [sp, #M_NAMES]
    add x1, x1, x9, lsl #6
    ldrb w9, [x1, #9]               ; Horizon's names have the "minecraft:" already
    CSTR x2, "minecraft:%s"
    CSTR x10, "%s"
    cmp w9, #':'
    csel x2, x10, x2, eq
    sub sp, sp, #112
    str x1, [sp]
    add x0, sp, #16
    mov x1, #96
    bl _snprintf
    ldr x0, [x19, #DW_DD]
    add x1, sp, #16
    bl _fc_find_feature
    add sp, sp, #112
    str x0, [sp, #M_CALL]
    cbz x0, Lnofeat
    ldp w9, w10, [x20, #28]
    ldr w11, [x20, #36]
    stp w9, w10, [sp, #M_CALL + 8]
    str w11, [sp, #M_CALL + 16]
    mrs x9, cntvct_el0
    str x9, [sp, #M_START]
    mov x0, x19
    ADR x1, Lcall
    add x2, sp, #M_CALL
    CKCALL _dc_guard
    mrs x9, cntvct_el0
    ldr x10, [sp, #M_START]
    sub x27, x9, x10
    MOV32 w9, 1000000000
    mul x27, x27, x9
    mrs x9, cntfrq_el0
    udiv x27, x27, x9               ; ns
    cmp w0, #0
    mov w9, #2
    csel w25, w1, w9, ne            ; result
; the record
    ldr x26, [sp, #M_OUT]
    mov x0, x26
    mov x1, x20
    ldr x2, [x29, #160]
    sub x2, x2, x20
    bl _memcpy
    ldr x9, [x29, #160]
    sub x9, x9, x20
    add x28, x26, x9
    str w25, [x26, #40]
    str w27, [x26, #56]
    add x0, x19, #DW_RND
    bl _wr_long
    str x0, [x26, #16]
; blocks by y, z, x
    mov w27, #0                     ; count
    ldp w21, w22, [x19, #DW_MINY]
    sub w22, w22, w21
    mov w9, #0                      ; layer
5:  mov w10, #0                     ; z 0..47
6:  mov w11, #0                     ; chunk column
7:  lsr w12, w10, #4
    add w12, w12, w12, lsl #1
    add w12, w12, w11
    ADR x13, tab
    ldr x13, [x13, w12, uxtw #3]
    MOV32 x14, PC_BLOCKS
    add x13, x13, x14
    MOV32 x14, 196608
    ADR x15, before
    umaddl x15, w12, w14, x15
    and w14, w10, #15
    lsl w14, w14, #4
    add w14, w14, w9, lsl #8
    add x13, x13, w14, uxtw #1
    add x15, x15, w14, uxtw #1
    ldp q0, q1, [x13]
    ldp q2, q3, [x15]
    cmeq v0.8h, v0.8h, v2.8h
    cmeq v1.8h, v1.8h, v3.8h
    and v0.16b, v0.16b, v1.16b
    uminv b0, v0.16b
    fmov w14, s0
    cbnz w14, 9f
    mov w14, #0
8:  ldrh w16, [x13, w14, uxtw #1]
    ldrh w17, [x15, w14, uxtw #1]
    cmp w16, w17
    b.eq 81f
    sub w17, w23, #1
    add w17, w17, w11
    add w17, w14, w17, lsl #4
    str w17, [x28]
    add w17, w9, w21
    strh w17, [x28, #4]
    strh w16, [x28, #6]
    sub w17, w24, #1
    add w17, w10, w17, lsl #4
    str w17, [x28, #8]
    add x28, x28, #12
    add w27, w27, #1
81: add w14, w14, #1
    cmp w14, #16
    b.ne 8b
9:  add w11, w11, #1
    cmp w11, #3
    b.ne 7b
    add w10, w10, #1
    cmp w10, #48
    b.ne 6b
    add w9, w9, #1
    cmp w9, w22
    b.ne 5b
    str w27, [x26, #44]
; effects
    mov x25, x19
    mov x27, x20
    mov x19, x28
    mov w21, #0
    mov x22, #0
1:  ADR x9, tab
    ldr x20, [x9, x22, lsl #3]
    bl Leffects
    add x22, x22, #1
    cmp x22, #9
    b.ne 1b
    str w21, [x26, #48]
    mov x0, x26
    mov x1, #1
    sub x2, x19, x26
    mov x19, x25
    mov x20, x27
    ldr x3, [sp, #M_FILE]
    bl _fwrite
    ldr x9, [sp, #M_N]
    add x9, x9, #1
    str x9, [sp, #M_N]
Lnext:                              ; behind the record: its own blocks and effects
    ldr x9, [x29, #160]
    ldp w10, w11, [x20, #44]
    mov w12, #12
    umaddl x9, w10, w12, x9
    add x20, x9, x11, lsl #5
    ldr x9, [sp, #M_END]
    cmp x20, x9
    b.lo Lcase
    ldr x0, [sp, #M_FILE]
    bl _fclose
    ldr x9, [sp, #M_N]
    str x9, [sp]
    CSTR x0, "ran %ld cases\n"
    bl _printf
    CSTR x0, "feat_cases"
    bl _t_done
    LEAVE
Lnofeat:
    mov w0, #0
    CHECK "feature in the pack", x20
    b Lnext
Lnone:
    CSTR x0, "SKIP all: run test/feat_cases.py make\n"
    bl _printf
    mov w0, #0
    LEAVE
