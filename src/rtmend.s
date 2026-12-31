; What the game does when the GPU gives up a frame. docs/RAYTRACING.md, When the GPU hangs.
;
; macOS ends a program's work that seems to hang ("Caused GPU Hang Error"). One such frame is gone and the next ones come. But of a
; program that hangs again soon it takes nothing more ("Ignored (for causing prior/excessive GPU errors)"): it draws no picture from then
; on, although every call goes on as if. So:
;   after a hang of our own    rays pause: 10 s, the second time 60 s, the third time until the game is started again. Ten minutes
;                              without one, and it counts from the start
;   after a frame lost otherwise   mostly by the hang of another program: what rays meet is thrown away at once and built anew, rays stay. That
;                              frame may have left it half built, and one that met such a thing read where nothing is ("GPU Address
;                              Fault"). Seen six times, each time just after a lost frame. A fault without one counts as a hang
;   after an ignored frame     another command queue, and rays pause for 60 s. If that one is ignored as well: rays stay off, another
;                              queue every second, and a notice of macOS's own, as nothing of ours is seen
; The chat says each of these. Seen once with a real case: the old queue was turned down for as long as we looked, 12 tries in 8 s, and
; another queue was taken each time, at once.
;
; The pause. All pipelines that draw the world are for the picture with rays, RGBA16Float (_gfx_world_format), and stay so. While rays pause
; the game draws its world as without them, but into a picture of that format, _mend_begin, and _mend_end puts it on the screen before the
; HUD. Nothing of ours is computed then. What rays meet is thrown away and built again afterwards: a frame that was given up may have
; left it half built.
;
; Without MCASM_RT only the part about ignored frames is ever reached. Main thread.
.include "macros.inc"

.set SLOTS, 3                       ; NUM_SLOTS of gfx.s: the frame looked at was given to the GPU three frames ago
.set PF_HDR, 115                    ; as rthw.s
.set AGAIN, 10                      ; that many frames at least before rays come back: none of theirs is on its way then

.set M_UNTIL, 0                     ; u64 when the pause ends, in ns. 0 none, all bits: it does not
.set M_OWNAT, 8                     ; u64 when the last hang was
.set M_QTIME, 16                    ; u64 when the last queue was made
.set M_OFFAT, 24                    ; u32 _gfx_submits when the pause began: older frames had rays
.set M_OWN, 28                      ; u32 hangs so far
.set M_QAT, 32                      ; u32 _gfx_submits when the last queue was made: older frames were in the one before
.set M_QUEUES, 36                   ; u32 queues made since a frame came out right
.set M_TOLD, 40                     ; u32 1 = the notice was shown
.set M_PIPE, 48                     ; puts the picture on the screen
.set M_PIC, 56                      ; the picture while rays pause, its size
.set M_W, 64
.set M_H, 68
.set M_THEIRS, 72                   ; what the frame draws into otherwise
.set M_UNIT, 80                     ; u64 ns: the first pause
.set M_FAULTS, 88                   ; the test build: what is left of MCASM_GPU_FAULT; 1 = read; the queues when an `i` began, and 1 = one is on
.set M_READ, 96
.set M_FROM, 100
.set M_ON, 104
.set M_MADE, 108                    ; u32 queues made at all
.set M_FRESH, 112                   ; u32 _gfx_submits when what rays meet was last thrown away for a lost frame
.set M_SIZE, 120
.zerofill __DATA,__bss,md,M_SIZE,3

.comm _mend_calm, 4, 2              ; u32 1 = rays pause: this frame is drawn without them
.comm _hr_live, 4, 2                ; rthw.s: it has begun, whether rays are on or not
.comm _hr_on, 4, 2
.comm _hr_self, 4, 2
.comm _hr_library, 8, 3
.comm _gfx_submits, 4, 2

; _mend_look(x0 command buffer): a frame that has ended, before the next one begins
FN _mend_look
    ENTER
    ADR x28, md
    mov x19, x0
    ADR x9, _gfx_submits
    ldr w9, [x9]
    sub w20, w9, #SLOTS             ; its number
    MSG "status"
    mov w21, #0
    cmp x0, #5                      ; error
    b.ne 1f
    mov x0, x19
    MSG "error"
    bl kind
    mov w21, w0
1:
.ifdef HARNESS
    bl fault
    mov w21, w0
.endif
    cbz w21, 2f
    cmp w21, #1
    b.eq 3f
    cmp w21, #2
    b.eq 4f
    ldr w9, [x28, #M_FRESH]
    subs w9, w20, w9
    b.mi 5f                         ; it was on its way with a lost one that was looked at before
    cmp w21, #4
    b.eq 3f
    bl lost
    b 5f
2:  ldr w9, [x28, #M_QUEUES]        ; it came out right
    cbz w9, 5f
    ldr w9, [x28, #M_QAT]
    subs w9, w20, w9
    b.mi 5f
    str wzr, [x28, #M_QUEUES]
    b 5f
3:  bl own
    b 5f
4:  bl turned_down
5:  bl turn
    LEAVE

; kind(x0 NSError*) -> w0 1: a hang of our own, 2: ignored, 4: it read where nothing is, 3: anything else, as the hang of another program. The text has the driver's own
; names for them in brackets, in every language
.p2align 2
kind:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cbz x0, 1f
    MSG "localizedDescription"
    cbz x0, 1f
    MSG "UTF8String"
1:  ldp x29, x30, [sp], #16
; kind_of(x0 that text or NULL) -> w0 as kind
kind_of:
    ENTER
    mov w19, #3
    cbz x0, 9f
    mov x20, x0
    CSTR x1, "ErrorHang"
    bl _strstr
    cbnz x0, 1f
    mov x0, x20
    CSTR x1, "ErrorTimeout"
    bl _strstr
    cbnz x0, 1f
    mov x0, x20
    CSTR x1, "SubmissionsIgnored"
    bl _strstr
    cbz x0, 2f
    mov w19, #2
    b 9f
2:  mov x0, x20
    CSTR x1, "ErrorPageFault"
    bl _strstr
    cbz x0, 9f
    mov w19, #4
    b 9f
1:  mov w19, #1
9:  mov w0, w19
    LEAVE

; pause(x0 ns or all bits): at least that long from now. x28 = md
.p2align 2
pause:
    ENTER
    mov x19, x0
    bl _rt_time_ns
    adds x9, x0, x19
    csinv x9, x9, xzr, cc           ; for good
    ldr x10, [x28, #M_UNTIL]
    cbnz x10, 1f
    ADR x11, _gfx_submits
    ldr w11, [x11]
    str w11, [x28, #M_OFFAT]
1:  cmp x9, x10
    csel x9, x9, x10, hs
    str x9, [x28, #M_UNTIL]
    LEAVE

; unit() -> x0 ns: the first pause. x28 = md
.p2align 2
unit:
    ldr x0, [x28, #M_UNIT]
    cbnz x0, 1f
    MOV64 x0, 10000000000
1:  ret

; own(): frame w20 has hung. x28 = md
.p2align 2
own:
    ENTER
    ADR x9, _hr_live
    ldr w9, [x9]
    cbz w9, 9f
    ldr x9, [x28, #M_UNTIL]
    cbz x9, 1f
    ldr w9, [x28, #M_OFFAT]
    subs w9, w20, w9
    b.mi 9f                         ; one of those that were on their way with the first
    bl unit                         ; and that was without rays
    bl pause
    b 9f
1:  bl _rt_time_ns
    mov x21, x0
    ldr x9, [x28, #M_OWNAT]
    sub x9, x21, x9
    MOV64 x10, 600000000000         ; ten minutes
    ldr w22, [x28, #M_OWN]
    cmp x9, x10
    csel w22, w22, wzr, ls
    add w22, w22, #1
    str w22, [x28, #M_OWN]
    str x21, [x28, #M_OWNAT]
    bl unit
    cmp w22, #2
    b.hi 3f
    b.eq 2f
    bl pause
    CSTR x0, "The graphics chip got stuck. Ray tracing pauses for 10 seconds."
    bl say
    b 9f
2:  mov x9, #6
    mul x0, x0, x9
    bl pause
    CSTR x0, "The graphics chip got stuck again. Ray tracing pauses for a minute."
    bl say
    b 9f
3:  mov x0, #-1
    bl pause
    CSTR x0, "The graphics chip keeps getting stuck. Ray tracing stays off until you start the game again."
    bl say
9:  LEAVE

; lost(): a frame was given up for something rays did not do. What it was building may be half made. x28 = md
.p2align 2
lost:
    ENTER
    ADR x9, _hr_live
    ldr w9, [x9]
    cbz w9, 9f
    ldr x9, [x28, #M_UNTIL]
    cbnz x9, 9f                     ; the end of the pause does it
    GOT x16, _gfx_drain
    blr x16
    GOT x16, _hr_forget
    blr x16
    ADR x9, _gfx_submits
    ldr w9, [x9]
    str w9, [x28, #M_FRESH]
9:  LEAVE

; turned_down(): macOS has not taken frame w20. x28 = md
.p2align 2
turned_down:
    ENTER
    ldr w21, [x28, #M_QUEUES]
    ldr w9, [x28, #M_MADE]
    cbz w9, 1f
    ldr w9, [x28, #M_QAT]
    subs w9, w20, w9
    b.mi 9f                         ; that was still the queue before
1:  bl _rt_time_ns
    mov x22, x0
    cbz w21, 2f
    ldr x9, [x28, #M_QTIME]
    sub x9, x22, x9
    MOV64 x10, 1000000000
    cmp x9, x10
    b.lo 9f                         ; not one a frame
2:  GOT x16, _gfx_new_queue
    blr x16
    cbz x0, 9f
    mov x23, x1                     ; the window's layer or NULL
    str x22, [x28, #M_QTIME]
    ADR x9, _gfx_submits
    ldr w9, [x9]
    str w9, [x28, #M_QAT]
    add w21, w21, #1
    str w21, [x28, #M_QUEUES]
    ldr w9, [x28, #M_MADE]
    add w9, w9, #1
    str w9, [x28, #M_MADE]
    ADR x9, _hr_live
    ldr w24, [x9]
    cbz w24, 4f
    GOT x16, _hr_queue
    blr x16
    cmp w21, #1
    b.hi 3f
    bl unit
    mov x9, #6
    mul x0, x0, x9
    bl pause
    CSTR x0, "macOS turned down the game's pictures. Ray tracing pauses for a minute."
    bl say
    b 9f
3:  cmp w21, #2
    b.ne 4f
    mov x0, #-1
    bl pause
    CSTR x0, "macOS keeps turning down the game's pictures. Ray tracing stays off until you start the game again."
    bl say
4:  cmp w21, #3
    b.lo 9f
    ldr w9, [x28, #M_TOLD]
    cbnz w9, 9f
    mov w9, #1
    str w9, [x28, #M_TOLD]
    mov x0, x23
    bl notice
9:  LEAVE

; turn(): rays off or on again, as it is time for. x28 = md
.p2align 2
turn:
    ENTER
    ADR x9, _hr_live
    ldr w9, [x9]
    cbz w9, 9f
    ldr x19, [x28, #M_UNTIL]
    cbz x19, 9f
    ADR x20, _mend_calm
    ldr w9, [x20]
    cbnz w9, 1f
    mov w9, #1
    str w9, [x20]
    ADR x9, _hr_on
    str wzr, [x9]
    b 8f
1:  bl _rt_time_ns
    cmp x0, x19
    b.lo 8f
    ldr w9, [x28, #M_QUEUES]        ; and pictures do come
    cbnz w9, 8f
    ADR x9, _gfx_submits
    ldr w9, [x9]
    ldr w10, [x28, #M_OFFAT]
    sub w9, w9, w10
    cmp w9, #AGAIN
    b.lo 8f
    GOT x16, _hr_forget
    blr x16
    str xzr, [x28, #M_UNTIL]
    str wzr, [x20]
    ADR x9, _hr_on
    mov w10, #1
    str w10, [x9]
    ldr x0, [x28, #M_PIC]
    str xzr, [x28, #M_PIC]
    str xzr, [x28, #M_W]
    bl _objc_release
    CSTR x0, "Ray tracing is on again."
    bl say
    b 9f
8:  GOT x16, _hr_rest
    blr x16
9:  LEAVE

; say(x0 cstr): in the chat and in the log
.p2align 2
say:
    ENTER
    mov x19, x0
    bl _rt_log
    CSTR x0, "\n"
    bl _rt_log
    mov x0, x19
    MOV32 w1, 0xffffff
    GOT x16, _gc_chat
    blr x16
    LEAVE

; notice(x0 the window's layer or NULL): macOS shows it, for we cannot. The game goes on, and nothing waits for an answer
.p2align 2
notice:
    ENTER
    mov x19, x0
    CSTR x0, "macOS takes no more pictures of this game: quit and start it again\n"
    bl _rt_log
    cbz x19, 9f                     ; no window: a test
    CLS x0, NSString
    CSTR x2, "The game cannot draw any more"
    MSG "stringWithUTF8String:"
    mov x20, x0
    CLS x0, NSString
    CSTR x2, "The graphics chip got stuck several times, and now macOS turns down every picture of the game. The game still runs. Press Command-Q to save your world and quit, then start it again."
    MSG "stringWithUTF8String:"
    mov x5, x0
    mov x4, x20
    movi d0, #0                     ; it stays
    mov x0, #2                      ; caution
    mov x1, #0
    mov x2, #0
    mov x3, #0
    mov x6, #0
    bl _CFUserNotificationDisplayNotice
9:  LEAVE

; _mend_begin(x0 the pass's colour attachment): while _mend_calm, before the frame begins: into a picture of the world's format
FN _mend_begin
    ENTER 16
    ADR x28, md
    mov x19, x0
    MSG "texture"
    str x0, [x28, #M_THEIRS]
    mov x20, x0
    MSG "width"
    mov w21, w0
    mov x0, x20
    MSG "height"
    mov w22, w0
    ldp w9, w10, [x28, #M_W]
    cmp w9, w21
    ccmp w10, w22, #0, eq
    b.eq 1f
    stp w21, w22, [x28, #M_W]
    ldr x0, [x28, #M_PIC]
    str xzr, [x28, #M_PIC]
    bl _objc_release                ; command buffers hold what they draw
    CLS x0, MTLTextureDescriptor
    mov x2, #PF_HDR
    mov x3, x21
    mov x4, x22
    mov w5, #0
    MSG "texture2DDescriptorWithPixelFormat:width:height:mipmapped:"
    mov x23, x0
    mov x2, #2                      ; private
    MSG "setStorageMode:"
    mov x0, x23
    mov x2, #5                      ; read, target
    MSG "setUsage:"
    mov x0, x20
    MSG "device"
    mov x2, x23
    MSG "newTextureWithDescriptor:"
    str x0, [x28, #M_PIC]
    CSTR x9, "no memory for the picture without rays"
    cbz x0, 8f
1:  mov x0, x19
    ldr x2, [x28, #M_PIC]
    MSG "setTexture:"
    ldr x9, [x28, #M_PIPE]
    cbnz x9, 9f
    CLS x0, MTLRenderPipelineDescriptor
    MSG "new"
    mov x21, x0
    CSTR x0, "post_vs"
    bl function
    mov x22, x0
    mov x2, x0
    mov x0, x21
    MSG "setVertexFunction:"
    mov x0, x22
    bl _objc_release
    CSTR x0, "blit_fs"
    bl function
    mov x22, x0
    mov x2, x0
    mov x0, x21
    MSG "setFragmentFunction:"
    mov x0, x22
    bl _objc_release
    mov x0, x21
    mov x2, #252                    ; Depth32Float
    MSG "setDepthAttachmentPixelFormat:"
    mov x0, x21
    MSG "colorAttachments"
    mov x2, #0
    MSG "objectAtIndexedSubscript:"
    mov x2, #80                     ; BGRA8Unorm
    MSG "setPixelFormat:"
    mov x0, x20
    MSG "device"
    mov x2, x21
    str xzr, [sp]
    mov x3, sp
    MSG "newRenderPipelineStateWithDescriptor:error:"
    str x0, [x28, #M_PIPE]
    mov x22, x0
    mov x0, x21
    bl _objc_release
    CSTR x9, "no pipeline for the picture without rays"
    cbz x22, 8f
9:  LEAVE
8:  mov x0, x9
    bl _rt_panic

; function(cstr) -> function of the shaders of rthw.s, retained
.p2align 2
function:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x2, x0
    CLS x0, NSString
    MSG "stringWithUTF8String:"
    mov x2, x0
    ADR x9, _hr_library
    ldr x0, [x9]
    MSG "newFunctionWithName:"
    ldp x29, x30, [sp], #16
    ret

; _mend_end(x0 render encoder, x1 command buffer, x2 pass descriptor, x3 its colour attachment) -> x0 the encoder that goes on, on the frame's
; own picture: the world is in it
FN _mend_end
    ENTER
    ADR x28, md
    mov x19, x1
    mov x20, x2
    mov x21, x3
    MSG "endEncoding"
    mov x0, x21
    ldr x2, [x28, #M_THEIRS]
    MSG "setTexture:"
    mov x0, x19
    mov x2, x20
    MSG "renderCommandEncoderWithDescriptor:"
    mov x22, x0
    ldr x2, [x28, #M_PIPE]
    MSG "setRenderPipelineState:"
    mov x0, x22
    ldr x2, [x28, #M_PIC]
    mov x3, #6
    MSG "setFragmentTexture:atIndex:"
    mov x0, x22
    mov x2, #3
    mov x3, #0
    mov x4, #3
    MSG "drawPrimitives:vertexStart:vertexCount:"
    ADR x9, _hr_self                ; the next frame's beings come without the player's own body
    str wzr, [x9]
    mov x0, x22
    LEAVE

.ifdef HARNESS
; fault() -> w0: w21, how frame w20 has ended, or as MCASM_GPU_FAULT has it instead: N and a letter, one after the other. 200h: the first frame
; from the 200th on that is looked at has hung. 200v: it was the victim of another. 200p: it read where nothing is. The driver's own texts are read for each. 200i3: from there on all are ignored until three queues have been made. No comma or other
; mark is asked for, but a digit after an i: 200h,600h,900i1. MCASM_GPU_PAUSE: the first pause in ms. x28 = md
.p2align 2
fault:
    ENTER
    ldr w9, [x28, #M_READ]
    cbnz w9, 1f
    mov w9, #1
    str w9, [x28, #M_READ]
    CSTR x0, "MCASM_GPU_FAULT"
    bl _getenv
    str x0, [x28, #M_FAULTS]
    CSTR x0, "MCASM_GPU_PAUSE"
    bl _getenv
    cbz x0, 1f
    bl _atoi
    mov w9, #0x4240                 ; 1000000
    movk w9, #0xf, lsl #16
    umull x9, w0, w9
    str x9, [x28, #M_UNIT]
1:  ldr x22, [x28, #M_FAULTS]
    cbz x22, 9f
2:  ldrb w9, [x22]                  ; to the next number
    cbz w9, 8f
    sub w9, w9, #'0'
    cmp w9, #9
    b.ls 3f
    add x22, x22, #1
    b 2b
3:  mov w23, #0
4:  ldrb w9, [x22]
    sub w10, w9, #'0'
    cmp w10, #9
    b.hi 5f
    mov w11, #10
    madd w23, w23, w11, w10
    add x22, x22, #1
    b 4b
5:  cmp w20, w23
    b.lt 9f
    cmp w9, #'i'
    b.eq 6f
    CSTR x0, "Caused GPU Hang Error (00000003:kIOGPUCommandBufferCallbackErrorHang)"
    CSTR x1, "Discarded (victim of GPU error/recovery) (00000005:kIOGPUCommandBufferCallbackErrorInnocentVictim)"
    cmp w9, #'v'
    csel x0, x1, x0, eq
    CSTR x1, "Caused GPU Address Fault Error (0000000b:kIOGPUCommandBufferCallbackErrorPageFault)"
    cmp w9, #'p'
    csel x0, x1, x0, eq
    bl kind_of
    mov w21, w0
    add x22, x22, #1
    str x22, [x28, #M_FAULTS]
    b 9f
6:  ldrb w24, [x22, #1]
    sub w24, w24, #'0'
    ldr w10, [x28, #M_MADE]
    ldr w9, [x28, #M_ON]
    cbnz w9, 7f
    mov w9, #1
    str w9, [x28, #M_ON]
    str w10, [x28, #M_FROM]
7:  ldr w9, [x28, #M_FROM]
    sub w10, w10, w9
    cmp w10, w24
    b.hs 71f
    CSTR x0, "Execution of the command buffer was aborted due to an error during execution. Ignored (for causing prior/excessive GPU errors) (00000004:kIOGPUCommandBufferCallbackErrorSubmissionsIgnored)"
    bl kind_of
    mov w21, w0
    b 9f
71: add x22, x22, #2
    str x22, [x28, #M_FAULTS]
    str wzr, [x28, #M_ON]
    b 9f
8:  str xzr, [x28, #M_FAULTS]
9:  mov w0, w21
    LEAVE
.endif
