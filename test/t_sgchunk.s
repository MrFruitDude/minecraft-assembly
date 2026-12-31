; Makes regions of finished chunks with structures, in any dimension, for test/sg_compare.py, which compares them with
; chunks a real Horizon server saved.
;   build/t_sg/t_sgchunk targets.bin > made.bin         targets: {i64 seed, i32 dimension, x0, z0, x1, z1, n,
;                                                                  i32 x, z [n]}[]
; Decorates the n chunks in their order, with terrain one chunk around them, and writes the region. n 0: the region lies in
; what the target before it made.
; Output per chunk (after the 64 bytes u64 bytes and the field "structures" of a save): 64 bytes {"SGC1", i32 dimension, i64 seed, i32 x, z, lowest y, layers, u32 references,
; block entities, entities, starts stopped early}, references {u32 structure, i32 x, z}, block entities and entities
; {i32 x, y, z, u32 bytes, NBT}, u16 blocks[layers*256].
.include "test.inc"
.include "parity.inc"
.include "worldgen.inc"
.include "feature.inc"
.include "structure.inc"
.set MAXW, 64                   ; chunks per side
.zerofill __DATA,__bss,grid,MAXW*MAXW*8,3
.zerofill __DATA,__bss,_sb_dummy,8,3
.zerofill __DATA,__bss,org,8,3
.zerofill __DATA,__bss,wg,8,3
.zerofill __DATA,__bss,wt,8,3
.zerofill __DATA,__bss,dw,8,3
.zerofill __DATA,__bss,nerr,8,3
.zerofill __DATA,__bss,marks,384*32,4
.zerofill __DATA,__bss,mask,384*32,4
.zerofill __DATA,__bss,seq,MAXW*MAXW*8,3
.text

; out(x0 data, x1 bytes)
out:
    stp x29, x30, [sp, #-16]!
    mov x2, x1
    mov x1, #1
    ADR x9, stdo
    ldr x3, [x9]
    bl _fwrite
    ldp x29, x30, [sp], #16
    ret
.zerofill __DATA,__bss,stdo,8,3
; count(PX*) -> w1. list(PX*): writes it
count:
    mov w1, #0
1:  cbz x0, 2f
    ldr x0, [x0]
    add w1, w1, #1
    b 1b
2:  ret
list:
    ENTER 16
    mov x19, x0
1:  cbz x19, 9f
    ldp w9, w10, [x19, #PX_X]
    ldr w11, [x19, #PX_Z]
    ldr x20, [x19, #PX_LEN]
    stp w9, w10, [sp]
    stp w11, w20, [sp, #8]
    mov x0, sp
    mov x1, #16
    bl out
    ldr x0, [x19, #PX_DATA]
    mov x1, x20
    bl out
    ldr x19, [x19]
    b 1b
9:  LEAVE

; world(x0 seed, w1 dimension)
world:
    ENTER
    mov x20, x0
    mov w21, w1
    ADR x9, wg
    ldr x9, [x9]
    cbz x9, 1f
    bl _wa_close
1:  bl _wa_open
    mov x0, x20
    mov w1, w21
    mov x2, #0
    mov x3, #0
    bl _wg_make
    mov x19, x0
    ADR x9, wg
    str x0, [x9]
    CKCALL _sg_make
    mov x0, x19
    CKCALL _dc_make
    mov x0, x19
    bl _wt_new
    ADR x9, wt
    str x0, [x9]
    CKCALL _dc_new
    ADR x9, dw
    str x0, [x9]
    LEAVE

; proto(w0 x, w1 z) -> x0 PC*
proto:
    ENTER
    mov w20, w0
    mov w21, w1
    mov x0, #1
    MOV32 x1, PC_SIZE
    bl _calloc
    mov x19, x0
    stp w20, w21, [x19, #PC_X]
    ADR x9, wg
    ldr x9, [x9]
    ldp w10, w11, [x9, #WG_DMINY]
    stp w10, w11, [x19, #PC_MINY]
    ADR x22, wt
    ldr x22, [x22]
    mov x0, x22
    mov w1, w20
    mov w2, w21
    CKCALL _sg_begin
    mov x0, x22
    mov w1, w20
    mov w2, w21
    add x3, x19, #PC_BLOCKS
    ADR x4, marks
    ADR x5, mask
    bl _wg_chunk
    ; heightmaps
    ADR x9, dw
    ldr x9, [x9]
    ldr x9, [x9, #DW_DD]
    ldr x23, [x9, #DD_OPQ]
    mov w24, #0                     ; map
1:  mov w25, #0                     ; column
2:  ldr w9, [x19, #PC_HEIGHT]
    add x10, x19, #PC_BLOCKS
3:  cbz w9, 4f
    sub w9, w9, #1
    lsl w11, w9, #8
    add w11, w11, w25
    ldrh w11, [x10, w11, uxtw #1]
    ldrb w11, [x23, x11]
    lsr w11, w11, w24
    tbz w11, #0, 3b
    add w9, w9, #1
4:  ldr w10, [x19, #PC_MINY]
    add w9, w9, w10
    add x10, x19, #PC_MAPS
    add w11, w25, w24, lsl #8
    strh w9, [x10, w11, uxtw #1]
    add w25, w25, #1
    cmp w25, #256
    b.ne 2b
    add w24, w24, #1
    cmp w24, #6
    b.ne 1b
    ; biomes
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
    mov x0, x19
    LEAVE

; at(w0 x, w1 z) -> x0 PC*, made when it is not there yet
at: ENTER
    ADR x9, org
    ldp w10, w11, [x9]
    sub w10, w0, w10
    sub w11, w1, w11
    orr w9, w10, w11                ; MAXW is a power of two
    cmp w9, #MAXW
    b.lo 1f
    brk #2                          ; the area is too large
1:  mov w9, #MAXW
    madd w9, w11, w9, w10
    ADR x10, grid
    add x19, x10, x9, lsl #3
    ldr x9, [x19]
    cbnz x9, 2f
    bl proto
    str x0, [x19]
    mov x9, x0
2:  mov x0, x9
    LEAVE

; region(x0 target): without chunks to decorate those of the last target are still there
region:
    ENTER 176
    mov x19, x0
    ldr w28, [x19, #28]
    cbz w28, 6f
    ADR x24, grid
    mov w25, #MAXW*MAXW
1:  ldr x0, [x24]
    str xzr, [x24], #8
    bl _free
    subs w25, w25, #1
    b.ne 1b
    ldp w20, w21, [x19, #12]        ; x0, z0
    ADR x9, seq
    mov w10, w28
2:  ldp w11, w12, [x9], #8
    cmp w11, w20
    csel w20, w11, w20, lt
    cmp w12, w21
    csel w21, w12, w21, lt
    subs w10, w10, #1
    b.ne 2b
    sub w20, w20, #1
    sub w21, w21, #1
    ADR x9, org
    stp w20, w21, [x9]
    mov w27, #0
3:  ADR x9, seq
    add x9, x9, x27, lsl #3
    ldp w20, w21, [x9]
    add x22, sp, #64
    mov w25, #-1
4:  mov w26, #-1
5:  add w0, w20, w26
    add w1, w21, w25
    bl at
    str x0, [x22], #8
    add w26, w26, #1
    cmp w26, #2
    b.ne 5b
    add w25, w25, #1
    cmp w25, #2
    b.ne 4b
    ADR x9, dw
    ldr x0, [x9]
    mov w1, w20
    mov w2, w21
    add x3, sp, #64
    CKCALL _dc_chunk
    add w27, w27, #1
    cmp w27, w28
    b.ne 3b
6:  ldr w25, [x19, #16]
6:  ldr w26, [x19, #12]
7:  mov w0, w26
    mov w1, w25
    bl at
    mov x27, x0
    ADR x9, wt                      ; its references
    ldr x28, [x9]
    mov x0, x28
    ldp w1, w2, [x27, #PC_X]
    CKCALL _sg_begin
    ldr x28, [x28, #WT_STRUCT]
    MOV32 w9, 0x31434753
    ldr w10, [x19, #8]
    stp w9, w10, [sp]
    ldr x9, [x19]
    str x9, [sp, #8]
    ldp w9, w10, [x27, #PC_X]
    stp w9, w10, [sp, #16]
    ldp w9, w10, [x27, #PC_MINY]
    stp w9, w10, [sp, #24]
    ldr w9, [x28, #SW_NREF]
    str w9, [sp, #32]
    ldr x0, [x27, #PC_BE]
    bl count
    str w1, [sp, #36]
    ldr x0, [x27, #PC_ENT]
    bl count
    str w1, [sp, #40]
    ldr w9, [x28, #SW_ERRS]
    str w9, [sp, #44]
    stp xzr, xzr, [sp, #48]
    mov x0, sp
    mov x1, #64
    bl out
    ; what the save says about structures
    add x0, sp, #64
    bl _nbtw_init
    ADR x9, wt
    ldr x0, [x9]
    ldp w1, w2, [x27, #PC_X]
    add x3, sp, #64
    CKCALL _sg_save
    ldr x9, [sp, #72]
    str x9, [sp]
    mov x0, sp
    mov x1, #8
    bl out
    ldp x0, x1, [sp, #64]
    bl out
    add x0, sp, #64
    bl _nbtw_free
    mov w20, #0
8:  ldr w9, [x28, #SW_NREF]
    cmp w20, w9
    b.hs 9f
    ldr x9, [x28, #SW_REF]
    ldr x9, [x9, x20, lsl #3]
    ldr w10, [x9, #SR_SD]
    ldp w11, w12, [x9, #SR_CX]
    stp w10, w11, [sp]
    str w12, [sp, #8]
    mov x0, sp
    mov x1, #12
    bl out
    add w20, w20, #1
    b 8b
9:  ldr x0, [x27, #PC_BE]
    bl list
    ldr x0, [x27, #PC_ENT]
    bl list
    add x0, x27, #PC_BLOCKS
    ldr w1, [x27, #PC_HEIGHT]
    lsl x1, x1, #9
    bl out
    ldr w9, [x19, #20]
    cmp w26, w9
    add w26, w26, #1
    b.lt 7b
    ldr w9, [x19, #24]
    cmp w25, w9
    add w25, w25, #1
    b.lt 6b
    LEAVE

FN _main
    ENTER 64
    ldr x20, [x1, #8]               ; file of targets
    mov w0, #1
    bl _dup                         ; what is printed goes to stderr, the chunks to the old stdout
    CSTR x1, "wb"
    bl _fdopen
    ADR x9, stdo
    str x0, [x9]
    mov w0, #2
    mov w1, #1
    bl _dup2
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    brk #1
1:  bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    mov x0, x20
    CSTR x1, "rb"
    bl _fopen
    mov x20, x0
    mov x21, #0
    mov w22, #-1
2:  mov x0, sp
    mov x1, #32
    mov x2, #1
    mov x3, x20
    bl _fread
    cbz x0, 9f
    ADR x0, seq
    mov x1, #8
    ldr w2, [sp, #28]
    mov x3, x20
    bl _fread
    ldr w9, [sp, #28]
    cbz w9, 3f
    ldr x0, [sp]
    ldr w1, [sp, #8]
    bl world                        ; a new one each time: pieces remember what they placed in earlier chunks
3:  mov x0, sp
    bl region
    b 2b
9:  ADR x9, stdo
    ldr x0, [x9]
    bl _fclose
    mov w0, #0
    LEAVE
