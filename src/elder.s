; The elder guardian's own: its curse every minute, the home it swims back to, and saving that home. What it shares with
; the guardian (swimming, beam, spikes) is in hostile.s, which calls these. Main thread only. docs/PARITY-elder.md
; From crates/horizon-client/src: mobs/guardian.rs elder_server_ai_step, mobs/trader.rs MoveTowardsRestriction,
; game/mobs/creatures/mod.rs elder_curse_player, entity_nbt.rs (home_radius, home_pos).
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.set AI_DEFS_ONLY, 1
.include "../aicore.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.include "score.inc"

.set NV_PTR, 0                      ; nbt.s
.set NV_COUNT, 20
.set TAG_INTS, 11

.set EL_FATIGUE, 0                  ; i32 effect, -1 none
.set EL_SOUND, 4                    ; i32 sound event
.set EL_PT, 8                       ; i32 particle type
.set EL_READY, 12
.zerofill __DATA,__bss,el,16,3
.text
.p2align 2

; _elder_init(): the ids, and how it is saved. After _al_init. Safe to call again
FN _elder_init
    ENTER
    ADR x19, el
    ldr w9, [x19, #EL_READY]
    cbnz w9, 9f
    CSTR x0, "minecraft:mining_fatigue"
    bl _eff_find
    str w0, [x19, #EL_FATIGUE]
    CSTR x0, "minecraft:entity.elder_guardian.curse"
    bl _snd_find
    str w0, [x19, #EL_SOUND]
    CSTR x0, "minecraft:elder_guardian"
    bl _pt_type
    str w0, [x19, #EL_PT]
    CSTR x0, "elder_guardian"           ; saved as hostile.s's others are; it calls _elder_write and _elder_read
    ADR x1, _hostile_nbt_read
    ADR x2, _hostile_nbt_write
    mov w3, #1                          ; as alive.s gives for them
    bl _entsave_register_named
    mov w9, #1
    str w9, [x19, #EL_READY]
9:  LEAVE

; _elder_custom(EN*, AI*): ElderGuardian.customServerAiStep: the curse once in 1200 ticks, and a home of 16 blocks where
; it first thinks
FN _elder_custom
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w9, [x19, #EN_AGE]
    ldr w10, [x19, #EN_ID]
    add x9, x9, w10, sxtw               ; its age never is below zero
    mov x11, #1200
    sdiv x12, x9, x11
    msub x12, x12, x11, x9
    cbnz x12, 1f
    bl el_curse
1:  ldr w9, [x20, #AI_HOMER]
    cmn w9, #1
    b.ne 9f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    stp w9, w10, [x20, #AI_HOME]
    str w11, [x20, #AI_HOME+8]
    mov w9, #16
    str w9, [x20, #AI_HOMER]
9:  LEAVE

; el_curse(x19 EN*): mining fatigue III for five minutes for the player within 50 blocks, the apparition and its cry
el_curse:
    ENTER 16
    ADR x22, _ent_g
    ldr x9, [x22, #G_PLEVEL]
    ldr x10, [x19, #EN_LEVEL]
    cmp x9, x10
    b.ne 9f
    ldp x23, x26, [x22, #G_PLAYER]      ; PL*, VT*
    cbz x23, 9f
    cbz x26, 9f
    ldr w9, [x23, #PL_MODE]
    cmp w9, #GM_SURVIVAL
    ccmp w9, #GM_ADVENTURE, #4, ne
    b.ne 9f
    ldr s0, [x26, #VT_HEALTH]
    fcmp s0, #0.0
    b.le 9f
    ldp d8, d9, [x23, #PL_POS]
    ldr d10, [x23, #PL_POS+16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d0, d8, d3
    fsub d1, d9, d4
    fsub d2, d10, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    mov w9, #2500
    scvtf d1, w9
    fcmp d0, d1
    b.pl 9f
    mov x0, x19                         ; isAlliedTo: a team both are in
    bl _sb_who
    cbz x0, 1f
    bl _sb_team_of
    cbz x0, 1f
    mov x27, x0
    ADR x0, _sb_me
    bl _sb_team_of
    cmp x0, x27
    b.eq 9f
1:  ADR x25, el
    ldr w27, [x25, #EL_FATIGUE]
    tbnz w27, #31, 9f
    ldr w9, [x26, #VT_NEFF]
    add x10, x26, #VT_EFF
2:  cbz w9, 3f
    ldp w11, w12, [x10, #EI_ID]
    ldr w13, [x10, #EI_DUR]
    add x10, x10, #EI_SIZE
    sub w9, w9, #1
    cmp w11, w27
    b.ne 2b
    cmp w12, #2                         ; one as strong that does not end within the minute stays
    b.lt 3f
    tbnz w13, #31, 9f                   ; endless
    cmp w13, #1199
    b.gt 9f
3:  mov w9, #2
    stp w27, w9, [sp]
    mov w9, #6000
    mov w10, #(2 | 4)                   ; seen, with its icon
    stp w9, w10, [sp, #EI_DUR]
    mov x0, x26
    mov x1, sp
    bl _vit_effect_add
    ldr w9, [x19, #E_PF]
    tst w9, #PF_SILENT
    b.ne 4f
    ldr x0, [x19, #EN_LEVEL]
    ldr w1, [x25, #EL_SOUND]
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    fmov s3, #1.0
    fmov s4, #1.0
    bl _lvl_sound
4:  ldr w0, [x25, #EL_PT]
    tbnz w0, #31, 9f
    ADR x1, _pt_simple
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    movi d3, #0
    movi d4, #0
    movi d5, #0
    bl _pt_add
9:  LEAVE

; ---------------------------------------------------------------- MoveTowardsRestrictionGoal. State: f64[3]
; _elder_home_use(EN*, AI*, state) -> w0 1: it is outside its home, and there is a place towards it
FN _elder_home_use
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w0, #0
    ldr w9, [x20, #AI_HOMER]
    cmn w9, #1
    b.eq 9f
    ldp w10, w11, [x20, #AI_HOME]
    ldr w12, [x20, #AI_HOME+8]
    scvtf d3, w10
    scvtf d4, w11
    scvtf d5, w12
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    frintm d0, d0                       ; within_home in doubles, the radius squared as an int
    frintm d1, d1
    frintm d2, d2
    fsub d0, d3, d0
    fsub d1, d4, d1
    fsub d2, d5, d2
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    mul w9, w9, w9
    scvtf d1, w9
    fcmp d0, d1
    b.mi 9f
    fmov d0, #0.5
    fadd d3, d3, d0
    fadd d5, d5, d0
    stp d3, d4, [sp]
    str d5, [sp, #16]
    mov x0, x19
    mov w1, #16
    mov w2, #7
    mov x3, sp
    mov x4, x21
    ADR x9, el_right
    ldr d0, [x9]
    bl _ai_rand_towards
9:  LEAVE
.section __TEXT,__const
.p2align 3
el_right: .double 1.5707963267948966    ; a quarter turn
.text
; _elder_home_cont(EN*) -> w0 1 while it follows its path
FN _elder_home_cont
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _nav_done
    eor w0, w0, #1
    ldp x29, x30, [sp], #16
    ret
; _elder_home_start(EN*, AI*, state)
FN _elder_home_start
    ldp d0, d1, [x2]
    ldr d2, [x2, #16]
    fmov d3, #1.0
    b _nav_move_to

; ---------------------------------------------------------------- saving
; _elder_write(EN*, NW*): home_radius and home_pos, once it has them
FN _elder_write
    ENTER
    mov x20, x1
    ldr x21, [x0, #EN_AI]
    cbz x21, 9f
    ldrsw x2, [x21, #AI_HOMER]
    cmn x2, #1
    b.eq 9f
    mov x0, x20
    CSTR x1, "home_radius"
    bl _nbtw_int
    mov x0, x20
    CSTR x1, "home_pos"
    add x2, x21, #AI_HOME
    mov w3, #3
    bl _nbtw_ints
9:  LEAVE
; _elder_read(EN*, const NV *compound): its AI exists. Without a radius of 0 or more it takes a new home
FN _elder_read
    ENTER 48
    mov x20, x1
    ldr x21, [x0, #EN_AI]
    cbz x21, 9f
    mov x0, sp
    CSTR x2, "home_radius"
    bl _nbtr_get
    sub w9, w0, #1                      ; a number
    cmp w9, #5
    b.hi 9f
    mov x0, sp
    bl _nbtr_num
    fcvtms w22, d0
    cmn w22, #1
    b.eq 9f
    str w22, [x21, #AI_HOMER]
    str xzr, [x21, #AI_HOME]
    str wzr, [x21, #AI_HOME+8]
    tbnz w22, #31, 9f
    mov x0, sp
    mov x1, x20
    CSTR x2, "home_pos"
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
    stp w10, w11, [x21, #AI_HOME]
    str w12, [x21, #AI_HOME+8]
9:  LEAVE
