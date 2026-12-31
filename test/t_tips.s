; What the components of a stack say in its tooltip: writes the lines of every stack of build/t_tips/cases.txt for test/tips_ref.py.
;   python3 -I test/tips_ref.py make
;   TN=tips tools/t.sh screens snbt score netbuf hanging gui text assets font json pack item menu recipe options nbt rng model gfx ../test/stub_gui
;   python3 -I test/tips_ref.py
; needs the player's install and build/pack/26.4.1.pack (SKIP without).
.include "test.inc"
.include "parity.inc"
.include "ui.inc"
.zerofill __DATA,__bss,in,8,3
.zerofill __DATA,__bss,out,8,3
.zerofill __DATA,__bss,text,8192,3
.zerofill __DATA,__bss,stack,SK_SIZE,3
.zerofill __DATA,__bss,nw,32,3
.macro GETX r, s
    adrp x17, \s@PAGE
    ldr \r, [x17, \s@PAGEOFF]
.endm
.macro PUTX r, s
    adrp x17, \s@PAGE
    str \r, [x17, \s@PAGEOFF]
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
; one(cstr "item components"): its lines into the file, \001 behind the last. w0 0 when it cannot be read
one:
    ENTER 64
    mov x19, x0
    mov w1, #'\n'
    bl _strchr
    cbz x0, 1f
    strb wzr, [x0]
1:  mov x0, x19
    mov w1, #' '
    bl _strchr
    strb wzr, [x0], #1
    mov x20, x0
    CSTR x1, "minecraft:"
    str x1, [sp, #-16]!
    str x19, [sp, #8]
    ADR x0, path
    mov x1, #256
    CSTR x2, "%s%s"
    bl _snprintf
    add sp, sp, #16
    ADR x0, path
    CKCALL _item_find
    tbnz w0, #31, 8f
    mov w1, w0
    ADR x0, stack
    mov w2, #1
    CKCALL _item_set
    ldrb w9, [x20]
    cbz w9, 2f
    ADR x0, nw
    CKCALL _nbtw_init
    mov x0, x20
    ADR x1, nw
    CKCALL _snbt_comps
    cbz w0, 8f
    mov x0, sp
    ADR x9, nw
    ldp x1, x2, [x9]
    CKCALL _nbtr_root
    ADR x0, stack
    mov x1, sp
    CKCALL _item_comp_set
    ADR x0, nw
    CKCALL _nbtw_free
2:  ADR x0, stack
    mov w1, #0
    CKCALL _ui_tip_lines
    mov x21, x0
    mov w22, w1
3:  cbz w22, 4f
    ldr x0, [x21], #8
    GETX x1, out
    bl _fputs
    mov w0, #'\n'
    GETX x1, out
    bl _fputc
    sub w22, w22, #1
    b 3b
4:  mov w0, #1
    GETX x1, out
    bl _fputc
    ADR x0, stack
    CKCALL _item_clear
    mov w0, #1
    LEAVE
8:  str x20, [sp, #-16]!
    CSTR x0, "cannot be read: %s\n"
    bl _printf
    add sp, sp, #16
    mov w0, #0
    LEAVE
.zerofill __DATA,__bss,path,256,4

FN _main
    ENTER 16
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
    CKCALL _hang_init
    CKCALL _gui_open
    CKCALL _text_open
    CKCALL _ui_open
    CSTR x0, "build/t_tips/cases.txt"
    CSTR x1, "rb"
    bl _fopen
    PUTX x0, in
    CSTR x0, "build/t_tips/lines.txt"
    CSTR x1, "wb"
    bl _fopen
    PUTX x0, out
3:  ADR x0, text
    mov w1, #8192
    GETX x2, in
    bl _fgets
    cbz x0, 4f
    bl one
    CHECK "a stack read from its text", x0
    b 3b
4:  GETX x0, out
    bl _fclose
99: CSTR x0, "tips"
    bl _t_done
    LEAVE
