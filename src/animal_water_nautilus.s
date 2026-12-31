; Nautilus and zombie nautilus: what is theirs alone, as long as nobody rides them. Riding, saddle, armour and their
; screen are mount.s's. Ported from reference/horizon crates/horizon-client/src/mobs: nautilus.rs, ai.rs (its air, burn_undead),
; finalize.rs, entity_nbt.rs; src/game/mobs/nautili.rs and creatures/mod.rs (their clicks and young).
; Ageing, saving and clicks go through animal_water.s, which calls the functions here from its rows.
.set AWATER_DEFS_ONLY, 1
.include "../animal_water.s"
.include "advance.inc"

.set NA_VAR, EN_DATA0           ; u32 1: the zombie of warm oceans, with corals: entmodel.s's ED_D0
.set NA_WAIT, EN_DATA0+12       ; i32 ticks to the next look for prey
.set NA_REST, EN_DATA0+16       ; i32 ticks to the next charge
.set NA_ANGER, EN_DATA0+20      ; i32 ticks it stays angry at AI_HURTBY
.set NA_TTL, EN_DATA0+24        ; i64 how long NA_WAIT is remembered, NEVER for good, -1 there is nothing to remember
.set NA_OWNER, W_U              ; u64[2] uuid, valid with PB_OWNED
.set NA_AIR, W_DAIR             ; i32 its air: the common rules must not change it
.set NEVER, 0x7fffffffffffffff
.set MAXAIR, 300
.set ANGRY, 401
.set RESTS, 80
.set WPT_BUBBLE, 7              ; _awater_pt_fn
.set PB_FLAGS, 1                ; path.s
.set PBF_FWATER, 8
.set MAXFOOD, 32

.zerofill __DATA,__bss,Lx,168,3
.set X_DRYOUT, 0                ; damage type
.set X_PUFFER, 4                ; entity type
.set X_ZOMBIE, 8
.set X_FOOD, 12                 ; item tags
.set X_TAMING, 16
.set X_INBUCKET, 20
.set X_CORAL, 24                ; biome tag
.set X_SPEED, 28                ; effects
.set X_SLOW, 32
.set X_BURNS, 36                ; u32 the zombie is in #burn_in_daylight
.set X_WATERB, 40               ; item
.set X_VOICES, 48               ; i32[6][3] ambient, hurt, death: zombie, baby, grown, each under water and out of it
.set X_EATS, 120                ; i32[3] by the same three
.set X_DASH, 132                ; i32[2] nautilus, zombie
.zerofill __DATA,__bss,Lnear,16,3 ; EN* the nearest so far, f64 its squared distance
.zerofill __DATA,__bss,Lfood,(MAXFOOD+1)*4,2
.macro XID w, off               ; clobbers x16
    adrp x16, Lx@PAGE
    add x16, x16, Lx@PAGEOFF
    ldr \w, [x16, #\off]
.endm
.macro GBEG locals=0            ; a goal's function: x19 EN*, x20 AI*, x21 its state, x22 its parameters
    ENTER \locals
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
.endm
; where mount.s, mount_nautilus.s, jockey.s, vehicle.s, lead.s, hostile.s are not in the build
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.globl _mount_ridden, _mount_saddled, _veh_count, _hostile_brightness, _lead_on, _naut_ride_tick
.globl _jockey_drive
.weak_definition _jockey_drive
.weak_definition _lead_on
.weak_definition _naut_ride_tick
.weak_definition _mount_ridden
.weak_definition _mount_saddled
.weak_definition _veh_count
.weak_definition _hostile_brightness
_hostile_brightness:
    movi d0, #0
_naut_ride_tick:
_lead_on:
_mount_ridden:
_mount_saddled:
_veh_count:
    mov w0, #0
    ret
_jockey_drive:
    ret

.section __DATA,__data
.p2align 3
Lp_panic: .double 1.6
    .quad 0                     ; its damage tag + 1
.section __DATA,__const
.p2align 3
.macro NSP name, goals
.globl \name
\name:
    .quad \goals, 0
    .long SPF_SWIMGRAV, NAV_WATER, MV_SWIM, LK_SWIM
    .float 85, 10, 0.011, 0, 10
    .space SP_MALUS - SP_LOOKMAX - 4
    .quad Lmalus, 0, Lalike
    .space SP_SIZE - SP_WALKVAL - 8
.endm
    NSP _naut_ai, Lg_naut
    NSP _znaut_ai, Lg_zombie
Lmalus:
    .long PT_WATER
    .float 0
    .long PT_NEARFIRE
    .float 16
    .long PT_FIRE
    .float -1
    .long -1, 0
.p2align 3
Lg_naut:                        ; the order of registration counts
    GOAL 0, _gl_land_panic, Lp_panic
    GOAL 1, _gl_breed, Lp_breed
    GOAL 2, _gl_tempt, Lp_tempt
    GOAL 3, _gl_naut_charge, Lp_charge
    GOAL 4, _gl_stroll, Lp_stroll
    GOALS_END
Lg_zombie:
    GOAL 1, _gl_tempt, Lp_ztempt
    GOAL 2, _gl_naut_charge, Lp_zcharge
    GOAL 3, _gl_stroll, Lp_stroll
    GOALS_END
Lp_breed: .double 0.4
    .quad 0, Lbreed
Lp_tempt: .double 1.3
    .quad Lfood, 0
    .double 3.5
Lp_ztempt: .double 0.9
    .quad Lfood, 0
    .double 3.5
Lp_charge: .double 0.6
Lp_zcharge: .double 0.5
Lp_stroll: .double 1.0
    .long 1, GSTF_SWIM
    .quad 0, 0, 0
.globl _naut_ops, _znaut_ops
_naut_ops:                      ; AO_*
    .quad _awater_new, _awater_finalize_g, _naut_interact, _awater_set_age, _awater_xp, 0, _aw_egg_baby, _awater_call, 0, 0
_znaut_ops:                     ; it has no young
    .quad _awater_new, _awater_finalize_g, _naut_interact, _awater_set_age, _awater_xp, 0, 0, _awater_call, 0, 0
.section __TEXT,__const
Lkinds: .asciz "zombie_nautilus"
    .asciz "baby_nautilus"
    .asciz "nautilus"
    .byte 0
Lvoices: .asciz "ambient"
    .asciz "hurt"
    .asciz "death"
    .byte 0
Lvariants: .asciz "temperate"
    .asciz "warm"
    .byte 0
Lnamed: .asciz "minecraft:temperate"
    .asciz "minecraft:warm"
    .byte 0
.text
.p2align 2

; _naut_init(x0 row of the nautilus): ids by name, once. A baby is half as large
FN _naut_init
    ENTER 96
    add x9, x0, #R_W
    ldr d0, [x9]
    ldr s1, [x9, #8]
    fmov v2.2s, #0.5
    fmul v0.2s, v0.2s, v2.2s
    fmul s1, s1, s2
    str d0, [x0, #R_BABYW]
    str s1, [x0, #R_BABYE]
    ADR x19, Lx
.macro NTAG reg, name, off
    mov w0, #\reg
    CSTR x1, "minecraft:\name"
    bl _tag_find
    str w0, [x19, #\off]
.endm
.macro NREG reg, name, off
    CSTR x0, "minecraft:\reg"
    CSTR x1, "minecraft:\name"
    bl _reg_find
    str w0, [x19, #\off]
.endm
    NTAG 1, nautilus_food, X_FOOD
    NTAG 1, nautilus_taming_items, X_TAMING
    NTAG 1, nautilus_bucket_food, X_INBUCKET
    NTAG 4, spawns_coral_variant_zombie_nautilus, X_CORAL
    NREG damage_type, dry_out, X_DRYOUT
    NREG mob_effect, speed, X_SPEED
    NREG mob_effect, slowness, X_SLOW
    CSTR x0, "minecraft:pufferfish"
    bl _ent_find
    str w0, [x19, #X_PUFFER]
    CSTR x0, "minecraft:zombie_nautilus"
    bl _ent_find
    str w0, [x19, #X_ZOMBIE]
    CSTR x0, "minecraft:water_bucket"
    bl _item_find
    str w0, [x19, #X_WATERB]
    mov w0, #2
    CSTR x1, "minecraft:burn_in_daylight"
    bl _tag_find
    tbnz w0, #31, 1f
    ldr w1, [x19, #X_ZOMBIE]
    bl _tag_has
    str w0, [x19, #X_BURNS]
1:  ldr w0, [x19, #X_FOOD]
    ADR x1, Lfood
    mov w2, #MAXFOOD
    bl _land_tag_list
    mov w0, #5
    CSTR x1, "minecraft:panic_causes"
    bl _tag_find
    add w0, w0, #1
    ADR x9, Lp_panic
    str w0, [x9, #8]
    ; its sounds: entity.<kind>.<voice>, and with _land out of the water
    mov w20, #0                 ; kind
2:  mov w21, #0                 ; voice
3:  mov w1, w21
    ADR x0, Lvoices
    bl _aw_nth
    mov x23, x0
    mov w22, #0                 ; on land
4:  mov x2, x23
    CSTR x9, "_land"
    cmp w22, #0
    csel x3, x9, xzr, ne
    bl Lsound
    mov w9, #6
    mul w9, w20, w9
    add w9, w9, w21
    mov w10, #3
    madd w9, w22, w10, w9
    add x10, x19, #X_VOICES
    str w0, [x10, w9, uxtw #2]
    add w22, w22, #1
    cmp w22, #2
    b.lo 4b
    add w21, w21, #1
    cmp w21, #3
    b.lo 3b
    CSTR x2, "eat"
    mov x3, #0
    bl Lsound
    add x10, x19, #X_EATS
    str w0, [x10, w20, uxtw #2]
    add w20, w20, #1
    cmp w20, #3
    b.lo 2b
    CSTR x0, "minecraft:entity.nautilus.dash"
    bl _snd_find
    str w0, [x19, #X_DASH]
    CSTR x0, "minecraft:entity.zombie_nautilus.dash"
    bl _snd_find
    str w0, [x19, #X_DASH+4]
    LEAVE
; sound(w20 kind, x2, x3 cstr or 0) -> w0 the sound entity.<kind>.<x2><x3>. Within the frame of _naut_init: 96 bytes at its sp
Lsound:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x2, x3, [sp, #16]
    mov w1, w20
    ADR x0, Lkinds
    bl _aw_nth
    str x0, [sp, #32]
    add x9, sp, #48
    CSTR x10, "minecraft:entity."
    bl Lput
    ldr x10, [sp, #32]
    bl Lput
    CSTR x10, "."
    bl Lput
    ldr x10, [sp, #16]
    bl Lput
    ldr x10, [sp, #24]
    cbz x10, 1f
    bl Lput
1:  strb wzr, [x9]
    add x0, sp, #48
    bl _snd_find
    ldp x29, x30, [sp], #48
    ret
Lput:                           ; (x9 where to, x10 cstr) -> x9 behind it. Leaf
    ldrb w11, [x10], #1
    cbz w11, 1f
    strb w11, [x9], #1
    b Lput
1:  ret

; ================================================================ small helpers
; kind(x0 EN*) -> w9 0 zombie, 1 baby, 2 grown. Leaf, clobbers x10, x16
Lkind:
    ldr w9, [x0, #EN_TYPE]
    XID w10, X_ZOMBIE
    cmp w9, w10
    b.eq 1f
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_BABY
    mov w9, #2
    cset w10, ne
    sub w9, w9, w10
    ret
1:  mov w9, #0
    ret
; voices(x0 EN*) -> x9 its i32[3] ambient, hurt, death as it is now. Leaf, clobbers x10, x16
Lvoice3:
    mov x11, x30
    bl Lkind
    mov x30, x11
    ldr w10, [x0, #E_PF]
    tst w10, #PF_EYEW
    cset w10, eq
    add w9, w10, w9, lsl #1     ; rows of three
    add w9, w9, w9, lsl #1
    ADR x10, Lx+X_VOICES
    add x9, x10, w9, uxtw #2
    ret
; eats(x19 EN*): the sound of eating
Leats:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    bl Lkind
    ADR x10, Lx+X_EATS
    ldr w1, [x10, w9, uxtw #2]
    fmov s0, #1.0
    fmov s1, #1.0
    bl _aw_play
    ldp x29, x30, [sp], #16
    ret
; tagged(w22 item, w0 tag or -1) -> w0
Ltagged:
    tbnz w0, #31, 1f
    mov w1, w22
    b _tag_has
1:  mov w0, #0
    ret
; food(x19 EN*, w22 item) -> w0: AbstractNautilus.isFood: what tames it while it is wild and grown, else its food
Lisfood:
    ldr w9, [x19, #P_BITS]
    ldr w10, [x19, #EN_FLAGS]
    ubfx w9, w9, #1, #1         ; PB_TAME
    ubfx w10, w10, #7, #1       ; EF2_BABY
    orr w9, w9, w10
    XID w0, X_FOOD
    XID w10, X_TAMING
    cmp w9, #0
    csel w0, w0, w10, ne
    b Ltagged
; _naut_food(EN*, w1 item) -> w0 1: it eats that, so that a click with it neither saddles nor mounts it
FN _naut_food
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x22, [sp, #16]
    mov x19, x0
    mov w22, w1
    bl Lisfood
    ldp x19, x22, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; wet(x19 EN*, x1 const f64 pos[3]) -> w0 not 0 when there is water in the block of that place
Lwet:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x0, [x19, #EN_LEVEL]
    ldp d0, d1, [x1]
    ldr d2, [x1, #16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    bl _lvl_get
    bl _path_rec
    ldrb w0, [x0, #PB_FLAGS]
    and w0, w0, #PBF_FWATER
    ldp x29, x30, [sp], #16
    ret
; dist2(const f64 a[3], const f64 b[3]) -> d0. Leaf, d1-d5
Ldist2:
    ldp d0, d1, [x0]
    ldr d2, [x0, #16]
    ldp d3, d4, [x1]
    ldr d5, [x1, #16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    ret
; enemy(const TI*) -> w0 1: it lives and is no player that cannot be fought. Leaf
Lenemy:
    ldr w9, [x0, #TI_FLAGS]
    mov w0, #0
    tst w9, #TIF_ALIVE
    b.eq 1f
    mov w10, #(TIF_CREATIVE | TIF_SPECTATOR | TIF_HIDDEN)
    tst w9, w10
    cset w0, eq
    tst w9, #TIF_PLAYER
    csinc w0, w0, wzr, ne
1:  ret
Lalike:                         ; getWalkTargetValue
    movi d0, #0
    ret
; tamed(x19 EN*): the AI's own mark: foxes and cats leave tame animals alone. Leaf
Lmark:
    ldr x10, [x19, #EN_AI]
    cbz x10, 1f
    ldr w9, [x19, #P_BITS]
    ldr w11, [x10, #AI_FLAGS]
    orr w12, w11, #AIF_TAME
    and w11, w11, #~AIF_TAME
    tst w9, #PB_TAME
    csel w11, w12, w11, ne
    str w11, [x10, #AI_FLAGS]
1:  ret

; ================================================================ the row's functions
; _naut_new(x19 EN*)
FN _naut_new
    mov x9, #-1
    str x9, [x19, #NA_TTL]
    mov w9, #MAXAIR
    str w9, [x19, #NA_AIR]
    ret

; _naut_tick(EN*): Nautilus.handleAirSupply: full in water, else one less a tick. Without AI it only fills up
FN _naut_tick
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w9, [x0, #EN_AIR]
    ldr w10, [x0, #E_PF]
    mov w11, #MAXAIR
    tst w10, #PF_NOAI
    b.eq 1f
    add w10, w9, #4
    cmp w10, w11
    csel w10, w10, w11, lt
    cmp w9, w11
    csel w11, w10, w9, lt
    b 8f
1:  ldr w10, [x0, #EN_FLAGS]
    tst w10, #EF2_INWATER
    b.ne 8f
    ldr w9, [x0, #NA_AIR]
    sub w11, w9, #1
    cmn w11, #20
    b.gt 8f
    str wzr, [x0, #NA_AIR]
    str wzr, [x0, #EN_AIR]
    XID w1, X_DRYOUT
    fmov s0, #2.0
    mov x2, #0
    bl _ent_hurt
    b 9f
8:  str w11, [x0, #EN_AIR]
    str w11, [x0, #NA_AIR]
9:  ldp x29, x30, [sp], #16
    ret

; _naut_pre(EN*): the turn of its AI, unless a rider steers it
FN _naut_pre
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _mount_ridden
    mov w9, w0
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    cbz w9, _naut_ai_step
    ret
_naut_ai_step:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _jockey_drive                ; a drowned on its back has the reins
    ldr x0, [sp, #16]               ; entity.s's own _jockey_drive does not keep it
    ldp x29, x30, [sp], #32
    b _ai_step

; _naut_hurt(EN*, ..): the voice for this hit
FN _naut_hurt
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lvoice3
    ldur x9, [x9, #4]           ; hurt, death
    ADR x10, _ent_g
    ldr x10, [x10, #G_TSND]
    cbz x10, 1f
    ldr w11, [x0, #EN_TYPE]
    str x9, [x10, w11, uxtw #3]
1:  ldp x29, x30, [sp], #16
    ret
; _naut_hit(EN*, x1 attacker): NautilusAi.setAngerTarget, after the damage
FN _naut_hit
    cbz x1, 1f
    mov w9, #ANGRY
    str w9, [x0, #NA_ANGER]
1:  ret
; _naut_call(EN*) -> w1
FN _naut_call
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lvoice3
    ldr w1, [x9]
    ldp x29, x30, [sp], #16
    ret

; burn(x19 EN*): Mob.burnUndead for the zombie. Its armour protects it and does not wear
Lburn:
    ldr w9, [x19, #EN_TYPE]
    XID w10, X_ZOMBIE
    XID w11, X_BURNS
    cmp w9, w10
    ccmp w11, #0, #4, eq
    b.eq 2f
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 2f
    ldr x10, [x19, #EN_LEVEL]
    ldr w9, [x10, #LVL_DIM]
    cbnz w9, 2f
    ldr x9, [x10, #LVL_DAYTIME] ; monsters_burn: false from 12542 to 23459
    mov x10, #24000
    sdiv x11, x9, x10
    msub x9, x11, x10, x9
    add x11, x9, x10
    cmp x9, #0
    csel x9, x11, x9, lt
    mov w10, #12542
    sub x9, x9, x10
    mov w10, #23460 - 12542
    cmp x9, x10
    b.hs 1f
2:  ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str d8, [sp, #16]
    mov x0, x19
    bl _hostile_brightness
    fmov s8, s0
    fmov s1, #0.5
    fcmp s0, s1
    b.le 9f
    b.vs 9f
    bl _aw_float
    fmov s1, #30.0
    fmul s0, s0, s1
    FS s1, 0x3ecccccd           ; 0.4
    fsub s1, s8, s1
    fadd s1, s1, s1
    fcmp s0, s1
    b.ge 9f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.ne 9f
    ldr w9, [x19, #E_PF]
    tst w9, #PF_SNOW
    b.ne 9f
    mov x0, x19
    bl _ent_in_rain
    cbnz w0, 9f
    ldr x0, [x19, #EN_LEVEL]
    ldr w9, [x0, #LVL_FLAGS]
    tbz w9, #0, 9f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr s3, [x19, #E_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    bl _lvl_light
    lsr w0, w0, #4
    cmp w0, #15
    b.ne 9f
    ldr w9, [x19, #EN_EQUIP+4*32+SK_COUNT]
    cmp w9, #0
    b.gt 9f
    ldr w9, [x19, #EN_FIRE]
    mov w10, #160
    cmp w9, w10
    csel w9, w9, w10, gt
    str w9, [x19, #EN_FIRE]
9:  ldr d8, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _naut_post(EN*): its own air again, then its aiStep: home, bubbles, what it remembers, and whom to charge at
FN _naut_post
    ENTER
    mov x19, x0
    ldr w9, [x0, #EN_TYPE]
    XID w10, X_ZOMBIE
    cmp w9, w10
    b.eq 0f
    ldr w9, [x0, #NA_AIR]
    str w9, [x0, #EN_AIR]
0:  bl Lburn
    ldr w9, [x19, #E_PF]
    tst w9, #PF_NOAI
    b.ne 9f
    ldr x20, [x19, #EN_AI]
    cbz x20, 9f
    ldr w9, [x19, #P_BITS]
    tst w9, #PB_TAME
    b.eq 1f
    mov x0, x19
    bl _lead_on
    cbnz w0, 1f                 ; on a lead its home is the holder's, also while it waits for them
    bl Lhome
1:  mov x0, x19
    bl _naut_ride_tick          ; the rider's breath and the dash's clock
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.eq 2f
    bl Lbubbles
2:  ldr x9, [x19, #NA_TTL]
    mov x10, #NEVER
    cmp x9, x10
    b.eq 3f
    cmp x9, #0
    sub x9, x9, #1
    csinv x9, x9, xzr, gt       ; -1 when it was 0 or none
3:  ldr w11, [x19, #NA_WAIT]
    cmp w11, #0
    b.le 4f
    sub w11, w11, #1
    str w11, [x19, #NA_WAIT]
    cmn x9, #1
    csel x9, x9, x10, eq        ; counting writes it anew, and that is for good
    b 5f
4:  mov x9, #-1
5:  str x9, [x19, #NA_TTL]
.irp o, NA_REST, NA_ANGER
    ldr w9, [x19, #\o]
    subs w9, w9, #1
    b.lt 7f
    str w9, [x19, #\o]
7:
.endr
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 9f
    mov x0, x19
    bl _ai_target
    cbnz x0, 9f
    bl Lprey
    cbz x0, 9f
    mov x1, x0
    mov x0, x19
    bl _ai_set_target
9:  LEAVE

; home(x19 EN*, x20 AI*): AbstractNautilus.checkRestriction for a tame one: it stays where nobody rides it
Lhome:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr w0, [x19, #EN_ID]
    bl _veh_count
    cbnz w0, 9f
    mov w9, #16                 ; saddled or a baby, else 32
    str w9, [sp, #16]
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.ne 1f
    mov x0, x19
    bl _mount_saddled
    cbnz w0, 1f
    mov w9, #32
    str w9, [sp, #16]
1:  ldr w12, [sp, #16]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    ldr w13, [x20, #AI_HOMER]
    cmp w13, w12
    b.ne 2f
    ldp w13, w14, [x20, #AI_HOME]
    ldr w15, [x20, #AI_HOME+8]
    sub w13, w13, w9
    sub w14, w14, w10
    sub w15, w15, w11
    smull x13, w13, w13
    smaddl x13, w14, w14, x13
    smaddl x13, w15, w15, x13
    add w14, w12, #8
    umull x14, w14, w14
    cmp x13, x14
    b.lt 9f
2:  stp w9, w10, [x20, #AI_HOME]
    str w11, [x20, #AI_HOME+8]
    str w12, [x20, #AI_HOMER]
9:  ldp x29, x30, [sp], #32
    ret

; bubbles(x19 EN*): spawnBubbles: more as it swims faster, from behind its mouth
Lbubbles:
    stp x29, x30, [sp, #-112]!
    mov x29, sp
    stp d8, d9, [sp, #16]
    stp d10, d11, [sp, #32]
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d8, d0                ; speed
    bl _aw_float
    fcvt d0, s0
    fadd d1, d8, d8
    FS s2, 0x3e19999a           ; 0.15
    fcvt d2, s2
    fmaxnm d1, d1, d2
    fmov d2, #1.0
    fminnm d1, d1, d2
    fcmp d0, d1
    b.ge 9f
    add x0, x19, #EN_RNG
    bl _lr_double
    FD d1, 0x3fe999999999999a   ; 0.8
    fmul d0, d0, d1
    fmov d1, #1.0
    fadd d1, d1, d8
    fmul d8, d0, d1             ; spread
.irp r, 9, 10, 11
    bl _aw_float
    fcvt d0, s0
    fmov d1, #0.5
    fsub d0, d0, d1
    fmul d\r, d0, d8
.endr
    ADR x9, _awater_pt_fn
    ldr x9, [x9]
    cbz x9, 9f
    ldr s0, [x19, #EN_PITCH]
    fmov s1, #10.0
    fminnm s0, s0, s1
    fmov s1, #-10.0
    fmaxnm s0, s0, s1
    ldr s1, [x19, #EN_YAW]
    add x0, sp, #64
    bl _aw_view
    ldp d3, d4, [sp, #64]
    ldr d5, [sp, #80]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    FD d6, 0x3ff199999999999a   ; 1.1
    fmul d3, d3, d6
    fmul d5, d5, d6
    fsub d0, d0, d3
    fsub d1, d1, d4
    fmov d6, #0.25
    fadd d1, d1, d6
    fsub d2, d2, d5
    fmov d3, d9
    fmov d4, d10
    fmov d5, d11
    mov w0, #WPT_BUBBLE
    ADR x9, _awater_pt_fn
    ldr x9, [x9]
    blr x9
9:  ldp d8, d9, [sp, #16]
    ldp d10, d11, [sp, #32]
    ldp x29, x30, [sp], #112
    ret

; prey(x19 EN*, x20 AI*) -> who or 0: NautilusAi.findNearestValidAttackTarget: whom it is angry at, else, every two to
; three minutes and then one time in two, the nearest pufferfish it sees
Lprey:
    stp x29, x30, [sp, #-(32+TI_SIZE)]!
    mov x29, sp
    ldr w9, [x19, #W_LOVE]
    cmp w9, #0
    b.gt 8f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.ne 8f
    tst w9, #EF2_INWATER
    b.eq 8f
    ldr w9, [x19, #P_BITS]
    tst w9, #PB_TAME
    b.ne 8f
    ldr w9, [x19, #NA_ANGER]
    cmp w9, #0
    b.le 1f
    add x0, x20, #AI_HURTBY
    bl _ai_who
    str x0, [sp, #16]
    add x1, sp, #32
    bl _ai_info                 ; 0 for nobody
    cbz w0, 1f
    add x0, sp, #32
    bl Lenemy
    cbz w0, 1f
    add x1, sp, #32+TI_POS
    bl Lwet
    cbz w0, 1f
    ldr x0, [sp, #16]
    b 9f
1:  ldr w9, [x19, #NA_WAIT]
    cmp w9, #0
    b.gt 8f
    ldr x0, [x19, #EN_LEVEL]
    add x0, x0, #LVL_RNG
    mov w1, #1201
    bl _lr_bound
    add w0, w0, #2400
    str w0, [x19, #NA_WAIT]
    mov x9, #NEVER
    str x9, [x19, #NA_TTL]
    ldr x0, [x19, #EN_LEVEL]
    add x0, x0, #LVL_RNG
    bl _lr_float
    fmov s1, #0.5
    fcmp s0, s1
    b.mi 8f
    ADR x9, Lnear
    mov x10, #0x4070000000000000 ; 256
    stp xzr, x10, [x9]
    mov x0, x19
    ADR x1, Lpuffer
    fmov d0, #16.0
    fmov d1, #16.0
    bl _land_any
    ADR x9, Lnear
    ldr x0, [x9]
    b 9f
8:  mov x0, #0
9:  ldp x29, x30, [sp], #(32+TI_SIZE)
    ret
; puffer(EN* self, EN* it) -> w0 0 always: keeps the nearest in Lnear. The first of two that are as near stays
Lpuffer:
    ldr w9, [x1, #EN_TYPE]
    XID w10, X_PUFFER
    cmp w9, w10
    b.ne 8f
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str d8, [sp, #32]
    mov x19, x0
    mov x20, x1
    add x0, x1, #EN_POS
    add x1, x19, #EN_POS
    bl Ldist2
    ADR x9, Lnear
    ldp x10, x11, [x9]
    fmov d1, x11
    fmov d8, d0
    fcmp d0, d1
    b.gt 7f
    b.ne 1f
    cbnz x10, 7f
1:  add x1, x20, #EN_POS
    bl Lwet
    cbz w0, 7f
    mov x0, x19
    mov x1, x20
    bl _ai_sees
    cbz w0, 7f
    ADR x9, Lnear
    str x20, [x9]
    str d8, [x9, #8]
7:  ldr d8, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
8:  mov w0, #0
    ret

; ================================================================ ChargeAttack: straight at its target, one blow
; Parameters: f64 speed. State: f64[3] where it began, f64[3] its velocity
.set CH_FROM, 0
.set CH_VEL, 24
GOALDEF _gl_naut_charge, GF_MOVE | GF_LOOK | GF_EVERY, Lch_use, Lch_cont, Lch_start, Lch_stop, Lch_tick
Lch_use:
    ldr w9, [x0, #NA_REST]
    ldr w10, [x0, #W_LOVE]
    cmp w9, #0
    ccmp w10, #0, #0, le
    b.gt 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _ai_target
    cmp x0, #0
    cset w0, ne
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #0
    ret
; still(x19, x21, x23 TI* to fill) -> w0 1
Lstill:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    mov x0, x19
    bl _ai_target
    mov x1, x23
    bl _ai_info
    cbz w0, 9f
    mov x0, x23
    bl Lenemy
    cbz w0, 9f
    ldr w9, [x19, #P_BITS]
    tst w9, #PB_TAME
    b.ne 8f
    ldr w9, [x19, #NA_REST]
    cmp w9, #0
    b.gt 8f
    add x0, x19, #EN_POS
    add x1, x21, #CH_FROM
    bl Ldist2
    mov w9, #144
    scvtf d1, w9
    fcmp d0, d1
    b.ge 8f
    add x0, x19, #EN_POS
    add x1, x23, #TI_POS
    bl Ldist2
    mov w9, #121
    scvtf d1, w9
    fcmp d0, d1
    b.ge 8f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr s3, [x19, #E_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    ldr d3, [x23, #TI_POS]
    ldr d4, [x23, #TI_EYEY]
    ldr d5, [x23, #TI_POS+16]
    stp d0, d1, [sp, #16]
    stp d2, d3, [sp, #32]
    stp d4, d5, [sp, #48]
    ldr x0, [x19, #EN_LEVEL]
    add x1, sp, #16
    add x2, sp, #40
    mov w3, #0
    bl _ai_clear
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #64
    ret
Lch_cont:
    GBEG TI_SIZE
    mov x23, sp
    bl Lstill
    LEAVE
Lch_start:
    GBEG TI_SIZE
    mov x23, sp
    ldp q0, q1, [x19, #EN_POS]
    str q0, [x21, #CH_FROM]
    str d1, [x21, #CH_FROM+16]
    mov x0, x19
    bl _ai_target
    mov x1, x23
    bl _ai_info
    cbz w0, 9f
    ldp d0, d1, [x23, #TI_POS]
    ldr d2, [x23, #TI_POS+16]
    ldp d3, d4, [x21, #CH_FROM]
    ldr d5, [x21, #CH_FROM+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d3, d0, d0
    fmul d4, d1, d1
    fmul d5, d2, d2
    fadd d3, d3, d4
    fadd d3, d3, d5
    fsqrt d3, d3
    ldr d4, [x22]
.irp r, 0, 1, 2
    fdiv d\r, d\r, d3
    fmul d\r, d\r, d4
.endr
    FD d4, 0x3f1a36e2eb1c432d   ; 1e-4
    movi d5, #0
    fcmp d3, d4
.irp r, 0, 1, 2
    fcsel d\r, d5, d\r, mi
.endr
    stp d0, d1, [x21, #CH_VEL]
    str d2, [x21, #CH_VEL+16]
    bl Lstill
    cbz w0, 9f
    mov x0, x19
    bl Lkind
    ADR x10, Lx+X_DASH
    cmp w9, #0
    add x11, x10, #4
    csel x10, x11, x10, eq
    ldr w1, [x10]
    fmov s0, #1.0
    fmov s1, #1.0
    bl _aw_play
9:  LEAVE
Lch_stop:
    mov w9, #RESTS
    str w9, [x0, #NA_REST]
    mov x1, #0
    b _ai_set_target
Lch_tick:
    GBEG 2*TI_SIZE
    bl _ai_target
    cbz x0, 9f
    mov x24, x0
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    mov x0, x19
    ldr d0, [sp, #TI_POS]
    ldr d1, [sp, #TI_EYEY]
    ldr d2, [sp, #TI_POS+16]
    FS s3, 0x43b40000           ; 360
    fmov s4, s3
    bl _ai_turn_to
    ldp d0, d1, [x21, #CH_VEL]
    ldr d2, [x21, #CH_VEL+16]
    stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
    mov x0, x19
    add x1, sp, #TI_SIZE
    bl _ai_info                 ; its own box
    mov x9, #3                  ; min0 min1 min2 max0 max1 max2, each axis: a.max > b.min and b.max > a.min
    add x10, sp, #TI_BOX
    add x11, sp, #TI_SIZE+TI_BOX
1:  ldr d0, [x10]
    ldr d1, [x10, #24]
    ldr d2, [x11]
    ldr d3, [x11, #24]
    fcmp d1, d2
    b.le 9f
    fcmp d3, d0
    b.le 9f
    add x10, x10, #8
    add x11, x11, #8
    subs x9, x9, #1
    b.ne 1b
    mov x0, x19
    mov x1, x24
    bl _awater_bite
    ; causeExtraKnockback along its facing: stronger the faster it is
    mov x0, x19
    XID w1, X_SPEED
    bl Lamp
    mov w25, w0
    mov x0, x19
    XID w1, X_SLOW
    bl Lamp
    sub w9, w25, w0
    scvtf s0, w9
    fmov s1, #0.25
    fmul s0, s0, s1
    ldr d1, [x22]
    fcvt s1, d1
    ldr d2, [x20, #AI_SPEEDATTR]
    fcvt s2, d2
    fmul s1, s1, s2
    FS s2, 0x3e4ccccd           ; 0.2
    fmaxnm s1, s1, s2
    fmov s2, #2.0
    fminnm s1, s1, s2
    fadd s0, s1, s0
    fmul s0, s0, s2
    fcmp s0, #0.0
    b.le 8f
    fcvt d8, s0
    ldr s0, [x19, #EN_YAW]
    FS s1, 0x3c8efa35           ; pi / 180
    fmul s0, s0, s1
    fcvt d9, s0
    fmov d0, d9
    bl _jm_sin
    fcvt d10, s0
    fmov d0, d9
    bl _jm_cos
    fcvt d2, s0
    fneg d2, d2
    fmov d1, d10
    fmov d0, d8
    cmp x24, #1
    b.eq 2f
    mov x0, x24
    bl _ent_knockback
    b 3f
2:  ADR x0, _sv_vit
    bl _vit_knockback
3:  ldr d0, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    FD d1, 0x3fe3333333333333   ; 0.6
    fmul d0, d0, d1
    fmul d2, d2, d1
    str d0, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
8:  mov x0, x19
    mov x1, #0
    bl _ai_set_target
9:  LEAVE
; amp(EN*, w1 effect or -1) -> w0 its level, 0 without it. Leaf
Lamp:
    tbnz w1, #31, 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _ent_effect
    add w0, w0, #1
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #0
    ret

; ================================================================ clicks
; _naut_interact(EN*, SK *held, LVL*) -> PR_*: any click makes it stay, an empty hand's too
FN _naut_interact
    ldr w9, [x0, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x0, #EN_FLAGS]
    b _awater_interact

; _naut_click(x19 EN*, w22 item) -> w0 PR_*. PR_PASS leaves saddle, armour, screen and riding to mount.s
FN _naut_click
    ENTER
    bl Lisfood
    mov w20, w0
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.eq 2f
    cbz w20, 8f
    ldr w9, [x19, #W_BITS]
    tst w9, #WB_LOCKED
    b.ne 1f
    ldr w0, [x19, #W_AGE]
    neg w0, w0
    bl _awater_tenth
    mov w1, w0
    mov x0, x19
    bl _awater_age_up
1:  bl Leats
    b 7f
2:  ldr w21, [x19, #P_BITS]
    tst w21, #PB_TAME
    b.eq 3f
    ADR x9, _ai_player          ; sneaking opens its screen, whatever is held
    ldr w9, [x9]
    tst w9, #TIF_SNEAK
    b.ne 8f
    cbz w20, 8f
    b 5f
3:  cbz w20, 8f                 ; tryToTame: one time in three
    mov w1, #3
    bl _aw_bound
    mov w23, #6
    cbnz w0, 4f
    mov w23, #7
    mov w9, #(PB_TAME | PB_OWNED)
    orr w21, w21, w9
    str w21, [x19, #P_BITS]
    ADR x9, _passive_player_uuid
    ldp x10, x11, [x9]
    add x9, x19, #NA_OWNER
    stp x10, x11, [x9]
    bl Lmark
    mov x0, x19
    bl _nav_stop
    mov x0, x19
    mov x1, #0
    bl _ai_set_target
    mov w0, #TR_TAME_ANIMAL
    mov x1, x19
    bl _adv_entity
4:  mov x0, x19
    mov w1, w23
    bl _awater_event
    bl Leats
    b 7f
5:  ldp s0, s1, [x19, #EN_HEALTH]
    fcmp s0, s1
    b.pl 6f
    mov w0, w22                 ; TamableAnimal.feed: twice its nutrition (fish buckets have one too), or one
    bl _item_rec
    ldrh w23, [x0, #IT_FOOD]
    fmov s8, #1.0
    cbz w23, 51f
    mov w0, #SEC_FOODS
    mov x1, #0
    bl _pack_sec
    mov w10, #FD_SIZE
    umaddl x9, w23, w10, x0
    ldr w9, [x9, #FD_NUTRITION]
    lsl w9, w9, #1
    scvtf s8, w9
51: ldp s0, s1, [x19, #EN_HEALTH]
    fadd s0, s0, s8
    fminnm s0, s0, s1
    str s0, [x19, #EN_HEALTH]
    bl Leats
    b 7f
6:  ldr w9, [x19, #W_AGE]
    ldr w10, [x19, #W_LOVE]
    cbnz w9, 8f
    cmp w10, #0
    b.gt 8f
    mov w9, #600
    str w9, [x19, #W_LOVE]
    ADR x9, _passive_player_uuid
    ldp x10, x11, [x9]
    STPO x10, x11, x19, W_CAUSE
    ldr w9, [x19, #W_BITS]
    orr w9, w9, #WB_CAUSE
    str w9, [x19, #W_BITS]
    mov x0, x19
    bl _aw_sync
    bl Leats
    mov x0, x19
    mov w1, #18                 ; hearts
    bl _awater_event
7:  XID w0, X_INBUCKET          ; a fish leaves its water in the bucket
    bl Ltagged
    mov w9, w0
    mov w0, #PR_CONSUMED
    cbz w9, 9f
    ADR x0, _passive_give
    XID w1, X_WATERB
    mov w2, #1
    bl _item_set
    mov w0, #PR_SWAPPED
    b 9f
8:  mov w0, #PR_PASS
9:  LEAVE

; ================================================================ young, spawning, saving
; breed(EN *parent, EN *partner): Animal.spawnChildFromBreeding; a tame parent's young is tame too
Lbreed:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr x23, [x0, #EN_LEVEL]
    bl _aw_credit
    mov w24, w0
    bl _aw_rest
    mov x0, x19
    mov w1, #18
    bl _awater_event
    bl _aw_breed_orb
    mov x0, x23
    ldr w1, [x19, #EN_TYPE]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _ent_spawn
    cbz x0, 9f
    mov x21, x0
    movi v0.2d, #0              ; it looks south
    add x9, x21, #EN_YAW
    stp q0, q0, [x9]
    bl _awater_new
    ldr w9, [x19, #P_BITS]
    tst w9, #PB_TAME
    b.eq 1f
    mov w10, #(PB_TAME | PB_OWNED)
    and w9, w9, w10
    str w9, [x21, #P_BITS]
    add x9, x19, #NA_OWNER
    ldp x10, x11, [x9]
    add x9, x21, #NA_OWNER
    stp x10, x11, [x9]
    ldr w9, [x21, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x21, #EN_FLAGS]
    mov x22, x19
    mov x19, x21
    bl Lmark
    mov x19, x22
1:  mov x0, x21
    mov w1, #-24000
    bl _awater_set_age
    cbz w24, 9f
    mov x0, x19
    mov x1, x20
    mov x2, x21
    bl _adv_bred
9:  LEAVE

; _naut_finalize: see _awater_finalize_g: the zombie's looks by its biome, then 2400 to 3600 ticks to the first prey
FN _naut_finalize
    ldr w9, [x19, #EN_TYPE]
    XID w10, X_ZOMBIE
    cmp w9, w10
    b.ne 3f
    mov w24, #0
    adrp x9, _passive_biome_fn@PAGE
    ldr x9, [x9, _passive_biome_fn@PAGEOFF]
    cbz x9, 2f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    mov x0, x20
    blr x9
    tbnz w0, #31, 2f
    mov w1, w0
    XID w0, X_CORAL
    tbnz w0, #31, 2f
    bl _tag_has
    mov w24, w0
2:  mov w1, #1                  ; a choice among one
    bl _aw_lbound
    str w24, [x19, #NA_VAR]
3:  mov w1, #1201
    bl _aw_lbound
    add w0, w0, #2400
    str w0, [x19, #NA_WAIT]
    mov x9, #NEVER
    str x9, [x19, #NA_TTL]
    b _aw_fin_age

; _naut_write(x19 EN*, x20 NW*)
FN _naut_write
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w9, [x19, #P_BITS]
    tst w9, #PB_OWNED
    b.eq 1f
    mov x0, x20
    CSTR x1, "Owner"
    add x2, x19, #NA_OWNER
    bl _awater_uuid_write
1:  mov x0, x20
    CSTR x1, "Sitting"
    ldr w9, [x19, #P_BITS]
    ubfx w2, w9, #2, #1         ; PB_SIT
    bl _nbtw_byte
.macro OPEN key
    mov x0, x20
    CSTR x1, "\key"
    bl _nbtw_begin
.endm
.macro SHUT n=1
.rept \n
    mov x0, x20
    bl _nbtw_end
.endr
.endm
    OPEN "Brain"
    OPEN "memories"
    ldr x9, [x19, #NA_TTL]
    tbnz x9, #63, 3f
    OPEN "minecraft:attack_target_cooldown"
    mov x0, x20
    CSTR x1, "value"
    ldrsw x2, [x19, #NA_WAIT]
    bl _nbtw_int
    ldr x2, [x19, #NA_TTL]
    mov x9, #NEVER
    cmp x2, x9
    b.eq 2f
    mov x0, x20
    CSTR x1, "ttl"
    bl _nbtw_long
2:  SHUT
3:  SHUT 2
    ldr w9, [x19, #EN_TYPE]
    XID w10, X_ZOMBIE
    cmp w9, w10
    b.ne 4f
    ldr w1, [x19, #NA_VAR]
    ADR x0, Lnamed
    bl _aw_nth
    mov x2, x0
    mov x0, x20
    CSTR x1, "variant"
    bl _nbtw_string
4:  ldp x29, x30, [sp], #16
    ret
.set VX, 48                     ; an NV of nbt.s
; _naut_read(x19 EN*, x20 const NV *compound)
FN _naut_read
    ENTER 4*VX
    str wzr, [x19, #NA_WAIT]
    mov x9, #-1
    str x9, [x19, #NA_TTL]
    mov x0, x20
    CSTR x1, "Owner"
    add x2, x19, #NA_OWNER
    bl _awater_uuid_read
    mov w21, #0
    mov w9, #(PB_TAME | PB_OWNED)
    cmp w0, #0
    csel w21, w9, wzr, ne
    CSTR x2, "Sitting"
    bl _aw_num
    tst w0, #0xff
    orr w9, w21, #PB_SIT
    csel w21, w9, w21, ne
    ldr w9, [x19, #P_BITS]
    mov w10, #(PB_TAME | PB_OWNED | PB_SIT)
    bic w9, w9, w10
    orr w9, w9, w21
    str w9, [x19, #P_BITS]
    bl Lmark
    mov x0, sp                  ; a colour nobody knows changes nothing
    mov x1, x20
    CSTR x2, "variant"
    bl _nbtr_get
    cbz w0, 1f
    mov x0, sp
    add x1, sp, #VX
    mov x2, #64
    bl _nbtr_str
    tbnz w0, #31, 1f
    ADR x0, Lvariants
    add x1, sp, #VX
    bl _aw_whichis
    tbnz w0, #31, 1f
    ldr w9, [x19, #EN_TYPE]
    XID w10, X_ZOMBIE
    cmp w9, w10
    b.ne 1f
    str w0, [x19, #NA_VAR]
1:  mov x0, sp
    mov x1, x20
    CSTR x2, "Brain"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    add x0, sp, #VX
    mov x1, sp
    CSTR x2, "memories"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    add x0, sp, #2*VX
    add x1, sp, #VX
    CSTR x2, "minecraft:attack_target_cooldown"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    add x0, sp, #3*VX
    add x1, sp, #2*VX
    CSTR x2, "value"
    bl _nbtr_get
    cmp w0, #3                  ; an int and nothing else
    b.ne 9f
    add x0, sp, #3*VX
    bl _nbtr_int
    str w0, [x19, #NA_WAIT]
    mov x9, #NEVER
    str x9, [x19, #NA_TTL]
    add x0, sp, #3*VX
    add x1, sp, #2*VX
    CSTR x2, "ttl"
    bl _nbtr_get
    cbz w0, 9f
    add x0, sp, #3*VX
    bl _nbtr_int
    str x0, [x19, #NA_TTL]
9:  LEAVE
