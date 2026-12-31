; Every screen of the game but the sign-in gate, and the HUD: the screen stack, widgets, menus, options
; with key binding, container screens, the creative inventory, chat and the overlays.
;
; A screen is a build function that lists its widgets for the current window size, plus hooks for what is
; not a widget. The list is built again for every frame and every event, so nothing has to be kept in
; step. The game answers through one function, UI_ACTION. All of it is main thread only.
;
; Layouts, colors and rules: crates/horizon-client-render/src/{hud.rs,hud_layout.rs,hud_overlays.rs,
; options_ui.rs,options_ui/layout.rs,chat.rs,containers.rs}, crates/horizon-client/src/{container_screen.rs,
; title.rs,title/create_world.rs,multiplayer.rs,creative.rs,item_tooltip.rs,game/interface/screens.rs,
; game/interface/creative_screen.rs,game/blocks/stations.rs} of reference/horizon.
.include "macros.inc"
.include "maps.inc"
.set SR_SIZE, 32                        ; gui.s
.include "contract.inc"

.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                         ; the first label of a section is never weak
.globl _ime_caret
.weak_definition _ime_caret
_ime_caret:
    mov w0, #0
    ret
.text
.p2align 2
.include "parity.inc"
.include "score.inc"
.include "stats.inc"
.include "srvpack.inc"
.set SG_BLOCK, BK_SIZE               ; of a block; below BK_ is the recipe book

; ---- _ui: what the game tells the screens. Pointers may be 0.
.set UI_ACTION, 0                   ; fn(w0 UA_*, x1, x2, x3) -> x0
.set UI_OPT, 8                      ; OPT*, made by _ui_open when 0
.set UI_MENU, 16                    ; MN* of the open container, set by _ui_container
.set UI_INV, 24                     ; IV*
.set UI_VIT, 32                     ; VT*
.set UI_WORLDS, 40                  ; WE[UI_NWORLDS], newest first
.set UI_SERVERS, 48                 ; SV[UI_NSERVERS]
.set UI_NWORLDS, 56                 ; u32
.set UI_NSERVERS, 60                ; u32
.set UI_FLAGS, 64                   ; u32 UF_*
.set UI_TICK, 68                    ; u32 game tick
.set UI_MAXHP, 72                   ; f32
.set UI_ARMOR, 76                   ; i32 armor points
.set UI_MAXAIR, 80                  ; i32, 0 = 300
.set UI_ATTACK, 84                  ; f32 attack strength 0..1
.set UI_ATKDELAY, 88                ; f32 ticks a full attack takes
.set UI_JUMP, 92                    ; f32, unused: mounts
.set UI_COOLDOWN, 96                ; fn(const SK*, s0 partial tick) -> s0 0..1 left, or 0
.set UI_NAME, 104                   ; cstr player name
.set UI_VERSION, 112                ; cstr shown on the title screen
.set UI_SPLASH, 120                 ; cstr or 0
.set UI_CAUSE, 128                  ; cstr death message
.set UI_POPS, 136                   ; const f32[41] ticks left of an item's pick-up squeeze, or 0
.set UI_PART, 144                   ; f32 partial tick
.set UI_PROGRESS, 148               ; f32 world loading, 0..1, below 0 none
.set UI_NOTE, 152                   ; cstr or 0: what went wrong, for the world and server lists (UI_SKIN in ui.inc)
.set UI_WORK, 160                   ; const WV*: what a workstation shows besides its slots, or 0
.set UI_SIZE, 176
; WV and OF: see ui.inc, which has the same numbers
.set WV_COUNT, 0
.set WV_SEL, 4
.set WV_LIST, 8
.set WV_FLAGS, 16
.set WV_LEVEL, 20
.set WV_XP, 24
.set WV_FUTURE, 28
.set WV_CLUE, 32
.set WV_MAP, 56
.set WV_SIZE, 64
.set WVF_FULL, 1
.set WVF_MAP, 2
.set WVF_LOCKED, 4
.set WVF_LARGEST, 8
.set WVF_VILLAGER, 16
.set WVF_RESTOCK, 32
; villager.s: TS, the open trade, and its offers
.set TS_OFFERS, 0
.set TS_N, 8
.set TS_LEVEL, 12
.set TS_XP, 16
.set TS_FUTURE, 20
.set TS_FLAGS, 24                   ; 1 = levels, 4 = restocks
.set TS_HINT, 28
.set VO_USES, 96                    ; SK a, b, result; i32 uses, i32 most
.set VO_SIZE, 128
.set MAXTRADE, 128                  ; more a server's merchant cannot show
.set OF_COST, 0
.set OF_COSTB, 32
.set OF_RESULT, 64
.set OF_BASE, 96
.set OF_FLAGS, 100
.set OF_SIZE, 112
.set UF_WORLD, 1                    ; a world is there behind the screen
.set UF_CREATIVE, 2                 ; infinite materials
.set UF_SPECTATOR, 4
.set UF_HARDCORE, 8
.set UF_SERVER, 16                  ; not our own world
.set UF_WATER, 32                   ; eyes in water
.set UF_TARGET, 64                  ; a living target in reach of a full attack
.set UF_THIRD, 128                  ; third person: no crosshair
.set UF_NOHUD, 256                  ; F1
.set UF_OP, 512                     ; may use operator items
.set UF_NOCROSS, 1024               ; no crosshair: a spectator who looks at nothing that opens
.set UF_NOBUILD, 2048               ; may not build: adventure mode and spectators

; WE: a world in the list
.set WE_NAME, 0                     ; cstr
.set WE_FOLDER, 8                   ; cstr
.set WE_PLAYED, 16                  ; i64 ms since 1970
.set WE_MODE, 24                    ; u32 0 survival 1 creative 2 adventure 3 spectator
.set WE_FLAGS, 28                   ; u32 1 hardcore, 2 cheats
.set WE_VERSION, 32                 ; cstr
.set WE_ICON, 40                    ; SR* from _gui_blank, or 0
.set WE_SIZE, 64
; SV: a server
.set SV_NAME, 0                     ; cstr
.set SV_ADDR, 8                     ; cstr
.set SV_MOTD, 16                    ; cstr, two lines at most
.set SV_VERSION, 24                 ; cstr shown when incompatible
.set SV_STATUS, 32                  ; u32 0 pinging, 1 answered, 2 cannot connect, 3 incompatible
.set SV_PING, 36                    ; u32 ms
.set SV_ONLINE, 40                  ; i32
.set SV_MAX, 44                     ; i32
.set SV_ICON, 48                    ; SR* or 0
.set SV_SIZE, 64
; CW: the world UA_CREATE asks for
.set CW_NAME, 0                     ; cstr
.set CW_SEED, 8                     ; cstr, may be empty
.set CW_MODE, 16                    ; u32 0 survival 1 hardcore 2 creative
.set CW_DIFF, 20                    ; u32 0 peaceful .. 3 hard
.set CW_CHEATS, 24                  ; u32
.set CW_TYPE, 28                    ; u32 0 default 1 flat 2 large biomes 3 amplified 4 single biome
.set CW_STRUCT, 32                  ; u32
.set CW_BONUS, 36                   ; u32
.set CW_SIZE, 48

; Actions. Unless noted the result does not matter.
.set UA_CLICK, 1                    ; play the button sound
.set UA_QUIT, 2
.set UA_RESUME, 3                   ; the last screen over a world closed: grab the mouse
.set UA_PLAY, 4                     ; x1 world
.set UA_CREATE, 5                   ; x1 const CW*
.set UA_DELETE, 6                   ; x1 world
.set UA_RENAME, 7                   ; x1 world, x2 cstr
.set UA_JOIN, 8                     ; x1 server
.set UA_CONNECT, 9                  ; x1 cstr address
.set UA_SV_ADD, 10                  ; x1 cstr name, x2 cstr address
.set UA_SV_EDIT, 11                 ; x1 server, x2 cstr name, x3 cstr address
.set UA_SV_DELETE, 12               ; x1 server
.set UA_SV_MOVE, 13                 ; x1 server, x2 -1 or 1
.set UA_REFRESH, 14                 ; ping the servers
.set UA_CANCEL, 15                  ; stop connecting
.set UA_LEAVE, 16                   ; save and leave the world, or disconnect
.set UA_RESPAWN, 17                 ; also spectating a hardcore world
.set UA_CHAT, 18                    ; x1 cstr, commands keep their slash
.set UA_OPTION, 19                  ; x1 option index: it has a new value
.set UA_SAVE, 20                    ; write the options file
.set UA_SLOT, 21                    ; x1 slot, x2 button, x3 CK_*: before a click. 1 = it is done, else the
                                    ; screen calls _menu_click itself and reports UA_CLICKED
.set UA_CLICKED, 22                 ; x1 what _menu_click returned
.set UA_CLOSED, 23                  ; the container screen closed: _menu_close is the game's job
.set UA_WORLDS, 24                  ; the world list opens: read it again
.set UA_SERVERS, 25                 ; the server list opens
.set UA_BUBBLE, 27                 ; an air bubble bursts: ui.hud.bubble_pop at volume 0.5 + x1/10, pitch 1 + x2/10
.set UA_BUTTON, 31                  ; x1 button of the open workstation -> 1 taken
.set UA_NAME, 32                    ; x1 cstr: the anvil's field
.set UA_BEACON, 33                  ; x1 first, x2 second effect id + 1, 0 none
.set UA_TRADE, 34                   ; x1 offer
.set UA_STATS, 35                   ; the statistics open: a server is asked for them
.set UA_PICK, 26                    ; x1 slot, x2 const SK*: the creative player set that inventory slot

; Screens
.set SC_NONE, 0
.set SC_TITLE, 1
.set SC_WORLDS, 2
.set SC_CREATE, 3
.set SC_SERVERS, 4
.set SC_SVEDIT, 5
.set SC_DIRECT, 6
.set SC_CONNECT, 7
.set SC_LOST, 8
.set SC_CONFIRM, 9
.set SC_OPTIONS, 10
.set SC_VIDEO, 11
.set SC_SOUND, 12
.set SC_CONTROLS, 13
.set SC_MOUSE, 14
.set SC_KEYS, 15
.set SC_CHATOPT, 16
.set SC_ACCESS, 17
.set SC_SKIN, 18
.set SC_PAUSE, 19
.set SC_DEATH, 20
.set SC_CHAT, 21
.set ID_BED, 2                       ; the button of a sleeper's chat
.set SC_CONTAINER, 22
.set SC_CREATIVE, 23
.set SC_LOADING, 24
.set SC_RENAME, 25
.set SC_STATS, 26
.set SC_LANG, 27
.set SC_ADV, 28
.set SC_ASK, 29
.set SC_READ, 30
.set SC_PACKASK, 31
.set SC_PACKS, 32
.set SC_SIGN, 33
.set SC_BOOK, 34
.set SC_BOOKEDIT, 35
.set SC_COUNT, 36

; Links in the chat. screens.s asks chatlink.s through _ui_link: fn(w0 LQ_*, x1, x2, x3)
.set LQ_NEW, 0                      ; w1 slot: another message takes it
.set LQ_CLEAR, 1
.set LQ_SAY, 2                      ; x1 cstr, w2 flags, x3 const PP*: what _ui_chat does, with colors and links
.set LQ_HIT, 3                      ; w1 slot, x2 cstr message, x3 a place in it -> x0 const LK* or 0
.set LQ_OPEN, 4                     ; x1 cstr: a link the player agreed to open
.set LQ_PAGE, 5                     ; x1 const SK* a book, w2 page -> x0 cstr its text, w1 pages, w2 the nearest page
.set LQ_PAGEHIT, 6                  ; x2 that text, x3 a place in it -> x0 const LK* or 0
; PP: play.s's _play_parts
.set PP_N, 0                        ; u32 how many
.set PP_LIST, 8                     ; PE[PP_MAX]
.set PP_MAX, 4
.set PE_TAG, 0                      ; const u8*, the component as in the packet
.set PE_LEN, 8                      ; u32 its bytes
.set PE_START, 12                   ; u32 bytes of the message that are its text: from, to
.set PE_END, 16
.set PE_SIZE, 24
.set PP_SIZE, 8 + PP_MAX*PE_SIZE
; LK: complink.s _link_at
.set LK_HOVER, 0                    ; u32 LKH_*
.set LK_CLICK, 4                    ; u32 LKC_*
.set LK_HTEXT, 8                    ; cstr
.set LK_ITEM, 16                    ; const SK*
.set LK_CTEXT, 24                   ; cstr
.set LKH_TEXT, 1
.set LKH_ITEM, 2
.set LKH_ENTITY, 3
.set LKC_URL, 1
.set LKC_RUN, 2
.set LKC_SUGGEST, 3
.set LKC_COPY, 4
.set LKC_PAGE, 5
.set MK_LECTERN, 21                  ; parity.inc

; SD: screen definition
.set SD_BUILD, 0
.set SD_BACK, 8                     ; before the widgets
.set SD_OVER, 16                    ; after them
.set SD_ACT, 24                     ; fn(w0 widget id)
.set SD_KEY, 32                     ; fn(w0 key, w1 mods) -> 1 when used
.set SD_CLOSE, 40
.set SD_FLAGS, 48                   ; u32
.set SD_SIZE, 56
.set SF_LIST, 1                     ; a scrolling list between ls_top and ls_bottom
.set SF_STAY, 2                     ; Escape does nothing
.set SF_CLEAR, 4                    ; no menu background
.set SF_PAUSE, 8                    ; a game of one player stands still
.set SF_SLOTS, 16                   ; container screen: gets the mouse itself

; WG: widget
.set WG_KIND, 0                     ; u32
.set WG_FLAGS, 4
.set WG_ID, 8                       ; i32
.set WG_X, 12                       ; i32
.set WG_Y, 16
.set WG_W, 20
.set WG_H, 24
.set WG_VAL, 28                     ; f32 slider, or u32 row
.set WG_LABEL, 32                   ; cstr, TE* of a field
.set WG_COLOR, 40                   ; u32 of a text
.set WG_TIP, 48                     ; cstr or 0
.set WG_SIZE, 64
.set MAX_WG, 256
.set WK_BUTTON, 1
.set WK_SLIDER, 2
.set WK_CTEXT, 3                    ; centred on x
.set WK_TEXT, 4
.set WK_FIELD, 5
.set WK_ICON, 6                     ; button with a 15 pixel sprite
.set WK_HEADER, 7
.set WK_TAB, 8
.set WK_WORLD, 9
.set WK_SERVER, 10
.set WK_MARK, 11                    ; filled rectangle
.set WK_HIT, 12                     ; drawn by its screen
.set WK_ROW, 13                     ; a language
.set WK_LAN, 14                     ; a game on the local network, or the line that says they are looked for
; LF: lanfind.s, one of them
.set LF_JOIN, 8                     ; cstr where it is, "" when its announcement names no port
.set LF_SHOWN, 72                   ; cstr that place for the screen
.set LF_MOTD, 592                   ; cstr
.set LF_SIZE, 3680
.set LAN_MAX, 64                    ; as many as lanfind.s keeps
.set ID_LANG, 3000                  ; the first of them
; LN: a language, LH: what _ui_lang is asked. As in ui.inc
.set LN_CODE, 0
.set LN_LABEL, 8
.set LN_RTL, 16
.set LN_SIZE, 24
.set LH_LIST, 0
.set LH_SET, 1
.set WF_OFF, 1
.set WF_LIST, 2                     ; inside the list: clipped, scrolls
.set WF_ON, 4                       ; selected tab or row
.set WF_IDLE, 8                     ; a field that does not start with the focus

.set MOD_SHIFT, 1
.set MOD_CMD, 2
.set VK_RETURN, 36
; suggest.s, through _ui_sugg: w0
.set SG_OPEN, 0
.set SG_EDITED, 1
.set SG_RECALL, 2                   ; an older line was put in
.set SG_KEY, 3                      ; w1 virtual key, w2 MOD_* -> 1 used
.set SG_DOWN, 4                     ; -> 1 used
.set SG_SCROLL, 5                   ; s0 lines -> 1 used
.set SG_DRAW, 6
.set SG_CLOSE, 7
.set VK_TAB, 48
.set VK_SPACE, 49
.set VK_ESC, 53
.set VK_ENTER, 76
.set VK_PGUP, 116
.set VK_PGDN, 121
.set VK_LEFT, 123
.set VK_RIGHT, 124
.set VK_DOWN, 125
.set VK_UP, 126
.set WHITE, 0xffffffff
.set GRAY, 0xffa0a0a0

; gui.s and text.s
.set GU_SCALE, 28
.set GU_W, 32
.set GU_H, 36
.set GU_MX, 40
.set GU_MY, 44
.set GU_NOW, 48
.set GU_NEXT, 0
.set GU_BASE, 16
; _gfx_back, as in ui.inc
.set GB_PANO, 0
.set GB_BLUR, 8
.set GB_AT, 12
.set GB_YAW, 16
.set GB_SIZE, 32
.set SR_W, 4
.set SR_H, 6
.set TE_BUF, 0
.set TE_LEN, 12
.set TE_X, 32
.set TE_Y, 36
.set TE_W, 40
.set TE_H, 44
.set TE_HINT, 56
.set TE_CUR, 16
.set TE_SINCE, 48
.set TE_SIZE, 64
.set TL_PTR, 0
.set TL_LEN, 8
.set TL_SIZE, 24
.set TF_SHADOW, 1
.set TF_BOLD, 2
.set TF_ITALIC, 4
.set TF_UNDER, 8

.set MAX_STACK, 16
.set TEXT_CAP, 0x10000

.globl _ui
.zerofill __DATA,__bss,_ui,UI_SIZE,4
.zerofill __DATA,__bss,st_ids,MAX_STACK*4,3
.zerofill __DATA,__bss,st_scrolls,MAX_STACK*4,3
.zerofill __DATA,__bss,st_depth,4,2
.zerofill __DATA,__bss,ls_scroll,4,2        ; i32 of the top screen
.zerofill __DATA,__bss,ls_top,4,2
.zerofill __DATA,__bss,ls_bottom,4,2
.zerofill __DATA,__bss,ls_content,4,2
.zerofill __DATA,__bss,ls_bar,4,2           ; x of the scrollbar
.zerofill __DATA,__bss,wg_n,4,2
.zerofill __DATA,__bss,wg_buf,MAX_WG*WG_SIZE,4
.zerofill __DATA,__bss,ui_focus,4,2         ; widget id, -1 none
.zerofill __DATA,__bss,ui_fresh,4,2         ; 1 = the screen just opened: focus its first field
.zerofill __DATA,__bss,ui_drag,4,2          ; id + 1 of a slider or field held, -1 = scrollbar
.zerofill __DATA,__bss,ui_grip,4,2          ; mouse y minus scroll handle
.zerofill __DATA,__bss,ui_opened,8,3        ; ns the screen opened
.zerofill __DATA,__bss,ui_clicked,8,3       ; ns of the last click, for double clicks
.zerofill __DATA,__bss,ui_clickid,4,2
.zerofill __DATA,__bss,ui_mods,4,2
.zerofill __DATA,__bss,ui_closing,4,2       ; 1 = _ui_only is at work
.zerofill __DATA,__bss,ui_eat,4,2           ; 1 = the character of the last key press is not text
.zerofill __DATA,__bss,ui_tp,8,3            ; next free byte of ui_text
.zerofill __DATA,__bss,ui_text,TEXT_CAP,4
.zerofill __DATA,__bss,ui_made,4,2

.zerofill __DATA,__bss,te_search,TE_SIZE,4  ; worlds, options, creative
.zerofill __DATA,__bss,te_name,TE_SIZE,4
.zerofill __DATA,__bss,te_addr,TE_SIZE,4    ; address, seed
.zerofill __DATA,__bss,te_chat,TE_SIZE,4
.zerofill __DATA,__bss,tb_search,520,3
.zerofill __DATA,__bss,tb_name,520,3
.zerofill __DATA,__bss,tb_addr,520,3
.zerofill __DATA,__bss,tb_chat,1032,3

; ---- small helpers

; TR reg, "key": the text of a key
.macro TR r, key
    CSTR x0, "\key"
    bl _gui_tr
    mov \r, x0
.endm
; LDV wreg, symbol / STV wreg, symbol. STV clobbers x17
.macro LDV r, s
    adrp x17, \s@PAGE
    ldr \r, [x17, \s@PAGEOFF]
.endm
.macro STV r, s
    adrp x17, \s@PAGE
    str \r, [x17, \s@PAGEOFF]
.endm
.macro UI r, f
    adrp x17, _ui@PAGE+\f
    ldr \r, [x17, _ui@PAGEOFF+\f]
.endm
; FT sreg, wtmp, float bits
.macro FT s, w, bits
    movz \w, #((\bits) >> 16), lsl #16
    .if (\bits) & 0xffff
    movk \w, #((\bits) & 0xffff)
    .endif
    fmov \s, \w
.endm
; Build functions run with w24 = 0, w26 = middle of the window, w27 = width, w28 = height. They may use
; x19-x23 and x25 freely. ADDW kind, id, label in x2, x reg + offset, y reg + offset, w, h, flags
.macro ADDW kind, id, xr, xo, yr, yo, w, h, flags=0
    mov w0, #\kind
    mov w1, \id
    add w3, \xr, #\xo
    add w4, \yr, #\yo
    mov w5, \w
    mov w6, \h
    mov w7, #\flags
    bl wg_add
.endm
; BTN id, "key", ...: a button of height 20
.macro BTN id, key, xr, xo, yr, yo, w, flags=0
    TR x2, "\key"
    ADDW WK_BUTTON, #\id, \xr, \xo, \yr, \yo, #\w, #20, \flags
.endm
.macro TITLE key, y
    TR x2, "\key"
    ADDW WK_CTEXT, #-1, w26, 0, w24, \y, #0, #9
.endm
.macro BEGIN
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.endm
.macro END
    ldp x29, x30, [sp], #16
    ret
.endm
.macro ACT code
    mov w0, #\code
    bl tell
.endm

.text
; The recipe book lives in book.s. It is asked through this pointer, 0 = there is none.
.set BO_OPEN, 0
.set BO_SHIFT, 1
.set BO_BACK, 2
.set BO_OVER, 3
.set BO_TIP, 4
.set BO_DOWN, 5
.set BO_AREA, 6
.set BO_KEY, 7
.set BO_ESC, 8
.set BO_FIELD, 9
.set BO_EDITED, 10
.set BO_CRAFTED, 11
.set BO_GHOST, 12
.set BR_USED, 1
.set BR_FIELD, 2
.set BR_BLUR, 4
.set BR_FOCUS, 8
.set ID_BOOK, 1                     ; its search field
.set ID_ANVIL, 2                    ; the anvil's name field
.globl _ui_book
.zerofill __DATA,__common,_ui_book,8,3
; book(w0 BO_*, w1, w2, w3) -> what book.s says, 0 without it
book:
    LDV x9, _ui_book
    cbz x9, 1f
    br x9
1:  mov x0, #0
    mov w1, #0
    ret
; tell(w0 UA_*, x1, x2, x3) -> x0, 0 without a handler
tell:
    UI x9, UI_ACTION
    cbz x9, 1f
    br x9
1:  mov x0, #0
    ret

; wg_add(w0 kind, w1 id, x2 label, w3 x, w4 y, w5 w, w6 h, w7 flags) -> x0 WG*. In a list, y counts from
; the list's top and what is out of sight is written over by the next one. Leaf.
wg_add:
    ADR x9, wg_n
    ldr w10, [x9]
    ADR x11, wg_buf
    add x11, x11, x10, lsl #6
    cmp w10, #MAX_WG-1
    b.hs 2f
    tbz w7, #1, 1f
    LDV w12, ls_top
    LDV w13, ls_scroll
    add w4, w4, w12
    sub w4, w4, w13
    LDV w13, ls_bottom
    add w14, w4, w6
    cmp w14, w12
    b.le 2f
    cmp w4, w13
    b.ge 2f
1:  add w10, w10, #1
    str w10, [x9]
2:  stp w0, w7, [x11]
    stp w1, w3, [x11, #WG_ID]
    stp w4, w5, [x11, #WG_Y]
    stp w6, wzr, [x11, #WG_H]
    str x2, [x11, #WG_LABEL]
    mov w9, #-1
    str w9, [x11, #WG_COLOR]
    str xzr, [x11, #WG_TIP]
    mov x0, x11
    ret

; num(x0 i64) -> cstr in this build's text
num:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    mov x1, x0
    add x0, sp, #16
    bl _rt_itoa
    add x0, sp, #16
    bl keep
    ldp x29, x30, [sp], #48
    ret
; keep(cstr) -> a copy that lives until the next build
keep:
    CSTR x1, ""
; join(cstr a, cstr b) -> both in one
join:
    ENTER
    mov x19, x0
    mov x20, x1
    bl room
    mov x21, x0
    mov x1, x19
    mov x2, #2048
    bl _strlcpy
    mov x0, x21
    mov x1, x20
    mov x2, #2048
    bl _strlcat
    mov x0, x21
    bl taken
    LEAVE
; room() -> 2048 free bytes; taken(x0 from room) -> x0, keeps what was written there
room:
    ADR x9, ui_text
    LDV x0, ui_tp
    cmp x0, #0
    csel x0, x9, x0, eq
    MOV32 w10, TEXT_CAP-4096
    add x10, x9, x10
    cmp x0, x10
    csel x0, x9, x0, hi             ; more text than a screen can show: start over
    ret
taken:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _strlen
    ldr x9, [sp, #16]
    add x0, x9, x0
    add x0, x0, #1
    STV x0, ui_tp
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; fmt1(cstr format, cstr a), fmt2(format, a, b), fmt3 -> cstr
fmt1:
    mov w4, #1
    b fmtn
fmt2:
    mov w4, #2
    b fmtn
fmt3:
    mov w4, #3
fmtn:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x1, x2, [sp, #16]
    str x3, [sp, #32]
    stp x0, x4, [sp, #40]
    bl room
    str x0, [sp, #56]
    mov x1, #2048
    ldp x2, x4, [sp, #40]
    add x3, sp, #16
    bl _gui_fmt
    ldr x0, [sp, #56]
    bl taken
    ldp x29, x30, [sp], #64
    ret
; pair(cstr caption, cstr value) -> "caption: value" in the language's own way
pair:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    TR x9, "options.generic_value"
    mov x0, x9
    ldp x1, x2, [sp, #16]
    bl fmt2
    ldp x29, x30, [sp], #32
    ret
; key2(cstr a, cstr b) -> the text of the key a b
key2:
    stp x29, x30, [sp, #-16]!
    bl join
    bl _gui_trd
    ldp x29, x30, [sp], #16
    ret
; has(cstr text, cstr part) -> 1 when text holds part, upper and lower case alike
has:
    ldrb w9, [x1]
    cbz w9, 1f
    stp x29, x30, [sp, #-16]!
    bl _strcasestr
    cmp x0, #0
    cset w0, ne
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #1
    ret
; age_ms() -> x0 ms since the screen opened
age_ms:
    ADR x9, _gui
    ldr x0, [x9, #GU_NOW]
    LDV x9, ui_opened
    subs x0, x0, x9
    csel x0, xzr, x0, lo
    MOV32 w9, 1000000
    udiv x0, x0, x9
    ret
; over() -> w0 1 when a world is behind the screen
over:
    UI w0, UI_FLAGS
    and w0, w0, #UF_WORLD
    ret

; ---------------------------------------------------------------- the stack

; _ui_open() -> 0. Once, after _gui_open and _text_open and before any other call here
FN _ui_open
    ENTER
    ADR x19, ui_made
    ldr w9, [x19]
    cbnz w9, 9f
    mov w9, #1
    str w9, [x19]
    ADR x20, _ui
    ldr x9, [x20, #UI_OPT]
    cbnz x9, 1f
    bl _opt_new
    str x0, [x20, #UI_OPT]
1:  ADR x0, te_search
    ADR x1, tb_search
    mov w2, #128
    mov w7, #1
    bl 5f
    ADR x0, te_name
    ADR x1, tb_name
    mov w2, #128
    mov w7, #1
    bl 5f
    ADR x0, te_addr
    ADR x1, tb_addr
    mov w2, #128
    mov w7, #1
    bl 5f
    ADR x0, te_chat
    ADR x1, tb_chat
    mov w2, #256
    mov w7, #0
    bl 5f
    bl ow_find
    bl hud_open
    GOT x9, _srp_can_ask            ; srvpack.s: here is somebody who asks
    mov w10, #1
    str w10, [x9]
    GOT x9, _work_name_fn
    ADR x10, item_name
    str x10, [x9]
9:  mov w0, #0
    LEAVE
5:  mov w3, #0
    mov w4, #0
    mov w5, #200
    mov w6, #20
    b _textedit_init

; _ui_top() -> w0 SC_* on top, 0 = none. Leaf
FN _ui_top
    LDV w9, st_depth
    ADR x10, st_ids
    cbz w9, 1f
    sub w9, w9, #1
    ldr w0, [x10, w9, uxtw #2]
    ret
1:  mov w0, #0
    ret
; top_def() -> x0 SD*, w1 SC_*
top_def:
    stp x29, x30, [sp, #-16]!
    bl _ui_top
    mov w1, w0
    mov w9, #SD_SIZE
    ADR x10, screens
    umaddl x0, w0, w9, x10
    ldp x29, x30, [sp], #16
    ret
; _ui_paused() -> w0 1 when a single player's world stands still
FN _ui_paused
    stp x29, x30, [sp, #-16]!
    bl top_def
    ldr w9, [x0, #SD_FLAGS]
    UI w10, UI_FLAGS
    ubfx w0, w9, #3, #1
    tst w10, #UF_SERVER
    csel w0, wzr, w0, ne
    ldp x29, x30, [sp], #16
    ret

; _ui_show(w0 SC_*): opens it over the others. _ui_only(w0 SC_*): closes all others first, 0 = just that
FN _ui_only
    ENTER
    mov w19, w0
1:  LDV w20, st_depth               ; containers, chat and options end as with Escape, a connection goes on
    cbz w20, 3f
    LDV w9, ui_closing
    cbnz w9, 2f
    bl top_def
    ldr x9, [x0, #SD_CLOSE]
    cbz x9, 2f
    cmp w1, #SC_CONNECT
    b.eq 2f
    mov w10, #1
    STV w10, ui_closing
    blr x9
    STV wzr, ui_closing
2:  sub w20, w20, #1
    STV w20, st_depth
    b 1b
3:  mov w0, w19
    cbz w0, 4f
    bl _ui_show
    LEAVE
4:  bl fresh
    LEAVE
FN _ui_show
    ADR x9, st_depth
    ldr w10, [x9]
    ADR x11, st_ids
    ADR x12, st_scrolls
    cbz w10, 1f
    sub w13, w10, #1
    LDV w14, ls_scroll
    str w14, [x12, w13, uxtw #2]
    cmp w10, #MAX_STACK
    b.hs fresh
1:  str w0, [x11, w10, uxtw #2]
    add w10, w10, #1
    str w10, [x9]
    STV wzr, ls_scroll
fresh:
    mov w9, #-1
    STV w9, ui_focus
    mov w9, #1
    STV w9, ui_fresh
    STV w9, ui_eat                  ; the key that opened it types nothing
    STV wzr, ui_drag
    STV wzr, ui_clickid
    ADR x9, _gui
    ldr x9, [x9, #GU_NOW]
    STV x9, ui_opened
    ret

; _ui_back(): closes the top screen as Escape does
FN _ui_back
    ENTER
    bl bed_up                       ; who closes the bed's chat gets up; it goes once he is awake
    cbnz w0, 9f
    bl top_def
    cbz w1, 9f
    ldr x9, [x0, #SD_CLOSE]
    cbz x9, 1f
    blr x9
1:  ADR x19, st_depth
    ldr w20, [x19]
    cbz w20, 9f
    sub w20, w20, #1
    str w20, [x19]
    bl fresh
    cbz w20, 2f
    sub w9, w20, #1
    ADR x10, st_scrolls
    ldr w9, [x10, w9, uxtw #2]
    STV w9, ls_scroll
    b 9f
2:  bl over
    cbz w0, 9f
    ACT UA_RESUME
9:  LEAVE

; build(): fills wg_buf for the top screen and keeps the scroll offset in its range
build:
    ENTER
    mov w21, #2                     ; once more when the offset had to change
1:  STV wzr, wg_n
    STV xzr, ui_tp
    mov w9, #33
    STV w9, ls_top
    ADR x9, _gui
    ldp w27, w28, [x9, #GU_W]
    sub w9, w28, #33
    STV w9, ls_bottom
    STV wzr, ls_content
    lsr w26, w27, #1
    add w9, w26, #163
    STV w9, ls_bar
    mov w24, #0
    bl top_def
    ldr x9, [x0, #SD_BUILD]
    ldr w20, [x0, #SD_FLAGS]
    cbz x9, 9f
    stp x20, x21, [sp, #-16]!
    blr x9
    ldp x20, x21, [sp], #16
    tbz w20, #0, 2f
    bl scroll_max
    LDV w9, ls_scroll
    cmp w9, w0
    csel w10, w9, w0, lt
    cmp w10, #0
    csel w10, wzr, w10, lt
    cmp w10, w9
    b.eq 2f
    STV w10, ls_scroll
    subs w21, w21, #1
    b.ne 1b
2:  ADR x19, ui_fresh
    ldr w9, [x19]
    cbz w9, 9f
    str wzr, [x19]
    LDV w10, wg_n
    ADR x11, wg_buf
3:  cbz w10, 9f
    ldp w9, w13, [x11]
    ldr w12, [x11, #WG_ID]
    add x11, x11, #WG_SIZE
    sub w10, w10, #1
    tbnz w13, #3, 3b
    cmp w9, #WK_FIELD
    b.ne 3b
    STV w12, ui_focus
9:  LEAVE
; scroll_max() -> w0. Leaf
scroll_max:
    LDV w0, ls_content
    LDV w9, ls_top
    LDV w10, ls_bottom
    sub w10, w10, w9
    subs w0, w0, w10
    csel w0, wzr, w0, lt
    ret

; find(w0 id) -> x0 WG* or 0. Leaf
find:
    LDV w10, wg_n
    ADR x11, wg_buf
1:  cbz w10, 8f
    ldr w9, [x11, #WG_ID]
    cmp w9, w0
    b.eq 9f
    add x11, x11, #WG_SIZE
    sub w10, w10, #1
    b 1b
8:  mov x11, #0
9:  mov x0, x11
    ret

; under() -> x0 the widget the mouse is on, or 0. Texts and disabled ones do not count for the caller.
under:
    ENTER
    ADR x9, _gui
    ldp w19, w20, [x9, #GU_MX]
    LDV w21, wg_n
    ADR x22, wg_buf
    LDV w23, ls_top
    LDV w24, ls_bottom
    mov x0, #0
1:  cbz w21, 9f
    ldp w9, w10, [x22]
    ldp w11, w12, [x22, #WG_X]
    ldp w13, w14, [x22, #WG_W]
    sub w11, w19, w11
    sub w12, w20, w12
    cmp w9, #WK_CTEXT
    b.eq 2f
    cmp w9, #WK_TEXT
    b.eq 2f
    cmp w9, #WK_HEADER
    b.eq 2f
    cmp w9, #WK_MARK
    b.eq 2f
    cmp w11, w13
    ccmp w12, w14, #2, lo
    b.hs 2f
    tbz w10, #1, 3f
    cmp w20, w23
    b.lt 2f
    cmp w20, w24
    b.ge 2f
3:  mov x0, x22                     ; the last one is on top
2:  add x22, x22, #WG_SIZE
    sub w21, w21, #1
    b 1b
9:  LEAVE

; ---------------------------------------------------------------- drawing

; The title's panorama: six pictures of the asset store, decoded by threads of their own while the title already
; shows, and given back when a world opens. gfx/panorama.rs Faces, Rotation
.set PI_FILE, 0                     ; the PNG, its size
.set PI_PIX, 16                     ; its RGBA, bottom row first
.set PI_W, 24
.set PI_H, 28
.set PI_SIZE, 32
.set PN_MAXSIDE, 4096
.comm _gfx_back, GB_SIZE, 3
.zerofill __DATA,__bss,pn_img,6*PI_SIZE,3
.globl _ui_pano
.zerofill __DATA,__common,_ui_pano,4,2         ; 0 nothing, 1 being decoded, 2 with the renderer
.zerofill __DATA,__bss,pn_left,4,2          ; pictures still being decoded
.zerofill __DATA,__bss,pn_last,8,3          ; GU_NOW of its last turn
.zerofill __DATA,__bss,pn_yaw,4,2           ; f32 degrees
.section __TEXT,__const
pn_order: .byte 1, 3, 5, 4, 0, 2            ; CubeMapTexture.SUFFIXES: +X -X +Y -Y +Z -Z
.p2align 2
pn_grey: .byte 96, 110, 111, 255            ; Faces::load without the pictures
.text
; panorama(w0 1 = no world is behind the screen)
panorama:
    ENTER 64
    mov w19, w0
    LDV w20, _ui_pano
    ADR x21, _gfx_back
    cmp w20, #1
    b.ne 1f
    ADR x9, pn_left
    ldar w9, [x9]
    cbnz w9, 1f
    bl pn_send
    mov w20, #2
    STV w20, _ui_pano
1:  cbz w19, 5f
    cbnz w20, 2f
    bl pn_read
    mov w9, #1
    STV w9, _ui_pano
2:  ADR x9, _gui
    ldr x9, [x9, #GU_NOW]
    ADR x10, pn_last
    ldr x11, [x10]
    str x9, [x10]
    subs x9, x9, x11
    csel x9, x9, xzr, hs
    ucvtf d8, x9
    MOV64 x9, 1000000000
    ucvtf d1, x9
    fdiv d8, d8, d1
    fadd d8, d8, d8                 ; two degrees a second at full speed
    ADR x0, ow_pano
    bl ow_get
    fmul d1, d8, d0
    ADR x9, pn_yaw
    ldr s0, [x9]
    fcvt d0, s0
    fsub d0, d0, d1
    mov x9, #360
    scvtf d1, x9
    bl _fmod
    fcvt s0, d0
    ADR x9, pn_yaw
    str s0, [x9]
    MOV32 w9, 0x3c8efa35            ; pi / 180
    fmov s1, w9
    fmov s2, #10.0
    fmul s0, s0, s1
    fmul s1, s2, s1
    stp s0, s1, [x21, #GB_YAW]
    str xzr, [x21, #GB_YAW+8]       ; two floats: a pair of x would clear what the linker puts behind it
    mov w9, #1
    str w9, [x21, #GB_PANO]
    LEAVE
5:  str wzr, [x21, #GB_PANO]
    cmp w20, #2
    b.ne 9f
    mov x0, #0
    mov w1, #0
    bl _gfx_set_cube
    mov w9, #0
    STV w9, _ui_pano
9:  LEAVE
; pn_read(): reads the files and starts to decode them
pn_read:
    ENTER 112
    str xzr, [sp]
    mov x0, sp
    bl _text_assets
    mov x19, x0
    ADR x9, pn_left
    mov w10, #6
    str w10, [x9]
    ADR x20, pn_img
    mov w21, #0
1:  stp xzr, xzr, [x20, #PI_FILE]
    stp xzr, xzr, [x20, #PI_PIX]
    cbz x19, 2f
    ADR x9, pn_order
    ldrb w9, [x9, w21, uxtw]
    str x9, [sp, #-16]!
    add x0, sp, #32
    mov x1, #80
    CSTR x2, "minecraft/textures/gui/title/background/panorama_%d.png"
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #16
    add x1, x20, #PI_FILE+8
    mov x2, x19
    ldr x3, [sp]
    bl _text_asset
    str x0, [x20, #PI_FILE]
2:  add x0, sp, #8
    mov x1, #0
    ADR x2, pn_job
    mov x3, x20
    bl _pthread_create
    cbnz w0, 3f
    ldr x0, [sp, #8]
    bl _pthread_detach
    b 4f
3:  mov x0, x20
    bl pn_job
4:  add x20, x20, #PI_SIZE
    add w21, w21, #1
    cmp w21, #6
    b.lo 1b
    mov x0, x19
    bl _free
    LEAVE
; pn_job(PI*): decodes one picture and turns it upside down, as CubeMapTexture uploads it. A thread of its own
pn_job:
    ENTER
    mov x19, x0
    ldp x0, x1, [x19, #PI_FILE]
    cbz x0, 9f
    add x2, x19, #PI_W
    add x3, x19, #PI_H
    bl _png_decode_map              ; 42 MB for all six while they are decoded: none of it stays
    str x0, [x19, #PI_PIX]
    mov x20, x0
    ldr x0, [x19, #PI_FILE]
    str xzr, [x19, #PI_FILE]
    bl _free
    cbz x20, 9f
    ldp w9, w10, [x19, #PI_W]
    cbz w10, 9f
    lsl x9, x9, #2
    sub w10, w10, #1
    madd x11, x9, x10, x20          ; last row
1:  cmp x20, x11
    b.hs 9f
    mov x12, #0
2:  ldr w13, [x20, x12]
    ldr w14, [x11, x12]
    str w14, [x20, x12]
    str w13, [x11, x12]
    add x12, x12, #4
    cmp x12, x9
    b.lo 2b
    add x20, x20, x9
    sub x11, x11, x9
    b 1b
9:  ADR x9, pn_left
1:  ldaxr w10, [x9]
    sub w10, w10, #1
    stlxr w11, w10, [x9]
    cbnz w11, 1b
    mov x0, #0
    LEAVE
; pn_send(): six squares of one size go to the renderer, or one colour in place of them
pn_send:
    ENTER 48
    ADR x20, pn_img
    ldr w21, [x20, #PI_W]
    mov w22, #0
    cmp w21, #PN_MAXSIDE
    cset w23, ls                    ; all fit
1:  ldr x9, [x20, #PI_PIX]
    str x9, [sp, w22, uxtw #3]
    ldp w10, w11, [x20, #PI_W]
    cmp x9, #0
    ccmp w10, w21, #0, ne
    ccmp w11, w21, #0, eq
    csel w23, w23, wzr, eq
    add x20, x20, #PI_SIZE
    add w22, w22, #1
    cmp w22, #6
    b.lo 1b
    mov x0, sp
    mov w1, w21
    cbnz w23, 3f
    ADR x9, pn_grey
    sub sp, sp, #48
    stp x9, x9, [sp]
    stp x9, x9, [sp, #16]
    stp x9, x9, [sp, #32]
    mov x0, sp
    mov w1, #1
    bl _gfx_set_cube
    add sp, sp, #48
    b 4f
3:  bl _gfx_set_cube
4:  ADR x20, pn_img
    mov w22, #6
5:  ldr x0, [x20, #PI_PIX]
    str xzr, [x20, #PI_PIX]
    ldp w9, w10, [x20, #PI_W]
    umull x1, w9, w10
    lsl x1, x1, #2
    cbz x0, 6f
    bl _munmap
6:  add x20, x20, #PI_SIZE
    subs w22, w22, #1
    b.ne 5b
    LEAVE
; blur_behind(): what is drawn so far is blurred behind the rest. Screen.extractBlurredBackground, once a frame
blur_behind:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _gfx_back
    ldr w10, [x9, #GB_BLUR]
    cbnz w10, 9f
    ADR x0, ow_blur
    bl ow_get
    cmp w0, #1
    b.lt 9f
    ADR x9, _gui
    ldr x10, [x9, #GU_NEXT]
    ldr x11, [x9, #GU_BASE]
    sub x10, x10, x11
    mov w11, #4*HV_SIZE
    udiv x10, x10, x11
    ADR x9, _gfx_back
    stp w0, w10, [x9, #GB_BLUR]
9:  ldp x29, x30, [sp], #16
    ret

; _ui_draw(): the top screen, between _gui_begin and _gui_end. The HUD is _ui_hud's.
FN _ui_draw
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl pack_poll
    bl lan_poll
    bl own_items
    bl draw_top
    bl over
    cbz w0, 1f
    bl hud_saving                   ; over the open screen too, and with the HUD hidden
1:  mov w0, #AQ_COVER
    bl packs
    ldp x29, x30, [sp], #16
    ret
draw_top:
    ENTER
    bl build
    ADR x9, _gfx_back
    str wzr, [x9, #GB_BLUR]
    bl over
    eor w21, w0, #1
    bl top_def
    mov x19, x0
    cbz w1, 11f
    cmp w1, #SC_LOADING
    b.ne 11f
    ADR x9, _gui                    ; the loading screen stands alone: what the HUD drew is dropped
    ldr x10, [x9, #GU_BASE]
    str x10, [x9, #GU_NEXT]
    LDV w9, ld_reason               ; what a loading world would show is covered; a portal's is not
    cmp w9, #0
    csinc w21, w21, wzr, ne
11: mov w22, w1
    mov w0, w21
    bl panorama
    cbz w22, 9f
    ldr w20, [x19, #SD_FLAGS]
    cmp w22, #SC_LOADING
    b.ne 12f
    LDV w9, ld_reason
    cbnz w9, 1f
12: tbnz w20, #2, 1f
    bl blur_behind
    eor w4, w21, #1
    ADR x9, _gui
    ldp w2, w3, [x9, #GU_W]
    mov w0, #0
    mov w1, #0
    bl _gui_background
1:  bl drag_on
    ldr x9, [x19, #SD_BACK]
    cbz x9, 2f
    blr x9
2:  tbz w20, #0, 3f
    cmp w22, #SC_STATS              ; the statistics have no darker list
    b.eq 21f
    bl over
    mov w2, w0
    LDV w0, ls_top
    LDV w1, ls_bottom
    bl _gui_list
21: bl _gui_push
    ADR x9, _gui
    ldr w2, [x9, #GU_W]
    mov w0, #0
    LDV w1, ls_top
    LDV w3, ls_bottom
    sub w3, w3, w1
    bl _gui_clip
    mov w0, #WF_LIST
    bl draw_widgets
    cmp w22, #SC_STATS
    b.ne 22f
    bl st_draw
22: bl _gui_pop
    bl over
    mov w2, w0
    LDV w0, ls_top
    LDV w1, ls_bottom
    bl _gui_list_edges
    LDV w0, ls_bar
    LDV w1, ls_top
    LDV w2, ls_bottom
    LDV w3, ls_content
    LDV w4, ls_scroll
    bl _gui_scrollbar
3:  mov w0, #0
    bl draw_widgets
    ldr x9, [x19, #SD_OVER]
    cbz x9, 4f
    blr x9
4:  bl under
    cbz x0, 9f
    ldr x0, [x0, #WG_TIP]
    cbz x0, 9f
    bl tip
9:  LEAVE

; tip(cstr): a widget's tooltip, wrapped at 170
tip:
    mov w1, #170
; tip_at(cstr, w1 width)
tip_at:
    ENTER 16*TL_SIZE+16*8
    mov w2, #16
    mov x3, sp
    bl _text_wrap
    mov w20, w0
    mov w19, #0
1:  cmp w19, w20
    b.hs 2f
    mov w9, #TL_SIZE
    mov x10, sp
    umaddl x0, w19, w9, x10
    bl tl_copy
    add x9, sp, #16*TL_SIZE
    str x0, [x9, w19, uxtw #3]
    add w19, w19, #1
    b 1b
2:  add x0, sp, #16*TL_SIZE
    mov w1, w20
    ADR x9, _gui
    ldp w2, w3, [x9, #GU_MX]
    bl _gui_tooltip
    LEAVE

; tl_copy(const TL*) -> cstr of that line by itself
tl_copy:
    ENTER
    mov x21, x0
    bl room
    mov x22, x0
    mov x1, x0
    mov x0, x21
    bl _text_codes                  ; a color goes on in the next line
    ldr x1, [x21, #TL_PTR]
    ldr w2, [x21, #TL_LEN]
    mov w9, #2000
    cmp w2, w9
    csel w2, w9, w2, hi
    strb wzr, [x0, x2]
    bl _memcpy
    mov x0, x22
    bl taken
    LEAVE

; draw_widgets(w0 WF_LIST or 0): those inside the list, or the others
draw_widgets:
    ENTER
    mov w25, w0
    LDV w20, wg_n
    ADR x19, wg_buf
    bl under
    mov x21, x0
    LDV w22, ui_focus
1:  cbz w20, 9f
    ldp w9, w23, [x19]
    and w10, w23, #WF_LIST
    cmp w10, w25
    b.ne 8f
    ldp w1, w2, [x19, #WG_X]        ; for every kind: x0 label, w1 x, w2 y, w3 w, w4 h, w24 state
    ldp w3, w4, [x19, #WG_W]
    ldr x0, [x19, #WG_LABEL]
    ldr w5, [x19, #WG_ID]
    mov w24, #0
    tbnz w23, #0, 2f
    mov w24, #1
    cmp x19, x21
    ccmp w5, w22, #4, ne
    b.ne 2f
    mov w24, #2
    cmn w5, #1
    b.ne 2f
    mov w24, #1
2:  adr x10, 7f
    cmp w9, #WK_LAN
    b.hi 8f
    ldrh w11, [x10, w9, uxtw #1]
    add x10, x10, x11
    br x10
7:  .short 8f-7b, 10f-7b, 11f-7b, 12f-7b, 13f-7b, 14f-7b, 15f-7b, 16f-7b, 17f-7b, 18f-7b, 19f-7b, 20f-7b, 8f-7b, 21f-7b, 22f-7b
    .p2align 2
10: mov w5, w24
    bl _gui_button
    b 8f
11: ldr s0, [x19, #WG_VAL]
    mov w5, w24
    bl _gui_slider
    b 8f
12: ldr w3, [x19, #WG_COLOR]
    mov w4, #TF_SHADOW
    bl _text_center
    b 8f
13: ldr w3, [x19, #WG_COLOR]
    mov w4, #TF_SHADOW
    bl _text_draw
    b 8f
14: mov x24, x0                     ; field
    bl _textedit_place
    ldr w9, [x19, #WG_ID]
    cmp w9, w22
    cset w1, eq
    mov x0, x24
    bl _textedit_draw
    b 8f
15: mov w5, w24                     ; icon
    CSTR x0, ""
    bl _gui_button
    ldr x0, [x19, #WG_LABEL]
    bl _gui_texd
    bl _gui_size
    mov w3, w1
    mov w4, w2
    ldp w1, w2, [x19, #WG_X]
    mov w9, #20
    sub w10, w9, w3
    add w1, w1, w10, asr #1
    sub w10, w9, w4
    add w2, w2, w10, asr #1
    mov w5, #-1
    tst w23, #WF_OFF
    MOV32 w9, 0x80ffffff
    csel w5, w9, w5, ne
    bl _gui_sprite
    b 8f
16: add w2, w2, #4                  ; header
    mov w3, #-1
    mov w4, #TF_SHADOW|TF_BOLD|TF_UNDER
    bl _text_center
    b 8f
17: mov x0, x19
    mov w1, w24
    bl draw_tab
    b 8f
18: mov x0, x19
    bl draw_world
    b 8f
19: mov x0, x19
    bl draw_server
    b 8f
20: mov w0, w1
    mov w1, w2
    mov w2, w3
    mov w3, w4
    ldr w4, [x19, #WG_COLOR]
    bl _gui_fill
    b 8f
21: mov x0, x19
    bl draw_row
    b 8f
22: mov x0, x19
    bl draw_lan
8:  add x19, x19, #WG_SIZE
    sub w20, w20, #1
    b 1b
9:  LEAVE

; drag_on(): what is held follows the mouse
drag_on:
    ENTER
    LDV w0, ui_drag
    cbz w0, 9f
    ADR x19, _gui
    cmn w0, #1
    b.ne 2f
    bl bar_at
    LDV w9, ui_grip
    ldr w10, [x19, #GU_MY]
    sub w10, w10, w9                ; where the handle's top should be
    LDV w11, ls_top
    sub w10, w10, w11
    LDV w12, ls_bottom
    sub w12, w12, w11
    subs w12, w12, w0               ; room to move
    b.le 9f
    cmp w10, #0
    csel w10, wzr, w10, lt
    cmp w10, w12
    csel w10, w12, w10, gt
    mov w20, w10
    mov w21, w12
    bl scroll_max
    mul w0, w0, w20
    add w0, w0, w21, lsr #1
    udiv w0, w0, w21
    STV w0, ls_scroll
    bl build
    b 9f
2:  sub w0, w0, #1
    bl find
    cbz x0, 9f
    mov x20, x0
    ldr w9, [x20, #WG_KIND]
    ldr w1, [x19, #GU_MX]
    cmp w9, #WK_FIELD
    b.ne 3f
    ldr x0, [x20, #WG_LABEL]
    mov w2, #1
    bl _textedit_click
    b 9f
3:  mov x0, x20
    bl slide_to
9:  LEAVE
; bar_at() -> w0 height of the scrollbar's handle, w1 its y; 0 without one
bar_at:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    LDV w19, ls_top
    LDV w0, ls_bottom
    sub w0, w0, w19
    mov w20, w0
    LDV w1, ls_content
    bl _gui_bar
    cbz w0, 9f
    sub w20, w20, w0
    mov w10, w0
    LDV w9, ls_content
    LDV w11, ls_bottom
    sub w11, w11, w19
    sub w9, w9, w11
    LDV w1, ls_scroll
    mul w1, w1, w20
    udiv w1, w1, w9
    add w1, w1, w19
    mov w0, w10
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; slide_to(WG* slider): its value from the mouse. value = (x - (left + 4)) / (width - 8)
slide_to:
    ldp w9, w10, [x0, #WG_X]
    ldr w10, [x0, #WG_W]
    ADR x11, _gui
    ldr w11, [x11, #GU_MX]
    add w9, w9, #4
    sub w11, w11, w9
    sub w10, w10, #8
    scvtf s0, w11
    scvtf s1, w10
    fdiv s0, s0, s1
    fmov s1, #1.0
    fmin s0, s0, s1
    movi d1, #0
    fmax s0, s0, s1
    ldr w0, [x0, #WG_ID]
    b slid                          ; options

; ---------------------------------------------------------------- events

; _ui_mouse(w0 button 0 left 1 right 2 middle, w1 1 down 0 up, w2 MOD_*, w3 x, w4 y in drawable pixels)
; -> w0 1 when a screen took it
FN _ui_mouse
    ENTER
    mov w19, w0
    mov w20, w1
    STV w2, ui_mods
    ADR x21, _gui
    stp w3, w4, [sp, #-16]!
    bl _rl_state                    ; packs are being read: only what is held is let go
    ldp w3, w4, [sp], #16
    cmp w0, #0
    ccmp w20, #0, #4, ne
    b.ne 98f
    ldr s2, [x21, #GU_SCALE]
    scvtf s0, w3
    scvtf s1, w4
    fdiv s0, s0, s2
    fdiv s1, s1, s2
    fcvtzs w3, s0
    fcvtzs w4, s1
    stp w3, w4, [x21, #GU_MX]
    bl build
    bl top_def
    cbz w1, 99f
    mov x22, x0
    LDV w9, key_wait                ; a key binding waits: any button is its new key
    cbz w9, 1f
    cbz w20, 98f
    add w0, w19, #256
    bl key_bound
    b 98f
1:  cbz w20, 60f
    ldr w9, [x22, #SD_FLAGS]
    tbz w9, #4, 2f
    mov w0, w19
    bl slot_down
    cbnz w0, 98f
2:  cbnz w19, 98f
    bl _ui_top
    cmp w0, #SC_CHAT
    b.ne 21f
    bl under                        ; Leave Bed comes before what lies under it
    cbz x0, 20f
    ldr w9, [x0, #WG_ID]
    cmp w9, #ID_BED
    b.eq 21f
20: mov w0, #SG_DOWN
    bl sugg
    cbnz w0, 98f
21: ldr w9, [x22, #SD_FLAGS]
    tbz w9, #0, 3f
    bl bar_at                       ; the scrollbar, 6 wide
    cbz w0, 3f
    ldp w9, w10, [x21, #GU_MX]
    LDV w11, ls_bar
    sub w9, w9, w11
    cmp w9, #6
    b.hs 3f
    LDV w11, ls_top
    cmp w10, w11
    b.lt 3f
    LDV w11, ls_bottom
    cmp w10, w11
    b.ge 3f
    sub w9, w10, w1                 ; on the handle: hold it there, else by its middle
    cmp w9, w0
    lsr w0, w0, #1
    csel w9, w9, w0, lo
    STV w9, ui_grip
    mov w9, #-1
    STV w9, ui_drag
    b 98f
3:  bl under
    mov w9, #-1
    STV w9, ui_focus
    cbnz x0, 31f
    bl _ui_top
    cmp w0, #SC_CHAT
    b.ne 32f
    bl chat_click
    b 98f
32: cmp w0, #SC_BOOK
    b.eq 321f
    cmp w0, #SC_READ
    b.ne 33f
321:
    bl read_click
    b 98f
33: mov w9, w0
    mov w0, #AQ_DOWN
    cmp w9, #SC_ADV
    b.ne 34f
    bl adv
    b 98f
34: cmp w9, #SC_BOOKEDIT
    b.ne 341f
    bl bk_click
    b 98f
341: cmp w9, #SC_SIGN
    b.ne 35f
    bl sign_click
    b 98f
35: cmp w9, #SC_PACKS
    b.ne 98f
    bl packs
    b 98f
31: mov x23, x0
    ldp w9, w10, [x23]
    tbnz w10, #0, 98f
    ldr w24, [x23, #WG_ID]
    ldr x12, [x21, #GU_NOW]         ; double click: the same widget within 250 ms
    LDV x11, ui_clicked
    STV x12, ui_clicked
    sub x12, x12, x11
    MOV32 w11, 250000000
    cmp x12, x11
    LDV w11, ui_clickid
    ccmp w11, w24, #0, lo
    cset w25, eq
    STV w24, ui_clickid
    cmp w9, #WK_FIELD
    b.ne 4f
    STV w24, ui_focus
    add w9, w24, #1
    STV w9, ui_drag
    ldr x0, [x23, #WG_LABEL]
    ldr w1, [x21, #GU_MX]
    LDV w2, ui_mods
    and w2, w2, #MOD_SHIFT
    cmp w25, #0
    mov w10, #2
    csel w2, w10, w2, ne
    bl _textedit_click
    bl _ui_top
    cmp w0, #SC_LANG
    b.ne 98f
    STV wzr, ls_scroll              ; its list starts again at the top
    b 98f
4:  STV w24, ui_focus
    cmp w9, #WK_SLIDER
    b.ne 5f
    add w9, w24, #1
    STV w9, ui_drag
    mov x0, x23
    bl slide_to
    b 98f
5:  mov w0, w24
    mov w1, w25
    bl press
    b 98f
60: ldr w9, [x22, #SD_FLAGS]        ; up
    tbz w9, #4, 61f
    mov w0, w19
    bl slot_up
61: cbnz w19, 62f
    bl _ui_top
    mov w9, w0
    mov w0, #AQ_UP
    cmp w9, #SC_ADV
    b.ne 63f
    bl adv
63: cmp w9, #SC_PACKS
    b.ne 62f
    bl packs
62: LDV w0, ui_drag
    cbz w0, 98f
    STV wzr, ui_drag
    cmp w0, #0
    b.lt 98f
    sub w0, w0, #1
    bl find
    cbz x0, 98f
    ldr w9, [x0, #WG_KIND]
    cmp w9, #WK_SLIDER
    b.ne 98f
    ACT UA_CLICK
98: mov w0, #1
    LEAVE
99: mov w0, #0
    LEAVE

; press(w0 id, w1 1 = second click of a double click): sound, then the screen's own function. Rows of a
; list are silent.
press:
    ENTER
    mov w19, w0
    mov w20, w1
    bl find
    cbz x0, 9f
    ldp w9, w10, [x0]
    tbnz w10, #0, 9f
    cmp w9, #WK_WORLD
    b.eq 1f
    cmp w9, #WK_SERVER
    b.eq 1f
    cmp w9, #WK_LAN
    b.eq 1f
    cmp w9, #WK_ROW
    b.eq 1f
    ACT UA_CLICK
1:  cmp w19, #1000                  ; option rows work the same on every screen
    b.lo 2f
    cmp w19, #2000
    b.hs 2f
    LDV w1, ui_mods
    mov w0, w19
    bl cycled
    b 9f
2:  bl top_def
    ldr x9, [x0, #SD_ACT]
    cbz x9, 9f
    mov w0, w19
    mov w1, w20
    blr x9
9:  LEAVE

; _ui_scroll(s0 lines, up positive) -> w0 1 when a screen took it
FN _ui_scroll
    ENTER
    fmov s8, s0
    bl _rl_state
    cbnz w0, 9f
    bl build
    bl top_def
    cbz w1, 99f
    mov x19, x0
    cmp w1, #SC_CREATIVE
    b.eq 2f
    cmp w1, #SC_CHAT
    b.eq 3f
    cmp w1, #SC_CONTAINER
    b.eq 4f
    cmp w1, #SC_ADV
    b.eq 5f
    cmp w1, #SC_PACKS
    b.eq 6f
    ldr w9, [x19, #SD_FLAGS]
    tbz w9, #0, 9f
    LDV w9, ls_scroll               ; OptionsUi::scroll, the lists of worlds and servers: 18
    FT s1, w10, 0x41900000
    cmp w1, #SC_STATS
    b.ne 11f
    LDV w10, st_tab                 ; 7, 11, 18
    ADR x11, st_rowh
    ldrb w10, [x11, w10, uxtw]
    lsr w10, w10, #1
    b 12f
12: scvtf s1, w10
11: fmul s0, s8, s1
    fcvtas w10, s0
    sub w9, w9, w10
    STV w9, ls_scroll
    bl build
    b 9f
2:  bl bdl_wheel
    cbnz w0, 9f
    fmov s0, s8
    bl cr_wheel
    b 9f
3:  mov w0, #SG_SCROLL
    fmov s0, s8
    bl sugg
    cbnz w0, 9f
    fmov s0, s8
    bl chat_wheel
    b 9f
4:  bl bdl_wheel
    cbnz w0, 9f
    fmov s0, s8
    bl wk_wheel
    b 9f
5:  mov w0, #AQ_WHEEL
    fmov s0, s8
    bl adv
    b 9f
6:  mov w0, #AQ_WHEEL
    fmov s0, s8
    bl packs
9:  mov w0, #1
    LEAVE
99: mov w0, #0
    LEAVE

; field() -> x0 the TE* that has the focus, or 0; w1 its id
field:
    stp x29, x30, [sp, #-16]!
    LDV w0, ui_focus
    cmn w0, #1
    b.eq 8f
    bl find
    cbz x0, 9f
    ldr w9, [x0, #WG_KIND]
    ldr w1, [x0, #WG_ID]
    ldr x0, [x0, #WG_LABEL]
    cmp w9, #WK_FIELD
    b.eq 9f
8:  mov x0, #0
9:  ldp x29, x30, [sp], #16
    ret

; _ui_text_focus() -> w0 not 0 while _ui_char would give a character to a field: only then may an input method compose
; (ime.s, Horizon's text_field_focused). Asked once a picture, after its events: the character of the key that opened a
; screen is gone by then, and what is composed next comes without a key of its own
FN _ui_text_focus
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    STV wzr, ui_eat
    LDV w9, key_wait
    cbnz w9, 8f
    bl _rl_state
    cbnz w0, 8f
    bl build
    bl _ui_top
    cmp w0, #SC_SIGN
    b.eq 7f
    cmp w0, #SC_BOOKEDIT
    b.eq 7f
    bl field
    cmp x0, #0
    cset w0, ne
    b 9f
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #16
    ret

; _ui_char(w0 code point) -> w0 1 when a text field took it
FN _ui_char
    ENTER
    mov w19, w0
    LDV w9, key_wait
    LDV w10, ui_eat
    orr w9, w9, w10
    cbnz w9, 9f
    bl _rl_state
    cbnz w0, 9f
    bl build
    bl _ui_top
    cmp w0, #SC_SIGN
    b.ne 1f
    mov w0, w19
    bl sign_char
    mov w0, #1
    b 9f
1:  cmp w0, #SC_BOOKEDIT
    b.ne 11f
    mov w0, w19
    bl bk_char
    mov w0, #1
    b 9f
11: bl field
    mov w9, w1
    mov x10, x0
    mov w0, #0
    cbz x10, 9f
    mov x0, x10
    mov w20, w9
    mov w1, w19
    bl _textedit_char
    mov w0, w20
    bl edited
    mov w0, #1
9:  LEAVE

; edited(w0 field id): its text changed
edited:
    ENTER
    mov w19, w0
    bl _ui_top
    cmp w0, #SC_CREATIVE
    b.ne 1f
    bl cr_filter
    b 9f
1:  cmp w0, #SC_CHAT
    b.ne 2f
    mov w0, #SG_EDITED
    bl sugg
    b 9f
2:  STV wzr, ls_scroll
    cmp w0, #SC_CONTAINER
    b.ne 9f
    cmp w19, #ID_ANVIL
    b.ne 3f
    bl named_now
    b 9f
3:  mov w0, #BO_EDITED
    bl book
9:  LEAVE

; _ui_key(w0 virtual key, w1 MOD_*) -> w0 1 when a screen took it. For key down and its repeats
FN _ui_key
    ENTER
    mov w19, w0
    mov w20, w1
    STV w1, ui_mods
    STV wzr, ui_eat
    bl _rl_state
    cbnz w0, 98f
    bl build
    bl top_def
    cbz w1, 99f
    mov x21, x0
    LDV w9, key_wait
    cbz w9, 1f
    mov w0, w19
    bl key_bound
    b 98f
1:  bl _ui_top
    cmp w0, #SC_CHAT                ; its list comes first
    b.ne 11f
    mov w0, #SG_KEY
    mov w1, w19
    mov w2, w20
    bl sugg
    cbnz w0, 98f
11: cmp w19, #VK_ESC
    b.ne 2f
    ldr w9, [x21, #SD_FLAGS]
    tbnz w9, #1, 98f
    mov w0, #BO_ESC
    bl book
    cbnz w0, 98f
    bl _ui_back
    b 98f
2:  ldr x9, [x21, #SD_KEY]
    cbz x9, 3f
    mov w0, w19
    mov w1, w20
    blr x9
    cbnz w0, 98f
3:  bl field
    cbz x0, 4f
    mov w22, w1
    mov w1, w19
    mov w2, w20
    bl _textedit_key
    cbz w0, 4f
    cmp w0, #2
    b.ne 98f
    mov w0, w22
    bl edited
    b 98f
4:  cmp w19, #VK_TAB
    b.ne 5f
    and w0, w20, #MOD_SHIFT
    bl next_focus
    b 98f
5:  LDV w0, ui_focus
    cmn w0, #1
    b.eq 7f
    bl find
    cbz x0, 7f
    mov x22, x0
    ldr w9, [x22, #WG_KIND]
    cmp w9, #WK_SLIDER
    b.eq 6f
    cmp w9, #WK_FIELD
    b.eq 7f
    cmp w19, #VK_RETURN
    b.eq 8f
    cmp w19, #VK_ENTER
    b.eq 8f
    cmp w19, #VK_SPACE
    b.ne 7f
8:  ldr w0, [x22, #WG_ID]
    mov w1, #0
    bl press
    b 98f
6:  mov w1, #-1
    cmp w19, #VK_LEFT
    b.eq 61f
    mov w1, #1
    cmp w19, #VK_RIGHT
    b.ne 7f
61: ldr w0, [x22, #WG_ID]
    ldr s0, [x22, #WG_VAL]
    ldr w2, [x22, #WG_W]
    bl nudged
    b 98f
7:  ldr w9, [x21, #SD_FLAGS]        ; keys of a list
    tbz w9, #0, 98f
    LDV w10, ls_scroll
    LDV w11, ls_bottom
    LDV w12, ls_top
    sub w11, w11, w12
    cmp w19, #VK_PGDN
    b.ne 71f
    add w10, w10, w11
    b 72f
71: cmp w19, #VK_PGUP
    b.ne 98f
    sub w10, w10, w11
72: STV w10, ls_scroll
    bl build
98: mov w0, #1
    LEAVE
99: mov w0, #0
    LEAVE

; next_focus(w0 1 = backwards)
next_focus:
    ENTER
    cmp w0, #0
    mov w9, #1
    mov w10, #-1
    csel w19, w10, w9, ne
    LDV w20, wg_n
    cbz w20, 9f
    LDV w0, ui_focus
    mov w21, #-1
    cmn w0, #1
    b.eq 1f
    bl find
    cbz x0, 1f
    ADR x9, wg_buf
    sub x9, x0, x9
    lsr x21, x9, #6
1:  cmp w21, #0
    b.ge 2f
    cmp w19, #0
    csel w21, w20, w21, lt
2:  mov w22, w20
3:  cbz w22, 9f
    sub w22, w22, #1
    add w21, w21, w19
    cmp w21, w20
    csel w21, wzr, w21, ge
    sub w9, w20, #1
    cmp w21, #0
    csel w21, w9, w21, lt
    ADR x9, wg_buf
    add x9, x9, x21, lsl #6
    ldp w10, w11, [x9]
    ldr w12, [x9, #WG_ID]
    tbnz w11, #0, 3b
    cmn w12, #1
    b.eq 3b
    STV w12, ui_focus
9:  LEAVE

; ---------------------------------------------------------------- options

; one row of a table: cstr key, number
.macro ROW key, n
    PSTRC "\key"
    .quad \n
.endm
.macro PSTRC text
    .section __TEXT,__cstring,cstring_literals
Lpstrc\@: .asciz "\text"
    .section __DATA,__const
    .quad Lpstrc\@
.endm
; BTNR: BTN with the id in a register
.macro BTNR id, key, xr, xo, yr, yo, w, flags=0
    TR x2, "\key"
    ADDW WK_BUTTON, \id, \xr, \xo, \yr, \yo, #\w, #20, \flags
.endm

; OW: how an option is shown
.set OW_NAME, 0                     ; cstr in options.txt
.set OW_CAP, 8                      ; cstr caption key
.set OW_VALS, 16                    ; cstr[] value keys, or 0
.set OW_TYPE, 24                    ; u8 OT_*
.set OW_FMT, 25                     ; u8 OF_*
.set OW_FLAGS, 26                   ; u8 1 = greyed out: nothing reads it yet
.set OW_LO, 28                      ; i32
.set OW_HI, 32
.set OW_K, 36                       ; i32 divisor of OT_STEP
.set OW_IDX, 40                     ; i32 from _opt_find
.set OW_SIZE, 48
.set OT_BOOL, 0
.set OT_ENUM, 1                     ; 0..HI
.set OT_INT, 2                      ; slider LO..HI
.set OT_UNIT, 3                     ; slider 0..1
.set OT_SQ, 4                       ; slider, stored squared
.set OT_STEP, 5                     ; slider LO..HI, stored divided by K
.set OT_WHEEL, 6
.set OT_GUISCALE, 7
.set OT_PRESET, 8                   ; slider over an enum
.set OF_PLAIN, 0
.set OF_PCT, 1
.set OF_PCTOFF, 2                   ; 0 is off
.set OF_CHUNKS, 3
.set OF_FOV, 4
.set OF_SENS, 5
.set OF_GAMMA, 6
.set OF_FPS, 7
.set OF_BIOME, 8
.set OF_ANISO, 9
.set OF_MIP, 10                     ; 0 is off
.set OF_BLOCKS, 11
.set OF_FADE, 12
.set OF_CHATPCT, 13
.set OF_CHATW, 14
.set OF_CHATH, 15
.set OF_NUM2, 16
.set OF_SECS, 17
.set OF_SPRINT, 18

.macro PSTR text
    .section __TEXT,__cstring,cstring_literals
Lpstr\@: .asciz "\text"
    .section __DATA,__data
    .quad Lpstr\@
.endm
.macro OW label, name, cap, type, fmt=0, lo=0, hi=0, k=0, vals=0, flags=0
    .section __DATA,__data
    .p2align 3
ow_\label:
    PSTR "\name"
    PSTR "\cap"
    .quad \vals
    .byte \type, \fmt, \flags, 0
    .long \lo, \hi, \k, 0, 0
.endm
.macro VALS label, list:vararg
    .section __DATA,__data
    .p2align 3
\label:
    .irp v, \list
    PSTR \v
    .endr
.endm
VALS v_guns, "options.graphicsApi.default", "options.graphicsApi.opengl", "options.graphicsApi.vulkanNonExperimental"
VALS v_filter, "options.textureFiltering.none", "options.textureFiltering.rgss", "options.textureFiltering.anisotropic"
VALS v_clouds, "options.off", "options.clouds.fast", "options.clouds.fancy"
VALS v_parts, "options.particles.all", "options.particles.decreased", "options.particles.minimal"
VALS v_attack, "options.off", "options.attack.crosshair", "options.attack.hotbar"
VALS v_inact, "options.inactivityFpsLimit.minimized", "options.inactivityFpsLimit.afk"
VALS v_builder, "options.prioritizeChunkUpdates.none", "options.prioritizeChunkUpdates.byPlayer", "options.prioritizeChunkUpdates.nearby"
VALS v_hold, "options.key.hold", "options.key.toggle"
VALS v_hand, "options.mainHand.left", "options.mainHand.right"
VALS v_toast, "options.musicToast.never", "options.musicToast.pauseMenu", "options.musicToast.pauseMenuAndToast"
VALS v_freq, "options.music_frequency.default", "options.music_frequency.frequent", "options.music_frequency.constant"
VALS v_vis, "options.chat.visibility.full", "options.chat.visibility.system", "options.chat.visibility.hidden"
VALS v_preset, "options.graphics.fast", "options.graphics.fancy", "options.graphics.fabulous", "options.graphics.custom"
VALS v_onlychat, "options.accessibility.text_background.everywhere", "options.accessibility.text_background.chat"
VALS v_narr, "options.narrator.off", "options.narrator.all", "options.narrator.chat", "options.narrator.system"

.section __DATA,__data
.p2align 3
ow_first:
OW fov, "fov", "options.fov", OT_INT, OF_FOV, 30, 110
OW maxfps, "maxFps", "options.framerateLimit", OT_INT, OF_FPS, 1, 26, 10
OW vsync, "enableVsync", "options.vsync", OT_BOOL
OW inact, "inactivityFpsLimit", "options.inactivityFpsLimit", OT_ENUM, 0, 0, 1, 0, v_inact
OW guiscale, "guiScale", "options.guiScale", OT_GUISCALE
OW fullscreen, "fullscreen", "options.fullscreen", OT_BOOL
OW exclusive, "exclusiveFullscreen", "options.exclusiveFullscreen", OT_BOOL, 0, 0, 0, 0, 0, 1
OW gamma, "gamma", "options.gamma", OT_UNIT, OF_GAMMA
OW backend, "preferredGraphicsBackend", "options.graphicsApi", OT_ENUM, 0, 0, 2, 0, v_guns, 1
OW preset, "graphicsPreset", "options.graphics.preset", OT_PRESET, 0, 0, 3, 0, v_preset
OW biome, "biomeBlendRadius", "options.biomeBlendRadius", OT_INT, OF_BIOME, 0, 7
OW render, "renderDistance", "options.renderDistance", OT_INT, OF_CHUNKS, 2, 24
OW builder, "prioritizeChunkUpdates", "options.prioritizeChunkUpdates", OT_ENUM, 0, 0, 2, 0, v_builder, 1
OW simul, "simulationDistance", "options.simulationDistance", OT_INT, OF_CHUNKS, 5, 32
OW ao, "ao", "options.ao", OT_BOOL
OW clouds, "renderClouds", "options.renderClouds", OT_ENUM, 0, 0, 2, 0, v_clouds
OW parts, "particles", "options.particles", OT_ENUM, 0, 0, 2, 0, v_parts
OW mip, "mipmapLevels", "options.mipmapLevels", OT_INT, OF_MIP, 0, 4
OW shadows, "entityShadows", "options.entityShadows", OT_BOOL
OW entdist, "entityDistanceScaling", "options.entityDistanceScaling", OT_STEP, OF_PCT, 2, 20, 4
OW blur, "menuBackgroundBlurriness", "options.accessibility.menu_background_blurriness", OT_INT, OF_MIP, 0, 10
OW cloudrange, "cloudRange", "options.renderCloudsDistance", OT_INT, OF_CHUNKS, 2, 128
OW cutout, "cutoutLeaves", "options.cutoutLeaves", OT_BOOL
OW transp, "improvedTransparency", "options.improvedTransparency", OT_BOOL
OW filter, "textureFiltering", "options.textureFiltering", OT_ENUM, 0, 0, 2, 0, v_filter
OW aniso, "maxAnisotropyBit", "options.maxAnisotropy", OT_INT, OF_ANISO, 1, 3
OW weather, "weatherRadius", "options.weatherRadius", OT_INT, OF_BLOCKS, 3, 10
OW autosave, "showAutosaveIndicator", "options.autosaveIndicator", OT_BOOL
OW vignette, "vignette", "options.vignette", OT_BOOL
OW attack, "attackIndicator", "options.attackIndicator", OT_ENUM, 0, 0, 2, 0, v_attack
OW fade, "chunkSectionFadeInTime", "options.chunkFade", OT_STEP, OF_FADE, 0, 40, 20
OW master, "soundCategory_master", "soundCategory.master", OT_UNIT, OF_PCTOFF
OW music, "soundCategory_music", "soundCategory.music", OT_UNIT, OF_PCTOFF
OW record, "soundCategory_record", "soundCategory.record", OT_UNIT, OF_PCTOFF
OW sweather, "soundCategory_weather", "soundCategory.weather", OT_UNIT, OF_PCTOFF
OW sblock, "soundCategory_block", "soundCategory.block", OT_UNIT, OF_PCTOFF
OW hostile, "soundCategory_hostile", "soundCategory.hostile", OT_UNIT, OF_PCTOFF
OW neutral, "soundCategory_neutral", "soundCategory.neutral", OT_UNIT, OF_PCTOFF
OW players, "soundCategory_player", "soundCategory.player", OT_UNIT, OF_PCTOFF
OW ambient, "soundCategory_ambient", "soundCategory.ambient", OT_UNIT, OF_PCTOFF
OW voice, "soundCategory_voice", "soundCategory.voice", OT_UNIT, OF_PCTOFF
OW sui, "soundCategory_ui", "soundCategory.ui", OT_UNIT, OF_PCTOFF
OW subs, "showSubtitles", "options.showSubtitles", OT_BOOL
OW direct, "directionalAudio", "options.directionalAudio", OT_BOOL
OW freq, "musicFrequency", "options.music_frequency", OT_ENUM, 0, 0, 2, 0, v_freq
OW toast, "musicToast", "options.musicToast", OT_ENUM, 0, 0, 2, 0, v_toast
OW crouch, "toggleCrouch", "key.sneak", OT_ENUM, 0, 0, 1, 0, v_hold
OW sprint, "toggleSprint", "key.sprint", OT_ENUM, 0, 0, 1, 0, v_hold
OW tattack, "toggleAttack", "key.attack", OT_ENUM, 0, 0, 1, 0, v_hold
OW tuse, "toggleUse", "key.use", OT_ENUM, 0, 0, 1, 0, v_hold
OW autojump, "autoJump", "options.autoJump", OT_BOOL
OW sprintwin, "sprintWindow", "options.sprintWindow", OT_INT, OF_SPRINT, 0, 10
OW quits, "quitShortcuts", "options.quitShortcuts", OT_BOOL
OW ctrlclick, "ctrlClickEmulatesRightClick", "options.ctrlClickEmulatesRightClick", OT_BOOL
OW opitems, "operatorItemsTab", "options.operatorItemsTab", OT_BOOL
OW sens, "mouseSensitivity", "options.sensitivity", OT_UNIT, OF_SENS
OW wheel, "mouseWheelSensitivity", "options.mouseWheelSensitivity", OT_WHEEL, OF_NUM2
OW discrete, "discrete_mouse_scroll", "options.discrete_mouse_scroll", OT_BOOL
OW invx, "invertXMouse", "options.invertMouseX", OT_BOOL
OW invy, "invertYMouse", "options.invertMouseY", OT_BOOL
OW cursor, "allowCursorChanges", "options.allowCursorChanges", OT_BOOL
OW chatvis, "chatVisibility", "options.chat.visibility", OT_ENUM, 0, 0, 2, 0, v_vis
OW chatcol, "chatColors", "options.chat.color", OT_BOOL
OW chatlinks, "chatLinks", "options.chat.links", OT_BOOL
OW chatprompt, "chatLinksPrompt", "options.chat.links.prompt", OT_BOOL
OW chatop, "chatOpacity", "options.chat.opacity", OT_UNIT, OF_CHATPCT
OW textbg, "textBackgroundOpacity", "options.accessibility.text_background_opacity", OT_UNIT, OF_PCT
OW chatscale, "chatScale", "options.chat.scale", OT_UNIT, OF_PCTOFF
OW chatspace, "chatLineSpacing", "options.chat.line_spacing", OT_UNIT, OF_PCT
OW chatwidth, "chatWidth", "options.chat.width", OT_UNIT, OF_CHATW
OW chathf, "chatHeightFocused", "options.chat.height.focused", OT_UNIT, OF_CHATH
OW chathu, "chatHeightUnfocused", "options.chat.height.unfocused", OT_UNIT, OF_CHATH
OW narrator, "narrator", "options.narrator", OT_ENUM, 0, 0, 3, 0, v_narr, 1
OW suggest, "autoSuggestions", "options.autoSuggestCommands", OT_BOOL
OW hidenames, "hideMatchedNames", "options.hideMatchedNames", OT_BOOL
OW reduced, "reducedDebugInfo", "options.reducedDebugInfo", OT_BOOL
OW secure, "onlyShowSecureChat", "options.onlyShowSecureChat", OT_BOOL, 0, 0, 0, 0, 0, 1
OW drafts, "saveChatDrafts", "options.chat.drafts", OT_BOOL
OW contrast, "highContrast", "options.accessibility.high_contrast", OT_BOOL
OW bgchat, "backgroundForChatOnly", "options.accessibility.text_background", OT_ENUM, 0, 0, 1, 0, v_onlychat
OW notif, "notificationDisplayTime", "options.notifications.display_time", OT_STEP, OF_SECS, 5, 100, 10
OW bob, "bobView", "options.viewBobbing", OT_BOOL
OW distort, "screenEffectScale", "options.screenEffectScale", OT_UNIT, OF_PCTOFF
OW fovfx, "fovEffectScale", "options.fovEffectScale", OT_SQ, OF_PCTOFF
OW dark, "darknessEffectScale", "options.darknessEffectScale", OT_SQ, OF_PCTOFF
OW tilt, "damageTiltStrength", "options.damageTiltStrength", OT_UNIT, OF_PCTOFF
OW glints, "glintSpeed", "options.glintSpeed", OT_UNIT, OF_PCTOFF
OW glinta, "glintStrength", "options.glintStrength", OT_UNIT, OF_PCTOFF
OW flash, "hideLightningFlashes", "options.hideLightningFlashes", OT_BOOL
OW mono, "darkMojangStudiosBackground", "options.darkMojangStudiosBackgroundColor", OT_BOOL
OW pano, "panoramaScrollSpeed", "options.accessibility.panorama_speed", OT_UNIT, OF_PCT
OW splash, "hideSplashTexts", "options.hideSplashTexts", OT_BOOL
OW minecart, "rotateWithMinecart", "options.rotateWithMinecart", OT_BOOL
OW outlines, "highContrastBlockOutline", "options.accessibility.high_contrast_block_outline", OT_BOOL
OW cape, "modelPart_cape", "options.modelPart.cape", OT_BOOL
OW jacket, "modelPart_jacket", "options.modelPart.jacket", OT_BOOL
OW lsleeve, "modelPart_left_sleeve", "options.modelPart.left_sleeve", OT_BOOL
OW rsleeve, "modelPart_right_sleeve", "options.modelPart.right_sleeve", OT_BOOL
OW lpants, "modelPart_left_pants_leg", "options.modelPart.left_pants_leg", OT_BOOL
OW rpants, "modelPart_right_pants_leg", "options.modelPart.right_pants_leg", OT_BOOL
OW hat, "modelPart_hat", "options.modelPart.hat", OT_BOOL
OW hand, "mainHand", "options.mainHand", OT_ENUM, 0, 0, 1, 0, v_hand
.section __DATA,__data
ow_last:

; Rows of a page: kind, what. Halves fill left, then right
.set R_END, 0
.set R_HEAD, 1                      ; cstr key
.set R_BIG, 2                       ; OW*
.set R_HALF, 3                      ; OW*
.set R_LINK, 4                      ; cstr key; the quad after it is the screen it opens
.macro HEAD key
    .quad R_HEAD
    PSTR "\key"
.endm
.macro BIG o
    .quad R_BIG, ow_\o
.endm
.macro HALVES list:vararg
    .irp o, \list
    .quad R_HALF, ow_\o
    .endr
.endm
.macro LINK key, sc
    .quad R_LINK
    PSTR "\key"
    .quad \sc
.endm
.section __DATA,__data
.p2align 3
rows_video:
    HEAD "options.video.display.header"
    HALVES maxfps, vsync, inact, guiscale, fullscreen, exclusive, gamma, backend
    HEAD "options.video.quality.header"
    BIG preset
    HALVES biome, render, builder, simul, ao, clouds, parts, mip, shadows, entdist, blur, cloudrange, cutout, transp, filter, aniso, weather
    HEAD "options.video.preferences.header"
    HALVES autosave, vignette, attack, fade
    .quad R_END
rows_sound:
    BIG master
    HALVES music, record, sweather, sblock, hostile, neutral, players, ambient, voice, sui, subs, direct, freq, toast
    .quad R_END
rows_controls:
    LINK "options.mouse_settings", SC_MOUSE
    LINK "controls.keybinds", SC_KEYS
    HALVES crouch, sprint, tattack, tuse, autojump, sprintwin, quits, ctrlclick, opitems
    .quad R_END
rows_mouse:
    HALVES sens, wheel, discrete, invx, invy, cursor
    .quad R_END
rows_chat:
    HALVES chatvis, chatcol, chatlinks, chatprompt, chatop, textbg, chatscale, chatspace, chatwidth, chathf, chathu, narrator, suggest, hidenames, reduced, secure, drafts
    .quad R_END
rows_access:
    HALVES narrator
    LINK "options.controls", SC_CONTROLS
    HALVES subs, contrast, blur, textbg, bgchat, chatop, chatspace, notif, bob, distort, fovfx, dark, tilt, glints, glinta, flash, mono, pano, splash, minecart, outlines
    .quad R_END
rows_skin:
    HALVES cape, jacket, lsleeve, rsleeve, lpants, rpants, hat, hand
    .quad R_END

.zerofill __DATA,__bss,key_wait,4,2         ; key binding waiting for a key, + 1
.zerofill __DATA,__bss,key_order,256,2      ; u8 mapping numbers by category, then name
.zerofill __DATA,__bss,key_n,4,2
.zerofill __DATA,__bss,key_cats,256*8,3     ; category of each, as given by _key_info
.text

; ow_find(): the option number of each
ow_find:
    ENTER
    ADR x19, ow_first
    ADR x20, ow_last
1:  cmp x19, x20
    b.hs 9f
    ldr x0, [x19, #OW_NAME]
    bl _opt_find
    str w0, [x19, #OW_IDX]
    add x19, x19, #OW_SIZE
    b 1b
9:  LEAVE
; ow_of(w0 widget id) -> x0 OW*
ow_of:
    sub w0, w0, #1000
    mov w9, #OW_SIZE
    ADR x10, ow_first
    umaddl x0, w0, w9, x10
    ret

; ow_get(OW*) -> w0 the number, d0 the double, whichever it has
ow_get:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldr w1, [x0, #OW_IDX]
    ldrb w9, [x0, #OW_TYPE]
    UI x0, UI_OPT
    cmp w9, #OT_UNIT
    b.lo 1f
    cmp w9, #OT_WHEEL
    b.hi 1f
    bl _opt_d
    b 2f
1:  bl _opt_i
    ; Imported options can go to 128. Show the radius the streamer actually uses.
    ldr x9, [sp, #16]
    ADR x10, ow_render
    cmp x9, x10
    b.ne 2f
    ldr w10, [x9, #OW_HI]
    cmp w0, w10
    csel w0, w0, w10, ls
2:  ldp x29, x30, [sp], #32
    ret

; ow_pos(OW*) -> s0 slider position, w0 1 when it is a slider
ow_pos:
    ENTER
    mov x19, x0
    bl ow_get
    ldrb w9, [x19, #OW_TYPE]
    ldp w10, w11, [x19, #OW_LO]
    cmp w9, #OT_INT
    b.eq 1f
    cmp w9, #OT_PRESET
    b.eq 3f
    cmp w9, #OT_UNIT
    b.eq 5f
    cmp w9, #OT_SQ
    b.eq 4f
    cmp w9, #OT_STEP
    b.eq 2f
    cmp w9, #OT_WHEEL
    b.eq 6f
    mov w0, #0
    LEAVE
1:  ldr w12, [x19, #OW_K]           ; whole numbers, some in steps of K
    cbz w12, 3f
    sdiv w0, w0, w12
3:  scvtf d0, w0
    b 7f
2:  ldr w12, [x19, #OW_K]
    scvtf d1, w12
    fmul d0, d0, d1
7:  scvtf d1, w10
    fsub d0, d0, d1
    sub w11, w11, w10
    scvtf d1, w11
    fdiv d0, d0, d1
    b 5f
4:  fsqrt d0, d0
    b 5f
6:  bl _log10                       ; options_ui_wheel.rs kind: steps of a hundredth of the logarithm
    MOV64 x9, 0x4059000000000000    ; 100
    fmov d1, x9
    MOV64 x9, 0x4069000000000000    ; 200
    fmov d2, x9
    fmul d0, d0, d1
    MOV64 x9, 0x3eb0c6f7a0b5ed8d    ; 1e-6: 10^x and back may fall just short
    fmov d3, x9
    fadd d0, d0, d3
    frintm d0, d0
    fadd d0, d0, d2
    MOV64 x9, 0x4072c00000000000    ; 300
    fmov d1, x9
    fdiv d0, d0, d1
5:  fcvt s0, d0
    mov w0, #1
    LEAVE

; ow_put(OW*, s0 position): what the slider stands for. Unchanged values are not reported
ow_put:
    ENTER
    mov x19, x0
    fmov s1, #1.0
    fmin s0, s0, s1
    movi d1, #0
    fmax s0, s0, s1
    fcvt d8, s0
    bl ow_get
    mov w20, w0
    fmov d9, d0
    ldrb w9, [x19, #OW_TYPE]
    ldp w10, w11, [x19, #OW_LO]
    sub w12, w11, w10
    scvtf d1, w12
    scvtf d2, w10
    fmul d1, d8, d1
    fadd d1, d1, d2
    fcvtas w21, d1                  ; the step
    cmp w9, #OT_INT
    b.eq 1f
    cmp w9, #OT_PRESET
    b.eq 1f
    fmov d10, d8
    cmp w9, #OT_UNIT
    b.eq 3f
    fmul d10, d8, d8
    cmp w9, #OT_SQ
    b.eq 3f
    cmp w9, #OT_STEP
    b.ne 2f
    scvtf d10, w21
    ldr w12, [x19, #OW_K]
    scvtf d1, w12
    fdiv d10, d10, d1
    b 3f
2:  cmp w9, #OT_WHEEL
    b.ne 9f
    mov w9, #301                    ; from_slider
    scvtf d1, w9
    fmul d1, d8, d1
    fcvtms w9, d1
    sub w9, w9, #200
    mov w10, #100
    cmp w9, w10
    csel w9, w10, w9, gt
    scvtf d0, w9
    scvtf d1, w10
    fdiv d0, d0, d1
    bl ___exp10
    fmov d10, d0
3:  fcmp d9, d10
    b.eq 9f
    UI x0, UI_OPT
    ldr w1, [x19, #OW_IDX]
    fmov d0, d10
    bl _opt_set_d
    b 8f
1:  ldr w12, [x19, #OW_K]
    cmp w12, #0
    csinc w12, w12, wzr, ne
    mul w21, w21, w12
    cmp w21, w20
    b.eq 9f
    UI x0, UI_OPT
    ldr w1, [x19, #OW_IDX]
    sxtw x2, w21
    bl _opt_set_i
8:  mov x0, x19
    bl changed
9:  LEAVE
; changed(OW*): the game hears of it; an option of the graphics preset makes that "custom"
changed:
    ENTER
    mov x19, x0
    ADR x9, ow_preset
    cmp x19, x9
    b.eq 5f
    ADR x9, ow_biome
    cmp x19, x9
    b.lo 1f
    ADR x9, ow_weather
    cmp x19, x9
    b.hi 1f
    ADR x9, ow_preset
    UI x0, UI_OPT
    ldr w1, [x9, #OW_IDX]
    mov x2, #3
    bl _opt_set_i
    b 1f
5:  bl presets
1:  ldr w1, [x19, #OW_IDX]
    ACT UA_OPTION
    LEAVE

; presets(): sets what the chosen preset names. graphics_preset.rs `table` has Horizon's own five;
; fast, fancy and fabulous take its Performance, Balanced and Quality rows
presets:
    ENTER
    ADR x9, ow_preset
    UI x0, UI_OPT
    ldr w1, [x9, #OW_IDX]
    bl _opt_i
    cmp w0, #3
    b.hs 9f
    ADR x19, preset_tab
    mov w20, w0
1:  ldr x21, [x19]
    cbz x21, 9f
    add x9, x19, w20, uxtw #2
    ldr w2, [x9, #8]
    UI x0, UI_OPT
    ldr w1, [x21, #OW_IDX]
    ldrb w9, [x21, #OW_TYPE]
    cmp w9, #OT_STEP
    b.eq 2f
    sxtw x2, w2
    bl _opt_set_i
    b 3f
2:  scvtf d0, w2
    ldr w9, [x21, #OW_K]
    scvtf d1, w9
    fdiv d0, d0, d1
    bl _opt_set_d
3:  ldr w1, [x21, #OW_IDX]
    ACT UA_OPTION
    add x19, x19, #24
    b 1b
9:  LEAVE
.section __DATA,__const
.p2align 3
.macro PRE o, a, b, c
    .quad ow_\o
    .long \a, \b, \c, 0
.endm
preset_tab:
    PRE render, 8, 12, 16
    PRE simul, 6, 8, 12
    PRE clouds, 0, 1, 2
    PRE parts, 2, 1, 0
    PRE shadows, 0, 1, 1
    PRE biome, 0, 1, 2
    PRE mip, 0, 2, 4
    PRE entdist, 2, 3, 4
    PRE cutout, 0, 1, 1
    PRE weather, 3, 5, 10
    .quad 0
.text

; slid(w0 widget id, s0 position): a slider moved
slid:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str s0, [sp, #16]
    cmp w0, #1000
    b.lo 9f
    bl ow_of
    ldr s0, [sp, #16]
    bl ow_put
9:  ldp x29, x30, [sp], #32
    ret
; nudged(w0 id, w1 -1 or 1, s0 position, w2 width): an arrow key on a slider. options_ui.rs step_slider
nudged:
    ENTER
    mov w19, w1
    fmov s8, s0
    mov w20, w2
    cmp w0, #1000
    b.lo 9f
    bl ow_of
    mov x21, x0
    ldrb w9, [x21, #OW_TYPE]
    ldp w10, w11, [x21, #OW_LO]
    sub w12, w11, w10
    cmp w9, #OT_UNIT
    b.eq 1f
    cmp w9, #OT_SQ
    b.eq 1f
    cmp w9, #OT_WHEEL
    b.ne 2f
1:  sub w12, w20, #8
2:  scvtf s1, w12
    scvtf s2, w19
    fdiv s2, s2, s1
    fadd s0, s8, s2
    mov x0, x21
    bl ow_put
9:  LEAVE

; cycled(w0 widget id, w1 mods): a press on an option button. Shift goes backwards
cycled:
    ENTER
    mov w20, w1
    bl ow_of
    mov x19, x0
    bl ow_pos
    cbnz w0, 9f
    mov x0, x19
    bl ow_get
    mov w21, w0
    ldrb w9, [x19, #OW_TYPE]
    ldr w22, [x19, #OW_HI]
    cmp w9, #OT_BOOL
    csinc w22, w22, wzr, ne
    cmp w9, #OT_GUISCALE
    b.ne 1f
    ADR x9, _gui                    ; as many as the window has room for
    ldp w0, w1, [x9, #GU_W]
    ldr s0, [x9, #GU_SCALE]
    fcvtzs w9, s0
    mul w0, w0, w9
    mul w1, w1, w9
    mov w2, #0
    mov w3, #0
    bl _gui_scale
    mov w22, w0
1:  mov w9, #1
    tst w20, #MOD_SHIFT
    csneg w9, w9, w9, eq
    add w21, w21, w9
    cmp w21, w22
    csel w21, wzr, w21, gt
    cmp w21, #0
    csel w21, w22, w21, lt
    UI x0, UI_OPT
    ldr w1, [x19, #OW_IDX]
    sxtw x2, w21
    bl _opt_set_i
    mov x0, x19
    bl changed
9:  LEAVE

; pctpair(cstr caption, d0) -> cstr "caption: 50%"
pctpair:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    MOV64 x9, 0x4059000000000000    ; 100
    fmov d1, x9
    fmul d0, d0, d1
    fcvtzs x0, d0
    bl num
    mov x2, x0
    str x2, [sp, #24]
    TR x9, "options.percent_value"
    mov x0, x9
    ldp x1, x2, [sp, #16]
    bl fmt2
    ldp x29, x30, [sp], #32
    ret

; ow_text(OW*) -> cstr: caption and value. options_ui.rs label
ow_text:
    ENTER 32
    mov x19, x0
    ldr x0, [x19, #OW_CAP]
    bl _gui_tr
    mov x20, x0
    mov x0, x19
    bl ow_get
    mov w21, w0
    fmov d8, d0
    ldrb w9, [x19, #OW_TYPE]
    ldrb w22, [x19, #OW_FMT]
    ldr x10, [x19, #OW_VALS]
    cbz x10, 1f
    ldr w11, [x19, #OW_HI]
    cmp w21, w11
    csel w21, wzr, w21, hi
    ldr x0, [x10, w21, uxtw #3]
    bl _gui_tr
    b 90f
1:  cmp w9, #OT_BOOL
    b.ne 2f
    TR x1, "options.off"
    cbz w21, 91f
    TR x1, "options.on"
    b 91f
2:  cmp w9, #OT_GUISCALE
    b.ne 3f
    TR x1, "options.guiScale.auto"
    cbz w21, 91f
    b 80f
3:  adr x10, 7f
    ldrh w11, [x10, w22, uxtw #1]
    add x10, x10, x11
    br x10
7:  .short 80f-7b, 11f-7b, 12f-7b, 13f-7b, 14f-7b, 15f-7b, 16f-7b, 17f-7b, 18f-7b, 19f-7b
    .short 20f-7b, 21f-7b, 22f-7b, 23f-7b, 24f-7b, 25f-7b, 26f-7b, 27f-7b, 28f-7b
    .p2align 2
80: sxtw x0, w21
    bl num
90: mov x1, x0
91: mov x0, x20
    bl pair
    LEAVE
12: TR x1, "options.off"
    fcmp d8, #0.0
    b.eq 91b
11: ldrb w9, [x19, #OW_TYPE]
    cmp w9, #OT_SQ
    b.ne 111f
    fsqrt d8, d8
111: mov x0, x20
    fmov d0, d8
    bl pctpair
    LEAVE
13: sxtw x0, w21                    ; chunks
    bl num
    mov x1, x0
    str x1, [sp]
    TR x9, "options.chunks"
    mov x0, x9
    b 81f
21: sxtw x0, w21                    ; blocks
    bl num
    str x0, [sp]
    TR x9, "options.blocks"
    mov x0, x9
81: ldr x1, [sp]
    bl fmt1
    b 90b
14: TR x1, "options.fov.min"
    cmp w21, #70
    b.eq 91b
    TR x1, "options.fov.max"
    cmp w21, #110
    b.eq 91b
    b 80b
15: fcmp d8, #0.0
    b.ne 151f
    TR x1, "options.sensitivity.min"
    b 91b
151: fmov d1, #1.0
    fcmp d8, d1
    b.ne 152f
    TR x1, "options.sensitivity.max"
    b 91b
152: fadd d0, d8, d8
    mov x0, x20
    bl pctpair
    LEAVE
16: MOV64 x9, 0x4059000000000000
    fmov d1, x9
    fmul d0, d8, d1
    fcvtzs w21, d0
    cbnz w21, 161f
    TR x1, "options.gamma.min"
    b 91b
161: cmp w21, #50
    b.ne 162f
    TR x1, "options.gamma.default"
    b 91b
162: cmp w21, #100
    b.ne 80b
    TR x1, "options.gamma.max"
    b 91b
17: cmp w21, #260
    b.lt 171f
    TR x1, "options.framerateLimit.max"
    b 91b
171: sxtw x0, w21
    bl num
    str x0, [sp]
    TR x9, "options.framerate"
    mov x0, x9
    b 81b
18: lsl w0, w21, #1
    add w0, w0, #1
    bl num
    mov x1, x0
    CSTR x0, "options.biomeBlendRadius."
    bl key2
    b 90b
19: mov w0, #1
    lsl w0, w0, w21
    bl num
    str x0, [sp]
    TR x9, "options.multiplier"
    mov x0, x9
    b 81b
20: cbnz w21, 80b
    TR x1, "options.off"
    b 91b
22: fcmp d8, #0.0                   ; chunk fade: the text replaces the caption too
    b.gt 221f
    TR x0, "options.chunkFade.none"
    LEAVE
221: mov w1, #2
    bl fixed
    str x0, [sp]
    TR x9, "options.chunkFade.seconds"
    mov x0, x9
    ldr x1, [sp]
    bl fmt1
    LEAVE
23: MOV64 x9, 0x3feccccccccccccd    ; 0.9 x + 0.1
    fmov d1, x9
    MOV64 x9, 0x3fb999999999999a
    fmov d2, x9
    fmadd d0, d8, d1, d2
    mov x0, x20
    bl pctpair
    LEAVE
24: mov w9, #280
    mov w10, #40
    b 251f
25: mov w9, #160
    mov w10, #20
251: scvtf d1, w9
    scvtf d2, w10
    fmadd d0, d8, d1, d2
    fcvtms x0, d0
    bl num
    str x0, [sp]
    TR x9, "options.pixel_value"
    mov x0, x9
    mov x1, x20
    ldr x2, [sp]
    bl fmt2
    LEAVE
26: mov w1, #2
    bl fixed
    b 90b
27: bl room
    str x0, [sp]
    fcvt s0, d8
    bl _num_ftoa
    ldr x0, [sp]
    bl taken
    str x0, [sp]
    TR x9, "options.multiplier"
    mov x0, x9
    b 81b
28: cbnz w21, 281f
    TR x1, "options.off"
    b 91b
281: sxtw x0, w21
    bl num
    str x0, [sp]
    TR x9, "options.value"
    mov x0, x9
    b 81b
; fixed(d8, w1 decimals) -> cstr
fixed:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #24]
    bl room
    str x0, [sp, #16]
    fmov d0, d8
    ldr w1, [sp, #24]
    bl _num_fixed
    ldr x0, [sp, #16]
    bl taken
    ldp x29, x30, [sp], #32
    ret

; ow_add(OW*, w1 x, w2 y, w3 width, w4 WF_LIST or 0)
ow_add:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    LDV w9, ls_top                  ; no text for what is out of sight
    LDV w10, ls_scroll
    LDV w11, ls_bottom
    cbz w23, 1f
    add w9, w9, w21
    sub w9, w9, w10
    cmp w9, w11
    b.ge 9f
    cmn w9, #20
    b.lt 9f
1:  mov x0, x19
    bl ow_text
    mov x25, x0
    mov x0, x19
    bl ow_pos
    fmov s8, s0
    add w0, w0, #WK_BUTTON          ; button or slider
    ADR x9, ow_first
    sub x1, x19, x9
    mov w9, #OW_SIZE
    udiv x1, x1, x9
    add w1, w1, #1000
    mov x2, x25
    mov w3, w20
    mov w4, w21
    mov w5, w22
    mov w6, #20
    ldrb w9, [x19, #OW_FLAGS]
    ldr w10, [x19, #OW_IDX]
    orr w9, w9, w10, lsr #31        ; or the options file does not know it
    orr w7, w23, w9
    bl wg_add
    str s8, [x0, #WG_VAL]
    ldr x9, [x19, #OW_CAP]          ; tooltip: the caption's key + ".tooltip"
    mov x23, x0
    mov x0, x9
    CSTR x1, ".tooltip"
    bl join
    bl _gui_tr_or0
    str x0, [x23, #WG_TIP]
9:  LEAVE

; SEEK "key": the hint of the search field: gray and italic, EditBox.SEARCH_HINT_STYLE; other fields have HINT, dark gray.
; horizon-client-render options_ui/draw.rs, pack_screen.rs, horizon-client title/draw.rs
.macro SEEK key
    TR x0, "\key"
    bl seek
.endm
.zerofill __DATA,__bss,se_hint,128,3
seek:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ADR x0, se_hint
    CSTR x1, "\302\2477\302\247o"
    mov x2, #128
    bl _strlcpy
    ADR x0, se_hint
    ldr x1, [sp, #16]
    mov x2, #128
    bl _strlcat
    ADR x9, se_hint
    ADR x10, te_search
    str x9, [x10, #TE_HINT]
    ldp x29, x30, [sp], #32
    ret

; page_*: x19 = rows. Title y 12, list from 33; pages with a search field have it at 17 and list from 38
b_video:
    ADR x19, rows_video
    CSTR x20, "options.videoTitle"
    b searched
b_controls:
    ADR x19, rows_controls
    CSTR x20, "controls.title"
searched:
    stp x29, x30, [sp, #-16]!
    mov w9, #38
    STV w9, ls_top
    SEEK "gui.recipebook.search_hint"
    mov x0, x20
    bl _gui_tr
    mov x2, x0
    ADDW WK_CTEXT, #-1, w26, 0, w24, 4, #0, #9
    ADR x2, te_search
    mov w9, #15
    str w9, [x2, #TE_H]
    ADDW WK_FIELD, #1, w26, -100, w24, 17, #200, #15, WF_IDLE
    ADR x20, tb_search
    b page
b_sound:
    ADR x19, rows_sound
    CSTR x20, "options.sounds.title"
    b plain
b_mouse:
    ADR x19, rows_mouse
    CSTR x20, "options.mouse_settings.title"
    b plain
b_chatopt:
    ADR x19, rows_chat
    CSTR x20, "options.chat.title"
    b plain
b_access:
    ADR x19, rows_access
    CSTR x20, "options.accessibility.title"
    b plain
b_skin:
    ADR x19, rows_skin
    CSTR x20, "options.skinCustomisation.title"
plain:
    stp x29, x30, [sp, #-16]!
    mov x0, x20
    bl _gui_tr
    mov x2, x0
    ADDW WK_CTEXT, #-1, w26, 0, w24, 12, #0, #9
    ADR x20, no_text
page:
    BTN 2, "gui.done", w26, -100, w28, -27, 200
    ; x19 rows, x20 search text, w21 y, w22 1 = the left half is filled, x23 header waiting
    mov w21, #2
    mov w22, #0
    mov x23, #0
1:  ldp x9, x25, [x19]
    cbz x9, 9f
    add x19, x19, #16
    cmp x9, #R_HEAD
    b.ne 2f
    mov x23, x25
    b 1b
2:  cmp x9, #R_LINK
    b.eq 3f
    str x9, [sp, #-16]!
    ldr x0, [x25, #OW_CAP]
    bl _gui_tr
    mov x1, x20
    bl has
    ldr x9, [sp], #16
    cbz w0, 1b
3:  cbz x23, 4f
    str x9, [sp, #-16]!
    cbz w22, 31f
    mov w22, #0
    add w21, w21, #25
31: cmp w21, #2                     ; the first header has no space above it
    mov w9, #18
    csel w9, wzr, w9, eq
    add w21, w21, w9
    mov x0, x23
    bl _gui_tr
    mov x2, x0
    ADDW WK_HEADER, #-1, w26, 0, w21, 2, #0, #17, WF_LIST
    add w21, w21, #18
    mov x23, #0
    ldr x9, [sp], #16
4:  cmp x9, #R_BIG
    b.ne 5f
    cbz w22, 41f
    mov w22, #0
    add w21, w21, #25
41: mov x0, x25
    sub w1, w26, #155
    add w2, w21, #2
    mov w3, #310
    mov w4, #WF_LIST
    bl ow_add
    add w21, w21, #25
    b 1b
5:  sub w1, w26, #155
    add w10, w26, #5
    cmp w22, #0
    csel w1, w10, w1, ne
    cmp x9, #R_LINK
    b.eq 6f
    mov x0, x25
    add w2, w21, #2
    mov w3, #150
    mov w4, #WF_LIST
    bl ow_add
    b 7f
6:  str w1, [sp, #-16]!
    mov x0, x25
    bl _gui_tr
    mov x2, x0
    ldr w9, [sp], #16
    ldr x10, [x19], #8
    add w10, w10, #100              ; id 100 + screen: opens it
    ADDW WK_BUTTON, w10, w9, 0, w21, 2, #150, #20, WF_LIST
7:  eor w22, w22, #1
    cbnz w22, 1b
    add w21, w21, #25
    b 1b
9:  cbz w22, 91f
    add w21, w21, #25
91: add w21, w21, #2
    STV w21, ls_content
    END
.section __TEXT,__cstring,cstring_literals
no_text: .asciz ""
.text
; a_page(w0 id): Done, or 100 + a screen to open
a_page:
    cmp w0, #2
    b.eq _ui_back
    subs w9, w0, #100
    b.lt 1f
    cmp w9, #SC_LANG
    b.eq _ui_language
    cmp w9, #SC_PACKS
    b.eq _ui_resource_packs
    ENTER
    mov w19, w9
    ADR x0, te_search
    CSTR x1, ""
    bl _textedit_set
    mov w0, w19
    bl _ui_show
    LEAVE
1:  ret
; leaving a page of options writes the file
x_save:
    stp x29, x30, [sp, #-16]!
    ADR x0, te_search
    CSTR x1, ""
    bl _textedit_set
    STV wzr, key_wait
    ACT UA_SAVE
    ldp x29, x30, [sp], #16
    ret

; the first page of the options
.section __DATA,__const
.p2align 3
main_links:
    ROW "options.skinCustomisation", SC_SKIN
    ROW "options.sounds", SC_SOUND
    ROW "options.video", SC_VIDEO
    ROW "options.controls", SC_CONTROLS
    ROW "options.language", SC_LANG
    ROW "options.chat", SC_CHATOPT
    ROW "options.resourcepack", SC_PACKS
    ROW "options.accessibility", SC_ACCESS
    ROW "options.telemetry", 0
    ROW "options.credits_and_attribution", 0
.text
b_options:
    BEGIN
    TITLE "options.title", 12
    ADR x0, ow_fov
    sub w1, w26, #154
    mov w2, #29
    mov w3, #150
    mov w4, #0
    bl ow_add
    BTN 3, "options.online", w26, 4, w24, 29, 150, WF_OFF
    sub w19, w28, #33+5*24
    mov w9, #91
    cmp w19, w9
    csel w19, w9, w19, gt
    mov w20, #0
1:  ADR x9, main_links
    add x9, x9, w20, uxtw #4
    ldp x0, x21, [x9]
    bl _gui_tr
    mov x2, x0
    and w9, w20, #1
    mov w10, #158
    mul w9, w9, w10
    add w9, w9, w26
    lsr w10, w20, #1
    mov w11, #24
    madd w10, w10, w11, w19
    add w11, w21, #100
    ADDW WK_BUTTON, w11, w9, -154, w10, 0, #150, #20
    LDV x9, _ui_lang
    cmp x9, #0
    mov w10, #SC_LANG
    ccmp w21, w10, #0, eq
    csel w21, wzr, w21, eq
    LDV x9, _ui_packs
    cmp x9, #0
    mov w10, #SC_PACKS
    ccmp w21, w10, #0, eq
    csel w21, wzr, w21, eq
    cbnz w21, 2f
    mov w9, #WF_OFF
    str w9, [x0, #WG_FLAGS]
2:  add w20, w20, #1
    cmp w20, #10
    b.lo 1b
    BTN 2, "gui.done", w26, -100, w28, -27, 200
    END

; ---- key bindings

; sort_keys(): by category in vanilla's order, then by name in the player's language
sort_keys:
    ENTER 32
    bl _key_count
    mov w19, w0
    cmp w19, #255
    mov w9, #255
    csel w19, w9, w19, hi
    STV w19, key_n
    mov w20, #0
1:  cmp w20, w19
    b.hs 9f
    ADR x9, key_order               ; insert mapping w20
    strb w20, [x9, w20, uxtw]
    mov w0, w20
    bl key_rank
    mov w22, w0
    mov x23, x1
    mov w21, w20
2:  cbz w21, 4f
    ADR x9, key_order
    sub w10, w21, #1
    ldrb w24, [x9, w10, uxtw]
    mov w0, w24
    bl key_rank
    cmp w0, w22
    b.lo 4f
    b.hi 3f
    mov x0, x1
    mov x1, x23
    bl _strcmp
    cmp w0, #0
    b.le 4f
3:  ADR x9, key_order
    strb w24, [x9, w21, uxtw]
    sub w21, w21, #1
    b 2b
4:  ADR x9, key_order
    strb w20, [x9, w21, uxtw]
    add w20, w20, #1
    b 1b
9:  LEAVE
; key_rank(w0 mapping) -> w0 place of its category, x1 its translated name, x2 category
key_rank:
    ENTER 16
    mov x1, sp
    add x2, sp, #8
    bl _key_info
    ldr x0, [sp]
    bl _gui_trd
    mov x19, x0
    ldr x20, [sp, #8]
    ADR x21, key_cat_order
    mov w22, #0
1:  ldr x0, [x21, w22, uxtw #3]
    cbz x0, 2f
    mov x1, x20
    bl _strcmp
    cbz w0, 2f
    add w22, w22, #1
    b 1b
2:  mov w0, w22
    mov x1, x19
    mov x2, x20
    LEAVE
VALS key_cat_order, "movement", "misc", "multiplayer", "gameplay", "inventory", "creative", "spectator", "debug"
    .quad 0
.text
; key_text(cstr key name) -> what stands on that key: its translation, or its own letter
key_text:
    ENTER
    mov x19, x0
    bl _gui_tr_or0
    cbnz x0, 9f
    mov x0, x19
    mov w1, #'.'
    bl _strrchr
    cbz x0, 8f
    add x20, x0, #1
    bl room
    mov x21, x0
    mov w9, #0
1:  ldrb w10, [x20, x9]
    sub w11, w10, #'a'
    cmp w11, #26
    b.hs 2f
    ldrb w12, [x20, #1]             ; one letter: a capital
    cbnz w12, 2f
    sub w10, w10, #32
2:  strb w10, [x21, x9]
    add x9, x9, #1
    cbnz w10, 1b
    mov x0, x21
    bl taken
    b 9f
8:  mov x0, x19
9:  LEAVE

b_keys:
    BEGIN
    LDV w9, key_n
    cbnz w9, 1f
    bl sort_keys
1:  mov w9, #38
    STV w9, ls_top
    add w9, w26, #178
    STV w9, ls_bar
    TITLE "controls.keybinds.title", 4
    SEEK "gui.recipebook.search_hint"
    ADR x2, te_search
    mov w9, #15
    str w9, [x2, #TE_H]
    ADDW WK_FIELD, #1, w26, -100, w24, 17, #200, #15, WF_IDLE
    mov w19, #0                     ; place
    mov w21, #2                     ; y
    mov x22, #0                     ; category shown last
    mov w23, #0                     ; 1 = some binding is not its default
2:  LDV w9, key_n
    cmp w19, w9
    b.hs 8f
    ADR x9, key_order
    ldrb w20, [x9, w19, uxtw]
    add w19, w19, #1
    mov w0, w20
    bl _key_opt
    mov w25, w0
    mov w1, w0
    UI x0, UI_OPT
    bl _opt_is_default
    eor w0, w0, #1
    orr w23, w23, w0
    stp x0, xzr, [sp, #-32]!        ; [sp] changed, [sp,#8] name
    mov w0, w20
    bl key_rank
    str x1, [sp, #8]
    str x2, [sp, #16]
    mov x0, x1
    ADR x1, tb_search
    bl has
    cbz w0, 7f
    ldr x2, [sp, #16]
    cbz x22, 3f
    mov x0, x22
    mov x1, x2
    bl _strcmp
    cbz w0, 4f
3:  ldr x22, [sp, #16]
    CSTR x0, "key.category.minecraft."
    mov x1, x22
    bl key2
    mov x2, x0
    ADDW WK_HEADER, #-1, w26, 0, w21, 1, #0, #17, WF_LIST
    add w21, w21, #20
4:  ldr x2, [sp, #8]
    ADDW WK_TEXT, #-1, w26, -168, w21, 6, #200, #9, WF_LIST
    mov w0, w25                     ; the row has a width; is it in sight at all?
    mov w1, w21
    mov w2, w20
    ldr w3, [sp]
    bl key_row
    add w21, w21, #20
7:  add sp, sp, #32
    b 2b
8:  add w21, w21, #2
    STV w21, ls_content
    BTN 3, "controls.resetAll", w26, -154, w28, -27, 150
    cbnz w23, 81f
    mov w9, #WF_OFF
    str w9, [x0, #WG_FLAGS]
81: BTN 2, "gui.done", w26, 4, w28, -27, 150
    END
; key_row(w0 option, w1 y, w2 mapping, w3 1 = not the default): the two buttons of a binding
key_row:
    ENTER 32
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    ADR x9, _gui
    ldr w26, [x9, #GU_W]
    lsr w26, w26, #1
    LDV w9, ls_top
    LDV w10, ls_scroll
    LDV w11, ls_bottom
    add w9, w9, w20
    sub w9, w9, w10
    cmp w9, w11
    b.ge 9f
    cmn w9, #20
    b.lt 9f
    UI x0, UI_OPT
    mov w1, w19
    bl _opt_s
    bl key_text
    mov x23, x0
    UI x0, UI_OPT
    mov w1, w19
    mov x2, sp
    mov w3, #4
    bl _opt_conflicts
    mov w24, w0
    LDV w9, key_wait
    sub w9, w9, #1
    cmp w9, w21
    b.ne 1f
    CSTR x0, "\302\247e> \302\247f\302\247n%s\302\247e <"
    mov x1, x23
    bl fmt1
    mov x23, x0
    b 2f
1:  cbz w24, 2f
    CSTR x0, "\302\247e[ \302\247f%s\302\247e ]"
    mov x1, x23
    bl fmt1
    mov x23, x0
2:  mov x2, x23
    add w25, w21, #2000
    ADDW WK_BUTTON, w25, w26, 43, w20, 0, #75, #20, WF_LIST
    cbz w24, 3f
    mov x2, #0
    ADDW WK_MARK, #-1, w26, 37, w20, 1, #3, #18, WF_LIST
    MOV32 w9, 0xff00ffff
    str w9, [x0, #WG_COLOR]
3:  add w25, w21, #2500
    BTNR w25, "controls.reset", w26, 123, w20, 0, 50, WF_LIST
    cbnz w22, 9f
    ldr w9, [x0, #WG_FLAGS]
    orr w9, w9, #WF_OFF
    str w9, [x0, #WG_FLAGS]
9:  LEAVE
; a_keys(w0 id)
a_keys:
    ENTER
    mov w19, w0
    cmp w19, #2
    b.ne 1f
    bl _ui_back
    b 9f
1:  cmp w19, #3
    b.ne 3f
    LDV w20, key_n                  ; reset all
2:  cbz w20, 8f
    sub w20, w20, #1
    mov w0, w20
    bl _key_opt
    mov w1, w0
    UI x0, UI_OPT
    bl _opt_reset
    b 2b
3:  subs w9, w19, #2500
    b.lt 4f
    mov w0, w9
    bl _key_opt
    mov w20, w0
    mov w1, w0
    UI x0, UI_OPT
    bl _opt_reset
    b 8f
4:  subs w9, w19, #2000
    b.lt 9f
    add w9, w9, #1
    STV w9, key_wait
    b 9f
8:  mov w1, #-1                     ; more than one option may be new
    ACT UA_OPTION
9:  LEAVE
; key_bound(w0 key code, 256 + mouse button): the waiting binding gets it; Escape takes its key away
key_bound:
    ENTER
    mov w19, w0
    LDV w0, key_wait
    STV wzr, key_wait
    sub w0, w0, #1
    bl _key_opt
    mov w20, w0
    CSTR x21, "key.keyboard.unknown"
    cmp w19, #VK_ESC
    b.eq 1f
    mov w0, w19
    bl _key_name
    mov x21, x0
1:  UI x0, UI_OPT
    mov w1, w20
    mov x2, x21
    bl _opt_set_s
    mov w1, w20
    ACT UA_OPTION
    LEAVE
; ---------------------------------------------------------------- menus

.set GREY, 0xff808080
.set LIGHT_RED, 0xff5555ff
.set WEF_LOCKED, 4                  ; WE_FLAGS from lists.s: open in another game
.set WEF_DAMAGED, 8                 ; no usable level.dat
.zerofill __DATA,__bss,sel_world,4,2        ; index + 1, 0 = none
.zerofill __DATA,__bss,sel_server,4,2
.zerofill __DATA,__bss,sv_edit,4,2          ; server being edited + 1, 0 = a new one
.zerofill __DATA,__bss,cw,CW_SIZE,3
.zerofill __DATA,__bss,cw_cheats,4,2        ; 0 as the mode has it, 1 off, 2 on
.zerofill __DATA,__bss,cw_tab,4,2
.zerofill __DATA,__bss,tx_title,256,3
.zerofill __DATA,__bss,tx_body,4096,3
.zerofill __DATA,__bss,cf_yes,8,3
.zerofill __DATA,__bss,cf_no,8,3
.zerofill __DATA,__bss,cf_fn,8,3

; ICON id, "sprite", "key of the tooltip", x, y as for ADDW, flags. Uses x25
.macro ICON id, spr, key, xr, xo, yr, yo, flags=0
    CSTR x2, "gui/sprites/\spr"
    ADDW WK_ICON, #\id, \xr, \xo, \yr, \yo, #20, #20, \flags
    mov x25, x0
    TR x9, "\key"
    str x9, [x25, #WG_TIP]
.endm
; COLOR value: of the text just added
.macro COLOR v
    MOV32 w9, \v
    str w9, [x0, #WG_COLOR]
.endm
; TIP "key": of the widget just added. Uses x25
.macro TIP key
    mov x25, x0
    TR x9, "\key"
    str x9, [x25, #WG_TIP]
.endm
; FLD te, id, w flags: a text field; place as for ADDW, 20 high
.macro FLD te, id, xr, xo, yr, yo, w, flags=0
    ADR x2, \te
    mov w9, #20
    str w9, [x2, #TE_H]
    ADDW WK_FIELD, #\id, \xr, \xo, \yr, \yo, #\w, #20, \flags
.endm
; HINT te, "key" or HINT te
.macro HINT te, key=
    mov x9, #0
.ifnb \key
    TR x9, "\key"
.endif
    ADR x10, \te
    str x9, [x10, #TE_HINT]
.endm
; OFFIF cond: greys the widget just added
.macro OFFIF cc
    ldr w9, [x0, #WG_FLAGS]
    orr w10, w9, #WF_OFF
    csel w9, w10, w9, \cc
    str w9, [x0, #WG_FLAGS]
.endm

; ---- title screen
b_title:
    BEGIN
    lsr w19, w28, #2
    add w19, w19, #48
    BTN 10, "menu.singleplayer", w26, -100, w19, 0, 200
    BTN 11, "menu.multiplayer", w26, -100, w19, 24, 200
    BTN 12, "menu.online", w26, -100, w19, 48, 200, WF_OFF
    ICON 13, "friends/friends", "gui.friends.open", w26, -34, w19, 72, WF_OFF
    ICON 14, "icon/language", "options.language", w26, -10, w19, 72
    LDV x9, _ui_lang
    cbnz x9, 1f
    mov w9, #WF_OFF
    str w9, [x25, #WG_FLAGS]
1:  ICON 15, "icon/accessibility", "options.accessibility", w26, 14, w19, 72
    BTN 16, "menu.options", w26, -100, w19, 96, 98
    BTN 17, "menu.quit", w26, 2, w19, 96, 98
    END
; o_title: logo, edition, splash and version. title.rs draw_main
o_title:
    ENTER
    ADR x19, _gui
    ldp w27, w28, [x19, #GU_W]
    lsr w26, w27, #1
    CSTR x0, "gui/title/minecraft"
    bl _gui_tex
    sub w9, w26, #128
    scvtf s0, w9
    fmov s1, #30.0
    mov w10, #256
    scvtf s2, w10
    mov w10, #44
    scvtf s3, w10
    movi d4, #0
    movi d5, #0
    ldrh w10, [x0, #SR_W]           ; the art fills the top 176 of 256 rows
    scvtf s6, w10
    mov w11, #176
    mul w10, w10, w11
    lsr w10, w10, #10
    scvtf s7, w10
    mov w1, #-1
    bl _gui_region
    CSTR x0, "gui/title/edition"
    bl _gui_tex
    sub w9, w26, #64
    scvtf s0, w9
    mov w10, #67
    scvtf s1, w10
    mov w10, #128
    scvtf s2, w10
    fmov s3, #14.0
    movi d4, #0
    movi d5, #0
    ldrh w10, [x0, #SR_W]
    scvtf s6, w10
    mov w11, #14
    mul w10, w10, w11
    lsr w10, w10, #7
    scvtf s7, w10
    mov w1, #-1
    bl _gui_region
    UI x20, UI_SPLASH
    cbz x20, 1f
    ADR x9, ow_splash               ; hideSplashTexts
    mov x0, x9
    bl ow_get
    cbnz w0, 1f
    bl _gui_push
    add w9, w26, #123
    scvtf s0, w9
    mov w9, #69
    scvtf s1, w9
    bl _gui_move
    FT s0, w9, 0xbeb2b8c2           ; -20 degrees
    bl _gui_turn
    ldr x9, [x19, #GU_NOW]          ; 1.8 - |sin(2 pi t)| / 10, t in seconds
    MOV32 w10, 1000000
    udiv x9, x9, x10
    mov w10, #1000
    udiv x11, x9, x10
    msub x9, x11, x10, x9
    scvtf d0, w9
    MOV64 x10, 0x3f79bc65b68b71c3   ; 2 pi / 1000
    fmov d1, x10
    fmul d0, d0, d1
    bl _sin
    fabs d0, d0
    MOV64 x10, 0x3fb999999999999a
    fmov d1, x10
    MOV64 x10, 0x3ffccccccccccccd
    fmov d2, x10
    fmsub d8, d0, d1, d2
    mov x0, x20
    bl _text_width
    add w0, w0, #32
    scvtf d1, w0
    mov w9, #100
    scvtf d0, w9
    fdiv d0, d0, d1
    fmul d0, d0, d8
    fcvt s0, d0
    fmov s1, s0
    bl _gui_stretch
    mov x0, x20
    mov w1, #0
    mov w2, #-8
    MOV32 w3, 0xff00ffff
    mov w4, #TF_SHADOW
    bl _text_center
    bl _gui_pop
1:  UI x0, UI_VERSION
    cbz x0, 2f
    mov w1, #2
    sub w2, w28, #10
    mov w3, #-1
    mov w4, #TF_SHADOW
    bl _text_draw
2:  CSTR x0, "Not affiliated with Mojang or Microsoft" ; title.rs, in place of vanilla's copyright line
    mov x20, x0
    bl _text_width
    sub w1, w27, w0
    sub w1, w1, #2
    sub w2, w28, #10
    mov x0, x20
    mov w3, #-1
    mov w4, #TF_SHADOW
    bl _text_draw
    LEAVE
a_title:
    cmp w0, #10
    b.eq _ui_worlds
    cmp w0, #11
    b.eq _ui_servers
    cmp w0, #14
    b.eq _ui_language
    mov w9, w0
    mov w0, #SC_ACCESS
    cmp w9, #15
    b.eq _ui_show
    mov w0, #SC_OPTIONS
    cmp w9, #16
    b.eq _ui_show
    cmp w9, #17
    b.ne 1f
    mov w0, #UA_QUIT
    b tell
1:  ret

; ---- list of worlds
; _ui_worlds(), _ui_servers(): the lists, read again by the game first
FN _ui_worlds
    BEGIN
    STV wzr, sel_world
    bl no_note
    ADR x0, te_search
    CSTR x1, ""
    bl _textedit_set
    ACT UA_WORLDS
    mov w0, #SC_WORLDS
    bl _ui_show
    END
FN _ui_servers
    BEGIN
    STV wzr, sel_server
    bl no_note
    ACT UA_SERVERS
    mov w0, #SC_SERVERS
    bl _ui_show
    END
no_note:
    ADR x9, _ui
    str xzr, [x9, #UI_NOTE]
    ret
; o_note(): what went wrong with the last change (lists.s), at the lower edge of the list
o_note:
    ENTER
    UI x19, UI_NOTE
    cbz x19, 9f
    ADR x9, _gui
    ldr w20, [x9, #GU_W]
    LDV w21, ls_bottom
    mov w0, #0
    sub w1, w21, #15
    mov w2, w20
    mov w3, #15
    MOV32 w4, 0xd0000000
    bl _gui_fill
    mov x0, x19
    lsr w1, w20, #1
    sub w2, w21, #11
    MOV32 w3, LIGHT_RED
    mov w4, #TF_SHADOW
    bl _text_center
9:  LEAVE
b_worlds:
    BEGIN
    mov w9, #49
    STV w9, ls_top
    sub w9, w28, #60
    STV w9, ls_bottom
    add w9, w26, #143
    STV w9, ls_bar
    TITLE "selectWorld.title", 8
    SEEK "gui.selectWorld.search"
    FLD te_search, 1, w26, -100, w24, 21, 200
    mov w19, #0
    mov w21, #2
1:  UI w9, UI_NWORLDS
    cmp w19, w9
    b.hs 3f
    cmp w19, #800                   ; as many ids as there are
    b.hs 3f
    UI x20, UI_WORLDS
    add x20, x20, x19, lsl #6
    ldr x0, [x20, #WE_NAME]
    ADR x1, tb_search
    bl has
    cbnz w0, 2f
    ldr x0, [x20, #WE_FOLDER]
    ADR x1, tb_search
    bl has
    cbz w0, 21f
2:  mov x2, x20
    add w22, w19, #200
    ADDW WK_WORLD, w22, w26, -135, w21, 0, #270, #36, WF_LIST
    str w19, [x0, #WG_VAL]
    add w21, w21, #36
21: add w19, w19, #1
    b 1b
3:  add w21, w21, #2
    STV w21, ls_content
    bl picked
    mov x23, x0
    bl playable
    mov w22, w0
    BTN 10, "selectWorld.select", w26, -154, w28, -52, 150
    cmp w22, #0
    OFFIF eq
    BTN 11, "selectWorld.create", w26, 4, w28, -52, 150
    BTN 12, "selectWorld.edit", w26, -154, w28, -28, 71
    cmp w22, #0
    OFFIF eq
    BTN 13, "selectWorld.delete", w26, -75, w28, -28, 71
    cmp x23, #0
    OFFIF eq
    BTN 14, "selectWorld.recreate", w26, 4, w28, -28, 71, WF_OFF
    BTN 2, "gui.back", w26, 83, w28, -28, 71
    END
; picked() -> x0 WE* of the selected world or 0
picked:
    LDV w9, sel_world
    UI w10, UI_NWORLDS
    UI x0, UI_WORLDS
    subs w9, w9, #1
    b.lt 1f
    cmp w9, w10
    b.hs 1f
    add x0, x0, x9, lsl #6
    ret
1:  mov x0, #0
    ret
; playable(WE* or 0) -> w0 1 when it can be played and edited: WorldEntry can_play, can_edit. Leaf
playable:
    cbz x0, 1f
    ldr w9, [x0, #WE_FLAGS]
    tst w9, #WEF_LOCKED|WEF_DAMAGED
    cset w0, eq
1:  ret
; in_icon(w0 widget id) -> w0 1 when the mouse is on the row's 32 pixel picture; w1, w2 where on it
in_icon:
    stp x29, x30, [sp, #-16]!
    bl find
    cbz x0, 9f
    ldp w9, w10, [x0, #WG_X]
    ADR x11, _gui
    ldp w1, w2, [x11, #GU_MX]
    sub w1, w1, w9
    sub w1, w1, #2
    sub w2, w2, w10
    sub w2, w2, #2
    cmp w1, #32
    ccmp w2, #31, #2, lo
    cset w0, ls
9:  ldp x29, x30, [sp], #16
    ret
a_worlds:
    ENTER
    mov w19, w0
    cmp w19, #200
    b.lo 2f
    bl in_icon
    sub w9, w19, #199
    LDV w10, sel_world
    STV w9, sel_world
    cmp w9, w10                     ; a second press on the row plays it, however late
    csinc w0, w0, wzr, ne
    cbz w0, 9f
    ACT UA_CLICK
    b 3f
2:  cmp w19, #2
    b.ne 21f
    bl _ui_back
    b 9f
21: cmp w19, #10
    b.ne 4f
3:  bl picked
    mov x20, x0
    bl playable
    cbz w0, 9f
    mov x1, x20
    ACT UA_PLAY
    b 9f
4:  cmp w19, #11
    b.ne 5f
    bl new_world
    b 9f
5:  cmp w19, #12
    b.ne 6f
    bl picked
    cbz x0, 9f
    ldr x1, [x0, #WE_NAME]
    ADR x0, te_name
    bl _textedit_set
    mov w0, #SC_RENAME
    bl _ui_show
    b 9f
6:  cmp w19, #13
    b.ne 9f
    bl picked
    cbz x0, 9f
    ldr x20, [x0, #WE_NAME]
    TR x9, "selectWorld.deleteWarning"
    mov x0, x9
    mov x1, x20
    bl fmt1
    mov x20, x0
    TR x21, "selectWorld.deleteButton"
    TR x22, "gui.cancel"
    TR x9, "selectWorld.deleteQuestion"
    mov x0, x9
    mov x1, x20
    mov x2, x21
    mov x3, x22
    adr x4, del_world
    bl confirm
9:  LEAVE
del_world:
    cbz w0, 1f
    stp x29, x30, [sp, #-16]!
    bl picked
    cbz x0, 2f
    mov x1, x0
    ACT UA_DELETE
    STV wzr, sel_world
    ACT UA_WORLDS
2:  ldp x29, x30, [sp], #16
1:  ret
; k_list(w0 key): Up and Down select, Return opens
k_list:
    ENTER
    mov w19, w0
    bl _ui_top
    ADR x20, sel_world
    UI w21, UI_NWORLDS
    cmp w0, #SC_WORLDS
    b.eq 1f
    ADR x20, sel_server
    UI w21, UI_NSERVERS
    LDV w9, lan_n
    add w21, w21, w9
1:  ldr w22, [x20]
    LDV w9, ui_focus
    cmp w19, #VK_RETURN
    b.eq 5f
    cmp w19, #VK_ENTER
    b.eq 5f
    cmp w19, #VK_DOWN
    b.eq 2f
    cmp w19, #VK_UP
    b.ne 8f
    cmp w22, #1
    b.le 8f
    sub w22, w22, #1
    b 3f
2:  cmp w22, w21
    b.hs 8f
    add w22, w22, #1
3:  add w9, w22, #199
    str w22, [x20]
    STV w9, ui_focus
    sub w9, w22, #1                 ; keep it in sight
    ADR x10, sel_server
    cmp x20, x10
    b.ne 4f
    UI w10, UI_NSERVERS             ; a line stands between the servers and the games of the network
    cmp w22, w10
    cinc w9, w9, hi
4:
    mov w10, #36
    mul w9, w9, w10
    LDV w10, ls_scroll
    LDV w11, ls_top
    LDV w12, ls_bottom
    sub w12, w12, w11
    cmp w9, w10
    csel w10, w9, w10, lt
    add w9, w9, #40
    sub w9, w9, w12
    cmp w9, w10
    csel w10, w9, w10, gt
    STV w10, ls_scroll
    b 9f
5:  cbz w22, 8f
    cmn w9, #1                      ; with the focus on a button Return presses that
    b.eq 6f
    cmp w9, #1
    b.eq 6f
    cmp w9, #200
    b.lo 8f
6:  mov w0, #10
    mov w1, #0
    bl press
9:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; row_back(WG*, w1 1 = selected): the frame of the selected row
row_back:
    ENTER
    mov x19, x0
    cbz w1, 9f
    ldp w0, w1, [x19, #WG_X]
    ldp w2, w3, [x19, #WG_W]
    mov w4, #-1
    bl _gui_fill
    ldp w0, w1, [x19, #WG_X]
    ldp w2, w3, [x19, #WG_W]
    add w0, w0, #1
    add w1, w1, #1
    sub w2, w2, #2
    sub w3, w3, #2
    mov w4, #0xff000000
    bl _gui_fill
9:  LEAVE
; row_icon(SR* or 0, w1 x, w2 y)
row_icon:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    cbnz x0, 1f
    CSTR x0, "misc/unknown_server"
    bl _gui_tex
1:  ldp w1, w2, [sp, #16]
    mov w3, #32
    mov w4, #32
    mov w5, #-1
    bl _gui_picture
    ldp x29, x30, [sp], #32
    ret
; lit(cstr sprite, w1 1 = highlighted, w2 x, w3 y): a 32 pixel overlay on a row's picture
lit:
    ENTER
    mov w19, w2
    mov w20, w3
    cbz w1, 1f
    CSTR x1, "_highlighted"
    bl join
1:  bl _gui_texd
    mov w1, w19
    mov w2, w20
    mov w3, #32
    mov w4, #32
    mov w5, #-1
    bl _gui_picture
    LEAVE

; draw_world(WG*). title/draw.rs
draw_world:
    ENTER 160
    mov x19, x0
    ldr x20, [x19, #WG_LABEL]
    ldr w9, [x19, #WG_VAL]
    LDV w10, sel_world
    add w9, w9, #1
    cmp w9, w10
    cset w1, eq
    bl row_back
    ldp w21, w22, [x19, #WG_X]
    add w21, w21, #2
    add w22, w22, #2
    ldr x0, [x20, #WE_NAME]
    add w1, w21, #35
    add w2, w22, #1
    mov w3, #-1
    mov w4, #TF_SHADOW
    bl _text_draw
    ldr x9, [x20, #WE_PLAYED]       ; folder (day/month/year, hour:minute)
    mov x10, #1000
    sdiv x9, x9, x10
    str x9, [sp]
    mov x0, sp
    add x1, sp, #16
    bl _localtime_r
    add x0, sp, #80
    mov x1, #64
    CSTR x2, "%d/%m/%Y, %H:%M"
    add x3, sp, #16
    bl _strftime
    CSTR x0, "%s (%s)"
    ldr x1, [x20, #WE_FOLDER]
    add x2, sp, #80
    bl fmt2
    add w1, w21, #35
    add w2, w22, #12
    MOV32 w3, GREY
    mov w4, #TF_SHADOW
    bl _text_draw
    ldr w23, [x20, #WE_FLAGS]
    MOV32 w24, LIGHT_RED            ; title.rs world_info
    CSTR x0, "selectWorld.locked"
    tbnz w23, #2, 11f
    MOV32 w24, 0xff0000ff
    CSTR x0, "recover_world.warning"
    tbz w23, #3, 12f
11: bl _gui_tr
    add w1, w21, #35
    add w2, w22, #21
    mov w3, w24
    mov w4, #TF_SHADOW
    bl _text_draw
    b 41f
12: tbz w23, #0, 1f
    TR x9, "gameMode.hardcore"
    MOV32 w3, 0xff0000ff
    b 2f
1:  ldr w9, [x20, #WE_MODE]
    and w9, w9, #3
    ADR x10, mode_keys
    ldr x0, [x10, w9, uxtw #3]
    bl _gui_tr
    mov x9, x0
    MOV32 w3, GREY
2:  mov x0, x9
    add w1, w21, #35
    add w2, w22, #21
    mov w4, #TF_SHADOW
    bl _text_draw
    add w24, w21, #35
    add w24, w24, w0
    CSTR x25, ""
    tbz w23, #1, 3f
    TR x1, "selectWorld.commands"
    CSTR x0, ", "
    bl join
    mov x25, x0
3:  ldr x9, [x20, #WE_VERSION]
    cbz x9, 4f
    TR x3, "selectWorld.version"
    mov x2, x3
    CSTR x0, "%s, %s %s"
    mov x1, x25
    ldr x3, [x20, #WE_VERSION]
    bl fmt3
    mov x25, x0
4:  mov x0, x25
    mov w1, w24
    add w2, w22, #21
    MOV32 w3, GREY
    mov w4, #TF_SHADOW
    bl _text_draw
41: ldr x0, [x20, #WE_ICON]
    mov w1, w21
    mov w2, w22
    bl row_icon
    bl under
    cmp x0, x19
    b.ne 9f
    mov w0, w21
    mov w1, w22
    mov w2, #32
    mov w3, #32
    MOV32 w4, 0xa0909090
    bl _gui_fill
    ldr w0, [x19, #WG_ID]
    bl in_icon
    mov w24, w0
    tbz w23, #2, 5f                 ; preset_buttons.rs select_tooltip
    cbz w0, 5f
    TR x1, "selectWorld.locked"
    CSTR x0, "\302\247c"
    bl join
    str x0, [x19, #WG_TIP]
5:  mov w1, w24
    CSTR x0, "gui/sprites/world_list/join"
    tst w23, #WEF_LOCKED|WEF_DAMAGED
    b.eq 6f
    CSTR x0, "gui/sprites/world_list/error"
6:
    mov w2, w21
    mov w3, w22
    bl lit
9:  LEAVE
VALS mode_keys, "gameMode.survival", "gameMode.creative", "gameMode.adventure", "gameMode.spectator"
.text

; ---- edit a world: only its name can be changed so far
b_rename:
    BEGIN
    sub w19, w28, #234
    asr w19, w19, #1
    TITLE "selectWorld.edit.title", 15
    TR x2, "selectWorld.enterName"
    ADDW WK_TEXT, #-1, w26, -100, w19, 25, #0, #9
    COLOR GRAY
    HINT te_name
    FLD te_name, 1, w26, -100, w19, 39, 200
    BTN 20, "selectWorld.edit.resetIcon", w26, -100, w19, 64, 200, WF_OFF
    BTN 21, "selectWorld.edit.openFolder", w26, -100, w19, 89, 200, WF_OFF
    BTN 22, "selectWorld.edit.backup", w26, -100, w19, 114, 200, WF_OFF
    BTN 23, "selectWorld.edit.backupFolder", w26, -100, w19, 139, 200, WF_OFF
    BTN 24, "selectWorld.edit.optimize", w26, -100, w19, 164, 200, WF_OFF
    BTN 10, "selectWorld.edit.save", w26, -100, w19, 214, 98
    mov x21, x0
    ADR x0, tb_name
    bl blank
    cmp w0, #0
    mov x0, x21
    OFFIF ne
    BTN 2, "gui.cancel", w26, 2, w19, 214, 98
    END
; blank(cstr) -> w0 1: nothing in it, or only what Java calls white space or a space. StringUtil.isBlank. Leaf
blank:
1:  ldrb w9, [x0], #1
    cbz w9, 7f
    cmp w9, #' '
    b.eq 1b
    sub w10, w9, #9                 ; 9..13, 28..31
    cmp w10, #4
    b.ls 1b
    sub w10, w9, #28
    cmp w10, #3
    b.ls 1b
    cmp w9, #0xc2
    b.lo 8f
    ldrb w10, [x0], #1
    mov w11, #0xa0                  ; U+00A0
    b.eq 3f
    cbz w10, 8f
    ldrb w11, [x0], #1
    orr w10, w11, w10, lsl #8
    mov w11, #0x9a80                ; U+1680
    cmp w9, #0xe1
    b.eq 3f
    mov w11, #0x8080                ; U+3000
    cmp w9, #0xe3
    b.eq 3f
    cmp w9, #0xe2
    b.ne 8f
    subs w12, w10, w11              ; U+2000 to U+200A
    b.lo 8f
    cmp w12, #10
    b.ls 1b
    sub w9, w12, #0x28              ; U+2028, U+2029
    cmp w9, #1
    b.ls 1b
    cmp w12, #0x2f
    b.eq 1b
    mov w11, #0x819f                ; U+205F
3:  cmp w10, w11
    b.eq 1b
8:  mov w0, #0
    ret
7:  mov w0, #1
    ret
a_rename:
    ENTER
    cmp w0, #10
    b.ne 1f
    bl picked
    cbz x0, 1f
    mov x1, x0
    ADR x2, tb_name
    ACT UA_RENAME
    ACT UA_WORLDS
1:  bl _ui_back
    LEAVE
; k_enter(w0 key): Return in a text field presses the button with id 10
k_enter:
    cmp w0, #VK_RETURN
    b.eq 1f
    cmp w0, #VK_ENTER
    b.eq 1f
    mov w0, #0
    ret
1:  stp x29, x30, [sp, #-16]!
    bl field
    cbz x0, 2f
    mov w0, #10
    mov w1, #0
    bl press
    mov w0, #1
2:  ldp x29, x30, [sp], #16
    ret

; ---- create a world. title/create_world.rs
new_world:
    ENTER
    ADR x19, cw
    stp xzr, xzr, [x19]
    stp xzr, xzr, [x19, #CW_MODE]
    mov w9, #2                      ; normal
    str w9, [x19, #CW_DIFF]
    mov w9, #1
    str w9, [x19, #CW_STRUCT]
    str wzr, [x19, #CW_BONUS]
    STV wzr, cw_cheats
    STV wzr, cw_tab
    TR x1, "selectWorld.newWorld"
    ADR x0, te_name
    bl _textedit_set
    ADR x0, te_addr
    CSTR x1, ""
    bl _textedit_set
    mov w0, #SC_CREATE
    bl _ui_show
    LEAVE
; cheats() -> w0 whether the new world has commands; bonus() -> w0 its chest. Leaf
cheats:
    ADR x9, cw
    ldr w10, [x9, #CW_MODE]
    LDV w11, cw_cheats
    cmp w10, #2
    cset w0, eq
    cmp w11, #0
    sub w11, w11, #1
    csel w0, w11, w0, ne
    cmp w10, #1
    csel w0, wzr, w0, eq
    ret
bonus:
    ADR x9, cw
    ldr w10, [x9, #CW_MODE]
    ldr w0, [x9, #CW_BONUS]
    cmp w10, #1
    csel w0, wzr, w0, eq
    ret
onoff:
    stp x29, x30, [sp, #-16]!
    cbz w0, 1f
    TR x1, "options.on"
    b 2f
1:  TR x1, "options.off"
2:  ldp x29, x30, [sp], #16
    ret
; LABELED "key": x2 = the key's text and x1
.macro LABELED key
    mov x25, x1
    TR x9, "\key"
    mov x0, x9
    mov x1, x25
    bl pair
    mov x2, x0
.endm
; tabs(w0 window width) -> w0 left end, w1 width of each. Leaf
tabs:
    mov w9, #400
    cmp w0, w9
    csel w9, w0, w9, lt
    sub w9, w9, #28
    sub w0, w0, w9
    asr w0, w0, #1
    add w0, w0, #1
    and w0, w0, #~1
    mov w10, #3
    sdiv w1, w9, w10
    add w1, w1, #1
    and w1, w1, #~1
    ret
VALS cw_tabs, "createWorld.tab.game.title", "createWorld.tab.world.title", "createWorld.tab.more.title"
VALS cw_modes, "selectWorld.gameMode.survival", "selectWorld.gameMode.hardcore", "selectWorld.gameMode.creative"
VALS cw_diffs, "options.difficulty.peaceful", "options.difficulty.easy", "options.difficulty.normal", "options.difficulty.hard"
VALS cw_types, "generator.minecraft.normal", "generator.minecraft.flat", "generator.minecraft.large_biomes", "generator.minecraft.amplified", "generator.minecraft.single_biome_surface"
.text
; val(x0 VALS table, w1 index) -> x0 text; info(same) -> the text of that key + ".info"
val:
    ldr x0, [x0, w1, uxtw #3]
    b _gui_tr
info:
    ldr x0, [x0, w1, uxtw #3]
    CSTR x1, ".info"
    b key2
b_create:
    BEGIN
    mov w0, w27
    bl tabs
    mov w19, w0
    mov w20, w1
    LDV w22, cw_tab
    mov w21, #0
1:  ADR x0, cw_tabs
    mov w1, w21
    bl val
    mov x2, x0
    madd w9, w21, w20, w19
    add w10, w21, #30
    ADDW WK_TAB, w10, w9, 0, w24, 0, w20, #24
    cmp w21, w22
    mov w9, #WF_ON
    csel w9, w9, wzr, eq
    str w9, [x0, #WG_FLAGS]
    add w21, w21, #1
    cmp w21, #3
    b.lo 1b
    mov w9, #210                    ; the grid: gx w19, gy w20
    mov w10, #117
    mov w11, #310
    cmp w22, #1
    csel w9, w11, w9, eq
    mov w11, #76
    cmp w22, #2
    csel w10, w11, w10, eq
    sub w9, w27, w9
    asr w19, w9, #1
    sub w9, w28, #57
    sub w9, w9, w10
    mov w10, #6
    sdiv w9, w9, w10
    add w20, w9, #24
    ADR x21, cw
    ldr w23, [x21, #CW_MODE]
    cmp w22, #1
    b.eq 20f
    b.hi 30f
    TR x2, "selectWorld.enterName"
    ADDW WK_TEXT, #-1, w19, 1, w20, 0, #0, #9
    HINT te_name
    FLD te_name, 1, w19, 1, w20, 13, 208
    ADR x0, cw_modes
    mov w1, w23
    bl val
    mov x1, x0
    LABELED "selectWorld.gameMode"
    ADDW WK_BUTTON, #40, w19, 0, w20, 41, #210, #20
    mov x25, x0
    ADR x0, cw_modes
    mov w1, w23
    bl info
    str x0, [x25, #WG_TIP]
    ldr w22, [x21, #CW_DIFF]
    cmp w23, #1
    mov w9, #3
    csel w22, w9, w22, eq
    ADR x0, cw_diffs
    mov w1, w22
    bl val
    mov x1, x0
    LABELED "options.difficulty"
    ADDW WK_BUTTON, #41, w19, 0, w20, 69, #210, #20
    cmp w23, #1
    OFFIF eq
    mov x25, x0
    ADR x0, cw_diffs
    mov w1, w22
    bl info
    str x0, [x25, #WG_TIP]
    bl cheats
    bl onoff
    LABELED "selectWorld.allowCommands"
    ADDW WK_BUTTON, #42, w19, 0, w20, 97, #210, #20
    cmp w23, #1
    OFFIF eq
    TIP "selectWorld.allowCommands.info"
    b 90f
20: ldr w22, [x21, #CW_TYPE]
    ADR x0, cw_types
    mov w1, w22
    bl val
    mov x1, x0
    LABELED "selectWorld.mapType"
    ADDW WK_BUTTON, #43, w19, 0, w20, 0, #150, #20
    cmp w22, #3
    b.ne 21f
    TIP "generator.minecraft.amplified.info"
21: BTN 44, "selectWorld.customizeType", w19, 160, w20, 0, 150, WF_OFF
    TR x2, "selectWorld.enterSeed"
    ADDW WK_TEXT, #-1, w19, 0, w20, 28, #0, #9
    HINT te_addr, "selectWorld.seedInfo"
    FLD te_addr, 3, w19, 0, w20, 41, 308
    TR x2, "selectWorld.mapFeatures"
    ADDW WK_TEXT, #-1, w19, 0, w20, 78, #0, #9
    TR x2, "selectWorld.bonusItems"
    ADDW WK_TEXT, #-1, w19, 0, w20, 102, #0, #9
    ldr w0, [x21, #CW_STRUCT]
    bl onoff
    mov x2, x1
    ADDW WK_BUTTON, #45, w19, 266, w20, 73, #44, #20
    TIP "selectWorld.mapFeatures.info"
    bl bonus
    bl onoff
    mov x2, x1
    ADDW WK_BUTTON, #46, w19, 266, w20, 97, #44, #20
    cmp w23, #1
    OFFIF eq
    b 90f
30: BTN 47, "selectWorld.gameRules", w19, 0, w20, 0, 210, WF_OFF
    BTN 48, "selectWorld.experiments", w19, 0, w20, 28, 210, WF_OFF
    BTN 49, "selectWorld.dataPacks", w19, 0, w20, 56, 210, WF_OFF
90: sub w19, w27, #308
    asr w19, w19, #1
    BTN 10, "selectWorld.create", w19, 0, w28, -27, 150
    BTN 2, "gui.cancel", w19, 158, w28, -27, 150
    END
; h_create: tab bar, background and separators
h_create:
    ENTER
    bl blur_behind
    ADR x9, _gui
    ldp w27, w28, [x9, #GU_W]
    CSTR x0, "gui/tab_header_background"
    bl _gui_tex
    mov w1, #0
    mov w2, #0
    mov w3, w27
    mov w4, #24
    mov w5, #16
    mov w6, #16
    mov w7, #-1
    bl _gui_tile
    mov w0, #0
    mov w1, #24
    mov w2, w27
    sub w3, w28, #24
    mov w4, #0
    bl _gui_background
    mov w0, w27
    bl tabs
    mov w19, w0
    add w9, w1, w1, lsl #1
    add w20, w19, w9
    CSTR x0, "gui/header_separator"
    mov w1, #0
    mov w2, #22
    mov w3, w19
    bl 5f
    CSTR x0, "gui/header_separator"
    mov w1, w20
    mov w2, #22
    sub w3, w27, w20
    bl 5f
    CSTR x0, "gui/footer_separator"
    mov w1, #0
    sub w2, w28, #35
    mov w3, w27
    bl 5f
    LEAVE
5:  stp x29, x30, [sp, #-32]!
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    bl _gui_tex
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    mov w4, #2
    mov w5, #32
    mov w6, #2
    mov w7, #-1
    bl _gui_tile
    ldp x29, x30, [sp], #32
    ret
; draw_tab(WG*, w1 state 2 = hovered)
draw_tab:
    ENTER
    mov x19, x0
    ldr w20, [x19, #WG_FLAGS]
    mov w26, w1
    tbz w20, #0, 3f                 ; one that cannot be chosen lights up too
    bl under
    cmp x0, x19
    mov w9, #2
    csel w26, w9, w26, eq
3:  bl _ui_top
    mov w27, w0
    CSTR x0, "gui/sprites/widget/tab"
    CSTR x9, "gui/sprites/widget/tab_highlighted"
    cmp w26, #2
    csel x0, x9, x0, eq
    CSTR x10, "gui/sprites/widget/tab_selected"
    CSTR x11, "gui/sprites/widget/tab_selected_highlighted"
    csel x10, x11, x10, eq
    tst w20, #WF_ON
    csel x0, x10, x0, ne
    bl _gui_tex
    ldp w1, w2, [x19, #WG_X]
    ldp w3, w4, [x19, #WG_W]
    mov w5, #-1
    bl _gui_sprite
    ldr x0, [x19, #WG_LABEL]
    bl _text_width
    mov w21, w0
    ldp w22, w23, [x19, #WG_X]
    ldr w24, [x19, #WG_W]
    mov w25, #10                    ; label: 3 lower while not selected
    tbz w20, #2, 1f
    mov w25, #8
    cmp w27, #SC_STATS
    b.ne 2f
    add w0, w22, #2
    add w1, w23, #21
    sub w2, w24, #4
    mov w3, #1
    mov w4, #-1
    bl _gui_fill
    b 1f
2:  add w0, w22, #2
    add w1, w23, #2
    sub w2, w24, #4
    mov w3, #22
    mov w4, #0
    bl _gui_background
    sub w9, w24, #4
    cmp w21, w9
    csel w2, w21, w9, lt
    sub w9, w24, w2
    add w0, w22, w9, lsr #1
    add w1, w23, #22
    mov w3, #1
    mov w4, #-1
    bl _gui_fill
1:  ldr x0, [x19, #WG_LABEL]
    add w1, w22, w24, lsr #1
    add w2, w23, w25
    MOV32 w3, 0xffa0a0a0
    tst w20, #WF_OFF
    csinv w3, w3, wzr, ne
    mov w4, #TF_SHADOW
    bl _text_center
    LEAVE
a_create:
    ENTER
    mov w19, w0
    ADR x20, cw
    cmp w19, #2
    b.ne 1f
    bl _ui_back
    b 9f
1:  subs w9, w19, #30
    b.lo 7f
    cmp w9, #3
    b.hs 2f
    STV w9, cw_tab
    mov w9, #1
    STV w9, ui_fresh
    b 9f
2:  LDV w21, ui_mods
    and w21, w21, #MOD_SHIFT
    cmp w19, #42
    b.eq 3f
    mov w9, #CW_MODE                ; id 40 mode, 41 difficulty, 43 type, 45 structures, 46 chest
    mov w10, #3
    cmp w19, #40
    b.eq 4f
    mov w9, #CW_DIFF
    mov w10, #4
    cmp w19, #41
    b.eq 4f
    mov w9, #CW_TYPE
    mov w10, #5
    cmp w19, #43
    b.eq 4f
    mov w9, #CW_STRUCT
    mov w10, #2
    cmp w19, #45
    b.eq 4f
    mov w9, #CW_BONUS
    cmp w19, #46
    b.ne 9f
4:  ldr w11, [x20, w9, uxtw]        ; the next value, Shift the one before
    add w11, w11, #1
    sub w12, w10, #2
    cmp w21, #0
    csel w12, wzr, w12, eq
    add w11, w11, w12
    udiv w12, w11, w10
    msub w11, w12, w10, w11
    str w11, [x20, w9, uxtw]
    b 9f
3:  bl cheats
    mov w9, #2
    sub w9, w9, w0
    STV w9, cw_cheats
    b 9f
7:  cmp w19, #10
    b.ne 9f
    ADR x9, tb_name
    ADR x10, tb_addr
    stp x9, x10, [x20, #CW_NAME]
    mov x0, x9
    bl blank
    cbz w0, 71f
    TR x9, "selectWorld.newWorld"
    str x9, [x20, #CW_NAME]
71: bl cheats
    str w0, [x20, #CW_CHEATS]
    ldr w9, [x20, #CW_MODE]
    cmp w9, #1
    b.ne 72f
    mov w9, #3
    str w9, [x20, #CW_DIFF]
    str wzr, [x20, #CW_BONUS]
72: mov x1, x20
    ACT UA_CREATE
9:  LEAVE

; ---- servers. multiplayer.rs
b_servers:
    BEGIN
    sub w9, w28, #60
    STV w9, ls_bottom
    add w9, w26, #161
    STV w9, ls_bar
    TITLE "multiplayer.title", 12
    mov w19, #0
    mov w21, #2
1:  UI w9, UI_NSERVERS
    cmp w19, w9
    b.hs 3f
    cmp w19, #800
    b.hs 3f
    UI x2, UI_SERVERS
    add x2, x2, x19, lsl #6
    add w22, w19, #200
    ADDW WK_SERVER, w22, w26, -152, w21, 0, #305, #36, WF_LIST
    str w19, [x0, #WG_VAL]
    add w21, w21, #36
    add w19, w19, #1
    b 1b
3:  ADDW WK_LAN, #199, w26, -152, w21, 0, #305, #36, WF_LIST ; Row::LanHeader, then the games
    str wzr, [x0, #WG_VAL]
    add w21, w21, #36
    mov w19, #0
4:  LDV w9, lan_n
    cmp w19, w9
    b.hs 5f
    UI w9, UI_NSERVERS
    add w22, w9, w19
    add w22, w22, #200
    cmp w22, #1000
    b.hs 5f
    ADDW WK_LAN, w22, w26, -152, w21, 0, #305, #36, WF_LIST
    add w19, w19, #1
    str w19, [x0, #WG_VAL]
    add w21, w21, #36
    b 4b
5:  add w21, w21, #2
    STV w21, ls_content
    LDV w23, sel_server
    sub w19, w27, #308
    asr w19, w19, #1
    BTN 10, "selectServer.select", w19, 0, w28, -52, 100
    cmp w23, #0
    OFFIF eq
    BTN 11, "selectServer.direct", w19, 104, w28, -52, 100
    BTN 12, "selectServer.add", w19, 208, w28, -52, 100
    BTN 13, "selectServer.edit", w19, 0, w28, -28, 74
    UI w9, UI_NSERVERS              ; not what the local network has
    cmp w23, w9
    csel w23, w23, wzr, ls
    cmp w23, #0
    OFFIF eq
    BTN 14, "selectServer.delete", w19, 78, w28, -28, 74
    cmp w23, #0
    OFFIF eq
    BTN 15, "selectServer.refresh", w19, 156, w28, -28, 74
    BTN 2, "gui.back", w19, 234, w28, -28, 74
    END
; server() -> x0 SV* of the selected one or 0
server:
    LDV w9, sel_server
    UI w10, UI_NSERVERS
    UI x0, UI_SERVERS
    subs w9, w9, #1
    b.lt 1f
    cmp w9, w10
    b.hs 1f
    add x0, x0, x9, lsl #6
    ret
1:  mov x0, #0
    ret
; lan_poll(): once a frame. The search runs while the list is what is shown; each start is a new one, as Horizon makes a new list
lan_poll:
    ENTER
    bl _ui_top
    cmp w0, #SC_SERVERS
    cset w19, eq
    LDV w9, lan_on
    cmp w9, w19
    b.eq 1f
    STV w19, lan_on
    STV wzr, lan_n
    cbnz w19, 2f
    bl _lanf_stop
    b 9f
2:  bl _lanf_start
1:  cbz w19, 9f
    ADR x0, lan_rows
    mov w1, #LAN_MAX
    bl _lanf_list
    mov w9, #LAN_MAX
    cmp w0, w9
    csel w0, w0, w9, ls
    STV w0, lan_n
    UI w9, UI_NSERVERS
    add w9, w9, w0
    LDV w10, sel_server
    cmp w10, w9
    b.ls 9f
    STV wzr, sel_server             ; what was selected is gone
9:  LEAVE
; lan_game() -> x0 LF* of the selected one, or 0
lan_game:
    LDV w9, sel_server
    UI w10, UI_NSERVERS
    LDV w11, lan_n
    mov x0, #0
    subs w9, w9, w10
    b.le 1f
    cmp w9, w11
    b.hi 1f
    sub w9, w9, #1
    ADR x0, lan_rows
    mov w10, #LF_SIZE
    umaddl x0, w9, w10, x0
1:  ret
; draw_lan(WG*): WG_VAL 0 the line that says the games are looked for (LoadingDotsWidget), else one of them
; (NetworkServerEntry). multiplayer.rs
draw_lan:
    ENTER
    mov x19, x0
    ldp w21, w22, [x19, #WG_X]
    add w21, w21, #2
    add w22, w22, #2
    ldr w23, [x19, #WG_VAL]
    cbnz w23, 1f
    add w21, w21, #150              ; the middle of 305 - 4
    TR x0, "lanServer.scanning"
    mov w1, w21
    add w2, w22, #2
    mov w3, #-1
    mov w4, #0
    bl _text_center
    ADR x9, _gui
    ldr x9, [x9, #GU_NOW]
    MOV32 w10, 300000000            ; loading_dots
    udiv x9, x9, x10
    and w9, w9, #3
    CSTR x0, "O o o"
    CSTR x10, "o O o"
    CSTR x11, "o o O"
    cmp w9, #0
    csel x0, x0, x10, eq
    cmp w9, #2
    csel x0, x11, x0, eq
    mov w1, w21
    add w2, w22, #17
    MOV32 w3, GREY
    mov w4, #0
    bl _text_center
    b 9f
1:  UI w9, UI_NSERVERS
    add w9, w9, w23
    LDV w10, sel_server
    cmp w9, w10
    cset w1, eq
    mov x0, x19
    bl row_back
    sub w9, w23, #1
    ADR x20, lan_rows
    mov w10, #LF_SIZE
    umaddl x20, w9, w10, x20
    add w21, w21, #35
    TR x0, "lanServer.title"
    mov w1, w21
    add w2, w22, #1
    mov w3, #-1
    mov w4, #0
    bl _text_draw
    add x0, x20, #LF_MOTD
    mov w1, w21
    add w2, w22, #12
    MOV32 w3, GREY
    mov w4, #0
    bl _text_draw
    CSTR x0, "hideServerAddress"
    bl _opt_find
    mov w1, w0
    add x24, x20, #LF_SHOWN
    tbnz w1, #31, 2f
    UI x0, UI_OPT
    bl _opt_i
    cbz w0, 2f
    TR x24, "selectServer.hiddenAddress"
2:  mov x0, x24
    mov w1, w21
    add w2, w22, #23
    MOV32 w3, GREY
    mov w4, #0
    bl _text_draw
9:  LEAVE
.zerofill __DATA,__bss,lan_on,4,2           ; 1 = the search runs
.zerofill __DATA,__bss,lan_n,4,2            ; games in lan_rows
.zerofill __DATA,__bss,lan_rows,LF_SIZE*LAN_MAX,3
; without lanfind.s
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                         ; the first label of a section is never weak
.irp f, _lanf_start, _lanf_stop, _lanf_list
.globl \f
.weak_definition \f
\f:
.endr
    mov w0, #0
    ret
.text
.p2align 2
a_servers:
    ENTER
    mov w19, w0
    mov w20, w1
    cmp w19, #199
    b.lo 2f
    b.ne 10f
    STV wzr, sel_server             ; the line above the games of the local network
    b 9f
10: sub w21, w19, #199
    LDV w9, sel_server
    cmp w9, w21                     ; a second press on the row joins, however late
    cset w20, eq
    STV w21, sel_server
    UI w9, UI_NSERVERS
    cmp w21, w9
    b.hi 11f
    mov w0, w19
    bl in_icon
    cbz w0, 11f
    cmp w1, #16
    b.ge 12f
    mov x22, #1                     ; the arrows on the left: move it up or down
    cmp w2, #16
    cneg x22, x22, lt
    add w23, w21, w22
    UI w9, UI_NSERVERS
    cmp w23, #1
    b.lt 9f
    cmp w23, w9
    b.gt 9f
    bl server
    mov x1, x0
    mov x2, x22
    ACT UA_SV_MOVE
    STV w23, sel_server
    b 9f
11: cbz w20, 9f
12: ACT UA_CLICK
    b 3f
2:  cmp w19, #2
    b.ne 21f
    bl _ui_back
    b 9f
21: cmp w19, #10
    b.ne 4f
3:  bl server
    cbz x0, 31f
    mov x1, x0
    ACT UA_JOIN
    b 9f
31: bl lan_game                     ; the address it was heard from, never the one its text names. Without a port "" is refused
    cbz x0, 9f
    add x1, x0, #LF_JOIN
    ACT UA_CONNECT
    b 9f
4:  cmp w19, #11
    b.ne 5f
    mov w0, #SC_DIRECT
    bl _ui_show
    b 9f
5:  cmp w19, #12
    b.ne 6f
    STV wzr, sv_edit
    TR x1, "selectServer.defaultName"
    ADR x0, te_name
    bl _textedit_set
    ADR x0, te_addr
    CSTR x1, ""
    bl _textedit_set
    b 61f
6:  cmp w19, #13
    b.ne 7f
    bl server
    cbz x0, 9f
    mov x22, x0
    LDV w9, sel_server
    STV w9, sv_edit
    ldr x1, [x22, #SV_NAME]
    ADR x0, te_name
    bl _textedit_set
    ldr x1, [x22, #SV_ADDR]
    ADR x0, te_addr
    bl _textedit_set
61: mov w0, #SC_SVEDIT
    bl _ui_show
    b 9f
7:  cmp w19, #15
    b.ne 8f
    ACT UA_REFRESH
    bl _lanf_stop                   ; a new list looks again: lan_poll
    STV wzr, lan_on
    b 9f
8:  cmp w19, #14
    b.ne 9f
    bl server
    cbz x0, 9f
    ldr x20, [x0, #SV_NAME]
    TR x9, "selectServer.deleteWarning"
    mov x0, x9
    mov x1, x20
    bl fmt1
    mov x20, x0
    TR x21, "selectServer.deleteButton"
    TR x22, "gui.cancel"
    TR x9, "selectServer.deleteQuestion"
    mov x0, x9
    mov x1, x20
    mov x2, x21
    mov x3, x22
    adr x4, del_server
    bl confirm
9:  LEAVE
del_server:
    cbz w0, 1f
    stp x29, x30, [sp, #-16]!
    bl server
    cbz x0, 2f
    mov x1, x0
    ACT UA_SV_DELETE
    STV wzr, sel_server
2:  ldp x29, x30, [sp], #16
1:  ret
draw_server:
    ENTER 32
    mov x19, x0
    ldr x20, [x19, #WG_LABEL]
    ldr w23, [x19, #WG_VAL]
    LDV w10, sel_server
    add w9, w23, #1
    cmp w9, w10
    cset w1, eq
    bl row_back
    ldp w21, w22, [x19, #WG_X]
    add w21, w21, #2
    add w22, w22, #2
    ldr x0, [x20, #SV_ICON]
    mov w1, w21
    mov w2, w22
    bl row_icon
    ldr x0, [x20, #SV_NAME]
    add w1, w21, #35
    add w2, w22, #1
    mov w3, #-1
    mov w4, #TF_SHADOW
    bl _text_draw
    ldr w24, [x20, #SV_STATUS]
    MOV32 w25, GREY                 ; w25 color, x26 text, x27 right-hand text, x28 sprite
    mov x27, #0
    cmp w24, #1
    b.eq 1f
    b.hi 2f
    TR x26, "multiplayer.status.pinging"
    ADR x9, _gui                    ; the bars bounce, each row two steps on
    ldr x9, [x9, #GU_NOW]
    MOV32 w10, 100000000
    udiv x9, x9, x10
    add w9, w9, w23, lsl #1
    and w9, w9, #7
    mov w10, #8
    sub w10, w10, w9
    cmp w9, #4
    csel w0, w10, w9, hi
    add w0, w0, #1
    bl num
    mov x1, x0
    CSTR x0, "gui/sprites/server_list/pinging_"
    bl join
    mov x28, x0
    b 5f
1:  ldr x26, [x20, #SV_MOTD]
    ldp w9, w10, [x20, #SV_ONLINE]  ; multiplayer.rs player_count: dark grey, the numbers grey
    orr w9, w9, w10
    tbz w9, #31, 11f
    TR x1, "multiplayer.status.unknown"
    b 12f
11: ldrsw x0, [x20, #SV_ONLINE]
    bl num
    mov x1, x0
    CSTR x0, "\302\2477"
    bl join
    CSTR x1, "\302\2478"
    bl join
    mov x27, x0
    ldrsw x0, [x20, #SV_MAX]
    bl num
    mov x1, x0
    CSTR x0, "\302\2477"
    bl join
    mov x24, x0
    TR x9, "multiplayer.status.player_count"
    mov x0, x9
    mov x1, x27
    mov x2, x24
    bl fmt2
    mov x1, x0
12: CSTR x0, "\302\2478"
    bl join
    mov x27, x0
    ldr w9, [x20, #SV_PING]
    mov w0, #5
    cmp w9, #150
    cset w10, hs
    sub w0, w0, w10
    cmp w9, #300
    cset w10, hs
    sub w0, w0, w10
    cmp w9, #600
    cset w10, hs
    sub w0, w0, w10
    cmp w9, #1000
    cset w10, hs
    sub w0, w0, w10
    bl num
    mov x1, x0
    CSTR x0, "gui/sprites/server_list/ping_"
    bl join
    mov x28, x0
    b 5f
2:  cmp w24, #3
    b.eq 3f
    TR x26, "multiplayer.status.cannot_connect"
    MOV32 w25, 0xff0000ff
    CSTR x28, "gui/sprites/server_list/unreachable"
    b 5f
3:  ldr x26, [x20, #SV_MOTD]
    ldr x1, [x20, #SV_VERSION]
    cbz x1, 31f
    CSTR x0, "\302\247c"
    bl join
    mov x27, x0
31: CSTR x28, "gui/sprites/server_list/incompatible"
5:  cbz x26, 6f
    sub sp, sp, #64
    mov x0, x26
    mov w1, #267
    mov w2, #2
    mov x3, sp
    bl _text_wrap
    mov w24, w0
    mov w26, #0
51: cmp w26, w24
    b.hs 52f
    mov w9, #TL_SIZE
    mov x10, sp
    umaddl x0, w26, w9, x10
    add w1, w21, #35
    add w2, w22, #12
    add w9, w26, w26, lsl #3
    add w2, w2, w9
    mov w3, w25
    mov w4, #TF_SHADOW
    bl _text_line
    add w26, w26, #1
    b 51b
52: add sp, sp, #64
6:  mov w23, #286
    add w23, w23, w21               ; 305 - 4 - 15
    mov x0, x28
    bl _gui_texd
    mov w1, w23
    mov w2, w22
    mov w3, #10
    mov w4, #8
    mov w5, #-1
    bl _gui_picture
    cbz x27, 7f
    mov x0, x27
    bl _text_width
    sub w1, w23, w0
    sub w1, w1, #5
    mov x0, x27
    add w2, w22, #1
    MOV32 w3, GREY
    mov w4, #TF_SHADOW
    bl _text_draw
7:  bl under
    cmp x0, x19
    b.ne 9f
    mov w0, w21
    mov w1, w22
    mov w2, #32
    mov w3, #32
    MOV32 w4, 0xa0909090
    bl _gui_fill
    ldr w0, [x19, #WG_ID]
    bl in_icon
    mov w23, w0                     ; on it, and where: w24 right half, w25 lower half
    cmp w1, #16
    cset w24, ge
    cmp w2, #16
    cset w25, ge
    and w1, w23, w24
    CSTR x0, "gui/sprites/server_list/join"
    mov w2, w21
    mov w3, w22
    bl lit
    bic w23, w23, w24
    ldr w26, [x19, #WG_VAL]
    cbz w26, 8f
    bic w1, w23, w25
    CSTR x0, "gui/sprites/server_list/move_up"
    mov w2, w21
    mov w3, w22
    bl lit
8:  UI w9, UI_NSERVERS
    add w26, w26, #1
    cmp w26, w9
    b.hs 9f
    and w1, w23, w25
    CSTR x0, "gui/sprites/server_list/move_down"
    mov w2, w21
    mov w3, w22
    bl lit
9:  LEAVE

; ---- add or edit a server, and direct connection
; valid(cstr address) -> w0 1 when it can be connected to
valid:
    ENTER 272
    mov x1, sp
    mov x2, #256
    add x3, sp, #256
    bl _lists_addr
    LEAVE
.section __TEXT,__fallback,regular,pure_instructions
screens_weak:
    nop
.globl _lists_addr
.weak_definition _lists_addr
.p2align 2
_lists_addr:                        ; without lists.s: anything that is not blank
    stp x29, x30, [sp, #-16]!
    bl blank
    eor w0, w0, #1
    ldp x29, x30, [sp], #16
    ret
.globl _mmenu_title
.weak_definition _mmenu_title
.p2align 2
_mmenu_title:                       ; without mountmenu.s
    adr x0, 1f
    ret
1:  .long 0
.text
b_svedit:
    BEGIN
    LDV w20, sv_edit
    cbnz w20, 1f
    TITLE "manageServer.add.title", 17
    b 2f
1:  TITLE "manageServer.edit.title", 17
2:  TR x2, "manageServer.enterName"
    ADDW WK_TEXT, #-1, w26, -99, w24, 53, #0, #9
    COLOR GRAY
    TR x2, "manageServer.enterIp"
    ADDW WK_TEXT, #-1, w26, -99, w24, 94, #0, #9
    COLOR GRAY
    HINT te_name
    HINT te_addr
    FLD te_name, 1, w26, -100, w24, 66, 200
    FLD te_addr, 3, w26, -100, w24, 106, 200
    lsr w19, w28, #2
    TR x1, "manageServer.resourcePack.prompt"
    LABELED "manageServer.resourcePack"
    ADDW WK_BUTTON, #11, w26, -100, w19, 72, #200, #20, WF_OFF
    BTN 10, "gui.done", w26, -100, w19, 114, 200
    mov x20, x0
    ADR x0, tb_addr
    bl valid
    cmp w0, #0
    mov x0, x20
    OFFIF eq
    BTN 2, "gui.cancel", w26, -100, w19, 138, 200
    END
a_svedit:
    ENTER
    cmp w0, #10
    b.ne 9f
    ADR x1, tb_name
    ADR x2, tb_addr
    LDV w9, sv_edit
    cbnz w9, 1f
    ACT UA_SV_ADD
    b 9f
1:  bl server
    cbz x0, 9f
    mov x1, x0
    ADR x2, tb_name
    ADR x3, tb_addr
    ACT UA_SV_EDIT
9:  bl _ui_back
    LEAVE
b_direct:
    BEGIN
    TITLE "selectServer.direct", 20
    TR x2, "manageServer.enterIp"
    ADDW WK_TEXT, #-1, w26, -99, w24, 100, #0, #9
    COLOR GRAY
    HINT te_addr
    FLD te_addr, 1, w26, -100, w24, 116, 200
    lsr w19, w28, #2
    BTN 10, "selectServer.select", w26, -100, w19, 108, 200
    mov x20, x0
    ADR x0, tb_addr
    bl valid
    cmp w0, #0
    mov x0, x20
    OFFIF eq
    BTN 2, "gui.cancel", w26, -100, w19, 132, 200
    END
a_direct:
    cmp w0, #2
    b.eq _ui_back
    cmp w0, #10
    b.ne 1f
    ADR x1, tb_addr
    mov w0, #UA_CONNECT
    b tell
1:  ret

; ---- connecting, disconnected, loading
; _ui_status(cstr): what the connecting and the loading screen say
FN _ui_status
    mov x1, x0
    ADR x0, tx_body
    mov x2, #4096
    b _strlcpy
; _ui_connecting(cstr text, or 0 for the usual one)
FN _ui_connecting
    BEGIN
    cbnz x0, 1f
    TR x0, "connect.connecting"
1:  bl _ui_status
    mov w0, #SC_CONNECT
    bl _ui_show
    END
; _ui_loading(cstr text, or 0): a world is being opened or saved. After it UI_PROGRESS 0..1 shows a bar, and
; _ui_chunks[0] = 1 the map of chunks
; _ui_travel(w0 0 other, 1 to or from the nether, 2 the end): the same screen on the way to another dimension.
; level_loading.rs reason_for_respawn: 0 after a death; the nether goes first
FN _ui_loading
    mov w1, #0
    b 5f
FN _ui_travel
    mov w1, w0
    mov x0, #0
5:  BEGIN
    STV w1, ld_reason
    STV wzr, _ui_chunks
    fmov s0, #-1.0
    adrp x9, _ui@PAGE+UI_PROGRESS
    str s0, [x9, _ui@PAGEOFF+UI_PROGRESS]
    cbnz x0, 1f
    TR x0, "multiplayer.downloadingTerrain"
1:  bl _ui_status
    mov w0, #SC_LOADING
    bl _ui_only
    END
; _ui_lost(cstr title or 0, cstr reason): closes everything; its button leads back to the server list
FN _ui_lost
    ENTER
    mov x19, x1
    cbnz x0, 1f
    TR x0, "disconnect.lost"
1:  mov x1, x0
    ADR x0, tx_title
    mov x2, #256
    bl _strlcpy
    mov x0, x19
    bl _ui_status
    mov w0, #SC_TITLE
    bl _ui_only
    bl _ui_servers
    mov w0, #SC_LOST
    bl _ui_show
    LEAVE
b_connect:
    BEGIN
    lsr w19, w28, #1
    ADR x2, tx_body
    ADDW WK_CTEXT, #-1, w26, 0, w19, -50, #0, #9
    lsr w19, w28, #2
    BTN 2, "gui.cancel", w26, -100, w19, 132, 200
    END
a_connect:
    b _ui_back
x_connect:
    mov w0, #UA_CANCEL
    b tell
b_loading:
    ret
; level_loading.rs draw, screen_backgrounds.rs draw_level_loading_background
.globl _ui_chunks, _ui_swirl
.zerofill __DATA,__common,_ui_chunks,4+17*17,2 ; u32 1 = there is a map; u8 [x][z] from the north-west: 0 no chunk, else 1 + a number of ld_colors
.zerofill __DATA,__common,_ui_swirl,8,3    ; fn(): draws a portal over everything, or 0
.zerofill __DATA,__bss,ld_reason,4,2
.section __TEXT,__const
.p2align 2
ld_colors:                                  ; LevelLoadingScreen.COLORS, 0xAABBGGRR
    .long 0xff000000, 0xff545454, 0xff999999, 0xff91615f, 0xff52b280, 0xff723530
    .long 0xff00c621, 0xffcccccc, 0xffa0e0ff, 0xff6060f2, 0xffffffff
.text
h_loading:
    BEGIN
    LDV w9, ld_reason
    cbz w9, 9f
    cmp w9, #1
    b.ne 1f
    LDV x9, _ui_swirl
    cbz x9, 1f
    blr x9
    END
1:  ADR x9, _gui
    ldp w2, w3, [x9, #GU_W]
    mov w0, #0
    mov w1, #0
    MOV32 w4, 0xff141414
    bl _gui_fill
9:  END
o_loading:
    ENTER
    ADR x9, _gui
    ldp w19, w20, [x9, #GU_W]
    lsr w19, w19, #1
    lsr w20, w20, #1
    sub w21, w20, #50               ; where the text is
    LDV w9, _ui_chunks
    cbz w9, 3f
    sub w21, w20, #43
    ADR x22, _ui_chunks+4
    ADR x23, ld_colors
    mov w24, #0
1:  mov w25, #0
2:  ldrb w9, [x22], #1
    cmp w9, #10
    csel w9, w9, wzr, ls
    ldr w4, [x23, w9, uxtw #2]
    sub w0, w19, #17
    add w0, w0, w24, lsl #1
    sub w1, w20, #17
    add w1, w1, w25, lsl #1
    mov w2, #2
    mov w3, #2
    bl _gui_fill
    add w25, w25, #1
    cmp w25, #17
    b.lo 2b
    add w24, w24, #1
    cmp w24, #17
    b.lo 1b
3:  ADR x0, tx_body
    mov w1, w19
    mov w2, w21
    mov w3, #-1
    mov w4, #TF_SHADOW
    bl _text_center
    UI s8, UI_PROGRESS
    fcmp s8, #0.0
    b.lt 9f
    sub w0, w19, #100
    add w1, w21, #12
    mov w2, #200
    mov w3, #2
    MOV32 w4, 0xff000000
    bl _gui_fill
    mov w9, #200
    scvtf s0, w9
    fmul s0, s8, s0
    fcvtas w2, s0
    cmp w2, w9
    csel w2, w2, w9, lo
    cbz w2, 9f
    sub w0, w19, #100
    add w1, w21, #12
    mov w3, #2
    MOV32 w4, 0xff00ff00
    bl _gui_fill
9:  LEAVE
; lines_of(cstr, w1 width, w2 first y): one centred text per line -> w0 lines. For build functions: the
; middle comes in w26. At most 32 lines
lines_of:
    ENTER 32*TL_SIZE
    mov w21, w2
    mov w2, #32
    mov x3, sp
    bl _text_wrap
    mov w20, w0
    mov w19, #0
1:  cmp w19, w20
    b.hs 9f
    mov w9, #TL_SIZE
    mov x10, sp
    umaddl x22, w19, w9, x10
    bl room
    mov x23, x0
    mov x1, x0
    mov x0, x22
    bl _text_codes                  ; a color goes on in the next line
    ldr x1, [x22, #TL_PTR]
    ldr w2, [x22, #TL_LEN]
    mov w9, #2000
    cmp w2, w9
    csel w2, w9, w2, hi
    strb wzr, [x0, x2]
    bl _memcpy
    mov x0, x23
    bl taken
    mov x2, x23
    ADDW WK_CTEXT, #-1, w26, 0, w21, 0, #0, #9
    add w21, w21, #9
    add w19, w19, #1
    b 1b
9:  mov w0, w20
    LEAVE
; count_of(cstr, w1 width) -> w0 lines, w1 as given
count_of:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    sub sp, sp, #32*TL_SIZE
    mov w2, #32
    mov x3, sp
    bl _text_wrap
    mov sp, x29
    ldr w1, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
b_lost:
    BEGIN
    ADR x0, tx_body
    sub w1, w27, #50
    bl count_of
    add w20, w0, w0, lsl #3         ; 9 a line
    sub w19, w28, #29+20+24
    sub w19, w19, w20
    asr w19, w19, #1
    ADR x2, tx_title
    ADDW WK_CTEXT, #-1, w26, 0, w19, 10, #0, #9
    ADR x0, tx_body
    sub w1, w27, #50
    add w2, w19, #39
    bl lines_of
    add w19, w19, w20
    BTN 2, "gui.toMenu", w26, -100, w19, 51, 200
    END
a_lost:
    b _ui_back

; ---- a question with two answers
; confirm(cstr title, cstr text, cstr yes, cstr no, x4 fn(w0 1 yes, 0 no)). The text is copied, the others
; come from _gui_tr
confirm:
    ENTER
    mov x19, x1
    STV x2, cf_yes
    STV x3, cf_no
    STV x4, cf_fn
    mov x1, x0
    ADR x0, tx_title
    mov x2, #256
    bl _strlcpy
    mov x0, x19
    bl _ui_status
    mov w0, #SC_CONFIRM
    bl _ui_show
    LEAVE
b_confirm:
    BEGIN
    ADR x0, tx_body
    sub w1, w27, #50
    bl count_of
    ADR x9, tx_body
    ldrb w9, [x9]
    cmp w9, #0
    csel w0, wzr, w0, eq
    add w20, w0, w0, lsl #3
    sub w19, w28, #61
    sub w19, w19, w20
    asr w19, w19, #1
    ADR x2, tx_title
    ADDW WK_CTEXT, #-1, w26, 0, w19, 0, #0, #9
    cbz w20, 1f
    ADR x0, tx_body
    sub w1, w27, #50
    add w2, w19, #17
    bl lines_of
1:  add w19, w19, w20
    LDV x2, cf_yes
    ADDW WK_BUTTON, #10, w26, -152, w19, 41, #150, #20
    LDV x2, cf_no
    ADDW WK_BUTTON, #2, w26, 2, w19, 41, #150, #20
    END
a_confirm:
    stp x29, x30, [sp, #-16]!
    cmp w0, #10
    cset w9, eq
    str w9, [sp, #-16]!
    bl _ui_back
    ldr w0, [sp], #16
    LDV x9, cf_fn
    blr x9
    ldp x29, x30, [sp], #16
    ret

; ---- pause menu
b_pause:
    BEGIN
    sub w19, w27, #212
    asr w19, w19, #1
    sub w20, w28, #166
    asr w20, w20, #2
    TITLE "menu.game", 40
    BTN 10, "menu.returnToGame", w19, 4, w20, 50, 204
    BTN 11, "gui.advancements", w19, 4, w20, 74, 98
    LDV x9, _ui_adv
    cbnz x9, 4f
    mov w9, #WF_OFF
    str w9, [x0, #WG_FLAGS]
4:
    BTN 12, "gui.stats", w19, 110, w20, 74, 98
    LDV x9, _ui_stats
    cbnz x9, 3f
    mov w9, #WF_OFF
    str w9, [x0, #WG_FLAGS]
3:
    ICON 13, "friends/friends", "gui.friends.open", w19, 60, w20, 98, WF_OFF
    ICON 14, "pause_menu/other_players", "menu.other_players", w19, 84, w20, 98, WF_OFF
    ICON 15, "pause_menu/bug", "menu.reportBugs", w19, 108, w20, 98, WF_OFF
    ICON 17, "pause_menu/feedback", "menu.sendFeedback", w19, 132, w20, 98, WF_OFF
    BTN 16, "menu.options", w19, 4, w20, 122, 98
    BTN 18, "options.worldOptions.button", w19, 110, w20, 122, 98, WF_OFF
    UI w9, UI_FLAGS
    tbz w9, #4, 1f
    BTN 19, "menu.disconnect", w19, 4, w20, 146, 204
    b 2f
1:  BTN 19, "menu.returnToMenu", w19, 4, w20, 146, 204
2:  END
a_pause:
    cmp w0, #10
    b.eq _ui_back
    mov w9, w0
    mov w0, #SC_OPTIONS
    cmp w9, #16
    b.eq _ui_show
    cmp w9, #11
    b.eq _ui_advancements
    cmp w9, #12
    b.eq _ui_statistics
    cmp w9, #19
    b.ne 1f
    mov w0, #UA_LEAVE
    b tell
1:  ret

; ---- advancements. The screen is advui.s, which is asked through _ui_adv: fn(w0 AQ_*), or 0: there are none
.globl _ui_adv
.zerofill __DATA,__common,_ui_adv,8,3
.set AQ_OPEN, 0
.set AQ_BACK, 1
.set AQ_OVER, 2
.set AQ_DOWN, 3
.set AQ_UP, 4
.set AQ_WHEEL, 5
.set AQ_CLOSE, 6
adv:LDV x9, _ui_adv
    br x9
; _ui_advancements(): opens them, from the game or over the pause menu
FN _ui_advancements
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    LDV x9, _ui_adv
    cbz x9, 1f
    mov w0, #AQ_OPEN
    blr x9
    mov w0, #SC_ADV
    bl _ui_show
1:  ldp x29, x30, [sp], #16
    ret
b_adv:
    BEGIN
    BTN 2, "gui.done", w26, -100, w28, -27, 200
    END
h_adv:
    mov w0, #AQ_BACK
    b adv
o_adv:
    mov w0, #AQ_OVER
    b adv
x_adv:
    mov w0, #AQ_CLOSE
    b adv
k_adv:                                      ; its key closes it, as Escape does
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, w0
    mov w0, #KB_ADV
    bl is_key
    cbz w0, 1f
    bl _ui_back
    mov w0, #1
1:  ldp x29, x30, [sp], #16
    ret

; ---- statistics. game/interface/stats_screen.rs
; _ui_stats: fn(w0 SBT_*, w1 id) -> w0 value, or 0: there are none; const cstr[78]: the names of the custom ones
.globl _ui_stats
.zerofill __DATA,__common,_ui_stats,16,3
.set ST_CUSTOM, 78
.set ST_MAXITEM, 8192
.set ST_MAXMOB, 1024
.zerofill __DATA,__bss,st_tab,4,2           ; 0 general, 1 items, 2 mobs
.zerofill __DATA,__bss,st_sort,4,2          ; column + 1, or 0
.zerofill __DATA,__bss,st_order,4,2         ; -1 the most first, 1 the least
.zerofill __DATA,__bss,st_fresh,4,2         ; 1 = the rows are read anew
.zerofill __DATA,__bss,st_when,8,3
.zerofill __DATA,__bss,st_n,3*4,2           ; rows of each tab
.zerofill __DATA,__bss,st_custom,16*ST_CUSTOM,3 ; cstr label, u64 number
.zerofill __DATA,__bss,st_items,8*ST_MAXITEM,3  ; u32 item, u32 value + 1 of the sorted column
.zerofill __DATA,__bss,st_mobs,4*ST_MAXMOB,2
.zerofill __DATA,__bss,st_seen,ST_MAXITEM,3
.zerofill __DATA,__bss,st_names,8,3         ; const u8 *records whose first word is the name, for st_byname
.zerofill __DATA,__bss,st_unit,4,2          ; and how long one is
.section __TEXT,__const
st_types: .byte SBT_MINED, SBT_BROKEN, SBT_CRAFTED, SBT_USED, SBT_PICKED_UP, SBT_DROPPED
st_rowh: .byte 14, 22, 36
.text
VALS st_tabs, "stat.generalButton", "stat.itemsButton", "stat.mobsButton"
VALS st_heads, "gui/sprites/statistics/block_mined", "gui/sprites/statistics/item_broken", "gui/sprites/statistics/item_crafted", "gui/sprites/statistics/item_used", "gui/sprites/statistics/item_picked_up", "gui/sprites/statistics/item_dropped"
VALS st_tips, "stat_type.minecraft.mined", "stat_type.minecraft.broken", "stat_type.minecraft.crafted", "stat_type.minecraft.used", "stat_type.minecraft.picked_up", "stat_type.minecraft.dropped"
; _ui_statistics(): opens them. Tells UA_STATS first: a server is asked for them
FN _ui_statistics
    BEGIN
    LDV x9, _ui_stats
    cbz x9, 1f
    STV wzr, st_tab
    STV wzr, st_sort
    mov w9, #1
    STV w9, st_fresh
    ACT UA_STATS
    mov w0, #SC_STATS
    bl _ui_show
1:  END
; stat(w0 SBT_*, w1 id) -> w0
stat:
    LDV x9, _ui_stats
    br x9
; st_value(w0 column, w1 item) -> w0 value, -1 for what no block is
st_value:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    cbnz w0, 1f
    mov w0, w1
    bl _item_rec
    cbz x0, 2f
    ldrh w1, [x0, #IT_BLOCK]
    subs w1, w1, #1
    b.lo 2f
    stp wzr, w1, [sp, #16]
1:  ldp w0, w1, [sp, #16]
    ADR x9, st_types
    ldrb w0, [x9, w0, uxtw]
    bl stat
    b 3f
2:  mov w0, #-1
3:  ldp x29, x30, [sp], #32
    ret
st_bylabel:
    ldr x0, [x0]
    ldr x1, [x1]
    b _strcmp
; by the name of st_names' record
st_byname:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr w1, [x1]
    str x1, [sp, #16]
    ldr w0, [x0]
    bl 1f
    ldr x1, [sp, #16]
    str x0, [sp, #16]
    mov w0, w1
    bl 1f
    mov x1, x0
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    b _strcmp
1:  LDV x9, st_names
    LDV w10, st_unit
    umaddl x9, w0, w10, x9
    ldr w0, [x9]
    b strs
st_byvalue:                                 ; then by number
    ldr x9, [x0]
    ldr x10, [x1]
    cmp x9, x10
    cset w0, hi
    csinv w0, w0, wzr, hs
    ret
; st_read(): the rows of the three tabs
st_read:
    ENTER 16
    ; general: by what they are called
    ADR x19, st_custom
    ADR x20, _ui_stats
    ldr x20, [x20, #8]
    mov w21, #0
1:  CSTR x0, "stat.minecraft."
    ldr x1, [x20, w21, uxtw #3]
    bl key2
    stp x0, x21, [x19], #16
    add w21, w21, #1
    cmp w21, #ST_CUSTOM
    b.lo 1b
    ADR x0, st_custom
    mov x1, #ST_CUSTOM
    mov x2, #16
    ADR x3, st_bylabel
    bl _qsort
    ADR x22, st_n
    mov w9, #ST_CUSTOM
    str w9, [x22]
    ; items: column after column, each by the names of what it counts
    ADR x0, st_seen
    mov x1, #ST_MAXITEM
    bl _bzero
    ADR x19, st_items
    mov w20, #0                     ; rows
    mov w21, #0                     ; column
2:  mov w0, #SEC_ITEMS
    mov w23, #IT_SIZE
    cbnz w21, 21f
    mov w0, #SEC_BLOCKS
    mov w23, #BK_SIZE
21: mov x1, sp
    bl _pack_sec
    cbz x0, 9f
    mov x24, x0
    STV x0, st_names
    STV w23, st_unit
    ldr x9, [sp]
    udiv x25, x9, x23               ; how many there are
    mov w26, #0
    mov w27, w20                    ; the first of this column
3:  cmp w26, w25
    b.hs 5f
    ADR x9, st_types
    ldrb w0, [x9, w21, uxtw]
    mov w1, w26
    bl stat
    cmp w0, #0
    b.le 4f
    mov w9, #ST_MAXITEM-1
    cmp w20, w9
    b.hs 4f
    add x9, x19, w20, uxtw #3
    str w26, [x9]
    add w20, w20, #1
4:  add w26, w26, #1
    b 3b
5:  add x0, x19, w27, uxtw #3
    sub w1, w20, w27
    mov x2, #8
    ADR x3, st_byname
    bl _qsort
    mov w9, w27                     ; blocks become items; each once
    ADR x13, st_seen
6:  cmp w9, w20
    b.hs 8f
    add x10, x19, w9, uxtw #3
    ldr w10, [x10]
    add w9, w9, #1
    cbnz w21, 7f
    umaddl x11, w10, w23, x24
    ldrh w10, [x11, #BK_ITEM]
7:  cbz w10, 6b
    mov w12, #ST_MAXITEM
    cmp w10, w12
    b.hs 6b
    ldrb w11, [x13, w10, uxtw]
    cbnz w11, 6b
    mov w11, #1
    strb w11, [x13, w10, uxtw]
    add x11, x19, w27, uxtw #3
    str w10, [x11]
    add w27, w27, #1
    b 6b
8:  mov w20, w27
    add w21, w21, #1
    cmp w21, #6
    b.lo 2b
    LDV w21, st_sort
    cbz w21, 9f
    mov w23, #0
81: cmp w23, w20
    b.hs 82f
    add x24, x19, w23, uxtw #3
    sub w0, w21, #1
    ldr w1, [x24]
    bl st_value
    add w0, w0, #1
    str w0, [x24, #4]               ; a u64 of value and number
    add w23, w23, #1
    b 81b
82: mov x0, x19
    mov w1, w20
    mov x2, #8
    ADR x3, st_byvalue
    bl _qsort
    LDV w9, st_order
    tbz w9, #31, 9f
    mov w9, #0
    mov w10, w20
83: subs w10, w10, #1
    b.lo 9f
    cmp w9, w10
    b.hs 9f
    ldr x11, [x19, w9, uxtw #3]
    ldr x12, [x19, w10, uxtw #3]
    str x12, [x19, w9, uxtw #3]
    str x11, [x19, w10, uxtw #3]
    add w9, w9, #1
    b 83b
9:  str w20, [x22, #4]
    ; mobs: in the order of their numbers
    mov w0, #SEC_ENTTYPES
    mov x1, sp
    bl _pack_sec
    mov w20, #0
    cbz x0, 99f
    ldr x9, [sp]
    mov x10, #ET_SIZE
    udiv x21, x9, x10
    ADR x19, st_mobs
    mov w23, #0
91: cmp w23, w21
    b.hs 99f
    cmp w20, #ST_MAXMOB
    b.hs 99f
    mov w0, #SBT_KILLED
    mov w1, w23
    bl stat
    cmp w0, #0
    b.gt 92f
    mov w0, #SBT_KILLED_BY
    mov w1, w23
    bl stat
    cmp w0, #0
    b.le 93f
92: str w23, [x19, w20, uxtw #2]
    add w20, w20, #1
93: add w23, w23, #1
    b 91b
99: str w20, [x22, #8]
    LEAVE
; st_left() -> w0 left end of the list, 280 wide. Leaf
st_left:
    ADR x9, _gui
    ldr w9, [x9, #GU_W]
    sub w9, w9, #280
    asr w0, w9, #1
    ret
b_stats:
    ENTER
    ADR x9, _gui
    ldr x10, [x9, #GU_NOW]
    LDV x11, st_when
    LDV w12, st_fresh
    sub x13, x10, x11
    MOV32 w14, 500000000            ; what a server answers comes later; our own go on
    cmp x13, x14
    ccmp w12, #0, #0, ls
    b.eq 1f
    STV x10, st_when
    STV wzr, st_fresh
    bl st_read
1:  mov w9, #24
    STV w9, ls_top
    bl st_left
    mov w23, w0
    add w9, w0, #286
    STV w9, ls_bar
    LDV w22, st_tab
    ADR x9, st_n
    ldr w10, [x9, w22, uxtw #2]
    cmp w22, #1
    cinc w10, w10, eq               ; the head
    ADR x9, st_rowh
    ldrb w9, [x9, w22, uxtw]
    mul w9, w9, w10
    add w9, w9, #4
    STV w9, ls_content
    mov w9, #400                    ; fn tabs: a third of at most 400 - 28, rounded to an even number
    cmp w27, w9
    csel w9, w27, w9, lt
    sub w9, w9, #28
    mov w10, #6
    add w9, w9, #3
    udiv w20, w9, w10
    lsl w20, w20, #1
    add w9, w20, w20, lsl #1
    sub w9, w27, w9
    asr w19, w9, #1
    mov w21, #0
2:  ADR x0, st_tabs
    mov w1, w21
    bl val
    mov x2, x0
    madd w9, w21, w20, w19
    add w10, w21, #30
    ADDW WK_TAB, w10, w9, 0, w24, 0, w20, #24
    ADR x9, st_n
    ldr w9, [x9, w21, uxtw #2]
    mov w10, #WF_OFF
    cmp w9, #0
    csel w10, w10, wzr, eq
    cmp w21, w22
    mov w11, #WF_ON
    csel w11, w11, wzr, eq
    orr w10, w10, w11
    str w10, [x0, #WG_FLAGS]
    cbnz w9, 3f
    mov x25, x0
    TR x9, "gui.stats.none_found"
    str x9, [x25, #WG_TIP]
3:  add w21, w21, #1
    cmp w21, #3
    b.lo 2b
    LDV w9, ls_scroll               ; only rows that are whole in sight are there
    cmp w22, #1
    ccmp w9, #4, #0, eq
    b.gt 5f
    cmp w22, #1
    b.ne 5f
    mov w21, #0                     ; what sorts
4:  mov w9, #40
    madd w9, w21, w9, w23
    add w10, w21, #40
    mov x2, #0
    ADDW WK_HIT, w10, w9, 57, w24, 5, #18, #18, WF_LIST
    mov x25, x0
    ADR x0, st_tips
    mov w1, w21
    bl val
    str x0, [x25, #WG_TIP]
    add w21, w21, #1
    cmp w21, #6
    b.lo 4b
5:  sub w19, w28, #27
    BTN 2, "gui.done", w26, -100, w19, 0, 200
    LEAVE
a_stats:
    cmp w0, #2
    b.eq _ui_back
    subs w9, w0, #40
    b.lo 1f
    add w9, w9, #1                  ; sortByColumn: the most first, the least first, not at all
    LDV w10, st_sort
    LDV w11, st_order
    mov w12, #-1
    cmp w9, w10
    b.ne 2f
    mov w12, #1
    tbnz w11, #31, 2f
    mov w9, #0
2:  STV w9, st_sort
    STV w12, st_order
    b 3f
1:  sub w9, w0, #30
    LDV w10, st_tab
    cmp w9, w10
    b.eq 4f
    STV w9, st_tab
    STV wzr, ls_scroll
3:  mov w9, #1
    STV w9, st_fresh
4:  ret
; k_stats(w0 key, w1 mods): with Control, Tab and the digits choose a tab. TabNavigationBar.keyPressed
k_stats:
    BEGIN
    tbz w1, #1, 8f                  ; IM_CMD
    ADR x11, st_n
    LDV w9, st_tab
    cmp w0, #VK_TAB
    b.ne 3f
    mov w10, #1
    tst w1, #1                      ; IM_SHIFT
    cinc w10, w10, ne               ; one back is two on
1:  add w9, w9, w10
    cmp w9, #3
    b.lo 2f
    sub w9, w9, #3
2:  ldr w12, [x11, w9, uxtw #2]
    cbz w12, 1b
    b 5f
3:  ADR x10, st_digits
    mov w12, #0
4:  ldrb w13, [x10, w12, uxtw]
    cmp w13, w0
    b.eq 41f
    add w12, w12, #1
    cmp w12, #20
    b.lo 4b
    b 8f
41: cmp w12, #10
    sub w9, w12, #10
    csel w9, w12, w9, lo
    mov w10, #2
    cmp w9, #2
    csel w9, w9, w10, lo
    ldr w12, [x11, w9, uxtw #2]
    cbz w12, 7f
5:  LDV w10, st_tab
    cmp w9, w10
    b.eq 7f
    add w0, w9, #30
    bl a_stats
    ACT UA_CLICK
7:  mov w0, #1
    END
8:  mov w0, #0
    END
.section __TEXT,__const
st_digits: .byte 18, 19, 20, 21, 23, 22, 26, 28, 25, 29 ; 1 to 9 and 0, and those of the keypad (Carbon's Events.h)
    .byte 83, 84, 85, 86, 87, 88, 89, 91, 92, 82
.text
; decimal(d0) -> cstr with two places
decimal:
    CSTR x2, "%.2f"
dec_as:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    str d0, [sp, #-16]!
    add x0, sp, #32
    mov x1, #40
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #16
    bl keep
    ldp x29, x30, [sp], #64
    ret
; thousands(w0) -> cstr
thousands:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    add x9, sp, #63
    strb wzr, [x9]
    cmp w0, #0
    cneg w10, w0, lt
    mov w11, #10
    mov w12, #0
1:  cmp w12, #3
    b.ne 2f
    mov w12, #0
    mov w13, #','
    strb w13, [x9, #-1]!
2:  udiv w13, w10, w11
    msub w14, w13, w11, w10
    add w14, w14, #'0'
    strb w14, [x9, #-1]!
    add w12, w12, #1
    mov w10, w13
    cbnz w10, 1b
    tbz w0, #31, 3f
    mov w13, #'-'
    strb w13, [x9, #-1]!
3:  mov x0, x9
    bl keep
    ldp x29, x30, [sp], #64
    ret
; st_format(w0 STC_*, w1 value) -> cstr. StatFormatter
st_format:
    cmp w0, #STC_PLAY_TIME
    b.lo 1f
    cmp w0, #STC_SNEAK_TIME
    b.ls 3f
    cmp w0, #STC_NAUTILUS_ONE_CM
    b.ls 2f
    cmp w0, #STC_DAMAGE_DEALT
    b.lo 1f
    cmp w0, #STC_DAMAGE_RESISTED
    b.hi 1f
    scvtf d0, w1
    ADR x9, st_tenth
    ldr d1, [x9]
    fmul d0, d0, d1
    b decimal
1:  mov w0, w1
    b thousands
2:  scvtf d0, w1                    ; km, m, cm
    mov w9, #100
    scvtf d1, w9
    fdiv d0, d0, d1
    mov w9, #1000
    scvtf d1, w9
    fdiv d2, d0, d1
    fmov d3, #0.5
    CSTR x3, " km"
    fcmp d2, d3
    b.gt 4f
    CSTR x3, " m"
    fmov d2, d0
    fcmp d2, d3
    b.gt 4f
    stp x29, x30, [sp, #-16]!
    sxtw x0, w1
    bl num
    CSTR x1, " cm"
    bl join
    ldp x29, x30, [sp], #16
    ret
3:  scvtf d0, w1                    ; years, days, hours, minutes
    fmov d1, #20.0
    fdiv d0, d0, d1                 ; seconds
    mov w9, #3600
    scvtf d1, w9
    fdiv d4, d0, d1                 ; hours
    fmov d1, #24.0
    fdiv d5, d4, d1                 ; days
    mov w9, #365
    scvtf d1, w9
    fdiv d2, d5, d1
    fmov d3, #0.5
    CSTR x3, " y"
    fcmp d2, d3
    b.gt 4f
    CSTR x3, " d"
    fmov d2, d5
    fcmp d2, d3
    b.gt 4f
    CSTR x3, " h"
    fmov d2, d4
    fcmp d2, d3
    b.gt 4f
    CSTR x3, " min"
    mov w9, #60
    scvtf d1, w9
    fdiv d2, d0, d1
    fcmp d2, d3
    b.gt 4f
    ; Java writes a double without needless zeros, but one place at least
    stp x29, x30, [sp, #-16]!
    bl decimal
    mov x9, x0
5:  ldrb w10, [x9], #1
    cbnz w10, 5b
    ldrb w10, [x9, #-2]
    cmp w10, #'0'
    b.ne 6f
    strb wzr, [x9, #-2]
6:  CSTR x1, " s"
    bl join
    ldp x29, x30, [sp], #16
    ret
4:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x3, [sp, #16]
    fmov d0, d2
    bl decimal
    ldr x1, [sp, #16]
    bl join
    ldp x29, x30, [sp], #32
    ret
.section __TEXT,__literal8,8byte_literals
.p2align 3
st_tenth: .double 0.1
.text
; st_draw(): the rows, inside the clip of the list
st_draw:
    ENTER 32
    bl st_left
    mov w19, w0
    LDV w20, st_tab
    ADR x9, st_n
    ldr w21, [x9, w20, uxtw #2]     ; rows
    ADR x9, st_rowh
    ldrb w22, [x9, w20, uxtw]
    LDV w23, ls_top
    LDV w9, ls_scroll
    add w23, w23, #4
    sub w23, w23, w9                ; y of the next one
    LDV w24, ls_bottom
    mov w25, #0
    cmp w20, #1
    b.ne 1f
    LDV w9, ls_top                  ; the head; a row shows only when it is whole in sight
    cmp w23, w9
    b.lt 31f
    mov w26, #0
2:  mov w9, #40
    madd w27, w26, w9, w19
    add w27, w27, #57
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_MX]
    sub w10, w10, w27
    sub w11, w11, w23
    sub w11, w11, #1
    cmp w10, #18
    ccmp w11, #18, #2, lo
    CSTR x0, "gui/sprites/container/slot"
    CSTR x9, "gui/sprites/statistics/header"
    csel x0, x9, x0, lo
    bl _gui_tex
    mov w1, w27
    add w2, w23, #1
    bl _gui_icon
    ADR x9, st_heads
    ldr x0, [x9, w26, uxtw #3]
    bl _gui_tex
    mov w1, w27
    add w2, w23, #1
    bl _gui_icon
    LDV w9, st_sort
    sub w9, w9, #1
    cmp w9, w26
    b.ne 3f
    LDV w9, st_order
    CSTR x0, "gui/sprites/statistics/sort_up"
    CSTR x10, "gui/sprites/statistics/sort_down"
    cmp w9, #0
    csel x0, x10, x0, lt
    bl _gui_tex
    mov w1, w27
    add w2, w23, #1
    bl _gui_icon
3:  add w26, w26, #1
    cmp w26, #6
    b.lo 2b
31: add w23, w23, w22
1:  cmp w25, w21
    b.hs 9f
    add w9, w23, w22
    cmp w9, w24
    b.gt 9f
    LDV w10, ls_top
    cmp w23, w10
    b.lt 8f
    cmp w20, #1
    b.eq 5f
    b.hi 6f
    ADR x9, st_custom               ; name and number
    add x9, x9, w25, uxtw #4
    ldp x26, x27, [x9]
    MOV32 w28, 0xffbababa
    tst w25, #1
    csinv w28, w28, wzr, ne
    mov x0, x26
    add w1, w19, #2
    add w2, w23, #3
    mov w3, w28
    mov w4, #TF_SHADOW
    bl _text_draw
    mov w0, #SBT_CUSTOM
    mov w1, w27
    bl stat
    mov w1, w0
    mov w0, w27
    bl st_format
    mov x26, x0
    bl _text_width
    add w1, w19, #276
    sub w1, w1, w0
    mov x0, x26
    add w2, w23, #3
    mov w3, w28
    mov w4, #TF_SHADOW
    bl _text_draw
    b 8f
5:  CSTR x0, "gui/sprites/container/slot"
    bl _gui_tex
    add w1, w19, #1
    add w2, w23, #1
    bl _gui_icon
    ADR x9, st_items
    add x9, x9, w25, uxtw #3
    ldr w27, [x9]
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x0, sp
    mov w1, w27
    mov w2, #1
    bl _item_set
    mov x0, sp
    add w1, w19, #2
    add w2, w23, #2
    bl _gui_item
    mov x0, sp
    bl _item_clear
    MOV32 w28, 0xffbababa
    tst w25, #1
    csinv w28, w28, wzr, eq         ; the head is row 0
    mov w26, #0
51: mov w0, w26
    mov w1, w27
    bl st_value
    tbnz w0, #31, 52f
    bl thousands
    b 53f
52: TR x9, "stats.none"
    mov x0, x9
53: str x0, [sp, #32-8]
    bl _text_width
    mov w9, #40
    madd w1, w26, w9, w19
    add w1, w1, #75
    sub w1, w1, w0
    ldr x0, [sp, #32-8]
    add w2, w23, #7
    mov w3, w28
    mov w4, #TF_SHADOW
    bl _text_draw
    add w26, w26, #1
    cmp w26, #6
    b.lo 51b
    b 8f
6:  mov w0, #SEC_ENTTYPES           ; the mob, how many he killed, how often it killed him
    mov x1, #0
    bl _pack_sec
    ADR x9, st_mobs
    ldr w26, [x9, w25, uxtw #2]
    mov w9, #ET_SIZE
    umaddl x9, w26, w9, x0
    ldr w0, [x9, #ET_NAME]
    bl strs
    mov x1, x0
    CSTR x0, "entity."
    bl dotted
    bl _gui_trd
    mov x27, x0
    add w1, w19, #2
    add w2, w23, #1
    mov w3, #-1
    mov w4, #TF_SHADOW
    bl _text_draw
    mov w0, #SBT_KILLED
    mov w1, w26
    bl stat
    mov w28, w0
    cbnz w0, 61f
    TR x9, "stat_type.minecraft.killed.none"
    mov x0, x9
    mov x1, x27
    bl fmt1
    b 62f
61: sxtw x0, w0
    bl num
    str x0, [sp]
    TR x9, "stat_type.minecraft.killed"
    mov x0, x9
    ldr x1, [sp]
    mov x2, x27
    bl fmt2
62: mov w2, #10
    bl 7f
    mov w0, #SBT_KILLED_BY
    mov w1, w26
    bl stat
    mov w28, w0
    cbnz w0, 63f
    TR x9, "stat_type.minecraft.killed_by.none"
    mov x0, x9
    mov x1, x27
    bl fmt1
    b 64f
63: sxtw x0, w0
    bl num
    str x0, [sp]
    TR x9, "stat_type.minecraft.killed_by"
    mov x0, x9
    mov x1, x27
    ldr x2, [sp]
    bl fmt2
64: mov w2, #19
    bl 7f
8:  add w23, w23, w22
    add w25, w25, #1
    b 1b
9:  LEAVE
7:  add w1, w19, #12
    add w2, w2, w23
    MOV32 w3, 0xffbababa
    MOV32 w9, 0xff808080
    cmp w28, #0
    csel w3, w3, w9, gt
    mov w4, #TF_SHADOW
    b _text_draw
; o_stats(): the tooltip of the item the mouse is on, at the corner of its slot
o_stats:
    ENTER 32
    LDV w9, st_tab
    cmp w9, #1
    b.ne 9f
    bl st_left
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_MX]
    LDV w12, ls_top
    LDV w13, ls_bottom
    cmp w11, w12
    b.lt 9f
    cmp w11, w13
    b.ge 9f
    add w19, w0, #1
    sub w10, w10, w19
    cmp w10, #18
    b.hs 9f
    LDV w14, ls_scroll
    add w12, w12, #4
    sub w20, w12, w14               ; the first row
    sub w11, w11, w20
    mov w15, #22
    subs w11, w11, w15
    b.lt 9f
    udiv w21, w11, w15
    msub w9, w21, w15, w11
    sub w9, w9, #1
    cmp w9, #18
    b.hs 9f
    ADR x9, st_n
    ldr w9, [x9, #4]
    cmp w21, w9
    b.hs 9f
    add w9, w21, #1
    madd w20, w9, w15, w20
    LDV w12, ls_top
    cmp w20, w12
    b.lt 9f
    add w9, w20, w15
    LDV w12, ls_bottom
    cmp w9, w12
    b.gt 9f
    ADR x9, st_items
    add x9, x9, w21, uxtw #3
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    ldr w1, [x9]
    mov x0, sp
    mov w2, #1
    bl _item_set
    mov x0, sp
    mov w1, #0
    bl tip_lines
    ADR x0, tl_ptr
    LDV w1, tl_n
    add w2, w19, #18
    add w3, w20, #19
    bl _gui_tooltip
    mov x0, sp
    bl _item_clear
9:  LEAVE

; ---- languages. options_ui/layout.rs Page::Language
.globl _ui_lang
.zerofill __DATA,__common,_ui_lang,8,3      ; fn(w0 LH_*, x1), 0: there are none. language.s
.zerofill __DATA,__bss,lg_center,4,2        ; 1 = the chosen one goes to the middle at the next build
.zerofill __DATA,__bss,lg_pick,8,3          ; const LN*: clicked, not in force yet
.zerofill __DATA,__bss,lg_n,4,2             ; rows that match the search
.zerofill __DATA,__bss,lg_rows,8*512,3      ; const LN* of each
.text
.zerofill __DATA,__bss,lg_note,256,3
; _ui_language(): opens the list
FN _ui_language
    BEGIN
    LDV x9, _ui_lang
    cbz x9, 1f
    ADR x0, te_search
    CSTR x1, ""
    bl _textedit_set
    STV xzr, lg_pick
    mov w9, #1
    STV w9, lg_center
    mov w0, #SC_LANG
    bl _ui_show
1:  END
; lg_code() -> x0 cstr code of the one that is lit
lg_code:
    LDV x9, lg_pick
    cbz x9, 1f
    ldr x0, [x9, #LN_CODE]
    ret
1:  stp x29, x30, [sp, #-16]!
    CSTR x0, "lang"
    bl _opt_find
    mov w1, w0
    UI x0, UI_OPT
    bl _opt_s
    ldp x29, x30, [sp], #16
    ret
b_lang:
    ENTER 16
    mov w9, #36
    STV w9, ls_top
    sub w9, w28, #53
    STV w9, ls_bottom
    add w9, w26, #118
    STV w9, ls_bar
    TITLE "options.language.title", 4
    SEEK "gui.language.search"
    ADR x2, te_search
    mov w9, #15
    str w9, [x2, #TE_H]
    ADDW WK_FIELD, #1, w26, -100, w24, 17, #200, #15, WF_IDLE
    TR x2, "options.languageAccuracyWarning"
    ADR x0, lg_note                 ; as a translated text: %% is one %
    mov x1, #256
    mov x3, #0
    mov w4, #0
    bl _gui_fmt
    ADR x2, lg_note
    sub w19, w28, #45
    ADDW WK_CTEXT, #-1, w26, 0, w19, 0, #0, #9
    MOV32 w9, 0xffbababa
    str w9, [x0, #WG_COLOR]
    sub w19, w28, #28
    BTN 3, "options.font", w26, -154, w19, 0, 150, WF_OFF
    BTN 2, "gui.done", w26, 4, w19, 0, 150
    bl lg_code
    str x0, [sp]
    LDV x9, _ui_lang
    mov w0, #LH_LIST
    blr x9
    mov x19, x0
    mov w20, w1
    ; which match
    ADR x21, lg_rows
    mov w22, #0
    mov w23, #-1                    ; the lit one
1:  cbz w20, 4f
    ldr x0, [x19, #LN_LABEL]
    ADR x1, tb_search
    bl has
    cbnz w0, 2f
    ldr x0, [x19, #LN_CODE]
    ADR x1, tb_search
    bl has
    cbz w0, 3f
2:  ldr x0, [x19, #LN_CODE]
    ldr x1, [sp]
    bl _strcmp
    cmp w0, #0
    csel w23, w22, w23, eq
    str x19, [x21, w22, uxtw #3]
    add w22, w22, #1
3:  add x19, x19, #LN_SIZE
    sub w20, w20, #1
    cmp w22, #512
    b.lo 1b
4:  STV w22, lg_n
    mov w9, #18
    mul w9, w22, w9
    add w9, w9, #4
    STV w9, ls_content
    LDV w9, lg_center               ; AbstractSelectionList.centerScrollOn
    cbz w9, 5f
    STV wzr, lg_center
    tbnz w23, #31, 5f
    mov w9, #18
    mul w9, w23, w9
    add w9, w9, #9
    LDV w10, ls_top
    LDV w11, ls_bottom
    sub w10, w11, w10
    sub w9, w9, w10, lsr #1
    cmp w9, #0
    csel w25, wzr, w9, lt
    bl scroll_max
    cmp w25, w0
    csel w9, w25, w0, lt
    STV w9, ls_scroll
5:  mov w20, #0
6:  cmp w20, w22
    b.hs 9f
    ldr x9, [x21, w20, uxtw #3]
    ldr x2, [x9, #LN_LABEL]
    mov w9, #18
    mul w19, w20, w9
    add w10, w20, #ID_LANG
    ADDW WK_ROW, w10, w26, -110, w19, 2, #220, #18, WF_LIST
    cmp w20, w23
    b.ne 7f
    mov w9, #WF_LIST|WF_ON
    str w9, [x0, #WG_FLAGS]
7:  add w20, w20, #1
    b 6b
9:  LEAVE
; a_lang(w0 id): a row is lit, a second click on it or Done puts it in force
a_lang:
    ENTER
    cmp w0, #2
    b.eq 1f
    subs w9, w0, #ID_LANG
    b.lo 9f
    LDV w10, lg_n
    cmp w9, w10
    b.hs 9f
    ADR x10, lg_rows
    ldr x19, [x10, w9, uxtw #3]
    LDV x9, lg_pick
    STV x19, lg_pick
    cmp x9, x19
    b.ne 9f
1:  LDV x19, lg_pick
    cbz x19, 3f
    CSTR x0, "lang"
    bl _opt_find
    mov w20, w0
    mov w1, w0
    UI x0, UI_OPT
    bl _opt_s
    ldr x1, [x19, #LN_CODE]
    bl _strcmp
    cbz w0, 3f
    LDV x9, _ui_lang
    mov w0, #LH_SET
    ldr x1, [x19, #LN_CODE]
    blr x9
    cbz w0, 3f                      ; it cannot be read: the old one stays
    UI x0, UI_OPT
    mov w1, w20
    ldr x2, [x19, #LN_CODE]
    bl _opt_set_s
    STV wzr, key_n                  ; the keys are sorted by their names
    mov w0, #UA_OPTION
    mov w1, w20
    bl tell
    ACT UA_SAVE
3:  bl _ui_back
9:  LEAVE
; k_lang(w0 key): up and down go through the rows, Return takes the one with the focus
k_lang:
    ENTER
    LDV w19, ui_focus
    LDV w20, lg_n
    cmp w0, #VK_RETURN
    b.eq 5f
    cmp w0, #VK_ENTER
    b.eq 5f
    sub w9, w19, #ID_LANG           ; row, from nowhere to the first
    cmp w0, #VK_DOWN
    b.eq 1f
    cmp w0, #VK_UP
    b.ne 8f
    cmp w9, w20
    b.hs 8f
    cbz w9, 7f
    sub w9, w9, #1
    b 2f
1:  cmp w9, w20
    csinc w9, wzr, w9, hs
    cmp w9, w20
    b.hs 7f
2:  add w10, w9, #ID_LANG
    STV w10, ui_focus
    mov w10, #18                    ; keep it in sight
    mul w9, w9, w10
    LDV w10, ls_scroll
    cmp w9, w10
    csel w10, w9, w10, lt
    LDV w11, ls_top
    LDV w12, ls_bottom
    sub w11, w12, w11
    add w9, w9, #22
    sub w9, w9, w11
    cmp w9, w10
    csel w10, w9, w10, gt
    STV w10, ls_scroll
    b 7f
5:  sub w9, w19, #ID_LANG
    cmp w9, w20
    b.hs 8f
    ADR x10, lg_rows
    ldr x9, [x10, w9, uxtw #3]
    STV x9, lg_pick
    ACT UA_CLICK
    mov w0, #2
    bl a_lang
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; draw_row(const WG*): a language
draw_row:
    ENTER
    mov x19, x0
    ldr w9, [x19, #WG_FLAGS]
    LDV w10, ui_focus
    ldr w11, [x19, #WG_ID]
    cmp w10, w11
    ccmp w9, #WF_LIST, #0, ne
    b.eq 1f
    ldp w0, w1, [x19, #WG_X]
    ldp w2, w3, [x19, #WG_W]
    mov w4, #-1
    bl _gui_fill
    ldp w0, w1, [x19, #WG_X]
    ldp w2, w3, [x19, #WG_W]
    add w0, w0, #1
    add w1, w1, #1
    sub w2, w2, #2
    sub w3, w3, #2
    mov w4, #0xff000000
    bl _gui_fill
1:  ldr x0, [x19, #WG_LABEL]
    ldp w1, w2, [x19, #WG_X]
    ldr w9, [x19, #WG_W]
    add w1, w1, w9, lsr #1
    add w2, w2, #5
    mov w3, #-1
    mov w4, #TF_SHADOW
    bl _text_center
    LEAVE

; ---- resource packs. The lists are packui.s, which is asked through _ui_packs: fn(w0 AQ_*, x1 cstr, w2, s0), or 0: there are none
.globl _ui_packs
.zerofill __DATA,__common,_ui_packs,8,3
.set AQ_COVER, 7
.set AQ_FOLDER, 8
.section __TEXT,__fallback,regular,pure_instructions
.globl _rl_state
.weak_definition _rl_state
_rl_state:                                  ; without rpload.s
    mov w0, #0
    ret
.text
packs:
    LDV x9, _ui_packs
    cbz x9, 1f
    ADR x1, tb_search
    br x9
1:  ret
; _ui_resource_packs(): opens them
FN _ui_resource_packs
    BEGIN
    LDV x9, _ui_packs
    cbz x9, 1f
    ADR x0, te_search
    CSTR x1, ""
    bl _textedit_set
    mov w0, #AQ_OPEN
    bl packs
    mov w0, #SC_PACKS
    bl _ui_show
1:  END
b_packs:                                    ; the line that files can be dropped here is left out: they cannot
    BEGIN
    TITLE "resourcePack.title", 4
    SEEK "gui.packSelection.search"
    ADR x2, te_search
    mov w9, #15
    str w9, [x2, #TE_H]
    ADDW WK_FIELD, #1, w26, -100, w24, 30, #200, #15
    BTN 3, "pack.openFolder", w26, -154, w28, -26, 150
    TIP "pack.folderInfo"
    BTN 2, "gui.done", w26, 4, w28, -26, 150
    END
h_packs:
    LDV w2, ui_focus
    mov w0, #AQ_BACK
    b packs
a_packs:
    cmp w0, #2
    b.eq _ui_back
    cmp w0, #3
    b.ne 1f
    mov w0, #AQ_FOLDER
    b packs
1:  ret
x_packs:
    LDV w2, ui_closing
    mov w0, #AQ_CLOSE
    b packs

; ---- death screen
h_death:
    ENTER
    ADR x9, _gui
    ldp w20, w21, [x9, #GU_W]
    mov w19, #0
1:  cmp w19, w21                    ; from 0x60500000 to 0xa0803030, one row at a time
    b.hs 9f
    mov w9, #0x50
    mov w10, #0x30
    bl 5f
    mov w22, w0
    mov w9, #0
    mov w10, #0x30
    bl 5f
    orr w22, w22, w0, lsl #8
    orr w22, w22, w0, lsl #16
    mov w9, #0x60
    mov w10, #0x40
    bl 5f
    orr w4, w22, w0, lsl #24
    mov w0, #0
    mov w1, w19
    mov w2, w20
    mov w3, #1
    bl _gui_fill
    add w19, w19, #1
    b 1b
9:  LEAVE
5:  mul w10, w10, w19               ; from w9, w10 more at the bottom
    udiv w10, w10, w21
    add w0, w9, w10
    ret
b_death:
    BEGIN
    UI w20, UI_FLAGS
    lsr w19, w28, #2
    tbnz w20, #3, 1f
    BTN 10, "deathScreen.respawn", w26, -100, w19, 72, 200
    b 2f
1:  BTN 10, "deathScreen.spectate", w26, -100, w19, 72, 200
2:  mov x21, x0
    BTN 11, "deathScreen.titleScreen", w26, -100, w19, 96, 200
    mov x22, x0
    bl age_ms                       ; no click by accident in the first second
    cmp x0, #1000
    b.hs 3f
    mov w9, #WF_OFF
    str w9, [x21, #WG_FLAGS]
    str w9, [x22, #WG_FLAGS]
3:  UI x2, UI_CAUSE
    cbz x2, 4f
    ADDW WK_CTEXT, #-1, w26, 0, w24, 85, #0, #9
4:  UI x9, UI_VIT
    cbz x9, 5f
    ldr w0, [x9, #VT_SCORE]
    sxtw x0, w0
    bl num
    mov x1, x0
    CSTR x0, "\302\247e"
    bl join
    mov x23, x0
    TR x9, "deathScreen.score.value"
    mov x0, x9
    mov x1, x23
    bl fmt1
    mov x2, x0
    ADDW WK_CTEXT, #-1, w26, 0, w24, 100, #0, #9
5:  END
o_death:
    ENTER
    UI w20, UI_FLAGS
    tbnz w20, #3, 1f
    TR x19, "deathScreen.title"
    b 2f
1:  TR x19, "deathScreen.title.hardcore"
2:  bl _gui_push
    ADR x9, _gui
    ldr w9, [x9, #GU_W]
    lsr w9, w9, #1
    scvtf s0, w9
    mov w9, #60
    scvtf s1, w9
    bl _gui_move
    fmov s0, #2.0
    fmov s1, #2.0
    bl _gui_stretch
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, #-1
    mov w4, #TF_SHADOW
    bl _text_center
    bl _gui_pop
    LEAVE
a_death:
    ENTER
    cmp w0, #10
    b.ne 1f
    ACT UA_RESPAWN
    mov w0, #SC_NONE
    bl _ui_only
    ACT UA_RESUME
    b 9f
1:  UI w20, UI_FLAGS
    tbz w20, #3, 2f
    ACT UA_LEAVE
    b 9f
2:  TR x21, "deathScreen.titleScreen"
    TR x22, "deathScreen.respawn"
    TR x9, "deathScreen.quit.confirm"
    mov x0, x9
    CSTR x1, ""
    mov x2, x21
    mov x3, x22
    adr x4, quit_dead
    bl confirm
9:  LEAVE
quit_dead:
    cbnz w0, 1f
    mov w0, #10
    b a_death
1:  mov w0, #UA_LEAVE
    b tell

; ---- the table
.macro SCREEN build, back=0, over=0, act=0, key=0, close=0, flags=0
    .quad \build, \back, \over, \act, \key, \close
    .long \flags, 0
.endm
.section __DATA,__const
.p2align 3
screens:
    SCREEN 0
    SCREEN b_title, 0, o_title, a_title, 0, 0, SF_STAY|SF_CLEAR
    SCREEN b_worlds, 0, o_note, a_worlds, k_list, 0, SF_LIST
    SCREEN b_create, h_create, 0, a_create, k_enter, 0, SF_CLEAR
    SCREEN b_servers, 0, o_note, a_servers, k_list, 0, SF_LIST
    SCREEN b_svedit, 0, 0, a_svedit, k_enter
    SCREEN b_direct, 0, 0, a_direct, k_enter
    SCREEN b_connect, 0, 0, a_connect, 0, x_connect
    SCREEN b_lost, 0, 0, a_lost
    SCREEN b_confirm, 0, 0, a_confirm
    SCREEN b_options, 0, 0, a_page, 0, x_save, SF_PAUSE
    SCREEN b_video, 0, 0, a_page, 0, x_save, SF_LIST|SF_PAUSE
    SCREEN b_sound, 0, 0, a_page, 0, x_save, SF_LIST|SF_PAUSE
    SCREEN b_controls, 0, 0, a_page, 0, x_save, SF_LIST|SF_PAUSE
    SCREEN b_mouse, 0, 0, a_page, 0, x_save, SF_LIST|SF_PAUSE
    SCREEN b_keys, 0, 0, a_keys, 0, x_save, SF_LIST|SF_PAUSE
    SCREEN b_chatopt, 0, 0, a_page, 0, x_save, SF_LIST|SF_PAUSE
    SCREEN b_access, 0, 0, a_page, 0, x_save, SF_LIST|SF_PAUSE
    SCREEN b_skin, 0, 0, a_page, 0, x_save, SF_LIST|SF_PAUSE
    SCREEN b_pause, 0, 0, a_pause, 0, 0, SF_PAUSE
    SCREEN b_death, h_death, o_death, a_death, 0, 0, SF_STAY|SF_CLEAR
    SCREEN b_chat, h_chat, o_chat, a_chat, k_chat, x_chat, SF_CLEAR
    SCREEN b_box, h_box, o_box, 0, k_box, x_box, SF_CLEAR|SF_SLOTS
    SCREEN b_creative, h_creative, o_creative, 0, k_creative, x_box, SF_CLEAR|SF_SLOTS
    SCREEN b_loading, h_loading, o_loading, 0, 0, 0, SF_STAY
    SCREEN b_rename, 0, 0, a_rename, k_enter
    SCREEN b_stats, 0, o_stats, a_stats, k_stats, 0, SF_LIST|SF_PAUSE
    SCREEN b_lang, 0, 0, a_lang, k_lang, 0, SF_LIST|SF_PAUSE
    SCREEN b_adv, h_adv, o_adv, _ui_back, k_adv, x_adv, SF_PAUSE
    SCREEN b_ask, 0, 0, a_ask
    SCREEN b_read, h_read, o_read, a_read, k_read, x_box, SF_CLEAR
    SCREEN b_packask, 0, 0, a_packask, 0, x_packask
    SCREEN b_packs, h_packs, 0, a_packs, 0, x_packs, SF_PAUSE
    SCREEN b_sign, h_sign, 0, a_sign, k_sign, x_sign, SF_CLEAR
    SCREEN b_read, h_read, o_read, a_read, k_read, x_book, SF_CLEAR|SF_PAUSE
    SCREEN b_bookedit, h_bookedit, 0, a_bookedit, k_bookedit, 0, SF_CLEAR|SF_PAUSE
.if (. - screens) != SC_COUNT*SD_SIZE
    .error "the table of screens does not match SC_*"
.endif
.text
; ---------------------------------------------------------------- what is said about an item
.set NV_PTR, 0
.set NV_TYPE, 16
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set NV_SIZE, 48
.set NI_SIZE, 32
.set MAX_LINES, 60
.set MAX_FX, 16
; CT: a creative tab
.set CT_REG, 0                      ; cstr registry with its items
.set CT_KEY, 8                      ; cstr key of its name
.set CT_ICON, 16                    ; cstr item
.set CT_COL, 24                     ; u8
.set CT_BOTTOM, 25                  ; u8
.set CT_KIND, 26                    ; u8 0 items, 1 saved hotbars, 2 search, 3 inventory, 4 operators
.set CT_SIZE, 32
.set TAB_SEARCH, 6
.set TAB_OP, 12
.set TAB_INV, 13
.set TAB_COUNT, 14
.zerofill __DATA,__bss,tl_n,4,2
.zerofill __DATA,__bss,tl_ptr,MAX_LINES*8,3

; EMPTY reg: flags eq when that stack is empty. Clobbers w9, w10
.macro EMPTY r
    ldp w9, w10, [\r]
    cmp w10, #0
    ccmp w9, #0, #4, gt
.endm

; line(cstr): one more tooltip line. line2(cstr color, cstr text): with a color in front
line2:
    stp x29, x30, [sp, #-16]!
    bl join
    ldp x29, x30, [sp], #16
line:
    ADR x9, tl_n
    ldr w10, [x9]
    cmp w10, #MAX_LINES
    b.hs 1f
    ADR x11, tl_ptr
    str x0, [x11, x10, lsl #3]
    add w10, w10, #1
    str w10, [x9]
1:  ret
; dotted(cstr prefix, cstr id) -> "prefix" + id with its colon as a dot: effect.minecraft.speed
dotted:
    stp x29, x30, [sp, #-16]!
    bl join
    mov x9, x0
1:  ldrb w10, [x9], #1
    cbz w10, 2f
    cmp w10, #':'
    b.ne 1b
    mov w10, #'.'
    sturb w10, [x9, #-1]
2:  ldp x29, x30, [sp], #16
    ret
; keyof(cstr prefix, cstr id) -> the text of that key
keyof:
    stp x29, x30, [sp, #-16]!
    bl dotted
    bl _gui_trd
    ldp x29, x30, [sp], #16
    ret
; nvtext(const NV*) -> cstr of a string, or of a text component's text or translate; "" for others
nvtext:
    ENTER 48
    mov x19, x0
    ldr w9, [x19, #NV_TYPE]
    cmp w9, #8
    b.eq 1f
    cmp w9, #10
    b.ne 8f
    mov x0, sp
    mov x1, x19
    CSTR x2, "text"
    bl _nbtr_get
    cmp w0, #8
    b.eq 2f
    mov x0, sp
    mov x1, x19
    CSTR x2, "translate"
    bl _nbtr_get
    cmp w0, #8
    b.ne 8f
    mov x0, sp
    bl nvtext
    bl _gui_trd
    LEAVE
2:  mov x19, sp
1:  bl room
    mov x20, x0
    strb wzr, [x0]
    mov x1, x20
    mov x0, x19
    mov x2, #1000
    bl _nbtr_str
    mov x0, x20
    bl taken
    LEAVE
8:  CSTR x0, ""
    LEAVE
; nvkey(const NV*) -> its key as a cstr
nvkey:
    ENTER
    mov x19, x0
    bl room
    mov x20, x0
    ldr x1, [x19, #NV_KEY]
    ldr w2, [x19, #NV_KEYLEN]
    cmp x1, #0
    csel w2, wzr, w2, eq
    mov w9, #1000
    cmp w2, w9
    csel w2, w9, w2, hi
    strb wzr, [x0, x2]
    bl _memcpy
    mov x0, x20
    bl taken
    LEAVE
; strs(w0 string offset) -> cstr, "" without a pack
strs:
    stp x29, x30, [sp, #-16]!
    bl _pack_str
    cbnz x0, 1f
    CSTR x0, ""
1:  ldp x29, x30, [sp], #16
    ret

; item_name(const SK*) -> x0 cstr, w1 1 when a player gave it. ItemStack.getHoverName: the given name, a written book's
; title, the item's. work.s compares the anvil's text with it, through _work_name_fn
.section __DATA,__data
.globl _work_name_fn
.weak_definition _work_name_fn
.p2align 3
_work_name_fn: .quad 0              ; where there is no work.s
.text
item_name:
    mov x1, #0
; name_of(const SK*, x1 cstr color name or 0) -> as item_name; with a color as text with codes, its own styles kept
name_of:
    ENTER 96
    mov x19, x0
    mov x24, x1
    CSTR x1, "minecraft:custom_name"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 1f
    mov w2, #1
    bl 8f
    mov w1, #1
    LEAVE
1:  mov x0, x19
    CSTR x1, "minecraft:written_book_content"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 11f
    mov x0, sp
    mov x1, sp
    CSTR x2, "title"
    bl _nbtr_get
    cmp w0, #10                     ; {raw: ...}
    b.ne 10f
    mov x0, sp
    mov x1, sp
    CSTR x2, "raw"
    bl _nbtr_get
10: cmp w0, #8
    b.ne 11f
    mov x0, sp
    bl nvtext
    mov x20, x0
    bl blank
    cbnz w0, 11f
    mov x0, x20
    b 9f
11: ldr w0, [x19, #SK_ITEM]
    bl _item_rec
    CSTR x20, ""
    cbz x0, 7f
    ldr w0, [x0, #IT_LANGKEY]
    bl strs
    mov x21, x0
    mov x0, x19                     ; what is in a potion goes before minecraft:item_name
    bl potion_of
    cbz x0, 2f
    mov x22, x0
    mov x0, x21                     ; item.minecraft.potion.effect.swiftness
    CSTR x1, ".effect."
    bl join
    mov x1, x22
    bl join
    bl _gui_tr_or0
    cbnz x0, 9f
    b 6f
2:  mov x0, x19
    CSTR x1, "minecraft:item_name"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 3f
    mov w2, #0
    bl 8f
    mov w1, #0
    LEAVE
3:  mov x0, x19                     ; PlayerHeadItem.getName
    CSTR x1, "player_head"
    bl is_item
    cbz w0, 5f
    mov x0, x19
    CSTR x1, "minecraft:profile"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #8
    b.eq 4f
    cmp w0, #10
    b.ne 6f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "name"
    bl _nbtr_get
    cmp w0, #8
    b.ne 6f
    ldp q0, q1, [sp, #48]
    stp q0, q1, [sp]
4:  mov x0, sp
    bl nvtext
    mov x22, x0
    TR x0, "block.minecraft.player_head.named"
    mov x1, x22
    bl fmt1
    b 9f
5:  mov x0, x19                     ; ShieldItem.getName
    CSTR x1, "shield"
    bl is_item
    cbz w0, 6f
    mov x0, x19
    CSTR x1, "minecraft:base_color"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #8
    b.ne 6f
    mov x0, sp
    bl nvtext
    mov x1, x0
    CSTR x0, "item.minecraft.shield."
    bl join
    bl _gui_tr_or0
    cbnz x0, 9f
6:  mov x0, x21
    bl _gui_trd
9:  mov x20, x0
7:  mov x0, x20
    mov w1, #0
    LEAVE
8:  mov x0, sp                      ; (w2 1 = slanted) the component at sp
    mov x1, x24
    cbz x24, unstyled
    b styled
; potion_of(const SK*) -> its potion's name without namespace, "long_" or "strong_", or 0. "empty" for
; potions without one. x1 the full id
potion_of:
    ENTER 96
    mov x19, x0
    ldr w0, [x19, #SK_ITEM]
    bl _item_rec
    cbz x0, 9f
    ldr w0, [x0, #IT_NAME]
    bl strs
    mov x20, x0
    CSTR x1, "potion"
    bl _strstr
    cbnz x0, 1f
    mov x0, x20
    CSTR x1, "tipped_arrow"
    bl _strstr
    cbz x0, 9f
1:  CSTR x21, "empty"
    mov x0, x19
    CSTR x1, "minecraft:potion_contents"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #8
    b.eq 2f
    cmp w0, #10
    b.ne 5f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "potion"
    bl _nbtr_get
    cmp w0, #8
    b.ne 5f
    add x0, sp, #48
    b 3f
2:  mov x0, sp
3:  bl nvtext
    mov x22, x0
    mov w1, #':'
    bl _strchr
    add x9, x0, #1
    cmp x0, #0
    csel x21, x22, x9, eq
    CSTR x20, "long_"
    mov x0, x21
    mov x1, x20
    mov x2, #5
    bl _strncmp
    cbnz w0, 4f
    add x21, x21, #5
    b 6f
4:  CSTR x1, "strong_"
    mov x0, x21
    mov x2, #7
    bl _strncmp
    cbnz w0, 6f
    add x21, x21, #7
    b 6f
5:  mov x22, #0
6:  mov x0, x21
    mov x1, x22
    LEAVE
9:  mov x0, #0
    LEAVE
; rarity(const SK*) -> x0 color code. ItemStack.getRarity: enchanted ones move up
rarity:
    ENTER 64
    mov x19, x0
    ldr w0, [x19, #SK_ITEM]
    bl _item_rec
    mov w20, #0
    cbz x0, 1f
    ldrb w20, [x0, #IT_RARITY]
    mov x0, x19                     ; the stack's own goes first
    CSTR x1, "minecraft:rarity"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #8
    b.ne 2f
    mov x0, sp
    bl nvtext
    ldrb w9, [x0]
    cmp w9, #'r'                    ; common, uncommon, rare, epic
    b.ne 3f
    mov w20, #2
    b 2f
3:  cmp w9, #'e'
    b.ne 4f
    mov w20, #3
    b 2f
4:  cmp w9, #'u'
    b.ne 5f
    mov w20, #1
    b 2f
5:  cmp w9, #'c'
    b.ne 2f
    mov w20, #0
2:
    mov x0, x19
    bl _item_enchanted
    cbz w0, 1f
    cmp w20, #2
    mov w9, #2
    mov w10, #3
    csel w20, w9, w10, lo
1:  and w20, w20, #3
    ADR x9, rarity_codes
    add x0, x9, w20, uxtw #2
    LEAVE
.section __TEXT,__const
rarity_codes:
    .byte 0xc2, 0xa7, 'f', 0,  0xc2, 0xa7, 'e', 0,  0xc2, 0xa7, 'b', 0,  0xc2, 0xa7, 'd', 0
VALS rarity_colors, "white", "yellow", "aqua", "light_purple"
.text
.p2align 2
; named(const SK*) -> cstr: the name as the tooltip and the HUD show it, color and slant included
named:
    ENTER
    mov x19, x0
    bl rarity
    mov x20, x0
    ADR x9, rarity_codes
    sub x9, x20, x9
    ADR x10, rarity_colors
    add x10, x10, x9, lsl #1
    ldr x1, [x10]
    mov x0, x19
    bl name_of
    mov x1, x0
    mov x0, x20
    bl join
    LEAVE

; dec2(d0) -> cstr with up to two decimals and no trailing zeros
dec2:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str d0, [sp, #24]
    bl room
    str x0, [sp, #16]
    ldr d0, [sp, #24]
    mov w1, #2
    bl _num_fixed
    ldr x9, [sp, #16]
    add x10, x9, x0
1:  cmp x10, x9
    b.ls 2f
    ldrb w11, [x10, #-1]!
    cmp w11, #'0'
    b.eq 1b
    cmp w11, #'.'
    cinc x10, x10, ne
2:  strb wzr, [x10]
    mov x0, x9
    bl taken
    ldp x29, x30, [sp], #32
    ret
; clock(w0 ticks) -> cstr mm:ss or hh:mm:ss. StringUtil.formatTickDuration at 20 ticks a second
clock:
    ENTER 32
    mov w9, #20
    udiv w19, w0, w9
    mov w9, #60
    udiv w20, w19, w9
    msub w19, w20, w9, w19          ; seconds
    udiv w21, w20, w9
    msub w20, w21, w9, w20          ; minutes; w21 hours
    bl room
    mov x22, x0
    mov x1, #64
    cbz w21, 1f
    str x19, [sp, #16]
    stp x21, x20, [sp]
    CSTR x2, "%02d:%02d:%02d"
    b 2f
1:  stp x20, x19, [sp]
    CSTR x2, "%02d:%02d"
2:  bl _snprintf
    mov x0, x22
    bl taken
    LEAVE
; effect_text(w0 effect id, w1 amplifier) -> cstr name and level
effect_text:
    ENTER
    mov w20, w1
    CSTR x19, ""
    mov w1, w0
    CSTR x0, "minecraft:mob_effect"
    bl _reg_name
    cbz x0, 9f
    mov x1, x0
    CSTR x0, "effect."
    bl keyof
    mov x19, x0
    cbz w20, 9f
    mov w0, w20
    bl num
    mov x1, x0
    CSTR x0, "potion.potency."
    bl join
    bl _gui_tr_or0
    cbz x0, 9f
    mov x21, x0
    TR x9, "potion.withAmplifier"
    mov x0, x9
    mov x1, x19
    mov x2, x21
    bl fmt2
    mov x19, x0
9:  mov x0, x19
    LEAVE

; potion_lines(const SK*). PotionContents.addPotionTooltip
potion_lines:
    ENTER 144
    ; [sp] NV contents, [sp,#48] NV, [sp,#96] NI
    mov x19, x0
    CSTR x1, "minecraft:potion_contents"
    bl shows
    cbz w0, 9f
    mov x0, x19
    bl potion_of
    cbz x0, 9f
    mov x20, x1
    mov w28, #0                     ; effects shown
    STV wzr, fx_n
    ldr w0, [x19, #SK_ITEM]         ; how long: lingering a quarter, arrows an eighth
    bl _item_rec
    ldr w0, [x0, #IT_NAME]
    bl strs
    mov x21, x0
    mov w27, #0
    CSTR x1, "lingering"
    bl _strstr
    cmp x0, #0
    mov w9, #2
    csel w27, w9, w27, ne
    mov x0, x21
    CSTR x1, "tipped"
    bl _strstr
    cmp x0, #0
    mov w9, #3
    csel w27, w9, w27, ne
    cbz x20, 4f
    CSTR x0, "minecraft:potion"
    mov x1, x20
    bl _reg_find
    tbnz w0, #31, 4f
    mov w21, w0
    mov w0, #SEC_RECDATA
    add x1, sp, #128
    bl _pack_sec
    cbz x0, 4f
    mov x22, x0
    ldr x23, [sp, #128]
    lsr x23, x23, #2                ; words
    cmp x23, #2
    b.lo 4f
    ldr w9, [x22, #4]
    cmp x9, x23
    b.hs 4f
    ldr w10, [x22, x9, lsl #2]
    cmp w21, w10
    b.hs 4f
    add x9, x9, #1
    add x9, x9, x21
    cmp x9, x23
    b.hs 4f
    ldr w9, [x22, x9, lsl #2]
    cmp x9, x23
    b.hs 4f
    ldr w24, [x22, x9, lsl #2]
    add x25, x9, #1
    add x10, x25, x24, lsl #2
    cmp x10, x23
    b.hi 4f
    add x25, x22, x25, lsl #2
1:  cbz w24, 4f
    ldp w0, w1, [x25]
    ldr w2, [x25, #8]
    bl effect_line
    add x25, x25, #16
    sub w24, w24, #1
    b 1b
4:  mov x0, x19                     ; effects of its own
    CSTR x1, "minecraft:potion_contents"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #10
    b.ne 8f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "custom_effects"
    bl _nbtr_get
    cmp w0, #9
    b.ne 8f
    add x0, sp, #96
    add x1, sp, #48
    bl _nbtr_iter
5:  add x0, sp, #96
    add x1, sp, #48
    bl _nbtr_next
    cmp w0, #10
    b.ne 8f
    mov x0, sp
    add x1, sp, #48
    CSTR x2, "id"
    bl _nbtr_get
    cbz w0, 5b
    mov x0, sp
    bl nvtext
    bl _eff_find
    tbnz w0, #31, 5b
    mov w24, w0
    mov x0, sp
    add x1, sp, #48
    CSTR x2, "duration"
    bl _nbtr_get
    cbz w0, 51f
    mov x0, sp
    bl _nbtr_int
51: mov w25, w0
    mov x0, sp
    add x1, sp, #48
    CSTR x2, "amplifier"
    bl _nbtr_get
    cbz w0, 52f
    mov x0, sp
    bl _nbtr_int
52: mov w2, w0
    mov w0, w24
    mov w1, w25
    bl effect_line
    b 5b
8:  cbnz w28, 81f
    TR x1, "effect.none"
    CSTR x0, "\302\2477"
    bl line2
    b 9f
81: bl fx_mods
9:  LEAVE
; effect_line(w0 effect, w1 ticks, w2 amplifier): one effect. In registers of the caller: w27 by how much the time is shifted, w28 counts.
; Keeps x24, x25. It goes into fx_list as well
effect_line:
    LDV w9, fx_n
    cmp w9, #MAX_FX
    b.hs 20f
    ADR x10, fx_list
    add x10, x10, w9, uxtw #3
    stp w0, w2, [x10]
    add w9, w9, #1
    STV w9, fx_n
20:
    stp x29, x30, [sp, #-48]!
    stp x24, x25, [sp, #16]
    str x26, [sp, #32]
    mov w24, w0
    mov w25, w1
    add w28, w28, #1
    mov w1, w2
    bl effect_text
    mov x26, x0
    tbnz w25, #31, 21f
    lsr w25, w25, w27
    cmp w25, #20                    ; instant ones have no time
    b.ls 23f
    mov w0, w25
    bl clock
    mov x2, x0
    b 22f
21: TR x2, "effect.duration.infinite"
22: mov x25, x2
    TR x9, "potion.withDuration"
    mov x0, x9
    mov x1, x26
    mov x2, x25
    bl fmt2
    mov x26, x0
23: mov w0, w24
    bl effect_kind
    CSTR x9, "\302\2479"
    CSTR x10, "\302\247c"
    CSTR x11, "\302\2477"
    cmp w0, #1
    csel x9, x10, x9, eq
    csel x0, x11, x9, hi
    mov x1, x26
    bl line2
    ldr x26, [sp, #32]
    ldp x24, x25, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
; effect_kind(w0 effect) -> w0 0 beneficial, 1 harmful, 2 neutral
effect_kind:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    mov w0, #SEC_EFFECTS
    add x1, sp, #24
    bl _pack_sec
    cbz x0, 1f
    ldr w9, [sp, #16]
    ldr x10, [sp, #24]
    lsr x10, x10, #4
    cmp x9, x10
    b.hs 2f
    add x9, x0, x9, lsl #4
    ldr w0, [x9, #EF_CATEGORY]
    b 1f
2:  mov w0, #0
1:  ldp x29, x30, [sp], #32
    ret

; trim_lines(const SK*). ArmorTrim.addToTooltip
trim_lines:
    ENTER 96
    CSTR x1, "minecraft:trim"
    mov x2, sp
    bl tip_get
    cmp w0, #10
    b.ne 9f
    TR x1, "item.minecraft.smithing_template.upgrade"
    CSTR x0, "\302\2477"
    bl line2
    CSTR x1, "pattern"
    CSTR x2, "trim_pattern."
    bl 5f
    CSTR x1, "material"
    CSTR x2, "trim_material."
    bl 5f
9:  LEAVE
5:  stp x29, x30, [sp, #-32]!
    str x2, [sp, #16]
    mov x2, x1
    add x0, sp, #32+48
    add x1, sp, #32
    bl _nbtr_get
    cmp w0, #8
    b.ne 6f
    add x0, sp, #32+48
    bl nvtext
    mov x1, x0
    ldr x0, [sp, #16]
    bl keyof
    mov x1, x0
    CSTR x0, " \302\2477"
    bl line2
6:  ldp x29, x30, [sp], #32
    ret

; ench_lines(const SK*, cstr component). ItemEnchantments.addToTooltip: in the tag tooltip_order's order,
; the others after it
.set MAX_ENCH, 48
.zerofill __DATA,__bss,en_ids,MAX_ENCH*8,3  ; id, level
ench_lines:
    ENTER 144
    ; [sp] NV component, [sp,#48] NV, [sp,#96] NI
    mov x2, sp
    bl tip_get
    cmp w0, #10
    b.ne 9f
    add x0, sp, #96
    mov x1, sp
    bl _nbtr_iter
    mov w20, #0
1:  add x0, sp, #96
    add x1, sp, #48
    bl _nbtr_next
    cbz w0, 2f
    cmp w20, #MAX_ENCH
    b.hs 2f
    add x0, sp, #48
    bl nvkey
    bl _ench_find
    tbnz w0, #31, 1b
    mov w21, w0
    add x0, sp, #48
    bl _nbtr_int
    ADR x9, en_ids
    add x9, x9, w20, uxtw #3
    stp w21, w0, [x9]
    add w20, w20, #1
    b 1b
2:  cbz w20, 9f
    mov w0, #7
    CSTR x1, "minecraft:enchantment#minecraft:tooltip_order"
    bl _tag_find
    tbnz w0, #31, 5f
    mov w21, w0
    mov w0, #SEC_RECDATA            ; word 2: the tags' own order
    add x1, sp, #128
    bl _pack_sec
    cbz x0, 5f
    ldr x23, [sp, #128]
    lsr x23, x23, #2
    cmp x23, #3
    b.lo 5f
    ldr w9, [x0, #8]
    cmp x9, x23
    b.hs 5f
    ldr w10, [x0, x9, lsl #2]
    cmp w21, w10
    b.hs 5f
    add x9, x9, #1
    add x9, x9, x21
    cmp x9, x23
    b.hs 5f
    ldr w9, [x0, x9, lsl #2]
    cbz w9, 5f
    cmp x9, x23
    b.hs 5f
    ldr w22, [x0, x9, lsl #2]
    add x9, x9, #1
    add x10, x9, x22
    cmp x10, x23
    b.hi 5f
    add x24, x0, x9, lsl #2
3:  cbz w22, 5f
    ldr w25, [x24], #4
    sub w22, w22, #1
    mov w26, #0
4:  cmp w26, w20
    b.hs 3b
    ADR x9, en_ids
    add x9, x9, w26, uxtw #3
    ldp w0, w1, [x9]
    add w26, w26, #1
    cmp w0, w25
    b.ne 4b
    mov w10, #-1
    str w10, [x9]
    bl ench_line
    b 3b
5:  mov w26, #0
6:  cmp w26, w20
    b.hs 9f
    ADR x9, en_ids
    add x9, x9, w26, uxtw #3
    ldp w0, w1, [x9]
    add w26, w26, #1
    tbnz w0, #31, 6b
    bl ench_line
    b 6b
9:  LEAVE
; ench_line(w0 id, w1 level)
ench_line:
    stp x29, x30, [sp, #-16]!
    bl ench_text
    cbz x0, 1f
    bl line
1:  ldp x29, x30, [sp], #16
    ret
; ench_text(w0 id, w1 level) -> cstr with its color, or 0. Enchantment.getFullname
ench_text:
    ENTER 16
    mov w19, w0
    mov w20, w1
    mov w0, #SEC_ENCHANTS
    mov x1, sp
    bl _pack_sec
    cbz x0, 9f
    ldr x9, [sp]
    mov w10, #68
    udiv x9, x9, x10                ; how many
    cmp w19, w9
    b.hs 8f
    add x10, x0, x9, lsl #2
    add x21, x10, x19, lsl #6
    ldr w0, [x21, #44]
    bl strs
    bl _gui_trd
    mov x22, x0
    ldr w9, [x21, #4]
    cmp w20, #1
    ccmp w9, #1, #0, eq
    b.eq 1f
    sxtw x0, w20
    bl num
    mov x1, x0
    mov x23, x0
    CSTR x0, "enchantment.level."
    bl join
    bl _gui_tr_or0
    cmp x0, #0
    csel x2, x23, x0, eq
    CSTR x0, "%s %s"
    mov x1, x22
    bl fmt2
    mov x22, x0
1:  mov w0, #6
    CSTR x1, "minecraft:curse"
    bl _tag_find
    mov w1, w19
    bl _tag_has
    CSTR x9, "\302\2477"
    CSTR x10, "\302\247c"
    cmp w0, #0
    csel x0, x10, x9, ne
    mov x1, x22
    bl join
9:  LEAVE
8:  mov x0, #0
    LEAVE


; advanced() -> w0 1 with advanced tooltips on (F3 + H)
.zerofill __DATA,__bss,tl_search,4,2         ; 1 = for a search: without the advanced lines
advanced:
    LDV w0, tl_search
    LDV w1, tl_depth
    orr w0, w0, w1
    cbnz w0, 1f
    LDV w1, opt_adv
    UI x0, UI_OPT
    tbnz w1, #31, 1f
    b _opt_i
1:  mov w0, #0
    ret

; _ui_tip(cstr): a tooltip at the mouse
FN _ui_tip
    b tip
; _ui_item_tip(const SK*, cstr last line or 0): a stack's tooltip at the mouse
FN _ui_item_tip
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x1, x0, [sp, #16]
    mov w1, #0
    bl tip_lines
    ldr x0, [sp, #16]
    cbz x0, 1f
    bl line
1:  ldr x0, [sp, #24]
    bl tip_of
    ldp x29, x30, [sp], #32
    ret
; _ui_item_has(const SK*, cstr) -> 1 when a line of its tooltip holds that text, upper and lower case alike.
; Without the lines of advancedItemTooltips. Keeps the screen's texts
FN _ui_item_has
    ENTER 1024
    mov x19, x1
    LDV x20, ui_tp
    mov w9, #1
    STV w9, tl_search
    mov w1, #0
    bl tip_lines
    STV wzr, tl_search
    mov w21, #0
1:  LDV w9, tl_n
    cmp w21, w9
    b.hs 8f
    ADR x9, tl_ptr
    ldr x9, [x9, w21, uxtw #3]
    add w21, w21, #1
    mov x10, sp                     ; without the color codes
    mov w11, #1000
2:  ldrb w12, [x9], #1
    cmp w12, #0xc2
    b.ne 3f
    ldrb w13, [x9]
    cmp w13, #0xa7
    b.ne 3f
    ldrb w13, [x9, #1]
    cbz w13, 3f
    add x9, x9, #2
    b 2b
3:  strb w12, [x10], #1
    cbz w12, 4f
    subs w11, w11, #1
    b.ne 2b
    strb wzr, [x10]
4:  mov x0, sp
    mov x1, x19
    bl has
    cbz w0, 1b
    b 9f
8:  mov w0, #0
9:  STV x20, ui_tp
    LEAVE
; ---- what single components say. game/blocks/stations.rs build_stack_tooltip_lines, item_tooltip.rs
.zerofill __DATA,__bss,tl_creative,4,2      ; 1 = one of the picker's own stacks
.zerofill __DATA,__bss,fx_list,MAX_FX*8,3   ; effect, amplifier: for fx_mods
.zerofill __DATA,__bss,fx_n,4,2
.text
.p2align 2
; is_item(const SK*, cstr id without minecraft:) -> w0 1
is_item:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    ldr w0, [x0, #SK_ITEM]
    bl _item_rec
    cbz x0, 1f
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    add x0, x0, #10
    ldr x1, [sp, #16]
    bl _strcmp
    cmp w0, #0
    cset w0, eq
1:  ldp x29, x30, [sp], #32
    ret
; shows(const SK*, cstr component) -> w0 0 when its tooltip_display hides that one
shows:
    ENTER 160
    mov x20, x1
    CSTR x1, "minecraft:tooltip_display"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #10
    b.ne 8f
    add x0, sp, #48                 ; all of it
    mov x1, sp
    CSTR x2, "hide_tooltip"
    bl _nbtr_get
    cmp w0, #1
    b.ne 2f
    add x0, sp, #48
    bl _nbtr_int
    cbz x0, 2f
    mov w0, #0
    LEAVE
2:  add x0, sp, #48
    mov x1, sp
    CSTR x2, "hidden_components"
    bl _nbtr_get
    cmp w0, #9
    b.ne 8f
    mov x0, sp
    add x1, sp, #48
    bl _nbtr_iter
1:  mov x0, sp
    add x1, sp, #48
    bl _nbtr_next
    cmp w0, #8
    b.ne 8f
    add x0, sp, #48
    add x1, sp, #96
    mov x2, #64
    bl _nbtr_str
    add x0, sp, #96
    mov x1, x20
    bl _strcmp
    cbnz w0, 1b
    LEAVE
8:  mov w0, #1
    LEAVE
; tip_get(const SK*, cstr component, NV *out) -> w0 its type, 0 without it or when it is hidden
tip_get:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    bl _item_comp_get
    mov w22, w0
    cbz w0, 9f
    mov x0, x19
    mov x1, x20
    bl shows
    cbz w0, 9f
    mov w0, w22
    LEAVE
9:  mov w0, #0
    LEAVE
is_hive:                            ; (const SK*) -> w0 1 for a bee nest or beehive
    stp x29, x30, [sp, #-32]!
    str x0, [sp, #16]
    CSTR x1, "beehive"
    bl is_item
    cbnz w0, 1f
    ldr x0, [sp, #16]
    CSTR x1, "bee_nest"
    bl is_item
1:  ldp x29, x30, [sp], #32
    ret
; song_line(const SK*): JukeboxPlayable. The game's own discs play the song of their name (blkgame.s bg_song)
song_line:
    ENTER 96
    mov x19, x0
    CSTR x1, "minecraft:jukebox_playable"
    mov x2, sp
    bl _item_comp_get
    cbnz w0, 1f
    mov x0, x19
    CSTR x1, "!minecraft:jukebox_playable"
    mov x2, sp
    bl _item_comp_get
    cbnz w0, 9f
    ldr w0, [x19, #SK_ITEM]
    bl _item_rec
    cbz x0, 9f
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    mov x20, x0
    CSTR x1, "minecraft:music_disc_"
    mov x2, #21
    bl _strncmp
    cbnz w0, 9f
    add x1, x20, #21
    CSTR x0, "minecraft:"
    bl join
    b 2f
1:  cmp w0, #8
    b.eq 11f
    cmp w0, #10
    b.ne 9f
    add x0, sp, #48                 ; a song of its own
    mov x1, sp
    CSTR x2, "description"
    bl _nbtr_get
    cbz w0, 9f
    add x0, sp, #48
    bl nvtext
    b 3f
11: mov x0, sp
    bl nvtext
2:  mov x1, x0
    CSTR x0, "jukebox_song."
    bl keyof
3:  mov x20, x0
    mov x0, x19
    CSTR x1, "minecraft:jukebox_playable"
    bl shows
    cbz w0, 9f
    mov x1, x20
    bl gray2
9:  LEAVE
gray2:                              ; (x1 cstr) a gray line
    CSTR x0, "\302\2477"
    b line2
; own_lines(const SK*): painting, instrument, container, banner patterns, written book, rocket
own_lines:
    ENTER 224
    ; [sp] and [sp,#48] NV, [sp,#96] NI, [sp,#128] NV, [sp,#176] SK
    mov x19, x0
    ldr w0, [x19, #SK_ITEM]
    bl _item_rec
    cbz x0, 9f
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    mov x20, x0
    CSTR x1, "_smithing_template"
    bl _strstr
    cbz x0, 503f
    mov x0, x20
    CSTR x1, "netherite_upgrade"
    bl _strstr
    CSTR x9, "netherite_upgrade."
    CSTR x10, "armor_trim."
    cmp x0, #0
    csel x20, x9, x10, ne
    TR x1, "item.minecraft.smithing_template"
    bl gray2
    CSTR x0, ""
    bl line
    TR x1, "item.minecraft.smithing_template.applies_to"
    bl gray2
    CSTR x0, "applies_to"
    bl 504f
    TR x1, "item.minecraft.smithing_template.ingredients"
    bl gray2
    CSTR x0, "ingredients"
    bl 504f
503: mov x0, x19
    CSTR x1, "disc_fragment_5"
    bl is_item
    cbz w0, 505f
    TR x1, "item.minecraft.disc_fragment_5.desc"
    bl gray2
    b 505f
504: stp x29, x30, [sp, #-16]!       ; (x0 cstr) what the template goes on or needs
    mov x1, x0
    mov x0, x20
    bl join
    mov x1, x0
    CSTR x0, "item.minecraft.smithing_template."
    bl join
    bl _gui_trd
    mov x1, x0
    CSTR x0, " \302\2479"
    bl line2
    ldp x29, x30, [sp], #16
    ret
505: mov x0, x19
    CSTR x1, "painting"
    bl is_item
    cbz w0, 2f
    mov x0, x19
    CSTR x1, "minecraft:painting/variant"
    bl shows
    cbz w0, 2f
    mov x0, x19
    mov x1, sp
    bl _hang_variant
    cbz x0, 1f
    mov x22, x0
    mov x1, x0
    CSTR x0, "painting."
    bl dotted
    mov x20, x0
    CSTR x1, ".title"
    bl join
    bl _gui_tr_or0
    cbz x0, 11f
    mov x1, x0
    CSTR x0, "\302\247e"
    bl line2
11: add x1, x22, #10                ; without minecraft:
    CSTR x0, "painting_variant/"
    bl join
    add x1, sp, #96
    bl _json_file
    cbz x0, 13f
    ldr x1, [sp, #96]
    CSTR x2, "author"
    add x3, sp, #128
    bl _json_find
    cbz w0, 12f                     ; nobody made it
13: mov x0, x20
    CSTR x1, ".author"
    bl join
    bl _gui_tr_or0
    cbz x0, 12f
    mov x1, x0
    bl gray2
12: ldr w0, [sp]
    bl num
    mov x20, x0
    ldr w0, [sp, #4]
    bl num
    mov x21, x0
    TR x0, "painting.dimensions"
    mov x1, x20
    mov x2, x21
    bl fmt2
    bl line
    b 2f
1:  LDV w9, tl_creative
    cbz w9, 2f
    mov x0, x19
    CSTR x1, "minecraft:painting/variant"
    mov x2, sp
    bl _item_comp_get
    cbnz w0, 2f
    TR x1, "painting.random"
    bl gray2
2:  mov x0, x19
    bl fish_lines
    ; InstrumentComponent
    mov x0, x19
    CSTR x1, "minecraft:instrument"
    mov x2, sp
    bl _item_comp_get
    mov w20, w0
    cbnz w0, 21f
    mov x0, x19
    CSTR x1, "goat_horn"
    bl is_item
    cbz w0, 3f
    CSTR x1, "minecraft:ponder_goat_horn"
    b 22f
21: mov x0, x19
    CSTR x1, "minecraft:instrument"
    bl shows
    cbz w0, 3f
    cmp w20, #8
    b.eq 23f
    cmp w20, #10
    b.ne 3f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "description"
    bl _nbtr_get
    cbz w0, 3f
    add x0, sp, #48
    bl nvtext
    mov x1, x0
    bl gray2
    b 3f
23: mov x0, sp
    bl nvtext
    mov x1, x0
22: CSTR x0, "instrument."
    bl keyof
    mov x1, x0
    bl gray2
3:  ; MapId: item_tooltip.rs map_id_lines
    mov x0, x19
    bl map_id
    cbz w0, 36f
    mov w20, w1
    mov x0, x19
    CSTR x1, "minecraft:map_id"
    bl shows
    cbz w0, 36f
    mov w0, w20
    bl _maps_get
    mov x21, x0
    cbnz x0, 31f
    TR x1, "filled_map.unknown"
    bl gray2
    b 36f
31: mov x0, x19
    CSTR x1, "minecraft:map_post_processing"
    mov x2, sp
    bl _item_comp_get
    mov w22, #-1                    ; 0 to be locked, 1 to be scaled
    cmp w0, #3
    b.ne 32f
    mov x0, sp
    bl _nbtr_int
    mov w22, w0
    b 33f
32: mov x0, x19
    CSTR x1, "minecraft:custom_name"
    mov x2, sp
    bl _item_comp_get
    cbnz w0, 33f
    sxtw x0, w20
    bl num
    mov x20, x0
    TR x0, "filled_map.id"
    mov x1, x20
    bl fmt1
    mov x1, x0
    bl gray2
33: ldr w9, [x21, #MD_FLAGS]
    tbnz w9, #0, 34f                ; MDF_LOCKED
    cbnz w22, 35f
34: TR x1, "filled_map.locked"
    bl gray2
35: bl advanced
    cbz w0, 36f
    ldr w20, [x21, #MD_SCALE]
    cmp w22, #1
    cinc w20, w20, eq
    mov w9, #4
    cmp w20, w9
    csel w20, w20, w9, lt
    mov w0, #1
    lsl w0, w0, w20
    bl num
    mov x22, x0
    TR x0, "filled_map.scale"
    mov x1, x22
    bl fmt1
    mov x1, x0
    bl gray2
    mov w0, w20
    bl num
    mov x22, x0
    TR x0, "filled_map.level"
    mov x1, x22
    CSTR x2, "4"
    bl fmt2
    mov x1, x0
    bl gray2
36: ; Bees
    mov x0, x19
    bl is_hive
    mov w20, w0
    mov w21, #0
    mov x0, x19
    CSTR x1, "minecraft:bees"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 35f
    cmp w0, #9
    b.ne 37f
    mov w20, #1
    ldr w21, [sp, #20]              ; NV_COUNT
35: cbz w20, 37f
    mov x0, x19
    CSTR x1, "minecraft:bees"
    bl shows
    cbz w0, 37f
    mov w0, w21
    bl num
    mov x21, x0
    TR x0, "container.beehive.bees"
    mov x1, x21
    CSTR x2, "3"
    bl fmt2
    mov x1, x0
    bl gray2
37: mov x0, x19
    bl loot_line
    ; ItemContainerContents: five stacks, then how many more
    mov x0, x19
    CSTR x1, "minecraft:container"
    mov x2, sp
    bl tip_get
    cmp w0, #9
    b.ne 4f
    add x0, sp, #96
    mov x1, sp
    bl _nbtr_iter
    mov w20, #0
    stp xzr, xzr, [sp, #176]
    stp xzr, xzr, [sp, #192]
31: add x0, sp, #96
    mov x1, sp
    bl _nbtr_next
    cmp w0, #10
    b.ne 34f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "item"
    bl _nbtr_get
    cmp w0, #10
    b.ne 31b
    add x0, sp, #176
    add x1, sp, #48
    bl _item_nbt_read
    cbz w0, 31b
    add w20, w20, #1
    cmp w20, #5
    b.hi 31b
    add x0, sp, #176
    bl item_name
    mov x21, x0
    ldr w0, [sp, #176+SK_COUNT]
    bl num
    mov x22, x0
    TR x0, "item.container.item_count"
    mov x1, x22
    mov x2, x21
    bl fmt2
    bl line
    b 31b
34: add x0, sp, #176
    bl _item_clear
    subs w0, w20, #5
    b.le 4f
    bl num
    mov x22, x0
    TR x0, "item.container.more_items"
    mov x1, x22
    bl fmt1
    mov x1, x0
    CSTR x0, "\302\247o"
    bl line2
4:  ; BannerPatternLayers: six layers
    mov x0, x19
    CSTR x1, "minecraft:banner_patterns"
    mov x2, sp
    bl tip_get
    cmp w0, #9
    b.ne 5f
    add x0, sp, #96
    mov x1, sp
    bl _nbtr_iter
    mov w20, #6
41: add x0, sp, #96
    mov x1, sp
    bl _nbtr_next
    cmp w0, #10
    b.ne 5f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "color"
    bl _nbtr_get
    cmp w0, #8
    b.ne 41b
    add x0, sp, #48
    bl nvtext
    mov x1, x0
    CSTR x0, "."
    bl join
    mov x21, x0
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "pattern"
    bl _nbtr_get
    cmp w0, #10
    b.eq 42f
    cmp w0, #8
    b.ne 41b
    add x0, sp, #48
    bl nvtext
    mov x22, x0
    mov w1, #':'
    bl _strchr
    cmp x0, #0
    csinc x1, x22, x0, eq
    CSTR x0, "block.minecraft.banner."
    bl join
    b 43f
42: add x0, sp, #128
    add x1, sp, #48
    CSTR x2, "translation_key"
    bl _nbtr_get
    cmp w0, #8
    b.ne 41b
    add x0, sp, #128
    bl nvtext
43: mov x1, x21
    bl join
    bl _gui_trd
    mov x1, x0
    bl gray2
    subs w20, w20, #1
    b.ne 41b
5:  ; PotDecorations: kept as back, left, right, front, told as front, left, right, back
    mov x0, x19
    CSTR x1, "minecraft:pot_decorations"
    bl shows
    cbz w0, 57f
    CSTR x9, "minecraft:brick"
    stp x9, x9, [sp, #176]
    stp x9, x9, [sp, #192]
    mov x0, x19
    CSTR x1, "minecraft:pot_decorations"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #9
    b.eq 54f
    cbnz w0, 57f
    mov x0, x19
    CSTR x1, "decorated_pot"
    bl is_item
    cbz w0, 57f
    b 56f
54: add x0, sp, #96
    mov x1, sp
    bl _nbtr_iter
    mov w20, #0
55: add x0, sp, #96
    mov x1, sp
    bl _nbtr_next
    cmp w0, #8
    b.ne 56f
    mov x0, sp
    bl nvtext
    add x9, sp, #176
    str x0, [x9, w20, uxtw #3]
    add w20, w20, #1
    cmp w20, #4
    b.lo 55b
56: CSTR x0, ""
    bl line
    ldr x0, [sp, #200]
    bl 58f
    ldr x0, [sp, #184]
    bl 58f
    ldr x0, [sp, #192]
    bl 58f
    ldr x0, [sp, #176]
    bl 58f
    b 57f
58: stp x29, x30, [sp, #-16-SK_SIZE]! ; (x0 item id) its name in gray
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #32]
    bl _item_find
    tbnz w0, #31, 59f
    mov w1, w0
    add x0, sp, #16
    mov w2, #1
    bl _item_set
    add x0, sp, #16
    bl item_name
    mov x1, x0
    bl gray2
59: ldp x29, x30, [sp], #16+SK_SIZE
    ret
57: ; WrittenBookContent
    mov x0, x19
    CSTR x1, "minecraft:written_book_content"
    mov x2, sp
    bl tip_get
    cmp w0, #10
    b.ne 6f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "author"
    bl _nbtr_get
    cmp w0, #8
    b.ne 52f
    add x0, sp, #48
    bl nvtext
    mov x21, x0
    mov x9, x0
51: ldrb w10, [x9], #1              ; not when it is blank
    cbz w10, 52f
    cmp w10, #' '
    b.eq 51b
    TR x0, "book.byAuthor"
    mov x1, x21
    bl fmt1
    mov x1, x0
    bl gray2
52: add x0, sp, #48
    mov x1, sp
    CSTR x2, "generation"
    bl _nbtr_get
    cbz w0, 53f
    add x0, sp, #48
    bl _nbtr_int
53: bl num
    mov x1, x0
    CSTR x0, "book.generation."
    bl join
    bl _gui_trd
    mov x1, x0
    bl gray2
6:  mov x0, x19
    bl charged_lines
    mov x0, x19
    bl rocket_lines
9:  LEAVE
; last_lines(const SK*): ominous bottle, and in the picker what is in a stew
last_lines:
    ENTER 176
    mov x19, x0
    str x0, [sp, #160]
    mov w20, #0
    CSTR x1, "minecraft:ominous_bottle_amplifier"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 1f
    mov x0, sp
    bl _nbtr_int
    mov w20, w0
    b 2f
1:  mov x0, x19
    CSTR x1, "ominous_bottle"
    bl is_item
    cbz w0, 3f
2:  mov x0, x19
    CSTR x1, "minecraft:ominous_bottle_amplifier"
    bl shows
    cbz w0, 3f
    CSTR x0, "minecraft:bad_omen"
    bl _eff_find
    tbnz w0, #31, 3f
    mov w1, w20
    bl effect_text
    mov x20, x0
    MOV32 w0, 120000
    bl clock
    mov x21, x0
    TR x0, "potion.withDuration"
    mov x1, x20
    mov x2, x21
    bl fmt2
    mov x1, x0
    CSTR x0, "\302\2479"
    bl line2
3:  LDV w9, tl_creative
    cbz w9, 9f
    mov x0, x19
    CSTR x1, "suspicious_stew"
    bl is_item
    cbz w0, 9f
    mov x0, x19
    CSTR x1, "minecraft:suspicious_stew_effects"
    bl shows
    cbz w0, 9f
    mov w27, #0                     ; effect_line: as long as it says; w28 counts
    mov w28, #0
    STV wzr, fx_n
    mov x0, x19
    CSTR x1, "minecraft:suspicious_stew_effects"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #9
    b.ne 5f
    add x0, sp, #96
    mov x1, sp
    bl _nbtr_iter
4:  add x0, sp, #96
    mov x1, sp
    bl _nbtr_next
    cmp w0, #10
    b.ne 5f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "id"
    bl _nbtr_get
    cbz w0, 4b
    add x0, sp, #48
    bl nvtext
    bl _eff_find
    tbnz w0, #31, 4b
    mov w20, w0
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "duration"
    bl _nbtr_get
    mov w21, #160                   ; SuspiciousStewEffects.DEFAULT_DURATION
    cbz w0, 41f
    add x0, sp, #48
    bl _nbtr_int
    mov w21, w0
41: mov w0, w20
    mov w1, w21
    mov w2, #0
    bl effect_line
    b 4b
5:  cbnz w28, 6f
    TR x1, "effect.none"
    bl gray2
6:  bl fx_mods
9:  ldr x19, [sp, #160]             ; effect_line uses it
    ; BeehiveBlockEntity's honey_level of BlockItemStateProperties
    mov x0, x19
    CSTR x1, "minecraft:block_state"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 91f
    cmp w0, #10
    b.ne 94f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "honey_level"
    bl _nbtr_get
    cmp w0, #8
    b.ne 94f
    add x0, sp, #48
    bl nvtext
    b 92f
91: mov x0, x19
    bl is_hive
    cbz w0, 94f
    CSTR x0, "0"
92: mov x20, x0
    mov x0, x19
    CSTR x1, "minecraft:block_state"
    bl shows
    cbz w0, 94f
    TR x0, "container.beehive.honey"
    mov x1, x20
    CSTR x2, "5"
    bl fmt2
    mov x1, x0
    bl gray2
94: LEAVE
; fx_mods(): the attributes that the effects of fx_list change (PotionContents.addPotionTooltip, item_tooltip.rs
; effect_modifier_lines)
fx_mods:
    ENTER 32
    mov w19, #0                     ; effect
    mov w20, #0                     ; lines
    mov w0, #SEC_RECDATA
    mov x1, sp
    bl _pack_sec
    cbz x0, 9f
    mov x21, x0
    ldr x22, [sp]
    lsr x22, x22, #2                ; words
1:  LDV w9, fx_n
    cmp w19, w9
    b.hs 9f
    ADR x9, fx_list
    add x9, x9, w19, uxtw #3
    ldp w23, w24, [x9]
    add w19, w19, #1
    mov w0, #SEC_EFFECTS
    add x1, sp, #8
    bl _pack_sec
    cbz x0, 9f
    ldr x9, [sp, #8]
    cmp x9, w23, uxtw #4
    b.ls 1b
    add x9, x0, w23, uxtw #4
    ldr w9, [x9, #12]               ; words: instant, n, then attribute, operation, f64 amount. tools/pack/build.py effects
    add x10, x9, #2
    cmp x10, x22
    b.hi 1b
    add x25, x21, x9, lsl #2
    ldr w26, [x25, #4]
    add x25, x25, #8
    add x10, x10, w26, uxtw #2
    cmp x10, x22
    b.hi 1b
2:  cbz w26, 1b
    sub w26, w26, #1
    ldp w27, w28, [x25]
    ldr d8, [x25, #8]
    add x25, x25, #16
    add w9, w24, #1
    scvtf d0, w9
    fmul d8, d8, d0
    fcmp d8, #0.0
    b.eq 2b
    cbnz w20, 3f
    mov w20, #1
    CSTR x0, ""
    bl line
    TR x1, "potion.whenDrank"
    CSTR x0, "\302\2475"
    bl line2
3:  CSTR x0, "minecraft:attribute"
    mov w1, w27
    bl _reg_name
    cbz x0, 2b
    add x27, x0, #10
    fabs d0, d8
    mov w9, #100
    cbnz w28, 4f
    mov x0, x27
    CSTR x1, "knockback_resistance"
    bl _strcmp
    cmp w0, #0
    mov w9, #10
    csinc w9, w9, wzr, eq
    fabs d0, d8
4:  scvtf d1, w9
    fmul d0, d0, d1
    bl dec2
    mov x23, x0
    CSTR x0, "attribute.name."
    mov x1, x27
    bl keyof
    mov x27, x0
    fcmp d8, #0.0
    CSTR x9, "attribute.modifier.plus."
    CSTR x10, "attribute.modifier.take."
    csel x0, x9, x10, gt
    str x0, [sp, #16]
    mov w0, w28
    bl num
    mov x1, x0
    ldr x0, [sp, #16]
    bl join
    bl _gui_trd
    mov x1, x23
    mov x2, x27
    bl fmt2
    mov x1, x0
    fcmp d8, #0.0
    CSTR x9, "\302\2479"
    CSTR x10, "\302\247c"
    csel x0, x9, x10, gt
    bl line2
    b 2b
9:  LEAVE

.include "tiplines.inc"
; _ui_tip_lines(const SK*, w1 1 = as in the picker) -> x0 cstr lines[], w1 how many: for tests
FN _ui_tip_lines
    stp x29, x30, [sp, #-16]!
    STV w1, tl_creative
    mov w1, #0
    bl tip_lines
    STV wzr, tl_creative
    STV xzr, ui_tp
    ADR x0, tl_ptr
    LDV w1, tl_n
    ldp x29, x30, [sp], #16
    ret

; item_tip(const SK*, w1 1 = also name its creative tabs): the tooltip at the mouse.
item_tip:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl tip_lines
    ldr x0, [sp, #16]
    bl tip_of
    ldp x29, x30, [sp], #32
    ret
tip_show:                           ; the lines alone
    ADR x0, tl_ptr
    LDV w1, tl_n
    cbz w1, 1f                      ; tooltip_display hides it
    ADR x9, _gui
    ldp w2, w3, [x9, #GU_MX]
    b _gui_tooltip
1:  ret
; tip_lines(const SK*, w1): fills tl_ptr. game/blocks/stations.rs build_stack_tooltip_lines
tip_lines:
    ENTER 16
    mov x19, x0
    mov w20, w1
    STV wzr, tl_n
    STV wzr, tl_depth
    LDV w9, tl_creative
    cbnz w9, 3f
    bl hidden
    cbnz w0, 9f
3:  mov x0, x19
    bl named
    bl line
    cbz w20, 2f
    ldr w0, [x19, #SK_ITEM]
    bl _item_rec
    cbz x0, 2f
    ldr w0, [x0, #IT_NAME]
    bl strs
    mov x21, x0
    mov w22, #0
1:  cmp w22, #TAB_COUNT
    b.hs 2f
    ADR x9, cr_tabs
    mov w10, #CT_SIZE
    umaddl x23, w22, w10, x9
    add w22, w22, #1
    ldrb w10, [x23, #CT_KIND]
    cbnz w10, 1b
    ldr x0, [x23, #CT_REG]
    mov x1, x21
    bl _reg_find
    tbnz w0, #31, 1b
    ldr x0, [x23, #CT_KEY]
    bl _gui_tr
    mov x1, x0
    CSTR x0, "\302\2479"
    bl line2
    b 1b
2:  mov x0, x19
    bl tip_body
9:  LEAVE
; tip_body(const SK*): the lines behind the name. A crossbow's arrows have them as well
tip_body:
    ENTER 112
    mov x19, x0
    bl own_lines
    mov x0, x19
    bl potion_lines
    mov x0, x19
    bl song_line
    mov x0, x19
    bl trim_lines
    mov x0, x19
    CSTR x1, "minecraft:stored_enchantments"
    bl ench_lines
    mov x0, x19
    CSTR x1, "minecraft:enchantments"
    bl ench_lines
    bl advanced
    mov w24, w0
    mov x0, x19
    CSTR x1, "minecraft:dyed_color"
    mov x2, sp
    bl tip_get
    cbz w0, 4f
    cbz w24, 3f
    mov x0, sp
    bl _nbtr_int
    and w9, w0, #0xffffff
    bl room
    mov x21, x0
    str x9, [sp, #-16]!
    mov x1, #16
    CSTR x2, "#%06X"
    bl _snprintf
    add sp, sp, #16
    mov x0, x21
    bl taken
    TR x9, "item.color"
    mov x0, x9
    mov x1, x21
    bl fmt1
    mov x1, x0
    CSTR x0, "\302\2477"
    bl line2
    b 4f
3:  TR x1, "item.dyed"
    CSTR x0, "\302\2477\302\247o"
    bl line2
4:  mov x0, x19
    bl profile_line
    mov x0, x19                     ; item_tooltip.rs lore_texts
    CSTR x1, "minecraft:lore"
    mov x2, sp
    bl tip_get
    cmp w0, #9
    b.eq 41f
    cmp w0, #8
    ccmp w0, #10, #4, ne
    b.ne 6f
    bl 45f
    b 6f
41: add x0, sp, #48
    mov x1, sp
    bl _nbtr_iter
5:  add x0, sp, #48
    mov x1, sp
    bl _nbtr_next
    cbz w0, 6f
    bl 45f
    b 5b
45: stp x29, x30, [sp, #-16]!       ; the component at sp
    add x0, sp, #16
    CSTR x1, "dark_purple"
    mov w2, #1
    bl styled
    bl line
    ldp x29, x30, [sp], #16
    ret
6:  mov x0, x19
    bl cube_line
    mov x0, x19
    bl attr_lines
    mov x0, x19
    CSTR x1, "minecraft:intangible_projectile"
    mov x2, sp
    bl tip_get
    cbz w0, 61f
    TR x1, "item.intangible"
    bl gray2
61: mov x0, x19
    CSTR x1, "minecraft:unbreakable"
    mov x2, sp
    bl tip_get
    cbz w0, 7f
    TR x1, "item.unbreakable"
    CSTR x0, "\302\2479"
    bl line2
7:  mov x0, x19
    bl sign_lines
    mov x0, x19
    bl last_lines
    mov x0, x19
    bl spawner_lines
    mov x0, x19
    bl adventure_lines
    cbz w24, 9f
    mov x0, x19
    CSTR x1, "minecraft:damage"
    bl shows
    cbz w0, 8f
    mov x0, x19
    bl _item_damaged
    cbz w0, 8f
    mov x0, x19
    bl _item_maxdmg
    mov w21, w0
    ldr w9, [x19, #SK_DAMAGE]
    subs w0, w21, w9
    csel w0, wzr, w0, lt
    bl num
    mov x22, x0
    mov w0, w21
    bl num
    mov x2, x0
    mov x21, x0
    TR x9, "item.durability"
    mov x0, x9
    mov x1, x22
    mov x2, x21
    bl fmt2
    bl line
8:  ldr w0, [x19, #SK_ITEM]
    bl _item_rec
    cbz x0, 9f
    ldr w0, [x0, #IT_NAME]
    bl strs
    mov x1, x0
    CSTR x0, "\302\2478"
    bl line2
9:  LEAVE

; ---------------------------------------------------------------- containers

.zerofill __DATA,__bss,opt_adv,4,2          ; option number of advancedItemTooltips
.set BK_W, 28                       ; see boxes
.set BK_H, 30
.zerofill __DATA,__bss,box_x,4,2
.zerofill __DATA,__bss,box_y,4,2
.zerofill __DATA,__bss,box_w,4,2
.zerofill __DATA,__bss,box_h,4,2
.zerofill __DATA,__bss,box_under,4,2        ; 1 = the recipe book covers the panel
.zerofill __DATA,__bss,box_title,512,3
.zerofill __DATA,__bss,cl_skip,4,2          ; 1 = the next release does nothing
.zerofill __DATA,__bss,cl_drag,4,2          ; button of the drag under way + 1, 0 = none
.zerofill __DATA,__bss,cl_mask,16,3         ; its slots
.zerofill __DATA,__bss,cl_at,8,3            ; mouse where it began
.zerofill __DATA,__bss,cl_double,4,2
.zerofill __DATA,__bss,cl_last,4,2          ; slot + 1 of the last press
.zerofill __DATA,__bss,cl_button,4,2
.zerofill __DATA,__bss,cl_time,8,3
.zerofill __DATA,__bss,cl_moved,SK_SIZE,3   ; what the last quick move moved
.zerofill __DATA,__bss,cl_out,90*4,3        ; i32 from _menu_drag_preview
.zerofill __DATA,__bss,kb,16*4,3            ; option numbers of keys
.set KB_INV, 0
.set KB_DROP, 1
.set KB_OFFHAND, 2
.set KB_CHAT, 3
.set KB_HOTBAR, 4                   ; to 12
.set KB_REPEAT, 13
.set KB_ADV, 14

; is_key(w0 KB_*, w1 virtual key) -> w0 1 when that key is bound to it
is_key:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    ADR x9, kb
    ldr w1, [x9, w0, uxtw #2]
    mov w0, #0
    tbnz w1, #31, 1f
    UI x0, UI_OPT
    bl _opt_key
    ldr w9, [sp, #16]
    cmp w0, w9
    cset w0, eq
1:  ldp x29, x30, [sp], #32
    ret

; _ui_container(MN*, cstr title or 0): shows an open menu of the kinds MK_INVENTORY to MK_MERCHANT. A
; creative player's own inventory becomes the creative screen.
FN _ui_container
    ENTER
    ADR x9, _ui
    str x0, [x9, #UI_MENU]
    mov x19, x0
    cbnz x1, 1f
    ldr x9, [x19, #MN_BE]
    cbz x9, 1f
    ldr x1, [x9, #BE_NAME]
1:  ADR x0, box_title
    strb wzr, [x0]
    cbz x1, 2f
    mov x2, #512
    bl _strlcpy
2:  ldr w9, [x19, #MN_KIND]
    cmp w9, #MK_LECTERN
    b.ne 21f
    STV wzr, rd_hand
    bl read_page
    mov w0, #SC_READ
    bl _ui_show
    LEAVE
21: bl cl_reset
    bl wk_open
    ldr w9, [x19, #MN_KIND]
    cbnz w9, 3f
    UI w9, UI_FLAGS
    tbz w9, #1, 3f
    bl cr_open
    mov w0, #SC_CREATIVE
    bl _ui_show
    LEAVE
3:  mov w0, #SC_CONTAINER
    bl _ui_show
    mov w0, #BO_OPEN
    bl book
    LEAVE
cl_reset:
    mov w9, #1
    STV w9, cl_skip
    STV wzr, cl_drag
    STV wzr, cl_double
    STV wzr, cl_last
    STV xzr, cl_time
    ret
x_box:
    ENTER
    UI x0, UI_MENU
    cbz x0, 2f
    mov w1, #-1
    bl _bdl_hover
2:  bl _ui_top
    cmp w0, #SC_CREATIVE
    b.ne 1f
    bl cr_close
1:  ACT UA_CLOSED
    ADR x9, _ui
    str xzr, [x9, #UI_MENU]
    LEAVE

; menu_now() -> x0 MN* whose slots are on screen, or 0
menu_now:
    stp x29, x30, [sp, #-16]!
    bl _ui_top
    UI x9, UI_MENU
    cmp w0, #SC_CREATIVE
    b.ne 1f
    LDV w10, cr_tab
    cmp w10, #TAB_INV
    b.eq 1f
    ADR x9, cr_mn
1:  mov x0, x9
    ldp x29, x30, [sp], #16
    ret

; box_place(): where the panel is. AbstractContainerScreen.init
box_place:
    ENTER
    bl _ui_top
    mov w19, #195
    mov w20, #136
    cmp w0, #SC_CREATIVE
    b.eq 5f
    mov w19, #176
    mov w20, #166
    UI x9, UI_MENU
    cbz x9, 5f
    ldr w10, [x9, #MN_KIND]
    cmp w10, #MK_CHEST
    b.ne 1f
    ldr w10, [x9, #MN_DATA]
    mov w11, #18
    mov w12, #114
    madd w20, w10, w11, w12
    b 5f
1:  cmp w10, #MK_MERCHANT
    b.hi 5f
    ADR x9, boxes
    add x9, x9, x10, lsl #5
    ldrh w19, [x9, #BK_W]
    ldrh w20, [x9, #BK_H]
5:  ADR x9, _gui
    ldp w10, w11, [x9, #GU_W]
    sub w10, w10, w19
    asr w10, w10, #1
    sub w11, w11, w20
    asr w11, w11, #1
    STV w10, box_x
    STV w11, box_y
    STV w19, box_w
    STV w20, box_h
    mov w0, #BO_SHIFT               ; beside an open recipe book
    bl book
    LDV w10, box_x
    add w10, w10, w0
    STV w10, box_x
    STV w1, box_under
    LEAVE
; hover_slot() -> w0 slot under the mouse, -1 none; w1 1 when the mouse is off the panel and the recipe book
hover_slot:
    ENTER
    mov w0, #BO_AREA
    bl book
    mov w21, w0
    bl menu_now
    ADR x9, _gui
    ldp w19, w20, [x9, #GU_MX]
    LDV w10, box_x
    sub w19, w19, w10
    LDV w10, box_y
    sub w20, w20, w10
    LDV w11, box_w
    LDV w12, box_h
    cmp w19, w11
    ccmp w20, w12, #2, lo
    cset w1, hs
    bic w1, w1, w21
    mov w9, #0
    cbz x0, 8f
    LDV w10, box_under
    cbnz w10, 8f
    ldr w10, [x0, #MN_NSLOTS]
    add x11, x0, #MN_SLOTS
1:  cmp w9, w10
    b.hs 8f
    ldrsh w12, [x11, #MS_X]
    ldrsh w13, [x11, #MS_Y]
    sub w12, w19, w12               ; one pixel of margin all around
    sub w13, w20, w13
    add w12, w12, #1
    add w13, w13, #1
    cmp w12, #18
    ccmp w13, #18, #2, lo
    b.lo 9f
    add x11, x11, #MS_SIZE
    add w9, w9, #1
    b 1b
8:  mov w9, #-1
9:  mov w0, w9
    LEAVE
; stack_at(MN*, w1 slot) -> x0 SK*. Leaf
stack_at:
    add x9, x0, w1, uxtw #4
    ldr x0, [x9, #MN_SLOTS+MS_STACK]
    ret

; click(w0 slot or -999, w1 button, w2 CK_*)
.zerofill __DATA,__bss,cr_snap,IV_N*SK_SIZE,3
click:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    bl menu_now
    cbz x0, 9f
    mov x22, x0
    cmp w21, #CK_QUICK_MOVE         ; BundleMouseActions.onSlotClicked
    ccmp w21, #CK_SWAP, #4, ne
    b.ne 4f
    mov w1, w19
    bl bdl_slot
    bl _bdl_unselect
4:  bl _ui_top
    cmp w0, #SC_CREATIVE
    b.eq 3f
    sxtw x1, w19
    mov w2, w20
    mov w3, w21
    ACT UA_SLOT
    cbnz x0, 9f
    mov w23, #-1                    ; taking a result teaches its recipe
    ldr w9, [x22, #MN_KIND]
    cbnz w19, 1f
    cmp w9, #MK_CRAFTING
    b.hi 1f
    mov x0, x22
    bl _menu_recipe
    mov w23, w0
    bl grid_sum
    mov w24, w0
1:  mov x0, x22
    mov w1, w19
    mov w2, w20
    mov w3, w21
    bl _menu_click
    mov w25, w0
    tbnz w23, #31, 2f
    bl grid_sum
    cmp w0, w24
    b.eq 2f
    mov w1, w23
    mov w0, #BO_CRAFTED
    bl book
2:  sxtw x1, w25
    ACT UA_CLICKED
    b 9f
3:  bl snap                         ; creative: the inventory's changes count, not the click
    mov x0, x22
    mov w1, w19
    mov w2, w20
    mov w3, w21
    bl _menu_click
    bl unsnap
9:  LEAVE
; grid_sum() -> w0 items in the crafting grid of x22. Leaf
grid_sum:
    add x9, x22, #MN_CRAFT+SK_SIZE+SK_COUNT
    mov w10, #9
    mov w0, #0
1:  ldr w11, [x9], #SK_SIZE
    add w0, w0, w11
    subs w10, w10, #1
    b.ne 1b
    ret
; snap(): remembers the inventory; unsnap(): reports what is different now
snap:
    ENTER
    UI x19, UI_INV
    cbz x19, 9f
    ADR x20, cr_snap
    mov w21, #IV_N
1:  mov x0, x20
    mov x1, x19
    bl _item_copy
    add x19, x19, #SK_SIZE
    add x20, x20, #SK_SIZE
    subs w21, w21, #1
    b.ne 1b
9:  LEAVE
unsnap:
    ENTER
    UI x19, UI_INV
    cbz x19, 9f
    ADR x20, cr_snap
    mov w21, #0
1:  ldr w9, [x19, #SK_COUNT]
    ldr w10, [x20, #SK_COUNT]
    cmp w9, w10
    b.ne 2f
    mov x0, x19
    mov x1, x20
    bl _item_same
    cbnz w0, 3f
    EMPTY x19
    b.ne 2f
    EMPTY x20
    b.eq 3f
2:  mov w1, w21
    mov x2, x19
    ACT UA_PICK
3:  mov x0, x20
    bl _item_clear
    add x19, x19, #SK_SIZE
    add x20, x20, #SK_SIZE
    add w21, w21, #1
    cmp w21, #IV_N
    b.lo 1b
9:  LEAVE

; mask_n() -> w0 slots in the drag. Leaf
mask_n:
    ADR x9, cl_mask
    ldr q0, [x9]
    cnt v0.16b, v0.16b
    addv b0, v0.16b
    fmov w0, s0
    ret
; in_mask(w0 slot) -> flags ne when it is. Leaf
in_mask:
    ADR x9, cl_mask
    lsr w10, w0, #6
    ldr x9, [x9, w10, uxtw #3]
    lsr x9, x9, x0
    tst x9, #1
    ret
; drag_slots(): the slot under the mouse joins the drag, the pressed one with the first move.
; AbstractContainerScreen.mouseDragged
drag_slots:
    ENTER
    LDV w19, cl_drag
    cbz w19, 9f
    bl menu_now
    cbz x0, 9f
    mov x20, x0
    ADR x9, _gui
    ldr x9, [x9, #GU_MX]
    LDV x10, cl_at
    cmp x9, x10                     ; the mouse has not moved yet
    b.eq 9f
    cbz x10, 1f
    STV xzr, cl_at
    LDV w0, cl_last
    sub w0, w0, #1
    bl 5f
1:  bl hover_slot
    bl 5f
9:  LEAVE
5:  tbnz w0, #31, 8f                ; slot w0 joins
    stp x29, x30, [sp, #-16]!
    mov w21, w0
    bl in_mask
    b.ne 7f
    bl mask_n
    ldr w9, [x20, #MN_CARRIED+SK_COUNT]
    cmp w19, #3                     ; a creative player's middle button never runs out
    b.eq 6f
    cmp w9, w0
    b.le 7f
6:  mov x0, x20
    mov w1, w21
    add x2, x20, #MN_CARRIED
    bl _menu_takes_one
    cbz w0, 7f
    ADR x9, cl_mask
    lsr w10, w21, #6
    ldr x11, [x9, w10, uxtw #3]
    mov x12, #1
    lsl x12, x12, x21
    orr x11, x11, x12
    str x11, [x9, w10, uxtw #3]
7:  ldp x29, x30, [sp], #16
8:  ret

; slot_down(w0 button) -> w0 1 when it is dealt with. container_screen.rs Clicks
slot_down:
    ENTER
    mov w19, w0
    bl box_place
    bl _ui_top
    cmp w0, #SC_CREATIVE
    b.ne 1f
    mov w0, w19
    bl cr_down
    cbz w0, 1f
    sub w0, w0, #1                  ; 1: leave it to the text field, 2: done
    LEAVE
1:  bl hover_slot                   ; the recipe book comes first
    mov w2, w0
    mov w1, w19
    LDV w3, ui_mods
    mov w0, #BO_DOWN
    bl book
    mov w20, w0
    tst w20, #BR_BLUR|BR_FOCUS
    b.eq 11f
    mov w9, #ID_BOOK
    tbnz w20, #3, 10f               ; BR_FOCUS
    LDV w10, ui_focus               ; the anvil's field keeps the keys
    cmp w10, w9
    b.ne 11f
    mov w9, #-1
10: STV w9, ui_focus
11: bl box_place                    ; it may have opened or closed
    tst w20, #BR_USED|BR_FIELD
    b.eq 12f
13: mov w9, #1                      ; the release throws nothing
    STV w9, cl_skip
    STV wzr, cl_drag
    STV wzr, cl_last
    STV wzr, cl_double
    and w0, w20, #BR_USED
    LEAVE
12: mov w0, w19
    bl wk_down
    mov w20, w0
    cbnz w0, 13b
    bl menu_now
    cbz x0, 9f
    mov x20, x0
    bl hover_slot
    mov w21, w0
    mov w22, w1
    ADR x9, _gui
    ldr x10, [x9, #GU_NOW]
    LDV x11, cl_time
    sub x11, x10, x11
    MOV32 w12, 250000000
    cmp x11, x12
    LDV w11, cl_last
    add w12, w21, #1
    ccmp w11, w12, #0, lo
    LDV w11, cl_button
    ccmp w11, w19, #0, eq
    cset w9, eq
    STV w9, cl_double
    STV x10, cl_time
    STV w12, cl_last
    STV w19, cl_button
    STV wzr, cl_skip
    cmp w19, #2                     ; the middle button only copies, and only in creative
    b.ne 2f
    UI w9, UI_FLAGS
    tbz w9, #1, 9f
2:  tbz w21, #31, 3f
    cbz w22, 9f
3:  LDV w9, cl_drag
    cbnz w9, 9f
    add x9, x20, #MN_CARRIED
    EMPTY x9
    b.eq 4f
    add w9, w19, #1                 ; something in hand: a drag may begin
    STV w9, cl_drag
    ADR x9, cl_mask
    stp xzr, xzr, [x9]
    ADR x9, _gui
    ldr x9, [x9, #GU_MX]
    STV x9, cl_at
    b 9f
4:  mov w9, #1
    STV w9, cl_skip
    tbnz w21, #31, 9f               ; nothing in hand and nothing under it
    mov w2, #CK_CLONE
    cmp w19, #2
    b.eq 5f
    LDV w9, ui_mods
    mov w2, #CK_PICKUP
    tbz w9, #0, 5f
    bl moved
    mov w2, #CK_QUICK_MOVE
5:  mov w0, w21
    mov w1, w19
    bl click
9:  mov w0, #1
    LEAVE
; moved(): in slot_down and slot_up: remembers the stack in slot w21 of x20 for a Shift double click
moved:
    stp x29, x30, [sp, #-16]!
    mov x0, x20
    mov w1, w21
    bl stack_at
    mov x1, x0
    ADR x0, cl_moved
    bl _item_copy
    ldp x29, x30, [sp], #16
    ret

slot_up:
    ENTER
    mov w19, w0
    bl box_place
    STV wzr, cr_hold
    STV wzr, wk_hold
    bl menu_now
    cbz x0, 9f
    mov x20, x0
    bl drag_slots
    bl hover_slot
    mov w21, w0
    mov w22, w1
    LDV w9, cl_double
    cbz w9, 2f
    tbnz w21, #31, 2f
    cbnz w19, 2f
    mov x0, x20
    mov w1, w21
    bl _menu_can_pick_all
    cbz w0, 2f
    LDV w9, ui_mods                 ; a double click gathers, with Shift it moves all of a kind
    tbnz w9, #0, 1f
    mov w0, w21
    mov w1, w19
    mov w2, #CK_PICKUP_ALL
    bl click
    b 11f
1:  bl move_all
11: STV wzr, cl_double
    STV xzr, cl_time
    STV wzr, cl_skip
    b 8f
2:  LDV w23, cl_drag
    cbz w23, 3f
    sub w9, w23, #1
    cmp w9, w19
    b.eq 3f
    STV wzr, cl_drag                ; the other button gives the drag up
    mov w9, #1
    STV w9, cl_skip
    b 9f
3:  LDV w9, cl_skip
    cbz w9, 4f
    STV wzr, cl_skip
    b 9f
4:  cbz w23, 6f
    bl mask_n
    cbz w0, 6f
    sub w24, w23, #1                ; the drag: start, each slot, end
    STV wzr, cl_drag
    mov w0, #-999
    lsl w1, w24, #2
    mov w2, #CK_QUICK_CRAFT
    bl click
    mov w25, #0
5:  mov w0, w25
    bl in_mask
    b.eq 51f
    mov w0, w25
    mov w9, #1
    orr w1, w9, w24, lsl #2
    mov w2, #CK_QUICK_CRAFT
    bl click
51: add w25, w25, #1
    cmp w25, #90
    b.lo 5b
    mov w0, #-999
    mov w9, #2
    orr w1, w9, w24, lsl #2
    mov w2, #CK_QUICK_CRAFT
    bl click
    b 8f
6:  add x9, x20, #MN_CARRIED
    EMPTY x9
    b.eq 8f
    mov w0, w21
    mov w2, #CK_PICKUP
    tbz w21, #31, 7f
    cbz w22, 8f                     ; on the panel but on no slot
    mov w0, #-999
    b 71f
7:  mov w2, #CK_CLONE
    cmp w19, #2
    b.eq 71f
    LDV w9, ui_mods
    mov w2, #CK_PICKUP
    tbz w9, #0, 71f
    bl moved
    mov w0, w21
    mov w2, #CK_QUICK_MOVE
71: mov w1, w19
    bl click
8:  STV wzr, cl_drag
9:  LEAVE
; move_all(): every slot of the menu x20 that holds what the last quick move moved, from w21's side
move_all:
    ENTER
    UI w9, UI_FLAGS                 ; a server counts single clicks: it only gets the one
    tbnz w9, #4, 1f
    bl snap
    mov x0, x20
    mov w1, w21
    ADR x2, cl_moved
    bl _menu_quick_move_all
    bl _ui_top
    cmp w0, #SC_CREATIVE
    b.eq 2f
    mov x1, #1
    ACT UA_CLICKED
    LEAVE
2:  bl unsnap
    LEAVE
1:  mov w0, w21
    mov w1, #0
    mov w2, #CK_QUICK_MOVE
    bl click
    LEAVE

; k_box(w0 key, w1 mods) -> 1 when used
k_box:
    ENTER
    mov w19, w0
    mov w20, w1
    bl field                        ; the recipe book's search takes all keys
    cbnz x0, 7f
    mov w0, w19
    bl wk_key
    cbnz w0, 21f
    mov w21, #1
    mov w0, #KB_CHAT
    mov w1, w19
    bl is_key
    cbnz w0, 2f
    mov w21, #2
    mov w0, #KB_REPEAT
    mov w1, w19
    bl is_key
    cbz w0, 3f
2:  mov w0, #BO_KEY
    mov w1, w21
    mov w2, w20
    bl book
    cbz w0, 3f
    tbz w0, #3, 21f
    mov w9, #ID_BOOK
    STV w9, ui_focus
21: mov w9, #1
    STV w9, ui_eat
    b 8f
7:  mov w0, #0
    LEAVE
3:  mov w0, #KB_INV
    mov w1, w19
    bl is_key
    cbz w0, 1f
    bl _ui_back
    b 8f
1:  mov w0, w19
    mov w1, w20
    bl slot_key
    LEAVE
8:  mov w0, #1
    LEAVE
; slot_key(w0 key, w1 mods) -> 1: the keys that work on the slot under the mouse. checkHotbarKeyPressed
slot_key:
    ENTER
    mov w19, w0
    mov w20, w1
    bl box_place
    bl menu_now
    cbz x0, 9f
    mov x21, x0
    bl hover_slot
    tbnz w0, #31, 9f
    mov w22, w0
    add x9, x21, #MN_CARRIED
    EMPTY x9
    b.ne 5f
    mov w23, #0
1:  add w0, w23, #KB_HOTBAR
    mov w1, w19
    bl is_key
    cbnz w0, 2f
    add w23, w23, #1
    cmp w23, #9
    b.lo 1b
    mov w0, #KB_OFFHAND
    mov w1, w19
    bl is_key
    cbz w0, 5f
    mov w23, #40
2:  mov w0, w22
    mov w1, w23
    mov w2, #CK_SWAP
    bl click
    b 8f
5:  mov w0, #KB_DROP
    mov w1, w19
    bl is_key
    cbz w0, 9f
    mov x0, x21
    mov w1, w22
    bl stack_at
    EMPTY x0
    b.eq 9f
    mov w0, w22
    ubfx w1, w20, #1, #1            ; with Command or Control the whole stack
    mov w2, #CK_THROW
    bl click
8:  mov w9, #1
    STV w9, ui_eat
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

b_box:
    BEGIN
    bl b_anvil
    mov w0, #BO_FIELD
    bl book
    cbz x0, 9f
    mov w19, w1
    mov w20, w2
    mov x2, x0
    ADDW WK_FIELD, #ID_BOOK, w19, 0, w20, 0, #81, #14, WF_IDLE
9:  END
; shade(): what darkens the world behind a container: 0xc0101010 to 0xd0101010
shade:
    ENTER
    ADR x9, _gui
    ldp w20, w21, [x9, #GU_W]
    mov w19, #0
1:  mul w9, w19, w21                ; one strip per step of the alpha
    mov w10, #17
    udiv w1, w9, w10
    add w19, w19, #1
    mul w9, w19, w21
    udiv w9, w9, w10
    sub w3, w9, w1
    mov w0, #0
    mov w2, w20
    add w9, w19, #0xbf
    MOV32 w4, 0x101010
    orr w4, w4, w9, lsl #24
    bl _gui_fill
    cmp w19, #17
    b.lo 1b
    LEAVE

; BK: what each kind of menu looks like
.set BK_TEX, 0
.set BK_TITLE, 8                    ; cstr key
.set BK_X, 16                       ; i32, -1 = centred, -2 = the screen does it
.set BK_INV, 20                     ; y of the word above the inventory, 0 = none
.set BK_Y, 24                       ; y of the title
; BK_W 28, BK_H 30                    u16 size of the panel; a chest's height is its rows'
.set BK_SIZE, 32
.macro BOX tex, key, x, inv, y=6, w=176, h=166
    PSTRC "gui/container/\tex"
    PSTRC "\key"
    .long \x, \inv, \y
    .short \w, \h
.endm
.section __DATA,__const
.p2align 3
boxes:
    BOX inventory, "container.crafting", 97, 0
    BOX crafting_table, "container.crafting", 29, 72
    BOX generic_54, "container.chest", 8, 0
    BOX furnace, "container.furnace", -1, 72
    BOX blast_furnace, "container.blast_furnace", -1, 72
    BOX smoker, "container.smoker", -1, 72
    BOX dispenser, "container.dispenser", -1, 72
    BOX hopper, "container.hopper", 8, 39, 6, 176, 133
    BOX shulker_box, "container.shulkerBox", 8, 73, 6, 176, 167
    BOX stonecutter, "container.stonecutter", 8, 72, 5
    BOX anvil, "container.repair", 60, 72
    BOX enchanting_table, "container.enchant", 8, 72
    BOX brewing_stand, "container.brewing", -1, 72
    BOX grindstone, "container.grindstone_title", 8, 72
    BOX smithing, "container.upgrade", 44, 72, 15
    BOX loom, "container.loom", 8, 72, 4
    BOX cartography_table, "container.cartography_table", 8, 72, 4
    BOX beacon, "container.beacon", -2, 0, 0, 230, 219
    BOX villager, "merchant.trades", -2, 72, 6, 276, 166
    BOX inventory, "container.crafting", -2, 0      ; the creative screen draws itself
    BOX crafter, "container.crafter", -1, 72
    BOX inventory, "container.inventory", -2, 0     ; the lectern has a screen of its own
    BOX horse, "container.inventory", -2, 72        ; mount_marks draws its title
.text
.set MK_MOUNT, 22                       ; mountmenu.s, which says what MN_DATA has
.set INK, 0xff404040

h_box:
    ENTER
    bl shade
    bl box_place
    UI x19, UI_MENU
    cbz x19, 99f
    ldr w20, [x19, #MN_KIND]
    cmp w20, #MK_MOUNT
    b.hi 99f
    ADR x9, boxes
    mov w10, #BK_SIZE
    umaddl x21, w20, w10, x9
    LDV w22, box_x
    LDV w23, box_y
    LDV w24, box_h
    ldr x0, [x21, #BK_TEX]
    cmp w20, #MK_MOUNT
    b.ne 11f
    ldr w9, [x19, #MN_DATA+8]
    cmp w9, #2                      ; NautilusInventoryScreen
    b.ne 11f
    CSTR x0, "gui/container/nautilus"
11: bl _gui_tex
    mov x25, x0
    mov w4, w24
    cmp w20, #MK_CHEST
    b.ne 1f
    sub w4, w24, #97                ; a chest: rows, then the inventory's part of the picture
1:  mov w1, w22
    mov w2, w23
    LDV w3, box_w
    mov w5, #0
    mov w6, #0
    mov w7, #-1
    bl _gui_blit
    cmp w20, #MK_CHEST
    b.ne 2f
    mov x0, x25
    mov w1, w22
    sub w9, w24, #97
    add w2, w23, w9
    mov w3, #176
    mov w4, #96
    mov w5, #0
    mov w6, #126
    mov w7, #-1
    bl _gui_blit
2:  sub w9, w20, #MK_FURNACE
    cmp w9, #2
    b.hi 3f
    mov w0, w20
    bl burning
3:  cbnz w20, 4f                    ; the player in the inventory
    UI x0, UI_INV
    add w1, w22, #26
    add w2, w23, #8
    add w3, w22, #75
    add w4, w23, #78
    fmov s0, #30.0
    bl _gui_figure
    cbnz w0, 4f
    add w0, w22, #26
    add w1, w23, #8
    mov w2, #49
    mov w3, #70
    MOV32 w4, 0xff202020
    bl _gui_fill
4:  ADR x26, box_title
    ldrb w9, [x26]
    cmp w20, #MK_INVENTORY
    ccmp w9, #0, #4, ne
    b.ne 5f
    ldr x0, [x21, #BK_TITLE]
    bl _gui_tr
    mov x26, x0
    cmp w20, #MK_CHEST
    b.ne 5f
    ldr w9, [x19, #MN_DATA]
    cmp w9, #6
    b.lo 5f
    TR x26, "container.chestDouble"
5:  ldr w25, [x21, #BK_X]
    tbz w25, #31, 6f
    cmn w25, #2
    b.eq 61f
    mov x0, x26
    bl _text_width
    mov w9, #176
    sub w9, w9, w0
    asr w25, w9, #1
6:  mov x0, x26
    add w1, w22, w25
    ldr w2, [x21, #BK_Y]
    add w2, w2, w23
    MOV32 w3, INK
    mov w4, #0
    bl _text_draw
61: ldr w25, [x21, #BK_INV]
    sub w9, w24, #94
    cmp w20, #MK_CHEST
    csel w25, w9, w25, eq
    cbz w25, 7f
    TR x9, "container.inventory"
    mov x0, x9
    mov w9, #107
    mov w10, #8
    cmp w20, #MK_MERCHANT
    csel w9, w9, w10, eq
    add w1, w22, w9
    add w2, w23, w25
    MOV32 w3, INK
    mov w4, #0
    bl _text_draw
7:  mov w0, w20
    bl wk_draw
    cmp w20, #MK_CRAFTER
    b.ne 71f
    bl crafter_marks
71: cmp w20, #MK_MOUNT
    b.ne 72f
    bl mount_marks
72: bl draw_slots
    LDV w1, ui_mods
    mov w0, #BO_BACK
    bl book
99: LEAVE
; mount_marks(): the slots this animal has, what an empty one is for, its chest and its name.
; game/interface/mount_menu.rs draw_mount_background
mount_marks:
    ENTER
    UI x19, UI_MENU
    LDV w20, box_x
    LDV w21, box_y
    ldr w22, [x19, #MN_DATA]        ; columns
    add w23, w20, #79
1:  cbz w22, 2f
    CSTR x0, "gui/sprites/container/horse/chest_slots"
    bl _gui_tex
    mov w9, #5                      ; the picture has five
    cmp w22, w9
    csel w24, w22, w9, lo
    ldrh w9, [x0, #SR_W]
    ldrh w10, [x0, #SR_H]
    mul w9, w9, w24
    ucvtf s6, w9
    fmov s0, #5.0
    fdiv s6, s6, s0
    ucvtf s7, w10
    movi d4, #0
    movi d5, #0
    scvtf s0, w23
    add w9, w21, #17
    scvtf s1, w9
    mov w9, #18
    mul w25, w24, w9
    ucvtf s2, w25
    mov w9, #54
    ucvtf s3, w9
    mov w1, #-1
    bl _gui_region
    add w23, w23, w25
    sub w22, w22, w24
    b 1b
2:  mov w22, #0                     ; saddle, then what it wears
3:  ldr w9, [x19, #MN_DATA+4]
    lsr w9, w9, w22
    tbz w9, #0, 5f
    mov w9, #18
    madd w23, w22, w9, w21
    CSTR x0, "gui/sprites/container/slot"
    bl _gui_tex
    add w1, w20, #7
    add w2, w23, #17
    mov w3, #18
    mov w4, #18
    mov w5, #-1
    bl _gui_sprite
    add x9, x19, #MN_SLOTS
    add x9, x9, w22, uxtw #4
    ldr x9, [x9, #MS_STACK]
    ldp w10, w11, [x9, #SK_ITEM]
    cmp w11, #0
    ccmp w10, #0, #4, gt
    b.ne 5f
    CSTR x0, "gui/sprites/container/slot/saddle"
    cbz w22, 4f
    CSTR x0, "gui/sprites/container/slot/horse_armor"
    ldr w9, [x19, #MN_DATA+8]
    cbz w9, 4f
    CSTR x0, "gui/sprites/container/slot/llama_armor"
    cmp w9, #1
    b.eq 4f
    CSTR x0, "gui/sprites/container/slot/nautilus_armor_inventory"
4:  bl _gui_tex
    add w1, w20, #8
    add w2, w23, #18
    mov w3, #16
    mov w4, #16
    mov w5, #-1
    bl _gui_sprite
5:  add w22, w22, #1
    cmp w22, #2
    b.lo 3b
    bl _mmenu_title
    add w1, w20, #8
    add w2, w21, #6
    MOV32 w3, INK
    mov w4, #0
    bl _text_draw
    LEAVE
; crafter_marks(): the slots that are switched off, and whether it has power. screen_layout.rs crafter
crafter_marks:
    ENTER
    UI x19, UI_MENU
    add x19, x19, #MN_DATA
    LDV w20, box_x
    LDV w21, box_y
    mov w22, #0
1:  ldr w9, [x19, w22, uxtw #2]
    cmp w9, #1
    b.ne 2f
    CSTR x0, "gui/sprites/container/crafter/disabled_slot"
    bl _gui_tex
    mov w9, #3
    udiv w10, w22, w9
    msub w11, w10, w9, w22
    mov w9, #18
    madd w1, w11, w9, w20
    add w1, w1, #25
    madd w2, w10, w9, w21
    add w2, w2, #16
    mov w3, #18
    mov w4, #18
    mov w5, #-1
    bl _gui_sprite
2:  add w22, w22, #1
    cmp w22, #9
    b.lo 1b
    ldr w9, [x19, #9*4]
    CSTR x0, "gui/sprites/container/crafter/unpowered_redstone"
    CSTR x10, "gui/sprites/container/crafter/powered_redstone"
    cmp w9, #1
    csel x0, x10, x0, eq
    bl _gui_tex
    add w1, w20, #97
    add w2, w21, #35
    mov w3, #16
    mov w4, #16
    mov w5, #-1
    bl _gui_sprite
    LEAVE
; crafter_tip(MN*, w1 slot under the mouse, empty): that a click switches it off. machines/crafter.rs crafter_tooltip
crafter_tip:
    UI w9, UI_FLAGS
    tbnz w9, #2, 1f                 ; UF_SPECTATOR
    ldr w9, [x0, #MN_KIND]
    cmp w9, #MK_CRAFTER
    ccmp w1, #9, #2, eq
    b.hs 1f
    add x9, x0, #MN_DATA
    ldr w9, [x9, w1, uxtw #2]
    cmp w9, #1
    b.eq 1f
    stp x29, x30, [sp, #-16]!
    TR x0, "gui.togglable_slot"
    bl tip
    ldp x29, x30, [sp], #16
1:  ret

; burning(w0 kind): flame and arrow. game/interface/inventory_slots.rs
burning:
    ENTER
    mov w20, w0
    UI x19, UI_MENU
    ldp w21, w22, [x19, #MN_DATA]   ; ticks of fire left, of all of it
    cmp w21, #0
    b.le 1f
    mov w9, #200
    cmp w22, #0
    csel w22, w9, w22, le
    mov w9, #13                     ; ceil(left / all * 13) + 1
    mul w9, w21, w9
    add w9, w9, w22
    sub w9, w9, #1
    udiv w9, w9, w22
    add w23, w9, #1
    cmp w23, #14
    mov w9, #14
    csel w23, w9, w23, gt
    CSTR x0, "gui/sprites/container/furnace/lit_progress"
    CSTR x9, "gui/sprites/container/blast_furnace/lit_progress"
    CSTR x10, "gui/sprites/container/smoker/lit_progress"
    cmp w20, #MK_BLAST
    csel x0, x9, x0, eq
    cmp w20, #MK_SMOKER
    csel x0, x10, x0, eq
    bl _gui_tex
    mov w9, #14
    sub w6, w9, w23
    LDV w1, box_x
    add w1, w1, #56
    LDV w2, box_y
    add w2, w2, #36
    add w2, w2, w6
    mov w3, #14
    mov w4, w23
    mov w5, #0
    mov w7, #-1
    bl _gui_blit
1:  ldp w21, w22, [x19, #MN_DATA+8] ; ticks cooked, of all
    cmp w21, #0
    ccmp w22, #0, #4, gt
    b.le 9f
    mov w9, #24
    mul w9, w21, w9
    add w9, w9, w22
    sub w9, w9, #1
    udiv w23, w9, w22
    cmp w23, #24
    mov w9, #24
    csel w23, w9, w23, gt
    CSTR x0, "gui/sprites/container/furnace/burn_progress"
    CSTR x9, "gui/sprites/container/blast_furnace/burn_progress"
    CSTR x10, "gui/sprites/container/smoker/burn_progress"
    cmp w20, #MK_BLAST
    csel x0, x9, x0, eq
    cmp w20, #MK_SMOKER
    csel x0, x10, x0, eq
    bl _gui_tex
    LDV w1, box_x
    add w1, w1, #79
    LDV w2, box_y
    add w2, w2, #34
    mov w3, w23
    mov w4, #16
    mov w5, #0
    mov w6, #0
    mov w7, #-1
    bl _gui_blit
9:  LEAVE

; cooled(const SK*) -> s0 0..1 of its cooldown left
cooled:
    UI x9, UI_COOLDOWN
    cbz x9, 1f
    UI s0, UI_PART
    br x9
1:  movi d0, #0
    ret
; draw_stack(const SK*, w1 x, w2 y, x3 count text or 0)
draw_stack:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov x22, x3
    EMPTY x19
    b.eq 9f
    bl _gui_item
    mov x0, x19
    bl cooled
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov x3, x22
    bl _gui_item_marks
9:  LEAVE
; glow(cstr sprite, w1 x, w2 y): the slot highlight, 24 pixels around a slot
glow:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    bl _gui_tex
    ldp w1, w2, [sp, #16]
    sub w1, w1, #4
    sub w2, w2, #4
    mov w3, #24
    mov w4, #24
    mov w5, #-1
    bl _gui_sprite
    ldp x29, x30, [sp], #32
    ret
VALS slot_icons, "", "gui/sprites/container/slot/boots", "gui/sprites/container/slot/leggings", "gui/sprites/container/slot/chestplate", "gui/sprites/container/slot/helmet"
.text

; draw_slots(): highlight, the menu's stacks with what a drag would do to them, highlight
draw_slots:
    ENTER 32
    bl drag_slots
    bl menu_now
    cbz x0, 9f
    mov x19, x0
    bl hover_slot
    ldr w9, [x19, #MN_KIND]         ; NonInteractiveResultSlot.isHighlightable
    mov w20, w0
    cmp w9, #MK_CRAFTER
    b.ne 11f
    cmp w0, #45
    b.ne 11f
    mov w20, #-1
11:
    LDV w22, box_x
    LDV w23, box_y
    tbnz w20, #31, 1f
    bl 20f
    CSTR x0, "gui/sprites/container/slot_highlight_back"
    bl glow
1:  LDV w24, cl_drag
    mov w25, #0                     ; slots in the drag
    cbz w24, 2f
    bl mask_n
    mov w25, w0
    cmp w25, #2
    b.lo 2f
    mov x0, x19
    sub w1, w24, #1
    ADR x2, cl_mask
    ADR x3, cl_out
    bl _menu_drag_preview
2:  mov w21, #0
3:  ldr w9, [x19, #MN_NSLOTS]
    cmp w21, w9
    b.hs 7f
    add x26, x19, w21, uxtw #4
    add x26, x26, #MN_SLOTS
    ldrsh w27, [x26, #MS_X]
    ldrsh w28, [x26, #MS_Y]
    cmn w27, #1000
    b.lt 6f
    add w27, w27, w22
    add w28, w28, w23
    cbz w25, 5f
    mov w0, w21
    bl in_mask
    b.eq 5f
    cmp w25, #1                     ; the first slot of a drag shows nothing
    b.eq 6f
    ADR x9, cl_out
    ldr w9, [x9, w21, uxtw #2]
    tbnz w9, #31, 5f
    str w9, [sp, #24]
    mov w0, w27
    mov w1, w28
    mov w2, #16
    mov w3, #16
    MOV32 w4, 0x80ffffff
    bl _gui_fill
    ldr w9, [sp, #24]
    ldp x10, x11, [x19, #MN_CARRIED]
    ldp x12, x13, [x19, #MN_CARRIED+16]
    sub sp, sp, #32
    stp x10, x11, [sp]
    stp x12, x13, [sp, #16]
    and w10, w9, #0xffff
    str w10, [sp, #SK_COUNT]
    mov x3, #0
    tbz w9, #16, 4f
    mov w0, w10                     ; full: yellow
    bl yellow
    mov x3, x0
4:  mov x0, sp
    mov w1, w27
    mov w2, w28
    bl draw_stack
    add sp, sp, #32
    b 6f
5:  ldr x0, [x26, #MS_STACK]
    cbz x0, 6f
    EMPTY x0
    b.eq 51f
    mov w1, w27
    mov w2, w28
    mov x3, #0
    bl draw_stack
    b 6f
51: ldrb w9, [x26, #MS_KIND]        ; pictures of what belongs into empty armor slots
    CSTR x0, "gui/sprites/container/slot/shield"
    cmp w9, #SLK_OFFHAND
    b.eq 52f
    cmp w9, #SLK_ARMOR
    b.ne 6f
    ldrb w9, [x26, #MS_ARG]
    sub w10, w9, #1
    cmp w10, #3
    b.hi 6f
    ADR x10, slot_icons
    ldr x0, [x10, w9, uxtw #3]
52: bl _gui_tex
    mov w1, w27
    mov w2, w28
    bl _gui_icon
6:  add w21, w21, #1
    b 3b
7:  tbnz w20, #31, 9f
    bl 20f
    CSTR x0, "gui/sprites/container/slot_highlight_front"
    bl glow
9:  LEAVE
20: add x9, x19, w20, uxtw #4       ; place of the slot under the mouse
    ldrsh w1, [x9, #MN_SLOTS+MS_X]
    ldrsh w2, [x9, #MN_SLOTS+MS_Y]
    add w1, w1, w22
    add w2, w2, w23
    ret
; yellow(w0 number) -> cstr
yellow:
    stp x29, x30, [sp, #-16]!
    bl num
    mov x1, x0
    CSTR x0, "\302\247e"
    bl join
    ldp x29, x30, [sp], #16
    ret

; eff_beside() -> w0 GUI pixels free beside the survival or creative inventory, w1 where they start.
; w0 0: another screen, or less than the 32 an effect needs. EffectsInInventory.canSeeEffects
eff_beside:
    ENTER
    bl _ui_top
    mov w19, #195
    cmp w0, #SC_CREATIVE
    b.eq 1f
    cmp w0, #SC_CONTAINER
    b.ne 8f
    UI x9, UI_MENU
    cbz x9, 8f
    ldr w9, [x9, #MN_KIND]
    cmp w9, #MK_INVENTORY
    b.ne 8f
    mov w19, #176
1:  bl box_place
    LDV w1, box_x
    add w1, w1, w19
    add w1, w1, #2
    ADR x9, _gui
    ldr w0, [x9, #GU_W]
    sub w0, w0, w1
    cmp w0, #32
    b.ge 9f
8:  mov w0, #0
9:  LEAVE
; cut(cstr, w1 width) -> cstr: as much of it as fits before "..."
cut:
    ENTER
    mov x19, x0
    mov w20, w1
    CSTR x0, "..."
    mov w1, #0
    bl _text_width_f
    scvtf s8, w20
    fsub s8, s8, s0
    bl room
    mov x21, x0
    mov x1, x19
    mov x2, #1024
    bl _strlcpy
    mov x0, x21
    bl _strlen
    mov x22, x0
1:  cbz x22, 3f
    strb wzr, [x21, x22]
    mov x0, x21
    mov w1, #0
    bl _text_width_f
    fcmp s0, s8
    b.ls 3f
2:  sub x22, x22, #1                ; whole characters
    ldrb w9, [x21, x22]
    and w9, w9, #0xc0
    cmp w9, #0x80
    b.ne 1b
    cbnz x22, 2b
3:  MOV32 w9, 0x2e2e2e
    str w9, [x21, x22]
    mov x0, x21
    bl taken
    LEAVE
; eff_panels() -> x0 name, x1 time of the effect under the mouse whose panel does not show all of it, or 0.
; inventory_effects.rs panels, paint
eff_panels:
    ENTER 48
    ; [sp] order, [sp,#16] what to return, [sp,#32] panel width, [sp,#36] name width
    stp xzr, xzr, [sp, #16]
    bl eff_beside
    cbz w0, 9f
    mov w21, w1
    sub w22, w0, #7                 ; widest panel
    cmp w0, #120
    mov w9, #32
    csel w22, w9, w22, lt
    mov x0, sp
    mov w1, #0
    bl eff_order
    cbz w0, 9f
    mov w20, w0
    mov x19, x1
    mov w23, #33
    cmp w20, #5
    b.ls 1f
    mov w9, #132
    sub w10, w20, #1
    udiv w23, w9, w10
1:  mov w24, #0
    LDV w25, box_y
2:  cmp w24, w20
    b.hs 9f
    mov x9, sp
    ldrb w9, [x9, w24, uxtw]
    add x26, x19, x9, lsl #4
    ldr w0, [x26, #EI_ID]
    mov w1, #0
    bl effect_text
    mov x27, x0
    ldr w9, [x26, #EI_AMP]
    sub w10, w9, #1
    cmp w10, #8
    b.hi 3f
    add w0, w9, #1
    bl num
    mov x1, x0
    CSTR x0, "enchantment.level."
    bl join
    bl _gui_tr_or0
    cbz x0, 3f
    mov x1, x0
    CSTR x0, " "
    bl join
    mov x1, x0
    mov x0, x27
    bl join
    mov x27, x0
3:  ldr w0, [x26, #EI_DUR]
    tbnz w0, #31, 4f
    bl clock
    b 5f
4:  TR x0, "effect.duration.infinite"
5:  mov x28, x0
    bl _text_width
    str w0, [sp, #32]
    mov x0, x27
    bl _text_width
    str w0, [sp, #36]
    ldr w9, [sp, #32]
    cmp w0, w9
    csel w9, w0, w9, gt
    add w9, w9, #39
    cmp w9, w22
    csel w9, w22, w9, gt
    str w9, [sp, #32]
    ldr w9, [x26, #EI_FLAGS]
    CSTR x0, "gui/sprites/container/inventory/effect_background"
    tbz w9, #0, 6f
    CSTR x0, "gui/sprites/container/inventory/effect_background_ambient"
6:  bl _gui_tex
    mov w1, w21
    mov w2, w25
    ldr w3, [sp, #32]
    mov w4, #32
    mov w5, #-1
    bl _gui_sprite
    ldp w9, w10, [sp, #32]
    subs w1, w9, #39
    b.le 7f
    mov x0, x27
    cmp w10, w1
    b.le 61f
    bl cut
61: add w1, w21, #32
    add w2, w25, #7
    mov w3, #-1
    mov w4, #TF_SHADOW
    bl _text_draw
    mov x0, x28
    add w1, w21, #32
    add w2, w25, #16
    MOV32 w3, GREY
    mov w4, #TF_SHADOW
    bl _text_draw
7:  ldr w0, [x26, #EI_ID]
    bl eff_icon
    cbz x0, 71f
    add w1, w21, #7
    add w2, w25, #7
    mov w3, #18
    mov w4, #18
    mov w5, #-1
    bl _gui_picture
71: ldp w12, w13, [sp, #32]
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_MX]
    sub w10, w10, w21
    sub w11, w11, w25
    cmp w10, w12                    ; both edges belong to it
    b.hi 8f
    cmp w11, w23
    b.hi 8f
    stp xzr, xzr, [sp, #16]
    sub w12, w12, #39
    cmp w12, #0
    b.le 72f
    cmp w13, w12
    b.le 8f
72: stp x27, x28, [sp, #16]
8:  add w24, w24, #1
    add w25, w25, w23
    b 2b
9:  ldp x0, x1, [sp, #16]
    LEAVE
; o_box(): the effects, then the stack in hand or the tooltip of the slot under the mouse
o_box:
    ENTER 16
    mov w0, #BO_OVER
    bl book
    bl eff_panels
    stp x0, x1, [sp]
    mov w0, #BO_TIP
    bl book
    bl box_over
    bl hover_slot
    mov w1, w0
    mov w0, #BO_GHOST
    bl book
    ldr x9, [sp]
    cbz x9, 9f
    mov x0, sp
    mov w1, #2
    ADR x9, _gui
    ldp w2, w3, [x9, #GU_MX]
    bl _gui_tooltip
9:  LEAVE
box_over:
    ENTER 32
    bl menu_now
    cbz x0, 9f
    mov x19, x0
    add x20, x19, #MN_CARRIED
    EMPTY x20
    b.eq 3f
    ADR x9, _gui
    ldp w21, w22, [x9, #GU_MX]
    sub w21, w21, #8
    sub w22, w22, #8
    mov x23, #0
    ldp x9, x10, [x20]
    stp x9, x10, [sp]
    ldp x9, x10, [x20, #16]
    stp x9, x10, [sp, #16]
    LDV w24, cl_drag
    cbz w24, 2f
    bl mask_n
    cmp w0, #2
    b.lo 2f
    mov x0, x19
    sub w1, w24, #1
    ADR x2, cl_mask
    ADR x3, cl_out
    bl _menu_drag_preview
    str w0, [sp, #SK_COUNT]
    cmp w0, #0
    b.gt 2f
    mov w9, #1                      ; all of it given out: a yellow 0
    str w9, [sp, #SK_COUNT]
    mov w0, #0
    bl yellow
    mov x23, x0
2:  mov x0, sp
    mov w1, w21
    mov w2, w22
    mov x3, x23
    bl draw_stack
    mov w25, #1                     ; showTooltipWithItemInHand: only what a bundle holds
    b 31f
3:  mov w25, #0
    bl wk_tips
    cbnz w0, 9f
31: bl hover_slot
    tbnz w0, #31, 9f
    mov w21, w0
    mov w1, w0
    mov x0, x19
    bl stack_at
    cbz x0, 9f
    EMPTY x0
    b.eq 5f
    mov x22, x0
    cbz w25, 32f
    bl bdl_shown
    cbz x0, 9f
32: bl _ui_top                      ; creative: its tabs too, but not where only one tab is shown
    mov w1, #0
    cmp w0, #SC_CREATIVE
    b.ne 4f
    mov w1, #1
    LDV w9, cr_tab
    ADR x10, cr_mn
    cmp x19, x10
    ccmp w9, #TAB_SEARCH, #4, eq
    b.eq 4f
    cmp w21, #45
    cset w1, hs
4:  mov w9, #0
    ADR x10, cr_mn
    cmp x19, x10
    b.ne 45f
    cmp w21, #45                    ; the picker's own slots
    cset w9, lo
45: STV w9, tl_creative
    mov x0, x22
    bl item_tip
    STV wzr, tl_creative
    b 9f
5:  cbnz w25, 9f
    mov x0, x19
    mov w1, w21
    bl crafter_tip
9:  LEAVE

; ---------------------------------------------------------------- the workstations
; What their screens show besides the slots, and the clicks on it. The rules (results, costs, offers) are
; somebody else's: they come in MN_DATA and through UI_WORK, and go out as UA_BUTTON, UA_NAME, UA_BEACON
; and UA_TRADE. game/blocks/stations.rs, stations/draw.rs, loom.rs, beacon.rs, cartography.rs,
; game/items/trading.rs, screen_layout.rs

.zerofill __DATA,__bss,te_anvil,TE_SIZE,4
.zerofill __DATA,__bss,tb_anvil,256,3
.zerofill __DATA,__bss,an_last,SK_SIZE,3    ; what lay in the anvil's first slot
.zerofill __DATA,__bss,wk_offs,4,2          ; f32 0..1 where the scroller of a list is
.zerofill __DATA,__bss,wk_hold,4,2          ; 1 = it is held
.zerofill __DATA,__bss,wk_row,4,2           ; first offer shown
.zerofill __DATA,__bss,wk_focus,4,2         ; row of the offer pressed last + 1
.zerofill __DATA,__bss,wk_seen,8,3          ; what the list was made for: item and length
.zerofill __DATA,__bss,wk_prim,4,2          ; the beacon's choice: effect id + 1
.zerofill __DATA,__bss,wk_sec,4,2
.zerofill __DATA,__bss,wk_bd,12,3           ; MN_DATA it was last taken from
.zerofill __DATA,__bss,wk_eff,6*4,3         ; ids + 1 of the effects a beacon has
.zerofill __DATA,__bss,wk_pay,5*SK_SIZE,3   ; what pays for them
.zerofill __DATA,__bss,wk_tsk,8,3           ; tooltip of this frame: a stack,
.zerofill __DATA,__bss,wk_ttx,8,3           ; a text
.zerofill __DATA,__bss,wk_ttw,4,2           ; wrapped at this width,
.zerofill __DATA,__bss,wk_tl,4,2            ; or 1 = the lines in tl_ptr
.zerofill __DATA,__bss,wk_none,WV_SIZE,3
.zerofill __DATA,__bss,tr_wv,WV_SIZE,3
.zerofill __DATA,__bss,tr_of,MAXTRADE*OF_SIZE,3
.globl _ui_trades
.zerofill __DATA,__common,_ui_trades,16,3
; the enchanting table's book: EnchantBook
.zerofill __DATA,__bss,bk_rng,LR_SIZE,3
.zerofill __DATA,__bss,bk_last,SK_SIZE,3
.zerofill __DATA,__bss,bk_open,8,3          ; f32 now, before
.zerofill __DATA,__bss,bk_flip,8,3
.zerofill __DATA,__bss,bk_flipt,4,2
.zerofill __DATA,__bss,bk_flipa,4,2
; CY: the pictures an empty slot of the smithing table goes through. CyclingSlotBackground
.set CY_LIST, 0                     ; cstr[]
.set CY_N, 8                        ; u32
.set CY_TICK, 12
.set CY_AT, 16
.set CY_SIZE, 24
.zerofill __DATA,__bss,wk_cyc,3*CY_SIZE,3

; colors: 0xAABBGGRR of the ones in EnchantmentScreen and AnvilScreen
.set EN_INK, 0xff4a5e68
.set EN_DIM, 0xff252f34
.set EN_LIT, 0xff80ffff
.set EN_COST, 0xff20ff80
.set EN_POOR, 0xff107f40
.set AN_BAD, 0xff6060ff

; wk_in(): x19 MN*, w20 w21 the mouse from the panel's corner, w22 w23 that corner, x24 WV*. Leaf
wk_in:
    UI x19, UI_MENU
    ADR x9, _gui
    ldp w20, w21, [x9, #GU_MX]
    LDV w22, box_x
    LDV w23, box_y
    sub w20, w20, w22
    sub w21, w21, w23
    UI x24, UI_WORK
    ADR x9, wk_none
    cmp x24, #0
    csel x24, x9, x24, eq
    cbz x19, 2f
    ldr w9, [x19, #MN_KIND]
    cmp w9, #MK_MERCHANT
    b.ne 2f
    ADR x9, _ui_trades              ; villager.s before UI_WORK, which the other stations share
    ldp x9, x10, [x9]
    cbnz x9, trades
2:  ret
; trades(x9 TS*, x10 its price function) -> x24 WV*: villager.s' offers as this screen reads them. The stacks
; are borrowed. Keeps x19-x23
trades:
    stp x29, x30, [sp, #-80]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x25, [sp, #48]
    str x26, [sp, #64]
    ADR x24, tr_wv
    ADR x22, tr_of
    mov x20, x10
    ldr x21, [x9, #TS_OFFERS]
    ldr w23, [x9, #TS_N]
    cmp x21, #0
    csel w23, wzr, w23, eq
    mov w10, #MAXTRADE
    cmp w23, w10
    csel w23, w10, w23, hi
    ldr w10, [x9, #TS_HINT]
    stp w23, w10, [x24, #WV_COUNT]
    str x22, [x24, #WV_LIST]
    ldp w10, w11, [x9, #TS_LEVEL]
    stp w10, w11, [x24, #WV_LEVEL]
    ldr w10, [x9, #TS_FUTURE]
    str w10, [x24, #WV_FUTURE]
    ldr w10, [x9, #TS_FLAGS]
    and w11, w10, #1
    lsl w11, w11, #4                ; WVF_VILLAGER
    ubfx w10, w10, #2, #1
    orr w11, w11, w10, lsl #5       ; WVF_RESTOCK
    str w11, [x24, #WV_FLAGS]
1:  cbz w23, 2f
    ldp q0, q1, [x21]
    stp q0, q1, [x22, #OF_COST]
    ldp q0, q1, [x21, #32]
    stp q0, q1, [x22, #OF_COSTB]
    ldp q0, q1, [x21, #64]
    stp q0, q1, [x22, #OF_RESULT]
    ldr w9, [x21, #SK_COUNT]
    str w9, [x22, #OF_BASE]
    ldp w9, w10, [x21, #VO_USES]
    cmp w9, w10
    cset w9, ge
    str w9, [x22, #OF_FLAGS]
    mov x0, x21
    blr x20
    str w0, [x22, #OF_COST+SK_COUNT]
    add x21, x21, #VO_SIZE
    add x22, x22, #OF_SIZE
    sub w23, w23, #1
    b 1b
2:  ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x23, x25, [sp, #48]
    ldr x26, [sp, #64]
    ldp x29, x30, [sp], #80
    ret
; IN x, y, w, h: flags lo when the mouse is in there. Clobbers w9-w11
.macro IN x, y, w, h
    sub w9, w20, \x
    sub w10, w21, \y
    mov w11, #\h
    cmp w9, #\w
    ccmp w10, w11, #2, lo
.endm
; PUT "sprite", x, y: at its own size. PUTS with a size, for those that stretch
.macro PUT name, x, y
    mov w1, \x
    mov w2, \y
    CSTR x0, "gui/sprites/container/\name"
    bl put
.endm
.macro PUTS name, x, y, w, h
    mov w1, \x
    mov w2, \y
    mov w3, #\w
    mov w4, #\h
    CSTR x0, "gui/sprites/\name"
    bl puts
.endm
; PART: \w x \h pixels of it from \u, \v
.macro PART name, x, y, w, h, u, v
    mov w1, \x
    mov w2, \y
    mov w3, \w
    mov w4, \h
    mov w5, \u
    mov w6, \v
    CSTR x0, "gui/sprites/container/\name"
    bl piece
.endm
put:
    stp x29, x30, [sp, #-32]!
    add w1, w1, w22
    add w2, w2, w23
    stp w1, w2, [sp, #16]
    bl _gui_tex
    ldp w1, w2, [sp, #16]
    bl _gui_icon
    ldp x29, x30, [sp], #32
    ret
puts:
    stp x29, x30, [sp, #-32]!
    add w1, w1, w22
    add w2, w2, w23
    stp w1, w2, [sp, #16]
    stp w3, w4, [sp, #24]
    bl _gui_tex
    ldp w1, w2, [sp, #16]
    ldp w3, w4, [sp, #24]
    mov w5, #-1
    bl _gui_sprite
    ldp x29, x30, [sp], #32
    ret
piece:
    stp x29, x30, [sp, #-48]!
    add w1, w1, w22
    add w2, w2, w23
    stp w1, w2, [sp, #16]
    stp w3, w4, [sp, #24]
    stp w5, w6, [sp, #32]
    bl _gui_tex
    ldp w1, w2, [sp, #16]
    ldp w3, w4, [sp, #24]
    ldp w5, w6, [sp, #32]
    mov w7, #-1
    bl _gui_blit
    ldp x29, x30, [sp], #48
    ret
; words(x0 cstr, w1 x, w2 y, w3 color, w4 flags): text on the panel
words:
    add w1, w1, w22
    add w2, w2, w23
    b _text_draw
; sk_in(w0 slot) -> x0 SK* of the menu x19. Flags eq when it is empty. Clobbers w9, w10
sk_in:
    add x9, x19, w0, uxtw #4
    ldr x0, [x9, #MN_SLOTS+MS_STACK]
    cbz x0, 1f
    EMPTY x0
    ret
1:  cmp x0, x0
    ret
.macro SLOT n
    mov w0, #\n
    bl sk_in
.endm
; put_slot(w0 slot, x1 cstr sprite): the picture of an empty slot, where the slot is
put_slot:
    stp x29, x30, [sp, #-32]!
    stp x0, x1, [sp, #16]
    bl sk_in
    b.ne 1f
    ldp x9, x0, [sp, #16]
    add x9, x19, w9, uxtw #4
    ldrsh w1, [x9, #MN_SLOTS+MS_X]
    ldrsh w2, [x9, #MN_SLOTS+MS_Y]
    bl put
1:  ldp x29, x30, [sp], #32
    ret
.macro HINTED n, name
    mov w0, #\n
    CSTR x1, "gui/sprites/container/slot/\name"
    bl put_slot
.endm
; sk_name(const SK*) -> cstr: the item's name without its namespace, "" when there is none
sk_name:
    stp x29, x30, [sp, #-16]!
    EMPTY x0
    b.eq 1f
    ldr w0, [x0, #SK_ITEM]
    bl _item_rec
    cbz x0, 1f
    ldr w0, [x0, #IT_NAME]
    bl strs
    mov w1, #':'
    mov x9, x0
2:  ldrb w10, [x9], #1
    cbz w10, 3f
    cmp w10, #':'
    b.ne 2b
    mov x0, x9
3:  ldp x29, x30, [sp], #16
    ret
1:  CSTR x0, ""
    b 3b
; sk_changed(SK* now or 0, SK* before) -> w0 1 when they differ. "before" is now's copy after it
sk_changed:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, #0
    cbz x19, 1f
    EMPTY x19
    cset w21, ne
1:  EMPTY x20
    cset w22, ne
    orr w9, w21, w22
    cbz w9, 8f
    cmp w21, w22
    b.ne 2f
    ldr w9, [x19, #SK_COUNT]
    ldr w10, [x20, #SK_COUNT]
    cmp w9, w10
    b.ne 2f
    mov x0, x19
    mov x1, x20
    bl _item_same
    cbnz w0, 8f
2:  mov x0, x20
    cbz w21, 3f
    mov x1, x19
    bl _item_copy
    b 4f
3:  bl _item_clear
4:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; rich() -> w0 1 for a creative player
rich:
    UI w0, UI_FLAGS
    ubfx w0, w0, #1, #1
    ret
; levels() -> w0 the player's experience level
levels:
    UI x9, UI_VIT
    mov w0, #0
    cbz x9, 1f
    ldr w0, [x9, #VT_XPLEVEL]
1:  ret
; rows_off(w0 things, w1 rows of four that show) -> w0 rows that do not, 0 at least. Leaf
rows_off:
    add w0, w0, #3
    lsr w0, w0, #2
    subs w0, w0, w1
    csel w0, wzr, w0, lt
    ret
; row_at(w0 rows_off) -> w0 the first row: (int)(offs * rows + 0.5). Leaf
row_at:
    LDV s0, wk_offs
    scvtf s1, w0
    fmov s2, #0.5
    fmadd s0, s0, s1, s2
    fcvtzs w0, s0
    ret
; same_list(w0 item, w1 length): a new list starts at its top. Leaf
same_list:
    orr x9, x1, x0, lsl #32
    LDV x10, wk_seen
    cmp x9, x10
    b.eq 1f
    STV x9, wk_seen
    STV wzr, wk_offs
    STV wzr, wk_row
1:  ret

; wk_open(): a container opens
wk_open:
    ENTER
    STV wzr, wk_offs
    STV wzr, wk_hold
    STV wzr, wk_row
    STV wzr, wk_focus
    STV xzr, wk_seen
    STV wzr, wk_prim
    STV wzr, wk_sec
    ADR x9, wk_bd
    stp wzr, wzr, [x9]
    str wzr, [x9, #8]
    STV xzr, bk_open
    STV xzr, bk_flip
    STV wzr, bk_flipt
    STV wzr, bk_flipa
    ADR x9, wk_cyc
    movi v0.2d, #0
    stp q0, q0, [x9]
    stp q0, q0, [x9, #32]
    str xzr, [x9, #64]
    ADR x0, bk_last
    bl _item_clear
    ADR x0, an_last
    bl _item_clear
    ADR x9, _gui
    ldr x1, [x9, #GU_NOW]
    ADR x0, bk_rng
    bl _lr_seed
    ADR x0, te_anvil
    ADR x1, tb_anvil
    mov w2, #50                     ; AnvilMenu.MAX_NAME_LENGTH
    mov w3, #0
    mov w4, #0
    mov w5, #103
    mov w6, #12
    mov w7, #4
    bl _textedit_init
    LEAVE

; wk_tick(): once per game tick
wk_tick:
    ENTER
    bl _ui_top
    cmp w0, #SC_CONTAINER
    b.ne 9f
    UI x19, UI_MENU
    cbz x19, 9f
    ldr w9, [x19, #MN_KIND]
    cmp w9, #MK_ENCHANT
    b.eq 1f
    cmp w9, #MK_SMITHING
    b.eq 5f
9:  LEAVE
1:  SLOT 0                          ; EnchantmentScreen.tickBook
    ADR x1, bk_last
    bl sk_changed
    ADR x20, bk_flip
    ldr s8, [x20]
    LDV s9, bk_flipt
    fmov s10, #1.0
    cbz w0, 3f
2:  ADR x0, bk_rng
    mov w1, #4
    bl _lr_bound
    mov w21, w0
    ADR x0, bk_rng
    mov w1, #4
    bl _lr_bound
    sub w9, w21, w0
    scvtf s0, w9
    fadd s9, s9, s0
    fsub s0, s8, s9
    fabs s0, s0
    fcmp s0, s10
    b.ls 2b
    STV s9, bk_flipt
3:  ADR x9, bk_open
    ldr s0, [x9]
    str s0, [x9, #4]
    str s8, [x20, #4]
    ldp w10, w11, [x19, #MN_DATA]
    ldr w12, [x19, #MN_DATA+8]
    orr w10, w10, w11
    orr w10, w10, w12
    FT s1, w11, 0x3e4ccccd          ; 0.2
    fneg s2, s1
    cmp w10, #0
    fcsel s3, s1, s2, ne
    fadd s0, s0, s3
    movi d4, #0
    fmax s0, s0, s4
    fmin s0, s0, s10
    str s0, [x9]
    fsub s0, s9, s8
    FT s3, w11, 0x3ecccccd          ; 0.4
    fmul s0, s0, s3
    fmin s0, s0, s1
    fmax s0, s0, s2
    LDV s3, bk_flipa
    fsub s0, s0, s3
    FT s1, w11, 0x3f666666          ; 0.9
    fmadd s3, s0, s1, s3
    STV s3, bk_flipa
    fadd s8, s8, s3
    str s8, [x20]
    LEAVE
5:  bl template                     ; SmithingScreen.containerTick
    mov w20, w0
    ADR x0, wk_cyc
    ADR x1, cy_templates
    mov w2, #2
    bl cycle
    ADR x9, cy_lists
    add x21, x9, x20, lsl #5
    ADR x0, wk_cyc
    add x0, x0, #CY_SIZE
    ldp x1, x2, [x21]
    bl cycle
    ADR x0, wk_cyc
    add x0, x0, #2*CY_SIZE
    ldp x1, x2, [x21, #16]
    bl cycle
    LEAVE
; cycle(CY*, x1 cstr[], w2 how many). Leaf
cycle:
    ldr x9, [x0, #CY_LIST]
    cmp x9, x1
    b.eq 1f
    str x1, [x0, #CY_LIST]
    str w2, [x0, #CY_N]
    str wzr, [x0, #CY_AT]
1:  cbz w2, 2f
    ldp w9, w10, [x0, #CY_TICK]
    add w9, w9, #1
    mov w11, #30
    udiv w12, w9, w11
    msub w12, w12, w11, w9
    cbnz w12, 3f
    add w10, w10, #1
    cmp w10, w2
    csel w10, wzr, w10, hs
3:  stp w9, w10, [x0, #CY_TICK]
2:  ret
; template() -> w0 what lies in the smithing table's first slot: 0 no template, 1 netherite, 2 a trim
template:
    ENTER
    SLOT 0
    b.eq 8f
    bl sk_name
    mov x19, x0
    CSTR x1, "netherite_upgrade_smithing_template"
    bl _strcmp
    mov w9, w0
    mov w0, #1
    cbz w9, 9f
    mov x0, x19
    CSTR x1, "_armor_trim_smithing_template"
    bl _strstr
    cmp x0, #0
    mov w9, #2
    csel w0, w9, wzr, ne
    b 9f
8:  mov w0, #0
9:  LEAVE
.macro ICONS label, list:vararg
    .section __DATA,__const
    .p2align 3
\label:
    .irp v, \list
    PSTRC "gui/sprites/container/slot/\v"
    .endr
.endm
ICONS cy_templates, smithing_template_armor_trim, smithing_template_netherite_upgrade
ICONS cy_nbase, helmet, sword, chestplate, pickaxe, leggings, axe, boots, hoe, shovel, nautilus_armor, spear
ICONS cy_nadd, ingot
ICONS cy_tbase, helmet, chestplate, leggings, boots
ICONS cy_tadd, ingot, redstone_dust, lapis_lazuli, quartz, diamond, emerald, amethyst_shard
cy_lists:
    .quad 0, 0, 0, 0
    .quad cy_nbase, 11, cy_nadd, 1
    .quad cy_tbase, 4, cy_tadd, 7
wk_draws:
    .quad d_stone, d_anvil, d_enchant, d_brewing, d_grind, d_smith, d_loom, d_map, d_beacon, d_trade
.text

; wk_draw(w0 kind): on the panel, under the slots
wk_draw:
    ENTER
    mov w25, w0
    STV xzr, wk_tsk
    STV xzr, wk_ttx
    STV wzr, wk_tl
    sub w25, w25, #MK_STONECUTTER
    cmp w25, #MK_MERCHANT-MK_STONECUTTER
    b.hi 9f
    bl wk_in
    bl wk_follow
    ADR x9, wk_draws
    ldr x9, [x9, w25, uxtw #3]
    blr x9
9:  LEAVE
; wk_follow(): a held scroller goes where the mouse is. Needs wk_in
wk_follow:
    LDV w9, wk_hold
    cbz w9, 9f
    ldr w9, [x19, #MN_KIND]
    ldr w10, [x24, #WV_COUNT]
    FT s1, w11, 0x41ac0000
    FT s2, w11, 0x421c0000          ; 39
    mov w12, #12
    cmp w9, #MK_STONECUTTER
    b.eq 1f
    FT s1, w11, 0x41a40000
    FT s2, w11, 0x42240000          ; 41
    mov w12, #16
    cmp w9, #MK_LOOM
    b.eq 1f
    FT s1, w11, 0x41fc0000          ; 31.5
    FT s2, w11, 0x42e00000          ; 112
    mov w12, #7
    cmp w9, #MK_MERCHANT
    b.ne 9f
1:  subs w10, w10, w12
    b.ls 9f
    scvtf s0, w21
    fsub s0, s0, s1
    fdiv s0, s0, s2
    movi d1, #0
    fmax s0, s0, s1
    fmov s1, #1.0
    fmin s0, s0, s1
    STV s0, wk_offs
    cmp w9, #MK_MERCHANT
    b.ne 9f
    scvtf s1, w10
    fmov s2, #0.5
    fmadd s0, s0, s1, s2
    fcvtzs w9, s0
    STV w9, wk_row
9:  ret
; wk_wheel(s0 lines)
wk_wheel:
    ENTER
    fmov s8, s0
    UI x9, UI_MENU
    cbz x9, 9f
    bl wk_in
    ldr w9, [x19, #MN_KIND]
    ldr w0, [x24, #WV_COUNT]
    mov w1, #3
    cmp w9, #MK_STONECUTTER
    b.eq 1f
    mov w1, #4
    cmp w9, #MK_LOOM
    b.eq 1f
    cmp w9, #MK_MERCHANT
    b.ne 9f
    subs w10, w0, #7
    b.le 9f
    LDV w9, wk_row
    scvtf s0, w9
    fsub s0, s0, s8
    fcvtzs w9, s0
    cmp w9, #0
    csel w9, wzr, w9, lt
    cmp w9, w10
    csel w9, w10, w9, gt
    STV w9, wk_row
    b 9f
1:  bl rows_off
    cbz w0, 9f
    scvtf s1, w0
    fdiv s1, s8, s1
    LDV s0, wk_offs
    fsub s0, s0, s1
    movi d1, #0
    fmax s0, s0, s1
    fmov s1, #1.0
    fmin s0, s0, s1
    STV s0, wk_offs
9:  LEAVE

d_stone:
    ENTER
    SLOT 0
    ldr w25, [x24, #WV_COUNT]
    csel w25, wzr, w25, eq
    mov w0, #0
    cbz w25, 1f
    SLOT 0
    ldr w0, [x0, #SK_ITEM]
1:  mov w1, w25
    bl same_list
    mov w0, w25
    mov w1, #3
    bl rows_off
    mov w26, w0
    cbnz w26, 2f
    PUT "stonecutter/scroller_disabled", #119, #15
    b 3f
2:  LDV s0, wk_offs
    FT s1, w9, 0x42240000           ; 41
    fmul s0, s0, s1
    fcvtms w9, s0
    add w2, w9, #15
    PUT "stonecutter/scroller", #119, w2
3:  cbz w25, 9f
    mov w0, w26
    bl row_at
    lsl w26, w0, #2                 ; the first one
    mov w27, #0
4:  add w28, w26, w27
    cmp w28, w25
    b.hs 9f
    and w9, w27, #3
    lsr w10, w27, #2
    mov w11, #18
    lsl w9, w9, #4
    mul w10, w10, w11
    add w9, w9, #52
    add w10, w10, #16
    str x9, [sp, #-32]!
    str x10, [sp, #8]
    mov w13, w9
    mov w14, w10
    IN w13, w14, 16, 18
    cset w12, lo
    str w12, [sp, #16]
    CSTR x0, "gui/sprites/container/stonecutter/recipe"
    CSTR x1, "gui/sprites/container/stonecutter/recipe_highlighted"
    CSTR x2, "gui/sprites/container/stonecutter/recipe_selected"
    csel x0, x1, x0, lo
    ldr w9, [x24, #WV_SEL]
    cmp w9, w28
    csel x0, x2, x0, eq
    mov w1, w13
    sub w2, w14, #1
    mov w3, #16
    mov w4, #18
    bl puts
    ldr x9, [x24, #WV_LIST]
    add x0, x9, x28, lsl #5
    ldr w9, [sp, #16]
    cbz w9, 5f
    STV x0, wk_tsk
5:  ldr w1, [sp]
    ldr w2, [sp, #8]
    add w1, w1, w22
    add w2, w2, w23
    bl _gui_item
    add sp, sp, #32
    add w27, w27, #1
    cmp w27, #12
    b.lo 4b
9:  LEAVE

d_anvil:
    ENTER
    SLOT 0
    cset w25, ne
    b.eq 1f
    PUTS "container/anvil/text_field", #59, #20, 110, 16
    b 2f
1:  PUTS "container/anvil/text_field_disabled", #59, #20, 110, 16
2:  SLOT 2
    cset w26, ne
    SLOT 1
    cset w9, ne
    orr w9, w9, w25
    cbz w9, 3f
    cbnz w26, 3f
    PUT "anvil/error", #99, #45
3:  ldr w27, [x19, #MN_DATA]        ; AnvilScreen.extractLabels
    cmp w27, #0
    b.le 9f
    bl rich
    mov w28, w0
    MOV32 w25, AN_BAD
    cbnz w28, 4f
    cmp w27, #40
    b.lt 4f
    TR x26, "container.repair.expensive"
    b 6f
4:  cbz w26, 9f
    bl levels
    cmp w0, w27
    MOV32 w9, EN_COST
    csel w25, w9, w25, ge
    cmp w28, #0
    csel w25, w9, w25, ne
    sxtw x0, w27
    bl num
    mov x1, x0
    str x1, [sp, #-16]!
    TR x9, "container.repair.cost"
    mov x0, x9
    ldr x1, [sp], #16
    bl fmt1
    mov x26, x0
6:  mov x0, x26
    bl _text_width
    mov w9, #166
    sub w27, w9, w0
    add w0, w27, w22
    sub w0, w0, #2
    add w1, w23, #67
    mov w9, #170
    sub w2, w9, w27
    mov w3, #12
    MOV32 w4, 0x4f000000
    bl _gui_fill
    mov x0, x26
    mov w1, w27
    mov w2, #69
    mov w3, w25
    mov w4, #TF_SHADOW
    bl words
9:  LEAVE

d_grind:
    ENTER
    SLOT 2
    b.ne 9f
    SLOT 0
    b.ne 1f
    SLOT 1
    b.eq 9f
1:  PUT "grindstone/error", #92, #31
9:  LEAVE

d_brewing:
    ENTER
    ldp w25, w26, [x19, #MN_DATA]   ; ticks left, fuel
    ldp w27, w28, [x19, #MN_DATA+8] ; of all, fuel of all
    cmp w28, #0
    b.le 1f
    mov w9, #18                     ; (18 fuel + all - 1) / all
    madd w9, w9, w26, w28
    sub w9, w9, #1
    sdiv w9, w9, w28
    mov w10, #18
    cmp w9, w10
    csel w9, w10, w9, gt
    cmp w9, #0
    b.le 1f
    PART "brewing_stand/fuel_length", #60, #44, w9, #4, #0, #0
1:  cmp w25, #0
    ccmp w27, #0, #4, gt
    b.le 5f
    scvtf s0, w25
    scvtf s1, w27
    fdiv s0, s0, s1
    fmov s1, #1.0
    fsub s0, s1, s0
    fmov s1, #28.0
    fmul s0, s0, s1
    fcvtzs w9, s0
    cmp w9, #0
    b.le 2f
    PART "brewing_stand/brew_progress", #97, #16, #9, w9, #0, #0
2:  lsr w9, w25, #1
    mov w10, #7
    udiv w11, w9, w10
    msub w9, w11, w10, w9
    adr x10, 3f
    ldrb w9, [x10, w9, uxtw]
    cbz w9, 5f
    mov w10, #29
    sub w10, w10, w9
    add w2, w10, #14
    PART "brewing_stand/bubbles", #63, w2, #12, w9, #0, w10
    b 5f
3:  .byte 29, 24, 20, 16, 11, 6, 0, 0
5:  HINTED 0, potion
    HINTED 1, potion
    HINTED 2, potion
    HINTED 4, brewing_fuel
    LEAVE

; ---- a map as a picture: cartography.rs preview, draw_map_decorations
.set MP_SLOTS, 6                        ; pictures of maps; one may not be written anew while a frame that shows it is drawn
.set MP_REV, SR_SIZE                    ; u32 MD_REV of what is there
.set MP_USED, SR_SIZE+4                 ; u32 mp_now when it was last shown
.set MP_MADE, SR_SIZE+8                 ; u32
.set MP_SIZE, SR_SIZE+16
.zerofill __DATA,__bss,mp_slots,MP_SLOTS*MP_SIZE,4
.zerofill __DATA,__bss,mp_now,4,2       ; pictures of the table so far: one a frame
; map_id(const SK*) -> w0 1 and w1 its number, or 0
map_id:
    ENTER 48
    CSTR x1, "minecraft:map_id"
    mov x2, sp
    bl _item_comp_get
    mov w1, #0
    cmp w0, #3
    cset w0, eq
    b.ne 9f
    mov x0, sp
    bl _nbtr_int
    mov w1, w0
    mov w0, #1
9:  LEAVE
; map_pic(const MD*) -> SR* or 0: its colours in the atlas
map_pic:
    ENTER
    mov x19, x0
    ldr w20, [x19, #MD_REV]
    LDV w21, mp_now
    ADR x9, mp_slots
    mov w10, #MP_SLOTS
    mov x22, #0                     ; the one shown longest ago
    mov w23, #3                     ; frames that may still be on their way
1:  ldr w11, [x9, #MP_MADE]
    cbz w11, 3f
    ldr w11, [x9, #MP_REV]
    cmp w11, w20
    b.eq 7f
    ldr w12, [x9, #MP_USED]
    sub w12, w21, w12
    cmp w12, w23
    csel x22, x9, x22, hi
    csel w23, w12, w23, hi
    add x9, x9, #MP_SIZE
    subs w10, w10, #1
    b.ne 1b
    cbz x22, 8f
    b 4f
3:  mov x22, x9
    mov w0, #128
    mov w1, #128
    mov x2, x9
    bl _gui_blank
    cbz x0, 8f                      ; the atlas is full
    mov w9, #1
    str w9, [x22, #MP_MADE]
    mov x0, x22
    bl _gui_keep
4:  mov x0, x22
    bl _gui_at
    cbz x0, 8f
    mov x24, x0
    mov w0, #128*128*4
    bl _malloc
    cbz x0, 8f
    mov x25, x0
    mov x1, x0
    mov x0, x19
    bl _maps_rgba
    mov x9, x25
    mov w10, #128
5:  mov x11, x24
    mov w12, #128/8
6:  ldp q0, q1, [x9], #32
    stp q0, q1, [x11], #32
    subs w12, w12, #1
    b.ne 6b
    add x24, x24, #2048*4           ; gui.s AT_SIZE
    subs w10, w10, #1
    b.ne 5b
    mov x0, x25
    bl _free
    mov x0, x22
    bl _gui_touch
    mov x9, x22
    str w20, [x9, #MP_REV]
7:  str w21, [x9, #MP_USED]
    mov x0, x9
    LEAVE
8:  mov x0, #0
    LEAVE
; map_at(w1 x, w2 y in the window, s8 pixels wide): the map in the first slot, with the marks an item frame shows as well
map_at:
    ENTER 48
    add w20, w22, w1
    add w21, w23, w2
    mov w0, #0
    bl sk_in
    b.eq 9f
    bl map_id
    cbz w0, 9f
    mov w0, w1
    bl _maps_get
    cbz x0, 9f
    mov x24, x0
    bl map_pic
    cbz x0, 9f
    mov x25, x0
    bl _gui_push
    scvtf s0, w20
    scvtf s1, w21
    bl _gui_move
    FT s0, w9, 0x3c000000           ; 1 / 128
    fmul s0, s8, s0
    fmov s1, s0
    bl _gui_stretch
    mov x0, x25
    movi d0, #0
    movi d1, #0
    FT s2, w9, 0x43000000
    fmov s3, s2
    bl 7f
    ldr w26, [x24, #MD_NDECO]
    ldr x27, [x24, #MD_DECO]
1:  subs w26, w26, #1
    b.lt 6f
    ldrb w0, [x27, #DC_TYPE]
    bl _maps_onframe
    cbz w0, 5f
    bl _gui_push
    ldrsb w9, [x27, #DC_X]
    ldrsb w10, [x27, #DC_Z]
    scvtf s0, w9, #1
    scvtf s1, w10, #1
    FT s2, w9, 0x42800000           ; 64
    fadd s0, s0, s2
    fadd s1, s1, s2
    bl _gui_move
    bl _gui_push                    ; decoration_pose_at
    ldrb w9, [x27, #DC_ROT]
    scvtf s0, w9
    FT s1, w9, 0x3ec90fdb           ; pi / 8
    fmul s0, s0, s1
    bl _gui_turn
    fmov s0, #4.0
    fmov s1, #4.0
    bl _gui_stretch
    fmov s0, #-0.125
    fmov s1, #0.125
    bl _gui_move
    fmov s0, #1.0                   ; its top is at y 1
    fmov s1, #-1.0
    bl _gui_stretch
    ldrb w0, [x27, #DC_TYPE]
    bl _maps_sprite
    cbz x0, 2f
    mov x1, x0
    CSTR x0, "map/decorations/"
    bl join
    bl _gui_texd
    fmov s0, #-1.0
    fmov s1, #-1.0
    fmov s2, #2.0
    fmov s3, #2.0
    bl 7f
2:  bl _gui_pop
    mov x0, x27
    mov x1, sp
    bl _maps_name
    cbz w0, 4f
    mov x0, sp
    bl _name_comp
    cbz x0, 4f
    mov x28, x0
    ldr x20, [x0, #CT_TEXT]
    cbz x20, 3f
    mov x0, x20
    mov w1, #0
    bl _text_width_f
    mov w21, w0
    cmp w0, #0
    b.le 3f
    scvtf s9, w0
    fmov s0, #25.0                  ; at most 25 pixels of the map, and no more than 6 / 9
    fdiv s0, s0, s9
    FT s1, w9, 0x3f2aaaab
    fmin s10, s0, s1
    movi d0, #0
    fmov s1, #4.0
    bl _gui_move
    fmov s0, s10
    fmov s1, s10
    bl _gui_stretch
    fmov s0, #-0.5
    fmul s0, s9, s0
    movi d1, #0
    bl _gui_move
    mov w0, #-1
    mov w1, #-1
    add w2, w21, #1
    mov w3, #10
    mov w4, #0x80000000
    bl _gui_fill
    mov x0, x20
    mov w1, #0
    mov w2, #0
    mov w3, #-1
    mov w4, #0
    bl _text_draw
3:  mov x0, x28
    bl _sb_comp_free
4:  bl _gui_pop
5:  add x27, x27, #DC_SIZE
    b 1b
6:  bl _gui_pop
9:  LEAVE
7:  ldrh w9, [x0, #SR_W]            ; (SR*, s0-s3) all of it
    ldrh w10, [x0, #SR_H]
    movi d4, #0
    movi d5, #0
    ucvtf s6, w9
    ucvtf s7, w10
    mov w1, #-1
    b _gui_region
d_map:
    ENTER
    LDV w9, mp_now
    add w9, w9, #1
    STV w9, mp_now
    SLOT 1
    mov x25, x0
    cbz x0, 1f
    bl sk_name
    mov x25, x0
1:  mov w26, #0                     ; 1 zoom out, 2 copy, 3 lock
    cbz x25, 2f
    mov x0, x25
    CSTR x1, "paper"
    bl _strcmp
    cbz w0, 11f
    mov x0, x25
    CSTR x1, "map"
    bl _strcmp
    cbz w0, 12f
    mov x0, x25
    CSTR x1, "glass_pane"
    bl _strcmp
    cbnz w0, 2f
    add w26, w26, #1
12: add w26, w26, #1
11: add w26, w26, #1
2:  ldr w27, [x24, #WV_FLAGS]
    mov w28, #0                     ; it cannot be done
    tbz w27, #1, 3f
    tst w27, #WVF_LOCKED
    ccmp w26, #0, #4, ne
    cset w28, ne                    ; locked, and paper or glass
    cmp w26, #2
    csel w28, wzr, w28, eq
    tbz w27, #3, 21f
    cmp w26, #1
    csinc w28, w28, wzr, ne
21: cbz w28, 3f
    PUT "cartography_table/error", #35, #31
3:  and w9, w27, #WVF_LOCKED
    orr w9, w9, w28
    cmp w26, #1
    ccmp w9, #0, #0, eq
    b.ne 4f
    PUT "cartography_table/scaled_map", #67, #13
    FT s8, w9, 0x41e76c8b           ; 128 * 0.226
    mov w1, #85
    mov w2, #31
    bl map_at
    LEAVE
4:  cmp w26, #2
    b.ne 5f
    PUT "cartography_table/duplicated_map", #83, #13
    FT s8, w9, 0x422e147b           ; 128 * 0.34
    mov w1, #86
    mov w2, #16
    bl map_at
    PUT "cartography_table/duplicated_map", #67, #29
    mov w1, #70
    mov w2, #32
    bl map_at
    LEAVE
5:  PUT "cartography_table/map", #67, #13
    FT s8, w9, 0x42666666           ; 128 * 0.45
    mov w1, #71
    mov w2, #17
    bl map_at
    cmp w26, #3
    b.ne 9f
    PUT "cartography_table/locked", #118, #60
9:  LEAVE

; en_can(w0 button) -> w0 1 when it can be pressed, w1 its cost, w2 lapis there. EnchantmentMenu.clickMenuButton
en_can:
    ENTER
    mov w25, w0
    add x9, x19, w25, uxtw #2
    ldr w26, [x9, #MN_DATA]
    SLOT 1
    mov w27, #0
    b.eq 1f
    ldr w27, [x0, #SK_COUNT]
1:  bl rich
    mov w28, w0
    bl levels
    cmp w0, w26
    cset w9, ge
    cmp w27, w25
    cset w10, gt
    and w9, w9, w10
    orr w0, w9, w28
    cmp w26, #0
    csel w0, w0, wzr, gt
    mov w1, w26
    mov w2, w27
    LEAVE
; clue(w0 button) -> x0 cstr or 0: its enchantment, color and all
clue:
    ENTER
    mov w25, w0
    add x9, x24, w0, uxtw #3
    ldr x0, [x9, #WV_CLUE]
    cbz x0, 9f
    bl _ench_find
    tbnz w0, #31, 8f
    add x9, x19, w25, uxtw #2
    ldr w1, [x9, #MN_DATA+7*4]
    bl ench_text
    b 9f
8:  mov x0, #0
9:  LEAVE

.set RUNES, 62                          ; words of EnchantmentNames. Up here: a .set used before its line is silently 0
d_enchant:
    ENTER LR_SIZE+48
    ; [sp] LR, then [sp,#LR_SIZE] button y, can, cost, lapis, cost text, its width
    UI s2, UI_PART
    ADR x9, bk_open
    ldp s1, s0, [x9]
    fsub s1, s1, s0
    fmadd s0, s1, s2, s0
    ADR x9, bk_flip
    ldp s3, s1, [x9]
    fsub s3, s3, s1
    fmadd s1, s3, s2, s1
    add w0, w22, #14
    add w1, w23, #14
    bl _gui_book
    HINTED 1, lapis_lazuli
    mov x0, sp
    ldrsw x1, [x19, #MN_DATA+12]
    bl _lr_seed
    mov w25, #0
1:  mov w9, #19
    mul w9, w25, w9
    add w9, w9, #14
    str w9, [sp, #LR_SIZE]
    mov w0, w25
    bl en_can
    stp w0, w1, [sp, #LR_SIZE+4]
    str w2, [sp, #LR_SIZE+12]
    mov w28, w0
    cmp w1, #0
    b.gt 2f
    ldr w9, [sp, #LR_SIZE]
    PUTS "container/enchanting_table/enchantment_slot_disabled", #60, w9, 108, 19
    b 8f
2:  sxtw x0, w1
    bl num
    str x0, [sp, #LR_SIZE+16]
    bl _text_width
    str w0, [sp, #LR_SIZE+24]
    bl room
    mov x27, x0
    mov x1, x0
    mov x0, sp
    bl _ui_rune_line
    mov x0, x27
    bl taken
    ldr w13, [sp, #LR_SIZE]
    IN #60, w13, 108, 19
    cset w26, lo
    cbnz w28, 5f
    PUTS "container/enchanting_table/enchantment_slot_disabled", #60, w13, 108, 19
    CSTR x0, "gui/sprites/container/enchanting_table/level_%d_disabled"
    MOV32 w26, EN_DIM
    MOV32 w28, EN_POOR
    b 6f
5:  CSTR x0, "gui/sprites/container/enchanting_table/enchantment_slot"
    CSTR x9, "gui/sprites/container/enchanting_table/enchantment_slot_highlighted"
    cmp w26, #0
    csel x0, x9, x0, ne
    MOV32 w9, EN_INK
    MOV32 w10, EN_LIT
    csel w26, w10, w9, ne
    mov w1, #60
    mov w2, w13
    mov w3, #108
    mov w4, #19
    bl puts
    CSTR x0, "gui/sprites/container/enchanting_table/level_%d"
    MOV32 w28, EN_COST
6:  str x0, [sp, #-32]!             ; the level's picture
    bl room
    str x0, [sp, #8]
    ldr x2, [sp]
    add w9, w25, #1
    sub sp, sp, #16
    str x9, [sp]
    mov x1, #100
    bl _snprintf
    add sp, sp, #16
    ldr x0, [sp, #8]
    bl taken
    bl _gui_texd
    add sp, sp, #32
    ldr w9, [sp, #LR_SIZE]
    add w1, w22, #61
    add w2, w23, w9
    add w2, w2, #1
    bl _gui_icon
    ldr w9, [sp, #LR_SIZE]
    ldr w10, [sp, #LR_SIZE+24]
    mov x0, x27
    add w1, w22, #80
    add w2, w23, w9
    add w2, w2, #2
    mov w3, #86
    sub w3, w3, w10
    mov w4, w26
    bl _gui_runes
    ldr w9, [sp, #LR_SIZE]
    ldr w10, [sp, #LR_SIZE+24]
    ldr x0, [sp, #LR_SIZE+16]
    mov w1, #166
    sub w1, w1, w10
    add w2, w9, #9
    mov w3, w28
    mov w4, #TF_SHADOW
    bl words
    ldr w13, [sp, #LR_SIZE]
    IN #60, w13, 108, 17
    b.hs 8f
    mov w0, w25
    bl clue
    cbz x0, 8f
    CSTR x1, "\302\247f"
    bl join
    mov x26, x0
    STV wzr, tl_n
    TR x9, "container.enchant.clue"
    mov x0, x9
    mov x1, x26
    bl fmt1
    bl line
    mov w9, #1
    STV w9, wk_tl
    bl rich
    cbnz w0, 8f
    CSTR x0, ""
    bl line
    ldr w26, [sp, #LR_SIZE+8]
    bl levels
    cmp w0, w26
    b.ge 7f
    sxtw x0, w26
    bl num
    mov x26, x0
    TR x9, "container.enchant.level.requirement"
    mov x0, x9
    mov x1, x26
    bl fmt1
    mov x1, x0
    CSTR x0, "\302\247c"
    bl line2
    b 8f
7:  add w0, w25, #1
    bl num
    mov x26, x0
    cbz w25, 71f
    TR x9, "container.enchant.lapis.many"
    mov x0, x9
    mov x1, x26
    bl fmt1
    mov x28, x0
    TR x9, "container.enchant.level.many"
    mov x0, x9
    mov x1, x26
    bl fmt1
    mov x26, x0
    b 72f
71: TR x28, "container.enchant.lapis.one"
    TR x26, "container.enchant.level.one"
72: CSTR x0, "\302\2477"
    CSTR x9, "\302\247c"
    ldr w10, [sp, #LR_SIZE+12]
    cmp w10, w25
    csel x0, x0, x9, gt
    mov x1, x28
    bl line2
    CSTR x0, "\302\2477"
    mov x1, x26
    bl line2
8:  add w25, w25, #1
    cmp w25, #3
    b.lo 1b
    LEAVE
; What the enchanting table's runes spell. The game's list (EnchantmentNames; stations.rs WORDS) is read from the player's own
; jar while the game runs. Without it these, which are ours: as many, so the seed picks as many words. 8 bytes each
.p2align 3
runes:
.set RN_OWN, 0
.irp w, amber,anvil,apple,arrow,ashes,aspen,birch,blade,bloom,brass,brook,candle,cedar,chalk,cinder,clover,cobalt,comet,copper,coral,crown,dawn,delta,dune,echo,ember,fable,feather,fern,flint,frost,garnet,glade,glass,harbor,hazel,hollow,iris,ivory,jade,kelp,lantern,lichen,linen,maple,marble,meadow,mist,moss,oak,onyx,opal,orbit,pearl,quill,raven,ripple,saffron,silver,thistle,velvet,willow
1:  .ascii "\w"
    .space 8 - (. - 1b)
.set RN_OWN, RN_OWN+1
.endr
.if RN_OWN != RUNES
    .error "as many words as EnchantmentNames has"
.endif
.zerofill __DATA,__bss,rn_words,RUNES*16,3  ; what they spell now, each with zeros behind it
.zerofill __DATA,__bss,rn_new,RUNES*16,3
.zerofill __DATA,__bss,rn_read,4,2          ; 1 = the jar has been asked
.p2align 2
; _ui_rune_line(LR*, char out[200]): what one row of the enchanting table says, 3 or 4 words (EnchantmentNames.getRandomName)
FN _ui_rune_line
    ENTER
    mov x19, x0
    mov x20, x1
    strb wzr, [x20]
    mov w1, #2
    bl _lr_bound
    add w21, w0, #3
1:  mov x0, x19
    mov w1, #RUNES
    bl _lr_bound
    bl _ui_rune
    mov x1, x0
    mov x0, x20
    mov x2, #200
    bl _strlcat
    subs w21, w21, #1
    b.eq 9f
    mov x0, x20
    CSTR x1, " "
    mov x2, #200
    bl _strlcat
    b 1b
9:  LEAVE

; _ui_rune(w0 0 to 61) -> cstr, a word of the enchanting table
FN _ui_rune
    ENTER 16
    mov w19, w0
    LDV w9, rn_read
    cbnz w9, 9f
    ADR x10, rn_words
    adr x11, runes
    mov w12, #RUNES
1:  ldr x9, [x11], #8
    stp x9, xzr, [x10], #16
    subs w12, w12, #1
    b.ne 1b
    CSTR x0, "net/minecraft/client/gui/screens/inventory/EnchantmentNames.class"
    mov x1, sp
    bl _assets_read_jar
    cbz x0, 9f                      ; no jar yet: asked again
    mov x20, x0
    mov w9, #1
    STV w9, rn_read
    ldr x1, [sp]
    bl _ui_rune_read
    cbz w0, 2f
    ADR x0, rn_words
    ADR x1, rn_new
    mov x2, #RUNES*16
    bl _memcpy
2:  mov x0, x20
    bl _free
9:  ADR x0, rn_words
    add x0, x0, w19, uxtw #4
    LEAVE

; _ui_rune_read(const u8 *class, u64 bytes) -> w0 1 when all words are in rn_new. A class file of the player's jar; nothing in it
; is trusted. The words are found where the constructor puts them into their array: dup, index, ldc, aastore, from 0 on
; (Java Virtual Machine Specification, chapters 4.4 and 6.5)
FN _ui_rune_read
    ENTER
    mov x19, x0
    add x20, x0, x1
    mov w21, #0
    cmp x1, #24
    b.lo 8f
    add x22, x0, #10
1:  sub x9, x20, x22
    cmp x9, #7
    b.lt 8f
    ldrb w9, [x22]
    cmp w9, #0x59                   ; dup
    b.ne 7f
    ldrb w9, [x22, #1]
    add x23, x22, #2
    cmp w9, #0x10                   ; bipush
    b.ne 2f
    ldrb w10, [x23], #1
    b 3f
2:  subs w10, w9, #3                ; iconst_0 to iconst_5
    b.lo 7f
    cmp w10, #5
    b.hi 7f
3:  cmp w10, w21
    b.ne 7f
    ldrb w9, [x23]
    ldrb w2, [x23, #1]
    add x24, x23, #2
    cmp w9, #0x12                   ; ldc
    b.eq 4f
    cmp w9, #0x13                   ; ldc_w
    b.ne 7f
    ldrb w9, [x24], #1
    orr w2, w9, w2, lsl #8
4:  ldrb w9, [x24]
    cmp w9, #0x53                   ; aastore
    b.ne 7f
    mov x0, x19
    mov x1, x20
    bl class_const
    cbz x0, 7f
    ldrb w9, [x0]
    cmp w9, #8                      ; String
    b.ne 7f
    ldrh w2, [x0, #1]
    rev16 w2, w2
    mov x0, x19
    mov x1, x20
    bl class_const
    cbz x0, 7f
    ldrb w9, [x0]
    cmp w9, #1                      ; Utf8
    b.ne 7f
    ldrh w10, [x0, #1]
    rev16 w10, w10
    sub w9, w10, #1
    cmp w9, #14                     ; 1 to 15 letters
    b.hi 7f
    add x11, x0, #3
    add x12, x11, x10
    cmp x12, x20
    b.hi 7f
    ADR x13, rn_new
    add x13, x13, w21, uxtw #4
    stp xzr, xzr, [x13]
5:  ldrb w9, [x11], #1
    sub w14, w9, #'a'
    cmp w14, #25
    b.hi 7f
    strb w9, [x13], #1
    cmp x11, x12
    b.lo 5b
    add w21, w21, #1
    mov w0, #1
    cmp w21, #RUNES
    b.eq 9f
    add x22, x24, #1
    b 1b
7:  add x22, x22, #1
    b 1b
8:  mov w0, #0
9:  LEAVE

; class_const(x0 class, x1 its end, w2 index) -> x0 the constant, its tag first, or 0. At least 9 bytes of the file are behind x0.
; The class has 24 bytes or more. Leaf, x0, x9-x13
class_const:
    ldrh w10, [x0, #8]
    rev16 w10, w10
    add x9, x0, #10
    mov x0, #0
    cbz w2, 9f
    cmp w2, w10
    b.hs 9f
    mov w11, #1
1:  sub x12, x1, x9
    cmp x12, #9
    b.lt 9f
    cmp w11, w2
    b.hi 9f
    b.eq 8f
    ldrb w12, [x9]
    cmp w12, #20
    b.hi 9f
    cmp w12, #1
    b.ne 2f
    ldrh w12, [x9, #1]
    rev16 w12, w12
    add x9, x9, x12
    add x9, x9, #3
    add w11, w11, #1
    b 1b
2:  adr x13, const_size
    ldrb w12, [x13, w12, uxtw]
    cbz w12, 9f
    add x9, x9, x12
    cmp w12, #9                     ; long and double count as two
    cinc w11, w11, eq
    add w11, w11, #1
    b 1b
8:  mov x0, x9
9:  ret
const_size: .byte 0,0,0,5,5,9,9,3,3,5,5,5,5,0,0,4,3,5,5,3,3
.p2align 2

d_smith:
    ENTER 16
    SLOT 3
    csel x0, xzr, x0, eq
    add w1, w22, #121
    add w2, w23, #20
    add w3, w22, #161
    add w4, w23, #80
    bl _gui_stand
    mov w25, #0                     ; pictures in the empty slots
1:  mov w0, w25
    bl sk_in
    b.ne 5f
    ADR x26, wk_cyc
    mov w9, #CY_SIZE
    umaddl x26, w25, w9, x26
    ldp w27, w28, [x26, #CY_N]      ; how many, ticks
    cbz w27, 5f
    fmov s8, #1.0
    cmp w27, #1
    b.ls 4f
    cmp w28, #30
    b.lo 4f
    mov w9, #30
    udiv w10, w28, w9
    msub w10, w10, w9, w28
    scvtf s0, w10
    UI s1, UI_PART
    fadd s0, s0, s1
    fmov s1, #4.0
    fmin s0, s0, s1
    fdiv s8, s0, s1
    fmov s1, #1.0
    fcmp s8, s1
    b.pl 4f
    ldr w0, [x26, #CY_AT]           ; the one before fades
    add w0, w0, w27
    sub w0, w0, #1
    udiv w9, w0, w27
    msub w0, w9, w27, w0
    fsub s0, s1, s8
    bl 8f
4:  ldr w0, [x26, #CY_AT]
    fmov s0, s8
    bl 8f
5:  add w25, w25, #1
    cmp w25, #3
    b.lo 1b
    ldr w9, [x19, #MN_DATA]
    cbz w9, 6f
    PUT "smithing/error", #65, #46
    IN #65, #46, 28, 21
    b.hs 6f
    TR x9, "container.upgrade.error_tooltip"
    STV x9, wk_ttx
6:  mov w9, #115
    STV w9, wk_ttw
    bl hover_slot                   ; SmithingScreen.extractOnboardingTooltips
    cmp w0, #2
    b.hi 9f
    mov w25, w0
    bl sk_in
    b.ne 9f
    cbnz w25, 7f
    TR x9, "container.upgrade.missing_template_tooltip"
    STV x9, wk_ttx
    b 9f
7:  bl template
    cbz w0, 9f
    CSTR x1, "netherite_upgrade."
    CSTR x9, "armor_trim."
    cmp w0, #1
    csel x1, x1, x9, eq
    CSTR x0, "item.minecraft.smithing_template."
    bl join
    CSTR x1, "base_slot_description"
    CSTR x9, "additions_slot_description"
    cmp w25, #1
    csel x1, x1, x9, eq
    bl key2
    STV x0, wk_ttx
9:  LEAVE
8:  str x30, [sp]                   ; picture w0 of x26 in slot w25, alpha s0
    FT s1, w9, 0x437f0000
    fmul s0, s0, s1
    fcvtas w10, s0
    MOV32 w9, 0xffffff
    orr w9, w9, w10, lsl #24
    str w9, [sp, #8]
    ldr x9, [x26, #CY_LIST]
    ldr x0, [x9, w0, uxtw #3]
    bl _gui_tex
    add x9, x19, w25, uxtw #4
    ldrsh w1, [x9, #MN_SLOTS+MS_X]
    ldrsh w2, [x9, #MN_SLOTS+MS_Y]
    add w1, w1, w22
    add w2, w2, w23
    mov w3, #16
    mov w4, #16
    ldr w5, [sp, #8]
    bl _gui_picture
    ldr x30, [sp]
    ret

; loom_n() -> w0 patterns to choose from, 0 when the loom shows none. Leaf
loom_n:
    ldp w0, w9, [x24, #WV_COUNT]
    ldr w9, [x24, #WV_FLAGS]
    tst w9, #WVF_FULL
    csel w0, wzr, w0, ne
    ret
d_loom:
    ENTER 32
    HINTED 0, banner
    HINTED 1, dye
    HINTED 2, banner_pattern
    ldr w9, [x24, #WV_FLAGS]
    tbz w9, #0, 1f
    PUT "loom/error", #138, #52
    b 2f
1:  SLOT 3
    b.eq 2f
    add w1, w22, #141
    add w2, w23, #8
    bl _gui_banner
2:  bl loom_n
    mov w25, w0
    mov w0, #0
    mov w1, w25
    bl same_list
    mov w0, w25
    mov w1, #4
    bl rows_off
    mov w26, w0
    bl row_at
    mov w27, w0                     ; first row
    cbz w26, 3f
    mov w9, #41
    mul w9, w27, w9
    udiv w9, w9, w26
    add w2, w9, #13
    PUT "loom/scroller", #119, w2
    b 4f
3:  PUT "loom/scroller_disabled", #119, #13
4:  lsl w27, w27, #2
    mov w28, #0
5:  add w9, w27, w28
    cmp w9, w25
    b.hs 9f
    str w9, [sp]
    and w10, w28, #3
    lsr w11, w28, #2
    mov w12, #14
    mul w13, w10, w12
    mul w14, w11, w12
    add w13, w13, #60
    add w14, w14, #13
    stp w13, w14, [sp, #4]
    CSTR x0, "gui/sprites/container/loom/pattern"
    CSTR x1, "gui/sprites/container/loom/pattern_highlighted"
    CSTR x2, "gui/sprites/container/loom/pattern_selected"
    IN w13, w14, 14, 14
    cset w12, lo
    str w12, [sp, #12]
    csel x0, x1, x0, lo
    ldr w9, [sp]
    ldr w10, [x24, #WV_SEL]
    cmp w9, w10
    csel x0, x2, x0, eq
    mov w1, w13
    mov w2, w14
    bl put
    ldp w0, w1, [sp, #4]
    add w0, w0, w22
    add w1, w1, w23
    add w0, w0, #4
    add w1, w1, #2
    mov w2, #5
    mov w3, #10
    MOV32 w4, 0xff524f47            ; DyeColor.GRAY
    bl _gui_fill
    ldr x9, [x24, #WV_LIST]
    ldr w10, [sp]
    ldr x0, [x9, w10, uxtw #3]
    str x0, [sp, #16]
    bl after_colon
    mov x1, x0
    CSTR x0, "entity/banner/"
    bl join
    bl _gui_texd
    ldp w9, w10, [sp, #4]
    add w9, w9, w22
    add w10, w10, w23
    add w9, w9, #4
    add w10, w10, #2
    scvtf s0, w9
    scvtf s1, w10
    fmov s2, #5.0
    fmov s3, #10.0
    ldrh w9, [x0, #SR_W]            ; the front of the flag: 21 x 40 of 64, from 0, 1
    ucvtf s7, w9
    FT s16, w9, 0x3c800000
    fmul s5, s7, s16
    movi d4, #0
    fmov s16, #21.0
    fmul s6, s5, s16
    FT s16, w9, 0x42200000
    fmul s7, s5, s16
    mov w1, #-1
    bl _gui_region
    ldr w9, [sp, #12]
    cbz w9, 6f
    SLOT 1                          ; LoomScreen: the pattern in the dye's color
    bl sk_name
    mov x19, x0
    CSTR x1, "_dye"
    bl _strstr
    mov x26, x0
    ldr x1, [sp, #16]
    CSTR x0, "block."
    bl dotted_banner
    mov x1, x19
    bl join
    cbz x26, 61f
    sub x9, x26, x19                ; without "_dye" at its end
    str x0, [sp, #24]
    bl _strlen
    ldr x9, [sp, #24]
    add x10, x9, x0
    sturb wzr, [x10, #-4]
    mov x0, x9
61: bl _gui_trd
    STV wzr, tl_n
    bl line
    mov w9, #1
    STV w9, wk_tl
    UI x19, UI_MENU
6:  add w28, w28, #1
    cmp w28, #16
    b.lo 5b
9:  LEAVE
; dotted_banner(x1 cstr pattern id) -> "block.minecraft.banner.stripe_top."
dotted_banner:
    stp x29, x30, [sp, #-32]!
    str x1, [sp, #16]
    mov x0, x1                      ; its namespace comes first
    mov w1, #':'
    bl _strchr
    ldr x9, [sp, #16]
    mov x2, #9
    CSTR x1, "minecraft"
    cbz x0, 1f
    sub x2, x0, x9
    mov x1, x9
    add x9, x0, #1
1:  str x9, [sp, #16]
    stp x1, x2, [sp, #-16]!
    bl room
    ldp x1, x2, [sp], #16
    cmp x2, #200
    mov x9, #200
    csel x2, x9, x2, hi
    str x0, [sp, #24]
    strb wzr, [x0, x2]
    bl _memcpy
    ldr x0, [sp, #24]
    bl taken
    mov x1, x0
    CSTR x0, "block."
    bl join
    CSTR x1, ".banner."
    bl join
    ldr x1, [sp, #16]
    bl join
    CSTR x1, "."
    bl join
    ldp x29, x30, [sp], #32
    ret
; after_colon(cstr) -> what follows its namespace. Leaf
after_colon:
    mov x9, x0
1:  ldrb w10, [x9], #1
    cbz w10, 2f
    cmp w10, #':'
    b.ne 1b
    mov x0, x9
2:  ret

; ---- beacon
; BB: a button. BeaconScreen.init
.macro BB effect, tier, x, y
    PSTRC "minecraft:\effect"
    PSTRC "mob_effect/\effect"
    PSTRC "effect.minecraft.\effect"
    .short \x, \y, \tier, 0
.endm
.set BB_ID, 0
.set BB_ICON, 8
.set BB_KEY, 16
.set BB_X, 24                       ; u16
.set BB_Y, 26
.set BB_TIER, 28
.set BB_SIZE, 32
.section __DATA,__const
.p2align 3
powers:
    BB speed, 1, 53, 22
    BB haste, 1, 77, 22
    BB resistance, 2, 53, 47
    BB jump_boost, 2, 77, 47
    BB strength, 3, 65, 72
    BB regeneration, 4, 144, 47
payments:
    PSTRC "minecraft:netherite_ingot"
    PSTRC "minecraft:emerald"
    PSTRC "minecraft:diamond"
    PSTRC "minecraft:gold_ingot"
    PSTRC "minecraft:iron_ingot"
.text
pay_x:
    .byte 20, 41, 63, 86, 108, 0, 0, 0
; beacon_now(): the ids of effects and payments, and the server's choice when it is a new one. Needs wk_in
beacon_now:
    ENTER
    ADR x20, wk_eff
    ldr w9, [x20]
    cbnz w9, 3f
    mov w21, #0
1:  ADR x9, powers
    add x9, x9, x21, lsl #5
    ldr x1, [x9, #BB_ID]
    CSTR x0, "minecraft:mob_effect"
    bl _reg_find
    add w0, w0, #1
    str w0, [x20, w21, uxtw #2]
    add w21, w21, #1
    cmp w21, #6
    b.lo 1b
    mov w21, #0
2:  ADR x9, payments
    ldr x1, [x9, w21, uxtw #3]
    CSTR x0, "minecraft:item"
    bl _reg_find
    ADR x9, wk_pay
    add x9, x9, x21, lsl #5
    mov w10, #1
    cmp w0, #0
    csel w10, wzr, w10, lt
    stp w0, w10, [x9]
    add w21, w21, #1
    cmp w21, #5
    b.lo 2b
3:  ADR x9, wk_bd                   ; ContainerListener.dataChanged
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    ldp w13, w14, [x19, #MN_DATA]
    ldr w15, [x19, #MN_DATA+8]
    cmp w10, w13
    ccmp w11, w14, #0, eq
    ccmp w12, w15, #0, eq
    b.eq 9f
    stp w13, w14, [x9]
    str w15, [x9, #8]
    STV w14, wk_prim
    STV w15, wk_sec
9:  LEAVE
; bb_state(w0 button 0-5) -> w0 1 it can be pressed, w1 1 it is the chosen one. Needs beacon_now. Leaf
bb_state:
    ADR x9, powers
    add x9, x9, x0, lsl #5
    ldrh w10, [x9, #BB_TIER]
    ADR x9, wk_eff
    ldr w11, [x9, w0, uxtw #2]
    LDV w12, wk_prim
    LDV w13, wk_sec
    cmp w0, #5
    csel w12, w13, w12, eq
    cmp w11, #0
    ccmp w11, w12, #0, ne
    cset w1, eq
    ldr w9, [x19, #MN_DATA]
    cmp w9, w10
    cset w0, ge
    ret
; bb_two() -> x0 BB* of the first power, which the last button makes stronger, or 0. Leaf
bb_two:
    LDV w10, wk_prim
    mov x0, #0
    cbz w10, 9f
    mov w11, #0
    ADR x9, wk_eff
1:  ldr w12, [x9, w11, uxtw #2]
    cmp w12, w10
    b.eq 2f
    add w11, w11, #1
    cmp w11, #6
    b.lo 1b
9:  ret
2:  ADR x9, powers
    add x0, x9, x11, lsl #5
    ret
; can_pay() -> w0 1 when the check mark can be pressed
can_pay:
    stp x29, x30, [sp, #-16]!
    SLOT 0
    cset w0, ne
    LDV w9, wk_prim
    cmp w9, #0
    csel w0, w0, wzr, ne
    ldp x29, x30, [sp], #16
    ret
; bb_draw(w0 x, w1 y, w2 can, w3 chosen, x4 icon, x5 tooltip)
bb_draw:
    ENTER
    mov w25, w0
    mov w26, w1
    mov x27, x4
    IN w0, w1, 22, 22
    cset w28, lo
    cbz w28, 1f
    STV x5, wk_ttx
    mov w9, #1000
    STV w9, wk_ttw
1:  CSTR x0, "gui/sprites/container/beacon/button"
    CSTR x9, "gui/sprites/container/beacon/button_highlighted"
    CSTR x10, "gui/sprites/container/beacon/button_selected"
    CSTR x11, "gui/sprites/container/beacon/button_disabled"
    cmp w28, #0
    csel x0, x9, x0, ne
    cmp w3, #0
    csel x0, x10, x0, ne
    cmp w2, #0
    csel x0, x11, x0, eq
    mov w1, w25
    mov w2, w26
    bl put
    mov x0, x27
    bl _gui_texd
    add w1, w22, w25
    add w2, w23, w26
    add w1, w1, #2
    add w2, w2, #2
    mov w3, #18
    mov w4, #18
    mov w5, #-1
    bl _gui_sprite
    LEAVE
d_beacon:
    ENTER
    bl beacon_now
    TR x9, "block.minecraft.beacon.primary"
    mov x0, x9
    mov w1, #62
    bl 7f
    TR x9, "block.minecraft.beacon.secondary"
    mov x0, x9
    mov w1, #169
    bl 7f
    mov w25, #0
1:  ADR x0, wk_pay
    add x0, x0, x25, lsl #5
    EMPTY x0
    b.eq 2f
    adr x9, pay_x
    ldrb w1, [x9, w25, uxtw]
    add w1, w1, w22
    add w2, w23, #109
    bl _gui_item
2:  add w25, w25, #1
    cmp w25, #5
    b.lo 1b
    mov w25, #0
3:  ADR x9, powers
    add x26, x9, x25, lsl #5
    ldr x0, [x26, #BB_KEY]
    bl _gui_tr
    mov x27, x0
    mov w0, w25
    bl bb_state
    mov w2, w0
    mov w3, w1
    ldrh w0, [x26, #BB_X]
    ldrh w1, [x26, #BB_Y]
    ldr x4, [x26, #BB_ICON]
    mov x5, x27
    bl bb_draw
    add w25, w25, #1
    cmp w25, #6
    b.lo 3b
    bl bb_two
    cbz x0, 4f
    mov x26, x0
    ldr x0, [x26, #BB_KEY]
    bl _gui_tr
    CSTR x1, " II"
    bl join
    mov x5, x0
    LDV w9, wk_prim
    LDV w10, wk_sec
    cmp w9, w10
    cset w3, eq
    ldr w9, [x19, #MN_DATA]
    cmp w9, #4
    cset w2, ge
    mov w0, #168
    mov w1, #47
    ldr x4, [x26, #BB_ICON]
    bl bb_draw
4:  bl can_pay
    mov w25, w0
    TR x5, "gui.done"
    mov w2, w25
    mov w3, #0
    CSTR x4, "gui/sprites/container/beacon/confirm"
    mov w0, #164
    mov w1, #107
    bl bb_draw
    TR x5, "gui.cancel"
    mov w2, #1
    mov w3, #0
    CSTR x4, "gui/sprites/container/beacon/cancel"
    mov w0, #190
    mov w1, #107
    bl bb_draw
    LEAVE
7:  mov x28, x30                    ; a caption centred on w1
    mov w26, w1
    mov x27, x0
    bl _text_width
    sub w1, w26, w0, lsr #1
    mov x0, x27
    mov w2, #10
    MOV32 w3, 0xffe0e0e0
    mov w4, #0
    bl words
    ret x28

; ---- merchant
; offer(w0 row) -> x0 OF* in that row, or 0; w1 its number. Leaf
offer:
    LDV w9, wk_row
    add w1, w0, w9
    ldr w9, [x24, #WV_COUNT]
    ldr x0, [x24, #WV_LIST]
    cmp w1, w9
    csel x0, xzr, x0, hs
    cbz x0, 1f
    mov w9, #OF_SIZE
    umaddl x0, w1, w9, x0
1:  ret
d_trade:
    ENTER 16
    ldr w9, [x24, #WV_COUNT]        ; no more rows than there are
    subs w9, w9, #7
    csel w9, wzr, w9, lt
    LDV w10, wk_row
    cmp w10, w9
    csel w10, w9, w10, gt
    STV w10, wk_row
    ; MerchantScreen.extractLabels
    ADR x25, box_title
    ldrb w9, [x25]
    cbnz w9, 0f
    CSTR x25, "entity.minecraft.villager"
0:  mov x0, x25                     ; the name of a profession comes as its key; other text stays as it is
    bl _gui_trd
    mov x25, x0
1:  ldr w9, [x24, #WV_FLAGS]
    tbz w9, #4, 2f
    ldr w0, [x24, #WV_LEVEL]
    sub w9, w0, #1
    cmp w9, #4
    b.hi 2f
    bl num
    mov x1, x0
    CSTR x0, "merchant.level."
    bl key2
    mov x26, x0
    TR x9, "merchant.title"
    mov x0, x9
    mov x1, x25
    mov x2, x26
    bl fmt2
    mov x25, x0
2:  mov x0, x25
    bl _text_width
    mov w9, #187
    sub w1, w9, w0, lsr #1
    mov x0, x25
    mov w2, #6
    MOV32 w3, INK
    mov w4, #0
    bl words
    TR x25, "merchant.trades"
    mov x0, x25
    bl _text_width
    mov w9, #53
    sub w1, w9, w0, lsr #1
    mov x0, x25
    mov w2, #6
    MOV32 w3, INK
    mov w4, #0
    bl words
    ; the offer in the slots
    ldr w9, [x24, #WV_SEL]
    LDV w10, wk_row
    sub w0, w9, w10
    tbnz w9, #31, 3f
    bl offer
    cbz x0, 3f
    ldr w9, [x0, #OF_FLAGS]
    tbz w9, #0, 3f
    PUT "villager/out_of_stock", #182, #35
    ldr w9, [x24, #WV_FLAGS]
    tbz w9, #5, 3f
    IN #185, #34, 24, 23
    b.hs 3f
    TR x9, "merchant.deprecated"
    STV x9, wk_ttx
    mov w9, #1000
    STV w9, wk_ttw
3:  ldr w9, [x24, #WV_FLAGS]        ; experience, until the last level
    ldr w25, [x24, #WV_LEVEL]
    tbz w9, #4, 5f
    cmp w25, #5
    b.ge 5f
    PUT "villager/experience_bar_background", #136, #16
    sub w9, w25, #1
    cmp w9, #3
    b.hi 5f
    adr x10, 31f                    ; VillagerData.NEXT_LEVEL_XP_THRESHOLDS
    add x10, x10, w9, uxtw #1
    ldrh w26, [x10]
    ldrh w27, [x10, #2]
    ldr w9, [x24, #WV_XP]
    subs w9, w9, w26
    b.lt 5f
    sub w27, w27, w26
    FT s8, w10, 0x42cc0000          ; 102
    scvtf s0, w27
    fdiv s8, s8, s0
    scvtf s0, w9
    fmul s0, s0, s8
    fcvtms w26, s0
    mov w9, #102
    cmp w26, w9
    csel w26, w9, w26, gt
    cbz w26, 32f
    PART "villager/experience_bar_current", #136, #16, w26, #5, #0, #0
32: ldr w9, [x24, #WV_FUTURE]
    cmp w9, #0
    b.le 5f
    scvtf s0, w9
    fmul s0, s0, s8
    fcvtms w9, s0
    mov w10, #102
    sub w10, w10, w26
    cmp w9, w10
    csel w27, w10, w9, gt
    cbz w27, 5f
    add w1, w26, #136
    PART "villager/experience_bar_result", w1, #16, w27, #5, w26, #0
    b 5f
31: .short 0, 10, 70, 150, 250, 0
    ; extractScroller
5:  ldr w9, [x24, #WV_COUNT]
    sub w9, w9, #6                  ; steps
    cmp w9, #1
    b.gt 51f
    PUT "villager/scroller_disabled", #94, #18
    b 6f
51: mov w10, #139
    sub w11, w9, #1
    mul w12, w11, w10
    udiv w12, w12, w9
    mov w13, #112
    sub w12, w13, w12               ; 139 - (27 + (steps - 1) * 139 / steps)
    sdiv w12, w12, w9
    udiv w13, w10, w9
    add w12, w12, w13
    add w12, w12, #1
    LDV w14, wk_row
    mul w12, w12, w14
    mov w13, #113
    cmp w12, w13
    csel w12, w13, w12, gt
    cmp w14, w11
    csel w12, w13, w12, eq
    add w2, w12, #18
    PUT "villager/scroller", #94, w2
6:  mov w25, #0
61: mov w0, w25
    bl offer
    cbz x0, 9f
    mov x26, x0
    mov w9, #20
    mul w27, w25, w9
    add w27, w27, #18
    IN #5, w27, 88, 20
    cset w28, lo
    CSTR x0, "gui/sprites/widget/button"
    CSTR x1, "gui/sprites/widget/button_highlighted"
    LDV w9, wk_focus
    sub w9, w9, #1
    cmp w9, w25
    csel x0, x1, x0, eq
    cmp w28, #0
    csel x0, x1, x0, ne
    mov w1, #5
    mov w2, w27
    mov w3, #88
    mov w4, #20
    bl puts
    add w27, w27, #1
    ldr w9, [x26, #OF_BASE]
    ldr w10, [x26, #OF_COST+SK_COUNT]
    cmp w9, w10
    b.eq 62f
    mov x0, x26                     ; the old price struck out, then the new one
    add w1, w22, #10
    add w2, w23, w27
    bl _gui_item
    ldr w0, [x26, #OF_BASE]
    mov w1, #27
    bl 8f
    ldr w0, [x26, #OF_COST+SK_COUNT]
    mov w1, #41
    bl 8f
    add w2, w27, #12
    PUT "villager/discount_strikethrough", #17, w2
    b 63f
62: mov x0, x26
    mov w1, #10
    bl 7f
63: add x0, x26, #OF_COSTB
    mov w1, #40
    bl 7f
    ldr w9, [x26, #OF_FLAGS]
    tbz w9, #0, 64f
    add w2, w27, #3
    PUT "villager/trade_arrow_out_of_stock", #60, w2
    b 65f
64: add w2, w27, #3
64: PUT "villager/trade_arrow", #60, w2
65: add x0, x26, #OF_RESULT
    mov w1, #73
    bl 7f
    cbz w28, 67f
    sub w9, w20, #5                 ; which of its stacks the mouse is on
    mov x10, x26
    cmp w9, #20
    b.lt 66f
    add x10, x26, #OF_COSTB
    sub w11, w9, #31
    cmp w11, #19
    b.lo 66f
    add x10, x26, #OF_RESULT
    cmp w9, #65
    b.le 67f
66: mov x11, x10
    EMPTY x11
    b.eq 67f
    STV x11, wk_tsk
67: add w25, w25, #1
    cmp w25, #7
    b.lo 61b
9:  LEAVE
7:  add w1, w1, w22                 ; stack x0 at w1 in this row
    add w2, w23, w27
    mov x3, #0
    b draw_stack
8:  str x30, [sp]                   ; number w0 that ends at w1
    str w1, [sp, #8]
    uxtw x0, w0
    bl num
    str x0, [sp, #-16]!
    bl _text_width
    mov w9, w0
    ldr x0, [sp], #16
    ldr w1, [sp, #8]
    sub w1, w1, w9
    add w2, w27, #9
    mov w3, #-1
    mov w4, #TF_SHADOW
    bl words
    ldr x30, [sp]
    ret

; wk_tips() -> w0 1 when it has shown the workstation's own tooltip
wk_tips:
    BEGIN
    UI x9, UI_MENU
    cbz x9, 9f
    ldr w9, [x9, #MN_KIND]
    cmp w9, #MK_SHULKER
    b.ls 9f
    LDV x0, wk_tsk
    cbz x0, 1f
    cmp w9, #MK_MERCHANT            ; an offer's lines stay whole. draw_unsplit_stack_tooltip
    cset w1, eq
    STV w1, tl_whole
    mov w1, #0
    bl item_tip
    b 8f
1:  LDV w9, wk_tl
    cbz w9, 2f
    bl tip_show
    b 8f
2:  LDV x0, wk_ttx
    cbz x0, 9f
    LDV w1, wk_ttw
    bl tip_at
8:  mov w0, #1
    END
9:  mov w0, #0
    END

; wk_down(w0 button) -> w0 0 not a workstation's thing, BR_USED, or BR_FIELD: the text field's
wk_down:
    ENTER
    mov w25, w0
    STV wzr, wk_hold
    UI x9, UI_MENU
    cbz x9, 8f
    bl wk_in
    ldr w9, [x19, #MN_KIND]
    ldr w26, [x24, #WV_COUNT]
    cmp w9, #MK_STONECUTTER
    b.eq 10f                        ; takes any button
    cbnz w25, 8f
    cmp w9, #MK_ANVIL
    b.eq 20f
    cmp w9, #MK_ENCHANT
    b.eq 30f
    cmp w9, #MK_LOOM
    b.eq 40f
    cmp w9, #MK_BEACON
    b.eq 50f
    cmp w9, #MK_MERCHANT
    b.eq 60f
8:  mov w0, #0
    LEAVE
9:  mov w0, #BR_USED
    LEAVE
10: SLOT 0
    b.eq 12f
    cbz w26, 12f
    IN #52, #14, 64, 54
    b.hs 12f
    mov w11, #18
    udiv w10, w10, w11
    lsr w9, w9, #4
    add w27, w9, w10, lsl #2
    mov w0, w26
    mov w1, #3
    bl rows_off
    bl row_at
    add w27, w27, w0, lsl #2
    cmp w27, w26
    b.hs 12f
    mov w1, w27
    ACT UA_BUTTON
    cbnz w0, 9b
12: IN #119, #9, 12, 54
    b.hs 8b
13: mov w9, #1
    STV w9, wk_hold
    b 9b
20: SLOT 0
    b.eq 8b
    IN #62, #24, 103, 12
    b.hs 8b
    mov w0, #BR_FIELD
    LEAVE
30: IN #60, #14, 108, 57
    b.hs 8b
    mov w11, #19
    udiv w27, w10, w11
    mov w0, w27
    bl en_can
    cbz w0, 9b
    mov w1, w27
    ACT UA_BUTTON
    b 9b
40: bl loom_n
    mov w26, w0
    cbz w26, 8b
    IN #60, #13, 56, 56
    b.hs 42f
    mov w11, #14
    udiv w9, w9, w11
    udiv w10, w10, w11
    add w27, w9, w10, lsl #2
    mov w0, w26
    mov w1, #4
    bl rows_off
    bl row_at
    add w27, w27, w0, lsl #2
    cmp w27, w26
    b.hs 42f
    mov w1, w27
    ACT UA_BUTTON
    cbnz w0, 9b
42: IN #119, #9, 12, 56
    b.lo 13b
    b 8b
50: bl beacon_now
    mov w27, #0
51: ADR x9, powers
    add x28, x9, x27, lsl #5
    ldrh w12, [x28, #BB_X]
    ldrh w13, [x28, #BB_Y]
    IN w12, w13, 22, 22
    b.lo 52f
    add w27, w27, #1
    cmp w27, #6
    b.lo 51b
    IN #168, #47, 22, 22
    b.lo 54f
    IN #164, #107, 22, 22
    b.lo 55f
    IN #190, #107, 22, 22
    b.hs 8b
    ACT UA_CLICK
56: bl _ui_back
    b 9b
52: mov w0, w27                     ; BeaconPowerButton.onPress
    bl bb_state
    cbz w0, 9b
    cbnz w1, 9b
    ADR x9, wk_eff
    ldr w9, [x9, w27, uxtw #2]
    cmp w27, #5
    b.eq 53f
    STV w9, wk_prim
    LDV w10, wk_sec
    cmp w10, w9
    csel w9, w9, wzr, eq
53: STV w9, wk_sec
    ACT UA_CLICK
    b 9b
54: bl bb_two
    cbz x0, 9b
    ldr w9, [x19, #MN_DATA]
    cmp w9, #4
    b.lt 9b
    LDV w9, wk_prim
    LDV w10, wk_sec
    cmp w9, w10
    b.eq 9b
    b 53b
55: bl can_pay
    cbz w0, 9b
    ACT UA_CLICK
    LDV w1, wk_prim
    LDV w2, wk_sec
    ACT UA_BEACON
    b 56b
60: cmp w26, #7                     ; MerchantScreen.mouseClicked
    b.ls 61f
    IN #95, #19, 5, 140
    b.lo 13b
61: IN #5, #18, 88, 140
    b.hs 8b
    mov w11, #20
    udiv w0, w10, w11
    bl trade
    cbz w0, 8b
    b 9b
; trade(w0 row) -> w0 1 when there is an offer: chooses it. Needs wk_in
trade:
    ENTER
    mov w25, w0
    bl offer
    cbz x0, 9f
    mov w26, w1
    add w9, w25, #1
    STV w9, wk_focus
    ACT UA_CLICK
    mov w1, w26
    ACT UA_TRADE
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE
; wk_key(w0 virtual key) -> w0 1 when used: the repeat key takes the last trade again
wk_key:
    ENTER
    mov w1, w0
    UI x9, UI_MENU
    cbz x9, 9f
    ldr w9, [x9, #MN_KIND]
    cmp w9, #MK_MERCHANT
    b.ne 9f
    mov w0, #KB_REPEAT
    bl is_key
    cbz w0, 9f
    bl wk_in
    LDV w0, wk_focus
    cbz w0, 9f
    sub w0, w0, #1
    bl trade
    LEAVE
9:  mov w0, #0
    LEAVE

; b_anvil(): the name field, only with something to name. AnvilScreen.slotChanged
b_anvil:
    ENTER
    UI x19, UI_MENU
    cbz x19, 9f
    ldr w9, [x19, #MN_KIND]
    cmp w9, #MK_ANVIL
    b.ne 9f
    SLOT 0
    cset w20, ne
    mov x21, x0
    ADR x1, an_last
    bl sk_changed
    cbz w0, 2f
    CSTR x1, ""
    cbz w20, 1f
    mov x0, x21
    bl item_name
    mov x1, x0
1:  ADR x0, te_anvil
    bl _textedit_set
    cbz w20, 2f
    bl named_now
2:  LDV w9, ui_focus
    cbnz w20, 3f
    cmp w9, #ID_ANVIL
    b.ne 9f
    mov w9, #-1
    STV w9, ui_focus
    b 9f
3:  bl box_place
    LDV w22, box_x
    LDV w23, box_y
    ADR x2, te_anvil
    ADDW WK_FIELD, #ID_ANVIL, w22, 62, w23, 24, #103, #12
    mov w9, #ID_ANVIL
    STV w9, ui_focus
9:  LEAVE
; named_now(): tells what the field says, "" when that is the item's own name. AnvilScreen.onNameChanged
named_now:
    ENTER 48
    UI x19, UI_MENU
    cbz x19, 1f
    SLOT 0
    b.eq 1f
    mov x20, x0
    CSTR x1, "minecraft:custom_name"
    mov x2, sp
    bl _item_comp_get
    cbnz w0, 1f
    mov x0, x20
    bl item_name
    ADR x1, tb_anvil
    bl _strcmp
    cbnz w0, 1f
    CSTR x1, ""
    b 2f
1:  ADR x1, tb_anvil
2:  ACT UA_NAME
    LEAVE

; ---------------------------------------------------------------- the creative inventory
; CT: a tab. creative.rs
.macro CTAB id, key, icon, col, bottom, kind=0
    PSTRC "mcasm:creative/\id"
    PSTRC "itemGroup.\key"
    PSTRC "minecraft:\icon"
    .byte \col, \bottom, \kind, 0
    .long 0
.endm
.section __DATA,__const
.p2align 3
cr_tabs:
    CTAB building_blocks, buildingBlocks, bricks, 0, 0
    CTAB colored_blocks, coloredBlocks, cyan_wool, 1, 0
    CTAB natural_blocks, natural, grass_block, 2, 0
    CTAB functional_blocks, functional, oak_sign, 3, 0
    CTAB redstone_blocks, redstone, redstone, 4, 0
    CTAB hotbar, hotbar, bookshelf, 5, 0, 1
    CTAB search, search, compass, 6, 0, 2
    CTAB tools_and_utilities, tools, diamond_pickaxe, 0, 1
    CTAB combat, combat, netherite_sword, 1, 1
    CTAB food_and_drinks, foodAndDrink, golden_apple, 2, 1
    CTAB ingredients, ingredients, iron_ingot, 3, 1
    CTAB spawn_eggs, spawnEggs, creeper_spawn_egg, 4, 1
    CTAB op_blocks, op, command_block, 5, 1, 4
    CTAB inventory, inventory, chest, 6, 1, 3
.text
.set MAX_LIST, 4096
.zerofill __DATA,__bss,cr_mn,MN_SIZE,4
.zerofill __DATA,__bss,cr_tab,4,2
.zerofill __DATA,__bss,cr_scroll,4,2        ; f32 0..1
.zerofill __DATA,__bss,cr_hold,4,2          ; 1 = the scroll handle is held
.zerofill __DATA,__bss,cr_n,4,2
.zerofill __DATA,__bss,cr_list,MAX_LIST*SK_SIZE,4

; tab_rec(w0 tab) -> x0 CT*. Leaf
tab_rec:
    ADR x9, cr_tabs
    add x0, x9, x0, lsl #5         ; CT_SIZE
    ret
; tab_shown(w0 tab) -> w0 0 for the operator tab without the option or the right
tab_shown:
    cmp w0, #TAB_OP
    b.eq 1f
    mov w0, #1
    ret
1:  stp x29, x30, [sp, #-16]!
    UI w9, UI_FLAGS
    mov w0, #0
    tbz w9, #9, 2f
    ADR x0, ow_opitems
    bl ow_get
    cmp w0, #0
    cset w0, ne
2:  ldp x29, x30, [sp], #16
    ret
; tab_xy(w0 tab) -> w0 x, w1 y on screen. Leaf
tab_xy:
    ADR x9, cr_tabs
    add x9, x9, x0, lsl #5
    ldrb w10, [x9, #CT_COL]
    ldrb w11, [x9, #CT_BOTTOM]
    mov w12, #27
    mul w0, w10, w12
    mov w13, #7
    sub w13, w13, w10
    mov w14, #196
    msub w13, w13, w12, w14
    cmp w10, #5
    csel w0, w13, w0, hs
    cmp w11, #0
    mov w1, #132
    mov w12, #-28
    csel w1, w12, w1, eq
    LDV w12, box_x
    add w0, w0, w12
    LDV w12, box_y
    add w1, w1, w12
    ret
; tab_at(w0 inset, w1 w, w2 h) -> w0 tab under the mouse or -1
tab_at:
    ENTER
    mov w20, w0
    mov w21, w1
    mov w22, w2
    mov w19, #0
1:  mov w0, w19
    bl tab_shown
    cbz w0, 2f
    mov w0, w19
    bl tab_xy
    add w0, w0, w20
    add w1, w1, w20
    mov w2, w21
    mov w3, w22
    bl _gui_hover
    cbnz w0, 9f
2:  add w19, w19, #1
    cmp w19, #TAB_COUNT
    b.lo 1b
    mov w19, #-1
9:  mov w0, w19
    LEAVE

cr_open:
    ENTER
    ADR x19, cr_mn
    mov x0, x19
    mov w1, #MK_CREATIVE
    UI x2, UI_INV
    UI x20, UI_MENU
    mov x3, #0
    ldr x4, [x20, #MN_LEVEL]
    bl _menu_open
    mov w9, #1
    str w9, [x19, #MN_FLAGS]
    str w9, [x20, #MN_FLAGS]
    mov x0, x20
    bl _menu_creative_layout
    add x9, x20, #MN_SLOTS+90*MS_SIZE
    ldp x1, x2, [x9]                ; menu.s MP_DROPFN: thrown stacks go where the inventory's do
    mov x0, x19
    bl _menu_set_drop
    LDV w0, cr_tab
    bl tab_shown
    cbnz w0, 1f
    STV wzr, cr_tab
1:  ADR x0, te_search
    CSTR x1, ""
    bl _textedit_set
    ADR x9, te_search
    mov w10, #9
    str w10, [x9, #TE_H]
    STV wzr, cr_scroll
    bl cr_load
    LEAVE
cr_close:
    ENTER
    ADR x19, cr_mn
    UI x0, UI_MENU
    cbz x0, 1f
    LDV w9, cr_tab
    cmp w9, #TAB_INV
    b.eq 1f
    add x0, x0, #MN_CARRIED
    add x1, x19, #MN_CARRIED
    bl _item_move
1:  mov x0, x19
    mov x1, #0
    mov x2, #0
    bl _menu_close
    LEAVE
; tab_to(w0 tab)
tab_to:
    ENTER
    mov w19, w0
    LDV w20, cr_tab
    cmp w19, w20
    b.eq 9f
    ADR x0, cr_mn
    UI x1, UI_MENU
    add x0, x0, #MN_CARRIED
    add x1, x1, #MN_CARRIED
    cmp w20, #TAB_INV               ; what is in hand goes along
    b.eq 1f
    cmp w19, #TAB_INV
    b.ne 2f
    mov x9, x0
    mov x0, x1
    mov x1, x9
1:  bl _item_move
2:  STV w19, cr_tab
    STV wzr, cr_scroll
    ADR x0, te_search
    CSTR x1, ""
    bl _textedit_set
    bl cr_load
    mov w9, #1
    STV w9, ui_fresh
9:  LEAVE

; ---- the variants of an item. The tabs in the pack are ids only: the nth stack of an item in a tab is its nth variant, in the order of
; creative.rs, item_sync.rs and flowers.rs creative_stacks (the game's CreativeModeTabs); instruments as in the tag goat_horns.
; test/creative_ref.py holds them against the list of Horizon
.set CV_PAINTING, 0
.set CV_ROCKET, 1
.set CV_HORN, 2
.set CV_POTION, 3
.set CV_STEW, 4
.set CV_BOTTLE, 5
.set CV_BOOK, 6
.set CV_TEST, 7
.set CV_LIGHT, 8
.set CV_BANNER, 9
.set CV_N, 13
.set CV_PAINTS, 256
.macro CVAR item, kind
    PSTRC "minecraft:\item"
    .quad \kind
.endm
.section __DATA,__const
.p2align 3
cv_items:
    CVAR painting, CV_PAINTING
    CVAR firework_rocket, CV_ROCKET
    CVAR goat_horn, CV_HORN
    CVAR potion, CV_POTION
    CVAR splash_potion, CV_POTION
    CVAR lingering_potion, CV_POTION
    CVAR tipped_arrow, CV_POTION
    CVAR suspicious_stew, CV_STEW
    CVAR ominous_bottle, CV_BOTTLE
    CVAR enchanted_book, CV_BOOK
    CVAR test_block, CV_TEST
    CVAR light, CV_LIGHT
    CVAR white_banner, CV_BANNER
VALS cv_horns, "ponder", "sing", "seek", "feel", "admire", "call", "yearn", "dream"
.set CV_HORNS, 8
VALS cv_stews, "saturation", "blindness", "nausea", "night_vision", "fire_resistance", "weakness", "regeneration", "jump_boost", "poison", "wither"
.set CV_STEWS, 10
VALS cv_modes, "start", "log", "fail", "accept"
.section __TEXT,__const
cv_stewt: .short 7, 220, 140, 100, 60, 140, 140, 100, 220, 140
.zerofill __DATA,__bss,cv_ids,CV_N*4,2
.zerofill __DATA,__bss,cv_seen,CV_N*4,2      ; how many of each this pass has had
.zerofill __DATA,__bss,cv_paint,CV_PAINTS*4,2
.zerofill __DATA,__bss,cv_npaint,4,2
.zerofill __DATA,__bss,cv_op,4,2            ; 1 = the operators' tab
.zerofill __DATA,__bss,cv_book,8,2          ; the search: enchantment, level of the last book
.text
.p2align 2
; cv_begin(w0 1 the operators' items): before a pass over a tab
cv_begin:
    ENTER
    STV w0, cv_op
    ADR x1, cv_paint
    mov w2, #CV_PAINTS
    bl _hang_presets
    STV w0, cv_npaint
    STV xzr, cv_book
    ADR x19, cv_items
    ADR x20, cv_ids
    ADR x21, cv_seen
    mov w22, #CV_N
1:  ldr x0, [x19], #16
    bl _item_find
    str w0, [x20], #4
    str wzr, [x21], #4
    subs w22, w22, #1
    b.ne 1b
    LEAVE
; cv_make(SK*): a stack of the tab gets what makes it a variant
cv_make:
    ENTER 288
    mov x19, x0
    ldr w9, [x19, #SK_ITEM]
    ADR x10, cv_ids
    mov w20, #0
1:  ldr w11, [x10, w20, uxtw #2]
    cmp w11, w9
    b.eq 2f
    add w20, w20, #1
    cmp w20, #CV_N
    b.lo 1b
    LEAVE
2:  ADR x10, cv_seen
    ldr w21, [x10, w20, uxtw #2]    ; its number
    add w9, w21, #1
    str w9, [x10, w20, uxtw #2]
    ADR x10, cv_items
    add x10, x10, w20, uxtw #4
    ldr w9, [x10, #8]
    cmp w9, #CV_POTION
    b.eq 40f
    cmp w9, #CV_BOOK
    b.eq 70f
    cmp w9, #CV_STEW
    b.eq 50f
    cmp w9, #CV_PAINTING
    b.eq 10f
    cbz w21, 9f                     ; the first of the others is the plain one
    cmp w9, #CV_ROCKET
    b.eq 20f
    cmp w9, #CV_HORN
    b.eq 30f
    cmp w9, #CV_BOTTLE
    b.eq 60f
    cmp w9, #CV_TEST
    b.eq 80f
    cmp w9, #CV_LIGHT
    b.eq 90f
    ; ominous_banner, crates/horizon-client/src/mobs/raider.rs
    CSTR x1, "[banner_patterns=[{pattern:'minecraft:rhombus',color:'cyan'},{pattern:'minecraft:stripe_bottom',color:'light_gray'},{pattern:'minecraft:stripe_center',color:'gray'},{pattern:'minecraft:border',color:'light_gray'},{pattern:'minecraft:stripe_middle',color:'black'},{pattern:'minecraft:half_horizontal',color:'light_gray'},{pattern:'minecraft:circle',color:'light_gray'},{pattern:'minecraft:border',color:'black'}],tooltip_display={hidden_components:['minecraft:banner_patterns']},item_name={translate:'block.minecraft.ominous_banner'},rarity='uncommon']"
    b 6f
10: LDV w9, cv_op                   ; a plain one, the placeable ones; the others for operators
    cbnz w9, 11f
    cbz w21, 9f
    sub w21, w21, #1
11: LDV w9, cv_npaint
    cmp w21, w9
    b.hs 9f
    ADR x9, cv_paint
    ldr w1, [x9, w21, uxtw #2]
    CSTR x0, "minecraft:painting_variant"
    bl _reg_name
    cbz x0, 9f
    str x0, [sp]
    CSTR x2, "[painting/variant='%s']"
    b 5f
20: add w9, w21, #1
    str x9, [sp]
    CSTR x2, "[fireworks={flight_duration:%db}]"
    b 5f
30: cmp w21, #CV_HORNS
    b.hs 9f
    ADR x9, cv_horns
    ldr x9, [x9, w21, uxtw #3]
    str x9, [sp]
    CSTR x2, "[instrument='minecraft:%s_goat_horn']"
    b 5f
40: CSTR x0, "minecraft:potion"
    mov w1, w21
    bl _reg_name
    cbz x0, 9f
    str x0, [sp]
    CSTR x2, "[potion_contents={potion:'%s'}]"
    b 5f
50: cmp w21, #CV_STEWS
    b.hs 9f
    ADR x9, cv_stewt
    ldrh w9, [x9, w21, uxtw #1]
    ADR x10, cv_stews
    ldr x10, [x10, w21, uxtw #3]
    stp x9, x10, [sp]
    CSTR x2, "[suspicious_stew_effects=[{duration:%d,id:'minecraft:%s'}]]"
    b 5f
60: str x21, [sp]
    CSTR x2, "[ominous_bottle_amplifier=%d]"
    b 5f
70: mov w0, #SEC_ENCHANTS           ; u32 names[n], then n records of 64 bytes, the highest level at 4: pack.s
    add x1, sp, #16
    bl _pack_sec
    cbz x0, 9f
    ldr x9, [sp, #16]
    mov x10, #68
    udiv x9, x9, x10
    add x10, x0, x9, lsl #2
    LDV w11, cr_tab
    cmp w11, #TAB_SEARCH
    b.eq 71f
    cmp w21, w9
    b.hs 9f
    add x12, x10, x21, lsl #6
    ldr w22, [x12, #4]
    b 72f
71: ADR x13, cv_book                ; the search has every level
    ldp w21, w22, [x13]
    cmp w21, w9
    b.hs 9f
    add w22, w22, #1
    add x12, x10, x21, lsl #6
    ldr w14, [x12, #4]
    stp w21, w22, [x13]
    cmp w22, w14
    b.lo 72f
    add w15, w21, #1
    stp w15, wzr, [x13]
72: ldr w0, [x0, w21, uxtw #2]
    bl _pack_str
    stp x0, x22, [sp]
    CSTR x2, "[stored_enchantments={'%s':%d}]"
    b 5f
80: cmp w21, #4
    b.hs 9f
    ADR x9, cv_modes
    ldr x9, [x9, w21, uxtw #3]
    str x9, [sp]
    CSTR x2, "[block_state={mode:'%s'}]"
    b 5f
90: mov w9, #15
    subs w9, w9, w21
    b.lt 9f
    str x9, [sp]
    CSTR x2, "[block_state={level:'%d'}]"
5:  add x0, sp, #96
    mov x1, #190
    bl _snprintf
    add x1, sp, #96
6:  add x0, sp, #16
    mov x20, x1
    bl _nbtw_init
    mov x0, x20
    add x1, sp, #16
    bl _snbt_comps
    cbz w0, 8f
    add x0, sp, #48
    ldp x1, x2, [sp, #16]           ; NW_BUF, NW_LEN
    bl _nbtr_root
    cbz w0, 8f
    mov x0, x19
    add x1, sp, #48
    bl _item_comp_set
8:  add x0, sp, #16
    bl _nbtw_free
9:  LEAVE
; _ui_creative(w0 tab 0 to 13) -> x0 const SK *stacks, w1 how many: what that tab holds, for tests
FN _ui_creative
    ENTER
    STV w0, cr_tab
    bl cr_load
    ADR x0, cr_list
    LDV w1, cr_n
    LEAVE

; cr_load(): the items of the tab, for the search those with the text in their tooltip or id
cr_load:
    ENTER
    STV wzr, cr_n
    LDV w0, cr_tab
    bl tab_rec
    ldrb w9, [x0, #CT_KIND]
    cmp w9, #1
    b.eq 9f
    cmp w9, #3
    b.eq 9f
    ldr x20, [x0, #CT_REG]
    LDV w9, cr_tab
    cmp w9, #TAB_OP
    cset w0, eq
    bl cv_begin
    mov x0, x20
    bl 5f
    LDV w9, cr_tab
    cmp w9, #TAB_SEARCH
    b.ne 9f
    mov w0, #TAB_OP                 ; the operators' items come last there
    bl tab_shown
    cbz w0, 9f
    mov w0, #1
    bl cv_begin
    mov w0, #TAB_OP
    bl tab_rec
    ldr x0, [x0, #CT_REG]
    bl 5f
9:  bl cr_fill
    LEAVE
5:  stp x29, x30, [sp, #-16]!
    mov x19, x0
    mov w20, #0
6:  mov x0, x19
    mov w1, w20
    bl _reg_name
    cbz x0, 8f
    add w20, w20, #1
    mov x21, x0
    bl _item_find
    cmp w0, #0
    b.le 6b
    mov w22, w0
    LDV w23, cr_n
    MOV32 w9, MAX_LIST
    cmp w23, w9
    b.hs 8f
    ADR x9, cr_list
    add x24, x9, x23, lsl #5
    mov x0, x24
    mov w1, w22
    mov w2, #1
    bl _item_set
    mov x0, x24
    bl cv_make
    LDV w9, cr_tab
    cmp w9, #TAB_SEARCH
    b.ne 7f
    mov x0, x21
    ADR x1, tb_search
    bl has
    cbnz w0, 7f
    mov w9, #1
    STV w9, tl_creative
    mov x0, x24
    ADR x1, tb_search
    bl _ui_item_has                 ; thousands of tooltips: it does not keep them
    STV wzr, tl_creative
    cbz w0, 6b
7:  add w23, w23, #1
    STV w23, cr_n
    b 6b
8:  ldp x29, x30, [sp], #16
    ret
cr_filter:
    STV wzr, cr_scroll
    b cr_load
; cr_rows() -> w0 rows beyond the five shown. Leaf
cr_rows:
    LDV w0, cr_n
    add w0, w0, #8
    mov w9, #9
    udiv w0, w0, w9
    subs w0, w0, #5
    csel w0, wzr, w0, lt
    ret
; cr_fill(): the 45 stacks in sight go into the picker's slots. ItemPickerMenu.scrollTo
cr_fill:
    ENTER
    bl cr_rows
    scvtf s1, w0
    LDV s0, cr_scroll
    fmul s0, s0, s1
    fmov s1, #0.5
    fadd s0, s0, s1
    fcvtms w9, s0
    mov w10, #9
    mul w9, w9, w10
    LDV w2, cr_n
    subs w2, w2, w9
    csel w2, wzr, w2, lt
    mov w10, #45
    cmp w2, w10
    csel w2, w10, w2, hi
    ADR x1, cr_list
    add x1, x1, x9, lsl #5
    ADR x0, cr_mn
    bl _menu_creative_fill
    LEAVE
; cr_wheel(s0 lines)
cr_wheel:
    ENTER
    fmov s8, s0
    bl cr_rows
    cbz w0, 9f
    scvtf s1, w0
    fdiv s0, s8, s1
    LDV s1, cr_scroll
    fsub s0, s1, s0
    bl cr_set
9:  LEAVE
cr_set:
    fmov s1, #1.0
    fmin s0, s0, s1
    movi d1, #0
    fmax s0, s0, s1
    STV s0, cr_scroll
    b cr_fill

; cr_down(w0 button) -> w0 0 go on as in any container, 1 it is the text field's, 2 done
cr_down:
    ENTER
    mov w19, w0
    mov w0, #0
    mov w1, #26
    mov w2, #32
    bl tab_at
    tbnz w0, #31, 1f
    cmp w19, #0
    b.ne 8f
    bl tab_to
    mov w9, #1
    STV w9, cl_skip
    STV wzr, cl_drag
    STV wzr, cl_last
    b 8f
1:  LDV w20, cr_tab
    LDV w21, box_x
    LDV w22, box_y
    cmp w20, #TAB_INV
    b.ne 3f
    bl on_trash
    cbz w0, 7f
    LDV w9, ui_mods
    tbz w9, #0, 2f
    bl snap                         ; Shift: the whole inventory
    UI x0, UI_INV
    cbz x0, 21f
    bl _inv_clear
21: bl unsnap
    b 22f
2:  UI x0, UI_MENU
    add x0, x0, #MN_CARRIED
    bl _item_clear
22: mov w9, #1
    STV w9, cl_skip
    STV wzr, cl_drag
    b 8f
3:  cbnz w19, 7f
    cmp w20, #TAB_SEARCH
    b.ne 4f
    add w0, w21, #82
    add w1, w22, #6
    mov w2, #80
    mov w3, #9
    bl _gui_hover
    cbz w0, 4f
    mov w0, #1
    LEAVE
4:  add w0, w21, #175
    add w1, w22, #18
    mov w2, #14
    mov w3, #112
    bl _gui_hover
    cbz w0, 7f
    bl cr_rows
    cbz w0, 8f
    mov w9, #1
    STV w9, cr_hold
    STV w9, cl_skip
8:  mov w0, #2
    LEAVE
7:  mov w0, #0
    LEAVE
on_trash:
    LDV w0, box_x
    add w0, w0, #173
    LDV w1, box_y
    add w1, w1, #112
    mov w2, #16
    mov w3, #16
    b _gui_hover

b_creative:
    BEGIN
    bl box_place
    LDV w9, cr_tab
    cmp w9, #TAB_SEARCH
    b.ne 9f
    LDV w19, box_x
    LDV w20, box_y
    ADR x2, te_search
    str xzr, [x2, #TE_HINT]
    ADDW WK_FIELD, #1, w19, 82, w20, 6, #80, #9
    mov w9, #1                      ; it always has the focus
    STV w9, ui_focus
9:  END
; k_creative(w0 key, w1 mods) -> 1 when used
k_creative:
    ENTER
    mov w19, w0
    mov w20, w1
    LDV w9, cr_tab
    cmp w9, #TAB_SEARCH
    b.eq 2f
    mov w0, #KB_CHAT                ; the chat key opens the search
    mov w1, w19
    bl is_key
    cbz w0, 1f
    mov w0, #TAB_SEARCH
    bl tab_to
    mov w9, #1
    STV w9, ui_eat
    mov w0, #1
    LEAVE
1:  mov w0, w19
    mov w1, w20
    bl k_box
    LEAVE
2:  mov w0, #KB_DROP                ; letters are for the search field
    mov w1, w19
    bl is_key
    cbnz w0, 3f
    mov w0, #KB_OFFHAND
    mov w1, w19
    bl is_key
    cbnz w0, 3f
    mov w0, w19
    mov w1, w20
    bl slot_key
    LEAVE
3:  mov w0, #0
    LEAVE

; draw_ctab(w0 tab, w1 1 = selected): the tab itself, without its item
draw_ctab:
    ENTER
    mov w19, w0
    mov w20, w1
    bl tab_rec
    mov x21, x0
    CSTR x0, "gui/sprites/container/creative_inventory/tab_%s_%s_%s"
    CSTR x1, "top"
    CSTR x9, "bottom"
    ldrb w10, [x21, #CT_BOTTOM]
    cmp w10, #0
    csel x22, x9, x1, ne
    CSTR x9, "selected"
    CSTR x10, "unselected"
    cmp w20, #0
    csel x23, x9, x10, ne
    mov x24, x0
    ldrb w0, [x21, #CT_COL]
    add w0, w0, #1
    bl num
    mov x3, x0
    mov x0, x24
    mov x1, x22
    mov x2, x23
    bl fmt3
    bl _gui_texd
    mov x22, x0
    mov w0, w19
    bl tab_xy
    mov w2, w1
    mov w1, w0
    mov x0, x22
    mov w3, #26
    mov w4, #32
    mov w5, #-1
    bl _gui_sprite
    LEAVE

h_creative:
    ENTER 32
    bl shade
    bl box_place
    LDV w22, box_x
    LDV w23, box_y
    LDV w20, cr_tab
    LDV w9, cr_hold
    cbz w9, 1f
    ADR x9, _gui                    ; (mouse - top - 7.5) / (112 - 15)
    ldr w9, [x9, #GU_MY]
    sub w9, w9, w23
    sub w9, w9, #18
    scvtf s0, w9
    fmov s1, #7.5
    fsub s0, s0, s1
    mov w9, #97
    scvtf s1, w9
    fdiv s0, s0, s1
    bl cr_set
1:  mov w19, #0
2:  cmp w19, w20
    b.eq 3f
    mov w0, w19
    bl tab_shown
    cbz w0, 3f
    mov w0, w19
    mov w1, #0
    bl draw_ctab
3:  add w19, w19, #1
    cmp w19, #TAB_COUNT
    b.lo 2b
    CSTR x0, "gui/container/creative_inventory/tab_items"
    CSTR x9, "gui/container/creative_inventory/tab_item_search"
    CSTR x10, "gui/container/creative_inventory/tab_inventory"
    cmp w20, #TAB_SEARCH
    csel x0, x9, x0, eq
    cmp w20, #TAB_INV
    csel x0, x10, x0, eq
    bl _gui_tex
    mov w1, w22
    mov w2, w23
    mov w3, #195
    mov w4, #136
    mov w5, #0
    mov w6, #0
    mov w7, #-1
    bl _gui_blit
    mov w0, w20
    mov w1, #1
    bl draw_ctab
    mov w19, #0                     ; their items
4:  mov w0, w19
    bl tab_shown
    cbz w0, 5f
    mov w0, w19
    bl tab_rec
    mov x21, x0
    ldr x0, [x21, #CT_ICON]
    bl _item_find
    cmp w0, #0
    b.le 5f
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov w9, #1
    stp w0, w9, [sp]
    mov w0, w19
    bl tab_xy
    ldrb w9, [x21, #CT_BOTTOM]
    mov w10, #9
    mov w11, #7
    cmp w9, #0
    csel w9, w10, w11, eq
    add w2, w1, w9
    add w1, w0, #5
    mov x0, sp
    bl _gui_item
5:  add w19, w19, #1
    cmp w19, #TAB_COUNT
    b.lo 4b
    cmp w20, #TAB_INV
    b.eq 6f
    mov w0, w20
    bl tab_rec
    ldr x0, [x0, #CT_KEY]
    bl _gui_tr
    add w1, w22, #8
    add w2, w23, #6
    MOV32 w3, INK
    mov w4, #0
    bl _text_draw
    bl draw_slots
    bl cr_rows
    CSTR x9, "gui/sprites/container/creative_inventory/scroller"
    CSTR x10, "gui/sprites/container/creative_inventory/scroller_disabled"
    cmp w0, #0
    csel x0, x9, x10, ne
    bl _gui_tex
    LDV s0, cr_scroll
    mov w9, #95
    scvtf s1, w9
    fmul s0, s0, s1
    fcvtzs w9, s0
    add w1, w22, #175
    add w2, w23, #18
    add w2, w2, w9
    mov w3, #12
    mov w4, #15
    mov w5, #-1
    bl _gui_sprite
    b 9f
6:  UI x0, UI_INV
    add w1, w22, #73
    add w2, w23, #6
    add w3, w22, #105
    add w4, w23, #49
    fmov s0, #20.0
    bl _gui_figure
    bl on_trash
    mov w19, w0
    cbz w19, 7f
    CSTR x0, "gui/sprites/container/slot_highlight_back"
    add w1, w22, #173
    add w2, w23, #112
    bl glow
7:  bl draw_slots
    cbz w19, 9f
    CSTR x0, "gui/sprites/container/slot_highlight_front"
    add w1, w22, #173
    add w2, w23, #112
    bl glow
9:  LEAVE
o_creative:
    ENTER
    bl o_box
    LDV w9, cr_tab
    cmp w9, #TAB_INV
    b.ne 1f
    bl on_trash
    cbz w0, 1f
    TR x0, "inventory.binSlot"
    b 2f
1:  mov w0, #3
    mov w1, #21
    mov w2, #27
    bl tab_at
    tbnz w0, #31, 9f
    bl tab_rec
    ldr x0, [x0, #CT_KEY]
    bl _gui_tr
2:  bl tip
9:  LEAVE
; ---------------------------------------------------------------- chat
; chat.rs ChatComponent, chat_screen.rs. Messages are kept as text and wrapped again when one comes or the
; width changes. Links, hover text and insertions: chatlink.s. Suggestions: suggest.s. Signatures are not there.

.set MSGS, 100
.set MSG_SIZE, 4112                 ; colors take three bytes each
.set MSG_TICK, 0                    ; u32
.set MSG_FLAGS, 4                   ; u32 CF_*
.set MSG_TEXT, 8
.set CF_SYSTEM, 1                   ; gray bar on the left: not a player's signed message
.set CL_TICK, 24                    ; CL: a wrapped line: TL, then these
.set CL_FLAGS, 28                   ; CF_*, 0x100 = goes on from the line above, 0x200 = the first of its message
.set CL_SIZE, 32
.set CHAT_LINES, 100
.set SENT_SIZE, 1032

.zerofill __DATA,__bss,ch_msgs,MSGS*MSG_SIZE,4
.zerofill __DATA,__bss,ch_n,4,2             ; messages
.zerofill __DATA,__bss,ch_at,4,2            ; where the next one goes
.zerofill __DATA,__bss,ch_lines,CHAT_LINES*CL_SIZE,4 ; newest first
.zerofill __DATA,__bss,ch_nl,4,2
.zerofill __DATA,__bss,ch_width,4,2         ; the width they were wrapped for, 0 = wrap again
.zerofill __DATA,__bss,ch_scroll,4,2        ; lines
.zerofill __DATA,__bss,ch_new,4,2           ; 1 = messages came while scrolled up
.zerofill __DATA,__bss,ch_sent,100*SENT_SIZE,4
.zerofill __DATA,__bss,ch_ns,4,2
.zerofill __DATA,__bss,ch_pos,4,2           ; place in the sent ones, ch_ns = the draft
.zerofill __DATA,__bss,ch_draft,SENT_SIZE,3
.zerofill __DATA,__bss,ch_geo,64,4          ; f32 scale, i32 width, page lines, line height, f32 text, f32 back
.set CG_SCALE, 0
.set CG_WIDTH, 4
.set CG_PAGE, 8
.set CG_LINE, 12
.set CG_TEXT, 16
.set CG_BACK, 20
.set CG_SPACE, 24

; optf(OW*) -> s0
optf:
    stp x29, x30, [sp, #-16]!
    bl ow_get
    fcvt s0, d0
    ldp x29, x30, [sp], #16
    ret

; chat_geo(w0 1 focused): the sizes the options give
chat_geo:
    ENTER
    mov w19, w0
    ADR x20, ch_geo
    ADR x0, ow_chatscale
    bl optf
    str s0, [x20, #CG_SCALE]
    ADR x0, ow_chatspace
    bl optf
    str s0, [x20, #CG_SPACE]
    fmov s1, #1.0
    fadd s0, s0, s1
    fmov s1, #9.0
    fmul s0, s0, s1
    fcvtzs w21, s0
    cmp w21, #1
    csinc w21, w21, wzr, gt
    str w21, [x20, #CG_LINE]
    ADR x0, ow_chathf
    ADR x9, ow_chathu
    cmp w19, #0
    csel x0, x0, x9, ne
    bl optf
    FT s1, w9, 0x43200000           ; 160
    fmov s2, #20.0
    fmadd s0, s0, s1, s2
    fcvtms w9, s0
    udiv w9, w9, w21
    str w9, [x20, #CG_PAGE]
    ADR x0, ow_chatwidth
    bl optf
    FT s1, w9, 0x438c0000           ; 280
    FT s2, w9, 0x42200000           ; 40
    fmadd s0, s0, s1, s2
    frintm s0, s0
    ldr s1, [x20, #CG_SCALE]
    fcmp s1, #0.0
    b.le 1f
    fdiv s0, s0, s1
1:  fcvtps w9, s0
    str w9, [x20, #CG_WIDTH]
    fcvtms w22, s0
    ADR x0, ow_chatop
    bl optf
    FT s1, w9, 0x3f666666           ; 0.9
    FT s2, w9, 0x3dcccccd           ; 0.1
    fmul s0, s0, s1
    fadd s0, s0, s2
    str s0, [x20, #CG_TEXT]
    ADR x0, ow_textbg
    bl optf
    str s0, [x20, #CG_BACK]
    LDV w9, ch_width
    cmp w9, w22
    b.eq 9f
    STV w22, ch_width
    mov w0, w22
    bl chat_wrap
9:  LEAVE

; chat_wrap(w0 width): ch_lines from the messages
chat_wrap:
    ENTER 32*TL_SIZE
    mov w28, w0
    mov w19, #0                     ; messages done
    mov w20, #0                     ; lines
1:  LDV w9, ch_n
    cmp w19, w9
    b.hs 9f
    LDV w10, ch_at
    sub w10, w10, w19
    sub w10, w10, #1
    add w11, w10, #MSGS
    cmp w10, #0
    csel w10, w11, w10, lt
    mov w9, #MSG_SIZE
    ADR x11, ch_msgs
    umaddl x21, w10, w9, x11
    add x0, x21, #MSG_TEXT
    mov w1, w28
    mov w2, #32
    mov x3, sp
    bl _text_wrap
    mov w22, w0
2:  cbz w22, 3f                     ; its last line first
    cmp w20, #CHAT_LINES
    b.hs 9f
    sub w22, w22, #1
    mov w9, #TL_SIZE
    mov x10, sp
    umaddl x10, w22, w9, x10
    ADR x11, ch_lines
    add x11, x11, x20, lsl #5
    ldp x12, x13, [x10]
    ldr x14, [x10, #16]
    stp x12, x13, [x11]
    str x14, [x11, #16]
    ldp w12, w13, [x21, #MSG_TICK]
    ldr x14, [x11]
    ldrb w14, [x14, #-1]            ; behind a line break it is a line of its own. The first one has MSG_FLAGS before it
    cmp w14, #'\n'
    ccmp w22, #0, #4, ne
    orr w14, w13, #0x100
    csel w13, w14, w13, ne
    orr w14, w13, #0x200
    cmp w22, #0
    csel w13, w14, w13, eq
    stp w12, w13, [x11, #CL_TICK]
    add w20, w20, #1
    b 2b
3:  add w19, w19, #1
    b 1b
9:  STV w20, ch_nl
    LEAVE

; _ui_chat(cstr, w1 flags): a message. 1 = from the game or an unsigned one: gray bar on its left
FN _ui_chat
    ENTER
    mov w20, w1
    LDV w21, ch_at
    mov w9, #MSG_SIZE
    ADR x10, ch_msgs
    umaddl x22, w21, w9, x10
    mov x19, x0
    mov w0, #LQ_NEW
    mov w1, w21
    bl linkq
    mov x1, x19
    add x0, x22, #MSG_TEXT
    mov x2, #MSG_SIZE-MSG_TEXT
    bl _strlcpy
    UI w9, UI_TICK
    stp w9, w20, [x22, #MSG_TICK]
    add w21, w21, #1
    cmp w21, #MSGS
    csel w21, wzr, w21, hs
    STV w21, ch_at
    LDV w9, ch_n
    cmp w9, #MSGS
    cinc w9, w9, lo
    STV w9, ch_n
    LDV w23, ch_scroll
    LDV w0, ch_width
    cbz w0, 9f
    bl chat_wrap
    cbz w23, 9f                     ; scrolled up: stay at the same lines
    mov w9, #1
    STV w9, ch_new
    ADR x10, ch_lines
    LDV w11, ch_nl
1:  cbz w11, 2f
    ldr w12, [x10, #CL_FLAGS]
    add w23, w23, #1
    add x10, x10, #CL_SIZE
    sub w11, w11, #1
    tbz w12, #9, 1b
2:  STV w23, ch_scroll
    mov w0, #0
    bl chat_by
9:  LEAVE
; _ui_chat_clear(): forgets the messages, for another world
FN _ui_chat_clear
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, #LQ_CLEAR
    bl linkq
    ldp x29, x30, [sp], #16
    STV wzr, ch_n
    STV wzr, ch_at
    STV wzr, ch_nl
    STV wzr, ch_scroll
    STV wzr, ch_new
    ret

; chat_by(w0 lines, up positive): scrolls the open chat. Leaf
chat_by:
    LDV w9, ch_scroll
    add w9, w9, w0
    ADR x10, ch_geo
    ldr w10, [x10, #CG_PAGE]
    LDV w11, ch_nl
    subs w11, w11, w10
    csel w11, wzr, w11, lt
    cmp w9, w11
    csel w9, w11, w9, gt
    cmp w9, #0
    b.gt 1f
    mov w9, #0
    STV wzr, ch_new
1:  STV w9, ch_scroll
    ret
; chat_wheel(s0): seven lines a notch, one with Shift
chat_wheel:
    fmov s1, #1.0
    fminnm s0, s0, s1
    fneg s1, s1
    fmaxnm s0, s0, s1
    LDV w9, ui_mods
    tbnz w9, #0, 1f
    fmov s1, #7.0
    fmul s0, s0, s1
1:  fcvtzs w0, s0
    b chat_by

; as8(s0) -> w0 0..255, floored. Leaf
as8:
    FT s1, w9, 0x437f0000
    fmul s0, s0, s1
    fcvtms w0, s0
    and w0, w0, #255
    ret

; chat_draw(w0 1 = the chat screen is open)
chat_draw:
    ENTER 32
    mov w19, w0
    ADR x0, ow_chatvis
    bl ow_get
    cmp w0, #2
    b.hs 9f
    mov w0, w19
    bl chat_geo
    LDV w20, ch_nl
    cbz w20, 9f
    ADR x25, ch_geo
    ldr s8, [x25, #CG_SCALE]
    fcmp s8, #0.0
    b.le 9f
    LDV w21, ch_scroll
    cbnz w19, 1f
    mov w21, #0
1:  subs w22, w20, w21
    csel w22, wzr, w22, lt
    ldr w9, [x25, #CG_PAGE]
    cmp w22, w9
    csel w22, w9, w22, gt           ; lines to show
    ADR x9, _gui
    ldr w9, [x9, #GU_H]
    sub w9, w9, #40
    scvtf s0, w9
    fdiv s0, s0, s8
    fcvtms w23, s0                  ; the bottom
    bl _gui_push
    fmov s0, s8
    fmov s1, s8
    bl _gui_stretch
    fmov s0, #4.0
    movi d1, #0
    bl _gui_move
    ldr w26, [x25, #CG_LINE]
    ldr s0, [x25, #CG_SPACE]        ; from a line's bottom up to its text
    fmov s1, #1.0
    fadd s1, s0, s1
    fmov s2, #8.0
    fmul s1, s1, s2
    fmov s2, #4.0
    fmsub s0, s0, s2, s1
    fmov s1, #0.5
    fadd s0, s0, s1
    fcvtms w9, s0
    str w9, [sp, #16]
    str wzr, [sp, #20]              ; pass: backgrounds, then text
2:  mov w24, w22
3:  cbz w24, 6f
    sub w24, w24, #1
    add w9, w24, w21
    ADR x10, ch_lines
    add x27, x10, x9, lsl #5
    fmov s9, #1.0
    cbnz w19, 4f
    UI w9, UI_TICK
    ldr w10, [x27, #CL_TICK]
    sub w9, w9, w10
    scvtf s0, w9
    FT s1, w9, 0x43480000           ; 200
    fdiv s0, s0, s1
    fmov s1, #1.0
    fsub s0, s1, s0
    fmov s2, #10.0
    fmul s0, s0, s2
    fminnm s0, s0, s1
    movi d2, #0
    fmaxnm s0, s0, s2
    fmul s9, s0, s0
    FT s1, w9, 0x3727c5ac           ; 1e-5
    fcmp s9, s1
    b.ls 3b
4:  mul w28, w24, w26
    sub w28, w23, w28               ; the line's bottom
    ldr w9, [sp, #20]
    cbnz w9, 5f
    ldr s0, [x25, #CG_BACK]
    fmul s0, s0, s9
    bl as8
    lsl w4, w0, #24
    mov w0, #-4
    sub w1, w28, w26
    ldr w2, [x25, #CG_WIDTH]
    add w2, w2, #12
    mov w3, w26
    bl _gui_fill
    b 3b
5:  ldr s0, [x25, #CG_TEXT]
    fmul s0, s0, s9
    bl as8
    cbz w0, 3b
    lsl w9, w0, #24
    str w9, [sp, #24]
    orr w3, w9, #0xffffff
    ldr w9, [sp, #16]
    sub w2, w28, w9
    mov w1, #0
    ldr w9, [x27, #CL_FLAGS]
    tbz w9, #8, 51f
    mov w1, #4                      ; the space in front of a line that goes on
51: mov w4, #TF_SHADOW
    mov x0, x27
    bl _text_line
    ldr w9, [x27, #CL_FLAGS]
    tbz w9, #0, 3b
    ldr w4, [sp, #24]
    MOV32 w9, 0xd0d0d0
    orr w4, w4, w9
    mov w0, #-4
    sub w1, w28, w26
    mov w2, #2
    mov w3, w26
    bl _gui_fill
    b 3b
6:  ldr w9, [sp, #20]
    cbnz w9, 7f
    mov w9, #1
    str w9, [sp, #20]
    b 2b
7:  cbz w19, 8f                     ; scrollbar
    cmp w22, w20
    b.hs 8f
    mul w9, w22, w26                ; height shown
    mul w10, w20, w26               ; of all lines
    mul w11, w21, w9
    udiv w11, w11, w20
    sub w24, w23, w11               ; its bottom
    mul w11, w9, w9
    udiv w25, w11, w10              ; its height
    ADR x9, ch_geo
    ldr w27, [x9, #CG_WIDTH]
    LDV w10, ch_new
    MOV32 w4, 0x603333aa
    MOV32 w11, 0x60cc3333
    cmp w10, #0
    csel w4, w11, w4, ne
    add w0, w27, #4
    sub w1, w24, w25
    mov w2, #2
    mov w3, w25
    bl _gui_fill
    add w0, w27, #5
    sub w1, w24, w25
    mov w2, #1
    mov w3, w25
    MOV32 w4, 0x60cccccc
    bl _gui_fill
8:  bl _gui_pop
9:  LEAVE

; _ui_chat_open(cstr start): the chat screen with that text in it: "" or "/"
FN _ui_chat_open
    stp x29, x30, [sp, #-16]!
    mov x1, x0
    ADR x0, te_chat
    bl _textedit_set
    mov w0, #SC_CHAT
    bl _ui_show
    bl build                        ; the field gets its place
    mov w0, #SG_OPEN
    bl sugg
    ldp x29, x30, [sp], #16
    ret
b_chat:
    BEGIN
    LDV w9, ui_fresh
    cbz w9, 1f
    LDV w9, ch_ns
    STV w9, ch_pos
1:  ADR x2, te_chat
    sub w9, w27, #4
    ADDW WK_FIELD, #1, w24, 4, w28, -12, w9, #12
    mov w9, #1
    STV w9, ui_focus                ; it keeps the focus
    bl in_bed
    cbz w0, 2f
    BTN ID_BED, "multiplayer.stopSleeping", w26, -100, w28, -40, 200
2:  END
a_chat: ; Leave Bed is the only button
    cmp w0, #ID_BED
    b.eq bed_up
    ret
; ---- the chat of somebody asleep: interface/chat.rs tick_in_bed_chat, close_chat, leave_bed_button; chat/submit.rs
.section __TEXT,__fallback,regular,pure_instructions
bed_weak:
    nop
.globl _bg_wake, _play_command
.weak_definition _bg_wake
.weak_definition _play_command
.p2align 2
_bg_wake:
    ret
_play_command:
    ret
.text
.p2align 2
.comm _bg_sleeping, 4, 2            ; blkgame.s
.zerofill __DATA,__bss,ch_bed,4,2   ; 1 = the chat that is open came with the sleep
; in_bed() -> w0 1 when the open chat is a sleeper's. Leaf but for _ui_top, w1 is kept
in_bed:
    stp x29, x30, [sp, #-16]!
    bl _ui_top
    LDV w9, ch_bed
    ADR x10, _bg_sleeping
    ldr w10, [x10]
    cmp w0, #SC_CHAT
    ccmp w9, #0, #4, eq
    ccmp w10, #0, #4, ne
    cset w0, ne
    ldp x29, x30, [sp], #16
    ret
; bed_up() -> w0 1: the sleeper of the open chat gets up, on a server once that says so. 0: nobody lies there
bed_up:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl in_bed
    cbz w0, 9f
    UI w9, UI_FLAGS
    mov w0, #0
    mov w1, #0
    tst w9, #UF_SERVER
    b.ne 1f
    bl _bg_wake
    b 2f
1:  bl _play_command
2:  mov w0, #1
9:  ldp x29, x30, [sp], #16
    ret
; bed_tick(): falling asleep opens the chat, waking closes it unless something was typed: then it is a usual one
bed_tick:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x10, _bg_sleeping
    ldr w10, [x10]
    LDV w9, ch_bed
    orr w11, w9, w10
    cbz w11, 9f                     ; the usual case
    bl _ui_top
    LDV w9, ch_bed
    ADR x10, _bg_sleeping
    ldr w10, [x10]
    cbz w9, 1f
    cmp w0, #SC_CHAT
    ccmp w10, #0, #4, eq
    b.ne 9f                         ; it is open and he sleeps
    STV wzr, ch_bed
    cmp w0, #SC_CHAT
    b.ne 1f
    ADR x9, te_chat
    ldr x9, [x9, #TE_BUF]
    ldrb w9, [x9]
    cbnz w9, 9f
    bl _ui_back
    b 9f
1:  cbz w10, 9f
    cbnz w0, 9f                     ; another screen is open
    CSTR x0, ""
    bl _ui_chat_open
    mov w9, #1
    STV w9, ch_bed
9:  ldp x29, x30, [sp], #16
    ret
; sent(): the line is on its way: the chat closes, a sleeper's stays and is empty again
sent:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl in_bed
    cbnz w0, 1f
    bl _ui_back
    b 2f
1:  bl x_chat
    LDV w9, ch_ns
    STV w9, ch_pos
    mov w0, #SG_OPEN
    bl sugg
2:  ldp x29, x30, [sp], #16
    ret
; h_chat(): history and the input's ground
h_chat:
    ENTER
    mov w0, #1
    bl chat_draw
    ADR x0, ow_bgchat
    bl ow_get
    mov w19, #0x80000000
    cbnz w0, 1f
    ADR x0, ow_textbg
    bl optf
    bl as8
    lsl w19, w0, #24
1:  ADR x9, _gui
    ldp w2, w3, [x9, #GU_W]
    mov w0, #2
    sub w1, w3, #14
    sub w2, w2, #4
    mov w3, #12
    mov w4, w19
    bl _gui_fill
    LEAVE
x_chat:
    stp x29, x30, [sp, #-16]!
    CSTR x1, ""
    ADR x0, te_chat
    bl _textedit_set
    STV wzr, ch_scroll
    STV wzr, ch_new
    mov w0, #SG_CLOSE
    bl sugg
    ldp x29, x30, [sp], #16
    ret
o_chat:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, #SG_DRAW
    bl sugg
    bl in_bed
    cbz w0, 1f
    bl under                        ; the button lies over the suggestions
    mov x9, x0
    mov w0, #ID_BED
    str x9, [sp, #-16]!
    bl find
    ldr x9, [sp], #16
    cbz x0, 1f
    cmp x0, x9
    cset w5, eq
    add w5, w5, #1
    ldp w1, w2, [x0, #WG_X]
    ldp w3, w4, [x0, #WG_W]
    ldr x0, [x0, #WG_LABEL]
    bl _gui_button
1:  ldp x29, x30, [sp], #16
    b chat_hover
; _ui_chat_field() -> TE* of the chat, for _sugg_init
FN _ui_chat_field
    ADR x0, te_chat
    ret
; linkq(w0 LQ_*, x1, x2, x3) -> x0: chatlink.s, 0 without it
linkq:
    LDV x9, _ui_link
    cbz x9, 1f
    br x9
1:  mov x0, #0
    ret
.globl _ui_link
.zerofill __DATA,__common,_ui_link,8,3

; chat_link() -> x0 const LK* of what the mouse is on in the open chat, or 0. chat.rs line_at, style_at
chat_link:
    ENTER
    LDV x9, _ui_link
    cbz x9, 9f
    ADR x0, ow_chatvis
    bl ow_get
    cmp w0, #2
    b.hs 9f
    ADR x19, ch_geo
    ldr s2, [x19, #CG_SCALE]
    fcmp s2, #0.0
    b.le 9f
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_MX]
    ldr w12, [x9, #GU_H]
    sub w12, w12, #40
    scvtf s0, w10
    fdiv s0, s0, s2
    fmov s1, #4.0
    fsub s0, s0, s1                 ; x in the lines
    ldp w13, w14, [x19, #CG_WIDTH]  ; and the lines of a page
    scvtf s1, w13
    fcmp s0, s1
    b.ge 9f
    scvtf s3, w12
    fdiv s3, s3, s2
    frintm s3, s3
    scvtf s4, w11
    fdiv s4, s4, s2
    fsub s3, s3, s4                 ; above the bottom
    fcmp s3, #0.0
    b.le 9f
    ldr w15, [x19, #CG_LINE]
    scvtf s4, w15
    fdiv s3, s3, s4
    fcvtps w9, s3
    sub w9, w9, #1
    cmp w9, w14
    b.hs 9f
    LDV w10, ch_scroll
    add w9, w9, w10
    LDV w10, ch_nl
    cmp w9, w10
    b.hs 9f
    ADR x20, ch_lines
    add x20, x20, x9, lsl #5
    ldr w10, [x20, #CL_FLAGS]
    tbz w10, #8, 1f
    fmov s1, #4.0                   ; the space in front of a line that goes on
    fsub s0, s0, s1
1:  mov x0, x20
    bl _text_at
    cbz x0, 9f
    mov x3, x0
    ADR x10, ch_msgs                ; the line's text lies in its message
    ldr x9, [x20, #TL_PTR]
    sub x9, x9, x10
    mov w11, #MSG_SIZE
    udiv x1, x9, x11
    madd x2, x1, x11, x10
    add x2, x2, #MSG_TEXT
    mov w0, #LQ_HIT
    bl linkq
    LEAVE
9:  mov x0, #0
    LEAVE

; chat_hover(): the hover text of what the mouse is on. chat.rs component_hover_effect
chat_hover:
    stp x29, x30, [sp, #-16]!
    bl chat_link
    ldp x29, x30, [sp], #16
; link_tip(const LK* or 0)
link_tip:
    ENTER
    cbz x0, 9f
    mov x19, x0
    ldr w9, [x19, #LK_HOVER]
    cmp w9, #LKH_ITEM
    b.eq 2f
    cmp w9, #LKH_TEXT
    b.eq 1f
    cmp w9, #LKH_ENTITY
    b.ne 9f
    bl advanced
    cbz w0, 9f
1:  ADR x9, _gui
    ldr w1, [x9, #GU_W]
    lsr w1, w1, #1
    mov w9, #200
    cmp w1, w9
    csel w1, w9, w1, lo
    ldr x0, [x19, #LK_HTEXT]
    ldrb w9, [x0]
    cbz w9, 9f
    bl tip_at
    b 9f
2:  mov w9, #1                      ; whole lines, chat.rs draw_unsplit_stack_tooltip
    STV w9, tl_whole
    ldr x0, [x19, #LK_ITEM]
    mov x1, #0
    bl _ui_item_tip
9:  LEAVE

; chat_click(): the left button in the open chat, on no widget. chat.rs chat_click, click_url, click_command. With Shift
; only an insertion acts: it goes in where the field's cursor is
.comm _link_extra, 24, 3                ; complink.s: LX_INSERT first, valid until the next question
chat_click:
    ENTER
    bl chat_link
    cbz x0, 9f
    LDV w9, ui_mods
    tbz w9, #0, 1f
    LDV x1, _link_extra
    cbz x1, 9f
    ldrb w9, [x1]
    cbz w9, 9f
    ADR x0, te_chat
    bl _textedit_insert
    mov w0, #SG_EDITED
    bl sugg
    b 9f
1:
    ldr w20, [x0, #LK_CLICK]
    ldr x19, [x0, #LK_CTEXT]
    cmp w20, #LKC_SUGGEST
    b.eq 3f
    bl follow
    b 9f
3:  ADR x0, te_chat                 ; ChatScreen.insertText, in place of what is there
    mov x1, x19
    bl _textedit_set
    mov w0, #SG_EDITED
    bl sugg
9:  LEAVE
; follow(const LK*): asks about a link or a command, or copies a text. Other clicks are the screen's own
follow:
    ENTER
    ldr w20, [x0, #LK_CLICK]
    ldr x19, [x0, #LK_CTEXT]
    cmp w20, #LKC_COPY
    b.eq 4f
    cmp w20, #LKC_URL
    ccmp w20, #LKC_RUN, #4, ne
    b.ne 9f
    ; The question shows exactly what will be opened or sent: what cannot be shown as it is, is not asked about
    cmp w20, #LKC_RUN
    b.ne 1f
    ldrb w9, [x19]
    cmp w9, #'/'
    cinc x19, x19, eq
1:  mov x0, x19
    bl ask_ok
    cbz w0, 9f
    ADR x0, ask_what
    mov x1, x19
    mov x2, #ASK_CAP
    bl _strlcpy
    cmp w20, #LKC_RUN
    b.eq 2f
    ADR x0, ow_chatlinks
    bl ow_get
    cbz w0, 9f
    bl ask_link
    b 9f
2:  bl ask_command
    b 9f
4:  mov x0, x19
    bl _clip_set
9:  LEAVE

.set ASK_CAP, 1024
; ask_ok(cstr) -> w0 1 when a question can show it: not empty, not too long, no control character and no section sign. Leaf
ask_ok:
    mov w10, #0
    mov w13, #0                     ; the byte before
1:  ldrb w9, [x0, x10]
    cbz w9, 2f
    cmp w9, #0x20
    b.lo 3f
    cmp w9, #0x7f
    b.eq 3f
    cmp w13, #0xc2
    b.ne 11f
    cmp w9, #0xa7                   ; also U+0080 to U+009F
    b.eq 3f
    cmp w9, #0xa0
    b.lo 3f
11: cmp w13, #0xe2                  ; U+202A to U+202E turn the writing round, U+2066 to U+2069 as well
    b.ne 12f
    add x11, x0, x10
    ldrb w12, [x11, #1]
    cmp w9, #0x80
    b.ne 13f
    sub w14, w12, #0xaa
    cmp w14, #4
    b.ls 3f
13: cmp w9, #0x81
    b.ne 12f
    sub w14, w12, #0xa6
    cmp w14, #3
    b.ls 3f
12: mov w13, w9
    add w10, w10, #1
    cmp w10, #ASK_CAP-1
    b.lo 1b
3:  mov w0, #0
    ret
2:  cmp w10, #0
    cset w0, ne
    ret

; ---- a question with two or three answers over the chat. confirm_screen.rs Choice; Escape is the last answer
.zerofill __DATA,__bss,ask_what,ASK_CAP,3   ; the link or the command
.zerofill __DATA,__bss,ask_n,4,2            ; buttons
.zerofill __DATA,__bss,ask_warn,8,3         ; a second text in light red, or 0
.globl _ui_answers
.set ask_label, _ui_answers
.zerofill __DATA,__common,_ui_answers,3*8,3 ; cstr, from _gui_tr: the buttons from left to right
.zerofill __DATA,__bss,ask_fn,8,3           ; fn(w0 button)
; ask_link(): ConfirmLinkScreen. Asked even with the option for the question off
ask_link:
    ENTER
    TR x0, "chat.link.warning"
    STV x0, ask_warn
    TR x19, "gui.yes"
    TR x0, "chat.copy"
    ADR x9, ask_label
    stp x19, x0, [x9]
    TR x0, "gui.no"
    ADR x9, ask_label
    str x0, [x9, #16]
    mov w9, #3
    STV w9, ask_n
    ADR x9, link_answer
    STV x9, ask_fn
    ADR x0, ask_what
    bl _ui_status
    TR x1, "chat.link.confirm"
    b ask_show
link_answer:
    cmp w0, #1
    b.hi 2f
    b.eq 1f
    mov w0, #LQ_OPEN
    ADR x1, ask_what
    b linkq
1:  ADR x0, ask_what
    b _clip_set
2:  ret
; _ui_confirm(cstr title, cstr text, fn(w0 button) x2): yes and no. confirm_screen.rs; Escape calls nothing
FN _ui_confirm
    ENTER
    mov x19, x0
    STV x2, ask_fn
    mov x0, x1
    bl _ui_status
    STV xzr, ask_warn
    TR x20, "gui.yes"
    TR x0, "gui.no"
    ADR x9, ask_label
    stp x20, x0, [x9]
    mov w9, #2
    STV w9, ask_n
    mov x1, x19
    b ask_show
; ask_command(): ClientPacketListener.openCommandSendConfirmationWindow. The server's tree of commands is not kept, and
; without one Horizon finds every command wrong (remote_chat.rs send_unattended_command): so it always asks
ask_command:
    ENTER
    STV xzr, ask_warn
    TR x19, "multiplayer.confirm_command.run_command"
    TR x0, "gui.cancel"
    ADR x9, ask_label
    stp x19, x0, [x9]
    mov w9, #2
    STV w9, ask_n
    ADR x9, command_answer
    STV x9, ask_fn
    bl room
    mov x20, x0
    mov w9, #0xa7c2                 ; yellow
    strh w9, [x0]
    mov w9, #'e'
    strb w9, [x0, #2]
    add x0, x0, #3
    ADR x1, ask_what
    mov x2, #ASK_CAP
    bl _strlcpy
    mov x0, x20
    CSTR x1, "\xc2\xa7r"
    mov x2, #2040
    bl _strlcat
    mov x0, x20
    bl taken
    TR x0, "multiplayer.confirm_command.parse_errors"
    mov x1, x20
    bl fmt1
    bl _ui_status
    TR x1, "multiplayer.confirm_command.title"
ask_show:                                   ; in the frame of the two above. x1 title
    ADR x0, tx_title
    mov x2, #256
    bl _strlcpy
    mov w0, #SC_ASK
    bl _ui_show
    LEAVE
command_answer:
    cbnz w0, 1f
    ENTER 1040
    mov w9, #'/'
    strb w9, [sp]
    add x0, sp, #1
    ADR x1, ask_what
    mov x2, #ASK_CAP
    bl _strlcpy
    mov x1, sp
    ACT UA_CHAT
    LEAVE
1:  ret
b_ask:
    ADR x0, tx_title
    ADR x1, tx_body
    LDV x2, ask_warn
    ADR x3, ask_label
    LDV w4, ask_n
; question(cstr title, cstr text, cstr warning or 0, cstr labels[], w4 how many): for a build function; ids from 10 on
question:
    BEGIN
    stp x0, x1, [sp, #-48]!
    stp x2, x3, [sp, #16]
    str x4, [sp, #32]
    mov x0, x2
    mov w22, #0
    cbz x0, 1f
    sub w1, w27, #50
    bl count_of
    mov w22, w0                     ; lines of the warning
1:  ldr x0, [sp, #8]
    sub w1, w27, #50
    bl count_of
    mov w9, #15                     ; fifteen lines at most, and the warning is always among them
    sub w9, w9, w22
    cmp w0, w9
    csel w23, w9, w0, gt
    add w20, w23, w22
    add w20, w20, w20, lsl #3
    sub w19, w28, #61
    sub w19, w19, w20
    asr w19, w19, #1
    ldr x2, [sp]
    ADDW WK_CTEXT, #-1, w26, 0, w19, 0, #0, #9
    LDV w21, wg_n
    ldr x0, [sp, #8]
    sub w1, w27, #50
    add w2, w19, #17
    bl lines_of
    LDV w9, wg_n                    ; those that are too many go again
    add w21, w21, w23
    cmp w9, w21
    csel w21, w21, w9, hi
    STV w21, wg_n
    cbz w22, 3f
    ldr x0, [sp, #16]
    sub w1, w27, #50
    add w2, w23, w23, lsl #3
    add w2, w2, w19
    add w2, w2, #17
    bl lines_of
    MOV32 w10, 0xffccccff
    ADR x11, wg_buf
2:  LDV w9, wg_n
    cmp w21, w9
    b.hs 3f
    add x12, x11, x21, lsl #6
    str w10, [x12, #WG_COLOR]
    add w21, w21, #1
    b 2b
3:  add w19, w19, w20
    ldr w20, [sp, #32]
    cmp w20, #3
    mov w21, #150
    mov w9, #100
    csel w21, w9, w21, eq           ; how wide
    add w9, w21, #4
    mul w9, w9, w20
    sub w9, w9, #4
    sub w9, w27, w9
    mov w10, #2
    sdiv w23, w9, w10
    mov w22, #0
4:  ldr x9, [sp, #24]
    ldr x2, [x9, w22, uxtw #3]
    add w1, w22, #10
    ADDW WK_BUTTON, w1, w23, 0, w19, 41, w21, #20
    add w23, w23, w21
    add w23, w23, #4
    add w22, w22, #1
    cmp w22, w20
    b.lo 4b
    add sp, sp, #48
    END
a_ask:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    sub w0, w0, #10
    cmp w0, #2
    b.hi 1f
    str w0, [sp, #16]
    bl _ui_back
    ldr w0, [sp, #16]
    LDV x9, ask_fn
    blr x9
1:  ldp x29, x30, [sp], #32
    ret

; ---- a server offers its resource packs. world/server_packs.rs PackPrompt; srvpack.s has the packs. It comes over whatever is
; open, also while connecting, and goes when the question is gone. Escape is no
.set PK_RAW, 1<<20                          ; bytes of the server's own text; a longer one is left out
.zerofill __DATA,__bss,pk_no,4,2            ; the question that is shown, 0 = none
.zerofill __DATA,__bss,pk_done,4,2          ; answered, or gone: closing it says nothing
.zerofill __DATA,__bss,pk_label,2*8,3
.zerofill __DATA,__bss,pk_title,8,3
.zerofill __DATA,__bss,pk_body,4096,3
.zerofill __DATA,__bss,pk_raw,PK_RAW,4
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
.irp f, _srp_ask, _srp_answer, _rm_fail, _sb_comp, _sb_comp_free
.globl \f
.weak_definition \f
\f:
    mov x0, #0                      ; without srvpack.s, remote.s and score.s
    ret
.endr
.section __DATA,__data
.globl _srp_can_ask
.weak_definition _srp_can_ask
.p2align 2
_srp_can_ask: .long 0
.text
; pack_poll(): once a frame, before anything is drawn
pack_poll:
    ENTER
    mov x0, #0
    mov x1, #0
    mov x2, #0
    bl _srp_ask
    mov w19, w0
    bl _ui_top
    LDV w9, pk_no
    cbz w19, 3f
    cmp w9, w19
    b.eq 1f
    STV w19, pk_no                  ; new, or changed by another pack
    bl pack_read
    bl _ui_top
1:  cmp w0, #SC_PACKASK
    b.eq 9f
    STV wzr, pk_done
    mov w0, #SC_PACKASK
    bl _ui_show
    b 9f
3:  STV wzr, pk_no
    cmp w0, #SC_PACKASK
    b.ne 9f
    mov w9, #1
    STV w9, pk_done
    bl _ui_back
9:  LEAVE
; pack_read(): its texts
pack_read:
    ENTER SRQ_SIZE+16
    mov x0, sp
    ADR x1, pk_raw
    mov x2, #PK_RAW
    bl _srp_ask
    cbz w0, 9f
    ldr w19, [sp, #SRQ_REQUIRED]
    cbz w19, 1f
    TR x0, "multiplayer.requiredTexturePrompt.line1"
    STV x0, pk_title
    TR x20, "gui.proceed"
    TR x21, "menu.disconnect"
    bl room
    mov x22, x0
    CSTR x1, "\302\247e\302\247l"     ; yellow and bold; after \x the e would be a digit
    mov x2, #2048
    bl _strlcpy
    TR x1, "multiplayer.requiredTexturePrompt.line2"
    mov x0, x22
    mov x2, #2040
    bl _strlcat
    mov x0, x22
    CSTR x1, "\xc2\xa7r"
    mov x2, #2048
    bl _strlcat
    mov x0, x22
    bl taken
    b 2f
1:  TR x0, "multiplayer.texturePrompt.line1"
    STV x0, pk_title
    TR x20, "gui.yes"
    TR x21, "gui.no"
    TR x22, "multiplayer.texturePrompt.line2"
2:  ADR x9, pk_label
    stp x20, x21, [x9]
    ldr x1, [sp, #SRQ_LEN]
    sub x9, x1, #1
    cmp x9, #PK_RAW
    b.hs 3f                         ; none, or too long to be cut in the middle of a tag
    ADR x0, pk_raw
    mov w2, #CTK_TEXT
    bl _sb_comp
    mov x23, x0
    cbz x0, 3f
    ldr x9, [x0, #CT_TEXT]
    stp x22, x9, [sp, #SRQ_SIZE]
    TR x2, "multiplayer.texturePrompt.serverPrompt"
    ADR x0, pk_body
    mov x1, #4096
    add x3, sp, #SRQ_SIZE
    mov w4, #2
    bl _gui_fmt
    mov x0, x23
    bl _sb_comp_free
    b 9f
3:  ADR x0, pk_body
    mov x1, x22
    mov x2, #4096
    bl _strlcpy
9:  LEAVE
b_packask:
    LDV x0, pk_title
    ADR x1, pk_body
    mov x2, #0
    ADR x3, pk_label
    mov w4, #2
    b question
a_packask:                                  ; 10 yes, 11 no
    ENTER
    sub w19, w0, #10
    cmp w19, #1
    b.hi 9f
    mov w9, #1
    STV w9, pk_done
    bl _ui_back
    eor w0, w19, #1
    bl pack_say
9:  LEAVE
x_packask:                                  ; Escape is no. What closes everything answers nothing: the question comes back
    LDV w9, ui_closing
    LDV w10, pk_done
    orr w9, w9, w10
    cbz w9, 1f
    ret
1:  mov w0, #0
; pack_say(w0 1 yes, 0 no)
pack_say:
    ENTER
    STV wzr, pk_no
    bl _srp_answer
    cbz w0, 9f                      ; else the server wants it, and the player goes
    TR x0, "multiplayer.requiredTexturePrompt.disconnect"
    bl _rm_fail
9:  LEAVE

; ---- the book on a lectern. books.rs draw_book, book_click, book_follow_link; the menu has the book as its only slot
; and the page as its first number. A book in the hand (bookedit.inc) is read with the same functions
.set RD_LINES, 14
.set TW_BOOK, 0x10000               ; _text_wrap: as books break their lines
.zerofill __DATA,__bss,rd_hand,4,2          ; 1 = it is in the hand: rd_book
.zerofill __DATA,__bss,rd_text,8,3          ; cstr of chatlink.s, or 0
.zerofill __DATA,__bss,rd_count,4,2         ; pages
.zerofill __DATA,__bss,rd_page,4,2
.zerofill __DATA,__bss,rd_seen,4,2          ; the menu's page then
.zerofill __DATA,__bss,rd_n,4,2
.zerofill __DATA,__bss,rd_lines,RD_LINES*TL_SIZE,3
; read_page(): the page as the menu has it now
read_page:
    ENTER
    STV wzr, rd_n
    STV wzr, rd_count
    STV xzr, rd_text
    LDV w9, rd_hand
    cbz w9, 1f
    LDV w2, rd_page
    ADR x1, rd_book
    b 2f
1:  STV wzr, rd_page
    UI x9, UI_MENU
    cbz x9, 9f
    ldr w2, [x9, #MN_DATA]
    STV w2, rd_seen
    ldr x1, [x9, #MN_SLOTS+MS_STACK]
    cbz x1, 9f
2:  mov w0, #LQ_PAGE
    bl linkq
    cbz x0, 9f
    STV x0, rd_text
    STV w1, rd_count
    STV w2, rd_page
    ldrb w9, [x0]
    cbz w9, 9f
    mov w1, #114
    MOV32 w2, (TW_BOOK|RD_LINES)
    ADR x3, rd_lines
    bl _text_wrap
    STV w0, rd_n
9:  LEAVE
; read_left() -> w0 the book's left edge. Leaf
read_left:
    ADR x9, _gui
    ldr w0, [x9, #GU_W]
    sub w0, w0, #192
    asr w0, w0, #1
    ret
; read_turn() -> w0 2 when the mouse is on the button to the next page, 1 on that to the one before, else 0
read_turn:
    LDV w9, rd_page
    LDV w10, rd_count
    cmp w9, #0
    cset w0, gt
    add w9, w9, #1
    cmp w9, w10
    cset w1, lt
; turn_at(w0 1 = there is a page before, w1 1 = there is one behind) -> w0 the same
turn_at:
    stp x29, x30, [sp, #-32]!
    stp w0, w1, [sp, #16]
    bl read_left
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_MX]
    ldp w12, w13, [sp, #16]
    sub w10, w10, w0
    sub w11, w11, #159
    mov w0, #0
    cmp w11, #13
    b.hs 9f
    sub w9, w10, #43
    cmp w9, #23
    csel w0, w12, w0, lo
    sub w9, w10, #116
    cmp w9, #23
    lsl w13, w13, #1
    csel w0, w13, w0, lo
9:  ldp x29, x30, [sp], #32
    ret
; read_link() -> x0 const LK* of what the mouse is on, or 0. book_style_at
read_link:
    ENTER
    LDV x19, rd_text
    cbz x19, 9f
    bl read_left
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_MX]
    sub w10, w10, w0
    subs w10, w10, #36
    b.lt 9f
    subs w11, w11, #32
    b.lt 9f
    mov w12, #9
    udiv w11, w11, w12
    LDV w12, rd_n
    cmp w11, w12
    b.hs 9f
    scvtf s0, w10
    mov w12, #TL_SIZE
    ADR x0, rd_lines
    umaddl x0, w11, w12, x0
    bl _text_at
    cbz x0, 9f
    mov x3, x0
    mov x2, x19
    mov w0, #LQ_PAGEHIT
    bl linkq
    LEAVE
9:  mov x0, #0
    LEAVE
b_read:
    BEGIN
    LDV w9, rd_hand
    cbnz w9, 1f
    UI x9, UI_MENU                  ; the page may have been turned since
    cbz x9, 2f
    ldr w9, [x9, #MN_DATA]
    LDV w10, rd_seen
    cmp w9, w10
    b.eq 2f
    bl read_page
2:  UI w9, UI_FLAGS
    tst w9, #UF_NOBUILD
    b.ne 1f
    BTN 10, "gui.done", w26, -100, w24, 196, 98
    BTN 11, "lectern.take_book", w26, 2, w24, 196, 98
    END
1:  BTN 10, "gui.done", w26, -100, w24, 196, 200
    END
; book_back() -> w0 the book's left edge: the world behind it darker, and the book
book_back:
    ENTER
    bl shade
    bl read_left
    mov w19, w0
    CSTR x0, "gui/book"
    bl _gui_tex
    mov w1, w19
    mov w2, #2
    mov w3, #192
    mov w4, #192
    mov w5, #0
    mov w6, #0
    mov w7, #-1
    bl _gui_blit
    mov w0, w19
    LEAVE
; book_turns(w0 left, w1 read_turn, w2 1 = there is a page before, w3 1 = there is one behind): the page buttons
book_turns:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    cbz w3, 2f
    CSTR x0, "gui/sprites/widget/page_forward"
    CSTR x9, "gui/sprites/widget/page_forward_highlighted"
    cmp w20, #2
    csel x0, x9, x0, eq
    add w1, w19, #116
    bl 7f
2:  cbz w21, 3f
    CSTR x0, "gui/sprites/widget/page_backward"
    CSTR x9, "gui/sprites/widget/page_backward_highlighted"
    cmp w20, #1
    csel x0, x9, x0, eq
    add w1, w19, #43
    bl 7f
3:  LEAVE
7:  stp x29, x30, [sp, #-32]!       ; x0 sprite, w1 x
    str w1, [sp, #16]
    bl _gui_tex
    ldr w1, [sp, #16]
    mov w2, #159
    mov w3, #23
    mov w4, #13
    mov w5, #-1
    bl _gui_sprite
    ldp x29, x30, [sp], #32
    ret
; book_number(w0 left, w1 page from 0, w2 how many)
book_number:
    ENTER
    mov w19, w0
    mov w22, w2
    add w0, w1, #1
    bl num
    mov x23, x0
    cmp w22, #1
    csinc w0, w22, wzr, gt
    bl num
    mov x24, x0
    TR x0, "book.pageIndicator"
    mov x1, x23
    mov x2, x24
    bl fmt2
    mov x23, x0
    bl _text_width
    add w1, w19, #148
    sub w1, w1, w0
    mov x0, x23
    mov w2, #18
    mov w3, #0xff000000
    mov w4, #0
    bl _text_draw
    LEAVE
; book_rows(w0 left, x1 const TL*, w2 how many): the text of the page
book_rows:
    ENTER
    mov w19, w0
    mov x22, x1
    mov w20, w2
    mov w21, #0
4:  cmp w21, w20
    b.hs 5f
    mov x0, x22
    add w1, w19, #36
    add w2, w21, w21, lsl #3
    add w2, w2, #32
    mov w3, #0xff000000
    mov w4, #0
    bl _text_line
    add x22, x22, #TL_SIZE
    add w21, w21, #1
    b 4b
5:  LEAVE
h_read:
    ENTER
    bl book_back
    mov w19, w0
    bl read_turn
    mov w1, w0
    LDV w21, rd_page
    LDV w22, rd_count
    cmp w21, #0
    cset w2, ne
    add w9, w21, #1
    cmp w9, w22
    cset w3, lt
    mov w0, w19
    bl book_turns
    mov w0, w19
    mov w1, w21
    mov w2, w22
    bl book_number
    mov w0, w19
    ADR x1, rd_lines
    LDV w2, rd_n
    bl book_rows
    LEAVE
o_read:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl read_link
    ldp x29, x30, [sp], #16
    b link_tip
a_read:                                     ; 10 done, 11 take the book: the screen goes with it
    cmp w0, #11
    b.eq 1f
    b _ui_back
1:  stp x29, x30, [sp, #-16]!
    mov x1, #3
    bl read_button
    bl _ui_top
    ldp x29, x30, [sp], #16
    cmp w0, #SC_READ
    b.ne 2f
    b _ui_back
2:  ret
; read_button(x1 button): LecternMenu's 1 page back, 2 forward, 3 take the book, 100 + n
read_button:
    LDV w0, rd_hand
    cbnz w0, hand_turn
    mov w0, #UA_BUTTON
    b tell
k_read:                                     ; PageUp and PageDown
    BEGIN
    LDV w9, rd_page
    cmp w0, #VK_PGUP
    b.eq 1f
    cmp w0, #VK_PGDN
    mov w0, #0
    b.ne 9f
    LDV w10, rd_count
    add w9, w9, #1
    cmp w9, w10
    mov x1, #2
    b 2f
1:  mov x1, #1
2:  bl read_button
    mov w0, #1
9:  END
; read_click(): the left button on no widget
read_click:
    ENTER
    bl read_link
    cbz x0, 5f
    mov x19, x0
    ldr w20, [x19, #LK_CLICK]
    cbz w20, 5f
    cmp w20, #LKC_PAGE
    b.eq 2f
    cmp w20, #LKC_RUN               ; the screen goes with its menu before the command
    b.ne 1f
    bl _ui_back
1:  mov x0, x19
    bl follow
    b 9f
2:  ldr x0, [x19, #LK_CTEXT]        ; LecternScreen.forcePage
    bl _atoi
    LDV w9, rd_count
    subs w9, w9, #1
    csel w9, w9, wzr, gt
    subs w0, w0, #1
    csel w0, w0, wzr, gt
    cmp w0, w9
    csel w0, w0, w9, lt
    LDV w9, rd_page
    cmp w0, w9
    b.eq 9f
    add w1, w0, #100
    bl read_button
    b 9f
5:  bl read_turn
    cbz w0, 9f
    mov w1, w0
    bl read_button
9:  LEAVE
; _ui_reading() -> w0 1 while a lectern's book is open, also behind a question
FN _ui_reading
    ADR x9, st_ids
    LDV w10, st_depth
    mov w0, #0
1:  cbz w10, 2f
    sub w10, w10, #1
    ldr w11, [x9, w10, uxtw #2]
    cmp w11, #SC_READ
    b.ne 1b
    mov w0, #1
2:  ret

.include "bookedit.inc"

; ---- the sign editor. horizon-client/src/game/interface/sign_edit.rs, horizon-client-render/src/signs.rs
; What is written goes onto the sign at once; a server hears of it when the editor closes
.set SG_MAX, 384                    ; LINE_LIMIT
.set SG_BUF, SG_MAX*4+4
.zerofill __DATA,__bss,sg_lvl,8,3           ; LVL*, 0 = no editor
.zerofill __DATA,__bss,sg_pos,16,3          ; i32[3], u32 1 = the back
.zerofill __DATA,__bss,sg_line,4,2
.zerofill __DATA,__bss,sg_kind,4,2          ; 1 on a wall, 2 hanging
.zerofill __DATA,__bss,sg_te,TE_SIZE,3
.zerofill __DATA,__bss,sg_tewas,TE_SIZE,3
.zerofill __DATA,__bss,sg_buf,SG_BUF,3
.zerofill __DATA,__bss,sg_was,SG_BUF,3
.zerofill __DATA,__bss,sg_lines,4*SG_BUF,3
.zerofill __DATA,__bss,sg_tex,96,3          ; the picture's name
.comm _ent_g,256,4                          ; entity.s
.set SG_PLAYER, 240                         ; its G_PLAYER
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
.irp f, _lvl_be, _lvl_get, _be_sign_line, _be_sign_set, _rm_sign, _combat_block_reach, _hang_presets, _hang_variant, _snbt_comps, _maps_get, _maps_rgba, _maps_sprite, _maps_onframe, _maps_name, _name_comp
.globl \f
.weak_definition \f
\f:
.endr
    movi d0, #0                     ; without a world
    mov x0, #0
    ret
.globl _be_sign_style
.weak_definition _be_sign_style
_be_sign_style:
    mov w0, #15
    mov w1, #0
    mov w2, #0
    ret
.section __TEXT,__const
.p2align 2
sg_dyes:                                    ; signs.rs DYE_TEXT: DyeColor.getTextColor
    .long 0xFFFFFF, 0xFF681F, 0xFF00FF, 0x9AC0CD, 0xFFFF00, 0xBFFF00, 0xFF69B4, 0x808080
    .long 0xD3D3D3, 0x00FFFF, 0xA020F0, 0x0000FF, 0x8B4513, 0x00FF00, 0xFF0000, 0x000000
.text
; sign_be() -> x0 BE* or 0
sign_be:
    LDV x0, sg_lvl
    cbz x0, 1f
    ADR x9, sg_pos
    ldp w1, w2, [x9]
    ldr w3, [x9, #8]
    b _lvl_be
1:  ret
; sign_name(x0 LVL*, w1 x, w2 y, w3 z) -> x0 the block's name when it is a sign's, else 0; x1 where "_sign" starts
sign_name:
    ENTER 16
    bl _lvl_get
    mov w19, w0
    cbz w0, 8f
    mov w0, #SEC_STATES
    mov x1, sp
    bl _pack_sec
    cbz x0, 8f
    mov w9, #ST_SIZE
    umull x9, w19, w9
    add x10, x9, #ST_SIZE
    ldr x11, [sp]
    cmp x10, x11
    b.hi 8f
    add x0, x0, x9
    ldrh w19, [x0, #ST_BLOCK]
    mov w0, #SEC_BLOCKS
    mov x1, sp
    bl _pack_sec
    cbz x0, 8f
    mov w9, #SG_BLOCK
    umull x9, w19, w9
    add x10, x9, #SG_BLOCK
    ldr x11, [sp]
    cmp x10, x11
    b.hi 8f
    ldr w0, [x0, x9]                ; BK_NAME
    bl _pack_str
    cbz x0, 8f
    mov x19, x0
    bl _strlen
    subs x0, x0, #5
    b.ls 8f
    add x20, x19, x0
    mov x0, x20
    CSTR x1, "_sign"
    bl _strcmp
    cbnz w0, 8f
    mov x0, x19
    mov x1, x20
    LEAVE
8:  mov x0, #0
    LEAVE

; _ui_sign(LVL*, w1 x, w2 y, w3 z, w4 1 = the back) -> w0 1: opens the editor when a sign is there that has no wax.
; SignBlock.openTextEdit, ClientPacketListener.handleOpenSignEditor
FN _ui_sign
    ENTER 32
    mov x19, x0
    stp w1, w2, [sp]
    stp w3, w4, [sp, #8]
    bl sign_name
    cbz x0, 9f
    mov x20, x0
    mov x21, x1
    mov x0, x19
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    bl _lvl_be
    mov x22, x0
    cbz x0, 1f
    ldr w1, [sp, #12]
    bl _be_sign_style
    cbnz w2, 8f
1:  bl _ui_top
    cmp w0, #SC_SIGN                ; the one that is open closes first
    b.ne 2f
    bl _ui_back
2:  STV x19, sg_lvl
    ADR x9, sg_pos
    ldp x10, x11, [sp]
    stp x10, x11, [x9]
    STV wzr, sg_line
    ; minecraft:<wood>[_wall][_hanging]_sign -> gui/signs/<wood> or gui/hanging_signs/<wood>
    mov w23, #0
    mov x0, x20
    mov w1, #':'
    bl _strchr
    cmp x0, #0
    csinc x20, x20, x0, eq
    sub x24, x21, x20               ; how much of it is the wood
    cmp x24, #8
    b.lo 3f
    sub x0, x21, #8
    CSTR x1, "_hanging"
    mov x2, #8
    bl _strncmp
    cbnz w0, 3f
    mov w23, #2
    sub x21, x21, #8
    sub x24, x24, #8
3:  cmp x24, #5
    b.lo 4f
    sub x0, x21, #5
    CSTR x1, "_wall"
    mov x2, #5
    bl _strncmp
    cbnz w0, 4f
    orr w23, w23, #1
    sub x24, x24, #5
4:  STV w23, sg_kind
    CSTR x9, "gui/signs/"
    CSTR x10, "gui/hanging_signs/"
    tst w23, #2
    csel x1, x9, x10, eq
    ADR x0, sg_tex
    mov x2, #96
    bl _strlcpy
    add x9, x24, x0                 ; the name's length with its end
    add x9, x9, #1
    mov w10, #96
    cmp x9, x10
    csel x2, x9, x10, lo
    ADR x0, sg_tex
    mov x1, x20
    bl _strlcat
    ; the texts it has
    mov w24, #0
    ADR x23, sg_lines
5:  CSTR x0, ""
    cbz x22, 6f
    mov x0, x22
    ldr w1, [sp, #12]
    mov w2, w24
    bl _be_sign_line
6:  mov x1, x0
    mov x0, x23
    mov x2, #SG_BUF
    cbz x1, 7f
    bl _strlcpy
7:  add x23, x23, #SG_BUF
    add w24, w24, #1
    cmp w24, #4
    b.lo 5b
    ADR x0, sg_te
    ADR x1, sg_buf
    mov w2, #SG_MAX
    mov w3, #0
    mov w4, #0
    mov w5, #90
    mov w6, #9
    mov w7, #0
    bl _textedit_init
    bl sign_load
    mov w0, #SC_SIGN
    bl _ui_show
    mov w0, #1
    LEAVE
8:  mov w0, #0
9:  LEAVE

; sign_text(w0 line) -> x0 where it is. Leaf
sign_text:
    ADR x9, sg_lines
    mov w10, #SG_BUF
    umaddl x0, w0, w10, x9
    ret
; sign_size() -> w0 the widest line, w1 height of a line, w2 y of the first. SignBlockEntity.getMaxTextLineWidth. Leaf
sign_size:
    LDV w9, sg_kind
    tst w9, #2
    mov w9, #60
    mov w10, #90
    csel w0, w9, w10, ne
    mov w9, #9
    mov w10, #10
    csel w1, w9, w10, ne
    mov w9, #125-18
    mov w10, #90-20
    csel w2, w9, w10, ne
    ret
sign_load:
    BEGIN
    LDV w0, sg_line
    bl sign_text
    mov x1, x0
    ADR x0, sg_te
    bl _textedit_set
    END
; sign_line(w0 how many further down, of 4): what the line says is on the sign already
sign_line:
    LDV w9, sg_line
    add w9, w9, w0
    and w9, w9, #3
    STV w9, sg_line
    b sign_load
; sign_hold(): the field as it is, for sign_keep
sign_hold:
    BEGIN
    ADR x0, sg_tewas
    ADR x1, sg_te
    mov x2, #TE_SIZE
    bl _memcpy
    ADR x0, sg_was
    ADR x1, sg_buf
    mov x2, #SG_BUF
    bl _memcpy
    END
; sign_keep(): what the field has now goes onto the sign, or when it is too wide everything is as sign_hold had it
sign_keep:
    ENTER
    ADR x0, sg_buf
    bl _text_width
    mov w19, w0
    bl sign_size
    cmp w19, w0
    b.gt 5f
    LDV w0, sg_line
    bl sign_text
    mov x19, x0
    ADR x1, sg_buf
    bl _strcmp
    cbz w0, 9f
    mov x0, x19
    ADR x1, sg_buf
    mov x2, #SG_BUF
    bl _strlcpy
    bl sign_be
    cbz x0, 9f
    ADR x9, sg_pos
    ldr w1, [x9, #12]
    LDV w2, sg_line
    ADR x3, sg_buf
    bl _be_sign_set
    b 9f
5:  ADR x0, sg_te
    ADR x1, sg_tewas
    mov x2, #TE_SIZE
    bl _memcpy
    ADR x0, sg_buf
    ADR x1, sg_was
    mov x2, #SG_BUF
    bl _memcpy
9:  LEAVE
; sign_char(w0 code point)
sign_char:
    ENTER
    mov w19, w0
    bl sign_hold
    ADR x0, sg_te
    mov w1, w19
    bl _textedit_char
    bl sign_keep
    LEAVE
k_sign:                                     ; (w0 key, w1 MOD_*)
    ENTER
    mov w19, w0
    mov w20, w1
    mov w0, #3
    cmp w19, #VK_UP
    b.eq 1f
    mov w0, #1
    cmp w19, #VK_DOWN
    b.eq 1f
    cmp w19, #VK_RETURN
    b.eq 1f
    cmp w19, #VK_ENTER
    b.eq 1f
    mov w0, #1
    cmp w19, #VK_TAB
    b.eq 9f
    bl sign_hold
    ADR x0, sg_te
    mov w1, w19
    mov w2, w20
    bl _textedit_key
    cmp w0, #2
    b.ne 9f
    bl sign_keep
    b 2f
1:  bl sign_line
2:  mov w0, #1
9:  LEAVE
; sign_x(cstr) -> w0 where a line starts. Keeps no more than a call does
sign_x:
    BEGIN
    bl _text_width
    ADR x9, _gui
    ldr w9, [x9, #GU_W]
    lsr w9, w9, #1
    sub w0, w9, w0, lsr #1
    END
; sign_click(): the left button beside Done: on a line it goes there
sign_click:
    ENTER
    bl sign_size
    mov w19, w0
    ADR x9, _gui
    ldr w10, [x9, #GU_W]
    ldp w20, w11, [x9, #GU_MX]
    lsr w10, w10, #1
    sub w10, w10, w19, lsr #1
    sub w10, w20, w10
    cmp w10, w19
    b.hs 9f
    subs w11, w11, w2
    b.lt 9f
    udiv w11, w11, w1
    cmp w11, #4
    b.hs 9f
    LDV w9, sg_line
    subs w0, w11, w9
    b.eq 1f
    bl sign_line
1:  ADR x0, sg_buf
    bl sign_x
    mov w1, w0
    ADR x0, sg_te
    mov w2, #0
    add w3, w19, #1
    bl _textedit_place
    ADR x0, sg_te
    mov w1, w20
    LDV w2, ui_mods
    and w2, w2, #MOD_SHIFT
    bl _textedit_click
9:  LEAVE
; sign_tick(): AbstractSignEditScreen.tick: it closes when the sign is gone, or more than 4 blocks out of reach
sign_tick:
    ENTER
    LDV x0, sg_lvl
    cbz x0, 8f
    ADR x19, sg_pos
    ldp w1, w2, [x19]
    ldr w3, [x19, #8]
    bl sign_name
    cbz x0, 8f
    GOT x9, _ent_g
    ldr x20, [x9, #SG_PLAYER]
    cbz x20, 9f
    mov x0, x20
    bl _combat_block_reach
    fmov d1, #4.0
    fadd d7, d0, d1
    ldp d0, d1, [x20, #PL_POS]
    ldr d2, [x20, #PL_POS+16]
    ldr s3, [x20, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    ldp w9, w10, [x19]              ; from the eye to the block's box
    ldr w11, [x19, #8]
    fmov d6, #1.0
    movi d5, #0
.irp n, 0, 1, 2
    .if \n == 0
    scvtf d3, w9
    .elseif \n == 1
    scvtf d3, w10
    .else
    scvtf d3, w11
    .endif
    fadd d4, d3, d6
    fmaxnm d3, d3, d\n
    fminnm d3, d3, d4
    fsub d3, d\n, d3
    fmadd d5, d3, d3, d5
.endr
    fmul d7, d7, d7
    fcmp d5, d7
    b.lt 9f
8:  bl _ui_back
9:  LEAVE
b_sign:
    BEGIN
    lsr w25, w28, #2
    BTN 10, "gui.done", w26, -100, w25, 144, 200
    END
a_sign:                                     ; 10 done
    cmp w0, #10
    b.eq _ui_back
    ret
x_sign:                                     ; AbstractSignEditScreen.removed
    ENTER 32
    LDV x9, sg_lvl
    cbz x9, 9f
    STV xzr, sg_lvl
    mov w19, #0
1:  mov w0, w19
    bl sign_text
    str x0, [sp, w19, uxtw #3]
    add w19, w19, #1
    cmp w19, #4
    b.lo 1b
    ADR x0, sg_pos
    ldr w9, [x0, #12]
    mov x1, sp
    eor w2, w9, #1
    bl _rm_sign
9:  LEAVE
h_sign:
    ENTER 16
    bl shade
    TR x19, "sign.edit"
    LDV w20, sg_kind
    tbz w20, #1, 1f
    TR x19, "hanging_sign.edit"
1:  ADR x21, _gui
    ldr w22, [x21, #GU_W]
    mov x0, x19
    lsr w1, w22, #1
    mov w2, #40
    mov w3, #-1
    mov w4, #TF_SHADOW
    bl _text_center
    ADR x0, sg_tex
    bl _gui_texd
    ucvtf s0, w22
    fmov s1, #0.5
    fmul s0, s0, s1
    movi d4, #0
    movi d5, #0
    mov w1, #-1
    tbz w20, #1, 2f
    fmov s6, #16.0                  ; HangingSignEditScreen: 4.5 times as large, 13 above the text's middle
    fmov s7, #16.0
    mov w9, #72
    ucvtf s2, w9
    fmov s3, s2
    mov w9, #36
    ucvtf s1, w9
    fsub s0, s0, s1
    mov w9, #125-13-36
    ucvtf s1, w9
    b 3f
2:  fmov s6, #24.0                  ; SignEditScreen: 3.9 times, 27 below; on a wall it has no post
    fmov s7, #26.0
    fmov s16, #12.0
    tst w20, #1
    fcsel s7, s16, s7, ne
    MOV32 w9, 0x4079999a            ; 3.9
    fmov s17, w9
    fmul s2, s6, s17
    fmul s3, s7, s17
    fmsub s0, s16, s17, s0
    fmov s18, #13.0
    mov w9, #117
    ucvtf s1, w9
    fmsub s1, s18, s17, s1
3:  bl _gui_part
    ; its color: AbstractSignRenderer.getDarkColor, or as bright as it is when it glows
    bl sign_be
    mov w9, #15
    mov w10, #0
    cbz x0, 4f
    ADR x9, sg_pos
    ldr w1, [x9, #12]
    bl _be_sign_style
    and w9, w0, #15
    mov w10, w1
4:  ADR x11, sg_dyes
    ldr w11, [x11, w9, uxtw #2]
    mov w23, #0xff000000
    mov w12, #0
5:  lsr w13, w11, w12
    and w13, w13, #0xff
    cbnz w10, 6f
    lsl w13, w13, #1                ; trunc(c * 0.4)
    mov w14, #5
    udiv w13, w13, w14
6:  mov w14, #16                    ; 0xRRGGBB -> 0xAABBGGRR
    sub w14, w14, w12
    lsl w13, w13, w14
    orr w23, w23, w13
    add w12, w12, #8
    cmp w12, #24
    b.lo 5b
    bl sign_size
    mov w24, w1
    mov w25, w2
    mov w19, #0
7:  LDV w9, sg_line
    cmp w9, w19
    ADR x26, sg_buf
    b.eq 71f
    mov w0, w19
    bl sign_text
    mov x26, x0
71: mov x0, x26
    bl sign_x
    mov w27, w0
    mov w1, w0
    mov x0, x26
    mov w2, w25
    mov w3, w23
    mov w4, #0
    bl _text_draw
    LDV w9, sg_line
    cmp w9, w19
    b.ne 8f
    ; selection and caret
    ADR x20, sg_te
    ldr w0, [x20, #TE_CUR]
    bl sign_upto
    add w28, w27, w0
    ldp w9, w0, [x20, #TE_CUR]
    cmp w9, w0
    b.eq 72f
    bl sign_upto
    add w9, w27, w0
    cmp w9, w28
    csel w10, w9, w28, lt
    csel w11, w28, w9, lt
    scvtf s0, w10
    scvtf s2, w11
    scvtf s1, w25
    add w12, w25, w24
    scvtf s3, w12
    movi d4, #0
    movi d5, #0
    movi d6, #0
    movi d7, #0
    mov w0, #-1
    MOV32 w1, (HL_INVERT|HL_SOLID)
    bl _gui_quad
72: mov w0, w28                     ; an input method composes there
    mov w1, w25
    mov w2, w24
    bl _ime_caret
    ldr x9, [x21, #GU_NOW]
    ldr x10, [x20, #TE_SINCE]
    subs x9, x9, x10
    csel x9, x9, xzr, hs
    MOV32 w10, 300000000
    udiv x9, x9, x10
    tbnz w9, #0, 8f
    mov w0, w28
    mov w1, w25
    mov w2, #1
    mov w3, w24
    mov w4, w23
    bl _gui_fill
8:  add w25, w25, w24
    add w19, w19, #1
    cmp w19, #4
    b.lo 7b
    LEAVE
; sign_upto(w0 bytes) -> w0 width of the field's text up to there
sign_upto:
    ENTER
    ADR x19, sg_buf
    add x19, x19, w0, uxtw
    ldrb w20, [x19]
    strb wzr, [x19]
    ADR x0, sg_buf
    bl _text_width
    strb w20, [x19]
    LEAVE

; sugg(w0 SG_*, ...): suggest.s, 0 without it
sugg:
    LDV x9, _ui_sugg
    cbz x9, 1f
    br x9
1:  mov w0, #0
    ret
.globl _ui_side
.zerofill __DATA,__common,_ui_side,8,3
.globl _ui_over, _ui_ride
.zerofill __DATA,__common,_ui_over,8,3 ; fn(): overlay.s's pictures over the whole screen, or 0
.zerofill __DATA,__common,_ui_ride,8,3 ; const VR* of vehicle.s: what the player rides, or 0
.globl _ui_sugg
.zerofill __DATA,__common,_ui_sugg,8,3
k_chat:
    ENTER
    cmp w0, #VK_RETURN
    b.eq 1f
    cmp w0, #VK_ENTER
    b.eq 1f
    cmp w0, #VK_UP
    b.eq 2f
    cmp w0, #VK_DOWN
    b.eq 3f
    ADR x9, ch_geo
    ldr w9, [x9, #CG_PAGE]
    sub w9, w9, #1
    cmp w0, #VK_PGUP
    b.eq 4f
    neg w9, w9
    cmp w0, #VK_PGDN
    b.eq 4f
    mov w0, #0
    LEAVE
4:  mov w0, w9
    bl chat_by
    b 9f
2:  mov w0, #-1
    bl chat_recall
    b 9f
3:  mov w0, #1
    bl chat_recall
    b 9f
1:  bl send
9:  mov w0, #1
    LEAVE
; chat_recall(w0 -1 older, 1 newer). ChatScreen.moveInHistory
chat_recall:
    ENTER
    LDV w19, ch_pos
    LDV w20, ch_ns
    add w21, w19, w0
    cmp w21, #0
    csel w21, wzr, w21, lt
    cmp w21, w20
    csel w21, w20, w21, gt
    cmp w21, w19
    b.eq 9f
    STV w21, ch_pos
    cmp w19, w20
    b.ne 1f
    ADR x9, te_chat
    ldr x1, [x9, #TE_BUF]
    ADR x0, ch_draft
    mov x2, #SENT_SIZE
    bl _strlcpy
1:  ADR x1, ch_draft
    cmp w21, w20
    b.eq 2f
    mov w9, #SENT_SIZE
    ADR x10, ch_sent
    umaddl x1, w21, w9, x10
2:  ADR x0, te_chat
    bl _textedit_set
    cmp w21, w20
    mov w0, #SG_RECALL
    mov w9, #SG_EDITED
    csel w0, w0, w9, ne
    bl sugg
9:  LEAVE
; send(): the typed text without spare spaces goes to the game, and the screen closes
send:
    ENTER
    bl room
    mov x19, x0
    mov x10, x19
    mov w12, #0                     ; 1 = a space is due
    ADR x9, te_chat
    ldr x9, [x9, #TE_BUF]
1:  ldrb w11, [x9], #1
    cbz w11, 3f
    cmp w11, #' '
    b.ne 2f
    mov w12, #1
    b 1b
2:  cmp x10, x19
    ccmp w12, #0, #4, ne
    b.eq 21f
    mov w12, #' '
    strb w12, [x10], #1
21: mov w12, #0
    strb w11, [x10], #1
    b 1b
3:  strb wzr, [x10]
    mov x0, x19
    bl taken
    ldrb w9, [x19]
    cbz w9, 8f
    LDV w20, ch_ns                  ; remember it, unless it is the last one again
    ADR x21, ch_sent
    mov w22, #SENT_SIZE
    cbz w20, 5f
    sub w9, w20, #1
    umaddl x0, w9, w22, x21
    mov x1, x19
    bl _strcmp
    cbz w0, 7f
    cmp w20, #100
    b.lo 5f
    mov x0, x21
    add x1, x21, #SENT_SIZE
    MOV32 w2, 99*SENT_SIZE
    bl _memmove
    mov w20, #99
5:  umaddl x0, w20, w22, x21
    mov x1, x19
    mov x2, #SENT_SIZE
    bl _strlcpy
    add w20, w20, #1
    STV w20, ch_ns
7:  ADR x0, ch_draft                ; closing builds the next screen over this text
    mov x1, x19
    mov x2, #SENT_SIZE
    bl _strlcpy
    bl sent
    ADR x1, ch_draft
    ACT UA_CHAT
    LEAVE
8:  bl sent
    LEAVE

; ---------------------------------------------------------------- the HUD
; hud_layout.rs and hud_overlays.rs. Not there: mounts, spectator menu, scoreboard, player list, subtitles,
; vignette and the other whole-screen pictures.

.set BB_ID, 0                       ; i64
.set BB_FROM, 8                     ; f32
.set BB_TO, 12                      ; f32
.set BB_SET, 16                     ; u64 ns
.set BB_COLOR, 24                   ; u32
.set BB_OVER, 28                    ; u32
.set BB_NAME, 32
.set BB_SIZE, 288
.set MAX_BOSS, 16

.zerofill __DATA,__bss,hu_last,4,2          ; health of the last frame, rounded up
.zerofill __DATA,__bss,hu_shown,4,2         ; the health blinking hearts show
.zerofill __DATA,__bss,hu_changed,8,3       ; ms
.zerofill __DATA,__bss,hu_blink,8,3         ; i64 tick it stops
.zerofill __DATA,__bss,hu_bubble,4,2
.zerofill __DATA,__bss,hu_regen,4,2         ; effect ids, -1 before the pack is there
.zerofill __DATA,__bss,hu_poison,4,2
.zerofill __DATA,__bss,hu_wither,4,2
.zerofill __DATA,__bss,hu_hunger,4,2
.zerofill __DATA,__bss,hu_back,4,2          ; color behind texts
.zerofill __DATA,__bss,hu_random,32,4
.zerofill __DATA,__bss,ti_title,1024,3
.zerofill __DATA,__bss,ti_sub,1024,3
.zerofill __DATA,__bss,ti_action,1024,3
.zerofill __DATA,__bss,ti_time,4,2
.zerofill __DATA,__bss,ti_in,4,2
.zerofill __DATA,__bss,ti_stay,4,2
.zerofill __DATA,__bss,ti_out,4,2
.zerofill __DATA,__bss,ti_atime,4,2
.zerofill __DATA,__bss,he_item,4,2          ; the held item whose name shows, + 1
.zerofill __DATA,__bss,he_timer,4,2
.zerofill __DATA,__bss,he_name,512,3
.zerofill __DATA,__bss,he_shown,600,3       ; with color
.zerofill __DATA,__bss,bb_n,4,2
.zerofill __DATA,__bss,bb_all,MAX_BOSS*BB_SIZE,4

.section __DATA,__data
.p2align 3
.macro HEART4 p
    PSTR "gui/sprites/hud/heart/\p\()full"
    PSTR "gui/sprites/hud/heart/\p\()full_blinking"
    PSTR "gui/sprites/hud/heart/\p\()half"
    PSTR "gui/sprites/hud/heart/\p\()half_blinking"
.endm
.macro HEART2 p
    PSTR "gui/sprites/hud/heart/container\p"
    PSTR "gui/sprites/hud/heart/container\p\()_blinking"
.endm
hearts:                             ; [kind][hardcore][half][blinking]
    HEART2 ""
    HEART2 ""
    HEART2 "_hardcore"
    HEART2 "_hardcore"
    HEART4 ""
    HEART4 "hardcore_"
    HEART4 "poisoned_"
    HEART4 "poisoned_hardcore_"
    HEART4 "withered_"
    HEART4 "withered_hardcore_"
    HEART4 "frozen_"
    HEART4 "frozen_hardcore_"
    HEART4 "absorbing_"
    HEART4 "absorbing_hardcore_"
foods:
    PSTR "gui/sprites/hud/food_empty"
    PSTR "gui/sprites/hud/food_half"
    PSTR "gui/sprites/hud/food_full"
    PSTR "gui/sprites/hud/food_empty_hunger"
    PSTR "gui/sprites/hud/food_half_hunger"
    PSTR "gui/sprites/hud/food_full_hunger"
boss_colors:
    PSTR "gui/sprites/boss_bar/pink"
    PSTR "gui/sprites/boss_bar/blue"
    PSTR "gui/sprites/boss_bar/red"
    PSTR "gui/sprites/boss_bar/green"
    PSTR "gui/sprites/boss_bar/yellow"
    PSTR "gui/sprites/boss_bar/purple"
    PSTR "gui/sprites/boss_bar/white"
boss_overs:
    .quad 0
    PSTR "gui/sprites/boss_bar/notched_6"
    PSTR "gui/sprites/boss_bar/notched_10"
    PSTR "gui/sprites/boss_bar/notched_12"
    PSTR "gui/sprites/boss_bar/notched_20"
kb_names:                           ; in KB_ order
    PSTR "key_key.inventory"
    PSTR "key_key.drop"
    PSTR "key_key.swapOffhand"
    PSTR "key_key.chat"
    PSTR "key_key.hotbar.1"
    PSTR "key_key.hotbar.2"
    PSTR "key_key.hotbar.3"
    PSTR "key_key.hotbar.4"
    PSTR "key_key.hotbar.5"
    PSTR "key_key.hotbar.6"
    PSTR "key_key.hotbar.7"
    PSTR "key_key.hotbar.8"
    PSTR "key_key.hotbar.9"
    PSTR "key_key.repeatRecipeOrTrade"
    PSTR "key_key.advancements"
.text

; hud_open(): option numbers and first values
hud_open:
    ENTER
    ADR x19, kb_names
    ADR x20, kb
    mov w21, #15
1:  ldr x0, [x19], #8
    bl _opt_find
    str w0, [x20], #4
    subs w21, w21, #1
    b.ne 1b
    CSTR x0, "advancedItemTooltips"
    bl _opt_find
    STV w0, opt_adv
    mov w9, #-1
    STV w9, hu_regen
    mov w9, #10
    STV w9, ti_in
    mov w9, #70
    STV w9, ti_stay
    mov w9, #20
    STV w9, ti_out
    LEAVE

; SPR "name", w, h: that HUD sprite at w1, w2
.macro SPR name, w, h
    CSTR x0, "gui/sprites/hud/\name"
    mov w3, #\w
    mov w4, #\h
    bl spr
.endm
; spr(cstr literal, w1 x, w2 y, w3 w, w4 h)
spr:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    stp w3, w4, [sp, #24]
    bl _gui_tex
    ldp w1, w2, [sp, #16]
    ldp w3, w4, [sp, #24]
    mov w5, #-1
    bl _gui_sprite
    ldp x29, x30, [sp], #32
    ret
; part(cstr literal, w1 x, w2 y, w3 w, w4 h, w5 u, w6 v): a piece of a sprite
part:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    stp w3, w4, [sp, #24]
    stp w5, w6, [sp, #32]
    bl _gui_tex
    ldp w1, w2, [sp, #16]
    ldp w3, w4, [sp, #24]
    ldp w5, w6, [sp, #32]
    mov w7, #-1
    bl _gui_blit
    ldp x29, x30, [sp], #48
    ret
; inverted(cstr literal, w1 x, w2 y, w3 w, w4 h): from its top left, against what is behind it
inverted:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    stp w3, w4, [sp, #24]
    bl _gui_tex
    ldrh w9, [x0, #SR_W]
    cbz w9, 1f
    ldp w1, w2, [sp, #16]
    ldp w3, w4, [sp, #24]
    movi d4, #0
    movi d5, #0
    scvtf s6, w3
    scvtf s7, w4
    bl _gui_uv
    ldrh w9, [x0]
    ldrh w10, [x0, #2]
    scvtf s0, w1
    scvtf s1, w2
    add w1, w1, w3
    add w2, w2, w4
    scvtf s2, w1
    scvtf s3, w2
    ucvtf s4, w9
    ucvtf s5, w10
    fadd s6, s6, s4
    fadd s7, s7, s5
    mov w0, #-1
    MOV32 w1, 0xc0000               ; HL_GUI|HL_INVERT
    bl _gui_quad
1:  ldp x29, x30, [sp], #32
    ret
; backed(cstr, w1 x, w2 y, w3 color): text on the background the options ask for. text_with_backdrop
backed:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    LDV w9, hu_back
    lsr w9, w9, #24
    lsr w10, w22, #24
    mul w9, w9, w10
    mov w10, #255
    udiv w9, w9, w10
    cbz w9, 1f
    lsl w23, w9, #24
    mov x0, x19
    bl _text_width
    add w2, w0, #4
    sub w0, w20, #2
    sub w1, w21, #2
    mov w3, #13
    mov w4, w23
    bl _gui_fill
1:  mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w4, #TF_SHADOW
    bl _text_draw
    LEAVE

; _gui_own, as in ui.inc
.set GO_HELD, 0
.set GO_CAST, 8
.set GO_USED, 16
.set GO_LEFT, 24
.set GO_DUR, 28
.set GO_SIZE, 32
.comm _gui_own, GO_SIZE, 3
; own_items(): gui.s hears what the player does with their stacks, for the pictures in the slots. item_draw.rs player_owner,
; items/fishing.rs cast_rod
.zerofill __DATA,__bss,oi_rod,4,2           ; id of the fishing rod + 1
.zerofill __DATA,__bss,oi_last,4,2          ; ticks left a picture ago
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.globl _fish_of
.weak_definition _fish_of
_fish_of:                           ; fishing.s
    mov x0, #0
    ret
.section __DATA,__fallback
.p2align 2
    .long 0
.globl _xpl_player_id
.weak_definition _xpl_player_id
_xpl_player_id: .long 0x7fffffff    ; explode.s
.text
own_items:
    ENTER
    ADR x20, _gui_own
    stp xzr, xzr, [x20, #GO_HELD]
    str xzr, [x20, #GO_USED]
    UI x19, UI_INV
    cbz x19, 9f
    ldr w9, [x19, #IV_SELECTED]
    add x21, x19, x9, lsl #5
    add x22, x19, #40*SK_SIZE       ; the other hand
    str x21, [x20, #GO_HELD]
    LDV w23, oi_rod
    cbnz w23, 1f
    CSTR x0, "minecraft:fishing_rod"
    bl _item_find
    add w23, w0, #1
    STV w23, oi_rod
1:  sub w23, w23, #1
    ldr w9, [x21, #SK_ITEM]
    ldr w10, [x21, #SK_COUNT]
    cmp w10, #0
    ccmp w9, w23, #0, gt
    csel x24, x21, x22, eq          ; the held rod, else what the other hand has
    ldr w9, [x24, #SK_ITEM]
    cmp w9, w23
    b.ne 2f
    ADR x9, _xpl_player_id
    ldr w0, [x9]
    bl _fish_of
    cbz x0, 2f
    str x24, [x20, #GO_CAST]
2:  UI x23, UI_VIT
    cbz x23, 9f
    ldr w9, [x23, #VT_USETICKS]
    LDV w10, oi_last
    STV w9, oi_last
    cmp w9, w10
    b.le 3f
    add w10, w9, #3                 ; how long it is: up to the next multiple of 4, as in _hand_tick of entmodel.s
    and w10, w10, #~3
    str w10, [x20, #GO_DUR]
3:  cmp w9, #0
    b.le 9f
    str w9, [x20, #GO_LEFT]
    ldr w10, [x23, #VT_USEHAND]
    cmp w10, #0
    csel x9, x21, x22, eq
    str x9, [x20, #GO_USED]
9:  LEAVE

; _ui_hud(): everything over the world, before _ui_draw
FN _ui_hud
    ENTER
    bl own_items
    STV xzr, ui_tp
    LDV x9, _ui_over                ; overlay.s: what lies over the whole screen, with the HUD hidden too
    cbz x9, 6f
    blr x9
6:  UI w25, UI_FLAGS
    tbnz w25, #8, 9f
    ADR x0, ow_bgchat
    bl ow_get
    mov w19, #0
    cbnz w0, 1f
    ADR x0, ow_textbg
    bl optf
    bl as8
    lsl w19, w0, #24
1:  STV w19, hu_back
    bl hud_cross
    bl hud_ctx
    tbnz w25, #2, 31f               ; spectators have neither
    bl hud_bar
    bl hud_ride
31: mov w0, #1                      ; but all see the locator bar
    bl hud_loc
    tst w25, #6
    b.ne 3f
    bl hud_exp
    bl hud_life
3:  mov w0, #2
    bl hud_loc
    bl hud_effects
    bl hud_boss
    tbnz w25, #2, 4f                ; no held item's name either
    bl hud_name
4:  bl hud_sleep
    bl hud_action
    bl hud_title
    LDV x9, _ui_side                ; tablist.s: the scoreboard's sidebar
    cbz x9, 5f
    blr x9
5:  bl _ui_top
    cmp w0, #SC_CHAT
    b.eq 9f
    mov w0, #0
    bl chat_draw
9:  LEAVE

; hud_saving(): Hud.tickAutosaveIndicator, extractSavingIndicator (hud_overlays.rs SavingIndicator). The game sets
; _ui_saving while its save in the background is under way
.globl _ui_saving
.zerofill __DATA,__common,_ui_saving,4,2
.zerofill __DATA,__bss,sv_tick,4,2
.zerofill __DATA,__bss,sv_fade,8,3          ; f32 a tick ago, now
hud_saving:
    ENTER
    UI w9, UI_TICK
    LDV w10, sv_tick
    STV w9, sv_tick
    subs w9, w9, w10
    mov w10, #40
    csel w9, w9, w10, hs
    cmp w9, w10
    csel w9, w9, w10, lo
    LDV w11, _ui_saving
    cmp w11, #0
    cset w11, ne
    scvtf s3, w11
    MOV32 w10, 0x3e4ccccd           ; 0.2
    fmov s4, w10
    ADR x12, sv_fade
    ldp s0, s1, [x12]
1:  cbz w9, 2f
    fmov s0, s1
    fsub s2, s3, s1
    fmadd s1, s2, s4, s1
    sub w9, w9, #1
    b 1b
2:  stp s0, s1, [x12]
    UI s2, UI_PART
    fsub s1, s1, s0
    fmadd s0, s1, s2, s0
    fmov s1, #1.0
    fmin s0, s0, s1
    mov w9, #255
    scvtf s1, w9
    fmul s0, s0, s1
    fcvtms w19, s0
    cmp w19, #0
    b.le 9f
    ADR x0, ow_autosave
    bl ow_get
    cbz w0, 9f
    TR x20, "menu.savingLevel"
    mov x0, x20
    bl _text_width
    ADR x9, _gui
    ldp w1, w2, [x9, #GU_W]
    sub w1, w1, w0
    sub w1, w1, #5
    sub w2, w2, #14
    mov w3, #0xffffff
    orr w3, w3, w19, lsl #24
    mov x0, x20
    bl backed
9:  LEAVE

; hud_sleep(): Hud.extractSleepOverlay, the dark of somebody asleep (horizon-client-render/src/hud_overlays.rs)
hud_sleep:
    ADR x9, _bg_sleep_timer
    ldr w9, [x9]
    cmp w9, #0
    b.gt 1f
    ret
1:  scvtf s0, w9
    mov w10, #100
    scvtf s1, w10
    fdiv s2, s0, s1
    fmov s3, #1.0
    fcmp s2, s3
    b.le 2f
    fsub s0, s0, s1                 ; clears within ten ticks
    fmov s4, #10.0
    fdiv s0, s0, s4
    fsub s2, s3, s0
2:  mov w10, #220
    scvtf s0, w10
    fmul s0, s0, s2
    fcvtzs w10, s0
    mov w4, #0x1020
    movk w4, #0x10, lsl #16
    orr w4, w4, w10, lsl #24
    ADR x9, _gui
    ldp w2, w3, [x9, #GU_W]
    mov w0, #0
    mov w1, #0
    b _gui_fill

; hud_cross(): Hud.extractCrosshair
hud_cross:
    ENTER
    UI w9, UI_FLAGS
    mov w10, #UF_THIRD|UF_NOCROSS
    tst w9, w10
    b.ne 9f
    ADR x9, _gui
    ldp w19, w20, [x9, #GU_W]
    sub w1, w19, #15
    asr w1, w1, #1
    sub w2, w20, #15
    asr w2, w2, #1
    CSTR x0, "gui/sprites/hud/crosshair"
    mov w3, #15
    mov w4, #15
    bl inverted
    ADR x0, ow_attack
    bl ow_get
    cmp w0, #1
    b.ne 9f
    lsr w19, w19, #1
    sub w19, w19, #8
    lsr w20, w20, #1
    add w20, w20, #9
    UI s8, UI_ATTACK
    fmov s1, #1.0
    fcmp s8, s1
    b.lt 1f
    UI s2, UI_ATKDELAY
    fmov s1, #5.0
    fcmp s2, s1
    b.le 9f
    UI w9, UI_FLAGS
    tbz w9, #6, 9f
    CSTR x0, "gui/sprites/hud/crosshair_attack_indicator_full"
    mov w1, w19
    mov w2, w20
    mov w3, #16
    mov w4, #16
    bl inverted
    b 9f
1:  CSTR x0, "gui/sprites/hud/crosshair_attack_indicator_background"
    mov w1, w19
    mov w2, w20
    mov w3, #16
    mov w4, #4
    bl inverted
    fmov s1, #17.0
    fmul s0, s8, s1
    fcvtzs w3, s0
    cmp w3, #0
    b.le 9f
    CSTR x0, "gui/sprites/hud/crosshair_attack_indicator_progress"
    mov w1, w19
    mov w2, w20
    mov w4, #4
    bl inverted
9:  LEAVE

; hud_bar(): Hud.extractItemHotbar
hud_bar:
    ENTER 16
    UI x19, UI_INV
    cbz x19, 9f
    ADR x9, _gui
    ldp w20, w21, [x9, #GU_W]
    lsr w20, w20, #1                ; middle
    sub w22, w20, #91
    mov w1, w22
    sub w2, w21, #22
    SPR "hotbar", 182, 22
    ldr w9, [x19, #IV_SELECTED]
    mov w10, #20
    madd w1, w9, w10, w22
    sub w1, w1, #1
    sub w2, w21, #23
    SPR "hotbar_selection", 24, 23
    ADR x0, ow_hand
    bl ow_get
    mov w23, w0                     ; 1 right handed: the off hand is on the left
    add x24, x19, #40*SK_SIZE
    EMPTY x24
    b.eq 2f
    sub w2, w21, #23
    cbz w23, 1f
    sub w1, w22, #29
    SPR "hotbar_offhand_left", 29, 24
    b 2f
1:  add w1, w20, #91
    SPR "hotbar_offhand_right", 29, 24
2:  mov w25, #0
3:  mov w0, w25
    mov w9, #20
    madd w1, w25, w9, w22
    add w1, w1, #3
    sub w2, w21, #19
    bl hud_item
    add w25, w25, #1
    cmp w25, #9
    b.lo 3b
    mov w0, #40
    sub w1, w22, #26
    add w9, w20, #101
    cmp w23, #0
    csel w1, w9, w1, eq
    sub w2, w21, #19
    bl hud_item
    ADR x0, ow_attack
    bl ow_get
    cmp w0, #2
    b.ne 9f
    UI s8, UI_ATTACK
    fmov s1, #1.0
    fcmp s8, s1
    b.ge 9f
    add w24, w20, #97
    sub w9, w20, #113
    cmp w23, #0
    csel w24, w9, w24, eq
    mov w1, w24
    sub w2, w21, #20
    SPR "hotbar_attack_indicator_background", 18, 18
    fmov s1, #19.0
    fmul s0, s8, s1
    fcvtzs w4, s0
    cmp w4, #0
    b.le 9f
    CSTR x0, "gui/sprites/hud/hotbar_attack_indicator_progress"
    mov w1, w24
    mov w5, #0
    mov w9, #18
    sub w6, w9, w4
    sub w2, w21, #20
    add w2, w2, w6
    mov w3, #18
    bl part
9:  LEAVE
; hud_item(w0 inventory slot, w1 x, w2 y): squeezed while it was just picked up
hud_item:
    ENTER
    UI x9, UI_INV
    add x19, x9, x0, lsl #5
    EMPTY x19
    b.eq 9f
    mov w20, w1
    mov w21, w2
    movi d8, #0
    UI x9, UI_POPS
    cbz x9, 1f
    ldr s8, [x9, w0, uxtw #2]
    UI s1, UI_PART
    fsub s8, s8, s1
1:  bl _gui_push
    fcmp s8, #0.0
    b.le 2f
    add w9, w20, #8
    add w10, w21, #12
    scvtf s10, w9
    scvtf s11, w10
    fmov s0, s10
    fmov s1, s11
    bl _gui_move
    fmov s1, #5.0
    fmov s2, #1.0
    fdiv s1, s8, s1
    fadd s1, s1, s2
    fdiv s0, s2, s1
    fadd s1, s1, s2
    fmov s2, #0.5
    fmul s1, s1, s2
    bl _gui_stretch
    fneg s0, s10
    fneg s1, s11
    bl _gui_move
2:  mov x0, x19
    mov w1, w20
    mov w2, w21
    bl _gui_item
    bl _gui_pop
    mov x0, x19
    bl cooled
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov x3, #0
    bl _gui_item_marks
9:  LEAVE

; hud_ride(): the hearts of what the player rides and the bar of its jump. hud_overlays.rs jump_bar, hud_layout.rs
; vehicle_health and ContextualBar::next. For creative players too. VR: vehicle.s _veh_ride
.set VR_HEALTH, 8                   ; f32
.set VR_MAXHP, 12                   ; f32, 0 = shows none
.set VR_JUMP, 16                    ; f32 0..1
.set VR_JUMPS, 20                   ; u32 1 = it can jump
.set VR_COOLDOWN, 24                ; i32
.zerofill __DATA,__bss,hu_ride,4,2  ; its hearts
; what stands over the hotbar (hud_layout.rs ContextualBar::next): 0 nothing, 1 experience, 2 locator.s, 3 the jump bar
.zerofill __DATA,__bss,hu_ctx,4,2
; fn(w0): 0 -> w0 bit 0 there are places to show, bit 1 the experience changed a moment ago; 1 draws the bar, 2 what lies
; on it. locator.s, 0 in a world of one's own
.globl _ui_loc
.zerofill __DATA,__common,_ui_loc,8,3
; hud_ctx(w25 flags)
hud_ctx:
    ENTER
    mov w0, #0
    LDV x9, _ui_loc
    cbz x9, 1f
    blr x9
1:  mov w20, w0
    mov w21, #0                     ; 1 the mount can jump, 2 and is about to
    tbnz w25, #2, 2f
    LDV x19, _ui_ride
    cbz x19, 2f
    ldr w9, [x19, #VR_JUMPS]
    cbz w9, 2f
    ldr s0, [x19, #VR_JUMP]
    fcmp s0, #0.0
    cset w21, gt
    add w21, w21, #1
2:  tst w25, #6                     ; creative players and spectators have no experience
    cset w22, eq
    mov w9, #3
    tbz w20, #0, 3f
    cmp w21, #2
    b.eq 4f
    and w22, w22, w20, lsr #1
    mov w9, #2
    cmp w22, #0
    csinc w9, w9, wzr, eq
    b 4f
3:  cmp w21, #0
    csel w9, w9, w22, ne
4:  STV w9, hu_ctx
    LEAVE
; hud_loc(w0 1 or 2): that part of the locator bar, when it is its turn
hud_loc:
    LDV w9, hu_ctx
    cmp w9, #2
    b.ne 1f
    LDV x9, _ui_loc
    br x9
1:  ret
hud_ride:
    ENTER
    STV wzr, hu_ride
    LDV x19, _ui_ride
    cbz x19, 9f
    ADR x9, _gui
    ldp w20, w21, [x9, #GU_W]
    LDV w9, hu_ctx
    cmp w9, #3
    b.ne 3f
    sub w22, w20, #182
    asr w22, w22, #1
    mov w1, w22
    sub w2, w21, #29
    SPR "jump_bar_background", 182, 5
    ldr w9, [x19, #VR_COOLDOWN]
    cmp w9, #0
    b.le 1f
    mov w1, w22
    sub w2, w21, #29
    SPR "jump_bar_cooldown", 182, 5
    b 3f
1:  ldr s0, [x19, #VR_JUMP]
    fcmp s0, #0.0
    b.le 3f
    FT s1, w9, 0x43350000           ; 181: Mth.lerpDiscrete(scale, 0, 182)
    fmul s0, s0, s1
    fcvtms w3, s0
    add w3, w3, #1
    mov w9, #182
    cmp w3, w9
    csel w3, w9, w3, gt
    CSTR x0, "gui/sprites/hud/jump_bar_progress"
    mov w1, w22
    sub w2, w21, #29
    mov w4, #5
    mov w5, #0
    mov w6, #0
    bl part
3:  ldr s0, [x19, #VR_MAXHP]
    fmov s1, #0.5
    fadd s0, s0, s1
    fcvtzs w23, s0
    lsr w23, w23, #1
    cmp w23, #0
    b.le 9f
    mov w9, #30
    cmp w23, w9
    csel w23, w9, w23, gt
    STV w23, hu_ride
    ldr s0, [x19, #VR_HEALTH]
    fcvtps w24, s0                  ; halves
    lsr w20, w20, #1
    add w20, w20, #91
    sub w21, w21, #39
    mov w25, #0
4:  mov w9, #10
    udiv w10, w25, w9
    msub w11, w10, w9, w25
    sub w26, w20, w11, lsl #3
    sub w26, w26, #9
    msub w27, w10, w9, w21
    CSTR x0, "gui/sprites/hud/heart/vehicle_container"
    mov w1, w26
    mov w2, w27
    bl nine
    lsl w9, w25, #1
    add w9, w9, #1
    cmp w9, w24
    b.gt 5f
    CSTR x0, "gui/sprites/hud/heart/vehicle_full"
    CSTR x10, "gui/sprites/hud/heart/vehicle_half"
    csel x0, x10, x0, eq
    mov w1, w26
    mov w2, w27
    bl nine
5:  add w25, w25, #1
    cmp w25, w23
    b.lo 4b
9:  LEAVE

; hud_exp(): the experience bar and the level over it
hud_exp:
    ENTER
    UI x19, UI_VIT
    cbz x19, 9f
    ADR x9, _gui
    ldp w20, w21, [x9, #GU_W]
    LDV w9, hu_ctx
    cmp w9, #1
    b.ne 1f
    lsr w22, w20, #1
    sub w22, w22, #91
    mov w1, w22
    sub w2, w21, #29
    SPR "experience_bar_background", 182, 5
    ldr s0, [x19, #VT_XPPROG]
    FT s1, w9, 0x43370000           ; 183
    fmul s0, s0, s1
    fcvtzs w3, s0
    cmp w3, #0
    b.le 1f
    mov w9, #182
    cmp w3, w9
    csel w3, w9, w3, gt
    CSTR x0, "gui/sprites/hud/experience_bar_progress"
    mov w1, w22
    sub w2, w21, #29
    mov w4, #5
    mov w5, #0
    mov w6, #0
    bl part
1:  ldrsw x0, [x19, #VT_XPLEVEL]
    cmp x0, #0
    b.le 9f
    bl num
    mov x23, x0
    bl _text_width
    sub w9, w20, w0
    add w9, w9, w9, lsr #31
    asr w24, w9, #1
    sub w25, w21, #35
    ADR x26, around
    mov w27, #5
2:  ldrsb w1, [x26], #1
    ldrsb w2, [x26], #1
    add w1, w1, w24
    add w2, w2, w25
    mov w3, #0xff000000
    MOV32 w9, 0xff80ff20
    cmp w27, #1
    csel w3, w9, w3, eq
    mov x0, x23
    mov w4, #0
    bl _text_draw
    subs w27, w27, #1
    b.ne 2b
9:  LEAVE
.section __TEXT,__const
around: .byte 1, 0, -1, 0, 0, 1, 0, -1, 0, 0
.text

; effect_on(w0 effect id) -> w0 1 when the player has it. Leaf
effect_on:
    UI x9, UI_VIT
    ldr w10, [x9, #VT_NEFF]
    mov w11, #16
    cmp w10, w11
    csel w10, w11, w10, hi
    add x9, x9, #VT_EFF
1:  cbz w10, 2f
    ldr w11, [x9], #EI_SIZE
    sub w10, w10, #1
    cmp w11, w0
    b.ne 1b
    mov w0, #1
    ret
2:  mov w0, #0
    ret
; dice(w0 bound) -> w0: this frame's shaking
dice:
    mov w1, w0
    ADR x0, hu_random
    b _lr_bound
; heart(w0 kind, w1 1 half, w2 1 blinking, w3 x, w4 y)
heart:
    UI w9, UI_FLAGS
    ubfx w9, w9, #3, #1             ; hardcore
    add w9, w9, w0, lsl #1
    add w9, w1, w9, lsl #1
    add w9, w2, w9, lsl #1
    ADR x10, hearts
    ldr x0, [x10, w9, uxtw #3]
    mov w1, w3
    mov w2, w4
nine:
    mov w3, #9
    mov w4, #9
    b spr

; hud_life(): armor, hearts, food and air. Hud.extractPlayerHealth and extractAirBubbles
hud_life:
    ENTER 64
    ; [sp] x_left, x_right, y, tick; [sp,#16] row height, regenerating heart, absorption, blink;
    ; [sp,#32] heart kind, containers, saturation bits
    UI x19, UI_VIT
    cbz x19, 9f
    LDV w9, hu_regen
    tbz w9, #31, 1f
    CSTR x0, "minecraft:regeneration"
    bl _eff_find
    STV w0, hu_regen
    CSTR x0, "minecraft:poison"
    bl _eff_find
    STV w0, hu_poison
    CSTR x0, "minecraft:wither"
    bl _eff_find
    STV w0, hu_wither
    CSTR x0, "minecraft:hunger"
    bl _eff_find
    STV w0, hu_hunger
1:  ADR x9, _gui
    ldp w10, w11, [x9, #GU_W]
    ldr x20, [x9, #GU_NOW]
    lsr w10, w10, #1
    sub w12, w10, #91
    add w13, w10, #91
    sub w14, w11, #39
    UI w15, UI_TICK
    stp w12, w13, [sp]
    stp w14, w15, [sp, #8]
    MOV32 w9, 1000000
    udiv x20, x20, x9               ; ms
    ldr s0, [x19, #VT_HEALTH]
    fcvtps w21, s0                  ; current
    LDV w9, hu_last
    ldr w10, [x19, #VT_INVUL]
    cmp w10, #0
    b.le 3f
    cmp w21, w9
    b.eq 3f
    mov w11, #20
    mov w12, #10
    csel w11, w11, w12, lt
    add x11, x11, w15, sxtw
    STV x11, hu_blink
    STV x20, hu_changed
3:  LDV x9, hu_changed
    sub x9, x20, x9
    cmp x9, #1000
    b.le 4f
    STV w21, hu_shown
    STV x20, hu_changed
4:  STV w21, hu_last
    LDV w22, hu_shown               ; old
    LDV x9, hu_blink
    subs x9, x9, w15, sxtw
    csel x9, xzr, x9, le
    mov x10, #3
    udiv x9, x9, x10
    and w9, w9, #1
    str w9, [sp, #28]
    MOV32 w9, 312871
    mul w1, w15, w9
    sxtw x1, w1
    ADR x0, hu_random
    bl _lr_seed
    UI s8, UI_MAXHP
    cmp w21, w22
    csel w9, w21, w22, gt
    scvtf s0, w9
    fmaxnm s8, s8, s0               ; most health
    ldr s0, [x19, #VT_ABSORB]
    fcvtps w23, s0
    str w23, [sp, #24]
    scvtf s0, w23
    fadd s0, s8, s0
    fmov s1, #20.0
    fdiv s0, s0, s1
    fcvtps w24, s0                  ; rows
    mov w9, #12
    sub w9, w9, w24
    cmp w9, #3
    mov w10, #3
    csel w9, w10, w9, lt
    str w9, [sp, #16]
    LDV w0, hu_regen
    bl effect_on
    mov w9, #-1
    cbz w0, 5f
    fmov s1, #5.0
    fadd s0, s8, s1
    fcvtps w10, s0
    ldr w11, [sp, #12]
    sdiv w12, w11, w10
    msub w9, w12, w10, w11
5:  str w9, [sp, #20]
    UI w25, UI_ARMOR
    cmp w25, #0
    b.le 7f
    ldr w9, [sp, #16]
    sub w10, w24, #1
    mul w9, w9, w10
    ldr w26, [sp, #8]
    sub w26, w26, w9
    sub w26, w26, #10
    mov w27, #0
6:  ldr w9, [sp]
    add w1, w9, w27, lsl #3
    mov w2, w26
    lsl w9, w27, #1
    add w9, w9, #1
    CSTR x0, "gui/sprites/hud/armor_full"
    CSTR x10, "gui/sprites/hud/armor_half"
    CSTR x11, "gui/sprites/hud/armor_empty"
    cmp w9, w25
    csel x0, x10, x0, eq
    csel x0, x11, x0, gt
    bl nine
    add w27, w27, #1
    cmp w27, #10
    b.lo 6b
7:  mov w26, #1                     ; what the hearts look like
    LDV w0, hu_poison
    bl effect_on
    mov w9, #2
    cbnz w0, 8f
    LDV w0, hu_wither
    bl effect_on
    mov w9, #3
    cbnz w0, 8f
    ldr w10, [x19, #VT_FROZEN]
    cmp w10, #140                   ; motion.rs TICKS_REQUIRED_TO_FREEZE
    mov w9, #4
    csel w9, w9, w26, ge
8:  str w9, [sp, #32]
    fmov s1, #0.5
    fmul s0, s8, s1
    fcvtps w9, s0
    str w9, [sp, #36]
    add w10, w23, #1
    add w27, w9, w10, asr #1        ; all containers
10: subs w27, w27, #1
    b.lt 20f
    mov w9, #10
    udiv w10, w27, w9
    msub w11, w10, w9, w27
    ldp w12, w9, [sp]
    add w25, w12, w11, lsl #3       ; x
    ldr w26, [sp, #8]
    ldr w9, [sp, #16]
    msub w26, w10, w9, w26          ; y
    add w9, w21, w23
    cmp w9, #4
    b.gt 11f
    mov w0, #2
    bl dice
    add w26, w26, w0
11: ldr w9, [sp, #20]
    ldr w10, [sp, #36]
    cmp w27, w10
    ccmp w27, w9, #0, lt
    b.ne 12f
    sub w26, w26, #2
12: mov w0, #0
    mov w1, #0
    ldr w2, [sp, #28]
    mov w3, w25
    mov w4, w26
    bl heart
    lsl w28, w27, #1                ; halves before this one
    ldr w10, [sp, #36]
    cmp w27, w10
    b.lt 14f
    sub w9, w28, w10, lsl #1
    cmp w9, w23
    b.ge 14f
    add w9, w9, #1
    cmp w9, w23
    cset w1, eq
    ldr w0, [sp, #32]
    mov w9, #5
    cmp w0, #3
    csel w0, w0, w9, eq             ; a withered one stays black
    mov w2, #0
    mov w3, w25
    mov w4, w26
    bl heart
14: ldr w9, [sp, #28]
    cbz w9, 15f
    cmp w28, w22
    b.ge 15f
    add w9, w28, #1
    cmp w9, w22
    cset w1, eq
    ldr w0, [sp, #32]
    mov w2, #1
    mov w3, w25
    mov w4, w26
    bl heart
15: cmp w28, w21
    b.ge 10b
    add w9, w28, #1
    cmp w9, w21
    cset w1, eq
    ldr w0, [sp, #32]
    mov w2, #0
    mov w3, w25
    mov w4, w26
    bl heart
    b 10b

20: LDV w9, hu_ride                 ; a mount's hearts are in the food's place
    cbnz w9, 25f
    LDV w0, hu_hunger               ; food
    bl effect_on
    ADR x24, foods
    add x9, x24, #24
    cmp w0, #0
    csel x24, x9, x24, ne
    ldr w21, [x19, #VT_FOOD]
    mov w27, #0
21: ldr w26, [sp, #8]
    ldr s0, [x19, #VT_SAT]
    fcmp s0, #0.0
    b.hi 22f
    add w9, w21, w21, lsl #1
    add w9, w9, #1
    ldr w10, [sp, #12]
    sdiv w11, w10, w9
    msub w11, w11, w9, w10
    cbnz w11, 22f
    mov w0, #3
    bl dice
    add w26, w26, w0
    sub w26, w26, #1
22: ldr w25, [sp, #4]
    sub w25, w25, w27, lsl #3
    sub w25, w25, #9
    ldr x0, [x24]
    mov w1, w25
    mov w2, w26
    bl nine
    lsl w9, w27, #1
    add w9, w9, #1
    cmp w9, w21
    b.gt 24f
    ldp x10, x0, [x24, #8]
    csel x0, x10, x0, eq
    mov w1, w25
    mov w2, w26
    bl nine
24: add w27, w27, #1
    cmp w27, #10
    b.lo 21b

25: UI w20, UI_MAXAIR               ; air
    mov w9, #300
    cmp w20, #0
    csel w20, w9, w20, le
    ldr w21, [x19, #VT_AIR]
    cmp w21, #0
    csel w21, wzr, w21, lt
    cmp w21, w20
    csel w21, w20, w21, gt
    UI w9, UI_FLAGS
    ubfx w22, w9, #5, #1            ; under water
    cmp w21, w20
    ccmp w22, #0, #0, eq
    b.eq 9f
    sub w0, w21, #2
    bl 40f
    mov w23, w0                     ; full
    mov w0, w21
    bl 40f
    mov w24, w0                     ; popping
    cmp w21, #0
    csel w0, w22, wzr, ne
    add w0, w0, w21
    bl 40f
    mov w25, w0                     ; 10 - empty
    cbnz w22, 30f
    STV wzr, hu_bubble
30: LDV w9, hu_ride                 ; over all rows of the mount's hearts
    cbz w9, 300f
    sub w9, w9, #1
    mov w10, #10
    udiv w9, w9, w10
    ldr w11, [sp, #8]
    msub w11, w9, w10, w11
    str w11, [sp, #8]
300: mov w27, #1
31: ldr w9, [sp, #4]
    sub w28, w9, w27, lsl #3
    sub w28, w28, #1
    ldr w26, [sp, #8]
    sub w26, w26, #10
    CSTR x0, "gui/sprites/hud/air"
    cmp w27, w23
    b.le 34f
    cmp w23, w24
    ccmp w27, w24, #0, ne
    ccmp w22, #0, #4, eq
    b.eq 32f
    LDV w9, hu_bubble
    cmp w9, w27
    b.eq 311f
    STV w27, hu_bubble
    mov w9, #10
    sub w9, w9, w25
    subs w1, w9, #2
    csel w1, wzr, w1, lt
    subs w2, w9, #4
    csel w2, wzr, w2, lt
    ACT UA_BUBBLE
311: CSTR x0, "gui/sprites/hud/air_bursting"
    b 34f
32: cmp w27, w25
    b.le 35f
    cbnz w25, 33f
    ldr w9, [sp, #12]
    tbnz w9, #0, 33f
    mov w0, #2
    bl dice
    add w26, w26, w0
33: CSTR x0, "gui/sprites/hud/air_empty"
34: mov w1, w28
    mov w2, w26
    bl nine
35: add w27, w27, #1
    cmp w27, #10
    b.le 31b
9:  LEAVE
40: mov w9, #10                     ; ceil(w0 * 10 / most)
    mul w0, w0, w9
    scvtf s0, w0
    scvtf s1, w20
    fdiv s0, s0, s1
    fcvtps w0, s0
    ret

; eff_order(x0 u8 out[16], w1 1 = the other way round) -> w0 effects of the player, x1 EI*. Sorted as
; MobEffectInstance.compareTo has it; equal ones keep their order
eff_order:
    ENTER
    mov x25, x0
    mov w26, w1
    mov w20, #0
    UI x19, UI_VIT
    cbz x19, 4f
    ldr w20, [x19, #VT_NEFF]
    mov w9, #16
    cmp w20, w9
    csel w20, w9, w20, hi
    add x19, x19, #VT_EFF
    mov w21, #0                     ; each after the last one not greater
1:  cmp w21, w20
    b.hs 4f
    mov w22, #0
    mov w23, w21
2:  cmp w22, w23
    b.hs 3f
    add w24, w22, w23
    lsr w24, w24, #1
    ldrb w9, [x25, x24]
    cmp w26, #0
    csel w0, w9, w21, ne
    csel w1, w21, w9, ne
    bl effect_less                  ; 1: the new one goes first
    cmp w0, #0
    csel w23, w24, w23, ne
    csinc w22, w22, w24, ne
    b 2b
3:  mov w10, w21
31: cmp w10, w22
    b.ls 32f
    sub w11, w10, #1
    ldrb w12, [x25, x11]
    strb w12, [x25, x10]
    mov w10, w11
    b 31b
32: strb w21, [x25, x22]
    add w21, w21, #1
    b 1b
4:  mov w0, w20
    mov x1, x19
    LEAVE
; eff_icon(w0 effect) -> x0 SR* of its picture, or 0
eff_icon:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov w1, w0
    CSTR x0, "minecraft:mob_effect"
    bl _reg_name
    cbz x0, 9f
    str x0, [sp, #16]
    mov w1, #':'
    bl _strchr
    ldr x9, [sp, #16]
    add x1, x0, #1
    cmp x0, #0
    csel x1, x9, x1, eq
    CSTR x0, "mob_effect/"
    bl join
    bl _gui_texd
9:  ldp x29, x30, [sp], #32
    ret
; hud_effects(): Hud.extractEffects. The survival and creative inventories show their own, eff_panels
hud_effects:
    ENTER 32
    bl eff_beside
    cbnz w0, 9f
    mov x0, sp
    mov w1, #1
    bl eff_order
    mov w20, w0
    mov x19, x1
4:  mov w21, #0
    stp wzr, wzr, [sp, #16]         ; how many of each kind
5:  cmp w21, w20
    b.hs 9f
    mov x9, sp
    ldrb w9, [x9, x21]
    add w21, w21, #1
    add x22, x19, x9, lsl #4
    ldr w9, [x22, #EI_FLAGS]
    tbz w9, #2, 5b
    ldr w0, [x22, #EI_ID]
    bl effect_kind
    cmp w0, #0
    cset w0, ne
    add x9, sp, #16
    ldr w10, [x9, x0, lsl #2]
    add w10, w10, #1
    str w10, [x9, x0, lsl #2]
    ADR x9, _gui
    ldr w9, [x9, #GU_W]
    mov w11, #25
    msub w23, w10, w11, w9
    mov w9, #26
    mul w24, w0, w9
    add w24, w24, #1
    fmov s8, #1.0
    mov w1, w23
    mov w2, w24
    ldr w9, [x22, #EI_FLAGS]
    tbz w9, #0, 6f
    SPR "effect_background_ambient", 24, 24
    b 7f
6:  SPR "effect_background", 24, 24
    ldr w9, [x22, #EI_DUR]
    cmp w9, #200
    b.hi 7f                         ; -1 too
    scvtf s9, w9
    FT s1, w10, 0x3c23d70a          ; / 10 / 5 * 0.5
    fmul s8, s9, s1
    fmov s2, #0.5
    fminnm s8, s8, s2
    FT s1, w10, 0x3f20d97c          ; pi / 5
    fmul s0, s9, s1
    bl _cosf
    ldr w9, [x22, #EI_DUR]
    mov w10, #20
    udiv w9, w9, w10
    mov w10, #10
    sub w9, w10, w9
    scvtf s1, w9
    FT s2, w10, 0x3ccccccd          ; / 10 * 0.25
    fmul s1, s1, s2
    fmov s2, #0.25
    fminnm s1, s1, s2
    movi d2, #0
    fmaxnm s1, s1, s2
    fmadd s8, s0, s1, s8
    fmaxnm s8, s8, s2
    fmov s2, #1.0
    fminnm s8, s8, s2
7:  ldr w0, [x22, #EI_ID]
    bl eff_icon
    cbz x0, 5b
    mov x25, x0
    fmov s0, s8
    bl as8
    lsl w5, w0, #24
    orr w5, w5, #0xffffff
    mov x0, x25
    add w1, w23, #3
    add w2, w24, #3
    mov w3, #18
    mov w4, #18
    bl _gui_picture
    b 5b
9:  LEAVE
; effect_less(w0 a, w1 b: numbers in x19's list) -> w0 1 when a < b
effect_less:
    ENTER
    add x21, x19, w0, uxtw #4
    add x22, x19, w1, uxtw #4
    ldr w9, [x21, #EI_FLAGS]
    ldr w10, [x22, #EI_FLAGS]
    and w9, w9, #1
    and w10, w10, #1
    ldr w11, [x21, #EI_DUR]
    ldr w12, [x22, #EI_DUR]
    cmp w9, w10
    b.ne 8f
    cbnz w9, 2f                     ; both ambient
    mov w13, #32147
    cmp w11, w13
    ccmp w12, w13, #4, gt
    b.gt 2f
    cmn w11, #1
    cset w13, eq
    cmn w12, #1
    cset w14, eq
    cmp w13, w14
    b.ne 8f
    cmp w11, w12
    b.ne 8f
2:  ldr w0, [x21, #EI_ID]
    bl effect_color
    mov w23, w0
    ldr w0, [x22, #EI_ID]
    bl effect_color
    cmp w23, w0
8:  cset w0, lt
    LEAVE
; effect_color(w0 effect) -> w0
effect_color:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    mov w0, #SEC_EFFECTS
    add x1, sp, #24
    bl _pack_sec
    cbz x0, 1f
    ldr w9, [sp, #16]
    ldr x10, [sp, #24]
    cmp x9, x10, lsr #4
    b.hs 2f
    add x9, x0, x9, lsl #4
    ldr w0, [x9, #EF_COLOR]
    b 1f
2:  mov w0, #0
1:  ldp x29, x30, [sp], #32
    ret

; ---- boss bars

; bb_find(x0 id) -> x0 BB* or 0. Leaf
bb_find:
    LDV w9, bb_n
    ADR x10, bb_all
1:  cbz w9, 2f
    ldr x11, [x10]
    cmp x11, x0
    b.eq 3f
    add x10, x10, #BB_SIZE
    sub w9, w9, #1
    b 1b
2:  mov x10, #0
3:  mov x0, x10
    ret
; bb_now(BB*) -> s0: the bar runs to a new value within 100 ms. LerpingBossEvent
bb_now:
    ADR x9, _gui
    ldr x9, [x9, #GU_NOW]
    ldr x10, [x0, #BB_SET]
    subs x9, x9, x10
    csel x9, xzr, x9, lo
    ucvtf s1, x9
    FT s2, w10, 0x4cbebc20          ; 1e8
    fdiv s1, s1, s2
    fmov s2, #1.0
    fminnm s1, s1, s2
    ldp s0, s2, [x0, #BB_FROM]
    fsub s2, s2, s0
    fmadd s0, s1, s2, s0
    ret
; _ui_boss(x0 id, x1 cstr name or 0 = as before, s0 progress, w2 color 0 pink blue red green yellow purple
; white, w3 overlay 0 plain, 1 to 4 notches 6 10 12 20): a new bar, or a change of the one with that id
FN _ui_boss
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    fmov s8, s0
    bl bb_find
    mov x23, x0
    cbz x23, 1f
    bl bb_now
    str s0, [x23, #BB_FROM]
    b 2f
1:  LDV w9, bb_n
    cmp w9, #MAX_BOSS
    b.hs 9f
    mov w10, #BB_SIZE
    ADR x11, bb_all
    umaddl x23, w9, w10, x11
    add w9, w9, #1
    STV w9, bb_n
    str x19, [x23, #BB_ID]
    str s8, [x23, #BB_FROM]
    strb wzr, [x23, #BB_NAME]
2:  str s8, [x23, #BB_TO]
    ADR x9, _gui
    ldr x9, [x9, #GU_NOW]
    str x9, [x23, #BB_SET]
    cmp w21, #6
    csel w21, w21, wzr, ls
    cmp w22, #4
    csel w22, w22, wzr, ls
    stp w21, w22, [x23, #BB_COLOR]
    cbz x20, 9f
    add x0, x23, #BB_NAME
    mov x1, x20
    mov x2, #BB_SIZE-BB_NAME
    bl _strlcpy
9:  LEAVE
; _ui_boss_remove(x0 id). _ui_boss_clear(): all of them
FN _ui_boss_remove
    stp x29, x30, [sp, #-16]!
    bl bb_find
    cbz x0, 1f
    LDV w9, bb_n
    sub w9, w9, #1
    STV w9, bb_n
    mov w10, #BB_SIZE
    ADR x11, bb_all
    umaddl x2, w9, w10, x11
    sub x2, x2, x0
    add x1, x0, #BB_SIZE
    bl _memmove
1:  ldp x29, x30, [sp], #16
    ret
FN _ui_boss_clear
    STV wzr, bb_n
    ret

; hud_boss(): BossHealthOverlay
hud_boss:
    ENTER
    LDV w20, bb_n
    cbz w20, 9f
    ADR x19, bb_all
    ADR x9, _gui
    ldp w21, w22, [x9, #GU_W]
    lsr w21, w21, #1
    mov w9, #3
    udiv w22, w22, w9
    mov w23, #12
1:  mov w24, #182
    CSTR x25, "_background"
    bl 5f
    mov x0, x19
    bl bb_now
    fcmp s0, #0.0
    b.le 2f
    FT s1, w9, 0x43350000           ; 181
    fmul s0, s0, s1
    fcvtms w24, s0
    add w24, w24, #1
    CSTR x25, "_progress"
    bl 5f
2:  add x0, x19, #BB_NAME
    mov w1, w21
    bl _text_width
    lsr w0, w0, #1
    sub w1, w21, w0
    sub w2, w23, #9
    add x0, x19, #BB_NAME
    mov w3, #-1
    mov w4, #TF_SHADOW
    bl _text_draw
    add x19, x19, #BB_SIZE
    add w23, w23, #19
    cmp w23, w22
    b.ge 9f
    subs w20, w20, #1
    b.ne 1b
9:  LEAVE
5:  stp x29, x30, [sp, #-16]!       ; the color's picture, then the notches', w24 wide
    ldr w9, [x19, #BB_COLOR]
    ADR x10, boss_colors
    ldr x0, [x10, x9, lsl #3]
    bl 6f
    ldr w9, [x19, #BB_OVER]
    cbz w9, 51f
    ADR x10, boss_overs
    ldr x0, [x10, x9, lsl #3]
    bl 6f
51: ldp x29, x30, [sp], #16
    ret
6:  stp x29, x30, [sp, #-16]!
    mov x1, x25
    bl join
    bl _gui_texd
    sub w1, w21, #91
    mov w2, w23
    mov w3, w24
    mov w4, #5
    mov w5, #0
    mov w6, #0
    mov w7, #-1
    bl _gui_blit
    ldp x29, x30, [sp], #16
    ret

; ---- titles, action bar, name of the held item

; fade_color(w0 alpha, any) -> w3 white with it, eq when nothing is left. Leaf
fade_color:
    mov w9, #255
    cmp w0, w9
    csel w0, w9, w0, gt
    cmp w0, #0
    csel w0, wzr, w0, lt
    mov w3, #0xffffff
    orr w3, w3, w0, lsl #24
    cmp w0, #0
    ret
; hud_name(): Hud.extractSelectedItemName
hud_name:
    ENTER
    LDV w0, he_timer
    cmp w0, #0
    b.le 9f
    lsl w0, w0, #8
    mov w9, #10
    udiv w0, w0, w9
    bl fade_color
    b.eq 9f
    mov w22, w3
    ADR x9, _gui
    ldp w19, w20, [x9, #GU_W]
    ADR x0, he_shown
    bl _text_width
    sub w9, w19, w0
    add w9, w9, w9, lsr #31
    asr w1, w9, #1
    sub w2, w20, #59
    UI w9, UI_FLAGS
    tst w9, #UF_CREATIVE|UF_SPECTATOR
    add w10, w2, #14
    csel w2, w10, w2, ne
    ADR x0, he_shown
    mov w3, w22
    bl backed
9:  LEAVE
; hud_action(): Hud.extractOverlayMessage
hud_action:
    ENTER
    LDV w9, ti_atime
    cmp w9, #0
    b.le 9f
    scvtf s0, w9
    UI s1, UI_PART
    fsub s0, s0, s1
    FT s1, w9, 0x437f0000
    fmul s0, s0, s1
    fmov s1, #20.0
    fdiv s0, s0, s1
    fcvtzs w0, s0
    bl fade_color
    b.eq 9f
    mov w22, w3
    ADR x0, ti_action
    bl _text_width
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_W]
    lsr w10, w10, #1
    sub w1, w10, w0, lsr #1
    sub w2, w11, #72
    ADR x0, ti_action
    mov w3, w22
    bl backed
9:  LEAVE
; hud_title(): Hud.extractTitle
hud_title:
    ENTER
    ADR x9, ti_title
    ldrb w9, [x9]
    cbz w9, 9f
    LDV w19, ti_time
    cmp w19, #0
    b.le 9f
    LDV w20, ti_in
    LDV w21, ti_stay
    LDV w22, ti_out
    scvtf s8, w19
    UI s1, UI_PART
    fsub s8, s8, s1
    FT s9, w9, 0x437f0000
    mov w0, #255
    add w9, w21, w22
    cmp w19, w9
    b.le 1f
    add w9, w9, w20
    scvtf s0, w9
    fsub s0, s0, s8
    fmul s0, s0, s9
    scvtf s1, w20
    fdiv s0, s0, s1
    fcvtzs w0, s0
1:  cmp w19, w22
    b.gt 2f
    fmul s0, s8, s9
    scvtf s1, w22
    fdiv s0, s0, s1
    fcvtzs w0, s0
2:  bl fade_color
    b.eq 9f
    mov w23, w3
    ADR x24, ti_title
    fmov s8, #4.0
    mov w25, #-10
    bl 5f
    ADR x24, ti_sub
    ldrb w9, [x24]
    cbz w9, 9f
    fmov s8, #2.0
    mov w25, #5
    bl 5f
9:  LEAVE
5:  stp x29, x30, [sp, #-16]!
    bl _gui_push
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_W]
    lsr w10, w10, #1
    lsr w11, w11, #1
    scvtf s0, w10
    scvtf s1, w11
    bl _gui_move
    fmov s0, s8
    fmov s1, s8
    bl _gui_stretch
    mov x0, x24
    bl _text_width
    lsr w1, w0, #1
    neg w1, w1
    mov x0, x24
    mov w2, w25
    mov w3, w23
    bl backed
    bl _gui_pop
    ldp x29, x30, [sp], #16
    ret

; _ui_title(cstr title or 0, cstr subtitle or 0): 0 leaves that one alone. Only a title starts the clock
FN _ui_title
    ENTER
    mov x19, x0
    cbz x1, 1f
    ADR x0, ti_sub
    mov x2, #1024
    bl _strlcpy
1:  cbz x19, 9f
    ADR x0, ti_title
    mov x1, x19
    mov x2, #1024
    bl _strlcpy
    bl title_total
    STV w0, ti_time
9:  LEAVE
title_total:                        ; leaf
    LDV w0, ti_in
    LDV w9, ti_stay
    add w0, w0, w9
    LDV w9, ti_out
    add w0, w0, w9
    ret
; _ui_title_times(w0 fade in, w1 stay, w2 fade out) in ticks, negative = as before
FN _ui_title_times
    stp x29, x30, [sp, #-16]!
    tbnz w0, #31, 1f
    STV w0, ti_in
1:  tbnz w1, #31, 2f
    STV w1, ti_stay
2:  tbnz w2, #31, 3f
    STV w2, ti_out
3:  LDV w9, ti_time
    cmp w9, #0
    b.le 4f
    bl title_total
    STV w0, ti_time
4:  ldp x29, x30, [sp], #16
    ret
; _ui_title_clear(w0 1 = the times too)
FN _ui_title_clear
    ADR x9, ti_title
    strb wzr, [x9]
    ADR x9, ti_sub
    strb wzr, [x9]
    STV wzr, ti_time
    cbz w0, 1f
    mov w9, #10
    STV w9, ti_in
    mov w9, #70
    STV w9, ti_stay
    mov w9, #20
    STV w9, ti_out
1:  ret
; _ui_action(cstr): the line above the hotbar, for 60 ticks
FN _ui_action
    stp x29, x30, [sp, #-16]!
    mov x1, x0
    ADR x0, ti_action
    mov x2, #1024
    bl _strlcpy
    mov w9, #60
    STV w9, ti_atime
    ldp x29, x30, [sp], #16
    ret

; _ui_tick(): once per game tick. Hud.tick
FN _ui_tick
    ENTER
    STV xzr, ui_tp
    bl wk_tick
    bl bed_tick
    bl bdl_tick
    bl _ui_top
    cmp w0, #SC_SIGN
    b.ne 11f
    bl sign_tick
    b 10f
11: cmp w0, #SC_READ
    b.ne 10f
    bl read_page
10:
    LDV w9, ti_atime
    subs w9, w9, #1
    b.lt 1f
    STV w9, ti_atime
1:  LDV w9, ti_time
    subs w9, w9, #1
    b.lt 2f
    STV w9, ti_time
    cbnz w9, 2f
    mov w0, #0
    bl _ui_title_clear
2:  UI x19, UI_INV
    cbz x19, 9f
    ldr w9, [x19, #IV_SELECTED]
    cmp w9, #9
    b.hs 9f
    add x19, x19, x9, lsl #5
    EMPTY x19
    b.ne 3f
    STV wzr, he_timer
    STV wzr, he_item
    b 9f
3:  add w20, w9, #1
    mov x0, x19
    bl item_name
    mov x21, x0
    LDV w9, he_item
    cmp w9, w20
    b.ne 4f
    ADR x1, he_name
    mov x2, #511
    bl _strncmp
    cbnz w0, 4f
    LDV w9, he_timer
    subs w9, w9, #1
    b.lt 9f
    STV w9, he_timer
    b 9f
4:  STV w20, he_item
    ADR x0, he_name
    mov x1, x21
    mov x2, #512
    bl _strlcpy
    mov x0, x19
    bl named
    mov x1, x0
    ADR x0, he_shown
    mov x2, #600
    bl _strlcpy
    ADR x0, ow_notif
    bl ow_get
    fmov d1, #10.0
    fmov d2, #4.0
    fmul d1, d1, d2
    fmul d0, d0, d1
    fcvtzs w9, d0
    STV w9, he_timer
9:  LEAVE
