; The interface of screens.s: the block _ui, the lists of worlds and servers, actions and screens.
; Frozen. screens.s sets the same names to the same values.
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
.set UI_NOTE, 152                   ; cstr or 0: what went wrong, for the world and server lists
.set UI_WORK, 160                   ; const WV*: what a workstation's screen shows besides slots and MN_DATA, or 0
.set UI_SIZE, 176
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

; WV: read by the workstation screens in every frame. Whoever knows the rules fills it: work.s or, on a
; server, remote.s. Slots are in vanilla's order in MN_SLOTS; MN_DATA holds vanilla's properties:
; enchanting 0-2 costs, 3 seed, 4-6 clue ids, 7-9 clue levels; anvil 0 cost; brewing 0 ticks left, 1 fuel,
; 2 ticks in all, 3 fuel in all; smithing 0 = 1 for an error; beacon 0 levels, 1 and 2 effects (id + 1).
.set WV_COUNT, 0                    ; u32 stonecutter recipes, loom patterns, offers
.set WV_SEL, 4                      ; i32 the chosen one, -1 none
.set WV_LIST, 8                     ; stonecutter const SK[]; loom const cstr[] pattern ids; merchant const OF[]
.set WV_FLAGS, 16                   ; u32 WVF_*
.set WV_LEVEL, 20                   ; i32 merchant's level
.set WV_XP, 24                      ; i32 its experience
.set WV_FUTURE, 28                  ; i32 what the trade in the slots would add
.set WV_CLUE, 32                    ; cstr[3] enchantment ids of the clues, or 0
.set WV_MAP, 56                     ; SR* picture of the map in the cartography table, or 0
.set WV_SIZE, 64
.set WVF_FULL, 1                    ; loom: the banner has six layers
.set WVF_MAP, 2                     ; cartography: the map's data is known
.set WVF_LOCKED, 4                  ; it is locked
.set WVF_LARGEST, 8                 ; it cannot be zoomed out: scale 4 or not in #extendable_maps
.set WVF_VILLAGER, 16               ; merchant: has levels, not a wandering trader
.set WVF_RESTOCK, 32                ; merchant: says that it restocks when a trade is used up
; A merchant's screen reads villager.s instead of UI_WORK when _ui_trades is set: {const TS*,
; fn(const OF*) -> w0 the first price now} = {_vil_ts, _vil_cost_a}, once by main.s.
; OF: an offer, as the screen wants it (villager.s has its own, larger record of the same name)
.set OF_COST, 0                     ; SK with today's price
.set OF_COSTB, 32                   ; SK or empty
.set OF_RESULT, 64                  ; SK
.set OF_BASE, 96                    ; u32 count of the first cost before discounts
.set OF_FLAGS, 100                  ; u32 1 out of stock
.set OF_SIZE, 112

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
.set UA_PICK, 26                    ; x1 slot, x2 const SK*: the creative player set that inventory slot
.set UA_RECIPE, 28                  ; x1 display, x2 1 = as many as possible: 1 = a server does it, 0 = the book does
.set UA_BOOK, 29                    ; x1 book 0..3, x2 open, x3 only what can be made: changed, for a server
.set UA_PLACED, 30                  ; x1 BE* of the furnace or 0, x2 const SK* its input before: the book moved items
.set UA_BUTTON, 31                  ; x1 button of the open menu, numbered as in ServerboundContainerButtonClick:
                                    ; enchanting 0..2, stonecutter recipe, loom pattern. 1 = taken, its sound played
.set UA_NAME, 32                    ; x1 cstr: the anvil's name field changed
.set UA_BEACON, 33                  ; x1 primary, x2 secondary effect: registry id + 1, 0 none. The screen closes after it
.set UA_TRADE, 34                   ; x1 offer picked: move the payment into the slots
.set UA_STATS, 35                   ; the statistics open: ask a server for them (_play_client_command(1))

; _gfx_back: what the menus want behind them. screens.s writes it before a frame, _gfx_frame reads it
.set GB_PANO, 0          ; u32 1 = the title's panorama (_gfx_set_cube) in place of a world
.set GB_BLUR, 8          ; u32 radius in pixels of the blur behind the open screen, 0 none. Cleared by the frame
.set GB_AT, 12           ; u32 quads of the HUD that lie behind it
.set GB_YAW, 16          ; f32 yaw, pitch in radians, 0, 0
.set GB_SIZE, 32

; _gui_own: what the player does with stacks of their own, for the pictures in the slots. screens.s writes it before each
; frame, gui.s reads it. const SK* into the player's inventory, or 0: a copy of the stack is not meant
.set GO_HELD, 0          ; the selected one
.set GO_CAST, 8          ; the rod whose hook is out
.set GO_USED, 16         ; what is being used
.set GO_LEFT, 24         ; i32 ticks its use still takes
.set GO_DUR, 28          ; i32 and takes in all
.set GO_SIZE, 32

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
.set SC_CONTAINER, 22
.set SC_CREATIVE, 23
.set SC_LOADING, 24
.set SC_RENAME, 25
.set SC_STATS, 26
.set SC_LANG, 27
.set SC_ADV, 28
.set SC_ASK, 29                     ; a question with two or three answers
.set SC_READ, 30                    ; the book on a lectern
.set SC_PACKASK, 31                 ; a server offers its resource packs
.set SC_PACKS, 32                    ; the resource packs of the options
.set SC_SIGN, 33                    ; the sign editor: _ui_sign(LVL*, w1 x, w2 y, w3 z, w4 1 = the back) -> w0 1 opened
.set SC_BOOK, 34                    ; a written book in the hand: _ui_book_read(const SK*)
.set SC_BOOKEDIT, 35                ; a book and quill, also while it is signed: _ui_book_edit(const SK*, w1 slot 0..8 or 40)
.set SC_COUNT, 36                   ; _ui_book_use(SK*, w1 slot) -> w0 1 when it was one of them and is open

; Languages. language.s has the list and the texts, screens.s asks it through _ui_lang: fn(w0 LH_*, x1)
.set LN_CODE, 0                     ; cstr as in options.txt
.set LN_LABEL, 8                    ; cstr
.set LN_RTL, 16                     ; u32 1 = written from right to left
.set LN_SIZE, 24
.set LH_LIST, 0                     ; -> x0 LN*, w1 how many
.set LH_SET, 1                      ; x1 cstr code -> w0 1, or 0: it could not be read

; Advancements. screens.s asks advui.s through _ui_adv: fn(w0 AQ_*). advui.s asks where they are through _av_own (advown.s, our
; own world) or _av_srv (advwire.s, a server): fn(w0 AS_*, x1)
.set AQ_OPEN, 0
.set AQ_BACK, 1                     ; draws what is under the buttons
.set AQ_OVER, 2                     ; and what is over them
.set AQ_DOWN, 3                     ; the left button, on no button
.set AQ_UP, 4
.set AQ_WHEEL, 5                    ; s0 lines, up positive
.set AQ_CLOSE, 6
; packui.s is asked in the same way through _ui_packs: fn(w0 AQ_*, x1 cstr of the search field, w2, s0). w2: AQ_BACK the widget with
; the focus or -1, AQ_CLOSE 1 when everything closes and nothing is kept
.set AQ_COVER, 7                    ; after everything else: what covers the picture while packs are read
.set AQ_FOLDER, 8                   ; open the folder of the packs
.set AS_LIST, 0                     ; -> x0 AV*, w1 how many. Asked in every frame
.set AS_OPEN, 1                     ; the screen opens
.set AS_TAB, 2                      ; x1 cstr id: the player chose that tab
.set AS_CLOSED, 3
; AV: an advancement as the screen needs it. A list is complete: every parent is in it, and no advancement is its own ancestor
.set AV_ID, 0                       ; cstr
.set AV_TITLE, 8                    ; cstr, with color codes
.set AV_DESC, 16
.set AV_BACK, 24                    ; cstr for _gui_texd, or 0: no tab of its own
.set AV_ICON, 32                    ; SK
.set AV_PARENT, 64                  ; i32 index or -1
.set AV_KID, 68                     ; i32 the first child or -1
.set AV_NEXT, 72                    ; i32 the next with the same parent or -1
.set AV_UP, 76                      ; i32 the screen's own: nearest ancestor that is drawn
.set AV_X, 80                       ; i32 pixels in the tree
.set AV_Y, 84
.set AV_FRAME, 88                   ; u32 0 task, 1 challenge, 2 goal
.set AV_FLAGS, 92                   ; u32 AVF_*
.set AV_GOT, 96                     ; u32 requirements met
.set AV_TOTAL, 100                  ; u32 requirements
.set AV_LAST, 104                   ; i32 for whoever makes the list: the last child
.set AV_SIZE, 112
.set AVF_SHOWN, 1                   ; has a display
.set AVF_HIDDEN, 2
.set AVF_DONE, 4
.set AVF_VISIBLE, 8                 ; the player may see it
.set AVF_TOAST, 16

; Links in the chat. screens.s asks chatlink.s through _ui_link: fn(w0 LQ_*, x1, x2, x3)
.set LQ_NEW, 0                      ; w1 slot: another message takes it
.set LQ_CLEAR, 1
.set LQ_SAY, 2                      ; x1 cstr, w2 flags, x3 const PP*: what _ui_chat does, with colors and links
.set LQ_HIT, 3                      ; w1 slot, x2 cstr message, x3 a place in it -> x0 const LK* or 0
.set LQ_OPEN, 4                     ; x1 cstr: a link the player agreed to open
.set LQ_PAGE, 5                     ; x1 const SK* a book, w2 page from 0 -> x0 cstr its text with codes, w1 how many pages, w2 the
                                    ; nearest page there is. The text stays until the next call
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
