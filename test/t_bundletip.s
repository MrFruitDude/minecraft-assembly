; What a bundle holds in its tooltip, the wheel over it, and when the choice goes, in screens.s with bundle.s and menu.s behind it.
; Pictures build/t_bundletip/<name>.bmp, checked by test/bundletip_ref.py.
;   TN=bundletip tools/t.sh screens bundle snbt hanging gui text assets font json pack item menu recipe options nbt rng model gfx score netbuf jmath ../test/stub_gui
; needs the player's install and build/pack/26.4.1.pack (SKIP without).
.include "test.inc"
.include "parity.inc"
.include "ui.inc"
.set CAP, 60000
.set GU_W, 32
.set GU_H, 36
.set AT_X, 125                      ; the inventory on 427 x 240
.set AT_Y, 37
.globl _win_state
.zerofill __DATA,__bss,_win_state,192,4
.zerofill __DATA,__bss,verts,CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,mn,MN_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,nw,32,3
.zerofill __DATA,__bss,path,256,4
.zerofill __DATA,__bss,mouse,8,3
.zerofill __DATA,__bss,now,8,3
.zerofill __DATA,__bss,told,16,3            ; _rm_bundle: how often, slot, index
.zerofill __DATA,__bss,asked,8,3            ; for _ui_item_tip
.zerofill __DATA,__bss,took,4,2             ; UA_SLOT says so
.macro PUTI w, sym, off=0
    adrp x17, \sym@PAGE+\off
    str \w, [x17, \sym@PAGEOFF+\off]
.endm
.macro GETI w, sym, off=0
    adrp x17, \sym@PAGE+\off
    ldr \w, [x17, \sym@PAGEOFF+\off]
.endm
.macro IS name, want                ; w0
    MOV32 w9, \want
    cmp w0, w9
    mov w10, w0
    cset x0, eq
    CHECK "\name", x10
.endm
.macro TOLD name, times, slot, index
    ADR x9, told
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    cmp w10, #\times
    mov w13, #\slot
    ccmp w11, w13, #0, eq
    mov w13, #\index
    ccmp w12, w13, #0, eq
    cset x0, eq
    CHECK "\name", x10
.endm
.macro SEL name, slot, want         ; the choice of the bundle in that place of the inventory, -1 none
    ADR x9, iv
    ldr w0, [x9, #\slot*SK_SIZE+SK_AUX]
    sub w0, w0, #1
    IS "\name", \want
.endm
.macro GIVE slot, item, comps=""
    mov w0, #\slot
    CSTR x1, "minecraft:\item"
    CSTR x2, "\comps"
    bl give
.endm
.macro SHOT name
    CSTR x0, "\name"
    bl shot
.endm
.macro OVER slot                    ; the mouse on the middle of a menu slot
    mov w0, #\slot
    bl over
.endm
.macro WHEEL v
    fmov s0, #\v
    CKCALL _ui_scroll
.endm
.text
.p2align 2
; what hanging.s and score.s ask of the world, which is not here
.comm _blk_contents,65536,4
.comm _blk_fx,65536,4
.irp f, _ent_forget, _ent_in_box, _ent_register, _ent_remove, _ent_set_box, _ent_spawn, _entsave_tag, _entsave_untag, _ge_post, _ie_nodrops, _lvl_loaded, _lvl_sound, _name_from_item, _name_put, _name_set, _ent_drop, _ent_boxes, _save_dat_read, _save_dat_write, _vit_attr
FN \f
    mov x0, #0
    ret
.endr
FN _entsave_register_named
    mov w0, #1
    ret
FN _rm_bundle
    ADR x9, told
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w0, [x9]
    str w1, [x9, #8]
    ret
game:
    cmp w0, #21                     ; UA_SLOT
    b.ne 1f
    GETI w0, took
    ret
1:  mov x0, #0
    ret
; give(w0 slot of the inventory, cstr item, cstr components or "")
give:
    ENTER 64
    ADR x19, iv
    mov w9, w0
    add x19, x19, x9, lsl #5
    mov x20, x2
    mov x21, x1
    mov x0, x19
    bl _item_clear
    mov x0, x21
    bl _item_find
    mov w1, w0
    mov x0, x19
    mov w2, #1
    CKCALL _item_set
    ldrb w9, [x20]
    cbz w9, 9f
    ADR x0, nw
    CKCALL _nbtw_init
    mov x0, x20
    ADR x1, nw
    CKCALL _snbt_comps
    CHECK "the components can be read", x20
    mov x0, sp
    ADR x9, nw
    ldp x1, x2, [x9]
    CKCALL _nbtr_root
    mov x0, x19
    mov x1, sp
    CKCALL _item_comp_set
    ADR x0, nw
    CKCALL _nbtw_free
9:  LEAVE
over:
    ENTER
    ADR x9, mn
    add x9, x9, w0, uxtw #4
    ldrsh w10, [x9, #MN_SLOTS+MS_X]
    ldrsh w11, [x9, #MN_SLOTS+MS_Y]
    add w10, w10, #AT_X+8
    add w11, w11, #AT_Y+8
    lsl w10, w10, #1
    lsl w11, w11, #1
    ADR x9, mouse
    stp w10, w11, [x9]
    bl frame
    LEAVE
begin:
    ENTER
    adrp x9, now@PAGE
    ldr x7, [x9, now@PAGEOFF]
    MOV32 w10, 50000000
    add x7, x7, x10
    str x7, [x9, now@PAGEOFF]
    ADR x0, verts
    mov w1, #CAP
    mov w2, #854
    mov w3, #480
    mov w4, #2
    ADR x9, mouse
    ldp w5, w6, [x9]
    CKCALL _gui_begin
    LEAVE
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
    ADR x9, asked
    ldr x0, [x9]
    cbz x0, 1f
    CSTR x1, "Last"
    CKCALL _ui_item_tip
1:
    CKCALL _gui_end
    ADR x20, fpar
    str w0, [x20, #FP_HUDQUADS]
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
    str x19, [sp]
    ADR x0, path
    mov x1, #256
    CSTR x2, "build/t_bundletip/%s.bmp"
    bl _snprintf
    ADR x0, path
    bl _gfx_capture
    LEAVE

FN _main
    ENTER
    mov w0, #60
    bl _alarm
    bl _assets_open
    cbz w0, 1f
    CSTR x0, "SKIP: no Minecraft install"
    bl _rt_log
    b 99f
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 2f
    CSTR x0, "SKIP: no pack"
    bl _rt_log
    b 99f
2:  bl _recipe_init
    bl _model_init
    CKCALL _hang_init
    CKCALL _bdl_init
    CKCALL _gui_open
    CKCALL _text_open
    CKCALL _ui_open
    mov x0, #0
    mov w1, #854
    mov w2, #480
    bl _gfx_init
    MOV64 x9, 100000000000
    adrp x10, now@PAGE
    str x9, [x10, now@PAGEOFF]
    adrp x19, _ui@GOTPAGE
    ldr x19, [x19, _ui@GOTPAGEOFF]
    ADR x9, game
    str x9, [x19, #UI_ACTION]
    ADR x20, iv
    str x20, [x19, #UI_INV]

    GIVE 9, "bundle"
    GIVE 10, "red_bundle", "[bundle_contents=[{id:'minecraft:stone',count:16},{id:'minecraft:dirt',count:5},{id:'minecraft:diamond_sword',components:{'minecraft:damage':100}}]]"
    GIVE 11, "bundle", "[bundle_contents=[{id:'minecraft:stone',count:64}]]"
    GIVE 12, "bundle", "[bundle_contents=[{id:'stone'},{id:'dirt'},{id:'sand'},{id:'gravel'},{id:'apple'},{id:'stick'},{id:'coal'},{id:'diamond'},{id:'emerald'},{id:'bread'},{id:'arrow'},{id:'bone'}]]"
    GIVE 13, "bundle", "[bundle_contents=[{id:'stone'},{id:'dirt'},{id:'sand'},{id:'gravel'},{id:'apple'},{id:'stick'},{id:'coal'},{id:'diamond'},{id:'emerald'},{id:'bread'},{id:'arrow'},{id:'bone',count:2},{id:'clay_ball',count:4}],lore=['One','A much longer line than the picture is wide']]"
    GIVE 14, "bundle", "[bundle_contents=[{id:'stone',count:3}],tooltip_display={hidden_components:['minecraft:bundle_contents']}]"
    GIVE 15, "bundle", "[bundle_contents=[{id:'bundle',components:{bundle_contents:[{id:'dirt',count:2},{id:'stone'}]}},{id:'golden_apple',count:2,components:{'minecraft:rarity':'epic'}}]]"
    GIVE 16, "stone"
    GIVE 17, "stick", "[custom_name='This is a very long custom item name that the game wraps over several lines',lore=[{text:'Short',color:'green'},{text:'This green line is longer than one hundred and seventy pixels too',color:'green'}]]"
    GIVE 18, "stick", "[custom_name='This is a very long custom item name that the game wraps over several lines']"
    GIVE 19, "bundle", "[custom_name='This is a very long custom item name that the game wraps',bundle_contents=[{id:'stone'}],tooltip_display={split_lines:0b}]"
    GIVE 20, "bundle", "[custom_name='This is a very long custom item name that the game wraps',bundle_contents=[{id:'stone'}]]"
    GIVE 0, "blue_bundle", "[bundle_contents=[{id:'stone',count:7},{id:'dirt'},{id:'sand'},{id:'gravel'},{id:'apple'}]]"

    ADR x0, mn
    mov w1, #MK_INVENTORY
    mov x2, x20
    mov x3, #0
    mov x4, #0
    CKCALL _menu_open
    IS "the menu opens", 1
    ADR x0, mn
    mov x1, #0
    CKCALL _ui_container
    bl frame

    OVER 9
    SHOT empty
    OVER 10
    SHOT three
    OVER 11
    SHOT full
    OVER 12
    SHOT twelve
    OVER 13
    SHOT thirteen
    OVER 14
    SHOT hidden
    OVER 15
    SHOT nested
    OVER 36                         ; the first of the hotbar: the box would leave the picture below
    SHOT low
    OVER 16
    SHOT plain
    OVER 17
    SHOT long
    OVER 18
    SHOT long_name
    OVER 19
    SHOT whole
    OVER 20
    SHOT long_bundle
    OVER 21                         ; an empty slot: only what is asked for, as books and dialogs do
    ADR x9, asked
    add x10, x20, #18*SK_SIZE
    str x10, [x9]
    SHOT asked
    ADR x9, asked
    str xzr, [x9]

    ; the wheel
    OVER 16
    WHEEL 1.0
    TOLD "the wheel over stone chooses nothing", 0, 0, 0
    OVER 9
    WHEEL 1.0
    TOLD "nor over an empty one", 0, 0, 0
    CKCALL _ui_tick
    OVER 10
    CKCALL _ui_tick
    TOLD "leaving the empty one says so", 1, 9, -1
    WHEEL -1.0
    SEL "down: the first", 10, 0
    TOLD "and the server hears it", 2, 10, 0
    SHOT chosen
    WHEEL -1.0
    SEL "down again: the second", 10, 1
    WHEEL 1.0
    WHEEL 1.0
    SEL "up twice: around to the last", 10, 2
    SHOT chosen_last
    CKCALL _ui_tick
    SEL "it stays while the mouse does", 10, 2
    OVER 16
    CKCALL _ui_tick
    SEL "and goes with it", 10, -1
    TOLD "the server hears that too", 6, 10, -1
    CKCALL _ui_tick
    TOLD "once", 6, 10, -1

    ; the hotbar's
    OVER 36
    CKCALL _ui_tick
    WHEEL -1.0
    SEL "in the hotbar as well", 0, 0
    TOLD "by the menu's number", 7, 36, 0

    ; something in the hand
    OVER 10
    WHEEL -1.0
    ADR x0, mn
    add x0, x0, #MN_CARRIED
    ADR x1, iv
    add x1, x1, #16*SK_SIZE
    CKCALL _item_copy
    SHOT carried
    OVER 16
    SHOT carried_plain
    ADR x0, mn
    add x0, x0, #MN_CARRIED
    CKCALL _item_clear

    ; a Shift click and a swap: the choice goes before the click does, also when the server answers it
    mov w9, #1
    PUTI w9, took
    OVER 10
    CKCALL _ui_tick
    WHEEL -1.0
    mov w0, #0
    mov w1, #1
    mov w2, #1
    ADR x9, mouse
    ldp w3, w4, [x9]
    CKCALL _ui_mouse
    mov w0, #0
    mov w1, #0
    mov w2, #1
    ADR x9, mouse
    ldp w3, w4, [x9]
    CKCALL _ui_mouse
    SEL "a Shift click ends the choice", 10, -1
    WHEEL -1.0
    SEL "chosen again", 10, 0
    mov w0, #19                     ; 2
    mov w1, #0
    CKCALL _ui_key
    SEL "so does a swap", 10, -1
    PUTI wzr, took

    ; closing
    CKCALL _ui_tick
    WHEEL -1.0
    SEL "and once more", 10, 0
    mov w0, #0
    CKCALL _ui_only
    SEL "closing ends it", 10, -1

    ; the creative screen: the picker's tab, then its hotbar
    ldr w9, [x19, #UI_FLAGS]
    orr w9, w9, #2
    str w9, [x19, #UI_FLAGS]
    ADR x0, mn
    mov w1, #MK_INVENTORY
    mov x2, x20
    mov x3, #0
    mov x4, #0
    CKCALL _menu_open
    ADR x0, mn
    mov x1, #0
    CKCALL _ui_container
    bl frame
    ADR x9, mouse                   ; first of the hotbar: 9, 112 in a panel of 195 x 136 at 116, 52
    mov w10, #(116+17)*2
    mov w11, #(52+120)*2
    stp w10, w11, [x9]
    bl frame
    CKCALL _ui_tick
    ADR x9, told
    str wzr, [x9]
    WHEEL -1.0
    SEL "in the picker's hotbar", 0, 0
    TOLD "by the open menu's number, not the picker's", 1, 36, 0
    ADR x9, mouse                   ; the picker's first
    mov w10, #(116+17)*2
    mov w11, #(52+26)*2
    stp w10, w11, [x9]
    bl frame
    CKCALL _ui_tick
    SEL "gone with the mouse", 0, -1
    WHEEL -1.0
    TOLD "the picker's own stacks have none", 2, 36, -1
99: CSTR x0, "bundletip"
    bl _t_done
    LEAVE
