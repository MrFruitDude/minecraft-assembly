; The polar bear: defends its cubs, fights back, rears up before each blow. Ported from reference/horizon
; crates/horizon-client/src/mobs/polar_bear.rs, HurtByTarget::polar_bear of mobs/goals.rs and mobs/neutral_anger.rs.
.set LAND_DEFS_ONLY, 1
.include "../animal_land.s"

.set LX_END, LX_OWN             ; i64 anger_end_time: angry while it lies ahead
.set LX_WARN, LX_OWN+8          ; i32 ticks until it growls again
.set LXB_ATPLAYER, LXB_USER     ; the player is who it is angry at
.set LXB_LOOKUP, LXB_USER*2     ; angry_at was read from the file and is not found yet
.set LDF_STANDS, LDF_A

    LAND_ROW _land_polar_bear, "polar_bear", "", "entity.polar_bear.ambient", "entity.polar_bear.hurt", "entity.polar_bear.death", Lai_bear
    LAND_HOOKS new=Lids, finalize=Lfin, step=Lstep, ambient=Lambient, write=Lwrite, read=Lread
    LAND_NUM LSF_AGEABLE | LSF_ANIMAL, 120, 1.0, 0.7, 0.7, 0.34375

.section __DATA,__const
.p2align 3
Lai_bear:
    .quad Lg_bear, Lt_bear
    .long SPF_ANIMAL, NAV_GROUND, MV_GROUND, LK_DEFAULT
    .space SP_MALUS - SP_MP
    .quad Lm_bear
    .space SP_SIZE - SP_MALUS - 8
Lm_bear:
    LMALUS PT_NEARFIRE, 16.0
    LMALUS PT_FIRE, -1.0
    .long -1, 0
.p2align 3
Lg_bear:
    GOAL 0, _gl_float
    GOAL 1, _gl_bear_melee, Lp_melee
    GOAL 1, _gl_bear_panic, Lw_panic
    GOAL 4, _gl_follow_parent, Lp_follow
    GOAL 5, _gl_stroll, Lp_stroll
    GOAL 6, _gl_look_player, Lp_look
    GOAL 7, _gl_look_around
    GOALS_END
Lt_bear:
    GOAL 1, _gl_bear_hurt, Lp_hurt
    GOAL 2, _gl_nearest, Lp_guard
    GOAL 3, _gl_nearest, Lp_angry
    GOAL 4, _gl_nearest, Lp_foxes
    GOALS_END
Lp_melee: .double 1.25
    .long 1, 0, 0, 0                    ; follows what it does not see
    .quad Lstrike, 0
Lw_panic: .quad _gl_panic, Lp_panic, Lmaypanic, 0, 0
Lp_panic: .double 2.0
    .quad 0
Lp_follow: .double 1.25
    .quad 0, 0, 0, 0
Lp_stroll: .double 1.0
    .space 40
Lp_look: .float 6.0, 0
    .long 0, 0
    .quad 0
Lp_hurt: .quad 0, 0, 0, 0
Lp_call: .quad 1, 0, 0, Ladult          ; a cub calls the grown ones
Lp_guard: .long GNTF_SEE | GNTF_PLAYER, 20
    .quad 0, 0, Lgrown, Lcubnear, 0
    .double 0.5
    .quad 0
Lp_angry: .long GNTF_SEE | GNTF_PLAYER, 0
    .quad 0, 0, 0, Latplayer, 0, 0, 0
Lp_foxes: .long GNTF_SEE | GNTF_MOBS, 10
    .quad Ltl_fox, 0, 0, Lgrown, 0, 0, 0
    LNAMES Lnn_fox, fox
    LWRAP _gl_bear_panic, GF_MOVE
.zerofill __DATA,__bss,Ltl_fox,8,2
.data
.p2align 2
Lready: .long 0
Lt_env: .long -1                        ; damage tag
Ls_warn: .long -1                       ; sounds
Ls_cub: .long -1
.text

; ids, once, with the first bear
Lids:
    LDG w9, Lready
    cbz w9, 1f
    ret
1:  ENTER
    mov w9, #1
    ADR x10, Lready
    str w9, [x10]
    LTAG Lt_env, 5, "minecraft:panic_environmental_causes"
    LFIND Ls_warn, _snd_find, "minecraft:entity.polar_bear.warning"
    LFIND Ls_cub, _snd_find, "minecraft:entity.polar_bear.ambient_baby"
    LTYPES Ltl_fox, Lnn_fox
    LEAVE

; fin(EN*, LVL*, w2 reason, x3 PG*): the third and later ones of a pack are always cubs
Lfin:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    str x3, [sp, #32]
    mov x0, x3
    mov w1, #1
    fmov s0, #1.0
    bl _land_fin_group
    ldp x0, x1, [sp, #16]
    ldr x3, [sp, #32]
    ldp x29, x30, [sp], #48
    b _land_fin_age

; ambient(EN*) -> w0. Leaf
Lambient:
    LROW x9, x0
    ldr w10, [x9, #LS_SND]
    ldr w9, [x0, #EN_FLAGS]
    LDG w0, Ls_cub
    tst w9, #EF2_BABY
    csel w0, w0, w10, ne
    ret

; ---------------------------------------------------------------- whom and when
; grown(EN*) -> w0. Leaf
Lgrown:
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_BABY
    cset w0, eq
    ret
; adult(EN*, EN *other) -> w0: whom a hurt cub calls. Leaf
Ladult:
    mov x0, x1
    b Lgrown
; atplayer(EN*) -> w0: angry, and at the player. Leaf
Latplayer:
    ldrh w9, [x0, #LX_BITS]
    tst w9, #LXB_ATPLAYER
    b.eq 1f
    add x9, x0, #LX_END
    ldr x9, [x9]
    ldr x10, [x0, #EN_LEVEL]
    ldr x10, [x10, #LVL_TIME]
    cmp x9, x10
    cset w0, gt
    ret
1:  mov w0, #0
    ret
; cubnear(EN*) -> w0: PolarBearAttackPlayersGoal.canUse: a cub within 8 blocks, 4 up and down
Lcubnear:
    ADR x1, Liscub
    fmov d0, #8.0
    fmov d1, #4.0
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _land_any
    cmp x0, #0
    cset w0, ne
    ldp x29, x30, [sp], #16
    ret
; iscub(EN*, EN *it) -> w0. Leaf
Liscub:
    ldr w9, [x0, #EN_TYPE]
    ldr w10, [x1, #EN_TYPE]
    cmp w9, w10
    ldr w9, [x1, #EN_FLAGS]
    ubfx w9, w9, #7, #1                 ; EF2_BABY
    csel w0, w9, wzr, eq
    ret
; maypanic(EN*) -> w0: a grown bear only flees what the world does to it
Lmaypanic:
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.ne 1f
    ldr x9, [x0, #EN_AI]
    ldr w1, [x9, #AI_LASTDMG]
    tbnz w1, #31, 2f
    LDG w0, Lt_env
    b _tag_has
1:  mov w0, #1
    ret
2:  mov w0, #0
    ret

; ---------------------------------------------------------------- goals
.macro INNER goal, off                  ; x9 = that function of another goal
    adrp x9, \goal@PAGE
    add x9, x9, \goal@PAGEOFF
    ldr x9, [x9, #\off]
.endm
.macro DOES name, goal, off
\name:
    INNER \goal, \off
    br x9
.endm
; PolarBearMeleeAttackGoal: the common one with a blow of its own; at the end it comes down
GOALDEF _gl_bear_melee, GF_MOVE | GF_LOOK | GF_EVERY, Lme_use, Lme_cont, Lme_start, Lme_stop, Lme_tick
    DOES Lme_use, _gl_melee, GL_USE
    DOES Lme_cont, _gl_melee, GL_CONT
    DOES Lme_start, _gl_melee, GL_START
    DOES Lme_tick, _gl_melee, GL_TICK
Lme_stop:
    ldr w9, [x0, #LD_FLAGS]
    and w9, w9, #~LDF_STANDS
    str w9, [x0, #LD_FLAGS]
    INNER _gl_melee, GL_STOP
    br x9

; PolarBearHurtByTargetGoal: a cub turns the grown ones on who hurt it and does not fight itself
GOALDEF _gl_bear_hurt, GF_TARGET, Lhu_use, Lhu_cont, Lhu_start, Lhu_stop, Lhu_tick
    DOES Lhu_use, _gl_hurt_by, GL_USE
    DOES Lhu_cont, _gl_hurt_by, GL_CONT
    DOES Lhu_stop, _gl_hurt_by, GL_STOP
    DOES Lhu_tick, _gl_hurt_by, GL_TICK
Lhu_start:
    INNER _gl_hurt_by, GL_START
    ldr w10, [x0, #EN_FLAGS]
    tst w10, #EF2_BABY
    b.ne 1f
    br x9
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ADR x3, Lp_call
    blr x9
    ldr x0, [sp, #16]
    mov x1, #0
    bl _ai_set_target
    ldp x29, x30, [sp], #32
    ret

; strike(EN*, who, const TI*, i32 *untilAttack): checkAndPerformAttack: it hits when it can, rears up and growls in the
; ten ticks before while the target is close
Lstrike:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    ldr w23, [x19, #LD_FLAGS]
    and w23, w23, #~LDF_STANDS
    ldr w24, [x22]
    cmp w24, #0
    b.gt 1f
    mov x1, x20
    bl _ai_in_reach
    cbz w0, 1f
    mov x0, x19
    mov x1, x20
    bl _ai_sees
    cbz w0, 1f
    LROW x9, x19
    ldr s0, [x9, #LS_ATTACK]
    mov x0, x19
    mov x1, x20
    bl _land_bite
    b 8f
1:  mov x0, x19
    add x1, x21, #TI_POS
    bl _land_dist2
    ldr d1, [x21, #TI_BOX]
    ldr d2, [x21, #TI_BOX+24]
    fsub d1, d2, d1
    fcvt s1, d1
    fmov s2, #3.0
    fadd s1, s1, s2
    fmul s1, s1, s1
    fcvt d1, s1
    fcmp d0, d1
    b.pl 8f
    cmp w24, #0
    csel w24, w24, wzr, gt
    cbnz w24, 2f
    mov w24, #20
2:  cmp w24, #10
    b.gt 9f
    ldr w9, [x19, #LD_FLAGS]
    orr w23, w9, #LDF_STANDS
    LDW w9, x19, LX_WARN
    cmp w9, #0
    b.gt 9f
    mov x0, x19
    LDG w1, Ls_warn
    bl _land_voice
    mov w9, #40
    STW w9, x19, LX_WARN
    b 9f
8:  mov w24, #20
9:  str w24, [x22]
    str w23, [x19, #LD_FLAGS]
    LEAVE

; ---------------------------------------------------------------- each tick
; calm(x19 EN*, x20 AI*): NeutralMob.stopBeingAngry
Lcalm:
    str xzr, [x20, #AI_HURTBY+WH_WHO]
    str wzr, [x20, #AI_HURTBY+WH_ID]
    ldr w9, [x19, #EN_AGE]
    str w9, [x20, #AI_HURTBYAGE]
    mov x9, #-1
    add x10, x19, #LX_END
    str x9, [x10]
    ldrh w9, [x19, #LX_BITS]
    mov w10, #(LXB_U1 | LXB_LOOKUP | LXB_ATPLAYER)
    bic w9, w9, w10
    strh w9, [x19, #LX_BITS]
    mov x0, x19
    mov x1, #0
    b _ai_set_target

; _bear_forgive(EN*): NeutralMob.playerDied: angry at the player, it is so no more (polar_bear.rs forgive_dead_player)
FN _bear_forgive
    ENTER
    mov x19, x0
    ldr x20, [x19, #EN_AI]
    cbz x20, 9f
    ldrh w9, [x19, #LX_BITS]
    tst w9, #LXB_ATPLAYER
    b.eq 9f
    bl Lcalm
9:  LEAVE

; step(EN*): PolarBear.tick: the growl's pause, the anger that starts again with every tick it has a target, and the
; pose, one sixth a tick
Lstep:
    ENTER
    mov x19, x0
    ldr w9, [x19, #LD_D4]               ; clientSideStandAnimation / 6 now, and a tick ago
    str w9, [x19, #LD_D4+4]
    ldr s0, [x19, #LD_D4]
    fmov s1, #6.0
    fmul s0, s0, s1
    frinta s0, s0
    fmov s2, #1.0
    fmov s3, #-1.0
    ldr w9, [x19, #LD_FLAGS]
    tst w9, #LDF_STANDS
    fcsel s2, s2, s3, ne
    fadd s0, s0, s2
    movi d3, #0
    fmaxnm s0, s0, s3
    fminnm s0, s0, s1
    fdiv s0, s0, s1
    str s0, [x19, #LD_D4]
    ldr x20, [x19, #EN_AI]
    cbz x20, 9f
    LDW w9, x19, LX_WARN
    subs w9, w9, #1
    csel w9, w9, wzr, gt
    STW w9, x19, LX_WARN
    ldrh w21, [x19, #LX_BITS]
    tst w21, #LXB_LOOKUP
    b.eq 1f
    LLDP x9, x10, x19, LX_U1            ; whom the file names, when it is the player
    ADR x11, _passive_player_uuid
    ldp x11, x12, [x11]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.ne 1f
    and w21, w21, #~LXB_LOOKUP
    strh w21, [x19, #LX_BITS]
    mov x0, x19
    bl _ai_target
    cbnz x0, 1f
    mov x0, x19
    mov x1, #1
    bl _ai_set_target
1:  mov x0, x19
    bl _ai_target
    ldr x22, [x19, #EN_LEVEL]
    ldr x22, [x22, #LVL_TIME]
    cbz x0, 2f
    cmp x0, #1
    and w9, w21, #~LXB_ATPLAYER
    orr w10, w21, #LXB_ATPLAYER
    csel w21, w10, w9, eq
    strh w21, [x19, #LX_BITS]
    LRND 381                            ; 20 to 39 seconds
    add w9, w0, #400
    add x9, x22, w9, uxtw
    add x10, x19, #LX_END
    str x9, [x10]
    b 3f
2:  add x9, x19, #LX_END                ; over in this very tick
    ldr x9, [x9]
    cmp x9, x22
    b.eq 8f
3:  tst w21, #LXB_ATPLAYER
    b.eq 9f
    ADR x9, _ai_player
    ldr w9, [x9, #PV_FLAGS]
    tst w9, #(TIF_CREATIVE | TIF_SPECTATOR)
    b.eq 9f
8:  bl Lcalm
9:  LEAVE

; ---------------------------------------------------------------- saved data
Lwrite:
    ENTER
    mov x19, x0
    mov x20, x1
    add x9, x19, #LX_END
    ldr x2, [x9]
    LNUM _nbtw_long, "anger_end_time"
    ldrh w9, [x19, #LX_BITS]
    tst w9, #LXB_U1
    b.eq 9f
    mov x0, x20
    CSTR x1, "angry_at"
    add x2, x19, #LX_U1
    bl _land_uuid_write
9:  LEAVE
Lread:
    ENTER 48
    mov x19, x0
    mov x20, x1
    mov x21, #-1
    mov x0, sp
    mov x1, x20
    CSTR x2, "anger_end_time"
    bl _nbtr_get
    sub w9, w0, #1
    cmp w9, #5
    b.hi 1f
    mov x0, sp
    bl _nbtr_int
    mov x21, x0
    b 2f
1:  mov x0, sp                          ; the older form: ticks from now on
    mov x1, x20
    CSTR x2, "AngerTime"
    bl _nbtr_get
    sub w9, w0, #1
    cmp w9, #5
    b.hi 2f
    mov x0, sp
    bl _nbtr_int
    ldr x9, [x19, #EN_LEVEL]
    ldr x9, [x9, #LVL_TIME]
    add x21, x9, w0, sxtw
2:  add x9, x19, #LX_END
    str x21, [x9]
    mov x0, x20
    CSTR x1, "angry_at"
    add x2, x19, #LX_U1
    bl _land_uuid_read
    ldrh w9, [x19, #LX_BITS]
    mov w10, #(LXB_U1 | LXB_LOOKUP)
    bic w9, w9, w10
    orr w10, w9, w10
    cmp w0, #0
    csel w9, w10, w9, ne
    strh w9, [x19, #LX_BITS]
    LEAVE
