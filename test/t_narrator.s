; Test of narrator.s against test/narrator_ref.py, which writes the cases, works out the answers itself and compares:
;   sh test/narrator.sh
; Never speaks: the voice is a table of its own here, that of macOS only writes into a file. Needs the player's install.
.include "test.inc"
.include "parity.inc"
.include "ui.inc"
.set CAP, 20000
.set GU_SCALE, 28
.set GU_W, 32
.set GU_MX, 40
.set GU_NOW, 48
.set NI_SIZE, 96
.set HEARD, 1<<20
.zerofill __DATA,__bss,verts,CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,len,8,3
.zerofill __DATA,__bss,out,8,3
.zerofill __DATA,__bss,file,8,3             ; the cases
.zerofill __DATA,__bss,scene,8,3
.zerofill __DATA,__bss,own,16,3             ; narrator.s's own _nar_source
.zerofill __DATA,__bss,held,4,2             ; 1: from its next sentence on the voice goes on speaking: 2
.zerofill __DATA,__bss,heard_n,8,3          ; how many calls the voice had
.zerofill __DATA,__bss,heard_at,8,3
.zerofill __DATA,__bss,heard,HEARD,4        ; "kind volume text\n"
.zerofill __DATA,__bss,given,8,3            ; how much of it is written
.zerofill __DATA,__bss,seen,4,2
.zerofill __DATA,__bss,stack,SK_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.comm _view_pl,PL_SIZE,4
.comm _gm_cam,4,2
.comm _sv_hand,176,4
.comm _sv_vit,VT_SIZE,4
.comm _sv_open,4,2
.comm _sv_menu,4096,4
.comm _lvl_main,LVL_SIZE,4
.section __DATA,__const
.p2align 3
says: .quad _nar_say_chat, _nar_say_system_chat, _nar_say_system, _nar_say_now, _nar_clear, _nar_quit
voice: .quad vo_open, vo_say, vo_clear, vo_ready
.text

; ---- a voice that writes down what it is told, on the narrator's thread
vo_open:
    mov w0, #1
    ret
vo_ready:
    ADR x9, held
    ldar w9, [x9]
    cmp w9, #2
    cset w0, ne
    ret
vo_clear:
    CSTR x0, ""
    mov w1, #2
    fmov s0, wzr
vo_say:                             ; (cstr, w1 0 waits its turn 1 interrupts, s0 volume)
    ENTER 32
    mov w9, w1
    fcvt d0, s0
    stp x9, xzr, [sp]
    str d0, [sp, #8]
    str x0, [sp, #16]
    ADR x19, heard_at
    ldr x20, [x19]
    ADR x0, heard
    add x0, x0, x20
    mov x1, #HEARD
    sub x1, x1, x20
    CSTR x2, "V%d %.3f %s\n"
    bl _snprintf
    add x20, x20, w0, uxtw
    str x20, [x19]
    ADR x9, held
    ldar w10, [x9]
    cbz w10, 1f
    mov w10, #2
    stlr w10, [x9]
1:  ADR x9, heard_n
    ldr x10, [x9]
    add x10, x10, #1
    stlr x10, [x9]
    LEAVE

; ---- the screens of the cases: u64 which, u32 ms, u32 items, {title, usage, message} and flags, the items. A text is its place in
; the file, 0 none
ident:
    ADR x9, scene
    ldr x9, [x9]
    mov x0, #0
    mov w1, #0
    cbz x9, 1f
    ldr x0, [x9]
    ldr w1, [x9, #8]
1:  ret
gather:
    ENTER
    ADR x19, scene
    ldr x19, [x19]
    ADR x20, file
    ldr x20, [x20]
    ldr w21, [x19, #12]
    GOT x9, _nar_nitems
    str w21, [x9]
    GOT x0, _nar_info
    add x1, x19, #16
    mov x2, #32
    bl _memcpy
    GOT x0, _nar_info
    mov w1, #3
    bl reloc
    GOT x0, _nar_items
    add x1, x19, #48
    mov w9, #NI_SIZE
    umull x2, w21, w9
    bl _memcpy
    GOT x22, _nar_items
1:  cbz w21, 9f
    add x0, x22, #48
    mov w1, #4
    bl reloc
    add x22, x22, #NI_SIZE
    sub w21, w21, #1
    b 1b
9:  LEAVE
; reloc(u64[], w1 how many), x20 the file
reloc:
1:  cbz w1, 2f
    ldr x9, [x0]
    add x10, x9, x20
    cmp x9, #0
    csel x9, xzr, x10, eq
    str x9, [x0], #8
    sub w1, w1, #1
    b 1b
2:  ret

; txt(u32 *at) -> x0 cstr or 0. Leaf
txt:
    ldr w9, [x0]
    ADR x10, file
    ldr x10, [x10]
    add x0, x10, x9
    cmp w9, #0
    csel x0, xzr, x0, eq
    ret
; mouse_at(u32[5]): ms, the mouse and the size of the window, in GUI pixels
mouse_at:
    ldp w9, w10, [x0]
    ldp w11, w12, [x0, #8]
    ldr w13, [x0, #16]
    ADR x14, _gui
    MOV32 w15, 1000000
    umull x9, w9, w15
    str x9, [x14, #GU_NOW]
    stp w10, w11, [x14, #GU_MX]
    stp w12, w13, [x14, #GU_W]
    ret
act:                                ; the screens' actions: none is taken
    mov x0, #0
    ret

.globl _main
.p2align 2
_main:
    ENTER 32
    mov w27, w0                     ; with an argument: the voice of macOS
    bl _assets_open
    cbz w0, 1f
    CSTR x0, "SKIP: no Minecraft install"
    bl _puts
    b 99f
1:  CSTR x0, "build/t_narrator/cases.bin"
    ADR x1, len
    bl _rt_read_file
    mov x19, x0
    cbnz x0, 11f
    CSTR x0, "SKIP: python3 test/narrator_ref.py make"
    bl _puts
    b 99f
11: ADR x9, file
    str x19, [x9]
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    CSTR x0, "build/t_narrator/out.txt"
    CSTR x1, "wb"
    bl _fopen
    ADR x9, out
    str x0, [x9]
    mov x0, #0
    mov w1, #854
    mov w2, #480
    bl _gfx_init
    bl _gui_open
    bl _recipe_init
    bl _text_open
    bl _ui_open
    ADR x9, _ui
    ADR x10, act
    str x10, [x9, #UI_ACTION]
    ADR x10, iv
    str x10, [x9, #UI_INV]
    ADR x10, _sv_vit
    str x10, [x9, #UI_VIT]
    GOT x9, _nar_source
    ldp x10, x11, [x9]
    ADR x12, own
    stp x10, x11, [x12]
    cmp w27, #1
    b.hi speak
    mov w0, #0
    CKCALL _nar_init
    ldp w9, w10, [x19]              ; the operations start there, and end there
    add x20, x19, x10
    add x19, x19, x9
    mov w28, #0
next:
    cmp x19, x20
    b.hs 90f
    ldp w9, w10, [x19], #8          ; what, how many bytes follow
    mov x21, x19
    add x19, x19, x10
    add w28, w28, #1
    cmp w9, #19
    b.hi 80f
    adr x10, 3f
    ldrsw x11, [x10, w9, uxtw #2]
    add x10, x10, x11
    br x10
3:  .long 80f-3b, op_scene-3b, op_frame-3b, op_tell-3b, op_opt-3b, op_say-3b, op_line-3b, op_dec-3b, op_type-3b
    .long op_drain-3b, op_hold-3b, op_mode-3b, op_real-3b, op_show-3b, op_draw-3b, op_key-3b, op_mouse-3b, op_poke-3b, op_book-3b
    .long op_entry-3b
80: mov x0, #0
    CHECK "a known kind of case", x28
90: ADR x9, out
    ldr x0, [x9]
    bl _fclose
    CSTR x0, "narrator"
    bl _t_done
    b 100f
99: mov w0, #0
100:
main_end:
    LEAVE

; after an operation: "@ number", what is new in the log, what the voice heard
done:
    ADR x9, out
    ldr x0, [x9]
    str x28, [sp]
    CSTR x1, "@%lld\n"
    bl _fprintf
    GOT x9, _nar_total
    ldr w22, [x9]
    ADR x9, seen
    ldr w23, [x9]
    str w22, [x9]
    bl _nar_count
    mov w24, w0
    sub w25, w22, w23               ; new ones: the last of the log
    cmp w25, w24
    csel w25, w25, w24, ls
    sub w25, w24, w25
1:  cmp w25, w24
    b.hs 2f
    mov w0, w25
    bl _nar_recent
    cmp x0, #0
    CSTR x9, "(none)"
    csel x0, x9, x0, eq
    str x0, [sp]
    ADR x9, out
    ldr x0, [x9]
    CSTR x1, "S%s\n"
    bl _fprintf
    add w25, w25, #1
    b 1b
2:  ADR x9, given
    ldr x22, [x9]
    ADR x10, heard_n
    ldar x10, [x10]
    ADR x10, heard_at
    ldr x23, [x10]
    str x23, [x9]
    ADR x0, heard
    add x0, x0, x22
    mov x1, #1
    sub x2, x23, x22
    ADR x9, out
    ldr x3, [x9]
    bl _fwrite
    ADR x9, out
    ldr x0, [x9]
    bl _fflush
    b next

op_scene:                           ; the screen that is open from now on; nothing: none
    ldr x9, [x21]
    cmp x9, #0
    csel x9, xzr, x21, eq
    ADR x10, scene
    str x9, [x10]
    GOT x9, _nar_source
    ADR x10, ident
    ADR x11, gather
    stp x10, x11, [x9]
    b done
op_frame:                           ; u32[5] as mouse_at has them
    mov x0, x21
    bl mouse_at
    mov w0, #5
    b tell
op_tell:                            ; u32[5], NQ_*, x1, x2
    mov x0, x21
    bl mouse_at
    ldp w0, w1, [x21, #20]
    ldr w2, [x21, #28]
tell:
    GOT x16, _ui_nar
    ldr x16, [x16]
    bl _ck_call
    b done
op_opt:                             ; name, 1 = f64, the value (8), 1 = the narrator hears of it
    mov x0, x21
    bl txt
    bl _opt_find
    mov w22, w0
    ADR x9, _ui
    ldr x0, [x9, #UI_OPT]
    mov w1, w22
    ldr x2, [x21, #8]
    ldr w9, [x21, #4]
    cbz w9, 1f
    fmov d0, x2
    bl _opt_set_d
    b 2f
1:  bl _opt_set_i
2:  ldr w9, [x21, #16]
    cbz w9, done
    mov w0, w22
    CKCALL _nar_option
    b done
op_say:                             ; which, text
    ldr w22, [x21]
    add x0, x21, #4
    bl txt
    ADR x9, says
    ldr x16, [x9, w22, uxtw #3]
    bl _ck_call
    b done
op_line:                            ; 0 chat 1 above the hotbar, text, flags, _nar_next
    ldr w9, [x21, #12]
    GOT x10, _nar_next
    str w9, [x10]
    add x0, x21, #4
    bl txt
    mov x1, x0
    ldr w0, [x21]
    ldr w2, [x21, #8]
    b tell
op_dec:                             ; type, sender, target, content
    add x0, x21, #4
    bl txt
    mov x22, x0
    add x0, x21, #8
    bl txt
    mov x23, x0
    add x0, x21, #12
    bl txt
    mov x3, x0
    mov x2, x23
    mov x1, x22
    ldr w0, [x21]
    GOT x16, _nar_dec
    ldr x16, [x16]
    bl _ck_call
    b done
op_type:                            ; type, key, parameters
    add x0, x21, #4
    bl txt
    mov x1, x0
    ldr w0, [x21]
    ldr w2, [x21, #8]
    GOT x16, _nar_type
    ldr x16, [x16]
    bl _ck_call
    b done
op_entry:                           ; type, its name, the bytes a server sent and how many, or 0 0
    add x0, x21, #4
    bl txt
    mov x22, x0
    sub sp, sp, #64
    ldr w2, [x21, #12]
    cbz w2, 1f
    add x0, x21, #8
    bl txt
    mov x1, x0
    mov x0, sp
    ldr w2, [x21, #12]
    bl _nbtr_root
    CHECK "what the server sent can be read", x28
1:  ldr w0, [x21]
    mov x1, x22
    ldr w2, [x21, #12]
    cmp w2, #0
    cset w2, ne
    mov x3, sp
    GOT x16, _nar_entry
    ldr x16, [x16]
    bl _ck_call
    add sp, sp, #64
    b done
op_drain:                           ; until the voice had so many calls, three seconds at most; and no more than those
    ldr w22, [x21]
    mov w23, #3000
1:  ADR x9, heard_n
    ldar x9, [x9]
    cmp x9, x22
    b.hs 2f
    mov w0, #1000
    bl _usleep
    subs w23, w23, #1
    b.ne 1b
2:  b done
op_hold:
    ldr w9, [x21]
    ADR x10, held
    stlr w9, [x10]
    b done
op_mode:                            ; _nar_init(w0), with the voice of this test
    GOT x0, _nar_voice
    ADR x1, voice
    ldp q0, q1, [x1]
    ldr w9, [x21, #4]
    cbz w9, 1f
    stp q0, q1, [x0]
1:  ldr w0, [x21]
    CKCALL _nar_init
    b done
op_real:                            ; the screens of screens.s
    GOT x9, _nar_source
    ADR x10, own
    ldp x10, x11, [x10]
    stp x10, x11, [x9]
    b done
op_show:                            ; SC_*, 1 = alone
    ldp w0, w9, [x21]
    cbz w9, 1f
    bl _ui_only
    b done
1:  bl _ui_show
    b done
op_draw:                            ; u32[5]: a whole frame
    ldp w5, w6, [x21, #4]
    ldp w2, w3, [x21, #12]
    ldr w9, [x21]
    MOV32 w10, 1000000
    umull x7, w9, w10
    ADR x0, verts
    mov w1, #CAP
    lsl w2, w2, #1
    lsl w3, w3, #1
    lsl w5, w5, #1
    lsl w6, w6, #1
    mov w4, #2
    bl _gui_begin
    bl _ui_draw
    bl _gui_end
    b done
op_key:                             ; key, modifiers
    ldp w0, w1, [x21]
    bl _ui_key
    b done
op_mouse:                           ; button, down, x, y in GUI pixels
    ldp w0, w1, [x21]
    ldp w3, w4, [x21, #8]
    lsl w3, w3, #1
    lsl w4, w4, #1
    mov w2, #0
    bl _ui_mouse
    b done
op_poke:                            ; place in _ui, how many (4 or 8; 9 a list of the file, whose texts are given), value
    ADR x9, _ui
    ldr w10, [x21]
    add x9, x9, x10
    ldr w10, [x21, #4]
    ldr x11, [x21, #8]
    cmp w10, #4
    b.ne 1f
    str w11, [x9]
    b done
1:  ADR x12, file
    ldr x12, [x12]
    cmp x11, #0
    add x12, x12, x11
    csel x11, xzr, x12, eq
    str x11, [x9]
    cmp w10, #9
    b.ne done
    ldp w22, w23, [x21, #16]        ; so many texts to make pointers of: their places follow
    ADR x20, file                   ; (x20 comes back below)
    ldr x20, [x20]
    add x24, x21, #24
2:  cbz w22, 3f
    ldr w9, [x24], #4
    add x0, x20, x9
    mov w1, #1
    bl reloc
    sub w22, w22, #1
    b 2b
3:  ldr w9, [x20, #4]
    add x20, x20, x9
    b done
op_book:                            ; a new book and quill is opened
    CSTR x0, "minecraft:writable_book"
    bl _item_find
    ADR x9, stack
    str w0, [x9, #SK_ITEM]
    mov w10, #1
    str w10, [x9, #SK_COUNT]
    mov x0, x9
    mov w1, #0
    bl _ui_book_use
    b done
; the voice of macOS writes a sentence into a file and is not heard
speak:
    CLS x0, NSString
    CSTR x2, "build/t_narrator/speech.aiff"
    MSG "stringWithUTF8String:"
    mov x2, x0
    CLS x0, NSURL
    MSG "fileURLWithPath:"
    bl _objc_retain
    GOT x9, _nar_url
    str x0, [x9]
    mov w0, #2
    CKCALL _nar_init
    CSTR x0, "narrator"
    bl _opt_find
    mov w1, w0
    ADR x9, _ui
    ldr x0, [x9, #UI_OPT]
    mov w2, #1
    bl _opt_set_i
    CSTR x0, "Options. Use the Tab key to navigate."
    CKCALL _nar_say_chat
    bl _nar_active
    CHECK "macOS has a voice", xzr
    MOV32 w0, 1500000               ; far less than it would take to say
    bl _usleep
    CSTR x0, "Done."                ; interrupts
    CKCALL _nar_say_now
    MOV32 w0, 500000
    bl _usleep
    CKCALL _nar_quit
    CSTR x0, "the voice"
    bl _t_done
    b main_end
