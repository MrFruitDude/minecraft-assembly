; ime.s and the key events of win.s: compositions, what they swallow, what they give, and where they are drawn.
; Build: sh build/t_entmodel/ime/t.sh   (win.s with its hook). No window is shown: one is made and never ordered in.
; Numbers: the tests of reference/horizon crates/horizon-client-render/src/preedit.rs and its draw_overlay by hand,
; with letters 6 wide. The input method is a made-up one that does what fk_act says; at the end AppKit's own gets a key.
.include "test.inc"
.set WS_QUIET, 100
.set WS_SCALE, 112
.set WS_APP, 128
.set WS_WINDOW, 136
.set WS_VIEW, 144
.set IN_CTX, 0
.set IN_CLIENT, 8
.set IN_ON, 16
.set IN_BYTES, 32
.set IN_FROM, 48
.set IN_AREA, 80
.set GU_SCALE, 28
.set GU_W, 32
.set GU_NOW, 48
.set GU_M, 64
.globl _gui
.zerofill __DATA,__bss,_gui,1024,4
.zerofill __DATA,__bss,snap,IS_SIZE,4
.zerofill __DATA,__bss,ev,IE_SIZE,4
.zerofill __DATA,__bss,app,8,3
.zerofill __DATA,__bss,focus,4,2
.zerofill __DATA,__bss,mywin,16,3
.zerofill __DATA,__bss,fk_act,4,2           ; 0 not taken, 1 a command, 2 insertText, 3 setMarkedText
.zerofill __DATA,__bss,fk_text,8,3
.zerofill __DATA,__bss,fk_sel,16,3
.zerofill __DATA,__bss,fk_calls,16,2        ; activate, deactivate, discard, invalidate
.zerofill __DATA,__bss,fk_ctx,8,3
.zerofill __DATA,__bss,real_ctx,8,3
.zerofill __DATA,__bss,dr_sprite,16,2       ; x y w h
.zerofill __DATA,__bss,dr_text,8,2
.zerofill __DATA,__bss,dr_line,16,2         ; the first fill: the underline
.zerofill __DATA,__bss,dr_caret,16,2
.zerofill __DATA,__bss,dr_n,4,2
.zerofill __DATA,__bss,wantbuf,64,3
.text
; ---- what ime.s needs of the interface
FN _ui_text_focus
    ADR x0, focus
    ldr w0, [x0]
    ret
FN _text_width                      ; 6 for every character
    mov w9, #0
1:  ldrb w10, [x0], #1
    cbz w10, 2f
    and w10, w10, #0xc0
    cmp w10, #0x80
    cinc w9, w9, ne
    b 1b
2:  mov w10, #6
    mul w0, w9, w10
    ret
FN _gui_tex
    mov w0, #1
    ret
FN _gui_sprite
    ADR x9, dr_sprite
    stp w1, w2, [x9]
    stp w3, w4, [x9, #8]
    ret
FN _text_draw
    ADR x9, dr_text
    stp w1, w2, [x9]
    ret
FN _gui_fill
    ADR x9, dr_n
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    ADR x9, dr_line
    ADR x11, dr_caret
    cmp w10, #0
    csel x9, x9, x11, eq
    stp w0, w1, [x9]
    stp w2, w3, [x9, #8]
    ret
; ---- the made-up input method
fk_handle:
    ENTER
    ADR x9, fk_act
    ldr w20, [x9]
    cbz w20, 8f
    cmp w20, #1
    b.eq 7f
    ADR x9, _ime_state
    ldr x21, [x9, #IN_CLIENT]
    ADR x9, fk_text
    ldr x2, [x9]
    bl string
    mov x2, x0
    mov x0, x21
    cmp w20, #2
    b.ne 1f
    MOV64 x3, 0x7fffffffffffffff
    mov x4, #0
    MSG "insertText:replacementRange:"
    b 7f
1:  ADR x9, fk_sel
    ldp x3, x4, [x9]
    MOV64 x5, 0x7fffffffffffffff
    mov x6, #0
    MSG "setMarkedText:selectedRange:replacementRange:"
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
.irp n, 0, 1, 2, 3
fk_count\n:
    ADR x9, fk_calls
    ldr w10, [x9, #4*\n]
    add w10, w10, #1
    str w10, [x9, #4*\n]
    ret
.endr
string:                             ; x2 UTF-8 -> NSString
    stp x29, x30, [sp, #-16]!
    CLS x0, NSString
    MSG "stringWithUTF8String:"
    ldp x29, x30, [sp], #16
    ret
.macro FKM sel, fn, types
    mov x0, x20
    CSTR x1, "\sel"
    ADR x2, \fn
    CSTR x3, "\types"
    bl addm
.endm
addm:
    ENTER
    mov x20, x0
    mov x21, x2
    mov x22, x3
    mov x0, x1
    bl _sel_registerName
    mov x1, x0
    mov x0, x20
    mov x2, x21
    mov x3, x22
    bl _class_addMethod
    LEAVE
fk_make:
    ENTER
    CLS x0, NSObject
    CSTR x1, "FakeContext"
    mov x2, #0
    bl _objc_allocateClassPair
    mov x20, x0
    FKM "handleEvent:", fk_handle, "B@:@"
    FKM "activate", fk_count0, "v@:"
    FKM "deactivate", fk_count1, "v@:"
    FKM "discardMarkedText", fk_count2, "v@:"
    FKM "invalidateCharacterCoordinates", fk_count3, "v@:"
    mov x0, x20
    bl _objc_registerClassPair
    mov x0, x20
    MSG "new"
    ADR x9, fk_ctx
    str x0, [x9]
    LEAVE
; ---- events
.macro DOES act, text="", at=0x7fffffffffffffff, len=0
    ADR x9, fk_act
    mov w10, #\act
    str w10, [x9]
    CSTR x10, "\text"
    ADR x9, fk_text
    str x10, [x9]
    MOV64 x10, \at
    MOV64 x11, \len
    ADR x9, fk_sel
    stp x10, x11, [x9]
.endm
.macro POST type, flags, text, code, repeat=0
    mov w0, #\type
    MOV32 w1, \flags
    mov w2, #\code
    mov w3, #\repeat
    CSTR x4, "\text"
    bl post_key
.endm
.macro WANT name, type, code
    CSTR x0, "\name"
    mov w1, #\type
    MOV32 w2, \code
    bl want
.endm
.macro NONE name
    ADR x0, ev
    bl _win_event
    cmp w0, #0
    cset x0, eq
    CHECK "\name", x19
.endm
post_key:
    ENTER 32
    mov w19, w0
    mov w20, w1
    strb w3, [sp]
    strh w2, [sp, #2]
    mov x2, x4
    bl string
    mov x21, x0
    CLS x0, NSEvent
    mov x2, x19
    mov x3, x20
    mov x4, #0
    mov x5, #0
    mov x6, x21
    mov x7, x21
    movi d0, #0
    movi d1, #0
    movi d2, #0
    MSG "keyEventWithType:location:modifierFlags:timestamp:windowNumber:context:characters:charactersIgnoringModifiers:isARepeat:keyCode:"
    mov x2, x0
    mov x3, #0
    ADR x9, app
    ldr x0, [x9]
    MSG "postEvent:atStart:"
    ADR x0, snap
    CKCALL _win_poll
    LEAVE
want:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    ADR x0, ev
    CKCALL _win_event
    ADR x9, ev
    ldp w10, w11, [x9]
    cmp w0, #1
    ccmp w10, w20, #0, eq
    ccmp w11, w21, #0, eq
    cset x0, eq
    mov x1, x19
    mov x2, x11
    bl _t_check
    LEAVE
; same4(x0 i32[4], w1..w4) -> w0. Leaf
same4:
    ldp w9, w10, [x0]
    ldp w11, w12, [x0, #8]
    cmp w9, w1
    ccmp w10, w2, #0, eq
    ccmp w11, w3, #0, eq
    ccmp w12, w4, #0, eq
    cset w0, eq
    ret
.macro BOX name, at, x, y, w, h
    ADR x0, \at
    MOV32 w1, \x
    MOV32 w2, \y
    MOV32 w3, \w
    MOV32 w4, \h
    bl same4
    CHECK "\name", x9
.endm
.macro AREA name, x, y, w, h
    ADR x9, _ime_state
    ldp s0, s1, [x9, #IN_AREA]
    ldp s2, s3, [x9, #IN_AREA+8]
    ADR x0, wantbuf
    fcvtzs w9, s0
    fcvtzs w10, s1
    stp w9, w10, [x0]
    fcvtzs w9, s2
    fcvtzs w10, s3
    stp w9, w10, [x0, #8]
    BOX "\name", wantbuf, \x, \y, \w, \h
.endm
; mark(x0 text, x1 at, x2 length): straight to the client
mark:
    ENTER
    mov x20, x1
    mov x21, x2
    mov x2, x0
    bl string
    bl mark_ns
    LEAVE
mark_ns:                            ; x0 NSString or the like, x20, x21
    stp x29, x30, [sp, #-16]!
    mov x2, x0
    ADR x9, _ime_state
    ldr x0, [x9, #IN_CLIENT]
    mov x3, x20
    mov x4, x21
    MOV64 x5, 0x7fffffffffffffff
    mov x6, #0
    MSG "setMarkedText:selectedRange:replacementRange:"
    ldp x29, x30, [sp], #16
    ret
; the bytes of the composition, from and to of what is converted
.macro MARKED name, text, at, len, bytes, from, to
    CSTR x0, "\text"
    MOV64 x1, \at
    MOV64 x2, \len
    bl mark
    STATE "\name", \bytes, \from, \to
.endm
.macro STATE name, bytes, from, to
    ADR x9, _ime_state
    ldr w10, [x9, #IN_BYTES]
    ldp w11, w12, [x9, #IN_FROM]
    sub w13, w11, #\from
    sub w14, w12, #\to
    orr w13, w13, w14
    cmp w10, #\bytes
    ccmp w13, #0, #0, eq
    cset x0, eq
    orr x9, x11, x12, lsl #32
    CHECK "\name", x9
.endm
.macro CALLS name, a, d, m
    BOX4 "\name", fk_calls, \a, \d, \m
.endm
.macro BOX4 name, at, a, b, c
    ADR x9, \at
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    cmp w10, #\a
    ccmp w11, #\b, #0, eq
    ccmp w12, #\c, #0, eq
    cset x0, eq
    CHECK "\name", x10
.endm
; draw(w0 x, w1 y, w2 height)
draw:
    ENTER
    ADR x9, dr_n
    str wzr, [x9]
    ADR x9, dr_sprite
    stp xzr, xzr, [x9]
    CKCALL _ime_caret
    CKCALL _ime_draw
    LEAVE
.macro DRAW x, y
    mov w0, #\x
    mov w1, #\y
    mov w2, #10
    bl draw
.endm
.macro FILLS name, n
    ADR x9, dr_n
    ldr w9, [x9]
    cmp w9, #\n
    cset x0, eq
    CHECK "\name", x9
.endm

; cg_e(w0 modifier flags) -> w0 what _ime_key says to the key E. Only an event that comes from the system's side goes
; through the keyboard's layout; it is made here and posted nowhere
cg_e:
    ENTER
    mov w20, w0
    mov x0, #0
    mov w1, #14
    mov w2, #1
    bl _CGEventCreateKeyboardEvent
    mov x21, x0
    mov w1, w20
    bl _CGEventSetFlags
    CLS x0, NSEvent
    mov x2, x21
    MSG "eventWithCGEvent:"
    CKCALL _ime_key
    mov w20, w0
    cmp w0, #2
    b.ne 1f
    bl _ime_flush
1:  mov w0, w20
    LEAVE
FN _main
    ENTER 32
    mov w0, #20
    bl _alarm
    bl _objc_autoreleasePoolPush
    CLS x0, NSApplication
    MSG "sharedApplication"
    ADR x9, app
    str x0, [x9]
    mov x2, #2                      ; prohibited: no Dock icon, never active
    MSG "setActivationPolicy:"
    ADR x19, _win_state
    ADR x9, app
    ldr x9, [x9]
    str x9, [x19, #WS_APP]
    mov w9, #1
    str w9, [x19, #WS_QUIET]
    ADR x20, _gui
    fmov s0, #1.0
    str s0, [x20, #GU_M]
    str s0, [x20, #GU_M+12]
    fmov s0, #2.0
    str s0, [x20, #GU_SCALE]
    mov w9, #427
    mov w10, #240
    stp w9, w10, [x20, #GU_W]
    bl fk_make
    ADR x0, snap                    ; the first look at the queue is AppKit's own
    CKCALL _win_poll

    ; no field has the focus: keys are keys
    CKCALL _ime_draw
    DOES 2, "never"
    POST 10, 0, "w", 13
    WANT "without a field a key", IE_KEY, 13
    WANT "and its own character", IE_CHAR, 'w'
    NONE "no more without a field"
    ; a field, but no window: nothing is made, all as before
    ADR x9, focus
    mov w10, #1
    str w10, [x9]
    CKCALL _ime_draw
    ADR x9, _ime_state
    ldr x9, [x9, #IN_CTX]
    cmp x9, #0
    cset x0, eq
    CHECK "no window, no input method", x9
    POST 10, 0, "w", 13
    WANT "without a window a key", IE_KEY, 13
    WANT "and its character", IE_CHAR, 'w'
    ADR x9, focus
    str wzr, [x9]
    CKCALL _ime_draw

    ; a window that is never shown: 400 by 300 points at 100, 200
    CLS x0, NSWindow
    MSG "alloc"
    mov x9, #100
    scvtf d0, x9
    mov x9, #200
    scvtf d1, x9
    mov x9, #400
    scvtf d2, x9
    mov x9, #300
    scvtf d3, x9
    mov x2, #0
    mov x3, #2
    mov x4, #1
    MSG "initWithContentRect:styleMask:backing:defer:"
    mov x21, x0
    MSG "contentView"
    mov x22, x0
    ADR x9, focus
    mov w10, #1
    str w10, [x9]
    ADR x9, mywin
    stp x21, x22, [x9]
    stp x21, x22, [x19, #WS_WINDOW]
    fmov d0, #2.0
    str d0, [x19, #WS_SCALE]
    CKCALL _ime_draw
    stp xzr, xzr, [x19, #WS_WINDOW]         ; _win_poll is to leave it alone
    ADR x23, _ime_state
    ldr x24, [x23, #IN_CTX]
    ADR x9, real_ctx
    str x24, [x9]
    cmp x24, #0
    cset x0, ne
    CHECK "a window has one", x24
    CSTR x0, "NSTextInputClient"
    bl _objc_getProtocol
    mov x2, x0
    ldr x0, [x23, #IN_CLIENT]
    MSG "conformsToProtocol:"
    and x0, x0, #1
    CHECK "its client is an NSTextInputClient", x24
    mov x0, x24
    MSG "client"
    ldr x9, [x23, #IN_CLIENT]
    cmp x0, x9
    cset x0, eq
    CHECK "and the context has it", x9
    ADR x9, fk_ctx                          ; from here the made-up one
    ldr x9, [x9]
    str x9, [x23, #IN_CTX]

    ; keys the input method leaves alone, takes as a command, or answers with text
    DOES 0
    POST 10, 0, "a", 0
    WANT "not taken: the key", IE_KEY, 0
    WANT "not taken: its character", IE_CHAR, 'a'
    NONE "not taken: no more"
    DOES 1
    POST 10, 0, "\177", 51
    WANT "a command is the field's key", IE_KEY, 51
    NONE "and no character"
    DOES 2, "x"
    POST 10, 0, "a", 0
    WANT "plain text: the key first", IE_KEY, 0
    WANT "then what the method made of it", IE_CHAR, 'x'
    NONE "and nothing twice"
    POST 10, 0, "a", 0, 1
    WANT "a held key repeats", IE_REPEAT, 0
    WANT "with its character", IE_CHAR, 'x'
    NONE "a repeat gives no more"
    POST 10, 1<<18, "a", 0
    WANT "Control is a shortcut", IE_KEY, 0
    NONE "and types nothing"

    ; an accent of two keys
    DOES 3, "\302\264", 1, 0
    POST 10, 0, "", 24
    NONE "the accent alone: no key, no character"
    ldr x0, [x23, #IN_CLIENT]
    MSG "hasMarkedText"
    and x0, x0, #1
    CHECK "it is being composed", x0
    ldr x0, [x23, #IN_CLIENT]
    MSG "markedRange"
    cmp x0, #0
    ccmp x1, #1, #0, eq
    cset x0, eq
    CHECK "one unit long", x1
    POST 11, 0, "", 24
    WANT "its key comes up", IE_UP, 24
    DOES 2, "\303\251"
    POST 10, 0, "e", 14
    WANT "the letter: only the finished character", IE_CHAR, 0xe9
    NONE "no key of it"
    ldr x0, [x23, #IN_CLIENT]
    MSG "hasMarkedText"
    and x0, x0, #1
    eor x0, x0, #1
    CHECK "nothing is composed any more", x0
    POST 10, 0, "e", 14, 1
    NONE "held on it does nothing"
    DOES 2, "e"
    POST 10, 0, "e", 14
    WANT "pressed again it is a key", IE_KEY, 14
    WANT "and a letter", IE_CHAR, 'e'

    ; Japanese: Return takes the composition and does not send the chat
    DOES 3, "\346\227\245\346\234\254", 0, 2
    POST 10, 0, "n", 45
    NONE "a composition of two"
    STATE "both are converted", 6, 0, 6
    POST 10, 1<<18, "h", 4
    NONE "a shortcut while composing is the method's"
    DOES 2, "\346\227\245\346\234\254"
    POST 10, 0, "\015", 36
    WANT "Return: the first character", IE_CHAR, 0x65e5
    WANT "the second", IE_CHAR, 0x672c
    NONE "Return itself is not seen"
    DOES 1
    POST 10, 0, "\015", 36, 1
    NONE "nor while it is held"
    POST 10, 0, "\015", 36
    WANT "the next Return is", IE_KEY, 36
    NONE "a Return has no character"
    ; Escape drops it
    DOES 3, "ab", 2, 0
    POST 10, 0, "b", 11
    DOES 3, ""
    POST 10, 0, "\033", 53
    NONE "Escape ends a composition and no more"
    STATE "nothing is left of it", 0, 0, 0
    DOES 1
    POST 10, 0, "\033", 53
    WANT "the next Escape is the screen's", IE_KEY, 53
    ; text without a key: picked with the mouse
    ldr x20, [x23, #IN_CLIENT]
    CSTR x2, "\360\237\230\200"
    bl string
    mov x2, x0
    mov x0, x20
    MOV64 x3, 0x7fffffffffffffff
    mov x4, #0
    MSG "insertText:replacementRange:"
    WANT "a picture from the list", IE_CHAR, 0x1f600
    NONE "once"
    DOES 2, "a\nb\177c\357\234\200d"
    POST 10, 0, "v", 9
    WANT "control characters:", IE_KEY, 9
    WANT "a", IE_CHAR, 'a'
    WANT "b", IE_CHAR, 'b'
    WANT "c", IE_CHAR, 'c'
    WANT "d", IE_CHAR, 'd'
    NONE "are left out"

    ; the parts of a composition: preedit.rs
    MARKED "a part in the middle", "abcdef", 2, 2, 6, 2, 4
    MARKED "the first part", "abcdef", 0, 3, 6, 0, 3
    MARKED "a part too long", "abcdef", 3, 99, 6, 3, 6
    MARKED "no caret: at the end", "abc", 0x7fffffffffffffff, 0, 3, 3, 3
    MARKED "a caret too far", "ab", 9, 0, 2, 2, 2
    MARKED "behind a pair of surrogates", "a\360\237\230\200b", 3, 0, 6, 5, 5
    MARKED "three bytes each", "\343\201\202\343\201\204\343\201\206", 1, 1, 9, 3, 6
    ldr x0, [x23, #IN_CLIENT]
    MSG "selectedRange"
    cmp x0, #1
    ccmp x1, #1, #0, eq
    cset x0, eq
    CHECK "what is converted, in units", x1
    CSTR x2, "xyz"                          ; as text with attributes, which is how it comes
    bl string
    mov x24, x0
    CLS x0, NSAttributedString
    MSG "alloc"
    mov x2, x24
    MSG "initWithString:"
    mov x20, #1
    mov x21, #1
    bl mark_ns
    STATE "text with attributes", 3, 1, 2
    CLS x0, NSMutableString                 ; 300 letters: 255 are kept
    MSG "string"
    mov x24, x0
    mov w25, #60
1:  CSTR x2, "abcde"
    bl string
    mov x2, x0
    mov x0, x24
    MSG "appendString:"
    subs w25, w25, #1
    b.ne 1b
    mov x0, x24
    mov x20, #300
    mov x21, #0
    bl mark_ns
    STATE "a very long one is cut", 255, 255, 255
    mov w9, #0xd83d                         ; half a pair
    strh w9, [sp]
    CLS x0, NSString
    mov x2, sp
    mov x3, #1
    MSG "stringWithCharacters:length:"
    mov x20, #1
    mov x21, #0
    bl mark_ns
    STATE "half a pair is the sign for it", 3, 3, 3

    ; drawn below the caret
    CSTR x0, "abcdef"
    mov x1, #2
    mov x2, #2
    bl mark
    DRAW 100, 50
    BOX "its box", dr_sprite, 95, 59, 46, 19
    BOX "what is converted is underlined", dr_line, 111, 72, 13, 1
    BOX "its caret", dr_caret, 112, 63, 1, 11
    AREA "the list of candidates keeps off it", 200, 128, 72, 18
    ADR x20, _gui
    ldr x9, [x20, #GU_NOW]
    MOV32 w10, 300000000
    add x9, x9, x10
    str x9, [x20, #GU_NOW]
    DRAW 100, 50
    FILLS "the caret blinks", 1
    ; the place of it on the screen, for AppKit: points from the bottom left
    ADR x19, _win_state
    ADR x9, mywin
    ldp x9, x10, [x9]
    stp x9, x10, [x19, #WS_WINDOW]
    fmov d0, #2.0                   ; the looks at the queue have cleared it, without a window
    str d0, [x19, #WS_SCALE]
    ldr x0, [x23, #IN_CLIENT]
    mov x2, #0
    mov x3, #0
    mov x4, #0
    MSG "firstRectForCharacterRange:actualRange:"
    stp xzr, xzr, [x19, #WS_WINDOW]
    ADR x0, wantbuf
    fcvtzs w9, d0
    fcvtzs w10, d1
    stp w9, w10, [x0]
    fcvtzs w9, d2
    fcvtzs w10, d3
    stp w9, w10, [x0, #8]
    BOX "where AppKit puts the list", wantbuf, 200, 427, 36, 9
    ; without one the caret itself counts
    CSTR x0, ""
    mov x1, #0
    mov x2, #0
    bl mark
    DRAW 100, 50
    AREA "no composition: the caret", 200, 100, 2, 20
    FILLS "and nothing is drawn", 0
    ; at the edges, and in a book that draws moved
    CSTR x0, "abcdef"
    mov x1, #0
    mov x2, #0
    bl mark
    DRAW 410, 225
    BOX "at the right edge and the bottom", dr_sprite, 386, 198, 46, 19
    BOX "all of it is underlined", dr_line, 390, 211, 37, 1
    mov w9, #30
    scvtf s0, w9
    mov w9, #20
    scvtf s1, w9
    stp s0, s1, [x20, #GU_M+16]
    DRAW 100, 50
    BOX "moved with the book", dr_sprite, 125, 79, 46, 19
    stp wzr, wzr, [x20, #GU_M+16]

    ; the field loses the focus: the composition is gone, keys are keys
    ADR x9, fk_calls
    stp xzr, xzr, [x9]
    ADR x9, focus
    str wzr, [x9]
    CKCALL _ime_draw
    STATE "without the focus nothing is composed", 0, 0, 0
    CALLS "the method is told", 0, 1, 1
    DOES 2, "never"
    POST 10, 0, "w", 13
    WANT "a key again", IE_KEY, 13
    WANT "with its own character", IE_CHAR, 'w'
    CKCALL _ime_draw
    CALLS "told once", 0, 1, 1
    ADR x9, focus
    mov w10, #1
    str w10, [x9]
    CKCALL _ime_draw
    CALLS "and asked for again", 1, 1, 1

    ; AppKit's own, whatever the keyboard: a plain key is one key and at least no loss
    ADR x9, real_ctx
    ldr x9, [x9]
    str x9, [x23, #IN_CTX]
    POST 10, 0, "a", 0
    WANT "AppKit's: the key", IE_KEY, 0
    ADR x0, ev
    CKCALL _win_event
    ADR x9, ev
    ldp w10, w11, [x9]
    lsr w12, w11, #5                        ; not a control character
    cmp w0, #1
    ccmp w10, #IE_CHAR, #0, eq
    ccmp w12, #0, #4, eq
    cset x0, ne
    CHECK "AppKit's: one character", x11
    NONE "AppKit's: not two"
    POST 10, 0, "\015", 36
    WANT "AppKit's: Return is a key", IE_KEY, 36
    NONE "AppKit's: without a character"
    ; its accents: Option and E, then E, where the keyboard of this machine has one there (Apple's Latin ones do)
    MOV32 w0, 1<<19
    bl cg_e
    cmp w0, #1
    b.eq 2f
    CSTR x0, "SKIP: Option and E is no accent on this keyboard"
    bl _puts
    b 3f
2:  NONE "AppKit's: an accent alone gives nothing"
    mov w0, #0
    bl cg_e
    ADR x0, ev
    CKCALL _win_event
    ADR x9, ev
    ldp w10, w11, [x9]
    lsr w12, w11, #7
    cmp w0, #1
    ccmp w10, #IE_CHAR, #0, eq
    ccmp w12, #0, #4, eq
    cset x0, ne
    CHECK "AppKit's: the letter with its accent", x11
    NONE "AppKit's: and nothing else"
3:  CSTR x0, "ime"
    bl _t_done
    LEAVE
