; The question whether a server's resource packs are wanted (screens.s): with a stand-in for srvpack.s that asks what this test
; wants. When it comes and goes, what is answered, and broken or huge texts of a server. Pictures build/t_packask/<w>_*.bmp.
;   TN=packask tools/t.sh screens gui text assets font json pack item menu recipe options nbt rng model gfx score netbuf ../test/stub_gui
.include "test.inc"
.include "parity.inc"
.include "ui.inc"
.include "score.inc"
.include "srvpack.inc"
.set CAP, 60000
.set GU_W, 32
.set GU_H, 36
.set VK_TAB, 48
.set VK_RETURN, 36
.set VK_ESC, 53
.set PLAIN_N, 29
.set STYLED_N, 81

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
.zerofill __DATA,__bss,q_no,4,2             ; the question of srvpack.s, 0 = none
.zerofill __DATA,__bss,q_req,4,2
.zerofill __DATA,__bss,q_len,8,3
.zerofill __DATA,__bss,q_text,8,3
.zerofill __DATA,__bss,answers,4,2
.zerofill __DATA,__bss,answered,4,2
.zerofill __DATA,__bss,fails,4,2
.zerofill __DATA,__bss,why,512,3
.zerofill __DATA,__bss,seed,8,3
.zerofill __DATA,__bss,big,1<<21,4
.section __DATA,__data
.globl _srp_can_ask
.p2align 2
_srp_can_ask: .long 0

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
    CSTR x2, "build/t_packask/%d_%s.bmp"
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

.section __TEXT,__const
plain:                                      ; "...", a string as net.s hands it over
    .byte 8, 0, 26
    .ascii "Please wear \"Our Colours\"!"
.if (. - plain) != PLAIN_N
    .error "PLAIN_N"
.endif
styled:                                     ; {text:"Gold ",color:"gold",bold:1b,extra:[{text:"and red",color:"red"}]}
    .byte 10
    .byte 8, 0, 4
    .ascii "text"
    .byte 0, 5
    .ascii "Gold "
    .byte 8, 0, 5
    .ascii "color"
    .byte 0, 4
    .ascii "gold"
    .byte 1, 0, 4
    .ascii "bold"
    .byte 1
    .byte 9, 0, 5
    .ascii "extra"
    .byte 10, 0, 0, 0, 1
    .byte 8, 0, 4
    .ascii "text"
    .byte 0, 7
    .ascii "and red"
    .byte 8, 0, 5
    .ascii "color"
    .byte 0, 3
    .ascii "red"
    .byte 0, 0
.if (. - styled) != STYLED_N
    .error "STYLED_N"
.endif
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
.macro CTRL k, mods=2
    mov w0, #\k
    mov w1, #\mods
    CKCALL _ui_key
.endm
.globl _save_dat_read, _save_dat_write, _vit_attr
_save_dat_read:                             ; score.s has them, this test never gets there
_save_dat_write:
_vit_attr:
    mov x0, #0
    ret
FN _srp_ask
    ENTER
    GETI w19, q_no
    cbz x0, 9f
    cbz w19, 9f
    GETI w9, q_req
    str w9, [x0, #SRQ_REQUIRED]
    GETI x9, q_len
    str x9, [x0, #SRQ_LEN]
    cmp x2, x9
    csel x2, x2, x9, lo
    mov x0, x1
    GETI x1, q_text
    cbz x2, 9f
    bl _memcpy
9:  mov w0, w19
    LEAVE
FN _srp_answer
    PUTI w0, answered
    GETI w9, answers
    add w9, w9, #1
    PUTI w9, answers
    PUTI wzr, q_no
    GETI w9, q_req
    eor w0, w0, #1
    and w0, w0, w9
    ret
FN _rm_fail
    GETI w9, fails
    add w9, w9, #1
    PUTI w9, fails
    mov x1, x0
    ADR x0, why
    mov x2, #512
    b _strlcpy
; ASK number, required, text or 0, length
.macro ASK no, req, text=0, len=0
    .ifc \text,0
    PUTI xzr, q_text
    .else
    ADR x9, \text
    PUTI x9, q_text
    .endif
    MOV64 x9, \len
    PUTI x9, q_len
    mov w9, #\req
    PUTI w9, q_req
    mov w9, #\no
    PUTI w9, q_no
.endm
; SEEN "what", screen, answers so far, last answer, fails so far
.macro SEEN name, top, n, last, f
    bl _ui_top
    mov w19, w0
    GETI w9, answers
    GETI w10, answered
    GETI w11, fails
    cmp w0, #\top
    ccmp w9, #\n, #0, eq
    ccmp w10, #\last, #0, eq
    ccmp w11, #\f, #0, eq
    cset x0, eq
    CHECK "\name", x19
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
    PUTI x9, now
    ADR x9, game
    UIW x9, UI_ACTION
    ADR x9, iv
    UIW x9, UI_INV
    ADR x9, vit
    UIW x9, UI_VIT
    mov w9, #UF_WORLD
    UIW w9, UI_FLAGS

    mov w9, #854
    PUTI w9, size_w
    mov w9, #480
    PUTI w9, size_h
    ADR x9, _srp_can_ask
    ldr w9, [x9]
    cmp w9, #1
    cset w0, eq
    CHECK "srvpack.s knows that somebody asks", x9
    PUTI wzr, pan_x
    PUTI wzr, pan_y
    ; ---- while connecting
    mov w0, #SC_TITLE
    CKCALL _ui_only
    mov x0, #0
    CKCALL _ui_connecting
    bl frame
    SEEN "no question", SC_CONNECT, 0, 0, 0
    SHOT "before"
    ASK 1, 0
    bl frame
    SEEN "it comes over the connecting screen", SC_PACKASK, 0, 0, 0
    SHOT "plain"
    bl frame
    CLICK 136, 145
    SEEN "yes", SC_CONNECT, 1, 1, 0
    SHOT "after"
    ASK 3, 0, plain, PLAIN_N
    bl frame
    SHOT "text"
    CLICK 290, 163
    SEEN "no", SC_CONNECT, 2, 0, 0
    DID "nobody stops connecting", UA_CANCEL, 0
    ; ---- it has to be
    ASK 5, 1, styled, STYLED_N
    bl frame
    SHOT "required"
    ASK 7, 1
    bl frame
    SEEN "another pack changes it", SC_PACKASK, 2, 0, 0
    SHOT "changed"
    KEY VK_ESC
    SEEN "Escape is no", SC_CONNECT, 3, 0, 1
    ADR x9, why
    ldrb w9, [x9]
    cmp w9, #0
    cset w0, ne
    CHECK "and the player hears why he goes", x9
    ASK 9, 1
    bl frame
    KEY VK_TAB
    KEY VK_RETURN
    SEEN "Tab and Return press the first", SC_CONNECT, 4, 1, 1
    ASK 11, 0
    bl frame
    KEY VK_TAB
    KEY VK_TAB
    KEY VK_RETURN
    SEEN "twice the second", SC_CONNECT, 5, 0, 1
    ; ---- it goes by itself
    ASK 13, 0
    bl frame
    PUTI wzr, q_no
    bl frame
    SEEN "without a question it goes and answers nothing", SC_CONNECT, 5, 0, 1
    ASK 15, 1
    bl frame
    mov w0, #0
    CKCALL _ui_only
    SEEN "what closes all screens answers nothing", 0, 5, 0, 1
    bl frame
    SEEN "it comes back", SC_PACKASK, 5, 0, 1
    ; ---- in a world, over another screen
    PUTI wzr, q_no
    bl frame
    mov w9, #UF_WORLD|UF_SERVER
    UIW w9, UI_FLAGS
    mov w0, #SC_PAUSE
    CKCALL _ui_only
    ASK 17, 0, plain, PLAIN_N
    bl frame
    SHOT "world"
    KEY VK_ESC
    SEEN "back to what was open", SC_PAUSE, 6, 0, 1
    mov w0, #0
    CKCALL _ui_only
    ASK 19, 0
    bl frame
    SEEN "and in the middle of the game", SC_PACKASK, 6, 0, 1
    WIPE
    CLICK 136, 145
    SEEN "yes to that", 0, 7, 1, 1
    DID "the game goes on", UA_RESUME, 1
    ; ---- what a server may send
    ADR x0, big                     ; one string of 60000 letters
    mov w9, #8
    strb w9, [x0]
    mov w9, #0x60ea
    strh w9, [x0, #1]
    add x0, x0, #3
    mov w1, #'W'
    MOV64 x2, 60000
    bl _memset
    ASK 21, 1, big, 60003
    bl frame
    SHOT "long"
    ASK 23, 0, big, 1<<21
    bl frame
    SHOT "toolong"
    mov x9, #99
    PUTI x9, seed
    MOV32 w22, 1500                 ; garbage, and good ones with a byte changed or cut off
1:  bl rnd
    and w23, w0, #1
    mov w24, #STYLED_N
    ADR x0, big
    ADR x1, styled
    mov x2, x24
    bl _memcpy
    mov w25, #3
    cbz w23, 2f
    mov w25, #60
2:  bl rnd
    udiv w9, w0, w24
    msub w26, w9, w24, w0
    bl rnd
    ADR x9, big
    strb w0, [x9, w26, uxtw]
    subs w25, w25, #1
    b.ne 2b
    bl rnd
    udiv w9, w0, w24
    msub w9, w9, w24, w0
    add w9, w9, #1
    ASK 0, 0, big, 0
    bl rnd
    udiv w9, w0, w24
    msub w9, w9, w24, w0
    add w9, w9, #1
    PUTI x9, q_len
    add w9, w22, w22
    add w9, w9, #1001
    PUTI w9, q_no
    bl frame
    subs w22, w22, #1
    b.ne 1b
    SEEN "1500 broken texts", SC_PACKASK, 7, 1, 1
99: CSTR x0, "packask"
    bl _t_done
    LEAVE
; rnd() -> w0
rnd:
    GETI x9, seed
    MOV64 x10, 0x5851f42d4c957f2d
    mul x9, x9, x10
    add x9, x9, #1
    PUTI x9, seed
    lsr x0, x9, #40
    ret
