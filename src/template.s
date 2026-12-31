; Structure templates: places one with its processors, block entities and entities.
; Ported from horizon-world/src/worldgen/structure/processor.rs (place_in_world, process_infos, process_block, block_age,
; placed_entity, update_shape_at_edge) and template.rs (transform, bounding_box, zero_position_with_transform).
; The templates themselves come from section 29 of the pack (tools/pack/structure.py), nothing is unpacked at run time.
; Blocks go straight into the world. Only when a processor is capped or draws from the caller's stream are they
; collected first, because then vanilla's order of draws depends on it.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "worldgen.inc"
.include "feature.inc"
.include "structure.inc"

; T: the frame of _tpl_place, x23 in all functions below. x19 = DW, x20 = TPL, x21 = TP, x22 = section
.set T_M, 0                 ; i32 xx, xz, x0, zx, zz, z0: local -> world
.set T_WET, 32              ; u64* then u32 count: blocks that may take water later
.set T_NWET, 40
.set T_SRC, 48              ; fluid sources of the template
.set T_NSRC, 56
.set T_PUT, 64              ; blocks written, for shape updates
.set T_NPUT, 72
.set T_INFO, 80             ; IN* collected
.set T_NINFO, 88
.set T_MARK, 96             ; scratch mark
.set T_PAL, 104             ; u16* states of the palette
.set T_IN, 112              ; IN
.set T_OPN, 152             ; u32 processors left
.set T_OP, 160              ; OP*
.set T_BYTES, 176
; IN: a block on its way
.set IN_X, 0
.set IN_Y, 4
.set IN_Z, 8
.set IN_STATE, 12
.set IN_NBT, 16             ; u32 offset of NB, 1 an empty compound, 0 none
.set IN_LOOT, 20            ; u32 string: LootTable comes in
.set IN_SEED, 24            ; i64 its seed
.set IN_LOCAL, 32           ; u8 x, y, z in the template
.set IN_BYTES, 40

; names resolved once per pack
.set N_BARRIER, 0
.set N_SBLOCK, 1
.set N_AIR, 2
.set N_LAVA, 3
.set N_CRACKED, 4           ; states of block_age
.set N_STAIR, 5
.set N_MOSSY, 6
.set N_MSTAIR, 7
.set N_SLAB1, 8
.set N_SLAB2, 9
.set N_MSLAB, 10
.set N_MWALL, 11
.set N_CRYING, 12
.set N_BRICKS, 13           ; blocks it looks for
.set N_STONE, 14
.set N_CHISELED, 15
.set N_OBSIDIAN, 16
.set N_COUNT, 17
.set NBLACK, 23
.section __TEXT,__const        ; not a string section: the linker would merge and reorder them
names:
    .irp n, barrier,structure_block,air,lava,cracked_stone_bricks,stone_brick_stairs,mossy_stone_bricks,mossy_stone_brick_stairs,stone_slab,stone_brick_slab,mossy_stone_brick_slab,mossy_stone_brick_wall,crying_obsidian,stone_bricks,stone,chiseled_stone_bricks,obsidian
    .asciz "minecraft:\n"
    .endr
; processor.rs, blackstone
black:
    .macro PAIR a, b
    .asciz "minecraft:\a"
    .asciz "minecraft:\b"
    .endm
    PAIR cobblestone, blackstone
    PAIR mossy_cobblestone, blackstone
    PAIR stone, polished_blackstone
    PAIR stone_bricks, polished_blackstone_bricks
    PAIR mossy_stone_bricks, polished_blackstone_bricks
    PAIR cobblestone_stairs, blackstone_stairs
    PAIR mossy_cobblestone_stairs, blackstone_stairs
    PAIR stone_stairs, polished_blackstone_stairs
    PAIR stone_brick_stairs, polished_blackstone_brick_stairs
    PAIR mossy_stone_brick_stairs, polished_blackstone_brick_stairs
    PAIR cobblestone_slab, blackstone_slab
    PAIR mossy_cobblestone_slab, blackstone_slab
    PAIR smooth_stone_slab, polished_blackstone_slab
    PAIR stone_slab, polished_blackstone_slab
    PAIR stone_brick_slab, polished_blackstone_brick_slab
    PAIR mossy_stone_brick_slab, polished_blackstone_brick_slab
    PAIR stone_brick_wall, polished_blackstone_brick_wall
    PAIR mossy_stone_brick_wall, polished_blackstone_brick_wall
    PAIR cobblestone_wall, blackstone_wall
    PAIR mossy_cobblestone_wall, blackstone_wall
    PAIR chiseled_stone_bricks, chiseled_polished_blackstone
    PAIR cracked_stone_bricks, cracked_polished_blackstone_bricks
    PAIR iron_bars, iron_chain
.zerofill __DATA,__bss,tpl_ids,N_COUNT*8,4          ; {u32 default state, u32 block}
.zerofill __DATA,__bss,tpl_black,NBLACK*8,4         ; {u32 block, u32 block}
.zerofill __DATA,__bss,tpl_states,8,3               ; ST*
.zerofill __DATA,__bss,tpl_blocks,8,3               ; BK*
.zerofill __DATA,__bss,tpl_sec,8,3
.section __TEXT,__const
.p2align 3
cw3d:   .byte 0,1,2,3,4,5,0,0, 0,1,5,4,2,3,0,0, 0,1,3,2,5,4,0,0, 0,1,4,5,3,2,0,0    ; [rotation][3d facing]
.text

; w\r = block of state w\s. Uses x\t
.macro BLOCKOF r, s, t
    ADR x\t, tpl_states
    ldr x\t, [x\t]
    mov w\r, #ST_SIZE
    umaddl x\t, w\s, w\r, x\t
    ldrh w\r, [x\t, #ST_BLOCK]
.endm
; seed of a position, x\r = position_seed(w\x, w\y, w\z) (horizon-core random/positional.rs). Uses x\t
.macro POSSEED r, x, y, z, t
    MOV32 w\r, 3129871
    mul w\r, w\r, w\x
    sxtw x\r, w\r
    MOV32 w\t, 116129781
    smull x\t, w\z, w\t
    eor x\r, x\r, x\t
    sxtw x\t, w\y
    eor x\r, x\r, x\t
    MOV32 w\t, 42317861
    mul x\t, x\t, x\r
    add x\t, x\t, #11
    mul x\r, x\r, x\t
    asr x\r, x\r, #16
.endm
; position w\x, w\y, w\z <-> one word
.macro PACK r, x, y, z
    and x\r, x\y, #0xfff
    bfi x\r, x\z, #12, #26
    bfi x\r, x\x, #38, #26
.endm
.macro UNPACK x, y, z, r
    asr x\x, x\r, #38
    sbfx x\z, x\r, #12, #26
    sbfx x\y, x\r, #0, #12
.endm

; _tpl_make(): resolves the names above. Main thread, called by _sg_make.
FN _tpl_make
    ENTER 16
    mov w0, #SEC_TPL
    mov x1, sp
    bl _pack_sec
    ADR x9, tpl_sec
    str x0, [x9]
    cbz x0, 9f
    mov w0, #0
    bl _st_rec
    ADR x9, tpl_states
    str x0, [x9]
    mov w0, #SEC_BLOCKS
    mov x1, sp
    bl _pack_sec
    ADR x9, tpl_blocks
    str x0, [x9]
    mov x22, x0
    ADR x19, names
    ADR x20, tpl_ids
    mov w21, #N_COUNT
1:  mov x0, x19
    bl _blk_find
    tbnz w0, #31, Lunknown
    add x9, x22, x0, lsl #6
    ldr w10, [x9, #BK_DEFAULT]
    stp w10, w0, [x20], #8
    mov x0, x19
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1
    subs w21, w21, #1
    b.ne 1b
    ADR x19, black
    ADR x20, tpl_black
    mov w21, #NBLACK*2
2:  mov x0, x19
    bl _blk_find
    tbnz w0, #31, Lunknown
    str w0, [x20], #4
    mov x0, x19
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1
    subs w21, w21, #1
    b.ne 2b
9:  LEAVE
Lunknown:
    mov x0, x19
    b _rt_panic

; ---------------------------------------------------------------- looking up and geometry

; _tpl_find(cstr) -> TPL* or 0. "minecraft:igloo/top"
FN _tpl_find
    ENTER
    mov x19, x0
    ADR x9, tpl_sec
    ldr x20, [x9]
    cbz x20, 8f
    ldp w22, w9, [x20, #TH_NTPL]
    add x23, x20, x9
    mov w21, #0
1:  cmp w21, w22
    b.hs 8f
    add w24, w21, w22
    lsr w24, w24, #1
    add x25, x23, x24, lsl #6
    ldr w0, [x25, #TPL_NAME]
    bl _pack_str
    mov x1, x19
    bl _strcmp
    cbz w0, 2f
    tbnz w0, #31, 3f
    mov w22, w24
    b 1b
3:  add w21, w24, #1
    b 1b
2:  mov x0, x25
    LEAVE
8:  mov x0, #0
    LEAVE

; _tpl_list(cstr) -> PLI* or 0: a processor list by name; "minecraft:<feature>#processors" for one inside a feature
FN _tpl_list
    ENTER
    mov x19, x0
    ADR x9, tpl_sec
    ldr x20, [x9]
    cbz x20, 8f
    ldp w22, w9, [x20, #TH_NLISTS]
    add x23, x20, x9
1:  cbz w22, 8f
    ldr w0, [x23, #PLI_NAME]
    bl _pack_str
    mov x1, x19
    bl _strcmp
    cbz w0, 2f
    add x23, x23, #PLI_BYTES
    sub w22, w22, #1
    b 1b
2:  mov x0, x23
    LEAVE
8:  mov x0, #0
    LEAVE

; _tpl_use(TP*, PLI* or 0): the list's processors become those of the settings. Leaf.
FN _tpl_use
    ldrb w9, [x0, #TP_FLAGS]
    and w9, w9, #~TPF_WHOLE
    cbz x1, 1f
    ADR x10, tpl_sec
    ldr x10, [x10]
    ldp w11, w12, [x1, #PLI_OPS]
    add x10, x10, x11
    str x10, [x0, #TP_OPS]
    str w12, [x0, #TP_NOPS]
    ldr w11, [x1, #PLI_WHOLE]
    cmp w11, #0
    mov w12, #TPF_WHOLE
    csel w12, w12, wzr, ne
    orr w9, w9, w12
    strb w9, [x0, #TP_FLAGS]
    ret
1:  str wzr, [x0, #TP_NOPS]
    strb w9, [x0, #TP_FLAGS]
    ret

; _tpl_size(TPL*, w1 rotation) -> w0 x, w1 y, w2 z. Leaf.
FN _tpl_size
    ldrh w9, [x0, #TPL_SIZE]
    ldrh w10, [x0, #TPL_SIZE+2]
    ldrh w11, [x0, #TPL_SIZE+4]
    tst w1, #1
    csel w0, w9, w11, eq
    csel w2, w11, w9, eq
    mov w1, w10
    ret

; _tpl_turn(x0 i32 out[3], x1 i32 local[3], x2 i32 pivot[3] or 0, w3 rotation, w4 mirror): transform. Leaf.
FN _tpl_turn
    ldp w9, w10, [x1]
    ldr w11, [x1, #8]
    cmp w4, #1
    cneg w11, w11, eq
    cmp w4, #2
    cneg w9, w9, eq
    mov w12, #0
    mov w13, #0
    cbz x2, 1f
    ldr w12, [x2]
    ldr w13, [x2, #8]
1:  cbz w3, 9f
    cmp w3, #2
    b.lo 2f
    b.eq 3f
    sub w14, w12, w13               ; counterclockwise
    add w14, w14, w11
    add w15, w12, w13
    sub w15, w15, w9
    b 8f
2:  add w14, w12, w13
    sub w14, w14, w11
    sub w15, w13, w12
    add w15, w15, w9
    b 8f
3:  lsl w14, w12, #1
    sub w14, w14, w9
    lsl w15, w13, #1
    sub w15, w15, w11
8:  mov w9, w14
    mov w11, w15
9:  stp w9, w10, [x0]
    str w11, [x0, #8]
    ret

; _tpl_zero(x0 i32 out[3], x1 i32 zero[3], w2 mirror, w3 rotation, w4 size x, w5 size z): zero_position_with_transform. Leaf.
FN _tpl_zero
    sub w4, w4, #1
    sub w5, w5, #1
    cmp w2, #2
    csel w9, w4, wzr, eq            ; mx
    cmp w2, #1
    csel w10, w5, wzr, eq           ; mz
    cbz w3, 9f
    cmp w3, #2
    b.lo 2f
    b.eq 3f
    mov w11, w10
    sub w12, w4, w9
    b 8f
2:  sub w11, w5, w10
    mov w12, w9
    b 8f
3:  sub w11, w4, w9
    sub w12, w5, w10
8:  mov w9, w11
    mov w10, w12
9:  ldp w11, w12, [x1]
    ldr w13, [x1, #8]
    add w11, w11, w9
    add w13, w13, w10
    stp w11, w12, [x0]
    str w13, [x0, #8]
    ret

; _tpl_box(x0 i32 out[6], TPL*, x2 i32 position[3], w3 rotation, x4 i32 pivot[3] or 0, w5 mirror): bounding_box
FN _tpl_box
    ENTER 48
    mov x19, x0
    mov x20, x2
    ldrh w9, [x1, #TPL_SIZE]
    ldrh w10, [x1, #TPL_SIZE+2]
    ldrh w11, [x1, #TPL_SIZE+4]
    sub w9, w9, #1
    sub w10, w10, #1
    sub w11, w11, #1
    stp w9, w10, [sp]
    str w11, [sp, #8]
    mov x21, x4
    mov w22, w3
    mov w23, w5
    add x0, sp, #16
    mov x1, sp
    mov x2, x21
    mov w4, w5
    bl _tpl_turn
    stp xzr, xzr, [sp]
    add x0, sp, #32
    mov x1, sp
    mov x2, x21
    mov w3, w22
    mov w4, w23
    bl _tpl_turn
    ldr q0, [sp, #16]
    ldr q1, [sp, #32]
    smin v2.4s, v0.4s, v1.4s
    smax v3.4s, v0.4s, v1.4s
    ldr d4, [x20]
    ldr w9, [x20, #8]
    mov v4.s[2], w9
    add v2.4s, v2.4s, v4.4s
    add v3.4s, v3.4s, v4.4s
    str d2, [x19]
    mov w9, v2.s[2]
    str w9, [x19, #8]
    stur d3, [x19, #12]
    mov w9, v3.s[2]
    str w9, [x19, #20]
    LEAVE

; ---------------------------------------------------------------- processors

; seeds the random for a block: x24 = LR on the caller's stack, or the caller's own stream. Draw with DR*.
; dr_float(x0 LR* , x1 XR* or 0) -> s0 and so on
dr_float:
    cbnz x1, 1f
    b _lr_float
1:  mov x0, x1
    b _wr_float
dr_bound:                       ; w2 bound
    cbnz x1, 1f
    mov w1, w2
    b _lr_bound
1:  mov x0, x1
    mov w1, w2
    b _wr_bound

; proc(x0 OP*, x1 IN*) -> w0 1 the block stays, 0 it goes: process_block
proc:
    ENTER 64
    mov x24, x0
    mov x25, x1
    ldr w9, [x24]
    cmp w9, #OP_BLACK
    b.hi Lkeep
    ADR x10, Lprocs
    ldrsw x9, [x10, w9, uxtw #2]
    add x10, x10, x9
    br x10
    .p2align 2
Lprocs:
    .irp l, Lkeep,Lrot,Lprot,Lrule,Lkeep,Lignore,Ljigsaw,Lgravity,Lage,Llava,Lblack
    .long \l - Lprocs
    .endr
Lkeep:
    mov w0, #1
    LEAVE
Ldrop:
    mov w0, #0
    LEAVE
; s of the block's own random into [sp]
lseed:
    ldp w9, w10, [x25, #IN_X]
    ldr w11, [x25, #IN_Z]
    POSSEED 1, 9, 10, 11, 12
    add x0, sp, #0
    b _lr_seed

Lignore:
    ldr w9, [x25, #IN_STATE]
    BLOCKOF 10, 9, 11
    ldr w12, [x24, #4]
    ADR x13, tpl_ids
    ldr w14, [x13, #N_SBLOCK*8+4]
    cmp w10, w14
    b.eq Ldrop
    tbz w12, #1, Lkeep
    ldr w14, [x13, #N_AIR*8+4]
    cmp w10, w14
    b.eq Ldrop
    b Lkeep

Lrot:                           ; block_rot
    bl lseed
    ldr w9, [x24, #4]
    cbz w9, 1f
    add x9, x22, x9
    ldr w10, [x25, #IN_STATE]
    BLOCKOF 11, 10, 12
    BITS x9, 11, 12, 13
    b.eq Lkeep                  ; not one of those that rot: no draw
1:  mov x0, sp
    ldr x1, [x21, #TP_RAND]
    bl dr_float
    ldr s1, [x24, #8]
    fcmp s0, s1
    b.ls Lkeep
    b Ldrop

Lprot:                          ; protected_blocks
    mov x0, x19
    ldp w1, w2, [x25, #IN_X]
    ldr w3, [x25, #IN_Z]
    bl _dc_get
    BLOCKOF 11, 0, 12
    ldr w9, [x24, #4]
    add x9, x22, x9
    BITS x9, 11, 12, 13
    b.ne Ldrop
    b Lkeep

Lgravity:
    mov x0, x19
    ldr w1, [x24, #4]
    ldr w2, [x25, #IN_X]
    ldr w3, [x25, #IN_Z]
    bl _dc_heightat
    ldr w9, [x24, #8]
    ldrb w10, [x25, #IN_LOCAL+1]
    add w0, w0, w9
    add w0, w0, w10
    str w0, [x25, #IN_Y]
    b Lkeep

Ljigsaw:                        ; jigsaw_replacement
    ldr w9, [x25, #IN_NBT]
    cbz w9, Lkeep
    ldr w9, [x25, #IN_STATE]
    ldr w10, [x22, #TH_FLAGS]
    add x10, x22, x10
    ldrb w10, [x10, x9]
    tbz w10, #3, Lkeep          ; TF_JIGSAW
    ldp w11, w12, [x20, #TPL_NJIG]
    add x12, x22, x12
    ldr w9, [x25, #IN_LOCAL]
1:  cbz w11, Lkeep
    ldr w10, [x12, #TJ_X]
    eor w10, w10, w9
    tst w10, #0xffffff
    b.eq 2f
    add x12, x12, #TJ_BYTES
    sub w11, w11, #1
    b 1b
2:  ldrh w9, [x12, #TJ_FINAL]
    mov w10, #0xffff
    cmp w9, w10
    b.eq Ldrop
    stp w9, wzr, [x25, #IN_STATE]
    str wzr, [x25, #IN_LOOT]
    b Lkeep

Llava:                          ; lava_submerged
    mov x0, x19
    ldp w1, w2, [x25, #IN_X]
    ldr w3, [x25, #IN_Z]
    bl _dc_get
    BLOCKOF 11, 0, 12
    ADR x13, tpl_ids
    ldp w14, w15, [x13, #N_LAVA*8]
    cmp w11, w15
    b.ne Lkeep
    ldr w9, [x25, #IN_STATE]
    ldr w10, [x22, #TH_FLAGS]
    add x10, x22, x10
    ldrb w10, [x10, x9]
    tbnz w10, #0, Lkeep         ; TF_FULL
    str w14, [x25, #IN_STATE]
    b Lkeep

; blackstone_replace. Only facing, half and type go over, everything else is the default: with the states of stairs
; (facing, half, shape, waterlogged) and slabs (type, waterlogged) in that order this is arithmetic
Lblack:
    ldr w9, [x25, #IN_STATE]
    BLOCKOF 10, 9, 11
    ADR x12, tpl_black
    mov w13, #NBLACK
1:  ldp w14, w15, [x12], #8
    cmp w14, w10
    b.eq 2f
    subs w13, w13, #1
    b.ne 1b
    b Lkeep
2:  ADR x12, tpl_blocks
    ldr x12, [x12]
    add x14, x12, x14, lsl #6
    add x15, x12, x15, lsl #6
    ldr w10, [x15, #BK_DEFAULT]
    ldr w11, [x15, #BK_COUNT]
    mov w13, #10
    cmp w11, #80
    b.eq 3f
    mov w13, #2
    cmp w11, #6
    b.ne 4f
3:  ldr w14, [x14, #BK_FIRST]
    ldr w15, [x15, #BK_FIRST]
    sub w9, w9, w14             ; the old state's number
    udiv w9, w9, w13
    mul w9, w9, w13
    sub w10, w10, w15           ; and the default's
    udiv w11, w10, w13
    msub w10, w11, w13, w10
    add w10, w10, w9
    add w10, w10, w15
4:  str w10, [x25, #IN_STATE]
    b Lkeep

; block_age
Lage:
    bl lseed
    ldr w26, [x25, #IN_STATE]
    BLOCKOF 27, 26, 11
    ldr s8, [x24, #8]           ; mossiness
    ADR x28, tpl_ids
    ldr w9, [x28, #N_BRICKS*8+4]
    ldr w10, [x28, #N_STONE*8+4]
    ldr w11, [x28, #N_CHISELED*8+4]
    cmp w27, w9
    ccmp w27, w10, #4, ne
    ccmp w27, w11, #4, ne
    b.eq 1f
    ldr w9, [x22, #TH_STAIRS]
    add x9, x22, x9
    BITS x9, 27, 12, 13
    b.ne 2f
    ldr w9, [x22, #TH_SLABS]
    add x9, x22, x9
    BITS x9, 27, 12, 13
    b.ne 3f
    ldr w9, [x22, #TH_WALLS]
    add x9, x22, x9
    BITS x9, 27, 12, 13
    b.ne 4f
    ldr w9, [x28, #N_OBSIDIAN*8+4]
    cmp w27, w9
    b.ne Lkeep
    bl agefloat
    ldr s1, Lf015
    fcmp s0, s1
    b.pl Lkeep
    ldr w9, [x28, #N_CRYING*8]
    str w9, [x25, #IN_STATE]
    b Lkeep
Lf015:  .float 0.15
1:  bl agefloat
    fmov s1, #0.5
    fcmp s0, s1
    b.ge Lkeep
    ldr w9, [x28, #N_CRACKED*8]
    str w9, [sp, #40]
    ldr w0, [x28, #N_STAIR*8]
    bl agestair
    str w0, [sp, #44]
    ldr w9, [x28, #N_MOSSY*8]
    str w9, [sp, #48]
    ldr w0, [x28, #N_MSTAIR*8]
    bl agestair
    str w0, [sp, #52]
    b 5f
2:  bl agefloat
    fmov s1, #0.5
    fcmp s0, s1
    b.ge Lkeep
    ldr w9, [x28, #N_SLAB1*8]
    ldr w10, [x28, #N_SLAB2*8]
    stp w9, w10, [sp, #40]
    mov w0, #N_MSTAIR
    bl agesame
    ldr w10, [x28, #N_MSLAB*8]
    stp w0, w10, [sp, #48]
5:  bl agefloat                 ; one of two, mossy or not
    fcmp s0, s8
    cset w26, mi
    mov w2, #2
    mov x0, sp
    ldr x1, [x21, #TP_RAND]
    bl dr_bound
    add w0, w0, w26, lsl #1
    add x9, sp, #40
    ldr w0, [x9, w0, uxtw #2]
    str w0, [x25, #IN_STATE]
    b Lkeep
3:  mov w28, #N_MSLAB
    b 6f
4:  mov w28, #N_MWALL
6:  bl agefloat
    fcmp s0, s8
    b.pl Lkeep
    mov w0, w28
    ADR x28, tpl_ids
    bl agesame
    str w0, [x25, #IN_STATE]
    b Lkeep
agefloat:
    mov x0, sp
    ldr x1, [x21, #TP_RAND]
    b dr_float
; w0 = default state of stairs -> w0 the same with facing and half drawn
agestair:
    stp x29, x30, [sp, #-32]!
    stp w0, wzr, [sp, #16]
    mov w2, #4
    add x0, sp, #32
    ldr x1, [x21, #TP_RAND]
    bl dr_bound
    MOV32 w9, 0x02010300        ; north, east, south, west -> north 0, south 1, west 2, east 3
    lsl w0, w0, #3
    lsr w9, w9, w0
    and w9, w9, #0xff
    str w9, [sp, #20]
    mov w2, #2
    add x0, sp, #32
    ldr x1, [x21, #TP_RAND]
    bl dr_bound
    ldp w10, w9, [sp, #16]
    add w9, w0, w9, lsl #1      ; facing, half
    sub w10, w10, #11           ; the default is north, bottom, straight, dry: 11
    mov w11, #10
    madd w9, w9, w11, w10
    add w0, w9, #1
    ldp x29, x30, [sp], #32
    ret
; w0 = N_*: that block with all properties of the block in w26, w27. Leaf.
agesame:
    add x9, x28, x0, lsl #3
    ldr w9, [x9, #4]
    ADR x12, tpl_blocks
    ldr x12, [x12]
    add x9, x12, x9, lsl #6
    add x10, x12, x27, lsl #6
    ldr w9, [x9, #BK_FIRST]
    ldr w10, [x10, #BK_FIRST]
    sub w0, w26, w10
    add w0, w0, w9
    ret

; rules: always from the position's own seed
Lrule:
    bl lseed
    ldp w26, w27, [x24, #4]     ; rules, how many
    add x26, x22, x26
    mov w28, #-1                ; the world's block, once asked for
1:  cbz w27, Lkeep
    ldrb w0, [x26, #PRU_IN]
    cbz w0, 2f
    ldr w1, [x26, #PRU_INA]
    ldr w2, [x25, #IN_STATE]
    ldr s0, [x26, #PRU_INP]
    bl rtest
    cbz w0, 8f
2:  ldrb w0, [x26, #PRU_LOC]
    cbz w0, 4f
    tbz w28, #31, 3f
    mov x0, x19
    ldp w1, w2, [x25, #IN_X]
    ldr w3, [x25, #IN_Z]
    bl _dc_get
    mov w28, w0
    ldrb w0, [x26, #PRU_LOC]
3:  ldr w1, [x26, #PRU_LOCA]
    mov w2, w28
    ldr s0, [x26, #PRU_LOCP]
    bl rtest
    cbz w0, 8f
4:  ldrb w9, [x26, #PRU_AXIS]
    cbz w9, 6f
    sub w9, w9, #1
    ldr w10, [x25, x9, lsl #2]
    add x11, x21, #TP_REF
    ldr w11, [x11, x9, lsl #2]
    sub w10, w10, w11
    scvtf s0, w10               ; through f32, as in the source
    fabs s0, s0
    fcvtzs w10, s0
    ldp w11, w12, [x26, #PRU_MIND]
    sub w10, w10, w11
    sub w12, w12, w11
    scvtf s0, w10
    scvtf s1, w12
    fdiv s0, s0, s1
    ldp s2, s3, [x26, #PRU_MINC]
    fcmp s0, #0.0
    b.mi 5f
    fmov s1, #1.0
    fcmp s0, s1
    b.gt 7f
    fsub s3, s3, s2
    fmul s3, s0, s3
    fadd s2, s2, s3
    b 5f
7:  fmov s2, s3
5:  fmov s9, s2
    mov x0, sp
    bl _lr_float
    fcmp s0, s9
    b.hi 8f
6:  ldr w9, [x26, #PRU_OUT]
    str w9, [x25, #IN_STATE]
    ldr w9, [x26, #PRU_LOOT]
    cbz w9, Lkeep
    str w9, [x25, #IN_LOOT]
    mov x0, sp
    bl _lr_long
    str x0, [x25, #IN_SEED]
    ldr w9, [x25, #IN_NBT]      ; a block without data gets some
    cmp w9, #0
    csinc w9, w9, wzr, ne
    str w9, [x25, #IN_NBT]
    b Lkeep
8:  add x26, x26, #PRU_BYTES
    sub w27, w27, #1
    b 1b
; rtest(w0 test 1..3, w1 argument, w2 state, s0 chance) -> w0. Draws from the LR of proc's frame.
rtest:
    cmp w0, #3
    b.eq 3f
    BLOCKOF 9, 2, 10
    add x11, x22, x1
    BITS x11, 9, 12, 13
    b.eq 9f
    cmp w0, #2
    b.eq 2f
    mov w0, #1
    ret
2:  stp x29, x30, [sp, #-32]!
    str s0, [sp, #16]
    add x0, sp, #32
    bl _lr_float
    ldr s1, [sp, #16]
    fcmp s0, s1
    cset w0, mi
    ldp x29, x30, [sp], #32
    ret
3:  cmp w1, w2
    cset w0, eq
    ret
9:  mov w0, #0
    ret

; ---------------------------------------------------------------- NBT

; nskip(x0 payload, w1 type) -> x0 behind it. Leaf but for lists and compounds.
nskip:
    cmp w1, #12
    b.hi Lbadnbt
    ADR x9, Lsizes
    ldrb w9, [x9, w1, uxtw]
    cbz w9, 1f
    add x0, x0, x9
    ret
Lsizes: .byte 0,1,2,4,8,4,8,0,0,0,0,0,0
    .p2align 2
1:  cmp w1, #8
    b.lo 7f
    b.eq 8f
    cmp w1, #10
    b.lo 9f
    b.eq 10f
    cmp w1, #11
    b.eq 11f
    ldr w9, [x0], #4                ; longs
    rev w9, w9
    add x0, x0, x9, lsl #3
    ret
11: ldr w9, [x0], #4
    rev w9, w9
    add x0, x0, x9, lsl #2
    ret
7:  cbz w1, Lbadnbt
    ldr w9, [x0], #4                ; bytes
    rev w9, w9
    add x0, x0, x9
    ret
8:  ldrh w9, [x0], #2
    rev16 w9, w9
    add x0, x0, x9
    ret
9:  stp x29, x30, [sp, #-32]!
    stp x19, x20, [sp, #16]
    ldrb w19, [x0], #1
    ldr w20, [x0], #4
    rev w20, w20
2:  cbz w20, 3f
    mov w1, w19
    bl nskip
    sub w20, w20, #1
    b 2b
3:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
10: stp x29, x30, [sp, #-16]!
4:  ldrb w1, [x0], #1
    cbz w1, 5f
    ldrh w9, [x0], #2
    rev16 w9, w9
    add x0, x0, x9
    bl nskip
    b 4b
5:  ldp x29, x30, [sp], #16
    ret
Lbadnbt:
    brk #0x52

; nkey(x0 length and text of a name, x1 cstr) -> w0 1 the same. Leaf.
nkey:
    ldrh w9, [x0], #2
    rev16 w9, w9
1:  ldrb w10, [x1], #1
    cbz w9, 2f
    ldrb w11, [x0], #1
    cmp w10, w11
    b.ne 3f
    sub w9, w9, #1
    b 1b
2:  cmp w10, #0
    cset w0, eq
    ret
3:  mov w0, #0
    ret

; nname(x0 out, w1 type, x2 cstr) -> x0 behind: type and name of an entry
nname:
    strb w1, [x0], #1
    mov x9, x0
    add x0, x0, #2
1:  ldrb w10, [x2], #1
    cbz w10, 2f
    strb w10, [x0], #1
    b 1b
2:  sub x10, x0, x9
    sub w10, w10, #2
    rev16 w10, w10
    strh w10, [x9]
    ret

; text(x0 out, x1 cstr) -> x0 behind: the value of a string entry
text:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x20, x21, [sp, #16]
    mov x20, x0
    mov x21, x1
    mov x0, x1
    bl _strlen
    rev16 w9, w0
    strh w9, [x20], #2
    mov x2, x0
    mov x0, x20
    add x20, x20, x2
    mov x1, x21
    bl _memcpy
    mov x0, x20
    ldp x20, x21, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; benbt(x0 IN*, w1 1: the block holds loot and gets a seed from the structure's stream): writes the block entity.
; Without an "id" it gets the one of its block's type, as Horizon's save writes it: the game reads no other
benbt:
    ENTER 16
    mov x24, x0
    mov w25, w1
    ldr w26, [x24, #IN_NBT]
    ldr w27, [x24, #IN_LOOT]
    ldr x28, [x24, #IN_SEED]
    cbz w25, 2f
    ldr x0, [x21, #TP_LOOT]
    cbnz x0, 1f
    ldr x0, [x21, #TP_RAND]
    mov x28, #0
    cbz x0, 2f
1:  bl _wr_long
    mov x28, x0
2:  orr w25, w25, w27               ; from here: 1 with loot
    mov x23, #0                     ; the id to add. x23 is put back by LEAVE
    ldr w9, [x22, #TH_BETYPE]
    add x9, x22, x9
    ldr w10, [x24, #IN_STATE]
    ldrb w1, [x9, w10, uxtw]
    cbz w1, 23f
    sub w1, w1, #1
    CSTR x0, "minecraft:block_entity_type"
    bl _reg_name
    mov x23, x0
    cmp w26, #1
    b.eq 23f
    add x20, x22, x26
    add x20, x20, #7
21: ldrb w1, [x20]
    cbz w1, 23f
    add x0, x20, #1
    CSTR x1, "id"
    bl nkey
    cbnz w0, 22f
    ldrb w1, [x20]
    ldrh w0, [x20, #1]
    rev16 w0, w0
    add x0, x20, x0
    add x0, x0, #3
    bl nskip
    mov x20, x0
    b 21b
22: mov x23, #0
23: cbnz w25, 3f
    cbnz x23, 3f
    ; as it stands in the template
    cmp w26, #1
    b.eq 3f
    add x4, x22, x26
    ldr w5, [x4], #7
    sub w5, w5, #3
    b 8f
3:  mov w1, #224                    ; room for the three new entries
    cmp w26, #1
    b.eq 4f
    ldr w9, [x22, x26]
    add w1, w1, w9
4:  mov x0, x19
    bl _dc_tmp
    str x0, [sp]
    mov x20, x0                     ; x20 is put back by LEAVE
    cmp w26, #1
    b.eq 6f
    add x26, x22, x26
    add x26, x26, #7
5:  ldrb w1, [x26]                  ; entry by entry, without the two
    cbz w1, 6f
    ldrh w0, [x26, #1]
    rev16 w0, w0
    add x0, x26, x0
    add x0, x0, #3
    bl nskip
    str x0, [sp, #8]
    cbz w25, 24f
    cbz w27, 1f
    add x0, x26, #1
    CSTR x1, "LootTable"
    bl nkey
    cbnz w0, 2f
1:  add x0, x26, #1
    CSTR x1, "LootTableSeed"
    bl nkey
    cbnz w0, 2f
24: mov x0, x20
    mov x1, x26
    ldr x2, [sp, #8]
    sub x2, x2, x26
    add x20, x20, x2
    bl _memcpy
2:  ldr x26, [sp, #8]
    b 5b
6:  cbz x23, 25f
    mov x0, x20
    mov w1, #8
    CSTR x2, "id"
    bl nname
    mov x1, x23
    bl text
    mov x20, x0
25: cbz w27, 7f
    mov w0, w27
    bl _pack_str
    mov x26, x0
    mov x0, x20
    mov w1, #8
    CSTR x2, "LootTable"
    bl nname
    mov x1, x26
    bl text
    mov x20, x0
7:  mov x0, x20
    cbz w25, 26f
    mov w1, #4
    CSTR x2, "LootTableSeed"
    bl nname
    rev x9, x28
    str x9, [x0], #8
26: strb wzr, [x0], #1
    ldr x4, [sp]
    sub x5, x0, x4
8:  mov x0, x19
    ldp w1, w2, [x24, #IN_X]
    ldr w3, [x24, #IN_Z]
    bl _dc_be
    LEAVE

; ---------------------------------------------------------------- placing

; w0 = state -> w0 mirrored and turned as the settings say. Leaf.
turned:
    ldrb w9, [x21, #TP_MIRROR]
    cbz w9, 1f
    ldr w10, [x22, #TH_MIR]
    add x10, x22, x10
    add x10, x10, x0, lsl #2
    sub w9, w9, #1
    ldrh w0, [x10, x9, lsl #1]
1:  ldrb w9, [x21, #TP_ROT]
    cbz w9, 2f
    ldr w10, [x22, #TH_ROT]
    add x10, x22, x10
    add x11, x0, x0, lsl #1
    add x10, x10, x11, lsl #1
    sub w9, w9, #1
    ldrh w0, [x10, x9, lsl #1]
2:  ret

; put(x0 IN*): writes one processed block
put:
    ENTER 16
    mov x24, x0
    ldp w25, w26, [x24, #IN_X]
    ldr w27, [x24, #IN_Z]
    ldrb w9, [x21, #TP_FLAGS]
    tbz w9, #0, 1f                  ; TPF_BOX
    ldp w10, w11, [x21, #TP_BOX]
    ldp w12, w13, [x21, #TP_BOX+8]
    ldp w14, w15, [x21, #TP_BOX+16]
    cmp w25, w10
    b.lt 9f
    cmp w25, w13
    b.gt 9f
    cmp w26, w11
    b.lt 9f
    cmp w26, w14
    b.gt 9f
    cmp w27, w12
    b.lt 9f
    cmp w27, w15
    b.gt 9f
1:  mov w28, #0                     ; flags of the fluid that was there
    tbz w9, #1, 2f                  ; TPF_WET
    mov x0, x19
    mov w1, w25
    mov w2, w26
    mov w3, w27
    bl _dc_get
    SFLAGS 28, 0, x19
2:  ldr w0, [x24, #IN_STATE]
    bl turned
    str w0, [sp]
    ldr w9, [x24, #IN_NBT]
    cbz w9, 3f
    mov x0, x19                     ; clears what the old block had
    mov w1, w25
    mov w2, w26
    mov w3, w27
    ADR x9, tpl_ids
    ldr w4, [x9, #N_BARRIER*8]
    mov w5, #820
    bl _sg_set
3:  mov x0, x19
    mov w1, w25
    mov w2, w26
    mov w3, w27
    ldr w4, [sp]
    ldr w5, [x21, #TP_UPD]
    bl _sg_set
    cbz w0, 9f
    ldrb w9, [x21, #TP_FLAGS]
    PACK 10, 25, 26, 27
    tbnz w9, #2, 4f                 ; TPF_KNOWN
    ldr x11, [x23, #T_PUT]
    ldr w12, [x23, #T_NPUT]
    str x10, [x11, x12, lsl #3]
    add w12, w12, #1
    str w12, [x23, #T_NPUT]
4:  str x10, [sp, #8]
    ldr w9, [x24, #IN_NBT]
    cbz w9, 5f
    ldr w9, [sp]
    ldr w10, [x22, #TH_FLAGS]
    add x10, x22, x10
    ldrb w10, [x10, x9]
    ubfx w1, w10, #1, #1            ; TF_LOOT
    mov x0, x24
    bl benbt
5:  ldrb w9, [x21, #TP_FLAGS]
    tbz w9, #1, 9f
    ldr w9, [sp]
    SFLAGS 10, 9, x19
    ldr x11, [sp, #8]
    tbz w10, #26, 6f                ; SFL_FLUIDSRC
    ldr x12, [x23, #T_SRC]
    ldr w13, [x23, #T_NSRC]
    str x11, [x12, x13, lsl #3]
    add w13, w13, #1
    str w13, [x23, #T_NSRC]
    b 9f
6:  ldr w12, [x22, #TH_WET]
    add x12, x22, x12
    ldrh w4, [x12, x9, lsl #1]
    cbz w4, 9f
    tbnz w28, #8, 7f                ; SFL_WATER
    tbnz w28, #26, 9f               ; lava, still
    ldr x12, [x23, #T_WET]
    ldr w13, [x23, #T_NWET]
    str x11, [x12, x13, lsl #3]
    add w13, w13, #1
    str w13, [x23, #T_NWET]
    b 9f
7:  mov w1, w25
    mov w2, w26
    mov w3, w27
    bl wetten
9:  LEAVE

; wetten(w1 x, w2 y, w3 z, w4 waterlogged state): sets it and asks for a tick of the water
wetten:
    ENTER
    mov w24, w1
    mov w25, w2
    mov w26, w3
    mov x0, x19
    mov w5, #3
    bl _sg_set
    mov x0, x19
    mov w1, w24
    mov w2, w25
    mov w3, w26
    mov w4, #1
    mov w5, #5
    bl _dc_ftick
    LEAVE

; x11 = packed position -> flags of the fluid there in w0
fluidat:
    stp x29, x30, [sp, #-16]!
    UNPACK 1, 2, 3, 11
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    mov w0, w9
    ldp x29, x30, [sp], #16
    ret

; flood(): water runs from sources into the blocks that can hold it, until nothing changes
flood:
    ENTER
1:  ldr w24, [x23, #T_NWET]
    cbz w24, 9f
    mov w25, #0                     ; read
    mov w26, #0                     ; kept
2:  ldr x9, [x23, #T_WET]
    ldr x27, [x9, x25, lsl #3]
    mov x11, x27
    bl fluidat
    mov w28, w0
    mov w21, #0                     ; neighbour (x21 comes back with LEAVE)
3:  tbnz w28, #26, 6f               ; a source
    cmp w21, #5
    b.hs 6f
    UNPACK 1, 2, 3, 27              ; up, north, east, south, west
    cmp w21, #0
    cinc w2, w2, eq
    cmp w21, #1
    b.ne 31f
    sub w3, w3, #1
31: cmp w21, #2
    cinc w1, w1, eq
    cmp w21, #3
    cinc w3, w3, eq
    cmp w21, #4
    b.ne 32f
    sub w1, w1, #1
32: add w21, w21, #1
    PACK 20, 1, 2, 3
    mov x11, x20
    bl fluidat
    tbz w0, #26, 3b
    ldr x9, [x23, #T_SRC]
    ldr w10, [x23, #T_NSRC]
4:  cbz w10, 5f
    sub w10, w10, #1
    ldr x11, [x9, x10, lsl #3]
    cmp x11, x20
    b.eq 3b
    b 4b
5:  mov w28, w0
    b 3b
6:  ; only a source of water fills
    tbz w28, #7, 7f                 ; SFL_WATERSRC
    UNPACK 1, 2, 3, 27
    mov x0, x19
    bl _dc_get
    ldr w12, [x22, #TH_WET]
    add x12, x22, x12
    ldrh w4, [x12, x0, lsl #1]
    cbz w4, 7f
    UNPACK 1, 2, 3, 27
    bl wetten
    b 8f
7:  ldr x9, [x23, #T_WET]
    str x27, [x9, x26, lsl #3]
    add w26, w26, #1
8:  add w25, w25, #1
    cmp w25, w24
    b.ne 2b
    str w26, [x23, #T_NWET]
    cmp w26, w24
    b.ne 1b                         ; something was filled: once more
9:  LEAVE

; shapes(): update_shape_at_edge over the blocks written, then every one of them from its neighbours
.set S_MIN, 0               ; i32[3]
.set S_SIZE, 16             ; i32[3]
.set S_STRIDE, 32           ; i32[3]
.set S_BITS, 48             ; u8*
.set S_PASS, 56
.set S_A, 60
.set S_B, 64
.section __TEXT,__const
passes: ; negative direction, axis of a, axis of b, axis of c
    .byte 2, 0, 1, 2,  0, 2, 0, 1,  4, 1, 2, 0
.text
shapes:
    ENTER 80
    ldr w24, [x23, #T_NPUT]
    cbz w24, 99f
    ldr x25, [x23, #T_PUT]
    ldr x11, [x25]
    UNPACK 1, 2, 3, 11
    mov w4, w1
    mov w5, w2
    mov w6, w3
    mov w9, #0
1:  ldr x11, [x25, x9, lsl #3]
    UNPACK 12, 13, 14, 11
    cmp w12, w1
    csel w1, w12, w1, lt
    cmp w12, w4
    csel w4, w12, w4, gt
    cmp w13, w2
    csel w2, w13, w2, lt
    cmp w13, w5
    csel w5, w13, w5, gt
    cmp w14, w3
    csel w3, w14, w3, lt
    cmp w14, w6
    csel w6, w14, w6, gt
    add w9, w9, #1
    cmp w9, w24
    b.ne 1b
    sub w4, w4, w1
    sub w5, w5, w2
    sub w6, w6, w3
    add w4, w4, #1
    add w5, w5, #1
    add w6, w6, #1
    stp w1, w2, [sp, #S_MIN]
    str w3, [sp, #S_MIN+8]
    stp w4, w5, [sp, #S_SIZE]
    str w6, [sp, #S_SIZE+8]
    mul w9, w5, w6
    stp w9, w6, [sp, #S_STRIDE]
    mov w10, #1
    str w10, [sp, #S_STRIDE+8]
    mul w26, w9, w4
    mov x0, x19
    mov w1, w26
    bl _dc_tmp
    str x0, [sp, #S_BITS]
    mov w1, #0
    mov w2, w26
    bl _memset
    ldp w1, w2, [sp, #S_MIN]
    ldr w3, [sp, #S_MIN+8]
    ldp w4, w5, [sp, #S_STRIDE]
    ldr x10, [sp, #S_BITS]
    mov w15, #1
    mov w9, #0
2:  ldr x11, [x25, x9, lsl #3]
    UNPACK 12, 13, 14, 11
    sub w12, w12, w1
    sub w13, w13, w2
    sub w14, w14, w3
    madd w12, w12, w4, w14
    madd w12, w13, w5, w12
    strb w15, [x10, x12]
    add w9, w9, #1
    cmp w9, w24
    b.ne 2b
    str wzr, [sp, #S_PASS]
3:  ; pass: w20 = its c axis' size, x26 = stride
    str wzr, [sp, #S_A]
4:  str wzr, [sp, #S_B]
5:  ldr w9, [sp, #S_PASS]
    ADR x10, passes
    add x10, x10, x9, lsl #2
    ldrb w11, [x10, #1]
    ldrb w12, [x10, #2]
    ldrb w13, [x10, #3]
    add x14, sp, #S_STRIDE
    ldr w15, [x14, x11, lsl #2]
    ldr w16, [x14, x12, lsl #2]
    ldr w26, [x14, x13, lsl #2]
    ldp w17, w8, [sp, #S_A]
    mul w15, w15, w17
    madd w15, w16, w8, w15
    ldr x27, [sp, #S_BITS]
    add x27, x27, x15               ; the line
    add x14, sp, #S_SIZE
    ldr w20, [x14, x13, lsl #2]     ; x20 comes back with LEAVE
    mov w28, #0                     ; c << 1 | last
6:  lsr w9, w28, #1
    mov w10, #0
    cmp w9, w20
    b.eq 7f
    madd w11, w9, w26, wzr
    ldrb w10, [x27, x11]
7:  and w11, w28, #1
    cmp w10, w11
    b.eq 8f
    ; a face: the negative one where the run begins, the positive one behind its last block
    ldr w12, [sp, #S_PASS]
    ADR x13, passes
    add x13, x13, x12, lsl #2
    ldrb w4, [x13]
    cmp w10, #0
    cinc w4, w4, eq
    cset w14, eq
    sub w9, w9, w14
    str w10, [sp, #S_B+4]
    ldrb w15, [x13, #1]
    ldrb w16, [x13, #2]
    ldrb w17, [x13, #3]
    sub sp, sp, #16
    ldp w12, w13, [sp, #16+S_A]
    str w12, [sp, x15, lsl #2]
    str w13, [sp, x16, lsl #2]
    str w9, [sp, x17, lsl #2]
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    add sp, sp, #16
    ldp w12, w13, [sp, #S_MIN]
    ldr w14, [sp, #S_MIN+8]
    add w1, w1, w12
    add w2, w2, w13
    add w3, w3, w14
    mov x0, x19
    mov w6, w4                      ; for the running world as well (sgplace.s)
    ldr w5, [x21, #TP_UPD]
    and w5, w5, #~1
    bfi w5, w4, #8, #3
    mov w4, #SGN_FACE
    bl _sg_note
    mov w4, w6
    ldr w5, [x21, #TP_UPD]
    bl _dc_shapeface
    ldr w10, [sp, #S_B+4]
8:  and w28, w28, #~1
    add w28, w28, #2
    orr w28, w28, w10
    lsr w9, w28, #1
    cmp w9, w20
    b.ls 6b
    ldr w9, [sp, #S_PASS]
    ADR x10, passes
    add x10, x10, x9, lsl #2
    ldrb w11, [x10, #1]
    ldrb w12, [x10, #2]
    add x14, sp, #S_SIZE
    ldr w15, [x14, x11, lsl #2]
    ldr w16, [x14, x12, lsl #2]
    ldr w9, [sp, #S_B]
    add w9, w9, #1
    str w9, [sp, #S_B]
    cmp w9, w16
    b.lo 5b
    ldr w9, [sp, #S_A]
    add w9, w9, #1
    str w9, [sp, #S_A]
    cmp w9, w15
    b.lo 4b
    ldr w9, [sp, #S_PASS]
    add w9, w9, #1
    str w9, [sp, #S_PASS]
    cmp w9, #3
    b.lo 3b
    ; every block from its neighbours
    mov w26, #0
9:  ldr x27, [x25, x26, lsl #3]
    UNPACK 1, 2, 3, 27
    mov x0, x19
    mov w4, #SGN_SHAPES
    ldr w5, [x21, #TP_UPD]
    and w5, w5, #~1
    orr w5, w5, #16
    bl _sg_note
    bl _dc_get
    mov w28, w0
    mov w4, w0
    UNPACK 1, 2, 3, 27
    mov x0, x19
    bl _dc_fromshapes
    cmp w0, w28
    b.eq 10f
    mov w4, w0
    UNPACK 1, 2, 3, 27
    mov x0, x19
    ldr w5, [x21, #TP_UPD]
    and w5, w5, #~1
    orr w5, w5, #16
    bl _dc_set
10: add w26, w26, #1
    cmp w26, w24
    b.ne 9b
99: LEAVE

; _tpl_matrix(TP*, x1 i32 out[6]): world x = out[0]*x + out[1]*z + out[2], z = out[3]*x + out[4]*z + out[5]. Leaf.
FN _tpl_matrix
    ldrb w9, [x0, #TP_ROT]
    ldrb w10, [x0, #TP_MIRROR]
    ldr w11, [x0, #TP_PIVOT]
    ldr w12, [x0, #TP_PIVOT+8]
    mov w2, #1                      ; what the mirror leaves of x and z
    mov w3, #1
    cmp w10, #2
    cneg w2, w2, eq
    cmp w10, #1
    cneg w3, w3, eq
    cbz w9, 1f
    cmp w9, #2
    b.lo 2f
    b.eq 3f
    neg w7, w2                      ; counterclockwise: x = px - pz + z, z = px + pz - x
    sub w6, w11, w12
    add w8, w11, w12
    mov w4, #0
    mov w5, w3
    mov w16, w7
    mov w17, #0
    b 4f
1:  mov w4, w2
    mov w5, #0
    mov w6, #0
    mov w16, #0
    mov w17, w3
    mov w8, #0
    b 4f
2:  mov w4, #0                      ; clockwise: x = px + pz - z, z = pz - px + x
    neg w5, w3
    add w6, w11, w12
    mov w16, w2
    mov w17, #0
    sub w8, w12, w11
    b 4f
3:  neg w4, w2
    mov w5, #0
    lsl w6, w11, #1
    mov w16, #0
    neg w17, w3
    lsl w8, w12, #1
4:  ldr w9, [x0, #TP_POS]
    ldr w10, [x0, #TP_POS+8]
    add w6, w6, w9
    add w8, w8, w10
    stp w4, w5, [x1]
    stp w6, w16, [x1, #8]
    stp w17, w8, [x1, #16]
    ret

; _tpl_place(DW*, TPL*, TP*) -> w0 0 when there is nothing to place: place_in_world
FN _tpl_place
    ENTER T_BYTES
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x23, sp
    ADR x9, tpl_sec
    ldr x22, [x9]
    ldrh w24, [x20, #TPL_NPAL]
    cbz w24, 99f
    ; palette: one draw, even when there is only one
    ldr x0, [x21, #TP_RAND]
    cbz x0, 1f
    mov w1, w24
    bl _wr_bound
    b 2f
1:  mov w0, #0
    cmp w24, #1
    b.eq 2f                         ; nothing sees that draw
    ldp w9, w10, [x21, #TP_POS]
    ldr w11, [x21, #TP_POS+8]
    POSSEED 1, 9, 10, 11, 12
    add x0, x23, #T_IN
    bl _lr_seed
    add x0, x23, #T_IN
    mov w1, w24
    bl _lr_bound
2:  ldr w9, [x20, #TPL_N]
    ldr w10, [x20, #TPL_NENT]
    ldrb w11, [x21, #TP_FLAGS]
    tst w11, #TPF_NOENT
    csel w10, wzr, w10, ne
    orr w10, w10, w9
    cbz w10, 99f
    ldrh w10, [x20, #TPL_SIZE]
    ldrh w11, [x20, #TPL_SIZE+2]
    ldrh w12, [x20, #TPL_SIZE+4]
    cmp w10, #0
    ccmp w11, #0, #4, ne
    ccmp w12, #0, #4, ne
    b.eq 99f
    ldp w10, w11, [x20, #TPL_BLOCKS]
    mul w12, w0, w9                 ; both lists of the palette
    add x24, x22, x10
    add x24, x24, x12, lsl #2       ; x24 = the blocks
    ldr w12, [x20, #TPL_PALN]
    mul w12, w12, w0
    add x11, x22, x11
    add x11, x11, x12, lsl #1
    str x11, [x23, #T_PAL]
    mov x0, x21
    mov x1, x23
    bl _tpl_matrix
    mov x0, x19
    bl _dc_tmpmark
    str x0, [x23, #T_MARK]
    str wzr, [x23, #T_NWET]
    str wzr, [x23, #T_NSRC]
    str wzr, [x23, #T_NPUT]
    str wzr, [x23, #T_NINFO]
    ; address space for the lists: pages nobody touches cost nothing
    ldr w25, [x20, #TPL_N]
    ldrb w26, [x21, #TP_FLAGS]
    tbz w26, #1, 3f
    mov x0, x19
    lsl w1, w25, #3
    bl _dc_tmp
    str x0, [x23, #T_WET]
    mov x0, x19
    lsl w1, w25, #3
    bl _dc_tmp
    str x0, [x23, #T_SRC]
3:  tbnz w26, #2, 4f
    mov x0, x19
    lsl w1, w25, #3
    bl _dc_tmp
    str x0, [x23, #T_PUT]
4:  ldr x9, [x21, #TP_RAND]
    cmp x9, #0
    cset w27, ne
    ubfx w9, w26, #5, #1
    orr w27, w27, w9                ; 1: collect first
    str xzr, [x23, #T_INFO]
    cbz w27, 5f
    mov x0, x19
    mov w9, #IN_BYTES
    umull x1, w25, w9
    bl _dc_tmp
    str x0, [x23, #T_INFO]
5:  mov w28, #0                     ; block
Lblock:
    cmp w28, w25
    b.hs Lblocks
    ldr w9, [x24, x28, lsl #2]
    and w10, w9, #63                ; local x, y, z
    ubfx w11, w9, #6, #6
    ubfx w12, w9, #12, #6
    lsr w9, w9, #18
    ldp w1, w2, [x23, #T_M]
    ldp w3, w4, [x23, #T_M+8]
    ldp w5, w6, [x23, #T_M+16]
    madd w13, w1, w10, w3
    madd w13, w2, w12, w13          ; world x
    madd w15, w4, w10, w6
    madd w15, w5, w12, w15          ; world z
    ldr w14, [x21, #TP_POS+4]
    add w14, w14, w11
    tbz w26, #0, 1f                 ; TPF_BOX
    tbnz w26, #5, 1f                ; TPF_WHOLE
    ldp w1, w2, [x21, #TP_BOX]
    ldp w3, w4, [x21, #TP_BOX+8]
    ldp w5, w6, [x21, #TP_BOX+16]
    cmp w13, w1
    b.lt Lnextblock
    cmp w13, w4
    b.gt Lnextblock
    cmp w15, w3
    b.lt Lnextblock
    cmp w15, w6
    b.gt Lnextblock
    cmp w14, w2
    b.lt Lnextblock
    cmp w14, w5
    b.gt Lnextblock
1:  add x17, x23, #T_IN
    stp w13, w14, [x17, #IN_X]
    ldr x16, [x23, #T_PAL]
    ldrh w9, [x16, x9, lsl #1]
    stp w15, w9, [x17, #IN_Z]
    orr w10, w10, w11, lsl #8
    orr w10, w10, w12, lsl #16
    str w10, [x17, #IN_LOCAL]
    str wzr, [x17, #IN_LOOT]
    str xzr, [x17, #IN_SEED]
    ; the last ones have a block entity
    mov w10, #0
    ldr w11, [x20, #TPL_NNBT]
    sub w12, w25, w11
    subs w12, w28, w12
    b.lo 2f
    ldr w10, [x20, #TPL_NBTS]
    add x10, x22, x10
    ldr w10, [x10, x12, lsl #2]
2:  str w10, [x17, #IN_NBT]
    ldr w9, [x21, #TP_NOPS]
    cbz w9, 4f
    ldr x10, [x21, #TP_OPS]
    str x10, [x23, #T_OP]
    str w9, [x23, #T_OPN]
3:  ldr x0, [x23, #T_OP]
    add x1, x23, #T_IN
    bl proc
    cbz w0, Lnextblock
    ldr x0, [x23, #T_OP]
    add x0, x0, #OP_BYTES
    str x0, [x23, #T_OP]
    ldr w9, [x23, #T_OPN]
    subs w9, w9, #1
    str w9, [x23, #T_OPN]
    b.ne 3b
4:  add x0, x23, #T_IN
    ldr x9, [x23, #T_INFO]
    cbnz x9, 5f
    bl put
    b Lnextblock
5:  ldr w10, [x23, #T_NINFO]
    mov w11, #IN_BYTES
    umaddl x9, w10, w11, x9
    ldp q0, q1, [x0]
    ldr x11, [x0, #32]
    stp q0, q1, [x9]
    str x11, [x9, #32]
    add w10, w10, #1
    str w10, [x23, #T_NINFO]
Lnextblock:
    add w28, w28, #1
    b Lblock
Lblocks:
    ldr w25, [x23, #T_NINFO]
    cbz w25, 7f
    tbz w26, #5, 6f
    bl capped
6:  ldr x24, [x23, #T_INFO]
1:  mov x0, x24
    bl put
    add x24, x24, #IN_BYTES
    subs w25, w25, #1
    b.ne 1b
7:  tbz w26, #1, 1f
    bl flood
1:  tbnz w26, #2, 2f
    bl shapes
2:  tbnz w26, #3, 3f
    bl entities
3:  mov x0, x19
    ldr x1, [x23, #T_MARK]
    bl _dc_tmpfree
    mov w0, #1
    LEAVE
99: mov w0, #0
    LEAVE

; capped(): the capped processors, over the collected blocks (process_infos, second half)
capped:
    ENTER 128
    ldr w24, [x21, #TP_NOPS]
    ldr x25, [x21, #TP_OPS]
1:  cbz w24, 99f
    ldr w9, [x25]
    cmp w9, #OP_CAPPED
    b.ne 8f
    ; its random: the world's seed and the template's position
    mov x0, sp
    ldr x1, [x19, #DW_WG]
    ldr x1, [x1, #WG_SEED]
    mov w2, #1
    bl _gr_seed
    mov x0, sp
    add x1, sp, #48
    bl _gr_fork
    mov x0, sp
    add x1, sp, #48
    ldp w2, w3, [x21, #TP_POS]
    ldr w4, [x21, #TP_POS+8]
    bl _pr_at
    ldr w26, [x23, #T_NINFO]
    ldr w27, [x25, #12]             ; limit
    cmp w27, w26
    csel w27, w27, w26, lt
    ; places, shuffled
    mov x0, x19
    lsl w1, w26, #2
    bl _dc_tmp
    mov x28, x0
    mov w9, #0
2:  str w9, [x28, x9, lsl #2]
    add w9, w9, #1
    cmp w9, w26
    b.ne 2b
    mov w20, w26                    ; x20 comes back with LEAVE, but proc needs the template
3:  cmp w20, #2
    b.lo 4f
    mov x0, sp
    mov w1, w20
    bl _gr_bound
    sub w20, w20, #1
    ldr w9, [x28, x20, lsl #2]
    ldr w10, [x28, x0, lsl #2]
    str w10, [x28, x20, lsl #2]
    str w9, [x28, x0, lsl #2]
    b 3b
4:  ldr x20, [x29, #24]
    ldp w9, w10, [x25, #4]          ; the rule inside
    mov w11, #OP_RULE
    stp w11, w9, [sp, #96]
    str w10, [sp, #104]
5:  cbz w26, 8f
    cbz w27, 8f
    sub w26, w26, #1
    ldr w9, [x28], #4
    mov w10, #IN_BYTES
    ldr x11, [x23, #T_INFO]
    umaddl x9, w9, w10, x11
    str x9, [sp, #112]
    ldp q0, q1, [x9]
    stp q0, q1, [sp, #48]           ; before
    add x0, sp, #96
    mov x1, x9
    bl proc
    ldr x9, [sp, #112]
    ldp q0, q1, [sp, #48]
    ldp q2, q3, [x9]
    cmeq v0.4s, v0.4s, v2.4s
    cmeq v1.4s, v1.4s, v3.4s
    and v0.16b, v0.16b, v1.16b
    uminv s0, v0.4s
    fmov w10, s0
    cbnz w10, 5b
    sub w27, w27, #1
    b 5b
8:  add x25, x25, #OP_BYTES
    sub w24, w24, #1
    b 1b
99: LEAVE

; ---------------------------------------------------------------- entities

; entities(): those of the template whose block lies in the box (place_entities, placed_entity)
.set E_BLOCK, 0             ; i32[3]
.set E_POS, 16              ; f64[3]
.set E_OUT, 40              ; u8* the new compound
.set E_ROT, 48              ; payload of the old Rotation or 0
.set E_PAINT, 56            ; u32 it is a painting
.set E_NEXT, 64
.set E_BYTES, 80
entities:
    ENTER E_BYTES
    ldp w24, w25, [x20, #TPL_NENT]
    add x25, x22, x25
    cbz w24, 99f
Lentity:
    ldp w1, w2, [x25, #TE_BLOCK]
    ldr w3, [x25, #TE_BLOCK+8]
    ldp w4, w5, [x23, #T_M]
    ldp w6, w7, [x23, #T_M+8]
    ldp w8, w9, [x23, #T_M+16]
    madd w10, w4, w1, w6
    madd w10, w5, w3, w10
    madd w12, w7, w1, w9
    madd w12, w8, w3, w12
    ldr w11, [x21, #TP_POS+4]
    add w11, w11, w2
    stp w10, w11, [sp, #E_BLOCK]
    str w12, [sp, #E_BLOCK+8]
    ldrb w9, [x21, #TP_FLAGS]
    tbz w9, #0, 1f
    ldp w1, w2, [x21, #TP_BOX]
    ldp w3, w4, [x21, #TP_BOX+8]
    ldp w5, w6, [x21, #TP_BOX+16]
    cmp w10, w1
    b.lt 9f
    cmp w10, w4
    b.gt 9f
    cmp w11, w2
    b.lt 9f
    cmp w11, w5
    b.gt 9f
    cmp w12, w3
    b.lt 9f
    cmp w12, w6
    b.gt 9f
1:  ; transform_vec: a rounding inside the template's space, then one with the position
    ldp d0, d1, [x25, #TE_POS]
    ldr d2, [x25, #TE_POS+16]
    fmov d3, #1.0
    ldrb w9, [x21, #TP_MIRROR]
    cmp w9, #1
    b.ne 2f
    fsub d2, d3, d2
2:  cmp w9, #2
    b.ne 3f
    fsub d0, d3, d0
3:  ldr s4, [x21, #TP_PIVOT]
    ldr s5, [x21, #TP_PIVOT+8]
    sshll v4.2d, v4.2s, #0
    scvtf d4, d4
    sshll v5.2d, v5.2s, #0
    scvtf d5, d5
    ldrb w9, [x21, #TP_ROT]
    cbz w9, 6f
    cmp w9, #2
    b.lo 4f
    b.eq 5f
    fsub d6, d4, d5
    fadd d6, d6, d2
    fadd d7, d4, d5
    fadd d7, d7, d3
    fsub d2, d7, d0
    fmov d0, d6
    b 6f
4:  fadd d6, d4, d5
    fadd d6, d6, d3
    fsub d6, d6, d2
    fsub d7, d5, d4
    fadd d2, d7, d0
    fmov d0, d6
    b 6f
5:  fadd d6, d4, d4
    fadd d6, d6, d3
    fsub d0, d6, d0
    fadd d7, d5, d5
    fadd d7, d7, d3
    fsub d2, d7, d2
6:  ldp w9, w10, [x21, #TP_POS]
    ldr w11, [x21, #TP_POS+8]
    scvtf d4, w9
    scvtf d5, w10
    scvtf d6, w11
    fadd d0, d0, d4
    fadd d1, d1, d5
    fadd d2, d2, d6
    stp d0, d1, [sp, #E_POS]
    str d2, [sp, #E_POS+16]
    ; a copy of its data with the changes
    ldr w26, [x25, #TE_NBT]
    add x26, x22, x26
    ldr w1, [x26], #7               ; x26 = first entry
    add w1, w1, #256
    mov x0, x19
    bl _dc_tmp
    str x0, [sp, #E_OUT]
    mov x27, x0
    str xzr, [sp, #E_ROT]
    str wzr, [sp, #E_PAINT]
    ; is it a painting?
    mov x28, x26
1:  ldrb w1, [x28]
    cbz w1, 3f
    add x0, x28, #1
    CSTR x1, "id"
    bl nkey
    ldrb w1, [x28]
    ldrh w9, [x28, #1]
    rev16 w9, w9
    add x28, x28, x9
    add x28, x28, #3
    cbz w0, 2f
    cmp w1, #8
    b.ne 2f
    mov x0, x28
    CSTR x1, "minecraft:painting"
    bl nkey
    str w0, [sp, #E_PAINT]
    b 3f
2:  mov x0, x28
    bl nskip
    mov x28, x0
    b 1b
3:
Lentry:
    ldrb w1, [x26]
    cbz w1, Lentries
    ldrh w9, [x26, #1]
    rev16 w9, w9
    add x28, x26, x9
    add x28, x28, #3                ; its value
    mov x0, x28
    bl nskip
    str x0, [sp, #E_NEXT]
    .macro ISKEY text, to
    add x0, x26, #1
    CSTR x1, "\text"
    bl nkey
    cbnz w0, \to
    .endm
    ISKEY "Pos", Lskip
    ISKEY "UUID", Lskip
    ISKEY "Rotation", Lrotation
    ; copied
    mov x0, x27
    mov x1, x26
    ldr x2, [sp, #E_NEXT]
    sub x2, x2, x26
    bl _memcpy
    sub x9, x28, x26
    add x28, x27, x9                ; the value in the copy
    ldr x2, [sp, #E_NEXT]
    sub x2, x2, x26
    add x27, x27, x2
    ISKEY "block_pos", Lblockpos
    ISKEY "TileX", Ltilex
    ISKEY "TileY", Ltiley
    ISKEY "TileZ", Ltilez
    ISKEY "Facing", Lfacing
    ldr w9, [sp, #E_PAINT]
    cbz w9, Lskip
    ISKEY "facing", Lpainting
Lskip:
    ldr x26, [sp, #E_NEXT]
    b Lentry
Lrotation:
    ldrb w9, [x26]
    cmp w9, #9
    b.ne Lskip
    str x28, [sp, #E_ROT]
    b Lskip
Lblockpos:
    ldrb w9, [x26]
    cmp w9, #11
    b.ne Lskip
    ldr w9, [x28]
    rev w9, w9
    cmp w9, #3
    b.ne Lskip
    ldr q0, [sp, #E_BLOCK]
    rev32 v0.16b, v0.16b
    stur d0, [x28, #4]
    mov w9, v0.s[2]
    str w9, [x28, #12]
    b Lskip
Ltilex:
    ldr w9, [sp, #E_BLOCK]
    b 1f
Ltiley:
    ldr w9, [sp, #E_BLOCK+4]
    b 1f
Ltilez:
    ldr w9, [sp, #E_BLOCK+8]
1:  rev w9, w9
    str w9, [x28]
    b Lskip
Lfacing:                            ; 3d: turned, then mirrored
    ldrb w9, [x26]
    cmp w9, #1
    b.ne Lskip
    ldrb w9, [x28]
    cmp w9, #5
    b.hi Lskip
    ldrb w10, [x21, #TP_ROT]
    ADR x11, cw3d
    add x11, x11, x10, lsl #3
    ldrb w12, [x11, x9]
    cmp w9, #2
    b.lo Lskip
    ldrb w10, [x21, #TP_MIRROR]
    lsr w13, w12, #1                ; 1 = north and south, 2 = west and east
    cmp w10, w13
    b.ne 1f
    eor w12, w12, #1
1:  strb w12, [x28]
    b Lskip
Lpainting:                          ; 2d: south, west, north, east
    ldrb w9, [x26]
    cmp w9, #1
    b.ne Lskip
    ldrb w9, [x28]
    cmp w9, #3
    b.hi Lskip
    ldrb w10, [x21, #TP_ROT]
    add w9, w9, w10
    and w9, w9, #3
    ldrb w10, [x21, #TP_MIRROR]
    cbz w10, 1f
    and w11, w9, #1
    sub w10, w10, #1
    cmp w10, w11
    b.ne 1f
    eor w9, w9, #2
1:  strb w9, [x28]
    b Lskip
Lentries:
    ; Pos
    mov x0, x27
    mov w1, #9
    CSTR x2, "Pos"
    bl nname
    mov w9, #6
    strb w9, [x0], #1
    MOV32 w9, 0x03000000
    str w9, [x0], #4
    ldp x9, x10, [sp, #E_POS]
    ldr x11, [sp, #E_POS+16]
    rev x9, x9
    rev x10, x10
    rev x11, x11
    stp x9, x10, [x0], #16
    str x11, [x0], #8
    ; Rotation: yaw turned, the rest as it was
    mov w1, #9
    CSTR x2, "Rotation"
    bl nname
    mov x27, x0
    ldr x28, [sp, #E_ROT]
    mov w26, #0                     ; how many there are
    movi d0, #0
    cbz x28, 1f
    ldrb w9, [x28]
    ldr w26, [x28, #1]
    rev w26, w26
    cmp w9, #5
    csel w26, w26, wzr, eq
    cbz w26, 1f
    ldr w9, [x28, #5]
    rev w9, w9
    fmov s0, w9
    MOV32 w9, 0x43b40000            ; 360
    fmov s1, w9
    bl _fmodf
    MOV32 w9, 0x43340000            ; 180
    fmov s1, w9
    fneg s2, s1
    MOV32 w9, 0x43b40000
    fmov s3, w9
    fcmp s0, s1
    b.lt 0f
    fsub s0, s0, s3
    b 1f
0:  fcmp s0, s2
    b.pl 1f
    fadd s0, s0, s3
1:  MOV32 w9, 0x43340000
    fmov s4, w9
    fmov s1, s0                     ; rotated
    ldrb w9, [x21, #TP_ROT]
    cbz w9, 2f
    mov w10, #90
    mul w9, w9, w10
    scvtf s2, w9
    fadd s1, s0, s2
2:  fmov s2, s0                     ; mirrored
    ldrb w9, [x21, #TP_MIRROR]
    cmp w9, #1
    b.ne 3f
    fsub s2, s4, s0
3:  cmp w9, #2
    b.ne 4f
    fneg s2, s0
4:  fadd s1, s1, s2
    fsub s1, s1, s0
    fmov w9, s1
    rev w9, w9
    mov w10, #5
    strb w10, [x27], #1
    cbnz w26, 5f
    MOV32 w10, 0x02000000           ; none: yaw and 0
    str w10, [x27], #4
    stp w9, wzr, [x27], #8
    b 6f
5:  rev w10, w26
    str w10, [x27], #4
    str w9, [x27], #4
    sub w26, w26, #1
    add x1, x28, #9
    lsl w2, w26, #2
    mov x0, x27
    add x27, x27, x2
    cbz w2, 6f
    bl _memcpy
6:  ldrb w9, [x21, #TP_FLAGS]
    tbz w9, #4, 7f                  ; TPF_FINAL
    mov x0, x27
    mov w1, #1
    CSTR x2, "horizon:finalize"
    bl nname
    mov w9, #1
    strb w9, [x0], #1
    mov x27, x0
7:  strb wzr, [x27], #1
    ldp d0, d1, [sp, #E_POS]
    ldr d2, [sp, #E_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    mov x0, x19
    ldr x4, [sp, #E_OUT]
    sub x5, x27, x4
    bl _dc_ent
9:  add x25, x25, #TE_BYTES
    subs w24, w24, #1
    b.ne Lentity
99: LEAVE

; ---------------------------------------------------------------- what is left to do after placing

; nget(x0 payload of a compound, x1 cstr) -> x0 payload of that entry or 0
nget:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x1
1:  ldrb w9, [x19]
    cbz w9, 8f
    add x0, x19, #1
    mov x1, x20
    bl nkey
    ldrb w1, [x19]
    ldrh w9, [x19, #1]
    rev16 w9, w9
    add x19, x19, x9
    add x19, x19, #3
    cbnz w0, 9f
    mov x0, x19
    bl nskip
    mov x19, x0
    b 1b
8:  mov x19, #0
9:  mov x0, x19
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _tpl_markers(DW*, TPL*, TP*, x3 fn, x4 ctx): behind _tpl_place. Jigsaw blocks inside TP_BOX become their final
; state, then fn(ctx, w1 x, w2 y, w3 z, x4 text, w5 length) for each structure block with a mark (legacy.rs, place_at
; and filter_blocks).
.set MK_FN, 32
.set MK_CTX, 40
.set MK_POS, 48             ; i32[3]
FN _tpl_markers
    ENTER 64
    mov x19, x0
    mov x20, x1
    mov x21, x2
    stp x3, x4, [sp, #MK_FN]
    ADR x9, tpl_sec
    ldr x22, [x9]
    mov x0, x21
    mov x1, sp
    bl _tpl_matrix
    mov w26, #0                     ; pass: jigsaws, marks
Lmpass:
    ldp w9, w24, [x20, #TPL_N]      ; blocks, those with a block entity
    ldr w23, [x20, #TPL_BLOCKS]
    add x23, x22, x23
    sub w9, w9, w24
    add x23, x23, x9, lsl #2
    ldr w25, [x20, #TPL_NBTS]
    add x25, x22, x25
Lmblock:
    cbz w24, Lmnext
    sub w24, w24, #1
    ldr w9, [x23], #4
    ldr w27, [x25], #4              ; its NB
    ldr w11, [x20, #TPL_STATES]     ; both kinds are the same in every palette
    add x11, x22, x11
    lsr w12, w9, #18
    ldrh w28, [x11, x12, lsl #1]
    and w10, w9, #63
    ubfx w11, w9, #6, #6
    ubfx w12, w9, #12, #6
    ldp w1, w2, [sp]
    ldp w3, w4, [sp, #8]
    ldp w5, w6, [sp, #16]
    madd w13, w1, w10, w3
    madd w13, w2, w12, w13
    madd w15, w4, w10, w6
    madd w15, w5, w12, w15
    ldr w14, [x21, #TP_POS+4]
    add w14, w14, w11
    ldp w1, w2, [x21, #TP_BOX]
    ldp w3, w4, [x21, #TP_BOX+8]
    ldp w5, w6, [x21, #TP_BOX+16]
    cmp w13, w1
    b.lt Lmblock
    cmp w13, w4
    b.gt Lmblock
    cmp w14, w2
    b.lt Lmblock
    cmp w14, w5
    b.gt Lmblock
    cmp w15, w3
    b.lt Lmblock
    cmp w15, w6
    b.gt Lmblock
    stp w13, w14, [sp, #MK_POS]
    str w15, [sp, #MK_POS+8]
    cbnz w26, Lmmark
    ldr w10, [x22, #TH_FLAGS]
    add x10, x22, x10
    ldrb w10, [x10, x28]
    tbz w10, #3, Lmblock            ; TF_JIGSAW
    ldp w11, w12, [x20, #TPL_NJIG]
    add x12, x22, x12
1:  cbz w11, Lmblock
    ldr w10, [x12, #TJ_BACK]
    cmp w10, w24
    b.eq 2f
    add x12, x12, #TJ_BYTES
    sub w11, w11, #1
    b 1b
2:  ldrh w4, [x12, #TJ_FINAL]
    mov w10, #0xffff
    ADR x9, tpl_ids
    ldr w9, [x9, #N_AIR*8]
    cmp w4, w10
    csel w4, w9, w4, eq
    mov x0, x19
    ldp w1, w2, [sp, #MK_POS]
    ldr w3, [sp, #MK_POS+8]
    mov w5, #UPD_ALL
    bl _sg_set
    b Lmblock
Lmmark:
    BLOCKOF 10, 28, 11
    ADR x9, tpl_ids
    ldr w9, [x9, #N_SBLOCK*8+4]
    cmp w9, w10
    b.ne Lmblock
    add x27, x22, x27
    add x27, x27, #7
    mov x0, x27
    CSTR x1, "mode"
    bl nget
    cbz x0, Lmblock
    ldrh w9, [x0]
    ldur w10, [x0, #2]
    cmp w9, #0x400                  ; four letters
    b.ne Lmblock
    orr w10, w10, #0x20202020
    MOV32 w9, 0x61746164            ; "data"
    cmp w9, w10
    b.ne Lmblock
    mov x0, x27
    CSTR x1, "metadata"
    bl nget
    cbz x0, Lmblock
    ldrh w5, [x0], #2
    rev16 w5, w5
    mov x4, x0
    ldp x9, x0, [sp, #MK_FN]
    ldp w1, w2, [sp, #MK_POS]
    ldr w3, [sp, #MK_POS+8]
    blr x9
    b Lmblock
Lmnext:
    add w26, w26, #1
    cmp w26, #2
    b.ne Lmpass
    LEAVE
