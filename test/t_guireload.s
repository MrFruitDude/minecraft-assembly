; The interface's atlas with resource packs: gui.s _gui_reload, _gui_keep, its growth, text.s _text_reload.
; Build: TN=guireload tools/t.sh gui text assets font json pack item nbt ../test/stub_gui
; _rp_active is ours, so the game's own pictures stand for a pack's. SKIP without the game's files
.include "test.inc"
.set SR_X, 0
.set SR_Y, 2
.set SR_W, 4
.set SR_H, 6
.zerofill __DATA,__bss,sent_h,4,2
.zerofill __DATA,__bss,sent_n,4,2
.zerofill __DATA,__bss,kept,32,4
.zerofill __DATA,__bss,big,32*24,4
.zerofill __DATA,__bss,active,4,2
.set MANY, 255                      ; and the one with the pattern: as many as _gui_keep takes
.zerofill __DATA,__bss,many,32*(MANY+1),4
.text
FN _rp_active
    ADR x0, active
    ldr w0, [x0]
    ret
FN _gfx_set_gui
    ADR x9, sent_h
    str w2, [x9]
    ADR x9, sent_n
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
FN _gfx_gui_rect
    ret
; pattern(w0 1 = write, 0 = compare) of the kept picture -> w0 1
pattern:
    ENTER 0
    mov w19, w0
    ADR x0, kept
    bl _gui_at
    mov w20, #1
    mov w9, #0
1:  mov w10, #0
2:  mov w11, #977
    madd w11, w9, w11, w10
    orr w11, w11, #0xff000000
    cbz w19, 3f
    str w11, [x0, w10, uxtw #2]
3:  ldr w12, [x0, w10, uxtw #2]
    cmp w12, w11
    csel w20, w20, wzr, eq
    add w10, w10, #1
    cmp w10, #64
    b.lo 2b
    add x0, x0, #2048*4
    add w9, w9, #1
    cmp w9, #64
    b.lo 1b
    mov w0, w20
    LEAVE
; colored(x0 pixels, w1 n): 16 by 16 of n's color. is_colored -> w0 1. Leaf
colored:
    mov w9, #16
1:  mov w10, #16
2:  sub w10, w10, #1
    str w1, [x0, w10, uxtw #2]
    cbnz w10, 2b
    add x0, x0, #2048*4
    subs w9, w9, #1
    b.ne 1b
    ret
is_colored:
    mov w9, #16
    mov w12, #1
1:  mov w10, #16
2:  sub w10, w10, #1
    ldr w11, [x0, w10, uxtw #2]
    cmp w11, w1
    csel w12, w12, wzr, eq
    cbnz w10, 2b
    add x0, x0, #2048*4
    subs w9, w9, #1
    b.ne 1b
    mov w0, w12
    ret
FN _main
    ENTER 32
    bl _assets_open
    cbz w0, 1f
    CSTR x0, "SKIP: the game's files are not here\n"
    bl _printf
    b 9f
1:  CKCALL _gui_reload              ; before anything was read
    CKCALL _text_reload
    CKCALL _text_open
    cmp w0, #200
    cset w0, hi
    CHECK "glyphs", #0
    CSTR x0, "The quick brown fox 0123"
    bl _text_width
    mov w19, w0
    CSTR x0, "misc/enchanted_glint_item"
    bl _gui_tex
    ldr x9, [x0]
    MOV64 x10, 0x0080008000000000
    cmp x9, x10
    cset w0, eq
    CHECK "glint", #0
    ; one that stays
    mov w0, #64
    mov w1, #64
    ADR x2, kept
    CKCALL _gui_blank
    ADR x0, kept
    CKCALL _gui_keep
    mov w0, #1
    bl pattern
    ADR x0, kept
    bl _gui_touch
    bl _gui_upload
    ADR x9, sent_h
    ldr w9, [x9]
    cmp w9, #2048
    cset w0, eq
    CHECK "height at first", #0
    ; more than fits: it grows, and nothing lies over anything else
    mov w20, #0
2:  mov w0, #1000
    mov w1, #1000
    ADR x2, big
    add x2, x2, x20, lsl #5
    CKCALL _gui_blank
    cmp x0, #0
    cset w0, ne
    CHECK "room", x20
    add w20, w20, #1
    cmp w20, #20
    b.lo 2b
    mov w20, #0
3:  add w21, w20, #1
4:  cmp w21, #20
    b.hs 5f
    ADR x9, big
    add x10, x9, x20, lsl #5
    add x11, x9, x21, lsl #5
    ldrh w12, [x10, #SR_X]
    ldrh w13, [x11, #SR_X]
    ldrh w14, [x10, #SR_Y]
    ldrh w15, [x11, #SR_Y]
    subs w12, w12, w13
    cneg w12, w12, mi
    subs w14, w14, w15
    cneg w14, w14, mi
    cmp w12, w14
    csel w12, w12, w14, hi
    cmp w12, #1000
    cset w0, hs
    CHECK "apart", x21
    add w21, w21, #1
    b 4b
5:  add w20, w20, #1
    cmp w20, #20
    b.lo 3b
    mov w0, #0
    bl pattern
    CHECK "kept while it grew", #0
    ADR x0, big
    bl _gui_touch
    bl _gui_upload
    ADR x9, sent_h
    ldr w9, [x9]
    cmp w9, #16384
    cset w0, eq
    CHECK "height grown", x9
    ; to the end, then no more
    mov w20, #0
6:  mov w0, #2048
    mov w1, #2048
    ADR x2, big
    bl _gui_blank
    cbz x0, 7f
    add w20, w20, #1
    cmp w20, #20
    b.lo 6b
7:  cmp w20, #20
    cset w0, lo
    CHECK "it ends", x20
    ; other packs, three times
    mov w21, #0
8:  ADR x9, active
    eor w10, w21, #1
    str w10, [x9]
    CKCALL _gui_reload
    CKCALL _text_reload
    mov w0, #0
    bl pattern
    CHECK "kept over a reload", x21
    ADR x9, kept
    ldrh w9, [x9, #SR_Y]
    cmp w9, #2048
    cset w0, lo
    CHECK "kept further up", x21
    CSTR x0, "The quick brown fox 0123"
    bl _text_width
    cmp w0, w19
    cset w0, eq
    CHECK "as wide", x21
    CSTR x0, "misc/enchanted_glint_item"
    bl _gui_tex
    ldr x9, [x0]
    MOV64 x10, 0x0080008000000000
    cmp x9, x10
    cset w0, eq
    CHECK "glint again", x21
    CSTR x0, "misc/vignette"
    bl _gui_tex
    ldrh w9, [x0, #SR_W]
    ldrh w10, [x0, #SR_Y]
    sub w9, w9, #1
    mov w11, #2048
    cmp w9, #512
    ccmp w10, w11, #2, lo
    cset w0, lo
    CHECK "vignette", x21
    bl _gui_upload
    ADR x9, sent_h
    ldr w9, [x9]
    cmp w9, #2048
    cset w0, eq
    CHECK "height again", x21
    add w21, w21, #1
    cmp w21, #3
    b.lo 8b
    ; as many as may be kept: each in one color, over two reloads
    mov w20, #0
81: ADR x21, many
    add x21, x21, x20, lsl #5
    mov w0, #16
    mov w1, #16
    mov x2, x21
    bl _gui_blank
    cbz x0, 82f
    mov w1, w20
    bl colored
    mov x0, x21
    CKCALL _gui_keep
    cmp w0, #1
    cset w0, eq
    CHECK "kept", x20
82: add w20, w20, #1
    cmp w20, #MANY
    b.lo 81b
    ADR x0, kept
    bl _gui_keep                    ; again: no second entry
    cmp w0, #1
    cset w0, eq
    CHECK "kept twice", #0
    ADR x0, many+32*MANY
    bl _gui_keep
    cmp w0, #0
    cset w0, eq
    CHECK "one too many is told", #0
    mov w22, #0
83: bl _gui_reload
    bl _text_reload
    mov w20, #0
84: ADR x0, many
    add x0, x0, x20, lsl #5
    ldrh w9, [x0, #SR_W]
    cmp w9, #16
    cset w0, eq
    CHECK "many have a place", x20
    ADR x0, many
    add x0, x0, x20, lsl #5
    bl _gui_at
    mov w1, w20
    bl is_colored
    CHECK "many over a reload", x20
    add w20, w20, #1
    cmp w20, #MANY
    b.lo 84b
    mov w0, #0
    bl pattern
    CHECK "and the first", x22
    add w22, w22, #1
    cmp w22, #2
    b.lo 83b
9:  CSTR x0, "guireload"
    bl _t_done
    mov w0, #0
    LEAVE
