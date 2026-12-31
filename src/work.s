; The rules behind the workstations. menu.s knows slots and clicks; what a station's slots take, what comes
; out, what it costs and what a button does is here. menu.s calls in through the table _menu_work (WM_*),
; which _work_init fills, so menus without stations need nothing of this file. Main thread only.
; Ported from reference/horizon: crates/horizon-client/src/stations.rs, menu.rs, game/blocks/stations.rs.
;
; Exports
;   _work_init(VT*, u8 *kinds) -> 0, or -1 when the pack lacks something. After _pack_open. kinds[block] becomes
;       MK_* + 1 for the blocks that open a station; the array may be 0
;   _work_enter(): a world is entered: a new player's offers. Loading the player follows
;   _work_action(MN*, w1 UA_BUTTON, UA_NAME or UA_BEACON, x2, x3) -> 1 when the station took it, else 0
;   _work_wv: the WV the screens read (ui.inc)
;   _work_ench_costs, _work_ench_list, _work_ench_offers, _work_ench_apply, _work_edit: see there
; A station's stacks are in MN_CRAFT: 0 the result, from 1 on the inputs in slot order. For a menu of a server
; they are where the caller has them, and nothing is computed here.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "ui.inc"
.include "stats.inc"
.include "advance.inc"

; menu.s: slot kinds and the table's entries. The same numbers are in menu.s.
.set SLK_WORK, 7                ; an input, MS_ARG = WR_*
.set SLK_WORKOUT, 8             ; a result, MS_ARG = WO_* bits
.set WO_SPLIT, 1                ; it can be taken in parts (loom)
.set WO_NOALL, 2                ; a double click does not collect from it
.set WO_DROP, 4                 ; what a quick move leaves over falls
.set WM_OPEN, 0                 ; fn(MN*, SK *a or 0, w2 n) -> 1 when the kind's slots are laid out
.set WM_PLACE, 8                ; fn(MN*, const MS*, const SK*) -> may the input take it
.set WM_PICKUP, 16              ; fn(MN*, const MS*) -> may the result be taken
.set WM_MAX, 24                 ; fn(MN*, const MS*, const SK*) -> how many of it the input holds
.set WM_CHANGED, 32             ; fn(MN*, const MS*): a station slot's stack changed
.set WM_TAKE, 40                ; fn(MN*, const MS*): something was taken from the result
.set WM_QUICK, 48               ; fn(MN*, w1 slot, SK *moving) -> w0 0 no, 1 move to [w1, w2), w3 backwards; 2 done
.set WM_CLOSE, 56               ; fn(MN*)
.set WM_SYNC, 64                ; fn(MN*): every tick
.set WM_BYTES, 72

; WR_*: what an input takes
.set WR_ENCHANT, 0              ; anything, one
.set WR_LAPIS, 1
.set WR_ANY, 2
.set WR_GRIND, 3                ; enchanted, or with durability
.set WR_SMITH, 4                ; 4 to 6: template, base, addition
.set WR_CUT, 7                  ; anything
.set WR_BANNER, 8
.set WR_DYE, 9
.set WR_PATTERN, 10
.set WR_MAP, 11
.set WR_MAPEXTRA, 12            ; paper, an empty map, a glass pane
.set WR_PAYMENT, 13             ; the beacon's, one
.set WR_BOTTLE, 14              ; the brewing stand's, one each
.set WR_REAGENT, 15
.set WR_BREWFUEL, 16

; nbt.s layouts
.set TAG_INT, 3
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set NW_BUF, 0
.set NW_LEN, 8
.set NW_SIZE, 32
.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set NV_SIZE, 48
.set NI_SIZE, 32

; SEC_ENCHANTS: u32 name[n], then n records
.set EH_WEIGHT, 0
.set EH_MAX, 4
.set EH_MINBASE, 8
.set EH_MINPER, 12
.set EH_MAXBASE, 16
.set EH_MAXPER, 20
.set EH_ANVIL, 24
.set EH_ITEMS, 32               ; ingredient words
.set EH_PRIMARY, 36
.set EH_EXCL, 40
.set EH_SIZE, 64
.set EH_STRIDE, 68
.set MAXENCH, 64                ; a list of {u32 enchantment, i32 level}

; ED: one change of _work_edit
.set ED_KEY, 0                  ; cstr
.set ED_PTR, 8                  ; the value's bytes
.set ED_LEN, 16
.set ED_TYPE, 24                ; u32 its NBT type, 0 = take the component away
.set ED_SIZE, 32

.set K_VT, 0
.set K_ENCH, 8                  ; records
.set K_ENCHNAMES, 16
.set K_TAGS, 24
.set K_TAGIDS, 32
.set K_RECDATA, 40
.set K_TABLE, 48                ; u32[] what the table offers, in vanilla's order
.set K_NTABLE, 56
.set K_NENCH, 60
.set K_BOOK, 64
.set K_EBOOK, 68
.set K_LAPIS, 72
.set K_SHELF, 76                ; block tags
.set K_THROUGH, 80
.set K_SNDENCH, 84
.set K_ANVONLY, 88              ; the anvil only gives a name
.set K_ANVREPAIR, 92            ; how much material it uses
.set K_ANVNAMED, 96             ; the player said a name: anvname
.set K_ANVNEXT, 100             ; states of the chipped and the damaged anvil
.set K_ANVILS, 108              ; u32[3] blocks
.set K_CURSE, 120               ; enchantment tag
.set K_SOUNDED, 124             ; a taking sound was played this tick
.set K_CUTINPUT, 128            ; the item the stonecutter's list is for
.set K_SNDCUT, 132
.set K_SNDLOOM, 136
.set K_SNDCARTO, 140
.set K_DYES, 144                ; item tags
.set K_EXTENDABLE, 148
.set K_PATTERNS, 152
.set K_PAYMENTS, 156
.set K_MAP, 160
.set K_PANE, 164
.set K_PAPER, 168
.set K_POWERS, 172              ; u32[6] the beacon's effects, in the order of their levels
.set K_STAND, 196               ; the brewing stand's block
.set K_RECS, 200                ; the recipes
.set K_BREWS, 208               ; from the first of the brewing ones to behind the last
.set K_BOTTLE, 224
.set K_POTIONS, 228             ; tag: what may stand in it besides
.set K_PL, 240                  ; PL*
.set K_BASE, 248                ; tag: what a beacon's pyramid is made of
.set K_BEDROCK, 252             ; block
.set K_SNDBEACON, 256           ; u32[4] ambient, activate, deactivate, power_select
.set K_SNDPICK, 272             ; u32[2] a recipe of the stonecutter, a pattern of the loom is chosen
.set K_BYTES, 288
.set IT_BREWFUEL, 58            ; u8 of an item: PARITY-pack.md
.zerofill __DATA,__bss,wk,K_BYTES,4
.zerofill __DATA,__bss,wbeam,65536,3    ; by block id: the colour it gives a beacon's beam, DyeColor + 1
.globl _work_wv
.zerofill __DATA,__common,_work_wv,WV_SIZE,3

.macro ISEMPTY sk               ; Z set when the stack is empty. Clobbers w9, w10.
    ldp w9, w10, [\sk, #SK_ITEM]
    cmp w10, #0
    ccmp w9, #0, #4, gt
.endm
.macro INPUT d, mn, i           ; the station's input i, from 0
    ldr \d, [\mn, #MN_SLOTS+(\i)*MS_SIZE+MS_STACK]
.endm

; ---------------------------------------------------------------- set up

.macro FINDITEM name, at
    CSTR x0, "\name"
    bl _item_find
    str w0, [x19, #\at]
    orr w20, w20, w0
.endm
.macro FINDTAG reg, name, at
    mov w0, #\reg
    CSTR x1, "\name"
    bl _tag_find
    str w0, [x19, #\at]
    orr w20, w20, w0
.endm
    .p2align 2
Lpowers:
    .irp n, 1, 2, 3, 4, 5, 6
    .long 1\n\()f-Lpowers
    .endr
11: .asciz "minecraft:speed"
12: .asciz "minecraft:haste"
13: .asciz "minecraft:resistance"
14: .asciz "minecraft:jump_boost"
15: .asciz "minecraft:strength"
16: .asciz "minecraft:regeneration"
    .p2align 2
FN _work_init
    ENTER 16
    ADR x19, wk
    str x0, [x19, #K_VT]
    mov x21, x1
    mov w20, #0                     ; negative once something is missing
    mov w0, #SEC_ENCHANTS
    mov x1, sp
    bl _pack_sec
    cbz x0, 8f
    ldr x9, [sp]
    mov w10, #EH_STRIDE
    udiv x9, x9, x10
    str x0, [x19, #K_ENCHNAMES]
    str w9, [x19, #K_NENCH]
    add x0, x0, x9, lsl #2
    str x0, [x19, #K_ENCH]
    mov w0, #SEC_TAGS
    mov x1, #0
    bl _pack_sec
    str x0, [x19, #K_TAGS]
    mov w0, #SEC_TAGIDS
    mov x1, #0
    bl _pack_sec
    str x0, [x19, #K_TAGIDS]
    mov w0, #SEC_RECDATA
    mov x1, #0
    bl _pack_sec
    str x0, [x19, #K_RECDATA]
    cbz x0, 8f
    FINDITEM "minecraft:book", K_BOOK
    FINDITEM "minecraft:enchanted_book", K_EBOOK
    FINDITEM "minecraft:lapis_lazuli", K_LAPIS
    CSTR x0, "minecraft:block.enchantment_table.use"
    bl _snd_find
    str w0, [x19, #K_SNDENCH]
    mov w0, #0
    CSTR x1, "minecraft:enchantment_power_provider"
    bl _tag_find
    str w0, [x19, #K_SHELF]
    mov w0, #0
    CSTR x1, "minecraft:enchantment_power_transmitter"
    bl _tag_find
    str w0, [x19, #K_THROUGH]
    mov w0, #6
    CSTR x1, "minecraft:in_enchanting_table"
    bl _tag_find
    orr w20, w20, w0
    tbnz w20, #31, 8f
    bl Ltagorder
    str x0, [x19, #K_TABLE]
    str w1, [x19, #K_NTABLE]

    FINDITEM "minecraft:map", K_MAP
    FINDITEM "minecraft:glass_pane", K_PANE
    FINDITEM "minecraft:paper", K_PAPER
    FINDTAG 6, "minecraft:curse", K_CURSE
    FINDTAG 1, "minecraft:loom_dyes", K_DYES
    FINDTAG 1, "minecraft:loom_patterns", K_PATTERNS
    FINDTAG 1, "minecraft:extendable_maps", K_EXTENDABLE
    FINDTAG 1, "minecraft:beacon_payment_items", K_PAYMENTS
    .irp n, 0, 1, 2, 3, 4, 5
    adr x9, Lpowers
    ldr w0, [x9, #4*\n]
    add x0, x9, w0, sxtw
    bl _eff_find
    str w0, [x19, #K_POWERS+4*\n]
    orr w20, w20, w0
    .endr
    tbnz w20, #31, 8f
    CSTR x0, "minecraft:ui.stonecutter.take_result"
    bl _snd_find
    str w0, [x19, #K_SNDCUT]
    CSTR x0, "minecraft:ui.loom.take_result"
    bl _snd_find
    str w0, [x19, #K_SNDLOOM]
    CSTR x0, "minecraft:ui.cartography_table.take_result"
    bl _snd_find
    str w0, [x19, #K_SNDCARTO]
    CSTR x0, "minecraft:ui.stonecutter.select_recipe"
    bl _snd_find
    str w0, [x19, #K_SNDPICK]
    CSTR x0, "minecraft:ui.loom.select_pattern"
    bl _snd_find
    str w0, [x19, #K_SNDPICK+4]
    bl _bdl_init                    ; bundle.s

    CSTR x0, "minecraft:chipped_anvil"
    bl _st_find
    str w0, [x19, #K_ANVNEXT]
    CSTR x0, "minecraft:damaged_anvil"
    bl _st_find
    str w0, [x19, #K_ANVNEXT+4]
    CSTR x0, "minecraft:anvil"
    bl _blk_find
    str w0, [x19, #K_ANVILS]
    CSTR x0, "minecraft:chipped_anvil"
    bl _blk_find
    str w0, [x19, #K_ANVILS+4]
    CSTR x0, "minecraft:damaged_anvil"
    bl _blk_find
    str w0, [x19, #K_ANVILS+8]
    tbnz w0, #31, 8f

    FINDITEM "minecraft:glass_bottle", K_BOTTLE
    FINDTAG 1, "minecraft:brewing_potion_inputs", K_POTIONS
    CSTR x0, "minecraft:brewing_stand"
    bl _blk_find
    str w0, [x19, #K_STAND]
    orr w20, w20, w0
    tbnz w20, #31, 8f
    mov w0, #SEC_RECIPES
    mov x1, sp
    bl _pack_sec
    cbz x0, 8f
    str x0, [x19, #K_RECS]
    ldr x10, [sp]
    add x10, x10, x0
    mov x11, #0                     ; the first
    mov x12, x0                     ; behind the last
4:  ldrb w9, [x0, #RC_TYPE]
    cmp w9, #RT_BREWING
    b.ne 5f
    cmp x11, #0
    csel x11, x0, x11, eq
    add x12, x0, #RC_SIZE
5:  add x0, x0, #RC_SIZE
    cmp x0, x10
    b.lo 4b
    cmp x11, #0
    csel x11, x12, x11, eq
    stp x11, x12, [x19, #K_BREWS]
    ADR x9, _be_brew_fn             ; what blockent.s asks
    ADR x10, Lbrew_tick
    str x10, [x9]
    ADR x9, _be_brew_accepts_fn
    ADR x10, Lbrew_accepts
    str x10, [x9]

    FINDTAG 0, "minecraft:beacon_base_blocks", K_BASE
    CSTR x0, "minecraft:bedrock"
    bl _blk_find
    str w0, [x19, #K_BEDROCK]
    orr w20, w20, w0
    tbnz w20, #31, 8f
    adr x22, Lbeacon_sounds
    add x23, x19, #K_SNDBEACON
6:  mov x0, x22
    bl _snd_find
    str w0, [x23], #4
    mov x0, x22
    bl _strlen
    add x22, x22, x0
    ldrb w9, [x22, #1]!
    cbnz w9, 6b
    bl Lbeam_init
    ADR x9, _be_beacon_fn
    ADR x10, Lbeacon_tick
    str x10, [x9]

    cbz x21, 3f
    ADR x22, Lstations
2:  ldrb w23, [x22], #1
    cbz w23, 3f
    mov x0, x22
    bl _blk_find
    tbnz w0, #31, 8f
    strb w23, [x21, w0, uxtw]
    mov x0, x22
    bl _strlen
    add x22, x22, x0
    add x22, x22, #1
    b 2b
3:  ADR x9, _menu_work
    ADR x10, Lhooks
    mov w11, #0
1:  ldr w12, [x10, x11, lsl #2]
    add x12, x10, w12, sxtw
    str x12, [x9, x11, lsl #3]
    add w11, w11, #1
    cmp w11, #WM_BYTES/8
    b.lo 1b
    mov w0, #0
    b 9f
8:  mov w0, #-1
9:  LEAVE
    .p2align 2
Lhooks:
    .long Lh_open-Lhooks, Lh_place-Lhooks, Lh_pickup-Lhooks, Lh_max-Lhooks, Lh_changed-Lhooks
    .long Lh_take-Lhooks, Lh_quick-Lhooks, Lh_close-Lhooks, Lh_sync-Lhooks

.section __TEXT,__const
Lstations:
.macro STATION kind, block
    .byte \kind+1
    .asciz "minecraft:\block"
.endm
    STATION MK_ENCHANT, enchanting_table
    STATION MK_ANVIL, anvil
    STATION MK_ANVIL, chipped_anvil
    STATION MK_ANVIL, damaged_anvil
    STATION MK_STONECUTTER, stonecutter
    STATION MK_GRINDSTONE, grindstone
    STATION MK_SMITHING, smithing_table
    STATION MK_LOOM, loom
    STATION MK_CARTOGRAPHY, cartography_table
    STATION MK_BREWING, brewing_stand
    STATION MK_BEACON, beacon
    .byte 0
.text
.p2align 2

; _work_enter(PL*): a world is entered
FN _work_enter
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, wk
    str x0, [x9, #K_PL]
    bl _vit_random
    bl _lr_int
    str w0, [sp, #-16]!
    bl _vit_xpseed
    ldr w9, [sp], #16
    str w9, [x0]
    ldp x29, x30, [sp], #16
    ret

; tagorder(w0 tag) -> x0 its members in vanilla's order, w1 how many. Leaf.
Ltagorder:
    ADR x9, wk
    ldr x10, [x9, #K_RECDATA]
    ldr w11, [x10, #8]              ; directory {n, n x index}, 0 where ascending is the order
    cbz w11, 1f
    add x11, x10, w11, uxtw #2
    ldr w12, [x11], #4
    cmp w0, w12
    b.hs 1f
    ldr w11, [x11, w0, uxtw #2]
    cbz w11, 1f
    add x0, x10, w11, uxtw #2
    ldr w1, [x0], #4
    ret
1:  ldr x10, [x9, #K_TAGS]
    add x10, x10, w0, uxtw #4
    ldp w11, w1, [x10, #TG_FIRST]
    ldr x10, [x9, #K_TAGIDS]
    add x0, x10, w11, uxtw #2
    ret

; inword(w0 id, w1 ingredient word) -> 1 or 0. Leaf, x9-x12.
Linword:
    cbz w1, 8f
    ADR x9, wk
    tbnz w1, #31, 1f
    ldr x10, [x9, #K_RECDATA]
    add x10, x10, w1, uxtw #2
    ldr w11, [x10], #4
    b 2f
1:  and w1, w1, #0x7fffffff
    ldr x10, [x9, #K_TAGS]
    add x10, x10, w1, uxtw #4
    ldp w12, w11, [x10, #TG_FIRST]
    ldr x10, [x9, #K_TAGIDS]
    add x10, x10, w12, uxtw #2
2:  cbz w11, 8f
    ldr w12, [x10], #4
    cmp w12, w0
    b.eq 4f
    sub w11, w11, #1
    b 2b
4:  mov w0, #1
    ret
8:  mov w0, #0
    ret

; ench(w0 enchantment) -> x0 its record. Leaf, x9.
Lench:
    ADR x9, wk
    ldr x9, [x9, #K_ENCH]
    ubfiz x0, x0, #6, #32
    add x0, x9, x0
    ret

; ---------------------------------------------------------------- components

; _work_edit(SK*, const ED*, w2 n): sets and takes away components. The rest and the damage stay.
FN _work_edit
    ENTER 160
    ; [sp] NW, [sp,#32] NI, [sp,#64] NV, [sp,#112] NV of the root
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    ldr x9, [x19, #SK_COMP]
    cbz x9, 4f
    add x0, sp, #112
    add x1, x9, #CM_BYTES
    ldr w2, [x9, #CM_LEN]
    bl _nbtr_root
    cbz w0, 4f
    add x0, sp, #32
    add x1, sp, #112
    bl _nbtr_iter
1:  add x0, sp, #32
    add x1, sp, #64
    bl _nbtr_next
    cbz w0, 4f
    mov w22, #0
2:  cmp w22, w21
    b.hs 3f
    ubfiz x9, x22, #5, #32
    add w22, w22, #1
    ldr x23, [x20, x9]
    mov x0, x23
    bl _strlen
    ldr w9, [sp, #64+NV_KEYLEN]
    cmp w0, w9
    b.ne 2b
    mov x2, x0
    mov x0, x23
    ldr x1, [sp, #64+NV_KEY]
    bl _memcmp
    cbz w0, 1b
    b 2b
3:  ldr x1, [sp, #64+NV_KEY]        ; the whole entry: type, key length, key, value
    sub x1, x1, #3
    ldr x2, [sp, #64+NV_END]
    sub x2, x2, x1
    mov x0, sp
    bl _nbtw_raw
    b 1b
4:  cbz w21, 5f
    sub w21, w21, #1
    ldr w22, [x20, #ED_TYPE]
    cbz w22, 6f
    mov x0, sp
    mov x1, #0
    mov w2, w22
    bl _nbtw_byte
    ldr x0, [x20, #ED_KEY]
    bl _strlen
    mov x22, x0
    mov x2, x0
    mov x0, sp
    mov x1, #0
    bl _nbtw_short
    mov x0, sp
    ldr x1, [x20, #ED_KEY]
    mov x2, x22
    bl _nbtw_raw
    mov x0, sp
    ldp x1, x2, [x20, #ED_PTR]
    bl _nbtw_raw
6:  add x20, x20, #ED_SIZE
    b 4b
5:  mov x0, sp
    bl _nbtw_end
    add x0, sp, #112
    ldp x1, x2, [sp, #NW_BUF]
    bl _nbtr_root
    cbz w0, 7f
    ldr w22, [x19, #SK_DAMAGE]
    mov x0, x19
    add x1, sp, #112
    bl _item_comp_set
    str w22, [x19, #SK_DAMAGE]
7:  mov x0, sp
    bl _nbtw_free
    LEAVE

; has(const SK*, cstr key) -> 1 if its patch has that key
Lhas:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    add x2, sp, #16
    bl _item_comp_get
    cmp w0, #0
    cset w0, ne
    ldp x29, x30, [sp], #64
    ret

; ench_read(const SK*, cstr key, x2 {u32, i32}[MAXENCH] out) -> how many enchantments the component has.
; Those the pack does not know are left out.
Lench_read:
    ENTER 224
    ; [sp] NI, [sp,#32] NV, [sp,#80] name
    mov x19, x2
    mov w20, #0
    add x2, sp, #32
    bl _item_comp_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    mov x0, sp
    add x1, sp, #32
    bl _nbtr_iter
1:  mov x0, sp
    add x1, sp, #32
    bl _nbtr_next
    cbz w0, 9f
    ldr w21, [sp, #32+NV_KEYLEN]
    cmp w21, #127
    b.hi 1b
    add x0, sp, #80
    ldr x1, [sp, #32+NV_KEY]
    mov x2, x21
    bl _memcpy
    add x0, sp, #80
    strb wzr, [x0, x21]
    bl _ench_find
    tbnz w0, #31, 1b
    mov w21, w0
    add x0, sp, #32
    bl _nbtr_int
    cmp w0, #0
    b.le 1b
    add x9, x19, w20, uxtw #3
    stp w21, w0, [x9]
    add w20, w20, #1
    cmp w20, #MAXENCH
    b.lo 1b
9:  mov w0, w20
    LEAVE

; ench_write(SK*, cstr "!key", const {u32, i32} *list, w3 n): the component key, or none when n is 0
Lench_write:
    ENTER 96
    ; [sp] ED[2], [sp,#64] NW
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    mov w23, w3
    add x0, sp, #64
    bl _nbtw_init
1:  cbz w22, 2f
    ldp w0, w24, [x21], #8
    sub w22, w22, #1
    ADR x9, wk
    ldr x9, [x9, #K_ENCHNAMES]
    ldr w0, [x9, w0, uxtw #2]
    bl _pack_str
    mov x1, x0
    add x0, sp, #64
    sxtw x2, w24
    bl _nbtw_int
    b 1b
2:  add x0, sp, #64
    bl _nbtw_end
    add x9, x20, #1                 ; the key itself, then its removal
    ldp x10, x11, [sp, #64+NW_BUF]
    stp x9, x10, [sp]
    cmp w23, #0
    mov w12, #TAG_COMPOUND
    csel w12, w12, wzr, ne
    stp x11, x12, [sp, #ED_LEN]
    stp x20, xzr, [sp, #ED_SIZE]
    stp xzr, xzr, [sp, #ED_SIZE+ED_LEN]
    mov x0, x19
    mov x1, sp
    mov w2, #2
    bl _work_edit
    add x0, sp, #64
    bl _nbtw_free
    LEAVE

; ---------------------------------------------------------------- enchanting: rules

; enchval(const SK*) -> how well it takes enchantments, 0 = not at all
Lenchval:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str x0, [sp, #16]
    ldr x9, [x0, #SK_COMP]
    cbz x9, 2f
    CSTR x1, "!minecraft:enchantable"
    add x2, sp, #32
    bl _item_comp_get
    cbnz w0, 8f
    ldr x0, [sp, #16]
    CSTR x1, "minecraft:enchantable"
    add x2, sp, #32
    bl _item_comp_get
    cmp w0, #TAG_COMPOUND
    b.ne 2f
    add x0, sp, #32
    mov x1, x0
    CSTR x2, "value"
    bl _nbtr_get
    cbz w0, 8f
    add x0, sp, #32
    bl _nbtr_int
    b 9f
2:  ldr x0, [sp, #16]
    ldr w0, [x0, #SK_ITEM]
    bl _item_rec
    ldrh w0, [x0, #IT_ENCHVAL]
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #80
    ret

; _work_enchantable(const SK*) -> 1 if the table has offers for it: stations.rs is_enchantable
FN _work_enchantable
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ISEMPTY x0
    b.eq 8f
    bl Lenchval
    cmp w0, #0
    b.le 8f
    ldr x0, [sp, #16]
    bl _item_enchanted
    cbnz w0, 8f
    ldr x0, [sp, #16]
    CSTR x1, "!minecraft:enchantments"
    bl Lhas
    eor w0, w0, #1
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #32
    ret

; _work_ench_costs(w0 seed, w1 bookshelves, const SK*, i32 out[3]): what each offer asks for, 0 = no offer.
; EnchantmentHelper.getEnchantmentCost: one random for all three.
FN _work_ench_costs
    ENTER 32
    mov w20, w1
    mov x21, x2
    mov x22, x3
    sxtw x1, w0
    mov x0, sp
    bl _lr_seed
    str xzr, [x22]
    str wzr, [x22, #8]
    mov x0, x21
    bl _work_enchantable
    cbz w0, 9f
    cmp w20, #15
    mov w9, #15
    csel w20, w20, w9, lt
    mov w23, #0
1:  mov x0, sp
    mov w1, #8
    bl _lr_bound
    add w24, w0, #1
    add w24, w24, w20, asr #1
    mov x0, sp
    add w1, w20, #1
    bl _lr_bound
    add w24, w24, w0
    mov w9, #3
    cmp w23, #1
    b.eq 2f
    b.hi 3f
    sdiv w24, w24, w9               ; max(n / 3, 1)
    cmp w24, #1
    csinc w24, w24, wzr, gt
    b 4f
2:  lsl w24, w24, #1                ; n * 2 / 3 + 1
    sdiv w24, w24, w9
    add w24, w24, #1
    b 4f
3:  lsl w9, w20, #1                 ; max(n, 2 b)
    cmp w24, w9
    csel w24, w24, w9, gt
4:  add w9, w23, #1
    cmp w24, w9
    csel w24, w24, wzr, ge
    str w24, [x22, w23, uxtw #2]
    mov w23, w9
    cmp w23, #3
    b.lo 1b
9:  LEAVE

; weighted(LR*, const {u32, i32} *list, w2 n) -> the entry a draw by weight picks, or NULL
Lweighted:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, #0
    mov w23, #0
1:  cmp w23, w21
    b.hs 2f
    add x9, x20, w23, uxtw #3
    ldr w0, [x9]
    bl Lench
    ldr w9, [x0, #EH_WEIGHT]
    add w22, w22, w9
    add w23, w23, #1
    b 1b
2:  cbz w22, 8f
    mov x0, x19
    mov w1, w22
    bl _lr_bound
    mov w22, w0
3:  ldr w0, [x20]
    bl Lench
    ldr w9, [x0, #EH_WEIGHT]
    subs w22, w22, w9
    b.lt 4f
    add x20, x20, #8
    b 3b
4:  mov x0, x20
    b 9f
8:  mov x0, #0
9:  LEAVE

; together(w0, w1 enchantments) -> 1 if both can be on one item: Enchantment.areCompatible
Ltogether:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    cmp w0, w1
    b.eq 8f
    bl Lench
    ldr w1, [x0, #EH_EXCL]
    ldr w0, [sp, #20]
    bl Linword
    cbnz w0, 8f
    ldr w0, [sp, #20]
    bl Lench
    ldr w1, [x0, #EH_EXCL]
    ldr w0, [sp, #16]
    bl Linword
    eor w0, w0, #1
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #32
    ret

; select(LR*, const SK*, w2 cost, x3 out) -> how many: EnchantmentHelper.selectEnchantment over the table's
; enchantments
Lselect:
    ENTER MAXENCH*8
    ; [sp] what is still to be had: {u32 enchantment, i32 level}
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov x22, x3
    mov w28, #0                     ; picks
    mov x0, x1
    bl Lenchval
    cmp w0, #0
    b.le 9f
    lsr w23, w0, #2
    add w23, w23, #1
    mov x0, x19
    mov w1, w23
    bl _lr_bound
    add w21, w21, w0
    mov x0, x19
    mov w1, w23
    bl _lr_bound
    add w21, w21, w0
    add w21, w21, #1
    mov x0, x19
    bl _lr_float
    fmov s8, s0
    mov x0, x19
    bl _lr_float
    fadd s0, s8, s0
    fmov s1, #1.0
    fsub s0, s0, s1
    MOV32 w9, 0x3e19999a            ; 0.15
    fmov s1, w9
    fmul s0, s0, s1
    scvtf s1, w21
    fmul s0, s1, s0
    fadd s0, s1, s0
    fcvtas w21, s0
    cmp w21, #1
    csinc w21, w21, wzr, ge

    ; of each that is meant for the item, the highest level this can buy
    ADR x9, wk
    ldr x24, [x9, #K_TABLE]
    ldr w25, [x9, #K_NTABLE]
    mov w26, #0
1:  cbz w25, 5f
    ldr w27, [x24], #4
    sub w25, w25, #1
    mov w0, w27
    bl Lench
    mov x23, x0
    ldr w0, [x20, #SK_ITEM]
    ADR x9, wk
    ldr w9, [x9, #K_BOOK]
    cmp w0, w9
    b.eq 2f
    ldr w1, [x23, #EH_ITEMS]
    bl Linword
    cbz w0, 1b
    ldr w1, [x23, #EH_PRIMARY]
    cbz w1, 2f
    ldr w0, [x20, #SK_ITEM]
    bl Linword
    cbz w0, 1b
2:  ldr w9, [x23, #EH_MAX]
3:  subs w10, w9, #1                ; level - 1
    b.lt 1b
    ldp w11, w12, [x23, #EH_MINBASE]
    madd w11, w12, w10, w11
    cmp w21, w11
    b.lt 4f
    ldp w11, w12, [x23, #EH_MAXBASE]
    madd w11, w12, w10, w11
    cmp w21, w11
    b.gt 4f
    add x11, sp, w26, uxtw #3
    stp w27, w9, [x11]
    add w26, w26, #1
    cmp w26, #MAXENCH
    b.lo 1b
    b 5f
4:  mov w9, w10
    b 3b
5:  cbz w26, 9f

6:  mov x0, x19
    mov x1, sp
    mov w2, w26
    bl Lweighted
    cbz x0, 9f
    ldr x9, [x0]
    str x9, [x22, w28, uxtw #3]
    mov w27, w9                     ; the last pick
    add w28, w28, #1
    cmp w28, #1
    b.eq 7f
    lsr w21, w21, #1                ; halved after every pick but the first
7:  mov x0, x19
    mov w1, #50
    bl _lr_bound
    cmp w0, w21
    b.gt 9f
    mov w24, #0                     ; what cannot go with the last pick is out
    mov w25, #0
8:  cmp w24, w26
    b.hs 10f
    ldr x23, [sp, w24, uxtw #3]
    add w24, w24, #1
    mov w0, w27
    mov w1, w23
    bl Ltogether
    cbz w0, 8b
    str x23, [sp, w25, uxtw #3]
    add w25, w25, #1
    b 8b
10: mov w26, w25
    cbnz w26, 6b
9:  mov w0, w28
    LEAVE

; _work_ench_list(w0 seed, w1 offer, const SK*, w3 cost, x4 {u32, i32}[MAXENCH] out, LR *r) -> how many
; enchantments the offer gives. r is left where the clue's draw goes on. EnchantmentMenu.getEnchantmentList
FN _work_ench_list
    ENTER
    mov x19, x5
    mov x20, x2
    mov w21, w3
    mov x22, x4
    add w1, w0, w1
    sxtw x1, w1
    mov x0, x5
    bl _lr_seed
    mov x0, x19
    mov x1, x20
    mov w2, w21
    mov x3, x22
    bl Lselect
    mov w23, w0
    ADR x9, wk
    ldr w9, [x9, #K_BOOK]
    ldr w10, [x20, #SK_ITEM]
    cmp w9, w10
    b.ne 9f
    cmp w23, #1
    b.ls 9f
    mov x0, x19                     ; a book gets one less
    mov w1, w23
    bl _lr_bound
    sub w23, w23, #1
1:  cmp w0, w23
    b.hs 9f
    add w9, w0, #1
    ldr x10, [x22, w9, uxtw #3]
    str x10, [x22, w0, uxtw #3]
    mov w0, w9
    b 1b
9:  mov w0, w23
    LEAVE

; _work_ench_offers(w0 seed, w1 bookshelves, const SK*, i32 out[9]): the three costs, the enchantments shown as
; clues (-1 none), their levels (-1). stations.rs enchant_offers
FN _work_ench_offers
    ENTER MAXENCH*8+32
    ; [sp] LR, [sp,#32] list
    mov w19, w0
    mov x20, x2
    mov x21, x3
    movi v0.2d, #0xffffffffffffffff
    stur q0, [x21, #12]
    str d0, [x21, #28]
    bl _work_ench_costs
    mov w22, #0
1:  ldr w3, [x21, w22, uxtw #2]
    cmp w3, #0
    b.le 2f
    mov w0, w19
    mov w1, w22
    mov x2, x20
    add x4, sp, #32
    mov x5, sp
    bl _work_ench_list
    cbz w0, 2f
    mov w1, w0
    mov x0, sp
    bl _lr_bound
    add x9, sp, #32
    add x9, x9, w0, uxtw #3
    ldp w10, w11, [x9]
    add x9, x21, w22, uxtw #2
    str w10, [x9, #12]
    str w11, [x9, #24]
2:  add w22, w22, #1
    cmp w22, #3
    b.lo 1b
    LEAVE

; ench_key(const SK*) -> x0 "!key" of the component its enchantments are in. Leaf.
Lench_key:
    ldr w9, [x0, #SK_ITEM]
    ADR x10, wk
    ldr w10, [x10, #K_EBOOK]
    CSTR x0, "!minecraft:enchantments"
    cmp w9, w10
    b.ne 1f
    CSTR x0, "!minecraft:stored_enchantments"
1:  ret

; _work_ench_apply(SK*, const {u32, i32} *list, w2 n): puts them on the item, each at least at its level. A book
; becomes an enchanted book.
FN _work_ench_apply
    ENTER MAXENCH*8
    mov x19, x0
    mov x20, x1
    mov w21, w2
    ADR x9, wk
    ldp w10, w11, [x9, #K_BOOK]
    ldr w12, [x19, #SK_ITEM]
    cmp w12, w10
    csel w12, w11, w12, eq
    str w12, [x19, #SK_ITEM]
    mov x0, x19
    bl Lench_key
    mov x22, x0
    add x1, x22, #1
    mov x0, x19
    mov x2, sp
    bl Lench_read
    mov w23, w0
1:  cbz w21, 4f
    sub w21, w21, #1
    ldp w1, w2, [x20], #8
    mov x0, sp
    mov w3, w23
    bl Lraise
    mov w23, w0
    b 1b
4:  mov x0, x19
    mov x1, x22
    mov x2, sp
    mov w3, w23
    bl Lench_write
    LEAVE

; raise(list, w1 enchantment, w2 level, w3 n) -> n: the enchantment has at least that level. Leaf.
Lraise:
    mov x9, x0
    mov w10, #0
1:  cmp w10, w3
    b.hs 2f
    ldp w11, w12, [x9], #8
    add w10, w10, #1
    cmp w11, w1
    b.ne 1b
    cmp w12, w2
    csel w12, w12, w2, gt
    stur w12, [x9, #-4]
    mov w0, w3
    ret
2:  cmp w3, #MAXENCH
    b.hs 3f
    stp w1, w2, [x9]
    add w3, w3, #1
3:  mov w0, w3
    ret

; bookshelves(MN*) -> how many count for the table at MN_POS: EnchantingTableBlock.BOOKSHELF_OFFSETS and
; isValidBookShelf
Lbookshelves:
    ENTER
    ldr x19, [x0, #MN_LEVEL]
    ldp w20, w21, [x0, #MN_POS]
    ldr w22, [x0, #MN_POS+8]
    ADR x28, wk
    mov w27, #0
    cbz x19, 9f
    mov w23, #-2                    ; z
1:  mov w24, #0                     ; y
2:  mov w25, #-2                    ; x
3:  cmp w25, #2
    ccmn w25, #2, #4, ne
    ccmp w23, #2, #4, ne
    ccmn w23, #2, #4, ne
    b.ne 5f
    mov x0, x19
    add w1, w20, w25
    add w2, w21, w24
    add w3, w22, w23
    bl _lvl_get
    ldr w9, [x28, #K_SHELF]
    bl Lblocktag
    cbz w0, 5f
    add w9, w25, w25, lsr #31       ; halfway to the table: x / 2, z / 2 towards 0
    add w10, w23, w23, lsr #31
    mov x0, x19
    add w1, w20, w9, asr #1
    add w2, w21, w24
    add w3, w22, w10, asr #1
    bl _lvl_get
    ldr w9, [x28, #K_THROUGH]
    bl Lblocktag
    add w27, w27, w0
5:  add w25, w25, #1
    cmp w25, #2
    b.le 3b
    add w24, w24, #1
    cmp w24, #1
    b.le 2b
    add w23, w23, #1
    cmp w23, #2
    b.le 1b
9:  mov w0, w27
    LEAVE

; blocktag(w0 state, w9 block tag) -> 1 if the state's block is in it
Lblocktag:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w9, [sp, #16]
    bl _st_rec
    ldrh w1, [x0, #ST_BLOCK]
    ldr w0, [sp, #16]
    ldp x29, x30, [sp], #32
    b _tag_has

; ---------------------------------------------------------------- enchanting: the table

; Lenchant_changed(MN*): new offers for what is in the first slot
Lenchant_changed:
    ENTER
    mov x19, x0
    bl _vit_xpseed
    ldr w20, [x0]
    str w20, [x19, #MN_DATA+12]
    mov x0, x19
    bl Lbookshelves
    mov w1, w0
    mov w0, w20
    INPUT x2, x19, 0
    sub sp, sp, #48
    mov x3, sp
    bl _work_ench_offers
    ldr x9, [sp]                    ; MN_DATA: 0-2 costs, 3 seed, 4-6 clues, 7-9 their levels
    str x9, [x19, #MN_DATA]
    ldr w9, [sp, #8]
    str w9, [x19, #MN_DATA+8]
    ldur q0, [sp, #12]
    str q0, [x19, #MN_DATA+16]
    ldr x9, [sp, #28]
    str x9, [x19, #MN_DATA+32]
    add sp, sp, #48
    ADR x20, _work_wv + WV_CLUE
    add x21, x19, #MN_DATA+16
    mov w22, #3
1:  ldr w0, [x21], #4
    mov x9, #0
    tbnz w0, #31, 2f
    ADR x9, wk
    ldr x9, [x9, #K_ENCHNAMES]
    ldr w0, [x9, w0, uxtw #2]
    bl _pack_str
    mov x9, x0
2:  str x9, [x20], #8
    subs w22, w22, #1
    b.ne 1b
    LEAVE

; Lenchant_button(MN*, w1 offer) -> 1 when the item got its enchantments. EnchantmentMenu.clickMenuButton
Lenchant_button:
    ENTER MAXENCH*8+32
    ; [sp] LR, [sp,#32] list
    mov x19, x0
    mov w20, w1
    cmp w20, #3
    b.hs 8f
    add w21, w20, #1                ; lapis and levels it takes
    ldr w22, [x19, #MN_FLAGS]
    and w22, w22, #1
    ADR x28, wk
    INPUT x23, x19, 0
    INPUT x24, x19, 1
    add x9, x19, #MN_DATA
    ldr w25, [x9, w20, uxtw #2]     ; the cost
    ISEMPTY x23
    b.eq 8f
    cmp w25, #0
    b.le 8f
    cbnz w22, 1f
    ISEMPTY x24
    csel w10, wzr, w10, eq
    cmp w10, w21
    b.lt 8f
    ldr x9, [x28, #K_VT]
    ldr w9, [x9, #VT_XPLEVEL]
    cmp w9, w21
    b.lt 8f
    cmp w9, w25
    b.lt 8f
1:  mov x0, x19
    bl Lown
    mov w0, #1
    b.eq 9f                         ; the server does the rest
    bl _vit_xpseed
    mov x26, x0
    ldr w0, [x0]
    mov w1, w20
    mov x2, x23
    mov w3, w25
    add x4, sp, #32
    mov x5, sp
    bl _work_ench_list
    cbz w0, 8f
    mov w2, w0
    mov x0, x23
    add x1, sp, #32
    bl _work_ench_apply
    ldr x0, [x28, #K_VT]
    neg w1, w21
    bl _vit_xp_levels
    bl _vit_random
    bl _lr_int
    str w0, [x26]
    mov w0, #STC_ENCHANT_ITEM
    mov w1, #1
    bl _stat_custom
    cbnz w22, 2f
    mov x0, x24
    mov w1, w21
    mov w2, #0
    bl _item_consume
2:  mov w0, #TR_ENCHANTED_ITEM
    mov x1, x23
    bl _adv_item
    mov x0, x19
    ldr w1, [x28, #K_SNDENCH]
    bl Luse_sound
    mov x0, x19
    bl Lenchant_changed
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; use_sound(MN*, w1 sound): in the middle of the station's block, volume 1, pitch 0.9 to 1.0 from the level's
; random
Luse_sound:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    ldr x0, [x0, #MN_LEVEL]
    cbz x0, 1f
    add x0, x0, #LVL_RNG
    bl _lr_float
    MOV32 w9, 0x3dcccccd            ; 0.1
    fmov s1, w9
    MOV32 w9, 0x3f666666            ; 0.9
    fmov s2, w9
    fmul s0, s0, s1
    fadd s4, s0, s2
    fmov s3, #1.0
    ldp x9, x1, [sp, #16]
    tbnz w1, #31, 1f
    ldr x0, [x9, #MN_LEVEL]
    ldp w10, w11, [x9, #MN_POS]
    ldr w12, [x9, #MN_POS+8]
    scvtf d0, w10
    scvtf d1, w11
    scvtf d2, w12
    fmov d5, #0.5
    fadd d0, d0, d5
    fadd d1, d1, d5
    fadd d2, d2, d5
    bl _lvl_sound
1:  ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- helpers of all stations

; comp_int(const SK*, cstr "!key") -> the int its component holds, 0 without one or below 0
Lcomp_int:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    ldr x9, [x0, #SK_COMP]
    cbz x9, 8f
    bl Lhas
    cbnz w0, 8f
    ldp x0, x1, [sp, #16]
    add x1, x1, #1
    add x2, sp, #32
    bl _item_comp_get
    cbz w0, 8f
    add x0, sp, #32
    bl _nbtr_int
    cmp w0, #0
    csel w0, w0, wzr, gt
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #80
    ret

; damage_of(const SK*) -> w0 its damage in 0..durability, w1 durability: ItemStack.getDamageValue
Ldamage_of:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _item_maxdmg
    ldr x9, [sp, #16]
    ldr w9, [x9, #SK_DAMAGE]
    cmp w9, #0
    csel w9, w9, wzr, gt
    cmp w0, #0
    csel w10, w0, wzr, gt
    cmp w9, w10
    mov w1, w0
    csel w0, w9, w10, lt
    ldp x29, x30, [sp], #32
    ret

; own(MN*) -> Z clear when the stacks are the menu's own, Z set for a server's menu. Leaf, x9.
Lown:
    ldr x9, [x0, #MN_SLOTS+MS_STACK]
    sub x9, x9, x0
    cmp x9, #MN_SIZE
    cset w9, lo
    cmp w9, #0
    ret

; use_up(MN*, w1 slot, w2 n): the slot's stack loses n items, and the station hears of it. Slot.set in onTake
Luse_up:
    ENTER 32
    mov x19, x0
    mov w20, w1
    mov w21, w2
    add x9, x19, w1, uxtw #4
    ldr x1, [x9, #MN_SLOTS+MS_STACK]
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    ldr w22, [x1, #SK_COUNT]
    subs w22, w22, w21
    b.le 1f
    mov x0, sp
    bl _item_copy
    str w22, [sp, #SK_COUNT]
1:  mov x0, x19
    mov w1, w20
    mov x2, sp
    bl _menu_set
    LEAVE

; event(MN*, w1 level event): at the station's block, data 0
Levent:
    mov w5, #0
    ldp w2, w3, [x0, #MN_POS]
    ldr w4, [x0, #MN_POS+8]
    ldr x0, [x0, #MN_LEVEL]
    cbz x0, 1f
    b _lvl_event
1:  ret

; endswith(cstr, cstr end) -> 1 or 0
Lendswith:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl _strlen
    str x0, [sp, #32]
    ldr x0, [sp, #24]
    bl _strlen
    ldr x9, [sp, #32]
    subs x9, x9, x0
    b.lo 8f
    ldp x0, x1, [sp, #16]
    add x0, x0, x9
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #48
    ret

; item_name(const SK*) -> cstr "minecraft:..."
Litem_name:
    stp x29, x30, [sp, #-16]!
    ldr w0, [x0, #SK_ITEM]
    bl _item_rec
    ldr w0, [x0, #IT_NAME]
    ldp x29, x30, [sp], #16
    b _pack_str

; blank(cstr) -> 1 when it is empty or only of what Java calls white space or a space: StringUtil.isBlank. Leaf.
Lblank:
1:  ldrb w9, [x0], #1
    cbz w9, 7f
    cmp w9, #' '
    b.eq 1b
    sub w10, w9, #9                 ; 9..13, 28..31
    cmp w10, #4
    b.ls 1b
    sub w10, w9, #28
    cmp w10, #3
    b.ls 1b
    cmp w9, #0xc2
    b.lo 8f
    ldrb w10, [x0], #1
    cmp w9, #0xc2                   ; U+00A0
    mov w11, #0xa0
    b.eq 3f
    cbz w10, 8f
    ldrb w11, [x0], #1
    orr w10, w11, w10, lsl #8
    cmp w9, #0xe1                   ; U+1680
    mov w11, #0x9a80
    b.eq 3f
    cmp w9, #0xe3                   ; U+3000
    mov w11, #0x8080
    b.eq 3f
    cmp w9, #0xe2
    b.ne 8f
    mov w11, #0x8080
    subs w11, w10, w11              ; U+2000 to U+200A
    b.lo 8f
    cmp w11, #10
    b.ls 1b
    cmp w11, #0x28                  ; U+2028, U+2029, U+202F
    mov w9, #0x29
    ccmp w11, w9, #4, ne
    mov w9, #0x2f
    ccmp w11, w9, #4, ne
    b.eq 1b
    mov w11, #0x819f                ; U+205F
3:  cmp w10, w11
    b.eq 1b
8:  mov w0, #0
    ret
7:  mov w0, #1
    ret

; hover(const SK*) -> cstr, what the item is called: ItemStack.getHoverName. _work_name_fn when the screens
; gave theirs, or the name field and this would differ; else the custom name or the item's own.
.globl _work_name_fn
.zerofill __DATA,__common,_work_name_fn,8,3
.zerofill __DATA,__bss,hoverbuf,512,3
Lhover:
    ADR x9, _work_name_fn
    ldr x9, [x9]
    cbz x9, 1f
    br x9
1:  stp x29, x30, [sp, #-80]!
    mov x29, sp
    str x0, [sp, #16]
    CSTR x1, "minecraft:custom_name"
    add x2, sp, #32
    bl _item_comp_get
    cbz w0, 2f
    add x0, sp, #32
    ADR x1, hoverbuf
    mov x2, #512
    bl _nbtr_str
    tbnz w0, #31, 2f
    ADR x0, hoverbuf
    b 9f
2:  ldr x0, [sp, #16]               ; a written book's title
    CSTR x1, "minecraft:written_book_content"
    add x2, sp, #32
    bl _item_comp_get
    cbz w0, 3f
    add x0, sp, #32
    mov x1, x0
    CSTR x2, "title"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND           ; {raw: ...}
    b.ne 4f
    add x0, sp, #32
    mov x1, x0
    CSTR x2, "raw"
    bl _nbtr_get
4:  cbz w0, 3f
    add x0, sp, #32
    ADR x1, hoverbuf
    mov x2, #512
    bl _nbtr_str
    tbnz w0, #31, 3f
    ADR x0, hoverbuf
    bl Lblank
    cbnz w0, 3f
    ADR x0, hoverbuf
    b 9f
3:  ldr x0, [sp, #16]
    ldr w0, [x0, #SK_ITEM]
    bl _item_rec
    ldr w0, [x0, #IT_LANGKEY]
    bl _pack_str
    mov x1, x0
    str x1, [sp, #16]
    bl _lang_get
    cbnz x0, 9f
    ldr x0, [sp, #16]
9:  ldp x29, x30, [sp], #80
    ret

.zerofill __DATA,__bss,anvname,256,3   ; the name asked for

; ---------------------------------------------------------------- anvil

; stored(const SK*) -> 1 if it has the component of an enchanted book, even an empty one
Lstored:
    ENTER
    mov x19, x0
    CSTR x1, "!minecraft:stored_enchantments"
    bl Lhas
    eor w20, w0, #1
    cbz w20, 9f
    ldr w9, [x19, #SK_ITEM]
    ADR x10, wk
    ldr w10, [x10, #K_EBOOK]
    cmp w9, w10
    b.eq 9f
    mov x0, x19
    CSTR x1, "minecraft:stored_enchantments"
    bl Lhas
    mov w20, w0
9:  mov w0, w20
    LEAVE

; repairs(const SK *stack, const SK *material) -> 1 or 0: ItemStack.isValidRepairItem. The pack does not have the
; items' `repairable`, but names say it: tools and armour have a tag for their material.
Lrepairs:
    ENTER 224
    ; [sp] NV, [sp,#48] NV or NI, [sp,#96] text
    mov x19, x0
    ldr w20, [x1, #SK_ITEM]
    ldr x9, [x19, #SK_COMP]
    cbz x9, 5f
    CSTR x1, "minecraft:repairable"
    mov x2, sp
    bl _item_comp_get
    cbnz w0, 1f
    mov x0, x19
    CSTR x1, "!minecraft:repairable"
    bl Lhas
    cbnz w0, 8f
    b 5f
1:  mov x0, sp
    mov x1, sp
    CSTR x2, "items"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.eq 3f
    cmp w0, #9
    b.ne 8f
    add x0, sp, #48                 ; a list of items
    mov x1, sp
    bl _nbtr_iter
2:  add x0, sp, #48
    mov x1, sp
    bl _nbtr_next
    cbz w0, 8f
    mov x0, sp
    add x1, sp, #96
    mov x2, #128
    bl _nbtr_str
    tbnz w0, #31, 2b
    add x0, sp, #96
    bl _item_find
    cmp w0, w20
    b.eq 7f
    b 2b
3:  mov x0, sp
    add x1, sp, #96
    mov x2, #128
    bl _nbtr_str
    tbnz w0, #31, 8f
    ldrb w9, [sp, #96]
    cmp w9, #'#'
    b.eq 4f
    add x0, sp, #96
    bl _item_find
    cmp w0, w20
    cset w0, eq
    b 9f
4:  add x1, sp, #97
    b 6f

5:  mov x0, x19
    bl Litem_name
    mov x21, x0
    ADR x22, Lmaterials             ; {name, material}: a tag of items with #, or an item
51: ldp x1, x23, [x22], #16
    cbz x1, 54f
    mov x0, x21
    bl _strcmp
    cbnz w0, 51b
    mov x1, x23
    ldrb w9, [x1], #1
    cmp w9, #'#'
    b.eq 6f
    sub x0, x1, #1
    bl _item_find
    cmp w0, w20
    cset w0, eq
    b 9f
54: ldp x23, x24, [x22], #16        ; {ending, before the material, after it}
    ldr x25, [x22], #8
    cbz x23, 8f
    mov x0, x21
    mov x1, x23
    bl Lendswith
    cbz w0, 54b
    mov x0, x23
    bl _strlen
    mov x23, x0
    mov x0, x21
    bl _strlen
    sub x23, x0, x23                ; minecraft:<material>
    subs x23, x23, #10
    b.ls 8f
    cmp x23, #32
    b.hi 8f
    add x0, sp, #96
    mov x1, x24
    bl _stpcpy
    mov x26, x0
    add x1, x21, #10
    mov x2, x23
    bl _memcpy
    strb wzr, [x26, x23]
    add x24, x26, x23
    mov x0, x26                     ; golden things need gold, chainmail has chain
    CSTR x1, "golden"
    bl _strcmp
    cbz w0, 55f
    mov x0, x26
    CSTR x1, "chainmail"
    bl _strcmp
    cbnz w0, 56f
    sub x24, x24, #2
55: sub x24, x24, #2
56: mov x0, x24
    mov x1, x25
    bl _strcpy
    add x1, sp, #96
6:  mov w0, #1
    bl _tag_find
    tbnz w0, #31, 8f
    mov w1, w20
    bl _tag_has
    b 9f
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE
.macro PSTR text                   ; a pointer to a string
    .section __TEXT,__cstring,cstring_literals
Lpstr\@: .asciz "\text"
    .section __DATA,__const
    .quad Lpstr\@
.endm
.section __DATA,__const
.p2align 3
Lmaterials:
.macro MATERIAL name, needs
    PSTR "minecraft:\name"
    PSTR "\needs"
.endm
    MATERIAL turtle_helmet, "#minecraft:repairs_turtle_helmet"
    MATERIAL wolf_armor, "#minecraft:repairs_wolf_armor"
    MATERIAL shield, "#minecraft:wooden_tool_materials"
    MATERIAL elytra, "minecraft:phantom_membrane"
    MATERIAL mace, "minecraft:breeze_rod"
    .quad 0, 0
.macro MADEOF end, before, after
    PSTR "_\end"
    PSTR "minecraft:\before"
    PSTR "_\after"
.endm
    .irp t, axe, hoe, pickaxe, shovel, spear, sword
    MADEOF \t, "", tool_materials
    .endr
    .irp t, boots, chestplate, helmet, leggings
    MADEOF \t, "repairs_", armor
    .endr
    .quad 0, 0, 0
.text
.p2align 2

; level_of(list, w1 enchantment, w2 n) -> x0 its entry or 0, w1 its level or 0. Leaf.
Llevel_of:
1:  cbz w2, 8f
    ldp w9, w10, [x0], #8
    sub w2, w2, #1
    cmp w9, w1
    b.ne 1b
    sub x0, x0, #8
    mov w1, w10
    ret
8:  mov x0, #0
    mov w1, #0
    ret

.set AN_ENCH, 0                 ; {u32, i32}[MAXENCH] the result's
.set AN_ADD, 512                ; the addition's
.set AN_SK, 1024                ; the result
.set AN_ED, 1056                ; ED[2]
.set AN_VAL, 1120               ; bytes of a value
.set AN_NADD, 1376
.set AN_NAMING, 1380
.set AN_FITS, 1384              ; an enchantment went on; one did not
.set AN_NOTFITS, 1388
.set AN_I, 1392
.set AN_LEVEL, 1396
.set AN_COMPAT, 1400
.set AN_BYTES, 1408

; Lanvil_changed(MN*): the result and what it costs. stations.rs anvil_result, AnvilMenu.createResult
Lanvil_changed:
    ENTER AN_BYTES
    mov x19, x0
    ADR x28, wk
    str wzr, [x19, #MN_DATA]
    str wzr, [x28, #K_ANVONLY]
    add x9, sp, #AN_SK
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    str xzr, [sp, #AN_FITS]
    str wzr, [sp, #AN_NAMING]
    INPUT x20, x19, 0
    INPUT x21, x19, 1
    ISEMPTY x20
    b.eq 90f                        ; what a repair took stays noted
    str wzr, [x28, #K_ANVREPAIR]
    ISEMPTY x21
    csel x21, xzr, x21, eq
    mov x0, x20
    bl Lench_key
    mov x22, x0
    mov x1, x0
    mov x0, x20
    bl Lhas
    cbnz w0, 90f                    ; cannot hold enchantments
    add x0, sp, #AN_SK
    mov x1, x20
    bl _item_copy
    mov x0, x20
    add x1, x22, #1
    add x2, sp, #AN_ENCH
    bl Lench_read
    mov w22, w0
    mov x23, #0                     ; the price
    mov x0, x20
    CSTR x1, "!minecraft:repair_cost"
    bl Lcomp_int
    mov w24, w0                     ; the tax: earlier work on both
    cbz x21, 60f
    mov x0, x21
    CSTR x1, "!minecraft:repair_cost"
    bl Lcomp_int
    add x24, x24, w0, uxtw

    mov x0, x21
    bl Lstored
    mov w25, w0                     ; an enchanted book
    add x0, sp, #AN_SK
    bl _item_damageable
    mov w26, w0
    cbz w0, 20f
    mov x0, x20
    mov x1, x21
    bl Lrepairs
    cbz w0, 20f
    add x0, sp, #AN_SK              ; material: a quarter each
    bl Ldamage_of
    lsr w9, w1, #2
    cmp w0, w9
    csel w10, w0, w9, lt
    cmp w10, #0
    b.le 90f
    ldr w11, [x21, #SK_COUNT]
    mov w12, #0
1:  sub w0, w0, w10
    add x23, x23, #1
    add w12, w12, #1
    cmp w0, w9
    csel w10, w0, w9, lt
    cmp w10, #0
    ccmp w12, w11, #0, gt
    b.lt 1b
    str w0, [sp, #AN_SK+SK_DAMAGE]
    str w12, [x28, #K_ANVREPAIR]
    b 60f

20: cbnz w25, 30f
    cbz w26, 90f                    ; two of a kind: both durabilities and 12 % more
    ldr w9, [x20, #SK_ITEM]
    ldr w10, [x21, #SK_ITEM]
    cmp w9, w10
    b.ne 90f
    mov x0, x20
    bl Ldamage_of
    sub w26, w1, w0
    mov x0, x21
    bl Ldamage_of
    sub w9, w1, w0
    add w26, w26, w9
    add x0, sp, #AN_SK
    bl Ldamage_of
    mov w9, #12
    mul w9, w1, w9
    mov w10, #100
    sdiv w9, w9, w10
    add w26, w26, w9
    subs w9, w1, w26
    csel w9, w9, wzr, gt
    cmp w9, w0
    b.ge 30f
    str w9, [sp, #AN_SK+SK_DAMAGE]
    add x23, x23, #2

30: mov x0, x21
    bl Lench_key
    add x1, x0, #1
    mov x0, x21
    add x2, sp, #AN_ADD
    bl Lench_read
    str w0, [sp, #AN_NADD]
    str wzr, [sp, #AN_I]
31: ldr w9, [sp, #AN_I]
    ldr w10, [sp, #AN_NADD]
    cmp w9, w10
    b.hs 38f
    add w10, w9, #1
    str w10, [sp, #AN_I]
    add x10, sp, #AN_ADD
    add x10, x10, w9, uxtw #3
    ldp w26, w27, [x10]             ; the enchantment, its level
    add x0, sp, #AN_ENCH
    mov w1, w26
    mov w2, w22
    bl Llevel_of
    cmp w1, w27                     ; equal: one more, else the higher
    csel w9, w1, w27, gt
    cinc w9, w9, eq
    str w9, [sp, #AN_LEVEL]
    mov w0, w26
    bl Lench
    mov x27, x0
    ldr w9, [x19, #MN_FLAGS]
    ldr w10, [x20, #SK_ITEM]
    ldr w11, [x28, #K_EBOOK]
    mov w0, #1
    tbnz w9, #0, 32f
    cmp w10, w11
    b.eq 32f
    mov w0, w10
    ldr w1, [x27, #EH_ITEMS]
    bl Linword
32: str w0, [sp, #AN_COMPAT]
    mov x25, #0                     ; each that is on it already and cannot go with it costs one more
33: cmp w25, w22
    b.hs 34f
    add x9, sp, x25, lsl #3
    ldr w1, [x9]
    add w25, w25, #1
    cmp w1, w26
    b.eq 33b
    mov w0, w26
    bl Ltogether
    cbnz w0, 33b
    str wzr, [sp, #AN_COMPAT]
    add x23, x23, #1
    b 33b
34: mov w9, #1
    ldr w10, [sp, #AN_COMPAT]
    cbnz w10, 35f
    str w9, [sp, #AN_NOTFITS]
    b 31b
35: str w9, [sp, #AN_FITS]
    ldr w25, [sp, #AN_LEVEL]
    ldr w9, [x27, #EH_MAX]
    cmp w25, w9
    csel w25, w25, w9, lt
    add x0, sp, #AN_ENCH
    mov w1, w26
    mov w2, w22
    bl Llevel_of
    cbnz x0, 36f
    cmp w22, #MAXENCH
    b.hs 37f
    add x0, sp, w22, uxtw #3
    add w22, w22, #1
36: stp w26, w25, [x0]
37: ldr w27, [x27, #EH_ANVIL]
    mov x0, x21
    bl Lstored
    cbz w0, 371f
    lsr w27, w27, #1                ; half from a book, but at least 1
    cmp w27, #1
    csinc w27, w27, wzr, hs
371: umaddl x23, w27, w25, x23
    ldr w9, [x20, #SK_COUNT]
    cmp w9, #1
    b.le 31b
    mov x23, #40
    b 31b
38: ldr w9, [sp, #AN_FITS]
    ldr w10, [sp, #AN_NOTFITS]
    cbnz w9, 60f
    cbnz w10, 90f

60: ldr w9, [x28, #K_ANVNAMED]      ; the name
    cbz w9, 62f
    ADR x0, anvname
    bl Lblank
    cbnz w0, 62f
    mov x0, x20
    bl Lhover
    mov x1, x0
    ADR x0, anvname
    bl _strcmp
    cbz w0, 70f
    add x0, sp, #AN_VAL+2
    ADR x1, anvname
    mov x2, #240
    bl _nbt_mutf8
    rev16 w9, w0
    strh w9, [sp, #AN_VAL]
    add x3, x0, #2
    mov w4, #TAG_STRING
    b 63f
62: mov x0, x20
    CSTR x1, "minecraft:custom_name"
    bl Lhas
    cbz w0, 70f
    mov x3, #0
    mov w4, #0
63: CSTR x9, "minecraft:custom_name"
    add x10, sp, #AN_VAL
    add x1, sp, #AN_ED
    stp x9, x10, [x1]
    stp x3, x4, [x1, #ED_LEN]
    CSTR x9, "!minecraft:custom_name"
    stp x9, xzr, [x1, #ED_SIZE]
    stp xzr, xzr, [x1, #ED_SIZE+ED_LEN]
    add x0, sp, #AN_SK
    mov w2, #2
    bl _work_edit
    mov w9, #1
    str w9, [sp, #AN_NAMING]
    add x23, x23, #1

70: cmp x23, #0
    b.le 90f
    add x24, x24, x23
    mov w9, #0x7fffffff
    cmp x24, x9
    csel x24, x24, x9, lt
    ldr w9, [sp, #AN_NAMING]        ; nothing but a name: never too expensive
    cmp w9, w23
    b.ne 71f
    str w9, [x28, #K_ANVONLY]
    cmp w24, #40
    mov w10, #39
    csel w24, w24, w10, lt
71: str w24, [x19, #MN_DATA]
    ldr w9, [x19, #MN_FLAGS]
    tbnz w9, #0, 72f
    cmp w24, #40
    b.ge 90f
72: mov x0, x20                     ; the next work costs more
    CSTR x1, "!minecraft:repair_cost"
    bl Lcomp_int
    mov w25, w0
    cbz x21, 73f
    mov x0, x21
    CSTR x1, "!minecraft:repair_cost"
    bl Lcomp_int
    cmp w0, w25
    csel w25, w0, w25, gt
73: ldr w9, [x28, #K_ANVONLY]
    cbnz w9, 74f
    mov w0, w25
    bl Lcost_more
    mov w25, w0
74: add x0, sp, #AN_SK
    mov w1, w25
    bl Lset_cost
    add x0, sp, #AN_SK
    bl Lench_key
    mov x1, x0
    add x0, sp, #AN_SK
    add x2, sp, #AN_ENCH
    mov w3, w22
    bl Lench_write
    b 95f
90: add x0, sp, #AN_SK
    bl _item_clear
95: add x0, x19, #MN_CRAFT
    add x1, sp, #AN_SK
    bl _item_move
    LEAVE

; cost_more(w0 repair cost) -> twice as much and one: AnvilMenu.calculateIncreasedRepairCost. Leaf.
Lcost_more:
    ubfiz x0, x0, #1, #32
    add x0, x0, #1
    mov w9, #0x7fffffff
    cmp x0, x9
    csel x0, x0, x9, lo
    ret

; set_cost(SK*, w1 repair cost): 0 is what every item has
Lset_cost:
    stp x29, x30, [sp, #-96]!
    mov x29, sp
    rev w9, w1
    str w9, [sp, #16]
    cmp w1, #0
    mov x10, #TAG_INT
    csel x10, x10, xzr, ne
    CSTR x9, "minecraft:repair_cost"
    add x11, sp, #16
    stp x9, x11, [sp, #32]
    mov x9, #4
    stp x9, x10, [sp, #32+ED_LEN]
    CSTR x9, "!minecraft:repair_cost"
    stp x9, xzr, [sp, #64]
    stp xzr, xzr, [sp, #64+ED_LEN]
    add x1, sp, #32
    mov w2, #2
    bl _work_edit
    ldp x29, x30, [sp], #96
    ret

; Lanvil_name(MN*, cstr) -> 1 when the name is another one: AnvilScreen.onNameChanged, AnvilMenu.setItemName
Lanvil_name:
    ENTER 256
    mov x19, x0
    mov x20, x1
    INPUT x21, x19, 0
    ISEMPTY x21
    b.eq 1f
    mov x0, x21                     ; its own name is no name
    CSTR x1, "minecraft:custom_name"
    bl Lhas
    cbnz w0, 2f
    mov x0, x21
    bl Lhover
    mov x1, x20
    bl _strcmp
    cbnz w0, 2f
1:  CSTR x20, ""
2:  mov x9, sp
    mov w10, #0                     ; UTF-16 units
3:  ldrb w11, [x20], #1
    cbz w11, 5f
    cmp w11, #' '
    b.lo 3b
    cmp w11, #0x7f
    b.eq 3b
    cmp w11, #0xc2                  ; the sign that starts a colour code
    b.ne 4f
    ldrb w12, [x20]
    cmp w12, #0xa7
    b.ne 4f
    add x20, x20, #1
    b 3b
4:  strb w11, [x9], #1
    and w12, w11, #0xc0
    cmp w12, #0x80
    cinc w10, w10, ne               ; a character begins, two units when it has four bytes
    cmp w11, #0xf0
    cinc w10, w10, hs
    cmp w10, #50
    b.ls 3b
    b 8f
5:  strb wzr, [x9]
    ADR x22, wk
    ldr w9, [x22, #K_ANVNAMED]
    cbz w9, 6f
    ADR x0, anvname
    mov x1, sp
    bl _strcmp
    cbz w0, 8f
6:  ADR x0, anvname
    mov x1, sp
    bl _strcpy
    mov w9, #1
    str w9, [x22, #K_ANVNAMED]
    mov x0, x19
    bl Lown
    b.eq 7f
    mov x0, x19
    bl Lanvil_changed
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; Lanvil_take(MN*): the levels, the material, the item; and the anvil wears. AnvilMenu.onTake
Lanvil_take:
    ENTER
    mov x19, x0
    ADR x28, wk
    ldr w20, [x19, #MN_DATA]
    ldr w21, [x19, #MN_FLAGS]
    and w21, w21, #1
    ldr w22, [x28, #K_ANVREPAIR]
    cbnz w21, 1f
    ldr x0, [x28, #K_VT]
    neg w1, w20
    bl _vit_xp_levels
1:  mov w2, w22
    cmp w22, #0
    b.gt 2f
    ldr w9, [x28, #K_ANVONLY]
    cbnz w9, 3f
    mov w2, #0x7fffffff             ; all of it
2:  mov x0, x19
    mov w1, #1
    bl Luse_up
3:  mov x0, x19
    mov w1, #0
    mov w2, #0x7fffffff
    bl Luse_up
    str wzr, [x19, #MN_DATA]

    ldr x23, [x19, #MN_LEVEL]
    cbz x23, 9f
    cbnz w21, 8f
    mov x0, x23
    ldp w1, w2, [x19, #MN_POS]
    ldr w3, [x19, #MN_POS+8]
    bl _lvl_get
    mov w24, w0
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    ldp w10, w11, [x28, #K_ANVILS]
    ldr w12, [x28, #K_ANVILS+8]
    cmp w9, w12
    mov w25, #0                     ; what follows a damaged one: nothing
    b.eq 4f
    ldr w25, [x28, #K_ANVNEXT+4]
    cmp w9, w11
    b.eq 4f
    ldr w25, [x28, #K_ANVNEXT]
    cmp w9, w10
    b.ne 8f
4:  bl _vit_random
    bl _lr_float
    MOV32 w9, 0x3df5c28f            ; 0.12
    fmov s1, w9
    fcmp s0, s1
    b.pl 8f
    mov w5, #UPD_ALL
    mov w4, #0
    cbz w25, 5f
    mov w0, w24
    CSTR x1, "facing"
    bl _st_get_str
    mov x2, x0
    mov w0, w25
    CSTR x1, "facing"
    bl _st_with
    mov w4, w0
    mov w5, #UPD_CLIENTS
5:  mov x0, x23
    ldp w1, w2, [x19, #MN_POS]
    ldr w3, [x19, #MN_POS+8]
    bl _lvl_set
    mov w1, #1029                   ; it broke
    cbz w25, 7f
8:  mov w1, #1030
7:  mov x0, x19
    bl Levent
9:  LEAVE

; ---------------------------------------------------------------- grindstone

; any_ench(const SK*) -> 1 if it has enchantments, in it or stored: ItemStack.hasAnyEnchantments
Lany_ench:
    stp x29, x30, [sp, #-112]!
    mov x29, sp
    str x0, [sp, #16]
    ldr x9, [x0, #SK_COMP]
    cbz x9, 8f
    bl _item_enchanted
    cbnz w0, 9f
    ldr x0, [sp, #16]
    CSTR x1, "minecraft:stored_enchantments"
    add x2, sp, #64
    bl _item_comp_get
    cbz w0, 9f
    add x0, sp, #32
    add x1, sp, #64
    bl _nbtr_iter
    add x0, sp, #32
    add x1, sp, #64
    bl _nbtr_next
    cmp w0, #0
    cset w0, ne
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #112
    ret

.set GR_A, 0                    ; {u32, i32}[MAXENCH]
.set GR_B, 512
.set GR_SK, 1024
.set GR_ED, 1056                ; ED[2]
.set GR_VAL, 1120
.set GR_BYTES, 1136
; Lgrind_changed(MN*): GrindstoneMenu.computeResult
Lgrind_changed:
    ENTER GR_BYTES
    mov x19, x0
    ADR x28, wk
    add x9, sp, #GR_SK
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    INPUT x20, x19, 0
    INPUT x21, x19, 1
    ISEMPTY x20
    csel x20, xzr, x20, eq
    ISEMPTY x21
    csel x21, xzr, x21, eq
    orr x9, x20, x21
    cbz x9, 90f
    cbz x20, 1f
    ldr w9, [x20, #SK_COUNT]
    cmp w9, #1
    b.gt 90f
1:  cbz x21, 2f
    ldr w9, [x21, #SK_COUNT]
    cmp w9, #1
    b.gt 90f
    cbnz x20, 3f
    mov x20, x21                    ; only one: what is in it, without its enchantments
    mov x21, #0
2:  mov x0, x20
    bl Lany_ench
    cbz w0, 90f
    add x0, sp, #GR_SK
    mov x1, x20
    bl _item_copy
    mov x0, x20
    bl Lench_key
    add x1, x0, #1
    mov x0, x20
    add x2, sp, #GR_A
    bl Lench_read
    mov w22, w0
    b 80f

3:  ldr w9, [x20, #SK_ITEM]         ; two of a kind
    ldr w10, [x21, #SK_ITEM]
    cmp w9, w10
    b.ne 90f
    mov x0, x20
    bl Ldamage_of
    mov w22, w1
    sub w23, w1, w0
    mov x0, x21
    bl Ldamage_of
    cmp w22, w1
    csel w22, w22, w1, gt           ; durability
    sub w9, w1, w0
    add w23, w23, w9
    mov w9, #5
    mul w9, w22, w9
    mov w10, #100
    sdiv w9, w9, w10
    add w23, w23, w9                ; what is left
    mov w24, #1
    mov x0, x20
    bl _item_damageable
    cbnz w0, 4f
    mov x0, x20
    bl _item_max
    cmp w0, #2
    b.lt 90f
    ldr w9, [x20, #SK_DAMAGE]
    ldr w10, [x21, #SK_DAMAGE]
    cmp w9, w10
    b.ne 90f
    mov x0, x20
    mov x1, x21
    bl _item_same
    cbz w0, 90f
    mov w24, #2
4:  add x0, sp, #GR_SK
    mov x1, x20
    bl _item_copy
    str w24, [sp, #GR_SK+SK_COUNT]
    add x0, sp, #GR_SK
    bl _item_damageable
    cbz w0, 6f
    ldr w0, [x20, #SK_ITEM]
    bl _item_rec
    ldr w9, [x0, #IT_MAXDMG]
    cmp w9, w22
    mov x10, #TAG_INT
    csel x10, xzr, x10, eq          ; the item's own is not written
    add x1, sp, #GR_ED
    CSTR x9, "minecraft:max_damage"
    add x11, sp, #GR_VAL
    stp x9, x11, [x1]
    mov x9, #4
    stp x9, x10, [x1, #ED_LEN]
    CSTR x9, "!minecraft:max_damage"
    stp x9, xzr, [x1, #ED_SIZE]
    stp xzr, xzr, [x1, #ED_SIZE+ED_LEN]
    rev w9, w22
    str w9, [sp, #GR_VAL]
    add x0, sp, #GR_SK
    mov w2, #2
    bl _work_edit
    sub w9, w22, w23
    str w9, [sp, #GR_SK+SK_DAMAGE]
    add x0, sp, #GR_SK
    bl Ldamage_of
    str w0, [sp, #GR_SK+SK_DAMAGE]
6:  mov x0, x20
    bl Lench_key
    add x23, x0, #1
    mov x0, x20
    mov x1, x23
    add x2, sp, #GR_A
    bl Lench_read
    mov w22, w0
    mov x0, x21
    mov x1, x23
    add x2, sp, #GR_B
    bl Lench_read
    mov w23, w0
    add x24, sp, #GR_B
7:  cbz w23, 80f                    ; the other's too, a curse only when it is not there yet
    sub w23, w23, #1
    ldp w25, w26, [x24], #8
    mov w0, w25
    bl Lis_curse
    cbz w0, 71f
    add x0, sp, #GR_A
    mov w1, w25
    mov w2, w22
    bl Llevel_of
    cbnz x0, 7b
71: add x0, sp, #GR_A
    mov w1, w25
    mov w2, w26
    mov w3, w22
    bl Lraise
    mov w22, w0
    b 7b

80: mov w23, #0                     ; only curses stay: GrindstoneMenu.removeNonCursesFrom
    mov w24, #0
81: cmp w23, w22
    b.hs 82f
    add x9, sp, w23, uxtw #3
    ldr x25, [x9]
    add w23, w23, #1
    mov w0, w25
    bl Lis_curse
    cbz w0, 81b
    add x9, sp, w24, uxtw #3
    str x25, [x9]
    add w24, w24, #1
    b 81b
82: add x0, sp, #GR_SK
    bl Lench_key
    mov x1, x0
    add x0, sp, #GR_SK
    add x2, sp, #GR_A
    mov w3, w24
    bl Lench_write
    ldp w9, w10, [x28, #K_BOOK]
    ldr w11, [sp, #GR_SK]
    cmp w11, w10
    ccmp w24, #0, #0, eq
    csel w11, w9, w11, eq           ; an enchanted book with nothing in it is a book
    str w11, [sp, #GR_SK]
    mov w0, #0
83: cbz w24, 84f
    sub w24, w24, #1
    bl Lcost_more
    b 83b
84: mov w1, w0
    add x0, sp, #GR_SK
    bl Lset_cost
90: add x0, x19, #MN_CRAFT
    add x1, sp, #GR_SK
    bl _item_move
    LEAVE

; is_curse(w0 enchantment) -> 1 or 0. Leaf but for _tag_has.
Lis_curse:
    mov w1, w0
    ADR x9, wk
    ldr w0, [x9, #K_CURSE]
    b _tag_has

; grind_xp(const SK*) -> the lowest costs of its enchantments that are no curses, together
Lgrind_xp:
    ENTER MAXENCH*8
    mov x19, x0
    mov w20, #0
    ISEMPTY x19
    b.eq 9f
    bl Lench_key
    add x1, x0, #1
    mov x0, x19
    mov x2, sp
    bl Lench_read
    mov w21, w0
    mov x22, sp
1:  cbz w21, 9f
    sub w21, w21, #1
    ldp w23, w24, [x22], #8
    mov w0, w23
    bl Lis_curse
    cbnz w0, 1b
    mov w0, w23
    bl Lench
    ldp w9, w10, [x0, #EH_MINBASE]
    sub w24, w24, #1
    madd w9, w10, w24, w9
    add w20, w20, w9
    b 1b
9:  mov w0, w20
    LEAVE

; Lgrind_take(MN*): the experience in what goes, then both inputs
Lgrind_take:
    ENTER
    mov x19, x0
    INPUT x0, x19, 0
    bl Lgrind_xp
    mov w20, w0
    INPUT x0, x19, 1
    bl Lgrind_xp
    add w20, w20, w0
    ldr x21, [x19, #MN_LEVEL]
    cbz x21, 2f
    cmp w20, #0
    b.le 1f
    add w20, w20, #1                ; half of it, and up to as much again
    asr w20, w20, #1
    add x0, x21, #LVL_RNG
    mov w1, w20
    bl _lr_bound
    add w20, w20, w0
    mov x0, x19
    bl Lmiddle
    mov x0, x21
    mov w1, w20
    bl _xp_spawn
1:  mov x0, x19
    mov w1, #1042
    bl Levent
2:  mov x0, x19
    mov w1, #0
    mov w2, #0x7fffffff
    bl Luse_up
    mov x0, x19
    mov w1, #1
    mov w2, #0x7fffffff
    bl Luse_up
    LEAVE

; middle(MN*) -> d0-d2 the middle of the station's block. Leaf.
Lmiddle:
    ldp w9, w10, [x0, #MN_POS]
    ldr w11, [x0, #MN_POS+8]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d5, #0.5
    fadd d0, d0, d5
    fadd d1, d1, d5
    fadd d2, d2, d5
    ret

; take_sound(MN*, w1 sound): once a tick, however much a quick move takes
Ltake_sound:
    ADR x9, wk
    ldr w10, [x9, #K_SOUNDED]
    cbnz w10, 1f
    mov w10, #1
    str w10, [x9, #K_SOUNDED]
    tbnz w1, #31, 1f
    ldr x9, [x0, #MN_LEVEL]
    cbz x9, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x9, x1, [sp, #16]
    bl Lmiddle
    ldp x0, x1, [sp, #16]
    fmov s3, #1.0
    fmov s4, #1.0
    bl _lvl_sound
    ldp x29, x30, [sp], #32
1:  ret

; ---------------------------------------------------------------- smithing table

; smith_takes(const SK*, w1 input) -> 1 if some recipe takes it there
Lsmith_takes:
    ENTER 16
    ldr w19, [x0, #SK_ITEM]
    mov w20, w1
    mov w0, #SEC_RECIPES
    mov x1, sp
    bl _pack_sec
    mov x21, x0
    ldr x22, [sp]
    add x22, x22, x21
    ADR x9, wk
    ldr x23, [x9, #K_RECDATA]
1:  cmp x21, x22
    b.hs 8f
    ldrb w9, [x21, #RC_TYPE]
    ldr w10, [x21, #RC_ING]
    add x21, x21, #RC_SIZE
    cmp w9, #RT_SMITHING_TRANSFORM
    mov w11, #RT_SMITHING_TRIM
    ccmp w9, w11, #4, ne
    b.ne 1b
    add w10, w10, w20
    ldr w1, [x23, w10, uxtw #2]
    mov w0, w19
    bl Linword
    cbz w0, 1b
    b 9f
8:  mov w0, #0
9:  LEAVE

; Lsmith_changed(MN*): the result
Lsmith_changed:
    ENTER 32
    mov x19, x0
    INPUT x0, x19, 0
    INPUT x1, x19, 1
    INPUT x2, x19, 2
    mov x3, sp
    bl _recipe_smith
    tbz w0, #31, 1f
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
1:  add x0, x19, #MN_CRAFT
    mov x1, sp
    bl _item_move
    mov x0, x19
    bl Lsmith_error
    LEAVE

; Lsmith_error(MN*): all inputs are there and give nothing. Leaf.
Lsmith_error:
    mov w11, #1
    .irp i, 0, 1, 2
    INPUT x12, x0, \i
    ISEMPTY x12
    csel w11, wzr, w11, eq
    .endr
    add x12, x0, #MN_CRAFT
    ISEMPTY x12
    csel w11, w11, wzr, eq
    str w11, [x0, #MN_DATA]
    ret

; Lsmith_take(MN*)
Lsmith_take:
    ENTER
    mov x19, x0
    mov w20, #0
1:  mov x0, x19
    mov w1, w20
    mov w2, #1
    bl Luse_up
    add w20, w20, #1
    cmp w20, #3
    b.lo 1b
    mov x0, x19
    mov w1, #1044
    bl Levent
    LEAVE

; ---------------------------------------------------------------- stonecutter

.set MAXCUTS, 256
.zerofill __DATA,__bss,cutrec,MAXCUTS*4,2       ; only while the list is made: its recipes
.zerofill __DATA,__bss,cutsk,MAXCUTS*SK_SIZE,4  ; the list shown: what they make

; Lcuts_clear(): no recipes
Lcuts_clear:
    ENTER
    ADR x19, _work_wv
    ldr w20, [x19, #WV_COUNT]
    ADR x21, cutsk
    ldr x9, [x19, #WV_LIST]
    cmp x9, x21
    b.ne 2f
1:  cbz w20, 2f
    sub w20, w20, #1
    mov x0, x21
    bl _item_clear
    add x21, x21, #SK_SIZE
    b 1b
2:  str wzr, [x19, #WV_COUNT]
    str xzr, [x19, #WV_LIST]
    mov w9, #-1
    str w9, [x19, #WV_SEL]
    LEAVE

; Lcut_changed(MN*): another input item lists its recipes, none chosen. StonecutterMenu.slotsChanged
Lcut_changed:
    ENTER
    mov x19, x0
    ADR x28, wk
    INPUT x20, x19, 0
    ISEMPTY x20
    csel w9, wzr, w9, eq
    ldr w10, [x28, #K_CUTINPUT]
    cmp w9, w10
    b.eq 9f
    str w9, [x28, #K_CUTINPUT]
    mov w21, w9
    bl Lcuts_clear
    mov w9, #-1
    str w9, [x19, #MN_DATA]
    mov x0, x19
    bl Lown
    b.eq 1f
    add x0, x19, #MN_CRAFT
    bl _item_clear
1:  cbz w21, 9f
    mov x0, x20
    ADR x1, cutrec
    mov w2, #MAXCUTS
    bl _recipe_stonecut
    mov w9, #MAXCUTS
    cmp w0, w9
    csel w22, w0, w9, lo
    ADR x9, _work_wv
    str w22, [x9, #WV_COUNT]
    ADR x23, cutsk
    str x23, [x9, #WV_LIST]
    ADR x24, cutrec
2:  cbz w22, 9f
    sub w22, w22, #1
    ldr w0, [x24], #4
    mov x1, x23
    bl _recipe_result
    add x23, x23, #SK_SIZE
    b 2b
9:  LEAVE

; Lcut_result(MN*): what the chosen recipe makes. StonecutterMenu.setupResultSlot
Lcut_result:
    ENTER 32
    mov x19, x0
    bl Lown
    b.eq 9f
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    ldr w9, [x19, #MN_DATA]
    ADR x10, _work_wv
    ldr w10, [x10, #WV_COUNT]
    INPUT x11, x19, 0
    ldr w11, [x11, #SK_COUNT]
    cmp w9, w10
    ccmp w11, #0, #4, lo
    b.le 1f
    ADR x1, cutsk
    ubfiz x9, x9, #5, #32
    add x1, x1, x9
    mov x0, sp
    bl _item_copy
1:  add x0, x19, #MN_CRAFT
    mov x1, sp
    bl _item_move
9:  LEAVE

; Lcut_button(MN*, w1 recipe) -> 0 when it is the chosen one. StonecutterMenu.clickMenuButton
Lcut_button:
    ldr w9, [x0, #MN_DATA]
    cmp w9, w1
    b.eq 8f
    ADR x9, _work_wv
    ldr w10, [x9, #WV_COUNT]
    cmp w1, w10
    b.hs 7f
    str w1, [x0, #MN_DATA]
    str w1, [x9, #WV_SEL]
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lcut_result
    ldp x29, x30, [sp], #16
7:  mov w0, #1
    ret
8:  mov w0, #0
    ret

; Lcut_take(MN*)
Lcut_take:
    ENTER
    mov x19, x0
    mov w1, #0
    mov w2, #1
    bl Luse_up
    mov x0, x19
    bl Lcut_result
    ADR x9, wk
    ldr w1, [x9, #K_SNDCUT]
    mov x0, x19
    bl Ltake_sound
    LEAVE

; ---------------------------------------------------------------- loom

.set MAXPATS, 128
.zerofill __DATA,__bss,patid,MAXPATS*4,2        ; the patterns the loom shows, by registry id
.zerofill __DATA,__bss,patname,MAXPATS*8,3      ; and their names

; pats_add(w0 pattern id, or -1)
Lpats_add:
    tbnz w0, #31, 9f
    ADR x9, _work_wv
    ldr w10, [x9, #WV_COUNT]
    cmp w10, #MAXPATS
    b.hs 9f
    add w11, w10, #1
    str w11, [x9, #WV_COUNT]
    ADR x11, patid
    str w0, [x11, w10, uxtw #2]
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x10, [sp, #16]
    mov w1, w0
    CSTR x0, "minecraft:banner_pattern"
    bl _reg_name
    ldr x10, [sp, #16]
    ADR x11, patname
    str x0, [x11, x10, lsl #3]
    ldp x29, x30, [sp], #32
9:  ret

; pats_value(cstr): a pattern, or a tag of them with #
Lpats_value:
    ENTER 160
    mov x19, x0
    ldrb w9, [x19]
    cmp w9, #'#'
    b.eq 1f
    mov x1, x19
    CSTR x0, "minecraft:banner_pattern"
    bl _reg_find
    bl Lpats_add
    b 9f
1:  add x19, x19, #1
    bl _strlen
    cmp x0, #100
    b.hi 9f
    mov x0, sp
    CSTR x1, "minecraft:banner_pattern#"
    bl _stpcpy
    mov x20, x0
    mov x0, x19
    mov w1, #':'
    bl _strchr
    mov x9, x0
    mov x0, x20
    cbnz x9, 2f
    CSTR x1, "minecraft:"
    bl _stpcpy
2:  mov x1, x19
    bl _strcpy
    mov w0, #7
    mov x1, sp
    bl _tag_find
    tbnz w0, #31, 9f
    bl Ltagorder
    mov x20, x0
    mov w21, w1
3:  cbz w21, 9f
    sub w21, w21, #1
    ldr w0, [x20], #4
    bl Lpats_add
    b 3b
9:  LEAVE

; pats_list(const SK *pattern item, or 0): what can be chosen. LoomMenu.getSelectablePatterns
Lpats_list:
    ENTER 224
    ; [sp] NV, [sp,#48] NI, [sp,#80] text
    mov x19, x0
    ADR x9, _work_wv
    str wzr, [x9, #WV_COUNT]
    ADR x10, patname
    str x10, [x9, #WV_LIST]
    cbnz x19, 1f
    CSTR x0, "#minecraft:no_item_required"
    bl Lpats_value
    b 9f
1:  CSTR x1, "!minecraft:provides_banner_patterns"
    bl Lhas
    cbnz w0, 9f
    mov x0, x19
    CSTR x1, "minecraft:provides_banner_patterns"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 5f
    cmp w0, #TAG_STRING
    b.ne 2f
    mov x0, sp
    add x1, sp, #80
    mov x2, #128
    bl _nbtr_str
    tbnz w0, #31, 9f
    add x0, sp, #80
    bl Lpats_value
    b 9f
2:  cmp w0, #TAG_LIST
    b.ne 9f
    add x0, sp, #48
    mov x1, sp
    bl _nbtr_iter
3:  add x0, sp, #48
    mov x1, sp
    bl _nbtr_next
    cbz w0, 9f
    mov x0, sp
    add x1, sp, #80
    mov x2, #128
    bl _nbtr_str
    tbnz w0, #31, 3b
    add x0, sp, #80
    bl Lpats_value
    b 3b
5:  mov x0, x19                     ; the pack does not say it: minecraft:<x>_banner_pattern has pattern_item/<x>
    bl Litem_name
    mov x20, x0
    CSTR x1, "_banner_pattern"
    bl _strstr
    cbz x0, 9f
    sub x21, x0, x20
    subs x21, x21, #10
    b.ls 9f
    cmp x21, #80
    b.hi 9f
    add x0, sp, #80
    CSTR x1, "#minecraft:pattern_item/"
    bl _stpcpy
    mov x22, x0
    add x1, x20, #10
    mov x2, x21
    bl _memcpy
    strb wzr, [x22, x21]
    add x0, sp, #80
    bl Lpats_value
9:  LEAVE

; dye_of(const SK*, x1 text of 64) -> 1 with the colour it gives a banner: LoomMenu's dye slot
Ldye_of:
    ENTER 48
    mov x19, x0
    mov x20, x1
    ADR x9, wk
    ldr w0, [x9, #K_DYES]
    ldr w1, [x19, #SK_ITEM]
    bl _tag_has
    cbz w0, 9f
    mov x0, x19
    CSTR x1, "!minecraft:dye"
    bl Lhas
    cbnz w0, 8f
    mov x0, x19
    CSTR x1, "minecraft:dye"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #TAG_STRING
    b.ne 1f
    mov x0, sp
    mov x1, x20
    mov x2, #64
    bl _nbtr_str
    tbnz w0, #31, 8f
    mov x0, x20
    mov w1, #':'
    bl _strchr
    cbz x0, 7f
    add x1, x0, #1
    mov x2, #64
    mov x0, x20
    bl _memmove                     ; without its namespace
    b 7f
1:  mov x0, x19
    bl Litem_name
    add x21, x0, #10
    mov x0, x21
    CSTR x1, "_dye"
    bl _strstr
    cbz x0, 8f
    sub x22, x0, x21
    cmp x22, #60
    b.hi 8f
    mov x0, x20
    mov x1, x21
    mov x2, x22
    bl _memcpy
    strb wzr, [x20, x22]
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; layers(const SK*) -> how many patterns the banner has
Llayers:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    CSTR x1, "minecraft:banner_patterns"
    add x2, sp, #16
    bl _item_comp_get
    cmp w0, #TAG_LIST
    ldr w9, [sp, #16+NV_COUNT]
    csel w0, w9, wzr, eq
    ldp x29, x30, [sp], #64
    ret

; Lloom_result(MN*, w1 which pattern, or -1): one banner with it on top. LoomMenu.setupResultSlot
Lloom_result:
    ENTER 256
    ; [sp] SK, [sp,#32] ED[1], [sp,#64] NW, [sp,#96] NV, [sp,#144] colour
    mov x19, x0
    mov w20, w1
    bl Lown
    b.eq 9f
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    tbnz w20, #31, 8f
    INPUT x21, x19, 0
    INPUT x22, x19, 1
    ISEMPTY x21
    b.eq 8f
    ISEMPTY x22
    b.eq 8f
    mov x0, x22
    add x1, sp, #144
    bl Ldye_of
    cbz w0, 8f
    mov x0, sp
    mov x1, x21
    bl _item_copy
    mov w9, #1
    str w9, [sp, #SK_COUNT]
    str wzr, [sp, #96+NV_COUNT]
    mov x0, x21
    CSTR x1, "minecraft:banner_patterns"
    add x2, sp, #96
    bl _item_comp_get
    cmp w0, #TAG_LIST
    b.eq 1f
    str wzr, [sp, #96+NV_COUNT]
    stp xzr, xzr, [sp, #96+NV_PTR]
1:  add x0, sp, #64
    bl _nbtw_init
    add x0, sp, #64
    mov x1, #0
    mov w2, #TAG_COMPOUND
    bl _nbtw_byte
    add x0, sp, #64
    mov x1, #0
    ldr w2, [sp, #96+NV_COUNT]
    add w2, w2, #1
    bl _nbtw_int
    ldp x1, x2, [sp, #96+NV_PTR]
    subs x2, x2, x1
    b.eq 2f
    add x0, sp, #64
    bl _nbtw_raw
2:  add x0, sp, #64
    CSTR x1, "color"
    add x2, sp, #144
    bl _nbtw_string
    add x0, sp, #64
    CSTR x1, "pattern"
    ADR x9, patname
    ldr x2, [x9, w20, uxtw #3]
    bl _nbtw_string
    add x0, sp, #64
    bl _nbtw_end
    CSTR x9, "minecraft:banner_patterns"
    ldp x10, x11, [sp, #64+NW_BUF]
    stp x9, x10, [sp, #32]
    mov x12, #TAG_LIST
    stp x11, x12, [sp, #32+ED_LEN]
    mov x0, sp
    add x1, sp, #32
    mov w2, #1
    bl _work_edit
    add x0, sp, #64
    bl _nbtw_free
8:  add x0, x19, #MN_CRAFT
    mov x1, sp
    bl _item_move
9:  LEAVE

; Lloom_changed(MN*): LoomMenu.slotsChanged
Lloom_changed:
    ENTER
    mov x19, x0
    ADR x28, _work_wv
    INPUT x20, x19, 0
    INPUT x21, x19, 1
    str wzr, [x28, #WV_FLAGS]
    ISEMPTY x20
    b.eq 7f
    mov x0, x20
    bl Llayers
    cmp w0, #6
    cset w22, hs
    str w22, [x28, #WV_FLAGS]       ; WVF_FULL
    ISEMPTY x21
    b.eq 7f
    ldr w9, [x19, #MN_DATA]         ; the one chosen so far
    ldr w10, [x28, #WV_COUNT]
    mov w23, #-1
    cmp w9, w10
    b.hs 1f
    ADR x10, patid
    ldr w23, [x10, w9, uxtw #2]
1:  INPUT x0, x19, 2
    ISEMPTY x0
    csel x0, xzr, x0, eq
    bl Lpats_list
    ldr w10, [x28, #WV_COUNT]
    mov w24, #0
    cmp w10, #1
    b.eq 3f                         ; the only one is chosen
    tbnz w23, #31, 6f
    ADR x11, patid
2:  cmp w24, w10
    b.hs 6f
    ldr w9, [x11, w24, uxtw #2]
    cmp w9, w23
    b.eq 3f
    add w24, w24, #1
    b 2b
3:  cbnz w22, 6f
    b 8f
6:  mov w24, #-1
    b 8f
7:  str wzr, [x28, #WV_COUNT]
    mov w24, #-1
8:  str w24, [x19, #MN_DATA]
    str w24, [x28, #WV_SEL]
    mov x0, x19
    mov w1, w24
    bl Lloom_result
    LEAVE

; Lloom_button(MN*, w1 which) -> 1 or 0
Lloom_button:
    ADR x9, _work_wv
    ldr w10, [x9, #WV_COUNT]
    cmp w1, w10
    b.hs 8f
    str w1, [x0, #MN_DATA]
    str w1, [x9, #WV_SEL]
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lloom_result
    ldp x29, x30, [sp], #16
    mov w0, #1
    ret
8:  mov w0, #0
    ret

; Lloom_take(MN*)
Lloom_take:
    ENTER
    mov x19, x0
    mov w1, #0
    mov w2, #1
    bl Luse_up
    mov x0, x19
    mov w1, #1
    mov w2, #1
    bl Luse_up
    ADR x9, wk
    ldr w1, [x9, #K_SNDLOOM]
    mov x0, x19
    bl Ltake_sound
    LEAVE

; ---------------------------------------------------------------- cartography table

; What the level knows about a map, when somebody keeps maps: fn(w0 map id) -> w0 1 known, w1 1 locked, w2 scale.
; Without it the table makes nothing, as for a map nobody has data for.
.globl _work_map_fn
.zerofill __DATA,__common,_work_map_fn,8,3

; Lcarto_changed(MN*): CartographyTableMenu.slotsChanged and setupResultSlot
Lcarto_changed:
    ENTER 96
    ; [sp] SK, [sp,#32] ED[1], [sp,#64] value
    mov x19, x0
    ADR x28, wk
    INPUT x20, x19, 0
    INPUT x21, x19, 1
    ADR x9, _work_wv
    str wzr, [x9, #WV_FLAGS]
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    ISEMPTY x20
    b.eq 7f
    mov x0, x20
    CSTR x1, "!minecraft:map_id"
    bl Lcomp_int
    mov w22, w0
    mov x0, x20
    CSTR x1, "minecraft:map_id"
    bl Lhas
    cbz w0, 6f
    ADR x9, _work_map_fn
    ldr x9, [x9]
    cbz x9, 6f
    mov w0, w22
    blr x9
    cbz w0, 6f
    mov w22, w1                     ; locked
    mov w23, w2                     ; scale
    ldr w0, [x28, #K_EXTENDABLE]
    ldr w1, [x20, #SK_ITEM]
    bl _tag_has
    cmp w23, #4
    ccmp w0, #0, #4, lt
    cset w24, ne                    ; can be zoomed out
    mov w9, #WVF_MAP
    cmp w22, #0
    mov w10, #WVF_MAP|WVF_LOCKED
    csel w9, w9, w10, eq
    orr w10, w9, #WVF_LARGEST
    cmp w24, #0
    csel w9, w9, w10, ne
    ADR x10, _work_wv
    str w9, [x10, #WV_FLAGS]
    ISEMPTY x21
    b.eq 7f
    ldr w9, [x21, #SK_ITEM]
    mov w25, #2
    ldr w10, [x28, #K_MAP]
    cmp w9, w10
    b.eq 1f                         ; an empty map: a copy
    cbnz w22, 7f
    mov w25, #0
    ldr w10, [x28, #K_PANE]
    cmp w9, w10
    b.eq 1f                         ; a glass pane locks it
    ldr w10, [x28, #K_PAPER]
    cmp w9, w10
    ccmp w24, #0, #4, eq
    b.eq 7f
    mov w25, #1                     ; paper: one scale larger
1:  mov x0, sp
    mov x1, x20
    bl _item_copy
    mov w9, #2
    str w9, [sp, #SK_COUNT]
    cmp w25, #2
    b.eq 7f
    mov w9, #1
    str w9, [sp, #SK_COUNT]
    rev w9, w25
    str w9, [sp, #64]
    CSTR x9, "minecraft:map_post_processing"
    add x10, sp, #64
    stp x9, x10, [sp, #32]
    mov x9, #4
    mov x10, #TAG_INT
    stp x9, x10, [sp, #32+ED_LEN]
    mov x0, sp
    add x1, sp, #32
    mov w2, #1
    bl _work_edit
    b 7f
6:  ISEMPTY x21                     ; nothing is known: what is there stays while both inputs are
    b.ne 9f
7:  mov x0, x19
    bl Lown
    b.eq 8f
    add x0, x19, #MN_CRAFT
    mov x1, sp
    bl _item_move
    b 9f
8:  mov x0, sp
    bl _item_clear
9:  LEAVE

; Lcarto_take(MN*)
Lcarto_take:
    ENTER
    mov x19, x0
    mov w1, #0
    mov w2, #1
    bl Luse_up
    mov x0, x19
    mov w1, #1
    mov w2, #1
    bl Luse_up
    ADR x9, wk
    ldr w1, [x9, #K_SNDCARTO]
    mov x0, x19
    bl Ltake_sound
    LEAVE

; ---------------------------------------------------------------- beacon: its menu

.set BN_LEVELS, BE_DATA         ; i32. The first three are the menu's data in its order
.set BN_FIRST, BE_DATA+4        ; effect id + 1, 0 none
.set BN_SECOND, BE_DATA+8
.set BN_LASTY, BE_DATA+12       ; i32 how far up the beam is looked at
.set BN_BEAM, BE_DATA+16        ; BM*: the beam as it stands
.set BN_CHECK, BE_DATA+24       ; BM*: the one being looked at
.set BM_COUNT, 0                ; u32, u32 room, then {u32 RGB, i32 height} from the beacon up
.set BM_LIST, 8

; power_level(w0 effect + 1, or 0) -> layers its power needs: 0 for none, 1 to 4, a lot for others. Leaf.
Lpower_level:
    cbz w0, 9f
    sub w0, w0, #1
    ADR x9, wk
    add x9, x9, #K_POWERS
    mov w10, #0
1:  ldr w11, [x9, w10, uxtw #2]
    cmp w11, w0
    b.eq 2f
    add w10, w10, #1
    cmp w10, #6
    b.lo 1b
    mov w0, #0x7fffffff
    ret
2:  mov w0, #1                      ; speed, haste; resistance, jump boost; strength; regeneration
    cmp w10, #2
    cinc w0, w0, hs
    cmp w10, #4
    cinc w0, w0, hs
    cmp w10, #5
    cinc w0, w0, hs
9:  ret

; Lbeacon_powers(MN*, w1 primary + 1, w2 secondary + 1) -> 1 when it took them: BeaconMenu.updateEffects,
; BeaconBlockEntity.validateEffects
Lbeacon_powers:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    INPUT x22, x19, 0
    ISEMPTY x22
    b.eq 8f
    ldr w22, [x19, #MN_DATA]
    cbz w21, 1f
    cmp w22, #4
    b.lt 8f
1:  mov w0, w20
    bl Lpower_level
    mov w23, w0
    mov w0, w21
    bl Lpower_level
    cmp w23, w22
    b.gt 8f
    cmp w0, w22
    b.gt 8f
    cmp w23, #4
    b.ge 8f
    sub w9, w0, #1                  ; a second power of the lower levels must be the first one
    cmp w9, #3
    ccmp w20, w21, #4, lo
    b.ne 8f
    mov x0, x19
    bl Lown
    mov w0, #1
    b.eq 9f
    stp w20, w21, [x19, #MN_DATA+4]
    mov x0, x19
    mov w1, #0
    mov w2, #1
    bl Luse_up
    ldr x22, [x19, #MN_BE]
    cbz x22, 7f
    stp w20, w21, [x22, #BN_FIRST]
    mov x0, x22
    bl _lvl_be_changed
    ldr x9, [x22, #BN_BEAM]
    cbz x9, 7f
    ldr w9, [x9]
    cbz w9, 7f
    mov x0, x22
    mov w1, #3
    bl Lbeacon_sound
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; ---------------------------------------------------------------- beacon: its block
; BeaconBlockEntity (g/blocks/beacon.rs tick_beacon). blockent.s keeps, saves and ticks it.

Lbeacon_sounds:
    .asciz "minecraft:block.beacon.ambient"
    .asciz "minecraft:block.beacon.activate"
    .asciz "minecraft:block.beacon.deactivate"
    .asciz "minecraft:block.beacon.power_select"
    .byte 0
    .p2align 2
Ldyergb:
    .long 0xF9FFFE, 0xF9801D, 0xC74EBD, 0x3AB3DA, 0xFED83D, 0x80C71F, 0xF38BAA, 0x474F52
    .long 0x9D9D97, 0x169C9C, 0x8932B8, 0x3C44AA, 0x835432, 0x5E7C16, 0xB02E26, 0x1D1D21
Ldyenames:
    .asciz "white"
    .asciz "orange"
    .asciz "magenta"
    .asciz "light_blue"
    .asciz "yellow"
    .asciz "lime"
    .asciz "pink"
    .asciz "gray"
    .asciz "light_gray"
    .asciz "cyan"
    .asciz "purple"
    .asciz "blue"
    .asciz "brown"
    .asciz "green"
    .asciz "red"
    .asciz "black"
    .p2align 2

; Lbeam_init(): fills wbeam: the beacon itself, stained glass and its panes
Lbeam_init:
    ENTER 80
    ADR x19, wbeam
    CSTR x0, "minecraft:beacon"
    bl _blk_find
    tbnz w0, #31, 1f
    mov w9, #1
    strb w9, [x19, w0, uxtw]
1:  adr x20, Ldyenames
    mov w21, #1
2:  mov w22, #2
3:  str x20, [sp]
    add x0, sp, #16
    mov x1, #64
    CSTR x2, "minecraft:%s_stained_glass"
    CSTR x9, "minecraft:%s_stained_glass_pane"
    cmp w22, #1
    csel x2, x9, x2, eq
    bl _snprintf
    add x0, sp, #16
    bl _blk_find
    tbnz w0, #31, 4f
    strb w21, [x19, w0, uxtw]
4:  subs w22, w22, #1
    b.ne 3b
    mov x0, x20
    bl _strlen
    add x20, x20, x0
    add x20, x20, #1
    add w21, w21, #1
    cmp w21, #17
    b.lo 2b
    LEAVE

; Lbeacon_own(w0 effect id + 1) -> it, or 0 when no beacon gives it
Lbeacon_own:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    bl Lpower_level
    ldr w9, [sp, #16]
    cmp w0, #4
    csel w0, w9, wzr, ls
    ldp x29, x30, [sp], #32
    ret

; Lbeacon_sound(BE*, w1 which of K_SNDBEACON)
Lbeacon_sound:
    ldp w9, w10, [x0, #BE_POS]
    ldr w11, [x0, #BE_POS+8]
    ldr x0, [x0, #BE_LEVEL]
    ADR x12, wk
    add x12, x12, #K_SNDBEACON
    ldr w1, [x12, w1, uxtw #2]
    tbnz w1, #31, 1f
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    fmov s3, #1.0
    fmov s4, #1.0
    b _lvl_sound
1:  ret

; Lbeam_push(BE*, w1 RGB): one more section, one block high, for the beam being looked at
Lbeam_push:
    ENTER
    mov x19, x0
    mov w20, w1
    ldr x21, [x19, #BN_CHECK]
    cbz x21, 1f
    ldp w22, w23, [x21]
    cmp w22, w23
    b.lo 2f
    lsl w23, w23, #1
    b 3f
1:  mov w22, #0
    mov w23, #6
3:  ubfiz x0, x23, #3, #32
    add x0, x0, #BM_LIST
    bl _rt_alloc
    mov x24, x0
    cbz x21, 4f
    mov x1, x21
    ubfiz x2, x22, #3, #32
    add x2, x2, #BM_LIST
    bl _memcpy
    mov x0, x21
    bl _rt_free
4:  mov x21, x24
    str w23, [x21, #4]
    str x21, [x19, #BN_CHECK]
2:  add x9, x21, w22, uxtw #3
    mov w10, #1
    stp w20, w10, [x9, #BM_LIST]
    add w22, w22, #1
    str w22, [x21]
    LEAVE

; Lsurface(LVL*, w1 x, w2 z) -> y above the highest block that is not air: Heightmap WORLD_SURFACE
Lsurface:
    ENTER
    ldp w19, w20, [x0, #LVL_DMINY]
    add w20, w20, w19               ; behind the highest
    mov x21, x0
    mov w22, w1
    mov w23, w2
    asr w1, w1, #4
    asr w2, w2, #4
    bl _lvl_chunk
    cbz x0, 8f
    ldr w9, [x0, #CH_MAXY]
    cmp w20, w9
    csel w20, w20, w9, lt
1:  cmp w20, w19
    b.le 8f
    mov x0, x21
    mov w1, w22
    sub w2, w20, #1
    mov w3, w23
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tbz w9, #11, 9f                 ; SF_AIR
    sub w20, w20, #1
    b 1b
8:  mov w20, w19
9:  mov w0, w20
    LEAVE

; Lbeacon_base(BE*) -> how many layers of its pyramid are whole, 0 to 4
Lbeacon_base:
    ENTER
    ldp w19, w20, [x0, #BE_POS]
    ldr w21, [x0, #BE_POS+8]
    ldr x22, [x0, #BE_LEVEL]
    ADR x9, wk
    ldr w27, [x9, #K_BASE]
    ldr w28, [x22, #LVL_DMINY]
    mov w23, #1
1:  sub w9, w20, w23
    cmp w9, w28
    b.lt 8f
    neg w24, w23
2:  neg w25, w23
3:  mov x0, x22
    add w1, w19, w24
    sub w2, w20, w23
    add w3, w21, w25
    bl _lvl_get
    bl _st_rec
    ldrh w1, [x0, #ST_BLOCK]
    mov w0, w27
    bl _tag_has
    cbz w0, 8f
    add w25, w25, #1
    cmp w25, w23
    b.le 3b
    add w24, w24, #1
    cmp w24, w23
    b.le 2b
    add w23, w23, #1
    cmp w23, #4
    b.ls 1b
8:  sub w0, w23, #1
    LEAVE

; Lbeacon_effects(BE*): the player in its range gets its powers
Lbeacon_effects:
    ENTER 16
    mov x19, x0
    ldr w0, [x19, #BN_FIRST]
    bl Lbeacon_own
    cbz w0, 9f
    mov w20, w0
    ldr w0, [x19, #BN_SECOND]
    bl Lbeacon_own
    mov w21, w0
    ldr w22, [x19, #BN_LEVELS]
    ADR x9, wk
    ldr x9, [x9, #K_PL]
    cbz x9, 9f
    ldp d0, d1, [x9, #PL_POS]       ; his box against the block's, wider by the range and as high as the world
    ldr d2, [x9, #PL_POS+16]
    ldr d3, 7f
    PLHEIGHT s4, x9
    fcvt d4, s4
    mov w11, #10
    madd w11, w22, w11, w11
    scvtf d6, w11                   ; range
    ldp w12, w13, [x19, #BE_POS]
    ldr w14, [x19, #BE_POS+8]
    ldr x15, [x19, #BE_LEVEL]
    ldr w15, [x15, #LVL_DHEIGHT]
    fmov d7, #1.0
    scvtf d16, w12
    scvtf d17, w13
    scvtf d18, w14
    scvtf d19, w15
.macro INSIDE lo, hi, at, up
    fadd d20, \at, d7
    fadd d20, d20, d6
.ifnb \up
    fadd d20, d20, \up
.endif
    fcmp \lo, d20
    b.pl 9f
    fsub d20, \at, d6
    fcmp \hi, d20
    b.le 9f
.endm
    fsub d21, d0, d3
    fadd d22, d0, d3
    INSIDE d21, d22, d16
    fadd d22, d1, d4
    INSIDE d1, d22, d17, d19
    fsub d21, d2, d3
    fadd d22, d2, d3
    INSIDE d21, d22, d18
    sub w9, w20, #1
    cmp w22, #4                     ; both the same at a whole pyramid: the second level of it
    ccmp w20, w21, #0, ge
    cset w10, eq
    stp w9, w10, [sp]
    lsl w11, w22, #1
    add w11, w11, #9
    mov w12, #20
    mul w11, w11, w12
    mov w12, #7                     ; ambient, with particles and icon
    stp w11, w12, [sp, #8]
    ADR x23, wk
    ldr x0, [x23, #K_VT]
    mov x1, sp
    bl _vit_effect_add
    cmp w22, #4
    b.lt 9f
    cbz w21, 9f
    cmp w21, w20
    b.eq 9f
    sub w9, w21, #1
    stp w9, wzr, [sp]
    ldr x0, [x23, #K_VT]
    mov x1, sp
    bl _vit_effect_add
9:  LEAVE
    .p2align 3
7:  .quad 0x3fd3333340000000        ; 0.3f

; Lbeacon_made(BE*): it has just gone on. A player near it has built it: beacon.rs beacon_constructed
Lbeacon_made:
    ldr w1, [x0, #BN_LEVELS]
    ADR x9, wk
    ldr x9, [x9, #K_PL]
    cbz x9, 9f
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    ldr d3, 7b
    PLHEIGHT s4, x9
    fcvt d4, s4
    ldp w12, w13, [x0, #BE_POS]
    ldr w14, [x0, #BE_POS+8]
    scvtf d16, w12
    scvtf d17, w13
    scvtf d18, w14
    fmov d5, #10.0
    fmov d6, #5.0
    fmov d7, #9.0
.macro NEAR lo, hi, at, up, down
    fadd d20, \at, \up
    fcmp \lo, d20
    b.pl 9f
    fsub d20, \at, \down
    fcmp \hi, d20
    b.le 9f
.endm
    fsub d21, d0, d3
    fadd d22, d0, d3
    NEAR d21, d22, d16, d5, d5
    fadd d22, d1, d4
    NEAR d1, d22, d17, d6, d7
    fsub d21, d2, d3
    fadd d22, d2, d3
    NEAR d21, d22, d18, d5, d5
    mov w0, #TR_CONSTRUCT_BEACON
    b _adv_num
9:  ret

; Lbeacon_tick(BE*)
Lbeacon_tick:
    ENTER
    mov x19, x0
    ldr x20, [x19, #BE_LEVEL]
    ldp w21, w22, [x19, #BE_POS]
    ldr w23, [x19, #BE_POS+8]
    ldr w24, [x19, #BN_LASTY]
    cmp w24, w22
    b.ge 1f
    bl Lnobeam
    sub w24, w22, #1
1:  mov x0, x20
    mov w1, w21
    mov w2, w23
    bl Lsurface
    mov w25, w0
    mov w26, #10                    ; blocks in a tick
2:  add w9, w24, #1
    cmp w9, w25
    b.gt 5f
    mov x0, x20
    mov w1, w21
    mov w2, w9
    mov w3, w23
    bl _lvl_get
    bl _st_rec
    mov x27, x0
    ldrh w28, [x0, #ST_BLOCK]
    ADR x9, wbeam
    ldrb w9, [x9, w28, uxtw]
    ldr x10, [x19, #BN_CHECK]
    cbz x10, 21f
    ldr w11, [x10]
    add x12, x10, w11, uxtw #3      ; behind the last section
    cbnz w9, 3f
    cbz w11, 22f
    ldrb w13, [x27, #ST_DAMP]
    cmp w13, #15
    b.lo 4f
    ADR x13, wk
    ldr w13, [x13, #K_BEDROCK]
    cmp w28, w13
    b.eq 4f
22: bl Lnobeam                      ; something keeps the light off
    mov w24, w25
    b 5f
21: cbz w9, 22b
    mov w11, #0
3:  adr x13, Ldyergb-4
    ldr w1, [x13, w9, uxtw #2]
    cmp w11, #1
    b.ls 31f
    ldr w14, [x12]                  ; BM_LIST - 8: the last section's colour
    cmp w14, w1
    b.eq 4f
    eor w15, w14, w1                ; ARGB.average: half of the sum, each channel by itself
    and w15, w15, #0xfefefefe
    and w1, w14, w1
    add w1, w1, w15, lsr #1
31: mov x0, x19
    bl Lbeam_push
    b 41f
4:  ldr w13, [x12, #4]
    add w13, w13, #1
    str w13, [x12, #4]
41: add w24, w24, #1
    subs w26, w26, #1
    b.ne 2b
5:  str w24, [x19, #BN_LASTY]
    ldr w26, [x19, #BN_LEVELS]      ; as they were
    ldr w27, [x20, #LVL_AUTH]
    ldr x9, [x20, #LVL_TIME]
    mov x10, #80
    sdiv x11, x9, x10
    msub x11, x11, x10, x9
    cbnz x11, 6f
    ldr x9, [x19, #BN_BEAM]
    cbz x9, 6f
    ldr w9, [x9]
    cbz w9, 6f
    mov x0, x19
    bl Lbeacon_base
    str w0, [x19, #BN_LEVELS]
    cbz w0, 6f
    cbz w27, 6f
    mov x0, x19
    bl Lbeacon_effects
    adr x0, Lbeacon_effects
    mov x1, x19
    bl _srv_each                    ; serve.s: and for each guest
    mov x0, x19
    mov w1, #0
    bl Lbeacon_sound
6:  cmp w24, w25
    b.lt 9f
    ldr w9, [x20, #LVL_DMINY]       ; looked at all of it: from the bottom again
    sub w9, w9, #1
    str w9, [x19, #BN_LASTY]
    ldp x9, x10, [x19, #BN_BEAM]
    stp x10, x9, [x19, #BN_BEAM]
    bl Lnobeam
    cbz w27, 9f
    ldr w9, [x19, #BN_LEVELS]
    cmp w26, #0
    cset w10, gt
    cmp w9, #0
    cset w9, gt
    cmp w9, w10
    b.eq 9f
    mov w1, #2
    sub w1, w1, w9                  ; 1 it starts, 2 it stops
    mov x0, x19
    bl Lbeacon_sound
    ldr w9, [x19, #BN_LEVELS]
    cbz w9, 9f
    mov x0, x19
    bl Lbeacon_made
9:  mov w0, #0
    LEAVE
Lnobeam:                            ; x19 BE*: nothing seen yet. Leaf
    ldr x9, [x19, #BN_CHECK]
    cbz x9, 1f
    str wzr, [x9]
1:  ret

; ---------------------------------------------------------------- brewing stand
; crates/horizon-client-render/src/brewing.rs, game/blocks/stations.rs tick_brewing_stand. blockent.s keeps, saves
; and ticks the block; what a slot takes and what a tick does is here.

.set BS_TIME, BE_DATA           ; i32 ticks left. The first four are the menu's data in its order
.set BS_FUEL, BE_DATA+4         ; i32 brews left
.set BS_TOTAL, BE_DATA+8        ; i32
.set BS_TOTALFUEL, BE_DATA+12   ; i32
.set BS_SPEED, BE_DATA+16       ; f32
.set BS_ING, BE_DATA+20         ; u32 the item this brew began with
.set BS_BOTTLES, BE_DATA+32     ; u32 bits 0-2 what the block state shows, bit 3 known

; Lpotion(const SK*) -> its potion's id + 1, 0 without one
Lpotion:
    ENTER 256                       ; NV, NV at 48, text at 96
    CSTR x1, "minecraft:potion_contents"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 9f
    mov x19, sp
    cmp w0, #TAG_STRING             ; the short form is only the name
    b.eq 1f
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    add x19, sp, #48
    mov x0, x19
    mov x1, sp
    CSTR x2, "potion"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 8f
1:  add x20, sp, #96+16             ; room for a namespace in front
    mov x0, x19
    mov x1, x20
    mov x2, #140
    bl _nbtr_str
    cmp x0, #0
    b.le 8f
    mov x0, x20
    mov w1, #':'
    bl _strchr
    cbnz x0, 2f
    CSTR x9, "minecraft:"
    ldr x10, [x9]
    ldrh w11, [x9, #8]
    sub x20, x20, #10
    str x10, [x20]
    strh w11, [x20, #8]
2:  CSTR x0, "minecraft:potion"
    mov x1, x20
    bl _reg_find
    cmp w0, #0
    csinc w0, wzr, w0, lt
    b 9f
8:  mov w0, #0
9:  LEAVE

; Lbrew_part(w0 item, w1 0 bottle or 1 reagent) -> 1 if some recipe has it there
Lbrew_part:
    ENTER
    mov w19, w0
    mov w20, w1
    ADR x9, wk
    ldp x21, x22, [x9, #K_BREWS]
    ldr x23, [x9, #K_RECDATA]
1:  cmp x21, x22
    b.hs 8f
    ldrb w9, [x21, #RC_TYPE]
    ldr w10, [x21, #RC_ING]
    add x21, x21, #RC_SIZE
    cmp w9, #RT_BREWING
    b.ne 1b
    add w10, w10, w20
    ldr w1, [x23, w10, uxtw #2]
    mov w0, w19
    bl Linword
    cbz w0, 1b
    b 9f
8:  mov w0, #0
9:  LEAVE

; Lbrew_find(w0 bottle's item, w1 its potion + 1, w2 reagent's item, w3 its potion + 1) -> recipe or -1
Lbrew_find:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    ADR x9, wk
    ldp x23, x24, [x9, #K_BREWS]
    ldr x25, [x9, #K_RECDATA]
    sub x23, x23, #RC_SIZE
1:  add x23, x23, #RC_SIZE
    cmp x23, x24
    b.hs 8f
    ldrb w9, [x23, #RC_TYPE]
    cmp w9, #RT_BREWING
    b.ne 1b
    ldr w9, [x23, #RC_ING]
    add x26, x25, w9, uxtw #2       ; {bottle, reagent, components, bottle's potion, reagent's, ..}
    ldp w9, w10, [x26, #12]
    cmp w9, #0
    ccmp w9, w20, #4, ne
    b.ne 1b
    cmp w10, #0
    ccmp w10, w22, #4, ne
    b.ne 1b
    ldr w1, [x26, #4]
    mov w0, w21
    bl Linword
    cbz w0, 1b
    ldr w1, [x26]
    mov w0, w19
    bl Linword
    cbz w0, 1b
    ADR x9, wk
    ldr x9, [x9, #K_RECS]
    sub x0, x23, x9
    mov w9, #RC_SIZE
    udiv x0, x0, x9
    b 9f
8:  mov w0, #-1
9:  LEAVE

; Lbrew_fuel(const SK*) -> w0 1 if it is fuel, w1 its uses, s0 its speed. A provider the stack names or builds
; itself counts as the default ones: 20 and 1
Lbrew_fuel:
    ENTER 96                        ; NV, NV at 48
    mov x19, x0
    CSTR x1, "!minecraft:brewing_fuel"
    bl Lhas
    cbnz w0, 8f
    mov x0, x19
    CSTR x1, "minecraft:brewing_fuel"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 3f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "speed_multiplier"
    bl _nbtr_get
    cbz w0, 8f
    fmov s8, #1.0
    cmp w0, #TAG_STRING
    b.hs 1f
    add x0, sp, #48
    bl _nbtr_num
    fcvt s8, d0
1:  add x0, sp, #48
    mov x1, sp
    CSTR x2, "uses"
    bl _nbtr_get
    cbz w0, 8f
    mov w1, #20
    cmp w0, #TAG_STRING
    b.hs 2f
    add x0, sp, #48
    bl _nbtr_int
    mov w1, w0
2:  fmov s0, s8
    mov w0, #1
    b 9f
3:  ldr w0, [x19, #SK_ITEM]
    bl _item_rec
    ldrb w1, [x0, #IT_BREWFUEL]
    fmov s0, #1.0
    cmp w1, #0
    cset w0, ne
    b 9f
8:  mov w0, #0
9:  LEAVE

; Lbrew_use(BE*, w1 slot): one of the slot's items is used up. What it leaves behind stays in the slot when that
; is empty now, else it falls out
Lbrew_use:
    ENTER 32
    mov x19, x0
    add x20, x19, #BE_ITEMS
    add x20, x20, w1, uxtw #4
    add x20, x20, w1, uxtw #4
    ldr w0, [x20, #SK_ITEM]
    bl _item_rec
    ldrh w21, [x0, #IT_REMAINDER]
    ldr w9, [x20, #SK_COUNT]
    subs w9, w9, #1
    b.gt 1f
    mov x0, x20
    mov w1, w21
    mov w2, #1
    bl _item_set
    b 9f
1:  str w9, [x20, #SK_COUNT]
    cbz w21, 9f
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov w9, #1
    stp w21, w9, [sp]
    mov x0, x19
    mov x1, sp
    bl _be_drop
9:  LEAVE

; Lbrew_make(w0 recipe, SK*): the stack becomes what it makes
Lbrew_make:
    ENTER 192                       ; ED, bytes of {potion: ..} at 32
    mov x19, x1
    ADR x9, wk
    ldr x20, [x9, #K_RECS]
    mov w10, #RC_SIZE
    umaddl x20, w0, w10, x20
    ldr x21, [x9, #K_RECDATA]
    mov x0, x19
    ldp w1, w2, [x20, #RC_RESULT]
    cmp w2, #1
    csinc w2, w2, wzr, hi
    bl _item_set
    ldr w9, [x20, #RC_ING]
    add x9, x21, w9, uxtw #2
    ldr w1, [x9, #20]
    cbz w1, 9f
    sub w1, w1, #1
    CSTR x0, "minecraft:potion"
    bl _reg_name
    mov x22, x0
    bl _strlen
    cmp x0, #140
    b.hi 9f
    mov x23, x0
    add x24, sp, #32
    MOV32 w9, 0x70060008            ; a string named "potion"
    str w9, [x24]
    MOV32 w9, 0x6f69746f            ; "otio"
    str w9, [x24, #4]
    mov w9, #'n'
    strb w9, [x24, #8]
    rev16 w9, w23
    strh w9, [x24, #9]
    add x0, x24, #11
    mov x1, x22
    mov x2, x23
    bl _memcpy
    add x9, x24, x23
    strb wzr, [x9, #11]
    add x10, x23, #12
    CSTR x9, "minecraft:potion_contents"
    stp x9, x24, [sp, #ED_KEY]
    mov w9, #TAG_COMPOUND
    stp x10, x9, [sp, #ED_LEN]
    mov x0, x19
    mov x1, sp
    mov w2, #1
    bl _work_edit
9:  LEAVE

; Lbrew_go(BE*, w1 1 = do it) -> 1 if a bottle has a recipe with what is in the top slot. Doing it turns each such
; bottle into what the recipe makes
Lbrew_go:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, #0                     ; the answer
    add x22, x19, #BE_ITEMS+3*SK_SIZE
    ISEMPTY x22
    b.eq 9f
    mov w23, #0
    ldr w24, [x22, #SK_ITEM]
    mov x0, x22
    bl Lpotion
    mov w25, w0
1:  add x26, x19, #BE_ITEMS
    add x26, x26, w23, uxtw #4
    add x26, x26, w23, uxtw #4
    ISEMPTY x26
    b.eq 2f
    mov x0, x26
    bl Lpotion
    mov w1, w0
    ldr w0, [x26, #SK_ITEM]
    mov w2, w24
    mov w3, w25
    bl Lbrew_find
    tbnz w0, #31, 2f
    mov w21, #1
    cbz w20, 9f
    mov x1, x26
    bl Lbrew_make
2:  add w23, w23, #1
    cmp w23, #3
    b.lo 1b
9:  mov w0, w21
    LEAVE

; Lbrew_tick(BE*) -> 1 when it changed: BrewingStandBlockEntity.serverTick
Lbrew_tick:
    ENTER
    mov x19, x0
    mov w20, #0                     ; changed
    ldr w9, [x19, #BS_FUEL]
    cmp w9, #0
    b.gt 1f
    add x0, x19, #BE_ITEMS+4*SK_SIZE
    ISEMPTY x0
    b.eq 1f
    bl Lbrew_fuel
    cbz w0, 1f
    str w1, [x19, #BS_FUEL]
    str w1, [x19, #BS_TOTALFUEL]
    str s0, [x19, #BS_SPEED]
    mov x0, x19
    mov w1, #4
    bl Lbrew_use
    mov w20, #1
1:  mov x0, x19
    mov w1, #0
    bl Lbrew_go
    mov w21, w0
    ldr w22, [x19, #BE_ITEMS+3*SK_SIZE+SK_ITEM]
    ldr w9, [x19, #BS_TIME]
    cmp w9, #0
    b.le 3f
    mov w20, #1
    sub w9, w9, #1
    str w9, [x19, #BS_TIME]
    cbz w21, 2f
    cbz w9, 4f
    ldr w10, [x19, #BS_ING]
    cmp w10, w22
    b.eq 5f
2:  str wzr, [x19, #BS_TIME]
    b 5f
3:  cbz w21, 5f
    ldr w9, [x19, #BS_FUEL]
    cmp w9, #0
    b.le 5f
    sub w9, w9, #1
    str w9, [x19, #BS_FUEL]
    ldr s0, [x19, #BS_SPEED]
    fmov s1, #1.0
    fcmp s0, #0.0
    fcsel s0, s0, s1, gt
    MOV32 w9, 0x43c80000            ; 400
    fmov s1, w9
    fdiv s0, s1, s0
    fcvtps w9, s0
    str w9, [x19, #BS_TIME]
    str w9, [x19, #BS_TOTAL]
    str w22, [x19, #BS_ING]
    mov w20, #1
    b 5f
4:  mov x0, x19                     ; doBrew
    mov w1, #1
    bl Lbrew_go
    mov x0, x19
    mov w1, #3
    bl Lbrew_use
    ldr x0, [x19, #BE_LEVEL]
    cbz x0, 5f
    MOV32 w1, 1035
    ldp w2, w3, [x19, #BE_POS]
    ldr w4, [x19, #BE_POS+8]
    mov w5, #0
    bl _lvl_event
5:  ; the bottles the block shows
    mov w21, #8
    .irp n, 0, 1, 2
    add x9, x19, #BE_ITEMS+\n*SK_SIZE
    ldp w10, w11, [x9]
    cmp w11, #0
    ccmp w10, #0, #4, gt
    cset w10, ne
    orr w21, w21, w10, lsl #\n
    .endr
    ldr w9, [x19, #BS_BOTTLES]
    cmp w9, w21
    b.eq 9f
    str w21, [x19, #BS_BOTTLES]
    mov w20, #1
    ldr x0, [x19, #BE_LEVEL]
    cbz x0, 9f
    ldp w1, w2, [x19, #BE_POS]
    ldr w3, [x19, #BE_POS+8]
    bl _lvl_get
    mov w22, w0
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    ADR x10, wk
    ldr w10, [x10, #K_STAND]
    cmp w9, w10
    b.ne 9f
    .irp n, 0, 1, 2
    CSTR x9, "false"
    CSTR x2, "true"
    tst w21, #1<<\n
    csel x2, x2, x9, ne
    CSTR x1, "has_bottle_\n"
    mov w0, w22
    bl _st_with
    mov w22, w0
    .endr
    str w22, [x19, #BE_STATE]
    ldr x0, [x19, #BE_LEVEL]
    ldp w1, w2, [x19, #BE_POS]
    ldr w3, [x19, #BE_POS+8]
    mov w4, w22
    mov w5, #UPD_CLIENTS
    bl _lvl_set
9:  mov w0, w20
    LEAVE

; Lbrew_accepts(w0 slot, const SK*) -> 1 if automation may put it there, the slot's own stack aside
Lbrew_accepts:
    mov w9, w0
    mov x0, x1
    mov w1, #WR_BOTTLE
    cmp w9, #3
    b.lo Ltakes
    cinc w1, w1, hs
    cmp w9, #4
    cinc w1, w1, hs
    b Ltakes

; Lquick_brew: Lh_quick for it
Lquick_brew:
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov w3, #1
    mov w22, #5
    mov w23, #41
    cmp w20, #5
    b.lo 8f
    mov x0, x21
    mov w1, #WR_BREWFUEL
    bl Ltakes
    cbz w0, 1f
    mov x0, x19
    mov x1, x21
    mov w2, #4
    mov w3, #5
    mov w4, #0
    bl _menu_move_to
    cbnz w0, 7f
    mov x0, x21
    mov w1, #WR_REAGENT
    bl Ltakes
    cbnz w0, 11f
    b 9f
1:  mov x0, x21
    mov w1, #WR_REAGENT
    bl Ltakes
    cbz w0, 2f
11: mov w22, #3
    mov w23, #4
    b 6f
2:  mov x0, x21
    mov w1, #WR_BOTTLE
    bl Ltakes
    cbz w0, 3f
    mov w22, #0
    mov w23, #3
    b 6f
3:  mov w22, #32                    ; between the inventory's rows and the hotbar
    mov w23, #41
    cmp w20, #32
    b.lo 6f
    mov w22, #5
    mov w23, #32
6:  mov w3, #0
8:  mov w1, w22
    mov w2, w23
    mov w0, #1
    b 9f
7:  mov w0, #2
9:  LEAVE

; ---------------------------------------------------------------- what menu.s asks

; layouts: for each kind from MK_STONECUTTER on {slots, first inventory slot's y}, then its slots
.macro SLOT kind, arg, x, y
    .byte \kind, \arg
    .short \x, \y
.endm
    .p2align 2
Llayouts:
    .long Lcut_slots-Llayouts, Lanvil_slots-Llayouts, Lenchant_slots-Llayouts, Lbrew_slots-Llayouts, Lgrind_slots-Llayouts
    .long Lsmith_slots-Llayouts, Lloom_slots-Llayouts, Lcarto_slots-Llayouts, Lbeacon_slots-Llayouts
.set NKINDS, 9
Lenchant_slots:
    .short 2, 84
    SLOT SLK_WORK, WR_ENCHANT, 15, 47
    SLOT SLK_WORK, WR_LAPIS, 35, 47
Lanvil_slots:
    .short 3, 84
    SLOT SLK_WORK, WR_ANY, 27, 47
    SLOT SLK_WORK, WR_ANY, 76, 47
    SLOT SLK_WORKOUT, 0, 134, 47
Lbrew_slots:
    .short 5, 84
    SLOT SLK_WORK, WR_BOTTLE, 56, 51
    SLOT SLK_WORK, WR_BOTTLE, 79, 58
    SLOT SLK_WORK, WR_BOTTLE, 102, 51
    SLOT SLK_WORK, WR_REAGENT, 79, 17
    SLOT SLK_WORK, WR_BREWFUEL, 17, 17
Lcut_slots:
    .short 2, 84
    SLOT SLK_WORK, WR_CUT, 20, 33
    SLOT SLK_WORKOUT, WO_NOALL|WO_DROP, 143, 33
Lgrind_slots:
    .short 3, 84
    SLOT SLK_WORK, WR_GRIND, 49, 19
    SLOT SLK_WORK, WR_GRIND, 49, 40
    SLOT SLK_WORKOUT, 0, 129, 34
Lsmith_slots:
    .short 4, 84
    SLOT SLK_WORK, WR_SMITH, 8, 48
    SLOT SLK_WORK, WR_SMITH+1, 26, 48
    SLOT SLK_WORK, WR_SMITH+2, 44, 48
    SLOT SLK_WORKOUT, WO_NOALL|WO_DROP, 98, 48
Lloom_slots:
    .short 4, 84
    SLOT SLK_WORK, WR_BANNER, 13, 26
    SLOT SLK_WORK, WR_DYE, 33, 26
    SLOT SLK_WORK, WR_PATTERN, 23, 45
    SLOT SLK_WORKOUT, WO_SPLIT, 143, 57
Lcarto_slots:
    .short 3, 84
    SLOT SLK_WORK, WR_MAP, 15, 15
    SLOT SLK_WORK, WR_MAPEXTRA, 15, 52
    SLOT SLK_WORKOUT, WO_NOALL, 145, 39
Lbeacon_slots:
    .short 1, 137
    SLOT SLK_WORK, WR_PAYMENT, 136, 110
    .p2align 2

; Lh_open(MN*, SK *a or 0, w2 n) -> 1 or 0
Lh_open:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    ldr w9, [x19, #MN_KIND]
    sub w9, w9, #MK_STONECUTTER
    cmp w9, #NKINDS
    b.hs 8f
    adr x10, Llayouts
    ldr w11, [x10, w9, uxtw #2]
    cbz w11, 8f
    add x22, x10, w11, uxtw
    ldrh w23, [x22], #2
    ldrh w24, [x22], #2
    cmp w21, #0                     ; a block entity without slots, the beacon's: the menu has them
    csel x20, xzr, x20, eq
    cbz x20, 1f
    cmp w21, w23
    b.lo 8f
1:  add x25, x19, #MN_CRAFT+SK_SIZE ; the next input
2:  cbz w23, 5f
    sub w23, w23, #1
    ldrh w2, [x22], #2
    ldrsh w5, [x22], #2
    ldrsh w6, [x22], #2
    mov x1, x20
    cbz x20, 3f
    add x20, x20, #SK_SIZE
    b 4f
3:  and w9, w2, #0xff
    add x1, x19, #MN_CRAFT
    cmp w9, #SLK_WORKOUT
    b.eq 4f
    mov x1, x25
    add x25, x25, #SK_SIZE
4:  mov x0, x19
    mov w3, #1
    mov w4, #1
    bl _menu_grid
    b 2b
5:  ldr w9, [x19, #MN_KIND]
    cmp w9, #MK_BEACON
    b.ne 6f
    ldr x20, [x19, #MN_INV]         ; the beacon's window is wider
    add x1, x20, #9*SK_SIZE
    mov x0, x19
    mov w2, #SLK_NORMAL
    mov w3, #9
    mov w4, #3
    mov w5, #36
    mov w6, w24
    bl _menu_grid
    mov x0, x19
    mov x1, x20
    mov w2, #SLK_NORMAL
    mov w3, #9
    mov w4, #1
    mov w5, #36
    add w6, w24, #58
    bl _menu_grid
    b 60f
6:  mov x0, x19
    mov w1, w24
    bl _menu_player
60: bl Lcuts_clear
    ADR x0, _work_wv
    mov x1, #WV_SIZE
    bl _bzero
    ADR x9, _work_wv
    mov w10, #-1
    str w10, [x9, #WV_SEL]
    ADR x9, wk
    str wzr, [x9, #K_ANVNAMED]
    str wzr, [x9, #K_ANVREPAIR]
    str wzr, [x9, #K_ANVONLY]
    str wzr, [x9, #K_CUTINPUT]
    ldr w9, [x19, #MN_KIND]
    mov w10, #-1
    cmp w9, #MK_STONECUTTER
    ccmp w9, #MK_LOOM, #4, ne
    b.ne 61f
    str w10, [x19, #MN_DATA]
61: cmp w9, #MK_ENCHANT
    b.ne 7f
    movi v0.2d, #0xffffffffffffffff
    str q0, [x19, #MN_DATA+16]
    str d0, [x19, #MN_DATA+32]
    bl _vit_xpseed
    ldr w9, [x0]
    str w9, [x19, #MN_DATA+12]
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; Lh_place(MN*, const MS*, const SK*) -> 1 or 0
Lh_place:
    ldrb w1, [x1, #MS_ARG]
    mov x0, x2
; takes(const SK*, w1 WR_*) -> 1 or 0
Ltakes:
    ENTER 64
    mov x19, x0
    ADR x28, wk
    ldr w20, [x19, #SK_ITEM]
    adr x9, 1f
    ldr w10, [x9, w1, uxtw #2]
    add x9, x9, w10, sxtw
    br x9
1:  .long 7f-1b, 11f-1b, 7f-1b, 13f-1b, 14f-1b, 15f-1b, 16f-1b, 7f-1b, 18f-1b, 19f-1b, 20f-1b, 21f-1b, 22f-1b, 23f-1b
    .long 24f-1b, 25f-1b, 26f-1b
11: ldr w9, [x28, #K_LAPIS]
    cmp w20, w9
    cset w0, eq
    b 9f
13: bl _item_damageable
    cbnz w0, 7f
    mov x0, x19
    bl Lany_ench
    b 9f
14: mov w1, #0
    b 2f
15: mov w1, #1
    b 2f
16: mov w1, #2
2:  mov x0, x19
    bl Lsmith_takes
    b 9f
18: bl Litem_name
    CSTR x1, "_banner"
    bl Lendswith
    b 9f
19: mov x1, sp
    bl Ldye_of
    b 9f
20: ldr w0, [x28, #K_PATTERNS]
    mov w1, w20
    bl _tag_has
    cbz w0, 9f
    mov x0, x19
    CSTR x1, "!minecraft:provides_banner_patterns"
    bl Lhas
    eor w0, w0, #1
    b 9f
21: CSTR x1, "minecraft:map_id"
    bl Lhas
    b 9f
22: ldp w9, w10, [x28, #K_MAP]
    ldr w11, [x28, #K_PAPER]
    cmp w20, w9
    ccmp w20, w10, #4, ne
    ccmp w20, w11, #4, ne
    cset w0, eq
    b 9f
23: ldr w0, [x28, #K_PAYMENTS]
    mov w1, w20
    bl _tag_has
    b 9f
24: ldr w9, [x28, #K_BOTTLE]
    cmp w20, w9
    b.eq 7f
    ldr w0, [x28, #K_POTIONS]
    mov w1, w20
    bl _tag_has
    cbnz w0, 7f
    mov w1, #0
    b 251f
25: mov w1, #1
251: mov w0, w20
    bl Lbrew_part
    b 9f
26: bl Lbrew_fuel
    b 9f
7:  mov w0, #1
9:  LEAVE

; Lh_pickup(MN*, const MS*) -> 1 or 0
Lh_pickup:
    ldr w9, [x0, #MN_KIND]
    cmp w9, #MK_ANVIL
    b.ne 1f
    ldr w9, [x0, #MN_DATA]          ; the levels to pay, and a price
    cmp w9, #0
    b.le 8f
    ldr w10, [x0, #MN_FLAGS]
    tbnz w10, #0, 1f
    ADR x10, wk
    ldr x10, [x10, #K_VT]
    ldr w10, [x10, #VT_XPLEVEL]
    cmp w10, w9
    b.lt 8f
1:  mov w0, #1
    ret
8:  mov w0, #0
    ret

; Lh_max(MN*, const MS*, const SK*) -> how many
Lh_max:
    ldrb w9, [x1, #MS_ARG]
    cbz w9, 1f                      ; WR_ENCHANT
    cmp w9, #WR_PAYMENT
    ccmp w9, #WR_BOTTLE, #4, ne
    b.eq 1f
    mov x0, x2
    b _item_max
1:  mov w0, #1
    ret

; Lh_changed(MN*, const MS*). A server tells us its results itself; the lists are ours there too.
Lh_changed:
    ldr w9, [x0, #MN_KIND]
    ldrb w10, [x1, #MS_KIND]
    ldr x11, [x0, #MN_SLOTS+MS_STACK]
    sub x11, x11, x0
    cmp x11, #MN_SIZE
    b.hs 2f
    cmp w10, #SLK_WORKOUT
    b.eq 1f
    cmp w9, #MK_ENCHANT
    b.eq Lenchant_changed
    cmp w9, #MK_ANVIL
    b.eq Lanvil_changed
    cmp w9, #MK_GRINDSTONE
    b.eq Lgrind_changed
    cmp w9, #MK_SMITHING
    b.eq Lsmith_changed
2:  cmp w10, #SLK_WORKOUT
    b.eq 3f
    cmp w9, #MK_STONECUTTER
    b.eq Lcut_changed
    cmp w9, #MK_LOOM
    b.eq Lloom_changed
4:  cmp w9, #MK_CARTOGRAPHY
    b.eq Lcarto_changed
3:  ret
1:  cmp w9, #MK_SMITHING            ; a result that went by itself
    b.eq Lsmith_error
    b 4b

; Lh_take(MN*, const MS*)
Lh_take:
    ldr x9, [x0, #MN_SLOTS+MS_STACK]
    sub x9, x9, x0
    cmp x9, #MN_SIZE
    b.hs 1f
    ldr w9, [x0, #MN_KIND]
    cmp w9, #MK_ANVIL
    b.eq Lanvil_take
    cmp w9, #MK_GRINDSTONE
    b.eq Lgrind_take
    cmp w9, #MK_SMITHING
    b.eq Lsmith_take
    cmp w9, #MK_STONECUTTER
    b.eq Lcut_take
    cmp w9, #MK_LOOM
    b.eq Lloom_take
    cmp w9, #MK_CARTOGRAPHY
    b.eq Lcarto_take
1:  ret

; Lh_quick(MN*, w1 slot, SK *moving) -> w0 0 it stays, 1 with w1 start, w2 end, w3 backwards, 2 done here
Lh_quick:
    ldr w9, [x0, #MN_KIND]
    cmp w9, #MK_ENCHANT
    b.eq 1f
    cmp w9, #MK_ANVIL
    b.eq 10f
    cmp w9, #MK_BEACON
    b.eq Lquick_beacon
    cmp w9, #MK_BREWING
    b.eq Lquick_brew
    b Lquick_other
10: mov w9, #2                      ; the result's slot
11: cmp w1, w9
    b.hi 12f
    cset w3, eq                     ; the result to the end of the hotbar first
    add w1, w9, #1
    add w2, w9, #37
    mov w0, #1
    ret
12: mov w1, #0
    mov w2, w9
    mov w3, #0
    mov w0, #1
    ret
1:  cmp w1, #2
    b.lo 2f
    ADR x10, wk
    ldr w10, [x10, #K_LAPIS]
    ldr w11, [x2, #SK_ITEM]
    mov w1, #0
    cmp w10, w11
    b.ne Lquick_one
    mov w1, #1                      ; lapis into its slot
    mov w2, #2
    b 3f
2:  mov w1, #2                      ; back to the player
    mov w2, #38
3:  mov w3, #1
    mov w0, #1
    ret

; the other stations: Lh_quick for them
Lquick_other:
    ENTER 16
    mov x19, x0
    mov w20, w1
    mov x21, x2
    ldr w22, [x0, #MN_KIND]
    mov w23, #1                     ; the result's slot, the inputs are before it
    cmp w22, #MK_STONECUTTER
    b.eq 1f
    mov w23, #2
    cmp w22, #MK_GRINDSTONE
    ccmp w22, #MK_CARTOGRAPHY, #4, ne
    b.eq 1f
    mov w23, #3
1:  cmp w20, w23
    b.hi 2f
    cset w3, eq                     ; the result to the end of the hotbar first
    add w1, w23, #1
    add w2, w23, #37
    b 8f
2:  cmp w22, #MK_GRINDSTONE
    b.ne 3f
    INPUT x9, x19, 0
    INPUT x11, x19, 1
    ISEMPTY x9
    b.eq 21f
    ISEMPTY x11
    b.ne 6f
21: mov w1, #0
    mov w2, #2
    mov w3, #0
    b 8f
3:  mov w24, #0                     ; the first input that takes it
4:  add x25, x19, w24, uxtw #4
    ldrb w1, [x25, #MN_SLOTS+MS_ARG]
    mov x0, x21
    cmp w22, #MK_STONECUTTER
    b.ne 42f
    mov x1, sp                      ; only what it can cut
    mov w2, #1
    bl _recipe_stonecut
    b 43f
42: bl Ltakes
43: cbz w0, 5f
    cmp w22, #MK_SMITHING
    b.ne 41f
    ldr x9, [x25, #MN_SLOTS+MS_STACK]
    ISEMPTY x9
    b.ne 5f
    mov w1, #0
    mov w2, #3
    mov w3, #0
    b 8f
41: mov w1, w24
    add w2, w24, #1
    mov w3, #0
    b 8f
5:  add w24, w24, #1
    cmp w24, w23
    b.lo 4b
6:  add w1, w23, #28                ; between the inventory's rows and the hotbar
    add w2, w23, #37
    cmp w20, w1
    b.lo 7f
    mov w2, w1
    add w1, w23, #1
7:  mov w3, #0
8:  mov w0, #1
    LEAVE

Lquick_beacon:
    cbz w1, 3f
    INPUT x11, x0, 0
    ISEMPTY x11
    b.ne 2f
    ldr w9, [x2, #SK_COUNT]
    cmp w9, #1
    b.ne 2f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    mov x0, x2
    mov w1, #WR_PAYMENT
    bl Ltakes
    ldr w1, [sp, #16]
    ldp x29, x30, [sp], #32
    cbz w0, 2f
    mov w1, #0
    mov w2, #1
    b 4f
2:  cmp w1, #28
    mov w1, #28
    mov w2, #37
    b.lo 4f
    mov w1, #1
    mov w2, #28
4:  mov w3, #0
    mov w0, #1
    ret
3:  mov w1, #1
    mov w2, #37
    mov w3, #1
    mov w0, #1
    ret

; Lquick_one(MN*, w1 slot, SK *moving) -> 2, or 0 when the input `slot` is taken: one of the items goes there
Lquick_one:
    ENTER 32
    mov x19, x0
    mov w20, w1
    mov x21, x2
    add x9, x19, w1, uxtw #4
    ldr x9, [x9, #MN_SLOTS+MS_STACK]
    ISEMPTY x9
    mov w0, #0
    b.ne 9f
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x0, sp
    mov x1, x21
    bl _item_copy
    mov w9, #1
    str w9, [sp, #SK_COUNT]
    ldr w9, [x21, #SK_COUNT]        ; keeps its item at 0: menu.s compares
    sub w9, w9, #1
    str w9, [x21, #SK_COUNT]
    mov x0, x19
    mov w1, w20
    mov x2, sp
    bl _menu_set
    mov w0, #2
9:  LEAVE

; Lh_close(MN*): the inputs go back to the player
Lh_close:
    ENTER
    mov x19, x0
    bl Lcuts_clear
    ldr x9, [x19, #MN_SLOTS+MS_STACK]
    sub x9, x9, x19
    cmp x9, #MN_SIZE
    b.hs 9f                         ; not the menu's own
    add x20, x19, #MN_CRAFT+SK_SIZE
    mov w21, #9
1:  mov x0, x19
    mov x1, x20
    bl _menu_give_back
    add x20, x20, #SK_SIZE
    subs w21, w21, #1
    b.ne 1b
9:  LEAVE

; Lh_sync(MN*): every tick
Lh_sync:
    ADR x9, wk
    str wzr, [x9, #K_SOUNDED]
    ldr w9, [x0, #MN_KIND]
    cmp w9, #MK_STONECUTTER
    ccmp w9, #MK_LOOM, #4, ne
    b.ne 1f
    ADR x9, _work_wv                ; what is chosen: a server says it here
    ldr w10, [x0, #MN_DATA]
    ldr w11, [x9, #WV_COUNT]
    cmp w10, w11
    csinv w10, w10, wzr, lo
    str w10, [x9, #WV_SEL]
    ret
1:  ldr x10, [x0, #MN_BE]           ; a server says them itself
    cbz x10, 2f
    cmp w9, #MK_BEACON
    b.eq 3f
    cmp w9, #MK_BREWING
    b.ne 2f
    ldr q0, [x10, #BE_DATA]         ; BS_TIME to BS_TOTALFUEL
    stur q0, [x0, #MN_DATA]
2:  ret
3:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x10, [sp, #16]
    ldr w0, [x10, #BN_FIRST]
    bl Lbeacon_own
    ldp x9, x10, [sp, #16]
    ldr w11, [x10, #BN_LEVELS]
    stp w11, w0, [x9, #MN_DATA]
    ldr w0, [x10, #BN_SECOND]
    bl Lbeacon_own
    ldr x9, [sp, #16]
    str w0, [x9, #MN_DATA+8]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- buttons

; _work_action(MN*, w1 UA_*, x2, x3) -> 1 when the station took it: AbstractContainerMenu.clickMenuButton
FN _work_action
    ldr w9, [x0, #MN_KIND]
    cmp w1, #UA_BUTTON
    b.ne 1f
    mov w1, w2
    cmp w9, #MK_ENCHANT
    b.eq Lenchant_button
    cmp w9, #MK_STONECUTTER
    b.eq Lcut_pick
    cmp w9, #MK_LOOM
    b.eq Lloom_pick
    b 8f
1:  cmp w1, #UA_NAME
    b.ne 2f
    mov x1, x2
    cmp w9, #MK_ANVIL
    b.eq Lanvil_name
    b 8f
2:  cmp w1, #UA_BEACON
    b.ne 8f
    cmp w9, #MK_BEACON
    b.ne 8f
    mov w1, w2
    mov w2, w3
    b Lbeacon_powers
8:  mov w0, #0
    ret

; The choice in the player's own screen, with its sound: StonecutterScreen and LoomScreen.mouseClicked
Lcut_pick:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lcut_button
    mov w1, #K_SNDPICK
    b Lpicked
Lloom_pick:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lloom_button
    mov w1, #K_SNDPICK+4
Lpicked:                        ; w0 taken, w1 where the sound's number is
    cbz w0, 1f
    ADR x9, wk
    ldr w0, [x9, w1, uxtw]
    tbnz w0, #31, 2f
    fmov s0, #0.25
    fmov s1, #1.0
    bl _se_play_ui
2:  mov w0, #1
1:  ldp x29, x30, [sp], #16
    ret

; _work_pick(MN*, w1 index) -> w0 1 when a server is to be told: the same choice where the server has the menu and
; makes the result. Other menus' buttons: always
FN _work_pick
    ldr w9, [x0, #MN_KIND]
    ADR x10, _work_wv
    ldr w11, [x10, #WV_COUNT]
    cmp w9, #MK_LOOM
    b.eq 1f
    cmp w9, #MK_STONECUTTER
    b.ne 7f
    ldr w12, [x10, #WV_SEL]
    cmp w12, w1
    b.eq 8f                         ; that one already
    cmp w1, w11
    b.hs 2f                         ; an empty cell sounds too
    str w1, [x10, #WV_SEL]
2:  mov w0, #1
    mov w1, #K_SNDPICK
    b 3f
1:  cmp w1, w11
    b.hs 8f
    str w1, [x10, #WV_SEL]
    mov w0, #1
    mov w1, #K_SNDPICK+4
3:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    b Lpicked
7:  mov w0, #1
    ret
8:  mov w0, #0
    ret

; ---------------------------------------------------------------- lectern
; LecternBlockEntity and LecternMenu (src/menu.rs lectern_button, g/interface/books.rs). Its book and page are kept as
; they were saved, in BE_RAW: {u32 length, u32} and the entries of the compound with their end tag.

; Lraw(const BE*, NV *out) -> 1, or 0 when nothing was saved in it. Leaf
Lraw:
    ldr x9, [x0, #BE_RAW]
    cbz x9, 1f
    ldr w10, [x9], #8
    add x10, x9, x10
    stp x9, x10, [x1, #NV_PTR]
    mov w11, #TAG_COMPOUND
    stp w11, wzr, [x1, #NV_TYPE]
    stp xzr, xzr, [x1, #NV_COUNT+4]
    str xzr, [x1, #NV_KEY]
    mov w0, #1
    ret
1:  mov w0, #0
    ret

; Lraw_cut(BE*, cstr key): takes that entry out
Lraw_cut:
    ENTER 96
    mov x19, x0
    mov x20, x1
    add x1, sp, #48
    bl Lraw
    cbz w0, 9f
    mov x0, sp
    add x1, sp, #48
    mov x2, x20
    bl _nbtr_get
    cbz w0, 9f
    ldr x9, [sp, #NV_KEY]
    sub x0, x9, #3                  ; its type and the length of its name
    ldr x1, [sp, #NV_END]
    ldr x10, [sp, #48+NV_END]
    sub x2, x10, x1
    sub w11, w1, w0
    ldr x9, [x19, #BE_RAW]
    ldr w10, [x9]
    sub w10, w10, w11
    str w10, [x9]
    bl _memmove
9:  LEAVE

; Lbook_pages(const SK*) -> how many: LecternBlockEntity.getPageCount
Lbook_pages:
    ENTER 96
    mov x19, x0
    CSTR x1, "minecraft:written_book_content"
    mov x2, sp
    bl _item_comp_get
    cbnz w0, 1f
    mov x0, x19
    CSTR x1, "minecraft:writable_book_content"
    mov x2, sp
    bl _item_comp_get
1:  cmp w0, #TAG_COMPOUND
    mov w0, #0
    b.ne 9f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "pages"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    ldr w9, [sp, #48+NV_COUNT]
    csel w0, w9, wzr, eq
9:  LEAVE

; _work_lectern_book(const BE*, SK *out) -> w0 the open page from 0, w1 how many pages; w0 -1 without a book. The
; caller clears `out`. For the screen: it follows the page, and closes when the book is gone
FN _work_lectern_book
    ENTER 96
    mov x19, x0
    mov x20, x1
    stp xzr, xzr, [x20]
    stp xzr, xzr, [x20, #16]
    add x1, sp, #48
    bl Lraw
    cbz w0, 8f
    mov x0, sp
    add x1, sp, #48
    CSTR x2, "Book"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    mov x0, x20
    mov x1, sp
    bl _item_nbt_read
    ISEMPTY x20
    b.eq 8f
    mov w21, #0
    mov x0, sp
    add x1, sp, #48
    CSTR x2, "Page"
    bl _nbtr_get
    sub w9, w0, #1
    cmp w9, #6
    b.hs 1f
    mov x0, sp
    bl _nbtr_int
    mov w21, w0
1:  mov x0, x20
    bl Lbook_pages
    mov w1, w0
    mov w0, w21
    bl Lpage_in
    b 9f
8:  mov w0, #-1
    mov w1, #0
9:  LEAVE

; Lpage_in(w0 page, w1 pages) -> w0 the nearest page there is. Leaf; keeps w1
Lpage_in:
    cmp w0, #0
    csel w0, w0, wzr, gt
    subs w9, w1, #1
    csel w9, w9, wzr, gt
    cmp w0, w9
    csel w0, w0, w9, lt
    ret

; _work_lectern(BE*, w1 button, w2 1 = the player may build, SK *out) -> 1 done, 0 refused. Buttons are LecternMenu's:
; 1 page back, 2 forward, 100 + n to page n, 3 take the book: it comes in `out`, for the player's inventory or the
; ground. Turning a page gives the pulse and the sound; comparators hear of both.
FN _work_lectern
    ENTER 128                       ; SK, NV at 32, NV at 80
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov x22, x3
    mov w23, #0
    mov x1, sp
    bl _work_lectern_book
    tbnz w0, #31, 9f
    mov w24, w0
    cmp w20, #3
    b.eq 3f
    sub w0, w24, #1
    cmp w20, #1
    b.eq 1f
    add w0, w24, #1
    cmp w20, #2
    b.eq 1f
    subs w0, w20, #100
    b.lt 8f
1:  mov w23, #1
    bl Lpage_in
    cmp w0, w24
    b.eq 8f
    mov w24, w0
    mov x0, x19
    add x1, sp, #80
    bl Lraw
    add x0, sp, #32
    add x1, sp, #80
    CSTR x2, "Page"
    bl _nbtr_get
    cmp w0, #TAG_INT
    b.ne 2f
    ldr x9, [sp, #32+NV_PTR]
    rev w10, w24
    str w10, [x9]
    b 21f
2:  mov x0, x19                     ; no page was saved, or not as a number of that kind
    CSTR x1, "Page"
    bl Lraw_cut
    ldr x25, [x19, #BE_RAW]
    ldr w26, [x25], #8
    add w0, w26, #8+11
    bl _rt_alloc
    str x0, [x19, #BE_RAW]
    add w9, w26, #11
    str w9, [x0], #8
    adr x9, 7f
    ldr x10, [x9]
    str x10, [x0]
    rev w10, w24
    stur w10, [x0, #7]
    add x0, x0, #11
    mov x1, x25
    mov w2, w26
    bl _memcpy
    sub x0, x25, #8
    bl _rt_free
21: mov x0, x19
    bl _lvl_be_changed
    bl Lwhere
    bl _blk_page
    b 8f
3:  cbz w21, 8f
    mov w23, #1
    ldp q0, q1, [sp]
    stp q0, q1, [x22]
    movi v0.2d, #0
    stp q0, q0, [sp]
    mov x0, x19
    CSTR x1, "Book"
    bl Lraw_cut
    mov x0, x19
    CSTR x1, "Page"
    bl Lraw_cut
    mov x0, x19
    bl _lvl_be_changed
    bl Lwhere
    mov w4, #0
    bl _blk_book
8:  mov x0, sp
    bl _item_clear
9:  mov w0, w23
    LEAVE
Lwhere:                             ; x19 BE* -> x0 LVL*, w1 to w3 its place. Leaf
    ldr x0, [x19, #BE_LEVEL]
    ldp w1, w2, [x19, #BE_POS]
    ldr w3, [x19, #BE_POS+8]
    ret
7:  .byte TAG_INT, 0, 4
    .ascii "Page"
    .byte 0

; ---------------------------------------------------------------- whose it is
; What of all this is the player's: {address, bytes}, ended by 0. serve.s lets a guest's take its place (docs/seat.txt).
; WV_LIST points to cutsk or patname, so these go with it. A new list would lose the choice: Lcut_changed starts without
.section __DATA,__const
.p2align 3
.globl _work_seat
_work_seat:
    .quad _work_wv, WV_SIZE
    .quad wk + K_ANVONLY, 12                    ; and K_ANVREPAIR, K_ANVNAMED
    .quad wk + K_SOUNDED, 8                     ; and K_CUTINPUT
    .quad anvname, 256
    .quad cutsk, MAXCUTS*SK_SIZE
    .quad patid, MAXPATS*4
    .quad patname, MAXPATS*8
    .quad 0
.text

.include "statweak.inc"
.section __TEXT,__fallback,regular,pure_instructions    ; without guests
.p2align 2
    ret                             ; the first label of a section is never weak
.globl _srv_each
.weak_definition _srv_each
_srv_each:
    ret
.section __TEXT,__fallback,regular,pure_instructions    ; and tests without redstone.s
.irp f, _blk_page, _blk_book, _se_play_ui, _bdl_init
.globl \f
.weak_definition \f
\f: ret
.endr
.text
.p2align 2

.include "advweak.inc"
