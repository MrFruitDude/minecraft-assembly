; The skeleton trap: a bolt may put down a horse that turns into four horsemen when a player comes near.
; Ported from reference/horizon crates/horizon-client/src/game/entities/passengers.rs (tick_skeleton_traps,
; spring_skeleton_trap, trap_skeleton). docs/PARITY-skeltrap.md. Main thread only.
;
;   _trap_init()          after _bolt_init, _hostile_init and _land_init: lightning.s puts horses down from now on
;   _trap_tick(LVL*)      once a tick after _veh_after
.set LAND_DEFS_ONLY, 1
.include "../animal_land.s"
.include "skelhorse.inc"

.set RSN_TRIGGERED, 13          ; the game's spawn reasons in their order, as spawn.s and hostile.s count them
.set SHIELD, 60                 ; ticks nothing hurts what a trap brings
.set LIFETIME, 18000            ; a trap that nobody came to goes after 15 minutes
.set MAXTRAPS, 64               ; sprung in one tick

.zerofill __DATA,__bss,tr_ids,16,2
.set I_HORSE, 0                 ; i32 entity types
.set I_SKELETON, 4
.set I_HELMET, 8                ; item
.zerofill __DATA,__bss,tr_sprung,8+MAXTRAPS*8,3 ; {u32 n, 0}, EN*[]

; _trap_init()
FN _trap_init
    ENTER
    ADR x19, tr_ids
    CSTR x0, "minecraft:skeleton_horse"
    bl _ent_find
    str w0, [x19, #I_HORSE]
    mov w20, w0
    CSTR x0, "minecraft:skeleton"
    bl _ent_find
    str w0, [x19, #I_SKELETON]
    CSTR x0, "minecraft:iron_helmet"
    bl _item_find
    str w0, [x19, #I_HELMET]
    ADR x9, _land_skeleton_horse        ; without the species there is nothing to put down
    ldr x9, [x9]
    cbz x9, 9f
    tbnz w20, #31, 9f
    ADR x9, _bolt_trap_fn
    ADR x10, Lput
    str x10, [x9]
9:  LEAVE

; Lplace(LVL*, w1 type, d0-d2) -> x0 EN* or 0: a new mob that looks anywhere: its yaw is the level's draw
Lplace:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x20, x0
    bl _ent_spawn
    mov x19, x0
    cbz x0, 9f
    add x0, x20, #LVL_RNG
    bl _lr_float
    LFS s1, 0x43b40000                  ; 360
    fmul s0, s0, s1
    str s0, [x19, #EN_YAW]
    str s0, [x19, #EN_PYAW]
    str s0, [x19, #EN_BODYYAW]
    str s0, [x19, #EN_PBODYYAW]
    str s0, [x19, #EN_HEADYAW]
    str s0, [x19, #EN_PHEADYAW]
9:  mov x0, x19
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lput(LVL*, w1 x, w2 y, w3 z): _bolt_trap_fn: the horse stands on the block's corner, as the game has it
Lput:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    LDG w1, tr_ids                      ; I_HORSE
    bl Lplace
    cbz x0, 9f
    mov x19, x0
    mov w1, #0
    bl _land_set_age
    ldrh w9, [x19, #LX_BITS]
    orr w9, w9, #LXB_TRAP
    strh w9, [x19, #LX_BITS]
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _trap_tick(LVL*): SkeletonHorse.customServerAiStep and SkeletonTrapGoal.canUse, then those that spring
FN _trap_tick
    ADR x9, _skelhorse_traps            ; none had its turn: nothing to look for
    ldr w10, [x9]
    str wzr, [x9]
    cbnz w10, 1f
    ret
1:  ENTER
    mov x19, x0
    ADR x20, tr_sprung
    str wzr, [x20]
    ADR x1, Lwatch
    mov x2, #0
    bl _ent_each
    mov w21, #0
2:  ldr w9, [x20]
    cmp w21, w9
    b.hs 9f
    add x9, x20, #8
    ldr x1, [x9, w21, uxtw #3]
    add w21, w21, #1
    mov x0, x19
    bl Lspring
    b 2b
9:  LEAVE

; Lwatch(EN*, -): one entity of the level: its time as a trap, and whether a player is within ten blocks
Lwatch:
    ldr w9, [x0, #EN_TYPE]
    LDG w10, tr_ids
    cmp w9, w10
    b.ne 9f
    ldrb w9, [x0, #LX_SPEC]
    cbz w9, 9f
    ldrh w9, [x0, #LX_BITS]
    tst w9, #LXB_TRAP
    b.eq 9f
    ldr w9, [x0, #EN_FLAGS]
    tbz w9, #0, 9f                      ; EF2_ALIVE
    tst w9, #EF2_PERSIST
    b.ne 1f
    ldr w10, [x0, #LX_TRAPT]
    add w10, w10, #1
    str w10, [x0, #LX_TRAPT]
    mov w11, #LIFETIME
    cmp w10, w11
    b.le 1f
    b _ent_remove
1:  ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    mov w11, #(TIF_PRESENT | TIF_ALIVE | TIF_SPECTATOR)
    and w10, w10, w11
    cmp w10, #(TIF_PRESENT | TIF_ALIVE)
    b.ne 9f
    ldr x10, [x9, #PV_LEVEL]
    ldr x11, [x0, #EN_LEVEL]
    cmp x10, x11
    b.ne 9f
    add x9, x9, #PV_POS
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    ldp d3, d4, [x0, #EN_POS]
    ldr d5, [x0, #EN_POS+16]
    fsub d0, d3, d0
    fsub d1, d4, d1
    fsub d2, d5, d2
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    mov w9, #100
    scvtf d1, w9
    fcmp d0, d1
    b.pl 9f
    ADR x9, tr_sprung
    ldr w10, [x9]
    cmp w10, #MAXTRAPS
    b.hs 9f
    add w11, w10, #1
    str w11, [x9]
    add x9, x9, #8
    str x0, [x9, w10, uxtw #3]
9:  ret

; Lspring(LVL*, EN *horse): SkeletonTrapGoal.tick: a bolt that harms nobody, a rider, and three more of both
Lspring:
    ENTER
    mov x19, x0
    mov x20, x1
    ldrh w9, [x20, #LX_BITS]
    and w9, w9, #~LXB_TRAP
    strh w9, [x20, #LX_BITS]
    ldr w9, [x20, #LD_FLAGS]
    orr w9, w9, #LDF_TAME
    str w9, [x20, #LD_FLAGS]
    mov x0, x20
    mov w1, #0
    bl _land_set_age
    ldp d8, d9, [x20, #EN_POS]
    ldr d10, [x20, #EN_POS+16]
    mov x0, x19
    mov w1, #1
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _bolt_spawn
    bl Lrider
    cbz x0, 9f
    ldr w1, [x0, #EN_ID]
    ldr w0, [x20, #EN_ID]
    bl _veh_link
    LFD d11, 0x3ff2604189374bc7         ; 1.1485
    mov w21, #3
1:  mov x0, x19
    LDG w1, tr_ids                      ; I_HORSE
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl Lplace
    cbz x0, 2f
    mov x22, x0
    bl Lfinish
    mov w9, #SHIELD
    strh w9, [x22, #LX_SHIELD]          ; its age is 0
    ldr w9, [x22, #LD_FLAGS]
    orr w9, w9, #LDF_TAME
    str w9, [x22, #LD_FLAGS]
    mov x0, x22
    mov w1, #0
    bl _land_set_age
    bl Lrider
    cbz x0, 2f
    ldr w1, [x0, #EN_ID]
    ldr w0, [x22, #EN_ID]
    bl _veh_link
    bl Ltriangle                        ; the first horse's random pushes the others apart
    ldr d1, [x22, #EN_VEL]
    fadd d0, d1, d0
    str d0, [x22, #EN_VEL]
    bl Ltriangle
    ldr d1, [x22, #EN_VEL+16]
    fadd d0, d1, d0
    str d0, [x22, #EN_VEL+16]
2:  subs w21, w21, #1
    b.ne 1b
9:  LEAVE

; Ltriangle(x20 EN *horse, d11 spread) -> d0: RandomSource.triangle(0, spread)
Ltriangle:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    add x0, x20, #EN_RNG
    bl _lr_double
    str d0, [sp, #16]
    add x0, x20, #EN_RNG
    bl _lr_double
    ldr d1, [sp, #16]
    fsub d0, d1, d0
    fmul d0, d11, d0
    ldp x29, x30, [sp], #32
    ret

; Lfinish(x0 EN*, x19 LVL*): it stays, and finalizeSpawn for what a trap brings
Lfinish:
    ldr w9, [x0, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x0, #EN_FLAGS]
    mov x1, x19
    mov w2, #RSN_TRIGGERED
    mov x3, #0
    b _spawn_finalize_any

; Lrider(x19 LVL*, d8-d10 where) -> x0 EN* or 0: SkeletonTrapGoal.createSkeleton: an iron helmet unless it wears
; something, and enchantments on both the bow and the helmet, in place of those it came with
Lrider:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x20, x21, [sp, #16]
    str d11, [sp, #32]
    mov x0, x19
    ADR x9, tr_ids
    ldr w1, [x9, #I_SKELETON]
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl Lplace
    cbz x0, 9f
    mov x20, x0
    bl Lfinish
    mov x0, x20
    mov w1, #SHIELD
    bl _hostile_shield
    LDW w9, x20, (EN_EQUIP + 5*SK_SIZE + SK_COUNT)
    cmp w9, #0
    b.gt 1f
    add x0, x20, #EN_EQUIP + 5*SK_SIZE
    ADR x9, tr_ids
    ldr w1, [x9, #I_HELMET]
    mov w2, #1
    bl _item_set
1:  add x0, x20, #EN_EQUIP
    bl Lplain
    add x0, x20, #EN_EQUIP + 5*SK_SIZE
    bl Lplain
    fcvtms w1, d8
    fcvtms w2, d9
    fcvtms w3, d10
    mov x0, x19
    bl _spawn_difficulty
    bl _spawn_special
    fmov s11, s0
    add x0, x20, #EN_EQUIP
    bl Lenchant
    add x0, x20, #EN_EQUIP + 5*SK_SIZE
    bl Lenchant
    mov x0, x20
9:  ldp x20, x21, [sp, #16]
    ldr d11, [sp, #32]
    ldp x29, x30, [sp], #48
    ret
; Lplain(SK*): the same item without what finalizeSpawn put on it; its wear stays
Lplain:
    ldp w1, w2, [x0, #SK_ITEM]
    cmp w2, #0
    b.le 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr w9, [x0, #SK_DAMAGE]
    stp x0, x9, [sp, #16]
    bl _item_set
    ldp x0, x9, [sp, #16]
    str w9, [x0, #SK_DAMAGE]
    ldp x29, x30, [sp], #32
1:  ret
; Lenchant(SK*, x19 LVL*, s11 special): draws from the level's random. An empty hand draws nothing
Lenchant:
    ldr w9, [x0, #SK_COUNT]
    cmp w9, #0
    b.le 1f
    add x1, x19, #LVL_RNG
    fmov s0, s11
    mov w2, #0                          ; ME_SPAWN
    b _mobench
1:  ret
