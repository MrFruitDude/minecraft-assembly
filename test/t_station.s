; Test of the workstation screens in screens.s and of the figures gui.s draws for them: menus made up here, each
; drawn into build/t_station/<w>_<name>.bmp, and the clicks, keys, wheel and typing checked by what the game is told.
;   TN=station tools/t.sh screens gui text assets font json pack item menu recipe options nbt rng model gfx ../test/stub_gui
.include "test.inc"
.include "parity.inc"
.include "ui.inc"
.include "maps.inc"
.set CAP, 60000
.set GU_W, 32
.set GU_H, 36
.set VK_R, 15
.set VK_E, 14
.set NSK, 8

.zerofill __DATA,__bss,verts,CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,vit,VT_SIZE,4
.zerofill __DATA,__bss,mn,MN_SIZE,4
.zerofill __DATA,__bss,own,NSK*SK_SIZE,4    ; the station's slots
.zerofill __DATA,__bss,wv,WV_SIZE,4
.zerofill __DATA,__bss,cft,BE_ITEMS+9*SK_SIZE,4     ; a crafter
.zerofill __DATA,__bss,cuts,24*SK_SIZE,4    ; stonecutter results
.zerofill __DATA,__bss,offers,10*OF_SIZE,4
.zerofill __DATA,__bss,voffers,10*128,4        ; as villager.s keeps them
.zerofill __DATA,__bss,vts,96,3
.zerofill __DATA,__bss,nw,32,4
.zerofill __DATA,__bss,nv,48,4
.zerofill __DATA,__bss,path,256,4
.zerofill __DATA,__bss,did,64*4,4           ; how often each action was asked for
.zerofill __DATA,__bss,args,64*16,4         ; x1, x2 of the last time
.zerofill __DATA,__bss,said,256,4           ; text of the last UA_NAME
.zerofill __DATA,__bss,refuse,4,2           ; 1 = UA_BUTTON is not taken
.zerofill __DATA,__bss,size_w,4,2
.zerofill __DATA,__bss,size_h,4,2
.zerofill __DATA,__bss,mouse_x,4,2
.zerofill __DATA,__bss,mouse_y,4,2
.zerofill __DATA,__bss,now,8,3
.zerofill __DATA,__bss,most,4,2
.zerofill __DATA,__bss,pan_x,4,2            ; the panel's corner
.zerofill __DATA,__bss,pan_y,4,2

.macro PSTR text
    .section __TEXT,__cstring,cstring_literals
Lpstr\@: .asciz "\text"
    .section __DATA,__data
    .quad Lpstr\@
.endm
.macro PUTI w, sym, off=0
    ADR x17, \sym
    str \w, [x17, #(\off)]
.endm
.macro GETI w, sym, off=0
    ADR x17, \sym
    ldr \w, [x17, #(\off)]
.endm
.macro UIW r, off
    adrp x17, _ui@GOTPAGE
    ldr x17, [x17, _ui@GOTPAGEOFF]
    str \r, [x17, #\off]
.endm
.macro SHOT name
    CSTR x0, "\name"
    bl shot
.endm
; HOLD n, item, count: puts that into the station's slot n. DROP n empties it
.macro HOLD n, item, count=1
    ADR x0, own
    add x0, x0, #\n*SK_SIZE
    CSTR x1, "minecraft:\item"
    mov w2, #\count
    bl stack
.endm
.macro DROP n
    ADR x0, own
    add x0, x0, #\n*SK_SIZE
    bl _item_clear
.endm
.macro DATA n, v
    MOV32 w9, \v
    PUTI w9, mn, MN_DATA+4*\n
.endm
.macro AT x, y
    mov w0, #\x
    mov w1, #\y
    bl at
.endm
.macro CLICK x, y, button=0
    mov w0, #\x
    mov w1, #\y
    mov w2, #\button
    bl press
.endm
; DID code, times, x1: the action was asked for so often since the last WIPE, last with x1
.macro DID name, code, times, x1=-1
    ADR x9, did
    ldr w9, [x9, #4*\code]
    ADR x10, args
    ldr x10, [x10, #16*\code]
    cmp w9, #\times
    .if \x1 >= 0
    ccmp x10, #\x1, #0, eq
    .endif
    cset x0, eq
    mov x2, x9
    CSTR x1, "\name"
    bl _t_check
.endm
.macro WIPE
    ADR x0, did
    mov w1, #64*4
    bl _bzero
.endm
; OPENS kind, name: a menu with that station's slots
.macro OPENS kind, title=0
    mov w0, #\kind
    .if \title
    mov x1, x0
    .else
    mov x1, #0
    .endif
    bl opens
.endm
.macro WHEEL v
    fmov s0, #\v
    CKCALL _ui_scroll
.endm
.macro KEY k
    mov w0, #\k
    mov w1, #0
    CKCALL _ui_key
.endm

.section __DATA,__data
.p2align 3
; slots of each kind from MK_STONECUTTER on: how many, x and y
.macro SLOTS n, list:vararg
1:  .short \n, \list
    .space 32 - (. - 1b)
.endm
places:
    SLOTS 2, 20, 33, 143, 33
    SLOTS 3, 27, 47, 76, 47, 134, 47
    SLOTS 2, 15, 47, 35, 47
    SLOTS 5, 56, 51, 79, 58, 102, 51, 79, 17, 17, 17
    SLOTS 3, 49, 19, 49, 40, 129, 34
    SLOTS 4, 8, 48, 26, 48, 44, 48, 98, 48
    SLOTS 4, 13, 26, 33, 26, 23, 45, 143, 57
    SLOTS 3, 15, 15, 15, 52, 145, 39
    SLOTS 1, 136, 110
    SLOTS 3, 136, 37, 162, 37, 220, 37
; panel w and h, inventory x and y, hotbar y
panels:
.rept 8
    .short 176, 166, 8, 84, 142, 0, 0, 0
.endr
    .short 230, 219, 36, 137, 195, 0, 0, 0
    .short 276, 166, 108, 84, 142, 0, 0, 0
patterns:
.irp n, stripe_bottom, stripe_top, stripe_left, stripe_right, stripe_center, stripe_middle, stripe_downright, stripe_downleft, small_stripes, cross, straight_cross, diagonal_left, diagonal_right, diagonal_up_left, diagonal_up_right, half_vertical, half_vertical_right, half_horizontal, half_horizontal_bottom, square_bottom_left, square_top_right, triangle_bottom, gradient, bricks
    PSTR "minecraft:\n"
.endr
cut_names:
.irp n, stone_slab, stone_stairs, stone_bricks, stone_brick_slab, stone_brick_stairs, stone_brick_wall, chiseled_stone_bricks, andesite_slab, andesite_stairs, andesite_wall, polished_andesite, granite_slab, granite_stairs, granite_wall, polished_granite, diorite_slab, diorite_stairs, diorite_wall, polished_diorite, smooth_stone_slab
    PSTR "minecraft:\n"
.endr
; first cost, its count, base, second cost or 0, result, its count
.macro OFF a, n, base, b, c, m
    PSTR "minecraft:\a"
    PSTR "minecraft:\b"
    PSTR "minecraft:\c"
    .long \n, \base, \m, 0
.endm
trades:
    OFF wheat, 20, 20, air, emerald, 1
    OFF potato, 22, 26, air, emerald, 1
    OFF emerald, 1, 1, air, bread, 6
    OFF emerald, 14, 19, book, enchanted_book, 1
    OFF pumpkin, 6, 6, air, emerald, 1
    OFF emerald, 1, 1, air, pumpkin_pie, 4
    OFF melon, 4, 4, air, emerald, 1
    OFF emerald, 3, 3, air, cookie, 18
    OFF emerald, 1, 1, air, cake, 1
    OFF emerald, 3, 3, air, golden_carrot, 3

; a map in place of maps.s: number 5, red to the east, green to the south
.set DECOS, 6
.section __DATA,__data
.p2align 3
md: .long 5, 77, 1, 0, 0, 0, 1, DECOS
    .quad deco, 0
.macro DECO type, x, z, rot, name=0
    .byte \type, \x, \z, \rot
    .space 20
    .quad \name
.endm
deco:
    DECO 0, 0, 0, 0                 ; a player: not shown here
    DECO 1, -80, -80, 8             ; upright
    DECO 1, 80, -80, 12             ; a quarter further
    DECO 2, 40, 0, 8                ; a marker: not shown either
    DECO 5, 0, 60, 8, Lbase         ; with a long name
    DECO 5, -90, 60, 8, Lb
Lbase: .asciz "A base with a name"
Lb: .asciz "B"
.section __DATA,__const
.p2align 3
marks: .quad 1f, 1f, 1f, 1f, 1f, 2f
.section __TEXT,__cstring,cstring_literals
1:  .asciz "frame"
2:  .asciz "red_banner"
.text
.p2align 2
.globl _maps_get, _maps_rgba, _maps_sprite, _maps_onframe, _maps_name, _name_comp
_maps_get:
    cmp w0, #5
    ADR x9, md
    csel x0, x9, xzr, eq
    ret
_maps_rgba:
    mov w9, #0
1:  mov w10, #0
2:  lsl w11, w10, #1
    orr w11, w11, w9, lsl #9
    orr w11, w11, #0xff000000
    orr w11, w11, #0x800000
    str w11, [x1], #4
    add w10, w10, #1
    cmp w10, #128
    b.lo 2b
    add w9, w9, #1
    cmp w9, #128
    b.lo 1b
    ret
_maps_sprite:
    ADR x9, marks
    ldr x0, [x9, w0, uxtw #3]
    ret
_maps_onframe:
    cmp w0, #1
    ccmp w0, #5, #4, ne
    cset w0, eq
    ret
_maps_name:
    ldr x9, [x0, #DC_NAME]
    str x9, [x1]
    cmp x9, #0
    cset w0, ne
    ret
_name_comp:                         ; the name itself is CT_TEXT
    ldr x9, [x0]
    ADR x0, ct
    str x9, [x0]
    ret
.zerofill __DATA,__bss,ct,64,3
; the game's answer
game:
    ENTER
    mov w19, w0
    ADR x9, did
    ldr w10, [x9, w0, uxtw #2]
    add w10, w10, #1
    str w10, [x9, w0, uxtw #2]
    ADR x9, args
    add x9, x9, x0, lsl #4
    stp x1, x2, [x9]
    cmp w0, #UA_NAME
    b.ne 1f
    ADR x0, said
    mov x2, #256
    bl _strlcpy
1:  cmp w19, #UA_BUTTON
    cset w0, eq
    GETI w9, refuse
    bic w0, w0, w9
    LEAVE

begin:
    ENTER
    GETI x7, now
    MOV32 w9, 300000000             ; no two clicks are a double click
    add x7, x7, x9
    PUTI x7, now
    ADR x0, verts
    mov w1, #CAP
    GETI w2, size_w
    GETI w3, size_h
    mov w4, #2
    GETI w5, mouse_x
    GETI w6, mouse_y
    CKCALL _gui_begin
    LEAVE
; frame() -> w0 quads: draws without a picture
frame:
    ENTER
    bl begin
    CKCALL _ui_draw
    CKCALL _gui_end
    LEAVE
shot:
    ENTER 32
    mov x19, x0
    bl begin
    CKCALL _ui_draw
    CKCALL _gui_end
    ADR x20, fpar
    str w0, [x20, #FP_HUDQUADS]
    GETI w9, most
    cmp w0, w9
    csel w9, w0, w9, hi
    PUTI w9, most
    cmp w0, #0
    cset x0, ne
    CHECK "something drawn", xzr
    CKCALL _gui_upload
    adrp x9, _gui@GOTPAGE
    ldr x9, [x9, _gui@GOTPAGEOFF]
    ldr w9, [x9, #24]
    cmp w9, #0
    cset x0, eq
    CHECK "quads lost", x9
    ADR x9, verts
    str x9, [x20, #FP_HUD]
    mov x0, x20
    bl _gfx_frame
    GETI w9, size_w
    str x9, [sp]
    str x19, [sp, #8]
    ADR x0, path
    mov x1, #256
    CSTR x2, "build/t_station/%d_%s.bmp"
    bl _snprintf
    ADR x0, path
    bl _gfx_capture
    LEAVE
; at(w0 x, w1 y): the mouse to that place on the panel
at:
    ENTER
    GETI w9, pan_x
    GETI w10, pan_y
    add w0, w0, w9
    add w1, w1, w10
    lsl w0, w0, #1
    lsl w1, w1, #1
    PUTI w0, mouse_x
    PUTI w1, mouse_y
    bl begin
    LEAVE
; hold(w0 1 down 0 up, w1 button)
hold:
    ENTER
    mov w9, w0
    mov w0, w1
    mov w1, w9
    mov w2, #0
    GETI w3, mouse_x
    GETI w4, mouse_y
    CKCALL _ui_mouse
    LEAVE
press:
    ENTER
    mov w19, w2
    bl at
    mov w0, #1
    mov w1, w19
    bl hold
    mov w0, #0
    mov w1, w19
    bl hold
    LEAVE
; keys(cstr): typed one by one, each with its key press
keys:
    ENTER
    mov x19, x0
1:  ldrb w20, [x19], #1
    cbz w20, 9f
    mov w0, #0x7f
    mov w1, #0
    CKCALL _ui_key
    mov w0, w20
    CKCALL _ui_char
    b 1b
9:  LEAVE
; ticks(w0 how many)
ticks:
    ENTER
    mov w19, w0
1:  CKCALL _ui_tick
    subs w19, w19, #1
    b.ne 1b
    LEAVE
; stack(SK*, cstr item, w2 count)
stack:
    ENTER
    mov x19, x0
    mov w20, w2
    mov x21, x1
    bl _item_clear
    mov x0, x21
    bl _item_find
    mov w21, w0
    cmp w0, #0
    cset x0, ge
    CHECK "the item exists", x20
    tbnz w21, #31, 9f
    mov w1, w21
    mov w2, w20
    mov x0, x19
    bl _item_set
9:  LEAVE

; opens(w0 MK_*, x1 1 = with a name): the slots are at most NSK of "own", then the inventory
opens:
    ENTER
    mov w19, w0
    mov x20, x1
    mov w0, #0
    bl _ui_only
    ADR x21, mn
    mov x0, x21
    mov w1, #MN_SIZE
    bl _bzero
    ADR x0, own
    mov w1, #NSK*SK_SIZE
    bl _bzero
    ADR x0, wv
    mov w1, #WV_SIZE
    bl _bzero
    mov w9, #-1
    PUTI w9, wv, WV_SEL
    str w19, [x21, #MN_KIND]
    ADR x9, iv
    str x9, [x21, #MN_INV]
    sub w22, w19, #MK_STONECUTTER
    ADR x9, places
    add x23, x9, x22, lsl #5
    ldrh w24, [x23], #2
    add w9, w24, #36
    str w9, [x21, #MN_NSLOTS]
    add x25, x21, #MN_SLOTS
    ADR x26, own
1:  ldr w9, [x23], #4
    str x26, [x25]
    str w9, [x25, #MS_X]
    add x26, x26, #SK_SIZE
    add x25, x25, #MS_SIZE
    subs w24, w24, #1
    b.ne 1b
    ADR x9, panels
    add x23, x9, x22, lsl #4
    adrp x9, _gui@GOTPAGE
    ldr x9, [x9, _gui@GOTPAGEOFF]
    ldp w10, w11, [x9, #GU_W]
    ldrh w12, [x23]
    ldrh w13, [x23, #2]
    sub w10, w10, w12
    sub w11, w11, w13
    asr w10, w10, #1
    asr w11, w11, #1
    PUTI w10, pan_x
    PUTI w11, pan_y
    mov w24, #9
2:  cmp w24, #36                    ; 9 to 35, then 0 to 8
    csel w27, wzr, w24, eq
    sub w9, w24, #36
    csel w27, w9, w24, hs
    mov w9, #9
    udiv w10, w27, w9
    msub w11, w10, w9, w27          ; column
    mov w9, #18
    ldrh w12, [x23, #4]
    madd w11, w11, w9, w12
    ldrh w12, [x23, #6]
    sub w10, w10, #1
    madd w12, w10, w9, w12
    ldrh w13, [x23, #8]
    cmp w27, #9
    csel w12, w13, w12, lo
    ADR x9, iv
    add x9, x9, x27, lsl #5
    str x9, [x25]
    strh w11, [x25, #MS_X]
    strh w12, [x25, #MS_Y]
    add x25, x25, #MS_SIZE
    add w24, w24, #1
    cmp w24, #45
    b.lo 2b
    mov x0, x21
    mov x1, #0
    cbz x20, 3f
    CSTR x1, "Farmer"
3:  CKCALL _ui_container
    WIPE
    LEAVE

.macro COMP_OPEN
    ADR x0, nw
    bl _nbtw_init
    ADR x0, nw
    CSTR x1, ""
    bl _nbtw_begin
.endm
.macro COMP_CLOSE n
    ADR x0, nw
    bl _nbtw_end
    ADR x0, nv
    ADR x9, nw
    ldp x1, x2, [x9]
    bl _nbtr_root
    ADR x0, own
    add x0, x0, #\n*SK_SIZE
    ADR x1, nv
    bl _item_comp_set
.endm

pictures:
    ENTER
    PUTI w0, size_w
    PUTI w1, size_h
    mov w2, #2
    bl _gfx_resize
    bl begin
    ; ---- stonecutter
    OPENS MK_STONECUTTER
    AT 0, 0
    SHOT stone_empty
    HOLD 0, stone, 12
    HOLD 1, stone_stairs, 1
    ADR x9, cuts
    PUTI x9, wv, WV_LIST
    mov w9, #20
    mov w10, #1
    PUTI w9, wv, WV_COUNT
    PUTI w10, wv, WV_SEL
    AT 75, 40
    SHOT stone
    ; ---- anvil
    OPENS MK_ANVIL
    AT 0, 0
    SHOT anvil_empty
    HOLD 0, diamond_sword
    HOLD 1, dirt
    SHOT anvil_error
    HOLD 2, diamond_sword
    DATA 0, 5
    SHOT anvil
    DATA 0, 30
    SHOT anvil_poor
    DROP 2
    DATA 0, 44
    SHOT anvil_dear
    ; ---- enchanting
    OPENS MK_ENCHANT
    AT 0, 0
    SHOT enchant_empty
    HOLD 0, diamond_sword
    HOLD 1, lapis_lazuli, 2
    DATA 0, 3
    DATA 1, 12
    DATA 2, 30
    DATA 3, 1234567
    DATA 7, 1
    DATA 8, 2
    DATA 9, 4
    CSTR x9, "minecraft:unbreaking"
    PUTI x9, wv, WV_CLUE
    CSTR x9, "minecraft:looting"
    PUTI x9, wv, WV_CLUE+8
    CSTR x9, "minecraft:sharpness"
    PUTI x9, wv, WV_CLUE+16
    mov w0, #3
    bl ticks
    SHOT enchant_opening
    mov w0, #30
    bl ticks
    AT 100, 40
    SHOT enchant
    AT 100, 60
    SHOT enchant_poor
    ; ---- brewing
    OPENS MK_BREWING
    AT 0, 0
    DATA 3, 20
    SHOT brewing_empty
    HOLD 0, potion
    HOLD 2, splash_potion
    HOLD 3, nether_wart, 7
    HOLD 4, blaze_powder, 3
    DATA 0, 170
    DATA 1, 13
    DATA 2, 400
    SHOT brewing
    ; ---- grindstone
    OPENS MK_GRINDSTONE
    SHOT grind_empty
    HOLD 1, dirt
    SHOT grind_error
    ; ---- smithing
    OPENS MK_SMITHING
    mov w0, #1
    bl ticks
    AT 15, 55
    SHOT smith_empty
    HOLD 0, netherite_upgrade_smithing_template
    mov w0, #31                     ; the next pictures come in
    bl ticks
    AT 33, 55
    SHOT smith_template
    HOLD 1, diamond_chestplate
    HOLD 2, netherite_ingot
    HOLD 3, netherite_chestplate
    AT 0, 0
    SHOT smith
    HOLD 1, dirt
    DROP 3
    DATA 0, 1
    AT 80, 55
    SHOT smith_error
.irp n, leather_helmet, golden_leggings, iron_boots, turtle_helmet
    HOLD 3, \n
    SHOT smith_\n
.endr
    ; ---- loom
    OPENS MK_LOOM
    AT 0, 0
    SHOT loom_empty
    bl banner
    HOLD 1, light_blue_dye, 4
    ADR x9, patterns
    PUTI x9, wv, WV_LIST
    mov w9, #24
    mov w10, #2
    PUTI w9, wv, WV_COUNT
    PUTI w10, wv, WV_SEL
    AT 82, 35
    SHOT loom
    mov w9, #WVF_FULL
    PUTI w9, wv, WV_FLAGS
    SHOT loom_full
    ; ---- cartography
    OPENS MK_CARTOGRAPHY
    AT 0, 0
    HOLD 0, filled_map
    COMP_OPEN
    ADR x0, nw
    CSTR x1, "minecraft:map_id"
    mov w2, #5
    bl _nbtw_int
    COMP_CLOSE 0
    SHOT map
    AT 20, 22
    SHOT map_tip
    AT 0, 0
.irp n, paper, map, glass_pane
    HOLD 1, \n
    SHOT map_\n
.endr
    mov w9, #WVF_MAP|WVF_LOCKED
    PUTI w9, wv, WV_FLAGS
    SHOT map_locked
    ; ---- beacon
    OPENS MK_BEACON
    AT 85, 60
    DATA 0, 2
    SHOT beacon
    DATA 0, 4
    CSTR x0, "minecraft:speed"
    bl _eff_find
    add w9, w0, #1
    PUTI w9, mn, MN_DATA+4
    PUTI w9, mn, MN_DATA+8
    HOLD 0, emerald
    AT 175, 60
    SHOT beacon_full
    ; ---- merchant
    OPENS MK_MERCHANT, 1
    AT 0, 0
    bl trader
    SHOT trade
    bl by_villager                  ; the same from villager.s: 854_trade_vil.bmp must be 854_trade.bmp
    SHOT trade_vil
    bl by_view
    AT 50, 90
    SHOT trade_tip
    mov w9, #3
    PUTI w9, wv, WV_SEL
    AT 197, 45
    SHOT trade_out
    ; ---- crafter: two planks make sticks, two slots are off, it has power
    bl crafter
    AT 0, 0
    SHOT crafter
    AT 52, 25                       ; an empty slot that is on
    SHOT crafter_tip
    AT 142, 43                      ; the result: no highlight, but its name
    SHOT crafter_out
    LEAVE
; crafter(): opens one, as menu.s fills it in
crafter:
    ENTER
    mov w0, #0
    bl _ui_only
    ADR x19, cft
    mov x0, x19
    mov w1, #BE_ITEMS+9*SK_SIZE
    bl _bzero
    mov w9, #9
    str w9, [x19, #BE_NITEMS]
    mov w9, #0x101                  ; the first and the last
    mov w10, #1
    stp w9, w10, [x19, #BEC_OFF]
    add x0, x19, #BE_ITEMS+4*SK_SIZE
    CSTR x1, "minecraft:oak_planks"
    mov w2, #1
    bl stack
    add x0, x19, #BE_ITEMS+7*SK_SIZE
    CSTR x1, "minecraft:oak_planks"
    mov w2, #1
    bl stack
    ADR x0, mn
    mov w1, #MK_CRAFTER
    ADR x2, iv
    mov x3, x19
    mov x4, #0
    bl _menu_open
    cmp w0, #1
    cset x0, eq
    CHECK "a crafter opens", xzr
    ADR x0, mn                      ; the game does this each tick
    bl _menu_changed
    adrp x9, _gui@GOTPAGE
    ldr x9, [x9, _gui@GOTPAGEOFF]
    ldp w10, w11, [x9, #GU_W]
    sub w10, w10, #176
    sub w11, w11, #166
    asr w10, w10, #1
    asr w11, w11, #1
    PUTI w10, pan_x
    PUTI w11, pan_y
    ADR x0, mn
    mov x1, #0
    CKCALL _ui_container
    WIPE
    LEAVE
; banner(): one with two layers in the result slot, a plain one in the first
banner:
    ENTER
    HOLD 0, orange_banner
    HOLD 3, orange_banner
    COMP_OPEN
    ADR x0, nw
    CSTR x1, "minecraft:banner_patterns"
    mov w2, #10
    mov w3, #2
    bl _nbtw_list
.irp n, bricks, stripe_center
    ADR x0, nw
    CSTR x1, "pattern"
    CSTR x2, "minecraft:\n"
    bl _nbtw_string
    ADR x0, nw
    CSTR x1, "color"
    CSTR x2, "blue"
    bl _nbtw_string
    ADR x0, nw
    bl _nbtw_end
.endr
    COMP_CLOSE 3
    LEAVE
trader:
    ENTER
    ADR x9, offers
    PUTI x9, wv, WV_LIST
    mov w9, #10
    PUTI w9, wv, WV_COUNT
    mov w9, #WVF_VILLAGER|WVF_RESTOCK
    PUTI w9, wv, WV_FLAGS
    mov w9, #3
    mov w10, #90
    mov w11, #20
    PUTI w9, wv, WV_LEVEL
    PUTI w10, wv, WV_XP
    PUTI w11, wv, WV_FUTURE
    mov w9, #0
    PUTI w9, wv, WV_SEL
    LEAVE
; by_villager(): the same offers in villager.s' layout. by_view() undoes it
vcost:                              ; the price it would work out
    ldr w0, [x0, #112]
    ret
by_villager:
    ENTER
    ADR x9, offers
    ADR x10, voffers
    mov w11, #10
1:  ldp q0, q1, [x9]
    stp q0, q1, [x10]
    ldp q0, q1, [x9, #32]
    stp q0, q1, [x10, #32]
    ldp q0, q1, [x9, #64]
    stp q0, q1, [x10, #64]
    ldr w12, [x9, #SK_COUNT]
    str w12, [x10, #112]
    ldr w12, [x9, #OF_BASE]
    str w12, [x10, #SK_COUNT]
    ldr w12, [x9, #OF_FLAGS]        ; 1: used as often as it may be
    lsl w12, w12, #2
    mov w13, #4
    stp w12, w13, [x10, #96]
    add x9, x9, #OF_SIZE
    add x10, x10, #128
    subs w11, w11, #1
    b.ne 1b
    ADR x9, vts
    ADR x10, voffers
    str x10, [x9]
    mov w10, #10
    mov w11, #3
    stp w10, w11, [x9, #8]
    mov w10, #90
    mov w11, #20
    stp w10, w11, [x9, #16]
    mov w10, #5
    stp w10, wzr, [x9, #24]
    adrp x11, _ui_trades@GOTPAGE
    ldr x11, [x11, _ui_trades@GOTPAGEOFF]
    ADR x10, vcost
    stp x9, x10, [x11]
    ADR x9, wv+WV_COUNT             ; not looked at then
    mov w10, #1
    str w10, [x9]
    LEAVE
by_view:
    ENTER
    adrp x11, _ui_trades@GOTPAGE
    ldr x11, [x11, _ui_trades@GOTPAGEOFF]
    stp xzr, xzr, [x11]
    ADR x9, wv+WV_COUNT
    mov w10, #10
    str w10, [x9]
    LEAVE

.macro MOUSEUP
    mov w0, #0
    mov w1, #0
    bl hold
.endm
.macro MOUSEDOWN
    mov w0, #1
    mov w1, #0
    bl hold
.endm
clicks:
    ENTER 16
    ; ---- stonecutter: 20 recipes, two rows out of sight
    OPENS MK_STONECUTTER
    HOLD 0, stone, 12
    ADR x9, cuts
    PUTI x9, wv, WV_LIST
    mov w9, #20
    PUTI w9, wv, WV_COUNT
    bl frame
    CLICK 70, 35
    DID "second row, second recipe", UA_BUTTON, 1, 5
    DID "no slot was clicked", UA_SLOT, 0
    CLICK 115, 67, 1
    DID "any button will do", UA_BUTTON, 2, 11
    WHEEL -1.0
    bl frame
    CLICK 53, 14
    DID "a row further down", UA_BUTTON, 3, 4
    WHEEL -5.0
    bl frame
    CLICK 53, 14
    DID "no further than the last row", UA_BUTTON, 4, 8
    CLICK 53, 50
    DID "the last row", UA_BUTTON, 5, 16
    WHEEL 9.0
    AT 125, 40                      ; the scroller: held, it follows
    MOUSEDOWN
    AT 125, 120
    bl frame
    MOUSEUP
    AT 125, 10
    bl frame
    CLICK 53, 14
    DID "dragged to the end", UA_BUTTON, 6, 8
    mov w9, #1
    PUTI w9, refuse
    CLICK 53, 14
    DID "a refused button", UA_BUTTON, 7, 8
    PUTI wzr, refuse
    HOLD 0, andesite, 1             ; another input: from the top again
    bl frame
    CLICK 53, 14
    DID "a new list", UA_BUTTON, 8, 0
    DROP 0
    bl frame
    CLICK 53, 14
    DID "nothing to cut", UA_BUTTON, 8, 0
    CLICK 143, 33
    DID "slots still work", UA_SLOT, 1, 1

    ; ---- anvil
    OPENS MK_ANVIL
    bl frame
    mov w0, #VK_E                   ; nothing in it: the inventory key closes
    mov w1, #0
    CSTR x0, "x"
    bl keys
    DID "no name without an item", UA_NAME, 0
    HOLD 0, stick
    bl frame
    DID "the item's own name", UA_NAME, 1
    ADR x0, said                    ; which is no new name
    CSTR x1, ""
    bl same
    CHECK "its own name is none", xzr
    KEY VK_E
    CSTR x0, "e"
    bl keys
    ADR x0, said
    CSTR x1, "Sticke"
    bl same
    CHECK "typing goes on at its end", xzr
    CKCALL _ui_top
    cmp w0, #22
    cset x0, eq
    CHECK "the inventory key is a letter there", xzr
    CLICK 63, 26
    CSTR x0, "A "
    bl keys
    ADR x0, said
    CSTR x1, "A Sticke"
    bl same
    CHECK "a click puts the cursor there", xzr
    CLICK 76, 47                    ; an empty slot
    CSTR x0, "B"
    bl keys
    ADR x0, said
    CSTR x1, "A BSticke"
    bl same
    CHECK "and the field keeps the keys", xzr
    CLICK 27, 47
    DID "the slot below it", UA_SLOT, 2, 0
    DROP 0
    bl frame
    WIPE
    KEY VK_E
    CKCALL _ui_top
    cmp w0, #0
    cset x0, eq
    CHECK "empty again, the inventory key closes it", xzr
    DID "closed", UA_CLOSED, 1

    ; ---- enchanting
    OPENS MK_ENCHANT
    HOLD 0, diamond_sword
    HOLD 1, lapis_lazuli, 2
    DATA 0, 3
    DATA 1, 12
    DATA 2, 30
    bl frame
    CLICK 100, 40
    DID "second offer", UA_BUTTON, 1, 1
    CLICK 100, 60
    DID "too little for the third", UA_BUTTON, 1, 1
    mov w9, #UF_WORLD|UF_CREATIVE
    UIW w9, UI_FLAGS
    CLICK 100, 60
    DID "enough for the creative", UA_BUTTON, 2, 2
    mov w9, #UF_WORLD
    UIW w9, UI_FLAGS
    DATA 0, 0
    CLICK 100, 20
    DID "no offer", UA_BUTTON, 2, 2

    ; ---- loom: 24 patterns, two rows out of sight
    OPENS MK_LOOM
    ADR x9, patterns
    PUTI x9, wv, WV_LIST
    mov w9, #24
    PUTI w9, wv, WV_COUNT
    bl frame
    CLICK 61, 14
    DID "first pattern", UA_BUTTON, 1, 0
    WHEEL -2.0
    bl frame
    CLICK 115, 68
    DID "last pattern", UA_BUTTON, 2, 23
    mov w9, #WVF_FULL
    PUTI w9, wv, WV_FLAGS
    CLICK 61, 14
    DID "none on a full banner", UA_BUTTON, 2, 23

    ; ---- beacon
    OPENS MK_BEACON
    DATA 0, 2
    bl frame
    CLICK 170, 110
    DID "nothing chosen, nothing paid", UA_BEACON, 0
    CLICK 70, 80
    DID "strength needs a third level", UA_CLICK, 0
    CLICK 85, 30
    DID "haste", UA_CLICK, 1
    CLICK 85, 30
    DID "haste again", UA_CLICK, 1
    CLICK 180, 50
    DID "the stronger one needs four levels", UA_CLICK, 1
    DATA 0, 4                       ; news from the game: what it says is chosen
    bl frame
    HOLD 0, emerald
    CLICK 170, 110
    DID "not without a power", UA_BEACON, 0
    CLICK 85, 30
    CLICK 180, 50
    CLICK 60, 50                    ; resistance: the second one no longer fits
    CLICK 150, 50                   ; regeneration
    DID "four choices", UA_CLICK, 5
    CLICK 170, 110
    CSTR x0, "minecraft:resistance"
    bl _eff_find
    add w19, w0, #1
    CSTR x0, "minecraft:regeneration"
    bl _eff_find
    add w20, w0, #1
    ADR x9, args
    add x9, x9, #16*UA_BEACON
    ldp x10, x11, [x9]
    cmp w10, w19
    ccmp w11, w20, #0, eq
    cset x0, eq
    CHECK "both powers", x10
    DID "and closed", UA_CLOSED, 1

    ; ---- crafter: the click goes to the game, which switches the slot, and then to the menu
    bl crafter
    ADR x9, mn
    add x9, x9, #MN_SLOTS+45*MS_SIZE
    ldrh w9, [x9, #MS_X]
    cmp w9, #134
    cset x0, eq
    CHECK "its result is the last slot", x9
    CLICK 34, 25
    DID "a click on a slot that is off", UA_SLOT, 1, 0
    CLICK 142, 43
    DID "and on the result", UA_SLOT, 2
    ADR x9, args
    ldr x9, [x9, #16*UA_SLOT]
    cmp x9, #45
    cset x0, eq
    CHECK "which is slot 45", x9

    ; ---- merchant: 10 offers, 7 rows
    OPENS MK_MERCHANT, 1
    bl trader
    bl frame
    KEY VK_R
    DID "nothing to repeat", UA_TRADE, 0
    CLICK 50, 65
    DID "third offer", UA_TRADE, 1, 2
    KEY VK_R
    DID "again", UA_TRADE, 2, 2
    bl by_villager
    KEY VK_R
    DID "and from villager.s", UA_TRADE, 3, 2
    bl by_view
    WHEEL -2.0
    CLICK 50, 20
    DID "two further down", UA_TRADE, 4, 2
    WHEEL -9.0
    CLICK 50, 155
    DID "the last", UA_TRADE, 5, 9
    AT 97, 150
    MOUSEDOWN
    AT 97, 20
    bl frame
    MOUSEUP
    CLICK 50, 20
    DID "dragged to the top", UA_TRADE, 6, 0
    CLICK 220, 37
    DID "the result's slot", UA_SLOT, 1, 2
    LEAVE
; same(cstr, cstr) -> x0 1
same:
    stp x29, x30, [sp, #-16]!
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    ldp x29, x30, [sp], #16
    ret

FN _main
    ENTER 32
    mov w0, #60
    bl _alarm
    bl _assets_open
    cbz w0, 1f
    CSTR x0, "SKIP: no Minecraft install"
    bl _puts
    b 99f
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 2f
    CSTR x0, "SKIP: no pack"
    bl _puts
    b 99f
2:  bl _recipe_init
    bl _model_init
    CKCALL _gui_open
    CKCALL _text_open
    CKCALL _ui_open
    mov x0, #0
    mov w1, #854
    mov w2, #480
    bl _gfx_init
    ADR x19, fpar
    MOV32 w9, 0x3f800000
    str w9, [x19, #FP_DAY]
    MOV32 w9, 0x3e99999a
    stp w9, w9, [x19, #FP_FOG]
    stp w9, w9, [x19, #FP_SKYTOP]
    MOV64 x9, 100000000000
    PUTI x9, now
    ADR x9, game
    UIW x9, UI_ACTION
    ADR x9, iv
    UIW x9, UI_INV
    ADR x9, vit
    UIW x9, UI_VIT
    ADR x9, wv
    UIW x9, UI_WORK
    mov w10, #27
    PUTI w10, vit, VT_XPLEVEL
    mov w9, #UF_WORLD
    UIW w9, UI_FLAGS
    MOV32 w9, 0x3f000000
    UIW w9, UI_PART
    ADR x0, iv
    CSTR x1, "minecraft:cobblestone"
    mov w2, #64
    bl stack
    ADR x0, iv
    add x0, x0, #20*SK_SIZE
    CSTR x1, "minecraft:diamond"
    mov w2, #5
    bl stack
    ADR x19, cut_names
    ADR x20, cuts
    mov w21, #20
3:  ldr x1, [x19], #8
    mov x0, x20
    and w9, w21, #1
    add w2, w9, #1
    bl stack
    add x20, x20, #SK_SIZE
    subs w21, w21, #1
    b.ne 3b
    ADR x19, trades
    ADR x20, offers
    mov w21, #10
4:  ldr x1, [x19]
    ldr w2, [x19, #24]
    mov x0, x20
    bl stack
    ldr x0, [x19, #8]
    CSTR x1, "minecraft:air"
    bl _strcmp
    cbz w0, 5f
    ldr x1, [x19, #8]
    mov w2, #1
    add x0, x20, #OF_COSTB
    bl stack
5:  ldr x1, [x19, #16]
    ldr w2, [x19, #32]
    add x0, x20, #OF_RESULT
    bl stack
    ldr w9, [x19, #28]
    str w9, [x20, #OF_BASE]
    cmp w21, #7                     ; the fourth is sold out
    cset w9, eq
    str w9, [x20, #OF_FLAGS]
    add x19, x19, #40
    add x20, x20, #OF_SIZE
    subs w21, w21, #1
    b.ne 4b
    mov w0, #1281
    mov w1, #722
    bl pictures
    mov w0, #854
    mov w1, #480
    bl pictures
    bl clicks
    GETI w9, most
    str x9, [sp]
    CSTR x0, "fullest frame: %ld quads\n"
    bl _printf
99: CSTR x0, "station"
    bl _t_done
    LEAVE
