; Structures built by code: how their pieces are laid out and how each is placed.
; Ported from horizon-world/src/worldgen/structure/: start.rs (generate), legacy.rs, simple.rs, mineshaft.rs,
; ocean_ruin.rs, ruined_portal.rs, nether_fossil.rs, stronghold.rs, temple.rs, fortress.rs, monument.rs, mansion.rs,
; end_city.rs.
; A piece is a PI of structure.inc. While it is placed, x19 = SW, x20 = PI, x21 = DW, x22 = section 29 and x23 = P, the
; frame below. Fixed boxes and blocks are data behind the call (BOX, PUT ..), so a room is mostly a list.
; Pieces change while they are placed (height found, spawner set): structure.s holds SR_LOCK meanwhile.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "blk.inc"
.include "worldgen.inc"
.include "feature.inc"
.include "structure.inc"

; P: one piece being placed
.set P_XX, 0                ; i32 xx, xz, x0, zx, zz, z0: world x = xx*x + xz*z + x0, z = zx*x + zz*z + z0
.set P_Y0, 24
.set P_TURN, 28             ; u8 1 mirrored left_right, u8 1 then turned clockwise
.set P_LO, 32               ; i32[3] local coordinates inside the chunk
.set P_HI, 44
.set P_O, 56                ; i32[3] added to the coordinates of BOX, PUT ..
.set P_KEEP, 72             ; u64* blocks that are not replaced, or 0
.set P_SW, 80
.set P_PI, 88
.set P_TP, 96               ; TP of a template piece
.set P_OPS, P_TP + TP_BYTES ; OP[8]
.set P_COND, P_OPS + 8*OP_BYTES ; u64 conditions of a table
.set P_SEL, P_COND + 8      ; fn(w0 1 on the shell) -> w0 S_*: its drawn states
.set P_BYTES, P_SEL + 8

; ---------------------------------------------------------------- names
; ST: states by number S_*, resolved once per pack. A prepared state is u16 state | fluid (1 water, 2 lava) << 16 |
; the block is marked for post-processing << 18.
.set nst, 0
.macro ST sym, text
    .asciz "minecraft:\text"
    .set S_\sym, nst
    .set nst, nst + 1
.endm
.section __TEXT,__const        ; not a string section: the linker would merge and reorder them
sp_names:
    ST air, "air"
    ST cave, "cave_air"
    ST water, "water"
    ST lava, "lava"
    ST chest, "chest"
    ST wetchest, "chest[waterlogged=true]"
    ST spawner, "spawner"
    ST dispenser, "dispenser"
    ST dispn, "dispenser[facing=north]"
    ST disps, "dispenser[facing=south]"
    ST dispw, "dispenser[facing=west]"
    ST dispe, "dispenser[facing=east]"
    ST chestn, "chest[facing=north]"
    ST chests, "chest[facing=south]"
    ST chestw, "chest[facing=west]"
    ST cheste, "chest[facing=east]"
    ; mineshaft
    ST web, "cobweb"
    ST rail, "rail[shape=north_south]"
    ST raile, "rail[shape=east_west]"
    ST chain, "iron_chain"
    ST wtorchs, "wall_torch[facing=south]"
    ST wtorchn, "wall_torch[facing=north]"
    ST oplanks, "oak_planks"
    ST dplanks, "dark_oak_planks"
    ST olog, "oak_log"
    ST dlog, "dark_oak_log"
    ST ofence, "oak_fence"
    ST dfence, "dark_oak_fence"
    ST ofencew, "oak_fence[west=true]"
    ST dfencew, "dark_oak_fence[west=true]"
    ST ofencee, "oak_fence[east=true]"
    ST dfencee, "dark_oak_fence[east=true]"
    ; treasure, hut, igloo, portal, fossil
    ST sand, "sand"
    ST splanks, "spruce_planks"
    ST mushpot, "potted_red_mushroom"
    ST craft, "crafting_table"
    ST cauldron, "cauldron"
    ST sstn, "spruce_stairs[facing=north,shape=straight]"
    ST sste, "spruce_stairs[facing=east,shape=straight]"
    ST sstw, "spruce_stairs[facing=west,shape=straight]"
    ST ssts, "spruce_stairs[facing=south,shape=straight]"
    ST sstnr, "spruce_stairs[facing=north,shape=outer_right]"
    ST sstnl, "spruce_stairs[facing=north,shape=outer_left]"
    ST sstsl, "spruce_stairs[facing=south,shape=outer_left]"
    ST sstsr, "spruce_stairs[facing=south,shape=outer_right]"
    ST snowb, "snow_block"
    ST ladder, "ladder"
    ST magma, "magma_block"
    ST nrack, "netherrack"
    ST obsidian, "obsidian"
    ST jleaves, "jungle_leaves[persistent=true]"
    ST vine, "vine"
    ST vinen, "vine[north=true]"
    ST vines, "vine[south=true]"
    ST vinew, "vine[west=true]"
    ST vinee, "vine[east=true]"
    ST ghast, "dried_ghast"
    ; stronghold, fortress, temples, monument
    ST wall_torch_e, "wall_torch[facing=east]"
    ST wall_torch_w, "wall_torch[facing=west]"
    ST iron_bars_ns, "iron_bars[north=true,south=true]"
    ST iron_bars_nse, "iron_bars[north=true,south=true,east=true]"
    ST iron_bars_we, "iron_bars[west=true,east=true]"
    ST iron_door_w, "iron_door[facing=west]"
    ST iron_door_w_upper, "iron_door[facing=west,half=upper]"
    ST stone_bricks, "stone_bricks"
    ST smooth_stone_slab, "smooth_stone_slab"
    ST cobblestone, "cobblestone"
    ST wall_torch, "wall_torch"
    ST ladder_w, "ladder[facing=west]"
    ST cobblestone_stairs_s, "cobblestone_stairs[facing=south]"
    ST smooth_stone_slab_double, "smooth_stone_slab[type=double]"
    ST stone_brick_slab, "stone_brick_slab"
    ST bookshelf, "bookshelf"
    ST oak_fence_we, "oak_fence[west=true,east=true]"
    ST oak_fence_ns, "oak_fence[north=true,south=true]"
    ST oak_fence_ne, "oak_fence[north=true,east=true]"
    ST oak_fence_se, "oak_fence[south=true,east=true]"
    ST oak_fence_nw, "oak_fence[north=true,west=true]"
    ST oak_fence_sw, "oak_fence[south=true,west=true]"
    ST ladder_s, "ladder[facing=south]"
    ST oak_fence_nswe, "oak_fence[north=true,south=true,west=true,east=true]"
    ST torch, "torch"
    ST stone_brick_stairs_n, "stone_brick_stairs[facing=north]"
    ST oak_door, "oak_door"
    ST oak_door_upper, "oak_door[half=upper]"
    ST iron_door, "iron_door"
    ST iron_door_upper, "iron_door[half=upper]"
    ST stone_button_n, "stone_button[facing=north]"
    ST stone_button_s, "stone_button[facing=south]"
    ST iron_bars_w, "iron_bars[west=true]"
    ST iron_bars_e, "iron_bars[east=true]"
    ST nether_bricks, "nether_bricks"
    ST nether_brick_fence, "nether_brick_fence"
    ST nether_brick_fence_ns, "nether_brick_fence[north=true,south=true]"
    ST nether_brick_fence_we, "nether_brick_fence[west=true,east=true]"
    ST nether_brick_fence_nse, "nether_brick_fence[north=true,south=true,east=true]"
    ST nether_brick_fence_nsw, "nether_brick_fence[north=true,south=true,west=true]"
    ST nether_brick_fence_w, "nether_brick_fence[west=true]"
    ST nether_brick_fence_e, "nether_brick_fence[east=true]"
    ST nether_brick_fence_ne, "nether_brick_fence[north=true,east=true]"
    ST nether_brick_fence_nw, "nether_brick_fence[north=true,west=true]"
    ST nether_brick_fence_se, "nether_brick_fence[south=true,east=true]"
    ST nether_brick_fence_sw, "nether_brick_fence[south=true,west=true]"
    ST nether_brick_stairs_n, "nether_brick_stairs[facing=north]"
    ST nether_brick_stairs_e, "nether_brick_stairs[facing=east]"
    ST nether_brick_stairs_w, "nether_brick_stairs[facing=west]"
    ST soul_sand, "soul_sand"
    ST nether_wart, "nether_wart"
    ST nether_brick_stairs_s, "nether_brick_stairs[facing=south]"
    ST sandstone, "sandstone"
    ST cut_sandstone, "cut_sandstone"
    ST chiseled_sandstone, "chiseled_sandstone"
    ST orange_terracotta, "orange_terracotta"
    ST blue_terracotta, "blue_terracotta"
    ST sandstone_stairs_n, "sandstone_stairs[facing=north]"
    ST sandstone_stairs_s, "sandstone_stairs[facing=south]"
    ST sandstone_stairs_e, "sandstone_stairs[facing=east]"
    ST sandstone_stairs_w, "sandstone_stairs[facing=west]"
    ST sandstone_slab, "sandstone_slab"
    ST stone_pressure_plate, "stone_pressure_plate"
    ST tnt, "tnt"
    ST mossy_cobblestone, "mossy_cobblestone"
    ST cobblestone_stairs_e, "cobblestone_stairs[facing=east]"
    ST cobblestone_stairs_w, "cobblestone_stairs[facing=west]"
    ST cobblestone_stairs_n, "cobblestone_stairs[facing=north]"
    ST tripwire_hook_e_attached, "tripwire_hook[facing=east,attached=true]"
    ST tripwire_hook_w_attached, "tripwire_hook[facing=west,attached=true]"
    ST tripwire_attached_we, "tripwire[attached=true,west=true,east=true]"
    ST redstone_wire_ns, "redstone_wire[north=side,south=side]"
    ST redstone_wire_nw, "redstone_wire[north=side,west=side]"
    ST redstone_wire_we, "redstone_wire[west=side,east=side]"
    ST tripwire_hook_n_attached, "tripwire_hook[facing=north,attached=true]"
    ST tripwire_hook_s_attached, "tripwire_hook[facing=south,attached=true]"
    ST tripwire_attached_ns, "tripwire[attached=true,north=true,south=true]"
    ST redstone_wire_sw, "redstone_wire[south=side,west=side]"
    ST redstone_wire_n_up, "redstone_wire[north=side,south=up]"
    ST chiseled_stone_bricks, "chiseled_stone_bricks"
    ST lever_n_wall, "lever[facing=north,face=wall]"
    ST redstone_wire_nswe, "redstone_wire[north=side,south=side,west=side,east=side]"
    ST sticky_piston_u, "sticky_piston[facing=up]"
    ST sticky_piston_w, "sticky_piston[facing=west]"
    ST repeater_n, "repeater[facing=north]"
    ST prismarine, "prismarine"
    ST prismarine_bricks, "prismarine_bricks"
    ST dark_prismarine, "dark_prismarine"
    ST sea_lantern, "sea_lantern"
    ST gold_block, "gold_block"
    ST crackedbricks, "cracked_stone_bricks"
    ST mossybricks, "mossy_stone_bricks"
    ST infestedbricks, "infested_stone_bricks"
    ST wetsponge, "wet_sponge"
    ST endportal, "end_portal"
    ST suspicious, "suspicious_sand"
    ST ringn, "end_portal_frame[facing=north,eye=false]"
    ST ringn1, "end_portal_frame[facing=north,eye=true]"
    ST rings, "end_portal_frame[facing=south,eye=false]"
    ST rings1, "end_portal_frame[facing=south,eye=true]"
    ST ringe, "end_portal_frame[facing=east,eye=false]"
    ST ringe1, "end_portal_frame[facing=east,eye=true]"
    ST ringw, "end_portal_frame[facing=west,eye=false]"
    ST ringw1, "end_portal_frame[facing=west,eye=true]"
.set NST, nst

; sets of blocks: names, an empty one behind each set
.set nset, 0
.macro SET sym, names:vararg
    .irp n, \names
    .asciz "minecraft:\n"
    .endr
    .byte 0
    .set B_\sym, nset
    .set nset, nset + 1
.endm
sp_setnames:
    SET open, air, cave_air, void_air, water, lava, glow_lichen, seagrass, tall_seagrass
    SET post, nether_brick_fence, torch, wall_torch, oak_fence, spruce_fence, dark_oak_fence, pale_oak_fence, acacia_fence, birch_fence, jungle_fence, ladder, iron_bars
    SET keepo, oak_planks, oak_log, oak_fence, iron_chain
    SET keepd, dark_oak_planks, dark_oak_log, dark_oak_fence, iron_chain
    SET wet, ice, packed_ice, blue_ice, water
    SET bed, sandstone, stone, andesite, granite, diorite
    SET falling, sand, red_sand, gravel, anvil, chipped_anvil, damaged_anvil, dragon_egg, white_concrete_powder, orange_concrete_powder, magenta_concrete_powder, light_blue_concrete_powder, yellow_concrete_powder, lime_concrete_powder, pink_concrete_powder, gray_concrete_powder, light_gray_concrete_powder, cyan_concrete_powder, purple_concrete_powder, blue_concrete_powder, brown_concrete_powder, green_concrete_powder, red_concrete_powder, black_concrete_powder
.set NSET, nset
.set SETBYTES, 256          ; 2048 blocks
.zerofill __DATA,__bss,sp_st,NST*4,4
.zerofill __DATA,__bss,sp_blk,NST*2,4           ; u16 blocks of the states
.zerofill __DATA,__bss,sp_sets,NSET*SETBYTES,4
.zerofill __DATA,__bss,sp_rec,8,3               ; ST*
.zerofill __DATA,__bss,sp_bk,8,3                ; BK*
.zerofill __DATA,__bss,sp_sec,8,3
.zerofill __DATA,__bss,sp_ice,4,2               ; tag ice

.section __TEXT,__const
.p2align 2
dirs:   .byte 0,-1,0,0, 0,1,0,0, 0,0,-1,0, 0,0,1,0, -1,0,0,0, 1,0,0,0    ; x, y, z by direction
nesw:   .byte 2,5,3,4       ; HORIZONTAL: north, east, south, west
cwise:  .byte 0,1,5,4,2,3   ; clockwise
.text

; w\r = prepared state S_\sym as it is, not turned
.macro PS r, sym
    adrp x16, sp_st@PAGE
    add x16, x16, sp_st@PAGEOFF
    ldr w\r, [x16, #S_\sym*4]
.endm
; w\r = the bare state
.macro PST r, sym
    adrp x16, sp_st@PAGE
    add x16, x16, sp_st@PAGEOFF
    ldrh w\r, [x16, #S_\sym*4]
.endm
; the same of number w\n
.macro PSTN r, n
    adrp x16, sp_st@PAGE
    add x16, x16, sp_st@PAGEOFF
    add x16, x16, w\n, uxtw #2
    ldrh w\r, [x16]
.endm
; tests w\r against some of the SFL_* bits. Uses w17
.macro TSTF r, bits
    MOV32 w17, (\bits)
    tst w\r, w17
.endm
; w\r = block of state w\s. Uses x16
.macro BLOCKOF r, s
    adrp x16, sp_rec@PAGE
    ldr x16, [x16, sp_rec@PAGEOFF]
    mov w17, #ST_SIZE
    umaddl x16, w\s, w17, x16
    ldrh w\r, [x16, #ST_BLOCK]
.endm
; `b.eq` when state w\s is of the block of S_\sym. Uses x16, x17
.macro IS s, sym
    BLOCKOF 17, \s
    adrp x16, sp_blk@PAGE
    add x16, x16, sp_blk@PAGEOFF
    ldrh w16, [x16, #S_\sym*2]
    cmp w16, w17
.endm
; `b.ne` when the block of state w\s is in set B_\sym. Uses x15-x17
.macro INSET s, sym
    BLOCKOF 17, \s
    adrp x16, sp_sets@PAGE
    add x16, x16, sp_sets@PAGEOFF
    add x16, x16, #B_\sym*SETBYTES
    lsr w15, w17, #6
    ldr x15, [x16, x15, lsl #3]
    lsr x15, x15, x17
    tst x15, #1
.endm
; w\r = (w\a + w\b) / 2 towards zero
.macro HALF r, a, b
    add w\r, w\a, w\b
    add w\r, w\r, w\r, lsr #31
    asr w\r, w\r, #1
.endm
; to Lwet when there is water or lava as a block
.macro LIQUID x, y, z
    mov x0, x21
    mov w1, \x
    mov w2, \y
    mov w3, \z
    bl _dc_get
    SFLAGS 9, 0, x21
    tbnz w9, #22, Lwet              ; SFL_LIQUID
.endm
; draws of the structure's stream while placing
.macro RINT bound
    add x0, x21, #DW_RND
    mov w1, #\bound
    bl _wr_bound
.endm
.macro RFLOAT
    add x0, x21, #DW_RND
    bl _wr_float
.endm
; draws while laying out
.macro LINT bound
    add x0, x19, #SW_LR
    mov w1, #\bound
    bl _lr_bound
.endm
.macro LFLOAT
    add x0, x19, #SW_LR
    bl _lr_float
.endm
.macro FCONST s, w, bits            ; a float by its bits
    MOV32 \w, \bits
    fmov \s, \w
.endm
; things with data behind the call. Coordinates are local, P_O is added
.macro BOX x0, y0, z0, x1, y1, z1, edge, fill
    bl i_box
    .byte \x0, \y0, \z0, \x1, \y1, \z1, S_\edge, S_\fill
.endm
.macro BOXS x0, y0, z0, x1, y1, z1, edge, fill      ; not where there is air
    bl i_boxs
    .byte \x0, \y0, \z0, \x1, \y1, \z1, S_\edge, S_\fill
.endm
.macro PUT s, x, y, z
    bl i_put
    .byte \x, \y, \z, S_\s
.endm
.macro COL s, x, y, z                               ; fill_column_down
    bl i_col
    .byte \x, \y, \z, S_\s
.endm
.macro OFS x, y, z                                  ; registers or #numbers
    mov w9, \x
    mov w10, \y
    stp w9, w10, [x23, #P_O]
    mov w9, \z
    str w9, [x23, #P_O+8]
.endm
.macro OFS0
    str xzr, [x23, #P_O]
    str wzr, [x23, #P_O+8]
.endm

; ---------------------------------------------------------------- once

; _sp_make(): resolves the names above. Main thread, called by _sg_make for every world, but the tables are filled once for a
; pack: workers of another world may be reading them. sp_sec is their mark, written last
FN _sp_make
    ENTER 16
    mov w0, #SEC_TPL
    mov x1, sp
    bl _pack_sec
    mov x24, x0
    cbz x0, Lmake_end
    ADR x9, sp_sec
    ldr x10, [x9]
    cmp x10, x0
    b.eq Lmake_tag
    str xzr, [x9]
    mov w0, #0
    bl _st_rec
    ADR x9, sp_rec
    str x0, [x9]
    mov w0, #SEC_BLOCKS
    mov x1, sp
    bl _pack_sec
    ADR x9, sp_bk
    str x0, [x9]
    ADR x0, sp_sets
    mov x1, #NSET*SETBYTES
    bl _bzero
    ADR x19, sp_setnames
    ADR x20, sp_sets
    mov w21, #NSET
1:  ldrb w9, [x19]
    cbz w9, 2f
    mov x0, x19
    bl _blk_find
    tbnz w0, #31, Lunknown
    lsr w9, w0, #6
    mov x10, #1
    lsl x10, x10, x0
    ldr x11, [x20, x9, lsl #3]
    orr x11, x11, x10
    str x11, [x20, x9, lsl #3]
    bl nextname
    b 1b
2:  add x19, x19, #1
    add x20, x20, #SETBYTES
    subs w21, w21, #1
    b.ne 1b
    ADR x19, sp_names
    mov w20, #0
3:  mov x0, x19
    bl _st_find
    tbnz w0, #31, Lunknown
    mov w22, w0
    BLOCKOF 9, 22
    ADR x10, sp_blk
    strh w9, [x10, x20, lsl #1]
    ldr x10, [sp]                   ; whatever
    ADR x10, sp_rec
    ldr x10, [x10]
    mov w11, #ST_SIZE
    umaddl x10, w22, w11, x10
    ldrb w11, [x10, #ST_FLUID]
    orr w23, w22, w11, lsl #16
    INSET 22, post
    cset w9, ne
    orr w23, w23, w9, lsl #18
    ADR x10, sp_st
    str w23, [x10, x20, lsl #2]
    bl nextname
    add w20, w20, #1
    cmp w20, #NST
    b.ne 3b
    ADR x9, sp_sec
    dmb ishst
    str x24, [x9]
Lmake_tag:                          ; a world's own data pack may have another
    mov w0, #0
    CSTR x1, "minecraft:ice"
    bl _tag_find
    ADR x9, sp_ice
    str w0, [x9]
Lmake_end:
    LEAVE
Lunknown:
    mov x0, x19
    b _rt_panic
nextname:                           ; x19 += the string
    ldrb w9, [x19], #1
    cbnz w9, nextname
    ret

; ---------------------------------------------------------------- the frame of a piece (PieceFrame)

; frame(): P from PI_BOX and PI_ORI. Again after the box has moved. Leaf, keeps P_KEEP.
frame:
    ldp w1, w2, [x19, #SW_BOX]
    ldp w3, w4, [x19, #SW_BOX+8]
    ldp w5, w6, [x19, #SW_BOX+16]
    ldrb w9, [x20, #PI_ORI]
    ldp w10, w11, [x20, #PI_BOX]
    ldp w12, w13, [x20, #PI_BOX+8]
    ldr w15, [x20, #PI_BOX+20]
    str xzr, [x23, #P_O]
    str wzr, [x23, #P_O+8]
    mov w16, #1
    mov w17, #-1
    cmp w9, #3
    b.lo 2f
    b.eq 3f
    cmp w9, #5
    b.lo 4f
    b.eq 5f
    ; none: local is world
    stp w16, wzr, [x23, #P_XX]
    stp wzr, wzr, [x23, #P_XX+8]
    stp w16, wzr, [x23, #P_XX+16]
    stp wzr, wzr, [x23, #P_Y0]
    stp w1, w2, [x23, #P_LO]
    stp w3, w4, [x23, #P_LO+8]
    stp w5, w6, [x23, #P_LO+16]
    ret
2:  ; north
    stp w16, wzr, [x23, #P_XX]
    stp w10, wzr, [x23, #P_XX+8]
    stp w17, w15, [x23, #P_XX+16]
    mov w7, #0
    sub w9, w15, w6
    sub w6, w15, w3
    mov w3, w9
    sub w1, w1, w10
    sub w4, w4, w10
    b 6f
3:  ; south
    stp w16, wzr, [x23, #P_XX]
    stp w10, wzr, [x23, #P_XX+8]
    stp w16, w12, [x23, #P_XX+16]
    mov w7, #1
    sub w3, w3, w12
    sub w6, w6, w12
    sub w1, w1, w10
    sub w4, w4, w10
    b 6f
4:  ; west
    stp wzr, w17, [x23, #P_XX]
    stp w13, w16, [x23, #P_XX+8]
    stp wzr, w12, [x23, #P_XX+16]
    mov w7, #0x101
    sub w14, w13, w4                ; z from world x
    sub w9, w13, w1
    sub w1, w3, w12                 ; x from world z
    sub w4, w6, w12
    mov w3, w14
    mov w6, w9
    b 6f
5:  ; east
    stp wzr, w16, [x23, #P_XX]
    stp w10, w16, [x23, #P_XX+8]
    stp wzr, w12, [x23, #P_XX+16]
    mov w7, #0x100
    sub w14, w1, w10
    sub w9, w4, w10
    sub w1, w3, w12
    sub w4, w6, w12
    mov w3, w14
    mov w6, w9
6:  stp w11, w7, [x23, #P_Y0]
    sub w2, w2, w11
    sub w5, w5, w11
    stp w1, w2, [x23, #P_LO]
    stp w3, w4, [x23, #P_LO+8]
    stp w5, w6, [x23, #P_LO+16]
    ret

; wpos: w1, w2, w3 local -> world. Leaf, uses w9-w14, keeps the others
wpos:
    ldp w9, w10, [x23, #P_XX]
    ldp w11, w12, [x23, #P_XX+8]
    ldp w13, w14, [x23, #P_XX+16]
    madd w11, w9, w1, w11
    madd w11, w10, w3, w11
    madd w14, w12, w1, w14
    madd w3, w13, w3, w14
    mov w1, w11
    ldr w9, [x23, #P_Y0]
    add w2, w2, w9
    ret

; to \out when local w1, w2, w3 is outside the chunk's box. Uses w9-w14
.macro INCHUNK out
    ldp w9, w10, [x23, #P_LO]
    ldp w11, w12, [x23, #P_LO+8]
    ldp w13, w14, [x23, #P_LO+16]
    cmp w1, w9
    b.lt \out
    cmp w1, w12
    b.gt \out
    cmp w3, w11
    b.lt \out
    cmp w3, w14
    b.gt \out
    cmp w2, w10
    b.lt \out
    cmp w2, w13
    b.gt \out
.endm
; the same for world coordinates
.macro INBOX out
    ldp w9, w10, [x19, #SW_BOX]
    ldp w11, w12, [x19, #SW_BOX+8]
    ldp w13, w14, [x19, #SW_BOX+16]
    cmp w1, w9
    b.lt \out
    cmp w1, w12
    b.gt \out
    cmp w3, w11
    b.lt \out
    cmp w3, w14
    b.gt \out
    cmp w2, w10
    b.lt \out
    cmp w2, w13
    b.gt \out
.endm

; tstate: w0 = S_* -> w0 prepared state, mirrored and turned as the piece is. Leaf, uses x9-x11.
tstate:
    ADR x9, sp_st
    ldr w0, [x9, w0, uxtw #2]
; turnps: w0 = prepared state -> the same
turnps:
    ldrh w9, [x23, #P_TURN]
    cbz w9, 2f
    and w11, w0, #0xffff
    tbz w9, #0, 1f
    ldr w10, [x22, #TH_MIR]
    add x10, x22, x10
    add x10, x10, x11, lsl #2
    ldrh w11, [x10]
    tbz w9, #8, 3f
1:  ldr w10, [x22, #TH_ROT]
    add x10, x22, x10
    add x11, x11, x11, lsl #1
    ldrh w11, [x10, x11, lsl #1]
3:  bfi w0, w11, #0, #16
2:  ret

; fput: prepared, turned state w4 at local w1, w2, w3 -> w0 1 when it was written (place_block)
fput:
    INCHUNK Lno
    b fputin
; the same at world coordinates, inside the box for sure (write_block)
wput:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    b 1f
fputin:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    bl wpos
1:  stp w1, w2, [sp, #16]
    stp w3, w4, [sp, #24]
    ldr x5, [x23, #P_KEEP]
    cbz x5, 2f
    mov x0, x21
    bl _dc_get
    BLOCKOF 9, 0
    BITS x5, 9, 10, 11
    b.ne 8f
2:  mov x0, x21
    and w4, w4, #0xffff
    mov w5, #UPD_CLIENTS
    bl _sg_set
    ldr w4, [sp, #28]
    lsr w9, w4, #16
    cbz w9, 3f
    ands w4, w9, #3
    b.eq 4f
    mov x0, x21
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    mov w5, #0
    bl _dc_ftick
    ldrb w9, [sp, #30]
4:  tbz w9, #2, 3f
    mov x0, x21
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    bl _dc_mark
3:  mov w0, #1
    ldp x29, x30, [sp], #48
    ret
8:  mov w0, #0
    ldp x29, x30, [sp], #48
    ret
Lno:
    mov w0, #0
    ret

; lput: state S_* w4 at local w1, w2, w3
lput:
    mov x5, x30
    mov w0, w4
    bl tstate
    mov x30, x5
    mov w4, w0
    b fput

; lget: local w1, w2, w3 -> w0 state, air outside the chunk (get). Keeps x4-x8
lget:
    INCHUNK 1f
    mov x15, x30
    bl wpos
    mov x30, x15
    mov x0, x21
    b _dc_get
1:  PST 0, air
    ret

; interior: local w1, w2, w3 -> w0 1 when it lies below the ocean floor (is_interior)
interior:
    add w2, w2, #1
    INCHUNK Lno
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    bl wpos
    str w2, [sp, #16]
    mov w2, w1
    mov w1, #PH_FLOOR_WG
    mov x0, x21
    bl _dc_heightat
    ldr w2, [sp, #16]
    cmp w2, w0
    cset w0, lt
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- boxes

i_put:
    ldrsb w1, [x30], #1
    ldrsb w2, [x30], #1
    ldrsb w3, [x30], #1
    ldrb w4, [x30], #1
    ldp w9, w10, [x23, #P_O]
    ldr w11, [x23, #P_O+8]
    add w1, w1, w9
    add w2, w2, w10
    add w3, w3, w11
    b lput
i_col:
    ldrsb w1, [x30], #1
    ldrsb w2, [x30], #1
    ldrsb w3, [x30], #1
    ldrb w4, [x30], #1
    ldp w9, w10, [x23, #P_O]
    ldr w11, [x23, #P_O+8]
    add w1, w1, w9
    add w2, w2, w10
    add w3, w3, w11
    b coldown
i_boxs:
    mov w8, #1
    b 1f
i_box:
    mov w8, #0
1:  ldp w9, w10, [x23, #P_O]
    ldr w11, [x23, #P_O+8]
    ldrsb w0, [x30]
    ldrsb w1, [x30, #1]
    ldrsb w2, [x30, #2]
    ldrsb w3, [x30, #3]
    ldrsb w4, [x30, #4]
    ldrsb w5, [x30, #5]
    ldrb w6, [x30, #6]
    ldrb w7, [x30, #7]
    add x30, x30, #8
    add w0, w0, w9
    add w1, w1, w10
    add w2, w2, w11
    add w3, w3, w9
    add w4, w4, w10
    add w5, w5, w11
    b gbox

; airbox(w0-w5): cave air
airbox:
    mov w6, #S_cave
; gbox1(w0-w5, w6 S_*)
gbox1:
    mov w7, w6
    mov w8, #0
; gbox(w0, w1, w2 first corner, w3, w4, w5 last one, w6 S_* of the shell, w7 S_* inside, w8 1: not where there is
; air): generate_box
gbox:
    ldp w9, w10, [x23, #P_LO]       ; what of it lies in the chunk
    ldp w11, w12, [x23, #P_LO+8]
    ldp w13, w14, [x23, #P_LO+16]
    cmp w9, w0
    csel w9, w9, w0, gt
    cmp w10, w1
    csel w10, w10, w1, gt
    cmp w11, w2
    csel w11, w11, w2, gt
    cmp w12, w3
    csel w12, w12, w3, lt
    cmp w13, w4
    csel w13, w13, w4, lt
    cmp w14, w5
    csel w14, w14, w5, lt
    cmp w9, w12
    ccmp w10, w13, #0, le
    ccmp w11, w14, #0, le
    b.le 1f
    ret
1:  ENTER 80
    stp w0, w1, [sp]
    stp w2, w3, [sp, #8]
    stp w4, w5, [sp, #16]
    stp w9, w10, [sp, #24]          ; clipped
    stp w11, w12, [sp, #32]
    stp w13, w14, [sp, #40]
    str w8, [sp, #48]
    mov w24, w7
    mov w0, w6
    bl tstate
    mov w25, w0
    mov w0, w24
    bl tstate
    mov w24, w0
    ldr w27, [sp, #28]              ; y
Lgby:
    ldr w26, [sp, #24]              ; x
Lgbx:
    ldr w28, [sp, #32]              ; z
Lgbz:
    ldr w9, [sp, #48]
    cbz w9, 1f
    mov w1, w26
    mov w2, w27
    mov w3, w28
    bl wpos
    mov x0, x21
    bl _dc_get
    SFLAGS 9, 0, x21
    tbnz w9, #0, 3f                 ; SFL_AIR
1:  mov w4, w25
    cmp w24, w25
    b.eq 2f
    ldp w9, w10, [sp]
    ldp w11, w12, [sp, #8]
    ldp w13, w14, [sp, #16]
    cmp w26, w9
    ccmp w26, w12, #4, ne
    ccmp w27, w10, #4, ne
    ccmp w27, w13, #4, ne
    ccmp w28, w11, #4, ne
    ccmp w28, w14, #4, ne
    csel w4, w25, w24, eq
2:  mov w1, w26
    mov w2, w27
    mov w3, w28
    bl fputin
3:  ldr w9, [sp, #44]
    add w28, w28, #1
    cmp w28, w9
    b.le Lgbz
    ldr w9, [sp, #36]
    add w26, w26, #1
    cmp w26, w9
    b.le Lgbx
    ldr w9, [sp, #40]
    add w27, w27, #1
    cmp w27, w9
    b.le Lgby
    LEAVE

; mbox(w0-w5, w6 S_* of all of it, w8 1: only inside the ground, s0 probability): generate_maybe_box without skip_air
; and with one state. Draws for every position, also outside the chunk.
mbox:
    ENTER 48
    stp w0, w1, [sp]
    stp w2, w3, [sp, #8]
    stp w4, w5, [sp, #16]
    fmov s8, s0
    mov w24, w8
    mov w0, w6
    bl tstate
    mov w25, w0
    ldr w27, [sp, #4]
Lmby:
    ldr w26, [sp]
Lmbx:
    ldr w28, [sp, #8]
Lmbz:
    RFLOAT
    fcmp s0, s8
    b.gt 3f
    cbz w24, 1f
    mov w1, w26
    mov w2, w27
    mov w3, w28
    bl interior
    cbz w0, 3f
1:  mov w1, w26
    mov w2, w27
    mov w3, w28
    mov w4, w25
    bl fput
3:  ldr w9, [sp, #20]
    add w28, w28, #1
    cmp w28, w9
    b.le Lmbz
    ldr w9, [sp, #12]
    add w26, w26, #1
    cmp w26, w9
    b.le Lmbx
    ldr w9, [sp, #16]
    add w27, w27, #1
    cmp w27, w9
    b.le Lmby
    LEAVE

; sbox(w0-w5, x6 fn, w8 1: not where there is air): generate_box_selector. fn(w0 1 on the shell) -> w0 S_*, asked for
; every position in turn. It may use x24 to x28 of its caller only through memory.
sbox:
    ENTER 48
    stp w0, w1, [sp]
    stp w2, w3, [sp, #8]
    stp w4, w5, [sp, #16]
    mov x25, x6
    mov w24, w8
    ldr w27, [sp, #4]
Lsby:
    ldr w26, [sp]
Lsbx:
    ldr w28, [sp, #8]
Lsbz:
    cbz w24, 1f
    mov w1, w26
    mov w2, w27
    mov w3, w28
    bl lget
    SFLAGS 9, 0, x21
    tbnz w9, #0, 3f
1:  ldp w9, w10, [sp]
    ldp w11, w12, [sp, #8]
    ldp w13, w14, [sp, #16]
    cmp w26, w9
    ccmp w26, w12, #4, ne
    ccmp w27, w10, #4, ne
    ccmp w27, w13, #4, ne
    ccmp w28, w11, #4, ne
    ccmp w28, w14, #4, ne
    cset w0, eq
    blr x25
    mov w4, w0
    mov w1, w26
    mov w2, w27
    mov w3, w28
    bl lput
3:  ldr w9, [sp, #20]
    add w28, w28, #1
    cmp w28, w9
    b.le Lsbz
    ldr w9, [sp, #12]
    add w26, w26, #1
    cmp w26, w9
    b.le Lsbx
    ldr w9, [sp, #16]
    add w27, w27, #1
    cmp w27, w9
    b.le Lsby
    LEAVE

; dome(w0-w5, w6 S_*): upper_half_sphere without skip_air
dome:
    ENTER 48
    stp w0, w1, [sp]
    stp w2, w3, [sp, #8]
    stp w4, w5, [sp, #16]
    sub w9, w3, w0
    sub w10, w4, w1
    sub w11, w5, w2
    add w9, w9, #1
    add w10, w10, #1
    add w11, w11, #1
    scvtf s8, w9                    ; dx, dy, dz
    scvtf s9, w10
    scvtf s10, w11
    fmov s1, #2.0
    fmov s2, #0.5
    scvtf s11, w0
    fdiv s3, s8, s1
    fadd s11, s11, s3               ; middle
    scvtf s12, w2
    fdiv s3, s10, s1
    fadd s12, s12, s3
    fmul s8, s8, s2
    fmul s10, s10, s2
    mov w0, w6
    bl tstate
    mov w25, w0
    FCONST s13, w9, 0x3f866666      ; 1.05
    ldr w27, [sp, #4]
1:  ldr w26, [sp]
2:  ldr w28, [sp, #8]
3:  ldr w9, [sp, #4]
    sub w9, w27, w9
    scvtf s0, w9
    fdiv s0, s0, s9
    scvtf s1, w26
    fsub s1, s1, s11
    fdiv s1, s1, s8
    scvtf s2, w28
    fsub s2, s2, s12
    fdiv s2, s2, s10
    fmul s1, s1, s1
    fmul s0, s0, s0
    fadd s0, s1, s0
    fmul s2, s2, s2
    fadd s0, s0, s2
    fcmp s0, s13
    b.hi 4f
    mov w1, w26
    mov w2, w27
    mov w3, w28
    mov w4, w25
    bl fput
4:  ldr w9, [sp, #20]
    add w28, w28, #1
    cmp w28, w9
    b.le 3b
    ldr w9, [sp, #12]
    add w26, w26, #1
    cmp w26, w9
    b.le 2b
    ldr w9, [sp, #16]
    add w27, w27, #1
    cmp w27, w9
    b.le 1b
    LEAVE

; coldown(w1, w2, w3 local, w4 S_*): fill_column_down, with the state as it is
coldown:
    INCHUNK Lno
    ENTER 16
    bl wpos
    mov w24, w1
    mov w25, w2
    mov w26, w3
    ADR x9, sp_st
    add x9, x9, w4, uxtw #2
    ldrh w27, [x9]
    ldr w28, [x21, #DW_MINY]
    add w28, w28, #1
1:  mov x0, x21
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _dc_get
    INSET 0, open
    b.eq 9f
    cmp w25, w28
    b.le 9f
    mov x0, x21
    mov w4, w27
    mov w5, #UPD_CLIENTS
    bl _sg_set
    sub w25, w25, #1
    b 1b
9:  LEAVE

; maybe(w1, w2, w3 local, w4 S_*, s0 probability): maybe_block
maybe:
    ENTER 16
    fmov s8, s0
    stp w1, w2, [sp]
    stp w3, w4, [sp, #8]
    RFLOAT
    fcmp s0, s8
    b.pl 9f
    ldp w1, w2, [sp]
    ldp w3, w4, [sp, #8]
    bl lput
9:  LEAVE

; ---------------------------------------------------------------- chests, spawners, mobs

; loot tables by number LT_*
.set nlt, 0
.macro LT sym, text
    .asciz "minecraft:chests/\text"
    .set LT_\sym, nlt
    .set nlt, nlt + 1
.endm
.section __TEXT,__const
sp_loot:
    LT treasure, "buried_treasure"
    LT igloo, "igloo_chest"
    LT wmap, "shipwreck_map"
    LT wtreasure, "shipwreck_treasure"
    LT wsupply, "shipwreck_supply"
    LT ruinbig, "underwater_ruin_big"
    LT ruinsmall, "underwater_ruin_small"
    LT sh_crossing, "stronghold_crossing"
    LT sh_corridor, "stronghold_corridor"
    LT sh_library, "stronghold_library"
    LT fortress, "nether_bridge"
    LT desert, "desert_pyramid"
    LT jungle, "jungle_temple"
    LT jtrap, "jungle_temple_dispenser"
    LT city, "end_city_treasure"
    LT mansion, "woodland_mansion"
.text

; loot(w1, w2, w3 world, x4 id cstr of the block entity, w5 LT_*): a block entity with a loot table and its seed
loot:
    ENTER 256
    stp w1, w2, [sp, #240]
    str w3, [sp, #248]
    mov x24, x4
    ADR x25, sp_loot
1:  cbz w5, 2f
    ldrb w9, [x25], #1
    cbnz w9, 1b
    sub w5, w5, #1
    b 1b
2:  mov x0, sp
    mov w1, #8
    CSTR x2, "id"
    bl _f2_ntag
    mov x1, x24
    bl _f2_nstr
    mov w1, #8
    CSTR x2, "LootTable"
    bl _f2_ntag
    mov x1, x25
    bl _f2_nstr
    mov w1, #4
    CSTR x2, "LootTableSeed"
    bl _f2_ntag
    mov x26, x0
    add x0, x21, #DW_RND
    bl _wr_long
    rev x0, x0
    str x0, [x26], #8
    strb wzr, [x26], #1
    mov x4, sp
    sub x5, x26, x4
    ldp w1, w2, [sp, #240]
    ldr w3, [sp, #248]
    mov x0, x21
    bl _dc_be
    LEAVE

; chest(w1, w2, w3 local, w4 LT_*) -> w0 1 when it was set: create_chest
chest:
    mov x5, x30
    bl wpos
    mov x30, x5
    mov w5, #-1
; wchest(w1, w2, w3 world, w4 LT_*, w5 state or -1: turned towards the open)
wchest:
    INBOX Lno
    ENTER 32
    stp w1, w2, [sp]
    stp w3, w4, [sp, #8]
    mov w24, w5
    mov x0, x21
    bl _dc_get
    IS 0, chest
    b.eq 8f
    tbz w24, #31, 2f
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    bl reorient
    mov w24, w0
2:  mov x0, x21
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    mov w4, w24
    mov w5, #UPD_CLIENTS
    bl _sg_set
    ldp w1, w2, [sp]
    ldp w3, w5, [sp, #8]
    CSTR x4, "minecraft:chest"
    bl loot
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; reorient(w1, w2, w3 world) -> w0 the state of a chest there
reorient:
    ENTER 32
    stp w1, w2, [sp]
    str w3, [sp, #8]
    mov w24, #0                     ; bit per direction: nothing to see through
    mov w25, #0                     ; HORIZONTAL
    mov w26, #0                     ; how many, last one
    mov w27, #0
    mov w28, #0                     ; next to another chest
1:  ADR x9, nesw
    ldrb w10, [x9, x25]
    ADR x9, dirs
    add x9, x9, x10, lsl #2
    ldrsb w11, [x9]
    ldrsb w12, [x9, #2]
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    add w1, w1, w11
    add w3, w3, w12
    str w10, [sp, #12]
    mov x0, x21
    bl _dc_get
    ldr w10, [sp, #12]
    SFLAGS 9, 0, x21
    tbz w9, #10, 2f                 ; SFL_SOLIDRENDER
    mov w11, #1
    lsl w11, w11, w10
    orr w24, w24, w11
2:  IS 0, chest
    b.ne 3f
    mov w28, #1
3:  ; vanilla stops looking at the second solid one, but a chest seen before it counts
    cmp w26, #2
    b.hs 4f
    cbnz w28, 8f
    ldrb w9, [sp, #12]
    lsr w9, w24, w9
    tbz w9, #0, 4f
    add w26, w26, #1
    ldr w27, [sp, #12]
4:  add w25, w25, #1
    cmp w25, #4
    b.ne 1b
    eor w27, w27, #1                ; away from the only one
    cmp w26, #1
    b.eq 6f
    mov w27, #2                     ; the default looks north
    lsr w9, w24, w27
    tbz w9, #0, 5f
    eor w27, w27, #1
5:  lsr w9, w24, w27
    tbz w9, #0, 5f
    ADR x9, cwise
    ldrb w27, [x9, x27]
5:  lsr w9, w24, w27
    tbz w9, #0, 6f
    eor w27, w27, #1
6:  add w9, w27, #S_chestn - 2
    PSTN 0, 9
    LEAVE
8:  PST 0, chest
    LEAVE

; dispenser(w1, w2, w3 local, w4 direction, x5 loot table cstr LT_*) -> w0: create_dispenser
dispenser:
    INCHUNK Lno
    ENTER 32
    stp w1, w2, [sp]
    str w3, [sp, #8]
    mov w24, w4
    mov w25, w5
    bl lget
    IS 0, dispenser
    b.eq 8f
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    add w4, w24, #S_dispn - 2
    bl lput
    cbz w0, 7f
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    bl wpos
    CSTR x4, "minecraft:dispenser"
    mov w5, w25
    bl loot
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; mobspawner(w1, w2, w3 world, x4 entity id cstr)
mobspawner:
    ENTER 32
    stp w1, w2, [sp]
    str w3, [sp, #8]
    mov x24, x4
    mov x0, x21
    PST 4, spawner
    mov w5, #UPD_CLIENTS
    bl _sg_set
    mov x0, x21
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    mov x4, x24
    bl _f2_spawner
    LEAVE

; ent_nbt(x0 out, x1 id cstr, w2, w3, w4 block, d0 added to y) -> x0 behind: id, Pos, Rotation of a new entity
ent_nbt:
    ENTER 32
    mov w24, w2
    mov w25, w3
    mov w26, w4
    fmov d8, d0
    mov x27, x1
    mov w1, #8
    CSTR x2, "id"
    bl _f2_ntag
    mov x1, x27
    bl _f2_nstr
    mov w1, #9
    CSTR x2, "Pos"
    bl _f2_ntag
    fmov d1, #0.5
    mov w9, #6
    strb w9, [x0], #1
    MOV32 w9, 0x03000000            ; three
    str w9, [x0], #4
    scvtf d2, w24
    fadd d2, d2, d1
    scvtf d3, w25
    fadd d3, d3, d8
    scvtf d4, w26
    fadd d4, d4, d1
    fmov x9, d2
    fmov x10, d3
    fmov x11, d4
    rev x9, x9
    rev x10, x10
    rev x11, x11
    stp x9, x10, [x0], #16
    str x11, [x0], #8
    mov w1, #9
    CSTR x2, "Rotation"
    bl _f2_ntag
    mov w9, #5
    strb w9, [x0], #1
    MOV32 w9, 0x02000000
    str w9, [x0], #4
    str xzr, [x0], #8
    LEAVE

; mob(w1, w2, w3 world, x4 id cstr, w5 bits: 1 horizon:finalize, 2 PersistenceRequired): spawn_nbt and its entity
mob:
    ENTER 272
    mov x9, x4
    mov w24, w1
    mov w25, w2
    mov w26, w3
    mov w28, w5
    mov w4, w3
    mov w3, w2
    mov w2, w1
    mov x1, x9
    mov x0, sp
    fmov d0, xzr
    bl ent_nbt
    mov w27, #1
    tbz w28, #1, 1f
    mov w1, #1
    CSTR x2, "PersistenceRequired"
    bl _f2_ntag
    strb w27, [x0], #1
1:  tbz w28, #0, 2f
    mov w1, #1
    CSTR x2, "horizon:finalize"
    bl _f2_ntag
    strb w27, [x0], #1
2:  strb wzr, [x0], #1
    mov x4, sp
    sub x5, x0, x4
    mov x0, x21
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _dc_ent
    LEAVE

; PI_D of scattered pieces
.set PS_HPOS, PI_D          ; i32 height it settled at, -1 not yet
.set PS_A, PI_D + 4         ; u8 hut: witch and cat are there

; ---------------------------------------------------------------- pieces made of a template (TemplatePiece)

; PI_D of these
.set PD_PIVOT, PI_D         ; i32[3]
.set PD_Y, PI_D + 12        ; i32 its height, once found
.set PD_OK, PI_D + 16       ; u8 PD_Y counts
.set PD_A, PI_D + 17        ; u8 wreck: beached. Ruin: 1 warm, 2 large. Igloo: 0 top, 1 middle, 2 bottom. Portal: placement.
                            ; End city: 1 its air is placed too
.set PD_B, PI_D + 18        ; u8 portal: 1 cold, 2 air pocket, 4 overgrown, 8 vines, 16 blackstone
.set PD_F, PI_D + 20        ; f32 ruin: integrity. Portal: mossiness

; nth(x0 names, w1 n) -> x0
nth:
1:  cbz w1, 2f
    ldrb w9, [x0], #1
    cbnz w9, 1b
    sub w1, w1, #1
    b 1b
2:  ret

; tpiece(x0 name, w1 PK_*, w2 x, w3 y, w4 z, w5 rotation, w6 mirror, w7 pivot x | pivot z << 16) -> x0 PI*, or 0 when
; there is no such template. x19 = SW
tpiece:
    ENTER
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    mov w25, w6
    mov w26, w7
    bl _tpl_find
    cbz x0, 9f
    mov x27, x0
    mov x0, x19
    bl _sg_piece
    mov x28, x0
    strb w20, [x28, #PI_KIND]
    mov w9, #2
    strb w9, [x28, #PI_ORI]         ; saved like that
    strb w24, [x28, #PI_ROT]
    strb w25, [x28, #PI_MIR]
    stp w21, w22, [x28, #PI_POS]
    str w23, [x28, #PI_POS+8]
    and w9, w26, #0xffff
    lsr w10, w26, #16
    str w9, [x28, #PD_PIVOT]
    str w10, [x28, #PD_PIVOT+8]
    ADR x9, sp_sec
    ldr x9, [x9]
    ldr w10, [x9, #TH_TPL]
    add x10, x9, x10
    sub x10, x27, x10
    lsr x10, x10, #6
    str w10, [x28, #PI_EL]
    mov x0, x28
    mov x1, x27
    add x2, x28, #PI_POS
    mov w3, w24
    add x4, x28, #PD_PIVOT
    mov w5, w25
    bl _tpl_box
    mov x0, x28
9:  LEAVE

; tplof: x1 = TPL* of the piece. Leaf.
tplof:
    ldr w9, [x20, #PI_EL]
    ldr w10, [x22, #TH_TPL]
    add x10, x22, x10
    add x1, x10, x9, lsl #6
    ret

; tpset(w1, w2, w3 position, w4 TPF_*): P_TP for the piece, without processors. Leaf.
tpset:
    add x9, x23, #P_TP
    movi v0.16b, #0
    stp q0, q0, [x9]
    stp q0, q0, [x9, #32]
    stp q0, q0, [x9, #64]
    stp w1, w2, [x9, #TP_POS]
    str w3, [x9, #TP_POS+8]
    ldr d0, [x19, #SW_PREF]
    ldr w10, [x19, #SW_PREF+8]
    str d0, [x9, #TP_REF]
    str w10, [x9, #TP_REF+8]
    ldr d0, [x20, #PD_PIVOT]
    ldr w10, [x20, #PD_PIVOT+8]
    str d0, [x9, #TP_PIVOT]
    str w10, [x9, #TP_PIVOT+8]
    ldr q0, [x19, #SW_BOX]
    ldr d1, [x19, #SW_BOX+16]
    stur q0, [x9, #TP_BOX]
    stur d1, [x9, #TP_BOX+16]
    ldrb w10, [x20, #PI_ROT]
    strb w10, [x9, #TP_ROT]
    ldrb w10, [x20, #PI_MIR]
    strb w10, [x9, #TP_MIRROR]
    orr w4, w4, #TPF_BOX
    strb w4, [x9, #TP_FLAGS]
    mov w10, #UPD_CLIENTS
    str w10, [x9, #TP_UPD]
    add x10, x21, #DW_RND
    str x10, [x9, #TP_LOOT]
    add x10, x23, #P_OPS
    str x10, [x9, #TP_OPS]
    ret
; op(w0 OP_*, w1 a, w2 b as bits): one more processor. Leaf.
op:
    ldr w9, [x23, #P_TP+TP_NOPS]
    add w10, w9, #1
    str w10, [x23, #P_TP+TP_NOPS]
    add x10, x23, #P_OPS
    add x10, x10, x9, lsl #4
    stp w0, w1, [x10]
    stp w2, wzr, [x10, #8]
    ret
; opof(x0 PLI*, w1 n): number n of a list of the pack. Leaf.
opof:
    ldr w9, [x0, #PLI_OPS]
    add x9, x22, x9
    ldr q0, [x9, w1, uxtw #4]
    ldr w9, [x23, #P_TP+TP_NOPS]
    add w10, w9, #1
    str w10, [x23, #P_TP+TP_NOPS]
    add x10, x23, #P_OPS
    str q0, [x10, x9, lsl #4]
    ret
; tpgo -> w0 1 when something was placed
tpgo:
    mov x15, x30
    bl tplof
    mov x30, x15
    mov x0, x21
    add x2, x23, #P_TP
    b _tpl_place
; tpmarks(x3 fn): fn(w1, w2, w3 world, x4 text, w5 length) for every mark, with the registers of the piece
tpmarks:
    mov x15, x30
    bl tplof
    mov x30, x15
    mov x0, x21
    add x2, x23, #P_TP
    mov x4, x23
    b _tpl_markers
; at the start of such a fn
.macro MARK locals=0
    ENTER \locals
    mov x23, x0
    ldp x19, x20, [x23, #P_SW]
    ldr x21, [x19, #SW_DW]
    ldr x22, [x19, #SW_SEC]
    mov w24, w1
    mov w25, w2
    mov w26, w3
    mov x27, x4
    mov w28, w5
.endm
; `b.eq` when the mark is \text
.macro ISMARK text
    mov x0, x27
    mov w1, w28
    CSTR x2, "\text"
    bl marked
.endm
marked:                             ; x0 text, w1 length, x2 cstr. Leaf.
    ldrb w9, [x2], #1
    cbz w1, 1f
    ldrb w10, [x0], #1
    sub w1, w1, #1
    cmp w9, w10
    b.eq marked
    ret
1:  cmp w9, #0
    ret

; ---------------------------------------------------------------- the two entries

; _sp_start(SW*) -> w0 1: lays out the pieces of SW_SD in chunk SW_CX, SW_CZ with SW_LR (start.rs, generate)
FN _sp_start
    ENTER 48
    mov x19, x0
    ldr x22, [x19, #SW_SEC]
    ldr x28, [x19, #SW_SD]
    ldp w24, w25, [x19, #SW_CX]
    lsl w24, w24, #4                ; first block of the chunk
    lsl w25, w25, #4
    ldrb w9, [x28, #SD_KIND]
    ADR x10, Lstarts
    ldrsw x9, [x10, w9, uxtw #2]
    add x10, x10, x9
    br x10
    .p2align 2
Lstarts:
    .long Lst_no - Lstarts
    .long Lst_treasure - Lstarts
    .long Lst_igloo - Lstarts
    .long Lst_hut - Lstarts
    .long Lst_desert - Lstarts
    .long Lst_jungle - Lstarts
    .long Lst_portal - Lstarts
    .long Lst_mansion - Lstarts
    .long Lst_monument - Lstarts
    .long Lst_wreck - Lstarts
    .long Lst_ruin - Lstarts
    .long Lst_shaft - Lstarts
    .long Lst_strong - Lstarts
    .long Lst_fort - Lstarts
    .long Lst_fossil - Lstarts
    .long Lst_city - Lstarts
Lst_no:
    mov w0, #0
    LEAVE
; the middle of the chunk at the height it was measured
Lst_mid:                            ; w0 y
    mov w2, w0
    add w1, w24, #8
    add w3, w25, #8
Lst_at:                             ; w1, w2, w3: the start counts when this biome fits
    mov x0, x19
    bl _sg_biome_ok
    LEAVE
; w26 = y of the middle, or there is no start
.macro MIDDLE kind
    mov x0, x19
    mov w1, #\kind
    bl _sg_center
    cbz w1, Lst_no
    mov w26, w0
.endm

Lst_treasure:
    MIDDLE 2
    mov x0, x19
    bl _sg_piece
    add w9, w24, #9
    mov w10, #90
    add w11, w25, #9
    stp w9, w10, [x0, #PI_BOX]
    stp w11, w9, [x0, #PI_BOX+8]
    stp w10, w11, [x0, #PI_BOX+16]
    stp w9, w10, [x0, #PI_POS]
    str w11, [x0, #PI_POS+8]
    mov w9, #PK_TREASURE
    strb w9, [x0, #PI_KIND]
    mov w0, w26
    b Lst_mid

Lst_hut:
    MIDDLE 1
    mov w0, #PK_HUT
    mov w1, #7
    mov w2, #7
    mov w3, #9
    bl scattered
    mov w0, w26
    b Lst_mid

Lst_igloo:
    MIDDLE 1
    LINT 4
    mov w27, w0
    add x0, x19, #SW_LR
    bl _lr_double
    fmov d1, #0.5
    fcmp d0, d1
    b.pl 2f
    LINT 8
    add w0, w0, #4
    add w28, w0, w0, lsl #1         ; depth * 3
    mov w0, #2
    mov w1, w28
    bl igloo
    cbz x0, Lst_no
    sub w28, w28, #3
    mov w23, #0
1:  mov w0, #1
    mov w1, w23
    bl igloo
    cbz x0, Lst_no
    add w23, w23, #3
    cmp w23, w28
    b.ne 1b
2:  mov w0, #0
    mov w1, #0
    bl igloo
    cbz x0, Lst_no
    mov w0, w26
    b Lst_mid

Lst_wreck:
    ldrb w23, [x28, #SD_FLAGS]
    mov x0, x19
    mov w1, #2
    sub w1, w1, w23
    bl _sg_center
    cbz w1, Lst_no
    mov w26, w0
    LINT 4
    mov w27, w0
    add x0, x19, #SW_LR
    mov w1, #20
    mov w9, #11
    cmp w23, #0
    csel w1, w1, w9, eq
    bl _lr_bound
    mov w1, w0
    ADR x0, wrecks
    ADR x9, beached
    cmp w23, #0
    csel x0, x0, x9, eq
    bl nth
    mov w1, #PK_WRECK
    mov w2, w24
    mov w3, #90
    mov w4, w25
    mov w5, w27
    mov w6, #0
    MOV32 w7, 4 | 15 << 16
    bl tpiece
    cbz x0, Lst_no
    strb w23, [x0, #PD_A]
    ; the big ones are measured now
    mov x20, x0
    bl tplof
    ldrh w9, [x1, #TPL_SIZE]
    ldrh w10, [x1, #TPL_SIZE+2]
    cmp w9, #32
    csel w11, w9, w10, gt
    cmp w11, #32
    b.le 5f
    mov w28, w10
    ldr w9, [x20, #PI_BOX]
    ldr w10, [x20, #PI_BOX+8]
    ldr w11, [x20, #PI_BOX+12]
    ldr w12, [x20, #PI_BOX+20]
    sub w11, w11, w9
    sub w12, w12, w10
    add w3, w11, #1
    add w4, w12, #1
    mov w1, w9
    mov w2, w10
    bl corners
    mov w9, w1
    cmp w1, #0                      ; / 4 towards zero
    add w10, w1, #3
    csel w9, w10, w9, lt
    asr w9, w9, #2
    cbz w23, 4f
    sub w27, w0, w28, lsr #1
    LINT 3
    sub w9, w27, w0
4:  str w9, [x20, #PD_Y]
    mov w9, #1
    strb w9, [x20, #PD_OK]
5:  mov w0, w26
    b Lst_mid

Lst_ruin:
    MIDDLE 2
    LINT 4
    mov w3, w0
    mov w1, w24
    mov w2, w25
    bl ruins
    cbz w0, Lst_no
    mov w0, w26
    b Lst_mid

Lst_shaft:
    bl shaft                        ; -> w1, w2, w3
    b Lst_at

Lst_portal:
    bl portal
    cbz w0, Lst_no
    b Lst_at

Lst_fossil:
    LINT 16
    add w24, w24, w0
    LINT 16
    add w25, w25, w0
    mov x0, x19
    bl _jig_sample
    mov w26, w0
    mov x0, x19
    mov w1, w24
    mov w2, w25
    bl _sg_column
    ldr x9, [x19, #SW_WG]
    ldr w27, [x9, #WG_SEA]
1:  cmp w26, w27                    ; find_floor
    b.le Lst_no
    mov w1, w26
    bl colat
    mov w23, w0
    sub w26, w26, #1
    mov w1, w26
    bl colat
    cbnz w23, 1b
    tbz w0, #1, 1b
    cmp w26, w27
    b.le Lst_no
    mov x0, x19
    mov w1, w24
    mov w2, w26
    mov w3, w25
    bl _sg_biome_ok
    cbz w0, Lst_no
    LINT 4
    mov w27, w0
    LINT 14
    mov w1, w0
    ADR x0, fossils
    bl nth
    mov w1, #PK_FOSSIL
    mov w2, w24
    mov w3, w26
    mov w4, w25
    mov w5, w27
    mov w6, #0
    mov w7, #0
    bl tpiece
    cmp x0, #0
    cset w0, ne
    LEAVE

; colat(w1 y) -> w0 bits: 1 something other than air, 2 something that blocks motion, in the column _sg_column was
; asked for
colat:
    ldr x9, [x19, #SW_WG]
    ldp w10, w11, [x9, #WG_MINY]
    sub w10, w1, w10
    cmp w10, w11
    b.hs 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    bl _sg_state
    ldp x29, x30, [sp], #16
    ldr x9, [x19, #SW_WG]
    ldr w9, [x9, #WG_AIR]
    cmp w0, w9
    cset w9, ne
    lsr w0, w0, #30
    orr w0, w9, w0
    ret
1:  mov w0, #0
    ret

; corners(w1 x, w2 z, w3 size x, w4 size z) -> w0 lowest first occupied height of the four corners, w1 their sum
corners:
    ENTER
    mov w24, w1
    mov w25, w2
    mov w26, w3
    mov w27, w4
    mov w28, #0
    mov w23, #0x7fffffff
    mov w22, #0
1:  tst w22, #1                     ; the order does not matter
    csel w9, wzr, w27, eq
    tst w22, #2
    csel w10, wzr, w26, eq
    add w1, w24, w10
    add w2, w25, w9
    mov x0, x19
    mov w3, #1
    bl _sg_height
    sub w0, w0, #1
    add w28, w28, w0
    cmp w0, w23
    csel w23, w0, w23, lt
    add w22, w22, #1
    cmp w22, #4
    b.ne 1b
    mov w0, w23
    mov w1, w28
    LEAVE

; scattered(w0 PK_*, w1 width, w2 height, w3 depth) -> x0 PI* at the chunk's corner, looking anywhere (Scattered::new)
; w24, w25 = the corner
scattered:
    ENTER 16
    stp w0, w1, [sp]
    stp w2, w3, [sp, #8]
    LINT 4
    ADR x9, nesw
    ldrb w20, [x9, x0]
    mov x0, x19
    bl _sg_piece
    ldp w9, w10, [sp]
    ldp w11, w12, [sp, #8]
    strb w9, [x0, #PI_KIND]
    strb w20, [x0, #PI_ORI]
    cmp w20, #4                     ; west and east lie across
    csel w13, w10, w12, lo
    csel w14, w12, w10, lo
    mov w15, #64
    stp w24, w15, [x0, #PI_BOX]
    add w13, w13, w24
    sub w13, w13, #1
    stp w25, w13, [x0, #PI_BOX+8]
    add w11, w11, #63
    add w14, w14, w25
    sub w14, w14, #1
    stp w11, w14, [x0, #PI_BOX+16]
    mov w9, #-1
    str w9, [x0, #PS_HPOS]
    LEAVE

; _sp_place(SW*, PI*): the part of a piece in the chunk being decorated
FN _sp_place
    ENTER P_BYTES
    mov x19, x0
    mov x20, x1
    ldr x21, [x19, #SW_DW]
    ldr x22, [x19, #SW_SEC]
    mov x23, sp
    stp x19, x20, [x23, #P_SW]
    str xzr, [x23, #P_KEEP]
    bl frame
    ldrb w9, [x20, #PI_KIND]
    ADR x10, Lplaces
    ldrsw x9, [x10, w9, uxtw #2]
    add x10, x10, x9
    blr x10
    LEAVE
    .p2align 2
Lplaces:
    .long pl_none - Lplaces
    .long pl_treasure - Lplaces
    .long pl_hut - Lplaces
    .long pl_room - Lplaces
    .long pl_corridor - Lplaces
    .long pl_crossing - Lplaces
    .long pl_stairs - Lplaces
    .long pl_igloo - Lplaces
    .long pl_wreck - Lplaces
    .long pl_ruin - Lplaces
    .long pl_portal - Lplaces
    .long pl_fossil - Lplaces
    .long pl_strong - Lplaces
    .long pl_fort - Lplaces
    .long pl_desert - Lplaces
    .long pl_jungle - Lplaces
    .long pl_monument - Lplaces
    .long pl_mroom - Lplaces
    .long pl_city - Lplaces
    .long pl_mansion - Lplaces
pl_none:
    ret

; _sp_after(SW*, PI* first): once all pieces of a start are placed in the chunk (after_place)
FN _sp_after
    ldrb w9, [x1, #PI_KIND]
    cmp w9, #PK_MANSION
    ccmp w9, #PK_DESERT, #4, ne
    b.ne Lret
    ENTER P_BYTES
    mov x19, x0
    mov x20, x1
    ldr x21, [x19, #SW_DW]
    ldr x22, [x19, #SW_SEC]
    mov x23, sp
    stp x19, x20, [x23, #P_SW]
    str xzr, [x23, #P_KEEP]
    bl frame
    ldrb w9, [x20, #PI_KIND]
    cmp w9, #PK_MANSION
    b.eq 1f
    bl sands
    LEAVE
1:  bl cellar
    LEAVE

; ---------------------------------------------------------------- buried treasure (simple.rs)

pl_treasure:
    ENTER 32
    ldr w24, [x20, #PI_POS]
    ldr w26, [x20, #PI_POS+8]
    mov x0, x21
    mov w1, #PH_FLOOR_WG
    mov w2, w24
    mov w3, w26
    bl _dc_heightat
    mov w25, w0
1:  ldr w9, [x21, #DW_MINY]
    cmp w25, w9
    b.le 9f
    mov x0, x21
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _dc_get
    mov w27, w0
    mov x0, x21
    sub w2, w25, #1
    bl _dc_get
    mov w28, w0
    INSET 0, bed
    b.ne 2f
    sub w25, w25, #1
    b 1b
2:  SFLAGS 9, 27, x21
    TSTF 9, SFL_AIR | SFL_LIQUID
    b.eq 3f
    PST 27, sand
3:  str wzr, [sp]
4:  ldr w9, [sp]
    ADR x10, dirs
    add x10, x10, x9, lsl #2
    ldrsb w1, [x10]
    ldrsb w2, [x10, #1]
    ldrsb w3, [x10, #2]
    add w1, w1, w24
    add w2, w2, w25
    add w3, w3, w26
    mov x0, x21
    bl _dc_get
    SFLAGS 9, 0, x21
    TSTF 9, SFL_AIR | SFL_LIQUID
    b.eq 6f
    stp w1, w2, [sp, #8]
    str w3, [sp, #16]
    mov w4, w27
    ldr w9, [sp]
    cmp w9, #1
    b.eq 5f
    mov x0, x21
    sub w2, w2, #1
    bl _dc_get
    SFLAGS 9, 0, x21
    TSTF 9, SFL_AIR | SFL_LIQUID
    csel w4, w28, w27, ne
5:  mov x0, x21
    ldp w1, w2, [sp, #8]
    ldr w3, [sp, #16]
    mov w5, #UPD_ALL
    bl _sg_set
6:  ldr w9, [sp]
    add w9, w9, #1
    str w9, [sp]
    cmp w9, #6
    b.ne 4b
    stp w24, w25, [x20, #PI_D]      ; saved as its place from now on
    str w26, [x20, #PI_D+8]
    mov w9, #1
    str w9, [x20, #PI_D+12]
    mov w1, w24
    mov w2, w25
    mov w3, w26
    mov w4, #LT_treasure
    mov w5, #-1
    bl wchest
9:  LEAVE

; ---------------------------------------------------------------- swamp hut, and how scattered pieces settle

; average(w1 offset) -> w0 1: moves the piece onto the ground of this chunk (average_ground)
average:
    ldr w9, [x20, #PS_HPOS]
    tbnz w9, #31, 1f
    mov w0, #1
    ret
1:  ENTER
    mov w28, w1
    ldp w3, w4, [x19, #SW_BOX]
    ldp w5, w6, [x19, #SW_BOX+8]
    ldr w8, [x19, #SW_BOX+20]
    ldr w9, [x20, #PI_BOX]
    ldr w10, [x20, #PI_BOX+8]
    ldr w11, [x20, #PI_BOX+12]
    ldr w12, [x20, #PI_BOX+20]
    cmp w9, w3
    csel w24, w9, w3, gt
    cmp w11, w6
    csel w25, w11, w6, lt
    cmp w10, w5
    csel w26, w10, w5, gt
    cmp w12, w8
    csel w27, w12, w8, lt
    subs w9, w25, w24
    b.lt 8f
    subs w10, w27, w26
    b.lt 8f
    add w9, w9, #1
    add w10, w10, #1
    mul w23, w9, w10
    mov w22, #0
2:  mov w19, w24
3:  mov x0, x21
    mov w1, #PH_NOLEAVES
    mov w2, w19
    mov w3, w26
    bl _dc_heightat
    add w22, w22, w0
    add w19, w19, #1
    cmp w19, w25
    b.le 3b
    add w26, w26, #1
    cmp w26, w27
    b.le 2b
    sdiv w0, w22, w23
    mov w1, w28
    ldp x19, x9, [x29, #16]
    ldr x23, [x29, #48]
    bl settle
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; settle(w0 height, w1 offset): moves the box there. Leaf but for frame.
settle:
    str w0, [x20, #PS_HPOS]
    ldr w9, [x20, #PI_BOX+4]
    ldr w10, [x20, #PI_BOX+16]
    add w0, w0, w1
    sub w10, w10, w9
    add w10, w10, w0
    str w0, [x20, #PI_BOX+4]
    str w10, [x20, #PI_BOX+16]
    b frame
; lowest(w1 offset): the same onto the lowest ground under all of it (lowest_ground)
lowest:
    ldr w9, [x20, #PS_HPOS]
    tbnz w9, #31, 1f
    ret
1:  ENTER
    mov w28, w1
    ldr w22, [x21, #DW_TOPY]
    ldr w24, [x20, #PI_BOX]
    ldr w25, [x20, #PI_BOX+12]
    ldr w26, [x20, #PI_BOX+8]
    ldr w27, [x20, #PI_BOX+20]
2:  mov w23, w24
3:  mov x0, x21
    mov w1, #PH_NOLEAVES
    mov w2, w23
    mov w3, w26
    bl _dc_heightat
    cmp w0, w22
    csel w22, w0, w22, lt
    add w23, w23, #1
    cmp w23, w25
    b.le 3b
    add w26, w26, #1
    cmp w26, w27
    b.le 2b
    ldr x23, [x29, #48]
    mov w0, w22
    mov w1, w28
    bl settle
    LEAVE

pl_hut:
    ENTER
    mov w1, #0
    bl average
    cbz w0, 9f
    BOX 1,1,1, 5,1,7, splanks, splanks
    BOX 1,4,2, 5,4,7, splanks, splanks
    BOX 2,1,0, 4,1,0, splanks, splanks
    BOX 2,2,2, 3,3,2, splanks, splanks
    BOX 1,2,3, 1,3,6, splanks, splanks
    BOX 5,2,3, 5,3,6, splanks, splanks
    BOX 2,2,7, 4,3,7, splanks, splanks
    BOX 1,0,2, 1,3,2, olog, olog
    BOX 5,0,2, 5,3,2, olog, olog
    BOX 1,0,7, 1,3,7, olog, olog
    BOX 5,0,7, 5,3,7, olog, olog
    PUT ofence, 2,3,2
    PUT ofence, 3,3,7
    PUT air, 1,3,4
    PUT air, 5,3,4
    PUT air, 5,3,5
    PUT mushpot, 1,3,5
    PUT craft, 3,2,6
    PUT cauldron, 4,2,6
    PUT ofence, 1,2,1
    PUT ofence, 5,2,1
    BOX 0,4,1, 6,4,1, sstn, sstn
    BOX 0,4,2, 0,4,7, sste, sste
    BOX 6,4,2, 6,4,7, sstw, sstw
    BOX 0,4,8, 6,4,8, ssts, ssts
    PUT sstnr, 0,4,1
    PUT sstnl, 6,4,1
    PUT sstsl, 0,4,8
    PUT sstsr, 6,4,8
    COL olog, 1,-1,2
    COL olog, 5,-1,2
    COL olog, 1,-1,7
    COL olog, 5,-1,7
    mov w1, #2
    mov w2, #2
    mov w3, #5
    INCHUNK 9f
    bl wpos
    mov w24, w1
    mov w25, w2
    mov w26, w3
    CSTR x4, "minecraft:witch"
    mov w5, #3
    bl mob
    mov w1, w24
    mov w2, w25
    mov w3, w26
    CSTR x4, "minecraft:cat"
    mov w5, #3
    bl mob
    mov w9, #1
    strb w9, [x20, #PS_A]
9:  LEAVE

; ---------------------------------------------------------------- igloo (simple.rs)

.section __TEXT,__const
iglnames: .asciz "minecraft:igloo/top"
    .asciz "minecraft:igloo/middle"
    .asciz "minecraft:igloo/bottom"
iglofs: .byte 0,0,0,0, 2,-3,4,0, 0,-3,-2,0
    .p2align 2
iglpiv: .long 3 | 5 << 16, 1 | 1 << 16, 3 | 7 << 16
.text
; igloo(w0 part, w1 depth) -> x0 PI*. w24, w25 = corner, w27 = rotation
igloo:
    ENTER
    mov w20, w0
    mov w21, w1
    ADR x9, iglofs
    add x9, x9, x20, lsl #2
    ldrsb w2, [x9]
    ldrsb w3, [x9, #1]
    ldrsb w4, [x9, #2]
    add w2, w2, w24
    add w3, w3, #90
    sub w3, w3, w21
    add w4, w4, w25
    ADR x9, iglpiv
    ldr w7, [x9, x20, lsl #2]
    ADR x0, iglnames
    mov w1, w20
    bl nth
    mov w1, #PK_IGLOO
    mov w5, w27
    mov w6, #0
    bl tpiece
    cbz x0, 9f
    strb w20, [x0, #PD_A]
9:  LEAVE

pl_igloo:
    ENTER 32
    ldrb w24, [x20, #PD_A]
    ADR x9, iglofs
    add x9, x9, x24, lsl #2
    ldrsb w10, [x9]
    ldrsb w11, [x9, #2]
    mov w12, #3
    sub w10, w12, w10
    neg w11, w11
    stp w10, wzr, [sp]
    str w11, [sp, #8]
    add x0, sp, #16
    mov x1, sp
    add x2, x20, #PD_PIVOT
    ldrb w3, [x20, #PI_ROT]
    mov w4, #0
    bl _tpl_turn
    ldr w2, [sp, #16]
    ldr w3, [sp, #24]
    ldr w9, [x20, #PI_POS]
    ldr w10, [x20, #PI_POS+8]
    add w2, w2, w9
    add w3, w3, w10
    mov x0, x21
    mov w1, #PH_SURFACE_WG
    bl _dc_heightat
    ldr w25, [x20, #PI_POS+4]
    add w25, w25, w0
    sub w25, w25, #91
    str w25, [x20, #PD_Y]
    mov w9, #1
    strb w9, [x20, #PD_OK]
    ldr w1, [x20, #PI_POS]
    mov w2, w25
    ldr w3, [x20, #PI_POS+8]
    mov w4, #0
    bl tpset
    mov w0, #OP_IGNORE
    mov w1, #1
    mov w2, #0
    bl op
    bl tpgo
    cbz w0, 1f
    ADR x3, iglmark
    bl tpmarks
1:  cbnz w24, 9f
    mov w9, #3
    stp w9, wzr, [sp]
    mov w9, #5
    str w9, [sp, #8]
    add x0, sp, #16
    mov x1, sp
    add x2, x20, #PD_PIVOT
    ldrb w3, [x20, #PI_ROT]
    mov w4, #0
    bl _tpl_turn
    ldr w26, [sp, #16]
    ldr w28, [sp, #24]
    ldr w9, [x20, #PI_POS]
    ldr w10, [x20, #PI_POS+8]
    add w26, w26, w9
    add w28, w28, w10
    mov x0, x21
    mov w1, w26
    sub w2, w25, #1
    mov w3, w28
    bl _dc_get
    SFLAGS 9, 0, x21
    tbnz w9, #0, 9f
    IS 0, ladder
    b.eq 9f
    mov x0, x21
    mov w1, w26
    mov w2, w25
    mov w3, w28
    PST 4, snowb
    mov w5, #UPD_ALL
    bl _sg_set
9:  LEAVE
iglmark:
    MARK
    ISMARK "chest"
    b.ne 9f
    mov x0, x21
    mov w1, w24
    mov w2, w25
    mov w3, w26
    PST 4, air
    mov w5, #UPD_ALL
    bl _sg_set
    mov x0, x21
    mov w1, w24
    sub w2, w25, #1
    mov w3, w26
    bl _dc_get
    IS 0, chest
    b.ne 9f
    mov w1, w24
    sub w2, w25, #1
    mov w3, w26
    CSTR x4, "minecraft:chest"
    mov w5, #LT_igloo
    bl loot
9:  LEAVE

; ---------------------------------------------------------------- shipwreck (simple.rs)

.section __TEXT,__const
beached:
    .irp n, with_mast,sideways_full,sideways_fronthalf,sideways_backhalf,rightsideup_full,rightsideup_fronthalf,rightsideup_backhalf,with_mast_degraded,rightsideup_full_degraded,rightsideup_fronthalf_degraded,rightsideup_backhalf_degraded
    .asciz "minecraft:shipwreck/\n"
    .endr
wrecks:
    .irp n, with_mast,upsidedown_full,upsidedown_fronthalf,upsidedown_backhalf,sideways_full,sideways_fronthalf,sideways_backhalf,rightsideup_full,rightsideup_fronthalf,rightsideup_backhalf,with_mast_degraded,upsidedown_full_degraded,upsidedown_fronthalf_degraded,upsidedown_backhalf_degraded,sideways_full_degraded,sideways_fronthalf_degraded,sideways_backhalf_degraded,rightsideup_full_degraded,rightsideup_fronthalf_degraded,rightsideup_backhalf_degraded
    .asciz "minecraft:shipwreck/\n"
    .endr
.text

pl_wreck:
    ENTER 32
    ldrb w9, [x20, #PD_OK]
    cbnz w9, Lwr_y
    bl tplof
    ldrh w24, [x1, #TPL_SIZE]
    ldrh w25, [x1, #TPL_SIZE+2]
    ldrh w26, [x1, #TPL_SIZE+4]
    ldr w10, [x20, #PI_POS+4]
    cmp w24, w25
    csel w9, w24, w25, gt
    cmp w9, #32
    b.gt Lwr_at                     ; never: those are measured at the start
    ldrb w9, [x20, #PD_A]
    mov w10, #PH_FLOOR_WG
    cmp w9, #0
    csel w27, w10, wzr, eq          ; PH_SURFACE_WG is 0
    ldr w28, [x21, #DW_TOPY]        ; lowest
    str wzr, [sp]                   ; sum
    mul w9, w24, w26
    str w9, [sp, #4]
    cbz w9, Lwr_flat
    str wzr, [sp, #8]
1:  str wzr, [sp, #12]
2:  mov x0, x21
    mov w1, w27
    ldr w2, [x20, #PI_POS]
    ldr w3, [x20, #PI_POS+8]
    ldp w9, w10, [sp, #8]
    add w2, w2, w9
    add w3, w3, w10
    bl _dc_heightat
    ldr w9, [sp]
    add w9, w9, w0
    str w9, [sp]
    cmp w0, w28
    csel w28, w0, w28, lt
    ldr w9, [sp, #12]
    add w9, w9, #1
    str w9, [sp, #12]
    cmp w9, w26
    b.lo 2b
    ldr w9, [sp, #8]
    add w9, w9, #1
    str w9, [sp, #8]
    cmp w9, w24
    b.lo 1b
    ldp w9, w10, [sp]
    sdiv w10, w9, w10
    b 3f
Lwr_flat:
    mov x0, x21
    mov w1, w27
    ldr w2, [x20, #PI_POS]
    ldr w3, [x20, #PI_POS+8]
    bl _dc_heightat
    mov w10, w0
3:  ldrb w9, [x20, #PD_A]
    cbz w9, 4f
    sub w28, w28, w25, lsr #1
    RINT 3
    sub w10, w28, w0
4:  str w10, [x20, #PD_Y]
    mov w9, #1
    strb w9, [x20, #PD_OK]
Lwr_y:
    ldr w10, [x20, #PD_Y]
Lwr_at:
    mov w2, w10
    ldr w1, [x20, #PI_POS]
    ldr w3, [x20, #PI_POS+8]
    mov w4, #TPF_WET
    bl tpset
    mov w0, #OP_IGNORE
    mov w1, #3
    mov w2, #0
    bl op
    bl tpgo
    cbz w0, 9f
    ADR x3, wreckmark
    bl tpmarks
9:  LEAVE
wreckmark:
    MARK
    ISMARK "map_chest"
    mov w9, #LT_wmap
    b.eq 1f
    ISMARK "treasure_chest"
    mov w9, #LT_wtreasure
    b.eq 1f
    ISMARK "supply_chest"
    mov w9, #LT_wsupply
    b.ne 9f
1:  mov w28, w9
    sub w25, w25, #1
    mov x0, x21
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _dc_get
    ldr w9, [x22, #TH_FLAGS]
    add x9, x22, x9
    ldrb w9, [x9, x0]
    tbz w9, #1, 9f                  ; TF_LOOT
    BLOCKOF 9, 0
    ADR x10, sp_bk
    ldr x10, [x10]
    lsl x9, x9, #6                  ; BK_SIZE
    ldr w0, [x10, x9]               ; BK_NAME
    bl _pack_str
    mov x4, x0
    mov w1, w24
    mov w2, w25
    mov w3, w26
    mov w5, w28
    bl loot
9:  LEAVE

; ---------------------------------------------------------------- ocean ruins (ocean_ruin.rs)

.section __TEXT,__const
ruinnames:                          ; warm 0, big warm 8, brick 12, cracked 20, mossy 28, big brick 36, cracked 40, mossy 44
    .irp n, warm_1,warm_2,warm_3,warm_4,warm_5,warm_6,warm_7,warm_8,big_warm_4,big_warm_5,big_warm_6,big_warm_7
    .asciz "minecraft:underwater_ruin/\n"
    .endr
    .irp n, brick,cracked,mossy
    .irp m, 1,2,3,4,5,6,7,8
    .asciz "minecraft:underwater_ruin/\n\()_\m"
    .endr
    .endr
    .irp n, big_brick,big_cracked,big_mossy
    .irp m, 1,2,3,8
    .asciz "minecraft:underwater_ruin/\n\()_\m"
    .endr
    .endr
ruinplaces:                         ; x from the corner, least and span of the draw, the same for z
    .byte -16,1,8,  16,1,7
    .byte -16,1,8,  0,1,7
    .byte -16,1,8, -16,4,5
    .byte 0,1,7,    16,1,7
    .byte 0,1,7,   -16,4,3
    .byte 16,1,7,   16,3,6
    .byte 16,1,7,   0,1,7
    .byte 16,1,7,  -16,4,5
.text
.set FI_09, 0x3f666666      ; 0.9, 0.8, 0.7, 0.5
.set FI_08, 0x3f4ccccd
.set FI_07, 0x3f333333
.set FI_05, 0x3f000000

; ruin(w1 x, w2 z, w3 rotation, w4 1 large, w5 integrity) -> w0 1 (add_piece)
ruin:
    ENTER 16
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    ldr x9, [x19, #SW_SD]
    ldrb w25, [x9, #SD_FLAGS]
    add x0, x19, #SW_LR
    mov w1, #8
    lsr w1, w1, w23                 ; 8 small ones, 4 large
    bl _lr_bound
    cbz w25, 1f
    add w9, w0, #8
    cmp w23, #0
    csel w0, w0, w9, eq
    mov w1, w24
    bl ruin1
    LEAVE
1:  add w26, w0, #12
    add w9, w0, #36
    cmp w23, #0
    csel w26, w26, w9, eq
    mov w27, #8
    lsr w27, w27, w23
    mov w0, w26
    mov w1, w24
    bl ruin1
    cbz w0, 9f
    add w0, w26, w27
    MOV32 w1, FI_07
    bl ruin1
    cbz w0, 9f
    add w0, w26, w27, lsl #1
    MOV32 w1, FI_05
    bl ruin1
9:  LEAVE
ruin1:                              ; w0 name, w1 integrity
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    mov w1, w0
    ADR x0, ruinnames
    bl nth
    mov w1, #PK_RUIN
    mov w2, w20
    mov w3, #90
    mov w4, w21
    mov w5, w22
    mov w6, #0
    mov w7, #0
    bl tpiece
    cbz x0, 1f
    ldr w9, [sp, #16]
    str w9, [x0, #PD_F]
    orr w9, w25, w23, lsl #1
    strb w9, [x0, #PD_A]
    mov w0, #1
1:  ldp x29, x30, [sp], #32
    ret

; ruins(w1 x, w2 z, w3 rotation) -> w0 1
ruins:
    ENTER 128
    mov w20, w1
    mov w21, w2
    mov w22, w3
    ldr x28, [x19, #SW_SD]
    LFLOAT
    ldr s1, [x28, #SD_EXTRA]
    fcmp s0, s1
    cset w23, ls
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w4, w23
    MOV32 w5, FI_08
    MOV32 w9, FI_09
    cmp w23, #0
    csel w5, w5, w9, eq
    bl ruin
    cbz w0, 9f
    cbz w23, 8f
    LFLOAT
    ldr s1, [x28, #SD_EXTRA+4]
    fcmp s0, s1
    b.hi 8f
    ; a cluster: [sp] corner, [sp, 16] parent box x, z, x, z, [sp, 32] places
    mov w9, #15
    stp w9, wzr, [sp]
    str w9, [sp, #8]
    mov x0, sp
    mov x1, sp
    mov x2, #0
    mov w3, w22
    mov w4, #0
    bl _tpl_turn
    ldr w9, [sp]
    ldr w10, [sp, #8]
    add w9, w9, w20
    add w10, w10, w21
    cmp w9, w20
    csel w11, w9, w20, lt
    csel w13, w9, w20, gt
    cmp w10, w21
    csel w12, w10, w21, lt
    csel w14, w10, w21, gt
    stp w11, w12, [sp, #16]
    stp w13, w14, [sp, #24]
    mov w24, #0
    ADR x25, ruinplaces
    add x26, sp, #32
1:  mov w27, #2                     ; x, then z
2:  ldrb w1, [x25, #2]
    add x0, x19, #SW_LR
    bl _lr_bound
    ldrsb w9, [x25], #1
    ldrb w10, [x25], #2
    add w9, w9, w10
    add w0, w0, w9
    str w0, [x26], #4
    subs w27, w27, #1
    b.ne 2b
    ldp w9, w10, [sp, #16]
    ldp w11, w12, [x26, #-8]
    add w11, w11, w9
    add w12, w12, w10
    stp w11, w12, [x26, #-8]
    add w24, w24, #1
    cmp w24, #8
    b.ne 1b
    LINT 5
    add w25, w0, #4                 ; ruins
    mov w24, #8                     ; places left
3:  cbz w25, 8f
    sub w25, w25, #1
    cbz w24, 3b
    add x0, x19, #SW_LR
    mov w1, w24
    bl _lr_bound
    add x9, sp, #32
    add x9, x9, x0, lsl #3
    ldp w26, w27, [x9]
    sub w24, w24, #1
4:  cmp w0, w24                     ; the others move up
    b.hs 5f
    ldr x10, [x9, #8]
    str x10, [x9], #8
    add w0, w0, #1
    b 4b
5:  LINT 4
    mov w28, w0
    mov w9, #5
    stp w9, wzr, [sp]
    mov w9, #6
    str w9, [sp, #8]
    mov x0, sp
    mov x1, sp
    mov x2, #0
    mov w3, w28
    mov w4, #0
    bl _tpl_turn
    ldr w9, [sp]
    ldr w10, [sp, #8]
    add w9, w9, w26
    add w10, w10, w27
    cmp w9, w26
    csel w11, w9, w26, lt
    csel w13, w9, w26, gt
    cmp w10, w27
    csel w12, w10, w27, lt
    csel w14, w10, w27, gt
    ldp w1, w2, [sp, #16]
    ldp w3, w4, [sp, #24]
    cmp w13, w1
    b.lt 6f
    cmp w11, w3
    b.gt 6f
    cmp w14, w2
    b.lt 6f
    cmp w12, w4
    b.le 3b
6:  mov w1, w26
    mov w2, w27
    mov w3, w28
    mov w4, #0
    MOV32 w5, FI_08
    bl ruin
    cbz w0, 9f
    b 3b
8:  mov w0, #1
9:  LEAVE

pl_ruin:
    ENTER 64
    bl tplof
    ldrh w9, [x1, #TPL_SIZE]
    ldrh w10, [x1, #TPL_SIZE+4]
    sub w9, w9, #1
    sub w10, w10, #1
    stp w9, wzr, [sp]
    str w10, [sp, #8]
    mov x0, sp
    mov x1, sp
    mov x2, #0
    ldrb w3, [x20, #PI_ROT]
    mov w4, #0
    bl _tpl_turn
    ldr w24, [x20, #PI_POS]
    ldr w25, [x20, #PI_POS+8]
    mov x0, x21
    mov w1, #PH_FLOOR_WG
    mov w2, w24
    mov w3, w25
    bl _dc_heightat
    mov w26, w0                     ; y
    ldr w9, [sp]                    ; the other corner
    ldr w10, [sp, #8]
    add w9, w9, w24
    add w10, w10, w25
    subs w11, w24, w9
    cneg w11, w11, lt
    str w11, [sp, #16]              ; width
    cmp w9, w24
    csel w11, w9, w24, lt
    csel w13, w9, w24, gt
    cmp w10, w25
    csel w12, w10, w25, lt
    csel w14, w10, w25, gt
    stp w11, w12, [sp, #20]
    stp w13, w14, [sp, #28]
    mov w27, #512                   ; lowest
    str wzr, [sp, #36]              ; area
1:  ldr w9, [sp, #24]
    str w9, [sp, #40]
2:  sub w28, w26, #1                ; floor
3:  mov x0, x21
    ldr w1, [sp, #20]
    mov w2, w28
    ldr w3, [sp, #40]
    bl _dc_get
    SFLAGS 9, 0, x21
    TSTF 9, SFL_AIR | SFL_WATER
    b.ne 4f
    BLOCKOF 1, 0
    ADR x9, sp_ice
    ldr w0, [x9]
    bl _tag_has
    cbz w0, 5f
4:  ldr w9, [x21, #DW_MINY]
    add w9, w9, #1
    cmp w28, w9
    b.le 5f
    sub w28, w28, #1
    b 3b
5:  cmp w28, w27
    csel w27, w28, w27, lt
    sub w9, w26, #3                 ; top_y - 2
    cmp w28, w9
    b.ge 6f
    ldr w9, [sp, #36]
    add w9, w9, #1
    str w9, [sp, #36]
6:  ldr w9, [sp, #40]
    add w9, w9, #1
    str w9, [sp, #40]
    ldr w10, [sp, #32]
    cmp w9, w10
    b.le 2b
    ldp w9, w10, [sp, #20]
    ldr w10, [sp, #28]
    add w9, w9, #1
    str w9, [sp, #20]
    cmp w9, w10
    b.le 1b
    sub w9, w26, #1
    sub w9, w9, w27
    cmp w9, #2
    b.le 7f
    ldr w9, [sp, #36]
    ldr w10, [sp, #16]
    sub w10, w10, #2
    cmp w9, w10
    b.le 7f
    add w26, w27, #1
7:  str w26, [x20, #PD_Y]
    mov w9, #1
    strb w9, [x20, #PD_OK]
    mov w1, w24
    mov w2, w26
    mov w3, w25
    mov w4, #TPF_WET | TPF_WHOLE
    bl tpset
    mov w0, #OP_ROT
    mov w1, #0
    ldr w2, [x20, #PD_F]
    bl op
    mov w0, #OP_IGNORE
    mov w1, #3
    mov w2, #0
    bl op
    ldrb w9, [x20, #PD_A]
    tbz w9, #0, 1f
    CSTR x0, "horizon:ocean_ruin/warm"
    b 2f
1:  CSTR x0, "horizon:ocean_ruin/cold"
2:  bl _tpl_list
    cbz x0, Lmissing
    mov w1, #0
    bl opof
    bl tpgo
    cbz w0, 9f
    ADR x3, ruinmark
    bl tpmarks
9:  LEAVE
Lmissing:
    CSTR x0, "structures: the pack lacks a processor list of horizon:, build it again"
    b _rt_panic
ruinmark:
    MARK
    ISMARK "chest"
    b.ne 2f
    mov x0, x21
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _dc_get
    SFLAGS 9, 0, x21
    PST 4, chest
    tbz w9, #8, 1f                  ; SFL_WATER
    PST 4, wetchest
1:  mov x0, x21
    mov w5, #UPD_CLIENTS
    bl _sg_set
    ldrb w9, [x20, #PD_A]
    mov w5, #LT_ruinsmall
    mov w10, #LT_ruinbig
    tst w9, #2
    csel w5, w5, w10, eq
    mov w1, w24
    mov w2, w25
    mov w3, w26
    CSTR x4, "minecraft:chest"
    bl loot
    LEAVE
2:  ISMARK "drowned"
    b.ne 9f
    mov w1, w24
    mov w2, w25
    mov w3, w26
    CSTR x4, "minecraft:drowned"
    mov w5, #3
    bl mob
    ldr x9, [x21, #DW_WG]
    ldr w9, [x9, #WG_SEA]
    PST 4, water
    PST 10, air
    cmp w25, w9
    csel w4, w10, w4, gt
    mov x0, x21
    mov w1, w24
    mov w2, w25
    mov w3, w26
    mov w5, #UPD_CLIENTS
    bl _sg_set
9:  LEAVE

; ---------------------------------------------------------------- mineshafts (mineshaft.rs)

.set PM_BITS, PI_D          ; u8 1 rails, 2 spiders, 4 their spawner is set, 8 two floors, 16 mesa
.set PM_DIR, PI_D + 1       ; u8 crossing: the direction it was entered in
.set PM_NIN, PI_D + 2       ; u16 room: entrances
.set PM_SECT, PI_D + 4      ; i32 corridor: sections of five
.set PM_IN, PI_D + 8        ; u16[12] room: number of the piece behind the entrance << 2 | side (north, south, west, east)

; msbox(x0 i32 out[6], w1 x, w2 y, w3 z, w4 direction, w5 length - 1, w6 y from, w7 y to, w8 least and greatest
; offset across, as bytes): a piece in front of a point. Leaf.
msbox:
    sxtb w9, w8
    sbfx w10, w8, #8, #8
    add w6, w6, w2
    add w7, w7, w2
    cmp w4, #4
    b.hs 1f
    add w11, w1, w9                 ; north or south
    add w12, w1, w10
    cmp w4, #3
    csel w13, wzr, w5, eq
    csel w14, w5, wzr, eq
    sub w13, w3, w13
    add w14, w3, w14
    b 2f
1:  add w13, w3, w9
    add w14, w3, w10
    cmp w4, #5
    csel w11, wzr, w5, eq
    csel w12, w5, wzr, eq
    sub w11, w1, w11
    add w12, w1, w12
2:  stp w11, w6, [x0]
    stp w13, w12, [x0, #8]
    stp w7, w14, [x0, #16]
    ret

; hits(x0 i32 box[6]) -> x0 the first piece that touches it, or 0. Leaf.
hits:
    ldp w1, w2, [x0]
    ldp w3, w4, [x0, #8]
    ldp w5, w6, [x0, #16]
    ldr x0, [x19, #SW_PC]
    ldr w7, [x19, #SW_NPC]
1:  cbz w7, 3f
    ldp w9, w10, [x0, #PI_BOX]
    ldp w11, w12, [x0, #PI_BOX+8]
    ldp w13, w14, [x0, #PI_BOX+16]
    cmp w12, w1
    ccmp w9, w4, #0, ge
    ccmp w14, w3, #8, le
    b.lt 2f
    cmp w11, w6
    b.gt 2f
    cmp w13, w2
    b.lt 2f
    cmp w10, w5
    b.gt 2f
    ret
2:  add x0, x0, #PI_BYTES
    sub w7, w7, #1
    b 1b
3:  mov x0, #0
    ret

; msadd(w1 x, w2 y, w3 z, w4 direction, w5 depth) -> w0 number of the piece or -1: adds one and all behind it
msadd:
    ENTER 48
    mov w21, w1
    mov w22, w2
    mov w23, w3
    mov w24, w4
    add w25, w5, #1
    cmp w5, #8
    b.gt Lma_no
    ldr x9, [x19, #SW_PC]
    ldr w10, [x9, #PI_BOX]
    ldr w11, [x9, #PI_BOX+8]
    subs w10, w21, w10
    cneg w10, w10, lt
    subs w11, w23, w11
    cneg w11, w11, lt
    cmp w10, w11
    csel w10, w10, w11, gt
    cmp w10, #80
    b.gt Lma_no
    mov w28, #0                     ; PM_BITS
    mov w27, #0                     ; sections
    LINT 100
    cmp w0, #80
    b.hs Lma_cross
    cmp w0, #70
    b.hs Lma_stairs
    LINT 3
    add w27, w0, #2
1:  add w5, w27, w27, lsl #2
    sub w5, w5, #1
    mov w6, #0
    mov w7, #2
    mov w8, #0x200
    bl Lma_box
    cbz x0, 2f
    subs w27, w27, #1
    b.ne 1b
Lma_no:
    mov w0, #-1
    LEAVE
2:  LINT 3
    mov w28, #1
    cbz w0, 3f
    LINT 23
    cmp w0, #0
    mov w9, #2
    csel w28, w9, wzr, eq
3:  mov w26, #PK_CORRIDOR
    b Lma_new
Lma_cross:
    LINT 4
    mov w7, #2
    cbnz w0, 4f
    mov w7, #6
    mov w28, #8
4:  mov w5, #4
    mov w6, #0
    mov w8, #0x3ff
    bl Lma_box
    cbnz x0, Lma_no
    mov w26, #PK_CROSSING
    b Lma_new
Lma_stairs:
    mov w5, #8
    mov w6, #-5
    mov w7, #2
    mov w8, #0x200
    bl Lma_box
    cbnz x0, Lma_no
    mov w26, #PK_STAIRS
Lma_new:
    ldr w20, [x19, #SW_NPC]
    mov x0, x19
    bl _sg_piece
    ldr x9, [x19, #SW_PC]
    ldrb w9, [x9, #PM_BITS]
    and w9, w9, #16                 ; as the first one
    orr w28, w28, w9
    ldr q0, [sp]
    ldr d1, [sp, #16]
    str q0, [x0, #PI_BOX]
    str d1, [x0, #PI_BOX+16]
    strb w26, [x0, #PI_KIND]
    strb w28, [x0, #PM_BITS]
    strb w24, [x0, #PM_DIR]
    str w27, [x0, #PM_SECT]
    str w25, [x0, #PI_DEPTH]
    cmp w26, #PK_CROSSING
    b.eq 5f
    strb w24, [x0, #PI_ORI]
5:  mov w0, w20
    bl mschildren
    mov w0, w20
    LEAVE
Lma_box:                            ; -> x0 what is in its way
    mov x26, x30
    mov x0, sp
    mov w1, w21
    mov w2, w22
    mov w3, w23
    mov w4, w24
    bl msbox
    mov x0, sp
    mov x30, x26
    b hits

; mschildren(w0 number of a piece): add_children
.macro MSADD x, y, z, dir, depth
    mov w1, \x
    mov w2, \y
    mov w3, \z
    mov w4, #\dir
    mov w5, \depth
    bl msadd
.endm
mschildren:
    ENTER 48
    str w0, [sp, #32]
    ldr x9, [x19, #SW_PC]
    add x9, x9, x0, lsl #7
    ldp w21, w22, [x9, #PI_BOX]     ; x0, y0, z0, x1, y1, z1
    ldp w23, w24, [x9, #PI_BOX+8]
    ldp w25, w26, [x9, #PI_BOX+16]
    ldr w27, [x9, #PI_DEPTH]
    ldrb w28, [x9, #PI_ORI]
    ldrb w10, [x9, #PI_KIND]
    cmp w10, #PK_CORRIDOR
    b.eq Lmc_corridor
    cmp w10, #PK_CROSSING
    b.eq Lmc_crossing
    cmp w10, #PK_STAIRS
    b.eq Lmc_stairs
    ; the room: openings on all four sides
    sub w25, w25, w22
    sub w25, w25, #3
    cmp w25, #1
    csinc w25, w25, wzr, gt         ; height to draw from
    mov w20, #0                     ; side
Lmc_side:
    sub w9, w24, w21
    sub w10, w26, w23
    cmp w20, #2
    csel w28, w9, w10, lo
    add w28, w28, #1                ; its length
    str wzr, [sp]
Lmc_open:
    ldr w9, [sp]
    cmp w9, w28
    b.ge Lmc_nextside
    add x0, x19, #SW_LR
    mov w1, w28
    bl _lr_bound
    ldr w9, [sp]
    add w9, w9, w0
    str w9, [sp]
    add w9, w9, #3
    cmp w9, w28
    b.gt Lmc_nextside
    add x0, x19, #SW_LR
    mov w1, w25
    bl _lr_bound
    add w2, w0, w22
    add w2, w2, #1
    ldr w9, [sp]
    add w4, w20, #2
    mov w5, w27
    cmp w20, #2
    b.hs 1f
    add w1, w21, w9
    sub w3, w23, #1
    add w10, w26, #1
    cmp w20, #0
    csel w3, w3, w10, eq
    b 2f
1:  add w3, w23, w9
    sub w1, w21, #1
    add w10, w24, #1
    cmp w20, #2
    csel w1, w1, w10, eq
2:  bl msadd
    tbnz w0, #31, 3f
    ldr x9, [x19, #SW_PC]           ; the room is the first piece
    ldrh w10, [x9, #PM_NIN]
    add w11, w10, #1
    strh w11, [x9, #PM_NIN]
    add x9, x9, #PM_IN
    orr w0, w20, w0, lsl #2
    strh w0, [x9, x10, lsl #1]
3:  ldr w9, [sp]
    add w9, w9, #4
    str w9, [sp]
    b Lmc_open
Lmc_nextside:
    add w20, w20, #1
    cmp w20, #4
    b.ne Lmc_side
    LEAVE

Lmc_corridor:
    LINT 4
    mov w20, w0
    LINT 3
    sub w2, w22, #1
    add w2, w2, w0
    mov w5, w27
    cmp w28, #4
    b.hs 3f
    cmp w28, #3
    b.eq 1f
    ; north: on, west, east
    mov w4, w28
    mov w1, w21
    sub w3, w23, #1
    cmp w20, #2
    b.lo 5f
    mov w3, w23
    b 2f
1:  mov w4, w28
    mov w1, w21
    add w3, w26, #1
    cmp w20, #2
    b.lo 5f
    sub w3, w26, #3
2:  sub w1, w21, #1
    mov w4, #4
    cmp w20, #2
    b.eq 5f
    add w1, w24, #1
    mov w4, #5
    b 5f
3:  mov w4, w28
    mov w3, w23
    sub w1, w21, #1
    add w10, w24, #1
    cmp w28, #4
    csel w1, w1, w10, eq
    cmp w20, #2
    b.lo 5f
    mov w1, w21
    sub w10, w24, #3
    cmp w28, #4
    csel w1, w1, w10, eq
    sub w3, w23, #1
    mov w4, #2
    cmp w20, #2
    b.eq 5f
    add w3, w26, #1
    mov w4, #3
5:  bl msadd
    cmp w27, #8
    b.ge 99f
    add w27, w27, #1
    cmp w28, #4
    b.lo Lmc_along_z
    add w20, w21, #3
6:  add w9, w20, #3
    cmp w9, w24
    b.gt 99f
    LINT 5
    cbz w0, 7f
    cmp w0, #1
    b.ne 8f
    add w3, w26, #1
    MSADD w20, w22, w3, 3, w27
    b 8f
7:  sub w3, w23, #1
    MSADD w20, w22, w3, 2, w27
8:  add w20, w20, #5
    b 6b
Lmc_along_z:
    add w20, w23, #3
6:  add w9, w20, #3
    cmp w9, w26
    b.gt 99f
    LINT 5
    cbz w0, 7f
    cmp w0, #1
    b.ne 8f
    add w1, w24, #1
    MSADD w1, w22, w20, 5, w27
    b 8f
7:  sub w1, w21, #1
    MSADD w1, w22, w20, 4, w27
8:  add w20, w20, #5
    b 6b

Lmc_crossing:
    ldrb w28, [x9, #PM_BITS]
    ldrb w20, [x9, #PM_DIR]
    ; where one came from is left out: south in, no way north
    mov w25, w22
    cmp w20, #3
    b.eq 1f
    bl Lmc_n
1:  cmp w20, #4
    b.eq 2f
    cmp w20, #5
    b.eq 2f
    ; north and south: west and east. A crossing entered to the south goes on south first
    cmp w20, #3
    b.ne 3f
    bl Lmc_s
3:  bl Lmc_w
    bl Lmc_e
    b 5f
2:  bl Lmc_s
    cmp w20, #4
    b.ne 4f
    bl Lmc_w
    b 5f
4:  bl Lmc_e
5:  tbz w28, #3, 99f
    add w25, w22, #4
    add x0, x19, #SW_LR
    bl _lr_bool
    cbz w0, 6f
    bl Lmc_n
6:  add x0, x19, #SW_LR
    bl _lr_bool
    cbz w0, 6f
    bl Lmc_w
6:  add x0, x19, #SW_LR
    bl _lr_bool
    cbz w0, 6f
    bl Lmc_e
6:  add x0, x19, #SW_LR
    bl _lr_bool
    cbz w0, 99f
    bl Lmc_s
99: LEAVE
Lmc_n:
    add w1, w21, #1
    sub w3, w23, #1
    mov w4, #2
    b Lmc_go
Lmc_s:
    add w1, w21, #1
    add w3, w26, #1
    mov w4, #3
    b Lmc_go
Lmc_w:
    sub w1, w21, #1
    add w3, w23, #1
    mov w4, #4
    b Lmc_go
Lmc_e:
    add w1, w24, #1
    add w3, w23, #1
    mov w4, #5
Lmc_go:
    mov w2, w25
    mov w5, w27
    b msadd

Lmc_stairs:
    mov w1, w21
    mov w2, w22
    mov w3, w23
    mov w4, w28
    mov w5, w27
    cmp w28, #3
    b.hi 1f
    sub w3, w23, #1
    add w9, w26, #1
    csel w3, w9, w3, eq
    b 2f
1:  sub w1, w21, #1
    add w9, w24, #1
    cmp w28, #5
    csel w1, w9, w1, eq
2:  bl msadd
    LEAVE

; shaft() -> w1, w2, w3 position of the start. w24, w25 = corner
shaft:
    ENTER 16
    ldr x28, [x19, #SW_SD]
    ldrb w23, [x28, #SD_FLAGS]
    add x0, x19, #SW_LR
    bl _lr_double
    mov x0, x19
    bl _sg_piece
    mov x20, x0
    add w9, w24, #2
    mov w10, #50
    add w11, w25, #2
    stp w9, w10, [x20, #PI_BOX]
    str w11, [x20, #PI_BOX+8]
    mov w9, #PK_ROOM
    strb w9, [x20, #PI_KIND]
    lsl w9, w23, #4
    strb w9, [x20, #PM_BITS]
    LINT 6
    add w9, w24, #9
    add w9, w9, w0
    str w9, [x20, #PI_BOX+12]
    LINT 6
    add w9, w0, #54
    str w9, [x20, #PI_BOX+16]
    LINT 6
    add w9, w25, #9
    add w9, w9, w0
    str w9, [x20, #PI_BOX+20]
    mov w0, #0
    bl mschildren
    bl bounds
    ldr x9, [x19, #SW_WG]
    ldr w26, [x9, #WG_SEA]
    cbnz w23, 1f
    ; below the sea
    ldr w10, [x9, #WG_MINY]
    sub w11, w4, w1
    add w11, w11, #2
    add w21, w11, w10               ; span + lowest + 1
    mov w22, w4
    sub w12, w26, #10
    subs w1, w12, w21
    b.le 3f
    add x0, x19, #SW_LR
    bl _lr_bound
    add w21, w21, w0
    b 3f
1:  ; mesa: anywhere between the sea and the ground above its middle
    sub w9, w3, w0
    add w9, w9, #1
    add w9, w0, w9, asr #1
    sub w10, w5, w2
    add w10, w10, #1
    add w10, w2, w10, asr #1
    sub w22, w4, w1
    add w22, w22, #1
    add w22, w1, w22, asr #1
    mov x0, x19
    mov w1, w9
    mov w2, w10
    mov w3, #1
    bl _sg_height
    mov w21, w26
    cmp w0, w26
    b.le 3f
    sub w1, w0, w26
    add w1, w1, #1
    add x0, x19, #SW_LR
    bl _lr_bound
    add w21, w0, w26
3:  sub w0, w21, w22
    mov w20, w0
    bl lift
    add w1, w24, #8
    add w2, w20, #50
    mov w3, w25
    LEAVE

; bounds() -> w0-w5 the box around all pieces so far. Leaf.
bounds:
    ldr x9, [x19, #SW_PC]
    ldr w10, [x19, #SW_NPC]
    ldr q0, [x9]
    ldr q1, [x9, #16]
    mov v2.16b, v0.16b
    mov v3.16b, v1.16b
1:  ldr q4, [x9]
    ldr q5, [x9, #16]
    smin v0.4s, v0.4s, v4.4s
    smax v2.4s, v2.4s, v4.4s
    smax v3.4s, v3.4s, v5.4s
    add x9, x9, #PI_BYTES
    subs w10, w10, #1
    b.ne 1b
    umov w0, v0.s[0]
    umov w1, v0.s[1]
    umov w2, v0.s[2]
    umov w3, v2.s[3]
    umov w4, v3.s[0]
    umov w5, v3.s[1]
    ret
; lift(w0 by): moves all pieces up or down. Leaf.
lift:
    ldr x9, [x19, #SW_PC]
    ldr w10, [x19, #SW_NPC]
1:  ldr w11, [x9, #PI_BOX+4]
    ldr w12, [x9, #PI_BOX+16]
    add w11, w11, w0
    add w12, w12, w0
    str w11, [x9, #PI_BOX+4]
    str w12, [x9, #PI_BOX+16]
    add x9, x9, #PI_BYTES
    subs w10, w10, #1
    b.ne 1b
    ret

; ---- placing

; msbad() -> w0 1: a liquid touches the piece here, or the biome forbids it (invalid)
msbad:
    ENTER 32
    ldp w9, w10, [x20, #PI_BOX]
    ldp w11, w12, [x20, #PI_BOX+8]
    ldp w13, w14, [x20, #PI_BOX+16]
    ldp w1, w2, [x19, #SW_BOX]
    ldp w3, w4, [x19, #SW_BOX+8]
    ldp w5, w6, [x19, #SW_BOX+16]
    sub w9, w9, #1
    sub w10, w10, #1
    sub w11, w11, #1
    add w12, w12, #1
    add w13, w13, #1
    add w14, w14, #1
    cmp w9, w1
    csel w24, w9, w1, gt            ; x
    cmp w10, w2
    csel w25, w10, w2, gt           ; y
    cmp w11, w3
    csel w26, w11, w3, gt           ; z
    cmp w12, w4
    csel w27, w12, w4, lt
    cmp w13, w5
    csel w28, w13, w5, lt
    cmp w14, w6
    csel w23, w14, w6, lt
    HALF 1, 24, 27
    HALF 2, 25, 28
    HALF 3, 26, 23
    mov x0, x21
    bl _dc_biome
    ldr x9, [x19, #SW_SR]
    ldr w9, [x9, #SR_SD]
    ldr x10, [x19, #SW_SG]
    ldr x10, [x10, #SG_SD]
    mov w11, #SD_BYTES
    umaddl x9, w9, w11, x10
    add x9, x9, #SD_AROUND
    BITS x9, 0, 10, 11
    b.ne Lwet
    mov w20, w24                    ; floor and ceiling
1:  mov w22, w26
2:  cmp w20, w27
    b.gt 3f
    cmp w22, w23
    b.gt 3f
    LIQUID w20, w25, w22
    LIQUID w20, w28, w22
    add w22, w22, #1
    b 2b
3:  add w20, w20, #1
    cmp w20, w27
    b.le 1b
    mov w20, w24                    ; walls along x
1:  mov w22, w25
2:  cmp w20, w27
    b.gt 3f
    cmp w22, w28
    b.gt 3f
    LIQUID w20, w22, w26
    LIQUID w20, w22, w23
    add w22, w22, #1
    b 2b
3:  add w20, w20, #1
    cmp w20, w27
    b.le 1b
    mov w20, w26                    ; walls along z
1:  mov w22, w25
2:  cmp w20, w23
    b.gt 3f
    cmp w22, w28
    b.gt 3f
    LIQUID w24, w22, w20
    LIQUID w27, w22, w20
    add w22, w22, #1
    b 2b
3:  add w20, w20, #1
    cmp w20, w23
    b.le 1b
    mov w0, #0
    LEAVE
Lwet:
    mov w0, #1
    LEAVE

; w\r = wood of the mineshaft: S_\sym, or the one behind it for dark oak
.macro WOOD r, sym
    ldrb w\r, [x20, #PM_BITS]
    ubfx w\r, w\r, #4, #1
    add w\r, w\r, #S_\sym
.endm
; the blocks a mineshaft leaves alone
mskeep:
    ADR x9, sp_sets
    ldrb w10, [x20, #PM_BITS]
    ubfx w10, w10, #4, #1
    add w10, w10, #B_keepo
    add x9, x9, x10, lsl #8         ; SETBYTES
    str x9, [x23, #P_KEEP]
    ret

; floorplank(w1, w2, w3 local): set_planks
floorplank:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    bl interior
    cbz w0, 9f
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    bl wpos
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    mov x0, x21
    mov w4, #1
    bl _dc_sturdy
    cbnz w0, 9f
    WOOD 4, oplanks
    PSTN 4, 4
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    mov x0, x21
    mov w5, #UPD_CLIENTS
    bl _sg_set
9:  ldp x29, x30, [sp], #32
    ret

pl_room:
    ENTER
    bl msbad
    cbnz w0, 99f
    bl mskeep
    ldp w0, w1, [x20, #PI_BOX]
    ldp w2, w3, [x20, #PI_BOX+8]
    ldp w9, w5, [x20, #PI_BOX+16]
    add w4, w1, #3
    cmp w4, w9
    csel w4, w4, w9, lt
    add w1, w1, #1
    bl airbox
    ldrh w24, [x20, #PM_NIN]
    add x25, x20, #PM_IN
    ldr x9, [x19, #SW_SR]
    ldr x26, [x9, #SR_PC]
1:  cbz w24, 5f
    sub w24, w24, #1
    ldrh w9, [x25], #2
    and w10, w9, #3
    lsr w9, w9, #2
    add x9, x26, x9, lsl #7
    ldr w0, [x9, #PI_BOX]
    ldp w2, w3, [x9, #PI_BOX+8]
    ldp w4, w5, [x9, #PI_BOX+16]
    sub w1, w4, #2
    cmp w10, #1
    b.hi 2f
    ldr w2, [x20, #PI_BOX+8]        ; north, south
    add w5, w2, #1
    b.lo 4f
    ldr w5, [x20, #PI_BOX+20]
    sub w2, w5, #1
    b 4f
2:  cmp w10, #3
    ldr w0, [x20, #PI_BOX]
    add w3, w0, #1
    b.lo 4f
    ldr w3, [x20, #PI_BOX+12]
    sub w0, w3, #1
4:  bl airbox
    b 1b
5:  ldp w0, w1, [x20, #PI_BOX]
    ldp w2, w3, [x20, #PI_BOX+8]
    ldp w4, w5, [x20, #PI_BOX+16]
    add w1, w1, #4
    mov w6, #S_cave
    bl dome
99: LEAVE

; w24-w29 of a crossing's box as arguments of airbox: AIRX x0 more, y0 .. as offsets from corners
.macro AIRC a, b, c, d, e, f        ; x from w24 + a to w27 - d, y from w\b to w\e, z from w26 + c to w28 - f
    add w0, w24, #\a
    mov w1, \b
    add w2, w26, #\c
    sub w3, w27, #\d
    mov w4, \e
    sub w5, w28, #\f
    bl airbox
.endm
pl_crossing:
    ENTER 32
    bl msbad
    cbnz w0, 99f
    bl mskeep
    ldp w24, w25, [x20, #PI_BOX]    ; x0, y0, z0, x1, z1
    ldp w26, w27, [x20, #PI_BOX+8]
    ldp w9, w28, [x20, #PI_BOX+16]
    str w9, [sp]                    ; y1
    ldrb w9, [x20, #PM_BITS]
    tbz w9, #3, 1f
    add w9, w25, #2
    str w9, [sp, #4]
    AIRC 1, w25, 0, 1, w9, 0
    ldr w9, [sp, #4]
    AIRC 0, w25, 1, 0, w9, 1
    ldr w9, [sp]
    sub w10, w9, #2
    AIRC 1, w10, 0, 1, w9, 0
    ldr w9, [sp]
    sub w10, w9, #2
    AIRC 0, w10, 1, 0, w9, 1
    add w9, w25, #3
    AIRC 1, w9, 1, 1, w9, 1
    b 2f
1:  ldr w9, [sp]
    AIRC 1, w25, 0, 1, w9, 0
    ldr w9, [sp]
    AIRC 0, w25, 1, 0, w9, 1
2:  str wzr, [sp, #8]               ; four pillars: z first
3:  ldr w9, [sp, #8]
    add w10, w24, #1
    sub w11, w27, #1
    tst w9, #2
    csel w1, w10, w11, eq
    add w10, w26, #1
    sub w11, w28, #1
    tst w9, #1
    csel w3, w10, w11, eq
    stp w1, w3, [sp, #16]
    ldr w2, [sp]
    add w2, w2, #1
    bl lget
    SFLAGS 9, 0, x21
    tbnz w9, #0, 4f
    ldp w0, w2, [sp, #16]
    mov w1, w25
    mov w3, w0
    ldr w4, [sp]
    mov w5, w2
    WOOD 6, oplanks
    bl gbox1
4:  ldr w9, [sp, #8]
    add w9, w9, #1
    str w9, [sp, #8]
    cmp w9, #4
    b.ne 3b
    mov w22, w24                    ; planks over holes. x22 comes back with LEAVE
5:  str w26, [sp, #16]
6:  mov w1, w22
    sub w2, w25, #1
    ldr w3, [sp, #16]
    bl floorplank
    ldr w9, [sp, #16]
    add w9, w9, #1
    str w9, [sp, #16]
    cmp w9, w28
    b.le 6b
    add w22, w22, #1
    cmp w22, w27
    b.le 5b
99: LEAVE

.macro AIR x0, y0, z0, x1, y1, z1
    BOX \x0, \y0, \z0, \x1, \y1, \z1, cave, cave
.endm
pl_stairs:
    ENTER
    bl msbad
    cbnz w0, 99f
    bl mskeep
    AIR 0,5,0, 2,7,1
    AIR 0,0,7, 2,2,8
    AIR 0,4,2, 2,7,2
    AIR 0,3,3, 2,6,3
    AIR 0,2,4, 2,5,4
    AIR 0,1,5, 2,4,5
    AIR 0,1,6, 2,3,6
99: LEAVE

.section __TEXT,__const
.p2align 2
webs:   .byte 0,-1, 2,-1, 0,1, 2,1, 0,-2, 2,-2, 0,2, 2,2
.text
pl_corridor:
    ENTER 32
    bl msbad
    cbnz w0, Lco_end
    bl mskeep
    ldr w24, [x20, #PM_SECT]
    add w25, w24, w24, lsl #2
    sub w25, w25, #1                ; length
    ldrb w28, [x20, #PM_BITS]
    mov w0, #0
    mov w1, #0
    mov w2, #0
    mov w3, #2
    mov w4, #1
    mov w5, w25
    bl airbox
    mov w0, #0
    mov w1, #2
    mov w2, #0
    mov w3, #2
    mov w4, #2
    mov w5, w25
    mov w6, #S_cave
    mov w8, #0
    FCONST s0, w9, 0x3f4ccccd       ; 0.8
    bl mbox
    tbz w28, #1, 1f
    mov w0, #0
    mov w1, #0
    mov w2, #0
    mov w3, #2
    mov w4, #1
    mov w5, w25
    mov w6, #S_web
    mov w8, #1
    FCONST s0, w9, 0x3f19999a       ; 0.6
    bl mbox
1:  mov w26, #2                     ; z of the section's support
Lco_section:
    mov w1, w26
    bl support
    mov w27, #0
2:  ADR x9, webs
    add x9, x9, x27, lsl #1
    ldrsb w1, [x9]
    ldrsb w3, [x9, #1]
    add w3, w3, w26
    mov w2, #2
    stp w1, w3, [sp]
    bl interior
    cbz w0, 3f
    RFLOAT
    FCONST s1, w9, 0x3dcccccd       ; 0.1
    FCONST s2, w9, 0x3d4ccccd       ; 0.05
    cmp w27, #4
    fcsel s1, s1, s2, lo
    fcmp s0, s1
    b.pl 3f
    ldp w1, w3, [sp]
    mov w2, #2
    bl held
    cbz w0, 3f
    ldp w1, w3, [sp]
    mov w2, #2
    mov w4, #S_web
    bl lput
3:  add w27, w27, #1
    cmp w27, #8
    b.ne 2b
    RINT 100
    cbnz w0, 4f
    mov w1, #2
    sub w3, w26, #1
    bl minecart
4:  RINT 100
    cbnz w0, 5f
    mov w1, #0
    add w3, w26, #1
    bl minecart
5:  ldrb w9, [x20, #PM_BITS]
    and w9, w9, #6
    cmp w9, #2
    b.ne 6f
    RINT 3
    add w3, w26, w0
    sub w3, w3, #1
    str w3, [sp]
    mov w1, #1
    mov w2, #0
    bl interior                     ; says no outside the chunk
    cbz w0, 6f
    mov w1, #1
    mov w2, #0
    ldr w3, [sp]
    INCHUNK 6f
    ldrb w9, [x20, #PM_BITS]
    orr w9, w9, #4
    strb w9, [x20, #PM_BITS]
    bl wpos
    CSTR x4, "minecraft:cave_spider"
    bl mobspawner
6:  add w26, w26, #5
    cmp w26, w25
    b.lt Lco_section
    mov w26, #0
7:  mov w27, #0
8:  mov w1, w26
    mov w2, #-1
    mov w3, w27
    bl floorplank
    add w27, w27, #1
    cmp w27, w25
    b.le 8b
    add w26, w26, #1
    cmp w26, #3
    b.ne 7b
    mov w1, #2
    bl legs
    cmp w24, #1
    b.le 9f
    sub w1, w25, #2
    bl legs
9:  tbz w28, #0, Lco_end
    mov w26, #0
1:  mov w1, #1
    mov w2, #-1
    mov w3, w26
    bl lget
    SFLAGS 9, 0, x21
    tbnz w9, #0, 2f
    tbz w9, #10, 2f                 ; SFL_SOLIDRENDER
    mov w1, #1
    mov w2, #0
    mov w3, w26
    bl interior
    FCONST s0, w9, 0x3f666666       ; 0.9
    FCONST s1, w9, 0x3f333333       ; 0.7
    cmp w0, #0
    fcsel s0, s0, s1, eq
    mov w1, #1
    mov w2, #0
    mov w3, w26
    mov w4, #S_rail
    bl maybe
2:  add w26, w26, #1
    cmp w26, w25
    b.le 1b
Lco_end:
    LEAVE

; support(w1 z)
support:
    ENTER
    mov w24, w1
    mov w25, #0
1:  mov w1, w25
    mov w2, #3
    mov w3, w24
    bl lget
    SFLAGS 9, 0, x21
    tbnz w9, #0, 9f
    add w25, w25, #1
    cmp w25, #3
    b.ne 1b
    mov w0, #0
    mov w1, #0
    mov w2, w24
    mov w3, #0
    mov w4, #1
    mov w5, w24
    WOOD 6, ofencew
    bl gbox1
    mov w0, #2
    mov w1, #0
    mov w2, w24
    mov w3, #2
    mov w4, #1
    mov w5, w24
    WOOD 6, ofencee
    bl gbox1
    RINT 4
    mov w25, w0
    mov w0, #0
    mov w1, #2
    mov w2, w24
    mov w3, #0
    mov w4, #2
    mov w5, w24
    WOOD 6, oplanks
    cbnz w25, 2f
    bl gbox1
    mov w0, #2
    mov w1, #2
    mov w2, w24
    mov w3, #2
    mov w4, #2
    mov w5, w24
    WOOD 6, oplanks
    bl gbox1
    LEAVE
2:  mov w3, #2
    bl gbox1
    FCONST s0, w9, 0x3d4ccccd
    mov w1, #1
    mov w2, #2
    sub w3, w24, #1
    mov w4, #S_wtorchs
    bl maybe
    FCONST s0, w9, 0x3d4ccccd
    mov w1, #1
    mov w2, #2
    add w3, w24, #1
    mov w4, #S_wtorchn
    bl maybe
9:  LEAVE

; held(w1, w2, w3 local) -> w0 1: two neighbours in the chunk hold a web (sturdy_neighbours)
held:
    ENTER
    bl wpos
    mov w24, w1
    mov w25, w2
    mov w26, w3
    mov w27, #0
    mov w28, #0
1:  ADR x9, dirs
    add x9, x9, x27, lsl #2
    ldrsb w1, [x9]
    ldrsb w2, [x9, #1]
    ldrsb w3, [x9, #2]
    add w1, w1, w24
    add w2, w2, w25
    add w3, w3, w26
    INBOX 2f
    mov x0, x21
    eor w4, w27, #1
    bl _dc_sturdy
    add w28, w28, w0
2:  add w27, w27, #1
    cmp w27, #6
    b.ne 1b
    cmp w28, #2
    cset w0, hs
    LEAVE

; minecart(w1 x, w3 z local): a rail and a chest on wheels (minecart_chest)
minecart:
    ENTER 304
    mov w2, #0
    INCHUNK 9f
    add x9, sp, #256
    stp w1, w3, [x9, #32]
    bl wpos
    mov w24, w1
    mov w25, w2
    mov w26, w3
    mov x0, x21
    bl _dc_get
    SFLAGS 9, 0, x21
    tbz w9, #0, 9f
    mov x0, x21
    sub w2, w25, #1
    bl _dc_get
    SFLAGS 9, 0, x21
    tbnz w9, #0, 9f
    RFLOAT                          ; nextBoolean: the top bit
    fmov s1, #0.5
    fcmp s0, s1
    mov w4, #S_raile
    mov w9, #S_rail
    csel w4, w4, w9, mi
    add x9, sp, #256
    ldp w1, w3, [x9, #32]
    mov w2, #0
    bl lput
    add x0, x21, #DW_RND
    bl _wr_long
    mov x27, x0
    mov x0, sp
    CSTR x1, "minecraft:chest_minecart"
    mov w2, w24
    mov w3, w25
    mov w4, w26
    fmov d0, #0.5
    bl ent_nbt
    mov w1, #1
    CSTR x2, "HasTicked"
    bl _f2_ntag
    mov w9, #1
    strb w9, [x0], #1
    mov w1, #2
    CSTR x2, "Fire"
    bl _f2_ntag
    strh wzr, [x0], #2
    mov w1, #8
    CSTR x2, "LootTable"
    bl _f2_ntag
    CSTR x1, "minecraft:chests/abandoned_mineshaft"
    bl _f2_nstr
    mov w1, #4
    CSTR x2, "LootTableSeed"
    bl _f2_ntag
    rev x9, x27
    str x9, [x0], #8
    strb wzr, [x0], #1
    mov x4, sp
    sub x5, x0, x4
    mov x0, x21
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _dc_ent
9:  LEAVE

; legs(w1 z): double_support
legs:
    ENTER
    mov w24, w1
    mov w25, #0
1:  mov w1, w25
    mov w2, #-1
    mov w3, w24
    bl lget
    WOOD 10, oplanks
    BLOCKOF 9, 0
    ADR x11, sp_blk
    ldrh w10, [x11, x10, lsl #1]
    cmp w9, w10
    b.ne 2f
    mov w1, w25
    mov w2, #-1
    mov w3, w24
    bl leg
2:  add w25, w25, #2
    cmp w25, #4
    b.ne 1b
    LEAVE

; leg(w1, w2, w3 local): pillar_or_chain
leg:
    INCHUNK Lno
    ENTER 16
    bl wpos
    mov w24, w1
    mov w25, w2
    mov w26, w3
    mov w27, #3                     ; 1 still looking down, 2 up
    mov w28, #1                     ; distance
Lleg:
    tbz w27, #0, Lleg_up
    mov x0, x21
    mov w1, w24
    sub w2, w25, w28
    mov w3, w26
    bl _dc_get
    INSET 0, open
    cset w9, ne
    SFLAGS 10, 0, x21
    tbz w10, #15, 1f                ; the fluid of lava is lava only
    mov w9, #0
1:  cbnz w9, 3f
    mov x0, x21
    mov w1, w24
    sub w2, w25, w28
    mov w3, w26
    mov w4, #1
    bl _dc_sturdy
    cbz w0, 4f                      ; neither open nor firm: no more down
    sub w27, w25, w28
2:  add w27, w27, #1
    cmp w27, w25
    b.ge 99f
    WOOD 4, olog
    PSTN 4, 4
    mov x0, x21
    mov w1, w24
    mov w2, w27
    mov w3, w26
    mov w5, #UPD_CLIENTS
    bl _sg_set
    b 2b
3:  cmp w28, #20
    b.gt 4f
    ldr w9, [x21, #DW_MINY]
    add w9, w9, #1
    sub w10, w25, w28
    cmp w10, w9
    b.gt Lleg_up
4:  and w27, w27, #2
Lleg_up:
    tbz w27, #1, Lleg_next
    mov x0, x21
    mov w1, w24
    add w2, w25, w28
    mov w3, w26
    bl _dc_get
    INSET 0, open
    b.ne 7f
    INSET 0, falling
    b.ne 8f
    adrp x16, sp_rec@PAGE
    ldr x16, [x16, sp_rec@PAGEOFF]
    mov w17, #ST_SIZE
    umaddl x16, w0, w17, x16
    ldrb w9, [x16, #ST_CENTER]
    tbz w9, #0, 8f
    mov x0, x21
    mov w1, w24
    add w2, w25, #1
    mov w3, w26
    WOOD 4, ofence
    PSTN 4, 4
    mov w5, #UPD_CLIENTS
    bl _sg_set
    add w27, w25, #2
5:  add w9, w25, w28
    cmp w27, w9
    b.ge 99f
    mov x0, x21
    mov w1, w24
    mov w2, w27
    mov w3, w26
    PST 4, chain
    mov w5, #UPD_CLIENTS
    bl _sg_set
    add w27, w27, #1
    b 5b
7:  cmp w28, #50
    b.gt 8f
    ldr w9, [x21, #DW_TOPY]
    sub w9, w9, #1
    add w10, w25, w28
    cmp w10, w9
    b.lt Lleg_next
8:  and w27, w27, #1
Lleg_next:
    add w28, w28, #1
    cbnz w27, Lleg
99: LEAVE

; ---------------------------------------------------------------- ruined portals (ruined_portal.rs)

.set VP_SURFACE, 0          ; order of VERT in tools/pack/structure.py
.set VP_BURIED, 1
.set VP_OCEAN, 2
.set VP_MOUNTAIN, 3
.set VP_UNDER, 4
.set VP_NETHER, 5
.section __TEXT,__const
portals:
    .irp n, giant_portal_1,giant_portal_2,giant_portal_3,portal_1,portal_2,portal_3,portal_4,portal_5,portal_6,portal_7,portal_8,portal_9,portal_10
    .asciz "minecraft:ruined_portal/\n"
    .endr
portallists:                        ; 1 cold, 2 on the ocean floor
    .asciz "horizon:ruined_portal/warm"
    .asciz "horizon:ruined_portal/cold"
    .asciz "horizon:ruined_portal/ocean"
    .asciz "horizon:ruined_portal/ocean_cold"
    .p2align 2
nrackby: .float 1.0,1.0,1.0,1.0,1.0,1.0,1.0,0.9,0.9,0.8,0.7,0.6,0.4,0.2
.text

; within(w1 least, w2 most) -> w0: a draw between them, or the most when they are the wrong way round
within:
    cmp w1, w2
    b.lt between
    mov w0, w2
    ret
between:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    sub w1, w2, w1
    add w1, w1, #1
    add x0, x19, #SW_LR
    bl _lr_bound
    ldr w9, [sp, #16]
    add w0, w0, w9
    ldp x29, x30, [sp], #32
    ret

; portal() -> w0 1, w1, w2, w3 position. w24, w25 = corner (start)
.set PF_BITS, 0             ; u8[4096] by y: how many of the four corners are solid
portal:
    ENTER 4096 + 32
    ldr x28, [x19, #SW_SD]
    ldp w9, w10, [x28, #SD_EXTRA]
    cbz w9, Lpo_no
    add x20, x22, x10               ; the setup
    cmp w9, #1
    b.eq 3f
    movi d8, #0
    mov w11, #0
1:  add x12, x20, x11, lsl #4
    ldr s0, [x12, #12]
    fadd s8, s8, s0
    add w11, w11, #1
    cmp w11, w9
    b.ne 1b
    mov w23, w9
    LFLOAT
2:  cbz w23, Lpo_no
    ldr s1, [x20, #12]
    fdiv s1, s1, s8
    fsub s0, s0, s1
    fcmp s0, #0.0
    b.mi 3f
    add x20, x20, #16
    sub w23, w23, #1
    b 2b
3:  ldr s8, [x20, #4]               ; air pocket
    fcmp s8, #0.0
    cset w23, ne
    b.eq 4f
    fmov s1, #1.0
    fcmp s8, s1
    b.eq 4f
    LFLOAT
    fcmp s0, s8
    cset w23, mi
4:  LFLOAT
    FCONST s1, w9, 0x3d4ccccd       ; 0.05
    fcmp s0, s1
    b.pl 5f
    LINT 3
    mov w26, w0
    b 6f
5:  LINT 10
    add w26, w0, #3
6:  LINT 4
    mov w27, w0
    LFLOAT
    fmov s1, #0.5
    fcmp s0, s1
    mov w9, #2
    csel w28, wzr, w9, mi           ; front_back
    ADR x0, portals
    mov w1, w26
    bl nth
    mov x26, x0
    bl _tpl_find
    cbz x0, Lpo_no
    ldrh w9, [x0, #TPL_SIZE]
    ldrh w10, [x0, #TPL_SIZE+4]
    lsr w9, w9, #1
    lsr w10, w10, #1
    orr w7, w9, w10, lsl #16
    mov x0, x26
    mov w1, #PK_PORTAL
    mov w2, w24
    mov w3, #0
    mov w4, w25
    mov w5, w27
    mov w6, w28
    bl tpiece
    mov x26, x0                     ; the piece, at height 0 so far
    ldrb w9, [x20]
    strb w9, [x26, #PD_A]
    ldr w9, [x20, #8]
    str w9, [x26, #PD_F]
    ; surface in the middle
    ldp w1, w9, [x26, #PI_BOX]
    ldp w2, w10, [x26, #PI_BOX+8]
    ldp w11, w12, [x26, #PI_BOX+16]
    sub w10, w10, w1
    add w10, w10, #1
    add w1, w1, w10, lsr #1
    sub w12, w12, w2
    add w12, w12, #1
    add w2, w2, w12, lsr #1
    sub w11, w11, w9
    add w28, w11, #1                ; its height
    ldrb w9, [x20]
    mov w3, #1
    cmp w9, #VP_OCEAN
    cinc w3, w3, eq
    mov x0, x19
    bl _sg_height
    sub w21, w0, #1
    ldr x9, [x19, #SW_WG]
    ldr w27, [x9, #WG_DMINY]
    add w27, w27, #15
    ldrb w9, [x20]
    cmp w9, #VP_NETHER
    b.eq Lpo_nether
    cmp w9, #VP_MOUNTAIN
    b.eq Lpo_mountain
    cmp w9, #VP_UNDER
    b.eq Lpo_under
    cmp w9, #VP_BURIED
    b.ne Lpo_y
    mov w1, #2
    mov w2, #8
    bl between
    sub w21, w21, w28
    add w21, w21, w0
    b Lpo_y
Lpo_mountain:
    mov w1, #70
    b 1f
Lpo_under:
    mov w1, w27
1:  sub w2, w21, w28
    bl within
    mov w21, w0
    b Lpo_y
Lpo_nether:
    mov w1, #32
    mov w2, #100
    cbnz w23, 2f
    LFLOAT
    fmov s1, #0.5
    fcmp s0, s1
    mov w1, #29
    mov w2, #100
    b.pl 2f
    mov w1, #27
    mov w2, #29
2:  bl between
    mov w21, w0
Lpo_y:
    cmp w21, w27
    b.le Lpo_found
    ; the four corners, each once
    mov x0, sp
    mov x1, #4096
    bl _bzero
    mov w28, #0
1:  tst w28, #1
    ldr w1, [x26, #PI_BOX]
    ldr w9, [x26, #PI_BOX+12]
    csel w1, w1, w9, eq
    tst w28, #2
    ldr w2, [x26, #PI_BOX+8]
    ldr w9, [x26, #PI_BOX+20]
    csel w2, w2, w9, eq
    mov x0, x19
    bl _sg_column
    mov w22, w21
2:  mov w1, w22
    bl colat
    ldrb w9, [x20]
    cmp w9, #VP_OCEAN
    cset w9, eq
    lsr w0, w0, w9
    and w0, w0, #1
    sub w10, w22, w27
    and w10, w10, #0xfff
    ldrb w11, [sp, x10]
    add w11, w11, w0
    strb w11, [sp, x10]
    sub w22, w22, #1
    cmp w22, w27
    b.gt 2b
    add w28, w28, #1
    cmp w28, #4
    b.ne 1b
3:  sub w10, w21, w27
    and w10, w10, #0xfff
    ldrb w11, [sp, x10]
    cmp w11, #3
    b.hs Lpo_found
    sub w21, w21, #1
    cmp w21, w27
    b.gt 3b
Lpo_found:
    str w21, [x26, #PI_POS+4]
    ldr w9, [x26, #PI_BOX+4]
    ldr w10, [x26, #PI_BOX+16]
    add w9, w9, w21
    add w10, w10, w21
    str w9, [x26, #PI_BOX+4]
    str w10, [x26, #PI_BOX+16]
    mov w28, #0
    ldrb w9, [x20, #1]              ; can be cold
    cbz w9, 4f
    mov x0, x19
    asr w1, w24, #2
    asr w2, w21, #2
    asr w3, w25, #2
    bl _sg_biome
    mov w4, w0
    ; the temperature needs no more of a DW than this
    add x0, sp, #0
    ldr x9, [x19, #SW_WG]
    ldr x10, [x9, #WG_DECO]
    str x9, [x0, #DW_WG]
    str x10, [x0, #DW_DD]
    mov w1, w24
    mov w2, w21
    mov w3, w25
    bl _dc_warmb
    eor w28, w0, #1
4:  orr w28, w28, w23, lsl #1
    ldrb w9, [x20, #2]
    orr w28, w28, w9, lsl #2
    strb w28, [x26, #PD_B]
    mov w0, #1
    mov w1, w24
    mov w2, w21
    mov w3, w25
    LEAVE
Lpo_no:
    mov w0, #0
    LEAVE

; grow the box of the chunk by the piece's (encapsulate). Leaf.
widen:
    ldr q0, [x20, #PI_BOX]
    ldr d1, [x20, #PI_BOX+16]
    ldr q2, [x19, #SW_BOX]
    ldr d3, [x19, #SW_BOX+16]
    smin v4.4s, v0.4s, v2.4s        ; minima are the first three
    smax v5.4s, v0.4s, v2.4s
    mov v4.s[3], v5.s[3]
    smax v3.2s, v1.2s, v3.2s
    str q4, [x19, #SW_BOX]
    str d3, [x19, #SW_BOX+16]
    ret

; `b.ne` when a portal's netherrack may replace state w0 (replaceable). Uses x9, x15-x17
.macro PORTALREPL
    bl portalrepl
    cmp w9, #0
.endm
portalrepl:
    mov w9, #0
    PST 16, air
    cmp w0, w16
    b.eq 1f
    IS 0, obsidian
    b.eq 1f
    SFLAGS 15, 0, x21
    tbnz w15, #23, 1f               ; SFL_CANNOTREPL
    mov w9, #1
    ldrb w16, [x20, #PD_A]
    cmp w16, #VP_NETHER
    b.eq 1f
    IS 0, lava
    cset w9, ne
1:  ret

; magma(w1, w2, w3): netherrack_or_magma
magma:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    mov x0, x21
    bl _dc_get
    PORTALREPL
    b.eq 9f
    ldrb w9, [x20, #PD_B]
    tbnz w9, #0, 1f
    RFLOAT
    FCONST s1, w9, 0x3d8f5c29       ; 0.07
    fcmp s0, s1
    PST 4, magma
    b.mi 2f
1:  PST 4, nrack
2:  mov x0, x21
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    mov w5, #UPD_ALL
    bl _sg_set
9:  ldp x29, x30, [sp], #32
    ret

; drip(w1, w2, w3): drip_column
drip:
    ENTER
    mov w24, w1
    mov w25, w2
    mov w26, w3
    mov w27, #8
1:  mov w1, w24
    mov w2, w25
    mov w3, w26
    bl magma
    cbz w27, 9f
    RFLOAT
    fmov s1, #0.5
    fcmp s0, s1
    b.pl 9f
    sub w25, w25, #1
    sub w27, w27, #1
    b 1b
9:  LEAVE

; leafy(w1, w2, w3): leaves_above
leafy:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    RFLOAT
    fmov s1, #0.5
    fcmp s0, s1
    b.pl 9f
    mov x0, x21
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    bl _dc_get
    IS 0, nrack
    b.ne 9f
    mov x0, x21
    add w2, w2, #1
    bl _dc_get
    SFLAGS 9, 0, x21
    tbz w9, #0, 9f
    mov x0, x21
    PST 4, jleaves
    mov w5, #UPD_ALL
    bl _sg_set
9:  ldp x29, x30, [sp], #32
    ret

; creeper(w1, w2, w3): vines
creeper:
    ENTER
    mov w24, w1
    mov w25, w2
    mov w26, w3
    mov x0, x21
    bl _dc_get
    SFLAGS 9, 0, x21
    tbnz w9, #0, 9f
    tbnz w9, #5, 9f                 ; SFL_VINE
    RINT 4
    ADR x9, nesw
    ldrb w27, [x9, x0]
    ADR x9, dirs
    add x9, x9, x27, lsl #2
    ldrsb w1, [x9]
    ldrsb w3, [x9, #2]
    add w1, w1, w24
    add w3, w3, w26
    mov w2, w25
    mov x0, x21
    bl _dc_get
    SFLAGS 9, 0, x21
    tbz w9, #0, 9f
    mov w28, w1
    mov w23, w3
    mov x0, x21
    mov w1, w24
    mov w2, w25
    mov w3, w26
    mov w4, w27
    bl _dc_attach
    cbz w0, 9f
    eor w9, w27, #1
    add w9, w9, #S_vinen - 2
    PSTN 4, 9
    mov x0, x21
    mov w1, w28
    mov w2, w25
    mov w3, w23
    mov w5, #UPD_ALL
    bl _sg_set
9:  LEAVE

pl_portal:
    ENTER 32
    ldp w9, w10, [x20, #PI_BOX]
    ldp w11, w12, [x20, #PI_BOX+8]
    ldp w13, w14, [x20, #PI_BOX+16]
    sub w12, w12, w9
    add w12, w12, #1
    sub w13, w13, w10
    add w13, w13, #1
    sub w14, w14, w11
    add w14, w14, #1
    add w24, w9, w12, lsr #1        ; middle
    add w25, w11, w14, lsr #1
    add w2, w10, w13, lsr #1
    add w28, w12, w14
    mov w1, w24
    mov w3, w25
    INBOX 9f
    bl widen
    ldp w1, w2, [x20, #PI_POS]
    ldr w3, [x20, #PI_POS+8]
    mov w4, #TPF_WET
    bl tpset
    ldrb w26, [x20, #PD_B]
    mov w0, #OP_IGNORE
    mov w1, #3
    mov w9, #1
    tst w26, #2
    csel w1, w1, w9, eq
    mov w2, #0
    bl op
    and w1, w26, #1
    ldrb w9, [x20, #PD_A]
    add w10, w1, #2
    cmp w9, #VP_OCEAN
    csel w1, w10, w1, eq
    ADR x0, portallists
    bl nth
    bl _tpl_list
    cbz x0, Lmissing
    mov x27, x0
    mov w1, #0
    bl opof
    mov w0, #OP_AGE
    mov w1, #0
    ldr w2, [x20, #PD_F]
    bl op
    mov x0, x27
    mov w1, #1
    bl opof
    mov w0, #OP_LAVA
    mov w1, #0
    mov w2, #0
    bl op
    tbz w26, #4, 1f
    mov w0, #OP_BLACK
    mov w1, #0
    mov w2, #0
    bl op
1:  bl tpgo
    cbz w0, 2f
    ADR x3, nomark                  ; for the jigsaws in some of them
    bl tpmarks
2:  ; netherrack around it
    lsr w9, w28, #2
    mov w1, #8
    sub w1, w1, w9
    cmp w1, #1
    csinc w1, w1, wzr, gt
    add x0, x21, #DW_RND
    bl _wr_bound
    str w0, [sp]                    ; adjustment
    mov w26, #-14
3:  mov w27, #-14
4:  cmp w26, #0
    cneg w9, w26, lt
    cmp w27, #0
    cneg w10, w27, lt
    add w9, w9, w10
    ldr w10, [sp]
    adds w9, w9, w10
    csel w9, w9, wzr, pl
    cmp w9, #14
    b.hs 7f
    str w9, [sp, #4]
    add x0, x21, #DW_RND
    bl _wr_double
    ldr w9, [sp, #4]
    ADR x10, nrackby
    ldr s1, [x10, x9, lsl #2]
    fcvt d1, s1
    fcmp d0, d1
    b.pl 7f
    ldrb w9, [x20, #PD_A]
    mov w1, #PH_SURFACE_WG
    mov w10, #PH_FLOOR_WG
    cmp w9, #VP_OCEAN
    csel w1, w10, w1, eq
    add w2, w24, w26
    add w3, w25, w27
    stp w2, w3, [sp, #8]
    mov x0, x21
    bl _dc_heightat
    sub w28, w0, #1
    ldrb w9, [x20, #PD_A]
    ldr w10, [x20, #PI_BOX+4]
    cbz w9, 5f                      ; VP_SURFACE
    cmp w9, #VP_OCEAN
    b.eq 5f
    cmp w28, w10
    csel w28, w28, w10, lt
5:  sub w9, w28, w10
    cmp w9, #0
    cneg w9, w9, lt
    cmp w9, #3
    b.gt 7f
    mov x0, x21
    ldp w1, w3, [sp, #8]
    mov w2, w28
    bl _dc_get
    PORTALREPL
    b.eq 7f
    ldp w1, w3, [sp, #8]
    mov w2, w28
    bl magma
    ldrb w9, [x20, #PD_B]
    tbz w9, #2, 6f
    ldp w1, w3, [sp, #8]
    mov w2, w28
    bl leafy
6:  ldp w1, w3, [sp, #8]
    sub w2, w28, #1
    bl drip
7:  add w27, w27, #1
    cmp w27, #14
    b.le 4b
    add w26, w26, #1
    cmp w26, #14
    b.le 3b
    ; under the netherrack of the template
    ldr w24, [x20, #PI_BOX]
1:  add w24, w24, #1
    ldr w9, [x20, #PI_BOX+12]
    cmp w24, w9
    b.ge 4f
    ldr w25, [x20, #PI_BOX+8]
2:  add w25, w25, #1
    ldr w9, [x20, #PI_BOX+20]
    cmp w25, w9
    b.ge 1b
    mov x0, x21
    mov w1, w24
    ldr w2, [x20, #PI_BOX+4]
    mov w3, w25
    bl _dc_get
    IS 0, nrack
    b.ne 2b
    mov w1, w24
    ldr w2, [x20, #PI_BOX+4]
    sub w2, w2, #1
    mov w3, w25
    bl drip
    b 2b
4:  ldrb w28, [x20, #PD_B]
    tst w28, #12
    b.eq 9f
    ldr w26, [x20, #PI_BOX+8]
5:  ldr w25, [x20, #PI_BOX+4]
6:  ldr w24, [x20, #PI_BOX]
7:  tbz w28, #3, 1f
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl creeper
1:  tbz w28, #2, 2f
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl leafy
2:  add w24, w24, #1
    ldr w9, [x20, #PI_BOX+12]
    cmp w24, w9
    b.le 7b
    add w25, w25, #1
    ldr w9, [x20, #PI_BOX+16]
    cmp w25, w9
    b.le 6b
    add w26, w26, #1
    ldr w9, [x20, #PI_BOX+20]
    cmp w26, w9
    b.le 5b
9:  LEAVE
nomark:
    ret

; ---------------------------------------------------------------- nether fossils (nether_fossil.rs)

.section __TEXT,__const
fossils:
    .irp n, 1,2,3,4,5,6,7,8,9,10,11,12,13,14
    .asciz "minecraft:nether_fossils/fossil_\n"
    .endr
.text
pl_fossil:
    ENTER 144
    ldr q0, [x19, #SW_BOX]
    ldr d1, [x19, #SW_BOX+16]
    str q0, [sp, #96]
    str d1, [sp, #112]
    bl widen
    ldp w1, w2, [x20, #PI_POS]
    ldr w3, [x20, #PI_POS+8]
    mov w4, #TPF_WET
    bl tpset
    mov w0, #OP_IGNORE
    mov w1, #3
    mov w2, #0
    bl op
    bl tpgo
    ; a dried ghast beside every other one
    mov x0, sp
    ldr x9, [x21, #DW_WG]
    ldr x1, [x9, #WG_SEED]
    mov w2, #1
    bl _gr_seed
    mov x0, sp
    add x1, sp, #48
    bl _gr_fork
    ldp w9, w10, [x20, #PI_BOX]
    ldp w11, w12, [x20, #PI_BOX+8]
    ldp w13, w14, [x20, #PI_BOX+16]
    sub w24, w12, w9
    add w24, w24, #1
    sub w13, w13, w10
    add w13, w13, #1
    sub w25, w14, w11
    add w25, w25, #1
    add w2, w9, w24, lsr #1
    add w3, w10, w13, lsr #1
    add w4, w11, w25, lsr #1
    mov x0, sp
    add x1, sp, #48
    bl _pr_at
    mov x0, sp
    bl _gr_float
    fmov s1, #0.5
    fcmp s0, s1
    b.pl 9f
    mov x0, sp
    mov w1, w24
    bl _gr_bound
    ldr w9, [x20, #PI_BOX]
    add w26, w0, w9
    mov x0, sp
    mov w1, w25
    bl _gr_bound
    ldr w9, [x20, #PI_BOX+8]
    add w27, w0, w9
    mov x0, x21
    mov w1, w26
    ldr w2, [x20, #PI_BOX+4]
    mov w3, w27
    bl _dc_get
    SFLAGS 9, 0, x21
    tbz w9, #0, 9f
    mov w1, w26
    ldr w2, [x20, #PI_BOX+4]
    mov w3, w27
    INBOX 9f
    mov x0, sp
    mov w1, #4
    bl _gr_bound
    PST 4, ghast
    cbz w0, 1f
    ldr w9, [x22, #TH_ROT]
    add x9, x22, x9
    add x10, x4, x4, lsl #1
    add x9, x9, x10, lsl #1
    sub w0, w0, #1
    ldrh w4, [x9, x0, lsl #1]
1:  mov x0, x21
    mov w1, w26
    ldr w2, [x20, #PI_BOX+4]
    mov w3, w27
    mov w5, #UPD_CLIENTS
    bl _sg_set
9:  ldr q0, [sp, #96]
    ldr d1, [sp, #112]
    str q0, [x19, #SW_BOX]
    str d1, [x19, #SW_BOX+16]
    LEAVE

; PI_D of the rooms of strongholds and fortresses
.set PW_KIND, PI_D          ; u8 WK_*
.set PW_DOOR, PI_D + 1      ; u8 0 opening, 1 wood, 2 grates, 3 iron
.set PW_FLAGS, PI_D + 2     ; u8 the four flags. Fortress turns: 1 their chest is still to come. Start: 1
.set PW_ONCE, PI_D + 3      ; u8 chest or spawner is there
.set PW_VALUE, PI_D + 4     ; i32 room crossing: which. Filler: steps. End of a bridge: its seed

; ---------------------------------------------------------------- tables of boxes (piecetab.inc)

.set T_END, 0xf0
.set T_SOLID, 0xf1
.set T_COLS, 0xf2
.set T_DRAWN, 0xf3
.set T_WATER, 0xf4
.set T_ONLY, 0xf5
.set T_HIT, 0xf6
.set T_IF, 0xf7
.set T_CALL, 0xf8
.if NST > T_END
    .error "too many states for the tables"
.endif
.set T_door, 0
.set T_dopen, 1
.set T_dgrates, 2
.set T_maybe, 3
.set T_webs7, 4
.set T_loot, 5
.set T_once, 6
.set T_portal, 7
.set T_needed, 8
.set T_blaze, 9
.set T_trap, 10
.set T_tchest, 11
.set T_dchests, 12
.set T_dvariant, 13
.set T_dfloor, 14
.set T_pillar, 15
.set T_sponge, 16
.set T_elder, 17
.include "piecetab.inc"
.text

; run(x0 table): places it. P_COND and P_SEL are set, P_O is added to the coordinates.
run:
    ENTER 32
    mov x24, x0
Lrun:
    ldrsb w0, [x24]
    ldrsb w1, [x24, #1]
    ldrsb w2, [x24, #2]
    ldrsb w3, [x24, #3]
    ldrsb w4, [x24, #4]
    ldrsb w5, [x24, #5]
    ldrb w6, [x24, #6]
    ldrb w7, [x24, #7]
    add x24, x24, #8
    mov w8, #0
    cmp w7, #T_SOLID
    b.hi Lrun_op
    b.ne 1f
    mov w7, w6
    mov w8, #1
    b 2f
1:  cmp w7, #T_END
    b.eq Lrun_end
2:  ldp w9, w10, [x23, #P_O]
    ldr w11, [x23, #P_O+8]
    add w0, w0, w9
    add w1, w1, w10
    add w2, w2, w11
    add w3, w3, w9
    add w4, w4, w10
    add w5, w5, w11
    bl gbox
    b Lrun
Lrun_op:
    sub w9, w7, #T_COLS
    ADR x10, Lops
    ldrsw x9, [x10, w9, uxtw #2]
    add x10, x10, x9
    br x10
    .p2align 2
Lops:
    .long Lrun_cols - Lops
    .long Lrun_drawn - Lops
    .long Lrun_water - Lops
    .long Lrun_only - Lops
    .long Lrun_hit - Lops
    .long Lrun_if - Lops
    .long Lrun_call - Lops
Lrun_end:
    LEAVE
Lrun_cols:
    stp w1, w2, [sp]
    stp w3, w5, [sp, #8]
    mov w25, w0
    mov w27, w6
1:  ldr w26, [sp, #4]
2:  mov w1, w25
    ldr w2, [sp]
    mov w3, w26
    mov w4, w27
    bl coldown
    ldr w9, [sp, #12]
    add w26, w26, #1
    cmp w26, w9
    b.le 2b
    ldr w9, [sp, #8]
    add w25, w25, #1
    cmp w25, w9
    b.le 1b
    b Lrun
Lrun_drawn:
    mov w8, w6
    ldr x6, [x23, #P_SEL]
    bl sbox
    b Lrun
Lrun_water:
    ADR x6, inwater
    bl cells
    b Lrun
Lrun_only:
    mov w7, w6
    ADR x6, inonly
    bl cells
    b Lrun
Lrun_hit:
    ldrb w8, [x24, #-4]
    ldr w9, [x23, #P_LO]
    ldr w10, [x23, #P_LO+8]
    ldr w11, [x23, #P_HI]
    ldr w12, [x23, #P_HI+8]
    cmp w11, w0
    b.lt 1f
    cmp w9, w3
    b.gt 1f
    cmp w12, w2
    b.lt 1f
    cmp w10, w5
    b.le Lrun
1:  add x24, x24, w8, uxtw #3
    b Lrun
Lrun_if:
    ldrb w8, [x24, #-6]
    ldr x9, [x23, #P_COND]
    lsr x9, x9, x0
    and w9, w9, #1
    cmp w9, w1
    b.eq Lrun
    b 1b
Lrun_call:
    ADR x10, Lcalls
    ldrsw x9, [x10, w6, uxtw #2]
    add x10, x10, x9
    blr x10
    b Lrun
    .p2align 2
Lcalls:
    .long c_door - Lcalls
    .long c_dopen - Lcalls
    .long c_dgrates - Lcalls
    .long c_maybe - Lcalls
    .long c_webs7 - Lcalls
    .long chest - Lcalls
    .long c_once - Lcalls
    .long c_portal - Lcalls
    .long c_needed - Lcalls
    .long c_blaze - Lcalls
    .long c_trap - Lcalls
    .long c_tchest - Lcalls
    .long c_dchests - Lcalls
    .long c_dvariant - Lcalls
    .long c_dfloor - Lcalls
    .long c_pillar - Lcalls
    .long c_sponge - Lcalls
    .long c_elder - Lcalls

; cells(w0-w5, x6 fn, w7 for it in w24): fn(w1, w2, w3 local) for all of the box that lies in the chunk
cells:
    ENTER 32
    mov x25, x6
    mov w24, w7
    ldp w9, w10, [x23, #P_LO]
    ldp w11, w12, [x23, #P_LO+8]
    ldp w13, w14, [x23, #P_LO+16]
    cmp w9, w0
    csel w9, w9, w0, gt
    cmp w10, w1
    csel w10, w10, w1, gt
    cmp w11, w2
    csel w11, w11, w2, gt
    cmp w12, w3
    csel w12, w12, w3, lt
    cmp w13, w4
    csel w13, w13, w4, lt
    cmp w14, w5
    csel w14, w14, w5, lt
    cmp w9, w12
    ccmp w10, w13, #0, le
    ccmp w11, w14, #0, le
    b.gt 9f
    stp w9, w11, [sp]
    stp w12, w13, [sp, #8]
    str w14, [sp, #16]
    mov w27, w10
1:  ldr w26, [sp]
2:  ldr w28, [sp, #4]
3:  mov w1, w26
    mov w2, w27
    mov w3, w28
    blr x25
    ldr w9, [sp, #16]
    add w28, w28, #1
    cmp w28, w9
    b.le 3b
    ldr w9, [sp, #8]
    add w26, w26, #1
    cmp w26, w9
    b.le 2b
    ldr w9, [sp, #12]
    add w27, w27, #1
    cmp w27, w9
    b.le 1b
9:  LEAVE
; W::water of monument.rs
inwater:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    bl lget
    INSET 0, wet
    b.ne 9f
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    ldr w9, [x23, #P_Y0]
    add w9, w9, w2
    ldr x10, [x19, #SW_WG]
    ldr w10, [x10, #WG_SEA]
    mov w4, #S_water
    mov w11, #S_air
    cmp w9, w10
    csel w4, w11, w4, ge
    bl lput
9:  ldp x29, x30, [sp], #32
    ret
; W::fill_only
inonly:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    bl lget
    PST 9, water
    cmp w0, w9
    b.ne 9f
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    mov w4, w24
    bl lput
9:  ldp x29, x30, [sp], #32
    ret

; ---- what the tables call: w1 to w5 are the arguments

c_dopen:
    mov w6, #0
    b 1f
c_dgrates:
    mov w6, #2
    b 1f
c_door:
    ldrb w6, [x20, #PW_DOOR]
1:  cbnz w6, 2f
    mov w0, w1
    mov w1, w2
    mov w2, w3
    add w3, w0, #2
    add w4, w1, #2
    mov w5, w2
    b airbox
2:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    stp w1, w2, [x23, #P_O]
    str w3, [x23, #P_O+8]
    ADR x0, pt_door_wood
    ADR x9, pt_door_grates
    cmp w6, #2
    csel x0, x9, x0, eq
    ADR x9, pt_door_iron
    csel x0, x9, x0, hi
    bl run
    OFS0
    ldp x29, x30, [sp], #16
    ret

c_maybe:
    and w4, w4, #0xff
    FCONST s0, w9, 0x3dcccccd       ; 0.1
    b maybe
c_webs7:                            ; the library's
    mov w0, #2
    mov w1, #1
    mov w2, #1
    mov w3, #11
    mov w4, #4
    mov w5, #13
    mov w6, #S_web
    mov w8, #0
    FCONST s0, w9, 0x3d8f5c29       ; 0.07
    b mbox
c_once:
    ldrb w9, [x20, #PW_ONCE]
    cbnz w9, Lret
    INCHUNK Lret
    mov w9, #1
    strb w9, [x20, #PW_ONCE]
    b chest
Lret:
    ret
c_needed:
    ldrb w9, [x20, #PW_FLAGS]
    cbz w9, Lret
    INCHUNK Lret
    strb wzr, [x20, #PW_FLAGS]
    mov w4, #LT_fortress
    b chest
c_blaze:
    ldrb w9, [x20, #PW_ONCE]
    cbnz w9, Lret
    INCHUNK Lret
    mov w9, #1
    strb w9, [x20, #PW_ONCE]
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl wpos
    CSTR x4, "minecraft:blaze"
    bl mobspawner
    ldp x29, x30, [sp], #16
    ret

c_portal:                           ; the ring of the portal room and its silverfish
    ENTER 16
    mov w24, #0
    mov w25, #0                     ; eyes
    FCONST s8, w9, 0x3f666666       ; 0.9
1:  RFLOAT
    fcmp s0, s8
    cset w9, gt
    lsl w9, w9, w24
    orr w25, w25, w9
    add w24, w24, #1
    cmp w24, #12
    b.ne 1b
    mov w24, #0
2:  ADR x9, ringxz
    add x9, x9, w24, uxtw #1
    ldrb w1, [x9]
    ldrb w3, [x9, #1]
    mov w2, #3
    mov w9, #3
    udiv w9, w24, w9
    lsr w10, w25, w24
    and w10, w10, #1
    add w4, w10, w9, lsl #1
    add w4, w4, #S_ringn
    bl lput
    add w24, w24, #1
    cmp w24, #12
    b.ne 2b
    mov w9, #0xfff
    cmp w25, w9
    b.ne 3f
    BOX 4,3,9, 6,3,11, endportal, endportal
3:  ldrb w9, [x20, #PW_ONCE]
    cbnz w9, 9f
    mov w1, #5
    mov w2, #3
    mov w3, #6
    INCHUNK 9f
    mov w9, #1
    strb w9, [x20, #PW_ONCE]
    bl wpos
    CSTR x4, "minecraft:silverfish"
    bl mobspawner
9:  LEAVE
.section __TEXT,__const
ringxz: .byte 4,8, 5,8, 6,8, 4,12, 5,12, 6,12, 3,9, 3,10, 3,11, 7,9, 7,10, 7,11
.text

; grbool(x0 GR*) -> w0
grbool:
    ldr w9, [x0, #GR_KIND]
    cbnz w9, 1f
    b _xr_bool
1:  b _lr_bool

; the jungle temple's chests and dispensers, once each: bits of PS_A
c_tchest:
    mov w5, w4
    mov w4, #-1
c_trap:
    ENTER
    ldrb w24, [x20, #PS_A]
    lsr w9, w24, w5
    tbnz w9, #0, 9f
    mov w25, w5
    tbnz w4, #31, 1f
    mov w5, #LT_jtrap
    bl dispenser
    b 2f
1:  mov w4, #LT_jungle
    bl chest
2:  lsl w0, w0, w25
    orr w24, w24, w0
    strb w24, [x20, #PS_A]
9:  LEAVE

c_dchests:                          ; the desert pyramid's four
    ENTER
    mov w24, #0
1:  ldrb w25, [x20, #PS_A]
    lsr w9, w25, w24
    tbnz w9, #0, 2f
    ADR x9, nesw
    ldrb w9, [x9, x24]
    ADR x10, dirs
    add x10, x10, x9, lsl #2
    ldrsb w1, [x10]
    ldrsb w3, [x10, #2]
    mov w9, #10
    add w1, w9, w1, lsl #1
    add w3, w9, w3, lsl #1
    mov w2, #-11
    mov w4, #LT_desert
    bl chest
    lsl w0, w0, w24
    orr w25, w25, w0
    strb w25, [x20, #PS_A]
2:  add w24, w24, #1
    cmp w24, #4
    b.ne 1b
    LEAVE
c_dvariant:
    ENTER
    add x0, x21, #DW_LRND
    bl grbool
    cmp w0, #0
    mov w9, #S_sand
    mov w10, #S_sandstone
    csel w4, w9, w10, ne
    csel w24, w10, w9, ne
    mov w1, #15
    mov w2, #-1
    mov w3, #17
    bl lput
    mov w1, #16
    mov w2, #-1
    mov w3, #17
    mov w4, w24
    bl lput
    LEAVE
c_dfloor:
    ENTER
    FCONST s8, w9, 0x3ea8f5c3       ; 0.33
    mov w24, #14
1:  mov w25, #11
2:  add x0, x21, #DW_LRND
    bl _gr_float
    fcmp s0, s8
    mov w9, #S_sand
    mov w10, #S_sandstone
    csel w4, w10, w9, mi
    mov w1, w24
    mov w2, #0
    mov w3, w25
    bl lput
    add w25, w25, #1
    cmp w25, #16
    b.ne 2b
    add w24, w24, #1
    cmp w24, #19
    b.ne 1b
    LEAVE

c_pillar:                           ; bit 33: a room with a pillar
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    RFLOAT
    ldp x29, x30, [sp], #16
    fmov s1, #0.5
    fcmp s0, s1
    b.mi Lret
    ldr x9, [x23, #P_COND]
    tst w9, #3
    b.ne Lret
    and w10, w9, #0x3c
    sub w11, w10, #1
    tst w10, w11
    b.eq Lret                       ; one opening or none
    orr x9, x9, #1 << 33
    str x9, [x23, #P_COND]
    ret
c_sponge:
    ENTER
    mov w24, #1
1:  mov w25, #1
2:  RINT 3
    cbz w0, 3f
    RINT 4
    cmp w0, #0
    mov w1, #2
    cinc w1, w1, ne
    mov w0, w24
    mov w2, w25
    mov w3, w24
    mov w4, #3
    mov w5, w25
    mov w6, #S_wetsponge
    bl gbox1
3:  add w25, w25, #1
    cmp w25, #7
    b.ne 2b
    add w24, w24, #1
    cmp w24, #7
    b.ne 1b
    LEAVE
c_elder:
    INCHUNK Lret
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl wpos
    CSTR x4, "minecraft:elder_guardian"
    mov w5, #3
    bl mob
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- strongholds and fortresses: rooms that grow from
; doors (stronghold.rs, fortress.rs). Both are the same machine over other lists.

.set WK_START, 0
.set WK_STRAIGHT, 1
.set WK_PRISON, 2
.set WK_LEFT, 3
.set WK_RIGHT, 4
.set WK_ROOM, 5
.set WK_SSTAIRS, 6
.set WK_STAIRS, 7
.set WK_FIVE, 8
.set WK_CHEST, 9
.set WK_LIBRARY, 10
.set WK_PORTAL, 11
.set WK_FILLER, 12
.set WF_START, 13
.set WF_BRIDGE, 14
.set WF_CROSS, 15
.set WF_ROOM, 16
.set WF_STAIRS, 17
.set WF_THRONE, 18
.set WF_CASTLE, 19
.set WF_STALK, 20
.set WF_CORR, 21
.set WF_CCROSS, 22
.set WF_RIGHT, 23
.set WF_LEFT, 24
.set WF_CSTAIRS, 25
.set WF_BALCONY, 26
.set WF_END, 27

; WB: a warren being laid out
.set WL_BYTES, 104          ; u32 entries, u32 0, then per entry: kind, weight, most of them, how many, 1 may follow itself,
                            ; depth it must exceed, 0, 0
.set WB_LISTS, 0
.set WB_BOX, 2*WL_BYTES     ; i32[6] of the piece whose children are made
.set WB_ORI, WB_BOX + 24
.set WB_DEPTH, WB_ORI + 4
.set WB_FOOT, WB_DEPTH + 4  ; i32[3] where a new one begins
.set WB_DIR, WB_FOOT + 12
.set WB_ND, WB_DIR + 4      ; its depth
.set WB_PREV, WB_ND + 4     ; kind made last
.set WB_IMPOSED, WB_PREV + 4
.set WB_PORTAL, WB_IMPOSED + 4
.set WB_NPEND, WB_PORTAL + 4
.set WB_FORT, WB_NPEND + 4
.set WB_PEND, WB_FORT + 4   ; u16[MAXPEND] pieces whose children are to come
.set MAXPEND, 2048
.set WB_BYTES, (WB_PEND + 2*MAXPEND + 15) & ~15

.section __TEXT,__const
.macro WLIST n
    .long \n, 0
.endm
.macro WL kind, weight, max, inrow=0, deeper=0
    .byte \kind, \weight, \max, 0, \inrow, \deeper, 0, 0
.endm
.p2align 2
wlstrong:
    WLIST 11
    WL WK_STRAIGHT, 40, 0
    WL WK_PRISON, 5, 5
    WL WK_LEFT, 20, 0
    WL WK_RIGHT, 20, 0
    WL WK_ROOM, 10, 6
    WL WK_SSTAIRS, 5, 5
    WL WK_STAIRS, 5, 5
    WL WK_FIVE, 5, 4
    WL WK_CHEST, 5, 4
    WL WK_LIBRARY, 10, 2, 0, 4
    WL WK_PORTAL, 20, 1, 0, 5
    .fill 8, 1, 0
wlfort:
    WLIST 6
    WL WF_BRIDGE, 30, 0, 1
    WL WF_CROSS, 10, 4
    WL WF_ROOM, 10, 4
    WL WF_STAIRS, 10, 3
    WL WF_THRONE, 5, 2
    WL WF_CASTLE, 5, 1
    .fill 48, 1, 0
    WLIST 7
    WL WF_CORR, 25, 0, 1
    WL WF_CCROSS, 15, 5
    WL WF_RIGHT, 5, 10
    WL WF_LEFT, 5, 10
    WL WF_CSTAIRS, 10, 3, 1
    WL WF_BALCONY, 7, 2
    WL WF_STALK, 5, 2
    .fill 40, 1, 0
; box in front of the foot: least and greatest offset across, y from and to, length - 1 (create's offsets and sizes)
.macro WSIZE ox, oy, w, h, d
    .byte \ox, \ox + \w - 1, \oy, \oy + \h - 1, \d - 1, 0, 0, 0
.endm
wsizes:
    WSIZE 0, 0, 1, 1, 1
    WSIZE -1, -1, 5, 5, 7
    WSIZE -1, -1, 9, 5, 11
    WSIZE -1, -1, 5, 5, 5
    WSIZE -1, -1, 5, 5, 5
    WSIZE -4, -1, 11, 7, 11
    WSIZE -1, -7, 5, 11, 8
    WSIZE -1, -7, 5, 11, 5
    WSIZE -4, -3, 10, 9, 11
    WSIZE -1, -1, 5, 5, 7
    WSIZE -4, -1, 14, 11, 15
    WSIZE -4, -1, 11, 8, 16
    WSIZE -1, -1, 5, 5, 4
    WSIZE 0, 0, 1, 1, 1
    WSIZE -1, -3, 5, 10, 19
    WSIZE -8, -3, 19, 10, 19
    WSIZE -2, 0, 7, 9, 7
    WSIZE -2, 0, 7, 11, 7
    WSIZE -2, 0, 7, 8, 9
    WSIZE -5, -3, 13, 14, 13
    WSIZE -5, -3, 13, 14, 13
    WSIZE -1, 0, 5, 7, 5
    WSIZE -1, 0, 5, 7, 5
    WSIZE -1, 0, 5, 7, 5
    WSIZE -1, 0, 5, 7, 5
    WSIZE -1, -7, 5, 14, 10
    WSIZE -3, 0, 9, 7, 9
    WSIZE -1, -3, 5, 10, 8

; the doors of a room: where, the flag it needs + 1 or 0, offset across, offset up, list
.set WO_FORWARD, 0
.set WO_LEFT, 1
.set WO_RIGHT, 2
.set WO_TLEFT, 3            ; left when the room looks north or east, right otherwise
.set WO_TRIGHT, 4
.set WV_A, 99               ; 5 when it looks west or north, 3 otherwise
.set WV_B, 98               ; the other way round
.set WV_C, 97               ; 5 when it looks west or north, 1 otherwise
.macro WO what, flag, across, up, list=0
    .byte WO_\what, \flag, \across, \up, \list
.endm
Lwkids:
    .byte Lwk_one - Lwkids, Lwk_straight - Lwkids, Lwk_one - Lwkids, Lwk_left - Lwkids, Lwk_right - Lwkids, Lwk_room - Lwkids
    .byte Lwk_one - Lwkids, Lwk_one - Lwkids, Lwk_five - Lwkids, Lwk_one - Lwkids, Lwk_none - Lwkids, Lwk_none - Lwkids, Lwk_none - Lwkids
    .byte Lwk_fcross - Lwkids, Lwk_fbridge - Lwkids, Lwk_fcross - Lwkids, Lwk_froom - Lwkids, Lwk_fstairs - Lwkids, Lwk_none - Lwkids
    .byte Lwk_fcastle - Lwkids, Lwk_fstalk - Lwkids, Lwk_fcorr - Lwkids, Lwk_fccross - Lwkids, Lwk_fright - Lwkids, Lwk_fleft - Lwkids
    .byte Lwk_fcorr - Lwkids, Lwk_fbalcony - Lwkids, Lwk_none - Lwkids
Lwk_one:
    WO FORWARD, 0, 1, 1
Lwk_none:
    .byte 255
Lwk_straight:
    WO FORWARD, 0, 1, 1
    WO LEFT, 1, 2, 1
    WO RIGHT, 2, 2, 1
    .byte 255
Lwk_five:
    WO FORWARD, 0, 5, 1
    WO LEFT, 1, 1, WV_A
    WO LEFT, 2, 7, WV_B
    WO RIGHT, 3, 1, WV_A
    WO RIGHT, 4, 7, WV_B
    .byte 255
Lwk_left:
    WO TLEFT, 0, 1, 1
    .byte 255
Lwk_right:
    WO TRIGHT, 0, 1, 1
    .byte 255
Lwk_room:
    WO FORWARD, 0, 4, 1
    WO LEFT, 0, 4, 1
    WO RIGHT, 0, 4, 1
    .byte 255
Lwk_fcross:
    WO FORWARD, 0, 8, 3
    WO LEFT, 0, 8, 3
    WO RIGHT, 0, 8, 3
    .byte 255
Lwk_fbridge:
    WO FORWARD, 0, 1, 3
    .byte 255
Lwk_fcorr:
    WO FORWARD, 0, 1, 0, 1
    .byte 255
Lwk_fbalcony:
    WO LEFT, 0, WV_C, 0, 2
    WO RIGHT, 0, WV_C, 0, 2
    .byte 255
Lwk_fcastle:
    WO FORWARD, 0, 5, 3, 1
    .byte 255
Lwk_fccross:
    WO FORWARD, 0, 1, 0, 1
    WO LEFT, 0, 1, 0, 1
    WO RIGHT, 0, 1, 0, 1
    .byte 255
Lwk_fleft:
    WO LEFT, 0, 1, 0, 1
    .byte 255
Lwk_fright:
    WO RIGHT, 0, 1, 0, 1
    .byte 255
Lwk_fstalk:
    WO FORWARD, 0, 5, 3, 1
    WO FORWARD, 0, 5, 11, 1
    .byte 255
Lwk_froom:
    WO FORWARD, 0, 2, 0
    WO LEFT, 0, 2, 0
    WO RIGHT, 0, 2, 0
    .byte 255
Lwk_fstairs:
    WO RIGHT, 0, 2, 6
    .byte 255
.text

; x19 = SW, x28 = WB in all of these.
; wnew(w0 WK_*, x1 i32 box[6]) -> x0 PI*: a piece at the end of the list
wnew:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    mov x0, x19
    bl _sg_piece
    ldp x9, x10, [sp, #16]
    ldr q0, [x10]
    ldr d1, [x10, #16]
    str q0, [x0, #PI_BOX]
    str d1, [x0, #PI_BOX+16]
    mov w11, #PK_STRONG
    cmp w9, #WF_START
    cinc w11, w11, hs               ; PK_FORT
    strb w11, [x0, #PI_KIND]
    strb w9, [x0, #PW_KIND]
    ldr w11, [x28, #WB_DIR]
    strb w11, [x0, #PI_ORI]
    ldr w11, [x28, #WB_ND]
    str w11, [x0, #PI_DEPTH]
    ldp x29, x30, [sp], #32
    ret

; wfront(x0 out, w4 length - 1, w5 y to, x9 WSIZE*): orient_box at WB_FOOT. Leaf but for msbox
wfront:
    mov w7, w5
    mov w5, w4
    ldrsb w6, [x9, #2]
    ldrh w8, [x9]
    ldp w1, w2, [x28, #WB_FOOT]
    ldr w3, [x28, #WB_FOOT+8]
    ldr w4, [x28, #WB_DIR]
    b msbox

; wcreate(w0 WK_*) -> w0 1: the piece fits at WB_FOOT and is the last of the list now
wcreate:
    ENTER 32
    mov w24, w0
    ADR x25, wsizes
    add x25, x25, w0, uxtw #3
    ldrsb w26, [x25, #3]
1:  mov x0, sp
    ldrb w4, [x25, #4]
    mov w5, w26
    mov x9, x25
    bl wfront
    ldr w9, [sp, #4]
    cmp w9, #10
    b.le 8f
    mov x0, sp
    bl hits
    cbnz x0, 2f
    mov w0, w24
    mov x1, sp
    bl wnew
    mov x20, x0
    b 3f
2:  cmp w24, #WK_LIBRARY            ; a lower one may still fit
    b.ne 8f
    cmp w26, #4
    b.eq 8f
    mov w26, #4
    b 1b
3:  cmp w24, #WF_START
    b.hs 6f
    cmp w24, #WK_PORTAL
    b.eq 7f
    LINT 5
    subs w9, w0, #1                 ; 2, 3, 4 have doors
    csel w9, wzr, w9, lt
    strb w9, [x20, #PW_DOOR]
    cmp w24, #WK_STRAIGHT
    b.ne 4f
    LINT 2
    eor w25, w0, #1
    LINT 2
    eor w0, w0, #1
    orr w25, w25, w0, lsl #1
    b 5f
4:  cmp w24, #WK_ROOM
    b.ne 4f
    LINT 5
    str w0, [x20, #PW_VALUE]
    b 7f
4:  cmp w24, #WK_LIBRARY
    b.ne 4f
    cmp w26, #4
    cset w25, ne
    b 5f
4:  cmp w24, #WK_FIVE
    b.ne 7f
    add x0, x19, #SW_LR
    bl _lr_bool
    mov w25, w0
    add x0, x19, #SW_LR
    bl _lr_bool
    orr w25, w25, w0, lsl #1
    add x0, x19, #SW_LR
    bl _lr_bool
    orr w25, w25, w0, lsl #2
    LINT 3
    cmp w0, #0
    cset w0, ne
    orr w25, w25, w0, lsl #3
5:  strb w25, [x20, #PW_FLAGS]
    b 7f
6:  cmp w24, #WF_END
    b.ne 6f
    add x0, x19, #SW_LR
    bl _lr_int
    str w0, [x20, #PW_VALUE]
    b 7f
6:  cmp w24, #WF_RIGHT
    b.eq 6f
    cmp w24, #WF_LEFT
    b.ne 7f
6:  LINT 3
    cmp w0, #0
    cset w25, eq
    b 5b
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; wpick(w0 list) -> w0 1 a room of the list was made, 0 none fits, -1 the list is used up
wpick:
    ENTER
    mov w9, #WL_BYTES
    umaddl x24, w0, w9, x28
    ldr w9, [x24]
    add x10, x24, #8
    mov w26, #0                     ; all weights
    mov w11, #0
1:  cbz w9, 2f
    ldrb w12, [x10, #1]
    add w26, w26, w12
    ldrb w12, [x10, #2]
    ldrb w13, [x10, #3]
    cmp w13, w12
    cinc w11, w11, lo
    add x10, x10, #8
    sub w9, w9, #1
    b 1b
2:  cbz w11, 8f
    mov w27, #5
Lwp_try:
    add x0, x19, #SW_LR
    mov w1, w26
    bl _lr_bound
    mov w23, w0
    add x22, x24, #8
    mov w21, #0
1:  ldr w9, [x24]
    cmp w21, w9
    b.hs Lwp_next
    ldrb w9, [x22, #1]
    subs w23, w23, w9
    b.ge 4f
    ldrb w10, [x22, #2]
    ldrb w11, [x22, #3]
    cbz w10, 2f
    cmp w11, w10
    b.hs Lwp_next
2:  ldrb w9, [x22, #5]
    ldr w10, [x28, #WB_ND]
    cmp w10, w9
    b.le Lwp_next
    ldrb w0, [x22]
    ldr w9, [x28, #WB_PREV]
    cmp w9, w0
    b.ne 3f
    ldrb w9, [x22, #4]
    cbz w9, Lwp_next
3:  bl wcreate
    cbnz w0, 5f
4:  add x22, x22, #8
    add w21, w21, #1
    b 1b
Lwp_next:
    subs w27, w27, #1
    b.ne Lwp_try
    mov w0, #0
    LEAVE
5:  ldrb w9, [x22]
    str w9, [x28, #WB_PREV]
    ldrb w10, [x22, #2]
    ldrb w11, [x22, #3]
    add w11, w11, #1
    strb w11, [x22, #3]
    cbz w10, 7f
    cmp w11, w10
    b.lo 7f
    ldr w9, [x24]                   ; enough of it
    sub w9, w9, #1
    str w9, [x24]
6:  cmp w21, w9
    b.hs 7f
    ldr x10, [x22, #8]
    str x10, [x22], #8
    add w21, w21, #1
    b 6b
7:  mov w0, #1
    LEAVE
8:  mov w0, #-1
    LEAVE

; wfill() -> w0 1: a short way to the piece behind the door (FillerCorridor of piece_from_small_door)
wfill:
    ENTER 32
    ADR x25, wsizes + 8*WK_FILLER
    mov x0, sp
    mov w4, #3
    mov w5, #3
    mov x9, x25
    bl wfront
    mov x0, sp
    bl hits
    cbz x0, 9f
    ldr w9, [x0, #PI_BOX+4]
    ldr w10, [sp, #4]
    cmp w9, w10
    b.ne 9f
    mov x24, x0
    mov w26, #2                     ; length
1:  mov x0, sp
    sub w4, w26, #1
    mov w5, #3
    mov x9, x25
    bl wfront
    ldp w9, w10, [sp]
    ldp w11, w12, [sp, #8]
    ldp w13, w14, [sp, #16]
    ldp w1, w2, [x24, #PI_BOX]
    ldp w3, w4, [x24, #PI_BOX+8]
    ldp w5, w6, [x24, #PI_BOX+16]
    cmp w12, w1
    ccmp w9, w4, #0, ge
    ccmp w14, w3, #8, le
    b.lt 2f
    cmp w11, w6
    b.gt 2f
    cmp w13, w2
    b.lt 2f
    cmp w10, w5
    b.gt 2f
    subs w26, w26, #1
    b.ne 1b
9:  mov w0, #0
    LEAVE
2:  mov x0, sp
    mov w4, w26
    mov w5, #3
    mov x9, x25
    bl wfront
    ldr w9, [sp, #4]
    cmp w9, #1
    b.le 9b
    mov w0, #WK_FILLER
    mov x1, sp
    bl wnew
    add w9, w26, #1
    str w9, [x0, #PW_VALUE]
    mov w0, #1
    LEAVE

; wadd(w0 list): what grows at WB_FOOT towards WB_DIR
wadd:
    ENTER
    mov w24, w0
    ldr w25, [x28, #WB_FORT]
    ldr w9, [x28, #WB_DEPTH]
    cbnz w25, 1f
    cmp w9, #50
    b.gt 9f
1:  add w9, w9, #1
    str w9, [x28, #WB_ND]
    ldr x10, [x19, #SW_PC]
    ldr w11, [x10, #PI_BOX]
    ldr w12, [x10, #PI_BOX+8]
    ldr w13, [x28, #WB_FOOT]
    ldr w14, [x28, #WB_FOOT+8]
    subs w11, w13, w11
    cneg w11, w11, lt
    subs w12, w14, w12
    cneg w12, w12, lt
    cmp w11, w12
    csel w11, w11, w12, gt
    cmp w11, #112
    b.gt 5f
    cbnz w25, 3f
    ; stronghold
    ldr w0, [x28, #WB_IMPOSED]
    cbz w0, 2f
    str wzr, [x28, #WB_IMPOSED]
    bl wcreate
    cbnz w0, 8f
2:  mov w0, #0
    bl wpick
    tbnz w0, #31, 9f
    cbnz w0, 8f
    bl wfill
    cbnz w0, 8f
9:  LEAVE
3:  cmp w9, #30
    b.gt 4f
    mov w0, w24
    bl wpick
    cmp w0, #1
    b.eq 8f
4:  mov w0, #WF_END
    bl wcreate
    cbz w0, 9b
8:  ldr w9, [x28, #WB_NPEND]
    cmp w9, #MAXPEND
    b.hs 9b
    ldr w10, [x19, #SW_NPC]
    sub w10, w10, #1
    add x11, x28, #WB_PEND
    strh w10, [x11, w9, uxtw #1]
    add w9, w9, #1
    str w9, [x28, #WB_NPEND]
    LEAVE
5:  cbz w25, 9b
    mov w0, #WF_END                 ; too far out: made and forgotten, but its seed is drawn
    bl wcreate
    ldr w9, [x19, #SW_NPC]
    sub w9, w9, w0
    str w9, [x19, #SW_NPC]
    LEAVE

; wchildren(w0 number of a piece): add_children
wchildren:
    ENTER
    ldr x9, [x19, #SW_PC]
    mov w0, w0
    add x9, x9, x0, lsl #7
    ldr q0, [x9, #PI_BOX]
    ldr d1, [x9, #PI_BOX+16]
    add x10, x28, #WB_BOX
    str q0, [x10]
    str d1, [x10, #16]
    ldrb w25, [x9, #PI_ORI]
    ldr w10, [x9, #PI_DEPTH]
    stp w25, w10, [x28, #WB_ORI]
    ldrb w24, [x9, #PW_FLAGS]
    ldrb w26, [x9, #PW_KIND]
    cbnz w26, 1f
    mov w9, #WK_FIVE
    str w9, [x28, #WB_IMPOSED]
1:  cmp w26, #WK_PORTAL
    b.ne 2f
    mov w9, #1
    str w9, [x28, #WB_PORTAL]
2:  ADR x20, Lwkids
    ldrb w9, [x20, w26, uxtw]
    add x20, x20, x9
Lwc_next:
    ldrb w9, [x20]
    cmp w9, #255
    b.eq Lwc_end
    ldrb w10, [x20, #1]
    cbz w10, 1f
    sub w10, w10, #1
    lsr w10, w24, w10
    tbz w10, #0, Lwc_skip
1:  ldrb w21, [x20, #2]             ; across
    ldrb w22, [x20, #3]             ; up
    cmp w25, #2                     ; looks north or west
    ccmp w25, #4, #4, ne
    mov w10, #5
    mov w11, #3
    mov w12, #1
    csel w13, w10, w11, eq
    csel w14, w11, w10, eq
    csel w15, w10, w12, eq
    cmp w22, #WV_A
    csel w22, w13, w22, eq
    cmp w22, #WV_B
    csel w22, w14, w22, eq
    cmp w21, #WV_C
    csel w21, w15, w21, eq
    ; direction of the new one
    mov w23, w25
    cbz w9, 3f
    cmp w9, #WO_TLEFT
    b.lo 2f
    cmp w25, #2
    ccmp w25, #5, #4, ne
    cset w10, ne                    ; 1: a left turn goes right
    cmp w9, #WO_TLEFT
    cset w11, ne
    eor w9, w10, w11
    add w9, w9, #1
2:  cmp w25, #4                     ; WO_LEFT: west or north. WO_RIGHT: east or south
    mov w10, #3
    mov w11, #1
    csel w10, w10, w11, lo
    add w23, w10, w9
3:  add x10, x28, #WB_BOX
    ldp w1, w2, [x10]
    ldp w3, w4, [x10, #8]
    ldr w5, [x10, #20]
    add w2, w2, w22
    cmp w23, #4
    b.hs 4f
    add w1, w1, w21                 ; north or south
    sub w3, w3, #1
    add w5, w5, #1
    cmp w23, #3
    csel w3, w5, w3, eq
    b 5f
4:  add w3, w3, w21
    sub w1, w1, #1
    add w4, w4, #1
    cmp w23, #5
    csel w1, w4, w1, eq
5:  stp w1, w2, [x28, #WB_FOOT]
    str w3, [x28, #WB_FOOT+8]
    str w23, [x28, #WB_DIR]
    ldrb w27, [x20, #4]
    cmp w27, #2
    b.ne 6f
    LINT 8
    cmp w0, #0
    cset w27, ne
6:  mov w0, w27
    bl wadd
Lwc_skip:
    add x20, x20, #5
    b Lwc_next
Lwc_end:
    LEAVE

; warren(w0 WK_START or WF_START, w1 width, w2 height): all pieces. w24, w25 = corner of the chunk
warren:
    ENTER 32
    mov w26, w0
    stp w24, w25, [sp]
    add w9, w24, #2
    mov w10, #64
    add w11, w25, #2
    add w12, w9, w1
    sub w12, w12, #1
    add w13, w2, #63
    add w14, w11, w1
    sub w14, w14, #1
    stp w9, w10, [sp]
    stp w11, w12, [sp, #8]
    stp w13, w14, [sp, #16]
    cmp w26, #WF_START
    ADR x9, wlstrong
    ADR x10, wlfort
    csel x9, x10, x9, eq
    cset w10, eq
    str w10, [x28, #WB_FORT]
    mov w10, #2*WL_BYTES
    mov w11, #0
    cbnz w26, 1f
    mov w10, #WL_BYTES
1:  ldr x12, [x9, x11]
    str x12, [x28, x11]
    add w11, w11, #8
    cmp w11, w10
    b.ne 1b
    mov w9, #255
    str w9, [x28, #WB_PREV]
    str wzr, [x28, #WB_IMPOSED]
    str wzr, [x28, #WB_PORTAL]
    str wzr, [x28, #WB_NPEND]
    str wzr, [x28, #WB_ND]
    str wzr, [x19, #SW_NPC]
    LINT 4
    ADR x9, nesw
    ldrb w9, [x9, x0]
    str w9, [x28, #WB_DIR]
    mov w0, w26
    mov x1, sp
    bl wnew
    mov w9, #1
    strb w9, [x0, #PW_FLAGS]
    mov w0, #0
    bl wchildren
2:  ldr w20, [x28, #WB_NPEND]
    cbz w20, 9f
    add x0, x19, #SW_LR
    mov w1, w20
    bl _lr_bound
    add x9, x28, #WB_PEND
    add x9, x9, w0, uxtw #1
    ldrh w10, [x9]
    sub w20, w20, #1
    str w20, [x28, #WB_NPEND]
3:  cmp w0, w20
    b.hs 4f
    ldrh w11, [x9, #2]
    strh w11, [x9], #2
    add w0, w0, #1
    b 3b
4:  mov w0, w10
    bl wchildren
    b 2b
9:  LEAVE

Lst_strong:
    bl strong
    mov w1, w24
    mov w2, #0
    mov w3, w25
    b Lst_at
strong:
    ENTER WB_BYTES
    mov x28, sp
    mov x27, #0
1:  add x0, x19, #SW_LR
    ldr x9, [x19, #SW_WG]
    ldr x1, [x9, #WG_SEED]
    add x1, x1, x27
    ldp w2, w3, [x19, #SW_CX]
    bl _sg_large_seed
    add x27, x27, #1
    mov w0, #WK_START
    mov w1, #5
    mov w2, #11
    bl warren
    bl bounds
    mov w20, w4                     ; highest
    ldr x9, [x19, #SW_WG]
    ldr w10, [x9, #WG_SEA]
    ldr w11, [x9, #WG_MINY]
    sub w10, w10, #10
    sub w21, w4, w1
    add w21, w21, #2
    add w21, w21, w11
    subs w1, w10, w21
    b.le 2f
    add x0, x19, #SW_LR
    bl _lr_bound
    add w21, w21, w0
2:  sub w0, w21, w20
    bl lift
    ldr w9, [x28, #WB_PORTAL]
    cbz w9, 1b                      ; no stronghold without its portal
    LEAVE

Lst_fort:
    bl fort
    mov w1, w24
    mov w2, #64
    mov w3, w25
    b Lst_at
fort:
    ENTER WB_BYTES
    mov x28, sp
    mov w0, #WF_START
    mov w1, #19
    mov w2, #10
    bl warren
    bl bounds
    mov w20, w1                     ; lowest
    sub w9, w4, w1
    mov w10, #22
    sub w1, w10, w9                 ; 70 - 48 + 1 - height
    mov w21, #48
    cmp w1, #1
    b.le 1f
    add x0, x19, #SW_LR
    bl _lr_bound
    add w21, w0, #48
1:  sub w0, w21, w20
    bl lift
    LEAVE

; ---- placing

; smooth(w0 on the shell) -> w0 S_*: the stronghold's bricks
smooth:
    cbnz w0, 1f
    mov w0, #S_cave
    ret
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    RFLOAT
    ldp x29, x30, [sp], #16
    mov w0, #S_crackedbricks
    FCONST s1, w9, 0x3e4ccccd       ; 0.2
    fcmp s0, s1
    b.mi 2f
    mov w0, #S_mossybricks
    fmov s1, #0.5
    fcmp s0, s1
    b.mi 2f
    mov w0, #S_infestedbricks
    FCONST s1, w9, 0x3f0ccccd       ; 0.55
    fcmp s0, s1
    b.mi 2f
    mov w0, #S_stone_bricks
2:  ret

; tabat(x0 offsets from themselves, w1 which) -> x0 table
tabat:
    ldrsw x9, [x0, w1, uxtw #2]
    add x0, x0, x9
    ret
.macro TABS names:vararg
    .irp n, \names
    .long pt_\n - Ltabs
    .endr
.endm
.section __TEXT,__const
.p2align 2
Ltabs:
    TABS sh_stairs, sh_straight, sh_prison, sh_turn, sh_turn, sh_room, sh_sstairs, sh_stairs, sh_five, sh_chest, sh_library, sh_portal, sh_filler
    TABS fo_cross, fo_bridge, fo_cross, fo_room, fo_stairs, fo_throne, fo_castle, fo_stalk, fo_corr, fo_ccross, fo_cright, fo_cleft, fo_cstairs, fo_balcony
Lmotabs:
    TABS mo_entry, mo_core, mo_doublex, mo_doublexy, mo_doubley, mo_doubleyz, mo_doublez, mo_simple0, mo_simple1, mo_simple2, mo_simpletop, mo_wing0, mo_wing1, mo_penthouse
.text

pl_strong:
    ENTER
    ldrb w24, [x20, #PW_KIND]
    ldrb w9, [x20, #PW_FLAGS]
    ldr w10, [x20, #PW_VALUE]
    cmp w24, #WK_LEFT
    b.eq 1f
    cmp w24, #WK_RIGHT
    b.ne 2f
1:  ldrb w11, [x20, #PI_ORI]        ; bit 0: open where x is small
    cmp w11, #2
    ccmp w11, #5, #4, ne
    cset w11, eq
    cmp w24, #WK_LEFT
    cset w12, ne
    eor w9, w11, w12
2:  mov w11, #1
    cmp w24, #WK_ROOM
    b.ne 3f
    add w10, w10, #4
    lsl w9, w11, w10
3:  cmp w24, #WK_FILLER
    b.ne 4f
    lsl w9, w11, w10
    sub w9, w9, #1
    lsl w9, w9, #4
4:  str x9, [x23, #P_COND]
    ADR x9, smooth
    str x9, [x23, #P_SEL]
    ADR x0, Ltabs
    ldrsw x9, [x0, w24, uxtw #2]
    add x0, x0, x9
    bl run
    LEAVE

pl_fort:
    ENTER GR_SIZE
    ldrb w24, [x20, #PW_KIND]
    cmp w24, #WF_END
    b.eq 1f
    str xzr, [x23, #P_COND]
    ADR x0, Ltabs
    ldrsw x9, [x0, w24, uxtw #2]
    add x0, x0, x9
    bl run
    LEAVE
.macro ENDBEAM bound                ; from z 0 to a drawn end at w24, w25
    mov x0, sp
    mov w1, #\bound
    bl _lr_bound
    mov w5, w0
    mov w0, w24
    mov w1, w25
    mov w2, #0
    mov w3, w24
    mov w4, w25
    mov w6, #S_nether_bricks
    bl gbox1
.endm
1:  mov x0, sp                      ; broken end of a bridge
    ldrsw x1, [x20, #PW_VALUE]
    bl _lr_seed
    mov w24, #0
2:  mov w25, #3
    ENDBEAM 8
    mov w25, #4
    ENDBEAM 8
    add w24, w24, #1
    cmp w24, #5
    b.ne 2b
    mov w25, #5
    mov w24, #0
    ENDBEAM 8
    mov w24, #4
    ENDBEAM 8
    mov w24, #0
    mov w25, #2
3:  ENDBEAM 5
    add w24, w24, #1
    cmp w24, #5
    b.ne 3b
    mov w24, #0
4:  mov w25, #0
    ENDBEAM 3
    mov w25, #1
    ENDBEAM 3
    add w24, w24, #1
    cmp w24, #5
    b.ne 4b
    LEAVE

; ---------------------------------------------------------------- desert pyramid and jungle temple (temple.rs)

; w26 = PK_*, w27, w28 = width and depth. The corner is w24, w25
Lst_desert:
    mov w26, #PK_DESERT
    mov w27, #21
    mov w28, #21
    b Lst_temple
Lst_jungle:
    mov w26, #PK_JUNGLE
    mov w27, #12
    mov w28, #15
Lst_temple:
    mov x0, x19
    add w1, w24, #8
    add w2, w25, #8
    ldr x9, [x19, #SW_WG]
    ldp w3, w4, [x9, #WG_DMINY]
    add w4, w4, w3
    sub w4, w4, #1
    sub w3, w3, #1
    bl _sg_column_ok
    cbz w0, Lst_no
    mov w1, w24
    mov w2, w25
    mov w3, w27
    mov w4, w28
    bl corners
    ldr x9, [x19, #SW_WG]
    ldr w9, [x9, #WG_SEA]
    cmp w0, w9
    b.lt Lst_no
    mov w0, w26
    mov w1, w27
    mov w3, w28
    cmp w26, #PK_DESERT
    mov w9, #15
    mov w10, #10
    csel w2, w9, w10, eq
    bl scattered
    mov x0, x19
    add w1, w24, #8
    add w2, w25, #8
    mov w3, #1
    bl _sg_height
    sub w0, w0, #1
    b Lst_mid

pl_desert:
    ENTER
    RINT 3
    neg w1, w0
    bl lowest
    str xzr, [x23, #P_COND]
    ADR x0, pt_te_desert
    bl run
    LEAVE

pl_jungle:
    ENTER
    mov w1, #0
    bl average
    cbz w0, 9f
    str xzr, [x23, #P_COND]
    ADR x9, cobble
    str x9, [x23, #P_SEL]
    ADR x0, pt_te_jungle
    bl run
9:  LEAVE
cobble:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    RFLOAT
    ldp x29, x30, [sp], #16
    FCONST s1, w9, 0x3ecccccd       ; 0.4
    fcmp s0, s1
    mov w0, #S_cobblestone
    mov w9, #S_mossy_cobblestone
    csel w0, w0, w9, mi
    ret

; susp(w1, w2, w3 world): suspicious sand with its loot
susp:
    INBOX Lret
    ENTER 160
    stp w1, w2, [sp, #144]
    str w3, [sp, #152]
    mov x0, x21
    PST 4, suspicious
    mov w5, #UPD_CLIENTS
    bl _sg_set
    mov x0, sp
    mov w1, #8
    CSTR x2, "id"
    bl _f2_ntag
    CSTR x1, "minecraft:brushable_block"
    bl _f2_nstr
    mov w1, #8
    CSTR x2, "LootTable"
    bl _f2_ntag
    CSTR x1, "minecraft:archaeology/desert_pyramid"
    bl _f2_nstr
    mov w1, #4
    CSTR x2, "LootTableSeed"
    bl _f2_ntag
    ldp w1, w2, [sp, #144]
    ldr w3, [sp, #152]
    and x9, x2, #0xfff              ; BlockPos::pack
    bfi x9, x3, #12, #26
    bfi x9, x1, #38, #26
    rev x9, x9
    str x9, [x0], #8
    strb wzr, [x0], #1
    mov x4, sp
    sub x5, x0, x4
    mov x0, x21
    bl _dc_be
    LEAVE

; posrnd(x0 GR out, w1, w2, w3 world): LegacyRandom::new(seed).fork_positional().at(..)
posrnd:
    ENTER GR_SIZE + 32
    mov x24, x0
    stp w1, w2, [sp, #GR_SIZE]
    str w3, [sp, #GR_SIZE+8]
    mov x0, x24
    ldr x9, [x19, #SW_WG]
    ldr x1, [x9, #WG_SEED]
    mov w2, #1
    bl _gr_seed
    mov x0, x24
    mov x1, sp
    bl _gr_fork
    mov x0, x24
    mov x1, sp
    ldp w2, w3, [sp, #GR_SIZE]
    ldr w4, [sp, #GR_SIZE+8]
    bl _pr_at
    LEAVE

; sands(): after_place of the desert pyramid x20. x23 = P of it
.set NSAND, 83
sands:
    ENTER GR_SIZE + (NSAND*12 + 15) / 16 * 16
    ldr w9, [x20, #PS_HPOS]
    tbnz w9, #31, 9f
    add x24, sp, #GR_SIZE           ; positions
    mov w25, #0
    mov w26, #-3
1:  mov w27, #14
2:  mov w28, #11
3:  bl Lsa_put
    add w28, w28, #1
    cmp w28, #16
    b.ne 3b
    add w27, w27, #1
    cmp w27, #19
    b.ne 2b
    add w26, w26, #1
    cbnz w26, 1b
    mov w26, #-3
4:  mov w27, #19
    mov w28, #13
    bl Lsa_put
    mov w27, #13
    bl Lsa_put
    mov w27, #16
    mov w28, #16
    bl Lsa_put
    mov w28, #10
    bl Lsa_put
    add w26, w26, #1
    cmn w26, #1
    b.ne 4b
    ; by y, z, x. None is there twice
    mov w9, #1
5:  mov w10, #12
    umaddl x11, w9, w10, x24
    ldp w1, w2, [x11]
    ldr w3, [x11, #8]
    mov w12, w9
6:  cbz w12, 7f
    ldp w4, w5, [x11, #-12]
    ldr w6, [x11, #-4]
    cmp w5, w2
    b.lt 7f
    b.gt 8f
    cmp w6, w3
    b.lt 7f
    b.gt 8f
    cmp w4, w1
    b.lt 7f
8:  stp w4, w5, [x11]
    str w6, [x11, #8]
    sub x11, x11, #12
    sub w12, w12, #1
    b 6b
7:  stp w1, w2, [x11]
    str w3, [x11, #8]
    add w9, w9, #1
    cmp w9, w25
    b.ne 5b
    ; one in the collapsed roof
    mov w1, #14
    mov w2, #0
    mov w3, #11
    bl wpos
    mov x0, sp
    bl posrnd
    mov x0, sp
    mov w1, #5
    bl _gr_bound
    add w27, w0, #14
    mov x0, sp
    mov w1, #5
    bl _gr_bound
    add w3, w0, #11
    mov w1, w27
    mov w2, #0
    bl wpos
    bl susp
    ; middle of the box (center)
    ldp w9, w10, [x20, #PI_BOX]
    ldp w11, w12, [x20, #PI_BOX+8]
    ldp w13, w14, [x20, #PI_BOX+16]
    sub w1, w12, w9
    sub w2, w13, w10
    sub w3, w14, w11
    add w1, w1, #1
    add w2, w2, #1
    add w3, w3, #1
    add w1, w9, w1, asr #1
    add w2, w10, w2, asr #1
    add w3, w11, w3, asr #1
    mov x0, sp
    bl posrnd
    mov w27, w25
1:  mov x0, sp
    mov w1, w27
    bl _gr_bound
    mov w10, #12
    umaddl x11, w0, w10, x24
    sub w9, w27, #1
    umaddl x12, w9, w10, x24
    ldr x1, [x11]
    ldr w2, [x11, #8]
    ldr x3, [x12]
    ldr w4, [x12, #8]
    str x3, [x11]
    str w4, [x11, #8]
    str x1, [x12]
    str w2, [x12, #8]
    sub w27, w27, #1
    cmp w27, #1
    b.hi 1b
    mov x0, sp
    mov w1, #3
    bl _gr_bound
    add w26, w0, #5
2:  ldp w1, w2, [x24]
    ldr w3, [x24, #8]
    add x24, x24, #12
    cmp w26, #0
    b.le 3f
    sub w26, w26, #1
    bl susp
    b 4f
3:  INBOX 4f
    mov x0, x21
    PST 4, sand
    mov w5, #UPD_CLIENTS
    bl _sg_set
4:  subs w25, w25, #1
    b.ne 2b
9:  LEAVE
Lsa_put:
    mov x15, x30
    mov w1, w27
    mov w2, w26
    mov w3, w28
    bl wpos
    mov w9, #12
    umaddl x9, w25, w9, x24
    stp w1, w2, [x9]
    str w3, [x9, #8]
    add w25, w25, #1
    ret x15

; ---------------------------------------------------------------- ocean monument (monument.rs)

; PI_D of its rooms, which are pieces of ours only: saves know the building alone
.set MR_KIND, PI_D          ; u8 number in Lmotabs
.set MR_COND, PI_D + 8      ; u64 conditions
.set MO_ENTRY, 0
.set MO_CORE, 1
.set MO_X, 2
.set MO_XY, 3
.set MO_Y, 4
.set MO_YZ, 5
.set MO_Z, 6
.set MO_SIMPLE, 7
.set MO_TOP, 10
.set MO_WING, 11
.set MO_PENT, 13

; MG: the grid of rooms. 0 to 45 in the order they are made, then roof, left, right
.set MO_ROOF, 46
.set MO_NROOM, 49
.set MG_P, 0                        ; P of the building, up to P_KEEP
.set MG_CONN, P_KEEP                ; u8[49][8] neighbour by direction, 255 none
.set MG_OPEN, MG_CONN + 49*8        ; u8[49] bits by direction
.set MG_IDX, MG_OPEN + 49           ; u8[49] y*25 + z*5 + x, or 255
.set MG_GRID, MG_IDX + 49           ; u8[75] room there, 255 none
.set MG_DEFS, MG_GRID + 75          ; u8[49]
.set MG_BYTES, (MG_DEFS + 49 + 15) & ~15

.section __TEXT,__const
mosize: .byte 1,1,1,0, 2,2,2,0, 2,1,1,0, 2,2,1,0, 1,2,1,0, 1,2,2,0, 1,1,2,0, 1,1,1,0, 1,1,1,0, 1,1,1,0, 1,1,1,0
moslots:                                    ; the way to the rooms of slots 1 to 3: direction, 255 none
    .byte 255,255,255,0, 255,255,255,0, 5,255,255,0, 5,1,1,0, 1,255,255,0, 2,1,1,0, 2,255,255,0
    .byte 255,255,255,0, 255,255,255,0, 255,255,255,0, 255,255,255,0
.text

Lst_monument:
    ; nothing but ocean around
    add w9, w24, #9
    add w10, w25, #9
    ldr x11, [x19, #SW_WG]
    ldr w11, [x11, #WG_SEA]
    sub w26, w10, #29               ; qz
    asr w26, w26, #2
    add w10, w10, #29
    asr w10, w10, #2
    stp w9, w10, [sp]
    str w11, [sp, #8]
1:  ldr w27, [sp]
    sub w27, w27, #29
    asr w27, w27, #2
2:  ldr w23, [sp, #8]
    sub w23, w23, #29
    asr w23, w23, #2
3:  mov x0, x19
    mov w1, w27
    mov w2, w23
    mov w3, w26
    bl _sg_biome
    add x9, x28, #SD_AROUND
    BITS x9, 0, 10, 11
    b.eq Lst_no
    ldr w9, [sp, #8]
    add w9, w9, #29
    add w23, w23, #1
    cmp w23, w9, asr #2
    b.le 3b
    ldr w9, [sp]
    add w9, w9, #29
    add w27, w27, #1
    cmp w27, w9, asr #2
    b.le 2b
    ldr w9, [sp, #4]
    add w26, w26, #1
    cmp w26, w9
    b.le 1b
    MIDDLE 2
    bl monument
    mov w0, w26
    b Lst_mid

; mgopen(w0 room, w1 direction) -> w0 1 it is open and what lies behind is not taken. x28 = MG, x27 = taken. Leaf.
mgfree:
    add x9, x28, #MG_OPEN
    ldrb w9, [x9, w0, uxtw]
    lsr w9, w9, w1
    tbz w9, #0, 1f
    add x9, x28, #MG_CONN
    add x9, x9, w0, uxtw #3
    ldrb w9, [x9, w1, uxtw]
    lsr x9, x27, x9
    eor w0, w9, #1
    and w0, w0, #1
    ret
1:  mov w0, #0
    ret
; mgconn(w0 room, w1 direction) -> w0 the neighbour, itself without one. Leaf.
mgconn:
    add x9, x28, #MG_CONN
    add x9, x9, w0, uxtw #3
    ldrb w9, [x9, w1, uxtw]
    cmp w9, #255
    csel w0, w0, w9, eq
    ret
; mglink(w0 room, w1 direction, w2 room). Leaf.
mglink:
    add x9, x28, #MG_CONN
    add x10, x9, w0, uxtw #3
    strb w2, [x10, w1, uxtw]
    add x10, x9, w2, uxtw #3
    eor w11, w1, #1
    strb w0, [x10, w11, uxtw]
    ret
; mgsource(w0 room) -> w0 1 the entrance can be reached from it. Leaf. x26 = 1 << entrance
mgsource:
    mov x9, #1
    lsl x9, x9, x0                  ; seen
    mov x10, x9                     ; to look at
1:  tst x9, x26
    b.ne 4f
    cbz x10, 5f
    rbit x11, x10
    clz x11, x11
    sub x12, x10, #1
    and x10, x10, x12
    add x12, x28, #MG_OPEN
    ldrb w12, [x12, x11]
    add x13, x28, #MG_CONN
    add x13, x13, x11, lsl #3
2:  cbz w12, 1b
    rbit w14, w12
    clz w14, w14
    sub w15, w12, #1
    and w12, w12, w15
    ldrb w14, [x13, w14, uxtw]
    mov x15, #1
    lsl x15, x15, x14
    bics xzr, x15, x9
    b.eq 2b
    orr x9, x9, x15
    orr x10, x10, x15
    b 2b
4:  mov w0, #1
    ret
5:  mov w0, #0
    ret
; mgbits(w0 room) -> w0 its byte of the conditions. Leaf.
mgbits:
    add x9, x28, #MG_OPEN
    ldrb w9, [x9, w0, uxtw]
    add x10, x28, #MG_CONN
    add x10, x10, w0, uxtw #3
    ldrb w10, [x10, #1]
    cmp w10, #255
    cset w0, eq
    orr w0, w9, w0, lsl #6
    ret

; mopiece(w0 MO_*) -> x0 PI* turned as the building
mopiece:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    mov x0, x19
    bl _sg_piece
    ldr x9, [x19, #SW_PC]
    ldrb w9, [x9, #PI_ORI]
    strb w9, [x0, #PI_ORI]
    mov w9, #PK_MROOM
    strb w9, [x0, #PI_KIND]
    ldr w9, [sp, #16]
    strb w9, [x0, #MR_KIND]
    ldp x29, x30, [sp], #32
    ret
; mobox(w0 MO_*, w1 to w6 two corners, local)
.macro MOCORNERS a, b, c, d, e, f
    mov w1, #\a
    mov w2, #\b
    mov w3, #\c
    mov w4, #\d
    mov w5, #\e
    mov w6, #\f
.endm
mobox:
    ENTER 32
    stp w4, w5, [sp]
    stp w6, w0, [sp, #8]
    bl wpos
    mov w24, w1
    mov w25, w2
    mov w26, w3
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    bl wpos
    cmp w1, w24
    csel w9, w1, w24, lt
    csel w10, w24, w1, lt
    cmp w3, w26
    csel w11, w3, w26, lt
    csel w12, w26, w3, lt
    stp w9, w25, [sp, #16]
    mov w24, w2
    mov w25, w10
    mov w26, w11
    mov w27, w12
    ldr w0, [sp, #12]
    bl mopiece
    ldr x9, [sp, #16]
    str x9, [x0, #PI_BOX]
    stp w26, w25, [x0, #PI_BOX+8]
    stp w24, w27, [x0, #PI_BOX+16]
    LEAVE
; moroom(w0 MO_*, w1 room): takes what it needs of the grid (room_box, and what room() asks of the graph)
moroom:
    ENTER
    mov w24, w0
    mov w25, w1
    bl mopiece
    mov x20, x0
    ldrb w22, [x20, #PI_ORI]
    ADR x9, mosize
    add x9, x9, w24, uxtw #2
    ldrb w10, [x9]
    ldrb w11, [x9, #1]
    ldrb w12, [x9, #2]
    add x9, x28, #MG_IDX
    ldrb w9, [x9, w25, uxtw]
    mov w13, #5
    udiv w14, w9, w13
    msub w15, w14, w13, w9          ; x
    udiv w16, w14, w13              ; y
    msub w17, w16, w13, w14         ; z
    cmp w16, #0
    cset x21, ne
    lsl x21, x21, #32               ; upper
    add w13, w17, w12
    neg w13, w13, lsl #3
    add w13, w13, #1
    lsl w17, w17, #3
    cmp w22, #2
    ccmp w22, #4, #4, ne
    csel w17, w13, w17, eq          ; along
    lsl w15, w15, #3                ; across
    lsl w10, w10, #3
    lsl w12, w12, #3
    cmp w22, #4
    csel w4, w15, w17, lo           ; x
    csel w5, w17, w15, lo           ; z
    csel w6, w10, w12, lo
    csel w7, w12, w10, lo
    lsl w8, w16, #2
    lsl w15, w11, #2
    mov w1, #9
    mov w2, #0
    mov w3, #22
    bl wpos
    add w4, w4, w1
    add w5, w5, w3
    add w8, w8, w2
    add w6, w6, w4
    sub w6, w6, #1
    add w7, w7, w5
    sub w7, w7, #1
    add w15, w15, w8
    sub w15, w15, #1
    stp w4, w8, [x20, #PI_BOX]
    stp w5, w6, [x20, #PI_BOX+8]
    stp w15, w7, [x20, #PI_BOX+16]
    ; taken from now on, and its byte of the conditions: slot by slot
    mov w26, #0
    mov w23, w25                    ; room of slot 1
    mov w0, w25
1:  mov x9, #1
    lsl x9, x9, x0
    orr x27, x27, x9
    str x27, [x29, #80]             ; for the caller as well
    bl mgbits
    lsl w9, w26, #3
    lsl x0, x0, x9
    orr x21, x21, x0
2:  cmp w26, #3
    b.eq 3f
    ADR x9, moslots
    add x9, x9, w24, uxtw #2
    ldrb w1, [x9, w26, uxtw]
    add w26, w26, #1
    cmp w1, #255
    b.eq 2b
    cmp w26, #3
    csel w0, w23, w25, eq
    bl mgconn
    cmp w26, #1
    csel w23, w0, w23, eq
    b 1b
3:  str x21, [x20, #MR_COND]
    LEAVE

; monument(): the building and its rooms. w24, w25 = corner of the chunk
monument:
    ENTER MG_BYTES + 32
    mov x28, sp
    LINT 4
    ADR x9, nesw
    ldrb w22, [x9, x0]
    mov x0, x19
    bl _sg_piece
    mov x20, x0
    mov w9, #PK_MONUMENT
    strb w9, [x20, #PI_KIND]
    strb w22, [x20, #PI_ORI]
    sub w9, w24, #29
    mov w10, #39                    ; monument_floor_y
    sub w11, w25, #29
    add w12, w9, #57
    mov w13, #61
    add w14, w11, #57
    stp w9, w10, [x20, #PI_BOX]
    stp w11, w12, [x20, #PI_BOX+8]
    stp w13, w14, [x20, #PI_BOX+16]
    mov x23, x28
    bl frame
    ; the rooms
    add x0, x28, #MG_CONN
    mov w1, #255
    mov w2, #MG_BYTES - MG_CONN
    bl _memset
    mov w9, #0                      ; room
    mov w10, #0                     ; y
1:  cmp w10, #2
    cset w11, eq                    ; x: 0 to 4, above 1 to 3
    mov w13, #5
    sub w13, w13, w11
    mov w14, #4
    lsr w14, w14, w11
2:  mov w12, #0                     ; z: 0 to 3, above 0 to 1
3:  mov w15, #25
    mul w15, w15, w10
    add w16, w12, w12, lsl #2
    add w15, w15, w16
    add w15, w15, w11
    add x16, x28, #MG_GRID
    strb w9, [x16, w15, uxtw]
    add x16, x28, #MG_IDX
    strb w15, [x16, w9, uxtw]
    add w9, w9, #1
    add w12, w12, #1
    cmp w12, w14
    b.ne 3b
    add w11, w11, #1
    cmp w11, w13
    b.ne 2b
    add w10, w10, #1
    cmp w10, #3
    b.ne 1b
    ; neighbours. The order does not matter: both ends write the same
    mov w24, #0
4:  add x9, x28, #MG_IDX
    ldrb w9, [x9, w24, uxtw]
    mov w10, #5
    udiv w11, w9, w10
    msub w12, w11, w10, w9          ; x
    udiv w13, w11, w10              ; y
    msub w14, w13, w10, w11         ; z
    mov w25, #0
5:  ADR x15, dirs
    add x15, x15, w25, uxtw #2
    ldrsb w1, [x15]
    ldrsb w2, [x15, #1]
    ldrsb w3, [x15, #2]
    add w1, w1, w12
    add w2, w2, w13
    add w3, w3, w14
    cmp w1, #5
    b.hs 6f
    cmp w2, #3
    b.hs 6f
    cmp w3, #5
    b.hs 6f
    mov w15, #25
    mul w2, w2, w15
    add w3, w3, w3, lsl #2
    add w2, w2, w3
    add w2, w2, w1
    add x15, x28, #MG_GRID
    ldrb w2, [x15, w2, uxtw]
    cmp w2, #255
    b.eq 6f
    and w1, w25, #6                 ; north and south are swapped
    cmp w1, #2
    cset w1, eq
    eor w1, w1, w25
    add x9, x28, #MG_CONN
    add x9, x9, w24, uxtw #3
    strb w2, [x9, w1, uxtw]
6:  add w25, w25, #1
    cmp w25, #6
    b.ne 5b
    add w24, w24, #1
    cmp w24, #MO_ROOF
    b.ne 4b
    ldrb w0, [x28, #MG_GRID + 52]   ; 2, 2, 0
    mov w1, #1
    mov w2, #MO_ROOF
    bl mglink
    ldrb w0, [x28, #MG_GRID + 25]   ; 0, 1, 0
    mov w1, #3
    mov w2, #MO_ROOF+1
    bl mglink
    ldrb w0, [x28, #MG_GRID + 29]   ; 4, 1, 0
    mov w1, #3
    mov w2, #MO_ROOF+2
    bl mglink
    mov x27, #7 << MO_ROOF          ; taken rooms
    ldrb w9, [x28, #MG_GRID + 2]    ; 2, 0, 0
    mov x26, #1
    lsl x26, x26, x9                ; entrance
    LINT 4
    add x9, x28, #MG_GRID + 10
    ldrb w21, [x9, w0, uxtw]        ; core
    str w21, [sp, #MG_BYTES]
    mov w24, #0                     ; it, east, north, both, and what is above each
1:  mov w0, w21
    tbz w24, #0, 2f
    mov w1, #5
    bl mgconn
2:  tbz w24, #1, 3f
    mov w1, #2
    bl mgconn
3:  mov x9, #1
    lsl x9, x9, x0
    orr x27, x27, x9
    mov w1, #1
    bl mgconn
    mov x9, #1
    lsl x9, x9, x0
    orr x27, x27, x9
    add w24, w24, #1
    cmp w24, #4
    b.ne 1b
    ; openings, and the rooms in the order of the grid
    mov w9, #0
4:  add x10, x28, #MG_CONN
    ldr x10, [x10, w9, uxtw #3]
    mov w11, #0
    mov w12, #0
5:  and w13, w10, #0xff
    lsr x10, x10, #8
    cmp w13, #255
    cset w13, ne
    lsl w13, w13, w12
    orr w11, w11, w13
    add w12, w12, #1
    cmp w12, #6
    b.ne 5b
    cmp w9, #MO_ROOF                ; left and right stay closed
    csel w11, w11, wzr, ls
    add x10, x28, #MG_OPEN
    strb w11, [x10, w9, uxtw]
    add w9, w9, #1
    cmp w9, #MO_NROOM
    b.ne 4b
    mov w9, #0
    mov w10, #0
    add x12, x28, #MG_DEFS
6:  add x11, x28, #MG_GRID
    ldrb w11, [x11, w9, uxtw]
    cmp w11, #255
    b.eq 7f
    strb w11, [x12, w10, uxtw]
    add w10, w10, #1
7:  add w9, w9, #1
    cmp w9, #75
    b.ne 6b
    mov w24, #MO_ROOF
8:  add x0, x19, #SW_LR
    mov w1, w24
    bl _lr_bound
    sub w24, w24, #1
    add x9, x28, #MG_DEFS
    ldrb w10, [x9, w24, uxtw]
    ldrb w11, [x9, w0, uxtw]
    strb w11, [x9, w24, uxtw]
    strb w10, [x9, w0, uxtw]
    cmp w24, #1
    b.hi 8b
    ; close up to two openings of each, as long as the entrance can be reached
    mov w24, #0
Lmo_close:
    add x9, x28, #MG_DEFS
    ldrb w25, [x9, w24, uxtw]
    mov w20, #0                     ; attempts | closed << 8
1:  add w20, w20, #1
    LINT 6
    add x9, x28, #MG_OPEN
    ldrb w10, [x9, w25, uxtw]
    lsr w11, w10, w0
    tbz w11, #0, 3f
    mov w23, w0
    mov w1, w0
    mov w0, w25
    bl mgconn
    mov w22, w0
    mov w14, #0
    bl Lmo_flip
    mov w0, w25
    bl mgsource
    cbz w0, 2f
    mov w0, w22
    bl mgsource
    cbz w0, 2f
    add w20, w20, #256
    b 3f
2:  mov w14, #1
    bl Lmo_flip
3:  cmp w20, #512
    b.hs 4f
    and w9, w20, #255
    cmp w9, #5
    b.lo 1b
4:  add w24, w24, #1
    cmp w24, #MO_ROOF
    b.ne Lmo_close
    ; the pieces
    orr x27, x27, x26
    rbit x9, x26
    clz x21, x9                     ; the entrance
    mov x23, x28
    mov w0, #MO_ENTRY
    mov w1, w21
    bl moroom
    ; the core
    mov w0, #MO_CORE
    ldr w1, [sp, #MG_BYTES]
    bl moroom
    mov w24, #0
Lmo_rooms:
    add x9, x28, #MG_DEFS
    ldrb w25, [x9, w24, uxtw]
    lsr x9, x27, x25
    tbnz x9, #0, 8f
    ; w20 to w22 = free towards east, north, above
    mov w0, w25
    mov w1, #5
    bl mgfree
    mov w20, w0
    mov w0, w25
    mov w1, #2
    bl mgfree
    mov w21, w0
    mov w0, w25
    mov w1, #1
    bl mgfree
    mov w22, w0
    mov w26, #MO_XY
    mov w2, #5
    tbnz w20, #0, 2f
1:  mov w26, #MO_YZ
    mov w2, #2
    cbz w21, 3f
2:  cbz w22, 3f                     ; four rooms
    mov w0, w25
    mov w1, w2
    bl mgconn
    mov w1, #1
    bl mgfree
    cbnz w0, 5f
3:  cmp w26, #MO_XY
    b.eq 1b
    mov w26, #MO_Z
    cbnz w21, 5f
    mov w26, #MO_X
    cbnz w20, 5f
    mov w26, #MO_Y
    cbnz w22, 5f
    add x9, x28, #MG_OPEN
    ldrb w9, [x9, w25, uxtw]
    mov w26, #MO_TOP
    tst w9, #0x3e
    b.eq 5f
    LINT 3
    add w26, w0, #MO_SIMPLE
5:  mov w0, w26
    mov w1, w25
    bl moroom
8:  add w24, w24, #1
    cmp w24, #MO_ROOF
    b.ne Lmo_rooms
    add x0, x19, #SW_LR
    bl _lr_int
    and w24, w0, #1
    MOCORNERS 1,1,1, 23,8,21
    add w0, w24, #MO_WING
    bl mobox
    MOCORNERS 34,1,1, 56,8,21
    eor w0, w24, #1
    add w0, w0, #MO_WING
    bl mobox
    MOCORNERS 22,13,22, 35,17,35
    mov w0, #MO_PENT
    bl mobox
    LEAVE
Lmo_flip:                           ; direction w23 of w25 and the way back from w22 are open or not, w14. A wing is
    add x9, x28, #MG_OPEN           ; closed from the start, so both are set
    mov w12, #1
    lsl w13, w12, w23
    ldrb w10, [x9, w25, uxtw]
    bic w10, w10, w13
    lsl w13, w14, w23
    orr w10, w10, w13
    strb w10, [x9, w25, uxtw]
    eor w11, w23, #1
    lsl w13, w12, w11
    ldrb w10, [x9, w22, uxtw]
    bic w10, w10, w13
    lsl w13, w14, w11
    orr w10, w10, w13
    strb w10, [x9, w22, uxtw]
    ret

pl_monument:
    ENTER
    ldr x9, [x19, #SW_WG]
    ldr w9, [x9, #WG_SEA]
    mov w10, #64
    cmp w9, w10
    csel w9, w9, w10, gt
    ldr w10, [x20, #PI_BOX+4]
    sub w4, w9, w10
    mov w0, #0
    mov w1, #0
    mov w2, #0
    mov w3, #58
    mov w5, #58
    ADR x6, inwater
    bl cells
    str xzr, [x23, #P_COND]
    ADR x0, pt_mo_building
    bl run
    LEAVE
pl_mroom:
    ENTER
    ldr x9, [x20, #MR_COND]
    str x9, [x23, #P_COND]
    ldrb w9, [x20, #MR_KIND]
    ADR x10, Lmotabs
    ADR x0, Ltabs
    ldrsw x9, [x10, w9, uxtw #2]
    add x0, x0, x9
    bl run
    LEAVE

; ---------------------------------------------------------------- woodland mansion and end city: starts (start.rs)

Lst_mansion:
    mov w28, #0
    b 1f
Lst_city:
    mov w28, #1
1:  add w24, w24, #7
    add w25, w25, #7
    mov x0, x19
    mov w1, w24
    mov w2, w25
    ldr x9, [x19, #SW_WG]
    ldp w3, w4, [x9, #WG_DMINY]
    add w4, w4, w3
    sub w4, w4, #1
    sub w3, w3, #1
    bl _sg_column_ok
    cbz w0, Lst_no
    LINT 4
    mov w27, w0
    mov w9, #5                      ; the corner the house lies in
    mov w10, #-5
    add w11, w27, #1
    tst w11, #2
    csel w3, w9, w10, eq            ; none, ccw90
    cmp w27, #2
    csel w4, w9, w10, lo            ; none, cw90
    mov w1, w24
    mov w2, w25
    bl corners
    cmp w0, #60
    b.lt Lst_no
    mov w26, w0
    ; vanilla looks at the biome after the pieces are made, which changes nothing
    mov x0, x19
    mov w1, w24
    mov w2, w26
    mov w3, w25
    bl _sg_biome_ok
    cbz w0, Lst_no
    mov w0, w24
    mov w1, w26
    mov w2, w25
    mov w3, w27
    cbnz w28, 2f
    bl mansion
    LEAVE
2:  bl city
    LEAVE

; ---------------------------------------------------------------- end city (end_city.rs)

; EC, on the stack while one is laid out
.set EC_SHIP, 0             ; u32 it has its ship
.set EC_BAD, 4              ; u32 a template is missing
.set EC_BYTES, 16

.section __TEXT,__const
ecbridge:                           ; turn, x, y, z of the bridges of a tower
    .byte 0,1,-1,0, 1,6,-1,1, 3,0,-1,5, 2,5,-1,6
ecfat:
    .byte 0,4,-1,0, 1,12,-1,4, 3,0,-1,8, 2,8,-1,12
.text

; the next piece: w25 = number of the piece it stands on, turned like w26 unless given. -> w0 its number
.macro CITY name, x, y, z, over=1, base=w25, rot=w26
    mov w1, \base
    mov w2, \x
    mov w3, \y
    mov w4, \z
    mov w5, \rot
    mov w6, #\over
    CSTR x0, "minecraft:end_city/\name"
    bl ecadd
.endm

; city(w0 x, w1 y, w2 z, w3 rotation) -> w0 1
city:
    ENTER EC_BYTES
    mov x20, sp
    str xzr, [x20]
    mov w26, w3
    mov w4, w2
    mov w3, w1
    mov w2, w0
    mov w1, #PK_CITY
    mov w5, w26
    mov w6, #0
    mov w7, #0
    CSTR x0, "minecraft:end_city/base_floor"
    bl tpiece
    cbz x0, 9f
    mov w9, #1
    strb w9, [x0, #PD_A]
    mov w25, #0
    CITY second_floor_1, #-1, #0, #-1, 0
    mov w25, w0
    CITY third_floor_1, #-1, #4, #-1, 0
    mov w25, w0
    CITY third_roof, #-1, #8, #-1
    mov w2, w0
    mov w0, #1
    mov w1, #1
    mov w3, #0
    mov w4, #0
    mov w5, #0
    mov w6, #0
    bl echild
    ldr w9, [x20, #EC_BAD]
    cmp w9, #0
    cset w0, eq
9:  LEAVE

; ecadd(x0 template, w1 piece it stands on, w2, w3, w4 from there in its turn, w5 rotation, w6 its air counts)
; -> w0 number of the new piece. x19 = SW, x20 = EC
ecadd:
    ENTER
    mov w27, w1
    mov w28, w6
    ldr x9, [x19, #SW_PC]
    add x9, x9, x1, lsl #7
    ldrb w10, [x9, #PI_ROT]
    mov w1, w2
    mov w2, w4
    bl mturn
    ldp w10, w11, [x9, #PI_POS]
    ldr w12, [x9, #PI_POS+8]
    add w4, w2, w12
    add w2, w1, w10
    add w3, w3, w11
    mov w1, #PK_CITY
    mov w6, #0
    mov w7, #0
    bl tpiece
    cbz x0, 1f
    strb w28, [x0, #PD_A]
    ldr w0, [x19, #SW_NPC]
    sub w0, w0, #1
    LEAVE
1:  mov w9, #1
    str w9, [x20, #EC_BAD]
    mov w0, w27
    LEAVE

; mturn(w1 x, w2 z, w10 rotation) -> w1, w2. Changes w13 too. Leaf.
mturn:
    tbz w10, #0, 1f
    mov w13, w1
    neg w1, w2
    mov w2, w13
1:  tbz w10, #1, 2f
    neg w1, w1
    neg w2, w2
2:  ret

; echild(w0 section: 0 house, 1 tower, 2 bridge, 3 fat tower, w1 depth, w2 piece it starts at, w3, w4, w5 from there,
; w6 first piece of the list it joins) -> w0 1 when it fits: a section and all behind it, or nothing (children)
echild:
    cmp w1, #8
    b.gt Lno
    ENTER
    mov w24, w2
    mov w25, w6
    ldr w26, [x19, #SW_NPC]
    mov w6, w26
    ADR x9, Lecs
    ldrsw x10, [x9, w0, uxtw #2]
    add x9, x9, x10
    blr x9
    cbz w0, 8f
    add x0, x19, #SW_LR
    bl _lr_int
    ldr x9, [x19, #SW_PC]
    ldr w10, [x19, #SW_NPC]
    add x11, x9, x24, lsl #7
    ldr w11, [x11, #PI_DEPTH]
    add x12, x9, x26, lsl #7       ; the new ones
    add x13, x9, x10, lsl #7
    add x14, x9, x25, lsl #7       ; the list
    mov x15, x12
1:  cmp x12, x13
    b.hs 7f
    str w0, [x12, #PI_DEPTH]
    ldur q0, [x12, #PI_BOX]
    ldr d1, [x12, #PI_BOX+12]       ; max x, y
    ldr w1, [x12, #PI_BOX+20]
    ldr w2, [x12, #PI_BOX+8]
    mov x16, x14
2:  cmp x16, x15
    b.hs 6f
    ldr d2, [x16, #PI_BOX]
    ldr d3, [x16, #PI_BOX+12]
    cmge v4.2s, v1.2s, v2.2s        ; mine reaches its lowest x, y
    cmge v5.2s, v3.2s, v0.2s
    and v4.8b, v4.8b, v5.8b
    fmov x3, d4
    cmn x3, #1
    b.ne 3f
    ldr w3, [x16, #PI_BOX+8]
    ldr w4, [x16, #PI_BOX+20]
    cmp w1, w3
    ccmp w4, w2, #8, ge
    b.lt 3f
    ldr w3, [x16, #PI_DEPTH]        ; the first one it meets
    cmp w3, w11
    b.ne 8f
    b 6f
3:  add x16, x16, #PI_BYTES
    b 2b
6:  add x12, x12, #PI_BYTES
    b 1b
7:  mov w0, #1
    LEAVE
8:  str w26, [x19, #SW_NPC]
    mov w0, #0
    LEAVE
    .p2align 2
Lecs:
    .long echouse - Lecs
    .long ectower - Lecs
    .long ecbridges - Lecs
    .long ecfats - Lecs

; one more section behind piece \parent: joins the list being made, w27
.macro ECCHILD section, parent, x=#0, y=#0, z=#0
    mov w2, \parent
    mov w3, \x
    mov w4, \y
    mov w5, \z
    mov w0, #\section
    add w1, w24, #1
    mov w6, w27
    bl echild
.endm
; what every section begins with: w24 = depth, w25 = piece, w26 = rotation, w27 = first of its list, w21-w23 = from there
.macro ECBEGIN
    ENTER
    mov w24, w1
    mov w25, w2
    mov w21, w3
    mov w22, w4
    mov w23, w5
    mov w27, w6
    ldr x9, [x19, #SW_PC]
    add x9, x9, x25, lsl #7
    ldrb w26, [x9, #PI_ROT]
.endm

echouse:
    ECBEGIN
    CITY base_floor, w21, w22, w23
    mov w25, w0
    LINT 3
    cbnz w0, 1f
    CITY base_roof, #-1, #4, #-1
    mov w0, #1
    LEAVE
1:  mov w28, w0
    CITY second_floor_2, #-1, #0, #-1, 0
    mov w25, w0
    cmp w28, #1
    b.ne 2f
    CITY second_roof, #-1, #8, #-1, 0
    b 3f
2:  CITY third_floor_2, #-1, #4, #-1, 0
    mov w25, w0
    CITY third_roof, #-1, #8, #-1
3:  mov w25, w0
    ECCHILD 1, w25
    mov w0, #1
    LEAVE

ectower:
    ECBEGIN
    LINT 2
    add w21, w0, #3
    LINT 2
    add w23, w0, #3
    CITY tower_base, w21, #-3, w23
    mov w25, w0
    CITY tower_piece, #0, #7, #0
    mov w25, w0
    mov w28, #-1                    ; where bridges begin
    LINT 3
    cmp w0, #0
    csel w28, w25, w28, eq
    LINT 3
    mov w22, w0                     ; height - 1 more to come
1:  CITY tower_piece, #0, #4, #0
    mov w25, w0
    cbz w22, 2f
    add x0, x19, #SW_LR
    bl _lr_bool
    cmp w0, #0
    csel w28, w25, w28, ne
    sub w22, w22, #1
    b 1b
2:  tbnz w28, #31, 3f
    ADR x23, ecbridge
    bl ecturns
    b 4f
3:  cmp w24, #7
    b.eq 4f
    ECCHILD 3, w25
    LEAVE
4:  CITY tower_top, #-1, #4, #-1
    mov w0, #1
    LEAVE

; ecturns: bridges of piece w28 to four sides, x23 = their list
ecturns:
    ENTER
    mov w22, #4
1:  add x0, x19, #SW_LR
    bl _lr_bool
    cbz w0, 2f
    ldrb w9, [x23]
    add w9, w9, w26
    and w9, w9, #3
    ldrsb w10, [x23, #1]
    ldrsb w11, [x23, #2]
    ldrsb w12, [x23, #3]
    CITY bridge_end, w10, w11, w12, 1, w28, w9
    mov w25, w0
    ECCHILD 2, w25
2:  add x23, x23, #4
    subs w22, w22, #1
    b.ne 1b
    LEAVE

ecbridges:
    ECBEGIN
    LINT 4
    add w28, w0, #1
    CITY bridge_piece, #0, #0, #-4
    mov w25, w0
    bl ecmark
    mov w22, #0                     ; how much higher the next one is
1:  add x0, x19, #SW_LR
    bl _lr_bool
    cbz w0, 2f
    CITY bridge_piece, #0, w22, #-4
    mov w22, #0
    b 4f
2:  add x0, x19, #SW_LR
    bl _lr_bool
    cbz w0, 3f
    CITY bridge_steep_stairs, #0, w22, #-4
    mov w22, #4
    b 4f
3:  CITY bridge_gentle_stairs, #0, w22, #-8
    mov w22, #4
4:  mov w25, w0
    subs w28, w28, #1
    b.ne 1b
    ldr w9, [x20, #EC_SHIP]
    cbnz w9, 5f
    add x0, x19, #SW_LR
    mov w9, #10
    sub w1, w9, w24
    bl _lr_bound
    cbnz w0, 5f
    LINT 8
    sub w21, w0, #8
    LINT 10
    sub w23, w0, #70
    CITY ship, w21, w22, w23
    mov w9, #1
    str w9, [x20, #EC_SHIP]
    b 6f
5:  add w21, w22, #1
    ECCHILD 0, w25, #-3, w21, #-11
    cbz w0, 9f
6:  eor w21, w26, #2
    CITY bridge_end, #4, w22, #0, 1, w25, w21
    bl ecmark
    mov w0, #1
9:  LEAVE
ecmark:                             ; the last piece: depth -1. Leaf.
    ldr x9, [x19, #SW_PC]
    ldr w10, [x19, #SW_NPC]
    add x9, x9, x10, lsl #7
    mov w10, #-1
    str w10, [x9, #PI_DEPTH - PI_BYTES]
    ret

ecfats:
    ECBEGIN
    CITY fat_tower_base, #-3, #4, #-3
    mov w25, w0
    CITY fat_tower_middle, #0, #4, #0
    mov w25, w0
    mov w21, #2
1:  LINT 3
    cbz w0, 2f
    CITY fat_tower_middle, #0, #8, #0
    mov w25, w0
    mov w28, w0
    ADR x23, ecfat
    bl ecturns
    subs w21, w21, #1
    b.ne 1b
2:  CITY fat_tower_top, #-2, #8, #-2
    mov w0, #1
    LEAVE

pl_city:
    ENTER
    ldp w1, w2, [x20, #PI_POS]
    ldr w3, [x20, #PI_POS+8]
    mov w4, #TPF_WET | TPF_NOENT    ; mobs come from the marks
    bl tpset
    ldrb w9, [x20, #PD_A]
    cmp w9, #0
    mov w0, #OP_IGNORE
    mov w1, #3
    csinc w1, w1, wzr, eq
    mov w2, #0
    bl op
    bl tpgo
    cbz w0, 9f
    ADR x3, citymark
    bl tpmarks
9:  LEAVE
; starts(w28 length, x27 text, x0 cstr): `b.eq` when the mark begins with it. Leaf.
starts:
    mov x9, x27
    mov w10, w28
1:  ldrb w11, [x0], #1
    cbz w11, 2f
    subs w10, w10, #1
    b.mi 3f
    ldrb w12, [x9], #1
    cmp w11, w12
    b.eq 1b
    ret
2:
3:  cmp w11, #0
    ret
citymark:
    MARK 400
    CSTR x0, "Sentry"
    bl starts
    b.ne 1f
    mov w1, w24
    mov w2, w25
    mov w3, w26
    CSTR x4, "minecraft:shulker"
    mov w5, #0
    bl mob
    LEAVE
1:  CSTR x0, "Elytra"
    bl starts
    b.eq 3f
    CSTR x0, "Chest"
    bl starts
    b.ne 9f
    mov w1, w24
    sub w2, w25, #1
    mov w3, w26
    INBOX 9f
    CSTR x4, "minecraft:chest"
    mov w5, #LT_city
    bl loot
9:  LEAVE
3:  mov x0, sp
    CSTR x1, "minecraft:item_frame"
    mov w2, w24
    mov w3, w25
    mov w4, w26
    fmov d0, xzr
    bl ent_nbt
    mov w1, #11
    CSTR x2, "block_pos"
    bl _f2_ntag
    MOV32 w9, 0x03000000            ; three
    rev w10, w24
    rev w11, w25
    rev w12, w26
    stp w9, w10, [x0], #8
    stp w11, w12, [x0], #8
    mov w1, #1
    CSTR x2, "Facing"
    bl _f2_ntag
    ldrb w9, [x20, #PI_ROT]         ; south, turned
    MOV32 w10, 0x05020403
    lsl w9, w9, #3
    lsr w10, w10, w9
    strb w10, [x0], #1
    mov w1, #10
    CSTR x2, "Item"
    bl _f2_ntag
    mov w1, #8
    CSTR x2, "id"
    bl _f2_ntag
    CSTR x1, "minecraft:elytra"
    bl _f2_nstr
    mov w1, #3
    CSTR x2, "count"
    bl _f2_ntag
    MOV32 w9, 0x01000000
    str w9, [x0], #4
    strh wzr, [x0], #2              ; ends of the item and of the entity
    mov x4, sp
    sub x5, x0, x4
    mov x0, x21
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _dc_ent
    LEAVE

; ---------------------------------------------------------------- woodland mansion (mansion.rs)
; Everything is laid out as if the house looked the way of rotation none: positions are (east, up, south) from the start,
; mput turns them.

; a floor plan: u32[11][11] by x, y. Outside is 5
.set MG, 11
.set MG_BYTES, MG*MG*4
.set MF_CORRIDOR, 1<<23     ; mansion.rs, the flags of rooms
.set MF_STAIRS, 1<<22
.set MF_DOOR, 1<<21
.set MF_ORIGIN, 1<<20
.set M_EX, 7                ; the entrance
.set M_EY, 4

; MA, on the stack while one is laid out
.set MA_ORG, 0              ; i32[3]
.set MA_ROT, 12
.set MA_BAD, 16             ; u32 a template is missing
.set MA_CELL, 20            ; i32[3] added to what mput is given
.set MA_BASE, 32
.set MA_THIRD, MA_BASE + MG_BYTES
.set MA_ROOMS, MA_THIRD + MG_BYTES      ; three
.set MA_LIST, MA_ROOMS + 3*MG_BYTES     ; u8 x, y [121]
.set MA_BYTES, (MA_LIST + 2*MG*MG + 15) / 16 * 16

; a wall being built
.set ML_POS, 0              ; i32 east, up, south
.set ML_TURN, 12
.set ML_NAME, 16            ; cstr
.set ML_BYTES, 24

.section __TEXT,__const
mdirname: .asciz "minecraft:woodland_mansion/"
mfrom2d: .byte 3,4,2,5              ; south, west, north, east
.p2align 2
; how a room grows: free neighbours it needs (1 E, 2 S, 4 SE, 8 W, 16 SW, 32 N, 64 NW), x0, x1, y0, y1 by, kind
mgrow:
    .byte 7,0,1,0,1,4, 26,-1,0,0,1,4, 104,-1,0,-1,0,4
    .byte 1,0,1,0,0,2, 2,0,0,0,1,2, 8,-1,0,0,0,2, 32,0,0,-1,0,2, 0,0,0,0,0,1
mnear:  .byte 1,0, 0,1, 1,1, -1,0, -1,1, 0,-1, -1,-1
; the neighbours of a roof: 1 E, 2 W, 4 N, 8 S, 16 SE, 32 NE, 64 SW, 128 NW
mround: .byte 1,0, -1,0, 0,-1, 0,1, 1,1, 1,-1, -1,1, -1,-1
; roof pieces: name, neighbours that must not be there, that must be there, east, up, south, turn
mroof1:
    .byte 0,0,0,0,3,0,0, 1,1,0,6,0,0,0, 1,2,0,0,0,7,2, 1,4,0,-1,0,0,3, 1,8,0,6,0,6,1, 255
mroof2:
    .byte 2,1,0,7,0,0,0, 2,2,0,-1,0,6,2, 2,4,0,0,0,-1,3, 2,8,0,6,0,7,1
    .byte 3,5,0,7,0,-2,0, 3,9,0,8,0,7,1, 3,6,0,-2,0,-1,3, 3,10,0,-1,0,8,2, 255
mroof3:
    .byte 4,9,0,6,0,6,0, 5,1,24,6,0,5,0, 4,5,0,6,0,0,3, 5,1,36,9,0,-2,1
    .byte 4,10,0,0,0,6,1, 5,2,72,-3,0,8,3, 4,6,0,0,0,0,2, 5,2,132,0,0,1,2, 255
mroofs:
    .asciz "roof"
    .asciz "roof_front"
    .asciz "small_wall"
    .asciz "small_wall_corner"
    .asciz "roof_corner"
    .asciz "roof_inner_corner"
; rooms by kind and floor (ground floor, others): how many there are, 0 for one name without a number
.set MR_1X1, 0
.set MR_1X1S, 1
.set MR_SIDE, 2
.set MR_FRONT, 3
.set MR_1X2S, 4
.set MR_2X2, 5
mrcount: .byte 5,5, 4,4, 9,4, 5,5, 2,1, 4,5
mrnames:
    .asciz "1x1_a"
    .asciz "1x1_b"
    .asciz "1x1_as"
    .asciz "1x1_as"
    .asciz "1x2_a"
    .asciz "1x2_c"
    .asciz "1x2_b"
    .asciz "1x2_d"
    .asciz "1x2_s"
    .asciz "1x2_se"
    .asciz "2x2_a"
    .asciz "2x2_b"
; long rooms: door side, other half, kind, east, south, turn, mirror. Sides: 1 up, 2 N, 3 S, 4 W, 5 E
m1x2:
    .byte 5,3,MR_SIDE,1,0,0,0, 5,2,MR_SIDE,1,6,0,1, 4,2,MR_SIDE,7,6,2,0, 4,3,MR_SIDE,7,0,0,2
    .byte 3,5,MR_SIDE,1,0,1,1, 3,4,MR_SIDE,7,0,1,0, 2,4,MR_SIDE,7,6,1,2, 2,5,MR_SIDE,1,6,3,0
    .byte 3,2,MR_FRONT,1,-8,0,0, 2,3,MR_FRONT,7,14,2,0, 4,5,MR_FRONT,15,0,1,0, 5,4,MR_FRONT,-7,6,3,0
    .byte 1,5,MR_1X2S,15,0,1,0, 1,3,MR_1X2S,1,0,0,0, 0
m2x2:
    .byte 5,3,MR_2X2,-7,0,0,0, 5,2,MR_2X2,-7,6,0,1, 2,5,MR_2X2,1,14,3,0, 2,4,MR_2X2,7,14,3,1
    .byte 3,4,MR_2X2,7,-8,1,0, 3,5,MR_2X2,1,-8,1,1, 4,2,MR_2X2,15,6,2,0, 4,3,MR_2X2,15,0,0,2, 0
.text

; mget(x0 plan, w1 x, w2 y) -> w0. Changes w9. Leaf.
mget:
    cmp w1, #MG
    ccmp w2, #MG, #2, lo
    b.hs 1f
    mov w9, #MG
    madd w9, w1, w9, w2
    ldr w0, [x0, w9, uxtw #2]
    ret
1:  mov w0, #5
    ret
; mset(x0 plan, w1 x, w2 y, w3 value). Changes w9. Leaf.
mset:
    cmp w1, #MG
    ccmp w2, #MG, #2, lo
    b.hs 1f
    mov w9, #MG
    madd w9, w1, w9, w2
    str w3, [x0, w9, uxtw #2]
1:  ret
; msetif(x0 plan, w1 x, w2 y, w3 value): where it is 0. Changes w9, w10. Leaf.
msetif:
    cmp w1, #MG
    ccmp w2, #MG, #2, lo
    b.hs 1f
    mov w9, #MG
    madd w9, w1, w9, w2
    ldr w10, [x0, w9, uxtw #2]
    cbnz w10, 1f
    str w3, [x0, w9, uxtw #2]
1:  ret
; mhouse(x0 plan, w1 x, w2 y) -> w0 1 inside the house. Changes w9. Leaf.
mhouse:
    cmp w1, #MG
    ccmp w2, #MG, #2, lo
    b.hs 1f
    mov w9, #MG
    madd w9, w1, w9, w2
    ldr w0, [x0, w9, uxtw #2]
    sub w0, w0, #1
    cmp w0, #4
    cset w0, lo
    ret
1:  mov w0, #0
    ret
; mfill(x0 plan, w1 x0, w2 y0, w3 x1, w4 y1, w5 value). Leaf but for x15.
mfill:
    mov x15, x30
    mov w11, w1
    mov w12, w3
    mov w3, w5
1:  mov w1, w11
2:  bl mset
    add w1, w1, #1
    cmp w1, w12
    b.le 2b
    add w2, w2, #1
    cmp w2, w4
    b.le 1b
    ret x15
.macro MFILL x0, y0, x1, y1, value
    mov x0, x21
    mov w1, #(\x0)
    mov w2, #(\y0)
    mov w3, #(\x1)
    mov w4, #(\y1)
    MOV32 w5, (\value)
    bl mfill
.endm
; mstep(w9 direction) -> w9 dx, w10 dy on a plan. Changes x16. Leaf.
mstep:
    ADR x16, dirs
    add x16, x16, w9, uxtw #2
    ldrsb w9, [x16]
    ldrsb w10, [x16, #2]
    ret

; mansion(w0 x, w1 y, w2 z, w3 rotation) -> w0 1
mansion:
    ENTER MA_BYTES
    mov x20, sp
    mov x24, x0
    mov x25, x1
    mov x26, x2
    mov x27, x3
    mov x0, sp
    mov w1, #MA_BYTES
    bl _bzero
    stp w24, w25, [x20, #MA_ORG]
    stp w26, w27, [x20, #MA_ORG+8]
    bl mplan
    bl mbuild
    ldr w9, [x20, #MA_BAD]
    cmp w9, #0
    cset w0, eq
    LEAVE

; mplan: the three floors (MansionGrid::new)
mplan:
    ENTER
    add x21, x20, #MA_BASE
    MFILL M_EX, M_EY, M_EX+1, M_EY+1, 3
    MFILL M_EX-1, M_EY, M_EX-1, M_EY+1, 2
    MFILL M_EX+2, M_EY-2, M_EX+3, M_EY+3, 5
    MFILL M_EX+1, M_EY-2, M_EX+1, M_EY-1, 1
    MFILL M_EX+1, M_EY+2, M_EX+1, M_EY+3, 1
    MFILL M_EX-1, M_EY-1, M_EX-1, M_EY-1, 1
    MFILL M_EX-1, M_EY+2, M_EX-1, M_EY+2, 1
    MFILL 0, 0, 11, 1, 5
    MFILL 0, 9, 11, 11, 5
    mov w1, #M_EX
    mov w2, #M_EY-2
    mov w3, #4
    mov w4, #6
    bl mcorr
    mov w1, #M_EX
    mov w2, #M_EY+3
    mov w3, #4
    mov w4, #6
    bl mcorr
    mov w1, #M_EX-2
    mov w2, #M_EY-1
    mov w3, #4
    mov w4, #3
    bl mcorr
    mov w1, #M_EX-2
    mov w2, #M_EY+2
    mov w3, #4
    mov w4, #3
    bl mcorr
    bl mclean
    add x22, x20, #MA_ROOMS
    bl mrooms
    add x22, x22, #MG_BYTES
    bl mrooms
    add x21, x20, #MA_ROOMS
    MFILL M_EX+1, M_EY, M_EX+1, M_EY+1, MF_CORRIDOR
    add x21, x21, #MG_BYTES
    MFILL M_EX+1, M_EY, M_EX+1, M_EY+1, MF_CORRIDOR
    bl mthird
    add x21, x20, #MA_THIRD
    add x22, x20, #MA_ROOMS
    add x22, x22, #2*MG_BYTES
    bl mrooms
    LEAVE

; mcorr(w1 x, w2 y, w3 heading, w4 depth): a corridor of plan x21 and those behind it (corridor)
mcorr:
    cmp w4, #0
    b.le Lret
    ENTER 16
    mov w24, w1
    mov w25, w2
    mov w26, w3
    mov w27, w4
    mov w9, w3
    bl mstep
    mov w22, w9
    mov w23, w10
    mov x0, x21
    mov w3, #1
    bl mset
    add w1, w24, w22
    add w2, w25, w23
    bl msetif
    mov w28, #8
1:  LINT 4
    ADR x9, mfrom2d
    ldrb w9, [x9, w0, uxtw]
    str w9, [sp]
    eor w10, w26, #1
    cmp w9, w10
    b.eq 3f
    cmp w9, #5
    b.ne 2f
    add x0, x19, #SW_LR
    bl _lr_bool
    cbnz w0, 3f
2:  ldr w9, [sp]
    bl mstep
    add w11, w24, w22
    add w12, w25, w23
    add w11, w11, w9
    add w12, w12, w10
    stp w11, w12, [sp, #4]
    mov w13, w9
    mov x0, x21
    mov w1, w11
    mov w2, w12
    bl mget
    cbnz w0, 3f
    mov x0, x21
    add w1, w1, w13
    add w2, w2, w10
    bl mget
    cbnz w0, 3f
    ldp w1, w2, [sp, #4]
    ldr w3, [sp]
    sub w4, w27, #1
    bl mcorr
    b 4f
3:  subs w28, w28, #1
    b.ne 1b
4:  ADR x9, cwise
    ldrb w9, [x9, w26, uxtw]
    bl mstep
    mov w27, w9                     ; to the right
    mov w28, w10
    mov x0, x21
    mov w3, #2
    add w1, w24, w27
    add w2, w25, w28
    bl msetif
    add w1, w1, w27
    add w2, w2, w28
    bl msetif
    sub w1, w24, w27
    sub w2, w25, w28
    bl msetif
    sub w1, w1, w27
    sub w2, w2, w28
    bl msetif
    add w24, w24, w22
    add w25, w25, w23
    add w1, w24, w27
    add w2, w25, w28
    bl msetif
    sub w1, w24, w27
    sub w2, w25, w28
    bl msetif
    add w1, w24, w22
    add w2, w25, w23
    bl msetif
    LEAVE

; mclean: fills the notches of plan x21 (clean_edges until nothing changes)
mclean:
    ENTER
1:  mov w28, #0
    mov w25, #0
2:  mov w24, #0
3:  mov x0, x21
    mov w1, w24
    mov w2, w25
    bl mget
    cbnz w0, 5f
    mov w26, #0                     ; the four sides
    mov w27, #0                     ; the four corners
    ADR x23, mround
    mov w22, #0
4:  ldrsb w1, [x23], #1
    ldrsb w2, [x23], #1
    add w1, w1, w24
    add w2, w2, w25
    mov x0, x21
    bl mhouse
    cmp w22, #4
    csel w10, w0, wzr, lo
    csel w11, wzr, w0, lo
    add w26, w26, w10
    add w27, w27, w11
    add w22, w22, #1
    cmp w22, #8
    b.ne 4b
    cmp w26, #3
    b.hs 7f
    cmp w26, #2                     ; two sides need open corners
    b.ne 5f
    cmp w27, #1
    b.hi 5f
7:  mov x0, x21
    mov w1, w24
    mov w2, w25
    mov w3, #2
    bl mset
    mov w28, #1
5:  add w24, w24, #1
    cmp w24, #MG
    b.ne 3b
    add w25, w25, #1
    cmp w25, #MG
    b.ne 2b
    cbnz w28, 1b
    LEAVE

; mrooms: divides the room cells of plan x21 into rooms, in x22 (identify_rooms)
mrooms:
    ENTER 32
    add x23, x20, #MA_LIST
    mov w24, #0                     ; how many
    mov w2, #0
1:  mov w1, #0
2:  mov x0, x21
    bl mget
    cmp w0, #2
    b.ne 3f
    add x9, x23, w24, uxtw #1
    strb w1, [x9]
    strb w2, [x9, #1]
    add w24, w24, #1
3:  add w1, w1, #1
    cmp w1, #MG
    b.ne 2b
    add w2, w2, #1
    cmp w2, #MG
    b.ne 1b
    cbz w24, 99f
    mov w25, w24
4:  cmp w25, #2
    b.lo 5f
    add x0, x19, #SW_LR
    mov w1, w25
    bl _lr_bound
    sub w25, w25, #1
    ldrh w9, [x23, w25, uxtw #1]
    ldrh w10, [x23, w0, uxtw #1]
    strh w10, [x23, w25, uxtw #1]
    strh w9, [x23, w0, uxtw #1]
    b 4b
5:  mov w28, #10                    ; number of the room
Lmr_next:
    ldrb w25, [x23], #1
    ldrb w26, [x23], #1
    mov x0, x22
    mov w1, w25
    mov w2, w26
    bl mget
    cbnz w0, Lmr_skip
    mov w27, #0                     ; free neighbours
    ADR x11, mnear
    mov w12, #1
1:  ldrsb w1, [x11], #1
    ldrsb w2, [x11], #1
    add w1, w1, w25
    add w2, w2, w26
    mov x0, x22
    bl mget
    cbnz w0, 2f
    mov x0, x21
    bl mget
    cmp w0, #2
    b.ne 2f
    orr w27, w27, w12
2:  lsl w12, w12, #1
    tbz w12, #7, 1b
    ADR x11, mgrow
    sub x11, x11, #6
3:  add x11, x11, #6
    ldrb w9, [x11]
    bics wzr, w9, w27
    b.ne 3b
    ldrsb w9, [x11, #1]
    ldrsb w10, [x11, #2]
    ldrsb w12, [x11, #3]
    ldrsb w13, [x11, #4]
    ldrb w14, [x11, #5]
    add w9, w9, w25
    add w10, w10, w25
    add w12, w12, w26
    add w13, w13, w26
    stp w9, w10, [sp]               ; x0, x1
    stp w12, w13, [sp, #8]          ; y0, y1
    orr w27, w28, w14, lsl #16
    add x0, x19, #SW_LR
    bl _lr_bool
    ldp w9, w10, [sp]
    cmp w0, #0
    csel w25, w9, w10, ne           ; the door
    add x0, x19, #SW_LR
    bl _lr_bool
    ldp w9, w10, [sp, #8]
    cmp w0, #0
    csel w26, w9, w10, ne
    mov w14, #MF_ORIGIN | MF_DOOR
    bl medge
    b.eq 5f
    bl mswapx
    bl mswapy
    bl medge
    b.eq 5f
    bl mswapy
    bl medge
    b.eq 5f
    bl mswapx
    bl mswapy
    bl medge
    b.eq 5f
    mov w14, #MF_ORIGIN
    ldr w25, [sp]
    ldr w26, [sp, #8]
5:  mov x0, x22
    ldr w2, [sp, #8]
6:  ldr w1, [sp]
7:  cmp w1, w25
    ccmp w2, w26, #0, eq
    csel w3, w14, wzr, eq
    orr w3, w3, w27
    bl mset
    add w1, w1, #1
    ldr w9, [sp, #4]
    cmp w1, w9
    b.le 7b
    add w2, w2, #1
    ldr w9, [sp, #12]
    cmp w2, w9
    b.le 6b
    add w28, w28, #1
Lmr_skip:
    subs w24, w24, #1
    b.ne Lmr_next
99: LEAVE
mswapx:                             ; the door on the other side. Leaf.
    ldp w9, w10, [sp]
    add w9, w9, w10
    sub w25, w9, w25
    ret
mswapy:
    ldp w9, w10, [sp, #8]
    add w9, w9, w10
    sub w26, w9, w26
    ret
medge:                              ; `b.eq` when a corridor of x21 is next to w25, w26. Changes w0-w2, w9, w10, x15
    mov x15, x30
    mov w10, #2
1:  ADR x16, dirs
    add x16, x16, w10, uxtw #2
    ldrsb w1, [x16]
    ldrsb w2, [x16, #2]
    add w1, w1, w25
    add w2, w2, w26
    mov x0, x21
    bl mget
    cmp w0, #1
    b.eq 2f
    add w10, w10, #1
    cmp w10, #6
    b.ne 1b
    cmp w10, #0
2:  ret x15

; mhalf(x22 rooms, w24 x, w25 y, w26 room number) -> w9 side the other half of the room is at, 0 none.
; Changes w0-w2, w10-w12, x15, x16 (room_direction_1x2)
mhalf:
    mov x15, x30
    mov w11, #0
1:  ADR x16, nesw
    ldrb w12, [x16, w11, uxtw]
    mov w9, w12
    bl mroomat
    b.eq 2f
    add w11, w11, #1
    cmp w11, #4
    b.ne 1b
    mov w12, #0
2:  mov w9, w12
    ret x15
; mroomat(w9 side, as above): `b.eq` when the neighbour is of room w26 (is_room_id). Changes w0-w2, w9, w10, x16
mroomat:
    ADR x16, dirs
    add x16, x16, w9, uxtw #2
    ldrsb w1, [x16]
    ldrsb w2, [x16, #2]
    add w1, w1, w24
    add w2, w2, w25
    mov x0, x22
    mov x10, x30
    bl mget
    mov x30, x10
    and w0, w0, #0xffff
    cmp w0, w26
    ret

; mthird: the plan of the third floor (setup_third_floor)
mthird:
    ENTER 16
    add x21, x20, #MA_THIRD
    add x22, x20, #MA_ROOMS
    add x22, x22, #MG_BYTES
    add x23, x20, #MA_LIST
    mov w27, #0
    mov w2, #0
1:  mov w1, #0
2:  mov x0, x22
    bl mget
    MOV32 w10, MF_DOOR | 0xf0000
    and w0, w0, w10
    MOV32 w10, MF_DOOR | 0x20000
    cmp w0, w10
    b.ne 3f
    add x9, x23, w27, uxtw #1
    strb w1, [x9]
    strb w2, [x9, #1]
    add w27, w27, #1
3:  add w1, w1, #1
    cmp w1, #MG
    b.ne 2b
    add w2, w2, #1
    cmp w2, #MG
    b.ne 1b
    cbz w27, 8f
    add x0, x19, #SW_LR
    mov w1, w27
    bl _lr_bound
    add x9, x23, w0, uxtw #1
    ldrb w24, [x9]                  ; the room of the stairs
    ldrb w25, [x9, #1]
    mov x0, x22
    mov w1, w24
    mov w2, w25
    bl mget
    mov w23, w0
    orr w3, w0, #MF_STAIRS
    mov x0, x22
    bl mset
    and w26, w23, #0xffff
    bl mhalf
    cbz w9, 99f
    bl mstep
    add w26, w24, w9                ; its other half
    add w27, w25, w10
    mov w28, #0
4:  mov w2, w28
    mov w1, #0
5:  add x0, x20, #MA_BASE
    bl mhouse
    mov w3, #5
    cbz w0, 6f
    mov w3, #3
    cmp w1, w24
    ccmp w2, w25, #0, eq
    b.eq 6f
    cmp w1, w26
    ccmp w2, w27, #0, eq
    b.ne 7f
    add x0, x22, #MG_BYTES
    MOV32 w3, MF_CORRIDOR
    bl mset
    mov w3, #3
6:  mov x0, x21
    bl mset
7:  add w1, w1, #1
    cmp w1, #MG
    b.ne 5b
    add w28, w28, #1
    cmp w28, #MG
    b.ne 4b
    mov w28, #0                     ; ways a corridor can go
    mov w11, #0
1:  ADR x9, nesw
    ldrb w12, [x9, w11, uxtw]
    mov w9, w12
    bl mstep
    add w1, w26, w9
    add w2, w27, w10
    mov x0, x21
    bl mget
    cbnz w0, 2f
    add x9, sp, w28, uxtw
    strb w12, [x9]
    add w28, w28, #1
2:  add w11, w11, #1
    cmp w11, #4
    b.ne 1b
    cbz w28, 7f
    add x0, x19, #SW_LR
    mov w1, w28
    bl _lr_bound
    ldrb w3, [sp, w0, uxtw]
    mov w9, w3
    bl mstep
    add w1, w26, w9
    add w2, w27, w10
    mov w4, #4
    bl mcorr
    bl mclean
    b 99f
7:  mov x0, x22
    mov w1, w24
    mov w2, w25
    mov w3, w23
    bl mset
8:  MFILL 0, 0, 11, 11, 5
99: LEAVE

; mput(x0 name, w1 east, w2 up, w3 south, w4 turn, w5 mirror, w6 number behind the name or 0): one piece
mput:
    ENTER 64
    ADR x9, mdirname
    ldr q0, [x9]
    ldur q1, [x9, #27-16]           ; 27 characters
    str q0, [sp]
    stur q1, [sp, #27-16]
    add x9, sp, #27
1:  ldrb w10, [x0], #1
    strb w10, [x9], #1
    cbnz w10, 1b
    cbz w6, 2f
    add w6, w6, #'0'
    strb w6, [x9, #-1]
    strb wzr, [x9]
2:  ldp w9, w10, [x20, #MA_CELL]
    ldr w11, [x20, #MA_CELL+8]
    add w1, w1, w9
    add w12, w2, w10
    add w2, w3, w11
    ldr w10, [x20, #MA_ROT]
    mov w6, w5
    add w5, w4, w10
    and w5, w5, #3
    bl mturn
    ldp w9, w10, [x20, #MA_ORG]
    ldr w11, [x20, #MA_ORG+8]
    add w4, w2, w11
    add w2, w1, w9
    add w3, w12, w10
    mov w1, #PK_MANSION
    mov w7, #0
    mov x0, sp
    bl tpiece
    cbnz x0, 9f
    mov w9, #1
    str w9, [x20, #MA_BAD]
9:  LEAVE
.macro MPUT name, east, up, south, turn=#0
    mov w1, \east
    mov w2, \up
    mov w3, \south
    mov w4, \turn
    mov w5, #0
    mov w6, #0
    CSTR x0, "\name"
    bl mput
.endm

; mcell(w0 floor height, w1 x, w2 y): what is put next counts from there (grid_pos). Leaf.
mcell:
    lsl w1, w1, #3
    lsl w2, w2, #3
    sub w1, w1, #(M_EX+1)*8
    sub w2, w2, #(M_EY+1)*8 - 8
    stp w1, w0, [x20, #MA_CELL]
    str w2, [x20, #MA_CELL+8]
    ret

; mbuild: the pieces of the planned house (Placer::create)
mbuild:
    ENTER ML_BYTES*2
    MPUT entrance, #-9, #0, #0
    add x21, x20, #MA_BASE
    stp wzr, wzr, [sp]
    mov w9, #16
    stp w9, wzr, [sp, #8]
    CSTR x9, "wall_flat"
    str x9, [sp, #ML_NAME]
    mov w9, #8
    stp wzr, w9, [sp, #ML_BYTES]
    mov w9, #16
    stp w9, wzr, [sp, #ML_BYTES+8]
    CSTR x9, "wall_window"
    str x9, [sp, #ML_BYTES+ML_NAME]
    mov x22, sp
    mov w1, #M_EX+1
    mov w2, #M_EY+1
    mov w3, #M_EX+1
    mov w4, #M_EY
    bl mwalls
    add x22, sp, #ML_BYTES
    mov w1, #M_EX+1
    mov w2, #M_EY+1
    mov w3, #M_EX+1
    mov w4, #M_EY
    bl mwalls
    ; the walls of the third floor begin at its first cell
    add x21, x20, #MA_THIRD
    mov w25, #0
1:  mov w24, #MG-1
2:  mov x0, x21
    mov w1, w24
    mov w2, w25
    bl mhouse
    cbnz w0, 3f
    subs w24, w24, #1
    b.pl 2b
    add w25, w25, #1
    cmp w25, #MG
    b.ne 1b
    b 4f
3:  ldp w9, w10, [sp]
    ldr w11, [sp, #8]
    add w9, w9, w24, lsl #3
    add w11, w11, w25, lsl #3
    sub w9, w9, #(M_EX+1)*8
    sub w11, w11, #(M_EY+1)*8 - 8
    add w10, w10, #19
    stp w9, w10, [sp, #ML_BYTES]
    str w11, [sp, #ML_BYTES+8]
    ldr w9, [sp, #ML_TURN]
    str w9, [sp, #ML_BYTES+ML_TURN]
    bl mwall
    mov w1, w24
    mov w2, w25
    mov w3, w24
    mov w4, w25
    bl mwalls
4:  add x21, x20, #MA_BASE
    add x22, x20, #MA_THIRD
    mov w23, #16
    bl mroof
    mov x21, x22
    mov x22, #0
    mov w23, #27
    bl mroof
    mov w23, #0
5:  bl mfloor
    add w23, w23, #1
    cmp w23, #3
    b.ne 5b
    LEAVE

; mrel(x22 ML, w1 east, w2 south): goes there, as the wall looks. Changes w1, w2, w9, w10, w13, x15. Leaf.
mrel:
    mov x15, x30
    ldr w10, [x22, #ML_TURN]
    bl mturn
    ldr w9, [x22]
    ldr w10, [x22, #8]
    add w9, w9, w1
    add w10, w10, w2
    str w9, [x22]
    str w10, [x22, #8]
    ret x15
.macro MREL east, south
    mov w1, #\east
    mov w2, #\south
    bl mrel
.endm
; mwall(x22 ML): one piece of wall, and on (wall_piece)
mwall:
    ENTER
    stur xzr, [x20, #MA_CELL]
    str wzr, [x20, #MA_CELL+8]
    MREL 7, 0
    ldr x0, [x22, #ML_NAME]
    bl 1f
    MREL -7, 8
    LEAVE
1:  ldp w1, w2, [x22]
    ldp w3, w4, [x22, #8]
    mov w5, #0
    mov w6, #0
    b mput

; mwalls(x21 plan, x22 ML, w1, w2 first cell, w3, w4 last cell): once around (outer_walls)
mwalls:
    ENTER
    mov w24, w1
    mov w25, w2
    mov w26, w3
    mov w27, w4
    mov w28, #3                     ; south
1:  ADR x9, cwise
    ldrb w9, [x9, w28, uxtw]
    eor w9, w9, #1
    bl mstep
    mov w11, w9
    mov w12, w10
    mov w9, w28
    bl mstep
    add w23, w24, w9
    add w10, w25, w10
    str w10, [x29, #168]            ; free in the frame
    mov x0, x21
    mov w1, w23
    mov w2, w10
    bl mhouse
    cbz w0, 2f
    mov x0, x21
    ldr w2, [x29, #168]
    add w1, w23, w11
    add w2, w2, w12
    bl mhouse
    mov w24, w23
    ldr w25, [x29, #168]
    cbz w0, 4f
    MREL 8, 6                       ; a corner to the left
    ldr w9, [x22, #ML_TURN]
    add w9, w9, #3
    and w9, w9, #3
    str w9, [x22, #ML_TURN]
    ADR x9, cwise
    ldrb w28, [x9, w28, uxtw]
    eor w28, w28, #1
    b 5f
2:  MREL 0, -1                      ; a corner to the right
    stur xzr, [x20, #MA_CELL]
    str wzr, [x20, #MA_CELL+8]
    ldp w1, w2, [x22]
    ldp w3, w4, [x22, #8]
    mov w5, #0
    mov w6, #0
    CSTR x0, "wall_corner"
    bl mput
    MREL 6, -7
    ldr w9, [x22, #ML_TURN]
    add w9, w9, #1
    and w9, w9, #3
    str w9, [x22, #ML_TURN]
    ADR x9, cwise
    ldrb w28, [x9, w28, uxtw]
4:  bl 6f
    b.eq 9f
    bl mwall
5:  bl 6f
    b.ne 1b
9:  LEAVE
6:  cmp w24, w26
    ccmp w25, w27, #0, eq
    ccmp w28, #3, #0, eq
    ret

; mroof(x21 plan, x22 plan above or 0, w23 height)
mroof:
    ENTER 16
    ADR x26, mroof1
    mov w27, #0                     ; 1: cells with a floor above
    bl 1f
    cbz x22, 9f
    ADR x26, mroof2
    mov w27, #1
    bl 1f
9:  ADR x26, mroof3
    mov w27, #0
    bl 1f
    LEAVE
1:  ENTER
    mov w25, #0
2:  mov w24, #0
3:  mov x0, x21
    mov w1, w24
    mov w2, w25
    bl mhouse
    cbz w0, 8f
    mov w0, #0
    cbz x22, 4f
    mov x0, x22
    bl mhouse
4:  cmp w0, w27
    b.ne 8f
    mov w0, w23
    bl mcell
    mov w28, #0
    ADR x11, mround
    mov w12, #1
5:  ldrsb w1, [x11], #1
    ldrsb w2, [x11], #1
    add w1, w1, w24
    add w2, w2, w25
    mov x0, x21
    bl mhouse
    cmp w0, #0
    csel w9, w12, wzr, ne
    orr w28, w28, w9
    lsl w12, w12, #1
    tbz w12, #8, 5b
    str x26, [x29, #160]
6:  ldrb w9, [x26]
    cmp w9, #255
    b.eq 7f
    ldrb w10, [x26, #1]
    ldrb w11, [x26, #2]
    tst w10, w28
    b.ne 10f
    bics wzr, w11, w28
    b.ne 10f
    ADR x0, mroofs
    mov w1, w9
    bl nth
    ldrsb w1, [x26, #3]
    ldrsb w2, [x26, #4]
    ldrsb w3, [x26, #5]
    ldrb w4, [x26, #6]
    mov w5, #0
    mov w6, #0
    bl mput
10: add x26, x26, #7
    b 6b
7:  ldr x26, [x29, #160]
8:  add w24, w24, #1
    cmp w24, #MG
    b.ne 3b
    add w25, w25, #1
    cmp w25, #MG
    b.ne 2b
    LEAVE

; mfloor(w23 floor): corridors, inner walls and rooms
.set MW_WALL, 0             ; its frame: cstr
.set MW_DOOR, 8
.set MW_DATA, 16            ; u32 what the plan of the rooms says
.set MW_SIDE, 20            ; u32 the door: side, 1 none but it is the origin, 0 nothing
.set MW_THIRD, 24           ; u32 the way up of the third floor
.set MW_LIST, 28            ; u8[4]
mfloor:
    ENTER 32
    add x21, x20, #MA_BASE
    cmp w23, #2
    b.ne 1f
    add x21, x20, #MA_THIRD
1:  mov w9, #MG_BYTES
    add x22, x20, #MA_ROOMS
    umaddl x22, w23, w9, x22
    lsl w27, w23, #3                ; its height
    cmp w23, #2
    add w9, w27, #3
    csel w27, w9, w27, eq
    mov w25, #0
Lmf_cy:
    mov w24, #0
Lmf_cx:
    mov x0, x21
    mov w1, w24
    mov w2, w25
    bl mget
    cmp w0, #1
    b.ne Lmf_cnext
    mov w0, w27
    bl mcell
    MPUT corridor_floor, #0, #0, #0
    mov w9, #2
    bl mopen
    b.ne 1f
    MPUT carpet_north, #1, #1, #0
1:  mov w9, #5
    bl mopen
    b.ne 1f
    MPUT carpet_east, #5, #1, #1
1:  mov w9, #3
    bl mopen
    b.ne 1f
    mov w1, #-1
    mov w3, #5
    CSTR x0, "carpet_south_"
    bl mnumbered
1:  mov w9, #4
    bl mopen
    b.ne Lmf_cnext
    mov w1, #-1
    mov w3, #-1
    CSTR x0, "carpet_west_"
    bl mnumbered
Lmf_cnext:
    add w24, w24, #1
    cmp w24, #MG
    b.ne Lmf_cx
    add w25, w25, #1
    cmp w25, #MG
    b.ne Lmf_cy

    mov w25, #0
Lmf_ry:
    mov w24, #0
Lmf_rx:
    mov x0, x21
    mov w1, w24
    mov w2, w25
    bl mget
    mov w28, w0
    mov x0, x22
    bl mget
    str w0, [sp, #MW_DATA]
    and w26, w0, #0xffff
    cmp w28, #2
    b.eq 1f
    cmp w28, #3
    ccmp w23, #2, #0, eq
    b.ne Lmf_rnext
1:  ubfx w9, w0, #23, #1
    cmp w28, #3
    csel w9, w9, wzr, eq
    str w9, [sp, #MW_THIRD]
    ; which way the door is
    mov w28, #0
    tbz w0, #21, 4f
    mov w11, #0
2:  ADR x9, nesw
    ldrb w12, [x9, w11, uxtw]
    mov w9, w12
    bl mside
    cmp w0, #1
    b.ne 3f
    add x9, sp, #MW_LIST
    strb w12, [x9, w28, uxtw]
    add w28, w28, #1
3:  add w11, w11, #1
    cmp w11, #4
    b.ne 2b
4:  cbz w28, 5f
    add x0, x19, #SW_LR
    mov w1, w28
    bl _lr_bound
    add x9, sp, #MW_LIST
    ldrb w28, [x9, w0, uxtw]
    b 6f
5:  ldr w9, [sp, #MW_DATA]
    ubfx w28, w9, #20, #1
6:  str w28, [sp, #MW_SIDE]
    mov w0, w27
    mov w1, w24
    mov w2, w25
    bl mcell
    ldr w9, [x20, #MA_CELL]
    sub w9, w9, #1
    str w9, [x20, #MA_CELL]
    ; walls: west and south to every other room, east and north to corridors
    mov w9, #4
    bl mside
    sub w0, w0, #1
    cmp w0, #4
    b.hs 1f
    mov w9, #4
    bl mroomat
    b.eq 1f
    mov w9, #4
    mov w1, #0
    mov w3, #0
    mov w4, #0
    bl minner
1:  ldr w28, [sp, #MW_THIRD]
    cbnz w28, 1f
    mov w9, #5
    bl mside
    cmp w0, #1
    b.ne 1f
    mov w9, #5
    mov w1, #8
    mov w3, #0
    mov w4, #0
    bl minner
1:  mov w9, #3
    bl mside
    sub w0, w0, #1
    cmp w0, #4
    b.hs 1f
    mov w9, #3
    bl mroomat
    b.eq 1f
    mov w9, #3
    mov w1, #7
    mov w3, #7
    mov w4, #1
    bl minner
1:  cbnz w28, 1f
    mov w9, #2
    bl mside
    cmp w0, #1
    b.ne 1f
    mov w9, #2
    mov w1, #7
    mov w3, #-1
    mov w4, #1
    bl minner
1:  ldr w28, [sp, #MW_SIDE]
    ldr w9, [sp, #MW_DATA]
    ubfx w9, w9, #16, #4
    cmp w9, #1
    b.eq Lmf_1x1
    cbz w28, Lmf_rnext
    cmp w9, #2
    b.eq Lmf_1x2
    cmp w9, #4
    b.ne Lmf_rnext
    cmp w28, #1
    b.eq Lmf_2x2s
    ADR x9, cwise
    ldrb w11, [x9, w28, uxtw]
    mov w9, w11
    bl mroomat
    cset w9, ne
    eor w2, w11, w9                 ; or the other way
    ADR x3, m2x2
    b Lmf_long
Lmf_2x2s:
    MPUT 2x2_s1, #1, #0, #0
    b Lmf_rnext
Lmf_1x2:
    bl mhalf
    cbz w9, Lmf_rnext
    mov w2, w9
    ADR x3, m1x2
Lmf_long:                           ; w28 the door, w2 the other half, x3 table
    ldrb w9, [x3]
    cbz w9, Lmf_rnext
    ldrb w10, [x3, #1]
    cmp w9, w28
    ccmp w10, w2, #0, eq
    b.eq 1f
    add x3, x3, #7
    b Lmf_long
1:  mov x28, x3
    ldrb w0, [x28, #2]
    ldr w1, [sp, #MW_DATA]
    bl mroom
    ldrsb w1, [x28, #3]
    mov w2, #0
    ldrsb w3, [x28, #4]
    ldrb w4, [x28, #5]
    ldrb w5, [x28, #6]
    bl mput
    b Lmf_rnext
Lmf_1x1:
    mov w0, #MR_1X1
    mov w1, #0
    bl mroom
    mov w1, #1
    mov w3, #0
    mov w4, #0
    cmp w28, #5
    b.eq 3f
    mov w3, #6
    mov w4, #3
    cmp w28, #2
    b.eq 3f
    mov w1, #7
    mov w4, #2
    cmp w28, #4
    b.eq 3f
    mov w3, #0
    mov w4, #1
    cmp w28, #3
    b.eq 3f
    mov w0, #MR_1X1S
    mov w1, #0
    bl mroom
    mov w1, #1
    mov w3, #0
    mov w4, #0
3:  mov w2, #0
    mov w5, #0
    bl mput
Lmf_rnext:
    add w24, w24, #1
    cmp w24, #MG
    b.ne Lmf_rx
    add w25, w25, #1
    cmp w25, #MG
    b.ne Lmf_ry
    LEAVE

; mside(w9 side) -> w0 what plan x21 has there, seen from w24, w25. Changes w1, w2, w9, x10, x16
mside:
    ADR x16, dirs
    add x16, x16, w9, uxtw #2
    ldrsb w1, [x16]
    ldrsb w2, [x16, #2]
    add w1, w1, w24
    add w2, w2, w25
    mov x0, x21
    mov x10, x30
    bl mget
    ret x10
; mopen(w9 side): `b.eq` when a carpet leads on there
mopen:
    mov x15, x30
    bl mside
    cmp w0, #1
    b.eq 1f
    mov x0, x22
    bl mget
    mvn w0, w0
    tst w0, #MF_CORRIDOR
1:  ret x15
; mnumbered(x0 name, w1 east, w3 south, w4 is 0): of the ground floor 1, else 2
mnumbered:
    mov w2, #0
    mov w4, #0
; as above with w4 turn
mfloored:
    mov w5, #0
    cmp w23, #0
    mov w6, #1
    cinc w6, w6, ne
    b mput
; minner(w9 side, w1 east, w3 south, w4 turn): a wall, or the door when it is at that side w28..
minner:
    ldr w10, [sp, #MW_SIDE]
    mov w2, #0
    CSTR x0, "indoors_wall_"
    CSTR x11, "indoors_door_"
    cmp w9, w10
    csel x0, x11, x0, eq
    b mfloored
; mroom(w0 MR_*, w1 data of the room) -> x0 name, w6 number: draws one (room_name)
mroom:
    ENTER
    mov w24, w0
    cmp w23, #0
    cset w9, ne
    add w25, w9, w0, lsl #1
    cbz w9, 1f
    tbz w1, #22, 1f                 ; stairs
    cmp w24, #MR_SIDE
    CSTR x0, "1x2_c_stairs"
    b.eq 2f
    cmp w24, #MR_FRONT
    CSTR x0, "1x2_d_stairs"
    b.eq 2f
1:  ADR x9, mrcount
    ldrb w1, [x9, w25, uxtw]
    add x0, x19, #SW_LR
    bl _lr_bound
    add w26, w0, #1
    ADR x0, mrnames
    mov w1, w25
    bl nth
    mov w6, w26
    LEAVE
2:  mov w6, #0
    LEAVE

pl_mansion:
    ENTER
    ldp w1, w2, [x20, #PI_POS]
    ldr w3, [x20, #PI_POS+8]
    mov w4, #TPF_WET | TPF_NOENT    ; mobs come from the marks
    bl tpset
    mov w0, #OP_IGNORE
    mov w1, #1
    mov w2, #0
    bl op
    bl tpgo
    cbz w0, 9f
    ADR x3, mansionmark
    bl tpmarks
9:  LEAVE
mansionmark:
    MARK
    CSTR x0, "Chest"
    bl starts
    b.ne 3f
    mov w9, #0                      ; north, like the order of rotations
    cmp w28, #5
    b.eq 2f
    ISMARK "ChestWest"
    mov w9, #3
    b.eq 1f
    ISMARK "ChestEast"
    mov w9, #1
    b.eq 1f
    ISMARK "ChestSouth"
    mov w9, #2
    b.eq 1f
    mov w9, #0
1:  ldrb w10, [x20, #PI_ROT]
    add w9, w9, w10
    and w9, w9, #3
2:  ADR x10, nesw
    ldrb w9, [x10, w9, uxtw]
    add w9, w9, #S_chestn - 2
    PSTN 5, 9
    mov w1, w24
    mov w2, w25
    mov w3, w26
    mov w4, #LT_mansion
    bl wchest
    LEAVE
3:  ISMARK "Mage"
    CSTR x9, "minecraft:evoker"
    mov w10, #1
    b.eq 4f
    ISMARK "Warrior"
    CSTR x9, "minecraft:vindicator"
    mov w10, #1
    b.eq 4f
    ISMARK "Group of Allays"
    b.ne 9f
    add x0, x21, #DW_LRND
    mov w1, #3
    bl _gr_bound
    add w10, w0, #1
    CSTR x9, "minecraft:allay"
4:  mov x27, x9
    mov w28, w10
5:  mov w1, w24
    mov w2, w25
    mov w3, w26
    mov x4, x27
    mov w5, #3
    bl mob
    subs w28, w28, #1
    b.ne 5b
    mov x0, x21
    mov w1, w24
    mov w2, w25
    mov w3, w26
    PST 4, air
    mov w5, #UPD_CLIENTS
    bl _sg_set
9:  LEAVE

; cellar: cobblestone below the lowest blocks of a mansion, down to the ground (after_place)
cellar:
    ENTER 32
    ldr x9, [x19, #SW_SR]
    ldr x23, [x9, #SR_PC]
    ldr w24, [x9, #SR_NPC]
    add x9, x9, #SR_PBOX
    ldr w25, [x9, #4]               ; its lowest y
    ldr w26, [x19, #SW_BOX]
1:  ldr w27, [x19, #SW_BOX+8]
2:  mov x9, x23                     ; in one of the pieces?
    mov w10, w24
3:  ldp w11, w12, [x9, #PI_BOX]
    ldp w13, w14, [x9, #PI_BOX+8]
    ldr w15, [x9, #PI_BOX+20]
    cmp w12, w25
    b.ne 4f
    cmp w26, w11
    b.lt 4f
    cmp w26, w14
    b.gt 4f
    cmp w27, w13
    b.lt 4f
    cmp w27, w15
    b.le 5f
4:  add x9, x9, #PI_BYTES
    subs w10, w10, #1
    b.ne 3b
    b 9f
5:  mov x0, x21
    mov w1, w26
    mov w2, w25
    mov w3, w27
    bl _dc_get
    SFLAGS 9, 0, x21
    tbnz w9, #0, 9f
    sub w28, w25, #1
6:  ldr w9, [x21, #DW_MINY]
    cmp w28, w9
    b.le 9f
    mov x0, x21
    mov w1, w26
    mov w2, w28
    mov w3, w27
    bl _dc_get
    SFLAGS 9, 0, x21
    TSTF 9, SFL_AIR | SFL_LIQUID
    b.eq 9f
    mov x0, x21
    PST 4, cobblestone
    mov w5, #UPD_CLIENTS
    bl _sg_set
    sub w28, w28, #1
    b 6b
9:  add w27, w27, #1
    ldr w9, [x19, #SW_BOX+20]
    cmp w27, w9
    b.le 2b
    add w26, w26, #1
    ldr w9, [x19, #SW_BOX+12]
    cmp w26, w9
    b.le 1b
    LEAVE

; ---------------------------------------------------------------- pieces in saves (createTag)

.section __TEXT,__const         ; not cstring_literals: the linker moves strings around there
; by PK_*; "" has rooms of its own
Lids:
    .asciz "", "btp", "tesh", "msroom", "mscorridor", "mscrossing", "msstairs", "iglu", "shipwreck", "orp", "rupo"
    .asciz "nefos", "", "", "tedp", "tejp", "omb", "", "ecp", "wmp"
; by WK_*, WF_*
Lwids:
    .asciz "shstart", "shs", "shph", "shlt", "shrt", "shrc", "shssd", "shsd", "sh5c", "shcc", "shli", "shpr", "shfc"
    .asciz "nebcr", "nebs", "nebcr", "nerc", "nesr", "nemt", "nece", "necsr", "nesc", "nescsc", "nescrt", "nesclt"
    .asciz "neccs", "nectb", "nebef"
Lrots:  .asciz "NONE", "CLOCKWISE_90", "CLOCKWISE_180", "COUNTERCLOCKWISE_90"
Lmirs:  .asciz "NONE", "LEFT_RIGHT", "FRONT_BACK"
Ldoors: .asciz "OPENING", "WOOD_DOOR", "GRATES", "IRON_DOOR"
Lplcs:  .asciz "on_land_surface", "partly_buried", "on_ocean_floor", "in_mountain", "underground", "in_nether"
; widths, heights and depths of what is scattered
Lsizes: .byte 7, 7, 9, 21, 15, 21, 12, 10, 15
; data2d of the directions 2..5
Ldata2d: .byte 2, 0, 1, 3
.text
.p2align 2
; TAG kind, name: x2 (s0 of a float) as a field of the compound x21 writes
.macro TAG kind, name
    mov x0, x21
    CSTR x1, "\name"
    bl _nbtw_\kind
.endm
; the bit \n of w22 as a flag
.macro FLAG n, name
    ubfx w2, w22, #\n, #1
    TAG byte, "\name"
.endm
; the string number \w of \list
.macro NTH list, w, name
    mov w1, \w
    ADR x0, \list
    bl nth
    mov x2, x0
    TAG string, "\name"
.endm
; the box at sp + \at as an array
.macro ARRAY at
    add x2, sp, #\at
    mov w3, #6
    mov x0, x21
.endm

; piece_id(const PI*, char out[27])
piece_id:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    ldrb w9, [x0, #PI_KIND]
    ldrb w10, [x0, #PW_KIND]
    ADR x0, Lids
    mov w1, w9
    cmp w9, #PK_STRONG
    ccmp w9, #PK_FORT, #4, ne
    b.ne 1f
    ADR x0, Lwids
    mov w1, w10
1:  bl nth
    ldr q0, [x0]                    ; the longest has ten letters
    ldr x9, [sp, #16]
    CSTR x10, "minecraft:"
    ldr x11, [x10]
    ldrh w12, [x10, #8]
    str x11, [x9]
    strh w12, [x9, #8]
    add x9, x9, #10
    str q0, [x9]
    strb wzr, [x9, #16]
    ldp x29, x30, [sp], #32
    ret

; _sp_saved(PI*, const NV *a start's child in a save, w2 1: take it over) -> w0 1 it is this piece, 0 it is not, and nothing
; happened. The other way round to _sp_save, for what placing changes: the height, a treasure's place, spider spawners. What is
; placed once at a place of its own (chests, witch, spawners of rooms) goes to PI_SEEN only: its chunk is decorated once
; anyway, and when a killed game has lost that chunk it must come again. (load of every piece)
.macro CHILD key                        ; its field -> w0 the type, NV at sp
    mov x0, sp
    mov x1, x20
    CSTR x2, "\key"
    bl _nbtr_get
.endm
.macro CHILDINT key                     ; -> w0, 0 without
    CHILD \key
    mov x0, sp
    bl _nbtr_int
.endm
.macro SEEN n, key
    CHILDINT \key
    tst w0, #0xff
    cset w0, ne
    orr w25, w25, w0, lsl #\n
.endm
FN _sp_saved
    ENTER NV_SIZE+32
    mov x19, x0
    mov x20, x1
    mov w21, w2
    ldrb w23, [x19, #PI_KIND]
    mov w25, #0
    CHILD "id"
    mov x0, x19
    add x1, sp, #NV_SIZE
    bl piece_id
    mov x0, sp
    add x1, sp, #NV_SIZE
    bl _nbtr_is
    cbz w0, 8f
    CHILD "BB"
    cmp w0, #11                     ; an array of ints
    b.ne 8f
    ldr w9, [sp, #NV_COUNT]
    cmp w9, #6
    b.ne 8f
    ldr x9, [sp, #NV_PTR]
    ldp w10, w11, [x9]
    ldp w12, w13, [x9, #8]
    ldp w14, w15, [x9, #16]
.irp r, 10, 11, 12, 13, 14, 15
    rev w\r, w\r
.endr
    ldp w1, w2, [x19, #PI_BOX]
    ldp w3, w4, [x19, #PI_BOX+8]
    ldp w5, w6, [x19, #PI_BOX+16]
    cmp w10, w1
    ccmp w12, w3, #0, eq
    ccmp w13, w4, #0, eq
    ccmp w15, w6, #0, eq
    b.ne 8f
    sub w24, w11, w2                ; how far it moved
    sub w9, w14, w5
    cmp w23, #PK_TREASURE
    b.eq 1f
    cmp w9, w24
    b.ne 8f
    cbz w24, 1f
    sub w9, w23, #PK_IGLOO          ; only these settle
    cmp w9, #PK_RUIN-PK_IGLOO
    b.ls 1f
    cmp w23, #PK_HUT
    ccmp w23, #PK_DESERT, #4, ne
    ccmp w23, #PK_JUNGLE, #4, ne
    b.ne 8f
1:  cbz w21, 7f
    cmp w23, #PK_TREASURE
    b.ne 2f
    cbz w24, 7f
    mov w9, #1
    stp w10, w11, [x19, #PI_D]
    stp w12, w9, [x19, #PI_D+8]
    b 7f
2:  sub w9, w23, #PK_IGLOO
    cmp w9, #PK_RUIN-PK_IGLOO
    b.hi 3f
    cmp w24, #0
    cset w26, ne
    cmp w23, #PK_WRECK
    b.ne 21f
    CHILDINT "height_adjusted"
    tst w0, #0xff
    cset w26, ne
21: cbz w26, 7f
    ldr w9, [x19, #PI_POS+4]
    add w9, w9, w24
    str w9, [x19, #PD_Y]
    strb w26, [x19, #PD_OK]
    b 7f
3:  cmp w23, #PK_HUT
    ccmp w23, #PK_DESERT, #4, ne
    ccmp w23, #PK_JUNGLE, #4, ne
    b.ne 5f
    CHILDINT "HPos"
    str w0, [x19, #PS_HPOS]
    ldp w9, w10, [x19, #PI_BOX]
    ldr w11, [x19, #PI_BOX+16]
    add w10, w10, w24
    add w11, w11, w24
    str w10, [x19, #PI_BOX+4]
    str w11, [x19, #PI_BOX+16]
    cmp w23, #PK_DESERT
    b.eq 4f
    b.hi 41f
    SEEN 0, "Witch"
    b 6f
4:  SEEN 0, "hasPlacedChest0"
    SEEN 1, "hasPlacedChest1"
    SEEN 2, "hasPlacedChest2"
    SEEN 3, "hasPlacedChest3"
    b 6f
41: SEEN 0, "placedMainChest"
    SEEN 1, "placedHiddenChest"
    SEEN 2, "placedTrap1"
    SEEN 3, "placedTrap2"
    b 6f
5:  cmp w23, #PK_CORRIDOR
    b.ne 51f
    SEEN 2, "hps"
    ldrb w9, [x19, #PM_BITS]
    orr w9, w9, w25
    strb w9, [x19, #PM_BITS]
    b 7f
51: cmp w23, #PK_STRONG
    ccmp w23, #PK_FORT, #4, ne
    b.ne 7f
    ldrb w24, [x19, #PW_KIND]
    cmp w23, #PK_FORT
    b.eq 52f
    SEEN 0, "Mob"
    SEEN 0, "Chest"
    b 6f
52: cmp w24, #WF_THRONE
    b.ne 53f
    SEEN 0, "Mob"
    b 6f
53: cmp w24, #WF_RIGHT
    ccmp w24, #WF_LEFT, #4, ne
    b.ne 7f
    CHILDINT "Chest"                ; one that is still to come
    ldrb w9, [x19, #PW_FLAGS]
    tst w0, #0xff
    cset w0, eq
    and w25, w9, w0
6:  strb w25, [x19, #PI_SEEN]
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; _sp_save(const PI*, x1 const SR*, x2 NW*, x3 const SG*) -> w0 1: the fields of a piece built by code, into the compound that is open.
; 0: it is in no save (the rooms of a monument, which are built again). Horizon: piece_tag, saved, save of every piece
FN _sp_save
    ENTER 80
    mov x19, x0
    mov x20, x1
    mov x21, x2
    str x3, [sp, #64]
    ldrb w23, [x19, #PI_KIND]
    cmp w23, #PK_MROOM
    b.eq 98f
    mov x0, x19
    add x1, sp, #32
    bl piece_id
    add x2, sp, #32
    TAG string, "id"
    ; box, as placed
    mov x0, x19
    bl _sp_dy
    mov w24, w0
    ldr q0, [x19, #PI_BOX]
    ldr d1, [x19, #PI_BOX+16]
    str q0, [sp]
    str d1, [sp, #16]
    ldr w9, [sp, #4]
    ldr w10, [sp, #16]
    add w9, w9, w24
    add w10, w10, w24
    str w9, [sp, #4]
    str w10, [sp, #16]
    cmp w23, #PK_TREASURE
    b.ne 2f
    ldr w9, [x19, #PI_D+12]
    cbz w9, 2f
    ldr d0, [x19, #PI_D]            ; where the chest came to stand
    ldr w9, [x19, #PI_D+8]
    str d0, [sp]
    str w9, [sp, #8]
    str d0, [sp, #12]
    str w9, [sp, #20]
2:  ARRAY 0
    CSTR x1, "BB"
    bl _nbtw_ints
    ; template pieces face north and have no depth but for end cities
    ldrb w22, [x19, #PI_ORI]
    ldr w25, [x19, #PI_DEPTH]
    mov w26, #0
    sub w9, w23, #PK_IGLOO
    cmp w9, #PK_FOSSIL - PK_IGLOO
    ccmp w23, #PK_MANSION, #4, hi
    b.ne 3f
    mov w22, #2
    mov w25, #0
    mov w26, #1
3:  cmp w23, #PK_CITY
    b.ne 4f
    mov w22, #2
    mov w26, #1
4:  mov x2, #-1
    cmp w22, #255
    b.eq 5f
    ADR x9, Ldata2d
    sub w10, w22, #2
    ldrb w2, [x9, w10, uxtw]
5:  TAG int, "O"
    mov w2, w25
    TAG int, "GD"
    cbnz w26, Lsv_template
    ADR x9, Lsaves
    ldr w10, [x9, w23, uxtw #2]
    add x9, x9, w10, sxtw
    br x9
Lsaves:
    .long Lsv_done - Lsaves, Lsv_done - Lsaves, Lsv_hut - Lsaves, Lsv_room - Lsaves, Lsv_corridor - Lsaves
    .long Lsv_crossing - Lsaves, Lsv_shaft - Lsaves, Lsv_done - Lsaves, Lsv_done - Lsaves, Lsv_done - Lsaves
    .long Lsv_done - Lsaves, Lsv_done - Lsaves, Lsv_strong - Lsaves, Lsv_fort - Lsaves, Lsv_desert - Lsaves
    .long Lsv_jungle - Lsaves, Lsv_done - Lsaves, Lsv_done - Lsaves, Lsv_done - Lsaves, Lsv_done - Lsaves
Lsv_done:
    mov w0, #1
    LEAVE
98: mov w0, #0
    LEAVE

Lsv_hut:
    mov w0, #0
    bl Lsv_size
    ldrb w22, [x19, #PS_A]
    ldrb w9, [x19, #PI_SEEN]
    orr w22, w22, w9
    cmp w22, #0
    cset w22, ne
    FLAG 0, "Witch"
    FLAG 0, "Cat"
    b Lsv_done
Lsv_desert:
    mov w0, #3
    bl Lsv_size
    ldrb w22, [x19, #PS_A]
    ldrb w9, [x19, #PI_SEEN]
    orr w22, w22, w9
    FLAG 0, "hasPlacedChest0"
    FLAG 1, "hasPlacedChest1"
    FLAG 2, "hasPlacedChest2"
    FLAG 3, "hasPlacedChest3"
    b Lsv_done
Lsv_jungle:
    mov w0, #6
    bl Lsv_size
    ldrb w22, [x19, #PS_A]
    ldrb w9, [x19, #PI_SEEN]
    orr w22, w22, w9
    FLAG 0, "placedMainChest"
    FLAG 1, "placedHiddenChest"
    FLAG 2, "placedTrap1"
    FLAG 3, "placedTrap2"
    b Lsv_done
; size(w0 first of Lsizes): ScatteredFeaturePiece's fields
Lsv_size:
    str x30, [sp, #-16]!
    ADR x24, Lsizes
    add x24, x24, w0, uxtw
    ldrb w2, [x24]
    TAG int, "Width"
    ldrb w2, [x24, #1]
    TAG int, "Height"
    ldrb w2, [x24, #2]
    TAG int, "Depth"
    ldrsw x2, [x19, #PS_HPOS]
    TAG int, "HPos"
    ldr x30, [sp], #16
    ret

Lsv_mst:
    str x30, [sp, #-16]!
    ldrb w22, [x19, #PM_BITS]
    ubfx w2, w22, #4, #1
    TAG int, "MST"
    ldr x30, [sp], #16
    ret
Lsv_shaft:
    bl Lsv_mst
    b Lsv_done
Lsv_corridor:
    bl Lsv_mst
    FLAG 0, "hr"
    FLAG 1, "sc"
    FLAG 2, "hps"
    ldrsw x2, [x19, #PM_SECT]
    TAG int, "Num"
    b Lsv_done
Lsv_crossing:
    bl Lsv_mst
    FLAG 3, "tf"
    ldrb w9, [x19, #PM_DIR]
    sub w9, w9, #2
    ADR x10, Ldata2d
    ldrb w2, [x10, w9, uxtw]
    TAG byte, "D"
    b Lsv_done
Lsv_room:
    bl Lsv_mst
    ldrh w24, [x19, #PM_NIN]
    mov x0, x21
    CSTR x1, "Entrances"
    cmp w24, #0
    mov w2, #11
    csel w2, w2, wzr, ne            ; an empty list has no type
    mov w3, w24
    bl _nbtw_list
    add x25, x19, #PM_IN
    ldr x26, [x20, #SR_PC]
1:  cbz w24, Lsv_done
    sub w24, w24, #1
    ldrh w9, [x25], #2
    and w10, w9, #3
    lsr w9, w9, #2
    add x9, x26, x9, lsl #7
    ldr q0, [x9, #PI_BOX]
    ldr d1, [x9, #PI_BOX+16]
    str q0, [sp]
    str d1, [sp, #16]
    ldp w11, w12, [x19, #PI_BOX+8]  ; the room's z0, x1
    ldr w13, [x19, #PI_BOX]
    ldr w14, [x19, #PI_BOX+20]
    cmp w10, #1
    b.hi 2f
    add w15, w11, #1                ; two deep at that wall
    sub w16, w14, #1
    csel w11, w11, w16, lo
    csel w14, w15, w14, lo
    str w11, [sp, #8]
    str w14, [sp, #20]
    b 3f
2:  cmp w10, #3
    add w15, w13, #1
    sub w16, w12, #1
    csel w13, w13, w16, lo
    csel w12, w15, w12, lo
    str w13, [sp]
    str w12, [sp, #12]
3:  ARRAY 0
    mov x1, #0
    bl _nbtw_ints
    b 1b

Lsv_strong:
    ldrb w9, [x19, #PW_DOOR]
    NTH Ldoors, w9, "EntryDoor"
    ldrb w22, [x19, #PW_FLAGS]
    ldrb w23, [x19, #PW_ONCE]
    ldrb w9, [x19, #PI_SEEN]
    orr w23, w23, w9
    ldrb w24, [x19, #PW_KIND]
    ldrsw x25, [x19, #PW_VALUE]
    cmp w24, #WK_CHEST
    b.ne 1f
    mov w2, w23
    TAG byte, "Chest"
1:  cmp w24, #WK_FILLER
    b.ne 1f
    mov x2, x25
    TAG int, "Steps"
1:  cmp w24, #WK_FIVE
    b.ne 1f
    FLAG 0, "leftLow"
    FLAG 1, "leftHigh"
    FLAG 2, "rightLow"
    FLAG 3, "rightHigh"
1:  cmp w24, #WK_LIBRARY
    b.ne 1f
    FLAG 0, "Tall"
1:  cmp w24, #WK_PORTAL
    b.ne 1f
    mov w2, w23
    TAG byte, "Mob"
1:  cmp w24, #WK_ROOM
    b.ne 1f
    mov x2, x25
    TAG int, "Type"
1:  cmp w24, #WK_START
    ccmp w24, #WK_STAIRS, #4, ne
    b.ne 1f
    FLAG 0, "Source"
1:  cmp w24, #WK_STRAIGHT
    b.ne Lsv_done
    FLAG 0, "Left"
    FLAG 1, "Right"
    b Lsv_done
Lsv_fort:
    ldrb w24, [x19, #PW_KIND]
    ldrb w22, [x19, #PW_FLAGS]
    cmp w24, #WF_END
    b.ne 1f
    ldrsw x2, [x19, #PW_VALUE]
    TAG int, "Seed"
1:  cmp w24, #WF_RIGHT
    ccmp w24, #WF_LEFT, #4, ne
    b.ne 1f
    ldrb w9, [x19, #PI_SEEN]
    bic w22, w22, w9
    FLAG 0, "Chest"
1:  cmp w24, #WF_THRONE
    b.ne Lsv_done
    ldrb w2, [x19, #PW_ONCE]
    ldrb w9, [x19, #PI_SEEN]
    orr w2, w2, w9
    TAG byte, "Mob"
    b Lsv_done

; TemplateStructurePiece's fields. w24 = how far it settled
Lsv_template:
    ldrsw x2, [x19, #PI_POS]
    TAG int, "TPX"
    ldr w2, [x19, #PI_POS+4]
    cmp w23, #PK_IGLOO
    csel w9, wzr, w24, eq           ; igloos keep the height they were made at
    add w2, w2, w9
    TAG int, "TPY"
    ldrsw x2, [x19, #PI_POS+8]
    TAG int, "TPZ"
    mov x25, x20
    mov x20, x19                    ; as tplof has it
    ldr x22, [sp, #64]
    ldr x22, [x22, #SG_SEC]
    bl tplof
    mov x20, x25
    ldr w0, [x1, #TPL_NAME]
    bl _pack_str
    mov x25, x0
    CSTR x1, "minecraft:woodland_mansion/"
    mov x2, #27
    bl _strncmp
    add x9, x25, #27
    cmp w0, #0
    csel x25, x9, x25, eq
    mov x0, x25
    CSTR x1, "minecraft:end_city/"
    mov x2, #19
    bl _strncmp
    add x9, x25, #19
    cmp w0, #0
    csel x2, x9, x25, eq
    TAG string, "Template"
    ldrb w25, [x19, #PI_ROT]
    ldrb w26, [x19, #PI_MIR]
    ldrb w22, [x19, #PD_A]
    cmp w23, #PK_PORTAL
    b.eq Lsv_portal
    NTH Lrots, w25, "Rot"
    cmp w23, #PK_WRECK
    b.ne 1f
    FLAG 0, "isBeached"
    ldrb w2, [x19, #PD_OK]
    TAG byte, "height_adjusted"
1:  cmp w23, #PK_RUIN
    b.ne 1f
    ldr s0, [x19, #PD_F]
    TAG float, "Integrity"
    CSTR x2, "WARM"
    CSTR x9, "COLD"
    tst w22, #1
    csel x2, x2, x9, ne
    TAG string, "BiomeType"
    FLAG 1, "IsLarge"
1:  cmp w23, #PK_MANSION
    b.ne 1f
    NTH Lmirs, w26, "Mi"
1:  cmp w23, #PK_CITY
    b.ne Lsv_done
    FLAG 0, "OW"
    b Lsv_done
Lsv_portal:
    NTH Lrots, w25, "Rotation"
    NTH Lmirs, w26, "Mirror"
    NTH Lplcs, w22, "VerticalPlacement"
    ldrb w22, [x19, #PD_B]
    mov x0, x21
    CSTR x1, "Properties"
    bl _nbtw_begin
    FLAG 0, "cold"
    ldr s0, [x19, #PD_F]
    TAG float, "mossiness"
    FLAG 1, "air_pocket"
    FLAG 2, "overgrown"
    FLAG 3, "vines"
    FLAG 4, "replace_with_blackstone"
    mov x0, x21
    bl _nbtw_end
    b Lsv_done

; _sp_dy(const PI*) -> w0 how far a piece settled that keeps the box it was made with (settled_dy). Leaf
FN _sp_dy
    ldrb w9, [x0, #PI_KIND]
    ldrb w11, [x0, #PD_OK]
    sub w10, w9, #PK_IGLOO          ; igloo, wreck, ruin
    cmp w10, #PK_RUIN - PK_IGLOO
    ccmp w11, #0, #4, ls
    b.eq 1f
    ldr w9, [x0, #PD_Y]
    ldr w10, [x0, #PI_POS+4]
    sub w0, w9, w10
    ret
1:  mov w0, #0
    ret
