; Filled maps: what each map shows, painting while they are carried, markers, their numbers, scaling and locking, and
; data/minecraft/maps of the world. Follows crates/horizon-client/src/game/blocks/maps/mod.rs and cartography.rs.
; The format for those who draw is in maps.inc. Main thread only.
;
;   _maps_init()                         once, after _pack_open
;   _maps_enter(PL*, LVL*, IV*)          a world is entered: what the last one had goes
;   _maps_leave()
;   _maps_tick()                         carried maps get their markers, held ones are painted
;   _maps_save() -> 0 or -1              writes what changed
;   _maps_use(SK* in the hand, w1 creative) -> 1 when an empty map became a filled one
;   _maps_use_on(w0-w2 block, const SK*) -> 0 nothing for a map, 1 done, 2 done without a swing: banners
;   _maps_made(SK*) -> 1                 a map taken from a result slot gets its scaled or locked copy
;   _maps_fresh(w0 x, w1 z, w2 scale, w3 LVL_DIM) -> MD* with the next number
;   _maps_remote(...)                    what a server says about a map
;   _maps_unframed(w0 id, x1 const i32 pos[3], w2 entity)   the map left its item frame there: no marker any more
;   _maps_crowded(w0 id) -> 1 when it follows more than 256 markers: an item frame does not take it
;
; Not here: maps in item frames mark their frame only for guests of a shared world, as in Horizon, and we have none.
; Decorations that mods register.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "maps.inc"

.set TAG_BYTE, 1
.set TAG_INT, 3
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set TAG_INTS, 11
.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_ELEM, 24
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set NV_SIZE, 48
.set NI_SIZE, 32
.set NW_BUF, 0
.set NW_LEN, 8
.set NW_SIZE, 32
.set ED_SIZE, 32

.set DATA_VERSION, 5141         ; crates/horizon-core/src/version.rs
.set PATH_CAP, 1024
.set MAX_NBT, 1<<26
.set NTYPES, 40
.set MOST_REMOTE, 4096          ; the maps a server can make us keep

; the rest of MD
.set MD_DIM, 48                 ; i32 LVL_DIM, or -1: a dimension we do not have
.set MD_STEP, 52                ; i32 which columns are painted this tick
.set MD_DIMNAME, 56             ; cstr as in the file, ours to free, or NULL for MD_DIM's
.set MD_BAN, 64                 ; BN*: bannerMarkers
.set MD_FRM, 72                 ; FR*: frameMarkers
.set MD_NBAN, 80                ; i32
.set MD_NFRM, 84                ; i32
.set MD_MODS, 88                ; entry horizon_mod_data as it was read: {u32 bytes, u32 0}, bytes
.set MD_DIRTY, 96               ; u32: changed since it was saved
.set MD_PIX, 128
.set MD_SIZE, MD_PIX+16384
.set MD_NONE, 128               ; the size of an entry that only says there is no such map: MD_COLORS is 0

.set BN_POS, 0                  ; i32[3]
.set BN_COLOR, 12               ; u32 dye
.set BN_NAME, 16                ; as DC_NAME
.set BN_SIZE, 24
.set FR_POS, 0                  ; i32[3]
.set FR_ROT, 12                 ; i32 degrees
.set FR_ID, 16                  ; i32 entity
.set FR_SIZE, 20

; DC_KIND
.set KD_PLAYER, 0
.set KD_BANNER, 1               ; key: where it stands
.set KD_FRAME, 2                ; key: the entity
.set KD_ITEM, 3                 ; key: cstr, ours to free
.set KD_REMOTE, 4

; the types with rules of their own, places in Ltypes
.set DT_PLAYER, 0
.set DT_FRAME, 1
.set DT_OFFMAP, 6
.set DT_OFFLIMITS, 7
.set DT_BANNER, 10              ; and 15 more in dye order

.set MC_WATER, 12               ; MapColor
.set CELL_FLUID, 64
.set CELL_BLOCK, 128            ; not air

.globl _maps_palette
.zerofill __DATA,__common,_maps_palette,1024,4
.globl _recipe_map_scale_fn
.globl _work_map_fn
.zerofill __DATA,__bss,mp_tab,8,3               ; MD*[], by number
.zerofill __DATA,__bss,mp_cap,4,2               ; a power of two, or 0
.zerofill __DATA,__bss,mp_n,4,2
.zerofill __DATA,__bss,mp_rev,4,2
.zerofill __DATA,__bss,mp_last,4,2              ; the highest number given out
.zerofill __DATA,__bss,mp_lastst,4,2            ; 0 not read yet, 1 as in the file, 2 to be written
.zerofill __DATA,__bss,mp_pl,8,3
.zerofill __DATA,__bss,mp_lvl,8,3
.zerofill __DATA,__bss,mp_iv,8,3
.zerofill __DATA,__bss,mp_cell,8,3              ; u8 by state: its colour, CELL_*
.zerofill __DATA,__bss,mp_top,8,3               ; u8 by state: its colour with a fluid seen from above
.zerofill __DATA,__bss,mp_dye,8,3               ; u8 by block: dye + 1 of a banner
.zerofill __DATA,__bss,mp_nblk,4,2
.zerofill __DATA,__bss,mp_ids,32,3
.set I_FILLED, 0
.set I_EMPTY, 4
.set I_SOUND, 8
.set I_BANNERS, 12
.set I_DIRT, 16                 ; colours
.set I_STONE, 20
.set I_BEDROCK, 24
.zerofill __DATA,__bss,mp_chunk,24,3            ; the chunk looked at last: x, z, CH* or 0, 1 when there is one
.set C_X, 0
.set C_Z, 4
.set C_PTR, 8
.set C_SET, 16

.section __DATA,__const
.p2align 3
; type and sprite, in MapDecorationTypes' order
Ltypes:
.macro DT n, s
    .section __TEXT,__cstring,cstring_literals
880: .asciz "\n"
881: .asciz "\s"
    .section __DATA,__const
    .quad 880b, 881b
.endm
    DT player, player
    DT frame, frame
    DT red_marker, red_marker
    DT blue_marker, blue_marker
    DT target_x, target_x
    DT target_point, target_point
    DT player_off_map, player_off_map
    DT player_off_limits, player_off_limits
    DT mansion, woodland_mansion
    DT monument, ocean_monument
.irp c, white, orange, magenta, light_blue, yellow, lime, pink, gray, light_gray, cyan, purple, blue, brown, green, red, black
    DT banner_\c, \c\()_banner
.endr
    DT red_x, red_x
    DT village_desert, desert_village
    DT village_plains, plains_village
    DT village_savanna, savanna_village
    DT village_snowy, snowy_village
    DT village_taiga, taiga_village
    DT jungle_temple, jungle_temple
    DT swamp_hut, swamp_hut
    DT trial_chambers, trial_chambers
    DT abandoned_camp, abandoned_camp
    DT ancient_city, ancient_city
    DT desert_pyramid, desert_pyramid
    DT mineshaft, mineshaft
    DT ocean_ruin_warm, warm_ocean_ruins

Ldims:
    .quad Ld0, Ld1, Ld2
.section __TEXT,__cstring,cstring_literals
Ld0: .asciz "minecraft:overworld"
Ld1: .asciz "minecraft:the_nether"
Ld2: .asciz "minecraft:the_end"

.section __TEXT,__const
.p2align 2
; MapColor by id (crates/horizon-items/src/blocks.rs MAP_COLORS)
Lcolors:
    .long 0, 8368696, 16247203, 13092807, 16711680, 10526975, 10987431, 31744, 16777215, 10791096
    .long 9923917, 7368816, 4210943, 9402184, 16776437, 14188339, 11685080, 6724056, 15066419, 8375321
    .long 15892389, 5000268, 10066329, 5013401, 8339378, 3361970, 6704179, 6717235, 10040115, 1644825
    .long 16445005, 6085589, 4882687, 55610, 8476209, 7340544, 13742497, 10441252, 9787244, 7367818
    .long 12223780, 6780213, 10505550, 3746083, 8874850, 5725276, 8014168, 4996700, 4993571, 5001770
    .long 9321518, 2430480, 12398641, 9715553, 6035741, 1474182, 3837580, 5647422, 1356933, 6579300
    .long 14200723, 8365974
.set NCOLORS, 62
Lshades: .long 180, 220, 255, 135
.text
.p2align 2

.macro LDX r, v
    adrp x\r, \v@PAGE
    ldr x\r, [x\r, \v@PAGEOFF]
.endm
.macro LDW r, v
    adrp x\r, \v@PAGE
    ldr w\r, [x\r, \v@PAGEOFF]
.endm
.macro LDCD r, v
    adrp x17, \v@PAGE
    ldr \r, [x17, \v@PAGEOFF]
.endm
.macro STX r, v, t
    adrp \t, \v@PAGE
    str x\r, [\t, \v@PAGEOFF]
.endm
.macro STW r, v, t
    adrp \t, \v@PAGE
    str w\r, [\t, \v@PAGEOFF]
.endm

; ---------------------------------------------------------------- start

FN _maps_init
    ENTER 64
    ; colours by byte: every channel times the shade over 255
    ADR x9, _maps_palette
    ADR x10, Lcolors
    ADR x11, Lshades
    mov w12, #0
1:  lsr w13, w12, #2
    mov w15, #0
    cbz w13, 2f
    cmp w13, #NCOLORS
    b.hs 2f
    ldr w14, [x10, w13, uxtw #2]
    and w16, w12, #3
    ldr w16, [x11, w16, uxtw #2]
    mov w17, #255
    mov w15, #0xff000000
    ubfx w1, w14, #16, #8
    mul w1, w1, w16
    udiv w1, w1, w17
    orr w15, w15, w1
    ubfx w1, w14, #8, #8
    mul w1, w1, w16
    udiv w1, w1, w17
    orr w15, w15, w1, lsl #8
    and w1, w14, #255
    mul w1, w1, w16
    udiv w1, w1, w17
    orr w15, w15, w1, lsl #16
2:  str w15, [x9, w12, uxtw #2]
    add w12, w12, #1
    cmp w12, #256
    b.lo 1b
    ; what a state looks like
    mov w0, #SEC_STATES
    mov x1, sp
    bl _pack_sec
    mov x19, x0
    ldr x9, [sp]
    mov x10, #ST_SIZE
    udiv x20, x9, x10
    add x0, x20, #1
    bl _rt_alloc
    mov x21, x0
    STX 0, mp_cell, x9
    add x0, x20, #1
    bl _rt_alloc
    mov x22, x0
    STX 0, mp_top, x9
    CSTR x0, "minecraft:water"
    bl Ldefcolor
    mov w23, w0
    CSTR x0, "minecraft:lava"
    bl Ldefcolor
    mov w24, w0
    mov x9, #0
3:  cmp x9, x20
    b.hs 5f
    ldrb w10, [x19, #ST_MAPCOLOR]
    and w10, w10, #63
    mov w11, w10
    ldrb w12, [x19, #ST_FLUID]
    cbz w12, 4f
    orr w10, w10, #CELL_FLUID
    ldrb w13, [x19, #ST_STURDY]     ; getCorrectStateForFluidBlock: the fluid, unless the top is a full face
    tbnz w13, #1, 4f
    cmp w12, #2
    csel w11, w24, w23, eq
4:  ldr w12, [x19, #ST_FLAGS]
    tst w12, #SF_AIR
    orr w13, w10, #CELL_BLOCK
    csel w10, w13, w10, eq
    strb w10, [x21, x9]
    strb w11, [x22, x9]
    add x19, x19, #ST_SIZE
    add x9, x9, #1
    b 3b
5:  ; ids
    ADR x25, mp_ids
    CSTR x0, "minecraft:filled_map"
    bl _item_find
    str w0, [x25, #I_FILLED]
    CSTR x0, "minecraft:map"
    bl _item_find
    str w0, [x25, #I_EMPTY]
    CSTR x0, "minecraft:ui.cartography_table.take_result"
    bl _snd_find
    str w0, [x25, #I_SOUND]
    mov w0, #0
    CSTR x1, "minecraft:banners"
    bl _tag_find
    str w0, [x25, #I_BANNERS]
    CSTR x0, "minecraft:dirt"
    bl Ldefcolor
    str w0, [x25, #I_DIRT]
    CSTR x0, "minecraft:stone"
    bl Ldefcolor
    str w0, [x25, #I_STONE]
    CSTR x0, "minecraft:bedrock"
    bl Ldefcolor
    str w0, [x25, #I_BEDROCK]
    ; banners by block
    mov w0, #SEC_BLOCKS
    mov x1, sp
    bl _pack_sec
    ldr x9, [sp]
    mov x10, #BK_SIZE
    udiv x9, x9, x10
    STW 9, mp_nblk, x10
    add x0, x9, #1
    bl _rt_alloc
    mov x20, x0
    STX 0, mp_dye, x9
    mov w21, #0
6:  ADR x9, Ltypes+16*DT_BANNER+8
    add x9, x9, w21, uxtw #4
    ldr x22, [x9]                   ; "white_banner"
    str x22, [sp]
    add x0, sp, #16
    mov x1, #48
    CSTR x2, "minecraft:%s"
    bl _snprintf
    add x0, sp, #16
    bl _blk_find
    add w9, w21, #1
    tbnz w0, #31, 7f
    strb w9, [x20, w0, uxtw]
7:  mov x0, x22
    bl _strlen
    sub x9, x0, #6                  ; without "banner"
    stp x9, x22, [sp]
    add x0, sp, #16
    mov x1, #48
    CSTR x2, "minecraft:%.*swall_banner"
    bl _snprintf
    add x0, sp, #16
    bl _blk_find
    add w9, w21, #1
    tbnz w0, #31, 8f
    strb w9, [x20, w0, uxtw]
8:  mov w21, w9
    cmp w21, #16
    b.lo 6b
    ; those who ask
    ADR x9, Lstate
    ADR x10, _work_map_fn
    str x9, [x10]
    ADR x9, Lscale
    ADR x10, _recipe_map_scale_fn
    str x9, [x10]
    ADR x9, _maps_made
    ADR x10, _recipe_map_made_fn
    str x9, [x10]
    LEAVE

; Ldefcolor(cstr block) -> the MapColor of its default state
Ldefcolor:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _st_find
    bl _st_rec
    ldrb w0, [x0, #ST_MAPCOLOR]
    ldp x29, x30, [sp], #16
    ret

; Lstate(w0 map id) -> w0 1 known, w1 1 locked, w2 scale: for the cartography table
Lstate:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _maps_get
    cbz x0, 1f
    ldr w1, [x0, #MD_FLAGS]
    and w1, w1, #MDF_LOCKED
    ldr w2, [x0, #MD_SCALE]
    mov w0, #1
1:  ldp x29, x30, [sp], #16
    ret

; Lscale(w0 map id) -> 0..4, or -1: for the recipe that extends a map
Lscale:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _maps_get
    mov w9, #-1
    cbz x0, 1f
    ldr w9, [x0, #MD_SCALE]
1:  mov w0, w9
    ldp x29, x30, [sp], #16
    ret

; _maps_enter(PL*, LVL*, IV*)
FN _maps_enter
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    str x2, [sp, #32]
    bl _maps_leave
    ldp x0, x1, [sp, #16]
    ldr x2, [sp, #32]
    STX 0, mp_pl, x9
    STX 1, mp_lvl, x9
    STX 2, mp_iv, x9
    ldp x29, x30, [sp], #48
    ret

; _maps_leave(): forgets every map
FN _maps_leave
    ENTER
    LDX 19, mp_tab
    LDW 20, mp_cap
1:  cbz w20, 2f
    ldr x0, [x19], #8
    sub w20, w20, #1
    cbz x0, 1b
    bl Lfree_map
    b 1b
2:  LDX 0, mp_tab
    bl _free
    STX zr, mp_tab, x9
    STW zr, mp_cap, x9
    STW zr, mp_n, x9
    STW zr, mp_lastst, x9
    STX zr, mp_pl, x9
    STX zr, mp_lvl, x9
    STX zr, mp_iv, x9
    LEAVE

; Lfree_map(MD*)
Lfree_map:
    ENTER
    mov x19, x0
    bl Lempty_deco
    ldr x0, [x19, #MD_DECO]
    bl _free
    ldr w20, [x19, #MD_NBAN]
    ldr x21, [x19, #MD_BAN]
1:  cbz w20, 2f
    ldr x0, [x21, #BN_NAME]
    bl _free
    add x21, x21, #BN_SIZE
    sub w20, w20, #1
    b 1b
2:  ldr x0, [x19, #MD_BAN]
    bl _free
    ldr x0, [x19, #MD_FRM]
    bl _free
    ldr x0, [x19, #MD_DIMNAME]
    bl _free
    ldr x0, [x19, #MD_MODS]
    bl _free
    mov x0, x19
    bl _free
    LEAVE

; Lempty_deco(MD*): no decorations
Lempty_deco:
    ENTER
    mov x19, x0
1:  ldr w9, [x19, #MD_NDECO]
    cbz w9, 2f
    sub w1, w9, #1
    mov x0, x19
    bl Ldeco_drop
    b 1b
2:  LEAVE

; ---------------------------------------------------------------- the table

; Lplace(w0 id, x9 table, w10 its size) -> x11 the place of that map, or the free one for it. Leaf, x9-x14.
Lplace:
    MOV32 w12, 0x9e3779b1
    mul w12, w0, w12
    lsr w12, w12, #7
    sub w13, w10, #1
1:  and w12, w12, w13
    add x11, x9, w12, uxtw #3
    ldr x14, [x11]
    cbz x14, 2f
    ldr w14, [x14, #MD_ID]
    cmp w14, w0
    b.eq 2f
    add w12, w12, #1
    b 1b
2:  ret

; Llook(w0 id) -> MD* or 0; MD_COLORS is 0 when we know that there is none. Leaf.
Llook:
    LDX 9, mp_tab
    cbz x9, 8f
    LDW 10, mp_cap
    mov x15, x30
    bl Lplace
    mov x30, x15
    ldr x0, [x11]
    ret
8:  mov x0, #0
    ret

; Lput(MD*): into the table by its MD_ID. The one that was there is freed.
Lput:
    ENTER
    mov x19, x0
    LDW 20, mp_cap
    LDW 21, mp_n
    lsl w9, w21, #1
    cmp w9, w20
    b.lo 3f
    lsl w22, w20, #1                ; at most half full
    cmp w22, #64
    mov w9, #64
    csel w22, w22, w9, hi
    ubfiz x0, x22, #3, #32
    bl _rt_alloc
    mov x23, x0
    LDX 24, mp_tab
    mov x25, x24
1:  cbz w20, 2f
    sub w20, w20, #1
    ldr x26, [x25], #8
    cbz x26, 1b
    ldr w0, [x26, #MD_ID]
    mov x9, x23
    mov w10, w22
    bl Lplace
    str x26, [x11]
    b 1b
2:  mov x0, x24
    bl _free
    STX 23, mp_tab, x9
    STW 22, mp_cap, x9
3:  ldr w0, [x19, #MD_ID]
    LDX 9, mp_tab
    LDW 10, mp_cap
    bl Lplace
    ldr x0, [x11]
    str x19, [x11]
    cbz x0, 4f
    bl Lfree_map
    b 5f
4:  add w21, w21, #1
    STW 21, mp_n, x9
5:  LEAVE

; Lnew_md() -> an empty map with room for its colours
Lnew_md:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, #MD_SIZE
    bl _rt_alloc
    add x9, x0, #MD_PIX
    str x9, [x0, #MD_COLORS]
    mov w9, #MDF_TRACK
    str w9, [x0, #MD_FLAGS]
    bl Lchanged
    ldr w9, [x0, #MD_REV]
    str w9, [x0, #MD_DREV]
    ldp x29, x30, [sp], #16
    ret

; Lchanged(MD*): its picture is another one now. Leaf, x9-x10.
Lchanged:
    ADR x9, mp_rev
    ldr w10, [x9]
    adds w10, w10, #1
    csinc w10, w10, wzr, ne
    str w10, [x9]
    str w10, [x0, #MD_REV]
    ret

; Lmoved(MD*): its decorations are others now. Leaf, x9-x10.
Lmoved:
    ADR x9, mp_rev
    ldr w10, [x9]
    adds w10, w10, #1
    csinc w10, w10, wzr, ne
    str w10, [x9]
    str w10, [x0, #MD_DREV]
    ret

; Lown() -> eq when the world is not ours to simulate, or none is open. Leaf, x9.
Lown:
    LDX 9, mp_lvl
    cbz x9, 1f
    ldr w9, [x9, #LVL_AUTH]
1:  cmp x9, #0
    ret

; _maps_get(w0 id) -> MD* or 0
FN _maps_get
    ENTER 16
    mov w19, w0
    bl Llook
    cbnz x0, 8f
    bl Lown
    b.eq 9f
    mov w0, w19
    bl Lload
    cbnz x0, 1f
    mov x0, #MD_NONE                ; so that nobody looks for the file every tick
    bl _rt_alloc
1:  str w19, [x0, #MD_ID]
    mov x20, x0
    bl Lput
    mov x0, x20
8:  ldr x9, [x0, #MD_COLORS]
    cmp x9, #0
    csel x0, x0, xzr, ne
9:  LEAVE

; _maps_rgba(const MD*, u8 *out)
FN _maps_rgba
    ldr x9, [x0, #MD_COLORS]
    ADR x10, _maps_palette
    mov w11, #16384
1:  ldrb w12, [x9], #1
    ldr w12, [x10, w12, uxtw #2]
    str w12, [x1], #4
    subs w11, w11, #1
    b.ne 1b
    ret

; _maps_sprite(w0 type) -> cstr
FN _maps_sprite
    cmp w0, #NTYPES
    csel w0, w0, wzr, lo
    ADR x9, Ltypes+8
    add x9, x9, w0, uxtw #4
    ldr x0, [x9]
    ret

; _maps_onframe(w0 type) -> 0 or 1. MapDecorationType.showOnItemFrame: not the players' arrows and the two markers
FN _maps_onframe
    mov w9, #0b11001101
    cmp w0, #8
    b.hs 1f
    lsr w9, w9, w0
    and w9, w9, #1
    eor w0, w9, #1
    ret
1:  mov w0, #1
    ret

; ---------------------------------------------------------------- names: text components
; A name is kept as a compound with one entry "name": {u32 bytes, u32 0} and the bytes.

; _maps_name(const DC*, NV *out) -> type or 0
FN _maps_name
    ldr x9, [x0, #DC_NAME]
    mov w0, #0
    cbz x9, 1f
    stp x29, x30, [sp, #-16-NV_SIZE]!
    mov x29, sp
    mov x0, x1
    add x1, sp, #16
    bl Lblob_nv
    CSTR x2, "name"
    bl _nbtr_get
    ldp x29, x30, [sp], #16+NV_SIZE
1:  ret

; Lblob_nv(x9 blob, x1 NV *out): the compound in it. Leaf, keeps x0 and x1.
Lblob_nv:
    stp xzr, xzr, [x1, #16]
    stp xzr, xzr, [x1, #32]
    ldr w10, [x9], #8
    add x10, x9, x10
    stp x9, x10, [x1, #NV_PTR]
    mov w10, #TAG_COMPOUND
    str w10, [x1, #NV_TYPE]
    ret

; Lname_nv(const NV*) -> malloc'd name of the component, or 0 when it is none. {text:"x"} alone is the same as "x".
Lname_nv:
    ENTER NI_SIZE+2*NV_SIZE
    mov x19, x0
    ldr w20, [x19, #NV_TYPE]
    cmp w20, #TAG_STRING
    b.eq 3f
    cmp w20, #TAG_LIST
    b.ne 1f
    ldr w9, [x19, #NV_COUNT]
    cbz w9, 8f
    b 3f
1:  cmp w20, #TAG_COMPOUND
    b.ne 8f
    mov x0, sp
    mov x1, x19
    bl _nbtr_iter
    mov x0, sp
    add x1, sp, #NI_SIZE
    bl _nbtr_next
    cmp w0, #TAG_STRING
    b.ne 3f
    ldr w9, [sp, #NI_SIZE+NV_KEYLEN]
    cmp w9, #4
    b.ne 3f
    ldr x9, [sp, #NI_SIZE+NV_KEY]
    ldr w9, [x9]
    MOV32 w10, 0x74786574           ; "text"
    cmp w9, w10
    b.ne 3f
    mov x0, sp
    add x1, sp, #NI_SIZE+NV_SIZE
    bl _nbtr_next
    cbnz w0, 3f
    add x19, sp, #NI_SIZE
    mov w20, #TAG_STRING
3:  ldr x21, [x19, #NV_KEY]         ; the value as it stands in the file, its length in front
    ldr w9, [x19, #NV_KEYLEN]
    add x21, x21, x9
    ldr x22, [x19, #NV_END]
    sub x22, x22, x21
    mov w0, w20
    mov x1, x21
    mov x2, x22
    bl Lname_raw
    b 9f
8:  mov x0, #0
9:  LEAVE

; Lname_raw(w0 type, x1 value as in a file, x2 its bytes) -> malloc'd name
Lname_raw:
    ENTER
    mov w19, w0
    mov x20, x1
    mov x21, x2
    add x0, x2, #16                 ; 8 in front, type, length, "name", the end
    bl _rt_alloc
    add w9, w21, #8
    str w9, [x0]
    strb w19, [x0, #8]
    mov w9, #0x0400
    sturh w9, [x0, #9]
    MOV32 w9, 0x656d616e            ; "name"
    stur w9, [x0, #11]
    mov x22, x0
    add x0, x0, #15
    mov x1, x20
    mov x2, x21
    bl _memcpy
    mov x0, x22
    LEAVE

; Lname_str(cstr or 0) -> malloc'd name, or 0
Lname_str:
    cbz x0, 1f
    stp x29, x30, [sp, #-16-NW_SIZE]!
    mov x29, sp
    stp x19, x20, [sp, #-16]!
    mov x19, x0
    add x0, x29, #16
    bl _nbtw_init
    add x0, x29, #16                ; the writer knows Java's way of writing text
    CSTR x1, ""
    mov x2, x19
    bl _nbtw_string
    ldp x1, x2, [x29, #16+NW_BUF]
    add x1, x1, #3
    sub x2, x2, #3
    mov w0, #TAG_STRING
    bl Lname_raw
    mov x19, x0
    add x0, x29, #16
    bl _nbtw_free
    mov x0, x19
    ldp x19, x20, [sp], #16
    ldp x29, x30, [sp], #16+NW_SIZE
1:  ret

; Lname_dup(name or 0) -> a copy
Lname_dup:
    cbz x0, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldr w0, [x0]
    add x0, x0, #8
    bl _rt_alloc
    ldr x1, [sp, #16]
    ldr w2, [x1]
    add x2, x2, #8
    bl _memcpy                      ; gives x0 back
    ldp x29, x30, [sp], #32
1:  ret

; Lname_same(x0, x1 names or 0) -> 1 or 0
Lname_same:
    cmp x0, #0
    ccmp x1, #0, #4, ne
    b.eq 1f
    ldr w2, [x0]
    ldr w3, [x1]
    cmp w2, w3
    b.ne 8f
    add x2, x2, #8
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret
1:  cmp x0, x1
    cset w0, eq
    ret
8:  mov w0, #0
    ret

; ---------------------------------------------------------------- decorations

; Ldeco_find(MD*, w1 KD_*, x2 key) -> w0 its index or -1. A key is i32[3], or the cstr of an item's.
Ldeco_find:
    ENTER
    mov w20, w1
    mov x21, x2
    ldr w22, [x0, #MD_NDECO]
    ldr x23, [x0, #MD_DECO]
    mov w19, #0
1:  cmp w19, w22
    b.hs 8f
    ldrb w9, [x23, #DC_KIND]
    cmp w9, w20
    b.ne 3f
    cmp w20, #KD_ITEM
    b.ne 2f
    ldr x0, [x23, #DC_KEY]
    mov x1, x21
    bl _strcmp
    cbz w0, 9f
    b 3f
2:  ldr x9, [x23, #DC_KEY]
    ldr x10, [x21]
    ldr w11, [x23, #DC_KEY+8]
    ldr w12, [x21, #8]
    cmp x9, x10
    ccmp w11, w12, #0, eq
    b.eq 9f
3:  add x23, x23, #DC_SIZE
    add w19, w19, #1
    b 1b
8:  mov w19, #-1
9:  mov w0, w19
    LEAVE

; Ldeco_drop(MD*, w1 index): takes it away
Ldeco_drop:
    ENTER
    mov x19, x0
    ldr x20, [x0, #MD_DECO]
    add x20, x20, w1, uxtw #4
    add x20, x20, w1, uxtw #4       ; DC_SIZE is 32
    ldr w21, [x0, #MD_NDECO]
    sub w21, w21, #1
    str w21, [x0, #MD_NDECO]
    sub w21, w21, w1
    ldr x0, [x20, #DC_NAME]
    bl _free
    ldrb w9, [x20, #DC_KIND]
    cmp w9, #KD_ITEM
    b.ne 1f
    ldr x0, [x20, #DC_KEY]
    bl _free
1:  mov x0, x20
    add x1, x20, #DC_SIZE
    ubfiz x2, x21, #5, #32
    bl _memmove
    mov x0, x19
    bl Lmoved
    LEAVE

; Ldeco_remove(MD*, w1 KD_*, x2 key)
Ldeco_remove:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl Ldeco_find
    mov w1, w0
    ldr x0, [sp, #16]
    tbnz w1, #31, 1f
    bl Ldeco_drop
1:  ldp x29, x30, [sp], #32
    ret

; Ldeco_room(MD*) -> x0 a new last decoration, all zero
Ldeco_room:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr w9, [x0, #MD_NDECO]
    tst w9, #7
    b.ne 1f
    add w9, w9, #8                  ; room grows by eight
    ubfiz x1, x9, #5, #32
    ldr x0, [x0, #MD_DECO]
    bl _realloc
    cbz x0, 9f
    str x0, [x19, #MD_DECO]
1:  ldr w9, [x19, #MD_NDECO]
    add w10, w9, #1
    str w10, [x19, #MD_NDECO]
    ldr x0, [x19, #MD_DECO]
    ubfiz x9, x9, #5, #32
    add x0, x0, x9
    stp xzr, xzr, [x0]
    stp xzr, xzr, [x0, #16]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
9:  CSTR x0, "maps: out of memory"
    b _rt_panic

; Ldeco_add(MD*, w1 type, w2 KD_*, x3 key, x4 name or 0, w5 1 = in a level, d0 x, d1 z, d2 degrees):
; MapItemSavedData.addDecoration. What the key had stays in its place in the order. The name is copied.
Ldeco_add:
    ENTER 16
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov x22, x3
    mov x23, x4
    ldr w9, [x19, #MD_SCALE]
    mov w10, #1
    lsl w10, w10, w9
    scvtf s5, w10
    ldp w9, w10, [x19, #MD_CX]
    scvtf d3, w9
    scvtf d4, w10
    fsub d3, d0, d3
    fsub d4, d1, d4
    fcvt s3, d3
    fcvt s4, d4
    fdiv s3, s3, s5                 ; how far from the middle, in pixels
    fdiv s4, s4, s5
    fabs s5, s3
    fabs s6, s4
    MOV32 w11, 0x427c0000           ; 63
    fmov s16, w11
    fcmp s5, s16
    fccmp s6, s16, #2, ls
    cset w9, ls                     ; inside
    ldr w10, [x19, #MD_FLAGS]
    cmp w9, #0
    ccmp w20, #DT_PLAYER, #0, eq
    b.ne 1f                         ; inside, or no player
    MOV32 w11, 0x43a00000           ; 320
    fmov s17, w11
    fcmp s5, s17
    fccmp s6, s17, #0, mi
    mov w20, #DT_OFFMAP
    b.mi 2f
    mov w20, #DT_OFFLIMITS
    tbnz w10, #2, 2f
    b 7f
1:  cbnz w9, 2f
    tbz w10, #2, 7f                 ; MDF_UNLIMITED
2:  strb w20, [sp, #DC_TYPE]
    fmov s0, s3
    bl Lclamp
    strb w0, [sp, #DC_X]
    fmov s0, s4
    bl Lclamp
    strb w0, [sp, #DC_Z]
    ; calculateRotation: a compass goes round and round in the Nether
    ldr w9, [x19, #MD_DIM]
    cmp w9, #1
    ccmp w5, #0, #4, eq
    b.eq 3f
    LDX 9, mp_lvl
    cbz x9, 3f
    ldr x9, [x9, #LVL_TIME]
    mov x10, #10
    sdiv x9, x9, x10
    mul w10, w9, w9
    MOV32 w11, 34187121
    mul w10, w10, w11
    mov w11, #121
    madd w10, w9, w11, w10
    ubfx w10, w10, #15, #4
    b 4f
3:  fmov d3, #8.0
    fsub d4, d2, d3
    fadd d3, d2, d3
    fcmp d2, #0.0
    fcsel d3, d4, d3, mi
    fmov d4, #16.0
    fmul d3, d3, d4
    mov w10, #360
    scvtf d4, w10
    fdiv d3, d3, d4
    fcvtzs w10, d3
    and w10, w10, #15
4:  strb w10, [sp, #DC_ROT]
    mov x0, x19
    mov w1, w21
    mov x2, x22
    bl Ldeco_find
    tbnz w0, #31, 5f
    ldr x24, [x19, #MD_DECO]
    ubfiz x9, x0, #5, #32
    add x24, x24, x9
    ldr w9, [x24]
    ldr w10, [sp]
    cmp w9, w10
    b.ne 6f
    ldr x0, [x24, #DC_NAME]
    mov x1, x23
    bl Lname_same
    cbnz w0, 9f                     ; nothing new
    b 6f
5:  mov x0, x19
    bl Ldeco_room
    mov x24, x0
    strb w21, [x24, #DC_KIND]
    cmp w21, #KD_ITEM
    b.eq 51f
    ldr x9, [x22]
    str x9, [x24, #DC_KEY]
    ldr w9, [x22, #8]
    str w9, [x24, #DC_KEY+8]
    b 6f
51: mov x0, x22
    bl _strdup
    str x0, [x24, #DC_KEY]
6:  ldr w9, [sp]
    str w9, [x24]
    ldr x0, [x24, #DC_NAME]
    bl _free
    mov x0, x23
    bl Lname_dup
    str x0, [x24, #DC_NAME]
    mov x0, x19
    bl Lmoved
    b 9f
7:  mov x0, x19
    mov w1, w21
    mov x2, x22
    bl Ldeco_remove
9:  LEAVE

; Lclamp(s0) -> w0 i8: clampMapCoordinate. Leaf, x9, s1.
Lclamp:
    MOV32 w9, 0x427c0000            ; 63
    fmov s1, w9
    fcmp s0, s1
    b.ge 2f
    fneg s1, s1
    fcmp s0, s1
    b.ls 1f
    fadd s0, s0, s0
    fmov s1, #0.5
    fadd s0, s0, s1
    fcvtzs w0, s0
    ret
1:  mov w0, #-128
    ret
2:  mov w0, #127
    ret

; Ltype(const NV *string) -> w0 decoration type by name, or -1
Ltype:
    ENTER 64
    mov x1, sp
    mov x2, #64
    bl _nbtr_str
    tbnz w0, #31, 8f
    mov x19, sp
    mov x0, sp
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    add x9, x19, #10
    cmp w0, #0
    csel x19, x9, x19, eq
    ADR x20, Ltypes
    mov w21, #0
1:  ldr x0, [x20], #16
    mov x1, x19
    bl _strcmp
    cbz w0, 2f
    add w21, w21, #1
    cmp w21, #NTYPES
    b.lo 1b
8:  mov w21, #-1
2:  mov w0, w21
    LEAVE

; Lstatic(MD*, const SK*): minecraft:map_decorations of the stack, those the map does not have yet
Lstatic:
    ENTER 2*NV_SIZE+NV_SIZE+NI_SIZE+128
    .set S_IT, 3*NV_SIZE
    .set S_KEY, 3*NV_SIZE+NI_SIZE
    mov x19, x0
    mov x0, x1
    CSTR x1, "minecraft:map_decorations"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    add x0, sp, #S_IT
    mov x1, sp
    bl _nbtr_iter
1:  add x0, sp, #S_IT
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    cbz w0, 9f
    cmp w0, #TAG_COMPOUND
    b.ne 1b
    ldr w2, [sp, #NV_SIZE+NV_KEYLEN]
    cmp w2, #127
    b.hi 1b
    add x0, sp, #S_KEY
    strb wzr, [x0, w2, uxtw]
    ldr x1, [sp, #NV_SIZE+NV_KEY]
    bl _memcpy
    mov x0, x19
    mov w1, #KD_ITEM
    add x2, sp, #S_KEY
    bl Ldeco_find
    tbz w0, #31, 1b
    CSTR x2, "type"
    bl 5f
    cmp w0, #TAG_STRING
    b.ne 1b
    add x0, sp, #2*NV_SIZE
    bl Ltype
    mov w20, w0
    tbnz w0, #31, 1b
    CSTR x2, "x"
    bl 6f
    cbz w0, 1b
    fmov d8, d0
    CSTR x2, "z"
    bl 6f
    cbz w0, 1b
    fmov d9, d0
    CSTR x2, "rotation"
    bl 6f                           ; 0 without one
    fcvt s2, d0
    fcvt d2, s2
    mov x0, x19
    mov w1, w20
    mov w2, #KD_ITEM
    add x3, sp, #S_KEY
    mov x4, #0
    mov w5, #1
    fmov d0, d8
    fmov d1, d9
    bl Ldeco_add
    b 1b
9:  LEAVE
    ; an entry's field x2 -> w0 its type. The caller's sp.
5:  add x0, sp, #2*NV_SIZE
    add x1, sp, #NV_SIZE
    b _nbtr_get
    ; a number -> w0 1 and d0, or 0 and 0.0
6:  mov x21, x30
    bl 5b
    cmp w0, #TAG_INT
    mov w9, #5
    ccmp w0, w9, #4, ne
    mov w9, #6
    ccmp w0, w9, #4, ne
    mov w0, #0
    movi d0, #0
    b.ne 7f
    add x0, sp, #2*NV_SIZE
    bl _nbtr_num
    mov w0, #1
7:  mov x30, x21
    ret

; ---------------------------------------------------------------- banners

; Lbanner_at(const i32 pos[3], BN *out) -> 1 and the banner that stands there, or 0. MapBanner.fromWorld
Lbanner_at:
    ENTER 2*NV_SIZE
    mov x19, x0
    mov x20, x1
    LDX 21, mp_lvl
    cbz x21, 8f
    mov x0, x21
    ldp w1, w2, [x19]
    ldr w3, [x19, #8]
    bl _lvl_get
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    LDX 10, mp_dye
    ldrb w22, [x10, w9, uxtw]
    cbz w22, 8f
    mov x0, x21
    ldp w1, w2, [x19]
    ldr w3, [x19, #8]
    bl _lvl_be
    cbz x0, 8f
    mov x23, x0
    ldr x9, [x19]
    str x9, [x20]
    ldr w9, [x19, #8]
    sub w10, w22, #1
    stp w9, w10, [x20, #8]
    ldr w9, [x23, #BE_FLAGS]
    tbnz w9, #1, 2f                 ; it was named after it was loaded
    ldr x9, [x23, #BE_RAW]
    cbz x9, 2f
    mov x1, sp
    bl Lblob_nv
    add x0, sp, #NV_SIZE
    CSTR x2, "CustomName"
    bl _nbtr_get
    cbz w0, 3f
    add x0, sp, #NV_SIZE
    bl Lname_nv
    b 3f
2:  ldr x0, [x23, #BE_NAME]
    bl Lname_str
3:  cmp x0, #255                    ; the 0 of _nbtr_get
    csel x0, x0, xzr, hi
    str x0, [x20, #BN_NAME]
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; Lbanner_drop(MD*, w1 index): its marker goes. bannerMarkers alone, not the decoration
Lbanner_drop:
    ENTER
    mov x19, x0
    ldr x20, [x0, #MD_BAN]
    mov w9, #BN_SIZE
    umaddl x20, w1, w9, x20
    ldr w21, [x0, #MD_NBAN]
    sub w21, w21, #1
    str w21, [x0, #MD_NBAN]
    sub w21, w21, w1
    ldr x0, [x20, #BN_NAME]
    bl _free
    mov x0, x20
    add x1, x20, #BN_SIZE
    mov w9, #BN_SIZE
    umull x2, w21, w9
    bl _memmove
    mov w9, #1
    str w9, [x19, #MD_DIRTY]
    LEAVE

; Lbanner_add(MD*, const BN*, w2 1 = in a level, d0 x, d1 z): marker and decoration. The name becomes the map's.
Lbanner_add:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    fmov d8, d0
    fmov d9, d1
    ldr w9, [x19, #MD_NBAN]
    add w9, w9, #1
    mov w10, #BN_SIZE
    umull x1, w9, w10
    ldr x0, [x19, #MD_BAN]
    bl _realloc
    str x0, [x19, #MD_BAN]
    ldr w9, [x19, #MD_NBAN]
    add w10, w9, #1
    str w10, [x19, #MD_NBAN]
    mov w10, #BN_SIZE
    umaddl x9, w9, w10, x0
    ldp x10, x11, [x20]
    stp x10, x11, [x9]
    ldr x4, [x20, #BN_NAME]
    str x4, [x9, #BN_NAME]
    mov x0, x19
    ldr w1, [x20, #BN_COLOR]
    add w1, w1, #DT_BANNER
    mov w2, #KD_BANNER
    mov x3, x20
    mov w5, w21
    fmov d0, d8
    fmov d1, d9
    mov w9, #180
    scvtf d2, w9
    bl Ldeco_add
    LEAVE

; Lbanner_same(const BN*, const BN*) -> 1 or 0
Lbanner_same:
    ldp x2, x3, [x0]
    ldp x4, x5, [x1]
    cmp x2, x4
    ccmp x3, x5, #0, eq
    b.ne 1f
    ldr x0, [x0, #BN_NAME]
    ldr x1, [x1, #BN_NAME]
    b Lname_same
1:  mov w0, #0
    ret

; Lcheck_banners(MD*, w1 x, w2 z): markers in this column whose banner is gone or another now
Lcheck_banners:
    ENTER 32
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, #0
1:  ldr w9, [x19, #MD_NBAN]
    cmp w22, w9
    b.hs 9f
    ldr x23, [x19, #MD_BAN]
    mov w9, #BN_SIZE
    umaddl x23, w22, w9, x23
    ldr w9, [x23]
    ldr w10, [x23, #8]
    cmp w9, w20
    ccmp w10, w21, #0, eq
    b.ne 3f
    mov x0, x23
    mov x1, sp
    bl Lbanner_at
    cbz w0, 2f
    mov x0, x23
    mov x1, sp
    bl Lbanner_same
    mov w24, w0
    ldr x0, [sp, #BN_NAME]
    bl _free
    cbnz w24, 3f
2:  mov x0, x19
    mov w1, #KD_BANNER
    mov x2, x23
    bl Ldeco_remove
    mov x0, x19
    mov w1, w22
    bl Lbanner_drop
    b 1b
3:  add w22, w22, #1
    b 1b
9:  LEAVE

; Ltracked(const MD*) -> w0 how many decorations count towards its limit. Leaf.
Ltracked:
    ldr w9, [x0, #MD_NDECO]
    ldr x10, [x0, #MD_DECO]
    mov w0, #0
    MOV32 w13, 0x3fffccf            ; the arrows, the frame, the markers and the banners
1:  cbz w9, 2f
    sub w9, w9, #1
    ldrb w11, [x10], #DC_SIZE
    cmp w11, #32
    b.hs 1b
    lsr w12, w13, w11
    and w12, w12, #1
    add w0, w0, w12
    b 1b
2:  ret

; _maps_unframed(w0 id, x1 const i32 pos[3], w2 entity): MapItemSavedData.removedFromFrame. Our own worlds only.
FN _maps_unframed
    ENTER 16
    mov w20, w0
    mov x21, x1
    stp w2, wzr, [sp]               ; the key of a frame's marker
    str wzr, [sp, #8]
    bl Lown
    b.eq 9f
    mov w0, w20
    bl _maps_get
    cbz x0, 9f
    mov x19, x0
    mov w1, #KD_FRAME
    mov x2, sp
    bl Ldeco_remove
    ldr w22, [x19, #MD_NFRM]        ; and every frame noted at that place; the others keep their order
    ldr x9, [x19, #MD_FRM]
    mov x10, x9
    mov w11, #0
    ldr x12, [x21]
    ldr w13, [x21, #8]
1:  cbz w22, 3f
    sub w22, w22, #1
    ldp x14, x15, [x9]
    ldr w16, [x9, #16]
    add x9, x9, #FR_SIZE
    cmp x14, x12
    ccmp w15, w13, #0, eq
    b.eq 1b
    stp x14, x15, [x10]
    str w16, [x10, #16]
    add x10, x10, #FR_SIZE
    add w11, w11, #1
    b 1b
3:  str w11, [x19, #MD_NFRM]
    mov w9, #1
    str w9, [x19, #MD_DIRTY]
9:  LEAVE

; _maps_crowded(w0 id) -> 1 when it follows more than 256 markers. isTrackedCountOverLimit(256)
FN _maps_crowded
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _maps_get
    cbz x0, 1f
    bl Ltracked
    cmp w0, #256
    cset w0, hi
1:  ldp x29, x30, [sp], #16
    ret

; _maps_use_on(w0 x, w1 y, w2 z, const SK*) -> 0, 1 or 2. MapItem.useOn: a map used on a banner notes it down, or
; forgets it. The caller has asked whether the player may build.
FN _maps_use_on
    ENTER 48
    stp w0, w1, [sp, #32]
    str w2, [sp, #40]
    mov x20, x3
    bl Lown
    b.eq 8f
    mov x0, x20
    bl Lmap_id
    cbz w1, 8f
    mov w21, w0
    LDX 0, mp_lvl
    ldp w1, w2, [sp, #32]
    ldr w3, [sp, #40]
    bl _lvl_get
    bl _st_rec
    ldrh w1, [x0, #ST_BLOCK]
    LDW 0, mp_ids+I_BANNERS
    bl _tag_has
    cbz w0, 8f
    mov w0, w21
    bl _maps_get
    cbz x0, 7f                      ; nobody knows the map: used all the same
    mov x19, x0
    ; toggleBanner
    ldr w9, [x19, #MD_SCALE]
    mov w10, #1
    lsl w10, w10, w9
    scvtf d2, w10
    fmov d3, #0.5
    ldr w9, [sp, #32]
    scvtf d8, w9
    fadd d8, d8, d3
    ldr w9, [sp, #40]
    scvtf d9, w9
    fadd d9, d9, d3
    ldp w9, w10, [x19, #MD_CX]
    scvtf d4, w9
    scvtf d5, w10
    fsub d4, d8, d4
    fsub d5, d9, d5
    fdiv d4, d4, d2
    fdiv d5, d5, d2
    fabs d4, d4
    fabs d5, d5
    mov w9, #63
    scvtf d6, w9
    fcmp d4, d6
    fccmp d5, d6, #2, ls
    b.hi 6f
    add x0, sp, #32
    mov x1, sp
    bl Lbanner_at
    cbz w0, 6f
    mov w22, #0
    mov w24, #-1                    ; the marker at that place
1:  ldr w9, [x19, #MD_NBAN]
    cmp w22, w9
    b.hs 3f
    ldr x23, [x19, #MD_BAN]
    mov w9, #BN_SIZE
    umaddl x23, w22, w9, x23
    mov x0, x23
    mov x1, sp
    bl Lbanner_same
    cbnz w0, 2f
    ldr x9, [x23]
    ldr w10, [x23, #8]
    ldr x11, [sp]
    ldr w12, [sp, #8]
    cmp x9, x11
    ccmp w10, w12, #0, eq
    csel w24, w22, w24, eq
    add w22, w22, #1
    b 1b
2:  mov x0, x19                     ; it is noted as it stands: forget it
    mov w1, w22
    bl Lbanner_drop
    mov x0, x19
    mov w1, #KD_BANNER
    mov x2, sp
    bl Ldeco_remove
    ldr x0, [sp, #BN_NAME]
    bl _free
    b 7f
3:  mov x0, x19
    bl Ltracked
    cmp w0, #256
    b.hi 5f
    tbnz w24, #31, 4f
    mov x0, x19
    mov w1, w24
    bl Lbanner_drop
4:  mov x0, x19
    mov x1, sp
    mov w2, #1
    fmov d0, d8
    fmov d1, d9
    bl Lbanner_add
    mov w9, #1
    str w9, [x19, #MD_DIRTY]
    b 7f
5:  ldr x0, [sp, #BN_NAME]
    bl _free
6:  mov w0, #2
    b 9f
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; ---------------------------------------------------------------- every tick

; Lmap_id(const SK*) -> w0 the number of its map, w1 1; w1 0 without one
Lmap_id:
    ldr x9, [x0, #SK_COMP]
    ldr w10, [x0, #SK_COUNT]
    mov w1, #0
    cbz x9, 1f
    cmp w10, #0
    b.le 1f
    stp x29, x30, [sp, #-16-NV_SIZE]!
    mov x29, sp
    CSTR x1, "minecraft:map_id"
    add x2, sp, #16
    bl _item_comp_get
    mov w1, #0
    cbz w0, 2f
    add x0, sp, #16
    bl _nbtr_int
    mov w1, #1
2:  ldp x29, x30, [sp], #16+NV_SIZE
1:  ret

; _maps_tick(): every carried map tracks the player, the held ones are painted. Game.tick_maps
FN _maps_tick
    ENTER 32
    bl Lown
    b.eq 9f
    LDX 19, mp_pl
    LDX 20, mp_iv
    cbz x19, 9f
    cbz x20, 9f
    LDX 21, mp_lvl
    ldr w22, [x21, #LVL_DIM]
    stp xzr, xzr, [sp]              ; the player's key
    ldr w9, [x20, #IV_SELECTED]
    str w9, [sp, #16]
    mov w23, #0                     ; slot
1:  mov w9, w23
    cmp w23, #36
    b.lo 2f
    mov w9, #40                     ; the off hand comes last
2:  ubfiz x24, x9, #5, #32
    add x24, x20, x24
    mov x0, x24
    bl Lmap_id
    cbz w1, 4f
    bl _maps_get
    cbz x0, 4f
    mov x25, x0
    ldr w9, [x25, #MD_FLAGS]
    ldr w10, [x25, #MD_DIM]
    tst w9, #MDF_TRACK
    ccmp w10, w22, #0, ne
    b.ne 3f
    mov w1, #DT_PLAYER
    mov w2, #KD_PLAYER
    mov x3, sp
    mov x4, #0
    mov w5, #1
    ldr d0, [x19, #PL_POS]
    ldr d1, [x19, #PL_POS+16]
    ldr s2, [x19, #PL_YAW]
    fcvt d2, s2
    bl Ldeco_add
    b 31f
3:  mov w1, #KD_PLAYER
    mov x2, sp
    bl Ldeco_remove
31: mov x0, x25
    mov x1, x24
    bl Lstatic
4:  add w23, w23, #1
    cmp w23, #36
    b.ls 1b
    ldr w9, [sp, #16]
    bl 5f
    mov w9, #40
    bl 5f
9:  LEAVE
    ; what is in slot w9 is painted
5:  mov x26, x30
    ubfiz x0, x9, #5, #32
    add x0, x20, x0
    bl Lmap_id
    cbz w1, 6f
    bl _maps_get
    cbz x0, 6f
    bl Lpaint
6:  mov x30, x26
    ret

; Lchunk(w0 cx, w1 cz) -> CH* or 0. Remembers the last one.
Lchunk:
    ADR x9, mp_chunk
    ldp w10, w11, [x9]
    ldr w12, [x9, #C_SET]
    cmp w10, w0
    ccmp w11, w1, #0, eq
    ccmp w12, #0, #4, eq
    b.eq 1f
    ldr x0, [x9, #C_PTR]
    ret
1:  stp w0, w1, [x9]
    mov w12, #1
    str w12, [x9, #C_SET]
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w2, w1
    mov w1, w0
    LDX 0, mp_lvl
    bl _lvl_chunk
    cbz x0, 2f
    ldr w9, [x0, #CH_STATE]
    cmp w9, #CS_GENERATED
    csel x0, x0, xzr, hs
2:  ADR x9, mp_chunk
    str x0, [x9, #C_PTR]
    ldp x29, x30, [sp], #16
    ret

; Lcolumn(w0 x, w1 z) -> w0 MapColor, w1 y of the block it is, w2 how deep the fluid is
Lcolumn:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    asr w0, w0, #4
    asr w1, w1, #4
    bl Lchunk
    ldp w3, w4, [sp, #16]
    ldp x29, x30, [sp], #32
    LDX 9, mp_lvl
    ldr w10, [x9, #LVL_MINY]
    ldr w11, [x9, #LVL_DMINY]
    cbz x0, 7f
    ldr w12, [x0, #CH_MAXY]         ; one above the highest block of the chunk
    sub w12, w12, #1                ; y
    cmp w12, w11
    b.lt 7f
    and w3, w3, #15
    bfi w3, w4, #4, #4
    add x0, x0, #CH_BLOCKS
    add x0, x0, w3, uxtw #1
    sub w13, w12, w10
    ubfiz x13, x13, #9, #32
    add x0, x0, x13                 ; the cell
    LDX 14, mp_cell
    mov w15, #0
1:  ldrh w16, [x0]
    ldrb w17, [x14, w16, uxtw]
    orr w15, w15, w17
    tst w17, #63
    b.ne 2f
    sub x0, x0, #512
    sub w12, w12, #1
    cmp w12, w11
    b.ge 1b
    tbz w15, #7, 7f
    mov w0, #0                      ; blocks, but none with a colour
    b 8f
2:  mov w2, #0
    mov w1, w12
    tbz w17, #6, 3f
    cmp w12, w11
    b.le 3f
    sub w12, w12, #1                ; down to where the fluid ends
4:  sub x0, x0, #512
    ldrh w3, [x0]
    ldrb w3, [x14, w3, uxtw]
    sub w12, w12, #1
    add w2, w2, #1
    cmp w12, w11
    b.le 5f
    tbnz w3, #6, 4b
5:  LDX 14, mp_top
    ldrb w0, [x14, w16, uxtw]
    ret
3:  and w0, w17, #63
    ret
7:  LDW 0, mp_ids+I_BEDROCK         ; nothing at all
8:  mov w1, w11
    mov w2, #0
    ret

; Lpaint(MD*): MapItem.update
.set P_COUNT, 0                 ; u16 by MapColor
.set P_ORDER, 128               ; u8[]: the colours in the order they turned up
.set P_NORDER, 192
.set P_STEP, 196
.set P_MORE, 200                ; the last column changed: the next one is painted too
.set P_X, 204                   ; the pixel's first block
.set P_Z, 208
.set P_D2, 212
.set P_DX, 216
.set P_DZ, 220
.set P_CEIL, 224
.set P_CHANGED, 228
.set P_END, 232
.set P_SIZE, 240
Lpaint:
    ENTER P_SIZE
    mov x19, x0
    LDX 20, mp_lvl
    ldr w9, [x19, #MD_FLAGS]
    tbnz w9, #0, 99f                ; locked
    ldr w9, [x19, #MD_DIM]
    ldr w10, [x20, #LVL_DIM]
    cmp w9, w10
    b.ne 99f
    ADR x9, mp_chunk
    str wzr, [x9, #C_SET]
    mov x0, sp
    mov x1, #P_SIZE
    bl _bzero
    ldr w9, [x20, #LVL_FLAGS]
    ubfx w9, w9, #1, #1
    str w9, [sp, #P_CEIL]
    ldr w10, [x19, #MD_SCALE]
    mov w22, #1
    lsl w22, w22, w10
    LDX 21, mp_pl
    ldp w11, w12, [x19, #MD_CX]
    scvtf d1, w11
    scvtf d2, w12
    ldr d3, [x21, #PL_POS]
    ldr d4, [x21, #PL_POS+16]
    fsub d3, d3, d1
    fsub d4, d4, d2
    fcvtms w23, d3
    fcvtms w24, d4
    sdiv w23, w23, w22
    sdiv w24, w24, w22
    add w23, w23, #64               ; the player's pixel
    add w24, w24, #64
    mov w25, #128
    sdiv w25, w25, w22
    lsr w25, w25, w9                ; half as far under a ceiling
    ldr w9, [x19, #MD_STEP]
    add w9, w9, #1
    str w9, [x19, #MD_STEP]
    and w9, w9, #15
    str w9, [sp, #P_STEP]
    sub w26, w23, w25               ; pixel x
    add w9, w23, w25
    str w9, [sp, #P_END]
1:  add w26, w26, #1
    ldr w9, [sp, #P_END]
    cmp w26, w9
    b.ge 90f
    and w9, w26, #15
    ldr w10, [sp, #P_STEP]
    ldr w11, [sp, #P_MORE]
    cmp w9, w10
    ccmp w11, #0, #0, ne
    b.eq 1b
    str wzr, [sp, #P_MORE]
    cmp w26, #128
    b.hs 1b
    movi d8, #0                     ; the height north of it
    sub w27, w24, w25
    sub w27, w27, #2                ; pixel z
2:  add w27, w27, #1
    add w9, w24, w25
    cmp w27, w9
    b.ge 1b
    cmn w27, #1
    b.lt 2b
    cmp w27, #128
    b.ge 2b
    sub w9, w26, w23
    sub w10, w27, w24
    mul w9, w9, w9
    madd w9, w10, w10, w9
    str w9, [sp, #P_D2]
    ldp w9, w10, [x19, #MD_CX]
    sdiv w9, w9, w22
    sdiv w10, w10, w22
    sxtw x9, w9
    sxtw x10, w10
    sub x9, x9, #64
    sub x10, x10, #64
    add x9, x9, w26, sxtw
    add x10, x10, w27, sxtw
    sxtw x11, w22
    mul x9, x9, x11
    mul x10, x10, x11
    cmp x9, w9, sxtw                ; outside what a block's place can be
    b.ne 2b
    cmp x10, w10, sxtw
    b.ne 2b
    add x12, x9, x11
    add x13, x10, x11
    cmp x12, w12, sxtw
    b.ne 2b
    cmp x13, w13, sxtw
    b.ne 2b
    stp w9, w10, [sp, #P_X]
    asr w0, w9, #4
    asr w1, w10, #4
    bl Lchunk
    cbz x0, 2b
    mov w28, #0                     ; how deep
    mov x21, #0                     ; the heights together
    ldr w9, [sp, #P_CEIL]
    cbz w9, 3f
    ; a pattern of dirt and stone
    ldp w9, w10, [sp, #P_X]
    MOV32 w11, 231871
    madd w9, w10, w11, w9
    mul w10, w9, w9
    MOV32 w11, 31287121
    mul w10, w10, w11
    mov w11, #11
    madd w10, w9, w11, w10
    ADR x11, mp_ids
    ldr w0, [x11, #I_STONE]
    ldr w12, [x11, #I_DIRT]
    tst w10, #1<<20
    csel w0, w12, w0, eq
    mov w9, #100
    scvtf d9, w9
    b 7f
3:  str wzr, [sp, #P_NORDER]
    str wzr, [sp, #P_DX]
4:  str wzr, [sp, #P_DZ]
5:  ldp w0, w1, [sp, #P_X]
    ldp w9, w10, [sp, #P_DX]
    add w0, w0, w9
    add w1, w1, w10
    bl Lcolumn
    add x21, x21, w1, sxtw
    add w28, w28, w2
    mov x9, sp                      ; count its colour
    ldrh w10, [x9, w0, uxtw #1]
    cbnz w10, 51f
    ldr w11, [sp, #P_NORDER]
    add x12, sp, #P_ORDER
    strb w0, [x12, w11, uxtw]
    add w11, w11, #1
    str w11, [sp, #P_NORDER]
51: add w10, w10, #1
    strh w10, [x9, w0, uxtw #1]
    ldr w9, [x19, #MD_NBAN]
    cbz w9, 52f
    mov x0, x19
    ldp w1, w2, [sp, #P_X]
    ldp w9, w10, [sp, #P_DX]
    add w1, w1, w9
    add w2, w2, w10
    bl Lcheck_banners
52: ldr w9, [sp, #P_DZ]
    add w9, w9, #1
    str w9, [sp, #P_DZ]
    cmp w9, w22
    b.lt 5b
    ldr w9, [sp, #P_DX]
    add w9, w9, #1
    str w9, [sp, #P_DX]
    cmp w9, w22
    b.lt 4b
    mul w9, w22, w22
    sdiv w28, w28, w9
    scvtf d9, x21
    scvtf d1, w9
    fdiv d9, d9, d1                 ; exact: a power of two
    ; the most frequent colour, the first one of equals
    mov w0, #0
    mov w9, #0
    mov w10, #0
    ldr w11, [sp, #P_NORDER]
    add x12, sp, #P_ORDER
    mov x15, sp
6:  ldrb w13, [x12, w10, uxtw]
    ldrh w14, [x15, w13, uxtw #1]
    strh wzr, [x15, w13, uxtw #1]
    cmp w14, w9
    csel w9, w14, w9, hi
    csel w0, w13, w0, hi
    add w10, w10, #1
    cmp w10, w11
    b.lo 6b
7:  ; the shade
    add w9, w26, w27
    and w9, w9, #1
    scvtf d0, w9
    cmp w0, #MC_WATER
    b.ne 71f
    scvtf d1, w28
    LDCD d2, Lc01
    fmul d1, d1, d2
    LDCD d2, Lc02
    fmul d2, d0, d2
    fadd d1, d1, d2
    fmov d2, #0.5
    fcmp d1, d2
    mov w10, #2
    b.mi 72f
    LDCD d2, Lc09
    fcmp d1, d2
    cset w10, le
    b 72f
71: fsub d1, d9, d8
    fmov d2, #4.0
    fmul d1, d1, d2
    add w10, w22, #4
    scvtf d2, w10
    fdiv d1, d1, d2
    fmov d2, #0.5
    fsub d2, d0, d2
    LDCD d3, Lc04
    fmul d2, d2, d3
    fadd d1, d1, d2
    LDCD d2, Lc06
    fcmp d1, d2
    mov w10, #2
    b.gt 72f
    fneg d2, d2
    fcmp d1, d2
    cset w10, pl
72: fmov d8, d9
    tbnz w27, #31, 2b
    ldr w11, [sp, #P_D2]
    mul w12, w25, w25
    cmp w11, w12
    b.ge 2b
    sub w12, w25, #2                ; thins out at the rim
    mul w12, w12, w12
    cmp w11, w12
    ccmp w9, #0, #0, gt
    b.eq 2b
    orr w10, w10, w0, lsl #2
    ldr x11, [x19, #MD_COLORS]
    ubfiz x12, x27, #7, #32
    add x11, x11, x12
    ldrb w12, [x11, w26, uxtw]
    cmp w12, w10
    b.eq 2b
    strb w10, [x11, w26, uxtw]
    mov w9, #1
    str w9, [sp, #P_MORE]
    str w9, [sp, #P_CHANGED]
    b 2b
90: ldr w9, [sp, #P_CHANGED]
    cbz w9, 99f
    str w9, [x19, #MD_DIRTY]
    mov x0, x19
    bl Lchanged
99: LEAVE
.section __TEXT,__const
.p2align 3
Lc01: .double 0.1
Lc02: .double 0.2
Lc04: .double 0.4
Lc06: .double 0.6
Lc09: .double 0.9
.text
.p2align 2

; ---------------------------------------------------------------- new maps

; Llast(): the highest number given out is known from here on
Llast:
    LDW 9, mp_lastst
    cbz w9, 1f
    ret
1:  ENTER PATH_CAP+3*NV_SIZE
    .set L_NV, PATH_CAP
    mov w20, #-1
    CSTR x0, "maps/last_id.dat"
    mov x1, sp
    add x2, sp, #L_NV
    bl Lread
    cbz x0, 3f
    mov x19, x0
    add x0, sp, #L_NV+NV_SIZE
    add x1, sp, #L_NV
    CSTR x2, "map"
    bl _nbtr_get
    cmp w0, #TAG_INT
    b.ne 2f
    add x0, sp, #L_NV+NV_SIZE
    bl _nbtr_int
    mov w20, w0
2:  mov x0, x19
    bl _free
3:  STW 20, mp_last, x9
    mov w9, #1
    STW 9, mp_lastst, x10
    LEAVE

; _maps_fresh(w0 x, w1 z, w2 scale, w3 LVL_DIM) -> MD* under the next number. createFresh: in the middle of its cell
FN _maps_fresh
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    bl Llast
    bl Lnew_md
    mov x23, x0
    LDW 9, mp_last
    add w9, w9, #1
    STW 9, mp_last, x10
    str w9, [x23, #MD_ID]
    mov w9, #2
    STW 9, mp_lastst, x10
    str w21, [x23, #MD_SCALE]
    str w22, [x23, #MD_DIM]
    add w9, w21, #7                 ; cells of 128 << scale blocks
    mov w10, #1
    lsl w10, w10, w9
    lsr w10, w10, #1
    sub w10, w10, #64
    add w11, w19, #64
    asr w11, w11, w9
    lsl w11, w11, w9
    add w11, w11, w10
    add w12, w20, #64
    asr w12, w12, w9
    lsl w12, w12, w9
    add w12, w12, w10
    stp w11, w12, [x23, #MD_CX]
    mov w9, #1
    str w9, [x23, #MD_DIRTY]
    mov x0, x23
    bl Lput
    mov x0, x23
    LEAVE

; Lset_id(SK*, w1 id, w2 1 or 0 = it has no id): it is that map now, and no longer one to be worked on
Lset_id:
    stp x29, x30, [sp, #-32-2*ED_SIZE]!
    mov x29, sp
    rev w1, w1
    str w1, [sp, #16]
    add x9, sp, #32
    CSTR x10, "minecraft:map_id"
    add x11, sp, #16
    stp x10, x11, [x9]
    mov x10, #4
    mov x11, #TAG_INT
    stp x10, x11, [x9, #16]
    CSTR x10, "minecraft:map_post_processing"
    stp x10, xzr, [x9, #ED_SIZE]
    stp xzr, xzr, [x9, #ED_SIZE+16]
    add x10, x9, #ED_SIZE
    cmp w2, #0
    csel x1, x9, x10, ne
    cinc w2, w2, ne
    csinc w2, w2, wzr, ne
    bl _work_edit
    ldp x29, x30, [sp], #32+2*ED_SIZE
    ret

; _maps_use(SK *in the hand, w1 creative) -> 1 when it was an empty map. EmptyMapItem.use. Who calls counts and swings.
FN _maps_use
    ENTER SK_SIZE
    mov x19, x0
    mov w20, w1
    bl Lown
    b.eq 8f
    ldr w9, [x19, #SK_COUNT]
    cmp w9, #0
    b.le 8f
    ldr w9, [x19, #SK_ITEM]
    LDW 10, mp_ids+I_EMPTY
    cmp w9, w10
    b.ne 8f
    LDX 21, mp_pl
    LDX 22, mp_lvl
    ldr d0, [x21, #PL_POS]
    ldr d1, [x21, #PL_POS+16]
    fcvtms w0, d0
    fcvtms w1, d1
    mov w2, #0
    ldr w3, [x22, #LVL_DIM]
    bl _maps_fresh
    ldr w23, [x0, #MD_ID]
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x0, sp
    LDW 1, mp_ids+I_FILLED
    mov w2, #1
    bl _item_set
    mov x0, sp
    mov w1, w23
    mov w2, #1
    bl Lset_id
    cbnz w20, 2f
    ldr w9, [x19, #SK_COUNT]
    cmp w9, #1
    b.ne 1f
    mov x0, x19                     ; it takes the last one's place
    bl _item_clear
    mov x0, x19
    mov x1, sp
    bl _item_move
    b 3f
1:  mov x0, x19
    mov w1, #1
    mov w2, #0
    bl _item_consume
2:  LDX 0, mp_iv
    mov x1, sp
    bl _inv_add
    ldr w9, [sp, #SK_COUNT]
    cmp w9, #0
    b.le 3f
    mov x0, x22
    mov x1, sp
    mov x2, x21
    mov w3, #0
    bl _item_throw
    mov x0, sp
    bl _item_clear
3:  LDW 1, mp_ids+I_SOUND
    tbnz w1, #31, 4f
    mov x0, x22
    ldp d0, d1, [x21, #PL_POS]
    ldr d2, [x21, #PL_POS+16]
    fmov s3, #1.0
    fmov s4, #1.0
    bl _lvl_sound
4:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; _maps_made(SK*) -> 1 if it was a map waiting for its copy. MapItem.onCraftedPostProcess
FN _maps_made
    ENTER NV_SIZE
    mov x19, x0
    ldr w9, [x19, #SK_ITEM]
    LDW 10, mp_ids+I_FILLED
    cmp w9, w10
    b.ne 8f
    CSTR x1, "minecraft:map_post_processing"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 8f
    mov x0, sp
    bl _nbtr_int
    mov w20, w0
    mov x0, x19
    bl Lmap_id
    mov w21, w0
    mov w27, w1
    cbz w1, 7f
    bl Lown
    b.eq 7f                         ; a server gives it its number
    mov w0, w21
    bl _maps_get
    cbz x0, 7f
    mov x22, x0
    ldp w0, w1, [x22, #MD_CX]
    ldr w2, [x22, #MD_SCALE]
    ldr w3, [x22, #MD_DIM]
    cmp w20, #1
    b.ne 1f
    add w2, w2, #1                  ; scaled: nothing on it yet
    mov w9, #4
    cmp w2, w9
    csel w2, w2, w9, lo
1:  bl _maps_fresh
    mov x23, x0
    mov w9, w21
    ldr w21, [x23, #MD_ID]
    cmp w9, w21
    b.eq 7f                         ; last_id.dat was wrong and the new one took its place
    ldr x0, [x22, #MD_DIMNAME]
    cbz x0, 2f
    bl _strdup
    str x0, [x23, #MD_DIMNAME]
2:  ldr w9, [x22, #MD_FLAGS]
    and w9, w9, #~MDF_LOCKED
    str w9, [x23, #MD_FLAGS]
    cmp w20, #1
    b.eq 7f
    ; lockMap: everything on it but the frames
    orr w9, w9, #MDF_LOCKED
    str w9, [x23, #MD_FLAGS]
    ldr x9, [x22, #MD_CX]
    str x9, [x23, #MD_CX]
    ldr x0, [x23, #MD_COLORS]
    ldr x1, [x22, #MD_COLORS]
    mov x2, #16384
    bl _memcpy
    mov w24, #0
3:  ldr w9, [x22, #MD_NBAN]
    cmp w24, w9
    b.hs 4f
    ldr x25, [x22, #MD_BAN]
    mov w9, #BN_SIZE
    umaddl x25, w24, w9, x25
    add w24, w24, #1
    ldp x9, x10, [x25]
    stp x9, x10, [sp]
    ldr x0, [x25, #BN_NAME]
    bl Lname_dup
    str x0, [sp, #BN_NAME]
    ldr w9, [x23, #MD_NBAN]
    add w9, w9, #1
    str w9, [x23, #MD_NBAN]
    mov w10, #BN_SIZE
    umull x1, w9, w10
    ldr x0, [x23, #MD_BAN]
    bl _realloc
    str x0, [x23, #MD_BAN]
    mov w10, #BN_SIZE
    mov w9, w24
    sub w9, w9, #1
    umaddl x0, w9, w10, x0
    ldp x9, x10, [sp]
    stp x9, x10, [x0]
    ldr x9, [sp, #BN_NAME]
    str x9, [x0, #BN_NAME]
    b 3b
4:  mov w24, #0
5:  ldr w9, [x22, #MD_NDECO]
    cmp w24, w9
    b.hs 7f
    mov x0, x23
    bl Ldeco_room
    mov x26, x0
    ldr x25, [x22, #MD_DECO]
    ubfiz x9, x24, #5, #32
    add x25, x25, x9
    add w24, w24, #1
    ldp x9, x10, [x25]
    stp x9, x10, [x26]
    ldr x9, [x25, #16]
    str x9, [x26, #16]
    ldr x0, [x25, #DC_NAME]
    bl Lname_dup
    str x0, [x26, #DC_NAME]
    ldrb w9, [x25, #DC_KIND]
    cmp w9, #KD_ITEM
    b.ne 5b
    ldr x0, [x25, #DC_KEY]
    bl _strdup
    str x0, [x26, #DC_KEY]
    b 5b
7:  mov x0, x19
    mov w1, w21
    mov w2, w27
    bl Lset_id
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; _maps_remote(w0 id, w1 scale, w2 locked, const u8 *decorations, w4 how many or -1 = as they are, const MP *part or 0):
; ClientboundMapItemData. A decoration is DC_SIZE bytes: DC_TYPE to DC_ROT, and DC_NAME made by _maps_mkname or 0,
; which becomes the map's. MP is {i32 x, z, width, height, const u8 *colours}.
FN _maps_remote
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov x22, x3
    mov w23, w4
    mov x24, x5
    bl Llook
    cbz x0, 10f
    ldr x9, [x0, #MD_COLORS]
    cbnz x9, 1f
    b 12f                           ; "there is none" of _maps_get: Lput puts the new one in its place
10: LDW 9, mp_n
    mov w10, #MOST_REMOTE
    cmp w9, w10
    b.hs 9f
12: bl Lnew_md
    mov x25, x0
    str w19, [x0, #MD_ID]
    cmp w20, #0
    csel w9, w20, wzr, gt
    str w9, [x0, #MD_SCALE]
    LDX 9, mp_lvl
    cbz x9, 11f
    ldr w9, [x9, #LVL_DIM]
    str w9, [x0, #MD_DIM]
11: bl Lput
    mov x0, x25
1:  mov x25, x0
    ldr w9, [x25, #MD_FLAGS]
    and w10, w9, #~MDF_LOCKED
    cmp w21, #0
    cset w11, ne
    orr w10, w10, w11
    cmp w9, w10
    b.eq 2f
    str w10, [x25, #MD_FLAGS]
    bl Lchanged
2:  tbnz w23, #31, 4f
    mov x0, x25
    bl Lempty_deco
    mov x0, x25
    bl Lmoved
3:  cbz w23, 4f
    sub w23, w23, #1
    mov x0, x25
    bl Ldeco_room
    ldr w9, [x22]
    str w9, [x0]
    mov w9, #KD_REMOTE
    strb w9, [x0, #DC_KIND]
    ldr x9, [x22, #DC_NAME]
    str x9, [x0, #DC_NAME]
    add x22, x22, #DC_SIZE
    b 3b
4:  cbz x24, 9f
    ldp w10, w11, [x24]             ; x, z
    ldp w12, w13, [x24, #8]
    ldr x14, [x24, #16]
    ldr x15, [x25, #MD_COLORS]
    mov w16, #0                     ; changed
    mov w2, #0
5:  cmp w2, w13
    b.ge 8f
    mov w1, #0
6:  cmp w1, w12
    b.ge 7f
    ldrb w3, [x14], #1
    add w4, w10, w1
    add w5, w11, w2
    add w1, w1, #1
    orr w6, w4, w5
    cmp w6, #128
    b.hs 6b
    add w4, w4, w5, lsl #7
    ldrb w6, [x15, w4, uxtw]
    cmp w6, w3
    b.eq 6b
    strb w3, [x15, w4, uxtw]
    mov w16, #1
    b 6b
7:  add w2, w2, #1
    b 5b
8:  cbz w16, 9f
    mov x0, x25
    bl Lchanged
9:  LEAVE

; _maps_mkname(const NV*) -> a name for _maps_remote, or 0
FN _maps_mkname
    b Lname_nv

; ---------------------------------------------------------------- files

; Lread(cstr name below data/minecraft, char buf[PATH_CAP], NV *out) -> bytes for _free and `data` of it, or 0
Lread:
    ENTER 16+NV_SIZE
    mov x19, x1
    mov x20, x2
    mov x3, x0
    mov x0, x1
    mov x1, #PATH_CAP
    mov w2, #SP_DATA
    bl _save_path
    tbnz x0, #63, 8f
    mov x0, x19
    mov x1, sp
    bl _rt_read_file
    cbz x0, 9f
    mov x21, x0
    ldr x1, [sp]
    add x2, sp, #8
    mov x3, #MAX_NBT
    bl _nbt_inflate
    mov x22, x0
    mov x0, x21
    bl _free
    cbz x22, 8f
    add x0, sp, #16
    mov x1, x22
    ldr x2, [sp, #8]
    bl _nbtr_root
    cbz w0, 7f
    mov x0, x20
    add x1, sp, #16
    CSTR x2, "data"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    mov x0, x22
    b.eq 9f
7:  mov x0, x22
    bl _free
8:  mov x0, #0
9:  LEAVE

; Lint(x20 compound, x2 key, w3 default) -> w0 an int or a byte of it, w1 1 when it is there. x21 NV for it.
Lint:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w3, [sp, #16]
    mov x0, x21
    mov x1, x20
    bl _nbtr_get
    cmp w0, #TAG_INT
    ccmp w0, #TAG_BYTE, #4, ne
    ldr w0, [sp, #16]
    mov w1, #0
    b.ne 1f
    mov x0, x21
    bl _nbtr_int
    mov w1, #1
1:  ldp x29, x30, [sp], #32
    ret

; Lpos(const NV *entry, i32 out[3]) -> 1 if its "pos" is three ints. x21 NV for it.
Lpos:
    ENTER NI_SIZE+NV_SIZE
    mov x19, x1
    mov x1, x0
    mov x0, x21
    CSTR x2, "pos"
    bl _nbtr_get
    ldr w9, [x21, #NV_COUNT]
    cmp w9, #3
    b.ne 8f
    cmp w0, #TAG_INTS
    b.ne 1f
    ldr x9, [x21, #NV_PTR]
    ldr x10, [x9]
    ldr w11, [x9, #8]
    rev32 x10, x10
    rev w11, w11
    str x10, [x19]
    str w11, [x19, #8]
    b 7f
1:  cmp w0, #TAG_LIST
    b.ne 8f
    mov x0, sp
    mov x1, x21
    bl _nbtr_iter
    mov w20, #3
2:  mov x0, sp
    add x1, sp, #NI_SIZE
    bl _nbtr_next
    cmp w0, #TAG_INT
    b.ne 8f
    add x0, sp, #NI_SIZE
    bl _nbtr_int
    str w0, [x19], #4
    subs w20, w20, #1
    b.ne 2b
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; Lload(w0 id) -> MD* from data/minecraft/maps/<id>.dat, or 0
.set F_PATH, 0
.set F_DATA, PATH_CAP
.set F_NV, F_DATA+NV_SIZE
.set F_LIST, F_NV+NV_SIZE
.set F_EL, F_LIST+NV_SIZE
.set F_IT, F_EL+NV_SIZE
.set F_BN, F_IT+NI_SIZE
.set F_NAME, F_BN+32
.set F_SIZE, F_NAME+32
Lload:
    ENTER F_SIZE
    mov w22, w0
    str x0, [sp, #-16]!
    add x0, sp, #16+F_NAME
    mov x1, #32
    CSTR x2, "maps/%d.dat"
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #F_NAME
    mov x1, sp
    add x2, sp, #F_DATA
    bl Lread
    cbz x0, 99f
    mov x19, x0                     ; the bytes
    add x20, sp, #F_DATA
    add x21, sp, #F_NV
    mov x22, #0
    CSTR x2, "xCenter"
    bl Lint
    cbz w1, 98f
    mov w23, w0
    CSTR x2, "zCenter"
    bl Lint
    cbz w1, 98f
    mov w24, w0
    bl Lnew_md
    mov x22, x0
    stp w23, w24, [x22, #MD_CX]
    CSTR x2, "scale"
    mov w3, #0
    bl Lint
    cmp w0, #4
    mov w9, #4
    csel w0, w0, w9, lt
    cmp w0, #0
    csel w0, w0, wzr, gt
    str w0, [x22, #MD_SCALE]
    CSTR x2, "locked"
    mov w3, #0
    bl Lint
    cmp w0, #0
    cset w23, ne
    CSTR x2, "trackingPosition"
    mov w3, #1
    bl Lint
    cmp w0, #0
    cset w9, ne
    orr w23, w23, w9, lsl #1
    CSTR x2, "unlimitedTracking"
    mov w3, #0
    bl Lint
    cmp w0, #0
    cset w9, ne
    orr w23, w23, w9, lsl #2
    str w23, [x22, #MD_FLAGS]
    ; which dimension
    mov x0, x21
    mov x1, x20
    CSTR x2, "dimension"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 3f                         ; the overworld, 0
    mov x0, x21
    mov x1, sp
    mov x2, #PATH_CAP
    bl _nbtr_str
    ADR x23, Ldims
    mov w24, #0
1:  ldr x0, [x23, w24, uxtw #3]
    mov x1, sp
    bl _strcmp
    cbz w0, 2f
    add w24, w24, #1
    cmp w24, #3
    b.lo 1b
    mov x0, sp
    bl _strdup
    str x0, [x22, #MD_DIMNAME]
    mov w24, #-1
2:  str w24, [x22, #MD_DIM]
3:  mov x0, x21
    mov x1, x20
    CSTR x2, "colors"
    bl _nbtr_get
    cmp w0, #7                      ; a byte array
    b.ne 4f
    ldr x0, [x22, #MD_COLORS]
    ldr x1, [x21, #NV_PTR]
    ldr w2, [x21, #NV_COUNT]
    mov w9, #16384
    cmp w2, w9
    csel w2, w2, w9, lo
    bl _memcpy
4:  mov x0, x21
    mov x1, x20
    CSTR x2, "horizon_mod_data"
    bl _nbtr_get
    cbz w0, 5f
    ldr x24, [x21, #NV_KEY]         ; the whole entry
    sub x24, x24, #3
    ldr x25, [x21, #NV_END]
    sub x25, x25, x24
    add x0, x25, #8
    bl _rt_alloc
    str x0, [x22, #MD_MODS]
    str w25, [x0], #8
    mov x1, x24
    mov x2, x25
    bl _memcpy
    ; banners
5:  CSTR x2, "banners"
    bl 20f
    cbz w0, 8f
6:  bl 21f
    cbz w0, 8f
    add x0, sp, #F_EL
    add x1, sp, #F_BN
    bl Lpos
    cbz w0, 6b
    str wzr, [sp, #F_BN+BN_COLOR]   ; white, unless it names another
    mov x0, x21
    add x1, sp, #F_EL
    CSTR x2, "color"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 7f
    mov x0, x21
    bl Ldye
    str w0, [sp, #F_BN+BN_COLOR]
7:  str xzr, [sp, #F_BN+BN_NAME]
    mov x0, x21
    add x1, sp, #F_EL
    CSTR x2, "name"
    bl _nbtr_get
    cbz w0, 71f
    mov x0, x21
    bl Lname_nv
    str x0, [sp, #F_BN+BN_NAME]
71: mov x0, x22
    add x1, sp, #F_BN
    mov w2, #0
    ldr w9, [sp, #F_BN]
    scvtf d0, w9
    ldr w9, [sp, #F_BN+8]
    scvtf d1, w9
    bl Lbanner_add
    b 6b
    ; frames
8:  CSTR x2, "frames"
    bl 20f
    cbz w0, 98f
9:  bl 21f
    cbz w0, 98f
    add x0, sp, #F_EL
    add x1, sp, #F_BN
    bl Lpos
    cbz w0, 9b
    add x20, sp, #F_EL
    CSTR x2, "rotation"
    bl Lint
    str w0, [sp, #F_BN+FR_ROT]
    mov w23, w1
    CSTR x2, "entity_id"
    bl Lint
    str w0, [sp, #F_BN+FR_ID]
    add x20, sp, #F_DATA
    tst w23, w1
    b.eq 9b
    ldr w23, [x22, #MD_NFRM]
    add w9, w23, #1
    str w9, [x22, #MD_NFRM]
    mov w10, #FR_SIZE
    umull x1, w9, w10
    ldr x0, [x22, #MD_FRM]
    bl _realloc
    str x0, [x22, #MD_FRM]
    mov w10, #FR_SIZE
    umaddl x0, w23, w10, x0
    add x11, sp, #F_BN
    ldp x9, x10, [x11]
    stp x9, x10, [x0]
    ldr w9, [sp, #F_BN+16]
    str w9, [x0, #16]
    ldr w9, [sp, #F_BN]
    scvtf d0, w9
    ldr w9, [sp, #F_BN+8]
    scvtf d1, w9
    ldr w9, [sp, #F_BN+FR_ROT]
    scvtf d2, w9
    ldr w9, [sp, #F_BN+FR_ID]
    str x9, [sp, #F_BN]
    str wzr, [sp, #F_BN+8]
    mov x0, x22
    mov w1, #DT_FRAME
    mov w2, #KD_FRAME
    add x3, sp, #F_BN
    mov x4, #0
    mov w5, #0
    bl Ldeco_add
    b 9b
98: mov x0, x19
    bl _free
    mov x0, x22
99: LEAVE
    ; list x2 of the map -> w0 0 when there is none
20: mov x28, x30
    add x0, sp, #F_LIST
    mov x1, x20
    bl _nbtr_get
    cmp w0, #TAG_LIST
    mov w0, #0
    b.ne 22f
    add x0, sp, #F_IT
    add x1, sp, #F_LIST
    bl _nbtr_iter
    mov w0, #1
22: mov x30, x28
    ret
    ; its next element that is a compound -> w0 0 at the end
21: mov x28, x30
23: add x0, sp, #F_IT
    add x1, sp, #F_EL
    bl _nbtr_next
    cbz w0, 22b
    cmp w0, #TAG_COMPOUND
    b.ne 23b
    b 22b

; Ldye(const NV *string) -> w0 dye by name, white for others
Ldye:
    ENTER 32
    mov x1, sp
    mov x2, #32
    bl _nbtr_str
    mov w19, #0
    tbnz w0, #31, 8f
    ADR x20, Ltypes+16*DT_BANNER
1:  ldr x0, [x20], #16
    add x0, x0, #7                  ; after "banner_"
    mov x1, sp
    bl _strcmp
    cbz w0, 9f
    add w19, w19, #1
    cmp w19, #16
    b.lo 1b
8:  mov w19, #0
9:  mov w0, w19
    LEAVE

; Lwrite(NW*, cstr name below data/minecraft) -> 0 or -1. The writer holds the open `data`. Frees it.
Lwrite:
    ENTER PATH_CAP+16
    mov x19, x0
    mov x20, x1
    mov w23, #-1
    bl _nbtw_end
    mov x0, x19
    CSTR x1, "DataVersion"
    MOV32 x2, DATA_VERSION
    bl _nbtw_int
    mov x0, x19
    bl _nbtw_end
    ldp x0, x1, [x19, #NW_BUF]
    add x2, sp, #PATH_CAP
    mov w3, #1
    mov x4, #0
    bl _nbt_deflate
    mov x21, x0
    mov x0, x19
    bl _nbtw_free
    cbz x21, 9f
    mov x0, sp
    mov x1, #PATH_CAP
    mov w2, #SP_DATA
    mov x3, x20
    bl _save_path
    tbnz x0, #63, 8f
    mov x0, sp
    mov x1, x21
    ldr x2, [sp, #PATH_CAP]
    bl _rt_write_file
    mov w23, w0
8:  mov x0, x21
    bl _free
9:  mov w0, w23
    LEAVE

; Lbegin(NW*): the root and its `data`
Lbegin:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _nbtw_init
    ldr x0, [sp, #16]
    CSTR x1, ""
    bl _nbtw_begin
    ldr x0, [sp, #16]
    CSTR x1, "data"
    bl _nbtw_begin
    ldp x29, x30, [sp], #32
    ret

; _maps_save() -> 0, or -1 when a file could not be written: it is tried again next time
FN _maps_save
    ENTER PATH_CAP
    mov w22, #0
    bl Lown
    b.eq 9f
    LDW 9, mp_lastst                ; nothing to make a folder for
    cmp w9, #2
    b.eq 1f
    LDX 19, mp_tab
    LDW 20, mp_cap
0:  cbz w20, 9f
    sub w20, w20, #1
    ldr x9, [x19], #8
    cbz x9, 0b
    ldr w9, [x9, #MD_DIRTY]
    cbz w9, 0b
1:  mov x0, sp
    mov x1, #PATH_CAP
    mov w2, #SP_DATA
    CSTR x3, "maps"
    bl _save_path
    tbnz x0, #63, 8f
    mov x0, sp
    bl _rt_mkdirs
    LDX 19, mp_tab
    LDW 20, mp_cap
2:  cbz w20, 3f
    sub w20, w20, #1
    ldr x21, [x19], #8
    cbz x21, 2b
    ldr w9, [x21, #MD_DIRTY]
    cbz w9, 2b
    mov x0, x21
    bl Lsave_map
    orr w22, w22, w0
    cbnz w0, 2b
    str wzr, [x21, #MD_DIRTY]
    b 2b
3:  LDW 9, mp_lastst
    cmp w9, #2
    b.ne 9f
    mov x0, sp
    bl Lbegin
    mov x0, sp
    CSTR x1, "map"
    LDW 2, mp_last
    sxtw x2, w2
    bl _nbtw_int
    mov x0, sp
    CSTR x1, "maps/last_id.dat"
    bl Lwrite
    orr w22, w22, w0
    cbnz w0, 9f
    mov w9, #1
    STW 9, mp_lastst, x10
    b 9f
8:  mov w22, #-1
9:  mov w0, w22
    LEAVE

; Lsave_map(const MD*) -> 0 or -1
Lsave_map:
    ENTER NW_SIZE+32
    mov x19, x0
    mov x20, sp
    mov x0, x20
    bl Lbegin
    ldr x2, [x19, #MD_DIMNAME]
    cbnz x2, 1f
    ldr w9, [x19, #MD_DIM]
    ADR x10, Ldims
    ldr x2, [x10, w9, uxtw #3]
1:  mov x0, x20
    CSTR x1, "dimension"
    bl _nbtw_string
    mov x0, x20
    CSTR x1, "xCenter"
    ldrsw x2, [x19, #MD_CX]
    bl _nbtw_int
    mov x0, x20
    CSTR x1, "zCenter"
    ldrsw x2, [x19, #MD_CZ]
    bl _nbtw_int
    mov x0, x20
    CSTR x1, "colors"
    ldr x2, [x19, #MD_COLORS]
    mov w3, #16384
    bl _nbtw_bytes
    ldr w2, [x19, #MD_SCALE]        ; the rest only where it is not the usual
    cbz w2, 2f
    mov x0, x20
    CSTR x1, "scale"
    bl _nbtw_byte
2:  ldr w21, [x19, #MD_FLAGS]
    tbz w21, #0, 3f
    mov x0, x20
    CSTR x1, "locked"
    mov x2, #1
    bl _nbtw_byte
3:  tbnz w21, #1, 4f
    mov x0, x20
    CSTR x1, "trackingPosition"
    mov x2, #0
    bl _nbtw_byte
4:  tbz w21, #2, 5f
    mov x0, x20
    CSTR x1, "unlimitedTracking"
    mov x2, #1
    bl _nbtw_byte
5:  ldr w22, [x19, #MD_NBAN]
    cbz w22, 8f
    mov x0, x20
    CSTR x1, "banners"
    mov w2, #TAG_COMPOUND
    mov w3, w22
    bl _nbtw_list
    ldr x23, [x19, #MD_BAN]
6:  mov x0, x20
    CSTR x1, "pos"
    mov x2, x23
    mov w3, #3
    bl _nbtw_ints
    ldr w9, [x23, #BN_COLOR]
    ADR x10, Ltypes+16*DT_BANNER
    add x10, x10, w9, uxtw #4
    ldr x2, [x10]
    add x2, x2, #7
    mov x0, x20
    CSTR x1, "color"
    bl _nbtw_string
    ldr x1, [x23, #BN_NAME]
    cbz x1, 7f
    ldr w2, [x1], #8
    sub x2, x2, #1                  ; the entry without the end of its compound
    mov x0, x20
    bl _nbtw_raw
7:  mov x0, x20
    bl _nbtw_end
    add x23, x23, #BN_SIZE
    subs w22, w22, #1
    b.ne 6b
8:  ldr w22, [x19, #MD_NFRM]
    cbz w22, 10f
    mov x0, x20
    CSTR x1, "frames"
    mov w2, #TAG_COMPOUND
    mov w3, w22
    bl _nbtw_list
    ldr x23, [x19, #MD_FRM]
9:  mov x0, x20
    CSTR x1, "pos"
    mov x2, x23
    mov w3, #3
    bl _nbtw_ints
    mov x0, x20
    CSTR x1, "rotation"
    ldrsw x2, [x23, #FR_ROT]
    bl _nbtw_int
    mov x0, x20
    CSTR x1, "entity_id"
    ldrsw x2, [x23, #FR_ID]
    bl _nbtw_int
    mov x0, x20
    bl _nbtw_end
    add x23, x23, #FR_SIZE
    subs w22, w22, #1
    b.ne 9b
10: ldr x1, [x19, #MD_MODS]
    cbz x1, 11f
    ldr w2, [x1], #8
    mov x0, x20
    bl _nbtw_raw
11: ldr w9, [x19, #MD_ID]
    str x9, [sp, #-16]!
    add x0, sp, #16+NW_SIZE
    mov x1, #32
    CSTR x2, "maps/%d.dat"
    bl _snprintf
    add sp, sp, #16
    mov x0, x20
    add x1, sp, #NW_SIZE
    bl Lwrite
    LEAVE
