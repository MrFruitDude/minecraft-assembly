; Window, menu and input through AppKit. Main thread only.
;
; IS as filled by _win_poll. Every field is written on every poll, so the caller need not clear it:
;   IS_KEYS, IS_PRESSED    bit (code & 7) of byte (code >> 3). PRESSED holds what went down since the
;                          last poll, also when it is already up again. Key repeat never sets it.
;   IS_MDX, IS_MDY         f32, mouse motion since the last poll, down is positive
;   IS_SCROLL              f32, wheel lines since the last poll, up is positive. Fractions are normal.
;   IS_BUTTONS, IS_BPRESSED  u32, bit 0 left, 1 right, 2 middle
;   IS_WIDTH, IS_HEIGHT    u32, drawable pixels, at least 1
;   IS_CLOSED              u32, stays 1 once the user asked to quit. Nothing is closed by itself.
;   IS_FOCUS               u32
;   IS_SCALE               f32, pixels per point
;   IS_RESIZED             u32, 1 when size or scale changed since the last poll, and on the first poll.
;                          The layer already has the new size then.
;   IS_MX, IS_MY           f32, mouse position in drawable pixels from the top left. Frozen while the
;                          cursor is grabbed.
;
; The same poll also keeps what happened in order, for screens and text fields: _win_event hands it out
; one by one until the next poll, which forgets the rest. IE_CHAR comes right after its IE_KEY.
;
; Losing focus clears keys and buttons and ends the grab, so grab again when the player returns.
; With MCASM_NO_ACTIVATE set the window opens behind the others, the app has no Dock icon and never
; takes focus, and a grab only changes our own state.
.include "macros.inc"
.include "contract.inc"

.set EV_CAP, 256           ; events of one poll. A power of two is not needed, more are dropped

; _win_state. Exported for the test only.
.set WS_KEYS, 0
.set WS_PRESSED, 32
.set WS_BUTTONS, 64
.set WS_BPRESSED, 68
.set WS_WIDTH, 72
.set WS_HEIGHT, 76
.set WS_CLOSED, 80
.set WS_FOCUS, 84
.set WS_GRABBED, 88        ; what the game asked for
.set WS_CAPTURED, 92       ; the cursor is really hidden and detached
.set WS_RESIZED, 96
.set WS_QUIET, 100         ; MCASM_NO_ACTIVATE
.set WS_MX, 104            ; f32
.set WS_MY, 108            ; f32
.set WS_SCALE, 112         ; f64
.set WS_WARPTIME, 120      ; f64 seconds, 0 when no warp is pending
.set WS_APP, 128
.set WS_WINDOW, 136
.set WS_VIEW, 144
.set WS_LAYER, 152
.set WS_MENU, 160
.set WS_PERIOD, 168        ; mach_absolute_time ticks per frame, zero for Unlimited
.set WS_LAST, 176          ; previous presentation deadline
.set WS_SIZE, 184
.globl _win_state
.zerofill __DATA,__bss,_win_state,WS_SIZE,4
.zerofill __DATA,__bss,win_evs,EV_CAP*IE_SIZE,3
.zerofill __DATA,__bss,win_nev,4,2         ; events in win_evs
.zerofill __DATA,__bss,win_iev,4,2         ; the next one to hand out

.section __TEXT,__const
.p2align 2
; Modifier keys: left key code, right key code, NSEventModifierFlag, device bits of left and right
mod_table:
    .long 56, 60, 1<<17, 0x2, 0x4         ; shift
    .long 59, 62, 1<<18, 0x1, 0x2000      ; control
    .long 58, 61, 1<<19, 0x20, 0x40       ; option
    .long 55, 54, 1<<20, 0x8, 0x10        ; command
.set MOD_BYTES, 80
.text

; IMP for windowShouldClose:, applicationShouldTerminate: and our quit action. Returns NO, which is
; also NSTerminateCancel: the game sees IS_CLOSED, saves and exits on its own.
.p2align 2
win_on_close:
    ADR x9, _win_state
    mov w10, #1
    str w10, [x9, #WS_CLOSED]
    mov x0, #0
    ret

; win_nsstring(cstr) -> autoreleased NSString, or nil when it is not UTF-8
.p2align 2
win_nsstring:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x2, x0
    CLS x0, NSString
    MSG "stringWithUTF8String:"
    ldp x29, x30, [sp], #16
    ret

; win_add_method(x0 class, x1 selector name, x2 type string): installs win_on_close under that name
.p2align 2
win_add_method:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x2, [sp, #16]
    mov x0, x1
    bl _sel_registerName
    mov x1, x0
    ldp x0, x3, [sp, #16]
    ADR x2, win_on_close
    bl _class_addMethod
    ldp x29, x30, [sp], #32
    ret

; _win_init(w0 width, w1 height, cstr title) -> CAMetalLayer*. Size in points. Call once.
FN _win_init
    ENTER 32
    stp w0, w1, [sp]
    mov x27, x2
    ADR x19, _win_state
    bl _objc_autoreleasePoolPush
    mov x20, x0
    CSTR x0, "MCASM_NO_ACTIVATE"
    bl _getenv
    cmp x0, #0
    cset w21, ne
    str w21, [x19, #WS_QUIET]

    CLS x0, NSApplication
    MSG "sharedApplication"
    mov x22, x0
    str x22, [x19, #WS_APP]
    mov x2, x21                        ; 0 regular, 1 accessory
    MSG "setActivationPolicy:"

    ; One object is window delegate, app delegate (Dock > Quit, logout) and menu target. All three
    ; references are weak, so it is never released.
    CLS x0, NSObject
    CSTR x1, "MCASMCloser"
    mov x2, #0
    bl _objc_allocateClassPair
    cbz x0, 8f
    mov x23, x0
    CSTR x1, "windowShouldClose:"
    CSTR x2, "B@:@"
    bl win_add_method
    mov x0, x23
    CSTR x1, "applicationShouldTerminate:"
    CSTR x2, "Q@:@"
    bl win_add_method
    mov x0, x23
    CSTR x1, "mcasmQuit:"
    CSTR x2, "v@:@"
    bl win_add_method
    mov x0, x23
    bl _objc_registerClassPair
    mov x0, x23
    MSG "new"
    mov x23, x0
    mov x0, x22
    mov x2, x23
    MSG "setDelegate:"

    ; Menu bar with one app menu holding Quit
    CLS x0, NSMenu
    MSG "new"
    mov x24, x0
    str x24, [x19, #WS_MENU]
    CLS x0, NSMenuItem
    MSG "new"
    mov x25, x0
    mov x0, x24
    mov x2, x25
    MSG "addItem:"
    CLS x0, NSMenu
    MSG "new"
    mov x26, x0
    mov x0, x25
    mov x2, x26
    MSG "setSubmenu:"
    CSTR x0, "mcasmQuit:"
    bl _sel_registerName
    mov x28, x0
    CSTR x0, "q"
    bl win_nsstring
    str x0, [sp, #16]
    CSTR x0, "Quit"
    bl win_nsstring
    mov x2, x0
    mov x3, x28
    ldr x4, [sp, #16]
    mov x0, x26
    MSG "addItemWithTitle:action:keyEquivalent:"
    mov x2, x23
    MSG "setTarget:"
    mov x0, x22
    mov x2, x24
    MSG "setMainMenu:"
    ; In quiet mode we pump our own events and never want AppKit's
    ; asynchronous launch activation to make this the key window.
    cbnz w21, Lwin_window
    mov x0, x22
    MSG "finishLaunching"

Lwin_window:
    CLS x0, NSWindow
    MSG "alloc"
    ldp w9, w10, [sp]
    movi d0, #0
    movi d1, #0
    scvtf d2, w9
    scvtf d3, w10
    mov x2, #15                         ; titled, closable, miniaturizable, resizable
    mov x3, #2
    mov x4, #0
    MSG "initWithContentRect:styleMask:backing:defer:"
    mov x24, x0
    str x24, [x19, #WS_WINDOW]
    mov x2, #0
    MSG "setReleasedWhenClosed:"
    mov x0, x24
    mov x2, #1
    MSG "setAcceptsMouseMovedEvents:"
    mov x0, x24
    mov x2, x23
    MSG "setDelegate:"
    mov x0, x27
    bl _win_title
    mov x0, x24
    MSG "contentView"
    mov x25, x0
    str x25, [x19, #WS_VIEW]

    ; Metal layer. Set before wantsLayer, which makes the view host it instead of making its own.
    CLS x0, CAMetalLayer
    MSG "new"
    mov x26, x0
    str x26, [x19, #WS_LAYER]
    bl _MTLCreateSystemDefaultDevice
    cbz x0, 7f
    mov x2, x0
    mov x0, x26
    MSG "setDevice:"
    mov x0, x26
    mov x2, #80                         ; MTLPixelFormatBGRA8Unorm
    MSG "setPixelFormat:"
    mov x0, x26
    mov x2, #1
    MSG "setDisplaySyncEnabled:"
    mov x0, x25
    mov x2, x26
    MSG "setLayer:"
    mov x0, x25
    mov x2, #1
    MSG "setWantsLayer:"
    mov x0, x24
    MSG "center"

    mov x0, x24
    mov x2, #0
    cbz w21, 1f
    MSG "orderBack:"
    b 2f
1:  MSG "makeKeyAndOrderFront:"
    mov x0, x22
    mov x2, #1
    MSG "activateIgnoringOtherApps:"
2:  bl win_sync_size
    mov x0, x20
    bl _objc_autoreleasePoolPop
    mov x0, x26
    LEAVE
7:  CSTR x0, "no Metal device"
    bl _rt_panic
8:  CSTR x0, "_win_init called twice"
    bl _rt_panic

; _win_video(w0 enableVsync, w1 maxFps). The two limits are independent.
; Only change the layer when the setting changes. Other sliders also send UA_OPTION.
.comm _gfx_unlimited,4,2
FN _win_video
    ENTER 16
    ADR x19, _win_state
    ldr x22, [x19, #WS_LAYER]
    cbz x22, 9f
    mov w20, w0
    mov w21, w1
    mov x0, x22
    MSG "displaySyncEnabled"
    and w0, w0, #1
    cmp w0, w20
    b.eq 1f
    mov x0, x22
    mov w2, w20
    MSG "setDisplaySyncEnabled:"
1:  mov x9, #0
    cbz w21, 2f
    cmp w21, #260                   ; right end of the slider means Unlimited
    b.hs 2f
    mov x0, sp
    bl _mach_timebase_info
    ldp w10, w11, [sp]             ; nanoseconds = ticks * numer / denom
    MOV32 w9, 1000000000
    umull x9, w9, w11
    umull x10, w10, w21
    udiv x9, x9, x10
2:  orr x10, x9, x20                 ; no software period and no VSync
    cmp x10, #0
    cset w10, eq
    ADR x11, _gfx_unlimited
    str w10, [x11]
    ldr x10, [x19, #WS_PERIOD]
    cmp x9, x10
    b.eq 9f
    stp x9, xzr, [x19, #WS_PERIOD]
9:  LEAVE

; _win_limits() -> w0 actual Metal display sync, x1 software period in Mach ticks
FN _win_limits
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _win_state
    ldr x0, [x9, #WS_LAYER]
    MSG "displaySyncEnabled"
    and w0, w0, #1
    ADR x9, _win_state
    ldr x1, [x9, #WS_PERIOD]
    ldp x29, x30, [sp], #16
    ret

; _win_pace(): after submitting a drawable. Sleep on a fixed grid so a late
; wake doesn't add up across frames. A missed slot resets the grid.
FN _win_pace
    ADR x9, _win_state
    ldr x10, [x9, #WS_PERIOD]
    cbz x10, 9f                    ; no clock read or sleep in Unlimited
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x9
    ldr x20, [x19, #WS_LAST]
    add x20, x20, x10
    bl _mach_absolute_time
    cmp x0, x20
    b.hs 2f
1:  mov x0, x20
    bl _mach_wait_until
    bl _mach_absolute_time
    cmp x0, x20
    b.lo 1b                        ; interrupted
    ldr x9, [x19, #WS_PERIOD]
    sub x10, x0, x20
    cmp x10, x9, lsr #1
    csel x0, x20, x0, lo
2:  str x0, [x19, #WS_LAST]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
9:  ret

; _win_title(cstr)
FN _win_title
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    bl _objc_autoreleasePoolPush
    mov x20, x0
    mov x0, x19
    bl win_nsstring
    cbz x0, 1f                          ; setTitle: raises on nil
    mov x2, x0
    ADR x9, _win_state
    ldr x0, [x9, #WS_WINDOW]
    MSG "setTitle:"
1:  mov x0, x20
    bl _objc_autoreleasePoolPop
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; win_sync_size(): reads size and scale of the window. On a change updates the layer and sets RESIZED.
.p2align 2
win_sync_size:
    ENTER
    ADR x19, _win_state
    ldr x0, [x19, #WS_WINDOW]
    MSG "backingScaleFactor"
    fmov d8, d0
    ldr x0, [x19, #WS_VIEW]
    MSG "bounds"
    fmul d2, d2, d8
    fmul d3, d3, d8
    fcvtau w20, d2
    fcvtau w21, d3
    cmp w20, #1                         ; a zero drawable size is invalid
    csinc w20, w20, wzr, hs
    cmp w21, #1
    csinc w21, w21, wzr, hs
    ldp w9, w10, [x19, #WS_WIDTH]
    ldr d0, [x19, #WS_SCALE]
    cmp w9, w20
    ccmp w10, w21, #0, eq
    b.ne 1f
    fcmp d0, d8
    b.eq 2f
1:  stp w20, w21, [x19, #WS_WIDTH]
    str d8, [x19, #WS_SCALE]
    mov w9, #1
    str w9, [x19, #WS_RESIZED]
    ldr x0, [x19, #WS_LAYER]
    fmov d0, d8
    MSG "setContentsScale:"
    ldr x0, [x19, #WS_LAYER]
    ucvtf d0, w20
    ucvtf d1, w21
    MSG "setDrawableSize:"
2:  LEAVE

; _win_grab(w0 on): hides the cursor and detaches it from the mouse, or gives it back. Idempotent.
; Without focus the capture waits until the window has it.
FN _win_grab
    ADR x9, _win_state
    cmp w0, #0
    cset w0, ne
    str w0, [x9, #WS_GRABBED]
    b win_sync_cursor

; win_sync_cursor(): makes the real cursor state match GRABBED and FOCUS. Acts on changes only,
; because NSCursor counts hides.
.p2align 2
win_sync_cursor:
    ENTER
    ADR x19, _win_state
    ldp w9, w10, [x19, #WS_FOCUS]       ; FOCUS, GRABBED
    and w20, w9, w10
    ldr w11, [x19, #WS_QUIET]
    bic w20, w20, w11
    ldr w12, [x19, #WS_CAPTURED]
    cmp w20, w12
    b.eq 9f
    str w20, [x19, #WS_CAPTURED]
    bl _objc_autoreleasePoolPush
    mov x21, x0
    cbz w20, 5f

    ; Put the cursor in the middle of the window first, so clicks cannot land on the title bar or on
    ; another window. Quartz counts y from the top of the main display, AppKit from its bottom.
    ldr x0, [x19, #WS_VIEW]
    MSG "bounds"
    ldr x0, [x19, #WS_WINDOW]
    MSG "convertRectToScreen:"
    fmov d4, #0.5
    fmul d2, d2, d4
    fmul d3, d3, d4
    fadd d8, d0, d2
    fadd d9, d1, d3
    bl _CGMainDisplayID
    bl _CGDisplayBounds
    fsub d1, d3, d9
    fmov d0, d8
    bl _CGWarpMouseCursorPosition
    mov w0, #0
    bl _CGAssociateMouseAndMouseCursorPosition
    CLS x0, NSCursor
    MSG "hide"
    ; The first motion event after a warp contains the jump. Remember when we warped, to drop it.
    bl _rt_time_ns
    ucvtf d0, x0
    MOV64 x9, 1000000000
    ucvtf d1, x9
    fdiv d0, d0, d1
    str d0, [x19, #WS_WARPTIME]
    ldp w9, w10, [x19, #WS_WIDTH]
    ucvtf s0, w9
    ucvtf s1, w10
    fmov s2, #0.5
    fmul s0, s0, s2
    fmul s1, s1, s2
    stp s0, s1, [x19, #WS_MX]
    b 8f

5:  str xzr, [x19, #WS_WARPTIME]
    mov w0, #1
    bl _CGAssociateMouseAndMouseCursorPosition
    CLS x0, NSCursor
    MSG "unhide"
8:  mov x0, x21
    bl _objc_autoreleasePoolPop
9:  LEAVE

; win_key(w0 key code, w1 down, w2 already down or repeating). Leaf, uses x0-x2 and x9-x13.
.p2align 2
win_key:
    ADR x9, _win_state
    ubfx w10, w0, #3, #5
    and w11, w0, #7
    mov w12, #1
    lsl w12, w12, w11
    ldrb w13, [x9, x10]
    cbz w1, 1f
    orr w13, w13, w12
    strb w13, [x9, x10]
    cbnz w2, 2f
    add x9, x9, #WS_PRESSED
    ldrb w13, [x9, x10]
    orr w13, w13, w12
    strb w13, [x9, x10]
    ret
1:  bic w13, w13, w12
    strb w13, [x9, x10]
2:  ret

; win_key_down(w0 key code) -> 1 if held. Leaf, uses x0, x9-x11.
.p2align 2
win_key_down:
    ADR x9, _win_state
    ubfx w10, w0, #3, #5
    and w11, w0, #7
    ldrb w9, [x9, x10]
    lsr w0, w9, w11
    and w0, w0, #1
    ret

; _win_event(IE *out) -> w0 1, or 0 when there are no more. Leaf
FN _win_event
    ADR x9, win_iev
    ldr w10, [x9]
    ADR x11, win_nev
    ldr w11, [x11]
    cmp w10, w11
    b.hs 1f
    add w12, w10, #1
    str w12, [x9]
    ADR x11, win_evs
    mov w12, #IE_SIZE
    umaddl x11, w10, w12, x11
    ldp x12, x13, [x11]
    ldr x14, [x11, #16]
    stp x12, x13, [x0]
    str x14, [x0, #16]
    mov w0, #1
    ret
1:  mov w0, #0
    ret

; win_note(w0 IE_* type, w1 code, x2 modifier flags, s0 lines): adds an event at the mouse's position.
; Leaf, uses x9-x13 and v1, v2.
.p2align 2
win_note:
    ADR x9, win_nev
    ldr w10, [x9]
    cmp w10, #EV_CAP
    b.hs 1f
    add w11, w10, #1
    str w11, [x9]
    ADR x11, win_evs
    mov w12, #IE_SIZE
    umaddl x11, w10, w12, x11
    ubfx w12, w2, #17, #1               ; Shift
    MOV32 w13, (1<<18 | 1<<20)          ; Control or Command
    tst w2, w13
    orr w13, w12, #IM_CMD
    csel w12, w13, w12, ne
    stp w0, w1, [x11, #IE_TYPE]
    str w12, [x11, #IE_MODS]
    ADR x9, _win_state
    ldp s1, s2, [x9, #WS_MX]
    fcvtms w12, s1
    fcvtms w13, s2
    stp w12, w13, [x11, #IE_X]
    str s0, [x11, #IE_LINES]
1:  ret

; win_note_event(w0 IE_* type, w1 code, x2 NSEvent, s0 lines): the same with that event's modifiers
.p2align 2
win_note_event:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    str s0, [sp, #24]
    mov x0, x2
    MSG "modifierFlags"
    mov x2, x0
    ldp w0, w1, [sp, #16]
    ldr s0, [sp, #24]
    bl win_note
    ldp x29, x30, [sp], #32
    ret

; win_chars(x0 key down event): what it types, as code points. Nothing with Control or Command, and
; neither control characters nor AppKit's private ones for arrows and function keys.
.p2align 2
win_chars:
    ENTER
    mov x19, x0
    MSG "modifierFlags"
    mov x20, x0
    MOV32 w9, (1<<18 | 1<<20)
    tst w20, w9
    b.ne 9f
    mov x0, x19
    MSG "characters"
    cbz x0, 9f
    mov x19, x0
    MSG "length"
    mov x21, x0
    mov x22, #0
    mov w23, #0                         ; high surrogate waiting
1:  cmp x22, x21
    b.hs 9f
    mov x0, x19
    mov x2, x22
    MSG "characterAtIndex:"
    and w1, w0, #0xffff
    add x22, x22, #1
    lsr w9, w1, #10
    cmp w9, #(0xd800 >> 10)
    b.ne 2f
    mov w23, w1
    b 1b
2:  cmp w9, #(0xdc00 >> 10)
    b.ne 3f
    cbz w23, 1b                         ; half a pair is no character
    and w9, w23, #0x3ff
    and w10, w1, #0x3ff
    orr w1, w10, w9, lsl #10
    add w1, w1, #0x10, lsl #12
    mov w23, #0
    b 4f
3:  mov w23, #0
    cmp w1, #0x20
    b.lo 1b
    cmp w1, #0x7f
    b.eq 1b
    lsr w9, w1, #8
    cmp w9, #0xf7
    b.eq 1b
4:  mov w0, #IE_CHAR
    mov x2, x20
    movi d0, #0
    bl win_note
    b 1b
9:  LEAVE

; win_flags(w0 key code, x1 modifier flags): one flagsChanged event. AppKit does not say whether the
; key went up or down. The device bits tell left from right. Events without them (synthetic ones)
; toggle the key, and a clear class flag releases both sides.
.p2align 2
win_flags:
    ENTER
    mov w19, w0
    mov x20, x1
    ADR x21, mod_table
    add x22, x21, #MOD_BYTES
1:  ldp w23, w24, [x21]                 ; left and right key code
    mov w0, w23
    bl win_key_down
    mov w25, w0                         ; held before
    mov w0, w24
    bl win_key_down
    mov w26, w0
    ldp w9, w10, [x21, #8]              ; class flag, left device bit
    ldr w11, [x21, #16]
    tst w20, w9
    b.eq 2f
    orr w12, w10, w11
    tst w20, w12
    b.eq 3f
    tst w20, w10
    cset w27, ne
    tst w20, w11
    cset w28, ne
    b 4f
2:  mov w27, #0
    mov w28, #0
    b 4f
3:  cmp w19, w23
    cset w27, eq
    eor w27, w27, w25
    cmp w19, w24
    cset w28, eq
    eor w28, w28, w26
4:  mov w0, w23
    mov w1, w27
    mov w2, w25
    bl win_key
    mov w0, w24
    mov w1, w28
    mov w2, w26
    bl win_key
    mov x2, x20                         ; events only for what changed
    movi d0, #0
    mov w1, w23
    cmp w27, w25
    b.eq 5f
    cmp w27, #0
    mov w0, #IE_UP
    mov w9, #IE_KEY
    csel w0, w9, w0, ne
    bl win_note
5:  mov w1, w24
    cmp w28, w26
    b.eq 6f
    cmp w28, #0
    mov w0, #IE_UP
    mov w9, #IE_KEY
    csel w0, w9, w0, ne
    bl win_note
6:  add x21, x21, #20
    cmp x21, x22
    b.lo 1b
    LEAVE

; win_locate(x0 mouse event) -> w0 1 if it belongs to the content area. Updates the mouse position
; unless grabbed. Title bar and foreign events give 0. While captured everything is ours.
.p2align 2
win_locate:
    ENTER
    ADR x19, _win_state
    mov x20, x0
    ldr w9, [x19, #WS_CAPTURED]
    cbnz w9, 8f
    MSG "window"
    ldr x9, [x19, #WS_WINDOW]
    cmp x0, x9
    b.ne 7f                             ; without a window the location is in screen coordinates
    mov x0, x20
    MSG "locationInWindow"
    fmov d8, d0
    fmov d9, d1
    ldr x0, [x19, #WS_VIEW]
    MSG "bounds"
    fsub d9, d3, d9                     ; from the top, 0 on the first row
    ldr w9, [x19, #WS_GRABBED]
    cbnz w9, 1f
    ldr d4, [x19, #WS_SCALE]
    fmul d0, d8, d4
    fmul d1, d9, d4
    fcvt s0, d0
    fcvt s1, d1
    stp s0, s1, [x19, #WS_MX]
1:  fcmp d8, #0.0
    b.lt 7f
    fcmp d9, #0.0
    b.lt 7f
    fcmp d8, d2
    b.ge 7f
    fcmp d9, d3
    b.ge 7f
8:  mov w0, #1
    b 9f
7:  mov w0, #0
9:  LEAVE

; _win_poll(IS*): drains the event queue without waiting and fills the snapshot. A live resize or a
; menu runs AppKit's own loop inside sendEvent:, so the call then returns only when that ends.
FN _win_poll
    ENTER
    mov x19, x0
    ADR x20, _win_state
    bl _objc_autoreleasePoolPush
    mov x21, x0
    ldr x22, [x20, #WS_APP]
    stp xzr, xzr, [x20, #WS_PRESSED]
    stp xzr, xzr, [x20, #WS_PRESSED+16]
    str wzr, [x20, #WS_BPRESSED]
    ADR x9, win_nev
    str wzr, [x9]
    ADR x9, win_iev
    str wzr, [x9]
    movi d8, #0                         ; motion x, y and scroll
    movi d9, #0
    movi d10, #0
    CLS x0, NSDate
    MSG "distantPast"
    mov x23, x0
    GOT x24, _NSDefaultRunLoopMode
    ldr x24, [x24]

Lnext:
    mov x0, x22
    mov x2, #-1                         ; NSEventMaskAny
    mov x3, x23
    mov x4, x24
    mov x5, #1
    MSG "nextEventMatchingMask:untilDate:inMode:dequeue:"
    cbz x0, Ldrained
    mov x25, x0
    MSG "type"
    mov x26, x0
    ; Accessors raise on the wrong event type, so sort by type first
    cmp x26, #27
    b.hi Lforward
    mov w9, #1
    lsl w9, w9, w26
    MOV32 w10, (1<<1 | 1<<3 | 1<<25)
    tst w9, w10
    b.ne Lbutton_down
    MOV32 w10, (1<<2 | 1<<4 | 1<<26)
    tst w9, w10
    b.ne Lbutton_up
    MOV32 w10, (1<<5 | 1<<6 | 1<<7 | 1<<27)
    tst w9, w10
    b.ne Lmotion
    cmp x26, #10
    b.eq Lkey_down
    cmp x26, #11
    b.eq Lkey_up
    cmp x26, #12
    b.eq Lflags
    cmp x26, #22
    b.eq Lscroll

Lforward:
    mov x0, x22
    mov x2, x25
    MSG "sendEvent:"
    b Lnext

; Cmd shortcuts go to the menu. Everything else is ours: sendEvent: would beep.
Lkey_down:
    mov x0, x25
    MSG "modifierFlags"
    tbz x0, #20, 1f
    ldr x0, [x20, #WS_MENU]
    mov x2, x25
    MSG "performKeyEquivalent:"
    tst w0, #0xff
    b.ne Lnext
1:  mov x0, x25
    MSG "isARepeat"
    and w27, w0, #0xff
    mov x0, x25
    MSG "keyCode"
    mov w1, #1
    mov w2, w27
    bl win_key
    mov x0, x25
    MSG "keyCode"
    and w1, w0, #0xffff
    cmp w27, #0
    mov w9, #IE_KEY
    mov w0, #IE_REPEAT
    csel w0, w9, w0, eq
    mov x2, x25
    movi d0, #0
    bl win_note_event
    mov x0, x25
    bl win_chars
    b Lnext

Lkey_up:
    mov x0, x25
    MSG "keyCode"
    mov w1, #0
    bl win_key
    mov x0, x25
    MSG "keyCode"
    and w1, w0, #0xffff
    mov w0, #IE_UP
    mov x2, x25
    movi d0, #0
    bl win_note_event
    b Lforward

Lflags:
    mov x0, x25
    MSG "modifierFlags"
    mov x27, x0
    mov x0, x25
    MSG "keyCode"
    and w0, w0, #0xffff
    mov x1, x27
    bl win_flags
    b Lforward

Lbutton_down:
    bl win_button_mask
    mov w27, w0
    mov x0, x25
    bl win_locate
    cbz w0, Lforward                    ; title bar, or not our window
    ldp w9, w10, [x20, #WS_BUTTONS]
    orr w9, w9, w27
    orr w10, w10, w27
    stp w9, w10, [x20, #WS_BUTTONS]
    rbit w1, w27
    clz w1, w1
    mov w0, #IE_DOWN
    mov x2, x25
    movi d0, #0
    bl win_note_event
    ldr w9, [x20, #WS_CAPTURED]
    ldr w10, [x20, #WS_QUIET]
    orr w9, w9, w10                     ; a forwarded click would raise the window
    cbnz w9, Lnext
    mov x0, x22
    mov x2, x25
    MSG "sendEvent:"
    ; A click on the resize edge runs a tracking loop that swallows the button-up. Ask the hardware.
    CLS x0, NSEvent
    MSG "pressedMouseButtons"
    ldr w9, [x20, #WS_BUTTONS]
    and w9, w9, w0
    str w9, [x20, #WS_BUTTONS]
    b Lnext

Lbutton_up:
    bl win_button_mask
    mov w27, w0
    ldr w9, [x20, #WS_BUTTONS]
    bic w9, w9, w0
    str w9, [x20, #WS_BUTTONS]
    mov x0, x25
    bl win_locate
    rbit w1, w27
    clz w1, w1
    mov w0, #IE_RELEASE
    mov x2, x25
    movi d0, #0
    bl win_note_event
Lmouse_forward:
    ldr w9, [x20, #WS_CAPTURED]
    cbnz w9, Lnext
    b Lforward

Lmotion:
    mov x0, x25
    bl win_locate
    ldr d11, [x20, #WS_WARPTIME]
    fcmp d11, #0.0
    b.eq 1f
    mov x0, x25
    MSG "timestamp"
    fcmp d0, d11
    b.le Lmouse_forward                 ; older than the grab
    str xzr, [x20, #WS_WARPTIME]
    b Lmouse_forward
1:  mov x0, x25
    MSG "deltaX"
    fadd d8, d8, d0
    mov x0, x25
    MSG "deltaY"
    fadd d9, d9, d0
    b Lmouse_forward

Lscroll:
    mov x0, x25
    MSG "deltaY"
    fadd d10, d10, d0
    fcvt s0, d0
    fcmp s0, #0.0
    b.eq Lmouse_forward
    mov w0, #IE_SCROLL
    mov w1, #0
    mov x2, x25
    bl win_note_event
    b Lmouse_forward

Ldrained:
    bl win_sync_size
    ldr x0, [x20, #WS_WINDOW]
    MSG "isKeyWindow"
    and w9, w0, #0xff
    ldr w10, [x20, #WS_FOCUS]
    str w9, [x20, #WS_FOCUS]
    ; Focus just lost: the ups will go to another app, so forget everything that is down
    cbnz w9, 1f
    cbz w10, 1f
    stp xzr, xzr, [x20, #WS_KEYS]
    stp xzr, xzr, [x20, #WS_KEYS+16]
    stp xzr, xzr, [x20, #WS_PRESSED]
    stp xzr, xzr, [x20, #WS_PRESSED+16]
    str xzr, [x20, #WS_BUTTONS]         ; and BPRESSED
    str wzr, [x20, #WS_GRABBED]
    ADR x9, win_nev
    str wzr, [x9]
1:  bl win_sync_cursor

    ; Write the snapshot
    ldp q0, q1, [x20, #WS_KEYS]
    stp q0, q1, [x19, #IS_KEYS]
    ldp q0, q1, [x20, #WS_PRESSED]
    stp q0, q1, [x19, #IS_PRESSED]
    fcvt s0, d8
    fcvt s1, d9
    stp s0, s1, [x19, #IS_MDX]
    fcvt s0, d10
    str s0, [x19, #IS_SCROLL]
    ldp w9, w10, [x20, #WS_BUTTONS]
    stp w9, w10, [x19, #IS_BUTTONS]
    ldp w9, w10, [x20, #WS_WIDTH]
    stp w9, w10, [x19, #IS_WIDTH]
    ldp w9, w10, [x20, #WS_CLOSED]      ; CLOSED, FOCUS
    stp w9, w10, [x19, #IS_CLOSED]
    ldr d0, [x20, #WS_SCALE]
    fcvt s0, d0
    str s0, [x19, #IS_SCALE]
    ldr w9, [x20, #WS_RESIZED]
    str wzr, [x20, #WS_RESIZED]
    str w9, [x19, #IS_RESIZED]
    ldp s0, s1, [x20, #WS_MX]
    str s0, [x19, #IS_MX]
    str s1, [x19, #IS_MY]
    str wzr, [x19, #116]
    str xzr, [x19, #120]
    mov x0, x21
    bl _objc_autoreleasePoolPop
    LEAVE

; win_button_mask(): bit of the button in event x25 of type x26 -> w0. For _win_poll only.
.p2align 2
win_button_mask:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, #1
    cmp x26, #2
    b.ls 1f
    mov w0, #2
    cmp x26, #4
    b.ls 1f
    mov x0, x25
    MSG "buttonNumber"
    mov w9, #2                          ; "other" buttons start at 2
    cmp w0, #2
    csel w9, w0, w9, gt
    mov w10, #31
    cmp w9, w10
    csel w9, w9, w10, lt
    mov w0, #1
    lsl w0, w0, w9
1:  ldp x29, x30, [sp], #16
    ret
