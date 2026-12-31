; Test of suggest.s with the chat screen, the real command tree and the real pack: what is typed, what the
; list, the hints, the colors and the text then are, and pictures in build/t_gui/.
; Expected values: horizon-client-render/src/chat_tests.rs (Tab opens the list and does not take, Tab takes,
; again takes the next, with shift the one before; a list of the root commands comes by itself; plain chat
; only on Tab) and chat.rs, horizon-command/src/lib.rs as read.
;   sh build/t_suggest/go.sh, or: TN=suggest tools/t.sh suggest screens gui text assets font json pack item \
;   menu recipe options nbt rng model gfx jmath command ../test/stub_gui
.include "test.inc"
.include "parity.inc"
.include "command.inc"
.set CAP, 60000
.set UI_ACTION, 0
.set UI_OPT, 8
.set UI_INV, 24
.set UI_VIT, 32
.set UI_FLAGS, 64
.set UI_MAXHP, 72
.set UI_NAME, 104
.set VK_TAB, 48
.set VK_ESC, 53
.set VK_UP, 126
.set VK_DOWN, 125
.set TE_CUR, 16
.set AQUA, 0xffffff55
.set YELLOW, 0xff55ffff
.set RED, 0xff5555ff
.set GRAY, 0xffaaaaaa
.zerofill __DATA,__bss,verts,CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,vit,VT_SIZE,4
.zerofill __DATA,__bss,path,256,4
.zerofill __DATA,__bss,mx,4,2
.zerofill __DATA,__bss,my,4,2
.zerofill __DATA,__bss,now,8,3
.zerofill __DATA,__bss,cx,8,3
.globl _save_ws
.zerofill __DATA,__common,_save_ws,256,4
.set W, 854
.set H, 480

.macro UIW r, off
    adrp x17, _ui@GOTPAGE
    ldr x17, [x17, _ui@GOTPAGEOFF]
    str \r, [x17, #\off]
.endm
.macro TYPE text                        ; a new chat with this typed into it
    CSTR x0, "\text"
    bl type
.endm
.macro IS text, name                    ; the chat's text
    CSTR x0, "\text"
    CSTR x1, "\name"
    bl is
.endm
.macro LIST n, cur, name                ; n -1: any but 0
    mov w0, #\n
    mov w1, #\cur
    CSTR x2, "\name"
    bl list
.endm
.macro ROW i, text
    mov w0, #\i
    CSTR x1, "\text"
    bl row
.endm
.macro HINT i, text, color
    mov w0, #\i
    CSTR x1, "\text"
    MOV32 w2, \color
    bl hint
.endm
.macro NOHINT name
    mov w0, #0
    CKCALL _sugg_hint
    cmp x0, #0
    cset x0, eq
    CHECK "\name", xzr
.endm
.macro COUNT n
    mov w0, #\n
    bl count
.endm
.macro BAD i, key, here
    mov w0, #\i
    CSTR x1, "\key"
    CSTR x2, "\here"
    bl bad
.endm
.macro AT text
    CSTR x0, "\text"
    bl at
.endm
.macro KEY k, mods=0
    mov w0, #\k
    mov w1, #\mods
    CKCALL _ui_key
.endm
.macro RUN i, end, color
    mov w0, #\i
    MOV32 w1, \end
    MOV32 w2, \color
    bl run
.endm
.macro SHOT name
    CSTR x0, "\name"
    bl shot
.endm

.text
; what gamecmd.s does, with a parser of the test's own
FN _gc_suggest
    mov x1, x0
    adrp x9, cx@PAGE
    ldr x0, [x9, cx@PAGEOFF]
    ADR x9, _save_ws
    ldr w9, [x9, #WS_COMMANDS]
    lsl w2, w9, #1
    mov x3, #0
    b _cmd_suggest
FN _gc_suggestion
    mov w1, w0
    adrp x9, cx@PAGE
    ldr x0, [x9, cx@PAGEOFF]
    b _cmd_sugg
FN _gc_suggest_start
    adrp x9, cx@PAGE
    ldr x0, [x9, cx@PAGEOFF]
    b _cmd_sugg_start

game:
    mov x0, #0
    ret
begin:
    ENTER
    ADR x9, now
    ldr x7, [x9]
    MOV32 w10, 50000000
    add x7, x7, x10
    str x7, [x9]
    ADR x0, verts
    mov w1, #CAP
    mov w2, #W
    mov w3, #H
    mov w4, #2
    ADR x9, mx
    ldr w5, [x9]
    ADR x9, my
    ldr w6, [x9]
    CKCALL _gui_begin
    LEAVE
draw:
    ENTER
    bl begin
    CKCALL _ui_draw
    CKCALL _gui_end
    ADR x9, fpar
    str w0, [x9, #FP_HUDQUADS]
    CKCALL _gui_upload
    LEAVE
shot:
    ENTER 32
    mov x19, x0
    bl draw
    ADR x20, fpar
    ADR x9, verts
    str x9, [x20, #FP_HUD]
    mov x0, x20
    bl _gfx_frame
    str x19, [sp]
    ADR x0, path
    mov x1, #256
    CSTR x2, "build/t_gui/sugg_%s.bmp"
    bl _snprintf
    ADR x0, path
    bl _gfx_capture
    LEAVE
; point(w0 x, w1 y) in GUI pixels
point:
    ENTER
    lsl w0, w0, #1
    lsl w1, w1, #1
    ADR x9, mx
    str w0, [x9]
    ADR x9, my
    str w1, [x9]
    bl draw
    LEAVE
; press(): the left button down and up
press:
    ENTER
    mov w20, #1
1:  mov w0, #0
    mov w1, w20
    mov w2, #0
    ADR x9, mx
    ldr w3, [x9]
    ADR x9, my
    ldr w4, [x9]
    CKCALL _ui_mouse
    subs w20, w20, #1
    b.eq 1b
    LEAVE
type:
    ENTER
    mov x19, x0
    mov w0, #0
    CKCALL _ui_only
    CSTR x0, ""
    CKCALL _ui_chat_open
    mov x0, x19
    bl keys
    LEAVE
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
is:
    ENTER
    mov x19, x0
    mov x20, x1
    bl _ui_chat_field
    ldr x21, [x0]
    mov x0, x21
    mov x1, x19
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    mov x1, x20
    mov x2, x21
    mov x22, x0
    bl _t_check
    cbnz x22, 9f
    mov x0, x21
    bl _rt_log
9:  LEAVE
list:
    ENTER
    mov w19, w0
    mov w20, w1
    mov x21, x2
    CKCALL _sugg_shown
    cmn w19, #1
    b.ne 1f
    cmp w0, #0
    csel w19, w0, w19, ne
1:  mov w22, w0
    cmp w0, w19
    cset x9, eq
    cbz w19, 2f
    cmp w1, w20
    csel x9, x9, xzr, eq
2:  mov x0, x9
    mov x1, x21
    mov x2, x22
    bl _t_check
    LEAVE
row:
    ENTER
    mov w19, w0
    mov x20, x1
    bl _sugg_text
    mov x21, x0
    mov x1, x20
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    mov x22, x0
    mov x1, x20
    mov x2, x19
    bl _t_check
    cbnz x22, 9f
    mov x0, x21
    bl _rt_log
9:  LEAVE
hint:
    ENTER
    mov x19, x1
    mov w20, w2
    CKCALL _sugg_hint
    mov x21, x0
    mov w22, w1
    cbz x0, 1f
    mov x1, x19
    bl _strcmp
    cmp w0, #0
    ccmp w22, w20, #0, eq
    cset x0, eq
1:  mov x23, x0
    mov x1, x19
    mov x2, x22
    bl _t_check
    cbnz x23, 9f
    cbz x21, 9f
    mov x0, x21
    bl _rt_log
9:  LEAVE
run:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    bl _sugg_runs
    mov w22, #0
    cmp w19, w1
    b.hs 1f
    add x9, x0, w19, uxtw #3
    ldp w9, w10, [x9]
    mov w22, w9
    cmp w9, w20
    ccmp w10, w21, #0, eq
    cset x0, eq
    b 2f
1:  mov x0, #0
2:  CHECK "color run", x22
    LEAVE

.globl _main
.p2align 2
_main:
    ENTER 32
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
    CSTR x0, "SKIP: no data pack"
    bl _rt_log
    b 99f
2:  bl _recipe_init
    bl _model_init
    CKCALL _gui_open
    CKCALL _text_open
    CKCALL _ui_open
    mov x0, #0
    mov w1, #W
    mov w2, #H
    bl _gfx_init
    ADR x19, fpar
    MOV32 w9, 0x3f800000
    str w9, [x19, #FP_DAY]
    MOV32 w9, 0x3e99999a
    stp w9, w9, [x19, #FP_FOG]
    str w9, [x19, #FP_FOG+8]
    stp w9, w9, [x19, #FP_SKYTOP]
    str w9, [x19, #FP_SKYTOP+8]
    MOV64 x9, 100000000000
    ADR x10, now
    str x9, [x10]
    ADR x9, game
    UIW x9, UI_ACTION
    ADR x9, iv
    UIW x9, UI_INV
    ADR x9, vit
    UIW x9, UI_VIT
    MOV32 w10, 0x41a00000
    str w10, [x9, #VT_HEALTH]
    UIW w10, UI_MAXHP
    CSTR x9, "Steve"
    UIW x9, UI_NAME
    mov w0, #W
    mov w1, #H
    bl _gfx_resize
    CKCALL _cmd_init
    CKCALL _cmd_new
    adrp x9, cx@PAGE
    str x0, [x9, cx@PAGEOFF]
    bl begin
    TYPE "/gam"                         ; nothing breaks without suggest.s
    IS "/gam", "typing without it"
    bl _ui_chat_field
    CKCALL _sugg_init
    ADR x9, _save_ws
    mov w10, #1
    str w10, [x9, #WS_COMMANDS]
    bl typed
    bl moved
    bl colored
    bl hints
    bl chat
    bl off
    bl pics
    bl noise
99: CSTR x0, "suggest"
    bl _t_done
    LEAVE

; the list and the keys
typed:
    ENTER 16
    TYPE "/"
    LIST -1, 0, "the commands by themselves"
    CKCALL _sugg_shown
    str x0, [sp]
    CSTR x0, "commands: %ld\n"
    bl _printf
    TYPE "/gam"
    LIST 2, 0, "two begin so"
    ROW 0, "gamemode"
    ROW 1, "gamerule"
    KEY VK_TAB
    IS "/gamemode", "tab takes the first"
    LIST 2, 0, "the list stays"
    KEY VK_TAB
    IS "/gamerule", "tab again the next"
    KEY VK_TAB
    IS "/gamemode", "and round"
    KEY VK_TAB, 1
    IS "/gamerule", "shift the one before"
    KEY VK_UP
    LIST 2, 0, "up"
    IS "/gamerule", "arrows do not take"
    KEY VK_TAB
    IS "/gamemode", "tab after an arrow takes that one"
    bl _ui_chat_field
    ldp w9, w10, [x0, #TE_CUR]
    cmp w9, #9
    ccmp w10, #9, #0, eq
    cset x0, eq
    CHECK "caret behind it", x9
    KEY VK_ESC
    LIST 0, 0, "escape hides the list"
    CKCALL _ui_top
    cmp w0, #0
    cset x0, ne
    CHECK "and leaves the chat open", xzr
    KEY VK_ESC
    CKCALL _ui_top
    cmp w0, #0
    cset x0, eq
    CHECK "escape again closes it", x0
    TYPE "/gamemode "
    LIST 4, 0, "the game modes"
    ROW 0, "adventure"
    ROW 1, "creative"
    ROW 2, "spectator"
    ROW 3, "survival"
    KEY VK_DOWN
    KEY VK_DOWN
    KEY VK_DOWN
    LIST 4, 3, "down"
    KEY VK_DOWN
    LIST 4, 0, "down goes round"
    KEY VK_UP
    KEY VK_TAB
    IS "/gamemode survival", "an argument"
    TYPE "/give @s ston"
    CKCALL _sugg_shown
    cmp w0, #10
    cset x0, hi
    CHECK "items", x0
    ROW 0, "minecraft:stone"
    LEAVE

; the mouse, and a list longer than its window
moved:
    ENTER
    TYPE "/give @s "
    LIST -1, 0, "all items"
    CKCALL _sugg_shown
    mov w24, w0
    KEY VK_UP                           ; the last: the window goes along
    CKCALL _sugg_shown
    sub w9, w24, #1
    sub w10, w24, #10
    cmp w1, w9
    ccmp w2, w10, #0, eq
    cset x0, eq
    CHECK "last in view", x2
    KEY VK_DOWN
    CKCALL _sugg_shown
    orr w9, w1, w2
    cmp w9, #0
    cset x0, eq
    CHECK "first in view", x2
    mov w25, #10
1:  KEY VK_DOWN
    subs w25, w25, #1
    b.ne 1b
    CKCALL _sugg_shown
    cmp w1, #10
    ccmp w2, #1, #0, eq
    cset x0, eq
    CHECK "one line further", x2
    CKCALL _sugg_rect
    mov w20, w0
    mov w21, w1
    cmp w3, #120
    cset x0, eq
    CHECK "ten lines", x3
    add w9, w21, #120
    cmp w9, #H/2-15
    cset x0, eq
    CHECK "above the text", x9
    add w0, w20, #4
    add w1, w21, #12*3+5
    bl point                            ; the fourth line in view
    CKCALL _sugg_shown
    cmp w1, #4
    cset x0, eq
    CHECK "the mouse chooses", x1
    fmov s0, #-1.0
    CKCALL _ui_scroll
    CKCALL _sugg_shown
    cmp w2, #2
    cset x0, eq
    CHECK "wheel down", x2
    fmov s0, #1.0
    CKCALL _ui_scroll
    fmov s0, #1.0
    CKCALL _ui_scroll
    fmov s0, #1.0
    CKCALL _ui_scroll
    CKCALL _sugg_shown
    cmp w2, #0
    cset x0, eq
    CHECK "wheel up to the top", x2
    TYPE "/gamemode "
    CKCALL _sugg_rect
    add w20, w0, #4
    add w21, w1, #12*2+5
    mov w0, #1
    mov w1, #1
    bl point
    mov w0, w20
    mov w1, w21
    bl point
    LIST 4, 2, "the third"
    bl press
    IS "/gamemode spectator", "a click takes it"
    LEAVE

; chat.rs format: aqua, yellow, ... for the arguments, red from where it is not understood
colored:
    ENTER
    TYPE "/gamemode creative Player"
    RUN 0, 10, GRAY
    RUN 1, 18, AQUA
    RUN 2, 19, GRAY
    RUN 3, 25, YELLOW
    RUN 4, 25, GRAY
    TYPE "/coords"
    RUN 0, 1, GRAY
    RUN 1, 0x7fffffff, RED
    TYPE "/execute as @s run gamemode creative" ; only the last command's
    RUN 0, 28, GRAY
    RUN 1, 36, AQUA
    LEAVE

hints:
    ENTER
    TYPE "/gamemode creative"
    HINT 0, "<gamemode> [<target>]", GRAY
    TYPE "/gamemode creative "
    LIST -1, 0, "selectors"
    TYPE "/time set 5"
    LIST -1, 0, "time units"
    TYPE "/coords"
    COUNT 1
    BAD 0, "command.unknown.command", " /<"
    AT "/"
    TYPE "/gamemode what"
    COUNT 1
    BAD 0, "argument.gamemode.invalid", "...emode what<"
    AT "/gamemode "
    TYPE "/gamemode creative @s more"
    COUNT 1
    BAD 0, "command.unknown.argument", "...eative @s <"
    AT "/gamemode creative @s "
    TYPE "/kill @e[foo=1]"
    COUNT 1
    BAD 0, "argument.entity.options.unknown", "/kill @e[<"
    AT "/kill "
    ; one line for each argument that could stand there (update_usage_info), in the tree's order
    TYPE "/tp @e[foo=1]"
    COUNT 3
    BAD 0, "parsing.double.expected", "/tp <"
    BAD 1, "argument.entity.options.unknown", "/tp @e[<"
    BAD 2, "argument.entity.options.unknown", "/tp @e[<"
    AT "/tp "
    TYPE "/tp 1 2 3"
    COUNT 3
    HINT 0, "<location>", GRAY
    HINT 1, "<destination>", GRAY
    HINT 2, "<targets> (<location>|<destination>)", GRAY
    AT "/tp "
    TYPE "/give @s stone "
    COUNT 1
    HINT 0, "[<count>]", GRAY
    AT "/give @s stone "
    TYPE "/say "
    HINT 0, "<message>", GRAY
    LEAVE
count:
    ENTER
    mov w19, w0
    CKCALL _sugg_place
    cmp w2, w19
    cset x0, eq
    CHECK "how many hints", x2
    LEAVE
; bad(w0 line, x1 key of the message, x2 the typed text before the arrow and its first character): white
bad:
    ENTER
    mov x19, x1
    mov x20, x2
    CKCALL _sugg_hint
    mov x21, x0
    mov w22, w1
    mov w23, #0
    cbz x0, 9f
    cmn w22, #1
    b.ne 9f
    mov x0, x19
    bl _msg_lang
    cbz x0, 9f
    mov x9, x21                         ; the same up to its first value
1:  ldrb w10, [x0], #1
    cbz w10, 2f
    cmp w10, #'%'
    b.eq 2f
    ldrb w11, [x9], #1
    cmp w10, w11
    b.eq 1b
    b 9f
2:  mov x0, x21
    mov x1, x20
    bl _strstr
    cmp x0, #0
    cset w23, ne
9:  mov w0, w23
    mov x1, x19
    mov x2, #0
    bl _t_check
    cbnz w23, 8f
    cbz x21, 8f
    mov x0, x21
    bl _rt_log
8:  LEAVE
; at(cstr text): the hints stand below the end of it, or as far right as they fit, as wide as the widest
at:
    ENTER
    bl _text_width
    add w19, w0, #4                     ; ChatScreen's field: x 4, w - 4 wide
    mov w20, #0
    mov w21, #0
1:  mov w0, w20
    CKCALL _sugg_hint
    cbz x0, 2f
    bl _text_width
    cmp w0, w21
    csel w21, w0, w21, gt
    add w20, w20, #1
    b 1b
2:  mov w9, #W/2
    sub w9, w9, w21
    cmp w19, w9
    csel w19, w19, w9, lt
    CKCALL _sugg_place
    cmp w0, w19
    ccmp w1, w21, #0, eq
    cset x9, eq
    mov w10, w0
    mov x0, x9
    CHECK "where the hints stand", x10
    LEAVE

; plain chat: only on Tab (chat_completes_the_servers_custom_completions_with_the_players)
chat:
    ENTER
    TYPE "hi st"
    LIST 0, 0, "chat shows no list by itself"
    NOHINT "nor hints"
    KEY VK_TAB
    LIST 1, 0, "tab shows it"
    IS "hi st", "and takes nothing"
    KEY VK_TAB
    IS "hi Steve", "tab again takes it"
    TYPE "hi al"
    KEY VK_TAB
    KEY VK_TAB
    IS "hi al", "nobody of that name"
    TYPE "   "
    KEY VK_TAB
    LIST 0, 0, "blank"
    LEAVE

; the option, a server, no cheats, history
off:
    ENTER
    TYPE "/gamemode creative @s"
    KEY 36                              ; sent
    CSTR x0, ""
    CKCALL _ui_chat_open
    KEY VK_UP
    IS "/gamemode creative @s", "an older line"
    LIST 0, 0, "brings no list"
    adrp x9, _ui@GOTPAGE
    ldr x9, [x9, _ui@GOTPAGEOFF]
    ldr x20, [x9, #UI_OPT]
    CSTR x0, "autoSuggestions"
    CKCALL _opt_find
    mov w21, w0
    mov w1, w0
    mov x0, x20
    mov w2, #0
    CKCALL _opt_set_i
    TYPE "/gam"
    LIST 0, 0, "option off"
    KEY VK_TAB
    LIST 2, 0, "tab shows it all the same"
    mov x0, x20
    mov w1, w21
    mov w2, #1
    CKCALL _opt_set_i
    mov w9, #17                         ; in a world, a server's
    UIW w9, UI_FLAGS
    TYPE "/gam"
    LIST 0, 0, "a server"
    NOHINT "a server's commands are not ours"
    CKCALL _sugg_runs
    cmp w1, #0
    cset x0, eq
    CHECK "no colors", x1
    mov w9, #1
    UIW w9, UI_FLAGS
    ADR x9, _save_ws
    str wzr, [x9, #WS_COMMANDS]
    TYPE "/gam"
    LIST 0, 0, "no cheats"
    RUN 1, 0x7fffffff, RED
    ADR x9, _save_ws
    mov w10, #1
    str w10, [x9, #WS_COMMANDS]
    LEAVE

pics:
    ENTER
    mov w0, #0
    mov w1, #0
    bl point
    TYPE "/gam"
    SHOT start
    TYPE "/give @s "
    mov w25, #12
1:  KEY VK_DOWN
    subs w25, w25, #1
    b.ne 1b
    SHOT items
    TYPE "/gamemode creative Player more"
    SHOT red
    TYPE "/setblock 1 2 3 stone "
    SHOT hint
    TYPE "/tp 1 2 3"
    SHOT hints
    TYPE "/tp @e[foo=1]"
    SHOT bad
    LEAVE

; anything typed, moved and pressed
noise:
    ENTER
    mov w19, #6000
    MOV32 w20, 12345
    TYPE "/"
1:  MOV32 w9, 1103515245
    mov w10, #12345
    madd w20, w20, w9, w10
    lsr w21, w20, #16
    and w22, w21, #15
    lsr w21, w21, #4
    cmp w22, #9
    b.lo 3f
    ADR x9, some
    and w10, w21, #7
    ldrb w0, [x9, w10, uxtw]
    and w1, w21, #8
    lsr w1, w1, #3
    CKCALL _ui_key
    CKCALL _ui_top
    cbnz w0, 4f
    TYPE "/"
    b 4f
3:  ADR x9, letters
    mov w10, #42
    udiv w11, w21, w10
    msub w10, w11, w10, w21
    ldrb w20, [x9, w10, uxtw]
    mov w23, w20
    mov w0, #0x7f
    mov w1, #0
    CKCALL _ui_key
    mov w0, w23
    CKCALL _ui_char
    add w20, w21, w19, lsl #7
4:  tst w19, #31
    b.ne 5f
    bl draw
5:  subs w19, w19, #1
    b.ne 1b
    mov x0, #1
    CHECK "still here", x0
    LEAVE
.section __TEXT,__const
some: .byte 48, 126, 125, 123, 124, 51, 48, 125  ; Tab, up, down, left, right, delete
letters: .ascii "/gamemode creative @s[x=1,]~ 23{\"give st:}"
.text
