; The panda: seven genes, sits down to eat, lies on its back, rolls, sneezes. Ported from reference/horizon
; crates/horizon-client/src/mobs/panda.rs and horizon-gameplay/src/pandas.rs.
.set LAND_DEFS_ONLY, 1
.include "../animal_land.s"

; bits of LD_FLAGS
.set DF_SIT, LDF_SITTING
.set DF_UNHAPPY, LDF_A
.set DF_SNEEZE, LDF_B
.set DF_EATS, LDF_C
.set DF_SCARED, LDF_ANGRY
.set DF_ROLL, 1<<20
.set DF_BACK, 1<<21
.set DF_BAMBOO, 1<<22           ; gotBamboo
.set DF_BIT, 1<<23              ; didBite
.set DF_LOOKAT, 1<<24           ; PandaLookAtPlayerGoal.lookAt: the player
.set DF_SURE, 1<<25             ; what it holds always drops
.set DF_BUSY, DF_SIT | DF_BACK | DF_ROLL | DF_EATS
.set LX_MAIN, LX_OWN            ; u8 genes
.set LX_HIDDEN, LX_OWN+1
.set LX_EAT, LX_OWN+4           ; i32 EAT_COUNTER
.set LX_UNHAPPY, LX_OWN+8       ; i32 UNHAPPY_COUNTER
.set PU_ROLL, AI_USER           ; f64[2] rollDelta
.set PU_BREED, AI_USER+16       ; i32 age from which it may sulk again
.set G_LAZY, 1
.set G_WORRIED, 2
.set G_PLAYFUL, 3
.set G_BROWN, 4
.set G_WEAK, 5
.set G_AGGR, 6

    LAND_ROW _land_panda, "panda", "panda_food", "entity.panda.ambient", "entity.panda.hurt", "entity.panda.death", Lai_panda
    LAND_HOOKS new=Lpanda_new, finalize=Lpanda_fin, click=Lpanda_click, step=Lpanda_step, hurt=Lpanda_hurt, ambient=Lpanda_ambient, child=Lpanda_child, write=Lpanda_write, read=Lpanda_read, loot=Lpanda_loot
    LAND_NUM LSF_AGEABLE | LSF_ANIMAL | LSF_SCALE | LSF_FIRST, 120, 1.0, 0.5, 0.5, 0.28125

    .p2align 3
Lp_panic: .double 2.0                   ; the tag is filled in by Lids
    .quad 0, 0, 0, 0
.section __DATA,__const
.p2align 3
Lai_panda:
    .quad Lg_panda, Lt_panda
    .long SPF_ANIMAL | SPF_FLOAT, NAV_GROUND, MV_GROUND, LK_DEFAULT
    .float 0, 0, 0, 0, 0, 0, 0, 0
    .float 0, 0, 0, 0
    .quad Lm_panda, Lpanda_bite, 0, 0, Lpanda_move, 0, 0
    .space SP_SIZE - SP_STABLE - 8
Lm_panda:
    LMALUS PT_NEARFIRE, 16.0
    LMALUS PT_FIRE, -1.0
    .long -1, 0
.p2align 3
Lg_panda:
    GOAL 0, _gl_float
    GOAL 2, _gl_panda_panic, Lp_panic
    GOAL 2, _gl_panda_breed, Lp_breed
    GOAL 3, _gl_panda_melee, Lw_melee
    GOAL 4, _gl_tempt, Lp_tempt
    GOAL 6, _gl_avoid, Lp_player
    GOAL 6, _gl_avoid, Lp_monsters
    GOAL 7, _gl_panda_sit
    GOAL 8, _gl_panda_back
    GOAL 8, _gl_panda_sneeze
    GOAL 9, _gl_panda_look
    GOAL 10, _gl_look_around
    GOAL 12, _gl_panda_roll
    GOAL 13, _gl_follow_parent, Lp_follow
    GOAL 14, _gl_stroll, Lp_stroll
    GOALS_END
Lt_panda:
    GOAL 1, _gl_panda_hurt_by, Lp_hurtby
    GOALS_END
Lp_breed: .double 1.0
    .quad 0, _land_breed
Lw_melee: .quad _gl_melee, Lp_melee, Lacts, 0, 0
Lp_melee: .quad 0x3ff3333340000000      ; 1.2f
    .long GMLF_FOLLOW, 0
    .quad 0, 0
Lp_tempt: .double 1.0
    .quad _land_panda + LS_TEMPT, 0
    .double 0
Lp_player: .double 2.0, 2.0
    .float 8.0
    .long 1
    .quad 0, 0, Lavoids
Lp_monsters: .double 2.0, 2.0
    .float 4.0
    .long 0
    .quad Ltl_monsters, 0, Lavoids
Lp_follow: .double 1.25
    .quad 0, 0, 0, 0
Lp_stroll: .double 1.0
    .long 0, GSTF_DRY
    .float 0.001
    .long 0
    .quad 0, 0
Lp_hurtby: .long 1, 0
    .quad 0, 0, Laggressive
Lgenes: .quad Lgn0, Lgn1, Lgn2, Lgn3, Lgn4, Lgn5, Lgn6, 0
    LNAMES Lnn_monsters, zombie, husk, drowned, frostbite, zombie_villager, zombified_piglin, giant, skeleton, stray, bogged, parched, wither_skeleton, creeper, spider, cave_spider, enderman, endermite, silverfish, witch, pillager, vindicator, evoker, illusioner, ravager, vex, piglin, piglin_brute, zoglin, blaze, guardian, elder_guardian, breeze, creaking, warden, wither
.section __TEXT,__const
Lrolls: .byte 1, 2, 3, 5, 6, 5, 5, 5, 5, 4, 4, 0, 0, 0, 0, 0       ; Gene.getRandom, by a draw of 16
.section __TEXT,__cstring,cstring_literals
Lgn0: .asciz "normal"
Lgn1: .asciz "lazy"
Lgn2: .asciz "worried"
Lgn3: .asciz "playful"
Lgn4: .asciz "brown"
Lgn5: .asciz "weak"
Lgn6: .asciz "aggressive"

.zerofill __DATA,__bss,Ltl_monsters,160,2
.data
.p2align 2
Lready: .long 0
Lbamboo: .long -1               ; block
Lt_ground: .long -1             ; item tag
Ls_eat: .long -1                ; sounds
Ls_cant: .long -1
Ls_pre: .long -1
Ls_sneeze: .long -1
Ls_bite: .long -1
Ls_aggr: .long -1
Ls_worry: .long -1
.text

; ids, once, with the first panda
Lids:
    LDG w9, Lready
    cbz w9, 1f
    ret
1:  ENTER
    mov w9, #1
    ADR x10, Lready
    str w9, [x10]
    LFIND Lbamboo, _blk_find, "minecraft:bamboo"
    LTAG Lt_ground, 1, "minecraft:panda_eats_from_ground"
    LFIND Ls_eat, _snd_find, "minecraft:entity.panda.eat"
    LFIND Ls_cant, _snd_find, "minecraft:entity.panda.cant_breed"
    LFIND Ls_pre, _snd_find, "minecraft:entity.panda.pre_sneeze"
    LFIND Ls_sneeze, _snd_find, "minecraft:entity.panda.sneeze"
    LFIND Ls_bite, _snd_find, "minecraft:entity.panda.bite"
    LFIND Ls_aggr, _snd_find, "minecraft:entity.panda.aggressive_ambient"
    LFIND Ls_worry, _snd_find, "minecraft:entity.panda.worried_ambient"
    LTYPES Ltl_monsters, Lnn_monsters
    mov w0, #5                          ; damage types
    CSTR x1, "minecraft:panic_environmental_causes"
    bl _tag_find
    add w0, w0, #1
    ADR x9, Lp_panic
    str w0, [x9, #GPN_TAG]
    LEAVE

; ---------------------------------------------------------------- small questions
; bits of LD_FLAGS on and off. Clobber w9, w10
.macro DSET e, bits
    ldr w9, [\e, #LD_FLAGS]
    MOV32 w10, \bits
    orr w9, w9, w10
    str w9, [\e, #LD_FLAGS]
.endm
.macro DCLR e, bits
    ldr w9, [\e, #LD_FLAGS]
    MOV32 w10, \bits
    bic w9, w9, w10
    str w9, [\e, #LD_FLAGS]
.endm
; scared(EN*) -> w0: a worried one in a thunderstorm. Leaf
Lscared:
    ldr w9, [x0, #LD_D0]
    cmp w9, #G_WORRIED
    b.ne 1f
    b _land_thunder
1:  mov w0, #0
    ret
; acts(EN*) -> w0: canPerformAction. x0 is lost. Leaf but for x30
Lacts:
    ldr w9, [x0, #LD_FLAGS]
    MOV32 w10, DF_BUSY
    tst w9, w10
    b.ne 1f
    str x30, [sp, #-16]!
    bl Lscared
    eor w0, w0, #1
    ldr x30, [sp], #16
    ret
1:  mov w0, #0
    ret
Lavoids:
    ldr w9, [x0, #LD_D0]
    cmp w9, #G_WORRIED
    b.eq Lacts
    mov w0, #0
    ret
Laggressive:                            ; (EN*, EN *other)
    ldr w9, [x1, #LD_D0]
    cmp w9, #G_AGGR
    cset w0, eq
    ret
; shows(EN*): the gene both together show, and what follows from it: Panda.setAttributes. Leaf
Lshows:
    ldrb w9, [x0, #LX_MAIN]
    ldrb w10, [x0, #LX_HIDDEN]
    sub w11, w9, #G_BROWN               ; brown and weak are recessive
    cmp w11, #1
    ccmp w9, w10, #4, ls
    csel w9, w9, wzr, eq
    str w9, [x0, #LD_D0]
    cmp w9, #G_WEAK
    b.ne 2f
    fmov s0, #10.0
    str s0, [x0, #EN_MAXHP]
    ldr s1, [x0, #EN_HEALTH]
    fminnm s1, s1, s0
    str s1, [x0, #EN_HEALTH]
2:  cmp w9, #G_LAZY
    b.ne 3f
    ldr x10, [x0, #EN_AI]
    cbz x10, 3f
    LFS s0, 0x3d8f5c29                  ; 0.07f
    fcvt d0, s0
    str d0, [x10, #AI_SPEEDATTR]
3:  ret
; rest(x19) -> w0: what sitting and lying down ask on every check
Lrest:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.ne 8f
    ldr w9, [x19, #LD_D0]
    cmp w9, #G_LAZY
    b.eq 1f
    LRND 300
    cmp w0, #1
    b.eq 8f
1:  LRND 1000
    cmp w0, #1
    cset w0, ne
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #16
    ret
; trysit(x19): tryToSit
Ltrysit:
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.ne 1f
    str wzr, [x19, #EN_MOVE+8]
    DSET x19, DF_SIT
    mov x0, x19
    b _nav_stop
1:  ret
; eat(x19, w0 counter). Leaf
Leat:
    STW w0, x19, LX_EAT
    ldr w9, [x19, #LD_FLAGS]
    cmp w0, #0
    cset w0, gt
    bfi w9, w0, #15, #1                 ; DF_EATS
    str w9, [x19, #LD_FLAGS]
    ret
; food(x19, d0 range) -> EN* or 0: the first item about that it eats from the ground
Lfoodnear:
    mov x0, x19
    ADR x1, Lground
    fmov d1, d0
    b _land_any
Lground:                                ; (EN*, EN *it)
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    bl _land_loose
    cbz w0, 9f
    LDG w0, Lt_ground
    tbnz w0, #31, 8f
    ldr x1, [sp, #16]
    ldr w1, [x1, #EN_STACK + SK_ITEM]
    bl _tag_has
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- control and bite
Lpanda_move:                            ; (EN*, AI*)
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl Lacts
    mov w9, w0
    ldp x0, x1, [sp, #16]
    ldp x29, x30, [sp], #32
    cbz w9, 1f
    b _ai_move
1:  ret
; bite(EN*, who)
Lpanda_bite:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr w9, [x0, #LD_D0]
    cmp w9, #G_AGGR
    b.eq 1f
    DSET x19, DF_BIT
1:  LROW x9, x19
    ldr s0, [x9, #LS_ATTACK]
    bl _land_bite
    cbz w0, 2f
    LSAY x19, Ls_bite
    mov w0, #1
2:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- goals
    LWRAP _gl_panda_melee, GF_MOVE | GF_LOOK | GF_EVERY

; an inner goal's function with the arguments as they are
.macro INNER goal, off
    ADR x9, \goal
    ldr x9, [x9, #\off]
.endm
.macro DOES name, goal, off
\name:
    INNER \goal, \off
    cbz x9, 1f
    br x9
1:  ret
.endm

; PandaPanicGoal: the environment only, and sitting down ends it
GOALDEF _gl_panda_panic, GF_MOVE, Lpan_use, Lpan_cont, Lpan_start, Lpan_stop, Lpan_tick
    DOES Lpan_use, _gl_panic, GL_USE
    DOES Lpan_start, _gl_panic, GL_START
    DOES Lpan_stop, _gl_panic, GL_STOP
    DOES Lpan_tick, _gl_panic, GL_TICK
Lpan_cont:
    ldr w9, [x0, #LD_FLAGS]
    tst w9, #DF_SIT
    b.ne 1f
    INNER _gl_panic, GL_CONT
    br x9
1:  stp x29, x30, [sp, #-16]!
    bl _nav_stop
    mov w0, #0
    ldp x29, x30, [sp], #16
    ret

; PandaBreedGoal: no young without bamboo about; it sulks at the player instead
GOALDEF _gl_panda_breed, GF_MOVE | GF_LOOK, Lbr_use, Lbr_cont, Lbr_start, Lbr_stop, Lbr_tick
    DOES Lbr_cont, _gl_breed, GL_CONT
    DOES Lbr_start, _gl_breed, GL_START
    DOES Lbr_stop, _gl_breed, GL_STOP
    DOES Lbr_tick, _gl_breed, GL_TICK
Lbr_use:
    LBEGIN
    INNER _gl_breed, GL_USE
    blr x9
    cbz w0, 9f
    LDW w9, x19, LX_UNHAPPY
    cbnz w9, 8f
    mov x0, x19
    bl _land_feet
    sub w23, w1, #7                     ; x, y, z
    mov w24, w2
    sub w25, w3, #7
    mov w26, #0                         ; 3 up, 15 by 15
1:  mov w9, #225
    udiv w10, w26, w9
    msub w11, w10, w9, w26
    mov w9, #15
    udiv w12, w11, w9
    msub w13, w12, w9, w11
    mov x0, x19
    add w1, w23, w12
    add w2, w24, w10
    add w3, w25, w13
    bl _land_block
    LDG w9, Lbamboo
    cmp w1, w9
    b.eq 7f
    add w26, w26, #1
    cmp w26, #675
    b.lo 1b
    LDW w9, x20, PU_BREED
    ldr w10, [x19, #EN_AGE]
    cmp w9, w10
    b.gt 8f
    add w10, w10, #600
    STW w10, x20, PU_BREED
    mov w9, #32
    STW w9, x19, LX_UNHAPPY
    DCLR x19, DF_LOOKAT
    DSET x19, DF_UNHAPPY
    mov x0, x19
    fmov d0, #8.0
    bl _ai_sees_player
    cbz w0, 9f
    DSET x19, DF_LOOKAT
8:  mov w0, #0
    b 9f
7:  mov w0, #1
9:  LEAVE

; PandaHurtByTargetGoal: bamboo or one bite settles it
GOALDEF _gl_panda_hurt_by, GF_TARGET, Lhb_use, Lhb_cont, Lhb_start, Lhb_stop, 0
    DOES Lhb_use, _gl_hurt_by, GL_USE
    DOES Lhb_start, _gl_hurt_by, GL_START
    DOES Lhb_stop, _gl_hurt_by, GL_STOP
Lhb_cont:
    ldr w9, [x0, #LD_FLAGS]
    MOV32 w10, (DF_BAMBOO | DF_BIT)
    tst w9, w10
    b.ne 1f
    INNER _gl_hurt_by, GL_CONT
    br x9
1:  stp x29, x30, [sp, #-16]!
    mov x1, #0
    bl _ai_set_target
    mov w0, #0
    ldp x29, x30, [sp], #16
    ret

; PandaSitGoal. State: i32 cooldown
GOALDEF _gl_panda_sit, GF_MOVE, Lsit_use, Lsit_cont, Lsit_start, Lsit_stop, Lsit_tick
Lsit_use:
    LBEGIN
    ldr w9, [x21]
    ldr w10, [x19, #EN_AGE]
    cmp w9, w10
    b.gt 8f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.ne 8f
    tst w9, #EF2_INWATER
    b.ne 8f
    mov x0, x19
    bl Lacts
    cbz w0, 9f
    LDW w9, x19, LX_UNHAPPY
    cmp w9, #0
    b.gt 8f
    ldr w9, [x19, #EN_EQUIP + SK_ITEM]
    cbnz w9, 7f
    ldr w9, [x19, #EN_FLAGS]            ; Goal selection can run again on tick two, before the first downward move lands.
    tst w9, #EF2_GROUND                 ; Ground navigation would fail, leaving the sit goal running without a path.
    b.eq 8f
    ldr w9, [x19, #EN_AGE]              ; Horizon first looks for loose food after the mobs' first tick.
    cmp w9, #1
    b.le 8f
    fmov d0, #6.0
    bl Lfoodnear
    cbz x0, 9f
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE
Lsit_cont:
Lback_cont:
    LBEGIN
    bl Lrest
    LEAVE
Lsit_tick:
    LBEGIN
    ldr w9, [x19, #LD_FLAGS]
    tst w9, #DF_SIT
    b.ne 9f
    ldr w9, [x19, #EN_EQUIP + SK_ITEM]
    cbz w9, 9f
    bl Ltrysit
9:  LEAVE
Lsit_start:
    LBEGIN
    str wzr, [x21]
    ldr w9, [x19, #EN_EQUIP + SK_ITEM]
    cbz w9, 1f
    bl Ltrysit
    b 9f
1:  fmov d0, #8.0
    bl Lfoodnear
    cbz x0, 9f
    mov x1, x0
    mov x0, x19
    mov w2, #0
    LFD d0, 0x3ff3333340000000          ; 1.2f
    bl _nav_move_who
9:  LEAVE
Lsit_stop:
    LBEGIN
    ldr w9, [x19, #EN_EQUIP + SK_ITEM]
    cbz w9, 1f
    mov x0, x19
    bl _land_drop_hand
    ldr w9, [x19, #LD_D0]
    mov w1, #150
    mov w10, #50
    cmp w9, #G_LAZY
    csel w1, w10, w1, eq
    add x0, x19, #EN_RNG
    bl _lr_bound
    add w0, w0, #10
    mov w9, #20
    ldr w10, [x19, #EN_AGE]
    madd w9, w0, w9, w10
    str w9, [x21]
1:  DCLR x19, DF_SIT
    LEAVE

; PandaLieOnBackGoal. State: i32 cooldown
GOALDEF _gl_panda_back, 0, Lback_use, Lback_cont, Lback_start, Lback_stop, 0
Lback_use:
    LBEGIN
    ldr w9, [x21]
    ldr w10, [x19, #EN_AGE]
    cmp w9, w10
    b.ge 8f
    ldr w9, [x19, #LD_D0]
    cmp w9, #G_LAZY
    b.ne 8f
    mov x0, x19
    bl Lacts
    cbz w0, 9f
    LRND 200
    cmp w0, #1
    cset w0, eq
    b 9f
8:  mov w0, #0
9:  LEAVE
Lback_start:
    DSET x0, DF_BACK
    str wzr, [x2]
    ret
Lback_stop:
    DCLR x0, DF_BACK
    ldr w9, [x0, #EN_AGE]
    add w9, w9, #200
    str w9, [x2]
    ret

; PandaSneezeGoal
GOALDEF _gl_panda_sneeze, 0, Lsnz_use, Lno, Lsnz_start, 0, 0
Lsnz_use:
    LBEGIN
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.eq 8f
    mov x0, x19
    bl Lacts
    cbz w0, 9f
    ldr w9, [x19, #LD_D0]
    cmp w9, #G_WEAK
    b.ne 1f
    LRND 250
    cmp w0, #1
    b.eq 9f
1:  mov w1, #3000
    add x0, x19, #EN_RNG
    bl _lr_bound
    cmp w0, #1
    cset w0, eq
    b 9f
8:  mov w0, #0
9:  LEAVE
Lsnz_start:
    DSET x0, DF_SNEEZE
    ret
Lno:
    mov w0, #0
    ret

; PandaLookAtPlayerGoal. State: i32 lookTime
GOALDEF _gl_panda_look, GF_LOOK, Llk_use, Llk_cont, Llk_start, Llk_stop, Llk_tick
Llk_use:
    LBEGIN
    LFLOAT
    LFS s1, 0x3ca3d70a                  ; 0.02f
    fcmp s0, s1
    b.pl 8f
    ldr w9, [x19, #LD_FLAGS]
    tbnz w9, #24, 1f                    ; DF_LOOKAT
    ADR x9, _ai_player                  ; not one that rides it
    ldr w9, [x9, #PV_VEHICLE]
    ldr w10, [x19, #EN_ID]
    cmp w9, w10
    ccmp w9, #0, #4, eq
    b.ne 1f
    mov x0, x19
    fmov d0, #6.0
    bl _ai_sees_player
    cbz w0, 1f
    DSET x19, DF_LOOKAT
1:  mov x0, x19
    bl Lacts
    ldr w9, [x19, #LD_FLAGS]
    and w0, w0, w9, lsr #24
    b 9f
8:  mov w0, #0
9:  LEAVE
; it(x19, x1 TI*) -> w0: the player it looks at, alive
Llk_it:
    ldr w9, [x19, #LD_FLAGS]
    tbz w9, #24, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    mov x0, #1
    bl _ai_info
    cbz w0, 2f
    ldr x1, [sp, #16]
    ldr w0, [x1, #TI_FLAGS]
    and w0, w0, #TIF_ALIVE
2:  ldp x29, x30, [sp], #32
    ret
1:  mov w0, #0
    ret
Llk_cont:
    LBEGIN TI_SIZE
    mov x1, sp
    bl Llk_it
    cbz w0, 9f
    mov x0, x19
    mov x1, sp
    bl _land_dist2
    LFD d1, 0x4042000000000000          ; 36.0
    fcmp d0, d1
    ldr w9, [x21]
    ccmp w9, #0, #4, ls
    cset w0, gt
9:  LEAVE
Llk_start:
    LBEGIN
    LRND 40
    add w0, w0, #41                     ; reducedTickDelay(40 + it)
    lsr w0, w0, #1
    str w0, [x21]
    LEAVE
Llk_stop:
    DCLR x0, DF_LOOKAT
    ret
Llk_tick:
    LBEGIN TI_SIZE
    mov x1, sp
    bl Llk_it
    cbz w0, 9f
    mov x0, x19
    mov x1, sp
    bl _land_look_eyes
    ldr w9, [x21]
    sub w9, w9, #1
    str w9, [x21]
9:  LEAVE

; PandaRollGoal
GOALDEF _gl_panda_roll, GF_MOVE | GF_LOOK | GF_JUMP | GF_NOINT, Lroll_use, Lno, Lroll_start, 0, 0
Lroll_use:
    LBEGIN 16
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.eq 8f
    ldr w10, [x19, #LD_D0]
    cmp w10, #G_PLAYFUL
    b.eq 1f
    tst w9, #EF2_BABY
    b.eq 8f
1:  mov x0, x19
    bl Lacts
    cbz w0, 9f
    bl Lfacing
    mov x0, x19
    stp s0, s1, [sp]
    bl _land_feet
    ldp s0, s1, [sp]
    fmov s2, #0.5
    fabs s3, s0
    fcmp s3, s2
    b.le 2f
    fcmp s0, #0.0
    mov w9, #1
    cneg w9, w9, mi
    add w1, w1, w9
2:  fabs s3, s1
    fcmp s3, s2
    b.le 3f
    fcmp s1, #0.0
    mov w9, #1
    cneg w9, w9, mi
    add w3, w3, w9
3:  sub w2, w2, #1
    bl _land_block
    ldr w9, [x2, #ST_FLAGS]
    tst w9, #SF_AIR
    b.ne 7f
    ldr w9, [x19, #LD_D0]
    cmp w9, #G_PLAYFUL
    b.ne 4f
    LRND 30
    cmp w0, #1
    b.eq 9f
4:  LRND 250
    cmp w0, #1
    cset w0, eq
    b 9f
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE
Lroll_start:
    DSET x0, DF_ROLL
    ret
; facing(x19) -> s0 x, s1 z: where its yaw points
Lfacing:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr s0, [x19, #EN_YAW]
    LFS s1, 0x3c8efa35                  ; pi / 180
    fmul s0, s0, s1
    str s0, [sp, #16]
    fcvt d0, s0
    bl _jm_sin
    fneg s0, s0
    ldr s1, [sp, #16]
    str s0, [sp, #16]
    fcvt d0, s1
    bl _jm_cos
    fmov s1, s0
    ldr s0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- its life
Lpanda_new:
    ENTER
    mov x19, x0
    bl Lids
    DSET x19, LDF_PICKUP
    LEAVE

Lpanda_hurt:                            ; anything gets it up
    DCLR x0, DF_SIT
    mov w0, #1
    ret

Lpanda_ambient:
    ldr w9, [x0, #LD_D0]
    LROW x10, x0
    ldr w0, [x10, #LS_SND]
    cmp w9, #G_AGGR
    b.ne 1f
    LDG w0, Ls_aggr
1:  cmp w9, #G_WORRIED
    b.ne 2f
    LDG w0, Ls_worry
2:  ret

; step(EN*): Panda.tick after its super, then what it picks up (tick_pandas)
Lpanda_step:
    ENTER TI_SIZE
    mov x19, x0
    bl Lscared
    mov w21, w0
    ldr w9, [x19, #LD_D0]
    cmp w9, #G_WORRIED
    b.ne 2f
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #4, #1                 ; EF2_INWATER
    bics wzr, w21, w9
    b.eq 1f
    DSET x19, DF_SIT
    mov w0, #0
    bl Leat
    b 2f
1:  ldr w9, [x19, #LD_FLAGS]
    tst w9, #DF_EATS
    b.ne 2f
    DCLR x19, DF_SIT
2:  ldr x9, [x19, #EN_TARGET]
    cbnz x9, 3f
    DCLR x19, (DF_BAMBOO | DF_BIT)
3:  LDW w22, x19, LX_UNHAPPY
    cmp w22, #0
    b.le 5f
    mov x0, x19
    bl _ai_target
    cbz x0, 4f
    mov x1, sp
    bl _ai_info
    cbz w0, 4f
    mov x0, x19
    ldr d0, [sp, #TI_POS]
    ldr d1, [sp, #TI_EYEY]
    ldr d2, [sp, #TI_POS+16]
    LFS s3, 0x42b40000                  ; 90
    fmov s4, s3
    bl _ai_turn_to
4:  cmp w22, #29
    ccmp w22, #14, #4, ne
    b.ne 41f
    LSAY x19, Ls_cant
41: subs w22, w22, #1
    STW w22, x19, LX_UNHAPPY
    b.ne 5f
    DCLR x19, DF_UNHAPPY
5:  ldr w9, [x19, #LD_FLAGS]
    tst w9, #DF_SNEEZE
    b.eq 7f
    ldr w9, [x19, #LD_D1]
    add w9, w9, #1
    str w9, [x19, #LD_D1]
    cmp w9, #20
    b.gt 6f
    cmp w9, #1
    b.ne 7f
    LSAY x19, Ls_pre
    b 7f
6:  bl Lsneezed
7:  ldr w9, [x19, #LD_FLAGS]
    MOV32 w10, DF_ROLL
    tst w9, w10
    b.eq 71f
    bl Lroll
    b 72f
71: str wzr, [x19, #LD_D7]
72: ldr w9, [x19, #LD_FLAGS]
    bfi w9, w21, #12, #1                ; DF_SCARED
    str w9, [x19, #LD_FLAGS]
    tst w9, #DF_SIT
    b.eq 73f
    str wzr, [x19, #EN_PITCH]
73: ; sit, back and roll amounts
    ubfx w1, w9, #7, #1
    add x2, x19, #LD_D4
    bl Lamount
    ubfx w1, w9, #21, #1
    add x2, x19, #LD_D5
    bl Lamount
    ubfx w1, w9, #20, #1
    ldr w10, [x19, #EN_FLAGS]           ; a cub's roll moves no limbs
    tst w10, #EF2_BABY
    csel w1, w1, wzr, eq
    add x2, x19, #LD_D6
    bl Lamount
    bl Leating
    bl Lpickup
    LEAVE
; amount(w1 on, x2 f32*). Leaf, keeps w9
Lamount:
    ldr s0, [x2]
    cbz w1, 1f
    LFS s1, 0x3e19999a                  ; 0.15f
    fadd s0, s0, s1
    fmov s1, #1.0
    fminnm s0, s0, s1
    b 2f
1:  LFS s1, 0x3e428f5c                  ; 0.19f
    fsub s0, s0, s1
    movi d1, #0
    fmaxnm s0, s0, s1
2:  str s0, [x2]
    ret

; sneezed(x19): afterSneeze: the sound, a start for the grown ones about, now and then a slime ball
Lsneezed:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    DCLR x19, DF_SNEEZE
    str wzr, [x19, #LD_D1]
    LSAY x19, Ls_sneeze
    mov x0, x19
    ADR x1, Lstart
    fmov d0, #10.0
    fmov d1, #10.0
    bl _land_any
    ADR x9, _passive_mob_drops
    ldr w9, [x9]
    cbz w9, 1f
    mov x0, x19
    CSTR x1, "minecraft:gameplay/panda_sneeze"
    bl _land_gift
1:  ldp x29, x30, [sp], #16
    ret
; start(EN*, EN *it) -> 0: a grown panda on the ground that has nothing to do jumps
Lstart:
    ldr w9, [x0, #EN_TYPE]
    ldr w10, [x1, #EN_TYPE]
    cmp w9, w10
    b.ne 9f
    ldr w9, [x1, #EN_FLAGS]
    mov w10, #(EF2_BABY | EF2_GROUND | EF2_INWATER)
    and w9, w9, w10
    cmp w9, #EF2_GROUND
    b.ne 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    mov x0, x1
    bl Lacts
    cbz w0, 8f
    ldr x0, [sp, #16]
    bl _ent_jump
8:  ldp x29, x30, [sp], #32
9:  mov w0, #0
    ret

; roll(x19): handleRoll
Lroll:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x20, [sp, #16]
    LAI x20, x19
    ldr w9, [x19, #LD_D7]
    add w9, w9, #1
    str w9, [x19, #LD_D7]
    cmp w9, #32
    b.le 1f
    DCLR x19, DF_ROLL
    b 9f
1:  cmp w9, #1
    b.ne 3f
    bl Lfacing
    LFS s2, 0x3e4ccccd                  ; 0.2f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.eq 2f
    LFS s2, 0x3dcccccd                  ; 0.1f
2:  fmul s0, s0, s2
    fmul s1, s1, s2
    fcvt d0, s0
    fcvt d1, s1
    ldr d2, [x19, #EN_VEL]
    ldr d3, [x19, #EN_VEL+16]
    fadd d0, d0, d2
    fadd d1, d1, d3
    LSTP d0, d1, x20, PU_ROLL
    LFD d2, 0x3fd147ae147ae148          ; 0.27
    b 8f
3:  cmp w9, #7
    ccmp w9, #15, #4, ne
    ccmp w9, #23, #4, ne
    ldr d2, [x19, #EN_VEL+8]
    b.eq 4f
    LLDP d0, d1, x20, PU_ROLL
    b 8f
4:  ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.eq 5f
    LFD d2, 0x3fd147ae147ae148
5:  movi d0, #0
    movi d1, #0
8:  stp d0, d2, [x19, #EN_VEL]
    str d1, [x19, #EN_VEL+16]
9:  ldr x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; eating(x19): handleEating
Leating:
    ENTER 16
    ldr w20, [x19, #EN_EQUIP + SK_ITEM]
    ldr w22, [x19, #LD_FLAGS]
    tst w22, #DF_EATS
    b.ne 1f
    cbz w20, 2f
    tst w22, #DF_SIT
    b.eq 2f
    tst w22, #DF_SCARED
    b.ne 99f
    LRND 80
    cmp w0, #1
    b.ne 99f
    mov w0, #1
    bl Leat
    b 3f
1:  cbz w20, 2f
    tst w22, #DF_SIT
    b.ne 3f
2:  mov w0, #0
    bl Leat
    b 99f
3:  LDW w21, x19, LX_EAT
    mov w9, #5
    udiv w10, w21, w9
    msub w10, w10, w9, w21
    cbnz w10, 6f
    LRND 2                              ; a bite
    scvtf s0, w0
    fmov s1, #0.5
    fmul s0, s0, s1
    fadd s0, s0, s1
    str s0, [sp]
    LFLOAT
    str s0, [sp, #4]
    LFLOAT
    ldr s1, [sp, #4]
    fsub s0, s1, s0
    LFS s1, 0x3e4ccccd                  ; 0.2f
    fmul s0, s0, s1
    fmov s1, #1.0
    fadd s1, s0, s1
    ldr s0, [sp]
    mov x0, x19
    LDG w1, Ls_eat
    bl _land_play
    mov w23, #36                        ; six crumbs of six draws
4:  LFLOAT
    subs w23, w23, #1
    b.ne 4b
6:  cmp w21, #80
    b.le 8f
    LRND 20
    cmp w0, #1
    b.ne 8f
    cmp w21, #100
    b.le 7f
    LDG w0, Lt_ground
    tbnz w0, #31, 7f
    mov w1, w20
    bl _tag_has
    cbz w0, 7f
    add x0, x19, #EN_EQUIP              ; eaten
    bl _item_clear
    DCLR x19, (DF_SIT | DF_SURE)
7:  mov w0, #0
    bl Leat
    b 99f
8:  add w0, w21, #1
    bl Leat
99: LEAVE

; pickup(x19): Mob.aiStep's looting, whole stacks of what it eats from the ground
Lpickup:
    ldr w9, [x19, #EN_EQUIP + SK_ITEM]
    cbnz w9, 9f
    ldr w9, [x19, #LD_FLAGS]
    tst w9, #LDF_PICKUP
    b.eq 9f
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 9f
    ADR x9, _ai_world
    ldr w9, [x9, #AW_FLAGS]
    tst w9, #AWF_GRIEF
    b.eq 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov x0, x19
    ADR x1, Lground
    fmov d0, #1.0
    movi d1, #0
    bl _land_any
    str x0, [sp, #16]
    cbz x0, 8f
    mov x1, x19
    bl _land_picked
    ldr x0, [sp, #16]
    add x1, x0, #EN_STACK
    add x0, x19, #EN_EQUIP
    bl _item_copy
    ldr x0, [sp, #16]
    bl _ent_remove
    DSET x19, DF_SURE
8:  ldp x29, x30, [sp], #32
9:  ret

; loot(EN*, LE*, w2 LC_FLAGS): what it holds: always when it picked it up, else at 0.085 for a player
Lpanda_loot:
    cbz w2, 9f
    ldr w9, [x0, #EN_EQUIP + SK_ITEM]
    cbz w9, 9f
    ldr w9, [x0, #LD_FLAGS]
    ubfx w9, w9, #25, #1                ; DF_SURE
    ubfx w10, w2, #1, #1                ; LCF_PLAYER
    orr w10, w10, w9
    cbz w10, 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    str w9, [sp, #24]
    add x0, x0, #EN_RNG
    bl _lr_float
    ldr w9, [sp, #24]
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    cbnz w9, 1f
    LFS s1, 0x3dae147b                  ; 0.085f
    fcmp s0, s1
    b.pl 9f
1:  b _land_drop_hand
9:  ret

; click(EN*, w1 item, LVL*, SK*) -> PR_*: Panda.mobInteract
Lpanda_click:
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x3
    ldr w22, [x19, #LD_FLAGS]
    tst w22, #DF_SCARED
    b.ne 8f
    tbz w22, #21, 1f                    ; on its back: up
    DCLR x19, DF_BACK
    mov w0, #PR_HANDLED
    b 9f
1:  bl _land_is_food
    cbz w0, 81f
    ldr x9, [x19, #EN_TARGET]
    cbz x9, 2f
    DSET x19, DF_BAMBOO
2:  ldr w9, [x19, #LX_AGE]
    tbnz w9, #31, 3f
    mov x0, x19
    bl _land_takes_food
    cbz w0, 4f
3:  mov x0, x19
    bl _land_feed
    cbz w0, 8f
    b 7f
4:  tst w22, #DF_SIT                    ; not hungry for love: it sits down with it
    b.ne 8f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.ne 8f
    bl Ltrysit
    mov w0, #1
    bl Leat
    ldr w9, [x19, #EN_EQUIP + SK_ITEM]
    cbz w9, 6f
    ADR x9, _ai_player
    ldr w9, [x9, #PV_FLAGS]
    tst w9, #TIF_CREATIVE
    b.ne 5f
    ldr x0, [x19, #EN_LEVEL]
    add x1, x19, #EN_EQUIP
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _ent_drop
    cbz x0, 5f
    LFD d0, 0x3fc999999999999a          ; 0.2
    str xzr, [x0, #EN_VEL]
    str d0, [x0, #EN_VEL+8]
    str xzr, [x0, #EN_VEL+16]
5:  add x0, x19, #EN_EQUIP
    bl _item_clear
6:  add x0, x19, #EN_EQUIP
    mov w1, w20
    mov w2, #1
    bl _item_set
7:  mov w0, #PR_CONSUMED
    b 9f
81: mov w0, #-1                         ; a golden dandelion may still do something
    b 9f
8:  mov w0, #PR_PASS
9:  LEAVE

; ---------------------------------------------------------------- where it comes from
; gene(LR*) -> w0: Gene.getRandom
Lgene:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, #16
    bl _lr_bound
    ADR x9, Lrolls
    ldrb w0, [x9, w0, uxtw]
    ldp x29, x30, [sp], #16
    ret
; fin(EN*, LVL*, w2 reason, x3 PG*)
Lpanda_fin:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x3
    add x0, x20, #LVL_RNG
    bl Lgene
    strb w0, [x19, #LX_MAIN]
    add x0, x20, #LVL_RNG
    bl Lgene
    strb w0, [x19, #LX_HIDDEN]
    mov x0, x19
    bl Lshows
    mov x0, x21
    mov w1, #1
    LFS s0, 0x3e4ccccd                  ; 0.2f
    bl _land_fin_group
    mov x0, x19
    mov x1, x20
    mov x3, x21
    bl _land_fin_age
    LEAVE
; child(EN *child, EN *parent, EN *partner): a gene from each, one in 32 a new one. All from its own random
Lpanda_child:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    add x0, x19, #EN_RNG
    bl _lr_bool
    cmp w0, #0
    csel x22, x20, x21, ne              ; who gives the main gene
    csel x23, x21, x20, ne
    mov x0, x22
    bl Loneof
    mov w24, w0
    mov x0, x23
    bl Loneof
    mov w25, w0
    LRND 32
    cbnz w0, 1f
    add x0, x19, #EN_RNG
    bl Lgene
    mov w24, w0
1:  LRND 32
    cbnz w0, 2f
    add x0, x19, #EN_RNG
    bl Lgene
    mov w25, w0
2:  strb w24, [x19, #LX_MAIN]
    strb w25, [x19, #LX_HIDDEN]
    mov x0, x19
    bl Lshows
    ldr s0, [x19, #EN_MAXHP]
    str s0, [x19, #EN_HEALTH]
    LEAVE
; oneof(x0 EN *of) -> w0: one of its two genes, by the child's random
Loneof:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldrb w9, [x0, #LX_MAIN]
    ldrb w10, [x0, #LX_HIDDEN]
    stp w9, w10, [sp, #16]
    add x0, x19, #EN_RNG
    bl _lr_bool
    ldp w9, w10, [sp, #16]
    cmp w0, #0
    csel w0, w9, w10, ne
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- saving
Lpanda_write:
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x21, Lgenes
    ldrb w9, [x19, #LX_MAIN]
    ldr x2, [x21, x9, lsl #3]
    LNUM _nbtw_string, "MainGene"
    ldrb w9, [x19, #LX_HIDDEN]
    ldr x2, [x21, x9, lsl #3]
    LNUM _nbtw_string, "HiddenGene"
    LEAVE
Lpanda_read:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, x20
    CSTR x1, "MainGene"
    ADR x2, Lgenes
    bl _land_nbt_name
    bic w0, w0, w0, asr #31             ; unknown: normal
    strb w0, [x19, #LX_MAIN]
    mov x0, x20
    CSTR x1, "HiddenGene"
    ADR x2, Lgenes
    bl _land_nbt_name
    bic w0, w0, w0, asr #31
    strb w0, [x19, #LX_HIDDEN]
    mov x0, x19
    bl Lshows
    LEAVE
