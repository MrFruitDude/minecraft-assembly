; The creaking and its heart: who the heart calls at night, their link, trails and resin; the gaze that freezes it, its brain,
; its blow, how it takes a hit and how it ends. Main thread only. The manual is docs/PARITY-creaking.md. Ported from
; reference/horizon/crates/horizon-client/src: mobs/creaking.rs, mobs/creaking_heart.rs, mobs/monster_brain.rs (creaking_packages),
; game/mobs/creaking.rs.
;
;   _creak_init()                       after the other mobs' inits. Again is fine
;   _creak_be_tick(BE*), _creak_be_free(BE*), _creak_be_save(BE*)      from the chains of the block entities; others return at once
;   _creak_signal(LVL*, w1 x, w2 y, w3 z) -> w0        what a comparator reads
;   _creak_gone(LVL*, w1 x, w2 y, w3 z, w4 old state)  another block took the heart's place, its record is still there
;   _creak_broken(LVL*, w1 x, w2 y, w3 z, w4 1 = in creative mode)     before a player's hand takes the heart away
;   _creak_portal(EN*) -> w0 1          it may not go through a portal
;
; A heart's record is an HR behind BE_DATA, made the first time it ticks. The link to the creaking is its id and its UUID, never a
; pointer: either may be loaded before the other. What a creaking has beyond a brain is in its AI record (CU_).
; Heart functions (hr_) have x19 LVL*, x20 BE*, x21 HR*, x23 P, x28 _bx. The brain's functions as in animal_water_brain.s.
.set BRAIN_DEFS_ONLY, 1
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "blk.inc"
.include "ge.inc"
.include "../animal_water_brain.s"

; ================================================================ layouts
; CU: in the AI record, zero when it is made
.set CU_INV, AI_USER            ; i32 ticks left of the flash and of the blow
.set CU_ATT, AI_USER+4
.set CU_TEAR, AI_USER+8         ; u32 its heart was broken: it twitches to death
.set CU_EYES, AI_USER+12        ; u32 they glow, while it dies
.set CU_NEXTF, AI_USER+16       ; i32 when they change next
.set CU_ACTIVE, AI_USER+20      ; u32
.set CU_FROZEN, AI_USER+24      ; u32
.set CU_AMB, AI_USER+28         ; i32 ambient sound timer
.set CU_STUCK, AI_USER+32       ; i32 how often in a row a player's eyes were inside it
.set CU_BOUND, AI_USER+36       ; u32 it belongs to the heart at
.set CU_HOME, AI_USER+40        ; i32[3]
.set CU_NEAR, AI_USER+52        ; u32 NEAREST_PLAYERS holds the player
.set CU_ATTK, AI_USER+56        ; u32 so does NEAREST_VISIBLE_ATTACKABLE_PLAYERS
.set CU_DEATH, AI_USER+60       ; i32 ticks of twitching
.set CU_KB, AI_USER+64          ; f32 its own knockback resistance, while it is frozen
; what entmodel.s draws
.set DR_ATTACK, EN_DATA0+4      ; the age an animation began, 0 = it does not run
.set DR_INVUL, EN_DATA0+8
.set DR_DEATH, EN_DATA0+12
.set DR_FLAGS, EN_DATA0+36
.set DRF_ANGRY, 12              ; bits: the eyes glow; it does not walk
.set DRF_STILL, 13
; HR: a heart
.set HR_PTR, BE_DATA            ; HR* in its BE
.set HR_LINK, 0                 ; u32 it has a creaking
.set HR_ID, 4                   ; i32 its id, 0 = only the UUID is known
.set HR_UUID, 8                 ; u64[2] as EN_UUID
.set HR_EXIST, 24               ; i32 ticksExisted
.set HR_TICKER, 28
.set HR_EMIT, 32                ; i32 ticks of trails left
.set HR_HAST, 36                ; u32 HR_TARGET is set
.set HR_TARGET, 40              ; f64[3]
.set HR_SIGNAL, 64
.set HR_SIZE, 72
.set NV_SIZE, 48                ; nbt.s
.set NV_PTR, 0
.set NV_COUNT, 20
.set TAG_INTS, 11
.set PO_COLOR, 0                ; particle.s
.set PO_FLAGS, 32
.set PO_TARGET, 64
.set PO_TICKS, 88
.set PO_SIZE, 112
.set POF_TARGET, 4
.set TWITCH, 46                 ; TWITCH_DEATH_DURATION + 1

; cr: what init looked up
.set CR_READY, 0
.set CR_TYPE, 4                 ; entity type
.set CR_BE, 8                   ; block entity type
.set CR_DMOB, 12                ; damage types
.set CR_DMAGIC, 16              ; indirect_magic
.set CR_TPROJ, 20               ; tag is_projectile
.set CR_WOOD, 24                ; block states: pale_oak_wood, an awake heart
.set CR_AWAKE, 28
.set CR_PTRAIL, 32              ; particles T_*
.set CR_PCRUMBLE, 36
.set CR_RMOBS, 40               ; i32 rules: spawn_mobs, spawn_monsters, block_drops
.set CR_RMONST, 44
.set CR_RDROPS, 48
.set CR_CLUMP, 52               ; block state resin_clump
.set CR_ETS, 56                 ; ET*
.set CR_EVOKER, 120             ; entity type
.set CR_DFIREWORK, 124
.set CS_AMBIENT, 64             ; sounds
.set CS_ACTIVATE, 68
.set CS_DEACT, 72
.set CS_ATTACK, 76
.set CS_SWAY, 80
.set CS_FREEZE, 84
.set CS_UNFREEZE, 88
.set CS_SPAWN, 92
.set CS_DEATH, 96
.set CS_TWITCH, 100
.set CS_HURT, 104               ; entity.hostile.hurt
.set CS_HHURT, 108              ; block.creaking_heart.hurt, .spawn, block.resin.place
.set CS_HSPAWN, 112
.set CS_RESIN, 116

.ifndef CREAK_DEFS_ONLY
.ifdef CREAK_TEST               ; test/t_creaking.s calls these itself
.globl cr, cr_make, cr_update, cr_canmove, cr_looked, cr_sees, cr_ai, cr_protected, cr_transient, hr_of, cr_brain
.endif
.data
.p2align 3
cr: .long 0, -1, -1                     ; no type is the creaking's before init
    .space 128-12
.zerofill __DATA,__bss,cr_boxes,48*BOX_MAX,3
.comm _xpl_blast, 4, 2          ; explode.s: 1 while a blast takes blocks away
.comm _xpl_who, 8, 3            ; and who is to blame for it: 1 the player

.endif

.macro CRI w, o                 ; \w = field \o of cr, clobbers x16
    adrp x16, cr@PAGE
    add x16, x16, cr@PAGEOFF
    ldr \w, [x16, #\o]
.endm
.macro FSC s, v                 ; f32 constant, clobbers x9
    adr x9, 7770f
    ldr \s, [x9]
    b 7771f
7770: .float \v
7771:
.endm
.macro FDC d, v
    adr x9, 7770f
    ldr \d, [x9]
    b 7771f
    .p2align 2
7770: .double \v
7771:
.endm
.macro ALIVE e                  ; eq = alive and not removed. Clobbers w9, w10
    ldr w9, [\e, #EN_FLAGS]
    mov w10, #(EF2_ALIVE | EF2_REMOVED)
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
.endm
; the brain's registers from x19; \none without a brain
.macro BREGS none
    ldr x20, [x19, #EN_AI]
    cbz x20, \none
    mov w9, #AI_TARGETS
    add x21, x20, x9
    ldr x25, [x21]
    ADR x9, cr_brain
    cmp x25, x9
    b.ne \none
    ldr x9, [x19, #EN_LEVEL]
    ldr x24, [x9, #LVL_TIME]
.endm
.macro TTL m, n                 ; memory \m for \n ticks. Clobbers x9-x11
    mov x11, #\n
    MTTL \m, x11
.endm
.macro BVDEF name, start, tick, stop, flags=0
\name: .quad \start, \tick, \stop, \flags
.endm
.macro SAY snd
    mov w0, #\snd
    bl cr_say
.endm
; From a heart's BE* in x0: the registers of hr_. The level the block rules had is kept at [sp, #\at] until HRCLOSE
.macro HROPEN at=0
    mov x20, x0
    ldr x19, [x20, #BE_LEVEL]
    ADR x28, _bx
    ldr x9, [x28, #BX_LVL]
    str x9, [sp, #\at]
    str x19, [x28, #BX_LVL]
    ldp w1, w2, [x20, #BE_POS]
    ldr w3, [x20, #BE_POS+8]
    PK x23, w1, w2, w3
    bl hr_of
.endm
.macro HRCLOSE at=0
    ldr x9, [sp, #\at]
    str x9, [x28, #BX_LVL]
.endm

.ifndef CREAK_DEFS_ONLY
.section __DATA,__const
.p2align 3
    BVDEF cv_swim, cs_swim, ct_swim, 0
    BVDEF cv_start, cs_start, 0, 0, BVF_ONCE
    BVDEF cv_chase, cs_chase, 0, 0, BVF_ONCE
    BVDEF cv_look, cs_look, 0, 0, BVF_ONCE
    BVDEF cv_melee, cs_melee, 0, 0, BVF_ONCE
    BVDEF cv_stop, cs_stop, 0, 0, BVF_ONCE
    BVDEF cv_move, cs_move, ct_move, ce_move
; CreakingAi's activities by priority, those of one priority as their slots come (monster_brain.rs creaking_packages)
cr_list:
    BD cv_swim, ACT_CORE, 60, 60
    BD _bv_look, ACT_CORE, 45, 90
    BD cv_move, ACT_CORE, 150, 250
    BD cv_start, ACT_IDLE
    BD cv_chase, ACT_FIGHT
    BD cv_look, ACT_IDLE
    BD cv_melee, ACT_FIGHT
    BD _bv_gate, ACT_IDLE, GTF_SHUFFLE, 0, 0, 9, 3
    BD cv_stop, ACT_FIGHT
    BD _bv_stroll, ACT_KID, 0, 0, 0.3, 0, 0, 2      ; 9
    BD _bv_walklook, ACT_KID, 0, 0, 0.3, 3, 0, 2
    BD _bv_nothing, ACT_KID, 30, 60
cr_sensors: .quad _bs_living, cr_sense
cr_brain:
    .quad cr_list, cr_sensors, 0, cr_activity, cr_post, 0, 0, 0, 0
    .long 9, 12, 2, 0
    .float 0, 0, 0
    .long 0
    .float 0
    .long 30, 31, 0
.p2align 3
cr_goals:
    GOALS_END
cr_spec:
    .quad cr_goals, 0
    .long SPF_FLOAT | SPF_HOMEPATH, NAV_GROUND, MV_GROUND, LK_DEFAULT
    .space SP_WALKVAL - SP_LOOK - 4
    .quad cr_walkval, cr_ai
    .space SP_SIZE - SP_CUSTOM - 8
.section __TEXT,__const
cr_key: .asciz "creaking"
    .byte 0
.text
.p2align 2

; ================================================================ the heart: its record and its creaking
; hr_of(x20 BE*) -> x21 HR*, made from the saved data the first time: "creaking" is the UUID of its protector
hr_of:
    ldr x21, [x20, #HR_PTR]
    cbz x21, 1f
    ret
1:  stp x29, x30, [sp, #-(16+NV_SIZE)]!
    mov x29, sp
    mov x0, #HR_SIZE
    bl _rt_alloc
    mov x21, x0
    str x0, [x20, #HR_PTR]
    add x0, sp, #16
    mov x1, x20
    ADR x2, cr_key
    bl _bg_rawget
    cmp w0, #TAG_INTS
    b.ne 2f
    ldr w9, [sp, #16+NV_COUNT]
    cmp w9, #4
    b.ne 2f
    ldr x9, [sp, #16+NV_PTR]
    ldp x9, x10, [x9]
    rev x9, x9
    rev x10, x10
    stp x9, x10, [x21, #HR_UUID]
    mov w9, #1
    str w9, [x21, #HR_LINK]
2:  ldp x29, x30, [sp], #(16+NV_SIZE)
    ret

; hr_drop(): it has no creaking any more
hr_drop:
    stp wzr, wzr, [x21, #HR_LINK]
    mov x0, x20
    b _lvl_be_changed

; hr_prot() -> x0 EN* of its creaking, 0 without one or while it is not there: protector. One that lies dying still counts. One that
; only the save names is given up 30 ticks after the heart came back
hr_prot:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldp w9, w0, [x21, #HR_LINK]
    cbz w9, 8f
    cbz w0, 2f
    bl _ent_by_id
    cbz x0, 1f
    ldr x9, [x0, #EN_LEVEL]
    cmp x9, x19
    b.eq 9f
1:  str wzr, [x21, #HR_ID]
    str wzr, [x21, #HR_EXIST]
2:  ldr x0, [x19, #LVL_ENTS]
    cbz x0, 5f
    ldp x10, x11, [x21, #HR_UUID]
    ldr x0, [x0]                        ; LE_HEAD
3:  cbz x0, 5f
    ldp x12, x13, [x0, #EN_UUID]
    cmp x12, x10
    ccmp x13, x11, #0, eq
    b.ne 4f
    ldr w12, [x0, #EN_FLAGS]
    mov w13, #EF2_REMOVED
    tst w12, w13
    b.ne 4f
    ldr w9, [x0, #EN_ID]
    str w9, [x21, #HR_ID]
    b 9f
4:  ldr x0, [x0, #E_LNEXT]
    b 3b
5:  ldr w9, [x21, #HR_EXIST]
    cmp w9, #30
    b.lt 8f
    bl hr_drop
8:  mov x0, #0
9:  ldp x29, x30, [sp], #16
    ret

; hr_dist(x0 EN*) -> d0 from the middle of the heart's floor: distance_to. Clobbers x9-x11, d1-d4
hr_dist:
    ldp w9, w10, [x20, #BE_POS]
    ldr w11, [x20, #BE_POS+8]
    fmov d4, #0.5
    scvtf d1, w9
    scvtf d2, w10
    scvtf d3, w11
    fadd d1, d1, d4
    fadd d3, d3, d4
    ldr d0, [x0, #EN_POS]
    fsub d0, d0, d1
    ldr d1, [x0, #EN_POS+8]
    fsub d1, d1, d2
    ldr d2, [x0, #EN_POS+16]
    fsub d2, d2, d3
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d0, d0
    ret

; cr_centre(x0 EN*, x1 f64 out[3]): Mob::center. Leaf, clobbers d0-d3
cr_centre:
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    ldr s3, [x0, #EN_HEIGHT]
    fcvt d3, s3
    fmov d4, #0.5
    fmul d3, d3, d4
    fadd d1, d1, d3
    stp d0, d1, [x1]
    str d2, [x1, #16]
    ret

; hr_middle(x0 P) -> d0-d2 the middle of that block
hr_middle:
    UNP x0
    fmov d3, #0.5
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    ret
; hr_sound(w0 offset in cr, d0-d2 where, s3 volume)
hr_sound:
    ADR x9, cr
    ldr w1, [x9, w0, uxtw]
    mov x0, x19
    fmov s4, #1.0
    tbnz w1, #31, 1f
    b _lvl_sound
1:  ret

; hr_emit(w0 how many, w1 1 = towards the creaking): emit_particles: trails between the two
hr_emit:
    ENTER PO_SIZE + 48
    mov w22, w0
    mov w24, w1
    bl hr_prot
    cbz x0, 9f
    add x1, sp, #PO_SIZE
    bl _ent_box
    mov x0, sp
    mov w1, #PO_SIZE
    bl _bzero
    ADR x9, hr_colours
    ldr q0, [x9, w24, uxtw #4]
    str q0, [sp, #PO_COLOR]
    mov w9, #POF_TARGET
    str w9, [sp, #PO_FLAGS]
1:  cbz w22, 9f
    sub w22, w22, #1
.irp n, 0, 1, 2                         ; somewhere in it
    add x0, x19, #LVL_RNG
    bl _lr_double
    ldr d1, [sp, #PO_SIZE + 8*\n]
    ldr d2, [sp, #PO_SIZE + 24 + 8*\n]
    fsub d2, d2, d1
    fmul d0, d0, d2
    fadd d0, d1, d0
    fmov d1\n, d0
.endr
.irp n, 0, 1, 2                         ; and somewhere in the heart
    add x0, x19, #LVL_RNG
    bl _lr_double
    ldr w9, [x20, #BE_POS + 4*\n]
    scvtf d1, w9
    fadd d0, d1, d0
    str d0, [sp, #PO_TARGET + 8*\n]
.endr
    cbz w24, 2f
    ldp d0, d1, [sp, #PO_TARGET]
    ldr d2, [sp, #PO_TARGET+16]
    stp d10, d11, [sp, #PO_TARGET]
    str d12, [sp, #PO_TARGET+16]
    fmov d10, d0
    fmov d11, d1
    fmov d12, d2
2:  mov w1, #40
    bl _bx_rand
    add w0, w0, #10
    str w0, [sp, #PO_TICKS]
    CRI w0, CR_PTRAIL
    tbnz w0, #31, 1b
    mov x1, sp
    mov w2, #3                          ; whatever the options say, however far
    fmov d0, d10
    fmov d1, d11
    fmov d2, d12
    movi d3, #0
    movi d4, #0
    movi d5, #0
    bl _pt_add_with
    b 1b
9:  LEAVE
.section __TEXT,__const
.p2align 4
hr_colours:                             ; CREAKING_GRAY 6250335, CREAKING_ORANGE 16545810, each / 255
    .long 0x3ebebebf, 0x3ebebebf, 0x3ebebebf, 0x3f800000
    .long 0x3f7cfcfd, 0x3ef0f0f1, 0x3d909091, 0x3f800000
.text
.p2align 2

; _creak_be_tick(BE*): serverTick of a heart, not once it is uprooted
FN _creak_be_tick
    ldr w9, [x0, #BE_TYPE]
    ADR x10, cr
    ldp w12, w11, [x10, #CR_TYPE]
    cmp w9, w11
    b.ne 1f
    ldr w12, [x10, #CR_READY]
    cbz w12, 1f
    ldr x9, [x0, #BE_LEVEL]
    cbz x9, 1f
    ldr w9, [x9, #LVL_AUTH]
    cbnz w9, 2f
1:  ret
2:  ENTER 48
    HROPEN
    ldp w1, w2, [x20, #BE_POS]
    ldr w2, [x20, #BE_POS+8]
    asr w1, w1, #4
    asr w2, w2, #4
    bl _sculk_ticking
    cbz w0, 9f
    GET x23
    mov w26, w0
    BNISA w26, CreakingHeart, 9f
    GP w26, creaking_heart_state
    cmp w0, #HEART_UPROOTED
    b.eq 9f
    ldr w9, [x21, #HR_EXIST]
    add w9, w9, #1
    str w9, [x21, #HR_EXIST]
    ; computeAnalogOutputSignal: 15 beside it, 0 from 32 blocks on
    mov w22, #0
    bl hr_prot
    cbz x0, 3f
    bl hr_dist
    mov w9, #32
    scvtf d1, w9
    fminnm d0, d0, d1
    fdiv d0, d0, d1
    fmov d1, #15.0
    fmul d0, d0, d1
    fcvtms w9, d0
    mov w22, #15
    sub w22, w22, w9
3:  ldr w9, [x21, #HR_SIGNAL]
    cmp w9, w22
    b.eq 4f
    str w22, [x21, #HR_SIGNAL]
    BLKOF w1, w26
    mov x0, x23
    bl _bx_outsig
4:  ldr w24, [x21, #HR_EMIT]
    cmp w24, #0
    b.le 7f
    cmp w24, #50
    b.le 5f
    mov w0, #1
    mov w1, #1
    bl hr_emit
    mov w0, #1
    mov w1, #0
    bl hr_emit
5:  mov w9, #10
    udiv w10, w24, w9
    msub w10, w10, w9, w24
    cbnz w10, 6f
    ldr w9, [x21, #HR_HAST]
    cbz w9, 6f
    bl hr_prot
    cbz x0, 51f
    add x1, x21, #HR_TARGET
    bl cr_centre
51: mov x0, x23                         ; the sound wanders from the creaking to the heart
    bl hr_middle
    mov w9, #100
    sub w9, w9, w24
    scvtf d3, w9
    FDC d4, 0.8
    fmul d3, d4, d3
    mov w9, #100
    scvtf d4, w9
    fdiv d3, d3, d4
    FDC d4, 0.2
    fadd d3, d4, d3
    ldp d4, d5, [x21, #HR_TARGET]
    ldr d6, [x21, #HR_TARGET+16]
    fmov d7, #0.5
.irp n, 0, 1, 2
    .if \n == 0
    fsub d0, d0, d4
    fmul d0, d0, d3
    fadd d0, d0, d4
    .elseif \n == 1
    fsub d1, d1, d5
    fmul d1, d1, d3
    fadd d1, d1, d5
    .else
    fsub d2, d2, d6
    fmul d2, d2, d3
    fadd d2, d2, d6
    .endif
    frintm d\n, d\n
    fadd d\n, d\n, d7
.endr
    scvtf s3, w24
    fmov s4, #2.0
    fdiv s3, s3, s4
    mov w9, #100
    scvtf s4, w9
    fdiv s3, s3, s4
    fmov s4, #0.5
    fadd s3, s3, s4
    mov w0, #CS_HHURT
    bl hr_sound
6:  sub w24, w24, #1
    str w24, [x21, #HR_EMIT]
7:  ldr w9, [x21, #HR_TICKER]
    sub w10, w9, #1
    str w10, [x21, #HR_TICKER]
    tbz w9, #31, 9f
    bl hr_update
9:  HRCLOSE
    LEAVE

; hr_update(): about once a second: server_tick_update: its state, then a new creaking or whether the old one may stay
hr_update:
    ENTER
    mov w1, #5
    bl _bx_rand
    add w0, w0, #20
    str w0, [x21, #HR_TICKER]
    GET x23
    mov w26, w0
    mov x1, x23
    bl _bx_heartlogs
    mov w24, w0
    bl _bx_creaktime
    mov w25, w0
    ldr w9, [x21, #HR_LINK]
    orr w9, w9, w24
    mov w27, #HEART_DORMANT
    cmp w25, #0
    mov w10, #HEART_AWAKE
    csel w27, w27, w10, eq
    cmp w9, #0
    mov w10, #HEART_UPROOTED
    csel w27, w10, w27, eq
    GP w26, creaking_heart_state
    cmp w0, w27
    b.eq 1f
    SP w26, creaking_heart_state, w27
    mov x0, x23
    mov w1, w26
    bl _bx_set3
    cmp w27, #HEART_UPROOTED
    b.eq 9f
1:  ldr w9, [x21, #HR_LINK]
    cbnz w9, 4f
    cmp w27, #HEART_AWAKE
    b.ne 9f
    ; ServerLevel.isSpawningMonsters
    ldr w9, [x19, #LVL_DIFFICULTY]
    cbz w9, 9f
    mov w0, #CR_RMOBS
    bl cr_rule
    cbz w0, 9f
    mov w0, #CR_RMONST
    bl cr_rule
    cbz w0, 9f
    bl hr_near
    cbz w0, 9f
    bl hr_spawn
    cbz x0, 9f
    ldr w9, [x0, #EN_ID]
    mov w10, #1
    stp w10, w9, [x21, #HR_LINK]
    ldp x9, x10, [x0, #EN_UUID]
    stp x9, x10, [x21, #HR_UUID]
    mov x0, x20
    bl _lvl_be_changed
    b 9f
4:  bl hr_prot
    cbz x0, 9f
    mov x22, x0
    bl hr_stuck
    cbnz w0, 5f
    mov x0, x22
    bl hr_dist
    FDC d1, 34.0
    fcmp d0, d1
    b.gt 5f
    cbnz w25, 9f
    ldr w9, [x22, #EN_FLAGS]
    tst w9, #EF2_PERSIST
    b.ne 9f
5:  mov w0, #0
    bl hr_remove
9:  LEAVE

; cr_rule(w0 field of cr) -> w0 a game rule. Leaf, x9, x10
cr_rule:
    ADR x9, cr
    ldrsw x10, [x9, w0, uxtw]
    mov w0, #1
    tbnz x10, #63, 1f
    ADR x9, _sv_rules
    ldr w0, [x9, x10, lsl #2]
1:  ret

; hr_near() -> w0 1: player_near: a player within 32 blocks of its corner who is no spectator. Leaf
hr_near:
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    mov w11, #(TIF_PRESENT | TIF_SPECTATOR)
    and w10, w10, w11
    cmp w10, #TIF_PRESENT
    b.ne 8f
    ldr x10, [x9, #PV_LEVEL]
    cmp x10, #0
    ccmp x10, x19, #4, ne
    b.ne 8f
    ldp w10, w11, [x20, #BE_POS]
    ldr w12, [x20, #BE_POS+8]
    scvtf d3, w10
    scvtf d4, w11
    scvtf d5, w12
    ldp d0, d1, [x9, #PV_POS]
    ldr d2, [x9, #PV_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    mov w9, #1024
    scvtf d1, w9
    fcmp d0, d1
    cset w0, mi
    ret
8:  mov w0, #0
    ret

; hr_stuck(x22 EN*) -> w0 1: protector_stuck: the eyes of a player it knows of are inside it the fifth time in a row
hr_stuck:
    ENTER 48
    ldr x24, [x22, #EN_AI]
    cbz x24, 8f
    ldr w9, [x24, #CU_NEAR]
    cbz w9, 7f
    ADR x26, _ai_player
    ldr w10, [x26, #PV_FLAGS]
    mov w11, #(TIF_PRESENT | TIF_SPECTATOR)
    and w10, w10, w11
    cmp w10, #TIF_PRESENT
    b.ne 7f
    mov x0, x22
    mov x1, sp
    bl _ent_box
    ldr d0, [x26, #PV_POS]
    ldr d1, [x26, #PV_EYEY]
    ldr d2, [x26, #PV_POS+16]
    ldp d3, d4, [sp]
    ldp d5, d6, [sp, #16]
    ldp d7, d16, [sp, #32]
    fcmp d0, d3                         ; its far faces are outside
    b.mi 7f
    fcmp d1, d4
    b.mi 7f
    fcmp d2, d5
    b.mi 7f
    fcmp d0, d6
    b.pl 7f
    fcmp d1, d7
    b.pl 7f
    fcmp d2, d16
    b.pl 7f
    ldr w9, [x24, #CU_STUCK]
    add w9, w9, #1
    str w9, [x24, #CU_STUCK]
    cmp w9, #4
    cset w0, gt
    LEAVE
7:  str wzr, [x24, #CU_STUCK]
8:  mov w0, #0
    LEAVE

; hr_remove(w0 1 = somebody broke the heart): remove_protector: it falls apart, or twitches to death
hr_remove:
    ENTER
    mov w22, w0
    bl hr_prot
    cbz x0, 9f
    cbz w22, 1f
    bl cr_twitch
    b 2f
1:  bl cr_teardown
2:  bl hr_drop
9:  LEAVE

; hr_spawn() -> x0 EN* or 0: spawn_protector (SpawnUtil.trySpawnMob, 5 tries, 16 around, 8 up and down,
; ON_TOP_OF_COLLIDER_NO_LEAVES)
hr_spawn:
    ENTER 64                            ; its box, then half its width and its height
    CRI w9, CR_TYPE
    ADR x10, _ent_g
    ldr x10, [x10, #G_TYPES]
    ubfiz x11, x9, #6, #32
    add x10, x10, x11
    ldp s0, s1, [x10, #ET_WIDTH]
    fmov s2, #2.0
    fdiv s0, s0, s2
    fcvt d0, s0
    fcvt d1, s1
    stp d0, d1, [sp, #48]
    mov w27, #5
1:  mov w1, #33
    bl _bx_rand
    sub w24, w0, #16
    mov w1, #33
    bl _bx_rand
    sub w9, w0, #16
    ldp w10, w11, [x20, #BE_POS]
    ldr w12, [x20, #BE_POS+8]
    add w24, w24, w10
    add w26, w9, w12
    add w25, w11, #8
    mov x0, x19
    mov w1, w24
    mov w2, w26
    bl _lvl_loaded
    cbz w0, 7f
    PK x22, w24, w25, w26               ; moveToPossibleSpawnPosition
    GET x22
    mov w26, #17
    mov w25, w0
2:  sub x22, x22, #1                    ; one down
    GET x22
    mov w24, w0
    BSF w25, SF_COLLIDES, 3f
    BTAG w24, leaves, 3f
    BSTUR w24, #DU, 4f
3:  mov w25, w24
    subs w26, w26, #1
    b.ne 2b
    b 7f
4:  add x0, x22, #1
    UNP x0
    fmov d3, #0.5
    scvtf d8, w1
    scvtf d9, w2
    scvtf d10, w3
    fadd d8, d8, d3
    fadd d10, d10, d3
    ldp d0, d1, [sp, #48]
    fsub d2, d8, d0
    fsub d3, d10, d0
    stp d2, d9, [sp]
    str d3, [sp, #16]
    fadd d2, d8, d0
    fadd d4, d9, d1
    fadd d3, d10, d0
    stp d2, d4, [sp, #24]
    str d3, [sp, #40]
    mov x0, x19
    mov x1, sp
    mov x2, #0
    mov w3, #1
    mov x4, #0
    bl _ent_boxes
    cbnz w0, 7f
    ; EntityType.create and finalizeSpawn draw for one that then stands in a liquid, too
    bl _bx_randf
    LF s1, 360.0
    fmul s11, s0, s1
    LF s2, 180.0
    fcmp s11, s2
    b.lt 41f
    fsub s11, s11, s1
41: add x0, x19, #LVL_RNG
    bl _lr_double
    fmov d12, d0
    add x0, x19, #LVL_RNG
    bl _lr_double
    fsub d12, d12, d0
    FDC d0, 0.11485000000000001
    fmul d12, d12, d0
    bl _bx_randf                        ; left handed or not
    mov x0, sp
    bl hr_liquid
    cbz w0, 5f
7:  subs w27, w27, #1
    b.ne 1b
    mov x0, #0
    LEAVE
5:  mov x0, x19
    CRI w1, CR_TYPE
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _ent_spawn
    cbz x0, 9f
    mov x22, x0
.irp o, EN_YAW, EN_PYAW, EN_HEADYAW, EN_PHEADYAW, EN_BODYYAW, EN_PBODYYAW
    str s11, [x22, #\o]
.endr
    add x1, x20, #BE_POS
    fmov d0, d12
    bl cr_born
    mov x0, x23
    bl hr_middle
    fmov s3, #1.0
    mov w0, #CS_HSPAWN
    bl hr_sound
    mov x0, x22
9:  LEAVE

; hr_liquid(x0 const f64 box[6]) -> w0 1 when there is water or lava in it: liquid_in
hr_liquid:
    ENTER
    ldp d0, d1, [x0]
    ldp d2, d3, [x0, #16]
    ldp d4, d5, [x0, #32]
    fcvtms w22, d0
    fcvtms w23, d1
    fcvtms w24, d2
    fcvtps w25, d3
    fcvtps w26, d4
    fcvtps w27, d5
1:  mov w20, w23
2:  mov w21, w24
3:  PK x0, w22, w20, w21
    bl _bx_get
    FLU w9, w0
    cbnz w9, 8f
    add w21, w21, #1
    cmp w21, w27
    b.lt 3b
    add w20, w20, #1
    cmp w20, w26
    b.lt 2b
    add w22, w22, #1
    cmp w22, w25
    b.lt 1b
    mov w0, #0
    LEAVE
8:  mov w0, #1
    LEAVE

; hr_hurt(): creaking_hurt: a player hurt its creaking: trails, and resin comes out of the logs
hr_hurt:
    ENTER
    bl hr_prot
    cbz x0, 9f
    mov x22, x0
    ldr w9, [x21, #HR_EMIT]
    cmp w9, #0
    b.gt 9f
    mov w0, #20
    mov w1, #0
    bl hr_emit
    GET x23
    mov w26, w0
    GP w26, creaking_heart_state
    cmp w0, #HEART_AWAKE
    b.ne 3f
    mov w1, #2
    bl _bx_rand
    add w27, w0, #2
1:  bl hr_resin
    cbz x0, 2f
    mov x24, x0
    bl hr_middle
    fmov s3, #1.0
    mov w0, #CS_RESIN
    bl hr_sound
    mov x0, x24
    bl hr_middle
    mov x0, x19
    mov w1, #GE_block_place
    mov x2, #0
    mov x3, #0
    mov w4, w26
    bl _ge_post
2:  subs w27, w27, #1
    b.ne 1b
3:  mov w9, #100
    str w9, [x21, #HR_EMIT]
    mov w9, #1
    str w9, [x21, #HR_HAST]
    mov x0, x22
    add x1, x21, #HR_TARGET
    bl cr_centre
9:  LEAVE

; hr_shuffle(x0 u8 out[6]): the six directions in a drawn order: Util.shuffledCopy
hr_shuffle:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x25, x26, [sp, #16]
    mov x25, x0
    MOV64 x9, 0x050403020100
    str x9, [x25]
    mov w26, #6
1:  mov w1, w26
    bl _bx_rand
    sub w26, w26, #1
    ldrb w9, [x25, w26, uxtw]
    ldrb w10, [x25, w0, uxtw]
    strb w10, [x25, w26, uxtw]
    strb w9, [x25, w0, uxtw]
    cmp w26, #1
    b.ne 1b
    ldp x25, x26, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; hr_resin() -> x0 P of the resin clump it made or grew, 0 without a place: spread_resin: the first free face of a pale oak log
; within two steps through such logs. Each log draws its own order, so does each step
.set RS_ORDER, 0                        ; u8[8]
.set RS_Q, 16                           ; {P, u32 depth}, 1 + 6 + 36 at most
.set RS_SIZE, RS_Q + 16*48
hr_resin:
    ENTER RS_SIZE
    mov w24, #0                         ; next, and how many there are
    mov w25, #1
    stp x23, xzr, [sp, #RS_Q]
1:  cmp w24, w25
    b.hs 8f
    add x9, sp, #RS_Q
    add x10, x9, x24, lsl #4
    ldr x22, [x10]
    ldr w27, [x10, #8]
2:  cmp x9, x10                         ; been there
    b.eq 3f
    ldr x11, [x9], #16
    cmp x11, x22
    b.ne 2b
    add w24, w24, #1
    b 1b
3:  add w24, w24, #1
    GET x22
    BNTAG w0, pale_oak_logs, 6f
    mov x0, sp
    bl hr_shuffle
    mov w20, #0
4:  ldrb w21, [sp, w20, uxtw]
    NB x23, x22, w21
    GET x23
    mov w26, w0
    BNSF w26, SF_AIR, 41f
    CRI w26, CR_CLUMP
    b 42f
41: BNEB w26, water, 42f
    FLU w9, w26
    mov w10, #0x0801                    ; a source
    cmp w9, w10
    b.ne 42f
    CRI w26, CR_CLUMP
    SP w26, waterlogged, #1
42: CRI w9, CR_CLUMP
    tbnz w9, #31, 5f
    SAMEB w26, w9
    b.ne 5f
    eor w21, w21, #1
    mov w0, w26
    mov w1, w21
    bl _bx_dirbool
    cbnz w0, 5f
    mov w0, w26
    mov w1, w21
    mov w2, #1
    bl _bx_dirset
    mov w1, w0
    mov x0, x23
    bl _bx_set3
    mov x0, x23
    LEAVE
5:  add w20, w20, #1
    cmp w20, #6
    b.ne 4b
6:  cmp w27, #2
    b.hs 1b
    mov x0, sp
    bl hr_shuffle
    mov w20, #0
7:  ldrb w21, [sp, w20, uxtw]
    NB x23, x22, w21
    GET x23
    BNTAG w0, pale_oak_logs, 71f
    add x9, sp, #RS_Q
    add x9, x9, x25, lsl #4
    add w25, w25, #1
    add w10, w27, #1
    str x23, [x9]
    str w10, [x9, #8]
71: add w20, w20, #1
    cmp w20, #6
    b.ne 7b
    b 1b
8:  mov x0, #0
    LEAVE

; cr_heart(x0 LVL*, w1 x, w2 y, w3 z) -> x0 BE* of a heart there, 0 without
cr_heart:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _lvl_be
    cbz x0, 1f
    ldr w9, [x0, #BE_TYPE]
    CRI w10, CR_BE
    cmp w9, w10
    csel x0, x0, xzr, eq
1:  ldp x29, x30, [sp], #16
    ret

; _creak_be_free(BE*): its record goes. The creaking stays as it is: its chunk may only be unloaded
FN _creak_be_free
    ldr w9, [x0, #BE_TYPE]
    CRI w10, CR_BE
    cmp w9, w10
    b.ne 1f
    mov x9, x0
    ldr x0, [x9, #HR_PTR]
    str xzr, [x9, #HR_PTR]
    cbz x0, 1f
    b _rt_free
1:  ret

; _creak_be_save(BE*): brings BE_RAW up to date. One that never ticked stays as it was
FN _creak_be_save
    ldr w9, [x0, #BE_TYPE]
    CRI w10, CR_BE
    cmp w9, w10
    b.ne 1f
    ldr x3, [x0, #HR_PTR]
    cbz x3, 1f
    ADR x1, cr_key
    ADR x2, hr_write
    b _bg_rawput
1:  ret
; hr_write(NW*, HR*)
hr_write:
    ldr w9, [x1, #HR_LINK]
    cbz w9, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldp x9, x10, [x1, #HR_UUID]
    ror x9, x9, #32
    ror x10, x10, #32
    stp x9, x10, [sp, #16]
    ADR x1, cr_key
    add x2, sp, #16
    mov w3, #4
    bl _nbtw_ints
    ldp x29, x30, [sp], #32
1:  ret

; _creak_signal(LVL*, w1 x, w2 y, w3 z) -> w0: heart_signal: 0 for one that did not tick yet
FN _creak_signal
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl cr_heart
    cbz x0, 1f
    ldr x0, [x0, #HR_PTR]
    cbz x0, 1f
    ldr w0, [x0, #HR_SIGNAL]
1:  ldp x29, x30, [sp], #16
    ret

; _creak_gone(LVL*, w1 x, w2 y, w3 z, w4 old state): preRemoveSideEffects: its creaking falls apart. A blast makes it twitch
; instead and, when it was a player's, leaves experience (onExplosionHit)
FN _creak_gone
    ENTER 16
    mov w26, w4
    bl cr_heart
    cbz x0, 9f
    HROPEN
    GOT x9, _xpl_blast
    ldr w9, [x9]
    cbnz w9, 1f
    mov w0, #0
    bl hr_remove
    b 8f
1:  GOT x9, _xpl_who
    ldr x9, [x9]
    cmp x9, #1
    cset w0, eq
    ADR x9, _ai_player
    ldr w9, [x9, #PV_FLAGS]
    mov w10, #(TIF_CREATIVE | TIF_SPECTATOR)
    tst w9, w10
    csel w0, w0, wzr, eq
    bl hr_broken
8:  HRCLOSE
9:  LEAVE

; _creak_broken(LVL*, w1 x, w2 y, w3 z, w4 1 = in creative mode): playerWillDestroy
FN _creak_broken
    ENTER 16
    mov w24, w4
    bl cr_heart
    cbz x0, 9f
    HROPEN
    GET x23
    mov w26, w0
    eor w0, w24, #1
    bl hr_broken
    HRCLOSE
9:  LEAVE
; hr_broken(w0 1 = by a player who may get something, w26 the heart's state): creaking_heart_broken_by
hr_broken:
    ENTER
    mov w24, w0
    mov w0, #1
    bl hr_remove
    cbz w24, 9f
    GP w26, natural
    cmp w0, #1
    b.ne 9f
    mov w1, #5
    bl _bx_rand
    add w22, w0, #20
    mov w0, #CR_RDROPS
    bl cr_rule
    cbz w0, 9f
    mov x0, x23
    bl hr_middle
    mov x0, x19
    mov w1, w22
    bl _xp_spawn
9:  LEAVE

; ================================================================ the creaking: made, bound, its ends
; cr_make(x19 EN*) -> x0 AI*, or 0 when there are none left: its AI and its brain
cr_make:
    ENTER
    ldr x0, [x19, #EN_AI]
    cbnz x0, 1f
    mov x0, x19
    ADR x1, cr_spec
    bl _ai_new
    cbz x0, 9f
1:  mov w9, #AI_TARGETS
    ldr x9, [x0, x9]
    ADR x1, cr_brain
    cmp x9, x1
    b.eq 9f
    mov x0, x19
    bl _brain_init
    ldr x0, [x19, #EN_AI]
9:  LEAVE

; cr_say(x19 EN*, w0 offset of a sound in cr): Mob.voice: its pitch is drawn also when it is silent
cr_say:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    mov x0, x19
    bl _ent_voice_pitch
    ldr w9, [x19, #E_PF]
    tst w9, #PF_SILENT
    b.ne 1f
    str s0, [sp, #20]
    mov x0, x19
    bl _se_mob_volume
    fmov s3, s0
    ldr s4, [sp, #20]
    ldr w9, [sp, #16]
    ADR x10, cr
    ldr w1, [x10, w9, uxtw]
    tbnz w1, #31, 1f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_sound
1:  ldp x29, x30, [sp], #32
    ret

; cr_event(x19 EN*, w1 GE_): a game event at its feet
cr_event:
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr x0, [x19, #EN_LEVEL]
    mov x2, x19
    mov x3, #0
    mov w4, #-1
    b _ge_post

; cr_shows(x19 EN*, w1 entity event): broadcastEntityEvent, for whoever draws or sends it
cr_shows:
    ADR x9, _passive_event_fn
    ldr x9, [x9]
    cbz x9, 1f
    mov x0, x19
    br x9
1:  ret

; cr_transient(x19 EN*, x20 AI*, x1 const i32 home[3]): setTransient
cr_transient:
    ldr x9, [x1]
    ldr w10, [x1, #8]
    str x9, [x20, #CU_HOME]
    str w10, [x20, #CU_HOME+8]
    str x9, [x20, #AI_HOME]
    str w10, [x20, #AI_HOME+8]
    mov w9, #1
    str w9, [x20, #CU_BOUND]
    mov w9, #32
    str w9, [x20, #AI_HOMER]
    fmov s0, #8.0
.irp t, PT_DAMAGE, PT_POWDERSNOW, PT_LAVA
    str s0, [x20, #AI_MALUS + 4*\t]
.endr
    str wzr, [x20, #AI_MALUS + 4*PT_FIRE]
    str wzr, [x20, #AI_MALUS + 4*PT_NEARFIRE]
    ret

; cr_born(EN*, x1 const i32 heart[3], d0 follow range bonus): finalize_spawn and the rest of spawn_protector
cr_born:
    ENTER
    mov x19, x0
    mov x22, x1
    fmov d8, d0
    bl cr_make
    cbz x0, 9f
    mov x20, x0
    ldr d0, [x20, #AI_FOLLOW]
    fmul d1, d0, d8
    fadd d0, d0, d1
    str d0, [x20, #AI_FOLLOW]
    mov x0, x19
    bl _nav_visits
    SAY CS_AMBIENT
    mov w1, #GE_entity_place
    bl cr_event
    mov w1, #60                         ; the cloud
    bl cr_shows
    mov x1, x22
    bl cr_transient
    SAY CS_SPAWN
9:  LEAVE

; cr_twitch(EN*): the heart was broken by somebody: creakingDeathEffects, setTearingDown, setHealth(0)
cr_twitch:
    ENTER
    mov x19, x0
    bl cr_make
    cbz x0, 1f
    mov w9, #1
    str w9, [x0, #CU_TEAR]
1:  bl cr_dies
    SAY CS_TWITCH
    LEAVE
cr_dies:                                ; (x19 EN*)
    str wzr, [x19, #EN_HEALTH]
    ldr w9, [x19, #EN_FLAGS]
    and w9, w9, #~EF2_ALIVE
    str w9, [x19, #EN_FLAGS]
    ret

; cr_teardown(EN*): tear_down: it crumbles and is gone
.set CT_BOX, PO_SIZE
.set CT_MID, PO_SIZE+48                 ; f64[3] its middle, then how far the crumbs lie from it
.set CT_SPR, PO_SIZE+72
.set CT_SIZE, PO_SIZE+96
cr_teardown:
    ENTER CT_SIZE
    mov x19, x0
    add x1, sp, #CT_BOX
    bl _ent_box
    FDC d5, 0.3
    fmov d4, #2.0
.irp n, 0, 1, 2
    ldr d0, [sp, #CT_BOX + 8*\n]
    ldr d1, [sp, #CT_BOX + 24 + 8*\n]
    fadd d2, d0, d1
    fdiv d2, d2, d4
    str d2, [sp, #CT_MID + 8*\n]
    fsub d2, d1, d0
    fmul d2, d2, d5
    str d2, [sp, #CT_SPR + 8*\n]
.endr
    ldr x20, [x19, #EN_LEVEL]
    CRI w21, CR_WOOD
    mov w22, #100
    bl cr_crumbs
    CRI w21, CR_AWAKE
    mov w22, #10
    bl cr_crumbs
    SAY CS_DEATH
    mov x0, x19
    bl _ent_remove
    LEAVE
; crumbs(x20 LVL*, w21 state, w22 how many; sp of cr_teardown)
cr_crumbs:
    mov x23, sp
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    tbnz w21, #31, 9f
    CRI w9, CR_PCRUMBLE
    tbnz w9, #31, 9f
    mov x0, x23
    mov w1, w21
    ldp d0, d1, [x23, #CT_MID]
    ldr d2, [x23, #CT_MID+16]
    fcvtms w2, d0
    fcvtms w3, d1
    fcvtms w4, d2
    bl _pt_po_block
1:
.irp n, 0, 1, 2
    add x0, x20, #LVL_RNG
    bl _lr_gauss
    ldr d1, [x23, #CT_SPR + 8*\n]
    ldr d2, [x23, #CT_MID + 8*\n]
    fmul d0, d0, d1
    fadd d1\n, d2, d0
.endr
    CRI w0, CR_PCRUMBLE
    mov x1, x23
    fmov d0, d10
    fmov d1, d11
    fmov d2, d12
    movi d3, #0
    movi d4, #0
    movi d5, #0
    bl _pt_add
    subs w22, w22, #1
    b.ne 1b
9:  ldp x29, x30, [sp], #16
    ret

; cr_protected(x19 EN*, x20 AI*) -> w0 1: its heart is there and it is the one: isProtector. What a save says is trusted until the
; heart knows it. A heart whose chunk is not there cannot be asked: it lives on
cr_protected:
    ENTER
    ldr w9, [x20, #CU_BOUND]
    cbz w9, 7f
    ldr x22, [x19, #EN_LEVEL]
    mov x0, x22
    ldr w1, [x20, #CU_HOME]
    ldr w2, [x20, #CU_HOME+4]
    ldr w3, [x20, #CU_HOME+8]
    bl _lvl_be
    cbnz x0, 1f
    mov x0, x22
    ldr w1, [x20, #CU_HOME]
    ldr w2, [x20, #CU_HOME+8]
    bl _lvl_loaded
    eor w0, w0, #1
    LEAVE
1:  ldr w9, [x0, #BE_TYPE]
    CRI w10, CR_BE
    cmp w9, w10
    b.ne 8f
    ldr x22, [x19, #EN_ID]
    mov x20, x0
    bl hr_of
    ldp w9, w10, [x21, #HR_LINK]
    cbz w9, 8f
    cbz w10, 7f
    cmp w10, w22
    b.eq 7f
    ldp x9, x10, [x21, #HR_UUID]        ; another id, but it: it was loaded again before the heart looked
    ldp x11, x12, [x19, #EN_UUID]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.eq 7f
8:  mov w0, #0
    LEAVE
7:  mov w0, #1
    LEAVE

; ================================================================ who looks at it
; cr_can(x19 EN*) -> w0 1: the player is one it may hunt: canAttack and not of its team
cr_can:
    ENTER
    ADR x10, _ai_player
    ldr w11, [x10, #PV_FLAGS]
    mov w12, #(TIF_PRESENT | TIF_ALIVE | TIF_CREATIVE | TIF_SPECTATOR | TIF_HIDDEN)
    and w11, w11, w12
    cmp w11, #(TIF_PRESENT | TIF_ALIVE)
    b.ne 8f
    ldr x11, [x10, #PV_LEVEL]
    ldr x9, [x19, #EN_LEVEL]
    cmp x11, #0
    ccmp x11, x9, #4, ne
    b.ne 8f
    mov x0, x19                         ; Entity.isAlliedTo
    bl _sb_who
    cbz x0, 7f
    bl _sb_team_of
    cbz x0, 7f
    mov x27, x0
    ADR x0, _sb_me
    bl _sb_team_of
    cmp x0, x27
    b.eq 8f
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; cr_near(x19 EN*, x20 AI*) -> w0 1, d0 distance squared: a player who is no spectator within its follow range. Clobbers x9-x11
cr_near:
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    mov w11, #(TIF_PRESENT | TIF_SPECTATOR)
    and w10, w10, w11
    cmp w10, #TIF_PRESENT
    b.ne 8f
    ldr x10, [x9, #PV_LEVEL]
    ldr x11, [x19, #EN_LEVEL]
    cmp x10, #0
    ccmp x10, x11, #4, ne
    b.ne 8f
    add x1, x9, #PV_POS
    str x30, [sp, #-16]!
    bl _br_dist2
    ldr x30, [sp], #16
    ldr d1, [x20, #AI_FOLLOW]
    fmul d1, d1, d1
    fcmp d0, d1
    cset w0, mi
    ret
8:  mov w0, #0
    ret

; cr_canmove(x19 EN*, x20 AI*, x21 BR*) -> w0 0 while somebody looks at it: check_can_move: wakes it and calms it, too
cr_canmove:
    ENTER
    ldr w23, [x20, #CU_ACTIVE]
    ldr w9, [x20, #CU_NEAR]
    cbz w9, 2f
    bl cr_near
    cbz w0, 2f
    fmov d8, d0
    bl cr_can
    cbz w0, 2f
    cbz w23, 1f
    ADR x9, _hostile_gaze               ; what the player wears hides the look from one that is awake
    ldr w9, [x9]
    cbnz w9, 7f
1:  bl cr_looked
    cbz w0, 7f
    cbnz w23, 8f
    mov w9, #144
    scvtf d0, w9
    fcmp d8, d0
    b.pl 7f
    ; activate
    mov w9, #1
    bl cr_prey
    mov w1, #GE_entity_action
    bl cr_event
    SAY CS_ACTIVATE
    mov w9, #1
    str w9, [x20, #CU_ACTIVE]
8:  mov w0, #0
    LEAVE
2:  cbz w23, 7f                         ; nobody is there for it: deactivate
    mov w9, #0
    bl cr_prey
    mov w1, #GE_entity_action
    bl cr_event
    SAY CS_DEACT
    str wzr, [x20, #CU_ACTIVE]
7:  mov w0, #1
    LEAVE

; cr_prey(w9 1 = the player, 0 = nobody): the target its brain remembers
cr_prey:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cbz w9, 1f
    MSET M_ATTACK
    add x0, x21, #BR_ATTACK
    mov x1, #1
    bl _ai_remember
    mov x1, #1
    b 2f
1:  MCLR M_ATTACK
    mov x1, #0
2:  mov x0, x19
    ldp x29, x30, [sp], #16
    b _ai_set_target

; cr_looked(x19 EN*, x20 AI*) -> w0 1: looked_at_by: its eyes, its feet or its middle lie within 60 degrees of where the player
; looks, and nothing that hides them is between
.set LK_LOOK, 0
.set LK_YS, 24
.set LK_FROM, 48
.set LK_TO, 72
.set LK_FRSIZE, 96
cr_looked:
    ENTER LK_FRSIZE
    ADR x22, _ai_player
    mov x0, sp
    ldr s0, [x22, #PV_PITCH]
    ldr s1, [x22, #PV_YAW]
    bl _jm_look
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    bl cr_norm
    stp d0, d1, [sp]
    str d2, [sp, #16]
    ldr d0, [x19, #EN_POS+8]
    ldr s1, [x20, #AI_EYE]
    fcvt d1, s1
    fadd d1, d0, d1
    fmov d3, #0.5
    fadd d2, d0, d3
    str d1, [sp, #LK_YS]
    str d2, [sp, #LK_YS+8]
    fadd d2, d1, d0
    fmov d3, #2.0
    fdiv d2, d2, d3
    str d2, [sp, #LK_YS+16]
    ldr d0, [x22, #PV_POS]
    ldr d1, [x22, #PV_EYEY]
    ldr d2, [x22, #PV_POS+16]
    stp d0, d1, [sp, #LK_FROM]
    str d2, [sp, #LK_FROM+16]
    ldr d0, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    str d0, [sp, #LK_TO]
    str d2, [sp, #LK_TO+16]
    mov w23, #0
1:  add x9, sp, #LK_YS
    ldr d1, [x9, w23, uxtw #3]
    str d1, [sp, #LK_TO+8]
    ldp d0, d1, [sp, #LK_TO]
    ldr d2, [sp, #LK_TO+16]
    ldp d3, d4, [sp, #LK_FROM]
    ldr d5, [sp, #LK_FROM+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d8, d0, d0
    fmul d9, d1, d1
    fadd d8, d8, d9
    fmul d9, d2, d2
    fadd d8, d8, d9
    fsqrt d8, d8
    bl cr_norm
    ldp d3, d4, [sp]
    ldr d5, [sp, #16]
    fmul d0, d3, d0
    fmul d1, d4, d1
    fmul d2, d5, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fmov d1, #0.5
    fcmp d0, d1
    b.le 2f
    mov w9, #128
    scvtf d0, w9
    fcmp d8, d0
    b.gt 2f
    ldr x0, [x19, #EN_LEVEL]
    add x1, sp, #LK_FROM
    add x2, sp, #LK_TO
    bl cr_sees
    cbnz w0, 3f
2:  add w23, w23, #1
    cmp w23, #3
    b.ne 1b
    mov w0, #0
3:  LEAVE
; cr_norm(d0-d2) -> d0-d2: Vec3.normalize. Leaf, clobbers d3, d4, x9
cr_norm:
    fmul d3, d0, d0
    fmul d4, d1, d1
    fadd d3, d3, d4
    fmul d4, d2, d2
    fadd d3, d3, d4
    fsqrt d3, d3
    FSC s4, 1.0e-5
    fcvt d4, s4
    fcmp d3, d4
    b.mi 1f
    fdiv d0, d0, d3
    fdiv d1, d1, d3
    fdiv d2, d2, d3
    ret
1:  movi d0, #0
    movi d1, #0
    movi d2, #0
    ret

; cr_sees(LVL*, x1 const f64 from[3], x2 const f64 to[3]) -> w0 1: visual_clear_between: no block hides it (ClipContext.Block.VISUAL:
; glass, bars and powder snow do not). The same walk as trial.s tr_hit, which is that file's own
.set VR_TO, 24
.set VR_NUDGED, 48
.set VR_OUT, 72
.set VR_SIZE, 96
cr_sees:
    ENTER VR_SIZE+16
    ADR x28, _bx
    ldr x9, [x28, #BX_LVL]
    str x9, [sp, #VR_SIZE]
    str x0, [x28, #BX_LVL]
    ldp d0, d1, [x1]
    ldr d2, [x1, #16]
    ldp d3, d4, [x2]
    ldr d5, [x2, #16]
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fmul d6, d3, d3
    fmadd d6, d4, d4, d6
    fmadd d6, d5, d5, d6
    FDC d7, 1.0e-7
    fcmp d6, d7
    b.mi 8f
    FDC d7, 0.001                       ; from where it counts as inside of a shape
    fmadd d0, d3, d7, d0
    fmadd d1, d4, d7, d1
    fmadd d2, d5, d7, d2
    stp d0, d1, [sp, #VR_NUDGED]
    str d2, [sp, #VR_NUDGED+16]
    mov x0, sp
    add x1, sp, #VR_TO
    ADR x2, cr_cell
    mov x3, sp
    bl _ray_traverse
    eor w0, w0, #1
    b 9f
8:  mov w0, #1
9:  ldr x9, [sp, #VR_SIZE]
    str x9, [x28, #BX_LVL]
    LEAVE
; cr_cell(ctx, w1 x, w2 y, w3 z) -> w0 1 when the block there is in the way
cr_cell:
    ENTER 32
    mov x20, x0
    ADR x28, _bx                        ; whatever _ray_traverse has in our registers
    mov w21, w1
    mov w22, w2
    mov w23, w3
    ldr x0, [x28, #BX_LVL]
    bl _lvl_get
    cbz w0, 8f
    mov w26, w0
.irp c, Transparent, StainedGlass, TintedGlass, WaterloggedTransparent, WeatheringCopperGrate, IronBars, WeatheringCopperBars, StainedGlassPane, PowderSnow
    BISA w26, \c, 8f
.endr
    BISA w26, SoulSand, 7f
    BISA w26, Mud, 7f
    BISA w26, Fence, 1f
    BISA w26, SnowLayer, 1f
    ADR x9, _block_boxes
    b 2f
1:  ADR x9, _block_outline
2:  ADR x24, cr_boxes
    mov x0, x24
    mov w1, w26
    mov w2, w21
    mov w3, w22
    mov w4, w23
    blr x9
    cbz w0, 8f
    mov w25, w0
3:  ldp d0, d1, [x20, #VR_NUDGED]
    ldr d2, [x20, #VR_NUDGED+16]
    ldp d3, d4, [x24]
    ldp d5, d6, [x24, #16]
    ldp d7, d16, [x24, #32]
    fcmp d0, d3
    fccmp d1, d4, #8, ge
    fccmp d2, d5, #8, ge
    b.lt 4f
    fcmp d0, d6
    fccmp d1, d7, #0, lt
    fccmp d2, d16, #0, lt
    b.lt 7f
4:  mov x0, x24
    mov x1, x20
    add x2, x20, #VR_TO
    mov x3, sp
    bl _aabb_clip
    tbz w0, #31, 7f
    add x24, x24, #48
    subs w25, w25, #1
    b.ne 3b
8:  mov x0, #0
    LEAVE
7:  mov x0, #1
    LEAVE

; ================================================================ its brain: monster_brain.rs, the creaking's part
ct_yes:
    mov w0, #1
    ret
ct_no:
    mov w0, #0
    ret
cr_walkval:                             ; Creaking.getWalkTargetValue
    movi d0, #0
    ret

; ai(EN*, AI*): SP_CUSTOM. The home of 32 blocks binds its paths (HomeNodeEvaluator), not where it strolls to
cr_ai:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w9, #-1
    str w9, [x20, #AI_HOMER]
    bl _brain_tick
    bl cr_homer
    LEAVE
cr_homer:                               ; (x20): Leaf, x9, x10
    ldr w9, [x20, #CU_BOUND]
    cmp w9, #0
    mov w9, #32
    csinv w9, w9, wzr, ne
    str w9, [x20, #AI_HOMER]
    ret
; MoveToTargetSink, whose paths know the home
.macro MOVES fn, field
\fn:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl cr_homer
    ADR x9, _bv_move
    ldr x9, [x9, #\field]
    blr x9
    mov w9, #-1
    str w9, [x20, #AI_HOMER]
    ldp x29, x30, [sp], #16
    ret
.endm
    MOVES cs_move, BV_START
    MOVES ct_move, BV_TICK
    MOVES ce_move, BV_STOP

; Swim, not while it is frozen
cs_swim:
    ldr w9, [x20, #CU_FROZEN]
    cbnz w9, ct_no
    ADR x9, _bv_swim
    ldr x9, [x9, #BV_START]
    br x9
ct_swim:
    ADR x9, _bv_swim
    ldr x9, [x9, #BV_TICK]
    br x9

; StartAttacking, once it is awake
cs_start:
    HAVE M_ATTACK, ct_no
    ldr w9, [x20, #CU_ACTIVE]
    cbz w9, ct_no
    ldr w9, [x20, #CU_ATTK]
    cbz w9, ct_no
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl cr_can
    cbz w0, 1f
    mov w9, #1
    bl cr_prey
    MCLR M_CANT
    mov w0, #1
1:  ldp x29, x30, [sp], #16
    ret

; SetWalkTargetFromAttackTargetIfTargetOutOfReach
cs_chase:
    LACKS M_ATTACK, ct_no
    ENTER
    add x0, x21, #BR_ATTACK
    bl _ai_who
    cbz x0, 9f
    mov x26, x0
    bl _br_visible
    cbz w0, 1f
    mov x0, x19
    mov x1, x26
    bl _ai_in_reach
    cbz w0, 1f
    MCLR M_WALK
    b 8f
1:  mov x0, x26
    mov w1, #TRF_EYE
    bl _br_look_who
    mov x0, x26
    mov w1, #0
    fmov s0, #1.0
    mov w2, #0
    bl _br_walk_who
8:  mov w0, #1
9:  LEAVE

; SetEntityLookTargetSometimes: somebody within 8 blocks, every 30 to 60 ticks
cs_look:
    HAVE M_LOOK, ct_no
    LACKS M_VIS, ct_no
    ENTER
    ADR x0, cl_near
    bl _br_closest
    cbz x0, 8f
    mov x26, x0
    ldr w9, [x22, #BE_AUX]
    cbnz w9, 1f
    ldr x0, [x19, #EN_LEVEL]
    add x0, x0, #LVL_RNG
    mov w1, #31
    bl _lr_bound
    add w0, w0, #29
    str w0, [x22, #BE_AUX]
    b 8f
1:  sub w9, w9, #1
    str w9, [x22, #BE_AUX]
    cbnz w9, 8f
    mov x0, x26
    mov w1, #TRF_EYE
    bl _br_look_who
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
cl_near:                                ; (who) -> w0 1 within 8 blocks
    add x1, x0, #EN_POS
    cmp x0, #1
    b.ne 1f
    ADR x1, _ai_player
    add x1, x1, #PV_POS
1:  str x30, [sp, #-16]!
    bl _br_dist2
    ldr x30, [sp], #16
    mov w9, #64
    scvtf d1, w9
    fcmp d0, d1
    cset w0, ls
    ret

; MeleeAttack with Creaking.doHurtTarget: every 40 ticks
cs_melee:
    HAVE M_ATTCD, ct_no
    LACKS M_ATTACK, ct_no
    LACKS M_VIS, ct_no
    ldr w9, [x20, #CU_FROZEN]
    cbnz w9, ct_no
    ENTER
    add x0, x21, #BR_ATTACK
    bl _ai_who
    cbz x0, 8f
    mov x26, x0
    mov x1, x0
    mov x0, x19
    bl _ai_in_reach
    cbz w0, 8f
    mov x0, x26
    bl _br_visible
    cbz w0, 8f
    mov x0, x26
    mov w1, #TRF_EYE
    bl _br_look_who
    mov w9, #1
    str w9, [x19, #EN_SWING]
    mov w9, #15
    str w9, [x20, #CU_ATT]
    mov w1, #4
    bl cr_shows
    CRI x9, CR_ETS
    ldr w10, [x19, #EN_TYPE]
    add x9, x9, x10, lsl #6
    ldr s0, [x9, #ET_ATTACK]
    CRI w1, CR_DMOB
    mov x0, x26
    mov x2, x19
    cmp x0, #1
    b.eq 1f
    bl _ent_hurt
    b 2f
1:  ADR x9, _hostile_vt
    ldr x0, [x9]
    cbz x0, 3f
    bl _vit_hurt
2:  cbz w0, 3f
    SAY CS_ATTACK
3:  TTL M_ATTCD, 40
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; StopAttackingIfTargetInvalid: not one it may hunt, not to be reached for ten seconds, or not seen at the last look
cs_stop:
    LACKS M_ATTACK, ct_no
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl cr_can
    cbz w0, 2f
    ldr w9, [x20, #CU_ATTK]
    cbz w9, 2f
    LACKS M_CANT, 3f
    ldr x9, [x21, #BR_CANT]
    sub x9, x24, x9
    cmp x9, #200
    b.le 3f
2:  mov w9, #0
    bl cr_prey
3:  mov w0, #1
    ldp x29, x30, [sp], #16
    ret

; PlayerSensor: who is there, and whom it sees and may hunt. Of the one it hunts already only the distance and the sight count
cr_sense:
    ENTER
    mov w22, #0
    bl cr_near
    str w0, [x20, #CU_NEAR]
    cbz w0, 9f
    fmov d8, d0
    bl cr_can
    cbz w0, 9f
    ldr d0, [x20, #AI_FOLLOW]
    LACKS M_ATTACK, 1f
    fmov d1, #2.0
    fmaxnm d0, d0, d1
    fmul d0, d0, d0
    fcmp d8, d0
    b.gt 9f
    mov x0, x19
    mov x1, #1
    bl _ai_sees
    b 2f
1:  mov x0, x19
    mov x1, #1
    bl _ai_can_target
2:  mov w22, w0
9:  str w22, [x20, #CU_ATTK]
    LEAVE

; CreakingAi.updateActivity
cr_activity:
    mov w10, #ACT_IDLE
    ldr w9, [x20, #CU_FROZEN]
    cbnz w9, 1f
    LACKS M_ATTACK, 1f
    mov w10, #ACT_FIGHT
1:  str w10, [x21, #BR_ACT]
    ret
; post(): the target the other modules see
cr_post:
    mov x1, #0
    LACKS M_ATTACK, 1f
    mov x1, #1
1:  mov x0, x19
    b _ai_set_target

; ================================================================ its tick
; cr_update(EN*): from Mob.baseTick: the idle sound, then creaking.rs update: its heart, the clocks, who looks
cr_update:
    ENTER
    mov x19, x0
    BREGS 9f
    add x0, x19, #EN_RNG
    mov w1, #1000
    bl _lr_bound
    ldr w9, [x20, #CU_AMB]
    add w10, w9, #1
    str w10, [x20, #CU_AMB]
    cmp w0, w9
    b.ge 1f
    mov w9, #-80
    str w9, [x20, #CU_AMB]
    ldr w9, [x20, #CU_ACTIVE]
    cbnz w9, 1f
    SAY CS_AMBIENT
1:  bl cr_protected
    cbnz w0, 2f
    bl cr_dies
2:  bl cr_animate
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 8f
    bl cr_canmove
    ldr w9, [x20, #CU_FROZEN]
    eor w9, w9, #1
    cmp w0, w9
    b.eq 8f
    mov w22, w0
    mov w1, #GE_entity_action
    bl cr_event
    ldr w9, [x20, #AI_FLAGS]
    mov w10, #AIF_FROZEN
    orr w10, w10, #AIF_NOBODY
    cbz w22, 4f
    bic w9, w9, w10                     ; it may move again
    str w9, [x20, #AI_FLAGS]
    ldr s0, [x20, #CU_KB]
    str s0, [x19, #E_KBRES]
    SAY CS_UNFREEZE
    b 5f
4:  orr w9, w9, w10                     ; stopInPlace. Nothing pushes it while it is watched
    str w9, [x20, #AI_FLAGS]
    mov x0, x19
    bl _nav_stop
    str xzr, [x19, #EN_MOVE]
    str wzr, [x19, #EN_MOVE+8]
    str wzr, [x19, #EN_SPEED]
    stp xzr, xzr, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+16]
    ldr s0, [x19, #E_KBRES]
    str s0, [x20, #CU_KB]
    fmov s0, #1.0
    str s0, [x19, #E_KBRES]
    SAY CS_FREEZE
5:  eor w22, w22, #1
    str w22, [x20, #CU_FROZEN]
8:  bl cr_draws
9:  LEAVE

; cr_draws(): what entmodel.s shows of it: glowing eyes, no steps. Leaf
cr_draws:
    ldr w9, [x20, #CU_TEAR]
    ldr w10, [x20, #CU_EYES]
    ldr w11, [x20, #CU_ACTIVE]
    cmp w9, #0
    csel w10, w10, w11, ne
    ldr w11, [x20, #CU_FROZEN]
    ldr w9, [x19, #DR_FLAGS]
    bfi w9, w10, #DRF_ANGRY, #1
    bfi w9, w11, #DRF_STILL, #1
    str w9, [x19, #DR_FLAGS]
    ret

; cr_animate(x19 EN*, x20 AI*): animate: the clocks, and the eyes of a dying one flicker
cr_animate:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x13, x20, #CU_INV
    ldp w9, w10, [x13]
    cmp w9, #0
    cset w11, gt
    sub w9, w9, w11
    cmp w10, #0
    cset w11, gt
    sub w10, w10, w11
    stp w9, w10, [x13]
    ldr w11, [x19, #EN_AGE]             ; animateWhen: from the tick it begins
    cmp w11, #1
    csinc w11, w11, wzr, ge
.macro WHEN w, at
    ldr w12, [x19, #\at]
    cmp w12, #0
    csel w12, w12, w11, ne
    cmp \w, #0
    csel w12, w12, wzr, ne
    str w12, [x19, #\at]
.endm
    WHEN w10, DR_ATTACK
    WHEN w9, DR_INVUL
    ldr w9, [x20, #CU_TEAR]
    WHEN w9, DR_DEATH
    ldr w9, [x20, #CU_DEATH]            ; checkEyeBlink
    ldr w10, [x20, #CU_NEXTF]
    cmp w9, w10
    b.le 2f
    ldr w12, [x20, #CU_EYES]
    eor w10, w12, #1
    str w10, [x20, #CU_EYES]
    asr w10, w9, #2
    asr w11, w9, #1
    cmp w12, #0
    mov w12, #2
    csel w10, w10, w12, eq
    mov w12, #8
    csel w11, w11, w12, eq
    add w9, w9, w10
    str w9, [x20, #CU_NEXTF]
    sub w1, w11, w10
    add w1, w1, #1
    cmp w1, #1
    csinc w1, w1, wzr, ge
    add x0, x19, #EN_RNG
    bl _lr_bound
    ldr w9, [x20, #CU_NEXTF]
    add w9, w9, w0
    str w9, [x20, #CU_NEXTF]
2:  ldp x29, x30, [sp], #16
    ret

; _creaking_tick(EN*): the whole tick
FN _creaking_tick
    ENTER
    mov x19, x0
    bl cr_make
    cbz x0, 8f
    BREGS 8f
    ALIVE x19
    b.ne 4f
    ldp s8, s9, [x19, #EN_LIMB]
    ADR x9, _ent_ambient_fn
    ADR x10, cr_update
    str x10, [x9]
    mov x0, x19
    mov x1, #0
    bl _ent_living_tick
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 9f
    tbz w9, #0, 9f
    ldr w9, [x20, #CU_FROZEN]           ; a watched one cannot be pushed
    cbz w9, 1f
    ldr w9, [x19, #E_PF]
    orr w9, w9, #PF_ONCLIMB
    str w9, [x19, #E_PF]
1:  ldr d0, [x19, #EN_POS]              ; Creaking.updateWalkAnimation: longer legs than the others
    ldr d1, [x19, #EN_PREV]
    fsub d0, d0, d1
    ldr d2, [x19, #EN_POS+16]
    ldr d1, [x19, #EN_PREV+16]
    fsub d2, d2, d1
    fmul d0, d0, d0
    fmul d2, d2, d2
    fadd d0, d0, d2
    fsqrt d0, d0
    fcvt s0, d0
    fmov s1, #25.0
    fmul s0, s0, s1
    fmov s1, #3.0
    fminnm s0, s0, s1
    fsub s0, s0, s9
    FSC s1, 0.4
    fmul s0, s0, s1
    str s9, [x19, #EN_LIMBPSPD]
    fadd s9, s9, s0
    fadd s8, s8, s9
    stp s8, s9, [x19, #EN_LIMB]
    b 9f
4:  ldr w9, [x20, #CU_TEAR]
    cbz w9, 8f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 9f
    ldr w9, [x20, #CU_DEATH]            ; tickDeath: it stands and twitches, then falls apart
    add w9, w9, #1
    str w9, [x20, #CU_DEATH]
    cmp w9, #TWITCH
    b.lt 5f
    mov x0, x19
    bl cr_teardown
    b 9f
5:  mov w9, #-1                         ; it never gets to the ticks of the others' death: no fall to the side, no cloud
    str w9, [x19, #EN_DEATHTIME]
    mov x0, x19
    mov x1, #0
    bl _ent_living_tick
    bl cr_animate
    bl cr_draws
    b 9f
8:  mov x0, x19
    mov x1, #0
    bl _ent_living_tick
9:  LEAVE

; ================================================================ hurt
; _creaking_hurt(EN*, w1 damage type, s0 amount, x2 attacker) -> w0: accepts_damage and what follows it: one with a heart only sways,
; and its heart bleeds when a player did it
FN _creaking_hurt
    ENTER 16
    mov x19, x0
    mov w23, w1
    fmov s8, s0
    mov x26, x2
    ALIVE x19
    b.ne 8f
    bl cr_make
    cbz x0, 6f
    BREGS 6f
    ADR x9, _ent_g
    ldr x9, [x9, #G_DMG]
    ldr w9, [x9, w23, uxtw #2]
    ldr w10, [x20, #CU_BOUND]
    cbz w10, 5f
    tst w9, #DB_NOINVUL
    b.ne 5f
    tst w9, #DB_FIRE
    b.ne 8f
    ldr w9, [x20, #CU_INV]
    cmp w9, #0
    b.gt 8f
    mov x0, x19
    mov w1, w23
    mov x2, x26
    bl _ai_on_hurt
    ldr w9, [x20, #AI_PLAYERHIT]        ; lastHurtByPlayerMemoryTime
    mov w22, #0
    cbz w9, 1f
    ldr w10, [x19, #EN_AGE]
    add w10, w10, #1
    sub w10, w10, w9
    cmp w10, #100
    cset w22, lt
1:  cbnz w22, 3f
    CRI w9, CR_DMAGIC                   ; what touched it must be alive or a projectile. Indirect magic is a thrown potion, but
    cmp w23, w9                         ; for an evoker's fangs
    b.ne 11f
    cmp x26, #1
    b.ls 3f
    ldr w9, [x26, #EN_TYPE]
    CRI w10, CR_EVOKER
    cmp w9, w10
    b.eq 8f
    b 3f
11: CRI w9, CR_DFIREWORK
    cmp w23, w9
    b.eq 3f
    cbz x26, 2f
    cmp x26, #1
    b.eq 3f
    ldr s0, [x26, #EN_MAXHP]
    fcmp s0, #0.0
    b.gt 3f
2:  CRI w0, CR_TPROJ
    tbnz w0, #31, 8f
    mov w1, w23
    bl _tag_has
    cbz w0, 8f
3:  mov w9, #8
    str w9, [x20, #CU_INV]
    mov w1, #66
    bl cr_shows
    mov w1, #GE_entity_action
    bl cr_event
    bl cr_protected
    cbz w0, 8f
    cbz w22, 4f
    bl cr_bleeds
4:  mov w9, #-80
    str w9, [x20, #CU_AMB]
    SAY CS_SWAY
    b 8f
5:  ldr w27, [x19, #EN_HURTTIME]
    mov w9, #-1                         ; still that afterwards: no fresh hit
    str w9, [x19, #EN_HURTTIME]
    mov x0, x19
    mov w1, w23
    fmov s0, s8
    mov x2, x26
    bl _ent_living_hurt
    mov w28, w0
    ldr w9, [x19, #EN_HURTTIME]
    tbz w9, #31, 51f
    str w27, [x19, #EN_HURTTIME]
    b 52f
51: ldr w9, [x19, #EN_FLAGS]            ; the last one has its sound of death
    tbz w9, #0, 52f
    mov w9, #-80
    str w9, [x20, #CU_AMB]
    ldr w9, [x20, #CU_BOUND]
    cmp w9, #0
    mov w0, #CS_HURT
    mov w9, #CS_SWAY
    csel w0, w0, w9, eq
    bl cr_say
52: mov w0, w28
    LEAVE
6:  mov x0, x19
    mov w1, w23
    fmov s0, s8
    mov x2, x26
    bl _ent_living_hurt
    LEAVE
8:  mov w0, #0
    LEAVE

; cr_bleeds(x19 EN*, x20 AI*): the heart it belongs to hears that a player hurt it
cr_bleeds:
    ENTER 16
    ldr x0, [x19, #EN_LEVEL]
    ldr w1, [x20, #CU_HOME]
    ldr w2, [x20, #CU_HOME+4]
    ldr w3, [x20, #CU_HOME+8]
    bl cr_heart
    cbz x0, 9f
    HROPEN
    bl hr_hurt
    HRCLOSE
9:  LEAVE

; _creak_portal(EN*) -> w0 1: can_use_portal is false: its heart stays behind
FN _creak_portal
    ldr w9, [x0, #EN_TYPE]
    CRI w10, CR_TYPE
    cmp w9, w10
    b.ne 1f
    ldr x9, [x0, #EN_AI]
    cbz x9, 1f
    ldr w0, [x9, #CU_BOUND]
    ret
1:  mov w0, #0
    ret

; _creak_data(EN*) -> w0 bits 0 CAN_MOVE, 1 IS_ACTIVE, 2 IS_TEARING_DOWN, for serveent.s. Leaf
FN _creak_data
    mov w9, #1
    ldr x10, [x0, #EN_AI]
    cbz x10, 1f
    ldr w9, [x10, #CU_FROZEN]
    ldr w11, [x10, #CU_ACTIVE]
    ldr w12, [x10, #CU_TEAR]
    eor w9, w9, #1
    orr w9, w9, w11, lsl #1
    orr w9, w9, w12, lsl #2
1:  mov w0, w9
    ret

; ================================================================ saving: home_pos (entity_nbt.rs)
FN _creaking_write
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr x9, [x0, #EN_AI]
    cbz x9, 1f
    ldr w10, [x9, #CU_BOUND]
    cbz w10, 1f
    ldr x10, [x9, #CU_HOME]
    ldr w11, [x9, #CU_HOME+8]
    str x10, [sp, #16]
    str w11, [sp, #24]
    mov x0, x1
    CSTR x1, "home_pos"
    add x2, sp, #16
    mov w3, #3
    bl _nbtw_ints
1:  ldp x29, x30, [sp], #32
    ret
FN _creaking_read
    ENTER NV_SIZE+16
    mov x19, x0
    mov x22, x1
    bl cr_make
    cbz x0, 9f
    mov x20, x0
    mov x0, sp
    mov x1, x22
    CSTR x2, "home_pos"
    bl _nbtr_get
    cmp w0, #TAG_INTS
    b.ne 9f
    ldr w9, [sp, #NV_COUNT]
    cmp w9, #3
    b.ne 9f
    ldr x9, [sp, #NV_PTR]
    ldr w10, [x9]
    ldr w11, [x9, #4]
    ldr w12, [x9, #8]
    rev w10, w10
    rev w11, w11
    rev w12, w12
    stp w10, w11, [sp, #NV_SIZE]
    str w12, [sp, #NV_SIZE+8]
    add x1, sp, #NV_SIZE
    bl cr_transient
9:  LEAVE

; ================================================================ init
.macro LOOK fn, off, name
    CSTR x0, "minecraft:\name"
    bl \fn
    str w0, [x19, #\off]
.endm
.macro LOOKREG reg, off, name
    CSTR x0, "minecraft:\reg"
    CSTR x1, "minecraft:\name"
    bl _reg_find
    str w0, [x19, #\off]
.endm
.macro LOOKPT off, name
    LOOKREG "particle_type", \off, \name
    bl _pt_type
    str w0, [x19, #\off]
.endm
.macro LOOKRULE off, name
    CSTR x0, "\name"
    bl _rule_find
    str w0, [x19, #\off]
.endm
FN _creak_init
    ENTER
    ADR x19, cr
    ldr w9, [x19, #CR_READY]
    cbnz w9, 9f
    LOOK _ent_find, CR_TYPE, "creaking"
    tbnz w0, #31, 9f
    LOOKREG "damage_type", CR_DMOB, "mob_attack"
    LOOKREG "damage_type", CR_DMAGIC, "indirect_magic"
    LOOKREG "damage_type", CR_DFIREWORK, "fireworks"
    LOOK _ent_find, CR_EVOKER, "evoker"
    mov w0, #5
    CSTR x1, "minecraft:is_projectile"
    bl _tag_find
    str w0, [x19, #CR_TPROJ]
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    mov x20, x0
    CSTR x0, "minecraft:pale_oak_wood"
    bl _blk_find
    mov w9, #-1
    tbnz w0, #31, 1f
    ubfiz x9, x0, #6, #32
    add x9, x20, x9
    ldr w9, [x9, #BK_DEFAULT]
1:  str w9, [x19, #CR_WOOD]
    CSTR x0, "minecraft:resin_clump"
    bl _blk_find
    mov w9, #-1
    tbnz w0, #31, 11f
    ubfiz x9, x0, #6, #32
    add x9, x20, x9
    ldr w9, [x9, #BK_DEFAULT]
11: str w9, [x19, #CR_CLUMP]
    CSTR x0, "minecraft:creaking_heart"
    bl _blk_find
    mov w9, #-1
    tbnz w0, #31, 2f
    ubfiz x9, x0, #6, #32
    add x9, x20, x9
    ldr w0, [x9, #BK_DEFAULT]
    mov w1, #K_creaking_heart_state
    mov w2, #HEART_AWAKE
    ADR x28, _bx
    bl _bx_pset
    mov w9, w0
2:  str w9, [x19, #CR_AWAKE]
    LOOKPT CR_PTRAIL, "trail"
    LOOKPT CR_PCRUMBLE, "block_crumble"
    LOOKRULE CR_RMOBS, "spawn_mobs"
    LOOKRULE CR_RMONST, "spawn_monsters"
    LOOKRULE CR_RDROPS, "block_drops"
    LOOK _snd_find, CS_AMBIENT, "entity.creaking.ambient"
    LOOK _snd_find, CS_ACTIVATE, "entity.creaking.activate"
    LOOK _snd_find, CS_DEACT, "entity.creaking.deactivate"
    LOOK _snd_find, CS_ATTACK, "entity.creaking.attack"
    LOOK _snd_find, CS_SWAY, "entity.creaking.sway"
    LOOK _snd_find, CS_FREEZE, "entity.creaking.freeze"
    LOOK _snd_find, CS_UNFREEZE, "entity.creaking.unfreeze"
    LOOK _snd_find, CS_SPAWN, "entity.creaking.spawn"
    LOOK _snd_find, CS_DEATH, "entity.creaking.death"
    LOOK _snd_find, CS_TWITCH, "entity.creaking.twitch"
    LOOK _snd_find, CS_HURT, "entity.hostile.hurt"
    LOOK _snd_find, CS_HHURT, "block.creaking_heart.hurt"
    LOOK _snd_find, CS_HSPAWN, "block.creaking_heart.spawn"
    LOOK _snd_find, CS_RESIN, "block.resin.place"
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    str x0, [x19, #CR_ETS]
    ldr w0, [x19, #CR_TYPE]
    ADR x1, _creaking_tick
    ADR x2, _creaking_hurt
    mov x3, #0
    bl _ent_register
    ADR x9, _ent_g                      ; its sound of pain depends on its heart: _creaking_hurt makes it
    ldr x9, [x9, #G_TSND]
    cbz x9, 3f
    ldr w10, [x19, #CR_TYPE]
    add x9, x9, x10, lsl #3
    mov w10, #-1
    str w10, [x9]
3:  CSTR x0, "creaking"
    ADR x1, _creaking_read
    ADR x2, _creaking_write
    mov w3, #0                          ; not ESF_HOSTILE: EN_DATA0+8 and EN_EXTRA are not hostile.s's here
    bl _entsave_register_named
    LOOKREG "block_entity_type", CR_BE, "creaking_heart"
    mov w9, #1
    str w9, [x19, #CR_READY]
9:  LEAVE
.endif
