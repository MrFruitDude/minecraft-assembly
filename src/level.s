; The level: how blocks change, block entities, scheduled ticks, random ticks and block events.
; Raw storage is in world.s. Everything here runs on the main thread only.
;
; _lvl_hooks: 8-byte slots, each a function or 0. Modules fill their slots once at start.
;   0  set           same arguments as _lvl_set -> old state or -1. Owns neighbour and shape updates,
;                    onPlace, comparators and the update limit; stores with _lvl_raw_set.
;   1  block tick    (LVL*, x, y, z, w4 block), only if that block is still there
;   2  fluid tick    (LVL*, x, y, z, w4 fluid: 1 water, 2 lava), only if that fluid is still there
;   3  random tick   (LVL*, x, y, z, w4 state), for states with SF_RANDTICK
;   4  block event   (LVL*, x, y, z, w4 block, w5 a, w6 b) -> 1 if handled, only if that block is still there
;   5  new block entity (LVL*, x, y, z, w4 state) -> a BE from malloc, or 0 for none. BE_POS, BE_STATE,
;                    BE_LEVEL and BE_NEXT are filled here afterwards. Without the hook: an empty record.
;   6  block entity removed (BE*): frees what its type owns. The record itself is freed here.
;   7  sound         same arguments as _lvl_sound
;   8  level event   same arguments as _lvl_event
;   9  block changed (LVL*, x, y, z, w4 old, w5 new, w6 flags), after every raw write
;
; Scheduled ticks follow horizon-core/src/ticks/mod.rs (LevelTicks, LevelChunkTicks): one queue per chunk
; and kind, ordered by time, priority and sub-tick; one tick per type and position, the first wins; due
; chunks compete by priority and sub-tick of their first tick, not by time; ticks scheduled while a batch
; runs wait for a later one. Block and fluid ticks share the sub-tick counter.
.include "macros.inc"
.include "contract.inc"
.include "portal.inc"
.include "parity.inc"

.set MAX_TICKS, 65536           ; per kind and game tick (level/ticks.rs)
.globl _lvl_randomticks
.section __DATA,__data
.p2align 2
_lvl_randomticks: .long 3           ; the game rule random_tick_speed: random ticks of a section each tick
.text

; TK: one scheduled tick
.set TK_TIME, 0                 ; i64 game time
.set TK_KEY, 8                  ; u64: priority + 3 in the top 3 bits, then the sub-tick
.set TK_X, 16                   ; i32
.set TK_Y, 20
.set TK_Z, 24
.set TK_KIND, 28                ; block id, or 1 water, 2 lava
.set TK_SIZE, 32
; TQ: the ticks of one chunk, at CH_BTICKS or CH_FTICKS. Exists only while it has ticks.
.set TQ_N, 0                    ; u32
.set TQ_CAP, 4                  ; u32, the set has twice as many places
.set TQ_HEAP, 8                 ; TK[TQ_CAP], a binary heap
.set TQ_SET, 16                 ; u64[2*TQ_CAP], open addressing: position and kind of every tick, 0 = free
.set TQ_CHUNK, 24
.set TQ_ACT, 32                 ; u32 place in `active`
.set TQ_SIZE, 48
; BV: block event
.set BV_LVL, 0
.set BV_X, 8                    ; i32 x, y, z, block, a, b
.set BV_SIZE, 32

.set MAX_ACTIVE, 4*MAP_DIM*MAP_DIM

.globl _lvl_hooks, _lvl_handling_tick, _lvl_sim, _lvl_sim_more
.zerofill __DATA,__common,_lvl_hooks,10*8,3
.globl _lvl_data_fn
.zerofill __DATA,__common,_lvl_data_fn,8,3           ; fn(BE*) or 0: _lvl_be_changed was called for it. Guests of an open world (servechunk.s)
.zerofill __DATA,__common,_lvl_handling_tick,4,2    ; 1 from the scheduled ticks to the end of the block events
.zerofill __DATA,__common,_lvl_sim,16,3             ; i32 chunk x, z, radius: ticks run only there. Radius 0: everywhere, -1: nowhere.
                                                    ; Then u32 how many of _lvl_sim_more count as well: the guests of an open world
.globl _lvl_tkt
.zerofill __DATA,__common,_lvl_tkt,4,2             ; u32 how many tickets the level has (ticket.s): what is around them ticks as well
.zerofill __DATA,__common,_lvl_sim_more,8*12,3       ; i32 x, z, radius each, as for _gen_areas
.zerofill __DATA,__bss,active,2*MAX_ACTIVE*8,3      ; TQ*, per kind
.zerofill __DATA,__bss,active_n,8,3                 ; u32[2]
.zerofill __DATA,__bss,sub_tick,8,3
.zerofill __DATA,__bss,random_value,4,2
.zerofill __DATA,__bss,random_ready,4,2
; The batch that is running
.zerofill __DATA,__bss,batch,8,3                    ; TK[batch_cap]
.zerofill __DATA,__bss,batch_cap,4,2
.zerofill __DATA,__bss,batch_n,4,2
.zerofill __DATA,__bss,batch_at,4,2
.zerofill __DATA,__bss,batch_blocks,4,2             ; it is of block ticks
.zerofill __DATA,__bss,due,8,3                      ; {u64 key, TQ*}[MAX_ACTIVE], a heap by key
; Block events: a list with a start index
.zerofill __DATA,__bss,events,8,3
.zerofill __DATA,__bss,events_at,4,2
.zerofill __DATA,__bss,events_n,4,2
.zerofill __DATA,__bss,events_cap,4,2
.zerofill __DATA,__bss,tags_ready,4,2
.zerofill __DATA,__bss,tag_motion,4,2
.zerofill __DATA,__bss,tag_chests,4,2
.zerofill __DATA,__bss,tag_statues,4,2

.if TK_SIZE - 32 || BV_SIZE - 32 || ST_SIZE - 48
    .error "record sizes changed"
.endif

; x\r = hook \n
.macro HOOK r, n
    adrp x\r, _lvl_hooks@PAGE
    add x\r, x\r, _lvl_hooks@PAGEOFF
    ldr x\r, [x\r, #8*(\n)]
.endm
; w\r = u32 variable \v, address in x\t
.macro LDV r, v, t
    adrp x\t, \v@PAGE
    add x\t, x\t, \v@PAGEOFF
    ldr w\r, [x\t]
.endm

; ---------------------------------------------------------------- blocks

; _lvl_set(LVL*, w1 x, w2 y, w3 z, w4 state, w5 UPD_* flags) -> old state, or -1 if nothing was written
FN _lvl_set
    HOOK 16, 0
    cbz x16, _lvl_raw_set
    br x16

; _lvl_raw_set(same arguments) -> old state, or -1 if nothing was written: outside the level, chunk not
; loaded, or the same state. Block, heights, light and mesh marks, and the block entity. No neighbours.
FN _lvl_raw_set
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    bl _lvl_put
    mov w25, w0
    tbnz w0, #31, 9f
    cmp w0, w23
    b.eq 8f
    ; The block entity goes with its block, but stays when only properties change
    STATEREC 9, 25, 10
    STATEREC 11, 23, 10
    ldr w12, [x9, #ST_FLAGS]
    ldr w13, [x11, #ST_FLAGS]
    orr w14, w12, w13
    tbz w14, #7, 5f                 ; SF_BLOCKENT
    ldrh w27, [x9, #ST_BLOCK]
    ldrh w28, [x11, #ST_BLOCK]
    mov w26, w13
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _lvl_be
    cbz x0, 7f
    tbz w26, #7, 2f
    cmp w27, w28
    b.eq 1f
    str x0, [sp, #-16]!
    mov w0, w27
    mov w1, w28
    bl Lkeeps
    mov w9, w0
    ldr x0, [sp], #16
    cbz w9, 2f
1:  str w23, [x0, #BE_STATE]
    b 5f
2:  mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _lvl_be_remove
3:  tbz w26, #7, 5f
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w4, w23
    HOOK 16, 5
    cbz x16, 4f
    blr x16
    b 6f
4:  bl Lplain_be
6:  cbz x0, 5f
    stp w20, w21, [x0, #BE_POS]
    str w22, [x0, #BE_POS+8]
    str w23, [x0, #BE_STATE]
    mov x1, x0
    mov x0, x19
    bl _lvl_be_add
5:  HOOK 16, 9
    cbz x16, 9f
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w4, w25
    mov w5, w23
    mov w6, w24
    blr x16
    b 9f
    ; None here, but the chunk may keep one that nobody could read
7:  asr w1, w20, #4
    asr w2, w22, #4
    mov x0, x19
    bl _lvl_chunk
    str x0, [sp, #-16]!
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _chunk_kept
    mov x9, x0
    ldr x0, [sp], #16
    cbz x9, 3b
    cmp w27, w28
    b.eq 5b
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _chunk_unkeep
    b 3b
8:  mov w25, #-1
9:  mov w0, w25
    LEAVE

; Ltags: looks up the block tags once
Ltags:
    LDV 9, tags_ready, 10
    cbnz w9, 9f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.macro TAG v, name
    mov w0, #0
    CSTR x1, "\name"
    bl _tag_find
    ADR x9, \v
    str w0, [x9]
.endm
    TAG tag_motion, "minecraft:blocks_motion_in_heightmap"
    TAG tag_chests, "minecraft:copper_chests"
    TAG tag_statues, "minecraft:copper_golem_statues"
    ADR x9, tags_ready
    mov w10, #1
    str w10, [x9]
    ldp x29, x30, [sp], #16
9:  ret

; Lkeeps(w0 old block, w1 new block) -> 1 if the block entity stays although the block changed
; (horizon-world/src/level/update.rs, keeps_block_entity)
Lkeeps:
    ENTER
    mov w19, w0
    mov w20, w1
    bl Ltags
.irp v, tag_chests, tag_statues
    LDV 21, \v, 9
    mov w0, w21
    mov w1, w19
    bl _tag_has
    cbz w0, 1f
    mov w0, w21
    mov w1, w20
    bl _tag_has
    cbnz w0, 9f
1:
.endr
    mov w0, #0
9:  LEAVE

; _lvl_loaded(LVL*, w1 x, w2 z) -> 1 if the block column's chunk is there with its blocks
FN _lvl_loaded
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    asr w1, w1, #4
    asr w2, w2, #4
    bl _lvl_chunk
    cbz x0, 1f
    ldr w0, [x0, #CH_STATE]
    cmp w0, #CS_GENERATED
    cset w0, hs
1:  ldp x29, x30, [sp], #16
    ret

; _lvl_height(LVL*, w1 x, w2 z) -> y above the highest block that blocks motion or holds a fluid, the
; lowest y of the level if there is none or the chunk is missing. Vanilla's MOTION_BLOCKING
; (horizon-client-render/src/assets.rs: the tag blocks_motion_in_heightmap).
FN _lvl_height
    ENTER
    ldr w19, [x0, #LVL_MINY]
    and w20, w1, #15
    bfi w20, w2, #4, #4
    asr w1, w1, #4
    asr w2, w2, #4
    bl _lvl_chunk
    mov w21, w19
    cbz x0, 9f
    ldr w21, [x0, #CH_MAXY]
    add x22, x0, #CH_BLOCKS
    add x22, x22, x20, lsl #1
    sub w9, w21, w19
    add x22, x22, x9, lsl #9       ; the cell at y = w21
    bl Ltags
    LDV 23, tag_motion, 9
1:  cmp w21, w19
    b.le 9f
    sub x22, x22, #512
    ldrh w9, [x22]
    cbz w9, 2f
    STATEREC 10, 9, 11
    ldrb w11, [x10, #ST_FLUID]
    cbnz w11, 9f
    ldrh w1, [x10, #ST_BLOCK]
    mov w0, w23
    bl _tag_has
    cbnz w0, 9f
2:  sub w21, w21, #1
    b 1b
9:  mov w0, w21
    LEAVE

; ---------------------------------------------------------------- block entities

; _lvl_be(LVL*, w1 x, w2 y, w3 z) -> BE* or NULL
FN _lvl_be
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    asr w1, w1, #4
    asr w2, w3, #4
    bl _lvl_chunk
    cbz x0, 9f
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    ldr x0, [x0, #CH_BE]
1:  cbz x0, 9f
    ldp w4, w5, [x0, #BE_POS]
    ldr w6, [x0, #BE_POS+8]
    cmp w4, w1
    ccmp w5, w2, #0, eq
    ccmp w6, w3, #0, eq
    b.eq 9f
    ldr x0, [x0, #BE_NEXT]
    b 1b
9:  ldp x29, x30, [sp], #32
    ret

; Lplain_be(ignored) -> an empty BE
Lplain_be:
    mov x0, #BE_ITEMS
    b _rt_alloc

; _lvl_be_add(LVL*, BE* with BE_POS and BE_STATE) -> 1, or 0 when its chunk is not loaded (the caller
; keeps it). Replaces one that is already there. The record then belongs to the level.
FN _lvl_be_add
    ENTER
    mov x19, x0
    mov x20, x1
    str x19, [x20, #BE_LEVEL]
    ldp w1, w2, [x20, #BE_POS]
    ldr w3, [x20, #BE_POS+8]
    bl _lvl_be_remove
    mov x0, x19
    ldr w1, [x20, #BE_POS]
    ldr w2, [x20, #BE_POS+8]
    asr w1, w1, #4
    asr w2, w2, #4
    bl _lvl_chunk
    cbz x0, 9f
    mov x21, x0
    CH_TOUCH 0, 9
    ldp w1, w2, [x20, #BE_POS]
    ldr w3, [x20, #BE_POS+8]
    bl _chunk_unkeep
    add x9, x21, #CH_BE             ; at the end, so that a save and a load keep the order
1:  ldr x10, [x9]
    cbz x10, 2f
    add x9, x10, #BE_NEXT
    b 1b
2:  str x20, [x9]
    str xzr, [x20, #BE_NEXT]
    bl Lset_drop
    mov w0, #1
9:  LEAVE

; _lvl_be_changed(BE*): its contents changed, so its chunk has to be saved. Cheap: may be called every tick.
FN _lvl_be_changed
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _lvl_data_fn
    ldr x9, [x9]
    cbz x9, 2f
    str x0, [sp, #-16]!
    blr x9
    ldr x0, [sp], #16
2:
    ldr w9, [x0, #BE_FLAGS]
    orr w9, w9, #1
    str w9, [x0, #BE_FLAGS]
    ldr w1, [x0, #BE_POS]
    ldr w2, [x0, #BE_POS+8]
    ldr x0, [x0, #BE_LEVEL]
    cbz x0, 1f
    asr w1, w1, #4
    asr w2, w2, #4
    bl _lvl_chunk
    cbz x0, 1f
    CH_TOUCH 0, 9
1:  ldp x29, x30, [sp], #16
    ret

; _lvl_be_remove(LVL*, w1 x, w2 y, w3 z): takes the block entity there out and frees it
FN _lvl_be_remove
    ENTER
    mov x19, x0
    asr w20, w1, #4
    asr w21, w3, #4
    bl _lvl_be
    cbz x0, 9f
    mov x22, x0
    mov x0, x19
    mov w1, w20
    mov w2, w21
    bl _lvl_chunk
    CH_TOUCH 0, 9
    add x9, x0, #CH_BE
1:  ldr x10, [x9]
    cmp x10, x22
    b.eq 2f
    add x9, x10, #BE_NEXT
    b 1b
2:  ldr x10, [x22, #BE_NEXT]
    str x10, [x9]
    mov x0, x22
    bl Lfree_be
9:  LEAVE

; Lfree_be(BE*, already out of its list)
Lfree_be:
    HOOK 16, 6
    cbz x16, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    blr x16
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
1:  b _free

; Lset_drop: from now on freed chunks come through Ldrop. Leaf, keeps x0-x8.
Lset_drop:
    ADR x9, Ldrop
    ADR x10, _chunk_drop_fn
    str x9, [x10]
    ret

; Ldrop(chunk): frees its block entities and scheduled ticks. world.s calls it before the chunk goes.
Ldrop:
    ENTER
    mov x19, x0
    ldr x20, [x19, #CH_BE]
    str xzr, [x19, #CH_BE]
1:  cbz x20, 2f
    mov x0, x20
    ldr x20, [x20, #BE_NEXT]
    bl Lfree_be
    b 1b
2:  ldr x0, [x19, #CH_BTICKS]
    mov w1, #0
    bl Lqueue_free
    ldr x0, [x19, #CH_FTICKS]
    mov w1, #1
    bl Lqueue_free
    LEAVE

; ---------------------------------------------------------------- tick queues

; x\r = key of position and kind in the set: never 0. From w\x, w\y, w\z, w\k.
.macro POSKEY r, x, y, z, k
    and w\r, w\x, #15
    bfi w\r, w\z, #4, #4
    bfi w\r, w\y, #8, #12
    orr x\r, x\r, x\k, lsl #20
    orr x\r, x\r, #(1 << 63)
.endm
; x\r = place of key x\k in a set with mask w\m
.macro PLACE r, k, m
    MOV64 x\r, 0x9e3779b97f4a7c15
    mul x\r, x\r, x\k
    lsr x\r, x\r, #32
    and w\r, w\r, w\m
.endm

; Lset_find(x0 TQ, x1 key) -> x0 its place in the set, or the free one where it belongs; w1 = 1 if found.
; Leaf, clobbers x2-x4.
Lset_find:
    ldr w3, [x0, #TQ_CAP]
    lsl w3, w3, #1
    sub w3, w3, #1
    ldr x0, [x0, #TQ_SET]
    PLACE 2, 1, 3
1:  ldr x4, [x0, x2, lsl #3]
    cbz x4, 2f
    cmp x4, x1
    b.eq 3f
    add w2, w2, #1
    and w2, w2, w3
    b 1b
2:  add x0, x0, x2, lsl #3
    mov w1, #0
    ret
3:  add x0, x0, x2, lsl #3
    mov w1, #1
    ret

; Lset_del(x0 TQ, x1 key): takes the key out and closes the gap. Leaf, clobbers x2-x8.
Lset_del:
    mov x8, x30
    mov x7, x0
    bl Lset_find
    mov x30, x8
    cbz w1, 9f
    ldr w3, [x7, #TQ_CAP]
    lsl w3, w3, #1
    sub w3, w3, #1
    ldr x7, [x7, #TQ_SET]
    sub x5, x0, x7
    lsr x5, x5, #3                  ; w5 = the gap
    mov w6, w5
1:  add w6, w6, #1
    and w6, w6, w3
    ldr x4, [x7, x6, lsl #3]
    cbz x4, 2f
    PLACE 2, 4, 3                   ; may it move back into the gap?
    sub w2, w6, w2
    and w2, w2, w3
    sub w1, w6, w5
    and w1, w1, w3
    cmp w2, w1
    b.lo 1b
    str x4, [x7, x5, lsl #3]
    mov w5, w6
    b 1b
2:  str xzr, [x7, x5, lsl #3]
9:  ret

; Flags lo if the tick at x\a comes before the one at x\b. Clobbers x\t, x\u.
.macro TK_CMP a, b, t, u
    ldr x\t, [x\a, #TK_TIME]
    ldr x\u, [x\b, #TK_TIME]
    eor x\t, x\t, #(1 << 63)        ; signed order as unsigned
    eor x\u, x\u, #(1 << 63)
    cmp x\t, x\u
    b.ne 99f
    ldr x\t, [x\a, #TK_KEY]
    ldr x\u, [x\b, #TK_KEY]
    cmp x\t, x\u
99:
.endm

; Lpush(x0 TQ with room, x1 TK* not in the heap). Leaf, clobbers x2-x9, v0, v1.
Lpush:
    ldr w2, [x0, #TQ_N]
    add w3, w2, #1
    str w3, [x0, #TQ_N]
    ldr x3, [x0, #TQ_HEAP]
1:  cbz w2, 2f
    sub w4, w2, #1
    lsr w4, w4, #1
    add x5, x3, x4, lsl #5          ; parent
    TK_CMP 1, 5, 6, 7
    b.hs 2f
    ldp q0, q1, [x5]
    add x5, x3, x2, lsl #5
    stp q0, q1, [x5]
    mov w2, w4
    b 1b
2:  add x5, x3, x2, lsl #5
    ldp q0, q1, [x1]
    stp q0, q1, [x5]
    ret

; Lpop(x0 TQ, not empty, x1 TK *out): the first tick, also out of the set. Leaf, clobbers x2-x12, v0, v1.
Lpop:
    ldr w2, [x0, #TQ_N]
    sub w2, w2, #1                  ; w2 = ticks left
    str w2, [x0, #TQ_N]
    ldr x3, [x0, #TQ_HEAP]
    ldp q0, q1, [x3]
    stp q0, q1, [x1]
    add x10, x3, x2, lsl #5         ; the last one looks for its place from the top
    mov w4, #0
1:  lsl w5, w4, #1
    add w5, w5, #1                  ; left child
    cmp w5, w2
    b.hs 3f
    add x6, x3, x5, lsl #5
    add w7, w5, #1
    cmp w7, w2
    b.hs 2f
    add x7, x3, x7, lsl #5
    TK_CMP 7, 6, 8, 9
    b.hs 2f
    mov x6, x7
    add w5, w5, #1
2:  TK_CMP 6, 10, 8, 9
    b.hs 3f
    ldp q0, q1, [x6]
    add x7, x3, x4, lsl #5
    stp q0, q1, [x7]
    mov w4, w5
    b 1b
3:  ldp q0, q1, [x10]
    add x7, x3, x4, lsl #5
    stp q0, q1, [x7]
    ldp w9, w10, [x1, #TK_X]
    ldp w11, w12, [x1, #TK_Z]
    POSKEY 1, 9, 10, 11, 12
    b Lset_del

; Lqueue_free(TQ or 0, w1 kind 0 blocks, 1 fluids): takes it out of its chunk and of `active`
Lqueue_free:
    cbz x0, 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldr x9, [x0, #TQ_CHUNK]
    add x9, x9, #CH_BTICKS
    str xzr, [x9, w1, uxtw #3]
    ADR x10, active_n
    add x10, x10, w1, uxtw #2
    ldr w11, [x10]
    sub w11, w11, #1
    str w11, [x10]
    ADR x12, active
    MOV32 w13, MAX_ACTIVE*8
    umaddl x12, w1, w13, x12
    ldr x13, [x12, w11, uxtw #3]    ; the last one takes its place
    ldr w14, [x0, #TQ_ACT]
    str x13, [x12, w14, uxtw #3]
    str w14, [x13, #TQ_ACT]
    ldr x0, [x0, #TQ_HEAP]
    bl _free
    ldr x9, [sp, #16]
    ldr x0, [x9, #TQ_SET]
    bl _free
    ldr x0, [sp, #16]
    bl _free
    ldp x29, x30, [sp], #32
9:  ret

; Lqueue_room(chunk, w1 kind) -> TQ of the chunk with room for one more
Lqueue_room:
    ENTER
    mov x19, x0
    mov w20, w1
    add x9, x19, #CH_BTICKS
    ldr x21, [x9, w20, uxtw #3]
    cbnz x21, 1f
    bl Lset_drop
    mov x0, #TQ_SIZE
    bl _rt_alloc
    mov x21, x0
    str x19, [x21, #TQ_CHUNK]
    ADR x10, active_n
    add x10, x10, w20, uxtw #2
    ldr w11, [x10]
    MOV32 w12, MAX_ACTIVE
    cmp w11, w12
    b.hs 8f
    add w12, w11, #1
    str w12, [x10]
    str w11, [x21, #TQ_ACT]
    ADR x12, active
    MOV32 w13, MAX_ACTIVE*8
    umaddl x12, w20, w13, x12
    str x21, [x12, w11, uxtw #3]
    add x9, x19, #CH_BTICKS
    str x21, [x9, w20, uxtw #3]
1:  ldp w22, w23, [x21]             ; TQ_N, TQ_CAP
    cmp w22, w23
    b.lo 7f
    lsl w23, w23, #1
    mov w9, #8
    cmp w23, w9
    csel w23, w23, w9, hi
    ; A bigger heap and a new set
    ldr x0, [x21, #TQ_HEAP]
    lsl x1, x23, #5
    bl _realloc
    cbz x0, 8f
    str x0, [x21, #TQ_HEAP]
    mov x24, x0
    ldr x0, [x21, #TQ_SET]
    bl _free
    lsl x0, x23, #4
    bl _rt_alloc
    str x0, [x21, #TQ_SET]
    str w23, [x21, #TQ_CAP]
2:  cbz w22, 7f
    ldp w9, w10, [x24, #TK_X]
    ldp w11, w12, [x24, #TK_Z]
    POSKEY 1, 9, 10, 11, 12
    mov x25, x1
    mov x0, x21
    bl Lset_find
    str x25, [x0]
    add x24, x24, #TK_SIZE
    sub w22, w22, #1
    b 2b
7:  mov x0, x21
    LEAVE
8:  CSTR x0, "no room for scheduled ticks"
    bl _rt_panic

; ---------------------------------------------------------------- scheduling

; _lvl_schedule(LVL*, w1 x, w2 y, w3 z, w4 block, w5 delay): a block tick after `delay` game ticks
FN _lvl_schedule
    mov w6, #0
; _lvl_schedule_pri(..., w6 priority -3..3)
FN _lvl_schedule_pri
    mov w7, #0
    b Lschedule
; _lvl_schedule_fluid(LVL*, w1 x, w2 y, w3 z, w4 fluid: 1 water, 2 lava, w5 delay)
FN _lvl_schedule_fluid
    mov w6, #0
    mov w7, #1
; _lvl_schedule_any(LVL*, w1 x, w2 y, w3 z, w4 block or fluid, w5 delay, w6 priority, w7 1 for a fluid)
; Dropped without a chunk, and when the same type is already waiting at this position
FN _lvl_schedule_any
Lschedule:
    ENTER TK_SIZE
    mov w22, w7
    stp w1, w2, [sp, #TK_X]
    stp w3, w4, [sp, #TK_Z]
    ldr x9, [x0, #LVL_TIME]
    add x9, x9, w5, sxtw
    mov w10, #-3
    cmp w6, w10
    csel w6, w6, w10, gt
    mov w10, #3
    cmp w6, w10
    csel w6, w6, w10, lt
    add w6, w6, #3
    ADR x10, sub_tick
    ldr x11, [x10]
    add x12, x11, #1
    str x12, [x10]
    orr x11, x11, x6, lsl #61
    stp x9, x11, [sp, #TK_TIME]
    POSKEY 23, 1, 2, 3, 4
    asr w1, w1, #4
    asr w2, w3, #4
    bl _lvl_chunk
    cbz x0, 9f
    mov w1, w22
    bl Lqueue_room
    mov x20, x0
    mov x1, x23
    bl Lset_find
    cbnz w1, 9f
    str x23, [x0]
    ldr x9, [x20, #TQ_CHUNK]
    CH_TOUCH 9, 10
    mov x0, x20
    mov x1, sp
    bl Lpush
9:  LEAVE

; _lvl_ticks(const chunk*, w1 0 block or 1 fluid ticks, u32 *n) -> malloc'd TICK records of the waiting
; ticks, oldest first, or NULL when n is 0. For saving: they keep their order when they are scheduled again.
.if TICK_SIZE - 24
    .error "TICK_SIZE changed"
.endif
FN _lvl_ticks
    ENTER
    mov x19, x2
    str wzr, [x19]
    add x9, x0, #CH_BTICKS
    ldr x20, [x9, w1, uxtw #3]
    ldr x21, [x0, #CH_LVL]
    mov x22, #0
    cbz x20, 9f
    ldr w23, [x20, #TQ_N]
    cbz w23, 9f
    str w23, [x19]
    lsl x0, x23, #5
    bl _rt_alloc
    mov x22, x0
    ldr x1, [x20, #TQ_HEAP]
    lsl x2, x23, #5
    bl _memcpy
    mov x0, x22
    mov x1, x23
    mov x2, #TK_SIZE
    ADR x3, Lolder
    bl _qsort
    ; In place: the records are shorter
    ldr x21, [x21, #LVL_TIME]
    mov x9, x22
    mov x10, x22
1:  ldp x11, x12, [x10]             ; TK_TIME, TK_KEY
    ldp w13, w14, [x10, #TK_X]
    ldp w15, w16, [x10, #TK_Z]
    add x10, x10, #TK_SIZE
    sub x11, x11, x21
    sxtw x17, w11
    cmp x17, x11
    csel w11, w11, wzr, eq          ; out of range: at once
    lsr x12, x12, #61
    sub w12, w12, #3
    stp w13, w14, [x9, #TICK_X]
    stp w15, w16, [x9, #TICK_Z]
    stp w11, w12, [x9, #TICK_DELAY]
    add x9, x9, #TICK_SIZE
    subs w23, w23, #1
    b.ne 1b
9:  mov x0, x22
    LEAVE
; For qsort: by sub-tick
    .p2align 2
Lolder:
    ldr x0, [x0, #TK_KEY]
    ldr x1, [x1, #TK_KEY]
    lsl x0, x0, #3
    lsl x1, x1, #3
    cmp x0, x1
    cset w0, hi
    csinv w0, w0, wzr, hs
    ret

; _lvl_has_tick(LVL*, w1 x, w2 y, w3 z, w4 block) -> 1 if a block tick of this type waits there
FN _lvl_has_tick
    mov w5, #0
    b Lhas
; _lvl_has_fluid_tick(LVL*, w1 x, w2 y, w3 z, w4 fluid) -> 1 or 0
FN _lvl_has_fluid_tick
    mov w5, #1
Lhas:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    POSKEY 6, 1, 2, 3, 4
    str x6, [sp, #16]
    str w5, [sp, #24]
    asr w1, w1, #4
    asr w2, w3, #4
    bl _lvl_chunk
    cbz x0, 9f
    ldr w5, [sp, #24]
    add x0, x0, #CH_BTICKS
    ldr x0, [x0, w5, uxtw #3]
    cbz x0, 9f
    ldr x1, [sp, #16]
    bl Lset_find
    mov w0, w1
9:  ldp x29, x30, [sp], #32
    ret

; _lvl_will_tick(LVL*, w1 x, w2 y, w3 z, w4 block) -> 1 if such a block tick is in the running batch and
; has not run yet. Leaf.
FN _lvl_will_tick
    LDV 9, batch_blocks, 10
    cbz w9, 8f
    LDV 9, batch_at, 10
    LDV 11, batch_n, 10
    ADR x10, batch
    ldr x10, [x10]
    add x9, x10, x9, lsl #5
    add x10, x10, x11, lsl #5
1:  cmp x9, x10
    b.hs 8f
    ldp w11, w12, [x9, #TK_X]
    ldp w13, w14, [x9, #TK_Z]
    add x9, x9, #TK_SIZE
    cmp w11, w1
    ccmp w12, w2, #0, eq
    ccmp w13, w3, #0, eq
    ccmp w14, w4, #0, eq
    b.ne 1b
    mov w0, #1
    ret
8:  mov w0, #0
    ret

; ---------------------------------------------------------------- running

; Lticking(LVL*, chunk, w2 TKL_*) -> 1 if ticks run in this chunk: within _lvl_sim, or a ticket gives it that level or a better one, and all
; neighbours are loaded. Keeps everything but x0-x18.
Lticking:
    ENTER
    mov x19, x0
    ldp w20, w21, [x1, #CH_X]
    ADR x9, _lvl_sim
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    cbz w12, 1f
    subs w10, w20, w10
    cneg w10, w10, mi
    subs w11, w21, w11
    cneg w11, w11, mi
    cmp w10, w12
    ccmp w11, w12, #0, le
    b.le 1f
    ldr w13, [x9, #12]
    ADR x9, _lvl_sim_more
3:  cbz w13, 11f
    ldp w10, w11, [x9], #8
    ldr w12, [x9], #4
    sub w13, w13, #1
    subs w10, w20, w10
    cneg w10, w10, mi
    subs w11, w21, w11
    cneg w11, w11, mi
    cmp w10, w12
    ccmp w11, w12, #0, le
    b.gt 3b
    b 1f
11: ADR x9, _lvl_tkt
    ldr w9, [x9]
    cbz w9, 8f
    mov w22, w2
    mov w1, w20
    mov w2, w21
    GOT x16, _tkt_reach
    blr x16
    cmp w0, w22
    b.hi 8f
1:  mov w22, #0
2:  mov w9, #3
    udiv w10, w22, w9
    msub w11, w10, w9, w22
    add w1, w20, w11
    sub w1, w1, #1
    add w2, w21, w10
    sub w2, w2, #1
    mov x0, x19
    bl _lvl_chunk
    cbz x0, 9f
    ldr w9, [x0, #CH_STATE]
    mov w0, #0
    cmp w9, #CS_GENERATED
    b.lo 9f
    add w22, w22, #1
    cmp w22, #9
    b.ne 2b
    mov w0, #1
9:  LEAVE
8:  mov w0, #0
    LEAVE

; Lcollect(LVL*, w1 kind): moves the due ticks into `batch` in the order they run
Lcollect:
    ENTER TK_SIZE
    mov x19, x0
    mov w20, w1
    ADR x9, batch_at
    str wzr, [x9]
    ADR x9, batch_n
    str wzr, [x9]
    ADR x9, active_n
    ldr w21, [x9, w20, uxtw #2]
    cbz w21, 9f
    ADR x9, due
    ldr x22, [x9]
    cbnz x22, 1f
    MOV32 x0, MAX_ACTIVE*16
    bl _rt_alloc
    mov x22, x0
    ADR x9, due
    str x22, [x9]
1:  mov w23, #0                     ; w23 = due chunks, a heap by the key of their first tick
    ldr x24, [x19, #LVL_TIME]
    ADR x25, active
    MOV32 w9, MAX_ACTIVE*8
    umaddl x25, w20, w9, x25
2:  ldr x26, [x25], #8
    ldr x9, [x26, #TQ_HEAP]
    ldr w10, [x26, #TQ_N]
    cbz w10, 3f
    ldp x10, x27, [x9]              ; TK_TIME, TK_KEY
    cmp x10, x24
    b.gt 3f
    ldr x1, [x26, #TQ_CHUNK]
    ldr x9, [x1, #CH_LVL]
    cmp x9, x19
    b.ne 3f
    mov x0, x19
    mov w2, #TKL_BLOCK
    bl Lticking
    cbz w0, 3f
    mov x0, x27
    mov x1, x26
    bl Ldue_push
3:  subs w21, w21, #1
    b.ne 2b

4:  cbz w23, 9f
    ; Take the best chunk out
    ldr x26, [x22, #8]
    bl Ldue_pop
5:  bl Lbatch_room
    cbz x0, 9f
    ldr x9, [x26, #TQ_CHUNK]
    CH_TOUCH 9, 10
    mov x1, x0
    mov x0, x26
    bl Lpop
    ldr w9, [x26, #TQ_N]
    cbnz w9, 6f
    mov x0, x26
    mov w1, w20
    bl Lqueue_free
    b 4b
6:  ldr x9, [x26, #TQ_HEAP]
    ldp x10, x11, [x9]
    cmp x10, x24
    b.gt 4b                         ; not due yet
    cbz w23, 5b
    ldr x12, [x22]
    cmp x11, x12                    ; goes on while it is not behind the best other chunk
    b.ls 5b
    mov x0, x11
    mov x1, x26
    bl Ldue_push
    b 4b
9:  LEAVE

; Ldue_push(x0 key, x1 TQ), Ldue_pop: the heap at x22 with w23 entries. Clobber x2-x9 (pop: x0-x9).
Ldue_push:
    mov w2, w23
    add w23, w23, #1
1:  cbz w2, 2f
    sub w3, w2, #1
    lsr w3, w3, #1
    add x4, x22, x3, lsl #4
    ldp x5, x6, [x4]
    cmp x0, x5
    b.hs 2f
    add x4, x22, x2, lsl #4
    stp x5, x6, [x4]
    mov w2, w3
    b 1b
2:  add x4, x22, x2, lsl #4
    stp x0, x1, [x4]
    ret
Ldue_pop:
    sub w23, w23, #1
    add x9, x22, x23, lsl #4
    ldp x0, x1, [x9]                ; the last one looks for its place from the top
    mov w2, #0
1:  lsl w3, w2, #1
    add w3, w3, #1
    cmp w3, w23
    b.hs 3f
    add x4, x22, x3, lsl #4
    ldr x5, [x4]
    add w6, w3, #1
    cmp w6, w23
    b.hs 2f
    add x7, x22, x6, lsl #4
    ldr x8, [x7]
    cmp x8, x5
    b.hs 2f
    mov x5, x8
    mov x4, x7
    mov w3, w6
2:  cmp x5, x0
    b.hs 3f
    ldr x6, [x4, #8]
    add x7, x22, x2, lsl #4
    stp x5, x6, [x7]
    mov w2, w3
    b 1b
3:  add x7, x22, x2, lsl #4
    stp x0, x1, [x7]
    ret

; Lbatch_room -> x0 place for one more tick at the end of the batch, counted already; 0 when it is full
Lbatch_room:
    LDV 9, batch_n, 10
    MOV32 w11, MAX_TICKS
    cmp w9, w11
    b.hs 8f
    add w12, w9, #1
    str w12, [x10]
    LDV 11, batch_cap, 12
    ADR x13, batch
    ldr x0, [x13]
    cmp w9, w11
    b.lo 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w9, [sp, #16]
    lsl w11, w11, #1
    mov w14, #256
    cmp w11, w14
    csel w11, w11, w14, hi
    str w11, [x12]
    lsl x1, x11, #5
    bl _realloc
    cbz x0, 9f
    ADR x13, batch
    str x0, [x13]
    ldr w9, [sp, #16]
    ldp x29, x30, [sp], #32
1:  add x0, x0, x9, lsl #5
    ret
8:  mov x0, #0
    ret
9:  CSTR x0, "no room for scheduled ticks"
    bl _rt_panic

; Lrun_ticks(LVL*, w1 kind): one batch
Lrun_ticks:
    ENTER
    mov x19, x0
    mov w20, w1
    bl Lcollect
    ADR x9, batch_blocks
    eor w10, w20, #1
    str w10, [x9]
1:  LDV 9, batch_at, 21
    LDV 10, batch_n, 11
    cmp w9, w10
    b.hs 9f
    add w10, w9, #1                 ; a tick that runs is no longer waiting
    str w10, [x21]
    ADR x10, batch
    ldr x10, [x10]
    add x10, x10, x9, lsl #5
    ldp w22, w23, [x10, #TK_X]
    ldp w24, w25, [x10, #TK_Z]
    mov x0, x19
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl _lvl_get
    STATEREC 9, 0, 10
    ldrh w10, [x9, #ST_BLOCK]
    ldrb w11, [x9, #ST_FLUID]
    cmp w20, #0
    csel w10, w10, w11, eq
    cmp w10, w25
    b.ne 1b
    ADR x9, _lvl_hooks+8
    ldr x16, [x9, w20, uxtw #3]
    cbz x16, 1b
    mov x0, x19
    mov w1, w22
    mov w2, w23
    mov w3, w24
    mov w4, w25
    blr x16
    b 1b
9:  ADR x9, batch_blocks
    str wzr, [x9]
    LEAVE

.comm _lvl_chunk_fn,8,3             ; fn(LVL*, chunk*, w2 _lvl_randomticks) for every chunk that ticks (weather.s)
; _lvl_random_pos() -> w0 the next random place in a chunk (Level.getBlockRandomPos): x in bits 0-3, z in 8-11, y in 16-19
FN _lvl_random_pos
    LDV 9, random_ready, 10
    cbnz w9, 1f
    mov w9, #1
    str w9, [x10]
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, random_value
    mov x1, #4
    bl _arc4random_buf
    ldp x29, x30, [sp], #16
1:  LDV 9, random_value, 11
    add w9, w9, w9, lsl #1
    MOV32 w10, 1013904223
    add w9, w9, w10
    str w9, [x11]
    asr w0, w9, #2
    ret

; Lrandom_ticks(LVL*): _lvl_randomticks random blocks of every section with blocks. Positions as in
; horizon-world/src/level/ticks.rs, block_random_pos.
Lrandom_ticks:
    HOOK 9, 3
    cbz x9, 1f
    LDV 9, _lvl_randomticks, 10
    cmp w9, #0
    b.le 1f
    ENTER
    mov x19, x0
    mov w25, w9
    ldr x20, [x19, #LVL_CHUNKS]
    mov w21, #MAP_DIM*MAP_DIM
3:  ldr x22, [x20], #8
32: cbz x22, 8f
    ldr w9, [x22, #CH_STATE]
    cmp w9, #CS_GENERATED
    b.lo 7f
    mov x0, x19
    mov x1, x22
    mov w2, #TKL_ENTITY
    bl Lticking
    cbz w0, 7f
    ADR x9, _lvl_chunk_fn           ; the weather, before the sections
    ldr x9, [x9]
    cbz x9, 31f
    mov x0, x19
    mov x1, x22
    mov w2, w25
    blr x9
31: ldp w27, w28, [x22, #CH_X]
    lsl w27, w27, #4
    lsl w28, w28, #4
    ldr w23, [x19, #LVL_MINY]       ; w23 = bottom of the section
4:  ldr w9, [x22, #CH_MAXY]         ; a tick may have changed it
    cmp w23, w9
    b.ge 7f
    mov w24, w25
5:  bl _lvl_random_pos
    mov w9, w0
    and w1, w9, #15                 ; x
    ubfx w2, w9, #16, #4            ; y
    ubfx w3, w9, #8, #4             ; z
    ldr w10, [x19, #LVL_MINY]
    sub w10, w23, w10
    add w10, w10, w2
    lsl w10, w10, #8
    orr w10, w10, w3, lsl #4
    orr w10, w10, w1
    add x11, x22, #CH_BLOCKS
    ldrh w4, [x11, w10, uxtw #1]
    cbz w4, 6f
    STATEREC 11, 4, 12
    ldr w12, [x11, #ST_FLAGS]
    tbz w12, #6, 6f                 ; SF_RANDTICK
    HOOK 16, 3
    cbz x16, 6f
    add w1, w1, w27
    add w2, w2, w23
    add w3, w3, w28
    mov x0, x19
    blr x16
6:  subs w24, w24, #1
    b.ne 5b
    add w23, w23, #16
    b 4b
7:  ldr x22, [x22, #CH_CHAIN]
    b 32b
8:  subs w21, w21, #1
    b.ne 3b
    LEAVE
1:  ret

; ---------------------------------------------------------------- block events

; _lvl_block_event(LVL*, w1 x, w2 y, w3 z, w4 block, w5 a, w6 b): runs after this tick's ticks. One that
; is already waiting with the same values is not added again.
FN _lvl_block_event
    ENTER BV_SIZE
    str x0, [sp]
    stp w1, w2, [sp, #BV_X]
    stp w3, w4, [sp, #BV_X+8]
    stp w5, w6, [sp, #BV_X+16]
    LDV 9, events_at, 10
    LDV 11, events_n, 19
    ADR x20, events
    ldr x0, [x20]
    ldp q0, q1, [sp]
1:  cmp w9, w11
    b.hs 2f
    add x12, x0, x9, lsl #5
    ldp q2, q3, [x12]
    cmeq v2.16b, v2.16b, v0.16b
    cmeq v3.16b, v3.16b, v1.16b
    and v2.16b, v2.16b, v3.16b
    uminv b2, v2.16b
    fmov w12, s2
    cbnz w12, 9f
    add w9, w9, #1
    b 1b
2:  LDV 12, events_cap, 13
    cmp w11, w12
    b.lo 3f
    lsl w12, w12, #1
    mov w14, #64
    cmp w12, w14
    csel w12, w12, w14, hi
    str w12, [x13]
    lsl x1, x12, #5
    bl _realloc
    cbz x0, 8f
    str x0, [x20]
    ldr w11, [x19]
3:  add x12, x0, x11, lsl #5
    ldp q0, q1, [sp]
    stp q0, q1, [x12]
    add w11, w11, #1
    str w11, [x19]
9:  LEAVE
8:  CSTR x0, "no room for block events"
    bl _rt_panic

; Lrun_events(LVL*): until none are left, also those added meanwhile. Events of another level and in
; chunks that do not tick wait for a later tick.
Lrun_events:
    LDV 9, events_n, 10
    cbz w9, 9f
    ENTER BV_SIZE
    mov x19, x0
    mov w27, #0                     ; events put aside, at the start of the list
1:  LDV 9, events_at, 10
    LDV 11, events_n, 12
    cmp w9, w11
    b.hs 7f
    add w11, w9, #1
    str w11, [x10]
    ADR x20, events
    ldr x11, [x20]
    add x11, x11, x9, lsl #5
    ldp q0, q1, [x11]
    stp q0, q1, [sp]
    ldr x9, [sp]
    cmp x9, x19
    b.ne 5f
    ldp w21, w22, [sp, #BV_X]
    ldp w23, w24, [sp, #BV_X+8]
    ldp w25, w26, [sp, #BV_X+16]
    mov x0, x19
    asr w1, w21, #4
    asr w2, w23, #4
    bl _lvl_chunk
    cbz x0, 5f
    mov x1, x0
    mov x0, x19
    mov w2, #TKL_BLOCK
    bl Lticking
    cbz w0, 5f
    mov x0, x19
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _lvl_get
    STATEREC 9, 0, 10
    ldrh w9, [x9, #ST_BLOCK]
    cmp w9, w24
    b.ne 1b
    HOOK 16, 4
    cbz x16, 1b
    mov x0, x19
    mov w1, w21
    mov w2, w22
    mov w3, w23
    mov w4, w24
    mov w5, w25
    mov w6, w26
    blr x16
    b 1b
5:  ldr x11, [x20]                  ; at or before the place it was read from
    add x11, x11, x27, lsl #5
    ldp q0, q1, [sp]
    stp q0, q1, [x11]
    add w27, w27, #1
    b 1b
7:  ADR x9, events_at
    str wzr, [x9]
    ADR x9, events_n
    str w27, [x9]
    LEAVE
9:  ret

; _lvl_reset(): a world has been left, its chunks are gone (_stream_shutdown): forgets the block events that were still to
; come, or they would happen in the next world. The ticks went with their chunks. Not from within a tick.
FN _lvl_reset
    ADR x9, events_at
    str wzr, [x9]
    ADR x9, events_n
    str wzr, [x9]
    ADR x9, batch_at
    str wzr, [x9]
    ADR x9, batch_n
    str wzr, [x9]
    ADR x9, sub_tick
    str xzr, [x9]
    ADR x9, _lvl_handling_tick
    str wzr, [x9]
    ret

; postgen.s
.globl _pg_tick
.weak_definition _pg_tick
_pg_tick:
    ret
; ticket.s
.globl _tkt_tick, _tkt_reach
.weak_definition _tkt_tick
.weak_definition _tkt_reach
.p2align 2
_tkt_tick:
    ret
.p2align 2
_tkt_reach:
    mov w0, #255
    ret

; _lvl_rests(w1 x, w2 z of a block) -> w0 1: what stands there does not move, because the chunk is loaded only. Not within what entworld.s
; loads around a player, nor where a ticket lets it tick. Keeps all but x0, x9-x16
FN _lvl_rests
    ADR x9, _lvl_sim
    ldp w10, w11, [x9]
    ldp w12, w13, [x9, #8]
    ADR x14, _lvl_tkt
    ldr w14, [x14]
    mov w0, #0
    cbz w12, 9f
    cbnz w14, 1f
    tbz w12, #31, 9f
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    asr w1, w1, #4
    asr w2, w2, #4
    ADR x9, _lvl_sim_more
2:  subs w10, w1, w10
    cneg w10, w10, mi
    subs w11, w2, w11
    cneg w11, w11, mi
    cmp w10, w11
    csel w10, w10, w11, hi
    add w12, w12, #2                    ; MARGIN of entworld.s
    cmp w12, #1                         ; that of nobody
    b.le 3f
    cmp w10, w12
    b.ls 7f
3:  cbz w13, 4f
    sub w13, w13, #1
    ldp w10, w11, [x9], #8
    ldr w12, [x9], #4
    b 2b
4:  GOT x16, _tkt_reach                 ; a bl would stay with the stand-in above
    blr x16
    cmp w0, #TKL_ENTITY
    cset w0, hi
7:  ldp w1, w2, [sp, #16]
    ldp x29, x30, [sp], #32
9:  ret

; _lvl_tick(LVL*): the level's part of one game tick, in vanilla's order: tickets that end, scheduled block ticks, fluid
; ticks, random ticks, block events. The caller has advanced LVL_TIME before.
FN _lvl_tick
    ldr w9, [x0, #LVL_AUTH]
    cbz w9, 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ADR x20, _lvl_handling_tick
    mov w9, #1
    str w9, [x20]
    ADR x9, _lvl_tkt
    ldr w9, [x9]
    cbz w9, 1f
    GOT x16, _tkt_tick
    blr x16
    mov x0, x19
1:  GOT x16, _pg_tick                   ; what the generator marked in chunks that are complete now
    blr x16
    mov x0, x19
    mov w1, #0
    bl Lrun_ticks
    mov x0, x19
    mov w1, #1
    bl Lrun_ticks
    mov x0, x19
    bl Lrandom_ticks
    mov x0, x19
    bl Lrun_events
    str wzr, [x20]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
9:  ret

; ---------------------------------------------------------------- sounds and events

; _lvl_sound(LVL*, w1 sound event id, d0 x, d1 y, d2 z, s3 volume, s4 pitch)
FN _lvl_sound
    HOOK 16, 7
    cbz x16, 9f
    br x16
9:  ret

; _lvl_event(LVL*, w1 event, w2 x, w3 y, w4 z, w5 data): vanilla level events (particles, sounds)
FN _lvl_event
    HOOK 16, 8
    cbz x16, 9f
    br x16
9:  ret

; What is a level's own: {address, bytes}, ended by 0. _dim_enter exchanges it, so no worker may use it
.section __DATA,__const
.p2align 3
.globl _lvl_level
_lvl_level:
    .quad _lvl_sim, 16
    .quad _lvl_sim_more, 8*12
    .quad _lvl_tkt, 4
    .quad active, 2*MAX_ACTIVE*8
    .quad active_n, 8
    .quad sub_tick, 8
    .quad random_value, 4
    .quad random_ready, 4
    .quad batch, 8 + (1 << 32)        ; allocated, and goes with the level
    .quad batch_cap, 4
    .quad batch_n, 4
    .quad batch_at, 4
    .quad batch_blocks, 4
    .quad events, 8 + (1 << 32)        ; allocated, and goes with the level
    .quad events_at, 4
    .quad events_n, 4
    .quad events_cap, 4
    .quad 0
.text
