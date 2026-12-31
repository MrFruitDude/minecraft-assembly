; Languages: the list of the player's own install and the chosen one's texts over the English ones.
; Follows crates/horizon-client-core/src/lang.rs of reference/horizon (available, load_with, read_lang_file,
; supported_formats, apply_deprecated). The files are named by the asset index, which text.s reads for the font too.
; They are untrusted: every text is checked as JSON first and read within its bounds.
;
;   _lng_open(): once, after _ui_open and the options: the option "lang" and the hook of the language screen
;   _lng_set(cstr code) -> w0 1, or 0 when that language cannot be read. Main thread
;   _lng_reload(): other resource packs are active: their texts for the chosen language, and every remembered text is asked
;       for again, also in English. Main thread, after _lang_reload
;   _lng_list() -> x0 LN*, w1 how many, by code
;   _lang_sel: asked by _lang_get before anything else: fn(cstr key) -> cstr or NULL, any thread; 0 = English
;
; A text that was given out stays valid until the game ends, so nothing that was read is given back: the same files read
; again give the same table. Packs' files have to be valid JSON here, rplang.s is more lenient with the English ones.
.include "macros.inc"
.include "contract.inc"
.include "ui.inc"
.include "respack.inc"

.set MAX_LN, 512
.set MAX_CODE, 24
.set SLOTS, 32768                   ; of a table; at most three quarters are used
.set MAX_FILE, 0x800000
.set MAX_ALL, 0x2000000              ; bytes of all files of one language
.set MAXF, 256                      ; files of one language
; LT: one language that was read
.set LT_USED, 0
.set LT_NEXT, 8                     ; LT*, all that were read
.set LT_HASH, 16                    ; of its files
.set LT_BYTES, 24
.set LT_TAB, 32                     ; {cstr key, cstr text or 0}[SLOTS]
.set LT_SIZE, LT_TAB + SLOTS*16

.zerofill __DATA,__bss,ln_all,8,3
.zerofill __DATA,__bss,ln_n,4,2
.zerofill __DATA,__bss,ln_cur,8,3   ; LT*
.zerofill __DATA,__bss,ln_read,8,3  ; LT*, the last one that was read
.zerofill __DATA,__bss,ln_code,MAX_CODE,3   ; of ln_cur
.zerofill __DATA,__bss,files,MAXF*16,3      ; {char *text, length}
.zerofill __DATA,__bss,spaces,RP_SPACES*8,3

; without respack.s: no packs
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
ln_filler:
    nop
.irp f, _rp_spaces, _rp_layers, _rp_layer
.globl \f
.weak_definition \f
\f:
.endr
    mov x0, #0
    ret

.text
.p2align 2

; next(x19 where, x20 end) -> x0 the next string, unescaped where it stands and ended with a NUL, or 0; x19 is behind it.
; The text is valid JSON, so it has a closing quote; an escaped text is never shorter than what it means
next:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
1:  cmp x19, x20
    b.hs 8f
    ldrb w9, [x19], #1
    cmp w9, #'"'
    b.ne 1b
    str x19, [sp, #16]
2:  cmp x19, x20
    b.hs 8f
    ldrb w9, [x19], #1
    cmp w9, #'\\'
    b.ne 3f
    add x19, x19, #1
    b 2b
3:  cmp w9, #'"'
    b.ne 2b
    ldr x9, [sp, #16]
    sub x10, x19, #1
    sub x10, x10, x9
    stp x9, x10, [sp, #24 + JV_PTR]
    mov w11, #'s'
    str w11, [sp, #24 + JV_TYPE]
    add x0, sp, #24
    mov x1, x9
    add x2, x10, #1
    bl _json_str
    ldr x0, [sp, #16]
    b 9f
8:  mov x0, #0
9:  ldp x29, x30, [sp], #64
    ret
; blanks(x19, x20) -> w0 the next character that is none, or 0. Leaf
blanks:
1:  mov w0, #0
    cmp x19, x20
    b.hs 2f
    ldrb w0, [x19]
    cmp w0, #' '
    b.hi 2f
    add x19, x19, #1
    b 1b
2:  ret

; slot(LT*, cstr key) -> x0 its place, or the empty one where it belongs. MT
slot:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, x1
    bl _strlen
    mov x1, x0
    mov x0, x20
    bl _rt_hash64
    eor x0, x0, x0, lsr #17
    and w21, w0, #SLOTS-1
1:  add x22, x19, w21, uxtw #4
    ldr x0, [x22, #LT_TAB]
    cbz x0, 2f
    mov x1, x20
    bl _strcmp
    cbz w0, 2f
    add w21, w21, #1
    and w21, w21, #SLOTS-1
    b 1b
2:  add x0, x22, #LT_TAB
    LEAVE
; sel(cstr key) -> cstr or 0, for _lang_get. MT
sel:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x1, x0
    ADR x9, ln_cur
    ldar x0, [x9]
    cbz x0, 1f
    bl slot
    ldr x0, [x0, #8]
1:  ldp x29, x30, [sp], #16
    ret

; formats(cstr): %d, %5d, %.2f become %s and %1$d becomes %1$s, in place. supported_formats. Leaf
formats:
    mov x9, x0                      ; read
    mov x10, x0                     ; written
1:  ldrb w11, [x9], #1
2:  strb w11, [x10], #1
    cbz w11, 9f
    cmp w11, #'%'
    b.ne 1b
    mov x12, x9                     ; behind "1$"
    mov x13, x9
3:  ldrb w14, [x13], #1
    sub w15, w14, #'0'
    cmp w15, #10
    b.lo 3b
    cmp w14, #'$'
    b.ne 4f
    sub x15, x13, #1
    cmp x15, x9
    csel x12, x13, x12, hi
4:  mov x13, x12
5:  ldrb w14, [x13], #1
    sub w15, w14, #'0'
    cmp w15, #10
    b.lo 5b
    cmp w14, #'.'
    b.eq 5b
    cmp w14, #'d'
    b.eq 6f
    cmp w14, #'f'
    b.ne 1b
6:  cmp x9, x12                     ; the index, then s
    b.hs 7f
    ldrb w11, [x9], #1
    strb w11, [x10], #1
    b 6b
7:  mov x9, x13
    mov w11, #'s'
    strb w11, [x10], #1
    b 1b
9:  ret

; into(LT*, char *text or 0, x2 length): the entries of a language file; a later one wins. The text stays
into:
    ENTER
    mov x21, x0
    mov x19, x1
    add x20, x1, x2
    cbz x1, 9f
    MOV32 w9, MAX_FILE
    cmp x2, x9
    b.hi 9f
    mov x0, x1
    mov x1, x2
    bl _json_valid
    cbz w0, 9f
    bl blanks
    cmp w0, #'{'
    b.ne 9f
1:  bl next
    cbz x0, 9f
    mov x22, x0
    bl blanks
    cmp w0, #':'
    b.ne 9f
    add x19, x19, #1
    bl blanks
    cmp w0, #'"'                    ; what is no text ends the file
    b.ne 9f
    bl next
    cbz x0, 9f
    mov x23, x0
    bl formats
    ldr w9, [x21, #LT_USED]
    mov w10, #SLOTS/4*3
    cmp w9, w10
    b.hs 9f
    mov x0, x21
    mov x1, x22
    bl slot
    ldr x9, [x0]
    stp x22, x23, [x0]
    cbnz x9, 1b
    ldr w9, [x21, #LT_USED]
    add w9, w9, #1
    str w9, [x21, #LT_USED]
    b 1b
9:  LEAVE

; old(LT*): what assets/minecraft/lang/deprecated.json of the game says of older keys: removed ones go, a renamed one's text
; goes to its new name; where only the new name has one, the English text counts, which the pack holds treated the same way
old:
    ENTER 48
    mov x21, x0
    CSTR x0, "assets/minecraft/lang/deprecated.json"
    mov x1, sp
    bl _assets_read_jar
    cbz x0, 9f
    mov x22, x0
    ldr x1, [sp]
    bl _json_valid
    cbz w0, 9f
    ; both places first: unescaping changes the text
    mov x0, x22
    ldr x1, [sp]
    CSTR x2, "removed"
    add x3, sp, #8
    bl _json_find
    mov w23, w0
    ldp x24, x25, [sp, #8 + JV_PTR]
    mov x0, x22
    ldr x1, [sp]
    CSTR x2, "renamed"
    add x3, sp, #8
    bl _json_find
    mov w26, w0
    cmp w23, #1
    b.ne 2f
    mov x19, x24
    add x20, x24, x25
1:  bl next
    cbz x0, 2f
    mov x1, x0
    mov x0, x21
    bl slot
    str xzr, [x0, #8]
    b 1b
2:  cmp w26, #1
    b.ne 9f
    ldp x19, x20, [sp, #8 + JV_PTR]
    add x20, x19, x20
3:  bl next
    cbz x0, 9f
    mov x1, x0
    mov x0, x21
    bl slot
    ldr x23, [x0, #8]
    str xzr, [x0, #8]
    bl next
    cbz x0, 9f
    mov x24, x0
    mov x1, x0
    mov x0, x21
    bl slot
    ldr x9, [x0]
    cbnz x9, 4f
    cbz x23, 3b
    str x24, [x0]
4:  str x23, [x0, #8]
    b 3b
9:  LEAVE

; plain(cstr) -> w0 1 when it is a code: a to z, 0 to 9 and _, shorter than MAX_CODE. It becomes part of a file's name. Leaf
plain:
    mov w10, #0
1:  ldrb w9, [x0, x10]
    cbz w9, 2f
    add w10, w10, #1
    cmp w10, #MAX_CODE
    b.hs 3f
    cmp w9, #'_'
    b.eq 1b
    sub w11, w9, #'0'
    cmp w11, #10
    b.lo 1b
    sub w11, w9, #'a'
    cmp w11, #26
    b.lo 1b
3:  mov w0, #0
    ret
2:  cmp w10, #0
    cset w0, ne
    ret

; put(w26 files so far, x0 malloc'd text or 0, x1 length) -> w26: one file more, or given back when it is too much
put:
    cbz x0, 9f
    MOV32 w9, MAX_FILE
    cmp x1, x9
    b.hi 8f
    cmp w26, #MAXF
    b.hs 8f
    ADR x9, files
    mov w10, #0
    mov x11, x1
1:  cmp w10, w26
    b.hs 2f
    add x12, x9, w10, uxtw #4
    ldr x12, [x12, #8]
    add x11, x11, x12
    add w10, w10, #1
    b 1b
2:  MOV32 w10, MAX_ALL
    cmp x11, x10
    b.hi 8f
    add x9, x9, w26, uxtw #4
    stp x0, x1, [x9]
    add w26, w26, #1
9:  ret
8:  b _free

; read(x0 cstr code) -> x0 LT* or 0: Language.load_with for one code: name space by name space, the game's own file first,
; then the packs' from the lowest up
read:
    ENTER 160
    mov x19, x0
    mov w26, #0
    add x0, sp, #8
    bl _text_assets
    cbz x0, 8f
    mov x20, x0
    str x19, [sp, #-16]!
    add x0, sp, #16+32
    mov x1, #96
    CSTR x2, "assets/minecraft/lang/%s.json"
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #32+7               ; the index leaves "assets/" out
    mov x1, sp
    mov x2, x20
    ldr x3, [sp, #8]
    bl _text_asset
    mov x21, x0
    mov x0, x20
    bl _free
    cbz x21, 8f
    add x0, sp, #32+17              ; "lang/<code>.json"
    ADR x1, spaces
    bl _rp_spaces
    mov w22, w0
    mov w23, #0
    mov w27, #0                     ; 1 behind the game's own
1:  cmp w23, w22
    b.hs 5f
    ADR x9, spaces
    ldr x28, [x9, w23, uxtw #3]
    add w23, w23, #1
    cbnz w27, 2f
    add x0, x28, #7
    CSTR x1, "minecraft/"
    bl _strcmp
    tbnz w0, #31, 2f
    mov w27, #1
    mov x0, x21
    ldr x1, [sp]
    bl put
2:  mov x0, x28
    bl _rp_layers
    mov w20, w0
    mov w25, #1
3:  cmp w25, w20
    b.hs 4f
    mov x0, x28
    mov w1, w25
    add x2, sp, #8
    bl _rp_layer
    ldr x1, [sp, #8]
    bl put
    add w25, w25, #1
    b 3b
4:  mov x0, x28
    bl _free
    b 1b
5:  cbnz w27, 6f
    mov x0, x21
    ldr x1, [sp]
    bl put
    ; the same files as once before?
6:  cbz w26, 8f
    mov x20, #0                     ; hash
    mov x21, #0                     ; bytes
    mov w23, #0
    ADR x25, files
1:  add x9, x25, w23, uxtw #4
    ldp x0, x1, [x9]
    add x21, x21, x1
    bl _rt_hash64
    eor x20, x0, x20, ror #7
    add w23, w23, #1
    cmp w23, w26
    b.lo 1b
    ADR x9, ln_read
    ldr x24, [x9]
2:  cbz x24, 4f
    ldp x9, x10, [x24, #LT_HASH]
    cmp x9, x20
    ccmp x10, x21, #0, eq
    b.eq 3f
    ldr x24, [x24, #LT_NEXT]
    b 2b
3:  sub w26, w26, #1
    add x9, x25, w26, uxtw #4
    ldr x0, [x9]
    bl _free
    cbnz w26, 3b
    b 7f
4:  mov x0, #LT_SIZE & 0xffff
    movk x0, #LT_SIZE >> 16, lsl #16
    bl _rt_alloc
    mov x24, x0
    mov w23, #0
5:  add x9, x25, w23, uxtw #4
    ldp x1, x2, [x9]
    mov x0, x24
    bl into
    add w23, w23, #1
    cmp w23, w26
    b.lo 5b
    mov x0, x24
    bl old
    ADR x9, ln_read
    ldr x10, [x9]
    str x10, [x24, #LT_NEXT]
    stp x20, x21, [x24, #LT_HASH]
    str x24, [x9]
7:  ldr w9, [x24, #LT_USED]
    cbz w9, 8f
    mov x0, x24
    LEAVE
8:  mov x0, #0
    LEAVE

FN _lng_set
    ENTER
    mov x19, x0
    bl plain
    cbz w0, 9f
    mov x20, #0
    mov x0, x19
    CSTR x1, "en_us"
    bl _strcmp
    cbz w0, 5f
    mov x0, x19
    bl read
    cbz x0, 9f
    mov x20, x0
5:  ADR x0, ln_code
    cmp x0, x19
    b.eq 6f
    mov x1, x19
    mov x2, #MAX_CODE
    bl _strlcpy
6:  ADR x9, ln_cur
    stlr x20, [x9]
    ADR x9, _lang_sel
    ADR x10, sel
    cmp x20, #0
    csel x10, x10, xzr, ne
    stlr x10, [x9]
    bl _gui_tr_reset
    mov w0, #1
9:  LEAVE

FN _lng_reload
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, ln_cur
    ldr x9, [x9]
    cbz x9, 1f
    ADR x0, ln_code
    bl _lng_set                     ; what cannot be read leaves the texts from before
1:  bl _gui_tr_reset
    ldp x29, x30, [sp], #16
    ret

; by code
order:
    ldr x0, [x0, #LN_CODE]
    ldr x1, [x1, #LN_CODE]
    b _strcmp

; words(x0 object, x1 its length, x2 cstr path, x3 cstr when it is not there) -> cstr of its own
words:
    ENTER 160
    mov x19, x3
    add x3, sp, #0
    bl _json_find
    cmp w0, #1
    b.ne 1f
    mov x0, sp
    add x1, sp, #32
    mov x2, #120
    bl _json_str
    cmp w0, #0
    add x9, sp, #32
    csel x19, x9, x19, ge
1:  mov x0, x19
    bl _strlen
    add x20, x0, #1
    mov x0, x20
    bl _rt_alloc
    mov x1, x19
    mov x2, x20
    bl _memcpy
    LEAVE

; list: available(): the "language" part of the index's pack.mcmeta, those whose file is there
FN _lng_list
    ENTER 176
    ADR x9, ln_all
    ldr x0, [x9]
    cbnz x0, 9f
    mov w0, #MAX_LN*LN_SIZE
    bl _rt_alloc
    ADR x9, ln_all
    str x0, [x9]
    mov x21, x0
    mov w22, #0                     ; how many
    add x0, sp, #8
    bl _text_assets
    cbz x0, 9f
    mov x23, x0                     ; the index
    CSTR x0, "pack.mcmeta"
    mov x1, sp
    mov x2, x23
    ldr x3, [sp, #8]
    bl _text_asset
    cbz x0, 8f
    mov x24, x0
    ldr x1, [sp]
    bl _json_valid
    cbz w0, 7f
    mov x0, x24
    ldr x1, [sp]
    CSTR x2, "language"
    add x3, sp, #16
    bl _json_find
    cmp w0, #1
    b.ne 7f
    ldr w9, [sp, #16 + JV_TYPE]
    cmp w9, #'o'
    b.ne 7f
    ldp x19, x20, [sp, #16 + JV_PTR]
    add x20, x19, x20
1:  cmp w22, #MAX_LN
    b.hs 7f
    bl next                         ; the code
    cbz x0, 7f
    mov x25, x0
    bl blanks
    cmp w0, #':'
    b.ne 7f
    add x19, x19, #1
    bl blanks
    cmp w0, #'{'
    b.ne 7f
    mov x26, x19                    ; its object: to the bracket that closes it
    mov w10, #0
2:  cmp x19, x20
    b.hs 7f
    ldrb w9, [x19], #1
    cmp w9, #'{'
    cinc w10, w10, eq
    cmp w9, #'"'
    b.ne 4f
3:  cmp x19, x20
    b.hs 7f
    ldrb w9, [x19], #1
    cmp w9, #'"'
    b.eq 2b
    cmp w9, #'\\'
    cinc x19, x19, eq
    b 3b
4:  cmp w9, #'}'
    b.ne 2b
    subs w10, w10, #1
    b.ne 2b
    sub x27, x19, x26
    mov x0, x25
    bl plain
    cbz w0, 1b
    str x25, [sp, #-16]!            ; is there a file?
    add x0, sp, #16+48
    mov x1, #96
    CSTR x2, "\"minecraft/lang/%s.json\""
    bl _snprintf
    add sp, sp, #16
    mov w3, w0
    mov x0, x23
    ldr x1, [sp, #8]
    add x2, sp, #48
    sxtw x3, w3
    bl _memmem
    cbnz x0, 5f
    mov x0, x25
    CSTR x1, "en_us"
    bl _strcmp
    cbnz w0, 1b
5:  mov w9, #LN_SIZE
    umaddl x28, w22, w9, x21
    str x25, [x28, #LN_CODE]        ; points into the text, which stays
    mov x0, x26
    mov x1, x27
    CSTR x2, "name"
    mov x3, x25
    bl words
    str x0, [sp, #160]
    mov x0, x26
    mov x1, x27
    CSTR x2, "region"
    CSTR x3, ""
    bl words
    str x0, [sp, #168]
    mov x0, #256
    bl _rt_alloc
    str x0, [x28, #LN_LABEL]
    ldp x9, x10, [sp, #160]
    stp x9, x10, [sp, #-16]!
    mov x1, #256
    CSTR x2, "%s (%s)"              ; LanguageInfo::label
    bl _snprintf
    add sp, sp, #16
    mov x0, x26
    mov x1, x27
    CSTR x2, "bidirectional"
    add x3, sp, #16
    bl _json_find
    ldr w9, [sp, #16 + JV_TYPE]
    cmp w0, #1
    mov w10, #'t'
    ccmp w9, w10, #0, eq
    cset w9, eq
    str w9, [x28, #LN_RTL]
    add w22, w22, #1
    b 1b
7:  mov x0, x21
    mov w1, w22
    mov x2, #LN_SIZE
    ADR x3, order
    bl _qsort
8:  mov x0, x23
    bl _free
    ADR x9, ln_n
    str w22, [x9]
9:  ADR x9, ln_all
    ldr x0, [x9]
    ADR x9, ln_n
    ldr w1, [x9]
    LEAVE

; hook(w0 LH_*, x1): for the screen
hook:
    cbz w0, _lng_list
    mov x0, x1
    b _lng_set

FN _lng_open
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _ui_lang
    ADR x10, hook
    str x10, [x9]
    CSTR x0, "lang"
    bl _opt_find
    mov w1, w0
    ADR x9, _ui
    ldr x0, [x9, #UI_OPT]
    bl _opt_s
    bl _lng_set
    ldp x29, x30, [sp], #16
    ret
