; Gate: the screen before the game starts, while a Microsoft sign-in checks that the player owns
; Minecraft: Java Edition. One panel on a torchlit mine wall, as one list of quads (vertex rules: hud.s).
;
; Input
;   mouse   a press (IS_BPRESSED bit 0) on a button gives its action.
;   Return  the focused button. Focus starts on the main button, so that is the main action until
;           Tab or an arrow key moves it. Enter and Space do the same.
;   Escape  cancel, or quit where nothing can be cancelled. Cmd+C copies while a code is shown.
; While the sign-in is working no button has the focus at first: a second Return must not cancel it.
;
; FP_HUD points into one static buffer that the next _gate_build overwrites. Only FP_HUD and
; FP_HUDQUADS are written. Focus and the "Copied" label are kept between calls. Main thread only.
;
; The look is the picker's: dark slate, wells, torchlight yellow for what matters. The code sits in
; inventory slots, one character each. Sizes are in GUI pixels (S drawable pixels) unless they say px.
.include "macros.inc"
.include "contract.inc"

.set MAX_QUADS, 4096
.zerofill __DATA,__bss,gate_verts,MAX_QUADS*4*HV_SIZE,4

.data
.p2align 2
.globl _gate_max_quads
_gate_max_quads: .long MAX_QUADS    ; quads used at most. Tests lower it, larger values are clamped.

; Actions
.set ACT_SIGN_IN, 1
.set ACT_OPEN, 2
.set ACT_COPY, 3
.set ACT_CANCEL, 4
.set ACT_QUIT, 5
.set ACT_SIGN_OUT, 6

; Colors, written 0xAABBGGRR
.set C_WHITE,   0xffffffff
.set C_QUIET,   0xffc8c0b9          ; second-rank text
.set C_OUTLINE, 0xe6100d0c          ; panel edge
.set C_PANEL,   0xf43a332f
.set C_WELL,    0xff1c1816
.set C_LIP,     0x38ffffff
.set C_TORCH,   0xff57c4ff          ; #FFC457
.set C_TORCHHI, 0xffc2ecff          ; #FFECC2
.set C_EDGE,    0xff100d0c          ; button edge. Nothing else uses it, the test looks for it.
.set C_INK,     0xff081b2a          ; text on the main button
; Button bodies: normal, hover, pressed, then the light top line and the dark bottom
.section __TEXT,__const
.p2align 2
look_main:  .long 0xff57c4ff, 0xff8cdaff, 0xff359ddb, 0xffc2ecff, 0xff2b84bd
look_other: .long 0xff685e56, 0xff83776d, 0xff483f39, 0xff978a80, 0xff483f39

; Wall color by distance from the nearest torch, counted in blocks along the axes like block light
.set GLOWS, 8
glow: .long 0xff5c90b8, 0xff4c789a, 0xff40607a, 0xff364b5c, 0xff303c46, 0xff2b3137, 0xff27292c, 0xff232324
.text

; Layout
.set PANEL_W, 308
.set PAD, 10
.set INNER, PANEL_W-2*PAD           ; 288
.set LINE_H, 11
.set TITLE_H, 24                    ; title in double size and the gap below it
.set BTN_H, 20
.set BTN_W, 72                      ; every button but the main one, which takes the rest of the row
.set BTN_GAP, 6
.set LABEL_W, 56                    ; column of "Address" and "Time left"
.set MIN_H, 96
.set TILE, 32                       ; wall blocks, at two GUI pixels per texel
.set TORCH_R, 5                     ; columns of the two torches, counted from the middle: just beside the panel
.set TORCH_L, -6
.set TORCH_Y, -1
.set MAX_TILES, 1400
.set STEPS, 7                       ; phases 1..7
.set MAX_BTN, 3
.set TEXT_PLAIN, 0x100              ; flag for `text`: no shadow

; Button lists: count, focus at the start, then label and action of each. The main button is first.
.section __DATA,__const
.p2align 3
.macro LIST name, count, focus
\name:  .long \count, \focus
.endm
.macro BTN label, action
    .quad \label, \action
.endm
    LIST list_working, 1, -1
    BTN l_cancel, ACT_CANCEL
    LIST list_out, 2, 0
    BTN l_signin, ACT_SIGN_IN
    BTN l_quit, ACT_QUIT
    LIST list_code, 3, 0
    BTN l_open, ACT_OPEN
    BTN l_copy, ACT_COPY
    BTN l_cancel, ACT_CANCEL
    LIST list_owner, 0, -1
    LIST list_error, 2, 0
    BTN l_again, ACT_SIGN_IN
    BTN l_quit, ACT_QUIT
    LIST list_errname, 3, 0
    BTN l_again, ACT_SIGN_IN
    BTN l_signout, ACT_SIGN_OUT
    BTN l_quit, ACT_QUIT
    LIST list_noconf, 1, 0
    BTN l_quit, ACT_QUIT
lists:    .quad list_working, list_out, list_code, list_owner, list_error, list_noconf
contents: .quad in_working, in_out, in_code, in_owner, in_error, in_noconf
phases:   .quad p_idle, p_saved, p_ms, p_xbox, p_mc, p_owns, p_name, p_save
.section __TEXT,__cstring,cstring_literals
l_cancel:  .asciz "Cancel"
l_signin:  .asciz "Sign in with Microsoft"
l_quit:    .asciz "Quit game"
l_open:    .asciz "Open page"
l_copy:    .asciz "Copy code"
l_copied:  .asciz "Copied"
l_again:   .asciz "Try again"
l_signout: .asciz "Sign out"
p_idle:    .asciz "Getting ready"
p_saved:   .asciz "Looking for your saved sign-in"
p_ms:      .asciz "Asking Microsoft"
p_xbox:    .asciz "Asking Xbox Live"
p_mc:      .asciz "Asking the Minecraft services"
p_owns:    .asciz "Checking that you own the game"
p_name:    .asciz "Getting your player name"
p_save:    .asciz "Saving your sign-in"
.text

; Module state
.set G_KEY, 0                       ; screen shown last: 1 + state + 16*buttons. A new one resets the rest.
.set G_FOCUS, 4                     ; button index or -1
.set G_COPIED, 8                    ; f32 time of the last copy
.set G_HASCOPY, 12
.set G_HOVER, 16                    ; button under the mouse or -1
.set G_STATE, 20
.set G_LIST, 24
.set G_X, 32                        ; left edge of the text, px
.set G_TIME, 36                     ; f32
.set G_RECTS, 40                    ; per button x, y, width, height in px
.set G_NAME, G_RECTS+16*MAX_BTN     ; clean copies of the AS strings, each with room for a NUL
.set G_CODE, G_NAME+33
.set G_URI, G_CODE+33
.set G_MSG, G_URI+177
.set G_SIZE, G_MSG+257
.zerofill __DATA,__bss,gate,G_SIZE,3

; Registers shared by every function below, set up by _gate_build:
;   x19 FP, x20 AS, x21 IS, w22 S, w23 width px, w24 height px, x25 next vertex, x26 buffer end
; Helpers use ENTER, so they may reuse x19-x21, x23, x24, x27, x28. LEAVEQ keeps the quads they added.
.macro LEAVEQ
    str x25, [x29, #64]             ; where ENTER saved x25
    LEAVE
.endm
; d = n GUI pixels. GS and GA use w9.
.macro GS d, n
    mov w9, #\n
    mul \d, w9, w22
.endm
; d = base + n GUI pixels
.macro GA d, base, n
    mov w9, #\n
    madd \d, w9, w22, \base
.endm

; quad: upright quad. s0,s1 top left, s2,s3 bottom right (px), s16,s17 u,v at the top left, s18,s19 at
; the bottom right, w5 color, w6 layer. Drops it when the buffer is full. The only code that writes
; vertices. Keeps all x registers.
.p2align 2
quad:
    cmp x25, x26
    b.hs 1f
    stp s0, s1, [x25, #HV_X]
    stp s16, s17, [x25, #HV_U]
    stp w5, w6, [x25, #HV_COLOR]
    stp s0, s3, [x25, #HV_SIZE+HV_X]
    stp s16, s19, [x25, #HV_SIZE+HV_U]
    stp w5, w6, [x25, #HV_SIZE+HV_COLOR]
    stp s2, s3, [x25, #2*HV_SIZE+HV_X]
    stp s18, s19, [x25, #2*HV_SIZE+HV_U]
    stp w5, w6, [x25, #2*HV_SIZE+HV_COLOR]
    stp s2, s1, [x25, #3*HV_SIZE+HV_X]
    stp s18, s17, [x25, #3*HV_SIZE+HV_U]
    stp w5, w6, [x25, #3*HV_SIZE+HV_COLOR]
    add x25, x25, #4*HV_SIZE
1:  ret

; boxq: quad from w0 x, w1 y, w2 width, w3 height (px). Keeps all x registers but w9.
boxq:
    scvtf s0, w0
    scvtf s1, w1
    add w9, w0, w2
    scvtf s2, w9
    add w9, w1, w3
    scvtf s3, w9
    b quad

; rect: plain rectangle. w0 x, w1 y, w2 width, w3 height (px), w4 color. Keeps x0-x4, x7, x8.
rect:
    movi d16, #0
    movi d17, #0
    movi d18, #0
    movi d19, #0
    mov w5, w4
    mov w6, #HL_SOLID
    b boxq

; frame: hollow rectangle one GUI pixel thick that does not overlap itself. As rect, keeps w0-w4.
frame:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    stp w2, w3, [sp, #24]
    mov w3, w22
    bl rect                         ; top
    ldr w3, [sp, #28]
    add w1, w1, w3
    sub w1, w1, w22
    mov w3, w22
    bl rect                         ; bottom
    ldp w0, w1, [sp, #16]
    ldr w3, [sp, #28]
    add w1, w1, w22
    sub w3, w3, w22, lsl #1
    mov w2, w22
    bl rect                         ; left
    ldr w2, [sp, #24]
    add w0, w0, w2
    sub w0, w0, w22
    mov w2, w22
    bl rect                         ; right
    ldp w0, w1, [sp, #16]
    ldp w2, w3, [sp, #24]
    ldp x29, x30, [sp], #48
    ret

; clean: copies the string field x1 of w2 bytes to x0 (w2 + 1 bytes). Stops at a NUL or at the end of
; the field and turns every byte that is not printable ASCII into '?'.
clean:
1:  cbz w2, 3f
    ldrb w9, [x1], #1
    cbz w9, 3f
    sub w10, w9, #32
    cmp w10, #95
    mov w11, #'?'
    csel w9, w9, w11, lo
    strb w9, [x0], #1
    sub w2, w2, #1
    b 1b
3:  strb wzr, [x0]
    ret

; text_width: x0 string -> w0 width in font pixels, without the gap after the last glyph.
text_width:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x27, x28, [sp, #16]
    mov x27, x0
    mov w28, #0
1:  ldrb w0, [x27], #1
    cbz w0, 2f
    bl _font_width
    add w28, w28, w0
    b 1b
2:  subs w0, w28, #1
    csel w0, wzr, w0, mi
    ldp x27, x28, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; text: w0 x px, w1 y px, x2 printable string, w3 color, w4 size in GUI pixels per font pixel, plus
; TEXT_PLAIN for no shadow. The shadow is one font pixel down and right.
text:
    ENTER 0
    mov x19, x2
    mov w20, w0
    mov w21, w1
    mov w27, w3
    and w23, w4, #TEXT_PLAIN
    and w28, w4, #0xff
    mul w28, w28, w22               ; px per font pixel
1:  ldrb w24, [x19], #1
    cbz w24, 9f
    cmp w24, #' '
    b.eq 3f
    sub w9, w24, #32                ; cell in the font image
    and w10, w9, #15
    lsr w11, w9, #4
    lsl w10, w10, #3
    lsl w11, w11, #3
    scvtf s16, w10
    scvtf s17, w11
    fmov s6, #8.0
    fadd s18, s16, s6
    fadd s19, s17, s6
    mov w6, #HL_FONT
    lsl w2, w28, #3
    mov w3, w2
    cbnz w23, 2f
    and w5, w27, #0xfcfcfcfc        ; shadow: a quarter of the color, same alpha
    lsr w5, w5, #2
    and w5, w5, #0x00ffffff
    and w9, w27, #0xff000000
    orr w5, w5, w9
    add w0, w20, w28
    add w1, w21, w28
    bl boxq
2:  mov w5, w27
    mov w0, w20
    mov w1, w21
    bl boxq
3:  mov w0, w24
    bl _font_width
    madd w20, w0, w28, w20
    b 1b
9:  LEAVEQ

; wrap: w0 y px, x1 string, w2 color, w3 most lines, w4 indent. Draws the text from the panel's left
; text edge plus indent, broken at spaces, or inside a word that is longer than a line. What does not
; fit the last line ends in "...". -> w0 y px below it.
wrap:
    ENTER 304                       ; sp: one line. No string here is longer than 256.
    mov w20, w0
    mov x19, x1
    mov w21, w2
    mov w27, w3
    ADR x9, gate
    ldr w9, [x9, #G_X]
    madd w9, w4, w22, w9
    str w9, [sp, #296]              ; x px
    mov w9, #INNER
    sub w28, w9, w4                 ; room
1:  ldrb w9, [x19]                  ; no spaces at the start of a line
    cbz w9, 9f
    cmp w9, #' '
    b.ne 2f
    add x19, x19, #1
    b 1b
2:  cbz w27, 9f
    mov x23, x19                    ; x23 end of the line so far, x24 last space, w26 not free: width in sp+300
    mov x24, #0
    str wzr, [sp, #300]
3:  ldrb w0, [x23]
    cbz w0, 6f
    cmp w0, #' '
    csel x24, x23, x24, eq
    bl _font_width
    ldr w9, [sp, #300]
    add w9, w9, w0
    sub w10, w9, #1
    cmp w10, w28
    b.gt 4f
    str w9, [sp, #300]
    add x23, x23, #1
    b 3b
4:  cmp w27, #1                     ; the line is full and there is more
    b.eq 5f
    cbz x24, 6f
    mov x23, x24
    b 6f
5:  mov w0, #'.'                    ; last line: take glyphs away until the dots fit
    bl _font_width
    add w9, w0, w0, lsl #1
    sub w24, w28, w9                ; room before the dots
51: ldr w9, [sp, #300]
    cmp w9, w24
    b.le 52f
    ldrb w0, [x23, #-1]!
    bl _font_width
    ldr w9, [sp, #300]
    sub w9, w9, w0
    str w9, [sp, #300]
    b 51b
52: mov w24, #1
    b 7f
6:  mov w24, #0
7:  mov x9, sp                      ; copy the line
8:  cmp x19, x23
    b.hs 81f
    ldrb w10, [x19], #1
    strb w10, [x9], #1
    b 8b
81: cbz w24, 82f
    mov w10, #'.'
    strb w10, [x9], #1
    strb w10, [x9], #1
    strb w10, [x9], #1
82: strb wzr, [x9]
    ldr w0, [sp, #296]
    mov w1, w20
    mov x2, sp
    mov w3, w21
    mov w4, #1
    bl text
    GA w20, w20, LINE_H
    sub w27, w27, #1
    b 1b
9:  mov w0, w20
    LEAVEQ

; ---- What each screen says. In: w0 y px of its top. Out: w0 y px of its end. ----
; It runs twice: first without room for quads, to learn the height, then for real. w27 is the y.

; Double-size heading
.macro TITLE str
    CSTR x2, "\str"
    ADR x9, gate
    ldr w0, [x9, #G_X]
    mov w1, w27
    mov w3, #-1
    mov w4, #2
    bl text
    GA w27, w27, TITLE_H
.endm
.macro WRAPX color, lines, indent=0
    MOV32 w2, \color
    mov w3, #\lines
    mov w4, #\indent
    mov w0, w27
    bl wrap
    mov w27, w0
.endm
.macro PARA str, color, lines
    CSTR x1, "\str"
    WRAPX \color, \lines
.endm
.macro GAP n
    GA w27, w27, \n
.endm

; Working: the step, seven slots that fill one after another, a light that wanders in the current one
in_working:
    ENTER 0
    mov w27, w0
    TITLE "Checking your account"
    ldr w28, [x20, #AS_PHASE]
    cmp w28, #STEPS
    csel w28, w28, wzr, ls
    ADR x9, phases
    ldr x1, [x9, w28, uxtw #3]
    WRAPX C_WHITE, 1
    GAP 3
    cmp w28, #1                     ; getting ready counts as the first step
    csinc w28, w28, wzr, hi
    ADR x9, gate
    ldr w20, [x9, #G_X]             ; x of the slot
    ldr s0, [x9, #G_TIME]
    fmov s1, #1.5                   ; seconds there and back
    fdiv s0, s0, s1
    frintm s1, s0
    fsub s0, s0, s1                 ; 0..1, a broken time gives NaN and that 0 below
    fadd s0, s0, s0
    fmov s1, #2.0
    fsub s1, s1, s0
    fmin s0, s0, s1
    mov w9, #24
    scvtf s1, w9
    fmul s0, s0, s1
    fcvtzs w21, s0                  ; 0..24
    mov w19, #1
1:  mov w0, w20
    mov w1, w27
    GS w2, 36
    GS w3, 9
    MOV32 w4, C_WELL
    bl rect
    add w1, w1, w3
    mov w3, w22
    MOV32 w4, C_LIP
    bl rect
    add w0, w20, w22
    add w1, w27, w22
    GS w3, 7
    MOV32 w4, C_TORCH
    cmp w19, w28
    b.hi 3f
    b.eq 2f
    GS w2, 34                       ; done
    bl rect
    b 3f
2:  madd w0, w21, w22, w0           ; now
    GS w2, 10
    bl rect
3:  GA w20, w20, 42
    add w19, w19, #1
    cmp w19, #STEPS
    b.ls 1b
    GAP 16
    PARA "This usually takes a few seconds.", C_QUIET, 2
    mov w0, w27
    LEAVEQ

in_out:
    ENTER 0
    mov w27, w0
    TITLE "Sign in to play"
    ADR x1, gate                     ; a notice, such as "Sign-in cancelled."
    add x1, x1, #G_MSG
    ldrb w9, [x1]
    cbz w9, 1f
    WRAPX C_TORCHHI, 4
    GAP 4
1:  PARA "You need a Microsoft account that owns Minecraft: Java Edition. The game checks this before it starts.", C_WHITE, 3
    GAP 4
    PARA "You sign in on Microsoft's page in your browser. The game never sees your password.", C_QUIET, 3
    mov w0, w27
    LEAVEQ

in_code:
    ENTER 48
    mov w27, w0
    TITLE "Enter this code"
    mov w0, w27
    bl slots
    mov w27, w0
    PARA "The page opens in your browser. Type the code there, then sign in.", C_WHITE, 3
    GAP 5
    ADR x19, gate
    add x19, x19, #G_URI
    ldrb w9, [x19]
    cbz w9, 1f
    CSTR x1, "Address"
    mov w28, w27
    WRAPX C_QUIET, 1
    mov w27, w28
    mov x1, x19
    WRAPX C_WHITE, 4, LABEL_W
1:  mov x0, #0
    bl _time
    ldr x9, [x20, #AS_EXPIRES]
    cmp x9, x0
    b.ls 3f
    sub x9, x9, x0
    CSTR x1, "Time left"
    mov w28, w27
    str x9, [sp, #40]
    WRAPX C_QUIET, 1
    mov w27, w28
    ldr x9, [sp, #40]
    CSTR x1, "More than an hour"
    cmp x9, #3600
    b.hs 2f
    mov x10, #60
    udiv x11, x9, x10
    msub x12, x11, x10, x9
    stp x11, x12, [sp]
    add x0, sp, #16
    mov x1, #24
    CSTR x2, "%d:%02d"
    bl _snprintf
    add x1, sp, #16
2:  WRAPX C_WHITE, 1, LABEL_W
    b 4f
3:  PARA "This code has expired. Cancel, then sign in again.", C_TORCHHI, 2
4:  mov w0, w27
    LEAVEQ

; slots: the code at y px w0, each character in its own well, as large as the panel allows. -> w0 y px
; of what comes next.
slots:
    ENTER 16
    mov w20, w0
    ADR x19, gate
    add x19, x19, #G_CODE
    mov x0, x19
    bl _strlen
    cbz w0, 9f
    mov w28, #4                     ; font size: 4, 3, 2, or 1 without gaps
1:  lsl w9, w28, #3
    add w21, w9, #4                 ; pitch
    mul w10, w21, w0
    cmp w10, #INNER
    b.ls 2f
    sub w28, w28, #1
    cmp w28, #1
    b.ne 1b
    mov w21, #8
2:  mul w10, w21, w0                ; center the row. The gap after the last well does not count.
    mov w9, #INNER+2
    sub w9, w9, w10
    mul w9, w9, w22
    ADR x10, gate
    ldr w10, [x10, #G_X]
    add w27, w10, w9, asr #1
    cmp w28, #1                     ; well width and height
    sub w23, w21, #2
    csel w23, w21, w23, eq
    mul w23, w23, w22
    lsl w24, w28, #3
    add w24, w24, #8
    mul w24, w24, w22
    strh wzr, [sp]
3:  ldrb w9, [x19], #1
    cbz w9, 8f
    strb w9, [sp]
    mov w0, w27
    mov w1, w20
    mov w2, w23
    sub w3, w24, w22
    MOV32 w4, C_WELL
    bl rect
    add w1, w1, w3
    mov w3, w22
    MOV32 w4, C_TORCH
    bl rect
    mov x0, sp
    bl text_width
    mul w9, w0, w28
    msub w9, w9, w22, w23           ; center the glyph, 7 font pixels high
    add w0, w27, w9, asr #1
    mov w9, #7
    mul w9, w9, w28
    msub w9, w9, w22, w24
    add w1, w20, w9, asr #1
    mov x2, sp
    mov w3, #-1
    orr w4, w28, #TEXT_PLAIN        ; at this size a shadow only blurs the shape of 2, Q and 8
    bl text
    madd w27, w21, w22, w27
    b 3b
8:  add w20, w20, w24
    GA w20, w20, 8
9:  mov w0, w20
    LEAVEQ

in_owner:
    ENTER 0
    mov w27, w0
    TITLE "Welcome"
    ADR x19, gate
    add x19, x19, #G_NAME
    ldrb w9, [x19]
    cbz w9, 2f
    mov x0, x19
    bl text_width
    mov w28, #3                     ; the largest size that fits. 32 characters fit at size 1.
1:  mul w9, w0, w28
    cmp w9, #INNER
    b.ls 3f
    subs w28, w28, #1
    b.ne 1b
    mov w28, #1
3:  ADR x9, gate
    ldr w0, [x9, #G_X]
    mov w1, w27
    mov x2, x19
    MOV32 w3, C_TORCH
    mov w4, w28
    bl text
    lsl w9, w28, #3
    add w9, w9, #6
    madd w27, w9, w22, w27
2:  PARA "You own Minecraft: Java Edition. Starting the game.", C_WHITE, 2
    mov w0, w27
    LEAVEQ

in_error:
    ENTER 0
    mov w27, w0
    TITLE "Sign-in did not work"
    ADR x1, gate
    add x1, x1, #G_MSG
    ldrb w9, [x1]
    cbnz w9, 1f
    CSTR x1, "Something went wrong. Try again."
1:  WRAPX C_WHITE, 11
    ADR x19, gate
    add x19, x19, #G_NAME
    ldrb w9, [x19]
    cbz w9, 2f
    GAP 4
    CSTR x1, "Account"
    mov w28, w27
    WRAPX C_QUIET, 1
    mov w27, w28
    mov x1, x19
    WRAPX C_WHITE, 1, LABEL_W
2:  mov w0, w27
    LEAVEQ

in_noconf:
    ENTER 0
    mov w27, w0
    TITLE "Sign-in is not set up"
    PARA "This build has no Microsoft app ID yet, so it cannot check that you own Minecraft: Java Edition.", C_WHITE, 3
    GAP 4
    PARA "The README says how to add one.", C_QUIET, 2
    mov w0, w27
    LEAVEQ

; ---- Around the text ----

; wall: stone with some ore, lit by a torch on each side of the panel. The blocks are laid out from
; the middle of the window, so a resize shows more wall and moves nothing.
wall:
    ENTER 16
    asr w9, w23, #1                 ; middle
    asr w10, w24, #1
    stp w9, w10, [sp]
    GS w19, TILE                    ; block size px, doubled while a huge window needs too many
1:  add w9, w23, w19, lsl #1
    sub w9, w9, #1
    lsl w10, w19, #1
    udiv w20, w9, w10               ; columns on each side
    add w9, w24, w19, lsl #1
    sub w9, w9, #1
    udiv w21, w9, w10               ; rows on each side
    umull x9, w20, w21
    cmp x9, #MAX_TILES/4
    b.ls 2f
    lsl w19, w19, #1
    b 1b
2:  neg w28, w21
3:  cmp w28, w21
    b.ge 9f
    neg w27, w20
4:  cmp w27, w20
    b.ge 6f
    subs w9, w27, #TORCH_R          ; blocks to the nearer torch
    cneg w9, w9, mi
    adds w10, w27, #-TORCH_L
    cneg w10, w10, mi
    cmp w9, w10
    csel w9, w9, w10, lo
    subs w10, w28, #TORCH_Y
    cneg w10, w10, mi
    add w9, w9, w10
    mov w11, #GLOWS-1
    cmp w9, w11
    csel w9, w9, w11, lo
    ADR x11, glow
    ldr w5, [x11, w9, uxtw #2]
    MOV32 w10, 0x9e3779b1           ; the same ore in the same place every time
    MOV32 w11, 0x85ebca77
    mul w10, w27, w10
    madd w10, w28, w11, w10
    eor w10, w10, w10, lsr #15
    mul w10, w10, w11
    lsr w10, w10, #27               ; 0..31
    mov w6, #T_STONE
    mov w11, #T_COAL_ORE
    cmp w10, #3
    csel w6, w11, w6, lo
    mov w11, #T_IRON_ORE
    cmp w10, #3
    csel w6, w11, w6, eq
    mov w11, #T_DIAMOND_ORE
    cmp w10, #4
    csel w6, w11, w6, eq
    bl block
    cmp w28, #TORCH_Y
    b.ne 5f
    cmp w27, #TORCH_R
    ccmn w27, #-TORCH_L, #4, ne
    b.ne 5f
    mov w5, #-1
    mov w6, #T_TORCH
    bl block
5:  add w27, w27, #1
    b 4b
6:  add w28, w28, #1
    b 3b
9:  LEAVEQ

; block: tile w6 in color w5 at column w27, row w28 of the wall, cut off at the window's edges.
; For wall only: w19 size, middle at the caller's sp.
block:
    ldp w9, w10, [sp]
    madd w9, w27, w19, w9
    madd w10, w28, w19, w10
    scvtf s4, w9
    scvtf s5, w10
    scvtf s6, w19
    fadd s2, s4, s6
    fadd s3, s5, s6
    movi d7, #0
    fmax s0, s4, s7
    fmax s1, s5, s7
    scvtf s16, w23
    scvtf s17, w24
    fmin s2, s2, s16
    fmin s3, s3, s17
    fcmp s2, s0
    b.le 1f
    fcmp s3, s1
    b.le 1f
    fmov s7, #16.0
    fdiv s7, s7, s6                 ; texels per px
    fsub s16, s0, s4
    fmul s16, s16, s7
    fsub s17, s1, s5
    fmul s17, s17, s7
    fsub s18, s2, s4
    fmul s18, s18, s7
    fsub s19, s3, s5
    fmul s19, s19, s7
    b quad
1:  ret

; button: draws button w0. The main one is yellow with dark text. Under the mouse it is lighter and its
; label underlined, held down it sinks. The focus is a white ring around it.
button:
    ENTER 0
    mov w19, w0
    ADR x20, gate
    ldr x9, [x20, #G_LIST]
    add x10, x9, w19, uxtw #4
    ldr x27, [x10, #8]              ; label
    ldr w11, [x10, #16]             ; action
    ldr w10, [x9, #4]
    ADR x28, look_other
    ADR x12, look_main
    cmp w19, w10                    ; the first button is the main one if the focus starts there
    ccmp w19, #0, #0, eq
    csel x28, x12, x28, eq
    cset w24, eq                    ; w24 main
    ldr w9, [x20, #G_HASCOPY]
    cmp w11, #ACT_COPY
    ccmp w9, #0, #4, eq
    b.eq 1f
    ADR x27, l_copied
1:  mov w23, #0                     ; w23: 0 normal, 1 hover, 2 pressed
    ldr w9, [x20, #G_HOVER]
    cmp w9, w19
    b.ne 2f
    ldr w9, [x21, #IS_BUTTONS]
    and w9, w9, #1
    add w23, w9, #1
2:  add x21, x20, #G_RECTS
    add x21, x21, w19, uxtw #4
    ldr w9, [x20, #G_FOCUS]
    cmp w9, w19
    b.ne 3f
    ldp w0, w1, [x21]
    ldp w2, w3, [x21, #8]
    sub w0, w0, w22, lsl #1
    sub w1, w1, w22, lsl #1
    add w2, w2, w22, lsl #2
    add w3, w3, w22, lsl #2
    mov w4, #-1
    bl frame
3:  ldp w0, w1, [x21]
    ldp w2, w3, [x21, #8]
    MOV32 w4, C_EDGE
    bl rect
    add w0, w0, w22
    add w1, w1, w22
    sub w2, w2, w22, lsl #1
    sub w3, w3, w22, lsl #1
    ldr w4, [x28, w23, uxtw #2]
    bl rect
    cmp w23, #2
    b.eq 4f
    add w1, w1, w3                  ; raised: dark below, light above
    sub w1, w1, w22, lsl #1
    lsl w3, w22, #1
    ldr w4, [x28, #16]
    bl rect
    ldr w1, [x21, #4]
    add w1, w1, w22
    mov w3, w22
    ldr w4, [x28, #12]
    bl rect
    b 5f
4:  lsl w3, w22, #1                 ; sunk: dark above
    ldr w4, [x28, #16]
    bl rect
5:  mov x0, x27
    bl text_width
    mul w20, w0, w22                ; label width px
    ldp w0, w1, [x21]
    ldr w9, [x21, #8]
    sub w9, w9, w20
    add w0, w0, w9, asr #1
    GA w1, w1, 6
    cmp w23, #2
    csel w9, w22, wzr, eq
    add w1, w1, w9
    mov w21, w0
    mov w28, w1
    MOV32 w3, C_INK
    mov w4, #TEXT_PLAIN|1
    cbnz w24, 6f
    mov w3, #-1
    mov w4, #1
6:  mov w19, w3
    mov x2, x27
    bl text
    cbz w23, 7f
    mov w0, w21
    GA w1, w28, 8
    mov w2, w20
    mov w3, w22
    mov w4, w19
    bl rect
7:  LEAVEQ

; place_buttons: w0 y px of the row. Fills G_RECTS and G_HOVER. The main button takes what the others
; leave. Without one they stand at the right end, where Cancel is on the other screens too.
place_buttons:
    ADR x9, gate
    ldr x10, [x9, #G_LIST]
    ldp w11, w12, [x10]             ; count, start focus
    ldr w13, [x9, #G_X]             ; x
    mov w14, #(BTN_W+BTN_GAP)
    mul w15, w11, w14
    mov w16, #(INNER+BTN_GAP)
    sub w15, w16, w15               ; room left over
    mul w15, w15, w22
    GS w16, BTN_W
    tbnz w12, #31, 1f
    add w17, w16, w15               ; main button's width
    b 2f
1:  add w13, w13, w15
    mov w17, w16
2:  mul w14, w22, w14
    sub w14, w14, w16               ; gap px
    ldr s0, [x21, #IS_MX]
    ldr s1, [x21, #IS_MY]
    fcvtms w5, s0
    fcvtms w6, s1
    mov w7, #-1                     ; hover
    mov w8, #0
    GS w12, BTN_H
    ADR x9, gate
    add x10, x9, #G_RECTS
3:  cmp w8, w11
    b.hs 4f
    stp w13, w0, [x10], #16
    stp w17, w12, [x10, #-8]
    sub w1, w5, w13
    sub w2, w6, w0
    cmp w1, w17
    ccmp w2, w12, #2, lo
    csel w7, w8, w7, lo
    add w13, w13, w17
    add w13, w13, w14
    mov w17, w16
    add w8, w8, #1
    b 3b
4:  str w7, [x9, #G_HOVER]
    ret

; Branch to label if key code k went down since the last frame, or is held. Clobbers w9.
.macro IFPRESSED k, label
    ldrb w9, [x21, #IS_PRESSED+(\k>>3)]
    tbnz w9, #(\k&7), \label
.endm
.macro IFHELD k, label
    ldrb w9, [x21, #IS_KEYS+(\k>>3)]
    tbnz w9, #(\k&7), \label
.endm

; move_focus: Tab, Shift+Tab and the arrow keys, around the row.
move_focus:
    ADR x10, gate
    ldr x11, [x10, #G_LIST]
    ldr w11, [x11]
    cbz w11, 9f
    ldr w12, [x10, #G_FOCUS]
    IFPRESSED 48, 1f                ; Tab
    IFPRESSED 124, 2f               ; right
    IFPRESSED 125, 2f               ; down
    IFPRESSED 123, 3f               ; left
    IFPRESSED 126, 3f               ; up
    ret
1:  IFHELD 56, 3f                   ; Shift
    IFHELD 60, 3f
2:  add w12, w12, #1
    cmp w12, w11
    csel w12, w12, wzr, lt
    b 4f
3:  subs w12, w12, #1
    b.pl 4f
    sub w12, w11, #1
4:  str w12, [x10, #G_FOCUS]
9:  ret

; decide: -> w0 the action of this frame. A click counts before Escape, Escape before the rest.
decide:
    ADR x10, gate
    ldr x11, [x10, #G_LIST]
    ldr w9, [x21, #IS_BPRESSED]
    ldr w12, [x10, #G_HOVER]
    tbz w9, #0, 1f
    tbz w12, #31, 8f                ; the focus stays: Return keeps its meaning after a click
1:  ldr w13, [x10, #G_STATE]
    IFPRESSED 53, 5f                ; Escape
    cmp w13, #AST_CODE
    b.ne 3f
    IFPRESSED 8, 2f                 ; C
    b 3f
2:  mov w0, #ACT_COPY
    IFHELD 55, 9f                   ; with Cmd
    IFHELD 54, 9f
3:  IFPRESSED 36, 4f                ; Return
    IFPRESSED 76, 4f                ; Enter
    IFPRESSED 49, 4f                ; Space
    b 7f
4:  ldr w12, [x10, #G_FOCUS]
    tbz w12, #31, 8f
7:  mov w0, #0
    ret
5:  mov w0, #ACT_CANCEL
    cmp w13, #AST_WORKING
    ccmp w13, #AST_CODE, #4, ne
    b.eq 9f
    mov w0, #ACT_QUIT
    ret
8:  add x11, x11, w12, uxtw #4
    ldr w0, [x11, #16]
9:  ret

; _gate_build(FP*, const AS*, const IS*, w3 width, w4 height, s0 time in seconds) -> w0 action: 0 none,
; 1 sign in, 2 open the link, 3 copy the code, 4 cancel, 5 quit, 6 sign out. Sets FP_HUD and FP_HUDQUADS.
FN _gate_build
    ENTER 0
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w23, w3
    mov w24, w4
    ADR x28, gate
    str s0, [x28, #G_TIME]
    mov w9, #320                    ; S = clamp(min(width/320, height/240), 1, 4), as in hud.s
    udiv w9, w3, w9
    mov w10, #240
    udiv w10, w4, w10
    cmp w9, w10
    csel w9, w9, w10, lo
    mov w10, #4
    cmp w9, w10
    csel w9, w9, w10, lo
    cmp w9, #1
    csinc w22, w9, wzr, hi

    add x0, x28, #G_NAME            ; never read the strings from AS after this
    add x1, x20, #AS_NAME
    mov w2, #32
    bl clean
    add x0, x28, #G_CODE
    add x1, x20, #AS_CODE
    mov w2, #32
    bl clean
    add x0, x28, #G_URI
    add x1, x20, #AS_URI
    mov w2, #176
    bl clean
    add x0, x28, #G_MSG
    add x1, x20, #AS_MESSAGE
    mov w2, #256
    bl clean

    ldr w27, [x20, #AS_STATE]       ; unknown states look like working
    cmp w27, #AST_NOT_CONFIGURED
    csel w27, w27, wzr, ls
    str w27, [x28, #G_STATE]
    ADR x9, lists
    ldr x9, [x9, w27, uxtw #3]
    ldrb w10, [x28, #G_NAME]
    cmp w27, #AST_ERROR
    ccmp w10, #0, #4, eq
    b.eq 1f
    ADR x9, list_errname            ; only with a name is there something to sign out of
1:  str x9, [x28, #G_LIST]
    ldp w10, w11, [x9]
    add w12, w27, #1
    add w12, w12, w10, lsl #4
    ldr w13, [x28, #G_KEY]
    cmp w12, w13
    b.eq 2f
    stp w12, w11, [x28, #G_KEY]     ; a new screen: focus back to its start
    str wzr, [x28, #G_HASCOPY]
2:  ldr s0, [x28, #G_TIME]          ; "Copied" stays for two seconds
    ldr s1, [x28, #G_COPIED]
    fsub s0, s0, s1
    fmov s1, #2.0
    fcmp s0, s1
    b.mi 3f
    str wzr, [x28, #G_HASCOPY]
3:  bl move_focus

    ; Height of the panel: the text, laid out without room for a single quad, and the buttons
    GS w10, PANEL_W
    sub w10, w23, w10
    asr w10, w10, #1
    GA w10, w10, PAD
    str w10, [x28, #G_X]
    mov x25, #0
    mov x26, #0
    ADR x9, contents
    ldr x9, [x9, w27, uxtw #3]
    mov w0, #0
    blr x9
    GA w0, w0, 2*PAD
    ldr x9, [x28, #G_LIST]
    ldr w9, [x9]
    cbz w9, 4f
    GA w0, w0, BTN_H+PAD
4:  GS w9, MIN_H
    cmp w0, w9
    csel w0, w0, w9, gt
    fmov s8, w0                     ; panel height px
    sub w9, w24, w0
    asr w9, w9, #1
    fmov s9, w9                     ; its y px
    add w0, w9, w0
    GA w0, w0, -(PAD+BTN_H)
    bl place_buttons

    ADR x25, gate_verts
    str x25, [x19, #FP_HUD]
    ADR x9, _gate_max_quads
    ldr w9, [x9]
    mov w10, #MAX_QUADS
    cmp w9, w10
    csel w9, w9, w10, lo
    mov w10, #4*HV_SIZE
    umaddl x26, w9, w10, x25

    bl wall
    ldr w0, [x28, #G_X]
    GA w0, w0, -PAD
    fmov w1, s9
    GS w2, PANEL_W
    fmov w3, s8
    MOV32 w4, C_PANEL
    bl rect
    MOV32 w4, C_OUTLINE
    bl frame
    add w0, w0, w22
    add w1, w1, w22
    sub w2, w2, w22, lsl #1
    mov w3, w22
    MOV32 w4, C_LIP
    bl rect
    fmov w0, s9
    GA w0, w0, PAD
    ADR x9, contents
    ldr x9, [x9, w27, uxtw #3]
    blr x9
    mov w27, #0
5:  ldr x9, [x28, #G_LIST]
    ldr w9, [x9]
    cmp w27, w9
    b.hs 6f
    mov w0, w27
    bl button
    add w27, w27, #1
    b 5b

6:  ldr x9, [x19, #FP_HUD]
    sub x9, x25, x9
    mov x10, #4*HV_SIZE
    udiv x9, x9, x10
    str x9, [x19, #FP_HUDQUADS]
    bl decide
    cmp w0, #ACT_COPY
    b.ne 7f
    ldr w9, [x28, #G_TIME]
    mov w10, #1
    stp w9, w10, [x28, #G_COPIED]
7:  LEAVE
