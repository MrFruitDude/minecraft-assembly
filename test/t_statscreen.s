; Test of the statistics screen in screens.s: made-up statistics, drawn into build/t_station/<w>_stats_*.bmp. The order of
; the rows is read from the order in which the screen asks for the numbers while it draws; clicks, keys and the wheel by it too.
;   TN=statscreen tools/t.sh screens gui text assets font json pack item menu recipe options nbt rng model gfx score netbuf ../test/stub_gui
.include "test.inc"
.include "parity.inc"
.include "ui.inc"
.include "score.inc"
.include "stats.inc"
.set CAP, 60000
.set GU_W, 32
.set GU_H, 36
.set VK_TAB, 48
.set VK_1, 18
.set VK_2, 19
.set VK_0, 29
.set VK_PAD8, 91
.set MAXID, 8192
.set MAXLOG, 4096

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
.zerofill __DATA,__bss,vals,9*MAXID*4,4     ; [SBT_*][id]
.zerofill __DATA,__bss,logn,4,2
.zerofill __DATA,__bss,logs,MAXLOG*4,4      ; type << 16 | id, as asked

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
    CSTR x2, "build/t_station/%d_stats_%s.bmp"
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

.macro ST type, name, n
    PSTR "minecraft:\name"
    .long \type, \n
.endm
.section __DATA,__data
.p2align 3
given:
    ST SBT_MINED, stone, 1234567
    ST SBT_MINED, wall_torch, 7
    ST SBT_MINED, torch, 2
    ST SBT_MINED, water, 4
    ST SBT_MINED, wheat, 3
    ST SBT_CRAFTED, stick, 64
    ST SBT_CRAFTED, torch, 12
    ST SBT_USED, wheat_seeds, 1
    ST SBT_USED, diamond_pickaxe, 1500
    ST SBT_BROKEN, diamond_pickaxe, 1
    ST SBT_PICKED_UP, cobblestone, 999
    ST SBT_DROPPED, cobblestone, 12
    ST SBT_DROPPED, apple, 5
    ST SBT_KILLED, zombie, 12
    ST SBT_KILLED, cow, 1
    ST SBT_KILLED_BY, zombie, 2
    ST SBT_KILLED_BY, creeper, 1
    .quad 0
customs:
    .long STC_PLAY_TIME, 1234567, STC_TOTAL_WORLD_TIME, 400000000, STC_TIME_SINCE_DEATH, 61, STC_TIME_SINCE_REST, 24000
    .long STC_SNEAK_TIME, 40000, STC_WALK_ONE_CM, 1234567, STC_SPRINT_ONE_CM, 5000, STC_FALL_ONE_CM, 50, STC_CLIMB_ONE_CM, 51
    .long STC_JUMP, 1234, STC_DAMAGE_DEALT, 125, STC_DAMAGE_TAKEN, 3, STC_DEATHS, 1000000, STC_LEAVE_GAME, 999, -1
.text
; hook(w0 SBT_*, w1 id) -> w0
hook:
    GETI w9, logn
    MOV32 w10, MAXLOG
    cmp w9, w10
    b.hs 1f
    ADR x11, logs
    orr w12, w1, w0, lsl #16
    str w12, [x11, w9, uxtw #2]
    add w9, w9, #1
    PUTI w9, logn
1:  MOV32 w10, MAXID
    madd w9, w0, w10, w1
    ADR x11, vals
    ldr w0, [x11, w9, uxtw #2]
    ret
; asked() : a frame half a second later, so that the rows are fresh, then one whose questions are only the drawing's
asked:
    ENTER
    GETI x9, now
    MOV32 w10, 600000000
    add x9, x9, x10
    PUTI x9, now
    bl frame
    PUTI wzr, logn
    GETI x9, now
    MOV32 w10, 300000000
    sub x9, x9, x10
    PUTI x9, now
    bl frame
    LEAVE
; row(w0 n, w1 SBT_* of the first question of a row, w2 questions per row) -> w0 id, -1 none or another type
row:
    mul w9, w0, w2
    GETI w10, logn
    cmp w9, w10
    b.hs 1f
    ADR x11, logs
    ldr w9, [x11, w9, uxtw #2]
    lsr w10, w9, #16
    cmp w10, w1
    b.ne 1f
    and w0, w9, #0xffff
    ret
1:  mov w0, #-1
    ret
; ROWS "what", type, questions, names...: the first rows on the screen are these, and there is no other
.macro ROWI name, i, item
    CSTR x0, "minecraft:\item"
    bl _item_find
    mov w19, w0
    mov w0, #6*\i+1                  ; the first question of a row may be missing: what no block is was never mined
    bl second
    cmp w0, w19
    cset x0, eq
    CHECK "\name", #\i
.endm
; second(w0 row): not every row asks for "mined", so rows are counted by "broken" -> w0 item
second:
    udiv w1, w0, w0
    mov w9, #6
    udiv w0, w0, w9
    ADR x11, logs
    GETI w12, logn
1:  cbz w12, 3f
    ldr w9, [x11], #4
    sub w12, w12, #1
    lsr w10, w9, #16
    cmp w10, #SBT_BROKEN
    b.ne 1b
    cbz w0, 2f
    sub w0, w0, #1
    b 1b
2:  and w0, w9, #0xffff
    ret
3:  mov w0, #-1
    ret
; brokens() -> w0 rows of items on the screen
brokens:
    ADR x11, logs
    GETI w12, logn
    mov w0, #0
1:  cbz w12, 3f
    ldr w9, [x11], #4
    sub w12, w12, #1
    lsr w10, w9, #16
    cmp w10, #SBT_BROKEN
    cinc w0, w0, eq
    b 1b
3:  ret
.macro MOB name, i, mob
    CSTR x0, "minecraft:entity_type"
    CSTR x1, "minecraft:\mob"
    bl _reg_find
    mov w19, w0
    mov w0, #\i
    mov w1, #SBT_KILLED
    mov w2, #2
    bl row
    cmp w0, w19
    cset x0, eq
    CHECK "\name", #\i
.endm
.macro COUNT name, f, n
    bl \f
    cmp w0, #\n
    mov w9, w0
    cset x0, eq
    CHECK "\name", x9
.endm
howmany:
    GETI w0, logn
    ret

; game(w0 UA_*, x1, x2)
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
; sizes(w0 w, w1 h)
sizes:
    PUTI w0, size_w
    PUTI w1, size_h
    lsr w0, w0, #1
    sub w0, w0, #280
    asr w0, w0, #1
    PUTI w0, pan_x
    GETI w0, size_w
    b _gfx_resize
; tab(w0 n): a click on it
tab:
    ENTER
    GETI w9, size_w
    lsr w9, w9, #1
    GETI w10, pan_x
    lsr w1, w9, #1
    sub w1, w1, w10                 ; the middle of the window
    sub w0, w0, #1
    mov w9, #110
    madd w0, w0, w9, w1
    mov w1, #10
    mov w2, #0
    bl press
    LEAVE
.macro TAB n
    mov w0, #\n
    bl tab
    bl asked
.endm
pictures:
    ENTER
    bl sizes
    mov w0, #SC_PAUSE
    bl _ui_only
    AT 0, 200
    SHOT "pause"
    bl _ui_statistics
    AT 0, 200
    SHOT "general"
    WHEEL -31.0
    WHEEL -31.0
    WHEEL -31.0
    WHEEL -31.0
    SHOT "general_end"
    TAB 1
    AT 10, 60
    SHOT "items"
    CLICK 65, 37
    SHOT "items_sorted"
    TAB 2
    AT 0, 200
    SHOT "mobs"
    LEAVE
clicks:
    ENTER
    mov w0, #SC_PAUSE
    bl _ui_only
    WIPE
    bl begin
    GETI w9, size_w
    lsr w9, w9, #2
    GETI w10, pan_x
    sub w0, w9, w10
    add w0, w0, #50
    GETI w1, size_h                 ; b_pause: (h - 166) / 4 + 74
    lsr w1, w1, #1
    sub w1, w1, #166
    lsr w1, w1, #2
    add w1, w1, #80
    mov w2, #0
    bl press
    DID "a server is asked", UA_STATS, 1
    bl _ui_top
    cmp w0, #SC_STATS
    cset x0, eq
    CHECK "the pause menu's button", x0

    ; general: by the English name; each row asks once
    bl asked
    mov w20, #0
    mov x21, #0
1:  mov w0, w20
    mov w1, #SBT_CUSTOM
    mov w2, #1
    bl row
    tbnz w0, #31, 2f
    ADR x9, names
    ldr x9, [x9]
    ldr x1, [x9, w0, uxtw #3]
    CSTR x0, "stat.minecraft."
    bl label
    mov x22, x0
    cbz x21, 3f
    mov x1, x0
    mov x0, x21
    bl _strcmp
    cmp w0, #0
    cset x0, le
    CHECK "by name", x20
3:  mov x21, x22
    add w20, w20, #1
    b 1b
2:  GETI w9, size_h                 ; whole rows only: (h - 33 - 24 - 4) / 14
    lsr w9, w9, #1
    sub w9, w9, #61
    mov w10, #14
    udiv w9, w9, w10
    cmp w9, w20
    cset x0, eq
    CHECK "as many rows as fit", x20
    ; the wheel: half a row, 7
    WHEEL -1.0
    bl asked
    GETI w21, logn
    WHEEL -1.0
    bl asked
    GETI w9, logn
    sub w10, w20, #0
    cmp w9, w10
    cset x0, eq
    CHECK "a row further down", x9

    ; items: mined first, by the block's name, then the other columns; what was counted twice shows once, water never
    TAB 1
    COUNT "rows of items", brokens, 7
    ROWI "items", 0, stone
    ROWI "items", 1, torch
    ROWI "items", 2, wheat_seeds
    ROWI "items", 3, diamond_pickaxe
    ROWI "items", 4, stick
    ROWI "items", 5, cobblestone
    ROWI "items", 6, apple
    CLICK 65, 37                    ; mined: the most first
    bl asked
    ROWI "most mined", 0, stone
    ROWI "most mined", 1, wheat_seeds
    ROWI "most mined", 2, torch
    CLICK 65, 37
    bl asked
    ROWI "least mined", 6, stone
    ROWI "least mined", 5, wheat_seeds
    CLICK 65, 37
    bl asked
    ROWI "not sorted", 1, torch
    CLICK 265, 37                   ; dropped
    bl asked
    ROWI "most dropped", 0, cobblestone
    ROWI "most dropped", 1, apple
    CLICK 105, 37                   ; broken instead: the most first again
    bl asked
    ROWI "most broken", 0, diamond_pickaxe

    ; mobs in the registry's order
    TAB 2
    COUNT "questions for mobs", howmany, 6
    MOB "mobs", 0, cow
    MOB "mobs", 1, creeper
    MOB "mobs", 2, zombie

    ; keys. SBT_CUSTOM first: the general tab; SBT_KILLED: mobs; else items
.macro ON name, type
    bl asked
    ADR x9, logs
    ldrh w9, [x9, #2]
    cmp w9, #\type
    cset x0, eq
    CHECK "\name", x9
.endm
    WIPE
    CTRL VK_TAB
    ON "round to the first", SBT_CUSTOM
    DID "it clicks", UA_CLICK, 1
    CTRL VK_TAB, 3
    ON "one back", SBT_KILLED
    CTRL VK_1
    ON "the first", SBT_CUSTOM
    CTRL VK_1
    DID "already there", UA_CLICK, 3
    CTRL VK_0
    ON "nought is the last", SBT_KILLED
    CTRL VK_2
    ON "the second", SBT_BROKEN
    CTRL VK_PAD8
    ON "beyond the last", SBT_KILLED
    mov w0, #VK_1
    mov w1, #0
    CKCALL _ui_key
    ON "only with Control", SBT_KILLED

    ; nothing killed: that tab cannot be chosen
    CTRL VK_1
    ADR x0, vals
    MOV32 w9, SBT_KILLED*MAXID*4
    add x0, x0, x9
    MOV32 w1, 2*MAXID*4
    bl _bzero
    bl asked
    TAB 2
    ON "no mobs, no tab", SBT_CUSTOM
    SHOT "none"
    CTRL VK_TAB
    ON "items", SBT_BROKEN
    CTRL VK_TAB
    ON "past the empty one", SBT_CUSTOM
    WIPE
    GETI w9, size_h
    lsr w9, w9, #1
    sub w1, w9, #20
    mov w0, #140
    mov w2, #0
    bl press
    bl _ui_top
    cmp w0, #SC_PAUSE
    cset x0, eq
    CHECK "done", x0
    LEAVE
; what score.s would call and this test never does
.globl _save_dat_read, _save_dat_write, _vit_attr
_save_dat_read:
_save_dat_write:
_vit_attr:
    mov x0, #0
    ret
; label(cstr, cstr) -> the text of the key made of both
label:
    ENTER 128
    mov x19, x1
    mov x1, x0
    mov x0, sp
    mov x2, #128
    bl _strlcpy
    mov x0, sp
    mov x1, x19
    mov x2, #128
    bl _strlcat
    mov x0, sp
    bl _gui_trd
    LEAVE
.section __DATA,__data
.p2align 3
names: .quad _sb_custom_names
.text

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
    adrp x9, _ui_stats@GOTPAGE
    ldr x9, [x9, _ui_stats@GOTPAGEOFF]
    ADR x10, hook
    ADR x11, names
    ldr x11, [x11]
    stp x10, x11, [x9]
    ; what was counted
    ADR x20, given
    ADR x21, vals
3:  ldr x0, [x20]
    cbz x0, 5f
    ldp w22, w23, [x20, #8]
    cmp w22, #SBT_MINED
    b.ne 4f
    bl _blk_find
    b 6f
4:  cmp w22, #SBT_KILLED
    b.lo 7f
    mov x1, x0
    CSTR x0, "minecraft:entity_type"
    bl _reg_find
    b 6f
7:  bl _item_find
6:  mov w24, w0
    cmp w0, #0
    cset x0, ge
    CHECK "it exists", x22
    tbnz w24, #31, 8f
    MOV32 w9, MAXID
    madd w9, w22, w9, w24
    str w23, [x21, w9, uxtw #2]
8:  add x20, x20, #16
    b 3b
5:  ADR x20, customs
9:  ldr w9, [x20]
    tbnz w9, #31, 10f
    ldr w10, [x20, #4]
    MOV32 w11, SBT_CUSTOM*MAXID
    add w9, w9, w11
    str w10, [x21, w9, uxtw #2]
    add x20, x20, #8
    b 9b
10: mov w0, #1281
    mov w1, #722
    bl pictures
    mov w0, #854
    mov w1, #480
    bl pictures
    mov w0, #1281
    mov w1, #722
    bl sizes
    bl clicks
    GETI w9, most
    str x9, [sp]
    CSTR x0, "fullest frame: %ld quads\n"
    bl _printf
99: CSTR x0, "statscreen"
    bl _t_done
    LEAVE
