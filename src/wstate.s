; The world's own state beside chunks and level.dat, in vanilla's files under data/minecraft (each {data, DataVersion},
; gzip): world_clocks, weather, game_rules, random_sequences. Formats: reference/horizon crates/horizon-client/src/
; save.rs (try_read_with_registry, build_level_files), horizon-client-core/src/gamerules.rs (to_nbt, from_nbt),
; horizon-items/src/random_sequences.rs (to_nbt, from_nbt).
;
; Clock and weather go through _save_ws (WS in contract.inc). Entries nobody here writes stay in the files. A file is
; written only when its content is new. Main thread.
;   _ws_load(i32 *rules or NULL, SQ* or NULL): after _save_load_level, or for a new world after _save_init. A missing
;       file or value leaves what the caller has. The SQ comes from _loot_seq_init with the world's seed.
;   _ws_save(const i32 *rules or NULL, SQ* or NULL) -> 0 or -1. Beside _save_level.
;   _ws_to_level(LVL*), _ws_from_level(const LVL*): difficulty and day time from and to _save_ws; rain and thunder
;       levels start full or at 0, as in Horizon.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"

.set NW_BUF, 0
.set NW_SIZE, 32
.set NV_PTR, 0
.set NV_COUNT, 20
.set NV_ELEM, 24
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set TAG_BYTE, 1
.set TAG_INT, 3
.set TAG_LONG, 4
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set TAG_LONGS, 12
.set RL_NAME, 0                     ; options.s
.set RL_TYPE, 16
.set SQ_SALT, 8                     ; loot.s
.set SQ_FLAGS, 12

; Hashes of what was written last: clocks, weather, rules, sequences
.zerofill __DATA,__bss,seen,4*8,3
.section __DATA,__const
.p2align 3
.macro WF key, field, kind          ; kind 0 int, 1 byte
    .section __TEXT,__cstring,cstring_literals
Lk\@: .asciz "\key"
    .section __DATA,__const
    .quad Lk\@
    .long \field, \kind
.endm
weather:
    WF "clear_weather_time", WS_CLEAR, 0
    WF "rain_time", WS_RAINTIME, 0
    WF "thunder_time", WS_THUNDERTIME, 0
    WF "raining", WS_RAINING, 1
    WF "thundering", WS_THUNDERING, 1
    .quad 0
.text

; Frame offsets, the same in every function here
.set F_DATA, 0                      ; NV
.set F_V, 48
.set F_V2, 96
.set F_NW, 144
.set F_IT, 176
.set F_NAME, 208                    ; char[128]
.set F_SIZE, 336

.macro GETK out, from, key
    add x0, sp, #\out
    add x1, sp, #\from
    CSTR x2, "\key"
    bl _nbtr_get
.endm
.macro OPENF name                   ; x21 = bytes to free or 0, F_DATA = the compound
    add x0, sp, #F_DATA
    CSTR x1, "\name"
    bl _save_dat_read
    mov x21, x0
.endm
.macro CLOSEF
    mov x0, x21
    bl _free
.endm
.macro NEWW                         ; x24 = a writer with the root compound open
    add x24, sp, #F_NW
    mov x0, x24
    bl _nbtw_init
    BEGINK ""
.endm
.macro BEGINK key
    mov x0, x24
    CSTR x1, "\key"
    bl _nbtw_begin
.endm
.macro ENDK
    mov x0, x24
    bl _nbtw_end
.endm
.macro DONEW name, slot             ; writes it, w22 |= the result
    ENDK
    CSTR x0, "\name"
    mov x1, x24
    ADR x2, seen
    add x2, x2, #8*\slot
    bl _save_dat_write
    orr w22, w22, w0
    mov x0, x24
    bl _nbtw_free
.endm

; gamecmd.s has the real ones: without it rate, pause and the End's clock stay in the file as they are
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                         ; the linker takes the first label of a section as a strong one, weak or not
.globl _gc_clock_read
.weak_definition _gc_clock_read
_gc_clock_read:
    ret
.globl _gc_clock_write
.weak_definition _gc_clock_write
_gc_clock_write:
    mov w0, #0
    ret
.text

FN _ws_load
    ENTER F_SIZE
    mov x19, x0
    mov x20, x1
    ADR x23, _save_ws
    ADR x9, seen
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]

    OPENF "world_clocks"
    cbnz x21, 11f
    mov w0, #0                      ; no file: both as in a new world
    mov x1, #0
    bl _gc_clock_read
    mov w0, #1
    mov x1, #0
    bl _gc_clock_read
    b 2f
11: GETK F_V, F_DATA, "minecraft:the_end"
    cmp w0, #TAG_COMPOUND
    add x1, sp, #F_V
    csel x1, x1, xzr, eq
    mov w0, #1
    bl _gc_clock_read
    GETK F_V, F_DATA, "minecraft:overworld"
    cmp w0, #TAG_COMPOUND
    cset w25, eq
    add x1, sp, #F_V
    csel x1, x1, xzr, eq
    mov w0, #0
    bl _gc_clock_read
    cbz w25, 1f
    GETK F_V2, F_V, "total_ticks"
    cbz w0, 1f
    add x0, sp, #F_V2
    bl _nbtr_int
    str x0, [x23, #WS_DAYTIME]
1:  CLOSEF
2:
    OPENF "weather"
    cbz x21, 5f
    ADR x24, weather
3:  ldr x2, [x24]
    cbz x2, 4f
    add x0, sp, #F_V
    add x1, sp, #F_DATA
    bl _nbtr_get
    ldp w25, w26, [x24, #8]
    add x24, x24, #16
    cbz w0, 3b
    add x0, sp, #F_V
    bl _nbtr_int
    cmp w0, #0
    cset w9, ne
    cmp w26, #0
    csel w0, w9, w0, ne
    str w0, [x23, w25, uxtw]
    b 3b
4:  CLOSEF
5:
    cbz x19, 7f
    OPENF "game_rules"
    cbz x21, 7f
    bl _rule_count
    mov w26, w0
    mov w25, #0
6:  mov w0, w25                     ; its type must fit, and its range (from_nbt_with_registry)
    bl _rule_info
    ldr w24, [x0, #RL_TYPE]
    ldr x22, [x0, #RL_NAME]
    mov w0, w25
    add x1, sp, #F_NAME
    bl Lrulename
    add x0, sp, #F_V
    add x1, sp, #F_DATA
    add x2, sp, #F_NAME
    bl _nbtr_get
    cbnz w0, 61f
    add x0, sp, #F_V
    add x1, sp, #F_DATA
    mov x2, x22
    bl _nbtr_get
61: cmp w24, #0
    mov w9, #TAG_BYTE
    mov w10, #TAG_INT
    csel w9, w9, w10, eq
    cmp w0, w9
    b.ne 63f
    add x0, sp, #F_V
    bl _nbtr_int
    mov x2, x0
    cbnz w24, 62f
    cmp x2, #0
    cset x2, ne
62: mov x0, x19
    mov w1, w25
    bl _rule_set
63: add w25, w25, #1
    cmp w25, w26
    b.lo 6b
    CLOSEF
7:
    cbz x20, 9f
    OPENF "random_sequences"
    cbz x21, 9f
    GETK F_V, F_DATA, "salt"
    cbz w0, 71f
    add x0, sp, #F_V
    bl _nbtr_int
    str w0, [x20, #SQ_SALT]
71: mov w25, #3
    GETK F_V, F_DATA, "include_world_seed"
    cbz w0, 72f
    add x0, sp, #F_V
    bl _nbtr_int
    cbnz x0, 72f
    and w25, w25, #~1
72: GETK F_V, F_DATA, "include_sequence_id"
    cbz w0, 73f
    add x0, sp, #F_V
    bl _nbtr_int
    cbnz x0, 73f
    and w25, w25, #~2
73: str w25, [x20, #SQ_FLAGS]
    GETK F_V, F_DATA, "sequences"
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    add x0, sp, #F_IT
    add x1, sp, #F_V
    bl _nbtr_iter
74: add x0, sp, #F_IT
    add x1, sp, #F_V
    bl _nbtr_next
    cbz w0, 8f
    cmp w0, #TAG_COMPOUND
    b.ne 74b
    ldr w22, [sp, #F_V+NV_KEYLEN]
    cmp w22, #127
    b.hi 74b
    add x0, sp, #F_NAME
    ldr x1, [sp, #F_V+NV_KEY]
    mov x2, x22
    bl _memcpy
    add x9, sp, #F_NAME
    strb wzr, [x9, x22]
    GETK F_V2, F_V, "source"
    ldr w9, [sp, #F_V2+NV_COUNT]
    cmp w9, #2
    b.ne 74b
    ldr w9, [sp, #F_V2+NV_ELEM]
    cmp w0, #TAG_LONGS
    b.eq 75f
    cmp w0, #TAG_LIST
    ccmp w9, #TAG_LONG, #0, eq
    b.ne 74b
75: ldr x9, [sp, #F_V2+NV_PTR]
    ldp x2, x3, [x9]
    rev x2, x2
    rev x3, x3
    mov x0, x20
    add x1, sp, #F_NAME
    bl _loot_seq_put
    b 74b
8:  CLOSEF
9:  LEAVE

; rulename(w0 index, char out[128]): "minecraft:" and its name
Lrulename:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    bl _rule_info
    ldr x9, [x0, #RL_NAME]
    ldr x0, [sp, #16]
    str x9, [sp, #-16]!
    mov x1, #128
    CSTR x2, "minecraft:%s"
    bl _snprintf
    mov sp, x29
    ldp x29, x30, [sp], #32
    ret

FN _ws_save
    ENTER F_SIZE
    mov x19, x0
    mov x20, x1
    ADR x23, _save_ws
    mov w22, #0

    ; The clocks. Rate, partial_tick and paused are gamecmd.s's; what else a clock has beside its ticks stays with it
    OPENF "world_clocks"
    NEWW
.macro CLOCK key, which
    mov w0, #0
    cbz x21, 1f
    GETK F_V, F_DATA, "\key"
1:  mov w25, w0
    BEGINK "\key"
.if \which == 0
    mov x0, x24
    CSTR x1, "total_ticks"
    ldr x2, [x23, #WS_DAYTIME]
    bl _nbtw_long
.endif
    mov w0, #\which
    mov x1, x24
    bl _gc_clock_write
    mov w26, w0
    cmp w25, #TAG_COMPOUND
    b.ne 3f
    add x0, sp, #F_IT
    add x1, sp, #F_V
    bl _nbtr_iter
2:  add x0, sp, #F_IT
    add x1, sp, #F_V2
    bl _nbtr_next
    cbz w0, 3f
    add x0, sp, #F_V2
    CSTR x1, "total_ticks"
    bl Lkeyis
    cbnz w0, 2b
    cbz w26, 4f
.irp k, rate, partial_tick, paused
    add x0, sp, #F_V2
    CSTR x1, "\k"
    bl Lkeyis
    cbnz w0, 2b
.endr
4:  mov x0, x24
    add x1, sp, #F_V2
    bl _save_entry
    b 2b
3:  ENDK
.endm
    CLOCK "minecraft:overworld", 0
    mov w0, #1
    mov x1, #0
    bl _gc_clock_write
    cbz w0, 21f                     ; nobody here has the End's clock: the whole of it stays
    CLOCK "minecraft:the_end", 1
21:
    CLOSEF
    DONEW "world_clocks", 0

    NEWW
    ADR x25, weather
4:  ldr x1, [x25]
    cbz x1, 6f
    ldp w9, w10, [x25, #8]
    add x25, x25, #16
    ldr w2, [x23, w9, uxtw]
    mov x0, x24
    cbnz w10, 5f
    bl _nbtw_int
    b 4b
5:  bl _nbtw_byte
    b 4b
6:  DONEW "weather", 1

    cbz x19, 9f
    NEWW
    bl _rule_count
    mov w26, w0
    mov w25, #0
7:  mov w0, w25
    add x1, sp, #F_NAME
    bl Lrulename
    mov w0, w25
    bl _rule_info
    ldr w9, [x0, #RL_TYPE]
    ldr w2, [x19, w25, uxtw #2]
    mov x0, x24
    add x1, sp, #F_NAME
    cbnz w9, 8f
    bl _nbtw_byte
    b 81f
8:  bl _nbtw_int
81: add w25, w25, #1
    cmp w25, w26
    b.lo 7b
    DONEW "game_rules", 2
9:
    cbz x20, 10f
    NEWW
    mov x0, x24
    CSTR x1, "salt"
    ldr w2, [x20, #SQ_SALT]
    bl _nbtw_int
    ldr w25, [x20, #SQ_FLAGS]
    mov x0, x24
    CSTR x1, "include_world_seed"
    and w2, w25, #1
    bl _nbtw_byte
    mov x0, x24
    CSTR x1, "include_sequence_id"
    ubfx w2, w25, #1, #1
    bl _nbtw_byte
    BEGINK "sequences"
    mov x0, x20
    ADR x1, Lseq
    mov x2, x24
    bl _loot_seq_each
    ENDK
    DONEW "random_sequences", 3
10: cmp w22, #0
    csetm w0, ne
    LEAVE

; seq(NW*, cstr id, const XR*): one sequence
Lseq:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x2, [sp, #16]
    bl _nbtw_begin
    ldp x0, x2, [sp, #16]
    CSTR x1, "source"
    mov w3, #2                      ; XR_LO, XR_HI
    bl _nbtw_longs
    ldr x0, [sp, #16]
    bl _nbtw_end
    ldp x29, x30, [sp], #32
    ret

; keyis(const NV *entry, cstr) -> w0 1 or 0
Lkeyis:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    mov x0, x1
    bl _strlen
    ldp x9, x1, [sp, #16]
    ldr w10, [x9, #NV_KEYLEN]
    mov x2, x0
    mov w0, #0
    cmp x2, x10
    b.ne 1f
    ldr x0, [x9, #NV_KEY]
    bl _memcmp
    cmp w0, #0
    cset w0, eq
1:  ldp x29, x30, [sp], #32
    ret

FN _ws_to_level
    ADR x9, _save_ws
    ldr w10, [x9, #WS_DIFFICULTY]
    str w10, [x0, #LVL_DIFFICULTY]
    ldr x10, [x9, #WS_DAYTIME]
    str x10, [x0, #LVL_DAYTIME]
    ldp w10, w11, [x9, #WS_RAINING]
    scvtf s0, w10
    scvtf s1, w11
    stp s0, s1, [x0, #LVL_RAIN]
    ret

FN _ws_from_level
    ADR x9, _save_ws
    ldr w10, [x0, #LVL_DIFFICULTY]
    str w10, [x9, #WS_DIFFICULTY]
    ldr x10, [x0, #LVL_DAYTIME]
    str x10, [x9, #WS_DAYTIME]
    ret
