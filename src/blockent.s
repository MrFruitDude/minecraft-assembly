; Block entities (BE in parity.inc): furnaces, chests, barrels, hoppers, dispensers, droppers, crafters, shulker
; boxes and signs. Creating, ticking, moving items, the comparator signal, and vanilla's NBT.
; Every other type is kept as the NBT it was loaded from, so saving a world loses nothing.
; Simulation thread only.
;
; Layout behind the BE header (BE_DATA, 64 bytes):
;   furnaces  BEF_*: the counters of parity.inc, then the fuel's speed and the recipes used
;   hopper    BEH_*: cooldown, and the game time of its last tick
;   signs     BES_PTR: the text of both sides (SG)
;   campfire  BECF_*: how long each food lies there and how long it takes. Its four slots are no container: hoppers, droppers
;             and comparators do not see them (_be_slots)
;   all       BE_KIND, BE_RAW: the kind below, and the NBT it was loaded from
; BE_FLAGS: 1 changed (the level clears it when it saves), 2 BE_NAME replaces the loaded CustomName,
; 4 the loot table in BE_RAW has not been rolled yet: it has no items until then.
;
; Sources in reference/horizon/crates: horizon-client/src/furnace.rs,
; horizon-client/src/game/blocks/machines/{mod,native_items,loot_access}.rs,
; horizon-client-core/src/block_entity_nbt.rs, horizon-client-render/src/signs.rs
.include "macros.inc"
.include "parity.inc"
.include "sculkweak.inc"

.set BEF_LIT, 64         ; i32 ticks the fire still burns
.set BEF_LITTOT, 68      ; i32 what the fuel gave
.set BEF_COOK, 72        ; i32
.set BEF_COOKTOT, 76     ; i32
.set BEF_XP, 80          ; f32 experience waiting, for display: _be_furnace_xp counts per recipe
.set BEF_SPEED, 84       ; f32
.set BEF_USED, 88        ; UR* recipes used since the output was last taken, or 0
.set BEH_COOLDOWN, 64    ; i32
.set BEH_TICKED, 72      ; i64
.set BES_PTR, 64         ; SG*
.set BE_KIND, 112        ; u32 BK2_*
.set BE_RAW, 120         ; {u32 length, u32 0, bytes of a compound's payload} or 0
.set BEF_OWNNAME, 2
.set BEF_LOOT, 4

.set K_OTHER, 0
.set K_BOX, 1            ; chests, barrel, dispenser, dropper
.set K_FURNACE, 2
.set K_HOPPER, 3
.set K_SHULKER, 4
.set K_SIGN, 5
.set K_BEACON, 8         ; beacon: BEN_*, its rules are work.s's
.set BEN_LEVELS, 64      ; i32
.set BEN_FIRST, 68       ; u32 effect id + 1, 0 none, and the second one
.set BEN_LASTY, 76       ; i32
.set BEN_BEAMS, 80       ; pointer, pointer: the beam as it stands and the one being looked at
.set K_CRAFTER, 6        ; BEC_* of parity.inc
.set K_BREW, 7           ; brewing stand: BEB_*, the rest of its fields is work.s's
.set BEB_TIME, 64        ; i32 ticks left, i32 brews left, i32 whole time, i32 whole fuel, f32 speed
.set BEB_ING, 84         ; u32 the item the running brew began with
.set K_CAMP, 9           ; campfires: they cook in blkgame.s
.set BECF_DONE, 64       ; i32[4] ticks cooked
.set BECF_TIME, 80       ; i32[4] ticks it takes

; UR: u32 n, u32 capacity, then n of these
.set UR_LIST, 8
.set UE_NAME, 0          ; cstr, owned: "minecraft:iron_ingot_from_smelting_raw_iron"
.set UE_COUNT, 8         ; i32
.set UE_RECIPE, 12       ; i32 index, -1 = not in this pack
.set UE_SIZE, 16

; SG: two sides of this, then the flags
.set SS_COLOR, 0         ; u8 dye id
.set SS_GLOW, 1          ; u8
.set SS_LINE, 8          ; cstr[4], owned, 0 = empty: what is drawn
.set SS_RAW, 40          ; RW*[4]: the loaded component when it is more than a plain string
.set SS_FILTERED, 72     ; RW*: the whole filtered_messages entry
.set SS_SIZE, 80
.set SG_WAXED, 160       ; u8
.set SG_OP, 161          ; u8 allow_op_features
.set SG_SIZE, 176
; RW: {u32 tag type, u32 length, bytes}

; VW: one container as hoppers and comparators see it, a double chest being one of 54 slots
.set VW_BE, 0            ; BE*[2]
.set VW_N, 16            ; slots
.set VW_KIND, 20
.set VW_BYTES, 32

.set DOWN, 0
.set UP, 1
.set RES_CONDUCTOR, 46   ; ST byte 46, bit 0 (docs/PARITY-pack.md)

.set TAG_FLOAT, 5
.set TAG_DOUBLE, 6
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set TAG_INTS, 11
.set NW_SIZE, 32
.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set NV_SIZE, 48
.set NI_SIZE, 32

; _be_unpack_fn(BE*): rolls the loot table (_be_loot) into the items and calls _be_loot_clear. Set by
; the loot module. While it is NULL such a container counts as empty.
.globl _be_unpack_fn
.zerofill __DATA,__bss,_be_unpack_fn,8,3
; _be_hold_fn(LVL*, const double box[6]) -> BE* or 0: the hold of a chest or hopper cart or a chest boat that meets the box.
; Set by vehicle.s; NULL = there are none.
.globl _be_hold_fn
.zerofill __DATA,__bss,_be_hold_fn,8,3
; _be_changed_fn(BE*): a container's contents changed: comparators and open menus. NULL = nothing.
.globl _be_changed_fn
.zerofill __DATA,__bss,_be_changed_fn,8,3
; _be_brew_fn(BE*) -> 1 when it changed: one tick of a brewing stand. _be_brew_accepts_fn(w0 slot, const SK*) -> 1 if
; the slot takes it. Set by work.s; NULL = brewing stands stand still and take nothing.
; _be_beacon_fn(BE*): one tick of a beacon
.globl _be_beacon_fn
.zerofill __DATA,__bss,_be_beacon_fn,8,3
.globl _be_brew_fn
.zerofill __DATA,__bss,_be_brew_fn,8,3
.globl _be_brew_accepts_fn
.zerofill __DATA,__bss,_be_brew_accepts_fn,8,3

.set G_RECS, 0
.set G_BLOCKS, 8
.set G_BUCKET, 16
.set G_WBUCKET, 20
.set G_SPONGE, 24
.set G_BOTTOM, 28        ; tag furnace_fuel_bottom_takeable
.set G_BOXES, 32         ; tag shulker_boxes
.set G_PASS, 36          ; tag does_not_block_hoppers
.set G_ITEMENT, 40
.set G_BOTTLE, 44
.set G_TYPES, 64         ; per block entity type id: u8 kind, slots, recipe type, 1 fast
.set G_BYTES, 64 + 4*256
.zerofill __DATA,__bss,bg,G_BYTES,4
; Properties by block state, looked up by name once: {u32 state + 1, u32 packed}
.set PC_N, 256
.zerofill __DATA,__bss,pcache,8*PC_N,4

.section __DATA,__const
.p2align 3
types:
.macro TYPE text, kind, slots, recipe=0, fast=0
    .section __TEXT,__cstring,cstring_literals
9:  .asciz "minecraft:\text"
    .section __DATA,__const
    .quad 9b
    .byte \kind, \slots, \recipe, \fast
    .long 0
.endm
    TYPE "chest", K_BOX, 27
    TYPE "trapped_chest", K_BOX, 27
    TYPE "barrel", K_BOX, 27
    TYPE "dispenser", K_BOX, 9
    TYPE "dropper", K_BOX, 9
    TYPE "furnace", K_FURNACE, 3, RT_SMELTING
    TYPE "blast_furnace", K_FURNACE, 3, RT_BLASTING, 1
    TYPE "smoker", K_FURNACE, 3, RT_SMOKING, 1
    TYPE "hopper", K_HOPPER, 5
    TYPE "shelf", K_BOX, 3
    TYPE "crafter", K_CRAFTER, 9
    TYPE "shulker_box", K_SHULKER, 27
    TYPE "brewing_stand", K_BREW, 5
    TYPE "beacon", K_BEACON, 0
    TYPE "campfire", K_CAMP, 4
    TYPE "sign", K_SIGN, 0
    TYPE "hanging_sign", K_SIGN, 0
    .quad 0
.macro NAMES label, list:vararg
\label:
.irp t, \list
    .section __TEXT,__cstring,cstring_literals
9:  .asciz "\t"
    .section __DATA,__const
    .quad 9b
.endr
.endm
; keys _be_write makes itself, by kind; everything else in BE_RAW is copied
.macro KEYS label, list:vararg
    NAMES \label, \list
    .quad 0
.endm
    KEYS k_all, "id", "x", "y", "z", "keepPacked", "components"
    KEYS k_items, "Items"
    KEYS k_loot, "LootTable", "LootTableSeed"
    KEYS k_furnace, "Items", "lit_time_remaining", "lit_total_time", "cooking_time_spent", "cooking_total_time", "speed_multiplier", "RecipesUsed"
    KEYS k_hopper, "TransferCooldown"
    KEYS k_crafter, "disabled_slots", "triggered", "crafting_ticks_remaining"
    KEYS k_beacon, "primary_effect", "secondary_effect", "Levels"
    KEYS k_brew, "Items", "BrewTime", "total_brew_time", "Fuel", "total_fuel", "speed_multiplier"
    KEYS k_sign, "front_text", "back_text", "is_waxed", "allow_op_features"
    KEYS k_camp, "CookingTimes", "CookingTotalTimes"
    KEYS k_name, "CustomName"
    NAMES dyes, "white", "orange", "magenta", "light_blue", "yellow", "lime", "pink", "gray", "light_gray", "cyan", "purple", "blue", "brown", "green", "red", "black"
    NAMES facings, "down", "up", "north", "south", "west", "east"
.text

; ================================================================ creating

; _be_init(): looks up types, items and tags. Call after _pack_open and _recipe_init.
FN _be_init
    ENTER
    ADR x19, bg
    mov x0, x19
    mov w1, #0
    mov x2, #G_BYTES
    bl _memset
    ADR x0, pcache
    mov w1, #0
    mov x2, #8*PC_N
    bl _memset
    mov w0, #SEC_RECIPES
    mov x1, #0
    bl _pack_sec
    str x0, [x19, #G_RECS]
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    str x0, [x19, #G_BLOCKS]
    ADR x20, types
1:  ldr x1, [x20]
    cbz x1, 2f
    CSTR x0, "minecraft:block_entity_type"
    bl _reg_find
    ldr w9, [x20, #8]
    add x20, x20, #16
    cmp w0, #256
    b.hs 1b
    add x10, x19, #G_TYPES
    str w9, [x10, w0, uxtw #2]
    b 1b
2:
.macro ITEMID name, at
    CSTR x0, "minecraft:\name"
    bl _item_find
    str w0, [x19, #\at]
.endm
    ITEMID bucket, G_BUCKET
    ITEMID water_bucket, G_WBUCKET
    ITEMID wet_sponge, G_SPONGE
    ITEMID glass_bottle, G_BOTTLE
.macro TAGID reg, name, at
    mov w0, #\reg
    CSTR x1, "minecraft:\name"
    bl _tag_find
    str w0, [x19, #\at]
.endm
    TAGID 1, furnace_fuel_bottom_takeable, G_BOTTOM
    TAGID 1, shulker_boxes, G_BOXES
    TAGID 0, does_not_block_hoppers, G_PASS
    CSTR x0, "minecraft:item"
    bl _ent_find
    str w0, [x19, #G_ITEMENT]
    LEAVE

; _be_new(LVL*, w1 x, w2 y, w3 z, w4 state, w5 block entity type id) -> BE*
FN _be_new
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    mov w25, #0
    cmp w24, #256
    b.hs 1f
    ADR x9, bg+G_TYPES
    ldr w25, [x9, w24, uxtw #2]
1:  ubfx w26, w25, #8, #8           ; slots
    lsl w0, w26, #5
    add w0, w0, #BE_ITEMS
    bl _rt_alloc                    ; zeroed
    stp w20, w21, [x0, #BE_POS]
    stp w22, w24, [x0, #BE_POS+8]
    str w23, [x0, #BE_STATE]
    str w26, [x0, #BE_NITEMS]
    str x19, [x0, #BE_LEVEL]
    and w9, w25, #0xff
    str w9, [x0, #BE_KIND]
    mov x20, x0
    cmp w9, #K_FURNACE
    b.ne 1f
    fmov s0, #1.0
    str s0, [x0, #BEF_SPEED]
    b 9f
1:  cmp w9, #K_BREW
    b.ne 2f
    fmov s0, #1.0
    str s0, [x0, #BEB_TIME+16]
    b 9f
2:  cmp w9, #K_HOPPER
    b.ne 3f
    mov w10, #-1
    str w10, [x0, #BEH_COOLDOWN]
    b 9f
3:  cmp w9, #K_CRAFTER
    b.ne 4f
    mov w10, #1                     ; its block was not triggered yet
    str w10, [x0, #BEC_SEEN]
    b 9f
4:  cmp w9, #K_SIGN
    b.ne 9f
    mov x0, #SG_SIZE
    bl _rt_alloc
    mov w9, #15                     ; black
    strb w9, [x0, #SS_COLOR]
    strb w9, [x0, #SS_SIZE+SS_COLOR]
    str x0, [x20, #BES_PTR]
9:  mov x0, x20
    LEAVE

; _be_create(LVL*, w1 x, w2 y, w3 z, w4 state) -> the BE a block of that state has, or NULL
FN _be_create
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp w2, w3, [sp, #32]
    str w4, [sp, #40]
    mov w0, w4
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    ADR x10, bg
    ldr x10, [x10, #G_BLOCKS]
    mov w11, #BK_SIZE
    umaddl x10, w9, w11, x10
    ldrh w5, [x10, #BK_BETYPE]
    mov x9, #0
    cbz w5, 1f
    sub w5, w5, #1
    ldp x0, x1, [sp, #16]
    ldp w2, w3, [sp, #32]
    ldr w4, [sp, #40]
    bl _be_new
    mov x9, x0
1:  mov x0, x9
    ldp x29, x30, [sp], #48
    ret

; _be_free(BE*): NULL is fine. Its items are gone: _be_spill first to drop them.
FN _be_free
    cbz x0, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl Lreset
    mov x0, x19
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    b _rt_free
1:  ret

; _be_reset(BE*): releases everything it points to and empties its slots, but not the record itself. This is
; what slot 6 of _lvl_hooks needs: level.s frees the record.
FN _be_reset
Lreset:
    ENTER
    mov x19, x0
    mov w20, #0
1:  ldr w9, [x19, #BE_NITEMS]
    cmp w20, w9
    b.hs 2f
    add x0, x19, #BE_ITEMS
    add x0, x0, x20, lsl #5
    bl _item_clear
    add w20, w20, #1
    b 1b
2:  ldr x0, [x19, #BE_NAME]
    str xzr, [x19, #BE_NAME]
    bl Lfree
    ldr x0, [x19, #BE_RAW]
    str xzr, [x19, #BE_RAW]
    bl Lfree
    ldr w9, [x19, #BE_KIND]
    cbnz w9, 25f                    ; K_OTHER: what sculk.s keeps for it
    mov x0, x19
    bl _sculk_be_free
    b 9f
25: cmp w9, #K_FURNACE
    b.ne 3f
    mov x0, x19
    bl Lused_clear
    b 9f
3:  cmp w9, #K_BEACON
    b.ne 31f
    ldr x0, [x19, #BEN_BEAMS]
    bl Lfree
    ldr x0, [x19, #BEN_BEAMS+8]
    bl Lfree
    stp xzr, xzr, [x19, #BEN_BEAMS]
    stp xzr, xzr, [x19, #BEN_LEVELS]
    b 9f
31: cmp w9, #K_SIGN
    b.ne 9f
    ldr x20, [x19, #BES_PTR]
    cbz x20, 9f
    mov x0, x20
    bl Lside_clear
    add x0, x20, #SS_SIZE
    bl Lside_clear
    str xzr, [x19, #BES_PTR]
    mov x0, x20
    bl _rt_free
9:  LEAVE

; Lfree(p or 0)
Lfree:
    cbz x0, 1f
    b _rt_free
1:  ret

; Ldup(ptr, x1 length) -> a NUL-terminated copy
Ldup:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    add x0, x1, #1
    bl _rt_alloc
    ldp x1, x2, [sp, #16]
    bl _memcpy                      ; x0 = the copy; the byte behind it is 0
    ldp x29, x30, [sp], #32
    ret

; _be_set_name(BE*, cstr or NULL): the name a block gets from its item, as plain text
FN _be_set_name
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    ldr x9, [x0, #BE_NAME]
    ldr w10, [x0, #BE_FLAGS]
    orr w10, w10, #(BEF_OWNNAME|1)
    str w10, [x0, #BE_FLAGS]
    str xzr, [x0, #BE_NAME]
    mov x0, x9
    bl Lfree
    ldr x0, [sp, #24]
    cbz x0, 1f
    bl _strlen
    mov x1, x0
    ldr x0, [sp, #24]
    bl Ldup
    ldr x9, [sp, #16]
    str x0, [x9, #BE_NAME]
1:  ldp x29, x30, [sp], #32
    ret

; Lchanged(BE*)
Lchanged:
    ldr w9, [x0, #BE_FLAGS]
    orr w9, w9, #1
    str w9, [x0, #BE_FLAGS]
    ADR x9, _be_changed_fn
    ldr x9, [x9]
    cbz x9, 1f
    br x9
1:  ret

; _be_slots(const BE*) -> w0 the slots others see: 0 for what is no container (vanilla Container). Leaf, x9
FN _be_slots
    ldr w9, [x0, #BE_KIND]
    ldr w0, [x0, #BE_NITEMS]
    cmp w9, #K_CAMP
    csel w0, wzr, w0, eq
    ret

; _be_scatter(LVL*, w1 x, w2 y, w3 z, const SK*): Containers.dropItemStack: somewhere in the block, in heaps of 10 to 30, each flying
; its own way (hw/level/removal.rs drop_item_stack). The stack is copied
FN _be_scatter
    ENTER 32
    mov x19, x0
    mov x20, x4
    ldr w21, [x20, #SK_COUNT]
    cmp w21, #0
    b.le 9f
    scvtf d8, w1
    scvtf d9, w2
    scvtf d10, w3
    fmov d11, #0.75                 ; the block less an item's width
    fmov d12, #0.125
    bl Lsdouble
    fmadd d8, d0, d11, d8
    fadd d8, d8, d12
    bl Lsdouble
    fmadd d9, d0, d11, d9
    bl Lsdouble
    fmadd d10, d0, d11, d10
    fadd d10, d10, d12
    ldr d11, Lsdev
1:  add x0, x19, #LVL_RNG
    mov w1, #21
    bl _lr_bound
    add w22, w0, #10
    cmp w22, w21
    csel w22, w22, w21, lt
    sub w21, w21, w22
    bl Lsdiff                       ; triangle(0 or 0.2, deviation)
    fmul d12, d0, d11
    bl Lsdiff
    ldr d1, Lsup
    fmadd d13, d0, d11, d1
    bl Lsdiff
    fmul d14, d0, d11
    ldp q0, q1, [x20]
    stp q0, q1, [sp]
    str w22, [sp, #SK_COUNT]
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    mov x0, x19
    mov x1, sp
    bl _ent_drop
    cbz x0, 2f
    stp d12, d13, [x0, #EN_VEL]
    str d14, [x0, #EN_VEL+16]
    str wzr, [x0, #EN_PICKUP]
2:  cbnz w21, 1b
9:  LEAVE
Lsdouble:                           ; (x19 LVL*) -> d0
    add x0, x19, #LVL_RNG
    b _lr_double
Lsdiff:                             ; (x19 LVL*) -> d0 one nextDouble less another
    str x30, [sp, #-16]!
    bl Lsdouble
    str d0, [sp, #8]
    bl Lsdouble
    ldr d1, [sp, #8]
    fsub d0, d1, d0
    ldr x30, [sp], #16
    ret
.p2align 3
Lsdev: .double 0.11485000171139836
Lsup: .double 0.2

; _be_spill(BE*): drops every item and empties it (Containers.dropContents)
FN _be_spill
    ENTER
    mov x19, x0
    bl Lunpack
    mov w20, #0
1:  ldr w9, [x19, #BE_NITEMS]
    cmp w20, w9
    b.hs 9f
    add x21, x19, #BE_ITEMS
    add x21, x21, x20, lsl #5
    mov x0, x21
    bl _item_empty
    cbnz w0, 2f
    ldr x0, [x19, #BE_LEVEL]
    ldp w1, w2, [x19, #BE_POS]
    ldr w3, [x19, #BE_POS+8]
    mov x4, x21
    bl _be_scatter
    mov x0, x21
    bl _item_clear
2:  add w20, w20, #1
    b 1b
9:  LEAVE

; Ldrop(BE*, const SK*): an item entity at the block's middle
FN _be_drop
Ldrop:
    ldp w9, w10, [x0, #BE_POS]
    ldr w11, [x0, #BE_POS+8]
    ldr x0, [x0, #BE_LEVEL]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    b _ent_drop

; ================================================================ block states

; Lprops(w0 state) -> w0: bits 0-2 facing + 1 (0 = none), 3-4 chest type (1 single, 2 left, 3 right),
; 5 enabled=false, 6 triggered. Names are compared once per state.
Lprops:
    ADR x9, pcache
    and w10, w0, #(PC_N - 1)
    add x9, x9, x10, lsl #3
    ldp w11, w12, [x9]
    add w10, w0, #1
    cmp w10, w11
    b.ne 1f
    mov w0, w12
    ret
1:  ENTER
    mov w19, w0
    mov x20, x9
    mov w21, #0
    CSTR x1, "facing"
    bl _st_get_str
    cbz x0, 3f
    mov x22, x0
    ADR x23, facings
    mov w24, #0
2:  ldr x1, [x23, w24, uxtw #3]
    mov x0, x22
    add w24, w24, #1
    bl _strcmp
    cbz w0, 21f
    cmp w24, #6
    b.lo 2b
    mov w24, #0
21: mov w21, w24
3:  mov w0, w19
    CSTR x1, "type"
    bl _st_get_str
    cbz x0, 4f
    ldrb w9, [x0]                   ; single, left, right; slabs have others
    mov w10, #0
    cmp w9, #'s'
    csinc w10, w10, wzr, ne
    cmp w9, #'l'
    mov w11, #2
    csel w10, w11, w10, eq
    cmp w9, #'r'
    mov w11, #3
    csel w10, w11, w10, eq
    orr w21, w21, w10, lsl #3
4:  mov w0, w19
    CSTR x1, "enabled"
    bl _st_get_str
    cbz x0, 5f
    ldrb w9, [x0]
    cmp w9, #'f'
    cset w9, eq
    orr w21, w21, w9, lsl #5
5:  mov w0, w19
    CSTR x1, "triggered"
    bl _st_get_str
    cbz x0, 6f
    ldrb w9, [x0]
    cmp w9, #'t'
    cset w9, eq
    orr w21, w21, w9, lsl #6
6:  add w9, w19, #1
    stp w9, w21, [x20]
    mov w0, w21
    LEAVE

; Lhere(BE*, w1 dx, w2 dy, w3 dz) -> x0 level, w1-w3 the place beside it
Lhere:
    ldp w9, w10, [x0, #BE_POS]
    ldr w11, [x0, #BE_POS+8]
    ldr x0, [x0, #BE_LEVEL]
    add w1, w1, w9
    add w2, w2, w10
    add w3, w3, w11
    ret

; _be_halves(BE*, BE *out[2]) -> 1, or 2 for a double chest, whose right half has the first 27 slots
; (ChestBlock.getConnectedDirection; machines/mod.rs view)
FN _be_halves
    ENTER
    mov x19, x0
    mov x20, x1
    str x19, [x20]
    str xzr, [x20, #8]
    ldp w9, w10, [x19, #BE_NITEMS]
    cmp w9, #27
    b.ne 8f
    ldr w9, [x19, #BE_KIND]
    cmp w9, #K_BOX
    b.ne 8f
    ldr x9, [x19, #BE_LEVEL]
    cbz x9, 8f
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, #0
    bl Lhere
    bl _lvl_get
    mov w21, w0
    bl Lprops
    mov w22, w0
    ubfx w9, w22, #3, #2
    cmp w9, #2
    b.lo 8f
    ; left: (-z, x) of the facing, right: (z, -x)
    and w10, w22, #7
    sub w10, w10, #3                ; north south west east
    cmp w10, #4
    b.hs 8f
    adr x11, Lleft
    ldrsb w1, [x11, w10, uxtw]
    add x11, x11, #4
    ldrsb w3, [x11, w10, uxtw]
    cmp w9, #3
    cneg w1, w1, eq
    cneg w3, w3, eq
    mov x0, x19
    mov w2, #0
    bl Lhere
    stp w1, w2, [x29, #160]
    str w3, [x29, #168]
    bl _lvl_get
    mov w23, w0
    bl Lprops
    eor w9, w22, #8                 ; the same facing and the other type
    cmp w0, w9
    b.ne 8f
    mov w0, w21
    bl _st_rec
    ldrh w24, [x0, #ST_BLOCK]
    mov w0, w23
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    cmp w9, w24
    b.ne 8f
    ldr x0, [x19, #BE_LEVEL]
    ldp w1, w2, [x29, #160]
    ldr w3, [x29, #168]
    bl _lvl_be
    cbz x0, 8f
    ldr w9, [x0, #BE_NITEMS]
    cmp w9, #27
    b.ne 8f
    tst w22, #8                     ; right = 3, left = 2
    csel x9, x19, x0, ne
    csel x10, x0, x19, ne
    stp x9, x10, [x20]
    mov w0, #2
    b 9f
8:  mov w0, #1
9:  LEAVE
Lleft:                              ; dx then dz of a left half's partner: north south west east
    .byte 1, -1, 0, 0,  0, 0, -1, 1

; _be_blocked(BE*) -> 1 if a chest cannot be opened: a redstone conductor above it or its other half.
; A cat sitting on it blocks it too: that is the caller's to check.
FN _be_blocked
    ENTER 16
    mov x1, sp
    bl _be_halves
    mov w19, w0
    mov w20, #0
1:  ldr x0, [sp, w20, uxtw #3]
    mov w1, #0
    mov w2, #1
    mov w3, #0
    bl Lhere
    bl _lvl_get
    bl _st_rec
    ldrb w0, [x0, #RES_CONDUCTOR]
    ands w0, w0, #1
    b.ne 9f
    add w20, w20, #1
    cmp w20, w19
    b.lo 1b
9:  LEAVE

; ================================================================ containers

; _be_loot(const BE*, i64 *seed or NULL, x2 buffer, x3 capacity) -> 1 and the loot table's name if
; its loot has not been rolled yet
FN _be_loot
    ldr w9, [x0, #BE_FLAGS]
    tbnz w9, #2, 1f
    mov w0, #0
    ret
1:  ENTER 96
    mov x19, x1
    mov x20, x2
    mov x21, x3
    bl Lrawview
    cbz x19, 2f
    mov x0, sp
    CSTR x1, "LootTableSeed"
    mov x2, #0
    bl Lint
    str x0, [x19]
2:  add x0, sp, #48
    mov x1, sp
    CSTR x2, "LootTable"
    bl _nbtr_get
    add x0, sp, #48
    mov x1, x20
    mov x2, x21
    bl _nbtr_str
    cmp x0, #0
    cset w0, ge
    LEAVE

; Lrawview(x0 BE*): the caller's [sp] NV = its loaded NBT. Clobbers x9-x11.
Lrawview:
    ldr x9, [x0, #BE_RAW]
    ldr w10, [x9], #8
    add x10, x9, x10
    stp x9, x10, [sp, #NV_PTR]
    mov w11, #TAG_COMPOUND
    stp w11, wzr, [sp, #NV_TYPE]
    stp xzr, xzr, [sp, #NV_COUNT+4]
    str xzr, [sp, #NV_KEY]
    ret

; _be_loot_clear(BE*): the loot has been put in, from now on it has items
FN _be_loot_clear
    ldr w9, [x0, #BE_FLAGS]
    and w9, w9, #~BEF_LOOT
    orr w9, w9, #1
    str w9, [x0, #BE_FLAGS]
    ret

; Lunpack(BE*)
Lunpack:
    ldr w9, [x0, #BE_FLAGS]
    tbz w9, #2, 1f
    ADR x9, _be_unpack_fn
    ldr x9, [x9]
    cbz x9, 1f
    br x9
1:  ret

; Lview(BE*, VW *out)
Lview:
    ENTER
    mov x19, x0
    mov x20, x1
    bl _be_halves
    ldr w9, [x19, #BE_NITEMS]
    mul w9, w9, w0
    ldr w10, [x19, #BE_KIND]
    stp w9, w10, [x20, #VW_N]
    ldr x0, [x20, #VW_BE]
    bl Lunpack
    ldr x0, [x20, #VW_BE+8]
    cbz x0, 1f
    bl Lunpack
1:  LEAVE

; Lslot(const VW*, w1 slot) -> x0 SK*, x1 its BE*. Clobbers x9.
Lslot:
    ldr x9, [x0, #VW_BE]
    cmp w1, #27
    b.lo 1f
    ldr x9, [x0, #VW_BE+8]
    sub w1, w1, #27
1:  ubfiz x1, x1, #5, #32
    add x0, x9, x1
    add x0, x0, #BE_ITEMS
    mov x1, x9
    ret

; Lchanged_view(const VW*)
Lchanged_view:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldr x0, [x0, #VW_BE]
    bl Lchanged
    ldr x0, [sp, #16]
    ldr x0, [x0, #VW_BE+8]
    cbz x0, 1f
    bl Lchanged
1:  ldp x29, x30, [sp], #32
    ret

; _be_signal(BE*) -> 0..15 for a comparator (AbstractContainerMenu.getRedstoneSignalFromContainer),
; both halves of a double chest together
FN _be_signal
    ENTER VW_BYTES
    ldr w9, [x0, #BE_NITEMS]
    cbz w9, 8f
    ldr w10, [x0, #BE_KIND]
    cmp w10, #K_CAMP
    b.eq 8f
    cmp w10, #K_CRAFTER
    b.eq 7f
    mov x1, sp
    bl Lview
    movi d8, #0
    mov w19, #0
1:  mov x0, sp
    mov w1, w19
    bl Lslot
    mov x20, x0
    bl _item_empty
    cbnz w0, 2f
    mov x0, x20
    bl _item_max
    scvtf s1, w0
    ldr s0, [x20, #SK_COUNT]
    scvtf s0, s0
    fdiv s0, s0, s1
    fadd s8, s8, s0
2:  add w19, w19, #1
    ldr w9, [sp, #VW_N]
    cmp w19, w9
    b.lo 1b
    scvtf s0, w9
    fdiv s0, s8, s0
    fmov s1, #1.0
    fminnm s1, s0, s1
    fmov s2, #14.0
    fmul s1, s1, s2
    fcvtms w0, s1
    fcmp s0, #0.0
    cinc w0, w0, gt
    b 9f
7:  add x10, x0, #BE_ITEMS          ; a crafter: slots that are filled or switched off (Crafter::redstone_signal)
    ldr w11, [x0, #BEC_OFF]
    mov w0, #0
    mov w12, #9
71: ldp w13, w14, [x10], #SK_SIZE
    cmp w14, #0
    ccmp w13, #0, #4, gt
    cset w13, ne
    orr w13, w13, w11
    and w13, w13, #1
    lsr w11, w11, #1
    add w0, w0, w13
    subs w12, w12, #1
    b.ne 71b
    b 9f
8:  mov w0, #0
9:  LEAVE

; _be_face_slots(const BE*, w1 face or -1, u8 out[54]) -> slots automation reaches through that face,
; in its order (WorldlyContainer.getSlotsForFace). Faces: down up north south west east.
FN _be_face_slots
    ldr w9, [x0, #BE_NITEMS]
    ldr w10, [x0, #BE_KIND]
Lfaces:                             ; w9 slots, w10 kind
    cmp w10, #K_BREW
    b.eq 5f
    cmp w10, #K_FURNACE
    b.ne 2f
    tbnz w1, #31, 2f
    cmp w1, #UP
    b.eq 1f
    b.hi 11f
    mov w9, #0x0102                 ; bottom: output, then fuel
    strh w9, [x2]
    mov w0, #2
    ret
11: mov w9, #1
    strb w9, [x2]
    mov w0, #1
    ret
1:  strb wzr, [x2]
    mov w0, #1
    ret
2:  mov w0, w9
    mov w10, #0
3:  cmp w10, w9
    b.hs 4f
    strb w10, [x2, w10, uxtw]
    add w10, w10, #1
    b 3b
4:  ret
5:  tbnz w1, #31, 2b                ; brewing stand: what is brewed in from above, all but fuel below, bottles and
    cmp w1, #UP                     ; fuel at the sides
    b.eq 6f
    MOV32 w9, 0x03020100
    MOV32 w10, 0x04020100
    csel w9, w9, w10, lo
    str w9, [x2]
    mov w0, #4
    ret
6:  mov w9, #3
    strb w9, [x2]
    mov w0, #1
    ret

; _be_accepts(BE*, w1 slot, const SK*) -> 1 if automation may put it there (Container.canPlaceItem and
; canPlaceItemThroughFace)
FN _be_accepts
    ldr w9, [x0, #BE_KIND]
    cmp w9, #K_SHULKER
    b.eq 5f
    cmp w9, #K_CRAFTER
    b.eq Lcrafter_takes
    cmp w9, #K_BREW
    b.eq 6f
    cmp w9, #K_FURNACE
    b.ne 1f
    cbz w1, 1f
    cmp w1, #2
    b.eq 2f
    ; fuel; or a bucket, but not onto a bucket
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x2, [sp, #16]
    mov x0, x2
    bl _item_fuel
    cbnz w0, 3f
    ldp x9, x10, [sp, #16]
    ADR x11, bg
    ldr w11, [x11, #G_BUCKET]
    ldr w12, [x10, #SK_ITEM]
    ldr w13, [x9, #BE_ITEMS+SK_SIZE+SK_ITEM]
    cmp w12, w11
    ccmp w13, w11, #4, eq
    ccmp w12, w11, #0, ne
    cset w0, eq
    b 4f
3:  mov w0, #1
4:  ldp x29, x30, [sp], #32
    ret
1:  mov w0, #1
    ret
2:  mov w0, #0
    ret
5:  stp x29, x30, [sp, #-16]!       ; shulker boxes do not go into shulker boxes
    mov x29, sp
    ldr w1, [x2, #SK_ITEM]
    ADR x9, bg
    ldr w0, [x9, #G_BOXES]
    bl _tag_has
    eor w0, w0, #1
    ldp x29, x30, [sp], #16
    ret
6:  cmp w1, #3                      ; a bottle only where none is
    b.hs 7f
    add x9, x0, w1, uxtw #4
    add x9, x9, w1, uxtw #4
    ldp w10, w11, [x9, #BE_ITEMS]
    cmp w11, #0
    ccmp w10, #0, #4, gt
    b.ne 2b
7:  ADR x9, _be_brew_accepts_fn
    ldr x9, [x9]
    cbz x9, 2b
    mov w0, w1
    mov x1, x2
    br x9

; Lcrafter_takes(BE*, w1 slot, const SK*): Crafter::can_place. Only while no later slot is empty or has fewer of
; the same, so the grid fills evenly
Lcrafter_takes:
    ENTER
    mov x19, x0
    cmp w1, #9
    b.hs 8f
    ldr w20, [x19, #BEC_OFF]
    lsr w20, w20, w1                ; bit 0 is this slot
    tbnz w20, #0, 8f
    mov w21, #8
    sub w21, w21, w1                ; slots after it
    add x22, x19, #BE_ITEMS
    ubfiz x9, x1, #5, #32
    add x22, x22, x9
    mov x23, x2
    mov x0, x22
    bl _item_empty
    cbnz w0, 7f
    mov x0, x23
    bl _item_max
    ldr w24, [x22, #SK_COUNT]
    cmp w24, w0
    b.ge 8f
    mov x25, x22
1:  cbz w21, 7f
    sub w21, w21, #1
    lsr w20, w20, #1
    add x25, x25, #SK_SIZE
    tbnz w20, #0, 1b
    mov x0, x25
    bl _item_empty
    cbnz w0, 8f
    ldr w9, [x25, #SK_COUNT]
    cmp w9, w24
    b.ge 1b
    mov x0, x25
    mov x1, x22
    bl _item_same
    cbz w0, 1b
8:  mov w0, #0
    b 9f
7:  mov w0, #1
9:  LEAVE

; Lput(const VW *to, SK *stack, w2 slot, x3 BE *source hopper or 0) -> 1 if something went in. What is
; left stays in the stack (HopperBlockEntity.tryMoveInItem)
Lput:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov x22, x3
    mov w1, w2
    bl Lslot
    mov x23, x0
    mov x24, x1
    mov w9, #27
    cmp w21, w9
    csel w9, wzr, w9, lo
    sub w1, w21, w9
    mov x0, x24
    mov x2, x20
    bl _be_accepts
    cbz w0, 9f
    ; was the whole hopper empty?
    mov w25, #0
    ldr w9, [x19, #VW_KIND]
    cmp w9, #K_HOPPER
    b.ne 1f
    mov x0, x24
    bl Lempty
    mov w25, w0
1:  mov x0, x20
    bl _item_max
    mov w26, w0
    mov x0, x23
    bl _item_empty
    cbz w0, 2f
    ; an empty slot takes the stack, cut to its limit
    mov x0, x23
    mov x1, x20
    bl _item_move
    ldr w9, [x23, #SK_COUNT]
    cmp w9, w26
    csel w9, w9, w26, lt
    str w9, [x23, #SK_COUNT]
    ldr w9, [x19, #VW_KIND]
    cmp w9, #K_FURNACE
    b.ne 3f
    cbnz w21, 3f
    mov x0, x24
    mov x1, #0
    bl _be_input_changed
    b 3f
2:  mov x0, x23
    mov x1, x20
    mov w2, w26
    bl _item_merge
    cmp w0, #0
    b.le 8f
3:  mov x0, x24
    bl Lchanged
    cbz w25, 5f
    ldr w9, [x24, #BEH_COOLDOWN]
    cmp w9, #8
    b.gt 5f
    mov w9, #8
    cbz x22, 4f
    ldr x10, [x24, #BEH_TICKED]
    ldr x11, [x22, #BEH_TICKED]
    cmp x10, x11
    cset w10, ge
    sub w9, w9, w10
4:  str w9, [x24, #BEH_COOLDOWN]
5:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; Lempty(const BE*) -> 1 if all its slots are empty
Lempty:
    ldr w9, [x0, #BE_NITEMS]
    add x10, x0, #BE_ITEMS
    mov w0, #1
1:  cbz w9, 2f
    sub w9, w9, #1
    ldp w11, w12, [x10], #SK_SIZE
    cmp w12, #0
    ccmp w11, #0, #4, gt
    b.eq 1b
    mov w0, #0
2:  ret

; Ladd(const VW *to, SK *stack, w2 face or -1, x3 BE *source hopper or 0): what is left stays in the
; stack (HopperBlockEntity.addItem)
Ladd:
    ENTER 64
    mov x19, x0
    mov x20, x1
    mov x22, x3
    mov w1, w2
    mov x2, sp
    ldp w9, w10, [x19, #VW_N]
    bl Lfaces
    mov w23, w0
    mov w24, #0
1:  cmp w24, w23
    b.hs 9f
    mov x0, x20
    bl _item_empty
    cbnz w0, 9f
    mov x0, x19
    mov x1, x20
    ldrb w2, [sp, w24, uxtw]
    mov x3, x22
    bl Lput
    add w24, w24, #1
    b 1b
9:  LEAVE

; _be_insert(BE*, SK *stack, w2 face or -1) -> 1 if all of it went in; the rest stays in the stack.
; For droppers, and anything else that puts items into a container.
FN _be_insert
    ENTER VW_BYTES
    mov x19, x1
    mov w20, w2
    ldr w9, [x0, #BE_NITEMS]
    cbz w9, 8f
    ldr w10, [x0, #BE_KIND]
    cmp w10, #K_CAMP
    b.eq 8f
    mov x1, sp
    bl Lview
    mov x0, sp
    mov x1, x19
    mov w2, w20
    mov x3, #0
    bl Ladd
    mov x0, x19
    bl _item_empty
    b 9f
8:  mov w0, #0
9:  LEAVE

; ================================================================ hoppers

; Lgiveback(SK *slot, SK *one): undoes taking one item
Lgiveback:
    ldr w9, [x0, #SK_COUNT]
    cbz w9, 1f
    add w9, w9, #1
    str w9, [x0, #SK_COUNT]
    mov x0, x1
    b _item_clear
1:  b _item_move

; Lhold(x0 LVL*, d0, d1, d2 the low corner of a block-sized box) -> x0 as _be_hold_fn
Lhold:
    ADR x9, _be_hold_fn
    ldr x9, [x9]
    cbz x9, 1f
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    fmov d6, #1.0
    fadd d3, d0, d6
    fadd d4, d1, d6
    fadd d5, d2, d6
    stp d0, d1, [sp, #16]
    stp d2, d3, [sp, #32]
    stp d4, d5, [sp, #48]
    add x1, sp, #16
    blr x9
    ldp x29, x30, [sp], #64
    ret
1:  mov x0, #0
    ret

; Leject(x19 hopper BE*) -> 1 if an item went into the container in front, a block or a cart or boat (ejectItems)
Leject:
    ENTER 128                       ; VW, SK at 32, slots at 64
    ldr w0, [x19, #BE_STATE]
    bl Lprops
    ands w9, w0, #7
    b.eq 8f
    sub w20, w9, #1
    adr x10, Lsteps
    add x10, x10, w20, uxtw #2
    ldrsb w1, [x10]
    ldrsb w2, [x10, #1]
    ldrsb w3, [x10, #2]
    mov x0, x19
    bl Lhere
    mov x22, x0
    scvtf d8, w1
    scvtf d9, w2
    scvtf d10, w3
    bl _lvl_be
    cbz x0, 11f
    ldr w9, [x0, #BE_KIND]
    cmp w9, #K_CAMP
    b.eq 11f
    ldr w9, [x0, #BE_NITEMS]
    cbnz w9, 12f
11: mov x0, x22
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl Lhold
    cbz x0, 8f
12: eor w20, w20, #1                ; the target's face
    mov x1, sp
    bl Lview
    ; full through that face?
    ldp w9, w10, [sp, #VW_N]
    mov w1, w20
    add x2, sp, #64
    bl Lfaces
    mov w21, w0
    mov w22, #0
1:  cmp w22, w21
    b.hs 8f
    add x9, sp, #64
    ldrb w1, [x9, w22, uxtw]
    mov x0, sp
    bl Lslot
    mov x23, x0
    bl _item_empty
    cbnz w0, 2f
    mov x0, x23
    bl _item_max
    ldr w9, [x23, #SK_COUNT]
    cmp w9, w0
    b.lt 2f
    add w22, w22, #1
    b 1b
2:  stp xzr, xzr, [sp, #32]
    stp xzr, xzr, [sp, #48]
    mov w22, #0
3:  add x23, x19, #BE_ITEMS
    add x23, x23, x22, lsl #5
    mov x0, x23
    bl _item_empty
    cbnz w0, 4f
    add x0, sp, #32
    mov x1, x23
    mov w2, #1
    bl _item_split
    mov x0, sp
    add x1, sp, #32
    mov w2, w20
    mov x3, x19
    bl Ladd
    add x0, sp, #32
    bl _item_empty
    cbnz w0, 7f
    mov x0, x23
    add x1, sp, #32
    bl Lgiveback
4:  add w22, w22, #1
    cmp w22, #5
    b.lo 3b
    b 8f
7:  mov x0, sp
    bl Lchanged_view
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE
Lsteps:                             ; down up north south west east
    .byte 0, -1, 0, 0,  0, 1, 0, 0,  0, 0, -1, 0,  0, 0, 1, 0,  -1, 0, 0, 0,  1, 0, 0, 0

; Lstacked(x19 hopper BE*) -> 1 if every slot holds exactly a full stack
Lstacked:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x20, x21, [sp, #16]
    add x20, x19, #BE_ITEMS
    mov w21, #5
1:  mov x0, x20
    bl _item_empty
    cbnz w0, 8f
    mov x0, x20
    bl _item_max
    ldr w9, [x20, #SK_COUNT]
    cmp w9, w0
    b.ne 8f
    add x20, x20, #SK_SIZE
    subs w21, w21, #1
    b.ne 1b
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  ldp x20, x21, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _be_cart_suck(BE *hold, const double over[6], const double own[6]) -> 1 if the hopper cart got something: from the
; container at BE_POS + 1, else an item in the box over it, else one that touches it (hopper_cart_suck)
FN _be_cart_suck
    ENTER
    mov x19, x0
    bl Lsuck_box
    LEAVE

; Lsuck(x19 hopper BE*) -> 1 if an item came in from the container above, or an item entity was taken
; whole (suckInItems)
Lsuck:
    mov x1, #0
    mov x2, #0
; Lsuck_box(x19, x1, x2 as _be_cart_suck, or 0 for the block)
Lsuck_box:
    ENTER 688                       ; VW above, VW hopper 32, SK 64, box 96, slots 144, EN*[60] 208
    mov x26, x1
    mov x27, x2
    mov w28, #0                     ; 1 = out of a cart or boat
    cbz x26, 11f
    ldp q0, q1, [x26]
    ldr q2, [x26, #32]
    stp q0, q1, [sp, #96]
    str q2, [sp, #128]
    b 12f
11: add x0, sp, #96
    bl Lsuckbox
12: add x1, sp, #32
    mov x0, x19
    bl Lview
    mov x0, x19
    mov w1, #0
    mov w2, #1
    mov w3, #0
    bl Lhere
    bl _lvl_be
    cbz x0, 13f
    ldr w9, [x0, #BE_KIND]
    cmp w9, #K_CAMP
    b.eq 13f
    ldr w9, [x0, #BE_NITEMS]
    cbnz w9, 14f
13: ldr x0, [x19, #BE_LEVEL]
    ldr d0, [sp, #96]
    ldp d2, d3, [sp, #112]
    ldr d1, [sp, #128]              ; the upper end of the box is the block's top
    fmov d3, #1.0
    fsub d1, d1, d3
    bl Lhold
    cbz x0, 5f
    mov w28, #1
14: mov x20, x0
    mov x1, sp
    bl Lview
    ldp w9, w10, [sp, #VW_N]
    mov w1, #DOWN
    add x2, sp, #144
    bl Lfaces
    mov w21, w0
    mov w22, #0
    stp xzr, xzr, [sp, #64]
    stp xzr, xzr, [sp, #80]
    ldr w9, [sp, #VW_KIND]
    cmp w9, #K_HOPPER
    ccmp w28, #0, #0, eq
    csel x24, x20, xzr, eq
1:  cmp w22, w21
    b.hs 8f
    add x9, sp, #144
    ldrb w25, [x9, w22, uxtw]
    add w22, w22, #1
    mov x0, sp
    mov w1, w25
    bl Lslot
    mov x23, x0
    bl _item_empty
    cbnz w0, 1b
    ldr w9, [sp, #VW_KIND]
    cmp w9, #K_BREW                 ; what is being brewed in stays, but for the bottle it left
    ccmp w25, #3, #0, eq
    b.ne 21f
    ADR x9, bg
    ldr w9, [x9, #G_BOTTLE]
    ldr w10, [x23, #SK_ITEM]
    cmp w9, w10
    b.ne 1b
    b 2f
21: cmp w9, #K_FURNACE              ; from a furnace's fuel only the buckets
    ccmp w25, #1, #0, eq
    b.ne 2f
    ADR x9, bg
    ldr w0, [x9, #G_BOTTOM]
    ldr w1, [x23, #SK_ITEM]
    bl _tag_has
    cbz w0, 1b
2:  add x0, sp, #64
    mov x1, x23
    mov w2, #1
    bl _item_split
    add x0, sp, #32
    add x1, sp, #64
    mov w2, #-1
    mov x3, x24
    bl Ladd
    add x0, sp, #64
    bl _item_empty
    cbnz w0, 3f
    mov x0, x23
    add x1, sp, #64
    bl Lgiveback
    b 1b
3:  mov x0, sp
    bl Lchanged_view
    mov w0, #1
    b 9f
5:  ; no container: a full block above keeps items out
    cbnz x26, 6f                    ; not of a cart
    mov x0, x19
    mov w1, #0
    mov w2, #1
    mov w3, #0
    bl Lhere
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tst w9, #SF_FULLCOLL
    b.eq 6f
    ldrh w1, [x0, #ST_BLOCK]
    ADR x9, bg
    ldr w0, [x9, #G_PASS]
    bl _tag_has
    cbz w0, 8f
6:  ldr x0, [x19, #BE_LEVEL]
    add x1, sp, #96
    add x2, sp, #208
    mov w3, #60
    bl _ent_in_box
    mov w21, w0
    add x22, sp, #208
7:  cbz w21, 8f
    sub w21, w21, #1
    ldr x20, [x22], #8
    ldr w9, [x20, #EN_TYPE]
    ADR x10, bg
    ldr w10, [x10, #G_ITEMENT]
    cmp w9, w10
    b.ne 7b
    mov x1, x20
    add x0, sp, #32
    bl Lpickup
    cbz w0, 7b
    b 9f
8:  mov w0, #0
    cbz x27, 9f
    ldp q0, q1, [x27]
    ldr q2, [x27, #32]
    stp q0, q1, [sp, #96]
    str q2, [sp, #128]
    mov x27, #0
    b 6b
9:  LEAVE

; Lpickup(const VW *hopper, EN *item) -> 1 if all of it went in, and then the entity is gone
Lpickup:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    add x1, x1, #EN_STACK
    mov w2, #-1
    mov x3, #0
    bl Ladd
    ldr x0, [sp, #16]
    add x0, x0, #EN_STACK
    bl _item_empty
    cbz w0, 1f
    ldr x0, [sp, #16]
    bl _ent_remove
    mov w0, #1
1:  ldp x29, x30, [sp], #32
    ret

; Lsuckbox(double box[6], x19 hopper): Hopper.SUCK_AABB: the bowl and the block above
Lsuckbox:
    ldp w9, w10, [x19, #BE_POS]
    ldr w11, [x19, #BE_POS+8]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d3, #1.0
    fmov d4, #0.6875
    fmov d5, #2.0
    fadd d4, d1, d4
    stp d0, d4, [x0]
    fadd d0, d0, d3
    fadd d5, d1, d5
    stp d2, d0, [x0, #16]
    fadd d2, d2, d3
    stp d5, d2, [x0, #32]
    ret

; Lready(x19 hopper) -> 1 if it may move now: not cooling down and not switched off
Lready:
    ldr w9, [x19, #BEH_COOLDOWN]
    cmp w9, #0
    b.gt 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w0, [x19, #BE_STATE]
    bl Lprops
    ubfx w0, w0, #5, #1
    eor w0, w0, #1
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #0
    ret

; Lmoved(x19 hopper, w20 changed) -> w20
Lmoved:
    cbz w20, 1f
    mov w9, #8
    str w9, [x19, #BEH_COOLDOWN]
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    bl Lchanged
    ldp x29, x30, [sp], #16
1:  mov w0, w20
    ret

; _be_hopper_tick(BE*) -> 1 if it moved something (HopperBlockEntity.pushItemsTick)
FN _be_hopper_tick
    ENTER
    mov x19, x0
    ldr x9, [x19, #BE_LEVEL]
    ldr x9, [x9, #LVL_TIME]
    str x9, [x19, #BEH_TICKED]
    ldr w9, [x19, #BEH_COOLDOWN]
    sub w9, w9, #1
    str w9, [x19, #BEH_COOLDOWN]
    mov w20, #0
    cmp w9, #0
    b.gt 9f
    str wzr, [x19, #BEH_COOLDOWN]
    bl Lready
    cbz w0, 9f
    mov x0, x19
    bl Lunpack
    mov x0, x19
    bl Lempty
    cbnz w0, 1f
    bl Leject
    mov w20, w0
1:  bl Lstacked
    cbnz w0, 2f
    bl Lsuck
    orr w20, w20, w0
2:  bl Lmoved
9:  mov w0, w20
    LEAVE

; _be_hopper_item(BE *hopper, EN *item) -> 1 if it took the item whole. For every item entity that moved
; or ticked inside a hopper's block or the one above, before the hopper ticks
; (HopperBlockEntity.entityInside).
FN _be_hopper_item
    ENTER 80
    mov x19, x0
    mov x21, x1
    mov w20, #0
    mov w22, #0
    bl Lready
    cbz w0, 9f
    ; its box must meet the suck box
    add x0, sp, #32
    bl Lsuckbox
    ldp d0, d1, [x21, #EN_POS]
    ldr d2, [x21, #EN_POS+16]
    ldp s3, s4, [x21, #EN_WIDTH]
    fcvt d3, s3
    fcvt d4, s4
    fmov d5, #0.5
    fmul d3, d3, d5
    ldp d16, d17, [sp, #32]
    ldp d18, d19, [sp, #48]
    ldp d20, d21, [sp, #64]
    fsub d6, d0, d3
    fcmp d6, d19
    b.ge 9f
    fadd d6, d0, d3
    fcmp d6, d16
    b.le 9f
    fcmp d1, d20
    b.ge 9f
    fadd d6, d1, d4
    fcmp d6, d17
    b.le 9f
    fsub d6, d2, d3
    fcmp d6, d21
    b.ge 9f
    fadd d6, d2, d3
    fcmp d6, d18
    b.le 9f
    mov x1, sp
    mov x0, x19
    bl Lview
    mov x0, x19
    bl Lempty
    cbnz w0, 1f
    bl Leject
    mov w20, w0
1:  bl Lstacked
    cbnz w0, 2f
    mov x0, sp
    mov x1, x21
    bl Lpickup
    mov w22, w0
    orr w20, w20, w0
2:  bl Lmoved
9:  mov w0, w22
    LEAVE

; ================================================================ furnaces

; Ltotal(w0 recipe ticks, s0 speed) -> w0 cooking ticks. Clobbers s1.
Ltotal:
    fcmp s0, #0.0
    b.gt 1f
    ret
1:  ucvtf s1, w0
    fdiv s1, s1, s0
    frintp s1, s1
    fcvtzs w0, s1
    ret

; Ltype(const BE*) -> w9 {u8 kind, slots, recipe type, fast}. Clobbers x10.
Ltype:
    ldr w9, [x0, #BE_TYPE]
    ADR x10, bg+G_TYPES
    ldr w9, [x10, w9, uxtw #2]
    ret

; Lcook(x19 BE*) -> x0 RC* its input cooks with, or 0; w1 its index
Lcook:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    bl Ltype
    ubfx w0, w9, #16, #8
    add x1, x19, #BE_ITEMS
    bl _recipe_cook
    mov w1, w0
    mov x0, #0
    tbnz w1, #31, 1f
    ADR x9, bg
    ldr x9, [x9, #G_RECS]
    mov w10, #RC_SIZE
    umaddl x0, w1, w10, x9
1:  ldp x29, x30, [sp], #16
    ret

; _be_input_changed(BE*, const SK *before or NULL): the input slot was written. A different item starts
; cooking from the beginning; an unchanged one goes on (AbstractFurnaceBlockEntity.setItem). Call it
; after every write to slot 0 that is not a plain change of the count.
FN _be_input_changed
    ENTER
    mov x19, x0
    mov x20, x1
    ; the slot holds at most a stack
    add x0, x19, #BE_ITEMS
    bl _item_tidy
    add x0, x19, #BE_ITEMS
    bl _item_max
    ldr w9, [x19, #BE_ITEMS+SK_COUNT]
    cmp w9, w0
    csel w9, w9, w0, lt
    str w9, [x19, #BE_ITEMS+SK_COUNT]
    cbz x20, 1f
    mov x0, x20
    bl _item_empty
    cbnz w0, 1f
    mov x0, x20
    add x1, x19, #BE_ITEMS
    bl _item_same
    cbnz w0, 9f
1:  bl Lcook
    mov w9, #200
    cbz x0, 2f
    ldr w0, [x0, #RC_TIME]
    ldr s0, [x19, #BEF_SPEED]
    bl Ltotal
    mov w9, w0
2:  stp wzr, w9, [x19, #BEF_COOK]
9:  LEAVE

; _be_set_item(BE*, w1 slot, SK *stack): the stack moves into the slot, whatever it held is gone
FN _be_set_item
    ENTER 32
    mov x19, x0
    mov x20, x2
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    ldr w9, [x19, #BE_NITEMS]
    cmp w1, w9
    b.hs 9f
    add x21, x19, #BE_ITEMS
    ubfiz x9, x1, #5, #32
    add x21, x21, x9
    mov w22, w1
    mov x0, sp
    mov x1, x21
    bl _item_move
    mov x0, x21
    mov x1, x20
    bl _item_move
    ldr w9, [x19, #BE_KIND]
    cmp w9, #K_CRAFTER
    b.ne 2f
    mov w10, #1                     ; CrafterBlockEntity.setItem switches the slot on
    lsl w10, w10, w22
    ldr w9, [x19, #BEC_OFF]
    bic w9, w9, w10
    str w9, [x19, #BEC_OFF]
    b 1f
2:  cmp w9, #K_FURNACE
    b.ne 1f
    cbnz w22, 1f
    mov x0, x19
    mov x1, sp
    bl _be_input_changed
1:  mov x0, sp
    bl _item_clear
    mov x0, x19
    bl Lchanged
9:  LEAVE

; _be_furnace_tick(BE*, SK *drop) -> 1 lit now, 0 out now, -1 no change. drop must be empty; it gets what
; is left of a fuel whose stack is not used up yet. AbstractFurnaceBlockEntity.serverTick
FN _be_furnace_tick
    ENTER 32
    mov x19, x0
    mov x20, x1
    ldr w9, [x19, #BEF_LIT]
    cmp w9, #0
    cset w21, gt                    ; was lit
    sub w10, w9, #1
    csel w9, w10, w9, gt
    str w9, [x19, #BEF_LIT]
    cmp w9, #0
    cset w22, gt                    ; is lit
    add x0, x19, #BE_ITEMS
    bl _item_empty
    eor w23, w0, #1                 ; input
    add x0, x19, #BE_ITEMS+SK_SIZE
    bl _item_empty
    eor w24, w0, #1                 ; fuel
    and w9, w23, w24
    orr w9, w9, w22
    cbz w9, 7f
    cbz w23, 6f
    bl Lcook
    cbz x0, 8f                      ; an input that does not cook leaves the progress alone
    mov x25, x0
    mov w26, w1
    mov x0, x25
    bl Lroom
    cbz w0, 6f
    cbnz w22, 3f
    ; light the next fuel
    mov w27, #0
    fmov s8, #1.0
    cbz w24, 1f
    add x0, x19, #BE_ITEMS+SK_SIZE
    bl _item_fuel
    mov w27, w0
    mov x0, x19
    bl Ltype
    lsr w9, w9, #24                 ; blast furnace and smoker: half the time, twice as fast
    lsr w27, w27, w9
    cbz w9, 1f
    fmov s8, #2.0
1:  stp w27, w27, [x19, #BEF_LIT]
    str s8, [x19, #BEF_SPEED]
    ldp w9, w10, [x19, #BEF_COOK]
    cmp w10, #0
    b.le 2f
    cmp w9, w10
    b.ge 2f
    scvtf s0, w9                    ; the progress keeps its share of the new total
    scvtf s1, w10
    fdiv s9, s0, s1
    ldr w0, [x25, #RC_TIME]
    fmov s0, s8
    bl Ltotal
    scvtf s0, w0
    fmul s0, s9, s0
    frintp s0, s0
    fcvtzs w9, s0
    stp w9, w0, [x19, #BEF_COOK]
2:  cmp w27, #0
    b.le 3f
    mov w22, #1
    ; one fuel is used; what it leaves takes its place, or drops while more fuel is there
    ldr w0, [x19, #BE_ITEMS+SK_SIZE+SK_ITEM]
    bl _item_rec
    ldrh w28, [x0, #IT_REMAINDER]
    ldr w9, [x19, #BE_ITEMS+SK_SIZE+SK_COUNT]
    subs w9, w9, #1
    str w9, [x19, #BE_ITEMS+SK_SIZE+SK_COUNT]
    add x0, x19, #BE_ITEMS+SK_SIZE
    csel x0, x0, x20, eq
    b.eq 21f
    cbz w28, 3f
21: mov w1, w28
    mov w2, #1
    bl _item_set
3:  cbz w22, 6f
    ldp w9, w10, [x19, #BEF_COOK]
    add w9, w9, #1
    str w9, [x19, #BEF_COOK]
    cmp w9, w10
    b.lt 8f
    ldr w0, [x25, #RC_TIME]
    ldr s0, [x19, #BEF_SPEED]
    bl Ltotal
    stp wzr, w0, [x19, #BEF_COOK]
    mov x0, x25
    mov w1, w26
    bl Lburn
    b 8f
6:  str wzr, [x19, #BEF_COOK]
    b 8f
7:  ldp w9, w10, [x19, #BEF_COOK]   ; cooling down: two back per tick
    cmp w9, #0
    b.le 8f
    subs w9, w9, #2
    csel w9, w9, wzr, gt
    cmp w9, w10
    csel w9, w9, w10, lt
    str w9, [x19, #BEF_COOK]
8:  cmp w21, w22
    csinv w0, w22, wzr, ne
    LEAVE

; Lresult(const RC*, SK *out): the recipe's result as a plain stack
Lresult:
    ldp w9, w10, [x0, #RC_RESULT]
    stp w9, w10, [x1]
    str xzr, [x1, #SK_DAMAGE]
    stp xzr, xzr, [x1, #16]
    ret

; Lroom(const RC*, x19 BE*) -> 1 if the output slot can take the result
Lroom:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    str x20, [sp, #16]
    add x1, sp, #32
    bl Lresult
    add x20, x19, #BE_ITEMS+2*SK_SIZE
    mov x0, x20
    bl _item_empty
    cbnz w0, 1f
    mov x0, x20
    add x1, sp, #32
    bl _item_same
    cbz w0, 1f
    add x0, sp, #32
    bl _item_max
    ldr w9, [x20, #SK_COUNT]
    ldr w10, [sp, #32+SK_COUNT]
    add w9, w9, w10
    cmp w9, w0
    cset w0, le
1:  ldr x20, [sp, #16]
    ldp x29, x30, [sp], #64
    ret

; Lburn(const RC*, w1 recipe, x19 BE*): makes the result and uses up one input
Lburn:
    ENTER 32
    mov x20, x0
    mov w21, w1
    add x22, x19, #BE_ITEMS+2*SK_SIZE
    mov x0, x22
    bl _item_empty
    cbz w0, 1f
    mov x0, x22
    ldp w1, w2, [x20, #RC_RESULT]
    bl _item_set
    b 2f
1:  ldr w9, [x22, #SK_COUNT]
    ldr w10, [x20, #RC_COUNT]
    add w9, w9, w10
    str w9, [x22, #SK_COUNT]
2:  ldr s0, [x19, #BEF_XP]
    ldr s1, [x20, #RC_XP]
    fadd s0, s0, s1
    str s0, [x19, #BEF_XP]
    ldr w0, [x20, #RC_NAME]
    bl _pack_str
    mov x1, x0
    mov x0, x19
    mov w2, #1
    mov w3, w21
    bl Lused_add
    ; drying a sponge fills the bucket in the fuel slot
    ADR x9, bg
    ldp w10, w11, [x9, #G_BUCKET]
    ldr w12, [x9, #G_SPONGE]
    ldr w13, [x19, #BE_ITEMS+SK_ITEM]
    ldr w14, [x19, #BE_ITEMS+SK_SIZE+SK_ITEM]
    cmp w13, w12
    ccmp w14, w10, #0, eq
    b.ne 3f
    add x0, x19, #BE_ITEMS+SK_SIZE
    mov w1, w11
    mov w2, #1
    bl _item_set
3:  ldr w9, [x19, #BE_ITEMS+SK_COUNT]
    sub w9, w9, #1
    str w9, [x19, #BE_ITEMS+SK_COUNT]
    add x0, x19, #BE_ITEMS
    bl _item_tidy
    LEAVE

; Lused_add(BE*, cstr name, w2 count, w3 recipe): counts a recipe. A new one goes to the end.
Lused_add:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    ldr x23, [x19, #BEF_USED]
    cbz x23, 3f
    ldr w24, [x23]
    add x25, x23, #UR_LIST
1:  cbz w24, 2f
    sub w24, w24, #1
    ldr x0, [x25, #UE_NAME]
    mov x1, x20
    bl _strcmp
    cbz w0, 6f
    add x25, x25, #UE_SIZE
    b 1b
2:  ldp w9, w10, [x23]
    cmp w9, w10
    b.lo 5f
3:  ; a list of twice the size
    mov w24, #0
    cbz x23, 4f
    ldr w24, [x23]
4:  lsl w9, w24, #1
    cmp w9, #4
    mov w10, #4
    csel w26, w9, w10, hi
    lsl w0, w26, #4
    add w0, w0, #UR_LIST
    bl _rt_alloc
    mov x25, x0
    cbz x23, 41f
    mov x1, x23
    lsl w2, w24, #4
    add w2, w2, #UR_LIST
    bl _memcpy
    mov x0, x23
    bl _rt_free
41: str w26, [x25, #4]
    mov x23, x25
    str x23, [x19, #BEF_USED]
5:  ldr w9, [x23]
    add w10, w9, #1
    str w10, [x23]
    add x25, x23, #UR_LIST
    add x25, x25, x9, lsl #4
    str w22, [x25, #UE_RECIPE]
    str wzr, [x25, #UE_COUNT]
    mov x0, x20
    bl _strlen
    mov x1, x0
    mov x0, x20
    bl Ldup
    str x0, [x25, #UE_NAME]
6:  ldr w9, [x25, #UE_COUNT]
    add w9, w9, w21
    str w9, [x25, #UE_COUNT]
    LEAVE

; Lused_clear(BE*)
Lused_clear:
    ENTER
    ldr x19, [x0, #BEF_USED]
    str xzr, [x0, #BEF_USED]
    str wzr, [x0, #BEF_XP]
    cbz x19, 9f
    ldr w20, [x19]
    add x21, x19, #UR_LIST
1:  cbz w20, 2f
    sub w20, w20, #1
    ldr x0, [x21], #UE_SIZE
    bl _rt_free
    b 1b
2:  mov x0, x19
    bl _rt_free
9:  LEAVE

; _be_furnace_used(BE*, u32 out[], w2 capacity) -> how many recipes of this pack it used since a player last took the output
FN _be_furnace_used
    mov w3, #0
    ldr x9, [x0, #BEF_USED]
    cbz x9, 2f
    ldr w10, [x9]
    add x9, x9, #UR_LIST
1:  cbz w10, 2f
    sub w10, w10, #1
    ldr w11, [x9, #UE_RECIPE]
    add x9, x9, #UE_SIZE
    tbnz w11, #31, 1b
    cmp w3, w2
    b.hs 2f
    str w11, [x1, w3, uxtw #2]
    add w3, w3, #1
    b 1b
2:  mov w0, w3
    ret

; _be_furnace_xp(BE*, LR *random, u32 *amounts or NULL, w3 capacity) -> w0 experience in all, w1 number
; of amounts: one per recipe, each its own orbs. The counts start again. Call it when a player takes
; the output or breaks the furnace (getRecipesToAwardAndPopExperience, createExperience).
FN _be_furnace_xp
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    mov w23, #0
    mov w24, #0
    ldr w9, [x19, #BE_KIND]
    cmp w9, #K_FURNACE
    b.ne 9f
    ldr x25, [x19, #BEF_USED]
    cbz x25, 9f
    ldr w26, [x25]
    add x25, x25, #UR_LIST
1:  cbz w26, 8f
    sub w26, w26, #1
    ldp w9, w10, [x25, #UE_COUNT]
    add x25, x25, #UE_SIZE
    tbnz w10, #31, 1b
    ADR x11, bg
    ldr x11, [x11, #G_RECS]
    mov w12, #RC_SIZE
    umaddl x11, w10, w12, x11
    ldr s1, [x11, #RC_XP]
    scvtf s0, w9
    fmul s0, s0, s1
    frintm s1, s0
    fcvtzs w27, s1
    fsub s8, s0, s1                 ; the fraction is a chance
    fcmp s8, #0.0
    b.eq 2f
    mov x0, x20
    bl _lr_float
    fcmp s0, s8
    cinc w27, w27, mi
2:  add w23, w23, w27
    cmp w24, w22
    b.hs 1b
    cbz x21, 1b
    str w27, [x21, w24, uxtw #2]
    add w24, w24, #1
    b 1b
8:  mov x0, x19
    bl Lused_clear
    mov x0, x19
    bl Lchanged
9:  mov w0, w23
    mov w1, w24
    LEAVE

; ================================================================ ticking

; Lcrafter_tick(BE*): CrafterBlockEntity.serverTick (machines/crafter.rs tick_crafter): the saved flag follows the
; block's, and six ticks after a craft the block stops showing it
Lcrafter_tick:
    ENTER
    mov x19, x0
    mov w1, #0
    mov w2, #0
    mov w3, #0
    bl Lhere
    bl _lvl_get
    mov w20, w0
    str w0, [x19, #BE_STATE]
    bl Lprops
    ubfx w9, w0, #6, #1
    add w10, w9, #1
    ldr w11, [x19, #BEC_SEEN]
    str w10, [x19, #BEC_SEEN]
    cbz w11, 1f
    cmp w10, w11
    b.eq 1f
    str w9, [x19, #BEC_TRIG]
1:  ldr w9, [x19, #BEC_TICKS]
    subs w9, w9, #1
    b.lt 9f
    str w9, [x19, #BEC_TICKS]
    b.ne 9f
    mov w0, w20
    CSTR x1, "crafting"
    CSTR x2, "false"
    bl _st_with
    mov w4, w0
    str w4, [x19, #BE_STATE]
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, #0
    bl Lhere
    mov w5, #UPD_ALL
    bl _lvl_set
9:  LEAVE

; _be_tick(BE*): a furnace, hopper or crafter lives one tick; the others have nothing to do. Changes the
; furnace's block state when it lights or goes out.
FN _be_tick
    ldr w9, [x0, #BE_KIND]
    cmp w9, #K_FURNACE
    b.eq 1f
    cmp w9, #K_HOPPER
    b.eq 5f
    cmp w9, #K_CRAFTER
    b.eq Lcrafter_tick
    cmp w9, #K_BREW
    b.eq 6f
    cmp w9, #K_BEACON
    b.eq 16f
    cmp w9, #K_CAMP
    ccmp w9, #0, #4, ne
    b.ne 7f                         ; K_OTHER and campfires. By the GOT: the stub below is in this file
    adrp x16, _bg_be_tick@GOTPAGE
    ldr x16, [x16, _bg_be_tick@GOTPAGEOFF]
    br x16
7:  ret
1:  ldr w9, [x0, #BEF_LIT]          ; most furnaces are cold and empty
    ldr w10, [x0, #BEF_COOK]
    ldr w11, [x0, #BE_ITEMS+SK_COUNT]
    ldr w12, [x0, #BE_ITEMS+SK_SIZE+SK_COUNT]
    cmp w11, #0
    ccmp w12, #0, #4, gt
    cset w11, gt
    cmp w9, #0
    csinc w11, w11, wzr, le
    cmp w10, #0
    csinc w11, w11, wzr, le
    cbnz w11, 2f
    ret
2:  ENTER 32
    mov x19, x0
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x1, sp
    bl _be_furnace_tick
    mov w20, w0
    mov x0, x19
    bl Lchanged
    tbnz w20, #31, 3f
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, #0
    bl Lhere
    bl _lvl_get
    CSTR x9, "false"
    CSTR x10, "true"
    cmp w20, #0
    csel x2, x10, x9, ne
    CSTR x1, "lit"
    bl _st_with
    mov w4, w0
    str w4, [x19, #BE_STATE]
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, #0
    bl Lhere
    mov w5, #UPD_ALL
    bl _lvl_set
3:  mov x0, sp
    bl _item_empty
    cbnz w0, 4f
    mov x0, x19
    mov x1, sp
    bl Ldrop
    mov x0, sp
    bl _item_clear
4:  LEAVE
5:  ENTER                           ; redstone may have switched the hopper: its state is the world's
    mov x19, x0
    mov w1, #0
    mov w2, #0
    mov w3, #0
    bl Lhere
    bl _lvl_get
    str w0, [x19, #BE_STATE]
    mov x0, x19
    bl _be_hopper_tick
    LEAVE
16: ADR x9, _be_beacon_fn
    ldr x9, [x9]
    cbz x9, 7f
    br x9
6:  ADR x9, _be_brew_fn
    ldr x9, [x9]
    cbz x9, 7f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    blr x9
    ldr x9, [sp, #16]
    cbz w0, 8f
    mov x0, x9
    bl Lchanged
8:  ldp x29, x30, [sp], #32
7:  ret

; ================================================================ signs

; Lside(BE*, w1 back) -> x0 its side, x1 SG*; 0 if it is no sign
Lside:
    ldr w9, [x0, #BE_KIND]
    cmp w9, #K_SIGN
    b.ne 1f
    ldr x10, [x0, #BES_PTR]
    cmp w1, #0
    add x0, x10, #SS_SIZE
    csel x0, x0, x10, ne
    mov x1, x10
    ret
1:  mov x0, #0
    mov x1, #0
    ret

; _be_sign_line(BE*, w1 back, w2 line 0..3) -> its text, "" if empty
FN _be_sign_line
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lside
    cbz x0, 1f
    add x0, x0, #SS_LINE
    ldr x0, [x0, w2, uxtw #3]
    cbnz x0, 2f
1:  CSTR x0, ""
2:  ldp x29, x30, [sp], #16
    ret

; _be_sign_style(BE*, w1 back) -> w0 dye id of its colour, w1 1 if it glows, w2 1 if the sign is waxed
FN _be_sign_style
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lside
    mov x9, x0
    mov w0, #15
    mov w2, #0
    mov x10, x1
    mov w1, #0
    cbz x9, 1f
    ldrb w0, [x9, #SS_COLOR]
    ldrb w1, [x9, #SS_GLOW]
    ldrb w2, [x10, #SG_WAXED]
1:  ldp x29, x30, [sp], #16
    ret

; _be_sign_set(BE*, w1 back, w2 line, cstr): plain text from the sign editor
FN _be_sign_set
    ENTER
    mov x19, x0
    mov w20, w2
    mov x21, x3
    cmp w2, #4
    b.hs 9f
    bl Lside
    cbz x0, 9f
    mov x22, x0
    add x23, x22, w20, uxtw #3
    ldr x0, [x23, #SS_LINE]
    str xzr, [x23, #SS_LINE]
    bl Lfree
    ldr x0, [x23, #SS_RAW]
    str xzr, [x23, #SS_RAW]
    bl Lfree
    ldr x0, [x22, #SS_FILTERED]
    str xzr, [x22, #SS_FILTERED]
    bl Lfree
    mov x0, x21
    bl _strlen
    cbz x0, 1f
    mov x1, x0
    mov x0, x21
    bl Ldup
    str x0, [x23, #SS_LINE]
1:  mov x0, x19
    bl Lchanged
9:  LEAVE

; _be_sign_paint(BE*, w1 back, w2 dye id or -1, w3 glow or -1): dye, glow ink and ink sacs
FN _be_sign_paint
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl Lside
    cbz x0, 3f
    tbnz w2, #31, 1f
    strb w2, [x0, #SS_COLOR]
1:  tbnz w3, #31, 2f
    strb w3, [x0, #SS_GLOW]
2:  ldr x0, [sp, #16]
    bl Lchanged
3:  ldp x29, x30, [sp], #32
    ret

; _be_sign_wax(BE*, w1 waxed)
FN _be_sign_wax
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    mov w1, #0
    bl Lside
    cbz x0, 1f
    ldr w9, [sp, #24]
    strb w9, [x1, #SG_WAXED]
    ldr x0, [sp, #16]
    bl Lchanged
1:  ldp x29, x30, [sp], #32
    ret

; Lside_clear(SS*): empty lines, black, no glow
Lside_clear:
    ENTER
    mov x19, x0
    mov w20, #SS_LINE
1:  ldr x0, [x19, x20]
    str xzr, [x19, x20]
    bl Lfree
    add w20, w20, #8
    cmp w20, #SS_SIZE
    b.lo 1b
    mov w9, #15
    strb w9, [x19, #SS_COLOR]
    strb wzr, [x19, #SS_GLOW]
    LEAVE

; Lplain(const NV *component, x1 AC*): appends its text without styles. AC = {ptr, room left}.
; Translations get their English text without arguments; scores, selectors and key binds are left out.
Lplain:
    ENTER 96                        ; NV, NI at 48
    mov x19, x0
    mov x20, x1
    ldr w9, [x19, #NV_TYPE]
    cmp w9, #TAG_STRING
    b.eq 1f
    cmp w9, #TAG_LIST
    b.eq 4f
    cmp w9, #TAG_COMPOUND
    b.ne 9f
    mov x0, sp
    mov x1, x19
    CSTR x2, "text"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 2f
    mov x0, sp
    mov x1, x20
    bl Lplain
    b 3f
2:  mov x0, sp
    mov x1, x19
    CSTR x2, "translate"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 3f
    mov x0, x20
    mov x1, sp
    bl Ltranslate
3:  mov x0, sp
    mov x1, x19
    CSTR x2, "extra"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 9f
    mov x0, sp
    mov x1, x20
    bl Lplain
    b 9f
1:  ldp x0, x9, [x20]               ; a string
    ldr w2, [x19, #NV_COUNT]
    cmp x2, x9
    csel x2, x2, x9, lo
    sub x9, x9, x2
    add x10, x0, x2
    stp x10, x9, [x20]
    ldr x1, [x19, #NV_PTR]
    bl _memcpy
    b 9f
4:  add x0, sp, #48
    mov x1, x19
    bl _nbtr_iter
5:  add x0, sp, #48
    mov x1, sp
    bl _nbtr_next
    cbz w0, 9f
    mov x0, sp
    mov x1, x20
    bl Lplain
    b 5b
9:  LEAVE

; Ltranslate(AC*, const NV *key)
Ltranslate:
    ENTER 256
    mov x19, x0
    mov x0, x1
    mov x1, sp
    mov x2, #256
    bl _nbtr_str
    tbnz x0, #63, 9f
    mov x0, sp
    bl _lang_get
    mov x9, sp
    cmp x0, #0
    csel x20, x0, x9, ne
    mov x0, x20
    bl _strlen
    ldp x9, x10, [x19]
    cmp x0, x10
    csel x2, x0, x10, lo
    sub x10, x10, x2
    add x11, x9, x2
    stp x11, x10, [x19]
    mov x0, x9
    mov x1, x20
    bl _memcpy
9:  LEAVE

; Ltext(const NV *component) -> its plain text, owned; 0 if there is none
Ltext:
    ENTER 1040                      ; AC, text at 16
    add x9, sp, #16
    mov x10, #1024
    stp x9, x10, [sp]
    mov x1, sp
    bl Lplain
    ldr x9, [sp]
    add x0, sp, #16
    subs x1, x9, x0
    csel x0, x0, xzr, ne
    b.eq 9f
    bl Ldup
9:  LEAVE

; ================================================================ NBT

; Lnumber(const NV*, w1 its type) -> x0 as NumericTag.intValue: floats round down. Not a number: w1 = 0
Lnumber:
    sub w9, w1, #1
    cmp w9, #6
    b.hs 2f
    cmp w1, #TAG_FLOAT
    b.lo 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _nbtr_num
    frintm d0, d0
    fcvtzs x0, d0
    mov w1, #1
    ldp x29, x30, [sp], #16
    ret
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _nbtr_int
    mov w1, #1
    ldp x29, x30, [sp], #16
    ret
2:  mov x0, #0
    mov w1, #0
    ret

; Lint(const NV *compound, x1 key, x2 default) -> x0
Lint:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str x2, [sp, #16]
    mov x2, x1
    mov x1, x0
    add x0, sp, #32
    bl _nbtr_get
    mov w1, w0
    add x0, sp, #32
    bl Lnumber
    ldr x9, [sp, #16]
    cmp w1, #0
    csel x0, x0, x9, ne
    ldp x29, x30, [sp], #80
    ret

; _be_id(const NV *compound) -> its block entity type id, or -1
FN _be_id
    ENTER 176                       ; NV, name at 64 with room for a namespace in front at 48
    mov x1, x0
    mov x0, sp
    CSTR x2, "id"
    bl _nbtr_get
    mov x0, sp
    add x1, sp, #64
    mov x2, #112
    bl _nbtr_str
    cmp x0, #0
    b.le 8f
    add x19, sp, #64
    mov x0, x19
    mov w1, #':'
    bl _strchr
    cbnz x0, 1f
    CSTR x1, "minecraft:"
    ldr x9, [x1]
    ldrh w10, [x1, #8]
    sub x19, x19, #10
    str x9, [x19]
    strh w10, [x19, #8]
1:  CSTR x0, "minecraft:block_entity_type"
    mov x1, x19
    bl _reg_find
    b 9f
8:  mov w0, #-1
9:  LEAVE

; _be_read(LVL*, const NV *compound) -> a new BE at the place it names, or NULL if its type is unknown or
; it has no place. Its state is read from the level, so the blocks must be there first.
FN _be_read
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, x1
    bl _be_id
    tbnz w0, #31, 8f
    mov w21, w0
.irp r, x, y, z
    mov x0, x20
    CSTR x1, "\r"
    MOV64 x2, 0x7fffffffffff
    bl Lint
.ifc \r, x
    mov x22, x0
.endif
.ifc \r, y
    mov x23, x0
.endif
.ifc \r, z
    mov x24, x0
.endif
    MOV64 x9, 0x7fffffffffff
    cmp x0, x9
    b.eq 8f
.endr
    mov x0, x19
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl _lvl_get
    mov w4, w0
    mov x0, x19
    mov w1, w22
    mov w2, w23
    mov w3, w24
    mov w5, w21
    bl _be_new
    mov x19, x0
    mov x1, x20
    bl _be_load
    mov x0, x19
    b 9f
8:  mov x0, #0
9:  LEAVE

; _be_load(BE*, const NV *compound): replaces everything but place, type and state
FN _be_load
    ENTER 96                        ; NV, NI or a second NV at 48
    mov x19, x0
    mov x20, x1
    ldr x21, [x19, #BES_PTR]        ; a sign keeps its text block
    ldr w22, [x19, #BE_KIND]
    cmp w22, #K_SIGN
    b.ne 1f
    str xzr, [x19, #BES_PTR]
1:  mov x0, x19
    bl Lreset
    cmp w22, #K_SIGN
    b.ne 2f
    str x21, [x19, #BES_PTR]
2:  ldr w9, [x19, #BE_FLAGS]
    and w9, w9, #~(BEF_OWNNAME|BEF_LOOT)
    str w9, [x19, #BE_FLAGS]
    ; keep the payload
    ldp x9, x10, [x20, #NV_PTR]
    sub x21, x10, x9
    add x0, x21, #8
    bl _rt_alloc
    str x0, [x19, #BE_RAW]
    str w21, [x0], #8
    ldr x1, [x20, #NV_PTR]
    mov x2, x21
    bl _memcpy
    mov x0, sp
    mov x1, x20
    CSTR x2, "CustomName"
    bl _nbtr_get
    cbz w0, 3f
    mov x0, sp
    bl Ltext
    str x0, [x19, #BE_NAME]
3:  cbz w22, 9f
    cmp w22, #K_BEACON
    b.eq 10f
    cmp w22, #K_SIGN
    b.eq 7f
    cmp w22, #K_FURNACE
    ccmp w22, #K_BREW, #4, ne
    ccmp w22, #K_CAMP, #4, ne
    b.eq 4f
    ; loot not rolled yet: no items
    mov x0, sp
    mov x1, x20
    CSTR x2, "LootTable"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 4f
    ldr w9, [x19, #BE_FLAGS]
    orr w9, w9, #BEF_LOOT
    str w9, [x19, #BE_FLAGS]
    b 5f
4:  mov x0, sp
    mov x1, x20
    CSTR x2, "Items"
    bl _nbtr_get
    cmp w0, #0
    mov x9, sp
    csel x2, x9, xzr, ne
    add x0, x19, #BE_ITEMS
    ldr w1, [x19, #BE_NITEMS]
    bl _items_nbt_read
5:  cmp w22, #K_FURNACE
    b.eq 6f
    cmp w22, #K_CRAFTER
    b.eq 40f
    cmp w22, #K_BREW
    b.eq 8f
    cmp w22, #K_CAMP
    b.eq 50f
    cmp w22, #K_HOPPER
    b.ne 9f
    mov x0, x20
    CSTR x1, "TransferCooldown"
    mov x2, #-1
    bl Lint
    str w0, [x19, #BEH_COOLDOWN]
    str xzr, [x19, #BEH_TICKED]
    b 9f
6:
.macro RINT key, at
    mov x0, x20
    CSTR x1, "\key"
    mov x2, #0
    bl Lint
    str w0, [x19, #\at]
.endm
    RINT "lit_time_remaining", BEF_LIT
    RINT "lit_total_time", BEF_LITTOT
    RINT "cooking_time_spent", BEF_COOK
    RINT "cooking_total_time", BEF_COOKTOT
    mov x0, x20
    bl Lspeed
    str s0, [x19, #BEF_SPEED]
    mov x0, x19
    mov x1, x20
    bl Lused_read
    b 9f
40: stp wzr, wzr, [x19, #BEC_OFF]
    str wzr, [x19, #BEC_SEEN]
    mov x0, sp
    mov x1, x20
    CSTR x2, "disabled_slots"
    bl _nbtr_get
    cmp w0, #TAG_INTS
    b.ne 82f
    ldr x23, [sp, #NV_PTR]
    ldr w24, [sp, #NV_COUNT]
81: cbz w24, 82f
    sub w24, w24, #1
    ldr w25, [x23], #4
    rev w25, w25
    cmp w25, #9
    b.hs 81b
    add x0, x19, #BE_ITEMS          ; only an empty slot can be off
    add x0, x0, x25, lsl #5
    bl _item_empty
    lsl w0, w0, w25
    ldr w9, [x19, #BEC_OFF]
    orr w9, w9, w0
    str w9, [x19, #BEC_OFF]
    b 81b
50: add x0, x19, #BECF_DONE         ; without the times (what a server sends) they are 0
    mov x1, x20
    CSTR x2, "CookingTimes"
    bl Lfourints
    add x0, x19, #BECF_TIME
    mov x1, x20
    CSTR x2, "CookingTotalTimes"
    bl Lfourints
    b 9f
82: RINT "triggered", BEC_TRIG
    RINT "crafting_ticks_remaining", BEC_TICKS
    b 9f
7:  ldr x21, [x19, #BES_PTR]
.irp n, 0, 1
    mov x0, sp
    mov x1, x20
.if \n
    CSTR x2, "back_text"
.else
    CSTR x2, "front_text"
.endif
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    mov x9, sp
    csel x1, x9, xzr, eq
    add x0, x21, #\n*SS_SIZE
    bl Lside_read
.endr
    mov x0, x20
    CSTR x1, "is_waxed"
    bl Lflag
    strb w0, [x21, #SG_WAXED]
    mov x0, x20
    CSTR x1, "allow_op_features"
    bl Lflag
    strb w0, [x21, #SG_OP]
    b 9f
8:
.macro BINT key, at, none
    mov x0, x20
    CSTR x1, "\key"
    mov x2, #\none
    bl Lint
    str w0, [x19, #\at]
.endm
    BINT "BrewTime", BEB_TIME, 0
    BINT "Fuel", BEB_TIME+4, 0
    BINT "total_brew_time", BEB_TIME+8, 400
    BINT "total_fuel", BEB_TIME+12, 20
    mov x0, x20
    bl Lspeed
    str s0, [x19, #BEB_TIME+16]
    ldr w9, [x19, #BE_ITEMS+3*SK_SIZE+SK_ITEM]
    str w9, [x19, #BEB_ING]
9:  LEAVE
10: mov w9, #0x80000000             ; Levels is only written: the beam is looked at first
    str w9, [x19, #BEN_LASTY]
    mov x0, x20
    CSTR x1, "primary_effect"
    bl Leffect
    str w0, [x19, #BEN_FIRST]
    mov x0, x20
    CSTR x1, "secondary_effect"
    bl Leffect
    str w0, [x19, #BEN_FIRST+4]
    b 9b

; Lfourints(x0 i32 out[4], const NV *compound, x2 key): the first four of an int array, 0 for what is not there
Lfourints:
    ENTER 48
    mov x19, x0
    stp xzr, xzr, [x19]
    mov x0, sp
    bl _nbtr_get
    cmp w0, #TAG_INTS
    b.ne 2f
    ldr x9, [sp, #NV_PTR]
    ldr w10, [sp, #NV_COUNT]
    mov w11, #4
    cmp w10, w11
    csel w10, w10, w11, lo
1:  cbz w10, 2f
    sub w10, w10, #1
    ldr w12, [x9, w10, uxtw #2]
    rev w12, w12
    str w12, [x19, w10, uxtw #2]
    b 1b
2:  LEAVE

; Leffect(const NV *compound, x1 key) -> the effect's id + 1, 0 without one or for a name nobody knows
Leffect:
    ENTER 48+256+16                 ; NV, room for a namespace in front of the name
    mov x9, x1
    mov x1, x0
    mov x0, sp
    mov x2, x9
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 8f
    mov x0, sp
    add x1, sp, #48+16
    mov x2, #256
    bl _nbtr_str
    cmp x0, #0
    b.le 8f
    add x19, sp, #48+16
    mov x0, x19
    mov w1, #':'
    bl _strchr
    cbnz x0, 1f
    sub x19, x19, #10
    adr x9, 7f
    ldr x10, [x9]
    str x10, [x19]
    ldrh w10, [x9, #8]
    strh w10, [x19, #8]
1:  CSTR x0, "minecraft:mob_effect"
    mov x1, x19
    bl _reg_find
    add w0, w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE
7:  .ascii "minecraft:"
    .p2align 2

; Lspeed(const NV *compound) -> s0 its speed_multiplier, 1 without one
Lspeed:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    mov x1, x0
    add x0, sp, #16
    CSTR x2, "speed_multiplier"
    bl _nbtr_get
    fmov s0, #1.0
    sub w9, w0, #1
    cmp w9, #6
    b.hs 1f
    add x0, sp, #16
    bl _nbtr_num
    fcvt s0, d0
1:  ldp x29, x30, [sp], #64
    ret

; Lflag(const NV *compound, key) -> 1 if it is a number whose low byte is not 0 (getBooleanOr)
Lflag:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x2, #0
    bl Lint
    tst w0, #0xff
    cset w0, ne
    ldp x29, x30, [sp], #16
    ret

; Lused_read(BE*, const NV *compound): RecipesUsed. Names this pack does not know are kept.
Lused_read:
    ENTER 352                       ; NV, NI at 48, name at 96 with a namespace in front at 80
    mov x19, x0
    mov x0, sp
    CSTR x2, "RecipesUsed"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    add x0, sp, #48
    mov x1, sp
    bl _nbtr_iter
1:  add x0, sp, #48
    mov x1, sp
    bl _nbtr_next
    cbz w0, 9f
    mov w1, w0
    mov x0, sp
    bl Lnumber
    cbz w1, 1b
    cmp w0, #0
    csel w20, w0, wzr, gt
    ldr w2, [sp, #NV_KEYLEN]
    cmp w2, #255
    b.hi 1b
    add x21, sp, #96
    strb wzr, [x21, x2]
    ldr x1, [sp, #NV_KEY]
    mov x0, x21
    bl _memcpy
    mov x0, x21
    mov w1, #':'
    bl _strchr
    cbnz x0, 2f
    CSTR x1, "minecraft:"
    ldr x9, [x1]
    ldrh w10, [x1, #8]
    sub x21, x21, #10
    str x9, [x21]
    strh w10, [x21, #8]
2:  mov x0, x21
    bl _recipe_find
    mov w22, w0
    mov x0, x19
    mov x1, x21
    mov w2, w20
    mov w3, w22
    bl Lused_add
    tbnz w22, #31, 1b
    ADR x9, bg
    ldr x9, [x9, #G_RECS]
    mov w10, #RC_SIZE
    umaddl x9, w22, w10, x9
    ldr s0, [x9, #RC_XP]
    scvtf s1, w20
    fmul s0, s0, s1
    ldr s1, [x19, #BEF_XP]
    fadd s0, s0, s1
    str s0, [x19, #BEF_XP]
    b 1b
9:  LEAVE

; Lkeep(x0 bytes, x1 length, w2 type) -> RW*
Lkeep:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    str w2, [sp, #32]
    add x0, x1, #8
    bl _rt_alloc
    str x0, [sp, #40]
    ldp x1, x2, [sp, #16]
    ldr w9, [sp, #32]
    stp w9, w2, [x0], #8
    bl _memcpy
    ldr x0, [sp, #40]
    ldp x29, x30, [sp], #48
    ret

; Lside_read(SS*, const NV *side or 0): SignText. Fewer than four usable messages, or a glow that is no
; number, make it an empty side.
Lside_read:
    ENTER 144                       ; NV, NI at 48, NV at 80
    mov x19, x0
    mov x20, x1
    bl Lside_clear
    cbz x20, 9f
    ; the glow first: it may spoil everything
    mov x0, sp
    mov x1, x20
    CSTR x2, "has_glowing_text"
    bl _nbtr_get
    mov w21, #0
    cbz w0, 1f
    sub w9, w0, #1
    cmp w9, #6
    b.hs 9f
    mov x0, sp
    bl _nbtr_num
    fcmp d0, #0.0
    cset w21, ne
1:  mov x0, sp
    mov x1, x20
    CSTR x2, "messages"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 9f
    add x0, sp, #48
    mov x1, sp
    bl _nbtr_iter
    mov w22, #0
2:  add x0, sp, #48
    add x1, sp, #80
    bl _nbtr_next
    cbz w0, 8f
    mov w23, w0
    cmp w0, #TAG_STRING
    b.eq 5f
    cmp w0, #TAG_LIST
    b.eq 3f
    cmp w0, #TAG_COMPOUND
    b.ne 2b
    ; {text:"a"} alone is the same as "a"
    add x0, sp, #80
    bl Lonlytext
    cbnz w0, 5f
    ldp x0, x1, [sp, #80+NV_PTR]
    b 4f
3:  ldp x0, x1, [sp, #80+NV_PTR]
    sub x0, x0, #5                  ; with the list's element type and length
4:  sub x1, x1, x0
    mov w2, w23
    bl Lkeep
    add x9, x19, #SS_RAW
    str x0, [x9, w22, uxtw #3]
5:  add x0, sp, #80
    bl Ltext
    add x9, x19, #SS_LINE
    str x0, [x9, w22, uxtw #3]
    add w22, w22, #1
    cmp w22, #4
    b.lo 2b
    strb w21, [x19, #SS_GLOW]
    ; colour by name
    mov x0, sp
    mov x1, x20
    CSTR x2, "color"
    bl _nbtr_get
    cbz w0, 7f
    ADR x24, dyes
    mov w25, #0
6:  mov x0, sp
    ldr x1, [x24, w25, uxtw #3]
    bl _nbtr_is
    cbnz w0, 61f
    add w25, w25, #1
    cmp w25, #15
    b.lo 6b
61: strb w25, [x19, #SS_COLOR]
7:  mov x0, sp
    mov x1, x20
    CSTR x2, "filtered_messages"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 9f
    ldr w9, [sp, #NV_COUNT]
    cmp w9, #4
    b.ne 9f
    ldr x9, [sp, #NV_KEY]
    sub x0, x9, #3                  ; the whole entry: type, name, payload
    ldr x1, [sp, #NV_END]
    sub x1, x1, x0
    mov w2, #TAG_LIST
    bl Lkeep
    str x0, [x19, #SS_FILTERED]
    b 9f
8:  mov x0, x19                     ; too few lines
    bl Lside_clear
9:  LEAVE

; Lonlytext(const NV *compound) -> 1 if its one entry is the string "text"
Lonlytext:
    stp x29, x30, [sp, #-112]!
    mov x29, sp
    str x0, [sp, #16]
    mov x1, x0
    add x0, sp, #32
    bl _nbtr_iter
    add x0, sp, #32
    add x1, sp, #64
    bl _nbtr_next
    cmp w0, #TAG_STRING
    b.ne 8f
    ldr w9, [sp, #64+NV_KEYLEN]
    cmp w9, #4
    b.ne 8f
    ldr x9, [sp, #64+NV_KEY]
    ldr w9, [x9]
    MOV32 w10, 0x74786574           ; "text"
    cmp w9, w10
    b.ne 8f
    add x0, sp, #32
    add x1, sp, #64
    bl _nbtr_next
    cmp w0, #0
    cset w0, eq
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #112
    ret

; Lbytes(NW*, ptr, w2 n): appends them as they are
Lbytes:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov x20, x1
    mov w21, w2
1:  cbz w21, 2f
    sub w21, w21, #1
    mov x0, x19
    mov x1, #0
    ldrb w2, [x20], #1
    bl _nbtw_byte
    b 1b
2:  ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; Lside_write(NW*, name, const SS*)
Lside_write:
    ENTER
    mov x19, x0
    mov x20, x2
    bl _nbtw_begin
    ; plain lines make a list of strings; with one styled line all become compounds, the plain ones
    ; wrapped under an empty key
    ldp x9, x10, [x20, #SS_RAW]
    ldp x11, x12, [x20, #SS_RAW+16]
    orr x9, x9, x10
    orr x11, x11, x12
    orr x21, x9, x11
    mov x0, x19
    CSTR x1, "messages"
    mov w2, #TAG_STRING
    mov w9, #TAG_COMPOUND
    cmp x21, #0
    csel w2, w9, w2, ne
    mov w3, #4
    bl _nbtw_list
    mov w22, #0
1:  add x9, x20, #SS_RAW
    ldr x23, [x9, w22, uxtw #3]
    add x9, x20, #SS_LINE
    ldr x24, [x9, w22, uxtw #3]
    CSTR x9, ""
    cmp x24, #0
    csel x24, x24, x9, ne
    cbnz x23, 3f
    mov x0, x19
    mov x1, #0
    cbz x21, 2f
    CSTR x1, ""
2:  mov x2, x24
    bl _nbtw_string
    cbz x21, 5f
    b 4f
3:  ldr w9, [x23]
    cmp w9, #TAG_COMPOUND
    b.eq 31f
    mov x0, x19                     ; a list: type and empty key in front
    mov x1, #0
    mov w2, #TAG_LIST
    bl _nbtw_byte
    mov x0, x19
    mov x1, #0
    mov w2, #0
    bl _nbtw_short
31: mov x0, x19
    ldr w2, [x23, #4]
    add x1, x23, #8
    bl Lbytes
    ldr w9, [x23]
    cmp w9, #TAG_COMPOUND
    b.eq 5f                         ; it brought its own end
4:  mov x0, x19
    bl _nbtw_end
5:  add w22, w22, #1
    cmp w22, #4
    b.lo 1b
    ldr x9, [x20, #SS_FILTERED]
    cbz x9, 6f
    mov x0, x19
    ldr w2, [x9, #4]
    add x1, x9, #8
    bl Lbytes
6:  mov x0, x19
    CSTR x1, "color"
    ldrb w9, [x20, #SS_COLOR]
    and w9, w9, #15
    ADR x10, dyes
    ldr x2, [x10, w9, uxtw #3]
    bl _nbtw_string
    mov x0, x19
    CSTR x1, "has_glowing_text"
    ldrb w2, [x20, #SS_GLOW]
    bl _nbtw_byte
    mov x0, x19
    bl _nbtw_end
    LEAVE

; Lowned(const NV *entry, x1 KEYS) -> 1 if its key is in the list
Lowned:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov x20, x1
1:  ldr x21, [x20], #8
    cbz x21, 8f
    mov x0, x21
    bl _strlen
    ldr w9, [x19, #NV_KEYLEN]
    cmp x0, x9
    b.ne 1b
    mov x2, x0
    mov x0, x21
    ldr x1, [x19, #NV_KEY]
    bl _memcmp
    cbnz w0, 1b
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; _be_write(const BE*, NW*, name or NULL in a list): its compound as a chunk stores it
; (saveWithFullMetadata), entries this module does not know included
FN _be_write
    ENTER 96                        ; NV, NI at 48
    mov x19, x0
    mov x20, x1
    mov x0, x1
    mov x1, x2
    bl _nbtw_begin
    CSTR x0, "minecraft:block_entity_type"
    ldr w1, [x19, #BE_TYPE]
    bl _reg_name
    mov x2, x0
    mov x0, x20
    CSTR x1, "id"
    bl _nbtw_string
.macro WINT key, at
    mov x0, x20
    CSTR x1, "\key"
    ldrsw x2, [x19, #\at]
    bl _nbtw_int
.endm
    WINT "x", BE_POS
    WINT "y", BE_POS+4
    WINT "z", BE_POS+8
    mov x0, x20
    CSTR x1, "keepPacked"
    mov w2, #0
    bl _nbtw_byte
    ldr w21, [x19, #BE_KIND]
    ldr w22, [x19, #BE_FLAGS]
    tbz w22, #1, 1f
    ldr x2, [x19, #BE_NAME]
    cbz x2, 1f
    mov x0, x20
    CSTR x1, "CustomName"
    bl _nbtw_string
1:  cmp w21, #K_SIGN
    b.eq 4f
    cbnz w21, 13f
    mov x0, x19                     ; K_OTHER: sculk.s brings BE_RAW up to date
    bl _sculk_be_save
    b 5f
13:
    cmp w21, #K_BEACON
    b.ne 2f
    ldr w1, [x19, #BEN_FIRST]
    cbz w1, 11f
    sub w1, w1, #1
    CSTR x0, "minecraft:mob_effect"
    bl _reg_name
    cbz x0, 11f
    mov x2, x0
    mov x0, x20
    CSTR x1, "primary_effect"
    bl _nbtw_string
11: ldr w1, [x19, #BEN_FIRST+4]
    cbz w1, 12f
    sub w1, w1, #1
    CSTR x0, "minecraft:mob_effect"
    bl _reg_name
    cbz x0, 12f
    mov x2, x0
    mov x0, x20
    CSTR x1, "secondary_effect"
    bl _nbtw_string
12: WINT "Levels", BEN_LEVELS
    b 5f
2:
    tbnz w22, #2, 3f                ; its items are still the loot table
    cmp w21, #K_SHULKER
    b.ne 2f
    mov x0, x19                     ; an empty shulker box writes no list
    bl Lempty
    cbnz w0, 3f
2:  mov x0, x20
    CSTR x1, "Items"
    add x2, x19, #BE_ITEMS
    ldr w3, [x19, #BE_NITEMS]
    bl _items_nbt_write
3:  cmp w21, #K_HOPPER
    b.ne 31f
    WINT "TransferCooldown", BEH_COOLDOWN
    b 5f
31: cmp w21, #K_BREW
    b.ne 34f
    WINT "BrewTime", BEB_TIME
    WINT "total_brew_time", BEB_TIME+8
    WINT "Fuel", BEB_TIME+4
    WINT "total_fuel", BEB_TIME+12
    mov x0, x20
    CSTR x1, "speed_multiplier"
    ldr s0, [x19, #BEB_TIME+16]
    bl _nbtw_float
    b 5f
34: cmp w21, #K_CAMP
    b.ne 38f
    mov x0, x20
    CSTR x1, "CookingTimes"
    add x2, x19, #BECF_DONE
    mov w3, #4
    bl _nbtw_ints
    mov x0, x20
    CSTR x1, "CookingTotalTimes"
    add x2, x19, #BECF_TIME
    mov w3, #4
    bl _nbtw_ints
    b 5f
38: cmp w21, #K_CRAFTER
    b.ne 37f
    mov x2, sp                      ; the numbers of the slots that are off
    mov w3, #0
    mov w9, #0
    ldr w10, [x19, #BEC_OFF]
35: tbz w10, #0, 36f
    str w9, [x2, w3, uxtw #2]
    add w3, w3, #1
36: lsr w10, w10, #1
    add w9, w9, #1
    cmp w9, #9
    b.lo 35b
    mov x0, x20
    CSTR x1, "disabled_slots"
    bl _nbtw_ints
    WINT "triggered", BEC_TRIG
    WINT "crafting_ticks_remaining", BEC_TICKS
    b 5f
37: cmp w21, #K_FURNACE
    b.ne 5f
    WINT "lit_time_remaining", BEF_LIT
    WINT "lit_total_time", BEF_LITTOT
    WINT "cooking_time_spent", BEF_COOK
    WINT "cooking_total_time", BEF_COOKTOT
    mov x0, x20
    CSTR x1, "speed_multiplier"
    ldr s0, [x19, #BEF_SPEED]
    bl _nbtw_float
    mov x0, x20
    CSTR x1, "RecipesUsed"
    bl _nbtw_begin
    ldr x23, [x19, #BEF_USED]
    cbz x23, 33f
    ldr w24, [x23], #UR_LIST
32: cbz w24, 33f
    sub w24, w24, #1
    mov x0, x20
    ldr x1, [x23, #UE_NAME]
    ldrsw x2, [x23, #UE_COUNT]
    add x23, x23, #UE_SIZE
    bl _nbtw_int
    b 32b
33: mov x0, x20
    bl _nbtw_end
    b 5f
4:  ldr x23, [x19, #BES_PTR]
    mov x0, x20
    CSTR x1, "front_text"
    mov x2, x23
    bl Lside_write
    mov x0, x20
    CSTR x1, "back_text"
    add x2, x23, #SS_SIZE
    bl Lside_write
    mov x0, x20
    CSTR x1, "is_waxed"
    ldrb w2, [x23, #SG_WAXED]
    bl _nbtw_byte
    ldrb w2, [x23, #SG_OP]
    cbz w2, 5f
    mov x0, x20
    CSTR x1, "allow_op_features"
    bl _nbtw_byte
5:  ; what was loaded and is not ours
    mov w25, #0                     ; components seen
    ldr x9, [x19, #BE_RAW]
    cbz x9, 8f
    mov x0, x19
    bl Lrawview
    add x0, sp, #48
    mov x1, sp
    bl _nbtr_iter
6:  add x0, sp, #48
    mov x1, sp
    bl _nbtr_next
    cbz w0, 8f
    mov w24, w0
    mov x0, sp
    ADR x1, k_comp
    bl Lowned
    cbz w0, 61f
    cmp w24, #TAG_COMPOUND
    b.ne 6b
    mov w25, #1
    b 7f
61:
.macro SKIP list
    mov x0, sp
    ADR x1, \list
    bl Lowned
    cbnz w0, 6b
.endm
    SKIP k_all
    tbz w22, #1, 62f
    SKIP k_name
62: cbz w21, 7f
    cmp w21, #K_BEACON
    b.eq 69f
    cmp w21, #K_SIGN
    b.eq 65f
    cmp w21, #K_FURNACE
    b.eq 64f
    cmp w21, #K_BREW
    b.eq 66f
    SKIP k_items
    tbnz w22, #2, 63f
    SKIP k_loot
63: cmp w21, #K_CAMP
    b.ne 68f
    SKIP k_camp
    b 7f
68: cmp w21, #K_CRAFTER
    b.ne 67f
    SKIP k_crafter
    b 7f
67: cmp w21, #K_HOPPER
    b.ne 7f
    SKIP k_hopper
    b 7f
64: SKIP k_furnace
    b 7f
66: SKIP k_brew
    b 7f
69: SKIP k_beacon
    b 7f
65: SKIP k_sign
7:  ldr x9, [sp, #NV_KEY]
    sub x1, x9, #3
    ldr x9, [sp, #NV_END]
    sub x2, x9, x1
    mov x0, x20
    bl Lbytes
    b 6b
8:  cbnz w25, 9f
    mov x0, x20
    CSTR x1, "components"
    bl _nbtw_begin
    mov x0, x20
    bl _nbtw_end
9:  mov x0, x20
    bl _nbtw_end
    LEAVE
.section __DATA,__const
    KEYS k_comp, "components"
.text

; without blkgame.s they do nothing
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                             ; the linker takes the first label of a section as a strong one, weak or not
    .globl _bg_be_tick
    .weak_definition _bg_be_tick
_bg_be_tick:
    ret
.text
