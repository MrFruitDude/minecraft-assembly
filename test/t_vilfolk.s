; vilfolk.s: gossip, reputation, food, what a villager carries, handing it over, saving.
;   tools/t.sh vilfolk item nbt json snbt pack rng
; Needs build/pack with the villager_food values; prints SKIP without it.
;   1. test/t_vilfolk_ref.py: random deeds, days and retellings; everything known afterwards must agree.
;   2. Cases worked out by hand from crates/horizon-client/src/mobs/villager.rs (Ext, meet) and
;      crates/horizon-gameplay/src/villagers.rs.
.include "test.inc"
.include "../vilfolk.s"                 ; with its inner routines
.set REC, 1024                          ; more than an entity's record
.zerofill __DATA,__common,_ent_g,512,4
.zerofill __DATA,__common,_ai_player,512,4
.zerofill __DATA,__common,_vil_ts,TS_SIZE,4
.zerofill __DATA,__common,_sv_menu,256,4
.zerofill __DATA,__common,_passive_player_uuid,16,4
.zerofill __DATA,__common,_passive_event_fn,8,3
.zerofill __DATA,__common,_vil_env,VE_SIZE,4
.zerofill __DATA,__common,_iu_cure_fn,16,3
.globl _ent_g, _ai_player, _vil_ts, _sv_menu, _passive_player_uuid, _passive_event_fn, _vil_env, _iu_cure_fn
.zerofill __DATA,__bss,a,REC,4
.zerofill __DATA,__bss,b,REC,4
.zerofill __DATA,__bss,ta,TD_SIZE,4
.zerofill __DATA,__bss,tb,TD_SIZE,4
.zerofill __DATA,__bss,lvl,LVL_SIZE,4
.zerofill __DATA,__bss,ai,AI_SIZE,4
.zerofill __DATA,__bss,lrnd,32,4
.zerofill __DATA,__bss,sk,SK_SIZE,4
.zerofill __DATA,__bss,nw,NW_SIZE,3
.zerofill __DATA,__bss,nw2,NW_SIZE,3
.zerofill __DATA,__bss,flen,8,3
; what the stubs saw
.zerofill __DATA,__bss,n_ev,64,3        ; u32 by event number
.zerofill __DATA,__bss,n_price,4,2
.zerofill __DATA,__bss,rep_seen,4,2
.zerofill __DATA,__bss,n_drop,4,2
.zerofill __DATA,__bss,dropped,REC*4,4
.zerofill __DATA,__bss,at,24*4,3
.zerofill __DATA,__bss,sleeps,4,2
.zerofill __DATA,__bss,n_gol,4,2

.text
FN _vil_data
    ldr x0, [x0, #P_TD]
    ret
FN _vil_prices
    ADR x9, n_price
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ADR x9, rep_seen
    str w2, [x9]
    ret
FN _vil_update
    ret
FN _ai_who
    ldr x0, [x0]
    ret
FN _vbr_asleep
    ADR x9, sleeps
    ldr w0, [x9]
    ret
FN _vbr_wake
    ret
FN _vbr_wants_golem
    ADR x9, n_gol
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    mov w0, #0
    ret
FN _vbr_witnesses                       ; b saw it
    ADR x0, b
    br x1
.irp f, _vbr_golem_seen, _vbr_item_is, _vbr_items_due, _vbr_own_bed, _ai_sees, _ent_in_box, _ent_remove, _ent_spawn, _lvl_get, _passive_finalize, _passive_new, _passive_set_age, _spawn_empty_ok, _spawn_setup, _loot_ctx_init, _loot_find, _loot_run, _vil_profname, _name_copy, _spawn_finalize_any, _vil_offers, _vil_nbt_write, _vil_nbt_read, _hostile_nbt_read, _lvl_event, _entsave_tag, _entsave_put, _entsave_put_uuid, _entsave_get_uuid, _gear_chance, _veh_unlink, _veh_link, _veh_count, _veh_of, _ent_each, _proj_new, _proj_rocket, _proj_set_item, _recipe_colours, _adv_entity
FN \f
    mov x0, #0
    ret
.endr
FN _ent_drop
    ADR x9, n_drop
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    ADR x9, at
    mov w11, #24
    umaddl x9, w10, w11, x9
    stp d0, d1, [x9]
    str d2, [x9, #16]
    ADR x0, dropped
    mov w10, w10
    add x0, x0, x10, lsl #10
    ldp q0, q1, [x1]
    stp q0, q1, [x0, #EN_STACK]
    ret
event_seen:
    ADR x9, n_ev
    ldr w10, [x9, w1, uxtw #2]
    add w10, w10, #1
    str w10, [x9, w1, uxtw #2]
    ret

.macro EQ name, reg, n
    mov w17, #\n
    cmp \reg, w17
    cset w0, eq
    CHECK "\name", x20
.endm
.macro VAR name, base, off, n
    ADR x9, \base
    ldr w20, [x9, #\off]
    EQ "\name", w20, \n
.endm
.macro GIVE who, name, n                ; what does not fit is thrown away. -> w20 what did not
    CSTR x0, "minecraft:\name"
    bl _item_find
    ADR x1, sk
    mov w9, #\n
    stp xzr, xzr, [x1]
    stp xzr, xzr, [x1, #16]
    stp w0, w9, [x1, #SK_ITEM]
    ADR x0, \who
    bl put
    ADR x9, sk
    ldr w20, [x9, #SK_COUNT]
    mov x0, x9
    bl _item_clear
.endm
.macro HAS name, who, item, n
    CSTR x0, "minecraft:\item"
    bl _item_find
    mov w1, w0
    ADR x0, \who
    bl count
    mov w20, w0
    EQ "\name", w20, \n
.endm
.macro EMPTY who
    ADR x0, \who
    bl _vf_free
    ADR x9, \who
    str wzr, [x9, #TD_FOOD]
.endm
; HALF: w1 what; leaves its item's count in w20, 0 = nothing
.macro HALF who, what
    ADR x0, \who
    mov w1, #\what
    ADR x2, sk
    stp xzr, xzr, [x2]
    stp xzr, xzr, [x2, #16]
    bl half
    ADR x9, sk
    ldr w20, [x9, #SK_COUNT]
    mov x0, x9
    bl _item_clear
.endm

Lgossip:
    ENTER
    CSTR x0, "build/t_vilfolk/gos.bin"
    ADR x1, flen
    bl _rt_read_file
    mov x19, x0
    ADR x9, flen
    ldr x9, [x9]
    cbz x9, 9f
    ldr x20, [x19], #8
    mov x21, #0
1:  cmp x21, x20
    b.hs 9f
    ldp w22, w23, [x19]
    ldp w24, w25, [x19, #8]
    ldp x26, x27, [x19, #16]
    ror x26, x26, #32
    ror x27, x27, #32
    ADR x9, ta
    ADR x10, tb
    cmp w23, #0
    csel x23, x9, x10, eq
    csel x28, x10, x9, eq
    mov x0, x23
    cmp w22, #1
    b.hi 3f
    b.eq 2f
    mov x1, x26
    mov x2, x27
    mov w3, w24
    mov w4, w25
    ADR x16, gos_add
    bl _ck_call
    b 21f
2:  ADR x16, gos_decay
    bl _ck_call
21: mov x0, x23
    mov x1, x26
    mov x2, x27
    ADR x16, gos_rep
    bl _ck_call
    b 4f
3:  ADR x2, lrnd
    ldr x9, [x19, #32]
    str x9, [x2]
    mov x1, x28
    ADR x16, gos_hear
    bl _ck_call
    ADR x9, lrnd
    ldr x9, [x9]
    ldr x10, [x19, #40]
    cmp x9, x10
    b.eq 4f
    mov w0, #0
    CHECK "the random after gossip", x21
    ldr w0, [x19, #48]
4:  ldp w9, w22, [x19, #48]
    cmp w0, w9
    cset w0, eq
    CHECK "reputation, or how much was heard", x21
    add x19, x19, #56
    ldr w9, [x23, #TD_GOS+8]
    cmp w9, w22
    cset w0, eq
    CHECK "how many it knows of", x21
    mov w9, #GS_SIZE
    umull x24, w22, w9
    ldr x0, [x23, #TD_GOS]
    cbz x24, 5f
    mov x1, x19
    mov x2, x24
    ; the last four bytes of each are not used: both have 0
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "what it knows", x21
5:  add x19, x19, x24
    add x21, x21, #1
    b 1b
9:  mov w20, w21
    cmp w20, #1000
    cset w0, hi
    CHECK "all cases were read", x20
    EMPTY ta
    EMPTY tb
    LEAVE

Lcarry:
    ENTER
    GIVE ta, wheat, 60
    GIVE ta, wheat, 10
    EQ "70 wheat fit", w20, 0
    VAR "in two slots", ta, TD_INVN, 2
    VAR "the first is full", ta, TD_INV+SK_COUNT, 64
    HAS "70 wheat", ta, wheat, 70
    GIVE ta, bread, 64
    GIVE ta, bread, 64
    GIVE ta, bread, 64
    GIVE ta, bread, 64
    GIVE ta, bread, 64
    GIVE ta, bread, 64
    VAR "eight slots", ta, TD_INVN, 8
    GIVE ta, wheat, 60
    EQ "two of 60 stay outside", w20, 2
    GIVE ta, carrot, 1
    EQ "and nothing new fits", w20, 1
    CSTR x0, "minecraft:wheat"
    bl _item_find
    mov w1, w0
    ADR x0, ta
    mov w2, #66
    bl take
    HAS "66 taken: 62 left", ta, wheat, 62
    VAR "one slot is free again", ta, TD_INVN, 7
    EMPTY ta
    VAR "empty", ta, TD_INVN, 0

    ; throwHalfStack: more than half a stack gives half, more than 24 all above 24, else nothing
    GIVE ta, bread, 24
    HALF ta, 0
    EQ "24 bread stay", w20, 0
    GIVE ta, bread, 6
    HALF ta, 0
    EQ "of 30 go 6", w20, 6
    GIVE ta, bread, 17
    HALF ta, 0
    EQ "of 41 go 20", w20, 20
    HAS "21 stay", ta, bread, 21
    HALF ta, 1
    EQ "bread is no wheat", w20, 0
    GIVE ta, wheat, 33
    HALF ta, 1
    EQ "of 33 wheat go 16", w20, 16
    GIVE ta, bone_meal, 26
    HALF ta, 2
    EQ "of 26 bone meal go 2: it is asked for, 17 wheat are too few", w20, 2
    EMPTY ta

    ; eatAndDigestFood
    GIVE ta, bread, 2
    GIVE ta, carrot, 10
    ADR x0, ta
    bl food_all
    mov w20, w0
    EQ "2 bread and 10 carrots are 18", w20, 18
    ADR x0, a
    CKCALL _vf_can_breed
    mov w20, w0
    EQ "enough for a child", w20, 1
    ADR x0, a
    CKCALL _vf_eat
    HAS "both loaves eaten", ta, bread, 0
    HAS "and four carrots", ta, carrot, 6
    VAR "digested", ta, TD_FOOD, 0
    ADR x0, a
    CKCALL _vf_can_breed
    mov w20, w0
    EQ "six are not enough", w20, 0
    ADR x9, ta
    mov w10, #6
    str w10, [x9, #TD_FOOD]
    ADR x0, a
    CKCALL _vf_can_breed
    mov w20, w0
    EQ "with 6 eaten they are", w20, 1
    ADR x9, sleeps
    mov w10, #1
    str w10, [x9]
    ADR x0, a
    CKCALL _vf_can_breed
    mov w20, w0
    EQ "not asleep", w20, 0
    ADR x9, sleeps
    str wzr, [x9]
    ADR x9, a
    mov w10, #1
    str w10, [x9, #P_AGE]
    ADR x0, a
    CKCALL _vf_can_breed
    mov w20, w0
    EQ "not so soon after another", w20, 0
    ADR x9, a
    str wzr, [x9, #P_AGE]
    EMPTY ta
    LEAVE

; Two of them meet: a at 0 64 0, b at 3 64 4, 5 blocks away
Lmeet:
    ENTER
    ADR x9, a
    mov x10, #64
    scvtf d0, x10
    str d0, [x9, #EN_POS+8]
    MOV32 w10, 0x3fcf5c29               ; 1.62
    str w10, [x9, #E_EYE]
    ADR x9, b
    str d0, [x9, #EN_POS+8]
    fmov d0, #3.0
    str d0, [x9, #EN_POS]
    fmov d0, #4.0
    str d0, [x9, #EN_POS+16]
    ADR x9, lvl
    mov x10, #5000
    str x10, [x9, #LVL_TIME]
    ADR x0, a
    mov x1, #12345
    add x0, x0, #EN_RNG
    bl _lr_seed
    ; b has heard of the player
    bl player_id
    ADR x0, tb
    mov w3, #GT_MAJNEG
    mov w4, #25
    bl gos_add
    GIVE ta, bread, 40
    ADR x0, a
    ADR x1, b
    CKCALL _vf_meet
    ADR x0, a
    CKCALL _vil_reputation
    neg w20, w0
    EQ "it hears of a murder: 15 of 25, five times", w20, 75
    VAR "half the bread goes to the hungry one", n_drop, 0, 1
    VAR "20 loaves", dropped, EN_STACK+SK_COUNT, 20
    HAS "20 stay", ta, bread, 20
    ADR x9, dropped
    ldp d0, d1, [x9, #EN_VEL]
    ldr d2, [x9, #EN_VEL+16]
    MOV32 w10, 0x3e99999a
    fmov s3, w10
    fcvt d3, s3
    MOV64 x10, 0x3fe3333333333333       ; 3/5
    fmov d4, x10
    fmul d4, d4, d3
    fcmp d0, d4
    cset w0, eq
    CHECK "thrown towards it, x", x20
    fcmp d1, #0.0
    cset w0, eq
    CHECK "y", x20
    ADR x9, at
    ldr d0, [x9, #8]
    MOV32 w10, 0x3fcf5c29
    fmov s1, w10
    fcvt d1, s1
    mov x10, #64
    scvtf d2, x10
    fadd d1, d2, d1
    fsub d1, d1, d3
    fcmp d0, d1
    cset w0, eq
    CHECK "from 0.3 below its eyes", x20
    VAR "and they think of a golem", n_gol, 0, 1
    ; again at once: no gossip, 20 bread stay
    ADR x0, a
    ADR x1, b
    CKCALL _vf_meet
    VAR "nothing more is thrown", n_drop, 0, 1
    VAR "and nothing said", n_gol, 0, 1
    ADR x9, lvl
    mov x10, #6200
    str x10, [x9, #LVL_TIME]
    ADR x0, a
    ADR x1, b
    CKCALL _vf_meet
    VAR "1200 ticks later there is", n_gol, 0, 2
    ; a farmer with wheat, and one that is none with seeds
    ADR x9, a
    mov w10, #5
    strb w10, [x9, #P_VAR2]
    EMPTY ta
    GIVE ta, wheat, 32
    ADR x0, a
    ADR x1, b
    CKCALL _vf_meet
    VAR "a farmer keeps 32 wheat", n_drop, 0, 1
    GIVE ta, wheat, 8
    ADR x0, a
    ADR x1, b
    CKCALL _vf_meet
    VAR "of 40 it gives", n_drop, 0, 2
    VAR "20 wheat", dropped, REC+EN_STACK+SK_COUNT, 20
    GIVE tb, wheat_seeds, 40
    ADR x0, b
    ADR x1, a
    CKCALL _vf_meet
    VAR "the farmer gets seeds", n_drop, 0, 3
    VAR "20 of them", dropped, 2*REC+EN_STACK+SK_COUNT, 20
    EMPTY ta
    EMPTY tb
    LEAVE

; the tick: trades, hits and days
Ltick:
    ENTER
    ADR x9, a
    ADR x10, ai
    str x10, [x9, #EN_AI]
    ADR x9, ta
    mov w10, #1
    str w10, [x9, #TD_TRADED]
    ADR x9, _vil_ts
    mov w10, #1
    str w10, [x9, #TS_OPEN]
    str wzr, [x9, #TS_FLAGS]
    mov w10, #77
    str w10, [x9, #TS_ENT]
    ADR x9, a
    str w10, [x9, #EN_ID]
    ADR x0, a
    CKCALL _vf_tick
    VAR "a trade counts 2", rep_seen, 0, 2
    VAR "and the prices follow", n_price, 0, 1
    VAR "it is happy", n_ev, 14*4, 1
    VAR "once", ta, TD_TRADED, 0
    ; hit by the player
    ADR x9, ai
    mov w10, #50
    str w10, [x9, #AI_HURTBYAGE]
    mov x10, #1
    str x10, [x9, #AI_HURTBY]
    ADR x0, a
    CKCALL _vf_tick
    ADR x0, a
    CKCALL _vf_tick
    ADR x0, a
    CKCALL _vil_reputation
    neg w20, w0
    EQ "a hit costs 25", w20, 23
    VAR "it is angry", n_ev, 13*4, 1
    ; a day later: 25 - 20 and 2 - 2
    ADR x9, lvl
    ldr x10, [x9, #LVL_TIME]
    mov x11, #23999
    add x10, x10, x11
    str x10, [x9, #LVL_TIME]
    ADR x0, a
    CKCALL _vf_tick
    ADR x0, a
    CKCALL _vil_reputation
    neg w20, w0
    EQ "nothing forgotten too soon", w20, 23
    ADR x9, lvl
    ldr x10, [x9, #LVL_TIME]
    add x10, x10, #1
    str x10, [x9, #LVL_TIME]
    ADR x0, a
    CKCALL _vf_tick
    ADR x0, a
    CKCALL _vil_reputation
    neg w20, w0
    EQ "a day later", w20, 5
    ; b sees a die
    CSTR x0, "minecraft:villager"
    bl _ent_find
    ADR x9, a
    str w0, [x9, #EN_TYPE]
    ADR x9, _ent_g
    ldr x16, [x9, #G_DEATHHOOK]
    ADR x0, a
    mov w1, #0
    mov x2, #1
    bl _ck_call
    ADR x0, b
    CKCALL _vil_reputation
    neg w20, w0
    EQ "a murder costs the witness 125", w20, 125
    LEAVE

Lsaved:
    ENTER
.macro WRITE who, to
    ADR x0, \to
    bl _nbtw_init
    ADR x0, \to
    CSTR x1, ""
    bl _nbtw_begin
    ADR x0, \who
    ADR x1, \to
    CKCALL _vf_nbt_write
    ADR x0, \to
    bl _nbtw_end
.endm
    GIVE ta, bread, 70
    GIVE ta, wheat, 3
    ADR x9, ta
    mov w10, #7
    str w10, [x9, #TD_FOOD]
    ADR x0, ta
    mov x1, #-5
    mov x2, #9
    mov w3, #GT_TRADE
    mov w4, #20
    bl gos_add
    WRITE a, nw
    sub sp, sp, #NV_SIZE
    mov x0, sp
    ADR x9, nw
    ldp x1, x2, [x9]
    bl _nbtr_root
    CHECK "what it writes is NBT", x0
    ADR x0, b
    mov x1, sp
    CKCALL _vf_nbt_read
    add sp, sp, #NV_SIZE
    WRITE b, nw2
    ADR x9, nw
    ldp x0, x2, [x9]
    ADR x9, nw2
    ldp x1, x10, [x9]
    cmp x2, x10
    cset w20, eq
    b.ne 1f
    bl _memcmp
    cmp w0, #0
    cset w20, eq
1:  mov w0, w20
    CHECK "written, read and written again", x0
    HAS "bread from the save", tb, bread, 70
    VAR "food level from the save", tb, TD_FOOD, 7
    ADR x0, b
    CKCALL _vil_reputation
    neg w20, w0
    EQ "gossip from the save", w20, 5
    ADR x0, tb
    mov x1, #-5
    mov x2, #9
    bl gos_rep
    mov w20, w0
    EQ "about others too", w20, 20
    LEAVE

.globl _main
_main:
    ENTER
    CSTR x0, "test -f build/pack/26.4.1.pack && mkdir -p build/t_vilfolk && python3 -I test/t_vilfolk_ref.py build/t_vilfolk/gos.bin"
    bl _system
    cbz w0, 1f
    CSTR x0, "SKIP vilfolk: needs build/pack"
    bl _puts
    mov w0, #0
    LEAVE
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cmp w0, #0
    cset w0, eq
    CHECK "pack", x0
    CKCALL _vf_init
    ADR x9, _passive_event_fn
    ADR x10, event_seen
    str x10, [x9]
    ADR x9, _passive_player_uuid
    MOV64 x10, 0x8123456789abcdef
    MOV64 x11, 0x0fedcba987654321
    stp x10, x11, [x9]
    .irp p, a, b
    ADR x9, \p
    ADR x10, t\p
    str x10, [x9, #P_TD]
    ADR x10, lvl
    str x10, [x9, #EN_LEVEL]
    .endr
    ADR x0, a                           ; looks everything up
    CKCALL _vf_tick
    bl Lgossip
    CSTR x0, "minecraft:bread"
    bl _item_find
    bl food
    cbnz w0, 2f
    CSTR x0, "the pack has no villager_food values yet: only gossip was tested"
    bl _puts
    b 3f
2:  bl Lcarry
    bl Lmeet
    bl Ltick
    bl Lsaved
3:  CSTR x0, "vilfolk"
    bl _t_done
    LEAVE
