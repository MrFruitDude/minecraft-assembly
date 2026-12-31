; pack.s against build/pack/t_pack.fix, which tools/pack/check.py writes from Mojang's reports, the jar and
; Horizon's facts without using build.py. Then edge cases, damaged packs and random corruption.
.include "test.inc"
.include "parity.inc"

.set COPY_FD, 0         ; frame: descriptor of the damaged copy
.set LEN, 8             ; scratch u64
.set OLD, 16            ; bytes under a patch
.set NEW, 24
.set PATH, 32           ; long text buffer, 640 bytes
.set FRAME, 688

; r = string at fixture offset stored at [x19, #at]
.macro FSTR r, at
    ldr w9, [x19, #\at]
    add \r, x20, x9
.endm
; Starts a table: w21 rows at x19, w22 = 0, checks that it is not empty
.macro TABLE name
    ldr w21, [x19], #4
    mov w22, #0
    cmp w21, #0
    cset x0, ne
    CHECK "\name rows", #0
.endm
.macro EQ name, idx
    cset x0, eq
    CHECK "\name", \idx
.endm
; _st_find(text) must be -1
.macro NOSTATE text
    CSTR x0, "\text"
    CKCALL _st_find
    cmn w0, #1
    EQ "bad state \text", #0
.endm

.section __TEXT,__const
.p2align 3
; Damage that must be refused: section (255: from the start of the file), bytes, record offset, value
.macro BAD sec, width, at, value
    .quad \sec, \width, \at, \value
.endm
t_bad:
    BAD 255, 1, 0, 'X'                                  ; 0 magic
    BAD 255, 1, 7, '2'
    BAD 255, 8, 8, 2                                    ; 2 version
    BAD 255, 8, 8, 0
    BAD 255, 8, PK_HDR + 16*SEC_STATES, 0x40000000      ; 4 section starts past the end
    BAD 255, 8, PK_HDR + 16*SEC_STATES + 8, 48*0x1000000 ; 5 section ends past the end
    BAD 255, 8, PK_HDR + 16*SEC_STATES, 0xfffffffffffffff0  ; 6 start + length wraps
    BAD 255, 8, PK_HDR + 16*SEC_JSONDATA + 8, 0xffffffffffffffff
    BAD 255, 8, PK_HDR + 16*SEC_STATES + 8, 47          ; 8 part of a record
    BAD 255, 8, PK_HDR + 16*SEC_STRINGS + 8, 0          ; 9 no strings
    BAD 255, 8, PK_HDR + 16*SEC_STRINGS + 8, 16         ; 10 too few strings
    BAD SEC_STRINGS, 1, 0, 'a'                          ; 11 offset 0 is not ""
    BAD SEC_BLOCKS, 4, BK_SIZE*7 + BK_NAME, 0xffffffff  ; 12 string offset
    BAD SEC_LANG, 4, LG_SIZE*9 + LG_VAL, 0x7fffffff
    BAD SEC_ENCHANTS, 4, 4, 0x7fffffff
    BAD SEC_BLOCKS, 4, BK_SIZE*7 + BK_COUNT, 0xffffffff ; 15 more states than there are
    BAD SEC_BLOCKS, 4, BK_SIZE*7 + BK_FIRST, 0xffffffff
    BAD SEC_BLOCKS, 4, BK_SIZE*7 + BK_DEFAULT, 0        ; 17 default state of another block
    BAD SEC_BLOCKS, 2, BK_SIZE*7 + BK_NPROPS, 0xffff
    BAD SEC_PROPS, 2, PR_NVALS, 0xffff
    BAD SEC_PROPS, 2, PR_NVALS, 0                       ; 20 a property without values
    BAD SEC_TAGS, 4, TG_SIZE*3 + TG_FIRST, 0x7fffffff
    BAD SEC_TAGS, 4, TG_SIZE*3 + TG_COUNT, 0xffffffff
    BAD SEC_REGISTRIES, 4, RG_COUNT, 0x7fffffff
    BAD SEC_JSON, 4, JF_LEN, 0x7fffffff
    BAD SEC_SHAPES, 4, 8, 0x7fffffff
    BAD SEC_STATES, 2, ST_SIZE*100 + ST_BLOCK, 0xffff   ; 26 references
    BAD SEC_STATES, 2, ST_SIZE*100 + ST_ITEM, 0xffff
    BAD SEC_STATES, 2, ST_SIZE*100 + ST_COLL, 0xffff
    BAD SEC_STATES, 2, ST_SIZE*100 + ST_OUTL, 0xffff
    BAD SEC_ITEMS, 2, IT_SIZE*4 + IT_BLOCK, 0xffff
    BAD SEC_ITEMS, 2, IT_SIZE*4 + IT_FOOD, 0xffff
    BAD SEC_ITEMS, 2, IT_SIZE*4 + IT_TOOL, 0xffff
t_bad_end:
t_trunc: .quad 0, 1, 16, PK_HDR + 16*PK_NSEC - 1, PK_HDR + 16*PK_NSEC, 100000
t_trunc_end:
.text

; t_closed(x0 index): no pack is open, so everything says "not there"
t_closed:
    ENTER 16
    mov x19, x0
    CSTR x0, "minecraft:stone"
    CKCALL _blk_find
    cmn w0, #1
    EQ "closed _blk_find", x19
    CSTR x0, "minecraft:stone"
    CKCALL _st_find
    cmn w0, #1
    EQ "closed _st_find", x19
    mov w0, #SEC_STATES
    mov x1, sp
    CKCALL _pack_sec
    ldr x1, [sp]
    orr x0, x0, x1
    cmp x0, #0
    EQ "closed _pack_sec", x19
    CSTR x0, "minecraft:item"
    mov w1, #1
    CKCALL _reg_name
    cmp x0, #0
    EQ "closed _reg_name", x19
    mov w0, #0
    CSTR x1, "minecraft:logs"
    CKCALL _tag_find
    cmn w0, #1
    EQ "closed _tag_find", x19
    CSTR x0, "block.minecraft.stone"
    CKCALL _lang_get
    cmp x0, #0
    EQ "closed _lang_get", x19
    mov w0, #5
    CSTR x1, "axis"
    CKCALL _st_get
    cmn w0, #1
    EQ "closed _st_get", x19
    LEAVE

; t_poke(): uses a pack that opened although a field was damaged. Answers may be wrong, reads must stay inside.
t_poke:
    ENTER 16
    mov w19, #0
1:  MOV32 w20, 5303
    mul w20, w20, w19
    mov w0, w20
    CSTR x1, "facing"
    bl _st_get_str
    cbz x0, 2f
    bl _strlen
2:  mov w0, w20
    CSTR x1, "waterlogged"
    CSTR x2, "true"
    bl _st_with
    bl _st_rec
    ldrh w0, [x0, #ST_OUTL]
    mov w0, w19
    mov w1, w20
    bl _tag_has
    add w19, w19, #1
    cmp w19, #8
    b.lo 1b
    CSTR x0, "minecraft:oak_stairs[half=top]"
    bl _st_find
    CSTR x0, "item.minecraft.apple"
    bl _lang_get
    cbz x0, 3f
    bl _strlen
3:  CSTR x0, "worldgen/noise_settings/overworld"
    mov x1, sp
    bl _json_file
    cbz x0, 4f
    ldr x1, [sp]
    bl _rt_hash64
4:  CSTR x0, "minecraft:item"
    mov w1, #9
    bl _reg_name
    cbz x0, 5f
    bl _strlen
5:  LEAVE

FN _main
    ENTER FRAME
    ; ---- before any pack is open
    mov x0, #1000
    bl t_closed
    CSTR x0, "build/pack/no_such.pack"
    CKCALL _pack_open
    cmn w0, #1
    EQ "missing pack", #0
    CSTR x0, "build"
    CKCALL _pack_open
    cmn w0, #1
    EQ "folder as pack", #0

    CSTR x0, "build/pack/26.4.1.pack"
    mov w1, #0
    bl _access
    mov w19, w0
    CSTR x0, "build/pack/t_pack.fix"
    add x1, sp, #LEN
    bl _rt_read_file
    cmp w19, #0
    ccmp x0, #0, #4, eq
    b.ne 1f
    CSTR x0, "SKIP pack: run tools/pack/build.sh, then python3 -I tools/pack/check.py"
    bl _puts
    mov w0, #0
    LEAVE
1:  mov x28, x0
    add x20, x0, #4                     ; strings
    ldr w9, [x0]
    add x19, x20, x9
    ldr w9, [x19], #4
    MOV32 w10, 0x314b5054               ; TPK1
    cmp w9, w10
    EQ "fixture magic", #0
    CSTR x0, "build/pack/26.4.1.pack"
    CKCALL _pack_open
    mov w24, w0
    cmp w0, #0
    EQ "open", #0
    cbnz w24, 99f

    ; ---- 1: every state by its full text, one property read, one changed
    TABLE states
10: cmp w22, w21
    b.hs 19f
    FSTR x0, 0
    CKCALL _st_find
    ldr w9, [x19, #4]
    cmp w0, w9
    EQ "_st_find", x22
    ldr w9, [x19, #16]
    cmn w9, #1
    b.eq 18f                            ; a block without properties
    ldr w0, [x19, #4]
    FSTR x1, 8
    CKCALL _st_get
    ldr w9, [x19, #16]
    cmp w0, w9
    EQ "_st_get", x22
    ldr w0, [x19, #4]
    FSTR x1, 8
    CKCALL _st_get_str
    cbz x0, 11f
    FSTR x1, 12
    bl _strcmp
    cmp w0, #0
    cset x0, eq
11: CHECK "_st_get_str", x22
    ldr w0, [x19, #4]
    FSTR x1, 8
    FSTR x2, 20
    CKCALL _st_with
    ldr w9, [x19, #24]
    cmp w0, w9
    EQ "_st_with", x22
18: add x19, x19, #28
    add w22, w22, #1
    b 10b
19: mov w23, w21                        ; number of states

    ; ---- 2: names of the seven kinds
    TABLE names
20: cmp w22, w21
    b.hs 29f
    FSTR x0, 4
    ldr w10, [x19]
    ADR x11, t_find
    ldr x16, [x11, w10, uxtw #3]
    bl _ck_call
    ldr w9, [x19, #8]
    cmp w0, w9
    EQ "find by name", x22
    add x19, x19, #12
    add w22, w22, #1
    b 20b

    ; ---- 3: registries, both ways
29: TABLE registries
30: cmp w22, w21
    b.hs 39f
    FSTR x0, 0
    FSTR x1, 4
    CKCALL _reg_find
    ldr w9, [x19, #8]
    cmp w0, w9
    EQ "_reg_find", x22
    FSTR x0, 0
    ldr w1, [x19, #8]
    CKCALL _reg_name
    cbz x0, 31f
    FSTR x1, 4
    bl _strcmp
    cmp w0, #0
    cset x0, eq
31: CHECK "_reg_name", x22
    add x19, x19, #12
    add w22, w22, #1
    b 30b

    ; ---- 4: tag membership
39: TABLE tags
40: cmp w22, w21
    b.hs 49f
    ldr w0, [x19]
    FSTR x1, 4
    CKCALL _tag_find
    mov w24, w0
    cmp w0, #0
    cset x0, ge
    CHECK "_tag_find", x22
    mov w0, w24
    ldr w1, [x19, #8]
    CKCALL _tag_has
    ldr w9, [x19, #12]
    cmp w0, w9
    EQ "_tag_has", x22
    add x19, x19, #16
    add w22, w22, #1
    b 40b

    ; ---- 5: outlines, bit for bit
49: TABLE outlines
50: cmp w22, w21
    b.hs 59f
    ldr w0, [x19]
    CKCALL _st_rec
    ldrh w24, [x0, #ST_OUTL]
    mov w0, #SEC_SHAPES
    mov x1, #0
    CKCALL _pack_sec
    add x0, x0, x24, lsl #3
    ldp w24, w25, [x0]
    ldr w9, [x19, #4]
    cmp w25, w9
    EQ "outline boxes", x22
    mov w0, #SEC_BOXES
    mov x1, #0
    CKCALL _pack_sec
    mov w9, #48
    umaddl x0, w24, w9, x0
    umull x1, w25, w9
    bl _rt_hash64
    ldur x9, [x19, #8]
    cmp x0, x9
    EQ "outline bits", x22
    add x19, x19, #16
    add w22, w22, #1
    b 50b

    ; ---- 6: items and their English names
59: TABLE items
60: cmp w22, w21
    b.hs 69f
    ldr w0, [x19]
    CKCALL _item_rec
    mov x24, x0
    ldrh w9, [x24, #IT_MAXSTACK]
    ldr w10, [x24, #IT_MAXDMG]
    ldp w11, w12, [x19, #4]
    cmp w9, w11
    ccmp w10, w12, #0, eq
    EQ "item stack and durability", x22
    ldr w0, [x24, #IT_LANGKEY]
    CKCALL _pack_str
    mov x24, x0
    FSTR x1, 12
    bl _strcmp
    cmp w0, #0
    EQ "item key", x22
    mov x0, x24
    CKCALL _lang_get
    cbz x0, 61f
    FSTR x1, 16
    bl _strcmp
    cmp w0, #0
    cset x0, eq
61: CHECK "_lang_get", x22
    add x19, x19, #20
    add w22, w22, #1
    b 60b

    ; ---- 7: JSON files
69: TABLE json
70: cmp w22, w21
    b.hs 79f
    FSTR x0, 0
    add x1, sp, #LEN
    CKCALL _json_file
    cbz x0, 71f
    ldr x1, [sp, #LEN]
    ldr w9, [x19, #4]
    cmp x1, x9
    cset x0, eq
    b.ne 71f
    FSTR x0, 0
    mov x1, #0                          ; the length is optional
    CKCALL _json_file
    ldr x1, [sp, #LEN]
    bl _rt_hash64
    ldur x9, [x19, #8]
    cmp x0, x9
    cset x0, eq
71: CHECK "_json_file", x22
    add x19, x19, #16
    add w22, w22, #1
    b 70b

    ; ---- edge cases
79: NOSTATE ""
    NOSTATE "oak_log"
    NOSTATE "minecraft:nope"
    NOSTATE "minecraft:oak_log["
    NOSTATE "minecraft:oak_log[axis"
    NOSTATE "minecraft:oak_log[axis]"
    NOSTATE "minecraft:oak_log[axis=x"
    NOSTATE "minecraft:oak_log[axis=q]"
    NOSTATE "minecraft:oak_log[axis=]"
    NOSTATE "minecraft:oak_log[=x]"
    NOSTATE "minecraft:oak_log[foo=x]"
    NOSTATE "minecraft:oak_log[axis=x,]"
    NOSTATE "minecraft:oak_log[axis=x]z"
    NOSTATE "minecraft:stone[axis=x]"
    add x0, sp, #PATH                   ; longer than any state text
    mov w1, #'a'
    mov x2, #639
    bl _memset
    strb wzr, [sp, #(PATH + 639)]
    add x0, sp, #PATH
    CKCALL _st_find
    cmn w0, #1
    EQ "long state text", #0
    ; The default oak log stands upright
    CSTR x0, "minecraft:oak_log"
    CKCALL _st_find
    mov w24, w0
    CSTR x0, "minecraft:oak_log[axis=y]"
    CKCALL _st_find
    cmp w0, w24
    EQ "default axis", #0
    CSTR x0, "minecraft:oak_log[]"
    CKCALL _st_find
    cmp w0, w24
    EQ "empty brackets", #0
    CSTR x0, "minecraft:oak_stairs[half=top]"
    CKCALL _st_find
    mov w25, w0
    CSTR x0, "minecraft:oak_stairs[waterlogged=false,shape=straight,half=top,facing=north]"
    CKCALL _st_find
    cmp w0, w25
    EQ "left out properties", #0
    mov w0, w24
    CSTR x1, "axis"
    CSTR x2, "q"
    CKCALL _st_with
    cmp w0, w24
    EQ "_st_with unknown value", #0
    mov w0, w24
    CSTR x1, "half"
    CSTR x2, "top"
    CKCALL _st_with
    cmp w0, w24
    EQ "_st_with unknown property", #0
    mov w0, w24
    CSTR x1, "half"
    CKCALL _st_get
    cmn w0, #1
    EQ "_st_get unknown property", #0
    mov w0, w24
    CSTR x1, "half"
    CKCALL _st_get_str
    cmp x0, #0
    EQ "_st_get_str unknown property", #0
    ; Ids out of range
    mov w0, w23
    CSTR x1, "axis"
    CKCALL _st_get
    cmn w0, #1
    EQ "_st_get past the last state", #0
    mov w0, #-1
    CSTR x1, "axis"
    CSTR x2, "x"
    CKCALL _st_with
    cmn w0, #1
    EQ "_st_with(-1)", #0
    mov w0, #0
    CKCALL _st_rec
    mov x24, x0
    mov w0, w23
    CKCALL _st_rec
    cmp x0, x24
    EQ "_st_rec past the last state", #0
    mov w0, #-1
    CKCALL _st_rec
    cmp x0, x24
    EQ "_st_rec(-1)", #0
    sub w0, w23, #1
    CKCALL _st_rec
    sub x0, x0, x24
    sub w9, w23, #1
    mov w10, #ST_SIZE
    umull x9, w9, w10
    cmp x0, x9
    EQ "_st_rec of the last state", #0
    mov w0, #0
    CKCALL _item_rec
    mov x24, x0
    mov w0, #-1
    CKCALL _item_rec
    cmp x0, x24
    EQ "_item_rec(-1)", #0
    mov w0, #-1
    CKCALL _pack_str
    ldrb w0, [x0]
    cmp w0, #0
    EQ "_pack_str(-1)", #0
    mov w24, #PK_NSEC
80: mov x9, #7
    str x9, [sp, #LEN]
    mov w0, w24
    add x1, sp, #LEN
    CKCALL _pack_sec
    ldr x1, [sp, #LEN]
    orr x0, x0, x1
    cmp x0, #0
    EQ "_pack_sec out of range", x24
    sub w24, w24, #(PK_NSEC + 1)        ; then -1
    cmn w24, #1
    b.eq 80b
    mov w0, #0
    CSTR x1, "minecraft:nope"
    CKCALL _tag_find
    cmn w0, #1
    EQ "unknown tag", #0
    mov w0, #99
    CSTR x1, "minecraft:logs"
    CKCALL _tag_find
    cmn w0, #1
    EQ "unknown tag registry", #0
    mov w0, #-1
    mov w1, #0
    CKCALL _tag_has
    cmp w0, #0
    EQ "_tag_has(-1)", #0
    mov w0, #0
    mov w1, #-1
    CKCALL _tag_has
    cmp w0, #0
    EQ "_tag_has id -1", #0
    CSTR x0, "minecraft:nope"
    CSTR x1, "minecraft:stone"
    CKCALL _reg_find
    cmn w0, #1
    EQ "unknown registry", #0
    CSTR x0, "minecraft:item"
    CSTR x1, "minecraft:nope"
    CKCALL _reg_find
    cmn w0, #1
    EQ "unknown entry", #0
    CSTR x0, "minecraft:item"
    mov w1, #-1
    CKCALL _reg_name
    cmp x0, #0
    EQ "_reg_name(-1)", #0
    CSTR x0, "minecraft:zombie"         ; an entity type, not an item
    CKCALL _item_find
    cmn w0, #1
    EQ "name of another kind", #0
    CSTR x0, "nope"
    CKCALL _lang_get
    cmp x0, #0
    EQ "unknown language key", #0
    CSTR x0, "nope"
    add x1, sp, #LEN
    CKCALL _json_file
    ldr x1, [sp, #LEN]
    orr x0, x0, x1
    cmp x0, #0
    EQ "unknown JSON file", #0

    ; ---- damaged copies, patched in place
    CSTR x0, "build/pack/26.4.1.pack"
    add x1, sp, #LEN
    bl _rt_read_file
    mov x20, x0
    ldr x21, [sp, #LEN]
    CSTR x0, "build/t_pack/bad.pack"
    mov x1, x20
    mov x2, x21
    bl _rt_write_file
    CSTR x0, "build/t_pack/bad.pack"
    mov w1, #2                          ; O_RDWR
    bl _open
    str w0, [sp, #COPY_FD]
    CSTR x0, "build/t_pack/bad.pack"
    CKCALL _pack_open
    cmp w0, #0
    EQ "undamaged copy", #0
    ADR x22, t_bad
    mov x23, #0
81: ldp x24, x25, [x22]                 ; section, width
    ldp x26, x9, [x22, #16]             ; offset, value
    str x9, [sp, #NEW]
    cmp x24, #255
    b.eq 82f
    add x9, x20, #PK_HDR
    add x9, x9, x24, lsl #4
    ldr x9, [x9]
    add x26, x26, x9
82: ldr x9, [x20, x26]
    str x9, [sp, #OLD]
    ldr w0, [sp, #COPY_FD]
    add x1, sp, #NEW
    mov x2, x25
    mov x3, x26
    bl _pwrite
    CSTR x0, "build/t_pack/bad.pack"
    CKCALL _pack_open
    cmn w0, #1
    EQ "damage refused", x23
    mov x0, x23
    bl t_closed
    ldr w0, [sp, #COPY_FD]
    add x1, sp, #OLD
    mov x2, x25
    mov x3, x26
    bl _pwrite
    add x23, x23, #1
    add x22, x22, #32
    ADR x9, t_bad_end
    cmp x22, x9
    b.lo 81b
    CSTR x0, "build/t_pack/bad.pack"    ; every patch was undone
    CKCALL _pack_open
    cmp w0, #0
    EQ "restored copy", #0

    ; ---- random fields damaged: opening may refuse, using what opened must not leave the file
    MOV32 w22, 26041                    ; xorshift32
    mov w23, #0
    mov w24, #0                         ; refused
83: eor w22, w22, w22, lsl #13
    eor w22, w22, w22, lsr #17
    eor w22, w22, w22, lsl #5
    ubfx w9, w22, #3, #5                ; a section
    cmp w9, #SEC_STRINGS
    b.eq 83b
    add x10, x20, #PK_HDR
    add x10, x10, x9, lsl #4
    ldp x26, x11, [x10]
    lsr x11, x11, #1
    cbz x11, 83b
    lsr w12, w22, #8
    udiv x13, x12, x11
    msub x12, x13, x11, x12
    add x26, x26, x12, lsl #1
    cmp w23, #100                       ; the first hundred hit the header
    b.hs 84f
    ubfx w26, w22, #8, #8
    lsl x26, x26, #1
84: mul w9, w22, w22
    str w9, [sp, #NEW]
    ldr x9, [x20, x26]
    str x9, [sp, #OLD]
    ldr w0, [sp, #COPY_FD]
    add x1, sp, #NEW
    mov x2, #2
    mov x3, x26
    bl _pwrite
    CSTR x0, "build/t_pack/bad.pack"
    bl _pack_open
    cbnz w0, 85f
    bl t_poke
    b 86f
85: add w24, w24, #1
86: ldr w0, [sp, #COPY_FD]
    add x1, sp, #OLD
    mov x2, #2
    mov x3, x26
    bl _pwrite
    add w23, w23, #1
    cmp w23, #600
    b.lo 83b
    str x24, [sp, #-16]!
    CSTR x0, "600 random patches: %ld refused, the rest used without a crash\n"
    bl _printf
    add sp, sp, #16

    ; ---- truncated files
    ADR x22, t_trunc
87: ldr w0, [sp, #COPY_FD]
    mov x1, #0
    bl _ftruncate
    ldr w0, [sp, #COPY_FD]
    mov x1, x20
    ldr x2, [x22]
    mov x3, #0
    bl _pwrite
    CSTR x0, "build/t_pack/bad.pack"
    CKCALL _pack_open
    cmn w0, #1
    ldr x9, [x22]
    EQ "truncated pack", x9
    add x22, x22, #8
    ADR x9, t_trunc_end
    cmp x22, x9
    b.lo 87b
    ldr w0, [sp, #COPY_FD]              ; only the tail missing
    mov x1, x20
    sub x2, x21, #64
    mov x3, #0
    bl _pwrite
    CSTR x0, "build/t_pack/bad.pack"
    CKCALL _pack_open
    cmn w0, #1
    EQ "tail missing", #0
    mov x0, #1001
    bl t_closed
    ldr w0, [sp, #COPY_FD]
    bl _close
    CSTR x0, "build/t_pack/bad.pack"
    bl _unlink
    ; A good pack opens again after all that
    CSTR x0, "build/pack/26.4.1.pack"
    CKCALL _pack_open
    cmp w0, #0
    EQ "open again", #0
    CSTR x0, "minecraft:air"
    CKCALL _st_find
    cmp w0, #0
    EQ "air is state 0", #0
99: CSTR x0, "pack"
    bl _t_done
    LEAVE

.section __DATA,__const
.p2align 3
t_find: .quad _blk_find, _item_find, _ent_find, _snd_find, _eff_find, _ench_find, _biome_find
