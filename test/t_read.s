; Test of the book on a lectern (screens.s, chatlink.s, complink.s, menu.s): the books of test/read_ref.py in a lectern's menu, drawn into
; build/t_read/<name>.bmp; what page buttons, keys, links and the two buttons below tell the game. Nothing is opened: _chl_opener takes it.
;   python3 test/read_ref.py
;   TN=read tools/t.sh chatlink complink score book screens gui text assets font json pack item menu recipe options nbt rng model gfx play netbuf entity chunkwire jmath entname ../test/stub_piston ../test/stub_gui ../test/stub_level
; needs the player's install and build/pack/26.4.1.pack (SKIP without).
.include "test.inc"
.include "parity.inc"
.include "ui.inc"
.include "../../test/stub_net.s"
.set CAP, 60000
.zerofill __DATA,__bss,verts,CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,vit,VT_SIZE,4
.zerofill __DATA,__bss,path,256,4
.zerofill __DATA,__bss,now,8,3
.zerofill __DATA,__bss,mouse,8,3
.zerofill __DATA,__bss,len,8,3
.zerofill __DATA,__bss,last,16,3            ; the last action, how many, how often UA_CLOSED, the last button
.zerofill __DATA,__bss,said,2048,3
.zerofill __DATA,__bss,opened,2048,3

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
.macro TEXT name, at, want
    ADR x0, \at
    CSTR x1, "\want"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "\name", #0
.endm
.macro LABEL name, n, key
    CSTR x0, "\key"
    CKCALL _gui_tr
    mov x1, x0
    adrp x9, _ui_answers@GOTPAGE
    ldr x9, [x9, _ui_answers@GOTPAGEOFF]
    ldr x0, [x9, #8*\n]
    bl _strcmp
    IS "\name", w0, #0
.endm
.macro TOP name, sc
    CKCALL _ui_top
    IS "\name", w0, #\sc
.endm

.text
.p2align 2
.zerofill __DATA,__bss,books,8,3            ; the next book in the file
.zerofill __DATA,__bss,sk,SK_SIZE,4         ; the lectern's slot
.zerofill __DATA,__bss,nv,64,4
.zerofill __DATA,__bss,mn,MN_SIZE,4
.set VK_ESC, 53
.set VK_E, 14
.set VK_PGUP, 116
.set VK_PGDN, 121
.irp f, _entsave_name_free, _entsave_name_slot, _entsave_nbt, _entsave_tag, _save_ws
.globl \f
\f:
.endr
.globl _save_dat_read, _save_dat_write, _vit_attr, _phys_collide, _proj_atan2, _iw_item, _iw_net
_iw_item:
_iw_net:
_phys_collide:
_proj_atan2:
_save_dat_read:
_save_dat_write:
_vit_attr:
    mov x0, #0
    ret
action: ; (w0 UA_*, x1)
    ADR x9, last
    ldr w10, [x9, #4]
    add w10, w10, #1
    stp w0, w10, [x9]
    cmp w0, #UA_CLOSED
    b.ne 2f
    ldr w10, [x9, #8]
    add w10, w10, #1
    str w10, [x9, #8]
2:  cmp w0, #UA_BUTTON
    b.ne 3f
    str w1, [x9, #12]
    b 1f
3:  cmp w0, #UA_CHAT
    b.ne 1f
    ADR x0, said
    mov x2, #2048
    b _strlcpy
1:  mov x0, #0
    ret
opener:
    mov x1, x0
    ADR x0, opened
    mov x2, #2048
    b _strlcpy

begin:
    ENTER
    GETX x7, now
    MOV32 w10, 300000000
    add x7, x7, x10
    PUTX x7, now
    ADR x0, verts
    mov w1, #CAP
    mov w2, #854
    mov w3, #480
    mov w4, #2
    ADR x9, mouse
    ldp w5, w6, [x9]
    CKCALL _gui_begin
    LEAVE
draw:
    ENTER
    bl begin
    CKCALL _ui_draw
    CKCALL _gui_end
    LEAVE
; shot(cstr name)
shot:
    ENTER 16
    mov x19, x0
    bl draw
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
    CSTR x2, "build/t_read/%s.bmp"
    bl _snprintf
    ADR x0, path
    bl _gfx_capture
    LEAVE
; point(w0 x, w1 y in GUI pixels)
point:
    lsl w0, w0, #1
    lsl w1, w1, #1
    ADR x9, mouse
    stp w0, w1, [x9]
    ret
; press(w0 x, w1 y, w2 MOD_*): the left button
press:
    ENTER
    mov w19, w2
    bl point
    bl begin
    ADR x9, mouse
    ldp w3, w4, [x9]
    mov w0, #0
    mov w1, #1
    mov w2, w19
    CKCALL _ui_mouse
    ADR x9, mouse
    ldp w3, w4, [x9]
    mov w0, #0
    mov w1, #0
    mov w2, #0
    CKCALL _ui_mouse
    LEAVE
; lay(): the next book of the file goes into the slot
lay:
    ENTER
    GETX x19, books
    ldr w2, [x19], #4
    add x9, x19, x2
    PUTX x9, books
    ADR x0, nv
    mov x1, x19
    bl _nbtr_root
    CHECK "a book", #0
    CSTR x0, "minecraft:written_book"
    bl _item_find
    ADR x9, sk
    str w0, [x9, #SK_ITEM]
    mov w10, #1
    str w10, [x9, #SK_COUNT]
    mov x0, x9
    ADR x1, nv
    bl _item_comp_set
    LEAVE
; turn(w0 page): what the game does after a button
turn:
    ADR x9, mn
    str w0, [x9, #MN_DATA]
    ret
; open(w0 page)
open:
    ENTER
    mov w19, w0
    ADR x0, mn
    mov w1, #MK_LECTERN
    ADR x2, iv
    ADR x3, sk
    mov w4, #1
    mov x5, #0
    mov w6, #0
    mov x7, #0
    bl _menu_open_items
    IS "the menu opens", w0, #1
    ADR x9, mn
    ldr w9, [x9, #MN_NSLOTS]
    IS "one slot", w9, #1
    mov w0, w19
    bl turn
    ADR x9, last
    stp wzr, wzr, [x9]
    stp wzr, wzr, [x9, #8]
    ADR x0, mn
    CSTR x1, "x"
    CKCALL _ui_container
    TOP "the book", SC_READ
    LEAVE
.macro PRESS x, y
    mov w0, #\x
    mov w1, #\y
    mov w2, #0
    bl press
.endm
.macro BUTTON name, n               ; the last one told, which is forgotten
    ADR x9, last
    ldr w10, [x9, #12]
    str wzr, [x9, #12]
    IS "\name", w10, #\n
.endm
.macro CLOSED name, n
    ADR x9, last
    ldr w10, [x9, #8]
    IS "\name", w10, #\n
.endm
.macro PAGE name, n, count, want    ; its text
    mov w0, #LQ_PAGE
    ADR x1, sk
    mov w2, #\n
    adrp x9, _ui_link@GOTPAGE
    ldr x9, [x9, _ui_link@GOTPAGEOFF]
    ldr x9, [x9]
    blr x9
    mov x19, x0
    IS "\name: pages", w1, #\count
    mov x0, x19
    CSTR x1, "\want"
    bl _strcmp
    cbz w0, 199f
    mov x0, x19                     ; what came instead
    bl _puts
    mov w0, #1
199:
    IS "\name", w0, #0
.endm
.macro KEY k
    mov w0, #\k
    mov w1, #0
    CKCALL _ui_key
.endm
.macro SHOT name, x, y
    mov w0, #\x
    mov w1, #\y
    bl point
    CSTR x0, "\name"
    bl shot
.endm

FN _main
    ENTER 32
    mov w0, #600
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
    CKCALL _chl_init
    adrp x9, _chl_opener@GOTPAGE
    ldr x9, [x9, _chl_opener@GOTPAGEOFF]
    ADR x10, opener
    str x10, [x9]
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
    ADR x9, action
    UIW x9, UI_ACTION
    ADR x9, iv
    UIW x9, UI_INV
    ADR x9, vit
    UIW x9, UI_VIT
    mov w9, #UF_WORLD|UF_SERVER
    UIW w9, UI_FLAGS
    CSTR x0, "build/t_read/books.bin"
    ADR x1, len
    bl _rt_read_file
    PUTX x0, books
    CHECK "the books", #0
    cbz x0, 99f

    ; the lines start at 153,32; page buttons at 160 and 233, 159; the buttons below at 113 and 215, 196
    bl lay
    PAGE "a text with codes", 2, 3, "The \302\2474last\302\247r page"
    mov w0, #0
    bl open
    SHOT links, 156, 63
    PRESS 156, 36
    BUTTON "a link to page 3", 102
    PRESS 156, 72
    BUTTON "a link behind the last page", 102
    PRESS 156, 99
    BUTTON "a link to the same page", 0
    PRESS 156, 81
    TOP "a suggestion does nothing", SC_READ
    PRESS 156, 90
    TOP "a file is no link", SC_READ
    PRESS 230, 36
    BUTTON "behind the word", 0
    PRESS 156, 63
    TEXT "copied", _stub_clip, "copied"
    TOP "and still open", SC_READ
    PRESS 156, 45
    TOP "a site is asked about", SC_ASK
    CKCALL _ui_reading
    IS "the book is behind it", w0, #1
    CKCALL _ui_paused
    IS "a lectern stops nothing", w0, #0
    KEY VK_ESC
    TOP "back to the book", SC_READ
    TEXT "nothing opened", opened, ""
    PRESS 240, 165
    BUTTON "forward", 2
    PRESS 170, 165
    BUTTON "no page before the first", 0
    KEY VK_PGUP
    BUTTON "nor by the key", 1
    KEY VK_PGDN
    BUTTON "forward by key", 2
    mov w0, #1
    bl turn
    SHOT full, 240, 165
    PRESS 170, 165
    BUTTON "back", 1
    mov w0, #2
    bl turn
    SHOT last, 170, 165
    PRESS 240, 165
    BUTTON "no page behind the last", 0
    KEY VK_E
    TOP "E does not close it", SC_READ
    CLOSED "not closed yet", 0
    mov w0, #0
    bl turn
    PRESS 156, 54
    TOP "a command closes the book and asks", SC_ASK
    CLOSED "closed for the command", 1
    CKCALL _ui_reading
    IS "no book any more", w0, #0
    mov w0, #0
    CKCALL _ui_only

    mov w0, #0
    bl open
    KEY VK_ESC
    TOP "Escape", SC_NONE
    CLOSED "Escape closes", 1
    mov w0, #0
    bl open
    PRESS 160, 206
    TOP "Done", SC_NONE
    CLOSED "Done closes", 1
    BUTTON "Done takes nothing", 0
    mov w0, #0
    bl open
    PRESS 260, 206
    BUTTON "take the book", 3
    TOP "taken", SC_NONE
    CLOSED "taking closes", 1
    mov w9, #UF_WORLD|UF_NOBUILD
    UIW w9, UI_FLAGS
    mov w0, #0
    bl open
    SHOT adventure, 5, 5
    PRESS 260, 206
    BUTTON "who may not build takes nothing", 0
    TOP "but it closes", SC_NONE
    mov w9, #UF_WORLD|UF_SERVER
    UIW w9, UI_FLAGS

    bl lay                          ; a book and quill
    PAGE "a quill's page", 0, 2, "plain text"
    PAGE "behind the end is the last", 7, 2, "second"
    mov w0, #0
    bl open
    SHOT quill, 5, 5
    ; another book comes while it is open, as a server's slot packet: the tick sees it
    bl lay
    PAGE "a bare string", 0, 3, "bare"
    PAGE "a list", 2, 3, "a\302\247lb\302\247r"
    PAGE "a component", 1, 3, "mixed"
    CKCALL _ui_tick
    mov w0, #1
    bl turn
    SHOT mixed, 5, 5
    bl lay
    PAGE "no pages", 0, 0, ""
    CKCALL _ui_tick
    SHOT none, 240, 165
    PRESS 240, 165
    BUTTON "no pages, no buttons", 0
    bl lay
    mov w0, #0
    bl turn
    CKCALL _ui_tick
    SHOT huge, 156, 36
    PRESS 156, 36
    TOP "a page that is too long", SC_READ
    ADR x0, sk                      ; the server takes it away
    bl _item_clear
    CKCALL _ui_tick
    SHOT empty, 156, 36
    PRESS 156, 36
    mov w0, #0
    CKCALL _ui_only
    TOP "closed by the game", SC_NONE
    ADR x0, sk                      ; no slot at all
    ADR x0, mn
    mov w1, #MK_LECTERN
    ADR x2, iv
    mov x3, #0
    mov w4, #0
    mov x5, #0
    mov w6, #0
    mov x7, #0
    bl _menu_open_items
    IS "a lectern has a slot", w0, #0
99: CSTR x0, "read"
    bl _t_done
    LEAVE
