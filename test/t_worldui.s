; World Options and Restrictions, without a world: what is on and why not, the tooltips, the places of the widgets, the port,
; the switches with mouse, wheel and keys, the question before the lock. Numbers and cases are those of Horizon's own tests
; (lan_screen.rs). Pictures go to build/t_worldui, *.bmp. What Apply does to a world: test/e2e_worldoptions.py.
;   test/worldui.sh OBJECTS
.include "test.inc"
.include "../worldui.s"
.macro SHOTDIR
    CSTR x2, "build/t_worldui/%d_%s.bmp"
.endm
.include "uishot.inc"
.ifndef PL_SIZE
.set PL_SIZE, 4096
.endif
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,cap,64,3
.zerofill __DATA,__bss,opts,8,3
; OPTIONS commands, hardcore: options() of lan_screen.rs
.macro OPTIONS cheats, hard
    mov w0, #\cheats
    mov w1, #\hard
    bl options
.endm
.macro NOW field, value
    ADR x9, _wui_now
    mov w10, #\value
    str w10, [x9, #\field]
.endm
.macro HAS name, field, value
    ADR x9, _wui_now
    ldr w9, [x9, #\field]
    cmp w9, #\value
    cset w0, eq
    CHECK "\name", x9
.endm
.macro ACT id, want
    mov w0, #\id
    CKCALL _wui_active
    cmp w0, #\want
    cset w0, eq
    CHECK "\id is on: \want", 0
.endm
.macro TIPIS id, key
    mov w0, #\id
    CKCALL _wui_tip
    CSTR x1, "\key"
    bl same
    CHECK "\id: \key", 0
.endm
.macro FORCED want
    bl force
    cmp w0, #\want
    cset w0, eq
    CHECK "force reads \want", 0
.endm
; PLACE id, x, y, w as they are on the screen now
.macro PLACE id, x, y, w
    mov w0, #\id
    bl place
    sub w9, w1, #\x
    sub w10, w2, #\y
    sub w11, w3, #\w
    orr w9, w9, w10
    orr w9, w9, w11
    cmp w9, #0
    cset w0, eq
    orr x9, x1, x2, lsl #16
    CHECK "\id is at \x, \y, \w wide", x9
.endm
; PORT "text", port (-1 a free one), bad
.macro PORT text, port, bad
    CSTR x1, "\text"
    ADR x0, wo_te
    bl _textedit_set
    bl port_check
    LDV w9, wo_port
    mov w10, #\port
    cmp w10, #0
    b.ge 1f
    LDV w10, wo_hint
1:  cmp w9, w10
    LDV w11, wo_bad
    ccmp w11, #\bad, #0, eq
    cset w0, eq
    CHECK "port '\text'", x9
.endm
.macro BOX text
    ADR x0, wo_teb
    CSTR x1, "\text"
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    CHECK "the box has '\text'", 0
.endm
.macro FOCUS name, id
    bl _ui_focused
    cmp w0, #\id
    mov w9, w0
    cset w0, eq
    CHECK "\name", x9
.endm
.macro SCROLLED name, want
    bl _ui_scrolled
    cmp w0, #\want
    mov w9, w0
    cset w0, eq
    CHECK "\name", x9
.endm

; TOLD difficulty, locked: a packet of the server. RIGHT 1 or 0: operator or not
.macro TOLD diff, lock
    adrp x9, _play_me@GOTPAGE
    ldr x9, [x9, _play_me@GOTPAGEOFF]
    mov w10, #\diff
    str w10, [x9, #PM_DIFF]
    mov w10, #\lock
    str w10, [x9, #PM_DIFFLOCK]
.endm
.macro RIGHT yes
    mov w9, #\yes
    PUTI w9, far_op
.endm
.macro ABSENT id
    mov w0, #\id
    bl place
    cmn w1, #1
    cset w0, eq
    CHECK "there is no \id", x1
.endm
.zerofill __DATA,__bss,far_op,4,2

.text
.p2align 2
from_pause:                         ; World Options in the pause menu
    ENTER
    mov w0, #18
    bl place
    add w0, w1, #5
    add w1, w2, #5
    mov w2, #0
    bl press
    LEAVE
far_right:
    GETI w0, far_op
    ret
options:
    ADR x9, _wui_now
    mov w10, #1
    stp w10, w10, [x9, #W_DEF]
    mov w11, #2
    stp w0, w11, [x9, #W_CHEATS]
    stp w1, wzr, [x9, #W_LOCK]
    stp wzr, w10, [x9, #W_GUEST]
    STV w1, _wui_hard
    STV wzr, _wui_fixed
    ADR x0, _wui_was
    b snapshot
nowhere:
    mov w0, #-1
    b _ui_focus
; same(x0 key or 0, x1 cstr, empty for none) -> x0 1
same:
    ENTER
    cbnz x0, 1f
    ldrb w9, [x1]
    cmp w9, #0
    cset x0, eq
    LEAVE
1:  bl _strcmp
    cmp w0, #0
    cset x0, eq
    LEAVE
; place(w0 id) -> w1 x, w2 y, w3 w of the widget drawn last with that id, w4 flags; the widgets lie one before the other
place:
    ENTER
    mov w19, w0
    mov w0, #WK_TEXT
    mov w1, #-1
    CSTR x2, ""
    mov w3, #0
    mov w4, #0
    mov w5, #0
    mov w6, #0
    mov w7, #0
    bl _ui_wg
    mov w9, #60
1:  sub x0, x0, #64                 ; WG_SIZE
    ldr w10, [x0, #8]               ; WG_ID
    cmp w10, w19
    b.eq 2f
    subs w9, w9, #1
    b.ne 1b
    mov w1, #-1
    b 3f
2:  ldp w1, w2, [x0, #12]
    ldr w3, [x0, #20]
    ldr w4, [x0, #4]
3:  mov x20, x1
    mov x21, x2
    mov x22, x3
    mov x23, x4
    bl frame
    mov x1, x20
    mov x2, x21
    mov x3, x22
    mov x4, x23
    LEAVE

.globl _t_worldui
_t_worldui:
    ENTER
    ; ------------------------------------------------ what is on
    OPTIONS 1, 0
    ACT B_DEF, 1
    ACT B_DIFF, 1
    ACT B_CMD, 0
    ACT B_FORCE, 0
    ACT B_APPLY, 0
    ACT B_RULES, 1
    ACT B_LOCK, 1
    ACT B_RESTR, 1
    ACT B_LAN, 1
    OPTIONS 0, 0
    ACT B_DEF, 0
    ACT B_PER, 0
    ACT B_RULES, 0
    NOW W_CHEATS, 1
    ACT B_RULES, 0
    ACT B_DEF, 1
    OPTIONS 1, 1
    ACT B_RULES, 0
    ACT B_LOCK, 0
    OPTIONS 0, 1
    ACT B_CHEATS, 0
    ACT B_DIFF, 0
    ACT B_FORCE, 0
    OPTIONS 1, 0
    NOW W_LOCK, 1
    ACT B_APPLY, 1
    ACT B_DIFF, 1
    OPTIONS 1, 0
    mov w9, #1
    STV w9, _wui_fixed
    ACT B_LOCK, 0
    ACT B_DIFF, 0
    ; ------------------------------------------------ and why not
    OPTIONS 1, 0
    TIPIS B_DEF, "options.worldOptions.game_mode.tooltip"
    TIPIS B_PER, "options.worldOptions.personal_game_mode.tooltip"
    TIPIS B_CHEATS, "options.worldOptions.allow_commands.tooltip"
    TIPIS B_DIFF, ""
    TIPIS B_RULES, ""
    TIPIS B_LAN, "menu.multiplayerOptions.network.off.tooltip"
    TIPIS B_CMD, "options.worldOptions.guest.command_access.disabled.scope.tooltip"
    TIPIS B_FORCE, "options.worldOptions.guest.force_game_mode.off.scope.tooltip"
    TIPIS B_LOCK, ""
    TIPIS B_RESTR, ""
    TIPIS B_APPLY, ""
    TIPIS B_CANCEL, ""
    NOW W_LAN, 1
    TIPIS B_LAN, "menu.multiplayerOptions.network.lan.tooltip"
    TIPIS B_CMD, "options.worldOptions.guest.command_access.tooltip"
    TIPIS B_FORCE, "options.worldOptions.guest.force_game_mode.on.tooltip"
    NOW W_FORCE, 0
    TIPIS B_FORCE, "options.worldOptions.guest.force_game_mode.off.tooltip"
    NOW W_GUEST, 1
    TIPIS B_FORCE, "options.worldOptions.guest.force_game_mode.off.commands.tooltip"
    NOW W_CHEATS, 0
    TIPIS B_DEF, "options.worldOptions.game_mode.disabled.operator.tooltip"
    TIPIS B_CMD, "options.worldOptions.guest.command_access.disabled.commands.tooltip"
    TIPIS B_FORCE, "options.worldOptions.guest.force_game_mode.off.tooltip"
    TIPIS B_RULES, ""
    OPTIONS 0, 0
    TIPIS B_RULES, "editGamerule.inGame.disabled.tooltip"
    OPTIONS 1, 0
    mov w9, #1
    STV w9, _wui_fixed
    TIPIS B_DIFF, "options.worldOptions.difficulty.disabled.locked.tooltip"
    OPTIONS 0, 1
    NOW W_LAN, 1
    TIPIS B_DEF, "options.worldOptions.game_mode.disabled.tooltip"
    TIPIS B_CHEATS, "options.worldOptions.allow_commands.disabled.tooltip"
    TIPIS B_DIFF, "options.worldOptions.difficulty.disabled.hardcore.tooltip"
    TIPIS B_RULES, "editGamerule.inGame.disabled.hardcore.tooltip"
    TIPIS B_FORCE, "options.worldOptions.guest.force_game_mode.off.hardcore.tooltip"
    OPTIONS 1, 1
    TIPIS B_CHEATS, "options.worldOptions.allow_commands.tooltip"
    ; ------------------------------------------------ "force" as it is shown
    OPTIONS 1, 0
    FORCED 1
    NOW W_LAN, 1
    FORCED 1
    NOW W_GUEST, 1
    FORCED 0
    NOW W_CHEATS, 0
    FORCED 1
    ; ------------------------------------------------ the screen, over a world without guests
    bl ui_start
    cbz w0, 99f
    bl _opt_new
    PUTI x0, opts
    UIW x0, UI_OPT
    ADR x0, pl
    bl _gm_enter
    ADR x9, pl
    mov w10, #1
    str w10, [x9, #PL_MODE]
    STV w10, _gc_defmode
    ADR x9, _save_ws
    str w10, [x9, #WS_COMMANDS]
    ADR x9, _lvl_main
    mov w10, #2
    str w10, [x9, #LVL_DIFFICULTY]
    mov w0, #SC_PAUSE
    bl _ui_only
    bl frame
    AT 5, 200
    SHOT "pause"
    mov w0, #18
    bl place
    mov w20, w4
    add w0, w1, #5
    add w1, w2, #5
    mov w2, #0
    bl press
    tst w20, #WF_OFF
    cset w0, eq
    CHECK "the button is on", 0
    TOP "the pause menu opens it", SC_WOPT
    bl frame
    PLACE B_DEF, 59, 62, 308
    PLACE B_CHEATS, 59, 110, 150
    PLACE B_DIFF, 217, 110, 130
    PLACE B_LOCK, 347, 110, 20
    PLACE B_RESTR, 217, 134, 150
    PLACE B_LAN, 59, 199, 150
    PLACE B_APPLY, 59, 213, 150
    HAS "the world's mode", W_DEF, 1
    HAS "commands", W_CHEATS, 1
    HAS "normal", W_DIFF, 2
    ACT B_APPLY, 0
    AT 5, 200
    SHOT "options"
    AT 100, 70
    SHOT "tip"
    CLICK 100, 70
    HAS "creative, then adventure", W_DEF, 2
    CLICK 100, 70, 1
    HAS "the right button does nothing", W_DEF, 2
    ACT B_APPLY, 1
    WHEEL 1.0
    HAS "the wheel up goes back", W_DEF, 1
    WHEEL -1.0
    WHEEL -1.0
    WHEEL -1.0
    HAS "round to survival", W_DEF, 0
    bl nowhere                      ; the wheel is for the switch with the keyboard else, as in Horizon
    AT 5, 100
    WHEEL -1.0
    SCROLLED "a line is 10", 10
    WHEEL -9.0
    SCROLLED "218 pixels of content over 174", 44
    PLACE B_FORCE, 217, 179, 150    ; 223 without the 44
    AT 5, 200
    SHOT "end"
    CLICK 100, 30
    HAS "nothing is clicked under the header", W_DEF, 0
    CLICK 100, 70
    HAS "Allow Commands", W_CHEATS, 0
    HAS "and the mode is the world's again", W_DEF, 1
    ACT B_DEF, 0
    ACT B_RULES, 1
    CLICK 100, 70
    ; ------------------------------------------------ the port
    CLICK 292, 165                  ; at 217, 155
    TYPE "80"
    BOX ""
    CLICK 100, 165
    HAS "LAN", W_LAN, 1
    ACT B_APPLY, 1
    BOX ""
    CLICK 292, 165
    TYPE "80x"
    BOX "80"
    ACT B_APPLY, 0
    AT 292, 165
    SHOT "port"
    PORT "", -1, 0
    PORT "1023", 0, 1
    PORT "70000", 0, 1
    PORT "0", 0, 1
    PORT "1024", 1024, 0
    PORT "65535", 65535, 0
    ; somebody listens there
    mov w0, #2
    mov w1, #1
    mov w2, #0
    bl _socket
    mov w20, w0
    MOV32 w9, 0x00000210            ; AF_INET, any port
    ADR x1, cap
    str w9, [x1]
    MOV32 w9, 0x0100007f
    str w9, [x1, #4]
    mov w2, #16
    bl _bind
    cmp w0, #0
    mov w9, w0
    cset w0, eq
    CHECK "the test listens", x9
    mov w0, w20
    mov w1, #1
    bl _listen
    ADR x1, cap
    add x2, x1, #32
    mov w9, #16
    str w9, [x2]
    mov w0, w20
    bl _getsockname
    ADR x9, cap
    ldrh w9, [x9, #2]
    rev16 w21, w9
    ADR x0, cap
    mov w1, w21
    bl _rt_itoa
    ADR x0, wo_te
    ADR x1, cap
    bl _textedit_set
    bl port_check
    LDV w9, wo_bad
    cmp w9, #2
    mov w9, w21
    cset w0, eq
    CHECK "a port that is taken", x9
    ADR x9, _wui_was                ; unless it is ours
    str w21, [x9, #W_PORT]
    bl port_check
    LDV w9, wo_port
    cmp w9, w21
    cset w0, eq
    CHECK "ours stays valid", x9
    mov w0, w20
    bl _close
    CLICK 100, 165                  ; off: empty and nothing typed
    BOX ""
    CLICK 100, 165                  ; on: the port it was open on
    ADR x0, wo_teb
    ADR x1, cap
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    CHECK "its port comes back", 0
    ADR x9, _wui_was
    str wzr, [x9, #W_PORT]
    CLICK 100, 165
    ; ------------------------------------------------ guests
    CLICK 100, 189
    HAS "no guests without LAN", W_GUEST, 0
    CLICK 100, 165
    CLICK 100, 189
    HAS "guests have commands", W_GUEST, 1
    FORCED 0
    CLICK 292, 189
    HAS "and force is off", W_FORCE, 1
    SHOT "guests"
    CLICK 100, 189
    CLICK 100, 165
    ; ------------------------------------------------ the lock
    bl nowhere
    AT 5, 100
    WHEEL 9.0
    SCROLLED "back at the top", 0
    CLICK 356, 120
    HAS "the lock closes", W_LOCK, 1
    AT 356, 120
    SHOT "lock"
    CLICK 100, 223
    bl frame
    LDV w9, wo_view
    cmp w9, #1
    cset w0, eq
    CHECK "Apply asks first", 0
    TOP "over the options", SC_WOPT
    AT 5, 200
    SHOT "question"
    CLICK 100, 70
    HAS "nothing behind it is clicked", W_DEF, 1
    WHEEL -2.0
    SCROLLED "or turned", 0
    KEY VK_ESC
    LDV w9, wo_view
    cbz w9, 1f
    CHECK "Escape is No", xzr
1:  TOP "and the options stay", SC_WOPT
    CLICK 356, 120
    HAS "the lock opens again", W_LOCK, 0
    ; ------------------------------------------------ the arrow keys
    mov w0, #-1
    bl _ui_focus
    bl frame
    KEY VK_DOWN
    FOCUS "down from the first", B_PER
    KEY VK_DOWN
    bl _ui_focused
    mov w20, w0
    cmp w0, #B_CHEATS
    ccmp w0, #B_DIFF, #4, ne
    cset w0, eq
    CHECK "a row further", x20
    KEY VK_UP
    FOCUS "and back", B_PER
    ; Tab, also to what is out of sight; not to what is off
    bl nowhere
    .irp id, B_DEF, B_PER, B_CHEATS, B_DIFF, B_LOCK, B_RULES, B_RESTR, B_LAN, B_PORT, B_CANCEL, B_DEF
    KEY VK_TAB
    FOCUS "Tab to \id", \id
    .endr
    KEY VK_TAB, MOD_SHIFT
    FOCUS "Shift and Tab", B_CANCEL
    KEY VK_TAB, MOD_SHIFT
    FOCUS "and to the port", B_PORT
    KEY VK_TAB, MOD_SHIFT
    KEY VK_SPACE
    HAS "Space presses it", W_LAN, 1
    KEY VK_TAB
    KEY VK_TAB
    FOCUS "guests, now that it is on", B_CMD
    KEY VK_RETURN
    HAS "Return does it out of sight", W_GUEST, 1
    KEY VK_SPACE
    KEY VK_TAB
    FOCUS "force", B_FORCE
    bl nowhere
    ; ------------------------------------------------ Restrictions
    CLICK 292, 144
    TOP "Restrictions", SC_RESTR
    bl frame
    AT 5, 200
    SHOT "restrictions"
    CLICK 213, 217
    TOP "Done goes back", SC_WOPT
    CLICK 292, 144
    KEY VK_ESC
    TOP "so does Escape", SC_WOPT
    CSTR x0, "chatVisibility"
    bl _opt_find
    mov w1, w0
    GETI x0, opts
    mov x2, #1
    bl _opt_set_i
    CLICK 292, 144
    bl frame
    AT 5, 200
    SHOT "commands_only"
    mov w0, #B_CHAT
    bl place
    add w0, w1, #5
    add w1, w2, #5
    mov w2, #0
    bl press
    TOP "to the Chat Settings", SC_CHATOPT
    KEY VK_ESC
    TOP "and back", SC_WOPT
    CSTR x0, "chatVisibility"
    bl _opt_find
    mov w1, w0
    GETI x0, opts
    mov x2, #0
    bl _opt_set_i
    ; ------------------------------------------------ hardcore, and leaving
    CLICK 292, 223
    TOP "Cancel", SC_PAUSE
    ADR x9, _save_ws
    mov w10, #1
    str w10, [x9, #WS_HARDCORE]
    str wzr, [x9, #WS_COMMANDS]
    bl _wui_open
    bl frame
    HAS "the lock of a hardcore world", W_LOCK, 1
    AT 220, 115
    SHOT "hardcore"
    CLICK 100, 120
    HAS "its commands stay off", W_CHEATS, 0
    KEY VK_ESC
    TOP "Escape", SC_PAUSE
    ; ------------------------------------------------ somebody else's server: remote_options_follow_vanilla_guest_layout_and_
    ; permissions, a_delayed_server_reply_does_not_mark_reopened_options_as_edited, and the texts of the grey ones
    ADR x9, _save_ws                ; nothing of the own world counts there
    str wzr, [x9, #WS_HARDCORE]
    ADR x9, far_right
    adrp x10, _gm_perm_fn@GOTPAGE
    ldr x10, [x10, _gm_perm_fn@GOTPAGEOFF]
    str x9, [x10]
    adrp x9, _ui@GOTPAGE
    ldr x9, [x9, _ui@GOTPAGEOFF]
    ldr w10, [x9, #UI_FLAGS]
    orr w10, w10, #UF_SERVER
    str w10, [x9, #UI_FLAGS]
    TOLD 1, 0
    bl frame
    bl from_pause
    TOP "the pause menu opens it on a server", SC_WOPT
    bl frame
    PLACE B_DIFF, 59, 62, 130
    PLACE B_LOCK, 189, 62, 20
    PLACE B_RULES, 217, 62, 150
    PLACE B_RESTR, 59, 86, 150
    PLACE B_APPLY, 59, 213, 150
    .irp id, B_DEF, B_PER, B_CHEATS, B_LAN, B_PORT, B_CMD, B_FORCE
    ABSENT \id
    .endr
    WHEEL -9.0
    SCROLLED "nothing to scroll", 0
    .irp id, B_DIFF, B_LOCK, B_RULES, B_APPLY, B_DEF, B_PER, B_CHEATS, B_LAN, B_CMD, B_FORCE
    ACT \id, 0
    .endr
    ACT B_RESTR, 1
    ACT B_CANCEL, 1
    TIPIS B_DIFF, "options.worldOptions.difficulty.disabled.operator.tooltip"
    TIPIS B_RULES, "editGamerule.inGame.disabled.tooltip"
    TIPIS B_LOCK, ""
    CLICK 100, 70
    HAS "a guest changes nothing", W_DIFF, 1
    AT 100, 70
    SHOT "far_guest"
    bl nowhere
    KEY VK_TAB
    FOCUS "Tab to the only one", B_RESTR
    KEY VK_TAB
    FOCUS "then Cancel", B_CANCEL
    KEY VK_UP
    FOCUS "up again", B_RESTR
    ; an operator from now on
    RIGHT 1
    bl frame
    TOP "still open", SC_WOPT
    .irp id, B_DIFF, B_LOCK, B_RULES
    ACT \id, 1
    TIPIS \id, ""
    .endr
    ACT B_APPLY, 0
    AT 200, 70
    SHOT "far_operator"
    CLICK 100, 70
    HAS "a click", W_DIFF, 2
    ACT B_APPLY, 1
    WHEEL 1.0
    HAS "the wheel", W_DIFF, 1
    ACT B_APPLY, 0
    TOLD 3, 0                       ; the answer to an Apply before this screen opened
    bl frame
    HAS "the server says hard", W_DIFF, 3
    ACT B_APPLY, 0
    CLICK 100, 70
    HAS "and then peaceful", W_DIFF, 0
    ACT B_APPLY, 1
    bl frame
    HAS "which stays", W_DIFF, 0
    CLICK 199, 70                   ; the lock, and its question
    HAS "locked", W_LOCK, 1
    CLICK 100, 223
    bl frame
    LDV w9, wo_view
    cmp w9, #1
    cset w0, eq
    CHECK "Apply asks", 0
    KEY VK_ESC
    TOLD 3, 1                       ; somebody else locked it
    bl frame
    HAS "hard", W_DIFF, 3
    HAS "locked by the server", W_LOCK, 1
    ACT B_APPLY, 0
    ACT B_DIFF, 0
    ACT B_LOCK, 0
    ACT B_RULES, 1
    TIPIS B_DIFF, "options.worldOptions.difficulty.disabled.locked.tooltip"
    STV wzr, _wui_fixed
    mov w9, #1
    STV w9, _wui_hard
    ACT B_RULES, 1
    ACT B_LOCK, 0
    TIPIS B_DIFF, "options.worldOptions.difficulty.disabled.hardcore.tooltip"
    TIPIS B_RULES, ""
    ; the right is lost: everything closes, also what is over it
    CLICK 100, 95
    TOP "Restrictions there", SC_RESTR
    RIGHT 0
    bl frame
    TOP "back to the pause menu", SC_PAUSE
    mov w0, #18
    bl place
    cmp w4, #0
    cset w0, eq
    CHECK "with its buttons in the same frame", x4
    RIGHT 1
    TOLD 2, 0
    bl from_pause
    CLICK 100, 70
    CLICK 100, 223                  ; there is no connection here: what is sent is for test/e2e_serveroptions.py
    TOP "Apply closes it", SC_PAUSE
    ; and the own world has its own again
    adrp x9, _ui@GOTPAGE
    ldr x9, [x9, _ui@GOTPAGEOFF]
    ldr w10, [x9, #UI_FLAGS]
    bic w10, w10, #UF_SERVER
    str w10, [x9, #UI_FLAGS]
    adrp x10, _gm_perm_fn@GOTPAGE
    ldr x10, [x10, _gm_perm_fn@GOTPAGEOFF]
    str xzr, [x10]
    bl _wui_open
    bl frame
    PLACE B_DIFF, 217, 110, 130
    PLACE B_LAN, 59, 199, 150
    KEY VK_ESC
    ; ------------------------------------------------ a small window
    mov w0, #640
    mov w1, #480
    PUTI w0, size_w
    PUTI w1, size_h
    bl _gfx_resize
    bl _wui_open
    bl frame
    AT 5, 200
    SHOT "small"
99: CSTR x0, "worldui"
    bl _t_done
    LEAVE
