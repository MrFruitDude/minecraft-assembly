; Gate tests. What each screen offers is written down in `cases`, from the task, not from the code. The
; buttons are read back from the drawn quads (only button edges have the color C_EDGE), so the hit boxes
; are compared with what the player sees. Every build also checks all quads: on the screen, texture
; coordinates inside their image, text inside the panel and above the buttons, FP otherwise untouched.
; Ends with one picture per screen through src/gfx.s in build/t_gate.
;   tools/t.sh gate gfx font textures jmath
.include "test.inc"

.set C_PANEL, 0xf43a332f
.set C_EDGE, 0xff100d0c
.set PANEL_W, 308
.set PAD, 10
.set MAX_QUADS, 4096

.zerofill __DATA,__bss,as,AS_SIZE,4
.zerofill __DATA,__bss,is,IS_SIZE,4
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,drawfp,FP_SIZE,4
.zerofill __DATA,__bss,panel,16,4           ; x, y, right, bottom of the last build, f32
.zerofill __DATA,__bss,rects,16*8,4         ; x, y, width, height of its buttons, i32
.zerofill __DATA,__bss,nbtn,4,2
.zerofill __DATA,__bss,now,4,2              ; f32 time for the next build
.zerofill __DATA,__bss,atlas,NUM_TILES*1024,4
.zerofill __DATA,__bss,fontimg,128*48,4
.zerofill __DATA,__bss,textbuf,8192,4

.section __TEXT,__const
.p2align 2
sizes:
    .long 640, 400, 1280, 720, 1920, 1080, 3840, 2160, 320, 240, 1000, 1400, 2560, 600, 1283, 727
sizes_end:
; State, has a name, buttons, their actions left to right, then Return, Escape, Cmd+C on a fresh screen
.set CASE, 9*4
cases:
    .long AST_WORKING,        0, 1, 4, 0, 0,  0, 4, 0
    .long AST_SIGNED_OUT,     0, 2, 1, 5, 0,  1, 5, 0
    .long AST_CODE,           0, 3, 2, 3, 4,  2, 4, 3
    .long AST_OWNER,          1, 0, 0, 0, 0,  0, 5, 0
    .long AST_ERROR,          0, 2, 1, 5, 0,  1, 5, 0
    .long AST_ERROR,          1, 3, 1, 6, 5,  1, 5, 0
    .long AST_NOT_CONFIGURED, 0, 1, 5, 0, 0,  5, 5, 0
    .long 77,                 0, 1, 4, 0, 0,  0, 4, 0       ; unknown state: like working
cases_end:
; Hostile fields: two bytes repeated through name, code, address and message, without any NUL
fills:
    .byte 0xff, 0xff,  '@', '@',  'W', ' ',  ' ', ' ',  'i', 'i',  1, 0x7f,  'W', 'W',  '%', 'n',  0xc3, 0xa9,  ' ', 'M'
fills_end:
.text

; fresh: w0 state. Empty input, no strings, time 10, and a gate that has just seen another screen.
fresh:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    ADR x0, as
    mov x1, #AS_SIZE
    bl _bzero
    ADR x0, is
    mov x1, #IS_SIZE
    bl _bzero
    ADR x9, is
    fmov s0, #-1.0
    stp s0, s0, [x9, #IS_MX]
    fmov s0, #10.0
    ADR x9, now
    str s0, [x9]
    ADR x9, as
    ldr w10, [sp, #16]
    cmp w10, #AST_OWNER
    mov w11, #AST_OWNER
    csinc w11, w11, wzr, ne         ; owner, or signed out when the owner screen is asked for
    str w11, [x9]
    mov w0, #640
    mov w1, #400
    bl build
    ADR x9, as
    ldr w10, [sp, #16]
    str w10, [x9]
    ldp x29, x30, [sp], #32
    ret

; put: w0 field offset in AS, x1 string
put:
    ADR x9, as
    add x0, x9, w0, uxtw
    b _strcpy

; press: w0 key code, w1 1 pressed or 0 only held. For the next builds, until calm.
press:
    ADR x9, is
    lsr w10, w0, #3
    and w11, w0, #7
    mov w12, #1
    lsl w12, w12, w11
    ldrb w13, [x9, x10]
    orr w13, w13, w12
    strb w13, [x9, x10]
    cbz w1, 1f
    add x9, x9, #IS_PRESSED
    ldrb w13, [x9, x10]
    orr w13, w13, w12
    strb w13, [x9, x10]
1:  ret
calm:
    ADR x9, is
    movi v0.2d, #0
    stp q0, q0, [x9]
    stp q0, q0, [x9, #32]
    str xzr, [x9, #IS_BUTTONS]
    ret

; build: w0 width, w1 height -> w0 action. Checks every quad and fills panel, rects and nbtn.
build:
    ENTER 16
    mov w19, w0
    mov w20, w1
    ADR x0, fpar
    mov w1, #0xa5
    mov x2, #FP_SIZE
    bl _memset
    ADR x0, fpar
    ADR x1, as
    ADR x2, is
    mov w3, w19
    mov w4, w20
    ADR x9, now
    ldr s0, [x9]
    CKCALL _gate_build
    mov w28, w0
    ADR x9, fpar                      ; the other fields
    mov x10, #0
    mov x0, #1
1:  sub x11, x10, #FP_HUD
    cmp x11, #16
    b.lo 2f
    ldrb w11, [x9, x10]
    cmp w11, #0xa5
    csel x0, x0, xzr, eq
2:  add x10, x10, #1
    cmp x10, #FP_SIZE
    b.ne 1b
    CHECK "FP untouched, width", x19
    ADR x9, fpar
    ldr x21, [x9, #FP_HUD]
    ldr x22, [x9, #FP_HUDQUADS]
    cmp x22, #MAX_QUADS
    cset x0, lo
    CHECK "room left in the buffer, quads", x22
    ADR x9, nbtn
    str wzr, [x9]
    scvtf s12, w19
    scvtf s13, w20
    mov w27, #0                     ; panel seen
    mov x23, #0
3:  cmp x23, x22
    b.hs 9f
    ldp s8, s9, [x21]               ; top left and bottom right
    ldp s10, s11, [x21, #2*HV_SIZE]
    fcmp s8, #0.0
    cset w0, ge
    fcmp s9, #0.0
    csel w0, w0, wzr, ge
    fcmp s10, s12
    csel w0, w0, wzr, ls
    fcmp s11, s13
    csel w0, w0, wzr, ls
    fcmp s10, s8
    csel w0, w0, wzr, gt
    fcmp s11, s9
    csel w0, w0, wzr, gt
    CHECK "on the screen and not empty, quad", x23
    ldp s0, s1, [x21, #HV_SIZE]     ; bottom left, then top right
    ldp s2, s3, [x21, #3*HV_SIZE]
    fcmp s0, s8
    cset w0, eq
    fcmp s1, s11
    csel w0, w0, wzr, eq
    fcmp s2, s10
    csel w0, w0, wzr, eq
    fcmp s3, s9
    csel w0, w0, wzr, eq
    ldr x9, [x21, #HV_COLOR]        ; color and layer
    ldr x10, [x21, #HV_SIZE+HV_COLOR]
    cmp x9, x10
    csel w0, w0, wzr, eq
    ldr x10, [x21, #2*HV_SIZE+HV_COLOR]
    cmp x9, x10
    csel w0, w0, wzr, eq
    ldr x10, [x21, #3*HV_SIZE+HV_COLOR]
    cmp x9, x10
    csel w0, w0, wzr, eq
    CHECK "corners in order, one color and layer, quad", x23
    ldp w25, w24, [x21, #HV_COLOR]
    ldp s0, s1, [x21, #HV_U]
    ldp s2, s3, [x21, #2*HV_SIZE+HV_U]
    mov w9, #HL_SOLID
    cmp w24, w9
    b.eq 5f
    mov w10, #128
    mov w11, #48
    mov w9, #HL_FONT
    cmp w24, w9
    cset w0, eq
    b.eq 4f
    mov w10, #16
    mov w11, #16
    cmp w24, #NUM_TILES
    cset w0, lo
4:  scvtf s4, w10
    scvtf s5, w11
    fcmp s0, #0.0
    csel w0, w0, wzr, ge
    fcmp s1, #0.0
    csel w0, w0, wzr, ge
    fcmp s2, s4
    csel w0, w0, wzr, ls
    fcmp s3, s5
    csel w0, w0, wzr, ls
    CHECK "layer and u,v, quad", x23
5:  mov w9, #HL_SOLID
    MOV32 w10, C_PANEL
    cmp w24, w9
    ccmp w25, w10, #0, eq
    b.ne 6f
    ADR x9, panel
    stp s8, s9, [x9]
    stp s10, s11, [x9, #8]
    mov w27, #1
6:  cbz w27, 8f                     ; the wall
    ADR x9, panel
    ldp s4, s5, [x9]
    ldp s6, s7, [x9, #8]
    fcmp s8, s4
    cset w0, ge
    fcmp s9, s5
    csel w0, w0, wzr, ge
    fcmp s10, s6
    csel w0, w0, wzr, ls
    fcmp s11, s7
    csel w0, w0, wzr, ls
    CHECK "inside the panel, quad", x23
    mov w9, #HL_FONT
    cmp w24, w9
    b.ne 7f
    ; Ink: the glyph's width without the gap, inside the padding. The shadow may add one font pixel.
    ldp s0, s1, [x21, #HV_U]
    fcvtzs w9, s0
    fcvtzs w10, s1
    lsr w9, w9, #3
    add w9, w9, w10, lsl #1
    add w0, w9, #32
    cmp w0, #127
    cset w26, ne                    ; the missing-character box means an unprintable byte got through
    bl _font_width
    sub w0, w0, #1
    ADR x9, panel
    ldp s4, s5, [x9]
    ldr s6, [x9, #8]
    fsub s16, s6, s4
    mov w9, #PANEL_W
    scvtf s17, w9
    fdiv s16, s16, s17              ; S
    fmov s17, #10.0                 ; PAD
    fmul s16, s16, s17              ; padding px
    fsub s17, s10, s8
    fmov s18, #0.125
    fmul s17, s17, s18              ; font pixel
    scvtf s18, w0
    fmul s18, s18, s17
    fadd s18, s18, s8
    fsub s19, s6, s16
    fadd s19, s19, s17
    fcmp s18, s19
    csel w26, w26, wzr, ls
    fadd s19, s4, s16
    fcmp s8, s19
    csel w26, w26, wzr, ge
    mov w0, w26
    CHECK "text inside the padding and printable, quad", x23
    b 8f
7:  mov w9, #HL_SOLID
    MOV32 w10, C_EDGE
    cmp w24, w9
    ccmp w25, w10, #0, eq
    b.ne 8f
    ADR x9, nbtn
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    ADR x9, rects
    add x9, x9, w10, uxtw #4
    fcvtzs w10, s8
    fcvtzs w11, s9
    fcvtzs w12, s10
    fcvtzs w13, s11
    sub w12, w12, w10
    sub w13, w13, w11
    stp w10, w11, [x9]
    stp w12, w13, [x9, #8]
8:  add x21, x21, #4*HV_SIZE
    add x23, x23, #1
    b 3b

9:  ; Text of the content ends above the buttons, and buttons do not touch each other
    ADR x9, nbtn
    ldr w26, [x9]
    cbz w26, 99f
    ADR x25, rects
    ldr w10, [x25, #4]
    scvtf s14, w10
    ADR x9, fpar
    ldr x21, [x9, #FP_HUD]
    mov x23, #0
10: cmp x23, x22
    b.hs 12f
    ldr w9, [x21, #HV_COLOR]
    MOV32 w10, C_EDGE
    cmp w9, w10
    b.eq 12f
    ldr w9, [x21, #HV_LAYER]
    mov w10, #HL_FONT
    cmp w9, w10
    b.ne 11f
    ldr s0, [x21, #2*HV_SIZE+HV_Y]
    fcmp s0, s14
    cset x0, ls
    CHECK "text above the buttons, quad", x23
11: add x21, x21, #4*HV_SIZE
    add x23, x23, #1
    b 10b
12: subs w26, w26, #1
    b.eq 99f
    ldr w9, [x25]
    ldr w10, [x25, #8]
    add w9, w9, w10
    ldr w10, [x25, #16]
    cmp w10, w9
    cset x0, gt
    CHECK "gap between buttons", x26
    add x25, x25, #16
    b 12b
99: mov w0, w28
    LEAVE

; read_text -> x0 all text of the last build, without spaces. A glyph whose twin follows to its right
; and below is a shadow.
read_text:
    ADR x9, fpar
    ldr x10, [x9, #FP_HUD]
    ldr x11, [x9, #FP_HUDQUADS]
    ADR x0, textbuf
    mov x1, x0
    mov w14, #HL_FONT
1:  cbz x11, 3f
    ldr w13, [x10, #HV_LAYER]
    ldp s2, s3, [x10, #HV_X]
    ldp s0, s1, [x10, #HV_U]
    add x10, x10, #4*HV_SIZE
    sub x11, x11, #1
    cmp w13, w14
    b.ne 1b
    cbz x11, 2f
    ldr w13, [x10, #HV_LAYER]
    cmp w13, w14
    b.ne 2f
    ldp s4, s5, [x10, #HV_U]
    fcmp s0, s4
    fccmp s1, s5, #0, eq
    b.ne 2f
    ldp s4, s5, [x10, #HV_X]
    fcmp s4, s2
    b.ge 2f
    fcmp s5, s3
    b.lt 1b
2:  fcvtzs w12, s0
    fcvtzs w13, s1
    lsr w12, w12, #3
    add w12, w12, w13, lsl #1
    add w12, w12, #32
    strb w12, [x1], #1
    b 1b
3:  strb wzr, [x1]
    ret

.macro HASTEXT name, text, want=1
    bl read_text
    CSTR x1, "\text"
    bl _strstr
    cmp x0, #0
    cset x0, ne
    cmp x0, #\want
    cset x0, eq
    CHECK "\name", #0
.endm
.macro WANT name, action, idx
    cmp w0, \action
    cset x0, eq
    CHECK "\name", \idx
.endm
.macro BUILD w=1280, h=720
    mov w0, #\w
    mov w1, #\h
    bl build
.endm

; load_case: x0 case. Fresh screen of that state, with realistic strings.
load_case:
    ENTER 0
    mov x19, x0
    ldr w0, [x19]
    bl fresh
    mov w0, #AS_CODE
    CSTR x1, "H7KQ2MWX"
    bl put
    mov w0, #AS_URI
    CSTR x1, "https://www.microsoft.com/link"
    bl put
    ldr w9, [x19, #4]
    cbz w9, 1f
    mov w0, #AS_NAME
    CSTR x1, "Alex_Builder"
    bl put
1:  ldr w9, [x19]
    cmp w9, #AST_ERROR
    b.ne 2f
    mov w0, #AS_MESSAGE
    CSTR x1, "This account doesn't own Minecraft: Java Edition. Sign in with the account that bought the game."
    bl put
2:  mov x0, #0
    bl _time
    add x0, x0, #875
    ADR x9, as
    str x0, [x9, #AS_EXPIRES]
    LEAVE

; hits: x0 case, w1 width, w2 height. Clicks the corners of every drawn button and just outside them.
hits:
    ENTER 32
    mov x19, x0
    mov w20, w1
    mov w21, w2
    bl load_case
    mov w0, w20
    mov w1, w21
    bl build
    WANT "nothing without input, case", #0, x20
    ADR x9, nbtn
    ldr w22, [x9]
    ldr w9, [x19, #8]
    cmp w22, w9
    cset x0, eq
    CHECK "number of buttons, width", x20
    mov w23, #0
1:  cmp w23, w22
    b.hs 9f
    ADR x9, rects
    add x9, x9, w23, uxtw #4
    ldp w24, w25, [x9]
    ldp w26, w27, [x9, #8]
    stp w26, w27, [sp]
    add x9, x19, #12
    ldr w28, [x9, w23, uxtw #2]     ; its action
.macro CLICK dx, dy, want, name
    mov w0, \dx
    mov w1, \dy
    mov w2, w20
    mov w3, w21
    bl click
    WANT "\name", \want, x20
.endm
    add w26, w24, w26               ; right and bottom
    add w27, w25, w27
    CLICK w24, w25, w28, "upper left corner, width"
    sub w9, w26, #1
    sub w10, w27, #1
    CLICK w9, w10, w28, "lower right corner, width"
    sub w9, w24, #1
    CLICK w9, w25, #0, "left of the button, width"
    CLICK w26, w25, #0, "right of the button, width"
    sub w9, w25, #1
    CLICK w24, w9, #0, "above the button, width"
    CLICK w24, w27, #0, "below the button, width"
    bl calm                         ; over it but not pressed, then held from before
    mov w0, w20
    mov w1, w21
    bl build
    WANT "no click, width", #0, x20
    ADR x9, is
    mov w10, #1
    str w10, [x9, #IS_BUTTONS]
    scvtf s0, w24
    scvtf s1, w25
    stp s0, s1, [x9, #IS_MX]
    mov w0, w20
    mov w1, w21
    bl build
    WANT "held button is not a click, width", #0, x20
    mov w10, #2                     ; right button
    ADR x9, is
    stp w10, w10, [x9, #IS_BUTTONS]
    mov w0, w20
    mov w1, w21
    bl build
    WANT "right click, width", #0, x20
    bl calm
    add w23, w23, #1
    b 1b
9:  LEAVE

; click: w0 x, w1 y, w2 width, w3 height -> w0 action. Positions are the last bit of that pixel.
click:
    ADR x9, is
    scvtf s0, w0
    scvtf s1, w1
    fmov s2, #0.75
    fadd s0, s0, s2
    fadd s1, s1, s2
    stp s0, s1, [x9, #IS_MX]
    mov w10, #1
    stp w10, w10, [x9, #IS_BUTTONS]
    mov w0, w2
    mov w1, w3
    b build

; shot: x0 path, w1 width, w2 height: draws the current state with the renderer
shot:
    ENTER 0
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w0, w1
    mov w1, w2
    bl _gfx_resize
    mov w0, w20
    mov w1, w21
    bl build
    ADR x9, fpar
    ADR x0, drawfp
    ldp x10, x11, [x9, #FP_HUD]
    stp x10, x11, [x0, #FP_HUD]
    bl _gfx_frame
    mov x0, x19
    bl _gfx_capture
    cmp w0, #0
    cset x0, eq
    CHECK "capture", #0
    LEAVE
.macro SHOT name, w=1280, h=720
    CSTR x0, "build/t_gate/\name\().bmp"
    mov w1, #\w
    mov w2, #\h
    bl shot
.endm
.macro LOAD n
    ADR x0, cases
    add x0, x0, #\n*CASE
    bl load_case
.endm
; mouse over button n of the last build
.macro OVER n
    ADR x9, rects
    ldp w10, w11, [x9, #\n*16]
    add w10, w10, #20
    add w11, w11, #20
    scvtf s0, w10
    scvtf s1, w11
    ADR x9, is
    stp s0, s1, [x9, #IS_MX]
.endm

FN _main
    ENTER 0
    CSTR x0, "build/t_gate"
    bl _rt_mkdirs

    ; Every screen in every size, by mouse
    ADR x19, cases
1:  ADR x20, sizes
2:  mov x0, x19
    ldp w1, w2, [x20], #8
    bl hits
    ADR x9, sizes_end
    cmp x20, x9
    b.lo 2b
    add x19, x19, #CASE
    ADR x9, cases_end
    cmp x19, x9
    b.lo 1b

    ; And by keyboard
    ADR x19, cases
    mov x20, #0
.macro KEY name, code, mod, field
    mov x0, x19
    bl load_case
    mov w0, #\code
    mov w1, #1
    bl press
.if \mod
    mov w0, #\mod
    mov w1, #0
    bl press
.endif
    BUILD
    ldr w9, [x19, #\field]
    WANT "\name, case", w9, x20
    bl calm
    BUILD
    WANT "\name let go, case", #0, x20
.endm
3:  KEY "Return", 36, 0, 24
    KEY "Enter", 76, 0, 24
    KEY "Space", 49, 0, 24
    KEY "Escape", 53, 0, 28
    KEY "left Cmd+C", 8, 55, 32
    KEY "right Cmd+C", 8, 54, 32
    mov x0, x19
    bl load_case
    mov w0, #8                      ; C alone does nothing, and neither does a key that is only held
    mov w1, #1
    bl press
    mov w0, #36
    mov w1, #0
    bl press
    BUILD
    WANT "C alone, held Return, case", #0, x20
    ; Tab goes through all buttons and around
    mov x0, x19
    bl load_case
    BUILD
    ldr w22, [x19, #8]
    cbz w22, 5f
    ldr w9, [x19, #24]
    cmp w9, #0
    csetm w21, eq                   ; the focus starts on button 0, or nowhere when Return does nothing
    add w23, w22, #2
4:  bl calm
    mov w0, #48
    mov w1, #1
    bl press
    BUILD
    WANT "Tab itself, case", #0, x20
    bl calm
    mov w0, #36
    mov w1, #1
    bl press
    add w21, w21, #1
    cmp w21, w22
    csel w21, w21, wzr, lt
    BUILD
    add x9, x19, #12
    ldr w9, [x9, w21, uxtw #2]
    WANT "Return after Tab, case", w9, x20
    subs w23, w23, #1
    b.ne 4b
5:  add x19, x19, #CASE
    add x20, x20, #1
    ADR x9, cases_end
    cmp x19, x9
    b.lo 3b

    ; Shift+Tab from the first button goes to the last. A click leaves the focus alone. A new screen
    ; starts over.
    LOAD 2
    BUILD
    mov w0, #48
    mov w1, #1
    bl press
    mov w0, #56
    mov w1, #0
    bl press
    BUILD
    bl calm
    mov w0, #36
    mov w1, #1
    bl press
    BUILD
    WANT "Shift+Tab, Return", #4, #0
    ADR x9, as
    mov w10, #AST_ERROR
    str w10, [x9]
    BUILD
    WANT "new screen, Return", #1, #0
    LOAD 2
    BUILD
    ADR x9, rects
    ldp w0, w1, [x9, #16]
    mov w2, #1280
    mov w3, #720
    bl click
    WANT "click on copy", #3, #0
    bl calm
    HASTEXT "not copied yet", "Copycode"
    MOV32 w9, 0x413e6666            ; 11.9 s, 1.9 after the click
    ADR x10, now
    str w9, [x10]
    mov w0, #36
    mov w1, #1
    bl press
    BUILD
    WANT "Return after a click on copy", #2, #0
    HASTEXT "copied", "Copied"
    MOV32 w9, 0x4141999a            ; 12.1 s
    ADR x10, now
    str w9, [x10]
    BUILD
    HASTEXT "copied is over", "Copycode"

    ; Words
    LOAD 0
    ADR x19, as
    mov w9, #5
    str w9, [x19, #AS_PHASE]
    BUILD
    HASTEXT "phase 5", "Checkingthatyouownthegame"
    mov w9, #99
    str w9, [x19, #AS_PHASE]
    BUILD
    HASTEXT "phase out of range", "Gettingready"
    LOAD 1
    BUILD
    HASTEXT "signed out", "Minecraft:JavaEdition"
    HASTEXT "sign-in button", "SigninwithMicrosoft"
    LOAD 2
    BUILD
    HASTEXT "code", "H7KQ2MWX"
    HASTEXT "address", "https://www.microsoft.com/link"
    HASTEXT "browser", "Thepageopensinyourbrowser.Typethecodethere"
    HASTEXT "minutes left", "Timeleft14:3"
    mov x0, #0
    bl _time
    add x0, x0, #66
    str x0, [x19, #AS_EXPIRES]
    BUILD
    HASTEXT "leading zero", "Timeleft1:0"
    mov x9, #-1
    str x9, [x19, #AS_EXPIRES]
    BUILD
    HASTEXT "far away", "Morethananhour"
    mov x9, #1
    str x9, [x19, #AS_EXPIRES]
    BUILD
    HASTEXT "expired", "Thiscodehasexpired"
    LOAD 6
    BUILD
    HASTEXT "not configured", "noMicrosoftappID"
    HASTEXT "README", "README"
    LOAD 4
    ADR x9, as
    strb wzr, [x9, #AS_MESSAGE]
    BUILD
    HASTEXT "error without a message", "Somethingwentwrong"

    ; A full name field without a NUL: 32 characters and nothing of the next field
    LOAD 3
    ADR x0, as
    add x0, x0, #AS_NAME
    mov w1, #'A'
    mov x2, #32
    bl _memset
    BUILD
    HASTEXT "name clipped", "WelcomeAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAYou"
    ; Bytes outside printable ASCII
    LOAD 4
    ADR x9, as
    MOV64 x10, 0x00427fffc30a1b41   ; A ESC LF C3 FF DEL B
    str x10, [x9, #AS_MESSAGE]
    BUILD
    HASTEXT "question marks", "A?????B"
    ; A word longer than a line is broken, nothing lost: 100 letters, 48 to a line of 288
    LOAD 4
    ADR x0, as
    add x0, x0, #AS_MESSAGE
    bl hundred
    BUILD
    bl read_text
    mov x20, x0
    ADR x0, atlas
    bl hundred
    mov x0, x20
    ADR x1, atlas
    bl _strstr
    cmp x0, #0
    cset x0, ne
    CHECK "long word kept", #100

    ; Hostile fields in every state and size
    mov w19, #0
6:  ADR x20, sizes
7:  ADR x21, fills
8:  mov w0, w19
    bl fresh
    ADR x9, as
    ldrh w10, [x21]
    add x11, x9, #AS_NAME
    add x12, x9, #AS_SIZE
9:  strh w10, [x11], #2
    cmp x11, x12
    b.lo 9b
    mov x10, #-1
    str x10, [x9, #AS_EXPIRES]
    mov w10, #0x7fffffff
    str w10, [x9, #AS_PHASE]
    ADR x9, is                      ; and a mouse and clock that are not numbers
    MOV32 w10, 0x7fc00000
    stp w10, w10, [x9, #IS_MX]
    ADR x9, now
    str w10, [x9]
    ldp w0, w1, [x20]
    bl build
    add x21, x21, #2
    ADR x9, fills_end
    cmp x21, x9
    b.lo 8b
    add x20, x20, #8
    ADR x9, sizes_end
    cmp x20, x9
    b.lo 7b
    add w19, w19, #1
    cmp w19, #AST_NOT_CONFIGURED
    b.ls 6b

    ; Full buffer: exactly 200 quads, the bytes after them untouched, clicks and keys still work
    LOAD 2
    BUILD
    ADR x20, _gate_max_quads
    mov w9, #200
    str w9, [x20]
    ADR x9, fpar
    ldr x21, [x9, #FP_HUD]
    mov x9, #200*4*HV_SIZE
    add x21, x21, x9
    mov x0, x21
    mov w1, #0xa5
    mov x2, #9600
    bl _memset
    mov w0, #36
    mov w1, #1
    bl press
    BUILD
    WANT "Return with a full buffer", #2, #0
    ADR x9, fpar
    ldr x9, [x9, #FP_HUDQUADS]
    cmp x9, #200
    cset x0, eq
    CHECK "full buffer stops, quads", x9
    mov x9, #0
    mov x0, #1
10: ldrb w10, [x21, x9]
    cmp w10, #0xa5
    csel x0, x0, xzr, eq
    add x9, x9, #1
    cmp x9, #2400
    b.ne 10b
    CHECK "full buffer does not overflow", #0
    str wzr, [x20]
    BUILD
    ADR x9, fpar
    ldr x9, [x9, #FP_HUDQUADS]
    cmp x9, #0
    cset x0, eq
    CHECK "no room at all", x9
    mov w9, #MAX_QUADS
    str w9, [x20]

    ; Pictures
    mov x0, #0
    mov w1, #1280
    mov w2, #720
    bl _gfx_init
    cbz w0, 11f
    CSTR x0, "SKIP pictures: no Metal"
    bl _rt_log
    b 12f
11: ADR x0, atlas
    bl _tex_build
    ADR x0, atlas
    mov w1, #NUM_TILES
    bl _gfx_set_atlas
    ADR x0, fontimg
    bl _font_build
    ADR x0, fontimg
    mov w1, #128
    mov w2, #48
    bl _gfx_set_font
    LOAD 0
    ADR x9, as
    mov w10, #4
    str w10, [x9, #AS_PHASE]
    SHOT working
    LOAD 1
    SHOT signed_out
    OVER 0
    SHOT signed_out_hover
    LOAD 2
    SHOT code
    OVER 1
    ADR x9, is
    mov w10, #1
    str w10, [x9, #IS_BUTTONS]
    SHOT code_pressed
    LOAD 2
    SHOT code_640, 640, 400
    SHOT code_4k, 3840, 2160
    LOAD 3
    SHOT owner
    LOAD 5
    SHOT error
    LOAD 4
    mov w0, #AS_MESSAGE
    CSTR x1, "This is a child account (error 2148916238): an adult needs to add this account to a Microsoft family in Microsoft family settings (https://account.microsoft.com/family). Then sign in again."
    bl put
    mov w0, #48                     ; focus on the second button
    mov w1, #1
    bl press
    SHOT error_long
    LOAD 6
    SHOT not_configured
12: CSTR x0, "gate"
    bl _t_done
    LEAVE

; hundred: x0 buffer. 100 different-looking letters, a..y four times.
hundred:
    mov w9, #0
1:  mov w10, #25
    udiv w11, w9, w10
    msub w11, w11, w10, w9
    add w11, w11, #'a'
    strb w11, [x0], #1
    add w9, w9, #1
    cmp w9, #100
    b.ne 1b
    strb wzr, [x0]
    ret
