; The advancements screen: tabs, the tree of the chosen one, dragged and scrolled in its window, and what is said about the one
; under the mouse. Follows crates/horizon-client/src/game/interface/advancements_screen.rs of reference/horizon.
; screens.s has the screen itself with its button and calls _ui_adv. Where the advancements are is asked through _av_own in a
; world of our own (advown.s) and _av_srv on a server (advwire.s); 0 = there are none. Main thread only.
;   _av_open(): once, after _ui_open
.include "macros.inc"
.include "contract.inc"
.include "ui.inc"

.set GU_W, 32                       ; gui.s
.set GU_H, 36
.set GU_MX, 40
.set GU_NOW, 48
.set TL_PTR, 0                      ; text.s
.set TL_LEN, 8
.set TL_SIZE, 24
.set SK_SIZE, 32                    ; parity.inc
.set INSIDE_W, 234
.set INSIDE_H, 113
.set MAX_TAB, 26
.set MAX_TITLE, 8                   ; lines
.set MAX_DESC, 32
.set WHITE, 0xffffffff

.globl _av_own, _av_srv
.zerofill __DATA,__common,_av_own,8,3
.zerofill __DATA,__common,_av_srv,8,3
.zerofill __DATA,__bss,av_all,8,3       ; AV*
.zerofill __DATA,__bss,av_n,4,2
.zerofill __DATA,__bss,av_root,4,2      ; i32 the chosen tab, -1 = there is none
.zerofill __DATA,__bss,av_tab,256,3     ; its id, kept when the screen closes
.zerofill __DATA,__bss,av_tabs,4*MAX_TAB,2
.zerofill __DATA,__bss,av_tn,4,2
.zerofill __DATA,__bss,av_w,8,3         ; u32[]: what is drawn of the tab, in the tree's order
.zerofill __DATA,__bss,av_wn,4,2
.zerofill __DATA,__bss,av_wcap,4,2
.zerofill __DATA,__bss,av_box,16,3      ; i32 least x, y, most x, y
.zerofill __DATA,__bss,av_scroll,16,3   ; f64 x, y
.zerofill __DATA,__bss,av_placed,4,2    ; 0 = the tab is put in the middle at the next frame
.zerofill __DATA,__bss,av_fade,4,2      ; f32
.zerofill __DATA,__bss,av_hover,4,2     ; i32 or -1
.zerofill __DATA,__bss,av_drag,4,2      ; 1 = the button is down, 2 = and it moves the tree
.zerofill __DATA,__bss,av_at,8,3        ; i32 the mouse at the last step
.zerofill __DATA,__bss,av_when,8,3      ; ns: the last frame

.macro LDV r, s
    adrp x17, \s@PAGE
    ldr \r, [x17, \s@PAGEOFF]
.endm
.macro STV r, s
    adrp x17, \s@PAGE
    str \r, [x17, \s@PAGEOFF]
.endm
.macro FK r, v                      ; a float; clobbers x16
    .section __TEXT,__literal4,4byte_literals
    .p2align 2
Lfk\@: .float \v
    .text
    adrp x16, Lfk\@@PAGE
    ldr \r, [x16, Lfk\@@PAGEOFF]
.endm
; r = AV* of the index in i
.macro REC r, i
    LDV x16, av_all
    mov w17, #AV_SIZE
    umaddl \r, \i, w17, x16
.endm
.macro NAMES label, list:vararg
    .section __TEXT,__cstring,cstring_literals
    .irp v, \list
Lnm_\label\()_\v: .asciz "gui/sprites/advancements/\v"
    .endr
    .section __DATA,__const
    .p2align 3
\label:
    .irp v, \list
    .quad Lnm_\label\()_\v
    .endr
    .text
.endm
NAMES frames, task_frame_unobtained, challenge_frame_unobtained, goal_frame_unobtained, task_frame_obtained, challenge_frame_obtained, goal_frame_obtained
NAMES boxes, box_unobtained, box_obtained
NAMES tabs, tab_above_left, tab_above_middle, tab_above_right, tab_below_left, tab_below_middle, tab_below_right, tab_left_top, tab_left_middle, tab_left_bottom, tab_right_top, tab_right_middle, tab_right_bottom
NAMES tabs_on, tab_above_left_selected, tab_above_middle_selected, tab_above_right_selected, tab_below_left_selected, tab_below_middle_selected, tab_below_right_selected, tab_left_top_selected, tab_left_middle_selected, tab_left_bottom_selected, tab_right_top_selected, tab_right_middle_selected, tab_right_bottom_selected
.section __TEXT,__const
.p2align 2
; AdvancementTabType: first tab, how many, x, y, step x, step y, w, h, icon x, y
sides:
    .short 0, 8, 0, -28, 32, 0, 28, 32, 6, 9
    .short 8, 8, 0, 136, 32, 0, 28, 32, 6, 6
    .short 16, 5, -28, 0, 0, 28, 32, 28, 10, 5
    .short 21, 5, 248, 0, 0, 28, 32, 28, 6, 5
margins: .short 0, 10, -10, 25, -25     ; findOptimalLines
order:                                  ; TAB_ORDER
    .asciz "minecraft:story/root"
    .asciz "minecraft:nether/root"
    .asciz "minecraft:end/root"
    .asciz "minecraft:adventure/root"
    .asciz "minecraft:husbandry/root"
.text
.p2align 2

FN _av_open
    ADR x9, asked
    adrp x10, _ui_adv@GOTPAGE
    ldr x10, [x10, _ui_adv@GOTPAGEOFF]
    str x9, [x10]
    ret

; source(w0 AS_*, x1)
source:
    ADR x9, _ui
    ldr w9, [x9, #UI_FLAGS]
    LDV x10, _av_own
    LDV x11, _av_srv
    tst w9, #UF_SERVER
    csel x9, x10, x11, eq
    cbz x9, 1f
    br x9
1:  mov x0, #0
    mov w1, #0
    ret

asked:
    cmp w0, #AQ_BACK
    b.eq back
    cmp w0, #AQ_OVER
    b.eq over
    cmp w0, #AQ_DOWN
    b.eq down
    cmp w0, #AQ_WHEEL
    b.eq wheel
    STV wzr, av_drag
    cmp w0, #AQ_UP
    b.eq 9f
    cmp w0, #AQ_CLOSE
    mov w0, #AS_CLOSED
    b.eq source
    STV wzr, av_placed
    STV wzr, av_fade
    STV xzr, av_when
    mov w9, #-1
    STV w9, av_hover
    mov w0, #AS_OPEN
    b source
9:  ret

; ---------------------------------------------------------------- what there is

; rank(x0 AV*) -> w0 0..5: its place among the tabs
rank:
    ENTER
    ldr x19, [x0, #AV_ID]
    ADR x20, order
    mov w21, #0
1:  mov x0, x20
    mov x1, x19
    bl _strcmp
    cbz w0, 2f
    mov x0, x20
    bl _strlen
    add x20, x20, x0
    add x20, x20, #1
    add w21, w21, #1
    cmp w21, #5
    b.lo 1b
2:  mov w0, w21
    LEAVE
; before(w0, w1 index) -> w0 1 when the first has its tab before the second
before:
    ENTER
    REC x19, w0
    REC x20, w1
    mov x0, x19
    bl rank
    mov w21, w0
    mov x0, x20
    bl rank
    cmp w21, w0
    b.ne 1f
    ldr x0, [x19, #AV_ID]
    ldr x1, [x20, #AV_ID]
    bl _strcmp
    cmp w0, #0
1:  cset w0, lt
    LEAVE

; view(): reads the list; the tabs, which one is chosen, and what of it is drawn. adv_view
view:
    ENTER
    mov w0, #AS_LIST
    bl source
    STV x0, av_all
    STV w1, av_n
    mov w20, w1
    ADR x21, av_tabs
    mov w22, #0
    mov w19, #0
1:  cmp w19, w20
    b.hs 5f
    REC x9, w19
    ldr w10, [x9, #AV_PARENT]
    ldr w11, [x9, #AV_FLAGS]
    ldr x12, [x9, #AV_BACK]
    tbz w10, #31, 4f
    cbz x12, 4f
    mvn w11, w11
    tst w11, #AVF_SHOWN
    and w13, w11, #AVF_VISIBLE
    ccmp w13, #0, #0, eq            ; both
    b.ne 4f
    mov w23, w22                    ; into its place; the last ones fall off
2:  cbz w23, 3f
    sub w24, w23, #1
    mov w0, w19
    ldr w1, [x21, w24, uxtw #2]
    bl before
    cbz w0, 3f
    cmp w23, #MAX_TAB
    b.hs 21f
    ldr w9, [x21, w24, uxtw #2]
    str w9, [x21, w23, uxtw #2]
21: mov w23, w24
    b 2b
3:  cmp w23, #MAX_TAB
    b.hs 4f
    str w19, [x21, w23, uxtw #2]
    cmp w22, #MAX_TAB
    cinc w22, w22, lo
4:  add w19, w19, #1
    b 1b
5:  STV w22, av_tn
    STV wzr, av_wn
    mov w9, #-1
    STV w9, av_root
    cbz w22, 9f
    mov w23, #0
6:  ldr w19, [x21, w23, uxtw #2]
    REC x9, w19
    ldr x0, [x9, #AV_ID]
    ADR x1, av_tab
    bl _strcmp
    cbz w0, 7f
    add w23, w23, #1
    cmp w23, w22
    b.lo 6b
    ldr w19, [x21]
7:  mov w0, w19
    bl choose
    ; the tree under it, parents first
    LDV w9, av_wcap
    cmp w20, w9
    b.ls 71f
    STV w20, av_wcap
    LDV x0, av_w
    ubfiz x1, x20, #2, #32
    bl _realloc
    STV x0, av_w
71: LDV x21, av_w
    mov w22, #0
    MOV32 w24, 0x7fffffff
    mov w25, w24
    mvn w26, w24
    mov w27, w26
    mov w23, w19
    mov w28, w20                    ; a list that lies about itself ends as well
8:  cbz w28, 86f
    sub w28, w28, #1
    REC x9, w23
    mov w10, #-1
    cmp w23, w19
    b.eq 81f
    ldr w10, [x9, #AV_PARENT]
    REC x11, w10
    ldp w12, w13, [x11, #AV_UP]
    ldr w14, [x11, #AV_FLAGS]
    mvn w14, w14
    tst w14, #AVF_SHOWN
    and w15, w14, #AVF_VISIBLE
    ccmp w15, #0, #0, eq            ; both
    csel w10, w10, w12, eq
81: str w10, [x9, #AV_UP]
    ldr w14, [x9, #AV_FLAGS]
    mvn w14, w14
    tst w14, #AVF_SHOWN
    and w15, w14, #AVF_VISIBLE
    ccmp w15, #0, #0, eq            ; both
    b.ne 82f
    str w23, [x21, w22, uxtw #2]
    add w22, w22, #1
    ldp w10, w11, [x9, #AV_X]
    cmp w10, w24
    csel w24, w10, w24, lt
    cmp w11, w25
    csel w25, w11, w25, lt
    add w10, w10, #28
    add w11, w11, #27
    cmp w10, w26
    csel w26, w10, w26, gt
    cmp w11, w27
    csel w27, w11, w27, gt
82: ldr w10, [x9, #AV_KID]
    tbz w10, #31, 85f
83: cmp w23, w19
    b.eq 86f
    ldr w10, [x9, #AV_NEXT]
    tbz w10, #31, 85f
    ldr w23, [x9, #AV_PARENT]
    REC x9, w23
    b 83b
85: mov w23, w10
    b 8b
86: STV w22, av_wn
    ADR x9, av_box
    stp w24, w25, [x9]
    stp w26, w27, [x9, #8]
9:  LEAVE
; choose(w0 index): that tab
choose:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    STV w0, av_root
    REC x9, w0
    ldr x1, [x9, #AV_ID]
    ADR x0, av_tab
    mov x2, #256
    bl _strlcpy
    ldp x29, x30, [sp], #16
    ret

; corner() -> w0, w1 the window's upper left
corner:
    ADR x9, _gui
    ldp w0, w1, [x9, #GU_W]
    sub w0, w0, #252
    sub w1, w1, #140
    asr w0, w0, #1
    asr w1, w1, #1
    ret
; tab_at(w0 number) -> w0, w1 its corner in the window, w2, w3 its size, w4, w5 the icon in it, w6 first, middle or last of its
; side + 3 * side. Leaf
tab_at:
    ADR x9, sides
    mov w6, #0
1:  ldrsh w10, [x9]
    ldrsh w11, [x9, #2]
    sub w12, w0, w10
    cmp w12, w11
    b.lo 2f
    add x9, x9, #20
    add w6, w6, #3
    b 1b
2:  ldrsh w0, [x9, #4]
    ldrsh w1, [x9, #6]
    ldrsh w13, [x9, #8]
    ldrsh w14, [x9, #10]
    madd w0, w12, w13, w0
    madd w1, w12, w14, w1
    ldrsh w2, [x9, #12]
    ldrsh w3, [x9, #14]
    ldrsh w4, [x9, #16]
    ldrsh w5, [x9, #18]
    cbz w12, 3f
    add w12, w12, #1
    cmp w12, w11
    mov w12, #1
    cinc w12, w12, eq
    add w6, w6, w12
3:  ret
; tab_hit() -> w0 the tab under the mouse, or -1
tab_hit:
    ENTER
    LDV w20, av_tn
    cmp w20, #2
    b.lo 8f
    bl corner
    ADR x9, _gui
    ldp w21, w22, [x9, #GU_MX]
    sub w21, w21, w0
    sub w22, w22, w1
    mov w19, #0
1:  mov w0, w19
    bl tab_at
    sub w0, w21, w0
    sub w1, w22, w1
    cmp w0, w2
    ccmp w1, w3, #2, lo
    b.lo 9f
    add w19, w19, #1
    cmp w19, w20
    b.lo 1b
8:  mov w19, #-1
9:  mov w0, w19
    LEAVE

; scroll_by(d0, d1): as far as the tree goes beyond the window. adv_scroll_by
scroll_by:
    ADR x9, av_box
    ldp w10, w11, [x9]
    ldp w12, w13, [x9, #8]
    ADR x9, av_scroll
    ldp d2, d3, [x9]
    movi d5, #0
    sub w10, w12, w10
    cmp w10, #INSIDE_W
    b.le 1f
    mov w14, #INSIDE_W
    sub w14, w14, w12
    scvtf d4, w14
    fadd d2, d2, d0
    fmax d2, d2, d4
    fmin d2, d2, d5
1:  sub w11, w13, w11
    cmp w11, #INSIDE_H
    b.le 2f
    mov w14, #INSIDE_H
    sub w14, w14, w13
    scvtf d4, w14
    fadd d3, d3, d1
    fmax d3, d3, d4
    fmin d3, d3, d5
2:  stp d2, d3, [x9]
    ret

; ---------------------------------------------------------------- the mouse

wheel:
    ENTER
    fcvt d8, s0
    bl view
    LDV w9, av_placed
    cbz w9, 9f
    fmov d1, #16.0
    fmul d1, d8, d1
    movi d0, #0
    bl scroll_by
9:  LEAVE

down:
    ENTER
    bl view
    bl tab_hit
    tbnz w0, #31, 1f
    ADR x9, av_tabs
    ldr w19, [x9, w0, uxtw #2]
    REC x9, w19                     ; a server hears it for the open tab too
    ldr x1, [x9, #AV_ID]
    mov w0, #AS_TAB
    bl source
    LDV w9, av_root
    cmp w9, w19
    b.eq 9f
    mov w0, w19
    bl choose
    STV wzr, av_placed
    b 9f
1:  mov w9, #1
    STV w9, av_drag
    ADR x9, _gui
    ldr x9, [x9, #GU_MX]
    STV x9, av_at
9:  LEAVE

; dragged(): once a frame. The first step only starts it. advancements_drag
dragged:
    LDV w9, av_drag
    cbz w9, 9f
    ADR x10, _gui
    ldr x10, [x10, #GU_MX]
    LDV x11, av_at
    cmp x10, x11
    b.eq 9f
    STV x10, av_at
    cmp w9, #1
    b.ne 1f
    mov w9, #2
    STV w9, av_drag
    ret
1:  sub w12, w10, w11
    lsr x10, x10, #32
    lsr x11, x11, #32
    sub w13, w10, w11
    scvtf d0, w12
    scvtf d1, w13
    b scroll_by
9:  ret

; hover(w0, w1 the window's corner, w2, w3 scrolled): AdvancementTab.tick at the pace of the ticks. adv_tick_hover
hover:
    ENTER
    mov w23, w2
    mov w24, w3
    ADR x9, _gui
    ldp w21, w22, [x9, #GU_MX]
    sub w21, w21, w0
    sub w21, w21, #9
    sub w22, w22, w1
    sub w22, w22, #18
    ldr x10, [x9, #GU_NOW]
    LDV x11, av_when
    STV x10, av_when
    sub x10, x10, x11
    cmp x11, #0
    csel x10, xzr, x10, eq
    ucvtf d0, x10
    MOV32 w9, 50000000
    ucvtf d1, w9
    fdiv d0, d0, d1
    fcvt s8, d0
    fmov s1, #5.0
    fmin s8, s8, s1                 ; ticks
    mov w19, #-1
    sub w9, w21, #1
    cmp w9, #INSIDE_W-1
    b.hs 3f
    sub w9, w22, #1
    cmp w9, #INSIDE_H-1
    b.hs 3f
    LDV x20, av_w
    LDV w25, av_wn
1:  cbz w25, 3f
    sub w25, w25, #1
    ldr w26, [x20], #4
    REC x9, w26
    ldr w10, [x9, #AV_FLAGS]
    and w10, w10, #AVF_HIDDEN|AVF_DONE
    cmp w10, #AVF_HIDDEN
    b.eq 1b
    ldp w10, w11, [x9, #AV_X]
    add w10, w10, w23
    add w11, w11, w24
    sub w10, w21, w10
    sub w11, w22, w11
    cmp w10, #26
    ccmp w11, #26, #2, ls
    b.hi 1b
    mov w19, w26
3:  STV w19, av_hover
    LDV s0, av_fade
    cmp w19, #0
    FK s1, 0.06
    FK s2, 0.3
    b.ge 4f
    FK s1, -0.12
    fmov s2, #1.0
4:  fmadd s0, s8, s1, s0
    movi d3, #0
    fmax s0, s0, s3
    fmin s0, s0, s2
    STV s0, av_fade
    LEAVE

; ---------------------------------------------------------------- drawing

; middle(cstr, w1 twice the middle, w2 y): white with a shadow, its left edge rounded down
middle:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    bl _text_width
    sub w1, w20, w0
    asr w1, w1, #1
    mov x0, x19
    mov w2, w21
    mov w3, #WHITE
    mov w4, #1
    bl _text_draw
    LEAVE
.macro HLINE x0, x1, y, dy=0
    mov w0, \x0
    mov w1, \x1
    add w2, \y, #\dy
    bl hline
.endm
.macro VLINE x, dx, y0, y1
    add w0, \x, #\dx
    mov w1, \y0
    mov w2, \y1
    bl vline
.endm
; hline(w0, w1 from and to, w2 y), vline(w0 x, w1, w2 between), color w28
hline:
    cmp w0, w1
    csel w9, w0, w1, lt
    csel w10, w1, w0, lt
    mov w1, w2
    sub w2, w10, w9
    add w2, w2, #1
    mov w0, w9
    mov w3, #1
    mov w4, w28
    b _gui_fill
vline:
    cmp w1, w2
    csel w9, w1, w2, lt
    csel w10, w2, w1, lt
    sub w3, w10, w9
    subs w3, w3, #1
    b.le 1f
    add w1, w9, #1
    mov w2, #1
    mov w4, w28
    b _gui_fill
1:  ret

; lines(w19, w20 where the tree begins, w28 color): black below, white above. AdvancementWidget.extractConnectivity
lines:
    ENTER
    LDV x21, av_w
    LDV w22, av_wn
1:  cbz w22, 9f
    sub w22, w22, #1
    ldr w9, [x21], #4
    REC x10, w9
    ldr w9, [x10, #AV_UP]
    tbnz w9, #31, 1b
    ldp w26, w27, [x10, #AV_X]
    REC x10, w9
    ldp w23, w25, [x10, #AV_X]
    add w23, w23, w19
    add w24, w23, #30               ; where it turns
    add w23, w23, #13
    add w25, w25, w20
    add w25, w25, #13
    add w26, w26, w19
    add w26, w26, #13
    add w27, w27, w20
    add w27, w27, #13
    tbnz w28, #0, 2f
    HLINE w24, w23, w25, -1
    add w0, w24, #1
    HLINE w0, w23, w25
    HLINE w24, w23, w25, 1
    sub w1, w24, #1
    HLINE w26, w1, w27, -1
    sub w1, w24, #1
    HLINE w26, w1, w27
    sub w1, w24, #1
    HLINE w26, w1, w27, 1
    VLINE w24, -1, w27, w25
    VLINE w24, 1, w27, w25
    b 1b
2:  HLINE w24, w23, w25
    HLINE w26, w24, w27
    VLINE w24, 0, w27, w25
    b 1b
9:  LEAVE

; framed(x0 AV*, w1 1 = as obtained, w2 x, w3 y): the frame at x + 3 and the icon in it
framed:
    ENTER
    mov x19, x0
    mov w20, w2
    mov w21, w3
    ldr w9, [x19, #AV_FRAME]
    mov w10, #3
    madd w9, w1, w10, w9
    ADR x10, frames
    ldr x0, [x10, w9, uxtw #3]
    bl _gui_tex
    add w1, w20, #3
    mov w2, w21
    mov w3, #26
    mov w4, #26
    mov w5, #WHITE
    bl _gui_picture
    add x0, x19, #AV_ICON
    add w1, w20, #8
    add w2, w21, #5
    bl _gui_item
    LEAVE

; where() -> w23, w24 how far the tree is moved
where:
    ADR x9, av_scroll
    ldp d0, d1, [x9]
    fcvtms w23, d0
    fcvtms w24, d1
    ret

; back(): the window, the tree in it and the tabs. draw_advancements
back:
    ENTER
    bl view
    LDV w9, av_placed
    cbnz w9, 1f
    LDV w9, av_wn
    cbz w9, 1f
    mov w9, #1
    STV w9, av_placed
    ADR x9, av_box
    ldp w10, w11, [x9]
    ldp w12, w13, [x9, #8]
    add w10, w10, w12
    add w11, w11, w13
    mov w14, #2
    sdiv w10, w10, w14
    sdiv w11, w11, w14
    mov w12, #117
    mov w13, #56
    sub w10, w12, w10
    sub w11, w13, w11
    scvtf d0, w10
    scvtf d1, w11
    ADR x9, av_scroll
    stp d0, d1, [x9]
1:  bl dragged
    bl corner
    mov w19, w0
    mov w20, w1
    add w21, w19, #9
    add w22, w20, #18
    bl where
    mov w0, w19
    mov w1, w20
    mov w2, w23
    mov w3, w24
    bl hover
    LDV w25, av_root
    tbz w25, #31, 2f
    mov w0, w21
    mov w1, w22
    mov w2, #INSIDE_W
    mov w3, #INSIDE_H
    MOV32 w4, 0xff000000
    bl _gui_fill
    b 3f
2:  bl inside
    REC x9, w25
    ldr x0, [x9, #AV_BACK]
    bl _gui_texd
    mov w9, #16
    sdiv w10, w23, w9
    msub w10, w10, w9, w23
    sdiv w11, w24, w9
    msub w11, w11, w9, w24
    add w1, w21, w10
    sub w1, w1, #16
    add w2, w22, w11
    sub w2, w2, #16
    mov w3, #17*16
    mov w4, #10*16
    mov w5, #16
    mov w6, #16
    mov w7, #WHITE
    bl _gui_tile
    bl _gui_pop
3:  CSTR x0, "gui/advancements/window"
    bl _gui_tex
    mov w1, w19
    mov w2, w20
    mov w3, #252
    mov w4, #140
    mov w5, #0
    mov w6, #0
    mov w7, #WHITE
    bl _gui_blit
    CSTR x0, "gui.advancements"
    bl _gui_tr
    ADR x9, _gui
    ldr w1, [x9, #GU_W]
    mov w2, #12
    bl middle
    tbz w25, #31, 4f
    CSTR x0, "advancements.empty"
    bl _gui_tr
    lsl w1, w21, #1
    add w1, w1, #INSIDE_W
    add w2, w22, #52
    bl middle
    CSTR x0, "advancements.sad_label"
    bl _gui_tr
    lsl w1, w21, #1
    add w1, w1, #INSIDE_W
    add w2, w22, #INSIDE_H-9
    bl middle
    b 7f
4:  bl inside
    stp w19, w20, [sp, #-16]!
    add w19, w21, w23
    add w20, w22, w24
    MOV32 w28, 0xff000000
    bl lines
    mov w28, #WHITE
    bl lines
    LDV x26, av_w
    LDV w27, av_wn
5:  cbz w27, 6f
    sub w27, w27, #1
    ldr w9, [x26], #4
    REC x0, w9
    ldr w9, [x0, #AV_FLAGS]
    and w10, w9, #AVF_HIDDEN|AVF_DONE
    cmp w10, #AVF_HIDDEN
    b.eq 5b
    ubfx w1, w9, #2, #1
    ldp w2, w3, [x0, #AV_X]
    add w2, w2, w19
    add w3, w3, w20
    sub w9, w2, w21                 ; an icon out of sight costs much
    add w9, w9, #29
    cmp w9, #INSIDE_W+29
    b.hs 5b
    sub w9, w3, w22
    add w9, w9, #26
    cmp w9, #INSIDE_H+26
    b.hs 5b
    bl framed
    b 5b
6:  ldp w19, w20, [sp], #16
    bl _gui_pop
7:  LDV w26, av_tn                  ; a single one has no tab
    cmp w26, #2
    b.lo 10f
    mov w27, #0
8:  mov w0, w27
    bl tab_at
    ADR x9, tabs
    ADR x10, tabs_on
    ADR x11, av_tabs
    ldr w11, [x11, w27, uxtw #2]
    cmp w11, w25
    csel x9, x10, x9, eq
    add w21, w0, w19
    add w22, w1, w20
    mov w23, w2
    mov w24, w3
    ldr x0, [x9, w6, uxtw #3]
    bl _gui_tex
    mov w1, w21
    mov w2, w22
    mov w3, w23
    mov w4, w24
    mov w5, #WHITE
    bl _gui_picture
    add w27, w27, #1
    cmp w27, w26
    b.lo 8b
    mov w27, #0
9:  mov w0, w27
    bl tab_at
    ADR x11, av_tabs
    ldr w11, [x11, w27, uxtw #2]
    add w9, w0, w19
    add w10, w1, w20
    REC x0, w11
    add x0, x0, #AV_ICON
    add w1, w9, w4
    add w2, w10, w5
    bl _gui_item
    add w27, w27, #1
    cmp w27, w26
    b.lo 9b
10: tbnz w25, #31, 11f
    REC x9, w25
    ldr x0, [x9, #AV_TITLE]
    b 12f
11: CSTR x0, "gui.advancements"
    bl _gui_tr
12: add w1, w19, #8
    add w2, w20, #6
    MOV32 w3, 0xff404040
    mov w4, #0
    bl _text_draw
    LEAVE
; inside(w21, w22): from now on only in the window
inside:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _gui_push
    mov w0, w21
    mov w1, w22
    mov w2, #INSIDE_W
    mov w3, #INSIDE_H
    bl _gui_clip
    ldp x29, x30, [sp], #16
    ret

; over(): the shade, what is said about an advancement, the name of a tab
over:
    ENTER 16
    LDV w25, av_root
    tbnz w25, #31, 1f
    bl corner
    add w21, w0, #9
    add w22, w1, #18
    LDV s0, av_fade
    MOV32 w9, 0x437f0000            ; 255
    fmov s1, w9
    fmul s0, s0, s1
    fcvtms w9, s0
    lsl w4, w9, #24
    mov w0, w21
    mov w1, w22
    mov w2, #INSIDE_W
    mov w3, #INSIDE_H
    bl _gui_fill
    LDV w0, av_hover
    tbnz w0, #31, 1f
    bl said
1:  bl tab_hit
    tbnz w0, #31, 9f
    ADR x9, av_tabs
    ldr w10, [x9, w0, uxtw #2]
    REC x9, w10
    ldr x9, [x9, #AV_TITLE]
    str x9, [sp]
    mov x0, sp
    mov w1, #1
    ADR x9, _gui
    ldp w2, w3, [x9, #GU_MX]
    bl _gui_tooltip
9:  LEAVE

; widest(x0 TL*, w1 lines) -> w0
widest:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, #0
1:  cbz w20, 2f
    sub w20, w20, #1
    mov x0, x19
    bl _text_line_width
    cmp w0, w21
    csel w21, w0, w21, gt
    add x19, x19, #TL_SIZE
    b 1b
2:  mov w0, w21
    LEAVE
; progress(x0 out, 64 bytes, w1 got, w2 of): advancements.progress
progress:
    ENTER 48
    mov x19, x0
    mov w20, w2
    mov w2, w1
    add x0, sp, #16
    bl number
    mov w2, w20
    add x0, sp, #32
    bl number
    add x9, sp, #16
    add x10, sp, #32
    stp x9, x10, [sp]
    CSTR x0, "advancements.progress"
    bl _gui_tr
    mov x2, x0
    mov x0, x19
    mov x1, #64
    mov x3, sp
    mov w4, #2
    bl _gui_fmt
    LEAVE
; number(x0 out, w2)
number:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov w2, w2
    str x2, [sp, #16]
    sub sp, sp, #16
    str x2, [sp]
    mov x1, #16
    CSTR x2, "%u"
    bl _snprintf
    mov sp, x29
    ldp x29, x30, [sp], #32
    ret
; box(w0 1 = obtained, w1 x, w2 y, w3 w, w4 h)
box:
    ENTER
    mov w19, w1
    mov w20, w2
    mov w21, w3
    mov w22, w4
    ADR x9, boxes
    ldr x0, [x9, w0, uxtw #3]
    bl _gui_tex
    mov w1, w19
    mov w2, w20
    mov w3, w21
    mov w4, w22
    mov w5, #WHITE
    bl _gui_sprite
    LEAVE
; put(x0 TL*, w1 lines, w2 x, w3 y, w4 color)
put:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
1:  cbz w20, 9f
    sub w20, w20, #1
    mov x0, x19
    mov w1, w21
    mov w2, w22
    mov w3, w23
    mov w4, #1
    bl _text_line
    add x19, x19, #TL_SIZE
    add w22, w22, #9
    b 1b
9:  LEAVE

; said(w0 index, w21, w22 the inside): AdvancementWidget.extractHover. adv_widget_text and adv_draw_hover
.set SA_WIDE, 0                     ; w: the width at which the description looks best
.set SA_BEST, 4                     ; how far that is from the title's
.set SA_FIRST, 8
.set SA_LEFT, 12
.set SA_NT, 16
.set SA_ND, 20
.set SA_DESCH, 24
.set SA_BOX, 28
.set SA_TEXT, 32
.set SA_TITLE, SA_TEXT+64
.set SA_DESC, SA_TITLE+MAX_TITLE*TL_SIZE
.set SA_SIZE, SA_DESC+MAX_DESC*TL_SIZE
said:
    ENTER SA_SIZE
    REC x19, w0
    ldr x0, [x19, #AV_TITLE]
    mov w1, #163
    mov w2, #MAX_TITLE
    add x3, sp, #SA_TITLE
    bl _text_wrap
    str w0, [sp, #SA_NT]
    mov w1, w0
    add x0, sp, #SA_TITLE
    bl widest
    mov w9, #80
    cmp w0, w9
    csel w0, w0, w9, gt
    add w20, w0, #29                ; the width
    ldr w2, [x19, #AV_TOTAL]
    cmp w2, #2
    b.lo 1f
    mov w1, w2
    add x0, sp, #SA_TEXT
    bl progress
    add x0, sp, #SA_TEXT
    bl _text_width
    add w20, w20, w0
    add w20, w20, #8
    ; findOptimalLines
1:  mov w23, #0
    MOV32 w9, 0x7fffffff
    stp w20, w9, [sp, #SA_WIDE]
2:  ADR x9, margins
    ldrsh w9, [x9, w23, uxtw #1]
    sub w24, w20, w9
    ldr x0, [x19, #AV_DESC]
    mov w1, w24
    mov w2, #MAX_DESC
    add x3, sp, #SA_DESC
    bl _text_wrap
    mov w1, w0
    add x0, sp, #SA_DESC
    bl widest
    subs w9, w0, w20
    cneg w9, w9, mi
    ldr w10, [sp, #SA_BEST]
    cmp w9, w10
    b.ge 3f
    stp w24, w9, [sp, #SA_WIDE]
3:  cmp w9, #10
    b.le 4f
    add w23, w23, #1
    cmp w23, #5
    b.lo 2b
4:  ldr w24, [sp, #SA_WIDE]
    cmp w9, #10                     ; near enough: this one, though another may be as near
    b.gt 41f
    ADR x9, margins
    ldrsh w9, [x9, w23, uxtw #1]
    sub w24, w20, w9
41: ldr x0, [x19, #AV_DESC]
    mov w1, w24
    mov w2, #MAX_DESC
    add x3, sp, #SA_DESC
    bl _text_wrap
    str w0, [sp, #SA_ND]
    mov w1, w0
    add x0, sp, #SA_DESC
    bl widest
    cmp w0, w20
    csel w20, w0, w20, gt
    add w20, w20, #8

    bl where
    ldp w9, w10, [x19, #AV_X]
    add w23, w23, w9                ; where it is in the window
    add w24, w24, w10
    ldr w9, [sp, #SA_NT]
    add w9, w9, w9, lsl #3
    add w25, w9, #17                ; the title bar: height, top, bottom
    mov w10, #26
    sub w9, w10, w25
    mov w10, #2
    sdiv w9, w9, w10
    add w26, w24, w9
    add w27, w26, w25
    ldr w9, [sp, #SA_ND]
    add w28, w9, w9, lsl #3
    add w9, w28, #6
    str w9, [sp, #SA_DESCH]
    ; to the left when there is no room on the right
    sub w9, w21, #9
    add w9, w9, w23
    add w9, w9, w20
    add w9, w9, #26
    ADR x10, _gui
    ldr w10, [x10, #GU_W]
    cmp w9, w10
    cset w11, ge
    str w11, [sp, #SA_LEFT]
    sub w9, w23, w20
    add w9, w9, #32
    csel w9, w9, w23, ge
    str w9, [sp, #SA_BOX]           ; its left edge
    ; how much of it is there
    ldp w9, w10, [x19, #AV_GOT]
    movi d0, #0
    cbz w10, 5f
    ucvtf s0, w9
    ucvtf s1, w10
    fdiv s0, s0, s1
5:  scvtf s1, w20
    fmul s1, s0, s1
    fcvtms w9, s1
    str w9, [sp, #SA_FIRST]
    ldr w0, [sp, #SA_ND]
    cbz w0, 6f
    CSTR x0, "gui/sprites/advancements/title_box"
    bl _gui_tex
    ldr w1, [sp, #SA_BOX]
    ldr w9, [sp, #SA_DESCH]
    add w4, w25, w9
    bl up                           ; above when there is no room below
    sub w9, w27, w4
    csel w2, w9, w26, ge
    add w1, w1, w21
    add w2, w2, w22
    mov w3, w20
    mov w5, #WHITE
    bl _gui_sprite
6:  ldp w9, w10, [x19, #AV_GOT]
    cmp w10, #0
    ccmp w9, w10, #0, ne
    b.eq 7f                         ; all of it; amount >= 1
    ldr w11, [sp, #SA_FIRST]
    mov w0, #0
    cmp w11, #2
    b.lt 71f
    mov w0, #1
    sub w12, w20, #2
    cmp w11, w12
    b.gt 71f
    ; a part: two boxes 200 wide, one cut at the right, one at the left
    bl _gui_push
    ldr w0, [sp, #SA_BOX]
    add w0, w0, w21
    add w1, w26, w22
    ldr w2, [sp, #SA_FIRST]
    mov w3, w25
    bl _gui_clip
    mov w0, #1
    ldr w1, [sp, #SA_BOX]
    add w1, w1, w21
    add w2, w26, w22
    mov w3, #200
    mov w4, w25
    bl box
    bl _gui_pop
    bl _gui_push
    ldr w0, [sp, #SA_BOX]
    add w0, w0, w21
    ldr w2, [sp, #SA_FIRST]
    add w0, w0, w2
    sub w2, w20, w2
    add w1, w26, w22
    mov w3, w25
    bl _gui_clip
    mov w0, #0
    ldr w1, [sp, #SA_BOX]
    add w1, w1, w21
    add w1, w1, w20
    sub w1, w1, #200
    add w2, w26, w22
    mov w3, #200
    mov w4, w25
    bl box
    bl _gui_pop
    mov w1, #0
    b 8f
7:  mov w0, #1
    ldr w1, [sp, #SA_BOX]
    add w1, w1, w21
    add w2, w26, w22
    mov w3, w20
    mov w4, w25
    bl box
    mov w1, #1
    b 8f
71: ldr w1, [sp, #SA_BOX]
    add w1, w1, w21
    add w2, w26, w22
    mov w3, w20
    mov w4, w25
    bl box
    mov w1, #0
8:  str w1, [sp, #SA_FIRST]         ; from now on: its frame is that of an obtained one
    ; the title, and how much of it at the other end
    ldr w9, [sp, #SA_LEFT]
    ldr w10, [sp, #SA_BOX]
    add w10, w10, #5
    add w11, w23, #32
    cmp w9, #0
    csel w2, w10, w11, ne
    add w2, w2, w21
    add w3, w26, #9
    add w3, w3, w22
    add x0, sp, #SA_TITLE
    ldr w1, [sp, #SA_NT]
    mov w4, #WHITE
    bl put
    ldp w1, w2, [x19, #AV_GOT]
    cmp w2, #2
    b.lo 9f
    add x0, sp, #SA_TEXT
    bl progress
    add x0, sp, #SA_TEXT
    bl _text_width
    sub w1, w23, w0
    add w10, w1, w20
    sub w10, w10, #5
    ldr w9, [sp, #SA_LEFT]
    cmp w9, #0
    csel w1, w1, w10, ne
    add w1, w1, w21
    add w2, w26, #9
    add w2, w2, w22
    add x0, sp, #SA_TEXT
    mov w3, #WHITE
    mov w4, #1
    bl _text_draw
9:  bl up
    sub w9, w26, w28
    add w9, w9, #1
    csel w3, w9, w27, ge
    add w3, w3, w22
    ldr w2, [sp, #SA_BOX]
    add w2, w2, #5
    add w2, w2, w21
    MOV32 w4, 0xff55ff55            ; the description has its color from its frame
    MOV32 w9, 0xffaa00aa
    ldr w10, [x19, #AV_FRAME]
    cmp w10, #1
    csel w4, w9, w4, eq
    add x0, sp, #SA_DESC
    ldr w1, [sp, #SA_ND]
    bl put
    mov x0, x19
    ldr w1, [sp, #SA_FIRST]
    add w2, w23, w21
    add w3, w24, w22
    bl framed
    LEAVE
; up(w27) -> flags ge: no room below the title. Clobbers w9
up: ldr w9, [sp, #SA_DESCH]
    add w9, w9, w27
    cmp w9, #INSIDE_H
    ret
