; The raiders that hostile.s does not have: ravager, evoker with vexes and fangs, illusioner; and the giant. Main thread only. docs/PARITY-raid.md is the manual.
; Ported from reference/horizon crates/horizon-client/src: mobs/{ravager,illager,illusioner,vex}.rs, game/mobs/fangs.rs,
; game/modding/native_teams.rs (whom fangs spare), mobs/combat.rs (do_hurt_target), game/items/
; shield.rs, game/entities/armor_stands.rs (roar_pushes_armor_stands), entity_nbt.rs, mobs/drops.rs.
;
;   _ill_init()                          before raiders.s wraps the types: _rdr_init calls it
;   _ill_nbt_read(EN*, const NV*), _ill_nbt_write(EN*, NW*)     what these mobs save; nothing for others
;   _ill_blocked(VT*, EN *attacker) -> w0 1: the player's shield took a ravager's bite. It is stunned or throws the player
;                                        off; the usual knockback and the axe's rule do not follow. 0 = not a ravager
.set AI_DEFS_ONLY, 1
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "blk.inc"
.include "ge.inc"
.set ANIMAL_DEFS_ONLY, 1
.include "../animal_land_ops.s"          ; AO_*
.include "../aicore.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"

.set IV_BITE, EN_DATA0+4        ; i32 attackTick, stunnedTick, roarTick: entmodel.s reads them (ED_D1..D3)
.set IV_STUN, EN_DATA0+8
.set IV_ROAR, EN_DATA0+12
.set IV_AMB, EN_EXTRA+32        ; i32 ambient sound timer, where hostile.s has it
.set IV_SPEED, EN_EXTRA+40      ; f64 base of the movement speed
.set EV_CAST, EN_EXTRA+0        ; evoker, illusioner: i32 spellCastingTickCount
.set EV_SPELL, EN_EXTRA+4       ; u32 SPELL_* that shows at its hands
.set EV_SHEEP, EN_EXTRA+8       ; i32 EN_ID of the sheep it turns red
.set VX_LIFE, EN_EXTRA+4        ; vex: i32 ticks left, 0 = no end
.set VX_OWNER, EN_EXTRA+0       ; i32 EN_ID of its evoker, 0 = not known (yet)
.set VX_BOUND, EN_EXTRA+8       ; u32 has one, i32[3] the block it stays around
.set VX_UUID, EN_EXTRA+48       ; u64[2] of its evoker
.set FG_WARM, EN_EXTRA+4        ; fangs: i32 ticks until they come up
.set FG_OWNER, EN_EXTRA+0       ; as VX_OWNER
.set FG_BORN, EN_EXTRA+8        ; u32 has ticked
.set FG_UUID, EN_EXTRA+48
.set HA_POS, 0                  ; hostile.s HA
.set HA_DIR, 24
.set HA_SPEED, 48
.set HA_BASE, 56
.set HA_EFFECT, 72
.set HA_ITEM, 88
.set HA_SIZE, 96
.set LT_FLAGS, 4                 ; loot.s LE
.set LEF_CAPTAIN, 8
.set RSN_SUMMONED, 6           ; a reason of its own: no table asks for it
.set NV_PTR, 0
.set NV_TYPE, 16
.set NV_COUNT, 20
.set TAG_INTS, 11
.set NV_SIZE, 48
.set PO_SIZE, 112
.set PLAYER_ID, 0x7fffffff
.set NEAR, 128                  ; at most this many are thrown by a roar

.set IL_READY, 0
.set IL_ET, 4                   ; entity types: ravager, then the four illagers
.set IL_ETSTAND, 24
.set IL_DMOB, 28
.set IL_SAMB, 32
.set IL_SBITE, 36
.set IL_SSTUN, 40
.set IL_SROAR, 44
.set IL_PPOOF, 48
.set IL_PEFFECT, 52
.set IL_ETS, 56                 ; const ET*
.set IL_OLDFIN, 72
.set IL_ETVEX, 80
.set IL_ETFANGS, 84
.set IL_ETSHEEP, 88
.set IL_ISWORD, 92
.set IL_IBOW, 96
.set IL_SEAMB, 100
.set IL_SLAMB, 104
.set IL_SVAMB, 108
.set IL_SVEXES, 112
.set IL_SFANGS, 116
.set IL_SWOLOLO, 120
.set IL_SCAST, 124
.set IL_SMIRROR, 128
.set IL_SBLIND, 132
.set IL_SLUCAST, 136
.set IL_SCHARGE, 140
.set IL_SBITES, 144
.set IL_SBOW, 148
.set IL_XBLIND, 152
.set IL_DSTARVE, 156
.set IL_DMAGIC, 160
.set IL_DINDIRECT, 164
.set IL_PCRIT, 168
.set IL_ETGIANT, 172
.set IL_SIZE, 176
.zerofill __DATA,__bss,il,(IL_SIZE+15)&-16,4
.zerofill __DATA,__bss,il_grey,PO_SIZE,4
.zerofill __DATA,__bss,il_tvill,32,2    ; TL
.zerofill __DATA,__bss,il_tgolem,32,2
.zerofill __DATA,__bss,il_traiders,32,2
.zerofill __DATA,__bss,il_tfriends,32,2 ; the raiders and vexes
.zerofill __DATA,__bss,il_tcreaking,32,2

.macro IL r, off
    ADR x17, il
    ldr \r, [x17, #\off]
.endm
.macro GBEGIN locals=0                  ; a goal's function: x19 EN*, x20 AI*, x21 its state, x22 its parameters
    ENTER \locals
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
.endm
.macro REDUCED r                        ; Goal.reducedTickDelay
    add \r, \r, #1
    asr \r, \r, #1
.endm
.macro RBOUND n                         ; x19 = EN*: w0 = nextInt(n)
    add x0, x19, #EN_RNG
    mov w1, #\n
    bl _lr_bound
.endm
.macro ALIVE e
    ldr w9, [\e, #EN_FLAGS]
    mov w10, #(EF2_ALIVE | EF2_REMOVED)
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
.endm
.macro DC d, name
    adrp x17, \name@PAGE
    ldr \d, [x17, \name@PAGEOFF]
.endm

.section __TEXT,__const
.p2align 3
k03:    .double 0.3
k035:   .double 0.35
k01:    .double 0.1
k02:    .double 0.2
k06:    .double 0.6
k005:   .double 0.05
k001:   .double 0.01
k0001:  .double 0.001
k002:   .double 0.02
k1em5:  .double 1.0e-5
k011:   .double 0.11
k18:    .double 1.8
k091:   .double 0.91
k098:   .double 0.98
.text
.p2align 2

; il_say(x19 EN*, w1 sound): Entity.playSound at 1, 1
il_say:
    ldr w9, [x19, #E_PF]
    tbnz w9, #15, 9f                    ; Silent
    tbnz w1, #31, 9f
    fmov s3, #1.0
    fmov s4, #1.0
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr x0, [x19, #EN_LEVEL]
    b _lvl_sound
9:  ret
; il_ambient(x19 EN*, w0 sound, w1 interval): Mob.baseTick's ambient sound
il_ambient:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    add x0, x19, #EN_RNG
    mov w1, #1000
    bl _lr_bound
    ldr w9, [x19, #IV_AMB]
    add w10, w9, #1
    str w10, [x19, #IV_AMB]
    cmp w0, w9
    b.ge 9f
    ldr w9, [sp, #20]
    neg w9, w9
    str w9, [x19, #IV_AMB]
    ldr w9, [x19, #E_PF]
    tbnz w9, #15, 9f
    ldr w9, [sp, #16]
    tbnz w9, #31, 9f
    mov x0, x19
    bl _ent_voice_pitch
    fmov s4, s0
    fmov s3, #1.0
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr x0, [x19, #EN_LEVEL]
    ldr w1, [sp, #16]
    bl _lvl_sound
9:  ldp x29, x30, [sp], #32
    ret
; il_begin(x19 EN*): Monster.updateNoActionTime in bright light (raiders.s adds the raiders' own two in the dark). spawn.s has
; Mob.checkDespawn for all
il_begin:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w9, [x19, #EN_TYPE]             ; Vex.getLightLevelDependentMagicValue is 1
    IL w10, IL_ETVEX
    cmp w9, w10
    b.eq 1f
    mov x0, x19
    bl _hostile_brightness
    fmov s1, #0.5
    fcmp s0, s1
    b.le 9f
1:  ldr w9, [x19, #EN_NOACTION]
    add w9, w9, #2
    str w9, [x19, #EN_NOACTION]
9:  ldp x29, x30, [sp], #16
    ret
; il_hurt(EN*, w1 damage type, s0 amount, x2 attacker) -> w0: the living rules, then Mob.playHurtSound puts the ambient
; sound off
il_hurt:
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
    str w9, [x19, #IV_AMB]
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
il_death:
    b _ai_free

; ================================================================ the ravager (ravager.rs)
.section __DATA,__const
.p2align 3
rv_goals:
    GOAL 0, _gl_float
    GOAL 4, _gl_melee, rv_melee
    GOAL 5, _gl_stroll, rv_stroll
    GOAL 6, _gl_look_player, rv_look
    GOAL 10, _gl_look_player, rv_lookmob
    GOALS_END
rv_targets:
    GOAL 2, _gl_hurt_by, rv_hurtby
    GOAL 3, _gl_nearest, rv_player
    GOAL 4, _gl_nearest, rv_villager
    GOAL 4, _gl_nearest, rv_golem
    GOALS_END
rv_melee:   .double 1.0
            .long GMLF_FOLLOW, 0, 0, 0
            .quad 0
rv_stroll:  .double 0.4
            .long 0, GSTF_DRY
            .float 0.001
            .long 0
            .quad 0, 0
rv_look:    .float 6.0, 0
            .quad 0, 0
rv_lookmob: .float 8.0, 0
            .long 2, 0
            .quad 0
rv_hurtby:  .quad 1, il_traiders, 0, 0
rv_player:  .long GNTF_SEE | GNTF_PLAYER, 0
            .quad 0, 0, 0, 0
            .double 0, 0
            .quad 0
rv_villager: .long GNTF_SEE | GNTF_MOBS, 0
            .quad il_tvill, il_adult, 0, 0
            .double 0, 0
            .quad 0
rv_golem:   .long GNTF_SEE | GNTF_MOBS, 0
            .quad il_tgolem, 0, 0, 0
            .double 0, 0
            .quad 0
rv_malus:   .long PT_LEAVES
            .float 0.0
            .long -1, 0
rv_spec:
    .quad rv_goals, rv_targets
    .long 0, NAV_GROUND, MV_GROUND, LK_DEFAULT
    .space SP_HEADY - 32
    .float 45.0                         ; getMaxHeadYRot
    .space SP_MALUS - SP_HEADY - 4
    .quad rv_malus, rv_bite
    .space SP_SIZE - SP_HURT - 8
.text
.p2align 2
; il_adult(EN* self, who) -> w0
il_adult:
    mov w0, #0
    cmp x1, #1
    b.ls 1f
    ldr w9, [x1, #EN_FLAGS]
    tst w9, #EF2_BABY
    cset w0, eq
1:  ret

; rv_bite(EN*, who) -> w0: Ravager.doHurtTarget, then Mob.doHurtTarget with its attack_knockback of 1.5
rv_bite:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w9, #10
    str w9, [x19, #IV_BITE]
    IL w1, IL_SBITE
    bl il_say
    IL x9, IL_ETS
    ldr w10, [x19, #EN_TYPE]
    add x9, x9, x10, lsl #6
    ldr s0, [x9, #ET_ATTACK]
    mov x0, x20
    bl il_strike
    mov w21, w0
    cbz w0, 9f
    ldr s8, [x19, #EN_YAW]
    LITS s0, 0x3c8efa35
    fmul s8, s8, s0
    fcvt d0, s8
    bl _jm_sin
    fcvt d9, s0
    fcvt d0, s8
    bl _jm_cos
    fneg s0, s0
    fcvt d2, s0
    fmov d1, d9
    fmov d0, #0.75
    cmp x20, #1
    b.eq 1f
    mov x0, x20
    bl _ent_knockback
    b 2f
1:  ADR x9, _hostile_vt
    ldr x0, [x9]
    cbz x0, 2f
    bl _vit_knockback
2:  DC d3, k06
    ldr d0, [x19, #EN_VEL]
    ldr d1, [x19, #EN_VEL+16]
    fmul d0, d0, d3
    fmul d1, d1, d3
    str d0, [x19, #EN_VEL]
    str d1, [x19, #EN_VEL+16]
9:  mov w0, w21
    LEAVE
; il_strike(x0 who, s0 amount, x19 attacker) -> w0 1 if it took damage: mob_attack
il_strike:
    IL w1, IL_DMOB
    mov x2, x19
    cmp x0, #1
    b.eq 1f
    b _ent_hurt
1:  ADR x9, _hostile_vt
    ldr x0, [x9]
    cbz x0, 9f
    b _vit_hurt
9:  ret

; il_fling(x19 EN*, d0 x, d1 z of the other) -> d0-d2: Ravager.strongKnockback
il_fling:
    ldr d2, [x19, #EN_POS]
    ldr d3, [x19, #EN_POS+16]
    fsub d0, d0, d2
    fsub d2, d1, d3
    fmul d3, d0, d0
    fmul d4, d2, d2
    fadd d3, d3, d4
    DC d4, k0001
    fmaxnm d3, d3, d4
    fmov d4, #4.0
    fdiv d0, d0, d3
    fmul d0, d0, d4
    fdiv d2, d2, d3
    fmul d2, d2, d4
    DC d1, k02
    ret
; il_shove(d0-d2): Entity.push for the player
il_shove:
    ADR x9, _hostile_push
    ldr x9, [x9]
    cbz x9, 1f
    br x9
1:  ret

; _ill_blocked(VT*, EN *attacker) -> w0 1 when it was a ravager: Ravager.blockedByItem
FN _ill_blocked
    IL w9, IL_READY
    cbz w9, 1f
    IL w9, IL_ET
    ldr w10, [x1, #EN_TYPE]
    cmp w9, w10
    b.eq 2f
1:  mov w0, #0
    ret
2:  ENTER
    mov x19, x1
    ldr w9, [x19, #IV_ROAR]
    cbnz w9, 9f
    ADR x20, _ai_player
    add x0, x19, #EN_RNG
    bl _lr_double
    fmov d1, #0.5
    fcmp d0, d1
    b.pl 5f
    mov w9, #40
    str w9, [x19, #IV_STUN]
    IL w1, IL_SSTUN
    bl il_say
    ldr d0, [x20, #PV_POS]              ; apart by 0.05 for each block of overlap
    ldr d2, [x20, #PV_POS+16]
    ldr d3, [x19, #EN_POS]
    ldr d4, [x19, #EN_POS+16]
    fsub d0, d0, d3
    fsub d2, d2, d4
    fmul d3, d0, d0
    fmul d4, d2, d2
    fadd d3, d3, d4
    fsqrt d3, d3
    DC d4, k001
    fmaxnm d3, d3, d4
    fmov d5, #1.0
    fdiv d4, d5, d3
    fminnm d4, d4, d5
    DC d5, k005
    fmul d4, d4, d5
    fdiv d0, d0, d3
    fmul d0, d0, d4
    fdiv d2, d2, d3
    fmul d2, d2, d4
    movi d1, #0
    bl il_shove
    b 9f
5:  ldr d0, [x20, #PV_POS]
    ldr d1, [x20, #PV_POS+16]
    bl il_fling
    bl il_shove
9:  mov w0, #1
    LEAVE

; rv_still(EN*): isImmobile: no goals, no input
rv_still:
    str wzr, [x0, #EN_MOVE]
    str wzr, [x0, #EN_MOVE+8]
    ldr x9, [x0, #EN_AI]
    cbz x9, 1f
    ldr w10, [x9, #AI_FLAGS]
    and w10, w10, #~(AIF_JUMP | AIF_JUMPING)
    str w10, [x9, #AI_FLAGS]
1:  ret

; rv_mind(EN*): what the raider on its back is after (mobride.s), then its own goals
rv_mind:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _ride_drive
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    b _ai_step

; rv_tick(EN*): the whole tick
rv_tick:
    ENTER
    mov x19, x0
    ALIVE x19
    b.eq 1f
    mov x1, #0
    bl _ent_living_tick
    LEAVE
1:  bl il_begin
    ldr x9, [x19, #EN_AI]
    cbnz x9, 2f
    DC d0, k03                          ; the attribute's base
    str d0, [x19, #IV_SPEED]
    mov x0, x19
    ADR x1, rv_spec
    bl _ai_new
    bl rv_speed
2:  IL w0, IL_SAMB
    mov w1, #80
    bl il_ambient
    ldr w9, [x19, #IV_BITE]
    ldr w10, [x19, #IV_STUN]
    ldr w11, [x19, #IV_ROAR]
    orr w10, w10, w11
    orr w9, w9, w10
    ADR x1, rv_still
    ADR x11, rv_mind
    cmp w9, #0
    csel x1, x1, x11, ne
    ldr x9, [x19, #EN_AI]
    cbz x9, 3f
    ldr w11, [x9, #AI_FLAGS]            ; stunned or roaring it sees nobody
    and w11, w11, #~AIF_BLIND
    orr w12, w11, #AIF_BLIND
    cmp w10, #0
    csel w11, w12, w11, ne
    str w11, [x9, #AI_FLAGS]
3:  mov x0, x19
    bl _ent_living_tick
    ALIVE x19
    b.ne 9f
    bl rv_step
9:  LEAVE
; rv_speed(x19): the attribute with what /attribute adds
rv_speed:
    ldr x9, [x19, #EN_AI]
    cbz x9, 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr d0, [x19, #IV_SPEED]
    mov x0, x19
    mov w1, #0
    bl _gc_attr_mob
    ldr x9, [x19, #EN_AI]
    str d0, [x9, #AI_SPEEDATTR]
    ldp x29, x30, [sp], #16
1:  ret

; rv_step(x19 EN*): Ravager.aiStep after super. With NoAI too
rv_step:
    ENTER 64
    ldr w9, [x19, #IV_BITE]
    ldr w10, [x19, #IV_STUN]
    ldr w11, [x19, #IV_ROAR]
    orr w9, w9, w10
    orr w9, w9, w11
    movi d8, #0
    cbnz w9, 1f
    mov x0, #0
    ldr x9, [x19, #EN_AI]
    cbz x9, 11f
    mov x0, x19
    bl _ai_target
11: DC d0, k03
    DC d1, k035
    cmp x0, #0
    fcsel d0, d1, d0, ne
    ldr d8, [x19, #IV_SPEED]
    fsub d0, d0, d8
    DC d1, k01
    fmul d0, d0, d1
    fadd d8, d8, d0
1:  str d8, [x19, #IV_SPEED]
    bl rv_speed
    ADR x9, _ent_g
    ldr w9, [x9, #G_GRIEF]
    cbz w9, 4f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_HCOLLIDE
    b.eq 3f
    BOXOF x19                           ; leaves around it
    DC d6, k02
    fneg d6, d6
    DEFLATE
    STBOX sp
    mov w1, #0
    bl rv_trample
    cbnz w0, 3f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.eq 3f
    ldr x9, [x19, #EN_AI]
    cbz x9, 3f
    ldr w10, [x9, #AI_FLAGS]
    orr w10, w10, #AIF_JUMPING
    str w10, [x9, #AI_FLAGS]
3:  BOXOF x19                           ; crops it walks through
    DC d6, k1em5
    DEFLATE
    STBOX sp
    mov w1, #1
    bl rv_trample
4:  ldr w9, [x19, #IV_ROAR]
    cmp w9, #0
    b.le 5f
    sub w9, w9, #1
    str w9, [x19, #IV_ROAR]
    cmp w9, #10
    b.ne 5f
    bl rv_roar
5:  ldr w9, [x19, #IV_BITE]
    cmp w9, #0
    b.le 6f
    sub w9, w9, #1
    str w9, [x19, #IV_BITE]
6:  ldr w9, [x19, #IV_STUN]
    cmp w9, #0
    b.le 9f
    sub w9, w9, #1
    str w9, [x19, #IV_STUN]
    add x0, x19, #EN_RNG
    mov w1, #6
    bl _lr_bound
    cbnz w0, 8f
    ldr s8, [x19, #EN_BODYYAW]          ; stunEffect
    LITS s0, 0x3c8efa35
    fmul s8, s8, s0
    fcvt d0, s8
    bl _jm_sin
    fcvt d9, s0
    fcvt d0, s8
    bl _jm_cos
    fcvt d10, s0
    ldr s0, [x19, #EN_WIDTH]
    fcvt d0, s0
    ldr d1, [x19, #EN_POS]
    fmul d9, d0, d9
    fsub d9, d1, d9
    ldr d1, [x19, #EN_POS+16]
    fmul d10, d0, d10
    fadd d10, d1, d10
    DC d11, k06
    DC d12, k03
    add x0, x19, #EN_RNG
    bl _lr_double
    fmul d0, d0, d11
    fadd d9, d9, d0
    fsub d9, d9, d12
    add x0, x19, #EN_RNG
    bl _lr_double
    fmul d0, d0, d11
    fadd d10, d10, d0
    fsub d2, d10, d12
    ldr s1, [x19, #EN_HEIGHT]
    fcvt d1, s1
    ldr d0, [x19, #EN_POS+8]
    fadd d1, d0, d1
    fsub d1, d1, d12
    fmov d0, d9
    movi d3, #0
    movi d4, #0
    movi d5, #0
    IL w0, IL_PEFFECT
    tbnz w0, #31, 8f
    ADR x1, il_grey
    bl _pt_add
8:  ldr w9, [x19, #IV_STUN]
    cbnz w9, 9f
    IL w1, IL_SROAR
    bl il_say
    mov w9, #20
    str w9, [x19, #IV_ROAR]
9:  LEAVE

; rv_trample(x0 -, w1 0 leaves, 1 crops, x19 EN*, the caller's sp: f64 box[6]) -> w0 1 when it broke something
rv_trample:
    add x9, sp, #0
    BXENTER 32                          ; writes BX_LVL from x0: put right below
    mov w27, w1
    ldr x0, [x19, #EN_LEVEL]
    str x0, [x28, #BX_LVL]
    ldp d0, d1, [x9]
    ldp d2, d3, [x9, #16]
    ldp d4, d5, [x9, #32]
    fcvtms w20, d0                      ; x
    fcvtms w9, d1
    fcvtms w10, d2
    stp w9, w10, [sp]
    fcvtms w24, d3
    fcvtms w25, d4
    fcvtms w26, d5
    mov w23, #0
1:  ldr w21, [sp]                       ; y
2:  ldr w22, [sp, #4]                   ; z
3:  ldr x0, [x19, #EN_LEVEL]
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _lvl_get
    cbz w0, 6f
    str w0, [sp, #8]
    mov w1, #C_Leaves
    cbz w27, 4f
    mov w1, #C_Crop
    bl _bx_isa
    cbnz w0, 5f
    ldr w0, [sp, #8]
    mov w1, #C_PitcherCrop
4:  bl _bx_isa
    cbz w0, 6f
5:  PK x0, w20, w21, w22
    mov w1, #1
    bl _bx_destroy
    mov w23, #1
6:  add w22, w22, #1
    cmp w22, w26
    b.le 3b
    add w21, w21, #1
    cmp w21, w25
    b.le 2b
    add w20, w20, #1
    cmp w20, w24
    b.le 1b
    mov w0, w23
    LEAVE

; rv_roar(x19 EN*): 6 to all but illagers within 4 blocks, and everything is thrown off
.set RO_BOX, 0
.set RO_LIST, 48
.set RO_SIZE, RO_LIST+8*NEAR
rv_roar:
    ENTER RO_SIZE
    BOXOF x19
    fmov d6, #-4.0
    DEFLATE
    STBOX sp
    ADR x20, _ai_player
    ldr w9, [x20, #PV_FLAGS]
    tbz w9, #0, 2f                      ; TIF_ALIVE, TIF_PRESENT
    tbz w9, #8, 2f
    ldr x9, [x20, #PV_LEVEL]
    ldr x10, [x19, #EN_LEVEL]
    cmp x9, x10
    b.ne 2f
    LDBOX sp
    ldp d16, d17, [x20, #PV_BOX]
    ldp d18, d19, [x20, #PV_BOX+16]
    ldp d20, d21, [x20, #PV_BOX+32]
    fcmp d0, d19
    fccmp d1, d20, #0, mi
    fccmp d2, d21, #0, mi
    b.pl 2f
    fcmp d3, d16
    fccmp d4, d17, #4, gt
    fccmp d5, d18, #4, gt
    b.le 2f
    ldr d8, [x20, #PV_POS]
    ldr d9, [x20, #PV_POS+16]
    mov x0, #1
    fmov s0, #6.0
    bl il_strike
    fmov d0, d8
    fmov d1, d9
    bl il_fling
    bl il_shove
2:  ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    add x2, sp, #RO_LIST
    mov w3, #NEAR
    bl _ent_in_box
    mov w22, w0
    add x21, sp, #RO_LIST
3:  cbz w22, 7f
    sub w22, w22, #1
    ldr x23, [x21], #8
    ALIVE x23
    b.ne 3b
    ldr w24, [x23, #EN_TYPE]
    IL w9, IL_ETSTAND                   ; an armor stand is only pushed, and with mobGriefing
    cmp w24, w9
    b.ne 4f
    ADR x9, _ent_g
    ldr w9, [x9, #G_GRIEF]
    cbz w9, 3b
    b 6f
4:  IL x9, IL_ETS                       ; living things
    add x9, x9, x24, lsl #6
    ldr s0, [x9, #ET_HEALTH]
    fcmp s0, #0.0
    b.le 3b
    ADR x9, il+IL_ET
    ldp w10, w11, [x9]
    ldp w12, w13, [x9, #8]
    ldr w14, [x9, #16]
    cmp w24, w10                        ; ravagers are left alone
    b.eq 3b
    cmp w24, w11
    ccmp w24, w12, #4, ne
    ccmp w24, w13, #4, ne
    ccmp w24, w14, #4, ne
    b.eq 6f
    mov x0, x23
    fmov s0, #6.0
    bl il_strike
6:  ldr d0, [x23, #EN_POS]
    ldr d1, [x23, #EN_POS+16]
    bl il_fling
    ldp d3, d4, [x23, #EN_VEL]
    ldr d5, [x23, #EN_VEL+16]
    fadd d3, d3, d0
    fadd d4, d4, d1
    fadd d5, d5, d2
    stp d3, d4, [x23, #EN_VEL]
    str d5, [x23, #EN_VEL+16]
    b 3b
7:  IL w9, IL_PPOOF
    tbnz w9, #31, 9f
    ldr x20, [x19, #EN_LEVEL]
    add x20, x20, #LVL_RNG
    ldp d8, d9, [x19, #EN_POS]
    ldr d10, [x19, #EN_POS+16]
    ldr s0, [x19, #EN_HEIGHT]
    fcvt d0, s0
    fmov d1, #0.5
    fmul d0, d0, d1
    fadd d9, d9, d0
    mov w22, #40
8:  bl 80f
    fadd d11, d8, d0
    bl 80f
    fmov d1, #0.5
    fmul d0, d0, d1
    fadd d12, d9, d0
    bl 80f
    fadd d13, d10, d0
    bl 81f
    fmov d14, d0
    bl 81f
    fmov d15, d0
    bl 81f
    fmov d5, d0
    fmov d4, d15
    fmov d3, d14
    fmov d2, d13
    fmov d1, d12
    fmov d0, d11
    IL w0, IL_PPOOF
    mov x1, #0
    bl _pt_add
    subs w22, w22, #1
    b.ne 8b
9:  LEAVE
80: stp x29, x30, [sp, #-16]!
    mov x0, x20
    bl _lr_float
    fcvt d0, s0
    fmov d1, #0.5
    fsub d0, d0, d1
    ldp x29, x30, [sp], #16
    ret
81: stp x29, x30, [sp, #-16]!
    mov x0, x20
    bl _lr_gauss
    DC d1, k002
    fmul d0, d0, d1
    ldp x29, x30, [sp], #16
    ret

; ================================================================ what the four of this family share
; il_foe(x19 EN*, x0 TI*) -> x0 its target when that is there and alive, else 0; TI filled in
il_foe:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x0, x19
    bl _ai_target
    cbz x0, 9f
    str x0, [sp, #24]
    ldr x1, [sp, #16]
    bl _ai_info
    cbz w0, 9f
    ldr x9, [sp, #16]
    ldr w9, [x9, #TI_FLAGS]
    ldr x0, [sp, #24]
    tst w9, #TIF_ALIVE
    csel x0, x0, xzr, ne
9:  ldp x29, x30, [sp], #32
    ret
; il_dist2(x19 EN*, x0 f64[3]) -> d0
il_dist2:
    ldp d0, d1, [x0]
    ldr d2, [x0, #16]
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
; il_mind(x19 EN*, x1 SP*): its AI when it has none, and the speed attribute with what /attribute adds
il_mind:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x9, [x19, #EN_AI]
    cbnz x9, 1f
    mov x0, x19
    bl _ai_new
1:  IL x9, IL_ETS
    ldr w10, [x19, #EN_TYPE]
    add x9, x9, x10, lsl #6
    ldr s0, [x9, #ET_SPEED]
    fcvt d0, s0
    mov x0, x19
    mov w1, #0
    bl _gc_attr_mob
    ldr x9, [x19, #EN_AI]
    cbz x9, 2f
    str d0, [x9, #AI_SPEEDATTR]
2:  ldp x29, x30, [sp], #16
    ret
; il_hit(x19 EN*, x0 who) -> w0: Mob.doHurtTarget with the attack of its type and of what it holds
il_hit:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    str d8, [sp, #24]
    IL x9, IL_ETS
    ldr w10, [x19, #EN_TYPE]
    add x9, x9, x10, lsl #6
    ldr s8, [x9, #ET_ATTACK]
    add x16, x19, #EN_EQUIP
    ldp w0, w9, [x16]
    cmp w9, #0
    b.le 1f
    bl _item_rec
    ldr s0, [x0, #IT_ATKDMG]
    fadd s8, s8, s0
1:  fmov s0, s8
    ldr x0, [sp, #16]
    bl il_strike
    ldr d8, [sp, #24]
    ldp x29, x30, [sp], #32
    ret
; il_final(EN*, LVL*, w2 reason, x3): Vex and Illusioner.finalizeSpawn put something into the hand
il_final_fn:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ADR x9, il
    ldr x9, [x9, #IL_OLDFIN]
    cbz x9, 1f
    blr x9
1:  ldr x0, [sp, #16]
    ldr w9, [x0, #EN_TYPE]
    IL w10, IL_ETVEX
    IL w1, IL_ISWORD
    cmp w9, w10
    b.eq 2f
    IL w10, IL_ET+16
    IL w1, IL_IBOW
    cmp w9, w10
    b.ne 9f
2:  tbnz w1, #31, 9f
    add x0, x0, #EN_EQUIP
    mov w2, #1
    bl _item_set
9:  ldp x29, x30, [sp], #32
    ret

; ================================================================ evoker and illusioner (illager.rs, illusioner.rs)
GOALDEF _gl_ill_casts, GF_MOVE | GF_LOOK, Lca_use, 0, Lca_start, Lca_stop, Lca_tick
GOALDEF _gl_ill_spell, 0, Lsl_use, Lsl_cont, Lsl_start, Lsl_stop, Lsl_tick
; the parameters of a spell
.set SL_KIND, 0                         ; u32 SPELL_*
.set SL_WARM, 4                         ; i32
.set SL_CAST, 8
.set SL_WAIT, 12
.set SL_READY, 16                       ; u32 sounds: offsets in il
.set SL_DONE, 20
.set SPELL_VEX, 1                       ; IllagerSpell
.set SPELL_FANGS, 2
.set SPELL_WOLOLO, 3
.set SPELL_MIRROR, 4
.set SPELL_BLIND, 5
; its state
.set SS_WARM, 0                         ; i32
.set SS_NEXT, 4                         ; i32 EN_AGE
.set SS_LAST, 8                         ; WH
.section __DATA,__const
.p2align 3
ev_goals:
    GOAL 0, _gl_float
    GOAL 1, _gl_ill_casts
    GOAL 2, _gl_avoid, ev_avoid
    GOAL 3, _gl_avoid, ev_creaking
    GOAL 4, _gl_ill_spell, ev_vexes
    GOAL 5, _gl_ill_spell, ev_fangs
    GOAL 6, _gl_ill_spell, ev_wololo
    GOAL 8, _gl_stroll, ev_stroll
    GOAL 9, _gl_look_player, ev_look
    GOAL 10, _gl_look_player, rv_lookmob
    GOALS_END
ev_targets:
    GOAL 1, _gl_hurt_by, ev_hurtby
    GOAL 2, _gl_nearest, ev_player
    GOAL 3, _gl_nearest, ev_villager
    GOAL 3, _gl_nearest, rv_golem
    GOALS_END
lu_goals:
    GOAL 0, _gl_float
    GOAL 1, _gl_ill_casts
    GOAL 3, _gl_avoid, lu_creaking
    GOAL 4, _gl_ill_spell, lu_mirror
    GOAL 5, _gl_ill_spell, lu_blind
    GOAL 6, _gl_bow, lu_bow
    GOAL 8, _gl_stroll, ev_stroll
    GOAL 9, _gl_look_player, ev_look
    GOAL 10, _gl_look_player, rv_lookmob
    GOALS_END
lu_targets:
    GOAL 1, _gl_hurt_by, ev_hurtby
    GOAL 2, _gl_nearest, ev_player
    GOAL 3, _gl_nearest, ev_villager
    GOAL 3, _gl_nearest, lu_golem
    GOALS_END
.macro AVOIDS walk, sprint, flags, types
    .double \walk, \sprint
    .float 8.0
    .long \flags
    .quad \types, 0, 0
.endm
ev_avoid:    AVOIDS 0.6, 1.0, 1, 0
ev_creaking: AVOIDS 0.6, 1.0, 0, il_tcreaking
lu_creaking: AVOIDS 1.0, 1.2, 0, il_tcreaking
ev_vexes:   .long SPELL_VEX, 20, 100, 340, IL_SVEXES, IL_SCAST
ev_fangs:   .long SPELL_FANGS, 20, 40, 100, IL_SFANGS, IL_SCAST
ev_wololo:  .long SPELL_WOLOLO, 40, 60, 140, IL_SWOLOLO, IL_SCAST
lu_mirror:  .long SPELL_MIRROR, 20, 20, 340, IL_SMIRROR, IL_SLUCAST
lu_blind:   .long SPELL_BLIND, 20, 20, 180, IL_SBLIND, IL_SLUCAST
ev_stroll:  .double 0.6
            .long 0, 0
            .float 0
            .long 0
            .quad 0, 0
ev_look:    .float 3.0, 1.0
            .quad 0, 0
ev_hurtby:  .quad 1, il_tfriends, 0, 0
ev_player:  .long GNTF_SEE | GNTF_PLAYER, 0
            .quad 0, 0, 0, 0
            .double 0, 0
            .long 300, 0
ev_villager: .long GNTF_MOBS, 0
            .quad il_tvill, 0, 0, 0
            .double 0, 0
            .long 300, 0
lu_golem:   .long GNTF_MOBS, 0
            .quad il_tgolem, 0, 0, 0
            .double 0, 0
            .long 300, 0
lu_bow:     .double 0.5
            .long 20, 0
            .float 15.0
            .long 0
            .quad lu_shoot, 0
.macro SPEC1 goals, targets, move, movefn
    .quad \goals, \targets
    .long 0, NAV_GROUND, \move, LK_DEFAULT
    .space SP_MOVEFN - 32
    .quad \movefn
    .space SP_SIZE - SP_MOVEFN - 8
.endm
ev_spec: SPEC1 ev_goals, ev_targets, MV_GROUND, 0
lu_spec: SPEC1 lu_goals, lu_targets, MV_GROUND, 0
.section __TEXT,__const
.p2align 2
ev_colors:                              ; IllagerSpell.spellColor
    .float 0.7, 0.7, 0.8,  0.4, 0.3, 0.35,  0.7, 0.5, 0.2,  0.3, 0.3, 0.8,  0.1, 0.1, 0.2
.text
.p2align 2

; SpellcasterCastingSpellGoal: it stands and looks at its target, or at the sheep
Lca_use:
    ldr w9, [x0, #EV_CAST]
    cmp w9, #0
    cset w0, gt
    ret
Lca_start:
    b _nav_stop
Lca_stop:
    str wzr, [x0, #EV_SPELL]
    ret
Lca_tick:
    GBEGIN TI_SIZE
    mov x0, x19
    bl _ai_target
    cbnz x0, 1f
    ldr w0, [x19, #EV_SHEEP]
    cbz w0, 9f
    bl _ent_by_id
1:  mov x1, sp
    bl _ai_info
    cbz w0, 9f
    ldr d0, [sp, #TI_POS]
    ldr d1, [sp, #TI_EYEY]
    ldr d2, [sp, #TI_POS+16]
    mov x0, x19
    bl _ai_look_at
9:  LEAVE

; SpellcasterUseSpellGoal
.set SU_LIST, TI_SIZE
.set SU_CAP, 128
.set SU_SIZE, SU_LIST+8*SU_CAP
Lsl_use:
    GBEGIN SU_SIZE
    ldr w23, [x22, #SL_KIND]
    cmp w23, #SPELL_WOLOLO
    b.eq 5f
    mov x0, sp
    bl il_foe
    mov x24, x0
    cbz x0, 8f
    bl sl_free
    b.ne 8f
    cmp w23, #SPELL_VEX
    b.eq 3f
    cmp w23, #SPELL_MIRROR
    b.eq 2f
    cmp w23, #SPELL_BLIND
    b.ne 7f
    add x0, x21, #SS_LAST               ; blindness: another target than last time, and a hard enough place
    bl _ai_who
    cmp x0, x24
    b.eq 8f
    bl il_local
    fmov s1, #2.0
    fcmp s0, s1
    cset w0, gt
    LEAVE
2:  ADR x9, _ent_g
    ldr w1, [x9, #G_XINVIS]
    mov x0, x19
    bl _ent_effect
    lsr w0, w0, #31                     ; not invisible yet
    LEAVE
3:  mov w1, #16                         ; fewer vexes within 16 blocks than 1 to 8
    IL w2, IL_ETVEX
    bl sl_near
    mov w24, #0
    cbz w0, 32f
    mov w25, w0
    add x26, sp, #SU_LIST
31: ldr x9, [x26], #8
    add x0, x9, #EN_POS
    bl il_dist2
    mov w9, #256
    scvtf d1, w9
    fcmp d0, d1
    cinc w24, w24, ls
    subs w25, w25, #1
    b.ne 31b
32: add x0, x19, #EN_RNG
    mov w1, #8
    bl _lr_bound
    cmp w0, w24                         ; + 1 > count
    cset w0, ge
    LEAVE

5:  mov x0, x19                         ; wololo: a blue sheep, when there is nobody to fight
    bl _ai_target
    cbnz x0, 8f
    bl sl_free
    b.ne 8f
    ADR x9, _ent_g
    ldr w9, [x9, #G_GRIEF]
    cbz w9, 8f
    mov w1, #17
    IL w2, IL_ETSHEEP
    bl sl_near
    mov w24, #0                         ; the blue ones move to the front
    cbz w0, 8f
    mov w25, w0
    add x26, sp, #SU_LIST
    mov x27, x26
51: ldr x9, [x26], #8
    ldrb w10, [x9, #EN_DATA0+4]         ; passive.s P_COLOR
    cmp w10, #11
    b.ne 52f
    ldp d0, d1, [x9, #EN_POS]
    ldr d2, [x9, #EN_POS+16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fabd d0, d0, d3
    fabd d1, d1, d4
    fabd d2, d2, d5
    fmov d3, #16.0
    fmov d4, #4.0
    fcmp d0, d3
    fccmp d1, d4, #2, ls
    fccmp d2, d3, #2, ls
    b.hi 52f
    add x0, x9, #EN_POS
    bl il_dist2
    mov w10, #256                       ; 16 blocks, an invisible one 2
    ldr w11, [x9, #EN_FLAGS]
    mov w12, #EF2_INVISIBLE
    tst w11, w12
    mov w12, #4
    csel w10, w10, w12, eq
    scvtf d1, w10
    fcmp d0, d1
    b.hi 52f
    str x9, [x27], #8
    add w24, w24, #1
52: subs w25, w25, #1
    b.ne 51b
    cbz w24, 8f
    add x0, x19, #EN_RNG
    mov w1, w24
    bl _lr_bound
    add x9, sp, #SU_LIST
    ldr x9, [x9, w0, uxtw #3]
    ldr w9, [x9, #EN_ID]
    str w9, [x19, #EV_SHEEP]
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; sl_free(x19, x21) -> eq: no spell is being cast and this one's time has come
sl_free:
    ldr w9, [x19, #EV_CAST]
    cmp w9, #0
    b.gt 1f
    ldr w9, [x19, #EN_AGE]
    ldr w10, [x21, #SS_NEXT]
    cmp w9, w10
    b.lt 1f
    cmp w9, w9
1:  ret                                 ; both branches come with ne
; sl_near(x19, w1 blocks, w2 type) -> w0 how many living ones of that type are in the box around it, in the caller's SU_LIST
sl_near:
    mov x9, sp
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str w2, [sp, #16]
    str x9, [sp, #24]
    BOXOF x19                           ; takes d6 for itself
    scvtf d6, w1
    fneg d6, d6
    DEFLATE
    add x1, sp, #32
    STBOX x1
    ldr x0, [x19, #EN_LEVEL]
    add x2, x9, #SU_LIST
    mov w3, #SU_CAP
    bl _ent_in_box
    ldr w2, [sp, #16]
    ldr x9, [sp, #24]
    add x9, x9, #SU_LIST
    mov x10, x9
    mov w11, w0
    mov w0, #0
1:  cbz w11, 2f
    sub w11, w11, #1
    ldr x12, [x9], #8
    ldr w13, [x12, #EN_TYPE]
    ldr w14, [x12, #EN_FLAGS]
    cmp w13, w2
    b.ne 1b
    tbz w14, #0, 1b                     ; EF2_ALIVE
    str x12, [x10], #8
    add w0, w0, #1
    b 1b
2:  ldp x29, x30, [sp], #80
    ret
; il_local(x19) -> s0 the local difficulty where it stands
il_local:
    ldr x0, [x19, #EN_LEVEL]
    ADR x9, _hostile_difficulty
    ldr x9, [x9]
    cbz x9, 1f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    br x9
1:  b _hostile_effective

Lsl_cont:
    GBEGIN TI_SIZE
    ldr w9, [x21, #SS_WARM]
    cmp w9, #0
    b.le 8f
    ldr w9, [x22, #SL_KIND]
    cmp w9, #SPELL_WOLOLO
    b.eq 1f
    mov x0, sp
    bl il_foe
    cmp x0, #0
    cset w0, ne
    LEAVE
1:  ldr w9, [x19, #EV_SHEEP]
    cmp w9, #0
    cset w0, ne
    LEAVE
8:  mov w0, #0
    LEAVE
Lsl_start:
    GBEGIN
    ldr w9, [x22, #SL_WARM]
    REDUCED w9
    str w9, [x21, #SS_WARM]
    ldp w9, w10, [x22, #SL_CAST]
    str w9, [x19, #EV_CAST]
    ldr w9, [x19, #EN_AGE]
    add w9, w9, w10
    str w9, [x21, #SS_NEXT]
    ldr w9, [x22, #SL_KIND]
    str w9, [x19, #EV_SPELL]
    cmp w9, #SPELL_BLIND
    b.ne 1f
    mov x0, x19
    bl _ai_target
    mov x1, x0
    add x0, x21, #SS_LAST
    bl _ai_remember
1:  ldr w9, [x22, #SL_READY]
    ADR x10, il
    ldr w1, [x10, w9, uxtw]
    bl il_say
    LEAVE
Lsl_stop:
    ldr w9, [x3, #SL_KIND]
    cmp w9, #SPELL_WOLOLO
    b.ne 1f
    str wzr, [x0, #EV_SHEEP]
1:  ret
Lsl_tick:
    GBEGIN TI_SIZE
    ldr w9, [x21, #SS_WARM]
    subs w9, w9, #1
    str w9, [x21, #SS_WARM]
    b.ne 9f
    ldr w9, [x22, #SL_KIND]
    cmp w9, #SPELL_VEX
    b.eq 1f
    cmp w9, #SPELL_FANGS
    b.eq 2f
    cmp w9, #SPELL_WOLOLO
    b.eq 3f
    ADR x23, _ent_g
    cmp w9, #SPELL_BLIND
    b.eq 4f
    mov x0, x19                         ; behind its images for a minute
    ldr w1, [x23, #G_XINVIS]
    mov w2, #0
    mov w3, #1200
    mov w4, #6
    bl _ent_add_effect
    b 8f
1:  bl ev_summon
    b 8f
2:  bl ev_cast_fangs
    b 8f
3:  ldr w0, [x19, #EV_SHEEP]
    cbz w0, 8f
    bl _ent_by_id
    cbz x0, 8f
    mov w9, #14
    strb w9, [x0, #EN_DATA0+4]
    b 8f
4:  mov x0, x19
    bl _ai_target
    cbz x0, 8f
    IL w1, IL_XBLIND
    tbnz w1, #31, 8f
    mov w3, #400
    cmp x0, #1
    b.eq 5f
    mov w2, #0
    mov w4, #6
    bl _ent_add_effect
    b 8f
5:  ADR x9, _hostile_vt
    ldr x0, [x9]
    cbz x0, 8f
    stp w1, wzr, [sp]
    mov w9, #6
    stp w3, w9, [sp, #8]
    mov x1, sp
    bl _vit_effect_add
8:  ldr w9, [x22, #SL_DONE]
    ADR x10, il
    ldr w1, [x10, w9, uxtw]
    bl il_say
9:  LEAVE

; ev_summon(x19): EvokerSummonSpellGoal: three vexes for 30 to 120 seconds
ev_summon:
    ENTER
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w20, d0
    fcvtms w21, d1
    fcvtms w22, d2
    sub w20, w20, #2
    add w21, w21, #1
    sub w22, w22, #2
    mov w23, #3
1:  add x0, x19, #EN_RNG
    mov w1, #5
    bl _lr_bound
    add w24, w20, w0
    add x0, x19, #EN_RNG
    mov w1, #5
    bl _lr_bound
    add w25, w22, w0
    add x0, x19, #EN_RNG
    mov w1, #90
    bl _lr_bound
    add w0, w0, #30
    mov w9, #20
    mul w26, w0, w9
    ldr x0, [x19, #EN_LEVEL]
    IL w1, IL_ETVEX
    tbnz w1, #31, 9f
    scvtf d0, w24
    scvtf d1, w21
    scvtf d2, w25
    bl _ent_spawn
    cbz x0, 2f
    mov x27, x0
    ldr x1, [x19, #EN_LEVEL]
    mov w2, #RSN_SUMMONED
    mov x3, #0
    ADR x9, _spawn_finalize_fn
    ldr x9, [x9]
    blr x9
    str w26, [x27, #VX_LIFE]
    mov w9, #1
    add x16, x27, #VX_BOUND
    stp w9, w24, [x16]
    add x16, x27, #VX_BOUND+8
    stp w21, w25, [x16]
    ldr w9, [x19, #EN_ID]
    str w9, [x27, #VX_OWNER]
    ldp x9, x10, [x19, #EN_UUID]
    add x16, x27, #VX_UUID
    stp x9, x10, [x16]
2:  ldr x0, [x19, #EN_LEVEL]
    mov w1, #GE_entity_place
    mov x2, x19
    mov x3, #0
    mov w4, #0
    fmov d3, #0.5
    scvtf d0, w24
    scvtf d1, w21
    scvtf d2, w25
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    bl _ge_post
    subs w23, w23, #1
    b.ne 1b
9:  LEAVE

; ev_cast_fangs(x19): EvokerAttackSpellGoal: two rings around itself when the target is near, else a line towards it
.set FC_MIN, TI_SIZE                    ; f64
.set FC_MAX, TI_SIZE+8
ev_cast_fangs:
    ENTER TI_SIZE+16
    mov x0, x19
    bl _ai_target
    cbz x0, 9f
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    ldr d0, [sp, #TI_POS+8]
    ldr d1, [x19, #EN_POS+8]
    fminnm d2, d0, d1
    fmaxnm d3, d0, d1
    fmov d4, #1.0
    fadd d3, d3, d4
    stp d2, d3, [sp, #FC_MIN]
    ldr d0, [sp, #TI_POS+16]
    ldr d1, [x19, #EN_POS+16]
    fsub d0, d0, d1
    ldr d1, [sp, #TI_POS]
    ldr d2, [x19, #EN_POS]
    fsub d1, d1, d2
    bl _atan2
    fcvt s8, d0
    MOV32 w9, 0x40490fdb
    fmov s9, w9                         ; pi
    add x0, sp, #TI_POS
    bl il_dist2
    fmov d1, #9.0
    mov w20, #0
    fcmp d0, d1
    b.pl 3f
1:  scvtf s0, w20                       ; five at 1.5
    fmul s0, s0, s9
    MOV32 w9, 0x3ecccccd
    fmov s1, w9
    fmul s0, s0, s1
    fadd s0, s8, s0
    fmov d1, #1.5
    mov w0, #0
    bl 7f
    add w20, w20, #1
    cmp w20, #5
    b.lo 1b
    mov w20, #0
2:  scvtf s0, w20                       ; eight at 2.5, three ticks later
    fmul s0, s0, s9
    fadd s0, s0, s0
    fmov s1, #8.0
    fdiv s0, s0, s1
    fadd s0, s8, s0
    fadd s1, s9, s9
    fmov s2, #5.0
    fdiv s1, s1, s2
    fadd s0, s0, s1
    fmov d1, #2.5
    mov w0, #3
    bl 7f
    add w20, w20, #1
    cmp w20, #8
    b.lo 2b
    LEAVE
3:  add w9, w20, #1                     ; sixteen in a line
    scvtf d1, w9
    fmov d2, #1.25
    fmul d1, d2, d1
    fmov s0, s8
    mov w0, w20
    bl 7f
    add w20, w20, #1
    cmp w20, #16
    b.lo 3b
9:  LEAVE
; one: s0 the direction, d1 how far, w0 the delay
7:  stp x29, x30, [sp, #-16]!
    fmov s10, s0
    fmov d11, d1
    mov w21, w0
    fcvt d0, s10
    bl _jm_cos
    fcvt d0, s0
    ldr d1, [x19, #EN_POS]
    fmul d0, d0, d11
    fadd d12, d1, d0
    fcvt d0, s10
    bl _jm_sin
    fcvt d0, s0
    ldr d1, [x19, #EN_POS+16]
    fmul d0, d0, d11
    fadd d13, d1, d0
    fcvtms w22, d12
    fcvtms w23, d13
    ldp d0, d1, [sp, #16+FC_MIN]
    fcvtms w24, d1                      ; y
    fcvtms w25, d0
    sub w25, w25, #1
71: cmp w24, w25                        ; the first block below max that is sturdy above
    b.lt 79f
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w22
    sub w2, w24, #1
    mov w3, w23
    bl _lvl_get
    bl _st_rec
    ldrb w9, [x0, #ST_STURDY]
    tbnz w9, #1, 72f
    sub w24, w24, #1
    b 71b
72: ldr x0, [x19, #EN_LEVEL]
    mov w1, w22
    mov w2, w24
    mov w3, w23
    bl _lvl_get
    bl il_top
    scvtf d1, w24
    fadd d1, d1, d0
    fmov d0, d12
    fmov d2, d13
    ldr x0, [x19, #EN_LEVEL]
    IL w1, IL_ETFANGS
    tbnz w1, #31, 79f
    bl _ent_spawn
    cbz x0, 79f
    MOV32 w9, 0x42652ee1
    fmov s1, w9
    fmul s0, s10, s1
    str s0, [x0, #EN_YAW]
    str s0, [x0, #EN_PYAW]
    str w21, [x0, #FG_WARM]
    ldr w9, [x19, #EN_ID]
    str w9, [x0, #FG_OWNER]
    ldp x9, x10, [x19, #EN_UUID]
    add x16, x0, #FG_UUID
    stp x9, x10, [x16]
79: ldp x29, x30, [sp], #16
    ret
; il_top(w0 state) -> d0 the top of its collision boxes, 0 without any
il_top:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _st_rec
    ldrh w9, [x0, #ST_COLL]
    ADR x10, _ent_g
    ldr x11, [x10, #G_SHAPES]
    ldr x10, [x10, #G_BOXES]
    ldr x11, [x11, x9, lsl #3]          ; first box, how many
    movi d0, #0
    lsr x12, x11, #32
    cbz w12, 2f
    mov w9, #48
    umaddl x10, w11, w9, x10
    ldr d0, [x10, #32]
1:  ldr d1, [x10, #32]
    fmaxnm d0, d0, d1
    add x10, x10, #48
    subs w12, w12, #1
    b.ne 1b
2:  ldp x29, x30, [sp], #16
    ret

; lu_shoot(EN*, who, s0 power): Illusioner.performRangedAttack: the skeletons' arrow
.set LS_HA, TI_SIZE
lu_shoot:
    ENTER TI_SIZE+HA_SIZE
    mov x19, x0
    fmov s8, s0
    mov x0, x1
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    add x21, sp, #LS_HA
    stp xzr, xzr, [x21, #HA_EFFECT]
    str xzr, [x21, #HA_ITEM]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr s3, [x19, #E_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    LITS s3, 0x3dcccccd
    fcvt d3, s3
    fsub d1, d1, d3
    stp d0, d1, [x21, #HA_POS]
    str d2, [x21, #HA_POS+16]
    ldp d3, d4, [sp, #TI_POS]
    ldr d5, [sp, #TI_POS+16]
    ldr d6, [sp, #TI_BOX+8]
    ldr d7, [sp, #TI_BOX+32]
    fsub d6, d7, d6
    fmov d7, #3.0
    fdiv d6, d6, d7
    fadd d4, d4, d6
    fsub d4, d4, d1
    fsub d3, d3, d0
    fsub d5, d5, d2
    fmul d6, d3, d3
    fmul d7, d5, d5
    fadd d6, d6, d7
    fsqrt d6, d6
    LITS s7, 0x3e4ccccd
    fcvt d7, s7
    fmul d6, d6, d7
    fadd d4, d4, d6
    stp d3, d4, [x21, #HA_DIR]
    str d5, [x21, #HA_DIR+16]
    ldr x9, [x19, #EN_LEVEL]
    ldr w10, [x9, #LVL_DIFFICULTY]
    mov w11, #14
    sub w11, w11, w10, lsl #2
    scvtf s1, w11
    LITS s0, 0x3fcccccd
    stp s0, s1, [x21, #HA_SPEED]
    fcvt d0, s8
    fadd d0, d0, d0
    scvtf d1, w10
    DC d2, k011
    fmul d1, d1, d2
    stp d0, d1, [x21, #HA_BASE]
    ADR x9, _hostile_arrow
    ldr x9, [x9]
    cbz x9, 1f
    mov x0, x19
    mov x1, x21
    blr x9
1:  add x0, x19, #EN_RNG
    bl _lr_float
    LITS s1, 0x3ecccccd
    LITS s2, 0x3f4ccccd
    fmul s0, s0, s1
    fadd s0, s0, s2
    fmov s3, #1.0
    fdiv s4, s3, s0
    IL w1, IL_SBOW
    tbnz w1, #31, 9f
    ldr w9, [x19, #E_PF]
    tbnz w9, #15, 9f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_sound
9:  LEAVE

; ev_tick(EN*), lu_tick(EN*): the whole tick of the two
lu_tick:
    ENTER
    ADR x20, lu_spec
    IL w21, IL_SLAMB
    b 1f
ev_tick:
    ENTER
    ADR x20, ev_spec
    IL w21, IL_SEAMB
1:  mov x19, x0
    ALIVE x19
    b.eq 2f
    mov x1, #0
    bl _ent_living_tick
    LEAVE
2:  bl il_begin
    mov x1, x20
    bl il_mind
    mov w0, w21
    mov w1, #80
    bl il_ambient
    bl ev_sparks
    ADR x1, ev_step
    ldr x9, [x19, #EN_AI]
    cmp x9, #0
    csel x1, x1, xzr, ne
    mov x0, x19
    bl _ent_living_tick
    ldr w9, [x19, #EV_SPELL]            ; getArmPose
    mov w10, #2
    cbnz w9, 3f
    ldr w9, [x19, #EN_TYPE]
    IL w10, IL_ET+12
    cmp w9, w10
    b.ne 21f
    mov x0, x19
    bl _raid_cheers
    cmp w0, #0
    mov w10, #6
    csel w10, w10, wzr, ne
    b 3f
21: ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_AGGRESSIVE
    mov w10, #3
    csel w10, w10, wzr, ne
3:  str w10, [x19, #EN_DATA0+4]
9:  LEAVE
; ev_step(EN*): the AI, then SpellcasterIllager.customServerAiStep
ev_step:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _ai_step
    ldr x0, [sp, #16]
    ldr w9, [x0, #EV_CAST]
    cmp w9, #0
    b.le 1f
    sub w9, w9, #1
    str w9, [x0, #EV_CAST]
1:  ldp x29, x30, [sp], #32
    ret
; ev_sparks(x19): the two swirls at its hands while it casts
ev_sparks:
    ENTER PO_SIZE
    ldr w20, [x19, #EV_SPELL]
    cbz w20, 9f
    cmp w20, #5
    b.hi 9f
    IL w21, IL_PEFFECT
    tbnz w21, #31, 9f
    stp xzr, xzr, [sp]
    ADR x9, ev_colors
    sub w10, w20, #1
    mov w11, #12
    umaddl x9, w10, w11, x9
    ldp s0, s1, [x9]
    ldr s2, [x9, #8]
    fmov s3, #1.0
    stp s0, s1, [sp]
    stp s2, s3, [sp, #8]
    ldr w9, [x19, #EN_AGE]
    add w9, w9, #1
    scvtf s0, w9
    LITS s1, 0x3f2a8c15                 ; 0.6662
    fmul s0, s0, s1
    fcvt d0, s0
    bl _jm_cos
    fmov s1, #0.25
    fmul s9, s0, s1
    ldr s0, [x19, #EN_BODYYAW]
    LITS s1, 0x3c8efa35
    fmul s0, s0, s1
    fadd s8, s0, s9
    fcvt d0, s8
    bl _jm_cos
    fcvt d9, s0
    fcvt d0, s8
    bl _jm_sin
    fcvt d10, s0
    DC d11, k06
    fmul d9, d9, d11
    fmul d10, d10, d11
    mov w22, #2
1:  ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    DC d3, k18
    fadd d0, d0, d9
    fadd d1, d1, d3
    fadd d2, d2, d10
    movi d3, #0
    movi d4, #0
    movi d5, #0
    mov w0, w21
    mov x1, sp
    bl _pt_add
    fneg d9, d9
    fneg d10, d10
    subs w22, w22, #1
    b.ne 1b
9:  LEAVE

; ================================================================ the vex (vex.rs)
GOALDEF _gl_vex_charge, GF_MOVE | GF_EVERY, Lvc_use, Lvc_cont, Lvc_start, Lvc_stop, Lvc_tick
GOALDEF _gl_vex_roam, GF_MOVE, Lvr_use, Lvr_no, Lvr_start, 0, 0
GOALDEF _gl_vex_owner, GF_TARGET, Lvo_use, Lvo_cont, Lvo_start, 0, 0
.section __DATA,__const
.p2align 3
vx_goals:
    GOAL 0, _gl_float
    GOAL 4, _gl_vex_charge
    GOAL 8, _gl_vex_roam
    GOAL 9, _gl_look_player, ev_look
    GOAL 10, _gl_look_player, rv_lookmob
    GOALS_END
vx_targets:
    GOAL 1, _gl_hurt_by, vx_hurtby
    GOAL 2, _gl_vex_owner
    GOAL 3, _gl_nearest, rv_player
    GOALS_END
vx_hurtby:  .quad 1, il_traiders, 0, 0
vx_spec: SPEC1 vx_goals, vx_targets, MV_NONE, vx_move
.text
.p2align 2
; what it aimed at when its last tick ended, in AI_USER
.set VU_X, AI_USER                      ; f64
.set VU_Z, AI_USER+8
.set VU_HAS, AI_USER+16                 ; u32

.macro CHARGES on                       ; x19: DF_CHARGED of entmodel.s
    ldr w9, [x19, #EN_DATA0+36]
    bfi w9, \on, #4, #1
    str w9, [x19, #EN_DATA0+36]
.endm
Lvc_use:
    GBEGIN TI_SIZE
    mov x0, sp
    bl il_foe
    cbz x0, 8f
    ldr w9, [x20, #AI_MOP]
    cmp w9, #MOP_MOVE
    b.eq 8f
    RBOUND 4
    cbnz w0, 8f
    add x0, sp, #TI_POS
    bl il_dist2
    fmov d1, #4.0
    fcmp d0, d1
    cset w0, gt
    LEAVE
8:  mov w0, #0
    LEAVE
Lvc_cont:
    GBEGIN TI_SIZE
    ldr w9, [x20, #AI_MOP]
    cmp w9, #MOP_MOVE
    b.ne 8f
    ldr w9, [x19, #EN_DATA0+36]
    tbz w9, #4, 8f
    mov x0, sp
    bl il_foe
    cmp x0, #0
    cset w0, ne
    LEAVE
8:  mov w0, #0
    LEAVE
Lvc_start:
    GBEGIN TI_SIZE
    mov x0, sp
    bl il_foe
    cbz x0, 1f
    bl vx_at
1:  mov w10, #1
    CHARGES w10
    IL w1, IL_SCHARGE
    bl il_say
    LEAVE
Lvc_stop:
    ldr w9, [x0, #EN_DATA0+36]
    and w9, w9, #~16
    str w9, [x0, #EN_DATA0+36]
    ret
Lvc_tick:
    GBEGIN TI_SIZE
    mov x0, x19
    bl _ai_target
    cbz x0, 9f
    mov x23, x0
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    BOXOF x19
    ldp d16, d17, [sp, #TI_BOX]
    ldp d18, d19, [sp, #TI_BOX+16]
    ldp d20, d21, [sp, #TI_BOX+32]
    fcmp d0, d19
    fccmp d1, d20, #0, mi
    fccmp d2, d21, #0, mi
    b.pl 1f
    fcmp d3, d16
    fccmp d4, d17, #4, gt
    fccmp d5, d18, #4, gt
    b.le 1f
    mov x0, x23
    bl il_hit
    CHARGES wzr
    LEAVE
1:  add x0, sp, #TI_POS
    bl il_dist2
    fmov d1, #9.0
    fcmp d0, d1
    b.pl 9f
    bl vx_at
9:  LEAVE
; vx_at(x19, the caller's sp: TI): towards its eyes
vx_at:
    ldr d0, [sp, #TI_POS]
    ldr d1, [sp, #TI_EYEY]
    ldr d2, [sp, #TI_POS+16]
    fmov d3, #1.0
    mov x0, x19
    b _ai_want

Lvr_use:
    GBEGIN
    ldr w9, [x20, #AI_MOP]
    cmp w9, #MOP_MOVE
    b.eq Lvr_none
    RBOUND 4
    cmp w0, #0
    cset w0, eq
    LEAVE
Lvr_none:
    mov w0, #0
    LEAVE
Lvr_no:
    mov w0, #0
    ret
Lvr_start:
    GBEGIN
    add x16, x19, #VX_BOUND
    ldp w9, w24, [x16]
    add x16, x19, #VX_BOUND+8
    ldp w25, w26, [x16]
    cbnz w9, 1f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w24, d0
    fcvtms w25, d1
    fcvtms w26, d2
1:  mov w23, #3
2:  RBOUND 15
    add w27, w24, w0
    sub w27, w27, #7
    RBOUND 11
    add w28, w25, w0
    sub w28, w28, #5
    RBOUND 15
    add w22, w26, w0
    sub w22, w22, #7
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w27
    mov w2, w28
    mov w3, w22
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tst w9, #SF_AIR
    b.ne 3f
    subs w23, w23, #1
    b.ne 2b
    LEAVE
3:  fmov d3, #0.5
    scvtf d8, w27
    scvtf d9, w28
    scvtf d10, w22
    fadd d8, d8, d3
    fadd d9, d9, d3
    fadd d10, d10, d3
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    fmov d3, #0.25
    mov x0, x19
    bl _ai_want
    mov x0, x19
    bl _ai_target
    cbnz x0, 9f
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    MOV32 w9, 0x43340000                ; 180
    fmov s3, w9
    fmov s4, #20.0
    mov x0, x19
    bl _ai_look_speed
9:  LEAVE

; vx_theirs(x19) -> x0 the target of its owner, one it may copy, or 0
vx_theirs:
    ENTER TI_SIZE
    bl vx_owner
    cbz x0, 9f
    ldr x9, [x0, #EN_AI]
    cbz x9, 8f
    bl _ai_target
    cmp x0, x19
    b.eq 8f
    mov x20, x0
    mov x1, sp
    bl _ai_info
    cbz w0, 8f
    ldr w9, [sp, #TI_FLAGS]
    mov w10, #TIF_ALIVE | TIF_SPECTATOR | TIF_HIDDEN
    and w9, w9, w10
    cmp w9, #TIF_ALIVE
    csel x0, x20, xzr, eq
    LEAVE
8:  mov x0, #0
9:  LEAVE
; vx_owner(x19) -> x0 EN* or 0: by its number, or, after loading, by its UUID
vx_owner:
    add x0, x19, #VX_OWNER
; il_owner(x0 -> {i32 id, .., u64 uuid[2] at VX_UUID-VX_OWNER}, x19): the same for fangs
il_owner:
    ldr w9, [x0]
    cbz w9, 1f
    mov w0, w9
    b _ent_by_id
1:  ldp x9, x10, [x0, #VX_UUID-VX_OWNER]
    orr x11, x9, x10
    cbz x11, 8f
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, xzr, [sp, #16]
    stp x9, x10, [sp, #32]
    ldr x0, [x19, #EN_LEVEL]
    ADR x1, 5f
    add x2, sp, #24
    bl _ent_each
    ldp x9, x0, [sp, #16]
    cbz x0, 2f
    ldr w10, [x0, #EN_ID]
    str w10, [x9]
2:  ldp x29, x30, [sp], #48
    ret
5:  ldp x9, x10, [x0, #EN_UUID]
    ldp x11, x12, [x1, #8]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.ne 6f
    str x0, [x1]
6:  ret
8:  mov x0, #0
    ret
Lvo_use:
    GBEGIN
    bl vx_theirs
    cmp x0, #0
    cset w0, ne
    LEAVE
Lvo_cont:
    GBEGIN TI_SIZE
    mov x0, sp
    bl il_foe
    cmp x0, #0
    cset w0, ne
    LEAVE
Lvo_start:
    GBEGIN
    bl vx_theirs
    mov x1, x0
    mov x0, x19
    bl _ai_set_target
    LEAVE

; vx_move(EN*, AI*): VexMoveControl
vx_move:
    ldr w9, [x1, #AI_MOP]
    cmp w9, #MOP_MOVE
    b.eq 1f
    ret
1:  ENTER
    mov x19, x0
    mov x20, x1
    ldp d8, d9, [x20, #AI_MW]
    ldr d10, [x20, #AI_MW+16]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fsub d8, d8, d0
    fsub d9, d9, d1
    fsub d10, d10, d2
    fmul d3, d8, d8
    fmul d4, d9, d9
    fmul d5, d10, d10
    fadd d3, d3, d4
    fadd d3, d3, d5
    fsqrt d11, d3
    BOXOF x19
    fsub d0, d3, d0
    fsub d1, d4, d1
    fsub d2, d5, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fmov d1, #3.0
    fdiv d0, d0, d1
    ldp d12, d13, [x19, #EN_VEL]
    ldr d14, [x19, #EN_VEL+16]
    fcmp d11, d0
    b.pl 2f
    str wzr, [x20, #AI_MOP]             ; there: MOP_WAIT
    fmov d0, #0.5
    fmul d12, d12, d0
    fmul d13, d13, d0
    fmul d14, d14, d0
    stp d12, d13, [x19, #EN_VEL]
    str d14, [x19, #EN_VEL+16]
    LEAVE
2:  ldr d0, [x20, #AI_MSPD]
    DC d1, k005
    fmul d0, d0, d1
    fdiv d0, d0, d11
    fmul d8, d8, d0
    fmul d9, d9, d0
    fmul d10, d10, d0
    fadd d12, d12, d8
    fadd d13, d13, d9
    fadd d14, d14, d10
    stp d12, d13, [x19, #EN_VEL]
    str d14, [x19, #EN_VEL+16]
    fmov d0, d12
    fmov d1, d14
    ldr w9, [x20, #VU_HAS]
    cbz w9, 3f
    mov x0, x19
    bl _ai_target
    fmov d0, d12
    fmov d1, d14
    cbz x0, 3f
    ldr d0, [x20, #VU_X]
    ldr d1, [x20, #VU_Z]
    ldr d2, [x19, #EN_POS]
    ldr d3, [x19, #EN_POS+16]
    fsub d0, d0, d2
    fsub d1, d1, d3
3:  bl _atan2
    fcvt s0, d0
    MOV32 w9, 0x42652ee1
    fmov s1, w9
    fnmul s0, s0, s1
    str s0, [x19, #EN_YAW]
    str s0, [x19, #EN_BODYYAW]
    LEAVE

; vx_travel(EN*): straight through everything. Gravity pulls until its first tick is over
vx_travel:
    ENTER
    mov x19, x0
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp d8, d9, [x19, #EN_VEL]
    ldr d10, [x19, #EN_VEL+16]
    fadd d0, d0, d8
    fadd d1, d1, d9
    fadd d2, d2, d10
    stp d0, d1, [x19, #EN_POS]
    str d2, [x19, #EN_POS+16]
    ldr w9, [x19, #EN_FLAGS]
    and w9, w9, #~(EF2_GROUND | EF2_HCOLLIDE | EF2_VCOLLIDE)
    str w9, [x19, #EN_FLAGS]
    bl _ent_moved
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #(EF2_INWATER | EF2_INLAVA)
    b.ne 3f
    ADR x9, _ent_g
    ldr w1, [x9, #G_XLEVIT]
    mov x0, x19
    bl _ent_effect
    tbnz w0, #31, 2f
    add w0, w0, #1
    scvtf d0, w0
    DC d1, k005
    fmul d0, d1, d0
    fsub d0, d0, d9
    DC d1, k02
    fmul d0, d0, d1
    fadd d9, d9, d0
    b 3f
2:  mov x0, x19
    bl _ent_gravity
    fsub d9, d9, d0
3:  DC d0, k091
    DC d1, k098
    fmul d8, d8, d0
    fmul d9, d9, d1
    fmul d10, d10, d0
    stp d8, d9, [x19, #EN_VEL]
    str d10, [x19, #EN_VEL+16]
    LEAVE

vx_tick:
    ENTER TI_SIZE
    mov x19, x0
    ldr w9, [x19, #E_PF]
    orr w9, w9, #PF_NOPHYS
    str w9, [x19, #E_PF]
    ADR x9, vx_travel
    str x9, [x19, #E_TRAVEL]
    ALIVE x19
    b.eq 1f
    mov x0, x19
    mov x1, #0
    bl _ent_living_tick
    b 8f
1:  bl il_begin
    ADR x1, vx_spec
    bl il_mind
    IL w0, IL_SVAMB
    mov w1, #80
    bl il_ambient
    mov x0, x19
    mov x1, #0
    bl _ent_living_tick
    ALIVE x19
    b.ne 8f
    ldr x20, [x19, #EN_AI]
    cbz x20, 3f
    mov x0, x19                         ; what the next tick turns to
    bl _ai_target
    mov x1, sp
    bl _ai_info
    str w0, [x20, #VU_HAS]
    cbz w0, 3f
    ldr d0, [sp, #TI_POS]
    ldr d1, [sp, #TI_POS+16]
    str d0, [x20, #VU_X]
    str d1, [x20, #VU_Z]
3:  ldr w9, [x19, #VX_LIFE]
    cmp w9, #0
    b.le 8f
    sub w9, w9, #1
    cbnz w9, 4f
    mov w9, #20                         ; its time is over: one a second
    str w9, [x19, #VX_LIFE]
    mov x0, x19
    IL w1, IL_DSTARVE
    fmov s0, #1.0
    mov x2, #0
    bl _ent_hurt
    b 8f
4:  str w9, [x19, #VX_LIFE]
8:  ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_NOGRAV
    str w9, [x19, #EN_FLAGS]
9:  LEAVE

; ================================================================ evoker fangs (game/mobs/fangs.rs)
fg_hurt:                                ; nothing hurts them
    mov w0, #0
    ret
fg_tick:
    ENTER
    mov x19, x0
    bl _ent_prev
    ldr w9, [x19, #FG_BORN]
    cbnz w9, 1f
    mov w9, #1
    str w9, [x19, #FG_BORN]
    mov w9, #22
    str w9, [x19, #EN_DATA0]            ; ticks left, as the model reads it
1:  ldr w9, [x19, #FG_WARM]
    sub w9, w9, #1
    str w9, [x19, #FG_WARM]
    tbz w9, #31, 9f
    cmn w9, #8
    b.ne 2f
    bl fg_bite
2:  ldr w9, [x19, #EN_DATA0+36]         ; DF_A: they have come up
    tbnz w9, #13, 3f
    orr w9, w9, #1<<13
    str w9, [x19, #EN_DATA0+36]
    add x0, x19, #EN_RNG
    bl _lr_float
    LITS s1, 0x3e4ccccd
    LITS s2, 0x3f59999a
    fmul s0, s0, s1
    fadd s4, s0, s2
    fmov s3, #1.0
    IL w1, IL_SBITES
    tbnz w1, #31, 3f
    ldr w9, [x19, #E_PF]
    tbnz w9, #15, 3f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_sound
3:  ldr w9, [x19, #EN_DATA0]
    sub w9, w9, #1
    str w9, [x19, #EN_DATA0]
    tbnz w9, #31, 8f
    cmp w9, #14
    b.ne 9f
    bl fg_crits
    LEAVE
8:  mov x0, x19
    bl _ent_remove
9:  LEAVE
; fg_crits(x19): fang_crit, twelve times
fg_crits:
    ENTER
    IL w20, IL_PCRIT
    tbnz w20, #31, 9f
    mov w21, #12
1:  bl 5f
    fmov d1, #0.25
    fmul d8, d0, d1
    bl 6f
    fmov d9, d0
    bl 5f
    fmov d1, #0.25
    fmul d10, d0, d1
    bl 5f
    DC d1, k03
    fmul d11, d0, d1
    bl 6f
    DC d1, k03
    fmul d12, d0, d1
    fadd d12, d1, d12
    bl 5f
    DC d1, k03
    fmul d5, d0, d1
    fmov d4, d12
    fmov d3, d11
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fadd d0, d0, d8
    DC d6, k005
    fadd d1, d1, d6
    fadd d1, d1, d9
    fmov d6, #1.0
    fadd d1, d1, d6
    fadd d2, d2, d10
    mov w0, w20
    mov x1, #0
    bl _pt_add
    subs w21, w21, #1
    b.ne 1b
9:  LEAVE
5:  stp x29, x30, [sp, #-16]!           ; -1 to 1
    bl 6f
    fadd d0, d0, d0
    fmov d1, #1.0
    fsub d0, d0, d1
    ldp x29, x30, [sp], #16
    ret
6:  add x0, x19, #EN_RNG
    b _lr_double

; fg_bite(x19): 6 to everything that stands in them, but not to their evoker and its friends
.set FB_LIST, 48
.set FB_SIZE, FB_LIST+8*NEAR
fg_bite:
    ENTER FB_SIZE
    add x0, x19, #FG_OWNER
    bl il_owner
    mov x20, x0                         ; whose friends are spared, as long as it is there
    mov x21, x0                         ; who gets the blame, as long as it lives
    IL w22, IL_DMAGIC
    cbz x0, 1f
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_ALIVE
    csel x21, x21, xzr, ne
    IL w9, IL_DINDIRECT
    csel w22, w9, w22, ne
1:  BOXOF x19
    DC d6, k02
    fsub d0, d0, d6
    fsub d2, d2, d6
    fadd d3, d3, d6
    fadd d5, d5, d6
    STBOX sp
    ADR x23, _ai_player
    ldr w9, [x23, #PV_FLAGS]
    tbz w9, #0, 2f                      ; TIF_ALIVE, TIF_PRESENT
    tbz w9, #8, 2f
    ldr x9, [x23, #PV_LEVEL]
    ldr x10, [x19, #EN_LEVEL]
    cmp x9, x10
    b.ne 2f
    ldp d16, d17, [x23, #PV_BOX]
    ldp d18, d19, [x23, #PV_BOX+16]
    ldp d20, d21, [x23, #PV_BOX+32]
    fcmp d0, d19
    fccmp d1, d20, #0, mi
    fccmp d2, d21, #0, mi
    b.pl 2f
    fcmp d3, d16
    fccmp d4, d17, #4, gt
    fccmp d5, d18, #4, gt
    b.le 2f
    ADR x9, _hostile_vt
    ldr x0, [x9]
    cbz x0, 2f
    mov w1, w22
    fmov s0, #6.0
    mov x2, x21
    bl _vit_hurt
2:  ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    add x2, sp, #FB_LIST
    mov w3, #NEAR
    bl _ent_in_box
    mov w24, w0
    add x25, sp, #FB_LIST
3:  cbz w24, 9f
    sub w24, w24, #1
    ldr x23, [x25], #8
    ALIVE x23
    b.ne 3b
    cmp x23, x20
    b.eq 3b
    ldr w10, [x23, #EN_TYPE]
    IL x9, IL_ETS                       ; living things
    add x9, x9, x10, lsl #6
    ldr s0, [x9, #ET_HEALTH]
    fcmp s0, #0.0
    b.le 3b
    cbz x20, 5f
    mov x0, x23
    bl il_illager
    cbnz w0, 3b
    IL w9, IL_ETVEX
    cmp w10, w9
    b.ne 5f
    mov x26, x19                        ; a vex of this evoker or of another illager
    mov x19, x23
    bl vx_owner
    mov x19, x26
    cbz x0, 5f
    cmp x0, x20
    b.eq 3b
    bl il_illager
    cbnz w0, 3b
5:  mov x0, x23
    mov w1, w22
    fmov s0, #6.0
    mov x2, x21
    bl _ent_hurt
    b 3b
9:  LEAVE
; il_illager(EN*) -> w0 1: one of the four of #minecraft:illager. Leaf, keeps w10
il_illager:
    ldr w9, [x0, #EN_TYPE]
    ADR x11, il+IL_ET+4
    ldp w12, w13, [x11]
    ldp w14, w15, [x11, #8]
    cmp w9, w12
    ccmp w9, w13, #4, ne
    ccmp w9, w14, #4, ne
    ccmp w9, w15, #4, ne
    cset w0, eq
    ret

; ================================================================ saving, experience
.macro INT name, off
    mov x0, sp
    mov x1, x20
    CSTR x2, "\name"
    bl _nbtr_get
    mov x9, #0
    cbz w0, 81f
    mov x0, sp
    bl _nbtr_int
    mov x9, x0
81: str w9, [x19, #\off]
.endm
.macro WINT name, off
    mov x0, x20
    CSTR x1, "\name"
    ldrsw x2, [x19, #\off]
    bl _nbtw_int
.endm
; the family of x0 in w9: 0 ravager, 1 evoker or illusioner, 2 another
.macro FAMILY
    ldr w10, [x0, #EN_TYPE]
    mov w9, #0
    IL w11, IL_ET
    cmp w10, w11
    b.eq 80f
    mov w9, #1
    IL w11, IL_ET+12
    cmp w10, w11
    b.eq 80f
    IL w11, IL_ET+16
    cmp w10, w11
    cinc w9, w9, ne
80:
.endm
FN _ill_nbt_read
    FAMILY
    cmp w9, #2
    b.lo 1f
    ret
1:  ENTER NV_SIZE
    mov x19, x0
    mov x20, x1
    cbnz w9, 2f
    INT "AttackTick", IV_BITE
    INT "StunTick", IV_STUN
    INT "RoarTick", IV_ROAR
    LEAVE
2:  INT "SpellTicks", EV_CAST
    LEAVE
FN _ill_nbt_write
    FAMILY
    cmp w9, #2
    b.lo 1f
    ret
1:  ENTER
    mov x19, x0
    mov x20, x1
    cbnz w9, 2f
    WINT "AttackTick", IV_BITE
    WINT "StunTick", IV_STUN
    WINT "RoarTick", IV_ROAR
    LEAVE
2:  WINT "SpellTicks", EV_CAST
    LEAVE
vx_read:                                ; (EN*, const NV*)
    ENTER NV_SIZE
    mov x19, x0
    mov x20, x1
    INT "life_ticks", VX_LIFE
    mov x0, sp
    mov x1, x20
    CSTR x2, "bound_pos"
    bl _nbtr_get
    cbz w0, 1f
    ldr w9, [sp, #NV_TYPE]
    ldr w10, [sp, #NV_COUNT]
    cmp w9, #TAG_INTS
    ccmp w10, #3, #0, eq
    b.ne 1f
    ldr x9, [sp, #NV_PTR]
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    rev w10, w10
    rev w11, w11
    rev w12, w12
    mov w9, #1
    add x16, x19, #VX_BOUND
    stp w9, w10, [x16]
    add x16, x19, #VX_BOUND+8
    stp w11, w12, [x16]
1:  mov x0, x20
    CSTR x1, "owner"
    add x2, x19, #VX_UUID
    bl _entsave_get_uuid
    LEAVE
vx_write:                               ; (EN*, NW*)
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w9, [x19, #VX_BOUND]
    cbz w9, 1f
    mov x0, x20
    CSTR x1, "bound_pos"
    add x2, x19, #VX_BOUND+4
    mov w3, #3
    bl _nbtw_ints
1:  ldr w9, [x19, #VX_LIFE]
    cmp w9, #0
    b.le 2f
    WINT "life_ticks", VX_LIFE
2:  CSTR x1, "owner"
    b il_put_owner
fg_read:
    ENTER NV_SIZE
    mov x19, x0
    mov x20, x1
    INT "Warmup", FG_WARM
    mov x0, x20
    CSTR x1, "Owner"
    add x2, x19, #FG_UUID
    bl _entsave_get_uuid
    LEAVE
fg_write:
    ENTER
    mov x19, x0
    mov x20, x1
    WINT "Warmup", FG_WARM
    CSTR x1, "Owner"
il_put_owner:                           ; the end of an ENTER: x1 the key
    add x16, x19, #VX_UUID
    ldp x9, x10, [x16]
    orr x9, x9, x10
    cbz x9, 1f
    mov x0, x20
    add x2, x19, #VX_UUID
    bl _entsave_put_uuid
1:  LEAVE

; AO_XP(EN*) -> w0 its experience: hostile.s counts only its own. drops.rs base_experience. alive.s asks for it when it is due, and
; drops it or gives it to a sculk catalyst
il_xp:
    ENTER
    mov x19, x0
    ldr w10, [x19, #EN_TYPE]
    mov w21, #20
    IL w9, IL_ET
    cmp w9, w10
    b.eq 3f
    mov w21, #10
    IL w9, IL_ET+12
    cmp w9, w10
    b.eq 3f
    mov w21, #3
    IL w9, IL_ETVEX
    cmp w9, w10
    b.eq 3f
    mov w21, #5                         ; illusioner and giant
3:  mov w22, #0                         ; 1 to 3 more for each thing it wore or held that could have fallen
    add x23, x19, #EN_EQUIP
4:  ldp w9, w10, [x23], #SK_SIZE
    cmp w9, #0
    ccmp w10, #0, #4, ne
    b.le 5f
    mov x0, x19
    mov w1, w22
    bl _gear_chance
    fmov s1, #1.0
    fcmp s0, s1
    b.hi 5f
    add x0, x19, #EN_RNG
    mov w1, #3
    bl _lr_bound
    add w21, w21, w0
    add w21, w21, #1
5:  add w22, w22, #1
    cmp w22, #6
    b.lo 4b
    mov w0, w21
    LEAVE
.section __DATA,__data
.p2align 3
il_ops:                                     ; AO_* of animal_land_ops.s: the experience, and that it is a captain
    .space AO_XP
    .quad il_xp, il_loot
    .space AO_SIZE-AO_LOOT-8
.text
; AO_LOOT(EN*, LE*, w2 0 = only the attacker): raiders.s marks a captain that no raid knows, for its ominous bottle
il_loot:
    cbz w2, 9f
    ldr w9, [x0, #EN_DATA0+8]
    tbz w9, #6, 9f                          ; HDF_LEADER
    ldr w9, [x1, #LT_FLAGS]
    orr w9, w9, #LEF_CAPTAIN
    str w9, [x1, #LT_FLAGS]
9:  ret

; ================================================================ the giant (ai.rs Family::Inert): no goals at all
.section __DATA,__const
.p2align 3
gi_none: GOALS_END
gi_spec: SPEC1 gi_none, gi_none, MV_GROUND, 0
.text
gi_tick:
    ENTER
    mov x19, x0
    mov x1, #0
    ALIVE x19
    b.ne 1f
    bl il_begin
    ADR x1, gi_spec
    bl il_mind
    mov x1, #0                          ; with a mind the shared tick runs _ai_step
1:  mov x0, x19
    bl _ent_living_tick
    LEAVE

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
in_ids:
    LOOKED _ent_find, IL_ET, "ravager"
    LOOKED _ent_find, IL_ET+4, "pillager"
    LOOKED _ent_find, IL_ET+8, "vindicator"
    LOOKED _ent_find, IL_ET+12, "evoker"
    LOOKED _ent_find, IL_ET+16, "illusioner"
    LOOKED _ent_find, IL_ETSTAND, "armor_stand"
    LOOKED _ent_find, IL_ETVEX, "vex"
    LOOKED _ent_find, IL_ETFANGS, "evoker_fangs"
    LOOKED _ent_find, IL_ETSHEEP, "sheep"
    LOOKED _ent_find, IL_ETGIANT, "giant"
    LOOKED _item_find, IL_ISWORD, "iron_sword"
    LOOKED _item_find, IL_IBOW, "bow"
    LOOKED _snd_find, IL_SEAMB, "entity.evoker.ambient"
    LOOKED _snd_find, IL_SLAMB, "entity.illusioner.ambient"
    LOOKED _snd_find, IL_SVAMB, "entity.vex.ambient"
    LOOKED _snd_find, IL_SVEXES, "entity.evoker.prepare_summon"
    LOOKED _snd_find, IL_SFANGS, "entity.evoker.prepare_attack"
    LOOKED _snd_find, IL_SWOLOLO, "entity.evoker.prepare_wololo"
    LOOKED _snd_find, IL_SCAST, "entity.evoker.cast_spell"
    LOOKED _snd_find, IL_SMIRROR, "entity.illusioner.prepare_mirror"
    LOOKED _snd_find, IL_SBLIND, "entity.illusioner.prepare_blindness"
    LOOKED _snd_find, IL_SLUCAST, "entity.illusioner.cast_spell"
    LOOKED _snd_find, IL_SCHARGE, "entity.vex.charge"
    LOOKED _snd_find, IL_SBITES, "entity.evoker_fangs.attack"
    LOOKED _snd_find, IL_SBOW, "entity.skeleton.shoot"
    LOOKED _snd_find, IL_SAMB, "entity.ravager.ambient"
    LOOKED _snd_find, IL_SBITE, "entity.ravager.attack"
    LOOKED _snd_find, IL_SSTUN, "entity.ravager.stunned"
    LOOKED _snd_find, IL_SROAR, "entity.ravager.roar"
    .quad 0
in_vill:    NAMES villager, wandering_trader
in_golem:   NAMES iron_golem
in_raiders: NAMES pillager, vindicator, evoker, illusioner, witch, ravager
in_friends: NAMES pillager, vindicator, evoker, illusioner, witch, ravager, vex
in_creaking: NAMES creaking
.text
FN _ill_init
    ENTER
    ADR x28, il
    ldr w9, [x28, #IL_READY]
    cbnz w9, 5f
    ADR x19, in_ids
1:  ldp x20, x21, [x19], #16
    cbz x20, 2f
    ldr x0, [x19], #8
    blr x20
    str w0, [x28, x21]
    b 1b
2:  ADR x0, il_tvill
    ADR x1, in_vill
    bl _ai_types
    ADR x0, il_tgolem
    ADR x1, in_golem
    bl _ai_types
    ADR x0, il_traiders
    ADR x1, in_raiders
    bl _ai_types
    ADR x0, il_tfriends
    ADR x1, in_friends
    bl _ai_types
    ADR x0, il_tcreaking
    ADR x1, in_creaking
    bl _ai_types
    .macro REG kind, name, off
        CSTR x0, "minecraft:\kind"
        CSTR x1, "minecraft:\name"
        bl _reg_find
        str w0, [x28, #\off]
    .endm
    REG mob_effect, blindness, IL_XBLIND
    REG damage_type, starve, IL_DSTARVE
    REG damage_type, magic, IL_DMAGIC
    REG damage_type, indirect_magic, IL_DINDIRECT
    CSTR x0, "minecraft:particle_type"
    CSTR x1, "minecraft:crit"
    bl _reg_find
    bl _pt_type
    str w0, [x28, #IL_PCRIT]
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:mob_attack"
    bl _reg_find
    str w0, [x28, #IL_DMOB]
    CSTR x0, "minecraft:particle_type"
    CSTR x1, "minecraft:poof"
    bl _reg_find
    bl _pt_type
    str w0, [x28, #IL_PPOOF]
    CSTR x0, "minecraft:particle_type"
    CSTR x1, "minecraft:entity_effect"
    bl _reg_find
    bl _pt_type
    str w0, [x28, #IL_PEFFECT]
    ADR x9, il_grey                     ; 0.49803922, 0.5137255, 0.57254905
    MOV32 w10, 0x3efefeff
    MOV32 w11, 0x3f038384
    stp w10, w11, [x9]
    MOV32 w10, 0x3f129293
    mov w11, #0x3f800000
    stp w10, w11, [x9, #8]
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    str x0, [x28, #IL_ETS]
    cbz x0, 9f
    ldr w0, [x28, #IL_ET]
    tbnz w0, #31, 9f
    .macro KIND off, tick, hurt, death
        ldr w0, [x28, #\off]
        ADR x1, \tick
        ADR x2, \hurt
        mov x3, #0
        .if \death
        ADR x3, il_death
        .endif
        bl _ent_register                ; -1 is above every type: nothing happens
    .endm
    KIND IL_ET, rv_tick, il_hurt, 1
    KIND IL_ET+12, ev_tick, il_hurt, 1
    KIND IL_ET+16, lu_tick, il_hurt, 1
    KIND IL_ETVEX, vx_tick, il_hurt, 1
    KIND IL_ETGIANT, gi_tick, il_hurt, 1
    ldr w20, [x28, #IL_ETGIANT]         ; it keeps Monster's own two sounds (ai.rs)
    tbnz w20, #31, 6f
    CSTR x0, "minecraft:entity.hostile.hurt"
    bl _snd_find
    mov w21, w0
    CSTR x0, "minecraft:entity.hostile.death"
    bl _snd_find
    ADR x9, _ent_g
    ldr x9, [x9, #G_TSND]
    add x9, x9, x20, lsl #3
    stp w21, w0, [x9]
6:
    KIND IL_ETFANGS, fg_tick, fg_hurt, 0
    CSTR x0, "vex"
    ADR x1, vx_read
    ADR x2, vx_write
    mov w3, #129                        ; ESF_HOSTILE | ESF_OWN: EN_EXTRA has VX_*, not attributes
    bl _entsave_register_named
    CSTR x0, "evoker_fangs"
    ADR x1, fg_read
    ADR x2, fg_write
    mov w3, #0
    bl _entsave_register_named
    mov w9, #1
    str w9, [x28, #IL_READY]
5:  ; whose experience il_xp knows. Without a pack's types there is nothing to set
.irp o, IL_ET, IL_ET+12, IL_ET+16, IL_ETVEX, IL_ETGIANT
    IL w0, \o
    ADR x1, il_ops
    bl _animal_ops_set
.endr
9:  ldr w9, [x28, #IL_READY]
    cbz w9, 10f
    ADR x9, _spawn_finalize_fn
    ldr x10, [x9]
    ADR x11, il_final_fn
    cmp x10, x11
    b.eq 10f
    ldr x12, [x28, #IL_OLDFIN]
    cbnz x12, 10f
    str x10, [x28, #IL_OLDFIN]
    str x11, [x9]
10: LEAVE

; without mobride.s nobody steers it
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                             ; see statweak.inc
.globl _ride_drive
.weak_definition _ride_drive
_ride_drive:
    ret
.text
