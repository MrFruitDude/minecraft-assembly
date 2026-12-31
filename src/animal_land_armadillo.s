; The armadillo: rolls up when it is scared, peeks out, sheds scutes, is brushed. Ported from reference/horizon
; crates/horizon-client/src: mobs/armadillo.rs, mobs/goals/brain_look.rs, mobs/ai.rs (armadillo_server_ai_step) and
; game/mobs/creatures/mod.rs (interact_armadillo). Its brain's look goal, _gl_brain_look, is the camel's too.
.set LAND_DEFS_ONLY, 1
.include "../animal_land.s"

.ifndef AIF_NOBODY
.set AIF_NOBODY, 131072         ; the body does not turn after the head
.endif
.ifndef TIF_SPRINT
.set TIF_SPRINT, 1024           ; the player sprints
.endif

; LD_D1 rolls out, LD_D2 rolls up, LD_D3 peeks: age at the start + 1. LDF_A: it hides in its shell
.set AM_TICKS, LX_OWN           ; i32 inStateTicks
.set AM_END, LX_OWN+4           ; i32 the age at which ArmadilloBallUp runs out
.set AM_SCUTE, LX_OWN+8         ; i32 scuteTime
.set AM_PEEK, LX_OWN+12         ; u16 ticks to the next peek
.set AM_DANGER, LX_OWN+14       ; u8 DANGER_DETECTED_RECENTLY: how long it is remembered
.set AM_SENSOR, LX_OWN+15       ; i8 ticks to the next look around
.set AM_STATE, LX_OWN+16        ; u8
.set AM_BITS, LX_OWN+17         ; u8 AB_*
.set IDLE, 0
.set ROLLING, 1
.set SCARED, 2
.set UNROLLING, 3
.set AB_BALL, 1                 ; ArmadilloBallUp runs
.set AB_AROUND, 2               ; the danger was there a tick ago
.set AB_PANIC, 4                ; the PANIC activity was the active one
.set AB_PEEKED, 8               ; event 64 came
.set BALL_UP_TICKS, 6000
.set PT_SIZE, 32

    LAND_ROW _land_armadillo, "armadillo", "armadillo_food", "entity.armadillo.ambient", "entity.armadillo.hurt", "entity.armadillo.death", Lai_armadillo
    LAND_HOOKS new=Lnew, click=Lclick, step=Lstep, hurt=Lhurt, hsound=Lhsound, ambient=Lambient, eat=Leat, write=Lwrite, read=Lread, sync=Lsync, struck=Lstruck
    LAND_NUM LSF_AGEABLE | LSF_ANIMAL | LSF_SCALE | LSF_FIRST, 120, 1.0, 0.6, 0.6, 0.21875

    .p2align 3
Lp_panic: .double 2.0                   ; the tag is filled in by Lids
    .quad 0
.section __DATA,__const
.p2align 3
Lai_armadillo:
    .quad Lg_armadillo, 0
    .long SPF_ANIMAL | SPF_FLOAT, NAV_GROUND, MV_GROUND, LK_DEFAULT
    .float 0, 0, 0, 0, 0, 0, 32, 0
    .float 0, 0, 0, 0
    .quad Lm_armadillo, 0, 0, Lcustom
    .space SP_SIZE - SP_CUSTOM - 8
Lm_armadillo:
    LMALUS PT_NEARFIRE, 16.0
    LMALUS PT_FIRE, -1.0
    .long -1, 0
.p2align 3
Lg_armadillo:
    GOAL 0, _gl_float
    GOAL 1, _gl_arm_panic, Lw_panic
    GOAL 2, _gl_arm_rolled
    GOAL 3, _gl_arm_breed, Lw_breed
    GOAL 4, _gl_arm_tempt, Lw_tempt
    GOAL 4, _gl_arm_follow, Lw_follow
    GOAL 5, _gl_arm_walk, Lw_walk
    GOAL 5, _gl_stroll, Lp_stroll
    GOAL 6, _gl_look_player, Lp_look
    GOAL 7, _gl_brain_look, Lp_around
    GOALS_END
Lw_panic: .quad _gl_land_panic, Lp_panic, 0, Lrollout, 0
Lw_breed: .quad _gl_breed, Lp_breed, Lidle, 0, 1
Lw_tempt: .quad _gl_arm_tempt0, Lp_tempt, Lidle, 0, 1
Lw_follow: .quad _gl_arm_follow0, 0, Lidle, 0, 1
Lw_walk: .quad _gl_look_walk, 0, Lidle, 0, 1
Lp_breed: .double 1.0
    .quad 0, _land_breed
Lp_tempt: .double 1.25                  ; an adult's, then a baby's
    .quad _land_armadillo + LS_TEMPT, 0
    .double 2.0
    .double 1.25
    .quad _land_armadillo + LS_TEMPT, 0
    .double 1.0
Lp_stroll: .double 1.0
    .long 0, GSTF_DRY
    .float 0.001
    .long 0
    .quad 0, 0
Lp_look: .float 6.0, 0
    .long 0, 0
    .quad 0
Lp_around: .long 150, 250
    .float 30, 0, 0
    .long 0
Lstates: .quad Ln_idle, Ln_rolling, Ln_scared, Ln_unrolling, 0
.section __TEXT,__cstring,cstring_literals
Ln_idle: .asciz "idle"
Ln_rolling: .asciz "rolling"
Ln_scared: .asciz "scared"
Ln_unrolling: .asciz "unrolling"

    LWRAP _gl_arm_panic, GF_MOVE | GF_EVERY
    LWRAP _gl_arm_breed, GF_MOVE | GF_LOOK
    LWRAP _gl_arm_tempt, GF_MOVE | GF_LOOK
    LWRAP _gl_arm_follow, GF_MOVE | GF_LOOK | GF_EVERY
    LWRAP _gl_arm_walk, GF_MOVE
.zerofill __DATA,__bss,Lbest,16,3       ; EN *who, f64 squared distance: the nearest adult so far
.zerofill __DATA,__bss,Lby,8,3          ; who hurt it in the last five seconds
.data
.p2align 2
Lready: .long 0
Lbrush: .long -1                        ; item
Lt_undead: .long -1                     ; entity type tag
Lt_env: .long -1                        ; damage type tag
Ls_roll: .long -1                       ; sounds
Ls_unrolled: .long -1
Ls_unroll: .long -1
Ls_land: .long -1
Ls_peek: .long -1
Ls_reduced: .long -1
Ls_eat: .long -1
Ls_brush: .long -1
Ls_scute: .long -1
.text

; ids, once, with the first armadillo
Lids:
    LDG w9, Lready
    cbz w9, 1f
    ret
1:  ENTER
    mov w9, #1
    ADR x10, Lready
    str w9, [x10]
    LFIND Lbrush, _item_find, "minecraft:brush"
    LTAG Lt_undead, 2, "minecraft:undead"
    LTAG Lt_env, 5, "minecraft:panic_environmental_causes"
    add w0, w0, #1
    ADR x9, Lp_panic
    str w0, [x9, #8]
    LFIND Ls_roll, _snd_find, "minecraft:entity.armadillo.roll"
    LFIND Ls_unrolled, _snd_find, "minecraft:entity.armadillo.unroll_finish"
    LFIND Ls_unroll, _snd_find, "minecraft:entity.armadillo.unroll_start"
    LFIND Ls_land, _snd_find, "minecraft:entity.armadillo.land"
    LFIND Ls_peek, _snd_find, "minecraft:entity.armadillo.peek"
    LFIND Ls_reduced, _snd_find, "minecraft:entity.armadillo.hurt_reduced"
    LFIND Ls_eat, _snd_find, "minecraft:entity.armadillo.eat"
    LFIND Ls_brush, _snd_find, "minecraft:entity.armadillo.brush"
    LFIND Ls_scute, _snd_find, "minecraft:entity.armadillo.scute_drop"
    LEAVE

; new(EN*): the brain's delays, then the time to the first scute
Lnew:
    ENTER
    mov x19, x0
    bl Lids
    mov x0, x19
    bl _armadillo_delay
    bl Lscutetime
    LEAVE
Lscutetime:                             ; (x19 EN*)
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    LRND 6000
    mov w9, #6000
    add w0, w0, w9
    str w0, [x19, #AM_SCUTE]
    ldp x29, x30, [sp], #16
    ret
; _armadillo_delay(EN*): Sensor.randomlyDelayStart of its five sensors. Only the last one's delay matters
FN _armadillo_delay
    ENTER
    mov x19, x0
    mov w20, #4
1:  LRND 20
    subs w20, w20, #1
    b.ne 1b
    LRND 5
    strb w0, [x19, #AM_SENSOR]
    LEAVE

; ---------------------------------------------------------------- its states
; _armadillo_scared(EN*) -> w0 1: rolled up or on the way: the spider does not run from such a one. Leaf
FN _armadillo_scared
    ldrb w0, [x0, #AM_STATE]
    cmp w0, #IDLE
    cset w0, ne
    ret
; idle(EN*) -> w0 1: neither rolled up nor in the PANIC activity. Leaf
Lidle:
    ldrb w9, [x0, #AM_STATE]
    ldrb w10, [x0, #AM_BITS]
    and w10, w10, #AB_PANIC
    orr w9, w9, w10
    cmp w9, #0
    cset w0, eq
    ret
; sync(EN*): its body keeps still while it is scared. Keeps x0
Lsync:
    LAI x9, x0
    ldr w10, [x9, #AI_FLAGS]
    mov w11, #AIF_NOBODY
    bic w12, w10, w11
    orr w10, w10, w11
    ldrb w11, [x0, #AM_STATE]
    cmp w11, #IDLE
    csel w10, w12, w10, eq
    str w10, [x9, #AI_FLAGS]
    ret
; set(EN*, w1 state): switchToState. Keeps x0
Lset:
    ldrb w9, [x0, #AM_STATE]
    cmp w9, w1
    b.eq 1f
    strb w1, [x0, #AM_STATE]
    str wzr, [x0, #AM_TICKS]
    b Lsync
1:  ret
; canstay(EN*) -> w0 1: canStayRolledUp
Lcanstay:
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #(EF2_INWATER | EF2_INLAVA)
    b.ne 1f
    LAI x9, x0
    ldr w9, [x9, #AI_FLAGS]
    mov w10, #(AIF_PANIC | AIF_SEATED | AIF_MOBRIDER)
    tst w9, w10
    b.ne 1f
    stp x29, x30, [sp, #-16]!
    bl _lead_on                         ; isLeashed: 1 to 3
    sub w0, w0, #1
    cmp w0, #3
    cset w0, hs
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #0
    ret
; own(EN*, w1 sound): makeSound, which a silent one does not even draw for
Lown:
    ldr w9, [x0, #E_PF]
    tst w9, #PF_SILENT
    b.ne 1f
    b _land_voice
1:  ret
; rollup(EN*): Armadillo.rollUp
Lrollup:
    ldrb w9, [x0, #AM_STATE]
    cbnz w9, 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl _nav_stop
    str wzr, [x19, #EN_MOVE]
    str wzr, [x19, #EN_MOVE+4]
    str wzr, [x19, #EN_MOVE+8]
    str wzr, [x19, #EN_SPEED]
    str xzr, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+8]
    str xzr, [x19, #EN_VEL+16]
    str wzr, [x19, #LX_LOVE]
    mov x0, x19
    LDG w1, Ls_roll
    bl Lown
    mov x0, x19
    mov w1, #ROLLING
    bl Lset
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
9:  ret
; rollout(EN*): Armadillo.rollOut
Lrollout:
    ldrb w9, [x0, #AM_STATE]
    cbz w9, 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    LDG w1, Ls_unrolled
    bl Lown
    ldr x0, [sp, #16]
    mov w1, #IDLE
    bl Lset
    ldp x29, x30, [sp], #32
9:  ret

; ---------------------------------------------------------------- a tick of its brain
; custom(EN*, AI*): Armadillo.customServerAiStep: the sensor, ARMADILLO_ROLLING_OUT, ArmadilloBallUp, then the scute
Lcustom:
    ENTER
    mov x19, x0
    mov x20, x1
    ldrb w9, [x19, #AM_DANGER]
    subs w9, w9, #1
    csel w9, w9, wzr, gt
    strb w9, [x19, #AM_DANGER]
    ldrsb w9, [x19, #AM_SENSOR]
    subs w9, w9, #1
    strb w9, [x19, #AM_SENSOR]
    b.gt 2f
    mov w9, #5
    strb w9, [x19, #AM_SENSOR]
    mov x0, x19
    bl Lcanstay
    cbnz w0, 1f
    strb wzr, [x19, #AM_DANGER]
    b 2f
1:  bl Lsomeone
    cbz w0, 2f
    mov w9, #80
    strb w9, [x19, #AM_DANGER]
2:  ldrb w9, [x19, #AM_DANGER]
    cbnz w9, 3f
    mov x0, x19
    bl Lrollout
3:  ldrb w9, [x19, #AM_BITS]
    mov w11, #(AB_PANIC | AB_BALL)
    and w10, w9, w11
    cmp w10, #AB_PANIC
    b.ne 4f
    ldr w10, [x19, #EN_FLAGS]
    mov w11, #(EF2_GROUND | EF2_INWATER)
    and w10, w10, w11
    cmp w10, #EF2_GROUND
    b.ne 4f
    ldr w10, [x19, #EN_FLAGS]
    tst w10, #EF2_INLAVA
    b.ne 4f
    orr w9, w9, #AB_BALL
    strb w9, [x19, #AM_BITS]
    ldr x0, [x19, #EN_LEVEL]            ; Behavior.tryStart draws a duration that cannot vary
    add x0, x0, #LVL_RNG
    mov w1, #1
    bl _lr_bound
    ldr w9, [x19, #EN_AGE]
    mov w10, #BALL_UP_TICKS
    add w9, w9, w10
    str w9, [x19, #AM_END]
    mov x0, x19
    bl Lrollup
4:  ldrb w9, [x19, #AM_BITS]
    tst w9, #AB_BALL
    b.eq 5f
    bl Lball
5:  ldrb w9, [x19, #AM_BITS]
    and w9, w9, #~AB_PANIC
    ldrb w10, [x19, #AM_DANGER]
    cbz w10, 6f
    ldr w10, [x20, #AI_FLAGS]
    tst w10, #AIF_PANIC
    b.ne 6f
    orr w9, w9, #AB_PANIC
6:  strb w9, [x19, #AM_BITS]

    ; armadillo_server_ai_step: a scute now and then
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_ALIVE
    b.eq 9f
    ldr w10, [x19, #AM_SCUTE]
    subs w10, w10, #1
    str w10, [x19, #AM_SCUTE]
    b.gt 9f
    tst w9, #EF2_BABY
    b.ne 9f
    ADR x9, _passive_mob_drops
    ldr w9, [x9]
    cbz w9, 9f
    LFLOAT
    fmov s8, s0
    LFLOAT
    fsub s8, s8, s0
    LFS s1, 0x3e4ccccd                  ; 0.2f
    fmul s8, s8, s1
    fmov s1, #1.0
    fadd s8, s8, s1
    bl Lscutetime
    mov x0, x19
    CSTR x1, "minecraft:gameplay/armadillo_shed"
    bl _land_gift
    cbz w0, 9f
    mov x0, x19
    LDG w1, Ls_scute
    fmov s0, #1.0
    fmov s1, s8
    bl _land_play
9:  LEAVE

; someone(x19 EN*, x20 AI*) -> w0 1: isScaredBy for the player and the living things within 7 blocks and 2 up and down
Lsomeone:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, Lby
    str xzr, [x9]
    ldr w9, [x19, #EN_AGE]
    ldr w10, [x20, #AI_HURTBYAGE]
    sub w9, w9, w10
    cmp w9, #100
    b.gt 1f
    add x0, x20, #AI_HURTBY
    bl _ai_who
    ADR x9, Lby
    str x0, [x9]
1:  ADR x10, _ai_player
    ldr w11, [x10, #PV_FLAGS]
    mov w12, #(TIF_PRESENT | TIF_ALIVE | TIF_SPECTATOR)
    and w12, w11, w12
    cmp w12, #(TIF_PRESENT | TIF_ALIVE)
    b.ne 3f
    ldr x12, [x10, #PV_LEVEL]
    ldr x13, [x19, #EN_LEVEL]
    cmp x12, x13
    b.ne 3f
    ADR x9, Lby
    ldr x9, [x9]
    cmp x9, #1
    b.eq 2f
    tst w11, #TIF_SPRINT
    b.ne 2f
    ldr w9, [x10, #PV_VEHICLE]
    cbz w9, 3f
2:  ldp s0, s1, [x19, #EN_WIDTH]
    fcvt d0, s0
    fcvt d1, s1
    fmov d2, #0.5
    fmul d0, d0, d2
    fmov d2, #7.0
    fadd d0, d0, d2                     ; half the width of the area
    fmov d2, #2.0
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fadd d1, d4, d1
    fadd d1, d1, d2                     ; its top and bottom
    fsub d4, d4, d2
    add x9, x10, #PV_BOX
    ldp d16, d17, [x9]
    ldp d18, d19, [x9, #16]
    ldp d20, d21, [x9, #32]
    fadd d6, d3, d0
    fsub d3, d3, d0
    fadd d7, d5, d0
    fsub d5, d5, d0
    fcmp d16, d6
    fccmp d3, d19, #0, mi
    fccmp d17, d1, #0, mi
    fccmp d4, d20, #0, mi
    fccmp d18, d7, #0, mi
    fccmp d5, d21, #0, mi
    b.mi 8f
3:  mov x0, x19
    ADR x1, Lscary
    fmov d0, #7.0
    fmov d1, #2.0
    bl _land_any
    cmp x0, #0
    cset w0, ne
    b 9f
8:  mov w0, #1
9:  ldp x29, x30, [sp], #16
    ret
Lscary:                                 ; (EN*, EN *it) -> w0
    ADR x9, Lby
    ldr x9, [x9]
    cmp x9, x1
    b.eq 1f
    LDG w0, Lt_undead
    ldr w1, [x1, #EN_TYPE]
    tbnz w0, #31, 2f
    b _tag_has
2:  mov w0, #0
    ret
1:  mov w0, #1
    ret

; ball(x19): ArmadilloBallUp.tickOrStop
Lball:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldrb w9, [x19, #AM_STATE]
    cbz w9, 1f
    ldr w10, [x19, #EN_AGE]
    ldr w11, [x19, #AM_END]
    cmp w10, w11
    b.le 2f
1:  ldrb w9, [x19, #AM_BITS]
    and w9, w9, #~AB_BALL
    strb w9, [x19, #AM_BITS]
    mov x0, x19
    bl Lcanstay
    cbnz w0, 9f
    mov x0, x19
    bl Lrollout
    b 9f
2:  ldrh w10, [x19, #AM_PEEK]
    subs w10, w10, #1
    csel w10, w10, wzr, gt
    strh w10, [x19, #AM_PEEK]
    cmp w9, #ROLLING
    b.ne 3f
    ldr w10, [x19, #AM_TICKS]
    cmp w10, #10
    b.le 3f
    mov x0, x19
    mov w1, #SCARED
    bl Lset
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.eq 9f
    LSAY x19, Ls_land
    b 9f
3:  ldrb w9, [x19, #AM_DANGER]
    ldrb w10, [x19, #AM_BITS]
    cmp w9, #75
    cset w9, hi
    ubfx w11, w10, #1, #1               ; AB_AROUND
    cmp w9, w11
    b.eq 4f
    eor w10, w10, #AB_AROUND
    strb w10, [x19, #AM_BITS]
    bl Lpeektime
4:  ldrb w9, [x19, #AM_STATE]
    cmp w9, #SCARED
    b.ne 6f
    ldrh w9, [x19, #AM_PEEK]
    cbnz w9, 5f
    ldrb w9, [x19, #AM_BITS]
    tst w9, #AB_AROUND
    b.eq 5f
    ldr w10, [x19, #EN_FLAGS]
    tst w10, #EF2_GROUND
    b.eq 5f
    orr w9, w9, #AB_PEEKED              ; event 64
    strb w9, [x19, #AM_BITS]
    LSAY x19, Ls_peek
    bl Lpeektime
5:  ldrb w9, [x19, #AM_DANGER]
    cmp w9, #30
    b.hs 9f
    LSAY x19, Ls_unroll
    mov x0, x19
    mov w1, #UNROLLING
    bl Lset
    b 9f
6:  cmp w9, #UNROLLING
    b.ne 9f
    ldrb w9, [x19, #AM_DANGER]
    cmp w9, #30
    b.ls 9f
    mov x0, x19
    mov w1, #SCARED
    bl Lset
9:  ldp x29, x30, [sp], #16
    ret
Lpeektime:                              ; pickNextPeekTimer
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    LRND 301
    add w0, w0, #150
    strh w0, [x19, #AM_PEEK]
    ldp x29, x30, [sp], #16
    ret

; step(EN*): Armadillo.tick after the living tick: the animations, the head in line with the body, inStateTicks
Lstep:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldrb w9, [x19, #AM_STATE]
    ldr w10, [x19, #EN_AGE]
    add w10, w10, #1                    ; the start of what begins now
    ldr w11, [x19, #LD_D1]
    ldr w12, [x19, #LD_D2]
    ldr w13, [x19, #LD_D3]
    ldr w14, [x19, #AM_TICKS]
    mov w15, #0                         ; hides
    cbnz w9, 1f
    mov w11, #0
    mov w12, #0
    mov w13, #0
    b 5f
1:  cmp w9, #SCARED
    b.eq 2f
    b.hi 3f
    mov w11, #0
    cmp w12, #0
    csel w12, w10, w12, eq
    mov w13, #0
    cmp w14, #5                         ; one more by the time it is drawn
    cset w15, ge
    b 4f
2:  mov w11, #0
    mov w12, #0
    mov w15, #1
    ldrb w9, [x19, #AM_BITS]
    tst w9, #AB_PEEKED
    b.eq 21f
    mov w13, #0
    and w9, w9, #~AB_PEEKED
    strb w9, [x19, #AM_BITS]
21: cbnz w14, 22f
    subs w13, w10, #50                  ; it has just peeked
    csinv w13, w13, wzr, ne
    b 4f
22: cmp w13, #0
    csel w13, w10, w13, eq
    b 4f
3:  cmp w11, #0
    csel w11, w10, w11, eq
    mov w12, #0
    mov w13, #0
    cmp w14, #25
    cset w15, lt
4:  ldr s0, [x19, #EN_BODYYAW]
    ldr s1, [x19, #EN_HEADYAW]
    fsub s0, s0, s1
    bl Lwrap
    ldr s1, [x19, #EN_HEADYAW]
    fadd s0, s1, s0
    str s0, [x19, #EN_HEADYAW]
5:  add w14, w14, #1
    str w14, [x19, #AM_TICKS]
    str w11, [x19, #LD_D1]
    str w12, [x19, #LD_D2]
    str w13, [x19, #LD_D3]
    ldr w9, [x19, #LD_FLAGS]
    bfi w9, w15, #13, #1                ; LDF_A
    str w9, [x19, #LD_FLAGS]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; wrap(s0 degrees) -> s0 from -180 up to 180. Keeps w9 to w15
Lwrap:
    fcvt d0, s0
    mov w16, #360
    scvtf d1, w16
    fdiv d2, d0, d1
    frintz d2, d2
    fmul d2, d2, d1
    fsub d0, d0, d2
    mov w16, #180
    scvtf d2, w16
    fcmp d0, d2
    b.lt 1f
    fsub d0, d0, d1
1:  fneg d2, d2
    fcmp d0, d2
    b.pl 2f
    fadd d0, d0, d1
2:  fcvt s0, d0
    ret

; ---------------------------------------------------------------- hits
; hurt(EN*, w1 damage type, s0 amount, x2 attacker) -> w0 1, s0: a ball takes half of what is over one point. Leaf
Lhurt:
    ldrb w9, [x0, #AM_STATE]
    mov w0, #1
    cbz w9, 1f
    fmov s1, #1.0
    fsub s0, s0, s1
    fmov s1, #0.5
    fmul s0, s0, s1
1:  ret
; struck(EN*, w1 damage type, x2 attacker): Armadillo.actuallyHurt, after the push and before the sound
Lstruck:
    ldr x9, [x0, #EN_AI]
    cbz x9, 9f
    ldr s0, [x0, #EN_HEALTH]
    fcmp s0, #0.0
    b.ls 9f
    ENTER
    mov x19, x0
    cbz x2, 1f
    mov w9, #80
    strb w9, [x19, #AM_DANGER]
    bl Lcanstay
    cbz w0, 8f
    mov x0, x19
    bl Lrollup
    b 8f
1:  LDG w0, Lt_env
    tbnz w0, #31, 8f
    bl _tag_has
    cbz w0, 8f
    mov x0, x19
    bl Lrollout
8:  LEAVE
9:  ret
Lhsound:                                ; (EN*) -> w0 hurt, w1 death. Leaf
    LROW x9, x0
    LDG w11, Ls_reduced
    LLDP w10, w1, x9, LS_SND+4
    ldrb w9, [x0, #AM_STATE]
    cmp w9, #IDLE
    csel w0, w10, w11, eq
    ret
Lambient:                               ; (EN*) -> w0. Leaf
    LROW x9, x0
    ldr w9, [x9, #LS_SND]
    ldrb w10, [x0, #AM_STATE]
    cmp w10, #IDLE
    csinv w0, w9, wzr, eq
    ret
Leat:
    LDG w1, Ls_eat
    b _land_voice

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
; a ball neither walks nor looks around
GOALDEF _gl_arm_rolled, GF_MOVE | GF_LOOK, _armadillo_scared
; FollowTemptation: a baby comes closer than its parents
GOALDEF _gl_arm_tempt0, GF_MOVE | GF_LOOK, Lte_use, Lte_cont, Lte_start, Lte_stop, Lte_tick
    DOES Lte_use, _gl_tempt, GL_USE
    DOES Lte_cont, _gl_tempt, GL_CONT
    DOES Lte_start, _gl_tempt, GL_START
    DOES Lte_stop, _gl_tempt, GL_STOP
Lte_tick:
    ldr w9, [x0, #EN_FLAGS]
    add x10, x3, #PT_SIZE
    tst w9, #EF2_BABY
    csel x3, x10, x3, ne
    INNER _gl_tempt, GL_TICK
    br x9

; BabyFollowAdult: a baby walks to the nearest adult it sees from 5 to 17 blocks away until it is within 4.
; State: WH the adult
.set FO_WHO, 0
GOALDEF _gl_arm_follow0, GF_MOVE | GF_LOOK | GF_EVERY, Lfo_use, Lfo_cont, Lfo_start, Lfo_stop, Lfo_tick
Lfo_use:
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.ne 1f
    mov w0, #0
    ret
1:  LBEGIN TI_SIZE
    bl _nav_done
    cbz w0, 9f
    ADR x9, Lbest
    MOV64 x10, 0x7ff0000000000000
    stp xzr, x10, [x9]
    mov x0, x19
    ADR x1, Lnearer
    fmov d0, #16.0
    fmov d1, #16.0
    bl _land_any
    ADR x9, Lbest
    ldr x1, [x9]
    ldr d8, [x9, #8]
    add x0, x21, #FO_WHO
    bl _ai_remember
    ADR x9, Lbest
    ldr x9, [x9]
    mov w0, #0
    cbz x9, 9f
    fmov d0, #25.0
    fcmp d8, d0
    b.mi 9f
    mov w9, #289
    scvtf d0, w9
    fcmp d8, d0
    cset w0, mi
9:  LEAVE
Lnearer:                                ; (EN*, EN *it) -> 0: on with the next one
    ldr w9, [x0, #EN_TYPE]
    ldr w10, [x1, #EN_TYPE]
    cmp w9, w10
    b.ne 8f
    ldr w9, [x1, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.ne 8f
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    add x1, x1, #EN_POS
    bl _land_dist2
    str d0, [sp, #32]
    ADR x9, Lbest
    ldr d1, [x9, #8]
    fcmp d0, d1
    b.pl 7f
    ldp x0, x1, [sp, #16]
    bl _ai_sees
    cbz w0, 7f
    ADR x9, Lbest
    ldr x1, [sp, #24]
    ldr d0, [sp, #32]
    str x1, [x9]
    str d0, [x9, #8]
7:  ldp x29, x30, [sp], #48
8:  mov w0, #0
    ret
; adult(x19, x21, x1 TI*) -> w0 1 and d0 the squared distance
Ladult:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    add x0, x21, #FO_WHO
    bl _ai_who
    str x0, [sp, #24]
    cbz x0, 9f
    ldr x1, [sp, #16]
    bl _ai_info
    cbz w0, 9f
    ldr x1, [sp, #16]
    mov x0, x19
    add x1, x1, #TI_POS
    bl _land_dist2
    mov w0, #1
9:  ldr x1, [sp, #24]                   ; who
    ldp x29, x30, [sp], #32
    ret
Lfo_cont:
    LBEGIN TI_SIZE
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.eq 8f
    bl _nav_done
    cbnz w0, 8f
    mov x1, sp
    bl Ladult
    cbz w0, 9f
    fmov d1, #16.0
    fcmp d0, d1
    cset w0, gt
    b 9f
8:  mov w0, #0
9:  LEAVE
Lfo_start:
    LBEGIN TI_SIZE
    mov x1, sp
    bl Ladult
    cbz w0, 9f
    mov x0, x19
    mov w2, #4
    fmov d0, #1.25
    bl _nav_move_who
9:  LEAVE
Lfo_stop:
    str xzr, [x2, #FO_WHO]
    str xzr, [x2, #FO_WHO+8]
    b _nav_stop
Lfo_tick:
    LBEGIN TI_SIZE
    mov x1, sp
    bl Ladult
    cbz w0, 9f
    mov x0, x19
    mov x1, sp
    bl _land_look_eyes
9:  LEAVE

; The brains' RandomLookAround and LookAtTargetSink. Parameters: i32 least and most ticks between two looks,
; f32 how far off the body's yaw, f32 lowest pitch, f32 how much more the highest is. State:
.set BL_READY, 0                ; i32 the age from which it may look again
.set BL_HOLD, 4                 ; i32 ticks left with this look
.set BL_AT, 8                   ; f64[3]
GOALDEF _gl_brain_look, GF_LOOK | GF_EVERY, Lbl_use, 0, 0, Lbl_stop, Lbl_tick
Lbl_use:
    mov w0, #1
    ret
Lbl_stop:
    str wzr, [x2, #BL_HOLD]
    ret
Lbl_tick:
    ldp w9, w10, [x2]                   ; nothing to do most of the time
    ldr w11, [x0, #EN_AGE]
    cbnz w10, 1f
    cmp w11, w9
    b.hs 1f
    ret
1:  LBEGIN
    cbz w10, 2f
    subs w10, w10, #1
    str w10, [x21, #BL_HOLD]
    b.eq 2f
    ldp d0, d1, [x21, #BL_AT]
    ldr d2, [x21, #BL_AT+16]
    bl _ai_look_at
2:  ldr w9, [x21, #BL_READY]
    ldr w10, [x19, #EN_AGE]
    cmp w10, w9
    b.lo 9f
    ldr x0, [x19, #EN_LEVEL]            ; the behaviour's duration, which cannot vary
    add x0, x0, #LVL_RNG
    mov w1, #1
    bl _lr_bound
    LFLOAT
    ldp s1, s2, [x22, #12]
    fmul s0, s0, s2
    fadd s0, s0, s1
    mov w9, #90
    scvtf s1, w9
    fminnm s0, s0, s1
    fneg s1, s1
    fmaxnm s8, s0, s1                   ; pitch
    LFLOAT
    fmov s1, #2.0
    fmul s0, s1, s0
    ldr s1, [x22, #8]
    fmul s0, s0, s1
    ldr s2, [x19, #EN_YAW]
    fadd s0, s2, s0
    fsub s0, s0, s1
    bl Lwrap                            ; Vec3.directionFromRotation
    LFS s9, 0x3c8efa35                  ; pi / 180
    fneg s0, s0
    fmul s0, s0, s9
    LFS s1, 0x40490fdb
    fsub s10, s0, s1
    fcvt d0, s10
    bl _jm_cos
    fmov s11, s0
    fcvt d0, s10
    bl _jm_sin
    fmov s10, s0
    fneg s8, s8
    fmul s8, s8, s9
    fcvt d0, s8
    bl _jm_cos
    fneg s9, s0
    fcvt d0, s8
    bl _jm_sin
    fcvt d1, s0
    fmul s0, s10, s9
    fcvt d0, s0
    fmul s2, s11, s9
    fcvt d2, s2
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    ldr s6, [x20, #AI_EYE]
    fcvt d6, s6
    fadd d4, d4, d6
    fadd d0, d3, d0
    fadd d1, d4, d1
    fadd d2, d5, d2
    stp d0, d1, [x21, #BL_AT]
    str d2, [x21, #BL_AT+16]
    mov x0, x19
    bl _ai_look_at
    ldp w9, w10, [x22]
    sub w10, w10, w9
    add w1, w10, #1
    add x0, x19, #EN_RNG
    bl _lr_bound
    ldr w9, [x22]
    add w0, w0, w9
    ldr w9, [x19, #EN_AGE]
    add w0, w0, w9
    add w0, w0, #1
    str w0, [x21, #BL_READY]
    ldr x0, [x19, #EN_LEVEL]
    add x0, x0, #LVL_RNG
    mov w1, #46
    bl _lr_bound
    add w0, w0, #45
    str w0, [x21, #BL_HOLD]
9:  LEAVE

; ---------------------------------------------------------------- the player's click and a dispenser's brush
; click(EN*, w1 item, LVL*, SK*) -> PR_* or -1. A ball takes nothing but the brush
Lclick:
    LDG w9, Lbrush
    cmp w1, w9
    b.ne 1f
    mov x1, x3
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lbrushed
    ldp x29, x30, [sp], #16
    cmp w0, #0
    mov w9, #PR_BRUSH
    csinv w0, w9, wzr, ne
    ret
1:  ldrb w9, [x0, #AM_STATE]
    cmp w9, #IDLE
    csinv w0, wzr, wzr, ne              ; PR_PASS, or on with the food
    ret
; _animal_brush(EN*, LVL*) -> w0 1: a brush of a dispenser on whatever stands there
FN _animal_brush
    ENTER SK_SIZE
    mov x19, x0
    ldr w0, [x0, #EN_TYPE]
    ADR x9, _land_armadillo
    ldr w9, [x9, #LS_TYPE]
    cmp w0, w9
    mov w0, #0
    b.ne 9f
    mov x0, x19
    bl _land_new
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x0, sp
    LDG w1, Lbrush
    mov w2, #1
    bl _item_set
    mov x0, x19
    mov x1, sp
    bl Lbrushed
    mov w19, w0
    mov x0, sp
    bl _item_clear
    mov w0, w19
9:  LEAVE
; brushed(EN*, const SK *brush) -> w0 1: Armadillo.brushOffScute: not off a baby
Lbrushed:
    ENTER
    mov x19, x0
    mov x2, x1
    ldr w9, [x19, #EN_FLAGS]
    mov w10, #(EF2_ALIVE | EF2_BABY)
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
    mov w0, #0
    b.ne 9f
    mov x0, x19
    CSTR x1, "minecraft:brush/armadillo"
    movi d0, #0
    mov w3, #10
    bl _land_shed
    LSAY x19, Ls_brush
    mov w0, #1
9:  LEAVE

; ---------------------------------------------------------------- saving
Lwrite:                                 ; (EN*, NW*)
    ENTER
    mov x19, x0
    mov x20, x1
    ldrsw x2, [x19, #AM_SCUTE]
    LNUM _nbtw_int, "scute_time"
    ldrb w9, [x19, #AM_STATE]
    ADR x10, Lstates
    ldr x2, [x10, x9, lsl #3]
    LNUM _nbtw_string, "state"
    LEAVE
Lread:                                  ; (EN*, const NV*)
    ENTER 48
    mov x19, x0
    mov x20, x1
    mov x0, sp
    CSTR x2, "Brain"                    ; it is made again: its sensors wait anew
    bl _nbtr_get
    cbz w0, 1f
    mov x0, x19
    bl _armadillo_delay
1:  mov x0, x20
    CSTR x1, "state"
    ADR x2, Lstates
    bl _land_nbt_name
    cmp w0, #0
    csel w1, w0, wzr, gt
    mov x0, x19
    bl Lset
    mov x0, x20
    CSTR x1, "scute_time"
    ldr w2, [x19, #AM_SCUTE]
    bl _land_nbt_int
    str w0, [x19, #AM_SCUTE]
    LEAVE
