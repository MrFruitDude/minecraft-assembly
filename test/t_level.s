; level.s: scheduled ticks against the cases of horizon-core/src/ticks/mod.rs and against a plain search,
; fluid and random ticks, block events, hooks, block entities, heights. All around chunk (0,0) of _lvl_main.
;   tools/t.sh level world blocks pack jmath
.include "test.inc"
.include "parity.inc"

.set AREA, 3                        ; chunks -AREA..AREA each way
.set MAX_LOG, 65536
; One call of a hook
.set LG_KIND, 0                     ; hook slot
.set LG_X, 4
.set LG_Y, 8
.set LG_Z, 12
.set LG_A, 16                       ; w4, w5, w6
.set LG_B, 20
.set LG_C, 24
.set LG_SIZE, 32
.zerofill __DATA,__bss,log,MAX_LOG*LG_SIZE,4
.zerofill __DATA,__bss,nlog,8,3
.zerofill __DATA,__bss,react,8,3    ; function the tick and event hooks call after logging, or 0
.zerofill __DATA,__bss,given,8,3    ; what the new-block-entity hook returned last
.zerofill __DATA,__bss,removed,8,3  ; and the last one removed
.zerofill __DATA,__bss,nremoved,8,3
; The plain search: {i64 time, u64 key, i32 chunk, u32 done, i32 x, i32 z}
.set NRAND, 3000
.zerofill __DATA,__bss,ref,NRAND*32,3
.zerofill __DATA,__bss,heads,8*64,3
.text

.macro BLOCK r, name                ; x\r = state of a block, by name
    CSTR x0, "minecraft:\name"
    bl _st_find
    mov w\r, w0
.endm
.macro BLOCKID r, s                 ; w\r = block id of state w\s
    STATEREC \r, \s, 17
    ldrh w\r, [x\r, #ST_BLOCK]
.endm
.macro SET x, y, z, s
    ADR x0, _lvl_main
    mov w1, \x
    mov w2, \y
    mov w3, \z
    mov w4, \s
    mov w5, #UPD_ALL
    CKCALL _lvl_set
.endm
.macro SCHED x, y, z, k, delay, pri=#0
    ADR x0, _lvl_main
    mov w1, \x
    mov w2, \y
    mov w3, \z
    mov w4, \k
    mov w5, \delay
    mov w6, \pri
    CKCALL _lvl_schedule_pri
.endm
.macro ASK f, x, y, z, k
    ADR x0, _lvl_main
    mov w1, \x
    mov w2, \y
    mov w3, \z
    mov w4, \k
    CKCALL \f
.endm
.macro TICK                         ; one game tick with an empty log
    ADR x9, nlog
    str xzr, [x9]
    ADR x0, _lvl_main
    CKCALL _lvl_tick
.endm
.macro ADVANCE n
    ADR x9, _lvl_main
    ldr x10, [x9, #LVL_TIME]
    add x10, x10, #\n
    str x10, [x9, #LVL_TIME]
.endm
.macro HOOKS slot, f
    ADR x9, _lvl_hooks
    ADR x10, \f
    str x10, [x9, #8*\slot]
.endm
.macro NOHOOK slot
    ADR x9, _lvl_hooks
    str xzr, [x9, #8*\slot]
.endm
.macro LOGGED n, name               ; the log has n entries
    ADR x9, nlog
    ldr x9, [x9]
    cmp x9, #\n
    cset x0, eq
    CHECK "\name", x9
.endm
.macro ENTRY i, field, value, name  ; field of entry i is w\value
    ADR x9, log
    ldr w9, [x9, #LG_SIZE*\i+\field]
    cmp w9, \value
    cset x0, eq
    CHECK "\name", #\i
.endm

; Hooks that log
.macro LOGHOOK name, slot
\name:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w9, #\slot
    bl note
    ADR x9, react
    ldr x9, [x9]
    cbz x9, 1f
    blr x9
1:  mov w0, #1
    ldp x29, x30, [sp], #16
    ret
.endm
note:                               ; keeps x0-x7
    ADR x10, nlog
    ldr x11, [x10]
    cmp x11, #MAX_LOG >> 12, lsl #12
    b.hs 1f
    add x12, x11, #1
    str x12, [x10]
    ADR x10, log
    add x10, x10, x11, lsl #5
    stp w9, w1, [x10]
    stp w2, w3, [x10, #LG_Y]
    stp w4, w5, [x10, #LG_A]
    str w6, [x10, #LG_C]
1:  ret
    LOGHOOK on_block, 1
    LOGHOOK on_fluid, 2
    LOGHOOK on_random, 3
    LOGHOOK on_event, 4
on_changed:
    mov w9, #9
    b note
on_be:                              ; 200 bytes with a mark
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, #200
    bl _rt_alloc
    mov w9, #77
    str w9, [x0, #BE_DATA]
    ADR x9, given
    str x0, [x9]
    ldp x29, x30, [sp], #16
    ret
on_gone:
    ADR x9, removed
    str x0, [x9]
    ADR x9, nremoved
    ldr x10, [x9]
    add x10, x10, #1
    str x10, [x9]
    ret
on_set:                             ; takes _lvl_set over
    mov w9, #0
    mov w0, #4242
    b note

FN _main
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    cmp w0, #0
    cset x0, eq
    CHECK "pack", #0
    bl _jm_init
    mov w19, #-AREA
1:  mov w20, #-AREA
2:  mov w0, w19
    mov w1, w20
    bl _chunk_new
    mov w9, #CS_GENERATED
    str w9, [x0, #CH_STATE]
    bl _world_insert
    add w20, w20, #1
    cmp w20, #AREA
    b.le 2b
    add w19, w19, #1
    cmp w19, #AREA
    b.le 1b
    HOOKS 1, on_block
    HOOKS 2, on_fluid
    HOOKS 4, on_event
    bl test_order
    bl test_reschedule
    bl test_deferred
    bl test_where
    bl test_search
    bl test_phases
    bl test_events
    bl test_random_ticks
    bl test_hooks
    bl test_entities
    bl test_heights
    CSTR x0, "level"
    bl _t_done
    LEAVE

; due_chunks_compete_by_priority_not_trigger_time
test_order:
    ENTER
    BLOCK 19, "stone"
    BLOCK 20, "dirt"
    BLOCK 21, "sand"
    SET #0, #64, #0, w19
    cmp w0, #0
    cset x0, eq
    CHECK "set gives the old state", #0
    SET #1, #64, #0, w20
    SET #16, #64, #0, w21
    BLOCKID 22, 19
    BLOCKID 23, 20
    BLOCKID 24, 21
    SCHED #0, #64, #0, w22, #1, #3
    SCHED #1, #64, #0, w23, #2, #-3
    SCHED #16, #64, #0, w24, #3, #0
    SCHED #0, #64, #0, w22, #-100, #-3      ; already waiting: ignored
    TICK
    LOGGED 0, "nothing is due yet"
    ADVANCE 10
    TICK
    LOGGED 3, "all three ran once"
    ENTRY 0, LG_A, w24, "order by priority of the first tick"
    ENTRY 1, LG_A, w22, "order by priority of the first tick"
    ENTRY 2, LG_A, w23, "order by priority of the first tick"
    ENTRY 0, LG_X, #16, "position"
    ENTRY 0, LG_Y, #64, "position"
    TICK
    LOGGED 0, "ticks run once"
    LEAVE

; callback_scheduling_waits_until_the_next_collection
again:                              ; schedules the same tick again
    ENTER
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    bl _lvl_will_tick
    mov w24, w0
    ADR x0, _lvl_main
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w4, w23
    mov w5, #0
    bl _lvl_schedule
    ADR x0, _lvl_main
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w4, w23
    bl _lvl_has_tick
    eor w9, w24, #1
    and w0, w0, w9
    CHECK "a running tick is not waiting, and can be scheduled again", #0
    ADR x9, _lvl_handling_tick
    ldr w0, [x9]
    CHECK "handling a tick", #0
    LEAVE
test_reschedule:
    ENTER
    BLOCK 19, "stone"
    BLOCKID 22, 19
    ADR x9, react
    ADR x10, again
    str x10, [x9]
    SCHED #0, #64, #0, w22, #0
    TICK
    LOGGED 1, "scheduled in a tick: not in the same batch"
    ADR x9, react
    str xzr, [x9]
    ASK _lvl_has_tick, #0, #64, #0, w22
    uxtw x0, w0
    CHECK "it waits", #0
    add w23, w22, #1
    ASK _lvl_has_tick, #0, #64, #0, w23
    eor w0, w0, #1
    CHECK "another block does not", #0
    TICK
    LOGGED 1, "and runs in the next"
    ASK _lvl_has_tick, #0, #64, #0, w22
    eor w0, w0, #1
    CHECK "nothing waits", #0
    LEAVE

; dispatch_can_replace_the_head_of_a_deferred_chunk: a chunk that did not tick gets an earlier tick
test_deferred:
    ENTER
    BLOCK 19, "stone"
    BLOCK 20, "dirt"
    SET #16, #64, #0, w19
    SET #17, #64, #0, w20
    BLOCKID 22, 19
    BLOCKID 23, 20
    SCHED #16, #64, #0, w22, #0, #0
    SCHED #17, #64, #0, w23, #-1, #-1
    TICK
    LOGGED 2, "both ran"
    ENTRY 0, LG_X, #17, "the earlier first"
    ENTRY 1, LG_X, #16, "then the other"
    LEAVE

; Ticks run only where the block still is, where all neighbours are loaded, and near _lvl_sim
test_where:
    ENTER
    BLOCK 19, "stone"
    BLOCKID 22, 19
    SET #5, #70, #5, w19
    SCHED #5, #70, #5, w22, #0
    SET #5, #70, #5, wzr
    TICK
    LOGGED 0, "no tick for a block that is gone"
    ASK _lvl_has_tick, #5, #70, #5, w22
    eor w0, w0, #1
    CHECK "but it is used up", #0
    mov w23, #AREA*16+3
    SET w23, #70, #5, w19
    SCHED w23, #70, #5, w22, #0
    TICK
    LOGGED 0, "no tick at the edge of the world"
    ASK _lvl_has_tick, w23, #70, #5, w22
    uxtw x0, w0
    CHECK "it waits at the edge", #0
    SET w23, #70, #5, wzr
    SET #40, #70, #5, w19           ; chunk 2
    SCHED #40, #70, #5, w22, #0
    ADR x9, _lvl_sim
    mov w10, #1
    str w10, [x9, #8]
    TICK
    LOGGED 0, "no tick outside the simulation distance"
    ADR x9, _lvl_sim                ; a guest far away, and one two chunks from there: only the second counts
    ADR x11, _lvl_sim_more
    mov w10, #2
    str w10, [x9, #12]
    mov w10, #1
    mov w12, #-40
    stp w12, wzr, [x11]
    str w10, [x11, #8]
    stp wzr, w10, [x11, #12]
    str wzr, [x11, #20]
    TICK
    LOGGED 0, "no tick outside of all areas"
    ADR x11, _lvl_sim_more
    mov w10, #3
    str w10, [x11, #12]
    mov w10, #1
    str w10, [x11, #20]
    TICK
    LOGGED 1, "a tick near a guest"
    ADR x9, _lvl_sim
    str wzr, [x9, #12]
    SCHED #40, #70, #5, w22, #0
    TICK
    LOGGED 0, "none when the guest has gone"
    ADR x9, _lvl_sim
    mov w10, #2
    str w10, [x9, #8]
    TICK
    LOGGED 1, "a tick at the simulation distance"
    ADR x9, _lvl_sim
    str wzr, [x9, #8]
    SCHED #5000, #70, #5, w22, #0
    ASK _lvl_has_tick, #5000, #70, #5, w22
    eor w0, w0, #1
    CHECK "nothing is scheduled without a chunk", #0
    LEAVE

rnd:                                ; rnd(w0 n) -> 0..n-1, from w28
    MOV32 w9, 1103515245
    MOV32 w10, 12345
    madd w28, w28, w9, w10
    lsr w9, w28, #8
    udiv w10, w9, w0
    msub w0, w10, w0, w9
    ret

; Thousands of random ticks in 25 chunks over 40 game ticks. Before each, the next one is searched for:
; of the chunks whose first tick (by time, then priority and age) is due, the one that goes first by
; priority and age.
test_search:
    ENTER
    BLOCK 19, "stone"
    BLOCKID 22, 19
    mov w28, #77
    ADR x20, ref
    mov w21, #0
1:  mov w0, #80
    bl rnd
    sub w23, w0, #32                ; x, z in chunks -2..2
    mov w0, #80
    bl rnd
    sub w24, w0, #32
    mov w0, #40
    bl rnd
    mov w25, w0                     ; delay
    mov w0, #7
    bl rnd
    sub w26, w0, #3                 ; priority
    ASK _lvl_has_tick, w23, #100, w24, w22
    cbnz w0, 1b
    SET w23, #100, w24, w19
    SCHED w23, #100, w24, w22, w25, w26
    ADR x9, _lvl_main
    ldr x9, [x9, #LVL_TIME]
    add x9, x9, x25
    add w10, w26, #3
    lsl x10, x10, #32
    add x10, x10, x21               ; as in level.s: priority, then age
    stp x9, x10, [x20]
    asr w9, w23, #4
    asr w10, w24, #4
    add w9, w9, #2
    add w10, w10, #2
    add w9, w9, w10, lsl #3
    stp w9, wzr, [x20, #16]
    stp w23, w24, [x20, #24]
    add x20, x20, #32
    add w21, w21, #1
    MOV32 w9, NRAND
    cmp w21, w9
    b.ne 1b
    mov w27, #0                     ; ticks seen
    mov w26, #0                     ; differences
    mov w25, #41
2:  TICK
    ADR x23, log
    ADR x24, nlog
    ldr x24, [x24]
3:  bl search                       ; -> x0 the next entry of ref, or 0
    cbz x24, 5f
    cbz x0, 4f
    ldp w9, w10, [x0, #24]
    ldr w11, [x23, #LG_X]
    ldr w12, [x23, #LG_Z]
    mov w13, #1
    str w13, [x0, #20]
    cmp w9, w11
    ccmp w10, w12, #0, eq
    b.eq 6f
4:  add w26, w26, #1
6:  add x23, x23, #LG_SIZE
    sub x24, x24, #1
    add w27, w27, #1
    b 3b
5:  cmp x0, #0                      ; the log ended: the search must have too
    cinc w26, w26, ne
    ADVANCE 1
    subs w25, w25, #1
    b.ne 2b
    cmp w26, #0
    cset x0, eq
    CHECK "order of random ticks, differences", x26
    MOV32 w9, NRAND
    cmp w27, w9
    cset x0, eq
    CHECK "every random tick ran", x27
    LEAVE

; search() -> x0 the ref entry that runs next at LVL_TIME, or 0
search:
    ADR x0, heads
    movi v0.16b, #0
    mov w9, #32
1:  str q0, [x0], #16
    subs w9, w9, #1
    b.ne 1b
    ADR x1, heads
    ADR x2, ref
    MOV32 w3, NRAND
2:  ldr w4, [x2, #20]
    cbnz w4, 4f
    ldr w4, [x2, #16]
    ldr x5, [x1, x4, lsl #3]
    cbz x5, 3f
    ldp x6, x7, [x2]
    ldp x8, x9, [x5]
    cmp x6, x8
    b.gt 4f
    b.lt 3f
    cmp x7, x9
    b.hs 4f
3:  str x2, [x1, x4, lsl #3]
4:  add x2, x2, #32
    subs w3, w3, #1
    b.ne 2b
    ADR x9, _lvl_main
    ldr x8, [x9, #LVL_TIME]
    mov x0, #0
    mov w3, #64
5:  ldr x5, [x1], #8
    cbz x5, 7f
    ldp x6, x7, [x5]
    cmp x6, x8
    b.gt 7f
    cbz x0, 6f
    ldr x9, [x0, #8]
    cmp x7, x9
    b.hs 7f
6:  mov x0, x5
7:  subs w3, w3, #1
    b.ne 5b
    ret

; Block ticks, fluid ticks, random ticks, block events, in this order
test_phases:
    ENTER
    BLOCK 19, "stone"
    BLOCK 20, "water"
    BLOCKID 22, 19
    SET #3, #80, #3, w19
    SET #4, #80, #3, w20
    ADR x0, _lvl_main
    mov w1, #3
    mov w2, #80
    mov w3, #3
    mov w4, w22
    mov w5, #1
    mov w6, #2
    CKCALL _lvl_block_event
    ADR x0, _lvl_main
    mov w1, #4
    mov w2, #80
    mov w3, #3
    mov w4, #1
    mov w5, #0
    CKCALL _lvl_schedule_fluid
    ASK _lvl_has_fluid_tick, #4, #80, #3, #1
    uxtw x0, w0
    CHECK "a fluid tick waits", #0
    ASK _lvl_has_tick, #4, #80, #3, #1
    eor w0, w0, #1
    CHECK "it is no block tick", #0
    SCHED #3, #80, #3, w22, #0
    TICK
    LOGGED 3, "one of each"
    ENTRY 0, LG_KIND, #1, "block tick first"
    ENTRY 1, LG_KIND, #2, "then the fluid tick"
    ENTRY 1, LG_A, #1, "of water"
    ENTRY 2, LG_KIND, #4, "then the block event"
    ENTRY 2, LG_B, #1, "event a"
    ENTRY 2, LG_C, #2, "event b"
    ADR x9, _lvl_handling_tick
    ldr w0, [x9]
    eor w0, w0, #1
    CHECK "not handling a tick now", #0
    ; A client's level does not tick
    SCHED #3, #80, #3, w22, #0
    ADR x9, _lvl_main
    ldr w20, [x9, #LVL_AUTH]
    str wzr, [x9, #LVL_AUTH]
    TICK
    LOGGED 0, "no ticks without authority"
    ADR x9, _lvl_main
    str w20, [x9, #LVL_AUTH]
    TICK
    LOGGED 1, "they waited"
    LEAVE

; one_more: an event with b < 5 adds the next
one_more:
    cmp w6, #5
    b.hs 1f
    ADR x0, _lvl_main
    add w6, w6, #1
    b _lvl_block_event
1:  ret
test_events:
    ENTER
    BLOCK 19, "stone"
    BLOCKID 22, 19
    mov w20, #3                     ; the same three times: once
1:  ADR x0, _lvl_main
    mov w1, #3
    mov w2, #80
    mov w3, #3
    mov w4, w22
    mov w5, #0
    mov w6, #0
    CKCALL _lvl_block_event
    subs w20, w20, #1
    b.ne 1b
    mov w20, #0                     ; at the edge: it waits
    ADR x0, _lvl_main
    mov w1, #AREA*16
    mov w2, #80
    mov w3, #3
    mov w4, #0
    mov w5, #9
    mov w6, #9
    CKCALL _lvl_block_event
    ADR x9, react
    ADR x10, one_more
    str x10, [x9]
    TICK
    LOGGED 6, "events add events in the same tick"
    ENTRY 5, LG_C, #5, "in order"
    ADR x9, react
    str xzr, [x9]
    TICK
    LOGGED 0, "each runs once, the one at the edge waits"
    ; Many: the list grows
    mov w20, #0
2:  ADR x0, _lvl_main
    mov w1, #3
    mov w2, #80
    mov w3, #3
    mov w4, w22
    mov w5, #1
    mov w6, w20
    CKCALL _lvl_block_event
    add w20, w20, #1
    cmp w20, #300
    b.ne 2b
    TICK
    LOGGED 300, "many events"
    ENTRY 100, LG_C, #100, "many events in order"
    LEAVE

; Two sections full of grass blocks: three random ticks each, all inside, on every kind of cell
test_random_ticks:
    ENTER 256
    HOOKS 3, on_random
    BLOCK 19, "grass_block"
    mov w0, #1
    mov w1, #1
    bl _world_get_chunk
    mov x20, x0
    add x9, x20, #CH_BLOCKS
    add x9, x9, #(64+32)*512 >> 12, lsl #12
    mov w10, #2*4096
1:  strh w19, [x9], #2
    subs w10, w10, #1
    b.ne 1b
    mov x0, x20
    bl _chunk_rescan
    mov x0, sp
    mov x1, #256
    bl _bzero
    mov w21, #0                     ; ticks
    mov w22, #0                     ; outside
    mov w23, #1000
2:  TICK
    ADR x9, log
    ADR x10, nlog
    ldr x10, [x10]
3:  cbz x10, 4f
    sub x10, x10, #1
    ldp w11, w12, [x9]
    ldp w13, w14, [x9, #LG_Y]
    ldr w15, [x9, #LG_A]
    add x9, x9, #LG_SIZE
    add w21, w21, #1
    asr w16, w12, #4
    asr w17, w14, #4
    cmp w16, #1
    ccmp w17, #1, #0, eq
    ccmp w11, #3, #0, eq
    ccmp w15, w19, #0, eq
    cinc w22, w22, ne
    sub w13, w13, #32
    cmp w13, #32
    cinc w22, w22, hs
    and w12, w12, #15
    ldrb w16, [sp, x12]
    add w16, w16, #1
    and w16, w16, #127
    orr w16, w16, #1
    strb w16, [sp, x12]
    and w14, w14, #15
    add x14, x14, #16
    strb w16, [sp, x14]
    and w13, w13, #31
    add x13, x13, #32
    strb w16, [sp, x13]
    b 3b
4:  subs w23, w23, #1
    b.ne 2b
    mov w9, #6000
    cmp w21, w9
    cset x0, eq
    CHECK "random ticks", x21
    cmp w22, #0
    cset x0, eq
    CHECK "random ticks elsewhere", x22
    ldp q0, q1, [sp]
    ldp q2, q3, [sp, #32]
    umin v0.16b, v0.16b, v1.16b
    umin v2.16b, v2.16b, v3.16b
    umin v0.16b, v0.16b, v2.16b
    uminv b0, v0.16b
    fmov w9, s0
    cmp w9, #0
    cset x0, ne
    CHECK "random ticks reach every x, y and z", #0
    NOHOOK 3
    LEAVE

test_hooks:
    ENTER
    BLOCK 19, "stone"
    BLOCK 20, "dirt"
    HOOKS 9, on_changed
    ADR x9, nlog
    str xzr, [x9]
    SET #7, #90, #7, w19
    SET #7, #90, #7, w19
    cmn w0, #1
    cset x0, eq
    CHECK "the same state again changes nothing", #0
    SET #7, #90, #7, w20
    cmp w0, w19
    cset x0, eq
    CHECK "the old state", #0
    LOGGED 2, "changes are reported"
    ENTRY 1, LG_A, w19, "old state"
    ENTRY 1, LG_B, w20, "new state"
    ENTRY 1, LG_C, #UPD_ALL, "flags"
    SET #7, #320, #7, w20
    cmn w0, #1
    cset x0, eq
    CHECK "nothing above the world", #0
    SET #7000, #90, #7, w20
    cmn w0, #1
    cset x0, eq
    CHECK "nothing without a chunk", #0
    LOGGED 2, "and nothing is reported"
    NOHOOK 9
    HOOKS 0, on_set
    SET #7, #90, #7, w19
    mov w9, #4242
    cmp w0, w9
    cset x0, eq
    CHECK "the hook for setting blocks takes over", #0
    NOHOOK 0
    ADR x0, _lvl_main
    mov w1, #7
    mov w2, #90
    mov w3, #7
    CKCALL _lvl_get
    cmp w0, w20
    cset x0, eq
    CHECK "and nothing was written", #0
    LEAVE

.macro BE_AT x, y, z
    ADR x0, _lvl_main
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    CKCALL _lvl_be
.endm
.macro PLACE_NAMED x, y, z, name
    BLOCK 19, "\name"
    SET #\x, #\y, #\z, w19
.endm
test_entities:
    ENTER
    ; Without hooks: an empty record
    PLACE_NAMED 20, 64, 20, "furnace"
    BE_AT 20, 64, 20
    cmp x0, #0
    cset x0, ne
    CHECK "a furnace has a block entity", #0
    SET #20, #64, #20, wzr
    BE_AT 20, 64, 20
    cmp x0, #0
    cset x0, eq
    CHECK "which goes with it", #0
    HOOKS 5, on_be
    HOOKS 6, on_gone
    PLACE_NAMED 20, 64, 20, "chest[facing=north]"
    PLACE_NAMED 21, 64, 20, "furnace"
    BE_AT 20, 64, 20
    mov x20, x0
    cbz x0, 9f
    ldp w9, w10, [x20, #BE_POS]
    ldr w11, [x20, #BE_POS+8]
    ldr w12, [x20, #BE_DATA]
    sub w10, w10, #64
    sub w12, w12, #77
    cmp w9, #20
    ccmp w10, #0, #0, eq
    ccmp w11, #20, #0, eq
    ccmp w12, #0, #0, eq
    cset x0, eq
    CHECK "position, and made by the hook", #0
    PLACE_NAMED 20, 64, 20, "chest[facing=east]"
    BE_AT 20, 64, 20
    cmp x0, x20
    cset x0, eq
    CHECK "it stays when the chest turns", #0
    ldr w9, [x20, #BE_STATE]
    cmp w9, w19
    cset x0, eq
    CHECK "with the new state", #0
    ADR x9, nremoved
    ldr x9, [x9]
    cmp x9, #0
    cset x0, eq
    CHECK "nothing removed so far", #0
    PLACE_NAMED 20, 64, 20, "furnace"
    ADR x9, removed
    ldr x9, [x9]
    cmp x9, x20
    cset x0, eq
    CHECK "another block: the old one is removed", #0
    BE_AT 20, 64, 20
    ADR x9, given
    ldr x9, [x9]
    cmp x0, x9
    cset x0, eq
    CHECK "and a new one made", #0
    ; Copper chests keep theirs while they weather, and lose it to a statue
    PLACE_NAMED 22, 64, 20, "copper_chest"
    BE_AT 22, 64, 20
    mov x21, x0
    PLACE_NAMED 22, 64, 20, "exposed_copper_chest"
    BE_AT 22, 64, 20
    cmp x0, x21
    ccmp x0, #0, #4, eq
    cset x0, ne
    CHECK "a copper chest keeps it when it weathers", #0
    PLACE_NAMED 22, 64, 20, "copper_golem_statue"
    ADR x9, removed
    ldr x9, [x9]
    cmp x9, x21
    cset x0, eq
    CHECK "a statue does not take it over", #0
    BE_AT 22, 64, 20
    mov x21, x0
    PLACE_NAMED 22, 64, 20, "weathered_copper_golem_statue"
    BE_AT 22, 64, 20
    cmp x0, x21
    ccmp x0, #0, #4, eq
    cset x0, ne
    CHECK "a statue keeps its own", #0
    ; Loaded from a save: replaces what is there
    mov x0, #200
    bl _rt_alloc
    mov x22, x0
    mov w9, #21
    mov w10, #64
    stp w9, w10, [x22, #BE_POS]
    mov w9, #20
    str w9, [x22, #BE_POS+8]
    ADR x9, nremoved
    str xzr, [x9]
    ADR x0, _lvl_main
    mov x1, x22
    CKCALL _lvl_be_add
    uxtw x0, w0
    CHECK "added", #0
    BE_AT 21, 64, 20
    cmp x0, x22
    cset x0, eq
    CHECK "the added one is found", #0
    ADR x9, nremoved
    ldr x9, [x9]
    cmp x9, #1
    cset x0, eq
    CHECK "the one before is removed", #0
    mov w9, #9000
    str w9, [x22, #BE_POS]          ; no chunk there
    ADR x0, _lvl_main
    ADR x1, spare
    str w9, [x1, #BE_POS]
    CKCALL _lvl_be_add
    cmp w0, #0
    cset x0, eq
    CHECK "not without a chunk", #0
    mov w9, #21
    str w9, [x22, #BE_POS]
    ; The chunk goes: 3 block entities and its ticks with it
    BLOCKID 23, 19
    SCHED #22, #64, #20, w23, #50
    ADR x9, nremoved
    str xzr, [x9]
    mov w0, #1
    mov w1, #1
    bl _world_get_chunk
    mov x24, x0
    mov w0, #1
    mov w1, #1
    bl _world_remove
    mov x0, x24
    CKCALL _chunk_free
    ADR x9, nremoved
    ldr x9, [x9]
    cmp x9, #3
    cset x0, eq
    CHECK "freed with the chunk", x9
    mov w0, #1
    mov w1, #1
    bl _chunk_new
    mov w9, #CS_GENERATED
    str w9, [x0, #CH_STATE]
    bl _world_insert
    ASK _lvl_has_tick, #22, #64, #20, w23
    eor w0, w0, #1
    CHECK "ticks go with the chunk", #0
    ADVANCE 60
    TICK
    LOGGED 0, "and do not run"
    LEAVE
9:  mov x0, #0
    CHECK "a chest has a block entity", #0
    LEAVE
.zerofill __DATA,__bss,spare,200,3

.macro HEIGHT want, name
    ADR x0, _lvl_main
    mov w1, #-20
    mov w2, #-20
    CKCALL _lvl_height
    cmp w0, #\want
    cset x0, eq
    CHECK "height \name", #\want
.endm
test_heights:
    ENTER
    HEIGHT -64, "of nothing"
    PLACE_NAMED -20, 60, -20, "stone"
    HEIGHT 61, "of stone"
    PLACE_NAMED -20, 70, -20, "short_grass"
    HEIGHT 61, "under grass"
    PLACE_NAMED -20, 71, -20, "torch"
    HEIGHT 61, "under a torch"
    PLACE_NAMED -20, 72, -20, "water"
    HEIGHT 73, "of water"
    PLACE_NAMED -20, 73, -20, "oak_leaves"
    HEIGHT 74, "of leaves"
    PLACE_NAMED -20, 319, -20, "oak_slab"
    HEIGHT 320, "at the top"
    ADR x0, _lvl_main
    mov w1, #-20
    mov w2, #-20
    CKCALL _lvl_loaded
    uxtw x0, w0
    CHECK "loaded", #0
    ADR x0, _lvl_main
    mov w1, #AREA*16+16
    mov w2, #0
    CKCALL _lvl_loaded
    eor w0, w0, #1
    CHECK "not loaded", #0
    LEAVE
