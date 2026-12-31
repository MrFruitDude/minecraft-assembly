; The turtle: swims far, comes home with her egg, digs it into the sand of her beach.
; Ported from reference/horizon crates/horizon-client/src/mobs/turtle.rs, TurtleBreedGoal and TurtlePanicGoal of
; mobs/goals.rs, the turtle's arms of mobs/ai.rs and mobs/finalize.rs.
.set LAND_DEFS_ONLY, 1
.include "../animal_land.s"
.include "ge.inc"

.set LX_HOME, LX_OWN            ; i32[3] homePos
.set LX_DIG, LX_OWN+12          ; i32 layEggCounter
.set LXB_GOING, LXB_USER        ; goingHome
.set LXB_TRAVEL, LXB_USER*2     ; it has a travelPos
.set LDF_LAYING, LDF_A
.set LDF_EGG, LDF_B

    LAND_ROW _land_turtle, "turtle", "turtle_food", "entity.turtle.ambient_land", "entity.turtle.hurt", "entity.turtle.death", Lai_turtle
    LAND_HOOKS new=Lnew, finalize=Lfin, click=Lclick, step=Lstep, hsound=Lhsound, ambient=Lambient, grown=Lgrown, write=Lwrite, read=Lread
    LAND_NUM LSF_AGEABLE | LSF_ANIMAL | LSF_SCALE, 200, 1.0, 0.3, 0.3, 0

.section __DATA,__const
.p2align 3
Lai_turtle:
    .quad Lg_turtle, 0
    .long SPF_ANIMAL, NAV_AMPHI, MV_GROUND, LK_DEFAULT
    .space SP_MALUS - SP_MP
    .quad Lm_turtle, 0, Lwalkval, 0, Lmove, 0, Lstable
    .space SP_SIZE - SP_STABLE - 8
Lm_turtle:
    LMALUS PT_NEARFIRE, 16.0
    LMALUS PT_FIRE, -1.0
    LMALUS PT_WATER, 0.0
    LMALUS PT_DOORIRON, -1.0
    LMALUS PT_DOORWOOD, -1.0
    LMALUS PT_DOOROPEN, -1.0
    .long -1, 0
.p2align 3
Lg_turtle:
    GOAL 0, _gl_panic, Lp_panic
    GOAL 1, _gl_turtle_breed, Lw_breed
    GOAL 1, _gl_turtle_lay, Lw_lay
    GOAL 2, _gl_tempt, Lp_tempt
    GOAL 3, _gl_turtle_water, Lp_water
    GOAL 4, _gl_turtle_home
    GOAL 7, _gl_turtle_travel
    GOAL 8, _gl_look_player, Lp_look
    GOAL 9, _gl_turtle_stroll, Lw_stroll
    GOALS_END
Lp_panic: .double 1.2
    .long 7, 0
Lw_breed: .quad _gl_breed, Lp_breed, Lnoegg, 0, 0
Lp_breed: .double 1.0
    .quad 0, Lbred
Lw_lay: .quad _gl_walk_block, Lp_lay, Lmother, 0, 1
Lp_lay: .double 1.0
    .long 16, 1
    .quad Lsandy, Ldig, 0, 0
Lp_tempt: .double 1.1
    .quad _land_turtle + LS_TEMPT, 0, 0
Lp_water: .double 1.0                   ; as those of _gl_walk_block, which starts it
    .long 24, 1
    .quad Liswater, 0, 0, 0
Lp_look: .float 8.0, 0
    .long 0, 0
    .quad 0
Lw_stroll: .quad _gl_stroll, Lp_stroll, Lidle, 0, 0
Lp_stroll: .double 1.0
    .long 100, 0
    .space 24
    LWRAP _gl_turtle_breed, GF_MOVE | GF_LOOK
    LWRAP _gl_turtle_lay, GF_MOVE | GF_JUMP | GF_EVERY
    LWRAP _gl_turtle_stroll, GF_MOVE
.data
.p2align 2
Lready: .long 0
Lwater: .long -1                        ; blocks
Legg: .long -1                          ; block state
Lt_sand: .long -1                       ; block tag
Ls_lay: .long -1                        ; sounds
Ls_bhurt: .long -1
Ls_bdeath: .long -1
.text

; ids, once, with the first turtle
Lids:
    LDG w9, Lready
    cbz w9, 1f
    ret
1:  ENTER
    mov w9, #1
    ADR x10, Lready
    str w9, [x10]
    LFIND Lwater, _blk_find, "minecraft:water"
    LFIND Legg, _st_find, "minecraft:turtle_egg"
    LTAG Lt_sand, 0, "minecraft:sand"
    LFIND Ls_lay, _snd_find, "minecraft:entity.turtle.lay_egg"
    LFIND Ls_bhurt, _snd_find, "minecraft:entity.turtle.hurt_baby"
    LFIND Ls_bdeath, _snd_find, "minecraft:entity.turtle.death_baby"
    LEAVE

; new(EN*): at home where it comes into the world: an egg's turtles at their egg
Lnew:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl Lids
    ADR x9, Ltravel
    str x9, [x19, #E_TRAVEL]
    str wzr, [x19, #EN_SPEED]           ; its speed grows step by step from 0
    mov x0, x19
    bl Lhomehere
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; homehere(EN*): homePos = blockPosition
Lhomehere:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _land_feet
    add x9, x0, #LX_HOME
    stp w1, w2, [x9]
    str w3, [x9, #8]
    ldp x29, x30, [sp], #16
    ret
Lfin:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    str x3, [sp, #32]
    bl Lhomehere
    ldp x0, x1, [sp, #16]
    ldr x3, [sp, #32]
    ldp x29, x30, [sp], #48
    b _land_fin_age

Lwrite:
    ENTER 16
    mov x19, x0
    mov x20, x1
    add x9, x19, #LX_HOME
    ldp w10, w11, [x9]
    ldr w9, [x9, #8]
    stp w10, w11, [sp]
    str w9, [sp, #8]
    mov x0, x20
    CSTR x1, "home_pos"
    mov x2, sp
    mov w3, #3
    bl _nbtw_ints
    ldr w9, [x19, #LD_FLAGS]
    tst w9, #LDF_EGG
    cset w2, ne
    LNUM _nbtw_byte, "has_egg"
    LEAVE
Lread:
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov x0, x20
    CSTR x1, "home_pos"
    mov x2, sp
    bl _land_nbt_pos
    cbz w0, 1f
    ldp w10, w11, [sp]
    ldr w12, [sp, #8]
    add x9, x19, #LX_HOME
    stp w10, w11, [x9]
    str w12, [x9, #8]
    b 2f
1:  mov x0, x19
    bl Lhomehere
2:  mov x0, x20
    CSTR x1, "has_egg"
    mov w2, #0
    bl _land_nbt_int
    tst w0, #0xff
    ldr w9, [x19, #LD_FLAGS]
    and w9, w9, #~LDF_EGG
    orr w10, w9, #LDF_EGG
    csel w9, w10, w9, ne
    str w9, [x19, #LD_FLAGS]
    LEAVE

; hsound(EN*) -> w0, w1. Leaf
Lhsound:
    LROW x9, x0
    LLDP w10, w1, x9, LS_SND+4
    ldr w9, [x0, #EN_FLAGS]
    mov w0, w10
    tst w9, #EF2_BABY
    b.eq 1f
    LDG w0, Ls_bhurt
    LDG w1, Ls_bdeath
1:  ret
; ambient(EN*) -> w0: only a grown one on land. Leaf
Lambient:
    LROW x9, x0
    ldr w10, [x9, #LS_SND]
    ldr w9, [x0, #EN_FLAGS]
    mov w11, #(EF2_GROUND | EF2_INWATER | EF2_BABY)
    and w9, w9, w11
    cmp w9, #EF2_GROUND
    csinv w0, w10, wzr, eq
    ret
; grown(EN*): it sheds a scute
Lgrown:
    ADR x9, _passive_mob_drops
    ldr w9, [x9]
    cbz w9, 1f
    CSTR x1, "minecraft:gameplay/turtle_grow"
    b _land_gift
1:  ret
; click(EN*, w1 item, LVL*, SK*): with an egg she does not fall in love: her food stays in the hand
Lclick:
    ldr w9, [x0, #LD_FLAGS]
    tst w9, #LDF_EGG
    b.eq 8f
    LDW w9, x0, LX_AGE
    cbnz w9, 8f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _land_is_food
    ldp x29, x30, [sp], #16
    cbz w0, 8f
    mov w0, #PR_HANDLED
    ret
8:  mov w0, #-1
    ret

; step(EN*): Turtle.aiStep: crumbs fly every fifth tick while she digs
Lstep:
    ldr w9, [x0, #LD_FLAGS]
    tst w9, #LDF_LAYING
    b.eq 1f
    LDW w9, x0, LX_DIG
    cmp w9, #1
    b.lt 1f
    mov w10, #5
    sdiv w11, w9, w10
    msub w11, w11, w10, w9
    cbnz w11, 1f
    ldr w9, [x0, #EN_FLAGS]
    tbnz w9, #0, 2f                     ; EF2_ALIVE
1:  ret
2:  ENTER
    mov x19, x0
    bl _land_feet
    mov w20, w1
    mov w21, w2
    mov w22, w3
    sub w2, w2, #1
    bl _land_block
    mov w23, w0
    LDG w0, Lt_sand
    bl _tag_has
    cbz w0, 9f
    ldr x0, [x19, #EN_LEVEL]
    mov w1, #2001
    mov w2, w20
    mov w3, w21
    mov w4, w22
    mov w5, w23
    bl _lvl_event
    ldr x0, [x19, #EN_LEVEL]
    mov w1, #GE_entity_action
    mov x2, x19
    mov x3, #0
    mov w4, #-1
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _ge_post
9:  LEAVE

; ---------------------------------------------------------------- questions
; closehome(EN*, d0 blocks) -> w0: homePos.closerToCenterThan. Leaf
Lclosehome:
    add x9, x0, #LX_HOME
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    fmov d7, #0.5
    scvtf d1, w10
    scvtf d2, w11
    scvtf d3, w12
    fadd d1, d1, d7
    fadd d2, d2, d7
    fadd d3, d3, d7
    ldp d4, d5, [x0, #EN_POS]
    ldr d6, [x0, #EN_POS+16]
    fsub d1, d1, d4
    fsub d2, d2, d5
    fsub d3, d3, d6
    fmul d1, d1, d1
    fmul d2, d2, d2
    fmul d3, d3, d3
    fadd d1, d1, d2
    fadd d1, d1, d3
    fmul d0, d0, d0
    fcmp d1, d0
    cset w0, mi
    ret
; noegg(EN*) -> w0. Leaf
Lnoegg:
    ldr w9, [x0, #LD_FLAGS]
    tst w9, #LDF_EGG
    cset w0, eq
    ret
; mother(EN*) -> w0: with an egg and at home
Lmother:
    ldr w9, [x0, #LD_FLAGS]
    fmov d0, #9.0
    tst w9, #LDF_EGG
    b.ne Lclosehome
    mov w0, #0
    ret
; idle(EN*) -> w0: neither in water nor going home nor with an egg. Leaf
Lidle:
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.ne 1f
; free(EN*) -> w0: not going home, no egg. Leaf
Lfree:
    ldrh w9, [x0, #LX_BITS]
    tst w9, #LXB_GOING
    b.eq Lnoegg
1:  mov w0, #0
    ret
; sandy(EN*, w1 x, w2 y, w3 z) -> w0: sand with air above it
Lsandy:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x3, [sp, #16]
    stp w1, w2, [sp, #32]
    add w2, w2, #1
    bl _land_block
    ldr w9, [x2, #ST_FLAGS]
    tbz w9, #11, 8f                     ; SF_AIR
    ldp x0, x3, [sp, #16]
    ldp w1, w2, [sp, #32]
    bl Lissand
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #48
    ret
; issand(EN*, w1 x, w2 y, w3 z) -> w0
Lissand:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _land_block
    LDG w0, Lt_sand
    ldp x29, x30, [sp], #16
    b _tag_has
; iswater(EN*, w1 x, w2 y, w3 z) -> w0: the block water, not one that is under water
Liswater:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _land_block
    LDG w9, Lwater
    cmp w1, w9
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret

; walkval(EN*, w1 x, w2 y, w3 z) -> s0: Turtle.getWalkTargetValue
Lwalkval:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x3, [sp, #16]
    stp w1, w2, [sp, #32]
    ldrh w9, [x0, #LX_BITS]
    tst w9, #LXB_GOING
    b.ne 1f
    bl _land_block
    ldrb w9, [x2, #ST_FLUID]
    cmp w9, #1                          ; water
    b.eq 8f
1:  ldp x0, x3, [sp, #16]
    ldp w1, w2, [sp, #32]
    sub w2, w2, #1
    bl Lissand
    cbnz w0, 8f
    ldp x0, x3, [sp, #16]
    ldr x0, [x0, #EN_LEVEL]
    ldp w1, w2, [sp, #32]
    bl _ai_brightness
    fmov s1, #0.5
    fsub s0, s0, s1
    b 9f
8:  fmov s0, #10.0
9:  ldp x29, x30, [sp], #48
    ret

; stable(EN*, w1 x, w2 y, w3 z) -> w0: only water while it travels, else anything that is not above air
Lstable:
    ldrh w9, [x0, #LX_BITS]
    tst w9, #LXB_TRAVEL
    b.ne Liswater
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    sub w2, w2, #1
    bl _land_block
    ldr w9, [x2, #ST_FLAGS]
    mvn w9, w9
    ubfx w0, w9, #11, #1                ; SF_AIR
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- moving
; setspeed(x19, s0): LivingEntity.setSpeed of a mob: its speed and the way it pushes. Leaf
Lsetspeed:
    str s0, [x19, #EN_SPEED]
    str s0, [x19, #EN_MOVE+8]
    ret
; move(EN*, AI*): TurtleMoveControl.tick. d14 is the distance: _ai_mc_yaw uses d12
Lmove:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.eq 3f
    ldr d0, [x19, #EN_VEL+8]            ; updateSpeed: slow far from home, slower while small
    LFD d1, 0x3f747ae147ae147b          ; 0.005
    fadd d0, d0, d1
    str d0, [x19, #EN_VEL+8]
    mov x0, x19
    fmov d0, #16.0
    bl Lclosehome
    cbnz w0, 1f
    ldr s0, [x19, #EN_SPEED]
    fmov s1, #0.5
    fmul s0, s0, s1
    LFS s1, 0x3da3d70a                  ; 0.08f
    fmaxnm s0, s0, s1
    bl Lsetspeed
1:  ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.eq 4f
    ldr s0, [x19, #EN_SPEED]
    fmov s1, #3.0
    fdiv s0, s0, s1
    b 2f
3:  tst w9, #EF2_GROUND
    b.eq 4f
    ldr s0, [x19, #EN_SPEED]
    fmov s1, #0.5
    fmul s0, s0, s1
2:  LFS s1, 0x3d75c28f                  ; 0.06f
    fmaxnm s0, s0, s1
    bl Lsetspeed
4:  ldr w9, [x20, #AI_MOP]
    cmp w9, #MOP_MOVE
    b.ne 8f
    mov x0, x19
    bl _nav_done
    cbnz w0, 8f
    bl _ai_mc_delta                     ; d8-d10 the way, d11 its square
    fsqrt d14, d11
    LFD d0, 0x3ee4f8b580000000          ; 1.0e-5f
    fcmp d14, d0
    b.mi 8f
    mov w9, #90
    scvtf s13, w9
    bl _ai_mc_yaw
    ldr s0, [x19, #EN_YAW]
    str s0, [x19, #EN_BODYYAW]
    ldr d0, [x20, #AI_MSPD]
    ldr d1, [x20, #AI_SPEEDATTR]
    fmul d0, d0, d1
    fcvt s0, d0
    ldr s1, [x19, #EN_SPEED]
    fsub s0, s0, s1
    fmov s2, #0.125
    fmul s0, s0, s2
    fadd s0, s1, s0
    bl Lsetspeed
    fcvt d0, s0
    fdiv d1, d9, d14
    fmul d0, d0, d1
    LFD d1, 0x3fb999999999999a          ; 0.1
    fmul d0, d0, d1
    ldr d1, [x19, #EN_VEL+8]
    fadd d1, d1, d0
    str d1, [x19, #EN_VEL+8]
    b 9f
8:  movi d0, #0
    bl Lsetspeed
9:  LEAVE

; travel(EN*): E_TRAVEL: Turtle.travelInWater, else as others
Ltravel:
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.ne 1f
    tst w9, #EF2_INLAVA
    b.eq 2f
    b _ent_travel_fluid
2:  b _ent_travel_air
1:  ENTER
    mov x19, x0
    LFS s0, 0x3dcccccd                  ; 0.1f
    bl _ent_move_relative
    mov x0, x19
    bl _ent_move
    LFD d3, 0x3feccccccccccccd          ; 0.9
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    fmul d0, d0, d3
    fmul d8, d1, d3
    fmul d2, d2, d3
    str d0, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
    ldrh w9, [x19, #LX_BITS]            ; it sinks slowly, but not on its last way home (no goal gives it a target)
    tst w9, #LXB_GOING
    b.eq 2f
    mov x0, x19
    fmov d0, #20.0
    bl Lclosehome
    cbnz w0, 3f
2:  LFD d1, 0x3f747ae147ae147b          ; 0.005
    fsub d8, d8, d1
3:  str d8, [x19, #EN_VEL+8]
    LEAVE

; ---------------------------------------------------------------- eggs
; bred(EN *mother, EN *partner): TurtleBreedGoal.breed: an egg instead of a child, no hearts
Lbred:
    ENTER
    mov x19, x0
    mov x20, x1
    bl _land_credit
    cbz w0, 1f
    mov x0, x19
    mov x1, x20
    mov x2, #0
    bl _adv_bred
1:  ldr w9, [x19, #LD_FLAGS]
    orr w9, w9, #LDF_EGG
    str w9, [x19, #LD_FLAGS]
    mov w9, #6000
    LSTP w9, wzr, x19, LX_AGE
    LSTP w9, wzr, x20, LX_AGE
    ldrh w9, [x19, #LX_BITS]
    and w9, w9, #~LXB_CAUSE
    strh w9, [x19, #LX_BITS]
    ldrh w9, [x20, #LX_BITS]
    and w9, w9, #~LXB_CAUSE
    strh w9, [x20, #LX_BITS]
    mov x0, x19
    bl _land_sync
    mov x0, x20
    bl _land_sync
    mov x0, x19
    bl _land_orb
    LEAVE

; dig(EN*, w1 x, w2 y, w3 z): TurtleLayEggGoal.tick at the place: 200 ticks, then the eggs lie on the sand
Ldig:
    ENTER
    mov x19, x0
    mov w20, w1
    add w21, w2, #1
    mov w22, w3
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.ne 9f
    LDW w23, x19, LX_DIG
    cmp w23, #1
    b.ge 1f
    mov w23, #1
    ldr w9, [x19, #LD_FLAGS]
    orr w9, w9, #LDF_LAYING
    str w9, [x19, #LD_FLAGS]
    b 3f
1:  cmp w23, #200
    b.le 3f
    ldr x24, [x19, #EN_LEVEL]
    add x0, x24, #LVL_RNG               ; the pitch from the level's random, the eggs from hers
    bl _lr_float
    LFS s1, 0x3e4ccccd                  ; 0.2f
    fmul s0, s0, s1
    LFS s1, 0x3f666666                  ; 0.9f
    fadd s8, s0, s1
    mov x0, x19
    bl _land_feet
    fmov d3, #0.5
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    ldr w9, [x19, #E_PF]
    LDG w1, Ls_lay
    LFS s3, 0x3e99999a                  ; 0.3f
    fmov s4, s8
    mov x0, x24
    bl _lvl_sound
    LRND 4
    ADR x9, Ldigits
    add x2, x9, w0, uxtw #1
    LDG w0, Legg
    CSTR x1, "eggs"
    bl _st_with
    mov w25, w0
    mov w4, w0
    mov x0, x24
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w5, #UPD_ALL
    bl _lvl_set
    fmov d3, #0.5
    scvtf d0, w20
    scvtf d1, w21
    scvtf d2, w22
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    mov x0, x24
    mov w1, #GE_block_place
    mov x2, x19
    mov x3, #0
    mov w4, w25
    bl _ge_post
    ldr w9, [x19, #LD_FLAGS]
    mov w10, #(LDF_EGG | LDF_LAYING)
    bic w9, w9, w10
    str w9, [x19, #LD_FLAGS]
    STW wzr, x19, LX_DIG
    mov w9, #600
    STW w9, x19, LX_LOVE
    mov x0, x19
    bl _land_sync
    b 9f
3:  add w23, w23, #1
    STW w23, x19, LX_DIG
9:  LEAVE
.section __TEXT,__const
Ldigits: .asciz "1"
    .asciz "2"
    .asciz "3"
    .asciz "4"
.text

; ---------------------------------------------------------------- goals
; TurtleGoToWaterGoal: a walk to water two blocks lower, within 24 blocks. State as that of _gl_walk_block
.set WB_POS, 0                  ; i32[3]
.set WB_NEXT, 12
.set WB_TRY, 16
.set WB_REACHED, 24
GOALDEF _gl_turtle_water, GF_MOVE | GF_JUMP | GF_EVERY, Lwa_use, Lwa_cont, Lwa_start, 0, Lwa_tick
Lwa_use:
    LBEGIN
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.ne 8f
    tst w9, #EF2_BABY
    b.ne 1f
    bl Lfree
    cbz w0, 9f
1:  ldr w9, [x21, #WB_NEXT]
    cmp w9, #0
    b.le 2f
    sub w9, w9, #1
    str w9, [x21, #WB_NEXT]
    b 8f
2:  LRND 200
    add w9, w0, #201                    ; reduced(200 + the draw)
    lsr w9, w9, #1
    str w9, [x21, #WB_NEXT]
    mov x0, x19
    bl _land_feet
    mov w25, w1
    sub w26, w2, #2
    mov w27, w3
    mov w22, #0                         ; ring
3:  mov w23, #0                         ; x: 0, 1, -1, 2, ..
4:  neg w9, w22
    cmp w23, w22
    ccmp w23, w9, #4, lt
    csel w24, w22, wzr, gt              ; z: on the ring only
5:  mov x0, x19
    add w1, w25, w23
    mov w2, w26
    add w3, w27, w24
    bl Liswater
    cbnz w0, 7f
    cmp w24, #0
    neg w24, w24
    cinc w24, w24, le
    cmp w24, w22
    b.le 5b
    cmp w23, #0
    neg w23, w23
    cinc w23, w23, le
    cmp w23, w22
    b.le 4b
    add w22, w22, #1
    cmp w22, #24
    b.lt 3b
8:  mov w0, #0
    b 9f
7:  add w9, w25, w23
    add w10, w27, w24
    stp w9, w26, [x21, #WB_POS]
    str w10, [x21, #WB_POS+8]
    mov w0, #1
9:  LEAVE
Lwa_cont:
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.ne 1f
    ldr w9, [x2, #WB_TRY]
    cmp w9, #1200
    b.gt 1f
    ldp w1, w9, [x2, #WB_POS]
    ldr w3, [x2, #WB_POS+8]
    mov w2, w9
    b Liswater
1:  mov w0, #0
    ret
Lwa_start:
    ADR x9, _gl_walk_block
    ldr x9, [x9, #GL_START]
    br x9
Lwa_tick:
    LBEGIN
    ldp w9, w10, [x21, #WB_POS]
    ldr w11, [x21, #WB_POS+8]
    add w10, w10, #1
    fmov d3, #0.5
    scvtf d8, w9
    scvtf d9, w10
    scvtf d10, w11
    fadd d8, d8, d3
    fadd d10, d10, d3
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fsub d0, d8, d0
    fadd d4, d9, d3
    fsub d1, d4, d1
    fsub d2, d10, d2
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    ldr w9, [x21, #WB_TRY]
    fmov d1, #1.0
    fcmp d0, d1
    b.mi 2f
    str wzr, [x21, #WB_REACHED]
    add w9, w9, #1
    str w9, [x21, #WB_TRY]
    mov w10, #160
    sdiv w11, w9, w10
    msub w11, w11, w10, w9
    cbnz w11, 9f
    mov x0, x19
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    fmov d3, #1.0
    bl _nav_move_to
    b 9f
2:  mov w10, #1
    str w10, [x21, #WB_REACHED]
    sub w9, w9, #1
    str w9, [x21, #WB_TRY]
9:  LEAVE

; towards(x19 EN*, x22 const f64 to[3], x23 f64 out[3], d8, d9 the narrow and the wide angle) -> w0: a spot on the
; way there: narrow and far first, then wide and near
Ltowards:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    mov w1, #16
    mov w2, #3
    mov x3, x22
    mov x4, x23
    fmov d0, d8
    bl _ai_rand_towards
    cbnz w0, 1f
    mov x0, x19
    mov w1, #8
    mov w2, #7
    mov x3, x22
    mov x4, x23
    fmov d0, d9
    bl _ai_rand_towards
1:  ldp x29, x30, [sp], #16
    ret

; TurtleGoHomeGoal: with an egg, and now and then when it is 64 blocks away
.set GH_STUCK, 0
.set GH_TRIES, 4
GOALDEF _gl_turtle_home, 0, Lgh_use, Lgh_cont, Lgh_start, Lgh_stop, Lgh_tick
Lgh_use:
    LBEGIN
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.ne 8f
    bl Lnoegg
    eor w0, w0, #1
    cbnz w0, 9f
    LRND 350                            ; reduced(700)
    cbnz w0, 8f
    mov x0, x19
    mov w9, #64
    scvtf d0, w9
    bl Lclosehome
    eor w0, w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE
Lgh_start:
    ldrh w9, [x0, #LX_BITS]
    orr w9, w9, #LXB_GOING
    strh w9, [x0, #LX_BITS]
    str xzr, [x2]
    ret
Lgh_stop:
    ldrh w9, [x0, #LX_BITS]
    and w9, w9, #~LXB_GOING
    strh w9, [x0, #LX_BITS]
    ret
Lgh_cont:
    ldp w9, w10, [x2]
    cbnz w9, 1f
    cmp w10, #300                       ; reduced(600)
    b.gt 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    fmov d0, #7.0
    bl Lclosehome
    eor w0, w0, #1
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #0
    ret
Lgh_tick:
    LBEGIN 48
    mov x0, x19
    fmov d0, #16.0
    bl Lclosehome
    mov w24, w0
    cbz w0, 1f
    ldr w9, [x21, #GH_TRIES]
    add w9, w9, #1
    str w9, [x21, #GH_TRIES]
1:  mov x0, x19
    bl _nav_done
    cbz w0, 9f
    add x9, x19, #LX_HOME
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    fmov d3, #0.5
    scvtf d0, w10
    scvtf d1, w11
    scvtf d2, w12
    fadd d0, d0, d3
    fadd d2, d2, d3
    stp d0, d1, [sp]
    str d2, [sp, #16]
    mov x22, sp
    add x23, sp, #24
    LFD d8, 0x3fd41b2f769cf0e0          ; pi / 10
    LFD d9, 0x3ff921fb54442d18          ; pi / 2
    bl Ltowards
    cbz w0, 8f
    cbnz w24, 2f
    ldp d0, d1, [x23]
    ldr d2, [x23, #16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    mov x0, x19
    bl Liswater
    cbnz w0, 2f
    mov x0, x19
    mov w1, #16
    mov w2, #5
    mov x3, x22
    mov x4, x23
    fmov d0, d9
    bl _ai_rand_towards
    cbz w0, 8f
2:  mov x0, x19
    ldp d0, d1, [x23]
    ldr d2, [x23, #16]
    fmov d3, #1.0
    bl _nav_move_to
    b 9f
8:  mov w9, #1
    str w9, [x21, #GH_STUCK]
9:  LEAVE

; TurtleTravelGoal: in water, leg by leg to a spot up to 512 blocks away
.set TR_POS, 0                  ; f64[3] the bottom centre of travelPos
.set TR_STUCK, 24
GOALDEF _gl_turtle_travel, 0, Ltr_use, Ltr_cont, Ltr_start, Ltr_stop, Ltr_tick
Ltr_use:
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.ne Lfree
    mov w0, #0
    ret
Ltr_start:
    LBEGIN
    mov w23, #1025
    add x0, x19, #EN_RNG
    mov w1, w23
    bl _lr_bound
    sub w24, w0, #512
    LRND 9
    sub w25, w0, #4
    add x0, x19, #EN_RNG
    mov w1, w23
    bl _lr_bound
    sub w26, w0, #512
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ADR x9, _ai_world
    ldr w9, [x9, #4]                    ; sea level
    sub w9, w9, #1
    scvtf d3, w9
    scvtf d4, w25
    fadd d4, d4, d1
    fcmp d4, d3
    csel w25, wzr, w25, gt
    scvtf d3, w24
    scvtf d4, w25
    scvtf d5, w26
    fadd d0, d3, d0
    fadd d1, d4, d1
    fadd d2, d5, d2
    frintm d0, d0
    frintm d1, d1
    frintm d2, d2
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    stp d0, d1, [x21, #TR_POS]
    str d2, [x21, #TR_POS+16]
    str wzr, [x21, #TR_STUCK]
    ldrh w9, [x19, #LX_BITS]
    orr w9, w9, #LXB_TRAVEL
    strh w9, [x19, #LX_BITS]
    LEAVE
Ltr_stop:
    ldrh w9, [x0, #LX_BITS]
    and w9, w9, #~LXB_TRAVEL
    strh w9, [x0, #LX_BITS]
    ret
Ltr_cont:
    LBEGIN
    ldr w9, [x21, #TR_STUCK]
    cbnz w9, 8f
    LDW w9, x19, LX_LOVE
    cmp w9, #0
    b.gt 8f
    bl _nav_done
    cbnz w0, 8f
    mov x0, x19
    bl Lfree
    b 9f
8:  mov w0, #0
9:  LEAVE
Ltr_tick:
    LBEGIN 32
    bl _nav_done
    cbz w0, 9f
    add x22, x21, #TR_POS
    mov x23, sp
    LFD d8, 0x3fd41b2f80000000          ; (float)(pi / 10)
    LFD d9, 0x3ff921fb60000000          ; (float)(pi / 2)
    bl Ltowards
    cbz w0, 8f
    ldr d0, [x23]
    ldr d2, [x23, #16]
    fcvtms w24, d0                      ; the chunks 34 blocks around are there
    fcvtms w25, d2
    sub w26, w24, #34
    asr w26, w26, #4
    add w24, w24, #34
    asr w24, w24, #4
    sub w28, w25, #34
    asr w28, w28, #4
    add w25, w25, #34
    asr w25, w25, #4
1:  mov w27, w28
2:  ldr x0, [x19, #EN_LEVEL]
    lsl w1, w26, #4
    lsl w2, w27, #4
    bl _lvl_loaded
    cbz w0, 8f
    add w27, w27, #1
    cmp w27, w25
    b.le 2b
    add w26, w26, #1
    cmp w26, w24
    b.le 1b
    mov x0, x19
    ldp d0, d1, [x23]
    ldr d2, [x23, #16]
    fmov d3, #1.0
    bl _nav_move_to
    b 9f
8:  mov w9, #1
    str w9, [x21, #TR_STUCK]
9:  LEAVE
