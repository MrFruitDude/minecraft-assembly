; The sulfur cube: hops like a slime but harms nobody, swallows a block that decides how it flies, slides and bounces, and
; with TNT inside it has a fuse. Buckets, shears, two young out of a dead one.
; Ported from reference/horizon crates/horizon-client/src: mobs/sulfur_cube.rs, mobs/cube.rs and game/mobs/sulfur_cubes.rs.
; The hopping goals are the slime's (hostile.s); entity.s and explode.s ask here for a cube with PF_ARCH.
.set LAND_DEFS_ONLY, 1
.include "../animal_land.s"
.include "ge.inc"

; LD_D1 size, LD_D2 fuse + 1 (0 = not lit), LD_D4 squish, LD_D5 a tick ago, LD_D6 where it goes; LDF_A: something inside
.set CB_BODY, LX_OWN            ; i32 item id whose archetype is in force, 0 none
.set CB_TIMER, LX_OWN+4         ; i32 pickup_timer
.set CB_ARCH, LX_OWN+8          ; u8 AR index + 1, 0 none
.set CB_PUSH, LX_OWN+9          ; u8 ticks until the next push sound
.set CB_HIT, LX_OWN+10          ; u8 1: the hit's sound comes with the next tick
.set CB_GROUND, LX_OWN+11       ; u8 wasOnGround
.set CB_BUCKET, LX_OWN+12       ; u8 from_bucket
.set LXB_KEPT, LXB_USER         ; EF2_PERSIST is there for its block only
.set BODY, EN_EQUIP+4*SK_SIZE   ; what it has swallowed
; in the AI block; the first three are the slime goals' too
.set CU_YAW, AI_USER            ; f32 where it hops
.set CU_AGGR, AI_USER+4         ; u32
.set CU_DELAY, AI_USER+8        ; i32
.set CU_SEEN, AI_USER+12        ; u32 1: CU_POINT is the nearest thing it could swallow
.set CU_POINT, AI_USER+16       ; f64[3]

.set PICKUP_WAIT, 100
.set PF_ARCH, 1 << 18           ; entity.s
.set MK_BODY, 16                ; mount.s: the chest slot is saved as "body" and always dropped
.set E_KBRES, 776               ; entity.s
.set E_STEP, 760
.set E_WATERH, 744
.set E_LAVAH, 752
.set E_FROZEN, 976
.set E_AIRMAX, 980
.set XR_TNT, 16                 ; explode.s
.set XK_TNT, 0
.set XB_KEEP, 0
.set XF_HIVES, 1024
.set TAG_STRING, 8
.set TAG_COMPOUND, 10
.set NW_BUF, 0
.set NV_SIZE, 48

; AR: one archetype (data/minecraft/sulfur_cube_archetype)
.set AR_BOUNCE, 0               ; f32
.set AR_FRICTION, 4
.set AR_DRAG, 8
.set AR_HPOW, 12
.set AR_VPOW, 16
.set AR_COOL, 20                ; f32 seconds between two push sounds
.set AR_THRESH, 24              ; f32 and the push that makes one
.set AR_KB, 28                  ; f32 knockback resistance, the same against blasts
.set AR_FUSE, 32                ; i32 ticks, 0 = it does not blow up
.set AR_HOT, 36                 ; f32 contact damage
.set AR_FLOATS, 40              ; u32
.set AR_SIZE, 44
.set ARCHS, 12

; CL: a blow against a cube with a block, for _cube_launch
.set CL_H0, 0                   ; f32 horizontal and vertical power
.set CL_V0, 4
.set CL_RES, 8                  ; f32 knockback resistance
.set CL_DMG, 12
.set CL_EFFECT, 16              ; f32 1, or a quarter of the power of an additional push
.set CL_HEIGHT, 20
.set CL_AIMED, 24               ; u32 1: CL_EYE and CL_LOOK count
.set CL_DIR, 32                 ; f64[2] towards where the blow came from
.set CL_FEET, 48                ; f64[3] of the attacker
.set CL_POS, 72
.set CL_CENTER, 96
.set CL_EYE, 120
.set CL_LOOK, 144
.set CL_SIZE, 176

    LAND_ROW _land_sulfur_cube, "sulfur_cube", "sulfur_cube_food", "", "entity.sulfur_cube.hurt", "entity.sulfur_cube.death", Lai_cube
    LAND_HOOKS new=Lnew, finalize=Lfin, click=Lclick, step=Lstep, hurt=Lhurt, hsound=Lhsound, grown=Lgrown, xp=Lxp, write=Lwrite, read=Lread, sync=Lsync, shear=Lshear, begin=Lbegin, gone=Lsplit, bucket=Lfrombucket
    LAND_NUM LSF_AGEABLE | LSF_SCALE, 80, 0.4, 1.0, 1.0, 0

.section __DATA,__const
.p2align 3
Lai_cube:
    .quad Lgoals, Lnogoals
    .long SPF_FLOAT, NAV_GROUND, MV_GROUND, LK_DEFAULT
    .float 0, 0, 0, 0, 0, 0, 0, 0
    .float 0, 0, 0, 0
    .quad 0, 0, 0, 0, Lmove, 0, 0, 0, Laiinit
    .space SP_SIZE - SP_INIT - 8
Lgoals:
    GOAL 1, _gl_cube_float
    GOAL 2, _gl_cube_tempt
    GOAL 3, _gl_cube_search
    GOAL 4, _gl_cube_turn
    GOAL 5, _gl_cube_hop
Lnogoals:
    GOALS_END

.macro ARCH bounce, friction, drag, hpow, vpow, cool, thresh, kb, fuse, hot, floats
    .float \bounce, \friction, \drag, \hpow, \vpow, \cool, \thresh, \kb
    .long \fuse
    .float \hot
    .long \floats
.endm
.section __TEXT,__const
.p2align 2
Larchs:                                 ; counted from 1
    .space AR_SIZE
    ARCH 0.9, 0.3, 0.01, 0.4125, 0.105, 0.7, 0.3, -2.0, 0, 0, 1         ; bouncy
    ARCH 0.5, 0.3, 0.3, 0.4125, 0.09, 0.7, 0.1, -1.0, 120, 0, 1         ; explosive
    ARCH 0.5, 0.2, 0.01, 0.9125, 0.09, 0.9, 0.03, -1.0, 0, 0, 0         ; fast_flat
    ARCH 0.1, 0.05, 0.01, 0.6625, 0.09, 1.0, 0.05, 0.5, 0, 0, 0         ; fast_sliding
    ARCH 0.2, 1.0, 0.01, 0.4125, 0.09, 0.7, 0.03, 0.7, 0, 0, 0          ; high_resistance
    ARCH 0.5, 0.3, 0.1, 0.4125, 0.09, 0.7, 0.2, -1.0, 0, 1.0, 1         ; hot
    ARCH 1.0, 0.3, 1.8, 0.4125, 0.18, 0.7, 0.2, -1.0, 0, 0, 1           ; light
    ARCH 0.5, 0.3, 0.1, 0.4125, 0.09, 0.5, 0.2, -1.0, 0, 0, 1           ; regular
    ARCH 0.6, 0.3, 0.05, 0.4125, 0.24, 0.5, 0.05, 0.4, 0, 0, 0          ; slow_bouncy
    ARCH 0.4, 0.4, 0.1, 0.4125, 0.105, 0.9, 0.03, 0.5, 0, 0, 0          ; slow_flat
    ARCH 0.1, 0.05, 0.01, 0.4125, 0.09, 1.0, 0.02, 0.8, 0, 0, 0         ; slow_sliding
    ARCH 0.0, 2.0, 0.01, 0.4125, 0.09, 0.5, 0.05, -2.0, 0, 0, 0         ; sticky
Ldefpush: .space AR_COOL                ; an AR with only this filled in
    .float 0.5, 0.2                     ; without one: the regular sound, 0.5 s, 0.2
Lanames: .asciz "bouncy\0explosive\0fast_flat\0fast_sliding\0high_resistance\0hot\0light\0regular\0slow_bouncy\0slow_flat\0slow_sliding\0sticky"  ; not in __cstring: ld takes a list there apart
.set REGULAR, 7

.zerofill __DATA,__bss,Lready,4,2
.zerofill __DATA,__bss,Lt_arch,(ARCHS+1)*4,2        ; item tag of each, from 1
.zerofill __DATA,__bss,Ls_hit,(ARCHS+1)*4,2
.zerofill __DATA,__bss,Ls_push,(ARCHS+1)*4,2
; the blow a cube with a block shrugged off last: what follows it in the same tick is the attacker's additional push
.set LB_WHO, 0                  ; EN* the cube
.set LB_BY, 8                   ; the attacker
.set LB_TIME, 16                ; i64
.set LB_DMG, 24                 ; f32
.zerofill __DATA,__bss,Lblow,32,3
.comm _mount_kind,1024,2
.data
.p2align 2
Lt_food: .long -1               ; item tag sulfur_cube_swallowable
Lt_fire: .long -1               ; damage tags is_fire, is_explosion, sulfur_cube_with_block_immune_to, no_knockback
Lt_blast: .long -1
Lt_immune: .long -1
Lt_noknock: .long -1
Ldm_hot: .long -1
Li_bucket: .long -1
Li_full: .long -1
Li_shears: .long -1
Li_flint: .long -1
Li_charge: .long -1
Ls_hurt: .long -1, -1           ; of a small one
Ls_jump: .long -1, -1           ; small, big
Ls_squish: .long -1, -1, -1     ; small, big, with a block
Ls_eat: .long -1
Ls_absorb: .long -1
Ls_eject: .long -1
Ls_fill: .long -1
Ls_primed: .long -1
Lstepup: .float 0.6             ; the type's step height

.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                             ; ld takes the first symbol of a section for a strong one
.globl _lead_drop, _ge_post, _blk_signal, _ui_action, _lang_get, _explode_as, _explode
.weak_definition _lead_drop
.weak_definition _ge_post
.weak_definition _blk_signal
.weak_definition _ui_action
.weak_definition _lang_get
.weak_definition _explode_as
.weak_definition _explode
_lead_drop:
_ge_post:
_blk_signal:
_ui_action:
_lang_get:
_explode_as:
_explode:
    mov x0, #0
    ret
.text
.p2align 2

; _cube_init(): from _land_init: what it has swallowed is saved as "body". Before the first cube, which may come out of a save
FN _cube_init
    ADR x9, _land_sulfur_cube
    ldr w9, [x9, #LS_TYPE]
    cmp w9, #255
    b.hi 1f
    ADR x10, _mount_kind
    ldr w11, [x10, w9, uxtw #2]
    orr w11, w11, #MK_BODY
    str w11, [x10, w9, uxtw #2]
1:  ret
; ids, once, with the first cube
Lids:
    LDG w9, Lready
    cbz w9, 1f
    ret
1:  ENTER 96
    mov w9, #1
    ADR x10, Lready
    str w9, [x10]
    LTAG Lt_food, 1, "minecraft:sulfur_cube_swallowable"
    LTAG Lt_fire, 5, "minecraft:is_fire"
    LTAG Lt_blast, 5, "minecraft:is_explosion"
    LTAG Lt_immune, 5, "minecraft:sulfur_cube_with_block_immune_to"
    LTAG Lt_noknock, 5, "minecraft:no_knockback"
    LREG Ldm_hot, damage_type, sulfur_cube_hot
    LFIND Li_bucket, _item_find, "minecraft:bucket"
    LFIND Li_full, _item_find, "minecraft:sulfur_cube_bucket"
    LFIND Li_shears, _item_find, "minecraft:shears"
    LFIND Li_flint, _item_find, "minecraft:flint_and_steel"
    LFIND Li_charge, _item_find, "minecraft:fire_charge"
.macro SNDAT sym, i, name
    CSTR x0, "minecraft:\name"
    bl _snd_find
    ADR x9, \sym
    str w0, [x9, #4*\i]
.endm
    SNDAT Ls_hurt, 0, entity.small_sulfur_cube.hurt
    SNDAT Ls_hurt, 1, entity.small_sulfur_cube.death
    SNDAT Ls_jump, 0, entity.small_sulfur_cube.jump
    SNDAT Ls_jump, 1, entity.sulfur_cube.jump
    SNDAT Ls_squish, 0, entity.small_sulfur_cube.squish
    SNDAT Ls_squish, 1, entity.sulfur_cube.squish
    SNDAT Ls_squish, 2, entity.sulfur_cube.bounce
    SNDAT Ls_eat, 0, entity.small_sulfur_cube.eat
    SNDAT Ls_absorb, 0, entity.sulfur_cube.absorb
    SNDAT Ls_eject, 0, entity.sulfur_cube.eject
    SNDAT Ls_fill, 0, item.bucket.fill_sulfur_cube
    SNDAT Ls_primed, 0, entity.tnt.primed
    ADR x20, Lanames                    ; per archetype its tag and two sounds
    mov w21, #1
2:  mov x0, sp
    CSTR x1, "minecraft:sulfur_cube_archetype/"
    mov x2, x20
    CSTR x3, ""
    bl Ljoin
    mov w0, #1
    mov x1, sp
    bl _tag_find
    ADR x9, Lt_arch
    str w0, [x9, w21, uxtw #2]
    mov x0, sp
    CSTR x1, "minecraft:entity.sulfur_cube."
    mov x2, x20
    CSTR x3, ".hit"
    bl Ljoin
    mov x0, sp
    bl _snd_find
    ADR x9, Ls_hit
    str w0, [x9, w21, uxtw #2]
    mov x0, sp
    CSTR x1, "minecraft:entity.sulfur_cube."
    mov x2, x20
    CSTR x3, ".push"
    bl Ljoin
    mov x0, sp
    bl _snd_find
    ADR x9, Ls_push
    str w0, [x9, w21, uxtw #2]
3:  ldrb w9, [x20], #1
    cbnz w9, 3b
    add w21, w21, #1
    cmp w21, #ARCHS
    b.ls 2b
    ADR x9, _land_sulfur_cube
    ldr w19, [x9, #LS_TYPE]
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    mov w9, #ET_SIZE
    umaddl x9, w19, w9, x0
    ldr w9, [x9, #ET_STEP]
    ADR x10, Lstepup
    str w9, [x10]
    LEAVE
; join(x0 to, x1, x2, x3): three strings one after the other. Leaf
Ljoin:
1:  ldrb w9, [x1], #1
    cbz w9, 2f
    strb w9, [x0], #1
    b 1b
2:  ldrb w9, [x2], #1
    cbz w9, 3f
    strb w9, [x0], #1
    b 2b
3:  ldrb w9, [x3], #1
    strb w9, [x0], #1
    cbnz w9, 3b
    ret

; ---------------------------------------------------------------- size and what it is made of
; aiinit(EN*, AI*), end of _ai_new: it never looks up or down and starts towards 180 * yaw / PI
Laiinit:
    str wzr, [x1, #AI_HEADX]
    ldr s0, [x0, #EN_YAW]
    mov w9, #180
    scvtf s1, w9
    fmul s0, s1, s0
    LFS s1, 0x40490fdb
    fdiv s0, s0, s1
    str s0, [x1, #CU_YAW]
    ret
; new(EN*): size 1, but grown up; finalizeSpawn or the save decide
Lnew:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl Lids
    ldr x0, [sp, #16]
    mov w1, #1
    mov w2, #0
    bl Lsize
    ldr x0, [sp, #16]
    ldr s0, [x0, #EN_MAXHP]
    str s0, [x0, #EN_HEALTH]
    ldp x29, x30, [sp], #32
    ret
; size(EN*, w1 size, w2 1 = setSize's updateHealth): health limit, speed and box; a small one that is healed is young
Lsize:
    mov w9, #127
    cmp w1, w9
    csel w1, w9, w1, gt
    cmp w1, #1
    csinc w1, w1, wzr, gt
    str w1, [x0, #LD_D1]
    lsl w9, w1, #2
    scvtf s0, w9
    str s0, [x0, #EN_MAXHP]
    scvtf s1, w1                        ; 0.2F + 0.1F * size
    LFS s2, 0x3dcccccd
    fmul s1, s2, s1
    LFS s2, 0x3e4ccccd
    fadd s1, s2, s1
    fcvt d1, s1
    LAI x10, x0
    str d1, [x10, #AI_SPEEDATTR]
    cbz w2, Lsync
    str s0, [x0, #EN_HEALTH]
    cmp w1, #1
    b.ne Lsync
    ldr w9, [x0, #LX_AGE]
    tbnz w9, #31, Lsync
    mov w1, #-24000
    b _land_set_age                     ; asks sync itself
; sync(EN*): the box is the type's times the size, young or not. Keeps x0
Lsync:
    LROW x9, x0
    ldr w10, [x0, #LD_D1]
    scvtf s3, w10
    LLDP s0, s1, x9, LS_W
    ldr s2, [x9, #LS_E]
    fmul s0, s0, s3
    fmul s1, s1, s3
    fmul s2, s2, s3
    ldr s4, [x0, #EN_WIDTH]
    fcmp s0, s4
    b.eq 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _ent_set_size
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
1:  ret
; grown(EN*): SulfurCube.ageBoundaryReached
Lgrown:
    mov w1, #2
    mov w2, #1
    b Lsize
; fin(EN*, LVL*, w2 reason, x3 PG*): finalizeSpawn: young ones are small, the others have size 2
Lfin:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _land_fin_age
    ldr x0, [sp, #16]
    ldr w9, [x0, #LX_AGE]
    lsr w9, w9, #31
    mov w1, #2
    sub w1, w1, w9
    mov w2, #1
    bl Lsize
    ldp x29, x30, [sp], #32
    ret
; xp(EN*) -> w0: 1 or 2 for a grown one
Lxp:
    ldr w9, [x0, #LX_AGE]
    tbnz w9, #31, 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x0, #EN_RNG
    mov w1, #2
    bl _lr_bound
    add w0, w0, #1
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #0
    ret
; hsound(EN*) -> w0 hurt, w1 death. Leaf
Lhsound:
    LROW x9, x0
    add x9, x9, #LS_SND+4
    ADR x10, Ls_hurt
    ldr w11, [x0, #LD_D1]
    cmp w11, #1
    csel x9, x10, x9, le
    ldp w0, w1, [x9]
    ret

; arch(x0 EN*) -> x9 its AR*, 0 without one; flags eq then. Leaf, x9 and x10
.macro ARCHOF e
    ldrb w9, [\e, #CB_ARCH]
    ADR x10, Larchs
    mov w11, #AR_SIZE
    umaddl x10, w9, w11, x10
    cmp w9, #0
    csel x9, xzr, x10, eq
.endm
; kind_of(w0 item) -> w0 AR index + 1 of the last archetype whose tag has it, 0 none
Lkind_of:
    ENTER
    mov w19, w0
    mov w20, #ARCHS
1:  ADR x9, Lt_arch
    ldr w0, [x9, w20, uxtw #2]
    mov w1, w19
    bl _tag_has
    cbnz w0, 2f
    subs w20, w20, #1
    b.ne 1b
2:  mov w0, w20
    LEAVE

; adopt(x19 EN*): SulfurCube.collectEquipmentChanges: after a change of what is inside, whoever changed it, its archetype
; takes hold: knockback, no step up, the physics of entity.s; with something inside it stays for good
Ladopt:
    LLDP w10, w11, x19, BODY          ; SK_ITEM, SK_COUNT
    cmp w11, #0
    csel w10, w10, wzr, gt
    ldr w9, [x19, #CB_BODY]
    cmp w9, w10
    b.ne 1f
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x20, [sp, #16]
    str d8, [sp, #24]
    mov w20, w10
    str w10, [x19, #CB_BODY]
    LDW w12, x19, E_KBRES
    fmov s8, w12
    ARCHOF x19
    cbz x9, 2f
    ldr s0, [x9, #AR_KB]
    fsub s8, s8, s0
2:  mov w0, #0
    cbz w20, 3f
    mov w0, w20
    bl Lkind_of
3:  strb w0, [x19, #CB_ARCH]
    ldr w12, [x19, #E_PF]
    and w12, w12, #~PF_ARCH
    ARCHOF x19
    cbz x9, 4f
    ldr s0, [x9, #AR_KB]
    fadd s8, s8, s0
    orr w12, w12, #PF_ARCH
4:  str w12, [x19, #E_PF]
    fmov w12, s8
    STW w12, x19, E_KBRES
    ldr w10, [x19, #LD_FLAGS]
    ldr w11, [x19, #EN_FLAGS]
    ldrh w12, [x19, #LX_BITS]
    cbz w20, 5f
    orr w10, w10, #LDF_A
    tst w11, #EF2_PERSIST
    b.ne 6f
    orr w11, w11, #EF2_PERSIST
    orr w12, w12, #LXB_KEPT
    b 6f
5:  and w10, w10, #~LDF_A
    tst w12, #LXB_KEPT
    b.eq 6f
    and w11, w11, #~EF2_PERSIST
    and w12, w12, #~LXB_KEPT
6:  str w10, [x19, #LD_FLAGS]
    str w11, [x19, #EN_FLAGS]
    strh w12, [x19, #LX_BITS]
    LDG w10, Lstepup
    cmp w20, #0
    csel w10, w10, wzr, eq
    STW w10, x19, E_STEP
    ldr x20, [sp, #16]
    ldr d8, [sp, #24]
    ldp x29, x30, [sp], #32
    ret

; swallow(x19 EN*, x1 const SK*): one of it
Lswallow:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    add x0, x19, #BODY
    bl _item_clear
    ldr x1, [sp, #16]
    add x0, x19, #BODY
    bl _item_copy
    mov w9, #1
    str w9, [x19, #BODY+SK_COUNT]
    bl Ladopt
    ldp x29, x30, [sp], #32
    ret
; eject(x19 EN*, w1 1 = it hops out): what is inside comes out on top
Leject:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    ldr w9, [x19, #BODY+SK_COUNT]
    cmp w9, #0
    b.le 9f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr s3, [x19, #EN_HEIGHT]
    fcvt d3, s3
    fadd d1, d1, d3
    ldr x0, [x19, #EN_LEVEL]
    add x1, x19, #BODY
    bl _ent_drop
    cbz x0, 1f
    mov w9, #10
    str w9, [x0, #EN_PICKUP]
    ldr w9, [sp, #16]
    cbz w9, 1f
    LFD d0, 0x3fc999999999999a          ; 0.2
    stp xzr, xzr, [x0, #EN_VEL]
    str xzr, [x0, #EN_VEL+16]
    str d0, [x0, #EN_VEL+8]
1:  add x0, x19, #BODY
    bl _item_clear
    bl Ladopt
9:  ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- sounds
; csay(x19 EN*, w1 sound, s0 volume, s1 pitch): from its middle; nothing from a silent one
Lcsay:
    ldr w9, [x19, #E_PF]
    tst w9, #PF_SILENT
    b.ne 1f
    tbnz w1, #31, 1f
    fmov s3, s0
    fmov s4, s1
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr s5, [x19, #EN_HEIGHT]
    fcvt d5, s5
    fmov d6, #0.5
    fmul d5, d5, d6
    fadd d1, d1, d5
    ldr x0, [x19, #EN_LEVEL]
    b _lvl_sound
1:  ret
.macro CSAY sym, i=0                    ; at 1/1
    adrp x9, \sym@PAGE
    add x9, x9, \sym@PAGEOFF
    ldr w1, [x9, #4*\i]
    fmov s0, #1.0
    fmov s1, #1.0
    bl Lcsay
.endm
; volume(x19) -> s0 0.4 for each step of its size. Clobbers w9, w16
.macro CVOL s
    ldr w9, [x19, #LD_D1]
    scvtf \s, w9
    LFS s7, 0x3ecccccd
    fmul \s, s7, \s
.endm
; tri(x19) -> s0: (nextFloat - nextFloat) * 0.2 + 1
Ltri:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    LFLOAT
    str s0, [sp, #16]
    LFLOAT
    ldr s1, [sp, #16]
    fsub s0, s1, s0
    LFS s1, 0x3e4ccccd
    fmul s0, s0, s1
    fmov s1, #1.0
    fadd s0, s0, s1
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- hopping and goals
; move(EN*, AI*): CubeMobMoveControl.tick; not at all with something inside
Lmove:
    ldr w9, [x0, #CB_BODY]
    cbz w9, 1f
    ret
1:  ENTER
    mov x19, x0
    mov x20, x1
    ldr s9, [x19, #EN_YAW]              ; rotlerp(yaw, wanted, 90)
    ldr s0, [x20, #CU_YAW]
    fsub s0, s0, s9
    mov w9, #360
    scvtf s10, w9
    fmov s1, s10
    bl _fmodf
    mov w9, #180
    scvtf s2, w9
    fcmp s0, s2
    fsub s3, s0, s10
    fcsel s0, s3, s0, ge
    fneg s2, s2
    fcmp s0, s2
    fadd s3, s0, s10
    fcsel s0, s3, s0, mi
    mov w9, #90
    scvtf s1, w9
    fminnm s0, s0, s1
    fneg s1, s1
    fmaxnm s0, s0, s1
    fadd s0, s9, s0
    fcmp s0, #0.0
    b.mi 2f
    fcmp s0, s10
    b.le 3f
    fneg s10, s10
2:  fadd s0, s0, s10
3:  str s0, [x19, #EN_YAW]
    str s0, [x19, #EN_HEADYAW]
    str s0, [x19, #EN_BODYYAW]
    ldr w9, [x20, #AI_MOP]
    cmp w9, #MOP_MOVE
    b.eq 4f
    str wzr, [x19, #EN_MOVE+8]
    LEAVE
4:  mov w9, #MOP_WAIT
    str w9, [x20, #AI_MOP]
    ldr d0, [x20, #AI_MSPD]
    ldr d1, [x20, #AI_SPEEDATTR]
    fmul d0, d0, d1
    fcvt s0, d0
    str s0, [x19, #EN_SPEED]
    str s0, [x19, #EN_MOVE+8]
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.eq 9f
    ldr w9, [x20, #CU_DELAY]
    sub w10, w9, #1
    str w10, [x20, #CU_DELAY]
    cmp w9, #0
    b.gt 8f
    LRND 20
    add w0, w0, #10
    ldr w9, [x20, #CU_AGGR]
    cbz w9, 5f
    mov w9, #3
    sdiv w0, w0, w9
5:  str w0, [x20, #CU_DELAY]
    mov x0, x19
    bl _ai_jump
    bl Ltri
    LFS s1, 0x3fb33333                  ; 1.4, 0.8 for a big one
    LFS s2, 0x3f4ccccd
    ADR x10, Ls_jump
    ldr w9, [x19, #LD_D1]
    cmp w9, #1
    fcsel s1, s1, s2, le
    cset w9, gt
    ldr w1, [x10, w9, uxtw #2]
    fmul s1, s0, s1
    CVOL s0
    bl Lcsay
    LEAVE
8:  str wzr, [x19, #EN_MOVE]
    str wzr, [x19, #EN_MOVE+8]
    str wzr, [x19, #EN_SPEED]
9:  LEAVE

; food(x19 EN*, w0 item) -> w0 1: slime balls for a young one, else what it can swallow
Lfood:
    cbz w0, 1f
    mov w1, w0
    LDG w0, Lt_food
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.eq 2f
    LROW x9, x19
    ldr w0, [x9, #LS_FOOD]
2:  b _tag_has
1:  ret
; halt(x1 AI*): set_wanted(0)
Lhalt:
    str xzr, [x1, #AI_MSPD]
    mov w9, #MOP_MOVE
    str w9, [x1, #AI_MOP]
    ret
; face(x19 EN*, x20 AI*, d0-d2): turns there and hops that way in a hurry
Lface:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    fmov s3, #10.0
    fmov s4, #10.0
    bl _ai_turn_to
    ldr w9, [x19, #EN_YAW]
    mov w10, #1
    LSTP w9, w10, x20, CU_YAW
    ldp x29, x30, [sp], #16
    ret

; SulfurCubeTemptGoal: the player with something it likes within 8 blocks, less when it is hard to see; no line of sight
GOALDEF _gl_cube_tempt, GF_LOOK, Ltempt_use, 0, 0, Ltempt_stop, Ltempt_tick
Ltempt_stop:
    b Lhalt
; apart(x19 EN*) -> d0 the square of the distance to the player, x9 PV*. Leaf
Lapart:
    ADR x9, _ai_player
    ldp d0, d1, [x9, #PV_POS]
    ldr d2, [x9, #PV_POS+16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d0, d3, d0
    fsub d1, d4, d1
    fsub d2, d5, d2
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    ret
Ltempt_use:
    LBEGIN
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    mov w11, #(TIF_ALIVE | TIF_PRESENT | TIF_SPECTATOR)
    and w10, w10, w11
    mov w11, #(TIF_ALIVE | TIF_PRESENT)
    cmp w10, w11
    b.ne 8f
    ldr x10, [x9, #PV_LEVEL]
    ldr x11, [x19, #EN_LEVEL]
    cmp x10, x11
    b.ne 8f
    bl Lapart
    ldr d1, [x9, #PV_VIS]
    fcmp d1, #0.0
    fmov d2, #1.0
    fcsel d1, d2, d1, eq
    fmov d2, #8.0
    fmul d1, d1, d2
    fmov d2, #2.0
    fmaxnm d1, d1, d2
    fmul d1, d1, d1
    fcmp d0, d1
    b.hi 8f
    ldr w0, [x9, #PV_MAIN]
    bl Lfood
    cbnz w0, 9f
    ADR x9, _ai_player
    ldr w0, [x9, #PV_OFF]
    bl Lfood
    LEAVE
8:  mov w0, #0
9:  LEAVE
Ltempt_tick:
    LBEGIN
    bl Lapart
    fmov d1, #1.0
    fcmp d0, d1
    b.pl 1f
    mov x1, x20
    bl Lhalt
    LEAVE
1:  ldr d0, [x9, #PV_POS]
    ldr d1, [x9, #PV_EYEY]
    ldr d2, [x9, #PV_POS+16]
    bl Lface
    LEAVE

; SulfurCubeSearchForItemsGoal: at the nearest thing it could swallow, which Lseek found a tick ago
GOALDEF _gl_cube_search, GF_LOOK, Lsearch_use, 0, 0, 0, Lsearch_tick
Lsearch_use:
    ldr w9, [x0, #EN_FLAGS]
    ldr w10, [x0, #CB_TIMER]
    ldr w0, [x1, #CU_SEEN]
    tst w9, #EF2_BABY
    csel w0, w0, wzr, eq
    cmp w10, #0
    csel w0, w0, wzr, le
    ret
Lsearch_tick:
    ldr w9, [x1, #CU_SEEN]
    cbz w9, 9f
    LBEGIN
    LLDP d0, d1, x20, CU_POINT
    ldr d2, [x20, #CU_POINT+16]
    bl Lface
    LEAVE
9:  ret

; ---------------------------------------------------------------- the tick
; begin(EN*) -> w0 0 when it is gone: SulfurCube.tickFuse, then what it has inside takes hold. Without AI too
Lbegin:
    ENTER
    mov x19, x0
    bl Ladopt
    ldr w9, [x19, #LD_D2]
    cmp w9, #1
    b.lt 9f
    b.eq 1f
    sub w9, w9, #1
    str w9, [x19, #LD_D2]
    cmp w9, #1
    b.ne 9f
1:  ARCHOF x19
    cbz x9, 9f
    ldr w9, [x9, #AR_FUSE]
    cbz w9, 9f
    ADR x9, _xpl_rules
    ldr w9, [x9]
    tst w9, #XR_TNT
    b.eq 3f                             ; it goes without a blast
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    LFD d3, 0x3fb0000000000000
    fadd d1, d1, d3
    fmov s3, #3.0
    ldr x0, [x19, #EN_LEVEL]
    ADR x9, _passive_mob_griefing
    ldr w9, [x9]
    mov x2, x19
    mov x3, #0
    cbz w9, 2f
    mov w1, #XK_TNT
    bl _explode_as
    b 3f
2:  mov w1, #(XB_KEEP | XF_HIVES)       ; mobs change nothing: the blocks stay
    bl _explode
3:  mov x0, x19
    mov w1, #1
    bl _lead_drop
    add x0, x19, #BODY                  ; nothing is left of it
    bl _item_clear
    mov x0, x19
    bl _ent_remove
    mov w0, #0
    LEAVE
9:  mov w0, #1
    LEAVE

; _cube_prime(EN*, w1 1 = by a blast, soon) -> w0 1 when it lit: SulfurCube.primeTime
FN _cube_prime
    ENTER
    mov x19, x0
    mov w20, w1
    ARCHOF x19
    cbz x9, 8f
    ldr w21, [x9, #AR_FUSE]
    cbz w21, 8f
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 8f
    ldr w9, [x19, #LD_D2]
    cmp w9, #0
    b.gt 8f
    ADR x9, _xpl_rules
    ldr w9, [x9]
    tst w9, #XR_TNT
    b.eq 8f
    cbz w20, 1f
    add x0, x19, #EN_RNG
    lsr w1, w21, #2
    bl _lr_bound
    add w21, w0, w21, lsr #3
1:  add w21, w21, #1
    str w21, [x19, #LD_D2]
    ldr w9, [x19, #E_PF]
    orr w9, w9, #PF_INVULN
    str w9, [x19, #E_PF]
    mov x0, x19                         ; makeSound: the pitch is drawn even for a silent one
    bl _ent_voice_pitch
    fmov s1, s0
    CVOL s0
    LDG w1, Ls_primed
    bl Lcsay
    mov w1, #GE_prime_fuse
    bl Ltold
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; told(x19 EN*, w1 GE_*): a game event of its own
Ltold:
    ldr x0, [x19, #EN_LEVEL]
    mov x2, x19
    mov x3, #0
    mov w4, #-1
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    b _ge_post

; step(EN*), after the living tick: AbstractCubeMob.tick, then SulfurCube.customServerAiStep, contact and what it picks up
Lstep:
    ENTER 48
    mov x19, x0
    LAI x20, x19
    ldr s0, [x19, #LD_D4]               ; squish += (target - squish) * 0.5
    str s0, [x19, #LD_D5]
    ldr s1, [x19, #LD_D6]
    fsub s1, s1, s0
    fmov s2, #0.5
    fmul s1, s1, s2
    fadd s0, s0, s1
    str s0, [x19, #LD_D4]
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #1, #1                 ; EF2_GROUND, and a tick ago
    ldrb w10, [x19, #CB_GROUND]
    strb w9, [x19, #CB_GROUND]
    cmp w9, w10
    b.eq 5f
    fmov s0, #1.0
    cbz w9, 4f
    ldr s0, [x19, #EN_WIDTH]            ; crumbs around its feet: two draws each
    fadd s8, s0, s0
    fmov s1, #16.0
    fmul s1, s8, s1
    fmov s2, #0.5
    fmul s8, s8, s2                     ; radius
    fcvtps w22, s1
2:  cmp w22, #0
    b.le 3f
    sub w22, w22, #1
    LFLOAT
    LFS s1, 0x40c90fdb                  ; TAU
    fmul s0, s0, s1
    fcvt d9, s0
    LFLOAT
    fmov s1, #0.5
    fmul s0, s0, s1
    fadd s0, s0, s1
    fmov s11, s0
    fmov d0, d9
    bl _jm_sin
    fmul s0, s0, s8
    fmul s0, s0, s11
    fcvt d12, s0
    fmov d0, d9
    bl _jm_cos
    fmul s0, s0, s8
    fmul s0, s0, s11
    fcvt d2, s0
    ldp d0, d1, [x19, #EN_POS]
    ldr d3, [x19, #EN_POS+16]
    fadd d0, d0, d12
    fadd d2, d2, d3
    stp d0, d1, [sp]
    str d2, [sp, #16]
    CSTR x0, "minecraft:sulfur_cube_goo"
    mov w1, #0
    mov x2, sp
    movi d0, #0
    movi d1, #0
    movi d2, #0
    bl _land_particles
    b 2b
3:  bl Ltri
    LFS s1, 0x3f4ccccd
    fdiv s1, s0, s1
    ldr w9, [x19, #LD_D1]
    ldr w10, [x19, #CB_BODY]
    cmp w10, #0
    cset w10, ne
    add w10, w10, #1
    cmp w9, #1
    csel w10, w10, wzr, gt
    ADR x9, Ls_squish
    ldr w1, [x9, w10, uxtw #2]
    CVOL s0
    bl Lcsay
    fmov s0, #-0.5
4:  str s0, [x19, #LD_D6]
5:  ldr s0, [x19, #LD_D6]
    LFS s1, 0x3f19999a                  ; 0.6
    fmul s0, s0, s1
    str s0, [x19, #LD_D6]
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 9f
    ldr w9, [x19, #E_PF]
    tst w9, #PF_NOAI
    b.ne 6f
    bl Lserver
    bl Lpower
    bl Lseek
6:  ldr w9, [x19, #CB_BODY]
    cbz w9, 9f
    mov w9, #300                        ; canBreatheUnderwater, canFreeze
    str w9, [x19, #EN_AIR]
    STW wzr, x19, E_FROZEN
    bl Lcontacts
9:  LEAVE

; server(x19 EN*, x20 AI*): SulfurCube.customServerAiStep
Lserver:
    ENTER
    ldrb w9, [x19, #CB_HIT]
    cbz w9, 1f
    strb wzr, [x19, #CB_HIT]
    ldrb w9, [x19, #CB_ARCH]
    cbz w9, 1f
    ADR x10, Ls_hit
    ldr w1, [x10, w9, uxtw #2]
    fmov s0, #1.0
    fmov s1, #1.0
    bl Lcsay
1:  ldr w9, [x19, #CB_TIMER]
    cmp w9, #0
    b.le 2f
    sub w9, w9, #1
    str w9, [x19, #CB_TIMER]
2:  ldrb w9, [x19, #CB_PUSH]
    cbz w9, 3f
    sub w9, w9, #1
    strb w9, [x19, #CB_PUSH]
3:  mov w11, #AI_GOALDIS
    ldr w10, [x20, x11]
    ldr w9, [x19, #CB_BODY]
    cbnz w9, 4f
    and w10, w10, #~(GF_MOVE | GF_LOOK | GF_JUMP)
    str w10, [x20, x11]
    LEAVE
4:  orr w10, w10, #(GF_MOVE | GF_LOOK | GF_JUMP)
    str w10, [x20, x11]
    str wzr, [x19, #EN_SPEED]
    ldr s8, [x19, #EN_YAW]              ; SulfurCubeLookControl: square to the nearest quarter turn
    mov w9, #45
    scvtf s9, w9
    mov w9, #90
    scvtf s10, w9
    fadd s0, s8, s9
    fmov s1, s10
    bl _fmodf
    fcmp s0, #0.0
    fadd s1, s0, s10
    fcsel s0, s1, s0, mi
    fsub s0, s0, s9
    fsub s0, s8, s0
    str s0, [x19, #EN_YAW]
    str s0, [x19, #EN_HEADYAW]
    ; travelInFluid: some blocks bob up
    ldr w21, [x19, #EN_FLAGS]
    mov w9, #(EF2_INWATER | EF2_INLAVA)
    tst w21, w9
    b.eq 5f
    ARCHOF x19
    cbz x9, 5f
    ldr w9, [x9, #AR_FLOATS]
    cbz w9, 5f
    ldr w9, [x19, #EN_AGE]
    scvtf s0, w9
    LFS s1, 0x3ecccccd
    fmul s0, s0, s1
    bl _sinf
    LFS s1, 0x3e4ccccd
    fmul s0, s1, s0
    fcvt d0, s0
    mov w9, #E_WATERH
    mov w10, #E_LAVAH
    tst w21, #EF2_INWATER
    csel w9, w9, w10, ne
    ldr d1, [x19, x9]
    ldr s2, [x19, #EN_HEIGHT]
    fcvt d2, s2
    LFD d3, 0x3fc999999999999a
    fmul d2, d2, d3
    fsub d1, d1, d2
    fadd d0, d1, d0
    fcmp d0, #0.0
    b.le 5f
    fmov d1, #1.0
    fminnm d0, d0, d1
    LFS s1, 0x3d23d70a                  ; 0.04f
    fcvt d1, s1
    fmul d0, d0, d1
    ldr d1, [x19, #EN_VEL+8]
    fadd d1, d1, d0
    str d1, [x19, #EN_VEL+8]
5:  bl Lpushed
    LEAVE

; pushed(x19 EN*): SulfurCube.playerPush: a player walking into it shoves it, and is burnt by a hot one
Lpushed:
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    mov w11, #(TIF_ALIVE | TIF_PRESENT | TIF_SPECTATOR | TIF_HIDDEN)
    and w10, w10, w11
    mov w11, #(TIF_ALIVE | TIF_PRESENT)
    cmp w10, w11
    b.ne 1f
    ldr x10, [x9, #PV_LEVEL]
    ldr x11, [x19, #EN_LEVEL]
    cmp x10, x11
    b.eq 2f
1:  ret
2:  ENTER 16
    mov x21, x9
    ldp s0, s1, [x19, #EN_WIDTH]        ; its box meets the player's grown by 1, 0.5, 1
    fcvt d16, s0
    fcvt d17, s1
    fmov d6, #0.5
    fmul d16, d16, d6
    fmov d7, #1.0
    fadd d16, d16, d7
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fadd d17, d1, d17                   ; its top
    ldp d20, d21, [x21, #PV_BOX]
    ldp d22, d23, [x21, #PV_BOX+16]
    ldp d24, d25, [x21, #PV_BOX+32]
    fadd d3, d0, d16
    fcmp d3, d20
    b.le 9f
    fsub d3, d0, d16
    fcmp d3, d23
    b.pl 9f
    fadd d3, d2, d16
    fcmp d3, d22
    b.le 9f
    fsub d3, d2, d16
    fcmp d3, d25
    b.pl 9f
    ldp d3, d4, [x21, #PV_POS]
    ldr d5, [x21, #PV_POS+16]
    fcmp d4, d17                        ; the player's feet not above its top, and the head above its feet
    b.hi 9f
    fcmp d24, d1
    b.le 9f
    fsub d8, d0, d3
    fsub d9, d2, d5
    fmul d0, d8, d8
    fmul d1, d9, d9
    fadd d0, d0, d1
    fsqrt d0, d0
    LFS s1, 0x3fa66666                  ; 1.3f
    fcvt d1, s1
    fcmp d0, d1
    b.pl 9f
    LFD d1, 0x3f1a36e2eb1c432d          ; 1.0e-4
    fmaxnm d0, d0, d1
    LDW w9, x19, E_KBRES                ; how easily it moves: 1 less its resistance
    fmov s2, w9
    fcvt d2, s2
    fmov d3, #1.0
    fmov d4, #-2.0
    fmaxnm d2, d2, d4
    fminnm d2, d2, d3
    fsub d2, d3, d2
    ldp d3, d4, [x21, #PV_VEL]
    ldr d5, [x21, #PV_VEL+16]
    fmul d3, d3, d3
    fmul d4, d4, d4
    fmul d5, d5, d5
    fadd d3, d3, d4
    fadd d3, d3, d5
    fsqrt d3, d3
    fadd d3, d3, d3
    LFS s4, 0x3e99999a                  ; 0.3f
    fcvt d4, s4
    fmul d3, d3, d4
    fmov d5, #0.5
    fminnm d3, d3, d5
    fdiv d8, d8, d0
    fmul d8, d8, d2
    fmul d8, d8, d3
    fdiv d9, d9, d0
    fmul d9, d9, d2
    fmul d9, d9, d3
    fmul d10, d2, d4
    fmul d10, d10, d3
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    movi d5, #0
    fcsel d10, d10, d5, ne
    ARCHOF x19
    ADR x10, Ldefpush
    cmp x9, #0
    csel x22, x10, x9, eq
    ldr s0, [x22, #AR_THRESH]
    fmul s0, s0, s0
    fcvt d0, s0
    fmul d1, d8, d8
    fmul d2, d10, d10
    fadd d1, d1, d2
    fmul d2, d9, d9
    fadd d1, d1, d2
    fcmp d1, d0
    b.le 4f
    ldrb w9, [x19, #CB_PUSH]
    cbnz w9, 4f
    ldr s0, [x22, #AR_COOL]
    fmov s1, #20.0
    fmul s0, s0, s1
    fcvtzs w9, s0
    strb w9, [x19, #CB_PUSH]
    ldrb w9, [x19, #CB_ARCH]
    mov w10, #(REGULAR + 1)
    cmp w9, #0
    csel w9, w10, w9, eq
    ADR x10, Ls_push
    ldr w1, [x10, w9, uxtw #2]
    fmov s0, #1.0
    fmov s1, #1.0
    bl Lcsay
4:  ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    fadd d0, d0, d8
    fadd d1, d1, d10
    fadd d2, d2, d9
    stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
    ARCHOF x19
    cbz x9, 9f
    ldr s0, [x9, #AR_HOT]
    fcmp s0, #0.0
    b.eq 9f
    mov x0, x19
    mov x1, #1
    LDG w2, Ldm_hot
    bl _land_bite_as
9:  LEAVE

; contacts(x19 EN*): SulfurCube.doPush: a hot one hurts every mob it touches, in the order they joined
.set TOUCH_CAP, 64
Lcontacts:
    ARCHOF x19
    cbz x9, 1f
    ldr s0, [x9, #AR_HOT]
    fcmp s0, #0.0
    b.ne 2f
1:  ret
2:  ENTER 48 + TOUCH_CAP*8
    fmov s8, s0
    movi d0, #0
    movi d1, #0
    bl Lboxed
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    add x2, sp, #48
    mov w3, #TOUCH_CAP
    bl _ent_in_box
    mov w21, w0
    add x22, sp, #48
3:  cbz w21, 9f
    sub w21, w21, #1
    ldr x0, [x22], #8
    cmp x0, x19
    b.eq 3b
    ldr w9, [x0, #EN_FLAGS]
    tbz w9, #0, 3b
    ldr x9, [x0, #EN_AI]                ; mobs only
    cbz x9, 3b
    LDG w1, Ldm_hot
    fmov s0, s8
    mov x2, #0
    bl _ent_hurt
    b 3b
9:  LEAVE
; boxed(x19 EN*, d0 sideways, d1 up and down): f64[6] at the caller's sp: its box, grown by that. Leaf
Lboxed:
    ldp d2, d3, [x19, #EN_POS]
    ldr d4, [x19, #EN_POS+16]
    ldp s16, s17, [x19, #EN_WIDTH]
    fcvt d16, s16
    fcvt d17, s17
    fmov d18, #0.5
    fmul d16, d16, d18
    fadd d16, d16, d0
    fadd d6, d3, d17
    fadd d6, d6, d1
    fsub d3, d3, d1
    fadd d5, d2, d16
    fsub d2, d2, d16
    fadd d7, d4, d16
    fsub d4, d4, d16
    stp d2, d3, [sp]
    stp d4, d5, [sp, #16]
    stp d6, d7, [sp, #32]
    ret

; power(x19 EN*): primeWhenOnPoweredPosition: with TNT inside, a powered block lights it
Lpower:
    ARCHOF x19
    cbz x9, 1f
    ldr w9, [x9, #AR_FUSE]
    cbz w9, 1f
    ldr w9, [x19, #LD_D2]
    cmp w9, #0
    b.le 2f
1:  ret
2:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    ldr x0, [x19, #EN_LEVEL]
    bl _blk_signal
    cbz w0, 3f
    mov x0, x19
    mov w1, #0
    bl _cube_prime
3:  ldp x29, x30, [sp], #16
    ret

; seek(x19 EN*, x20 AI*): Mob.aiStep's pickups: a grown empty one swallows the first thing it touches; the nearest other one
; within 8 blocks is where its goal goes next tick
.set SEEK_CAP, 200
Lseek:
    str wzr, [x20, #CU_SEEN]
    ldr w9, [x19, #EN_FLAGS]
    ldr w10, [x19, #CB_BODY]
    ldr w11, [x19, #CB_TIMER]
    tst w9, #EF2_BABY
    ccmp w10, #0, #0, eq
    ccmp w11, #0, #0, eq
    b.le 1f
    ret
1:  ENTER 48 + SEEK_CAP*8
    fmov d0, #8.0
    fmov d1, #8.0
    bl Lboxed
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    add x2, sp, #48
    mov w3, #SEEK_CAP
    bl _ent_in_box
    mov w21, w0
    add x22, sp, #48
    mov x23, #0                         ; the nearest
    MOV64 x9, 0x7ff0000000000000
    fmov d8, x9
2:  cbz w21, 7f
    sub w21, w21, #1
    ldr x24, [x22], #8
    mov x0, x19
    mov x1, x24
    bl _land_loose
    cbz w0, 2b
    LDG w0, Lt_food
    ldr w1, [x24, #EN_STACK+SK_ITEM]
    bl _tag_has
    cbz w0, 2b
    ldp d0, d1, [x24, #EN_POS]
    ldr d2, [x24, #EN_POS+16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d16, d0, d3
    fsub d17, d1, d4
    fsub d18, d2, d5
    ADR x9, _passive_mob_griefing
    ldr w9, [x9]
    cbz w9, 3f
    ldp s6, s7, [x19, #EN_WIDTH]        ; their boxes, its own grown by 1 sideways
    ldp s20, s21, [x24, #EN_WIDTH]
    fcvt d6, s6
    fcvt d7, s7
    fcvt d20, s20
    fcvt d21, s21
    fadd d6, d6, d20
    fmov d19, #0.5
    fmul d6, d6, d19
    fmov d19, #1.0
    fadd d6, d6, d19
    fabs d19, d16
    fcmp d19, d6
    b.pl 3f
    fabs d19, d18
    fcmp d19, d6
    b.pl 3f
    fcmp d17, d7
    b.pl 3f
    fneg d21, d21
    fcmp d17, d21
    b.gt 8f
3:  fmul d16, d16, d16
    fmul d17, d17, d17
    fmul d18, d18, d18
    fadd d16, d16, d17
    fadd d16, d16, d18
    fcmp d16, d8
    b.pl 2b
    fmov d8, d16
    mov x23, x24
    b 2b
7:  cbz x23, 9f
    ldp d0, d1, [x23, #EN_POS]
    ldr d2, [x23, #EN_POS+16]
    LSTP d0, d1, x20, CU_POINT
    str d2, [x20, #CU_POINT+16]
    mov w9, #1
    str w9, [x20, #CU_SEEN]
9:  LEAVE
8:  mov x0, x24
    mov x1, x19
    bl _land_picked
    mov x0, x19
    add x1, x24, #EN_STACK
    bl Lswallow
    ldr w9, [x24, #EN_STACK+SK_COUNT]
    subs w9, w9, #1
    str w9, [x24, #EN_STACK+SK_COUNT]
    b.gt 81f
    mov x0, x24
    bl _ent_remove
81: CSAY Ls_absorb
    LEAVE

; split(EN*), when the dead body goes: two young ones out of a big one that was not lit. They take its name, effects and
; flags (conversion.rs common)
Lsplit:
    ENTER
    mov x19, x0
    ldr w22, [x19, #LD_D1]
    ldr w9, [x19, #LD_D2]
    cmp w22, #1
    ccmp w9, #0, #0, gt
    b.gt 9f
    cmp w22, #1
    b.le 9f
    lsr w22, w22, #1
    mov w21, #0
1:  ldr s0, [x19, #EN_WIDTH]
    fmov s1, #0.5
    fmul s0, s0, s1
    scvtf s2, w21
    fsub s2, s2, s1
    fneg s3, s1
    fmul s2, s2, s0
    fmul s3, s3, s0
    fcvt d4, s2
    fcvt d5, s1
    fcvt d6, s3
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fadd d0, d0, d4
    fadd d1, d1, d5
    fadd d2, d2, d6
    ldr x0, [x19, #EN_LEVEL]
    ldr w1, [x19, #EN_TYPE]
    bl _ent_spawn
    mov x20, x0
    cbz x0, 2f
    bl _land_new
    ldr w9, [x19, #EN_ABSORB]           ; ConversionType.convertCommon
    str w9, [x20, #EN_ABSORB]
    ldr w9, [x19, #EN_INVUL]
    str w9, [x20, #EN_INVUL]
    add x9, x19, #E_EFF
    add x10, x20, #E_EFF
    LDW w11, x19, E_NEFF
    STW w11, x20, E_NEFF
.irp o, 0, 32, 64, 96
    ldp q0, q1, [x9, #\o]
    stp q0, q1, [x10, #\o]
.endr
    ldr w9, [x19, #EN_FLAGS]
    ldrh w12, [x19, #LX_BITS]
    tst w12, #LXB_KEPT                  ; not what its block did
    and w11, w9, #~EF2_PERSIST
    csel w9, w9, w11, eq
    ldr w10, [x20, #EN_FLAGS]
    mov w11, #(EF2_PERSIST | EF2_NOGRAV)
    and w9, w9, w11
    orr w10, w10, w9
    str w10, [x20, #EN_FLAGS]
    ldr w9, [x19, #E_PF]
    ldr w10, [x20, #E_PF]
    mov w11, #(PF_NOAI | PF_INVULN | PF_SILENT)
    and w9, w9, w11
    orr w10, w10, w9
    str w10, [x20, #E_PF]
    ldr w9, [x19, #LD_FLAGS]
    and w9, w9, #LDF_LEFT
    ldr w10, [x20, #LD_FLAGS]
    orr w10, w10, w9
    str w10, [x20, #LD_FLAGS]
    mov x0, x20
    mov w1, w22
    mov w2, #1
    bl Lsize
    mov x0, x19
    mov x1, x20
    bl _name_copy
2:  LFLOAT                              ; its yaw; the draw comes even when there was no room
    mov w9, #360
    scvtf s1, w9
    fmul s0, s0, s1
    cbz x20, 3f
    str s0, [x20, #EN_YAW]
    str s0, [x20, #EN_HEADYAW]
    str s0, [x20, #EN_BODYYAW]
    str s0, [x20, #EN_PYAW]
    str s0, [x20, #EN_PHEADYAW]
    str s0, [x20, #EN_PBODYYAW]
3:  add w21, w21, #1
    cmp w21, #2
    b.ne 1b
9:  LEAVE

; ---------------------------------------------------------------- blows
; hurt(EN*, w1 damage type, s0 amount, x2 attacker) -> w0 1 go on, 2 shrugged off but it counts as a hit; s0 stays:
; SulfurCube.hurtServer. Which projectile it was is not known here: one on fire does not light it, and it flies away from
; the shooter instead of along the shot
Lhurt:
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    fmov s8, s0
    bl Ladopt
    ldr w9, [x19, #CB_BODY]
    cbz w9, 8f
    LDG w0, Lt_fire
    mov w1, w20
    bl _tag_has
    mov w1, #0
    cbnz w0, 1f
    LDG w0, Lt_blast
    mov w1, w20
    bl _tag_has
    mov w1, #1
    cbz w0, 2f
1:  mov x0, x19
    bl _cube_prime
2:  LDG w0, Lt_immune
    mov w1, w20
    bl _tag_has
    cbz w0, 8f
    LDG w0, Lt_noknock
    mov w1, w20
    bl _tag_has
    cbnz w0, 7f
    cbz x21, 3f
    ADR x9, Lblow
    ldr x10, [x19, #EN_LEVEL]
    ldr x10, [x10, #LVL_TIME]
    stp x19, x21, [x9, #LB_WHO]
    str x10, [x9, #LB_TIME]
    str s8, [x9, #LB_DMG]
    fmov s0, #1.0
    mov w1, #1
    bl Llaunch
    b 7f
3:  ADR x9, Lblow                       ; a fall, a cactus: LivingEntity.knockback without a direction
    str xzr, [x9, #LB_WHO]
    LFS s0, 0x3ecccccd
    fcvt d0, s0
    movi d1, #0
    movi d2, #0
    mov x0, x19
    bl _ent_knockback
7:  fmov s0, s8
    mov w0, #2
    LEAVE
8:  fmov s0, s8
    mov w0, #1
    LEAVE

; launch(x19 EN*, s0 effect scale, w1 1 = the attacker's aim counts): Lblow sends it flying: SulfurCube.knockback
Llaunch:
    ENTER CL_SIZE + 32
    ADR x20, Lblow
    ARCHOF x19
    cbz x9, 9f
    ldp w10, w11, [x9, #AR_HPOW]
    stp w10, w11, [sp, #CL_H0]
    LDW w10, x19, E_KBRES
    fmov s1, w10
    fmov s2, #1.0
    fmov s3, #-2.0
    fmaxnm s1, s1, s3
    fminnm s1, s1, s2
    ldr s2, [x20, #LB_DMG]
    stp s1, s2, [sp, #CL_RES]
    ldr s3, [x19, #EN_HEIGHT]
    stp s0, s3, [sp, #CL_EFFECT]
    str w1, [sp, #CL_AIMED]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    stp d0, d1, [sp, #CL_POS]
    str d2, [sp, #CL_POS+16]
    fcvt d3, s3
    fmov d4, #0.5
    fmul d3, d3, d4
    fadd d1, d1, d3
    stp d0, d1, [sp, #CL_CENTER]
    str d2, [sp, #CL_CENTER+16]
    ldr x21, [x20, #LB_BY]
    cmp x21, #1
    b.ne 1f
    ADR x9, _ai_player
    ldp d0, d1, [x9, #PV_POS]
    ldr d2, [x9, #PV_POS+16]
    ldr d3, [x9, #PV_EYEY]
    ldr s4, [x9, #PV_PITCH]
    ldr s5, [x9, #PV_YAW]
    b 2f
1:  ldp d0, d1, [x21, #EN_POS]
    ldr d2, [x21, #EN_POS+16]
    LDW w9, x21, 764                    ; E_EYE
    fmov s3, w9
    fcvt d3, s3
    fadd d3, d1, d3
    ldr s4, [x21, #EN_PITCH]
    ldr s5, [x21, #EN_YAW]
2:  stp d0, d1, [sp, #CL_FEET]
    str d2, [sp, #CL_FEET+16]
    add x9, sp, #CL_EYE
    stp d0, d3, [x9]
    str d2, [x9, #16]
    ldr d6, [x19, #EN_POS]
    ldr d7, [x19, #EN_POS+16]
    fsub d0, d0, d6
    fsub d2, d2, d7
    stp d0, d2, [sp, #CL_DIR]
    fmov s0, s4
    fmov s1, s5
    add x0, sp, #CL_LOOK
    bl _land_view
    mov x0, sp
    add x1, sp, #CL_SIZE
    bl _cube_launch
    add x9, sp, #CL_SIZE
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    ldp d3, d4, [x19, #EN_VEL]
    ldr d5, [x19, #EN_VEL+16]
    fadd d3, d3, d0
    fadd d4, d4, d1
    fadd d5, d5, d2
    stp d3, d4, [x19, #EN_VEL]
    str d5, [x19, #EN_VEL+16]
    mov w9, #1
    strb w9, [x19, #CB_HIT]
9:  LEAVE

; norm(d0-d2) -> d0-d2 of length 1, or 0 when it is shorter than 1.0e-5f. Leaf, d3-d6
Lnorm:
    fmul d3, d0, d0
    fmul d4, d1, d1
    fmul d5, d2, d2
    fadd d3, d3, d4
    fadd d3, d3, d5
    fsqrt d3, d3
    LFS s4, 0x3727c5ac
    fcvt d4, s4
    fcmp d3, d4
    fdiv d0, d0, d3
    fdiv d1, d1, d3
    fdiv d2, d2, d3
    movi d5, #0
    fcsel d0, d5, d0, mi
    fcsel d1, d5, d1, mi
    fcsel d2, d5, d2, mi
    ret
; turn(s0 x, s1 y, d2 radians) -> s0, s1: Vec2.rotate
Lturn:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp s0, s1, [sp, #16]
    str d2, [sp, #24]
    fmov d0, d2
    bl _jm_cos
    str s0, [sp, #32]
    ldr d0, [sp, #24]
    bl _jm_sin
    fmov s3, s0
    ldr s2, [sp, #32]
    ldp s4, s5, [sp, #16]
    fmul s0, s4, s2
    fmul s6, s5, s3
    fsub s0, s0, s6
    fmul s1, s5, s2
    fmul s6, s4, s3
    fadd s1, s1, s6
    ldp x29, x30, [sp], #48
    ret

; _cube_launch(const CL*, f64 out[3]): sulfur_cube.rs launch: what a blow adds to the motion of a cube with a block: turned
; by where the attacker aims and by the difference in height
FN _cube_launch
    ENTER
    mov x19, x0
    mov x20, x1
    ldp d0, d1, [x19, #CL_DIR]
    fcvt s8, d0
    fcvt s9, d1
    ldp s10, s11, [x19, #CL_H0]
    ldr w9, [x19, #CL_AIMED]
    cbz w9, 3f
    ldp d0, d1, [x19, #CL_LOOK]
    ldr d2, [x19, #CL_LOOK+16]
    bl Lnorm
    fmov d12, d0
    fmov d13, d1
    fmov d14, d2
    movi d3, #0
    bl Ltowards
    fmul d3, d12, d2                    ; applyHorizontalHitAngleScale, 1.6
    fmul d4, d14, d0
    fsub d3, d3, d4
    fmul d4, d12, d0
    fmul d5, d14, d2
    fadd d1, d4, d5
    fmov d0, d3
    bl _proj_atan2
    fcvt s0, d0
    LFS s1, 0x3fcccccd
    fmul s0, s0, s1
    fcvt d2, s0
    fmov s0, s8
    fmov s1, s9
    bl Lturn
    fmov s8, s0
    fmov s9, s1
    ldr s0, [x19, #CL_HEIGHT]           ; applyVerticalHitAnglePowerTransfer, 0.5
    fmov s1, #0.5
    fmul s0, s1, s0
    fcvt d15, s0
    fmov d3, d15
    bl Ltowards
    fmov d12, d1                        ; the top's height as it sees it
    fneg d3, d15
    bl Ltowards
    fsub d0, d13, d12
    fsub d1, d1, d12
    fdiv d0, d0, d1
    fmov d2, #-1.0
    fcmp d0, #0.0
    b.mi 1f
    fmov d2, #1.0
    fcmp d0, d2
    b.gt 1f
    fadd d0, d0, d0
    fmov d2, #-1.0
    fadd d2, d2, d0
1:  fcvt s0, d2
    fmov s1, #0.5
    fmul s1, s0, s1
    fabs s1, s1
    fcmp s0, #0.0
    fneg s2, s1
    fcsel s1, s2, s1, mi
    fmov s2, #1.0
    fsub s3, s2, s1
    fmul s10, s10, s3
    fadd s3, s2, s1
    fmul s11, s11, s3
3:  ldp d0, d1, [x19, #CL_POS]          ; applyVerticalPositionAnglePowerRotation, feet to feet, 0.8
    ldr d2, [x19, #CL_POS+16]
    ldp d3, d4, [x19, #CL_FEET]
    ldr d5, [x19, #CL_FEET+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d2, d2, d2
    fadd d0, d0, d2
    fneg d3, d1
    fsqrt d1, d0
    fmov d0, d3
    bl _proj_atan2
    fcvt s0, d0
    fneg s0, s0
    LFS s1, 0x3f4ccccd
    fmul s0, s0, s1
    fcvt d2, s0
    fmov s0, s10
    fmov s1, s11
    bl Lturn
    ldp s2, s3, [x19, #CL_H0]           ; not more than the archetype has
    movi d6, #0
    fabs s4, s0
    fdiv s4, s4, s2
    fcmp s2, #0.0
    fcsel s4, s4, s6, gt
    fabs s5, s1
    fdiv s5, s5, s3
    fcmp s3, #0.0
    fcsel s5, s5, s6, gt
    fmaxnm s4, s4, s5
    fmov s6, #1.0
    fcmp s4, s6
    b.le 4f
    fdiv s4, s6, s4
    fmul s0, s0, s4
    fmul s1, s1, s4
4:  ldp s2, s3, [x19, #CL_RES]
    fsqrt s3, s3
    ldr s4, [x19, #CL_EFFECT]
    fmul s3, s3, s4
    fmul s0, s0, s3
    fmul s1, s1, s3
    fsub s2, s6, s2
    fmul s0, s0, s2
    fmul s1, s1, s2
    LFS s2, 0x3ecccccd
    fmul s0, s0, s2
    mov w9, #128
    scvtf s2, w9
    fneg s3, s2
    fmaxnm s0, s0, s3
    fminnm s0, s0, s2
    fmaxnm s1, s1, s3
    fminnm s1, s1, s2
    fcvt d10, s0
    fcvt d11, s1
    fcvt d0, s8
    movi d1, #0
    fcvt d2, s9
    bl Lnorm
    fmul d0, d0, d10
    fmul d2, d2, d10
    fneg d0, d0
    fneg d2, d2
    LFD d1, 0x3ff3333333333333          ; 1.2
    fmul d1, d11, d1
    stp d0, d1, [x20]
    str d2, [x20, #16]
    LEAVE
; towards(x19 CL*, d3 above the middle) -> d0-d2: the direction from the eye to there
Ltowards:
    ldp d0, d1, [x19, #CL_CENTER]
    ldr d2, [x19, #CL_CENTER+16]
    add x9, x19, #CL_EYE
    ldp d4, d5, [x9]
    ldr d6, [x9, #16]
    fadd d1, d1, d3
    fsub d0, d0, d4
    fsub d1, d1, d5
    fsub d2, d2, d6
    b Lnorm

; what entity.s and explode.s ask for one with PF_ARCH
; _cube_physics(EN*) -> s0 bounciness, s1 friction modifier, s2 air drag modifier. Leaf
FN _cube_physics
    ARCHOF x0
    ldp s0, s1, [x9, #AR_BOUNCE]
    ldr s2, [x9, #AR_DRAG]
    ret
; _cube_blast(EN*) -> d0 explosion knockback resistance. Leaf
FN _cube_blast
    ARCHOF x0
    ldr s0, [x9, #AR_KB]
    fcvt d0, s0
    ret
; _cube_knock(EN*, d0 power) -> w0 1 done: the additional push of who just hit it, for sprinting or an enchantment
FN _cube_knock
    ADR x9, Lblow
    ldp x10, x11, [x9, #LB_WHO]
    cmp x10, x0
    ccmp x11, #0, #4, eq
    b.eq 8f
    ldr x10, [x0, #EN_LEVEL]
    ldr x10, [x10, #LVL_TIME]
    ldr x11, [x9, #LB_TIME]
    cmp x10, x11
    b.ne 8f
    ENTER
    mov x19, x0
    fcvt s0, d0
    fmov s1, #0.25
    fmul s0, s0, s1
    mov w1, #0
    bl Llaunch
    mov w0, #1
    LEAVE
8:  mov w0, #0
    ret
; _lead_cube(EN*) -> w0 1 with a block in it: lead.s. Leaf
FN _lead_cube
    ldr w9, [x0, #LD_FLAGS]
    tst w9, #LDF_A
    cset w0, ne
    ret

; ---------------------------------------------------------------- clicks, dispensers, buckets
; click(EN*, w1 item, LVL*, SK*) -> PR_*: SulfurCube.mobInteract
Lclick:
    ENTER
    mov x19, x0
    mov w20, w1
    mov x22, x3
    bl Ladopt
    cbz w20, 8f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.eq 2f
    mov w0, w20                         ; slime balls grow it up by a tenth
    bl Lfood
    cbz w0, 8f
    ldrh w9, [x19, #LX_BITS]
    tst w9, #LXB_LOCKED
    b.ne 8f
    ldr w9, [x19, #LX_AGE]
    neg w9, w9
    mov w10, #20
    sdiv w9, w9, w10
    scvtf s0, w9
    LFS s1, 0x3dcccccd
    fmul s0, s0, s1
    fcvtzs w1, s0
    mov w2, #0
    mov x0, x19
    bl _land_age_up
    CSAY Ls_eat
1:  mov w0, #PR_CONSUMED
    LEAVE
2:  ldr w9, [x19, #LD_D2]
    cmp w9, #0
    b.gt 8f
    LDG w21, Li_flint
    LDG w10, Li_charge
    cmp w20, w21
    ccmp w20, w10, #4, ne
    b.ne 4f
    ARCHOF x19
    cbz x9, 4f
    ldr w9, [x9, #AR_FUSE]
    cbz w9, 4f
    mov x0, x19
    mov w1, #0
    bl _cube_prime
    cbnz w0, 3f
    CSTR x0, "block.minecraft.tnt.disabled"
    bl _lang_get
    cbz x0, 8f
    bl _ui_action
    b 8f
3:  cmp w20, w21
    b.ne 1b
    mov w0, #PR_TOOL
    LEAVE
4:  LDG w9, Li_shears
    cmp w20, w9
    b.ne 5f
    ldr w9, [x19, #CB_BODY]
    cbz w9, 8f
    mov w1, #1
    bl Leject
    mov w9, #PICKUP_WAIT
    str w9, [x19, #CB_TIMER]
    CSAY Ls_eject
    ldr x0, [x19, #EN_LEVEL]
    mov w1, #GE_shear
    mov x2, #1
    mov x3, #0
    mov w4, #-1
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _ge_post
    mov w0, #PR_TOOL
    LEAVE
5:  LDG w0, Lt_food
    mov w1, w20
    bl _tag_has
    cbz w0, 6f
    ldr w9, [x19, #CB_BODY]             ; not the same again
    cmp w9, w20
    b.eq 8f
    mov w1, #1
    bl Leject
    mov x1, x22
    bl Lswallow
    CSAY Ls_absorb
    mov w1, #GE_entity_interact
    bl Ltold
    b 1b
6:  LDG w9, Li_bucket
    cmp w20, w9
    b.ne 8f
    bl Lfill
    mov w0, #PR_SWAPPED
    LEAVE
8:  mov w0, #PR_PASS
    LEAVE

; _cube_takes(EN*, w1 item) -> w0 1: a grown cube that is not lit and has something else or nothing inside: a dispenser asks
FN _cube_takes
    ldr w9, [x0, #EN_TYPE]
    ADR x10, _land_sulfur_cube
    ldr w10, [x10, #LS_TYPE]
    cmp w9, w10
    b.ne 1f
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.ne 1f
    ldr w9, [x0, #LD_D2]
    cmp w9, #0
    b.gt 1f
    LLDP w9, w10, x0, BODY
    cmp w10, #0
    csel w9, w9, wzr, gt
    cmp w9, w1
    b.eq 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    bl _land_new
    LDG w0, Lt_food
    ldr w1, [sp, #16]
    ldp x29, x30, [sp], #32
    b _tag_has
1:  mov w0, #0
    ret
; _cube_feed(EN*, const SK*): a dispenser gives it one of that; what it had falls out
FN _cube_feed
    ENTER
    mov x19, x0
    mov x20, x1
    bl Ladopt
    mov w1, #0
    bl Leject
    mov x1, x20
    bl Lswallow
    ldrh w9, [x19, #LX_BITS]            ; it stays for good from now on
    and w9, w9, #~LXB_KEPT
    strh w9, [x19, #LX_BITS]
    mov w1, #GE_unequip
    bl Ltold
    LSAY x19, Ls_absorb
    LEAVE
; _cube_ignite(EN*) -> w0 1: flint and steel out of a dispenser lit the TNT in it
FN _cube_ignite
    ldr w9, [x0, #EN_TYPE]
    ADR x10, _land_sulfur_cube
    ldr w10, [x10, #LS_TYPE]
    cmp w9, w10
    b.ne 1f
    ENTER
    bl _land_new
    mov x19, x0
    bl Ladopt
    mov x0, x19
    mov w1, #0
    bl _cube_prime
    LEAVE
1:  mov w0, #0
    ret
; shear(EN*, LVL*) -> w0 1: by a dispenser
Lshear:
    ENTER
    mov x19, x0
    bl Ladopt
    mov w0, #0
    ldr w9, [x19, #CB_BODY]
    cbz w9, 9f
    mov w1, #0
    bl Leject
    mov w1, #GE_unequip
    bl Ltold
    mov w9, #PICKUP_WAIT
    str w9, [x19, #CB_TIMER]
    LSAY x19, Ls_eject
    mov w0, #1
9:  LEAVE

; fill(x19 EN*): Bucketable.bucketMobPickup: it goes into _passive_give as a bucket with what it is
Lfill:
    ENTER 96                            ; NW at sp, NV at sp + 32
    CSAY Ls_fill
    mov x20, sp
    mov x0, x20
    bl _nbtw_init
    mov x0, x20
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x20
    CSTR x1, "minecraft:custom_name"
    mov x2, x19
    bl _name_put                        ; nothing without a name
    mov x0, x20
    CSTR x1, "minecraft:bucket_entity_data"
    bl _nbtw_begin
    ldr s0, [x19, #EN_HEALTH]
    mov x0, x20
    CSTR x1, "Health"
    bl _nbtw_float
.macro BFLAG key, off, bits             ; only when set
    ldr w9, [x19, #\off]
    mov w10, #\bits
    tst w9, w10
    b.eq 7f
    mov x0, x20
    CSTR x1, "\key"
    mov w2, #1
    bl _nbtw_byte
7:
.endm
    BFLAG "NoAI", E_PF, PF_NOAI
    BFLAG "Silent", E_PF, PF_SILENT
    BFLAG "NoGravity", EN_FLAGS, EF2_NOGRAV
    BFLAG "Glowing", EN_FLAGS, EF2_GLOWING
    BFLAG "Invulnerable", E_PF, PF_INVULN
    ldrb w9, [x19, #CB_BUCKET]          ; one from a bucket or with a block has EF2_PERSIST for that alone
    ldrh w10, [x19, #LX_BITS]
    and w10, w10, #LXB_KEPT
    orr w9, w9, w10
    cbnz w9, 1f
    BFLAG "PersistenceRequired", EN_FLAGS, EF2_PERSIST
1:  ldrsw x2, [x19, #LX_AGE]
    LNUM _nbtw_int, "age"
    ldrh w2, [x19, #LX_BITS]
    and w2, w2, #LXB_LOCKED
    LNUM _nbtw_byte, "age_locked"
    mov x0, x20
    bl _nbtw_end
    ldr w9, [x19, #CB_BODY]
    cbz w9, 2f
    mov x0, x20
    CSTR x1, "minecraft:sulfur_cube_content"
    bl _nbtw_begin
    CSTR x0, "minecraft:item"
    ldr w1, [x19, #CB_BODY]
    bl _reg_name
    mov x2, x0
    mov x0, x20
    CSTR x1, "id"
    bl _nbtw_string
    mov x0, x20
    bl _nbtw_end
2:  mov x0, x20
    bl _nbtw_end
    ldp x1, x2, [x20, #NW_BUF]
    add x0, sp, #32
    bl _nbtr_root
    mov w22, w0
    ADR x0, _passive_give
    LDG w1, Li_full
    mov w2, #1
    bl _item_set
    cbz w22, 3f
    ADR x0, _passive_give
    add x1, sp, #32
    bl _item_comp_set
3:  mov x0, x20
    bl _nbtw_free
    mov x0, x19
    mov w1, #1
    bl _lead_drop
    mov x0, x19
    bl _ent_remove
    LEAVE

; frombucket(EN*, const SK*): let out of a bucket, after its finalizeSpawn: MobBucketItem.spawn. Its size stays as that
; made it, even with a young one's age (dispenser.rs mob_placed)
Lfrombucket:
    ENTER 176                           ; NV of a component at sp, a field at sp + 48, a stack at sp + 96
    mov x19, x0
    mov x20, x1
    mov w9, #1
    strb w9, [x19, #CB_BUCKET]
    ldr w21, [x19, #LD_D1]
    mov w22, #0                         ; age, locked
    mov w23, #0
    cbz x20, 6f
    mov x0, x20
    CSTR x1, "minecraft:sulfur_cube_content"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #TAG_COMPOUND
    b.ne 1f
    mov x0, sp
    CSTR x1, "id"
    add x2, sp, #48
    bl Lfield
    cmp w0, #TAG_STRING
    b.ne 1f
    add x0, sp, #48
    add x1, sp, #96
    mov x2, #80
    bl _nbtr_str
    cmp w0, #0
    b.le 1f
    add x0, sp, #96
    bl _item_find
    tbnz w0, #31, 1f
    mov w24, w0
    add x0, x19, #BODY
    bl _item_clear
    add x0, x19, #BODY
    mov w1, w24
    mov w2, #1
    bl _item_set
1:  mov x0, x19
    mov x1, x20
    bl _name_from_item
    mov x0, x20
    CSTR x1, "minecraft:bucket_entity_data"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #TAG_COMPOUND
    b.ne 6f
    mov x0, sp
    CSTR x1, "age"
    mov w2, #0
    bl _land_nbt_int
    mov w22, w0
    mov x0, sp
    CSTR x1, "age_locked"
    mov w2, #0
    bl _land_nbt_int
    tst w0, #0xff
    cset w23, ne
.macro LFLAG key, off, bits
    mov x0, sp
    CSTR x1, "\key"
    mov w2, #-1000
    bl _land_nbt_int
    ldr w9, [x19, #\off]
    mov w10, #\bits
    bic w11, w9, w10
    orr w12, w9, w10
    cmp w0, #0
    csel w11, w12, w11, ne
    cmn w0, #1000
    csel w9, w9, w11, eq
    str w9, [x19, #\off]
.endm
    LFLAG "NoAI", E_PF, PF_NOAI
    LFLAG "Silent", E_PF, PF_SILENT
    LFLAG "NoGravity", EN_FLAGS, EF2_NOGRAV
    LFLAG "Glowing", EN_FLAGS, EF2_GLOWING
    LFLAG "Invulnerable", E_PF, PF_INVULN
6:  ldrh w9, [x19, #LX_BITS]
    bfi w9, w23, #0, #1
    strh w9, [x19, #LX_BITS]
    mov x0, x19
    mov w1, w22
    bl _land_set_age
    mov x0, x19
    mov w1, w21
    mov w2, #0
    bl Lsize
    ldr s0, [x19, #EN_MAXHP]
    str s0, [x19, #EN_HEALTH]
    cbz x20, 7f
    mov x0, x20
    CSTR x1, "minecraft:bucket_entity_data"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #TAG_COMPOUND
    b.ne 7f
    mov x0, sp
    CSTR x1, "Health"
    add x2, sp, #48
    bl Lfield
    cbz w0, 7f
    add x0, sp, #48
    bl _nbtr_num
    fcvt s0, d0
    str s0, [x19, #EN_HEALTH]
7:  bl Ladopt
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x19, #EN_FLAGS]
    ldrh w9, [x19, #LX_BITS]
    and w9, w9, #~LXB_KEPT
    strh w9, [x19, #LX_BITS]
    LEAVE
; field(x0 const NV*, x1 key, x2 NV* out) -> w0 type, 0 without it
Lfield:
    mov x9, x0
    mov x0, x2
    mov x2, x1
    mov x1, x9
    b _nbtr_get

; ---------------------------------------------------------------- saving
Lwrite:
    ENTER
    mov x19, x0
    mov x20, x1
    ldrsw x2, [x19, #LD_D1]
    sub x2, x2, #1
    LNUM _nbtw_int, "Size"
    ldrb w2, [x19, #CB_GROUND]
    LNUM _nbtw_byte, "wasOnGround"
    ldrsw x2, [x19, #CB_TIMER]
    LNUM _nbtw_int, "pickup_timer"
    ldrb w2, [x19, #CB_BUCKET]
    LNUM _nbtw_byte, "from_bucket"
    ldrsw x2, [x19, #LD_D2]
    sub x2, x2, #1
    LNUM _nbtw_int, "fuse"
    LEAVE
; read(EN*, const NV*): the size comes before the health, which entsave.s cut to the limit of the smallest
Lread:
    ENTER 48
    mov x19, x0
    mov x20, x1
.macro RINT key, default=0
    mov x0, x20
    CSTR x1, "\key"
    mov w2, #\default
    bl _land_nbt_int
.endm
    RINT "Size"
    add w1, w0, #1
    mov x0, x19
    mov w2, #0
    bl Lsize
    ldr s8, [x19, #EN_MAXHP]
    mov x0, x20
    CSTR x1, "Health"
    mov x2, sp
    bl Lfield
    cbz w0, 1f
    mov x0, sp
    bl _nbtr_num
    fcvt s0, d0
    fminnm s8, s8, s0
1:  str s8, [x19, #EN_HEALTH]
    RINT "wasOnGround"
    tst w0, #0xff
    cset w0, ne
    strb w0, [x19, #CB_GROUND]
    RINT "pickup_timer"
    str w0, [x19, #CB_TIMER]
    RINT "from_bucket"
    tst w0, #0xff
    cset w0, ne
    strb w0, [x19, #CB_BUCKET]
    cbz w0, 2f
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x19, #EN_FLAGS]
2:  RINT "fuse", -1
    add w0, w0, #1
    str w0, [x19, #LD_D2]
    LEAVE
