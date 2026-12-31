; The advancements of a world of our own, for the screen (advui.s): the pack's definitions and the player's progress, which
; advance.s keeps. Follows crates/horizon-client/src/advancements.rs (Tree::visible) and
; game/interface/advancements_screen.rs (adv_view) of reference/horizon. Main thread only.
;   _ao_open(): once, after _adv_init and _av_open
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "ui.inc"
.include "advance.inc"

.set NV_SIZE, 48                    ; nbt.s
.set TAG_COMPOUND, 10
.set MAX_COMP, 1024                 ; bytes of an icon's components
.set R_SAME, 0                      ; what a node says about those below it
.set R_SHOW, 1
.set R_HIDE, 2

.zerofill __DATA,__bss,ao_all,8,3   ; AV[] by advancement, 0 = not made yet
.zerofill __DATA,__bss,ao_n,4,2

.macro LDV r, s
    adrp x17, \s@PAGE
    ldr \r, [x17, \s@PAGEOFF]
.endm
.macro STV r, s
    adrp x17, \s@PAGE
    str \r, [x17, \s@PAGEOFF]
.endm
; r = AV* of the index in i
.macro REC r, i
    LDV x16, ao_all
    mov w17, #AV_SIZE
    umaddl \r, \i, w17, x16
.endm

.text
.p2align 2

FN _ao_open
    ADR x9, asked
    adrp x10, _av_own@GOTPAGE
    ldr x10, [x10, _av_own@GOTPAGEOFF]
    str x9, [x10]
    ret

; asked(w0 AS_*): AS_LIST -> x0 AV*, w1 how many
asked:
    ENTER
    cmp w0, #AS_OPEN
    b.hi 9f
    b.eq 5f
    LDV x9, ao_all
    cbz x9, 8f
    mov w19, #0
1:  LDV w9, ao_n
    cmp w19, w9
    b.hs 8f
    REC x9, w19
    ldr w10, [x9, #AV_PARENT]
    ldr w11, [x9, #AV_FLAGS]
    tbz w10, #31, 2f
    tbz w11, #0, 2f                 ; AVF_SHOWN
    mov w0, w19
    mov w1, #R_SAME
    mov w2, #R_SAME
    bl walk
2:  add w19, w19, #1
    b 1b
5:  LDV x9, ao_all
    cbnz x9, 6f
    bl make
6:  bl words
8:  LDV x0, ao_all
    LDV w1, ao_n
9:  LEAVE

; walk(w0 index, w1 what its parent says, w2 its grandparent) -> w0 1 when it or one below it is done. Fills in the progress.
; Tree::visible: seen is what is done, what leads there, and what is not hidden within two steps of it
walk:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    REC x22, w19
    bl _adv_progress
    stp w0, w1, [x22, #AV_GOT]
    mov w0, w19
    bl _adv_done
    cmp w0, #0
    cset w23, ne
    ldr w9, [x22, #AV_FLAGS]
    and w9, w9, #~AVF_DONE
    orr w9, w9, w23, lsl #2         ; AVF_DONE
    str w9, [x22, #AV_FLAGS]
    mov w24, #R_HIDE
    tbz w9, #0, 1f                  ; not AVF_SHOWN
    mov w24, #R_SHOW
    cbnz w23, 1f
    ubfx w24, w9, #1, #1            ; AVF_HIDDEN
    lsl w24, w24, #1                ; R_HIDE or R_SAME
1:  ldr w25, [x22, #AV_KID]
2:  tbnz w25, #31, 3f
    mov w0, w25
    mov w1, w24
    mov w2, w20
    bl walk
    orr w23, w23, w0
    REC x9, w25
    ldr w25, [x9, #AV_NEXT]
    b 2b
3:  cmp w24, #R_SAME                ; the nearest of the three that says anything
    csel w9, w24, w20, ne
    cmp w9, #R_SAME
    csel w9, w9, w21, ne
    cmp w9, #R_SHOW
    cset w9, eq
    orr w9, w9, w23
    ldr w10, [x22, #AV_FLAGS]
    bfi w10, w9, #3, #1             ; AVF_VISIBLE
    str w10, [x22, #AV_FLAGS]
    mov w0, w23
    LEAVE

; make(): what never changes
make:
    ENTER NV_SIZE+MAX_COMP
    bl _adv_count
    cbz w0, 9f
    mov w20, w0
    CSTR x0, "mcasm/advancements"
    mov x1, sp
    bl _json_file
    cbz x0, 9f
    mov x24, x0
    mov w9, #AV_SIZE
    umull x0, w20, w9
    bl _rt_alloc
    STV x0, ao_all
    STV w20, ao_n
    mov w19, #0
1:  mov w0, w19
    bl _adv_rec
    mov x21, x0
    REC x22, w19
    ldr w0, [x21, #AD_NAME]
    bl _pack_str
    str x0, [x22, #AV_ID]
    ldr w9, [x21, #AD_PARENT]
    sub w9, w9, #1
    str w9, [x22, #AV_PARENT]
    ldr w9, [x21, #AD_X]
    mov w10, #28
    mul w9, w9, w10
    ldr s0, [x21, #AD_Y]
    mov w10, #27
    scvtf s1, w10
    fmul s0, s0, s1
    fcvtms w10, s0
    stp w9, w10, [x22, #AV_X]
    ldr w9, [x21, #AD_FLAGS]
    ubfx w10, w9, #ADF_FRAME, #2
    and w11, w9, #ADF_DISPLAY|ADF_HIDDEN    ; the same bits
    tst w9, #ADF_TOAST
    mov w12, #AVF_TOAST
    csel w12, w12, wzr, ne
    orr w11, w11, w12
    stp w10, w11, [x22, #AV_FRAME]
    ; the children
    mov w0, w19
    bl _adv_kids
    mov w9, #-1
    add x10, x22, #AV_KID
2:  cbz w1, 3f
    sub w1, w1, #1
    ldr w11, [x0], #4
    str w11, [x10]
    REC x12, w11
    add x10, x12, #AV_NEXT
    b 2b
3:  str w9, [x10]
    ldr w10, [x22, #AV_PARENT]
    tbz w10, #31, 4f                ; a root has no brothers
    str w9, [x22, #AV_NEXT]
4:  ldr w9, [x21, #AD_FLAGS]
    tbz w9, #0, 8f                  ; ADF_DISPLAY
    ldr w0, [x21, #AD_BACK]
    cbz w0, 5f
    bl _pack_str
    mov x23, x0
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    add x9, x23, #10
    cmp w0, #0
    csel x9, x9, x23, eq
    str x9, [x22, #AV_BACK]
5:  add x0, x22, #AV_ICON
    ldr w1, [x21, #AD_ICON]
    mov w2, #1
    bl _item_set
    ldr w9, [x21, #AD_ICONCOMP]
    cbz w9, 8f
    add x9, x24, x9, lsl #2         ; offsets are from the start of the row
    ldp w10, w23, [x9]
    ldr w11, [x9, #8]
    cmp w10, #TAG_COMPOUND
    b.ne 8f
    cmp w23, #MAX_COMP-3
    b.hi 8f
    add x1, x24, x11, lsl #2
    strb w10, [sp, #NV_SIZE]        ; as a file has it: the type, an empty name
    strh wzr, [sp, #NV_SIZE+1]
    add x0, sp, #NV_SIZE+3
    mov w2, w23
    bl _memcpy
    mov x0, sp
    add x1, sp, #NV_SIZE
    add w2, w23, #3
    bl _nbtr_root
    cbz w0, 8f
    add x0, x22, #AV_ICON
    mov x1, sp
    bl _item_comp_set
8:  add w19, w19, #1
    cmp w19, w20
    b.lo 1b
9:  LEAVE
; words(): titles and descriptions in the language of now
words:
    ENTER
    mov w19, #0
1:  LDV w9, ao_n
    cmp w19, w9
    b.hs 9f
    REC x20, w19
    ldr w9, [x20, #AV_FLAGS]
    tbz w9, #0, 2f                  ; AVF_SHOWN
    mov w0, w19
    bl _adv_rec
    mov x21, x0
    ldr w0, [x21, #AD_TITLE]
    bl _pack_str
    bl _gui_tr
    str x0, [x20, #AV_TITLE]
    ldr w0, [x21, #AD_DESC]
    bl _pack_str
    bl _gui_tr
    str x0, [x20, #AV_DESC]
2:  add w19, w19, #1
    b 1b
9:  LEAVE
