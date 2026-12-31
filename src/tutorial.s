; The tutorial: the hints for a new player at the top right (move, look around, find and punch a tree, open the inventory,
; make planks) and the one about other players. The same as game/interface/tutorial.rs of reference/horizon, with
; Slide of toasts.rs. The step is the option tutorialStep, joinedFirstServer says that the other hint was shown.
;   _tut_reset()                 a world or a server is entered: at its first tick the step is read and old hints go
;   _tut_tick(const PL*, w1 1 = a server's or open for others) -> w0 1: _tut_look wants to know what is in front
;   _tut_look(w0 state)          the block in front, when there is one and no entity before it
;   _tut_turn(d0, d1)            the mouse turned the player, in Entity.turn units (degrees / 0.15)
;   _tut_inventory()             the key of the inventory opens it now
;   _tut_mining(w0 state, s0)    own world, each tick: how far the block in front is broken, 0 = nobody mines
;   _tut_stop()                  own world: a screen opened, which ends the mining
;   _tut_dig(w0 state, s0)       Tutorial.onDestroyBlock: 0..1, 1 broken, -1 given up
;   _tut_social()                the screen with the other players opens: its hint has done its work
;   _tut_slots() -> w0           bits of the toast slots taken here, for toast.s
;   _tut_draw()                  once a frame after _toast_draw
; Nothing of a guest in one's own world comes here: their tutorial is kept by their own game. Main thread only.
; Items are looked at each tick while a step waits for one, instead of when they come: the first tick of each step looks at
; what is there anyway, so both agree.
; Test builds (HARNESS) have no tutorial unless MCASM_TUTORIAL is set: its toasts would be in everybody's pictures.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "ui.inc"
.include "score.inc"

.set GU_W, 32                   ; gui.s
.set GU_NOW, 48
.set TL_SIZE, 24                ; text.s
.set SLOTS, 5                   ; ToastManager.SLOT_COUNT
.set SLIDE, 600                 ; ms, Slide::MS
.set WRAP, 126
.set MAX_LINE, 8                ; of the title, and of what is below it
.set MAX_TOAST, 8
.set KEY_CAP, 64
.set TEXT_CAP, 256
.set WHITE, 0xffffffff

; Step
.set TS_MOVE, 0
.set TS_FIND, 1
.set TS_PUNCH, 2
.set TS_OPEN, 3
.set TS_CRAFT, 4
.set TS_NONE, 5
; Hint, and the rows of hints
.set TH_MOVE, 0
.set TH_LOOK, 1
.set TH_FIND, 2
.set TH_PUNCH, 3
.set TH_OPEN, 4
.set TH_CRAFT, 5
.set TH_SOCIAL, 6

; Tutorial
.set TU_STEP, 0
.set TU_WAIT, 4                 ; ticks of this step
.set TU_MOVED, 8
.set TU_TURNED, 12
.set TU_MOVES, 16               ; ticks with a movement
.set TU_LOOKS, 20
.set TU_MOVEFIN, 24             ; 1 = enough of them, since
.set TU_MOVEAT, 28              ; this TU_WAIT
.set TU_LOOKFIN, 32
.set TU_RESETS, 36              ; how often a log was given up
.set TU_BREAK, 40               ; f32
.set TU_SIZE, 48

; HintToast
.set TT_HINT, 0
.set TT_SLOT, 4                 ; i32, -1 = waits
.set TT_SLOTS, 8
.set TT_WANTED, 12
.set TT_ORIGIN, 16              ; ns of its first update; the times below are ms since
.set TT_START, 24
.set TT_FULLAT, 32
.set TT_FULLY, 40               ; fully_for
.set TT_LAST, 48                ; last_smooth
.set TT_BEGUN, 56
.set TT_SHOW, 60
.set TT_PORTION, 64             ; f32
.set TT_HASPROG, 68
.set TT_PROG, 72                ; f32
.set TT_SMOOTH, 76              ; f32
.set TT_HEIGHT, 80
.set TT_TITLE, 88               ; malloc'd
.set TT_TEXT, 96                ; malloc'd
.set TT_SIZE, 112

.zerofill __DATA,__bss,tu,TU_SIZE,3
.zerofill __DATA,__bss,tt,TT_SIZE*MAX_TOAST,3
.zerofill __DATA,__bss,tt_n,4,2
.zerofill __DATA,__bss,tu_open,4,2              ; the numbers of names are known
.zerofill __DATA,__bss,tu_off,4,2               ; a test build without it
.zerofill __DATA,__bss,tu_fresh,4,2             ; a world was entered and not ticked yet
.zerofill __DATA,__bss,tu_mines,4,2             ; the state being mined + 1, 0 = none
.zerofill __DATA,__bss,tu_opt,8,2               ; i32 numbers of the two options, -1 none
.zerofill __DATA,__bss,tu_snd,8,2               ; in, out
.zerofill __DATA,__bss,tu_itag,12,2             ; item tags by IT_*
.zerofill __DATA,__bss,tu_btag,8,2              ; block tags: tree, logs
.set IT_TREE, 0
.set IT_LOG, 4
.set IT_PLANK, 8

.macro LDV r, s
    adrp x17, \s@PAGE
    ldr \r, [x17, \s@PAGEOFF]
.endm
.macro STV r, s
    adrp x17, \s@PAGE
    str \r, [x17, \s@PAGEOFF]
.endm
.macro TOAST r, i
    ADR x16, tt
    mov w17, #TT_SIZE
    umaddl \r, \i, w17, x16
.endm

; what a hint says: the keys of its title and text, its picture, and the options with the keyboard's keys in them
.macro TXT s
    .section __TEXT,__cstring,cstring_literals
Lt\@: .asciz "\s"
    .section __DATA,__const
    .quad Lt\@
.endm
.set HI_TITLE, 0
.set HI_TEXT, 8
.set HI_ICON, 16
.set HI_KEYS, 24                ; cstr[5]: up to four of the title, then the one of the text; 0 none
.set HI_SIZE, 64
.section __DATA,__const
.p2align 3
hints:                          ; by TH_*
    TXT "tutorial.move.title"
    TXT "tutorial.move.description"
    TXT "gui/sprites/toast/movement_keys"
    TXT "key_key.forward"
    TXT "key_key.left"
    TXT "key_key.back"
    TXT "key_key.right"
    TXT "key_key.jump"
    TXT "tutorial.look.title"
    TXT "tutorial.look.description"
    TXT "gui/sprites/toast/mouse"
    .quad 0, 0, 0, 0, 0
    TXT "tutorial.find_tree.title"
    TXT "tutorial.find_tree.description"
    TXT "gui/sprites/toast/tree"
    .quad 0, 0, 0, 0, 0
    TXT "tutorial.punch_tree.title"
    TXT "tutorial.punch_tree.description"
    TXT "gui/sprites/toast/tree"
    .quad 0, 0, 0, 0
    TXT "key_key.attack"
    TXT "tutorial.open_inventory.title"
    TXT "tutorial.open_inventory.description"
    TXT "gui/sprites/toast/recipe_book"
    .quad 0, 0, 0, 0
    TXT "key_key.inventory"
    TXT "tutorial.craft_planks.title"
    TXT "tutorial.craft_planks.description"
    TXT "gui/sprites/toast/wooden_planks"
    .quad 0, 0, 0, 0, 0
    TXT "tutorial.socialInteractions.title"
    TXT "tutorial.socialInteractions.description"
    TXT "gui/sprites/pause_menu/other_players"
    .quad 0, 0, 0, 0
    TXT "key_key.otherPlayers"
.if (. - hints) != 7*HI_SIZE
.error "a hint has the wrong length"
.endif

.text
.p2align 2

; ---------------------------------------------------------------- the steps

; set_step(w0 TS_*) -> w0 1 when it is another one: everything counts from 0, and the option is written at once
set_step:
    ADR x9, tu
    ldr w10, [x9, #TU_STEP]
    cmp w10, w0
    b.ne start
    mov w0, #0
    ret
; start(w0 TS_*): Tutorial::new and persist_tutorial_step
start:
    ENTER
    mov w19, w0
    bl fresh
    LDV w0, tu_opt
    mov w1, w19
    bl keep
    mov w0, #1
    LEAVE
; fresh(w0 TS_*): Tutorial::new. Leaf
fresh:
    ADR x9, tu
    movi v0.2d, #0
    stp q0, q0, [x9]
    str q0, [x9, #32]
    str w0, [x9, #TU_STEP]
    ret
; keep(w0 number of an option, w1 value): sets it and writes options.txt
keep:
    ENTER
    tbnz w0, #31, 9f
    mov w9, w0
    mov w2, w1
    mov w1, w9
    GOT x9, _ui
    ldr x0, [x9, #UI_OPT]
    cbz x0, 9f
    bl _opt_set_i
    bl _cl_save_options
9:  LEAVE

; option(w0 its number, w1 when there is none) -> w0
option:
    tbnz w0, #31, 8f
    GOT x9, _ui
    ldr x9, [x9, #UI_OPT]
    cbz x9, 8f
    mov w1, w0
    mov x0, x9
    b _opt_i
8:  mov w0, w1
    ret

; open(): the numbers of names, once
open:
    LDV w9, tu_open
    cbz w9, 1f
    ret
1:  ENTER
    mov w9, #1
    STV w9, tu_open
.ifdef HARNESS
    CSTR x0, "MCASM_TUTORIAL"
    bl _getenv
    cmp x0, #0
    cset w9, eq
    STV w9, tu_off
.endif
    ADR x19, tu_opt
    CSTR x0, "tutorialStep"
    bl _opt_find
    str w0, [x19]
    CSTR x0, "joinedFirstServer"
    bl _opt_find
    str w0, [x19, #4]
    ADR x19, tu_snd
    CSTR x0, "minecraft:ui.toast.in"
    bl _snd_find
    str w0, [x19]
    CSTR x0, "minecraft:ui.toast.out"
    bl _snd_find
    str w0, [x19, #4]
    ADR x19, tu_itag
    ADR x20, tu_btag
    mov w0, #1
    CSTR x1, "minecraft:completes_find_tree_tutorial"
    bl _tag_find
    str w0, [x19, #IT_TREE]
    mov w0, #1
    CSTR x1, "minecraft:logs"
    bl _tag_find
    str w0, [x19, #IT_LOG]
    mov w0, #1
    CSTR x1, "minecraft:planks"
    bl _tag_find
    str w0, [x19, #IT_PLANK]
    mov w0, #0
    CSTR x1, "minecraft:completes_find_tree_tutorial"
    bl _tag_find
    str w0, [x20, #IT_TREE]
    mov w0, #0
    CSTR x1, "minecraft:logs"
    bl _tag_find
    str w0, [x20, #IT_LOG]
    LEAVE

FN _tut_reset
    mov w9, #1
    STV w9, tu_fresh
    STV wzr, tu_mines
    ret

; begin(): reset_tutorial, when a world was entered
begin:
    LDV w9, tu_fresh
    cbnz w9, 1f
    ret
1:  ENTER
    STV wzr, tu_fresh
2:  LDV w0, tt_n
    cbz w0, 3f
    sub w0, w0, #1
    bl remove
    b 2b
3:  LDV w0, tu_opt
    mov w1, #TS_NONE
    bl option
    mov w9, #TS_NONE
    cmp w0, #TS_NONE
    csel w0, w0, w9, lo             ; Step::from_option
    bl fresh
    LEAVE

; have() -> w0 bit 0 something that ends the search for a tree, 1 a log, 2 planks: what the player has, armour and the other
; hand too
have:
    ENTER
    GOT x9, _ui
    ldr x19, [x9, #UI_INV]
    mov w20, #0
    cbz x19, 9f
    ADR x22, tu_itag
    mov w21, #IV_N
1:  ldp w23, w9, [x19], #SK_SIZE
    cmp w9, #0
    b.le 2f
    cbz w23, 2f
.irp b, 0, 1, 2
    ldr w0, [x22, #4*\b]
    mov w1, w23
    bl _tag_has
    orr w20, w20, w0, lsl #\b
.endr
2:  subs w21, w21, #1
    b.ne 1b
9:  mov w0, w20
    LEAVE

; counted(w0 SBT_*, w1 tag) -> w0 1 when the player's statistics have something of the tag
counted:
    ENTER 16
    mov w19, w0
    mov w20, w1
    tbnz w1, #31, 8f
    mov w0, #SEC_TAGS
    mov x1, sp
    bl _pack_sec
    cbz x0, 8f
    add x9, x0, w20, uxtw #4
    ldp w21, w22, [x9, #TG_FIRST]
    mov w0, #SEC_TAGIDS
    mov x1, #0
    bl _pack_sec
    cbz x0, 8f
    add x21, x0, w21, uxtw #2
1:  cbz w22, 8f
    sub w22, w22, #1
    mov w0, w19
    ldr w1, [x21], #4
    bl _stat_get
    cmp w0, #0
    b.le 1b
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

FN _tut_tick
    ENTER
    mov x20, x0
    mov w21, w1
    bl open
    LDV w9, tu_off
    cbnz w9, 8f
    bl begin
    ADR x19, tu
    ; Minecraft.tick: the first time where others can be
    cbz w21, 1f
    ADR x22, tu_opt
    ldr w0, [x22, #4]
    mov w1, #1
    bl option
    cbnz w0, 1f
    mov w0, #TH_SOCIAL
    mov w1, #1
    movi d0, #0
    bl more
    ldr w0, [x22, #4]
    mov w1, #1
    bl keep
1:  ldr w9, [x20, #PL_INPUT]
    mov w10, #IN_FWD|IN_BACK|IN_LEFT|IN_RIGHT|IN_JUMP
    tst w9, w10
    b.eq 2f
    mov w9, #1
    str w9, [x19, #TU_MOVED]
2:  ldr w22, [x19, #TU_STEP]
    ldr w9, [x20, #PL_MODE]
    cmp w9, #GM_SURVIVAL
    cset w23, eq
    ldr w24, [x19, #TU_WAIT]
    adds w24, w24, #1
    csinv w24, w24, wzr, cc
    str w24, [x19, #TU_WAIT]
    cbnz w22, 5f
    ; Movement
    ldp w9, w10, [x19, #TU_MOVED]
    str xzr, [x19, #TU_MOVED]
    ldp w11, w12, [x19, #TU_MOVES]
    add w11, w11, w9
    add w12, w12, w10
    stp w11, w12, [x19, #TU_MOVES]
    ldr w13, [x19, #TU_MOVEFIN]
    cmp w11, #40
    ccmp w13, #0, #0, hi
    b.ne 3f
    mov w13, #1
    stp w13, w24, [x19, #TU_MOVEFIN]
3:  ldr w14, [x19, #TU_LOOKFIN]
    cmp w12, #40
    csinc w14, w14, wzr, ls
    str w14, [x19, #TU_LOOKFIN]
    tst w13, w14
    b.eq 7f
    cmp w23, #0
    mov w0, #TS_FIND
    mov w9, #TS_NONE
    csel w0, w0, w9, ne
    bl set_step
    b 7f
5:  cmp w22, #TS_NONE
    b.hs 8f
    cbnz w23, 6f
    mov w0, #TS_NONE
    bl set_step
    b 8f
6:  cmp w22, #TS_OPEN
    b.eq 7f
    bl have
    mov w25, w0
    cmp w24, #1
    b.ne 63f
    ; the first tick: also what was done before
    cmp w22, #TS_CRAFT
    b.eq 61f
    ADR x9, tu_btag
    ldr w1, [x9, #IT_TREE]
    mov w0, #SBT_MINED
    bl counted
    orr w25, w25, w0
    orr w25, w25, w0, lsl #1
    b 63f
61: ADR x9, tu_itag
    ldr w1, [x9, #IT_PLANK]
    mov w0, #SBT_CRAFTED
    bl counted
    orr w25, w25, w0, lsl #2
63: ; find a tree: bit 0, punch it: bit 1, planks: bit 2
    sub w9, w22, #1
    cmp w22, #TS_CRAFT
    mov w10, #2
    csel w9, w9, w10, ne
    lsr w9, w25, w9
    tbz w9, #0, 7f
    mov w0, #TS_CRAFT
    mov w9, #TS_NONE
    csel w0, w0, w9, ne
    bl set_step
7:  ldr w9, [x19, #TU_STEP]
    cmp w9, #TS_FIND
    cset w0, eq
    LEAVE
8:  mov w0, #0
    LEAVE

FN _tut_look
    ADR x9, tu
    ldr w9, [x9, #TU_STEP]
    cmp w9, #TS_FIND
    b.eq 1f
    ret
1:  ENTER
    ADR x9, tu_btag
    ldr w1, [x9, #IT_TREE]
    bl tagged
    cbz w0, 9f
    mov w0, #TS_PUNCH
    bl set_step
9:  LEAVE

; tagged(w0 state, w1 block tag) -> w0
tagged:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w0, #SEC_STATES
    mov x1, #0
    bl _pack_sec
    cbz x0, 9f
    mov w9, #ST_SIZE
    umaddl x9, w19, w9, x0
    ldrh w1, [x9, #ST_BLOCK]
    mov w0, w20
    bl _tag_has
9:  LEAVE

FN _tut_turn
    MOV64 x9, 0x3f847ae147ae147b    ; 0.01
    fmov d2, x9
    fabs d0, d0
    fabs d1, d1
    fcmp d0, d2
    fccmp d1, d2, #0, le
    b.le 1f
    ENTER
    bl open
    bl begin                        ; before the world's first tick too
    mov w9, #1
    ADR x10, tu
    str w9, [x10, #TU_TURNED]
    LEAVE
1:  ret

FN _tut_inventory
    ADR x9, tu
    ldr w9, [x9, #TU_STEP]
    cmp w9, #TS_OPEN
    b.ne 1f
    mov w0, #TS_CRAFT
    b set_step
1:  ret

FN _tut_mining
    fcmp s0, #0.0
    b.gt 1f
    STV wzr, tu_mines
    ret
1:  add w9, w0, #1
    STV w9, tu_mines
    b _tut_dig
FN _tut_stop
    LDV w0, tu_mines
    cbz w0, 1f
    STV wzr, tu_mines
    sub w0, w0, #1
    fmov s0, #-1.0
    b _tut_dig
1:  ret

; Tutorial::destroy
FN _tut_dig
    ADR x9, tu
    ldr w9, [x9, #TU_STEP]
    cmp w9, #TS_PUNCH
    b.eq 1f
    ret
1:  ENTER
    fmov s8, s0
    ADR x9, tu_btag
    ldr w1, [x9, #IT_LOG]
    bl tagged
    ADR x19, tu
    cbz w0, 3f
    fcmp s8, #0.0
    b.le 2f
    str s8, [x19, #TU_BREAK]
    fmov s0, #1.0
    fcmp s8, s0
    b.lt 9f
    mov w0, #TS_OPEN
    bl set_step
    b 9f
2:  ldr w9, [x19, #TU_RESETS]
    adds w9, w9, #1
    csinv w9, w9, wzr, cc
    str w9, [x19, #TU_RESETS]
3:  str wzr, [x19, #TU_BREAK]
9:  LEAVE

; hint() -> w0 TH_* or -1, w1 1 = with a bar, s0 how full. Tutorial::hint. Leaf
hint:
    ADR x9, tu
    ldp w10, w11, [x9, #TU_STEP]
    movi d0, #0
    mov w1, #0
    cbnz w10, 2f
    cmp w11, #100
    b.lo 9f
    ldp w12, w13, [x9, #TU_MOVEFIN]
    mov w14, #40
    ucvtf s2, w14
    mov w1, #1
    cbnz w12, 1f
    mov w0, #TH_MOVE
    ldr w12, [x9, #TU_MOVES]
    b 8f
1:  ldr w12, [x9, #TU_LOOKFIN]
    cbnz w12, 9f
    subs w13, w11, w13
    csel w13, w13, wzr, hs
    cmp w13, #20
    b.lo 9f
    mov w0, #TH_LOOK
    ldr w12, [x9, #TU_LOOKS]
8:  ucvtf s0, w12
    fdiv s0, s0, s2
    ret
2:  cmp w10, #TS_PUNCH
    b.eq 3f
    mov w12, #6000
    mov w0, #TH_FIND
    cmp w10, #TS_FIND
    b.eq 4f
    mov w12, #600
    mov w0, #TH_OPEN
    cmp w10, #TS_OPEN
    b.eq 4f
    mov w12, #1200
    mov w0, #TH_CRAFT
    cmp w10, #TS_CRAFT
    b.ne 9f
4:  cmp w11, w12
    b.lo 9f
    ret
3:  ldr w12, [x9, #TU_RESETS]
    mov w13, #600
    cmp w11, w13
    ccmp w12, #3, #0, lo
    b.ls 31f
    b 32f
31: cmp w11, w13
    b.lo 9f
32: mov w0, #TH_PUNCH
    mov w1, #1
    ldr s0, [x9, #TU_BREAK]
    ret
9:  mov w0, #-1
    mov w1, #0
    ret

; ---------------------------------------------------------------- the toasts

FN _tut_social
    LDV w10, tt_n
    ADR x9, tt
1:  cbz w10, 2f
    ldr w11, [x9, #TT_HINT]
    cmp w11, #TH_SOCIAL
    b.ne 11f
    str wzr, [x9, #TT_WANTED]
11: add x9, x9, #TT_SIZE
    sub w10, w10, #1
    b 1b
2:  ret

FN _tut_slots
    LDV w10, tt_n
    ADR x9, tt
    mov w0, #0
1:  cbz w10, 2f
    ldp w11, w12, [x9, #TT_SLOT]
    add x9, x9, #TT_SIZE
    sub w10, w10, #1
    tbnz w11, #31, 1b
    mov w13, #1
    lsl w13, w13, w12
    sub w13, w13, #1
    lsl w13, w13, w11
    orr w0, w0, w13
    b 1b
2:  ret

; remove(w0 number)
remove:
    ENTER
    mov w20, w0
    TOAST x19, w0
    ldr x0, [x19, #TT_TITLE]
    bl _free
    ldr x0, [x19, #TT_TEXT]
    bl _free
    LDV w9, tt_n
    sub w9, w9, #1
    STV w9, tt_n
    sub w9, w9, w20
    mov w10, #TT_SIZE
    umull x2, w9, w10
    mov x0, x19
    add x1, x19, #TT_SIZE
    bl _memmove
    LEAVE

; label(x0 out[KEY_CAP], x1 cstr option of a key or 0) -> x0 out: what stands on the key. keybinds.rs display_name
label:
    ENTER
    mov x19, x0
    strb wzr, [x19]
    cbz x1, 9f
    mov x0, x1
    bl _opt_find
    tbnz w0, #31, 9f
    mov w1, w0
    GOT x9, _ui
    ldr x0, [x9, #UI_OPT]
    cbz x0, 9f
    bl _opt_s
    cbz x0, 9f
    mov x20, x0
    bl _gui_tr_or0
    cbnz x0, 3f
    mov x0, x20
    mov w1, #'.'
    bl _strrchr
    cmp x0, #0
    csinc x0, x20, x0, eq
    ldrb w9, [x0]
    ldrb w10, [x0, #1]
    sub w11, w9, #'a'
    cmp w11, #26
    ccmp w10, #0, #0, lo
    b.ne 3f
    sub w9, w9, #32                 ; one letter: a capital
    strh w9, [x19]
    b 9f
3:  mov x1, x0
    mov x0, x19
    mov x2, #KEY_CAP
    bl _strlcpy
9:  mov x0, x19
    LEAVE

; more(w0 TH_*, w1 with a bar, s0 how full): tutorial_toast, at the end of the list. Without room for it nothing comes
.set MO_ARGS, 0
.set MO_KEYS, 40
.set MO_TEXT, MO_KEYS+5*KEY_CAP+8
.set MO_LINES, MO_TEXT+TEXT_CAP
.set MO_SIZE, (MO_LINES+MAX_LINE*TL_SIZE+15)&~15
more:
    ENTER MO_SIZE
    fmov s8, s0
    mov w20, w0
    mov w21, w1
    LDV w9, tt_n
    cmp w9, #MAX_TOAST
    b.hs 9f
    TOAST x19, w9
    add w9, w9, #1
    STV w9, tt_n
    mov x0, x19
    mov x1, #TT_SIZE
    bl _bzero
    mov w9, #-1
    stp w20, w9, [x19, #TT_HINT]
    mov w9, #1
    str w9, [x19, #TT_WANTED]
    str w21, [x19, #TT_HASPROG]
    str s8, [x19, #TT_PROG]
    ADR x22, hints
    add x22, x22, x20, lsl #6
    mov w23, #0
1:  add x24, sp, #MO_KEYS
    add x0, x24, x23, lsl #6
    add x9, sp, #MO_ARGS
    str x0, [x9, x23, lsl #3]
    add x9, x22, #HI_KEYS
    ldr x1, [x9, x23, lsl #3]
    bl label
    add w23, w23, #1
    cmp w23, #5
    b.lo 1b
    ldr x0, [x22, #HI_TITLE]
    add x3, sp, #MO_ARGS
    mov w4, #4
    bl 7f
    str x0, [x19, #TT_TITLE]
    mov w24, w1
    ldr x0, [x22, #HI_TEXT]
    add x3, sp, #MO_ARGS+32
    mov w4, #1
    bl 7f
    str x0, [x19, #TT_TEXT]
    add w24, w24, w1
    cmp w24, #2
    mov w9, #2
    csel w24, w24, w9, hi
    mov w9, #11
    mov w10, #10
    madd w9, w24, w9, w10           ; its height
    str w9, [x19, #TT_HEIGHT]
    add w9, w9, #31
    lsr w9, w9, #5
    str w9, [x19, #TT_SLOTS]
9:  LEAVE
    ; the text x0 with the keys x3[w4] -> x0 a copy, w1 its lines
7:  mov x28, x30
    mov x25, x3
    mov w26, w4
    bl _gui_tr
    mov x2, x0
    add x0, sp, #MO_TEXT
    mov x1, #TEXT_CAP
    mov x3, x25
    mov w4, w26
    bl _gui_fmt
    add x0, sp, #MO_TEXT
    bl _strdup
    mov x25, x0
    mov w1, #WRAP
    mov w2, #MAX_LINE
    add x3, sp, #MO_LINES
    bl _text_wrap
    mov w1, w0
    mov x0, x25
    ret x28

; slide(x0 TT*, x1 now ms) -> w0 1 when it turned: then w1 1 in, 0 out; w2 1 when it has gone. Slide::update, and what the
; toast wants. Leaf
slide:
    mov w12, #SLIDE
    ldp w10, w9, [x0, #TT_BEGUN]
    mov w15, w9                     ; how it was
    cbnz w10, 1f
    mov w9, #1
    str w9, [x0, #TT_BEGUN]
    str x1, [x0, #TT_START]
1:  ldr x10, [x0, #TT_START]
    sub x11, x1, x10                ; since then
    ldr x13, [x0, #TT_FULLAT]
    cmp w9, #0
    ccmp x11, x12, #0, ne
    csel x13, x1, x13, le
    str x13, [x0, #TT_FULLAT]
    sub x13, x1, x13
    str x13, [x0, #TT_FULLY]
    scvtf s0, x11
    ucvtf s1, w12
    fdiv s0, s0, s1
    fmov s2, #1.0
    movi d3, #0
    fmaxnm s0, s0, s3
    fminnm s0, s0, s2
    fmul s0, s0, s0
    fsub s4, s2, s0
    cmp w9, #0
    fcsel s0, s0, s4, ne
    str s0, [x0, #TT_PORTION]
    ldr w10, [x0, #TT_WANTED]
    cmp w10, #0
    cset w10, ne
    ldr w14, [x0, #TT_HINT]
    cmp w14, #TH_SOCIAL
    b.ne 2f
    mov w14, #8000                  ; social_hint_progress
    cmp x13, x14
    csel w10, w10, wzr, le
2:  cmp w10, w9
    b.eq 4f
    mov w9, w10
    fsub s4, s2, s0
    fmul s4, s4, s1
    fcvtzs x10, s4
    sub x10, x1, x10
    str x10, [x0, #TT_START]
    sub x11, x1, x10
4:  str w9, [x0, #TT_SHOW]
    cmp w9, #0
    ccmp x11, x12, #4, eq
    cset w2, gt
    mov w1, w9
    cmp w9, w15
    cset w0, ne
    ret

; bar(TT*): what the bar shows, after slide. Leaf
bar:
    ldr x9, [x0, #TT_FULLY]
    ldr w10, [x0, #TT_HINT]
    cmp w10, #TH_SOCIAL
    fmov s3, #1.0
    b.ne 1f
    scvtf s0, x9
    mov w10, #8000
    ucvtf s1, w10
    fdiv s0, s0, s1
    fminnm s0, s0, s3
    stp s0, s0, [x0, #TT_PROG]
    ret
1:  ldr w10, [x0, #TT_HASPROG]
    cbz w10, 2f
    ldr x10, [x0, #TT_LAST]
    str x9, [x0, #TT_LAST]
    sub x10, x9, x10
    scvtf s0, x10
    mov w10, #100
    ucvtf s1, w10
    fdiv s0, s0, s1
    movi d2, #0
    fmaxnm s0, s0, s2
    fminnm s0, s0, s3               ; delta
    ldp s1, s2, [x0, #TT_PROG]
    fsub s1, s1, s2
    fmul s1, s1, s0
    fadd s2, s2, s1
    str s2, [x0, #TT_SMOOTH]
2:  ret

; draw_tutorial_toasts
FN _tut_draw
    LDV w9, tu_open
    cbnz w9, 1f
    ret
1:  ENTER
    bl hint
    mov w19, w0
    mov w20, w1
    fmov s8, s0
    ; those that are there: does the tutorial still want them
    LDV w21, tt_n
    ADR x22, tt
    mov w23, #0                     ; it has the one it wants
2:  cbz w21, 3f
    ldr w9, [x22, #TT_HINT]
    cmp w9, #TH_SOCIAL
    b.eq 22f
    cmp w9, w19
    cset w10, eq
    str w10, [x22, #TT_WANTED]
    b.ne 22f
    mov w23, #1
    str w20, [x22, #TT_HASPROG]
    str s8, [x22, #TT_PROG]
22: add x22, x22, #TT_SIZE
    sub w21, w21, #1
    b 2b
3:  orr w9, w23, w19, lsr #31
    cbnz w9, 4f
    mov w0, w19
    mov w1, w20
    fmov s0, s8
    bl more
4:  LDV w9, tt_n
    cbz w9, 9f
    bl _toast_slots
    mov w21, w0
    bl _tut_slots
    orr w21, w21, w0
    ; the lowest slots that are free side by side
    LDV w23, tt_n
    ADR x22, tt
5:  ldp w9, w10, [x22, #TT_SLOT]
    ldr w11, [x22, #TT_WANTED]
    tbz w9, #31, 53f
    cbz w11, 53f
    mov w12, #1
    lsl w12, w12, w10
    sub w12, w12, #1
    mov w13, #0
51: add w14, w13, w10
    cmp w14, #SLOTS
    b.hi 53f
    lsl w15, w12, w13
    tst w21, w15
    b.eq 52f
    add w13, w13, #1
    b 51b
52: str w13, [x22, #TT_SLOT]
    orr w21, w21, w15
53: add x22, x22, #TT_SIZE
    subs w23, w23, #1
    b.ne 5b
    ; time goes on for those with a slot
    GOT x9, _gui
    ldr x24, [x9, #GU_NOW]
    GOT x9, _ui
    ldr w25, [x9, #UI_FLAGS]
    mov w23, #0
6:  LDV w9, tt_n
    cmp w23, w9
    b.hs 9f
    TOAST x22, w23
    ldr w9, [x22, #TT_SLOT]
    tbz w9, #31, 61f
    ldr w9, [x22, #TT_WANTED]
    cbz w9, 63f
    b 68f
61: ldr w9, [x22, #TT_BEGUN]
    cbnz w9, 62f
    str x24, [x22, #TT_ORIGIN]
62: ldr x9, [x22, #TT_ORIGIN]
    sub x1, x24, x9
    MOV32 w9, 1000000
    udiv x1, x1, x9
    mov x0, x22
    bl slide
    mov w26, w2
    cbz w0, 64f
    ADR x9, tu_snd
    eor w10, w1, #1
    ldr w0, [x9, w10, uxtw #2]
    tbnz w0, #31, 64f
    fmov s0, #1.0
    fmov s1, #1.0
    bl _se_play_ui
64: cbz w26, 65f
63: mov w0, w23
    bl remove
    b 6b
65: mov x0, x22
    bl bar
    tst w25, #UF_NOHUD
    b.ne 68f
    ldr s0, [x22, #TT_PORTION]
    fcmp s0, #0.0
    b.eq 68f                        ; outside
    mov x0, x22
    bl draw
68: add w23, w23, #1
    b 6b
9:  LEAVE

; draw(TT*)
.set DR_SIZE, MAX_LINE*TL_SIZE
draw:
    ENTER DR_SIZE
    mov x19, x0
    bl _gui_push
    GOT x9, _gui
    ldr w9, [x9, #GU_W]
    ldr s0, [x19, #TT_PORTION]
    mov w10, #160
    ucvtf s1, w10
    fmul s0, s1, s0
    scvtf s1, w9
    fsub s0, s1, s0
    ldr w9, [x19, #TT_SLOT]
    lsl w9, w9, #5
    ucvtf s1, w9
    bl _gui_move
    CSTR x0, "gui/sprites/toast/tutorial"
    bl _gui_tex
    mov w1, #0
    mov w2, #0
    mov w3, #160
    ldr w4, [x19, #TT_HEIGHT]
    mov w5, #WHITE
    bl _gui_sprite
    ldr w9, [x19, #TT_HINT]
    ADR x10, hints
    add x10, x10, x9, lsl #6
    ldr x0, [x10, #HI_ICON]
    bl _gui_tex
    mov w1, #6
    mov w2, #6
    mov w3, #20
    mov w4, #20
    mov w5, #WHITE
    bl _gui_sprite
    ; a title and a text are two lines at least, so they always begin at 7
    mov w20, #7
    ldr x0, [x19, #TT_TITLE]
    MOV32 w21, 0xff500050
    bl 7f
    ldr x0, [x19, #TT_TEXT]
    mov w21, #0xff000000
    bl 7f
    ldr w9, [x19, #TT_HASPROG]
    cbz w9, 9f
    ldr w9, [x19, #TT_HEIGHT]
    sub w20, w9, #4
    mov w0, #3
    mov w1, w20
    mov w2, #154
    mov w3, #1
    mov w4, #WHITE
    bl _gui_fill
    ldp s0, s1, [x19, #TT_PROG]
    movi d2, #0
    fcmp s1, s2
    b.le 9f
    fcmp s0, s1
    MOV32 w21, 0xff005500
    MOV32 w9, 0xff550000            ; as Horizon has it, whose colours have red in the low byte like ours
    csel w21, w21, w9, ge
    fmov s0, #1.0
    fminnm s8, s1, s0
    fmov s0, #3.0
    scvtf s1, w20
    bl _gui_move
    fmov s0, s8                     ; not in whole pixels
    fmov s1, #1.0
    bl _gui_stretch
    mov w0, #0
    mov w1, #0
    mov w2, #154
    mov w3, #1
    mov w4, w21
    bl _gui_fill
9:  bl _gui_pop
    LEAVE
    ; the lines of x0 at y w20 in the colour w21; w20 goes on
7:  mov x28, x30
    mov w1, #WRAP
    mov w2, #MAX_LINE
    mov x3, sp
    bl _text_wrap
    mov w22, w0
    mov x23, sp
71: cbz w22, 72f
    mov x0, x23
    mov w1, #30
    mov w2, w20
    mov w3, w21
    mov w4, #0
    bl _text_line
    add x23, x23, #TL_SIZE
    add w20, w20, #11
    sub w22, w22, #1
    b 71b
72: ret x28
