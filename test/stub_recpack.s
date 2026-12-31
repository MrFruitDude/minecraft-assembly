; A tiny data pack for the unit tests of recipe.s and blockent.s: hand-written tables in the layout of
; parity.inc and the pack.s functions those modules call. Link it instead of pack.s. The recipes are
; test data shaped like vanilla's, not a copy of its files.
.include "macros.inc"
.include "parity.inc"

.section __DATA,__strs
strs: .byte 0
.section __DATA,__recd
.p2align 2
recd: .long 0                       ; index 0 is reserved
.section __DATA,__recs
.p2align 3
recs:
.section __DATA,__itms
.p2align 3
itms: .space IT_SIZE                ; air
.section __DATA,__tags
.p2align 3
tags:
.section __DATA,__tids
.p2align 2
tids:
.section __DATA,__blks
.p2align 3
blks: .space BK_SIZE

; so = offset of a new string
.macro STR text
    .section __DATA,__strs
    .set so, . - strs
    .asciz "\text"
.endm
.set n_item, 1
.macro ITEM name, max=64, dmg=0, rem=0, burn=0
    STR "minecraft:\name"
    .section __DATA,__itms
    .long so
    .short 0, \max
    .long \dmg
    .space 26
    .short \rem
    .long \burn
    .space 20
    .globl I_\name
    .set I_\name, n_item
    .set n_item, n_item + 1
.endm
.macro LIST name, n, ids:vararg
    .section __DATA,__recd
    .set L_\name, (. - recd) / 4
    .long \n, \ids
.endm
.set n_tag, 0
.macro TAG name, n, ids:vararg
    STR "minecraft:\name"
    .section __DATA,__tids
    .set t0, (. - tids) / 4
    .long \ids
    .section __DATA,__tags
    .long 1, so, t0, \n
    .set T_\name, 0x80000000 + n_tag
    .set n_tag, n_tag + 1
.endm
.set n_rec, 0
.set cj, 0
.set e0, 0
.set e1, 0
.set e2, 0
.macro EXTRA a, b, c
    .set e0, \a
    .set e1, \b
    .set e2, \c
.endm
.macro REC name, type, w, h, n, result, count, xp, time, special, ing:vararg
    STR "minecraft:\name"
    .set rn, so
    .set so, 0
    .ifnb \special
    STR "minecraft:\special"
    .endif
    .section __DATA,__recd
    .set ri, (. - recd) / 4
    .ifnb \ing
    .long \ing
    .endif
    .long cj, e0, e1, e2            ; components, then what the type adds
    .set cj, 0
    .set e0, 0
    .set e1, 0
    .set e2, 0
    .section __DATA,__recs
    .long rn
    .byte \type, \w, \h, \n
    .long ri, \result, \count
    .float \xp
    .long \time, 0, 0, so, 0, 0
    .globl R_\name
    .set R_\name, n_rec
    .set n_rec, n_rec + 1
.endm
.macro SHAPED name, w, h, result, count, ing:vararg
    REC \name, RT_SHAPED, \w, \h, (\w)*(\h), \result, \count, 0, 0, , \ing
.endm
.macro SHAPELESS name, n, result, count, ing:vararg
    REC \name, RT_SHAPELESS, 0, 0, \n, \result, \count, 0, 0, , \ing
.endm
.macro COOK name, type, in, result, xp, time
    REC \name, \type, 0, 0, 1, \result, 1, \xp, \time, , \in
.endm

ITEM oak_planks, 64, 0, 0, 300
ITEM birch_planks, 64, 0, 0, 300
ITEM stick, 64, 0, 0, 100
ITEM bone
ITEM crafting_table
ITEM iron_ingot
ITEM iron_axe, 1, 250
ITEM iron_pickaxe, 1, 250
ITEM bucket, 16
ITEM milk_bucket, 1, 0, I_bucket
ITEM water_bucket, 1, 0, I_bucket
ITEM lava_bucket, 1, 0, I_bucket, 20000
ITEM wet_sponge
ITEM sponge
ITEM coal, 64, 0, 0, 1600
ITEM raw_iron
ITEM stone
ITEM cobblestone
ITEM stone_slab
ITEM stone_stairs
ITEM white_dye
ITEM blue_dye
ITEM red_dye
ITEM leather_helmet, 1, 55
ITEM white_banner, 16
ITEM red_banner, 16
ITEM shield, 1, 336
ITEM written_book, 16
ITEM writable_book, 1
ITEM paper
ITEM gunpowder
ITEM firework_star
ITEM firework_rocket
ITEM feather
ITEM creeper_head
ITEM fire_charge
ITEM gold_nugget
ITEM diamond
ITEM glowstone_dust
ITEM filled_map
ITEM map
ITEM brick
ITEM angler_pottery_sherd
ITEM decorated_pot
ITEM arrow
ITEM lingering_potion, 1
ITEM tipped_arrow
ITEM bowl
ITEM brown_mushroom
ITEM red_mushroom
ITEM poppy
ITEM suspicious_stew, 1
ITEM shulker_box, 1
ITEM white_shulker_box, 1
ITEM red_shulker_box, 1
ITEM netherite_upgrade_smithing_template
ITEM sentry_armor_trim_smithing_template
ITEM diamond_sword, 1, 1561
ITEM netherite_sword, 1, 2031
ITEM netherite_ingot
ITEM iron_chestplate, 1, 240
ITEM quartz
ITEM dirt
ITEM cake, 1
ITEM bamboo, 64, 0, 0, 50
ITEM chest, 64
ITEM honey_bottle, 16
; An item whose burning leaves something, stackable: vanilla has none, Horizon's furnace test does
ITEM test_fuel, 16, 0, I_stick, 200

LIST oak, 1, I_oak_planks
LIST stick, 1, I_stick
LIST stick_bone, 2, I_stick, I_bone
LIST iron, 1, I_iron_ingot
LIST milk, 1, I_milk_bucket
LIST raw_iron, 1, I_raw_iron
LIST wet_sponge, 1, I_wet_sponge
LIST cobble, 1, I_cobblestone
LIST stone, 1, I_stone
LIST helmet, 1, I_leather_helmet
LIST white_banner, 1, I_white_banner
LIST shield, 1, I_shield
LIST written_book, 1, I_written_book
LIST paper, 1, I_paper
LIST gunpowder, 1, I_gunpowder
LIST star, 1, I_firework_star
LIST feather, 1, I_feather
LIST charge, 1, I_fire_charge
LIST nugget, 1, I_gold_nugget
LIST diamond, 1, I_diamond
LIST glowstone, 1, I_glowstone_dust
LIST map, 1, I_map
LIST arrow, 1, I_arrow
LIST lingering, 1, I_lingering_potion
LIST bowl, 1, I_bowl
LIST poppy, 1, I_poppy
LIST red_dye, 1, I_red_dye
LIST upgrade, 1, I_netherite_upgrade_smithing_template
LIST sentry, 1, I_sentry_armor_trim_smithing_template
LIST dsword, 1, I_diamond_sword
LIST netherite, 1, I_netherite_ingot
LIST plate, 1, I_iron_chestplate

TAG planks, 2, I_oak_planks, I_birch_planks
TAG dyes, 3, I_white_dye, I_blue_dye, I_red_dye
TAG banners, 2, I_white_banner, I_red_banner
TAG skulls, 1, I_creeper_head
TAG pot, 2, I_brick, I_angler_pottery_sherd
TAG book_target, 1, I_writable_book
TAG maps, 1, I_filled_map
TAG mushrooms, 2, I_brown_mushroom, I_red_mushroom
TAG shulker_boxes, 3, I_shulker_box, I_white_shulker_box, I_red_shulker_box
TAG trim_materials, 2, I_iron_ingot, I_quartz
TAG furnace_fuel_bottom_takeable, 2, I_bucket, I_water_bucket

SHAPED crafting_table, 2, 2, I_crafting_table, 1, T_planks, T_planks, T_planks, T_planks
SHAPED iron_axe, 2, 3, I_iron_axe, 1, L_iron, L_iron, L_iron, L_stick, 0, L_stick
SHAPED iron_pickaxe, 3, 3, I_iron_pickaxe, 1, L_iron, L_iron, L_iron, 0, L_stick, 0, 0, L_stick, 0
SHAPED stick, 1, 2, I_stick, 4, T_planks, T_planks
SHAPED cake, 3, 1, I_cake, 1, L_milk, L_milk, L_milk
SHAPELESS bones, 2, I_bone, 2, L_stick_bone, L_stick
SHAPELESS stones, 4, I_stone, 1, L_stick_bone, L_stick_bone, L_cobble, L_stick
STR "{\"minecraft:suspicious_stew_effects\":[{\"duration\":77,\"id\":\"minecraft:test_effect\"}]}"
.set cj, so
SHAPELESS suspicious_stew_from_poppy, 4, I_suspicious_stew, 1, L_bowl, T_mushrooms, T_mushrooms, L_poppy
EXTRA 1, 8, 1
REC map_cloning, RT_TRANSMUTE, 0, 0, 2, 0, 1, 0, 0, , T_maps, L_map
EXTRA 1, 1, 0
REC red_shulker_box, RT_TRANSMUTE, 0, 0, 2, I_red_shulker_box, 1, 0, 0, , T_shulker_boxes, L_red_dye
REC leather_helmet_dyed, RT_SPECIAL, 0, 0, 2, I_leather_helmet, 1, 0, 0, crafting_dye, L_helmet, T_dyes
REC tipped_arrow, RT_SPECIAL, 0, 0, 2, I_tipped_arrow, 8, 0, 0, crafting_imbue, L_lingering, L_arrow
REC white_banner_duplicate, RT_SPECIAL, 0, 0, 1, I_white_banner, 1, 0, 0, crafting_special_bannerduplicate, L_white_banner
REC shield_decoration, RT_SPECIAL, 0, 0, 2, I_shield, 1, 0, 0, crafting_special_shielddecoration, T_banners, L_shield
REC book_cloning, RT_SPECIAL, 0, 0, 2, I_written_book, 1, 0, 0, crafting_special_bookcloning, L_written_book, T_book_target
REC firework_rocket, RT_SPECIAL, 0, 0, 3, I_firework_rocket, 3, 0, 0, crafting_special_firework_rocket, L_paper, L_gunpowder, L_star
REC firework_star, RT_SPECIAL, 0, 0, 8, I_firework_star, 1, 0, 0, crafting_special_firework_star, L_gunpowder, T_dyes, L_diamond, L_glowstone, L_feather, T_skulls, L_charge, L_nugget
REC firework_star_fade, RT_SPECIAL, 0, 0, 2, I_firework_star, 1, 0, 0, crafting_special_firework_star_fade, L_star, T_dyes
REC map_extending, RT_SPECIAL, 0, 0, 2, 0, 1, 0, 0, crafting_special_mapextending, T_maps, L_paper
REC decorated_pot, RT_SPECIAL, 0, 0, 4, I_decorated_pot, 1, 0, 0, crafting_decorated_pot, T_pot, T_pot, T_pot, T_pot
REC repair_item, RT_SPECIAL, 0, 0, 0, 0, 1, 0, 0, crafting_special_repairitem
COOK iron_smelting, RT_SMELTING, L_raw_iron, I_iron_ingot, 0.7, 200
COOK iron_blasting, RT_BLASTING, L_raw_iron, I_iron_ingot, 0.7, 200
COOK sponge, RT_SMELTING, L_wet_sponge, I_sponge, 0.15, 200
COOK stone_smelting, RT_SMELTING, L_cobble, I_stone, 0.1, 200
COOK other_stone, RT_SMELTING, L_cobble, I_dirt, 0.1, 200
REC stone_slab_cut, RT_STONECUTTING, 0, 0, 1, I_stone_slab, 2, 0, 0, , L_stone
REC cobble_cut, RT_STONECUTTING, 0, 0, 1, I_stone_slab, 2, 0, 0, , L_cobble
REC stone_stairs_cut, RT_STONECUTTING, 0, 0, 1, I_stone_stairs, 1, 0, 0, , L_stone
REC netherite_sword, RT_SMITHING_TRANSFORM, 0, 0, 3, I_netherite_sword, 1, 0, 0, , L_upgrade, L_dsword, L_netherite
REC sentry_trim, RT_SMITHING_TRIM, 0, 0, 3, 0, 1, 0, 0, , L_sentry, L_plate, T_trim_materials

; the enchantment tag of curses, and enchantment names
.section __DATA,__tids
.set t0, (. - tids) / 4
.long 0, 2
STR "minecraft:curse"
.section __DATA,__tags
.long 6, so, t0, 2
.set n_tag, n_tag + 1
STR "minecraft:vanishing_curse"
.section __DATA,__ench
.p2align 2
ench: .long so
STR "minecraft:sharpness"
.section __DATA,__ench
.long so
STR "minecraft:binding_curse"
.section __DATA,__ench
.long so

; Blocks with string properties: name, class, properties as "key=v1,v2;..." with the first property
; changing slowest, as in vanilla
.set n_blk, 1
.macro BLOCK name, be, states
    STR "minecraft:\name"
    .section __DATA,__blks
    .long so, n_state, \states, n_state, 0
    .short 0, 0
    .long 0, 0
    .space 10
    .short \be + 1
    .space 20
    .globl B_\name
    .globl S_\name
    .set B_\name, n_blk
    .set S_\name, n_state
    .set n_blk, n_blk + 1
    .set n_state, n_state + \states
.endm
.set n_state, 1
; block entity types of this stub
.globl _stub_betypes
.set BT_chest, 1
.set BT_trapped, 2
.set BT_barrel, 3
.set BT_furnace, 4
.set BT_blast, 5
.set BT_smoker, 6
.set BT_hopper, 7
.set BT_dispenser, 8
.set BT_dropper, 9
.set BT_sign, 10
.set BT_hsign, 11
.set BT_shulker, 12
BLOCK chest, BT_chest, 12           ; facing (north south west east) * 3 + type (single left right)
BLOCK furnace, BT_furnace, 2        ; lit (true false)
BLOCK blast_furnace, BT_blast, 2
BLOCK smoker, BT_smoker, 2
BLOCK hopper, BT_hopper, 10         ; enabled (true false) * 5 + facing (down north south west east)
BLOCK barrel, BT_barrel, 1
BLOCK dropper, BT_dropper, 1
BLOCK oak_sign, BT_sign, 1
BLOCK stone, -1, 1
BLOCK trapped_chest, BT_trapped, 12

.data
.p2align 3
secs:                               ; section number, start, end
.macro SEC n, a, sect
    .section __DATA,\sect
9:
    .data
    .quad \n, \a, 9b
.endm
    SEC SEC_STRINGS, strs, __strs
    SEC SEC_RECDATA, recd, __recd
    SEC SEC_RECIPES, recs, __recs
    SEC SEC_ITEMS, itms, __itms
    SEC SEC_TAGS, tags, __tags
    SEC SEC_TAGIDS, tids, __tids
    SEC SEC_BLOCKS, blks, __blks
    SEC SEC_ENCHANTS, ench, __ench
    .quad -1
betypes:
.macro BTN text
    .section __TEXT,__cstring,cstring_literals
9:  .asciz "minecraft:\text"
    .data
    .quad 9b
.endm
    BTN "none"
    BTN "chest"
    BTN "trapped_chest"
    BTN "barrel"
    BTN "furnace"
    BTN "blast_furnace"
    BTN "smoker"
    BTN "hopper"
    BTN "dispenser"
    BTN "dropper"
    BTN "sign"
    BTN "hanging_sign"
    BTN "shulker_box"
    .quad 0

FN _pack_open
    mov w0, #0
    ret
FN _pack_sec
    ADR x9, secs
1:  ldr x10, [x9], #24
    tbnz x10, #63, 3f
    cmp x10, w0, uxtw
    b.ne 1b
    ldp x0, x11, [x9, #-16]
    cbz x1, 2f
    sub x11, x11, x0
    str x11, [x1]
2:  ret
3:  cbz x1, 4f
    str xzr, [x1]
4:  mov x0, #0
    ret
FN _pack_str
    ADR x9, strs
    add x0, x9, w0, uxtw
    ret

; find(x0 cstr, x1 table, w2 stride, w3 count) -> index or -1; names are string offsets at the start
find:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    mov w23, #0
1:  cmp w23, w22
    b.hs 2f
    ldr w0, [x20]
    bl _pack_str
    mov x1, x19
    bl _strcmp
    cbz w0, 3f
    add x20, x20, x21
    add w23, w23, #1
    b 1b
2:  mov w23, #-1
3:  mov w0, w23
    LEAVE
FN _item_find
    ADR x1, itms
    mov w2, #IT_SIZE
    mov w3, #n_item
    b find
FN _blk_find
    ADR x1, blks
    mov w2, #BK_SIZE
    mov w3, #n_blk
    b find
FN _item_rec
    ADR x9, itms
    ubfiz x0, x0, #6, #32
    add x0, x9, x0
    ret

FN _tag_find
    ENTER
    mov w19, w0
    mov x20, x1
    ADR x21, tags
    mov w22, #0
1:  cmp w22, #n_tag
    b.hs 2f
    ldp w9, w0, [x21], #TG_SIZE
    cmp w9, w19
    b.ne 3f
    bl _pack_str
    mov x1, x20
    bl _strcmp
    cbz w0, 4f
3:  add w22, w22, #1
    b 1b
2:  mov w22, #-1
4:  mov w0, w22
    LEAVE
FN _tag_has
    tbnz w0, #31, 3f
    ADR x9, tags
    add x9, x9, w0, uxtw #4
    ldp w10, w11, [x9, #TG_FIRST]
    ADR x9, tids
    add x9, x9, x10, lsl #2
    mov w0, #0
1:  cbz w11, 2f
    ldr w10, [x9], #4
    sub w11, w11, #1
    cmp w10, w1
    b.ne 1b
    mov w0, #1
2:  ret
3:  mov w0, #0
    ret

; block entity types only
FN _reg_find
    ENTER
    mov x19, x1
    ADR x20, betypes
    mov w21, #0
1:  ldr x0, [x20], #8
    cbz x0, 2f
    mov x1, x19
    bl _strcmp
    cbz w0, 3f
    add w21, w21, #1
    b 1b
2:  mov w21, #-1
3:  mov w0, w21
    LEAVE
; block entity types, and one trim pattern
FN _reg_name
    ldrb w10, [x0, #10]
    cmp w10, #'t'
    b.eq 1f
    ADR x9, betypes
    ldr x0, [x9, w1, uxtw #3]
    ret
1:  CSTR x0, "minecraft:sentry"
    ret
FN _ent_find
    mov w0, #-1
    ret

; ---- states: stone and air are full or empty, the rest as in the BLOCK comments
FN _st_rec
    ; the block is found by its state range
    ADR x9, blks+BK_SIZE
    mov w10, #1
1:  cmp w10, #n_blk
    b.hs 2f
    ldp w11, w12, [x9, #BK_FIRST]
    sub w13, w0, w11
    cmp w13, w12
    b.lo 3f
    add x9, x9, #BK_SIZE
    add w10, w10, #1
    b 1b
2:  mov w10, #0
3:  ADR x9, recbuf
    ubfiz x11, x10, #6, #32         ; one record per block
    add x0, x9, x11
    strh w10, [x0, #ST_BLOCK]
    mov w12, #0
    cmp w10, #B_stone
    mov w13, #(SF_COLLIDES|SF_FULLCOLL|SF_OCCLUDES|SF_SOLIDRENDER)
    csel w12, w13, w12, eq
    str w12, [x0, #ST_FLAGS]
    cset w12, eq
    strb w12, [x0, #46]             ; stone is a redstone conductor
    ret
.zerofill __DATA,__bss,recbuf,64*16,4

; prop(w0 state, x1 name) -> x0 table of value names or 0, w1 value index, w2 stride, w3 values
prop:
    ENTER
    mov w19, w0
    mov x20, x1
    bl _st_rec
    ldrh w21, [x0, #ST_BLOCK]
    ADR x9, blks
    add x9, x9, x21, lsl #6
    ldr w10, [x9, #BK_FIRST]
    sub w22, w19, w10
    ADR x23, props
1:  ldr x0, [x23], #32
    cbz x0, 9f
    ldr w9, [x23, #-24]
    cmp w9, w21
    b.ne 1b
    mov x1, x20
    bl _strcmp
    cbnz w0, 1b
    ldp w2, w3, [x23, #-20]
    udiv w1, w22, w2
    udiv w9, w1, w3
    msub w1, w9, w3, w1
    ldr x0, [x23, #-8]
9:  LEAVE
.data
.p2align 3
.macro CS label, text
    .section __TEXT,__cstring,cstring_literals
\label: .asciz "\text"
    .data
.endm
    CS s_facing, "facing"
    CS s_type, "type"
    CS s_lit, "lit"
    CS s_enabled, "enabled"
    CS s_north, "north"
    CS s_south, "south"
    CS s_west, "west"
    CS s_east, "east"
    CS s_down, "down"
    CS s_true, "true"
    CS s_false, "false"
    CS s_single, "single"
    CS s_left, "left"
    CS s_right, "right"
v_facing: .quad s_north, s_south, s_west, s_east
v_hfacing: .quad s_down, s_north, s_south, s_west, s_east
v_bool: .quad s_true, s_false
v_type: .quad s_single, s_left, s_right
.macro PROP name, block, stride, n, vals
    .quad \name
    .long \block, \stride, \n, 0
    .quad \vals
.endm
props:
    PROP s_facing, B_chest, 3, 4, v_facing
    PROP s_type, B_chest, 1, 3, v_type
    PROP s_facing, B_trapped_chest, 3, 4, v_facing
    PROP s_type, B_trapped_chest, 1, 3, v_type
    PROP s_lit, B_furnace, 1, 2, v_bool
    PROP s_lit, B_blast_furnace, 1, 2, v_bool
    PROP s_lit, B_smoker, 1, 2, v_bool
    PROP s_enabled, B_hopper, 5, 2, v_bool
    PROP s_facing, B_hopper, 1, 5, v_hfacing
    .quad 0
.text
FN _st_get_str
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl prop
    cbz x0, 1f
    ldr x0, [x0, w1, uxtw #3]
1:  ldp x29, x30, [sp], #16
    ret
FN _st_get
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl prop
    cmp x0, #0
    csinv w0, w1, wzr, ne
    ldp x29, x30, [sp], #16
    ret
FN _st_with
    ENTER
    mov w19, w0
    mov x20, x2
    bl prop
    cbz x0, 9f
    mov x21, x0
    mov w22, w1
    mov w23, w2
    mov w24, w3
    mov w25, #0
1:  cmp w25, w24
    b.hs 9f
    ldr x0, [x21, w25, uxtw #3]
    mov x1, x20
    bl _strcmp
    cbz w0, 2f
    add w25, w25, #1
    b 1b
2:  sub w9, w25, w22
    madd w19, w9, w23, w19
9:  mov w0, w19
    LEAVE

