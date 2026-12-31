; Loot tables: an interpreter for the programs tools/pack/loot.py compiles (docs/PARITY-loot.md).
; Ported from reference/horizon: crates/horizon-world/src/loot.rs, loot/fill.rs and crates/horizon-items/src/
; items.rs (LootContext), random_sequences.rs. Every random draw happens in vanilla's order.
;
; Set up once with _loot_init. After that everything here is reentrant: a roll lives on the caller's stack.
; Exports
;   _loot_init() -> 0, or -1 without usable tables      _loot_bind(LT*, w1 n, data, x3 bytes, names) -> 0 or -1
;   _loot_find(cstr) -> table index or -1
;   _loot_ctx_init(LC*)                                 _loot_entity(LE*, const EN*)
;   _loot_run(const LC*, w1 table, fn emit(ctx, const SK*), ctx) -> 0, 1 roll cut short, -1 no table or no random
;   _loot_block(const LC*, fn emit, ctx) -> the same, for the block of LC_STATE; 0 if it has no table
;   _loot_fill(const LC*, w1 table, SK *slots, w3 n) -> stacks placed, or -1
;   _loot_seq_init(SQ*, i64 world seed), _loot_seq_free(SQ*), _loot_seq_get(SQ*, cstr) -> XR*
;   _loot_seq_put(SQ*, cstr, u64 lo, u64 hi), _loot_seq_each(SQ*, fn(ctx, cstr, const XR*), ctx)
;   _loot_xp_rule(w0 block) -> {u32 block, kind, i32 min, max}* or NULL
.include "macros.inc"
.include "parity.inc"

; LC: what a roll may ask about. Start from _loot_ctx_init, then set what is known.
.set LC_LEVEL, 0        ; LVL*: location checks, and its random when nothing else is given
.set LC_POS, 8          ; f64[3] origin; needs LCF_POS
.set LC_RNG, 32         ; LR* or XR*; NULL = the table's random sequence, else the level's random
.set LC_RNGKIND, 40     ; u32 0 = LR (java.util.Random), 1 = XR (Xoroshiro128++)
.set LC_STATE, 44       ; i32 block state being broken, -1 none
.set LC_TOOL, 48        ; const SK* or NULL
.set LC_LUCK, 56        ; f32
.set LC_RADIUS, 60      ; f32 explosion radius, 0 = not an explosion
.set LC_BIOME, 64       ; i32 biome id, -1 unknown
.set LC_DAMAGE, 68      ; i32 damage type id, -1 none
.set LC_FLAGS, 72       ; u32 LCF_*
.set LC_THIS, 80        ; const LE*: the entity itself, or who opened the chest
.set LC_ATTACKER, 88    ; const LE*: the one responsible
.set LC_DIRECT, 96      ; const LE*: the arrow, or the attacker again
.set LC_BECOMPS, 104    ; const CM*: components of the broken block entity (name, contents, ...)
.set LC_DYN, 112        ; const SK*: decorated pot sherds
.set LC_NDYN, 120       ; u32
.set LC_MAPFN, 128      ; fn(ctx, const LM*, SK *io: the stack without its other components) -> 1 if the structure was found
.set LC_MAPCTX, 136
.set LC_SEQS, 144       ; SQ* the world's random sequences, or NULL
.set LC_SIZE, 160
.set LCF_POS, 1
.set LCF_PLAYER, 2      ; killed by a player
.set LCF_EMPTY, 4       ; emit also gets the stacks that came to nothing, count 0 or below
; LE: one entity as the predicates see it
.set LE_TYPE, 0         ; u32 entity type id
.set LE_FLAGS, 4        ; u32 LEF_*
.set LE_CUBE, 8         ; i32 slime and magma cube size (1, 2, 4)
.set LE_COLOR, 12       ; u32 sheep colour, vanilla's dye order
.set LE_VARIANT, 16     ; u32 chicken and frog: 0 temperate, 1 warm, 2 cold. Mooshroom: 0 red, 1 brown
.set LE_MAIN, 24        ; const SK* main hand or NULL
.set LE_VEHICLE, 32     ; const LE* or NULL
.set LE_SIZE, 48
.set LEF_LIVING, 1
.set LEF_FIRE, 2
.set LEF_BABY, 4
.set LEF_CAPTAIN, 8
.set LEF_SHEARED, 16
.set LEF_OPENWATER, 32
; LM: an exploration map to look for
.set LM_DEST, 0         ; cstr structure or #tag
.set LM_DECOR, 8        ; cstr map decoration
.set LM_ZOOM, 16        ; u32
.set LM_RADIUS, 20      ; u32 chunks
.set LM_SKIP, 24        ; u32 skip existing chunks
; SQ: random sequences of a world
.set SQ_SEED, 0         ; i64
.set SQ_SALT, 8         ; i32
.set SQ_FLAGS, 12       ; u32 1 include world seed, 2 include sequence id
.set SQ_HEAD, 16
.set SQ_SIZE, 32
.set QN_NEXT, 0
.set QN_HASH, 8
.set QN_XR, 16
.set QN_NAME, 48

; SEC_LOOTDATA header, word offsets * 4
.set LH_MAGIC, 0
.set LH_VERSION, 4
.set LH_WORDS, 8
.set LH_STRS, 12
.set LH_STRLEN, 16
.set LH_ENCH, 20
.set LH_NENCH, 24
.set LH_SMELT, 28
.set LH_NSMELT, 32
.set LH_XP, 36
.set LH_NXP, 40
.set LH_MAXCAND, 44
.set LH_BOOK, 48
.set LH_EBOOK, 52
.set LH_STEW, 56
.set LH_HORN, 60
.set LH_TUNE, 64        ; string: the instrument a goat horn has by itself
.set LH_SIZE, 96
.set LOOT_MAGIC, 0x544f4f4c
; Enchantment record, 12 words
.set EH_NAME, 0
.set EH_WEIGHT, 4
.set EH_MAX, 8
.set EH_MINBASE, 12
.set EH_MINPER, 16
.set EH_MAXBASE, 20
.set EH_MAXPER, 24
.set EH_ITEMS, 28
.set EH_PRIMARY, 32
.set EH_EXCL, 36
.set EH_HAND, 40
.set EH_SIZE, 48

; nbt.s and rng.s layouts
.set TAG_INT, 3
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set NV_SIZE, 48
.set NI_SIZE, 32
.set XR_LO, 0
.set XR_HI, 8
.set XR_SIZE, 32

; RX: one running roll. x19 = RX* and x20 = the program's first word in every internal function.
.set RX_LC, 0
.set RX_STR, 8          ; the program's own strings
.set RX_EMIT, 16
.set RX_ECTX, 24
.set RX_RNG, 32
.set RX_KIND, 40
.set RX_THROWN, 44      ; the roll was cut short, as by an exception in vanilla
.set RX_CAND, 48        ; {u32 entry, u32 item, i32 weight, 0}[LH_MAXCAND]
.set RX_NCAND, 56
.set RX_STATE, 60       ; the block state conditions look at
.set RX_VISIT, 64       ; tables being rolled: {next, table word}
.set RX_SIZE, 80

; WS: a stack on its way through the item modifiers
.set WS_ITEM, 0
.set WS_COUNT, 4
.set WS_DMG, 8
.set WS_NENCH, 12
.set WS_NCOMP, 16
.set WS_BUFLEN, 20
.set WS_MAPPED, 24
.set WS_HOLD, 32        ; CM* some payloads point into, released at the end
.set WS_ENCH, 48        ; {u32 id, i32 level}[64]
.set WS_COMPS, 560      ; WC[20]
.set WS_BUF, 1200       ; payloads made here
.set WS_SIZE, 2224
.set WS_MAXENCH, 64
.set WS_MAXCOMP, 20
.set WS_BUFCAP, 1024
.set WC_KEY, 0
.set WC_DATA, 8
.set WC_TYPE, 16
.set WC_LEN, 20
.set WC_KEYLEN, 24
.set WC_SIZE, 32

.zerofill __DATA,__bss,Lg_lt,8,3
.globl _loot_map_fn
.zerofill __DATA,__common,_loot_map_fn,8,3      ; LC_MAPFN of every new LC; mapfind.s sets it
.zerofill __DATA,__bss,Lg_data,8,3
.zerofill __DATA,__bss,Lg_names,8,3
.zerofill __DATA,__bss,Lg_nlt,8,3

; r = address of the node whose word index is in wreg i
.macro REF r, i
    add \r, x20, \i, uxtw #2
.endm
; w = how many items the working stack at ws holds, 0 for an empty one. Clobbers x17.
.macro GETCOUNT w, ws
    ldp w17, \w, [\ws, #WS_ITEM]
    cmp w17, #0
    csel \w, \w, wzr, ne
    cmp \w, #0
    csel \w, \w, wzr, gt
.endm
; jumps through a table of offsets by the opcode in x\op. Clobbers x16, x17.
.macro DISPATCH op, table
    adr x16, \table
    ldrsw x17, [x16, x\op, lsl #2]
    add x16, x16, x17
    br x16
.endm

; ---------------------------------------------------------------- setup

; _loot_init() -> 0 or -1. The pack must be open.
FN _loot_init
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov w0, #SEC_LOOT
    add x1, sp, #32
    bl _pack_sec
    mov x19, x0
    mov w0, #SEC_LOOTDATA
    add x1, sp, #40
    bl _pack_sec
    mov x20, x0
    mov w0, #SEC_STRINGS
    mov x1, #0
    bl _pack_sec
    mov x4, x0
    mov x0, x19
    ldp x1, x3, [sp, #32]
    lsr x1, x1, #4                  ; LT_SIZE
    mov x2, x20
    bl _loot_bind
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #64
    ret

; What every node looks like, one string per opcode; the checker walks them. Each letter is one word:
;   .  any value          i f  int, float number       g  float number or 0     c  condition or 0
;   p q  predicate, or 0  m    function list or 0      e P T  entry, pool, table
;   l L  list, or 0       H O  list of enchantments, of at most WS_MAXENCH     h  enchantment
;   s  string             b    blob: its length follows    v  number of values: a list of as many strings follows
;   t  table index        3    below 3                 !  not allowed here
;   # +  a count (+ not 0): the rest of the string once for each
.section __TEXT,__const
Lv_int:   .asciz "..", "..", "..", "!", "!"
          .byte 1
Lv_float: .asciz "!", "!", "!", "..", ".."
          .byte 1
Lv_cond:  .asciz "#c", "#c", "c", "", "f", "h+.", "..#...", "l", "H..", "3p", "...c", "l", "", "h...", "qq#l."
          .byte 1
Lv_pred:  .asciz "#p", "l", "..", "H..", "p", "..", ".", "."
          .byte 1
Lv_func:  .asciz "ci.", "c", "ch", "ch.", "ch..", "c..", "c#s", "c..+s.v", "c#s.i", "cs.b", "cO.", "cOi", "c.#hi", "cf."
          .asciz "css...", "cmm", "c", "c#s", "ci", "chf.", "c"
          .byte 1
Lv_entry: .asciz "cm..", "cm...", "cm..l.", "cm..t", "cm..T", "cm...", "cm..#e", "cm..#e", "cm..#e"
          .byte 1
Lv_pool:  .asciz "cmig#e"
Lv_table: .asciz "ms#P"
.p2align 2
Lv_kinds: .long Lv_int-Lv_kinds, Lv_float-Lv_kinds, Lv_cond-Lv_kinds, Lv_pred-Lv_kinds
          .long Lv_func-Lv_kinds, Lv_entry-Lv_kinds, Lv_pool-Lv_kinds, Lv_table-Lv_kinds
.text
.set VK_INT, 0
.set VK_FLOAT, 1
.set VK_COND, 2
.set VK_PRED, 3
.set VK_FUNC, 4
.set VK_ENTRY, 5
.set VK_POOL, 6                     ; from here on a node has no opcode
.set VK_TABLE, 7
; VX: the check in progress. x19 = VX*, x20 = the program's first word.
.set VX_WORDS, 0
.set VX_DEPTH, 4
.set VX_STRS, 8
.set VX_STRLEN, 16
.set VX_NENCH, 20
.set VX_NTAB, 24
.set VX_MEMO, 32                    ; u8 for every word: bit k = a sound node of kind k starts here
.set VX_SIZE, 48
.set MAX_DEPTH, 64
.set MAX_CAND, 1024

; vstr(w0 string offset) -> 1 if it ends inside the strings
Lvstr:
    ldr w2, [x19, #VX_STRLEN]
    subs w2, w2, w0
    b.ls 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x9, [x19, #VX_STRS]
    add x0, x9, w0, uxtw
    mov w1, #0
    bl _memchr
    cmp x0, #0
    cset w0, ne
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #0
    ret

; vlist(w0 list, w1 longest, w2 1 if it holds enchantments, w3 the node it belongs to) -> 1 if sound. Leaf.
Lvlist:
    cmp w0, #LH_SIZE/4
    b.lo 8f
    cmp w0, w3                      ; everything a node uses is written before it: no loops
    b.hs 8f
    REF x9, w0
    ldr w10, [x9], #4
    ldr w11, [x19, #VX_WORDS]
    sub w11, w11, w0                ; at least 1
    cmp w10, w11
    b.hs 8f
    cmp w10, w1
    b.hi 8f
    cbz w2, 7f
    ldr w11, [x19, #VX_NENCH]
1:  cbz w10, 7f
    ldr w12, [x9], #4
    sub w10, w10, #1
    cmp w12, w11
    b.lo 1b
8:  mov w0, #0
    ret
7:  mov w0, #1
    ret

; vnode(w0 node, w1 VK_*, w2 the node it belongs to) -> 1 if it and everything below it is sound
Lvnode:
    cmp w0, #LH_SIZE/4
    b.lo 1f
    cmp w0, w2
    b.hs 1f
    ldr x9, [x19, #VX_MEMO]
    ldrb w9, [x9, w0, uxtw]
    lsr w9, w9, w1
    tbz w9, #0, 2f
    mov w0, #1
    ret
1:  mov w0, #0
    ret
2:  stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x21, x22, [sp, #16]
    stp x23, x24, [sp, #32]
    stp x25, x26, [sp, #48]
    str x27, [sp, #64]
    ldr w9, [x19, #VX_DEPTH]
    add w9, w9, #1
    str w9, [x19, #VX_DEPTH]
    cmp w9, #MAX_DEPTH
    b.hi Lv_bad
    mov w23, w0
    mov w24, w1
    mov w21, w0                     ; the next word
    mov w25, #0                     ; repeats left
    ADR x9, Lv_kinds
    ldrsw x22, [x9, x24, lsl #2]
    add x22, x9, x22
    cmp w24, #VK_POOL
    b.hs Lv_next
    ldr w10, [x20, w21, uxtw #2]
    add w21, w21, #1
3:  ldrb w11, [x22]                 ; to the string of this opcode
    cmp w11, #1
    b.eq Lv_bad
    cbz w10, Lv_next
4:  ldrb w11, [x22], #1
    cbnz w11, 4b
    sub w10, w10, #1
    b 3b

Lv_next:
    ldrb w27, [x22], #1
    cbnz w27, 1f
    cmp w25, #1                     ; the end, or the next round
    b.ls Lv_good
    sub w25, w25, #1
    mov x22, x26
    b Lv_next
1:  ldr w9, [x19, #VX_WORDS]
    cmp w21, w9
    b.hs Lv_bad
    ldr w0, [x20, w21, uxtw #2]
    add w21, w21, #1
    mov w2, w23
    mov w3, w23
    cmp w27, #'.'
    b.eq Lv_next
    cmp w27, #'#'
    b.eq 2f
    cmp w27, #'+'
    b.ne 3f
    cbz w0, Lv_bad
2:  cbz w0, Lv_good                 ; none, and nothing comes after them
    mov w25, w0
    mov x26, x22
    b Lv_next
3:  ; what may be left out
.irpc k, cqmgL
    cmp w27, #'\k'
    ccmp w0, #0, #0, eq
    b.eq Lv_next
.endr
    mov w1, #VK_COND
    cmp w27, #'c'
    b.eq 5f
    mov w1, #VK_INT
    cmp w27, #'i'
    b.eq 5f
    mov w1, #VK_FLOAT
    cmp w27, #'f'
    b.eq 5f
    cmp w27, #'g'
    b.eq 5f
    mov w1, #VK_PRED
    cmp w27, #'p'
    b.eq 5f
    cmp w27, #'q'
    b.eq 5f
    mov w1, #VK_ENTRY
    cmp w27, #'e'
    b.eq 5f
    mov w1, #VK_POOL
    cmp w27, #'P'
    b.eq 5f
    mov w1, #VK_TABLE
    cmp w27, #'T'
    b.eq 5f
    mov w1, #-1
    mov w2, #0
    cmp w27, #'l'
    b.eq 6f
    cmp w27, #'L'
    b.eq 6f
    mov w2, #1
    cmp w27, #'H'
    b.eq 6f
    mov w1, #WS_MAXENCH
    cmp w27, #'O'
    b.eq 6f
    cmp w27, #'m'
    b.eq Lv_funcs
    cmp w27, #'s'
    b.eq Lv_string
    cmp w27, #'b'
    b.eq Lv_blob
    cmp w27, #'v'
    b.eq Lv_values
    mov w9, #3
    cmp w27, #'3'
    b.eq 4f
    ldr w9, [x19, #VX_NENCH]
    cmp w27, #'h'
    b.eq 4f
    ldr w9, [x19, #VX_NTAB]
    cmp w27, #'t'
    b.ne Lv_bad
4:  cmp w0, w9
    b.lo Lv_next
    b Lv_bad
5:  bl Lvnode
    cbnz w0, Lv_next
    b Lv_bad
6:  bl Lvlist
    cbnz w0, Lv_next
    b Lv_bad
Lv_string:
    bl Lvstr
    cbnz w0, Lv_next
    b Lv_bad

Lv_blob:                            ; {offset, bytes}
    ldr w9, [x19, #VX_WORDS]
    cmp w21, w9
    b.hs Lv_bad
    ldr w9, [x20, w21, uxtw #2]
    add w21, w21, #1
    ldr w10, [x19, #VX_STRLEN]
    add x9, x9, w0, uxtw
    cmp x9, x10
    b.ls Lv_next
    b Lv_bad

Lv_funcs:                           ; {n, functions}. x21 counts here, the place in the node waits on the stack.
    mov w1, #-1
    mov w2, #0
    mov w27, w0
    bl Lvlist
    cbz w0, Lv_bad
    ldr w9, [x20, w27, uxtw #2]
    add w27, w27, #1
    str x21, [sp, #72]
    mov w21, w9
1:  cbz w21, 2f
    ldr w0, [x20, w27, uxtw #2]
    add w27, w27, #1
    sub w21, w21, #1
    mov w1, #VK_FUNC
    mov w2, w23
    bl Lvnode
    cbnz w0, 1b
    b Lv_bad
2:  ldr x21, [sp, #72]
    b Lv_next

Lv_values:                          ; {n, node of n strings}
    cbz w0, Lv_bad
    ldr w9, [x19, #VX_WORDS]
    cmp w21, w9
    b.hs Lv_bad
    ldr w27, [x20, w21, uxtw #2]
    add w21, w21, #1
    cmp w27, #LH_SIZE/4
    b.lo Lv_bad
    add x10, x27, w0, uxtw
    cmp x10, x23                    ; ends before this node
    b.hi Lv_bad
    str x21, [sp, #72]
    mov w21, w0
1:  cbz w21, 2b
    ldr w0, [x20, w27, uxtw #2]
    add w27, w27, #1
    sub w21, w21, #1
    bl Lvstr
    cbnz w0, 1b
Lv_bad:
    mov w0, #0
    b 9f
Lv_good:
    ldr x9, [x19, #VX_MEMO]
    ldrb w10, [x9, x23]
    mov w11, #1
    lsl w11, w11, w24
    orr w10, w10, w11
    strb w10, [x9, x23]
    mov w0, #1
9:  ldr w9, [x19, #VX_DEPTH]
    sub w9, w9, #1
    str w9, [x19, #VX_DEPTH]
    ldp x21, x22, [sp, #16]
    ldp x23, x24, [sp, #32]
    ldp x25, x26, [sp, #48]
    ldr x27, [sp, #64]
    ldp x29, x30, [sp], #80
    ret

; varray(w0 first word, w1 n, w2 words each) -> 1 if it lies inside the words. Leaf.
Lvarray:
    ldr w9, [x19, #VX_WORDS]
    umull x10, w1, w2
    cmp w0, #LH_SIZE/4
    b.lo 1f
    cmp w0, w9
    b.hi 1f
    sub w9, w9, w0
    cmp x10, x9
    cset w0, ls
    ret
1:  mov w0, #0
    ret

; _loot_bind(const LT*, w1 count, const void *data, x3 bytes, const char *names) -> 0 or -1.
; Follows every reference, string and count in the programs once, so that rolling can trust them. After -1 the
; tables bound before stay.
FN _loot_bind
    ENTER VX_SIZE
    str xzr, [sp, #VX_MEMO]
    cbz x0, 8f
    cbz x2, 8f
    cbz x4, 8f
    mov x21, x0
    mov w22, w1
    mov x20, x2
    mov x23, x4
    mov x19, sp
    cmp x3, #LH_SIZE
    b.lo 8f
    ldp w9, w10, [x20, #LH_MAGIC]
    MOV32 w11, LOOT_MAGIC
    cmp w9, w11
    ccmp w10, #1, #0, eq
    b.ne 8f
    ldp w9, w10, [x20, #LH_WORDS]   ; words, and the strings right behind them
    cmp x10, x9, lsl #2
    b.ne 8f
    cmp w9, #LH_SIZE/4
    b.lo 8f
    ldr w11, [x20, #LH_STRLEN]
    add x12, x10, x11
    cmp x12, x3
    b.hi 8f
    add x10, x20, x10
    stp w9, wzr, [x19, #VX_WORDS]
    str x10, [x19, #VX_STRS]
    ldr w12, [x20, #LH_NENCH]
    stp w11, w12, [x19, #VX_STRLEN]
    str w22, [x19, #VX_NTAB]
    ldr w10, [x20, #LH_MAXCAND]
    cmp w10, #MAX_CAND
    b.hi 8f
    mov w0, w9
    bl _rt_alloc
    str x0, [x19, #VX_MEMO]

    ; The arrays in front
    ldp w0, w1, [x20, #LH_SMELT]
    mov w2, #3
    bl Lvarray
    cbz w0, 8f
    ldp w0, w1, [x20, #LH_XP]
    mov w2, #4
    bl Lvarray
    cbz w0, 8f
    ldp w0, w1, [x20, #LH_ENCH]
    mov w24, w0
    mov w25, w1
    mov w2, #EH_SIZE/4
    bl Lvarray
    cbz w0, 8f
1:  cbz w25, 3f
    REF x26, w24
    ldr w0, [x26, #EH_NAME]
    bl Lvstr
    cbz w0, 8f
    mov w27, #EH_ITEMS
2:  ldr w0, [x26, x27]
    cbnz w0, 4f
    cmp w27, #EH_PRIMARY            ; only this one may be missing
    b.eq 5f
4:  mov w1, #-1
    mov w2, #0
    ldr w3, [x19, #VX_WORDS]
    bl Lvlist
    cbz w0, 8f
5:  add w27, w27, #4
    cmp w27, #EH_EXCL
    b.ls 2b
    add w24, w24, #EH_SIZE/4
    sub w25, w25, #1
    b 1b

3:  mov w24, #0
6:  cmp w24, w22
    b.hs 7f
    add x9, x21, x24, lsl #4
    ldr w0, [x9, #LT_OFF]
    tst w0, #3
    b.ne 8f
    lsr w0, w0, #2
    mov w1, #VK_TABLE
    ldr w2, [x19, #VX_WORDS]
    bl Lvnode
    cbz w0, 8f
    add w24, w24, #1
    b 6b

7:  ADR x9, Lg_lt
    str x21, [x9]
    ADR x9, Lg_data
    str x20, [x9]
    ADR x9, Lg_names
    str x23, [x9]
    ADR x9, Lg_nlt
    str w22, [x9]
    mov w21, #0
    b 9f
8:  mov w21, #-1
9:  ldr x0, [sp, #VX_MEMO]
    bl _rt_free
    mov w0, w21
    LEAVE

; _loot_find(cstr) -> table index or -1. Names are sorted by their bytes.
FN _loot_find
    ENTER
    mov x19, x0
    ADR x9, Lg_lt
    ldr x20, [x9]
    ADR x9, Lg_names
    ldr x21, [x9]
    ADR x9, Lg_nlt
    ldr w23, [x9]
    mov w22, #0                     ; [w22, w23)
1:  cmp w22, w23
    b.hs 3f
    add w24, w22, w23
    lsr w24, w24, #1
    add x9, x20, w24, uxtw #4
    ldr w9, [x9, #LT_NAME]
    mov x0, x19
    add x1, x21, w9, uxtw
    bl _strcmp
    cbz w0, 2f
    cmp w0, #0
    csel w23, w24, w23, lt
    csinc w22, w22, w24, lt
    b 1b
2:  mov w0, w24
    b 9f
3:  mov w0, #-1
9:  LEAVE

; _loot_ctx_init(LC*): nothing known
FN _loot_ctx_init
    movi v0.2d, #0
    stp q0, q0, [x0]
    stp q0, q0, [x0, #32]
    stp q0, q0, [x0, #64]
    stp q0, q0, [x0, #96]
    stp q0, q0, [x0, #128]
    mov w9, #-1
    str w9, [x0, #LC_STATE]
    stp w9, w9, [x0, #LC_BIOME]
    ADR x9, _loot_map_fn
    ldr x9, [x9]
    stp x9, x0, [x0, #LC_MAPFN]     ; it gets the LC itself
    ret

; _loot_entity(LE*, const EN*): the facts every EN carries. Size, colour, variant, captain, sheared, open
; water and the vehicle belong to the entity's own module: they start as 0.
FN _loot_entity
    movi v0.2d, #0
    stp q0, q0, [x0]
    str q0, [x0, #32]
    ldp w9, w10, [x1, #EN_TYPE]
    mov w11, #0
    ldr s0, [x1, #EN_MAXHP]
    fcmp s0, #0.0
    cset w11, gt                    ; only living entities have health
    ldr w12, [x1, #EN_FIRE]
    cmp w12, #0
    mov w13, #LEF_FIRE
    csel w12, w13, wzr, gt
    orr w11, w11, w12
    tst w10, #EF2_BABY
    mov w13, #LEF_BABY
    csel w12, w13, wzr, ne
    orr w11, w11, w12
    stp w9, w11, [x0, #LE_TYPE]
    add x9, x1, #EN_EQUIP
    str x9, [x0, #LE_MAIN]
    ret

; ---------------------------------------------------------------- random sequences

; _loot_seq_init(SQ*, i64 world seed)
FN _loot_seq_init
    str x1, [x0, #SQ_SEED]
    mov x9, #3
    lsl x9, x9, #32
    stp x9, xzr, [x0, #SQ_SALT]
    str xzr, [x0, #SQ_HEAD+8]
    ret

; _loot_seq_free(SQ*)
FN _loot_seq_free
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    ldr x19, [x0, #SQ_HEAD]
    str xzr, [x0, #SQ_HEAD]
1:  cbz x19, 2f
    mov x0, x19
    ldr x19, [x19, #QN_NEXT]
    bl _rt_free
    b 1b
2:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; seqnode(SQ*, cstr) -> x0 node, w1 = 1 if it was just added (its generator is zero then)
Lseqnode:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, x1
    bl _strlen
    mov x21, x0
    mov x0, x20
    mov x1, x21
    bl _rt_hash64
    mov x22, x0
    ldr x23, [x19, #SQ_HEAD]
1:  cbz x23, 2f
    ldr x9, [x23, #QN_HASH]
    cmp x9, x22
    b.ne 3f
    add x0, x23, #QN_NAME
    mov x1, x20
    bl _strcmp
    cbz w0, 4f
3:  ldr x23, [x23, #QN_NEXT]
    b 1b
2:  add x0, x21, #QN_NAME+1
    bl _rt_alloc
    mov x23, x0
    str x22, [x23, #QN_HASH]
    add x0, x23, #QN_NAME
    mov x1, x20
    mov x2, x21
    bl _memcpy
    ldr x9, [x19, #SQ_HEAD]
    str x9, [x23, #QN_NEXT]
    str x23, [x19, #SQ_HEAD]
    mov w1, #1
    b 5f
4:  mov w1, #0
5:  mov x0, x23
    LEAVE

; _loot_seq_get(SQ*, cstr full id) -> XR*, valid until _loot_seq_free. Makes the sequence at its first use.
; crates/horizon-items/src/random_sequences.rs create
FN _loot_seq_get
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #48]
    mov x19, x0
    mov x20, x1
    bl Lseqnode
    add x21, x0, #QN_XR
    cbz w1, 9f
    ldr w10, [x19, #SQ_FLAGS]
    ldr x9, [x19, #SQ_SEED]
    tst w10, #1
    csel x9, x9, xzr, ne
    ldrsw x11, [x19, #SQ_SALT]
    eor x9, x9, x11
    MOV64 x11, 0x6a09e667f3bcc909
    eor x9, x9, x11
    MOV64 x11, 0x9e3779b97f4a7c15
    add x11, x9, x11
    stp x9, x11, [sp, #32]
    stp x9, x11, [x21]
    tbz w10, #1, 1f
    mov x0, x21
    add x1, sp, #32
    mov x2, x20
    bl _xr_hash                     ; the two halves of the name's MD5, xored in
1:  ldp x1, x2, [x21]
    MOV64 x10, 0xbf58476d1ce4e5b9
    MOV64 x11, 0x94d049bb133111eb
.irp r, x1, x2
    eor \r, \r, \r, lsr #30
    mul \r, \r, x10
    eor \r, \r, \r, lsr #27
    mul \r, \r, x11
    eor \r, \r, \r, lsr #31
.endr
    mov x0, x21
    bl _xr_from_state
9:  mov x0, x21
    ldp x19, x20, [sp, #16]
    ldr x21, [sp, #48]
    ldp x29, x30, [sp], #64
    ret

; _loot_seq_put(SQ*, cstr, u64 lo, u64 hi): a sequence read from a save
FN _loot_seq_put
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x2, x3, [sp, #16]
    bl Lseqnode
    add x0, x0, #QN_XR
    ldp x1, x2, [sp, #16]
    bl _xr_from_state
    ldp x29, x30, [sp], #32
    ret

; _loot_seq_each(SQ*, fn(ctx, cstr id, const XR*), ctx): for saving, XR_LO and XR_HI are the state
FN _loot_seq_each
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    ldr x19, [x0, #SQ_HEAD]
    mov x20, x1
    mov x21, x2
1:  cbz x19, 2f
    mov x0, x21
    add x1, x19, #QN_NAME
    add x2, x19, #QN_XR
    blr x20
    ldr x19, [x19, #QN_NEXT]
    b 1b
2:  ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; ---------------------------------------------------------------- draws and numbers

; bound(w1) -> w0, float() -> s0, bool() -> w0: from the roll's generator
Lbound:
    ldr x0, [x19, #RX_RNG]
    ldr w9, [x19, #RX_KIND]
    cbnz w9, 1f
    b _lr_bound
1:  b _xr_bound
Lfloat:
    ldr x0, [x19, #RX_RNG]
    ldr w9, [x19, #RX_KIND]
    cbnz w9, 1f
    b _lr_float
1:  b _xr_float
Lbool:
    ldr x0, [x19, #RX_RNG]
    ldr w9, [x19, #RX_KIND]
    cbnz w9, 1f
    b _lr_bool
1:  b _xr_bool

; between(w0 min, w1 max) -> w0. Mth.nextInt: no draw unless min < max.
Lbetween:
    cmp w0, w1
    b.lt 1f
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    sub w1, w1, w0
    add w1, w1, #1
    bl Lbound
    ldr w9, [sp, #16]
    add w0, w0, w9
    ldp x29, x30, [sp], #32
    ret

; int(w0 number) -> w0
Lint:
    REF x9, w0
    ldp w10, w0, [x9]
    ldr w1, [x9, #8]
    cmp w10, #1
    b.eq Lbetween
    b.hi 1f
    ret
1:  stp x29, x30, [sp, #-48]!       ; binomial: n draws below p
    mov x29, sp
    stp x21, x22, [sp, #16]
    str w1, [sp, #32]
    mov w21, w0
    mov w22, #0
2:  subs w21, w21, #1
    b.lt 3f
    bl Lfloat
    ldr s1, [sp, #32]
    fcmp s0, s1
    cinc w22, w22, mi
    b 2b
3:  mov w0, w22
    ldp x21, x22, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; flt(w0 number) -> s0
Lflt:
    REF x9, w0
    ldr w10, [x9]
    ldp s0, s1, [x9, #4]
    cmp w10, #4
    b.eq 1f
    ret
1:  fcmp s0, s1                     ; Mth.nextFloat: no draw unless min < max
    b.mi 2f
    ret
2:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp s0, s1, [sp, #16]
    bl Lfloat
    ldp s1, s2, [sp, #16]
    fsub s2, s2, s1
    fmul s0, s0, s2
    fadd s0, s0, s1
    ldp x29, x30, [sp], #32
    ret

; inlist(w0 id, w1 list) -> 1 or 0. Leaf, clobbers x9-x11.
Linlist:
    REF x9, w1
    ldr w10, [x9], #4
1:  cbz w10, 2f
    ldr w11, [x9], #4
    sub w10, w10, #1
    cmp w11, w0
    b.ne 1b
    mov w0, #1
    ret
2:  mov w0, #0
    ret

; ench(w0 id) -> x0 its record. Leaf.
Lench:
    ldr w9, [x20, #LH_ENCH]
    mov w10, #EH_SIZE
    umull x10, w0, w10
    add x9, x20, x9, lsl #2
    add x0, x9, x10
    ret

; sklevel(x0 const SK* or NULL, w1 enchantment) -> w0 level 0..1024
Lsklevel:
    cbz x0, 1f
    ldp w9, w10, [x0, #SK_ITEM]
    cbz w9, 1f
    cmp w10, #0
    b.le 1f
    ldr x9, [x0, #SK_COMP]
    cbz x9, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov w0, w1
    bl Lench
    ldr w9, [x0, #EH_NAME]
    ldr x1, [x19, #RX_STR]
    add x1, x1, x9
    ldr x0, [sp, #16]
    bl _item_ench_level
    cmp w0, #0
    csel w0, w0, wzr, gt
    mov w9, #1024
    cmp w0, w9
    csel w0, w0, w9, lo
    ldp x29, x30, [sp], #32
    ret
1:  mov w0, #0
    ret

; toollevel(w0 enchantment) -> w0
Ltoollevel:
    mov w1, w0
    ldr x9, [x19, #RX_LC]
    ldr x0, [x9, #LC_TOOL]
    b Lsklevel

; attackerlevel(w0 enchantment) -> w0: on a living attacker's main hand, if the enchantment works there
Lattackerlevel:
    ldr x11, [x19, #RX_LC]
    ldr x11, [x11, #LC_ATTACKER]
    cbz x11, 1f
    ldr w9, [x11, #LE_FLAGS]
    tbz w9, #0, 1f
    mov w1, w0
    mov x12, x30
    bl Lench
    mov x30, x12
    ldr w9, [x0, #EH_HAND]
    cbz w9, 1f
    ldr x0, [x11, #LE_MAIN]
    b Lsklevel
1:  mov w0, #0
    ret

; anyench(x0 const SK*, x1 {list, lo, hi}*) -> 1 if one of the enchantments has a level in lo..hi
Lanyench:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x21, x22, [sp, #16]
    stp x23, x24, [sp, #32]
    str x25, [sp, #48]
    mov x21, x0
    ldp w9, w24, [x1]
    ldr w25, [x1, #8]
    REF x22, w9
    ldr w23, [x22], #4
1:  cbz w23, 2f
    mov x0, x21
    ldr w1, [x22], #4
    bl Lsklevel
    sub w23, w23, #1
    cmp w0, w24
    b.lt 1b
    cmp w0, w25
    b.gt 1b
    mov w0, #1
    b 3f
2:  mov w0, #0
3:  ldp x21, x22, [sp, #16]
    ldp x23, x24, [sp, #32]
    ldr x25, [sp, #48]
    ldp x29, x30, [sp], #64
    ret

; ---------------------------------------------------------------- conditions

; pred(x0 const LE*, w1 predicate) -> 1 or 0. An entity that is not there matches nothing.
Lpred:
    cbnz x0, 1f
    ret
1:  stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x21, x22, [sp, #16]
    str x23, [sp, #32]
    mov x21, x0
    REF x22, w1
    ldr w9, [x22], #4
    DISPATCH 9, Lpred_ops
    .p2align 2
Lpred_ops:
    .long Lp_all-Lpred_ops, Lp_type-Lpred_ops, Lp_flags-Lpred_ops, Lp_main-Lpred_ops
    .long Lp_vehicle-Lpred_ops, Lp_size-Lpred_ops, Lp_color-Lpred_ops, Lp_variant-Lpred_ops
Lp_all:
    ldr w23, [x22], #4
2:  cbz w23, Lp_yes
    mov x0, x21
    ldr w1, [x22], #4
    sub w23, w23, #1
    bl Lpred
    cbnz w0, 2b
    b Lp_out
Lp_type:
    ldr w0, [x21, #LE_TYPE]
    ldr w1, [x22]
    bl Linlist
    b Lp_out
Lp_flags:
    ldp w9, w10, [x22]
    ldr w11, [x21, #LE_FLAGS]
    and w11, w11, w9
    cmp w11, w10
    cset w0, eq
    b Lp_out
Lp_main:
    ldr x0, [x21, #LE_MAIN]
    mov x1, x22
    bl Lanyench
    b Lp_out
Lp_vehicle:
    ldr x0, [x21, #LE_VEHICLE]
    ldr w1, [x22]
    bl Lpred
    b Lp_out
Lp_size:
    ldp w9, w10, [x22]
    ldr w11, [x21, #LE_CUBE]
    cmp w11, w9
    ccmp w11, w10, #0, ge           ; below the minimum: flags 0 read as greater
    cset w0, le
    b Lp_out
Lp_color:
    ldr w9, [x21, #LE_COLOR]
    b 3f
Lp_variant:
    ldr w9, [x21, #LE_VARIANT]
3:  ldr w10, [x22]
    cmp w9, w10
    cset w0, eq
    b Lp_out
Lp_yes:
    mov w0, #1
Lp_out:
    ldp x21, x22, [sp, #16]
    ldr x23, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; cond(w0 condition or 0) -> 1 or 0
Lcond:
    cbnz w0, 1f
    mov w0, #1
    ret
1:  stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x21, x22, [sp, #16]
    stp x23, x24, [sp, #32]
    REF x21, w0
    ldr x24, [x19, #RX_LC]
    ldr w9, [x21], #4
    DISPATCH 9, Lcond_ops
    .p2align 2
Lcond_ops:
    .long Lc_all-Lcond_ops, Lc_any-Lcond_ops, Lc_not-Lcond_ops, Lc_survives-Lcond_ops, Lc_chance-Lcond_ops
    .long Lc_bonus-Lcond_ops, Lc_block-Lcond_ops, Lc_toolitem-Lcond_ops, Lc_toolench-Lcond_ops
    .long Lc_entity-Lcond_ops, Lc_locblock-Lcond_ops, Lc_biome-Lcond_ops, Lc_player-Lcond_ops
    .long Lc_chance_ench-Lcond_ops, Lc_damage-Lcond_ops
Lc_all:                             ; stops at the first that fails
    ldr w22, [x21], #4
2:  cbz w22, Lc_yes
    ldr w0, [x21], #4
    sub w22, w22, #1
    bl Lcond
    cbnz w0, 2b
    b Lc_out
Lc_any:                             ; stops at the first that holds
    ldr w22, [x21], #4
3:  cbz w22, Lc_no
    ldr w0, [x21], #4
    sub w22, w22, #1
    bl Lcond
    cbz w0, 3b
    b Lc_out
Lc_not:
    ldr w0, [x21]
    bl Lcond
    eor w0, w0, #1
    b Lc_out
Lc_survives:                        ; at most 1/radius, no draw without an explosion
    ldr s1, [x24, #LC_RADIUS]
    fcmp s1, #0.0
    b.le Lc_yes
    bl Lfloat
    ldr s1, [x24, #LC_RADIUS]
    fmov s2, #1.0
    fdiv s1, s2, s1
    fcmp s0, s1
    cset w0, ls
    b Lc_out
Lc_chance:                          ; the chance itself may draw, and does so first
    ldr w0, [x21]
    bl Lflt
    str s0, [sp, #48]
    bl Lfloat
    ldr s1, [sp, #48]
    b Lc_below
Lc_bonus:                           ; {enchantment, n, chances by level}
    ldp w0, w22, [x21], #8
    bl Ltoollevel
    sub w22, w22, #1
    cmp w0, w22
    csel w22, w0, w22, lt
    bl Lfloat
    ldr s1, [x21, w22, uxtw #2]
    b Lc_below
Lc_chance_ench:                     ; {enchantment, chance without, base, per level above the first}
    ldr w0, [x21]
    bl Lattackerlevel
    ldp s1, s2, [x21, #4]
    cbz w0, 4f
    sub w0, w0, #1
    scvtf s0, w0
    ldr s1, [x21, #12]
    fmul s0, s1, s0
    fadd s1, s2, s0
4:  str s1, [sp, #48]
    bl Lfloat
    ldr s1, [sp, #48]
Lc_below:
    fcmp s0, s1
    cset w0, mi
    b Lc_out
Lc_block:                           ; {first state, states, n, {stride, values, index}[n]}
    ldp w9, w10, [x21]
    ldr w11, [x19, #RX_STATE]
    subs w11, w11, w9
    b.lo Lc_no
    cmp w11, w10
    b.hs Lc_no
    ldr w12, [x21, #8]
    add x21, x21, #12
5:  cbz w12, Lc_yes
    ldp w13, w14, [x21]
    ldr w15, [x21, #8]
    add x21, x21, #12
    sub w12, w12, #1
    udiv w13, w11, w13
    udiv w16, w13, w14
    msub w13, w16, w14, w13
    cmp w13, w15
    b.eq 5b
    b Lc_no
Lc_toolitem:
    ldr x9, [x24, #LC_TOOL]
    cbz x9, Lc_no
    ldp w0, w10, [x9, #SK_ITEM]
    cmp w10, #0
    b.le Lc_no
    ldr w1, [x21]
    bl Linlist
    b Lc_out
Lc_toolench:
    ldr x0, [x24, #LC_TOOL]
    mov x1, x21
    bl Lanyench
    b Lc_out
Lc_entity:                          ; {this, attacker or direct attacker; predicate}
    ldp w9, w1, [x21]
    add x9, x24, x9, lsl #3
    ldr x0, [x9, #LC_THIS]
    bl Lpred
    b Lc_out
Lc_locblock:                        ; {dx, dy, dz, block condition}
    ldr x0, [x24, #LC_LEVEL]
    cbz x0, Lc_no
    ldr w9, [x24, #LC_FLAGS]
    tbz w9, #0, Lc_no
    ldp d0, d1, [x24, #LC_POS]
    ldr d2, [x24, #LC_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    ldp w9, w10, [x21]
    ldr w11, [x21, #8]
    add w1, w1, w9
    add w2, w2, w10
    add w3, w3, w11
    bl _lvl_get
    ldr w22, [x19, #RX_STATE]
    str w0, [x19, #RX_STATE]
    ldr w0, [x21, #12]
    bl Lcond
    str w22, [x19, #RX_STATE]
    b Lc_out
Lc_biome:
    ldr w0, [x24, #LC_BIOME]
    ldr w1, [x21]
    bl Linlist
    b Lc_out
Lc_player:
    ldr w9, [x24, #LC_FLAGS]
    ubfx w0, w9, #1, #1
    b Lc_out
Lc_damage:                          ; {direct entity predicate, source predicate, n, {tag members, expected}[n]}
    ldr w9, [x24, #LC_DAMAGE]
    tbnz w9, #31, Lc_no
    ldr w1, [x21], #4
    cbz w1, 6f
    ldr x0, [x24, #LC_DIRECT]
    bl Lpred
    cbz w0, Lc_out
6:  ldr w1, [x21], #4
    cbz w1, 7f
    ldr x0, [x24, #LC_ATTACKER]
    bl Lpred
    cbz w0, Lc_out
7:  ldr w22, [x21], #4
8:  cbz w22, Lc_yes
    ldr w0, [x24, #LC_DAMAGE]
    ldp w1, w23, [x21], #8
    sub w22, w22, #1
    bl Linlist
    cmp w0, w23
    b.eq 8b
Lc_no:
    mov w0, #0
    b Lc_out
Lc_yes:
    mov w0, #1
Lc_out:
    ldp x21, x22, [sp, #16]
    ldp x23, x24, [sp, #32]
    ldp x29, x30, [sp], #64
    ret

; ---------------------------------------------------------------- the working stack

; fresh(x0 WS*, w1 item, w2 count): a plain stack, nothing kept
Lfresh:
    stp w1, w2, [x0, #WS_ITEM]
    stp wzr, wzr, [x0, #WS_DMG]
    str wzr, [x0, #WS_NCOMP]
    ret

; reserve(x0 WS*, w1 n) -> x0 room for n payload bytes or NULL. Leaf.
Lreserve:
    ldr w9, [x0, #WS_BUFLEN]
    add w10, w9, w1
    cmp w10, #WS_BUFCAP
    b.hi 1f
    str w10, [x0, #WS_BUFLEN]
    add x0, x0, #WS_BUF
    add x0, x0, x9
    ret
1:  mov x0, #0
    ret

; setcomp(x0 WS*, x1 key, w2 key length, w3 type, x4 payload, w5 payload length): adds or replaces.
; The payload is not copied. A stack that was taken away stays without.
Lsetcomp:
    ldr w9, [x0, #WS_ITEM]
    cbz w9, 9f
    ENTER 32
    mov x21, x0
    mov x22, x1
    mov w23, w2
    mov w24, w3
    mov x25, x4
    mov w26, w5
    add x27, x21, #WS_COMPS
    ldr w28, [x21, #WS_NCOMP]
1:  cbz w28, 2f
    ldr w9, [x27, #WC_KEYLEN]
    cmp w9, w23
    b.ne 3f
    ldr x0, [x27, #WC_KEY]
    mov x1, x22
    mov x2, x23
    bl _memcmp
    cbz w0, 4f
3:  add x27, x27, #WC_SIZE
    sub w28, w28, #1
    b 1b
2:  ldr w9, [x21, #WS_NCOMP]
    cmp w9, #WS_MAXCOMP
    b.hs 5f
    add w9, w9, #1
    str w9, [x21, #WS_NCOMP]
4:  stp x22, x25, [x27, #WC_KEY]
    stp w24, w26, [x27, #WC_TYPE]
    str w23, [x27, #WC_KEYLEN]
5:  LEAVE
9:  ret

; setcstr: setcomp with a C string key and no length: (x0 WS*, x1 key, w3, x4, w5)
Lsetcstr:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp x3, x4, [sp, #32]
    str x21, [sp, #-16]!
    mov w21, w5
    mov x0, x1
    bl _strlen
    mov w2, w0
    mov w5, w21
    ldr x21, [sp], #16
    ldp x0, x1, [sp, #16]
    ldp x3, x4, [sp, #32]
    bl Lsetcomp
    ldp x29, x30, [sp], #48
    ret

; rawpart(x0 const NV*) -> x0 payload, w1 bytes, as they stand in the file. Leaf.
Lrawpart:
    ldp x9, x10, [x0, #NV_PTR]
    ldr w11, [x0, #NV_TYPE]
    mov w12, #0
    cmp w11, #TAG_STRING
    mov w13, #2
    csel w12, w13, w12, eq
    cmp w11, #TAG_LIST
    mov w13, #5
    csel w12, w13, w12, eq
    mov w13, #4
    cmp w11, #7
    csel w12, w13, w12, eq
    cmp w11, #11
    csel w12, w13, w12, hs
    sub x0, x9, x12
    sub w1, w10, w0
    ret

; import(x0 WS*, x1 const CM* or NULL): every component of a blob, which must outlive the stack
Limport:
    cbz x1, 9f
    ENTER 128
    ; [sp] NI, [sp,#32] NV
    mov x21, x0
    mov x9, x1
    add x0, sp, #32
    add x1, x9, #CM_BYTES
    ldr w2, [x9, #CM_LEN]
    bl _nbtr_root
    cbz w0, 8f
    mov x0, sp
    add x1, sp, #32
    bl _nbtr_iter
1:  mov x0, sp
    add x1, sp, #32
    bl _nbtr_next
    cbz w0, 8f
    mov w22, w0
    add x0, sp, #32
    bl Lrawpart
    mov x4, x0
    mov w5, w1
    mov x0, x21
    ldr x1, [sp, #32+NV_KEY]
    ldr w2, [sp, #32+NV_KEYLEN]
    mov w3, w22
    bl Lsetcomp
    b 1b
8:  LEAVE
9:  ret

; levelof(x0 WS*, w1 enchantment) -> w0 level, x9 = its slot or the next free one. Leaf.
Llevelof:
    add x9, x0, #WS_ENCH
    ldr w10, [x0, #WS_NENCH]
1:  cbz w10, 2f
    ldp w11, w0, [x9]
    cmp w11, w1
    b.eq 3f
    add x9, x9, #8
    sub w10, w10, #1
    b 1b
2:  mov w0, #0
3:  ret

; setlevel(x0 WS*, w1 enchantment, w2 level, w3 1 = only upwards)
Lsetlevel:
    mov x12, x0
    mov x13, x30
    bl Llevelof
    mov x30, x13
    cbz w3, 1f
    cmp w2, w0
    csel w2, w2, w0, gt
1:  cbnz w10, 2f                    ; found: x9 is its slot
    ldr w10, [x12, #WS_NENCH]
    cmp w10, #WS_MAXENCH
    b.hs 3f
    add w10, w10, #1
    str w10, [x12, #WS_NENCH]
2:  stp w1, w2, [x9]
3:  ret

; bookify(x0 WS*, w1 1 = a single new stack): a book that gets enchanted becomes an enchanted book. Leaf.
Lbookify:
    ldr w9, [x0, #WS_ITEM]
    ldp w10, w11, [x20, #LH_BOOK]
    cmp w9, w10
    b.ne 1f
    str w11, [x0, #WS_ITEM]
    cbz w1, 1f
    mov w1, w11
    mov w2, #1
    b Lfresh
1:  ret

; put(x0 out, x1 bytes, w2 n) -> x0 past them. _memcpy with a cursor.
Lput:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    add x9, x0, w2, uxtw
    str x9, [sp, #16]
    mov w2, w2
    bl _memcpy
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; putstr(x0 out, x1 cstr) -> x0 past it: u16 big-endian length, then the bytes
Lputstr:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    mov x0, x1
    bl _strlen
    mov w2, w0
    ldp x0, x1, [sp, #16]
    rev16 w9, w2
    strh w9, [x0], #2
    ldp x29, x30, [sp], #32
    b Lput

; finish(x0 WS*): gives the stack to the caller in legal sizes. LootTable.createStackSplitter
Lfinish:
    ENTER 80
    ; [sp] SK, [sp,#32] NV
    mov x21, x0
    movi v0.2d, #0
    stp q0, q0, [sp]
    ldp w9, w22, [x21, #WS_ITEM]
    str w9, [sp, #SK_ITEM]
    cmp w9, #0
    ccmp w22, #0, #4, ne
    b.gt 14f
    ; Vanilla's splitter hands an empty stack on as it is and whoever gets it ignores it
    ldr x9, [x19, #RX_LC]
    ldr w9, [x9, #LC_FLAGS]
    tst w9, #LCF_EMPTY
    b.eq 9f
    ldr w9, [sp, #SK_ITEM]
    cbz w9, 5f                      ; air has no components
14:
    ldp w23, w24, [x21, #WS_NENCH]  ; enchantments, components
    orr w9, w23, w24
    cbz w9, 5f

    ; The components as one compound. item.s sorts it and drops what the item has anyway.
    ldr x26, [x19, #RX_STR]
    mov x25, #64                    ; its size: headers and the enchantment key fit in 64
    add x27, x21, #WS_COMPS
    mov w28, w24
1:  cbz w28, 2f
    ldp w9, w10, [x27, #WC_LEN]
    add x25, x25, x9
    add x25, x25, x10
    add x25, x25, #3
    add x27, x27, #WC_SIZE
    sub w28, w28, #1
    b 1b
2:  add x27, x21, #WS_ENCH
    mov w28, w23
3:  cbz w28, 4f
    ldr w0, [x27], #8
    bl Lench
    ldr w0, [x0, #EH_NAME]
    add x0, x26, x0
    bl _strlen
    add x25, x25, x0
    add x25, x25, #7
    sub w28, w28, #1
    b 3b
4:  mov x0, x25
    bl _rt_alloc
    mov x25, x0
    mov w9, #TAG_COMPOUND
    strb w9, [x25]
    add x0, x25, #3                 ; the root's name stays empty
    add x27, x21, #WS_COMPS
6:  cbz w24, 7f
    ldr w9, [x27, #WC_TYPE]
    strb w9, [x0], #1
    ldr w2, [x27, #WC_KEYLEN]
    rev16 w9, w2
    strh w9, [x0], #2
    ldr x1, [x27, #WC_KEY]
    bl Lput
    ldr x1, [x27, #WC_DATA]
    ldr w2, [x27, #WC_LEN]
    bl Lput
    add x27, x27, #WC_SIZE
    sub w24, w24, #1
    b 6b
7:  cbz w23, 12f
    mov w9, #TAG_COMPOUND
    strb w9, [x0], #1
    CSTR x1, "minecraft:enchantments"
    CSTR x2, "minecraft:stored_enchantments"
    ldr w9, [x21, #WS_ITEM]
    ldr w10, [x20, #LH_EBOOK]
    cmp w9, w10
    csel x1, x2, x1, eq
    bl Lputstr
    add x27, x21, #WS_ENCH
8:  ldp w24, w28, [x27], #8
    cmp w28, #0                     ; level 0 = taken off
    b.le 10f
    mov w9, #TAG_INT
    strb w9, [x0], #1
    mov x22, x0
    mov w0, w24
    bl Lench
    ldr w1, [x0, #EH_NAME]
    add x1, x26, x1
    mov x0, x22
    bl Lputstr
    rev w9, w28
    str w9, [x0], #4
10: subs w23, w23, #1
    b.ne 8b
    strb wzr, [x0], #1
12: strb wzr, [x0], #1
    sub x2, x0, x25
    add x0, sp, #32
    mov x1, x25
    bl _nbtr_root
    cbz w0, 11f
    mov x0, sp
    add x1, sp, #32
    bl _item_comp_set
11: mov x0, x25
    bl _rt_free
    ldr w22, [x21, #WS_COUNT]

5:  ldr w9, [x21, #WS_DMG]
    str w9, [sp, #SK_DAMAGE]
    mov w9, #1
    str w9, [sp, #SK_COUNT]
    mov x0, sp
    bl _item_max
    cmp w0, #1
    csinc w23, w0, wzr, ge          ; an empty stack goes out once with its own count
13: cmp w22, w23
    csel w24, w22, w23, lt
    str w24, [sp, #SK_COUNT]
    ldp x9, x0, [x19, #RX_EMIT]
    mov x1, sp
    blr x9
    subs w22, w22, w24
    b.gt 13b
    ldr x0, [sp, #SK_COMP]
    bl _item_comp_release
9:  ldr x0, [x21, #WS_HOLD]
    bl _item_comp_release
    LEAVE

; ---------------------------------------------------------------- item modifiers

; supports(w0 item, w1 enchantment) -> 1 or 0
Lsupports:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    mov w0, w1
    bl Lench
    ldr w1, [x0, #EH_ITEMS]
    ldr w0, [sp, #16]
    bl Linlist
    ldp x29, x30, [sp], #32
    ret

; weighted(x0 {u32 enchantment, i32 level}*, w1 n) -> x0 the chosen one. Always one draw.
Lweighted:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x21, x22, [sp, #16]
    stp x23, x24, [sp, #32]
    mov x21, x0
    mov w22, w1
    mov w23, #0
    mov w24, #0
1:  add x9, x21, x23, lsl #3
    ldr w0, [x9]
    bl Lench
    ldr w9, [x0, #EH_WEIGHT]
    add w24, w24, w9
    add w23, w23, #1
    cmp w23, w22
    b.lo 1b
    mov w1, w24
    bl Lbound
    mov w24, w0
2:  ldr w0, [x21]
    bl Lench
    ldr w9, [x0, #EH_WEIGHT]
    subs w24, w24, w9
    b.lt 3f
    subs w22, w22, #1               ; the last one is always reached
    b.eq 3f
    add x21, x21, #8
    b 2b
3:  mov x0, x21
    ldp x21, x22, [sp, #16]
    ldp x23, x24, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; _loot_ench_select({u32 enchantment, i32 level}[64] out, w1 item, w2 cost, const u32 *{n, enchantments}, XR*)
; -> w0 picks: the same choice for others than loot tables: villager trades
FN _loot_ench_select
    mov w5, #1
    b Lenchsel

; _loot_ench_select_lr(the same, but x4 LR*) -> w0 picks: what mobs spawn with draws from the level's random
FN _loot_ench_select_lr
    mov w5, #0
Lenchsel:                           ; w5 = RX_KIND
    ENTER RX_SIZE
    mov x19, sp
    str x4, [x19, #RX_RNG]
    str w5, [x19, #RX_KIND]
    ADR x9, Lg_data
    ldr x20, [x9]
    bl Lselect
    LEAVE

; select(x0 {u32, i32}[64] out, w1 item, w2 cost, x3 option list) -> w0 picks.
; EnchantmentHelper.selectEnchantment; loot.rs select_enchantments
Lselect:
    ENTER 528
    ; [sp] what is available: {u32 enchantment, i32 level}[64]
    mov x21, x0
    mov w22, w1
    mov w23, w2
    mov x24, x3
    mov w28, #0                     ; picks
    mov w0, w1
    bl _item_rec
    ldrh w25, [x0, #IT_ENCHVAL]
    cbz w25, 9f
    lsr w25, w25, #2
    add w1, w25, #1
    bl Lbound
    add w23, w23, w0
    add w1, w25, #1
    bl Lbound
    add w23, w23, w0
    add w23, w23, #1
    bl Lfloat
    fmov s8, s0
    bl Lfloat
    fadd s0, s8, s0
    fmov s1, #1.0
    fsub s0, s0, s1
    MOV32 w9, 0x3e19999a            ; 0.15f
    fmov s1, w9
    fmul s0, s0, s1
    scvtf s1, w23
    fmul s0, s1, s0
    fadd s0, s1, s0
    fmov s1, #0.5
    fadd s0, s0, s1
    fcvtms w23, s0
    cmp w23, #1
    csinc w23, w23, wzr, ge

    ; For each option meant for the item, its highest level this cost can buy
    mov w26, #0
    ldr w27, [x24], #4
1:  cbz w27, 5f
    ldr w25, [x24], #4
    sub w27, w27, #1
    mov w0, w25
    bl Lench
    mov x12, x0
    ldr w9, [x20, #LH_BOOK]
    cmp w22, w9
    b.eq 2f
    mov w0, w22
    ldr w1, [x12, #EH_ITEMS]
    bl Linlist
    cbz w0, 1b
    ldr w1, [x12, #EH_PRIMARY]
    cbz w1, 2f
    mov w0, w22
    bl Linlist
    cbz w0, 1b
2:  ldr w9, [x12, #EH_MAX]
3:  subs w10, w9, #1                ; level - 1
    b.lt 1b
    ldp w11, w13, [x12, #EH_MINBASE]
    madd w11, w13, w10, w11
    cmp w23, w11
    b.lt 4f
    ldp w11, w13, [x12, #EH_MAXBASE]
    madd w11, w13, w10, w11
    cmp w23, w11
    b.gt 4f
    add x11, sp, w26, uxtw #3
    stp w25, w9, [x11]
    add w26, w26, #1
    b 1b
4:  mov w9, w10
    b 3b
5:  cbz w26, 9f

6:  mov x0, sp
    mov w1, w26
    bl Lweighted
    ldr x9, [x0]
    str x9, [x21, x28, lsl #3]
    add w28, w28, #1
    mov w25, w9                     ; the last pick
    cmp w28, #1
    b.eq 7f
    add w9, w23, w23, lsr #31       ; halved after every pick but the first
    asr w23, w9, #1
7:  mov w1, #50
    bl Lbound
    cmp w0, w23
    b.gt 9f
    ; What cannot go with the last pick is out
    mov w24, #0                     ; read
    mov w27, #0                     ; kept
8:  cmp w24, w26
    b.hs 10f
    ldr x22, [sp, x24, lsl #3]
    add w24, w24, #1
    cmp w22, w25
    b.eq 8b
    mov w0, w25
    bl Lench
    ldr w1, [x0, #EH_EXCL]
    mov w0, w22
    bl Linlist
    cbnz w0, 8b
    mov w0, w22
    bl Lench
    ldr w1, [x0, #EH_EXCL]
    mov w0, w25
    bl Linlist
    cbnz w0, 8b
    str x22, [sp, x27, lsl #3]
    add w27, w27, #1
    b 8b
10: mov w26, w27
    cbnz w26, 6b
9:  mov w0, w28
    LEAVE

; apply(x0 WS*, w1 function list or 0)
Lapply:
    cbz w1, 1f
    ENTER 656
    ; [sp] scratch for the function at hand
    mov x21, x0
    REF x23, w1
    ldr w24, [x23], #4
Lf_next:
    cbz w24, Lf_done
    ldr w9, [x23], #4
    sub w24, w24, #1
    REF x22, w9
    ldp w25, w0, [x22], #8          ; opcode, condition; x22 = the operands
    bl Lcond
    cbz w0, Lf_next
    DISPATCH 25, Lf_ops
Lf_done:
    LEAVE
1:  ret
    .p2align 2
Lf_ops:
    .long Lf_count-Lf_ops, Lf_decay-Lf_ops, Lf_ore-Lf_ops, Lf_uniform-Lf_ops, Lf_binomial-Lf_ops
    .long Lf_limit-Lf_ops, Lf_copycomp-Lf_ops, Lf_copystate-Lf_ops, Lf_stew-Lf_ops, Lf_comp-Lf_ops
    .long Lf_enchrandom-Lf_ops, Lf_enchlevels-Lf_ops, Lf_setench-Lf_ops, Lf_damage-Lf_ops, Lf_map-Lf_ops
    .long Lf_filter-Lf_ops, Lf_discard-Lf_ops, Lf_instrument-Lf_ops, Lf_ominous-Lf_ops, Lf_enchcount-Lf_ops
    .long Lf_smelt-Lf_ops

Lf_count:                           ; {number, add}. May go to zero or below: a later function can revive it.
    ldr w0, [x22]
    bl Lint
    ldr w9, [x22, #4]
    cbz w9, 1f
    GETCOUNT w10, x21
    add w0, w0, w10
1:  str w0, [x21, #WS_COUNT]
    b Lf_next

Lf_decay:                           ; every item survives with 1/radius
    ldr x9, [x19, #RX_LC]
    ldr s1, [x9, #LC_RADIUS]
    fcmp s1, #0.0
    b.le Lf_next
    fmov s0, #1.0
    fdiv s8, s0, s1
    GETCOUNT w25, x21
    mov w26, #0
1:  cbz w25, 2f
    bl Lfloat
    fcmp s0, s8
    cinc w26, w26, ls
    sub w25, w25, #1
    b 1b
2:  str w26, [x21, #WS_COUNT]
    b Lf_next

Lf_ore:                             ; {enchantment}
    ldr w0, [x22]
    bl Ltoollevel
    cbz w0, Lf_next
    add w1, w0, #2
    bl Lbound
    cmp w0, #1                      ; max(draw - 1, 0) + 1
    csinc w0, w0, wzr, ge
    GETCOUNT w9, x21
    mul w9, w9, w0
    str w9, [x21, #WS_COUNT]
    b Lf_next

Lf_uniform:                         ; {enchantment, multiplier}
    ldr w0, [x22]
    bl Ltoollevel
    ldr w9, [x22, #4]
    mul w1, w0, w9
    add w1, w1, #1
    bl Lbound
    GETCOUNT w9, x21
    add w9, w9, w0
    str w9, [x21, #WS_COUNT]
    b Lf_next

Lf_binomial:                        ; {enchantment, extra, probability}
    ldr w0, [x22]
    bl Ltoollevel
    ldr w25, [x22, #4]
    add w25, w25, w0
    GETCOUNT w26, x21
1:  subs w25, w25, #1
    b.lt 2f
    bl Lfloat
    ldr s1, [x22, #8]
    fcmp s0, s1
    cinc w26, w26, mi
    b 1b
2:  str w26, [x21, #WS_COUNT]
    b Lf_next

Lf_limit:                           ; {min, max}
    GETCOUNT w9, x21
    ldp w10, w11, [x22]
    cmp w9, w11
    csel w9, w9, w11, lt
    cmp w9, w10
    csel w9, w9, w10, gt
    str w9, [x21, #WS_COUNT]
    b Lf_next

Lf_copycomp:                        ; {n, keys}: from the block entity
    ldr x9, [x19, #RX_LC]
    ldr x9, [x9, #LC_BECOMPS]
    cbz x9, Lf_next
    mov x0, sp
    add x1, x9, #CM_BYTES
    ldr w2, [x9, #CM_LEN]
    bl _nbtr_root
    cbz w0, Lf_next
    ldr w25, [x22], #4
1:  cbz w25, Lf_next
    sub w25, w25, #1
    ldr w9, [x22], #4
    ldr x26, [x19, #RX_STR]
    add x26, x26, x9
    add x0, sp, #NV_SIZE
    mov x1, sp
    mov x2, x26
    bl _nbtr_get
    cbz w0, 1b
    mov w27, w0
    cmp w0, #TAG_LIST               ; an empty list is what these items have by default
    b.ne 2f
    ldr w9, [sp, #NV_SIZE+NV_COUNT]
    cbz w9, 1b
2:  add x0, sp, #NV_SIZE
    bl Lrawpart
    mov x4, x0
    mov w5, w1
    mov x0, x21
    mov x1, x26
    mov w3, w27
    bl Lsetcstr
    b 1b

Lf_copystate:                       ; {first state, states, n, {name, stride, values, value names}[n]}
    ldp w9, w10, [x22]
    ldr w25, [x19, #RX_STATE]
    subs w25, w25, w9
    b.lo Lf_next
    cmp w25, w10
    b.hs Lf_next
    ldr w26, [x22, #8]
    add x22, x22, #12
    mov x0, x21
    mov w1, #256
    bl Lreserve
    cbz x0, Lf_next
    mov x27, x0                     ; the compound's start and its end
    mov x28, x0
1:  mov w9, #TAG_STRING
    strb w9, [x28], #1
    ldp w1, w9, [x22]
    ldr x10, [x19, #RX_STR]
    add x1, x10, x1
    mov x0, x28
    bl Lputstr
    ldp w9, w10, [x22, #4]
    udiv w9, w25, w9
    udiv w11, w9, w10
    msub w9, w11, w10, w9
    ldr w11, [x22, #12]
    REF x11, w11
    ldr w1, [x11, w9, uxtw #2]
    ldr x10, [x19, #RX_STR]
    add x1, x10, x1
    bl Lputstr
    mov x28, x0
    add x22, x22, #16
    subs w26, w26, #1
    b.ne 1b
    strb wzr, [x28], #1
    mov x0, x21
    CSTR x1, "minecraft:block_state"
    mov w3, #TAG_COMPOUND
    mov x4, x27
    sub w5, w28, w27
    bl Lsetcstr
    b Lf_next

Lf_stew:                            ; {n, {effect name, ticks per unit, number}[n]}
    ldr w1, [x22], #4
    ldr w9, [x21, #WS_ITEM]
    ldr w10, [x20, #LH_STEW]
    cmp w9, w10
    b.ne Lf_next
    cbz w1, Lf_next
    bl Lbound
    add w0, w0, w0, lsl #1
    add x22, x22, w0, uxtw #2
    ldr w0, [x22, #8]
    bl Lint
    ldr w9, [x22, #4]
    mul w25, w0, w9
    ; A list with one more effect than before
    add x26, x21, #WS_COMPS         ; nothing else in vanilla's tables adds a list to a stew
    ldr w27, [x21, #WS_NCOMP]
    mov w28, #0                     ; bytes and number of the effects it already has
    mov w10, #0
1:  cbz w27, 2f
    ldr w9, [x26, #WC_TYPE]
    cmp w9, #TAG_LIST
    b.ne 3f
    ldr x9, [x26, #WC_DATA]
    ldur w10, [x9, #1]
    rev w10, w10
    ldr w28, [x26, #WC_LEN]
    sub w28, w28, #5
    b 2f
3:  add x26, x26, #WC_SIZE
    sub w27, w27, #1
    b 1b
2:  add w27, w10, #1
    mov x0, x21
    add w1, w28, #96
    bl Lreserve
    cbz x0, Lf_next
    str x0, [sp]
    mov w9, #TAG_COMPOUND
    strb w9, [x0], #1
    rev w9, w27
    str w9, [x0], #4
    cbz w28, 4f
    ldr x1, [x26, #WC_DATA]
    add x1, x1, #5
    mov w2, w28
    bl Lput
4:  mov w9, #TAG_STRING
    strb w9, [x0], #1
    CSTR x1, "id"
    bl Lputstr
    ldr w1, [x22]
    ldr x9, [x19, #RX_STR]
    add x1, x9, x1
    bl Lputstr
    cmp w25, #160                   ; the default is not written
    b.eq 5f
    mov w9, #TAG_INT
    strb w9, [x0], #1
    CSTR x1, "duration"
    bl Lputstr
    rev w9, w25
    str w9, [x0], #4
5:  strb wzr, [x0], #1
    ldr x4, [sp]
    sub w5, w0, w4
    mov x0, x21
    CSTR x1, "minecraft:suspicious_stew_effects"
    mov w3, #TAG_LIST
    bl Lsetcstr
    b Lf_next

Lf_comp:                            ; {key, type, payload, bytes}
    ldr x10, [x19, #RX_STR]
    ldp w1, w3, [x22]
    ldp w4, w5, [x22, #8]
    add x1, x10, x1
    add x4, x10, x4
    mov x0, x21
    bl Lsetcstr
    b Lf_next

Lf_enchrandom:                      ; {options, only compatible}
    ldr w9, [x21, #WS_ITEM]
    cbz w9, Lf_next
    ldp w10, w11, [x22]
    ldr w12, [x20, #LH_BOOK]
    cmp w9, w12
    csel w25, wzr, w11, eq          ; whether the item has a say
    REF x26, w10
    ldr w27, [x26], #4
    mov w28, #0
1:  cbz w27, 2f
    ldr w22, [x26], #4
    sub w27, w27, #1
    cbz w25, 3f
    ldr w0, [x21, #WS_ITEM]
    mov w1, w22
    bl Lsupports
    cbz w0, 1b
3:  str w22, [sp, x28, lsl #2]
    add w28, w28, #1
    b 1b
2:  cbz w28, Lf_next
    mov w1, w28
    bl Lbound
    ldr w22, [sp, w0, uxtw #2]
    mov w0, w22
    bl Lench
    ldr w1, [x0, #EH_MAX]
    mov w0, #1
    bl Lbetween
    mov w25, w0
    mov x0, x21
    mov w1, #1
    bl Lbookify
    mov x0, x21
    mov w1, w22
    mov w2, w25
    mov w3, #1
    bl Lsetlevel
    b Lf_next

Lf_enchlevels:                      ; {options, levels}
    ldr w0, [x22, #4]
    bl Lint
    mov w2, w0
    ldr w1, [x21, #WS_ITEM]
    cbz w1, Lf_next
    ldr w3, [x22]
    REF x3, w3
    mov x0, sp
    bl Lselect
    mov w25, w0
    mov x0, x21
    mov w1, #1
    bl Lbookify
    mov x26, sp
1:  cbz w25, Lf_next
    ldp w1, w2, [x26], #8
    mov x0, x21
    mov w3, #1
    bl Lsetlevel
    sub w25, w25, #1
    b 1b

Lf_setench:                         ; {add, n, {enchantment, number}[n]}
    mov x0, x21
    mov w1, #0
    bl Lbookify
    ldp w25, w26, [x22], #8
1:  cbz w26, Lf_next
    ldr w0, [x22, #4]
    bl Lint
    mov w27, w0
    mov x0, x21
    ldr w1, [x22], #8
    cbz w25, 2f
    bl Llevelof
    add w27, w27, w0
    mov x0, x21
2:  cmp w27, #0
    csel w2, w27, wzr, gt
    cmp w2, #255
    mov w9, #255
    csel w2, w2, w9, lt
    mov w3, #0
    bl Lsetlevel
    sub w26, w26, #1
    b 1b

Lf_damage:                          ; {number: what is left of it, add}
    GETCOUNT w9, x21
    cbz w9, Lf_next
    ldr w0, [x21, #WS_ITEM]
    bl _item_rec
    ldr w9, [x0, #IT_MAXDMG]
    cbz w9, Lf_next
    ucvtf s8, w9
    movi d9, #0
    ldr w9, [x22, #4]
    cbz w9, 1f
    ldr s0, [x21, #WS_DMG]
    scvtf s0, s0
    fdiv s0, s0, s8
    fmov s1, #1.0
    fsub s9, s1, s0
1:  ldr w0, [x22]
    bl Lflt
    fadd s0, s0, s9
    movi d1, #0
    fmov s2, #1.0
    fmaxnm s0, s0, s1
    fminnm s0, s0, s2
    fsub s0, s2, s0
    fmul s0, s0, s8
    fcvtms w9, s0
    str w9, [x21, #WS_DMG]
    b Lf_next

Lf_map:                             ; {destination, decoration, zoom, search radius, skip known chunks}
    GETCOUNT w9, x21
    cbz w9, Lf_next
    ldr x9, [x19, #RX_LC]
    ldp x25, x0, [x9, #LC_MAPFN]
    cbz x25, Lf_next                ; nobody can look: as if nothing was found
    ldr x10, [x19, #RX_STR]
    ldp w11, w12, [x22]
    add x11, x10, x11
    add x12, x10, x12
    stp x11, x12, [sp, #LM_DEST]
    ldp w11, w12, [x22, #8]
    ldr w13, [x22, #16]
    stp w11, w12, [sp, #LM_ZOOM]
    str x13, [sp, #LM_SKIP]
    movi v0.2d, #0
    stp q0, q0, [sp, #32]
    ldp w9, w10, [x21, #WS_ITEM]
    stp w9, w10, [sp, #32+SK_ITEM]
    ldr w9, [x21, #WS_DMG]
    str w9, [sp, #32+SK_DAMAGE]
    mov x1, sp
    add x2, sp, #32
    blr x25
    cbz w0, Lf_next
    mov w9, #1
    str w9, [x21, #WS_MAPPED]
    ldp w1, w2, [sp, #32+SK_ITEM]
    cbz w1, Lf_next
    ldr w9, [x21, #WS_ITEM]
    cmp w9, w1
    b.eq 1f                         ; the same item keeps what it has, a name for one
    mov x0, x21
    bl Lfresh
1:  ldr w9, [sp, #32+SK_DAMAGE]
    str w9, [x21, #WS_DMG]
    mov x0, x21
    ldr x1, [sp, #32+SK_COMP]
    bl Limport                      ; before the old ones go: it replaces every key they had
    ldr x0, [x21, #WS_HOLD]
    bl _item_comp_release
    ldr x1, [sp, #32+SK_COMP]
    str x1, [x21, #WS_HOLD]
    b Lf_next

Lf_filter:                          ; {functions if it is a filled map, functions if not}
    ldp w1, w9, [x22]
    ldr w10, [x21, #WS_MAPPED]
    cmp w10, #0
    csel w1, w1, w9, ne
    mov x0, x21
    bl Lapply
    b Lf_next

Lf_discard:
    mov x0, x21
    mov w1, #0
    mov w2, #0
    bl Lfresh
    b Lf_next

Lf_instrument:                      ; {n, names}
    ldr w1, [x22], #4
    cbz w1, Lf_next
    bl Lbound
    ldr w9, [x22, w0, uxtw #2]
    ldr w10, [x21, #WS_ITEM]
    ldp w11, w12, [x20, #LH_HORN]
    cmp w10, w11
    ccmp w9, w12, #0, eq            ; what the item has anyway is no component (loot/stack_components.rs)
    b.eq Lf_next
    ldr x25, [x19, #RX_STR]
    add x25, x25, x9
    mov x0, x25
    bl _strlen
    add w26, w0, #2
    mov x0, x21
    mov w1, w26
    bl Lreserve
    cbz x0, Lf_next
    mov x27, x0
    mov x1, x25
    bl Lputstr
    mov x0, x21
    CSTR x1, "minecraft:instrument"
    mov w3, #TAG_STRING
    mov x4, x27
    mov w5, w26
    bl Lsetcstr
    b Lf_next

Lf_ominous:                         ; {number}
    ldr w0, [x22]
    bl Lint
    cmp w0, #0
    b.le Lf_next                    ; 0 is the default and not written
    mov w9, #4
    cmp w0, w9
    csel w25, w0, w9, lt
    mov x0, x21
    mov w1, #4
    bl Lreserve
    cbz x0, Lf_next
    rev w9, w25
    str w9, [x0]
    mov x4, x0
    mov x0, x21
    CSTR x1, "minecraft:ominous_bottle_amplifier"
    mov w3, #TAG_INT
    mov w5, #4
    bl Lsetcstr
    b Lf_next

Lf_enchcount:                       ; {enchantment, number per level, limit}
    ldr w0, [x22]
    bl Lattackerlevel
    cbz w0, Lf_next
    scvtf s8, w0
    ldr w0, [x22, #4]
    bl Lflt
    fmul s0, s8, s0
    fcvt d0, s0                     ; Math.round(float): exact in double
    fmov d1, #0.5
    fadd d0, d0, d1
    fcvtms w0, d0
    GETCOUNT w9, x21
    add w9, w9, w0
    ldr w10, [x22, #8]
    cmp w10, #0
    b.le 1f
    cmp w9, w10
    csel w9, w9, w10, lt
1:  str w9, [x21, #WS_COUNT]
    b Lf_next

Lf_smelt:
    GETCOUNT w25, x21
    cbz w25, Lf_next
    ldr w10, [x21, #WS_ITEM]
    ldp w9, w11, [x20, #LH_SMELT]
    REF x9, w9
1:  cbz w11, Lf_next
    ldp w12, w26, [x9]
    ldr w27, [x9, #8]
    add x9, x9, #12
    sub w11, w11, #1
    cmp w12, w10
    b.ne 1b
    mov w0, w26
    bl _item_rec
    ldrh w9, [x0, #IT_MAXSTACK]
    mul w2, w25, w27
    cmp w2, w9
    csel w2, w2, w9, lt
    mov x0, x21
    mov w1, w26
    bl Lfresh
    b Lf_next

; ---------------------------------------------------------------- entries, pools, tables

; stack(w0 item, w1 count, x2 SF*, x3 const SK* or NULL): makes a stack, sends it through the modifiers of its
; entry, pool and table, then of the tables around that one, and out. SF = {SF *next, u64 function list}.
Lstack:
    ENTER WS_SIZE
    mov x21, sp
    mov x22, x2
    movi v0.2d, #0
    stp q0, q0, [x21]
    str q0, [x21, #32]
    stp w0, w1, [x21, #WS_ITEM]
    cbz x3, 1f
    ldr w9, [x3, #SK_DAMAGE]
    str w9, [x21, #WS_DMG]
    mov x0, x21
    ldr x1, [x3, #SK_COMP]
    bl Limport
1:  cbz x22, 2f
    mov x0, x21
    ldr w1, [x22, #8]
    bl Lapply
    ldr x22, [x22]
    b 1b
2:  mov x0, x21
    bl Lfinish
    LEAVE

; candidate(w0 entry, w1 item, x2 entry node): adds it with its weight at this luck, if above zero. Leaf.
Lcandidate:
    ldp w9, w10, [x2, #12]          ; weight, quality
    ldr x11, [x19, #RX_LC]
    ldr s2, [x11, #LC_LUCK]
    scvtf s0, w9
    scvtf s1, w10
    fmul s1, s1, s2
    fadd s0, s0, s1
    fcvtms w9, s0
    cmp w9, #0
    b.le 1f
    ldr w10, [x19, #RX_NCAND]
    ldr w11, [x20, #LH_MAXCAND]
    cmp w10, w11
    b.hs 1f
    ldr x11, [x19, #RX_CAND]
    add x11, x11, x10, lsl #4
    stp w0, w1, [x11]
    str w9, [x11, #8]
    add w10, w10, #1
    str w10, [x19, #RX_NCAND]
1:  ret

; expand(w0 entry) -> 1 if its condition holds. Adds what can be picked.
; LootPoolEntryContainer.expand and its subclasses
Lexpand:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x21, x22, [sp, #16]
    stp x23, x24, [sp, #32]
    mov w21, w0
    REF x22, w0
    ldr w0, [x22, #4]
    bl Lcond
    cbz w0, 9f
    ldr w9, [x22]
    cmp w9, #6
    b.hs 3f
    cmp w9, #2
    b.ne 1f
    ldr w9, [x22, #24]
    cbz w9, 1f
    ldr w9, [x22, #20]              ; a tag spread out: every member is its own candidate
    REF x23, w9
    ldr w24, [x23], #4
2:  cbz w24, 8f
    mov w0, w21
    ldr w1, [x23], #4
    mov x2, x22
    bl Lcandidate
    sub w24, w24, #1
    b 2b
1:  mov w0, w21
    ldr w1, [x22, #20]
    mov x2, x22
    bl Lcandidate
    b 8f
3:  ldr w23, [x22, #20]             ; children
    mov w24, #0
4:  cmp w24, w23
    b.hs 6f
    add x9, x22, w24, uxtw #2
    ldr w0, [x9, #24]
    add w24, w24, #1
    bl Lexpand
    ldr w9, [x22]
    cmp w9, #7
    b.hi 4b                         ; a group takes them all
    b.eq 5f
    cbz w0, 4b                      ; alternatives: up to the first that holds
    b 9f
5:  cbnz w0, 4b                     ; a sequence: up to the first that fails
    b 9f
6:  ldr w9, [x22]
    cmp w9, #6
    cset w0, ne                     ; alternatives that all failed
    b 9f
8:  mov w0, #1
9:  ldp x21, x22, [sp, #16]
    ldp x23, x24, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; create(w0 entry, w1 item, x2 pool SF*): the stacks of the chosen entry
Lcreate:
    ENTER 16
    ; [sp] the entry's SF
    mov w22, w1
    REF x21, w0
    ldr w9, [x21, #8]
    stp x2, x9, [sp]
    ldr w9, [x21]
    cbz w9, 9f
    cmp w9, #2
    b.lo 1f
    b.eq 2f
    cmp w9, #4
    b.lo 3f
    b.eq 4f
    ldr x9, [x19, #RX_LC]           ; dynamic: the caller's own stacks
    ldr x22, [x9, #LC_DYN]
    ldr w23, [x9, #LC_NDYN]
    cbz x22, 9f
5:  cbz w23, 9f
    ldp w0, w1, [x22, #SK_ITEM]
    mov x2, sp
    mov x3, x22
    bl Lstack
    add x22, x22, #SK_SIZE
    sub w23, w23, #1
    b 5b
2:  ldr w9, [x21, #24]
    cbnz w9, 1f
    ldr w9, [x21, #20]              ; a tag as one entry: one of each
    REF x22, w9
    ldr w23, [x22], #4
6:  cbz w23, 9f
    ldr w0, [x22], #4
    mov w1, #1
    mov x2, sp
    mov x3, #0
    bl Lstack
    sub w23, w23, #1
    b 6b
1:  mov w0, w22
    mov w1, #1
    mov x2, sp
    mov x3, #0
    bl Lstack
    b 9f
3:  ADR x9, Lg_lt
    ldr x9, [x9]
    ldr w10, [x21, #20]
    add x9, x9, x10, lsl #4
    ldr w0, [x9, #LT_OFF]
    lsr w0, w0, #2
    b 7f
4:  ldr w0, [x21, #20]
7:  mov x1, sp
    bl Ltable
9:  LEAVE

; pool(w0 pool, x1 table SF*). LootPool.addRandomItems
Lpool:
    ENTER 16
    REF x21, w0
    ldr w9, [x21, #4]
    stp x1, x9, [sp]
    ldr w0, [x21]
    bl Lcond
    cbz w0, 9f
    ldr w0, [x21, #8]
    bl Lint
    mov w22, w0
    ldr w0, [x21, #12]
    cbz w0, 1f
    bl Lflt
    ldr x9, [x19, #RX_LC]
    ldr s1, [x9, #LC_LUCK]
    fmul s0, s0, s1
    fcvtms w0, s0
    add w22, w22, w0
1:  subs w22, w22, #1
    b.lt 9f
    str wzr, [x19, #RX_NCAND]
    ldr w23, [x21, #16]
    add x24, x21, #20
2:  cbz w23, 3f
    ldr w0, [x24], #4
    bl Lexpand
    sub w23, w23, #1
    b 2b
3:  ldr w23, [x19, #RX_NCAND]
    ldr x24, [x19, #RX_CAND]
    mov w1, #0
    mov w9, #0
4:  cmp w9, w23
    b.hs 5f
    add x10, x24, w9, uxtw #4
    ldr w10, [x10, #8]
    add w1, w1, w10
    add w9, w9, #1
    b 4b
5:  cbz w1, 1b
    cmp w23, #1
    b.eq 7f                         ; a single candidate is taken without a draw
    tbnz w1, #31, 8f
    bl Lbound
6:  ldr w9, [x24, #8]
    subs w0, w0, w9
    b.lt 7f
    add x24, x24, #16
    subs w23, w23, #1
    b.ne 6b
    b 1b
7:  ldp w0, w1, [x24]
    mov x2, sp
    bl Lcreate
    ldr w9, [x19, #RX_THROWN]
    cbz w9, 1b
    b 9f
8:  mov w9, #1                      ; the weights overflowed: nextInt throws and the roll ends here
    str w9, [x19, #RX_THROWN]
9:  LEAVE

; table(w0 table, x1 SF* around it or NULL). LootTable.getRandomItemsRaw
Ltable:
    ENTER 32
    ; [sp] SF, [sp,#16] {next, table} in the list of tables being rolled
    ldr x9, [x19, #RX_VISIT]
1:  cbz x9, 2f
    ldr w10, [x9, #8]
    cmp w10, w0
    b.eq 9f                         ; it is already being rolled: a loop
    ldr x9, [x9]
    b 1b
2:  REF x21, w0
    ldr x9, [x19, #RX_VISIT]
    mov w10, w0
    stp x9, x10, [sp, #16]
    add x9, sp, #16
    str x9, [x19, #RX_VISIT]
    ldr w9, [x21]
    stp x1, x9, [sp]
    ldr w22, [x21, #8]
    add x21, x21, #12
3:  cbz w22, 4f
    ldr w0, [x21], #4
    mov x1, sp
    bl Lpool
    sub w22, w22, #1
    ldr w9, [x19, #RX_THROWN]
    cbz w9, 3b
4:  ldr x9, [sp, #16]
    str x9, [x19, #RX_VISIT]
9:  LEAVE

; random(x0 const LC*, x1 table node, x2 strings) -> x0 generator or NULL, w1 kind.
; The caller's own, else the table's random sequence, else the level's. LootContext.Builder.create
Lrandom:
    ldr x9, [x0, #LC_RNG]
    cbz x9, 1f
    ldr w1, [x0, #LC_RNGKIND]
    mov x0, x9
    ret
1:  ldr x9, [x0, #LC_SEQS]
    cbz x9, 2f
    ldr w10, [x1, #4]
    cbz w10, 2f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x9
    add x1, x2, x10
    bl _loot_seq_get
    mov w1, #1
    ldp x29, x30, [sp], #16
    ret
2:  ldr x0, [x0, #LC_LEVEL]
    mov w1, #0
    cbz x0, 3f
    add x0, x0, #LVL_RNG
3:  ret

; begin(x0 RX*, x1 const LC*, w2 table) -> w0 table word, or 0 if there is no such table or no random.
; Fills everything in RX but the candidate buffer and the receiver.
Lbegin:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x21, x22, [sp, #16]
    str x23, [sp, #32]
    mov x21, x0
    mov x22, x1
    ADR x9, Lg_nlt
    ldr w9, [x9]
    cmp w2, w9
    b.hs 8f
    ADR x9, Lg_lt
    ldr x9, [x9]
    add x9, x9, w2, uxtw #4
    ldr w23, [x9, #LT_OFF]
    ADR x9, Lg_data
    ldr x9, [x9]
    add x1, x9, x23
    ldr w10, [x9, #LH_STRS]
    add x2, x9, x10
    movi v0.2d, #0
    stp q0, q0, [x21]
    stp q0, q0, [x21, #32]
    str q0, [x21, #64]
    stp x22, x2, [x21, #RX_LC]
    ldr w9, [x22, #LC_STATE]
    str w9, [x21, #RX_STATE]
    mov x0, x22
    bl Lrandom
    cbz x0, 8f
    str x0, [x21, #RX_RNG]
    str w1, [x21, #RX_KIND]
    lsr w0, w23, #2
    b 9f
8:  mov w0, #0
9:  ldp x21, x22, [sp, #16]
    ldr x23, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; _loot_run(const LC*, w1 table, fn emit(ctx, const SK*), ctx) -> 0 done, 1 cut short, -1 no table or no random.
; emit gets each stack in order, already split to its maximum size. The stack and its components are on loan:
; copy with _item_copy to keep it.
FN _loot_run
    ENTER RX_SIZE
    mov x21, x2
    mov x22, x3
    mov w2, w1
    mov x1, x0
    mov x0, sp
    bl Lbegin
    cbz w0, 8f
    mov x19, sp
    stp x21, x22, [x19, #RX_EMIT]
    ADR x9, Lg_data
    ldr x20, [x9]
    ldr w9, [x20, #LH_MAXCAND]
    sub sp, sp, x9, lsl #4
    mov x9, sp
    str x9, [x19, #RX_CAND]
    mov x1, #0
    bl Ltable
    ldr w0, [x19, #RX_THROWN]
    b 9f
8:  mov w0, #-1
9:  LEAVE

; _loot_block(const LC*, fn emit, ctx) -> as _loot_run: the drops of the block LC_STATE belongs to
FN _loot_block
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    str x2, [sp, #32]
    ldr w0, [x0, #LC_STATE]
    tbnz w0, #31, 1f
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    str w9, [sp, #40]
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    ldr w9, [sp, #40]
    add x0, x0, x9, lsl #6          ; BK_SIZE
    ldr w1, [x0, #BK_LOOT]
    cbz w1, 1f
    sub w1, w1, #1
    ldp x0, x2, [sp, #16]
    ldr x3, [sp, #32]
    ldp x29, x30, [sp], #48
    b _loot_run
1:  mov w0, #0
    ldp x29, x30, [sp], #48
    ret

; _loot_xp_rule(w0 block id) -> {u32 block, u32 kind, i32 min, i32 max}* or NULL.
; kind 0: min + bound(max - min + 1), 1: always min, 2: spawner. Leaf.
FN _loot_xp_rule
    ADR x9, Lg_data
    ldr x9, [x9]
    cbz x9, 2f
    ldp w10, w11, [x9, #LH_XP]
    add x9, x9, x10, lsl #2
1:  cbz w11, 2f
    ldr w10, [x9]
    cmp w10, w0
    b.eq 3f
    add x9, x9, #16
    sub w11, w11, #1
    b 1b
2:  mov x9, #0
3:  mov x0, x9
    ret

; ---------------------------------------------------------------- filling a container

.set FILL_MAX, 1024     ; stacks per list
.set FB_N, 0            ; stacks in the first list
.set FB_M, 8            ; in the second
.set FB_A, 16
.set FB_B, 16+FILL_MAX*SK_SIZE
.set FB_SIZE, FB_B+FILL_MAX*SK_SIZE

; collect(x0 FB*, const SK*): the emitter. Stacks beyond the buffer are dropped.
Lcollect:
    ldp w9, w10, [x1, #SK_ITEM]
    cbz w9, 1f                      ; LCF_EMPTY means nothing here
    cmp w10, #0
    b.le 1f
    ldr w9, [x0, #FB_N]
    cmp w9, #FILL_MAX/2
    b.hs 1f
    add w10, w9, #1
    str w10, [x0, #FB_N]
    add x0, x0, #FB_A
    add x0, x0, x9, lsl #5
    b _item_copy
1:  ret

; append(x0 SK list, x1 u32 *count, x2 const SK*): moves the stack's bytes, ownership included. Leaf.
Lappend:
    ldr w9, [x1]
    add w10, w9, #1
    str w10, [x1]
    add x0, x0, x9, lsl #5
    ldp q0, q1, [x2]
    stp q0, q1, [x0]
    ret

; _loot_fill(const LC*, w1 table, SK *slots, w3 n) -> stacks placed or -1. Rolls the table and spreads it over
; the empty slots. n up to 256. crates/horizon-world/src/loot/fill.rs, LootTable.fill
FN _loot_fill
    ENTER 512+RX_SIZE
    ; [sp] u16 free slots[256], [sp,#512] RX for the draws
    mov x21, x0
    mov w22, w1
    mov x23, x2
    mov w24, w3
    mov w9, #256
    cmp w24, w9
    csel w24, w24, w9, ls
    MOV32 w0, FB_SIZE
    bl _rt_alloc
    mov x25, x0                     ; FB
    ; One generator for the roll and the spreading
    add x0, sp, #512
    mov x1, x21
    mov w2, w22
    bl Lbegin
    mov w28, #-1
    cbz w0, 99f
    add x19, sp, #512
    sub sp, sp, #LC_SIZE            ; the caller's context with that generator filled in
    ldp q0, q1, [x21]
    stp q0, q1, [sp]
    ldp q0, q1, [x21, #32]
    stp q0, q1, [sp, #32]
    ldp q0, q1, [x21, #64]
    stp q0, q1, [sp, #64]
    ldp q0, q1, [x21, #96]
    stp q0, q1, [sp, #96]
    ldp q0, q1, [x21, #128]
    stp q0, q1, [sp, #128]
    ldr x9, [x19, #RX_RNG]
    str x9, [sp, #LC_RNG]
    ldr w9, [x19, #RX_KIND]
    str w9, [sp, #LC_RNGKIND]
    mov x0, sp
    mov w1, w22
    adr x2, Lcollect
    mov x3, x25
    bl _loot_run
    add sp, sp, #LC_SIZE

    ; The free slots, shuffled
    mov w26, #0
    mov w9, #0
1:  cmp w9, w24
    b.hs 3f
    add x10, x23, x9, lsl #5
    ldp w11, w12, [x10, #SK_ITEM]
    cbz w11, 2f
    cmp w12, #0
    b.gt 4f
2:  strh w9, [sp, x26, lsl #1]
    add w26, w26, #1
4:  add w9, w9, #1
    b 1b
3:  mov w27, w26
5:  cmp w27, #2
    b.lo 6f
    mov w1, w27
    bl Lbound
    sub w27, w27, #1
    ldrh w9, [sp, w0, uxtw #1]
    ldrh w10, [sp, w27, uxtw #1]
    strh w10, [sp, w0, uxtw #1]
    strh w9, [sp, w27, uxtw #1]
    b 5b

    ; Stacks of more than one go to the second list
6:  ldr w22, [x25, #FB_N]
    str wzr, [x25, #FB_N]
    MOV32 w28, FB_B
    add x28, x25, x28
    mov w27, #0
7:  cmp w27, w22
    b.hs 10f
    add x2, x25, #FB_A
    add x2, x2, x27, lsl #5
    add w27, w27, #1
    ldr w9, [x2, #SK_COUNT]
    cmp w9, #1
    b.gt 8f
    add x0, x25, #FB_A
    add x1, x25, #FB_N
    bl Lappend
    b 7b
8:  mov x0, x28
    add x1, x25, #FB_M
    bl Lappend
    b 7b

    ; and are split up while there are more slots than stacks
10: ldr w9, [x25, #FB_N]
    ldr w10, [x25, #FB_M]
    cbz w10, 15f
    add w9, w9, w10
    cmp w9, w26
    b.hs 15f
    mov w0, #0
    sub w1, w10, #1
    bl Lbetween
    ; Take it out, the others move up
    ldr w10, [x25, #FB_M]
    sub w10, w10, #1
    str w10, [x25, #FB_M]
    mov w0, w0
    add x11, x28, x0, lsl #5
    ldp q0, q1, [x11]
    sub sp, sp, #64
    stp q0, q1, [sp]
11: cmp w0, w10
    b.hs 12f
    ldp q0, q1, [x11, #32]
    stp q0, q1, [x11], #32
    add w0, w0, #1
    b 11b
12: ldr w22, [sp, #SK_COUNT]
    mov w0, #1
    lsr w1, w22, #1
    bl Lbetween
    mov w27, w0
    stp xzr, xzr, [sp, #32]
    stp xzr, xzr, [sp, #48]
    add x0, sp, #32
    mov x1, sp
    bl _item_copy
    str w27, [sp, #32+SK_COUNT]
    sub w22, w22, w27
    str w22, [sp, #SK_COUNT]
    mov x22, sp                     ; first what is left, then what was taken off
    mov w27, #2
13: ldr w9, [x22, #SK_COUNT]
    cmp w9, #1
    b.le 14f
    bl Lbool
    cbz w0, 14f
    mov x0, x28
    add x1, x25, #FB_M
    b 16f
14: add x0, x25, #FB_A
    add x1, x25, #FB_N
16: mov x2, x22
    bl Lappend
    add x22, x22, #32
    subs w27, w27, #1
    b.ne 13b
    add sp, sp, #64
    b 10b

    ; The rest unsplit, then all shuffled
15: ldr w22, [x25, #FB_M]
    mov w27, #0
17: cmp w27, w22
    b.hs 18f
    add x0, x25, #FB_A
    add x1, x25, #FB_N
    add x2, x28, x27, lsl #5
    bl Lappend
    add w27, w27, #1
    b 17b
18: ldr w22, [x25, #FB_N]
    mov w27, w22
19: cmp w27, #2
    b.lo 20f
    mov w1, w27
    bl Lbound
    sub w27, w27, #1
    mov w0, w0
    add x9, x25, #FB_A
    add x10, x9, x0, lsl #5
    add x11, x9, x27, lsl #5
    ldp q0, q1, [x10]
    ldp q2, q3, [x11]
    stp q2, q3, [x10]
    stp q0, q1, [x11]
    b 19b

    ; Each to the last free slot left. What finds none is lost, as in vanilla.
20: mov w28, #0
    mov w27, #0
21: cmp w27, w22
    b.hs 99f
    add x20, x25, #FB_A
    add x20, x20, x27, lsl #5
    add w27, w27, #1
    cbz w26, 22f
    sub w26, w26, #1
    ldrh w9, [sp, w26, uxtw #1]
    add x0, x23, x9, lsl #5
    mov x1, x20
    bl _item_move
    add w28, w28, #1
    b 21b
22: mov x0, x20
    bl _item_clear
    b 21b
99: mov x0, x25
    bl _rt_free
    mov w0, w28
    LEAVE
