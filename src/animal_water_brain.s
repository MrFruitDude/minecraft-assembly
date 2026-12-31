; The brain of the animals that have no goals but memories, sensors and behaviours: axolotl and tadpole here; ghastling,
; sniffer and copper golem can bring their own lists. Ported from reference/horizon
; crates/horizon-client/src/mobs/animal_brain.rs and axolotl.rs.
;
; A species is one BK record: a list of behaviours in the order of their priority, its sensors, and a few functions.
;   _brain_init(EN*, const BK*)     in the constructor, after _ai_new. One draw of 20 per sensor from the mob's random
;   _brain_tick(EN*, AI*)           as SP_CUSTOM of its SP record
;   _brain_stop(EN*)                every behaviour stops, everything is forgotten (a ghastling grew up)
; Nothing is allocated: the state lies in the part of the AI record that holds target goals, and what it sees where
; the ninth and later goals would be. So an animal with a brain has no target goals and at most eight goals.
;
; Every function of a behaviour, sensor or species is called with x19 EN*, x20 AI*, x21 BR*, x22 BE* its state,
; x23 BD* its entry of the list, x24 the game time, x25 BK*, and must keep x19 to x28. The _br_* helpers want the
; same registers. Another file gets only the constants with
;     .set BRAIN_DEFS_ONLY, 1
;     .include "../animal_water_brain.s"
.set AI_DEFS_ONLY, 1
.include "../aicore.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"

.ifndef BRAIN_INC
.set BRAIN_INC, 1
; ---------------------------------------------------------------- memories: bits of BR_HAVE
.set M_VIS, 0           ; what it sees was scanned
.set M_VPLAYER, 1       ; nearest visible player
.set M_TPLAYER, 2       ; the player holds its food
.set M_ADULT, 3
.set M_WALK, 4
.set M_LOOK, 5
.set M_BREED, 6
.set M_PATH, 7
.set M_HURT, 8          ; hurt_by; BR_HURTP says whether that makes it panic
.set M_HURTBY, 9        ; hurt_by_entity
.set M_CANT, 10         ; cant_reach_walk_target_since
.set M_TEMPTCD, 11
.set M_PANIC, 12
.set M_PREY, 13         ; nearest_attackable
.set M_ATTACK, 14
.set M_ATTCD, 15        ; attack_cooling_down
.set M_HUNTCD, 16       ; has_hunting_cooldown
.set M_DEAD, 17         ; play_dead_ticks
.set M_FREE, 18         ; from here on for a species' own: its values in BR_OWN

; ---------------------------------------------------------------- TR: a position tracker, 32 bytes
.set TR_WHO, 0          ; WH
.set TR_FLAGS, 16       ; u32 TRF_*
.set TR_BLOCK, 20       ; i32[3]
.set TR_SIZE, 32
.set TRF_ENT, 1         ; an entity, else a block
.set TRF_EYE, 2         ; looks at its eyes
.set TRF_BEYE, 4        ; walks to the block of its eyes

; ---------------------------------------------------------------- BR: the state, at AI_TARGETS of the AI record
.set BR_KIND, 0         ; const BK*
.set BR_ACT, 8          ; i32 ACT_*
.set BR_HAVE, 12        ; u32 1 << M_*
.set BR_TTL, 16         ; u32 those that run out
.set BR_NVIS, 20        ; u32 entries in what it sees
.set BR_SENS, 32        ; i32[8] ticks to each sensor's next look
.set BR_TTLS, 64        ; i64[32]
.set BR_PREY, 320       ; WH each
.set BR_ATTACK, 336
.set BR_BREED, 352
.set BR_ADULT, 368
.set BR_HURTBY, 384
.set BR_WALK, 416       ; TR
.set BR_WSPD, 448       ; f32
.set BR_WCLOSE, 452     ; i32
.set BR_LOOK, 456       ; TR
.set BR_DEADT, 488      ; i32 play_dead_ticks
.set BR_TEMPTCD, 492    ; i32
.set BR_CANT, 496       ; i64
.set BR_HURTP, 504      ; u32
.set BR_SINKCD, 508     ; i32 MoveToTargetSink: cooldown, its last target, there is one, it has a path, speed
.set BR_SINKT, 512      ; i32[3]
.set BR_SINKHAS, 524
.set BR_SINKPATH, 528
.set BR_SINKSPD, 532    ; f32
.set BR_OWN, 536        ; 40 bytes for the species
.set BR_E, 576          ; BE[30]
.set BR_SIZE, 1536
.set BR_MAXE, 30

; BE: the state of one entry, 32 bytes
.set BE_RUN, 0          ; u32
.set BE_AUX, 4          ; i32
.set BE_END, 8          ; i64 the last tick it may run
.set BE_X, 16           ; i64 a gate's random, or for the behaviour
.set BE_ORDER, 24       ; u8[8] a gate's order
.set BE_SIZE, 32
.set BE_SHIFT, 5

; ---------------------------------------------------------------- BV: a behaviour
.set BV_START, 0        ; fn() -> w0 1: it runs now
.set BV_TICK, 8         ; fn() -> w0 0: it stops
.set BV_STOP, 16        ; fn() or 0
.set BV_FLAGS, 24
.set BV_SIZE, 32
.set BVF_ONCE, 1        ; a trigger: over in the same tick
.set BVF_NOTIME, 2      ; its time never runs out
.set BVF_GATE, 4

; BD: an entry of a list, 48 bytes
.set BD_BV, 0
.set BD_ACT, 8          ; i32 ACT_*
.set BD_MIN, 12         ; i32 how long it runs. A gate: GTF_*
.set BD_MAX, 16         ; i32. A gate: memory that must be missing + 1, 0 = none
.set BD_SPEED, 20       ; f32
.set BD_A, 24           ; i32 for the behaviour. A gate: index of its first child in the list
.set BD_B, 28           ; i32. A gate: how many
.set BD_FN, 32
.set BD_WEIGHT, 40      ; i32 a gate's child
.set BD_SIZE, 48
.set GTF_SHUFFLE, 1
.set GTF_ALL, 2

.set ACT_KID, -2        ; a gate's child: never started from the list itself
.set ACT_CORE, -1
.set ACT_IDLE, 0
.set ACT_FIGHT, 1
.set ACT_DEAD, 2
.set ACT_PANIC, 3
.set ACT_OWN, 4

; BK: a species
.set BK_LIST, 0         ; const BD*
.set BK_SENSORS, 8      ; fn*[], each every 20 ticks
.set BK_SPEED, 16       ; fn(w0 0 towards food, 1 after an adult or prey) -> s0
.set BK_ACTIVITY, 24    ; fn(): updateActivity, or 0
.set BK_POST, 32        ; fn(): after everything, or 0
.set BK_FOOD, 40        ; fn(w0 item id) -> w0
.set BK_BREED, 48       ; fn(EN* parent, EN* partner): the child, both rest
.set BK_MATE, 56        ; fn(EN* other) -> w0 more conditions, or 0
.set BK_RESET, 64       ; fn() when it starts to panic or to mate, or 0
.set BK_NTOP, 72        ; i32 entries that stand for themselves, and all of them
.set BK_NALL, 76
.set BK_NSENS, 80       ; i32
.set BK_FLAGS, 84       ; u32 BKF_*
.set BK_TCLOSE, 88      ; f32 how near to the food it comes, from how far it sees it
.set BK_TRANGE, 92
.set BK_AMIN, 96        ; f32 a baby nearer than this to its adult stays
.set BK_ACLOSE, 100     ; i32
.set BK_BSPEED, 104     ; f32 to its partner
.set BK_LMIN, 108       ; i32 LookAtPlayerSometimes: ticks from, how many different ones
.set BK_LSPAN, 112
.set BK_SIZE, 120
.set BKF_EYES, 1        ; a baby follows the eyes of its adult

.macro BD beh, act, min=0, max=0, speed=0, a=0, b=0, weight=1, fn=0
    .quad \beh
    .long \act, \min, \max
    .float \speed
    .long \a, \b
    .quad \fn
    .long \weight, 0
.endm
; Tests, sets and clears one memory. Clobber w9, w10
.macro HAVE m, yes
    ldr w9, [x21, #BR_HAVE]
    tbnz w9, #\m, \yes
.endm
.macro LACKS m, no
    ldr w9, [x21, #BR_HAVE]
    tbz w9, #\m, \no
.endm
.macro MSET m                       ; for good
    ldp w9, w10, [x21, #BR_HAVE]
    orr w9, w9, #(1 << \m)
    bic w10, w10, #(1 << \m)
    stp w9, w10, [x21, #BR_HAVE]
.endm
.macro MCLR m
    ldp w9, w10, [x21, #BR_HAVE]
    bic w9, w9, #(1 << \m)
    bic w10, w10, #(1 << \m)
    stp w9, w10, [x21, #BR_HAVE]
.endm
.macro MTTL m, x                    ; for x ticks
    str \x, [x21, #BR_TTLS + 8*\m]
    ldp w9, w10, [x21, #BR_HAVE]
    orr w9, w9, #(1 << \m)
    orr w10, w10, #(1 << \m)
    stp w9, w10, [x21, #BR_HAVE]
.endm
.endif

.ifndef BRAIN_DEFS_ONLY
.macro FS s, bits                   ; f32 constant, clobbers w16
    MOV32 w16, \bits
    fmov \s, w16
.endm
.macro FD d, bits
    MOV64 x16, \bits
    fmov \d, x16
.endm
.macro IN                           ; a small frame: only x30
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.endm
.macro OUT
    ldp x29, x30, [sp], #16
    ret
.endm
.macro BVDEF name, start, tick, stop, flags=0
\name: .quad \start, \tick, \stop, \flags
.endm
.set VISMAX, 192
.set AI_VIS, AI_GOALS + 8*128       ; {who u64, id i32, u32 0 not looked, 1 hidden, 2 seen}

.set PB_FLAGS, 1                    ; path.s
.set PB_TOP, 4
.set PBF_FWATER, 8
.set PBF_FLAVA, 16
.set PBF_AIR, 32
.set PBF_WBLOCK, 64

.section __DATA,__const
.p2align 3
    BVDEF _bv_gate, Lgate_start, Lgate_tick, Lgate_stop, BVF_GATE
    BVDEF _bv_look, Llook_start, Llook_tick, Llook_stop                 ; LookAtTargetSink
    BVDEF _bv_move, Lmove_start, Lmove_tick, Lmove_stop                 ; MoveToTargetSink
    BVDEF _bv_count, Lcount_start, Lcount_tick, Lcount_stop, BVF_NOTIME ; CountDownCooldownTicks: a memory, b its i32 in BR
    BVDEF _bv_love, Llove_start, Llove_tick, Llove_stop, BVF_NOTIME     ; AnimalMakeLove
    BVDEF _bv_tempt, Ltempt_start, Ltempt_tick, Ltempt_stop, BVF_NOTIME ; FollowTemptation: a 1 = to the eyes
    BVDEF _bv_panic, Lpanic_start, Lpanic_tick, Lpanic_stop             ; AnimalPanic: a 1 = flies
    BVDEF _bv_swim, Lfloats, Lswim_tick, 0                              ; Swim
    BVDEF _bv_sometimes, Lsome_start, 0, 0, BVF_ONCE                    ; SetEntityLookTargetSometimes
    BVDEF _bv_seeplayer, Lsee_start, 0, 0, BVF_ONCE                     ; SetEntityLookTarget
    BVDEF _bv_stroll, Lstroll_start, 0, 0, BVF_ONCE                     ; RandomStroll: a 1 = flies, b 1 = not in water
    BVDEF _bv_adult, Ladult_start, 0, 0, BVF_ONCE                       ; BabyFollowAdult: a 1 = a player
    BVDEF _bv_walklook, Lwalklook_start, 0, 0, BVF_ONCE                 ; SetWalkTargetFromLookTarget: a = close
    BVDEF _bv_nothing, Lyes, Lyes, 0                                    ; DoNothing
.globl _bv_gate, _bv_look, _bv_move, _bv_count, _bv_love, _bv_tempt, _bv_panic, _bv_swim, _bv_sometimes, _bv_seeplayer
.globl _bv_stroll, _bv_adult, _bv_walklook, _bv_nothing
; axolotl and tadpole
    BVDEF Lbv_playdead, Lpd_start, Lpd_tick, 0
    BVDEF Lbv_validate, Lvalidate, 0, 0, BVF_ONCE
    BVDEF Lbv_nodead, Lnodead, 0, 0, BVF_ONCE
    BVDEF Lbv_stopattack, Lstopattack, 0, 0, BVF_ONCE
    BVDEF Lbv_chase, Lchase, 0, 0, BVF_ONCE
    BVDEF Lbv_bite, Lbite, 0, 0, BVF_ONCE
    BVDEF Lbv_noattack, Lnoattack, 0, 0, BVF_ONCE
    BVDEF Lbv_startattack, Lstartattack, 0, 0, BVF_ONCE
    BVDEF Lbv_liquid, Lliquid, 0, 0, BVF_ONCE
    BVDEF Lbv_swimstroll, Lswimstroll, 0, 0, BVF_ONCE
    BVDEF Lbv_axolook, Laxolook, 0, 0, BVF_ONCE
    BVDEF Lbv_inwater, Linwater, 0, 0, BVF_ONCE
    BVDEF Lbv_onground, Longround, 0, 0, BVF_ONCE

; AxolotlAi, by priority; the activities of one priority as their slots come
Laxo_list:
    BD _bv_look, ACT_CORE, 45, 90
    BD _bv_sometimes, ACT_IDLE
    BD Lbv_stopattack, ACT_FIGHT
    BD Lbv_playdead, ACT_DEAD, 200, 200
    BD _bv_move, ACT_CORE, 150, 250
    BD _bv_love, ACT_IDLE, 110, 110
    BD Lbv_chase, ACT_FIGHT
    BD Lbv_nodead, ACT_DEAD
    BD Lbv_validate, ACT_CORE
    BD _bv_gate, ACT_IDLE, GTF_SHUFFLE, 0, 0, 16, 2
    BD Lbv_bite, ACT_FIGHT
    BD _bv_count, ACT_CORE, 60, 60, 0, M_TEMPTCD, BR_TEMPTCD
    BD Lbv_startattack, ACT_IDLE
    BD Lbv_liquid, ACT_IDLE
    BD Lbv_noattack, ACT_FIGHT
    BD _bv_gate, ACT_IDLE, GTF_ALL, M_WALK+1, 0, 18, 5
    BD _bv_tempt, ACT_KID, 60, 60           ; 16
    BD _bv_adult, ACT_KID
    BD Lbv_swimstroll, ACT_KID              ; 18
    BD _bv_stroll, ACT_KID, 0, 0, 0.15, 0, 1
    BD Lbv_axolook, ACT_KID
    BD Lbv_inwater, ACT_KID
    BD Lbv_onground, ACT_KID
Laxo_sensors: .quad _bs_living, _bs_adult, _bs_hurt, Lbs_prey, _bs_tempt
.globl _brain_axolotl, _brain_tadpole
_brain_axolotl:
    .quad Laxo_list, Laxo_sensors, Laxo_speed, Laxo_activity, Laxo_post, _awater_food, _awater_breed, 0, 0
    .long 16, 23, 5, 0
    .float 2.5, 10.0, 5.0
    .long 4
    .float 0.2
    .long 30, 31, 0
; TadpoleAi
Ltad_list:
    BD _bv_panic, ACT_CORE, 100, 120, 2.0
    BD _bv_sometimes, ACT_IDLE
    BD _bv_look, ACT_CORE, 45, 90
    BD _bv_tempt, ACT_IDLE, 60, 60
    BD _bv_move, ACT_CORE, 150, 250
    BD _bv_gate, ACT_IDLE, GTF_ALL, M_WALK+1, 0, 7, 3
    BD _bv_count, ACT_CORE, 60, 60, 0, M_TEMPTCD, BR_TEMPTCD
    BD Lbv_swimstroll, ACT_KID              ; 7
    BD _bv_walklook, ACT_KID, 0, 0, 0.5, 3
    BD Lbv_inwater, ACT_KID
Ltad_sensors: .quad _bs_living, _bs_players, _bs_hurt, _bs_tempt
_brain_tadpole:
    .quad Ltad_list, Ltad_sensors, Lfast, 0, 0, _awater_food, 0, 0, 0
    .long 7, 10, 4, 0
    .float 2.5, 10.0, 3.0
    .long 2
    .float 1.0
    .long 30, 31, 0

.zerofill __DATA,__bss,Lb_panic,4,2         ; damage tag panic_causes
.zerofill __DATA,__bss,Lb_hostile,4,2       ; entity tags axolotl_always_hostiles, axolotl_hunt_targets
.zerofill __DATA,__bss,Lb_hunt,4,2
.set KILLS, 16
.zerofill __DATA,__bss,Lb_kills,4+4*KILLS,2 ; u32 count, i32 ids of what the player killed last
.zerofill __DATA,__bss,Lb_regen,4,2         ; effect regeneration
; Set by alive.s, optional: an axolotl helps the player who killed its prey. fn(): regeneration, no mining fatigue
.globl _brain_support_fn
.zerofill __DATA,__bss,_brain_support_fn,8,3
.text
.p2align 2

; _brain_setup(): the tags, once
FN _brain_setup
    IN
.macro BTAG reg, name, at
    mov w0, #\reg
    CSTR x1, "minecraft:\name"
    bl _tag_find
    ADR x9, \at
    str w0, [x9]
.endm
    BTAG 5, panic_causes, Lb_panic
    BTAG 2, axolotl_always_hostiles, Lb_hostile
    BTAG 2, axolotl_hunt_targets, Lb_hunt
    CSTR x0, "minecraft:mob_effect"
    CSTR x1, "minecraft:regeneration"
    bl _reg_find
    ADR x9, Lb_regen
    str w0, [x9]
    OUT

; _brain_init(EN*, const BK*)
FN _brain_init
    ENTER
    mov x19, x0
    mov x25, x1
    ldr x20, [x0, #EN_AI]
    cbz x20, 9f
    mov w9, #AI_TARGETS
    add x21, x20, x9
    mov x0, x21
    mov w1, #BR_SIZE
    bl _bzero
    str x25, [x21]
    ldr w26, [x25, #BK_NSENS]
    add x27, x21, #BR_SENS
1:  add x0, x19, #EN_RNG
    mov w1, #20
    bl _lr_bound
    str w0, [x27], #4
    subs w26, w26, #1
    b.ne 1b
    ; the gates: LegacyRandom of its id, and the order they were written in
    ldr w26, [x25, #BK_NALL]
    ldr x23, [x25, #BK_LIST]
    add x22, x21, #BR_E
    MOV64 x10, 0x0706050403020100
    MOV64 x11, 0x5deece66d
    ldr w12, [x19, #EN_ID]
    eor x12, x12, x11
2:  ldr x9, [x23], #BD_SIZE
    ldr w9, [x9, #BV_FLAGS]
    tst w9, #BVF_GATE
    b.eq 3f
    stp x12, x10, [x22, #BE_X]
3:  add x22, x22, #BE_SIZE
    subs w26, w26, #1
    b.ne 2b
9:  LEAVE

; _brain_of(EN*) -> x0 BR* or 0. Leaf, clobbers x9
FN _brain_of
    ldr x0, [x0, #EN_AI]
    cbz x0, 1f
    mov w9, #AI_TARGETS
    add x0, x0, x9
    ldr x9, [x0]
    cmp x9, #0
    csel x0, x0, xzr, ne
1:  ret

; regs: x19 EN* -> x20, x21, x24, x25; eq when it has no brain
.macro BRREGS none
    ldr x20, [x19, #EN_AI]
    cbz x20, \none
    mov w9, #AI_TARGETS
    add x21, x20, x9
    ldr x25, [x21]
    cbz x25, \none
    ldr x9, [x19, #EN_LEVEL]
    ldr x24, [x9, #LVL_TIME]
.endm

; _brain_tick(EN*, AI*): Brain.tick, then updateActivity
FN _brain_tick
    ENTER
    mov x19, x0
    BRREGS 9f
    ldr w26, [x21, #BR_TTL]             ; forgetOutdatedMemories
1:  cbz w26, 3f
    rbit w27, w26
    clz w27, w27
    sub w9, w26, #1
    and w26, w26, w9
    add x10, x21, #BR_TTLS
    ldr x9, [x10, w27, uxtw #3]
    subs x9, x9, #1
    b.lt 2f
    str x9, [x10, w27, uxtw #3]
    b 1b
2:  mov w11, #1
    lsl w11, w11, w27
    ldp w9, w10, [x21, #BR_HAVE]
    bic w9, w9, w11
    bic w10, w10, w11
    stp w9, w10, [x21, #BR_HAVE]
    b 1b
3:  mov w26, #0                         ; sensors
4:  add x9, x21, #BR_SENS
    ldr w10, [x9, w26, uxtw #2]
    subs w10, w10, #1
    mov w11, #20
    csel w11, w10, w11, gt
    str w11, [x9, w26, uxtw #2]
    b.gt 5f
    ldr x9, [x25, #BK_SENSORS]
    ldr x9, [x9, w26, uxtw #3]
    blr x9
5:  add w26, w26, #1
    ldr w9, [x25, #BK_NSENS]
    cmp w26, w9
    b.lo 4b
    ldr w26, [x25, #BK_NTOP]            ; startEachNonRunningBehavior
    ldr x23, [x25, #BK_LIST]
    add x22, x21, #BR_E
6:  ldr w9, [x23, #BD_ACT]
    ldr w10, [x21, #BR_ACT]
    cmn w9, #1
    ccmp w9, w10, #4, ne
    b.ne 7f
    ldr w9, [x22, #BE_RUN]
    cbnz w9, 7f
    bl Lstart
7:  add x22, x22, #BE_SIZE
    add x23, x23, #BD_SIZE
    subs w26, w26, #1
    b.ne 6b
    ldr w26, [x25, #BK_NTOP]            ; tickEachRunningBehavior
    ldr x23, [x25, #BK_LIST]
    add x22, x21, #BR_E
8:  ldr w9, [x22, #BE_RUN]
    cbz w9, 81f
    bl Ltick
81: add x22, x22, #BE_SIZE
    add x23, x23, #BD_SIZE
    subs w26, w26, #1
    b.ne 8b
    ldr x9, [x25, #BK_ACTIVITY]
    cbz x9, 82f
    blr x9
82: ldr w9, [x21, #BR_HAVE]             ; isPanicking
    ldr w10, [x20, #AI_FLAGS]
    and w11, w10, #~AIF_PANIC
    orr w10, w10, #AIF_PANIC
    tst w9, #(1 << M_PANIC)
    csel w10, w10, w11, ne
    str w10, [x20, #AI_FLAGS]
    ldr x9, [x25, #BK_POST]
    cbz x9, 9f
    blr x9
9:  LEAVE

; _brain_stop(EN*): Brain.stopAll, and nothing is remembered
FN _brain_stop
    ENTER
    mov x19, x0
    BRREGS 9f
    ldr w26, [x25, #BK_NTOP]
    ldr x23, [x25, #BK_LIST]
    add x22, x21, #BR_E
1:  ldr w9, [x22, #BE_RUN]
    cbz w9, 2f
    bl Lstop
2:  add x22, x22, #BE_SIZE
    add x23, x23, #BD_SIZE
    subs w26, w26, #1
    b.ne 1b
    stp wzr, wzr, [x21, #BR_HAVE]
    str wzr, [x21, #BR_NVIS]
    mov x0, x19
    bl _nav_stop
9:  LEAVE

; start(x22, x23) -> w0 1: Behavior.tryStart: the end is drawn from the level's random
Lstart:
    IN
    ldr x9, [x23, #BD_BV]
    ldr x9, [x9, #BV_START]
    blr x9
    cbz w0, 9f
    ldr x9, [x23, #BD_BV]
    ldr w9, [x9, #BV_FLAGS]
    tst w9, #BVF_GATE
    b.ne 8f
    tst w9, #BVF_ONCE
    b.ne 7f
    ldr x0, [x19, #EN_LEVEL]
    add x0, x0, #LVL_RNG
    ldp w9, w1, [x23, #BD_MIN]
    sub w1, w1, w9
    add w1, w1, #1
    bl _lr_bound
    ldr w9, [x23, #BD_MIN]
    add w0, w0, w9
    add x0, x24, w0, sxtw
    str x0, [x22, #BE_END]
7:  mov w9, #1
    str w9, [x22, #BE_RUN]
8:  mov w0, #1
9:  OUT

; tick(x22, x23): tickOrStop
Ltick:
    ldr x9, [x23, #BD_BV]
    ldr w10, [x9, #BV_FLAGS]
    tst w10, #BVF_ONCE
    b.ne 2f
    ldr x11, [x9, #BV_TICK]
    tst w10, #BVF_GATE
    b.ne 3f
    tst w10, #BVF_NOTIME
    b.ne 1f
    ldr x9, [x22, #BE_END]
    cmp x24, x9
    b.gt Lstop
1:  IN
    blr x11
    ldp x29, x30, [sp], #16
    cbz w0, Lstop
    ret
2:  str wzr, [x22, #BE_RUN]
    ret
3:  br x11
Lstop:
    str wzr, [x22, #BE_RUN]
    ldr x9, [x23, #BD_BV]
    ldr x9, [x9, #BV_STOP]
    cbz x9, 1f
    br x9
1:  ret

; ---------------------------------------------------------------- gates: GateBehavior, RunOne
.set GW, 0                          ; f64[8] weights
.set GPOS, 64
.set GN, 68
.set GFLAG, 72
; kids: x26 their entries, x27 their states, x28 the gate's own state
.macro KIDS
    mov x28, x22
    ldp w9, w10, [x23, #BD_A]
    str w10, [sp, #GN]
    str wzr, [sp, #GPOS]
    ldr w10, [x23, #BD_MIN]
    str w10, [sp, #GFLAG]
    mov w10, #BD_SIZE
    ldr x26, [x25, #BK_LIST]
    umaddl x26, w9, w10, x26
    add x27, x21, #BR_E
    add x27, x27, w9, uxtw #BE_SHIFT - 1
    add x27, x27, w9, uxtw #BE_SHIFT - 1
.endm
; next(): x22, x23 = the next child in order; to \none after the last
.macro NEXTKID none
    ldp w9, w10, [sp, #GPOS]
    cmp w9, w10
    b.hs \none
    add w10, w9, #1
    str w10, [sp, #GPOS]
    add x10, x28, #BE_ORDER
    ldrb w9, [x10, w9, uxtw]
    mov w10, #BD_SIZE
    umaddl x23, w9, w10, x26
    add x22, x27, x9, lsl #BE_SHIFT
.endm
Lgate_start:
    ldr w9, [x23, #BD_MAX]
    cbz w9, 1f
    sub w9, w9, #1
    ldr w10, [x21, #BR_HAVE]
    lsr w10, w10, w9
    tbz w10, #0, 1f
    mov w0, #0
    ret
1:  ENTER 80
    KIDS
    mov w9, #1
    str w9, [x28, #BE_RUN]
    ldr w9, [sp, #GFLAG]
    tbz w9, #0, 5f
2:  NEXTKID 3f                          ; ShufflingList.shuffle: a fresh weight each, -r^(1/weight)
    MOV64 x10, 0x5deece66d
    ldr x9, [x28, #BE_X]
    mul x9, x9, x10
    add x9, x9, #11
    and x9, x9, #0xffffffffffff
    str x9, [x28, #BE_X]
    lsr x9, x9, #24                     ; nextFloat: 24 bits
    scvtf s0, w9
    FS s1, 0x33800000
    fmul s0, s0, s1
    fcvt d0, s0
    ldr w9, [x23, #BD_WEIGHT]
    cmp w9, #1
    b.eq 21f
    scvtf s1, w9
    fmov s2, #1.0
    fdiv s1, s2, s1
    fcvt d1, s1
    bl _pow
21: fneg d0, d0
    ldr w9, [sp, #GPOS]
    sub w9, w9, #1
    str d0, [sp, w9, uxtw #3]
    b 2b
3:  add x11, x28, #BE_ORDER             ; a stable sort
    ldr w12, [sp, #GN]
    mov w9, #1
31: cmp w9, w12
    b.hs 4f
    ldr d0, [sp, w9, uxtw #3]
    ldrb w13, [x11, w9, uxtw]
    mov w10, w9
32: cbz w10, 33f
    sub w14, w10, #1
    ldr d1, [sp, w14, uxtw #3]
    fcmp d1, d0
    b.le 33f
    str d1, [sp, w10, uxtw #3]
    ldrb w15, [x11, w14, uxtw]
    strb w15, [x11, w10, uxtw]
    mov w10, w14
    b 32b
33: str d0, [sp, w10, uxtw #3]
    strb w13, [x11, w10, uxtw]
    add w9, w9, #1
    b 31b
4:  str wzr, [sp, #GPOS]
5:  NEXTKID 9f
    ldr w9, [x22, #BE_RUN]
    cbnz w9, 5b
    bl Lstart
    cbz w0, 5b
    ldr w9, [sp, #GFLAG]
    tbnz w9, #1, 5b
9:  mov w0, #1
    LEAVE
Lgate_tick:
    ENTER 80
    KIDS
1:  NEXTKID 2f
    ldr w9, [x22, #BE_RUN]
    cbz w9, 1b
    bl Ltick
    b 1b
2:  str wzr, [sp, #GPOS]
3:  NEXTKID 4f
    ldr w9, [x22, #BE_RUN]
    cbz w9, 3b
    LEAVE
4:  str wzr, [x28, #BE_RUN]             ; none runs any more
    LEAVE
Lgate_stop:
    ENTER 80
    KIDS
1:  NEXTKID 9f
    ldr w9, [x22, #BE_RUN]
    cbz w9, 1b
    bl Lstop
    b 1b
9:  LEAVE

; ================================================================ who and where
; _br_info(who, TI*) -> w0 1: MobWorld.target_info: it is there, in this level
FN _br_info
    cbz x0, 3f
    ldr x9, [x19, #EN_LEVEL]
    cmp x0, #1
    b.eq 1f
    ldr x10, [x0, #EN_LEVEL]
    b 2f
1:  ADR x10, _ai_player
    ldr x10, [x10, #PV_LEVEL]
    cmp x10, #0                         ; nobody said which: this one
    csel x10, x9, x10, eq
2:  cmp x9, x10
    b.ne 3f
    b _ai_info
3:  mov w0, #0
    ret

; dist2(x19 EN*, x1 const f64[3]) -> d0. Leaf, clobbers d1-d5
_br_dist2:
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp d3, d4, [x1]
    ldr d5, [x1, #16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    ret
.globl _br_dist2

; _br_trblock(const TR*) -> w0 1, w1-w3: currentBlockPosition
FN _br_trblock
    ldr w9, [x0, #TR_FLAGS]
    tbnz w9, #0, 1f
    ldp w1, w2, [x0, #TR_BLOCK]
    ldr w3, [x0, #TR_BLOCK+8]
    mov w0, #1
    ret
1:  ENTER TI_SIZE
    mov w26, w9
    bl _ai_who
    mov x1, sp
    bl _br_info
    cbz w0, 9f
    ldp d0, d1, [sp, #TI_POS]
    ldr d2, [sp, #TI_POS+16]
    ldr d3, [sp, #TI_EYEY]
    tst w26, #TRF_BEYE
    fcsel d1, d3, d1, ne
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
9:  LEAVE
; _br_trpos(const TR*) -> w0 1, d0-d2: currentPosition
FN _br_trpos
    ENTER TI_SIZE
    ldr w26, [x0, #TR_FLAGS]
    tbnz w26, #0, 1f
    ldp w1, w2, [x0, #TR_BLOCK]
    ldr w3, [x0, #TR_BLOCK+8]
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    mov w0, #1
    LEAVE
1:  bl _ai_who
    mov x1, sp
    bl _br_info
    cbz w0, 9f
    ldp d0, d1, [sp, #TI_POS]
    ldr d2, [sp, #TI_POS+16]
    ldr d3, [sp, #TI_EYEY]
    tst w26, #TRF_EYE
    fcsel d1, d3, d1, ne
9:  LEAVE

; What it walks to and looks at. w1 TRF_EYE | TRF_BEYE
; _br_walk_who(who, w1, s0 speed, w2 close), _br_look_who(who, w1)
FN _br_walk_who
    str s0, [x21, #BR_WSPD]
    str w2, [x21, #BR_WCLOSE]
    MSET M_WALK
    add x9, x21, #BR_WALK
    b 1f
FN _br_look_who
    MSET M_LOOK
    add x9, x21, #BR_LOOK
1:  orr w1, w1, #TRF_ENT
    str w1, [x9, #TR_FLAGS]
    mov x1, x0
    mov x0, x9
    b _ai_remember
; _br_walk_block(w1, w2, w3, s0 speed, w4 close), _br_look_block(w1, w2, w3). Keep w1-w3
FN _br_walk_block
    str s0, [x21, #BR_WSPD]
    str w4, [x21, #BR_WCLOSE]
    MSET M_WALK
    add x9, x21, #BR_WALK
    b 1f
FN _br_look_block
    MSET M_LOOK
    add x9, x21, #BR_LOOK
1:  str wzr, [x9, #TR_FLAGS]
    stp w1, w2, [x9, #TR_BLOCK]
    str w3, [x9, #TR_BLOCK+8]
    ret
; _br_walk_point(d0, d1, d2, s3 speed): WalkTarget(Vec3, speed, 0)
FN _br_walk_point
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    fmov s0, s3
    mov w4, #0
    b _br_walk_block

; reached() -> w0 1: MoveToTargetSink.reachedTarget: blocks between them, counted along the axes
Lreached:
    IN
    add x0, x21, #BR_WALK
    bl _br_trblock
    cbz w0, 9f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    subs w1, w1, w9
    cneg w1, w1, mi
    subs w2, w2, w10
    cneg w2, w2, mi
    subs w3, w3, w11
    cneg w3, w3, mi
    add w1, w1, w2
    add w1, w1, w3
    ldr w9, [x21, #BR_WCLOSE]
    cmp w1, w9
    cset w0, le
9:  OUT

; ================================================================ what it sees
; insert(w26 how many, x27 list, x28 f64 distances, x0 who, d0 distance): behind those as near. Leaf
Linsert:
    mov w2, #0
    cmp x0, #1
    b.eq 1f
    ldr w2, [x0, #EN_ID]
1:  mov w9, w26
2:  cbz w9, 3f
    sub w10, w9, #1
    ldr d1, [x28, w10, uxtw #3]
    fcmp d1, d0
    b.le 3f
    str d1, [x28, w9, uxtw #3]
    add x11, x27, w10, uxtw #4
    ldr q1, [x11]
    str q1, [x11, #16]
    mov w9, w10
    b 2b
3:  str d0, [x28, w9, uxtw #3]
    add x11, x27, w9, uxtw #4
    str x0, [x11]
    stp w2, wzr, [x11, #8]
    add w26, w26, #1
    ret

; NearestLivingEntitySensor: everything alive whose box meets the follow range, the nearest first
.set LS_BOX, VISMAX*16
FN _bs_living
    ENTER VISMAX*16 + 48
    ldr d8, [x20, #AI_FOLLOW]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp s3, s4, [x19, #EN_WIDTH]
    fcvt d3, s3
    fcvt d4, s4
    fmov d5, #0.5
    fmul d3, d3, d5
    fadd d3, d3, d8
    fsub d9, d0, d3
    fsub d10, d1, d8
    fsub d11, d2, d3
    fadd d12, d0, d3
    fadd d13, d1, d4
    fadd d13, d13, d8
    fadd d14, d2, d3
    add x1, sp, #LS_BOX
    stp d9, d10, [x1]
    stp d11, d12, [x1, #16]
    stp d13, d14, [x1, #32]
    ldr x0, [x19, #EN_LEVEL]
    mov x2, sp
    mov w3, #VISMAX
    bl _ent_in_box
    mov w22, w0
    mov w23, #0
    mov w26, #0
    mov w9, #AI_VIS
    add x27, x20, x9
    add x28, sp, #VISMAX*8
1:  cmp w23, w22
    b.hs 3f
    ldr x0, [sp, w23, uxtw #3]
    add w23, w23, #1
    cmp x0, x19
    b.eq 1b
    ldr w9, [x0, #EN_FLAGS]
    tbz w9, #0, 1b
    ldr s0, [x0, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 1b
    add x1, x0, #EN_POS
    bl _br_dist2
    bl Linsert
    b 1b
3:  ADR x9, _ai_player                  ; the player was met last
    ldr w10, [x9, #PV_FLAGS]
    mov w11, #(TIF_PRESENT | TIF_ALIVE)
    bics wzr, w11, w10
    b.ne 4f
    ldr x10, [x9, #PV_LEVEL]
    ldr x11, [x19, #EN_LEVEL]
    cbz x10, 31f
    cmp x10, x11
    b.ne 4f
31: cmp w26, #VISMAX
    b.hs 4f
    add x10, x9, #PV_BOX
    ldp d0, d1, [x10]
    ldp d2, d3, [x10, #16]
    ldp d4, d5, [x10, #32]
    fcmp d0, d12
    fccmp d1, d13, #0, mi
    fccmp d2, d14, #0, mi
    fccmp d9, d3, #0, mi
    fccmp d10, d4, #0, mi
    fccmp d11, d5, #0, mi
    b.pl 4f
    add x1, x9, #PV_POS
    bl _br_dist2
    mov x0, #1
    bl Linsert
4:  str w26, [x21, #BR_NVIS]
    MSET M_VIS
    LEAVE

; targetable(who) -> w0 1: Sensor.isEntityTargetable: near enough for how well it can be seen, and in sight. Its own
; prey is seen as well as any
Ltargetable:
    ENTER
    mov x26, x0
    ldr d8, [x20, #AI_FOLLOW]
    mov w27, #0
    LACKS M_ATTACK, 1f
    ldr x9, [x21, #BR_ATTACK]
    cmp x9, x26
    cset w27, eq
1:  cmp x26, #1
    b.ne 3f
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    mov w11, #(TIF_PRESENT | TIF_ALIVE | TIF_SPECTATOR)
    and w10, w10, w11
    cmp w10, #(TIF_PRESENT | TIF_ALIVE)
    b.ne 8f
    add x1, x9, #PV_POS
    cbnz w27, 6f
    ldr d0, [x9, #PV_VIS]               ; getVisibilityPercent
    fmov d1, #1.0
    fcmp d0, #0.0
    fcsel d0, d1, d0, eq
    ldr w10, [x9, #PV_HEADTYPE]
    ldr w11, [x19, #EN_TYPE]
    add w11, w11, #1
    cmp w10, w11
    b.ne 2f
    fmov d1, #0.5
    fmul d0, d0, d1
2:  fmul d8, d8, d0
    b 6f
3:  ldr w9, [x26, #EN_FLAGS]
    MOV32 w10, (EF2_ALIVE | EF2_REMOVED)
    and w10, w9, w10
    cmp w10, #EF2_ALIVE
    b.ne 8f
    add x1, x26, #EN_POS
    cbnz w27, 6f
    mov w10, #EF2_INVISIBLE
    tst w9, w10
    b.eq 6f
    add x9, x26, #EN_EQUIP + 2*SK_SIZE  ; feet, legs, chest, head
    mov w10, #4
    mov w11, #0
4:  ldp w12, w13, [x9], #SK_SIZE
    cmp w12, #0
    ccmp w13, #0, #4, ne
    cinc w11, w11, gt
    subs w10, w10, #1
    b.ne 4b
    scvtf s0, w11
    fmov s1, #0.25
    fmul s0, s0, s1
    FS s1, 0x3dcccccd                   ; 0.1f
    fmaxnm s0, s0, s1
    fcvt d0, s0
    FD d1, 0x3fe6666666666666           ; 0.7
    fmul d0, d0, d1
    fmul d8, d8, d0
6:  fmov d0, #2.0
    fmaxnm d8, d8, d0
    fmul d8, d8, d8
    bl _br_dist2
    fcmp d0, d8
    b.hi 8f
    mov x0, x19
    mov x1, x26
    bl _ai_sees
    LEAVE
8:  mov w0, #0
    LEAVE

; looks(x0 entry of what it sees) -> w0 1 in sight, asked once per scan
Llooks:
    ldr w9, [x0, #12]
    cbz w9, 1f
    sub w0, w9, #1
    ret
1:  ENTER
    mov x26, x0
    bl _ai_who
    cbz x0, 2f
    bl Ltargetable
2:  add w9, w0, #1
    str w9, [x26, #12]
    LEAVE

; _br_closest(x0 fn(who) -> w0) -> who: NearestVisibleLivingEntities.findClosest, 0 when there is none
FN _br_closest
    ENTER
    mov x28, x0
    LACKS M_VIS, 8f
    ldr w22, [x21, #BR_NVIS]
    mov w9, #AI_VIS
    add x23, x20, x9
1:  cbz w22, 8f
    sub w22, w22, #1
    mov x26, x23
    add x23, x23, #16
    mov x0, x26
    bl _ai_who
    cbz x0, 1b
    mov x27, x0
    blr x28
    cbz w0, 1b
    mov x0, x26
    bl Llooks
    cbz w0, 1b
    mov x0, x27
    LEAVE
8:  mov x0, #0
    LEAVE

; _br_visible(who) -> w0 1: NearestVisibleLivingEntities.contains
FN _br_visible
    cbz x0, 3f
    LACKS M_VIS, 3f
    ldr w9, [x21, #BR_NVIS]
    mov w10, #AI_VIS
    add x10, x20, x10
    mov w11, #0
    cmp x0, #1
    b.eq 1f
    ldr w11, [x0, #EN_ID]
1:  cbz w9, 3f
    ldr x12, [x10]
    ldr w13, [x10, #8]
    cmp x12, x0
    ccmp w13, w11, #0, eq
    b.eq 2f
    add x10, x10, #16
    sub w9, w9, #1
    b 1b
2:  mov x0, x10
    b Llooks
3:  mov w0, #0
    ret

; keep(w1 offset of a WH in BR, w2 M_*, x0 who or 0): set_opt
Lkeep:
    ldp w9, w10, [x21, #BR_HAVE]
    mov w11, #1
    lsl w11, w11, w2
    bic w10, w10, w11
    bic w12, w9, w11
    orr w9, w9, w11
    cmp x0, #0
    csel w9, w9, w12, ne
    stp w9, w10, [x21, #BR_HAVE]
    cbz x0, 1f
    add x9, x21, w1, uxtw
    mov x1, x0
    mov x0, x9
    b _ai_remember
1:  ret
.macro KEEP m, at
    mov w1, #\at
    mov w2, #\m
    bl Lkeep
.endm

; ================================================================ sensors
; its adults: NearestVisibleAdultSensor
FN _bs_adult
    IN
    ADR x0, Lf_adult
    bl _br_closest
    KEEP M_ADULT, BR_ADULT
    OUT
Lf_adult:
    cmp x0, #1
    b.eq 1f
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_BABY
    ldr w9, [x0, #EN_TYPE]
    ldr w10, [x19, #EN_TYPE]
    ccmp w9, w10, #0, eq
    cset w0, eq
    ret
1:  mov w0, #0
    ret

; HurtBySensor: the last damage, known for 40 ticks, and who did it
FN _bs_hurt
    ENTER TI_SIZE
    ldp w1, w9, [x20, #AI_LASTDMG]      ; its type, when
    tbnz w1, #31, 1f
    ldr w10, [x19, #EN_AGE]
    sub w10, w10, w9
    cmp w10, #40
    b.gt 1f
    ADR x10, Lb_panic
    ldr w0, [x10]
    bl _tag_has
    str w0, [x21, #BR_HURTP]
    MSET M_HURT
    ldp w9, w10, [x20, #AI_LASTDMGAGE]
    cmp w9, w10                         ; by somebody?
    b.ne 2f
    add x0, x20, #AI_HURTBY
    bl _ai_who
    cbz x0, 2f
    KEEP M_HURTBY, BR_HURTBY
    b 2f
1:  MCLR M_HURT
2:  LACKS M_HURTBY, 9f
    add x0, x21, #BR_HURTBY
    bl _ai_who
    mov x1, sp
    bl _br_info
    cbz w0, 3f
    ldr w9, [sp, #TI_FLAGS]
    tbnz w9, #0, 9f
3:  MCLR M_HURTBY
9:  LEAVE

; TemptingSensor: the player with its food in a hand, near enough and not on its back
FN _bs_tempt
    ENTER
    ADR x26, _ai_player
    ldr w10, [x26, #PV_FLAGS]
    mov w11, #(TIF_PRESENT | TIF_ALIVE | TIF_SPECTATOR)
    and w10, w10, w11
    cmp w10, #(TIF_PRESENT | TIF_ALIVE)
    b.ne 8f
    ldr x9, [x26, #PV_LEVEL]
    ldr x10, [x19, #EN_LEVEL]
    cbz x9, 1f
    cmp x9, x10
    b.ne 8f
1:  ldr w9, [x26, #PV_VEHICLE]
    ldr w10, [x19, #EN_ID]
    cbz w9, 2f
    cmp w9, w10
    b.eq 8f
2:  add x1, x26, #PV_POS
    bl _br_dist2
    ldr s1, [x25, #BK_TRANGE]
    fcvt d1, s1
    fmul d1, d1, d1
    fcmp d0, d1
    b.hi 8f
    ldr w0, [x26, #PV_MAIN]
    ldr x9, [x25, #BK_FOOD]
    blr x9
    cbnz w0, 7f
    ldr w0, [x26, #PV_OFF]
    ldr x9, [x25, #BK_FOOD]
    blr x9
    cbz w0, 8f
7:  MSET M_TPLAYER
    LEAVE
8:  MCLR M_TPLAYER
    LEAVE

; PlayerSensor: the nearest visible player
FN _bs_players
    IN
    mov x0, #1
    bl Ltargetable
    cbz w0, 1f
    MSET M_VPLAYER
    OUT
1:  MCLR M_VPLAYER
    OUT

; ================================================================ behaviours every brain uses
Lyes:
    mov w0, #1
    ret

; ---- LookAtTargetSink
Llook_start:
    ldr w0, [x21, #BR_HAVE]
    ubfx w0, w0, #M_LOOK, #1
    ret
Llook_tick:
    ENTER TI_SIZE
    LACKS M_LOOK, 8f
    add x26, x21, #BR_LOOK
    ldr w9, [x26, #TR_FLAGS]
    tbz w9, #0, 1f
    mov x0, x26                         ; EntityTracker.isVisibleBy
    bl _ai_who
    mov x27, x0
    mov x1, sp
    bl _br_info
    cbz w0, 9f
    ldr w9, [sp, #TI_FLAGS]
    tbz w9, #0, 8f
    mov x0, x27
    bl _br_visible
    cbz w0, 9f
1:  mov x0, x26
    bl _br_trpos
    cbz w0, 2f
    mov x0, x19
    bl _ai_look_at
2:  mov w0, #1
    LEAVE
8:  mov w0, #0
9:  LEAVE
Llook_stop:
    MCLR M_LOOK
    ret

; ---- MoveToTargetSink
; path() -> x0 PH* or 0: tryComputePath: to the block, or one step towards it
Lpath:
    ENTER 32
    add x0, x21, #BR_WALK
    bl _br_trblock
    cbz w0, 9f
    stp w1, w2, [sp]
    str w3, [sp, #8]
    mov x0, x19
    mov w4, #0
    bl _nav_create
    mov x26, x0
    cmp x0, #0
    cset w9, ne
    ldr w10, [x21, #BR_WSPD]
    str w9, [x21, #BR_SINKPATH]
    str w10, [x21, #BR_SINKSPD]
    bl Lreached
    cbz w0, 1f
    MCLR M_CANT
    mov x0, #0
    LEAVE
1:  cbz x26, 2f
    ldr w9, [x26, #PH_REACHED]
    cbz w9, 2f
    MCLR M_CANT
    b 3f
2:  HAVE M_CANT, 3f
    str x24, [x21, #BR_CANT]
    MSET M_CANT
3:  mov x0, x26
    cbnz x26, 9f
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    stp d0, d1, [sp]
    str d2, [sp, #16]
    mov x0, x19
    mov w1, #10
    mov w2, #7
    mov x3, sp
    mov x4, sp
    FD d0, 0x3ff921fb60000000           ; (double)(float)(pi / 2)
    bl _ai_rand_towards
    cbz w0, 8f
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    mov x0, x19
    mov w4, #0
    bl _nav_create
    cmp x0, #0
    cset w9, ne
    str w9, [x21, #BR_SINKPATH]
    LEAVE
8:  mov x0, #0
9:  LEAVE
; go(x0 PH*): follows it at the speed it was made for
Lgo:
    IN
    MSET M_PATH
    mov x1, x0
    mov x0, x19
    ldr s0, [x21, #BR_SINKSPD]
    fcvt d0, s0
    bl _nav_start
    OUT
; target(): keeps the block it walks to as the last one
Llast:
    IN
    add x0, x21, #BR_WALK
    bl _br_trblock
    str w0, [x21, #BR_SINKHAS]
    str w1, [x21, #BR_SINKT]
    str w2, [x21, #BR_SINKT+4]
    str w3, [x21, #BR_SINKT+8]
    OUT
Lmove_start:
    ENTER
    HAVE M_PATH, 8f
    LACKS M_WALK, 8f
    ldr w9, [x21, #BR_SINKCD]
    cmp w9, #0
    b.le 1f
    sub w9, w9, #1
    str w9, [x21, #BR_SINKCD]
    b 8f
1:  bl Lreached
    mov w26, w0
    cbnz w0, 2f
    bl Lpath
    cbz x0, 2f
    mov x27, x0
    bl Llast
    mov x0, x27
    bl Lgo
    mov w0, #1
    LEAVE
2:  MCLR M_WALK
    cbz w26, 8f
    MCLR M_CANT
8:  mov w0, #0
    LEAVE
Lmove_tick:
    ENTER
    ldr w9, [x21, #BR_SINKHAS]
    ldr w10, [x21, #BR_SINKPATH]
    cbz w9, 8f
    cbz w10, 8f
    LACKS M_WALK, 8f
    mov x0, x19
    bl _nav_done
    cbnz w0, 8f
    bl Lreached
    cbnz w0, 8f
    mov w9, #AI_PATH                    ; the navigation may have dropped or changed it
    add x9, x20, x9
    ldr w26, [x9, #PH_HAS]
    str w26, [x21, #BR_SINKPATH]
    cbz w26, 7f
    MSET M_PATH
    add x0, x21, #BR_WALK
    bl _br_trblock
    cbz w0, 6f
    ldr w9, [x21, #BR_SINKT]
    ldr w10, [x21, #BR_SINKT+4]
    ldr w11, [x21, #BR_SINKT+8]
    sub w9, w9, w1
    sub w10, w10, w2
    sub w11, w11, w3
    smull x9, w9, w9
    smaddl x9, w10, w10, x9
    smaddl x9, w11, w11, x9
    cmp x9, #4
    b.le 6f
    bl Lpath
    cbz x0, 6f
    mov x27, x0
    bl Llast
    mov x0, x27
    bl Lgo
6:  mov w0, #1
    LEAVE
7:  MCLR M_PATH
    b 6b
8:  mov w0, #0
    LEAVE
Lmove_stop:
    IN
    LACKS M_WALK, 1f
    bl Lreached
    cbnz w0, 1f
    ldr w9, [x20, #AI_FLAGS]
    tst w9, #AIF_STUCK
    b.eq 1f
    ldr x0, [x19, #EN_LEVEL]
    add x0, x0, #LVL_RNG
    mov w1, #40
    bl _lr_bound
    str w0, [x21, #BR_SINKCD]
1:  mov x0, x19
    bl _nav_stop
    MCLR M_WALK
    MCLR M_PATH
    str wzr, [x21, #BR_SINKPATH]
    OUT

; ---- CountDownCooldownTicks
Lcount_start:
    ldr w9, [x23, #BD_A]
    ldr w0, [x21, #BR_HAVE]
    lsr w0, w0, w9
    and w0, w0, #1
    ret
Lcount_tick:
    ldp w10, w11, [x23, #BD_A]
    ldr w0, [x21, #BR_HAVE]
    lsr w0, w0, w10
    ands w0, w0, #1
    b.eq 1f
    ldr w9, [x21, w11, uxtw]
    subs w9, w9, #1
    b.lt 2f
    str w9, [x21, w11, uxtw]
    mov w11, #1                         ; and from now on for good
    lsl w11, w11, w10
    ldr w9, [x21, #BR_TTL]
    bic w9, w9, w11
    str w9, [x21, #BR_TTL]
1:  ret
2:  mov w0, #0
    ret
Lcount_stop:
    ldr w10, [x23, #BD_A]
    mov w11, #1
    lsl w11, w11, w10
    ldp w9, w10, [x21, #BR_HAVE]
    bic w9, w9, w11
    bic w10, w10, w11
    stp w9, w10, [x21, #BR_HAVE]
    ret

; ---- AnimalMakeLove
; gaze(EN* whose, who): BehaviorUtils.lockGazeAndWalkToEachOther, one half. It must have a brain
Lgaze:
    ENTER
    mov x19, x0
    mov x26, x1
    BRREGS 9f
    mov x0, x26
    mov w1, #TRF_EYE
    bl _br_look_who
    mov x0, x26
    mov w1, #TRF_EYE
    ldr s0, [x25, #BK_BSPEED]
    mov w2, #2
    bl _br_walk_who
9:  LEAVE
Lf_mate:                                ; Animal.canMate, and nobody panics
    cmp x0, #1
    b.eq 8f
    ldr w9, [x0, #EN_TYPE]
    ldr w10, [x19, #EN_TYPE]
    cmp w9, w10
    b.ne 8f
    ldr x9, [x0, #EN_AI]
    cbz x9, 8f
    ldr w10, [x9, #AI_INLOVE]
    cmp w10, #0
    b.le 8f
    ldr w10, [x20, #AI_INLOVE]
    cmp w10, #0
    b.le 8f
    ldr w10, [x9, #AI_FLAGS]
    tst w10, #AIF_PANIC
    b.ne 8f
    ldr x9, [x25, #BK_MATE]
    cbz x9, 1f
    br x9
1:  mov w0, #1
    ret
8:  mov w0, #0
    ret
Llove_start:
    ENTER
    HAVE M_BREED, 8f
    HAVE M_PANIC, 8f
    ldr w9, [x20, #AI_INLOVE]
    cmp w9, #0
    b.le 8f
    ADR x0, Lf_mate
    bl _br_closest
    cbz x0, 8f
    mov x26, x0
    ldr x9, [x25, #BK_RESET]
    cbz x9, 1f
    blr x9
1:  mov x0, x26
    KEEP M_BREED, BR_BREED
    mov x0, x26
    bl Lremember_me
    mov x0, x26
    mov x1, x19
    bl Lgaze
    mov x0, x19
    mov x1, x26
    bl Lgaze
    add x0, x19, #EN_RNG
    mov w1, #50
    bl _lr_bound
    add x9, x24, #60
    add x9, x9, w0, uxtw
    str x9, [x22, #BE_X]
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; remember_me(EN* partner): the partner's breed target is x19
Lremember_me:
    ENTER
    mov x26, x19
    mov x19, x0
    BRREGS 9f
    mov x0, x26
    KEEP M_BREED, BR_BREED
9:  LEAVE
; forget_me(EN* partner): no longer
Lforget_me:
    ENTER
    mov x26, x19
    mov x19, x0
    BRREGS 9f
    LACKS M_BREED, 9f
    ldr x9, [x21, #BR_BREED]
    cmp x9, x26
    b.ne 9f
    MCLR M_BREED
9:  LEAVE
Llove_tick:
    ENTER TI_SIZE
    LACKS M_BREED, 8f
    add x0, x21, #BR_BREED
    bl _ai_who
    cbz x0, 9f
    mov x26, x0
    mov x1, sp
    bl _br_info
    cbz w0, 9f
    ldr w9, [sp, #TI_FLAGS]
    tbz w9, #0, 8f
    mov x0, x26
    bl Lf_mate
    cbz w0, 9f
    mov x0, x26
    bl _br_visible
    cbz w0, 9f
    ldr x9, [x22, #BE_X]
    cmp x24, x9
    b.gt 8f
    HAVE M_PANIC, 8f
    mov x0, x19
    mov x1, x26
    bl Lgaze
    mov x0, x26
    mov x1, x19
    bl Lgaze
    add x1, sp, #TI_POS
    bl _br_dist2
    fmov d1, #9.0
    fcmp d0, d1
    b.pl 7f
    ldr x9, [x22, #BE_X]
    cmp x24, x9
    b.lt 7f
    mov x0, x19
    mov x1, x26
    ldr x9, [x25, #BK_BREED]
    cbz x9, 6f
    blr x9
6:  mov x0, x26
    bl Lforget_me
    MCLR M_BREED
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
9:  LEAVE
Llove_stop:
    MCLR M_BREED
    MCLR M_WALK
    MCLR M_LOOK
    str xzr, [x22, #BE_X]
    ret

; ---- FollowTemptation
Ltempt_start:
    HAVE M_TEMPTCD, Ltno
Ltempted:
    ldr w9, [x21, #BR_HAVE]
    mov w10, #((1 << M_TPLAYER) | (1 << M_BREED) | (1 << M_PANIC))
    and w9, w9, w10
    cmp w9, #(1 << M_TPLAYER)
    cset w0, eq
    ret
Ltno:
    mov w0, #0
    ret
Ltempt_tick:
    ENTER TI_SIZE
    bl Ltempted
    cbz w0, 9f
    mov x0, #1
    mov w1, #TRF_EYE
    bl _br_look_who
    mov x0, #1
    mov x1, sp
    bl _br_info
    cbz w0, 1f
    add x1, sp, #TI_POS
    bl _br_dist2
    ldr s1, [x25, #BK_TCLOSE]
    fcvt d1, s1
    fmul d1, d1, d1
    fcmp d0, d1
    b.pl 1f
    MCLR M_WALK
    b 8f
1:  mov w0, #0
    ldr x9, [x25, #BK_SPEED]
    blr x9
    mov x0, #1
    ldr w9, [x23, #BD_A]
    mov w1, #(TRF_EYE | TRF_BEYE)
    cmp w9, #0
    csel w1, w1, wzr, ne
    mov w2, #2
    bl _br_walk_who
8:  mov w0, #1
9:  LEAVE
Ltempt_stop:
    mov w9, #100
    str w9, [x21, #BR_TEMPTCD]
    MSET M_TEMPTCD
    MCLR M_WALK
    MCLR M_LOOK
    ret

; ---- AnimalPanic
Lpanic_start:
    LACKS M_HURT, 1f
    ldr w9, [x21, #BR_HURTP]
    cbnz w9, 2f
1:  HAVE M_PANIC, 2f
    mov w0, #0
    ret
2:  IN
    ldr x9, [x25, #BK_RESET]
    cbz x9, 3f
    blr x9
3:  MSET M_PANIC
    MCLR M_WALK
    mov x0, x19
    bl _nav_stop
    mov w0, #1
    OUT
Lpanic_tick:
    ENTER 32
    mov x0, x19
    bl _nav_done
    cbz w0, 9f
    ldr w9, [x19, #EN_FIRE]
    cmp w9, #0
    b.le 1f
    mov w0, #5
    mov x1, sp
    bl _br_water
    cbz w0, 1f
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    ldr s0, [x23, #BD_SPEED]
    mov w4, #0
    bl _br_walk_block
    b 9f
1:  ldr w9, [x23, #BD_A]
    cbz w9, 2f
    bl _br_view
    mov x0, x19
    mov w1, #5
    mov w2, #4
    mov w3, #0
    mov x4, sp
    bl _ai_rand_air
    b 3f
2:  mov x0, x19
    mov w1, #5
    mov w2, #4
    mov x3, sp
    bl _ai_rand_land
3:  cbz w0, 9f
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    ldr s3, [x23, #BD_SPEED]
    bl _br_walk_point
9:  mov w0, #1
    LEAVE
Lpanic_stop:
    MCLR M_PANIC
    ret

; _br_view() -> d0 x, d1 z: getViewVector(0): last tick's pitch and head yaw
FN _br_view
    ENTER
    FS s2, 0x3c8efa35                   ; (float)(pi / 180)
    ldr s0, [x19, #EN_PPITCH]
    ldr s1, [x19, #EN_PHEADYAW]
    fmul s0, s0, s2
    fcvt d0, s0
    fneg s1, s1
    fmul s1, s1, s2
    fcvt d9, s1
    bl _jm_cos
    fmov s10, s0
    fmov d0, d9
    bl _jm_sin
    fmul s0, s0, s10
    fcvt d11, s0
    fmov d0, d9
    bl _jm_cos
    fmul s0, s0, s10
    fcvt d1, s0
    fmov d0, d11
    LEAVE

; _br_pb(w1 x, w2 y, w3 z) -> x0 PB*, _br_pbf the same -> w0 its PBF_*
FN _br_pb
    IN
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_get
    ldp x29, x30, [sp], #16
    b _path_rec
FN _br_pbf
    IN
    bl _br_pb
    ldrb w0, [x0, #PB_FLAGS]
    OUT

; _br_water(w0 range, i32 out[3]) -> w0 1: AnimalPanic.lookForWater: the nearest by distance along the axes, then x, y,
; +z before -z, one block up and down. One that is nearly two blocks wide wants four blocks of it
FN _br_water
    ENTER 16
    mov w20, w0
    mov x21, x1
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w22, d0
    fcvtms w23, d1
    fcvtms w24, d2
    ldr s0, [x19, #EN_WIDTH]
    fcvtps w9, s0
    cmp w9, #2
    cset w9, eq
    str w9, [sp]
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl _br_pb
    ldr s0, [x0, #PB_TOP]
    fcmp s0, #0.0
    b.ne 8f
    mov w25, #0                         ; distance
1:  neg w26, w20                        ; dx
2:  mov w27, #-1                        ; dy
3:  cmp w26, #0
    cneg w0, w26, mi
    sub w28, w25, w0
    cmp w27, #0
    cneg w0, w27, mi
    subs w28, w28, w0                   ; |dz|
    b.mi 6f
    cmp w28, w20
    b.gt 6f
    add w3, w24, w28
    bl 7f
    cbnz w0, 5f
    cbz w28, 6f
    neg w28, w28
    add w3, w24, w28
    bl 7f
    cbnz w0, 5f
6:  add w27, w27, #1
    cmp w27, #1
    b.le 3b
    add w26, w26, #1
    cmp w26, w20
    b.le 2b
    add w25, w25, #1
    lsl w0, w20, #1
    add w0, w0, #1
    cmp w25, w0
    b.le 1b
8:  mov w0, #0
    b 9f
5:  add w0, w22, w26
    add w1, w23, w27
    add w2, w24, w28
    stp w0, w1, [x21]
    str w2, [x21, #8]
    mov w0, #1
9:  LEAVE
7:  stp x29, x30, [sp, #-16]!           ; w3 z -> w0 != 0: water
    str w3, [sp, #20]
    add w1, w22, w26
    add w2, w23, w27
    bl _br_pbf
    ands w0, w0, #PBF_FWATER
    b.eq 77f
    ldr w9, [sp, #16]
    cbz w9, 77f
.irp o, 0b01, 0b10, 0b11                ; south, east, south-east
    add w1, w22, w26
    add w1, w1, #(\o >> 1)
    add w2, w23, w27
    ldr w3, [sp, #20]
    add w3, w3, #(\o & 1)
    bl _br_pbf
    ands w0, w0, #PBF_FWATER
    b.eq 77f
.endr
77: ldp x29, x30, [sp], #16
    ret

; ---- Swim
Lfloats:                                ; Mob.floats: in lava, or water above its threshold
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INLAVA
    b.ne 1f
    ldr s0, [x20, #AI_EYE]              ; getFluidJumpThreshold
    fcvt d0, s0
    FD d1, 0x3fd999999999999a           ; 0.4
    movi d2, #0
    fcmp d0, d1
    fcsel d1, d2, d1, mi
    ldr d0, [x19, #E_WATERH]
    fcmp d0, d1
    cset w0, gt
    ret
1:  mov w0, #1
    ret
Lswim_tick:
    IN
    bl Lfloats
    cbz w0, 9f
    add x0, x19, #EN_RNG
    bl _lr_float
    FS s1, 0x3f4ccccd                   ; 0.8
    fcmp s0, s1
    b.pl 1f
    mov x0, x19
    bl _ai_jump
1:  mov w0, #1
9:  OUT

; ---- SetEntityLookTarget and ...Sometimes: the player within 6 blocks
Lf_near:
    cmp x0, #1
    b.ne 1f
    IN
    ADR x1, _ai_player
    add x1, x1, #PV_POS
    bl _br_dist2
    FD d1, 0x4042000000000000           ; 36
    fcmp d0, d1
    cset w0, ls
    OUT
1:  mov w0, #0
    ret
Lnearplayer:
    HAVE M_LOOK, Ltno
    ADR x0, Lf_near
    b _br_closest
Lsee_start:
    IN
    bl Lnearplayer
    cbz x0, 9f
    ADR x9, _ai_player                  ; not one that carries somebody
    ldr w9, [x9, #PV_VEHICLE]
    ldr w10, [x19, #EN_ID]
    cmp w9, w10
    b.eq 8f
    mov w1, #TRF_EYE
    bl _br_look_who
    mov w0, #1
    OUT
8:  mov w0, #0
9:  OUT
Lsome_start:
    IN
    bl Lnearplayer
    cbz x0, 9f
    ldr w9, [x22, #BE_AUX]
    cbnz w9, 1f
    ldr x0, [x19, #EN_LEVEL]
    add x0, x0, #LVL_RNG
    ldr w1, [x25, #BK_LSPAN]
    bl _lr_bound
    ldr w9, [x25, #BK_LMIN]
    add w9, w9, w0
    sub w9, w9, #1
    str w9, [x22, #BE_AUX]
    mov w0, #0
    OUT
1:  sub w9, w9, #1
    str w9, [x22, #BE_AUX]
    cbnz w9, 8f
    mov w1, #TRF_EYE
    bl _br_look_who
    mov w0, #1
    OUT
8:  mov w0, #0
9:  OUT

; ---- RandomStroll
Lstroll_start:
    ENTER 32
    ldr w9, [x23, #BD_B]
    cbz w9, 1f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.ne 8f
1:  HAVE M_WALK, 8f
    ldr w9, [x23, #BD_A]
    cbz w9, 2f
    bl _br_view
    mov x0, x19
    mov w1, #10
    mov w2, #7
    mov w3, #-2
    mov x4, sp
    bl _ai_rand_air
    b 3f
2:  mov x0, x19
    mov w1, #10
    mov w2, #7
    mov x3, sp
    bl _ai_rand_land
3:  cbz w0, 4f
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    ldr s3, [x23, #BD_SPEED]
    bl _br_walk_point
4:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; ---- BabyFollowAdult
Ladult_start:
    ENTER TI_SIZE
    ldr w9, [x23, #BD_A]
    cbz w9, 1f
    LACKS M_VPLAYER, 8f
    mov x26, #1
    b 2f
1:  LACKS M_ADULT, 8f
    add x0, x21, #BR_ADULT
    bl _ai_who
    mov x26, x0
2:  HAVE M_WALK, 8f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.eq 8f
    mov x0, x26
    mov x1, sp
    bl _br_info
    cbz w0, 9f
    add x1, sp, #TI_POS
    bl _br_dist2
    ldr s1, [x25, #BK_AMIN]
    fcvt d1, s1
    fmul d1, d1, d1
    fcmp d0, d1
    b.mi 8f
    FD d1, 0x4072100000000000           ; 17 * 17
    fcmp d0, d1
    b.pl 8f
    mov w0, #1
    ldr x9, [x25, #BK_SPEED]
    blr x9
    ldr w27, [x25, #BK_FLAGS]
    mov x0, x26
    mov w1, #(TRF_EYE | TRF_BEYE)
    tst w27, #BKF_EYES
    csel w1, w1, wzr, ne
    ldr w2, [x25, #BK_ACLOSE]
    bl _br_walk_who
    mov x0, x26
    mov w1, #TRF_EYE
    mov w9, #(TRF_EYE | TRF_BEYE)
    tst w27, #BKF_EYES
    csel w1, w9, w1, ne
    bl _br_look_who
    mov w0, #1
    LEAVE
8:  mov w0, #0
9:  LEAVE

; ---- SetWalkTargetFromLookTarget
Lwalklook_start:
    HAVE M_WALK, Ltno
    tbz w9, #M_LOOK, Ltno
    ldr s0, [x23, #BD_SPEED]
    ldr w2, [x23, #BD_A]
; walk to what it looks at: s0 speed, w2 close -> w0 1
Lwalkthere:
    add x9, x21, #BR_LOOK
    ldp q0, q1, [x9]
    b 1f
1:  str w2, [x21, #BR_WCLOSE]
    add x9, x21, #BR_WALK
    stp q0, q1, [x9]
    MSET M_WALK
    mov w0, #1
    ret

; speed of those that do not care about water: 1.25 to food, 1.1 after an adult
Lfast:
    fmov s0, #1.25
    cbz w0, 1f
    FS s0, 0x3f8ccccd
1:  ret

; ================================================================ axolotl
; axo_speed(w0 0 to food, 1 chasing) -> s0
Laxo_speed:
    ldr w9, [x19, #EN_FLAGS]
    FS s0, 0x3e19999a                   ; 0.15
    tst w9, #EF2_INWATER
    b.eq 1f
    fmov s0, #0.5
    cbz w0, 1f
    FS s0, 0x3f19999a                   ; 0.6
1:  ret

; axo_activity(): it plays dead until ValidatePlayDead ends it; a fight that ends starts the hunting cooldown
Laxo_activity:
    ldr w9, [x21, #BR_ACT]
    cmp w9, #ACT_DEAD
    b.eq 1f
    ldr w10, [x21, #BR_HAVE]
    ubfx w11, w10, #M_ATTACK, #1        ; ACT_FIGHT or ACT_IDLE
    mov w12, #ACT_DEAD
    tst w10, #(1 << M_DEAD)
    csel w11, w12, w11, ne
    str w11, [x21, #BR_ACT]
    cmp w9, #ACT_FIGHT
    ccmp w11, #ACT_FIGHT, #4, eq
    b.eq 1f
    mov x9, #2400
    MTTL M_HUNTCD, x9
    MCLR M_ATTACK
1:  ret

; axo_post(): while it plays dead nothing moves or turns it. Its target
Laxo_post:
    IN
    bl Laxo_dead
    mov w9, #MV_SWIM
    mov w10, #MV_NONE
    cmp w0, #0
    csel w9, w10, w9, ne
    str w9, [x20, #AI_MKIND]
    ldr w9, [x20, #AI_FLAGS]
    mov w11, #AIF_NOLOOK
    bic w10, w9, w11
    orr w9, w9, w11
    csel w9, w9, w10, ne
    str w9, [x20, #AI_FLAGS]
    mov x0, #0
    LACKS M_ATTACK, 1f
    add x0, x21, #BR_ATTACK
    bl _ai_who
1:  mov x1, x0
    mov x0, x19
    bl _ai_set_target
    OUT
; axo_dead(x21) -> w0 1: play_dead_ticks above 0. Leaf, keeps the flags of cmp free
Laxo_dead:
    ldr w9, [x21, #BR_HAVE]
    ldr w10, [x21, #BR_DEADT]
    ubfx w0, w9, #M_DEAD, #1
    cmp w10, #0
    csel w0, w0, wzr, gt
    ret
; _brain_dead(EN*) -> w0 1: Axolotl.isPlayingDead. Leaf
FN _brain_dead
    IN
    bl _brain_of
    cbz x0, 1f
    ldr w9, [x0, #BR_HAVE]
    ldr w10, [x0, #BR_DEADT]
    ubfx w0, w9, #M_DEAD, #1
    cmp w10, #0
    csel w0, w0, wzr, gt
1:  OUT
; _brain_play_dead(EN*, w1 ticks, x2 ttl or -1)
FN _brain_play_dead
    ENTER
    mov x19, x0
    mov w26, w1
    mov x27, x2
    BRREGS 9f
    str w26, [x21, #BR_DEADT]
    MSET M_DEAD
    tbnz x27, #63, 9f
    MTTL M_DEAD, x27
9:  LEAVE
; _brain_hunting(EN*, x1 ticks, 0 = none), _brain_tempt_cooldown(EN*, w1 ticks, x2 ttl or -1)
FN _brain_hunting
    ENTER
    mov x19, x0
    mov x26, x1
    BRREGS 9f
    MCLR M_HUNTCD
    cmp x26, #0
    b.le 9f
    MTTL M_HUNTCD, x26
9:  LEAVE
FN _brain_tempt_cooldown
    ENTER
    mov x19, x0
    mov w26, w1
    mov x27, x2
    BRREGS 9f
    str w26, [x21, #BR_TEMPTCD]
    MSET M_TEMPTCD
    tbnz x27, #63, 9f
    MTTL M_TEMPTCD, x27
9:  LEAVE

; AxolotlAttackablesSensor: within 8 blocks, in water; always the hostile ones, the others when it is hungry for it
Lbs_prey:
    IN
    ADR x0, Lf_prey
    bl _br_closest
    KEEP M_PREY, BR_PREY
    OUT
Lf_prey:
    cmp x0, #1
    b.eq 8f
    ldr w9, [x0, #EN_FLAGS]
    mov w10, #(EF2_ALIVE | EF2_INWATER)
    and w9, w9, w10
    cmp w9, w10
    b.ne 8f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr w9, [x0, #EN_TYPE]
    str w9, [sp, #16]
    add x1, x0, #EN_POS
    bl _br_dist2
    FD d1, 0x4050000000000000           ; 64
    fcmp d0, d1
    mov w0, #0
    b.hi 7f
    ADR x9, Lb_hostile
    ldr w0, [x9]
    ldr w1, [sp, #16]
    bl _tag_has
    cbnz w0, 7f
    HAVE M_HUNTCD, 7f
    ADR x9, Lb_hunt
    ldr w0, [x9]
    ldr w1, [sp, #16]
    bl _tag_has
7:  ldp x29, x30, [sp], #32
    ret
8:  mov w0, #0
    ret

; enemy(x0 who) -> w0 1: alive, and may be attacked: LivingEntity.canBeSeenAsEnemy
Lenemy:
    ENTER TI_SIZE
    mov x26, x0
    mov x1, sp
    bl _br_info
    cbz w0, 9f
    ldr w9, [sp, #TI_FLAGS]
    mov w10, #(TIF_ALIVE | TIF_CREATIVE | TIF_HIDDEN)
    and w9, w9, w10
    cmp w9, #TIF_ALIVE
    b.ne 8f
    mov w0, #1
    cmp x26, #1
    b.eq 9f
    ldr w9, [x26, #E_PF]
    mov w10, #PF_INVULN
    tst w9, w10
    b.ne 8f
    mov x0, x26
    bl _brain_dead
    eor w0, w0, #1
    LEAVE
8:  mov w0, #0
9:  LEAVE
; attacked() -> x0 who its attack target is, 0 when it is gone
Lattacked:
    add x0, x21, #BR_ATTACK
    b _ai_who

Lpd_start:                              ; PlayDead
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.eq Ltno
    LACKS M_DEAD, Ltno
    tbz w9, #M_HURTBY, Ltno
    IN
    MCLR M_WALK
    MCLR M_LOOK
    ADR x9, Lb_regen
    ldr w1, [x9]
    mov x0, x19
    mov w2, #0
    mov w3, #200
    mov w4, #6
    tbnz w1, #31, 1f
    bl _ent_add_effect
1:  mov w0, #1
    OUT
Lpd_tick:
    ldr w9, [x19, #EN_FLAGS]
    ldr w10, [x21, #BR_HAVE]
    ubfx w9, w9, #4, #1                 ; EF2_INWATER
    ubfx w10, w10, #M_DEAD, #1
    and w0, w9, w10
    ret
Lvalidate:                              ; ValidatePlayDead
    LACKS M_DEAD, Ltno
    ldr w9, [x21, #BR_DEADT]
    subs w9, w9, #1
    b.lt 1f
    str w9, [x21, #BR_DEADT]
    MSET M_DEAD
    mov w0, #1
    ret
1:  MCLR M_DEAD
    MCLR M_HURTBY
    str wzr, [x21, #BR_ACT]
    mov w0, #1
    ret
Lnodead:                                ; EraseMemoryIf(isBreeding, PLAY_DEAD_TICKS)
    LACKS M_BREED, Ltno
    MCLR M_DEAD
    mov w0, #1
    ret
Lnoattack:                              ; the same for ATTACK_TARGET
    LACKS M_BREED, Ltno
    MCLR M_ATTACK
    mov w0, #1
    ret
Lstartattack:
    ENTER
    HAVE M_ATTACK, 8f
    HAVE M_BREED, 8f
    LACKS M_PREY, 8f
    add x0, x21, #BR_PREY
    bl _ai_who
    mov x26, x0
    bl Lenemy
    cbz w0, 9f
    mov x0, x26
    KEEP M_ATTACK, BR_ATTACK
    MCLR M_CANT
    mov w0, #1
    LEAVE
8:  mov w0, #0
9:  LEAVE
Lstopattack:                            ; StopAttackingIfTargetInvalid
    ENTER
    LACKS M_ATTACK, 8f
    bl Lattacked
    mov x26, x0
    LACKS M_CANT, 1f                    ; tired of trying to reach it
    ldr x9, [x21, #BR_CANT]
    sub x9, x24, x9
    cmp x9, #200
    b.gt 2f
1:  mov x0, x26
    bl Lenemy
    cbnz w0, 3f
2:  mov x0, x26
    bl Lsupport
    MCLR M_ATTACK
3:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; _brain_killed(EN*, x1 attacker EN*/1/0): the game's death hook tells of everything that dies: what the player or an
; arrow of the player killed is kept here, for its own mind is gone at once
FN _brain_killed
    cmp x1, #1
    b.lo 9f
    b.eq 1f
    ldr w9, [x1, #EN_OWNER]
    mov w10, #0x7fffffff                ; _xpl_player_id
    cmp w9, w10
    b.ne 9f
    ldr x9, [x1, #EN_AI]                ; a tamed wolf has a mind and hits for itself
    cbnz x9, 9f
1:  ldr w9, [x0, #EN_ID]
    ADR x10, Lb_kills
    ldr w11, [x10]
    add w11, w11, #1
    str w11, [x10]
    and w11, w11, #(KILLS - 1)
    add x10, x10, #4
    str w9, [x10, w11, uxtw #2]
9:  ret
; support(x0 its former target or 0): Axolotl.onStopAttacking: the player killed it and is near: help
Lsupport:
    cmp x0, #1
    b.ls 9f
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_ALIVE
    b.ne 9f
    ldr w9, [x0, #EN_ID]
    ADR x10, Lb_kills
    mov w11, #KILLS
2:  ldr w12, [x10, w11, uxtw #2]        ; [1] to [KILLS]
    cmp w12, w9
    b.eq 3f
    subs w11, w11, #1
    b.ne 2b
9:  ret
3:
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    mvn w10, w10
    tst w10, #TIF_PRESENT
    b.ne 9f
    ldr x10, [x9, #PV_LEVEL]
    ldr x11, [x19, #EN_LEVEL]
    cbz x10, 1f
    cmp x10, x11
    b.ne 9f
1:  add x10, x9, #PV_BOX
    ldp d16, d17, [x10]                 ; the player's box in its own, 20 blocks wider
    ldp d18, d19, [x10, #16]
    ldp d20, d21, [x10, #32]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp s3, s4, [x19, #EN_WIDTH]
    fcvt d3, s3
    fcvt d4, s4
    fmov d5, #0.5
    fmul d3, d3, d5
    fmov d6, #20.0
    fadd d3, d3, d6
    fadd d4, d4, d6
    fsub d5, d0, d3
    fadd d0, d0, d3
    fsub d7, d1, d6
    fadd d1, d1, d4
    fsub d22, d2, d3
    fadd d2, d2, d3
    fcmp d16, d0
    fccmp d17, d1, #0, mi
    fccmp d18, d2, #0, mi
    fccmp d5, d19, #0, mi
    fccmp d7, d20, #0, mi
    fccmp d22, d21, #0, mi
    b.pl 9f
    ADR x9, _brain_support_fn
    ldr x9, [x9]
    cbz x9, 9f
    br x9
9:  ret

Lchase:                                 ; SetWalkTargetFromAttackTargetIfTargetOutOfReach
    ENTER
    LACKS M_ATTACK, 8f
    bl Lattacked
    mov x26, x0
    cbz x0, 1f
    mov x1, x0
    mov x0, x19
    bl _ai_in_reach
    cbz w0, 1f
    mov x0, x26
    bl _br_visible
    cbz w0, 1f
    MCLR M_WALK
    b 7f
1:  cbz x26, 7f                         ; gone: StopAttacking sees to it
    mov x0, x26
    mov w1, #TRF_EYE
    bl _br_look_who
    mov w0, #1
    bl Laxo_speed
    mov x0, x26
    mov w1, #0
    mov w2, #0
    bl _br_walk_who
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
Lbite:                                  ; MeleeAttack(20)
    ENTER
    HAVE M_ATTCD, 8f
    LACKS M_ATTACK, 8f
    bl Lattacked
    mov x26, x0
    bl _br_visible
    cbz w0, 9f
    mov x0, x19
    mov x1, x26
    bl _ai_in_reach
    cbz w0, 9f
    mov x0, x26
    mov w1, #TRF_EYE
    bl _br_look_who
    ldr w9, [x19, #EN_SWING]            ; LivingEntity.swing
    cmp w9, #0
    ccmp w9, #4, #0, ne
    b.lt 1f
    mov w9, #1
    str w9, [x19, #EN_SWING]
1:  ldr x9, [x20, #AI_SPEC]
    ldr x9, [x9, #SP_HURT]
    cbz x9, 2f
    mov x0, x19
    mov x1, x26
    blr x9
2:  mov x9, #20
    MTTL M_ATTCD, x9
    mov w0, #1
    LEAVE
8:  mov w0, #0
9:  LEAVE

; TryFindLiquidNearby for water: 6 blocks around, by distance along the axes; water under air is taken at once, else
; the first that is not right beside it
Lliquid:
    ENTER 48                            ; found[3], there is one
    HAVE M_WALK, 8f
    tbnz w9, #M_ATTACK, 8f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    bl _br_pbf
    tst w0, #PBF_FWATER
    b.ne 8f
    ldr x9, [x22, #BE_X]
    cmp x24, x9
    b.ge 1f
    add x9, x24, #22
    str x9, [x22, #BE_X]
    b 7f
1:  str wzr, [sp, #12]
    str x22, [sp, #32]
    mov w22, #0                         ; distance
2:  mov w26, #-6
3:  mov w27, #-6
4:  cmp w26, #0
    cneg w9, w26, mi
    sub w28, w22, w9
    cmp w27, #0
    cneg w9, w27, mi
    subs w28, w28, w9
    b.lt 5f
    cmp w28, #6
    b.gt 5f
    bl Lliq1
    cbnz w0, 6f
    cbz w28, 5f
    neg w28, w28
    bl Lliq1
    cbnz w0, 6f
5:  add w27, w27, #1
    cmp w27, #6
    b.le 4b
    add w26, w26, #1
    cmp w26, #6
    b.le 3b
    add w22, w22, #1
    cmp w22, #18
    b.le 2b
6:  ldr x22, [sp, #32]
    ldr w9, [sp, #12]
    cbz w9, 61f
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    bl _br_look_block
    FS s0, 0x3e19999a
    mov w4, #0
    bl _br_walk_block
61: add x9, x24, #40
    str x9, [x22, #BE_X]
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; liq1(w26-w28 offset; the caller's frame) -> w0 1: take the one in found
Lliq1:
    orr w9, w26, w28                    ; not its own column
    cbz w9, 9f
    stp x29, x30, [sp, #-32]!
    ldp w1, w2, [sp, #32+16]
    ldr w3, [sp, #32+24]
    add w1, w1, w26
    add w2, w2, w27
    add w3, w3, w28
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    bl _br_pbf
    tst w0, #PBF_WBLOCK
    mov w0, #0
    b.eq 8f
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    add w2, w2, #1
    bl _br_pbf
    ands w0, w0, #PBF_AIR
    b.ne 7f
    ldr w9, [sp, #32+12]
    cbnz w9, 8f
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    scvtf d3, w1
    scvtf d4, w2
    scvtf d5, w3
    fmov d0, #0.5
    fadd d3, d3, d0
    fadd d4, d4, d0
    fadd d5, d5, d0
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fmov d1, #2.25
    fcmp d0, d1
    b.mi 8f
7:  ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    stp w1, w2, [sp, #32]
    mov w9, #1
    stp w3, w9, [sp, #32+8]
8:  ldp x29, x30, [sp], #32
    ret
9:  mov w0, #0
    ret

; restricted(w1, w2, w3 block, w4 h) -> w0 1: GoalUtils.isRestricted: it is near its home, the place is not
Lrestricted:
    ldr w9, [x20, #AI_HOMER]
    cmn w9, #1
    b.eq 8f
    ldp w10, w11, [x20, #AI_HOME]
    ldr w12, [x20, #AI_HOME+8]
    scvtf d0, w10
    scvtf d1, w11
    scvtf d2, w12
    fmov d6, #0.5
    fadd d0, d0, d6
    fadd d1, d1, d6
    fadd d2, d2, d6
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
    add w13, w9, w4
    add w13, w13, #1
    scvtf d1, w13
    fmul d1, d1, d1
    fcmp d0, d1
    b.pl 8f
    sub w10, w10, w1
    sub w11, w11, w2
    sub w12, w12, w3
    smull x10, w10, w10
    smaddl x10, w11, w11, x10
    smaddl x10, w12, w12, x10
    smull x9, w9, w9
    cmp x10, x9
    cset w0, ge
    ret
8:  mov w0, #0
    ret

; RandomStroll.swim: a place in the water, each step farther out as long as there is water
.section __TEXT,__const
Lsteps: .byte 1,1, 3,3, 5,5, 6,5, 7,7, 10,7
.text
.p2align 2
Lswimstroll:
    ENTER 64                            ; the last good place, the new one
    HAVE M_WALK, 8f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.eq 8f
    mov w26, #0                         ; step
    mov w27, #0                         ; there is a good place
1:  ADR x9, Lsteps
    add x9, x9, w26, uxtw #1
    ldrb w28, [x9]
    ldrb w23, [x9, #1]
    cbnz w27, 2f
    mov x0, x19
    mov w1, w28
    mov w2, w23
    add x3, sp, #32
    bl _ai_rand_swim
    cbz w0, 6f
    b 4f
2:  ldp d0, d1, [sp]                    ; on in the same direction
    ldr d2, [sp, #16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d6, d0, d0
    fmul d7, d1, d1
    fadd d6, d6, d7
    fmul d7, d2, d2
    fadd d6, d6, d7
    fsqrt d6, d6
    FD d7, 0x3ee4f8b588e368f1           ; 1e-5
    fcmp d6, d7
    b.pl 3f
    movi d0, #0
    movi d1, #0
    movi d2, #0
    fmov d6, #1.0
3:  fdiv d0, d0, d6
    fdiv d1, d1, d6
    fdiv d2, d2, d6
    scvtf d6, w28
    scvtf d7, w23
    fmul d0, d0, d6
    fmul d1, d1, d7
    fmul d2, d2, d6
    fadd d0, d3, d0
    fadd d1, d4, d1
    fadd d2, d5, d2
    stp d0, d1, [sp, #32]
    str d2, [sp, #48]
4:  ldp d0, d1, [sp, #32]
    ldr d2, [sp, #48]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    mov w4, w28
    bl Lrestricted                      ; keeps w1-w3
    cbnz w0, 6f
    bl _br_pbf
    tst w0, #(PBF_FWATER | PBF_FLAVA)
    b.eq 6f
    ldp q0, q1, [sp, #32]
    stp q0, q1, [sp]
    mov w27, #1
    add w26, w26, #1
    cmp w26, #6
    b.lo 1b
6:  cbz w27, 7f
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    fmov s3, #0.5
    bl _br_walk_point
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

Laxolook:                               ; SetWalkTargetFromLookTarget: only where it is the same, wet or dry
    HAVE M_WALK, Ltno
    tbz w9, #M_LOOK, Ltno
    IN
    add x0, x21, #BR_LOOK
    bl _br_trblock
    cbz w0, 9f
    bl _br_pbf
    ubfx w9, w0, #3, #1                 ; PBF_FWATER
    ldr w10, [x19, #EN_FLAGS]
    ubfx w10, w10, #4, #1
    cmp w9, w10
    b.ne 8f
    mov w0, #0
    bl Laxo_speed
    mov w2, #3
    str s0, [x21, #BR_WSPD]
    add x9, x21, #BR_LOOK
    ldp q0, q1, [x9]
    ldp x29, x30, [sp], #16
    b 1f
1:  str w2, [x21, #BR_WCLOSE]
    add x9, x21, #BR_WALK
    stp q0, q1, [x9]
    MSET M_WALK
    mov w0, #1
    ret
8:  mov w0, #0
9:  OUT
Linwater:
    ldr w0, [x19, #EN_FLAGS]
    ubfx w0, w0, #4, #1
    ret
Longround:
    ldr w0, [x19, #EN_FLAGS]
    ubfx w0, w0, #1, #1
    ret
.endif
