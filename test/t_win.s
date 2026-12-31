; win.s with synthetic events only. The window sits behind all others, transparent and deaf to the
; real mouse. Nothing is posted outside this process and the cursor is never touched.
;   tools/t.sh win        opens a window behind the others: not for automatic runs
.include "test.inc"

; Offsets in _win_state, see win.s
.set WS_CLOSED, 80
.set WS_FOCUS, 84
.set WS_GRABBED, 88
.set WS_CAPTURED, 92
.set WS_WARPTIME, 120
.set WS_PERIOD, 168
.set WS_LAST, 176

.zerofill __DATA,__bss,snap,IS_SIZE,4
.zerofill __DATA,__bss,app,8,3
.zerofill __DATA,__bss,window,8,3
.text

.macro POLL
    ADR x0, snap
    CKCALL _win_poll
.endm
; Snapshot word at \off must equal \want
.macro WANT name, off, want
    ADR x9, snap
    ldr w9, [x9, #\off]
    MOV32 w10, \want
    cmp w9, w10
    cset x0, eq
    CHECK "\name", x9
.endm
; Bit of key \code in the mask at \off must be \want
.macro WANTKEY name, off, code, want
    ADR x9, snap
    ldrb w9, [x9, #(\off + (\code >> 3))]
    ubfx w9, w9, #(\code & 7), #1
    cmp w9, #\want
    cset x0, eq
    CHECK "\name", #\code
.endm
; Float at \off must equal the integer \want (exact in f32)
.macro WANTF name, off, want
    ADR x9, snap
    ldr s0, [x9, #\off]
    mov w10, #\want
    scvtf s1, w10
    fcmp s0, s1
    cset x0, eq
    fcvtzs x9, s0
    CHECK "\name", x9
.endm
; All 64 key bytes must be zero
.macro WANTNOKEYS name
    ADR x9, snap
    ldp x10, x11, [x9]
    ldp x12, x13, [x9, #16]
    ldp x14, x15, [x9, #32]
    ldp x16, x17, [x9, #48]
    orr x10, x10, x11
    orr x12, x12, x13
    orr x14, x14, x15
    orr x16, x16, x17
    orr x10, x10, x12
    orr x14, x14, x16
    orr x10, x10, x14
    cmp x10, #0
    cset x0, eq
    CHECK "\name", #0
.endm
.macro KEY type, flags, code, repeat=0
    mov w0, #\type
    MOV32 w1, \flags
    mov w2, #\code
    mov w3, #\repeat
    bl post_key
.endm
.macro MOUSE type, x, y
    mov w0, #\type
    mov w1, #\x
    mov w2, #\y
    bl post_mouse
.endm

.set DOWN, 10
.set UP, 11
.set FLAGS, 12
.set SHIFT, 1<<17
.set CMD, 1<<20

; post(x0 event): appends to the app queue
.p2align 2
post:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x2, x0
    mov x3, #0
    ADR x9, app
    ldr x0, [x9]
    MSG "postEvent:atStart:"
    ldp x29, x30, [sp], #16
    ret

; post_key(w0 type, w1 flags, w2 code, w3 repeat). Key code 12 types "q", all others "w".
.p2align 2
post_key:
    ENTER 32
    mov w19, w0
    mov w20, w1
    strb w3, [sp]                       ; stack arguments are packed: BOOL, then u16 at 2
    strh w2, [sp, #2]
    CSTR x9, "q"
    CSTR x10, "w"
    cmp w2, #12
    csel x2, x9, x10, eq
    CLS x0, NSString
    MSG "stringWithUTF8String:"
    mov x21, x0
    ADR x9, window
    ldr x0, [x9]
    MSG "windowNumber"
    mov x4, x0
    CLS x0, NSEvent
    mov x2, x19
    mov x3, x20
    mov x5, #0
    mov x6, x21
    mov x7, x21
    movi d0, #0
    movi d1, #0
    movi d2, #0
    MSG "keyEventWithType:location:modifierFlags:timestamp:windowNumber:context:characters:charactersIgnoringModifiers:isARepeat:keyCode:"
    bl post
    LEAVE

; post_mouse(w0 type, w1 x, w2 y): location in window points, y up
.p2align 2
post_mouse:
    ENTER
    mov w19, w0
    scvtf d8, w1
    scvtf d9, w2
    ADR x9, window
    ldr x0, [x9]
    MSG "windowNumber"
    mov x4, x0
    CLS x0, NSEvent
    mov x2, x19
    mov x3, #0
    mov x5, #0
    mov x6, #0
    mov x7, #1
    fmov d0, d8
    fmov d1, d9
    movi d2, #0
    fmov s3, #1.0
    MSG "mouseEventWithType:location:modifierFlags:timestamp:windowNumber:context:eventNumber:clickCount:pressure:"
    bl post
    LEAVE

; post_cg(x0 CGEvent): as NSEvent, only into our own queue
.p2align 2
post_cg:
    ENTER
    mov x19, x0
    mov x2, x0
    CLS x0, NSEvent
    MSG "eventWithCGEvent:"
    bl post
    mov x0, x19
    bl _CFRelease
    LEAVE

; post_motion(w0 type, w1 dx, w2 dy), post_motion_at(..., x3 timestamp in ns)
.p2align 2
post_motion:
    mov x3, #0
post_motion_at:
    ENTER
    mov x22, x3
    sxtw x20, w1
    sxtw x21, w2
    mov w1, w0
    mov x0, #0
    movi d0, #0
    movi d1, #0
    mov w2, #0
    bl _CGEventCreateMouseEvent
    mov x19, x0
    mov w1, #4                          ; kCGMouseEventDeltaX
    mov x2, x20
    bl _CGEventSetIntegerValueField
    mov x0, x19
    mov w1, #5
    mov x2, x21
    bl _CGEventSetIntegerValueField
    cbz x22, 1f
    mov x0, x19
    mov x1, x22
    bl _CGEventSetTimestamp
1:  mov x0, x19
    bl post_cg
    LEAVE

FN _main
    ENTER 16
    mov w0, #5                          ; watchdog: a tracking loop would hang the test
    bl _alarm
    bl _objc_autoreleasePoolPush
    CSTR x0, "MCASM_NO_ACTIVATE"
    CSTR x1, "1"
    mov w2, #1
    bl _setenv
    bl _rt_time_ns
    mov x28, x0

    mov w0, #160
    mov w1, #120
    CSTR x2, "t_win"
    CKCALL _win_init
    mov x19, x0
    CLS x0, NSApplication
    MSG "sharedApplication"
    mov x20, x0
    ADR x9, app
    str x20, [x9]
    MSG "windows"
    MSG "firstObject"
    mov x21, x0
    ADR x9, window
    str x21, [x9]
    cmp x0, #0
    cset x0, ne
    CHECK "window exists", #0
    mov x0, x21
    movi d0, #0
    MSG "setAlphaValue:"
    mov x0, x21
    mov x2, #1
    MSG "setIgnoresMouseEvents:"
    mov x0, x21
    MSG "backingScaleFactor"
    fcvtzu w22, d0                      ; 1 or 2
    mov x0, x21
    MSG "styleMask"
    and x9, x0, #15
    cmp x9, #15
    cset x0, eq
    CHECK "style", x9
    mov x0, x21
    MSG "title"
    MSG "UTF8String"
    CSTR x1, "t_win"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "title", #0
    CSTR x0, "t_win 2"
    CKCALL _win_title
    mov x0, x21
    MSG "title"
    MSG "UTF8String"
    CSTR x1, "t_win 2"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "new title", #0

    ; Layer setup
    mov x0, x21
    MSG "contentView"
    MSG "layer"
    cmp x0, x19
    cset x0, eq
    CHECK "layer is the view's", #0
    mov x0, x19
    MSG "device"
    cmp x0, #0
    cset x0, ne
    CHECK "device", #0
    mov x0, x19
    MSG "pixelFormat"
    cmp x0, #80
    cset x0, eq
    CHECK "pixel format", #0
    mov x0, x19
    MSG "displaySyncEnabled"
    and x0, x0, #0xff
    CHECK "display sync", #0
    mov w0, #0
    mov w1, #50
    CKCALL _win_video
    mov x0, x19
    MSG "displaySyncEnabled"
    tst w0, #1
    cset x0, eq
    CHECK "VSync off with numeric limit", #0
    bl _rt_time_ns
    mov x23, x0
    CKCALL _win_pace
    CKCALL _win_pace
    bl _rt_time_ns
    sub x9, x0, x23
    MOV32 w10, 19000000
    cmp x9, x10
    cset x0, hs
    CHECK "50 fps waits one frame between submissions", x9
    mov w0, #0
    mov w1, #260
    CKCALL _win_video
    CKCALL _win_pace
    mov x0, x19
    MSG "displaySyncEnabled"
    ADR x9, _win_state
    ldp x10, x11, [x9, #WS_PERIOD]
    orr x10, x10, x11
    tst w0, #1
    ccmp x10, #0, #0, eq
    cset x0, eq
    CHECK "Unlimited clears deadline and leaves sync off", x10
    mov w0, #1
    mov w1, #260
    CKCALL _win_video
    mov x0, x19
    MSG "displaySyncEnabled"
    and x0, x0, #1
    CHECK "VSync back on without numeric limit", #0
    mov x0, x19
    MSG "contentsScale"
    fcvtzu w9, d0
    cmp w9, w22
    cset x0, eq
    CHECK "contents scale", x9

    ; First poll: size in pixels, RESIZED once. The snapshot starts as garbage.
    ADR x0, snap
    mov w1, #0xff
    mov x2, #IS_SIZE
    bl _memset
    POLL
    ADR x9, snap
    ldp w10, w11, [x9, #IS_WIDTH]
    mov w12, #160
    mov w13, #120
    mul w12, w12, w22
    mul w13, w13, w22
    cmp w10, w12
    ccmp w11, w13, #0, eq
    cset x0, eq
    CHECK "size", x10
    WANT "first poll resized", IS_RESIZED, 1
    WANT "not closed", IS_CLOSED, 0
    WANT "no focus", IS_FOCUS, 0
    WANT "no buttons", IS_BUTTONS, 0
    WANTNOKEYS "no keys"
    WANTF "no motion", IS_MDX, 0
    WANTF "no scroll", IS_SCROLL, 0
    ADR x9, snap
    ldr s0, [x9, #IS_SCALE]
    ucvtf s1, w22
    fcmp s0, s1
    cset x0, eq
    CHECK "scale", #0
    POLL
    WANT "resized only once", IS_RESIZED, 0

    ; Keys: 13 is W, 126 the up arrow (high half of the mask), 0 is A
    KEY DOWN, 0, 13
    KEY DOWN, 0, 126
    KEY DOWN, 0, 0
    POLL
    WANTKEY "held", IS_KEYS, 13, 1
    WANTKEY "held", IS_KEYS, 126, 1
    WANTKEY "held", IS_KEYS, 0, 1
    WANTKEY "not held", IS_KEYS, 12, 0
    WANTKEY "pressed", IS_PRESSED, 13, 1
    WANTKEY "pressed", IS_PRESSED, 126, 1
    WANTKEY "pressed", IS_PRESSED, 0, 1
    KEY DOWN, 0, 13, 1
    POLL
    WANTKEY "held on repeat", IS_KEYS, 13, 1
    WANTKEY "repeat is no press", IS_PRESSED, 13, 0
    KEY UP, 0, 13
    KEY UP, 0, 126
    KEY UP, 0, 0
    POLL
    WANTNOKEYS "all released"
    KEY DOWN, 0, 49
    KEY UP, 0, 49
    POLL
    WANTKEY "tap is not held", IS_KEYS, 49, 0
    WANTKEY "tap is pressed", IS_PRESSED, 49, 1

    ; Modifiers without device bits: both shifts overlap, then the class flag clears
    KEY FLAGS, SHIFT, 56
    POLL
    WANTKEY "left shift", IS_KEYS, 56, 1
    WANTKEY "left shift", IS_PRESSED, 56, 1
    WANTKEY "right shift", IS_KEYS, 60, 0
    KEY FLAGS, SHIFT, 60
    POLL
    WANTKEY "both, left", IS_KEYS, 56, 1
    WANTKEY "both, left not again", IS_PRESSED, 56, 0
    WANTKEY "both, right", IS_KEYS, 60, 1
    KEY FLAGS, SHIFT, 56
    POLL
    WANTKEY "left up", IS_KEYS, 56, 0
    WANTKEY "right stays", IS_KEYS, 60, 1
    KEY FLAGS, 0, 60
    POLL
    WANTNOKEYS "shifts up"
    ; With device bits, as the hardware sends them: control, option and command, both sides
    KEY FLAGS, (1<<18 | 0x1), 59
    KEY FLAGS, (1<<18 | 1<<19 | 0x1 | 0x40), 61
    KEY FLAGS, (1<<18 | 1<<19 | 1<<20 | 0x1 | 0x40 | 0x8), 55
    POLL
    WANTKEY "left control", IS_KEYS, 59, 1
    WANTKEY "right control", IS_KEYS, 62, 0
    WANTKEY "left option", IS_KEYS, 58, 0
    WANTKEY "right option", IS_KEYS, 61, 1
    WANTKEY "left command", IS_KEYS, 55, 1
    WANTKEY "right command", IS_KEYS, 54, 0
    KEY FLAGS, (1<<18 | 0x2000), 59
    POLL
    WANTKEY "swapped left control", IS_KEYS, 59, 0
    WANTKEY "swapped right control", IS_KEYS, 62, 1
    WANTKEY "option gone", IS_KEYS, 61, 0
    WANTKEY "command gone", IS_KEYS, 55, 0
    KEY FLAGS, 0, 62
    POLL
    WANTNOKEYS "modifiers up"

    ; Buttons and position. (40, 90) from the bottom left of 160x120 is (40, 30) from the top left.
    MOUSE 1, 40, 90
    MOUSE 3, 40, 90
    MOUSE 25, 40, 90
    POLL
    WANT "three buttons", IS_BUTTONS, 7
    WANT "three pressed", IS_BPRESSED, 7
    ADR x9, snap
    ldp s0, s1, [x9, #108]
    fcvtzs w10, s0
    fcvtzs w11, s1
    mov w12, #40
    mov w13, #30
    mul w12, w12, w22
    mul w13, w13, w22
    cmp w10, w12
    ccmp w11, w13, #0, eq
    cset x0, eq
    CHECK "position", x10
    MOUSE 4, 40, 90
    POLL
    WANT "right up", IS_BUTTONS, 5
    WANT "nothing new pressed", IS_BPRESSED, 0
    MOUSE 2, 40, 90
    MOUSE 26, 40, 90
    POLL
    WANT "buttons up", IS_BUTTONS, 0
    MOUSE 1, 80, 60
    MOUSE 2, 80, 60
    POLL
    WANT "click is not held", IS_BUTTONS, 0
    WANT "click is pressed", IS_BPRESSED, 1

    ; Motion adds up over moved and dragged events, down is positive
    mov w0, #5
    mov w1, #7
    mov w2, #-3
    bl post_motion
    mov w0, #6
    mov w1, #-2
    mov w2, #13
    bl post_motion
    mov w0, #7
    mov w1, #100
    mov w2, #1
    bl post_motion
    mov w0, #27
    mov w1, #1
    mov w2, #1
    bl post_motion
    POLL
    WANTF "dx", IS_MDX, 106
    WANTF "dy", IS_MDY, 12
    POLL
    WANTF "dx is per poll", IS_MDX, 0
    WANTF "dy is per poll", IS_MDY, 0
    ; Pretend a grab warped the cursor at 5 s: motion up to then and the first after it is dropped
    ADR x9, _win_state
    fmov d0, #5.0
    str d0, [x9, #WS_WARPTIME]
    mov x23, #4
1:  mov w0, #5
    mov w1, #1
    lsl w1, w1, w23
    mov w2, #0
    MOV64 x3, 1000000000
    mul x3, x3, x23
    bl post_motion_at
    add x23, x23, #1
    cmp x23, #8
    b.ls 1b
    POLL
    WANTF "warp jump dropped", IS_MDX, 384      ; 1<<7 and 1<<8 of 4..8
    ; The grab takes the time from _rt_time_ns; event timestamps count system uptime
    CLS x0, NSProcessInfo
    MSG "processInfo"
    MSG "systemUptime"
    fmov d9, d0
    bl _rt_time_ns
    MOV64 x9, 1000000000
    udiv x23, x0, x9
    ucvtf d1, x23
    fabd d0, d9, d1
    fmov d2, #2.0
    fcmp d0, d2
    cset x0, mi
    CHECK "clock is system uptime", x23
    ; Scroll, in lines
    mov x0, #0
    mov w1, #1
    mov w2, #1
    mov w3, #3
    mov w4, #0
    mov w5, #0
    bl _CGEventCreateScrollWheelEvent2
    bl post_cg
    mov x0, #0
    mov w1, #1
    mov w2, #1
    mov w3, #-5
    mov w4, #0
    mov w5, #0
    bl _CGEventCreateScrollWheelEvent2
    bl post_cg
    POLL
    WANTF "scroll", IS_SCROLL, -2
    POLL
    WANTF "scroll is per poll", IS_SCROLL, 0

    ; Resize
    mov x0, x21
    mov w9, #200
    mov w10, #150
    scvtf d0, w9
    scvtf d1, w10
    MSG "setContentSize:"
    POLL
    WANT "resized", IS_RESIZED, 1
    mov w9, #200
    mov w10, #150
    mul w23, w9, w22
    mul w24, w10, w22
    ADR x9, snap
    ldp w10, w11, [x9, #IS_WIDTH]
    cmp w10, w23
    ccmp w11, w24, #0, eq
    cset x0, eq
    CHECK "new size", x10
    mov x0, x19
    MSG "drawableSize"
    fcvtzu w10, d0
    fcvtzu w11, d1
    cmp w10, w23
    ccmp w11, w24, #0, eq
    cset x0, eq
    CHECK "drawable size", x10
    POLL
    WANT "resized once", IS_RESIZED, 0

    ; Grab only keeps state here, freezes the position, and is idempotent
    ADR x25, _win_state
    mov w0, #1
    CKCALL _win_grab
    mov w0, #1
    CKCALL _win_grab
    MOUSE 5, 10, 10
    POLL
    ldp w9, w10, [x25, #WS_GRABBED]
    cmp w9, #1
    ccmp w10, #0, #0, eq
    cset x0, eq
    CHECK "grab tracked, cursor free", x10
    ADR x9, snap
    ldr s0, [x9, #108]
    fcvtzs w10, s0
    mov w12, #80
    mul w12, w12, w22
    cmp w10, w12
    cset x0, eq
    CHECK "position frozen", x10
    mov w0, #0
    CKCALL _win_grab
    ldr w9, [x25, #WS_GRABBED]
    cmp w9, #0
    cset x0, eq
    CHECK "grab released", #0

    ; Focus loss. Pretend we had focus, with a key, a button and the grab held.
    mov w0, #1
    CKCALL _win_grab
    KEY DOWN, 0, 13
    MOUSE 1, 80, 60
    mov w9, #1
    str w9, [x25, #WS_FOCUS]
    POLL
    WANTNOKEYS "focus loss clears keys"
    WANT "focus loss clears buttons", IS_BUTTONS, 0
    WANT "focus loss clears presses", IS_BPRESSED, 0
    WANT "focus lost", IS_FOCUS, 0
    ldr w9, [x25, #WS_GRABBED]
    cmp w9, #0
    cset x0, eq
    CHECK "focus loss ends the grab", #0
    MOUSE 2, 80, 60

    ; Cmd with a key the menu does not know is recorded like any key
    KEY DOWN, CMD, 13
    POLL
    WANT "other shortcut", IS_CLOSED, 0
    WANTKEY "unknown shortcut is a key", IS_KEYS, 13, 1
    KEY UP, 0, 13
    ; Plain q does not quit, Cmd+Q does, and is not a key press
    KEY DOWN, 0, 12
    KEY UP, 0, 12
    POLL
    WANT "plain q", IS_CLOSED, 0
    KEY DOWN, CMD, 12
    POLL
    WANT "cmd q", IS_CLOSED, 1
    WANTKEY "cmd q is no key", IS_KEYS, 12, 0
    POLL
    WANT "closed stays", IS_CLOSED, 1
    ; Close button
    str wzr, [x25, #WS_CLOSED]
    POLL
    WANT "flag reset", IS_CLOSED, 0
    mov x0, x21
    mov x2, #0
    MSG "performClose:"
    POLL
    WANT "close button", IS_CLOSED, 1
    mov x0, x21
    MSG "isVisible"
    and x0, x0, #0xff
    CHECK "window still open", #0
    ; Dock > Quit and logout go through terminate:
    str wzr, [x25, #WS_CLOSED]
    mov x0, x20
    mov x2, #0
    MSG "terminate:"
    POLL
    WANT "terminate", IS_CLOSED, 1

    mov x0, x20
    MSG "isActive"
    tst w0, #0xff
    cset x0, eq
    CHECK "never active", #0
    mov x0, x21
    mov x2, #0
    MSG "orderOut:"
    bl _rt_time_ns
    sub x9, x0, x28
    MOV64 x10, 1000000
    udiv x9, x9, x10
    str x9, [sp]
    CSTR x0, "took %ld ms\n"
    bl _printf
    CSTR x0, "win"
    bl _t_done
    LEAVE
