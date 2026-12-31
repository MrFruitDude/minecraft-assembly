; Riding animals in our own worlds: what every mount shares. A ridden mount moves in its own tick (its species' module
; asks _mount_ridden in place of its AI); vehicle.s keeps who rides what and calls the _mount_ functions for a mob.
; Ported from reference/horizon crates/horizon-client/src/mobs/{equine,riders}.rs and game/mobs/mounts.rs.
; What is missing or simpler than there: docs/PARITY-vehicle.md.
.set VEH_DEFS_ONLY, 1
.include "../vehicle.s"
.set PASSIVE_DEFS_ONLY, 1
.include "../passive.s"
.include "stats.inc"

; MR: what a mount has besides its EN record: malloc'd, at E_MOUNT, freed with the entity
.set MR_SADDLE, 0               ; SK
.set MR_FWD, 32                 ; f32 the rider's keys: forward, to the left; its look
.set MR_LEFT, 36
.set MR_YAW, 40
.set MR_PITCH, 44
.set MR_JUMP, 48                ; f32 a jump that was let go and has not begun: 0.4..1
.set MR_FLAGS, 52               ; u32 MF_*
.set MR_STANDA, 56              ; f32 how far it is up on its hind legs, and a tick ago
.set MR_STANDO, 60
.set MR_EATA, 64                ; f32 the same for its head in the grass
.set MR_EATO, 68
.set MR_MOUTH, 72               ; f32 its mouth is open
.set MR_TRAVEL, 80              ; the E_TRAVEL it has when nobody steers it
.set MR_SIZE, 128
.set MF_RIDER, 1                ; the player has sat on it for a tick: the fields above are the player's
.set MF_SLIDE, 2                ; allowStandSliding: a jump lets it go on while it rears
; _mount_kind: u32 per entity type
.set MK_EQUINE, 1               ; AbstractHorse: with a saddle the player steers it, and it jumps
.set MK_REARS, 2
.set MK_WET, 4                  ; dismounts_underwater
.set MK_PASSIVE, 8              ; passive.s has it: P_* and U_*
.set MK_BODY, 16                ; what it wears is saved as "body", not as "chest"

DCONSTS
.zerofill __DATA,__common,_mount_kind,1024,2
.globl _mount_kind, _mount_seats
.zerofill __DATA,__common,_mount_seats,2048,3           ; f64 per type: how high its seat is
.zerofill __DATA,__bss,mt_stat,1024,2           ; u32 per type: STC_*
.zerofill __DATA,__bss,mt_ids,32,2
.set MI_SADDLE, 0                               ; i32 item
.set MI_SNDSADDLE, 4                            ; i32 sounds
.set MI_SNDJUMP, 8
.set MI_SNDLAND, 12
.set MI_SNDBLAND, 16
.zerofill __DATA,__bss,mt_oldfree,8,3
.zerofill __DATA,__bss,mt_olddeath,8,3
; the jump bar of the local player (LocalPlayer.jumpRidingTicks, jumpRidingScale, wasJumping)
.zerofill __DATA,__bss,mt_bar,16,2
.set MB_TICKS, 0                                ; i32
.set MB_SCALE, 4                                ; f32
.set MB_HELD, 8                                 ; u32

.section __DATA,__const
.p2align 3
; name, MK_*, seat as f32 widened (riders.rs base_attachment_at), statistic
.macro MOUNT name, kind, seat, stat
    .section __TEXT,__cstring,cstring_literals
Lmn\@: .asciz "minecraft:\name"
    .section __DATA,__const
    .quad Lmn\@
    .long \kind
    .float \seat
    .long \stat, 0
.endm
mt_types:
    MOUNT horse, MK_EQUINE|MK_REARS|MK_WET|MK_PASSIVE|MK_BODY, 1.44375, STC_HORSE_ONE_CM
    .quad 0
.text

; w\r = MK_* of EN \e. Clobbers x16, x17
.macro KIND r, e
    ldr w16, [\e, #EN_TYPE]
    and w16, w16, #255
    ADR x17, _mount_kind
    ldr \r, [x17, w16, uxtw #2]
.endm

; _mount_init(): once, from _veh_init
FN _mount_init
    ENTER
    ADR x19, mt_types
1:  ldr x0, [x19]
    cbz x0, 2f
    bl _ent_find
    cmp w0, #256
    b.hs 11f
    ldr w9, [x19, #8]
    ldr s0, [x19, #12]
    ldr w10, [x19, #16]
    ADR x11, _mount_kind
    str w9, [x11, w0, uxtw #2]
    fcvt d0, s0
    ADR x11, _mount_seats
    str d0, [x11, w0, uxtw #3]
    ADR x11, mt_stat
    str w10, [x11, w0, uxtw #2]
11: add x19, x19, #24
    b 1b
2:  ADR x20, mt_ids
    CSTR x0, "minecraft:saddle"
    bl _item_find
    str w0, [x20, #MI_SADDLE]
.irp n, 0,1,2,3
.if \n == 0
    CSTR x0, "minecraft:entity.horse.saddle"
.elseif \n == 1
    CSTR x0, "minecraft:entity.horse.jump"
.elseif \n == 2
    CSTR x0, "minecraft:entity.horse.land"
.else
    CSTR x0, "minecraft:entity.baby_horse.land"
.endif
    bl _snd_find
    str w0, [x20, #MI_SNDSADDLE+4*\n]
.endr
    ADR x9, _ent_g
    ldr x10, [x9, #G_FREEHOOK]
    ADR x11, Lfreed
    str x11, [x9, #G_FREEHOOK]
    ADR x9, mt_oldfree
    str x10, [x9]
    LEAVE

; _mount_deaths(): goes behind alive.s's death hook, once it is there. Leaf
FN _mount_deaths
    ADR x9, _ent_g
    ADR x10, mt_olddeath
    ldr x11, [x10]
    ldr x12, [x9, #G_DEATHHOOK]
    cbnz x11, 1f
    cbz x12, 1f
    str x12, [x10]
    ADR x13, Ldied
    str x13, [x9, #G_DEATHHOOK]
1:  ret

; _mount_rec(EN*) -> x0 its MR, made when it has none
FN _mount_rec
    ldr x9, [x0, #E_MOUNT]
    cbz x9, 1f
    mov x0, x9
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    mov x0, #1
    mov x1, #MR_SIZE
    bl _calloc
    cbnz x0, 2f
    CSTR x0, "mount: out of memory"
    bl _rt_panic
2:  str x0, [x19, #E_MOUNT]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lfreed(EN*): G_FREEHOOK
Lfreed:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ldr x20, [x0, #E_MOUNT]
    cbz x20, 1f
    ldr w0, [x0, #EN_ID]            ; its menu shows the saddle that goes now
    bl _sv_vehicle_gone
    str xzr, [x19, #E_MOUNT]
    mov x0, x20
    bl _item_clear
    mov x0, x20
    bl _free
1:  mov x0, x19
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ADR x9, mt_oldfree
    ldr x9, [x9]
    cbz x9, 2f
    br x9
2:  ret

; Ldied(EN*, w1 damage type, x2 attacker): G_DEATHHOOK: its saddle and what it wears fall down, whatever killed it
; (Mob.dropCustomDeathLoot: guaranteed drops)
Ldied:
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    ADR x9, mt_olddeath
    ldr x9, [x9]
    blr x9
    KIND w9, x19
    tst w9, #MK_BODY
    b.eq 5f
    ADR x9, _ent_g
    ldr w9, [x9, #G_LUTRULE]
    cbnz w9, 5f                     ; mob_drops is off
    ldr x0, [x19, #E_MOUNT]
    cbz x0, 4f
    bl Ldrop
4:  add x0, x19, #EN_EQUIP+4*32
    bl Ldrop
5:  LEAVE
; Ldrop(x19 EN*, x0 SK*): the stack falls to its feet
Ldrop:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _item_empty
    cbnz w0, 1f
    ldr x0, [x19, #EN_LEVEL]
    ldr x1, [sp, #16]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _ent_drop
    ldr x0, [sp, #16]
    bl _item_clear
1:  ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- what it is and has

; _mount_saddled(EN*) -> w0 1. Leaf, clobbers x9, w10
FN _mount_saddled
    ldr x9, [x0, #E_MOUNT]
    mov w0, #0
    cbz x9, 1f
    ldr w10, [x9, #MR_SADDLE+SK_ITEM]
    ldr w9, [x9, #MR_SADDLE+SK_COUNT]
    cmp w10, #0
    ccmp w9, #0, #4, ne
    cset w0, gt
1:  ret

; _mount_player(EN*) -> w0 1 when the player sits on it and has steered for a tick. Clobbers x9-x14
FN _mount_player
    ldr x9, [x0, #E_MOUNT]
    cbz x9, 1f
    ldr w9, [x9, #MR_FLAGS]
    tbz w9, #0, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr w9, [x0, #EN_ID]
    str w9, [sp, #16]
    MOV32 w0, PLAYER_ID
    bl _veh_of
    ldr w9, [sp, #16]
    cmp w0, w9
    cset w0, eq
    ldp x29, x30, [sp], #32
    ret
1:  mov w0, #0
    ret

; _mount_steered(EN*) -> w0 1 when the player decides where it goes (equine.rs controlled)
FN _mount_steered
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    KIND w9, x19
    mov w0, #0
    tst w9, #MK_EQUINE
    b.eq 1f
    mov x0, x19
    bl _mount_saddled
    cbz w0, 1f
    mov x0, x19
    bl _mount_player
1:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lclocks(x19 EN*) -> x9 where its i32 rearing ticks and u32 grazing are. The horse's are passive.s's. Leaf
.set CK_STAND, 0
.set CK_GRAZING, U_GRAZING-U_STAND
Lclocks:
    add x9, x19, #U_STAND
    ret

; ---------------------------------------------------------------- its own tick

; _mount_ridden(EN*) -> w0 1 when a rider steers it: the rider's keys are its input now, and its AI has no turn.
; equine.rs ridden_step, before the jump and the travel of LivingEntity.aiStep
FN _mount_ridden
    ENTER
    mov x19, x0
    ldr w9, [x0, #EN_FLAGS]
    tbz w9, #0, 9f                  ; EF2_ALIVE
    bl _mount_steered
    cbz w0, 9f
    ldr x20, [x19, #E_MOUNT]
    ; getRiddenRotation: it looks where the rider looks
    ldr s0, [x20, #MR_YAW]
    ldr s1, [x20, #MR_PITCH]
    fmov s2, #0.5
    fmul s1, s1, s2
    str s0, [x19, #EN_YAW]
    str s1, [x19, #EN_PITCH]
    str s0, [x19, #EN_BODYYAW]
    str s0, [x19, #EN_HEADYAW]
    ldr x9, [x19, #EN_AI]
    cbz x9, 1f
    mov x0, x19
    bl _nav_stop
1:  bl Lsteer
    ; it travels as a ridden one for this tick
    ldr x9, [x19, #E_TRAVEL]
    ADR x10, Ltravel
    cmp x9, x10
    b.eq 2f
    ldr x11, [x19, #EN_AI]
    cbz x11, 11f
    ldr w11, [x11, #AI_FLAGS]
    tst w11, #AIF_SEATED            ; it sits in a cart itself
    b.ne 2f
11: str x9, [x20, #MR_TRAVEL]
    str x10, [x19, #E_TRAVEL]
2:  mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; Lsteer(x19 EN*, x20 MR*): AbstractHorse.getRiddenInput, getRiddenSpeed and executeRidersJump
Lsteer:
    ENTER
    bl Lclocks
    ldr w21, [x9, #CK_STAND]
    ldr w22, [x19, #EN_FLAGS]
    ldr w23, [x20, #MR_FLAGS]
    ldr s8, [x20, #MR_JUMP]
    str wzr, [x19, #EN_MOVE+4]
    ; on the ground it does not walk while it rears, unless a jump lets it slide
    tbz w22, #1, 1f                 ; EF2_GROUND
    fcmp s8, #0.0
    b.ne 1f
    cmp w21, #0
    b.le 1f
    tst w23, #MF_SLIDE
    b.ne 1f
    str wzr, [x19, #EN_MOVE]
    str wzr, [x19, #EN_MOVE+8]
    LEAVE
1:  ldr s9, [x20, #MR_FWD]
    fcmp s9, #0.0
    b.gt 2f
    fmov s0, #0.25
    fmul s9, s9, s0
2:  bl Lspeed
    str s0, [x19, #EN_SPEED]
    ldr s0, [x20, #MR_LEFT]
    fmov s1, #0.5
    fmul s0, s0, s1
    str s0, [x19, #EN_MOVE]
    str s9, [x19, #EN_MOVE+8]
    tbz w22, #1, 9f
    fcmp s8, #0.0
    b.le 9f
    ; the jump: its strength times how long the key was held times the block's factor, and Jump Boost
    bl Lstrength
    fmul s10, s0, s8
    mov x0, x19
    bl _ent_jump_factor
    fmul s10, s10, s0
    ADR x9, _ent_g
    ldr w1, [x9, #G_XJUMP]
    mov x0, x19
    bl _ent_effect
    movi d0, #0
    tbnz w0, #31, 3f
    add w0, w0, #1
    scvtf s0, w0
    LITS s1, F_0_1
    fmul s0, s1, s0
3:  fadd s10, s10, s0
    fcvt d0, s10
    str d0, [x19, #EN_VEL+8]
    fcmp s9, #0.0
    b.le 4f
    ldr s0, [x19, #EN_YAW]
    LITS s1, F_RAD
    fmul s11, s0, s1
    fcvt d0, s11
    bl _jm_sin
    LITS s1, 0xbecccccd             ; -0.4
    fmul s0, s1, s0
    fmul s0, s0, s8
    fcvt d0, s0
    ldr d1, [x19, #EN_VEL]
    fadd d1, d1, d0
    str d1, [x19, #EN_VEL]
    fcvt d0, s11
    bl _jm_cos
    LITS s1, F_0_4
    fmul s0, s1, s0
    fmul s0, s0, s8
    fcvt d0, s0
    ldr d1, [x19, #EN_VEL+16]
    fadd d1, d1, d0
    str d1, [x19, #EN_VEL+16]
4:  str wzr, [x20, #MR_JUMP]
9:  LEAVE

; Lspeed(x19 EN*) -> s0 its movement speed, with what effects and /attribute do to it
Lspeed:
    ldr x9, [x19, #EN_AI]
    cbz x9, 1f
    ldr d0, [x9, #AI_SPEEDATTR]
    fcvt s0, d0
    ret
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr d0, [x19, #U_SPEED]
    mov x0, x19
    mov w1, #0
    bl _gc_attr_mob
    fcvt s0, d0
    ldp x29, x30, [sp], #16
    ret
; Lstrength(x19 EN*) -> s0 its jump strength
Lstrength:
    ldr d0, [x19, #U_JUMP]
    fcvt s0, d0
    ret

; Ltravel(EN*): E_TRAVEL while somebody steers it: a tenth of its speed in the air, and it steps up a whole block
; (living.rs flying_speed, max_up_step); then the rider's input is gone (drop_ridden_input)
Ltravel:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ldr x9, [x19, #E_MOUNT]
    ldr x9, [x9, #MR_TRAVEL]
    str x9, [x19, #E_TRAVEL]
    ldr w20, [x19, #E_STEP]
    fmov s0, w20
    fmov s1, #1.0
    fmaxnm s0, s0, s1
    str s0, [x19, #E_STEP]
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #(EF2_INWATER | EF2_INLAVA)
    b.eq 1f
    bl _ent_travel_fluid
    b 2f
1:  ldr s0, [x19, #EN_SPEED]
    LITS s1, F_0_1
    fmul s0, s0, s1
    bl _ent_travel_air_at
2:  str w20, [x19, #E_STEP]
    str wzr, [x19, #EN_MOVE]
    str wzr, [x19, #EN_MOVE+4]
    ldr w9, [x19, #EN_SPEED]
    str w9, [x19, #EN_MOVE+8]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _mount_anim(EN*): the end of its tick, after its rearing and grazing clocks went on: AbstractHorse.tick's animations and
; the end of allowStandSliding. equine.rs animate
FN _mount_anim
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl _mount_rec
    mov x10, x0
    bl Lclocks
    ldr w11, [x9, #CK_STAND]
    ldr w12, [x9, #CK_GRAZING]
    ldr s0, [x10, #MR_STANDA]
    ldr s1, [x10, #MR_EATA]
    stp s0, s0, [x10, #MR_STANDA]
    stp s1, s1, [x10, #MR_EATA]
    fmov s2, #1.0
    LITS s3, F_0_4
    LITS s4, F_0_05
    movi d5, #0
    cmp w11, #0
    b.le 1f
    str xzr, [x10, #MR_EATA]
    fsub s6, s2, s0
    fmul s6, s6, s3
    fadd s0, s0, s6
    fadd s0, s0, s4
    fminnm s0, s0, s2
    b 4f
1:  ldr w9, [x10, #MR_FLAGS]
    bic w9, w9, #MF_SLIDE
    str w9, [x10, #MR_FLAGS]
    cbz w12, 2f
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
3:  str s1, [x10, #MR_EATA]
    LITS s6, F_0_8
    fmul s6, s6, s0
    fmul s6, s6, s0
    fmul s6, s6, s0
    fsub s6, s6, s0
    LITS s7, F_0_6
    fmul s6, s6, s7
    fadd s0, s0, s6
    fsub s0, s0, s4
    fmaxnm s0, s0, s5
4:  str s0, [x10, #MR_STANDA]
    ldr s0, [x10, #MR_MOUTH]
    fmov s1, #30.0
    fdiv s1, s2, s1
    fsub s0, s0, s1
    fmaxnm s0, s0, s5
    str s0, [x10, #MR_MOUTH]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _mount_draw(EN*) -> w0 bit 0 saddled, bit 1 ridden; x1 its {standing, before, eating, before, mouth} or 0. For
; entmodel.s, which draws from its own copy
FN _mount_draw
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    bl _mount_saddled
    mov w20, w0
    ldr w0, [x19, #EN_ID]
    bl _veh_count
    cmp w0, #0
    cset w9, ne
    orr w0, w20, w9, lsl #1
    ldr x1, [x19, #E_MOUNT]
    add x9, x1, #MR_STANDA
    cmp x1, #0
    csel x1, x9, xzr, ne
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- the rider

; _mount_ride_tick(EN*, PL*) -> w0 1 while the player stays on it, 0 when it is no mount at all, 2 when the player gets
; off. Once a tick, before the mobs' turn (mounts.rs tick_mount_riding, charge_mount_jump). Fills in _veh_ride
FN _mount_ride_tick
    ENTER
    mov x19, x0
    mov x20, x1
    KIND w23, x19
    mov w0, #0
    cbz w23, 9f
    mov w0, #2
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 9f                  ; EF2_ALIVE
    tst w23, #MK_WET
    b.eq 1f
    ldr w9, [x20, #PL_FLAGS]
    tst w9, #PF_EYEWATER
    b.ne 9f
1:  mov x0, x19
    bl _mount_rec
    mov x21, x0
    mov x0, x19
    bl _mount_saddled
    tst w23, #MK_EQUINE
    csel w24, w0, wzr, ne           ; it jumps
    ldr w22, [x20, #PL_INPUT]
    movi d8, #0
    cbz w24, 2f
    ubfx w0, w22, #4, #1            ; IN_JUMP
    bl _mount_charge
    fmov s8, s0
    fcmp s8, #0.0
    b.le 2f
    ; onPlayerJump
    bl Lclocks
    mov w10, #20
    ldr w11, [x21, #MR_FLAGS]
    orr w11, w11, #MF_SLIDE
    str w11, [x21, #MR_FLAGS]
    tst w23, #MK_REARS
    b.eq 11f
    str w10, [x9, #CK_STAND]
    str wzr, [x9, #CK_GRAZING]
11: str s8, [x21, #MR_JUMP]
    ADR x9, mt_ids                  ; handleStartJump
    ldr w1, [x9, #MI_SNDJUMP]
    LITS s0, F_0_4
    bl Lplay
2:  ubfx w9, w22, #0, #1            ; forward, back, left, right
    ubfx w10, w22, #1, #1
    sub w9, w9, w10
    scvtf s0, w9
    ubfx w9, w22, #2, #1
    ubfx w10, w22, #3, #1
    sub w9, w9, w10
    scvtf s1, w9
    stp s0, s1, [x21, #MR_FWD]
    ldr s0, [x20, #PL_YAW]
    ldr s1, [x20, #PL_PITCH]
    stp s0, s1, [x21, #MR_YAW]
    ldr w9, [x21, #MR_FLAGS]
    orr w9, w9, #MF_RIDER
    str w9, [x21, #MR_FLAGS]
    ; for the HUD
    ADR x10, _veh_ride
    ldp s0, s1, [x19, #EN_HEALTH]
    stp s0, s1, [x10, #VR_HEALTH]
    ADR x9, mt_bar
    ldr s0, [x9, #MB_SCALE]
    movi d1, #0
    cmp w24, #0
    fcsel s0, s0, s1, ne
    str s0, [x10, #VR_JUMP]
    str w24, [x10, #VR_JUMPS]
    str wzr, [x10, #VR_COOLDOWN]
    mov w0, #1
9:  LEAVE

; _mount_charge(w0 the jump key) -> s0 0, or the strength 0.4..1 of a jump that was let go now. Leaf
FN _mount_charge
    ADR x9, mt_bar
    ldp w10, w11, [x9, #MB_TICKS]
    ldr w12, [x9, #MB_HELD]
    movi d0, #0
    tbz w10, #31, 1f
    add w10, w10, #1
    cmp w10, #0
    csel w11, wzr, w11, eq
1:  cbz w12, 3f
    cbnz w0, 2f
    ; let go
    fmov s1, w11
    MOV32 w13, 0x42c80000           ; 100
    fmov s2, w13
    fmul s1, s1, s2
    fcvtms w13, s1
    mov w10, #-10
    fmov s0, #1.0
    cmp w13, #90
    b.ge 4f
    LITS s1, F_0_4
    scvtf s2, w13
    fmul s2, s1, s2
    MOV32 w13, 0x42b40000           ; 90
    fmov s3, w13
    fdiv s2, s2, s3
    fadd s0, s1, s2
    b 4f
2:  ; held on
    add w10, w10, #1
    cmp w10, #10
    b.ge 21f
    scvtf s1, w10
    LITS s2, F_0_1
    fmul s1, s1, s2
    fmov w11, s1
    b 4f
21: sub w13, w10, #9
    scvtf s1, w13
    fmov s2, #2.0
    fdiv s1, s2, s1
    LITS s2, F_0_1
    fmul s1, s1, s2
    LITS s2, F_0_8
    fadd s1, s2, s1
    fmov w11, s1
    b 4f
3:  cbz w0, 4f
    mov w10, #0
    mov w11, #0
4:  stp w10, w11, [x9, #MB_TICKS]
    str w0, [x9, #MB_HELD]
    ret

; _mount_bar() -> s0 how far the jump bar is filled. Leaf
FN _mount_bar
    ADR x9, mt_bar
    ldr s0, [x9, #MB_SCALE]
    ret

; _mount_seat(EN*, double out[3]) -> w0 1, 0 when it is no mount: where a player sits on it now (seat_of, rear_offset)
FN _mount_seat
    ENTER 64
    mov x19, x0
    mov x21, x1
    KIND w22, x19
    cbz w22, 9f
    ldr w9, [x19, #EN_TYPE]
    ADR x10, _mount_seats
    ldr d1, [x10, w9, uxtw #3]
    ldr w9, [x19, #EN_FLAGS]
    fmov d0, #0.5
    fmov d2, #1.0
    tst w9, #EF2_BABY
    fcsel d8, d0, d2, ne            ; getAgeScale
    fmul d1, d1, d8
    movi d9, #0                     ; the seat has no z of its own here
    movi d10, #0
    movi d11, #0
    ldr x9, [x19, #E_MOUNT]
    cbz x9, 1f
    tst w22, #MK_REARS
    b.eq 1f
    ldr s0, [x9, #MR_STANDO]
    fcvt d0, s0
    LITD d2, Lp15
    fmul d2, d2, d0
    fmul d10, d2, d8
    LITD d2, Lm07
    fmul d2, d2, d0
    fmul d11, d2, d8
1:  ldp d2, d3, [x19, #EN_POS]
    fadd d12, d3, d1
    LITD d3, Lp6
    fsub d12, d12, d3
    fmov d13, d2
    ldr d14, [x19, #EN_POS+16]
    ; turned(attachment), then turned(rear offset), each added by itself
    fmov d0, d9
    bl Lturn
    fadd d13, d13, d0
    fadd d14, d14, d2
    fmov d0, d11
    bl Lturn
    fadd d0, d13, d0
    fadd d1, d12, d10
    fadd d2, d14, d2
    stp d0, d1, [x21]
    str d2, [x21, #16]
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE
.section __TEXT,__const
.p2align 3
Lp15:   .double 0.15
Lm07:   .double -0.7
.text
; Lturn(x19 EN*, d0 z) -> d0, d2: (0, z) turned with it: Vec3.yRot(-yaw)
Lturn:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str d0, [sp, #16]
    ldr s1, [x19, #EN_YAW]
    fneg s1, s1
    LITS s2, F_RAD
    fmul s1, s1, s2
    fcvt d0, s1
    str d0, [sp, #24]
    bl _jm_cos
    fcvt d0, s0
    str d0, [sp, #32]
    ldr d0, [sp, #24]
    bl _jm_sin
    fcvt d3, s0
    ldr d4, [sp, #32]
    ldr d5, [sp, #16]
    movi d6, #0
    fmul d0, d6, d4
    fmul d1, d5, d3
    fadd d0, d0, d1
    fmul d2, d5, d4
    fmul d1, d6, d3
    fsub d2, d2, d1
    ldp x29, x30, [sp], #48
    ret

; _mount_left(EN*): the player got off it
FN _mount_left
    ldr x9, [x0, #E_MOUNT]
    cbz x9, 1f
    ldr w10, [x9, #MR_FLAGS]
    bic w10, w10, #MF_RIDER
    str w10, [x9, #MR_FLAGS]
    str wzr, [x9, #MR_JUMP]
1:  ret

; _mount_exit(EN*, double out[3], s0 width, s1 height, s2 crouching height or 0, w2 1 left-handed) -> w0 0 standing,
; 1 crouching, 3 lying, 2 the pose stays: where it lets a rider off. AbstractHorse.getDismountLocationForPassenger
FN _mount_exit
    ENTER 80
    mov x19, x0
    mov x21, x1
    fmov s14, s0
    stp s1, s2, [sp, #56]
    LITS s3, F_0_6
    str s3, [sp, #64]
    eor w22, w2, #1                 ; 1: right first
    ldr x20, [x19, #EN_LEVEL]
    ldp d0, d1, [x19, #EN_POS]
    fcvtms w23, d1                  ; bottom
    ldr s2, [x19, #EN_HEIGHT]
    fcvt d2, s2
    fadd d1, d1, d2
    fmov d2, #0.75
    fadd d13, d1, d2                ; limit
    mov w24, #0                     ; the side
1:  ldr s0, [x19, #EN_YAW]
    MOV32 w9, 0x42b40000            ; 90
    fmov s1, w9
    fneg s2, s1
    cmp w22, #0
    fcsel s1, s1, s2, ne
    fadd s0, s0, s1
    bl Lescape                      ; d10, d11 where that is
    mov w25, #0                     ; the pose
2:  mov w26, w23
3:  mov x0, x20
    fcvtms w1, d10
    mov w2, w26
    fcvtms w3, d11
    bl _veh_floor
    mov w27, w0
    fmov d8, d0
    scvtf d1, w26
    fadd d9, d1, d0
    fcmp d9, d13
    b.gt 5f
    cbz w27, 4f
    mov x0, x20
    fmov d0, d10
    fmov d1, d9
    fmov d2, d11
    fmov s3, s14
    add x9, sp, #56
    ldr s4, [x9, w25, uxtw #2]
    bl _veh_fits
    cbz w0, 4f
    stp d10, d9, [x21]
    str d11, [x21, #16]
    cmp w25, #2                     ; lying is 3
    cinc w0, w25, eq
    LEAVE
4:  add w26, w26, #1
    scvtf d0, w26
    fcmp d0, d13
    b.lt 3b
5:  add w25, w25, #1
    cmp w25, #3
    b.hs 6f
    ldr s0, [sp, #60]
    fcmp s0, #0.0
    b.gt 2b
6:  eor w22, w22, #1
    add w24, w24, #1
    cmp w24, #2
    b.lo 1b
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    stp d0, d1, [x21]
    str d2, [x21, #16]
    mov w0, #2
    LEAVE

; Lescape(x19 EN*, s0 yaw, s14 the rider's width) -> d10, d11: Entity.getCollisionHorizontalEscapeVector from its place
Lescape:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp d8, d9, [sp, #16]
    LITS s1, F_RAD
    fmul s0, s0, s1
    fcvt d8, s0
    fmov d0, d8
    bl _jm_sin
    fneg s0, s0
    str s0, [sp, #32]
    fmov d0, d8
    bl _jm_cos
    ldr s1, [sp, #32]
    fabs s2, s1
    fabs s3, s0
    fmaxnm s2, s2, s3
    fcvt d2, s2
    fcvt d10, s1
    fcvt d11, s0
    ldr s3, [x19, #EN_WIDTH]
    fcvt d3, s3
    fcvt d4, s14
    fadd d3, d3, d4
    LITSD 4, F_1EM5
    fadd d3, d3, d4
    fmov d4, #2.0
    fdiv d3, d3, d4
    fmul d10, d10, d3
    fdiv d10, d10, d2
    fmul d11, d11, d3
    fdiv d11, d11, d2
    ldr d0, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS+16]
    fadd d10, d0, d10
    fadd d11, d1, d11
    ldp d8, d9, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; _mount_stat(w0 entity type) -> w0 STC_* for the way on its back, -1 none. Leaf
FN _mount_stat
    and w0, w0, #255
    ADR x9, _mount_kind
    ADR x10, mt_stat
    ldr w9, [x9, w0, uxtw #2]
    ldr w10, [x10, w0, uxtw #2]
    cmp w9, #0
    csinv w0, w10, wzr, ne
    ret

; ---------------------------------------------------------------- falls

; _mount_fall(EN*, d0 distance, s1 multiplier, w1 damage type) -> w0 1 for a horse, which gives the fall to its riders only
; when it was hurt (_mount_fallen) and makes no sound but its thud; 0: whoever rides it has fallen with it now.
; living.rs cause_fall_damage_at
FN _mount_fall
    KIND w9, x0
    tst w9, #MK_REARS
    b.eq _mount_fallen
    fmov d2, #1.0
    fcmp d0, d2
    b.le 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ADR x9, mt_ids
    ldp w1, w10, [x9, #MI_SNDLAND]
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_BABY
    csel w1, w10, w1, ne
    LITS s0, F_0_4
    bl Lplay
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
1:  mov w0, #1
    ret
; _mount_fallen(EN*, d0 distance, s1 multiplier, w1 damage type) -> w0 0: propagateFallToPassengers
FN _mount_fallen
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _veh_riders_fall
    mov w0, #0
    ldp x29, x30, [sp], #16
    ret

; Lplay(x19 EN*, w1 sound, s0 volume): at its feet, pitch 1
Lplay:
    tbnz w1, #31, 1f
    ldr w9, [x19, #E_PF]
    tst w9, #PF_SILENT
    b.ne 1f
    fmov s3, s0
    fmov s4, #1.0
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr x0, [x19, #EN_LEVEL]
    b _lvl_sound
1:  ret

; ---------------------------------------------------------------- clicks

; _mount_interact(EN*, w1 1 when the player sneaks) -> w0 1 when the click was for it: a saddle goes on, or the player
; gets on. 0: the species' own click (food, taming) has its turn. mounts.rs interact_mount
FN _mount_interact
    ENTER
    mov x19, x0
    mov w21, w1
    KIND w22, x19
    tst w22, #MK_EQUINE
    b.eq 9f
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 9f
    ldr w0, [x19, #EN_ID]
    bl _veh_count
    cbnz w0, 9f                     ; there is somebody on it
    bl Lheld
    mov x23, x0
    mov w24, w1                     ; the item in the hand, 0 none
    ldr w9, [x19, #P_BITS]
    ubfx w25, w9, #1, #1            ; PB_TAME
    ldr w9, [x19, #EN_FLAGS]
    ubfx w26, w9, #7, #1            ; EF2_BABY
    bic w9, w21, w26
    tst w9, w25
    b.eq 1f
    mov x0, x19                     ; its inventory
    bl _mmenu_open
    mov w0, #1
    LEAVE
1:
    cbz w24, 2f
    mov x0, x19
    mov w1, w24
    bl _passive_food
    cbnz w0, 9f
    cbz w25, 9f                     ; an untamed one does not like that
2:  cbnz w26, 9f
    ADR x9, mt_ids
    ldr w10, [x9, #MI_SADDLE]
    cmp w24, w10
    b.ne 3f
    cbz w24, 3f
    mov x0, x19
    bl _mount_saddled
    cbnz w0, 3f
    ; the saddle
    mov x0, x19
    bl _mount_rec
    mov x1, x23
    mov x27, x0
    bl _item_copy
    mov w9, #1
    str w9, [x27, #MR_SADDLE+SK_COUNT]
    ADR x9, mt_ids
    ldr w1, [x9, #MI_SNDSADDLE]
    fmov s0, #1.0
    bl Lplay
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLAYER]
    ldr w9, [x9, #PL_MODE]
    cmp w9, #GM_CREATIVE
    cset w2, eq
    mov x0, x23
    mov w1, #1
    bl _item_consume
    mov w0, #1
    LEAVE
3:  bl Lclocks                      ; doPlayerRide
    str wzr, [x9, #CK_STAND]
    str wzr, [x9, #CK_GRAZING]
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLAYER]
    ldr w10, [x19, #EN_YAW]
    str w10, [x9, #PL_YAW]
    ADR x9, mt_bar
    str xzr, [x9, #MB_TICKS]
    mov x0, x19
    bl _mount_left
    mov x0, x19
    bl _veh_get_on
    LEAVE
9:  mov w0, #0
    LEAVE

; Lheld() -> x0 SK* in the player's main hand, w1 its item, 0 when it is empty
Lheld:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    ADR x19, _sv_inv
    ldr w9, [x19, #IV_SELECTED]
    ubfiz x9, x9, #5, #32
    add x19, x19, x9
    mov x0, x19
    bl _item_empty
    ldr w1, [x19, #SK_ITEM]
    cmp w0, #0
    csel w1, wzr, w1, ne
    mov x0, x19
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- saving. The saddle is "saddle" in "equipment", and what
; it wears (the chest slot here) is "body"

.section __TEXT,__const
.p2align 3
Lnames:
    .ascii "mainhand", "offhand\0", "feet\0\0\0\0", "legs\0\0\0\0", "body\0\0\0\0", "head\0\0\0\0"
.text
; _mount_slots(EN*, x1 names) -> x0 the names of its six slots in a save: x1 or its own; w1 1 when it can have a saddle.
; Leaf
FN _mount_slots
    KIND w9, x0
    ADR x10, Lnames
    tst w9, #MK_BODY
    csel x0, x10, x1, ne
    cset w1, ne
    ret
; _mount_saddle(EN*, w1 1 = make room for one) -> x0 SK* or 0
FN _mount_saddle
    cbnz w1, _mount_rec
    ldr x0, [x0, #E_MOUNT]
    ret
; _mount_taken(EN*) -> w0 1 when somebody sits on it
FN _mount_taken
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w0, [x0, #EN_ID]
    bl _veh_count
    cmp w0, #0
    cset w0, ne
    ldp x29, x30, [sp], #16
    ret
