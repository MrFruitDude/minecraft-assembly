; Texts of resource packs: assets/<name space>/lang/en_us.json of every active pack over the game's own.
; Follows crates/horizon-client-core/src/lang.rs (load_with, read_lang_file, supported_formats, apply_deprecated) and
; the lenient reader of crates/horizon-world/src/datafix/json.rs.
;
;   _lang_reload(): after _rp_apply. Main thread. Sets _lang_over, which _lang_get asks first (any thread)
;
; Without packs, or when none has a text, _lang_over is 0. A text that was given out stays valid until the game ends:
; what was read is kept, and used again when the same packs are chosen again.
.include "macros.inc"
.include "contract.inc"
.include "respack.inc"

.set MAX_LANG, 0x400000             ; bytes of one file
.set MAX_ALL, 0x1000000             ; of all of them
.set MAX_DEPTH, 255                 ; of brackets, as in the game
.set MAXT, 512                      ; files

; LG: one reading of the packs
.set LG_NEXT, 0
.set LG_HASH, 8
.set LG_BYTES, 16                   ; of all files
.set LG_TAB, 24                     ; {cstr key, cstr text or 0}[mask + 1], key 0 = empty
.set LG_MASK, 32
.set LG_ARENA, 40
.set LG_SIZE, 48

; TX: one file
.set TX_DATA, 0
.set TX_LEN, 8
.set TX_UNDER, 16                   ; its name space comes before "minecraft": the game's own texts win
.set TX_SIZE, 24

; LS: a file being read
.set LS_CUR, 0
.set LS_END, 8
.set LS_OUT, 16                     ; where the next text goes
.set LS_PEND, 24                    ; {key, text} for the next entry
.set LS_STOP, 32                    ; 1 behind a value that is no text: nothing after it counts
.set LS_SIZE, 48

.zerofill __DATA,__bss,lg_all,8,3
.zerofill __DATA,__bss,lg_cur,8,3
.zerofill __DATA,__bss,texts,MAXT*TX_SIZE,3
.zerofill __DATA,__bss,paths,RP_SPACES*8,3
.text
.p2align 2

; ---------------------------------------------------------------- the table

; slot(x0 LG*, x1 key, x2 length) -> x0 its place in the table, or the empty one where it belongs. MT
slot:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x0, x1
    mov x1, x2
    bl _rt_hash64
    eor x22, x0, x0, lsr #32
    ldp x23, x24, [x19, #LG_TAB]
1:  and x22, x22, x24
    add x25, x23, x22, lsl #4
    ldr x26, [x25]
    cbz x26, 2f
    mov x0, x26
    mov x1, x20
    mov x2, x21
    bl _strncmp
    add x22, x22, #1
    cbnz w0, 1b
    ldrb w9, [x26, x21]
    cbnz w9, 1b
2:  mov x0, x25
    LEAVE

; over(cstr key) -> cstr or 0, for _lang_get. MT
over:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _strlen
    mov x2, x0
    ldr x1, [sp, #16]
    ADR x0, lg_cur
    ldar x0, [x0]
    bl slot
    ldr x0, [x0, #8]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- reading a file

; ws(x19 LS*) -> w0 the next character behind spaces and comments, not taken; -1 at the end, -2 in an open comment
ws:
    ldp x9, x10, [x19]
1:  cmp x9, x10
    b.hs 7f
    ldrb w0, [x9]
    cmp w0, #' '
    ccmp w0, #'\n', #4, ne
    ccmp w0, #'\t', #4, ne
    ccmp w0, #'\r', #4, ne
    b.eq 2f
    cmp w0, #'#'
    b.eq 3f
    cmp w0, #'/'
    b.ne 8f
    add x11, x9, #1
    cmp x11, x10
    b.hs 8f
    ldrb w11, [x11]
    cmp w11, #'/'
    b.eq 3f
    cmp w11, #'*'
    b.ne 8f
    add x9, x9, #2
4:  add x11, x9, #1
    cmp x11, x10
    b.hs 6f
    ldrb w11, [x9], #1
    cmp w11, #'*'
    b.ne 4b
    ldrb w11, [x9]
    cmp w11, #'/'
    b.ne 4b
2:  add x9, x9, #1
    b 1b
3:  cmp x9, x10
    b.hs 1b
    ldrb w11, [x9], #1
    cmp w11, #'\n'
    ccmp w11, #'\r', #4, ne
    b.ne 3b
    b 1b
6:  mov w0, #-2
    b 8f
7:  mov w0, #-1
8:  str x9, [x19, #LS_CUR]
    ret

; copy(x9 from, x10 end, x11 to): one character of at least 0x80. Takes it whole when it is good UTF-8, else one byte
; and puts U+FFFD. Uses x12-x17
copy:
    ldrb w12, [x9]
    sub x13, x10, x9                ; bytes left
    mov w14, #0x80                  ; range of the second byte
    mov w15, #0xbf
    mov w16, #2
    sub w17, w12, #0xc2
    cmp w17, #0xe0-0xc2
    b.lo 1f
    mov w16, #3
    mov w17, #0xa0
    cmp w12, #0xe0
    csel w14, w17, w14, eq
    mov w17, #0x9f
    cmp w12, #0xed
    csel w15, w17, w15, eq
    and w17, w12, #0xf0
    cmp w17, #0xe0
    b.eq 1f
    mov w16, #4
    mov w17, #0x90
    cmp w12, #0xf0
    csel w14, w17, w14, eq
    mov w17, #0x8f
    cmp w12, #0xf4
    csel w15, w17, w15, eq
    sub w17, w12, #0xf0
    cmp w17, #5
    b.hs 8f
1:  cmp x13, x16
    b.lo 8f
    ldrb w17, [x9, #1]
    cmp w17, w14
    b.lo 8f
    cmp w17, w15
    b.hi 8f
    mov w14, #2
2:  cmp w14, w16
    b.hs 3f
    ldrb w17, [x9, x14]
    and w17, w17, #0xc0
    cmp w17, #0x80
    b.ne 8f
    add w14, w14, #1
    b 2b
3:  ldrb w17, [x9], #1
    strb w17, [x11], #1
    subs w16, w16, #1
    b.ne 3b
    ret
8:  add x9, x9, #1
    mov w12, #0xfffd
    ; falls through
; utf8(w12 character, x11 to). Uses w13
utf8:
    cmp w12, #0x80
    b.hs 1f
    strb w12, [x11], #1
    ret
1:  cmp w12, #0x800
    b.hs 2f
    lsr w13, w12, #6
    orr w13, w13, #0xc0
    strb w13, [x11], #1
    b 5f
2:  lsr w13, w12, #16
    cbnz w13, 3f
    lsr w13, w12, #12
    orr w13, w13, #0xe0
    strb w13, [x11], #1
    b 4f
3:  lsr w13, w12, #18
    orr w13, w13, #0xf0
    strb w13, [x11], #1
    ubfx w13, w12, #12, #6
    orr w13, w13, #0x80
    strb w13, [x11], #1
4:  ubfx w13, w12, #6, #6
    orr w13, w13, #0x80
    strb w13, [x11], #1
5:  and w13, w12, #0x3f
    orr w13, w13, #0x80
    strb w13, [x11], #1
    ret

; hex4(x9 from, x10 end) -> w12, or -1. Uses x13, x14
hex4:
    sub x13, x10, x9
    mov w12, #-1
    cmp x13, #4
    b.lo 9f
    mov w12, #0
    mov w14, #4
1:  ldrb w13, [x9], #1
    sub w13, w13, #'0'
    cmp w13, #10
    b.lo 2f
    add w13, w13, #'0'
    orr w13, w13, #0x20
    sub w13, w13, #'a'
    cmp w13, #6
    b.hs 8f
    add w13, w13, #10
2:  orr w12, w13, w12, lsl #4
    subs w14, w14, #1
    b.ne 1b
    ret
8:  mov w12, #-1
9:  ret

; quoted(x19 LS*, w0 quote; it is the next character) -> x0 the text as a cstr, or 0
quoted:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldp x9, x10, [x19]
    ldr x11, [x19, #LS_OUT]
    str x11, [sp, #16]
    mov w8, w0
    add x9, x9, #1
1:  cmp x9, x10
    b.hs 8f
    ldrb w12, [x9]
    cmp w12, w8
    b.eq 7f
    cmp w12, #'\\'
    b.eq 2f
    tbnz w12, #7, 11f
    strb w12, [x11], #1
    add x9, x9, #1
    b 1b
11: bl copy
    b 1b
2:  add x9, x9, #1
    cmp x9, x10
    b.hs 8f
    ldrb w12, [x9]
    tbnz w12, #7, 11b               ; the backslash counts nothing
    add x9, x9, #1
    cmp w12, #'u'
    b.eq 3f
    mov w13, #'\t'
    cmp w12, #'t'
    csel w12, w13, w12, eq
    mov w13, #8
    cmp w12, #'b'
    csel w12, w13, w12, eq
    mov w13, #'\n'
    cmp w12, #'n'
    csel w12, w13, w12, eq
    mov w13, #'\r'
    cmp w12, #'r'
    csel w12, w13, w12, eq
    mov w13, #12
    cmp w12, #'f'
    csel w12, w13, w12, eq
    strb w12, [x11], #1
    b 1b
3:  bl hex4
    tbnz w12, #31, 8f
    lsr w13, w12, #11
    cmp w13, #0x1b
    b.ne 5f
    tbnz w12, #10, 4f               ; the second half alone
    ; the first half: with the second half right behind it one character
    sub x13, x10, x9
    cmp x13, #6
    b.lo 4f
    ldrh w13, [x9]
    mov w14, #0x755c                ; \u
    cmp w13, w14
    b.ne 4f
    mov w15, w12
    mov x16, x9
    add x9, x9, #2
    bl hex4
    tbnz w12, #31, 8f
    lsr w13, w12, #10
    cmp w13, #0x37
    b.ne 41f
    ubfiz w15, w15, #10, #10
    and w12, w12, #0x3ff
    orr w12, w12, w15
    add w12, w12, #0x10, lsl #12
    b 5f
41: mov x9, x16
4:  mov w12, #0xfffd
5:  bl utf8
    b 1b
7:  add x9, x9, #1
    str x9, [x19, #LS_CUR]
    strb wzr, [x11], #1
    str x11, [x19, #LS_OUT]
    ldr x0, [sp, #16]
    b 9f
8:  mov x0, #0
9:  ldp x29, x30, [sp], #32
    ret

; bare(x19 LS*) -> x0 the text without quotes that starts here, as a cstr, or 0 when there is none
bare:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldp x9, x10, [x19]
    ldr x11, [x19, #LS_OUT]
    str x11, [sp, #16]
1:  cmp x9, x10
    b.hs 3f
    ldrb w12, [x9]
    tbnz w12, #7, 2f
.irp c, '/', '\\', ';', '#', '=', '{', '}', '[', ']', ':', ',', ' ', '\t', 12, '\r', '\n'
    cmp w12, #\c
    b.eq 3f
.endr
    strb w12, [x11], #1
    add x9, x9, #1
    b 1b
2:  bl copy
    b 1b
3:  ldr x0, [sp, #16]
    cmp x11, x0
    b.eq 8f
    str x9, [x19, #LS_CUR]
    strb wzr, [x11], #1
    str x11, [x19, #LS_OUT]
    b 9f
8:  mov x0, #0
9:  ldp x29, x30, [sp], #32
    ret

; value(x19 LS*, w0 how deep) -> w0 1 a text at x1 (numbers and true and false too), 0 something else, -1 broken
value:
    ENTER
    mov w20, w0
    cmp w0, #MAX_DEPTH
    b.hi 8f
    bl ws
    tbnz w0, #31, 8f
    cmp w0, #'{'
    b.eq 5f
    cmp w0, #'['
    b.eq 6f
    cmp w0, #'"'
    mov w17, #'\''
    ccmp w0, w17, #4, ne
    b.ne 1f
    bl quoted
    cbz x0, 8f
    mov x1, x0
    mov w0, #1
    b 9f
1:  bl bare
    cbz x0, 8f
    mov x21, x0
    CSTR x1, "null"
    bl _strcasecmp
    cbz w0, 7f
.irp w, "true", "false"
    mov x0, x21
    CSTR x1, \w
    bl _strcasecmp
    cbnz w0, 2f
    mov x0, x21
    CSTR x1, \w
    bl _strcpy
2:
.endr
    mov x1, x21
    mov w0, #1
    b 9f
5:  mov w0, w20
    bl object
    tbnz w0, #31, 8f
    b 7f
6:  ldr x9, [x19, #LS_CUR]
    add x9, x9, #1
    str x9, [x19, #LS_CUR]
    bl ws
    cmp w0, #']'
    b.eq 65f
61: bl ws
    tbnz w0, #31, 8f
    cmp w0, #']'
    b.eq 65f
    cmp w0, #','
    mov w17, #';'
    ccmp w0, w17, #4, ne
    b.eq 62f                        ; nothing between two commas is a null
    add w0, w20, #1
    bl value
    tbnz w0, #31, 8f
    bl ws
    cmp w0, #']'
    b.eq 65f
    cmp w0, #','
    mov w17, #';'
    ccmp w0, w17, #4, ne
    b.ne 8f
62: ldr x9, [x19, #LS_CUR]
    add x9, x9, #1
    str x9, [x19, #LS_CUR]
    b 61b
65: ldr x9, [x19, #LS_CUR]
    add x9, x9, #1
    str x9, [x19, #LS_CUR]
7:  mov w0, #0
    b 9f
8:  mov w0, #-1
9:  LEAVE

; object(x19 LS*, w0 how deep; the bracket is next) -> w0 0, or -1 when it is broken. The entries of the outermost one go
; to LS_PEND
object:
    ENTER
    mov w20, w0
    ldr x9, [x19, #LS_CUR]
    add x9, x9, #1
    str x9, [x19, #LS_CUR]
    bl ws
    cmp w0, #'}'
    b.eq 7f
1:  bl ws
    tbnz w0, #31, 8f
    ldr x24, [x19, #LS_OUT]
    cmp w0, #'"'
    mov w17, #'\''
    ccmp w0, w17, #4, ne
    b.ne 2f
    bl quoted
    b 3f
2:  bl bare
3:  cbz x0, 8f
    mov x21, x0
    bl ws
    ldr x9, [x19, #LS_CUR]
    add x9, x9, #1
    cmp w0, #':'
    b.eq 4f
    cmp w0, #'='
    b.ne 8f
    ldr x10, [x19, #LS_END]
    cmp x9, x10
    b.hs 8f
    ldrb w10, [x9]
    cmp w10, #'>'
    cinc x9, x9, eq
4:  str x9, [x19, #LS_CUR]
    add w0, w20, #1
    bl value
    tbnz w0, #31, 8f
    cbnz w20, 5f                    ; only its form matters
    ldr w9, [x19, #LS_STOP]
    cbnz w9, 5f
    eor w9, w0, #1
    str w9, [x19, #LS_STOP]
    cbnz w9, 5f
    ldr x9, [x19, #LS_PEND]
    stp x21, x1, [x9], #16
    str x9, [x19, #LS_PEND]
    b 6f
5:  str x24, [x19, #LS_OUT]
6:  bl ws
    cmp w0, #'}'
    b.eq 7f
    cmp w0, #','
    mov w17, #';'
    ccmp w0, w17, #4, ne
    b.ne 8f
    ldr x9, [x19, #LS_CUR]
    add x9, x9, #1
    str x9, [x19, #LS_CUR]
    b 1b
7:  ldr x9, [x19, #LS_CUR]
    add x9, x9, #1
    str x9, [x19, #LS_CUR]
    mov w0, #0
    b 9f
8:  mov w0, #-1
9:  LEAVE

; formats(cstr, changed): %d, %5d, %.2f become %s, and %1$d becomes %1$s. Leaf
formats:
    mov x1, x0                      ; to
1:  ldrb w9, [x0]
    cmp w9, #'%'
    b.eq 2f
11: strb w9, [x1], #1
    add x0, x0, #1
    cbnz w9, 1b
    ret
2:  mov x2, x0                      ; end of the number and its $, or the %
    add x3, x0, #1
3:  ldrb w10, [x3], #1
    sub w11, w10, #'0'
    cmp w11, #10
    b.lo 3b
    cmp w10, #'$'
    b.ne 4f
    sub x11, x3, x0
    cmp x11, #2                     ; "%$"
    b.eq 4f
    sub x2, x3, #1
4:  add x3, x2, #1
5:  ldrb w10, [x3], #1
    cmp w10, #'.'
    b.eq 5b
    sub w11, w10, #'0'
    cmp w11, #10
    b.lo 5b
    cmp w10, #'d'
    mov w17, #'f'
    ccmp w10, w17, #4, ne
    b.ne 11b
6:  ldrb w9, [x0], #1               ; % and the number
    strb w9, [x1], #1
    cmp x0, x2
    b.ls 6b
    mov w9, #'s'
    strb w9, [x1], #1
    mov x0, x3
    b 1b

; file(x0 LG*, x1 TX*, x2 where texts go, x3 room for its entries) -> x0 where the next texts go: its entries into the table
file:
    ENTER LS_SIZE
    mov x20, x0
    mov x21, x1
    mov x22, x2
    mov x23, x3
    mov x19, sp
    ldp x9, x10, [x21]
    add x10, x9, x10
    stp x9, x10, [x19]
    stp x2, x3, [x19, #LS_OUT]
    str xzr, [x19, #LS_STOP]
    sub x11, x10, x9
    cmp x11, #3
    b.lo 1f
    ldrh w11, [x9]                  ; the mark at the start
    ldrb w12, [x9, #2]
    orr w11, w11, w12, lsl #16
    MOV32 w12, 0xbfbbef
    cmp w11, w12
    b.ne 1f
    add x9, x9, #3
    str x9, [x19]
1:  bl ws
    cmp w0, #'{'
    b.ne 8f
    mov w0, #0
    bl object
    tbnz w0, #31, 8f
    bl ws
    cmn w0, #1                      ; and nothing behind it
    b.ne 8f
    ldr x24, [x19, #LS_PEND]
2:  cmp x23, x24
    b.hs 7f
    ldp x25, x26, [x23], #16
    ldr w9, [x21, #TX_UNDER]
    cbz w9, 3f
    mov x0, x25
    bl _lang_game
    cbnz x0, 2b
3:  mov x0, x26
    bl formats
    mov x0, x25
    bl _strlen
    mov x2, x0
    mov x1, x25
    mov x0, x20
    bl slot
    stp x25, x26, [x0]
    b 2b
7:  ldr x0, [x19, #LS_OUT]
    b 9f
8:  mov x0, x22
9:  LEAVE

; old(x0 LG*, x1 deprecated.json, x2 length, x3 where texts go): keys of older versions. The game's own list, whose own
; texts have been treated the same way when they were packed. "removed" keys go; the text of a renamed key goes to the
; new one, and when only the new one is there the game's own text counts
old:
    ENTER
    mov x21, x0
    mov x19, x1
    add x20, x1, x2
    mov x22, x3
    bl _sc_ws
    cmp w0, #'{'
    b.ne 9f
    add x19, x19, #1
1:  bl _sc_key
    cbz x0, 9f
    mov x23, x0
    mov x24, x1
    bl _sc_ws
    cmp x24, #7
    b.ne 5f
    mov w25, w0
    mov x0, x23
    CSTR x1, "removed"
    mov x2, #7
    bl _memcmp
    cbnz w0, 4f
    cmp w25, #'['
    b.ne 5f
    add x19, x19, #1
2:  bl _sc_ws
    cmp w0, #','
    b.ne 3f
    add x19, x19, #1
    b 2b
3:  cmp w0, #']'
    b.eq 7f
    bl _sc_str
    cbz x0, 9f
    mov x2, x1
    mov x1, x0
    mov x0, x21
    bl slot
    ldr x9, [x0]
    cbz x9, 2b
    str xzr, [x0, #8]
    b 2b
7:  add x19, x19, #1
    b 1b
4:  mov x0, x23
    CSTR x1, "renamed"
    mov x2, #7
    bl _memcmp
    cbnz w0, 5f
    cmp w25, #'{'
    b.eq 6f
5:  bl _sc_skip
    cbnz w0, 1b
    b 9f
6:  add x19, x19, #1
61: bl _sc_key
    cbnz x0, 62f
    cbnz x2, 1b
    b 9f
62: mov x2, x1
    mov x1, x0
    mov x0, x21
    bl slot
    mov x23, x0                     ; from
    bl _sc_ws
    cmp w0, #'"'
    b.eq 63f
    bl _sc_skip
    cbnz w0, 61b
    b 9f
63: bl _sc_str
    cbz x0, 9f
    mov x24, x0
    mov x25, x1
    mov x2, x1
    mov x1, x0
    mov x0, x21
    bl slot
    mov x26, x0                     ; to
    ldp x9, x27, [x23]
    cbz x9, 64f
    cbz x27, 64f
    str xzr, [x23, #8]
    ldr x9, [x26]
    cbnz x9, 65f
    str x22, [x26]
    mov x0, x22
    mov x1, x24
    mov x2, x25
    bl _memcpy
    add x22, x22, x25
    strb wzr, [x22], #1
65: str x27, [x26, #8]
    b 61b
64: ldr x9, [x26]
    cbz x9, 61b
    str xzr, [x26, #8]
    b 61b
9:  LEAVE

; ---------------------------------------------------------------- all of them

; gather() -> w0 files in `texts`, x1 bytes: what the packs have, in the order in which it counts
gather:
    ENTER 16
    CSTR x0, "lang/en_us.json"
    ADR x1, paths
    bl _rp_spaces
    mov w19, w0
    mov w20, #0                     ; path
    mov w21, #0                     ; file
    mov x22, #0                     ; bytes
1:  cmp w20, w19
    b.hs 9f
    ADR x9, paths
    ldr x23, [x9, w20, uxtw #3]
    add w20, w20, #1
    add x0, x23, #7
    CSTR x1, "minecraft/"
    bl _strcmp
    lsr w24, w0, #31                ; before it
    mov x0, x23
    bl _rp_layers
    mov w25, w0
    mov w26, #1
2:  cmp w26, w25
    b.hs 5f
    cmp w21, #MAXT
    b.hs 5f
    mov x0, x23
    mov w1, w26
    mov x2, sp
    bl _rp_layer
    add w26, w26, #1
    cbz x0, 2b
    ldr x9, [sp]
    MOV32 w10, MAX_LANG
    cmp x9, x10
    b.hi 3f
    add x11, x22, x9
    MOV32 w10, MAX_ALL
    cmp x11, x10
    b.hi 3f
    mov x22, x11
    ADR x10, texts
    mov w11, #TX_SIZE
    umaddl x10, w21, w11, x10
    stp x0, x9, [x10]
    str x24, [x10, #TX_UNDER]
    add w21, w21, #1
    b 2b
3:  bl _free
    CSTR x0, "resource packs: a language file is too large\n"
    bl _rt_log
    b 2b
5:  mov x0, x23
    bl _free
    b 1b
9:  mov w0, w21
    mov x1, x22
    LEAVE

FN _lang_reload
    ENTER 16
    mov w19, #0
    bl _rp_active
    cbz w0, 80f
    bl gather
    mov w19, w0
    mov x20, x1
    cbz w0, 80f
    ; the same files as once before?
    mov x21, #0                     ; hash
    mov x22, #1                     ; entries at most
    mov w23, #0
    ADR x24, texts
1:  ldp x0, x1, [x24]
    bl _rt_hash64
    ldp x9, x10, [x24]
    eor x21, x0, x21, ror #7
    ldr x11, [x24, #TX_UNDER]
    add x21, x21, x11
    add x21, x21, x10, lsl #1
    add x22, x22, #1
2:  cbz x10, 3f
    ldrb w11, [x9], #1
    cmp w11, #':'
    mov w17, #'='
    ccmp w11, w17, #4, ne
    cinc x22, x22, eq
    sub x10, x10, #1
    b 2b
3:  add x24, x24, #TX_SIZE
    add w23, w23, #1
    cmp w23, w19
    b.lo 1b
    ADR x9, lg_all
    ldr x25, [x9]
4:  cbz x25, 5f
    ldp x9, x10, [x25, #LG_HASH]
    cmp x9, x21
    ccmp x10, x20, #0, eq
    b.eq 70f
    ldr x25, [x25]
    b 4b

5:  mov x0, #1
    mov x1, #LG_SIZE
    bl _calloc
    cbz x0, 80f
    mov x25, x0
    stp x21, x20, [x25, #LG_HASH]
    str xzr, [sp]
    CSTR x0, "assets/minecraft/lang/deprecated.json"
    mov w1, #0
    mov x2, sp
    bl _rp_layer
    mov x26, x0
    ldr x9, [sp]
    ; a text gets at most three times as long, and the shortest entry, a:b, has two ends
    add x10, x20, x20, lsl #1
    add x10, x10, x9
    add x0, x10, #64
    bl _malloc
    str x0, [x25, #LG_ARENA]
    cbz x0, 60f
    ; half of the table stays empty even when every key has a new name
    lsl x9, x22, #2
    clz x9, x9
    mov x10, #64
    sub x9, x10, x9
    mov x10, #1
    lsl x0, x10, x9
    sub x9, x0, #1
    str x9, [x25, #LG_MASK]
    mov x1, #16
    bl _calloc
    str x0, [x25, #LG_TAB]
    cbz x0, 60f
    lsl x0, x22, #4
    bl _malloc
    cbz x0, 60f
    mov x27, x0
    ldr x28, [x25, #LG_ARENA]
    mov w23, #0
    ADR x24, texts
6:  mov x0, x25
    mov x1, x24
    mov x2, x28
    mov x3, x27
    bl file
    mov x28, x0
    add x24, x24, #TX_SIZE
    add w23, w23, #1
    cmp w23, w19
    b.lo 6b
    mov x0, x27
    bl _free
    cbz x26, 7f
    mov x0, x25
    mov x1, x26
    ldr x2, [sp]
    mov x3, x28
    bl old
    mov x0, x26
    bl _free
7:  ADR x9, lg_all
    ldr x10, [x9]
    str x10, [x25]
    str x25, [x9]
70: ADR x9, lg_cur
    stlr x25, [x9]
    ADR x10, over
    b 81f
60: mov x0, x26                     ; no memory: the game's own texts
    bl _free
    ldr x0, [x25, #LG_TAB]
    bl _free
    ldr x0, [x25, #LG_ARENA]
    bl _free
    mov x0, x25
    bl _free
80: mov x10, #0
81: ADR x9, _lang_over
    stlr x10, [x9]
    ADR x20, texts
82: cbz w19, 9f
    ldr x0, [x20], #TX_SIZE
    bl _free
    sub w19, w19, #1
    b 82b
9:  LEAVE
