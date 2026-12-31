; Tests of src/warden.s with the real entity.s, aicore.s, animal_water_brain.s and vitals.s on test/stub_level.s.
; build/t_warden/unit.sh builds it (as t_dragon.s, with animal_water_brain.s and WRD_TEST=1). The pack is
; build/pack/26.4.1.pack, made from the player's own install; without it the test skips.
; Expected values: Horizon's mobs/warden/tests.rs, warden_target_tests.rs, digging_tests.rs, warden_owned_memory_tests.rs
; (named where they are used), or the durations of warden_brain.rs added up next to the check.
.include "test.inc"
.include "parity.inc"
.set WRD_DEFS_ONLY, 1
.include "../warden.s"

.data
.p2align 3
.globl _blk_fx, _bx, _hostile_vt, _passive_player_uuid, _ge_mob_fn, _sb_me
_blk_fx: .space 512
_bx:     .space 65536
_hostile_vt: .quad Lvt
_ge_mob_fn: .quad 0
_passive_player_uuid: .quad 0x1111222233334444, 0x5555666677778888
_sb_me:  .asciz "Player"
    .p2align 3
Lwteam:  .quad 0, 0, 0              ; teams of the warden, of others, of the player
Lnavoid: .long 0
Lnboom:  .long 0                    ; particles by kind
Lndust:  .long 0
Lnwave:  .long 0
Lwall:   .long 0                    ; 1 = wool is in the way
Lwho:    .long 0
.p2align 4
Lpl:     .space PL_SIZE
.p2align 4
Lvt:     .space VT_SIZE
Lty:     .space 64
.set T_WARDEN, 0
.set T_COW, 4
.set T_ZOMBIE, 8
.set T_STAND, 12
.set T_ARROW, 16
.set T_TNT, 20
.set T_CREEPER, 24
Ldm:     .space 64
.set D_PLAYER, 0
.set D_ARROW, 4
.set D_MOB, 8
.set D_BLAST, 12
.set D_KILL, 16
.p2align 3
Lcx:     .space 96
Lnw:     .space 32
Lnw2:    .space 32
Lroot:   .space 48
Lnv:     .space 48*4
.text
.set SRC_NONE0, 0
.macro COUNT sym
    ADR x16, \sym
    ldr w17, [x16]
    add w17, w17, #1
    str w17, [x16]
.endm
; ---------------------------------------------------------------- stand-ins
FN _sb_who
    ldr w9, [x0, #EN_TYPE]
    ADR x10, Lty
    ldr w10, [x10, #T_WARDEN]
    cmp w9, w10
    ADR x0, Lwteam
    add x9, x0, #8
    csel x0, x0, x9, eq
    ret
FN _sb_team_of
    ADR x9, _sb_me
    cmp x0, x9
    b.ne 1f
    ADR x0, Lwteam+16
1:  ldr x0, [x0]
    ret
FN _se_mob_volume
    fmov s0, #4.0
    ret
FN _adv_player
    COUNT Lnavoid
    ret
FN _pt_type
    ret
FN _pt_simple
    ret
FN _veh_of
FN _veh_unlink
    mov x0, #0
    ret
FN _pt_po_block
    ret
FN _pt_add_with
FN _pt_add
    ADR x9, Lptids
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    cmp w0, w10
    b.ne 1f
    COUNT Lnboom
1:  cmp w0, w11
    b.ne 2f
    COUNT Lndust
2:  cmp w0, w12
    b.ne 3f
    COUNT Lnwave
3:  mov w0, #1
    ret
FN sk_occluded
    ADR x9, Lwall
    ldr w0, [x9]
    ret
FN _awater_food
FN _awater_breed
FN _entsave_untag
FN _blk_set
FN _bx_upd
FN _bx_destroy
FN _ent_drop
FN _xp_spawn
    mov x0, #0
    ret
FN _entsave_register_named
    mov w0, #1
    ret
Lborder4:                               ; a border of size 4 at the origin holds x and z in [-2, 2)
    add w9, w1, #2
    add w10, w3, #2
    cmp w9, #4
    ccmp w10, #4, #2, lo
    cset w0, lo
    ret
.data
Lptids:  .space 16
.text
; ---------------------------------------------------------------- helpers
.macro TYPE off, name
    CSTR x0, "minecraft:\name"
    bl _ent_find
    ADR x9, Lty
    str w0, [x9, #\off]
.endm
.macro DMG off, name
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:\name"
    bl _reg_find
    ADR x9, Ldm
    str w0, [x9, #\off]
.endm
.macro PTID off, name
    CSTR x0, "minecraft:particle_type"
    CSTR x1, "minecraft:\name"
    bl _reg_find
    ADR x9, Lptids
    str w0, [x9, #\off]
.endm
.macro FSC2 s, v
    ldr \s, 7780f
    b 7781f
    .p2align 2
7780: .float \v
7781:
.endm
.macro EXPECT name, r, v
    mov w10, \r
    MOV32 w9, \v
    cmp w10, w9
    cset w0, eq
    CHECK "\name", x10
.endm
.macro SAME name, a, b
    cmp \a, \b
    cset w0, eq
    CHECK "\name", x0
.endm
.macro WORD w, base, off=0
    ADR x16, \base
    ldr \w, [x16, #\off]
.endm
.macro AT x, y, z
    ldr d0, 7780f
    ldr d1, 7780f + 8
    ldr d2, 7780f + 16
    b 7781f
    .p2align 3
7780: .double \x, \y, \z
7781:
.endm
; mem(x21 BR*): 1 when it has the memory, and how long it lasts
.macro HAS name, m, v
    ldr w9, [x21, #BR_HAVE]
    ubfx w9, w9, #\m, #1
    EXPECT "\name", w9, \v
.endm
.macro LASTS name, m, v
    ldr w9, [x21, #BR_TTLS + 8*\m]
    EXPECT "\name", w9, \v
.endm
.macro POSE name, v
    ldr w9, [x22, #WR_POSE]
    EXPECT "\name", w9, \v
.endm
Lreset:
    ENTER
    bl _stub_reset
    bl Lclear
    ADR x9, _stub_level
    mov w10, #2
    str w10, [x9, #LVL_DIFFICULTY]
    mov x10, #10000
    str x10, [x9, #LVL_TIME]
    add x0, x9, #LVL_RNG
    mov w1, #42
    bl _lr_seed
    ADR x9, _ai_player
    str wzr, [x9, #PV_FLAGS]
    ADR x9, _ent_g
    ADR x10, Lpl
    ADR x11, Lvt
    stp x10, x11, [x9, #G_PLAYER]
    str xzr, [x9, #G_PLEVEL]
    str wzr, [x9, #G_PFLAGS]
    ADR x9, Lwteam
    stp xzr, xzr, [x9]
    str xzr, [x9, #16]
    ADR x9, _blk_fx
    str xzr, [x9, #8*FX_BORDER]
    ADR x9, Lnavoid
    stp xzr, xzr, [x9]
    str xzr, [x9, #16]
    CSTR x0, "minecraft:stone"          ; ground at 63
    bl _st_find
    mov w22, w0
    mov w20, #-31
1:  mov w21, #-31
2:  ADR x0, _stub_level
    mov w1, w20
    mov w2, #0
    mov w3, w21
    mov w4, w22
    mov w5, #0
    bl _lvl_set
    add w21, w21, #1
    cmp w21, #31
    b.ne 2b
    add w20, w20, #1
    cmp w20, #31
    b.ne 1b
    LEAVE
; every entity goes
Lclear:
    ENTER
1:  ADR x9, _stub_level
    ldr x9, [x9, #LVL_ENTS]
    cbz x9, 2f
    ldr x0, [x9]
    cbz x0, 2f
    bl _ent_remove
    b 1b
2:  LEAVE
; Lplayer(d0, d1, d2, w0 TIF_* besides)
Lplayer:
    ADR x9, _ai_player
    mov w10, #(TIF_PRESENT | TIF_ALIVE | TIF_PLAYER)
    orr w10, w10, w0
    str w10, [x9, #PV_FLAGS]
    mov w10, #0x41a00000
    str w10, [x9, #PV_HEALTH]
    str d0, [x9, #PV_POS]
    str d1, [x9, #PV_POS+8]
    str d2, [x9, #PV_POS+16]
    ADR x10, Lpl
    str d0, [x10, #PL_POS]
    str d1, [x10, #PL_POS+8]
    str d2, [x10, #PL_POS+16]
    str wzr, [x10, #PL_MODE]
    ldr d3, 7782f
    fsub d4, d0, d3
    fsub d5, d2, d3
    fadd d6, d0, d3
    fadd d7, d2, d3
    ldr d3, 7782f+8
    fadd d3, d1, d3
    str d4, [x9, #PV_BOX]
    str d1, [x9, #PV_BOX+8]
    str d5, [x9, #PV_BOX+16]
    str d6, [x9, #PV_BOX+24]
    str d3, [x9, #PV_BOX+32]
    str d7, [x9, #PV_BOX+40]
    ldr d3, 7782f+16
    fadd d3, d1, d3
    str d3, [x9, #PV_EYEY]
    ADR x10, _stub_level
    str x10, [x9, #PV_LEVEL]
    str xzr, [x9, #PV_VIS]
    str wzr, [x9, #PV_HEADTYPE]
    ret
    .p2align 3
7782: .double 0.3, 1.8, 1.62
.macro PLAYER x, y, z, fl=0
    AT \x, \y, \z
    mov w0, #\fl
    bl Lplayer
.endm
Lmake:                                  ; living ones get 20 of 20 health, which their own module would do
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #24]
    ADR x9, Lty
    ldr w1, [x9, w1, uxtw]
    ADR x0, _stub_level
    bl _ent_spawn
    str x0, [sp, #16]
    ldr w9, [sp, #24]
    cbz w9, 1f                          ; the warden's 500 are its module's
    cmp w9, #T_ARROW
    b.eq 1f
    cmp w9, #T_TNT
    b.eq 1f
    mov w9, #0x41a00000
    str w9, [x0, #EN_HEALTH]
    str w9, [x0, #EN_MAXHP]
1:  add x0, x0, #EN_RNG
    mov w1, #1
    bl _lr_seed
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
.macro MAKE t, x, y, z
    AT \x, \y, \z
    mov w1, #\t
    bl Lmake
.endm
; Lwarden(): a level with one warden at 0.5, 1, 0.5: x19 EN*, x20 AI*, x21 BR*, x22 WR*, x24 time, x25 BK*
Lwarden:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lreset
    MAKE T_WARDEN, 0.5, 1.0, 0.5
    mov x19, x0
    bl wd_make
    mov x22, x0
    bl Lregs
    ldp x29, x30, [sp], #16
    ret
Lregs:
    ldr x20, [x19, #EN_AI]
    mov w9, #AI_TARGETS
    add x21, x20, x9
    ldr x25, [x21]
    ADR x9, _stub_level
    ldr x24, [x9, #LVL_TIME]
    ret
; Lticks(w0 n): n ticks of the warden alone
Lticks:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
1:  str w0, [sp, #16]
    ADR x9, _stub_level
    ldr x10, [x9, #LVL_TIME]
    add x10, x10, #1
    str x10, [x9, #LVL_TIME]
    mov x0, x19
    CKCALL _warden_tick
    ldr w0, [sp, #16]
    subs w0, w0, #1
    b.ne 1b
    ADR x9, _stub_level
    ldr x24, [x9, #LVL_TIME]
    ldp x29, x30, [sp], #32
    ret
.macro TICKS n
    MOV32 w0, \n
    bl Lticks
.endm
; the anger of a suspect
.macro ANGERS name, who, v
    mov x1, \who
    mov x0, x22
    bl Lof
    EXPECT "\name", w0, \v
.endm
Lof:
    add x9, x0, #WR_LIVE
    ldr w10, [x0, #WR_NLIVE]
1:  cbz w10, 2f
    ldr x11, [x9]
    cmp x11, x1
    b.eq 3f
    add x9, x9, #SU_SIZE
    sub w10, w10, #1
    b 1b
2:  mov w0, #0
    ret
3:  ldr w0, [x9, #SU_ANGER]
    ret
.macro MORE who, n                      ; -> w0
    mov x0, x22
    mov x1, \who
    mov w2, #\n
    bl wd_more
.endm
.macro COOL
    mov x0, x22
    bl wd_cool
.endm

; ---------------------------------------------------------------- anger (tests.rs)
Lt_anger:
    ENTER
    bl Lwarden
    MAKE T_COW, 5.5, 1.0, 0.5
    mov x26, x0
    MAKE T_ZOMBIE, 7.5, 1.0, 0.5
    mov x27, x0
    MAKE T_COW, 9.5, 1.0, 0.5
    mov x28, x0
    ldp x9, x10, [x26, #EN_UUID]        ; from_saved [(cow, 95)]
    str x9, [x22, #WR_AWAY+SU_UUID]
    str x10, [x22, #WR_AWAY+SU_UUID+8]
    mov w9, #95
    str w9, [x22, #WR_AWAY+SU_ANGER]
    mov w9, #1
    str w9, [x22, #WR_NAWAY]
    MORE x26, 35
    EXPECT "a mob angered while it was away", w0, 35
    COOL
    ANGERS "both sums, and one less", x26, 129
    ldr w9, [x22, #WR_NAWAY]
    EXPECT "nobody is away", w9, 0

    bl Lwarden
    MAKE T_COW, 5.5, 1.0, 0.5
    mov x26, x0
    MAKE T_ZOMBIE, 7.5, 1.0, 0.5
    mov x27, x0
    MAKE T_COW, 9.5, 1.0, 0.5
    mov x28, x0
    PLAYER 0.5, 1.0, 6.5
    MORE x26, 35
    EXPECT "first", w0, 35
    MORE x26, 35
    EXPECT "second", w0, 70
    MORE x26, 100
    EXPECT "at most 150", w0, 150
    MORE x28, 50
    ldr w9, [x28, #E_PF]                ; one that may not be a target is forgotten
    orr w9, w9, #PF_INVULN
    str w9, [x28, #E_PF]
    MORE x27, 1
    COOL
    ANGERS "one less a second", x26, 149
    ANGERS "invalid", x28, 0
    ANGERS "anger 1 is gone", x27, 0
    ldr w9, [x22, #WR_NLIVE]
    EXPECT "one is left", w9, 1

    mov x0, x22                         ; the order: angry ones, players, anger
    mov x1, x26
    bl wd_calm
    MORE x26, 90
    MORE #1, 50
    MORE x27, 120
    ldr x9, [x22, #WR_LIVE]
    SAME "the angriest first", x9, x27
    ldr x9, [x22, #WR_LIVE+SU_SIZE]
    SAME "then the other angry one", x9, x26
    ldr x9, [x22, #WR_LIVE+2*SU_SIZE]
    EXPECT "then the calm player", w9, 1
    ldr w9, [x22, #WR_HIGH]
    EXPECT "highest", w9, 120
    MORE #1, 40
    ldr x9, [x22, #WR_LIVE]
    EXPECT "an angry player is first", w9, 1
    bl wd_active
    EXPECT "and the active one", w0, 1
    mov x0, x22
    mov x1, #1
    bl wd_calm
    ldr w9, [x22, #WR_HIGH]
    EXPECT "without the player", w9, 120
    ldr x9, [x22, #WR_LIVE]
    SAME "the zombie leads again", x9, x27

    ADR x26, Lbeats                     ; heart_beat_delay
1:  ldp w9, w27, [x26], #8
    tbnz w27, #31, 2f
    bl wd_beat
    cmp w0, w27
    cset w0, eq
    CHECK "heartbeat", x27
    b 1b
2:  LEAVE
.section __TEXT,__const
.p2align 2
Lbeats: .long 0, 40, 40, 25, 80, 10, 150, 10, 0, -1
.text

; ---------------------------------------------------------------- targets (warden_target_tests.rs)
.macro CAN name, who, v
    mov x0, \who
    bl wd_can
    EXPECT "\name", w0, \v
.endm
Lt_target:
    ENTER
    bl Lwarden
    MAKE T_ZOMBIE, 2.5, 1.0, 0.5
    mov x26, x0
    MAKE T_ZOMBIE, 2.5, 1.0, 1.5
    mov x27, x0
    ldr w9, [x27, #E_PF]
    orr w9, w9, #PF_INVULN
    str w9, [x27, #E_PF]
    MAKE T_STAND, 3.5, 1.0, 0.5
    mov x28, x0
    PLAYER 0.5, 1.0, 2.5
    CAN "a stranger", #1, 1
    CAN "a stranger mob", x26, 1
    CAN "an invulnerable mob", x27, 0
    CAN "an armor stand", x28, 0
    CAN "nobody", #0, 0
    MAKE T_WARDEN, 6.5, 1.0, 0.5
    CAN "another warden", x0, 0
    PLAYER 0.5, 1.0, 2.5, TIF_CREATIVE
    CAN "in creative", #1, 0
    PLAYER 0.5, 1.0, 2.5, TIF_SPECTATOR
    CAN "a spectator", #1, 0
    PLAYER 0.5, 1.0, 2.5
    ADR x9, Lwteam
    mov x10, #8
    stp x10, xzr, [x9]
    CAN "alone on its team", #1, 1
    CAN "alone on its team, a mob", x26, 1
    ADR x9, Lwteam
    mov x10, #8
    stp x10, x10, [x9]
    str x10, [x9, #16]
    CAN "an allied player", #1, 0
    CAN "an allied mob", x26, 0
    ADR x9, Lwteam
    stp xzr, xzr, [x9]
    str xzr, [x9, #16]
    ; an_invulnerable_stored_target_reads_as_none_and_the_slot_survives
    mov x0, x26
    bl wd_fight
    bl wd_prey
    SAME "a targetable stored target", x0, x26
    mov x0, x27
    bl wd_fight
    bl wd_prey
    EXPECT "an invulnerable one", w0, 0
    HAS "the slot survives", M_ATTACK, 1
    MORE x27, 10
    MORE x26, 90
    bl wd_anger
    EXPECT "so the highest anger counts", w0, 90
    ; the_warden_ignores_what_lies_outside_the_border
    bl Lwarden
    ADR x9, _blk_fx
    ADR x10, Lborder4
    str x10, [x9, #8*FX_BORDER]
    PLAYER 0.5, 1.0, 0.5
    CAN "inside the border", #1, 1
    mov w1, #0
    mov w2, #64
    mov w3, #0
    bl wd_disturb
    HAS "an inside disturbance is remembered", M_DIST, 1
    LASTS "for five seconds", M_DIST, 100
    LASTS "it does not sniff then", M_SNIFFCD, 100
    MCLR M_DIST
    PLAYER 10.5, 1.0, 0.5
    CAN "outside the border", #1, 0
    mov w1, #10
    mov w2, #64
    mov w3, #0
    bl wd_disturb
    HAS "an outside one is not", M_DIST, 0
    LEAVE

; ---------------------------------------------------------------- hurt (tests.rs)
; HURT damage type, amount, attacker
.macro HURT d, v, by
    mov x0, x19
    WORD w1, Ldm, \d
    fmov s0, #\v
    mov x2, \by
    CKCALL _warden_hurt
.endm
.macro THINK                            ; what was queued is dealt with, on a tick that does not cool
    mov w9, #1
    str w9, [x19, #EN_AGE]
    mov x0, x19
    mov x1, x20
    CKCALL wd_ai
.endm
Lt_hurt:
    ENTER
    bl Lwarden
    MAKE T_COW, 9.5, 1.0, 0.5
    mov x26, x0
    HURT D_MOB, 1.0, x26
    EXPECT "it is hurt", w0, 1
    ldr s0, [x19, #EN_HEALTH]
    fcvtzs w9, s0
    EXPECT "by one of 500", w9, 499
    THINK
    ANGERS "a direct hit from nine blocks", x26, 100
    bl wd_prey
    SAME "and it fights back", x0, x26
    HAS "no boom at once", M_SONICCD, 1
    LASTS "but in ten seconds", M_SONICCD, 199        ; the brain ran once

    bl Lwarden                              ; an arrow from ten blocks: angry, no target yet
    PLAYER 10.5, 1.0, 0.5
    MAKE T_ARROW, 1.0, 2.0, 0.5
    MOV32 w9, PLAYER_ID
    str w9, [x0, #EN_OWNER]
    mov x26, x0
    HURT D_ARROW, 1.0, x26
    ldr w9, [x22, #WR_NHURT]
    EXPECT "one hit waits", w9, 1
    ldr w9, [x22, #WR_HURT+WR_DIRECT]
    EXPECT "not a direct one", w9, 0
    THINK
    ANGERS "the arrow's owner", #1, 100
    HAS "too far to fight", M_ATTACK, 0
    PLAYER 3.5, 1.0, 0.5                    ; inside five blocks, refused by the cooldown
    HURT D_ARROW, 1.0, #1
    EXPECT "the second hit does nothing", w0, 0
    THINK
    ANGERS "but counts", #1, 150
    bl wd_prey
    EXPECT "and makes the target", w0, 1

    bl Lwarden                              ; a creeper's own blast, a TNT somebody lit
    MAKE T_CREEPER, 9.5, 1.0, 0.5
    mov x26, x0
    HURT D_BLAST, 1.0, x26
    ldr w9, [x22, #WR_HURT+WR_DIRECT]
    EXPECT "a creeper is its own blast", w9, 1
    THINK
    bl wd_prey
    SAME "so it is the target", x0, x26
    bl Lwarden
    PLAYER 9.5, 1.0, 0.5
    HURT D_BLAST, 1.0, #1
    THINK
    ANGERS "who lit a TNT", #1, 100
    HAS "is no target", M_ATTACK, 0

    bl Lwarden                              ; in the ground nothing hurts it, but /kill
    mov x0, x19
    movi d0, #0
    CKCALL _warden_new
    POSE "it emerges", PS_EMERGE
    ldr s0, [x19, #EN_HEIGHT]
    fmov s1, #1.0
    fcmp s0, s1
    cset w0, eq
    CHECK "one block high", x0
    PLAYER 2.5, 1.0, 0.5
    HURT D_PLAYER, 5.0, #1
    EXPECT "no harm", w0, 0
    ldr w9, [x22, #WR_NHURT]
    EXPECT "no anger", w9, 0
    HURT D_KILL, 5.0, #0
    EXPECT "/kill does", w0, 1
    LEAVE

; ---------------------------------------------------------------- hearing (sculk.rs)
; EVENT ge, source kind, id, flags, x, y, z
Lpost:
    ADR x0, _stub_level
    ADR x1, Lcx
    ADR x9, _ge_mob_fn
    ldr x16, [x9]
    b _ck_call
.macro EVENT ge, src, id, fl, x, y, z
    ADR x9, Lcx
    mov w10, #GE_\ge + 1
    str w10, [x9, #VI_EV]
    mov w10, #\src
    mov w11, \id
    stp w10, w11, [x9, #VI_SRC]
    str xzr, [x9, #VI_OWN]
    stp xzr, xzr, [x9, #VI_UUID]
    stp xzr, xzr, [x9, #VI_OUUID]
    mov w10, #\fl
    str w10, [x9, #CX_FLAGS]
    AT \x, \y, \z
    ADR x9, Lcx
    stp d0, d1, [x9]
    str d2, [x9, #16]
    fcvtms w10, d0
    fcvtms w11, d1
    fcvtms w12, d2
    str w10, [x9, #CX_BLOCK]
    str w11, [x9, #CX_BLOCK+4]
    str w12, [x9, #CX_BLOCK+8]
    stp x29, x30, [sp, #-16]!
    bl Lpost
    ldp x29, x30, [sp], #16
.endm
.macro HEARD name, v                    ; and forgotten again
    ldr w9, [x22, #WR_SC+SC_SEL+VI_EV]
    cmp w9, #0
    cset w9, ne
    str wzr, [x22, #WR_SC+SC_SEL+VI_EV]
    EXPECT "\name", w9, \v
.endm
Lt_hear:
    ENTER
    bl Lwarden
    PLAYER 8.5, 1.0, 0.5
    EVENT step, SRC_PLAYER, #0, 0, 8.5, 1.0, 0.5
    ADR x9, _passive_player_uuid
    ldp x9, x10, [x9]
    ldr x11, [x22, #WR_SC+SC_SEL+VI_UUID]
    ldr x12, [x22, #WR_SC+SC_SEL+VI_UUID+8]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    cset w0, eq
    CHECK "with who made it", x0
    HEARD "a step", 1
    EVENT step, SRC_PLAYER, #0, CF_CAREFUL, 8.5, 1.0, 0.5
    HEARD "a careful one", 0
    WORD w9, Lnavoid
    EXPECT "was avoided", w9, 1
    EVENT block_place, SRC_PLAYER, #0, CF_CAREFUL, 8.5, 1.0, 0.5
    HEARD "but not what they build", 1
    EVENT step, SRC_PLAYER, #0, CF_DAMP, 8.5, 1.0, 0.5
    HEARD "on wool", 0
    EVENT step, SRC_PLAYER, #0, CF_SPEC, 8.5, 1.0, 0.5
    HEARD "a spectator's", 0
    EVENT flap, SRC_NONE0, #0, 0, 8.5, 1.0, 0.5
    HEARD "wings", 0
    EVENT shriek, SRC_NONE0, #0, 0, 8.5, 1.0, 0.5
    HEARD "a shriek", 1
    EVENT jukebox_play, SRC_NONE0, #0, 0, 8.5, 1.0, 0.5
    HEARD "music", 0
    EVENT explode, SRC_NONE0, #0, 0, 16.5, 3.0, 0.5
    HEARD "sixteen blocks away", 1
    EVENT explode, SRC_NONE0, #0, 0, 17.5, 3.0, 0.5
    HEARD "seventeen", 0
    ADR x9, Lwall
    mov w10, #1
    str w10, [x9]
    EVENT explode, SRC_NONE0, #0, 0, 8.5, 1.0, 0.5
    HEARD "behind wool", 0
    ADR x9, Lwall
    str wzr, [x9]
    MAKE T_WARDEN, 5.5, 1.0, 5.5
    ldr w26, [x0, #EN_ID]
    EVENT step, SRC_ENT, w26, 0, 5.5, 1.0, 5.5
    HEARD "another warden", 0
    MAKE T_ARROW, 5.5, 1.0, 5.5
    ldr w26, [x0, #EN_ID]
    EVENT projectile_land, SRC_ENT, w26, 0, 5.5, 1.0, 5.5
    HEARD "an arrow", 1

    ; of one tick the nearest wins, of two as near the one with the higher frequency
    EVENT step, SRC_NONE0, #0, 0, 8.5, 1.0, 0.5
    EVENT step, SRC_NONE0, #0, 0, 4.5, 1.0, 0.5
    EVENT step, SRC_NONE0, #0, 0, 9.5, 1.0, 0.5
    ldr d0, [x22, #WR_SC+SC_SEL+VI_POS]
    fcvtms w9, d0
    EXPECT "the nearest", w9, 4
    EVENT explode, SRC_NONE0, #0, 0, 4.5, 1.0, 0.5
    EVENT step, SRC_NONE0, #0, 0, 4.5, 1.0, 0.5
    ldr w9, [x22, #WR_SC+SC_SEL+VI_EV]
    EXPECT "the higher one", w9, GE_explode+1
    str wzr, [x22, #WR_SC+SC_SEL+VI_EV]

    ; from 8 blocks: eye 1+2.9*?, see travel: floor(distance) ticks after the tick it sets off in
    PLAYER 8.5, 1.0, 0.5
    EVENT step, SRC_PLAYER, #0, 0, 8.5, 1.0, 0.5
    ldr s8, [x22, #WR_SC+SC_SEL+VI_DIST]
    ldr s0, [x20, #AI_EYE]                  ; sqrt(8^2 + eye^2)
    fcvt d0, s0
    fmul d0, d0, d0
    mov w9, #64
    scvtf d1, w9
    fadd d0, d0, d1
    fsqrt d0, d0
    fcvt s0, d0
    fcmp s0, s8
    cset w0, eq
    CHECK "how far", x0
    TICKS 7
    ldr w9, [x22, #WR_SC+SC_CUR+VI_EV]
    EXPECT "after seven ticks it is still on its way", w9, GE_step+1
    WORD w9, Lnwave
    EXPECT "as one particle", w9, 1
    ANGERS "so far it is calm", #1, 0
    TICKS 1
    ldr w9, [x22, #WR_SC+SC_CUR+VI_EV]
    EXPECT "after eight it is there", w9, 0
    ANGERS "it heard the player", #1, 35
    HAS "and goes to look", M_DIST, 1
    HAS "not listening for two seconds", M_VIBCD, 1
    ldr w9, [x22, #WR_TENDRIL]
    EXPECT "the tendrils twitch", w9, 9
    EVENT step, SRC_PLAYER, #0, 0, 8.5, 1.0, 0.5
    HEARD "deaf for now", 0

    ; loaded half way it only has the UUID, and still knows who it was
    bl Lwarden
    PLAYER 8.5, 1.0, 0.5
    ADR x26, Lcx
    mov w9, #GE_step + 1
    str w9, [x26, #VI_EV]
    stp xzr, xzr, [x26, #VI_SRC]
    ADR x9, _passive_player_uuid
    ldp x9, x10, [x9]
    stp x9, x10, [x26, #VI_UUID]
    stp xzr, xzr, [x26, #VI_OUUID]
    AT 8.5, 1.0, 0.5
    stp d0, d1, [x26]
    str d2, [x26, #16]
    mov x0, x26
    bl wd_receive
    ANGERS "a loaded noise", #1, 35
    ADR x26, Lcx
    stp xzr, xzr, [x26, #VI_UUID]

    ; a projectile: 10 for the first, 35 for the next within five seconds
    bl Lwarden
    PLAYER 12.5, 1.0, 0.5
    ADR x26, Lcx
    mov w9, #GE_projectile_land + 1
    str w9, [x26, #VI_EV]
    str xzr, [x26, #VI_SRC]
    mov x9, #SRC_PLAYER
    str x9, [x26, #VI_OWN]
    AT 4.5, 1.0, 4.5
    stp d0, d1, [x26]
    str d2, [x26, #16]
    mov x0, x26
    bl wd_receive
    ANGERS "the first arrow", #1, 10
    ldr w9, [x21, #WO_DIST]
    EXPECT "it looks where it landed", w9, 4
    mov x0, x26
    bl wd_receive
    ANGERS "the second", #1, 45
    ldr w9, [x21, #WO_DIST]
    EXPECT "and then where it came from", w9, 12
    LEAVE

; ---------------------------------------------------------------- what it does, by the clock (warden_brain.rs durations)
Lt_clock:
    ENTER
    bl Lwarden                              ; it emerges for 134 ticks after the one it starts in
    mov x0, x19
    movi d0, #0
    CKCALL _warden_new
    TICKS 1
    ldr w9, [x21, #BR_ACT]
    EXPECT "emerging is what it does", w9, WA_EMERGE
    WORD w9, Lndust
    EXPECT "30 pieces of the ground", w9, 30
    TICKS 134
    POSE "for 134 ticks", PS_EMERGE
    TICKS 2
    POSE "then it stands", PS_STAND
    ldr s0, [x19, #EN_HEIGHT]
    FSC2 s1, 2.9
    fcmp s0, s1
    cset w0, eq
    CHECK "as high as before", x0

    bl Lwarden                              ; calm for a minute: gone
    mov x11, #1200                          ; as finalizeSpawn leaves it
    MTTL M_DIGCD, x11
    TICKS 1195
    POSE "a minute alone", PS_STAND
    mov w27, #300                           ; and once it has got where it was walking (WALK_TARGET absent)
1:  TICKS 1
    ldr w9, [x22, #WR_POSE]
    cmp w9, #PS_DIG
    b.eq 2f
    subs w27, w27, #1
    b.ne 1b
2:  POSE "it digs", PS_DIG
    TICKS 100                               ; it stops when now > start + 100
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #15, #1
    EXPECT "for a hundred ticks", w9, 0
    TICKS 1
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #15, #1
    EXPECT "and is gone", w9, 1

    bl Lwarden                              ; one that may not vanish stays
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x19, #EN_FLAGS]
    mov x11, #3
    MTTL M_DIGCD, x11
    TICKS 1
    LASTS "a persistent one keeps its minute", M_DIGCD, 1199  ; 1200 before the brain's first count

    bl Lwarden                              ; angry: it roars for 84 ticks, then it fights
    PLAYER 12.5, 1.0, 0.5
    mov x0, #1
    mov w1, #100
    mov w2, #1
    bl wd_angers
    ANGERS "angry", #1, 100
    TICKS 1
    HAS "who it will roar at", M_ROAR, 1
    TICKS 1
    POSE "it roars", PS_ROAR
    TICKS 84
    POSE "for 84 ticks", PS_ROAR
    TICKS 2
    POSE "and stops", PS_STAND
    bl wd_prey
    EXPECT "then it fights", w0, 1
    ldr w9, [x21, #BR_ACT]
    EXPECT "that is what it does", w9, ACT_FIGHT
    ldr x9, [x19, #EN_TARGET]
    EXPECT "and what others see", w9, 1

    ; beside it: a blow of 30 with its cooldown
    ADR x0, Lvt
    bl _vit_init
    ADR x9, _ent_g
    ADR x10, Lvt
    str x10, [x9, #G_VIT]
    ADR x10, _stub_level
    str x10, [x9, #G_PLEVEL]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fmov d3, #1.5
    fadd d0, d0, d3
    mov w0, #0
    bl Lplayer
    MTTL M_SONICCD, x24                     ; no boom now
    mov w26, #0
1:  TICKS 1
    add w26, w26, #1
    ldr w9, [x21, #BR_HAVE]
    tbnz w9, #M_ATTCD, 2f
    cmp w26, #45                            ; it has to see them first: once in 20 ticks
    b.lo 1b
2:  LASTS "eighteen ticks to the next blow", M_ATTCD, 18
    LASTS "and no boom for two seconds", M_SONICCD, 40
    ADR x9, Lvt
    ldr s0, [x9, #VT_HEALTH]
    fcmp s0, #0.0
    cset w0, eq
    CHECK "thirty hearts' halves are enough", x0

    ; out of its reach: the boom
    bl Lwarden
    ADR x0, Lvt
    bl _vit_init
    ADR x9, _ent_g
    ADR x10, Lvt
    str x10, [x9, #G_VIT]
    ADR x10, _stub_level
    str x10, [x9, #G_PLEVEL]
    MAKE T_COW, 0.5, 1.0, 10.5              ; a cow with health enough
    mov x26, x0
    FSC2 s0, 100.0
    str s0, [x26, #EN_HEALTH]
    str s0, [x26, #EN_MAXHP]
    MORE x26, 150
    mov x0, x26
    bl wd_fight
    MCLR M_SONICCD
    mov w9, #ACT_FIGHT
    str w9, [x21, #BR_ACT]
    TICKS 1
    HAS "it charges", M_SONICDELAY, 1
    LASTS "for 34 ticks", M_SONICDELAY, 34
    TICKS 33
    WORD w9, Lnboom
    EXPECT "nothing yet", w9, 0
    mov w27, #3
1:  AT 0.5, 1.0, 0.5                        ; it has walked up to them: back to ten blocks
    stp d0, d1, [x19, #EN_POS]
    str d2, [x19, #EN_POS+16]
    TICKS 1
    subs w27, w27, #1
    b.ne 1b
    WORD w9, Lnboom                         ; sqrt(10^2 + (1.3 - 1.6)^2) = 10.004: 1..16
    EXPECT "a beam through them", w9, 16
    ldr s0, [x26, #EN_HEALTH]
    fcvtzs w9, s0
    EXPECT "ten, whatever they wear", w9, 90
    ldr d0, [x26, #EN_VEL+16]
    fcmp d0, #0.0
    cset w0, gt
    CHECK "and it throws them back", x0
    LEAVE

; ---------------------------------------------------------------- sniffing, touching, the tick it digs
; Lsniff(): ticks until it sniffs, w26 = ticks from there until it stands again (0: never)
Lsniff:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w27, #60
1:  TICKS 1
    ldr w9, [x22, #WR_POSE]
    cmp w9, #PS_SNIFF
    b.eq 2f
    subs w27, w27, #1
    b.ne 1b
2:  mov w26, #0
    cbz w27, 4f
3:  TICKS 1
    add w26, w26, #1
    ldr w9, [x22, #WR_POSE]
    cbz w9, 4f
    cmp w26, #200
    b.lo 3b
4:  ldp x29, x30, [sp], #16
    ret
.macro TOUCH
    ADR x9, _stub_level
    ldr x24, [x9, #LVL_TIME]
    bl wd_touch
.endm
Lt_near:
    ENTER
    bl Lwarden                              ; somebody stands still four blocks away
    PLAYER 4.5, 1.0, 0.5
    bl Lsniff                               ; IS_SNIFFING at T, Sniffing from T+1, over when now > T+1+84
    EXPECT "it sniffs for 84 ticks", w26, 86
    ANGERS "it smelled the player", #1, 35
    HAS "and goes there", M_DIST, 1
    ldr w9, [x21, #WO_DIST]
    EXPECT "to its block", w9, 4
    LASTS "five seconds", M_DIST, 100
    LASTS "without sniffing", M_SNIFFCD, 100
    HAS "sniffed", M_SNIFF, 0
    bl Lwarden                              ; more than six blocks away, wherever it strolls before
    PLAYER 16.5, 1.0, 0.5
    bl Lsniff
    EXPECT "it sniffs there too", w26, 86
    ANGERS "but is not angry", #1, 0
    HAS "it goes to look all the same", M_DIST, 1
    ldr w9, [x21, #WO_DIST]
    EXPECT "to that block", w9, 16

    bl Lwarden                              ; Warden.doPush
    PLAYER 1.2, 1.0, 0.5                    ; 0.45 + 0.3 wide: they overlap
    TOUCH
    ANGERS "touched", #1, 35
    LASTS "once a second", M_TOUCHCD, 20
    ldr w9, [x21, #WO_DIST]
    EXPECT "it looks who that was", w9, 1
    TOUCH
    ANGERS "not twice", #1, 35
    MCLR M_TOUCHCD
    TOUCH
    ANGERS "a second later again", #1, 70
    MCLR M_TOUCHCD
    PLAYER 1.3, 1.0, 0.5                    ; 0.8 away: they do not
    TOUCH
    ANGERS "beside it", #1, 70

    bl Lwarden                              ; a cooldown of 3 is gone at the fourth count, then DIG, whose start wants
    mov x11, #3                             ; no WALK_TARGET
    MTTL M_DIGCD, x11
    mov w27, #4
1:  MCLR M_WALK
    TICKS 1
    subs w27, w27, #1
    b.ne 1b
    POSE "after four ticks", PS_STAND
    ldr w9, [x21, #BR_ACT]
    EXPECT "it is about to dig", w9, WA_DIG
    MCLR M_WALK
    TICKS 1
    POSE "and does", PS_DIG
    LEAVE

; ---------------------------------------------------------------- saving (warden_owned_memory_tests.rs)
; what is read back: Lnv NV of root, x26 bytes
Lsave:                                      ; the warden as a compound -> Lroot
    ENTER
    ADR x0, Lnw
    bl _nbtw_init
    ADR x0, Lnw
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x19
    ADR x1, Lnw
    CKCALL _warden_write
    ADR x0, Lnw
    bl _nbtw_end
    ADR x9, Lnw
    ldp x1, x2, [x9]
    ADR x0, Lroot
    bl _nbtr_root
    EXPECT "it can be read", w0, 1
    LEAVE
Lload:                                      ; into another warden: x19..
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    MAKE T_WARDEN, 3.5, 1.0, 0.5
    mov x19, x0
    ADR x1, Lroot
    CKCALL _warden_read
    bl Lregs
    ldr x22, [x20, #AI_USER]
    ldp x29, x30, [sp], #16
    ret
Lt_save:
    ENTER
    bl Lwarden
    MAKE T_COW, 5.5, 1.0, 0.5
    mov x26, x0
    ADR x9, _ge_mob_fn
    ldr x9, [x9]
    cmp x9, #0
    cset w0, ne
    CHECK "it listens", x0
    mov x11, #2
    MTTL M_EMERGE, x11
    mov x11, #17
    MTTL M_DIGCD, x11
    mov x11, #3
    MTTL M_SONICCD, x11
    MORE #1, 40
    MORE x26, 90
    bl Lsave
    bl Lload
    HAS "is_emerging", M_EMERGE, 1
    LASTS "two ticks", M_EMERGE, 2
    LASTS "dig_cooldown", M_DIGCD, 17
    LASTS "sonic_boom_cooldown", M_SONICCD, 3
    ldr w9, [x22, #WR_NAWAY]
    EXPECT "two suspects", w9, 2
    ldr w9, [x22, #WR_AWAY+SU_ANGER]
    EXPECT "the angrier first", w9, 90
    ldp x9, x10, [x26, #EN_UUID]
    ldr x11, [x22, #WR_AWAY+SU_UUID]
    ldr x12, [x22, #WR_AWAY+SU_UUID+8]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    cset w0, eq
    CHECK "by its UUID", x0
    PLAYER 0.5, 1.0, 8.5
    COOL                                    ; a second later both are known again
    ANGERS "the cow", x26, 89
    ANGERS "the player", #1, 39
    ldp w9, w10, [x21, #BR_HAVE]            ; for good, and none
    bic w9, w9, #(1 << M_DIGCD)
    stp w9, w10, [x21, #BR_HAVE]
    MSET M_EMERGE
    bl Lsave
    bl Lload
    HAS "no dig_cooldown", M_DIGCD, 0
    HAS "emerging", M_EMERGE, 1
    ldr w9, [x21, #BR_TTL]
    ubfx w9, w9, #M_EMERGE, #1
    EXPECT "for good", w9, 0
    ; a_saved_sonic_boom_cooldown_reloads_and_expires_on_schedule: 3 is gone after the fourth count
    mov x11, #3
    MTTL M_SONICCD, x11
    TICKS 3
    HAS "it rests at zero", M_SONICCD, 1
    TICKS 1
    HAS "and is gone", M_SONICCD, 0
    ; all gone: nobody listens any more
    bl Lclear
    bl Lpost
    ADR x9, _ge_mob_fn
    ldr x9, [x9]
    EXPECT "the hook is given back", w9, 0
    LEAVE

.globl _main
_main:
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    mov w1, #4
    bl _access
    cbz w0, 1f
    CSTR x0, "SKIP warden: no build/pack/26.4.1.pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    bl _jm_init
    bl _ent_init
    bl _proj_init
    bl _ai_init
    bl _brain_setup
    ADR x0, Lvt
    bl _vit_init
    PTID 0, "sonic_boom"
    PTID 4, "block"
    PTID 8, "vibration"
    CKCALL _warden_init
    TYPE T_WARDEN, "warden"
    TYPE T_COW, "cow"
    TYPE T_ZOMBIE, "zombie"
    TYPE T_STAND, "armor_stand"
    TYPE T_ARROW, "arrow"
    TYPE T_TNT, "tnt"
    TYPE T_CREEPER, "creeper"
    DMG D_PLAYER, "player_attack"
    DMG D_ARROW, "arrow"
    DMG D_MOB, "mob_attack"
    DMG D_BLAST, "player_explosion"
    DMG D_KILL, "generic_kill"
    bl Lt_anger
    bl Lt_target
    bl Lt_hurt
    bl Lt_hear
    bl Lt_clock
    bl Lt_near
    bl Lt_save
    CSTR x0, "warden"
    bl _t_done
    LEAVE
