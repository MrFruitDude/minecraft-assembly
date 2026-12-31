; The list of resource packs (packui.s over screens.s and the real respack.s) with the packs of packui_make.py: what clicks, the
; wheel, the search and the question for a pack of another version do; leaving; the folder changing; what covers the picture; packs
; with broken texts. Pictures build/t_packui/<w>_*.
;   python3 -I test/packui_make.py build/t_packui/home
;   TN=packui tools/t.sh packui respack screens gui text assets font json pack item menu recipe options nbt rng model gfx score netbuf ../test/stub_gui
.include "test.inc"
.include "parity.inc"
.include "ui.inc"
.include "respack.inc"
.set CAP, 60000
.set GU_W, 32
.set GU_H, 36
.set VK_TAB, 48
.set VK_RETURN, 36
.set VK_ESC, 53

.zerofill __DATA,__bss,verts,CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,vit,VT_SIZE,4
.zerofill __DATA,__bss,path,256,4
.zerofill __DATA,__bss,did,64*4,4
.zerofill __DATA,__bss,args,64*16,4
.zerofill __DATA,__bss,size_w,4,2
.zerofill __DATA,__bss,size_h,4,2
.zerofill __DATA,__bss,mouse_x,4,2
.zerofill __DATA,__bss,mouse_y,4,2
.zerofill __DATA,__bss,now,8,3
.zerofill __DATA,__bss,most,4,2
.zerofill __DATA,__bss,pan_x,4,2            ; what clicks are counted from: the left end of the list, 280 wide
.zerofill __DATA,__bss,pan_y,4,2
.zerofill __DATA,__bss,seed,8,3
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
.macro WHEEL v
    fmov s0, #\v
    CKCALL _ui_scroll
.endm
.macro KEY k
    mov w0, #\k
    mov w1, #0
    CKCALL _ui_key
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
    CSTR x2, "build/t_packui/%d_%s.bmp"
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


.zerofill __DATA,__bss,saves,4,2
.zerofill __DATA,__bss,starts,4,2
.zerofill __DATA,__bss,state,4,2
.zerofill __DATA,__bss,ids,8*8,3
.zerofill __DATA,__bss,total,4,2
.text
game:
    ADR x9, did
    ldr w10, [x9, w0, uxtw #2]
    add w10, w10, #1
    str w10, [x9, w0, uxtw #2]
    ADR x9, args
    add x9, x9, x0, lsl #4
    stp x1, x2, [x9]
    mov x0, #0
    ret
.globl _save_dat_read, _save_dat_write, _vit_attr
_save_dat_read:                             ; score.s has them, this test never gets there
_save_dat_write:
_vit_attr:
    mov x0, #0
    ret
FN _cl_save_options
    GETI w9, saves
    add w9, w9, #1
    PUTI w9, saves
    mov w0, #0
    ret
FN _rl_start
    GETI w9, starts
    add w9, w9, #1
    PUTI w9, starts
    ret
FN _rl_state
    GETI w0, state
    ret

; two(w0 side) -> w0 how many. order(cstr) -> x0 1 when the chosen packs begin, from the top, with these letters: the first of
; their names, v the game's own
order:
    ENTER
    mov x19, x0
    mov w20, #0
1:  ldrb w21, [x19], #1
    mov w0, #1
    mov w1, w20
    bl _rp_info
    cbz x0, 3f
    cbz w21, 8f
    ldr x0, [x0, #RI_ID]
    ldrb w9, [x0]
    cmp w9, #'f'                    ; file/
    b.ne 2f
    ldrb w9, [x0, #5]
2:  add w20, w20, #1
    cmp w9, w21
    b.eq 1b
    b 8f
3:  cbnz w21, 8f
    mov x0, #1
    LEAVE
8:  mov x0, #0
    LEAVE
.macro ORDER name, letters
    CSTR x0, "\letters"
    bl order
    CHECK "\name", xzr
.endm
.macro TOP name, sc
    bl _ui_top
    mov w9, w0
    cmp w0, #\sc
    cset x0, eq
    CHECK "\name", x9
.endm
.macro COUNT name, sym, n
    GETI w9, \sym
    cmp w9, #\n
    cset x0, eq
    CHECK "\name", x9
.endm
.macro HOME dir
    ADR x0, path
    CSTR x1, "build/t_packui/home/\dir"
    mov x2, #256
    bl _strlcpy
    ADR x0, path
    ADR x1, _ui
    ldr x1, [x1, #UI_OPT]
    bl _rp_init
.endm
; ON side, row, dx, dy: the place of a pack's picture at 640 by 400
.macro ON side, row, dx, dy
    CLICK 109+230*\side+\dx, 66+36*\row+\dy
    bl frame
.endm
.macro OPEN
    CKCALL _ui_resource_packs
    bl frame
.endm
.macro TYPE c                               ; the key, then its letter, as win.s sends them
    KEY 2
    mov w0, #\c
    CKCALL _ui_char
    bl frame
.endm
.macro SECOND
    GETI x9, now
    MOV32 w10, 1000000000
    add x9, x9, x10
    PUTI x9, now
    bl frame
.endm
; both() -> w0 packs in both lists
both:
    ENTER
    mov w0, #0
    bl _rp_count
    mov w19, w0
    mov w0, #1
    bl _rp_count
    add w0, w0, w19
    LEAVE
; rnd(w0 n) -> w0 0..n-1
rnd:
    GETI x9, seed
    MOV64 x10, 6364136223846793005
    MOV64 x11, 1442695040888963407
    madd x9, x9, x10, x11
    PUTI x9, seed
    lsr x9, x9, #33
    udiv x10, x9, x0
    msub x0, x10, x0, x9
    ret

FN _main
    ENTER 32
    mov w0, #100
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
    CKCALL _pku_open
    mov x0, #0
    mov w1, #1280
    mov w2, #800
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
    UIW wzr, UI_FLAGS
    mov w9, #1280
    PUTI w9, size_w
    mov w9, #800
    PUTI w9, size_h
    HOME few
    PUTI wzr, pan_x
    PUTI wzr, pan_y
    mov w0, #SC_TITLE
    CKCALL _ui_only
    mov w0, #SC_OPTIONS
    CKCALL _ui_show
    bl frame
    SHOT "options"
    CLICK 240, 165                  ; the fourth row, on the left
    TOP "the options open it", SC_PACKS
    bl frame
    bl frame
    bl frame
    AT 5, 5
    ORDER "only the game's own is chosen", "v"
    SHOT "first"
    ON 0, 0, 80, 10                 ; beside the picture
    SHOT "lit"
    ORDER "which chooses nothing", "v"
    ON 0, 0, 10, 10
    SHOT "chosen"
    ORDER "the picture does", "av"
    ON 0, 0, 10, 10                 ; b went up
    ORDER "a second goes on top", "bav"
    AT 337+4+24, 66+36+8
    bl frame
    SHOT "arrows"
    ON 1, 1, 24, 8                  ; up
    ORDER "up", "abv"
    ON 1, 0, 24, 8                  ; there is no higher place
    ORDER "not over the top", "abv"
    ON 1, 0, 24, 24                 ; down
    ORDER "down", "bav"
    ON 1, 1, 24, 24
    ORDER "below the game's own too", "bva"
    ON 1, 2, 24, 24
    ORDER "but not off the end", "bva"
    ON 1, 2, 24, 8
    ORDER "and up again", "bav"
    ON 1, 2, 8, 8
    ORDER "which cannot be taken off", "bav"
    ON 1, 0, 8, 8
    ORDER "but others can", "av"
    AT 5, 5
    SHOT "off"
    ; ---- made for another version: the third, after b and c
    AT 109+8, 66+36+8
    bl frame
    SHOT "old"
    ON 0, 1, 8, 8
    TOP "it is asked", SC_ASK
    SHOT "asked"
    CLICK 400, 217                  ; no
    bl frame
    TOP "no goes back", SC_PACKS
    ORDER "no", "av"
    ON 0, 1, 8, 8
    KEY VK_ESC
    bl frame
    TOP "Escape goes back", SC_PACKS
    ORDER "Escape is no", "av"
    ON 0, 1, 8, 8
    CLICK 240, 217                  ; yes
    bl frame
    TOP "yes goes back too", SC_PACKS
    ORDER "yes", "cav"
    SHOT "agreed"
    ; ---- the search
    CLICK 320, 37
    TYPE 'O'
    TYPE 'd'
    TYPE 'D'
    SHOT "search"
    ON 0, 0, 8, 8                   ; e, by its description
    TOP "nobody knows whether it fits", SC_ASK
    CLICK 240, 217
    bl frame
    ORDER "what is found can be chosen", "ecav"
    CLICK 320, 37
    KEY 51
    KEY 51
    KEY 51
    bl frame
    ; ---- the folder
    CSTR x0, "build/t_packui/home/later/g Later"
    CSTR x1, "build/t_packui/home/few/resourcepacks/g Later"
    bl _rename
    bl both
    PUTI w0, total
    SECOND
    SECOND
    SECOND
    bl both
    GETI w9, total
    add w9, w9, #1
    cmp w0, w9
    cset x0, eq
    CHECK "a new pack comes by itself", x9
    ORDER "and the chosen ones stay", "ecav"
    bl frame
    bl frame
    SHOT "later"
    CLICK 250, 384                  ; open the folder
    ; ---- leaving
    CLICK 400, 384
    bl frame
    TOP "Done", SC_OPTIONS
    COUNT "the options are written", saves, 1
    COUNT "and the packs read", starts, 1
    OPEN
    KEY VK_ESC
    bl frame
    TOP "Escape", SC_OPTIONS
    COUNT "nothing was changed", starts, 1
    OPEN
    ON 1, 0, 8, 8
    ORDER "one less", "cav"
    mov w0, #SC_TITLE
    CKCALL _ui_only
    COUNT "thrown out: nothing is kept", starts, 1
    ORDER "thrown out", "ecav"
    OPEN
    ON 1, 0, 8, 8
    KEY VK_ESC
    COUNT "Escape keeps it", starts, 2
    COUNT "and writes it", saves, 2
    ; ---- what covers everything
    mov w0, #SC_OPTIONS
    CKCALL _ui_show
    bl frame
    mov w9, #1
    PUTI w9, state
    bl frame
    SHOT "cover0"
    CLICK 200, 329
    KEY VK_ESC
    TOP "no input now", SC_OPTIONS
    mov w9, #3
    PUTI w9, state
    mov w19, #0
3:  bl tenth
    add w19, w19, #1
    cmp w19, #10
    b.lo 3b
    SHOT "cover1"
    PUTI wzr, state
    bl tenth
    SHOT "cover2"
    bl tenth
    bl tenth
    bl tenth
    SHOT "cover3"
    KEY VK_ESC
    TOP "input again", SC_TITLE
    ; ---- many
    mov w9, #UF_WORLD
    UIW w9, UI_FLAGS
    HOME many
    OPEN
    mov w19, #0
31: bl frame
    add w19, w19, #1
    cmp w19, #30
    b.lo 31b
    SHOT "many"
    AT 200, 200
    WHEEL -3.0
    bl frame
    bl frame
    bl frame
    SHOT "wheel"
    AT 302, 60                      ; the handle
    mov w0, #1
    mov w1, #0
    bl hold
    AT 302, 200
    bl frame
    AT 302, 390
    bl frame
    mov w0, #0
    mov w1, #0
    bl hold
    mov w19, #0
32: bl frame
    add w19, w19, #1
    cmp w19, #10
    b.lo 32b
    SHOT "end"
    ON 0, 7, 8, 8
    bl frame
    SHOT "last"
    bl both
    cmp w0, #63                     ; with the game's three
    cset x0, eq
    CHECK "none is lost", xzr
    bl walk
    ; ---- texts of strangers
    KEY VK_ESC
    HOME wild
    OPEN
    bl frame
    bl frame
    bl frame
    SHOT "wild"
    AT 200, 200
    mov w19, #0
33: WHEEL -10.0
    bl frame
    bl frame
    cmp w19, #15
    b.ne 34f
    SHOT "wild2"
34: add w19, w19, #1
    cmp w19, #40
    b.lo 33b
    SHOT "wild3"
    bl walk
    mov w9, #854                    ; the smallest window
    PUTI w9, size_w
    mov w9, #480
    PUTI w9, size_h
    bl frame
    SHOT "small"
    bl walk
99: CSTR x0, "packui"
    bl _t_done
    LEAVE
; tenth(): a frame, a tenth of a second later (begin adds 0.3 of a second itself)
tenth:
    ENTER
    GETI x9, now
    MOV32 w10, 150000000
    sub x9, x9, x10
    PUTI x9, now
    bl frame
    LEAVE
; walk(): anything anywhere. No pack may be lost and none come twice
walk:
    ENTER
    bl both
    mov w19, w0
    mov w20, #4000
1:  GETI w0, size_w
    bl rnd
    PUTI w0, mouse_x
    GETI w0, size_h
    bl rnd
    PUTI w0, mouse_y
    mov w0, #12
    bl rnd
    cmp w0, #7
    b.lo 2f
    cmp w0, #9
    b.lo 3f
    b.eq 4f
    cmp w0, #10
    b.eq 5f
    KEY 2                           ; a letter
    mov w0, #26
    bl rnd
    add w0, w0, #'a'
    CKCALL _ui_char
    mov w0, #51
    mov w1, #0
    CKCALL _ui_key
    b 7f
2:  mov w0, #1
    mov w1, #0
    bl hold
    mov w0, #0
    mov w1, #0
    bl hold
    b 7f
3:  mov w0, #40
    bl rnd
    sub w0, w0, #20
    scvtf s0, w0
    CKCALL _ui_scroll
    b 7f
4:  mov w0, #1
    mov w1, #0
    bl hold
    b 7f
5:  mov w0, #0
    mov w1, #0
    bl hold
7:  bl _ui_top
    cmp w0, #SC_PACKS
    b.eq 8f
    cmp w0, #SC_ASK
    b.eq 8f
    CKCALL _ui_resource_packs
8:  tst w20, #7
    b.ne 9f
    bl frame
9:  subs w20, w20, #1
    b.ne 1b
    bl both
    cmp w0, w19
    cset x0, eq
    CHECK "as many packs as before", x19
    bl _ui_top
    cmp w0, #SC_ASK
    b.ne 10f
    KEY VK_ESC
10: LEAVE
