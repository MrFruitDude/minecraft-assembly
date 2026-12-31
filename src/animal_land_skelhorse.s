; The skeleton horse: walks about, rears, grazes, and carries what skeltrap.s puts on its back.
; Ported from reference/horizon crates/horizon-client/src/mobs/equine.rs, its arms of mobs/ai.rs and mobs/finalize.rs
; and mobs/riders.rs (SkeletonTrap). docs/PARITY-skeltrap.md has what is missing: a player on its back above all.
.set LAND_DEFS_ONLY, 1
.include "../animal_land.s"
.include "skelhorse.inc"

    LAND_ROW _land_skeleton_horse, "skeleton_horse", "", "entity.skeleton_horse.ambient", "entity.skeleton_horse.hurt", "entity.skeleton_horse.death", Lai_shorse
    LAND_HOOKS new=Lids, finalize=Lfin, pre=Lpre, step=Lstep, hurt=Lhurt, hurtend=Lhurtend, ambient=Lambient, write=Lwrite, read=Lread
    LAND_NUM LSF_AGEABLE | LSF_ANIMAL | LSF_SCALE | LSF_NOAGEUP, 400, 0.8, 0.7, 0.7, 0

.section __DATA,__const
.p2align 3
Lai_shorse:
    .quad Lg_shorse, 0
    .long SPF_ANIMAL, NAV_GROUND, MV_GROUND, LK_DEFAULT
    .space SP_MALUS - SP_MP
    .quad Lm_shorse
    .space SP_SIZE - SP_MALUS - 8
Lm_shorse:
    LMALUS PT_NEARFIRE, 16.0
    LMALUS PT_FIRE, -1.0
    .long -1, 0
; no BreedGoal: canMate is false. RunAroundLikeCrazyGoal, for one that is not tame and ridden, is missing
.p2align 3
Lg_shorse:
    GOAL 4, _gl_follow_parent, Lp_follow
    GOAL 6, _gl_stroll, Lp_stroll
    GOAL 7, _gl_look_player, Lp_look
    GOAL 8, _gl_look_around
    GOAL 9, _gl_shorse_stand
    GOALS_END
Lp_follow: .double 1.0
    .quad 0, 0, 0, 0
Lp_stroll: .double 0.7
    .long 0, GSTF_DRY
    .float 0.001
    .long 0
    .quad 0, 0
Lp_look: .float 6.0, 0
    .long 0, 0
    .quad 0
.data
.p2align 2
Lready: .long 0
Lgrass: .long -1                        ; block
Ls_water: .long -1                      ; sound
; how many trap horses had a tick since skeltrap.s looked
.zerofill __DATA,__common,_skelhorse_traps,4,2
.globl _skelhorse_traps
.section __DATA,__fallback              ; skeltrap.s and mobride.s may be missing
    .quad 0
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.globl _ride_drive, _veh_count
.weak_definition _ride_drive
.weak_definition _veh_count
_ride_drive:
_veh_count:
    mov w0, #0
    mov w1, #0
    ret
.text

; ids, once, with the first one
Lids:
    LDG w9, Lready
    cbz w9, 1f
    ret
1:  ENTER
    mov w9, #1
    ADR x10, Lready
    str w9, [x10]
    LFIND Lgrass, _blk_find, "minecraft:grass_block"
    LFIND Ls_water, _snd_find, "minecraft:entity.skeleton_horse.ambient_water"
    LEAVE

; fin(EN*, LVL*, w2 reason, x3 PG*): AbstractHorse.finalizeSpawn: only the jump strength is drawn
Lfin:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov x22, x3
    mov x0, x3
    mov w1, #1
    LFS s0, 0x3e4ccccd                  ; 0.2f
    bl _land_fin_group
    LFS s8, 0x3ecccccd                  ; 0.4f
    fcvt d8, s8
    LFD d9, 0x3fc999999999999a          ; 0.2
    mov w23, #3
1:  add x0, x20, #LVL_RNG
    bl _lr_double
    fmul d0, d0, d9
    fadd d8, d8, d0
    subs w23, w23, #1
    b.ne 1b
    str d8, [x19, #LX_JUMP]
    mov x0, x19
    mov x1, x20
    mov w2, w21
    mov x3, x22
    bl _land_fin_age
    LEAVE

; tail(x19 EN*): moveTail and its clock: a draw of 200 each tick
Ltail:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    LRND 200
    ldrh w9, [x19, #LX_BITS]
    ubfx w10, w9, #LXB_TAIL, #4
    cmp w0, #0
    csinc w10, w10, wzr, ne
    cbz w10, 1f
    add w10, w10, #1
    cmp w10, #8
    csel w10, w10, wzr, le
1:  bfi w9, w10, #LXB_TAIL, #4
    strh w9, [x19, #LX_BITS]
    ldr w9, [x19, #LD_FLAGS]
    and w11, w9, #~LDF_A
    orr w9, w9, #LDF_A
    cmp w10, #0
    csel w9, w9, w11, ne
    str w9, [x19, #LD_FLAGS]
    ldp x29, x30, [sp], #16
    ret
; still(x19 EN*) -> w0: isImmobile: it eats or rears. Leaf
Lstill:
    ldrb w9, [x19, #LX_STAND]
    ldrh w10, [x19, #LX_BITS]
    ubfx w10, w10, #9, #1               ; LXB_EATING
    orr w9, w9, w10
    cmp w9, #0
    cset w0, ne
    ret
; rears(x19 EN*): standIfPossible: 20 ticks up, and it eats no longer. Leaf
Lrears:
    mov w9, #20
    strb w9, [x19, #LX_STAND]
    ldrh w9, [x19, #LX_BITS]
    and w9, w9, #~LXB_EATING
    strh w9, [x19, #LX_BITS]
    ret

; pre(EN*): in place of _ai_step: the tail, then what its rider wants, then its own goals
Lpre:
    ENTER
    mov x19, x0
    bl Ltail
    bl Lstill
    cbnz w0, 1f
    mov x0, x19
    bl _ride_drive
    mov x0, x19
    bl _ai_step
    LEAVE
1:  ldr x9, [x19, #EN_AI]
    ldr w10, [x9, #AI_FLAGS]
    and w10, w10, #~AIF_JUMPING
    str w10, [x9, #AI_FLAGS]
    str wzr, [x19, #EN_MOVE]
    str wzr, [x19, #EN_MOVE+8]
    LEAVE

; step(EN*): the end of AbstractHorse.aiStep and tick
Lstep:
    ENTER
    mov x19, x0
    ldr w9, [x19, #E_PF]
    tst w9, #PF_NOAI                    ; then Lpre was not called
    b.eq 1f
    bl Ltail
1:  ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 3f                      ; EF2_ALIVE
    LRND 900
    cbnz w0, 2f
    mov x0, x19
    fmov s0, #1.0
    bl _ent_heal
2:  ldrh w9, [x19, #LX_BITS]
    tst w9, #LXB_EATING
    b.ne 3f
    LRND 300
    cbnz w0, 3f
    mov x0, x19
    bl _land_feet
    sub w2, w2, #1
    bl _land_block
    LDG w9, Lgrass
    cmp w1, w9
    b.ne 3f
    strb wzr, [x19, #LX_EAT]
    ldrh w9, [x19, #LX_BITS]
    orr w9, w9, #LXB_EATING
    strh w9, [x19, #LX_BITS]
3:  ldrh w9, [x19, #LX_BITS]
    tst w9, #LXB_EATING
    b.eq 4f
    ldrb w10, [x19, #LX_EAT]
    add w10, w10, #1
    cmp w10, #50
    and w11, w9, #~LXB_EATING
    csel w9, w11, w9, gt
    csel w10, wzr, w10, gt
    strb w10, [x19, #LX_EAT]
    strh w9, [x19, #LX_BITS]
4:  ldrb w10, [x19, #LX_STAND]
    cmp w10, #0
    cset w11, ne
    sub w10, w10, w11
    strb w10, [x19, #LX_STAND]
    bl Lanim
    ldr w0, [x19, #EN_ID]               ; the bridle is drawn while somebody rides it
    bl _veh_count
    cmp w0, #0
    cset w10, ne
    ldr w9, [x19, #LD_FLAGS]
    bfi w9, w10, #17, #1                ; entmodel.s DF_RIDDEN
    str w9, [x19, #LD_FLAGS]
    ldrh w9, [x19, #LX_BITS]
    tst w9, #LXB_TRAP
    b.eq 9f
    ADR x9, _skelhorse_traps
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
9:  LEAVE

; anim(x19 EN*): equine.rs animate: how far its head is down and how far it is up, now and a tick ago. Leaf
Lanim:
    ldrb w11, [x19, #LX_STAND]
    ldrh w12, [x19, #LX_BITS]
    LDW s0, x19, LD_D6
    LDW s1, x19, LD_D4
    STW s0, x19, LD_D7
    STW s1, x19, LD_D5
    fmov s2, #1.0
    LFS s3, 0x3ecccccd                  ; 0.4f
    LFS s4, 0x3d4ccccd                  ; 0.05f
    movi d5, #0
    cbz w11, 1f
    STW s5, x19, LD_D4                  ; up: the head is not down, nor was it
    STW s5, x19, LD_D5
    fsub s6, s2, s0
    fmul s6, s6, s3
    fadd s0, s0, s6
    fadd s0, s0, s4
    fminnm s0, s0, s2
    b 4f
1:  tst w12, #LXB_EATING
    b.eq 2f
    fsub s6, s2, s1
    fmul s6, s6, s3
    fadd s1, s1, s6
    fadd s1, s1, s4
    fminnm s1, s1, s2
    b 3f
2:  fmul s6, s1, s3
    fsub s1, s1, s6
    fsub s1, s1, s4
    fmaxnm s1, s1, s5
3:  STW s1, x19, LD_D4
    LFS s6, 0x3f4ccccd                  ; 0.8f
    fmul s6, s6, s0
    fmul s6, s6, s0
    fmul s6, s6, s0
    fsub s6, s6, s0
    LFS s7, 0x3f19999a                  ; 0.6f
    fmul s6, s6, s7
    fadd s0, s0, s6
    fsub s0, s0, s4
    fmaxnm s0, s0, s5
4:  STW s0, x19, LD_D6
    ret

; RandomStandGoal: from 400 ticks after the last time, ever more likely, it may rear. State: i32 ticks, from 0 for -400
GOALDEF _gl_shorse_stand, 0, Lsd_use, Lsd_cont, Lsd_start
Lsd_use:
    LBEGIN
    ldr w9, [x21]
    add w9, w9, #1
    str w9, [x21]
    subs w23, w9, #400
    b.le 8f
    LRND 1000
    cmp w0, w23
    b.ge 8f
    str wzr, [x21]
    bl Lstill
    cbnz w0, 8f
    LRND 10
    cmp w0, #0
    cset w0, eq
    LEAVE
8:  mov w0, #0
    LEAVE
Lsd_cont:
    mov w0, #0
    ret
Lsd_start:
    LBEGIN
    bl Lrears
    mov x0, x19
    bl Lambient
    mov w1, w0
    mov x0, x19
    fmov s0, #1.0
    fmov s1, #1.0
    bl _land_play
    LEAVE

; ambient(EN*) -> w0 sound id: another one with its eyes under water
Lambient:
    ldr w9, [x0, #E_PF]
    tst w9, #PF_EYEW
    b.ne 1f
    LROW x9, x0
    ldr w0, [x9, #LS_SND]
    ret
1:  LDG w0, Ls_water
    ret

; hurt(EN*, w1 damage type, s0 amount, x2 attacker) -> w0 0 refuses: the invulnerable_time a trap gives. Only what
; bypasses invulnerability and a player in creative mode get past it. Leaf
Lhurt:
    ldrh w9, [x0, #LX_SHIELD]
    ldr w10, [x0, #EN_AGE]
    cmp w10, w9
    b.ge 1f
    ADR x9, _ent_g
    ldr x9, [x9, #G_DMG]
    ldr w9, [x9, w1, uxtw #2]
    tst w9, #DB_NOINVUL
    b.ne 1f
    mov w0, #0
    cmp x2, #1
    b.ne 2f
    ADR x9, _ai_player
    ldr w9, [x9, #PV_FLAGS]
    tst w9, #TIF_CREATIVE
    b.eq 2f
1:  mov w0, #1
2:  ret
; hurtend(EN*, w1 damage type, w2 1 when it hurt, x3 attacker): one blow in three makes it rear
Lhurtend:
    cbz w2, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    LRND 3
    cbnz w0, 2f
    bl Lrears
2:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
1:  ret

Lwrite:
    ENTER
    mov x19, x0
    mov x20, x1
    ldrh w21, [x19, #LX_BITS]
    ubfx w2, w21, #8, #1                ; LXB_TRAP
    LNUM _nbtw_byte, "SkeletonTrap"
    ldrsw x2, [x19, #LX_TRAPT]
    LNUM _nbtw_int, "SkeletonTrapTime"
    ldr w2, [x19, #LD_FLAGS]
    ubfx w2, w2, #9, #1                 ; LDF_TAME
    LNUM _nbtw_byte, "Tame"
    ldrsw x2, [x19, #LX_TEMPER]
    LNUM _nbtw_int, "Temper"
    ubfx w2, w21, #10, #1               ; LXB_BRED
    LNUM _nbtw_byte, "Bred"
    ubfx w2, w21, #9, #1                ; LXB_EATING
    LNUM _nbtw_byte, "EatingHaystack"
    tst w21, #LXB_U1
    b.eq 1f
    mov x0, x20
    CSTR x1, "Owner"
    add x2, x19, #LX_U1
    bl _land_uuid_write
1:  ldrh w9, [x19, #LX_SHIELD]
    cbz w9, 2f                          ; 0 is written over the one it was loaded with
    ldr w10, [x19, #EN_AGE]
    subs w2, w9, w10
    csel w2, wzr, w2, lt
    sxtw x2, w2
    LNUM _nbtw_int, "invulnerable_time"
2:  ldr d8, [x19, #LX_JUMP]
    fcmp d8, #0.0
    b.eq 9f
    mov x0, x20                         ; entsave.s puts this list and the loaded one together
    CSTR x1, "attributes"
    mov w2, #10
    mov w3, #1
    bl _nbtw_list
    CSTR x2, "minecraft:jump_strength"
    LNUM _nbtw_string, "id"
    fmov d0, d8
    LNUM _nbtw_double, "base"
    mov x0, x20
    bl _nbtw_end
9:  LEAVE

Lread:
    ENTER
    mov x19, x0
    mov x20, x1
    ldrh w21, [x19, #LX_BITS]
    and w21, w21, #(LXB_USER - 1)
.macro TAKE key                            ; w0 = the number, 0 when missing
    mov x0, x20
    CSTR x1, "\key"
    mov w2, #0
    bl _land_nbt_int
.endm
.macro TAKEBIT key, bit
    TAKE \key
    cmp w0, #0
    cset w0, ne
    bfi w21, w0, #\bit, #1
.endm
    TAKEBIT "SkeletonTrap", 8
    TAKEBIT "EatingHaystack", 9
    TAKEBIT "Bred", 10
    TAKE "SkeletonTrapTime"
    str w0, [x19, #LX_TRAPT]
    TAKE "Temper"
    str w0, [x19, #LX_TEMPER]
    TAKE "Tame"
    cmp w0, #0
    cset w0, ne
    ldr w9, [x19, #LD_FLAGS]
    bfi w9, w0, #9, #1                  ; LDF_TAME
    str w9, [x19, #LD_FLAGS]
    TAKE "invulnerable_time"
    cmp w0, #0
    csel w0, wzr, w0, lt
    cbz w0, 1f
    ldr w9, [x19, #EN_AGE]
    add w0, w0, w9
    mov w9, #0xffff
    cmp w0, w9
    csel w0, w9, w0, gt
1:  strh w0, [x19, #LX_SHIELD]
    mov x0, x20
    CSTR x1, "Owner"
    add x2, x19, #LX_U1
    bl _land_uuid_read
    bfi w21, w0, #2, #1                 ; LXB_U1
    strh w21, [x19, #LX_BITS]
    LEAVE
