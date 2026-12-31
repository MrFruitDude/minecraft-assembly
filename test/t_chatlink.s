; Test of chatlink.s with play.s, complink.s, score.s and the chat of screens.s: the messages of test/chatlink_ref.py come in as packets, the
; mouse visits every pixel of them, and what was found there goes into build/t_chatlink/hits.bin for that script to compare. Then clicks: what
; they ask, send, copy and open. Nothing is opened: _chl_opener takes it.
;   uv run --no-project --with pillow python3 test/chatlink_ref.py make
;   TN=chatlink tools/t.sh chatlink complink score book screens gui text assets font json pack item menu recipe options nbt rng model gfx play netbuf entity chunkwire jmath entname ../test/stub_piston ../test/stub_gui ../test/stub_level
;   uv run --no-project --with pillow python3 test/chatlink_ref.py
; needs the player's install and build/pack/26.4.1.pack (SKIP without).
.include "test.inc"
.include "parity.inc"
.include "ui.inc"
.include "../../test/stub_net.s"
.set CAP, 60000
.set PCB_CHAT, 56
.zerofill __DATA,__bss,verts,CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,vit,VT_SIZE,4
.zerofill __DATA,__bss,path,256,4
.zerofill __DATA,__bss,now,8,3
.zerofill __DATA,__bss,mouse,8,3
.zerofill __DATA,__bss,len,8,3
.zerofill __DATA,__bss,pcb,1024,4
.zerofill __DATA,__bss,file,8,3
.zerofill __DATA,__bss,real,8,3             ; chatlink.s's function, behind spy
.zerofill __DATA,__bss,hit,8,3              ; what it found last
.zerofill __DATA,__bss,whole,8,3            ; and in which message
.zerofill __DATA,__bss,at,8,3               ; next packet, end
.zerofill __DATA,__bss,end,8,3
.zerofill __DATA,__bss,last,8,3             ; the last action, and how many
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
; spy(w0 LQ_*, ...): in front of chatlink.s
spy:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x2, [sp, #16]
    GETX x9, real
    blr x9
    ldp x9, x10, [sp, #16]
    cmp w9, #LQ_HIT
    b.ne 1f
    PUTX x0, hit
    PUTX x10, whole
1:  ldp x29, x30, [sp], #32
    ret
; on_chat(ctx, w1 kind, text, len, uuid), as remote.s does it
on_chat:
    mov x0, x2
    cmp w1, #1
    cset w2, ne
    mov x1, x0
    mov w0, #LQ_SAY
    adrp x3, _play_parts@GOTPAGE
    ldr x3, [x3, _play_parts@GOTPAGEOFF]
    b spy
action: ; (w0 UA_*, x1)
    ADR x9, last
    ldr w10, [x9, #4]
    add w10, w10, #1
    stp w0, w10, [x9]
    cmp w0, #UA_CHAT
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
    PUTX xzr, hit
    PUTX xzr, whole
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
    CSTR x2, "build/t_chatlink/%s.bmp"
    bl _snprintf
    ADR x0, path
    bl _gfx_capture
    LEAVE
; {text: "insert this one", insertion: "<section sign>a <the name>"} and one with an empty insertion, as in a packet
.section __TEXT,__const
.p2align 2
ins_tag:
    .byte 10, 8, 0, 4
    .ascii "text"
    .byte 0, 15
    .ascii "insert this one"
    .byte 8, 0, 9
    .ascii "insertion"
    .byte 0, 13
    .ascii "\302\247a the name\n"
    .byte 0
.set INS_LEN, . - ins_tag
ins_none:
    .byte 10, 8, 0, 4
    .ascii "text"
    .byte 0, 15
    .ascii "insert this one"
    .byte 8, 0, 9
    .ascii "insertion"
    .byte 0, 0, 0
.set NONE_LEN, . - ins_none
.text
.p2align 2
; field(cstr) -> w0 1 when that is in the chat's field
field:
    ENTER
    mov x19, x0
    CKCALL _ui_chat_field
    ldr x0, [x0]                    ; TE_BUF
    mov x1, x19
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    LEAVE
; say(x0 tag, w1 length): that component alone in the chat
say:
    ENTER 48
    stp x0, x1, [sp, #8]
    mov w9, #1
    str w9, [sp]                    ; PP_N, then a PE
    mov w9, #15
    stp wzr, w9, [sp, #20]
    CKCALL _ui_chat_clear
    mov w0, #LQ_SAY
    CSTR x1, "insert this one"
    mov w2, #1
    mov x3, sp
    bl spy
    LEAVE
insertion:
    ENTER
    ADR x0, ins_tag
    mov w1, #INS_LEN
    bl say
    CSTR x0, "ab"
    CKCALL _ui_chat_open
    mov w0, #123                    ; left: between a and b
    mov w1, #0
    CKCALL _ui_key
    mov w0, #20
    mov w1, #195
    mov w2, #0
    bl press
    CSTR x0, "ab"
    bl field
    CHECK "a click without Shift inserts nothing", #0
    mov w0, #20
    mov w1, #195
    mov w2, #1
    bl press
    CSTR x0, "aa the nameb"
    bl field
    CHECK "Shift and a click insert at the cursor, without codes", #0
    TOP "and the chat stays", SC_CHAT
    ADR x0, ins_none
    mov w1, #NONE_LEN
    bl say
    mov w0, #20
    mov w1, #195
    mov w2, #1
    bl press
    CSTR x0, "aa the nameb"
    bl field
    CHECK "an empty one changes nothing", #0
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
; next() -> w0 its kind, or -1: the next packet of the file goes in
next:
    ENTER
    GETX x19, at
    GETX x9, end
    cmp x19, x9
    b.hs 9f
    ldp w20, w0, [x19]
    ldr w2, [x19, #8]
    add x1, x19, #12
    add x9, x1, x2
    PUTX x9, at
    mov w21, w0
    CKCALL _play_packet
    cmp w0, #0
    cset x0, eq
    CHECK "a packet", x21
    mov w0, w20
    LEAVE
9:  mov w0, #-1
    LEAVE
word: ; (cstr or 0): into the file
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    CSTR x9, ""
    cmp x0, #0
    csel x0, x9, x0, eq
    str x0, [sp, #16]
    bl _strlen
    add x1, x0, #1
    ldr x0, [sp, #16]
    mov x2, #1
    GETX x3, file
    bl _fwrite
    ldp x29, x30, [sp], #32
    ret
; record(w0 kind, w1 message, w2 row, w3 x, x4 LK* or the text)
record:
    ENTER 32
    stp w0, w1, [sp]
    stp w2, w3, [sp, #8]
    str xzr, [sp, #16]
    mov x19, x4
    mov w20, w0
    cbnz w0, 1f
    cbz x19, 1f
    ldp w9, w10, [x19]
    stp w9, w10, [sp, #16]
1:  mov x0, sp
    mov x1, #24
    mov x2, #1
    GETX x3, file
    bl _fwrite
    mov x0, x19
    mov x21, #0
    cbnz w20, 2f
    cbz x19, 2f
    ldr x0, [x19, #LK_HTEXT]
    ldr x21, [x19, #LK_CTEXT]
2:  bl word
    mov x0, x21
    bl word
    LEAVE

; sweep(w0 number of the message): the mouse on every pixel of its lines
sweep:
    ENTER
    mov w19, w0
    mov w20, #0                     ; row from the bottom
    mov w24, #0                     ; 1 = the text is in the file
1:  mov w21, #0
    mov w22, #0                     ; the last thing found: its place in the message part, as a sum
2:  mov w0, w21
    add w9, w20, w20, lsl #3
    mov w1, #195
    sub w1, w1, w9
    bl point
    bl draw
    GETX x23, hit
    GETX x9, whole
    cbz x9, 3f
    cbnz w24, 3f
    mov w24, #1
    mov w0, #1
    mov w1, w19
    mov w2, w20
    mov w3, w21
    mov x4, x9
    bl record
3:  cbnz x23, 4f
    cbz w22, 5f
    b 41f
4:  ldp w9, w10, [x23]              ; the same as a pixel before?
    ldr x0, [x23, #LK_HTEXT]
    ldr x1, [x23, #LK_CTEXT]
    mov w11, #7
    madd w9, w9, w11, w10
    add w9, w9, #1
    bl sum
    mov x0, x1
    bl sum
    mov w10, w9
    cmp w10, w22
    b.eq 5f
    mov w22, w10
    b 42f
41: mov w22, #0
42: mov w0, #0
    mov w1, w19
    mov w2, w20
    mov w3, w21
    mov x4, x23
    bl record
5:  add w21, w21, #1
    cmp w21, #332
    b.lo 2b
    add w20, w20, #1
    cmp w20, #8
    b.lo 1b
    LEAVE
sum: ; (w9 so far, x0 cstr or 0) -> w9. Leaf
    cbz x0, 2f
1:  ldrb w12, [x0], #1
    cbz w12, 2f
    mov w13, #31
    madd w9, w9, w13, w12
    b 1b
2:  ret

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
    ADR x0, pcb
    ADR x9, on_chat
    str x9, [x0, #PCB_CHAT]
    bl _play_init
    CKCALL _chl_init
    adrp x9, _ui_link@GOTPAGE
    ldr x9, [x9, _ui_link@GOTPAGEOFF]
    ldr x10, [x9]
    PUTX x10, real
    ADR x10, spy
    str x10, [x9]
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
    mov w0, #0
    CSTR x1, "chat.type.text"
    mov w2, #0x38
    CKCALL _play_chat_type
    mov w0, #1
    CSTR x1, "commands.message.display.incoming"
    mov w2, #0x38
    CKCALL _play_chat_type
    mov w0, #2
    CSTR x1, "chat.type.team.text"
    mov w2, #0xe1
    CKCALL _play_chat_type
    bl _play_reset
    CSTR x0, "build/t_chatlink/packets.bin"
    ADR x1, len
    bl _rt_read_file
    cmp x0, #0
    cset x19, ne
    PUTX x0, at
    GETX x9, len
    add x9, x9, x0
    PUTX x9, end
    mov x0, x19
    CHECK "packets", #0
    CSTR x0, "build/t_chatlink/hits.bin"
    CSTR x1, "w"
    bl _fopen
    PUTX x0, file
    CSTR x0, ""
    CKCALL _ui_chat_open
    mov w19, #0
3:  bl next
    cmp w0, #2
    b.eq 4f
    cbz w0, 3b
    mov w0, w19
    bl sweep
    cmp w19, #20
    b.ne 31f
    mov w0, #30
    mov w1, #195
    bl point
    CSTR x0, "messages"
    bl shot
31: CKCALL _ui_chat_clear
    add w19, w19, #1
    ; the next one alone in the chat, so that its last line is the lowest
    b 3b
4:  GETX x0, file
    bl _fclose

    ; a link: asked about, copied, opened
    mov w0, #20
    mov w1, #195
    mov w2, #1
    bl press
    TOP "with Shift nothing", SC_CHAT
    CSTR x0, "typed"
    CKCALL _ui_chat_open
    mov w0, #20
    mov w1, #195
    mov w2, #0
    bl press
    TOP "a link asks", SC_ASK
    CSTR x0, "ask_link"
    bl shot
    LABEL "the button that opens", 0, "gui.yes"
    LABEL "the button that copies", 1, "chat.copy"
    LABEL "the button that does nothing", 2, "gui.no"
    ; three buttons of 100, 4 apart, in the middle of 427: 59, 163, 267. Text: one line, the warning one: 61+18
    mov w0, #270
    bl button
    TOP "no: back to the chat", SC_CHAT
    CKCALL _ui_chat_field
    ldr x0, [x0]
    CSTR x1, "typed"
    bl _strcmp
    IS "what was typed is still there", w0, #0
    mov w0, #20
    mov w1, #195
    mov w2, #0
    bl press
    mov w0, #170
    bl button
    TOP "copy: back to the chat", SC_CHAT
    TEXT "copied", _stub_clip, "https://example.com/a?b=c"
    ADR x9, opened
    ldrb w9, [x9]
    IS "nothing opened so far", w9, #0
    mov w0, #20
    mov w1, #195
    mov w2, #0
    bl press
    mov w0, #60
    bl button
    TOP "yes: back to the chat", SC_CHAT
    TEXT "opened", opened, "https://example.com/a?b=c"
    ADR x9, opened
    strb wzr, [x9]
    mov w0, #20
    mov w1, #195
    mov w2, #0
    bl press
    CKCALL _ui_back
    ADR x9, opened
    ldrb w9, [x9]
    IS "Escape opens nothing", w9, #0
    ; the option Web Links off
    mov x2, #0
    bl links
    mov w0, #20
    mov w1, #195
    mov w2, #0
    bl press
    TOP "links are off", SC_CHAT
    mov x2, #1
    bl links

    ; a command
    bl next
    mov w0, #20
    mov w1, #195
    mov w2, #0
    bl press
    TOP "a command asks", SC_ASK
    CSTR x0, "ask_command"
    bl shot
    LABEL "the button that runs it", 0, "multiplayer.confirm_command.run_command"
    LABEL "the button that does not", 1, "gui.cancel"
    ADR x9, last
    str wzr, [x9]
    mov w0, #70                     ; 61 and 215, 150 wide
    bl button
    TOP "sent: back to the chat", SC_CHAT
    TEXT "the command with one slash", said, "/say hi there"
    ; into the field
    bl next
    mov w0, #20
    mov w1, #195
    mov w2, #0
    bl press
    TOP "suggested without a question", SC_CHAT
    CKCALL _ui_chat_field
    ldr x0, [x0]
    CSTR x1, "/tp 1 2"
    bl _strcmp
    IS "in place of what was there", w0, #0
    ; to the clipboard
    bl next
    mov w0, #20
    mov w1, #195
    mov w2, #0
    bl press
    TEXT "copied text", _stub_clip, "copied text"
    ; what cannot be shown as it is: line breaks, codes, the other direction, too long
    mov w19, #4
5:  bl next
    mov w0, #20
    mov w1, #195
    mov w2, #0
    bl press
    CKCALL _ui_top
    cmp w0, #SC_CHAT
    cset x0, eq
    CHECK "not asked about", x19
    add w19, w19, #1
    cmp w19, #8
    b.lo 5b
    ; a long one that fits
    bl next
    mov w0, #20
    mov w1, #195
    mov w2, #0
    bl press
    TOP "a long link asks", SC_ASK
    CSTR x0, "ask_long"
    bl shot
    CKCALL _ui_back
    bl next
    mov w0, #20
    mov w1, #195
    mov w2, #0
    bl press
    TOP "a file is no link", SC_CHAT
    bl next
    mov w0, #20
    mov w1, #195
    bl point
    CSTR x0, "tooltip"
    bl shot
    bl insertion
    ; more than the chat keeps: the last message still has its own link
    mov w19, #0
6:  bl next
    cmn w0, #1
    b.eq 7f
    add w19, w19, #1
    b 6b
7:  IS "all came", w19, #250
    mov w0, #20
    mov w1, #195
    mov w2, #0
    bl press
    TEXT "the last one", _stub_clip, "249"
    mov w0, #20
    mov w1, #186
    mov w2, #0
    bl press
    TEXT "the one above", _stub_clip, "248"
    ; scrolled up by one page less one line
    mov w0, #116                    ; page up
    mov w1, #0
    CKCALL _ui_key
    mov w0, #20
    mov w1, #195
    mov w2, #0
    bl press
    TEXT "scrolled", _stub_clip, "230"
    CKCALL _ui_chat_clear
99: CSTR x0, "chatlink"
    bl _t_done
    LEAVE
; links(x2 1 or 0): the option chatLinks
links:
    ENTER
    mov x19, x2
    CSTR x0, "chatLinks"
    bl _opt_find
    mov w1, w0
    adrp x9, _ui@GOTPAGE
    ldr x9, [x9, _ui@GOTPAGEOFF]
    ldr x0, [x9, #UI_OPT]
    mov x2, x19
    bl _opt_set_i
    LEAVE
; button(w0 x): the row of buttons of a question is found by going down
button:
    ENTER
    mov w19, w0
    mov w20, #239
1:  CKCALL _ui_top
    cmp w0, #SC_ASK
    b.ne 2f
    mov w0, w19
    mov w1, w20
    mov w2, #0
    bl press
    subs w20, w20, #8
    b.gt 1b
2:  LEAVE
