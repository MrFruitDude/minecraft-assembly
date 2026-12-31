; Text from an input method: accents made of two keys, Chinese, Japanese and the like, into the focused text field.
; After reference/horizon crates/horizon-client/src/game/interface/ime.rs and preedit.rs. What winit does there for the window
; is done here with AppKit's NSTextInputContext and an object of our own as its client. Main thread. docs/PARITY-ime.md
;
;   _ime_draw()                         client.s, after _ui_draw and before _gui_end: asks for an input method while a text
;                                       field has the focus (_ui_text_focus), draws what is being composed under its caret
;   _ime_caret(w0 x, w1 y, w2 height)   text.s and screens.s, whenever the field with the focus draws its caret. Leaf, w0,
;                                       w1, x9, s0-s7. In the coordinates being drawn in
;   _ime_key(x0 NSEvent key down) -> w0 win.s, before it takes the key: 0 not for us, go on as always; 1 it belongs to the
;                                       composition, nobody else may see it; 2 note the key, then call _ime_flush, which
;                                       gives the characters
;   _ime_flush()
;   needs win.s: _win_char(w0 code point), a character in the row of events; and WS_WINDOW, WS_VIEW, WS_SCALE of _win_state
.include "macros.inc"
.include "contract.inc"

.set WS_SCALE, 112                  ; win.s
.set WS_WINDOW, 136
.set WS_VIEW, 144
.set GU_SCALE, 28                   ; gui.s
.set GU_W, 32
.set GU_NOW, 48
.set GU_M, 64                       ; f32 a b c d tx ty

.set IMAX, 255                      ; UTF-16 units of a composition
.set IOUT, 256                      ; characters one key can give
.set IN_CTX, 0                      ; NSTextInputContext*, made when it is first wanted
.set IN_CLIENT, 8
.set IN_ON, 16                      ; a field has the focus
.set IN_BUSY, 20                    ; inside _ime_key: characters wait in im_out
.set IN_NOUT, 24
.set IN_SWALLOWED, 28               ; key code + 1 of the last key that was the composition's
.set IN_BYTES, 32                   ; of the composition, UTF-8
.set IN_UNITS, 36                   ; the same in UTF-16
.set IN_SELAT, 40                   ; what is being converted: units
.set IN_SELLEN, 44
.set IN_FROM, 48                    ; the same as bytes: from, to. The caret is at IN_FROM
.set IN_TO, 52
.set IN_HAVE, 56                    ; a caret was told since the last _ime_draw
.set IN_X, 60                       ; i32 x, y, height in GUI pixels
.set IN_Y, 64
.set IN_H, 68
.set IN_SINCE, 72                   ; u64 ns, for the blink
.set IN_AREA, 80                    ; f32 x, y, w, h: where the list of candidates may not be, in drawable pixels
.set IN_SIZE, 96
.globl _ime_state
.zerofill __DATA,__bss,_ime_state,IN_SIZE,4
.zerofill __DATA,__bss,im_text,IMAX*3+8,3
.zerofill __DATA,__bss,im_part,IMAX*3+8,3
.zerofill __DATA,__bss,im_out,IOUT*4,3
.set NOTFOUND, 0x7fffffffffffffff

.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                         ; the first label of a section is never weak
.globl _ui_text_focus, _win_char
.weak_definition _ui_text_focus
.weak_definition _win_char
_ui_text_focus:                     ; screens.s
_win_char:
    mov w0, #0
    ret

; ---------------------------------------------------------------- the client: NSTextInputClient
.macro METHOD sel, fn, types
    .section __TEXT,__cstring,cstring_literals
Lms\@: .asciz "\sel"
Lmt\@: .asciz "\types"
    .section __DATA,__const
    .quad Lms\@, Lmt\@, \fn
.endm
.section __DATA,__const
.p2align 3
im_methods:
    METHOD "insertText:replacementRange:", Lm_insert, "v@:@{_NSRange=QQ}"
    METHOD "setMarkedText:selectedRange:replacementRange:", Lm_mark, "v@:@{_NSRange=QQ}{_NSRange=QQ}"
    METHOD "unmarkText", Lm_unmark, "v@:"
    METHOD "hasMarkedText", Lm_marked, "B@:"
    METHOD "markedRange", Lm_markrange, "{_NSRange=QQ}@:"
    METHOD "selectedRange", Lm_selrange, "{_NSRange=QQ}@:"
    METHOD "doCommandBySelector:", Lm_nothing, "v@::"
    METHOD "attributedSubstringForProposedRange:actualRange:", Lm_nil, "@@:{_NSRange=QQ}^{_NSRange=QQ}"
    METHOD "validAttributesForMarkedText", Lm_attributes, "@@:"
    METHOD "firstRectForCharacterRange:actualRange:", Lm_rect, "{CGRect={CGPoint=dd}{CGSize=dd}}@:{_NSRange=QQ}^{_NSRange=QQ}"
    METHOD "characterIndexForPoint:", Lm_index, "Q@:{CGPoint=dd}"
    .quad 0
.text
.p2align 2

; Lstring(x0 NSString or NSAttributedString) -> x0 NSString
Lstring:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    cbz x0, 1f
    CLS x2, NSAttributedString
    MSG "isKindOfClass:"
    tst w0, #0xff
    ldr x0, [sp, #16]
    b.eq 1f
    MSG "string"
1:  ldp x29, x30, [sp], #32
    ret

; Lnext(x19 NSString, x20 its length, x21 where) -> w0 code point, x21 behind it. Half a pair is U+FFFD
Lnext:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov x0, x19
    mov x2, x21
    MSG "characterAtIndex:"
    and w0, w0, #0xffff
    add x21, x21, #1
    lsr w9, w0, #10
    cmp w9, #(0xd800 >> 10)
    b.eq 2f
    cmp w9, #(0xdc00 >> 10)
    b.ne 9f
1:  mov w0, #0xfffd
    b 9f
2:  cmp x21, x20
    b.hs 1b
    str w0, [sp, #16]
    mov x0, x19
    mov x2, x21
    MSG "characterAtIndex:"
    and w1, w0, #0xffff
    lsr w9, w1, #10
    cmp w9, #(0xdc00 >> 10)
    b.ne 1b
    add x21, x21, #1
    ldr w9, [sp, #16]
    and w9, w9, #0x3ff
    and w10, w1, #0x3ff
    orr w0, w10, w9, lsl #10
    add w0, w0, #0x10, lsl #12
9:  ldp x29, x30, [sp], #32
    ret

; Lm_insert(self, sel, text, range): the text is ready. ime_commit
Lm_insert:
    ENTER
    mov x0, x2
    bl Lstring
    mov x19, x0
    bl Lforget
    cbz x19, 9f
    mov x0, x19
    MSG "length"
    mov x20, x0
    mov x21, #0
    ADR x22, _ime_state
1:  cmp x21, x20
    b.hs 8f
    bl Lnext
    cmp w0, #0x20                   ; no control characters, nor AppKit's own for arrows and function keys
    b.lo 1b
    sub w9, w0, #0x7f
    cmp w9, #0x20
    b.ls 1b
    lsr w9, w0, #8
    cmp w9, #0xf7
    b.eq 1b
    ldr w9, [x22, #IN_NOUT]
    cmp w9, #IOUT
    b.hs 1b
    ADR x10, im_out
    str w0, [x10, w9, uxtw #2]
    add w9, w9, #1
    str w9, [x22, #IN_NOUT]
    b 1b
8:  ldr w9, [x22, #IN_BUSY]
    cbnz w9, 9f
    bl _ime_flush                   ; not by a key: picked in a list, or the emoji
9:  LEAVE

; Lm_mark(self, sel, text, selected at x3 x4, replaced at x5 x6): what is being composed. PreeditEvent::from_winit
Lm_mark:
    ENTER
    mov x24, x3
    mov x25, x4
    mov x0, x2
    bl Lstring
    mov x19, x0
    bl Lforget
    cbz x19, 9f
    mov x0, x19
    MSG "length"
    cmp x0, #IMAX
    mov w9, #IMAX
    csel x20, x0, x9, ls
    cbz x20, 9f
    cmp x24, x20                    ; also "not found": the caret is at the end
    csel x24, x24, x20, ls
    sub x9, x20, x24
    cmp x25, x9
    csel x25, x25, x9, ls
    add x26, x24, x25
    ADR x22, _ime_state
    str w20, [x22, #IN_UNITS]
    stp w24, w25, [x22, #IN_SELAT]
    ADR x23, im_text
    mov x21, #0
    mov w27, #-1                    ; bytes at the caret, at the end of what is converted
    mov w28, #-1
1:  ADR x9, im_text
    sub w9, w23, w9
    cmp x21, x24
    ccmp w27, #0, #0, hs
    csel w27, w9, w27, lt
    cmp x21, x26
    ccmp w28, #0, #0, hs
    csel w28, w9, w28, lt
    cmp x21, x20
    b.hs 2f
    bl Lnext
    mov x1, x23
    bl Lutf8
    mov x23, x0
    b 1b
2:  strb wzr, [x23]
    str w9, [x22, #IN_BYTES]
    stp w27, w28, [x22, #IN_FROM]
    ADR x9, _gui
    ldr x9, [x9, #GU_NOW]
    str x9, [x22, #IN_SINCE]
9:  LEAVE

; Lutf8(w0 code point, x1 out) -> x0 behind it. Leaf, x9
Lutf8:
    cmp w0, #0x80
    b.hs 1f
    strb w0, [x1], #1
    mov x0, x1
    ret
1:  cmp w0, #0x800
    b.hs 2f
    lsr w9, w0, #6
    orr w9, w9, #0xc0
    b 4f
2:  lsr w9, w0, #16
    cbnz w9, 3f
    lsr w9, w0, #12
    orr w9, w9, #0xe0
    strb w9, [x1], #1
    b 35f
3:  lsr w9, w0, #18
    orr w9, w9, #0xf0
    strb w9, [x1], #1
    ubfx w9, w0, #12, #6
    orr w9, w9, #0x80
    strb w9, [x1], #1
35: ubfx w9, w0, #6, #6
    orr w9, w9, #0x80
4:  strb w9, [x1], #1
    and w9, w0, #0x3f
    orr w9, w9, #0x80
    strb w9, [x1], #1
    mov x0, x1
    ret

; Lforget: nothing is being composed. Leaf, x9, x10
Lm_unmark:
Lforget:
    ADR x9, _ime_state
    stp xzr, xzr, [x9, #IN_BYTES]
    str xzr, [x9, #IN_FROM]
    ADR x10, im_text
    strb wzr, [x10]
Lm_nothing:
    ret
Lm_nil:
Lm_index:
    mov x0, #0
    ret
Lm_marked:
    ADR x9, _ime_state
    ldr w0, [x9, #IN_UNITS]
    cmp w0, #0
    cset w0, ne
    ret
Lm_markrange:
    ADR x9, _ime_state
    ldr w1, [x9, #IN_UNITS]
    MOV64 x0, NOTFOUND
    cmp w1, #0
    csel x0, xzr, x0, ne
    ret
Lm_selrange:
    ADR x9, _ime_state
    ldr w10, [x9, #IN_UNITS]
    ldp w0, w1, [x9, #IN_SELAT]
    cbnz w10, 1f
    MOV64 x0, NOTFOUND
    mov x1, #0
1:  ret
Lm_attributes:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    CLS x0, NSArray
    MSG "array"
    ldp x29, x30, [sp], #16
    ret
; -> d0-d3 IN_AREA on the screen, in points, from the bottom left
Lm_rect:
    ENTER 32
    ADR x19, _ime_state
    ADR x20, _win_state
    movi d0, #0
    movi d1, #0
    movi d2, #0
    movi d3, #0
    ldr x21, [x20, #WS_VIEW]
    cbz x21, 9f
    mov x0, x21
    MSG "bounds"
    ldr d4, [x20, #WS_SCALE]
    ldp s5, s6, [x19, #IN_AREA]
    ldp s16, s17, [x19, #IN_AREA+8]
    fcvt d5, s5
    fcvt d6, s6
    fcvt d16, s16
    fcvt d17, s17
    fdiv d0, d5, d4
    fdiv d2, d16, d4
    fadd d6, d6, d17
    fdiv d6, d6, d4
    fsub d1, d3, d6
    fdiv d3, d17, d4
    mov x0, x21
    mov x2, #0
    MSG "convertRect:toView:"
    ldr x0, [x20, #WS_WINDOW]
    MSG "convertRectToScreen:"
9:  LEAVE

; Lmake(): the client and its context, once. Without a window there is none
Lmake:
    ENTER
    ADR x19, _ime_state
    ldr x9, [x19, #IN_CTX]
    cbnz x9, 9f
    ADR x9, _win_state
    ldr x9, [x9, #WS_WINDOW]
    cbz x9, 9f
    ldr x0, [x19, #IN_CLIENT]
    cbnz x0, 2f
    CLS x0, NSObject
    CSTR x1, "MCASMInput"
    mov x2, #0
    bl _objc_allocateClassPair
    cbz x0, 9f
    mov x20, x0
    ADR x21, im_methods
1:  ldp x0, x22, [x21]
    cbz x0, 3f
    bl _sel_registerName
    mov x1, x0
    mov x0, x20
    ldr x2, [x21, #16]
    mov x3, x22
    bl _class_addMethod
    add x21, x21, #24
    b 1b
3:  CSTR x0, "NSTextInputClient"
    bl _objc_getProtocol
    cbz x0, 4f
    mov x1, x0
    mov x0, x20
    bl _class_addProtocol
4:  mov x0, x20
    bl _objc_registerClassPair
    mov x0, x20
    MSG "new"
    str x0, [x19, #IN_CLIENT]
    ; A key held down types on, as always, instead of opening the list of accents
    CLS x0, NSNumber
    mov w2, #0
    MSG "numberWithBool:"
    mov x22, x0
    CLS x0, NSString
    CSTR x2, "ApplePressAndHoldEnabled"
    MSG "stringWithUTF8String:"
    mov x3, x0
    CLS x0, NSDictionary
    mov x2, x22
    MSG "dictionaryWithObject:forKey:"
    mov x22, x0
    CLS x0, NSUserDefaults
    MSG "standardUserDefaults"
    mov x2, x22
    MSG "registerDefaults:"
2:  CLS x0, NSTextInputContext
    MSG "alloc"
    ldr x2, [x19, #IN_CLIENT]
    MSG "initWithClient:"
    str x0, [x19, #IN_CTX]
9:  LEAVE

; Lsync(w0 1 = a text field has the focus): sync_ime
Lsync:
    ENTER
    ADR x19, _ime_state
    ldr w9, [x19, #IN_ON]
    cmp w9, w0
    b.eq 9f
    str w0, [x19, #IN_ON]
    mov w20, w0
    bl _objc_autoreleasePoolPush
    mov x21, x0
    str wzr, [x19, #IN_SWALLOWED]
    stp xzr, xzr, [x19, #IN_AREA]
    cbz w20, 1f
    bl Lmake
    ldr x0, [x19, #IN_CTX]
    MSG "activate"
    b 2f
1:  bl Lforget
    ldr x0, [x19, #IN_CTX]
    MSG "discardMarkedText"
    ldr x0, [x19, #IN_CTX]
    MSG "deactivate"
    bl Lforget
2:  mov x0, x21
    bl _objc_autoreleasePoolPop
9:  LEAVE

FN _ime_key
    ENTER
    mov x20, x0
    ADR x19, _ime_state
    ldr w9, [x19, #IN_ON]
    ldr x21, [x19, #IN_CTX]
    cbz w9, 70f
    cbz x21, 70f
    MSG "keyCode"
    and w22, w0, #0xffff
    add w22, w22, #1
    ldr w23, [x19, #IN_BYTES]
    cbnz w23, 1f
    ldr w9, [x19, #IN_SWALLOWED]    ; still down after it ended the composition: Enter would send the text
    cmp w9, w22
    b.ne 11f
    mov x0, x20
    MSG "isARepeat"
    tst w0, #0xff
    b.ne 8f
11: str wzr, [x19, #IN_SWALLOWED]
    mov x0, x20                     ; shortcuts are the field's
    MSG "modifierFlags"
    MOV32 w9, (1<<18 | 1<<20)       ; Control, Command
    tst w0, w9
    b.ne 70f
1:  CLS x0, NSTextInputContext      ; the window became the key window again
    MSG "currentInputContext"
    cmp x0, x21
    b.eq 2f
    mov x0, x21
    MSG "activate"
2:  mov w9, #1
    str w9, [x19, #IN_BUSY]
    str wzr, [x19, #IN_NOUT]
    mov x0, x21
    mov x2, x20
    MSG "handleEvent:"
    and w24, w0, #0xff
    str wzr, [x19, #IN_BUSY]
    ldr w9, [x19, #IN_BYTES]
    orr w9, w9, w23
    cbnz w9, 3f
    cbz w24, 70f                    ; not taken
    mov w0, #2
    b 9f
3:  str w22, [x19, #IN_SWALLOWED]
    bl _ime_flush
8:  mov w0, #1
    b 9f
70: mov w0, #0
9:  LEAVE

FN _ime_flush
    ENTER
    ADR x19, _ime_state
    ADR x20, im_out
    ldr w21, [x19, #IN_NOUT]
    str wzr, [x19, #IN_NOUT]
1:  cbz w21, 9f
    sub w21, w21, #1
    ldr w0, [x20], #4
    bl _win_char
    b 1b
9:  LEAVE

FN _ime_caret
    ADR x9, _gui                    ; where that is on the screen: books and signs draw moved
    ldr s4, [x9, #GU_M]
    ldp s5, s6, [x9, #GU_M+12]      ; d, tx
    ldr s7, [x9, #GU_M+20]
    scvtf s0, w0
    scvtf s1, w1
    fmadd s0, s0, s4, s6
    fmadd s1, s1, s5, s7
    fcvtas w0, s0
    fcvtas w1, s1
    ADR x9, _ime_state
    stp w0, w1, [x9, #IN_X]
    str w2, [x9, #IN_H]
    mov w0, #1
    str w0, [x9, #IN_HAVE]
    ret

; Lpart(w0 from, w1 to) -> w0 width of that part of the composition
Lpart:
    ENTER
    sub w19, w1, w0
    ADR x1, im_text
    add x1, x1, w0, uxtw
    ADR x0, im_part
    mov w2, w19
    bl _memcpy
    ADR x0, im_part
    strb wzr, [x0, w19, uxtw]
    bl _text_width
    LEAVE

; preedit.rs draw_overlay
FN _ime_draw
    ENTER
    bl _ui_text_focus
    cmp w0, #0
    cset w0, ne
    mov w20, w0
    bl Lsync
    ADR x19, _ime_state
    ldr w9, [x19, #IN_HAVE]
    str wzr, [x19, #IN_HAVE]
    cbz w20, 9f
    cbz w9, 9f
    ldp w21, w22, [x19, #IN_X]      ; x, y, height
    ldr w23, [x19, #IN_H]
    ldr w9, [x19, #IN_BYTES]
    cbnz w9, 1f
    mov w0, w21                     ; the candidates come at the caret
    mov w1, w22
    add w2, w21, #1
    add w3, w22, w23
    bl Larea
    b 9f
1:  ADR x0, im_text
    bl _text_width
    mov w24, w0
    ADR x25, _gui
    ldp w9, w10, [x25, #GU_W]
    sub w11, w9, w24                ; left, but not beyond the right edge
    add w12, w21, w24
    cmp w12, w9
    csel w26, w11, w21, gt
    add w27, w22, w23               ; 4 below the field's line, or above it
    add w27, w27, #13
    sub w11, w22, #13
    cmp w27, w10
    csel w27, w11, w27, gt
    sub w27, w27, #9                ; top
    mov w0, w26
    mov w1, w27
    add w2, w26, w24
    add w3, w27, #9
    bl Larea
    CSTR x0, "gui/sprites/widget/preedit"
    bl _gui_tex
    sub w1, w26, #5
    sub w2, w27, #5
    add w3, w24, #10
    mov w4, #19
    mov w5, #-1
    bl _gui_sprite
    ADR x0, im_text
    mov w1, w26
    mov w2, w27
    mov w3, #0xff000000
    mov w4, #0
    bl _text_draw
    ldp w0, w1, [x19, #IN_FROM]     ; what is converted is underlined, or all of it
    cmp w0, w1
    ldr w9, [x19, #IN_BYTES]
    csel w28, wzr, w0, eq
    csel w22, w9, w1, eq
    mov w0, #0
    mov w1, w28
    bl Lpart
    add w23, w26, w0
    mov w0, w28
    mov w1, w22
    bl Lpart
    add w2, w0, #1                  ; an underline begins a pixel before its first letter
    sub w0, w23, #1
    add w1, w27, #8
    mov w3, #1
    mov w4, #0xff000000
    bl _gui_fill
    ldr x9, [x25, #GU_NOW]          ; its caret: 300 ms there and 300 ms not
    ldr x10, [x19, #IN_SINCE]
    subs x9, x9, x10
    csel x9, x9, xzr, hs
    MOV32 w10, 300000000
    udiv x9, x9, x10
    tbnz w9, #0, 9f
    mov w0, #0
    ldr w1, [x19, #IN_FROM]
    bl Lpart
    add w0, w0, w26
    sub w1, w27, #1
    mov w2, #1
    mov w3, #11
    mov w4, #0xff000000
    bl _gui_fill
9:  LEAVE

; Larea(w0 x0, w1 y0, w2 x1, w3 y1 GUI pixels): flush_ime
Larea:
    ENTER
    ADR x19, _ime_state
    sub w2, w2, w0
    sub w3, w3, w1
    scvtf s0, w0
    scvtf s1, w1
    scvtf s2, w2
    scvtf s3, w3
    ADR x9, _gui
    ldr s4, [x9, #GU_SCALE]
.irp i, 0, 1, 2, 3
    fmul s\i, s\i, s4
    frinta s\i, s\i
.endr
    fmov s4, #1.0
    fmaxnm s2, s2, s4
    fmaxnm s3, s3, s4
    ldp s4, s5, [x19, #IN_AREA]
    ldp s6, s7, [x19, #IN_AREA+8]
    fcmp s0, s4
    fccmp s1, s5, #0, eq
    fccmp s2, s6, #0, eq
    fccmp s3, s7, #0, eq
    b.eq 9f
    stp s0, s1, [x19, #IN_AREA]
    stp s2, s3, [x19, #IN_AREA+8]
    ldr x0, [x19, #IN_CTX]
    MSG "invalidateCharacterCoordinates"
9:  LEAVE
