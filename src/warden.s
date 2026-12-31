; The warden: anger, what it hears, its brain, roar, blow, sonic boom, digging, saving. Main thread only. The manual is
; docs/PARITY-warden.md. Ported from reference/horizon/crates/horizon-client/src: mobs/warden.rs, mobs/warden_brain.rs,
; game/blocks/sculk.rs (warden_listen), crates/horizon-client-render/src/sculk.rs (Data, Selector, VibrationEvent).
;
;   _warden_init()                      after the other mobs' inits. Again is fine
;   _warden_new(EN* or 0, d0 bonus)     from sculk.s: a shrieker called it, it emerges. With 0: 1, there are wardens
;   _warden_disables(EN*) -> w0 1       from vitals.s: its blow puts a shield out of use, as an axe does
;
; The brain itself runs in animal_water_brain.s. Its behaviours here get x19 EN*, x20 AI*, x21 BR*, x22 BE*, x23 BD*,
; x24 game time, x25 BK* and keep x19 to x28. What a warden has beyond a brain is a WR, its address is in AI_USER.
.set BRAIN_DEFS_ONLY, 1
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "blk.inc"
.include "ge.inc"
.include "../animal_water_brain.s"

; ================================================================ layouts
; memories of its own (warden_brain.rs Memories)
.set M_ROAR, M_FREE             ; roar_target, WO_ROAR
.set M_DIST, M_FREE+1           ; disturbance_location, WO_DIST
.set M_RECENT, M_FREE+2         ; recent_projectile
.set M_SNIFF, M_FREE+3          ; is_sniffing
.set M_EMERGE, M_FREE+4         ; is_emerging
.set M_ROARDELAY, M_FREE+5      ; roar_sound_delay
.set M_DIGCD, M_FREE+6          ; dig_cooldown
.set M_ROARCD, M_FREE+7         ; roar_sound_cooldown
.set M_SNIFFCD, M_FREE+8        ; sniff_cooldown
.set M_TOUCHCD, M_FREE+9        ; touch_cooldown
.set M_VIBCD, M_FREE+10         ; vibration_cooldown
.set M_SONICCD, M_FREE+11       ; sonic_boom_cooldown
.set M_SONICSCD, M_FREE+12      ; sonic_boom_sound_cooldown
.set M_SONICDELAY, M_FREE+13    ; sonic_boom_sound_delay
.set WO_ROAR, BR_OWN            ; WH
.set WO_DIST, BR_OWN+16         ; i32[3]
; activities
.set WA_EMERGE, ACT_OWN
.set WA_DIG, ACT_OWN+1
.set WA_ROAR, ACT_OWN+2
.set WA_SEEK, ACT_OWN+3         ; investigate
.set WA_SNIFF, ACT_OWN+4
; poses: Entity's Pose ordinals
.set PS_STAND, 0
.set PS_ROAR, 11
.set PS_SNIFF, 12
.set PS_EMERGE, 13
.set PS_DIG, 14
; what entmodel.s draws
.set WD_TENDRIL, EN_DATA0       ; f32 0..1
.set WD_ATTACK, EN_DATA0+4      ; the age an animation began, 0 = it does not run
.set WD_SONIC, EN_DATA0+8
.set WD_DIG, EN_DATA0+12
.set WD_EMERGE, EN_DATA0+16
.set WD_ROAR, EN_DATA0+20
.set WD_SNIFF, EN_DATA0+24
.set WD_HEART, EN_DATA0+28      ; f32 0..1

; VI, SC, CX: a vibration, a listener, the context of an event, as sculk.s has them
.set VI_POS, 0
.set VI_EV, 24                  ; u32 GE_ + 1, 0 none
.set VI_DIST, 28
.set VI_SRC, 32                 ; u32 SRC_, i32 id
.set VI_OWN, 40
.set VI_UUID, 48
.set VI_OUUID, 64
.set VI_SIZE, 80
.set CX_FLAGS, 80
.set CX_BLOCK, 84
.set SRC_PLAYER, 1
.set SRC_ENT, 2
.set CF_SPEC, 1
.set CF_CAREFUL, 2
.set CF_DAMP, 4
.set SC_CUR, 0
.set SC_SEL, 80
.set SC_TICK, 160
.set SC_TRAVEL, 168
.set SC_FLAGS, 172
.set SC_SIZE, 176

; SU: a suspect, 32 bytes. One that is away has only its UUID
.set SU_WHO, 0                  ; WH, the anger where its padding is
.set SU_ANGER, 12               ; i32
.set SU_UUID, 16                ; u64[2]
.set SU_SIZE, 32
.set SU_SHIFT, 5
.set SU_MAX, 48                 ; the calmest is forgotten when there are more
; WR: what a warden has beyond its brain
.set WR_EN, 0                   ; EN*, 0 = free
.set WR_ID, 8                   ; i32 its id
.set WR_CLIENT, 12              ; i32 anger its heart beats with, brought up to date every second
.set WR_HIGH, 16                ; i32 highest anger
.set WR_NLIVE, 20
.set WR_NAWAY, 24
.set WR_CONV, 28                ; i32 conversion_delay
.set WR_NHURT, 32
.set WR_TENDRIL, 36             ; i32 10..0
.set WR_HEART, 40
.set WR_AMB, 44                 ; i32 ambient sound timer
.set WR_POSE, 48                ; u32 PS_
.set WR_SC, 64                  ; SC: what it hears
.set WR_HURT, 240               ; {WH with u32 1 = direct in its padding}[HURTS]
.set HURTS, 8
.set WR_LIVE, 384               ; SU[SU_MAX], the angriest first
.set WR_AWAY, WR_LIVE + SU_MAX*SU_SIZE
.set WR_SIZE, WR_AWAY + SU_MAX*SU_SIZE
.set WARDENS, 128
.set WR_DIRECT, 12

.set DEFAULT_ANGER, 35          ; warden.rs
.set PROJECTILE_ANGER, 10
.set HURT_ANGER, 100            ; ANGRY 80 + ON_HURT_ANGER_BOOST 20
.set MAX_ANGER, 150
.set AGITATED, 40
.set ANGRY, 80
.set PLAYER_ID, 0x7fffffff      ; EN_OWNER of what belongs to the local player
.set NV_SIZE, 48                ; nbt.s
.set NV_PTR, 0
.set NV_COUNT, 20
.set NI_SIZE, 32
.set TAG_INT, 3
.set TAG_LONG, 4
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set TAG_INTS, 11
.set PO_FLAGS, 32               ; particle.s
.set PO_SCALE, 16
.set PO_TARGET, 64
.set PO_TICKS, 88
.set PO_SIZE, 112
.set POF_TARGET, 4

; wd: what init looked up
.set WD_READY, 0
.set WD_TYPE, 4                 ; entity types
.set WD_STAND, 8
.set WD_DMOB, 12                ; damage types
.set WD_DSONIC, 16
.set WD_DMAGIC, 20              ; indirect_magic
.set WD_DBLAST, 24              ; player_explosion
.set WD_TPROJ, 28               ; tag is_projectile
.set WD_XDARK, 32               ; effect
.set WD_PVIB, 36                ; particles T_*
.set WD_PBOOM, 40
.set WD_PBLOCK, 44
.set WD_AIR, 48                 ; block
.set WD_ETS, 56                 ; ET*
.set WD_S, 64                   ; sounds
.set WS_EMERGE, WD_S
.set WS_DIG, WD_S+4
.set WS_AGITATED, WD_S+8
.set WS_SNIFF, WD_S+12
.set WS_ROAR, WD_S+16
.set WS_CHARGE, WD_S+20
.set WS_BOOM, WD_S+24
.set WS_IMPACT, WD_S+28
.set WS_CLICKS, WD_S+32
.set WS_LISTEN, WD_S+36
.set WS_LISTENANGRY, WD_S+40
.set WS_AMBIENT, WD_S+44
.set WS_ANGRY, WD_S+48
.set WS_HEART, WD_S+52
.ifndef WRD_DEFS_ONLY
.ifdef WRD_TEST                 ; test/t_warden.s calls these itself
.globl wd_make, wd_more, wd_calm, wd_cool, wd_sort, wd_anger, wd_active, wd_angry_at, wd_can, wd_angers, wd_fight, wd_prey
.globl wd_beat, wd_schedule, wd_receive, wd_disturb, wd_ai, wd_touch
.endif
.zerofill __DATA,__bss,wd,128,3
.zerofill __DATA,__bss,wd_pool,WARDENS*WR_SIZE,4
.zerofill __DATA,__bss,wd_top,4,2       ; records in use lie below this one
.zerofill __DATA,__bss,wd_count,4,2     ; how many are in use
.zerofill __DATA,__bss,wd_hooked,4,2    ; 1 = wd_hear is in the chain of _ge_mob_fn
.zerofill __DATA,__bss,wd_next,8,3      ; who had the hook before
.zerofill __DATA,__bss,wd_rng,32,3      ; for what is only seen and heard here

.macro WDI w, o                 ; \w = field \o of wd, clobbers x16
    adrp x16, wd@PAGE
    add x16, x16, wd@PAGEOFF
    ldr \w, [x16, #\o]
.endm
.macro FSC s, v                 ; f32 constant, clobbers x9
    adr x9, 7770f
    ldr \s, [x9]
    b 7771f
7770: .float \v
7771:
.endm
.macro FDC d, v
    adr x9, 7770f
    ldr \d, [x9]
    b 7771f
    .p2align 2
7770: .double \v
7771:
.endm
.macro ALIVE e                  ; eq = alive and not removed. Clobbers w9, w10
    ldr w9, [\e, #EN_FLAGS]
    mov w10, #(EF2_ALIVE | EF2_REMOVED)
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
.endm
; the brain's registers from x19; \none without a brain
.macro BREGS none
    ldr x20, [x19, #EN_AI]
    cbz x20, \none
    mov w9, #AI_TARGETS
    add x21, x20, x9
    ldr x25, [x21]
    cbz x25, \none
    ldr x9, [x20, #AI_USER]
    cbz x9, \none
    ldr x9, [x19, #EN_LEVEL]
    ldr x24, [x9, #LVL_TIME]
.endm
.macro WREC x                   ; its WR
    ldr \x, [x20, #AI_USER]
.endm
.macro TTL m, n                 ; memory \m for \n ticks. Clobbers x9-x11
    mov x11, #\n
    MTTL \m, x11
.endm
.macro BVDEF name, start, tick, stop, flags=0
\name: .quad \start, \tick, \stop, \flags
.endm

.section __TEXT,__const
wd_ge:                          ; u8 1 = it listens to it, 2 = not from somebody who sneaks, 0x80.. the frequency at +1
.macro WGE name, freq, flags
    .ifc \name, flap
    .byte (\flags) << 1, \freq
    .else
    .if \freq
    .byte ((\flags) << 1) | 1, \freq
    .else
    .ifc \name, shriek
    .byte ((\flags) << 1) | 1, 0
    .else
    .ifc \name, sculk_sensor_tendrils_clicking
    .byte ((\flags) << 1) | 1, 0
    .else
    .byte (\flags) << 1, 0
    .endif
    .endif
    .endif
    .endif
.endm
    GE_LIST WGE

.section __DATA,__const
.p2align 3
    BVDEF wv_looktarget, ws_looktarget, 0, 0, BVF_ONCE
    BVDEF wv_unmount, ws_unmount, 0, 0, BVF_ONCE
    BVDEF wv_dig, ws_dig, wt_yes, we_dig
    BVDEF wv_roartarget, ws_roartarget, 0, 0, BVF_ONCE
    BVDEF wv_emerge, ws_emerge, wt_yes, we_emerge
    BVDEF wv_sniffing, ws_sniffing, wt_yes, we_sniffing
    BVDEF wv_seek, ws_seek, 0, 0, BVF_ONCE
    BVDEF wv_roar, ws_roar, wt_roar, we_roar
    BVDEF wv_digcd, ws_digcd, 0, 0, BVF_ONCE
    BVDEF wv_trysniff, ws_trysniff, 0, 0, BVF_ONCE
    BVDEF wv_stopattack, ws_stopattack, 0, 0, BVF_ONCE
    BVDEF wv_lookprey, ws_lookprey, 0, 0, BVF_ONCE
    BVDEF wv_chase, ws_chase, 0, 0, BVF_ONCE
    BVDEF wv_sonic, ws_sonic, wt_sonic, we_sonic
    BVDEF wv_melee, ws_melee, 0, 0, BVF_ONCE
; WardenAi's activities by priority, those of one priority as their slots come (warden_brain.rs)
wd_list:
    BD _bv_swim, ACT_CORE, 60, 60
    BD wv_unmount, WA_DIG
    BD wv_looktarget, ACT_CORE
    BD wv_dig, WA_DIG, 100, 100
    BD _bv_look, ACT_CORE, 45, 90
    BD _bv_move, ACT_CORE, 150, 250
    BD wv_roartarget, WA_SNIFF
    BD wv_emerge, WA_EMERGE, 134, 134
    BD wv_roartarget, WA_SEEK
    BD wv_sniffing, WA_SNIFF, 84, 84
    BD wv_seek, WA_SEEK
    BD wv_roartarget, ACT_IDLE
    BD wv_roar, WA_ROAR, 84, 84
    BD wv_digcd, ACT_FIGHT
    BD wv_trysniff, ACT_IDLE
    BD wv_stopattack, ACT_FIGHT
    BD _bv_gate, ACT_IDLE, GTF_SHUFFLE, M_SNIFF+1, 0, 21, 2
    BD wv_lookprey, ACT_FIGHT
    BD wv_chase, ACT_FIGHT
    BD wv_sonic, ACT_FIGHT, 60, 60
    BD wv_melee, ACT_FIGHT
    BD _bv_stroll, ACT_KID, 0, 0, 0.5, 0, 0, 2      ; 21
    BD _bv_nothing, ACT_KID, 30, 60
wd_sensors: .quad _bs_players, wd_sense
wd_brain:
    .quad wd_list, wd_sensors, 0, wd_activity, wd_post, 0, 0, 0, 0
    .long 21, 23, 2, 0
    .float 0, 0, 0
    .long 0
    .float 0
    .long 30, 31, 0
wd_goals:
    GOALS_END
wd_malus:
    .long PT_NORAIL
    .float 0
    .long PT_DAMAGE
    .float 8
    .long PT_POWDERSNOW
    .float 8
    .long PT_LAVA
    .float 8
    .long PT_FIRE
    .float 0
    .long PT_NEARFIRE
    .float 0
    .long -1, 0
.p2align 3
wd_spec:
    .quad wd_goals, 0
    .long SPF_FLOAT | SPF_HCOST, NAV_GROUND, MV_GROUND, LK_DEFAULT
    .space SP_MALUS - SP_LOOK - 4
    .quad wd_malus, 0, wd_walkval, wd_ai
    .space SP_SIZE - SP_CUSTOM - 8
.text
.p2align 2

; ================================================================ who
; border(x19 EN*, w1 x, w3 z) -> w0 1 inside the world border
wd_border:
    adrp x16, _blk_fx@PAGE
    add x16, x16, _blk_fx@PAGEOFF
    ldr x16, [x16, #8*FX_BORDER]
    cbz x16, 1f
    ldr x0, [x19, #EN_LEVEL]
    mov w2, #0
    br x16
1:  mov w0, #1
    ret

; _warden_can(x0 who, x19 EN*) -> w0 1: Warden.canTargetEntity. warden.rs can_target
wd_can:
    cbnz x0, 1f
    ret
1:  ENTER
    mov x26, x0
    ldr x9, [x19, #EN_LEVEL]
    cmp x0, #1
    b.ne 2f
    ADR x10, _ai_player
    ldr w11, [x10, #PV_FLAGS]
    mov w12, #(TIF_PRESENT | TIF_ALIVE | TIF_CREATIVE | TIF_SPECTATOR)
    and w11, w11, w12
    cmp w11, #(TIF_PRESENT | TIF_ALIVE)
    b.ne 8f
    ldr x11, [x10, #PV_LEVEL]
    cbz x11, 11f
    cmp x11, x9
    b.ne 8f
11: ldr d8, [x10, #PV_BOX]
    ldp d9, d10, [x10, #PV_BOX+16]
    ldr d11, [x10, #PV_BOX+40]
    b 3f
2:  ALIVE x26
    b.ne 8f
    ldr x10, [x26, #EN_LEVEL]
    ldr x9, [x19, #EN_LEVEL]
    cmp x10, x9
    b.ne 8f
    ldr s0, [x26, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 8f
    ldr w9, [x26, #E_PF]
    tst w9, #PF_INVULN
    b.ne 8f
    ldr w9, [x26, #EN_TYPE]
    WDI w10, WD_TYPE
    WDI w11, WD_STAND
    cmp w9, w10
    ccmp w9, w11, #4, ne
    b.eq 8f
    ldr s0, [x26, #EN_WIDTH]
    fcvt d0, s0
    fmov d1, #0.5
    fmul d0, d0, d1
    ldr d1, [x26, #EN_POS]
    ldr d2, [x26, #EN_POS+16]
    fsub d8, d1, d0
    fsub d9, d2, d0
    fadd d10, d1, d0
    fadd d11, d2, d0
3:  fcvtms w1, d8                       ; its box within the border
    fcvtms w3, d9
    bl wd_border
    cbz w0, 8f
    FDC d0, 1e-5
    fsub d10, d10, d0
    fsub d11, d11, d0
    fcvtms w1, d10
    fcvtms w3, d11
    bl wd_border
    cbz w0, 8f
    mov x0, x19                         ; Entity.isAlliedTo
    bl _sb_who
    cbz x0, 7f
    bl _sb_team_of
    cbz x0, 7f
    mov x27, x0
    ADR x0, _sb_me
    cmp x26, #1
    b.eq 4f
    mov x0, x26
    bl _sb_who
    cbz x0, 7f
4:  bl _sb_team_of
    cmp x0, x27
    b.eq 8f
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; by_uuid(x19 EN*, x0, x1 as EN_UUID) -> who in this level, 0 nobody
wd_by_uuid:
    orr x9, x0, x1
    cbz x9, 8f
    ADR x9, _passive_player_uuid
    ldp x10, x11, [x9]
    cmp x10, x0
    ccmp x11, x1, #0, eq
    ldr x12, [x19, #EN_LEVEL]
    b.ne 1f
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    tst w10, #TIF_PRESENT
    b.eq 8f
    ldr x10, [x9, #PV_LEVEL]
    cmp x10, #0
    ccmp x10, x12, #4, ne
    b.ne 8f
    mov x0, #1
    ret
1:  ldr x9, [x12, #LVL_ENTS]
    cbz x9, 8f
    ldr x9, [x9]                        ; LE_HEAD
2:  cbz x9, 8f
    ldp x10, x11, [x9, #EN_UUID]
    cmp x10, x0
    ccmp x11, x1, #0, eq
    b.ne 3f
    ldr w10, [x9, #EN_FLAGS]
    mov w11, #EF2_REMOVED
    tst w10, w11
    b.ne 3f
    mov x0, x9
    ret
3:  ldr x9, [x9, #E_LNEXT]
    b 2b
8:  mov x0, #0
    ret

; ref(x0 of a VI's source or owner, x1 its UUID) -> who, 0 when it is gone. A loaded one has only the UUID
wd_ref:
    ldr w9, [x0]
    cmp w9, #SRC_PLAYER
    b.eq 1f
    cbz w9, 2f
    ldr w0, [x0, #4]
    b _ent_by_id
1:  mov x0, #1
    ret
2:  ldp x0, x1, [x1]
    b wd_by_uuid

; ================================================================ anger (warden.rs AngerManagement)
; find(x0 WR*, x1 who) -> x0 SU*, 0 not suspected. Leaf
wd_find:
    ldr w9, [x0, #WR_NLIVE]
    add x0, x0, #WR_LIVE
    mov w10, #0
    cmp x1, #1
    b.ls 1f
    ldr w10, [x1, #EN_ID]
1:  cbz w9, 3f
    ldr x11, [x0, #SU_WHO+WH_WHO]
    ldr w12, [x0, #SU_WHO+WH_ID]
    cmp x11, x1
    ccmp w12, w10, #0, eq
    b.eq 2f
    add x0, x0, #SU_SIZE
    sub w9, w9, #1
    b 1b
3:  mov x0, #0
2:  ret

; drop(x0 the list, x1 its length, w2 which): takes one out, the others move up. Leaf
wd_drop:
    ldr w9, [x1]
    sub w9, w9, #1
    str w9, [x1]
1:  cmp w2, w9
    b.hs 2f
    add w10, w2, #1
    add x11, x0, w10, uxtw #4
    add x11, x11, w10, uxtw #4
    ldp q0, q1, [x11]
    stp q0, q1, [x11, #-SU_SIZE]
    mov w2, w10
    b 1b
2:  ret

; \w = how early the suspect at \x comes: the angry first, then players, then by anger. Clobbers w13, w14
.macro SUKEY w, x
    ldr w13, [\x, #SU_ANGER]
    ldr x14, [\x]
    cmp x14, #1
    cset w14, eq
    add w14, w13, w14, lsl #20
    cmp w13, #ANGRY
    cset w13, ge
    add \w, w14, w13, lsl #21
.endm
; sort(x0 WR*): sort_and_update_highest: a stable sort. Leaf
wd_sort:
    ldr w9, [x0, #WR_NLIVE]
    add x1, x0, #WR_LIVE
    str wzr, [x0, #WR_HIGH]
    mov w2, #0
1:  cmp w2, w9
    b.hs 9f
    add x3, x1, w2, uxtw #4
    add x3, x3, w2, uxtw #4
    ldr w10, [x3, #SU_ANGER]
    ldr w11, [x0, #WR_HIGH]
    cmp w10, w11
    csel w10, w10, w11, gt
    str w10, [x0, #WR_HIGH]
    ldp q0, q1, [x3]
    SUKEY w4, x3
2:  cmp x3, x1
    b.eq 3f
    sub x5, x3, #SU_SIZE
    SUKEY w6, x5
    cmp w6, w4
    b.ge 3f
    ldp q2, q3, [x5]
    stp q2, q3, [x3]
    mov x3, x5
    b 2b
3:  stp q0, q1, [x3]
    add w2, w2, #1
    b 1b
9:  ret

; more(x0 WR*, x1 who, w2 amount) -> w0 its anger now: AngerManagement.increase
wd_more:
    ENTER
    mov x22, x0
    mov x23, x1
    mov w24, w2
    bl wd_find
    cbz x0, 1f
    ldr w9, [x0, #SU_ANGER]
    add w24, w24, w9
    mov w9, #MAX_ANGER
    cmp w24, w9
    csel w24, w24, w9, lt
    str w24, [x0, #SU_ANGER]
    b 5f
1:  mov w9, #MAX_ANGER
    cmp w24, w9
    csel w24, w24, w9, lt
    ldr w25, [x22, #WR_NLIVE]
    cmp w25, #SU_MAX
    b.lo 2f
    sub w25, w25, #1                    ; the last one makes room
2:  add w9, w25, #1
    str w9, [x22, #WR_NLIVE]
    add x26, x22, #WR_LIVE
    add x26, x26, w25, uxtw #SU_SHIFT-1
    add x26, x26, w25, uxtw #SU_SHIFT-1
    mov x0, x26
    mov x1, x23
    bl _ai_remember
    ADR x9, _passive_player_uuid
    cmp x23, #1
    add x10, x23, #EN_UUID
    csel x9, x9, x10, eq
    ldp x27, x28, [x9]
    stp x27, x28, [x26, #SU_UUID]
    b.ne 4f
    ldr w9, [x22, #WR_NAWAY]            ; a player gets back what was kept for them, without a limit
    add x10, x22, #WR_AWAY
    mov w2, #0
3:  cmp w2, w9
    b.hs 4f
    ldp x11, x12, [x10, #SU_UUID]
    cmp x11, x27
    ccmp x12, x28, #0, eq
    b.eq 31f
    add x10, x10, #SU_SIZE
    add w2, w2, #1
    b 3b
31: ldr w9, [x10, #SU_ANGER]
    add w24, w24, w9
    add x0, x22, #WR_AWAY
    add x1, x22, #WR_NAWAY
    bl wd_drop
4:  str w24, [x26, #SU_ANGER]
5:  mov x0, x22
    bl wd_sort
    mov w0, w24
    LEAVE

; calm(x0 WR*, x1 who): AngerManagement.clear
wd_calm:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl wd_find
    cbz x0, 1f
    ldr x9, [sp, #16]
    add x10, x9, #WR_LIVE
    sub x2, x0, x10
    lsr x2, x2, #SU_SHIFT
    mov x0, x10
    add x1, x9, #WR_NLIVE
    bl wd_drop
1:  ldr x0, [sp, #16]
    bl wd_sort
    ldp x29, x30, [sp], #32
    ret

; cool(x19 EN*, x0 WR*): AngerManagement.tick, once a second
wd_cool:
    ENTER
    mov x22, x0
    ldr w9, [x22, #WR_CONV]
    subs w9, w9, #1
    str w9, [x22, #WR_CONV]
    b.gt 5f
    mov w9, #2
    str w9, [x22, #WR_CONV]
    mov w23, #0                         ; convertFromUuids: who is back
1:  ldr w9, [x22, #WR_NAWAY]
    cmp w23, w9
    b.hs 5f
    add x26, x22, #WR_AWAY
    add x26, x26, w23, uxtw #4
    add x26, x26, w23, uxtw #4
    ldp x0, x1, [x26, #SU_UUID]
    bl wd_by_uuid
    cbz x0, 4f
    mov x27, x0
    mov x1, x0
    mov x0, x22
    bl wd_find
    ldr w10, [x26, #SU_ANGER]
    cbz x0, 2f
    ldr w9, [x0, #SU_ANGER]
    add w9, w9, w10
    str w9, [x0, #SU_ANGER]
    b 3f
2:  ldr w25, [x22, #WR_NLIVE]
    cmp w25, #SU_MAX
    b.hs 4f
    add w9, w25, #1
    str w9, [x22, #WR_NLIVE]
    add x0, x22, #WR_LIVE
    add x0, x0, w25, uxtw #4
    add x0, x0, w25, uxtw #4
    ldr q0, [x26, #SU_UUID]
    str q0, [x0, #SU_UUID]
    str w10, [x0, #SU_ANGER]
    mov x1, x27
    bl _ai_remember
3:  add x0, x22, #WR_AWAY
    add x1, x22, #WR_NAWAY
    mov w2, w23
    bl wd_drop
    b 1b
4:  add w23, w23, #1
    b 1b
5:  mov w23, #0                         ; those who are away
6:  ldr w9, [x22, #WR_NAWAY]
    cmp w23, w9
    b.hs 7f
    add x26, x22, #WR_AWAY
    add x9, x26, w23, uxtw #4
    add x9, x9, w23, uxtw #4
    ldr w10, [x9, #SU_ANGER]
    subs w10, w10, #1
    b.le 61f
    str w10, [x9, #SU_ANGER]
    add w23, w23, #1
    b 6b
61: mov x0, x26
    add x1, x22, #WR_NAWAY
    mov w2, w23
    bl wd_drop
    b 6b
7:  mov w23, #0                         ; and those who are here
71: ldr w9, [x22, #WR_NLIVE]
    cmp w23, w9
    b.hs 8f
    add x26, x22, #WR_LIVE
    add x26, x26, w23, uxtw #4
    add x26, x26, w23, uxtw #4
    ldr w9, [x26, #SU_ANGER]
    cmp w9, #1
    b.le 72f
    mov x0, x26
    bl _ai_who
    bl wd_can
    cbz w0, 72f
    ldr w9, [x26, #SU_ANGER]
    sub w9, w9, #1
    str w9, [x26, #SU_ANGER]
    add w23, w23, #1
    b 71b
72: add x0, x22, #WR_LIVE
    add x1, x22, #WR_NLIVE
    mov w2, w23
    bl wd_drop
    b 71b
8:  mov x0, x22
    bl wd_sort
    LEAVE

; prey() -> x0 who it fights if that is still a valid target: Warden.getTarget (warden.rs valid_brain_target)
wd_prey:
    LACKS M_ATTACK, 8f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    add x0, x21, #BR_ATTACK
    bl _ai_who
    str x0, [sp, #16]
    bl wd_can
    cmp w0, #0
    ldr x0, [sp, #16]
    csel x0, x0, xzr, ne
    ldp x29, x30, [sp], #32
    ret
8:  mov x0, #0
    ret
; anger() -> w0: getActiveAnger: at the one it fights, else the highest
wd_anger:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl wd_prey
    WREC x9
    ldr w10, [x9, #WR_HIGH]
    cbz x0, 1f
    mov x1, x0
    mov x0, x9
    bl wd_find
    mov w10, #0
    cbz x0, 1f
    ldr w10, [x0, #SU_ANGER]
1:  mov w0, w10
    ldp x29, x30, [sp], #16
    ret
; active() -> x0 the first suspect it may attack: getActiveEntity
wd_active:
    ENTER
    WREC x22
    ldr w23, [x22, #WR_NLIVE]
    add x26, x22, #WR_LIVE
1:  cbz w23, 8f
    mov x0, x26
    bl _ai_who
    mov x27, x0
    bl wd_can
    cbnz w0, 2f
    add x26, x26, #SU_SIZE
    sub w23, w23, #1
    b 1b
2:  mov x0, x27
    LEAVE
8:  mov x0, #0
    LEAVE
; angry_at() -> x0 who, 0 when it is not angry: getEntityAngryAt
wd_angry_at:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl wd_anger
    cmp w0, #ANGRY
    mov x0, #0
    b.lt 1f
    bl wd_active
1:  ldp x29, x30, [sp], #16
    ret

; keepup(): WardenAi.setDigCooldown: a minute from now, if it had one
wd_keepup:
    LACKS M_DIGCD, 1f
    TTL M_DIGCD, 1200
1:  ret

; say(x19 EN*, w0 offset of a sound in wd, s0 volume, w1 1 = with the pitch of its voice)
wd_say:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    str s0, [sp, #20]
    fmov s0, #1.0
    cbz w1, 1f
    mov x0, x19
    bl _ent_voice_pitch
1:  ldr w9, [x19, #E_PF]
    tst w9, #PF_SILENT
    b.ne 2f
    fmov s4, s0
    ldr s3, [sp, #20]
    ldr w9, [sp, #16]
    ADR x10, wd
    ldr w1, [x10, w9, uxtw]
    tbnz w1, #31, 2f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_sound
2:  ldp x29, x30, [sp], #32
    ret
.macro SAY snd, vol, voice=0
    mov w0, #\snd
    fmov s0, #\vol
    mov w1, #\voice
    bl wd_say
.endm

; angers(x0 who, w1 amount, w2 1 with a sound): increaseAngerAt. warden.rs increase_anger
wd_angers:
    cbnz x0, 1f
    ret
1:  ENTER
    mov x26, x0
    mov w27, w1
    mov w28, w2
    ldr w9, [x19, #E_PF]
    tst w9, #PF_NOAI
    b.ne 9f
    bl wd_can
    cbz w0, 9f
    bl wd_keepup
    bl wd_prey
    mov x23, x0
    WREC x0
    mov x1, x26
    mov w2, w27
    bl wd_more
    cmp x26, #1                         ; a player makes it think again about a mob it fights
    b.ne 2f
    cmp x23, #1
    b.eq 2f
    cmp w0, #ANGRY
    b.lt 2f
    MCLR M_ATTACK
2:  cbz w28, 9f
    WREC x9
    ldr w9, [x9, #WR_POSE]
    cmp w9, #PS_ROAR
    b.eq 9f
    bl wd_anger
    cmp w0, #AGITATED
    mov w0, #WS_LISTEN
    mov w9, #WS_LISTENANGRY
    csel w0, w0, w9, lt
    fmov s0, #10.0
    mov w1, #1
    bl wd_say
9:  LEAVE

; ================================================================ poses and memories
; pose(w0 PS_): warden.rs set_pose: its keyframes start, those of the pose before are over
wd_pose:
    ENTER
    mov w22, w0
    WREC x23
    ldr w24, [x23, #WR_POSE]
    cmp w24, w22
    b.eq 9f
    str w22, [x23, #WR_POSE]
    ldr w9, [x19, #EN_AGE]
    cmp w9, #0
    csinc w9, w9, wzr, ne
    cmp w22, #PS_ROAR
    csel w10, w9, wzr, eq
    str w10, [x19, #WD_ROAR]
    cmp w22, #PS_SNIFF
    csel w10, w9, wzr, eq
    str w10, [x19, #WD_SNIFF]
    cmp w22, #PS_EMERGE
    csel w10, w9, wzr, eq
    str w10, [x19, #WD_EMERGE]
    cmp w22, #PS_DIG
    csel w10, w9, wzr, eq
    str w10, [x19, #WD_DIG]
    cmp w22, #PS_EMERGE                 ; in the ground it is one block high
    b.hs 2f
    cmp w24, #PS_EMERGE
    b.lo 9f
    WDI x9, WD_ETS
    ldr w10, [x19, #EN_TYPE]
    add x9, x9, x10, lsl #6
    ldp s0, s1, [x9, #ET_WIDTH]
    ldr s2, [x9, #ET_EYE]
    b 3f
2:  cmp w24, #PS_EMERGE
    b.hs 9f
    ldr s0, [x19, #EN_WIDTH]
    fmov s1, #1.0
    FSC s2, 0.85
3:  mov x0, x19
    bl _ent_set_size
9:  LEAVE
; under() -> ne when it digs or emerges. Clobbers w9
.macro UNDER rec
    ldr w9, [\rec, #WR_POSE]
    cmp w9, #PS_EMERGE
    cset w9, hs
    cmp w9, #0
.endm

; fight(x0 who): WardenAi.setAttackTarget
wd_fight:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    MCLR M_ROAR
    MSET M_ATTACK
    add x0, x21, #BR_ATTACK
    ldr x1, [sp, #16]
    bl _ai_remember
    MCLR M_CANT
    TTL M_SONICCD, 200
    ldp x29, x30, [sp], #32
    ret

; disturb(w1, w2, w3 block): WardenAi.setDisturbanceLocation
wd_disturb:
    ENTER
    mov w26, w1
    mov w27, w2
    mov w28, w3
    bl wd_border
    cbz w0, 9f
    HAVE M_ATTACK, 9f
    bl wd_angry_at
    cbnz x0, 9f
    bl wd_keepup
    TTL M_SNIFFCD, 100
    mov w1, w26
    mov w2, w27
    mov w3, w28
    bl _br_look_block
    TTL M_LOOK, 100
    TTL M_DIST, 100
    add x9, x21, #WO_DIST
    stp w26, w27, [x9]
    str w28, [x21, #WO_DIST+8]
    MCLR M_WALK
9:  LEAVE

; near(x0 who, d0 across, d1 up and down) -> w0 1 when it is closer than both: closerThan
wd_near:
    ENTER TI_SIZE
    fmov d8, d0
    fmov d9, d1
    mov x1, sp
    bl _br_info
    cbz w0, 9f
    ldp d0, d1, [sp, #TI_POS]
    ldr d2, [sp, #TI_POS+16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d2, d2, d2
    fadd d0, d0, d2
    fmul d8, d8, d8
    fabs d1, d1
    fcmp d0, d8
    fccmp d1, d9, #0, mi
    cset w0, mi
9:  LEAVE

; ================================================================ behaviours (warden_brain.rs)
wt_yes:
    mov w0, #1
    ret
wt_no:
    mov w0, #0
    ret

; SetWardenLookTarget: at the block of who it will roar at, else at the disturbance
ws_looktarget:
    HAVE M_ATTACK, wt_no
    ENTER TI_SIZE
    LACKS M_ROAR, 1f
    add x0, x21, #WO_ROAR
    bl _ai_who
    mov x1, sp
    bl _br_info
    cbz w0, 1f
    ldp d0, d1, [sp, #TI_POS]
    ldr d2, [sp, #TI_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    b 2f
1:  LACKS M_DIST, 8f
    add x9, x21, #WO_DIST
    ldp w1, w2, [x9]
    ldr w3, [x21, #WO_DIST+8]
2:  bl _br_look_block
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; ForceUnmount: it gets off, and so does whoever rides it
ws_unmount:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w0, [x19, #EN_ID]
    bl _veh_of
    cbz w0, 1f
    ldr w0, [x19, #EN_ID]
    bl _veh_unlink
    mov w0, #1
1:  ldp x29, x30, [sp], #16
    ret

; Emerging
ws_emerge:
    LACKS M_EMERGE, wt_no
    HAVE M_WALK, wt_no
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, #PS_EMERGE
    bl wd_pose
    SAY WS_EMERGE, 5.0
    mov w0, #1
    ldp x29, x30, [sp], #16
    ret
we_emerge:
    mov w1, #PS_EMERGE
; stands(w1 PS_): up again if it still has that pose
wd_stands:
    WREC x9
    ldr w9, [x9, #WR_POSE]
    cmp w9, w1
    b.ne 1f
    mov w0, #PS_STAND
    b wd_pose
1:  ret

; Digging: gone after five seconds; at once where there is no ground
ws_dig:
    HAVE M_ATTACK, wt_no
    HAVE M_WALK, wt_no
    ldr w9, [x19, #EN_FLAGS]
    mov w10, #(EF2_GROUND | EF2_INWATER | EF2_INLAVA)
    tst w9, w10
    b.eq wt_no
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    tst w9, #EF2_GROUND
    b.eq 1f
    mov w0, #PS_DIG
    bl wd_pose
    SAY WS_DIG, 5.0
    b 2f
1:  SAY WS_AGITATED, 5.0
    bl we_dig
2:  mov w0, #1
    ldp x29, x30, [sp], #16
    ret
we_dig:
    mov x0, x19
    b _ent_remove

; SetRoarTarget
ws_roartarget:
    HAVE M_ROAR, wt_no
    HAVE M_ATTACK, wt_no
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl wd_angry_at
    cbz x0, 1f
    mov x1, x0
    add x0, x21, #WO_ROAR
    bl _ai_remember
    MSET M_ROAR
    MCLR M_CANT
    mov w0, #1
1:  ldp x29, x30, [sp], #16
    ret

; TryToSniff
ws_trysniff:
    HAVE M_SNIFFCD, wt_no
    HAVE M_DIST, wt_no
    LACKS M_PREY, wt_no
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    MSET M_SNIFF
    ldr x0, [x19, #EN_LEVEL]
    add x0, x0, #LVL_RNG
    mov w1, #101
    bl _lr_bound
    add w11, w0, #100
    MTTL M_SNIFFCD, x11
    MCLR M_WALK
    mov w0, #PS_SNIFF
    bl wd_pose
    mov w0, #1
    ldp x29, x30, [sp], #16
    ret

; Sniffing
ws_sniffing:
    LACKS M_SNIFF, wt_no
    HAVE M_ATTACK, wt_no
    HAVE M_WALK, wt_no
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    SAY WS_SNIFF, 5.0
    mov w0, #1
    ldp x29, x30, [sp], #16
    ret
we_sniffing:
    ENTER TI_SIZE
    mov w1, #PS_SNIFF
    bl wd_stands
    MCLR M_SNIFF
    LACKS M_PREY, 9f
    add x0, x21, #BR_PREY
    bl _ai_who
    mov x26, x0
    bl wd_can
    cbz w0, 9f
    mov x0, x26
    fmov d0, #6.0
    fmov d1, #20.0
    bl wd_near
    cbz w0, 1f
    mov x0, x26
    mov w1, #DEFAULT_ANGER
    mov w2, #1
    bl wd_angers
1:  HAVE M_DIST, 9f
    mov x0, x26
    mov x1, sp
    bl _br_info
    cbz w0, 9f
    ldp d0, d1, [sp, #TI_POS]
    ldr d2, [sp, #TI_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    bl wd_disturb
9:  LEAVE

; GoToDisturbance
ws_seek:
    HAVE M_ATTACK, wt_no
    HAVE M_WALK, wt_no
    LACKS M_DIST, wt_no
    ENTER
    add x9, x21, #WO_DIST
    ldp w26, w27, [x9]
    ldr w28, [x21, #WO_DIST+8]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    sub w9, w9, w26
    sub w10, w10, w27
    sub w11, w11, w28
    smull x9, w9, w9
    smaddl x9, w10, w10, x9
    smaddl x9, w11, w11, x9
    cmp x9, #4                          ; closer than two blocks
    b.lt 9f
    ldr x22, [x19, #EN_LEVEL]           ; BehaviorUtils.. nearby: one off in x and z
    add x22, x22, #LVL_RNG
    mov x0, x22
    mov w1, #3
    bl _lr_bound
    add w26, w26, w0
    sub w26, w26, #1
    mov x0, x22
    mov w1, #3
    bl _lr_bound
    add w28, w28, w0
    sub w28, w28, #1
    mov w1, w26
    mov w2, w27
    mov w3, w28
    bl _br_look_block
    FSC s0, 0.7
    mov w4, #2
    bl _br_walk_block
9:  mov w0, #1
    LEAVE

; Roar
ws_roar:
    LACKS M_ROAR, wt_no
    HAVE M_ATTACK, wt_no
    ENTER
    TTL M_ROARDELAY, 25
    MCLR M_WALK
    add x0, x21, #WO_ROAR
    bl _ai_who
    mov x26, x0
    cbz x0, 1f
    mov w1, #TRF_EYE
    bl _br_look_who
1:  mov w0, #PS_ROAR
    bl wd_pose
    mov x0, x26
    mov w1, #20
    mov w2, #0
    bl wd_angers
    mov w0, #1
    LEAVE
wt_roar:
    HAVE M_ROARDELAY, wt_yes
    HAVE M_ROARCD, wt_yes
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    TTL M_ROARCD, 59
    SAY WS_ROAR, 3.0
    mov w0, #1
    ldp x29, x30, [sp], #16
    ret
we_roar:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, #PS_ROAR
    bl wd_stands
    LACKS M_ROAR, 1f
    add x0, x21, #WO_ROAR
    bl _ai_who
    cbz x0, 1f
    bl wd_fight
1:  MCLR M_ROAR
    ldp x29, x30, [sp], #16
    ret

; DigCooldownSetter
ws_digcd:
    LACKS M_DIGCD, wt_no
    TTL M_DIGCD, 1200
    mov w0, #1
    ret

; StopAttackingIfTargetInvalid
ws_stopattack:
    LACKS M_ATTACK, wt_no
    ENTER
    add x0, x21, #BR_ATTACK
    bl _ai_who
    mov x26, x0
    bl wd_can
    mov w27, w0
    cbz w0, 1f
    bl wd_anger
    cmp w0, #ANGRY
    b.ge 9f
1:  cbnz w27, 2f
    cbz x26, 2f
    WREC x0
    mov x1, x26
    bl wd_calm
2:  bl wd_keepup
    MCLR M_ATTACK
9:  mov w0, #1
    LEAVE

; SetEntityLookTarget: the one it fights, if that is the nearest in sight and within its follow range
ws_lookprey:
    HAVE M_LOOK, wt_no
    LACKS M_VIS, wt_no
    LACKS M_ATTACK, wt_no
    ENTER TI_SIZE
    add x0, x21, #BR_ATTACK
    bl _ai_who
    cbz x0, 8f
    mov x26, x0
    ADR x0, wd_isprey
    bl _br_closest
    cbz x0, 8f
    mov x1, sp
    bl _br_info
    cbz w0, 8f
    add x1, sp, #TI_POS
    bl _br_dist2
    mov w9, #576                        ; FOLLOW_RANGE 24
    scvtf d1, w9
    fcmp d0, d1
    b.hi 8f
    mov x0, x26
    mov w1, #TRF_EYE
    bl _br_look_who
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
wd_isprey:
    ldr x9, [x21, #BR_ATTACK]
    cmp x9, x0
    cset w0, eq
    ret

; SetWalkTargetFromAttackTargetIfTargetOutOfReach
ws_chase:
    LACKS M_ATTACK, wt_no
    ENTER
    add x0, x21, #BR_ATTACK
    bl _ai_who
    cbz x0, 9f
    mov x26, x0
    bl _br_visible
    cbz w0, 1f
    mov x0, x19
    mov x1, x26
    bl _ai_in_reach
    cbz w0, 1f
    MCLR M_WALK
    b 8f
1:  mov x0, x26
    mov w1, #TRF_EYE
    bl _br_look_who
    mov x0, x26
    mov w1, #0
    FSC s0, 1.2
    mov w2, #0
    bl _br_walk_who
8:  mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; hits(x0 who, w1 damage type, s0 amount) -> w0 1 if it was hurt
wd_hits:
    mov x2, x19
    cmp x0, #1
    b.eq 2f
    b _ent_hurt
2:  ADR x9, _hostile_vt
    ldr x0, [x9]
    cbz x0, 1f
    b _vit_hurt
1:  ret

; MeleeAttack, and Warden.doHurtTarget with Mob.doHurtTarget (combat.rs)
ws_melee:
    HAVE M_ATTCD, wt_no
    LACKS M_ATTACK, wt_no
    LACKS M_VIS, wt_no
    ENTER
    add x0, x21, #BR_ATTACK
    bl _ai_who
    cbz x0, 8f
    mov x26, x0
    mov x1, x0
    mov x0, x19
    bl _ai_in_reach
    cbz w0, 8f
    mov x0, x26
    bl _br_visible
    cbz w0, 8f
    mov x0, x26
    mov w1, #TRF_EYE
    bl _br_look_who
    mov w9, #1
    str w9, [x19, #EN_SWING]
    str wzr, [x19, #WD_ROAR]
    ldr w9, [x19, #EN_AGE]
    str w9, [x19, #WD_ATTACK]
    SAY WS_IMPACT, 10.0, 1
    TTL M_SONICCD, 40
    WDI x9, WD_ETS
    ldr w10, [x19, #EN_TYPE]
    add x9, x9, x10, lsl #6
    ldr s0, [x9, #ET_ATTACK]
    WDI w1, WD_DMOB
    mov x0, x26
    bl wd_hits
    cbz w0, 7f
    ldr s8, [x19, #EN_YAW]
    FSC s0, 0.017453292
    fmul s8, s8, s0
    fcvt d0, s8
    bl _jm_sin
    fcvt d9, s0
    fcvt d0, s8
    bl _jm_cos
    fneg s0, s0
    fcvt d2, s0
    fmov d1, d9
    fmov d0, #0.75                      ; half its attack_knockback of 1.5
    mov x0, x26
    cmp x26, #1
    b.eq 1f
    bl _ent_knockback
    b 2f
1:  ADR x9, _hostile_vt
    ldr x0, [x9]
    cbz x0, 2f
    bl _vit_knockback
2:  FDC d3, 0.6
    ldr d0, [x19, #EN_VEL]
    ldr d1, [x19, #EN_VEL+16]
    fmul d0, d0, d3
    fmul d1, d1, d3
    str d0, [x19, #EN_VEL]
    str d1, [x19, #EN_VEL+16]
7:  TTL M_ATTCD, 18
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; SonicBoom: charges for 34 ticks, then a beam through everything
ws_sonic:
    HAVE M_SONICCD, wt_no
    LACKS M_ATTACK, wt_no
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x21, #BR_ATTACK
    bl _ai_who
    cbz x0, 1f
    fmov d0, #15.0
    fmov d1, #20.0
    bl wd_near
    cbz w0, 1f
    TTL M_ATTCD, 60
    TTL M_SONICDELAY, 34
    ldr w9, [x19, #EN_AGE]
    str w9, [x19, #WD_SONIC]
    SAY WS_CHARGE, 3.0
    mov w0, #1
1:  ldp x29, x30, [sp], #16
    ret
we_sonic:
    TTL M_SONICCD, 40
    ret
wt_sonic:
    ENTER TI_SIZE
    mov x26, #0
    LACKS M_ATTACK, 1f
    add x0, x21, #BR_ATTACK
    bl _ai_who
    mov x26, x0
    mov x1, sp
    bl _br_info
    cbz w0, 1f
    mov x0, x19
    ldp d0, d1, [sp, #TI_POS]
    ldr d2, [sp, #TI_POS+16]
    bl _ai_look_at
1:  HAVE M_SONICDELAY, 9f
    HAVE M_SONICSCD, 9f
    TTL M_SONICSCD, 26
    mov x0, x26
    bl wd_can
    cbz w0, 9f
    mov x0, x26
    fmov d0, #15.0
    fmov d1, #20.0
    bl wd_near
    cbz w0, 9f
    ldp d8, d9, [x19, #EN_POS]          ; from its chest to their eyes
    ldr d10, [x19, #EN_POS+16]
    FDC d0, 1.6
    fadd d9, d9, d0
    ldr d11, [sp, #TI_POS]
    ldr d12, [sp, #TI_EYEY]
    ldr d13, [sp, #TI_POS+16]
    fsub d11, d11, d8
    fsub d12, d12, d9
    fsub d13, d13, d10
    fmul d0, d11, d11
    fmul d1, d12, d12
    fmul d2, d13, d13
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d14, d0
    FSC s1, 1.0e-5
    fcvt d1, s1
    fcmp d14, d1
    b.mi 2f
    fdiv d11, d11, d14
    fdiv d12, d12, d14
    fdiv d13, d13, d14
    b 3f
2:  movi d11, #0
    movi d12, #0
    movi d13, #0
3:  fcvtms w27, d14
    add w27, w27, #7
    mov w28, #1
4:  cmp w28, w27
    b.ge 5f
    WDI w0, WD_PBOOM
    tbnz w0, #31, 5f
    scvtf d3, w28
    fmul d0, d11, d3
    fmul d1, d12, d3
    fmul d2, d13, d3
    fadd d0, d8, d0
    fadd d1, d9, d1
    fadd d2, d10, d2
    movi d3, #0
    movi d4, #0
    movi d5, #0
    ADR x1, _pt_simple
    bl _pt_add
    add w28, w28, #1
    b 4b
5:  SAY WS_BOOM, 3.0
    mov x0, x26
    WDI w1, WD_DSONIC
    fmov s0, #10.0
    bl wd_hits
    cbz w0, 9f
    cmp x26, #1
    b.eq 6f
    ldr s0, [x26, #E_KBRES]
    fcvt d0, s0
    add x27, x26, #EN_VEL
    b 7f
6:  ADR x9, _hostile_vt
    ldr x0, [x9]
    cbz x0, 9f
    mov w1, #10
    bl _vit_attr
    ADR x9, _ent_g
    ldr x27, [x9, #G_PLAYER]
    cbz x27, 9f
    add x27, x27, #PL_VEL
7:  fmov d1, #1.0
    fsub d0, d1, d0
    fmov d1, #0.5
    fmul d1, d1, d0
    fmov d2, #2.5
    fmul d2, d2, d0
    fmul d11, d11, d2
    fmul d12, d12, d1
    fmul d13, d13, d2
    ldp d0, d1, [x27]
    ldr d2, [x27, #16]
    fadd d0, d0, d11
    fadd d1, d1, d12
    fadd d2, d2, d13
    stp d0, d1, [x27]
    str d2, [x27, #16]
9:  mov w0, #1
    LEAVE

; ================================================================ sensor, activity
; WardenEntitySensor: all who live around it, and the nearest player it may attack, else the nearest other
wd_sense:
    ENTER
    bl _bs_living
    mov x26, #1
    ldr w27, [x21, #BR_NVIS]
    mov w9, #AI_GOALS + 1024
    add x28, x20, x9
    mov w22, #0                         ; first the player
1:  cmp w22, w27
    b.hs 2f
    add x9, x28, w22, uxtw #4
    ldr x10, [x9]
    add w22, w22, #1
    cmp x10, #1
    b.ne 1b
    mov x0, #1
    bl wd_can
    cbnz w0, 5f
2:  mov w22, #0
3:  cmp w22, w27
    b.hs 6f
    add x0, x28, w22, uxtw #4
    add w22, w22, #1
    ldr x9, [x0]
    cmp x9, #1
    b.eq 3b
    bl _ai_who
    mov x26, x0
    bl wd_can
    cbz w0, 3b
5:  add x0, x21, #BR_PREY
    mov x1, x26
    bl _ai_remember
    MSET M_PREY
    LEAVE
6:  MCLR M_PREY
    LEAVE

; activity(): Warden.customServerAiStep after the brain: darkness, anger, updateActivity
wd_activity:
    ENTER
    ldr w9, [x19, #EN_FLAGS]
    mov w10, #EF2_REMOVED
    tst w9, w10
    b.ne 9f
    ldr w9, [x19, #EN_AGE]
    ldr w10, [x19, #EN_ID]
    add w10, w9, w10
    mov w11, #120
    sdiv w12, w10, w11
    msub w12, w12, w11, w10
    cbnz w12, 1f
    bl wd_darken
1:  ldr w9, [x19, #EN_AGE]
    mov w11, #20
    sdiv w12, w9, w11
    msub w12, w12, w11, w9
    cbnz w12, 2f
    WREC x0
    bl wd_cool
    bl wd_anger
    WREC x9
    str w0, [x9, #WR_CLIENT]
2:  ldr w9, [x21, #BR_HAVE]             ; the first one whose conditions hold
    mov w10, #WA_EMERGE
    tbnz w9, #M_EMERGE, 3f
    mov w10, #WA_ROAR
    tbnz w9, #M_ROAR, 3f                ; digging wants no roar target and no cooldown
    mov w10, #WA_DIG
    tbz w9, #M_DIGCD, 3f
    mov w10, #ACT_FIGHT
    tbnz w9, #M_ATTACK, 3f
    mov w10, #WA_SEEK
    tbnz w9, #M_DIST, 3f
    mov w10, #WA_SNIFF
    tbnz w9, #M_SNIFF, 3f
    mov w10, #ACT_IDLE
3:  ldr w11, [x21, #BR_ACT]
    cmp w10, w11
    b.eq 9f
    str w10, [x21, #BR_ACT]
    mov w12, #0                         ; what the one that ends forgets
    cmp w11, #WA_EMERGE
    b.ne 4f
    movz w12, #(1 << (M_EMERGE - 16)), lsl #16
4:  cmp w11, #WA_ROAR
    b.ne 5f
    movz w12, #(1 << (M_ROAR - 16)), lsl #16
5:  cmp w11, #ACT_FIGHT
    b.ne 6f
    mov w12, #(1 << M_ATTACK)
6:  cmp w11, #WA_SEEK
    b.ne 7f
    movz w12, #(1 << (M_DIST - 16)), lsl #16
7:  cmp w11, #WA_SNIFF
    b.ne 8f
    movz w12, #(1 << (M_SNIFF - 16)), lsl #16
8:  ldp w9, w10, [x21, #BR_HAVE]
    bic w9, w9, w12
    bic w10, w10, w12
    stp w9, w10, [x21, #BR_HAVE]
9:  LEAVE

; post(): the target the other modules see
wd_post:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl wd_prey
    mov x1, x0
    mov x0, x19
    ldp x29, x30, [sp], #16
    b _ai_set_target

; darken(x19 EN*): applyDarknessAround: 13 s for a player within 20 blocks, again when less than 10 are left
wd_darken:
    ENTER 16
    ADR x22, _ent_g
    ldr x9, [x22, #G_PLEVEL]
    ldr x10, [x19, #EN_LEVEL]
    cmp x9, x10
    b.ne 9f
    ldp x23, x26, [x22, #G_PLAYER]
    cbz x23, 9f
    cbz x26, 9f
    ldr w9, [x23, #PL_MODE]
    cmp w9, #1                          ; creative
    ccmp w9, #3, #4, ne                 ; spectator
    b.eq 9f
    ldp d0, d1, [x23, #PL_POS]
    ldr d2, [x23, #PL_POS+16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    mov w9, #400
    scvtf d1, w9
    fcmp d0, d1
    b.pl 9f
    WDI w27, WD_XDARK
    tbnz w27, #31, 9f
    ldr w9, [x26, #VT_NEFF]
    add x10, x26, #VT_EFF
1:  cbz w9, 2f
    ldr w11, [x10, #EI_ID]
    ldr w12, [x10, #EI_DUR]
    add x10, x10, #EI_SIZE
    sub w9, w9, #1
    cmp w11, w27
    b.ne 1b
    cmp w12, #199
    b.gt 9f
2:  stp w27, wzr, [sp]
    mov w9, #260
    stp w9, wzr, [sp, #8]
    mov x0, x26
    mov x1, sp
    bl _vit_effect_add
9:  LEAVE

wd_walkval:                             ; Warden.getWalkTargetValue
    movi d0, #0
    ret

; ai(EN*, AI*): SP_CUSTOM: who hurt it since the last tick, then the brain. warden.rs handle_hurt, server_ai_step
wd_ai:
    ENTER TI_SIZE
    mov x19, x0
    BREGS 9f
    WREC x22
    ldr w23, [x22, #WR_NHURT]
    str wzr, [x22, #WR_NHURT]
    add x26, x22, #WR_HURT
1:  cbz w23, 4f
    sub w23, w23, #1
    mov x0, x26
    ldr w28, [x26, #WR_DIRECT]
    add x26, x26, #16
    bl _ai_who
    cbz x0, 1b
    mov x27, x0
    mov w1, #HURT_ANGER
    mov w2, #0
    bl wd_angers
    HAVE M_ATTACK, 1b
    mov x0, x27
    mov x1, sp
    bl _br_info
    cbz w0, 1b
    cbnz w28, 2f
    add x1, sp, #TI_POS
    bl _br_dist2
    fmov d1, #25.0
    fcmp d0, d1
    b.pl 1b
2:  mov x0, x27
    bl wd_fight
    b 1b
4:  mov x0, x19
    mov x1, x20
    bl _brain_tick
9:  LEAVE

; ================================================================ what it hears
; hear(LVL*, const CX*): from _ge_post for every event, x28 = _bx. game/blocks/sculk.rs warden_listen, warden.rs listen
wd_hear:
    ENTER VI_SIZE
    mov x23, x0
    mov x22, x1
    ADR x26, wd_pool
    ADR x9, wd_top
    ldr w27, [x9]
1:  cbz w27, 7f
    sub w27, w27, #1
    ldr x19, [x26, #WR_EN]
    cbz x19, 6f
    mov x0, x26
    bl wd_owned
    cbz w0, 6f
    ldr x9, [x19, #EN_LEVEL]
    cmp x9, x23
    b.ne 6f
    ALIVE x19
    b.ne 6f
    BREGS 6f
    bl wd_listen
6:  mov w9, #WR_SIZE
    add x26, x26, x9
    b 1b
7:  ADR x9, wd_next
    ldr x9, [x9]
    cbz x9, 8f
    mov x19, x23
    mov x0, x23
    mov x1, x22
    blr x9
8:  LEAVE

; listen(x19-x25 but x22 const CX*, x23 LVL*; x26 WR*, x28 _bx)
wd_listen:
    ENTER VI_SIZE
    ldr w9, [x26, #WR_SC+SC_CUR+VI_EV]
    cbnz w9, 9f                         ; one is on its way already
    ldp d8, d9, [x19, #EN_POS]          ; within 16 blocks of the block of its eyes
    ldr d10, [x19, #EN_POS+16]
    ldr s0, [x20, #AI_EYE]
    fcvt d0, s0
    fadd d9, d9, d0
    fcvtms w1, d8
    fcvtms w2, d9
    fcvtms w3, d10
    ldp w4, w5, [x22, #CX_BLOCK]
    ldr w6, [x22, #CX_BLOCK+8]
    sub w9, w4, w1
    sub w10, w5, w2
    sub w11, w6, w3
    smull x9, w9, w9
    smaddl x9, w10, w10, x9
    smaddl x9, w11, w11, x9
    cmp x9, #256
    b.gt 9f
    add w2, w2, #2048                   ; P of its eyes
    and w2, w2, #0xfff
    mov w9, #0x2000000
    add w3, w3, w9
    ubfiz x27, x3, #12, #26
    orr x27, x27, x2
    orr x27, x27, x1, lsl #38
    ldr w9, [x22, #VI_EV]
    sub w9, w9, #1
    ADR x10, wd_ge
    add x10, x10, w9, uxtw #1
    ldrb w24, [x10]
    tbz w24, #0, 9f
    ldr w25, [x22, #CX_FLAGS]
    ldr w11, [x22, #VI_SRC]
    cbz w11, 3f
    tbz w24, #1, 2f
    tbz w25, #1, 2f                     ; CF_CAREFUL
    cmp w11, #SRC_PLAYER
    b.ne 9f
    tbnz w25, #0, 9f
    mov w0, #TR_AVOID_VIBRATION
    bl _adv_player
    b 9f
2:  tbnz w25, #0, 9f                    ; CF_SPEC
3:  tbnz w25, #2, 9f                    ; CF_DAMP
    ldr w9, [x19, #E_PF]
    tst w9, #PF_NOAI
    b.ne 9f
    HAVE M_VIBCD, 9f
    UNDER x26
    b.ne 9f
    ldr w1, [x22, #CX_BLOCK]
    ldr w3, [x22, #CX_BLOCK+8]
    bl wd_border
    cbz w0, 9f
    ldr w9, [x22, #VI_SRC]              ; a source that lives has to be one it may attack
    cbz w9, 5f
    mov x0, #1
    cmp w9, #SRC_PLAYER
    b.eq 4f
    ldr w0, [x22, #VI_SRC+4]
    bl _ent_by_id
    cbz x0, 9f
    ldr s0, [x0, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 5f
4:  bl wd_can
    cbz w0, 9f
5:  mov x0, x22
    mov x1, x27
    bl sk_occluded
    cbnz w0, 9f
    ldp q0, q1, [x22]
    stp q0, q1, [sp]
    ldp q0, q1, [x22, #32]
    stp q0, q1, [sp, #32]
    ldr q0, [x22, #64]
    str q0, [sp, #64]
    ldp d0, d1, [x22, #VI_POS]
    ldr d2, [x22, #VI_POS+16]
    fsub d0, d0, d8
    fsub d1, d1, d9
    fsub d2, d2, d10
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d0, d0
    fcvt s0, d0
    str s0, [sp, #VI_DIST]
    add x0, x26, #WR_SC
    mov x1, sp
    ldr x2, [x23, #LVL_TIME]
    bl wd_schedule
9:  LEAVE

; schedule(x0 SC*, x1 const VI*, x2 now): Selector.addCandidate: the nearest of a tick, and of two as near the one with
; the higher frequency. Leaf
wd_schedule:
    ldr w9, [x0, #SC_SEL+VI_EV]
    cbz w9, 1f
    ldr x10, [x0, #SC_TICK]
    cmp x10, x2
    b.ne 9f
    ldr s0, [x1, #VI_DIST]
    ldr s1, [x0, #SC_SEL+VI_DIST]
    fcmp s0, s1
    b.mi 1f
    b.ne 9f
    ADR x11, wd_ge                      ; the byte after its flags, of GE_ + 1
    sub x11, x11, #1
    add x9, x11, w9, uxtw #1
    ldrb w9, [x9]
    ldr w10, [x1, #VI_EV]
    add x10, x11, w10, uxtw #1
    ldrb w10, [x10]
    cmp w10, w9
    b.ls 9f
1:  ldp q0, q1, [x1]
    stp q0, q1, [x0, #SC_SEL]
    ldp q0, q1, [x1, #32]
    stp q0, q1, [x0, #SC_SEL+32]
    ldr q0, [x1, #64]
    str q0, [x0, #SC_SEL+64]
    str x2, [x0, #SC_TICK]
    ADR x11, _passive_player_uuid       ; sculk.s knows the player without their UUID; what is saved needs it
    ldp x9, x10, [x11]
.macro PLUUID who, uuid
    ldr w11, [x0, #SC_SEL+\who]
    cmp w11, #SRC_PLAYER
    b.ne 77f
    stp x9, x10, [x0, #SC_SEL+\uuid]
77:
.endm
    PLUUID VI_SRC, VI_UUID
    PLUUID VI_OWN, VI_OUUID
9:  ret

; hears(x19-x25, x22 WR*): VibrationSystem.Ticker: the best of the last tick sets off, one step a tick, and arrives
wd_hears:
    ENTER VI_SIZE
    add x26, x22, #WR_SC
    ldr w9, [x26, #SC_CUR+VI_EV]
    cbnz w9, 1f
    ldr w9, [x26, #SC_SEL+VI_EV]
    cbz w9, 9f
    ldr x9, [x26, #SC_TICK]
    cmp x9, x24
    b.ge 9f
    ldp q0, q1, [x26, #SC_SEL]
    stp q0, q1, [x26, #SC_CUR]
    ldp q0, q1, [x26, #SC_SEL+32]
    stp q0, q1, [x26, #SC_CUR+32]
    ldr q0, [x26, #SC_SEL+64]
    str q0, [x26, #SC_CUR+64]
    str wzr, [x26, #SC_SEL+VI_EV]
    ldr s0, [x26, #SC_CUR+VI_DIST]
    fcvtms w27, s0
    str w27, [x26, #SC_TRAVEL]
    bl wd_wave
1:  ldr w9, [x26, #SC_TRAVEL]
    subs w9, w9, #1
    csel w9, wzr, w9, lt
    str w9, [x26, #SC_TRAVEL]
    cbnz w9, 9f
    ldp q0, q1, [x26, #SC_CUR]
    stp q0, q1, [sp]
    ldp q0, q1, [x26, #SC_CUR+32]
    stp q0, q1, [sp, #32]
    ldr q0, [x26, #SC_CUR+64]
    str q0, [sp, #64]
    str wzr, [x26, #SC_CUR+VI_EV]
    mov x0, sp
    bl wd_receive
9:  LEAVE

; wave(x26 SC*, w27 ticks): the vibration that flies to its eyes
wd_wave:
    ENTER PO_SIZE
    WDI w28, WD_PVIB
    tbnz w28, #31, 9f
    mov x0, sp
    mov x1, #PO_SIZE
    bl _bzero
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr s3, [x20, #AI_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    stp d0, d1, [sp, #PO_TARGET]
    str d2, [sp, #PO_TARGET+16]
    str w27, [sp, #PO_TICKS]
    mov w9, #POF_TARGET
    str w9, [sp, #PO_FLAGS]
    fmov s0, #1.0
    str s0, [sp, #PO_SCALE]
    ldp d0, d1, [x26, #SC_CUR+VI_POS]
    ldr d2, [x26, #SC_CUR+VI_POS+16]
    movi d3, #0
    movi d4, #0
    movi d5, #0
    mov w0, w28
    mov x1, sp
    bl _pt_add
9:  LEAVE

; receive(x0 const VI*, x19-x25, x22 WR*): Warden.VibrationUser.onReceiveVibration
wd_receive:
    ENTER TI_SIZE
    mov x23, x0
    TTL M_VIBCD, 40
    mov w9, #10
    str w9, [x22, #WR_TENDRIL]
    SAY WS_CLICKS, 5.0, 1
    ldp d8, d9, [x23, #VI_POS]          ; where to look
    ldr d10, [x23, #VI_POS+16]
    add x0, x23, #VI_SRC
    add x1, x23, #VI_UUID
    bl wd_ref
    mov x26, x0
    ldr w9, [x23, #VI_OWN]
    ldp x10, x11, [x23, #VI_OUUID]
    orr x10, x10, x11
    orr x28, x9, x10
    cbz x28, 3f
    add x0, x23, #VI_OWN                ; a projectile of somebody
    add x1, x23, #VI_OUUID
    bl wd_ref
    mov x27, x0
    mov x1, sp
    bl _br_info
    cbz w0, 2f
    add x1, sp, #TI_POS
    bl _br_dist2
    mov w9, #900
    scvtf d1, w9
    fcmp d0, d1
    b.pl 2f
    mov w23, #PROJECTILE_ANGER
    LACKS M_RECENT, 1f
    mov w23, #DEFAULT_ANGER
    mov x0, x27
    bl wd_can
    cbz w0, 1f
    ldp d8, d9, [sp, #TI_POS]
    ldr d10, [sp, #TI_POS+16]
1:  mov x0, x27
    mov w1, w23
    mov w2, #1
    bl wd_angers
2:  TTL M_RECENT, 100
    b 4f
3:  mov x0, x26
    mov w1, #DEFAULT_ANGER
    mov w2, #1
    bl wd_angers
4:  bl wd_anger
    cmp w0, #ANGRY
    b.ge 9f
    bl wd_active
    cbnz x28, 5f
    cbz x0, 5f
    cmp x0, x26
    b.ne 9f
5:  fcvtms w1, d8
    fcvtms w2, d9
    fcvtms w3, d10
    bl wd_disturb
9:  LEAVE

; ================================================================ its record
; owned(x0 WR*) -> w0 1: its warden is still there; else it is free again
wd_owned:
    ldr x9, [x0, #WR_EN]
    cbz x9, 2f
    ldr w10, [x0, #WR_ID]
    ldr w11, [x9, #EN_ID]
    ldr w12, [x9, #EN_FLAGS]
    ubfx w12, w12, #15, #1              ; EF2_REMOVED
    cmp w10, w11
    ccmp w12, #0, #0, eq
    b.ne 1f
    ldr x10, [x9, #EN_AI]
    cbz x10, 1f
    ldr x10, [x10, #AI_USER]
    cmp x10, x0
    b.ne 1f
    mov w0, #1
    ret
1:  str xzr, [x0, #WR_EN]
    ADR x9, wd_count
    ldr w10, [x9]
    sub w10, w10, #1
    str w10, [x9]
    cbnz w10, 2f
    ADR x9, wd_top                      ; the last one: nobody listens any more
    str wzr, [x9]
    ADR x9, wd_hooked
    ldr w10, [x9]
    cbz w10, 2f
    ADR x11, _ge_mob_fn
    ldr x12, [x11]
    ADR x13, wd_hear
    cmp x12, x13
    b.ne 2f                             ; somebody came after it: it stays in the chain
    ADR x13, wd_next
    ldr x12, [x13]
    str x12, [x11]
    str xzr, [x13]
    str wzr, [x9]
2:  mov w0, #0
    ret

; make(x19 EN*) -> x0 WR*, or 0: AI, brain and record of a warden, calm for a minute (warden.rs register, finalize)
wd_make:
    ENTER
    ldr x9, [x19, #EN_AI]
    cbz x9, 1f
    ldr x0, [x9, #AI_USER]
    cbnz x0, 9f
1:  ADR x22, wd_pool
    mov w23, #0
2:  ldr x9, [x22, #WR_EN]
    cbz x9, 3f
    mov x0, x22
    bl wd_owned
    cbz w0, 3f
    mov w9, #WR_SIZE
    add x22, x22, x9
    add w23, w23, #1
    cmp w23, #WARDENS
    b.ne 2b
    mov x0, #0
    b 9f
3:  ldr x9, [x19, #EN_AI]
    cbnz x9, 31f
    mov x0, x19
    ADR x1, wd_spec
    bl _ai_new
    cbz x0, 9f
31: mov x0, x22
    mov w1, #WR_SIZE
    bl _bzero
    str x19, [x22, #WR_EN]
    ldr w9, [x19, #EN_ID]
    str w9, [x22, #WR_ID]
    ldr x9, [x19, #EN_AI]
    str x22, [x9, #AI_USER]
    ADR x9, wd_top
    ldr w10, [x9]
    add w11, w23, #1
    cmp w10, w11
    csel w10, w10, w11, hi
    str w10, [x9]
    ADR x9, wd_count
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ADR x9, wd_hooked
    ldr w10, [x9]
    cbnz w10, 4f
    mov w10, #1
    str w10, [x9]
    ADR x9, _ge_mob_fn
    ldr x10, [x9]
    ADR x11, wd_next
    str x10, [x11]
    ADR x11, wd_hear
    str x11, [x9]
4:  mov x0, x19
    ADR x1, wd_brain
    bl _brain_init
    BREGS 5f
    TTL M_DIGCD, 1200
5:  mov x0, x22
9:  LEAVE

; _warden_new(EN* or 0, d0 follow range bonus) -> w0 1: finalizeSpawn for one that a shrieker called
FN _warden_new
    cbnz x0, 1f
    WDI w0, WD_READY
    ret
1:  ENTER
    mov x19, x0
    fmov d8, d0
    bl wd_make
    cbz x0, 9f
    BREGS 9f
    ldr d0, [x20, #AI_FOLLOW]
    fmul d1, d0, d8
    fadd d0, d0, d1
    str d0, [x20, #AI_FOLLOW]
    TTL M_EMERGE, 134
    mov w0, #PS_EMERGE
    bl wd_pose
9:  mov w0, #1
    LEAVE

; _warden_disables(EN*) -> w0 1: Warden.getSecondsToDisableBlocking is 5
FN _warden_disables
    ldr w9, [x0, #EN_TYPE]
    WDI w10, WD_TYPE
    cmp w9, w10
    cset w0, eq
    ret

; _warden_anger(EN*) -> w0: what it feels for its target or at most, for tests and tools
FN _warden_anger
    ENTER
    mov x19, x0
    mov w0, #0
    BREGS 9f
    bl wd_anger
9:  LEAVE

; ================================================================ hurt, touched, the tick
; _warden_hurt(EN*, w1 damage type, s0 amount, x2 attacker) -> w0: Warden.isInvulnerableTo and hurtServer
FN _warden_hurt
    ENTER 16
    mov x19, x0
    mov w23, w1
    fmov s8, s0
    mov x26, x2
    ALIVE x19
    b.ne 8f
    bl wd_make
    mov x22, x0
    cbz x22, 1f
    UNDER x22
    b.eq 1f
    ADR x9, _ent_g
    ldr x9, [x9, #G_DMG]
    ldr w9, [x9, w23, uxtw #2]
    tst w9, #DB_NOINVUL
    b.eq 8f
1:  ldr w27, [x19, #EN_HURTTIME]
    mov w9, #-1                         ; a new hurt sound is a new wait for the next ambient one
    str w9, [x19, #EN_HURTTIME]
    mov x0, x19
    mov w1, w23
    fmov s0, s8
    mov x2, x26
    bl _ent_living_hurt
    mov w28, w0
    cbz x22, 2f
    ldr w9, [x19, #EN_HURTTIME]
    tbnz w9, #31, 2f
    mov w9, #-80
    str w9, [x22, #WR_AMB]
2:  ldr w9, [x19, #EN_HURTTIME]
    tbz w9, #31, 3f
    str w27, [x19, #EN_HURTTIME]
3:  cbz x22, 9f                         ; it is angry at whoever did it, even when the blow did nothing
    cbz x26, 9f
    ldr w9, [x19, #E_PF]
    tst w9, #PF_NOAI
    b.ne 9f
    UNDER x22
    b.ne 9f
    mov w24, #1                         ; direct
    WDI w0, WD_TPROJ
    tbnz w0, #31, 4f
    mov w1, w23
    bl _tag_has
    cbnz w0, 41f
4:  WDI w9, WD_DMAGIC
    cmp w23, w9
    b.eq 41f
    WDI w9, WD_DBLAST                   ; the player's is a lit TNT, a creeper's its own
    cmp w23, w9
    ccmp x26, #1, #0, eq
    b.ne 5f
41: mov w24, #0
5:  cmp x26, #1
    b.eq 6f
    ldr s0, [x26, #EN_MAXHP]
    fcmp s0, #0.0
    b.gt 6f
    mov w24, #0                         ; a thing: whose
    ldr w0, [x26, #EN_OWNER]
    MOV32 w9, PLAYER_ID
    mov x26, #1
    cmp w0, w9
    b.eq 6f
    cmp w0, #0
    b.le 9f
    bl _ent_by_id
    mov x26, x0
    cbz x0, 9f
6:  ldr w9, [x22, #WR_NHURT]
    cmp w9, #HURTS
    b.hs 9f
    add w10, w9, #1
    str w10, [x22, #WR_NHURT]
    add x25, x22, #WR_HURT
    add x25, x25, w9, uxtw #4
    mov x0, x25
    mov x1, x26
    bl _ai_remember
    str w24, [x25, #WR_DIRECT]
9:  mov w0, w28
    LEAVE
8:  mov w0, #0
    LEAVE

wd_death:
    b _ai_free

; touch(x19-x25): Warden.doPush for the first one it touches: once a second
.set TOUCHES, 32
wd_touch:
    ldr w9, [x19, #E_PF]
    tst w9, #PF_NOAI
    b.ne wt_no
    HAVE M_TOUCHCD, wt_no
    ENTER TOUCHES*8 + 48 + TI_SIZE
    add x22, sp, #TOUCHES*8
    ldp s0, s1, [x19, #EN_WIDTH]
    fcvt d0, s0
    fcvt d1, s1
    fmov d2, #0.5
    fmul d0, d0, d2
    ldp d2, d3, [x19, #EN_POS]
    ldr d4, [x19, #EN_POS+16]
    fsub d8, d2, d0
    fmov d9, d3
    fsub d10, d4, d0
    fadd d11, d2, d0
    fadd d12, d3, d1
    fadd d13, d4, d0
    stp d8, d9, [x22]
    stp d10, d11, [x22, #16]
    stp d12, d13, [x22, #32]
    ldr x0, [x19, #EN_LEVEL]
    mov x1, x22
    mov x2, sp
    mov w3, #TOUCHES
    bl _ent_in_box
    mov w23, w0
    mov x26, sp
1:  cbz w23, 2f
    sub w23, w23, #1
    ldr x27, [x26], #8
    cmp x27, x19
    b.eq 1b
    ALIVE x27
    b.ne 1b
    ldr s0, [x27, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 1b
    ldr w9, [x27, #E_PF]
    tst w9, #PF_ONCLIMB
    b.ne 1b
    ADR x9, _ent_g
    ldr x9, [x9, #G_TBITS]
    ldr w10, [x27, #EN_TYPE]
    ldr w9, [x9, w10, uxtw #2]
    tst w9, #TB_NOPUSH
    b.ne 1b
    b 3f
2:  ADR x10, _ai_player                 ; the player
    ldr w11, [x10, #PV_FLAGS]
    mov w12, #(TIF_PRESENT | TIF_ALIVE | TIF_SPECTATOR)
    and w11, w11, w12
    cmp w11, #(TIF_PRESENT | TIF_ALIVE)
    b.ne 9f
    ldr x11, [x10, #PV_LEVEL]
    ldr x12, [x19, #EN_LEVEL]
    cmp x11, #0
    ccmp x11, x12, #4, ne
    b.ne 9f
    ADR x9, _ent_g
    ldr w9, [x9, #G_PFLAGS]
    tst w9, #EPF_CLIMBING
    b.ne 9f
    add x10, x10, #PV_BOX
    ldp d0, d1, [x10]
    ldp d2, d3, [x10, #16]
    ldp d4, d5, [x10, #32]
    fcmp d0, d11
    fccmp d1, d12, #0, mi
    fccmp d2, d13, #0, mi
    fccmp d8, d3, #0, mi
    fccmp d9, d4, #0, mi
    fccmp d10, d5, #0, mi
    b.pl 9f
    mov x27, #1
3:  TTL M_TOUCHCD, 20
    mov x0, x27
    mov w1, #DEFAULT_ANGER
    mov w2, #1
    bl wd_angers
    mov x0, x27
    add x1, x22, #48
    bl _br_info
    cbz w0, 9f
    ldp d0, d1, [x22, #48+TI_POS]
    ldr d2, [x22, #48+TI_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    bl wd_disturb
9:  LEAVE

; ambient(x19-x25, x22 WR*): Mob.baseTick with getAmbientSound by its anger
wd_ambient:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    add x0, x19, #EN_RNG
    mov w1, #1000
    bl _lr_bound
    ldr w9, [x22, #WR_AMB]
    add w10, w9, #1
    str w10, [x22, #WR_AMB]
    cmp w0, w9
    b.ge 9f
    mov w9, #-80
    str w9, [x22, #WR_AMB]
    ldr w9, [x22, #WR_POSE]
    cmp w9, #PS_ROAR
    ccmp w9, #PS_EMERGE, #2, ne
    b.hs 9f
    bl wd_anger
    mov w9, #WS_AMBIENT
    cmp w0, #AGITATED
    mov w10, #WS_AGITATED
    csel w9, w9, w10, lt
    cmp w0, #ANGRY
    mov w10, #WS_ANGRY
    csel w9, w9, w10, lt
    str w9, [sp, #16]
    mov x0, x19
    bl _se_mob_volume
    ldr w0, [sp, #16]
    mov w1, #1
    bl wd_say
9:  ldp x29, x30, [sp], #32
    ret

; looks(x19-x25, x22 WR*): what a client does with it: heart, tendrils, dust, ends of animations. warden.rs client_tick
wd_looks:
    ENTER PO_SIZE + 32
    ldr w9, [x22, #WR_CLIENT]           ; heart_beat_delay: 40 ticks, 10 when it is angry
    bl wd_beat
    ldr w11, [x19, #EN_AGE]
    sdiv w9, w11, w0
    msub w9, w9, w0, w11
    cbnz w9, 1f
    mov w9, #10
    str w9, [x22, #WR_HEART]
    ldr w9, [x19, #E_PF]
    tst w9, #PF_SILENT
    b.ne 1f
    ADR x26, wd_rng
    mov x0, x26
    bl _lr_float
    fmov s8, s0
    mov x0, x26
    bl _lr_float
    fsub s0, s8, s0
    FSC s1, 0.2
    fmul s0, s0, s1
    fmov s1, #1.0
    fadd s4, s0, s1
    fmov s3, #5.0
    WDI w1, WS_HEART
    tbnz w1, #31, 1f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_sound
1:  fmov s1, #10.0
.irp f, TENDRIL, HEART
    ldr w9, [x22, #WR_\f]
    cmp w9, #0
    cset w10, gt
    sub w9, w9, w10
    str w9, [x22, #WR_\f]
    scvtf s0, w9
    fdiv s0, s0, s1
    str s0, [x19, #WD_\f]
.endr
    ldr w11, [x19, #EN_AGE]
    ldr w9, [x19, #WD_ATTACK]           ; the blow takes a second, the boom three and a half
    sub w9, w11, w9
    cmp w9, #20
    b.le 2f
    str wzr, [x19, #WD_ATTACK]
2:  ldr w9, [x19, #WD_SONIC]
    sub w9, w11, w9
    cmp w9, #70
    b.le 3f
    str wzr, [x19, #WD_SONIC]
3:  ldr w9, [x22, #WR_POSE]
    ldr w10, [x19, #WD_EMERGE]
    ldr w12, [x19, #WD_DIG]
    cmp w9, #PS_EMERGE
    b.lo 9f
    csel w10, w10, w12, eq
    sub w10, w11, w10
    cmp w10, #90                        ; dust for 4.5 s
    b.ge 9f
    mov x0, x19
    FSC s0, 0.2
    add x1, sp, #PO_SIZE
    bl _ent_on_pos
    mov w27, w0
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    WDI w10, WD_AIR
    cmp w9, w10
    b.eq 9f
    WDI w28, WD_PBLOCK
    tbnz w28, #31, 9f
    mov x0, sp
    mov w1, w27
    ldp w2, w3, [sp, #PO_SIZE]
    ldr w4, [sp, #PO_SIZE+8]
    bl _pt_po_block
    mov w23, #30
    ADR x26, wd_rng
    FSC s9, 1.4
    FSC s10, 0.7
4:  mov x0, x26
    bl _lr_float
    fmul s8, s0, s9
    fsub s8, s8, s10
    mov x0, x26
    bl _lr_float
    fmul s2, s0, s9
    fsub s2, s2, s10
    fcvt d0, s8
    fcvt d2, s2
    ldp d3, d1, [x19, #EN_POS]
    fadd d0, d0, d3
    ldr d3, [x19, #EN_POS+16]
    fadd d2, d2, d3
    movi d3, #0
    movi d4, #0
    movi d5, #0
    mov w0, w28
    mov x1, sp
    bl _pt_add
    subs w23, w23, #1
    b.ne 4b
9:  LEAVE
; beat(w9 anger) -> w0 ticks from one heartbeat to the next. Leaf
wd_beat:
    bic w9, w9, w9, asr #31
    mov w10, #ANGRY
    cmp w9, w10
    csel w9, w9, w10, lt
    mov w11, #30
    mul w9, w9, w11
    udiv w9, w9, w10
    mov w0, #40
    sub w0, w0, w9
    ret

; _warden_tick(EN*): the whole tick
FN _warden_tick
    ENTER
    mov x19, x0
    ALIVE x19
    b.ne 8f
    bl wd_make
    mov x22, x0
    cbz x0, 8f
    BREGS 8f
    bl wd_hears
    ldr w9, [x19, #EN_FLAGS]            ; one that may not vanish never digs itself in
    tst w9, #EF2_PERSIST
    b.ne 1f
    ldr w0, [x19, #EN_ID]
    bl _veh_of
    cbz w0, 2f
1:  bl wd_keepup
2:  bl wd_ambient
    mov x0, x19
    mov x1, #0
    bl _ent_living_tick
    ALIVE x19
    b.ne 9f
    bl wd_touch
    bl wd_looks
    UNDER x22                           ; in the ground nobody pushes it
    b.eq 9f
    ldr w9, [x19, #E_PF]
    orr w9, w9, #PF_ONCLIMB
    str w9, [x19, #E_PF]
    b 9f
8:  mov x0, x19
    mov x1, #0
    bl _ent_living_tick
9:  LEAVE

; ================================================================ saving (entity_nbt.rs, sculk.rs Data)
; what a memory without a value has: {value:{}, ttl}
.macro WMEM key, m
    LACKS \m, 77f
    mov x0, x20
    CSTR x1, "minecraft:\key"
    bl _nbtw_begin
    mov x0, x20
    CSTR x1, "value"
    bl _nbtw_begin
    mov x0, x20
    bl _nbtw_end
    ldr w9, [x21, #BR_TTL]
    tbz w9, #\m, 76f
    ldr x2, [x21, #BR_TTLS + 8*\m]
    mov x0, x20
    CSTR x1, "ttl"
    bl _nbtw_long
76: mov x0, x20
    bl _nbtw_end
77:
.endm
; _warden_write(EN*, NW*)
FN _warden_write
    ENTER 16
    mov x19, x0
    mov x22, x1
    BREGS 9f
    WREC x23
    mov x20, x22
    mov x0, x20
    CSTR x1, "listener"
    bl _nbtw_begin
    mov x0, x20
    add x1, x23, #WR_SC+SC_CUR
    bl sk_wrinfo
    mov x0, x20
    CSTR x1, "selector"
    bl _nbtw_begin
    mov x26, #-1
    ldr w9, [x23, #WR_SC+SC_SEL+VI_EV]
    cbz w9, 1f
    ldr x26, [x23, #WR_SC+SC_TICK]
    mov x0, x20
    add x1, x23, #WR_SC+SC_SEL
    bl sk_wrinfo
1:  mov x0, x20
    CSTR x1, "tick"
    mov x2, x26
    bl _nbtw_long
    mov x0, x20
    bl _nbtw_end
    mov x0, x20
    CSTR x1, "event_delay"
    ldrsw x2, [x23, #WR_SC+SC_TRAVEL]
    bl _nbtw_int
    mov x0, x20
    bl _nbtw_end

    mov x0, x20
    CSTR x1, "anger"
    bl _nbtw_begin
    ldp w9, w10, [x23, #WR_NLIVE]
    adds w3, w9, w10
    b.eq 5f
    mov x0, x20
    CSTR x1, "suspects"
    mov w2, #TAG_COMPOUND
    bl _nbtw_list
    add x26, x23, #WR_LIVE
    ldr w27, [x23, #WR_NLIVE]
    bl wd_wsus
    add x26, x23, #WR_AWAY
    ldr w27, [x23, #WR_NAWAY]
    bl wd_wsus
5:  mov x0, x20
    bl _nbtw_end

    mov x0, x20
    CSTR x1, "Brain"
    bl _nbtw_begin
    mov x0, x20
    CSTR x1, "memories"
    bl _nbtw_begin
    WMEM is_emerging, M_EMERGE
    WMEM dig_cooldown, M_DIGCD
    WMEM sonic_boom_cooldown, M_SONICCD
    mov x0, x20
    bl _nbtw_end
    mov x0, x20
    bl _nbtw_end
9:  LEAVE
; wsus(x20 NW*, x26 SU*, w27 how many)
wd_wsus:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
1:  cbz w27, 2f
    mov x0, x20
    mov x1, #0
    bl _nbtw_begin
    ldp x9, x10, [x26, #SU_UUID]
    ror x9, x9, #32
    ror x10, x10, #32
    stp x9, x10, [sp, #16]
    mov x0, x20
    CSTR x1, "uuid"
    add x2, sp, #16
    mov w3, #4
    bl _nbtw_ints
    mov x0, x20
    CSTR x1, "anger"
    ldrsw x2, [x26, #SU_ANGER]
    bl _nbtw_int
    mov x0, x20
    bl _nbtw_end
    add x26, x26, #SU_SIZE
    sub w27, w27, #1
    b 1b
2:  ldp x29, x30, [sp], #32
    ret

; get(x0 NV *out, x1 const NV *compound, x2 key) -> eq when it is a compound
wd_compound:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    ldp x29, x30, [sp], #16
    ret
; _warden_read(EN*, const NV *compound)
.set RD_A, 0                            ; NVs
.set RD_B, NV_SIZE
.set RD_C, 2*NV_SIZE
.set RD_D, 3*NV_SIZE
.set RD_IT, 4*NV_SIZE
.set RD_VI, 4*NV_SIZE+NI_SIZE
.set RD_SIZE, RD_VI+VI_SIZE
FN _warden_read
    ENTER RD_SIZE
    mov x19, x0
    mov x28, x1
    bl wd_make
    cbz x0, 9f
    mov x22, x0
    BREGS 9f
    ldp w9, w10, [x21, #BR_HAVE]        ; only what the save has
    movz w11, #((1 << (M_EMERGE-16)) | (1 << (M_DIGCD-16)) | (1 << (M_SONICCD-16))), lsl #16
    bic w9, w9, w11
    bic w10, w10, w11
    stp w9, w10, [x21, #BR_HAVE]
    mov x0, sp
    mov x1, x28
    CSTR x2, "Brain"
    bl wd_compound
    b.ne 2f
    add x0, sp, #RD_B
    mov x1, sp
    CSTR x2, "memories"
    bl wd_compound
    b.ne 2f
.macro RMEM key, m
    CSTR x2, "minecraft:\key"
    mov w26, #\m
    bl wd_rmem
.endm
    add x27, sp, #RD_B
    RMEM is_emerging, M_EMERGE
    RMEM dig_cooldown, M_DIGCD
    RMEM sonic_boom_cooldown, M_SONICCD
2:  mov x0, sp                          ; listener
    mov x1, x28
    CSTR x2, "listener"
    bl wd_compound
    b.ne 5f
    add x0, sp, #RD_B
    mov x1, sp
    CSTR x2, "event"
    bl wd_compound
    b.ne 3f
    add x0, sp, #RD_B
    add x1, sp, #RD_VI
    bl sk_rdinfo
    cbz w0, 3f
    add x0, x22, #WR_SC+SC_CUR
    add x1, sp, #RD_VI
    mov x2, #VI_SIZE
    bl _memcpy
3:  add x0, sp, #RD_B
    mov x1, sp
    CSTR x2, "event_delay"
    bl _nbtr_get
    cmp w0, #TAG_INT
    b.ne 4f
    add x0, sp, #RD_B
    bl _nbtr_int
    bic w0, w0, w0, asr #31
    str w0, [x22, #WR_SC+SC_TRAVEL]
4:  add x0, sp, #RD_B
    mov x1, sp
    CSTR x2, "selector"
    bl wd_compound
    b.ne 5f
    add x0, sp, #RD_C
    add x1, sp, #RD_B
    CSTR x2, "event"
    bl wd_compound
    b.ne 5f
    add x0, sp, #RD_C
    add x1, sp, #RD_VI
    bl sk_rdinfo
    cbz w0, 5f
    add x0, x22, #WR_SC+SC_SEL
    add x1, sp, #RD_VI
    mov x2, #VI_SIZE
    bl _memcpy
    mov x9, #-1
    str x9, [x22, #WR_SC+SC_TICK]
    add x0, sp, #RD_C
    add x1, sp, #RD_B
    CSTR x2, "tick"
    bl _nbtr_get
    cmp w0, #TAG_LONG
    b.ne 5f
    add x0, sp, #RD_C
    bl _nbtr_int
    str x0, [x22, #WR_SC+SC_TICK]
5:  mov x0, sp                          ; anger: everybody is away until the next look
    mov x1, x28
    CSTR x2, "anger"
    bl wd_compound
    b.ne 9f
    add x0, sp, #RD_B
    mov x1, sp
    CSTR x2, "suspects"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 9f
    add x0, sp, #RD_IT
    add x1, sp, #RD_B
    bl _nbtr_iter
    add x26, x22, #WR_AWAY
    mov w27, #0
6:  add x0, sp, #RD_IT
    add x1, sp, #RD_C
    bl _nbtr_next
    cbz w0, 8f
    cmp w0, #TAG_COMPOUND
    b.ne 9f                             ; one that is broken spoils the list
    add x0, sp, #RD_D
    add x1, sp, #RD_C
    CSTR x2, "uuid"
    bl _nbtr_get
    cmp w0, #TAG_INTS
    b.ne 9f
    ldr w9, [sp, #RD_D+NV_COUNT]
    cmp w9, #4
    b.ne 9f
    ldr x9, [sp, #RD_D+NV_PTR]
    ldp x10, x11, [x9]
    rev x10, x10
    rev x11, x11
    cmp w27, #SU_MAX
    b.hs 7f
    stp x10, x11, [x26, #SU_UUID]
7:  add x0, sp, #RD_D
    add x1, sp, #RD_C
    CSTR x2, "anger"
    bl _nbtr_get
    cbz w0, 9f
    add x0, sp, #RD_D
    bl _nbtr_int
    tbnz w0, #31, 9f
    cmp w27, #SU_MAX
    b.hs 6b
    str w0, [x26, #SU_ANGER]
    add x26, x26, #SU_SIZE
    add w27, w27, #1
    b 6b
8:  str w27, [x22, #WR_NAWAY]
9:  LEAVE
; rmem(x27 const NV *memories, x2 key, w26 M_*): one without a value that matters. Uses the caller's RD_C and RD_D
wd_rmem:
    add x0, sp, #RD_C
    add x9, sp, #RD_D
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x9, [sp, #16]
    mov x1, x27
    bl wd_compound
    b.ne 9f
    mov w9, #1
    lsl w12, w9, w26
    ldp w9, w10, [x21, #BR_HAVE]
    orr w9, w9, w12
    stp w9, w10, [x21, #BR_HAVE]
    ldp x1, x0, [sp, #16]
    CSTR x2, "ttl"
    bl _nbtr_get
    cbz w0, 9f
    ldr x0, [sp, #24]
    bl _nbtr_int
    add x9, x21, #BR_TTLS
    str x0, [x9, w26, uxtw #3]
    mov w9, #1
    lsl w12, w9, w26
    ldr w9, [x21, #BR_TTL]
    orr w9, w9, w12
    str w9, [x21, #BR_TTL]
9:  ldp x29, x30, [sp], #32
    ret

; ================================================================ start
.macro LOOK fn, off, name
    CSTR x0, "minecraft:\name"
    bl \fn
    str w0, [x19, #\off]
.endm
.macro LOOKREG reg, off, name
    CSTR x0, "minecraft:\reg"
    CSTR x1, "minecraft:\name"
    bl _reg_find
    str w0, [x19, #\off]
.endm
FN _warden_init
    ENTER
    ADR x19, wd
    ldr w9, [x19, #WD_READY]
    cbnz w9, 9f
    LOOK _ent_find, WD_TYPE, "warden"
    tbnz w0, #31, 9f
    LOOK _ent_find, WD_STAND, "armor_stand"
    LOOK _blk_find, WD_AIR, "air"
    LOOKREG "damage_type", WD_DMOB, "mob_attack"
    LOOKREG "damage_type", WD_DSONIC, "sonic_boom"
    LOOKREG "damage_type", WD_DMAGIC, "indirect_magic"
    LOOKREG "damage_type", WD_DBLAST, "player_explosion"
    LOOKREG "mob_effect", WD_XDARK, "darkness"
    mov w0, #5
    CSTR x1, "minecraft:is_projectile"
    bl _tag_find
    str w0, [x19, #WD_TPROJ]
.macro LOOKPT off, name
    LOOKREG "particle_type", \off, \name
    bl _pt_type
    str w0, [x19, #\off]
.endm
    LOOKPT WD_PVIB, "vibration"
    LOOKPT WD_PBOOM, "sonic_boom"
    LOOKPT WD_PBLOCK, "block"
    LOOK _snd_find, WS_EMERGE, "entity.warden.emerge"
    LOOK _snd_find, WS_DIG, "entity.warden.dig"
    LOOK _snd_find, WS_AGITATED, "entity.warden.agitated"
    LOOK _snd_find, WS_SNIFF, "entity.warden.sniff"
    LOOK _snd_find, WS_ROAR, "entity.warden.roar"
    LOOK _snd_find, WS_CHARGE, "entity.warden.sonic_charge"
    LOOK _snd_find, WS_BOOM, "entity.warden.sonic_boom"
    LOOK _snd_find, WS_IMPACT, "entity.warden.attack_impact"
    LOOK _snd_find, WS_CLICKS, "entity.warden.tendril_clicks"
    LOOK _snd_find, WS_LISTEN, "entity.warden.listening"
    LOOK _snd_find, WS_LISTENANGRY, "entity.warden.listening_angry"
    LOOK _snd_find, WS_AMBIENT, "entity.warden.ambient"
    LOOK _snd_find, WS_ANGRY, "entity.warden.angry"
    LOOK _snd_find, WS_HEART, "entity.warden.heartbeat"
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    str x0, [x19, #WD_ETS]
    ADR x0, wd_rng
    mov x1, #0x3a7d
    bl _lr_seed
    ldr w0, [x19, #WD_TYPE]
    ADR x1, _warden_tick
    ADR x2, _warden_hurt
    ADR x3, wd_death
    bl _ent_register
    CSTR x0, "warden"
    ADR x1, _warden_read
    ADR x2, _warden_write
    mov w3, #64                         ; ESF_BRAIN: it writes its own
    bl _entsave_register_named
    mov w9, #1
    str w9, [x19, #WD_READY]
9:  LEAVE

; Functions of modules that may be missing
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.macro WEAK0 name
    .globl \name
    .weak_definition \name
    .p2align 2
\name:
    mov x0, #0
    ret
.endm
    WEAK0 sk_occluded                   ; sculk.s: (const VI*, P) -> 1 behind wool
    WEAK0 sk_rdinfo                     ; (const NV*, VI*) -> 1
    WEAK0 sk_wrinfo                     ; (NW*, const VI*)
.text
.endif
