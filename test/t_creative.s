; Test of the creative tabs and of what tooltips say: writes every tab with the components of its stacks, and the tooltip of every stack of the
; search, for test/creative_ref.py; counts what searches find; pictures build/t_creative/<name>.bmp.
;   TN=creative tools/t.sh screens snbt hanging gui text assets font json pack item menu recipe options nbt rng model gfx ../test/stub_gui
; needs the player's install and build/pack/26.4.1.pack (SKIP without).
.include "test.inc"
.include "parity.inc"
.include "ui.inc"
.set CAP, 60000
.zerofill __DATA,__bss,verts,CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,vit,VT_SIZE,4
.zerofill __DATA,__bss,path,256,4
.zerofill __DATA,__bss,now,8,3
.zerofill __DATA,__bss,mouse,8,3
.zerofill __DATA,__bss,mn,MN_SIZE,4
.zerofill __DATA,__bss,file,8,3
.zerofill __DATA,__bss,word,8,3
.macro GETX r, s
    adrp x17, \s@PAGE
    ldr \r, [x17, \s@PAGEOFF]
.endm
.macro PUTX r, s
    adrp x17, \s@PAGE
    str \r, [x17, \s@PAGEOFF]
.endm
.macro UIW r, off
    adrp x17, _ui@GOTPAGE
    ldr x17, [x17, _ui@GOTPAGEOFF]
    str \r, [x17, #\off]
.endm
.macro IS name, a, b
    mov w9, \a
    cmp w9, \b
    cset x0, eq
    CHECK "\name", x9
.endm
.text
.p2align 2
begin:
    ENTER
    GETX x7, now
    ADR x0, verts
    mov w1, #CAP
    mov w2, #854
    mov w3, #480
    mov w4, #2
    ADR x9, mouse
    ldp w5, w6, [x9]
    CKCALL _gui_begin
    LEAVE
shot:
    ENTER 16
    mov x19, x0
    bl begin
    CKCALL _ui_draw
    CKCALL _gui_end
    ADR x20, fpar
    str w0, [x20, #FP_HUDQUADS]
    ADR x9, verts
    str x9, [x20, #FP_HUD]
    CKCALL _gui_upload
    mov x0, x20
    bl _gfx_frame
    str x19, [sp]
    ADR x0, path
    mov x1, #256
    CSTR x2, "build/t_creative/%s.bmp"
    bl _snprintf
    ADR x0, path
    bl _gfx_capture
    LEAVE
type:                               ; as the window does it: a key, then its character
    ENTER
    mov x19, x0
    bl begin
1:  ldrb w20, [x19], #1
    cbz w20, 9f
    mov w0, #0x7f
    mov w1, #0
    CKCALL _ui_key
    mov w0, w20
    CKCALL _ui_char
    b 1b
9:  LEAVE
; what hanging.s asks of the world, which is not here
.comm _blk_contents,65536,4
.comm _blk_fx,65536,4
.irp f, _ent_forget, _ent_in_box, _ent_register, _ent_remove, _ent_set_box, _ent_spawn, _entsave_tag, _entsave_untag, _ge_post, _ie_nodrops, _lvl_loaded, _lvl_sound, _name_from_item, _name_put, _name_set, _ent_drop, _ent_boxes
FN \f
    mov x0, #0
    ret
.endr
FN _entsave_register_named
    mov w0, #1
    ret
; put(w0): a word into the file
put:
    stp x29, x30, [sp, #-16]!
    PUTX w0, word
    ADR x0, word
    mov x1, #4
    mov x2, #1
    GETX x3, file
    bl _fwrite
    ldp x29, x30, [sp], #16
    ret
; tab(w0) -> w0 how many: written as tab, n, then item, damage, count, length and bytes of the components
tab:
    ENTER
    mov w19, w0
    CKCALL _ui_creative
    mov x20, x0
    mov w21, w1
    mov w22, w1
    mov w0, w19
    bl put
    mov w0, w21
    bl put
1:  cbz w21, 9f
    ldr w0, [x20, #SK_ITEM]
    bl put
    ldr w0, [x20, #SK_DAMAGE]
    bl put
    ldr w0, [x20, #SK_COUNT]
    bl put
    ldr x23, [x20, #SK_COMP]
    mov w0, #0
    cbz x23, 2f
    ldr w0, [x23, #CM_LEN]
2:  mov w24, w0
    bl put
    cbz w24, 3f
    add x0, x23, #CM_BYTES
    mov x1, #1
    mov x2, x24
    GETX x3, file
    bl _fwrite
3:  add x20, x20, #SK_SIZE
    sub w21, w21, #1
    b 1b
9:  mov w0, w22
    LEAVE
; tips(): the tooltips of the search, a line each, an empty one ends with \001 between stacks
tips:
    ENTER
    mov w0, #6
    CKCALL _ui_creative
    mov x20, x0
    mov w21, w1
1:  cbz w21, 9f
    mov x0, x20
    mov w1, #1
    CKCALL _ui_tip_lines
    mov x22, x0
    mov w23, w1
2:  cbz w23, 3f
    ldr x0, [x22], #8
    GETX x1, file
    bl _fputs
    mov w0, #'\n'
    GETX x1, file
    bl _fputc
    sub w23, w23, #1
    b 2b
3:  mov w0, #1
    GETX x1, file
    bl _fputc
    add x20, x20, #SK_SIZE
    sub w21, w21, #1
    b 1b
9:  LEAVE
; find(cstr) -> w0 how many the search shows for it, x1 the first
find:
    ENTER
    mov x19, x0
    mov w0, #0
    CKCALL _ui_creative
    ; the tab of the search, with the mouse: 195 wide, 136 high, its tab at 182, -12
    mov w0, #0
    bl tabclick
    mov w0, #1
    bl tabclick
    mov x0, x19
    bl type
    mov w0, #6
    CKCALL _ui_creative
    mov w20, w1
    mov x21, x0
    mov w0, w20
    mov x1, x21
    LEAVE
tabclick:                           ; (w0 0 the first tab, 1 the search)
    ENTER
    mov w9, #13
    mov w10, #182
    cmp w0, #0
    csel w0, w9, w10, eq
    add w0, w0, #(427-195)/2
    mov w1, #(240-136)/2-12
    lsl w0, w0, #1
    lsl w1, w1, #1
    ADR x9, mouse
    stp w0, w1, [x9]
    bl begin
    mov w19, #1
1:  ADR x9, mouse
    ldp w3, w4, [x9]
    mov w0, #0
    mov w1, w19
    mov w2, #0
    CKCALL _ui_mouse
    subs w19, w19, #1
    b.eq 1b
    bl begin
    LEAVE
over1:                              ; (w0 slot 0 to 44) the mouse on it
    mov w9, #9
    udiv w10, w0, w9
    msub w11, w10, w9, w0
    mov w9, #18
    mul w10, w10, w9
    mul w11, w11, w9
    add w11, w11, #(427-195)/2+17
    add w10, w10, #(240-136)/2+26
    lsl w11, w11, #1
    lsl w10, w10, #1
    ADR x9, mouse
    stp w11, w10, [x9]
    ret
.macro SHOT name
    CSTR x0, "\name"
    bl shot
.endm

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
    PUTX x9, now
    ADR x9, iv
    UIW x9, UI_INV
    ADR x9, vit
    UIW x9, UI_VIT
    CKCALL _hang_init
    CSTR x0, "operatorItemsTab"
    CKCALL _opt_find
    mov w1, w0
    adrp x9, _ui@GOTPAGE
    ldr x9, [x9, _ui@GOTPAGEOFF]
    ldr x0, [x9, #UI_OPT]
    mov x2, #1
    CKCALL _opt_set_i
    mov w9, #UF_WORLD|UF_CREATIVE|1<<9
    UIW w9, UI_FLAGS
    ADR x0, mn
    mov w1, #MK_INVENTORY
    ADR x2, iv
    mov x3, #0
    mov x4, #0
    CKCALL _menu_open
    ADR x9, mn
    UIW x9, UI_MENU
    ADR x0, mn
    mov x1, #0
    CKCALL _ui_container
    CKCALL _ui_top
    IS "the creative inventory", w0, #SC_CREATIVE
    CSTR x0, "build/t_creative/tabs.bin"
    CSTR x1, "wb"
    bl _fopen
    PUTX x0, file
    mov w19, #0
1:  mov w0, w19
    bl tab
    add w19, w19, #1
    cmp w19, #14
    b.lo 1b
    GETX x0, file
    bl _fclose
    CSTR x0, "build/t_creative/tips.txt"
    CSTR x1, "wb"
    bl _fopen
    PUTX x0, file
    bl tips
    GETX x0, file
    bl _fclose
    mov x0, #8                      ; CLOCK_UPTIME_RAW: a search over everything
    bl _clock_gettime_nsec_np
    mov x19, x0
    CSTR x0, "sharpness"
    bl find
    mov w20, w0
    mov x0, #8
    bl _clock_gettime_nsec_np
    sub x0, x0, x19
    MOV32 w9, 1000000
    udiv x0, x0, x9
    str x0, [sp]
    CSTR x0, "nine letters searched in %lld ms\n"
    bl _printf
    IS "search for sharpness: five books", w20, #5
    mov w0, #4
    bl over1
    SHOT sharpness
    CSTR x0, "aztec"
    bl find
    IS "search for a painting", w0, #2
    mov w0, #0
    bl over1
    SHOT painting
    CSTR x0, "swiftness"
    bl find
    mov w0, #1
    bl over1
    SHOT swiftness
99: CSTR x0, "creative"
    bl _t_done
    LEAVE
