; The narrator: reads chat, messages of the game and the open screen aloud with macOS's own voice. After Horizon's
; horizon-narrator (lib.rs, speech.rs, speech/mac.rs, screen.rs), screen_narrator.rs and game/interface/narrator.rs.
; Off until the player turns it on: in the options, or with Command and B.
;
; Main thread, but for the voice, which has a thread of its own from the first time it is needed:
;   _nar_init(w0 mode)      0: everything but the sound; 1: the voice of macOS (0 in test builds); 2: _nar_voice, for tests
;   _nar_quit()             before the program ends: the voice stops
;   _nar_option(w0 index)   after an option changed: the narrator's own says so, any other does nothing
;   _nar_say_chat, _nar_say_system_chat, _nar_say_system (cstr)    after what is being said, if the option wants that kind
;   _nar_say_now(cstr)      system: at once, whatever is being said stops
;   _nar_active() -> w0     0 when macOS gave no voice
;   _nar_clear()            says nothing more of what waits
;   _nar_recent(w0 i) -> cstr or 0, _nar_count() -> w0             the last 32 things asked for, oldest first
; Behind pointers, 0 without this file:
;   _ui_nar(w0 NQ_*, x1, x2)                 screens.s tells what happens there
;   _nar_dec(w0 chat type, x1 sender, x2 target, x3 content)       play.s, before a player's message goes to the chat
;   _nar_type(w0 id, cstr key, w2 parameters)                      the "narration" half of a chat type, as _play_chat_type
;   _nar_entry(w0 id, x1 name, w2 1 = sent, x3 NV*)                the same, looked up: remote.s, with what _net_reg_entry gave
; _nar_next, u32: what the next line of _ui_action or _ui_chat is: 0 as usual, 1 said at once, 2 not said.
.include "macros.inc"
.include "contract.inc"
.include "ui.inc"
.include "toast.inc"

.set NQ_CHAT, 0                     ; cstr, w2 flags of _ui_chat
.set NQ_ACTION, 1                   ; cstr
.set NQ_KEY, 2                      ; w1 virtual key, w2 MOD_*
.set NQ_MOUSE, 3                    ; w1 button, w2 down: after the screen took it
.set NQ_SCROLL, 4
.set NQ_DRAWN, 5                    ; the end of a frame of the screens
.set NQ_MOVE, 6

.set RECENT, 32
.set MAX_PENDING, 32
.set K_SAY, 0                       ; what the thread is told
.set K_NOW, 1                       ; and the others: these throw away what waits
.set K_CLEAR, 2
.set K_STOP, 3
.set QE_TEXT, 0                     ; from malloc
.set QE_KIND, 8
.set QE_VOL, 12
.set QE_SIZE, 16
.set S_NONE, 0                      ; the thread
.set S_OPENING, 1
.set S_OPEN, 2
.set S_FAILED, 3
.set S_DONE, 4
.set ST_OFF, 0                      ; NarratorStatus
.set ST_ALL, 1
.set ST_CHAT, 2
.set ST_SYSTEM, 3
.set VK_B, 11
.set MOD_CMD, 2
.set OPTS, 5                        ; options asked for
.set LINECAP, 8192
.set TYPES, 256                     ; kinds of chat
.set KEYCAP, 64
.set NV_CAP, 64                     ; room for an NV, an NI and a JV of nbt.s and json.s
.set TAG_LIST, 9

; LDV r, s / STV r, s through x16
.macro LDN r, s
    adrp x16, \s@PAGE
    ldr \r, [x16, \s@PAGEOFF]
.endm
.macro STN r, s
    adrp x16, \s@PAGE
    str \r, [x16, \s@PAGEOFF]
.endm

.comm _ui_nar,8,3
.comm _nar_dec,8,3
.comm _nar_type,8,3
.comm _nar_entry,8,3
.comm _nar_next,4,2
.zerofill __DATA,__bss,n_mode,4,2
.zerofill __DATA,__bss,n_state,4,2          ; S_*, under the lock
.zerofill __DATA,__bss,n_waited,4,2
.zerofill __DATA,__bss,n_lock,64,4
.zerofill __DATA,__bss,n_wake,48,4          ; something waits
.zerofill __DATA,__bss,n_told,48,4          ; n_state changed
.zerofill __DATA,__bss,n_q,(MAX_PENDING+1)*QE_SIZE,3
.zerofill __DATA,__bss,n_qn,4,2
.zerofill __DATA,__bss,n_log,RECENT*8,3     ; a ring
.globl _nar_total
.zerofill __DATA,__common,_nar_total,4,2    ; how many ever
.zerofill __DATA,__bss,n_keys,TYPES*KEYCAP,3
.zerofill __DATA,__bss,n_types,TYPES*16,3   ; u32 there, u32 parameters, cstr key
.zerofill __DATA,__bss,n_line,LINECAP,3     ; a player's message as it is read aloud
.zerofill __DATA,__bss,n_lineset,4,2
.zerofill __DATA,__bss,n_tmp,LINECAP,3
.zerofill __DATA,__bss,v_synth,8,3          ; the thread's: NSSpeechSynthesizer
.zerofill __DATA,__bss,v_later,8,3          ; what replaces a sentence that is still stopping
.globl _nar_url
.zerofill __DATA,__common,_nar_url,8,3      ; tests: speech goes into this file (NSURL) and not to the speakers

.section __DATA,__data
.p2align 3
.globl _nar_voice
_nar_voice:                         ; on its own thread:
    .quad v_open                    ; () -> w0 1, or 0: no voice
    .quad v_say                     ; (cstr, w1 interrupt, s0 volume)
    .quad v_clear                   ; ()
    .quad v_ready                   ; () -> w0 1: the next one may come
n_ix: .long -1, -1, -1, -1, -1      ; places of the options, in the order of n_names
.set O_STATUS, 0
.set O_HOTKEY, 1
.set O_MASTER, 2
.set O_VOICE, 3
.set O_CHAT, 4
.section __DATA,__const
.p2align 3
n_names: .quad t_o0, t_o1, t_o2, t_o3, t_o4
n_status: .quad t_s0, t_s1, t_s2, t_s3
.section __TEXT,__cstring,cstring_literals
t_o0: .asciz "narrator"
t_o1: .asciz "narratorHotkey"
t_o2: .asciz "soundCategory_master"
t_o3: .asciz "soundCategory_voice"
t_o4: .asciz "chatVisibility"
t_s0: .asciz "options.narrator.off"
t_s1: .asciz "options.narrator.all"
t_s2: .asciz "options.narrator.chat"
t_s3: .asciz "options.narrator.system"

FN _nar_init
.ifdef HARNESS
    cmp w0, #1                      ; no test build ever speaks
    csel w0, wzr, w0, eq
.endif
    STN w0, n_mode
    ADR x9, _ui_nar
    ADR x10, nar_ui
    str x10, [x9]
    ADR x9, _nar_dec
    ADR x10, nar_dec
    str x10, [x9]
    ADR x9, _nar_type
    ADR x10, nar_type
    str x10, [x9]
    ADR x9, _nar_entry
    ADR x10, nar_entry
    str x10, [x9]
    ret

; ---------------------------------------------------------------- options

; opt(w0 O_*) -> x0 OPT* or 0 with flags of cmp x0, #0; w1 its place
opt:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ADR x9, n_ix
    add x9, x9, w0, uxtw #2
    ldr w1, [x9]
    tbz w1, #31, 1f
    str x9, [sp, #16]
    ADR x10, n_names
    ldr x0, [x10, w0, uxtw #3]
    bl _opt_find
    ldr x9, [sp, #16]
    str w0, [x9]
    mov w1, w0
1:  ADR x9, _ui
    ldr x0, [x9, #UI_OPT]
    cmp w1, #0                      ; not there: as if there were no options
    csel x0, xzr, x0, lt
    cmp x0, #0
    ldp x29, x30, [sp], #32
    ret
; opt_i(w0 O_*, w1 without options) -> w0
opt_i:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    bl opt
    b.eq 1f
    bl _opt_i
    b 2f
1:  ldr w0, [sp, #16]
2:  ldp x29, x30, [sp], #32
    ret
; status() -> w0 ST_*
status:
    stp x29, x30, [sp, #-16]!
    mov w0, #O_STATUS
    mov w1, #0
    bl opt_i
    and w0, w0, #3                  ; byId goes around
    ldp x29, x30, [sp], #16
    ret
; volume() -> s0 master times voice
volume:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    fmov d0, #1.0
    str d0, [sp, #16]
    mov w0, #O_MASTER
    bl opt
    b.eq 1f
    bl _opt_d
    str d0, [sp, #16]
    mov w0, #O_VOICE
    bl opt
    b.eq 1f
    bl _opt_d
    ldr d1, [sp, #16]
    fcvt s0, d0
    fcvt s1, d1
    fmul s0, s0, s1
    b 2f
1:  ldr d0, [sp, #16]
    fcvt s0, d0
2:  ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- what is said

; copy(cstr) -> x0 from malloc, without the codes of colors and styles (a section sign and what follows it)
copy:
    ENTER
    mov x19, x0
    bl _strlen
    add x0, x0, #1
    bl _malloc
    cbz x0, 9f
    mov x10, x0
1:  ldrb w9, [x19], #1
    cmp w9, #0xc2
    b.ne 2f
    ldrb w11, [x19]
    cmp w11, #0xa7
    b.ne 2f
    ldrb w11, [x19, #1]
    add x19, x19, #1
    cbz w11, 1b                     ; the text ends behind the sign
    add x19, x19, #1
    b 1b
2:  strb w9, [x10], #1
    cbnz w9, 1b
9:  LEAVE

; note(cstr from malloc): the log takes it
note:
    LDN w9, _nar_total
    add w10, w9, #1
    STN w10, _nar_total
    and w9, w9, #RECENT-1
    ADR x10, n_log
    add x10, x10, w9, uxtw #3
    ldr x9, [x10]
    str x0, [x10]
    mov x0, x9
    b _free
FN _nar_count
    LDN w0, _nar_total
    mov w9, #RECENT
    cmp w0, w9
    csel w0, w0, w9, lo
    ret
FN _nar_recent
    LDN w9, _nar_total
    subs w10, w9, #RECENT           ; the oldest that is left
    csel w10, w10, wzr, hi
    add w10, w10, w0
    cmp w10, w9
    b.hs 1f
    and w10, w10, #RECENT-1
    ADR x9, n_log
    ldr x0, [x9, w10, uxtw #3]
    ret
1:  mov x0, #0
    ret

; say(cstr, w1 K_SAY or K_NOW): writes it down and has it said. Nothing for an empty text, but w1 | 16 says that too
say:
    ENTER
    mov w20, w1
    cbz x0, 9f
    bl copy
    cbz x0, 9f
    mov x19, x0
    ldrb w9, [x19]
    cbnz w9, 1f
    tbnz w20, #4, 1f
    bl _free
    LEAVE
1:  mov x0, x19
    bl _strdup
    mov x21, x0
    mov x0, x19
    bl note
    and w20, w20, #15
    bl volume
    mov x0, x21
    mov w1, w20
    bl send
9:  LEAVE

FN _nar_say_chat
    mov w9, #1<<ST_ALL | 1<<ST_CHAT
    b sayif
FN _nar_say_system_chat
    mov w9, #1<<ST_ALL | 1<<ST_CHAT | 1<<ST_SYSTEM
    b sayif
FN _nar_say_system
    mov w9, #1<<ST_ALL | 1<<ST_SYSTEM
sayif:                              ; (cstr, w9 bits of the ST_* that want it)
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x9, [sp, #16]
    bl status
    mov w10, w0
    ldp x0, x9, [sp, #16]
    lsr w9, w9, w10
    tbz w9, #0, 1f
    mov w1, #K_SAY
    bl say
1:  ldp x29, x30, [sp], #32
    ret
FN _nar_say_now
    ENTER
    mov x19, x0
    bl status
    cmp w0, #ST_ALL
    ccmp w0, #ST_SYSTEM, #4, ne
    b.ne 9f
    bl _nar_active
    mov w20, w0
    mov x0, x19
    mov w1, #K_NOW
    cbnz w20, 1f
    bl copy                         ; no voice: only written down
    cbz x0, 9f
    ldrb w9, [x0]
    cbz w9, 2f
    bl note
    LEAVE
2:  bl _free
    LEAVE
1:  bl say                          ; K_NOW also throws away what waits, so the clear before it needs no message
9:  LEAVE

FN _nar_clear
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl status
    cbz w0, 1f
    mov x0, #0
    mov w1, #K_CLEAR
    fmov s0, wzr
    bl send
1:  ldp x29, x30, [sp], #16
    ret

; update(): the narrator's option has changed. Says "Narrator : All" whatever it is now, and shows it
update:
    ENTER 32
    bl begin
    bl status
    mov w19, w0
    CSTR x0, "options.narrator"
    bl _gui_tr
    str x0, [sp]
    ADR x9, n_status
    ldr x20, [x9, w19, uxtw #3]
    mov x0, x20
    bl _gui_tr
    str x0, [sp, #8]
    ADR x0, n_tmp
    mov x1, #LINECAP
    CSTR x2, "%s : %s"
    mov x3, sp
    mov w4, #2
    bl _gui_fmt
    ADR x0, n_tmp
    mov w1, #K_NOW|16
    bl say
    bl _nar_active
    CSTR x21, "narrator.toast.disabled"
    CSTR x22, "options.narrator.notavailable"
    cbz w0, 1f
    mov x22, #0
    cbz w19, 1f
    CSTR x21, "narrator.toast.enabled"
    mov x22, x20
1:  cbz x22, 2f
    mov x0, x22
    bl _gui_tr
    mov x22, x0
2:  mov x0, x21
    bl _gui_tr
    mov x1, x0
    mov x2, x22
    mov w0, #SY_NARRATOR
    mov w3, #SYT_SHORT
    MOV32 w4, SY_YELLOW
    bl _toast_system
    LEAVE
FN _nar_option
    ENTER
    mov w19, w0
    mov w0, #O_STATUS
    bl opt
    b.eq 9f
    cmp w1, w19
    b.ne 9f
    bl update
9:  LEAVE

; hotkey(w1 key, w2 modifiers): Command and B, also while it repeats, but not while a text field has the focus
hotkey:
    cmp w1, #VK_B
    b.ne 1f
    tbnz w2, #1, 2f
1:  ret
2:  ENTER
    bl typing
    cbnz w0, 9f
    bl _nar_active
    cbz w0, 9f
    mov w0, #O_HOTKEY
    mov w1, #1
    bl opt_i
    cbz w0, 9f
    bl status
    mov w19, w0
    mov w0, #O_STATUS
    bl opt
    b.eq 9f
    add w2, w19, #1
    and w2, w2, #3
    bl _opt_set_i
    bl update
    ADR x9, _ui
    ldr x9, [x9, #UI_ACTION]
    cbz x9, 3f
    mov w0, #UA_SAVE
    mov w1, #0
    mov x2, #0
    mov x3, #0
    blr x9
3:  cbnz w19, 9f
    bl screen_on
9:  LEAVE

; ---------------------------------------------------------------- chat

; nar_type(w0 id, cstr key, w2 parameters)
nar_type:
    cmp w0, #TYPES
    b.hs 1f
    ADR x9, n_types
    add x9, x9, w0, uxtw #4
    mov w10, #1
    stp w10, w2, [x9]
    str x1, [x9, #8]
1:  ret
; nar_entry(w0 id, x1 name, w2 1 = the server sent it, x3 NV*): remote.s's Lchattypes for "narration"
nar_entry:
    cmp w0, #TYPES
    b.lo 1f
    ret
1:  ENTER 5*NV_CAP
    mov w19, w0
    mov x20, x3
    mov w25, #0                     ; parameters so far
    mov w26, #0xff
    ADR x9, n_types
    add x9, x9, x19, lsl #4
    str wzr, [x9]
    ADR x27, n_keys
    add x27, x27, x19, lsl #6
    cbz x1, 9f
    cbz w2, 5f
    mov x0, sp                      ; NV of the half
    mov x1, x20
    CSTR x2, "narration"
    bl _nbtr_get
    cbz w0, 9f
    add x0, sp, #NV_CAP
    mov x1, sp
    CSTR x2, "parameters"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 3f
    add x0, sp, #2*NV_CAP
    add x1, sp, #NV_CAP
    bl _nbtr_iter
2:  add x0, sp, #2*NV_CAP
    add x1, sp, #NV_CAP
    bl _nbtr_next
    cbz w0, 3f
    add x0, sp, #NV_CAP
    add x1, sp, #3*NV_CAP
    mov w2, #NV_CAP
    bl _nbtr_str
    cmp w0, #0
    b.le 3f
    ldrb w0, [sp, #3*NV_CAP]
    bl param
    b 2b
3:  add x0, sp, #NV_CAP
    mov x1, sp
    CSTR x2, "translation_key"
    bl _nbtr_get
    cbz w0, 9f
    add x0, sp, #NV_CAP
    mov x1, x27
    mov w2, #KEYCAP
    bl _nbtr_str
    tbnz w0, #31, 9f
    b 8f
5:  ; from the game's own data pack
    mov x21, x1
    mov x0, x1
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    cbnz w0, 9f
    add x21, x21, #10
    add x0, sp, #3*NV_CAP
    CSTR x1, "chat_type/"
    mov x2, #2*NV_CAP
    bl _strlcpy
    add x0, sp, #3*NV_CAP
    mov x1, x21
    mov x2, #2*NV_CAP
    bl _strlcat
    add x0, sp, #3*NV_CAP
    add x1, sp, #2*NV_CAP
    bl _json_file
    cbz x0, 9f
    mov x21, x0
    ldr x22, [sp, #2*NV_CAP]
    mov x1, x22
    CSTR x2, "narration|translation_key"
    mov x3, sp
    bl _json_find
    cmp w0, #1
    b.ne 9f
    mov x0, sp
    mov x1, x27
    mov w2, #KEYCAP
    bl _json_str
    tbnz w0, #31, 9f
    mov x0, x21
    mov x1, x22
    CSTR x2, "narration|parameters"
    mov x3, sp
    bl _json_find
    cmp w0, #1
    b.ne 8f
    ldp x9, x10, [sp, #JV_PTR]      ; the letter after every other quote
    add x10, x9, x10
    mov w11, #0
6:  cmp x9, x10
    b.hs 8f
    ldrb w12, [x9], #1
    cmp w12, #'"'
    b.ne 6b
    eor w11, w11, #1
    cbz w11, 6b
    cmp x9, x10
    b.hs 8f
    ldrb w0, [x9]
    bl param
    b 6b
8:  mov w0, w19
    mov x1, x27
    mov w2, w26
    bl nar_type
9:  LEAVE
; param(w0 its first letter): one more parameter into w26. Leaf, keeps x9 to x12
param:
    cmp w25, #3
    b.hs 1f
    cmp w0, #'t'
    cset w13, eq                    ; the sender, the target
    mov w14, #2
    cmp w0, #'c'
    csel w13, w14, w13, eq          ; the content
    lsl w14, w25, #1
    mov w15, #3
    lsl w15, w15, w14
    bic w26, w26, w15
    lsl w13, w13, w14
    orr w26, w26, w13
    add w25, w25, #1
1:  ret
; nar_dec(w0 id, x1 sender, x2 target, x3 content): the message as it is read. x0 = -1 forgets it
nar_dec:
    ENTER 64
    cmn w0, #1
    b.ne 0f
    cbnz x1, 0f
    STN wzr, n_lineset
    LEAVE
0:  stp x1, x2, [sp]
    ADR x9, empty
    cmp x3, #0
    csel x3, x9, x3, eq
    stp x3, x9, [sp, #16]
    CSTR x19, "chat.type.text.narrate"
    mov w20, #0b111000              ; sender, content
    cmp w0, #TYPES
    b.hs 1f
    ADR x9, n_types
    add x9, x9, w0, uxtw #4
    ldp w10, w11, [x9]
    cbz w10, 1f
    mov w20, w11
    ldr x19, [x9, #8]
1:  mov w21, #0                     ; the parameters in their order
2:  and w9, w20, #3
    lsr w20, w20, #2
    ldr x10, [sp, w9, uxtw #3]
    ADR x11, empty
    cmp x10, #0
    csel x10, x11, x10, eq
    add x11, sp, #32
    str x10, [x11, w21, uxtw #3]
    add w21, w21, #1
    cmp w21, #3
    b.lo 2b
    mov x0, x19
    bl _lang_get
    cmp x0, #0
    csel x2, x19, x0, eq
    ADR x0, n_line
    mov x1, #LINECAP
    add x3, sp, #32
    mov w4, #3
    bl _gui_fmt
    mov w9, #1
    STN w9, n_lineset
    LEAVE
.section __TEXT,__const
empty: .byte 0
.text
.p2align 2

; nar_ui: behind _ui_nar. Nothing that this changes stays changed but x0-x17
nar_ui:
    cmp w0, #NQ_DRAWN
    b.eq screen_frame
    cmp w0, #NQ_CHAT
    b.eq on_chat
    cmp w0, #NQ_ACTION
    b.eq on_action
    cmp w0, #NQ_KEY
    b.eq on_key
    cmp w0, #NQ_MOUSE
    b.eq on_mouse
    cmp w0, #NQ_SCROLL
    b.eq on_scroll
    cmp w0, #NQ_MOVE
    b.eq on_move
    ret

; next() -> w0 what _nar_next asks for, once
next:
    ADR x9, _nar_next
    ldr w0, [x9]
    str wzr, [x9]
    ret

; on_action(x1 cstr): a line above the hotbar
on_action:
    ENTER
    mov x19, x1
    bl next
    cmp w0, #2
    b.eq 9f
    mov w9, w0
    mov x0, x19
    cbnz w9, 1f
    bl _nar_say_system
    LEAVE
1:  bl _nar_say_now
9:  LEAVE

; on_chat(x1 cstr, w2 flags): a line the chat took
on_chat:
    ENTER 16
    mov x19, x1
    mov w20, w2
    LDN w21, n_lineset
    STN wzr, n_lineset
    bl next
    mov w22, w0
    cmp w22, #2
    b.eq 9f
    mov x0, x19
    cmp w22, #1
    b.ne 1f
    bl _nar_say_now
    LEAVE
1:  mov w0, #O_CHAT                 ; hidden: 2 every line, 1 those of players
    mov w1, #0
    bl opt_i
    cmp w0, #2
    b.eq 9f
    tbnz w20, #0, 5f                ; from the game itself
    cbnz w0, 9f
    cbnz w21, 4f
    ; "<name> text" in a world of one's own: as chat.type.text.narrate has it
    mov x0, x19
    bl copy
    cbz x0, 9f
    mov x21, x0
    ldrb w9, [x0], #1
    cmp w9, #'<'
    b.ne 3f
    mov x1, x0
2:  ldrb w9, [x0], #1
    cbz w9, 3f
    cmp w9, #'>'
    b.ne 2b
    ldrb w9, [x0]
    cmp w9, #' '
    b.ne 2b
    sturb wzr, [x0, #-1]
    add x3, x0, #1
    mov x2, #0
    mov w0, #256
    bl nar_dec
    STN wzr, n_lineset
    mov x0, x21
    bl _free
    b 4f
3:  mov x0, x21
    bl _nar_say_chat
    mov x0, x21
    bl _free
    LEAVE
4:  ADR x0, n_line
    bl _nar_say_chat
    LEAVE
5:  cbnz w21, 4b                    ; a player's message all the same: it says so by its line
    mov x0, x19
    bl _nar_say_system_chat
9:  LEAVE

; ---------------------------------------------------------------- the thread of the voice

; begin(): starts it, if there is to be a voice
begin:
    ENTER 16
    LDN w9, n_mode
    cbz w9, 9f
    LDN w9, n_state
    cbnz w9, 9f
    mov w9, #S_OPENING
    STN w9, n_state
    ADR x0, n_lock
    mov x1, #0
    bl _pthread_mutex_init
    ADR x0, n_wake
    mov x1, #0
    bl _pthread_cond_init
    ADR x0, n_told
    mov x1, #0
    bl _pthread_cond_init
    mov x0, sp
    mov x1, #0
    ADR x2, worker
    mov x3, #0
    bl _pthread_create
    cbz w0, 1f
    mov w9, #S_FAILED
    STN w9, n_state
    LEAVE
1:  ldr x0, [sp]
    bl _pthread_detach
9:  LEAVE

; wait_for(w0 S_*, x1 ns): until the thread's state is that or a later one. The lock is held -> w0 the state
wait_for:
    ENTER 16
    mov w19, w0
    MOV32 w9, 1000000000
    udiv x10, x1, x9
    msub x11, x10, x9, x1
    stp x10, x11, [sp]
1:  LDN w0, n_state
    cmp w0, w19
    b.hs 9f
    ADR x0, n_told
    ADR x1, n_lock
    mov x2, sp
    bl _pthread_cond_timedwait_relative_np
    cbz w0, 1b
    LDN w0, n_state
9:  LEAVE

; _nar_active(): before anything was ever said there is no voice yet, and none is missing
FN _nar_active
    ENTER
    LDN w9, n_mode
    cbz w9, 1f
    LDN w9, n_state
    cbz w9, 1f
    ADR x0, n_lock
    bl _pthread_mutex_lock
    mov w0, #S_OPEN
    MOV32 w1, 1000000000            ; opening it takes a moment; but it holds up the game only once
    LDN w9, n_waited
    cmp w9, #0
    csel x1, x1, xzr, eq
    mov w9, #1
    STN w9, n_waited
    bl wait_for
    mov w19, w0
    ADR x0, n_lock
    bl _pthread_mutex_unlock
    cmp w19, #S_FAILED
    cset w0, ne
    LEAVE
1:  mov w0, #1
    LEAVE

; send(x0 text from malloc or 0, w1 K_*, s0 volume): for the thread, which frees the text
send:
    ENTER
    mov x19, x0
    mov w20, w1
    fmov s8, s0
    LDN w9, n_mode
    cbz w9, 8f
    cmp w20, #K_CLEAR               ; no voice yet: nothing to stop
    b.hs 1f
    bl begin
1:  LDN w9, n_state
    cbz w9, 8f
    ADR x0, n_lock
    bl _pthread_mutex_lock
    LDN w9, n_state
    cmp w9, #S_FAILED
    b.hs 7f
    ADR x21, n_q
    LDN w22, n_qn
    cbz w20, 3f
2:  cbz w22, 5f                     ; it interrupts: all that waits goes
    sub w22, w22, #1
    lsl w9, w22, #4
    ldr x0, [x21, w9, uxtw]
    bl _free
    b 2b
3:  cmp w22, #MAX_PENDING
    b.ne 5f
    ldr w9, [x21, #QE_KIND]         ; too much: the oldest goes, but not one that interrupts
    cmp w9, #0
    cset w23, ne
    add x24, x21, w23, uxtw #4
    ldr x0, [x24]
    bl _free
    sub w22, w22, #1
    sub w2, w22, w23
    lsl x2, x2, #4
    add x1, x24, #QE_SIZE
    mov x0, x24
    bl _memmove
5:  add x9, x21, w22, uxtw #4
    str x19, [x9]
    str w20, [x9, #QE_KIND]
    str s8, [x9, #QE_VOL]
    add w22, w22, #1
    STN w22, n_qn
    ADR x0, n_wake
    bl _pthread_cond_signal
    ADR x0, n_lock
    bl _pthread_mutex_unlock
    LEAVE
7:  ADR x0, n_lock
    bl _pthread_mutex_unlock
8:  mov x0, x19
    bl _free
    LEAVE

FN _nar_quit
    ENTER
    LDN w9, n_state
    cbz w9, 9f
    cmp w9, #S_FAILED
    b.eq 9f
    mov x0, #0
    mov w1, #K_STOP
    fmov s0, wzr
    bl send
    ADR x0, n_lock
    bl _pthread_mutex_lock
    mov w0, #S_DONE
    MOV32 w1, 300000000
    bl wait_for
    ADR x0, n_lock
    bl _pthread_mutex_unlock
9:  LEAVE

; tell(w0 S_*): the thread says how it is
tell:
    ENTER
    mov w19, w0
    ADR x0, n_lock
    bl _pthread_mutex_lock
    STN w19, n_state
    ADR x0, n_told
    bl _pthread_cond_broadcast
    ADR x0, n_lock
    bl _pthread_mutex_unlock
    LEAVE

; While it speaks it looks every 50 ms whether the sentence is over; with nothing to do it sleeps until it is woken
worker:
    ENTER 32
    CSTR x0, "Narrator"
    bl _pthread_setname_np
    ADR x19, _nar_voice
    ldr x9, [x19]
    blr x9
    cmp w0, #0
    mov w9, #S_OPEN
    mov w10, #S_FAILED
    csel w0, w9, w10, ne
    mov w20, w0
    bl tell
    cmp w20, #S_OPEN
    b.ne 9f
    mov x9, #0
    MOV32 w10, 50000000
    stp x9, x10, [sp]
    ADR x25, n_lock
    ADR x26, n_q
1:  ldr x9, [x19, #24]
    blr x9
    mov w21, w0                     ; it may speak
    mov x0, x25
    bl _pthread_mutex_lock
2:  LDN w22, n_qn
    cbz w22, 3f
    cbnz w21, 5f
    ldr w9, [x26, #QE_KIND]
    cbnz w9, 5f
    b 4f
3:  cbz w21, 4f
    ADR x0, n_wake
    mov x1, x25
    bl _pthread_cond_wait
    b 2b
4:  ADR x0, n_wake
    mov x1, x25
    mov x2, sp
    bl _pthread_cond_timedwait_relative_np
    cbz w0, 2b
    mov x0, x25
    bl _pthread_mutex_unlock
    b 1b
5:  ldr x23, [x26, #QE_TEXT]
    ldr w24, [x26, #QE_KIND]
    ldr s8, [x26, #QE_VOL]
    sub w22, w22, #1
    STN w22, n_qn
    mov x0, x26
    add x1, x26, #QE_SIZE
    lsl w2, w22, #4
    bl _memmove
    mov x0, x25
    bl _pthread_mutex_unlock
    cmp w24, #K_CLEAR
    b.hs 6f
    mov x0, x23
    mov w1, w24
    fmov s0, s8
    ldr x9, [x19, #8]
    blr x9
    mov x0, x23
    bl _free
    b 1b
6:  ldr x9, [x19, #16]
    blr x9
    cmp w24, #K_STOP
    b.ne 1b
    mov w0, #S_DONE
    bl tell
9:  mov x0, #0
    LEAVE

; ---------------------------------------------------------------- macOS's voice (NSSpeechSynthesizer), on that thread

v_open:
    ENTER
    bl _objc_autoreleasePoolPush
    mov x19, x0
    CLS x0, NSSpeechSynthesizer
    MSG "alloc"
    MSG "init"
    STN x0, v_synth
    mov x20, x0
    mov x0, x19
    bl _objc_autoreleasePoolPop
    cmp x20, #0
    cset w0, ne
    LEAVE

; v_start(cstr): a sentence begins. What is no UTF-8 is not said
v_start:
    ENTER
    mov x2, x0
    CLS x0, NSString
    MSG "stringWithUTF8String:"
    cbz x0, 9f
    mov x2, x0
    LDN x0, v_synth
    ADR x9, _nar_url
    ldr x3, [x9]
    cbnz x3, 1f
.ifndef HARNESS
    MSG "startSpeakingString:"
.endif
    LEAVE
1:  MSG "startSpeakingString:toURL:"
9:  LEAVE

v_say:
    ENTER
    mov x19, x0
    mov w20, w1
    fmov s8, s0
    bl _objc_autoreleasePoolPush
    mov x21, x0
    LDN x0, v_synth
    fmov s0, s8
    MSG "setVolume:"
    cbz w20, 1f
    bl v_clear
    LDN x0, v_synth
    MSG "isSpeaking"
    tst w0, #0xff
    b.eq 1f
    mov x0, x19                     ; still stopping: when it has
    bl _strdup
    STN x0, v_later
    b 2f
1:  mov x0, x19
    bl v_start
2:  mov x0, x21
    bl _objc_autoreleasePoolPop
    LEAVE

v_clear:
    ENTER
    LDN x0, v_later
    STN xzr, v_later
    bl _free
    bl _objc_autoreleasePoolPush
    mov x19, x0
    LDN x0, v_synth
    MSG "stopSpeaking"
    mov x0, x19
    bl _objc_autoreleasePoolPop
    LEAVE

v_ready:
    ENTER
    bl _objc_autoreleasePoolPush
    mov x19, x0
    CLS x0, NSRunLoop               ; what the voice has to tell comes through the thread's run loop
    MSG "currentRunLoop"
    mov x20, x0
    CLS x0, NSDate
    MSG "distantPast"
    mov x3, x0
    GOT x9, _NSDefaultRunLoopMode
    ldr x2, [x9]
    mov x0, x20
    MSG "runMode:beforeDate:"
    LDN x0, v_synth
    MSG "isSpeaking"
    tst w0, #0xff
    cset w20, eq
    b.ne 9f
    LDN x21, v_later
    cbz x21, 9f
    STN xzr, v_later
    mov x0, x21
    bl v_start
    mov x0, x21
    bl _free
    mov w20, #0
9:  mov x0, x19
    bl _objc_autoreleasePoolPop
    mov w0, w20
    LEAVE

; ---------------------------------------------------------------- the open screen
; The screens of screens.s are built anew for every frame and event, so what the narrator needs is read from their widgets when
; there is something to say: gather makes the items (NI) of it, the rest is ScreenNarration and ScreenNarrator of Horizon.

; _ui_nar_tab: 0, or a pointer to the addresses of what is private in screens.s, in this order
.set NT_WG, 0*8                     ; WG[]
.set NT_WGN, 1*8
.set NT_FOCUS, 2*8                  ; i32 id, -1 none
.set NT_OPENED, 3*8                 ; i64 ns
.set NT_TOP, 4*8                    ; i32: the list on the screen
.set NT_BOTTOM, 5*8
.set NT_SCROLL, 6*8
.set NT_CONTENT, 7*8
.set NT_ROWS, 8*8                   ; i32[256] where the rows of a page of options start in the list
.set NT_NROWS, 9*8
.set NT_TITLE, 10*8                 ; char[]
.set NT_BODY, 11*8
.set NT_PKT, 12*8                   ; cstr*
.set NT_PKB, 13*8                   ; char[]
.set NT_SVEDIT, 14*8
.set NT_CW, 15*8                    ; CW
.set NT_OW, 16*8                    ; OW[]
.set NT_SELW, 17*8
.set NT_SELS, 18*8
.set NT_BOX, 19*8                   ; char[]
.set NT_MODES, 20*8                 ; cstr[] of the create world screen
.set NT_DIFFS, 21*8
.set NT_TYPES, 22*8
.set NT_CHEATS, 23*8                ; fn() -> w0
.set NT_OWGET, 24*8                 ; fn(OW*) -> w0
.set NT_RDTEXT, 25*8                ; cstr*
.set NT_RDCOUNT, 26*8
.set NT_RDPAGE, 27*8
.set NT_CHAT, 28*8                  ; char[]
.set NT_BKNOW, 29*8                 ; bookedit.inc
.set NT_BKCOUNT, 30*8
.set NT_BKSIGN, 31*8
.set NT_BKTE, 32*8                  ; TE: the page
.set NT_BKTITE, 33*8                ; TE: the title
.comm _ui_nar_tab,8,3

.set WG_KIND, 0                     ; of screens.s
.set WG_FLAGS, 4
.set WG_ID, 8
.set WG_X, 12
.set WG_Y, 16
.set WG_W, 20
.set WG_H, 24
.set WG_VAL, 28
.set WG_LABEL, 32
.set WG_TIP, 48
.set WG_SIZE, 64
.set WK_BUTTON, 1
.set WK_SLIDER, 2
.set WK_CTEXT, 3
.set WK_TEXT, 4
.set WK_FIELD, 5
.set WK_ICON, 6
.set WK_HEADER, 7
.set WK_TAB, 8
.set WK_WORLD, 9
.set WK_SERVER, 10
.set WK_MARK, 11
.set WK_HIT, 12
.set WK_ROW, 13
.set WF_OFF, 1
.set WF_LIST, 2
.set WF_ON, 4
.set OW_VALS, 16
.set OW_TYPE, 24
.set OW_HI, 32
.set OW_IDX, 40
.set OW_SIZE, 48
.set OT_BOOL, 0
.set OT_GUISCALE, 7
.set TE_BUF, 0
.set TE_HINT, 56
.set GU_SCALE, 28                   ; gui.s
.set GU_W, 32
.set GU_MX, 40
.set GU_NOW, 48
.set ID_ANVIL, 2
.set VK_TAB, 48
.set VK_LEFT, 123                   ; to 126: the arrows

; NI: a widget as it is told (Narratable)
.set NI_KEY, 0                      ; u64, not 0
.set NI_WHAT, 8                     ; u32 W_*
.set NI_FLAGS, 12                   ; u32 NF_*
.set NI_RECT, 16                    ; i32 x, y, w, h
.set NI_ORDER, 32                   ; i32 -2..2
.set NI_ROW, 36                     ; i32 its row, in the list
.set NI_PARENT, 40                  ; u64 key of that list, or 0
.set NI_A, 48                       ; cstr message, title; list: the row under the mouse
.set NI_B, 56                       ; cstr next value, value of a field; list: the row that is chosen
.set NI_HINT, 64                    ; cstr or 0; list: of the row under the mouse
.set NI_HINT2, 72                   ; list: of the chosen one
.set NI_TOTAL, 80                   ; u32 rows
.set NI_HROW, 84                    ; i32, -1 none
.set NI_SROW, 88
.set NI_SIZE, 96
.set NF_ACTIVE, 1
.set NF_FOCUS, 2
.set NF_KNOWN, 4                    ; NF_HOVER counts, not the rectangle
.set NF_HOVER, 8
.set NF_TIP, 16                     ; NI_HINT is a tooltip: only under the mouse
.set W_BUTTON, 0
.set W_NAMED, 1
.set W_SLIDER, 2
.set W_CYCLE, 3
.set W_NAMEDCYCLE, 4
.set W_EDIT, 5
.set W_TEXT, 6
.set W_LIST, 7                      ; ObjectSelectionList
.set W_TABS, 8
.set W_ROWS, 9                      ; ContainerObjectSelectionList: its rows hold widgets
.set MAXNI, 260
.set KEY_LIST, 1<<40
.set KEY_TABS, 2<<40
.set KEY_BOOK, 3<<40

.set E_TITLE, 0                     ; NarratedElementType
.set E_POSITION, 1
.set E_HINT, 2
.set E_USAGE, 3
.set DEPTHS, 8
.set CE_TEXT, 0                     ; from malloc, 0 = never there
.set CE_GEN, 8                      ; u32
.set CE_TOLD, 12
.set CE_SIZE, 16
.set T_MOUSE, 0                     ; NarrationTrigger
.set T_KEYBOARD, 1
.set T_SYSTEM, 2
.set I_NONE, 0                      ; InputType
.set I_MOUSE, 1
.set I_ARROW, 2
.set I_TAB, 3
.set SIF_WIDGETS, 1
.set SIF_NAVIGATION, 2
.set ARENA, 65536
.set SAIDCAP, 16384

.globl _nar_items, _nar_nitems, _nar_info
.zerofill __DATA,__common,_nar_items,MAXNI*NI_SIZE,3
.zerofill __DATA,__common,_nar_nitems,4,2
.zerofill __DATA,__common,_nar_info,32,3
.set SI_TITLE, 0                    ; cstr
.set SI_USAGE, 8                    ; cstr or 0: at depth 0
.set SI_MESSAGE, 16                 ; cstr or 0: a title at depth 1
.set SI_FLAGS, 24                   ; u32 SIF_*
.section __DATA,__data
.p2align 3
.globl _nar_source
_nar_source:                        ; tests put their own here
    .quad ident                     ; () -> x0 which screen, 0 none; w1 ms after which it is told again, 0 never
    .quad gather                    ; fills _nar_items, _nar_nitems and _nar_info
.zerofill __DATA,__bss,sc_id,8,3
.zerofill __DATA,__bss,sc_gui,8,3
.zerofill __DATA,__bss,sc_mouse,8,3
.zerofill __DATA,__bss,sc_suppress,8,3      ; ms
.zerofill __DATA,__bss,sc_next,8,3
.zerofill __DATA,__bss,sc_trigger,4,2
.zerofill __DATA,__bss,sc_last,8,3          ; lastNarratable
.zerofill __DATA,__bss,sc_repeat,8,3
.zerofill __DATA,__bss,sc_join,8,3
.zerofill __DATA,__bss,sc_click,8,3         ; key of what a click gave the focus
.zerofill __DATA,__bss,sc_input,4,2
.zerofill __DATA,__bss,sc_gen,4,2
.zerofill __DATA,__bss,sc_init,4,2          ; init's run: nothing is under the mouse
.zerofill __DATA,__bss,sc_run,4,2           ; the trigger of this run
.zerofill __DATA,__bss,sc_ce,4*DEPTHS*CE_SIZE,3
.zerofill __DATA,__bss,sc_rowlast,256*8,3
.zerofill __DATA,__bss,sc_act,MAXNI*8,3
.zerofill __DATA,__bss,ar_n,8,3
.zerofill __DATA,__bss,ar_buf,ARENA,3
.zerofill __DATA,__bss,sc_said,SAIDCAP,3
.text
.p2align 2

; now() -> x0 ms
now:
    ADR x9, _gui
    ldr x0, [x9, #GU_NOW]
    MOV32 w9, 1000000
    udiv x0, x0, x9
    ret

; schedule(w0 delay, w1 1 = the quiet after opening ends, w2 trigger). Keeps x19 and up
schedule:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    str w2, [sp, #24]
    LDN x9, sc_id
    cbz x9, 9f
    bl now
    ldp w9, w1, [sp, #16]
    ldr w2, [sp, #24]
    add x0, x0, w9, uxtw
    STN x0, sc_next
    STN w2, sc_trigger
    cbz w1, 9f
    MOV64 x9, 0x8000000000000000
    STN x9, sc_suppress
9:  ldp x29, x30, [sp], #32
    ret
; screen_on(): the narrator came on with Command and B
screen_on:
    mov w0, #2000
    mov w1, #0
    mov w2, #T_KEYBOARD
    b schedule
on_move:
    mov w0, #750
    mov w1, #0
    mov w2, #T_MOUSE
    b schedule
on_scroll:
    mov w0, #200
    mov w1, #1
    mov w2, #T_MOUSE
    b schedule
on_key:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    bl hotkey
    ldr w1, [sp, #16]
    mov w9, #I_TAB
    cmp w1, #VK_TAB
    b.eq 1f
    mov w9, #I_ARROW
    sub w10, w1, #VK_LEFT
    cmp w10, #3
    b.hi 2f
1:  STN w9, sc_input
    STN xzr, sc_click
2:  mov w0, #200
    mov w1, #1
    mov w2, #T_KEYBOARD
    ldp x29, x30, [sp], #32
    b schedule

; on_mouse(w1 button, w2 down): a left click gives the focus to the first active widget under it, a click on nothing takes none
on_mouse:
    ENTER
    mov w19, w1
    mov w9, #I_MOUSE
    STN w9, sc_input
    cbz w2, 9f
    LDN x9, sc_id
    cbz x9, 9f
    cbnz w19, 8f
    ADR x9, _nar_source
    ldr x9, [x9, #8]
    blr x9
    ADR x19, _nar_items
    ADR x9, _nar_nitems
    ldr w20, [x9]
    mov w21, #0
1:  cmp w21, w20
    b.hs 8f
    mov w9, #NI_SIZE
    umaddl x22, w21, w9, x19
    add w21, w21, #1
    ldr x9, [x22, #NI_PARENT]
    cbnz x9, 1b
    ldr w9, [x22, #NI_FLAGS]
    tbz w9, #0, 1b
    mov x0, x22
    bl inside
    cbz w0, 1b
    ldr x23, [x22, #NI_KEY]
    ldr w9, [x22, #NI_WHAT]
    cmp w9, #W_ROWS
    b.ne 3f
    mov w21, #0
2:  cmp w21, w20                    ; a list with widgets in its rows: that widget
    b.hs 3f
    mov w9, #NI_SIZE
    umaddl x22, w21, w9, x19
    add w21, w21, #1
    ldr x9, [x22, #NI_PARENT]
    cmp x9, x23
    b.ne 2b
    ldr w9, [x22, #NI_FLAGS]
    tbz w9, #0, 2b
    mov x0, x22
    bl inside
    cbz w0, 2b
    ldr x23, [x22, #NI_KEY]
3:  STN x23, sc_click
8:  bl on_scroll
9:  LEAVE

; inside(NI*) -> w0 the mouse is on it. Leaf
inside:
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_MX]
    ldp w12, w13, [x0, #NI_RECT]
    ldp w14, w15, [x0, #NI_RECT+8]
    sub w10, w10, w12
    sub w11, w11, w13
    cmp w10, w14
    ccmp w11, w15, #2, lo
    cset w0, lo
    ret

; screen_frame(): once a frame
screen_frame:
    ENTER
    ; A frame in which nothing is due costs these few loads
    ADR x9, _nar_source
    ldr x9, [x9]
    blr x9
    mov x19, x0
    mov w20, w1
    LDN x21, sc_id
    orr x9, x19, x21
    cbz x9, 9f
    bl _nar_active
    cbz w0, 80f
    bl now
    mov x22, x0
    cbz x19, 80f
    bl joining
    ADR x9, _gui
    ldr x10, [x9, #GU_MX]
    LDN x11, sc_mouse
    STN x10, sc_mouse
    ldr x23, [x9, #GU_W]
    cmp x19, x21
    b.eq 2f
    cbnz x21, 1f                    ; opened
    STN wzr, sc_input               ; from the game: never a keyboard's
1:  bl forget
    STN x19, sc_id
    STN x22, sc_repeat
    MOV64 x9, 0x7fffffffffffffff
    STN x9, sc_next
    b 3f
2:  cmp x10, x11
    b.eq 21f
    bl on_move
21: LDN x9, sc_gui
    cmp x9, x23
    b.eq 5f
3:  STN x23, sc_gui                 ; init, also with another size
    STN xzr, sc_last
    STN xzr, sc_click
    ADR x0, sc_rowlast
    mov x1, #256*8
    bl _bzero
    mov w0, #1
    mov w1, #T_SYSTEM
    mov w2, #1
    bl run
    MOV64 x10, 0x7fffffffffffffff
    LDN w9, sc_input
    add x11, x22, #2000
    cmp w9, #I_ARROW
    csel x10, x10, x11, hs
    STN x10, sc_suppress
5:  cbz w20, 6f
    LDN x9, sc_repeat
    sub x9, x22, x9
    cmp x9, w20, uxtw
    b.le 6f
    STN x22, sc_repeat
    mov w0, #0
    mov w1, #T_SYSTEM
    mov w2, #0
    bl run
6:  LDN x9, sc_next
    LDN x10, sc_suppress
    cmp x22, x9
    b.le 9f
    cmp x22, x10
    b.le 9f
    MOV64 x9, 0x7fffffffffffffff
    STN x9, sc_next
    LDN w1, sc_trigger
    mov w0, #0
    mov w2, #0
    bl run
9:  LEAVE
80: STN xzr, sc_id                  ; no screen
    MOV64 x9, -4000
    STN x9, sc_join
    lsr x9, x21, #56
    cmp w9, #SC_LOADING
    b.ne 81f
    cbnz x19, 81f
    CSTR x0, "narrator.ready_to_play"
    bl _gui_tr
    bl _nar_say_now
81: bl forget
    LEAVE

; joining(): while a server is asked, x22 ms: "Joining" every two seconds
joining:
    lsr x9, x19, #56
    cmp w9, #SC_CONNECT
    b.ne 1f
    LDN x9, sc_join
    sub x9, x22, x9
    cmp x9, #2000
    b.le 2f
    STN x22, sc_join
    stp x29, x30, [sp, #-16]!
    CSTR x0, "narrator.joining"
    bl _gui_tr
    bl _nar_say_now
    ldp x29, x30, [sp], #16
    ret
1:  MOV64 x9, -4000
    STN x9, sc_join
2:  ret

; forget(): a new collector
forget:
    ENTER
    ADR x19, sc_ce
    mov w20, #4*DEPTHS
1:  ldr x0, [x19]
    stp xzr, xzr, [x19], #CE_SIZE
    bl _free
    subs w20, w20, #1
    b.ne 1b
    mov w9, #1
    STN w9, sc_gen
    LEAVE

; run(w0 1 = all of it, not only what changed, w1 T_*, w2 1 = init): Screen.runNarration
run:
    ENTER
    mov w19, w0
    STN w1, sc_run
    STN w2, sc_init
    STN xzr, ar_n
    ADR x9, _nar_source
    ldr x9, [x9, #8]
    blr x9
    LDN w9, sc_gen
    add w9, w9, #1
    STN w9, sc_gen
    ADR x20, _nar_info
    mov w0, #E_TITLE
    mov w1, #0
    ldr x2, [x20, #SI_TITLE]
    bl add
    ldr x2, [x20, #SI_USAGE]
    cbz x2, 1f
    mov w0, #E_USAGE
    mov w1, #0
    bl add
1:  ldr x2, [x20, #SI_MESSAGE]
    cbz x2, 2f
    mov w0, #E_TITLE
    mov w1, #1
    bl add
2:  ldr w21, [x20, #SI_FLAGS]
    tbz w21, #0, 3f
    bl widget
3:  ; collectNarrationText
    ADR x20, sc_ce
    mov w21, #4*DEPTHS
    ADR x22, sc_said
    mov x23, x22
    mov x24, #SAIDCAP-1
    add x24, x22, x24
    LDN w25, sc_gen
    mov w26, #0
4:  ldp w9, w10, [x20, #CE_GEN]
    cmp w9, w25
    b.ne 7f
    orr w10, w19, w10, lsl #1
    cmp w10, #2                     ; told, and not all of it is asked for
    b.eq 7f
    mov w9, #1
    str w9, [x20, #CE_TOLD]
    cmp w26, w25                    ; w26: something came before in this run
    b.eq 5f
    mov w26, w25
    b 6f
5:  add x9, x23, #2
    cmp x9, x24
    b.hs 6f
    mov w9, #'.'
    strb w9, [x23], #1
    mov w9, #' '
    strb w9, [x23], #1
6:  ldr x9, [x20, #CE_TEXT]
61: ldrb w10, [x9], #1
    cbz w10, 7f
    cmp x23, x24
    b.hs 7f
    strb w10, [x23], #1
    b 61b
7:  add x20, x20, #CE_SIZE
    subs w21, w21, #1
    b.ne 4b
    strb wzr, [x23]
    mov x0, x22
    bl _nar_say_now
    LEAVE

; add(w0 E_*, w1 depth, x2 text): NarrationEntry.update
add:
    ENTER
    add w9, w1, w0, lsl #3
    ADR x19, sc_ce
    add x19, x19, w9, uxtw #4
    ADR x20, empty
    cmp x2, #0
    csel x20, x20, x2, eq
    ldr x0, [x19, #CE_TEXT]
    cbz x0, 1f
    mov x1, x20
    bl _strcmp
    cbz w0, 2f
1:  ldr x0, [x19, #CE_TEXT]
    bl _free
    mov x0, x20
    bl _strdup
    str x0, [x19, #CE_TEXT]
    str wzr, [x19, #CE_TOLD]
    b 3f
2:  ldr w9, [x19, #CE_GEN]
    LDN w10, sc_gen
    add w9, w9, #1
    cmp w9, w10
    b.eq 3f
    str wzr, [x19, #CE_TOLD]        ; it was not there the last time
3:  LDN w10, sc_gen
    str w10, [x19, #CE_GEN]
    LEAVE

; addk(w0 E_*, w1 depth, cstr key, x3 cstr or 0, x4 cstr or 0): a text of the language with up to two parameters
addk:
    ENTER
    mov w19, w0
    mov w20, w1
    mov x0, x2
    mov x1, x3
    mov x2, x4
    bl tr
    mov x2, x0
    mov w0, w19
    mov w1, w20
    bl add
    LEAVE
; addn(w0 E_*, w1 depth, cstr key, w3 number, w4 number)
addn:
    ENTER 32
    mov w19, w0
    mov w20, w1
    mov x21, x2
    mov w22, w4
    mov w0, w3
    bl number
    mov x23, x0
    mov w0, w22
    bl number
    mov x4, x0
    mov x3, x23
    mov x2, x21
    mov w0, w19
    mov w1, w20
    bl addk
    LEAVE

; ---- texts that live until the items are gathered again
; room() -> x0 the place, x1 how much
room:
    LDN x9, ar_n
    ADR x0, ar_buf
    add x0, x0, x9
    mov x1, #ARENA
    sub x1, x1, x9
    ret
; took(x0 length): with its zero
took:
    LDN x9, ar_n
    add x9, x9, x0
    add x9, x9, #1
    mov x10, #ARENA-1
    cmp x9, x10
    csel x9, x10, x9, hi
    STN x9, ar_n
    ret
; tr(cstr key, x1 cstr or 0, x2 cstr or 0) -> cstr
tr:
    ENTER 32
    ADR x9, empty
    cmp x1, #0
    csel x1, x9, x1, eq
    cmp x2, #0
    csel x2, x9, x2, eq
    stp x1, x2, [sp]
    bl _gui_trd
    mov x19, x0
    bl room
    mov x20, x0
    mov x2, x19
    mov x3, sp
    mov w4, #2
    bl _gui_fmt
    mov x0, x20
    bl _strlen
    bl took
    mov x0, x20
    LEAVE
; number(w0) -> cstr
number:
    ENTER
    sxtw x19, w0
    bl room
    mov x20, x0
    mov x1, x19
    bl _rt_itoa
    mov x0, x20
    bl _strlen
    bl took
    mov x0, x20
    LEAVE
; both(cstr, cstr between, cstr) -> cstr
both:
    ENTER
    mov x19, x0
    mov x21, x1
    mov x22, x2
    bl room
    mov x20, x0
    mov x23, x1
    mov x1, x19
    mov x2, x23
    bl _strlcpy
    mov x0, x20
    mov x1, x21
    mov x2, x23
    bl _strlcat
    mov x0, x20
    mov x1, x22
    mov x2, x23
    bl _strlcat
    mov x0, x20
    bl _strlen
    bl took
    mov x0, x20
    LEAVE
; join(cstr, cstr) -> "a. b": CommonComponents.joinForNarration
join:
    mov x2, x1
    CSTR x1, ". "
    b both

; ---- which widget is told, and how

; focused(NI*) -> w0
focused:
    ldr w9, [x0, #NI_FLAGS]
    tbnz w9, #1, 1f
    ldr x10, [x0, #NI_KEY]
    LDN x11, sc_click
    cmp x10, x11
    b.eq 1f
    ldr w9, [x0, #NI_WHAT]
    cmp w9, #W_ROWS
    b.ne 3f
    ADR x12, _nar_items             ; a list with widgets: one of them has it
    ADR x13, _nar_nitems
    ldr w13, [x13]
2:  cbz w13, 3f
    sub w13, w13, #1
    ldr x14, [x12, #NI_PARENT]
    ldr w15, [x12, #NI_FLAGS]
    ldr x17, [x12, #NI_KEY]
    add x12, x12, #NI_SIZE
    cmp x14, x10
    b.ne 2b
    tbnz w15, #1, 1f
    cmp x17, x11
    b.ne 2b
1:  mov w0, #1
    ret
3:  mov w0, #0
    ret
; hovered(NI*) -> w0
hovered:
    LDN w9, sc_init
    cbnz w9, 2f
    ldr w9, [x0, #NI_WHAT]
    cmp w9, #W_LIST
    b.lo 1f
    ldr w9, [x0, #NI_HROW]
    mvn w9, w9
    lsr w0, w9, #31
    ret
1:  ldr w9, [x0, #NI_FLAGS]
    tbz w9, #2, inside
    ubfx w0, w9, #3, #1
    ret
2:  mov w0, #0
    ret
; priority(NI*) -> w0 0 none, 1 under the mouse, 2 focused
priority:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl focused
    cbnz w0, 1f
    ldr x0, [sp, #16]
    bl hovered
    b 2f
1:  mov w0, #2
2:  ldp x29, x30, [sp], #32
    ret
; pick(NI*[], w1 count, x2 the key told last) -> w0 which, -1 none; w1 its priority. Screen.findNarratableWidget
pick:
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov w22, #0
    mov w23, #-1                    ; the best, and its priority
    mov w24, #0
    mov w25, #-1                    ; the focused one that was told last
1:  cmp w22, w20
    b.hs 5f
    ldr x26, [x19, w22, uxtw #3]
    mov x0, x26
    bl priority
    cmp w0, #2
    b.ne 2f
    ldr x9, [x26, #NI_KEY]
    cmp x9, x21
    mov w25, w22
    b.eq 3f
    mov w0, w22
    mov w1, #2
    LEAVE
2:  cmp w0, w24
    b.ls 3f
    mov w24, w0
    mov w23, w22
3:  add w22, w22, #1
    b 1b
5:  mov w0, w23
    mov w1, w24
    tbz w23, #31, 9f
    mov w0, w25
    mov w1, #2
9:  LEAVE

; widget(): Screen.updateNarratedWidget
widget:
    ENTER
    ADR x19, sc_act
    mov w20, #0                     ; the active ones in the order of Tab
    ADR x21, _nar_items
    ADR x9, _nar_nitems
    ldr w22, [x9]
    mov w23, #-2
1:  mov x24, x21
    mov w25, w22
2:  cbz w25, 4f
    ldr w9, [x24, #NI_ORDER]
    ldr x10, [x24, #NI_PARENT]
    ldr w11, [x24, #NI_FLAGS]
    cmp w9, w23
    ccmp x10, #0, #0, eq
    b.ne 3f
    tbz w11, #0, 3f
    str x24, [x19, w20, uxtw #3]
    add w20, w20, #1
3:  add x24, x24, #NI_SIZE
    sub w25, w25, #1
    b 2b
4:  add w23, w23, #1
    cmp w23, #2
    b.le 1b
    mov x0, x19
    mov w1, w20
    LDN x2, sc_last
    bl pick
    tbnz w0, #31, 8f
    ldr x24, [x19, w0, uxtw #3]
    mov w25, w0
    mov w26, w1
    cmp w26, #2
    b.ne 5f
    ldr x9, [x24, #NI_KEY]
    STN x9, sc_last
5:  cmp w20, #1
    b.ls 7f
    mov w0, #E_POSITION
    mov w1, #0
    CSTR x2, "narrator.position.screen"
    add w3, w25, #1
    mov w4, w20
    bl addn
    cmp w26, #2
    b.ne 7f
    mov w0, #E_USAGE
    mov w1, #0
    CSTR x2, "narration.component_list.usage"
    mov x3, #0
    mov x4, #0
    bl addk
7:  mov x0, x24
    mov w1, #1
    bl narrate
    LEAVE
8:  ADR x9, _nar_info
    ldr w9, [x9, #SI_FLAGS]
    tbz w9, #1, 9f
    mov w0, #E_USAGE
    mov w1, #0
    CSTR x2, "narrator.screen.usage"
    mov x3, #0
    mov x4, #0
    bl addk
9:  LEAVE

; narrate(NI*, w1 depth): AbstractWidget.updateNarration
narrate:
    ENTER
    mov x19, x0
    mov w20, w1
    bl focused
    mov w21, w0
    ldp w22, w23, [x19, #NI_WHAT]   ; and its flags
    cmp w22, #W_ROWS
    b.eq 50f
    cmp w22, #W_LIST
    b.hs 40f
    ; the title
    CSTR x2, "gui.narrate.button"
    cmp w22, #W_BUTTON
    ccmp w22, #W_CYCLE, #4, ne
    b.eq 1f
    CSTR x2, "gui.narrate.slider"
    cmp w22, #W_SLIDER
    b.eq 1f
    CSTR x2, "gui.narrate.editBox"
    cmp w22, #W_EDIT
    b.eq 1f
    mov w0, #E_TITLE
    mov w1, w20
    ldr x2, [x19, #NI_A]
    bl add
    b 2f
1:  mov w0, #E_TITLE
    mov w1, w20
    ldp x3, x4, [x19, #NI_A]
    bl addk
2:  ; how to use it
    tbz w23, #0, 30f
    mov x3, #0
    cmp w22, #W_SLIDER
    b.eq 4f
    b.lo 3f
    cmp w22, #W_EDIT
    b.hs 30f
    ldr x3, [x19, #NI_B]
    CSTR x2, "narration.cycle_button.usage.hovered"
    CSTR x9, "narration.cycle_button.usage.focused"
    b 5f
3:  CSTR x2, "narration.button.usage.hovered"
    CSTR x9, "narration.button.usage.focused"
    b 5f
4:  CSTR x2, "narration.slider.usage.hovered"
    CSTR x9, "narration.slider.usage.focused"
    LDN w10, sc_input
    cmp w10, #I_MOUSE
    ccmp w10, #I_TAB, #4, ne
    b.eq 5f
    CSTR x9, "narration.slider.usage.focused.keyboard_cannot_change_value"
5:  cmp w21, #0
    csel x2, x2, x9, eq
    mov w0, #E_USAGE
    mov w1, w20
    mov x4, #0
    bl addk
30: ldr x24, [x19, #NI_HINT]
    cbz x24, 9f
    ldrb w9, [x24]
    cbz w9, 9f
    tbz w23, #4, 31f
    mov x0, x19
    bl hovered
    cbz w0, 9f
31: mov w0, #E_HINT
    mov w1, w20
    mov x2, x24
    bl add
9:  LEAVE
40: ; a list or tabs: the row under the mouse, else the chosen one
    ldr w24, [x19, #NI_HROW]
    ldr x25, [x19, #NI_A]
    ldr x26, [x19, #NI_HINT]
    LDN w9, sc_init
    cbnz w9, 41f
    tbz w24, #31, 42f
41: ldr w24, [x19, #NI_SROW]
    ldr x25, [x19, #NI_B]
    ldr x26, [x19, #NI_HINT2]
    tbnz w24, #31, 45f
42: ldr w4, [x19, #NI_TOTAL]
    cmp w4, #1
    b.ls 43f
    CSTR x2, "narrator.position.list"
    CSTR x9, "narrator.position.tab"
    cmp w22, #W_LIST
    csel x2, x2, x9, eq
    mov w0, #E_POSITION
    add w1, w20, #1
    add w3, w24, #1
    bl addn
43: cmp w22, #W_LIST
    b.ne 44f
    mov w0, #E_TITLE
    mov w1, w20
    mov x2, x25
    bl add
    b 45f
44: mov w0, #E_TITLE
    mov w1, w20
    CSTR x2, "gui.narrate.tab"
    mov x3, x25
    mov x4, #0
    bl addk
    cbz x26, 45f
    mov w0, #E_HINT
    mov w1, w20
    mov x2, x26
    bl add
45: cbz w21, 9b
    CSTR x2, "narration.selection.usage"
    CSTR x9, "narration.tab_navigation.usage"
    cmp w22, #W_LIST
    csel x2, x2, x9, eq
    mov w0, #E_USAGE
    mov w1, w20
    mov x3, #0
    mov x4, #0
    bl addk
    LEAVE
50: ; a list with widgets in its rows: the row under the mouse, else that with the focus
    ldr x25, [x19, #NI_KEY]
    LDN w9, sc_init
    cbnz w9, 51f
    LDN w9, sc_run
    cmp w9, #T_KEYBOARD
    b.eq 51f
    ldr w24, [x19, #NI_HROW]
    tbz w24, #31, 54f
51: ADR x26, _nar_items
    ADR x9, _nar_nitems
    ldr w23, [x9]
52: cbz w23, 9b
    sub w23, w23, #1
    mov x27, x26
    add x26, x26, #NI_SIZE
    ldr x9, [x27, #NI_PARENT]
    cmp x9, x25
    b.ne 52b
    mov x0, x27
    bl focused
    cbz w0, 52b
    ldr w24, [x27, #NI_ROW]
54: ; ContainerObjectSelectionList.Entry.updateNarration
    ADR x26, _nar_items
    ADR x9, _nar_nitems
    ldr w23, [x9]
    ADR x28, sc_act
    mov w27, #0
55: cbz w23, 56f
    sub w23, w23, #1
    ldr x9, [x26, #NI_PARENT]
    ldr w10, [x26, #NI_ROW]
    cmp x9, x25
    ccmp w10, w24, #0, eq
    b.ne 551f
    str x26, [x28, w27, uxtw #3]
    add w27, w27, #1
551:add x26, x26, #NI_SIZE
    b 55b
56: mov x0, x28
    mov w1, w27
    ADR x26, sc_rowlast
    and w9, w24, #255
    add x26, x26, w9, uxtw #3
    ldr x2, [x26]
    bl pick
    tbnz w0, #31, 59f
    mov w23, w0
    ldr x28, [x28, w0, uxtw #3]
    cmp w1, #2
    b.ne 57f
    ldr x9, [x28, #NI_KEY]
    str x9, [x26]
57: cmp w27, #1
    b.ls 58f
    mov w0, #E_POSITION
    add w1, w20, #1
    CSTR x2, "narrator.position.object_list"
    add w3, w23, #1
    mov w4, w27
    bl addn
58: mov x0, x28
    add w1, w20, #2
    bl narrate
59: ldr w4, [x19, #NI_TOTAL]
    cmp w4, #1
    b.ls 9b
    mov w0, #E_POSITION
    mov w1, w20
    CSTR x2, "narrator.position.list"
    add w3, w24, #1
    bl addn
    LEAVE

; ---------------------------------------------------------------- what the screens of screens.s hold

.macro TAB r, at                    ; r = the address in _ui_nar_tab, which is there
    adrp x16, _ui_nar_tab@PAGE
    ldr x16, [x16, _ui_nar_tab@PAGEOFF]
    ldr \r, [x16, #\at]
.endm

; ident() -> x0 which screen is open: its SC_* in the top byte; w1 ms
ident:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    LDN x9, _ui_nar_tab
    cbz x9, 9f
    bl _ui_top
    cbz w0, 9f
    mov w1, #2000
    lsl x10, x0, #56
    cmp w0, #SC_LOADING
    b.eq 1f                         ; it is shown again with every new text, and stays the same screen
    mov w1, #0
    cmp w0, #SC_CONNECT
    b.eq 1f
    TAB x9, NT_OPENED
    ldr x9, [x9]
    and x9, x9, #0xffffffffffffff
    orr x10, x10, x9
1:  mov x0, x10
    b 2f
9:  mov x0, #0
    mov w1, #0
2:  ldp x29, x30, [sp], #16
    ret

; typing() -> w0 1 while an edit box has the focus: that of the chat always has
typing:
    ENTER
    mov w20, #0
    LDN x9, _ui_nar_tab
    cbz x9, 9f
    bl _ui_top
    cmp w0, #SC_CHAT
    b.eq 8f
    TAB x9, NT_FOCUS
    ldr w10, [x9]
    cmp w0, #SC_CONTAINER           ; not the search of the recipe book, but the name on an anvil
    b.eq 7f
    cbz w0, 9f
    TAB x9, NT_WG
    TAB x11, NT_WGN
    ldr w11, [x11]
1:  cbz w11, 9f
    sub w11, w11, #1
    ldr w12, [x9, #WG_KIND]
    ldr w13, [x9, #WG_ID]
    add x9, x9, #WG_SIZE
    cmp w12, #WK_FIELD
    ccmp w13, w10, #0, eq
    b.ne 1b
    cmn w10, #1
    b.eq 9f
8:  mov w20, #1
    b 9f
7:  cmp w10, #ID_ANVIL
    cset w20, eq
9:  mov w0, w20
    LEAVE

.section __TEXT,__const
.p2align 1
sc_mode:                            ; what the list of a screen is: 0 none, else the height of a row (rows that hold text), or
    .byte 0, 0, 36, 0, 36, 0, 0, 0, 0, 0    ; 255 a page of options, 254 the keys
    .byte 0, 255, 255, 255, 255, 254, 255, 255, 255, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 18, 0, 0
    .byte 0, 0, 0, 0, 0, 0
.if (. - sc_mode) != SC_COUNT
    .error "sc_mode does not match SC_*"
.endif
.section __DATA,__const
.p2align 3
sc_title:                           ; 0: has rules of its own
    .quad 0, k1, k2, k3, k4, 0, k6, 0, 0, 0
    .quad k10, k11, k12, k13, k14, k15, k16, k17, k18, k19
    .quad 0, k21, 0, 0, 0, k25, k26, k27, k28, 0
    .quad 0, 0, k32, k33, 0, 0
.section __TEXT,__cstring,cstring_literals
k1: .asciz "narrator.screen.title"
k2: .asciz "selectWorld.title"
k3: .asciz "selectWorld.create"
k4: .asciz "multiplayer.title"
k6: .asciz "selectServer.direct"
k10: .asciz "options.title"
k11: .asciz "options.videoTitle"
k12: .asciz "options.sounds.title"
k13: .asciz "controls.title"
k14: .asciz "options.mouse_settings.title"
k15: .asciz "controls.keybinds.title"
k16: .asciz "options.chat.title"
k17: .asciz "options.accessibility.title"
k18: .asciz "options.skinCustomisation.title"
k19: .asciz "menu.game"
k21: .asciz "chat_screen.title"
k25: .asciz "selectWorld.edit.title"
k26: .asciz "gui.stats"
k27: .asciz "options.language.title"
k28: .asciz "gui.advancements"
k32: .asciz "resourcePack.title"
k33: .asciz "sign.edit"
.text
.p2align 2

; one(x19 screen, x22 WG*, w0 W_*, w1 NF_*, x2 text) -> x23 its item: with its key, place and rectangle
one:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _nar_nitems
    ldr w10, [x9]
    add w11, w10, #1
    cmp w11, #MAXNI
    csel w11, w10, w11, hs          ; full: the last one goes
    str w11, [x9]
    ADR x9, _nar_items
    mov w11, #NI_SIZE
    umaddl x23, w10, w11, x9
    movi v0.2d, #0
    stp q0, q0, [x23]
    stp q0, q0, [x23, #32]
    stp q0, q0, [x23, #64]
    mov w9, #-1
    stp w9, w9, [x23, #NI_HROW]
    stp w0, w1, [x23, #NI_WHAT]
    str x2, [x23, #NI_A]
    cbz x22, 9f
    ldr w9, [x22, #WG_KIND]
    ldr w10, [x22, #WG_ID]
    add w9, w9, #1
    add w10, w10, #1
    orr x9, x10, x9, lsl #32
    str x9, [x23, #NI_KEY]
    ldp w9, w10, [x22, #WG_X]
    ldp w11, w12, [x22, #WG_W]
    stp w9, w10, [x23, #NI_RECT]
    stp w11, w12, [x23, #NI_RECT+8]
    TAB x9, NT_FOCUS
    ldr w9, [x9]
    ldr w10, [x22, #WG_ID]
    cmp w9, w10
    ccmn w9, #1, #4, eq
    b.eq 9f
    orr w1, w1, #NF_FOCUS
    str w1, [x23, #NI_FLAGS]
9:  ldp x29, x30, [sp], #16
    ret

; row_at(w0 y in the list) -> w0 which row, -1 none. x20 the kind of list, w24 rows
row_at:
    cmp w20, #255
    b.eq 2f
    mov w9, #20
    cmp w20, #254
    csel w9, w9, w20, eq
    subs w0, w0, #2
    b.lt 1f
    udiv w0, w0, w9
    cmp w0, w24
    b.hs 1f
    ret
1:  mov w0, #-1
    ret
2:  TAB x9, NT_ROWS
    TAB x10, NT_CONTENT
    ldr w10, [x10]
    sub w10, w10, #2
    cmp w0, w10
    b.ge 1b
    mov w10, #-1
3:  add w11, w10, #1
    cmp w11, w24
    b.ge 4f
    ldr w12, [x9, w11, uxtw #2]
    cmp w12, w0
    b.gt 4f
    mov w10, w11
    b 3b
4:  mov w0, w10
    ret
; in_list(w0 y on the screen) -> w0 y in the list
in_list:
    TAB x9, NT_TOP
    ldr w9, [x9]
    TAB x10, NT_SCROLL
    ldr w10, [x10]
    sub w0, w0, w9
    add w0, w0, w10
    ret

; gather(): _nar_items and _nar_info from the screen that is open
; x19 SC_*, w20 the kind of its list, x21 WGs left, x22 WG*, x23 the new item, w24 rows of the list, x25 its item,
; x26 the name of the key in this row, w27 1 = the mouse is within the list, w28 the row under it
gather:
    ENTER 32
    STN xzr, ar_n
    ADR x9, _nar_nitems
    str wzr, [x9]
    ADR x9, _nar_info
    stp xzr, xzr, [x9]
    str xzr, [x9, #SI_MESSAGE]
    mov w10, #SIF_WIDGETS|SIF_NAVIGATION
    str w10, [x9, #SI_FLAGS]
    LDN x9, _ui_nar_tab
    cbz x9, 99f
    bl _ui_top
    cmp w0, #SC_COUNT
    csel w0, wzr, w0, hs
    mov w19, w0
    bl title
    mov w24, #0
    mov w27, #0
    mov w28, #-1
    mov x25, #0
    mov x26, #0
    ADR x9, sc_mode
    ldrb w20, [x9, w19, uxtw]
    cbz w20, 10f
    TAB x9, NT_CONTENT              ; the list
    ldr w9, [x9]
    subs w9, w9, #4
    csel w9, wzr, w9, lt
    mov w10, #20
    cmp w20, #254
    csel w10, w10, w20, eq
    udiv w24, w9, w10
    cmp w20, #255
    b.ne 1f
    TAB x9, NT_NROWS
    ldr w24, [x9]
1:  mov w0, #W_LIST
    mov w9, #W_ROWS
    cmp w20, #254
    csel w0, w0, w9, lo
    mov w1, #NF_ACTIVE
    mov x2, #0
    mov x22, #0
    bl one
    mov x25, x23
    mov x9, #KEY_LIST
    str x9, [x25, #NI_KEY]
    mov w9, #1
    str w9, [x25, #NI_ORDER]
    str w24, [x25, #NI_TOTAL]
    ADR x9, _gui
    ldr w10, [x9, #GU_W]
    TAB x11, NT_TOP
    ldr w11, [x11]
    TAB x12, NT_BOTTOM
    ldr w12, [x12]
    sub w12, w12, w11
    stp wzr, w11, [x25, #NI_RECT]
    stp w10, w12, [x25, #NI_RECT+8]
    mov x0, x25
    bl inside
    mov w27, w0
    cbz w27, 10f
    ADR x9, _gui
    ldr w0, [x9, #GU_MX+4]
    bl in_list
    bl row_at
    mov w28, w0
    cmp w20, #254
    b.lo 10f                        ; whose rows are widgets: under the mouse is checked with them
    ADR x9, _gui                    ; 155 from the middle, 170 where the keys are
    ldr w10, [x9, #GU_W]
    ldr w11, [x9, #GU_MX]
    sub w11, w11, w10, lsr #1
    mov w12, #155
    mov w13, #170
    csel w12, w13, w12, eq
    add w11, w11, w12
    cmp w11, w12, lsl #1
    mov w9, #-1
    csel w28, w28, w9, lo
    str w28, [x25, #NI_HROW]
10: TAB x22, NT_WG
    TAB x21, NT_WGN
    ldr w21, [x21]
11: cbz w21, 90f
    sub w21, w21, #1
    ldp w9, w10, [x22]              ; kind, flags
    ldr w11, [x22, #WG_ID]
    cmp w9, #WK_ROW
    b.hi 19f
    adr x12, 12f
    ldrsh w13, [x12, w9, uxtw #1]
    add x12, x12, w13, sxtw
    br x12
12: .short 19f-12b, 20f-12b, 30f-12b, 19f-12b, 13f-12b, 40f-12b, 50f-12b, 55f-12b, 60f-12b, 70f-12b, 70f-12b, 19f-12b, 52f-12b, 70f-12b
    .p2align 2
13: tbz w10, #1, 19f                ; the name of a key
    ldr x26, [x22, #WG_LABEL]
19: add x22, x22, #WG_SIZE
    b 11b

; ---- a button
20: mov w0, #W_BUTTON
    ldr x2, [x22, #WG_LABEL]
21: cmn w11, #1
    b.eq 19b
    mvn w1, w10
    and w1, w1, #NF_ACTIVE
    str w11, [sp]
    bl one
    ldr x9, [x22, #WG_TIP]
    str x9, [x23, #NI_HINT]
    ldr w9, [x23, #NI_FLAGS]
    orr w9, w9, #NF_TIP
    str w9, [x23, #NI_FLAGS]
    ldr w10, [x22, #WG_FLAGS]
    tbz w10, #1, 24f
    ; in a row of the list
    mov x9, #KEY_LIST
    str x9, [x23, #NI_PARENT]
    ldr w0, [x22, #WG_Y]
    bl in_list
    bl row_at
    str w0, [x23, #NI_ROW]
    cbnz w27, 22f
    ldr w9, [x23, #NI_FLAGS]        ; what the edge of the list covers is not under the mouse
    orr w9, w9, #NF_KNOWN
    str w9, [x23, #NI_FLAGS]
22: cmp w20, #254
    b.ne 25f
    bl keys_row
    b 19b
24: cbz w20, 25f                    ; above or below the list
    ldr w9, [x22, #WG_Y]
    ldr w10, [x25, #NI_RECT+4]
    cmp w9, w10
    mov w10, #2
    csel w9, wzr, w10, lt
    str w9, [x23, #NI_ORDER]
25: ldr w9, [x22, #WG_KIND]
    cmp w9, #WK_BUTTON
    b.ne 26f
    bl next_value
26: cmp w19, #SC_CREATE
    b.ne 27f
    bl create
27: cmp w19, #SC_TITLE
    b.ne 19b
    bl icons
    b 19b
30: mov w0, #W_SLIDER
    ldr x2, [x22, #WG_LABEL]
    b 21b
50: mov w0, #W_BUTTON               ; a picture on it: its tooltip says what it does
    ldr x2, [x22, #WG_TIP]
    b 21b
52: mov w0, #W_BUTTON
    ldr x2, [x22, #WG_TIP]
    cbz x2, 19b
    b 21b

; ---- a text field
40: cmn w11, #1
    b.eq 19b
    bl field_name
    mov w0, #W_EDIT
    mov w1, #NF_ACTIVE
    bl one
    ldr x9, [x22, #WG_LABEL]
    ldr x9, [x9, #TE_BUF]
    str x9, [x23, #NI_B]
    cbz w20, 19b
    ldr w9, [x22, #WG_Y]
    ldr w10, [x25, #NI_RECT+4]
    cmp w9, w10
    mov w10, #2
    csel w9, wzr, w10, lt
    str w9, [x23, #NI_ORDER]
    b 19b

; ---- a heading among the options: a row of its own, told when the mouse is on the words
55: cbz x25, 19b
    mov w0, #W_TEXT
    mov w1, #NF_ACTIVE
    ldr x2, [x22, #WG_LABEL]
    bl one
    mov x9, #KEY_LIST
    str x9, [x23, #NI_PARENT]
    ldr w0, [x22, #WG_Y]
    bl in_list
    bl row_at
    str w0, [x23, #NI_ROW]
    add w9, w0, #1
    mov w10, #WK_HEADER+1
    orr x9, x9, x10, lsl #32
    str x9, [x23, #NI_KEY]
    ldr x0, [x22, #WG_LABEL]
    bl _text_width
    ldr w9, [x22, #WG_X]
    sub w9, w9, w0, lsr #1
    sub w9, w9, #4
    add w0, w0, #8
    str w9, [x23, #NI_RECT]
    mov w9, #17
    stp w0, w9, [x23, #NI_RECT+8]
    cbnz w27, 19b
    ldr w9, [x23, #NI_FLAGS]
    orr w9, w9, #NF_KNOWN
    str w9, [x23, #NI_FLAGS]
    b 19b

; ---- a tab: all of them are one item
60: ldr x9, [sp, #8]
    cmp w19, #SC_STATS
    b.eq 65f
    cmp w11, #30
    b.eq 61f
    ldr x23, [sp, #16]
    b 62f
61: str x22, [sp, #24]              ; the first: it makes the item
    mov x22, #0
    mov w0, #W_TABS
    mov w1, #NF_ACTIVE
    mov x2, #0
    bl one
    ldr x22, [sp, #24]
    str x23, [sp, #16]
    mov x9, #KEY_TABS
    str x9, [x23, #NI_KEY]
    mov w9, #-2
    str w9, [x23, #NI_ORDER]
    ldp w9, w10, [x22, #WG_X]
    stp w9, w10, [x23, #NI_RECT]
    ldr w10, [x22, #WG_H]
    stp wzr, w10, [x23, #NI_RECT+8]
62: ldr w9, [x23, #NI_TOTAL]        ; its number
    add w10, w9, #1
    str w10, [x23, #NI_TOTAL]
    ldr w10, [x23, #NI_RECT+8]
    ldr w11, [x22, #WG_W]
    add w10, w10, w11
    str w10, [x23, #NI_RECT+8]
    ldr x11, [x22, #WG_LABEL]
    ADR x12, empty                  ; a tab without words of its own: an empty hint, as Horizon has it
    ldr w10, [x22, #WG_FLAGS]
    tbz w10, #2, 63f
    str w9, [x23, #NI_SROW]
    str x11, [x23, #NI_B]
    str x12, [x23, #NI_HINT2]
63: str w9, [sp, #4]
    str x11, [sp, #24]
    ; under the mouse?
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_MX]
    ldp w12, w13, [x22, #WG_X]
    ldp w14, w15, [x22, #WG_W]
    sub w10, w10, w12
    sub w11, w11, w13
    cmp w10, w14
    ccmp w11, w15, #2, lo
    b.hs 19b
    ldr w9, [sp, #4]
    ldr x11, [sp, #24]
    ADR x12, empty
    str w9, [x23, #NI_HROW]
    str x11, [x23, #NI_A]
    str x12, [x23, #NI_HINT]
    b 19b
65: sub w9, w11, #30                ; the statistics' tabs start again: the first of them is the first one seen
    cbz w9, 61b
    ldr x23, [sp, #16]
    b 62b

; ---- a world, a server, a language: a row of the list
70: cbz x25, 19b
    ldr w0, [x22, #WG_Y]
    bl in_list
    add w0, w0, #2                  ; rows of languages start 2 lower than the list's
    bl row_at
    tbnz w0, #31, 19b
    str w0, [sp]
    ; chosen?
    mov w9, #0
    ldr w10, [x22, #WG_KIND]
    cmp w10, #WK_ROW
    b.ne 71f
    ldr w9, [x22, #WG_FLAGS]
    ubfx w9, w9, #2, #1
    b 73f
71: TAB x11, NT_SELW
    TAB x12, NT_SELS
    cmp w10, #WK_WORLD
    csel x11, x11, x12, eq
    ldr w11, [x11]
    ldr w12, [x22, #WG_VAL]
    add w12, w12, #1
    cmp w11, w12
    cset w9, eq
73: str w9, [sp, #4]
    ; under the mouse?
    mov w10, #0
    cmp w0, w28
    b.ne 74f
    ADR x9, _gui
    ldr w11, [x9, #GU_MX]
    ldr w12, [x22, #WG_X]
    ldr w13, [x22, #WG_W]
    sub w11, w11, w12
    cmp w11, w13
    cset w10, lo
74: ldr w9, [sp, #4]
    str w10, [sp, #8]
    orr w9, w9, w10
    cbz w9, 19b
    ldr w0, [x22, #WG_KIND]
    ldr x1, [x22, #WG_LABEL]
    bl told_row
    ldr w1, [sp]
    ldr w9, [sp, #8]
    cbz w9, 75f
    str w1, [x25, #NI_HROW]
    str x0, [x25, #NI_A]
75: ldr w9, [sp, #4]
    cbz w9, 19b
    str w1, [x25, #NI_SROW]
    str x0, [x25, #NI_B]
    b 19b

90: cmp w19, #SC_READ
    b.eq 901f
    sub w9, w19, #SC_BOOK
    cmp w9, #SC_BOOKEDIT-SC_BOOK
    b.hi 902f
901:bl books
    LEAVE
902:; a world or server that is chosen but out of sight, while all of them are listed
    cbz x25, 99f
    ldr w9, [x25, #NI_SROW]
    tbz w9, #31, 99f
    ADR x9, _ui
    cmp w19, #SC_WORLDS
    b.ne 91f
    TAB x10, NT_SELW
    ldr w0, [x9, #UI_NWORLDS]
    ldr x1, [x9, #UI_WORLDS]
    mov w2, #WK_WORLD
    b 92f
91: cmp w19, #SC_SERVERS
    b.ne 99f
    TAB x10, NT_SELS
    ldr w0, [x9, #UI_NSERVERS]
    ldr x1, [x9, #UI_SERVERS]
    mov w2, #WK_SERVER
92: ldr w10, [x10]
    cmp w0, w24
    b.ne 99f
    subs w10, w10, #1
    b.lo 99f
    cmp w10, w24
    b.hs 99f
    str w10, [x25, #NI_SROW]
    add x1, x1, x10, lsl #6
    mov w0, w2
    bl told_row
    str x0, [x25, #NI_B]
99: LEAVE

; keys_row(x22 WG, x23 its item, x26 the name of the key): the two buttons of a binding
keys_row:
    ENTER
    mov w9, #W_NAMED
    str w9, [x23, #NI_WHAT]
    str xzr, [x23, #NI_HINT]
    ldr w19, [x22, #WG_ID]
    CSTR x0, "narrator.controls.reset"
    mov x1, x26
    mov x2, #0
    cmp w19, #2500
    b.hs 1f
    sub w0, w19, #2000
    bl _key_opt
    mov w1, w0
    ADR x9, _ui
    ldr x0, [x9, #UI_OPT]
    bl _opt_s
    CSTR x1, "key.keyboard.unknown"
    bl _strcmp
    mov w9, w0
    CSTR x0, "narrator.controls.unbound"
    mov x1, x26
    mov x2, #0
    cbz w9, 1f
    CSTR x0, "narrator.controls.bound"
    ldr x2, [x22, #WG_LABEL]
1:  bl tr
    str x0, [x23, #NI_A]
    LEAVE

; next_value(x22 WG, x23 its item): a button of an option says what it changes to
next_value:
    ENTER
    ldr w9, [x22, #WG_ID]
    subs w9, w9, #1000
    b.lt 9f
    cmp w9, #1000
    b.hs 9f
    TAB x19, NT_OW
    mov w10, #OW_SIZE
    umaddl x19, w9, w10, x19
    mov w9, #W_CYCLE
    str w9, [x23, #NI_WHAT]
    TAB x9, NT_OWGET
    mov x0, x19
    blr x9
    add w20, w0, #1
    ldrb w21, [x19, #OW_TYPE]
    ldr w22, [x19, #OW_HI]
    cmp w21, #OT_BOOL
    csinc w22, w22, wzr, ne
    cmp w21, #OT_GUISCALE
    b.ne 1f
    ADR x9, _gui                    ; as many as the window has room for: cycled of screens.s
    ldp w0, w1, [x9, #GU_W]
    ldr s0, [x9, #GU_SCALE]
    fcvtzs w9, s0
    mul w0, w0, w9
    mul w1, w1, w9
    mov w2, #0
    mov w3, #0
    bl _gui_scale
    mov w22, w0
1:  cmp w20, w22
    csel w20, wzr, w20, gt
    ldr x9, [x19, #OW_VALS]
    cbz x9, 2f
    ldr x0, [x9, w20, uxtw #3]
    b 4f
2:  cmp w21, #OT_GUISCALE
    b.ne 3f
    CSTR x0, "options.guiScale.auto"
    cbz w20, 4f
    mov w0, w20
    bl number
    b 5f
3:  mov w0, w20
    bl onoff
4:  bl _gui_trd
5:  str x0, [x23, #NI_B]
9:  LEAVE
; onoff(w0) -> key
onoff:
    cmp w0, #0
    CSTR x0, "options.on"
    CSTR x9, "options.off"
    csel x0, x0, x9, ne
    ret

; create(x22 WG, x23 its item): the buttons of a new world. create_world.rs button_narration
create:
    ENTER
    ldr w19, [x22, #WG_ID]
    ldr w9, [x23, #NI_FLAGS]        ; their words are hints wherever the mouse is
    bic w9, w9, #NF_TIP
    str w9, [x23, #NI_FLAGS]
    mov w9, #1
    cmp w19, #10
    ccmp w19, #2, #4, ne
    b.eq 1f
    mov w9, #-1
    sub w10, w19, #43               ; the kind of world comes before its seed
    cmp w10, #1
    csel w9, w9, wzr, ls
1:  str w9, [x23, #NI_ORDER]
    TAB x20, NT_CW
    mov w21, #3
    cmp w19, #40
    b.eq 2f
    cmp w19, #41
    b.eq 3f
    cmp w19, #42
    b.eq 4f
    cmp w19, #43
    b.eq 5f
    cmp w19, #45
    b.eq 6f
    cmp w19, #46
    b.eq 7f
    LEAVE
2:  ldr w9, [x20, #CW_MODE]
    TAB x10, NT_MODES
    b 8f
3:  ldr w9, [x20, #CW_DIFF]
    TAB x10, NT_DIFFS
    mov w21, #4
    b 8f
5:  ldr w9, [x20, #CW_TYPE]
    TAB x10, NT_TYPES
    mov w21, #5
8:  add w9, w9, #1
    cmp w9, w21
    csel w9, wzr, w9, hs
    ldr x0, [x10, w9, uxtw #3]
    b 81f
4:  TAB x9, NT_CHEATS
    blr x9
    eor w0, w0, #1
    bl onoff
81: bl _gui_trd
    str x0, [x23, #NI_B]
    mov w9, #W_CYCLE
    str w9, [x23, #NI_WHAT]
    LEAVE
6:  ldr w21, [x20, #CW_STRUCT]      ; SwitchGrid: the label, the bare value, what it is about
    CSTR x24, "selectWorld.mapFeatures"
    CSTR x25, "selectWorld.mapFeatures.info"
    b 71f
7:  ldr w21, [x20, #CW_BONUS]
    ldr w9, [x20, #CW_MODE]
    cmp w9, #1                      ; hardcore: none, and it says so
    csel w21, wzr, w21, eq
    CSTR x24, "selectWorld.bonusItems"
    mov x25, #0
71: cmp w21, #0
    cset w21, ne
    mov w0, w21
    bl onoff
    bl _gui_trd
    mov x2, x0
    ADR x1, empty
    CSTR x0, "options.generic_value"
    bl tr
    mov x1, x0
    mov x2, #0
    CSTR x0, "gui.narrate.button"
    bl tr
    mov x26, x0
    mov x0, x24
    bl _gui_trd
    mov x1, x26
    bl join
    str x0, [x23, #NI_A]
    cbz x25, 72f
    mov x26, x0
    mov x0, x25
    bl _gui_trd
    mov x1, x0
    mov x0, x26
    bl join
    str x0, [x23, #NI_A]
72: eor w0, w21, #1
    bl onoff
    bl _gui_trd
    str x0, [x23, #NI_B]
    mov w9, #W_NAMEDCYCLE
    str w9, [x23, #NI_WHAT]
    LEAVE

; icons(x22 WG, x23 its item): the title screen's row of pictures has words of its own
icons:
    ENTER
    ldr w9, [x22, #WG_ID]
    CSTR x0, "gui.friends.open.narration"
    CSTR x19, "gui.friends.open.tooltip"
    cmp w9, #13
    b.eq 1f
    CSTR x0, "options.language.narration"
    CSTR x19, "options.language.tooltip"
    cmp w9, #14
    b.eq 1f
    CSTR x0, "accessibility.onboarding.accessibility.button.narration"
    CSTR x19, "options.accessibility.tooltip"
    cmp w9, #15
    b.ne 9f
1:  bl _gui_trd
    str x0, [x23, #NI_A]
    mov w9, #W_NAMED
    str w9, [x23, #NI_WHAT]
    mov x0, x19
    bl _gui_tr_or0
    str x0, [x23, #NI_HINT]
    ldr w9, [x23, #NI_FLAGS]
    bic w9, w9, #NF_TIP
    str w9, [x23, #NI_FLAGS]
9:  LEAVE

; field_name(x19 screen, w11 id, x22 WG) -> x2 what a text field is called
field_name:
    ENTER
    CSTR x0, "selectWorld.search"
    cmp w19, #SC_WORLDS
    b.eq 1f
    CSTR x0, "selectWorld.enterName"
    CSTR x9, "selectWorld.enterSeed"
    cmp w11, #1
    csel x0, x0, x9, eq
    cmp w19, #SC_CREATE
    ccmp w19, #SC_RENAME, #4, ne
    b.eq 1f
    CSTR x0, "manageServer.enterName"
    CSTR x9, "manageServer.enterIp"
    csel x0, x0, x9, eq             ; not equal here: the name only on the page of one server
    cmp w19, #SC_SVEDIT
    ccmp w11, #1, #0, eq
    CSTR x10, "manageServer.enterName"
    csel x0, x10, x9, eq
    cmp w19, #SC_SVEDIT
    ccmp w19, #SC_DIRECT, #4, ne
    b.eq 1f
    ldr x9, [x22, #WG_LABEL]        ; the hint in it
    ldr x2, [x9, #TE_HINT]
    ADR x9, empty
    cmp x2, #0
    csel x2, x9, x2, eq
    LEAVE
1:  bl _gui_trd
    mov x2, x0
    LEAVE

; told_row(w0 WK_*, x1 WE*, SV* or the label of a language) -> x0 the text
told_row:
    ENTER 160
    mov x19, x1
    cmp w0, #WK_WORLD
    b.eq 10f
    cmp w0, #WK_SERVER
    b.eq 20f
    CSTR x0, "narrator.select"
    mov x2, #0
    bl tr
    LEAVE
10: ; WorldSelectionList.WorldListEntry.getNarration
    ldr x9, [x19, #WE_PLAYED]
    mov x10, #1000
    sdiv x9, x9, x10
    str x9, [sp]
    mov x0, sp
    add x1, sp, #16
    bl _localtime_r
    add x0, sp, #80
    mov x1, #80
    CSTR x2, "%a %b %d %H:%M:%S %Z %Y"
    add x3, sp, #16
    bl _strftime
    ldr w20, [x19, #WE_FLAGS]
    CSTR x0, "recover_world.warning"
    tbnz w20, #3, 12f
    CSTR x0, "gameMode.hardcore"
    tbnz w20, #0, 11f
    ldr w9, [x19, #WE_MODE]
    and w9, w9, #3
    ADR x10, modes
    ldr x0, [x10, w9, uxtw #3]
11: bl _gui_trd
    mov x21, x0
    tbz w20, #1, 13f
    CSTR x0, "selectWorld.commands"
    bl _gui_trd
    mov x2, x0
    CSTR x1, ", "
    mov x0, x21
    bl both
    mov x21, x0
13: ldr x22, [x19, #WE_VERSION]
    cbz x22, 14f
    CSTR x0, "selectWorld.version"
    bl _gui_trd
    CSTR x1, " "
    mov x2, x22
    bl both
    mov x2, x0
    CSTR x1, ", "
    mov x0, x21
    bl both
    mov x21, x0
    b 14f
12: bl _gui_trd
    mov x21, x0
14: ; "narrator.select.world_info" has three parameters: name, day, what it is
    CSTR x0, "narrator.select.world_info"
    bl _gui_trd
    mov x23, x0
    ldr x9, [x19, #WE_NAME]
    add x10, sp, #80
    stp x9, x10, [sp]
    str x21, [sp, #16]
    bl room
    mov x22, x0
    mov x2, x23
    mov x3, sp
    mov w4, #3
    bl _gui_fmt
    mov x0, x22
    bl _strlen
    bl took
    CSTR x0, "narrator.select"
    mov x1, x22
    mov x2, #0
    bl tr
    tbz w20, #2, 19f
    mov x21, x0
    CSTR x0, "selectWorld.locked"
    bl _gui_trd
    mov x1, x0
    mov x0, x21
    bl join
19: LEAVE
20: ; ServerSelectionList.OnlineServerEntry.getNarration
    CSTR x0, "narrator.select"
    ldr x1, [x19, #SV_NAME]
    mov x2, #0
    bl tr
    mov x20, x0
    ldr w21, [x19, #SV_STATUS]
    CSTR x0, "multiplayer.status.pinging"
    cbz w21, 28f
    CSTR x0, "multiplayer.status.no_connection"
    cmp w21, #2
    b.eq 28f
    CSTR x0, "multiplayer.status.incompatible"
    b.hi 21f
    CSTR x0, "multiplayer.status.online"
21: bl more
    cmp w21, #3
    b.eq 22f
    ldr w0, [x19, #SV_PING]
    bl number
    mov x1, x0
    CSTR x0, "multiplayer.status.ping.narration"
    b 23f
22: ldr x1, [x19, #SV_VERSION]
    CSTR x0, "multiplayer.status.version.narration"
23: mov x2, #0
    bl more2
    ldr x1, [x19, #SV_MOTD]
    CSTR x0, "multiplayer.status.motd.narration"
    mov x2, #0
    bl more2
    cmp w21, #1
    b.ne 29f
    ldp w22, w23, [x19, #SV_ONLINE]
    tbnz w22, #31, 29f              ; it does not say
    mov w0, w22
    bl number
    mov x22, x0
    mov w0, w23
    bl number
    mov x2, x0
    mov x1, x22
    CSTR x0, "multiplayer.status.player_count.narration"
28: bl more2
29: mov x0, x20
    LEAVE
; more(cstr key), more2(cstr key, x1, x2): x20 = x20 + ". " + that
more:
    mov x1, #0
    mov x2, #0
more2:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl tr
    mov x1, x0
    mov x0, x20
    bl join
    mov x20, x0
    ldp x29, x30, [sp], #16
    ret
.section __DATA,__const
.p2align 3
modes: .quad km0, km1, km2, km3
.section __TEXT,__cstring,cstring_literals
km0: .asciz "gameMode.survival"
km1: .asciz "gameMode.creative"
km2: .asciz "gameMode.adventure"
km3: .asciz "gameMode.spectator"
.text
.p2align 2

; title(w0 SC_*): _nar_info, what the screen itself says (screen_info.rs)
title:
    ENTER
    mov w19, w0
    ADR x20, _nar_info
    ADR x9, sc_title
    ldr x0, [x9, w19, uxtw #3]
    cbz x0, 1f
    bl _gui_trd
    str x0, [x20]
    cmp w19, #SC_CHAT
    b.ne 9f
    CSTR x0, "chat_screen.usage"
    bl _gui_trd
    str x0, [x20, #SI_USAGE]
    CSTR x0, "chat_screen.message"
    TAB x1, NT_CHAT
    ldrb w9, [x1]
    cbz w9, 8f                      ; nothing is typed
    mov x2, #0
    bl tr
    str x0, [x20, #SI_MESSAGE]
8:  str wzr, [x20, #SI_FLAGS]
9:  LEAVE
1:  ADR x9, empty
    str x9, [x20]
    cmp w19, #SC_SVEDIT
    b.ne 2f
    TAB x9, NT_SVEDIT
    ldr w9, [x9]
    CSTR x0, "manageServer.add.title"
    cbz w9, 11f
    CSTR x0, "manageServer.edit.title"
11: bl _gui_trd
    b 7f
2:  cmp w19, #SC_LOST
    ccmp w19, #SC_CONFIRM, #4, ne
    ccmp w19, #SC_ASK, #4, ne
    b.ne 3f
    TAB x0, NT_TITLE
    TAB x1, NT_BODY
    b 31f
3:  cmp w19, #SC_PACKASK
    b.ne 4f
    TAB x0, NT_PKT
    ldr x0, [x0]
    ADR x9, empty
    cmp x0, #0
    csel x0, x9, x0, eq
    TAB x1, NT_PKB
31: bl join
    b 7f
4:  cmp w19, #SC_LOADING
    b.ne 5f
    mov w9, #SIF_WIDGETS
    str w9, [x20, #SI_FLAGS]
    ADR x9, _ui
    ldr s0, [x9, #UI_PROGRESS]
    fcmp s0, #0.0
    b.ge 41f
    TAB x0, NT_BODY                 ; it does not know how far: what it says
    ldrb w9, [x0]
    cbz w9, 9b
    b 7f
41: mov w9, #100
    scvtf s1, w9
    fmul s0, s0, s1
    fcvtms w0, s0
    bl number
    mov x1, x0
    mov x2, #0
    CSTR x0, "loading.progress"
    bl tr
    b 7f
5:  cmp w19, #SC_DEATH
    b.ne 6f
    ADR x9, _ui
    ldr w9, [x9, #UI_FLAGS]
    tst w9, #UF_HARDCORE
    CSTR x0, "deathScreen.title"
    CSTR x9, "deathScreen.title.hardcore"
    csel x0, x0, x9, eq
    b 11b
6:  cmp w19, #SC_CONTAINER
    b.ne 61f
    TAB x0, NT_BOX
    b 7f
61: cmp w19, #SC_BOOKEDIT
    b.eq 62f
    cmp w19, #SC_BOOK
    b.eq 63f
    cmp w19, #SC_READ
    b.ne 9b
63:
    CSTR x0, "book.view.title"
    bl _gui_trd
    mov x21, x0
    TAB x9, NT_RDPAGE
    ldr w0, [x9]
    add w0, w0, #1
    bl number
    mov x22, x0
    TAB x9, NT_RDCOUNT
    ldr w0, [x9]
    cmp w0, #1
    csinc w0, w0, wzr, hi
    bl number
    mov x2, x0
    mov x1, x22
    CSTR x0, "book.pageIndicator"
    bl tr
    mov x2, x0
    mov x0, x21
    CSTR x1, "\n"
    bl both
    TAB x9, NT_RDTEXT
    ldr x2, [x9]
    cbz x2, 7f
    CSTR x1, "\n"
    bl both
7:  str x0, [x20]
    LEAVE
62: CSTR x0, "book.sign.title"
    TAB x9, NT_BKSIGN
    ldr w9, [x9]
    cbnz w9, 11b
    CSTR x0, "book.edit.title"
    bl _gui_trd
    mov x21, x0
    TAB x9, NT_BKNOW
    ldr w0, [x9]
    add w0, w0, #1
    bl number
    mov x22, x0
    TAB x9, NT_BKCOUNT
    ldr w0, [x9]
    cmp w0, #1
    csinc w0, w0, wzr, hi
    bl number
    mov x2, x0
    mov x1, x22
    CSTR x0, "book.pageIndicator"
    bl tr
    mov x1, x0
    mov x0, x21
    bl join
    b 7b

; books(x19 screen): what the book itself has besides the buttons below it: the text that is written, the buttons to turn pages
books:
    ENTER
    mov x22, #0
    ADR x9, _gui
    ldr w9, [x9, #GU_W]
    sub w25, w9, #192               ; the book's left edge
    asr w25, w25, #1
    sub w26, w9, #114
    asr w26, w26, #1
    cmp w19, #SC_BOOKEDIT
    b.eq 1f
    TAB x9, NT_RDPAGE
    ldr w20, [x9]
    TAB x9, NT_RDCOUNT
    ldr w21, [x9]
    mov w24, #1                     ; reading: behind the others, forward first
    add w9, w20, #1
    cmp w9, w21
    b.ge 11f
    bl 5f
11: cbz w20, 9f
    bl 6f
9:  LEAVE
1:  mov w24, #-1
    TAB x9, NT_BKSIGN
    ldr w21, [x9]
    cbnz w21, 2f
    ADR x2, empty
    bl 7f
    sub w9, w26, #8
    mov w10, #28
    mov w11, #122
    mov w12, #134
    TAB x13, NT_BKTE
    bl 8f
    TAB x9, NT_BKNOW
    ldr w20, [x9]
    cbz w20, 12f
    bl 6f
12: bl 5f
    LEAVE
2:  CSTR x0, "book.sign.titlebox"
    bl _gui_trd
    mov x2, x0
    bl 7f
    sub w9, w26, #3
    mov w10, #50
    mov w11, #114
    mov w12, #20
    TAB x13, NT_BKTITE
    bl 8f
    LEAVE
5:  CSTR x0, "book.page_button.next"
    add w27, w25, #116
    mov w28, #2
    b 61f
6:  CSTR x0, "book.page_button.previous"
    add w27, w25, #43
    mov w28, #1
61: stp x29, x30, [sp, #-16]!
    bl _gui_trd
    mov x2, x0
    mov w0, #W_BUTTON
    mov w1, #NF_ACTIVE
    bl one
    mov x9, #KEY_BOOK
    add x9, x9, x28
    str x9, [x23, #NI_KEY]
    mov w10, #159
    mov w11, #23
    mov w12, #13
    stp w27, w10, [x23, #NI_RECT]
    stp w11, w12, [x23, #NI_RECT+8]
    str w24, [x23, #NI_ORDER]
    ldp x29, x30, [sp], #16
    ret
7:  mov w1, #NF_ACTIVE              ; the text has the focus while no button has it
    TAB x9, NT_FOCUS
    ldr w9, [x9]
    cmn w9, #1
    b.ne 71f
    orr w1, w1, #NF_FOCUS
71: mov w0, #W_EDIT
    b one
8:  stp w9, w10, [x23, #NI_RECT]
    stp w11, w12, [x23, #NI_RECT+8]
    str w24, [x23, #NI_ORDER]
    mov x9, #KEY_BOOK
    str x9, [x23, #NI_KEY]
    ldr x9, [x13, #TE_BUF]
    str x9, [x23, #NI_B]
    ret
