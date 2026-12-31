; The parrot: flies from tree to tree, belongs to who feeds it, sits on a shoulder, dances, speaks like monsters.
; Ported from reference/horizon crates/horizon-client/src/mobs/parrot.rs, mobs/tame.rs register_parrot, FollowMob of
; mobs/goals.rs, game/mobs/shoulders.rs and Parrot's arms of interact_mob.
; Its ownership is kept where passive.s keeps that of wolves and cats, so that the owner's goals there serve it too.
.set LAND_DEFS_ONLY, 1
.include "../animal_land.s"
.include "advance.inc"

.set P_BITS, EN_DATA0+8         ; u32 PB_* as in passive.s, also read by deathmsg.s
.set PB_TAME, 2
.set PB_SIT, 4                  ; ordered to sit
.set PB_SITPOSE, 8
.set PB_OWNED, 64
.set PR_FLAPPING, LD_D3         ; f32
.set PO_STAND, 0                ; LD_D1, the pose entmodel.s draws
.set PO_FLY, 1
.set PO_SHOULDER, 2
.set PO_SIT, 3
.set PO_DANCE, 4
.set LX_JUKE, LX_OWN            ; i32[3] the jukebox it dances to, valid with LXB_DANCE
.set LX_FLOWN, LX_OWN+12        ; f32 flyDist
.set LX_NEXT, LX_OWN+16         ; f32 nextFlap
.set LXB_DANCE, LXB_USER

    LAND_ROW _land_parrot, "parrot", "", "entity.parrot.ambient", "entity.parrot.hurt", "entity.parrot.death", Lai_parrot
    LAND_HOOKS new=Lparrot_new, finalize=Lparrot_fin, click=Lparrot_click, pre=Lparrot_pre, step=Lparrot_step, hurt=Lparrot_hurt, ambient=Lparrot_ambient, eat=0, write=Lparrot_write, read=Lparrot_read, sync=Lparrot_sync
    LAND_NUM LSF_AGEABLE | LSF_ANIMAL | LSF_NOBABY, 120, 1.0, 0, 0, 0

.section __DATA,__const
.p2align 3
Lai_parrot:
    .quad Lg_parrot, 0
    .long SPF_ANIMAL | SPF_FLOAT, NAV_FLY, MV_FLY, LK_DEFAULT
    .float 10.0, 0, 0, 0, 0, 0, 0, 0
    .float 0.4, 0, 0, 0                 ; SP_FLYSPEED
    .quad Lm_parrot, 0, 0, 0, 0, 0, 0
    .space SP_SIZE - SP_STABLE - 8
Lm_parrot:
    LMALUS PT_NEARFIRE, -1.0
    LMALUS PT_FIRE, -1.0
    LMALUS PT_COCOA, -1.0
    .long -1, 0
.p2align 3
Lg_parrot:
    GOAL 0, _gl_tame_panic, Lp_panic
    GOAL 0, _gl_float
    GOAL 1, _gl_look_player, Lp_look
    GOAL 2, _gl_sit
    GOAL 2, _gl_follow_owner, Lp_owner
    GOAL 2, _gl_stroll, Lp_wander
    GOAL 3, _gl_parrot_land
    GOAL 3, _gl_follow_mob
    GOALS_END
Lp_panic: .double 1.25
    .quad 0
Lp_look: .float 8.0, 0
    .long 0, 0
    .quad 0
Lp_owner: .double 1.0, 25.0, 1.0
Lp_wander: .double 1.0
    .long 0, 0
    .long 0, 0
    .quad Lwander, 0

; whom it can speak like (Parrot.MOB_SOUND_MAP), in the order of the map: the mob and the end of the sound's name
.macro SPEAK mob, snd
    .section __TEXT,__cstring,cstring_literals
Lsm\@: .asciz "minecraft:\mob"
Lss\@: .asciz "minecraft:entity.parrot.imitate.\snd"
    .section __DATA,__const
    .quad Lsm\@, Lss\@
.endm
.p2align 3
Lspeak:
.irp m, blaze, bogged, breeze, camel_husk
    SPEAK \m, \m
.endr
    SPEAK cave_spider, spider
.irp m, creaking, creeper, drowned, frostbite, elder_guardian, endermite, evoker, ghast
    SPEAK \m, \m
.endr
    SPEAK happy_ghast, nothing          ; SoundEvents.EMPTY: there is no such sound
.irp m, guardian, hoglin, husk, illusioner, magma_cube, parched, phantom, piglin, piglin_brute, pillager, ravager, shulker
    SPEAK \m, \m
.endr
.irp m, silverfish, skeleton, slime, spider, stray, vex, vindicator, warden, witch, wither, wither_skeleton, zoglin
    SPEAK \m, \m
.endr
.irp m, zombie, zombie_horse, zombie_nautilus, zombie_villager
    SPEAK \m, \m
.endr
.set NSPEAK, 42

; a shoulder
.set NW_SIZE, 32                ; nbt.s
.set NV_PTR, 0
.set NV_SIZE, 48
.set NI_SIZE, 32
.set SHOWN_SIZE, 1024            ; an entity as entity.s sees it
.set SH_NW, 0                   ; NW: the parrot's compound without a name, valid with SH_ON
.set SH_ON, NW_SIZE             ; u32
.set SH_VARIANT, NW_SIZE+4      ; i32
.set SH_SILENT, NW_SIZE+8       ; u32
.set SH_SIZE, NW_SIZE+16
.zerofill __DATA,__bss,Lshoulders,2*SH_SIZE,3
; What of it is the player's: {address, bytes}, ended by 0. serve.s lets a guest's take its place (docs/seat.txt)
.section __DATA,__const
.p2align 3
.globl _land_seat
_land_seat:
    .quad Lshoulders, 2*SH_SIZE
    .quad Lsince, 16                ; and Lhurt. Lplayer is not: a guest's PL lies where the host's was
    .quad 0
.zerofill __DATA,__bss,Lshown,2*SHOWN_SIZE,4       ; what is drawn there
.zerofill __DATA,__bss,Lspeakid,NSPEAK*8,2      ; u32 entity type, i32 sound
.data
.p2align 3
Lsince: .quad 0                 ; i64 game time of the last landing
Lhurt: .long 0, 0               ; VT_HURTTIME a tick ago; in the seat with Lsince
Lplayer: .quad 0                ; PL*
Lready: .long 0
Ljukebox: .long -1              ; block
Lstand: .long -1                ; types
Lmannequin: .long -1
Lt_logs: .long -1               ; block tags
Lt_leaves: .long -1
Lt_food: .long -1               ; item tags
Lt_poison: .long -1
Lparrot: .long -1               ; entity type
Lpoison: .long -1               ; effect
Lpattack: .long -1              ; damage type
Ls_ambient: .long -1
Ls_eat: .long -1
Ls_fly: .long -1
.text

; ids, once
Lids:
    LDG w9, Lready
    cbz w9, 1f
    ret
1:  ENTER
    mov w9, #1
    ADR x10, Lready
    str w9, [x10]
    LFIND Ljukebox, _blk_find, "minecraft:jukebox"
    LTAG Lt_logs, 0, "minecraft:logs"
    LTAG Lt_leaves, 0, "minecraft:leaves"
    LTAG Lt_food, 1, "minecraft:parrot_food"
    LTAG Lt_poison, 1, "minecraft:parrot_poisonous_food"
    LFIND Lparrot, _ent_find, "minecraft:parrot"
    LFIND Lstand, _ent_find, "minecraft:armor_stand"
    LFIND Lmannequin, _ent_find, "minecraft:mannequin"
    LREG Lpoison, mob_effect, poison
    LREG Lpattack, damage_type, player_attack
    LFIND Ls_ambient, _snd_find, "minecraft:entity.parrot.ambient"
    LFIND Ls_eat, _snd_find, "minecraft:entity.parrot.eat"
    LFIND Ls_fly, _snd_find, "minecraft:entity.parrot.fly"
    ADR x19, Lspeak
    ADR x20, Lspeakid
    mov w21, #NSPEAK
2:  ldr x0, [x19], #8
    bl _ent_find
    str w0, [x20], #4
    ldr x0, [x19], #8
    bl _snd_find
    str w0, [x20], #4
    subs w21, w21, #1
    b.ne 2b
    LEAVE

Lparrot_new:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl Lids
    ldr x0, [sp, #16]
    fmov s0, #1.0
    str s0, [x0, #PR_FLAPPING]
    add x9, x0, #LX_FLOWN
    str wzr, [x9]
    str s0, [x9, #4]                    ; nextFlap
    ldp x29, x30, [sp], #32
    ret

; sync(EN*): what other animals' goals ask. Leaf
Lparrot_sync:
    ldr x9, [x0, #EN_AI]
    cbz x9, 1f
    ldr w10, [x0, #P_BITS]
    ldr w11, [x9, #AI_FLAGS]
    bic w11, w11, #(AIF_TAME | AIF_SITTING)
    orr w12, w11, #AIF_TAME
    tst w10, #PB_TAME
    csel w11, w12, w11, ne
    orr w12, w11, #AIF_SITTING
    tst w10, #PB_SIT
    csel w11, w12, w11, ne
    str w11, [x9, #AI_FLAGS]
1:  ret

; mine(EN*) -> w0 1: tame, and the local player's. Leaf
Lmine:
    ldr w9, [x0, #P_BITS]
    mov w10, #(PB_TAME | PB_OWNED)
    and w9, w9, w10
    cmp w9, w10
    b.ne 1f
    LLDP x9, x10, x0, LX_U1
    ADR x11, _passive_player_uuid
    ldp x11, x12, [x11]
    cmp x9, x11
    ccmp x10, x12, #0, eq
1:  cset w0, eq
    ret

; ---------------------------------------------------------------- goals
; wander(EN*, f64 out[3]) -> w0: ParrotWanderGoal.getPosition
Lwander:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, #0
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.eq 1f
    mov w1, #15
    mov w2, #15
    mov x3, x20
    bl _ai_rand_land
    mov w21, w0
1:  LFLOAT
    LFS s1, 0x3a83126f                  ; 0.001f
    fcmp s0, s1
    b.lt 2f
    bl Ltree
    mov w21, w0
2:  mov w0, #1
    cbnz w21, 9f
    mov x0, x19
    mov x1, x20
    bl _ai_rand_fly
9:  LEAVE

; tree(x19 EN*, x20 f64 out[3]) -> w0: getTreePos: the first free place over leaves or a log within 3 blocks across and
; 6 up or down
Ltree:
    ENTER 32
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fmov d3, #3.0
    fmov d4, #6.0
    fsub d5, d0, d3
    fadd d6, d0, d3
    fcvtms w21, d5
    fcvtms w22, d6
    stp w21, w22, [sp]                  ; x from, to
    fsub d5, d1, d4
    fadd d6, d1, d4
    fcvtms w24, d5
    fcvtms w25, d6
    stp w24, w25, [sp, #8]
    fsub d5, d2, d3
    fadd d6, d2, d3
    fcvtms w26, d5
    fcvtms w27, d6
    ldr x28, [x19, #EN_LEVEL]
1:  ldr w24, [sp, #8]
2:  ldr w21, [sp]
3:  mov x0, x28
    mov w1, w21
    sub w2, w24, #1
    mov w3, w26
    bl _lvl_get
    bl _st_rec
    ldrh w23, [x0]                      ; ST_BLOCK
    LDG w0, Lt_leaves
    mov w1, w23
    bl _tag_has
    cbnz w0, 4f
    LDG w0, Lt_logs
    mov w1, w23
    bl _tag_has
    cbz w0, 8f
4:  mov x0, x19
    bl _land_feet
    cmp w1, w21
    ccmp w2, w24, #0, eq
    ccmp w3, w26, #0, eq
    b.eq 8f
    mov w2, w24
    bl Lair
    cbz w0, 8f
    add w2, w24, #1
    bl Lair
    cbz w0, 8f
    fmov d3, #0.5
    scvtf d0, w21
    scvtf d1, w24
    scvtf d2, w26
    fadd d0, d0, d3
    fadd d2, d2, d3
    stp d0, d1, [x20]
    str d2, [x20, #16]
    mov w0, #1
    b 9f
8:  add w21, w21, #1
    cmp w21, w22
    b.le 3b
    add w24, w24, #1
    cmp w24, w25
    b.le 2b
    add w26, w26, #1
    cmp w26, w27
    b.le 1b
    mov w0, #0
9:  LEAVE
; air(w21 x, w2 y, w26 z, x28 LVL*) -> w0 1
Lair:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x28
    mov w1, w21
    mov w3, w26
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    ubfx w0, w9, #11, #1             ; SF_AIR
    ldp x29, x30, [sp], #16
    ret

; LandOnOwnersShoulderGoal: a standing parrot older than 100 ticks lands on the owner it touches
GOALDEF _gl_parrot_land, 0, Lsh_use, 0, 0, 0, Lsh_tick
Lsh_use:
    LBEGIN
    bl Lmine
    cbz w0, 9f
    ADR x9, _ai_player
    ldr w9, [x9, #PV_FLAGS]
    MOV32 w10, (TIF_PRESENT | TIF_HIDDEN | TIF_SPECTATOR)
    and w9, w9, w10
    cmp w9, #TIF_PRESENT
    b.ne 8f
    ldr w9, [x19, #P_BITS]
    tst w9, #PB_SIT
    b.ne 8f
    ldr w9, [x19, #EN_AGE]
    cmp w9, #100
    cset w0, gt
    b 9f
8:  mov w0, #0
9:  LEAVE
Lsh_tick:
    LBEGIN
    ldr w9, [x19, #P_BITS]
    tst w9, #PB_SITPOSE
    b.ne 9f
    mov x0, x19
    bl _lead_on                         ; isLeashed: 1 to 3
    sub w0, w0, #1
    cmp w0, #3
    b.lo 9f
    mov x0, x19
    bl Lmine
    cbz w0, 9f
    ADR x9, _ai_player
    add x9, x9, #PV_BOX
    ldp d16, d17, [x9]
    ldp d18, d19, [x9, #16]
    ldp d20, d21, [x9, #32]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp s3, s4, [x19, #EN_WIDTH]
    fcvt d3, s3
    fcvt d4, s4
    fmov d5, #0.5
    fmul d3, d3, d5
    fsub d5, d0, d3
    fadd d6, d0, d3
    fcmp d5, d19
    b.pl 9f
    fcmp d16, d6
    b.pl 9f
    fadd d6, d1, d4
    fcmp d1, d20
    b.pl 9f
    fcmp d17, d6
    b.pl 9f
    fsub d5, d2, d3
    fadd d6, d2, d3
    fcmp d5, d21
    b.pl 9f
    fcmp d18, d6
    b.pl 9f
    bl Lland
9:  LEAVE

; FollowMobGoal(1.0, 3, 7): keeps by another kind of animal
.set FM_WHO, 0                  ; WH
.set FM_RECALC, 16
.set FM_WATER, 20               ; f32 the cost of water before
GOALDEF _gl_follow_mob, GF_MOVE | GF_LOOK, Lfm_use, Lfm_cont, Lfm_start, Lfm_stop, Lfm_tick
Lfm_use:
    LBEGIN
    str xzr, [x21]
    mov x0, x19
    ADR x1, Lother
    fmov d0, #7.0
    fmov d1, #7.0
    bl _land_any
    cbz x0, 9f
    mov x1, x0
    mov x0, x21
    bl _ai_remember
    mov w0, #1
9:  LEAVE
Lother:                                 ; (EN*, EN *it) -> w0 1: a mob of another class that can be seen
    stp x29, x30, [sp, #-16-TI_SIZE]!
    mov x29, sp
    mov w9, #0
    ldr s0, [x1, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 9f
    ldr w10, [x0, #EN_TYPE]
    ldr w11, [x1, #EN_TYPE]
    cmp w10, w11
    b.eq 9f
    LDG w10, Lstand                     ; an armor stand lives, but is no Mob
    LDG w12, Lmannequin
    cmp w11, w10
    ccmp w11, w12, #4, ne
    b.eq 9f
    mov x0, x1
    add x1, sp, #16
    bl _ai_info
    cbz w0, 8f
    ldr w9, [sp, #16+TI_FLAGS]
    tst w9, #TIF_INVISIBLE
    cset w9, eq
    b 9f
8:  mov w9, #0
9:  mov w0, w9
    ldp x29, x30, [sp], #16+TI_SIZE
    ret
; followed(x19, x21) -> x0 who or 0, d0 its squared distance
Lfollowed:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov x0, x21
    bl _ai_who
    cbz x0, 9f
    str x0, [sp, #16]
    add x1, x0, #EN_POS
    mov x0, x19
    bl _land_dist2
    ldr x0, [sp, #16]
9:  ldp x29, x30, [sp], #32
    ret
Lfm_cont:
    LBEGIN
    bl _nav_done
    eor w0, w0, #1
    cbz w0, 9f
    bl Lfollowed
    cbz x0, 9f
    fmov d1, #9.0
    fcmp d0, d1
    cset w0, gt
9:  LEAVE
Lfm_start:
    add x9, x1, #AI_MALUS + PT_WATER*4
    ldr w10, [x9]
    stp wzr, w10, [x2, #FM_RECALC]
    str wzr, [x9]
    ret
Lfm_stop:
    str xzr, [x2]
    ldr w10, [x2, #FM_WATER]
    add x9, x1, #AI_MALUS + PT_WATER*4
    str w10, [x9]
    b _nav_stop
Lfm_tick:
    LBEGIN TI_SIZE
    bl Lfollowed
    cbz x0, 9f
    mov x23, x0
    fmov d8, d0
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    mov x0, x19
    bl _lead_on                         ; on a lead it does not steer
    sub w0, w0, #1
    cmp w0, #3
    b.lo 9f
    mov x0, x19
    ldp d0, d1, [sp, #TI_POS]
    ldr d2, [sp, #TI_POS+16]
    ldr d1, [sp, #TI_EYEY]
    fmov s3, #10.0
    ldr s4, [x20, #AI_HEADX]
    bl _ai_look_speed
    ldr w9, [x21, #FM_RECALC]
    sub w9, w9, #1
    str w9, [x21, #FM_RECALC]
    cmp w9, #0
    b.gt 9f
    mov w9, #5
    str w9, [x21, #FM_RECALC]
    fmov d1, #9.0
    fcmp d8, d1
    b.le 1f
    mov x0, x19
    mov x1, x23
    mov w2, #1
    fmov d0, #1.0
    bl _nav_move_who
    b 9f
1:  mov x0, x19
    bl _nav_stop
    fmov d1, #3.0                       ; the distance, not its square, as vanilla has it
    fcmp d8, d1
    b.hi 9f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr d3, [sp, #TI_POS]
    ldr d4, [sp, #TI_POS+16]
    fsub d3, d3, d0
    fsub d4, d4, d2
    fsub d0, d0, d3
    fsub d2, d2, d4
    mov x0, x19
    fmov d3, #1.0
    bl _nav_move_to
9:  LEAVE

; ---------------------------------------------------------------- each tick
; pre(EN*): Parrot.aiStep's beginning: the dance ends when the music is gone, and now and then it speaks like a mob
; that is near. Then the AI
Lparrot_pre:
    ENTER
    mov x19, x0
    ldrh w9, [x19, #LX_BITS]
    tst w9, #LXB_DANCE
    b.eq 2f
    add x9, x19, #LX_JUKE
    ldp w1, w2, [x9]
    ldr w3, [x9, #8]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fmov d6, #0.5
    scvtf d3, w1
    scvtf d4, w2
    scvtf d5, w3
    fadd d3, d3, d6
    fadd d4, d4, d6
    fadd d5, d5, d6
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fmul d3, d3, d3
    fmul d4, d4, d4
    fmul d5, d5, d5
    fadd d3, d3, d4
    fadd d3, d3, d5
    LFD d4, 0x4027f1758e219653          ; 3.46 * 3.46
    fcmp d3, d4
    b.ge 1f
    bl _land_block
    LDG w9, Ljukebox
    cmp w1, w9
    b.eq 2f
1:  ldrh w9, [x19, #LX_BITS]
    and w9, w9, #~LXB_DANCE
    strh w9, [x19, #LX_BITS]
2:  ldr x20, [x19, #EN_LEVEL]
    add x0, x20, #LVL_RNG
    mov w1, #400
    bl _lr_bound
    cbnz w0, 9f
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 9f
    ldr w9, [x19, #E_PF]
    tst w9, #PF_SILENT
    b.ne 9f
    add x0, x20, #LVL_RNG
    mov w1, #2
    bl _lr_bound
    cbnz w0, 9f
    ldp s3, s4, [x19, #EN_WIDTH]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvt d3, s3
    fcvt d4, s4
    fmov d5, #0.5
    fmul d3, d3, d5
    mov x0, x20
    bl Lnear
    tbnz w0, #31, 9f
    mov w21, w0
    add x0, x20, #LVL_RNG
    bl Lpitch
    fmov s1, s0
    LFS s0, 0x3f333333                  ; 0.7f
    mov x0, x19
    mov w1, w21
    bl _land_play
9:  mov x0, x19
    bl _ai_step
    LEAVE

; pitch(LR*) -> s0: Parrot.getPitch
Lpitch:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _lr_float
    str s0, [sp, #24]
    ldr x0, [sp, #16]
    bl _lr_float
    ldr s1, [sp, #24]
    fsub s0, s1, s0
    LFS s1, 0x3e4ccccd                  ; 0.2f
    fmul s0, s0, s1
    fmov s1, #1.0
    fadd s0, s0, s1
    ldp x29, x30, [sp], #32
    ret

; near(LVL*, d0-d2 feet, d3 half width, d4 height) -> w0 the sound of a random one of the mobs it can speak like within 20
; blocks; -1 it is silent, -3 its sound is empty, -2 there is none, and nothing was drawn. The level's random picks
.set NR_CAP, 256
Lnear:
    ENTER 48 + NR_CAP*8
    mov x19, x0
    fmov d5, #20.0
    fadd d3, d3, d5
    fsub d6, d0, d3
    fsub d7, d1, d5
    stp d6, d7, [sp]
    fsub d6, d2, d3
    fadd d7, d0, d3
    stp d6, d7, [sp, #16]
    fadd d6, d1, d4
    fadd d6, d6, d5
    fadd d7, d2, d3
    stp d6, d7, [sp, #32]
    mov x1, sp
    add x2, sp, #48
    mov w3, #NR_CAP
    bl _ent_in_box
    add x20, sp, #48                    ; those it knows move to the front
    mov x21, x20
    mov w22, w0
1:  cbz w22, 3f
    sub w22, w22, #1
    ldr x23, [x20], #8
    ldr w9, [x23, #EN_FLAGS]
    mov w10, #(EF2_ALIVE | EF2_REMOVED)
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
    b.ne 1b
    bl Lknows
    tbnz w0, #31, 1b
    str x23, [x21], #8
    b 1b
3:  add x20, sp, #48
    sub x1, x21, x20
    lsr x1, x1, #3
    mov w0, #-2
    cbz w1, 9f
    add x0, x19, #LVL_RNG
    bl _lr_bound
    ldr x23, [x20, w0, uxtw #3]
    mov w0, #-1
    ldr w9, [x23, #E_PF]
    tst w9, #PF_SILENT
    b.ne 9f
    bl Lknows
    ADR x9, Lspeakid
    add x9, x9, w0, uxtw #3
    ldr w0, [x9, #4]
    mov w9, #-3
    tst w0, #0x80000000
    csel w0, w9, w0, ne
9:  LEAVE
; knows(x23 EN*) -> w0 its place in Lspeak or -1. Leaf
Lknows:
    ldr w9, [x23, #EN_TYPE]
    ADR x10, Lspeakid
    mov w0, #0
1:  ldr w11, [x10], #8
    cmp w11, w9
    b.eq 2f
    add w0, w0, #1
    cmp w0, #NSPEAK
    b.lo 1b
    mov w0, #-1
2:  ret

; ambient(EN*) -> w0: getAmbient: outside peaceful one time in a thousand the voice of any mob it knows
Lparrot_ambient:
    ldr x9, [x0, #EN_LEVEL]
    ldr w10, [x9, #LVL_DIFFICULTY]
    add x0, x0, #EN_RNG
; chirp(LR*, w10 difficulty) -> w0 sound id or -1
Lchirp:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    cbz w10, 1f
    mov w1, #1000
    bl _lr_bound
    cbnz w0, 1f
    ldr x0, [sp, #16]
    mov w1, #NSPEAK
    bl _lr_bound
    ADR x9, Lspeakid
    add x9, x9, w0, uxtw #3
    ldr w0, [x9, #4]
    b 2f
1:  LDG w0, Ls_ambient
2:  ldp x29, x30, [sp], #32
    ret

; step(EN*): the beat of its wings (onFlap, after the move), then calculateFlapping, and the pose entmodel.s draws
Lparrot_step:
    ENTER
    mov x19, x0
    ldr w20, [x19, #EN_FLAGS]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    add x9, x19, #EN_PREV
    ldp d3, d4, [x9]
    ldr d5, [x9, #16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d0, d0
    LFD d1, 0x3fe3333340000000          ; 0.6f
    fmul d0, d0, d1
    fcvt s0, d0
    add x21, x19, #LX_FLOWN
    ldp s1, s2, [x21]
    fadd s1, s1, s0
    str s1, [x21]
    tst w20, #EF2_GROUND
    b.ne 1f
    fcmp s1, s2
    b.ls 1f
    ldr s3, [x19, #LD_D6]
    fmov s4, #0.5
    fmul s3, s3, s4
    fadd s3, s1, s3
    str s3, [x21, #4]
    mov x0, x19
    LDG w1, Ls_fly
    LFS s0, 0x3e19999a                  ; 0.15f
    fmov s1, #1.0
    bl _land_play
1:  ; calculateFlapping: D4 flap, D5 a tick ago, D6 its speed, D7 a tick ago
    ldr s0, [x19, #LD_D4]
    ldr s1, [x19, #LD_D6]
    str s0, [x19, #LD_D5]
    str s1, [x19, #LD_D7]
    fmov s2, #-1.0
    fmov s3, #4.0
    tst w20, #EF2_GROUND
    fcsel s2, s2, s3, ne
    LFS s3, 0x3e99999a                  ; 0.3f
    fmul s2, s2, s3
    fadd s1, s1, s2
    movi d2, #0
    fmov s3, #1.0
    fmaxnm s1, s1, s2
    fminnm s1, s1, s3
    str s1, [x19, #LD_D6]
    ldr s2, [x19, #PR_FLAPPING]
    fcmp s2, s3
    fcsel s4, s3, s2, mi
    tst w20, #EF2_GROUND
    fcsel s2, s2, s4, ne
    LFS s4, 0x3f666666                  ; 0.9f
    fmul s2, s2, s4
    str s2, [x19, #PR_FLAPPING]
    fadd s2, s2, s2
    fadd s0, s0, s2
    str s0, [x19, #LD_D4]
    tst w20, #EF2_GROUND
    b.ne 2f
    ldr d0, [x19, #EN_VEL+8]            ; it glides down
    fcmp d0, #0.0
    b.pl 2f
    LFD d1, 0x3fe3333333333333          ; 0.6
    fmul d0, d0, d1
    str d0, [x19, #EN_VEL+8]
2:  ldrh w9, [x19, #LX_BITS]
    mov w10, #PO_DANCE
    tst w9, #LXB_DANCE
    b.ne 3f
    ldr w9, [x19, #P_BITS]
    mov w10, #PO_SIT
    tst w9, #PB_SITPOSE
    b.ne 3f
    tst w20, #EF2_GROUND
    cset w10, eq                        ; PO_FLY, PO_STAND
3:  str w10, [x19, #LD_D1]
    mov x0, x19
    bl Lparrot_sync
    LEAVE

; hurt(EN*, w1, s0, x2) -> w0 1: it gets up, whatever becomes of the hit. Leaf
Lparrot_hurt:
    ldr w9, [x0, #P_BITS]
    and w9, w9, #~PB_SIT
    str w9, [x0, #P_BITS]
    mov w0, #1
    ret

; ---------------------------------------------------------------- the player's hand
; click(EN*, w1 item, LVL*, SK*) -> PR_* or -1: Parrot.mobInteract
Lparrot_click:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, #0                         ; a cookie
    cbz w20, 1f
    LDG w0, Lt_poison
    tbnz w0, #31, 1f
    bl _tag_has
    mov w21, w0
1:  ldr w22, [x19, #P_BITS]
    tbnz w22, #1, 3f                    ; PB_TAME
    cbz w20, 3f
    LDG w0, Lt_food
    tbnz w0, #31, 3f
    mov w1, w20
    bl _tag_has
    cbz w0, 3f
    ldr w9, [x19, #E_PF]
    tst w9, #PF_SILENT
    b.ne 2f
    add x0, x19, #EN_RNG
    bl Lpitch
    fmov s1, s0
    fmov s0, #1.0
    mov x0, x19
    LDG w1, Ls_eat
    bl _land_play
2:  LRND 10
    mov w1, #6                          ; smoke
    cbnz w0, 21f
    mov w9, #(PB_TAME | PB_OWNED)
    orr w22, w22, w9
    ldr w9, [x19, #P_BITS]
    mov w10, #(PB_TAME | PB_OWNED)
    orr w9, w9, w10
    str w9, [x19, #P_BITS]
    ADR x9, _passive_player_uuid
    ldp x9, x10, [x9]
    LSTP x9, x10, x19, LX_U1
    mov x0, x19
    bl Lparrot_sync
    mov w0, #TR_TAME_ANIMAL
    mov x1, x19
    bl _adv_entity
    mov w1, #7                          ; hearts
21: mov x0, x19
    bl _land_event
    b 8f
3:  cbnz w21, 5f
    mov x0, x19
    bl Lmine
    cbz w0, 7f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.eq 7f
    ldr w9, [x19, #P_BITS]
    eor w9, w9, #PB_SIT
    and w10, w9, #~PB_SITPOSE
    tst w9, #PB_SIT
    csel w9, w9, w10, ne
    str w9, [x19, #P_BITS]
    mov x0, x19
    bl Lparrot_sync
    mov w0, #PR_USED
    b 9f
5:  mov x0, x19                         ; it dies of it
    LDG w1, Lpoison
    mov w2, #0
    mov w3, #900
    mov w4, #0
    bl _ent_add_effect
    mov x0, x19
    LDG w1, Lpattack
    MOV32 w9, 0x7f7fffff
    fmov s0, w9
    mov x2, #1
    bl _ent_hurt
8:  mov w0, #PR_CONSUMED
    b 9f
7:  mov w0, #-1
9:  LEAVE

; ---------------------------------------------------------------- spawning and saving
; fin(EN*, LVL*, w2 reason, PG*): one of five colours; a flock has no young
Lparrot_fin:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x3
    add x0, x20, #LVL_RNG
    mov w1, #5
    bl _lr_bound
    str w0, [x19, #LD_D0]
    mov x0, x21
    mov w1, #0
    LFS s0, 0x3d4ccccd                  ; 0.05f
    bl _land_fin_group
    mov x0, x19
    mov x1, x20
    mov x3, x21
    bl _land_fin_age
    LEAVE

Lparrot_write:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w21, [x19, #P_BITS]
    tst w21, #PB_OWNED
    b.eq 1f
    mov x0, x20
    CSTR x1, "Owner"
    add x2, x19, #LX_U1
    bl _land_uuid_write
1:  ubfx w2, w21, #2, #1
    LNUM _nbtw_byte, "Sitting"
    ldrsw x2, [x19, #LD_D0]
    LNUM _nbtw_int, "Variant"
    LEAVE
Lparrot_read:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, x20
    CSTR x1, "Owner"
    add x2, x19, #LX_U1
    bl _land_uuid_read
    mov w21, #0
    cbz w0, 1f
    mov w21, #(PB_TAME | PB_OWNED)
1:  mov x0, x20
    CSTR x1, "Sitting"
    mov w2, #0
    bl _land_nbt_int
    orr w9, w21, #(PB_SIT | PB_SITPOSE)
    tst w0, #0xff
    csel w21, w9, w21, ne
    str w21, [x19, #P_BITS]
    mov x0, x20
    CSTR x1, "Variant"
    mov w2, #0
    bl _land_nbt_int
    mov w9, #4
    cmp w0, #0
    csel w0, wzr, w0, lt
    cmp w0, w9
    csel w0, w9, w0, gt
    str w0, [x19, #LD_D0]
    LEAVE

; ---------------------------------------------------------------- music
; _land_record(LVL*, w1 x, w2 y, w3 z, w4 1 = it starts): LevelEventHandler.notifyNearbyEntities: the parrots within
; three blocks of a jukebox begin or stop to dance
FN _land_record
    ENTER 48 + 64*8
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    fmov d3, #3.0
    fmov d4, #4.0
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fsub d5, d0, d3
    fsub d6, d1, d3
    stp d5, d6, [sp]
    fsub d5, d2, d3
    fadd d6, d0, d4
    stp d5, d6, [sp, #16]
    fadd d5, d1, d4
    fadd d6, d2, d4
    stp d5, d6, [sp, #32]
    mov x1, sp
    add x2, sp, #48
    mov w3, #64
    bl _ent_in_box
    mov w24, w0
    add x25, sp, #48
1:  cbz w24, 9f
    sub w24, w24, #1
    ldr x19, [x25], #8
    ldr w9, [x19, #EN_TYPE]
    LDG w10, Lparrot
    cmp w9, w10
    b.ne 1b
    ldrh w9, [x19, #LX_BITS]
    and w9, w9, #~LXB_DANCE
    orr w10, w9, #LXB_DANCE
    cmp w23, #0
    csel w9, w10, w9, ne
    strh w9, [x19, #LX_BITS]
    add x9, x19, #LX_JUKE
    stp w20, w21, [x9]
    str w22, [x9, #8]
    b 1b
9:  LEAVE

; ---------------------------------------------------------------- shoulders
.section __TEXT,__cstring,cstring_literals
Lk0: .asciz "ShoulderEntityLeft"
Lk1: .asciz "ShoulderEntityRight"
.section __DATA,__const
.p2align 3
Lkeyp: .quad Lk0, Lk1
.text

; copy(NW*, cstr key, const NV *compound): the whole compound under that key
Lcopy:
    ENTER NI_SIZE + NV_SIZE
    mov x19, x0
    mov x20, x2
    bl _nbtw_begin
    mov x0, sp
    mov x1, x20
    bl _nbtr_iter
1:  mov x0, sp
    add x1, sp, #NI_SIZE
    bl _nbtr_next
    cbz w0, 2f
    mov x0, x19
    add x1, sp, #NI_SIZE
    bl _save_entry
    b 1b
2:  mov x0, x19
    bl _nbtw_end
    LEAVE

; fill(x0 SH*): what the drawing and the voice need of the compound it holds
Lfill:
    ENTER NV_SIZE
    mov x19, x0
    str wzr, [x19, #SH_ON]
    mov x0, sp
    ldp x1, x2, [x19, #SH_NW]
    bl _nbtr_root
    cbz w0, 9f
    mov x0, sp
    CSTR x1, "Variant"
    mov w2, #0
    bl _land_nbt_int
    cmp w0, #0
    csel w0, wzr, w0, lt
    mov w9, #4
    cmp w0, w9
    csel w0, w9, w0, gt
    mov w9, #1
    stp w9, w0, [x19, #SH_ON]
    mov x0, sp
    CSTR x1, "Silent"
    mov w2, #0
    bl _land_nbt_int
    and w0, w0, #0xff
    str w0, [x19, #SH_SILENT]
9:  LEAVE

; land(x19 EN*): Parrot.setEntityOnShoulder: into the first free place, out of the world
Lland:
    ENTER
    ADR x9, Lplayer
    ldr x9, [x9]
    cbz x9, 9f
    ADR x10, _ai_player
    ldr w10, [x10, #PV_VEHICLE]
    cbnz w10, 9f
    ldr w10, [x9, #PL_FLAGS]
    MOV32 w11, (PF_GROUND | PF_FLY | PF_INWATER | (1 << 24))      ; SNOW_BIT of player.s
    and w10, w10, w11
    cmp w10, #PF_GROUND
    b.ne 9f
    ADR x20, Lshoulders
    ldr w9, [x20, #SH_ON]
    cbz w9, 1f
    add x20, x20, #SH_SIZE
    ldr w9, [x20, #SH_ON]
    cbnz w9, 9f
1:  mov x0, x20
    bl _nbtw_init
    mov x0, x20
    CSTR x1, ""
    mov x2, x19
    bl _entsave_put
    mov x0, x20
    bl Lfill
    ldr w9, [x20, #SH_ON]
    cbz w9, 9f
    ldr x9, [x19, #EN_LEVEL]
    ldr x9, [x9, #LVL_TIME]
    ADR x10, Lsince
    str x9, [x10]
    mov x0, x19
    bl _ent_remove
9:  LEAVE

; off(LVL*): ServerPlayer.removeEntitiesOnShoulder: both come back at the player's shoulders, but not within a second
; of the landing
Loff:
    ENTER NV_SIZE
    mov x19, x0
    ADR x9, Lsince
    ldr x9, [x9]
    ldr x10, [x19, #LVL_TIME]
    add x9, x9, #20
    cmp x9, x10
    b.ge 9f
    ADR x9, Lplayer
    ldr x9, [x9]
    ldp d8, d9, [x9, #PL_POS]
    ldr d10, [x9, #PL_POS+16]
    LFD d0, 0x3fe6666660000000          ; 0.7f
    fadd d9, d9, d0
    ADR x20, Lshoulders
    mov w21, #2
1:  ldr w9, [x20, #SH_ON]
    cbz w9, 3f
    str wzr, [x20, #SH_ON]
    mov x0, sp
    ldp x1, x2, [x20, #SH_NW]
    bl _nbtr_root
    cbz w0, 2f
    mov x0, x19
    mov x1, sp
    bl _entsave_summon
    add x9, x0, #1
    cmp x9, #2
    b.lo 2f
    mov x22, x0
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _ent_set_pos
    add x9, x22, #EN_PREV
    stp d8, d9, [x9]
    str d10, [x9, #16]
    ADR x9, _passive_player_uuid
    ldp x9, x10, [x9]
    LSTP x9, x10, x22, LX_U1
    ldr w9, [x22, #P_BITS]
    mov w10, #(PB_TAME | PB_OWNED)
    orr w9, w9, w10
    str w9, [x22, #P_BITS]
    mov x0, x22
    bl Lparrot_sync
2:  mov x0, x20
    bl _nbtw_free
3:  add x20, x20, #SH_SIZE
    subs w21, w21, #1
    b.ne 1b
9:  LEAVE

; _land_player_tick(LVL*, PL*): ServerPlayer.handleShoulderEntities, once a tick after the player's own
FN _land_player_tick
    ADR x9, Lplayer
    str x1, [x9]
    ADR x9, _sv_vit
    ldr w10, [x9, #VT_HURTTIME]
    ADR x11, Lhurt
    ldr w12, [x11]
    str w10, [x11]
    ADR x11, Lshoulders
    ldr w13, [x11, #SH_ON]
    ldr w14, [x11, #SH_SIZE + SH_ON]
    orr w13, w13, w14
    cbnz w13, 1f
    ret
1:  ENTER
    mov x19, x0
    mov x20, x1
    cmp w10, w12
    cset w21, gt                        ; just hurt
    ldr s8, [x9, #VT_HEALTH]
    cbz w21, 2f
    bl Loff
2:  ADR x22, Lshoulders
    mov w23, #2
3:  ldr w9, [x22, #SH_ON]
    cbz w9, 4f
    ldr w9, [x22, #SH_SILENT]
    cbnz w9, 4f
    add x0, x19, #LVL_RNG
    mov w1, #200
    bl _lr_bound
    cbnz w0, 4f
    bl Lchatter
4:  add x22, x22, #SH_SIZE
    subs w23, w23, #1
    b.ne 3b
    ldr s0, [x20, #PL_FALL]
    fmov s1, #0.5
    fcmp s0, s1
    b.gt 5f
    fcmp s8, #0.0
    b.ls 5f
    ldr w9, [x20, #PL_FLAGS]
    MOV32 w10, (PF_FLY | PF_INWATER | (1 << 24))
    tst w9, w10
    b.ne 5f
    ldrb w9, [x20, #PL_POSE]
    cmp w9, #4                          ; spinning
    b.eq 5f
    ADR x9, _ai_player
    ldr w9, [x9, #PV_FLAGS]
    tst w9, #TIF_SPECTATOR
    b.ne 5f
    LDG w9, _bg_sleeping
    cbz w9, 9f
5:  mov x0, x19
    bl Loff
9:  LEAVE

; chatter(x19 LVL*, s8 the player's health): playShoulderEntityAmbientSound after its draw
Lchatter:
    ENTER
    ADR x20, _ai_player
    fcmp s8, #0.0
    b.ls 1f
    add x0, x19, #LVL_RNG
    mov w1, #2
    bl _lr_bound
    cbnz w0, 1f
    ldp d0, d1, [x20, #PV_POS]
    ldr d2, [x20, #PV_POS+16]
    ldr d3, [x20, #PV_BOX+24]
    ldr d4, [x20, #PV_BOX+32]
    fsub d3, d3, d0
    fsub d4, d4, d1
    mov x0, x19
    bl Lnear
    mov w21, w0
    LFS s9, 0x3f333333                  ; 0.7f
    tbz w0, #31, 2f
    cmn w0, #3
    b.eq 9f
1:  fmov s9, #1.0
    ldr w10, [x19, #LVL_DIFFICULTY]
    add x0, x19, #LVL_RNG
    bl Lchirp
    mov w21, w0
    tbnz w0, #31, 9f
2:  add x0, x19, #LVL_RNG
    bl Lpitch
    fmov s4, s0
    fmov s3, s9
    mov x0, x19
    mov w1, w21
    ldp d0, d1, [x20, #PV_POS]
    ldr d2, [x20, #PV_POS+16]
    bl _lvl_sound
9:  LEAVE

; _land_shoulder_clear(): a new world, or leaving one
FN _land_shoulder_clear
    ENTER
    ADR x19, Lshoulders
    mov w20, #2
1:  ldr w9, [x19, #SH_ON]
    cbz w9, 2f
    str wzr, [x19, #SH_ON]
    mov x0, x19
    bl _nbtw_free
2:  add x19, x19, #SH_SIZE
    subs w20, w20, #1
    b.ne 1b
    ADR x9, Lsince
    str xzr, [x9]
    LEAVE

; _land_player_write(NW*), _land_player_read(const NV *player compound): ShoulderEntityLeft and ShoulderEntityRight
FN _land_player_write
    ENTER NV_SIZE
    mov x19, x0
    ADR x20, Lshoulders
    ADR x21, Lkeyp
    mov w22, #2
1:  ldr w9, [x20, #SH_ON]
    cbz w9, 2f
    mov x0, sp
    ldp x1, x2, [x20, #SH_NW]
    bl _nbtr_root
    cbz w0, 2f
    mov x0, x19
    ldr x1, [x21]
    mov x2, sp
    bl Lcopy
2:  add x20, x20, #SH_SIZE
    add x21, x21, #8
    subs w22, w22, #1
    b.ne 1b
    LEAVE
FN _land_player_read
    ENTER NV_SIZE + NI_SIZE + NV_SIZE
    mov x19, x0
    bl Lids
    bl _land_shoulder_clear
    ADR x20, Lshoulders
    ADR x21, Lkeyp
    mov w22, #2
1:  mov x0, sp
    mov x1, x19
    ldr x2, [x21], #8
    bl _nbtr_get
    cmp w0, #10                         ; TAG_COMPOUND
    b.ne 2f
    add x0, sp, #NV_SIZE                ; an empty one is an empty shoulder
    mov x1, sp
    bl _nbtr_iter
    add x0, sp, #NV_SIZE
    add x1, sp, #NV_SIZE + NI_SIZE
    bl _nbtr_next
    cbz w0, 2f
    mov x0, x20
    bl _nbtw_init
    mov x0, x20
    CSTR x1, ""
    mov x2, sp
    bl Lcopy
    mov x0, x20
    bl Lfill
2:  add x20, x20, #SH_SIZE
    subs w22, w22, #1
    b.ne 1b
    LEAVE

; _land_shoulder_en(const EN *body, w1 0 left, 1 right) -> EN* or 0: the parrot to draw there (ParrotOnShoulderLayer): a
; stand-in that is in no level. It is drawn at its own size, not at the 15/16 of the player's model
FN _land_shoulder_en
    ADR x9, Lshoulders
    mov w10, #SH_SIZE
    umaddl x9, w1, w10, x9
    ldr w10, [x9, #SH_ON]
    cbnz w10, 1f
    mov x0, #0
    ret
1:  ENTER
    mov x20, x0
    mov w21, w1
    ldr w22, [x9, #SH_VARIANT]
    ADR x19, Lshown
    mov w10, #SHOWN_SIZE
    umaddl x19, w1, w10, x19
    mov x0, x19
    mov w1, #SHOWN_SIZE
    bl _bzero
    LDG w9, Lparrot
    str w9, [x19, #EN_TYPE]
    mov w9, #(EF2_ALIVE | EF2_GROUND)
    str w9, [x19, #EN_FLAGS]
    ldr w9, [x20, #EN_AGE]
    str w9, [x19, #EN_AGE]
    str w22, [x19, #LD_D0]
    mov w9, #PO_SHOULDER
    str w9, [x19, #LD_D1]
    add x9, x20, #EN_YAW                ; all eight angles
    ldp q0, q1, [x9]
    add x9, x19, #EN_YAW
    stp q0, q1, [x9]
    LFS s0, 0x3f000000
    LFS s1, 0x3f666666
    stp s0, s1, [x19, #EN_WIDTH]
    fmov s0, #6.0
    stp s0, s0, [x19, #EN_HEALTH]
    ldr x9, [x20, #EN_LEVEL]
    str x9, [x19, #EN_LEVEL]
    ; 0.4 to the side and 1.5 up, 1.3 when it crouches, in the model's units
    LFD d10, 0x3ff67ef9db22d0e5         ; 1.406
    ldr s0, [x20, #EN_HEIGHT]
    LFS s1, 0x3fe00000                  ; 1.75
    fcmp s0, s1
    LFD d0, 0x3ff3851eb851eb85          ; 1.22
    fcsel d10, d0, d10, mi
    ldr s0, [x20, #EN_BODYYAW]
    add x1, x19, #EN_POS
    add x2, x20, #EN_POS
    bl Lside
    ldr s0, [x20, #EN_PBODYYAW]
    add x1, x19, #EN_PREV
    add x2, x20, #EN_PREV
    bl Lside
    mov x0, x19
    LEAVE
; side(s0 body yaw, x1 f64 out[3], x2 const f64 feet[3], w21 side, d10 up)
Lside:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x1, x2, [sp, #16]
    fcvt d0, s0
    LFD d1, 0x3f91df46a2529d39          ; pi / 180
    fmul d0, d0, d1
    str d0, [sp, #32]
    bl _cos
    str d0, [sp, #40]
    ldr d0, [sp, #32]
    bl _sin
    ldr d1, [sp, #40]
    fmov d2, #0.375
    fneg d3, d2
    cmp w21, #0
    fcsel d2, d2, d3, eq
    fmul d1, d1, d2                     ; its left is (cos, sin) of the yaw
    fmul d0, d0, d2
    ldp x1, x2, [sp, #16]
    ldp d3, d4, [x2]
    ldr d5, [x2, #16]
    fadd d3, d3, d1
    fadd d4, d4, d10
    fadd d5, d5, d0
    stp d3, d4, [x1]
    str d5, [x1, #16]
    ldp x29, x30, [sp], #48
    ret
