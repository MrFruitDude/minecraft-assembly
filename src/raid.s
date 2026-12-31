; The rules of raids and their saved form. reference/horizon crates/horizon-client/src/raid.rs: Raid.tick, the waves,
; the place where they come, the bar, victory and loss, Raids with the order of its maps, and raids.dat. Nothing here
; knows the game: the level answers through RL, and what has to happen comes back as a list of AC (inc/raid.inc).
; All raids tick first; the caller carries out the list afterwards, in its order. Main thread.
;
;   _raid_init(RR*), _raid_free(RR*)      a fresh level's raids; free also makes it usable again only after init
;   _raid_get(RR*, w1 id) -> RD* or 0
;   _raid_near(RR*, w1 x, w2 y, w3 z) -> RD* of the nearest active raid within 96 blocks (getRaidAt), or 0. Leaf.
;   _raid_begin(RR*, const i32 center[3], w2 difficulty, w3 amplifier of the omen or -1, x4 seed) -> RD*, w1 1 if
;       this omen started it (createOrExtendRaid)
;   _raid_run(RR*, const RL*, w2 the rule `raids`) -> w0 how many AC in RR_ACTS (Raids.tick). RL's functions may not
;       change RR.
;   _raid_stop(RR*, RD*)
;   _raid_add_hero(RD*, const i32 uuid[4]), _raid_heroes(RD*, i32 out[][4], w2 cap) -> n, in the order of Java's set
;   _raid_join(RD*, s0 health, w1 1 = counts for the whole, s1 health of all living with it)
;   _raid_leave(RD*, s0 health, w1 1 = comes off the whole, s1 health of the others)
;   _raid_set_leader(RD*, w1 wave, w2 entity), _raid_leader(RD*, w1 wave) -> entity or 0, _raid_drop_leader(RD*, w1 wave)
;   _raid_odds(RD*) -> s0 chance of enchanted weapons
;   _raid_horn(double out[3], const double player[3], d0 x, d1 z of the wave, w2 1 = in the raid) -> 1 if heard
;   _raid_center(i32 out[3], const i32 omen[3], const i32 pois[][3], w3 n)
;   _raid_write(NW*, const RR*): next_id, tick, raids into the compound that is open
;   _raid_read(RR* after _raid_init, const NV *data, x2 seed) -> 1, or 0 and nothing changed: not a file of raids
.include "macros.inc"
.include "contract.inc"
.include "raid.inc"

.set TAG_BYTE, 1
.set TAG_SHORT, 2
.set TAG_INT, 3
.set TAG_LONG, 4
.set TAG_FLOAT, 5
.set TAG_DOUBLE, 6
.set TAG_BYTES, 7
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set TAG_INTS, 11
.set TAG_LONGS, 12
.set NV_PTR, 0
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_SIZE, 48
.set NI_SIZE, 32

.set PRE_RAID, 300
.set TIMEOUT, 48000

.zerofill __DATA,__bss,members,RI_SIZE*RI_MAX,3

.section __TEXT,__const
.p2align 2
; RaiderType.spawnsPerWaveBeforeBonus, a row for each RT_*
spawns: .byte 0, 0, 2, 0, 1, 4, 2, 5
        .byte 0, 0, 0, 0, 0, 1, 1, 2
        .byte 0, 4, 3, 3, 4, 4, 4, 2
        .byte 0, 0, 0, 0, 3, 0, 0, 1
        .byte 0, 0, 0, 1, 0, 1, 0, 2
health: .byte 24, 24, 24, 26, 100, 0, 0, 0
groups: .byte 0, 3, 5, 7
.p2align 2
odds:   .float 0.0, 0.0, 0.1, 0.25, 0.5, 0.75
Lpi:    .long 0x40490fdb
Ltwopi: .long 0x40c90fdb
Lp22:   .float 0.22
Lp24:   .float 0.24
        .p2align 3
Lr2:    .double 9216.0
Lgone2: .double 12544.0
.text

.macro LDF r, s
    adrp x9, \s@PAGE
    ldr \r, [x9, \s@PAGEOFF]
.endm

; ================================================================ the table of Int2ObjectOpenHashMap
; w0 = mix(w0)
.macro MIX r
    MOV32 w17, 0x9E3779B9
    mul \r, \r, w17
    eor \r, \r, \r, lsr #16
.endm
; w0 = maxFill(w0): min(ceil(3n / 4), n - 1)
.macro MAXFILL d, n
    add \d, \n, \n, lsl #1
    add \d, \d, #3
    lsr \d, \d, #2
    sub w17, \n, #1
    cmp \d, w17
    csel \d, \d, w17, lo
.endm

; asize(w0 expected) -> w0 table size (HashCommon.arraySize at 0.75). Leaf.
asize:
    lsl w9, w0, #2
    add w9, w9, #2
    mov w10, #3
    udiv w9, w9, w10
    mov w0, #2
1:  cmp w0, w9
    b.hs 2f
    lsl w0, w0, #1
    b 1b
2:  ret

; hfind(RR*, w1 key) -> w0 its place or -1 (the table's size for key 0). Leaf.
hfind:
    ldr w10, [x0, #RR_TN]
    cbnz w1, 1f
    ldr w9, [x0, #RR_NULL]
    cmp w9, #0
    csinv w0, w10, wzr, ne
    ret
1:  sub w10, w10, #1
    ldr x11, [x0, #RR_KEYS]
    mov w12, w1
    MIX w12
2:  and w12, w12, w10
    ldr w13, [x11, w12, uxtw #2]
    cbz w13, 3f
    cmp w13, w1
    b.eq 4f
    add w12, w12, #1
    b 2b
3:  mov w0, #-1
    ret
4:  mov w0, w12
    ret

; hput(RR*, w1 key)
hput:
    ENTER
    mov x19, x0
    mov w20, w1
    bl hfind
    tbz w0, #31, 9f
    cbnz w20, 1f
    mov w9, #1
    str w9, [x19, #RR_NULL]
    b 3f
1:  ldr w10, [x19, #RR_TN]
    sub w10, w10, #1
    ldr x11, [x19, #RR_KEYS]
    mov w12, w20
    MIX w12
2:  and w12, w12, w10
    ldr w13, [x11, w12, uxtw #2]
    cbz w13, 4f
    add w12, w12, #1
    b 2b
4:  str w20, [x11, w12, uxtw #2]
3:  ldr w21, [x19, #RR_TSIZE]
    add w9, w21, #1
    str w9, [x19, #RR_TSIZE]
    ldr w10, [x19, #RR_TN]
    MAXFILL w11, w10
    cmp w21, w11
    b.lo 9f
    add w0, w21, #2
    bl asize
    mov w1, w0
    mov x0, x19
    bl hrehash
9:  LEAVE

; hrehash(RR*, w1 new size)
hrehash:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w0, w1
    mov x1, #4
    bl _calloc
    ldr x21, [x19, #RR_KEYS]
    ldr w22, [x19, #RR_TN]
    sub w10, w20, #1
1:  cbz w22, 4f                         ; from the top down
    sub w22, w22, #1
    ldr w11, [x21, w22, uxtw #2]
    cbz w11, 1b
    mov w12, w11
    MIX w12
2:  and w12, w12, w10
    ldr w13, [x0, w12, uxtw #2]
    cbz w13, 3f
    add w12, w12, #1
    b 2b
3:  str w11, [x0, w12, uxtw #2]
    b 1b
4:  str x0, [x19, #RR_KEYS]
    str w20, [x19, #RR_TN]
    mov x0, x21
    bl _free
    LEAVE

; hshift(RR*, w1 place that became free, x2 i32 wrapped[] or 0, w3 n) -> w0 n: shiftKeys, and the keys it moved from the
; start of the table to its end. Leaf.
hshift:
    ldr w10, [x0, #RR_TN]
    sub w10, w10, #1
    ldr x11, [x0, #RR_KEYS]
1:  mov w4, w1                          ; w4 last, w1 pos
    add w1, w1, #1
    and w1, w1, w10
2:  ldr w5, [x11, w1, uxtw #2]
    cbz w5, 8f
    mov w6, w5
    MIX w6
    and w6, w6, w10                     ; its own slot
    cmp w4, w1
    b.hi 3f
    cmp w4, w6                          ; last <= pos: last >= slot or slot > pos
    b.hs 5f
    cmp w6, w1
    b.hi 5f
    b 4f
3:  cmp w4, w6                          ; last > pos: last >= slot and slot > pos
    b.lo 4f
    cmp w6, w1
    b.hi 5f
4:  add w1, w1, #1
    and w1, w1, w10
    b 2b
5:  cmp w1, w4
    b.hs 6f
    cbz x2, 6f
    str w5, [x2, w3, uxtw #2]
    add w3, w3, #1
6:  str w5, [x11, w4, uxtw #2]
    b 1b
8:  str wzr, [x11, w4, uxtw #2]
    mov w0, w3
    ret

; hremove(RR*, w1 key): remove(k), which shrinks a sparse table
hremove:
    ENTER
    mov x19, x0
    cbnz w1, 1f
    ldr w9, [x19, #RR_NULL]
    cbz w9, 9f
    str wzr, [x19, #RR_NULL]
    ldr w9, [x19, #RR_TSIZE]
    sub w9, w9, #1
    str w9, [x19, #RR_TSIZE]
    b 9f
1:  bl hfind
    tbnz w0, #31, 9f
    mov w1, w0
    ldr w20, [x19, #RR_TSIZE]
    sub w20, w20, #1
    str w20, [x19, #RR_TSIZE]
    mov x0, x19
    mov x2, #0
    mov w3, #0
    bl hshift
    ldr w10, [x19, #RR_TN]
    cmp w10, #32                        ; the default table has 32 places and never gets smaller
    b.ls 9f
    MAXFILL w11, w10
    cmp w20, w11, lsr #2
    b.hs 9f
    lsr w1, w10, #1
    mov x0, x19
    bl hrehash
9:  LEAVE

; horder(RR*): fills RR_ORD in the order of the map's iterator: key 0, then the table from the top down
horder:
    ENTER
    mov x19, x0
    ldr x20, [x19, #RR_ORD]
    ldr w9, [x19, #RR_NULL]
    cbz w9, 1f
    mov w1, #0
    bl _raid_get
    str x0, [x20], #8
1:  ldr w21, [x19, #RR_TN]
2:  cbz w21, 9f
    sub w21, w21, #1
    ldr x9, [x19, #RR_KEYS]
    ldr w1, [x9, w21, uxtw #2]
    cbz w1, 2b
    mov x0, x19
    bl _raid_get
    str x0, [x20], #8
    b 2b
9:  LEAVE

; ================================================================ Raids
FN _raid_init
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    mov x1, #RR_SIZE
    bl _bzero
    mov w9, #1
    str w9, [x19, #RR_NEXT]
    str w9, [x19, #RR_DIRTY]
    mov w0, #32
    str w0, [x19, #RR_TN]
    mov x1, #4
    bl _calloc
    str x0, [x19, #RR_KEYS]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

FN _raid_free
    ENTER
    mov x19, x0
    ldr x20, [x19, #RR_LIST]
    ldr w21, [x19, #RR_N]
1:  cbz w21, 2f
    ldr x0, [x20], #8
    bl rd_free
    sub w21, w21, #1
    b 1b
2:  ldr x0, [x19, #RR_LIST]
    bl _free
    ldr x0, [x19, #RR_KEYS]
    bl _free
    ldr x0, [x19, #RR_ACTS]
    bl _free
    ldr x0, [x19, #RR_ORD]
    bl _free
    mov x0, x19
    mov x1, #RR_SIZE
    bl _bzero
    LEAVE

rd_free:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldr x0, [x0, #RD_HEROES]
    bl _free
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    b _free

FN _raid_get
    ldr x9, [x0, #RR_LIST]
    ldr w10, [x0, #RR_N]
1:  cbz w10, 2f
    ldr x0, [x9], #8
    ldr w11, [x0, #RD_ID]
    cmp w11, w1
    b.eq 3f
    sub w10, w10, #1
    b 1b
2:  mov x0, #0
3:  ret

FN _raid_near
    ldr x11, [x0, #RR_ORD]
    ldr w10, [x0, #RR_N]
    mov x0, #0
    scvtf d1, w1
    scvtf d2, w2
    scvtf d3, w3
    LDF d0, Lr2                         ; the nearest so far
1:  cbz w10, 3f
    sub w10, w10, #1
    ldr x12, [x11], #8
    ldr w13, [x12, #RD_ACTIVE]
    cbz w13, 1b
    ldp w13, w14, [x12, #RD_CENTER]
    ldr w15, [x12, #RD_CENTER+8]
    scvtf d4, w13
    scvtf d5, w14
    scvtf d6, w15
    fsub d4, d4, d1
    fsub d5, d5, d2
    fsub d6, d6, d3
    fmul d4, d4, d4
    fmul d5, d5, d5
    fmul d6, d6, d6
    fadd d4, d4, d5
    fadd d4, d4, d6
    fcmp d4, d0
    b.pl 1b
    fmov d0, d4
    mov x0, x12
    b 1b
3:  ret

; rd_new(x0 center, w1 difficulty, x2 seed) -> RD*
rd_new:
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov x0, #1
    mov x1, #RD_SIZE
    bl _calloc
    mov x22, x0
    mov w9, #1
    str w9, [x22, #RD_ACTIVE]
    str w9, [x22, #RD_BVIS]
    mov w9, #PRE_RAID
    str w9, [x22, #RD_COOLDOWN]
    mov w0, w20
    bl num_groups
    str w0, [x22, #RD_COUNT]
    ldr x9, [x19]
    ldr w10, [x19, #8]
    str x9, [x22, #RD_CENTER]
    str w10, [x22, #RD_CENTER+8]
    add x0, x22, #RD_RNG
    mov x1, x21
    bl _lr_seed
    mov x0, x22
    LEAVE

; num_groups(w0 difficulty) -> w0. Leaf.
num_groups:
    cmp w0, #3
    csel w0, wzr, w0, hi
    ADR x9, groups
    ldrb w0, [x9, w0, uxtw]
    ret

; rr_put(RR*, RD*, w2 id): a raid with that id is replaced
rr_put:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    str w2, [x20, #RD_ID]
    ldr x9, [x19, #RR_LIST]
    ldr w10, [x19, #RR_N]
1:  cbz w10, 2f
    ldr x0, [x9]
    ldr w11, [x0, #RD_ID]
    cmp w11, w21
    b.eq 5f
    add x9, x9, #8
    sub w10, w10, #1
    b 1b
5:  str x20, [x9]
    bl rd_free
    b 4f
2:  ldp w22, w23, [x19, #RR_N]          ; n, cap
    cmp w22, w23
    b.lo 3f
    lsl w23, w23, #1
    cmp w23, #4
    mov w9, #4
    csel w23, w23, w9, hi
    str w23, [x19, #RR_CAP]
    ldr x0, [x19, #RR_LIST]
    ubfiz x1, x23, #3, #32
    bl _realloc
    str x0, [x19, #RR_LIST]
    ldr x0, [x19, #RR_ORD]
    ubfiz x1, x23, #3, #32
    bl _realloc
    str x0, [x19, #RR_ORD]
3:  ldr x9, [x19, #RR_LIST]
    str x20, [x9, w22, uxtw #3]
    add w22, w22, #1
    str w22, [x19, #RR_N]
    mov x0, x19
    mov w1, w21
    bl hput
4:  mov x0, x19
    bl horder
    LEAVE

FN _raid_begin
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    mov x23, x4
    ldp w1, w2, [x20]
    ldr w3, [x20, #8]
    bl _raid_near
    mov x24, x0
    cbnz x0, 1f
    mov x0, x20
    mov w1, w21
    mov x2, x23
    bl rd_new
    mov x24, x0
    ldr w2, [x19, #RR_NEXT]
    add w2, w2, #1
    str w2, [x19, #RR_NEXT]
    mov x0, x19
    mov x1, x24
    bl rr_put
1:  mov w25, #0
    tbnz w22, #31, 9f
    ldr w9, [x24, #RD_STARTED]
    ldr w10, [x24, #RD_OMEN]
    cbz w9, 2f
    cmp w10, #5
    b.ge 9f
2:  add w10, w10, w22                   ; absorbRaidOmen
    adds w10, w10, #1
    csel w10, wzr, w10, mi
    mov w9, #5
    cmp w10, w9
    csel w10, w10, w9, lt
    str w10, [x24, #RD_OMEN]
    ldr w9, [x24, #RD_GROUPS]
    cmp w9, #0
    cset w25, le
9:  mov w9, #1
    str w9, [x19, #RR_DIRTY]
    mov x0, x24
    mov w1, w25
    LEAVE

FN _raid_stop
    mov w9, #1
    str w9, [x0, #RR_DIRTY]
    mov x0, x1
; rd_stop(RD*). Leaf.
rd_stop:
    str wzr, [x0, #RD_ACTIVE]
    stp wzr, wzr, [x0, #RD_NPLAY]
    mov w9, #RS_STOPPED
    str w9, [x0, #RD_STATUS]
    ret

FN _raid_run
    ENTER 32
    ; [sp] the wrapped keys, [sp,#8] how many
    mov x19, x0
    mov x20, x1
    mov w21, w2
    str wzr, [x19, #RR_NACT]
    ldr w9, [x19, #RR_TICK]
    add w9, w9, #1
    str w9, [x19, #RR_TICK]
    mov w28, #0                         ; one went
    ldr w23, [x19, #RR_TSIZE]           ; still to visit
    cbz w23, 7f
    ubfiz x0, x23, #2, #32
    bl _malloc
    str x0, [sp]
    str wzr, [sp, #8]
    ldr w24, [x19, #RR_TN]              ; signed: below 0 it walks the wrapped keys
    ldr w25, [x19, #RR_NULL]
1:  cbz w23, 6f
    sub w23, w23, #1
    mov w27, #-1                        ; its place, or -1
    cbz w25, 2f
    mov w25, #0
    mov w26, #0
    ldr w27, [x19, #RR_TN]
    b 4f
2:  sub w24, w24, #1
    tbnz w24, #31, 3f
    ldr x9, [x19, #RR_KEYS]
    ldr w26, [x9, w24, uxtw #2]
    cbz w26, 2b
    mov w27, w24
    b 4f
3:  mvn w9, w24
    ldr x10, [sp]
    ldr w26, [x10, w9, uxtw #2]
4:  mov x0, x19
    mov w1, w26
    bl _raid_get
    mov x22, x0
    cbnz w21, 5f
    bl rd_stop
5:  ldr w9, [x22, #RD_STATUS]
    cmp w9, #RS_STOPPED
    b.eq 8f
    mov x0, x22
    mov x1, x20
    mov x2, x19
    bl rd_tick
    b 1b
8:  mov w28, #1                         ; the iterator's own removal
    tbnz w27, #31, 82f
    ldr w9, [x19, #RR_TSIZE]
    sub w9, w9, #1
    str w9, [x19, #RR_TSIZE]
    cbnz w26, 81f
    str wzr, [x19, #RR_NULL]
    b 1b
81: mov x0, x19
    mov w1, w27
    ldr x2, [sp]
    ldr w3, [sp, #8]
    bl hshift
    str w0, [sp, #8]
    b 1b
82: mov x0, x19
    mov w1, w26
    bl hremove
    b 1b
6:  ldr x0, [sp]
    bl _free
    cbz w28, 7f
    ; Those that are no longer in the table are freed. One that stopped just now is still in it, until the next tick.
    ldr x9, [x19, #RR_LIST]
    mov x22, x9
    mov x23, x9
    ldr w24, [x19, #RR_N]
61: cbz w24, 63f
    sub w24, w24, #1
    ldr x25, [x22], #8
    mov x0, x19
    ldr w1, [x25, #RD_ID]
    bl hfind
    tbnz w0, #31, 62f
    str x25, [x23], #8
    b 61b
62: mov x0, x25
    bl rd_free
    b 61b
63: ldr x9, [x19, #RR_LIST]
    sub x9, x23, x9
    lsr x9, x9, #3
    str w9, [x19, #RR_N]
    mov x0, x19
    bl horder
7:  ldr w9, [x19, #RR_TICK]
    mov w10, #200
    sdiv w11, w9, w10
    msub w11, w11, w10, w9
    cmp w11, #0
    csinc w28, w28, wzr, ne
    ldr x9, [x19, #RR_LIST]
    ldr w10, [x19, #RR_N]
71: cbz w10, 72f
    sub w10, w10, #1
    ldr x11, [x9], #8
    ldr w12, [x11, #RD_STATUS]
    ldr w13, [x11, #RD_ACTIVE]
    cmp w12, #RS_ONGOING
    ccmp w13, #0, #4, eq
    csinc w28, w28, wzr, eq
    b 71b
72: cbz w28, 73f
    mov w9, #1
    str w9, [x19, #RR_DIRTY]
73: ldr w0, [x19, #RR_NACT]
    LEAVE

; act(RR*, w1 kind, w2 raid) -> x0 AC*, zeroed
act:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    ldp w22, w23, [x19, #RR_NACT]
    ldr x0, [x19, #RR_ACTS]
    cmp w22, w23
    b.lo 1f
    lsl w23, w23, #1
    cmp w23, #64
    mov w9, #64
    csel w23, w23, w9, hi
    str w23, [x19, #RR_ACAP]
    ubfiz x1, x23, #5, #32
    bl _realloc
    str x0, [x19, #RR_ACTS]
1:  ubfiz x9, x22, #5, #32
    add x0, x0, x9
    add w22, w22, #1
    str w22, [x19, #RR_NACT]
    stp w20, w21, [x0]
    stp xzr, xzr, [x0, #8]
    str xzr, [x0, #24]
    LEAVE

; ================================================================ one raid
; Everything below here: x19 RD, x20 RL, x21 RR.
.macro ASK fn
    ldr x0, [x20, #RL_CTX]
    ldr x9, [x20, #\fn]
    blr x9
.endm
; s0 = clamp(s0, 0, 1) as Java's Mth.clamp: NaN stays, and so does -0. Uses s1.
.macro CLAMP01
    fmov s1, wzr
    fcmp s0, s1
    fcsel s0, s1, s0, mi
    fmov s1, #1.0
    fcmp s0, s1
    fcsel s0, s1, s0, gt
.endm
; w0 = 1 when every wave has come (hasMoreWaves is 0)
.macro NOMORE d
    ldr w9, [x19, #RD_OMEN]
    ldr w10, [x19, #RD_GROUPS]
    ldr w11, [x19, #RD_COUNT]
    cmp w10, w11
    cset w12, gt
    cset \d, eq
    cmp w9, #1
    csel \d, w12, \d, gt
.endm

; village(w1 x, w2 y, w3 z) -> w0 1 within one section of a village
village:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ASK RL_SECT
    cmp w0, #1
    cset w0, le
    ldp x29, x30, [sp], #16
    ret

; bonus(w0 raiders alive) -> w0 1: shouldSpawnBonusGroup. Leaf.
bonus:
    ldr w9, [x19, #RD_GROUPS]
    ldr w10, [x19, #RD_COUNT]
    ldr w11, [x19, #RD_OMEN]
    cmp w9, w10
    ccmp w0, #0, #0, eq
    ccmp w11, #1, #4, eq
    cset w0, gt
    ret

; rd_tick(RD*, RL*, RR*): Raid.tick
.set T_POS, 0
.set T_SIZE, 16
rd_tick:
    ENTER T_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x2
    ldr w9, [x19, #RD_STATUS]
    cmp w9, #RS_STOPPED
    b.eq 99f
    cbnz w9, over
    ldr w22, [x19, #RD_ACTIVE]
    ldr w1, [x19, #RD_CENTER]
    ldr w2, [x19, #RD_CENTER+8]
    ASK RL_CHUNK
    str w0, [x19, #RD_ACTIVE]
    ldr w9, [x20, #RL_DIFF]
    cbz w9, 98f
    cmp w22, w0
    b.eq 1f
    str w0, [x19, #RD_BVIS]
1:  cbz w0, 99f
    bl at_center
    cbnz w0, 2f
    bl to_village
2:  bl at_center
    cbnz w0, 3f
    ldr w9, [x19, #RD_GROUPS]           ; no return here: the tick goes on
    cmp w9, #0
    b.le 21f
    mov w9, #RS_LOSS
    str w9, [x19, #RD_STATUS]
    b 3f
21: mov x0, x19
    bl rd_stop
3:  ldr x23, [x19, #RD_TICKS]
    add x23, x23, #1
    str x23, [x19, #RD_TICKS]
    MOV32 w9, TIMEOUT
    cmp x23, x9
    b.ge 98f
    ldr x0, [x20, #RL_CTX]
    ldr w1, [x19, #RD_ID]
    ADR x2, members
    mov w3, #RI_MAX
    ldr x9, [x20, #RL_MEMBERS]
    blr x9
    mov w24, w0                         ; alive: as it was before anyone leaves or comes
    mov w25, w0                         ; and as it is
    cbnz w24, beat
    NOMORE w0
    cbnz w0, beat
    ldr w26, [x19, #RD_COOLDOWN]
    cmp w26, #0
    b.gt 4f
    b.lt beat
    ldr w9, [x19, #RD_GROUPS]
    cmp w9, #0
    b.le beat
    mov w9, #PRE_RAID
    str w9, [x19, #RD_COOLDOWN]
    str wzr, [x19, #RD_BNAME]
    b 99f
4:  ldr w9, [x19, #RD_HASSPAWN]
    cbz w9, 5f
    ldp w1, w2, [x19, #RD_SPAWN]
    ldr w3, [x19, #RD_SPAWN+8]
    ASK RL_TICKING
    cbz w0, 6f
    b 7f
5:  mov w10, #5
    udiv w11, w26, w10
    msub w11, w11, w10, w26
    cbnz w11, 7f
6:  mov w0, #8
    add x1, x19, #RD_SPAWN
    bl find_spawn
    str w0, [x19, #RD_HASSPAWN]
7:  cmp w26, #PRE_RAID
    b.eq 8f
    mov w10, #20
    udiv w11, w26, w10
    msub w11, w11, w10, w26
    cbnz w11, 9f
8:  bl see_bar
9:  sub w26, w26, #1
    str w26, [x19, #RD_COOLDOWN]
    mov w9, #PRE_RAID
    sub w10, w9, w26
    scvtf s0, w10
    scvtf s1, w9
    fdiv s0, s0, s1
    CLAMP01
    str s0, [x19, #RD_BPROG]
beat:
    mov x10, #20
    sdiv x11, x23, x10
    msub x11, x11, x10, x23
    cbnz x11, 2f
    bl see_bar
    mov w0, w25
    bl check_raiders
    mov w25, w0
    cmp w24, #2
    ccmp w24, #0, #4, ls
    cset w9, ne
    str w9, [x19, #RD_BNAME]            ; BN_LEFT with one or two
    str w24, [x19, #RD_BCOUNT]
2:  mov w27, #0                         ; the horn was blown
    mov w28, #0                         ; tries
3:  ldr w9, [x19, #RD_COOLDOWN]         ; shouldSpawnGroup
    orr w9, w9, w25
    cbnz w9, 7f
    ldr w9, [x19, #RD_GROUPS]
    ldr w10, [x19, #RD_COUNT]
    cmp w9, w10
    b.lt 4f
    mov w0, w25
    bl bonus
    cbz w0, 7f
4:  ldr x9, [x19, #RD_SPAWN]
    ldr w10, [x19, #RD_SPAWN+8]
    str x9, [sp, #T_POS]
    str w10, [sp, #T_POS+8]
    ldr w9, [x19, #RD_HASSPAWN]
    cbnz w9, 5f
    mov w0, #20
    add x1, sp, #T_POS
    bl find_spawn
    cbnz w0, 5f
    add w28, w28, #1
    b 6f
5:  mov w9, #1
    str w9, [x19, #RD_STARTED]
    add x0, sp, #T_POS
    mov w1, w25
    bl spawn_group
    mov w25, w0
    cbnz w27, 6f
    mov w27, #1
    mov x0, x21
    mov w1, #ACK_HORN
    ldr w2, [x19, #RD_ID]
    bl act
    mov x26, x0
    ldr x9, [sp, #T_POS]
    ldr w10, [sp, #T_POS+8]
    str x9, [x26, #AC_A]
    str w10, [x26, #AC_C]
    add x0, x19, #RD_RNG
    bl _lr_long
    str x0, [x26, #AC_SEED]
6:  cmp w28, #5
    b.le 3b
    mov x0, x19
    bl rd_stop
7:  ldr w9, [x19, #RD_STARTED]
    cbz w9, 99f
    cbnz w24, 99f
    NOMORE w0
    cbz w0, 99f
    ldr w9, [x19, #RD_POST]
    cmp w9, #40
    b.ge 8f
    add w9, w9, #1
    str w9, [x19, #RD_POST]
    b 99f
8:  mov w9, #RS_VICTORY
    str w9, [x19, #RD_STATUS]
    mov x0, x21
    mov w1, #ACK_VICTORY
    ldr w2, [x19, #RD_ID]
    bl act
    ldr w9, [x19, #RD_OMEN]
    sub w9, w9, #1
    str w9, [x0, #AC_A]
    b 99f
over:                                   ; the celebration, or the mourning
    ldr w22, [x19, #RD_CELEB]
    add w22, w22, #1
    str w22, [x19, #RD_CELEB]
    cmp w22, #600
    b.ge 98f
    mov w10, #20
    udiv w11, w22, w10
    msub w11, w11, w10, w22
    cbnz w11, 99f
    bl see_bar
    mov w9, #1
    str w9, [x19, #RD_BVIS]
    mov w9, #BN_DEFEAT
    ldr w10, [x19, #RD_STATUS]
    cmp w10, #RS_VICTORY
    b.ne 1f
    str wzr, [x19, #RD_BPROG]
    mov w9, #BN_VICTORY
1:  str w9, [x19, #RD_BNAME]
    b 99f
98: mov x0, x19
    bl rd_stop
99: LEAVE

at_center:
    ldp w1, w2, [x19, #RD_CENTER]
    ldr w3, [x19, #RD_CENTER+8]
    b village

; to_village(): moveRaidCenterToNearbyVillageSection. x fastest, then y, then z; the first of equals.
to_village:
    ENTER 16
    movi d8, #0
    mov w28, #0                         ; found
    mov w24, #-2                        ; dz
1:  mov w23, #-2
2:  mov w22, #-2
3:
.irp p, 0, 1, 2
    ldr w9, [x19, #RD_CENTER+4*\p]
    asr w9, w9, #4
    .if \p == 0
    add w9, w9, w22
    .elseif \p == 1
    add w9, w9, w23
    .else
    add w9, w9, w24
    .endif
    lsl w9, w9, #4
    add w9, w9, #8
    str w9, [sp, #4*\p]
.endr
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    bl village
    cbz w0, 5f
    mov x0, sp
    bl from_center
    cbz w28, 4f
    fcmp d0, d8
    b.pl 5f
4:  fmov d8, d0
    mov w28, #1
    ldr x26, [sp]
    ldr w27, [sp, #8]
5:  add w22, w22, #1
    cmp w22, #2
    b.le 3b
    add w23, w23, #1
    cmp w23, #2
    b.le 2b
    add w24, w24, #1
    cmp w24, #2
    b.le 1b
    cbz w28, 9f
    str x26, [x19, #RD_CENTER]
    str w27, [x19, #RD_CENTER+8]
9:  LEAVE

; from_center(const i32 pos[3]) -> d0 squared distance to the raid's centre. Leaf.
from_center:
    movi d0, #0
.irp p, 0, 1, 2
    ldr w9, [x19, #RD_CENTER+4*\p]
    ldr w10, [x0, #4*\p]
    scvtf d1, w9
    scvtf d2, w10
    fsub d1, d1, d2
    fmul d1, d1, d1
    fadd d0, d0, d1
.endr
    ret

; see_bar(): updatePlayers. The bar belongs to the living players whose nearest raid this is.
see_bar:
    ENTER
    stp wzr, wzr, [x19, #RD_NPLAY]
    ldr x22, [x20, #RL_PLAYERS]
    ldr w23, [x20, #RL_NPLAY]
    mov w24, #0                         ; which
1:  cmp w24, w23
    b.hs 9f
    ldr w9, [x22, #RP_ALIVE]
    cbz w9, 2f
    mov x0, x21
    ldp w1, w2, [x22, #RP_BLOCK]
    ldr w3, [x22, #RP_BLOCK+8]
    bl _raid_near
    cmp x0, x19
    b.ne 2f
    ldr w9, [x19, #RD_NPLAY]
    cmp w9, #RD_MAXPLAY
    b.hs 9f
    add x10, x19, #RD_PLAYERS
    ldr q0, [x22, #RP_UUID]
    str q0, [x10, w9, uxtw #4]
    add w9, w9, #1
    str w9, [x19, #RD_NPLAY]
    cbnz w24, 2f
    mov w9, #1
    str w9, [x19, #RD_FIRST]
2:  add w24, w24, #1
    add x22, x22, #RP_SIZE
    b 1b
9:  LEAVE

; find_spawn(w0 tries, x1 i32 out[3]) -> w0 1: findRandomSpawnPos
find_spawn:
    ENTER
    mov w22, w0
    mov x23, x1
    ldr w9, [x19, #RD_COOLDOWN]
    mov w10, #20
    sdiv w24, w9, w10                   ; seconds
    scvtf s0, w24
    LDF s1, Lp22
    LDF s2, Lp24
    fmul s0, s0, s1
    fsub s8, s0, s2                     ; how far
    fcvtms w25, s8
    add x0, x19, #RD_RNG
    bl _lr_float
    LDF s1, Ltwopi
    fmul s9, s0, s1                     ; the first angle
    mov w26, #0
1:  cmp w26, w22
    b.ge 8f
    LDF s0, Lpi
    scvtf s1, w26
    fmul s0, s0, s1
    fmov s1, #8.0
    fdiv s0, s0, s1
    fadd s0, s9, s0
    fcvt d10, s0
    fmov d0, d10
    bl _jm_cos
    ldr w9, [x19, #RD_CENTER]
    bl 7f
    mov w27, w0
    fmov d0, d10
    bl _jm_sin
    ldr w9, [x19, #RD_CENTER+8]
    bl 7f
    mov w28, w0
    mov w1, w27
    mov w2, w28
    ASK RL_SURF
    str w27, [x23]
    stp w0, w28, [x23, #4]
    ldr w9, [x19, #RD_CENTER+4]
    subs w9, w0, w9
    cneg w9, w9, mi
    cmp w9, #96
    b.gt 5f
    cmp w24, #7
    b.le 2f
    mov w1, w27
    mov w2, w0
    mov w3, w28
    bl village
    cbnz w0, 5f
2:  sub w1, w27, #10
    sub w2, w28, #10
    add w3, w27, #10
    add w4, w28, #10
    ASK RL_CHUNKS
    cbz w0, 5f
    mov w1, w27
    ldr w2, [x23, #4]
    mov w3, w28
    ASK RL_TICKING
    cbz w0, 5f
    mov w1, w27
    ldr w2, [x23, #4]
    mov w3, w28
    ASK RL_RAVAGER
    cbnz w0, 9f
5:  add w26, w26, #1
    b 1b
; s0 the cosine, w9 the centre -> w0 centre + floor(cos * 32 * far) + nextInt(3) * floor(far)
7:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    fmov s1, #16.0
    fadd s1, s1, s1
    fmul s0, s0, s1
    fmul s0, s0, s8
    fcvtms w10, s0
    add w9, w9, w10
    str w9, [sp, #16]
    add x0, x19, #RD_RNG
    mov w1, #3
    bl _lr_bound
    ldr w9, [sp, #16]
    madd w0, w0, w25, w9
    ldp x29, x30, [sp], #32
    ret
8:  mov w0, #0
9:  LEAVE

; spawn_group(const i32 pos[3], w1 raiders alive) -> w0 how many came
spawn_group:
    ENTER 16
    mov x22, x0
    mov w0, w1
    bl bonus
    mov w23, w0                         ; the bonus wave
    ldr w24, [x19, #RD_GROUPS]
    add w24, w24, #1                    ; its number
    ldr w9, [x21, #RR_NACT]
    str w9, [sp]
    str wzr, [sp, #4]                   ; units
    str wzr, [sp, #8]                   ; a leader is chosen
    mov x0, x21
    mov w1, #ACK_SPAWN
    ldr w2, [x19, #RD_ID]
    bl act
    ldr x9, [x22]
    ldr w10, [x22, #8]
    str x9, [x0, #AC_A]
    stp w10, w24, [x0, #AC_C]
    fmov s8, wzr                        ; health of all
    mov w25, #0                         ; how many come, riders too
    mov w26, #0                         ; RT_*
1:  mov w0, w26
    mov w1, w24
    mov w2, w23
    bl wave_count
    mov w27, w0
    mov w28, #0                         ; how many of this kind
2:  cmp w28, w27
    b.ge 6f
    mov x0, x21
    mov w1, #ACK_UNIT
    ldr w2, [x19, #RD_ID]
    bl act
    ldr w9, [sp, #4]
    add w9, w9, #1
    str w9, [sp, #4]
    ldr w10, [sp, #8]
    cmp w10, #0                         ; the first who can lead: neither witch nor ravager
    ccmp w26, #RT_PILLAGER, #2, eq
    cset w11, ls
    orr w10, w10, w11
    str w10, [sp, #8]
    mov w12, #-1
    cmp w26, #RT_RAVAGER
    b.ne 4f
    cmp w24, #5
    b.eq 3f
    cmp w24, #7
    b.lt 4f
    cmp w28, #0
    cset w12, eq                        ; RT_EVOKER on the first, RT_VINDICATOR on the others
    b 4f
3:  mov w12, #RT_PILLAGER
4:  stp w26, w11, [x0, #AC_A]
    str w12, [x0, #AC_C]
    ADR x9, health
    ldrb w10, [x9, w26, uxtw]
    ucvtf s0, w10
    fadd s8, s8, s0
    add w25, w25, #1
    tbnz w12, #31, 5f
    ldrb w10, [x9, w12, uxtw]
    ucvtf s0, w10
    fadd s8, s8, s0
    add w25, w25, #1
5:  add w28, w28, #1
    b 2b
6:  add w26, w26, #1
    cmp w26, #5
    b.lo 1b
    ldp w9, w10, [sp]
    ldr x11, [x21, #RR_ACTS]
    ubfiz x9, x9, #5, #32
    add x11, x11, x9
    str w10, [x11, #AC_SEED]
    str wzr, [x19, #RD_HASSPAWN]
    str w24, [x19, #RD_GROUPS]
    str s8, [x19, #RD_HEALTH]
    fdiv s0, s8, s8                     ; NaN for a wave of nobody
    CLAMP01
    str s0, [x19, #RD_BPROG]
    mov w0, w25
    LEAVE

; wave_count(w0 RT_*, w1 wave, w2 bonus) -> w0: getDefaultNumSpawns and getPotentialBonusSpawns
wave_count:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x22, [sp, #16]
    ldr w9, [x19, #RD_COUNT]
    cmp w2, #0
    csel w9, w9, w1, ne
    mov w10, #7
    cmp w9, w10
    csel w9, w9, w10, lo                ; unsigned: a negative one is the last too
    ADR x10, spawns
    add x10, x10, w0, uxtw #3
    ldrb w22, [x10, w9, uxtw]
    ldr w11, [x20, #RL_DIFF]
    cmp w0, #RT_EVOKER
    b.eq 8f
    cmp w0, #RT_WITCH
    b.eq 2f
    cmp w0, #RT_RAVAGER
    b.eq 3f
    cmp w11, #1                         ; vindicator, pillager
    b.eq 1f
    cmp w11, #2
    mov w12, #2
    csinc w12, w12, wzr, ne
    b 7f
1:  add x0, x19, #RD_RNG
    mov w1, #2
    bl _lr_bound
    mov w12, w0
    b 7f
2:  cmp w11, #1
    b.eq 8f
    cmp w1, #2
    b.le 8f
    cmp w1, #4
    b.eq 8f
    mov w12, #1
    b 7f
3:  cmp w11, #1
    csel w12, wzr, w2, eq
7:  cbz w12, 8f
    add w1, w12, #1
    add x0, x19, #RD_RNG
    bl _lr_bound
    add w22, w22, w0
8:  mov w0, w22
    ldr x22, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; check_raiders(w0 n) -> w0 n: updateRaiders over `members`. Those that are gone, too far away or idle outside the
; village for too long leave.
check_raiders:
    ENTER RI_MAX
    ; [sp] u8[RI_MAX], 1 = leaves
    mov w22, w0
    mov w0, #0
    cbz w22, 99f
    ADR x23, members
    mov w24, #0
    mov w27, w22                        ; who stays
1:  mov w25, #0
    ldr w28, [x23, #RI_FLAGS]
    tst w28, #RIF_REMOVED|RIF_OTHERDIM
    b.ne 3f
    add x0, x23, #RI_POS
    bl from_center
    LDF d1, Lgone2
    fcmp d0, d1
    b.ge 3f
    ldr w9, [x23, #RI_AGE]
    cmp w9, #600
    b.le 4f
    tst w28, #RIF_INLEVEL
    cset w25, eq
    ldp w1, w2, [x23, #RI_POS]
    ldr w3, [x23, #RI_POS+8]
    bl village
    cbnz w0, 2f
    ldr w9, [x23, #RI_NOACTION]
    cmp w9, #2400
    b.le 2f
    ldr w26, [x23, #RI_OUTSIDE]
    add w26, w26, #1
    str w26, [x23, #RI_OUTSIDE]
    mov x0, x21
    mov w1, #ACK_OUTSIDE
    ldr w2, [x19, #RD_ID]
    bl act
    ldr w9, [x23, #RI_ID]
    stp w9, w26, [x0, #AC_A]
2:  ldr w9, [x23, #RI_OUTSIDE]
    cmp w9, #30
    b.lt 4f
3:  mov w25, #1
4:  strb w25, [sp, w24, uxtw]
    sub w27, w27, w25
    add x23, x23, #RI_SIZE
    add w24, w24, #1
    cmp w24, w22
    b.lo 1b
    cmp w27, w22
    b.eq 9f
    ADR x23, members
    mov w24, #0
    fmov s8, wzr                        ; health of those who stay
5:  ldrb w9, [sp, w24, uxtw]
    ldr s0, [x23, #RI_HEALTH]
    cbnz w9, 6f
    fadd s8, s8, s0
    b 7f
6:  ldr s1, [x19, #RD_HEALTH]
    fsub s1, s1, s0
    str s1, [x19, #RD_HEALTH]
    mov x0, x21
    mov w1, #ACK_REMOVE
    ldr w2, [x19, #RD_ID]
    bl act
    ldr w9, [x23, #RI_ID]
    str w9, [x0, #AC_A]
    ldr w9, [x23, #RI_FLAGS]
    tbz w9, #3, 7f
    mov x0, x19
    ldr w1, [x23, #RI_WAVE]
    bl _raid_drop_leader
7:  add x23, x23, #RI_SIZE
    add w24, w24, #1
    cmp w24, w22
    b.lo 5b
    ldr s1, [x19, #RD_HEALTH]
    fdiv s0, s8, s1
    CLAMP01
    str s0, [x19, #RD_BPROG]
9:  mov w0, w27
99: LEAVE

; ================================================================ what the game calls about one raid
FN _raid_join
    cbz w1, 1f
    ldr s2, [x0, #RD_HEALTH]
    fadd s2, s2, s0
    str s2, [x0, #RD_HEALTH]
1:  ldr s2, [x0, #RD_HEALTH]
    fdiv s0, s1, s2
    CLAMP01
    str s0, [x0, #RD_BPROG]
    ret
FN _raid_leave
    fneg s0, s0
    b _raid_join

FN _raid_odds
    ldr w9, [x0, #RD_OMEN]
    cmp w9, #5
    csel w9, w9, wzr, ls
    ADR x10, odds
    ldr s0, [x10, w9, uxtw #2]
    ret

; lead_at(RD*, w1 wave) -> x9 its entry or the end, w10 how many entries are left there. Leaf.
.macro LEADAT
    add x9, x0, #RD_LEAD
    ldr w10, [x0, #RD_NLEAD]
81: cbz w10, 82f
    ldr w11, [x9]
    cmp w11, w1
    b.eq 82f
    add x9, x9, #8
    sub w10, w10, #1
    b 81b
82:
.endm
FN _raid_set_leader
    LEADAT
    cbnz w10, 1f
    ldr w11, [x0, #RD_NLEAD]
    cmp w11, #RD_MAXLEAD
    b.hs 2f
    add w11, w11, #1
    str w11, [x0, #RD_NLEAD]
1:  stp w1, w2, [x9]
2:  ret
FN _raid_leader
    LEADAT
    mov w0, #0
    cbz w10, 1f
    ldr w0, [x9, #4]
1:  ret
FN _raid_drop_leader
    LEADAT
    cbz w10, 1f
    ldr w11, [x0, #RD_NLEAD]
    sub w11, w11, #1
    str w11, [x0, #RD_NLEAD]
    add x12, x0, #RD_LEAD
    ldr x13, [x12, w11, uxtw #3]
    str x13, [x9]
1:  ret

FN _raid_add_hero
    ENTER
    mov x19, x0
    ldp x20, x21, [x1]
    ldr x9, [x19, #RD_HEROES]
    ldp w22, w23, [x19, #RD_NHERO]
    mov w10, w22
1:  cbz w10, 2f
    ldp x11, x12, [x9], #16
    cmp x11, x20
    ccmp x12, x21, #0, eq
    b.eq 9f
    sub w10, w10, #1
    b 1b
2:  cmp w22, w23
    b.lo 3f
    add w23, w23, w23
    cmp w23, #4
    mov w9, #4
    csel w23, w23, w9, hi
    str w23, [x19, #RD_HCAP]
    ldr x0, [x19, #RD_HEROES]
    ubfiz x1, x23, #4, #32
    bl _realloc
    str x0, [x19, #RD_HEROES]
3:  ldr x9, [x19, #RD_HEROES]
    add x9, x9, w22, uxtw #4
    stp x20, x21, [x9]
    add w22, w22, #1
    str w22, [x19, #RD_NHERO]
9:  LEAVE

FN _raid_heroes
    mov w3, #16
    ldr w4, [x0, #RD_NHERO]
    ldr x0, [x0, #RD_HEROES]
; set_order(const i32 in[][4], out, w2 cap, w3 table, w4 n) -> w0 n: the order of a HashSet<UUID> whose table began with
; that size and doubles when it is more than three quarters full. Leaf.
set_order:
    lsl w9, w4, #2
1:  add w10, w3, w3, lsl #1
    cmp w9, w10
    b.ls 2f
    lsl w3, w3, #1
    b 1b
2:  sub w3, w3, #1                      ; mask
    mov w5, #0                          ; place
    mov w6, #0                          ; written
3:  mov w7, #0
    mov x8, x0
4:  cmp w7, w4
    b.hs 6f
    ldp w9, w10, [x8]
    ldp w11, w12, [x8, #8]
    eor w9, w9, w10                     ; UUID.hashCode, then HashMap.hash
    eor w11, w11, w12
    eor w9, w9, w11
    eor w9, w9, w9, lsr #16
    and w9, w9, w3
    cmp w9, w5
    b.ne 5f
    cmp w6, w2
    b.hs 7f
    ldr q0, [x8]
    str q0, [x1], #16
    add w6, w6, #1
5:  add x8, x8, #16
    add w7, w7, #1
    b 4b
6:  add w5, w5, #1
    cmp w5, w3
    b.ls 3b
7:  mov w0, w6
    ret

FN _raid_horn
    ldr d2, [x1]
    ldr d3, [x1, #8]
    ldr d4, [x1, #16]
    fsub d0, d0, d2
    fsub d1, d1, d4
    fmul d5, d0, d0
    fmul d6, d1, d1
    fadd d5, d5, d6
    fsqrt d5, d5
    mov x9, #0x4050000000000000         ; 64.0
    fmov d6, x9
    fcmp d5, d6
    b.le 1f
    cbnz w2, 1f
    mov w0, #0
    ret
1:  fcmp d5, #0.0
    b.eq 2f
    fmov d6, #13.0
    fdiv d5, d6, d5
    fmul d0, d5, d0
    fmul d1, d5, d1
    fadd d2, d2, d0
    fadd d4, d4, d1
2:  stp d2, d3, [x0]
    str d4, [x0, #16]
    mov w0, #1
    ret

FN _raid_center
    movi d0, #0
    movi d1, #0
    movi d2, #0
    ldp w9, w10, [x1]
    ldr w11, [x1, #8]
    scvtf d16, w9
    scvtf d17, w10
    scvtf d18, w11
    mov w8, #0
    mov x12, #0x40b0000000000000        ; 4096.0; within it neither side is more than 64
    fmov d19, x12
1:  cbz w3, 3f
    sub w3, w3, #1
    ldp w12, w13, [x2]
    ldr w14, [x2, #8]
    add x2, x2, #12
    scvtf d3, w12
    scvtf d4, w13
    scvtf d5, w14
    fsub d6, d3, d16
    fmul d6, d6, d6
    fsub d7, d4, d17
    fmul d7, d7, d7
    fadd d6, d6, d7
    fsub d7, d5, d18
    fmul d7, d7, d7
    fadd d6, d6, d7
    fcmp d6, d19
    b.gt 1b
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    add w8, w8, #1
    b 1b
3:  cbz w8, 4f
    ucvtf d6, w8
    fmov d7, #1.0
    fdiv d6, d7, d6
    fmul d0, d0, d6
    fmul d1, d1, d6
    fmul d2, d2, d6
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
4:  stp w9, w10, [x0]
    str w11, [x0, #8]
    ret

; ================================================================ raids.dat
.section __DATA,__const
.p2align 3
; {name, u32 offset in RD, u32 what: 0 int, 1 long, 2 float, 3 bool}
.macro RF key, off, kind
    .section __TEXT,__cstring,cstring_literals
Lk\@: .asciz "\key"
    .section __DATA,__const
    .quad Lk\@
    .long \off, \kind
.endm
fields:
    RF "started", RD_STARTED, 3
    RF "active", RD_ACTIVE, 3
    RF "ticks_active", RD_TICKS, 1
    RF "raid_omen_level", RD_OMEN, 0
    RF "groups_spawned", RD_GROUPS, 0
    RF "cooldown_ticks", RD_COOLDOWN, 0
    RF "post_raid_ticks", RD_POST, 0
    RF "total_health", RD_HEALTH, 2
    RF "group_count", RD_COUNT, 0
.set NFIELDS, 9
stats: .quad Ls0, Ls1, Ls2, Ls3
.section __TEXT,__cstring,cstring_literals
Ls0: .asciz "ongoing"
Ls1: .asciz "victory"
Ls2: .asciz "loss"
Ls3: .asciz "stopped"
.text

FN _raid_write
    ENTER
    mov x19, x0
    mov x20, x1
    CSTR x1, "next_id"
    ldrsw x2, [x20, #RR_NEXT]
    bl _nbtw_int
    mov x0, x19
    CSTR x1, "tick"
    ldrsw x2, [x20, #RR_TICK]
    bl _nbtw_int
    ldr w3, [x20, #RR_TSIZE]
    cbz w3, 9f
    mov x0, x19
    CSTR x1, "raids"
    mov w2, #TAG_COMPOUND
    bl _nbtw_list
    ldr w9, [x20, #RR_NULL]             ; the order of the entry set's stream: key 0, then the table upwards
    cbz w9, 1f
    mov w1, #0
    bl 5f
1:  mov w21, #0
2:  ldr w9, [x20, #RR_TN]
    cmp w21, w9
    b.hs 9f
    ldr x9, [x20, #RR_KEYS]
    ldr w1, [x9, w21, uxtw #2]
    add w21, w21, #1
    cbz w1, 2b
    bl 5f
    b 2b
5:  stp x29, x30, [sp, #-16]!
    mov x0, x20
    bl _raid_get
    mov x1, x0
    mov x0, x19
    bl rd_write
    ldp x29, x30, [sp], #16
    ret
9:  LEAVE

; rd_write(NW*, RD*): an element of the list
rd_write:
    ENTER
    mov x19, x0
    mov x20, x1
    CSTR x1, "id"
    ldrsw x2, [x20, #RD_ID]
    bl _nbtw_int
    ADR x21, fields
    mov w22, #NFIELDS
1:  ldr x1, [x21]
    ldp w9, w10, [x21, #8]
    add x9, x20, x9
    mov x0, x19
    cmp w10, #1
    b.eq 3f
    b.hi 2f
    ldrsw x2, [x9]
    bl _nbtw_int
    b 5f
2:  cmp w10, #3
    b.eq 4f
    ldr s0, [x9]
    bl _nbtw_float
    b 5f
3:  ldr x2, [x9]
    bl _nbtw_long
    b 5f
4:  ldr w2, [x9]
    bl _nbtw_byte
5:  add x21, x21, #16
    subs w22, w22, #1
    b.ne 1b
    ldr w9, [x20, #RD_STATUS]
    ADR x10, stats
    ldr x2, [x10, w9, uxtw #3]
    mov x0, x19
    CSTR x1, "status"
    bl _nbtw_string
    mov x0, x19
    CSTR x1, "center"
    add x2, x20, #RD_CENTER
    mov w3, #3
    bl _nbtw_ints
    ldr w23, [x20, #RD_NHERO]
    ubfiz x0, x23, #4, #32
    add x0, x0, #16
    bl _malloc
    mov x24, x0
    mov x1, x0
    mov x0, x20
    mov w2, w23
    bl _raid_heroes
    mov x0, x19
    CSTR x1, "heroes_of_the_village"
    cmp w23, #0
    mov w2, #TAG_INTS
    csel w2, w2, wzr, ne
    mov w3, w23
    bl _nbtw_list
    mov x25, x24
6:  cbz w23, 7f
    mov x0, x19
    mov x1, #0
    mov x2, x25
    mov w3, #4
    bl _nbtw_ints
    add x25, x25, #16
    sub w23, w23, #1
    b 6b
7:  mov x0, x24
    bl _free
    mov x0, x19
    bl _nbtw_end
    LEAVE

; number(const NV*, w1 what as in `fields`) -> w0 1, x1 the bits; or 0: not a number. Conversions as in Java.
number:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov w19, w1
    ldr w20, [x0, #NV_TYPE]
    cmp w20, #TAG_FLOAT
    b.eq 2f
    b.hi 3f
    cbz w20, 8f
    bl _nbtr_int
    mov x1, x0
    cmp w19, #2
    b.lo 7f
    b.eq 1f
    cmp x1, #0
    cset x1, ne
    b 7f
1:  scvtf s0, x1
    fmov w1, s0
    b 7f
2:  ldr x9, [x0, #NV_PTR]
    ldr w9, [x9]
    rev w9, w9
    fmov s0, w9
    mov w1, w9
    cmp w19, #2
    b.eq 7f
    fcvt d0, s0
    b 4f
3:  cmp w20, #TAG_DOUBLE
    b.ne 8f
    bl _nbtr_num
    fcvt s1, d0
    fmov w1, s1
    cmp w19, #2
    b.eq 7f
4:  cmp w19, #1
    b.lo 5f
    b.eq 6f
    fcmp d0, #0.0
    cset x1, ne
    b 7f
5:  fcvtzs w1, d0
    b 7f
6:  fcvtzs x1, d0
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ints(const NV*, i32 *out, w2 n) -> w0 1: getIntStream has at least n; the first n of them. A list with anything but
; numbers is none.
ints:
    ENTER NI_SIZE+NV_SIZE
    mov x19, x0
    mov x20, x1
    mov w21, w2
    ldr w9, [x19, #NV_TYPE]
    ldr w10, [x19, #NV_COUNT]
    ldr x11, [x19, #NV_PTR]
    cmp w9, #TAG_BYTES
    b.lo 8f
    cmp w9, #TAG_STRING
    b.eq 8f
    cmp w9, #TAG_COMPOUND
    b.eq 8f
    cmp w10, w21
    b.lo 8f
    cmp w9, #TAG_LIST
    b.eq 5f
1:  cbz w21, 7f
    sub w21, w21, #1
    cmp w9, #TAG_INTS
    b.eq 2f
    b.hi 3f
    ldrsb w12, [x11], #1
    b 4f
2:  ldr w12, [x11], #4
    rev w12, w12
    b 4f
3:  ldr x12, [x11], #8
    rev x12, x12
4:  str w12, [x20], #4
    b 1b
5:  mov x0, sp
    mov x1, x19
    bl _nbtr_iter
6:  mov x0, sp
    add x1, sp, #NI_SIZE
    bl _nbtr_next
    cbz w0, 7f
    add x0, sp, #NI_SIZE
    mov w1, #0
    bl number
    cbz w0, 8f
    cbz w21, 6b
    sub w21, w21, #1
    str w1, [x20], #4
    b 6b
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

.set R_NV, 0
.set R_IT, 48
.set R_ITEM, 80
.set R_SUB, 128
.set R_INTS, 176
.set R_SIZE, 192
; rd_read(const NV *compound, x1 seed) -> RD*, or 0: a field is missing or of the wrong kind
rd_read:
    ENTER R_SIZE
    mov x19, x0
    mov x20, x1
    mov x23, #0
    add x0, sp, #R_NV
    mov x1, x19
    CSTR x2, "center"
    bl _nbtr_get
    cbz w0, 9f
    add x0, sp, #R_NV
    add x1, sp, #R_INTS
    mov w2, #3
    bl ints
    cbz w0, 9f
    add x0, sp, #R_INTS
    mov w1, #0
    mov x2, x20
    bl rd_new
    mov x23, x0
    ADR x21, fields
    mov w22, #NFIELDS
1:  add x0, sp, #R_NV
    mov x1, x19
    ldr x2, [x21]
    bl _nbtr_get
    cbz w0, 8f
    add x0, sp, #R_NV
    ldr w1, [x21, #12]
    bl number
    cbz w0, 8f
    ldp w9, w10, [x21, #8]
    cmp w10, #1
    b.eq 2f
    str w1, [x23, x9]
    b 3f
2:  str x1, [x23, x9]
3:  add x21, x21, #16
    subs w22, w22, #1
    b.ne 1b
    add x0, sp, #R_NV
    mov x1, x19
    CSTR x2, "status"
    bl _nbtr_get
    cbz w0, 8f
    ADR x21, stats
    mov w22, #0
4:  add x0, sp, #R_NV
    ldr x1, [x21, w22, uxtw #3]
    bl _nbtr_is
    cbnz w0, 5f
    add w22, w22, #1
    cmp w22, #4
    b.lo 4b
    b 8f
5:  str w22, [x23, #RD_STATUS]
    fmov s0, #1.0
    str s0, [x23, #RD_BPROG]
    add x0, sp, #R_NV
    mov x1, x19
    CSTR x2, "heroes_of_the_village"
    bl _nbtr_get
    cmp w0, #TAG_BYTES                  ; any collection; numbers in it are no heroes
    b.eq 9f
    cmp w0, #TAG_INTS
    b.hs 9f
    cmp w0, #TAG_LIST
    b.ne 8f
    mov w24, #0                         ; good ones, repeated ones too
    add x0, sp, #R_IT
    add x1, sp, #R_NV
    bl _nbtr_iter
6:  add x0, sp, #R_IT
    add x1, sp, #R_ITEM
    bl _nbtr_next
    cbz w0, 7f
    add x0, sp, #R_ITEM
    add x1, sp, #R_INTS
    mov w2, #4
    bl ints
    cbz w0, 6b
    add w24, w24, #1
    mov x0, x23
    add x1, sp, #R_INTS
    bl _raid_add_hero
    b 6b
7:  ; Sets.newHashSet of the list, then addAll into the raid's own set
    ldr w22, [x23, #RD_NHERO]
    cbz w22, 9f
    cmp w24, #12
    mov w9, #12
    csel w9, w24, w9, hi
    lsl w9, w9, #2
    add w9, w9, #2
    mov w10, #3
    udiv w9, w9, w10
    mov w25, #1
71: cmp w25, w9
    b.hs 72f
    lsl w25, w25, #1
    b 71b
72: ubfiz x0, x22, #4, #32
    str w22, [x23, #RD_HCAP]
    bl _malloc
    mov x26, x0
    mov x1, x0
    ldr x0, [x23, #RD_HEROES]
    mov w2, w22
    mov w3, w25
    mov w4, w22
    bl set_order
    ldr x0, [x23, #RD_HEROES]
    str x26, [x23, #RD_HEROES]
    bl _free
    b 9f
8:  mov x0, x23
    bl rd_free
    mov x23, #0
9:  mov x0, x23
    LEAVE

FN _raid_read
    ENTER R_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x2
.irp k, 0, 1
    add x0, sp, #R_NV
    mov x1, x20
    .if \k
    CSTR x2, "tick"
    .else
    CSTR x2, "next_id"
    .endif
    bl _nbtr_get
    cbz w0, 9f
    add x0, sp, #R_NV
    mov w1, #0
    bl number
    cbz w0, 9f
    str w1, [sp, #R_INTS+4*\k]
.endr
    ldp w22, w23, [sp, #R_INTS]
    str w22, [x19, #RR_NEXT]
    str w23, [x19, #RR_TICK]
    str wzr, [x19, #RR_DIRTY]
    add x0, sp, #R_NV
    mov x1, x20
    CSTR x2, "raids"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 8f
    add x0, sp, #R_IT
    add x1, sp, #R_NV
    bl _nbtr_iter
1:  add x0, sp, #R_IT
    add x1, sp, #R_ITEM
    bl _nbtr_next
    cbz w0, 8f
    cmp w0, #TAG_COMPOUND
    b.ne 1b
    add x0, sp, #R_SUB
    add x1, sp, #R_ITEM
    CSTR x2, "id"
    bl _nbtr_get
    cbz w0, 1b
    add x0, sp, #R_SUB
    mov w1, #0
    bl number
    cbz w0, 1b
    mov w22, w1
    add x0, sp, #R_ITEM
    mov x1, x21
    bl rd_read
    cbz x0, 1b
    mov x1, x0
    add x21, x21, #1                    ; the next good one gets the next seed
    mov x0, x19
    mov w2, w22
    bl rr_put
    b 1b
8:  mov w0, #1
    b 99f
9:  mov w0, #0
99: LEAVE
