; A small hand-made data pack for t_command.s: the pack.s interface over the tables below. Included by
; the test instead of linking pack.s. Ids are this file's own. The language texts are written for the
; test, they are not the game's.
.include "parity.inc"

.section __TEXT,__const
Lpool: .byte 0
; ---------------------------------------------------------------- registries: name, ids, "" and at the end ""
Lregs:
.asciz "minecraft:block"
Lb0: .asciz "minecraft:air"
Lb1: .asciz "minecraft:stone"
Lb2: .asciz "minecraft:dirt"
Lb3: .asciz "minecraft:oak_stairs"
Lb4: .asciz "minecraft:chest"
Lb5: .asciz "minecraft:oak_log"
Lb6: .asciz "minecraft:redstone_wire"
Lb7: .asciz "minecraft:sculk_sensor"
Lb8: .asciz "minecraft:cake"
.asciz ""
.asciz "minecraft:item"
Li0: .asciz "minecraft:air"
Li1: .asciz "minecraft:stone"
Li2: .asciz "minecraft:diamond"
Li3: .asciz "minecraft:diamond_sword"
Li4: .asciz "minecraft:oak_log"
Li5: .asciz "minecraft:oak_planks"
.asciz ""
.asciz "minecraft:entity_type"
Le0: .asciz "minecraft:pig"
Le1: .asciz "minecraft:player"
Le2: .asciz "minecraft:zombie"
Le3: .asciz "minecraft:skeleton"
Le4: .asciz "minecraft:item"
Le5: .asciz "minecraft:cow"
.asciz ""
.asciz "minecraft:mob_effect"
Lf0: .asciz "minecraft:speed"
Lf1: .asciz "minecraft:slowness"
Lf2: .asciz "minecraft:instant_health"
.asciz ""
.asciz "minecraft:enchantment"
Ln0: .asciz "minecraft:sharpness"
Ln1: .asciz "minecraft:mending"
.asciz ""
.asciz "minecraft:worldgen/biome", "minecraft:desert", "minecraft:plains", "minecraft:ocean", ""
.asciz "minecraft:worldgen/structure", "minecraft:village_plains", "minecraft:mineshaft", ""
.asciz "minecraft:worldgen/template_pool", "minecraft:village/plains/town_centers", "minecraft:empty", ""
.asciz "minecraft:point_of_interest_type", "minecraft:home", ""
.asciz "minecraft:damage_type", "minecraft:generic", "minecraft:fall", "minecraft:magic", ""
.asciz "minecraft:attribute", "minecraft:max_health", "minecraft:scale", ""
.asciz "minecraft:world_clock", "minecraft:overworld", "minecraft:the_end", ""
.asciz "minecraft:timeline", "minecraft:day", "minecraft:moon", ""
.asciz "minecraft:sound_event", "minecraft:block.stone.break", "minecraft:entity.pig.ambient", "minecraft:ui.button.click", ""
.asciz "minecraft:loot_table", "minecraft:chests/simple_dungeon", "minecraft:chests/x", "minecraft:gameplay/fishing", ""
.asciz "minecraft:item_modifier", "a:b", ""
.asciz "minecraft:worldgen/feature", "minecraft:oak", ""
.asciz "minecraft:dialog", "minecraft:quick_actions", ""
.asciz "minecraft:predicate", "a:b", ""
.asciz "minecraft:slot_source", "a:b", ""
.asciz "minecraft:particle_type", "minecraft:flame", "minecraft:dust", "minecraft:block", ""
.asciz "minecraft:data_component_type", "minecraft:damage", "minecraft:max_damage", "minecraft:custom_name"
.asciz "minecraft:custom_data", "minecraft:lore", "minecraft:unbreakable", ""
.asciz "minecraft:data_component_predicate_type", "minecraft:damage", "minecraft:custom_data", ""
.asciz ""
; ---------------------------------------------------------------- strings of the records
Lp_facing: .asciz "facing"
Lp_half: .asciz "half"
Lp_water: .asciz "waterlogged"
Lp_axis: .asciz "axis"
Lp_north: .asciz "north"
Lp_power: .asciz "power"
Lp_bites: .asciz "bites"
Lv_south: .asciz "south"
Lv_west: .asciz "west"
Lv_east: .asciz "east"
Lv_top: .asciz "top"
Lv_bottom: .asciz "bottom"
Lv_true: .asciz "true"
Lv_false: .asciz "false"
Lv_x: .asciz "x"
Lv_y: .asciz "y"
Lv_z: .asciz "z"
Lv_up: .asciz "up"
Lv_side: .asciz "side"
Lv_none: .asciz "none"
Lv_0: .asciz "0"
Lv_1: .asciz "1"
Lv_2: .asciz "2"
Lv_3: .asciz "3"
Lt_logs: .asciz "minecraft:logs"
Lt_planks: .asciz "minecraft:planks"
Lt_skel: .asciz "minecraft:skeletons"
Lt_ocean: .asciz "minecraft:is_ocean"
Lt_village: .asciz "minecraft:worldgen/structure#minecraft:village"
Lk_stone: .asciz "block.minecraft.stone"
Lk_diamond: .asciz "item.minecraft.diamond"
Lk_air: .asciz "block.minecraft.air"
Lk_sword: .asciz "item.minecraft.diamond_sword"
Lk_log: .asciz "block.minecraft.oak_log"
Lk_planks: .asciz "block.minecraft.oak_planks"
Lk_sharp: .asciz "enchantment.minecraft.sharpness"
Lk_mend: .asciz "enchantment.minecraft.mending"

.macro S l
    .long \l - Lpool
.endm
.p2align 3
; BK: name, first state, count, default, first property, 20: properties
.macro BLK name, first, count, dflt, p0, np, be=0
    S \name
    .long \first, \count, \dflt, \p0
    .short \np
    .space 20
    .short \be
    .space BK_SIZE - 44
.endm
Lblocks:
    BLK Lb0, 0, 1, 0, 0, 0
    BLK Lb1, 1, 1, 1, 0, 0
    BLK Lb2, 2, 1, 2, 0, 0
    BLK Lb3, 3, 16, 6, 0, 3             ; facing 4, half 2, waterlogged 2
    BLK Lb4, 19, 4, 19, 3, 1, 1
    BLK Lb5, 23, 3, 24, 4, 1
    BLK Lb6, 26, 3, 28, 5, 1
    BLK Lb7, 29, 4, 29, 6, 1, 2
    BLK Lb8, 33, 4, 33, 7, 1
Lblocks_end:
.macro PROP name, n, stride, v0
    S \name
    .short \n, \stride
    .long \v0, 0
.endm
Lprops:
    PROP Lp_facing, 4, 4, 0
    PROP Lp_half, 2, 2, 4
    PROP Lp_water, 2, 1, 6
    PROP Lp_facing, 4, 1, 0
    PROP Lp_axis, 3, 1, 8
    PROP Lp_north, 3, 1, 11
    PROP Lp_power, 4, 1, 14
    PROP Lp_bites, 4, 1, 14
Lprops_end:
Lpvals:
    S Lp_north
    S Lv_south
    S Lv_west
    S Lv_east
    S Lv_top
    S Lv_bottom
    S Lv_true
    S Lv_false
    S Lv_x
    S Lv_y
    S Lv_z
    S Lv_up
    S Lv_side
    S Lv_none
    S Lv_0
    S Lv_1
    S Lv_2
    S Lv_3
Lpvals_end:
.macro ITM name, stack, key
    S \name
    .short 0, \stack
    .space IT_LANGKEY - 8
    S \key
    .space IT_SIZE - IT_LANGKEY - 4
.endm
Litems:
    ITM Li0, 64, Lk_air
    ITM Li1, 64, Lk_stone
    ITM Li2, 64, Lk_diamond
    ITM Li3, 1, Lk_sword
    ITM Li4, 64, Lk_log
    ITM Li5, 64, Lk_planks
Litems_end:
.macro ENTY name, flags
    S \name
    .space ET_FLAGS - 4
    .byte \flags
    .space ET_SIZE - ET_FLAGS - 1
.endm
Lents:
    ENTY Le0, 6
    ENTY Le1, 0
    ENTY Le2, 6
    ENTY Le3, 6
    ENTY Le4, 6
    ENTY Le5, 6
Lents_end:
.macro TAG reg, name, first, n
    .long \reg
    S \name
    .long \first, \n
.endm
Ltags:
    TAG 0, Lt_logs, 0, 1
    TAG 1, Lt_logs, 1, 1
    TAG 1, Lt_planks, 2, 1
    TAG 2, Lt_skel, 3, 1
    TAG 4, Lt_ocean, 4, 1
    TAG 7, Lt_village, 5, 1
Ltags_end:
Ltagids: .long 5, 4, 5, 3, 2, 0
Ltagids_end:
; effects: name, .., word in RECDATA with the instant flag
Leffects:
    S Lf0
    .space 8
    .long 1
    S Lf1
    .space 8
    .long 1
    S Lf2
    .space 8
    .long 2
Leffects_end:
Lrec: .long 0, 0, 1
Lrec_end:
; enchantments: names, then records
.macro ENCH max, key
    .long 1, \max
    .space 36
    S \key
    .space 16
.endm
Lench:
    S Ln0
    S Ln1
    ENCH 5, Lk_sharp
    ENCH 1, Lk_mend
Lench_end:
.section __DATA,__const
.p2align 3
.macro SECT n, a
    .quad \n, \a, \a\()_end - \a
.endm
Lsects:
    SECT SEC_BLOCKS, Lblocks
    SECT SEC_PROPS, Lprops
    SECT SEC_PVALS, Lpvals
    SECT SEC_ITEMS, Litems
    SECT SEC_ENTTYPES, Lents
    SECT SEC_TAGS, Ltags
    SECT SEC_TAGIDS, Ltagids
    SECT SEC_EFFECTS, Leffects
    SECT SEC_ENCHANTS, Lench
    SECT SEC_RECDATA, Lrec
    .quad -1, 0, 0

.text
; _pack_sec(w0 section, x1 u64* bytes) -> x0
FN _pack_sec
    adrp x9, Lsects@PAGE
    add x9, x9, Lsects@PAGEOFF
1:  ldp x10, x11, [x9], #16
    ldr x12, [x9], #8
    tbnz x10, #63, 2f
    cmp w10, w0
    b.ne 1b
2:  str x12, [x1]
    mov x0, x11
    ret
FN _pack_str
    adrp x9, Lpool@PAGE
    add x9, x9, Lpool@PAGEOFF
    add x0, x9, w0, uxtw
    ret
; func.s: _fn_pred(x0 name): the only predicate is a:b
FN _fn_pred
    ldrh w9, [x0]
    ldrb w10, [x0, #2]
    orr w9, w9, w10, lsl #16
    MOV32 w10, 0x623a61                 ; "a:b"
    cmp w9, w10
    cset x0, eq
    ret
; _reg_find(x0 registry, x1 name) -> w0 id or -1. _reg_name(x0 registry, w1 id) -> cstr or NULL
FN _reg_find
    ENTER
    mov x20, x1
    bl Lregat
    mov x19, x0
    mov w21, #0
    cbz x0, 8f
1:  ldrb w9, [x19]
    cbz w9, 8f
    mov x0, x19
    mov x1, x20
    bl _strcmp
    cbz w0, 9f
    mov x0, x19
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1
    add w21, w21, #1
    b 1b
8:  mov w21, #-1
9:  mov w0, w21
    LEAVE
FN _reg_name
    ENTER
    mov w20, w1
    bl Lregat
    mov x19, x0
    cbz x0, 9f
1:  ldrb w9, [x19]
    cbz w9, 8f
    cbz w20, 9f
    sub w20, w20, #1
    mov x0, x19
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1
    b 1b
8:  mov x19, #0
9:  mov x0, x19
    LEAVE
; Lregat(x0 registry) -> x0 its first id or NULL
Lregat:
    ENTER
    mov x20, x0
    adrp x19, Lregs@PAGE
    add x19, x19, Lregs@PAGEOFF
1:  ldrb w9, [x19]
    cbz w9, 8f
    mov x0, x19
    mov x1, x20
    bl _strcmp
    mov w21, w0
2:  mov x0, x19                         ; over the name
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1
    cbz w21, 9f
    ldrb w9, [x19]
    cbnz w9, 2b
    add x19, x19, #1
    b 1b
8:  mov x19, #0
9:  mov x0, x19
    LEAVE
.macro FIND f, reg
FN \f
    mov x1, x0
    CSTR x0, "\reg"
    b _reg_find
.endm
    FIND _blk_find, "minecraft:block"
    FIND _item_find, "minecraft:item"
    FIND _ent_find, "minecraft:entity_type"
    FIND _eff_find, "minecraft:mob_effect"
    FIND _ench_find, "minecraft:enchantment"
    FIND _snd_find, "minecraft:sound_event"
; _item_rec(w0) -> x0 IT*
FN _item_rec
    adrp x9, Litems@PAGE
    add x9, x9, Litems@PAGEOFF
    mov w10, #IT_SIZE
    umaddl x0, w0, w10, x9
    ret
; _st_with(w0 state, x1 property, x2 value) -> w0
FN _st_with
    ENTER
    mov w19, w0
    mov x20, x1
    mov x21, x2
    adrp x22, Lblocks@PAGE
    add x22, x22, Lblocks@PAGEOFF
1:  ldp w9, w10, [x22, #BK_FIRST]
    sub w23, w19, w9                    ; which of its states
    cmp w23, w10
    b.lo 2f
    add x22, x22, #BK_SIZE
    b 1b
2:  ldrh w24, [x22, #BK_NPROPS]
    ldr w9, [x22, #BK_PROP0]
    adrp x25, Lprops@PAGE
    add x25, x25, Lprops@PAGEOFF
    add x25, x25, w9, uxtw #4
3:  cbz w24, 8f
    sub w24, w24, #1
    ldr w0, [x25]
    bl _pack_str
    mov x1, x20
    bl _strcmp
    cbz w0, 4f
    add x25, x25, #PR_SIZE
    b 3b
4:  mov w26, #0
5:  ldrh w9, [x25, #PR_NVALS]
    cmp w26, w9
    b.hs 8f
    ldr w9, [x25, #PR_VAL0]
    add w9, w9, w26
    adrp x10, Lpvals@PAGE
    add x10, x10, Lpvals@PAGEOFF
    ldr w0, [x10, w9, uxtw #2]
    bl _pack_str
    mov x1, x21
    bl _strcmp
    cbz w0, 6f
    add w26, w26, #1
    b 5b
6:  ldrh w9, [x25, #PR_NVALS]
    ldrh w10, [x25, #PR_STRIDE]
    udiv w11, w23, w10
    udiv w12, w11, w9
    msub w12, w12, w9, w11              ; its value now
    sub w12, w26, w12
    madd w0, w12, w10, w19
    LEAVE
8:  mov w0, w19
    LEAVE
; _st_get_str(w0 state, x1 property) -> x0 its value or NULL
FN _st_get_str
    ENTER
    mov w19, w0
    mov x20, x1
    bl Lstblk
    ldr w9, [x0, #BK_FIRST]
    sub w23, w19, w9
    ldrh w24, [x0, #BK_NPROPS]
    ldr w9, [x0, #BK_PROP0]
    adrp x25, Lprops@PAGE
    add x25, x25, Lprops@PAGEOFF
    add x25, x25, w9, uxtw #4
1:  cbz w24, 8f
    sub w24, w24, #1
    ldr w0, [x25]
    bl _pack_str
    mov x1, x20
    bl _strcmp
    cbz w0, 2f
    add x25, x25, #PR_SIZE
    b 1b
2:  ldrh w9, [x25, #PR_NVALS]
    ldrh w10, [x25, #PR_STRIDE]
    udiv w11, w23, w10
    udiv w12, w11, w9
    msub w12, w12, w9, w11
    ldr w9, [x25, #PR_VAL0]
    add w9, w9, w12
    adrp x10, Lpvals@PAGE
    add x10, x10, Lpvals@PAGEOFF
    ldr w0, [x10, w9, uxtw #2]
    bl _pack_str
    LEAVE
8:  mov x0, #0
    LEAVE
; Lstblk(w0 state) -> x0 BK*, w1 block
Lstblk:
    adrp x9, Lblocks@PAGE
    add x9, x9, Lblocks@PAGEOFF
    mov w1, #0
1:  ldp w10, w11, [x9, #BK_FIRST]
    sub w10, w0, w10
    cmp w10, w11
    b.lo 2f
    add x9, x9, #BK_SIZE
    add w1, w1, #1
    b 1b
2:  mov x0, x9
    ret
; _st_rec(w0 state) -> x0 a record with the block and the flags
FN _st_rec
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lstblk
    adrp x9, Lstrecs@PAGE
    add x9, x9, Lstrecs@PAGEOFF
    mov w10, #ST_SIZE
    umaddl x0, w1, w10, x9
    ldp x29, x30, [sp], #16
    ret
.section __TEXT,__const
.p2align 3
.macro STR_ b, f
    .short \b, 0
    .long \f
    .space ST_SIZE - 8
.endm
Lstrecs:
    STR_ 0, SF_AIR
    STR_ 1, SF_FULLCOLL | SF_SOLIDRENDER
    STR_ 2, SF_FULLCOLL | SF_SOLIDRENDER
    STR_ 3, 0
    STR_ 4, SF_BLOCKENT
    STR_ 5, SF_FULLCOLL | SF_SOLIDRENDER
    STR_ 6, 0
    STR_ 7, SF_BLOCKENT
    STR_ 8, 0
.text
FN _biome_find
    mov x1, x0
    CSTR x0, "minecraft:worldgen/biome"
    b _reg_find
; _tag_find(w0 registry number, x1 name) -> w0 index or -1. _tag_has(w0 tag, w1 id) -> w0
FN _tag_find
    ENTER
    mov w19, w0
    mov x20, x1
    adrp x21, Ltags@PAGE
    add x21, x21, Ltags@PAGEOFF
    mov w22, #0
1:  cmp w22, #6
    b.hs 8f
    ldp w9, w0, [x21], #TG_SIZE
    cmp w9, w19
    b.ne 2f
    bl _pack_str
    mov x1, x20
    bl _strcmp
    cbz w0, 9f
2:  add w22, w22, #1
    b 1b
8:  mov w22, #-1
9:  mov w0, w22
    LEAVE
FN _tag_has
    tbnz w0, #31, 8f
    adrp x9, Ltags@PAGE
    add x9, x9, Ltags@PAGEOFF
    add x9, x9, w0, uxtw #4
    ldp w10, w11, [x9, #TG_FIRST]
    adrp x9, Ltagids@PAGE
    add x9, x9, Ltagids@PAGEOFF
    add x9, x9, w10, uxtw #2
1:  cbz w11, 8f
    ldr w10, [x9], #4
    sub w11, w11, #1
    cmp w10, w1
    b.ne 1b
    mov w0, #1
    ret
8:  mov w0, #0
    ret
; _lang_get(x0 key) -> cstr or NULL
.section __TEXT,__const
Llang:
.asciz "block.minecraft.stone", "Rock", "item.minecraft.diamond", "Gem", "enchantment.minecraft.sharpness", "Edge", "enchantment.minecraft.mending", "Fixing"
.asciz "t.none", "plain", "t.one", "one %s.", "t.two", "%s then %s", "t.swap", "%2$s before %1$s"
.asciz "t.percent", "100%% of %s", "t.bad", "50% off %s", "t.short", "%s and %s"
.asciz "command.context.here", "<--[HERE]", "command.context.parse_error", "%s at position %s: %s"
.asciz "parsing.int.expected", "A whole number is needed", "argument.integer.low", "At least %s, not %s"
.asciz "chat.square_brackets", "[%s]"
.asciz ""
.text
FN _lang_get
    ENTER
    mov x20, x0
    adrp x19, Llang@PAGE
    add x19, x19, Llang@PAGEOFF
1:  ldrb w9, [x19]
    cbz w9, 8f
    mov x0, x19
    mov x1, x20
    bl _strcmp
    mov w21, w0
    mov x0, x19
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1
    cbz w21, 9f
    mov x0, x19
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1
    b 1b
8:  mov x19, #0
9:  mov x0, x19
    LEAVE
