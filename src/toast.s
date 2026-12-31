; Toasts: the boxes that slide in at the top right for a new advancement and for new recipes. Follows ToastManager as
; crates/horizon-client/src/toasts.rs (Slide) and game/interface/advancements/mod.rs (draw_toasts) of reference/horizon have it.
;   _toast_draw(): once a frame over everything else, between _gui_begin and _gui_end. In a world of our own it takes what
;       advance.s puts in _adv_queue. Without a toast it costs a few loads.
;   _toast_advancement(w0 frame 0 task 1 challenge 2 goal, const SK *icon, cstr title): what a server's
;       update_advancements shows. Copies both
;   _toast_recipes(const u32 recipes[], w1 n): recipes that a server's recipe_book_add wants told
;   _toast_clear(): none of these any more: another server
;   _toast_system(w0 SY_*, cstr title, cstr message or 0, w3 ms, w4 colour of the title): a toast of the system, from
;       anywhere and without a world too. Follows SystemToast; toast.inc has the numbers. Copies both
; _adv_world changes when a world opens or closes: what was shown goes with it, but not the toasts of the system.
; The packs of a server and packs that could not be used are asked for here, as server_packs.rs does (_srp_progress, _rl_failed).
; Main thread only. Not here: the toasts of the tutorial and of music.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "ui.inc"
.include "advance.inc"
.include "toast.inc"
.include "srvpack.inc"

.set GU_W, 32                   ; gui.s
.set GU_NOW, 48
.set TL_SIZE, 24                ; text.s
.set SLOTS, 5                   ; ToastManager.SLOT_COUNT
.set SLIDE, 600                 ; ms
.set MAX_TOAST, 160             ; shown and waiting; more than there are advancements with a display
.set MAX_LINE, 16
.set MAX_TRY, 256
.set WHITE, 0xffffffff

.set TS_KIND, 0                 ; 0 an advancement, 1 recipes: there is one of those at most, 2 of the system
.set TS_SLOT, 4                 ; i32, -1 = waits
.set TS_ORIGIN, 8               ; ns of its first update; the times below are ms since
.set TS_START, 16               ; animationStartTime
.set TS_FULLAT, 24              ; becameFullyVisibleAt
.set TS_FULLY, 32               ; fullyVisibleFor
.set TS_LAST, 40                ; RecipeToast.lastChanged
.set TS_PORTION, 48             ; f32: 0 outside, 1 fully in
.set TS_SHOW, 52
.set TS_BEGUN, 56
.set TS_CHANGED, 60
.set TS_FRAME, 64
.set TS_TITLE, 72               ; malloc'd
.set TS_ICON, 80                ; SK
.set TS_SIZE, 112
; kind 2 has instead of the frame and the icon
.set TS_COLOR, 64
.set TS_MSG, 80                 ; malloc'd or 0
.set TS_STAY, 88                ; u32 ms
.set TS_HIDE, 92                ; it has to go
.set TS_ON, 96                  ; there is one

.set RV_STATION, 0              ; item
.set RV_RESULT, 8               ; SK
.set RV_SIZE, 40

.zerofill __DATA,__bss,ts,TS_SIZE*MAX_TOAST,3
.zerofill __DATA,__bss,ts_n,4,2
.zerofill __DATA,__bss,ts_seen,4,2      ; events read of _adv_queue
.zerofill __DATA,__bss,ts_world,4,2     ; _adv_world they belong to
.zerofill __DATA,__bss,ts_open,4,2
.zerofill __DATA,__bss,ts_opt,4,2       ; i32 number of the option, -1 none
.zerofill __DATA,__bss,ts_snd,12,2      ; in, out, challenge_complete
.zerofill __DATA,__bss,ts_station,4*12,2        ; item by RT_*
.zerofill __DATA,__bss,ts_time,8,3      ; f64 how long one stays, ms
.zerofill __DATA,__bss,ts_mult,8,3      ; f64 notificationDisplayTime
.zerofill __DATA,__bss,sy,TS_SIZE*SY_N,3        ; the system's, by SY_*
.zerofill __DATA,__bss,sy_n,4,2         ; how many there are
.zerofill __DATA,__bss,sy_no,4,2        ; the download that sy+SY_DOWNLOAD+3 is about
.zerofill __DATA,__bss,sy_was,SRG_SIZE,3        ; what it says
.zerofill __DATA,__bss,rv,8,3           ; RV[] of the recipe toast
.zerofill __DATA,__bss,rv_n,4,2
.zerofill __DATA,__bss,rv_cap,4,2

.macro LDV r, s
    adrp x17, \s@PAGE
    ldr \r, [x17, \s@PAGEOFF]
.endm
.macro STV r, s
    adrp x17, \s@PAGE
    str \r, [x17, \s@PAGEOFF]
.endm
.macro TOAST r, i
    ADR x16, ts
    mov w17, #TS_SIZE
    umaddl \r, \i, w17, x16
.endm

.section __TEXT,__const
stations:                       ; by RT_*. recipe_book.rs crafting_station
    .asciz "crafting_table"
    .asciz "crafting_table"
    .asciz "furnace"
    .asciz "blast_furnace"
    .asciz "smoker"
    .asciz "campfire"
    .asciz "stonecutter"
    .asciz "smithing_table"
    .asciz "smithing_table"
    .asciz "crafting_table"
    .asciz "crafting_table"
    .asciz "brewing_stand"

.text
.p2align 2

; open(): the toasts of a world that is left go; the numbers of names, once
open:
    GOT x9, _adv_world
    ldr w9, [x9]
    LDV w10, ts_world
    cmp w9, w10
    b.eq 0f
    stp x29, x30, [sp, #-16]!       ; another world, or none any more
    mov x29, sp
    STV w9, ts_world
    STV wzr, ts_seen
    bl _toast_clear
    ldp x29, x30, [sp], #16
0:  LDV w9, ts_open
    cbz w9, 1f
    ret
1:  ENTER 64
    mov w9, #1
    STV w9, ts_open
    ADR x21, ts_snd
    CSTR x0, "minecraft:ui.toast.in"
    bl _snd_find
    str w0, [x21]
    CSTR x0, "minecraft:ui.toast.out"
    bl _snd_find
    str w0, [x21, #4]
    CSTR x0, "minecraft:ui.toast.challenge_complete"
    bl _snd_find
    str w0, [x21, #8]
    CSTR x0, "notificationDisplayTime"
    bl _opt_find
    STV w0, ts_opt
    ADR x19, stations
    ADR x20, ts_station
    mov w22, #12
2:  str x19, [sp]
    add x0, sp, #16
    mov x1, #48
    CSTR x2, "minecraft:%s"
    bl _snprintf
    add x0, sp, #16
    bl _item_find
    cmp w0, #0
    csel w0, w0, wzr, gt
    str w0, [x20], #4
    mov x0, x19
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1
    subs w22, w22, #1
    b.ne 2b
    LEAVE

; more(w0 kind) -> x0 TS* at the end of the queue, or 0
more:
    LDV w10, ts_n
    cmp w10, #MAX_TOAST
    b.hs 8f
    TOAST x9, w10
    add w10, w10, #1
    STV w10, ts_n
    movi v0.2d, #0
.set I, 0
.rept TS_SIZE/16
    str q0, [x9, #I*16]
    .set I, I+1
.endr
    mov w10, #-1
    stp w0, w10, [x9, #TS_KIND]
    mov x0, x9
    ret
8:  mov x0, #0
    ret

FN _toast_advancement
    ENTER
    mov w19, w0
    mov x20, x1
    mov x21, x2
    bl open
    mov w0, #0
    bl more
    cbz x0, 9f
    mov x22, x0
    str w19, [x22, #TS_FRAME]
    mov x0, x21
    bl _strdup
    str x0, [x22, #TS_TITLE]
    add x0, x22, #TS_ICON
    mov x1, x20
    bl _item_copy
9:  LEAVE

; one_adv(w0 advancement): of our own world
one_adv:
    ENTER SK_SIZE
    mov w19, w0
    bl _adv_rec
    mov x20, x0
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov w0, w19
    mov x1, sp
    bl _adv_icon
    ldr w0, [x20, #AD_TITLE]
    bl _pack_str
    bl _gui_tr
    mov x2, x0
    ldr w0, [x20, #AD_FLAGS]
    ubfx w0, w0, #ADF_FRAME, #2
    mov x1, sp
    bl _toast_advancement
    mov x0, sp
    bl _item_clear
    LEAVE

; recipe_book.rs recipe_toast: they join the toast that waits or is shown, or make one
FN _toast_recipes
    ENTER SK_SIZE
    mov x19, x0
    mov w20, w1
    bl open
    LDV w28, rv_n
1:  cbz w20, 5f
    sub w20, w20, #1
    ldr w21, [x19], #4
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov w0, w21
    mov x1, sp
    bl shown_as                     ; -> w0 the station or 0, w1 displays
    cbz w0, 1b
    mov w22, w0
    mov w23, w1
2:  cbz w23, 4f
    sub w23, w23, #1
    LDV w24, rv_n
    LDV w9, rv_cap
    LDV x0, rv
    cmp w24, w9
    b.lo 3f
    lsl w9, w9, #1
    cmp w9, #16
    mov w10, #16
    csel w9, w9, w10, hi
    STV w9, rv_cap
    mov w10, #RV_SIZE
    umull x1, w9, w10
    bl _realloc
    cbz x0, 8f
    STV x0, rv
3:  mov w9, #RV_SIZE
    umaddl x9, w24, w9, x0
    str x22, [x9, #RV_STATION]
    stp xzr, xzr, [x9, #RV_RESULT]
    stp xzr, xzr, [x9, #RV_RESULT+16]
    add x0, x9, #RV_RESULT
    mov x1, sp
    bl _item_copy
    add w24, w24, #1
    STV w24, rv_n
    b 2b
4:  mov x0, sp
    bl _item_clear
    b 1b
5:  LDV w9, rv_n
    cmp w9, w28
    b.eq 9f
                                    ; the one there is
    LDV w10, ts_n
    ADR x0, ts
6:  cbz w10, 7f
    ldr w9, [x0, #TS_KIND]
    cbnz w9, 71f
    add x0, x0, #TS_SIZE
    sub w10, w10, #1
    b 6b
7:  mov w0, #1
    bl more
    cbz x0, 72f
71: mov w9, #1
    str w9, [x0, #TS_CHANGED]
    LEAVE
72: bl rv_clear
9:  LEAVE
8:  CSTR x0, "toast: no memory"
    bl _rt_panic

; shown_as(w0 recipe, x1 SK *out) -> w0 its station or 0, w1 how many displays it has; out is what it makes
.set SW_ING, 16                 ; SK[3]: template, base, material
.set SW_SIZE, 16+3*SK_SIZE
shown_as:
    ENTER SW_SIZE
    mov w19, w0
    mov x20, x1
    mov w0, #SEC_RECIPES
    mov x1, sp
    bl _pack_sec
    cbz x0, 8f
    ldr x9, [sp]
    mov w10, #RC_SIZE
    udiv x9, x9, x10
    cmp x9, w19, uxtw
    b.ls 8f
    umaddl x21, w19, w10, x0
    mov w0, #SEC_RECDATA
    mov x1, #0
    bl _pack_sec
    ldr w9, [x21, #RC_ING]
    add x26, x0, w9, uxtw #2        ; its ingredient words
    ldrb w22, [x21, #RC_TYPE]
    mov w23, #1
    cmp w22, #RT_TRANSMUTE
    b.ne 1f
    ldp w9, w10, [x26, #12]         ; least and most of the material: one display for each
    subs w23, w10, w9
    csinc w23, wzr, w23, lt
1:  cmp w22, #RT_BREWING            ; no display of its own
    b.eq 8f
    cmp w22, #RT_SMITHING_TRIM
    b.eq 3f
    mov w0, w19
    mov x1, x20
    bl _recipe_result
    cbnz w0, 2f
    cmp w22, #RT_TRANSMUTE          ; without a result it keeps its first ingredient
    b.ne 8f
    ldr w0, [x26]
    mov x1, sp
    bl _recipe_ing_ids
    ldr w9, [sp]
    cbz w9, 8f
    ldr w1, [x0]
    mov x0, x20
    mov w2, #1
    bl _item_set
2:  ADR x9, ts_station
    ldr w0, [x9, w22, uxtw #2]
    mov w1, w23
    LEAVE
    ; SmithingTrimDemoSlotDisplay: some base with some material
3:  mov w24, #MAX_TRY
    movi v0.2d, #0
    add x9, sp, #SW_ING
    stp q0, q0, [x9]
    stp q0, q0, [x9, #32]
    stp q0, q0, [x9, #64]
4:  mov w25, #0
5:  ldr w0, [x26, w25, uxtw #2]
    mov x1, sp
    bl _recipe_ing_ids
    ldr w9, [sp]
    cbz w9, 8f
    mov x27, x0
    mov w0, w9
    bl _arc4random_uniform
    ldr w9, [x27, w0, uxtw #2]
    add x10, sp, #SW_ING
    add x10, x10, x25, lsl #5
    mov w11, #1
    stp w9, w11, [x10]
    add w25, w25, #1
    cmp w25, #3
    b.lo 5b
    add x0, sp, #SW_ING
    add x1, x0, #32
    add x2, x0, #64
    mov x3, x20
    bl _recipe_smith
    cmp w0, w19
    b.eq 2b
    mov x0, x20
    bl _item_clear
    subs w24, w24, #1
    b.ne 4b
8:  mov w0, #0
    mov w1, #0
    LEAVE

; rv_clear(): the recipe toast is gone
rv_clear:
    ENTER
    LDV x19, rv
    LDV w20, rv_n
1:  cbz w20, 2f
    sub w20, w20, #1
    add x0, x19, #RV_RESULT
    bl _item_clear
    add x19, x19, #RV_SIZE
    b 1b
2:  LDV x0, rv
    bl _free
    STV xzr, rv
    STV wzr, rv_n
    STV wzr, rv_cap
    LEAVE

; remove(w0 number)
remove:
    ENTER
    mov w20, w0
    TOAST x19, w0
    ldr w9, [x19, #TS_KIND]
    cbz w9, 1f
    bl rv_clear
1:  ldr x0, [x19, #TS_TITLE]
    bl _free
    add x0, x19, #TS_ICON
    bl _item_clear
    LDV w9, ts_n
    sub w9, w9, #1
    STV w9, ts_n
    sub w9, w9, w20
    mov w10, #TS_SIZE
    umull x2, w9, w10
    mov x0, x19
    add x1, x19, #TS_SIZE
    bl _memmove
    LEAVE

FN _toast_clear
    stp x29, x30, [sp, #-16]!
    mov x29, sp
1:  LDV w0, ts_n
    cbz w0, 2f
    sub w0, w0, #1
    bl remove
    b 1b
2:  ldp x29, x30, [sp], #16
    ret

; take(): what advance.s has for us
take:
    ENTER
    LDV w19, ts_seen
    GOT x20, _adv_queue
    GOT x21, _adv_queued
1:  ldr w9, [x21]
    cmp w19, w9
    b.eq 9f
    sub w10, w9, w19
    cmp w10, #ADV_QUEUE             ; more than it holds: the oldest are lost
    b.ls 2f
    sub w19, w9, #ADV_QUEUE
2:  and w10, w19, #ADV_QUEUE-1
    add x10, x20, w10, uxtw #3
    ldp w9, w0, [x10]
    add w19, w19, #1
    cbnz w9, 3f
    bl one_adv
    b 1b
3:  mov x0, x10
    ldr w1, [x0, #4]
    str w1, [sp, #-16]!
    mov x0, sp
    mov w1, #1
    bl _toast_recipes
    add sp, sp, #16
    b 1b
9:  STV w19, ts_seen
    LEAVE

; slide(x0 TS*, x1 now ms) -> w0 1 when it turned: then w1 1 in, 0 out; w2 1 when it has gone. Slide::update. Leaf
slide:
    mov w12, #SLIDE
    ldp w9, w10, [x0, #TS_SHOW]
    mov w15, w9                     ; how it was
    cbnz w10, 1f
    mov w9, #1
    str w9, [x0, #TS_BEGUN]
    str x1, [x0, #TS_START]
1:  ldr x10, [x0, #TS_START]
    sub x11, x1, x10                ; since then
    ldr x13, [x0, #TS_FULLAT]
    cmp w9, #0
    ccmp x11, x12, #0, ne
    csel x13, x1, x13, le
    str x13, [x0, #TS_FULLAT]
    sub x13, x1, x13
    str x13, [x0, #TS_FULLY]
    scvtf s0, x11
    scvtf s1, w12
    fdiv s0, s0, s1
    fmov s2, #1.0
    movi d3, #0
    fmaxnm s0, s0, s3
    fminnm s0, s0, s2
    fmul s0, s0, s0
    fsub s4, s2, s0
    cmp w9, #0
    fcsel s0, s0, s4, ne
    str s0, [x0, #TS_PORTION]
    ; Toast.update: does it want to stay
    ldr w10, [x0, #TS_KIND]
    mov x14, #0
    cbz w10, 3f
    ldr w10, [x0, #TS_CHANGED]
    ldr x14, [x0, #TS_LAST]
    cbz w10, 3f
    str wzr, [x0, #TS_CHANGED]
    str x13, [x0, #TS_LAST]
    mov x14, x13
3:  sub x14, x13, x14
    scvtf d5, x14
    LDV d6, ts_time
    mov w14, #0
    ldr w16, [x0, #TS_KIND]
    cmp w16, #2
    b.ne 31f
    LDV d7, ts_mult
    ldr w16, [x0, #TS_STAY]         ; its own time, and whether it has to go
    ldr w14, [x0, #TS_HIDE]
    ucvtf d6, w16
    fmul d6, d6, d7
31: fcmp d5, d6
    cset w10, mi
    cmp w14, #0
    csel w10, w10, wzr, eq
    cmp w10, w9
    b.eq 4f
    mov w9, w10
    fsub s4, s2, s0
    fmul s4, s4, s1
    fcvtzs x10, s4
    sub x10, x1, x10
    str x10, [x0, #TS_START]
    sub x11, x1, x10
4:  str w9, [x0, #TS_SHOW]
    cmp w9, #0
    ccmp x11, x12, #4, eq
    cset w2, gt
    mov w1, w9
    cmp w9, w15
    cset w0, ne
    ret

; sound(w0 which of ts_snd)
sound:
    ADR x9, ts_snd
    ldr w0, [x9, w0, uxtw #2]
    tbnz w0, #31, 1f
    fmov s0, #1.0
    fmov s1, #1.0
    b _se_play_ui
1:  ret

; ---------------------------------------------------------------- the toasts of the system

FN _toast_system
    ENTER 16
    mov w19, w0
    mov x20, x1
    mov x21, x2
    stp w3, w4, [sp]
    ADR x22, sy
    mov w9, #TS_SIZE
    umaddl x22, w19, w9, x22
    ldr w23, [x22, #TS_ON]
    mov x0, x20
    bl _strdup
    mov x20, x0
    cbz x21, 1f
    mov x0, x21
    bl _strdup
    mov x21, x0
1:  cbnz w23, 2f
    mov x0, x22                     ; a new one
    mov x1, #TS_SIZE
    bl _bzero
    mov w9, #2
    mov w10, #-1
    stp w9, w10, [x22, #TS_KIND]
    ldp w9, w10, [sp]
    str w9, [x22, #TS_STAY]
    str w10, [x22, #TS_COLOR]
    mov w9, #1
    str w9, [x22, #TS_ON]
    LDV w10, sy_n
    add w10, w10, #1
    STV w10, sy_n
    b 3f
2:  ldr x0, [x22, #TS_TITLE]        ; reset
    bl _free
    ldr x0, [x22, #TS_MSG]
    bl _free
    ldr w10, [sp, #4]
    str w10, [x22, #TS_COLOR]
    mov w9, #1
    str w9, [x22, #TS_CHANGED]
3:  str x20, [x22, #TS_TITLE]
    str x21, [x22, #TS_MSG]
    LEAVE

; sy_free(TS*): it is gone
sy_free:
    ENTER
    mov x19, x0
    ldr w9, [x19, #TS_ON]
    cbz w9, 9f
    ldr x0, [x19, #TS_TITLE]
    bl _free
    ldr x0, [x19, #TS_MSG]
    bl _free
    str wzr, [x19, #TS_ON]
    LDV w9, sy_n
    sub w9, w9, #1
    STV w9, sy_n
9:  LEAVE

; sy_slots() -> w0 the slots they hold, as bits. Leaf
sy_slots:
    ADR x9, sy
    mov w10, #SY_N
    mov w0, #0
1:  ldr w11, [x9, #TS_ON]
    ldr w12, [x9, #TS_SLOT]
    cbz w11, 2f
    tbnz w12, #31, 2f
    mov w13, #1
    lsl w13, w13, w12
    orr w0, w0, w13
2:  add x9, x9, #TS_SIZE
    subs w10, w10, #1
    b.ne 1b
    ret

; packs(): PackNotifier.poll and addResourcePackLoadFailToast: what happened to packs since the last frame
.set PS_NOW, 0                      ; SRG
.set PS_ARGS, 48
.set PS_NUM, 64                     ; two numbers of 24
.set PS_LINE, 112                   ; the title
.set PS_MSG, 368
.set PS_SIZE, 624
packs:
    ENTER PS_SIZE
    bl _rl_failed
    cbz w0, 1f
    CSTR x0, "resourcePack.load_fail"
    bl _gui_tr
    mov x1, x0
    mov w0, #SY_LOAD_FAIL
    mov x2, #0
    mov w3, #SYT_SHORT
    mov w4, #SY_YELLOW
    bl _toast_system
1:  mov x0, sp
    bl _srp_progress
    LDV w9, sy_no
    ADR x19, sy_was
    ADR x20, sy                     ; SY_DOWNLOAD: the newest is the last of the four
    cbnz w0, 2f
    cbz w9, 9f
    STV wzr, sy_no                  ; the connection is over: they are gone at once
    mov w21, #4
11: mov x0, x20
    bl sy_free
    add x20, x20, #TS_SIZE
    subs w21, w21, #1
    b.ne 11b
    b 9f
2:  cmp w0, w9
    b.eq 3f
    STV w0, sy_no                   ; another download: the toasts of those before it go their way
    stp xzr, xzr, [x19]
    stp xzr, xzr, [x19, #16]
    mov x0, x20
    bl sy_free
    mov x0, x20
    add x1, x20, #TS_SIZE
    mov x2, #3*TS_SIZE
    bl _memmove
    str wzr, [x20, #3*TS_SIZE+TS_ON]
3:  add x20, x20, #3*TS_SIZE
    ldr w21, [sp, #SRG_STATE]
    ldp w22, w23, [sp, #SRG_COUNT]
    cbz w22, 9f                     ; nothing was asked for yet
    ldp x24, x25, [sp]              ; bytes, all
    ldr w9, [x19, #SRG_COUNT]
    tbz x24, #63, 31f
    cbz w9, 31f                     ; until the next pack's server answers it shows the last one's bytes
    ldp x24, x25, [x19]
31: ldp x10, x11, [x19]
    ldr w12, [x19, #SRG_STATE]
    cmp x10, x24
    ccmp x11, x25, #0, eq
    ccmp w9, w22, #0, eq
    ccmp w12, w21, #0, eq
    b.eq 9f
    stp x24, x25, [x19]
    str w22, [x19, #SRG_COUNT]
    str w21, [x19, #SRG_STATE]
    cmp w21, #SRGS_FAILED
    b.eq 7f
    cmp w21, #SRGS_DONE
    b.ne 4f
    ldr w9, [x20, #TS_ON]
    cbz w9, 9f
    mov w9, #1
    str w9, [x20, #TS_HIDE]
4:  CSTR x0, "download.pack.title"
    mov w1, w22
    bl 8f
    mov x26, #0                     ; the message
    tbnz x24, #63, 6f
    add x0, sp, #PS_NUM
    add x9, sp, #PS_ARGS
    str x0, [x9]
    cmp x25, #0
    b.le 5f
    mov w9, #100
    mul x9, x24, x9
    udiv x9, x9, x25
    str x9, [sp, #-16]!
    mov x1, #24
    CSTR x2, "%llu"
    bl _snprintf
    add sp, sp, #16
    CSTR x0, "download.pack.progress.percent"
    b 51f
5:  mov x1, x24
    bl human
    CSTR x0, "download.pack.progress.bytes"
51: bl _gui_tr
    mov x2, x0
    add x26, sp, #PS_MSG
    mov x0, x26
    mov x1, #256
    add x3, sp, #PS_ARGS
    mov w4, #1
    bl _gui_fmt
6:  mov w0, #SY_DOWNLOAD+3
    add x1, sp, #PS_LINE
    mov x2, x26
    mov w3, #SYT_SHORT
    mov w4, #SY_YELLOW
    bl _toast_system
9:  LEAVE
7:  CSTR x0, "download.pack.failed"
    ldr w1, [sp, #SRG_FAILED]
    bl 8f
    mov x26, #0
    b 6b
    ; PS_LINE = the text x0 with the numbers w1 and w23
8:  str x30, [sp, #PS_ARGS-8]
    mov x27, x0
    add x0, sp, #PS_NUM
    add x28, x0, #24
    stp x0, x28, [sp, #PS_ARGS]
    stp x1, xzr, [sp, #-16]!
    mov x1, #24
    CSTR x2, "%u"
    bl _snprintf
    str x23, [sp]
    mov x0, x28
    mov x1, #24
    CSTR x2, "%u"
    bl _snprintf
    add sp, sp, #16
    mov x0, x27
    bl _gui_tr
    mov x2, x0
    add x0, sp, #PS_LINE
    mov x1, #256
    add x3, sp, #PS_ARGS
    mov w4, #2
    bl _gui_fmt
    ldr x30, [sp, #PS_ARGS-8]
    ret

; human(out[24], x1 bytes): Unit.humanReadable: "7 B", "1.3 KB": one decimal, halves up
human:
    ENTER 32
    lsr x9, x1, #10
    cbnz x9, 1f
    str x1, [sp]
    mov x1, #24
    CSTR x2, "%llu B"
    bl _snprintf
    LEAVE
1:  clz x9, x1
    mov w10, #63
    sub w9, w10, w9
    mov w10, #10
    udiv w9, w9, w10                ; the power of 1024
    mul w11, w9, w10
    lsr x12, x1, x11                ; whole ones
    mov x13, #1
    lsl x13, x13, x11
    sub x14, x13, #1
    and x14, x1, x14                ; and the rest, in tenths
    mul x14, x14, x10
    add x14, x14, x13, lsr #1
    lsr x14, x14, x11
    cmp x14, #10
    cinc x12, x12, eq
    csel x14, xzr, x14, eq
    CSTR x15, "?KMGTPE"
    ldrb w15, [x15, x9]
    stp x12, x14, [sp]
    str x15, [sp, #16]
    mov x1, #24
    CSTR x2, "%llu.%llu %cB"
    bl _snprintf
    LEAVE

; sy_rows(TS*, TL out[2*MAX_LINE]) -> w0 rows of the title, w1 of the message, which begin at out[MAX_LINE]; w2 width, w3 height
sy_rows:
    ENTER
    mov x19, x1
    mov x20, x0
    ldr x0, [x20, #TS_TITLE]
    bl 5f
    mov w21, w0
    mov w22, #0
    ldr x0, [x20, #TS_MSG]
    cbz x0, 1f
    add x19, x19, #MAX_LINE*TL_SIZE
    bl 5f
    mov w22, w0
    sub x19, x19, #MAX_LINE*TL_SIZE
1:  mov w23, #0
    mov w24, #0
2:  cmp w24, w21
    b.hs 3f
    mov w9, #TL_SIZE
    umaddl x0, w24, w9, x19
    bl 6f
    b 2b
3:  add x19, x19, #MAX_LINE*TL_SIZE
    mov w24, #0
4:  cmp w24, w22
    b.hs 41f
    mov w9, #TL_SIZE
    umaddl x0, w24, w9, x19
    bl 6f
    b 4b
41: orr w9, w21, w22                ; without any row 200, not 0
    cmp w9, #0
    mov w9, #200
    csel w23, w9, w23, eq
    mov w9, #160
    cmp w23, w9
    csel w23, w23, w9, hi
    add w2, w23, #30
    mov w9, #12
    cmp w22, #1
    csinc w10, w22, wzr, hi
    add w10, w10, w21
    sub w10, w10, #1
    mul w3, w10, w9
    add w3, w3, #20
    mov w0, w21
    mov w1, w22
    LEAVE
    ; its rows to x19; an empty text has none
5:  ldrb w9, [x0]
    cbz w9, 51f
    mov w1, #200
    mov w2, #MAX_LINE
    mov x3, x19
    b _text_wrap
51: mov w0, #0
    ret
6:  mov x25, x30
    bl _text_line_width
    cmp w0, w23
    csel w23, w0, w23, hi
    add w24, w24, #1
    ret x25

; sy_draw(TS*): SystemToast.extractRenderState
.set SD_SIZE, 2*MAX_LINE*TL_SIZE
sy_draw:
    ENTER SD_SIZE
    mov x19, x0
    mov x1, sp
    bl sy_rows
    mov w20, w0
    mov w21, w1
    mov w22, w2
    mov w23, w3
    bl _gui_push
    GOT x9, _gui
    ldr w9, [x9, #GU_W]
    ldr s0, [x19, #TS_PORTION]
    scvtf s1, w22
    scvtf s2, w9
    fmul s0, s1, s0
    fsub s0, s2, s0
    ldr w9, [x19, #TS_SLOT]
    lsl w9, w9, #5
    scvtf s1, w9
    bl _gui_move
    CSTR x0, "gui/sprites/toast/system"
    bl _gui_tex
    mov w1, #0
    mov w2, #0
    mov w3, w22
    mov w4, w23
    mov w5, #WHITE
    bl _gui_sprite
    mov x24, sp
    cmp w21, #0
    mov w25, #7
    mov w9, #12
    csel w25, w25, w9, ne
    ldr w26, [x19, #TS_COLOR]
    mov w27, w20
    bl 1f
    add x24, sp, #MAX_LINE*TL_SIZE
    mov w26, #WHITE
    mov w27, w21
    bl 1f
    bl _gui_pop
    LEAVE
    ; w27 rows from x24 at y w25, which goes on
1:  mov x28, x30
2:  cbz w27, 3f
    mov x0, x24
    mov w1, #18
    mov w2, w25
    mov w3, w26
    mov w4, #0
    bl _text_line
    add x24, x24, #TL_SIZE
    add w25, w25, #12
    sub w27, w27, #1
    b 2b
3:  ret x28

; ToastManager.update and extractRenderState
FN _toast_draw
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl packs
    ldp x29, x30, [sp], #16
    GOT x9, _adv_world
    ldr w9, [x9]
    LDV w10, ts_world
    GOT x11, _adv_queued
    ldr w11, [x11]
    LDV w12, ts_seen
    LDV w13, ts_n
    LDV w14, sy_n
    eor w9, w9, w10
    eor w11, w11, w12
    orr w9, w9, w11
    orr w13, w13, w14
    orr w9, w9, w13
    cbnz w9, 1f
    ret
1:  ENTER
    bl open
    bl take
    GOT x20, _ui
    MOV64 x9, 0x40b3880000000000    ; 5000.0
    fmov d8, x9
    fmov d0, #1.0
    ldr x0, [x20, #UI_OPT]
    LDV w1, ts_opt
    cbz x0, 3f
    tbnz w1, #31, 3f
    bl _opt_d
3:  STV d0, ts_mult
    fmul d0, d0, d8
    STV d0, ts_time
    GOT x21, _gui
    ldr x22, [x21, #GU_NOW]
    ; those that are shown
    mov w23, #0                     ; slots
    mov w24, #0                     ; a sound was played: only the first of a frame is
    mov w25, #0
4:  LDV w9, ts_n
    cmp w25, w9
    b.hs 6f
    TOAST x26, w25
    ldr w27, [x26, #TS_SLOT]
    tbnz w27, #31, 5f
    ldr w9, [x26, #TS_BEGUN]
    cbnz w9, 41f
    str x22, [x26, #TS_ORIGIN]
41: ldr x9, [x26, #TS_ORIGIN]
    sub x1, x22, x9
    MOV32 w9, 1000000
    udiv x1, x1, x9
    mov x0, x26
    bl slide
    cbz w2, 42f
    mov w0, w25
    bl remove
    b 4b
42: mov w9, #1
    lsl w9, w9, w27
    orr w23, w23, w9
    cbz w0, 5f
    cbnz w24, 5f
    mov w24, #1
    eor w0, w1, #1
    bl sound
5:  add w25, w25, #1
    b 4b
    ; the others take the free slots in their order
6:  bl sy_slots
    orr w23, w23, w0
    mov w25, #0
    mov w24, #0
7:  LDV w9, ts_n
    cmp w25, w9
    b.hs 8f
    TOAST x26, w25
    add w25, w25, #1
    ldr w9, [x26, #TS_SLOT]
    tbz w9, #31, 7b
    mvn w9, w23
    rbit w9, w9
    clz w9, w9                      ; the lowest
    cmp w9, #SLOTS
    b.hs 8f
    str w9, [x26, #TS_SLOT]
    mov w10, #1
    lsl w10, w10, w9
    orr w23, w23, w10
    ldr w9, [x26, #TS_KIND]
    ldr w10, [x26, #TS_FRAME]
    cmp w9, #0
    ccmp w10, #1, #0, eq
    b.ne 7b
    mov w24, #1
    b 7b
8:  cbz w24, 81f
    mov w0, #2
    bl sound
81: ldr w9, [x20, #UI_FLAGS]
    tst w9, #UF_NOHUD
    b.ne 83f
    mov w25, #0
82: LDV w9, ts_n
    cmp w25, w9
    b.hs 83f
    TOAST x0, w25
    add w25, w25, #1
    ldr w9, [x0, #TS_SLOT]
    tbnz w9, #31, 82b
    ldr s0, [x0, #TS_PORTION]
    fcmp s0, #0.0
    b.eq 82b                        ; outside
    bl draw
    b 82b
    ; the system's: a slot, the next step and the picture, one after the other
83: LDV w9, sy_n
    cbz w9, 9f
    ADR x26, sy
    mov w25, #SY_N
84: ldr w9, [x26, #TS_ON]
    cbz w9, 88f
    ldr w9, [x26, #TS_SLOT]
    tbz w9, #31, 85f
    mvn w9, w23
    rbit w9, w9
    clz w9, w9
    cmp w9, #SLOTS
    b.hs 88f
    str w9, [x26, #TS_SLOT]
    str x22, [x26, #TS_ORIGIN]
    mov w10, #1
    lsl w10, w10, w9
    orr w23, w23, w10
85: ldr x9, [x26, #TS_ORIGIN]
    sub x1, x22, x9
    MOV32 w9, 1000000
    udiv x1, x1, x9
    mov x0, x26
    bl slide
    mov w27, w2
    cbz w0, 86f
    eor w0, w1, #1
    bl sound
86: cbz w27, 87f
    mov x0, x26
    bl sy_free
    b 88f
87: ldr w9, [x20, #UI_FLAGS]
    tst w9, #UF_NOHUD
    b.ne 88f
    ldr s0, [x26, #TS_PORTION]
    fcmp s0, #0.0
    b.eq 88f
    mov x0, x26
    bl sy_draw
88: add x26, x26, #TS_SIZE
    subs w25, w25, #1
    b.ne 84b
9:  LEAVE

; draw(TS*)
.set DW_LINES, 0
.set DW_SIZE, TL_SIZE*MAX_LINE
draw:
    ENTER DW_SIZE
    mov x19, x0
    bl _gui_push
    GOT x9, _gui
    ldr w9, [x9, #GU_W]
    ldr s0, [x19, #TS_PORTION]
    mov w10, #160
    scvtf s1, w10
    scvtf s2, w9
    fmul s0, s0, s1
    fsub s0, s2, s0
    ldr w9, [x19, #TS_SLOT]
    lsl w9, w9, #5
    scvtf s1, w9
    bl _gui_move
    ldr w9, [x19, #TS_KIND]
    cbnz w9, 5f
    CSTR x0, "gui/sprites/toast/advancement"
    bl back
    mov w20, #0xffff                ; yellow
    movk w20, #0x00, lsl #16
    ldr w9, [x19, #TS_FRAME]
    CSTR x0, "advancements.toast.task"
    cbz w9, 1f
    CSTR x0, "advancements.toast.goal"
    cmp w9, #1
    b.ne 1f
    CSTR x0, "advancements.toast.challenge"
    MOV32 w20, 0xff88ff
1:  bl _gui_tr
    mov x21, x0
    ldr x0, [x19, #TS_TITLE]
    mov w1, #125
    mov w2, #MAX_LINE
    mov x3, sp
    bl _text_wrap
    mov w22, w0
    cmp w22, #1
    b.ne 2f
    mov x0, x21
    mov w1, #30
    mov w2, #7
    orr w3, w20, #0xff000000
    mov w4, #0
    bl _text_draw
    mov x0, sp
    mov w1, #30
    mov w2, #18
    mov w3, #WHITE
    mov w4, #0
    bl _text_line
    b 4f
    ; more lines: first the label, which goes, then they come
2:  ldr x9, [x19, #TS_FULLY]
    subs x9, x9, #1500
    cset w10, ge
    cneg x9, x9, lt
    scvtf s0, x9
    mov w9, #300
    scvtf s1, w9
    fdiv s0, s0, s1
    fmov s1, #1.0
    fminnm s0, s0, s1
    mov w9, #255
    mov w11, #252
    cmp w10, #0
    csel w9, w9, w11, eq
    scvtf s1, w9
    fmul s0, s0, s1
    fcvtzu w23, s0                  ; alpha
    cbz w23, 4f
    cbnz w10, 3f
    mov x0, x21
    mov w1, #30
    mov w2, #11
    orr w3, w20, w23, lsl #24
    mov w4, #0
    bl _text_draw
    b 4f
3:  mov w9, #9
    mul w9, w22, w9
    mov w10, #16
    sub w24, w10, w9, lsr #1
    mov x25, sp
    mov w26, #0xffffff
    orr w26, w26, w23, lsl #24
31: mov x0, x25
    mov w1, #30
    mov w2, w24
    mov w3, w26
    mov w4, #0
    bl _text_line
    add x25, x25, #TL_SIZE
    add w24, w24, #9
    subs w22, w22, #1
    b.ne 31b
4:  add x0, x19, #TS_ICON
    b 8f
    ; recipes take turns
5:  CSTR x0, "gui/sprites/toast/recipe"
    bl back
    CSTR x0, "recipe.toast.title"
    bl _gui_tr
    mov w1, #30
    mov w2, #7
    MOV32 w3, 0xff500050
    mov w4, #0
    bl _text_draw
    CSTR x0, "recipe.toast.description"
    bl _gui_tr
    mov w1, #30
    mov w2, #18
    mov w3, #0xff000000
    mov w4, #0
    bl _text_draw
    mov x0, x19
    bl turn
    mov w9, w0
    LDV x10, rv
    mov w11, #RV_SIZE
    umaddl x20, w9, w11, x10
    ldr w9, [x20, #RV_STATION]
    mov w10, #1
    stp w9, w10, [sp]
    stp xzr, xzr, [sp, #8]
    str xzr, [sp, #24]
    bl _gui_push
    MOV32 w9, 0x3f19999a            ; 0.6
    fmov s0, w9
    fmov s1, w9
    bl _gui_stretch
    mov x0, sp
    mov w1, #3
    mov w2, #3
    bl _gui_item
    bl _gui_pop
    add x0, x20, #RV_RESULT
8:  mov w1, #8
    mov w2, #8
    bl _gui_item
    bl _gui_pop
    LEAVE

; turn(TS*) -> w0 which of its recipes is shown now. RecipeToast.displayedRecipeIndex. Leaf
turn:
    LDV w12, rv_n
    ldr d0, [x0, #TS_FULLY]
    scvtf d0, d0
    LDV d1, ts_time
    ucvtf d2, w12
    fdiv d1, d1, d2
    fmov d2, #1.0
    fmaxnm d1, d1, d2
    fdiv d0, d0, d1
    fcvtzu x9, d0
    udiv x10, x9, x12
    msub x0, x10, x12, x9
    ret

; back(cstr sprite)
back:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _gui_tex
    mov w1, #0
    mov w2, #0
    mov w3, #160
    mov w4, #32
    mov w5, #WHITE
    bl _gui_sprite
    ldp x29, x30, [sp], #16
    ret
.ifndef TOAST_ALONE             ; its test has its own
; in a program without srvpack.s or rpload.s there is nothing to tell
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                     ; the linker takes the first label of a section as a strong one, weak or not
.irp f, _srp_progress, _rl_failed
    .globl \f
    .weak_definition \f
\f:
    mov w0, #0
    ret
.endr
.text
.endif
