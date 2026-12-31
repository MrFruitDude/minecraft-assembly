; Vanilla's text: the default font with every provider of the player's install (bitmap sheets, space,
; unifont), formatting codes, shadow, wrapping, and the single-line text field.
;
; Strings are UTF-8 with section-sign codes. Coordinates are GUI pixels, colors 0xAABBGGRR. The font files
; are untrusted, every read is bounded. Main thread only.
; Rules: crates/horizon-client-render/src/font.rs (glyph metrics, line breaks), hud.rs
; emit_prepared_glyphs (shadow, bold, italic, lines), ui.rs EditBox of reference/horizon.
.include "macros.inc"
.include "contract.inc"

.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                         ; the first label of a section is never weak
.globl _ime_caret
.weak_definition _ime_caret
_ime_caret:
    mov w0, #0
    ret
.text
.p2align 2

.set HL_GUI, 0x40000                ; see gui.s
.set HL_INVERT, 0x80000
.set SR_X, 0
.set SR_Y, 2
.set SR_W, 4
.set SR_H, 6
.set GU_NOW, 48

; Text flags
.set TF_SHADOW, 1
.set TF_BOLD, 2
.set TF_ITALIC, 4
.set TF_UNDER, 8
.set TF_STRIKE, 16
.set TF_RANDOM, 32

; GL: glyph
.set GL_U, 0                        ; f32 atlas texels
.set GL_V, 4
.set GL_W, 8
.set GL_H, 12
.set GL_RIGHT, 16                   ; f32 GUI pixels. 0 = nothing to draw
.set GL_TOP, 20
.set GL_BOTTOM, 24
.set GL_ADV, 28
.set GL_OFFSET, 32                  ; shadow and bold offset: 1, unifont 0.5
.set GL_FROM, 36                    ; u32 provider it came from
.set GL_SIZE, 40
.set MAX_GL, 8192
.set MISSING, 0                     ; glyph 0 is the box for characters no provider has

; TL: one wrapped line
.set TL_PTR, 0
.set TL_LEN, 8                      ; u32 bytes
.set TL_COLOR, 12                   ; color in force at its start, 0 = the caller's
.set TL_FLAGS, 16                   ; text flags in force, 0xffffffff = the caller's
.set TL_SIZE, 24

; TE: text field
.set TE_BUF, 0                      ; UTF-8, 4 bytes per character + 1
.set TE_MAX, 8                      ; u32 characters
.set TE_LEN, 12                     ; u32 bytes
.set TE_CUR, 16                     ; u32 byte offsets
.set TE_SEL, 20
.set TE_SHOW, 24                    ; first byte shown
.set TE_FLAGS, 28                   ; u32 1 bordered, 2 not editable, 4 white text, 8 has several lines
.set TE_X, 32                       ; i32
.set TE_Y, 36
.set TE_W, 40
.set TE_H, 44
.set TE_SINCE, 48                   ; u64 ns, when it got the focus or was last edited
.set TE_HINT, 56                    ; cstr shown while it is empty and not focused, or 0
.set TE_SIZE, 64

; Keys, HIToolbox/Events.h kVK_*
.set VK_A, 0
.set VK_X, 7
.set VK_C, 8
.set VK_V, 9
.set VK_DELETE, 51
.set VK_FWDDELETE, 117
.set VK_HOME, 115
.set VK_END, 119
.set VK_LEFT, 123
.set VK_RIGHT, 124
; Modifier bits of _textedit_key
.set MOD_SHIFT, 1
.set MOD_CMD, 2                     ; Command or Control: shortcuts and whole words

.zerofill __DATA,__bss,gl_n,4,2
.zerofill __DATA,__bss,gl_recs,MAX_GL*GL_SIZE,4
.zerofill __DATA,__bss,gl_hash,MAX_GL*2*8,4         ; u32 code point + 1, u32 glyph
.zerofill __DATA,__bss,gl_ready,4,2
.zerofill __DATA,__bss,gl_prov,4,2                  ; providers read
.zerofill __DATA,__bss,uni_state,4,2                ; 0 not read, 1 read, 2 not there
.zerofill __DATA,__bss,uni_text,8,3
.zerofill __DATA,__bss,uni_len,8,3
.zerofill __DATA,__bss,uni_nover,4,2
.zerofill __DATA,__bss,uni_over,32*16,4             ; u32 from, to, left, right
.zerofill __DATA,__bss,rnd_state,8,3
.zerofill __DATA,__bss,tpath,1024,4
.set RAW_MAX, 2000
.set CLIP_MAX, 4100                 ; a book's page
.zerofill __DATA,__bss,raw_string,RAW_MAX+16,4
.zerofill __DATA,__bss,trow,512,4
.zerofill __DATA,__bss,clip_buf,CLIP_MAX,4

.section __TEXT,__const
.p2align 2
; Colors of the codes 0-9 a-f as 0x00BBGGRR. horizon-client-core/src/text.rs
code_colors:
    .long 0x000000, 0xaa0000, 0x00aa00, 0xaaaa00, 0x0000aa, 0xaa00aa, 0x00aaff, 0xaaaaaa
    .long 0x555555, 0xff5555, 0x55ff55, 0xffff55, 0x5555ff, 0xff55ff, 0x55ffff, 0xffffff

; _clip_set(cstr), _clip_get(out, w1 cap) -> length: the clipboard. Tests bring their own. Why another
; section: see WEAK in gui.s
.section __TEXT,__fallback,regular,pure_instructions
text_weak:
    nop
.globl _clip_set, _clip_get
.weak_definition _clip_set
.weak_definition _clip_get
.p2align 2
_clip_set:
    b clip_set
_clip_get:
    b clip_get
.text
.p2align 2
clip_set:
    ENTER 0
    mov x19, x0
    CLS x0, NSPasteboard
    MSG "generalPasteboard"
    mov x20, x0
    MSG "clearContents"
    CLS x0, NSString
    mov x2, x19
    MSG "stringWithUTF8String:"
    cbz x0, 1f
    mov x2, x0
    GOT x3, _NSPasteboardTypeString
    ldr x3, [x3]
    mov x0, x20
    MSG "setString:forType:"
1:  LEAVE
.p2align 2
clip_get:
    ENTER 0
    mov x19, x0
    mov w20, w1
    strb wzr, [x19]
    CLS x0, NSPasteboard
    MSG "generalPasteboard"
    GOT x2, _NSPasteboardTypeString
    ldr x2, [x2]
    MSG "stringForType:"
    cbz x0, 1f
    MSG "UTF8String"
    cbz x0, 1f
    mov x1, x0
    mov x0, x19
    mov w2, w20
    bl _strlcpy
1:  mov x0, x19
    bl _strlen
    LEAVE

; without respack.s: no packs
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
tx_filler:
    nop
.irp f, _rp_layers, _rp_layer
.globl \f
.weak_definition \f
\f:
.endr
    mov x0, #0
    ret
.text
.p2align 2
; ---------------------------------------------------------------- font files

; _text_open() -> w0 glyphs read from the jar. Without it every character is the box.
FN _text_open
    ENTER 0
    ADR x19, gl_ready
    ldr w9, [x19]
    cbnz w9, 1f
    mov w9, #1
    str w9, [x19]
    bl _gui_open
    ADR x20, gl_recs                ; SpecialGlyphs.MISSING: a 5x8 outline, 6 wide
    fmov s0, #5.0
    str s0, [x20, #GL_RIGHT]
    fmov s0, #6.0
    str s0, [x20, #GL_ADV]
    fmov s0, #1.0
    str s0, [x20, #GL_OFFSET]
    fmov s0, #8.0
    str s0, [x20, #GL_BOTTOM]
    ADR x9, gl_n
    mov w10, #1
    str w10, [x9]
    CSTR x0, "default"
    mov w1, #0
    ADR x9, fonts_left
    mov w10, #MAX_FONTS
    str w10, [x9]
    bl read_font
1:  ADR x9, gl_n
    ldr w0, [x9]
    sub w0, w0, #1
    LEAVE

; _text_reload(): other resource packs: the fonts are read again. Main thread, right after _gui_reload. GL* from before are
; void. The uniform font is no pack's, only its letters are made anew
FN _text_reload
    ENTER 0
    ADR x19, gl_ready
    ldr w9, [x19]
    cbz w9, 9f                      ; nothing was read yet
    str wzr, [x19]
    ADR x0, gl_recs
    ADR x9, gl_n
    ldr w9, [x9]
    mov w10, #GL_SIZE
    umull x1, w9, w10
    bl _bzero
    ADR x0, gl_hash
    MOV32 x1, (MAX_GL*2*8)
    bl _bzero
    ADR x9, gl_prov
    str wzr, [x9]
    bl _text_open
9:  LEAVE

; no_ns(x0 cstr) -> after "namespace:"
no_ns:
    mov x9, x0
1:  ldrb w10, [x9], #1
    cbz w10, 2f
    cmp w10, #':'
    b.ne 1b
    mov x0, x9
2:  ret

; read_font(x0 name, w1 depth): assets/minecraft/font/<name>.json of every resource pack, the highest first, then the game's
; own (packs.rs Merge::Font): the first provider that has a character counts. What is no JSON is passed over
.set MAX_PROVIDERS, 256             ; of one file
.set MAX_FONTS, 512                 ; files that are read at most: packs can name each other's again and again
.zerofill __DATA,__bss,fonts_left,4,2
read_font:
    ENTER 432
    mov w28, w1
    cmp w28, #4
    b.hs 9f
    add x19, sp, #16
    str x0, [sp, #-16]!
    mov x0, x19
    mov x1, #400
    CSTR x2, "assets/minecraft/font/%s.json"
    bl _snprintf
    add sp, sp, #16
    mov x0, x19
    bl _rp_layers
    mov w20, w0                     ; 0 or 1 without packs
    cmp w20, #1
    b.hi 1f
    mov x0, x19
    mov x1, sp
    bl _assets_read
    mov w20, #0
    b 2f
1:  cbz w20, 9f
    sub w20, w20, #1
    mov x0, x19
    mov w1, w20
    mov x2, sp
    bl _rp_layer
2:  cbz x0, 1b
    mov x21, x0
    ADR x9, fonts_left
    ldr w10, [x9]
    cbz w10, 3f
    sub w10, w10, #1
    str w10, [x9]
    ldr x1, [sp]
    bl _json_valid
    cbz w0, 3f
    mov x0, x21
    ldr x1, [sp]
    mov w2, w28
    bl font_file
3:  mov x0, x21
    bl _free
    b 1b
9:  LEAVE

; font_file(x0 text, x1 length, w2 depth): the providers of one file, earlier ones first
.set RF_LEN, 0
.set RF_JV, 8
.set RF_PATH, 32                    ; 64 bytes
.set RF_NAME, 96                    ; 200 bytes
.set RF_ASC, 304                    ; u64
.set RF_HGT, 312
.set RF_SIZE, 336
font_file:
    ENTER RF_SIZE
    mov x19, x0
    mov x20, x1
    mov w28, w2
    mov w21, #0                     ; provider
1:  cmp w21, #MAX_PROVIDERS
    b.hs 8f
    CSTR x1, "type"
    bl 7f
    cmp w0, #1
    b.ne 8f
    ldr x9, [sp, #RF_JV+JV_PTR]
    ldrb w9, [x9]
    cmp w9, #'r'
    b.eq 2f
    cmp w9, #'s'
    b.eq 3f
    cmp w9, #'b'
    b.eq 4f
    b 6f
2:  ; reference, unless it is only for the uniform font
    CSTR x1, "filter|uniform"
    bl 7f
    cmp w0, #1
    b.ne 5f
    ldr w9, [sp, #RF_JV+JV_TYPE]
    cmp w9, #'t'
    b.eq 6f
5:  CSTR x1, "id"
    bl 7f
    cmp w0, #1
    b.ne 6f
    bl 6f+8
    cmp w0, #0
    b.le 6f
    add x0, sp, #RF_NAME
    bl no_ns
    add w1, w28, #1
    bl read_font
    b 6f
3:  CSTR x1, "advances"
    bl 7f
    cmp w0, #1
    b.ne 6f
    ldp x0, x1, [sp, #RF_JV]
    bl read_space
    b 6f
4:  str xzr, [sp, #RF_ASC]
    mov x9, #8
    str x9, [sp, #RF_HGT]
    CSTR x1, "height"
    bl 7f
    cmp w0, #1
    b.ne 5f
    add x0, sp, #RF_JV
    add x1, sp, #RF_HGT
    bl _json_u64
5:  CSTR x1, "ascent"
    bl 7f
    cmp w0, #1
    b.ne 6f
    add x0, sp, #RF_JV
    add x1, sp, #RF_ASC
    bl _json_u64
    CSTR x1, "file"
    bl 7f
    cmp w0, #1
    b.ne 6f
    bl 6f+8
    cmp w0, #4
    b.le 6f
    add x9, sp, #RF_NAME            ; without ".png"
    add x9, x9, w0, uxtw
    sturb wzr, [x9, #-4]
    add x0, sp, #RF_NAME
    bl no_ns
    bl _gui_texd
    mov x22, x0
    CSTR x1, "chars"
    bl 7f
    cmp w0, #1
    b.ne 6f
    mov x0, x22
    ldp x1, x2, [sp, #RF_JV]
    ldr w3, [sp, #RF_HGT]
    ldr w4, [sp, #RF_ASC]
    bl read_sheet
6:  add w21, w21, #1
    b 1b
    ; 6b+8: the string in RF_JV -> RF_NAME, w0 length or -1
    add x0, sp, #RF_JV
    add x1, sp, #RF_NAME
    mov x2, #200
    b _json_str
7:  ; "providers|<w21>|<x1>" -> RF_JV, w0 as _json_find
    str x30, [sp, #RF_SIZE-16]
    sub sp, sp, #16
    stp x21, x1, [sp]
    add x0, sp, #16+RF_PATH
    mov x1, #64
    CSTR x2, "providers|%d|%s"
    bl _snprintf
    add sp, sp, #16
    mov x0, x19
    mov x1, x20
    add x2, sp, #RF_PATH
    add x3, sp, #RF_JV
    bl _json_find
    ldr x30, [sp, #RF_SIZE-16]
    ret
8:  LEAVE

; next_string(x0 p, x1 end, x2 out, x3 cap) -> x0 after it or 0, w1 length. The text is valid JSON.
; "\u0000", which pads the rows of a font sheet and which a C string cannot hold, comes out as U+FFFF.
next_string:
    ENTER 32
    mov x19, x2
    mov x20, x3
1:  cmp x0, x1
    b.hs 8f
    ldrb w9, [x0], #1
    cmp w9, #'"'
    b.ne 1b
    str x0, [sp, #JV_PTR]
    mov x21, x0
2:  cmp x21, x1
    b.hs 8f
    ldrb w9, [x21], #1
    cmp w9, #'\\'
    b.ne 3f
    add x21, x21, #1
    b 2b
3:  cmp w9, #'"'
    b.ne 2b
    sub x9, x21, x0
    sub x9, x9, #1
    str x9, [sp, #JV_LEN]
    cmp x9, #RAW_MAX
    b.hi 7f
    ADR x10, raw_string
    str x10, [sp, #JV_PTR]
    mov x11, #0
    MOV64 x14, 0x303030303030755c       ; \u000000: the last two bytes do not count
5:  cmp x11, x9
    b.hs 7f
    ldrb w12, [x0, x11]
    strb w12, [x10, x11]
    add x11, x11, #1
    cmp x11, #6
    b.lo 5b
    add x13, x10, x11
    ldur x12, [x13, #-6]
    eor x12, x12, x14
    lsl x12, x12, #16
    cbnz x12, 5b
    MOV32 w12, 0x66666666
    stur w12, [x13, #-4]
    b 5b
7:  mov w9, #'s'
    str w9, [sp, #JV_TYPE]
    mov x0, sp
    mov x1, x19
    mov x2, x20
    bl _json_str
    cmp w0, #0
    b.ge 4f
    mov w0, #0
    strb wzr, [x19]
4:  mov w1, w0
    mov x0, x21
    LEAVE
8:  mov x0, #0
    mov w1, #0
    LEAVE

; read_space(x0 object text, x1 len): {"char": advance}
read_space:
    ENTER 0
    mov x19, x0
    add x20, x0, x1
    ADR x21, gl_prov
    ldr w22, [x21]
    add w22, w22, #1
    str w22, [x21]
1:  mov x0, x19
    mov x1, x20
    ADR x2, trow
    mov x3, #64
    bl next_string
    cbz x0, 9f
    mov x19, x0
2:  cmp x19, x20                    ; to the number
    b.hs 9f
    ldrb w9, [x19], #1
    cmp w9, #':'
    b.ne 2b
    mov x0, x19                     ; the file ends in NUL, so strtod stops
    mov x1, #0
    bl _strtod
    fcvt s8, d0
    ADR x0, trow
    bl utf8
    mov w1, w22
    bl new_glyph
    cbz x0, 1b
    str s8, [x0, #GL_ADV]
    str wzr, [x0, #GL_RIGHT]
    b 1b
9:  LEAVE

; read_sheet(x0 SR*, x1 chars array text, x2 len, w3 height, w4 ascent): BitmapProvider
read_sheet:
    ENTER 32
    mov x19, x0
    mov x20, x1
    add x21, x1, x2
    mov w22, w3
    mov w23, w4
    ldrh w9, [x19, #SR_W]
    cbz w9, 9f
    cbz w22, 9f
    ADR x10, gl_prov
    ldr w24, [x10]
    add w24, w24, #1
    str w24, [x10]
    ; count rows
    mov x25, x20
    mov w26, #0
1:  mov x0, x25
    mov x1, x21
    ADR x2, trow
    mov x3, #500
    bl next_string
    cbz x0, 2f
    mov x25, x0
    add w26, w26, #1
    b 1b
2:  cbz w26, 9f
    ldrh w9, [x19, #SR_H]
    udiv w9, w9, w26                ; cell height
    cbz w9, 9f
    str w9, [sp]
    ucvtf s0, w22
    ucvtf s1, w9
    fdiv s8, s0, s1                 ; scale
    mov w27, #0                     ; row
3:  mov x0, x20
    mov x1, x21
    ADR x2, trow
    mov x3, #500
    bl next_string
    cbz x0, 9f
    mov x20, x0
    ADR x25, trow
    mov w28, #0                     ; characters in the row
4:  mov x0, x25
    bl utf8
    cbz w1, 5f
    add x25, x25, w1, uxtw
    add w28, w28, #1
    b 4b
5:  cbz w28, 8f
    ldrh w9, [x19, #SR_W]
    udiv w28, w9, w28               ; cell width
    cbz w28, 8f
    ADR x25, trow
    str wzr, [sp, #4]               ; column
6:  mov x0, x25
    bl utf8
    cbz w1, 8f
    add x25, x25, w1, uxtw
    mov w9, #0xffff
    cmp w0, w9
    b.eq 7f                         ; pads the row
    mov w1, w24
    bl new_glyph
    cbz x0, 7f
    mov x26, x0
    ldrh w9, [x19, #SR_X]
    ldrh w10, [x19, #SR_Y]
    ldp w11, w12, [sp]              ; cell height, column
    madd w9, w12, w28, w9
    madd w10, w27, w11, w10
    ucvtf s0, w9
    ucvtf s1, w10
    stp s0, s1, [x26, #GL_U]
    ucvtf s2, w28
    ucvtf s3, w11
    stp s2, s3, [x26, #GL_W]
    fmul s2, s2, s8
    fmul s3, s3, s8
    str s2, [x26, #GL_RIGHT]
    mov w12, #7                     ; the baseline is 7 below the line's top
    sub w12, w12, w23
    scvtf s4, w12
    fadd s3, s3, s4
    stp s4, s3, [x26, #GL_TOP]
    mov w0, w9
    mov w1, w10
    mov w2, w28
    mov w3, w11
    bl used_width
    ucvtf s0, w0
    fmov s1, #0.5
    fmadd s0, s0, s8, s1
    frintz s0, s0
    fmov s1, #1.0
    fadd s0, s0, s1
    str s0, [x26, #GL_ADV]
7:  ldr w9, [sp, #4]
    add w9, w9, #1
    str w9, [sp, #4]
    b 6b
8:  add w27, w27, #1
    b 3b
9:  LEAVE

; used_width(w0 atlas x, w1 y, w2 w, w3 h) -> last column with any alpha + 1
used_width:
    ENTER 0
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    bl _gui_pixels
    mov w9, #2048
    madd w9, w20, w9, w19
    add x0, x0, w9, uxtw #2
    mov w9, w21
1:  cbz w9, 3f
    sub w10, w9, #1
    add x11, x0, w10, uxtw #2
    mov w12, w22
2:  ldrb w13, [x11, #3]
    cbnz w13, 3f
    add x11, x11, #2048*4
    subs w12, w12, #1
    b.ne 2b
    mov w9, w10
    b 1b
3:  mov w0, w9
    LEAVE

; utf8(x0 p) -> w0 code point, w1 bytes (0 at the end). A bad byte is U+FFFD and one byte long. Leaf.
FN _text_next
utf8:
    ldrb w9, [x0]
    mov w1, #0
    cbz w9, 9f
    mov w1, #1
    tbz w9, #7, 9f
    cmp w9, #0xc2
    b.lo 8f
    ldrb w10, [x0, #1]
    and w11, w10, #0xc0
    cmp w11, #0x80
    b.ne 8f
    and w10, w10, #0x3f
    cmp w9, #0xe0
    b.hs 1f
    and w9, w9, #0x1f
    orr w9, w10, w9, lsl #6
    mov w1, #2
    b 9f
1:  ldrb w12, [x0, #2]
    and w11, w12, #0xc0
    cmp w11, #0x80
    b.ne 8f
    and w12, w12, #0x3f
    cmp w9, #0xf0
    b.hs 2f
    and w9, w9, #0x0f
    orr w10, w10, w9, lsl #6
    orr w9, w12, w10, lsl #6
    mov w1, #3
    b 9f
2:  cmp w9, #0xf4
    b.hi 8f
    ldrb w13, [x0, #3]
    and w11, w13, #0xc0
    cmp w11, #0x80
    b.ne 8f
    and w13, w13, #0x3f
    and w9, w9, #7
    orr w10, w10, w9, lsl #6
    orr w12, w12, w10, lsl #6
    orr w9, w13, w12, lsl #6
    mov w1, #4
    b 9f
8:  mov w9, #0xfffd
9:  mov w0, w9
    ret

; slot_of(w0 code point) -> x0 its place in gl_hash, taken or free. Leaf.
slot_of:
    add w9, w0, #1
    MOV32 w10, 0x9e3779b1
    mul w10, w9, w10
    lsr w10, w10, #18
    ADR x11, gl_hash
1:  add x0, x11, w10, uxtw #3
    ldr w12, [x0]
    cbz w12, 2f
    cmp w12, w9
    b.eq 2f
    add w10, w10, #1
    and w10, w10, #MAX_GL*2-1
    b 1b
2:  ret

; new_glyph(w0 code point, w1 provider) -> GL* to fill, or 0 when an earlier provider has it
new_glyph:
    stp x29, x30, [sp, #-32]!
    stp w0, w1, [sp, #16]
    bl slot_of
    ldp w10, w11, [sp, #16]
    ADR x12, gl_recs
    mov w13, #GL_SIZE
    ldr w9, [x0]
    cbz w9, 1f
    ldr w9, [x0, #4]
    umaddl x0, w9, w13, x12
    ldr w9, [x0, #GL_FROM]
    cmp w9, w11                     ; a character listed twice keeps its last cell
    csel x0, x0, xzr, eq
    b 9f
1:  ADR x14, gl_n
    ldr w9, [x14]
    cmp w9, #MAX_GL
    b.hs 8f
    add w10, w10, #1
    stp w10, w9, [x0]
    umaddl x0, w9, w13, x12
    add w9, w9, #1
    str w9, [x14]
    str w11, [x0, #GL_FROM]
    fmov s0, #1.0
    str s0, [x0, #GL_OFFSET]
    b 9f
8:  mov x0, #0
9:  ldp x29, x30, [sp], #32
    ret

; glyph(w0 code point) -> GL*. Unifont glyphs are made the first time.
glyph:
    stp x29, x30, [sp, #-32]!
    str w0, [sp, #16]
    bl slot_of
    ldr w9, [x0]
    cbz w9, 1f
    ldr w9, [x0, #4]
    b 2f
1:  ldr w0, [sp, #16]
    bl unifont
    cbnz x0, 3f
    ldr w0, [sp, #16]               ; remember that it is missing
    bl slot_of
    ldr w10, [sp, #16]
    ADR x11, gl_n                   ; keeps the table at most half full
    ldr w11, [x11]
    cmp w11, #MAX_GL
    mov w9, #MISSING
    b.hs 2f
    add w10, w10, #1
    stp w10, wzr, [x0]
    ADR x11, gl_n
    ldr w10, [x11]
    add w10, w10, #1
    str w10, [x11]
2:  ADR x0, gl_recs
    mov w10, #GL_SIZE
    umaddl x0, w9, w10, x0
3:  ldp x29, x30, [sp], #32
    ret

; ---- unifont: minecraft/font/unifont.zip of the asset index, one "CODE:BITS" line per character

; _text_assets(u64 *length) -> malloc'd text of the asset index, or 0
FN _text_assets
    ENTER
    mov x19, x0
    bl _assets_dir
    str x0, [sp, #-16]!
    ADR x0, tpath
    mov x1, #1024
    CSTR x2, "%s/assets/indexes/36.json"    ; index of 26.4.1, as in sounds.s
    bl _snprintf
    add sp, sp, #16
    ADR x0, tpath
    mov x1, x19
    bl _rt_read_file
    LEAVE
; _text_asset(cstr name, u64 *size, const char *index, u64 length) -> malloc'd bytes or 0
FN _text_asset
    b asset_object
; asset_object(x0 cstr name, x1 u64 *size, x2 index text, x3 its length) -> malloc'd bytes or 0
asset_object:
    ENTER 240
    mov x19, x1
    mov x20, x2
    mov x21, x3
    str x0, [sp, #-16]!
    add x0, sp, #16+48
    mov x1, #128
    CSTR x2, "objects|%s|hash"
    bl _snprintf
    add sp, sp, #16
    mov x0, x20
    mov x1, x21
    add x2, sp, #48
    add x3, sp, #0
    bl _json_find
    cmp w0, #1
    b.ne 9f
    add x0, sp, #0
    add x1, sp, #180
    mov x2, #48
    bl _json_str
    cmp w0, #40
    b.ne 9f
    add x9, sp, #180                ; nothing but hexadecimal digits gets into a path
    mov w10, #40
1:  ldrb w11, [x9], #1
    sub w12, w11, #'0'
    cmp w12, #10
    b.lo 2f
    sub w12, w11, #'a'
    cmp w12, #6
    b.hs 9f
2:  subs w10, w10, #1
    b.ne 1b
    bl _assets_dir
    ldrb w9, [sp, #180]
    ldrb w10, [sp, #181]
    add x11, sp, #180
    sub sp, sp, #32
    stp x0, x9, [sp]
    stp x10, x11, [sp, #16]
    ADR x0, tpath
    mov x1, #1024
    CSTR x2, "%s/assets/objects/%c%c/%s"
    bl _snprintf
    add sp, sp, #32
    ADR x0, tpath
    mov x1, x19
    bl _rt_read_file
    LEAVE
9:  mov x0, #0
    LEAVE

open_unifont:
    ENTER 64
    ADR x19, uni_state
    mov w9, #2
    str w9, [x19]
    bl _assets_dir
    str x0, [sp, #-16]!
    ADR x0, tpath
    mov x1, #1024
    CSTR x2, "%s/assets/indexes/36.json"    ; index of 26.4.1, as in sounds.s
    bl _snprintf
    add sp, sp, #16
    ADR x0, tpath
    add x1, sp, #0
    bl _rt_read_file
    cbz x0, 9f
    mov x20, x0
    ldr x21, [sp]
    ; ranges with a fixed width
    CSTR x0, "minecraft/font/include/unifont.json"
    add x1, sp, #0
    mov x2, x20
    mov x3, x21
    bl asset_object
    cbz x0, 1f
    mov x22, x0
    ldr x1, [sp]
    bl read_overrides
    mov x0, x22
    bl _free
1:  CSTR x0, "minecraft/font/unifont.zip"
    add x1, sp, #0
    mov x2, x20
    mov x3, x21
    bl asset_object
    mov x22, x0
    mov x0, x20
    bl _free
    cbz x22, 9f
    ; the entry that ends in .hex, from the central directory
    ldr x23, [sp]
    mov x24, #0
2:  add x9, x24, #46
    cmp x9, x23
    b.hi 8f
    add x10, x22, x24
    ldr w11, [x10]
    MOV32 w12, 0x02014b50
    cmp w11, w12
    b.ne 3f
    ldrh w12, [x10, #28]
    add x13, x9, x12
    cmp x13, x23
    b.hi 3f
    cmp w12, #5
    b.lo 3f
    cmp w12, #200
    b.hi 3f
    add x14, x10, #46
    add x15, x14, x12
    ldur w16, [x15, #-4]
    MOV32 w17, 0x7865682e           ; ".hex"
    cmp w16, w17
    b.eq 4f
3:  add x24, x24, #1
    b 2b
4:  mov x25, x12
    ADR x0, tpath
    mov x1, x14
    mov x2, x25
    bl _memcpy
    ADR x2, tpath
    strb wzr, [x2, x25]
    mov x0, x22
    mov x1, x23
    add x3, sp, #8
    bl _zip_read
    cbz x0, 8f
    ADR x9, uni_text
    str x0, [x9]
    ldr x10, [sp, #8]
    ADR x9, uni_len
    str x10, [x9]
    mov w9, #1
    str w9, [x19]
8:  mov x0, x22
    bl _free
9:  LEAVE

; read_overrides(x0 text, x1 len): size_overrides of the provider for unifont.zip
read_overrides:
    ENTER 128
    mov x19, x0
    mov x20, x1
    mov w21, #0                     ; provider
1:  CSTR x3, "hex_file"
    mov w22, #0
    CSTR x2, "providers|%d|%s"
    bl 7f
    cmp w0, #1
    b.ne 9f
    ldp x9, x10, [sp]
    add x9, x9, x10
    cmp x10, #12
    b.lo 2f
    ldur x9, [x9, #-11]             ; "unifont.zip", not "unifont_jp.zip"
    MOV64 x11, 0x2e746e6f66696e75
    cmp x9, x11
    b.eq 3f
2:  add w21, w21, #1
    b 1b
3:  mov w22, #0                     ; range
4:  cmp w22, #32
    b.hs 9f
    ADR x23, uni_over
    add x23, x23, x22, lsl #4
    CSTR x3, "from"
    bl 6f
    cmp w0, #1
    b.ne 9f
    str w1, [x23]
    CSTR x3, "to"
    bl 6f
    str w1, [x23, #4]
    CSTR x3, "left"
    bl 6f
    str w1, [x23, #8]
    CSTR x3, "right"
    bl 6f
    str w1, [x23, #12]
    add w22, w22, #1
    ADR x9, uni_nover
    str w22, [x9]
    b 4b
9:  LEAVE
6:  ; field x3 of the range -> w0 1 when found, w1 its number or first character
    str x30, [sp, #112]
    CSTR x2, "providers|%d|size_overrides|%d|%s"
    bl 5f
    cmp w0, #1
    b.ne 2f
    ldr w9, [sp, #JV_TYPE]
    cmp w9, #'s'
    b.eq 1f
    str xzr, [sp, #96]
    mov x0, sp
    add x1, sp, #96
    bl _json_u64
    ldr w1, [sp, #96]
    b 3f
1:  mov x0, sp
    add x1, sp, #96
    mov x2, #16
    bl _json_str
    add x0, sp, #96
    bl utf8
    mov w1, w0
3:  mov w0, #1
    ldr x30, [sp, #112]
    ret
2:  mov w1, #0
    ldr x30, [sp, #112]
    ret
7:  ; two-part path
    str x30, [sp, #120]
    sub sp, sp, #16
    stp x21, x3, [sp]
    b 8f
5:  str x30, [sp, #120]
    sub sp, sp, #32
    stp x21, x22, [sp]
    str x3, [sp, #16]
    add x0, sp, #32+32
    mov x1, #64
    bl _snprintf
    add sp, sp, #32
    b 4f
8:  add x0, sp, #16+32
    mov x1, #64
    bl _snprintf
    add sp, sp, #16
4:  mov x0, x19
    mov x1, x20
    add x2, sp, #32
    mov x3, sp
    bl _json_find
    ldr x30, [sp, #120]
    ret

; hexval(w9) -> w9 0..15, or above 15 if it is no digit. Leaf.
hexval:
    sub w9, w9, #'0'
    cmp w9, #10
    b.lo 1f
    sub w9, w9, #'A'-'0'
    cmp w9, #6
    mov w17, #99
    add w9, w9, #10
    csel w9, w9, w17, lo
1:  ret

; line_code(x0 p, x1 end) -> w0 the code point in front of ':', x2 after it. -1 if there is none.
line_code:
    mov x15, x30
    mov w3, #0
    mov w4, #0
1:  cmp x0, x1
    b.hs 8f
    ldrb w9, [x0], #1
    cmp w9, #':'
    b.eq 2f
    bl hexval
    cmp w9, #15
    b.hi 8f
    orr w3, w9, w3, lsl #4
    add w4, w4, #1
    cmp w4, #6
    b.ls 1b
8:  mov w0, #-1
    ret x15
2:  mov x2, x0
    mov w0, w3
    ret x15

; unifont(w0 code point) -> GL* or 0
unifont:
    ENTER 64
    mov w19, w0
    ADR x9, uni_state
    ldr w10, [x9]
    cbnz w10, 1f
    bl open_unifont
    ADR x9, uni_state
    ldr w10, [x9]
1:  cmp w10, #1
    b.ne 9f
    ADR x20, uni_text
    ldr x20, [x20]
    ADR x21, uni_len
    ldr x21, [x21]
    add x21, x20, x21               ; end
    mov x22, x20                    ; the line is in [x22, x23)
    mov x23, x21
2:  sub x9, x23, x22
    cbz x9, 9f
    add x24, x22, x9, lsr #1
3:  cmp x24, x22                    ; back to the line's start
    b.ls 4f
    ldurb w9, [x24, #-1]
    cmp w9, #'\n'
    b.eq 4f
    sub x24, x24, #1
    b 3b
4:  mov x0, x24
    mov x1, x21
    bl line_code
    cmp w0, #-1
    b.eq 9f
    cmp w0, w19
    b.eq 6f
    b.lo 5f
    mov x23, x24
    b 2b
5:  mov x22, x24                    ; to the next line
51: cmp x22, x23
    b.hs 9f
    ldrb w9, [x22], #1
    cmp w9, #'\n'
    b.ne 51b
    b 2b
6:  mov x25, x2                     ; bits
    mov x26, x2
7:  cmp x26, x21
    b.hs 8f
    ldrb w9, [x26]
    bl hexval
    cmp w9, #15
    b.hi 8f
    add x26, x26, #1
    b 7b
8:  sub x26, x26, x25               ; digits: 16 rows of 8, 16, 24 or 32 pixels
    lsr w27, w26, #2                ; pixels per row
    cmp w26, w27, lsl #2
    b.ne 9f
    and w9, w27, #7
    cbnz w9, 9f
    sub w9, w27, #8
    cmp w9, #24
    b.hi 9f
    ; columns in use
    mov w28, #0                     ; or of all rows, left-aligned
    mov w10, #0
    mov x11, x25
81: mov w12, #0
    mov w13, #0
82: ldrb w9, [x11], #1
    bl hexval
    orr w12, w9, w12, lsl #4
    add w13, w13, #4
    cmp w13, w27
    b.lo 82b
    mov w14, #32
    sub w14, w14, w27
    lsl w12, w12, w14
    mov x9, sp
    str w12, [x9, w10, uxtw #2]
    orr w28, w28, w12
    add w10, w10, #1
    cmp w10, #16
    b.lo 81b
    mov w22, #0                     ; left
    mov w23, w27                    ; right + 1: blank glyphs are as wide as their cell
    cbz w28, 83f
    clz w22, w28
    rbit w23, w28
    clz w23, w23
    mov w9, #32
    sub w23, w9, w23
83: ADR x9, uni_over
    ADR x10, uni_nover
    ldr w10, [x10]
84: cbz w10, 85f
    ldp w11, w12, [x9], #16
    sub w10, w10, #1
    cmp w19, w11
    b.lo 84b
    cmp w19, w12
    b.hi 84b
    ldp w22, w23, [x9, #-8]
    add w23, w23, #1
85: sub w24, w23, w22               ; width in pixels
    cmp w24, #32
    b.hi 90f
    cbz w24, 90f
    mov w0, w19
    ADR x9, gl_prov
    ldr w1, [x9]
    add w1, w1, #1
    bl new_glyph
    cbz x0, 90f
    mov x20, x0
    lsr w9, w24, #1
    add w9, w9, #1
    ucvtf s0, w9
    str s0, [x20, #GL_ADV]
    fmov s1, #0.5
    str s1, [x20, #GL_OFFSET]
    str wzr, [x20, #GL_RIGHT]
    cbz w28, 89f
    mov w0, w24
    mov w1, #16
    adrp x2, uni_sr@PAGE
    add x2, x2, uni_sr@PAGEOFF
    bl _gui_blank
    cbz x0, 89f
    mov x10, #0
86: mov x9, sp
    ldr w11, [x9, x10, lsl #2]
    lsl w11, w11, w22
    mov w12, #0
87: tst w11, #0x80000000
    csetm w13, ne
    str w13, [x0, w12, uxtw #2]
    lsl w11, w11, #1
    add w12, w12, #1
    cmp w12, w24
    b.lo 87b
    add x0, x0, #2048*4
    add x10, x10, #1
    cmp x10, #16
    b.lo 86b
    ADR x21, uni_sr
    mov x0, x21
    bl _gui_touch
    ldrh w9, [x21, #SR_X]
    ldrh w10, [x21, #SR_Y]
    ucvtf s0, w9
    ucvtf s1, w10
    stp s0, s1, [x20, #GL_U]
    ucvtf s2, w24
    fmov s3, #16.0
    stp s2, s3, [x20, #GL_W]
    fmov s4, #0.5
    fmul s2, s2, s4
    str s2, [x20, #GL_RIGHT]
    fmov s3, #8.0
    stp wzr, wzr, [x20, #GL_TOP]
    str s3, [x20, #GL_BOTTOM]
89: mov x0, x20
    LEAVE
90:
9:  mov x0, #0
    LEAVE
.zerofill __DATA,__bss,uni_sr,32,4

; ---------------------------------------------------------------- measuring and drawing

; Walk of a styled string: x19 next byte, x20 end, w21 the caller's color, w22 the caller's flags,
; w23 color, w24 flags.
; next_char -> w0 code point, or -1 at the end. Applies the codes on the way. Clobbers x1, x9-x17.
next_char:
    mov x16, x30
1:  cmp x19, x20
    b.hs 8f
    mov x0, x19
    bl utf8
    cbz w1, 8f
    add x19, x19, w1, uxtw
    cmp w0, #0xa7
    b.ne 9f
    cmp x19, x20
    b.hs 8f
    ldrb w9, [x19], #1              ; Style.applyLegacyFormat
    cbz w9, 8f
    sub w10, w9, #'0'
    cmp w10, #10
    b.lo 2f
    orr w9, w9, #0x20
    sub w10, w9, #'a'
    cmp w10, #6
    add w10, w10, #10
    b.hs 3f
2:  ADR x11, code_colors
    ldr w11, [x11, w10, uxtw #2]
    and w23, w21, #0xff000000
    orr w23, w23, w11
    and w24, w22, #TF_SHADOW        ; a color ends the other formats
    b 1b
3:  mov w10, #0
    cmp w9, #'k'
    mov w11, #TF_RANDOM
    csel w10, w11, w10, eq
    cmp w9, #'l'
    mov w11, #TF_BOLD
    csel w10, w11, w10, eq
    cmp w9, #'m'
    mov w11, #TF_STRIKE
    csel w10, w11, w10, eq
    cmp w9, #'n'
    mov w11, #TF_UNDER
    csel w10, w11, w10, eq
    cmp w9, #'o'
    mov w11, #TF_ITALIC
    csel w10, w11, w10, eq
    orr w24, w24, w10
    cmp w9, #'r'
    csel w23, w21, w23, eq
    csel w24, w22, w24, eq
    b 1b
8:  mov w0, #-1
9:  ret x16

; measure(x0 ptr, x1 end, w2 flags) -> s0 sum of the advances
measure:
    mov w3, w2
; measure_line: the same for a line that starts with the flags w3; w2 is what a reset goes back to
measure_line:
    ENTER 0
    mov x19, x0
    mov x20, x1
    mov w21, #0
    mov w22, w2
    mov w23, #0
    mov w24, w3
    movi d8, #0
1:  bl next_char
    cmp w0, #-1
    b.eq 2f
    bl glyph
    ldr s0, [x0, #GL_ADV]
    fadd s8, s8, s0
    tbz w24, #1, 1b
    ldr s0, [x0, #GL_OFFSET]        ; bold is one pixel wider
    fadd s8, s8, s0
    b 1b
2:  fmov s0, s8
    LEAVE

; _text_width(cstr) -> w0 GUI pixels, rounded up
FN _text_width
    mov w1, #0
; _text_width_f(cstr, w1 flags)
FN _text_width_f
    ENTER 0
    mov x19, x0
    mov w20, w1
    bl _strlen
    add x1, x19, x0
    mov x0, x19
    mov w2, w20
    bl measure
    fcvtps w0, s0
    LEAVE

; _text_draw(cstr, w1 x, w2 y, w3 color, w4 flags) -> w0 width
FN _text_draw
    ENTER 0
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    bl _strlen
    add x1, x19, x0
    mov x0, x19
    scvtf s0, w20
    scvtf s1, w21
    mov w2, w22
    mov w3, w23
    mov w4, w22
    mov w5, w23
    bl run
    fcvtps w0, s0
    LEAVE
; _text_center(cstr, w1 middle x, w2 y, w3 color, w4 flags): GuiGraphics.centeredText
FN _text_center
    ENTER 0
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w1, w4
    bl _text_width_f
    sub w1, w20, w0, lsr #1
    mov x0, x19
    mov w2, w21
    mov w3, w22
    mov w4, w23
    bl _text_draw
    LEAVE
; _text_line(const TL*, w1 x, w2 y, w3 color, w4 flags) -> w0 width: a line of _text_wrap
FN _text_line
    ENTER 0
    scvtf s0, w1
    scvtf s1, w2
    mov w2, w3
    mov w3, w4
    ldp w1, w4, [x0, #TL_LEN]
    ldr w5, [x0, #TL_FLAGS]
    mov w9, w2                      ; the caller's alpha with the line's color
    bfxil w9, w4, #0, #24
    cmp w4, #0
    csel w4, w2, w9, eq
    mov w9, w5                      ; the caller decides about the shadow
    bfxil w9, w3, #0, #1
    cmn w5, #1
    csel w5, w3, w9, eq
    ldr x0, [x0, #TL_PTR]
    add x1, x0, w1, uxtw
    bl run
    fcvtps w0, s0
    LEAVE
; _text_line_width(const TL*) -> w0
FN _text_line_width
    stp x29, x30, [sp, #-16]!
    ldr w1, [x0, #TL_LEN]
    ldr w3, [x0, #TL_FLAGS]
    cmn w3, #1
    csel w3, wzr, w3, eq
    mov w2, #0
    ldr x0, [x0, #TL_PTR]
    add x1, x0, w1, uxtw
    bl measure_line
    fcvtps w0, s0
    ldp x29, x30, [sp], #16
    ret

; _text_at(const TL*, s0 x) -> x0 a byte of the character there (its last), or 0: left of the line or behind it.
; horizon-client-render/src/chat.rs style_at
FN _text_at
    ENTER 0
    fcmp s0, #0.0
    b.lt 8f
    fmov s8, s0
    ldr w9, [x0, #TL_LEN]
    ldr w24, [x0, #TL_FLAGS]
    ldr x19, [x0, #TL_PTR]
    add x20, x19, w9, uxtw
    cmn w24, #1
    csel w24, wzr, w24, eq
    mov w21, #0
    mov w23, #0
    mov w22, #0
1:  bl next_char
    cmn w0, #1
    b.eq 8f
    bl glyph
    ldr s0, [x0, #GL_ADV]
    fsub s8, s8, s0
    tbz w24, #1, 2f
    ldr s0, [x0, #GL_OFFSET]
    fsub s8, s8, s0
2:  fcmp s8, #0.0
    b.ge 1b
    sub x0, x19, #1
    LEAVE
8:  mov x0, #0
    LEAVE
; _text_codes(const TL*, out[16]) -> x0 the end: the section-sign codes that put a text by itself into the state the
; line starts in. Leaf
FN _text_codes
    mov x9, x1
    ldp w10, w11, [x0, #TL_COLOR]
    mov w14, #0xa7c2
    tbz w10, #24, 3f
    and w10, w10, #0xffffff
    ADR x12, code_colors
    mov w13, #0
1:  ldr w15, [x12, w13, uxtw #2]
    cmp w15, w10
    b.eq 2f
    add w13, w13, #1
    cmp w13, #16
    b.lo 1b
    b 3f
2:  add w15, w13, #'0'
    add w16, w13, #'a'-10
    cmp w13, #10
    csel w15, w15, w16, lo
    strh w14, [x9], #2
    strb w15, [x9], #1
3:  cmn w11, #1
    b.eq 9f
    MOV64 x12, 0x6f6e6d6b6c         ; l k m n o, in the order bold, random, strike, under, italic
    MOV64 x13, 0x0408102002
4:  and w15, w13, #0xff
    tst w11, w15
    b.eq 5f
    strh w14, [x9], #2
    strb w12, [x9], #1
5:  lsr x12, x12, #8
    lsr x13, x13, #8
    cbnz x13, 4b
9:  mov x0, x9
    ret

; run(x0 ptr, x1 end, w2 the caller's color, w3 its flags, w4 color at the start, w5 flags at the start,
;     s0 x, s1 y) -> s0 width. All shadows come before all glyphs.
.set RU_START, 0
.set RU_FIRST, 8
.set RU_COLOR, 12
.set RU_FLAGS, 16
run:
    ENTER 48
    str x0, [sp, #RU_START]
    str w4, [sp, #RU_COLOR]
    str w5, [sp, #RU_FLAGS]
    mov x20, x1
    mov w21, w2
    mov w22, w3
    fmov s9, s0                     ; start x
    fmov s10, s1                    ; y
    tst w3, #TF_SHADOW
    cset w25, ne                    ; 1 = shadow pass
1:  ldr x19, [sp, #RU_START]
    ldr w23, [sp, #RU_COLOR]
    ldr w24, [sp, #RU_FLAGS]
    fmov s8, s9
    mov w9, #1
    str w9, [sp, #RU_FIRST]
2:  bl next_char
    cmp w0, #-1
    b.eq 7f
    mov w27, w0
    bl glyph
    mov x26, x0
    tbz w24, #5, 3f
    cmp w27, #' '
    b.eq 3f
    bl random_glyph
3:  ldr s11, [x26, #GL_ADV]
    ldr s12, [x26, #GL_OFFSET]
    fadd s0, s11, s12
    tst w24, #TF_BOLD
    fcsel s11, s0, s11, ne
    mov w28, w23
    movi d13, #0                    ; how far the shadow is off
    cbz w25, 4f
    fmov s13, s12
    lsr w9, w23, #2                 ; ARGB.scaleRGB(color, 0.25)
    MOV32 w10, 0x003f3f3f
    and w9, w9, w10
    and w28, w23, #0xff000000
    orr w28, w28, w9
4:  ldr s0, [x26, #GL_RIGHT]
    fcmp s0, #0.0
    b.eq 5f
    fadd s0, s8, s13
    bl stamp
    tbz w24, #1, 5f
    fadd s0, s8, s13
    fadd s0, s0, s12
    bl stamp
5:  tst w24, #TF_UNDER|TF_STRIKE
    b.eq 6f
    ; lines reach from one pixel before the first character to the end of the advance
    ldr w9, [sp, #RU_FIRST]
    ucvtf s1, w9
    fadd s14, s8, s13
    fsub s14, s14, s1
    tbz w24, #4, 51f
    fmov s1, #3.5
    bl bar
51: tbz w24, #3, 6f
    fmov s1, #8.0
    bl bar
6:  str wzr, [sp, #RU_FIRST]
    fadd s8, s8, s11
    b 2b
7:  cbz w25, 8f
    mov w25, #0
    b 1b
8:  fsub s0, s8, s9
    LEAVE
bar:                                ; from s14 to the advance's end, s1 below the line's top
    fmov s0, s14
    fadd s2, s8, s13
    fadd s2, s2, s11
    fadd s1, s1, s10
    fadd s1, s1, s13
    fmov s3, #1.0
    fadd s3, s1, s3
    movi d4, #0
    movi d5, #0
    movi d6, #0
    movi d7, #0
    mov w0, w28
    mov w1, #HL_SOLID
    b _gui_quad
stamp:                              ; glyph x26 at x s0, color w28
    ldp s1, s3, [x26, #GL_TOP]
    ldr s2, [x26, #GL_RIGHT]
    ldr s4, [x26, #GL_W]
    fcmp s4, #0.0
    b.eq box
    movi d16, #0
    movi d17, #0
    tbz w24, #2, 1f
    fmov s5, #0.25                  ; leans by 1 - y/4
    fmov s6, #1.0
    fmsub s16, s1, s5, s6
    fmsub s17, s3, s5, s6
1:  fadd s2, s2, s0
    fadd s18, s10, s13
    fadd s1, s1, s18
    fadd s3, s3, s18
    tbz w24, #1, 2f
    MOV32 w9, 0x3dcccccd            ; bold is 0.1 thicker on every side
    fmov s4, w9
    fsub s0, s0, s4
    fsub s1, s1, s4
    fadd s2, s2, s4
    fadd s3, s3, s4
2:  ldp s4, s5, [x26, #GL_U]
    ldp s6, s7, [x26, #GL_W]
    fadd s6, s6, s4
    fadd s7, s7, s5
    mov w0, w28
    MOV32 w1, HL_GUI
    b _gui_quad_slant
box:                                ; the missing glyph's outline
    stp x29, x30, [sp, #-32]!
    stp d8, d15, [sp, #16]
    fmov s15, s0
.irp part, 0, 1, 2, 3
.if \part == 0
    movi d0, #0
    movi d1, #0
    fmov s2, #5.0
    fmov s3, #1.0
.elseif \part == 1
    movi d0, #0
    fmov s1, #7.0
    fmov s2, #5.0
    fmov s3, #1.0
.elseif \part == 2
    movi d0, #0
    fmov s1, #1.0
    fmov s2, #1.0
    fmov s3, #6.0
.else
    fmov s0, #4.0
    fmov s1, #1.0
    fmov s2, #1.0
    fmov s3, #6.0
.endif
    fadd s0, s0, s15
    fadd s1, s1, s10
    fadd s1, s1, s13
    fadd s2, s2, s0
    fadd s3, s3, s1
    movi d4, #0
    movi d5, #0
    movi d6, #0
    movi d7, #0
    mov w0, w28
    mov w1, #HL_SOLID
    bl _gui_quad
.endr
    ldp d8, d15, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; random_glyph: x26 = another printable ASCII glyph with the same advance (obfuscated text)
random_glyph:
    stp x29, x30, [sp, #-32]!
    ldr s0, [x26, #GL_ADV]
    str s0, [sp, #16]
    mov w9, #24
    str w9, [sp, #20]
1:  ADR x9, rnd_state
    ldr x10, [x9]
    ADR x11, _gui
    ldr x11, [x11, #GU_NOW]
    cmp x10, #0
    csinc x10, x10, x11, ne
    eor x10, x10, x10, lsl #13
    eor x10, x10, x10, lsr #7
    eor x10, x10, x10, lsl #17
    str x10, [x9]
    mov w11, #94
    lsr x10, x10, #20
    udiv w12, w10, w11
    msub w0, w12, w11, w10
    add w0, w0, #33
    bl glyph
    ldr s0, [x0, #GL_ADV]
    ldr s1, [sp, #16]
    fcmp s0, s1
    b.eq 2f
    ldr w9, [sp, #20]
    subs w9, w9, #1
    str w9, [sp, #20]
    b.ne 1b
    mov x0, x26
2:  mov x26, x0
    ldp x29, x30, [sp], #32
    ret

; _text_wrap(cstr, w1 width, w2 max lines, x3 TL out[]) -> w0 lines. font.rs split_lines: breaks at \n, else
; at the last space that fits, else in the word; the space or \n is dropped.
; With 0x10000 in w2 as font.rs split, for books: a space at the start of a line does not break it, and none that was
; dropped at the end of the text has a line behind it.
FN _text_wrap
    ENTER 48
    mov x19, x0
    mov w25, w1
    and w26, w2, #0xffff
    lsr w9, w2, #16
    str w9, [sp, #40]
    mov x27, x3
    bl _strlen
    add x20, x19, x0
    mov w21, #0
    mov w22, #TF_SHADOW             ; stands for the caller's flags: only told apart below
    mov w23, #0
    mov w24, #TF_SHADOW
    mov w28, #0                     ; lines
    ucvtf s9, w25
1:  cmp w28, w26
    b.hs 9f
    mov w9, #TL_SIZE
    umaddl x25, w28, w9, x27
    str x19, [x25, #TL_PTR]
    bl 7f                           ; format at the line's start
    movi d8, #0
    str xzr, [sp]                   ; last space: its address, then the format there
    str wzr, [sp, #16]              ; characters on the line
2:  mov x9, x19
    str x9, [sp, #24]               ; the character starts here
    str w23, [sp, #32]
    str w24, [sp, #36]
    bl next_char
    cmp w0, #-1
    b.eq 8f
    cmp w0, #'\n'
    b.eq 5f
    str w0, [sp, #20]
    bl glyph
    ldr s0, [x0, #GL_ADV]
    fadd s8, s8, s0
    tbz w24, #1, 3f
    ldr s0, [x0, #GL_OFFSET]
    fadd s8, s8, s0
3:  ldr w9, [sp, #16]
    cbz w9, 4f
    fcmp s8, s9
    b.gt 6f
4:  add w9, w9, #1
    str w9, [sp, #16]
    ldr w9, [sp, #20]
    cmp w9, #' '
    b.ne 2b
    sub x9, x19, #1                 ; a space is one byte
    ldr w10, [sp, #40]
    cbz w10, 41f
    ldr x10, [x25, #TL_PTR]
    cmp x9, x10
    b.eq 2b
41: str x9, [sp]
    str w23, [sp, #8]
    str w24, [sp, #12]
    b 2b
5:  sub x9, x19, #1                 ; at the line feed
    ldr x10, [x25, #TL_PTR]
    sub x9, x9, x10
    str w9, [x25, #TL_LEN]
    add w28, w28, #1
    b 1b
6:  ldr w9, [sp, #20]               ; too wide
    cmp w9, #' '
    b.eq 5b
    ldr x9, [sp]
    cbz x9, 61f
    ldr x10, [x25, #TL_PTR]
    sub x10, x9, x10
    str w10, [x25, #TL_LEN]
    add x19, x9, #1
    ldp w23, w24, [sp, #8]
    add w28, w28, #1
    b 1b
61: ldr x19, [sp, #24]
    ldp w23, w24, [sp, #32]
    ldr x10, [x25, #TL_PTR]
    sub x10, x19, x10
    str w10, [x25, #TL_LEN]
    add w28, w28, #1
    b 1b
8:  ldr x10, [x25, #TL_PTR]
    sub x9, x20, x10
    str w9, [x25, #TL_LEN]
    cbnz w9, 81f
    ldr w11, [sp, #40]
    cbz w11, 81f
    cbz w28, 81f
    ldrb w11, [x10, #-1]
    cmp w11, #'\n'
    b.ne 9f
81: add w28, w28, #1
9:  mov w0, w28
    LEAVE
7:  orr w9, w23, #0x1000000         ; bit 24 marks a color that a code set
    cmp w23, #0
    ccmp w24, #TF_SHADOW, #0, eq
    csel w9, wzr, w9, eq
    mov w10, #-1
    csel w10, w10, w24, eq
    cmp w23, #0                     ; only formats set: the color stays the caller's
    csel w9, wzr, w9, eq
    stp w9, w10, [x25, #TL_COLOR]
    ret

; _text_fit(x0 ptr, x1 end, s0 width) -> x0 bytes that fit. Font.plainSubstrByWidth
FN _text_fit
fit:
    ENTER 0
    mov x19, x0
    mov x20, x1
    mov x21, x0
    fmov s8, s0
    movi d9, #0
1:  cmp x19, x20
    b.hs 2f
    mov x0, x19
    bl utf8
    cbz w1, 2f
    mov w22, w1
    bl glyph
    ldr s0, [x0, #GL_ADV]
    fadd s9, s9, s0
    fcmp s9, s8
    b.gt 2f
    add x19, x19, w22, uxtw
    b 1b
2:  sub x0, x19, x21
    LEAVE

; ---------------------------------------------------------------- text field

; _textedit_init(TE*, x1 buffer, w2 max characters, w3 x, w4 y, w5 w, w6 h, w7 flags)
FN _textedit_init
    stp x1, xzr, [x0]
    str w2, [x0, #TE_MAX]
    stp xzr, xzr, [x0, #TE_CUR]
    str w7, [x0, #TE_FLAGS]
    stp w3, w4, [x0, #TE_X]
    stp w5, w6, [x0, #TE_W]
    stp xzr, xzr, [x0, #TE_SINCE]
    strb wzr, [x1]
    ret
; _textedit_place(TE*, w1 x, w2 y, w3 w): moves it when the window changes
FN _textedit_place
    stp w1, w2, [x0, #TE_X]
    str w3, [x0, #TE_W]
    ret
; _textedit_set(TE*, cstr): replaces the text, cursor at the end
FN _textedit_set
    ldr x9, [x0, #TE_BUF]
    strb wzr, [x9]
    str wzr, [x0, #TE_LEN]
    str xzr, [x0, #TE_CUR]          ; and TE_SEL
    str wzr, [x0, #TE_SHOW]
    ldr w9, [x0, #TE_FLAGS]
    and w10, w9, #~2                ; also into a field the player cannot edit
    str w10, [x0, #TE_FLAGS]
    stp x29, x30, [sp, #-32]!
    str x0, [sp, #16]
    str w9, [sp, #24]
    bl _textedit_insert
    ldr x0, [sp, #16]
    ldr w9, [sp, #24]
    str w9, [x0, #TE_FLAGS]
    ldp x29, x30, [sp], #32
    ret

; te_count(x19 TE*) -> w0 characters. Leaf.
te_count:
    ldr x9, [x19, #TE_BUF]
    mov w0, #0
1:  ldrb w10, [x9], #1
    cbz w10, 2f
    and w10, w10, #0xc0
    cmp w10, #0x80
    cinc w0, w0, ne
    b 1b
2:  ret

; te_cut(x19 TE*): deletes the selection. w0 = 1 if there was one
te_cut:
    stp x29, x30, [sp, #-16]!
    ldp w9, w10, [x19, #TE_CUR]
    cmp w9, w10
    b.eq 1f
    csel w11, w9, w10, lo
    csel w12, w10, w9, lo
    mov w0, w11
    mov w1, w12
    bl te_remove
    mov w0, #1
    b 2f
1:  mov w0, #0
2:  ldp x29, x30, [sp], #16
    ret
; te_remove(x19 TE*, w0 from, w1 to)
te_remove:
    stp x29, x30, [sp, #-16]!
    ldr x9, [x19, #TE_BUF]
    ldr w10, [x19, #TE_LEN]
    sub w11, w1, w0
    sub w11, w10, w11
    str w11, [x19, #TE_LEN]
    stp w0, w0, [x19, #TE_CUR]
    sub w2, w10, w1
    add w2, w2, #1                  ; with the NUL
    add x12, x9, w1, uxtw
    add x0, x9, w0, uxtw
    mov x1, x12
    bl _memmove
    ldp x29, x30, [sp], #16
    ret

; _textedit_insert(TE*, cstr) -> w0 characters added: over the selection, without control characters and
; section signs, up to the limit
FN _textedit_insert
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov w21, #0
    ldr w9, [x19, #TE_FLAGS]
    tbnz w9, #1, 9f
    bl te_cut
    bl te_count
    mov w22, w0
1:  mov x0, x20
    bl utf8
    cbz w1, 8f
    mov w23, w1
    ldr w9, [x19, #TE_MAX]
    cmp w22, w9
    b.hs 8f
    ldr w9, [x19, #TE_FLAGS]        ; StringUtil.filterText: a line break only where there are several lines
    cmp w0, #'\n'
    b.ne 11f
    tbnz w9, #3, 12f
11: cmp w0, #' '                    ; StringUtil.isAllowedChatCharacter
    b.lo 2f
    cmp w0, #127
    b.eq 2f
    cmp w0, #0xa7
    b.eq 2f
12: ldr x9, [x19, #TE_BUF]
    ldr w10, [x19, #TE_LEN]
    ldr w11, [x19, #TE_CUR]
    add x1, x9, w11, uxtw
    add x0, x1, w23, uxtw
    sub w2, w10, w11
    add w2, w2, #1
    add w10, w10, w23
    str w10, [x19, #TE_LEN]
    add w11, w11, w23
    stp w11, w11, [x19, #TE_CUR]
    str x1, [sp]
    bl _memmove
    ldr x0, [sp]
    mov x1, x20
    mov w2, w23
    bl _memcpy
    add w22, w22, #1
    add w21, w21, #1
2:  add x20, x20, w23, uxtw
    b 1b
8:  bl te_touch
9:  mov w0, w21
    LEAVE
te_touch:                           ; the caret starts a new blink
    ADR x9, _gui
    ldr x9, [x9, #GU_NOW]
    str x9, [x19, #TE_SINCE]
    ret

; _textedit_char(TE*, w1 code point) -> w0 characters added
FN _textedit_char
    stp x29, x30, [sp, #-32]!
    add x9, sp, #16
    str xzr, [x9]
    cmp w1, #0x80
    b.hs 1f
    strb w1, [x9]
    b 4f
1:  cmp w1, #0x800
    b.hs 2f
    lsr w10, w1, #6
    orr w10, w10, #0xc0
    strb w10, [x9]
    b 3f
2:  cmp w1, #0x10000
    b.hs 5f
    lsr w10, w1, #12
    orr w10, w10, #0xe0
    strb w10, [x9], #1
    ubfx w10, w1, #6, #6
    orr w10, w10, #0x80
    strb w10, [x9]
3:  and w10, w1, #0x3f
    orr w10, w10, #0x80
    strb w10, [x9, #1]
    b 4f
5:  lsr w10, w1, #18
    orr w10, w10, #0xf0
    strb w10, [x9], #1
    ubfx w10, w1, #12, #6
    orr w10, w10, #0x80
    strb w10, [x9], #1
    ubfx w10, w1, #6, #6
    orr w10, w10, #0x80
    strb w10, [x9]
    b 3b
4:  add x1, sp, #16
    bl _textedit_insert
    ldp x29, x30, [sp], #32
    ret

; te_left(w0 offset) / te_right -> w0 the neighbouring character boundary. x19 TE*. Leaf.
te_left:
    ldr x9, [x19, #TE_BUF]
1:  cbz w0, 2f
    sub w0, w0, #1
    ldrb w10, [x9, w0, uxtw]
    and w10, w10, #0xc0
    cmp w10, #0x80
    b.eq 1b
2:  ret
te_right:
    ldr x9, [x19, #TE_BUF]
    ldr w11, [x19, #TE_LEN]
1:  cmp w0, w11
    b.hs 2f
    add w0, w0, #1
    ldrb w10, [x9, w0, uxtw]
    and w10, w10, #0xc0
    cmp w10, #0x80
    b.eq 1b
2:  ret
; te_word_left / te_word_right(w0 offset): EditBox.getWordPosition, words end at spaces only. Leaf.
te_word_left:
    ldr w9, [x19, #TE_FLAGS]
    tbnz w9, #3, te_mleft
    ldr x9, [x19, #TE_BUF]
1:  cbz w0, 3f
    sub w10, w0, #1
    ldrb w11, [x9, w10, uxtw]
    cmp w11, #' '
    b.ne 2f
    mov w0, w10
    b 1b
2:  cbz w0, 3f
    sub w10, w0, #1
    ldrb w11, [x9, w10, uxtw]
    cmp w11, #' '
    b.eq 3f
    mov w0, w10
    b 2b
3:  ret
te_word_right:
    ldr w9, [x19, #TE_FLAGS]
    tbnz w9, #3, te_mright
    ldr x9, [x19, #TE_BUF]
1:  ldrb w11, [x9, w0, uxtw]
    cbz w11, 3f
    cmp w11, #' '
    b.eq 2f
    add w0, w0, #1
    b 1b
2:  ldrb w11, [x9, w0, uxtw]
    cmp w11, #' '
    b.ne 3f
    add w0, w0, #1
    b 2b
3:  ret

; _text_space(w0 code point) -> w0 1 when it is Character.isWhitespace. horizon-mod-vocab widgets_text_edit.rs java_whitespace. Leaf, keeps all but w0, w9
FN _text_space
    mov w9, w0
    cmp w9, #' '
    b.hi 1f
    b.eq 8f
    cmp w9, #9                      ; tab to carriage return
    b.lo 7f
    cmp w9, #13
    b.ls 8f
    cmp w9, #0x1c
    b.hs 8f
7:  mov w0, #0
    ret
8:  mov w0, #1
    ret
1:  mov w0, #0x1680
    cmp w9, w0
    b.lo 7b
    b.eq 8b
    sub w9, w9, #0x2000
    cmp w9, #0x1000
    b.eq 8b
    cmp w9, #0x0a                   ; to the hair space, but not the figure space
    b.hi 2f
    cmp w9, #7
    b.eq 7b
    b 8b
2:  cmp w9, #0x28                   ; line and paragraph separator, mathematical space
    b.eq 8b
    cmp w9, #0x29
    b.eq 8b
    cmp w9, #0x5f
    b.eq 8b
    b 7b
; te_mleft(w0 from) / te_mright -> w0: multiline_word_position, a word ends at white space, and at the text's end the last
; character counts as the one the cursor is at. x19 TE*
te_mclamp:
    ldr w9, [x19, #TE_LEN]
    cmp w0, w9
    b.hs te_left
    ret
te_mleft:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x20, x21, [sp, #16]
    str x22, [sp, #32]
    bl te_mclamp
    mov w20, w0
    mov w21, #1                     ; first over the space, then over the word
1:  cbz w20, 9f
    mov w0, w20
    bl te_left
    mov w22, w0
    ldr x9, [x19, #TE_BUF]
    add x0, x9, w0, uxtw
    bl utf8
    bl _text_space
    cmp w0, w21
    b.ne 2f
    mov w20, w22
    b 1b
2:  subs w21, w21, #1
    b.eq 1b
9:  mov w0, w20
    ldp x20, x21, [sp, #16]
    ldr x22, [sp, #32]
    ldp x29, x30, [sp], #48
    ret
te_mright:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x20, x21, [sp, #16]
    str x22, [sp, #32]
    bl te_mclamp
    mov w20, w0
    mov w21, #0                     ; first over the word, then over the space
1:  ldr x9, [x19, #TE_BUF]
    add x0, x9, w20, uxtw
    bl utf8
    cbz w1, 9b
    mov w22, w1
    bl _text_space
    cmp w0, w21
    b.ne 2f
    add w20, w20, w22
    b 1b
2:  cbnz w21, 9b
    mov w21, #1
    b 1b
; _textedit_word(TE*): selectWordAtCursor: the word before the cursor is selected, up to the white space behind it
FN _textedit_word
    ENTER
    mov x19, x0
    ldr w0, [x19, #TE_CUR]
    bl te_mleft
    str w0, [x19, #TE_SEL]
    mov w20, w0
1:  ldr x9, [x19, #TE_BUF]
    add x0, x9, w20, uxtw
    bl utf8
    cbz w1, 2f
    mov w21, w1
    bl _text_space
    cbnz w0, 2f
    add w20, w20, w21
    b 1b
2:  str w20, [x19, #TE_CUR]
    bl te_touch
    LEAVE
; _textedit_open(TE*, x1 its text, NUL-terminated): this is the buffer now, just as it is. The cursor at the end
FN _textedit_open
    ENTER
    mov x19, x0
    str x1, [x19, #TE_BUF]
    mov x0, x1
    bl _strlen
    str w0, [x19, #TE_LEN]
    stp w0, w0, [x19, #TE_CUR]
    str wzr, [x19, #TE_SHOW]
    bl te_touch
    LEAVE
; _textedit_seek(TE*, w1 to, w2 1 = the other end of the selection stays)
FN _textedit_seek
    str w1, [x0, #TE_CUR]
    cbnz w2, 1f
    str w1, [x0, #TE_SEL]
1:  ADR x9, _gui
    ldr x9, [x9, #GU_NOW]
    str x9, [x0, #TE_SINCE]
    ret

; _textedit_key(TE*, w1 virtual key, w2 MOD_*) -> w0 0 not its key, 1 used, 2 the text changed
FN _textedit_key
    ENTER 0
    mov x19, x0
    mov w20, w1
    mov w21, w2
    ldr w22, [x19, #TE_FLAGS]
    ldr w0, [x19, #TE_CUR]
    cmp w20, #VK_LEFT
    b.eq 1f
    cmp w20, #VK_RIGHT
    b.eq 2f
    cmp w20, #VK_HOME
    b.eq 3f
    cmp w20, #VK_END
    b.eq 4f
    cmp w20, #VK_DELETE
    b.eq 5f
    cmp w20, #VK_FWDDELETE
    b.eq 6f
    tbz w21, #1, 90f
    cmp w20, #VK_A
    b.eq 10f
    cmp w20, #VK_C
    b.eq 11f
    cmp w20, #VK_X
    b.eq 12f
    cmp w20, #VK_V
    b.eq 13f
90: mov w0, #0
    LEAVE
1:  tbnz w21, #1, 101f
    bl te_left
    b 7f
101: bl te_word_left
    b 7f
2:  tbnz w21, #1, 102f
    bl te_right
    b 7f
102: bl te_word_right
    b 7f
3:  mov w0, #0
    b 7f
4:  ldr w0, [x19, #TE_LEN]
7:  str w0, [x19, #TE_CUR]          ; Shift keeps the other end of the selection
    tbnz w21, #0, 71f
    str w0, [x19, #TE_SEL]
71: bl te_touch
    mov w0, #1
    LEAVE
5:  tbnz w22, #1, 91f
    bl te_cut
    cbnz w0, 92f
    ldr w0, [x19, #TE_CUR]
    mov w23, w0
    tbnz w21, #1, 105f
    bl te_left
    b 51f
105: bl te_word_left
51: mov w1, w23
    b 8f
6:  tbnz w22, #1, 91f
    bl te_cut
    cbnz w0, 92f
    ldr w0, [x19, #TE_CUR]
    mov w23, w0
    tbnz w21, #1, 106f
    bl te_right
    b 61f
106: bl te_word_right
61: mov w1, w0
    mov w0, w23
8:  cmp w0, w1
    b.eq 91f
    bl te_remove
92: bl te_touch
    mov w0, #2
    LEAVE
91: mov w0, #1
    LEAVE
10: ldr w9, [x19, #TE_LEN]
    stp w9, wzr, [x19, #TE_CUR]
    b 91b
11: bl te_copy
    b 91b
12: bl te_copy
    cbz w0, 91b
    tbnz w22, #1, 91b
    bl te_cut
    b 92b
13: tbnz w22, #1, 91b
    ADR x20, clip_buf
    mov x0, x20
    mov w1, #CLIP_MAX
    bl _clip_get
    mov x0, x19
    mov x1, x20
    bl _textedit_insert
    b 92b
te_copy:                            ; the selection to the clipboard. w0 = 1 if there is one
    stp x29, x30, [sp, #-16]!
    ldp w9, w10, [x19, #TE_CUR]
    cmp w9, w10
    csel w11, w9, w10, lo
    csel w12, w10, w9, lo
    mov w0, #0
    b.eq 1f
    sub w2, w12, w11
    mov w13, #CLIP_MAX-1
    cmp w2, w13
    csel w2, w2, w13, lo
    ldr x1, [x19, #TE_BUF]
    add x1, x1, w11, uxtw
    ADR x0, clip_buf
    strb wzr, [x0, w2, uxtw]
    bl _memcpy
    ADR x0, clip_buf
    bl _clip_set
    mov w0, #1
1:  ldp x29, x30, [sp], #16
    ret

; te_inner(x19 TE*) -> w0 inner width, w1 text x, w2 text y. Leaf.
te_inner:
    ldp w1, w2, [x19, #TE_X]
    ldp w0, w9, [x19, #TE_W]
    ldr w10, [x19, #TE_FLAGS]
    tbz w10, #0, 1f
    sub w0, w0, #8
    add w1, w1, #4
    sub w9, w9, #8
    add w2, w2, w9, asr #1
1:  ret

; te_layout(x19 TE*) -> w0 bytes shown: scrolls so that the cursor is visible. ui.rs EditBox::layout
te_layout:
    stp x29, x30, [sp, #-32]!
    ldr w9, [x19, #TE_LEN]
    ldp w10, w11, [x19, #TE_CUR]
    ldr w12, [x19, #TE_SHOW]
    cmp w12, w9
    csel w12, w12, w9, ls
    cmp w10, w12
    b.hi 1f
    cbz w12, 1f
    mov w12, w10
    b.ne 1f
    mov w12, #0                     ; the first one shown: step back a field's width
1:  str w12, [x19, #TE_SHOW]
2:  bl te_inner
    ucvtf s0, w0
    ldr x9, [x19, #TE_BUF]
    ldr w10, [x19, #TE_LEN]
    ldr w11, [x19, #TE_SHOW]
    add x0, x9, w11, uxtw
    add x1, x9, w10, uxtw
    bl fit
    ldr w11, [x19, #TE_SHOW]
    ldr w10, [x19, #TE_CUR]
    add w12, w11, w0
    cmp w10, w12
    b.ls 3f
    ldr w9, [x19, #TE_LEN]
    cmp w11, w9
    b.hs 3f
    mov w0, w11
    bl te_right
    str w0, [x19, #TE_SHOW]
    b 2b
3:  ldp x29, x30, [sp], #32
    ret

; _textedit_click(TE*, w1 mouse x, w2 0 click, 1 with Shift or dragging, 2 double click)
FN _textedit_click
    ENTER 0
    mov x19, x0
    mov w20, w1
    mov w21, w2
    bl te_layout
    bl te_inner
    sub w9, w20, w1
    cmp w9, #0
    csel w9, w9, wzr, gt
    cmp w9, w0
    csel w9, w9, w0, lt
    scvtf s0, w9
    ldr x9, [x19, #TE_BUF]
    ldr w10, [x19, #TE_LEN]
    ldr w22, [x19, #TE_SHOW]
    add x0, x9, w22, uxtw
    add x1, x9, w10, uxtw
    bl fit
    add w0, w0, w22
    cmp w21, #2
    b.eq 2f
    str w0, [x19, #TE_CUR]
    cbnz w21, 1f
    str w0, [x19, #TE_SEL]
1:  bl te_touch
    LEAVE
2:  mov w20, w0                     ; the word: back to a space, on past the next ones
    bl te_right
    bl te_word_left
    str w0, [x19, #TE_SEL]
    mov w0, w20
    bl te_word_right
    str w0, [x19, #TE_CUR]
    b 1b

; _textedit_draw(TE*, w1 focused)
FN _textedit_draw
    ENTER 16
    mov x19, x0
    mov w20, w1
    ldr w28, [x19, #TE_FLAGS]
    tbz w28, #0, 1f
    CSTR x0, "gui/sprites/widget/text_field"
    cbz w20, 2f
    CSTR x0, "gui/sprites/widget/text_field_highlighted"
2:  bl _gui_tex
    ldp w1, w2, [x19, #TE_X]
    ldp w3, w4, [x19, #TE_W]
    mov w5, #-1
    bl _gui_sprite
1:  bl te_layout
    mov w21, w0                     ; bytes shown
    bl te_inner
    mov w22, w1                     ; text x
    mov w23, w2
    MOV32 w24, 0xffe0e0e0
    MOV32 w9, 0xff707070
    tst w28, #2
    csel w24, w24, w9, eq
    tst w28, #4
    csinv w24, w24, wzr, eq
    ldr x25, [x19, #TE_BUF]
    ldr w9, [x19, #TE_SHOW]
    add x25, x25, w9, uxtw          ; first byte shown
    ldr w10, [x19, #TE_CUR]
    sub w26, w10, w9                ; cursor within it
    mov w27, w22                    ; pen
    ldr w9, [x19, #TE_LEN]
    cbnz w9, 3f
    ldr x0, [x19, #TE_HINT]
    cbz x0, 3f
    cbnz w20, 3f
    mov w1, w22
    mov w2, w23
    MOV32 w3, 0xff555555
    mov w4, #TF_SHADOW
    bl _text_draw
3:  cbz w21, 4f
    cmp w26, #0
    csel w9, w26, w21, ge
    cmp w9, w21
    csel w9, w9, w21, ls
    mov x0, x25
    add x1, x25, w9, uxtw
    bl 8f
    add w27, w27, w0
    add w27, w27, #1
4:  bl te_count                     ; a bar inside the text or when it is full, else "_"
    ldr w9, [x19, #TE_MAX]
    cmp w0, w9
    cset w10, hs
    ldr w9, [x19, #TE_CUR]
    ldr w11, [x19, #TE_LEN]
    cmp w9, w11
    csinc w10, w10, wzr, hs
    str w10, [sp]
    sub w27, w27, w10
    cmp w26, w21
    b.hs 5f
    mov x0, x25
    add x0, x0, w26, uxtw
    add x1, x25, w21, uxtw
    bl 8f
5:  ldr w9, [sp]                    ; what could follow
    cbnz w9, 51f
    ADR x9, ts_te
    ldr x10, [x9]
    ldr x0, [x9, #24]
    cmp x10, x19
    ccmp x0, #0, #4, eq
    b.eq 51f
    sub w1, w27, #1
    mov w2, w23
    MOV32 w3, 0xff808080
    mov w4, #TF_SHADOW
    bl _text_draw
51: ; selection
    ldr w9, [x19, #TE_SEL]
    ldr w10, [x19, #TE_SHOW]
    subs w9, w9, w10
    csel w9, w9, wzr, ge
    cmp w9, w21
    csel w9, w9, w21, ls
    cmp w9, w26
    b.eq 6f
    mov x0, x25
    add x1, x25, w9, uxtw
    mov w2, #0
    bl measure
    fcvtps w9, s0
    add w9, w9, w22
    sub w9, w9, #1
    ldr w10, [x19, #TE_X]
    ldr w11, [x19, #TE_W]
    add w10, w10, w11
    cmp w9, w10
    csel w9, w9, w10, lt
    cmp w27, w10
    csel w11, w27, w10, lt
    cmp w9, w11
    csel w12, w9, w11, lt
    csel w13, w11, w9, lt
    scvtf s0, w12
    scvtf s2, w13
    sub w14, w23, #1
    scvtf s1, w14
    add w14, w14, #11
    scvtf s3, w14
    movi d4, #0
    movi d5, #0
    movi d6, #0
    movi d7, #0
    mov w0, #-1
    MOV32 w1, (HL_INVERT|HL_SOLID)  ; inverted, blue full: vanilla's text highlight
    bl _gui_quad
6:  cbz w20, 9f
    mov w0, w27                     ; an input method composes there
    mov w1, w23
    mov w2, #10
    bl _ime_caret
    ADR x9, _gui
    ldr x9, [x9, #GU_NOW]
    ldr x10, [x19, #TE_SINCE]
    subs x9, x9, x10
    csel x9, x9, xzr, hs
    MOV32 w10, 300000000
    udiv x9, x9, x10
    tbnz w9, #0, 9f
    ldr w9, [sp]
    cbz w9, 7f
    mov w0, w27
    sub w1, w23, #1
    mov w2, #1
    mov w3, #11
    mov w4, w24
    bl _gui_fill
    b 9f
7:  CSTR x0, "_"
    mov w1, w27
    mov w2, w23
    mov w3, w24
    mov w4, #TF_SHADOW
    bl _text_draw
9:  LEAVE
8:  str x30, [sp, #8]               ; bytes x0..x1 at the pen -> w0 width
    scvtf s0, w27
    scvtf s1, w23
    mov w2, w24
    bl te_run
    fcvtps w0, s0
    ldr x30, [sp, #8]
    ret
; te_run(x0 ptr, x1 end, s0 x, s1 y, w2 color, x19 TE*) -> s0 advance: in the colors of _textedit_style
te_run:
    ENTER
    mov x20, x0
    mov x21, x1
    mov w22, w2
    fmov s8, s0
    fmov s9, s1
    movi d10, #0
    ldr x23, [x19, #TE_BUF]
    ADR x9, ts_te
    ldp x10, x24, [x9]              ; field, runs
    ldr w25, [x9, #16]
    cmp x10, x19
    csel w25, w25, wzr, eq
1:  cmp x20, x21
    b.hs 9f
    mov x26, x21
    mov w27, w22
    cbz w25, 3f
    ldp w10, w11, [x24]
    add x10, x23, x10
    cmp x10, x20
    b.hi 2f
    add x24, x24, #8                ; this run is over
    sub w25, w25, #1
    b 1b
2:  cmp x10, x21
    csel x26, x10, x21, lo
    mov w27, w11
3:  mov x0, x20
    mov x1, x26
    fadd s0, s8, s10
    fmov s1, s9
    mov w2, w27
    mov w3, #TF_SHADOW
    mov w4, w2
    mov w5, w3
    bl run
    fadd s10, s10, s0
    mov x20, x26
    b 1b
9:  fmov s0, s10
    LEAVE
; _textedit_style(TE*, const {u32 end byte, u32 color} runs[], w2 how many, cstr rest): how that one field draws its
; text, and a gray text after it while the cursor is at the end, or 0. All of it must stay. TE* 0: none
FN _textedit_style
    ADR x9, ts_te
    stp x0, x1, [x9]
    str w2, [x9, #16]
    str x3, [x9, #24]
    ret
.zerofill __DATA,__bss,ts_te,32,3
