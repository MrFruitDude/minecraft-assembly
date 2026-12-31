; Test of the advancements screen: src/advui.s and its part of screens.s, with src/advown.s on the real definitions of the pack and a
; made-up progress. Pictures go to build/t_advui/<w>_<name>.bmp, 100 random states to build/t_advui/states.bin for test/adv_ref.py.
;   TN=advui tools/t.sh advown screens gui text assets font json pack item menu recipe options nbt rng model gfx score netbuf language ../test/stub_gui
; PACK=path takes another pack than build/pack/26.4.1.pack.
.include "../advui.s"
.include "test.inc"
.include "parity.inc"
.include "advance.inc"
.set CAP, 60000
.set VK_L, 37
.set VK_ESC, 53
.set MAXADV, 8192
.set STATES, 100

.zerofill __DATA,__bss,verts,CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,vit,VT_SIZE,4
.zerofill __DATA,__bss,path,256,4
.zerofill __DATA,__bss,size_w,4,2
.zerofill __DATA,__bss,size_h,4,2
.zerofill __DATA,__bss,mouse_x,4,2
.zerofill __DATA,__bss,mouse_y,4,2
.zerofill __DATA,__bss,now,8,3
.zerofill __DATA,__bss,most,4,2
.zerofill __DATA,__bss,row,8,3
.zerofill __DATA,__bss,rowlen,8,3
.zerofill __DATA,__bss,got,4*MAXADV,3       ; requirements met, by advancement
.zerofill __DATA,__bss,heard,64*16,3        ; what the server's side was asked: AS_*, id
.zerofill __DATA,__bss,heardn,4,2
.zerofill __DATA,__bss,was,16,3

.macro UIW r, off
    adrp x17, _ui@GOTPAGE
    ldr x17, [x17, _ui@GOTPAGEOFF]
    str \r, [x17, #\off]
.endm
.macro SHOT name
    CSTR x0, "\name"
    bl shot
.endm
; IS "name", w: that they are equal
.macro IS name, a, b
    mov w9, \a
    cmp w9, \b
    cset x0, eq
    CHECK "\name", x9
.endm
.macro TOP name, sc
    bl _ui_top
    IS "\name", w0, #\sc
.endm
.macro HEARD name, n, what, id
    mov w0, #\n
    mov w1, #\what
    .ifnb \id
    CSTR x2, "minecraft:\id"
    .else
    mov x2, #0
    .endif
    bl did
    CHECK "\name", #\n
.endm
.macro HAS id, n=9999
    CSTR x0, "minecraft:\id"
    MOV32 w1, \n
    bl has
.endm
.macro HOVER name, id
    CSTR x0, "minecraft:\id"
    bl over_it
    CHECK "over \id", x0
    .ifnb \name
    SHOT "\name"
    .endif
.endm
.macro TAB n, id
    mov w0, #\n
    bl click_tab
    ADR x0, av_tab
    CSTR x1, "minecraft:\id"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "tab \id", #\n
.endm

.text
.p2align 2
; ---- advance.s: its tables, and a progress of our own
FN _adv_count
    LDV x9, row
    mov w0, #0
    cbz x9, 1f
    ldr w0, [x9, #AH_NADV]
1:  ret
FN _adv_rec
    LDV x9, row
    ldr w10, [x9, #AH_ADV]
    add x9, x9, x10, lsl #2
    ubfiz x0, x0, #6, #32
    add x0, x9, x0
    ret
FN _adv_kids
    stp x29, x30, [sp, #-16]!
    bl _adv_rec
    LDV x9, row
    ldr w10, [x0, #AD_KIDS]
    add x0, x9, x10, lsl #2
    ldr w1, [x0], #4
    ldp x29, x30, [sp], #16
    ret
FN _adv_progress
    stp x29, x30, [sp, #-32]!
    str w0, [sp, #16]
    bl _adv_rec
    LDV x9, row
    ldr w10, [x0, #AD_REQ]
    ldr w1, [x9, x10, lsl #2]
    ldr w11, [sp, #16]
    ADR x9, got
    ldr w0, [x9, w11, uxtw #2]
    cmp w0, w1
    csel w0, w0, w1, lo
    ldp x29, x30, [sp], #32
    ret
FN _adv_done
    stp x29, x30, [sp, #-16]!
    bl _adv_progress
    cmp w1, #0
    ccmp w0, w1, #0, ne
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret
; what score.s would call and this test never does
.globl _save_dat_read, _save_dat_write, _vit_attr
_save_dat_read:
_save_dat_write:
_vit_attr:
    mov x0, #0
    ret
; number_of(cstr id) -> w0 index or -1
number_of:
    ENTER
    mov x19, x0
    mov w20, #0
1:  bl _adv_count
    cmp w20, w0
    b.hs 8f
    mov w0, w20
    bl _adv_rec
    ldr w0, [x0, #AD_NAME]
    bl _pack_str
    mov x1, x19
    bl _strcmp
    cbz w0, 9f
    add w20, w20, #1
    b 1b
8:  mov w20, #-1
9:  mov w0, w20
    LEAVE
; has(cstr id, w1 requirements)
has:
    ENTER
    mov w20, w1
    bl number_of
    mov w19, w0
    cmp w0, #0
    cset x0, ge
    CHECK "it exists", x19
    tbnz w19, #31, 1f
    ADR x9, got
    str w20, [x9, w19, uxtw #2]
1:  LEAVE

; ---- a server
srv:ADR x9, heardn
    ldr w10, [x9]
    cbz w0, 1f
    cmp w10, #64
    b.hs 1f
    add w11, w10, #1
    str w11, [x9]
    ADR x9, heard
    add x9, x9, w10, uxtw #4
    uxtw x0, w0
    stp x0, x1, [x9]
1:  LDV x9, _av_own
    br x9                           ; and it shows the same
; did(w0 number, w1 AS_*, x2 id or 0) -> x0 1 when that was the last thing it was asked, and the number of them
did:ADR x9, heardn
    ldr w9, [x9]
    cmp w9, w0
    b.ne 8f
    cbz w9, 8f
    ADR x10, heard
    sub w9, w9, #1
    add x10, x10, w9, uxtw #4
    ldp x9, x11, [x10]
    cmp w9, w1
    b.ne 8f
    cbz x2, 7f
    stp x29, x30, [sp, #-16]!
    mov x0, x2
    mov x1, x11
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    ldp x29, x30, [sp], #16
    ret
7:  mov x0, #1
    ret
8:  mov x0, #0
    ret

; ---- the screen
begin:
    ENTER
    LDV x7, now
    MOV32 w9, 300000000
    add x7, x7, x9
    STV x7, now
    ADR x0, verts
    mov w1, #CAP
    LDV w2, size_w
    LDV w3, size_h
    mov w4, #2
    LDV w5, mouse_x
    LDV w6, mouse_y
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
    mov w21, #4                     ; the shade needs its time
1:  bl frame
    subs w21, w21, #1
    b.ne 1b
    ADR x20, fpar
    str w0, [x20, #FP_HUDQUADS]
    LDV w9, most
    cmp w0, w9
    csel w9, w0, w9, hi
    STV w9, most
    CKCALL _gui_upload
    ADR x9, _gui
    ldr w9, [x9, #24]
    cmp w9, #0
    cset x0, eq
    CHECK "quads lost", x9
    ADR x9, verts
    str x9, [x20, #FP_HUD]
    mov x0, x20
    bl _gfx_frame
    LDV w9, size_w
    str x9, [sp]
    str x19, [sp, #8]
    ADR x0, path
    mov x1, #256
    CSTR x2, "build/t_advui/%d_%s.bmp"
    bl _snprintf
    ADR x0, path
    bl _gfx_capture
    LEAVE
; at(w0 x, w1 y): the mouse, in GUI pixels
at: lsl w0, w0, #1
    lsl w1, w1, #1
    STV w0, mouse_x
    STV w1, mouse_y
    b begin
; hold(w0 1 down 0 up)
hold:
    ENTER
    mov w1, w0
    mov w0, #0
    mov w2, #0
    LDV w3, mouse_x
    LDV w4, mouse_y
    CKCALL _ui_mouse
    LEAVE
press:
    ENTER
    bl at
    mov w0, #1
    bl hold
    mov w0, #0
    bl hold
    LEAVE
; click_tab(w0 number)
click_tab:
    ENTER
    bl tab_at
    add w19, w0, w2, lsr #1
    add w20, w1, w3, lsr #1
    bl corner
    add w0, w0, w19
    add w1, w1, w20
    bl press
    bl frame
    LEAVE
; over_it(cstr id) -> x0 1 when the screen agrees that the mouse is over that one
over_it:
    ENTER
    bl number_of
    mov w19, w0
    bl frame                        ; so that the tab has its place
    REC x20, w19
    bl where                        ; dragged into the middle, as far as that goes
    ldp w9, w10, [x20, #AV_X]
    mov w11, #INSIDE_W/2
    mov w12, #INSIDE_H/2
    sub w9, w11, w9
    sub w10, w12, w10
    sub w9, w9, w23
    sub w10, w10, w24
    scvtf d0, w9
    scvtf d1, w10
    bl scroll_by
    bl corner
    mov w21, w0
    mov w22, w1
    bl where
    ldp w9, w10, [x20, #AV_X]
    add w0, w21, w23
    add w0, w0, w9
    add w0, w0, #9+13
    add w1, w22, w24
    add w1, w1, w10
    add w1, w1, #18+13
    bl at
    bl frame
    LDV w9, av_hover
    cmp w9, w19
    cset x0, eq
    LEAVE
; away(): the mouse where nothing is
away:
    mov w0, #1
    mov w1, #1
    b at
; sizes(w0 w, w1 h)
sizes:
    STV w0, size_w
    STV w1, size_h
    b _gfx_resize
; keep(): what is scrolled now
keep:
    ADR x9, av_scroll
    ldp d0, d1, [x9]
    ADR x9, was
    stp d0, d1, [x9]
    ret
; moved() -> w0, w1 how far since then
moved:
    ADR x9, av_scroll
    ldp d0, d1, [x9]
    ADR x9, was
    ldp d2, d3, [x9]
    fsub d0, d0, d2
    fsub d1, d1, d3
    fcvtas w0, d0
    fcvtas w1, d1
    ret

; ---- what is looked at
pictures:
    ENTER
    bl sizes
    ADR x0, got
    MOV32 w1, 4*MAXADV
    bl _bzero
    mov w0, #SC_PAUSE
    bl _ui_only
    bl away
    SHOT "pause"
    CKCALL _ui_advancements
    TOP "open", SC_ADV
    bl frame
    LDV w9, av_tn
    IS "nothing done, no tab", w9, #0
    SHOT "nothing"
    HAS "story/root"
    bl frame
    LDV w9, av_tn
    IS "one tab", w9, #1
    LDV w9, av_wn
    IS "itself and two steps", w9, #3
    SHOT "one"
    HAS "nether/root"
    HAS "end/root"
    HAS "adventure/root"
    HAS "husbandry/root"
    HAS "story/mine_stone"
    HAS "story/upgrade_tools"
    HAS "story/smelt_iron"
    HAS "story/lava_bucket"
    HAS "adventure/kill_a_mob"
    HAS "adventure/sleep_in_bed"
    HAS "adventure/adventuring_time", 12
    HAS "adventure/kill_all_mobs", 1
    HAS "husbandry/plant_seed"
    HAS "husbandry/tame_an_animal"
    HAS "husbandry/balanced_diet", 39
    HAS "nether/find_fortress"
    HAS "nether/obtain_blaze_rod"
    bl frame
    LDV w9, av_tn
    IS "five tabs", w9, #5
    TAB 0, "story/root"
    bl away
    SHOT "story"
    HOVER "done", "story/upgrade_tools"
    HOVER "root", "story/root"
    TAB 1, "nether/root"
    HOVER "goal", "nether/obtain_blaze_rod"
    TAB 2, "end/root"
    bl away
    SHOT "end"
    TAB 3, "adventure/root"
    HOVER "part", "adventure/adventuring_time"
    HOVER "little", "adventure/kill_all_mobs"
    TAB 4, "husbandry/root"
    HOVER "much", "husbandry/balanced_diet"
    mov w0, #4                      ; over a tab: its name
    bl tab_at
    add w19, w0, #14
    add w20, w1, #14
    bl corner
    add w0, w0, w19
    add w1, w1, w20
    bl at
    SHOT "tab"
    ; everything
    ADR x9, got
    mov w10, #0
1:  mov w11, #9999
    str w11, [x9, w10, uxtw #2]
    add w10, w10, #1
    cmp w10, #MAXADV>>1
    b.lo 1b
    TAB 0, "story/root"
    bl away
    SHOT "all_story"
    TAB 1, "nether/root"
    HOVER "all_nether", "nether/all_effects"
    TAB 3, "adventure/root"
    bl away
    SHOT "all_adventure"
    TAB 4, "husbandry/root"
    HOVER "all_husbandry", "husbandry/complete_catalogue"
    CKCALL _ui_back
    TOP "the pause menu again", SC_PAUSE
    CKCALL _ui_back
    LEAVE

; ---- the mouse and the keys, on a server that writes down what it hears
clicks:
    ENTER 32
    mov w9, #UF_WORLD|UF_SERVER
    UIW w9, UI_FLAGS
    ADR x9, srv
    STV x9, _av_srv
    mov w0, #SC_PAUSE
    bl _ui_only
    bl begin
    LDV w9, size_w                  ; the pause menu's own button
    lsr w9, w9, #1
    sub w0, w9, #212
    asr w0, w0, #1
    add w0, w0, #50
    LDV w1, size_h
    lsr w1, w1, #1
    sub w1, w1, #166
    asr w1, w1, #2
    add w1, w1, #84
    bl press
    TOP "the pause menu's button", SC_ADV
    HEARD "it opens", 1, AS_OPEN
    TAB 3, "adventure/root"
    HEARD "a tab", 2, AS_TAB, "adventure/root"
    TAB 3, "adventure/root"
    HEARD "the same again", 3, AS_TAB, "adventure/root"
    ; dragging
    LDV w9, size_w
    lsr w19, w9, #2
    LDV w9, size_h
    lsr w20, w9, #2
    mov w0, w19
    mov w1, w20
    bl at
    bl frame
    MOV32 w9, 100000
    scvtf d0, w9                    ; from its upper left
    fmov d1, d0
    bl scroll_by
    bl keep
    mov w0, #1
    bl hold
    bl frame
    bl moved
    orr w0, w0, w1
    IS "held still", w0, #0
    sub w0, w19, #7
    add w1, w20, #5
    bl at
    bl frame
    bl moved
    orr w0, w0, w1
    IS "the first step only starts it", w0, #0
    sub w0, w19, #27
    sub w1, w20, #4
    bl at
    bl frame
    bl moved
    mov w21, w1
    IS "narrower than the window: not sideways", w0, #0
    IS "9 up", w21, #-9
    mov w0, #0
    bl hold
    mov w0, w19
    mov w1, w20
    bl at
    bl frame
    bl moved
    IS "let go", w1, #-9
    bl keep
    fmov s0, #-1.0
    CKCALL _ui_scroll
    bl moved
    mov w21, w0
    IS "the wheel: 16", w1, #-16
    IS "and not sideways", w21, #0
    mov w22, #60
2:  fmov s0, #-1.0
    CKCALL _ui_scroll
    subs w22, w22, #1
    b.ne 2b
    ADR x9, av_scroll+8
    ldr d0, [x9]
    fcvtas w9, d0
    ADR x10, av_box
    ldr w10, [x10, #12]
    mov w11, #INSIDE_H
    sub w10, w11, w10
    IS "as far as its end", w9, w10
    mov w22, #60
3:  fmov s0, #1.0
    CKCALL _ui_scroll
    subs w22, w22, #1
    b.ne 3b
    ADR x9, av_scroll+8
    ldr d0, [x9]
    fcvtas w9, d0
    IS "and back", w9, #0
    TAB 0, "story/root"             ; all of it is done: wider than the window
    bl keep
    fmov d0, #-7.0
    movi d1, #0
    bl scroll_by
    bl moved
    IS "sideways, too", w0, #-7
    TAB 3, "adventure/root"
    ; the ways out
    mov w0, #VK_L
    mov w1, #0
    CKCALL _ui_key
    TOP "its key closes it", SC_PAUSE
    HEARD "and says so", 6, AS_CLOSED
    CKCALL _ui_advancements
    bl frame
    ADR x0, av_tab
    CSTR x1, "minecraft:adventure/root"
    bl _strcmp
    IS "the tab is kept", w0, #0
    HEARD "open", 7, AS_OPEN
    mov w0, #VK_ESC
    mov w1, #0
    CKCALL _ui_key
    TOP "Escape", SC_PAUSE
    HEARD "Escape says so", 8, AS_CLOSED
    CKCALL _ui_advancements
    LDV w0, size_w
    lsr w0, w0, #2
    LDV w1, size_h
    lsr w1, w1, #1
    sub w1, w1, #17
    bl press
    TOP "Done", SC_PAUSE
    HEARD "Done says so", 10, AS_CLOSED
    CKCALL _ui_advancements
    mov w0, #0
    bl _ui_only
    HEARD "all closed at once", 12, AS_CLOSED
    mov w9, #UF_WORLD
    UIW w9, UI_FLAGS
    STV xzr, _av_srv
    LEAVE

; cut(): icons of blocks and things at the edges of a clip rectangle stay inside it, and only what sticks out is lost
cut:
    ENTER 16
    mov w19, #0
1:  bl _adv_count
    cmp w19, w0
    b.hs 9f
    mov w9, #AV_SIZE
    LDV x20, av_all
    umaddl x20, w19, w9, x20
    ldr w9, [x20, #AV_ICON]
    cbz w9, 8f
    mov w21, #0                     ; nine places around 40..60, 40..60
2:  bl begin
    bl _gui_push
    mov w0, #40
    mov w1, #40
    mov w2, #20
    mov w3, #20
    bl _gui_clip
    mov w9, #3
    udiv w10, w21, w9
    msub w11, w10, w9, w21
    mov w9, #13
    mul w10, w10, w9
    mul w11, w11, w9
    add x0, x20, #AV_ICON
    add w1, w11, #29
    add w2, w10, #29
    bl _gui_item
    bl _gui_pop
    CKCALL _gui_end
    mov w22, w0
    cmp w21, #4                     ; in the middle all of it is there
    ccmp w22, #0, #0, eq
    cset x0, ne
    cmp w21, #4
    csinc w0, w0, wzr, eq
    CHECK "an icon in the middle", x19
    lsl w22, w22, #2
    ADR x23, verts
    mov w24, #1
    mov w9, #80
    scvtf s2, w9
    mov w9, #120
    scvtf s3, w9
    FK s4, 0.01
    fsub s2, s2, s4
    fadd s3, s3, s4
3:  cbz w22, 4f
    sub w22, w22, #1
    ldp s0, s1, [x23], #HV_SIZE
    fmin s4, s0, s1
    fmax s5, s0, s1
    fcmp s4, s2
    csel w24, w24, wzr, ge
    fcmp s5, s3
    csel w24, w24, wzr, ls
    b 3b
4:  mov w0, w24
    CHECK "inside", x19
    add w21, w21, #1
    cmp w21, #9
    b.lo 2b
8:  add w19, w19, #1
    b 1b
9:  LEAVE

; ---- states for the reference: the row, then for each state got[] and the flags
.set LCG_A, 1103515245
states:
    ENTER 16
    CSTR x0, "build/t_advui/states.bin"
    CSTR x1, "wb"
    bl _fopen
    mov x19, x0
    ADR x9, rowlen
    ldr x20, [x9]
    mov x0, x9
    mov x1, #8
    mov x2, #1
    mov x3, x19
    bl _fwrite
    LDV x0, row
    mov x1, #1
    mov x2, x20
    mov x3, x19
    bl _fwrite
    bl _adv_count
    mov w20, w0
    mov w21, #0
    mov w22, #1
    CKCALL _ui_advancements
1:  mov w23, #0                     ; the later ones are fuller
    ADR x24, got
2:  MOV32 w9, LCG_A
    mul w22, w22, w9
    MOV32 w9, 12345
    add w22, w22, w9
    ubfx w9, w22, #14, #9
    cmp w9, w21
    ubfx w10, w22, #23, #5
    mov w11, #9999
    csel w10, w11, w10, lo
    cmp w9, w21                     ; the others have nothing, a few a part
    ccmp w9, #20, #0, hs
    csel w10, w10, wzr, lo
    str w10, [x24, w23, uxtw #2]
    add w23, w23, #1
    cmp w23, w20
    b.lo 2b
    ADR x0, got
    mov x1, #4
    mov w2, w20
    mov x3, x19
    bl _fwrite
    mov w0, #AS_LIST
    bl source
    mov x25, x0
    mov w23, #0
3:  mov w9, #AV_SIZE
    umaddl x26, w23, w9, x25
    ldp w9, w10, [x26, #AV_X]
    stp w9, w10, [sp]
    ldr w9, [x26, #AV_FRAME]
    ldr w10, [x26, #AV_FLAGS]
    bfi w10, w9, #8, #8
    ldr w9, [x26, #AV_ICON+SK_ITEM]
    stp w10, w9, [sp, #8]
    mov x0, sp
    mov x1, #16
    mov x2, #1
    mov x3, x19
    bl _fwrite
    add w23, w23, #1
    cmp w23, w20
    b.lo 3b
    add w21, w21, #1
    cmp w21, #STATES
    b.lo 1b
    mov x0, x19
    bl _fclose
    CKCALL _ui_back
    LEAVE

FN _main
    ENTER 32
    mov w0, #120
    bl _alarm
    bl _assets_open
    cbz w0, 1f
    CSTR x0, "SKIP: no Minecraft install"
    bl _puts
    b 99f
1:  CSTR x0, "PACK"
    bl _getenv
    CSTR x9, "build/pack/26.4.1.pack"
    cmp x0, #0
    csel x0, x9, x0, eq
    bl _pack_open
    cbz w0, 2f
3:  CSTR x0, "SKIP: no pack with advancements"
    bl _puts
    b 99f
2:  CSTR x0, "mcasm/advancements"
    ADR x1, rowlen
    bl _json_file
    cbz x0, 3b
    mov x20, x0
    bl _recipe_init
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
    STV x9, now
    ADR x9, iv
    UIW x9, UI_INV
    ADR x9, vit
    UIW x9, UI_VIT
    mov w9, #UF_WORLD
    UIW w9, UI_FLAGS
    mov w0, #854
    mov w1, #480
    bl sizes
    bl begin
    ; without the hook, then without anybody who knows any
    CKCALL _ui_advancements
    TOP "no hook, no screen", 0
    CKCALL _av_open
    CKCALL _ui_advancements
    TOP "nobody knows any", SC_ADV
    SHOT "empty"
    fmov s0, #1.0
    CKCALL _ui_scroll
    mov w0, #200
    mov w1, #100
    bl press
    bl frame
    CKCALL _ui_back
    TOP "back in the game", 0
    CKCALL _ao_open
    CKCALL _ui_advancements
    bl frame
    LDV w9, av_n
    IS "a pack without them", w9, #0
    CKCALL _ui_back
    STV x20, row
    mov w0, #1281
    mov w1, #722
    bl pictures
    mov w0, #854
    mov w1, #480
    bl pictures
    bl clicks
    bl cut
    bl states
    ADR x9, got                     ; everything again
    mov w10, #0
4:  mov w11, #9999
    str w11, [x9, w10, uxtw #2]
    add w10, w10, #1
    cmp w10, #MAXADV>>1
    b.lo 4b
    ; another language: long names
    CSTR x0, "de_de"
    CKCALL _lng_set
    CKCALL _ui_advancements
    TAB 1, "nether/root"
    HOVER "german", "nether/uneasy_alliance"
    TAB 3, "adventure/root"
    HOVER "german2", "adventure/adventuring_time"
    CKCALL _ui_back
    LDV w9, most
    str x9, [sp]
    CSTR x0, "fullest frame: %ld quads\n"
    bl _printf
99: CSTR x0, "advui"
    bl _t_done
    LEAVE
