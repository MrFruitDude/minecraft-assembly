; Lamps for the rays (rthw.s, docs/RAYTRACING.md): what gives light in a section, found when its mesh gets a structure. Only with
; MCASM_RT=1. Main thread.
;
; A lamp is one block. Two kinds of light come in masses and are put together: lava, of which only the surface counts, in parts of
; 8x8x8 blocks, and light that fills whole blocks (glowstone) in parts of 4x4x4, at one of those blocks that can be seen.
; Which blocks of a part these are goes with it: all of them glow, and a ray goes to the nearest.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"

; LM: a lamp
.set LM_AT, 0                       ; u8 x, y, z in 1/16 block from the section's corner
.set LM_KIND, 3                     ; u8 colour, as lamp_color of rtworld.metal
.set LM_LEVEL, 4                    ; u8 1..15
.set LM_MANY, 5                     ; u8 how many blocks it stands for
.set LM_BLOCKS, 8                   ; u64 which blocks of its part of 4x4x4 give this light, y << 4 | z << 2 | x. Lava: 0
.set LM_SIZE, 16
.set MOST, 96                       ; in a section
.set KIND_LAVA, 3

.zerofill __DATA,__bss,kinds,8,3    ; u8 per state
.zerofill __DATA,__bss,lamps,MOST*LM_SIZE,4
.zerofill __DATA,__bss,parts,64*8,4 ; {u16 count, u16 x, y, z}: sums for lava, the place for whole blocks

.section __DATA,__const
.p2align 3
.macro KIND name, k
    .section __TEXT,__cstring,cstring_literals
Lkn\@: .asciz "minecraft:\name"
    .section __DATA,__const
    .quad Lkn\@, \k
.endm
; Which block has which light. All others have that of a flame, 0
kind_list:
.irp n, soul_torch, soul_wall_torch, soul_lantern, soul_fire, soul_campfire
    KIND \n, 1
.endr
.irp n, redstone_torch, redstone_wall_torch, redstone_ore, deepslate_redstone_ore
    KIND \n, 2
.endr
.irp n, lava, lava_cauldron, magma_block
    KIND \n, KIND_LAVA
.endr
.irp n, sea_lantern, beacon, conduit, end_rod, end_gateway, end_portal, light
    KIND \n, 4
.endr
.irp n, glowstone, shroomlight, ochre_froglight, redstone_lamp
    KIND \n, 5
.endr
.irp n, nether_portal, crying_obsidian, respawn_anchor, amethyst_cluster, large_amethyst_bud, medium_amethyst_bud, small_amethyst_bud, pearlescent_froglight, ender_chest, enchanting_table
    KIND \n, 6
.endr
.irp n, glow_lichen, sea_pickle, verdant_froglight, copper_torch, copper_wall_torch, copper_lantern
    KIND \n, 7
.endr
    .quad 0, 0
.text

; _hl_scan(w0 x, w1 y, w2 z: the section's lowest corner) -> x0 a block of memory {u32 how many, 0, LM[]} for _free, or NULL: none
FN _hl_scan
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    ADR x9, kinds
    ldr x22, [x9]
    cbnz x22, 1f
    bl make_kinds
    mov x22, x0
    cbz x22, Lnone
1:  ; the chunk
    asr w9, w19, #4
    asr w10, w21, #4
    and w11, w9, #MAP_DIM-1
    and w12, w10, #MAP_DIM-1
    add w11, w11, w12, lsl #6
    ADR x12, _world_chunks
    ldr x0, [x12, w11, uxtw #3]
2:  cbz x0, Lnone
    ldp w11, w12, [x0, #CH_X]
    cmp w11, w9
    ccmp w12, w10, #0, eq
    b.eq 3f
    ldr x0, [x0, #CH_CHAIN]
    b 2b
3:  sub w23, w20, #MIN_Y            ; layer
    add x24, x0, #CH_BLOCKS
    ubfiz x9, x23, #9, #32
    add x24, x24, x9
    ADR x9, _st_fast
    ldr x25, [x9]
    ADR x26, lamps
    mov w27, #0                     ; lamps
    mov w28, #0                     ; bit 0: `parts` is in use for lava, bit 1: for whole blocks
    mov x9, #0                      ; cell
    mov x10, #-1                    ; four cells that give no light
Lfour:
    add x8, x24, x9, lsl #1
    ldr x11, [x8]
    cmp x11, x10
    b.eq Lnext_four
    mov w12, #0                     ; any light in these four
    mov w13, #0
Lcell:
    ubfx x14, x11, #0, #16
    lsr x11, x11, #16
    ldr w15, [x25, x14, lsl #2]     ; FS_LIGHT, FS_OLD, FS_ATTR, FS_RENDER
    ubfx w16, w15, #4, #4
    cbz w16, Lcell_next
    mov w12, #1
    add w17, w9, w13                ; the cell: y << 8 | z << 4 | x
    ldrb w0, [x22, x14]             ; kind
    cmp w0, #KIND_LAVA
    b.eq Llava
    tbnz w15, #16, Lwhole           ; MA_OPAQUE
    bl put_one
    b Lcell_next
Llava:
    tbnz w15, #16, Lwhole           ; magma
    ; only where the block above is something else that lets light through
    cmp w23, #WORLD_H-16
    b.lo 1f
    cmp w17, #15*256
    b.hs Lcell_next
1:  add w1, w17, #256
    ldrh w1, [x24, w1, uxtw #1]
    cmp w1, w14
    b.eq Lcell_next
    ldr w2, [x25, w1, uxtw #2]
    ubfx w3, w2, #4, #4
    cmp w3, w16                     ; other lava, as a flow has other states
    b.eq Lcell_next
    tbnz w2, #16, Lcell_next
    tbnz w28, #0, 2f
    orr w28, w28, #1
    ADR x1, parts
    stp xzr, xzr, [x1]
    stp xzr, xzr, [x1, #16]
    stp xzr, xzr, [x1, #32]
    stp xzr, xzr, [x1, #48]
2:  ubfx w1, w17, #3, #1            ; part: x bit 3, z bit 3, y bit 3
    ubfx w2, w17, #7, #1
    ubfx w3, w17, #11, #1
    orr w1, w1, w2, lsl #1
    orr w1, w1, w3, lsl #2
    ADR x2, parts
    add x2, x2, x1, lsl #3
    ldrh w3, [x2]
    ldrh w4, [x2, #2]
    ldrh w5, [x2, #4]
    ldrh w6, [x2, #6]
    add w3, w3, #1
    and w7, w17, #15
    add w4, w4, w7
    lsr w7, w17, #8
    add w5, w5, w7
    ubfx w7, w17, #4, #4
    add w6, w6, w7
    strh w3, [x2]
    strh w4, [x2, #2]
    strh w5, [x2, #4]
    strh w6, [x2, #6]
    b Lcell_next
Lwhole:                             ; can one see it from within the section?
    mov w1, #0
.irp axis, 0, 4, 8                  ; neighbours in x, z, y. At the section's side: yes
    ubfx w2, w17, #\axis, #4
    cbz w2, 3f
    cmp w2, #15
    b.eq 3f
    mov w3, #1 << \axis
    sub w4, w17, w3
    ldrh w4, [x24, w4, uxtw #1]
    ldr w4, [x25, w4, uxtw #2]
    tbz w4, #16, 3f
    add w4, w17, w3
    ldrh w4, [x24, w4, uxtw #1]
    ldr w4, [x25, w4, uxtw #2]
    tbz w4, #16, 3f
.endr
    b Lcell_next
3:  ; the first one of its part stands for it: later ones only make it stronger
    ubfx w1, w17, #2, #2
    ubfx w2, w17, #6, #2
    ubfx w3, w17, #10, #2
    orr w1, w1, w2, lsl #2
    orr w1, w1, w3, lsl #4
    mov x2, x26                     ; look for it
    mov w3, w27
4:  cbz w3, 5f
    sub w3, w3, #1
    ldrb w4, [x2, #LM_KIND]
    ldrh w5, [x2, #6]               ; its part + 1, or 0
    add x2, x2, #LM_SIZE
    cmp w4, w0
    b.ne 4b
    sub w5, w5, #1
    cmp w5, w1
    b.ne 4b
    ldrb w4, [x2, #LM_MANY-LM_SIZE]
    add w4, w4, #1
    strb w4, [x2, #LM_MANY-LM_SIZE]
    sub x1, x2, #LM_SIZE
    bl put_block
    b Lcell_next
5:  add w5, w1, #1
    bl put_one
    cbz x1, Lcell_next
    strh w5, [x1, #6]
    bl put_block
Lcell_next:
    add w13, w13, #1
    cmp w13, #4
    b.ne Lcell
    cbnz w12, Lnext_four
    ldr x10, [x8]
Lnext_four:
    add x9, x9, #4
    cmp x9, #4096
    b.ne Lfour
    ; the lava: just above the middle of its surface
    tbz w28, #0, Lall
    ADR x9, parts
    mov w10, #8
6:  ldrh w11, [x9]
    cbz w11, 7f
    cmp w27, #MOST
    b.hs 7f
    ldrh w12, [x9, #2]
    ldrh w13, [x9, #4]
    ldrh w14, [x9, #6]
.irp r, 12, 13, 14
    lsl w\r, w\r, #4
    udiv w\r, w\r, w11
    add w\r, w\r, #8
.endr
    add w13, w13, #12               ; 1.25 above its block's floor
    mov w15, #255
    cmp w13, w15
    csel w13, w13, w15, lo
    add x1, x26, w27, uxtw #4
    strb w12, [x1]
    strb w13, [x1, #1]
    strb w14, [x1, #2]
    mov w15, #KIND_LAVA
    strb w15, [x1, #LM_KIND]
    mov w15, #15
    strb w15, [x1, #LM_LEVEL]
    mov w15, #255
    cmp w11, w15
    csel w11, w11, w15, lo
    strb w11, [x1, #LM_MANY]
    strh wzr, [x1, #6]
    str xzr, [x1, #LM_BLOCKS]
    add w27, w27, #1
7:  add x9, x9, #8
    subs w10, w10, #1
    b.ne 6b
Lall:
    cbz w27, Lnone
    lsl w0, w27, #4
    add x0, x0, #8
    bl _malloc
    cbz x0, Lnone
    str x27, [x0]
    add x9, x0, #8
8:  ldr q0, [x26], #LM_SIZE
    str q0, [x9], #LM_SIZE
    subs w27, w27, #1
    b.ne 8b
    LEAVE
Lnone:
    mov x0, #0
    LEAVE

; put_one(w0 kind, w16 level, w17 cell) -> x1 LM or NULL when there are too many. x26 = lamps, w27 = how many. Clobbers x2, x3
.p2align 2
put_one:
    mov x1, #0
    cmp w27, #MOST
    b.hs 1f
    add x1, x26, w27, uxtw #4
    add w27, w27, #1
    ubfiz w2, w17, #4, #4
    add w2, w2, #8
    strb w2, [x1]
    lsr w2, w17, #8
    lsl w2, w2, #4
    add w2, w2, #10                 ; a flame is a little above the middle
    strb w2, [x1, #1]
    and w2, w17, #0xf0
    add w2, w2, #8
    strb w2, [x1, #2]
    strb w0, [x1, #LM_KIND]
    strb w16, [x1, #LM_LEVEL]
    mov w2, #1
    strb w2, [x1, #LM_MANY]
    strh wzr, [x1, #6]
    str xzr, [x1, #LM_BLOCKS]
1:  ret
; put_block(x1 LM, w17 cell): this block of its part too. Clobbers x2-x4
.p2align 2
put_block:
    and w2, w17, #3
    ubfx w3, w17, #4, #2
    orr w2, w2, w3, lsl #2
    ubfx w3, w17, #8, #2
    orr w2, w2, w3, lsl #4
    mov x3, #1
    lsl x3, x3, x2
    ldr x4, [x1, #LM_BLOCKS]
    orr x4, x4, x3
    str x4, [x1, #LM_BLOCKS]
    ret

; make_kinds() -> x0 the table, or NULL without memory
.p2align 2
make_kinds:
    ENTER
    ADR x9, _st_count
    ldr w0, [x9]
    mov x1, #1
    bl _calloc
    ADR x9, kinds
    str x0, [x9]
    cbz x0, 9f
    mov x19, x0
    ADR x20, kind_list
1:  ldr x0, [x20], #16
    cbz x0, 8f
    bl _blk_find
    tbnz w0, #31, 1b                ; no such block in this version
    mov w21, w0
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    add x0, x0, x21, lsl #6
    ldp w9, w10, [x0, #BK_FIRST]
    ldur w11, [x20, #-8]
    add x9, x19, x9
2:  strb w11, [x9], #1
    subs w10, w10, #1
    b.ne 2b
    b 1b
8:  mov x0, x19
9:  LEAVE
