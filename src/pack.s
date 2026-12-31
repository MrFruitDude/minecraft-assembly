; Data pack: maps build/pack/26.4.1.pack (layout in parity.inc, notes in docs/PARITY-pack.md) and answers
; lookups by name. Everything is read-only after _pack_open, so all other functions are MT.
.include "macros.inc"
.include "parity.inc"

; pk: the open pack. All zero when none is open, which makes every lookup fail cleanly.
.set K_BASE, 0
.set K_SIZE, 8
.set K_TAB, 16          ; hash table: 16-byte slots {u32 hash, u32 string offset, u32 domain, u32 id}
.set K_MASK, 24
.set K_SEC, 32          ; per section: pointer, byte length
.set K_BYTES, K_SEC + 16*PK_NSEC
.zerofill __DATA,__bss,pk,K_BYTES,4
; Name domains. 0 marks an empty slot. DOM_REG + registry index: that registry's entries.
.set DOM_BLOCK, 1
.set DOM_ITEM, 2
.set DOM_ENT, 3
.set DOM_SOUND, 4
.set DOM_EFFECT, 5
.set DOM_ENCH, 6
.set DOM_BIOME, 7
.set DOM_REGISTRY, 8
.set DOM_REG, 16
.set EN_STRIDE, 68      ; SEC_ENCHANTS: one u32 name plus one 64-byte record per enchantment

; r = pointer to section \s, l = its byte length
.macro SEC r, l, s
    ADR \l, pk + K_SEC + 16*\s
    ldp \r, \l, [\l]
.endm

.section __TEXT,__const
.p2align 2
; Record size per section; a section's length must be a multiple of it.
pk_rec: .short 1, ST_SIZE, BK_SIZE, PR_SIZE, 4, 8, 48, IT_SIZE, ET_SIZE, TG_SIZE, 4, RC_SIZE, 4, LT_SIZE, 1, 4
    .short EF_SIZE, EN_STRIDE, BI_SIZE, FD_SIZE, TL_SIZE, TR_SIZE, RG_SIZE, 4, JF_SIZE, 1, LG_SIZE, 1, 1, 1, 1, 1
; String offsets inside records: section, record size, field offset
pk_strf:
    .byte SEC_BLOCKS, BK_SIZE, BK_NAME,  SEC_BLOCKS, BK_SIZE, BK_CLASS,  SEC_PROPS, PR_SIZE, PR_NAME
    .byte SEC_PVALS, 4, 0,  SEC_ITEMS, IT_SIZE, IT_NAME,  SEC_ITEMS, IT_SIZE, IT_LANGKEY
    .byte SEC_ENTTYPES, ET_SIZE, ET_NAME,  SEC_TAGS, TG_SIZE, TG_NAME,  SEC_RECIPES, RC_SIZE, RC_NAME
    .byte SEC_RECIPES, RC_SIZE, RC_GROUP,  SEC_RECIPES, RC_SIZE, RC_SPECIAL,  SEC_LOOT, LT_SIZE, LT_NAME
    .byte SEC_SOUNDS, 4, 0,  SEC_EFFECTS, EF_SIZE, EF_NAME,  SEC_BIOMES, BI_SIZE, BI_NAME
    .byte SEC_REGISTRIES, RG_SIZE, RG_NAME,  SEC_REGNAMES, 4, 0,  SEC_JSON, JF_SIZE, JF_NAME
    .byte SEC_LANG, LG_SIZE, LG_KEY,  SEC_LANG, LG_SIZE, LG_VAL
pk_strf_end:
; first/count pairs that index another section: section, record size, first, count, count bytes, target
pk_rngf:
    .byte SEC_BLOCKS, BK_SIZE, BK_FIRST, BK_COUNT, 4, SEC_STATES
    .byte SEC_BLOCKS, BK_SIZE, BK_PROP0, BK_NPROPS, 2, SEC_PROPS
    .byte SEC_PROPS, PR_SIZE, PR_VAL0, PR_NVALS, 2, SEC_PVALS
    .byte SEC_SHAPES, 8, 0, 4, 4, SEC_BOXES
    .byte SEC_TAGS, TG_SIZE, TG_FIRST, TG_COUNT, 4, SEC_TAGIDS
    .byte SEC_TOOLS, TL_SIZE, TL_RULE0, TL_NRULES, 4, SEC_TOOLRULES
    .byte SEC_REGISTRIES, RG_SIZE, RG_FIRST, RG_COUNT, 4, SEC_REGNAMES
    .byte SEC_LOOT, LT_SIZE, LT_OFF, LT_LEN, 4, SEC_LOOTDATA
    .byte SEC_JSON, JF_SIZE, JF_OFF, JF_LEN, 4, SEC_JSONDATA
pk_rngf_end:
; Sections whose record i carries the name of id i: domain, section, record size, name offset
pk_named:
    .byte DOM_BLOCK, SEC_BLOCKS, BK_SIZE, BK_NAME,  DOM_ITEM, SEC_ITEMS, IT_SIZE, IT_NAME
    .byte DOM_ENT, SEC_ENTTYPES, ET_SIZE, ET_NAME,  DOM_SOUND, SEC_SOUNDS, 4, 0
    .byte DOM_EFFECT, SEC_EFFECTS, EF_SIZE, EF_NAME,  DOM_BIOME, SEC_BIOMES, BI_SIZE, BI_NAME
    .byte DOM_REGISTRY, SEC_REGISTRIES, RG_SIZE, RG_NAME
pk_named_end:
.text

; pk_close(): unmaps the pack and forgets it
pk_close:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    ADR x19, pk
    ldr x0, [x19, #K_TAB]
    bl _free
    ldp x0, x1, [x19, #K_BASE]
    cbz x0, 1f
    bl _munmap
1:  mov x0, x19
    mov x1, #K_BYTES
    bl _bzero
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _pack_open(cstr path) -> 0, or -1 (missing, wrong magic or version, anything out of bounds).
; Replaces a pack opened before. After a failure no pack is open. Main thread, before any other use.
FN _pack_open
    ENTER 160
    mov x19, x0
    bl pk_close
    str xzr, [sp, #-16]!                ; open is variadic
    mov x0, x19
    mov w1, #0
    bl _open
    add sp, sp, #16
    tbnz w0, #31, 9f
    mov w20, w0
    mov x1, sp                          ; struct stat: st_size at 96
    bl _fstat
    ldr x21, [sp, #96]
    cbnz w0, 1f
    cmp x21, #(PK_HDR + 16*PK_NSEC)
    b.lt 1f
    mov x0, #0
    mov x1, x21
    mov w2, #1                          ; PROT_READ
    mov w3, #2                          ; MAP_PRIVATE
    mov w4, w20
    mov x5, #0
    bl _mmap
    cmn x0, #1
    b.eq 1f
    ADR x19, pk
    stp x0, x21, [x19, #K_BASE]
    mov w0, w20
    bl _close
    bl pk_check
    cbz w0, 8f
    bl pk_index
    cbz w0, 8f
    mov w0, #0
    b 7f
1:  mov w0, w20
    bl _close
8:  bl pk_close
9:  mov w0, #-1
7:  LEAVE

; pk_check() -> 1 if the mapped file is well formed. Fills K_SEC. After this every offset and index that
; pack.s or a caller follows from one record to another stays inside its section.
pk_check:
    ENTER
    ADR x19, pk
    ldp x20, x21, [x19, #K_BASE]
    ldp x0, x1, [x20]
    MOV64 x2, PK_MAGIC
    cmp x0, x2
    ccmp x1, #PK_VERSION, #0, eq
    b.ne 90f
    ; Section table: 8-byte aligned, inside the file (written so that nothing can wrap), whole records
    add x22, x20, #PK_HDR
    add x23, x19, #K_SEC
    ADR x24, pk_rec
    mov x25, #PK_NSEC
1:  ldp x0, x1, [x22], #16
    ldrh w2, [x24], #2
    tst x0, #7
    b.ne 90f
    cmp x0, x21
    b.hi 90f
    sub x3, x21, x0
    cmp x1, x3
    b.hi 90f
    udiv x4, x1, x2
    msub x4, x4, x2, x1
    cbnz x4, 90f
    add x0, x20, x0
    cmp x1, #0
    csel x0, x0, xzr, ne                ; empty sections read as NULL
    stp x0, x1, [x23], #16
    subs x25, x25, #1
    b.ne 1b
    ; Strings: starts with "" and ends with a NUL, so any offset below its length is a C string
    SEC x26, x27, SEC_STRINGS
    cbz x27, 90f
    ldrb w0, [x26]
    add x1, x26, x27
    ldrb w1, [x1, #-1]
    orr w0, w0, w1
    cbnz w0, 90f
    ADR x22, pk_strf
    ADR x23, pk_strf_end
2:  ldrb w0, [x22], #1
    ldrb w1, [x22], #1
    ldrb w2, [x22], #1
    add x3, x19, #K_SEC
    add x3, x3, x0, lsl #4
    ldp x4, x5, [x3]
    add x5, x4, x5
3:  cmp x4, x5
    b.hs 4f
    ldr w6, [x4, x2]
    add x4, x4, x1
    cmp x6, x27
    b.lo 3b
    b 90f
4:  cmp x22, x23
    b.lo 2b
    ; Enchantment names lead their section
    SEC x4, x5, SEC_ENCHANTS
    mov x0, #EN_STRIDE
    udiv x5, x5, x0
5:  cbz x5, 6f
    ldr w6, [x4], #4
    sub x5, x5, #1
    cmp x6, x27
    b.lo 5b
    b 90f
    ; first + count pairs
6:  ADR x22, pk_rngf
    ADR x23, pk_rngf_end
    ADR x24, pk_rec
7:  ldrb w0, [x22]
    ldrb w1, [x22, #1]
    ldrb w2, [x22, #2]
    ldrb w3, [x22, #3]
    ldrb w4, [x22, #4]
    ldrb w5, [x22, #5]
    add x22, x22, #6
    add x6, x19, #K_SEC
    add x7, x6, x5, lsl #4
    ldr x7, [x7, #8]
    ldrh w8, [x24, x5, lsl #1]
    udiv x7, x7, x8                     ; records in the target
    add x6, x6, x0, lsl #4
    ldp x9, x10, [x6]
    add x10, x9, x10
8:  cmp x9, x10
    b.hs 11f
    ldr w11, [x9, x2]
    ldr w12, [x9, x3]
    cmp w4, #2
    b.ne 10f
    and w12, w12, #0xffff
    cmp w0, #SEC_PROPS                  ; a property without values would make the lookups divide by 0
    ccmp w12, #0, #0, eq
    b.eq 90f
10: add x9, x9, x1
    add x11, x11, x12
    cmp x11, x7
    b.ls 8b
    b 90f
11: cmp x22, x23
    b.lo 7b
    ; Blocks: the default state is one of the block's own
    SEC x0, x1, SEC_BLOCKS
    add x1, x0, x1
12: cmp x0, x1
    b.hs 13f
    ldp w2, w3, [x0, #BK_FIRST]
    ldr w4, [x0, #BK_DEFAULT]
    add x0, x0, #BK_SIZE
    subs w4, w4, w2
    b.lo 90f
    cmp w4, w3
    b.lo 12b
    b 90f
    ; States: block, item and shapes exist
13: SEC x0, x1, SEC_STATES
    add x1, x0, x1
    SEC x2, x3, SEC_BLOCKS
    lsr x3, x3, #6
    SEC x2, x4, SEC_SHAPES
    lsr x4, x4, #3
    SEC x2, x5, SEC_ITEMS
    lsr x5, x5, #6
14: cmp x0, x1
    b.hs 15f
    ldrh w6, [x0, #ST_BLOCK]
    ldrh w7, [x0, #ST_ITEM]
    ldrh w8, [x0, #ST_COLL]
    ldrh w9, [x0, #ST_OUTL]
    add x0, x0, #ST_SIZE
    cmp x6, x3
    ccmp x7, x5, #2, lo
    ccmp x8, x4, #2, lo
    ccmp x9, x4, #2, lo
    b.lo 14b
    b 90f
    ; Items: block, food and tool exist
15: SEC x0, x1, SEC_ITEMS
    add x1, x0, x1
    SEC x2, x4, SEC_FOODS
    lsr x4, x4, #5
    SEC x2, x5, SEC_TOOLS
    lsr x5, x5, #4
16: cmp x0, x1
    b.hs 17f
    ldrh w6, [x0, #IT_BLOCK]            ; id + 1
    ldrh w7, [x0, #IT_FOOD]
    ldrh w8, [x0, #IT_TOOL]
    add x0, x0, #IT_SIZE
    cmp x6, x3
    b.hi 90f
    cbz w7, 18f
    cmp x7, x4
    b.hs 90f
18: cbz w8, 16b
    cmp x8, x5
    b.lo 16b
    b 90f
17: mov w0, #1
    LEAVE
90: mov w0, #0
    LEAVE

; pk_hash(x0 cstr, w1 domain) -> w0: FNV-1a over the name, seeded with the domain. Leaf, uses x2-x4.
pk_hash:
    MOV32 w2, 0x811c9dc5
    MOV32 w3, 0x01000193
    eor w2, w2, w1
    mul w2, w2, w3
1:  ldrb w4, [x0], #1
    cbz w4, 2f
    eor w2, w2, w4
    mul w2, w2, w3
    b 1b
2:  eor w0, w2, w2, lsr #15
    ret

; pk_put(w0 string offset, w1 domain, w2 id): adds a name. Of equal names the first one added is found.
pk_put:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w5, w0
    mov w6, w1
    mov w7, w2
    SEC x8, x9, SEC_STRINGS
    add x0, x8, x5
    bl pk_hash
    ADR x9, pk
    ldp x8, x9, [x9, #K_TAB]
    and x10, x9, x0
1:  add x11, x8, x10, lsl #4
    ldr w12, [x11, #8]
    cbz w12, 2f
    add x10, x10, #1
    and x10, x10, x9
    b 1b
2:  stp w0, w5, [x11]
    stp w6, w7, [x11, #8]
    ldp x29, x30, [sp], #16
    ret

; pk_index() -> 1: builds the name table, at most half full
pk_index:
    ENTER
    ADR x19, pk
    SEC x0, x1, SEC_REGNAMES
    lsr x20, x1, #2
    SEC x0, x1, SEC_ENCHANTS
    mov x2, #EN_STRIDE
    udiv x1, x1, x2
    add x20, x20, x1
    ADR x21, pk_named
    ADR x22, pk_named_end
1:  ldrb w0, [x21, #1]
    ldrb w1, [x21, #2]
    add x2, x19, #K_SEC
    add x2, x2, x0, lsl #4
    ldr x2, [x2, #8]
    udiv x2, x2, x1
    add x20, x20, x2
    add x21, x21, #4
    cmp x21, x22
    b.lo 1b
    lsl x20, x20, #1
    orr x20, x20, #63
    clz x0, x20
    mov x1, #64
    sub x0, x1, x0
    mov x1, #1
    lsl x23, x1, x0                     ; power of two above twice the names
    mov x0, x23
    mov x1, #16
    bl _calloc
    cbz x0, 9f
    sub x1, x23, #1
    stp x0, x1, [x19, #K_TAB]
    ; Sections with one record per id
    ADR x21, pk_named
2:  ldrb w23, [x21]
    ldrb w0, [x21, #1]
    ldrb w24, [x21, #2]
    ldrb w25, [x21, #3]
    add x2, x19, #K_SEC
    add x2, x2, x0, lsl #4
    ldp x26, x27, [x2]
    add x27, x26, x27
    mov w28, #0
3:  cmp x26, x27
    b.hs 4f
    ldr w0, [x26, x25]
    mov w1, w23
    mov w2, w28
    bl pk_put
    add x26, x26, x24
    add w28, w28, #1
    b 3b
4:  add x21, x21, #4
    cmp x21, x22
    b.lo 2b
    ; Enchantments
    SEC x26, x27, SEC_ENCHANTS
    mov x0, #EN_STRIDE
    udiv x27, x27, x0
    mov x28, #0
5:  cmp x28, x27
    b.hs 6f
    ldr w0, [x26, x28, lsl #2]
    mov w1, #DOM_ENCH
    mov w2, w28
    bl pk_put
    add x28, x28, #1
    b 5b
    ; Every registry's entries under its own domain
6:  SEC x21, x22, SEC_REGISTRIES
    add x22, x21, x22
    mov w23, #DOM_REG
7:  cmp x21, x22
    b.hs 8f
    SEC x26, x0, SEC_REGNAMES
    ldp w0, w27, [x21, #RG_FIRST]
    add x26, x26, x0, lsl #2
    mov w28, #0
10: cmp w28, w27
    b.hs 11f
    ldr w0, [x26, w28, uxtw #2]
    mov w1, w23
    mov w2, w28
    bl pk_put
    add w28, w28, #1
    b 10b
11: add w23, w23, #1
    add x21, x21, #RG_SIZE
    b 7b
8:  mov w0, #1
9:  LEAVE

; pk_find(x0 name, w1 domain) -> w0 id or -1
pk_find:
    ENTER
    mov x19, x0
    mov w20, w1
    ADR x21, pk
    ldp x22, x23, [x21, #K_TAB]
    cbz x22, 8f
    SEC x24, x0, SEC_STRINGS
    mov x0, x19
    bl pk_hash
    mov w25, w0
    and x26, x0, x23
1:  add x27, x22, x26, lsl #4
    ldp w0, w1, [x27]
    ldr w2, [x27, #8]
    cbz w2, 8f
    cmp w0, w25
    ccmp w2, w20, #0, eq
    b.ne 2f
    add x0, x24, x1
    mov x1, x19
    bl _strcmp
    cbz w0, 3f
2:  add x26, x26, #1
    and x26, x26, x23
    b 1b
3:  ldr w0, [x27, #12]
    b 9f
8:  mov w0, #-1
9:  LEAVE

; Lookups by full name ("minecraft:stone"): _xxx_find(cstr) -> id or -1
FN _blk_find
    mov w1, #DOM_BLOCK
    b pk_find
FN _item_find
    mov w1, #DOM_ITEM
    b pk_find
FN _ent_find
    mov w1, #DOM_ENT
    b pk_find
FN _snd_find
    mov w1, #DOM_SOUND
    b pk_find
FN _eff_find
    mov w1, #DOM_EFFECT
    b pk_find
FN _ench_find
    mov w1, #DOM_ENCH
    b pk_find
FN _biome_find
    mov w1, #DOM_BIOME
    b pk_find

; _reg_find(cstr registry, cstr name) -> id or -1
FN _reg_find
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    mov w1, #DOM_REGISTRY
    bl pk_find
    tbnz w0, #31, 1f
    add w1, w0, #DOM_REG
    ldr x0, [sp, #16]
    bl pk_find
1:  ldp x29, x30, [sp], #32
    ret

; _reg_name(cstr registry, w1 id) -> cstr or NULL
FN _reg_name
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    mov w1, #DOM_REGISTRY
    bl pk_find
    tbnz w0, #31, 1f
    ldr w1, [sp, #16]
    SEC x2, x3, SEC_REGISTRIES
    add x2, x2, w0, uxtw #4
    ldp w3, w4, [x2, #RG_FIRST]
    cmp w1, w4
    b.hs 1f
    add w3, w3, w1
    SEC x2, x4, SEC_REGNAMES
    ldr w0, [x2, w3, uxtw #2]
    SEC x2, x3, SEC_STRINGS
    add x0, x2, x0
    b 2f
1:  mov x0, #0
2:  ldp x29, x30, [sp], #32
    ret

; _pack_sec(w0 section, u64 *bytes or NULL) -> pointer, NULL when the section is empty or unknown
FN _pack_sec
    mov x2, #0
    mov x3, #0
    cmp w0, #PK_NSEC
    b.hs 1f
    ADR x4, pk + K_SEC
    add x4, x4, w0, uxtw #4
    ldp x2, x3, [x4]
1:  cbz x1, 2f
    str x3, [x1]
2:  mov x0, x2
    ret

; _pack_str(w0 offset) -> cstr; "" for an offset outside the strings. The pack must be open.
FN _pack_str
    SEC x2, x3, SEC_STRINGS
    mov w0, w0
    cmp x0, x3
    csel x0, x0, xzr, lo
    add x0, x2, x0
    ret

; _st_rec(w0 state) -> ST*. An id out of range gives state 0 (air). NULL only without a pack.
FN _st_rec
    SEC x2, x3, SEC_STATES
    mov w1, #ST_SIZE
    umull x0, w0, w1
    cmp x0, x3
    csel x0, x0, xzr, lo
    add x0, x2, x0
    ret

; _item_rec(w0 item) -> IT*. An id out of range gives item 0 (air). NULL only without a pack.
FN _item_rec
    SEC x2, x3, SEC_ITEMS
    ubfiz x0, x0, #6, #32
    cmp x0, x3
    csel x0, x0, xzr, lo
    add x0, x2, x0
    ret

; pk_prop(w0 state, x1 property name) -> x0 PR* or NULL, w1 state index inside its block, x2 BK*
pk_prop:
    ENTER
    mov x19, x1
    mov w20, w0
    mov x0, #0
    SEC x2, x3, SEC_STATES
    mov w1, #ST_SIZE
    umull x4, w20, w1
    cmp x4, x3
    b.hs 9f
    ldrh w4, [x2, x4]                   ; ST_BLOCK
    SEC x21, x3, SEC_BLOCKS
    add x21, x21, x4, lsl #6
    ldrh w22, [x21, #BK_NPROPS]
    ldr w0, [x21, #BK_PROP0]
    SEC x23, x3, SEC_PROPS
    add x23, x23, x0, lsl #4
    SEC x24, x3, SEC_STRINGS
1:  cbz w22, 8f
    ldr w0, [x23, #PR_NAME]
    add x0, x24, x0
    mov x1, x19
    bl _strcmp
    cbz w0, 2f
    add x23, x23, #PR_SIZE
    sub w22, w22, #1
    b 1b
8:  mov x23, #0
2:  mov x0, x23
    ldr w1, [x21, #BK_FIRST]
    sub w1, w20, w1
    mov x2, x21
9:  LEAVE

; pk_value(x0 PR*, x1 value text) -> w0 value index or -1
pk_value:
    ENTER
    mov x19, x1
    ldrh w20, [x0, #PR_NVALS]
    ldr w1, [x0, #PR_VAL0]
    SEC x21, x3, SEC_PVALS
    add x21, x21, x1, lsl #2
    SEC x22, x3, SEC_STRINGS
    mov w23, #0
1:  cmp w23, w20
    b.hs 8f
    ldr w0, [x21, w23, uxtw #2]
    add x0, x22, x0
    mov x1, x19
    bl _strcmp
    cbz w0, 2f
    add w23, w23, #1
    b 1b
8:  mov w23, #-1
2:  mov w0, w23
    LEAVE

; _st_get(w0 state, cstr prop) -> value index, or -1 without that property
FN _st_get
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl pk_prop
    cbz x0, 1f
    ldrh w2, [x0, #PR_NVALS]
    ldrh w3, [x0, #PR_STRIDE]
    udiv w1, w1, w3
    udiv w4, w1, w2
    msub w0, w4, w2, w1
    b 2f
1:  mov w0, #-1
2:  ldp x29, x30, [sp], #16
    ret

; _st_get_str(w0 state, cstr prop) -> the value's text or NULL
FN _st_get_str
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl pk_prop
    cbz x0, 1f
    ldrh w2, [x0, #PR_NVALS]
    ldrh w3, [x0, #PR_STRIDE]
    ldr w5, [x0, #PR_VAL0]
    udiv w1, w1, w3
    udiv w4, w1, w2
    msub w1, w4, w2, w1
    add w1, w1, w5
    SEC x2, x3, SEC_PVALS
    ldr w1, [x2, w1, uxtw #2]
    SEC x2, x3, SEC_STRINGS
    add x0, x2, x1
1:  ldp x29, x30, [sp], #16
    ret

; pk_with(w0 state, x1 prop, x2 value) -> w0 new state, w1 = 1; unchanged and w1 = 0 without that value
pk_with:
    ENTER
    mov w19, w0
    mov x20, x2
    bl pk_prop
    cbz x0, 8f
    mov x21, x0
    mov w22, w1
    mov x23, x2
    mov x1, x20
    bl pk_value
    tbnz w0, #31, 8f
    ldrh w2, [x21, #PR_NVALS]
    ldrh w3, [x21, #PR_STRIDE]
    udiv w4, w22, w3
    udiv w5, w4, w2
    msub w4, w5, w2, w4                 ; current value index
    sub w0, w0, w4
    madd w0, w0, w3, w22
    ldr w2, [x23, #BK_COUNT]            ; a damaged stride must not leave the block
    cmp w0, w2
    b.hs 8f
    ldr w2, [x23, #BK_FIRST]
    add w0, w0, w2
    mov w1, #1
    b 9f
8:  mov w0, w19
    mov w1, #0
9:  LEAVE

; _st_with(w0 state, cstr prop, cstr value) -> state, unchanged if it has no such property or value
FN _st_with
    b pk_with

; _st_find(cstr) -> state id or -1. "minecraft:oak_log" or "minecraft:oak_log[axis=x]"; properties left out
; take the default state's values. Unknown names, properties, values and bad syntax give -1.
FN _st_find
    ENTER 512
    mov x1, x0
    mov x0, sp
    mov x2, #512
    bl _strlcpy
    cmp x0, #512
    b.hs 8f
    mov x0, sp
    mov w1, #'['
    bl _strchr
    mov x20, x0
    cbz x0, 1f
    strb wzr, [x20], #1
1:  mov x0, sp
    bl _blk_find
    tbnz w0, #31, 8f
    SEC x1, x2, SEC_BLOCKS
    ubfiz x0, x0, #6, #32
    add x1, x1, x0
    ldr w19, [x1, #BK_DEFAULT]
    cbz x20, 7f
    ldrb w9, [x20]
    cmp w9, #']'
    b.eq 6f
    ; key=value pairs, each ended by ',' or ']'
2:  mov x21, x20
    mov x0, x20
    mov w1, #'='
    bl _strchr
    cbz x0, 8f
    strb wzr, [x0], #1
    mov x22, x0
    mov x20, x0
3:  ldrb w9, [x20]
    cbz w9, 8f
    cmp w9, #','
    b.eq 4f
    cmp w9, #']'
    b.eq 4f
    add x20, x20, #1
    b 3b
4:  mov w23, w9
    strb wzr, [x20]
    mov w0, w19
    mov x1, x21
    mov x2, x22
    bl pk_with
    cbz w1, 8f
    mov w19, w0
    cmp w23, #']'
    b.eq 6f
    add x20, x20, #1
    b 2b
6:  ldrb w9, [x20, #1]                  ; nothing may follow the bracket
    cbnz w9, 8f
7:  mov w0, w19
    b 9f
8:  mov w0, #-1
9:  LEAVE

; pk_search(x0 name, w1 section, w2 log2 record size, w3 name offset) -> x0 record or NULL.
; Binary search over records sorted by name bytes.
pk_search:
    ENTER
    mov x19, x0
    mov w20, w2
    mov w21, w3
    ADR x2, pk + K_SEC
    add x2, x2, w1, uxtw #4
    ldp x22, x24, [x2]
    lsr x24, x24, x20                   ; high end
    mov x23, #0                         ; low end
    SEC x25, x0, SEC_STRINGS
1:  cmp x23, x24
    b.hs 8f
    add x26, x23, x24
    lsr x26, x26, #1
    lsl x27, x26, x20
    add x27, x22, x27
    ldr w1, [x27, x21]
    add x1, x25, x1
    mov x0, x19
    bl _strcmp
    cbz w0, 2f
    cmp w0, #0
    csel x24, x26, x24, lt
    csinc x23, x23, x26, lt
    b 1b
2:  mov x0, x27
    b 9f
8:  mov x0, #0
9:  LEAVE

; _tag_find(w0 TG_REG number, cstr name without '#') -> TG index or -1.
; Tags of registries numbered 7 are named "registry#name", "minecraft:potion#minecraft:tradeable".
FN _tag_find
    ENTER
    mov w19, w0
    mov x20, x1
    SEC x21, x22, SEC_TAGS
    lsr x23, x22, #4
    mov x22, #0
    SEC x24, x0, SEC_STRINGS
1:  cmp x22, x23
    b.hs 8f
    add x25, x22, x23
    lsr x25, x25, #1
    add x26, x21, x25, lsl #4
    ldp w0, w1, [x26]
    cmp w19, w0
    b.ne 2f
    add x1, x24, x1
    mov x0, x20
    bl _strcmp
    cbz w0, 3f
    cmp w0, #0
    csel x23, x25, x23, lt
    csinc x22, x22, x25, lt
    b 1b
2:  csel x23, x25, x23, lo
    csinc x22, x22, x25, lo
    b 1b
3:  mov w0, w25
    b 9f
8:  mov w0, #-1
9:  LEAVE

; _tag_has(w0 tag index, w1 id) -> 1 or 0. An index out of range (-1 from _tag_find) has no members. Leaf.
FN _tag_has
    SEC x2, x3, SEC_TAGS
    ubfiz x0, x0, #4, #32
    cmp x0, x3
    b.hs 8f
    add x2, x2, x0
    ldp w4, w5, [x2, #TG_FIRST]
    SEC x2, x3, SEC_TAGIDS
    add x2, x2, x4, lsl #2
    mov w4, #0                          ; ids in [w4, w5)
1:  cmp w4, w5
    b.hs 8f
    add w6, w4, w5
    lsr w6, w6, #1
    ldr w7, [x2, w6, uxtw #2]
    cmp w1, w7
    b.eq 2f
    csel w5, w6, w5, lo
    csinc w4, w4, w6, lo
    b 1b
2:  mov w0, #1
    ret
8:  mov w0, #0
    ret

; _lang_get(cstr key) -> the text in the player's language, else in English, or NULL. _lang_sel (cstr key) -> cstr or NULL
; is asked first while another language than English is chosen (language.s). While resource packs have texts of their own _lang_over (cstr key) ->
; cstr or NULL is asked first. A text stays where it is until the game ends.
.globl _lang_over
.zerofill __DATA,__common,_lang_over,8,3
.globl _lang_sel
.zerofill __DATA,__common,_lang_sel,8,3
FN _lang_get
    ADR x9, _lang_sel
    ldar x9, [x9]
    cbz x9, Lenglish
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    blr x9
    mov x9, x0
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    cbz x9, Lenglish
    mov x0, x9
    ret
Lenglish:
    ADR x9, _lang_over
    ldar x9, [x9]
    cbz x9, _lang_game
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    blr x9
    cbnz x0, 1f
    ldr x0, [sp, #16]
    bl _lang_game
1:  ldp x29, x30, [sp], #32
    ret

; _lang_game(cstr key) -> the same without resource packs
FN _lang_game
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, #SEC_LANG
    mov w2, #3
    mov w3, #LG_KEY
    bl pk_search
    cbz x0, 1f
    ldr w0, [x0, #LG_VAL]
    SEC x2, x3, SEC_STRINGS
    add x0, x2, x0
1:  ldp x29, x30, [sp], #16
    ret

; _json_file(cstr name, u64 *len or NULL) -> text or NULL: "worldgen/noise_settings/overworld"
FN _json_file
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    mov w1, #SEC_JSON
    mov w2, #4
    mov w3, #JF_NAME
    bl pk_search
    mov x2, #0
    cbz x0, 1f
    ldp w1, w2, [x0, #JF_OFF]
    SEC x3, x4, SEC_JSONDATA
    add x0, x3, x1
1:  ldr x1, [sp, #16]
    cbz x1, 2f
    str x2, [x1]
2:  ldp x29, x30, [sp], #32
    ret
