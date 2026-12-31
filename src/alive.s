; Living things in the local world: ties animals, monsters, their AI, spawning, projectiles and explosions to the
; player and the level. survive.s calls it around the entity ticks. Main thread.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.set AI_DEFS_ONLY, 1
.include "../aicore.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.set PASSIVE_DEFS_ONLY, 1
.include "../passive.s"
.set ANIMAL_DEFS_ONLY, 1
.include "../animal_land_ops.s"
.include "advance.inc"
.include "advweak.inc"
.include "sculkweak.inc"

; loot.s
.set LC_LEVEL, 0
.set LC_POS, 8
.set LC_DAMAGE, 68
.set LC_FLAGS, 72
.set LC_THIS, 80
.set LC_ATTACKER, 88
.set LC_DIRECT, 96
.set LC_SIZE, 160
.set LCF_POS, 1
.set LCF_PLAYER, 2
.set LT_FLAGS, 4
.set LT_CUBE, 8
.set LT_COLOR, 12
.set LT_VARIANT, 16
.set LT_SIZE, 48
.set LEF_LIVING, 1
.set LEF_CAPTAIN, 8
.set LEF_SHEARED, 16
; spawn.s
.set SE_DARKEN, 0
.set SE_HASSPAWN, 20
.set SE_SPAWN, 24
.set SE_PFLAGS, 48
; explode.s
.set XC_EMIT, 8
.set XC_PLAYER, 32
.set XC_SIZE, 96
.set XP_POS, 0
.set XP_WIDTH, 24
.set XP_HEIGHT, 28
.set XP_EYE, 32
.set XP_FLAGS, 36
.set XP_VT, 40
.set XP_PUSH, 48
.set XP_YAW, 84
.set XP_PITCH, 88
.set XP_SIZE, 96
.set PLAYER_ID, 0x7fffffff
.set MAXTOUCH, 64

.zerofill __DATA,__bss,al_pl,8,3
.zerofill __DATA,__bss,al_lvl,8,3
.zerofill __DATA,__bss,al_players,24,3
.zerofill __DATA,__bss,al_pflags,4,2
.zerofill __DATA,__bss,al_xc,XC_SIZE,3
.zerofill __DATA,__bss,al_xp,XP_SIZE,3
.zerofill __DATA,__bss,al_ticks,4,2
.zerofill __DATA,__bss,al_captain,4,2       ; entity type id of the slime, the magma cube
.zerofill __DATA,__bss,al_slime,8,2
.zerofill __DATA,__bss,al_mobattack,4,2
.zerofill __DATA,__bss,al_poison,4,2
.zerofill __DATA,__bss,al_grace,4,2         ; effect id: dolphin's grace
.zerofill __DATA,__bss,al_support,8,2       ; effect ids: regeneration, mining fatigue
; What of it is the player's: {address, bytes}, ended by 0. serve.s lets a guest's take its place (docs/seat.txt)
.section __DATA,__const
.p2align 3
.globl _al_seat
_al_seat:
    .quad al_xp, XP_SIZE
    .quad al_pflags, 4
    .quad 0
.text
.globl _al_spawning
.data
.p2align 2
_al_spawning: .long 1                       ; 0 = nothing spawns by itself

.macro LDX r, s
    adrp x\r, \s@PAGE
    ldr x\r, [x\r, \s@PAGEOFF]
.endm
.macro SET s, f                             ; *s = &f
    ADR x9, \s
    ADR x10, \f
    str x10, [x9]
.endm

; _al_init() -> 0 or -1. After _pack_open, _jm_init and _sv_init.
FN _al_init
    ENTER 0
    bl _proj_init
    bl _ai_init
    cbnz w0, 9f
    bl _passive_init
    bl _hostile_init
    bl _awater_init                 ; animal_water.s
    bl _spawn_init
    bl _entsave_init
    bl _trial_ent_init              ; trial.s
    CSTR x0, "zombie skeleton creeper spider husk drowned stray bogged parched cave_spider slime magma_cube enderman witch silverfish phantom zombie_villager pillager vindicator zombified_piglin piglin hoglin zoglin blaze ghast wither_skeleton guardian breeze shulker"
    ADR x1, _hostile_nbt_read
    ADR x2, _hostile_nbt_write
    mov w3, #1
    bl _entsave_register_named
    CSTR x0, "pig cow sheep chicken wolf cat rabbit squid cod salmon bat horse villager iron_golem"
    ADR x1, _passive_nbt_read
    ADR x2, _passive_nbt_write
    mov w3, #2
    bl _entsave_register_named
    bl _vil_init
    CSTR x0, "villager"
    ADR x1, _vil_nbt_read
    ADR x2, _vil_nbt_write
    mov w3, #2|64                   ; ESF_PASSIVE | ESF_BRAIN
    bl _entsave_register_named
    CSTR x0, "wandering_trader"
    ADR x1, _vil_trades_read
    ADR x2, _vil_trades_write
    mov w3, #0
    bl _entsave_register_named
    bl _sv_seqs
    ADR x9, _vil_env                ; VE_*: sequences, the player's effects, opening the menu
    ADR x10, _sv_vit
    stp x0, x10, [x9]
    ADR x10, _sv_open_merchant
    str x10, [x9, #16]
    ADR x9, _passive_villager_fn
    ADR x10, _vil_ai
    ADR x11, _vil_finalize
    stp x10, x11, [x9]
    ADR x10, _vbr_voice
    ADR x11, _vbr_after
    stp x10, x11, [x9, #16]
    CSTR x0, "tropical_fish pufferfish glow_squid tadpole dolphin"
    ADR x1, _awater_nbt_read
    ADR x2, _awater_nbt_write
    mov w3, #32                     ; ESF_ANIMAL of entsave.s
    bl _entsave_register_named
    CSTR x0, "minecraft:mob_effect"
    CSTR x1, "minecraft:poison"
    bl _reg_find
    ADR x9, al_poison
    str w0, [x9]
    CSTR x0, "minecraft:mob_effect"
    CSTR x1, "minecraft:dolphins_grace"
    bl _reg_find
    ADR x9, al_grace
    str w0, [x9]
    CSTR x0, "axolotl frog"
    ADR x1, _awater_nbt_read
    ADR x2, _awater_nbt_write
    mov w3, #96                     ; ESF_ANIMAL | ESF_BRAIN
    bl _entsave_register_named
    CSTR x0, "minecraft:mob_effect"
    CSTR x1, "minecraft:regeneration"
    bl _reg_find
    ADR x19, al_support
    str w0, [x19]
    CSTR x0, "minecraft:mob_effect"
    CSTR x1, "minecraft:mining_fatigue"
    bl _reg_find
    str w0, [x19, #4]
    SET _brain_support_fn, Lsupport
    SET _awater_hurt_player_fn, Lhurt_player
    SET _awater_poison_fn, Lwater_poison
    SET _awater_grace_fn, Lwater_grace
    SET _entsave_follow_fn, _nav_visits
    SET _hostile_vt, _sv_vit
    SET _hostile_arrow, _proj_mob_arrow
    SET _hostile_difficulty, _spawn_difficulty
    SET _hostile_push, Lpush
    SET _passive_orb_fn, _xp_spawn
    SET _passive_hurt_player_fn, Lhurt_player
    SET _passive_toss_player_fn, Ltoss
    ADR x9, _spawn_biome_fn
    ldr x9, [x9]
    ADR x10, _hostile_biome
    str x9, [x10]
    ADR x10, _passive_biome_fn
    str x9, [x10]
    ADR x9, _ent_g
    ADR x10, Ldeath
    str x10, [x9, #G_DEATHHOOK]
    ADR x9, al_xc
    ADR x10, _sv_emit
    str x10, [x9, #XC_EMIT]
    ADR x10, al_xp
    str x10, [x9, #XC_PLAYER]
    ADR x10, _xpl_cb
    str x9, [x10]
    ADR x9, _lvl_hooks
    ADR x10, _nav_block_changed
    str x10, [x9, #72]
    bl _vbr_init                    ; vilbrain.s: villages for golems; it hears of changed blocks before the hook above
    ADR x9, _spawn_env
    ADR x10, al_pflags
    str x10, [x9, #SE_PFLAGS]
    CSTR x0, "minecraft:slime"
    bl _ent_find
    ADR x19, al_slime
    str w0, [x19]
    CSTR x0, "minecraft:magma_cube"
    bl _ent_find
    str w0, [x19, #4]
    bl _veh_init
    bl _land_init
    bl _trap_init                   ; skeltrap.s: until mount_equine.s has the skeleton horse
    bl _iu_init                     ; before _boss_init, which has to be last
    bl _mobench_init
    bl _gear_init
    ADR x9, _boss_hurt_by_fn
    ADR x10, _al_hurt_by
    str x10, [x9]
    bl _boss_init                   ; last: it puts itself before the other hooks
    bl _rdr_init                    ; and raids before that one
    mov w0, #0
9:  LEAVE

; _al_enter(PL*, LVL*): a world is entered
FN _al_enter
    ENTER 0
    ADR x9, al_pl
    str x0, [x9]
    ADR x9, al_lvl
    str x1, [x9]
    ldr w9, [x1, #LVL_DIFFICULTY]
    cbnz w9, 1f
    mov w9, #2                      ; nobody chose peaceful: normal
    str w9, [x1, #LVL_DIFFICULTY]
1:  bl _spawn_reset
    ADR x9, _spawn_env
    str wzr, [x9, #SE_HASSPAWN]
    ADR x9, _passive_owner
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    stp xzr, xzr, [x9, #32]
    ADR x9, al_xp
    stp xzr, xzr, [x9, #XP_PUSH]
    str xzr, [x9, #XP_PUSH+16]
    LEAVE

; _al_spawn_point(w0 x, w1 y, w2 z): no monsters within 24 blocks of it
FN _al_spawn_point
    ADR x9, _spawn_env
    stp w0, w1, [x9, #SE_SPAWN]
    str w2, [x9, #SE_SPAWN+8]
    mov w10, #1
    str w10, [x9, #SE_HASSPAWN]
    ret

; _al_darken(const LVL*) -> w0 sky darken 0..11: 15 minus gameplay/sky_light_level of timeline/day.json, then the
; weather's share. The Nether has 4 for ever, the End 15 (dimension_type/*.json). Leaf.
FN _al_darken
    ldr w10, [x0, #LVL_DIM]
    mov w9, #11
    cmp w10, #1
    b.eq 9f
    mov w9, #0
    cmp w10, #2
    b.eq 9f
    ldr w10, [x0, #LVL_FLAGS]
    tbz w10, #0, 9f
    ldr x9, [x0, #LVL_DAYTIME]
    mov x10, #24000
    sdiv x11, x9, x10
    msub x9, x11, x10, x9
    cmp x9, #0
    add x11, x9, x10
    csel x9, x11, x9, lt
    ; full from 133 to 11867, 4/15 from 13670 to 22330, straight lines between
    fmov s0, #1.0
    MOV32 w12, 0x3e888889           ; 0.26666668
    fmov s1, w12
    fsub s2, s0, s1
    mov w12, #11867
    subs w13, w9, w12
    b.gt 1f
    add w9, w9, w10                 ; the morning before 133 belongs to the rise that began at 22330
    mov w12, #24133
    cmp w9, w12
    b.ge 5f
    b 2f
1:  mov w12, #1803                  ; dusk
    cmp w13, w12
    b.ge 2f
    scvtf s3, w13
    scvtf s4, w12
    fdiv s3, s3, s4
    fmsub s0, s2, s3, s0
    b 5f
2:  mov w12, #22330
    subs w13, w9, w12
    b.gt 3f
    fmov s0, s1
    b 5f
3:  mov w12, #1803                  ; dawn
    scvtf s3, w13
    scvtf s4, w12
    fdiv s3, s3, s4
    fmadd s0, s2, s3, s1
5:  fmov s3, #15.0
    fmul s0, s0, s3
    ; rain takes 5/16 of the way to 4, thunder more
    fmov s4, #4.0
    ldp s5, s6, [x0, #LVL_RAIN]
    MOV32 w12, 0x3ea00000           ; 0.3125
    fmov s7, w12
    fmul s7, s7, s5
    fsub s16, s4, s0
    fmadd s0, s16, s7, s0
    fmul s6, s6, s5
    MOV32 w12, 0x3f070000           ; 0.52734375
    fmov s7, w12
    fmul s7, s7, s6
    fsub s16, s4, s0
    fmadd s0, s16, s7, s0
    fsub s0, s3, s0
    fcvtzs w9, s0
9:  mov w0, w9
    ret

; _al_player(): the player as the mobs, the blasts and the items see it; who struck it is forgotten after 100 ticks. For the
; player at this screen from _al_before, for a guest of the open world from _sv_tick_guest
FN _al_player
    ENTER 0
    LDX 19, al_pl
    LDX 20, al_lvl
    cbz x19, 9f
    ; the player as the mobs see it
    ADR x21, _ai_player
    ldr w22, [x19, #PL_FLAGS]
    mov w9, #(TIF_PRESENT | TIF_ALIVE | TIF_PLAYER)
    ADR x10, _sv_dead
    ldr w10, [x10]
    cmp w10, #0
    mov w11, #(TIF_PRESENT | TIF_PLAYER)
    csel w9, w11, w9, ne
    ldr w23, [x19, #PL_MODE]
    cmp w23, #GM_CREATIVE
    cset w23, eq
    orr w9, w9, w23, lsl #2         ; TIF_CREATIVE
    tst w22, #PF_SNEAK
    cset w10, ne
    orr w9, w9, w10, lsl #5         ; TIF_SNEAK
    ldr w27, [x19, #PL_MODE]
    cmp w27, #GM_SPECTATOR
    cset w27, eq
    orr w9, w9, w27, lsl #3         ; TIF_SPECTATOR
    ubfx w10, w22, #2, #1           ; PF_SPRINT
    orr w9, w9, w10, lsl #10        ; TIF_SPRINT of animal_land_armadillo.s
    ubfx w10, w22, #26, #1          ; PF_SWIM
    orr w9, w9, w10, lsl #9         ; TIF_SWIM of animal_water_dolphin.s
    str w9, [x21, #PV_FLAGS]
    ; visibility.rs and LivingEntity.getVisibilityPercent: 0.8 sneaking, invisible 0.7 of the armour's share, at least 0.1
    fmov d8, #1.0
    tbz w9, #5, 1f
    MOV64 x10, 0x3fe999999999999a
    fmov d8, x10
1:  ADR x0, _sv_vit
    ADR x9, _ent_g
    ldr w1, [x9, #G_XINVIS]
    bl _vit_effect
    tbnz w0, #31, 3f
    ADR x9, _sv_inv
    add x9, x9, #36*SK_SIZE
    mov w10, #0
    mov w11, #4
2:  ldr w12, [x9, #SK_COUNT]
    cmp w12, #0
    cinc w10, w10, gt
    add x9, x9, #SK_SIZE
    subs w11, w11, #1
    b.ne 2b
    scvtf s0, w10
    fmov s1, #0.25
    fmul s0, s0, s1
    MOV32 w9, 0x3dcccccd            ; 0.1
    fmov s1, w9
    fmax s0, s0, s1
    fcvt d0, s0
    MOV64 x9, 0x3fe6666666666666    ; 0.7
    fmov d1, x9
    fmul d0, d1, d0
    fmul d8, d8, d0
3:  str d8, [x21, #PV_VIS]
    ADR x9, _sv_inv                 ; the head it wears fools one kind of mob
    add x9, x9, #39*SK_SIZE
    ldp w0, w9, [x9]                ; SK_ITEM, SK_COUNT
    cmp w9, #0
    csel w0, w0, wzr, gt
    bl _boss_head_type
    str w0, [x21, #PV_HEADTYPE]
    ADR x9, _sv_vit
    ldr s0, [x9, #VT_HEALTH]
    str s0, [x21, #PV_HEALTH]
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    str d0, [x21, #PV_POS]
    str d1, [x21, #PV_POS+8]
    str d2, [x21, #PV_POS+16]
    ADR x9, al_players
    stp d0, d1, [x9]
    str d2, [x9, #16]
    ADR x24, al_xp
    stp d0, d1, [x24, #XP_POS]
    str d2, [x24, #XP_POS+16]
    MOV32 w9, 0x3f19999a            ; 0.6 wide, 1.8 high, 1.5 when sneaking
    fmov s16, w9
    MOV32 w9, 0x3fe66666
    fmov s17, w9
    fmov s18, #1.5
    tst w22, #PF_SNEAK
    fcsel s17, s18, s17, ne
    tst w22, #PF_LOW                ; 0.6 lying
    fcsel s17, s16, s17, ne
    stp s16, s17, [x24, #XP_WIDTH]
    fmov s18, #0.5
    fmul s16, s16, s18
    fcvt d16, s16
    fcvt d17, s17
    fsub d3, d0, d16
    fsub d4, d2, d16
    fadd d5, d0, d16
    fadd d6, d1, d17
    fadd d7, d2, d16
    stp d3, d1, [x21, #PV_BOX]
    stp d4, d5, [x21, #PV_BOX+16]
    stp d6, d7, [x21, #PV_BOX+32]
    ldr s3, [x19, #PL_EYE]
    str s3, [x24, #XP_EYE]
    fcvt d3, s3
    fadd d3, d1, d3
    str d3, [x21, #PV_EYEY]
    ldp d3, d4, [x19, #PL_VEL]
    ldr d5, [x19, #PL_VEL+16]
    stp d3, d4, [x21, #PV_VEL]
    str d5, [x21, #PV_VEL+16]
    ldp w9, w10, [x19, #PL_YAW]
    stp w9, w10, [x21, #PV_YAW]
    str w9, [x24, #XP_YAW]
    str w10, [x24, #XP_PITCH]
    ADR x9, _sv_vit
    str x9, [x24, #XP_VT]
    tst w22, #PF_FLY
    csel w9, w23, wzr, ne
    lsl w9, w9, #1
    orr w9, w9, w27                 ; 1 spectator
    str w9, [x24, #XP_FLAGS]
    ADR x9, _sv_inv
    ldr w10, [x9, #IV_SELECTED]
    ubfiz x10, x10, #5, #32
    add x10, x9, x10
    ldr w11, [x10, #SK_ITEM]
    ldr w12, [x10, #SK_COUNT]
    cmp w12, #0
    csel w11, w11, wzr, gt
    ldr w10, [x9, #40*SK_SIZE+SK_ITEM]
    ldr w12, [x9, #40*SK_SIZE+SK_COUNT]
    cmp w12, #0
    csel w10, w10, wzr, gt
    stp w11, w10, [x21, #PV_MAIN]
    str x20, [x21, #PV_LEVEL]
    MOV32 w9, PLAYER_ID
    str w9, [x21, #PV_ID]
    ADR x9, al_pflags
    ubfx w10, w22, #3, #1           ; PF_SNEAK and PF_LOW, for the height
    bfi w23, w10, #1, #1
    ubfx w10, w22, #25, #1
    bfi w23, w10, #2, #1
    str w23, [x9]
    and w23, w23, #1
    ; OW_BY is forgotten after 100 ticks
    ADR x25, al_ticks
    ldr w26, [x25]
    ADR x9, _passive_owner
    ldr x10, [x9, #OW_BYT]
    cbz x10, 9f
    sub w11, w26, w10
    cmp w11, #100
    b.le 9f
    str xzr, [x9, #OW_BY]
    str xzr, [x9, #OW_BY+8]
    str xzr, [x9, #OW_BYT]
9:  LEAVE

; _al_before(): after the player's own tick, before the entities: what they may know, spawning, despawning
FN _al_before
    ENTER 0
    LDX 19, al_pl
    LDX 20, al_lvl
    cbz x19, 9f
    ADR x25, al_ticks
    ldr w26, [x25]
    add w26, w26, #1
    str w26, [x25]
    bl _al_player
    ldr w27, [x19, #PL_MODE]
    cmp w27, #GM_SPECTATOR
    cset w27, eq
    ; the world as the mobs see it
    mov x0, x20
    bl _al_darken
    ADR x9, _spawn_env
    str w0, [x9, #SE_DARKEN]
    ADR x10, _ai_world
    str w0, [x10, #AW_DARKEN]
    ldr w11, [x10, #AW_FLAGS]
    and w11, w11, #~AWF_BRIGHT
    ldr w12, [x20, #LVL_DIM]        ; the Nether's and the End's time is fixed: never bright outside
    sub w12, w12, #1
    cmp w12, #1
    ccmp w0, #4, #0, hi
    cset w12, lt
    orr w11, w11, w12               ; AWF_BRIGHT
    str w11, [x10, #AW_FLAGS]
    mov x0, x20                     ; entities come and go with their chunks; animals of new ones
    mov x1, x19
    bl _ew_tick
    ADR x9, _al_spawning            ; 0 nothing by itself; more than 1 (tests) only the custom spawners
    ldr w9, [x9]
    cbz w9, 2f
    cmp w9, #1
    b.hi 11f
    mov x0, x20
    ADR x1, al_players
    eor w2, w27, #1                 ; nothing spawns or stays for a spectator
    bl _spawn_tick
11: mov x0, x20
    mov x1, x19
    bl _csp_tick                    ; the trader's clock, patrols, cats of villages, sieges
2:  mov x0, x20
    ADR x1, al_players
    eor w2, w27, #1
    bl _spawn_despawn_all
9:  LEAVE

; _al_after(): after the entities: pushes of explosions, arrows to pick up
FN _al_after
    ENTER 64+MAXTOUCH*8
    LDX 19, al_pl
    LDX 20, al_lvl
    cbz x19, 9f
    ADR x9, al_xp
    add x10, x9, #XP_PUSH
    ldp d0, d1, [x10]
    ldr d2, [x10, #16]
    ldp d3, d4, [x19, #PL_VEL]
    ldr d5, [x19, #PL_VEL+16]
    fadd d3, d3, d0
    fadd d4, d4, d1
    fadd d5, d5, d2
    stp d3, d4, [x19, #PL_VEL]
    str d5, [x19, #PL_VEL+16]
    stp xzr, xzr, [x10]
    str xzr, [x10, #16]
    ADR x9, _sv_dead
    ldr w9, [x9]
    cbnz w9, 9f
    bl _gm_spectator                ; takes no arrows
    cbnz w0, 9f
    bl _awater_player               ; pufferfish
    ; the player's box, wider by (1, 0.5, 1)
    ADR x9, _ai_player
    add x9, x9, #PV_BOX
    ldp d0, d1, [x9]
    ldp d2, d3, [x9, #16]
    ldp d4, d5, [x9, #32]
    fmov d6, #1.0
    fmov d7, #0.5
    fsub d0, d0, d6
    fsub d1, d1, d7
    fsub d2, d2, d6
    fadd d3, d3, d6
    fadd d4, d4, d7
    fadd d5, d5, d6
    STBOX sp
    mov x0, x20
    mov x1, sp
    add x2, sp, #64
    mov w3, #MAXTOUCH
    bl _ent_in_box
    mov w21, w0
    add x22, sp, #64
1:  cbz w21, 9f
    sub w21, w21, #1
    ldr x23, [x22], #8
    ldr w9, [x23, #EN_FLAGS]
    MOV32 w10, (EF2_REMOVED | EF2_REMOTE)
    tst w9, w10
    b.ne 1b
    mov x0, x23
    ldr w1, [x19, #PL_MODE]
    cmp w1, #GM_CREATIVE
    cset w1, eq
    MOV32 w2, PLAYER_ID
    bl _proj_touch
    cbz w0, 1b
    cmp w0, #1
    b.ne 2f
    ADR x0, _sv_inv
    add x1, x23, #EN_STACK
    bl _inv_add
    cbz w0, 1b
2:  mov x0, x23
    bl _ent_remove
    b 1b
9:  LEAVE

; Lpush(d0, d1, d2): added to the player's speed
Lpush:
    LDX 9, al_pl
    ldr w10, [x9, #PL_MODE]
    cmp w10, #GM_SPECTATOR          ; nobody pushes a spectator
    b.eq 1f
    ldp d3, d4, [x9, #PL_VEL]
    ldr d5, [x9, #PL_VEL+16]
    fadd d3, d3, d0
    fadd d4, d4, d1
    fadd d5, d5, d2
    stp d3, d4, [x9, #PL_VEL]
    str d5, [x9, #PL_VEL+16]
1:  ret
; Ltoss(d0): a golem's blow, less the player's knockback resistance (nothing gives any here)
Ltoss:
    LDX 9, al_pl
    ldr d1, [x9, #PL_VEL+8]
    fadd d1, d1, d0
    str d1, [x9, #PL_VEL+8]
    ret
; Lhurt_player(x0 1, w1 damage type, s0 amount, x2 EN*) -> 1 if it hurt
Lhurt_player:
    ADR x0, _sv_vit
    b _vit_hurt
; Lsupport(): an axolotl thanks the player who killed its prey: 100 ticks more regeneration, up to 2400, and no mining fatigue
Lsupport:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ADR x0, _sv_vit
    ADR x9, al_support
    ldr w1, [x9]
    ldr w9, [x0, #VT_NEFF]
    add x10, x0, #VT_EFF
    mov w11, #0
1:  cbz w9, 2f
    ldr w12, [x10]
    ldr w13, [x10, #EI_DUR]
    add x10, x10, #EI_SIZE
    sub w9, w9, #1
    cmp w12, w1
    b.ne 1b
    mov w11, w13
2:  mov w9, #2400
    cmp w11, w9
    b.hs 3f                         ; also when it never ends
    add w11, w11, #100
    cmp w11, w9
    csel w11, w11, w9, lt
    stp w1, wzr, [sp, #16]
    mov w9, #6
    stp w11, w9, [sp, #24]
    add x1, sp, #16
    bl _vit_effect_add
3:  ADR x0, _sv_vit
    ADR x9, al_support
    ldr w1, [x9, #4]
    bl _vit_effect_remove
    ldp x29, x30, [sp], #32
    ret
; Lwater_poison, Lwater_grace(w0 ticks): poison, dolphin's grace: level 1, with particles and icon
Lwater_grace:
    ADR x9, al_grace
    b Lwater_effect
Lwater_poison:
    ADR x9, al_poison
Lwater_effect:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr w9, [x9]
    tbnz w9, #31, 1f
    stp w9, wzr, [sp, #16]
    mov w9, #6
    stp w0, w9, [sp, #24]
    ADR x0, _sv_vit
    add x1, sp, #16
    bl _vit_effect_add
1:  ldp x29, x30, [sp], #32
    ret

; _al_hit(EN*): the player struck it; pets help
FN _al_hit
    ADR x9, _passive_owner
    str x0, [x9, #OW_HIT]
    ldr w10, [x0, #EN_ID]
    str w10, [x9, #OW_HIT+8]
    ADR x10, al_ticks
    ldr w10, [x10]
    add x10, x10, #1
    str x10, [x9, #OW_HITT]
    ret

; _al_hurt_by(EN*): a living thing hurt the player; tamed wolves go for it, and a wither's kill leaves a rose
FN _al_hurt_by
    ADR x9, _passive_owner
    str x0, [x9, #OW_BY]
    ldr w10, [x0, #EN_ID]
    str w10, [x9, #OW_BY+8]
    ADR x10, al_ticks
    ldr w10, [x10]
    add x10, x10, #1
    str x10, [x9, #OW_BYT]
    ret

; _al_interact(const double eye[3], const double dir[3], d0 reach) -> 1 when a mob took the right click
FN _al_interact
    ENTER 16+SK_SIZE
    LDX 19, al_pl
    LDX 20, al_lvl
    mov x27, x0
    mov x28, x1
    mov x2, x1
    mov x1, x0
    mov x0, x20
    mov x3, sp
    bl _combat_pick
    cbz w0, 8f
    ldr d1, [x27, #8]
    ldr d2, [x28, #8]
    fmadd d8, d0, d2, d1            ; how high up the click met it
    ldr x21, [sp]
    ADR x9, _sv_inv                 ; what one holds, before it is used up; without its components
    ldr w10, [x9, #IV_SELECTED]
    ubfiz x10, x10, #5, #32
    ldr q0, [x9, x10]
    movi v1.2d, #0
    stp q0, q1, [sp, #16]
    mov x0, x21
    ldr w1, [x19, #PL_FLAGS]
    ubfx w1, w1, #3, #1             ; PF_SNEAK
    bl _lead_use                    ; leads and shears for them, a fence's knot
    cmp w0, #1
    b.eq 7f
    b.lo 12f
    stp xzr, xzr, [sp, #16]         ; done without what the hand holds
    stp xzr, xzr, [sp, #32]
    b 7f
12: mov x0, x21
    ldr w1, [x19, #PL_FLAGS]
    ubfx w1, w1, #3, #1             ; PF_SNEAK
    bl _veh_interact
    cbnz w0, 7f
    mov x0, x21
    mov w1, #0
    bl _iu_mob
    cbnz w0, 7f
    mov x0, x21
    ADR x1, _sv_inv
    mov x2, x19
    fmov d0, d8
    bl _stand_use                   ; armor stands: on with what the hand holds, or off with what it wears
    cmp w0, #0
    b.gt 7f
    b.eq 6f
    mov x0, x21
    ADR x1, _sv_inv
    mov x2, x19
    bl _hang_use                    ; item frames: something into it, or a turn
    cmp w0, #0
    b.gt 7f
    b.eq 6f
    ldr w0, [x21, #EN_TYPE]         ; animal_land*.s and animal_water*.s, else passive.s
    bl _animal_ops_of
    mov x26, #0
    cbz x0, 10f
    ldr x26, [x0, #AO_INTERACT]
10: cbnz x26, 11f
    ldr w0, [x21, #EN_TYPE]
    bl _passive_owns
    cbz w0, 9f
    ADR x26, _passive_interact
11: ADR x22, _sv_inv
    ldr w9, [x22, #IV_SELECTED]
    ubfiz x9, x9, #5, #32
    add x22, x22, x9
    mov x0, x22
    bl _item_empty
    cmp w0, #0
    csel x1, x22, xzr, eq
    mov x0, x21
    mov x2, x20
    blr x26
    mov w23, w0
    cbz w23, 9f
    ldr w24, [x19, #PL_MODE]
    cmp w24, #GM_CREATIVE
    cset w24, eq
    cmp w23, #2
    b.lo 7f
    cmp w23, #3
    b.hi 1f
    mov x0, x22
    mov w1, #1
    mov w2, w24
    bl _item_consume
    cmp w23, #3
    b.ne 7f
    ; the stack in exchange: into the hand if that is empty now, else anywhere, else on the ground
    mov w0, #TR_FILLED_BUCKET       ; only the buckets with a creature in them are asked about
    ADR x1, _passive_give
    bl _adv_item
    ADR x25, _passive_give
    mov x0, x22
    bl _item_empty
    cbz w0, 3f
    mov x0, x22
    mov x1, x25
    bl _item_swap
    b 7f
3:  ADR x0, _sv_inv
    mov x1, x25
    bl _inv_add
    cbnz w0, 4f
    mov x0, x20
    mov x1, x25
    mov x2, x19
    mov w3, #0
    bl _item_throw
4:  mov x0, x25
    bl _item_clear
    b 7f
1:  cmp w23, #4
    mov w1, #1
    b.eq 12f
    cmp w23, #6                     ; PR_BRUSH of animal_land.s
    b.ne 7f
    mov w1, #16
12: mov x0, x22
    add x2, x20, #LVL_RNG
    mov w3, w24
    bl _combat_durability
7:  mov w0, #TR_PLAYER_INTERACTED_WITH_ENTITY
    add x1, sp, #16
    mov x2, x21
    bl _adv_item_entity
    mov w0, #1
    LEAVE
9:  ADR x22, _sv_inv                ; trading comes after what passive.s makes of the click
    ldr w9, [x22, #IV_SELECTED]
    ubfiz x9, x9, #5, #32
    add x22, x22, x9
    ldr w2, [x19, #PL_MODE]
    cmp w2, #GM_CREATIVE
    cset w2, eq
    mov x0, x21
    mov x1, x22
    bl _boss_interact               ; shears on a snow golem
    cbnz w0, 7b
    mov x0, x22
    bl _item_empty
    cmp w0, #0
    csel x1, x22, xzr, eq
    mov x0, x21
    mov x2, x19
    bl _vil_interact
    cbnz w0, 7b
6:  mov w0, #2                      ; the mob does nothing, but the block behind it is out of reach
    LEAVE
8:  mov w0, #0
    LEAVE

; Ldeath(EN*, w1 damage type, x2 attacker: EN*, 1 the player, 0 nobody): what a mob leaves behind.
; x25 = 1 when a player hurt it in the last 100 ticks
.set F_LC, 0
.set F_THIS, F_LC+LC_SIZE
.set F_BY, F_THIS+LT_SIZE
.set F_CAT, F_BY+LT_SIZE            ; u32 a sculk catalyst takes the experience
.set F_SIZE, F_CAT+16
Ldeath:
    ENTER F_SIZE
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov x1, x2
    bl _brain_killed                ; animal_water_brain.s: axolotls want to know
    ldr w9, [x19, #EN_TYPE]
    mov w0, w9
    bl _passive_owns
    mov w22, w0
    ldr w0, [x19, #EN_TYPE]
    bl _animal_ops_of
    mov x28, x0
    mov x0, x19
    bl _sculk_mob_died              ; the death is heard before anything drops
    str w0, [sp, #F_CAT]
    ADR x23, _ent_g
    ldr w9, [x23, #G_LUTRULE]
    cmp w9, #0
    csel w25, wzr, w25, ne
    cbnz w9, 64f
    cmp x21, #1
    cset w25, eq
    b.ls 1f
    ldr w9, [x21, #EN_OWNER]        ; the player's arrow
    MOV32 w10, PLAYER_ID
    cmp w9, w10
    cset w25, eq
1:  cbnz w25, 2f
    ldr x9, [x19, #EN_AI]
    cbz x9, 2f
    ldr w10, [x9, #AI_PLAYERHIT]
    cbz w10, 2f
    ldr w11, [x19, #EN_AGE]
    add w11, w11, #1
    sub w11, w11, w10
    cmp w11, #100
    cset w25, lt
2:  ldr w9, [x19, #EN_FLAGS]
    cbz x28, 21f                    ; baby animals leave nothing
    ldr x10, [x28, #AO_FLAGS]
    tbnz x10, #0, 3f                ; AOF_BABYLOOT
    b 22f
21: cbz w22, 3f
22: tst w9, #EF2_BABY
    b.ne 63f
3:  mov x0, sp
    bl _loot_ctx_init
    LDX 24, al_lvl
    str x24, [sp, #LC_LEVEL]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    stp d0, d1, [sp, #LC_POS]
    str d2, [sp, #LC_POS+16]
    str w20, [sp, #LC_DAMAGE]
    mov w9, #LCF_POS
    orr w9, w9, w25, lsl #1         ; LCF_PLAYER
    str w9, [sp, #LC_FLAGS]
    add x26, sp, #F_THIS
    mov x0, x26
    mov x1, x19
    bl _loot_entity
    str x26, [sp, #LC_THIS]
    cbz x28, 32f
    ldr x9, [x28, #AO_LOOT]
    cbz x9, 31f
    mov x0, x19
    mov x1, x26
    ldr w2, [sp, #LC_FLAGS]
    blr x9
    b 5f
31: cbz w22, 5f
32: cbz w22, 4f
    ldrb w9, [x19, #EN_DATA0+4]     ; wool colour
    str w9, [x26, #LT_COLOR]
    ldrb w9, [x19, #EN_DATA0+1]
    str w9, [x26, #LT_VARIANT]
    ldr w9, [x19, #EN_DATA0+8]
    tbz w9, #0, 5f
    ldr w9, [x26, #LT_FLAGS]
    orr w9, w9, #LEF_SHEARED
    str w9, [x26, #LT_FLAGS]
    b 5f
4:  ldr w9, [x19, #EN_TYPE]
    ADR x10, al_slime
    ldp w10, w11, [x10]
    cmp w9, w10
    ccmp w9, w11, #4, ne
    b.ne 41f
    ldr w9, [x19, #EN_DATA0]
    str w9, [x26, #LT_CUBE]
41: ldr w9, [x19, #EN_DATA0+8]
    tbz w9, #6, 5f                  ; HDF_LEADER
    ldr w9, [x26, #LT_FLAGS]
    orr w9, w9, #LEF_CAPTAIN
    str w9, [x26, #LT_FLAGS]
5:  cbz x21, 6f
    add x27, sp, #F_BY
    cmp x21, #1
    b.ne 51f
    mov x0, x27
    bl _sv_loot_player
    b 52f
51: mov x0, x27
    mov x1, x21
    bl _loot_entity
    ldr w0, [x21, #EN_TYPE]
    bl _animal_ops_of
    cbz x0, 52f
    ldr x9, [x0, #AO_LOOT]
    cbz x9, 52f
    mov x0, x21
    mov x1, x27
    mov w2, #0
    blr x9
52: str x27, [sp, #LC_ATTACKER]
    str x27, [sp, #LC_DIRECT]
6:  mov x0, sp
    mov x1, x19
    bl _sv_roll_entity
    mov x0, x24                     ; what it wore and held
    mov x1, x19
    mov x2, x21
    mov w3, w25
    bl _gear_drop
    ; experience, from the mob's own random
    cbnz w25, 65f
64: ldr w9, [sp, #F_CAT]            ; the catalyst takes it whoever killed it
    cbz w9, 9f
65: mov x0, x19
    cbz x28, 61f
    ldr x9, [x28, #AO_XP]
    cbz x9, 60f
    blr x9
    b 8f
63: mov w0, #0
    b 8f
60: cbz w22, 63b
61: cbz w22, 7f
    bl _passive_xp
    b 8f
7:  bl _hostile_xp
8:  ldr w9, [sp, #F_CAT]
    cbz w9, 81f
    cbz w25, 80f
    cmp w0, #0
    b.le 80f
    mov w23, w0
    mov w0, #TR_KILL_MOB_NEAR_SCULK_CATALYST
    mov x1, x19
    mov w2, w20
    mov x3, x21
    bl _adv_killed
    mov w0, w23
80: mov w1, w0
    mov x0, x19
    bl _sculk_xp
    b 9f
81: cmp w0, #0
    b.le 9f
    mov w1, w0
    mov x0, x24
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _xp_spawn
9:  LEAVE

.include "leadweak.inc"
