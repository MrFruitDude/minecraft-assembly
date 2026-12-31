; A screen of the game drawn and used with the mouse and the keys, without a world: for tests of screens. The file that
; includes this has a macro SHOTDIR before it, which puts the pictures' name for printf (%d the width, %s the name) into x2.
;   ui_start() -> w0 1 ready; frame(); SHOT "name"; AT x, y; CLICK x, y, button; WHEEL lines; KEY key, mods; TYPE "text"; TOP "check", SC_*
.set CAP, 60000
.set GU_NOW_STEP, 300000000         ; no two clicks are a double click
.zerofill __DATA,__bss,verts,CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,vit,VT_SIZE,4
.zerofill __DATA,__bss,path,256,4
.zerofill __DATA,__bss,size_w,4,2
.zerofill __DATA,__bss,size_h,4,2
.zerofill __DATA,__bss,mouse_x,4,2
.zerofill __DATA,__bss,mouse_y,4,2
.zerofill __DATA,__bss,now,8,3
.macro PUTI w, sym
    ADR x17, \sym
    str \w, [x17]
.endm
.macro GETI w, sym
    ADR x17, \sym
    ldr \w, [x17]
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
.macro WHEEL v
    fmov s0, #\v
    CKCALL _ui_scroll
.endm
.macro KEY k, mods=0
    mov w0, #\k
    mov w1, #\mods
    CKCALL _ui_key
.endm
.macro TYPE text
    CSTR x0, "\text"
    bl type
.endm
.macro TOP name, sc
    bl _ui_top
    cmp w0, #\sc
    mov w9, w0
    cset w0, eq
    CHECK "\name", x9
.endm
.text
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
    SHOTDIR
    bl _snprintf
    ADR x0, path
    bl _gfx_capture
    LEAVE
; at(w0 x, w1 y): the mouse to that place on the panel
at:
    ENTER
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

; type(x0 cstr)
type:
    ENTER
    mov x19, x0
1:  ldrb w20, [x19], #1
    cbz w20, 2f
    bl frame
    mov w0, #0x7f                   ; a key goes down before its character comes
    mov w1, #0
    bl _ui_key
    mov w0, w20
    CKCALL _ui_char
    b 1b
2:  bl frame
    LEAVE
game:                               ; what the screens ask of the game: nothing here
    mov x0, #0
    ret

; ui_start() -> w0 1: assets, pack, texts, screens and a picture of 854 by 480 (427 by 240 at scale 2)
ui_start:
    ENTER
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
    mov w0, #854                    ; 427 by 240 at scale 2
    mov w1, #480
    PUTI w0, size_w
    PUTI w1, size_h
    bl _gfx_resize
    mov w0, #1
    LEAVE
99: mov w0, #0
    LEAVE
