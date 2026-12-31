; Raids in the running game, and what every raider knows and does: reference/horizon crates/horizon-client/src
; game/mobs/raids/mod.rs, mobs/raider.rs, game/mobs/mob_gear.rs (apply_raid_buffs), mobs/doors.rs (the vindicator's) and
; game/administration/commands/raid.rs. The rules themselves are raid.s. docs/PARITY-raid.md is the manual. Main thread.
;
;   _rdr_init()                              after _boss_init. Wraps the behaviour of pillager, vindicator, witch
;   _rdr_tick(LVL*, const PL*)               once a tick, after _sv_tick: omens, raids, raiders, bars, bells
;   _rdr_leave()                             the world closes, after its last save, before its entities go
;   _rdr_save() -> 0 or -1                   raids.dat of the dimension they belong to, when it changed. While _save_dim
;                                            still says that dimension
;   _rdr_nbt_write(NW*), _rdr_nbt_read(const NV*)   the player's raid_omen_position
;   _rdr_drink(VT*, const SK*)               an ominous bottle was drunk
;   _rdr_spawn(LVL*, w1 RK_*, d0-d2, w2 1 = leader, w3 RSN_*) -> EN*   patrols, raids
;   _raid_level() -> RR* or 0
;   _raid_start_at(const i32 pos[3], w1 amplifier of the omen or -1) -> RD* or 0
;   _raid_status(LVL*, w1 x, w2 y, w3 z) -> 0 none, 1 before a wave, 2 a wave is there, 3 won, 4 lost
;   _raid_active(EN*) -> w0 1: a raider in an active raid
;   _raid_bell(LVL*, w1 x, w2 y, w3 z): a bell was rung. _rdr_block_event calls it, which survive.s calls
;   _raid_command(w0 verb, w1 number or -1, char *out, w3 cap) -> w0 result, w1 1 = it worked
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.set AI_DEFS_ONLY, 1
.include "../aicore.s"
.include "raid.inc"
.include "stats.inc"

.set NW_BUF, 0
.set NW_LEN, 8
.set NW_SIZE, 32
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_PTR, 0
.set NV_SIZE, 48
.set TAG_INTS, 11
.set DATA_VERSION, 5141
.set PLAYER_ID, 0x7fffffff
.set HD_FLAGS, EN_DATA0+8       ; hostile.s
.set HDF_CHEER, 1 << 25         ; entmodel.s: a vindicator with its arms up
.set HDF_LEADER, 64
.set EQ_HEAD, EN_EQUIP+5*SK_SIZE
.set RSN_NATURAL, 0
.set RSN_PATROL, 5
.set RSN_EVENT, 7
.set RSN_COMMAND, 8
.set SB_AIR, 1                  ; spawn.s
.set SB_MBNL, 27
.set ME_WAVE3, 2                ; mobench.s
.set ME_WAVE5, 3
.set ME_AXE, 4
.set ME_AXE5, 5

; Raiders
.set RK_PILLAGER, 1
.set RK_VINDICATOR, 2
.set RK_EVOKER, 3
.set RK_ILLUSIONER, 4
.set RK_WITCH, 5
.set RK_RAVAGER, 6
.set RK_COUNT, 7

; SR: PatrollingMonster and Raider. EN_SR points to it
.set EN_SR, EN_EXTRA+72         ; free in hostile.s
.set SR_EN, 0
.set SR_ID, 8
.set SR_FLAGS, 12
.set SR_TARGET, 16              ; i32[3] patrol_target
.set SR_WAVE, 28
.set SR_COOL, 32                ; i64 game time
.set SR_RAID, 40                ; i32, 0 = none
.set SR_OUTSIDE, 44
.set SR_CENTER, 48              ; i32[3]
.set SR_BITEM, 60               ; the item entity at SR_BAT
.set SR_BAT, 64                 ; f64[3]
.set SR_HURT, 88                ; u64 when it was last hurt, against others
.set SR_PRE, 96                 ; f32 its health before
.set SR_NUNR, 100
.set SR_HOMES, 104              ; RX*
.set SR_KIND, 112
.set SR_HEAL, 116                ; i32 a witch: ticks until it may heal another raider
.set SR_UNR, 120                ; {i64 until, u32 item, pad}[8] banners without a way to them
.set SR_MAXUNR, 8
.set SR_SIZE, 248
.set SF_LEADER, 1
.set SF_PATROL, 2
.set SF_TARGET, 4
.set SF_CANJOIN, 8
.set SF_CELEB, 16
.set SF_ACTIVE, 32
.set SF_RAIDED, 64
.set SF_OVER, 128
.set SF_LOSS, 256
.set SF_VILLAGE, 512
.set SF_BANNER, 1024
.set SF_RECRUIT, 2048
.set SF_RIDER, 4096
.set SF_REG, 8192
.set SF_GOALS, 16384

; RX: what the game keeps about a raid besides its rules
.set RX_NEXT, 0
.set RX_ID, 8
.set RX_N, 12
.set RX_AT, 16                  ; i64 when the beds were looked for, RX_HAS
.set RX_BEDS, 24                ; i32[3][]
.set RX_SEEN, 32                ; u64 the last hurt the bar knows
.set RX_HAS, 40
.set RX_LIVE, 44
.set RX_SIZE, 48

; BB: a bar that is shown
.set BB_ID, 0
.set BB_NAME, 4
.set BB_COUNT, 8
.set BB_PROG, 12
.set BB_SEEN, 16
.set BB_SIZE, 20
.set MAXBAR, 8

; BL: a bell that rings
.set BL_POS, 0                  ; i32[3]
.set BL_TICKS, 12
.set BL_ON, 16                  ; 1 shakes, 2 resonates
.set BL_RES, 20
.set BL_AT, 24                  ; i64 lastRingTimestamp
.set BL_N, 32
.set BL_IDS, 40                 ; u32*, the raiders around it when it was rung
.set BL_SIZE, 48
.set MAXBELL, 16

.set RG_LVL, 0
.set RG_LIST, 8                 ; SR*[], in the order of the level's entities
.set RG_N, 16
.set RG_CAP, 20
.set RG_HSEQ, 24
.set RG_RR, 32
.set RG_DIM, RG_RR+RR_SIZE      ; dimension + 1 of RG_RR, 0 = none
.set RG_HASPOS, RG_DIM+4
.set RG_POS, RG_HASPOS+4        ; i32[3] raid_omen_position
.set RG_ODUR, RG_POS+12         ; what the last tick saw of Raid Omen
.set RG_OAMP, RG_ODUR+4
.set RG_NBAR, RG_OAMP+4
.set RG_BARS, RG_NBAR+4
.set RG_RX, (RG_BARS+MAXBAR*BB_SIZE+7) & -8
.set RG_NBELL, RG_RX+8
.set RG_READY, RG_NBELL+4
.set RG_TYPE, RG_READY+4        ; i32[RK_COUNT]
.set RG_ITEMT, RG_TYPE+4*RK_COUNT ; entity types: item, villager, iron_golem
.set RG_VILT, RG_ITEMT+4
.set RG_GOLT, RG_VILT+4
.set RG_XBAD, RG_GOLT+4         ; effects
.set RG_XRAID, RG_XBAD+4
.set RG_XHERO, RG_XRAID+4
.set RG_XGLOW, RG_XHERO+4
.set RG_SBAD, RG_XGLOW+4        ; sounds
.set RG_SRAID, RG_SBAD+4
.set RG_SPOUR, RG_SRAID+4
.set RG_SHORN, RG_SPOUR+4
.set RG_SBELL, RG_SHORN+4
.set RG_SCHEER, RG_SBELL+4      ; i32[RK_COUNT]
.set RG_SAMB, RG_SCHEER+4*RK_COUNT
.set RG_IBANNER, RG_SAMB+4*RK_COUNT
.set RG_IBOW, RG_IBANNER+4
.set RG_IAXE, RG_IBOW+4
.set RG_IBOTTLE, RG_IAXE+4
.set RG_RRAIDS, RG_IBOTTLE+4    ; the rule
.set RG_NHEADS, RG_RRAIDS+4     ; 1 = rd_heads is filled
.set RG_LOADED, RG_NHEADS+4
.set RG_BANNER, (RG_LOADED+4+15) & -16 ; SK Raid.getOminousBannerInstance
.set RG_FN, RG_BANNER+SK_SIZE   ; {tick, hurt, death}[RK_COUNT] as they were
.set RG_OLDFIN, RG_FN+24*RK_COUNT
.set RG_OLDDEATH, RG_OLDFIN+8
.set RG_BELLS, RG_OLDDEATH+8
.set RG_MODE, RG_BELLS+MAXBELL*BL_SIZE   ; the player's PL_MODE at the last tick
.set RG_PEFFECT, RG_MODE+4      ; T_* of minecraft:entity_effect
.set RG_BELLB, RG_PEFFECT+4     ; the block
.set RG_SIZE, RG_BELLB+4
.set HEADS, 8192                ; bytes: 65536 states
.zerofill __DATA,__bss,rg,(RG_SIZE+15)&-16,4
; What of it is the player's: {address, bytes}, ended by 0. serve.s lets a guest's take its place (docs/seat.txt)
.section __DATA,__const
.p2align 3
.globl _rdr_seat
_rdr_seat:
    .quad rg+RG_HASPOS, 24           ; to RG_OAMP
    .quad 0
.zerofill __DATA,__bss,rd_heads,HEADS,3
.zerofill __DATA,__bss,rd_kind,512,3    ; RK_* by entity type
.zerofill __DATA,__bss,rd_theal,32,2    ; TL whom a witch heals

; Without the statistics' and advancements' modules, cspawn.s, trader.s and lead.s
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                     ; see statweak.inc
.irp f, _stat_custom, _adv_player, _csp_init, _csp_leave, _csp_save, _trd_init, _lead_init
    .globl \f
    .weak_definition \f
\f:
    ret
.endr
.text
.p2align 2

; an ENTER whose x28 is rg
.macro RENTER n=0
    .if (\n) & 15
    .error "a frame that is no multiple of 16"
    .endif
    ENTER \n
    ADR x28, rg
.endm
.macro BLOCKOF w, en                    ; w9-w11 the block of an EN*'s feet
    ldp d0, d1, [\en, #EN_POS]
    ldr d2, [\en, #EN_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
.endm
.macro NEXTINT n                        ; x19 = EN*: w0 = nextInt(n)
    add x0, x19, #EN_RNG
    mov w1, #\n
    bl _lr_bound
.endm
; w = 1 when the EN* is alive and there
.macro LIVES w, en
    ldr \w, [\en, #EN_FLAGS]
    ubfx w16, \w, #15, #1
    and \w, \w, #EF2_ALIVE
    bic \w, \w, w16
.endm

.section __TEXT,__const
.p2align 3
c16:    .double 16.0
c48sq:  .double 2304.0
c10:    .double 10.0
c04:    .double 0.4
c90:    .double 90.0
c0595:  .double 0.595
c07:    .double 0.7
c115:   .double 1.15
chalf:  .double 1.5707963267948966
cpi10:  .double 0.3141592653589793
c105:   .float 1.05
c1414:  .double 1.999396
.text

; ================================================================ what a raider knows
; sr_kind(EN*) -> w9 RK_* or 0. Leaf
.macro KINDOF w, en
    ldr w9, [\en, #EN_TYPE]
    ADR x10, rd_kind
    cmp w9, #512
    csel w9, w9, wzr, lo
    ldrb \w, [x10, w9, uxtw]
.endm
; sr_have(EN*) -> x0 SR* or 0. Leaf
sr_have:
    ldr x9, [x0, #EN_SR]
    cbz x9, 1f
    ldr x10, [x9, #SR_EN]
    cmp x10, x0
    csel x9, x9, xzr, eq
1:  mov x0, x9
    ret
; sr_new(EN*) -> x0 SR*, empty, or 0 when it is no raider
sr_new:
    RENTER
    mov x19, x0
    KINDOF w20, x19
    mov x0, #0
    cbz w20, 9f
    mov x0, x19
    bl sr_have
    cbnz x0, 9f
    mov x0, #1
    mov x1, #SR_SIZE
    bl _calloc
    cbz x0, 9f
    mov x21, x0
    ldp w22, w23, [x28, #RG_N]
    cmp w22, w23
    b.lo 1f
    add w23, w23, #64
    ldr x0, [x28, #RG_LIST]
    ubfiz x1, x23, #3, #32
    bl _realloc
    cbz x0, 9f
    str x0, [x28, #RG_LIST]
    str w23, [x28, #RG_CAP]
1:  ldr x9, [x28, #RG_LIST]
    str x21, [x9, w22, uxtw #3]
    add w22, w22, #1
    str w22, [x28, #RG_N]
    str x19, [x21, #SR_EN]
    ldr w9, [x19, #EN_ID]
    str w9, [x21, #SR_ID]
    str w20, [x21, #SR_KIND]
    str x21, [x19, #EN_SR]
    mov x0, x21
9:  LEAVE
; sr_of(EN*) -> x0 SR* or 0. One that was not seen before came by a spawn that hostile.s has finalized: Raider and
; PatrollingMonster.finalizeSpawn for commands, eggs, structures
sr_of:
    ldr x9, [x0, #EN_SR]
    cbz x9, 1f
    ldr x10, [x9, #SR_EN]
    cmp x10, x0
    b.ne 1f
    mov x0, x9
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl sr_new
    cbz x0, 9f
    ldr x1, [sp, #16]
    mov w9, #SF_CANJOIN
    ldr w10, [x0, #SR_KIND]
    cmp w10, #RK_WITCH
    b.hs 2f
    ldr w10, [x1, #HD_FLAGS]
    tst w10, #HDF_LEADER
    b.eq 2f
    orr w9, w9, #SF_LEADER
    str w9, [x0, #SR_FLAGS]
    str x0, [sp, #24]
    mov x0, x1
    bl rd_wear
    ldr x0, [sp, #24]
    b 9f
2:  str w9, [x0, #SR_FLAGS]
9:  ldp x29, x30, [sp], #32
    ret

; rd_wear(EN*): the ominous banner on its head. Its drop chance of 2.0 comes from mobgear.s
rd_wear:
    ADR x1, rg+RG_BANNER
    add x0, x0, #EQ_HEAD
    b _item_copy
; rd_wears(EN*) -> w0 1: Raider.isCaptain without the leader flag
rd_wears:
    ADR x1, rg+RG_BANNER
    add x0, x0, #EQ_HEAD
    ldr w9, [x0, #SK_COUNT]
    cmp w9, #1
    b.ne 1f
    b _item_same
1:  mov w0, #0
    ret

; rd_find_target(EN*, SR*, w2 x, w3 y, w4 z): findPatrolTarget from a block
rd_find_target:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    NEXTINT 1000
    sub w0, w0, #500
    add w21, w21, w0
    NEXTINT 1000
    sub w0, w0, #500
    add w23, w23, w0
    stp w21, w22, [x20, #SR_TARGET]
    str w23, [x20, #SR_TARGET+8]
    ldr w9, [x20, #SR_FLAGS]
    orr w9, w9, #SF_TARGET | SF_PATROL
    str w9, [x20, #SR_FLAGS]
    LEAVE

; rd_tidy(LVL*): who is gone leaves the list, the rest stand as the level has them
rd_tidy:
    RENTER
    mov x19, x0
    ldr x20, [x28, #RG_LIST]
    ldr w21, [x28, #RG_N]
    mov w22, #0                         ; read, written
    mov w23, #0
1:  cmp w22, w21
    b.hs 3f
    ldr x24, [x20, w22, uxtw #3]
    add w22, w22, #1
    ldr x9, [x24, #SR_EN]
    ldr w10, [x9, #EN_ID]
    ldr w11, [x24, #SR_ID]
    cmp w10, w11
    b.ne 22f
    ldr w10, [x9, #EN_FLAGS]
    tst w10, #EF2_REMOVED
    b.ne 2f
    ldr x10, [x9, #EN_LEVEL]
    cmp x10, x19
    b.ne 2f
    ldr x11, [x9, #E_SEQ]               ; insertion: nearly always it stays at the end
    mov w12, w23
11: cbz w12, 12f
    sub w13, w12, #1
    ldr x14, [x20, w13, uxtw #3]
    ldr x15, [x14, #SR_EN]
    ldr x15, [x15, #E_SEQ]
    cmp x15, x11
    b.ls 12f
    str x14, [x20, w12, uxtw #3]
    mov w12, w13
    b 11b
12: str x24, [x20, w12, uxtw #3]
    add w23, w23, #1
    b 1b
2:  str xzr, [x9, #EN_SR]
22: mov x0, x24
    bl _free
    b 1b
3:  str w23, [x28, #RG_N]
    LEAVE

; ================================================================ goals
; add_at(EN*, w1 index, w2 priority, const GL*, params): a goal before others that are registered already
add_at:
    ENTER
    mov w20, w1
    mov w21, w2
    mov x22, x3
    mov x23, x4
    ldr x24, [x0, #EN_AI]
    ldr w25, [x24, #AI_NGOALS]
    cmp w25, #AI_MAXGOALS
    b.hs 9f
    cmp w20, w25
    csel w20, w20, w25, lo
    add x26, x24, #AI_GOALS
    ubfiz x9, x20, #7, #32
    add x26, x26, x9
    add x0, x26, #GS_SIZE
    mov x1, x26
    sub w2, w25, w20
    ubfiz x2, x2, #7, #32
    bl _memmove
    mov x0, x26
    mov x1, #GS_SIZE
    bl _bzero
    stp x22, x23, [x26]
    str w21, [x26, #GS_PRIO]
    add w25, w25, #1
    str w25, [x24, #AI_NGOALS]
    add x9, x24, #AI_GOALLOCK           ; who runs keeps its locks
    mov w10, #4
1:  ldrsb w11, [x9]
    cmp w11, w20
    b.lt 2f
    add w11, w11, #1
    strb w11, [x9]
2:  add x9, x9, #1
    subs w10, w10, #1
    b.ne 1b
9:  LEAVE

.section __DATA,__const
.p2align 3
gp_door: .long 0, 0
        .quad door_hard
hl_what: .long GNTF_SEE | GNTF_MOBS, -1  ; no roll
        .quad rd_theal, 0, 0, 0
        .double 0, 0
        .quad 0
hl_player: .long GNTF_SEE | GNTF_PLAYER, 10
        .quad 0, 0, hl_free, 0
        .double 0, 0
        .quad 0
; prio, goal, params of raider.rs register, then what an illager's own list lacks: place behind the first five
common: .quad 4, _gl_rdr_patrol, 0
        .quad 1, _gl_rdr_banner, 0
        .quad 3, _gl_rdr_path, 0
        .quad 4, _gl_rdr_village, 0
        .quad 5, _gl_rdr_cheer, 0
.text
; sr_goals(SR*): once, as soon as hostile.s has made its AI
sr_goals:
    ldr w9, [x0, #SR_FLAGS]
    tst w9, #SF_GOALS
    b.ne 1f
    ldr x10, [x0, #SR_EN]
    ldr x10, [x10, #EN_AI]
    cbnz x10, 2f
1:  ret
2:  ENTER
    mov x20, x0
    orr w9, w9, #SF_GOALS
    str w9, [x20, #SR_FLAGS]
    ldr x19, [x20, #SR_EN]
    ADR x21, common
    mov w22, #0
3:  mov x0, x19
    mov w1, w22
    ldp x2, x3, [x21], #24
    mov x4, #0
    bl add_at
    add w22, w22, #1
    cmp w22, #5
    b.lo 3b
    ldr w23, [x20, #SR_KIND]
    cmp w23, #RK_PILLAGER
    b.ne 4f
    mov x0, x19
    mov w1, #7                          ; behind Float and the creaking
    mov w2, #2
    ADR x3, _gl_rdr_hold
    mov x4, #0
    bl add_at
    b 9f
4:  cmp w23, #RK_WITCH
    b.eq 5f
    cmp w23, #RK_VINDICATOR
    b.ne 9f
    mov x0, x19
    mov w1, #7
    mov w2, #2
    ADR x3, _gl_rdr_break
    ADR x4, gp_door
    bl add_at
    mov x0, x19
    mov w1, #8
    mov w2, #3
    ADR x3, _gl_rdr_open
    mov x4, #0
    bl add_at
    mov x0, x19
    mov w1, #9
    mov w2, #4
    ADR x3, _gl_rdr_hold
    mov x4, #0
    bl add_at
    b 9f
5:  mov x0, x19                         ; a witch looks for whom to heal first, then for the player
    ADR x1, _gl_witch_heal
    bl _ai_goal_remove
    mov x0, x19
    ADR x1, _gl_nearest
    bl _ai_goal_remove
    mov x0, x19
    mov w1, #1
    mov w2, #2
    ADR x3, _gl_rdr_heal
    ADR x4, hl_what
    bl _ai_goal_add
    mov x0, x19
    mov w1, #1
    mov w2, #3
    ADR x3, _gl_nearest
    ADR x4, hl_player
    bl _ai_goal_add
9:  LEAVE

.macro ASIN goal, off
    ADR x9, \goal
    ldr x9, [x9, #\off]
    br x9
.endm
; hl_free(EN*) -> w0: NearestAttackableWitchTargetGoal: only while it need not wait with healing
hl_free:
    ldr x9, [x0, #EN_SR]
    mov w0, #1
    cbz x9, 1f
    ldr w9, [x9, #SR_HEAL]
    cmp w9, #0
    cset w0, le
1:  ret
; NearestHealableRaiderTargetGoal: in a raid another raider, then ten seconds nobody
GOALDEF _gl_rdr_heal, GF_TARGET, Lhl_use, Lhl_cont, Lhl_start, Lhl_stop
Lhl_use:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp x2, x3, [sp, #32]
    ldr x9, [x0, #EN_SR]
    cbz x9, 8f
    ldr w10, [x9, #SR_HEAL]
    cmp w10, #0
    b.gt 8f
    add x0, x0, #EN_RNG
    bl _lr_bool
    cbz w0, 8f
    ldp x0, x1, [sp, #16]
    ldp x2, x3, [sp, #32]
    ldr x9, [x0, #EN_SR]
    ldr w9, [x9, #SR_FLAGS]
    tst w9, #SF_ACTIVE
    b.eq 8f
    ldp x29, x30, [sp], #48
    ASIN _gl_nearest, GL_USE
8:  mov w0, #0
    ldp x29, x30, [sp], #48
    ret
Lhl_cont:
    ASIN _gl_nearest, GL_CONT
Lhl_start:
    ldr x9, [x0, #EN_SR]
    mov w10, #100                       ; reducedTickDelay(200)
    str w10, [x9, #SR_HEAL]
    ASIN _gl_nearest, GL_START
Lhl_stop:
    ASIN _gl_nearest, GL_STOP
; _rdr_heals(EN* witch, who, s0 its health) -> x0 cstr the potion a raider gets, and the witch turns away from it; 0 for anybody else
FN _rdr_heals
    cmp x1, #1
    b.ls 8f
    KINDOF w9, x1
    cbz w9, 8f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str s0, [sp, #16]
    mov x1, #0
    bl _ai_set_target
    ldr s0, [sp, #16]
    ldp x29, x30, [sp], #32
    CSTR x0, "minecraft:healing"
    CSTR x1, "minecraft:regeneration"
    fmov s1, #4.0
    fcmp s0, s1
    csel x0, x0, x1, ls
    ret
8:  mov x0, #0
    ret

; Every goal function: x19 EN*, x20 AI*, x21 its state, x22 SR*, x28 rg
.macro GSTART n=0
    RENTER \n
    mov x19, x0
    mov x20, x1
    mov x21, x2
    ldr x22, [x0, #EN_SR]
.endm
.macro TARGETOF                         ; x0 who
    add x0, x20, #AI_TGT
    bl _ai_who
.endm
.macro TIME r
    ldr \r, [x19, #EN_LEVEL]
    ldr \r, [\r, #LVL_TIME]
.endm

; hm_pos(LVL*, w1 x, w2 z) -> w0 y: heightmap_pos, MOTION_BLOCKING_NO_LEAVES. w3 SB_*: SB_AIR asks for WORLD_SURFACE
hm_pos:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    ldr w22, [x19, #LVL_DMINY]
    asr w1, w1, #4
    asr w2, w2, #4
    bl _lvl_chunk
    mov x23, x0
    mov w0, w22
    cbz x23, 9f
    bl _spawn_state_table
    mov x24, x0
    ldr w0, [x23, #CH_MAXY]             ; nothing is above it
    ldr w9, [x19, #LVL_MINY]
    add w10, w0, #1
    ldr w11, [x19, #LVL_DHEIGHT]
    add w11, w11, w22
    cmp w10, w11
    csel w0, w10, w11, lt
    sub w12, w0, w9
    add x13, x23, #CH_BLOCKS
    and w14, w20, #15
    bfi w14, w21, #4, #4
    add x13, x13, x14, lsl #1
    sbfiz x12, x12, #9, #32
    add x13, x13, x12
1:  cmp w0, w22
    b.le 8f
    sub x13, x13, #512
    ldrh w12, [x13]
    ldr x12, [x24, x12, lsl #3]
    tbnz x12, #SB_MBNL, 9f
    sub w0, w0, #1
    b 1b
8:  mov w0, w22
9:  LEAVE
; surface(LVL*, w1 x, w2 z) -> w0 y: WORLD_SURFACE
surface:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    ldr w22, [x19, #LVL_DMINY]
    asr w1, w1, #4
    asr w2, w2, #4
    bl _lvl_chunk
    mov x23, x0
    mov w0, w22
    cbz x23, 9f
    bl _spawn_state_table
    mov x24, x0
    ldr w0, [x23, #CH_MAXY]
    add w0, w0, #1
    ldr w9, [x19, #LVL_MINY]
    ldr w11, [x19, #LVL_DHEIGHT]
    add w11, w11, w22
    cmp w0, w11
    csel w0, w0, w11, lt
    sub w12, w0, w9
    sbfiz x12, x12, #9, #32
    add x13, x23, #CH_BLOCKS
    add x13, x13, x12
    and w14, w20, #15
    bfi w14, w21, #4, #4
    add x13, x13, x14, lsl #1
1:  cmp w0, w22
    b.le 8f
    sub x13, x13, #512
    ldrh w12, [x13]
    ldr x12, [x24, x12, lsl #3]
    tbz x12, #SB_AIR, 9f
    sub w0, w0, #1
    b 1b
8:  mov w0, w22
9:  LEAVE

; near_center(const i32 p[3], EN* x19, d0 distance) -> w0 1: closerToCenterThan. Leaf
near_center:
    ldp w9, w10, [x0]
    ldr w11, [x0, #8]
    fmov d7, #0.5
    scvtf d1, w9
    fadd d1, d1, d7
    scvtf d2, w10
    fadd d2, d2, d7
    scvtf d3, w11
    fadd d3, d3, d7
    ldp d4, d5, [x19, #EN_POS]
    ldr d6, [x19, #EN_POS+16]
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

; others(EN* x19, d0 reach, fn(SR* x0, x1 ctx), x2 ctx, w3 SF_* they may not have) -> w0 how many: living raiders whose
; place is within reach + its width (+ height up and down)
others:
    RENTER
    mov x20, x1
    mov x21, x2
    mov w22, w3
    ldp s1, s2, [x19, #EN_WIDTH]
    fcvt d1, s1
    fcvt d2, s2
    fadd d8, d0, d1
    fadd d9, d0, d2
    ldr w23, [x28, #RG_N]
    mov w24, #0
    mov w25, #0
1:  cmp w24, w23
    b.hs 9f
    ldr x9, [x28, #RG_LIST]
    ldr x26, [x9, w24, uxtw #3]
    add w24, w24, #1
    ldr x9, [x26, #SR_EN]
    cmp x9, x19
    b.eq 1b
    ldr w10, [x26, #SR_FLAGS]
    tst w10, w22
    b.ne 1b
    LIVES w10, x9
    cbz w10, 1b
    ldp d0, d1, [x9, #EN_POS]
    ldr d2, [x9, #EN_POS+16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fabd d3, d0, d3
    fabd d4, d1, d4
    fabd d5, d2, d5
    fcmp d3, d8
    fccmp d4, d9, #2, ls
    fccmp d5, d8, #2, ls
    b.hi 1b
    add w25, w25, #1
    cbz x20, 1b
    mov x0, x26
    mov x1, x21
    blr x20
    b 1b
9:  mov w0, w25
    LEAVE

; ---------------------------------------------------------------- LongDistancePatrolGoal
GOALDEF _gl_rdr_patrol, GF_MOVE, Lpt_use, 0, 0, 0, Lpt_tick
Lpt_use:
    GSTART
    ldr w9, [x22, #SR_FLAGS]
    mov w10, #SF_PATROL | SF_TARGET | SF_RIDER
    and w9, w9, w10
    cmp w9, #SF_PATROL | SF_TARGET
    b.ne 8f
    TIME x9
    ldr x10, [x22, #SR_COOL]
    cmp x9, x10
    b.lt 8f
    TARGETOF
    cmp x0, #0
    cset w0, eq
    LEAVE
8:  mov w0, #0
    LEAVE
Lpt_tick:
    GSTART 32
    mov x0, x19
    bl _nav_done
    cbz w0, 9f
    LITD d0, c16
    mov x1, #0
    mov w3, #SF_ACTIVE
    bl others
    ldr w23, [x22, #SR_FLAGS]
    cbnz w0, 1f
    tst w23, #SF_PATROL
    b.eq 1f
    bic w23, w23, #SF_PATROL
    str w23, [x22, #SR_FLAGS]
    b 9f
1:  tst w23, #SF_LEADER
    b.eq 2f
    add x0, x22, #SR_TARGET
    LITD d0, c10
    bl near_center
    cbz w0, 2f
    BLOCKOF w, x19
    mov x0, x19
    mov x1, x22
    mov w2, w9
    mov w3, w10
    mov w4, w11
    bl rd_find_target
    b 9f
2:  ldp w9, w10, [x22, #SR_TARGET]
    ldr w11, [x22, #SR_TARGET+8]
    fmov d3, #0.5
    scvtf d8, w9
    fadd d8, d8, d3                     ; d8-d10 where to
    scvtf d9, w10
    scvtf d10, w11
    fadd d10, d10, d3
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fsub d11, d0, d8                    ; from there to here
    fsub d12, d1, d9
    fsub d13, d2, d10
    LITD d0, c90                        ; Vec3.yRot(90): radians
    bl _jm_cos
    fcvt d14, s0
    LITD d0, c90
    bl _jm_sin
    fcvt d15, s0
    fmul d0, d11, d14
    fmul d1, d13, d15
    fadd d0, d0, d1
    fmul d2, d13, d14
    fmul d3, d11, d15
    fsub d2, d2, d3
    LITD d4, c04
    fmul d0, d0, d4
    fmul d1, d12, d4
    fmul d2, d2, d4
    fadd d0, d0, d8
    fadd d1, d1, d9
    fadd d2, d2, d10
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d6, d0, d0                     ; normalize
    fmul d7, d1, d1
    fadd d6, d6, d7
    fmul d7, d2, d2
    fadd d6, d6, d7
    fsqrt d6, d6
    LITD d7, ctiny
    fcmp d6, d7
    b.mi 3f
    fdiv d0, d0, d6
    fdiv d2, d2, d6
    b 4f
3:  movi d0, #0
    movi d2, #0
4:  LITD d7, c10
    fmul d0, d0, d7
    fmul d2, d2, d7
    fadd d0, d0, d3
    fadd d2, d2, d5
    fcvtms w24, d0
    fcvtms w25, d2
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w24
    mov w2, w25
    bl hm_pos
    mov w26, w0
    tst w23, #SF_LEADER
    LITD d3, c07
    b.eq 5f
    LITD d3, c0595
5:  mov x0, x19
    scvtf d0, w24
    scvtf d1, w26
    scvtf d2, w25
    bl _nav_move_to
    cbz w0, 6f
    tst w23, #SF_LEADER
    b.eq 9f
    stp w24, w26, [sp]
    str w25, [sp, #8]
    LITD d0, c16
    ADR x1, pt_follow
    mov x2, sp
    mov w3, #SF_ACTIVE
    bl others
    b 9f
6:  ldp d0, d1, [x19, #EN_POS]          ; moveRandomly
    ldr d2, [x19, #EN_POS+16]
    fcvtms w24, d0
    fcvtms w25, d2
    NEXTINT 16
    sub w9, w24, #8
    add w24, w9, w0
    NEXTINT 16
    sub w9, w25, #8
    add w25, w9, w0
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w24
    mov w2, w25
    bl hm_pos
    scvtf d0, w24
    scvtf d1, w0
    scvtf d2, w25
    LITD d3, c07
    mov x0, x19
    bl _nav_move_to
    TIME x9
    add x9, x9, #200
    str x9, [x22, #SR_COOL]
9:  LEAVE
.section __TEXT,__const
.p2align 3
ctiny:  .double 0.00001
.text
; the leader's companions follow: setPatrolTarget
pt_follow:
    ldp w9, w10, [x1]
    ldr w11, [x1, #8]
    stp w9, w10, [x0, #SR_TARGET]
    str w11, [x0, #SR_TARGET+8]
    ldr w9, [x0, #SR_FLAGS]
    orr w9, w9, #SF_TARGET | SF_PATROL
    str w9, [x0, #SR_FLAGS]
    ret

; ---------------------------------------------------------------- ObtainRaidLeaderBannerGoal
GOALDEF _gl_rdr_banner, GF_MOVE, Lob_use, Lob_cont, Lob_start
; -> w0 1. x22
ob_may:
    ldr w9, [x22, #SR_FLAGS]
    mov w10, #SF_ACTIVE | SF_OVER | SF_BANNER
    and w9, w9, w10
    mov w10, #SF_ACTIVE | SF_BANNER
    cmp w9, w10
    ldr w9, [x22, #SR_KIND]
    ccmp w9, #RK_WITCH, #2, eq
    cset w0, lo
    ret
Lob_use:
    GSTART
    bl ob_may
    cbz w0, 9f
    ldp d0, d1, [x22, #SR_BAT]
    ldr d2, [x22, #SR_BAT+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    mov x0, x19
    mov w4, #1
    bl _nav_create
    cbz x0, 1f
    ldr w9, [x0, #PH_REACHED]
    mov w0, #1
    cbnz w9, 9f
1:  TIME x9                             ; no way there: not for 600 ticks. The old ones go
    add x10, x22, #SR_UNR
    mov x11, x10
    ldr w12, [x22, #SR_NUNR]
    mov w13, #0
2:  cbz w12, 4f
    sub w12, w12, #1
    ldp x14, x15, [x10], #16
    cmp x9, x14
    b.ge 2b
    stp x14, x15, [x11], #16
    add w13, w13, #1
    b 2b
4:  cmp w13, #SR_MAXUNR
    b.lo 5f
    mov w13, #SR_MAXUNR-1
    sub x11, x11, #16
5:  add x9, x9, #600
    ldr w10, [x22, #SR_BITEM]
    stp x9, x10, [x11]
    add w13, w13, #1
    str w13, [x22, #SR_NUNR]
    mov w0, #0
9:  LEAVE
Lob_cont:
    GSTART
    bl ob_may
    cbz w0, 9f
    mov x0, x19
    bl _nav_done
    eor w0, w0, #1
9:  LEAVE
Lob_start:
    GSTART
    mov w9, #AI_PEND
    add x1, x20, x9
    LITD d0, c115
    mov x0, x19
    bl _nav_start
    LEAVE

; ---------------------------------------------------------------- PathfindToRaidGoal. State: i32 recruitmentTick
GOALDEF _gl_rdr_path, GF_MOVE, Lpr_use, Lpr_cont, 0, 0, Lpr_tick
pr_valid:
    ldr w9, [x22, #SR_FLAGS]
    mov w10, #SF_ACTIVE | SF_OVER | SF_VILLAGE
    and w9, w9, w10
    cmp w9, #SF_ACTIVE
    cset w0, eq
    ret
Lpr_use:
    GSTART
    bl pr_valid
    cbz w0, 9f
    ldr w9, [x22, #SR_FLAGS]
    mov w0, #0
    tst w9, #SF_RIDER
    b.ne 9f
    TARGETOF
    cmp x0, #0
    cset w0, eq
9:  LEAVE
Lpr_cont:
    GSTART
    bl pr_valid
    LEAVE
Lpr_tick:
    GSTART 48
    ldr w9, [x19, #EN_AGE]
    ldr w10, [x21]
    cmp w9, w10
    b.le 1f
    add w9, w9, #20
    str w9, [x21]
    ldr w9, [x22, #SR_FLAGS]
    orr w9, w9, #SF_RECRUIT
    str w9, [x22, #SR_FLAGS]
1:  mov x0, x19
    bl _nav_done
    cbz w0, 9f
    add x0, x22, #SR_CENTER
    mov w1, #15
    mov w2, #4
    LITD d0, chalf
    bl hop_to
    cbz w0, 9f
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    fmov d3, #1.0
    mov x0, x19
    bl _nav_move_to
9:  LEAVE
; hop_to(const i32 p[3], w1, w2, d0 angle), x19, the caller's [sp] f64[3] out -> w0 1: getPosTowards the bottom centre
hop_to:
    mov x4, sp
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    ldp w9, w10, [x0]
    ldr w11, [x0, #8]
    fmov d4, #0.5
    scvtf d1, w9
    fadd d1, d1, d4
    scvtf d2, w10
    scvtf d3, w11
    fadd d3, d3, d4
    stp d1, d2, [sp, #16]
    str d3, [sp, #32]
    add x3, sp, #16
    mov x0, x19
    bl _ai_rand_towards
    ldp x29, x30, [sp], #48
    ret

; ---------------------------------------------------------------- RaiderMoveThroughVillageGoal
.set MV_POI, 0                  ; i32[3]
.set MV_HAS, 12
.set MV_STUCK, 16
.set MV_N, 20
.set MV_SEEN, 24                ; i32[3][3]: the third one goes before a fourth comes
GOALDEF _gl_rdr_village, GF_MOVE, Lmv_use, Lmv_cont, Lmv_start, Lmv_stop, Lmv_tick
Lmv_use:
    GSTART
    ldr w9, [x21, #MV_N]
    cmp w9, #2
    b.ls 1f
    sub w9, w9, #1
    str w9, [x21, #MV_N]
    ldur x10, [x21, #MV_SEEN+12]
    ldur x11, [x21, #MV_SEEN+20]
    ldur x12, [x21, #MV_SEEN+28]
    stp x10, x11, [x21, #MV_SEEN]
    str x12, [x21, #MV_SEEN+16]
1:  ldr w9, [x22, #SR_FLAGS]
    mov w10, #SF_ACTIVE | SF_OVER
    and w9, w9, w10
    cmp w9, #SF_ACTIVE
    b.ne 8f
    TARGETOF
    cbnz x0, 8f
    ldr x23, [x22, #SR_HOMES]
    cbz x23, 8f
    mov w1, #-1                         ; first how many
    bl mv_pick
    cbz w0, 8f
    mov w1, w0
    add x0, x19, #EN_RNG
    bl _lr_bound
    mov w1, w0
    bl mv_pick
    ldp w9, w10, [x1]
    ldr w11, [x1, #8]
    mov w12, #1
    stp w9, w10, [x21, #MV_POI]
    stp w11, w12, [x21, #MV_POI+8]
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; mv_pick(w1 which one or -1), x19, x21, x23 RX* -> w0 how many fit, x1 that one
mv_pick:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x24, x25, [sp, #16]
    stp x26, x27, [sp, #32]
    mov w27, w1
    mov w24, #0
    ldr x25, [x23, #RX_BEDS]
    ldr w26, [x23, #RX_N]
1:  cbz w26, 8f
    ldp w9, w10, [x25]
    ldr w11, [x25, #8]
    ldr w12, [x21, #MV_N]
    add x13, x21, #MV_SEEN
2:  cbz w12, 3f
    ldp w14, w15, [x13]
    ldr w16, [x13, #8]
    add x13, x13, #12
    sub w12, w12, #1
    cmp w14, w9
    ccmp w15, w10, #0, eq
    ccmp w16, w11, #0, eq
    b.ne 2b
    b 4f
3:  mov x0, x25
    LITD d0, cbell48
    bl near_center
    cbz w0, 4f
    cmp w24, w27
    b.eq 8f
    add w24, w24, #1
4:  add x25, x25, #12
    sub w26, w26, #1
    b 1b
8:  mov w0, w24
    mov x1, x25
    ldp x24, x25, [sp, #16]
    ldp x26, x27, [sp, #32]
    ldp x29, x30, [sp], #48
    ret
.section __TEXT,__const
.p2align 3
cbell48: .double 48.0
.text
Lmv_cont:
    GSTART
    ldr w9, [x21, #MV_HAS]
    ldr w10, [x21, #MV_STUCK]
    cmp w9, #0
    ccmp w10, #0, #0, ne
    b.ne 8f
    mov x0, x19
    bl _nav_done
    cbnz w0, 8f
    TARGETOF
    cbnz x0, 8f
    mov x0, x21
    ldr s0, [x19, #EN_WIDTH]
    fcvt d0, s0
    fmov d1, #1.0
    fadd d0, d0, d1
    bl near_center
    eor w0, w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
Lmv_start:
    GSTART
    str wzr, [x19, #EN_NOACTION]
    ldr w9, [x21, #MV_HAS]
    cbz w9, 1f
    ldp w9, w10, [x21]
    ldr w11, [x21, #8]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    adrp x9, c105@PAGE
    ldr s3, [x9, c105@PAGEOFF]
    fcvt d3, s3
    mov x0, x19
    bl _nav_move_to
1:  str wzr, [x21, #MV_STUCK]
    LEAVE
Lmv_stop:
    GSTART
    ldr w9, [x21, #MV_HAS]
    cbz w9, 9f
    mov x0, x21
    fmov d0, #1.0
    bl near_center
    cbz w0, 9f
    ldr w9, [x21, #MV_N]
    cmp w9, #3
    b.hs 9f
    add w10, w9, #1
    str w10, [x21, #MV_N]
    mov w10, #12
    add x11, x21, #MV_SEEN
    umaddl x11, w9, w10, x11
    ldr x9, [x21]
    ldr w10, [x21, #8]
    str x9, [x11]
    str w10, [x11, #8]
9:  LEAVE
Lmv_tick:
    GSTART 48
    ldr w9, [x21, #MV_HAS]
    cbz w9, 9f
    mov x0, x19
    bl _nav_done
    cbz w0, 9f
    mov x0, x21
    mov w1, #16
    mov w2, #7
    LITD d0, cpi10
    bl hop_to
    cbnz w0, 1f
    mov x0, x21
    mov w1, #8
    mov w2, #7
    LITD d0, chalf
    bl hop_to
    cbnz w0, 1f
    mov w9, #1
    str w9, [x21, #MV_STUCK]
    b 9f
1:  ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    adrp x9, c105@PAGE
    ldr s3, [x9, c105@PAGEOFF]
    fcvt d3, s3
    mov x0, x19
    bl _nav_move_to
9:  LEAVE

; ---------------------------------------------------------------- RaiderCelebration
GOALDEF _gl_rdr_cheer, GF_MOVE, Lch_use, 0, Lch_start, Lch_stop, Lch_tick
Lch_use:
    GSTART
    ldr w9, [x22, #SR_FLAGS]
    ldr w10, [x22, #SR_RAID]
    tst w9, #SF_LOSS
    ccmp w10, #0, #4, ne
    b.eq 8f
    LIVES w9, x19
    cbz w9, 8f
    TARGETOF
    cmp x0, #0
    cset w0, eq
    LEAVE
8:  mov w0, #0
    LEAVE
Lch_start:
    ldr x9, [x0, #EN_SR]
    ldr w10, [x9, #SR_FLAGS]
    orr w10, w10, #SF_CELEB
    str w10, [x9, #SR_FLAGS]
    mov w10, #HDF_CHEER
    b 1f
Lch_stop:
    ldr x9, [x0, #EN_SR]
    ldr w10, [x9, #SR_FLAGS]
    bic w10, w10, #SF_CELEB
    str w10, [x9, #SR_FLAGS]
    mov w10, #0
1:  ldr w11, [x9, #SR_KIND]             ; its arms: only a vindicator keeps the bit there
    cmp w11, #RK_VINDICATOR
    b.ne 2f
    ldr w11, [x0, #HD_FLAGS]
    bic w11, w11, #HDF_CHEER
    orr w11, w11, w10
    str w11, [x0, #HD_FLAGS]
2:  ret
Lch_tick:
    GSTART
    NEXTINT 50                          ; reducedTickDelay(100)
    cbnz w0, 1f
    ldr w9, [x22, #SR_KIND]
    add x10, x28, #RG_SCHEER
    ldr w1, [x10, w9, uxtw #2]
    bl rd_voice
1:  ldr x9, [x20, #AI_FLAGS]
    tst w9, #AIF_SEATED
    b.ne 9f
    NEXTINT 25
    cbnz w0, 9f
    mov x0, x19
    bl _ai_jump
9:  LEAVE
; rd_voice(w1 sound), x19: a mob's own voice
rd_voice:
    tbnz w1, #31, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    mov x0, x19
    bl _ent_voice_pitch
    fmov s4, s0
    fmov s3, #1.0
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr w1, [sp, #16]
    ldr x0, [x19, #EN_LEVEL]
    ldp x29, x30, [sp], #32
    b _lvl_sound
1:  ret

; ---------------------------------------------------------------- HoldGroundAttackGoal
GOALDEF _gl_rdr_hold, GF_MOVE | GF_LOOK | GF_EVERY, Lhg_use, 0, Lhg_start, Lhg_stop, Lhg_tick
Lhg_use:
    GSTART
    ldr w9, [x22, #SR_RAID]
    cbnz w9, 8f
    ldr w9, [x22, #SR_FLAGS]
    tst w9, #SF_PATROL
    b.eq 8f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_AGGRESSIVE
    b.ne 8f
    ldr x9, [x20, #AI_HURTBY]
    cmp x9, #1
    b.eq 8f
    TARGETOF
    cmp x0, #0
    cset w0, ne
    LEAVE
8:  mov w0, #0
    LEAVE
Lhg_start:
    GSTART 16
    mov x0, x19
    bl _nav_stop
    mov w9, #0
    b hg_shout
Lhg_stop:
    GSTART 16
    mov w9, #1
hg_shout:                               ; w9 1: they and it attack
    str w9, [sp, #8]
    TARGETOF
    cbz x0, 9f
    str x0, [sp]
    fmov d0, #8.0
    ADR x1, hg_tell
    mov x2, sp
    mov w3, #0
    bl others
    ldr w9, [sp, #8]
    cbz w9, 9f
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_AGGRESSIVE
    str w9, [x19, #EN_FLAGS]
9:  LEAVE
; hg_tell(SR*, {who, u32 aggressive}), x19: within 8 blocks of it
hg_tell:
    ldr x0, [x0, #SR_EN]
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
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
    mov x9, #0x4050000000000000         ; 64.0
    fmov d1, x9
    fcmp d0, d1
    b.hi 1f
    ldr w9, [x1, #8]
    cbz w9, 2f
    ldr w9, [x0, #EN_FLAGS]
    orr w9, w9, #EF2_AGGRESSIVE
    str w9, [x0, #EN_FLAGS]
2:  ldr x1, [x1]
    b _ai_set_target
1:  ret
Lhg_tick:
    GSTART TI_SIZE
    TARGETOF
    cbz x0, 9f
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    ldp d0, d1, [sp, #TI_POS]
    ldr d2, [sp, #TI_POS+16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fmul d3, d3, d3
    fmul d4, d4, d4
    fmul d5, d5, d5
    fadd d3, d3, d4
    fadd d3, d3, d5
    LITD d4, c100
    fcmp d3, d4
    b.le 1f
    ldr d1, [sp, #TI_EYEY]
    mov x0, x19
    bl _ai_look_at
    NEXTINT 50
    cbnz w0, 9f
    ldr w9, [x22, #SR_KIND]
    add x10, x28, #RG_SAMB
    ldr w1, [x10, w9, uxtw #2]
    bl rd_voice
    b 9f
1:  ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_AGGRESSIVE
    str w9, [x19, #EN_FLAGS]
9:  LEAVE
.section __TEXT,__const
.p2align 3
c100:   .double 100.0
.text

; ---------------------------------------------------------------- the vindicator's doors: aicore.s's goals, in a raid only
GOALDEF _gl_rdr_break, GF_MOVE | GF_EVERY, Lbk_use, Lbk_cont, Lbk_start, 0, Lbk_tick
GOALDEF _gl_rdr_open, GF_EVERY, Lop_use, Lop_cont, Lop_start, Lop_stop
.macro INRAID out                       ; x0 EN*: to \out unless hasActiveRaid
    ldr x9, [x0, #EN_SR]
    ldr w9, [x9, #SR_FLAGS]
    tst w9, #SF_ACTIVE
    b.eq \out
.endm
no: mov w0, #0
    ret
Lbk_use:
    INRAID no
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp x2, x3, [sp, #32]
    add x0, x0, #EN_RNG
    mov w1, #5                          ; reducedTickDelay(10)
    bl _lr_bound
    mov w9, w0
    ldp x0, x1, [sp, #16]
    ldp x2, x3, [sp, #32]
    ldp x29, x30, [sp], #48
    cbnz w9, no
    ASIN _gl_break_door, GL_USE
Lbk_cont:
    INRAID no
    ASIN _gl_break_door, GL_CONT
Lbk_start:
    str wzr, [x0, #EN_NOACTION]
    ASIN _gl_break_door, GL_START
Lbk_tick:
    ASIN _gl_break_door, GL_TICK
Lop_use:
    INRAID no
    ASIN _gl_open_door, GL_USE
Lop_cont:
    ASIN _gl_open_door, GL_CONT
Lop_start:
    ASIN _gl_open_door, GL_START
Lop_stop:
    ASIN _gl_open_door, GL_STOP
; DOOR_BREAKING_PREDICATE of the vindicator: normal and hard
door_hard:
    ldr x0, [x0, #EN_LEVEL]
    ldr w0, [x0, #LVL_DIFFICULTY]
    cmp w0, #2
    cset w0, hs
    ret

; ================================================================ the wrappers around a raider's own behaviour
; fn_of(EN* x0, offset) -> x9 the function that was there, 0 none. Keeps x0-x2 and s0. Leaf
.macro FNOF off
    KINDOF w9, x0
    ADR x10, rg+RG_FN
    add x9, x9, x9, lsl #1
    add x10, x10, x9, lsl #3
    ldr x9, [x10, #\off]
.endm
rd_tick_fn:
    RENTER
    mov x19, x0
    bl sr_of
    mov x20, x0
    cbz x0, 5f
    bl sr_goals
    ldr w9, [x20, #SR_KIND]             ; Vindicator.customServerAiStep: its paths go through doors during a raid
    cmp w9, #RK_VINDICATOR
    b.ne 1f
    ldr x10, [x19, #EN_AI]
    cbz x10, 1f
    ldr w9, [x20, #SR_FLAGS]
    ldr w11, [x10, #AI_NAVF]
    bic w12, w11, #SPF_OPENDOORS
    orr w11, w11, #SPF_OPENDOORS
    tst w9, #SF_RAIDED
    csel w11, w11, w12, ne
    str w11, [x10, #AI_NAVF]
1:  mov w21, #0                         ; keeps_alive: for this tick it does not despawn
    ldr w10, [x19, #EN_FLAGS]
    tbz w10, #0, 5f
    ldr w9, [x20, #SR_HEAL]             ; Witch.aiStep: decrementCooldown
    sub w9, w9, #1
    str w9, [x20, #SR_HEAL]
    tst w10, #EF2_PERSIST
    b.ne 4f
    ldr w9, [x20, #SR_RAID]
    cbnz w9, 3f
    ldr w9, [x20, #SR_FLAGS]
    tst w9, #SF_PATROL
    b.eq 4f
    ADR x9, _ai_player
    ldp d0, d1, [x9, #PV_POS]
    ldr d2, [x9, #PV_POS+16]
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
    mov x9, #0x40d0000000000000         ; 16384.0
    fmov d1, x9
    fcmp d0, d1
    b.hi 4f
3:  orr w10, w10, #EF2_PERSIST
    str w10, [x19, #EN_FLAGS]
    mov w21, #1
4:  mov x0, x19                         ; Raider.updateNoActionTime: 2 more, not only in bright light
    bl _hostile_brightness
    fmov s1, #0.5
    fcmp s0, s1
    b.gt 5f
    ldr w9, [x19, #EN_NOACTION]
    add w9, w9, #2
    str w9, [x19, #EN_NOACTION]
5:  mov x0, x19
    FNOF 0
    cbz x9, 6f
    blr x9
    b 7f
6:  mov w1, #0
    bl _ent_living_tick
7:  cbz x20, 9f
    cbz w21, 8f
    ldr w9, [x19, #EN_FLAGS]
    bic w9, w9, #EF2_PERSIST
    str w9, [x19, #EN_FLAGS]
8:  mov x0, x20                         ; its first tick made the AI
    bl sr_goals
9:  LEAVE

; _rdr_keeps(EN*, d3 squared distance to the player) -> w9: 1 a raider in a raid (requiresCustomPersistence), 2 a patrol
; within 128 blocks (removeWhenFarAway is false), 0 neither. For spawn.s, between the ticks. Changes x9, x10 and d4 only
FN _rdr_keeps
    ldr w9, [x0, #EN_TYPE]
    cmp w9, #512
    b.hs 8f
    adrp x10, rd_kind@PAGE
    add x10, x10, rd_kind@PAGEOFF
    ldrb w9, [x10, x9]
    cbz w9, 8f
    ldr x10, [x0, #EN_SR]
    cbz x10, 8f
    ldr w9, [x10, #SR_RAID]
    cbz w9, 1f
    mov w9, #1
    ret
1:  ldr w9, [x10, #SR_FLAGS]
    tst w9, #SF_PATROL
    b.eq 8f
    mov x9, #0x40d0000000000000         ; 16384.0
    fmov d4, x9
    fcmp d3, d4
    mov w9, #2
    csel w9, w9, wzr, ls
    ret
8:  mov w9, #0
    ret

; Raider.hurtServer: the bar shows the health before this hit
rd_hurt_fn:
    ldr x11, [x0, #EN_SR]
    cbz x11, 1f
    ldr w9, [x11, #SR_RAID]
    cbz w9, 1f
    ldr w9, [x11, #SR_FLAGS]
    tst w9, #SF_ACTIVE
    b.eq 1f
    ADR x10, rg
    ldr x9, [x10, #RG_HSEQ]
    add x9, x9, #1
    str x9, [x10, #RG_HSEQ]
    str x9, [x11, #SR_HURT]
    ldr w9, [x0, #EN_HEALTH]
    str w9, [x11, #SR_PRE]
1:  FNOF 8
    cbz x9, 2f
    br x9
2:  b _ent_living_hurt

; Raider.die
rd_death_fn:
    RENTER 16
    mov x19, x0
    mov w20, w1
    mov x21, x2
    bl sr_have
    mov x22, x0
    cbz x0, 9f
    ldr w24, [x22, #SR_RAID]
    cbz w24, 9f
    add x0, x28, #RG_RR
    mov w1, w24
    bl _raid_get
    mov x23, x0
    cbz x0, 8f
    bl rd_flush
    ldr w9, [x22, #SR_FLAGS]
    tst w9, #SF_LEADER
    b.eq 1f
    mov x0, x23
    ldr w1, [x22, #SR_WAVE]
    bl _raid_drop_leader
1:  cmp x21, #1
    b.eq 2f
    b.lo 3f
    ldr w9, [x21, #EN_OWNER]            ; the player's arrow
    MOV32 w10, PLAYER_ID
    cmp w9, w10
    b.ne 3f
    bl _ent_projectile
    b.ne 3f
2:  mov x0, sp
    bl rd_uuid
    mov x0, x23
    mov x1, sp
    bl _raid_add_hero
3:  mov w0, w24
    mov x1, x22
    bl rd_living
    fmov s1, s0
    ldr s0, [x19, #EN_HEALTH]
    mov x0, x23
    mov w1, #0
    bl _raid_leave
    mov w9, #1
    str w9, [x28, #RG_RR+RR_DIRTY]
8:  str wzr, [x22, #SR_RAID]
9:  mov x0, x19
    mov w1, w20
    mov x2, x21
    FNOF 16
    cbz x9, 91f
    blr x9
91: LEAVE
; -> eq when x21 is a thing that was thrown or shot, not the player's tame animal: it has no AI. Leaf
_ent_projectile:
    ldr x9, [x21, #EN_AI]
    cmp x9, #0
    ret

; G_DEATHHOOK, before the loot: a captain that no raid knows has an ominous bottle (raider: is_captain, has_raid false)
rd_loot_fn:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp x2, x19, [sp, #32]
    KINDOF w9, x0
    sub w9, w9, #1
    cmp w9, #RK_WITCH-1
    b.hs 9f
    mov x19, x0
    bl sr_have
    cbz x0, 9f
    ldr w9, [x19, #HD_FLAGS]
    bic w9, w9, #HDF_LEADER
    str w9, [x19, #HD_FLAGS]
    ldr w9, [x0, #SR_RAID]
    cbnz w9, 9f
    ldr w9, [x0, #SR_FLAGS]
    tst w9, #SF_LEADER
    b.eq 9f
    mov x0, x19
    bl rd_wears
    cbz w0, 9f
    bl rd_near
    cbnz x0, 9f
    ldr w9, [x19, #HD_FLAGS]
    orr w9, w9, #HDF_LEADER
    str w9, [x19, #HD_FLAGS]
9:  ldp x0, x1, [sp, #16]
    ldp x2, x19, [sp, #32]
    ldp x29, x30, [sp], #48
    ADR x9, rg
    ldr x9, [x9, #RG_OLDDEATH]
    cbz x9, 1f
    br x9
1:  ret
; rd_near(x19 EN*) -> x0 RD* the raid it stands in
rd_near:
    BLOCKOF w, x19
    ADR x0, rg+RG_RR
    mov w1, w9
    mov w2, w10
    mov w3, w11
    b _raid_near

; _spawn_finalize_fn(EN*, LVL*, w2 reason, x3): natural spawns come through here
rd_final_fn:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    str w2, [sp, #24]
    ADR x9, rg
    ldr x9, [x9, #RG_OLDFIN]
    blr x9
    ldr x0, [sp, #16]
    KINDOF w9, x0
    cbz w9, 9f
    bl sr_of
    cbz x0, 9f
    ldr w9, [x0, #SR_KIND]
    ldr w10, [sp, #24]
    cmp w9, #RK_WITCH
    ccmp w10, #RSN_NATURAL, #0, eq
    b.ne 9f
    ldr w9, [x0, #SR_FLAGS]             ; the witches of the night keep out of raids
    bic w9, w9, #SF_CANJOIN
    str w9, [x0, #SR_FLAGS]
9:  ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- saved with the raider
.macro KEY name                         ; w0 type; x0 value in [sp]
    mov x0, sp
    mov x1, x20
    CSTR x2, "\name"
    bl _nbtr_get
.endm
.macro BOOL name, bit
    KEY "\name"
    cbz w0, 81f
    mov x0, sp
    bl _nbtr_int
    cbz x0, 81f
    orr w22, w22, #\bit
81:
.endm
.macro INT name, off
    KEY "\name"
    mov x9, #0
    cbz w0, 81f
    mov x0, sp
    bl _nbtr_int
    mov x9, x0
81: str w9, [x21, #\off]
.endm
; _rdr_en_read(EN*, const NV*), _rdr_en_write(EN*, NW*): PatrollingMonster and Raider
.globl _rdr_en_read, _rdr_en_write
_rdr_en_read:
    ENTER NV_SIZE
    mov x19, x0
    mov x20, x1
    bl sr_new
    cbz x0, 9f
    mov x21, x0
    ldr w22, [x21, #SR_FLAGS]
    mov w9, #SF_LEADER | SF_PATROL | SF_TARGET | SF_CANJOIN
    bic w22, w22, w9
    KEY "patrol_target"
    cmp w0, #TAG_INTS
    b.ne 1f
    ldr w9, [sp, #NV_COUNT]
    cmp w9, #3
    b.ne 1f
    ldr x9, [sp, #NV_PTR]
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    rev w10, w10
    rev w11, w11
    rev w12, w12
    stp w10, w11, [x21, #SR_TARGET]
    str w12, [x21, #SR_TARGET+8]
    orr w22, w22, #SF_TARGET
1:  BOOL "PatrolLeader", SF_LEADER
    BOOL "Patrolling", SF_PATROL
    BOOL "CanJoinRaid", SF_CANJOIN
    INT "Wave", SR_WAVE
    INT "RaidId", SR_RAID
    bic w22, w22, #SF_REG
    str w22, [x21, #SR_FLAGS]
9:  LEAVE
_rdr_en_write:
    ENTER
    mov x19, x0
    mov x20, x1
    bl sr_of
    cbz x0, 9f
    mov x21, x0
    ldr w22, [x21, #SR_FLAGS]
    tst w22, #SF_TARGET
    b.eq 1f
    mov x0, x20
    CSTR x1, "patrol_target"
    add x2, x21, #SR_TARGET
    mov w3, #3
    bl _nbtw_ints
    b 2f
1:  mov x0, x19
    CSTR x1, "patrol_target"
    bl _entsave_untag
2:  mov x0, x20
    CSTR x1, "PatrolLeader"
    and w2, w22, #SF_LEADER
    bl _nbtw_byte
    mov x0, x20
    CSTR x1, "Patrolling"
    ubfx w2, w22, #1, #1
    bl _nbtw_byte
    mov x0, x20
    CSTR x1, "Wave"
    ldrsw x2, [x21, #SR_WAVE]
    bl _nbtw_int
    mov x0, x20
    CSTR x1, "CanJoinRaid"
    ubfx w2, w22, #3, #1
    bl _nbtw_byte
    ldrsw x2, [x21, #SR_RAID]
    cbz w2, 3f
    mov x0, x20
    CSTR x1, "RaidId"
    bl _nbtw_int
    b 9f
3:  mov x0, x19
    CSTR x1, "RaidId"
    bl _entsave_untag
9:  LEAVE
rd_read_fn:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl _hostile_nbt_read
    ldr x9, [sp, #16]
    KINDOF w10, x9
    cmp w10, #RK_PILLAGER               ; Pillager.readAdditionalSaveData: setCanPickUpLoot(true)
    b.ne 1f
    ldr x9, [sp, #16]
    ldr w10, [x9, #HD_FLAGS]
    orr w10, w10, #16
    str w10, [x9, #HD_FLAGS]
1:  ldp x0, x1, [sp, #16]
    ldp x29, x30, [sp], #32
    b _rdr_en_read
rd_xread_fn:                            ; those of illager.s
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl _ill_nbt_read
    ldp x0, x1, [sp, #16]
    ldp x29, x30, [sp], #32
    b _rdr_en_read
rd_xwrite_fn:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl _ill_nbt_write
    ldp x0, x1, [sp, #16]
    ldp x29, x30, [sp], #32
    b _rdr_en_write
rd_write_fn:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl _hostile_nbt_write
    ldp x0, x1, [sp, #16]
    ldp x29, x30, [sp], #32
    b _rdr_en_write

; ================================================================ a raid's members
; rd_living(w0 raid, x1 SR* to leave out or 0) -> s0 getHealthOfLivingRaiders, w0 how many. x28. Leaf
rd_living:
    ldr x9, [x28, #RG_LIST]
    ldr w10, [x28, #RG_N]
    movi d0, #0
    mov w14, #0
1:  cbz w10, 9f
    sub w10, w10, #1
    ldr x11, [x9], #8
    cmp x11, x1
    b.eq 1b
    ldr w12, [x11, #SR_RAID]
    cmp w12, w0
    b.ne 1b
    ldr x12, [x11, #SR_EN]
    LIVES w13, x12
    cbz w13, 1b
    ldr s1, [x12, #EN_HEALTH]
    fadd s0, s0, s1
    add w14, w14, #1
    b 1b
9:  mov w0, w14
    ret

; rx_of(w0 raid) -> x0 RX*, made when it is new. x28
rx_of:
    ldr x9, [x28, #RG_RX]
1:  cbz x9, 2f
    ldr w10, [x9, #RX_ID]
    cmp w10, w0
    b.eq 3f
    ldr x9, [x9]
    b 1b
3:  mov x0, x9
    ret
2:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    mov x0, #1
    mov x1, #RX_SIZE
    bl _calloc
    cbz x0, 4f
    ldr w9, [sp, #16]
    ldr x10, [x28, #RG_RX]
    str x10, [x0]
    str w9, [x0, #RX_ID]
    str x0, [x28, #RG_RX]
4:  ldp x29, x30, [sp], #32
    ret
; rx_sweep(w0 1 = all): those of raids that are over and forgotten
rx_sweep:
    RENTER
    mov w19, w0
    add x20, x28, #RG_RX
1:  ldr x21, [x20]
    cbz x21, 9f
    cbnz w19, 2f
    add x0, x28, #RG_RR
    ldr w1, [x21, #RX_ID]
    bl _raid_get
    cbz x0, 2f
    mov x20, x21
    b 1b
2:  ldr x9, [x21]
    str x9, [x20]
    ldr x0, [x21, #RX_BEDS]
    bl _free
    mov x0, x21
    bl _free
    b 1b
9:  LEAVE

; rd_flush(RD*): the bar's last wish of the raider that was hurt last
rd_flush:
    RENTER
    mov x19, x0
    ldr w20, [x19, #RD_ID]
    mov w0, w20
    bl rx_of
    cbz x0, 9f
    mov x21, x0
    ldr x22, [x21, #RX_SEEN]
    mov x23, #0
    ldr x9, [x28, #RG_LIST]
    ldr w10, [x28, #RG_N]
1:  cbz w10, 2f
    sub w10, w10, #1
    ldr x11, [x9], #8
    ldr w12, [x11, #SR_RAID]
    cmp w12, w20
    b.ne 1b
    ldr x12, [x11, #SR_HURT]
    cmp x12, x22
    b.ls 1b
    ldr x13, [x11, #SR_EN]
    LIVES w14, x13
    cbz w14, 1b
    mov x22, x12
    mov x23, x11
    b 1b
2:  cbz x23, 9f
    str x22, [x21, #RX_SEEN]
    mov w0, w20
    mov x1, x23
    bl rd_living
    ldr s1, [x23, #SR_PRE]
    fadd s1, s0, s1
    movi d0, #0
    mov x0, x19
    mov w1, #0
    bl _raid_join
9:  LEAVE

; ================================================================ the level as the rules see it (RL)
rl_chunk:                               ; (LVL*, w1 x, w2 z)
    b _lvl_loaded
rl_chunks:                              ; (LVL*, w1 x0, w2 z0, w3 x1, w4 z1)
    ENTER
    mov x19, x0
    asr w20, w1, #4
    asr w21, w2, #4
    asr w22, w3, #4
    asr w23, w4, #4
1:  mov w24, w21
2:  mov x0, x19
    mov w1, w20
    mov w2, w24
    bl _lvl_chunk
    cbz x0, 9f
    add w24, w24, #1
    cmp w24, w23
    b.le 2b
    add w20, w20, #1
    cmp w20, w22
    b.le 1b
    mov w0, #1
9:  LEAVE
rl_ticking:                             ; (LVL*, w1 x, w2 y, w3 z): our entities tick wherever the ground is loaded
    mov w2, w3
    b _lvl_loaded
rl_ravager:                             ; (LVL*, w1 x, w2 y, w3 z)
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov x1, #0
    mov w2, #0
    bl _spawn_setup
    ADR x9, rg
    ldr w0, [x9, #RG_TYPE+4*RK_RAVAGER]
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _spawn_place_ok
    cbnz w0, 9f
    mov x0, x19                         ; on snow, in the air
    mov w1, w20
    sub w2, w21, #1
    mov w3, w22
    bl _lvl_get
    bl _st_rec
    ldrh w23, [x0, #ST_BLOCK]
    CSTR x0, "minecraft:snow"
    bl _blk_find
    cmp w0, w23
    mov w0, #0
    b.ne 9f
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _lvl_get
    mov w23, w0
    bl _spawn_state_table
    ldr x0, [x0, w23, uxtw #3]
    ubfx w0, w0, #SB_AIR, #1
9:  LEAVE
rl_members:                             ; (LVL*, w1 raid, x2 RI*, w3 cap) -> n
    ADR x9, rg
    ldr w10, [x9, #RG_N]
    ldr x9, [x9, #RG_LIST]
    mov w0, #0
1:  cbz w10, 9f
    cmp w0, w3
    b.hs 9f
    sub w10, w10, #1
    ldr x11, [x9], #8
    ldr w12, [x11, #SR_RAID]
    cmp w12, w1
    b.ne 1b
    ldr x12, [x11, #SR_EN]
    LIVES w13, x12
    cbz w13, 1b
    ldr w13, [x12, #EN_ID]
    ldr w14, [x11, #SR_WAVE]
    stp w13, w14, [x2, #RI_ID]
    ldr s0, [x12, #EN_HEALTH]
    str s0, [x2, #RI_HEALTH]
    ldp d0, d1, [x12, #EN_POS]
    ldr d2, [x12, #EN_POS+16]
    fcvtms w13, d0
    fcvtms w14, d1
    fcvtms w15, d2
    stp w13, w14, [x2, #RI_POS]
    str w15, [x2, #RI_POS+8]
    ldr w13, [x12, #EN_AGE]
    ldr w14, [x12, #EN_NOACTION]
    stp w13, w14, [x2, #RI_AGE]
    ldr w13, [x11, #SR_OUTSIDE]
    ldr w15, [x11, #SR_FLAGS]
    mov w14, #RIF_INLEVEL
    tst w15, #SF_LEADER
    mov w16, #RIF_INLEVEL | RIF_LEADER
    csel w14, w16, w14, ne
    stp w13, w14, [x2, #RI_OUTSIDE]
    add x2, x2, #RI_SIZE
    add w0, w0, #1
    b 1b
9:  ret

; rd_uuid(i32 out[4]): the player's
rd_uuid:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _save_owner_ids
    ldr q0, [x0]
    rev32 v0.16b, v0.16b
    ldr x9, [sp, #16]
    str q0, [x9]
    ldp x29, x30, [sp], #32
    ret

; ================================================================ creating raiders
; _rdr_spawn(LVL*, w1 RK_*, d0-d2, w2 1 = leader, w3 RSN_*) -> EN* or 0: create and finalizeSpawn (spawn_event_mob)
FN _rdr_spawn
    RENTER
    mov x20, x0
    mov w21, w1
    mov w22, w2
    mov w23, w3
    add x9, x28, #RG_TYPE
    ldr w1, [x9, w21, uxtw #2]
    tbnz w1, #31, 8f
    bl _ent_spawn
    cbz x0, 9f
    mov x19, x0
    bl sr_new
    cbz x0, 8f
    mov x24, x0
    mov w9, #SF_CANJOIN
    cbz w22, 1f
    mov w9, #SF_CANJOIN | SF_LEADER | SF_PATROL
1:  str w9, [x24, #SR_FLAGS]
    cbz w22, 2f
    cmp w23, #RSN_PATROL
    b.ne 2f
    mov x0, x19                         ; before it is placed: around the origin
    mov x1, x24
    mov w2, #0
    mov w3, #0
    mov w4, #0
    bl rd_find_target
2:  mov x0, x19
    mov x1, x20
    mov w2, w23
    mov x3, #0
    bl _spawn_finalize_any
    ldr w9, [x24, #SR_FLAGS]
    cmp w23, #RSN_PATROL
    b.ne 3f
    orr w9, w9, #SF_PATROL
    str w9, [x24, #SR_FLAGS]
3:  tst w9, #SF_LEADER
    b.eq 4f
    mov x0, x19
    bl rd_wear
4:  mov x0, x24
    bl sr_goals
    mov x0, x19
    b 9f
8:  mov x0, #0
9:  LEAVE

; one(x19 LVL*, x20 RD*, w0 RT_*, w1 1 = leader, d8-d10 place, w21 wave, s11 odds) -> x0 EN* or 0: spawn_raider
.section __TEXT,__const
rt_kind: .byte RK_VINDICATOR, RK_EVOKER, RK_PILLAGER, RK_WITCH, RK_RAVAGER
.text
.p2align 2
one:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x22, x23, [sp, #16]
    stp x24, x25, [sp, #32]
    str w1, [sp, #48]
    ADR x9, rt_kind
    ldrb w22, [x9, w0, uxtw]
    mov w2, w1
    mov w1, w22
    mov x0, x19
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    mov w3, #RSN_EVENT
    bl _rdr_spawn
    mov x23, x0
    cbz x0, 9f
    bl sr_have
    ldr w9, [x20, #RD_ID]
    str w9, [x0, #SR_RAID]
    str w21, [x0, #SR_WAVE]
    str wzr, [x0, #SR_OUTSIDE]
    ldr w9, [x0, #SR_FLAGS]
    mov w10, #SF_ACTIVE | SF_CANJOIN | SF_REG
    orr w9, w9, w10
    str w9, [x0, #SR_FLAGS]
    ldr w9, [x23, #EN_FLAGS]
    orr w9, w9, #EF2_GROUND
    str w9, [x23, #EN_FLAGS]
    add x0, x23, #EN_RNG                ; applyRaidBuffs
    bl _lr_float
    fcmp s0, s11
    cset w24, ls
    cmp w22, #RK_PILLAGER
    b.eq 1f
    cmp w22, #RK_VINDICATOR
    b.ne 8f
    mov w2, #0                          ; always a new axe
    cbz w24, 2f
    cmp w21, #5
    mov w2, #ME_AXE
    mov w9, #ME_AXE5
    csel w2, w9, w2, gt
2:  ldr w1, [x28, #RG_IAXE]
    b 3f
1:  cbz w24, 8f
    cmp w21, #3
    b.le 8f
    cmp w21, #5
    mov w2, #ME_WAVE3
    mov w9, #ME_WAVE5
    csel w2, w9, w2, gt
    ldr w1, [x28, #RG_IBOW]
3:  mov w25, w2
    add x0, x23, #EN_EQUIP
    mov w2, #1
    bl _item_set
    cbz w25, 8f
    mov x0, x19
    fcvtms w1, d8
    fcvtms w2, d9
    fcvtms w3, d10
    bl _spawn_difficulty
    bl _spawn_special
    add x0, x23, #EN_EQUIP
    add x1, x23, #EN_RNG
    mov w2, w25
    bl _mobench
8:  ldr w9, [sp, #48]
    cbz w9, 9f
    mov x0, x20
    mov w1, w21
    ldr w2, [x23, #EN_ID]
    bl _raid_set_leader
9:  mov x0, x23
    ldp x22, x23, [sp, #16]
    ldp x24, x25, [sp, #32]
    ldp x29, x30, [sp], #64
    ret

; ================================================================ what the rules asked for
; rd_apply(LVL*, const PL*, w2 how many)
rd_apply:
    RENTER 48
    mov x19, x0
    mov x27, x1
    mov w26, w2
    mov w25, #0
1:  cmp w25, w26
    b.hs 99f
    ldr x9, [x28, #RG_RR+RR_ACTS]
    ubfiz x10, x25, #5, #32
    add x24, x9, x10
    add w25, w25, #1
    add x0, x28, #RG_RR
    ldr w1, [x24, #AC_RAID]
    bl _raid_get
    mov x20, x0
    ldr w9, [x24, #AC_KIND]
    cmp w9, #ACK_SPAWN
    b.eq 10f
    cmp w9, #ACK_HORN
    b.eq 20f
    cmp w9, #ACK_VICTORY
    b.eq 30f
    cmp w9, #ACK_REMOVE
    b.eq 40f
    cmp w9, #ACK_OUTSIDE
    b.eq 40f
    b 1b
10: cbz x20, 1b
    ldp w9, w10, [x24, #AC_A]
    ldr w11, [x24, #AC_C]
    fmov d3, #0.5
    fmov d4, #1.0
    scvtf d8, w9
    fadd d8, d8, d3
    scvtf d9, w10
    fadd d9, d9, d4
    scvtf d10, w11
    fadd d10, d10, d3
    ldr w21, [x24, #AC_D]
    mov x0, x20
    bl _raid_odds
    fmov s11, s0
    ldr w22, [x24, #AC_SEED]
11: cbz w22, 1b
    sub w22, w22, #1
    add x24, x24, #AC_SIZE
    add w25, w25, #1
    ldp w0, w1, [x24, #AC_A]
    bl one
    mov x23, x0
    ldr w0, [x24, #AC_C]
    tbnz w0, #31, 11b
    cbz x23, 11b
    mov w1, #0
    bl one
    cbz x0, 11b
    mov x1, x23
    bl rd_mount
    b 11b
20: ldp w9, w10, [x24, #AC_A]           ; the horn, 13 blocks from the player towards the wave
    ldr w11, [x24, #AC_C]
    scvtf d0, w9
    scvtf d1, w11
    fmov d2, #0.5
    fadd d0, d0, d2
    fadd d1, d1, d2
    mov w2, #0
    cbz x20, 21f
    ldr w2, [x20, #RD_NPLAY]
    cmp w2, #0
    cset w2, ne
21: mov x0, sp
    mov x1, x27
    bl _raid_horn
    cbz w0, 1b
    ldr w1, [x28, #RG_SHORN]
    tbnz w1, #31, 1b
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    mov w9, #0x42800000                 ; 64.0
    fmov s3, w9
    fmov s4, #1.0
    mov x0, x19
    bl _lvl_sound
    b 1b
30: cbz x20, 1b
    ldr w9, [x27, #PL_MODE]
    cmp w9, #GM_SPECTATOR
    b.eq 1b
    ADR x9, _sv_dead
    ldr w9, [x9]
    cbnz w9, 1b
    mov x0, sp
    bl rd_uuid
    ldr x9, [x20, #RD_HEROES]
    ldr w10, [x20, #RD_NHERO]
    ldp x11, x12, [sp]
31: cbz w10, 1b
    sub w10, w10, #1
    ldp x13, x14, [x9], #16
    cmp x13, x11
    ccmp x14, x12, #0, eq
    b.ne 31b
    ldr w0, [x28, #RG_XHERO]
    ldr w1, [x24, #AC_A]
    MOV32 w2, 48000
    mov w3, #4                          ; no particles, but in the list
    bl rd_give
    mov w0, #STC_RAID_WIN
    mov w1, #1
    bl _stat_custom
    mov w0, #50                         ; TR_HERO_OF_THE_VILLAGE, inc/advance.inc
    bl _adv_player
    b 1b
40: ldr w0, [x24, #AC_A]
    bl _ent_by_id
    cbz x0, 1b
    bl sr_have
    cbz x0, 1b
    ldr w9, [x24, #AC_KIND]
    cmp w9, #ACK_OUTSIDE
    b.eq 41f
    str wzr, [x0, #SR_RAID]
    ldr w9, [x0, #SR_FLAGS]
    bic w9, w9, #SF_ACTIVE
    str w9, [x0, #SR_FLAGS]
    b 1b
41: ldr w9, [x24, #AC_B]
    str w9, [x0, #SR_OUTSIDE]
    b 1b
99: LEAVE
; rd_mount(EN* rider, EN* ravager)
rd_mount:
    mov x9, x0
    ldr w0, [x1, #EN_ID]
    ldr w1, [x9, #EN_ID]
    b _veh_link

; rd_give(w0 effect, w1 amplifier, w2 ticks, w3 EI flags) to the player
rd_give:
    tbnz w0, #31, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    stp w2, w3, [sp, #24]
    ADR x0, _sv_vit
    add x1, sp, #16
    bl _vit_effect_add
    ldp x29, x30, [sp], #32
1:  ret

; ================================================================ beds
; is_heads(): the bitmap of the head halves of all beds
is_heads:
    RENTER
    mov w0, #0
    CSTR x1, "minecraft:beds"
    bl _tag_find
    mov w19, w0
    bl _spawn_state_table
    mov w20, w1                         ; states
    mov w9, #HEADS*8
    cmp w20, w9
    csel w20, w20, w9, lo
    mov w21, #0
    ADR x22, rd_heads
1:  cmp w21, w20
    b.hs 9f
    mov w0, w21
    bl _st_rec
    ldrh w1, [x0, #ST_BLOCK]
    mov w0, w19
    bl _tag_has
    cbz w0, 2f
    mov w0, w21
    CSTR x1, "part"
    bl _st_get_str
    cbz x0, 2f
    CSTR x1, "head"
    bl _strcmp
    cbnz w0, 2f
    lsr w9, w21, #3
    and w10, w21, #7
    mov w11, #1
    lsl w11, w11, w10
    ldrb w10, [x22, w9, uxtw]
    orr w10, w10, w11
    strb w10, [x22, w9, uxtw]
2:  add w21, w21, #1
    b 1b
9:  mov w9, #1
    str w9, [x28, #RG_NHEADS]
    LEAVE

; rx_beds(LVL*, RD*, RX*): the bed heads within 64 blocks (32 up and down) of the centre, by y, z, x. raid_homes
.set RB_MAX, 1024
.set RB_SIZE, RB_MAX*4
rx_beds:
    RENTER RB_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x2
    ldr w9, [x28, #RG_NHEADS]
    cbnz w9, 1f
    bl is_heads
1:  mov w27, #0                         ; found
    ldp w9, w22, [x20, #RD_CENTER]
    ldr w10, [x20, #RD_CENTER+8]
    sub w23, w9, #64                    ; corner
    sub w24, w10, #64
    sub w22, w22, #32
    asr w25, w23, #4
2:  add w9, w23, #128
    cmp w25, w9, asr #4
    b.gt 7f
    asr w26, w24, #4
3:  add w9, w24, #128
    cmp w26, w9, asr #4
    b.gt 6f
    mov x0, x19
    mov w1, w25
    mov w2, w26
    bl _lvl_chunk
    cbz x0, 5f
    ldr w9, [x19, #LVL_DMINY]           ; the levels it has of those asked for
    cmp w9, w22
    csel w9, w9, w22, gt
    ldr w10, [x0, #CH_MAXY]
    add w11, w22, #64
    cmp w10, w11
    csel w10, w10, w11, lt
    ldr w11, [x19, #LVL_MINY]
    add x12, x0, #CH_BLOCKS
    sub w13, w9, w11
    sbfiz x13, x13, #9, #32
    add x12, x12, x13                   ; the cells of level w9
    ADR x17, rd_heads
4:  cmp w9, w10
    b.gt 5f
    mov w13, #0
41: ldrh w14, [x12], #2
    lsr w15, w14, #3
    ldrb w15, [x17, w15, uxtw]
    cbz w15, 42f
    and w14, w14, #7
    lsr w15, w15, w14
    tbz w15, #0, 42f
    and w14, w13, #15                   ; x and z against the corner
    add w14, w14, w25, lsl #4
    sub w14, w14, w23
    lsr w15, w13, #4
    add w15, w15, w26, lsl #4
    sub w15, w15, w24
    mov w16, #128
    cmp w14, w16
    ccmp w15, w16, #2, ls
    b.hi 42f
    cmp w27, #RB_MAX
    b.hs 42f
    sub w16, w9, w22
    orr w14, w14, w15, lsl #8
    orr w14, w14, w16, lsl #16
    str w14, [sp, w27, uxtw #2]
    add w27, w27, #1
42: add w13, w13, #1
    cmp w13, #256
    b.lo 41b
    add w9, w9, #1
    b 4b
5:  add w26, w26, #1
    b 3b
6:  add w25, w25, #1
    b 2b
7:  mov w9, #1                          ; in the order of the block search
71: cmp w9, w27
    b.hs 73f
    ldr w10, [sp, w9, uxtw #2]
    mov w11, w9
72: cbz w11, 74f
    sub w12, w11, #1
    ldr w13, [sp, w12, uxtw #2]
    cmp w13, w10
    b.ls 74f
    str w13, [sp, w11, uxtw #2]
    mov w11, w12
    b 72b
74: str w10, [sp, w11, uxtw #2]
    add w9, w9, #1
    b 71b
73: str wzr, [x21, #RX_N]
    ldr x0, [x21, #RX_BEDS]
    mov w9, #12
    umull x1, w27, w9
    add x1, x1, #12
    bl _realloc
    cbz x0, 9f
    str x0, [x21, #RX_BEDS]
    str w27, [x21, #RX_N]
    mov w9, #0
75: cmp w9, w27
    b.hs 9f
    ldr w10, [sp, w9, uxtw #2]
    and w11, w10, #255
    ubfx w12, w10, #8, #8
    lsr w10, w10, #16
    add w11, w11, w23
    add w10, w10, w22
    add w12, w12, w24
    stp w11, w10, [x0], #8
    str w12, [x0], #4
    add w9, w9, #1
    b 75b
9:  LEAVE

; ================================================================ raiders and their raid, every tick: sync_raiders
; An ominous banner on the ground
.set BN_ID, 0
.set BN_POS, 8
.set BN_SIZE, 32
.set MAXBN, 16
.set SY_N, 0
.set SY_BN, 16
.set SY_SIZE, SY_BN+MAXBN*BN_SIZE
sy_banner:                              ; (EN*, SY*)
    ADR x9, rg
    ldr w10, [x9, #RG_ITEMT]
    ldr w11, [x0, #EN_TYPE]
    cmp w10, w11
    b.ne 1f
    ldr w10, [x0, #EN_STACK+SK_ITEM]
    ldr w11, [x9, #RG_IBANNER]
    cmp w10, w11
    b.ne 1f
    ldr w10, [x0, #EN_PICKUP]
    cbnz w10, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    add x0, x0, #EN_STACK
    ADR x1, rg+RG_BANNER
    bl _item_same
    mov w9, w0
    ldp x0, x1, [sp, #16]
    ldp x29, x30, [sp], #32
    cbz w9, 1f
    ldr w9, [x1]
    cmp w9, #MAXBN
    b.hs 1f
    add x10, x1, #SY_BN
    add x10, x10, x9, lsl #5
    add w9, w9, #1
    str w9, [x1]
    ldr w9, [x0, #EN_ID]
    str w9, [x10]
    ldp x11, x12, [x0, #EN_POS]
    ldr x13, [x0, #EN_POS+16]
    stp x11, x12, [x10, #BN_POS]
    str x13, [x10, #BN_POS+16]
1:  ret

; rd_led(w0 raid, w1 wave) -> w0 1: a living leader of that wave. x28. Leaf
rd_led:
    ldr x9, [x28, #RG_LIST]
    ldr w10, [x28, #RG_N]
1:  cbz w10, 8f
    sub w10, w10, #1
    ldr x11, [x9], #8
    ldr w12, [x11, #SR_RAID]
    ldr w13, [x11, #SR_WAVE]
    cmp w12, w0
    ccmp w13, w1, #0, eq
    b.ne 1b
    ldr w12, [x11, #SR_FLAGS]
    tst w12, #SF_LEADER
    b.eq 1b
    ldr x12, [x11, #SR_EN]
    LIVES w13, x12
    cbz w13, 1b
    mov w0, #1
    ret
8:  mov w0, #0
    ret

; rd_join(SR*, w1 raid): Raid.joinRaid of a raider that is in the world already
rd_join:
    RENTER
    mov x19, x0
    mov w20, w1
    ldr w9, [x19, #SR_RAID]
    cmp w9, w20
    b.eq 9f
    add x0, x28, #RG_RR
    bl _raid_get
    cbz x0, 9f
    mov x21, x0
    ldr w9, [x21, #RD_GROUPS]
    str w9, [x19, #SR_WAVE]
    str wzr, [x19, #SR_OUTSIDE]
    ldr w9, [x19, #SR_FLAGS]
    mov w10, #SF_CANJOIN | SF_REG
    orr w9, w9, w10
    str w9, [x19, #SR_FLAGS]
    str w20, [x19, #SR_RAID]
    mov w0, w20
    mov x1, #0
    bl rd_living
    fmov s1, s0
    ldr x9, [x19, #SR_EN]
    ldr s0, [x9, #EN_HEALTH]
    mov x0, x21
    mov w1, #1
    bl _raid_join
    mov w9, #1
    str w9, [x28, #RG_RR+RR_DIRTY]
9:  LEAVE

rd_sync:                                ; (LVL*)
    RENTER SY_SIZE
    mov x19, x0
    str wzr, [sp]
    ldr w9, [x28, #RG_RR+RR_N]
    cbz w9, 1f
    ADR x1, sy_banner
    mov x2, sp
    bl _ent_each
1:  mov w27, #0                         ; ---- joins are put off, as they count the living: SF_* cannot hold them
    mov w20, #0
2:  ldr w9, [x28, #RG_N]
    cmp w20, w9
    b.hs 50f
    ldr x9, [x28, #RG_LIST]
    ldr x21, [x9, w20, uxtw #3]
    add w20, w20, #1
    ldr x22, [x21, #SR_EN]
    ldr w23, [x21, #SR_FLAGS]
    mov w9, #SF_ACTIVE | SF_OVER | SF_LOSS | SF_RAIDED | SF_VILLAGE
    bic w23, w23, w9
    str xzr, [x21, #SR_HOMES]
    ldr w9, [x28, #RG_RR+RR_N]
    cbnz w9, 3f
    str wzr, [x21, #SR_RAID]            ; no raid anywhere: nothing else to know
    bic w23, w23, #SF_BANNER | SF_RECRUIT
    str w23, [x21, #SR_FLAGS]
    b 2b
3:  BLOCKOF w, x22
    mov w24, w9
    mov w25, w10
    mov w26, w11
    mov x0, x19
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _vil_sections
    cmp w0, #1
    mov w9, #SF_VILLAGE
    csel w9, w9, wzr, le
    orr w23, w23, w9
    add x0, x28, #RG_RR
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _raid_near
    mov x24, x0                         ; the raid here
    cbz x0, 4f
    orr w23, w23, #SF_RAIDED
4:  mov x25, #0
    ldr w1, [x21, #SR_RAID]
    cbz w1, 6f
    add x0, x28, #RG_RR
    bl _raid_get
    mov x25, x0                         ; its own
    cbnz x0, 5f
    str wzr, [x21, #SR_RAID]
    str wzr, [x21, #SR_OUTSIDE]
    b 6f
5:  ldr w9, [x25, #RD_ACTIVE]
    ldr w10, [x25, #RD_STATUS]
    mov w11, #SF_ACTIVE
    cmp w9, #0
    csel w11, w11, wzr, ne
    orr w23, w23, w11
    cmp w10, #RS_VICTORY
    ccmp w10, #RS_LOSS, #4, ne
    b.ne 51f
    orr w23, w23, #SF_OVER
    cmp w10, #RS_LOSS
    b.ne 51f
    orr w23, w23, #SF_LOSS
51: ldr x9, [x25, #RD_CENTER]
    ldr w10, [x25, #RD_CENTER+8]
    str x9, [x21, #SR_CENTER]
    str w10, [x21, #SR_CENTER+8]
    tst w23, #SF_OVER
    b.ne 7f
    ldr w9, [x25, #RD_STARTED]
    tst w23, #SF_ACTIVE
    ccmp w9, #0, #4, ne
    b.eq 7f
    ldr w0, [x25, #RD_ID]
    bl rx_of
    cbz x0, 7f
    str x0, [x21, #SR_HOMES]
    b 7f
6:  bic w23, w23, #SF_BANNER
7:  LIVES w9, x22
    cbz w9, 49f
    ldr w9, [x21, #SR_RAID]
    cbz w9, 8f
    ldr x10, [x22, #EN_TARGET]          ; fighting a player or a golem it is not idle
    cbz x10, 9f
    cmp x10, #1
    b.eq 71f
    ldr w11, [x10, #EN_TYPE]
    ldr w12, [x28, #RG_GOLT]
    cmp w11, w12
    b.ne 9f
71: str wzr, [x22, #EN_NOACTION]
    b 9f
8:  tst w23, #SF_CANJOIN                ; Raider.aiStep: the raid it stands in
    b.eq 9f
    ldr x9, [x19, #LVL_TIME]
    mov x10, #20
    udiv x11, x9, x10
    msub x9, x11, x10, x9
    cbnz x9, 9f
    ldr w9, [x22, #EN_NOACTION]
    cmp w9, #2400
    b.gt 9f
    cbz x24, 9f
    mov w27, #1
    ldr w9, [x24, #RD_ID]
    neg w9, w9                          ; kept in SR_OUTSIDE, which means nothing without a raid
    str w9, [x21, #SR_OUTSIDE]
9:  bic w23, w23, #SF_BANNER
    tst w23, #SF_ACTIVE
    b.eq 49f
    ldr w9, [sp]
    cbz w9, 49f
    str w23, [x21, #SR_FLAGS]
    mov x0, x21
    mov x1, x25
    mov x2, sp
    bl sy_fetch
    ldr w23, [x21, #SR_FLAGS]
49: str w23, [x21, #SR_FLAGS]
    b 2b
50: ; recruitNearby and the joins, in that order of the list as Horizon queues them: joins first
    cbz w27, 60f
    mov w20, #0
52: ldr w9, [x28, #RG_N]
    cmp w20, w9
    b.hs 60f
    ldr x9, [x28, #RG_LIST]
    ldr x21, [x9, w20, uxtw #3]
    add w20, w20, #1
    ldr w9, [x21, #SR_RAID]
    cbnz w9, 52b
    ldr w1, [x21, #SR_OUTSIDE]
    tbz w1, #31, 52b
    neg w1, w1
    str wzr, [x21, #SR_OUTSIDE]
    mov x0, x21
    bl rd_join
    b 52b
60: mov w20, #0
61: ldr w9, [x28, #RG_N]
    cmp w20, w9
    b.hs 99f
    ldr x9, [x28, #RG_LIST]
    ldr x21, [x9, w20, uxtw #3]
    add w20, w20, #1
    ldr w23, [x21, #SR_FLAGS]
    tst w23, #SF_RECRUIT
    b.eq 61b
    bic w9, w23, #SF_RECRUIT
    str w9, [x21, #SR_FLAGS]
    tst w23, #SF_ACTIVE
    b.eq 61b
    ldr w25, [x21, #SR_RAID]
    cbz w25, 61b
    ldr x22, [x21, #SR_EN]
    mov w24, #0
62: ldr w9, [x28, #RG_N]
    cmp w24, w9
    b.hs 61b
    ldr x9, [x28, #RG_LIST]
    ldr x26, [x9, w24, uxtw #3]
    add w24, w24, #1
    ldr w9, [x26, #SR_FLAGS]
    mov w10, #SF_ACTIVE | SF_CANJOIN
    and w9, w9, w10
    cmp w9, #SF_CANJOIN
    b.ne 62b
    ldr x9, [x26, #SR_EN]
    LIVES w10, x9
    cbz w10, 62b
    ldr w10, [x9, #EN_NOACTION]
    cmp w10, #2400
    b.gt 62b
    fmov d3, #16.0
    ldp d0, d1, [x9, #EN_POS]
    ldr d2, [x9, #EN_POS+16]
    ldp d4, d5, [x22, #EN_POS]
    ldr d6, [x22, #EN_POS+16]
    fabd d0, d0, d4
    fabd d1, d1, d5
    fabd d2, d2, d6
    fcmp d0, d3
    fccmp d1, d3, #2, ls
    fccmp d2, d3, #2, ls
    b.hi 62b
    mov x0, x26
    mov w1, w25
    bl rd_join
    b 62b
99: LEAVE

; sy_fetch(SR*, RD* its raid, SY*): ObtainRaidLeaderBannerGoal: which banner, and picking it up
sy_fetch:
    RENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    ldr x22, [x19, #SR_EN]
    ldr w9, [x19, #SR_FLAGS]
    tst w9, #SF_OVER
    b.ne 9f
    ldr w9, [x19, #SR_KIND]
    cmp w9, #RK_WITCH
    b.hs 9f
    mov x0, x20
    ldr w1, [x19, #SR_WAVE]
    bl _raid_leader
    cbnz w0, 9f
    ldr w0, [x19, #SR_RAID]
    ldr w1, [x19, #SR_WAVE]
    bl rd_led
    cbnz w0, 9f
    mov x0, x22
    bl rd_wears
    cbnz w0, 9f
    ldr x9, [x22, #EN_AI]
    cbz x9, 9f
    ldr d8, [x9, #AI_FOLLOW]
    fmov d9, #8.0
    ldr x9, [x22, #EN_LEVEL]
    ldr x23, [x9, #LVL_TIME]
    mov x24, #0                         ; the nearest of all, the nearest that can be reached
    mov x25, #0
    ldr w26, [x21]
    add x27, x21, #SY_BN
1:  cbz w26, 5f
    sub w26, w26, #1
    mov x10, x27
    add x27, x27, #BN_SIZE
    ldr w11, [x10]
    cbz w11, 1b                         ; taken
    ldp d0, d1, [x10, #BN_POS]
    ldr d2, [x10, #BN_POS+16]
    ldp d3, d4, [x22, #EN_POS]
    ldr d5, [x22, #EN_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fabs d3, d0
    fabs d4, d1
    fabs d5, d2
    fcmp d3, d8
    fccmp d5, d8, #2, ls
    fccmp d4, d9, #2, ls
    b.hi 1b
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    cbz x24, 2f
    fcmp d0, d10
    b.ge 3f
2:  mov x24, x10
    fmov d10, d0
3:  add x12, x19, #SR_UNR
    ldr w13, [x19, #SR_NUNR]
4:  cbz w13, 41f
    sub w13, w13, #1
    ldp x14, x15, [x12], #16
    cmp w15, w11
    b.ne 4b
    cmp x23, x14
    b.lt 1b
    b 4b
41: cbz x25, 42f
    fcmp d0, d11
    b.ge 1b
42: mov x25, x10
    fmov d11, d0
    b 1b
5:  cbz x24, 9f
    LITD d1, c1414
    fcmp d10, d1
    b.mi 6f
    cbz x25, 9f
    ldr w9, [x25]
    str w9, [x19, #SR_BITEM]
    ldp x10, x11, [x25, #BN_POS]
    ldr x12, [x25, #BN_POS+16]
    stp x10, x11, [x19, #SR_BAT]
    str x12, [x19, #SR_BAT+16]
    ldr w9, [x19, #SR_FLAGS]
    orr w9, w9, #SF_BANNER
    str w9, [x19, #SR_FLAGS]
    b 9f
6:  ldr w0, [x24]                       ; it is there: the new captain
    str wzr, [x24]
    bl _ent_by_id
    cbz x0, 9f
    bl _ent_remove
    ldr w9, [x19, #SR_FLAGS]
    orr w9, w9, #SF_LEADER | SF_PATROL
    str w9, [x19, #SR_FLAGS]
    mov x0, x22
    bl rd_wear
    mov x0, x20
    ldr w1, [x19, #SR_WAVE]
    ldr w2, [x19, #SR_ID]
    bl _raid_set_leader
9:  LEAVE

; ================================================================ saved with the level: raids.dat
.set PATHCAP, 1024
.zerofill __DATA,__bss,rd_path,PATHCAP,3
.zerofill __DATA,__bss,rd_dir,PATHCAP,3
; rd_load(LVL*): the raids of the level's dimension, those of the one before saved first. Its path is kept: by the time
; another dimension is there, _save_dim says that one.
rd_load:
    RENTER NV_SIZE*2+16
    mov x19, x0
    ldr w20, [x19, #LVL_DIM]
    add w20, w20, #1
    ldr w9, [x28, #RG_DIM]
    cmp w9, w20
    b.eq 9f
    cbz w9, 1f
    bl _rdr_save
    bl rd_forget
1:  str w20, [x28, #RG_DIM]
    add x0, x28, #RG_RR
    bl _raid_init
    str wzr, [x28, #RG_RR+RR_DIRTY]
    ADR x0, rd_dir
    mov x1, #PATHCAP
    mov w2, #SP_DIMDATA
    mov x3, #0
    bl _save_path
    ADR x0, rd_path
    mov x1, #PATHCAP
    mov w2, #SP_DIMDATA
    CSTR x3, "raids.dat"
    bl _save_path
    tbnz w0, #31, 9f
    ADR x0, rd_path
    add x1, sp, #NV_SIZE*2
    bl _rt_read_file
    cbz x0, 9f
    mov x21, x0
    ldr x1, [sp, #NV_SIZE*2]
    add x2, sp, #NV_SIZE*2+8
    mov x3, #0x1000000
    bl _nbt_inflate
    mov x22, x0
    mov x0, x21
    bl _rt_free
    cbz x22, 9f
    mov x0, sp
    mov x1, x22
    ldr x2, [sp, #NV_SIZE*2+8]
    bl _nbtr_root
    cbz w0, 8f
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "data"
    bl _nbtr_get
    cbz w0, 8f
    bl rd_seed
    mov x2, x0
    add x0, x28, #RG_RR
    add x1, sp, #NV_SIZE
    bl _raid_read
8:  mov x0, x22
    bl _rt_free
9:  LEAVE
; rd_seed() -> x0: RandomSupport.generateUniqueSeed
rd_seed:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    add x0, sp, #16
    mov x1, #8
    bl _arc4random_buf
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; rd_forget(): the raids of the dimension leave the memory
rd_forget:
    RENTER
    ldr w9, [x28, #RG_DIM]
    cbz w9, 1f
    add x0, x28, #RG_RR
    bl _raid_free
    str wzr, [x28, #RG_DIM]
1:  mov w0, #1
    bl rx_sweep
    ldr w19, [x28, #RG_NBAR]
    add x20, x28, #RG_BARS
2:  cbz w19, 3f
    sub w19, w19, #1
    ldr w0, [x20], #BB_SIZE
    bl bar_gone
    b 2b
3:  str wzr, [x28, #RG_NBAR]
    LEAVE

FN _rdr_save
    RENTER NW_SIZE+16
    bl _csp_save
    ldr w9, [x28, #RG_DIM]
    cbz w9, 8f
    ldr w9, [x28, #RG_RR+RR_DIRTY]
    cbz w9, 8f
    ADR x9, rd_path
    ldrb w9, [x9]
    cbz w9, 8f
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "data"
    bl _nbtw_begin
    mov x0, sp
    add x1, x28, #RG_RR
    bl _raid_write
    mov x0, sp
    bl _nbtw_end
    mov x0, sp
    CSTR x1, "DataVersion"
    mov w2, #DATA_VERSION
    bl _nbtw_int
    mov x0, sp
    bl _nbtw_end
    ldp x0, x1, [sp, #NW_BUF]
    add x2, sp, #NW_SIZE
    mov w3, #1
    mov x4, #0
    bl _nbt_deflate
    mov x19, x0
    mov x0, sp
    bl _nbtw_free
    mov w20, #-1
    cbz x19, 7f
    ADR x0, rd_dir
    bl _rt_mkdirs
    ADR x0, rd_path
    mov x1, x19
    ldr x2, [sp, #NW_SIZE]
    bl _rt_write_file
    mov w20, w0
    mov x0, x19
    bl _rt_free
    cbnz w20, 7f
    str wzr, [x28, #RG_RR+RR_DIRTY]
7:  mov w0, w20
    LEAVE
8:  mov w0, #0
    LEAVE

FN _rdr_leave
    RENTER
    bl _csp_leave
    bl rd_forget
    ldr x20, [x28, #RG_LIST]
    ldr w21, [x28, #RG_N]
1:  cbz w21, 3f
    sub w21, w21, #1
    ldr x0, [x20], #8
    ldr x9, [x0, #SR_EN]
    ldr w10, [x9, #EN_ID]
    ldr w11, [x0, #SR_ID]
    cmp w10, w11
    b.ne 2f
    str xzr, [x9, #EN_SR]
2:  bl _free
    b 1b
3:  str wzr, [x28, #RG_N]
    str wzr, [x28, #RG_HASPOS]
    str wzr, [x28, #RG_ODUR]
    ldr w20, [x28, #RG_NBELL]
    ADR x21, rg+RG_BELLS
4:  cbz w20, 5f
    sub w20, w20, #1
    ldr x0, [x21, #BL_IDS]
    bl _free
    str xzr, [x21, #BL_IDS]
    add x21, x21, #BL_SIZE
    b 4b
5:  str wzr, [x28, #RG_NBELL]
    str xzr, [x28, #RG_LVL]
    LEAVE

FN _rdr_nbt_write
    ADR x9, rg
    ldr w10, [x9, #RG_HASPOS]
    cbz w10, 1f
    CSTR x1, "raid_omen_position"
    ADR x2, rg+RG_POS
    mov w3, #3
    b _nbtw_ints
1:  ret
FN _rdr_nbt_read
    RENTER NV_SIZE
    str wzr, [x28, #RG_HASPOS]
    mov x1, x0
    mov x0, sp
    CSTR x2, "raid_omen_position"
    bl _nbtr_get
    cmp w0, #TAG_INTS
    b.ne 9f
    ldr w9, [sp, #NV_COUNT]
    cmp w9, #3
    b.ne 9f
    ldr x9, [sp, #NV_PTR]
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    rev w10, w10
    rev w11, w11
    rev w12, w12
    str w10, [x28, #RG_POS]
    str w11, [x28, #RG_POS+4]
    str w12, [x28, #RG_POS+8]
    mov w9, #1
    str w9, [x28, #RG_HASPOS]
9:  LEAVE

; ================================================================ omens
; rd_say(w0 sound, d0-d2) at volume and pitch 1. x28
rd_say:
    tbnz w0, #31, 1f
    mov w1, w0
    ldr x0, [x28, #RG_LVL]
    cbz x0, 1f
    fmov s3, #1.0
    fmov s4, #1.0
    b _lvl_sound
1:  ret

; rd_allowed() -> w0 1: EnvironmentAttributes.CAN_START_RAID of the level. Only dimension types say anything about it
rd_allowed:
    RENTER (JV_SIZE+16+15)&-16
    ldr x9, [x28, #RG_LVL]
    ldr w9, [x9, #LVL_DIM]
    CSTR x0, "dimension_type/the_nether"
    cmp w9, #1
    b.eq 1f
    CSTR x0, "dimension_type/the_end"
    b.hi 1f
    CSTR x0, "dimension_type/overworld"
1:  add x1, sp, #JV_SIZE
    bl _json_file
    cbz x0, 8f
    ldr x1, [sp, #JV_SIZE]
    CSTR x2, "attributes|minecraft:gameplay/can_start_raid"
    mov x3, sp
    bl _json_find
    cmp w0, #1
    b.ne 8f
    ldr w9, [sp, #JV_TYPE]
    cmp w9, #'f'
    cset w0, ne
    LEAVE
8:  mov w0, #1
    LEAVE

; _raid_start_at(const i32 pos[3], w1 amplifier or -1) -> RD* or 0: createOrExtendRaid for the player
.set MAXPOI, 1024
FN _raid_start_at
    RENTER 32
    mov x19, x0
    mov w20, w1
    ldr x21, [x28, #RG_LVL]
    cbz x21, 8f
    ldr w9, [x28, #RG_MODE]
    cmp w9, #GM_SPECTATOR
    b.eq 8f
    bl rd_rule
    cbz w0, 8f
    bl rd_allowed
    cbz w0, 8f
    mov x0, #MAXPOI*12
    bl _malloc
    cbz x0, 8f
    mov x22, x0
    mov x0, x21
    ldp w1, w2, [x19]
    ldr w3, [x19, #8]
    mov x4, x22
    mov w5, #MAXPOI
    bl _vil_pois
    mov w3, w0
    mov x0, sp
    mov x1, x19
    mov x2, x22
    bl _raid_center
    mov x0, x22
    bl _free
    bl rd_seed
    mov x4, x0
    add x0, x28, #RG_RR
    mov x1, sp
    ldr w2, [x21, #LVL_DIFFICULTY]
    mov w3, w20
    bl _raid_begin
    mov x22, x0
    cbz x0, 8f
    cbz w1, 1f
    mov w0, #STC_RAID_TRIGGER
    mov w1, #1
    bl _stat_custom
1:  mov x0, x22
    LEAVE
8:  mov x0, #0
    LEAVE
; rd_rule() -> w0 the rule `raids`
rd_rule:
    ADR x9, rg
    ldr w9, [x9, #RG_RRAIDS]
    mov w0, #1
    tbnz w9, #31, 1f
    ADR x10, _sv_rules
    ldr w0, [x10, w9, uxtw #2]
    cmp w0, #0
    cset w0, ne
1:  ret

; rd_effect(w1 id) -> x0 EI* of the player's effect or 0. Leaf
rd_effect:
    ADR x9, _sv_vit
    ldr w10, [x9, #VT_NEFF]
    add x0, x9, #VT_EFF
1:  cbz w10, 2f
    sub w10, w10, #1
    ldr w11, [x0], #EI_SIZE
    cmp w11, w1
    b.ne 1b
    sub x0, x0, #EI_SIZE
    ret
2:  mov x0, #0
    ret

rd_omens:                               ; (LVL*, const PL*)
    RENTER 16
    mov x19, x0
    mov x20, x1
    ADR x9, _sv_dead
    ldr w9, [x9]
    cbnz w9, 8f
    ldr w9, [x20, #PL_MODE]
    cmp w9, #GM_SPECTATOR
    b.eq 5f
    ldr w9, [x28, #RG_ODUR]             ; RaidOmenMobEffect: what had one tick left at the last look has had it
    cmp w9, #1
    b.ne 2f
    ldr w9, [x28, #RG_HASPOS]
    cbz w9, 2f
    str wzr, [x28, #RG_HASPOS]
    ADR x0, rg+RG_POS
    ldr w1, [x28, #RG_OAMP]
    bl _raid_start_at
    ldr w1, [x28, #RG_XRAID]            ; and a weaker one behind it goes with it
    ADR x0, _sv_vit
    bl _vit_effect_remove
2:  ldr w1, [x28, #RG_XBAD]             ; BadOmenMobEffect
    bl rd_effect
    cbz x0, 5f
    ldr w21, [x0, #EI_AMP]
    ldr w9, [x19, #LVL_DIFFICULTY]
    cbz w9, 5f
    ldp d0, d1, [x20, #PL_POS]
    ldr d2, [x20, #PL_POS+16]
    fcvtms w22, d0
    fcvtms w23, d1
    fcvtms w24, d2
    mov x0, x19
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl _vil_sections
    cmp w0, #1
    b.gt 5f
    add x0, x28, #RG_RR
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl _raid_near
    cbz x0, 3f
    ldr w9, [x0, #RD_OMEN]
    cmp w9, #5
    b.ge 5f
3:  str w22, [x28, #RG_POS]
    str w23, [x28, #RG_POS+4]
    str w24, [x28, #RG_POS+8]
    mov w9, #1
    str w9, [x28, #RG_HASPOS]
    ADR x0, _sv_vit
    ldr w1, [x28, #RG_XBAD]
    bl _vit_effect_remove
    ldr w1, [x28, #RG_XRAID]
    bl rd_effect
    mov x25, x0
    ldr w0, [x28, #RG_XRAID]
    mov w1, w21
    mov w2, #600
    mov w3, #6
    bl rd_give
    cbnz x25, 5f
    ldr w0, [x28, #RG_SRAID]
    ldp d0, d1, [x20, #PL_POS]
    ldr d2, [x20, #PL_POS+16]
    bl rd_say
5:  ldr w1, [x28, #RG_XRAID]
    bl rd_effect
    cbz x0, 8f
    ldr w9, [x0, #EI_AMP]
    ldr w10, [x0, #EI_DUR]
    str w9, [x28, #RG_OAMP]
    str w10, [x28, #RG_ODUR]
    b 9f
8:  str wzr, [x28, #RG_ODUR]
9:  LEAVE

FN _rdr_drink
    RENTER NV_SIZE
    mov x19, x1
    ldr w9, [x28, #RG_READY]
    cbz w9, 9f
    ldr w9, [x19, #SK_ITEM]
    ldr w10, [x28, #RG_IBOTTLE]
    cmp w9, w10
    b.ne 9f
    mov w20, #0
    mov x0, x19
    CSTR x1, "minecraft:ominous_bottle_amplifier"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 1f
    mov x0, sp
    bl _nbtr_int
    mov w20, w0
1:  ldr w1, [x28, #RG_XBAD]
    bl rd_effect
    mov x21, x0
    ldr w0, [x28, #RG_XBAD]
    mov w1, w20
    MOV32 w2, 120000
    mov w3, #4
    bl rd_give
    ADR x22, _ai_player
    cbnz x21, 2f
    ldr w0, [x28, #RG_SBAD]
    ldp d0, d1, [x22, #PV_POS]
    ldr d2, [x22, #PV_POS+16]
    bl rd_say
2:  ldr w0, [x28, #RG_SPOUR]
    ldp d0, d1, [x22, #PV_POS]
    ldr d2, [x22, #PV_POS+16]
    LITD d3, c162
    fadd d1, d1, d3
    bl rd_say
9:  LEAVE
.section __TEXT,__const
.p2align 3
c162:   .double 1.62
.text

; ================================================================ the bars
bar_id:                                 ; x0 = the bar's id of raid w0
    mov w0, w0
    movk x0, #0x4944, lsl #32
    movk x0, #0x5241, lsl #48
    ret
bar_gone:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl bar_id
    bl _ui_boss_remove
    ldp x29, x30, [sp], #16
    ret
.set BTCAP, 256
; bar_text(char *out, w1 BN_*, w2 how many)
bar_text:
    ENTER 32
    mov x19, x0
    mov w20, w1
    mov w21, w2
    cmp w20, #BN_VICTORY
    b.hs 3f
    CSTR x0, "event.minecraft.raid"
    CSTR x1, "Raid"
    bl bar_word
    mov x1, x0
    mov x0, x19
    mov x2, #BTCAP
    bl _strlcpy
    cmp w20, #BN_LEFT
    b.ne 9f
    mov x0, x19
    CSTR x1, " - "
    mov x2, #BTCAP
    bl _strlcat
    CSTR x0, "event.minecraft.raid.raiders_remaining"
    CSTR x1, "Raiders Remaining: %s"
    bl bar_word
    mov x22, x0                         ; up to %s, the number, the rest
    mov x0, x19
    bl _strlen
    add x23, x19, x0
    add x24, x19, #BTCAP-16
1:  ldrb w9, [x22]
    cbz w9, 2f
    cmp x23, x24
    b.hs 2f
    cmp w9, #'%'
    b.ne 11f
    ldrb w10, [x22, #1]
    cmp w10, #'s'
    b.ne 11f
    add x22, x22, #2
    mov x0, x23
    mov x1, #12
    CSTR x2, "%d"
    str x21, [sp]
    bl _snprintf
    add x23, x23, w0, sxtw
    b 1b
11: strb w9, [x23], #1
    add x22, x22, #1
    b 1b
2:  strb wzr, [x23]
    b 9f
3:  CSTR x0, "event.minecraft.raid.victory.full"
    CSTR x1, "Raid - Victory"
    b.eq 4f
    CSTR x0, "event.minecraft.raid.defeat.full"
    CSTR x1, "Raid - Defeat"
4:  bl bar_word
    mov x1, x0
    mov x0, x19
    mov x2, #BTCAP
    bl _strlcpy
9:  LEAVE
bar_word:                               ; (key, the text without a pack)
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    bl _lang_get
    ldr x1, [sp, #16]
    cmp x0, #0
    csel x0, x0, x1, ne
    ldp x29, x30, [sp], #32
    ret

rd_bars:                                ; (LVL*)
    RENTER BTCAP
    mov x19, x0
    ldr w9, [x28, #RG_NBAR]
    add x10, x28, #RG_BARS
1:  cbz w9, 2f
    str wzr, [x10, #BB_SEEN]
    add x10, x10, #BB_SIZE
    sub w9, w9, #1
    b 1b
2:  ldr w9, [x19, #LVL_DIM]
    cbnz w9, 6f
    ldr x20, [x28, #RG_RR+RR_LIST]
    ldr w21, [x28, #RG_RR+RR_N]
3:  cbz w21, 6f
    sub w21, w21, #1
    ldr x22, [x20], #8
    ldr w9, [x22, #RD_BVIS]
    cbz w9, 3b
    ldr w9, [x22, #RD_NPLAY]
    cbz w9, 3b
    ldr w9, [x22, #RD_STATUS]
    cmp w9, #RS_STOPPED
    b.eq 3b
    ldr w23, [x22, #RD_ID]
    ldr w9, [x28, #RG_NBAR]
    add x24, x28, #RG_BARS
4:  cbz w9, 41f
    ldr w10, [x24]
    cmp w10, w23
    b.eq 42f
    add x24, x24, #BB_SIZE
    sub w9, w9, #1
    b 4b
41: ldr w9, [x28, #RG_NBAR]
    cmp w9, #MAXBAR
    b.hs 3b
    add w9, w9, #1
    str w9, [x28, #RG_NBAR]
    mov w9, #-1
    stp w23, w9, [x24]
    stp w9, w9, [x24, #BB_COUNT]
42: mov w9, #1
    str w9, [x24, #BB_SEEN]
    ldr s8, [x22, #RD_BPROG]
    fcmp s8, s8                         ; no health at all: nothing is drawn
    b.vc 43f
    movi d8, #0
43: ldp w25, w26, [x22, #RD_BNAME]
    ldp w9, w10, [x24, #BB_NAME]
    mov x1, #0
    cmp w9, w25
    ccmp w10, w26, #0, eq
    b.ne 44f
    ldr x9, [x19, #LVL_TIME]            ; the language may have changed
    tst x9, #31
    b.eq 44f
    ldr w9, [x24, #BB_PROG]
    fmov w10, s8
    cmp w9, w10
    b.eq 3b
    b 5f
44: stp w25, w26, [x24, #BB_NAME]
    mov x0, sp
    mov w1, w25
    mov w2, w26
    bl bar_text
    mov x1, sp
5:  str s8, [x24, #BB_PROG]
    mov w0, w23
    bl bar_id
    fmov s0, s8
    mov w2, #2                          ; red, 10 notches
    mov w3, #2
    bl _ui_boss
    b 3b
6:  mov w20, #0                         ; those nobody asked for any more
7:  ldr w21, [x28, #RG_NBAR]
    cmp w20, w21
    b.hs 9f
    mov w9, #BB_SIZE
    add x22, x28, #RG_BARS
    umaddl x22, w20, w9, x22
    ldr w9, [x22, #BB_SEEN]
    cbz w9, 8f
    add w20, w20, #1
    b 7b
8:  ldr w0, [x22]
    bl bar_gone
    sub w21, w21, #1
    str w21, [x28, #RG_NBAR]
    mov w9, #BB_SIZE
    add x1, x28, #RG_BARS
    umaddl x1, w21, w9, x1
    mov x0, x22
    mov x2, #BB_SIZE
    bl _memmove
    b 7b
9:  LEAVE

; ================================================================ bells: BellBlockEntity
; _rdr_block_event(LVL*, w1 x, w2 y, w3 z, w4 block, w5 a): a block event that the block took: is it a bell that rings?
FN _rdr_block_event
    ADR x9, rg
    ldr w10, [x9, #RG_BELLB]
    cmp w4, w10
    ccmp w5, #1, #0, eq
    b.eq _raid_bell
    ret
.set BELLCAP, 1024
FN _raid_bell
    RENTER 48
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    bl _vil_bell
    ldr w9, [x28, #RG_READY]
    cbz w9, 99f
    ldr w9, [x28, #RG_NBELL]
    ADR x23, rg+RG_BELLS
1:  cbz w9, 2f
    ldp w10, w11, [x23]
    ldr w12, [x23, #8]
    cmp w10, w20
    ccmp w11, w21, #0, eq
    ccmp w12, w22, #0, eq
    b.eq 4f
    add x23, x23, #BL_SIZE
    sub w9, w9, #1
    b 1b
2:  ldr w9, [x28, #RG_NBELL]
    cmp w9, #MAXBELL
    b.lo 3f
    ADR x23, rg+RG_BELLS                ; the first makes room
    ldr x0, [x23, #BL_IDS]
    bl _free
    mov x0, x23
    add x1, x23, #BL_SIZE
    mov x2, #(MAXBELL-1)*BL_SIZE
    bl _memmove
    ADR x23, rg+RG_BELLS+(MAXBELL-1)*BL_SIZE
    mov w9, #MAXBELL-1
3:  add w9, w9, #1
    str w9, [x28, #RG_NBELL]
    stp xzr, xzr, [x23]
    stp xzr, xzr, [x23, #16]
    stp xzr, xzr, [x23, #32]
    stp w20, w21, [x23]
    str w22, [x23, #8]
4:  str wzr, [x23, #BL_TICKS]           ; updateEntities, then shaking begins anew
    ldr x24, [x19, #LVL_TIME]
    ldr x9, [x23, #BL_IDS]
    cbz x9, 5f
    ldr x10, [x23, #BL_AT]
    add x10, x10, #60
    cmp x24, x10
    b.le 7f
5:  str x24, [x23, #BL_AT]
    scvtf d0, w20
    scvtf d1, w21
    scvtf d2, w22
    LITD d3, cbell48
    LITD d4, c49
    fsub d5, d0, d3
    fsub d6, d1, d3
    fsub d7, d2, d3
    stp d5, d6, [sp]
    fadd d5, d0, d4
    stp d7, d5, [sp, #16]
    fadd d6, d1, d4
    fadd d7, d2, d4
    stp d6, d7, [sp, #32]
    mov x0, #BELLCAP*8
    bl _malloc
    cbz x0, 7f
    mov x25, x0
    mov x0, x19
    mov x1, sp
    mov x2, x25
    mov w3, #BELLCAP
    bl _ent_in_box
    mov w26, w0
    mov w9, #0                          ; ids, in place: 4 bytes over 8
6:  cmp w9, w26
    b.hs 61f
    ldr x10, [x25, w9, uxtw #3]
    ldr w10, [x10, #EN_ID]
    str w10, [x25, w9, uxtw #2]
    add w9, w9, #1
    b 6b
61: ldr x0, [x23, #BL_IDS]
    str x25, [x23, #BL_IDS]
    bl _free
    ADR x9, _ai_player                  ; the player is one of them. It only counts for how thick the swirl is
    ldp d0, d1, [x9, #PV_POS]
    ldr d2, [x9, #PV_POS+16]
    ldp d3, d4, [sp]
    ldp d5, d6, [sp, #16]
    ldp d7, d16, [sp, #32]
    fcmp d0, d3
    fccmp d1, d4, #0, ge
    fccmp d2, d5, #0, ge
    b.lt 62f
    fcmp d0, d6
    fccmp d1, d7, #2, ls
    fccmp d2, d16, #2, ls
    b.hi 62f
    ldr w9, [x19, #LVL_DIM]
    ldr w10, [x28, #RG_DIM]
    sub w10, w10, #1
    cmp w9, w10
    b.ne 62f
    cmp w26, #BELLCAP
    b.hs 62f
    MOV32 w9, PLAYER_ID
    str w9, [x25, w26, uxtw #2]
    add w26, w26, #1
62: str w26, [x23, #BL_N]
7:  str wzr, [x23, #BL_RES]
    mov w9, #1
    str w9, [x23, #BL_ON]
99: LEAVE
.section __TEXT,__const
.p2align 3
c49:    .double 49.0
c32sq:  .double 1024.0
.text

; bell_dist(x23 BL*, EN* x0) -> d0 squared distance to the bell's centre. Leaf
bell_dist:
    ldp w9, w10, [x23]
    ldr w11, [x23, #8]
    fmov d4, #0.5
    scvtf d1, w9
    scvtf d2, w10
    scvtf d3, w11
    fadd d1, d1, d4
    fadd d2, d2, d4
    fadd d3, d3, d4
    ldp d5, d6, [x0, #EN_POS]
    ldr d7, [x0, #EN_POS+16]
    fsub d5, d5, d1
    fsub d6, d6, d2
    fsub d7, d7, d3
    fmul d5, d5, d5
    fmul d6, d6, d6
    fmul d7, d7, d7
    fadd d0, d5, d6
    fadd d0, d0, d7
    ret
; bell_next(x23 BL*, w24 index) -> x0 the next living raider from that index on or 0, w24 behind it, d0 its distance
bell_next:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
1:  ldr w9, [x23, #BL_N]
    cmp w24, w9
    b.hs 8f
    ldr x9, [x23, #BL_IDS]
    ldr w0, [x9, w24, uxtw #2]
    add w24, w24, #1
    MOV32 w9, PLAYER_ID
    cmp w0, w9
    b.eq 1b
    bl _ent_by_id
    cbz x0, 1b
    LIVES w9, x0
    cbz w9, 1b
    KINDOF w9, x0
    cbz w9, 1b
    bl bell_dist
    ldp x29, x30, [sp], #16
    ret
8:  mov x0, #0
    ldp x29, x30, [sp], #16
    ret

rd_bells:                               ; (LVL*)
    RENTER 32
    mov x19, x0
    mov w20, #0
1:  ldr w9, [x28, #RG_NBELL]
    cmp w20, w9
    b.hs 99f
    ADR x23, rg+RG_BELLS
    mov w10, #BL_SIZE
    umaddl x23, w20, w10, x23
    add w20, w20, #1
    ldr w9, [x23, #BL_ON]
    cbz w9, 1b
    tbz w9, #0, 2f                      ; bit 0 it shakes, bit 1 it resonates
    ldr w10, [x23, #BL_TICKS]
    add w10, w10, #1
    str w10, [x23, #BL_TICKS]
    cmp w10, #50
    b.lt 2f
    bic w9, w9, #1
    str w9, [x23, #BL_ON]
    str wzr, [x23, #BL_TICKS]
2:  ldr w10, [x23, #BL_TICKS]
    ldr w11, [x23, #BL_RES]
    cmp w10, #5
    b.lt 4f
    cbnz w11, 4f
    mov w24, #0
3:  bl bell_next
    cbz x0, 4f
    LITD d1, c32sq
    fcmp d0, d1
    b.pl 3b
    ldr w9, [x23, #BL_ON]
    orr w9, w9, #2
    str w9, [x23, #BL_ON]
    bl bell_centre
    ldr w0, [x28, #RG_SBELL]
    bl rd_say
4:  ldr w9, [x23, #BL_ON]
    tbz w9, #1, 1b
    ldr w10, [x23, #BL_RES]
    cmp w10, #40
    b.ge 5f
    add w10, w10, #1
    str w10, [x23, #BL_RES]
    b 1b
5:  bic w9, w9, #2
    str w9, [x23, #BL_ON]
    bl bell_glow
    b 1b
99: LEAVE
bell_centre:                            ; -> d0-d2
    ldp w9, w10, [x23]
    ldr w11, [x23, #8]
    fmov d4, #0.5
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fadd d0, d0, d4
    fadd d1, d1, d4
    fadd d2, d2, d4
    ret

; bell_glow(x23 BL*, x28): makeRaidersGlow and showBellParticles
.set PO_BYTES, 112                      ; PO_SIZE of particle.s, colour first
bell_glow:
    .if PO_BYTES & 15
    .error "frame"
    .endif
    ENTER PO_BYTES
    mov w24, #0                         ; who lives within 48 blocks, for the number of swirls
    mov w25, #0
1:  ldr w9, [x23, #BL_N]
    cmp w24, w9
    b.hs 3f
    ldr x9, [x23, #BL_IDS]
    ldr w0, [x9, w24, uxtw #2]
    add w24, w24, #1
    MOV32 w9, PLAYER_ID
    cmp w0, w9
    b.ne 2f
    ADR x0, _ai_player
    add x0, x0, #PV_POS
    sub x0, x0, #EN_POS
    b 21f
2:  bl _ent_by_id
    cbz x0, 1b
21: bl bell_dist
    LITD d1, c48sq
    fcmp d0, d1
    b.pl 1b
    add w25, w25, #1
    b 1b
3:  sub w9, w25, #21                    ; clamp((count - 21) / -2, 3, 15)
    mov w10, #-2
    sdiv w9, w9, w10
    mov w10, #3
    cmp w9, w10
    csel w9, w9, w10, gt
    mov w10, #15
    cmp w9, w10
    csel w25, w9, w10, lt
    mov x0, sp
    ADR x1, _pt_simple
    mov x2, #PO_BYTES
    bl _memcpy
    MOV32 w26, 16700985
    mov w24, #0
4:  bl bell_next
    cbz x0, 9f
    LITD d1, c48sq
    fcmp d0, d1
    b.pl 4b
    mov x27, x0
    ldr w1, [x28, #RG_XGLOW]
    mov w2, #0
    mov w3, #60
    mov w4, #6
    bl _ent_add_effect
    ldp w9, w10, [x23]                  ; from the bell's corner, one block towards the raider on the level
    ldr w11, [x23, #8]
    scvtf d8, w9
    scvtf d9, w10
    scvtf d10, w11
    ldr d0, [x27, #EN_POS]
    ldr d1, [x27, #EN_POS+16]
    fsub d0, d0, d8
    fsub d1, d1, d10
    fmul d2, d0, d0
    fmul d3, d1, d1
    fadd d2, d2, d3
    fsqrt d2, d2
    fmov d4, #0.5
    fmov d5, #1.0
    fdiv d3, d5, d2
    fmul d0, d3, d0
    fmul d1, d3, d1
    fadd d8, d8, d4
    fadd d8, d8, d0
    fadd d9, d9, d4
    fadd d10, d10, d4
    fadd d10, d10, d1
    mov w21, w25
5:  cbz w21, 4b
    sub w21, w21, #1
    add w26, w26, #5
    mov w9, #255
    ucvtf s3, w9
    ubfx w9, w26, #16, #8
    ubfx w10, w26, #8, #8
    and w11, w26, #255
    ucvtf s0, w9
    ucvtf s1, w10
    ucvtf s2, w11
    fdiv s0, s0, s3
    fdiv s1, s1, s3
    fdiv s2, s2, s3
    stp s0, s1, [sp]
    str s2, [sp, #8]
    ldr w0, [x28, #RG_PEFFECT]
    tbnz w0, #31, 5b
    mov x1, sp
    mov w2, #0
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    movi d3, #0
    movi d4, #0
    movi d5, #0
    bl _pt_add_with
    b 5b
9:  LEAVE

; ================================================================ villagers in a raid
; _raid_status(LVL*, w1 x, w2 y, w3 z) -> w0
FN _raid_status
    RENTER
    ldr w9, [x28, #RG_RR+RR_N]
    cbz w9, 8f
    add x0, x28, #RG_RR
    bl _raid_near
    cbz x0, 8f
    mov x19, x0
    ldr w9, [x19, #RD_STATUS]
    mov w0, #3
    cmp w9, #RS_VICTORY
    b.eq 9f
    mov w0, #4
    cmp w9, #RS_LOSS
    b.eq 9f
    ldr w9, [x19, #RD_GROUPS]
    cbz w9, 7f
    ldr w0, [x19, #RD_ID]
    mov x1, #0
    bl rd_living
    ldr w9, [x19, #RD_COOLDOWN]
    cmp w0, #0
    ccmp w9, #0, #4, eq
    mov w0, #2
    b.le 9f
7:  mov w0, #1
9:  LEAVE
8:  mov w0, #0
    LEAVE
; _raid_active(EN*) -> w0 1: a raider in an active raid. Leaf
FN _raid_active
    ldr x9, [x0, #EN_SR]
    mov w0, #0
    cbz x9, 1f
    ldr w10, [x9, #SR_RAID]
    cbz w10, 1f
    ldr w10, [x9, #SR_FLAGS]
    ubfx w0, w10, #5, #1                ; SF_ACTIVE
1:  ret
; _raid_cheers(EN*) -> w0 1: it celebrates a lost village. Leaf
FN _raid_cheers
    ldr x9, [x0, #EN_SR]
    mov w0, #0
    cbz x9, 1f
    ldr w10, [x9, #SR_FLAGS]
    ubfx w0, w10, #4, #1                ; SF_CELEB
1:  ret
FN _raid_level
    ADR x0, rg+RG_RR
    ADR x9, rg
    ldr w9, [x9, #RG_DIM]
    cmp w9, #0
    csel x0, x0, xzr, ne
    ret
rd_splash:                              ; (EN*, LVL*): Villager.customServerAiStep
    ADR x9, rg
    ldr w9, [x9, #RG_VILT]
    ldr w10, [x0, #EN_TYPE]
    cmp w9, w10
    b.ne 1f
    ENTER
    mov x19, x0
    BLOCKOF w, x19
    mov x0, x1
    mov w1, w9
    mov w2, w10
    mov w3, w11
    bl _raid_status
    sub w0, w0, #1
    cmp w0, #1
    b.hi 9f
    mov w0, #100
    bl _arc4random_uniform
    cbnz w0, 9f
    ldr w0, [x19, #EN_TYPE]
    mov w1, #42
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp s3, s4, [x19, #EN_WIDTH]
    fcvt d3, s3
    fcvt d4, s4
    bl _pt_entity_event
9:  LEAVE
1:  ret

; ================================================================ a tick
; rd_register(): readAdditionalSaveData: those that were loaded with a raid
rd_register:
    RENTER
    mov w20, #0
1:  ldr w9, [x28, #RG_N]
    cmp w20, w9
    b.hs 9f
    ldr x9, [x28, #RG_LIST]
    ldr x21, [x9, w20, uxtw #3]
    add w20, w20, #1
    ldr w9, [x21, #SR_FLAGS]
    tst w9, #SF_REG
    b.ne 1b
    ldr w22, [x21, #SR_RAID]
    cbz w22, 1b
    ldr x19, [x21, #SR_EN]
    LIVES w10, x19
    cbz w10, 1b
    orr w9, w9, #SF_REG
    str w9, [x21, #SR_FLAGS]
    add x0, x28, #RG_RR
    mov w1, w22
    bl _raid_get
    mov x23, x0
    cbnz x0, 2f
    str wzr, [x21, #SR_RAID]
    b 1b
2:  mov w0, w22
    mov x1, #0
    bl rd_living
    fmov s1, s0
    ldr s0, [x19, #EN_HEALTH]
    mov x0, x23
    mov w1, #0
    bl _raid_join
    mov w9, #1
    str w9, [x28, #RG_RR+RR_DIRTY]
    ldr w9, [x21, #SR_FLAGS]
    tst w9, #SF_LEADER
    b.eq 1b
    mov x0, x23
    ldr w1, [x21, #SR_WAVE]
    ldr w2, [x21, #SR_ID]
    bl _raid_set_leader
    b 1b
9:  LEAVE

.set RT_RP, RL_SIZE
.set RT_FRAME, RL_SIZE+((RP_SIZE+15)&-16)
.macro RLFN off, f
    ADR x9, \f
    str x9, [sp, #\off]
.endm
FN _rdr_tick
    RENTER RT_FRAME
    ldr w9, [x28, #RG_READY]
    cbz w9, 99f
    mov x19, x0
    mov x20, x1
    str x19, [x28, #RG_LVL]
    ldr w9, [x20, #PL_MODE]
    str w9, [x28, #RG_MODE]
    bl rd_load
    mov x0, x19
    bl rd_tidy
    mov x0, x19
    mov x1, x20
    bl rd_omens
    ldr w9, [x28, #RG_N]
    ldr w10, [x28, #RG_RR+RR_N]
    orr w9, w9, w10
    cbz w9, 1f
    bl rd_register
    mov w21, #0
11: ldr w9, [x28, #RG_RR+RR_N]
    cmp w21, w9
    b.hs 1f
    ldr x9, [x28, #RG_RR+RR_LIST]
    ldr x0, [x9, w21, uxtw #3]
    add w21, w21, #1
    bl rd_flush
    b 11b
1:  add x22, sp, #RT_RP
    str x19, [sp, #RL_CTX]
    ldr w9, [x19, #LVL_DIFFICULTY]
    mov w10, #1
    stp w9, w10, [sp, #RL_DIFF]
    str x22, [sp, #RL_PLAYERS]
    RLFN RL_CHUNK, rl_chunk
    RLFN RL_CHUNKS, rl_chunks
    RLFN RL_SECT, _vil_sections
    RLFN RL_SURF, surface
    RLFN RL_TICKING, rl_ticking
    RLFN RL_RAVAGER, rl_ravager
    RLFN RL_MEMBERS, rl_members
    add x0, x22, #RP_UUID
    bl rd_uuid
    ldp d0, d1, [x20, #PL_POS]
    ldr d2, [x20, #PL_POS+16]
    stp d0, d1, [x22, #RP_POS]
    str d2, [x22, #RP_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    stp w9, w10, [x22, #RP_BLOCK]
    str w11, [x22, #RP_BLOCK+8]
    ADR x9, _sv_dead
    ldr w9, [x9]
    cmp w9, #0
    cset w9, eq
    str w9, [x22, #RP_ALIVE]
    bl rd_rule
    mov w2, w0
    add x0, x28, #RG_RR
    mov x1, sp
    bl _raid_run
    mov w2, w0
    cbz w0, 2f
    mov x0, x19
    mov x1, x20
    bl rd_apply
2:  bl rd_look
    ldr w9, [x28, #RG_N]
    cbz w9, 3f
    mov x0, x19
    bl rd_sync
3:  ldr w9, [x28, #RG_RR+RR_N]
    ldr x10, [x28, #RG_RX]
    orr x9, x9, x10
    cbz x9, 4f
    mov x0, x19
    ADR x1, rd_splash
    mov x2, x19
    bl _ent_each
    mov w0, #0
    bl rx_sweep
4:  ldr w9, [x28, #RG_RR+RR_N]
    ldr w10, [x28, #RG_NBAR]
    orr w9, w9, w10
    cbz w9, 5f
    mov x0, x19
    bl rd_bars
5:  ldr w9, [x28, #RG_NBELL]
    cbz w9, 99f
    mov x0, x19
    bl rd_bells
99: LEAVE

; rd_look(): the beds of the raids that go on, every 100 ticks
rd_look:
    RENTER
    ldr x19, [x28, #RG_LVL]
    mov w20, #0
1:  ldr w9, [x28, #RG_RR+RR_N]
    cmp w20, w9
    b.hs 9f
    ldr x9, [x28, #RG_RR+RR_LIST]
    ldr x21, [x9, w20, uxtw #3]
    add w20, w20, #1
    ldr w9, [x21, #RD_ACTIVE]
    ldr w10, [x21, #RD_STARTED]
    cmp w9, #0
    ccmp w10, #0, #4, ne
    b.eq 1b
    ldr w9, [x21, #RD_STATUS]
    cmp w9, #RS_VICTORY
    ccmp w9, #RS_LOSS, #4, ne
    b.eq 1b
    ldr w0, [x21, #RD_ID]
    bl rx_of
    cbz x0, 1b
    mov x22, x0
    ldr x23, [x19, #LVL_TIME]
    ldr w9, [x22, #RX_HAS]
    cbz w9, 2f
    ldr x9, [x22, #RX_AT]
    subs x9, x23, x9
    b.lt 2f
    cmp x9, #100
    b.lt 1b
2:  str x23, [x22, #RX_AT]
    mov w9, #1
    str w9, [x22, #RX_HAS]
    mov x0, x19
    mov x1, x21
    mov x2, x22
    bl rx_beds
    b 1b
9:  LEAVE

; ================================================================ /raid
.set CF_LINE, 48
; say(text): what the command answers. x24 out, w25 cap
.macro SAY text
    mov x0, x24
    CSTR x1, "\text"
    mov x2, x25
    bl _strlcpy
.endm
FN _raid_command
    RENTER 192
    mov w19, w0
    mov w20, w1
    mov x24, x2
    mov w25, w3
    cbz w25, 1f
    strb wzr, [x24]
1:  mov w26, #0                         ; the result and whether it worked
    mov w27, #0
    ldr w9, [x28, #RG_READY]
    ldr x21, [x28, #RG_LVL]
    cmp w9, #0
    ccmp x21, #0, #4, ne
    b.eq 99f
    ADR x9, _ai_player
    ldp d8, d9, [x9, #PV_POS]
    ldr d10, [x9, #PV_POS+16]
    fcvtms w1, d8
    fcvtms w2, d9
    fcvtms w3, d10
    stp w1, w2, [sp]
    str w3, [sp, #8]
    add x0, x28, #RG_RR
    bl _raid_near
    mov x22, x0
    cbz w19, 10f
    cmp w19, #2
    b.lo 20f
    b.eq 30f
    cmp w19, #4
    b.lo 40f
    b.eq 50f
    cmp w19, #6
    b.lo 60f
    b.eq 70f
    b 99f
10: mov w26, #-1
    cbz x22, 11f
    SAY "Raid already started close by"
    b 99f
11: ldr w1, [x28, #RG_XRAID]
    ADR x0, _sv_vit
    bl _vit_effect
    mov w1, w0
    mov x0, sp
    bl _raid_start_at
    mov w26, #1
    cbz x0, 12f
    cmp w20, #0
    csel w20, w20, wzr, gt
    str w20, [x0, #RD_OMEN]
    str w26, [x28, #RG_RR+RR_DIRTY]
    SAY "Created a raid in your local village"
    mov w27, #1
    b 99f
12: SAY "Failed to create a raid in your local village"
    b 99f
20: cbz x22, 21f
    add x0, x28, #RG_RR
    mov x1, x22
    bl _raid_stop
    SAY "Stopped raid"
    mov w26, #1
    mov w27, #1
    b 99f
21: SAY "No raid here"
    mov w26, #-1
    b 99f
30: cbz x22, 31f
    ldr w0, [x22, #RD_ID]
    mov x1, #0
    bl rd_living
    mov w23, w0
    add x0, sp, #64
    bl _num_ftoa
    ldr s0, [x22, #RD_HEALTH]
    add x0, sp, #112
    bl _num_ftoa
    ldr w9, [x22, #RD_GROUPS]
    ldr w10, [x22, #RD_OMEN]
    stp x9, x10, [sp]
    add x11, sp, #64
    stp x23, x11, [sp, #16]
    add x11, sp, #112
    str x11, [sp, #32]
    mov x0, x24
    mov x1, x25
    CSTR x2, "Found a started raid!\nNum groups spawned: %d Raid omen level: %d Num mobs: %d Raid health: %s / %s"
    bl _snprintf
    mov w26, #1
    mov w27, #1
    b 99f
31: SAY "Found no started raids"
    b 99f
40: mov x0, x21
    mov w1, #RK_PILLAGER
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    mov w2, #1
    mov w3, #RSN_COMMAND
    bl _rdr_spawn
    cbz x0, 41f
    SAY "Spawned a raid captain"
    mov w26, #1
    mov w27, #1
    b 99f
41: SAY "Pillager failed to spawn"
    b 99f
50: mov w26, #1
    cbnz x22, 51f
    SAY "No raid found here"
    b 99f
51: cmp w20, #0
    csel w20, w20, wzr, gt
    cmp w20, #5
    b.le 52f
    SAY "Sorry, the max raid omen level you can set is 5"
    b 99f
52: ldr w9, [x22, #RD_OMEN]
    str w20, [x22, #RD_OMEN]
    str w26, [x28, #RG_RR+RR_DIRTY]
    stp x9, x20, [sp]
    mov x0, x24
    mov x1, x25
    CSTR x2, "Changed village's raid omen level from %d to %d"
    bl _snprintf
    mov w27, #1
    b 99f
60: mov w26, #1
    mov w27, #1
    cbz x22, 99f
    ldr w23, [x22, #RD_ID]
    mov w19, #0
61: ldr w9, [x28, #RG_N]
    cmp w19, w9
    b.hs 99f
    ldr x9, [x28, #RG_LIST]
    ldr x9, [x9, w19, uxtw #3]
    add w19, w19, #1
    ldr w10, [x9, #SR_RAID]
    cmp w10, w23
    b.ne 61b
    ldr x0, [x9, #SR_EN]
    ldr w1, [x28, #RG_XGLOW]
    mov w2, #1
    mov w3, #1000
    mov w4, #6
    bl _ent_add_effect
    b 61b
70: mov w26, #1
    mov w27, #1
    ldr w1, [x28, #RG_SHORN]
    tbnz w1, #31, 99f
    fmov d3, #5.0
    fadd d0, d8, d3
    fmov d1, d9
    fmov d2, d10
    fmov s3, #2.0
    fmov s4, #1.0
    mov x0, x21
    bl _lvl_sound
99: mov w0, w26
    mov w1, w27
    LEAVE

; ================================================================ the start
.section __TEXT,__const
.p2align 3
; {function that finds it, offset, name}
.macro LOOKED fn, off, name
    .section __TEXT,__cstring,cstring_literals
881: .asciz "minecraft:\name"
    .section __DATA,__const
    .quad \fn, \off, 881b
.endm
.section __DATA,__const
.p2align 3
.irp x, pillager, vindicator, evoker, illusioner, ravager
    .section __TEXT,__cstring,cstring_literals
Lh_\x: .asciz "minecraft:\x"
.endr
.section __DATA,__const
.p2align 3
in_heal: .quad Lh_pillager, Lh_vindicator, Lh_evoker, Lh_illusioner, Lh_ravager, 0
in_ids:
    LOOKED _ent_find, RG_TYPE+4*RK_PILLAGER, "pillager"
    LOOKED _ent_find, RG_TYPE+4*RK_VINDICATOR, "vindicator"
    LOOKED _ent_find, RG_TYPE+4*RK_EVOKER, "evoker"
    LOOKED _ent_find, RG_TYPE+4*RK_ILLUSIONER, "illusioner"
    LOOKED _ent_find, RG_TYPE+4*RK_WITCH, "witch"
    LOOKED _ent_find, RG_TYPE+4*RK_RAVAGER, "ravager"
    LOOKED _ent_find, RG_ITEMT, "item"
    LOOKED _ent_find, RG_VILT, "villager"
    LOOKED _ent_find, RG_GOLT, "iron_golem"
    LOOKED _eff_find, RG_XBAD, "bad_omen"
    LOOKED _eff_find, RG_XRAID, "raid_omen"
    LOOKED _eff_find, RG_XHERO, "hero_of_the_village"
    LOOKED _eff_find, RG_XGLOW, "glowing"
    LOOKED _snd_find, RG_SBAD, "event.mob_effect.bad_omen"
    LOOKED _snd_find, RG_SRAID, "event.mob_effect.raid_omen"
    LOOKED _snd_find, RG_SPOUR, "item.ominous_bottle.dispose"
    LOOKED _snd_find, RG_SHORN, "event.raid.horn"
    LOOKED _snd_find, RG_SBELL, "block.bell.resonate"
    LOOKED _snd_find, RG_SCHEER+4*RK_PILLAGER, "entity.pillager.celebrate"
    LOOKED _snd_find, RG_SCHEER+4*RK_VINDICATOR, "entity.vindicator.celebrate"
    LOOKED _snd_find, RG_SCHEER+4*RK_EVOKER, "entity.evoker.celebrate"
    LOOKED _snd_find, RG_SCHEER+4*RK_ILLUSIONER, "entity.illusioner.ambient"
    LOOKED _snd_find, RG_SCHEER+4*RK_WITCH, "entity.witch.celebrate"
    LOOKED _snd_find, RG_SCHEER+4*RK_RAVAGER, "entity.ravager.celebrate"
    LOOKED _snd_find, RG_SAMB+4*RK_PILLAGER, "entity.pillager.ambient"
    LOOKED _snd_find, RG_SAMB+4*RK_VINDICATOR, "entity.vindicator.ambient"
    LOOKED _snd_find, RG_SAMB+4*RK_EVOKER, "entity.evoker.ambient"
    LOOKED _snd_find, RG_SAMB+4*RK_ILLUSIONER, "entity.illusioner.ambient"
    LOOKED _snd_find, RG_SAMB+4*RK_WITCH, "entity.witch.ambient"
    LOOKED _snd_find, RG_SAMB+4*RK_RAVAGER, "entity.ravager.ambient"
    LOOKED _item_find, RG_IBANNER, "white_banner"
    LOOKED _item_find, RG_IBOW, "crossbow"
    LOOKED _item_find, RG_IAXE, "iron_axe"
    LOOKED _item_find, RG_IBOTTLE, "ominous_bottle"
    LOOKED _blk_find, RG_BELLB, "bell"
    .quad 0
.text
FN _rdr_init
    RENTER NW_SIZE+NV_SIZE
    bl _lead_init
    bl _ill_init                        ; the types' own behaviour, before it is wrapped
    bl _trd_init
    bl _csp_init
    ldr w9, [x28, #RG_READY]
    cbnz w9, 5f
    ADR x19, in_ids
1:  ldp x20, x21, [x19], #16
    cbz x20, 2f
    ldr x0, [x19], #8
    blr x20
    str w0, [x28, x21]
    b 1b
2:  CSTR x0, "raids"
    bl _rule_find
    str w0, [x28, #RG_RRAIDS]
    CSTR x0, "minecraft:particle_type"
    CSTR x1, "minecraft:entity_effect"
    bl _reg_find
    bl _pt_type
    str w0, [x28, #RG_PEFFECT]
    ldr w1, [x28, #RG_IBANNER]
    tbnz w1, #31, 9f
    ADR x0, rg+RG_BANNER
    mov w2, #1
    bl _item_set
    mov x0, sp
    bl _nbtw_init
    CSTR x0, "[banner_patterns=[{pattern:'minecraft:rhombus',color:'cyan'},{pattern:'minecraft:stripe_bottom',color:'light_gray'},{pattern:'minecraft:stripe_center',color:'gray'},{pattern:'minecraft:border',color:'light_gray'},{pattern:'minecraft:stripe_middle',color:'black'},{pattern:'minecraft:half_horizontal',color:'light_gray'},{pattern:'minecraft:circle',color:'light_gray'},{pattern:'minecraft:border',color:'black'}],tooltip_display={hidden_components:['minecraft:banner_patterns']},item_name={translate:'block.minecraft.ominous_banner'},rarity='uncommon']"
    mov x1, sp
    bl _snbt_comps
    cbz w0, 3f
    add x0, sp, #NW_SIZE
    ldp x1, x2, [sp, #NW_BUF]
    bl _nbtr_root
    ADR x0, rg+RG_BANNER
    add x1, sp, #NW_SIZE
    bl _item_comp_set
3:  mov x0, sp
    bl _nbtw_free
    ADR x0, rd_theal
    ADR x1, in_heal
    bl _ai_types
    ADR x20, rd_kind                    ; the wrappers
    ADR x9, _ent_g
    ldr x21, [x9, #G_TYPEFN]
    mov w19, #RK_PILLAGER
4:  add x9, x28, #RG_TYPE
    ldr w0, [x9, w19, uxtw #2]
    cmp w0, #512
    b.hs 41f
    strb w19, [x20, w0, uxtw]
    mov w9, #24
    umaddl x10, w0, w9, x21
    add x11, x28, #RG_FN
    umaddl x11, w19, w9, x11
    ldp x12, x13, [x10]
    ldr x14, [x10, #16]
    stp x12, x13, [x11]
    str x14, [x11, #16]
    ADR x1, rd_tick_fn
    ADR x2, rd_hurt_fn
    ADR x3, rd_death_fn
    bl _ent_register
41: add w19, w19, #1
    cmp w19, #RK_COUNT
    b.lo 4b
    CSTR x0, "pillager vindicator witch"
    ADR x1, rd_read_fn
    ADR x2, rd_write_fn
    mov w3, #1
    bl _entsave_register_named
    CSTR x0, "evoker illusioner"
    ADR x1, rd_xread_fn
    ADR x2, rd_xwrite_fn
    mov w3, #129                        ; ESF_HOSTILE | ESF_OWN: EN_EXTRA has EV_*, not attributes
    bl _entsave_register_named
    CSTR x0, "ravager"
    ADR x1, rd_xread_fn
    ADR x2, rd_xwrite_fn
    mov w3, #0                          ; its words are not hostile.s's
    bl _entsave_register_named
    mov w9, #1
    str w9, [x28, #RG_READY]
5:  ADR x9, _spawn_finalize_fn
    ldr x10, [x9]
    ADR x11, rd_final_fn
    cmp x10, x11
    b.eq 6f
    str x10, [x28, #RG_OLDFIN]
    str x11, [x9]
6:  ADR x9, _ent_g
    ldr x10, [x9, #G_DEATHHOOK]
    ADR x11, rd_loot_fn
    cmp x10, x11
    b.eq 9f
    str x10, [x28, #RG_OLDDEATH]
    str x11, [x9, #G_DEATHHOOK]
9:  LEAVE

; What is a level's own: {address, bytes}, ended by 0. _dim_enter exchanges it, so no worker may use it
.section __DATA,__const
.p2align 3
.globl _rdr_level
_rdr_level:
    .quad rg, RG_HASPOS
    .quad rg+RG_NBAR, RG_READY-RG_NBAR
    .quad 0
.text
