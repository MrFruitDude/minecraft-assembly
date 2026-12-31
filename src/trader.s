; The wandering trader. Main thread only. docs/PARITY-raid.md is the manual.
; Ported from reference/horizon crates/horizon-client/src/mobs/trader.rs, entity_nbt.rs. Its offers, the menu and its voice in
; a trade are villager.s; the clock that brings it is cspawn.s.
;
;   _trd_init()                             once, from _rdr_init: after villager.s and entsave.s
;   _trd_visit(EN*, const i32 at[3])        WanderingTraderSpawner.spawn: it stays two days and walks to that block
.set AI_DEFS_ONLY, 1
.include "../aicore.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.include "ge.inc"

.set TV_USE, EN_EXTRA+0                 ; i32 ticks it has been drinking, from 1; 0 = it is not
.set TV_DELAY, EN_EXTRA+4               ; i32 ticks until it goes, 0 = it stays
.set TV_HAS, EN_EXTRA+8                 ; u32 it walks to
.set TV_TO, EN_EXTRA+12                 ; i32[3] this block
.set TV_AMB, EN_DATA0+32                ; i32 ambient sound timer: P_AMB of passive.s and villager.s
.set TS_ENT, 36                         ; _vil_ts, villager.s
.set TS_OPEN, 80
.set SE_DARKEN, 0
.set PLAYER, 1                          ; WH of the player
.set DRINK, 32                          ; ticks of a drink
.set NV_PTR, 0
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_SIZE, 48
.set NW_BUF, 0
.set TAG_INTS, 11
.set NEFF, 32

.set TT_READY, 0
.set TT_TYPE, 4
.set TT_IPOTION, 8                      ; items
.set TT_IMILK, 12
.set TT_XINVIS, 16                      ; effect
.set TT_SAMB, 20                        ; sounds
.set TT_STRADE, 24
.set TT_SPOTION, 28
.set TT_SMILK, 32
.set TT_SGONE, 36
.set TT_SBACK, 40
.set TT_ETS, 48                         ; const ET*
.set TT_SK, 64                          ; the potion of invisibility
.set TT_SIZE, 96
.zerofill __DATA,__bss,tt,TT_SIZE,4
.irp n, zombie, evoker, vindicator, vex, pillager, illusioner, zoglin
.zerofill __DATA,__bss,tt_\n,32,2       ; TL
.endr

.macro TT r, off
    ADR x17, tt
    ldr \r, [x17, #\off]
.endm
.macro GBEGIN locals=0                  ; a goal's function: x19 EN*, x20 AI*, x21 its state, x22 its parameters
    ENTER \locals
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
.endm
.macro DC d, name
    adrp x17, \name@PAGE
    ldr \d, [x17, \name@PAGEOFF]
.endm
.macro WHERE e
    ldp d0, d1, [\e, #EN_POS]
    ldr d2, [\e, #EN_POS+16]
.endm

GOALDEF _gl_trd_drink, 0, dr_use, dr_cont, dr_start, dr_stop, 0
GOALDEF _gl_trd_trade, GF_MOVE | GF_JUMP, tw_use, tw_use, tw_start, 0, 0
GOALDEF _gl_trd_look, GF_LOOK | GF_EVERY, tl_use, tl_use, 0, 0, tl_tick
GOALDEF _gl_trd_wander, GF_MOVE, wa_use, wa_use, 0, wa_stop, wa_tick
GOALDEF _gl_home, GF_MOVE, ho_use, ho_cont, ho_start, 0, 0      ; MoveTowardsRestrictionGoal

.section __DATA,__const
.p2align 3
tr_goals:
    GOAL 0, _gl_float
    GOAL 0, _gl_trd_drink, tr_dark
    GOAL 0, _gl_trd_drink, tr_bright
    GOAL 1, _gl_trd_trade
.irp n, zombie, evoker, vindicator, vex, pillager, illusioner, zoglin
    GOAL 1, _gl_avoid, tr_\n
.endr
    GOAL 1, _gl_panic, tr_panic
    GOAL 1, _gl_trd_look
    GOAL 2, _gl_trd_wander
    GOAL 4, _gl_home, tr_home
    GOAL 8, _gl_stroll, tr_stroll
    GOAL 9, _gl_interact, tr_look
    GOAL 10, _gl_look_player, tr_lookmob
    GOALS_END
tr_dark:    .long 1, 0
tr_bright:  .long 0, 0
.macro AVOIDS name, dist
tr_\name:
    .double 0.5, 0.5
    .float \dist
    .long 0
    .quad tt_\name, 0, 0
.endm
    AVOIDS zombie, 8.0
    AVOIDS evoker, 12.0
    AVOIDS vindicator, 8.0
    AVOIDS vex, 8.0
    AVOIDS pillager, 15.0
    AVOIDS illusioner, 12.0
    AVOIDS zoglin, 10.0
tr_panic:   .double 0.5
            .long 0, 0
tr_home:    .double 0.35
tr_stroll:  .double 0.35
            .long 0, GSTF_DRY
            .float 0.001
            .long 0
            .quad 0, 0
tr_look:    .float 3.0, 1.0
            .quad 0, 0
tr_lookmob: .float 8.0, 0
            .long 2, 0
            .quad 0
tr_malus:   .long PT_NEARFIRE
            .float 16.0
            .long PT_FIRE
            .float -1.0
            .long -1, 0
tr_spec:
    .quad tr_goals, 0
    .long 0, NAV_GROUND, MV_GROUND, LK_DEFAULT
    .space SP_MALUS - 32
    .quad tr_malus
    .space SP_SIZE - SP_MALUS - 8
tk_035:     .double 0.35
tk_right:   .double 1.5707963267948966
tk_tiny:    .double 1e-9
.text
.p2align 2

; trading(x0 EN*) -> w0 1 while the player has its trades open. Leaf, keeps x0's owner in no register
trading:
    ADR x9, _vil_ts
    ldr w10, [x9, #TS_OPEN]
    ldr w11, [x9, #TS_ENT]
    ldr w12, [x0, #EN_ID]
    cmp w10, #0
    ccmp w11, w12, #0, ne
    cset w0, eq
    ret
; sound(x19 EN*, w1 sound, s3 volume, s4 pitch): Entity.playSound
sound:
    ldr w9, [x19, #E_PF]
    tbnz w9, #15, 9f                    ; Silent
    tbnz w1, #31, 9f
    WHERE x19
    ldr x0, [x19, #EN_LEVEL]
    b _lvl_sound
9:  ret
; event(x19 EN*, w1 GE_): Entity.gameEvent
event:
    ldr x0, [x19, #EN_LEVEL]
    mov x2, x19
    mov x3, #0
    mov w4, #-1
    WHERE x19
    b _ge_post
; pitch(x19 EN*, s8 span) -> s4 0.9 + nextFloat * span
pitch:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x19, #EN_RNG
    bl _lr_float
    LITS s1, 0x3f666666            ; 0.9
    fmul s0, s0, s8
    fadd s4, s0, s1
    ldp x29, x30, [sp], #16
    ret

; ================================================================ drinking (UseItemGoal, LivingEntity.updatingUsingItem)
dr_use:                                 ; dark outside and to be seen, or bright and not: only where there is a day
    ldr x9, [x0, #EN_LEVEL]
    ldr w9, [x9, #LVL_DIM]
    cbnz w9, 8f
    ADR x9, _spawn_env
    ldr w9, [x9, #SE_DARKEN]
    cmp w9, #4
    cset w9, ge                         ; dark
    ldr w10, [x0, #EN_FLAGS]
    tst w10, #EF2_INVISIBLE
    cset w10, ne
    ldr w11, [x3]
    cmp w9, w11
    ccmp w10, w11, #4, eq
    cset w0, ne
    ret
8:  mov w0, #0
    ret
dr_cont:
    ldr w9, [x0, #TV_USE]
    cmp w9, #0
    cset w0, gt
    ret
dr_start:
    GBEGIN
    add x0, x19, #EN_EQUIP
    bl _item_clear
    ldr w9, [x22]
    cbz w9, 1f
    ADR x1, tt+TT_SK
    add x0, x19, #EN_EQUIP
    bl _item_copy
    b 2f
1:  add x0, x19, #EN_EQUIP
    TT w1, TT_IMILK
    mov w2, #1
    bl _item_set
2:  mov w9, #1
    str w9, [x19, #TV_USE]
    mov w1, #GE_item_interact_start
    bl event
    LEAVE
dr_stop:
    GBEGIN
    add x0, x19, #EN_EQUIP
    bl _item_clear
    str wzr, [x19, #TV_USE]
    LITS s8, 0x3e4ccccd            ; 0.2
    bl pitch                            ; drawn from a silent one too
    ldr w9, [x22]
    TT w1, TT_SBACK
    TT w10, TT_SGONE
    cmp w9, #0
    csel w1, w10, w1, ne
    fmov s3, #1.0
    bl sound
    LEAVE
; drink(x19 EN*): one tick of it, before the AI
drink:
    ENTER
    ldr w20, [x19, #TV_USE]
    cbz w20, 9f
    ldr w9, [x19, #EN_EQUIP+SK_ITEM]
    ldr w11, [x19, #EN_EQUIP+SK_COUNT]
    TT w10, TT_IPOTION
    TT w21, TT_SPOTION
    mov w22, #1                         ; it is the potion
    cmp w9, w10
    b.eq 1f
    TT w10, TT_IMILK
    TT w21, TT_SMILK
    mov w22, #0
    cmp w9, w10
    b.ne 8f
1:  cmp w11, #0
    b.le 8f
    mov w9, #DRINK+1                    ; what is left
    sub w9, w9, w20
    cmp w20, #9                         ; more than 7 are over
    b.lo 2f
    tst w9, #3
    b.ne 2f
    bl gulp
2:  add w20, w20, #1
    str w20, [x19, #TV_USE]
    cmp w20, #DRINK
    b.le 9f
    bl gulp
    mov x0, x19
    cbz w22, 3f
    TT w1, TT_XINVIS
    bl _ent_remove_effect
    mov x0, x19
    TT w1, TT_XINVIS
    mov w2, #0
    mov w3, #3600
    mov w4, #6
    bl _ent_add_effect
    b 5f
3:  mov w23, #NEFF                      ; milk takes every effect away
4:  ldr w9, [x19, #E_NEFF]
    cbz w9, 5f
    ldr w1, [x19, #E_EFF]
    mov x0, x19
    bl _ent_remove_effect
    subs w23, w23, #1
    b.ne 4b
5:  mov w1, #GE_drink
    bl event
    str wzr, [x19, #TV_USE]
    mov w1, #GE_item_interact_finish
    bl event
    b 9f
8:  str wzr, [x19, #TV_USE]             ; the hand holds something else
9:  LEAVE
gulp:                                   ; w21 the sound
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str d8, [sp, #16]
    LITS s8, 0x3f800000            ; 1.0
    LITS s1, 0x3f666666            ; 0.9
    fsub s8, s8, s1
    bl pitch
    fmov s3, #0.5
    mov w1, w21
    bl sound
    ldr d8, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ================================================================ trading (TradeWithPlayerGoal, LookAtTradingPlayerGoal)
tw_use:
    GBEGIN TI_SIZE
    bl trading
    cbz w0, 9f
    ldr w9, [x19, #EN_FLAGS]
    mov w0, #0
    mov w10, #(EF2_ALIVE | EF2_GROUND)
    and w10, w9, w10
    cmp w10, #(EF2_ALIVE | EF2_GROUND)
    b.ne 9f
    tst w9, #EF2_INWATER
    b.ne 9f
    ldr w9, [x19, #EN_HURTTIME]
    cmp w9, #0
    b.gt 9f
    mov x0, #PLAYER
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    ldp d0, d1, [sp, #TI_POS]
    ldr d2, [sp, #TI_POS+16]
    bl far2
    fmov d1, #16.0
    fcmp d0, d1
    cset w0, ls
9:  LEAVE
tw_start:
    b _nav_stop
tl_use:
    b trading
tl_tick:
    GBEGIN TI_SIZE
    mov x0, #PLAYER
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    ldr d0, [sp, #TI_POS]
    ldr d1, [sp, #TI_EYEY]
    ldr d2, [sp, #TI_POS+16]
    mov x0, x19
    bl _ai_look_at
9:  LEAVE
; far2(x19 EN*, d0-d2) -> d0 squared distance. Leaf
far2:
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    ret

; ================================================================ where it goes (WanderToPositionGoal)
; away(x19 EN*, d6 distance) -> flags: pl = the middle of its block is that far or further. Leaf but for far2
away:
    str x30, [sp, #-16]!
    add x11, x19, #TV_TO
    ldp w9, w10, [x11]
    ldr w11, [x11, #8]
    fmov d3, #0.5
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    bl far2
    fmul d6, d6, d6
    fcmp d0, d6
    ldr x30, [sp], #16
    ret
wa_use:
    GBEGIN
    ldr w0, [x19, #TV_HAS]
    cbz w0, 9f
    fmov d6, #2.0
    bl away
    cset w0, pl
9:  LEAVE
wa_stop:
    str wzr, [x0, #TV_HAS]
    b _nav_stop
wa_tick:
    GBEGIN
    ldr w9, [x19, #TV_HAS]
    cbz w9, 9f
    mov x0, x19
    bl _nav_done
    cbz w0, 9f
    add x11, x19, #TV_TO
    ldp w9, w10, [x11]
    ldr w11, [x11, #8]
    scvtf d8, w9
    scvtf d9, w10
    scvtf d10, w11
    fmov d6, #10.0
    bl away
    b.mi 1f
    ldp d3, d4, [x19, #EN_POS]          ; ten blocks towards it
    ldr d5, [x19, #EN_POS+16]
    fsub d8, d8, d3
    fsub d9, d9, d4
    fsub d10, d10, d5
    fmul d0, d8, d8
    fmul d1, d9, d9
    fmul d2, d10, d10
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d0, d0
    DC d1, tk_tiny
    fmaxnm d0, d0, d1
    fmov d1, #10.0
.irp r, d8, d9, d10
    fdiv \r, \r, d0
    fmul \r, \r, d1
.endr
    fadd d8, d8, d3
    fadd d9, d9, d4
    fadd d10, d10, d5
1:  mov x0, x19
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    DC d3, tk_035
    bl _nav_move_to
9:  LEAVE

; ---------------------------------------------------------------- _gl_home: MoveTowardsRestrictionGoal. State: f64[3]
ho_use:
    GBEGIN 32
    mov w0, #0
    ldr w9, [x20, #AI_HOMER]
    cmn w9, #1
    b.eq 9f
    WHERE x19
    fcvtms w10, d0
    fcvtms w11, d1
    fcvtms w12, d2
    ldr w13, [x20, #AI_HOME]
    ldr w14, [x20, #AI_HOME+4]
    ldr w15, [x20, #AI_HOME+8]
    scvtf d0, w13
    scvtf d1, w14
    scvtf d2, w15
    sub w10, w10, w13
    sub w11, w11, w14
    sub w12, w12, w15
    smull x10, w10, w10
    smaddl x10, w11, w11, x10
    smaddl x10, w12, w12, x10
    smull x9, w9, w9
    cmp x10, x9
    b.lt 9f                             ; it is at home
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    stp d0, d1, [sp]
    str d2, [sp, #16]
    mov x0, x19
    mov w1, #16
    mov w2, #7
    mov x3, sp
    mov x4, x21
    DC d0, tk_right
    bl _ai_rand_towards
9:  LEAVE
ho_cont:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _nav_done
    eor w0, w0, #1
    ldp x29, x30, [sp], #16
    ret
ho_start:
    ldp d0, d1, [x2]
    ldr d2, [x2, #16]
    ldr d3, [x3]
    b _nav_move_to

; ================================================================ its tick
tr_tick:
    ENTER
    mov x19, x0
    ldr w9, [x19, #EN_FLAGS]
    mov w10, #(EF2_ALIVE | EF2_REMOVED)
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
    b.eq 1f
    mov x1, #0
    bl _ent_living_tick
    LEAVE
1:  ldr x20, [x19, #EN_AI]
    cbnz x20, 2f
    ADR x1, tr_spec
    bl _ai_new
2:  TT x9, TT_ETS
    ldr w10, [x19, #EN_TYPE]
    add x9, x9, x10, lsl #6
    ldr s0, [x9, #ET_SPEED]
    fcvt d0, s0
    mov x0, x19
    mov w1, #0
    bl _gc_attr_mob
    ldr x20, [x19, #EN_AI]
    cbz x20, 3f
    str d0, [x20, #AI_SPEEDATTR]
3:  bl ambient
    bl drink
    ADR x1, _ai_step
    cmp x20, #0
    csel x1, x1, xzr, ne
    mov x0, x19
    bl _ent_living_tick
    ldr w9, [x19, #TV_DELAY]            ; maybeDespawn
    cmp w9, #0
    b.le 9f
    mov x0, x19
    bl trading
    cbnz w0, 9f
    ldr w9, [x19, #TV_DELAY]
    subs w9, w9, #1
    str w9, [x19, #TV_DELAY]
    b.ne 9f
    ldr w9, [x19, #EN_FLAGS]
    tbnz w9, #15, 9f
    mov x0, x19
    bl _ent_remove
9:  LEAVE
; ambient(x19): Mob.baseTick's sound every 80 ticks or so
ambient:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x19, #EN_RNG
    mov w1, #1000
    bl _lr_bound
    ldr w9, [x19, #TV_AMB]
    add w10, w9, #1
    str w10, [x19, #TV_AMB]
    cmp w0, w9
    b.ge 9f
    mov w9, #-80
    str w9, [x19, #TV_AMB]
    ldr w9, [x19, #E_PF]
    tbnz w9, #15, 9f
    mov x0, x19
    bl _ent_voice_pitch
    fmov s4, s0
    fmov s3, #1.0
    mov x0, x19
    bl trading
    TT w1, TT_SAMB
    TT w9, TT_STRADE
    cmp w0, #0
    csel w1, w9, w1, ne
    bl sound
9:  ldp x29, x30, [sp], #16
    ret
; tr_hurt(EN*, w1 damage type, s0 amount, x2 attacker) -> w0: the living rules; a hurt sound puts the ambient sound off
tr_hurt:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ldr w20, [x0, #EN_HURTTIME]         ; a mark: a hit outside the cooldown writes its own time over it
    mov w9, #-1
    str w9, [x0, #EN_HURTTIME]
    bl _ent_living_hurt
    ldr w9, [x19, #EN_HURTTIME]
    cmn w9, #1
    b.ne 1f
    str w20, [x19, #EN_HURTTIME]
    b 9f
1:  ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    b.ls 9f
    mov w9, #-80
    str w9, [x19, #TV_AMB]
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
tr_death:
    b _ai_free

FN _trd_visit
    ENTER
    mov x19, x0
    mov x20, x1
    MOV32 w9, 48000
    str w9, [x19, #TV_DELAY]
    mov w9, #1
    str w9, [x19, #TV_HAS]
    ldr x9, [x20]
    ldr w10, [x20, #8]
    add x11, x19, #TV_TO
    str x9, [x11]
    str w10, [x11, #8]
    mov w2, #16
    bl home
    LEAVE
; home(x19 EN*, x20 const i32 at[3], w2 radius)
home:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w2, [sp, #16]
    ldr x9, [x19, #EN_AI]
    cbnz x9, 1f
    mov x0, x19
    ADR x1, tr_spec
    bl _ai_new
    ldr x9, [x19, #EN_AI]
    cbz x9, 9f
1:  ldp w10, w11, [x20]
    ldr w12, [x20, #8]
    str w10, [x9, #AI_HOME]
    str w11, [x9, #AI_HOME+4]
    str w12, [x9, #AI_HOME+8]
    ldr w10, [sp, #16]
    str w10, [x9, #AI_HOMER]
9:  ldp x29, x30, [sp], #32
    ret

; ================================================================ saving
.set RD_POS, NV_SIZE
tr_read:                                ; (EN*, const NV*)
    ENTER NV_SIZE+16
    mov x19, x0
    mov x21, x1
    bl _vil_trades_read
    mov x0, sp
    mov x1, x21
    CSTR x2, "DespawnDelay"
    bl _nbtr_get
    mov w9, #0
    cbz w0, 1f
    mov x0, sp
    bl _nbtr_int
    mov w9, w0
1:  str w9, [x19, #TV_DELAY]
    CSTR x2, "wander_target"
    bl ints
    str w0, [x19, #TV_HAS]
    cbz w0, 2f
    ldr x9, [sp, #RD_POS]
    ldr w10, [sp, #RD_POS+8]
    add x11, x19, #TV_TO
    str x9, [x11]
    str w10, [x11, #8]
2:  CSTR x2, "home_pos"
    bl ints
    cbz w0, 9f
    mov x0, sp
    mov x1, x21
    CSTR x2, "home_radius"
    bl _nbtr_get
    cbz w0, 9f
    mov x0, sp
    bl _nbtr_int
    mov w2, w0
    add x20, sp, #RD_POS
    bl home
9:  LEAVE
; ints(x2 key) -> w0 1: three numbers of tr_read's compound x21 to its RD_POS
ints:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, sp, #16
    mov x1, x21
    bl _nbtr_get
    cbz w0, 9f
    ldr w9, [sp, #16+NV_TYPE]
    ldr w10, [sp, #16+NV_COUNT]
    cmp w9, #TAG_INTS
    ccmp w10, #3, #0, eq
    mov w0, #0
    b.ne 9f
    ldr x9, [sp, #16+NV_PTR]
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    rev w10, w10
    rev w11, w11
    rev w12, w12
    stp w10, w11, [sp, #16+RD_POS]
    str w12, [sp, #16+RD_POS+8]
    mov w0, #1
9:  ldp x29, x30, [sp], #16
    ret
tr_write:                               ; (EN*, NW*)
    ENTER
    mov x19, x0
    mov x20, x1
    bl _vil_trades_write
    mov x0, x20
    CSTR x1, "DespawnDelay"
    ldrsw x2, [x19, #TV_DELAY]
    bl _nbtw_int
    ldr w9, [x19, #TV_HAS]
    cbz w9, 1f
    mov x0, x20
    CSTR x1, "wander_target"
    add x2, x19, #TV_TO
    mov w3, #3
    bl _nbtw_ints
1:  ldr x21, [x19, #EN_AI]
    cbz x21, 9f
    ldrsw x2, [x21, #AI_HOMER]
    cmn w2, #1
    b.eq 9f
    mov x0, x20
    CSTR x1, "home_radius"
    bl _nbtw_int
    mov x0, x20
    CSTR x1, "home_pos"
    add x2, x21, #AI_HOME
    mov w3, #3
    bl _nbtw_ints
9:  LEAVE

; ================================================================ the start
.macro LOOKED fn, off, name
    .section __TEXT,__cstring,cstring_literals
881: .asciz "minecraft:\name"
    .section __DATA,__const
    .quad \fn, \off, 881b
.endm
.macro NAMES n:vararg
    .irp x, \n
    .section __TEXT,__cstring,cstring_literals
881: .asciz "minecraft:\x"
    .section __DATA,__const
    .quad 881b
    .endr
    .quad 0
.endm
.section __DATA,__const
.p2align 3
tt_ids:
    LOOKED _ent_find, TT_TYPE, "wandering_trader"
    LOOKED _item_find, TT_IPOTION, "potion"
    LOOKED _item_find, TT_IMILK, "milk_bucket"
    LOOKED _eff_find, TT_XINVIS, "invisibility"
    LOOKED _snd_find, TT_SAMB, "entity.wandering_trader.ambient"
    LOOKED _snd_find, TT_STRADE, "entity.wandering_trader.trade"
    LOOKED _snd_find, TT_SPOTION, "entity.wandering_trader.drink_potion"
    LOOKED _snd_find, TT_SMILK, "entity.wandering_trader.drink_milk"
    LOOKED _snd_find, TT_SGONE, "entity.wandering_trader.disappeared"
    LOOKED _snd_find, TT_SBACK, "entity.wandering_trader.reappeared"
    .quad 0
tn_zombie:      NAMES zombie, husk, drowned, zombie_villager, zombified_piglin
.irp n, evoker, vindicator, vex, pillager, illusioner, zoglin
tn_\n:          NAMES \n
.endr
.text
FN _trd_init
    ENTER NV_SIZE+48
    ADR x28, tt
    ldr w9, [x28, #TT_READY]
    cbnz w9, 9f
    ADR x19, tt_ids
1:  ldp x20, x21, [x19], #16
    cbz x20, 2f
    ldr x0, [x19], #8
    blr x20
    str w0, [x28, x21]
    b 1b
2:
.irp n, zombie, evoker, vindicator, vex, pillager, illusioner, zoglin
    ADR x0, tt_\n
    ADR x1, tn_\n
    bl _ai_types
.endr
    add x0, x28, #TT_SK
    ldr w1, [x28, #TT_IPOTION]
    mov w2, #1
    bl _item_set
    mov x0, sp
    bl _nbtw_init
    CSTR x0, "[potion_contents={potion:'minecraft:invisibility'}]"
    mov x1, sp
    bl _snbt_comps
    cbz w0, 3f
    add x0, sp, #48
    ldp x1, x2, [sp, #NW_BUF]
    bl _nbtr_root
    add x0, x28, #TT_SK
    add x1, sp, #48
    bl _item_comp_set
3:  mov x0, sp
    bl _nbtw_free
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    str x0, [x28, #TT_ETS]
    cbz x0, 9f
    ldr w0, [x28, #TT_TYPE]
    tbnz w0, #31, 9f
    ADR x1, tr_tick
    ADR x2, tr_hurt
    ADR x3, tr_death
    bl _ent_register
    CSTR x0, "wandering_trader"
    ADR x1, tr_read
    ADR x2, tr_write
    mov w3, #0
    bl _entsave_register_named
    mov w9, #1
    str w9, [x28, #TT_READY]
9:  LEAVE
