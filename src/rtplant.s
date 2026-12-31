; What sways (rthw.s, docs/RAYTRACING.md): which quads of a section are plants, of what kind and how far from what holds them. Only with
; MCASM_RT=1. Main thread.
;
; The fourth vertex of a quad has no use for its tint, which is 255 for the mesher. For a plant it becomes kind << 5 | how many blocks of
; the same plant are between this one and its hold. rt_sway in rtworld.metal has what each kind does.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"

.set STANDS, 1                      ; on the block below
.set LEAVES, 2
.set HANGS, 3                       ; from the block above, or like a vine from a wall
.set IN_WATER, 4                    ; as STANDS
.set ON_WATER, 5
.set MOST, 31
.set STAINED, 24                    ; no plant: glass that rays go through (rthw.s), and glass that lets no light through
.set TINTED, 28
.set CLEAR, 26                      ; glass without a colour: only mirrors know it

.zerofill __DATA,__bss,kinds,8,3    ; u8 per state
.zerofill __DATA,__bss,panes,8,3    ; the same for glass

.section __DATA,__const
.p2align 3
.macro PLANT name, k
    .section __TEXT,__cstring,cstring_literals
Lpn\@: .asciz "minecraft:\name"
    .section __DATA,__const
    .quad Lpn\@, \k
.endm
; Bamboo and big dripleaves stay still: one stands on them or runs into them
plant_list:
.irp n, short_grass, tall_grass, fern, large_fern, dead_bush, bush, firefly_bush, short_dry_grass, tall_dry_grass, sweet_berry_bush, sugar_cane
    PLANT \n, STANDS
.endr
.irp n, dandelion, golden_dandelion, poppy, blue_orchid, allium, azure_bluet, red_tulip, orange_tulip, white_tulip, pink_tulip, oxeye_daisy, cornflower
    PLANT \n, STANDS
.endr
.irp n, lily_of_the_valley, wither_rose, torchflower, open_eyeblossom, closed_eyeblossom, sunflower, lilac, rose_bush, peony, pitcher_plant, pink_petals, wildflowers
    PLANT \n, STANDS
.endr
.irp n, wheat, carrots, potatoes, beetroots, melon_stem, pumpkin_stem, attached_melon_stem, attached_pumpkin_stem, torchflower_crop, pitcher_crop, nether_wart
    PLANT \n, STANDS
.endr
.irp n, oak_sapling, spruce_sapling, birch_sapling, jungle_sapling, acacia_sapling, dark_oak_sapling, cherry_sapling, pale_oak_sapling, bamboo_sapling
    PLANT \n, STANDS
.endr
.irp n, crimson_roots, warped_roots, nether_sprouts, crimson_fungus, warped_fungus, twisting_vines, twisting_vines_plant, small_dripleaf, azalea, flowering_azalea
    PLANT \n, STANDS
.endr
.irp n, oak_leaves, spruce_leaves, birch_leaves, jungle_leaves, acacia_leaves, dark_oak_leaves, cherry_leaves, mangrove_leaves, pale_oak_leaves, azalea_leaves, flowering_azalea_leaves
    PLANT \n, LEAVES
.endr
.irp n, vine, cave_vines, cave_vines_plant, weeping_vines, weeping_vines_plant, hanging_roots, pale_hanging_moss, spore_blossom, mangrove_propagule
    PLANT \n, HANGS
.endr
.irp n, kelp, kelp_plant, seagrass, tall_seagrass
    PLANT \n, IN_WATER
.endr
.irp n, lily_pad, frogspawn
    PLANT \n, ON_WATER
.endr
    .quad 0, 0
pane_list:
.irp n, white, orange, magenta, light_blue, yellow, lime, pink, gray, light_gray, cyan, purple, blue, brown, green, red, black
    PLANT \n\()_stained_glass, STAINED
    PLANT \n\()_stained_glass_pane, STAINED
.endr
    PLANT glass, CLEAR
    PLANT glass_pane, CLEAR
    PLANT tinted_glass, TINTED
    .quad 0, 0
.text

; state_at(w0 x, w1 y, w2 z) -> w0 the block's state, 0 where nothing is loaded. x25 = the chunk asked last or NULL. Clobbers x9-x12
.p2align 2
state_at:
    sub w12, w1, #MIN_Y
    cmp w12, #WORLD_H
    b.hs 9f
    asr w9, w0, #4
    asr w10, w2, #4
    cbz x25, 1f
    ldp w11, w1, [x25, #CH_X]
    cmp w11, w9
    ccmp w1, w10, #0, eq
    b.eq 3f
1:  and w11, w9, #MAP_DIM-1
    and w1, w10, #MAP_DIM-1
    add w11, w11, w1, lsl #6
    ADR x1, _world_chunks
    ldr x25, [x1, w11, uxtw #3]
2:  cbz x25, 9f
    ldp w11, w1, [x25, #CH_X]
    cmp w11, w9
    ccmp w1, w10, #0, eq
    b.eq 3f
    ldr x25, [x25, #CH_CHAIN]
    b 2b
3:  and w0, w0, #15
    and w2, w2, #15
    orr w0, w0, w2, lsl #4
    orr w0, w0, w12, lsl #8
    add x9, x25, #CH_BLOCKS
    ldrh w0, [x9, w0, uxtw #1]
    ret
9:  mov w0, #0
    ret

; BLOCK_OF: w26, w27, w28 = the block that the quad at x19 belongs to. w21, w22, w23 = its section's lowest corner. Clobbers x0-x17
.macro BLOCK_OF
    ldrsh w9, [x19, #MV_X]
    ldrsh w10, [x19, #MV_Y]
    ldrsh w11, [x19, #MV_Z]
.irp i, 1, 2
    ldrsh w12, [x19, #\i*MV_SIZE+MV_X]
    ldrsh w13, [x19, #\i*MV_SIZE+MV_Y]
    ldrsh w14, [x19, #\i*MV_SIZE+MV_Z]
.if \i == 1
    sub w15, w12, w9                ; one side
    sub w16, w13, w10
    sub w17, w14, w11
.endif
.endr
    sub w0, w12, w9                 ; the diagonal
    sub w1, w13, w10
    sub w2, w14, w11
    ; its middle, half a texel towards the inside: which block it is of
    add w9, w9, w12
    add w10, w10, w13
    add w11, w11, w14
    mul w3, w16, w2
    msub w3, w17, w1, w3
    mul w4, w17, w0
    msub w4, w15, w2, w4
    mul w5, w15, w1
    msub w5, w16, w0, w5
.irp r, 3, 4, 5
    cmp w\r, #0
    cset w6, gt
    csinv w\r, w6, wzr, ge          ; its sign
.endr
    sub w9, w9, w3, lsl #4
    sub w10, w10, w4, lsl #4
    sub w11, w11, w5, lsl #4
    mov w6, #15
.irp r, 9, 10, 11
    asr w\r, w\r, #9
    cmp w\r, #0
    csel w\r, w\r, wzr, gt
    cmp w\r, w6
    csel w\r, w\r, w6, lt
.endr
    add w26, w21, w9
    add w27, w22, w10
    add w28, w23, w11
.endm

; _hp_mark(x0 vertices, w1 quads, w2 x, w3 y, w4 z: the section's lowest corner)
FN _hp_mark
    ENTER 32                        ; the block [0], the way to a vine's wall [12]
    cbz w1, 9f
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov x25, #0
    ADR x9, kinds
    ldr x24, [x9]
    cbnz x24, 1f
    ADR x0, plant_list
    ADR x1, kinds
    bl make_kinds
    mov x24, x0
    cbz x24, 9f
1:  BLOCK_OF
    mov w0, w26
    mov w1, w27
    mov w2, w28
    bl state_at
    ldrb w8, [x24, w0, uxtw]
    cbz w8, 8f
    cmp w8, #LEAVES
    b.ne 2f
    ldrb w9, [x19, #MV_FLAGS]       ; whole ones, as without fancy graphics, are blocks like others
    tbz w9, #3, 8f                  ; MVF_CUTOUT
    b 6f
2:  mov w9, #0
    cmp w8, #ON_WATER
    b.eq 7f
    stp w8, wzr, [sp]
    str wzr, [sp, #8]
    cmp w8, #HANGS
    b.eq 3f
    ; how many below it are of its kind
21: sub w27, w27, #1
    mov w0, w26
    mov w1, w27
    mov w2, w28
    bl state_at
    ldp w8, w9, [sp]
    ldrb w10, [x24, w0, uxtw]
    cmp w10, w8
    b.ne 7f
    add w9, w9, #1
    str w9, [sp, #4]
    cmp w9, #MOST
    b.lo 21b
    b 7f
3:  ; what hangs: does it lean on a wall? Its quad is then at that side of its block
    ldrsh w9, [x19, #MV_X]
    ldrsh w10, [x19, #MV_Z]
    ldrsh w11, [x19, #2*MV_SIZE+MV_X]
    ldrsh w12, [x19, #2*MV_SIZE+MV_Z]
    add w9, w9, w11
    add w10, w10, w12
    and w9, w9, #511
    and w10, w10, #511
    mov w3, #0
    mov w4, #0
    cmp w9, #64
    csinv w3, w3, wzr, hs
    cmp w9, #448
    cinc w3, w3, hi
    cmp w10, #64
    csinv w4, w4, wzr, hs
    cmp w10, #448
    cinc w4, w4, hi
    stp w3, w4, [sp, #12]
4:  ldp w3, w4, [sp, #12]
    orr w9, w3, w4
    cbz w9, 5f
    add w0, w26, w3
    mov w1, w27
    add w2, w28, w4
    bl state_at
    ADR x9, _st_fast
    ldr x9, [x9]
    ldr w9, [x9, w0, uxtw #2]
    tbz w9, #16, 5f                 ; MA_OPAQUE
    ldr w9, [sp, #4]                ; it does: held from here on
    cbz w9, 8f
    ldr w8, [sp]
    sub w9, w9, #1
    b 7f
5:  add w27, w27, #1
    mov w0, w26
    mov w1, w27
    mov w2, w28
    bl state_at
    ldp w8, w9, [sp]
    ldrb w10, [x24, w0, uxtw]
    cmp w10, w8
    b.ne 7f
    add w9, w9, #1
    str w9, [sp, #4]
    cmp w9, #MOST
    b.lo 4b
    b 7f
6:  mov w9, #0
7:  orr w9, w9, w8, lsl #5
    strb w9, [x19, #3*MV_SIZE+MV_TINT]
    ; rays ask only what has holes whether it is there
.irp i, 0, 1, 2, 3
    ldrb w9, [x19, #\i*MV_SIZE+MV_FLAGS]
    orr w9, w9, #MVF_CUTOUT
    strb w9, [x19, #\i*MV_SIZE+MV_FLAGS]
.endr
8:  add x19, x19, #4*MV_SIZE
    subs w20, w20, #1
    b.ne 1b
9:  LEAVE

; _hp_glass(x0 vertices, w1 quads, w2 x, w3 y, w4 z: the section's lowest corner, x5 s16 out[8]) -> w0 how many of the quads are glass: they get a mark like that of a plant. out: their lowest and highest corner in the section, in 1/256 block. out[3]: 256, or 512 with stained or tinted glass among them
FN _hp_glass
    ENTER 16                        ; how many [0], u32 1 = not only clear glass [4], out [8]
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov x25, #0
    stp xzr, x5, [sp]
    mvni v8.4h, #0x80, lsl #8       ; 0x7fff
    movi v9.4h, #0x80, lsl #8
    ADR x9, panes
    ldr x24, [x9]
    cbnz x24, 1f
    ADR x0, pane_list
    ADR x1, panes
    bl make_kinds
    mov x24, x0
    cbz x24, 9f
1:  ldrb w9, [x19, #MV_FLAGS]
    tbnz w9, #5, 8f                 ; MVF_FLUID
    BLOCK_OF
    mov w0, w26
    mov w1, w27
    mov w2, w28
    bl state_at
    ldrb w8, [x24, w0, uxtw]
    cbz w8, 8f
    cmp w8, #CLEAR
    b.eq 2f
    mov w9, #1
    str w9, [sp, #4]
2:  lsl w8, w8, #3
    strb w8, [x19, #3*MV_SIZE+MV_TINT]
.irp i, 0, 1, 2, 3
    ldr d0, [x19, #\i*MV_SIZE]
    smin v8.4h, v8.4h, v0.4h
    smax v9.4h, v9.4h, v0.4h
.endr
    ldr w9, [sp]
    add w9, w9, #1
    str w9, [sp]
8:  add x19, x19, #4*MV_SIZE
    subs w20, w20, #1
    b.ne 1b
9:  ldp x0, x5, [sp]
    lsr x9, x0, #32
    add w9, w9, #1
    lsl w9, w9, #8
    mov v8.h[3], w9
    stp d8, d9, [x5]
    mov w0, w0
    LEAVE

; make_kinds(x0 list of names and kinds, x1 where its table goes) -> x0 the table, or NULL without memory
.p2align 2
make_kinds:
    ENTER
    mov x20, x0
    mov x21, x1
    ADR x9, _st_count
    ldr w0, [x9]
    mov x1, #1
    bl _calloc
    str x0, [x21]
    cbz x0, 9f
    mov x19, x0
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
