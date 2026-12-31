; The ocelot: hunts chickens and baby turtles, runs from players until a fish won its trust. Ported from reference/horizon
; crates/horizon-client/src: mobs/tame.rs (register_ocelot, OcelotAttack, feline_server_ai_step) and
; game/mobs/creatures/mod.rs (interact_mob).
.set LAND_DEFS_ONLY, 1
.include "../animal_land.s"

.set LXB_TRUSTS, LXB_USER

    LAND_ROW _land_ocelot, "ocelot", "ocelot_food", "entity.ocelot.ambient", "entity.ocelot.hurt", "entity.ocelot.death", Lai_ocelot
    LAND_HOOKS new=Lids, finalize=Lfin, click=Lclick, write=Lwrite, read=Lread
    LAND_NUM LSF_AGEABLE | LSF_ANIMAL, 900, 1.0, 0.3, 0.35, 0.34375

.section __DATA,__const
.p2align 3
Lai_ocelot:
    .quad Lg_ocelot, Lt_ocelot
    .long SPF_ANIMAL, NAV_GROUND, MV_GROUND, LK_DEFAULT
    .space SP_MALUS - SP_MP
    .quad Lm_ocelot, 0, 0, Lcustom
    .space SP_SIZE - SP_CUSTOM - 8
Lm_ocelot:
    LMALUS PT_NEARFIRE, 16.0
    LMALUS PT_FIRE, -1.0
    .long -1, 0
.p2align 3
Lg_ocelot:                              ; the flight comes last: it was added once it did not trust anybody
    GOAL 1, _gl_float
    GOAL 3, _gl_ocelot_tempt, Lp_tempt
    GOAL 7, _gl_leap, Lp_leap
    GOAL 8, _gl_ocelot_stalk
    GOAL 9, _gl_breed, Lp_breed
    GOAL 10, _gl_stroll, Lp_stroll
    GOAL 11, _gl_look_player, Lp_look
    GOAL 4, _gl_ocelot_avoid, Lw_avoid
    GOALS_END
Lt_ocelot:
    GOAL 1, _gl_nearest, Lp_chicken
    GOAL 1, _gl_nearest, Lp_turtle
    GOALS_END
.set PT_SIZE, 32
Lp_tempt: .double 0.6                   ; shy, then trusting
    .quad _land_ocelot + LS_TEMPT, 1
    .double 0
    .double 0.6
    .quad _land_ocelot + LS_TEMPT, 0
    .double 0
Lp_leap: .float 0.3, 0
Lp_breed: .double 0.8
    .quad 0, _land_breed
Lp_stroll: .double 0.8
    .long 0, GSTF_DRY
    .float 1.0000001e-5
    .long 0
    .quad 0, 0
Lp_look: .float 10.0, 0
    .long 0, 0
    .quad 0
Lw_avoid: .quad _gl_avoid, Lp_avoid, Lshy, 0, 1
Lp_avoid: .double 0.8, 1.33
    .float 16.0
    .long 1
    .quad 0, 0, 0
Lp_chicken: .long GNTF_MOBS, 0
    .quad Ltl_chicken, 0, 0, 0, 0, 0, 0
Lp_turtle: .long GNTF_MOBS, 0
    .quad Ltl_turtle, Llandbaby, 0, 0, 0, 0, 0
    LNAMES Lnn_chicken, chicken
    LNAMES Lnn_turtle, turtle
    LWRAP _gl_ocelot_avoid, GF_MOVE
.zerofill __DATA,__bss,Ltl_chicken,8,2
.zerofill __DATA,__bss,Ltl_turtle,8,2
.data
.p2align 2
Lready: .long 0
.text

; ids, once, with the first ocelot
Lids:
    LDG w9, Lready
    cbz w9, 1f
    ret
1:  ENTER
    mov w9, #1
    ADR x10, Lready
    str w9, [x10]
    LTYPES Ltl_chicken, Lnn_chicken
    LTYPES Ltl_turtle, Lnn_turtle
    LEAVE

; fin(EN*, LVL*, w2 reason, x3 PG*): the third and later ones of a pack are kittens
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

; shy(EN*) -> w0: it trusts nobody. Leaf
Lshy:
    ldrh w9, [x0, #LX_BITS]
    tst w9, #LXB_TRUSTS
    cset w0, eq
    ret

; landbaby(EN*, EN *turtle) -> w0: a young one out of the water. Leaf
Llandbaby:
    ldr w9, [x1, #EN_FLAGS]
    mov w10, #(EF2_BABY | EF2_INWATER)
    and w9, w9, w10
    cmp w9, #EF2_BABY
    cset w0, eq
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
; OcelotTemptGoal: a quick player scares it only while it does not trust them
GOALDEF _gl_ocelot_tempt, GF_MOVE | GF_LOOK, Lte_use, Lte_cont, Lte_start, Lte_stop, Lte_tick
    DOES Lte_use, _gl_tempt, GL_USE
    DOES Lte_start, _gl_tempt, GL_START
    DOES Lte_stop, _gl_tempt, GL_STOP
    DOES Lte_tick, _gl_tempt, GL_TICK
Lte_cont:
    ldrh w9, [x0, #LX_BITS]
    add x10, x3, #PT_SIZE
    tst w9, #LXB_TRUSTS
    csel x3, x3, x10, eq
    INNER _gl_tempt, GL_CONT
    br x9

; OcelotAttackGoal: the cat's, whose own bite is put off; the bite here has the ocelot's strength. State: the cat's
; counter, then i32 ticks to the next bite
.set OA_THEIRS, 0
.set OA_WAIT, 4
.set OA_FAR, 1000
GOALDEF _gl_ocelot_stalk, GF_MOVE | GF_LOOK | GF_EVERY, Loa_use, Loa_cont, 0, Loa_stop, Loa_tick
    DOES Loa_use, _gl_stalk, GL_USE
    DOES Loa_cont, _gl_stalk, GL_CONT
    DOES Loa_stop, _gl_stalk, GL_STOP
Loa_tick:
    ENTER TI_SIZE
    mov x19, x0
    mov x21, x2
    mov w9, #OA_FAR
    str w9, [x21, #OA_THEIRS]
    INNER _gl_stalk, GL_TICK
    blr x9
    ldr w9, [x21, #OA_THEIRS]
    cmp w9, #OA_FAR
    b.eq 9f                             ; nobody there
    ldr w9, [x21, #OA_WAIT]
    subs w9, w9, #1
    csel w9, w9, wzr, gt
    str w9, [x21, #OA_WAIT]
    cbnz w9, 9f
    mov x0, x19
    bl _ai_target
    mov x20, x0
    mov x1, sp
    bl _ai_info
    mov x0, x19
    add x1, sp, #TI_POS
    bl _land_dist2
    ldr s1, [x19, #EN_WIDTH]
    fadd s1, s1, s1
    fcvt d1, s1
    fmul d1, d1, d1
    fcmp d0, d1
    b.hi 9f
    mov w9, #20
    str w9, [x21, #OA_WAIT]
    LROW x9, x19
    ldr s0, [x9, #LS_ATTACK]
    mov x0, x19
    mov x1, x20
    bl _land_bite
9:  LEAVE

; custom(EN*, AI*): Ocelot.customServerAiStep: it crouches while it stalks and sprints while it rushes. Leaf
Lcustom:
    ldr w9, [x0, #EN_FLAGS]
    mov w10, #(EF2_SNEAK | EF2_SPRINT)
    bic w9, w9, w10
    ldr w10, [x1, #AI_MOP]
    cmp w10, #MOP_MOVE
    b.ne 1f
    ldr x10, [x1, #AI_MSPD]
    MOV64 x11, 0x3fe3333333333333       ; 0.6
    orr w12, w9, #EF2_SNEAK
    cmp x10, x11
    csel w9, w12, w9, eq
    MOV64 x11, 0x3ff547ae147ae148       ; 1.33
    orr w12, w9, #EF2_SPRINT
    cmp x10, x11
    csel w9, w12, w9, eq
1:  str w9, [x0, #EN_FLAGS]
    ret

; ---------------------------------------------------------------- the player's click
; click(EN*, w1 item, LVL*, SK*) -> PR_* or -1: Ocelot.mobInteract: a fish from close by while it comes for it
Lclick:
    ENTER
    mov x19, x0
    ldrh w9, [x0, #LX_BITS]
    tst w9, #LXB_TRUSTS
    b.ne 8f
    bl _land_is_food
    cbz w0, 8f
    mov x0, x19
    ADR x1, _gl_ocelot_tempt
    bl _ai_goal_running
    cbz w0, 8f
    ADR x1, _ai_player
    add x1, x1, #PV_POS
    mov x0, x19
    bl _land_dist2
    fmov d1, #9.0
    fcmp d0, d1
    b.pl 8f
    LRND 3
    mov w1, #40                         ; smoke
    cbnz w0, 1f
    ldrh w9, [x19, #LX_BITS]
    orr w9, w9, #LXB_TRUSTS
    strh w9, [x19, #LX_BITS]
    mov w1, #41                         ; hearts
1:  mov x0, x19
    bl _land_event
    mov w0, #PR_CONSUMED
    LEAVE
8:  mov w0, #-1
    LEAVE

; ---------------------------------------------------------------- saving
Lwrite:                                 ; (EN*, NW*)
    ENTER
    mov x20, x1
    ldrh w9, [x0, #LX_BITS]
    tst w9, #LXB_TRUSTS
    cset w2, ne
    LNUM _nbtw_byte, "Trusting"
    LEAVE
Lread:                                  ; (EN*, const NV*)
    ENTER
    mov x19, x0
    mov x0, x1
    CSTR x1, "Trusting"
    mov w2, #0
    bl _land_nbt_int
    tst w0, #0xff
    ldrh w9, [x19, #LX_BITS]
    and w10, w9, #~LXB_TRUSTS
    orr w9, w9, #LXB_TRUSTS
    csel w9, w9, w10, ne
    strh w9, [x19, #LX_BITS]
    LEAVE
