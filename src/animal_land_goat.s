; The goat: rams what stands still, loses horns on hard blocks, leaps over what it cannot walk around. Ported from
; reference/horizon crates/horizon-client/src/mobs/goat.rs, frog.rs (LongJump), breeze.rs (jump_vector) and
; animal_panic.rs.
.set LAND_DEFS_ONLY, 1
.include "../animal_land.s"

; bits of LD_FLAGS that the model reads
.set DF_NOLEFT, LDF_A           ; the left horn is gone
.set DF_NORIGHT, LDF_B
; its own saved words
.set LX_JUMP, LX_OWN            ; i32 LONG_JUMP_COOLDOWN_TICKS + 1, 0 = none
.set LX_RAM, LX_OWN+4           ; i32 RAM_COOLDOWN_TICKS, 0 = none
.set LX_HEAD, LX_OWN+8          ; u8 lowerHeadTick
.set LX_LOWER, LX_OWN+9         ; u8 isLoweringHead
.set LX_SCREAM, LX_OWN+10       ; u8 isScreamingGoat
; its sounds: the index of a pair, the second for a screaming goat
.set SN_AMBIENT, 0
.set SN_HURT, 1
.set SN_DEATH, 2
.set SN_EAT, 3
.set SN_MILK, 4
.set SN_LEAP, 5
.set SN_PREPARE, 6
.set SN_IMPACT, 7
.set SN_COUNT, 8

    LAND_ROW _land_goat, "goat", "goat_food", "entity.goat.ambient", "entity.goat.hurt", "entity.goat.death", Lai_goat
    LAND_HOOKS new=Lids, finalize=Lgoat_fin, click=Lgoat_click, step=Lgoat_step, hsound=Lgoat_hsound, ambient=Lgoat_ambient, eat=Lgoat_eat, child=Lgoat_child, write=Lgoat_write, read=Lgoat_read
    LAND_NUM LSF_AGEABLE | LSF_ANIMAL | LSF_BRAIN, 120, 1.0, 0.45, 0.65, 0.59375

    .p2align 3
Lp_panic: .double 2.0                   ; the tag is filled in by Lids
    .quad 0
.section __DATA,__const
.p2align 3
Lai_goat:
    .quad Lg_goat, 0
    .long SPF_ANIMAL | SPF_FLOAT, NAV_GROUND, MV_GROUND, LK_DEFAULT
    .float 0, 0, 0, 0, 0, 0, 15, 0
    .float 0, 0, 0, 0
    .quad Lm_goat, 0, 0, 0, 0, Lgoat_look, 0
    .space SP_SIZE - SP_STABLE - 8
Lm_goat:
    LMALUS PT_NEARFIRE, 16.0
    LMALUS PT_FIRE, -1.0
    LMALUS PT_POWDERSNOW, -1.0
    LMALUS PT_ONPOWDERSNOW, -1.0
    .long -1, 0
.p2align 3
Lg_goat:                                ; GoatAi's activities, in the order Horizon adds them
    GOAL 0, _gl_float
    GOAL 1, _gl_land_panic, Lp_panic
    GOAL 2, _gl_breed, Lp_breed
    GOAL 3, _gl_tempt, Lp_tempt
    GOAL 4, _gl_follow_parent, Lp_follow
    GOAL 5, _gl_look_walk
    GOAL 5, _gl_stroll, Lp_stroll
    GOAL 6, _gl_look_player, Lp_look
    GOAL 2, _gl_goat_ram
    GOAL 2, _gl_goat_jump
    GOALS_END
Lp_breed: .double 1.0
    .quad 0, _land_breed
Lp_tempt: .double 1.25
    .quad _land_goat + LS_TEMPT, 0
    .double 0
Lp_follow: .double 1.25
    .quad 0, 0, 0, 0
Lp_stroll: .double 1.0
    .long 0, GSTF_DRY
    .float 0.001
    .long 0
    .quad 0, 0
Lp_look: .float 6.0, 0
    .long 0, 0
    .quad 0
.macro GSNAMES names:vararg
    .irp n, \names
    .quad Lga_\n, Lgb_\n
    .endr
    .section __TEXT,__cstring,cstring_literals
    .irp n, \names
Lga_\n: .asciz "minecraft:entity.goat.\n"
Lgb_\n: .asciz "minecraft:entity.goat.screaming.\n"
    .endr
.endm
Lgsn: GSNAMES ambient, hurt, death, eat, milk, long_jump, prepare_ram, ram_impact
.section __DATA,__const
.p2align 3
Lhorns: .quad Lh0, Lh1, Lh2, Lh3, Lh4, Lh5, Lh6, Lh7      ; #regular_goat_horns, #screaming_goat_horns
.section __TEXT,__cstring,cstring_literals
Lh0: .asciz "minecraft:ponder_goat_horn"
Lh1: .asciz "minecraft:sing_goat_horn"
Lh2: .asciz "minecraft:seek_goat_horn"
Lh3: .asciz "minecraft:feel_goat_horn"
Lh4: .asciz "minecraft:admire_goat_horn"
Lh5: .asciz "minecraft:call_goat_horn"
Lh6: .asciz "minecraft:yearn_goat_horn"
Lh7: .asciz "minecraft:dream_goat_horn"

.zerofill __DATA,__bss,Lgsnd,SN_COUNT*8,2
.zerofill __DATA,__bss,Lshuf,32,3       ; LR: Collections.shuffle draws from one of its own
.zerofill __DATA,__bss,Lbest,16,3       ; who, f64 squared distance: the nearest so far
.data
.p2align 2
Lready: .long 0
Lbucket: .long -1                       ; items
Lmilk: .long -1
Lhorn: .long -1
Lhoney: .long -1                        ; block
Lt_snaps: .long -1                      ; block tag
Lstand: .long -1                        ; entity type
Lnoaggro: .long -1                      ; damage type
Lx_boost: .long -1                      ; effects
Lx_speed: .long -1
Lx_slow: .long -1
Lx_levit: .long -1
Lscale: .float 0.7                      ; how much of its size it has while it leaps
Ls_break: .long -1                      ; sounds
Ls_step: .long -1
.text

; ids, once, with the first goat
Lids:
    LDG w9, Lready
    cbz w9, 1f
    ret
1:  ENTER
    mov w9, #1
    ADR x10, Lready
    str w9, [x10]
    LFIND Lbucket, _item_find, "minecraft:bucket"
    LFIND Lmilk, _item_find, "minecraft:milk_bucket"
    LFIND Lhorn, _item_find, "minecraft:goat_horn"
    LFIND Lhoney, _blk_find, "minecraft:honey_block"
    LFIND Lstand, _ent_find, "minecraft:armor_stand"
    LTAG Lt_snaps, 0, "minecraft:snaps_goat_horn"
    LREG Lnoaggro, damage_type, mob_attack_no_aggro
    LREG Lx_boost, mob_effect, jump_boost
    LREG Lx_speed, mob_effect, speed
    LREG Lx_slow, mob_effect, slowness
    LREG Lx_levit, mob_effect, levitation
    LFIND Ls_break, _snd_find, "minecraft:entity.goat.horn_break"
    LFIND Ls_step, _snd_find, "minecraft:entity.goat.step"
    ADR x20, Lgsn
    ADR x21, Lgsnd
    mov w22, #SN_COUNT*2
2:  ldr x0, [x20], #8
    bl _snd_find
    str w0, [x21], #4
    subs w22, w22, #1
    b.ne 2b
    mov w0, #5                          ; damage types
    CSTR x1, "minecraft:panic_causes"
    bl _tag_find
    add w0, w0, #1
    ADR x9, Lp_panic
    str w0, [x9, #8]
    ADR x0, Lshuf
    mrs x1, cntvct_el0
    bl _lr_seed
    LEAVE

; ---------------------------------------------------------------- small questions
; voice(x19, w1 GS_*) -> w1 the sound. Leaf
Lvoice:
    LDW w9, x19, LX_LOWER-1             ; the word with LX_SCREAM
    ubfx w9, w9, #16, #8
    ADR x10, Lgsnd
    add x10, x10, w1, uxtw #3
    ldr w1, [x10, w9, uxtw #2]
    ret
; say(x19, w1 sound, s0 volume): at pitch 1
Lsay:
    mov x0, x19
    fmov s1, #1.0
    b _land_play

; tempted(x19) -> w0 1: a player within 10 blocks holds its food (TemptingSensor.forAnimal)
Ltempted:
    ENTER TI_SIZE
    mov w0, #0
    ADR x20, _ai_player
    ldr w9, [x20, #PV_VEHICLE]
    ldr w10, [x19, #EN_ID]
    cmp w9, #0
    ccmp w9, w10, #0, ne
    b.eq 9f                             ; the one who rides it
    mov x0, #1
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    mov w0, #0
    ldr w9, [sp, #TI_FLAGS]
    MOV32 w10, (TIF_ALIVE | TIF_SPECTATOR)
    and w9, w9, w10
    cmp w9, #TIF_ALIVE
    b.ne 9f
    mov x0, x19
    add x1, sp, #TI_POS
    bl _land_dist2
    mov w0, #100
    scvtf d1, w0
    mov w0, #0
    fcmp d0, d1
    b.hi 9f
    LROW x21, x19
    ldr w22, [x21, #LS_FOOD]
    tbnz w22, #31, 9f
    ldr w1, [x20, #PV_MAIN]
    cbz w1, 1f
    mov w0, w22
    bl _tag_has
    cbnz w0, 9f
1:  ldr w1, [x20, #PV_OFF]
    mov w0, #0
    cbz w1, 9f
    mov w0, w22
    bl _tag_has
9:  LEAVE

; breeding(x19) -> w0 1: in love, and so is an adult goat it sees within 8 blocks
Lbreeding:
    mov w0, #0
    ldr w9, [x19, #LX_LOVE]
    cmp w9, #0
    b.le 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    ADR x1, Lmate
    fmov d0, #8.0
    fmov d1, #8.0
    bl _land_any
    cmp x0, #0
    cset w0, ne
    ldp x29, x30, [sp], #16
1:  ret
Lmate:                                  ; (EN*, EN *it)
    ldr w9, [x0, #EN_TYPE]
    ldr w10, [x1, #EN_TYPE]
    cmp w9, w10
    b.ne 8f
    ldr w9, [x1, #LX_LOVE]
    cmp w9, #0
    b.le 8f
    ldr w9, [x1, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.ne 8f
    ldr x9, [x1, #EN_AI]
    cbz x9, 1f
    ldr w9, [x9, #AI_FLAGS]
    tst w9, #AIF_PANIC
    b.ne 8f
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    add x1, x1, #EN_POS
    bl _land_dist2
    mov w9, #64
    scvtf d1, w9
    ldp x0, x1, [sp, #16]
    ldp x29, x30, [sp], #32
    fcmp d0, d1
    b.hi 8f
    b _ai_sees
8:  mov w0, #0
    ret

; look(EN*, AI*): the look control, and a head no further than 15 degrees from the body (Goat.setYHeadRot)
Lgoat_look:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _ai_look
    ldr x0, [sp, #16]
    ldr s0, [x0, #EN_HEADYAW]
    ldr s1, [x0, #EN_BODYYAW]
    fsub s0, s1, s0                     ; wrapped into -180 up to 180
    mov w9, #360
    scvtf s3, w9
    fdiv s2, s0, s3
    frintz s2, s2
    fmul s2, s2, s3
    fsub s0, s0, s2
    mov w9, #180
    scvtf s4, w9
    fadd s5, s0, s3
    fsub s6, s0, s3
    fcmp s0, s4
    fcsel s0, s6, s0, ge
    fneg s4, s4
    fcmp s0, s4
    fcsel s0, s5, s0, mi
    fmov s2, #15.0
    fminnm s0, s0, s2
    fneg s2, s2
    fmaxnm s0, s0, s2
    fsub s0, s1, s0
    str s0, [x0, #EN_HEADYAW]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- AnimalPanic of the brains
; Parameters: f64 speed, i32 damage tag + 1. State: i32 the age at which it ends
GOALDEF _gl_land_panic, GF_MOVE | GF_EVERY, Lpan_use, Lpan_cont, Lpan_start, Lpan_stop, Lpan_tick
Lpan_use:
    ldr w9, [x1, #AI_FLAGS]
    tst w9, #AIF_PANIC
    b.ne 1f
    ldr w1, [x1, #AI_LASTDMG]
    tbnz w1, #31, 8f
    ldr x10, [x0, #EN_AI]
    ldr w9, [x0, #EN_AGE]
    ldr w10, [x10, #AI_LASTDMGAGE]
    sub w9, w9, w10
    cmp w9, #40
    b.gt 8f
    ldr w0, [x3, #8]
    subs w0, w0, #1
    b.lo 8f
    b _tag_has
1:  mov w0, #1
    ret
8:  mov w0, #0
    ret
Lpan_cont:
    ldr w9, [x0, #EN_AGE]
    ldr w10, [x2]
    cmp w9, w10
    cset w0, le
    ret
Lpan_start:
    LBEGIN
    ldr x0, [x19, #EN_LEVEL]
    add x0, x0, #LVL_RNG
    mov w1, #21
    bl _lr_bound
    ldr w9, [x19, #EN_AGE]
    add w9, w9, w0
    add w9, w9, #100
    str w9, [x21]
    ldr w9, [x20, #AI_FLAGS]
    orr w9, w9, #AIF_PANIC
    str w9, [x20, #AI_FLAGS]
    mov x0, x19
    bl _nav_stop
    LEAVE
Lpan_stop:
    ldr w9, [x1, #AI_FLAGS]
    and w9, w9, #~AIF_PANIC
    str w9, [x1, #AI_FLAGS]
    ret
Lpan_tick:
    ldr w9, [x0, #EN_AGE]
    ldr w10, [x2]
    cmp w9, w10
    b.gt Lpan_stop
    LBEGIN 32
    bl _nav_done
    cbz w0, 9f
    ldr w9, [x19, #EN_FIRE]
    cmp w9, #0
    b.le 1f
    mov w0, #5
    mov x1, sp
    bl _br_water
    cbz w0, 1f
    ldp w9, w10, [sp]
    ldr w11, [sp, #8]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    b 2f
1:  mov x0, x19
    mov w1, #5
    mov w2, #4
    mov x3, sp
    bl _ai_rand_land
    cbz w0, 9f
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
2:  mov x0, x19
    ldr d3, [x22]
    bl _nav_move_to
9:  LEAVE

; ---------------------------------------------------------------- SetWalkTargetFromLookTarget
; It walks up to the player it looks at. State: i32[3] the block it walks to
GOALDEF _gl_look_walk, GF_MOVE, Lwk_use, Lwk_cont, Lwk_start, Lwk_stop, Lwk_tick
; lookedat(x19, x20, x1 TI*) -> w0 1: the player whose eye its look rests on
Llookedat:
    ldr w9, [x20, #AI_LCOOL]
    cmp w9, #0
    b.gt 1f
    mov w0, #0
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    mov x0, #1
    bl _ai_info
    cbz w0, 9f
    ldr x1, [sp, #16]
    ldr d0, [x1, #TI_POS]
    ldr d1, [x1, #TI_EYEY]
    ldr d2, [x1, #TI_POS+16]
    ldp d3, d4, [x20, #AI_LW]
    ldr d5, [x20, #AI_LW+16]
    fsub d0, d3, d0
    fsub d1, d4, d1
    fsub d2, d5, d2
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fmov d1, #0.25
    fcmp d0, d1
    cset w0, ls
9:  ldp x29, x30, [sp], #32
    ret
; blockof(x1 const f64[3]) -> w1, w2, w3. Leaf
Lblockof:
    ldp d0, d1, [x1]
    ldr d2, [x1, #16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    ret
Lwk_use:
    LBEGIN TI_SIZE
    mov x1, sp
    bl Llookedat
    cbz w0, 9f
    mov x0, x19
    fmov d0, #6.0
    bl _ai_sees_player
    cbz w0, 9f
    mov x0, x19
    add x1, sp, #TI_POS
    bl _land_dist2
    fmov d1, #9.0
    fcmp d0, d1
    b.ls 8f
    add x1, sp, #TI_POS
    bl Lblockof
    mov w23, w1
    mov w24, w2
    mov w25, w3
    mov x0, x19
    bl _land_feet
    subs w9, w23, w1
    cneg w9, w9, mi
    subs w10, w24, w2
    cneg w10, w10, mi
    subs w11, w25, w3
    cneg w11, w11, mi
    add w9, w9, w10
    add w9, w9, w11
    cmp w9, #3
    b.le 8f
    bl Lwk_path
    cmp x0, #0
    cset w0, ne
    b 9f
8:  mov w0, #0
9:  LEAVE
; path(x19, x21, w23-w25 block) -> x0 PH* or 0; remembers the block with one
Lwk_path:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    mov w1, w23
    mov w2, w24
    mov w3, w25
    mov w4, #3
    bl _nav_create
    cbz x0, 1f
    stp w23, w24, [x21]
    str w25, [x21, #8]
1:  ldp x29, x30, [sp], #16
    ret
Lwk_cont:
    LBEGIN TI_SIZE
    bl _nav_done
    cbnz w0, 8f
    mov x1, sp
    bl Llookedat
    cbz w0, 9f
    mov x0, x19
    add x1, sp, #TI_POS
    bl _land_dist2
    fmov d1, #9.0
    fcmp d0, d1
    b.ls 8f
    mov w9, #36
    scvtf d1, w9
    fcmp d0, d1
    cset w0, ls
    b 9f
8:  mov w0, #0
9:  LEAVE
Lwk_start:
    mov w9, #AI_PEND
    add x1, x1, x9
    fmov d0, #1.0
    b _nav_start
Lwk_stop:
    b _nav_stop
Lwk_tick:
    LBEGIN TI_SIZE
    mov x1, sp
    bl Llookedat
    cbz w0, 9f
    add x1, sp, #TI_POS
    bl Lblockof
    mov w23, w1
    mov w24, w2
    mov w25, w3
    ldp w9, w10, [x21]
    ldr w11, [x21, #8]
    cmp w9, w23
    ccmp w10, w24, #0, eq
    ccmp w11, w25, #0, eq
    b.eq 9f
    bl Lwk_path
    cbz x0, 9f
    mov x1, x0
    mov x0, x19
    fmov d0, #1.0
    bl _nav_start
9:  LEAVE

; ---------------------------------------------------------------- the ram
.set RS_PHASE, 0                ; i32 RP_*
.set RS_TIME, 4
.set RS_SINCE, 8                ; i32 the age at which it reached its start, -1 not yet
.set RS_CAND, 12                ; u32 1 = the next four are set
.set RS_START, 16               ; i32[3]
.set RS_TPOS, 28                ; i32[3] the target's block
.set RS_WHO, 40                 ; WH
.set RS_AT, 56                  ; f64[3] RAM_TARGET
.set RS_DIR, 80                 ; f64[2] x, z
.set RP_DONE, 0
.set RP_PREPARE, 1
.set RP_START, 2
.set RP_RAM, 3
GOALDEF _gl_goat_ram, GF_MOVE | GF_LOOK | GF_EVERY, Lram_use, Lram_cont, Lram_start, Lram_stop, Lram_tick
Lram_use:
    LBEGIN
    mov w0, #0
    LDW w9, x19, LX_RAM
    cmp w9, #0
    b.gt 9f
    bl Lfree
9:  LEAVE
; free(x19) -> w0 1: nobody feeds it and it has no partner
Lfree:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Ltempted
    cbnz w0, 8f
    bl Lbreeding
    cbnz w0, 8f
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #16
    ret
Lram_cont:
    LBEGIN TI_SIZE
    ldp w9, w10, [x21]                  ; phase, time
    mov w0, #0
    cbz w9, 9f
    cmp w9, #RP_PREPARE
    b.ne 5f
    cmp w10, #160
    b.gt 9f
    bl Lfree
    cbz w0, 9f
    mov w0, #0
    ldr w9, [x21, #RS_CAND]
    cbz w9, 9f
    add x0, x21, #RS_WHO
    bl _ai_who
    cbz x0, 8f
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    ldr w9, [sp, #TI_FLAGS]
    tst w9, #TIF_ALIVE
    cset w0, ne
    b 9f
5:  cmp w10, #200
    cset w0, le
    b 9f
8:  mov w0, #0
9:  LEAVE
Lram_start:
    LBEGIN
    mov w9, #RP_PREPARE
    stp w9, wzr, [x21]
    mov w9, #-1
    stp w9, wzr, [x21, #RS_SINCE]
    bl Lfindram
    cbz x0, 9f
    bl Lchoose
9:  LEAVE
Lram_stop:
    LBEGIN
    ldr w9, [x21]
    cbz w9, 9f
    cmp w9, #RP_PREPARE
    b.ne 2f
    mov w1, #0
    bl Llower
    bl Lrams
    STW w0, x19, LX_RAM
    b 9f
2:  bl Lfinish
9:  stp wzr, wzr, [x21, #RS_SINCE]
    str wzr, [x21]
    LEAVE
; lower(x19, w1 1 = the head goes down): entity events 58 and 59 for others
Llower:
    add x9, x19, #LX_LOWER
    ldrb w10, [x9]
    cmp w10, w1
    b.eq 1f
    strb w1, [x9]
    mov w9, #59
    sub w1, w9, w1
    mov x0, x19
    b _land_event
1:  ret
; rams(x19) -> w0, w1: the shortest and longest pause between rams. Leaf
Lrams:
    add x9, x19, #LX_SCREAM
    ldrb w9, [x9]
    mov w0, #600
    mov w1, #6000
    mov w10, #100
    mov w11, #300
    cmp w9, #0
    csel w0, w10, w0, ne
    csel w1, w11, w1, ne
    ret
; finish(x19, x21): RamTarget.finishRam
Lfinish:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, #0
    bl Llower
    bl Lrams
    mov w2, w1
    mov w1, w0
    mov x0, x19
    bl _land_between
    STW w0, x19, LX_RAM
    str wzr, [x21]
    ldp x29, x30, [sp], #16
    ret

; findram(x19) -> x0 who or 0: the nearest living thing it sees within 16 blocks: no goat, no creative player,
; an armor stand only with mobGriefing. Not here: the world border, an axolotl that plays dead
Lfindram:
    ENTER TI_SIZE
    ADR x20, Lbest
    mov x9, #0x7ff0000000000000
    stp xzr, x9, [x20]
    mov x0, #1
    mov x1, sp
    bl _ai_info
    cbz w0, 1f
    ldr w9, [sp, #TI_FLAGS]
    MOV32 w10, (TIF_ALIVE | TIF_CREATIVE | TIF_SPECTATOR)
    and w9, w9, w10
    cmp w9, #TIF_ALIVE
    b.ne 1f
    mov x0, x19
    add x1, sp, #TI_POS
    bl _land_dist2
    fmov d8, d0
    mov w9, #256
    scvtf d1, w9
    fcmp d0, d1
    b.hi 1f
    mov x0, x19
    mov x1, #1
    bl _ai_sees
    cbz w0, 1f
    mov x9, #1
    str x9, [x20]
    str d8, [x20, #8]
1:  mov x0, x19
    ADR x1, Lnearer
    fmov d0, #16.0
    fmov d1, #16.0
    bl _land_any
    ldr x0, [x20]
    LEAVE
Lnearer:                                ; (EN*, EN *it) -> 0: on with the next one
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl Lramable
    cbz w0, 9f
    ldp x0, x1, [sp, #16]
    add x1, x1, #EN_POS
    bl _land_dist2
    mov w9, #256
    scvtf d1, w9
    fcmp d0, d1
    b.hi 9f
    ADR x9, Lbest
    ldr d1, [x9, #8]
    fcmp d0, d1
    b.pl 9f
    ldp x0, x1, [sp, #16]
    str d0, [sp, #-16]!
    bl _ai_sees
    ldr d0, [sp], #16
    cbz w0, 9f
    ADR x9, Lbest
    ldr x1, [sp, #24]
    str x1, [x9]
    str d0, [x9, #8]
9:  mov w0, #0
    ldp x29, x30, [sp], #32
    ret
; ramable(EN*, EN *it) -> w0 1: RAM_TARGET_CONDITIONS for a mob or an armor stand. Leaf
Lramable:
    ldr w9, [x0, #EN_TYPE]
    ldr w10, [x1, #EN_TYPE]
    cmp w9, w10
    b.eq 8f
    LDG w9, Lstand
    cmp w10, w9
    b.eq 1f
    ldr s0, [x1, #EN_MAXHP]             ; only what lives has some
    fcmp s0, #0.0
    cset w0, gt
    ret
1:  ADR x9, _ai_world
    ldr w9, [x9, #AW_FLAGS]
    ubfx w0, w9, #1, #1                 ; mobGriefing
    ret
8:  mov w0, #0
    ret

; walkable(x19, x20, w1, w2, w3) -> w0 1: PrepareRamNearestTarget.isWalkableBlock
Lwalkable:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    mov x0, x19
    bl _nav_stable
    cbz w0, 9f
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    bl Lmalus
    fcmp s0, #0.0
    cset w0, eq
9:  ldp x29, x30, [sp], #32
    ret
; malus(x19, x20, w1, w2, w3) -> s0: what the kind of place there costs it
Lmalus:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x0, [x19, #EN_LEVEL]
    bl _path_type
    add x9, x20, #AI_MALUS
    ldr s0, [x9, w0, uxtw #2]
    ldp x29, x30, [sp], #16
    ret

; choose(x19, x20, x21, x0 who): chooseRamPosition and calculateRammingStartPosition: up to seven blocks away along
; each direction, four at least, the nearest that it can walk to
Lchoose:
    ENTER TI_SIZE + 64                  ; behind TI: four of i32 x, z, i64 squared distance
    str wzr, [x21, #RS_CAND]
    mov w9, #-1
    str w9, [x21, #RS_SINCE]
    mov x22, x0
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    add x1, sp, #TI_POS
    bl Lblockof
    mov w23, w1
    mov w24, w2
    mov w25, w3
    bl Lwalkable
    cbz w0, 9f
    mov w26, #0                         ; direction: north, east, south, west
    mov w27, #0                         ; starts found
1:  mov w0, #0                          ; its step in x and z
    mov w1, #0
    cmp w26, #1
    csinc w0, w0, wzr, ne
    cmp w26, #3
    csinv w0, w0, wzr, ne
    cmp w26, #2
    csinc w1, w1, wzr, ne
    cmp w26, #0
    csinv w1, w1, wzr, ne
    str w0, [x29, #160]                 ; spare words of the frame
    str w1, [x29, #164]
    mov w28, #1
2:  ldr w0, [x29, #160]
    ldr w3, [x29, #164]
    madd w1, w0, w28, w23
    madd w3, w3, w28, w25
    mov w2, w24
    bl Lwalkable
    cbz w0, 3f
    add w28, w28, #1
    cmp w28, #7
    b.le 2b
3:  sub w28, w28, #1                    ; how far it goes
    cmp w28, #4
    b.lt 6f
    ldr w0, [x29, #160]
    ldr w3, [x29, #164]
    madd w4, w0, w28, w23
    madd w5, w3, w28, w25
    mov x0, x19
    bl _land_feet
    sub w1, w4, w1
    sub w2, w24, w2
    sub w3, w5, w3
    smull x6, w1, w1
    smaddl x6, w2, w2, x6
    smaddl x6, w3, w3, x6
    add x9, sp, #TI_SIZE                ; in order, behind those as near
    add x10, x9, w27, uxtw #4
4:  cmp x10, x9
    b.eq 5f
    ldur x7, [x10, #-8]
    cmp x7, x6
    b.le 5f
    ldp x7, x8, [x10, #-16]
    stp x7, x8, [x10], #-16
    b 4b
5:  stp w4, w5, [x10]
    str x6, [x10, #8]
    add w27, w27, #1
6:  add w26, w26, #1
    cmp w26, #4
    b.lo 1b
    add x26, sp, #TI_SIZE
7:  cbz w27, 9f
    sub w27, w27, #1
    mov x0, x19
    ldp w1, w3, [x26]
    mov w2, w24
    mov w4, #0
    bl _nav_create
    cbz x0, 8f
    ldr w9, [x0, #PH_REACHED]
    cbnz w9, 10f
8:  add x26, x26, #16
    b 7b
10: ldp w1, w3, [x26]
    stp w1, w24, [x21, #RS_START]
    str w3, [x21, #RS_START+8]
    add x9, x21, #RS_TPOS
    stp w23, w24, [x9]
    str w25, [x9, #8]
    mov w9, #1
    str w9, [x21, #RS_CAND]
    add x0, x21, #RS_WHO
    mov x1, x22
    bl _ai_remember
9:  LEAVE

; walkto(x19, d0-d2, d3 speed): PathNavigation.moveTo onto that very block
Lwalkto:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str d3, [sp, #16]
    mov x0, x19
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    mov w4, #0
    bl _nav_create
    cbz x0, 1f
    mov x1, x0
    mov x0, x19
    ldr d0, [sp, #16]
    bl _nav_start
1:  ldp x29, x30, [sp], #32
    ret

Lram_tick:
    LBEGIN TI_SIZE
    ldp w9, w10, [x21]
    add w10, w10, #1
    str w10, [x21, #RS_TIME]
    cmp w9, #RP_START
    b.eq 20f
    b.hi 21f
    cbz w9, 99f
    ; PrepareRamNearestTarget.tick
    ldr w9, [x21, #RS_CAND]
    cbz w9, 99f
    add x0, x21, #RS_WHO
    bl _ai_who
    cbz x0, 99f
    mov x22, x0
    mov x1, sp
    bl _ai_info
    cbz w0, 99f
    mov x0, x19
    mov x1, sp
    bl _land_look_eyes
    mov x0, x19
    bl _land_feet
    ldp w9, w10, [x21, #RS_START]
    ldr w11, [x21, #RS_START+8]
    cmp w1, w9
    ccmp w2, w10, #0, eq
    ccmp w3, w11, #0, eq
    cset w23, eq                        ; it stands at its start
    mov x0, x19
    bl _nav_done
    cbz w0, 1f
    cbnz w23, 1f
    ldp w9, w10, [x21, #RS_START]
    ldr w11, [x21, #RS_START+8]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d3, #1.25
    bl Lwalkto
1:  add x1, sp, #TI_POS
    bl Lblockof
    add x9, x21, #RS_TPOS
    ldp w9, w10, [x9]
    ldr w11, [x21, #RS_TPOS+8]
    cmp w1, w9
    ccmp w2, w10, #0, eq
    ccmp w3, w11, #0, eq
    b.eq 2f
    mov w1, #0                          ; the target moved
    bl Llower
    mov x0, x19
    bl _nav_stop
    mov x0, x22
    bl Lchoose
    b 99f
2:  cbz w23, 99f
    mov w1, #1
    bl Llower
    ldr w9, [x19, #EN_AGE]
    ldr w10, [x21, #RS_SINCE]
    cmp w10, #0
    csel w10, w9, w10, lt
    str w10, [x21, #RS_SINCE]
    sub w9, w9, w10
    cmp w9, #20
    b.lt 99f
    ldp w9, w10, [x21, #RS_TPOS]        ; getEdgeOfBlock
    ldr w11, [x21, #RS_TPOS+8]
    ldr w12, [x21, #RS_START]
    ldr w13, [x21, #RS_START+8]
    subs w12, w9, w12
    cset w14, gt
    csinv w12, w14, wzr, ge
    subs w13, w11, w13
    cset w14, gt
    csinv w13, w14, wzr, ge
    fmov d6, #0.5
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    scvtf d3, w12
    scvtf d4, w13
    fadd d0, d0, d6
    fmul d3, d3, d6
    fadd d0, d0, d3
    fadd d2, d2, d6
    fmul d4, d4, d6
    fadd d2, d2, d4
    stp d0, d1, [x21, #RS_AT]
    str d2, [x21, #RS_AT+16]
    mov x0, x19
    bl _ent_voice_pitch
    fmov s8, s0
    mov w1, #SN_PREPARE
    bl Lvoice
    mov x0, x19
    fmov s0, #1.0
    fmov s1, s8
    bl _land_play
    str wzr, [x21, #RS_CAND]
    mov w9, #RP_START
    str w9, [x21]
    b 99f
20: ; RamTarget.start
    mov x0, x19
    bl _land_feet
    scvtf d0, w1
    scvtf d1, w3
    ldr d2, [x21, #RS_AT]
    ldr d3, [x21, #RS_AT+16]
    fsub d0, d0, d2
    fsub d1, d1, d3
    bl Lunit
    stp d0, d1, [x21, #RS_DIR]
    mov w9, #RP_RAM
    stp w9, wzr, [x21]
    ldp d0, d1, [x21, #RS_AT]
    ldr d2, [x21, #RS_AT+16]
    fmov d3, #3.0
    bl Lwalkto
21: bl Lramming
99: LEAVE
; unit(d0 x, d1 z) -> d0, d1: Vec3.normalize of a flat one. Leaf
Lunit:
    fmul d2, d0, d0
    fmul d3, d1, d1
    fadd d2, d2, d3
    fsqrt d2, d2
    LFD d3, 0x3ee4f8b580000000          ; 1.0e-5f
    fcmp d2, d3
    b.mi 1f
    fdiv d0, d0, d2
    fdiv d1, d1, d2
    ret
1:  movi d0, #0
    movi d1, #0
    ret

; ramming(x19, x20, x21): RamTarget.tick
Lramming:
    ENTER TI_SIZE + 16
    bl Lrammed
    cbz x0, 5f
    mov x22, x0
    ; the blow: 2, a kid's 1, by mob_attack_no_aggro
    ldr w9, [x19, #EN_FLAGS]
    fmov s0, #2.0
    fmov s1, #1.0
    fmov d8, #2.5
    fmov d9, #1.0
    tst w9, #EF2_BABY
    fcsel s0, s1, s0, ne
    fcsel d8, d9, d8, ne                ; the force of its push
    mov x0, x22
    cmp x22, #1
    b.eq 1f
    ldr w9, [x22, #EN_TYPE]
    LDG w10, Lstand
    cmp w9, w10
    b.eq 2f                             ; an armor stand takes no harm from it
1:  mov x0, x19
    mov x1, x22
    LDG w2, Lnoaggro
    bl _land_bite_as
2:  LDG w1, Lx_speed
    bl Llevel
    mov w23, w0
    LDG w1, Lx_slow
    bl Llevel
    sub w0, w23, w0
    scvtf s1, w0
    fmov s2, #0.25
    fmul s1, s1, s2
    ldr s0, [x19, #EN_SPEED]
    LFS s2, 0x3fd33333                  ; 1.65f
    fmul s0, s0, s2
    LFS s2, 0x3e4ccccd                  ; 0.2f
    fmaxnm s0, s0, s2
    fmov s2, #3.0
    fminnm s0, s0, s2
    fadd s0, s0, s1
    fcvt d0, s0
    fmul d0, d0, d8
    ldp d1, d2, [x21, #RS_DIR]
    cmp x22, #1
    b.eq 3f
    ldr w9, [x22, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 4f
    mov x0, x22
    bl _ent_knockback
    b 4f
3:  ADR x0, _sv_vit
    bl _vit_knockback
4:  bl Lfinish
    mov w1, #SN_IMPACT
    bl Lvoice
    fmov s0, #1.0
    bl Lsay
    b 9f
5:  bl Lhornblock
    cbz w0, 7f
    mov w1, #SN_IMPACT
    bl Lvoice
    fmov s0, #1.0
    bl Lsay
    bl Ldrophorn
    cbz w0, 6f
    LDG w1, Ls_break
    fmov s0, #1.0
    bl Lsay
6:  bl Lfinish
    b 9f
7:  mov x0, x19
    bl _nav_done
    cbnz w0, 6b
9:  LEAVE
; level(x19, w1 effect or -1) -> w0: its level, 0 without it
Llevel:
    tbnz w1, #31, 1f
    str x30, [sp, #-16]!
    mov x0, x19
    bl _ent_effect
    add w0, w0, #1
    ldr x30, [sp], #16
    ret
1:  mov w0, #0
    ret

; rammed(x19) -> x0 who or 0: the first in its own box: mobs, then the player, then armor stands
Lrammed:
    ENTER TI_SIZE
    mov x0, x19
    ADR x1, Lhitmob
    movi d0, #0
    movi d1, #0
    bl _land_any
    cbnz x0, 9f
    mov x0, #1
    mov x1, sp
    bl _ai_info
    cbz w0, 5f
    ldr w9, [sp, #TI_FLAGS]
    MOV32 w10, (TIF_ALIVE | TIF_CREATIVE | TIF_SPECTATOR)
    and w9, w9, w10
    cmp w9, #TIF_ALIVE
    b.ne 5f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp s3, s4, [x19, #EN_WIDTH]
    fcvt d3, s3
    fcvt d4, s4
    fmov d5, #0.5
    fmul d3, d3, d5
    add x9, sp, #TI_BOX
    ldp d16, d17, [x9]
    ldp d18, d19, [x9, #16]
    ldp d20, d21, [x9, #32]
    fsub d6, d0, d3
    fadd d7, d0, d3
    fcmp d6, d19
    b.pl 5f
    fcmp d16, d7
    b.pl 5f
    fadd d7, d1, d4
    fcmp d1, d20
    b.pl 5f
    fcmp d17, d7
    b.pl 5f
    fsub d6, d2, d3
    fadd d7, d2, d3
    fcmp d6, d21
    b.pl 5f
    fcmp d18, d7
    b.pl 5f
    mov x0, #1
    b 9f
5:  mov x0, x19
    ADR x1, Lhitstand
    movi d0, #0
    movi d1, #0
    bl _land_any
9:  LEAVE
Lhitmob:
    ldr w9, [x1, #EN_TYPE]
    LDG w10, Lstand
    cmp w9, w10
    b.ne Lramable
    mov w0, #0
    ret
Lhitstand:
    ldr w9, [x1, #EN_TYPE]
    LDG w10, Lstand
    cmp w9, w10
    b.eq Lramable
    mov w0, #0
    ret

; hornblock(x19) -> w0 1: the block one step ahead or the one above it snaps a horn
Lhornblock:
    ENTER
    ldr d0, [x19, #EN_VEL]
    ldr d1, [x19, #EN_VEL+16]
    bl Lunit
    ldp d2, d3, [x19, #EN_POS]
    ldr d4, [x19, #EN_POS+16]
    fadd d0, d2, d0
    fadd d1, d4, d1
    fcvtms w22, d0
    fcvtms w23, d3
    fcvtms w24, d1
    mov w25, #2
1:  mov x0, x19
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl _land_block
    LDG w0, Lt_snaps
    tbnz w0, #31, 8f
    bl _tag_has
    cbnz w0, 9f
    add w23, w23, #1
    subs w25, w25, #1
    b.ne 1b
8:  mov w0, #0
9:  LEAVE

; drophorn(x19) -> w0 1: Goat.dropHorn: one of those left, with the tune its UUID stands for
Ldrophorn:
    ENTER SK_SIZE + 32 + 64
    mov w0, #0
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.ne 9f
    ldr w22, [x19, #LD_FLAGS]
    and w9, w22, #(DF_NOLEFT | DF_NORIGHT)
    cmp w9, #(DF_NOLEFT | DF_NORIGHT)
    b.eq 9f
    mov w10, #(DF_NOLEFT | DF_NORIGHT)
    eor w10, w10, w9                    ; the last one, if it is that
    cbnz w9, 1f
    add x0, x19, #EN_RNG
    bl _lr_bool
    mov w9, #DF_NOLEFT
    mov w10, #DF_NORIGHT
    cmp w0, #0
    csel w10, w9, w10, ne
1:  orr w22, w22, w10
    str w22, [x19, #LD_FLAGS]
    ; how it flies
    LFLOAT
    LFS s8, 0x3e4ccccd                  ; 0.2f
    fadd s9, s8, s8
    fmul s0, s0, s9
    fsub s10, s0, s8
    LFLOAT
    LFS s1, 0x3f333333                  ; 0.7f
    LFS s2, 0x3e99999a                  ; 0.3f
    fsub s1, s1, s2
    fmul s0, s0, s1
    fadd s11, s0, s2
    LFLOAT
    fmul s0, s0, s9
    fsub s12, s0, s8
    ; the horn
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    LDG w9, Lhorn
    mov w10, #1
    stp w9, w10, [sp]
    add x0, sp, #SK_SIZE
    ldp w1, w2, [x19, #EN_UUID]
    ldp w3, w4, [x19, #EN_UUID+8]
    eor w1, w1, w2
    eor w1, w1, w3
    eor w1, w1, w4
    sxtw x1, w1
    bl _lr_seed
    add x0, sp, #SK_SIZE
    mov w1, #4
    bl _lr_bound
    add x9, x19, #LX_SCREAM
    ldrb w9, [x9]
    add w0, w0, w9, lsl #2
    cbz w0, 2f                          ; ponder is what every horn plays without a word
    ADR x9, Lhorns
    ldr x23, [x9, w0, uxtw #3]
    add x24, sp, #SK_SIZE               ; NW
    mov x0, x24
    bl _nbtw_init
    mov x0, x24
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x24
    CSTR x1, "minecraft:instrument"
    mov x2, x23
    bl _nbtw_string
    mov x0, x24
    bl _nbtw_end
    add x0, sp, #SK_SIZE + 32
    ldp x1, x2, [x24]
    bl _nbtr_root
    cbz w0, 3f
    mov x0, sp
    add x1, sp, #SK_SIZE + 32
    bl _item_comp_set
3:  mov x0, x24
    bl _nbtw_free
2:  ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _ent_drop
    cbz x0, 4f
    fcvt d0, s10
    fcvt d1, s11
    fcvt d2, s12
    stp d0, d1, [x0, #EN_VEL]
    str d2, [x0, #EN_VEL+16]
    str wzr, [x0, #EN_PICKUP]
4:  mov x0, sp
    bl _item_clear
    mov w0, #1
9:  LEAVE

; ---------------------------------------------------------------- the long jump
.set LJ_TRIES, 0
.set LJ_PREP, 4                 ; i32 ticks since the place was chosen
.set LJ_CHOSEN, 8               ; u32
.set LJ_MID, 12                 ; u32 LONG_JUMP_MID_JUMP
.set LJ_AIR, 16                 ; i32 ticks it flies, -1 = it has just leapt
.set LJ_FRESH, 20               ; u32 the places around have not been drawn from yet
.set LJ_POS, 24                 ; f64[3] where it stood when it began
.set LJ_V, 48                   ; f64[3] the leap
.set LJ_LOOK, 72                ; f64[3]
.set LJ_SIZE, 96
.set LJ_W, 5                    ; blocks to every side
.set LJ_SIDE, 2*LJ_W + 1
.set LJ_N, LJ_SIDE*LJ_SIDE*LJ_SIDE
GOALDEF _gl_goat_jump, GF_MOVE | GF_LOOK | GF_EVERY, Ljp_use, Ljp_cont, Ljp_start, Ljp_stop, Ljp_tick
; the same while it flies: then no other goal takes over
GOALDEF _gl_goat_flight, GF_MOVE | GF_LOOK | GF_EVERY | GF_NOINT, Ljp_use, Ljp_cont, Ljp_start, Ljp_stop, Ljp_tick

; sample(x19, w1 divisor): TIME_BETWEEN_LONG_JUMPS of the level's random
Lsample:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    ldr x0, [x19, #EN_LEVEL]
    add x0, x0, #LVL_RNG
    mov w1, #601
    bl _lr_bound
    add w0, w0, #600
    ldr w1, [sp, #16]
    udiv w0, w0, w1
    add w0, w0, #1
    STW w0, x19, LX_JUMP
    ldp x29, x30, [sp], #32
    ret
Ljp_use:
    LBEGIN
    mov w0, #0
    LDW w9, x19, LX_JUMP
    cbnz w9, 9f
    LDW w9, x19, LX_RAM
    cmp w9, #0
    b.le 9f
    mov x0, x19
    bl _nav_done
    cbz w0, 9f
    bl Lfree
    cbz w0, 9f
    ldr w9, [x19, #EN_FLAGS]
    mov w10, #(EF2_GROUND | EF2_INWATER | EF2_INLAVA)
    and w9, w9, w10
    cmp w9, #EF2_GROUND
    b.ne 5f
    mov x0, x19
    bl _land_feet
    bl _land_block
    LDG w9, Lhoney
    cmp w1, w9
    mov w0, #1
    b.ne 9f
5:  mov w1, #2
    bl Lsample
    mov w0, #0
9:  LEAVE
Ljp_start:
    stp xzr, xzr, [x2]
    mov w9, #20
    str w9, [x2, #LJ_TRIES]
    mov w9, #1
    stp w9, w9, [x2, #LJ_AIR]
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    stp d0, d1, [x2, #LJ_POS]
    str d2, [x2, #LJ_POS+16]
    ret
Ljp_cont:
    LBEGIN
    ldr w9, [x21, #LJ_MID]
    cbz w9, 3f
    ldr w22, [x21, #LJ_AIR]
    add w22, w22, #1
    str w22, [x21, #LJ_AIR]
    cbnz w22, 1f
    mov w1, #1
    bl Lpose
1:  ldr w9, [x19, #EN_FLAGS]
    mov w0, #0
    tst w9, #EF2_GROUND
    b.ne 9f
    cmp w22, #100
    cset w0, le
    b 9f
3:  ldp d0, d1, [x21, #LJ_POS]
    ldr d2, [x21, #LJ_POS+16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fcmp d0, d3
    fccmp d1, d4, #0, eq
    fccmp d2, d5, #0, eq
    b.ne 5f
    ldr w9, [x21, #LJ_TRIES]
    cmp w9, #0
    b.le 5f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.ne 5f
    ldr w9, [x21, #LJ_CHOSEN]
    ldr w10, [x21, #LJ_FRESH]
    orr w9, w9, w10
    mov w0, #1
    cbnz w9, 9f
5:  mov w1, #2
    bl Lsample
    mov w0, #0
9:  LEAVE
Ljp_stop:
    LBEGIN
    ldr w9, [x21, #LJ_MID]
    cbz w9, 5f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.eq 2f
    LFD d3, 0x3fb99999a0000000          ; 0.1f
    ldr d0, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    fmul d0, d0, d3
    fmul d2, d2, d3
    str d0, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
    LDG w1, Ls_step
    fmov s0, #2.0
    bl Lsay
2:  mov w1, #0
    bl Lpose
    mov w1, #1
    bl Lsample
5:  str xzr, [x19, #E_TRAVEL]
    mov x9, x21
    mov w10, #LJ_SIZE
6:  stp xzr, xzr, [x9], #16
    subs w10, w10, #16
    b.ne 6b
    ADR x9, _gl_goat_jump
    stur x9, [x21, #GS_GOAL - GS_STATE]
    LEAVE
Ljp_tick:
    LBEGIN
    ldr w9, [x21, #LJ_MID]
    cbnz w9, 9f
    ldr w9, [x21, #LJ_CHOSEN]
    cbnz w9, 1f
    ldr w9, [x21, #LJ_TRIES]
    sub w9, w9, #1
    str w9, [x21, #LJ_TRIES]
    bl Lpick
    b 9f
1:  mov x0, x19
    ldp d0, d1, [x21, #LJ_LOOK]
    ldr d2, [x21, #LJ_LOOK+16]
    bl _ai_look_at
    ldr w9, [x21, #LJ_PREP]
    add w9, w9, #1
    str w9, [x21, #LJ_PREP]
    cmp w9, #40
    b.lt 9f
    ; the leap
    ldr s0, [x19, #EN_BODYYAW]
    str s0, [x19, #EN_YAW]
    ADR x9, Lglide
    str x9, [x19, #E_TRAVEL]
    LDG w1, Lx_boost
    bl Llevel
    scvtf s3, w0
    LFS s4, 0x3dcccccd                  ; 0.1f
    fmul s3, s4, s3
    fcvt d3, s3
    ldp d0, d1, [x21, #LJ_V]
    ldr d2, [x21, #LJ_V+16]
    fmul d4, d0, d0
    fmul d5, d1, d1
    fmul d6, d2, d2
    fadd d4, d4, d5
    fadd d4, d4, d6
    fsqrt d4, d4
    fadd d3, d4, d3
    fdiv d3, d3, d4
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
    mov w9, #1
    mov w10, #-1
    stp w9, w10, [x21, #LJ_MID]
    ADR x9, _gl_goat_flight
    stur x9, [x21, #GS_GOAL - GS_STATE]
    mov w1, #SN_LEAP
    bl Lvoice
    fmov s0, #1.0
    bl Lsay
9:  LEAVE

; pose(x19, w1 1 = Pose.LONG_JUMPING): seven tenths of its size; back at full size it moves out of a wall
Lpose:
    ENTER 48
    mov w22, w1
    LROW x9, x19
    LLDP s0, s1, x9, LS_W
    ldr s2, [x9, #LS_E]
    ldr w10, [x19, #EN_FLAGS]
    tst w10, #EF2_BABY
    b.eq 1f
    ldp s0, s1, [x9, #LS_BABYW]
    ldr s2, [x9, #LS_BABYE]
1:  cbz w22, 2f
    LFS s3, 0x3f333333                  ; 0.7f
    fmul s0, s0, s3
    fmul s1, s1, s3
    fmul s2, s2, s3
2:  ldr s8, [x19, #EN_WIDTH]
    fsub s8, s0, s8
    mov x0, x19
    bl _ent_set_size
    cbnz w22, 9f
    ; Entity.fudgePositionAfterSizeChange, by trying the sides and corners it may move to
    fcvt d8, s8
    fmov d0, #0.5
    fmul d8, d8, d0
    LFD d0, 0x3eb0c6f7a0b5ed8d          ; 1e-6
    fadd d8, d8, d0
    ldr d9, [x19, #EN_POS]
    ldr d10, [x19, #EN_POS+16]
    mov w23, #0
3:  bl Lblocked
    cbz w0, 8f
    cmp w23, #8
    b.eq 7f
    adr x9, Lsides
    add x9, x9, w23, uxtw #1
    ldrsb w10, [x9]
    ldrsb w11, [x9, #1]
    add w23, w23, #1
    scvtf d0, w10
    scvtf d1, w11
    fmul d0, d0, d8
    fmul d1, d1, d8
    fadd d0, d9, d0
    fadd d1, d10, d1
    str d0, [x19, #EN_POS]
    str d1, [x19, #EN_POS+16]
    b 3b
7:  str d9, [x19, #EN_POS]
    str d10, [x19, #EN_POS+16]
8:  cbz w23, 9f
    mov x0, x19
    bl _ent_moved
9:  LEAVE
Lsides: .byte 1, 0, -1, 0, 0, 1, 0, -1, 1, 1, 1, -1, -1, 1, -1, -1
.p2align 2
; blocked(x19) -> w0 1: a block is in its box
Lblocked:
    ENTER 48
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp s3, s4, [x19, #EN_WIDTH]
    fcvt d3, s3
    fcvt d4, s4
    fmov d5, #0.5
    fmul d3, d3, d5
    LFD d5, 0x3e7ad7f29abcaf48          ; 1e-7: to touch is no harm
    fsub d3, d3, d5
    bl Lputbox
    mov x1, sp
    ldr x0, [x19, #EN_LEVEL]
    bl _path_blocked
    LEAVE
; putbox(d0-d2 feet, d3 half width, d4 height): the box at sp of who calls. Leaf
Lputbox:
    fsub d5, d0, d3
    stp d5, d1, [sp]
    fsub d5, d2, d3
    fadd d6, d0, d3
    stp d5, d6, [sp, #16]
    fadd d5, d1, d4
    fadd d6, d2, d3
    stp d5, d6, [sp, #32]
    ret

; pick(x19, x20, x21): LongJumpToRandomPos.pickCandidate: places around it, the far ones more often, until one is good
; to land on, in reach of a leap, and not in reach on foot
.set PK_W, 0                    ; u8 weights in the order z, y, x: the squared distance, 0 = drawn
.set PK_WLEN, (LJ_N + 15) & ~15
.set PK_T, PK_WLEN              ; i32[3] the place
.set PK_SIZE, PK_WLEN + 16
Lpick:
    ENTER PK_SIZE
    str wzr, [x21, #LJ_FRESH]
    mov x0, x19
    bl _land_feet
    mov w23, w1
    mov w24, w2
    mov w25, w3
    mov x9, sp
    mov w22, #0                         ; the weights left
    mov w10, #-LJ_W
1:  mov w11, #-LJ_W
2:  mov w12, #-LJ_W
3:  mul w13, w10, w10
    madd w13, w11, w11, w13
    madd w13, w12, w12, w13
    strb w13, [x9], #1
    add w22, w22, w13
    add w12, w12, #1
    cmp w12, #LJ_W
    b.le 3b
    add w11, w11, #1
    cmp w11, #LJ_W
    b.le 2b
    add w10, w10, #1
    cmp w10, #LJ_W
    b.le 1b
    mov x10, sp
    add x10, x10, #PK_WLEN
4:  cmp x9, x10
    b.hs 5f
    strb wzr, [x9], #1
    b 4b
5:  cbz w22, 99f
    ldr x0, [x19, #EN_LEVEL]
    add x0, x0, #LVL_RNG
    mov w1, w22
    bl _lr_bound
    mov x9, sp                          ; the first where the sum goes past the draw
6:  ldr q0, [x9]
    uaddlv h1, v0.16b
    umov w10, v1.h[0]
    subs w11, w0, w10
    b.mi 7f
    mov w0, w11
    add x9, x9, #16
    b 6b
7:  ldrb w10, [x9], #1
    subs w0, w0, w10
    b.pl 7b
    sub x9, x9, #1
    strb wzr, [x9]
    sub w22, w22, w10
    mov x11, sp
    sub x9, x9, x11
    mov w10, #LJ_SIDE
    udiv w11, w9, w10
    msub w12, w11, w10, w9              ; x
    udiv w13, w11, w10                  ; z
    msub w14, w13, w10, w11             ; y
    sub w26, w12, #LJ_W
    sub w28, w13, #LJ_W
    orr w9, w26, w28
    cbz w9, 5b                          ; its own column
    add w26, w26, w23
    add w28, w28, w25
    sub w27, w14, #LJ_W
    add w27, w27, w24
    ; defaultAcceptableLandingSpot
    mov x0, x19
    mov w1, w26
    sub w2, w27, #1
    mov w3, w28
    bl _land_block
    ldr w9, [x2, #ST_FLAGS]
    tst w9, #SF_SOLIDRENDER
    b.eq 5b
    mov w1, w26
    mov w2, w27
    mov w3, w28
    bl Lmalus
    fcmp s0, #0.0
    b.ne 5b
    scvtf d0, w26
    scvtf d1, w27
    scvtf d2, w28
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    stp d0, d1, [x21, #LJ_LOOK]
    str d2, [x21, #LJ_LOOK+16]
    bl Larc
    cbz w0, 5b
    ; a path of at most 8 blocks
    add x1, sp, #PK_T
    stp w26, w27, [x1]
    str w28, [x1, #8]
    ldr d8, [x20, #AI_FOLLOW]
    ldr s9, [x20, #AI_NPATHLEN]
    fmov d0, #8.0
    fmov s1, #8.0
    str d0, [x20, #AI_FOLLOW]
    str s1, [x20, #AI_NPATHLEN]
    mov x0, x19
    mov w2, #1
    mov w3, #0
    bl _nav_create_any
    str d8, [x20, #AI_FOLLOW]
    str s9, [x20, #AI_NPATHLEN]
    cbz x0, 8f
    ldr w9, [x0, #PH_REACHED]
    cbnz w9, 5b
8:  mov w9, #1
    stp wzr, w9, [x21, #LJ_PREP]
99: LEAVE

; arc(x19, x21 with LJ_LOOK) -> w0 1 and LJ_V: LongJumpToRandomPos.calculateOptimalJumpVector: the four angles in a
; random order, the first whose arc needs no more than its strength and is free of blocks
Larc:
    ENTER 16
    MOV32 w9, 0x504b4641                ; 65, 70, 75, 80
    str w9, [sp]
    mov w22, #4
1:  ADR x0, Lshuf
    mov w1, w22
    bl _lr_bound
    mov x9, sp
    sub w22, w22, #1
    ldrb w10, [x9, w22, uxtw]
    ldrb w11, [x9, w0, uxtw]
    strb w11, [x9, w22, uxtw]
    strb w10, [x9, w0, uxtw]
    cmp w22, #2
    b.hs 1b
    mov w22, #0
2:  mov x9, sp
    ldrb w1, [x9, w22, uxtw]
    bl Ljumpvec
    cbnz w0, 9f
    add w22, w22, #1
    cmp w22, #4
    b.lo 2b
    mov w0, #0
9:  LEAVE

; _land_jump_arc(EN*, const f64 target[3], f64 leap[3], s0 the part of its size it has while it leaps) -> w0 1 when it
; can leap there: the same for a frog
FN _land_jump_arc
    ENTER LJ_SIZE
    mov x19, x0
    mov x22, x2
    fmov s8, s0
    mov x21, sp
    ldp d0, d1, [x1]
    ldr d2, [x1, #16]
    stp d0, d1, [x21, #LJ_LOOK]
    str d2, [x21, #LJ_LOOK+16]
    bl Lids
    ADR x23, Lscale
    ldr w24, [x23]
    str s8, [x23]
    bl Larc
    str w24, [x23]
    ldp d0, d1, [x21, #LJ_V]
    ldr d2, [x21, #LJ_V+16]
    stp d0, d1, [x22]
    str d2, [x22, #16]
    LEAVE

; jumpvec(x19, x21, w1 angle) -> w0 1 and LJ_V: LongJumpUtil.calculateJumpVectorForAngle with its look for blocks
.set JV_DY, 0
.set JV_R, 8
.set JV_COS, 16                 ; of the angle
.set JV_SIN, 24
.set JV_V0R, 32
.set JV_V0Y, 40
.set JV_Q, 48                   ; f64[3] the point before
.set JV_P, 72                   ; f64[3] this one
.set JV_N, 96                   ; i32 points
.set JV_SIZE, 112
Ljumpvec:
    ENTER JV_SIZE
    mov w22, w1
    ldp d8, d9, [x21, #LJ_LOOK]
    ldr d10, [x21, #LJ_LOOK+16]
    ldp d11, d12, [x19, #EN_POS]
    ldr d13, [x19, #EN_POS+16]
    fsub d0, d8, d11
    fsub d1, d10, d13
    bl Lunit
    fmov d2, #0.5
    fmul d0, d0, d2
    fmul d1, d1, d2
    fsub d0, d8, d0                     ; half a block short
    fsub d1, d10, d1
    fsub d8, d0, d11                    ; the way
    fsub d9, d9, d12
    fsub d10, d1, d13
    str d9, [sp, #JV_DY]
    fmov d0, d10
    fmov d1, d8
    bl _hostile_atan2
    fmov d15, d0
    bl _fj_cos
    fmov d13, d0                        ; cosine and sine of the direction
    fmov d0, d15
    bl _fj_sin
    fmov d14, d0
    fmul d0, d8, d8
    fmul d1, d10, d10
    fadd d8, d0, d1                     ; the way squared
    fsqrt d0, d8
    str d0, [sp, #JV_R]
    ldr d11, [x19, #E_GRAV]
    ldr w9, [x19, #EN_FLAGS]
    movi d2, #0
    tst w9, #EF2_NOGRAV
    fcsel d11, d2, d11, ne
    scvtf s0, w22
    LFS s1, 0x40490fdb                  ; pi
    fmul s0, s0, s1
    mov w9, #180
    scvtf s1, w9
    fdiv s0, s0, s1
    fadd s1, s0, s0
    fcvt d10, s0
    fcvt d0, s1
    bl _fj_sin
    fmov d9, d0
    fmov d0, d10
    bl _fj_cos
    str d0, [sp, #JV_COS]
    fmov d0, d10
    bl _fj_sin
    str d0, [sp, #JV_SIN]
    ldr d1, [sp, #JV_COS]
    fmul d2, d1, d1
    ldr d3, [sp, #JV_R]
    fmul d3, d3, d9
    ldr d4, [sp, #JV_DY]
    fadd d4, d4, d4
    fmul d4, d4, d2
    fsub d3, d3, d4
    fmul d4, d8, d11
    fdiv d3, d4, d3                     ; the speed squared
    fcmp d3, #0.0
    b.mi 8f
    fsqrt d4, d3
    fmov d5, #1.5                       ; its strength 0.42f times 3.5714288f
    fcmp d4, d5
    b.gt 8f
    fmul d5, d4, d1
    fmul d6, d4, d0
    stp d5, d6, [sp, #JV_V0R]
    ; points along the arc
    fdiv d10, d0, d1                    ; the angle's tangent
    fadd d12, d3, d3
    fmul d12, d12, d2
    ldr d0, [sp, #JV_R]
    fdiv d1, d0, d5
    frintp d1, d1
    fcvtzs w9, d1
    lsl w23, w9, #1
    scvtf d1, w23
    fdiv d9, d0, d1                     ; how far apart
    movi d8, #0
    mov w24, #0
1:  add w9, w24, #1
    cmp w9, w23
    b.ge 5f
    fadd d8, d8, d9
    fmul d0, d10, d8
    fmul d1, d8, d8
    fmul d1, d1, d11
    fdiv d1, d1, d12
    fsub d0, d0, d1
    ldp d2, d3, [x19, #EN_POS]
    ldr d4, [x19, #EN_POS+16]
    fmul d5, d8, d13
    fmul d6, d8, d14
    fadd d2, d2, d5
    fadd d3, d3, d0
    fadd d4, d4, d6
    stp d2, d3, [sp, #JV_P]
    str d4, [sp, #JV_P+16]
    cbz w24, 2f
    add x0, sp, #JV_Q
    add x1, sp, #JV_P
    bl Lclear
    cbz w0, 9f
2:  ldp d0, d1, [sp, #JV_P]
    ldr d2, [sp, #JV_P+16]
    stp d0, d1, [sp, #JV_Q]
    str d2, [sp, #JV_Q+16]
    add w24, w24, #1
    b 1b
5:  ldp d5, d1, [sp, #JV_V0R]
    LFD d3, 0x3fee666660000000          ; 0.95f
    fmul d0, d5, d13
    fmul d2, d5, d14
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    stp d0, d1, [x21, #LJ_V]
    str d2, [x21, #LJ_V+16]
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; clear(x19, const f64 from[3], const f64 to[3]) -> w0 1: LongJumpUtil.isClearTransition: its box of the leap fits at
; points no further apart than nine tenths of its smaller side
Lclear:
    ENTER 48
    mov x22, x1
    ldp d8, d9, [x0]
    ldr d10, [x0, #16]
    ldp d0, d1, [x1]
    ldr d2, [x1, #16]
    fsub d11, d0, d8
    fsub d12, d1, d9
    fsub d13, d2, d10
    ldp s3, s4, [x19, #EN_WIDTH]
    LDG s5, Lscale
    fmul s3, s3, s5
    fmul s4, s4, s5
    fminnm s5, s3, s4
    fcvt d5, s5
    fcvt d14, s3
    fmov d6, #0.5
    fmul d14, d14, d6                   ; half its width, and its height
    fcvt d15, s4
    fmul d0, d11, d11
    fmul d1, d12, d12
    fmul d2, d13, d13
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d0, d0
    fdiv d1, d0, d5
    frintp d1, d1
    fcvtzs w23, d1
    LFD d1, 0x3fecccccc0000000          ; 0.9f
    fmul d1, d5, d1
    LFD d2, 0x3ee4f8b580000000          ; 1.0e-5f
    movi d3, #0
    fdiv d4, d11, d0
    fdiv d5, d12, d0
    fdiv d6, d13, d0
    fcmp d0, d2
    fcsel d4, d3, d4, mi
    fcsel d5, d3, d5, mi
    fcsel d6, d3, d6, mi
    fmul d11, d4, d1
    fmul d12, d5, d1
    fmul d13, d6, d1
1:  subs w23, w23, #1
    b.mi 7f
    b.eq 2f
    fadd d8, d8, d11
    fadd d9, d9, d12
    fadd d10, d10, d13
    b 3f
2:  ldp d8, d9, [x22]
    ldr d10, [x22, #16]
3:  fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    fmov d3, d14
    fmov d4, d15
    bl Lputbox
    mov x1, sp
    ldr x0, [x19, #EN_LEVEL]
    bl _path_blocked
    cbz w0, 1b
    mov w0, #0
    b 9f
7:  mov w0, #1
9:  LEAVE

; glide(EN*): LivingEntity.travelInAir while shouldDiscardFriction holds: gravity, but nothing slows it
Lglide:
    ENTER
    mov x19, x0
    ldr w9, [x19, #EN_FLAGS]
    mov w10, #(EF2_INWATER | EF2_INLAVA)
    tst w9, w10
    b.eq 1f
    str xzr, [x19, #E_TRAVEL]           ; in water as ever
    bl _ent_travel
    ADR x9, Lglide
    str x9, [x19, #E_TRAVEL]
    b 9f
1:  LFS s8, 0x3ca3d70a                  ; 0.02f
    tst w9, #EF2_GROUND
    b.eq 2f
    LFS s0, 0x3f000011                  ; 0.500001f
    bl _ent_friction
    fmov s1, #1.0
    fsub s0, s1, s0                     ; computeModifiedFriction with the modifier 1
    fsub s0, s1, s0
    movi d2, #0
    fmaxnm s0, s0, s2
    fminnm s0, s0, s1
    ldr s8, [x19, #EN_SPEED]
    LFS s1, 0x3f19999a                  ; 0.6f
    fcmp s0, s1
    b.le 2f
    fmul s1, s0, s0
    fmul s1, s1, s0
    LFS s2, 0x3e5d2f1c                  ; 0.21600002f
    fdiv s1, s2, s1
    fmul s8, s8, s1
2:  mov x0, x19
    fmov s0, s8
    bl _ent_move_relative
    mov x0, x19
    bl _ent_move
    ldr d9, [x19, #EN_VEL+8]
    LDG w1, Lx_levit
    bl Llevel
    cbz w0, 3f
    scvtf d0, w0
    LFD d1, 0x3fa999999999999a          ; 0.05
    fmul d0, d1, d0
    fsub d0, d0, d9
    LFD d1, 0x3fc999999999999a          ; 0.2
    fmul d0, d0, d1
    fadd d9, d9, d0
    b 4f
3:  mov x0, x19
    bl _ent_gravity
    fsub d9, d9, d0
4:  str d9, [x19, #EN_VEL+8]
9:  LEAVE

; ---------------------------------------------------------------- hooks
; step(EN*): Goat.aiStep: the head and the pauses
Lgoat_step:
    LDW w9, x0, LX_LOWER-1              ; head, lowering
    ubfx w10, w9, #8, #8
    ubfx w9, w9, #0, #8
    cmp w10, #0
    mov w11, #1
    mov w12, #-2
    csel w11, w11, w12, ne
    add w9, w9, w11
    bic w9, w9, w9, asr #31
    mov w11, #20
    cmp w9, w11
    csel w9, w9, w11, lt
    add x10, x0, #LX_HEAD
    strb w9, [x10]
    scvtf s0, w9                        ; Goat.getRammingXHeadRot
    scvtf s1, w11
    fdiv s0, s0, s1
    ldr w9, [x0, #EN_FLAGS]
    fmov s1, #30.0
    LFS s2, 0x42520000                  ; 52.5
    tst w9, #EF2_BABY
    fcsel s1, s2, s1, ne
    fmul s0, s0, s1
    LFS s1, 0x3c8efa35                  ; pi / 180
    fmul s0, s0, s1
    str s0, [x0, #LD_D4]
    LLDP w9, w10, x0, LX_JUMP
    cmp w9, #0
    cset w11, gt
    sub w9, w9, w11
    cmp w10, #0
    cset w11, gt
    sub w10, w10, w11
    LSTP w9, w10, x0, LX_JUMP
    ret

Lgoat_ambient:
    mov w2, #SN_AMBIENT
; pairsound(EN*, w2 GS_*) -> w0. Leaf
Lpairsound:
    add x9, x0, #LX_SCREAM
    ldrb w9, [x9]
    ADR x10, Lgsnd
    add x10, x10, w2, uxtw #3
    ldr w0, [x10, w9, uxtw #2]
    ret
Lgoat_hsound:
    str x30, [sp, #-16]!
    mov x11, x0
    mov w2, #SN_DEATH
    bl Lpairsound
    mov w1, w0
    mov x0, x11
    mov w2, #SN_HURT
    bl Lpairsound
    ldr x30, [sp], #16
    ret
Lgoat_eat:                              ; the level draws its pitch
    ENTER
    mov x19, x0
    ldr x0, [x19, #EN_LEVEL]
    add x0, x0, #LVL_RNG
    bl _lr_float
    LFS s1, 0x3ecccccd                  ; 0.4f
    fmul s0, s0, s1
    LFS s1, 0x3f4ccccd                  ; 0.8f
    fadd s8, s0, s1
    mov w1, #SN_EAT
    bl Lvoice
    mov x0, x19
    fmov s0, #1.0
    fmov s1, s8
    bl _land_play
    LEAVE

; click(EN*, w1 item, LVL*, SK*): a bucket on a grown one gives milk
Lgoat_click:
    LDG w9, Lbucket
    cmp w1, w9
    b.ne 8f
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.ne 8f
    ENTER
    mov x19, x0
    ADR x9, _passive_give
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    LDG w10, Lmilk
    mov w11, #1
    stp w10, w11, [x9]
    mov w1, #SN_MILK
    bl Lvoice
    fmov s0, #1.0
    bl Lsay
    mov w0, #PR_SWAPPED
    LEAVE
8:  mov w0, #-1
    ret

; memories(x19, x20 LR*): GoatAi.initMemories
Lmemories:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x20
    mov w1, #601
    bl _lr_bound
    add w0, w0, #601                    ; one more than the ticks
    STW w0, x19, LX_JUMP
    mov x0, x20
    mov w1, #5401
    bl _lr_bound
    add w0, w0, #600
    STW w0, x19, LX_RAM
    ldp x29, x30, [sp], #16
    ret
; twopercent(x20 LR*) -> w0 1
Ltwopercent:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x20
    bl _lr_double
    LFD d1, 0x3f947ae147ae147b          ; 0.02
    fcmp d0, d1
    cset w0, mi
    ldp x29, x30, [sp], #16
    ret
; fin(EN*, LVL*, w2, PG*): Goat.finalizeSpawn
Lgoat_fin:
    ENTER
    mov x19, x0
    mov x21, x1
    mov x22, x3
    add x20, x1, #LVL_RNG
    bl Lmemories
    bl Ltwopercent
    add x9, x19, #LX_SCREAM
    strb w0, [x9]
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.ne 1f
    mov x0, x20
    bl _lr_float
    LFS s1, 0x3dcccccd                  ; 0.1f
    fcmp s0, s1
    b.pl 1f
    mov x0, x20
    bl _lr_bool
    mov w9, #DF_NOLEFT
    mov w10, #DF_NORIGHT
    cmp w0, #0
    csel w9, w9, w10, ne
    ldr w10, [x19, #LD_FLAGS]
    orr w9, w9, w10
    str w9, [x19, #LD_FLAGS]
1:  mov x0, x19
    mov x1, x21
    mov x3, x22
    bl _land_fin_age
    LEAVE
; child(EN *child, EN *parent, EN *partner): Goat.getBreedOffspring
Lgoat_child:
    ENTER
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr x20, [x0, #EN_LEVEL]
    add x20, x20, #LVL_RNG
    bl Lmemories
    mov x0, x20
    bl _lr_bool
    cmp w0, #0
    csel x9, x21, x22, ne
    add x9, x9, #LX_SCREAM
    ldrb w0, [x9]
    cbnz w0, 1f
    bl Ltwopercent
1:  add x9, x19, #LX_SCREAM
    strb w0, [x9]
    LEAVE

; write(EN*, NW*)
Lgoat_write:
    ENTER
    mov x19, x0
    mov x20, x1
    add x9, x19, #LX_SCREAM
    ldrb w2, [x9]
    LNUM _nbtw_byte, "IsScreamingGoat"
    ldr w21, [x19, #LD_FLAGS]
    tst w21, #DF_NOLEFT
    cset w2, eq
    LNUM _nbtw_byte, "HasLeftHorn"
    tst w21, #DF_NORIGHT
    cset w2, eq
    LNUM _nbtw_byte, "HasRightHorn"
    mov x0, x20
    CSTR x1, "Brain"
    bl _nbtw_begin
    mov x0, x20
    CSTR x1, "memories"
    bl _nbtw_begin
    LDW w21, x19, LX_JUMP
    cbz w21, 1f
    mov x0, x20
    CSTR x1, "minecraft:long_jump_cooling_down"
    bl _nbtw_begin
    sub w2, w21, #1
    LNUM _nbtw_int, "value"
    mov x0, x20
    bl _nbtw_end
1:  mov x0, x20
    bl _nbtw_end
    mov x0, x20
    bl _nbtw_end
    LEAVE
; read(EN*, const NV*)
Lgoat_read:
    ENTER 64
    mov x19, x0
    mov x20, x1
.macro GRFLAG key, dflt
    mov x0, x20
    CSTR x1, "\key"
    mov w2, #\dflt
    bl _land_nbt_int
    tst w0, #0xff
.endm
    GRFLAG "IsScreamingGoat", 0
    cset w0, ne
    add x9, x19, #LX_SCREAM
    strb w0, [x9]
    ldr w21, [x19, #LD_FLAGS]
    and w21, w21, #~(DF_NOLEFT | DF_NORIGHT)
    GRFLAG "HasLeftHorn", 1
    orr w9, w21, #DF_NOLEFT
    csel w21, w9, w21, eq
    GRFLAG "HasRightHorn", 1
    orr w9, w21, #DF_NORIGHT
    csel w21, w9, w21, eq
    str w21, [x19, #LD_FLAGS]
    STW wzr, x19, LX_JUMP
    mov x0, sp
    mov x1, x20
    CSTR x2, "Brain"
    bl _nbtr_get
    cbz w0, 9f
    mov x0, sp
    mov x1, sp
    CSTR x2, "memories"
    bl _nbtr_get
    cbz w0, 9f
    mov x0, sp
    mov x1, sp
    CSTR x2, "minecraft:long_jump_cooling_down"
    bl _nbtr_get
    cbz w0, 9f
    mov x0, sp
    CSTR x1, "value"
    mov w2, #-1
    bl _land_nbt_int
    cmp w0, #0
    b.lt 9f
    add w0, w0, #1
    STW w0, x19, LX_JUMP
9:  LEAVE
