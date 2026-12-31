; The advancements of a server, for the screen (advui.s): packet 134 brings them with what the player has of them, and the server
; hears which tab is looked at and that the screen closed.
; Source: horizon-client/src/game/interface/advancements/mod.rs (remote_advancements), advancements_screen.rs (adv_view,
; advancements_removed), horizon-client/src/advancements.rs (Progress::counts, done), horizon-protocol/src/packets/play/advancements.rs,
; src/ids.rs. Main thread only.
;   _aw_open(): once, after _av_open. _aw_clear(): the connection is over or a new one begins; its toasts go too
;   _aw_on_update: listener of play.s for packet 134: fn(ctx, const u64 *fields, w2 packet id)
;   _aw_toast: fn(w0 frame, const SK *icon, cstr title): one was just reached and wants a toast. _aw_open sets _toast_advancement
; Not here: the dates.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "ui.inc"
.include "score.inc"

.set SB_SEEN_ADVANCEMENTS, 51       ; ids.rs play::serverbound
.set RB_SIZE, 32                    ; netbuf.s
.set WB_SIZE, 32
.set MOST, 16384                    ; MOST_REMOTE_ADVANCEMENTS
.set MOST_SENT, 65536               ; those behind it in one packet are not looked at
.set MOST_PASSES, 1024              ; a chain sent backwards may be this deep
.set MAX_TEXTURE, 200               ; bytes of a background's name

; fields of the packet, and of an advancement in it: layout of 134 in play.s
.set U_RESET, 0
.set U_ADDED, 8                     ; count, pointer, length
.set U_REMOVED, 32
.set U_PROGRESS, 56
.set U_SHOW, 80
.set E_ID, 0
.set E_HAS_PARENT, 16
.set E_PARENT, 24
.set E_HAS_DISPLAY, 40
.set E_TITLE, 48
.set E_DESC, 64
.set E_ICON, 80
.set E_FRAME, 96
.set E_FLAGS, 104
.set E_BACK, 112
.set E_REQ, 128                     ; count, pointer, length
.set E_X, 160
.set E_Y, 168
.set E_SIZE, 176

; WA: one advancement as the server sent it
.set WA_ID, 0                       ; cstr, malloc'd; 0 = taken away
.set WA_PARENT, 8                   ; cstr, malloc'd, or 0
.set WA_TITLE, 16                   ; CT*, or 0: it has no display
.set WA_DESC, 24
.set WA_BACK, 32                    ; cstr, malloc'd, or 0
.set WA_REQ, 40                     ; malloc'd copy of its requirements' elements, or 0
.set WA_REQLEN, 48
.set WA_GROUPS, 56                  ; u32
.set WA_GOT, 60                     ; u32
.set WA_HAVE, 64                    ; malloc'd copy of its criteria's elements, or 0
.set WA_HAVELEN, 72
.set WA_NHAVE, 80                   ; u32
.set WA_FRAME, 84
.set WA_FLAGS, 88                   ; AVF_*
.set WA_X, 92                       ; pixels
.set WA_Y, 96
.set WA_ICON, 112                   ; SK
.set WA_SIZE, 144

.globl _aw_toast
.zerofill __DATA,__common,_aw_toast,8,3
.zerofill __DATA,__bss,aw_recs,8,3
.zerofill __DATA,__bss,aw_n,4,2
.zerofill __DATA,__bss,aw_cap,4,2
.zerofill __DATA,__bss,aw_map,8,3   ; u32[mask + 1]: 0 or the number of a record + 1
.zerofill __DATA,__bss,aw_mask,4,2
.zerofill __DATA,__bss,aw_av,8,3    ; AV[] for the screen, in step with the records
.zerofill __DATA,__bss,aw_set,8,3   ; u64[mask + 1]: names by their hash, 0 = free
.zerofill __DATA,__bss,aw_smask,4,2
.zerofill __DATA,__bss,aw_sn,4,2
.zerofill __DATA,__bss,aw_out,WB_SIZE,4

.macro LDV r, s
    adrp x17, \s@PAGE
    ldr \r, [x17, \s@PAGEOFF]
.endm
.macro STV r, s
    adrp x17, \s@PAGE
    str \r, [x17, \s@PAGEOFF]
.endm
; r = WA* of the index in i
.macro WREC r, i
    LDV x16, aw_recs
    mov w17, #WA_SIZE
    umaddl \r, \i, w17, x16
.endm
; the elements of the list at x19 + at, each to the function f with x5 = ctx
.macro EACH layout, at, f, ctx=xzr
    ldr w3, [x19, #\at]
    ldp x1, x2, [x19, #\at+8]
    CSTR x0, "\layout"
    ADR x4, \f
    mov x5, \ctx
    mov x6, #0
    bl _play_each
.endm

.text
.p2align 2

FN _aw_open
    ADR x9, asked
    adrp x10, _av_srv@GOTPAGE
    ldr x10, [x10, _av_srv@GOTPAGEOFF]
    str x9, [x10]
    adrp x9, _toast_advancement@GOTPAGE
    ldr x9, [x9, _toast_advancement@GOTPAGEOFF]
    STV x9, _aw_toast
    ret
; without toast.s there are none
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                         ; the linker takes the first label of a section as a strong one, weak or not
.irp f, _toast_advancement, _toast_clear
    .globl \f
    .weak_definition \f
\f:
    ret
.endr
.text
.p2align 2

; asked(w0 AS_*, x1): AS_LIST -> x0 AV*, w1 how many
asked:
    cmp w0, #AS_LIST
    b.ne 1f
    LDV x0, aw_av
    LDV w1, aw_n
    ret
1:  cmp w0, #AS_OPEN
    b.eq words
    ; say(w0 AS_TAB with x1 = its id, or AS_CLOSED)
    ENTER
    mov w19, w0
    mov x20, x1
    ADR x21, aw_out
    mov x0, x21
    bl _nw_reset
    mov x0, x21
    cmp w19, #AS_TAB
    cset w1, ne                     ; OPENED_TAB 0, CLOSED_SCREEN 1
    bl _nw_varint
    cmp w19, #AS_TAB
    b.ne 2f
    mov x0, x21
    mov x1, x20
    bl _nw_str
2:  ldp x1, x2, [x21]
    mov w0, #SB_SEEN_ADVANCEMENTS
    bl _net_send
    LEAVE

; words(): the texts once more, for the language may be another one now
words:
    ENTER
    mov w19, #0
1:  LDV w9, aw_n
    cmp w19, w9
    b.hs 9f
    WREC x20, w19
    ldr x21, [x20, #WA_TITLE]
    cbz x21, 2f
    add x0, x21, #CT_DATA
    ldr w1, [x21, #CT_LEN]
    mov w2, #CTK_TEXT
    bl _sb_comp
    str x0, [x20, #WA_TITLE]
    mov x0, x21
    bl _sb_comp_free
    ldr x21, [x20, #WA_DESC]
    add x0, x21, #CT_DATA
    ldr w1, [x21, #CT_LEN]
    mov w2, #CTK_TEXT
    bl _sb_comp
    str x0, [x20, #WA_DESC]
    mov x0, x21
    bl _sb_comp_free
2:  add w19, w19, #1
    b 1b
9:  bl show
    LEAVE

FN _aw_clear
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _toast_clear
    ldp x29, x30, [sp], #16
clear:
    ENTER
    mov w19, #0
1:  LDV w9, aw_n
    cmp w19, w9
    b.hs 2f
    WREC x0, w19
    bl drop
    add w19, w19, #1
    b 1b
2:  STV wzr, aw_n
    LDV x0, aw_map
    STV xzr, aw_map
    bl _free
    LEAVE
; drop(WA*): takes it away with all it has
drop:
    ENTER
    mov x19, x0
.irp at, WA_ID, WA_PARENT, WA_BACK, WA_REQ, WA_HAVE
    ldr x0, [x19, #\at]
    bl _free
.endr
    ldr x0, [x19, #WA_TITLE]
    cbz x0, 1f
    bl _sb_comp_free
    ldr x0, [x19, #WA_DESC]
    bl _sb_comp_free
1:  add x0, x19, #WA_ICON
    bl _item_clear
    mov x0, x19
    mov x1, #WA_SIZE
    bl _bzero
    LEAVE

; ---------------------------------------------------------------- names

; map_for(w0 how many): an empty map with room for so many names. Leaves aw_mask
map_for:
    ENTER
    lsl w19, w0, #1
    orr w19, w19, #63
    clz w9, w19
    mov w10, #-1
    lsr w19, w10, w9                ; a power of two, less one
    LDV x0, aw_map
    bl _free
    add w0, w19, #1
    mov x1, #4
    bl _calloc
    cbz x0, Ldie
    STV x0, aw_map
    STV w19, aw_mask
    LEAVE
Ldie:
    b _abort                        ; out of memory
; place(x0 name, x1 length) -> x0 its u32 in the map, w1 index of its record or -1: then x0 is free for it
place:
    ENTER
    mov x19, x0
    mov x20, x1
    LDV x21, aw_map
    mov x0, #0
    mov w1, #-1
    cbz x21, 9f
    mov x0, x19
    mov x1, x20
    bl _rt_hash64
    mov w22, w0
1:  LDV w9, aw_mask
    and w22, w22, w9
    add x23, x21, w22, uxtw #2
    ldr w24, [x23]
    cbz w24, 3f
    sub w24, w24, #1
    WREC x9, w24
    ldr x25, [x9, #WA_ID]
    cbz x25, 2f
    mov x0, x25
    bl _strlen
    cmp x0, x20
    b.ne 2f
    mov x0, x25
    mov x1, x19
    mov x2, x20
    bl _memcmp
    cbnz w0, 2f
    mov x0, x23
    mov w1, w24
    b 9f
2:  add w22, w22, #1
    b 1b
3:  mov x0, x23
    mov w1, #-1
9:  LEAVE
; set_for(w0 how many): an empty set of names
set_for:
    ENTER
    lsl w19, w0, #1
    orr w19, w19, #63
    clz w9, w19
    mov w10, #-1
    lsr w19, w10, w9
    LDV x0, aw_set
    bl _free
    add w0, w19, #1
    mov x1, #8
    bl _calloc
    cbz x0, Ldie
    STV x0, aw_set
    STV w19, aw_smask
    STV wzr, aw_sn
    LEAVE
; in_set(x0 name, x1 length) -> w0 1 when it is in, x1 where it is or would be, x2 its hash. Two names with one hash of 64 bits
; count as one
in_set:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _rt_hash64
    cmp x0, #0
    cinc x2, x0, eq
    LDV x9, aw_set
    LDV w10, aw_smask
    and w11, w2, w10
1:  add x1, x9, w11, uxtw #3
    ldr x12, [x1]
    cbz x12, 2f
    cmp x12, x2
    b.eq 2f
    add w11, w11, #1
    and w11, w11, w10
    b 1b
2:  cmp x12, #0
    cset w0, ne
    ldp x29, x30, [sp], #16
    ret
; into_set(x0 name, x1 length)
into_set:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl in_set
    cbnz w0, 1f
    str x2, [x1]
    LDV w9, aw_sn
    add w9, w9, #1
    STV w9, aw_sn
1:  ldp x29, x30, [sp], #16
    ret
; copied(x0 bytes, x1 length) -> x0 malloc'd copy with a zero behind it
copied:
    ENTER
    mov x19, x0
    mov x20, x1
    add x0, x20, #1
    bl _malloc
    cbz x0, Ldie
    mov x21, x0
    mov x1, x19
    mov x2, x20
    bl _memcpy
    strb wzr, [x21, x20]
    mov x0, x21
    LEAVE

; ---------------------------------------------------------------- the packet

FN _aw_on_update
    ENTER
    mov x19, x1
    ldr w9, [x19, #U_RESET]
    cbz w9, 1f
    bl clear
1:  EACH "S", U_REMOVED, taken
    ; which of the added ones have their parent: first the names there are, then as many passes as it needs
    ldr w20, [x19, #U_ADDED]
    MOV32 w9, MOST_SENT
    cmp w20, w9
    csel w20, w20, w9, lo
    cbz w20, 6f
    mov w9, #E_SIZE
    umull x0, w20, w9
    bl _malloc
    cbz x0, Ldie
    mov x21, x0
    mov w0, w20
    mov x1, #1
    bl _calloc                      ; 1 = this one is taken
    cbz x0, Ldie
    mov x22, x0
    LDV w9, aw_n
    add w0, w9, w20
    bl set_for
    mov w23, #0
2:  LDV w9, aw_n
    cmp w23, w9
    b.hs 3f
    WREC x24, w23
    add w23, w23, #1
    ldr x0, [x24, #WA_ID]
    cbz x0, 2b
    bl _strlen
    mov x1, x0
    ldr x0, [x24, #WA_ID]
    bl into_set
    b 2b
3:  stp x20, x21, [sp, #-16]!
    mov x25, sp
    ldr w3, [x19, #U_ADDED]
    mov w3, w20
    ldp x1, x2, [x19, #U_ADDED+8]
    ADR x0, l_added
    ADR x4, noted
    mov x5, x25
    mov x6, #0
    bl _play_each
    add sp, sp, #16
    mov w0, w20
    mov x1, x21
    mov x2, x22
    bl passes
    ; now in the packet's order
    LDV w9, aw_n
    add w0, w9, w20
    bl grown
    mov w23, #0
4:  ldrb w9, [x22, w23, uxtw]
    cbz w9, 5f
    mov w9, #E_SIZE
    umaddl x0, w23, w9, x21
    bl added
5:  add w23, w23, #1
    cmp w23, w20
    b.lo 4b
    mov x0, x21
    bl _free
    mov x0, x22
    bl _free
6:  bl tidy
    EACH "S[S?l]", U_PROGRESS, progress, x19
    bl show
    LEAVE
.section __TEXT,__cstring,cstring_literals
l_added: .asciz "S?S?(NNTvi$&1S)[[S]]Bff"
.text

; taken(ctx, fields): a name that goes, with its progress
taken:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldp x0, x1, [x1]
    bl place
    tbnz w1, #31, 1f
    WREC x0, w1
    bl drop                         ; its place in the map stays, so that others are found behind it
1:  ldp x29, x30, [sp], #16
    ret
; noted(ctx {how many, where}, fields, w2 index)
noted:
    ldr x9, [x0, #8]
    mov w10, #E_SIZE
    umaddl x9, w2, w10, x9
    mov w10, #E_SIZE
1:  ldr x11, [x1], #8
    str x11, [x9], #8
    subs w10, w10, #8
    b.ne 1b
    ret
; passes(w0 how many, x1 E[], x2 u8 taken[]): AdvancementTree.addAll
passes:
    ENTER
    mov w19, w0
    mov x20, x1
    mov x21, x2
    mov w22, #MOST_PASSES
1:  mov w23, #0
    mov w24, #0                     ; some were taken in this pass
2:  ldrb w9, [x21, w23, uxtw]
    cbnz w9, 4f
    mov w9, #E_SIZE
    umaddl x25, w23, w9, x20
    ldr w9, [x25, #E_HAS_PARENT]
    cbz w9, 3f
    ldp x0, x1, [x25, #E_PARENT]
    bl in_set
    cbz w0, 4f
3:  LDV w9, aw_sn
    MOV32 w10, MOST
    cmp w9, w10
    b.lo 31f
    ldp x0, x1, [x25, #E_ID]
    bl in_set
    cbz w0, 4f
31: ldp x0, x1, [x25, #E_ID]
    bl into_set
    mov w9, #1
    strb w9, [x21, w23, uxtw]
    mov w24, #1
4:  add w23, w23, #1
    cmp w23, w19
    b.lo 2b
    subs w22, w22, #1
    b.eq 9f
    cbnz w24, 1b
9:  LEAVE

; grown(w0 records): room for so many, and a map for them. Those there are keep their places
grown:
    ENTER
    mov w19, w0
    LDV w9, aw_cap
    cmp w19, w9
    b.ls 1f
    LDV x0, aw_recs
    mov w9, #WA_SIZE
    umull x1, w19, w9
    bl _realloc
    cbz x0, Ldie
    STV x0, aw_recs
    STV w19, aw_cap
1:  mov w0, w19
    bl mapped
    LEAVE
; mapped(w0 room): the map of the records there are, with room for so many
mapped:
    ENTER
    bl map_for
    mov w20, #0
1:  LDV w9, aw_n
    cmp w20, w9
    b.hs 9f
    WREC x21, w20
    add w20, w20, #1
    ldr x0, [x21, #WA_ID]
    cbz x0, 1b
    bl _strlen
    mov x1, x0
    ldr x0, [x21, #WA_ID]
    bl place
    str w20, [x0]
    b 1b
9:  LEAVE

; added(E*): behind the others, in place of the one that had its name; that one's progress stays
added:
    ENTER RB_SIZE
    mov x19, x0
    LDV w20, aw_n
    WREC x21, w20
    mov x0, x21
    mov x1, #WA_SIZE
    bl _bzero
    ldp x0, x1, [x19, #E_ID]
    bl place
    mov x22, x0
    tbnz w1, #31, 1f
    WREC x23, w1
    ldp x9, x10, [x23, #WA_HAVE]
    ldr w11, [x23, #WA_NHAVE]
    stp x9, x10, [x21, #WA_HAVE]
    str w11, [x21, #WA_NHAVE]
    str xzr, [x23, #WA_HAVE]
    mov x0, x23
    bl drop
1:  add w9, w20, #1
    str w9, [x22]
    STV w9, aw_n
    ldp x0, x1, [x19, #E_ID]
    bl copied
    str x0, [x21, #WA_ID]
    ldr w9, [x19, #E_HAS_PARENT]
    cbz w9, 2f
    ldp x0, x1, [x19, #E_PARENT]
    bl copied
    str x0, [x21, #WA_PARENT]
2:  ldr w9, [x19, #E_REQ]
    str w9, [x21, #WA_GROUPS]
    ldp x0, x1, [x19, #E_REQ+8]
    str x1, [x21, #WA_REQLEN]
    bl copied
    str x0, [x21, #WA_REQ]
    ldr s0, [x19, #E_X]             ; floor(x * 28), floor(y * 27); no number is 0
    ldr s1, [x19, #E_Y]
    mov w9, #28
    mov w10, #27
    scvtf s2, w9
    scvtf s3, w10
    fmul s0, s0, s2
    fmul s1, s1, s3
    fcvtms w9, s0
    fcvtms w10, s1
    MOV32 w11, 1000000              ; far beyond any tree, and no sum of two runs over
    neg w12, w11
    cmp w9, w11
    csel w9, w9, w11, lt
    cmp w9, w12
    csel w9, w9, w12, gt
    cmp w10, w11
    csel w10, w10, w11, lt
    cmp w10, w12
    csel w10, w10, w12, gt
    stp w9, w10, [x21, #WA_X]
    ldr w9, [x19, #E_HAS_DISPLAY]
    cbz w9, 8f
    ldp x0, x1, [x19, #E_TITLE]
    mov w2, #CTK_TEXT
    bl _sb_comp
    str x0, [x21, #WA_TITLE]
    ldp x0, x1, [x19, #E_DESC]
    mov w2, #CTK_TEXT
    bl _sb_comp
    str x0, [x21, #WA_DESC]
    mov x0, sp
    ldp x1, x2, [x19, #E_ICON]
    bl _nb_init
    mov x0, sp
    add x1, x21, #WA_ICON
    bl _nb_template
    add x0, x21, #WA_ICON           ; under their saved names, as gui.s and model.s look for them
    bl _iw_item
    ldr w9, [x19, #E_FRAME]
    cmp w9, #2
    csel w9, w9, wzr, ls
    ldr w10, [x19, #E_FLAGS]
    mov w11, #AVF_SHOWN
    tst w10, #2
    mov w12, #AVF_TOAST
    csel w12, w12, wzr, ne
    orr w11, w11, w12
    tst w10, #4
    mov w12, #AVF_HIDDEN
    csel w12, w12, wzr, ne
    orr w11, w11, w12
    stp w9, w11, [x21, #WA_FRAME]
    tbz w10, #0, 8f
    ldp x0, x1, [x19, #E_BACK]
    bl texture
    str x0, [x21, #WA_BACK]
8:  mov x0, x21
    bl counted
    LEAVE
; texture(x0 name, x1 length) -> malloc'd cstr for _gui_texd: without minecraft:, and one that no file can have for what is no name
texture:
    ENTER
    mov x19, x0
    mov x20, x1
    cmp x20, #10
    b.lo 1f
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    cbnz w0, 1f
    add x19, x19, #10
    sub x20, x20, #10
1:  cbz x20, 7f
    cmp x20, #MAX_TEXTURE
    b.hi 7f
    mov x9, #0
    mov w12, #0                     ; the character before
2:  ldrb w10, [x19, x9]
    sub w11, w10, #'a'
    cmp w11, #26
    b.lo 4f
    sub w11, w10, #'0'
    cmp w11, #10
    b.lo 4f
    cmp w10, #'_'
    b.eq 4f
    cmp w10, #'-'
    b.eq 4f
    cmp w10, #'/'
    b.eq 4f
    cmp w10, #':'
    b.eq 4f
    cmp w10, #'.'
    b.ne 7f
    cmp w12, #'.'                   ; never up a folder
    b.eq 7f
4:  mov w12, w10
    add x9, x9, #1
    cmp x9, x20
    b.lo 2b
    b 8f
7:  CSTR x19, "missingno"
    mov x20, #9
8:  mov x0, x19
    mov x1, x20
    bl copied
    LEAVE

; tidy(): the records close up over those taken away
tidy:
    ENTER
    mov w19, #0
    mov w20, #0
1:  LDV w9, aw_n
    cmp w19, w9
    b.hs 3f
    WREC x1, w19
    ldr x9, [x1, #WA_ID]
    cbz x9, 2f
    WREC x0, w20
    add w20, w20, #1
    cmp x0, x1
    b.eq 2f
    mov x2, #WA_SIZE
    bl _memcpy
2:  add w19, w19, #1
    b 1b
3:  STV w20, aw_n
    mov w0, w20
    bl mapped
    LEAVE

; progress(the packet's fields, fields {name, criteria}): takes the place of all it had
progress:
    ENTER
    mov x21, x0
    mov x19, x1
    ldp x0, x1, [x19]
    bl place
    tbnz w1, #31, 9f
    WREC x20, w1
    ldr x0, [x20, #WA_HAVE]
    bl _free
    ldr w9, [x19, #16]
    str w9, [x20, #WA_NHAVE]
    ldp x0, x1, [x19, #24]
    str x1, [x20, #WA_HAVELEN]
    bl copied
    str x0, [x20, #WA_HAVE]
    mov x0, x20
    bl counted
    ldr w9, [x21, #U_RESET]
    cbnz w9, 9f
    ldr w9, [x21, #U_SHOW]
    cbz w9, 9f
    ldp w9, w10, [x20, #WA_GROUPS]
    cmp w9, #0
    ccmp w9, w10, #0, ne
    b.ne 9f
    ldr w9, [x20, #WA_FLAGS]
    tst w9, #AVF_TOAST
    b.eq 9f
    LDV x9, _aw_toast
    cbz x9, 9f
    ldr w0, [x20, #WA_FRAME]
    add x1, x20, #WA_ICON
    ldr x2, [x20, #WA_TITLE]
    ldr x2, [x2, #CT_TEXT]
    blr x9
9:  LEAVE
; counted(WA*): how many of its groups have a criterion that was obtained. Progress::counts
counted:
    ENTER
    mov x20, x0
    str wzr, [x20, #WA_GOT]
    ldr x9, [x20, #WA_HAVE]
    cbz x9, 9f
    ldr w0, [x20, #WA_NHAVE]
    cbz w0, 9f
    bl set_for
    CSTR x0, "S?l"
    ldp x1, x2, [x20, #WA_HAVE]
    ldr w3, [x20, #WA_NHAVE]
    ADR x4, obtained
    mov x6, #0
    bl _play_each
    CSTR x0, "[S]"
    ldp x1, x2, [x20, #WA_REQ]
    ldr w3, [x20, #WA_GROUPS]
    ADR x4, group
    mov x5, x20
    mov x6, #0
    bl _play_each
9:  LEAVE
obtained: ; (ctx, fields {name, has a date, date})
    ldr w9, [x1, #16]
    cbz w9, 1f
    ldp x0, x1, [x1]
    b into_set
1:  ret
group: ; (WA*, fields {names})
    ENTER
    mov x19, x1
    mov x20, x0
    stp xzr, xzr, [sp, #-16]!
    mov x21, sp
    EACH "S", 0, any, x21
    ldr w9, [sp], #16
    ldr w10, [x20, #WA_GOT]
    add w10, w10, w9
    str w10, [x20, #WA_GOT]
    LEAVE
any: ; (u32 *found, fields {name})
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldp x0, x1, [x1]
    bl in_set
    ldr x9, [sp, #16]
    cbz w0, 1f
    str w0, [x9]
1:  ldp x29, x30, [sp], #32
    ret

; show(): the screen's list from the records
show:
    ENTER
    LDV w19, aw_n
    LDV x0, aw_av
    mov w9, #AV_SIZE
    umull x1, w19, w9
    add x1, x1, #AV_SIZE            ; never nothing
    bl _realloc
    cbz x0, Ldie
    STV x0, aw_av
    mov x20, x0
    mov w21, #0
1:  cmp w21, w19
    b.hs 3f
    WREC x22, w21
    mov w9, #AV_SIZE
    umaddl x23, w21, w9, x20
    ldr x9, [x22, #WA_ID]
    str x9, [x23, #AV_ID]
    ldp x9, x10, [x22, #WA_TITLE]
    cbz x9, 2f
    ldr x9, [x9, #CT_TEXT]
    ldr x10, [x10, #CT_TEXT]
2:  stp x9, x10, [x23, #AV_TITLE]
    ldr x9, [x22, #WA_BACK]
    str x9, [x23, #AV_BACK]
    ldp q0, q1, [x22, #WA_ICON]     ; borrowed from the record
    stp q0, q1, [x23, #AV_ICON]
    mov x9, #-1
    stp x9, x9, [x23, #AV_PARENT]   ; AV_KID, AV_NEXT, AV_UP as well
    str w9, [x23, #AV_LAST]
    ldp w9, w10, [x22, #WA_X]
    stp w9, w10, [x23, #AV_X]
    ldp w9, w10, [x22, #WA_FRAME]
    ldp w11, w12, [x22, #WA_GROUPS]
    stp w12, w11, [x23, #AV_GOT]
    orr w10, w10, #AVF_VISIBLE      ; a server sends only what may be seen
    orr w13, w10, #AVF_DONE
    cmp w11, #0
    ccmp w11, w12, #0, ne
    csel w10, w13, w10, eq
    stp w9, w10, [x23, #AV_FRAME]
    add w21, w21, #1
    b 1b
    ; who belongs to whom
3:  mov w21, #0
4:  cmp w21, w19
    b.hs 9f
    WREC x22, w21
    mov w9, #AV_SIZE
    umaddl x23, w21, w9, x20
    ldr x24, [x22, #WA_PARENT]
    cbz x24, 7f
    mov x0, x24
    bl _strlen
    mov x1, x0
    mov x0, x24
    bl place
    tbnz w1, #31, 6f
    str w1, [x23, #AV_PARENT]
    mov w9, #AV_SIZE
    umaddl x25, w1, w9, x20
    ldr w10, [x25, #AV_LAST]
    str w21, [x25, #AV_LAST]
    tbnz w10, #31, 5f
    umaddl x25, w10, w9, x20
    str w21, [x25, #AV_NEXT]
    b 7f
5:  str w21, [x25, #AV_KID]
    b 7f
6:  str wzr, [x23, #AV_FLAGS]       ; its parent was taken away: it is on no tree, and no root
7:  add w21, w21, #1
    b 4b
9:  LEAVE
