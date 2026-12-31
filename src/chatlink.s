; chatlink.s: messages of a server in the chat: their colors, and which component a place in one came from, so that its hover
; text and its click can be found again
; Horizon: horizon-client-render/src/chat.rs (style_at), horizon-client/src/game/interface/chat.rs (chat_click, click_url)
; screens.s keeps messages as text with section-sign codes. play.s gives plain text and says which stretch of it was made from which
; component (PP). remote.s hands both to LQ_SAY, which puts the styles of the components in, and here a copy of them stays as long as
; the message does. screens.s asks through _ui_link: fn(w0 LQ_*, x1, x2, x3). Main thread.
;   _chl_init()                         sets _ui_link and _play_coded. Once
;   _chl_coded(out, x1 cap, x2 tag, x3 length) -> x0 bytes: a component of a packet as text with the codes of its styles
;   _chl_opener: fn(cstr) or 0          opens a link in place of the browser, for tests
; What comes from a server never opens anything by itself: LQ_OPEN is for the button of the question alone.
.include "macros.inc"
.include "contract.inc"
.include "ui.inc"
.include "score.inc"

.set SLOTS, 100                     ; screens.s MSGS
.set MAXTAGS, 0x10000               ; bytes of components kept for one message, those beyond it have no links
.set TEXTCAP, 8192
.set LK_SIZE, 32                    ; complink.s
.set NI_SIZE, 32                    ; nbt.s
.set NV_PTR, 0
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_SIZE, 48
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10

.globl _chl_opener
.zerofill __DATA,__common,_chl_opener,8,3
.zerofill __DATA,__bss,cl_msg,SLOTS*8,3     ; PP of each message, its entries and their components in one block; or 0
.zerofill __DATA,__bss,cl_new,4,2           ; the slot of the newest message + 1, 0 = its components have come
.zerofill __DATA,__bss,cl_text,TEXTCAP,3
.set SAYCAP, 8192
.zerofill __DATA,__bss,cl_say,SAYCAP,3
.comm _play_coded, 8, 3
.zerofill __DATA,__bss,cl_lk,LK_SIZE,3
.zerofill __DATA,__bss,cl_page,TEXTCAP,3    ; the page of a book that is open
.zerofill __DATA,__bss,cl_pe,PE_SIZE,3      ; and its component, which is ours to free

.text
.p2align 2
FN _chl_init
    ADR x9, _ui_link
    ADR x10, link
    str x10, [x9]
    ADR x9, _play_coded
    ADR x10, _chl_coded
    str x10, [x9]
    ret

FN _chl_coded
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, x2
    mov x1, x3
    mov w2, #CTK_TEXT
    bl _sb_comp
    mov x21, x0
    mov x0, x19
    ldr x1, [x21, #CT_TEXT]
    mov x2, x20
    bl _strlcpy
    mov x0, x21
    bl _sb_comp_free
    mov x0, x19
    bl _strlen
    LEAVE

link:
    cmp w0, #LQ_NEW
    b.eq q_new
    cmp w0, #LQ_CLEAR
    b.eq q_clear
    cmp w0, #LQ_SAY
    b.eq q_say
    cmp w0, #LQ_HIT
    b.eq q_hit
    cmp w0, #LQ_OPEN
    b.eq q_open
    cmp w0, #LQ_PAGE
    b.eq q_page
    cmp w0, #LQ_PAGEHIT
    b.eq q_pagehit
    mov x0, #0
    ret

; q_new(w1 slot): another message takes that slot
q_new:
    cmp w1, #SLOTS
    b.hs 1f
    ADR x9, cl_new
    add w10, w1, #1
    str w10, [x9]
    ADR x9, cl_msg
    add x9, x9, w1, uxtw #3
    ldr x0, [x9]
    str xzr, [x9]
    cbz x0, 1f
    b _free
1:  ret

q_clear:
    ENTER
    ADR x19, cl_msg
    mov w20, #SLOTS
1:  ldr x0, [x19]
    str xzr, [x19], #8
    bl _free
    subs w20, w20, #1
    b.ne 1b
    ADR x9, cl_new
    str wzr, [x9]
    LEAVE

; q_say(x1 cstr, w2 flags, x3 const PP*): a message goes into the chat. Its parts lie in it one after the other
q_say:
    ENTER PP_SIZE+8
    mov x19, x1
    mov w20, w2
    mov x21, x3
    mov x0, x19
    bl _strlen
    mov x22, x0
    ADR x23, cl_say                 ; write here
    ADR x24, cl_say
    add x24, x24, #SAYCAP >> 12, lsl #12
    sub x24, x24, #1
    mov x25, #0                     ; bytes of the text that are done
    str wzr, [sp, #PP_N]
    add x27, sp, #PP_LIST
    ldr w26, [x21, #PP_N]
    mov w9, #PP_MAX
    cmp w26, w9
    csel w26, w26, w9, ls
    add x21, x21, #PP_LIST
1:  cbz w26, 5f
    sub w26, w26, #1
    ldp w9, w10, [x21, #PE_START]
    cmp x9, x25
    b.lo 4f
    cmp x10, x9
    b.lo 4f
    cmp x10, x22
    b.hi 4f
    ldr x0, [x21, #PE_TAG]
    ldr w1, [x21, #PE_LEN]
    cbz x0, 4f
    cbz w1, 4f
    str x0, [x27, #PE_TAG]
    str w1, [x27, #PE_LEN]
    mov w28, w10
    add x0, x19, x25                ; what stands before it
    sub x1, x9, x25
    bl put
    mov x25, x28
    ldr x0, [x21, #PE_TAG]
    ldr w1, [x21, #PE_LEN]
    mov w2, #CTK_TEXT
    bl _sb_comp
    mov x28, x0
    ADR x9, cl_say
    sub x9, x23, x9
    str w9, [x27, #PE_START]
    ldr x0, [x28, #CT_TEXT]
    bl _strlen
    mov x1, x0
    ldr x0, [x28, #CT_TEXT]
    bl put
    ADR x9, cl_say
    sub x9, x23, x9
    str w9, [x27, #PE_END]
    add x27, x27, #PE_SIZE
    ldr w9, [sp, #PP_N]
    add w9, w9, #1
    str w9, [sp, #PP_N]
    mov x0, x28
    bl _sb_comp_free
4:  add x21, x21, #PE_SIZE
    b 1b
5:  add x0, x19, x25
    sub x1, x22, x25
    bl put
    strb wzr, [x23]
    ADR x0, cl_say
    mov w1, w20
    bl _ui_chat
    mov x1, sp
    bl keep_parts
    LEAVE
; put(x0 text, x1 bytes, x23 where, x24 the last byte of the room). Leaf
put:
    cbz x1, 2f
1:  cmp x23, x24
    b.hs 2f
    ldrb w9, [x0], #1
    strb w9, [x23], #1
    subs x1, x1, #1
    b.ne 1b
2:  ret

; keep_parts(x1 const PP*): the components of the message that came last. Copies them
keep_parts:
    ENTER
    mov x19, x1
    ADR x9, cl_new
    ldr w20, [x9]
    str wzr, [x9]
    cbz w20, 9f
    sub w20, w20, #1
    cbz x19, 9f
    ldr w21, [x19, #PP_N]
    cbz w21, 9f
    cmp w21, #PP_MAX
    b.hi 9f
    mov w22, #0                     ; bytes of all that fit
    add x9, x19, #PP_LIST
    mov w10, w21
    MOV32 w12, MAXTAGS
1:  ldr w11, [x9, #PE_LEN]
    cmp w11, w12
    b.hi 2f
    add w13, w22, w11
    cmp w13, w12
    csel w22, w13, w22, ls
2:  add x9, x9, #PE_SIZE
    subs w10, w10, #1
    b.ne 1b
    add x0, x22, #PP_SIZE
    bl _malloc
    cbz x0, 9f
    mov x23, x0
    str wzr, [x23, #PP_N]
    add x24, x23, #PP_LIST          ; next entry
    add x25, x23, #PP_SIZE          ; its bytes
    add x26, x25, x22               ; their end
    add x27, x19, #PP_LIST
3:  cbz w21, 5f
    sub w21, w21, #1
    ldr x1, [x27, #PE_TAG]
    ldr w28, [x27, #PE_LEN]
    ldr x9, [x27, #PE_START]        ; and PE_END
    add x27, x27, #PE_SIZE
    cbz x1, 3b
    cbz w28, 3b
    sub x10, x26, x25
    cmp x28, x10
    b.hi 3b
    str x25, [x24, #PE_TAG]
    str w28, [x24, #PE_LEN]
    str x9, [x24, #PE_START]
    add x24, x24, #PE_SIZE
    ldr w9, [x23, #PP_N]
    add w9, w9, #1
    str w9, [x23, #PP_N]
    mov x0, x25
    mov x2, x28
    bl _memcpy
    add x25, x25, x28
    b 3b
5:  ADR x9, cl_msg
    str x23, [x9, w20, uxtw #3]
9:  LEAVE

; q_hit(w1 slot, x2 cstr the message as it is kept, x3 a place in it) -> x0 const LK* (complink.s), or 0
q_hit:
    ENTER
    cmp w1, #SLOTS
    b.hs 8f
    mov x19, x2
    mov x20, x3
    ADR x9, cl_msg
    ldr x21, [x9, w1, uxtw #3]
    cbz x21, 8f
    ldr w22, [x21, #PP_N]
    add x21, x21, #PP_LIST
    sub x9, x20, x19
1:  cbz w22, 8f
    ldp w23, w24, [x21, #PE_START]
    cmp x9, x23
    b.lo 2f
    cmp x9, x24
    b.lo 3f
2:  add x21, x21, #PE_SIZE
    sub w22, w22, #1
    b 1b
    ; The language or a pack may have changed since the text was made: then the same byte would be another part
3:  ADR x0, cl_text
    mov x1, #TEXTCAP
    ldr x2, [x21, #PE_TAG]
    ldr w3, [x21, #PE_LEN]
    bl _play_text
    ADR x9, cl_text
    add x10, x19, x23
    add x11, x19, x24
4:  bl skip                         ; the message has codes, cl_text only those of the text itself
    mov x14, x10
    mov x10, x9
    bl skip
    mov x9, x10
    mov x10, x14
    cmp x10, x11
    b.hs 5f
    ldrb w12, [x10], #1
    cbz w12, 5f                     ; the message was cut there
    ldrb w13, [x9], #1
    cmp w12, w13
    b.eq 4b
    b 8f
5:  add x10, x19, x23               ; bytes before the place that are no codes
    mov x2, #0
6:  bl skip
    cmp x10, x20
    b.hs 7f
    add x10, x10, #1
    add x2, x2, #1
    b 6b
7:  ldr x0, [x21, #PE_TAG]
    ldr w1, [x21, #PE_LEN]
    ADR x3, cl_lk
    bl _link_at
    cbz w0, 8f
    ADR x0, cl_lk
    LEAVE
8:  mov x0, #0
    LEAVE

; q_pagehit(x2 cstr from q_page, x3 a place in it) -> x0 const LK*, or 0
q_pagehit:
    ENTER
    mov x19, x2
    mov x20, x3
    ADR x21, cl_pe
    ldr x9, [x21, #PE_TAG]
    cbz x9, 8b
    mov x23, #0
    mov x24, #TEXTCAP
    b 3b

; q_page(x1 const SK*, w2 page) -> x0 cstr, w1 pages, w2 the nearest page. books.rs view_pages: a written book's pages are
; components, those of a book and quill plain text. Either may stand in a compound as `raw`
q_page:
    ENTER NI_SIZE+3*NV_SIZE
    mov x19, x1
    mov w20, w2
    ADR x21, cl_pe
    ldr x0, [x21, #PE_TAG]
    str xzr, [x21, #PE_TAG]
    bl _free
    ADR x22, cl_page
    strb wzr, [x22]
    mov w23, #0                     ; pages
    mov x0, x19
    CSTR x1, "minecraft:written_book_content"
    add x2, sp, #NI_SIZE
    bl _item_comp_get
    cbnz w0, 1f
    mov x0, x19
    CSTR x1, "minecraft:writable_book_content"
    add x2, sp, #NI_SIZE
    bl _item_comp_get
1:  cmp w0, #TAG_COMPOUND
    b.ne 9f
    add x0, sp, #NI_SIZE+NV_SIZE
    add x1, sp, #NI_SIZE
    CSTR x2, "pages"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 9f
    ldr w23, [sp, #NI_SIZE+NV_SIZE+NV_COUNT]
    cmp w23, #0
    b.le 8f
    sub w9, w23, #1
    cmp w20, w9
    csel w20, w20, w9, lt
    cmp w20, #0
    csel w20, w20, wzr, gt
    mov x0, sp
    add x1, sp, #NI_SIZE+NV_SIZE
    bl _nbtr_iter
    mov w24, w20
2:  mov x0, sp
    add x1, sp, #NI_SIZE
    bl _nbtr_next
    cbz w0, 9f
    subs w24, w24, #1
    b.ge 2b
    add x25, sp, #NI_SIZE           ; the page
    cmp w0, #TAG_COMPOUND
    b.ne 3f
    add x0, sp, #NI_SIZE+2*NV_SIZE
    mov x1, x25
    CSTR x2, "raw"
    bl _nbtr_get
    cbz w0, 3f
    add x25, sp, #NI_SIZE+2*NV_SIZE
3:  ldp x26, x9, [x25, #NV_PTR]     ; as a packet has it: the type, then what it holds, and NV_PTR is behind the
    ldr w10, [x25, #NV_TYPE]        ; length of a string and behind the type and length of a list
    sub x11, x26, #2
    cmp w10, #TAG_STRING
    csel x26, x11, x26, eq
    sub x11, x26, #5
    cmp w10, #TAG_LIST
    csel x26, x11, x26, eq
    sub x27, x9, x26
    add x0, x27, #1
    bl _malloc
    cbz x0, 9f
    str x0, [x21, #PE_TAG]
    add w9, w27, #1
    str w9, [x21, #PE_LEN]
    ldr w9, [x25, #NV_TYPE]
    strb w9, [x0], #1
    mov x1, x26
    mov x2, x27
    bl _memcpy
    mov x0, x22
    mov x1, #TEXTCAP
    ldr x2, [x21, #PE_TAG]
    ldr w3, [x21, #PE_LEN]
    bl _chl_coded
    b 9f
8:  mov w23, #0
9:  mov x0, x22
    mov w1, w23
    cmp w23, #0
    csel w2, w20, wzr, gt
    LEAVE

; skip(x10): over the section-sign codes there. Clobbers w12
skip:
    ldrb w12, [x10]
    cmp w12, #0xc2
    b.ne 1f
    ldrb w12, [x10, #1]
    cmp w12, #0xa7
    b.ne 1f
    ldrb w12, [x10, #2]
    cbz w12, 1f
    add x10, x10, #3
    b skip
1:  ret

; q_open(x1 cstr): the browser opens it. The player has said yes to exactly this text
q_open:
    ENTER
    mov x19, x1
    mov x0, x19
    CSTR x1, "http://"
    mov x2, #7
    bl _strncasecmp
    cbz w0, 1f
    mov x0, x19
    CSTR x1, "https://"
    mov x2, #8
    bl _strncasecmp
    cbnz w0, 9f
1:  ADR x9, _chl_opener
    ldr x9, [x9]
    cbz x9, 2f
    mov x0, x19
    blr x9
    LEAVE
2:
.ifdef HARNESS
    sub sp, sp, #16                 ; a game under test only says what it would open
    str x19, [sp]
    CSTR x0, "link %s\n"
    bl _printf
    add sp, sp, #16
.else
    bl _objc_autoreleasePoolPush
    mov x20, x0
    CLS x0, NSString
    mov x2, x19
    MSG "stringWithUTF8String:"
    cbz x0, 3f
    mov x2, x0
    CLS x0, NSURL
    MSG "URLWithString:"
    cbz x0, 3f
    mov x21, x0
    CLS x0, NSWorkspace
    MSG "sharedWorkspace"
    mov x2, x21
    MSG "openURL:"
3:  mov x0, x20
    bl _objc_autoreleasePoolPop
.endif
9:  LEAVE
