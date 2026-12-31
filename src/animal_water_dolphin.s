; The dolphin: what is its own alone, and two goals of the animals that breathe air under water. Ported from
; reference/horizon crates/horizon-client/src/mobs: dolphin.rs, aquatic.rs, goals.rs (BreathAir, TryFindWater), ambient.rs,
; finalize.rs, entity_nbt.rs; src/game/mobs/creatures/mod.rs and horizon-gameplay/src/foxes.rs (its items).
; Ageing, saving and clicks go through animal_water.s, which calls the functions here from its row.
.set AWATER_DEFS_ONLY, 1
.include "../animal_water.s"

.set DO_FISH, W_U               ; u32 GotFish: it was fed and will lead the way
.set DO_MOIST, W_U+4            ; i32 Moistness
.set DO_AIR, W_U+8              ; i32 its air before the tick
.set WDF_PICKUP, 0x40000        ; CanPickUpLoot, where entsave.s reads it (LDF_PICKUP of animal_land.s)
.set UD_HOME, AI_USER           ; i32[3] the treasure
.set UD_HAS, AI_USER+12         ; u32 there is one
.set DO_MAXAIR, 4800
.set DO_WET, 2400
.set PB_FLAGS, 1                ; path.s
.set PBF_LAND, 1
.set PBF_FWATER, 8
.set PBF_FLAVA, 16
.set PBF_AIR, 32
.set TIF_SWIM, 512              ; PV_FLAGS, set by alive.s: the player swims
.set WPT_DOLPHIN, 4             ; _awater_pt_fn
.set VC_BOAT, 1                 ; vehicle.s
.set IE_THROWER, EN_EXTRA       ; itement.s
.set IE_BITS, EN_DATA0+4
.comm _veh_kind,1024,2          ; vehicle.s: by entity type

.globl _awater_grace_fn         ; set by alive.s: fn(w0 ticks): dolphin's grace for the player
.zerofill __DATA,__bss,_awater_grace_fn,8,3
.zerofill __DATA,__bss,Lx,32,3
.set X_DRYOUT, 0                ; damage type
.set X_WATER, 4                 ; sounds: its call in water, bite, jump, play, eat
.set X_ATTACK, 8
.set X_JUMP, 12
.set X_PLAY, 16
.set X_EAT, 20
.set X_TJUMP, 24                ; block tag blocks_dolphin_jump
.set X_ITEM, 28                 ; entity type item
.zerofill __DATA,__bss,Lguardians,12,2
.zerofill __DATA,__bss,Lnautili,12,2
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

.section __DATA,__const
.p2align 3
.globl _dol_ai
_dol_ai:
    .quad Lg_dolphin, Lt_dolphin
    .long SPF_SWIMGRAV | SPF_BREACH, NAV_WATER, MV_SWIM, LK_SWIM
    .float 85, 10, 0.02, 0.1, 10
    .float 1, 1                 ; it turns its whole body
    .space SP_MALUS - SP_HEADY - 4
    .quad Lm_water, Lbite
    .space SP_SPARES - SP_HURT - 8
    .quad Lspares
    .space SP_SIZE - SP_SPARES - 8
Lm_water:
    .long PT_WATER
    .float 0
    .long -1, 0
Lg_dolphin:                     ; the order of registration counts
    GOAL 0, _gl_breath_air
    GOAL 0, _gl_find_water
    GOAL 1, _gl_dol_treasure
    GOAL 2, _gl_dol_player
    GOAL 4, _gl_stroll, Lp_swim
    GOAL 4, _gl_look_around
    GOAL 5, _gl_look_player, Lp_look
    GOAL 5, _gl_dol_jump
    GOAL 6, _gl_melee, Lp_melee
    GOAL 7, _gl_dol_item
    GOAL 8, _gl_dol_play
    GOAL 8, _gl_dol_ridden, Lp_boat
    GOAL 8, _gl_dol_ridden, Lp_nautilus
    GOAL 9, _gl_avoid, Lp_avoid
    GOALS_END
Lt_dolphin:
    GOAL 1, _gl_hurt_by, Lp_hurt
    GOALS_END
Lp_swim: .double 1.0
    .long 10, GSTF_SWIM
    .quad 0, 0, 0
Lp_look: .float 6, 0
    .quad 0, 0
Lp_melee: .quad 0x3ff3333340000000  ; 1.2f
    .long GMLF_FOLLOW, 0
    .quad 0, 0
Lp_avoid: .double 1.0, 1.0
    .float 8
    .long 0
    .quad Lguardians, 0, 0
Lp_hurt: .long 1, 0
    .quad Lguardians, 0, Lgrown
Lp_boat: .long 0
Lp_nautilus: .long 1
Lcols:  .byte 0, 0, 0, -1, 1, 0, 0, 1, -1, 0    ; BlockPos.neighborColumn: x, z
Lsteps: .byte 0, 1, -1, 0, 0, -1, 1, 0          ; Direction.fromYRot: south, west, north, east
Lahead: .byte 0, 1, 4, 5, 6, 7
.p2align 3
Lnguard: .quad Lsg1, Lsg2, 0
Lnnaut: .quad Lsn1, Lsn2, 0
.section __TEXT,__cstring,cstring_literals
Lsg1: .asciz "minecraft:guardian"
Lsg2: .asciz "minecraft:elder_guardian"
Lsn1: .asciz "minecraft:nautilus"
Lsn2: .asciz "minecraft:zombie_nautilus"
.text
.p2align 2

; _dol_init(): ids by name, once
FN _dol_init
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    ADR x19, Lx
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:dry_out"
    bl _reg_find
    str w0, [x19, #X_DRYOUT]
.macro DSND text, off
    CSTR x0, "minecraft:entity.dolphin.\text"
    bl _snd_find
    str w0, [x19, #\off]
.endm
    DSND "ambient_water", X_WATER
    DSND "attack", X_ATTACK
    DSND "jump", X_JUMP
    DSND "play", X_PLAY
    DSND "eat", X_EAT
    mov w0, #0
    CSTR x1, "minecraft:blocks_dolphin_jump"
    bl _tag_find
    str w0, [x19, #X_TJUMP]
    CSTR x0, "minecraft:item"
    bl _ent_find
    str w0, [x19, #X_ITEM]
    ADR x0, Lguardians
    ADR x1, Lnguard
    bl _ai_types
    ADR x0, Lnautili
    ADR x1, Lnnaut
    bl _ai_types
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ================================================================ small helpers
; cell(x19 EN*, w1 x, w2 y, w3 z) -> w0 the PBF_* of that block
Lcell:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_get
    bl _path_rec
    ldrb w0, [x0, #PB_FLAGS]
    ldp x29, x30, [sp], #16
    ret
; feet(x0 EN*) -> w1 x, w2 y, w3 z. Leaf
Lfeet:
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    ret
; step(s0 yaw) -> w10 x, w11 z: Entity.getMotionDirection. Leaf
Lstep:
    FS s1, 0x42b40000               ; 90
    fdiv s0, s0, s1
    fmov s1, #0.5
    fadd s0, s0, s1
    fcvtms w9, s0
    and w9, w9, #3
    ADR x11, Lsteps
    add x11, x11, w9, uxtw #1
    ldrsb w10, [x11]
    ldrsb w11, [x11, #1]
    ret
; dist2(x19 EN*, const f64 *at) -> d0. Leaf
Ldist2:
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp d3, d4, [x1]
    ldr d5, [x1, #16]
Lsum2:
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    ret
; mid2(x19 EN*, w1 x, w2 y, w3 z) -> d0 squared distance to the middle of that block. Leaf
Lmid2:
    fmov d6, #0.5
    scvtf d3, w1
    scvtf d4, w2
    scvtf d5, w3
    fadd d3, d3, d6
    fadd d4, d4, d6
    fadd d5, d5, d6
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    b Lsum2
; go(x19 EN*, w1 x, w2 y, w3 z, d3 speed): moveTo the corner of a block
Lgo:
    mov x0, x19
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    b _nav_move_to
; push(x19 EN*, s0 speed): moveRelative with its own input and one more move
Lpush:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    bl _ent_move_relative
    mov x0, x19
    bl _ent_move
    ldp x29, x30, [sp], #16
    ret
; first(x19 EN*, x1 pred fn(x19, x0 EN *it) -> w0, d0 sideways, d1 up and down) -> EN* or 0: the first entity to join of
; those that touch its box grown by that and that pred takes
.set FIRSTCAP, 200
Lfirst:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x20, x21, [sp, #16]
    stp x22, x23, [sp, #32]
    sub sp, sp, #(48 + FIRSTCAP*8)
    mov x20, x1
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
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    add x2, sp, #48
    mov w3, #FIRSTCAP
    bl _ent_in_box
    mov w21, w0
    add x22, sp, #48
1:  cbz w21, 8f
    sub w21, w21, #1
    ldr x23, [x22], #8
    mov x0, x23
    blr x20
    cbz w0, 1b
    mov x0, x23
    b 9f
8:  mov x0, #0
9:  sub sp, x29, #0
    ldp x20, x21, [sp, #16]
    ldp x22, x23, [sp, #32]
    ldp x29, x30, [sp], #48
    ret
; loose(x0 EN*) -> w0 1: an item that may be taken. Leaf
Lloose:
    ldr w9, [x0, #EN_TYPE]
    XID w10, X_ITEM
    ldr w11, [x0, #EN_FLAGS]
    MOV32 w12, (EF2_ALIVE | EF2_REMOVED)
    and w11, w11, w12
    ldr w12, [x0, #EN_PICKUP]
    cmp w9, w10
    ccmp w11, #EF2_ALIVE, #0, eq
    ccmp w12, #0, #0, eq
    cset w0, eq
    ret
; afloat(x19, x0 EN*) -> w0 1: Dolphin.ALLOWED_ITEMS: and it lies in water
Lafloat:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl Lloose
    cbz w0, 1f
    ldr x0, [sp, #16]
    bl Lfeet
    bl Lcell
    and w0, w0, #PBF_FWATER
1:  ldp x29, x30, [sp], #32
    ret
; toy(x19) -> EN* or 0: the first item floating within 8 blocks
Ltoy:
    ADR x1, Lafloat
    fmov d0, #8.0
    fmov d1, #8.0
    b Lfirst

; ================================================================ BreathAirGoal, TryFindWaterGoal
GOALDEF _gl_breath_air, GF_MOVE | GF_LOOK | GF_NOINT, Lair_use, 0, Lair_start, 0, Lair_tick
Lair_use:
    ldr w9, [x0, #EN_AIR]
    cmp w9, #140
    cset w0, lt
    ret
Lair_start:
    GBEG
    bl _nav_stop
    bl Lair_go
    LEAVE
Lair_tick:
    GBEG
    bl Lair_go
    FS s0, 0x3ca3d70a               ; 0.02
    bl Lpush
    LEAVE
; air_go(x19): to the first air of the five columns around it, each from below up to eight blocks above
Lair_go:
    ENTER
    mov x0, x19
    bl Lfeet
    mov w21, w1
    mov w22, w2
    mov w23, w3
    ADR x24, Lcols
    mov w25, #0
1:  mov w26, #0
2:  ldr x0, [x19, #EN_LEVEL]
    ldrsb w1, [x24]
    ldrsb w3, [x24, #1]
    add w1, w1, w21
    add w2, w22, w26
    add w3, w3, w23
    bl _ent_block
    mov w27, w1
    bl _path_rec
    ldrb w9, [x0, #PB_FLAGS]
    tst w9, #PBF_LAND
    b.eq 3f
    tst w9, #(PBF_FWATER | PBF_FLAVA)
    b.eq 4f
    tst w27, #(CB_BUBUP | CB_BUBDOWN)
    b.ne 4f
3:  add w26, w26, #1
    cmp w26, #8
    b.le 2b
    add x24, x24, #2
    add w25, w25, #1
    cmp w25, #5
    b.lo 1b
    mov w1, w21                     ; none: straight up
    ldr d0, [x19, #EN_POS+8]
    fmov d1, #8.0
    fadd d0, d0, d1
    fcvtms w2, d0
    mov w3, w23
    b 5f
4:  ldrsb w1, [x24]
    ldrsb w3, [x24, #1]
    add w1, w1, w21
    add w2, w22, w26
    add w3, w3, w23
5:  add w2, w2, #1
    fmov d3, #1.0
    bl Lgo
    LEAVE

; State: f64[3] where to
GOALDEF _gl_find_water, GF_MOVE, Lwat_use, Lwat_cont, Lwat_start, 0, 0
Lwat_use:
    GBEG
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.eq 8f
    tst w9, #EF2_INWATER
    b.ne 8f
    mov w23, #10
1:  mov w1, #20
    bl _aw_bound
    mov w24, w0
    mov w1, #8
    bl _aw_bound
    mov w25, w0
    mov w1, #20
    bl _aw_bound
    mov w26, w0
    mov x0, x19
    bl Lfeet
    add w24, w24, w1
    sub w24, w24, #10
    add w2, w2, #2
    sub w25, w2, w25
    add w26, w26, w3
    sub w26, w26, #10
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl Lcell
    tst w0, #PBF_FWATER
    b.ne 2f
    subs w23, w23, #1
    b.ne 1b
8:  mov w0, #0
    LEAVE
2:  scvtf d0, w24
    scvtf d1, w25
    scvtf d2, w26
    stp d0, d1, [x21]
    str d2, [x21, #16]
    mov w0, #1
    LEAVE
Lwat_cont:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _nav_done
    eor w0, w0, #1
    ldp x29, x30, [sp], #16
    ret
Lwat_start:
    ldp d0, d1, [x2]
    ldr d2, [x2, #16]
    fmov d3, #1.0
    b _nav_move_to

; ================================================================ DolphinSwimToTreasureGoal
; State: u32 stuck, i32 its age when the goal began: the answer to the search counts from the next tick on
GOALDEF _gl_dol_treasure, GF_MOVE | GF_LOOK | GF_NOINT, Ltr_use, Ltr_cont, Ltr_start, Ltr_stop, Ltr_tick
Ltr_use:
    ldr w9, [x0, #DO_FISH]
    ldr w10, [x0, #EN_AIR]
    cmp w10, #100
    ccmp w9, #0, #4, ge
    cset w0, ne
    ret
; arrived(x19, x20) -> w0 1: within 4 blocks of the treasure, at its own height
Larrived:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w9, [x20, #UD_HAS]
    cbz w9, 1f
    ldr w1, [x20, #UD_HOME]
    ldr w3, [x20, #UD_HOME+8]
    ldr d0, [x19, #EN_POS+8]
    fcvtms w2, d0
    bl Lmid2
    fmov d1, #16.0
    fcmp d0, d1
    cset w9, mi
1:  mov w0, w9
    ldp x29, x30, [sp], #16
    ret
Ltr_cont:
    GBEG
    ldr w9, [x20, #UD_HAS]
    ldr w10, [x21]
    cmp w9, #0
    ccmp w10, #0, #0, ne
    b.ne 8f
    ldr w9, [x19, #EN_AIR]
    cmp w9, #100
    b.lt 8f
    bl Larrived
    eor w0, w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
Ltr_start:
    GBEG 32
    ldr w9, [x19, #EN_AGE]
    stp wzr, w9, [x21]
    bl _nav_stop
    str wzr, [x20, #UD_HAS]
    mov x0, x19
    bl Lfeet
    stp w1, w2, [sp]
    str w3, [sp, #8]
    CSTR x0, "#minecraft:dolphin_located"
    mov x1, sp
    add x2, sp, #16
    mov w3, #50
    bl _loc_near
    cbz x0, 9f
    ldr x9, [sp, #16]
    ldr w10, [sp, #24]
    mov w11, #1
    add x12, x20, #UD_HOME
    str x9, [x12]
    stp w10, w11, [x12, #8]
    mov x0, x19
    mov w1, #38                     ; happy
    bl _awater_event
9:  LEAVE
Ltr_stop:
    GBEG
    ldr w9, [x20, #UD_HAS]
    cbz w9, 1f
    ldr w9, [x21]
    cbnz w9, 1f
    bl Larrived
    cbz w0, 9f
1:  str wzr, [x19, #DO_FISH]
9:  LEAVE
Ltr_tick:
    GBEG 64
    ldr w9, [x20, #UD_HAS]
    cbz w9, 9f
    ldr w9, [x21, #4]
    ldr w10, [x19, #EN_AGE]
    cmp w9, w10
    b.eq 9f
    ldr w9, [x20, #AI_FLAGS]
    tst w9, #AIF_HASTARGET
    b.eq 1f
    add x9, x20, #AI_NTARGET
    ldp w1, w2, [x9]
    ldr w3, [x9, #8]
    bl Lmid2
    FD d1, 0x4062000000000000       ; 144
    fcmp d0, d1
    b.mi 2f
1:  mov x0, x19
    bl _nav_done
    cbz w0, 9f
2:  add x9, x20, #UD_HOME           ; [sp] the treasure's middle, [sp, #24] the next place
    ldp w1, w2, [x9]
    ldr w3, [x9, #8]
    fmov d3, #0.5
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    stp d0, d1, [sp]
    str d2, [sp, #16]
    mov w1, #16
    mov w2, #1
    FD d0, 0x3fd921fb60000000       ; pi/8, an f32 widened
    bl Ltowards
    cbnz w0, 3f
    mov w1, #8
    mov w2, #4
    FD d0, 0x3ff921fb60000000       ; pi/2
    bl Ltowards
    cbz w0, 8f
3:  ldp d0, d1, [sp, #24]
    ldr d2, [sp, #40]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    bl Lcell
    tst w0, #PBF_FWATER
    b.ne 4f
    mov w1, #8
    mov w2, #5
    FD d0, 0x3ff921fb60000000
    bl Ltowards
    cbz w0, 8f
4:  mov x0, x19
    ldp d0, d1, [sp, #24]
    ldr d2, [sp, #40]
    fmov s3, #21.0                  ; getMaxHeadYRot + 20
    fmov s4, #1.0
    bl _ai_look_speed
    mov x0, x19
    ldp d0, d1, [sp, #24]
    ldr d2, [sp, #40]
    FD d3, 0x3ff4cccccccccccd       ; 1.3
    bl _nav_move_to
    ldr x20, [x19, #EN_LEVEL]
    mov w1, #40
    bl _aw_lbound
    cbnz w0, 9f
    mov x0, x19
    mov w1, #38
    bl _awater_event
    b 9f
8:  mov w9, #1
    str w9, [x21]
9:  LEAVE
; towards(w1 h, w2 v, d0 angle), within tick -> w0
Ltowards:
    mov x0, x19
    add x3, sp, #0
    add x4, sp, #24
    b _ai_rand_towards

; ================================================================ DolphinSwimWithPlayerGoal
; State: u32 there is a player
GOALDEF _gl_dol_player, GF_MOVE | GF_LOOK, Lpl_use, Lpl_cont, Lpl_start, Lpl_stop, Lpl_tick
; swims(x19) -> w0 1, d0 squared distance: the player swims in this level. Leaf but for Ldist2
Lswims:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    mov w0, #0
    tst w10, #TIF_PRESENT
    b.eq 1f
    ldr x11, [x9, #PV_LEVEL]
    ldr x12, [x19, #EN_LEVEL]
    cmp x11, x12
    b.ne 1f
    ubfx w0, w10, #9, #1            ; TIF_SWIM
    add x1, x9, #PV_POS
    bl Ldist2
1:  ldp x29, x30, [sp], #16
    ret
Lpl_use:
    GBEG
    str wzr, [x21]
    bl Lswims
    cbz w0, 8f
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    mov w11, #(TIF_ALIVE | TIF_SPECTATOR | TIF_HIDDEN)
    and w10, w10, w11
    cmp w10, #TIF_ALIVE
    b.ne 8f
    ldr d1, [x9, #PV_VIS]           ; ten blocks, less for one that hides
    fmov d2, #1.0
    fcmp d1, #0.0
    fcsel d1, d2, d1, eq
    fmov d2, #10.0
    fmul d1, d1, d2
    fmov d2, #2.0
    fmaxnm d1, d1, d2
    fmul d1, d1, d1
    fcmp d0, d1
    b.gt 8f
    ldr x9, [x19, #EN_TARGET]
    cmp x9, #1
    b.eq 8f
    mov w0, #1
    str w0, [x21]
    LEAVE
8:  mov w0, #0
    LEAVE
Lpl_cont:
    GBEG
    bl Lswims
    ldr w9, [x21]
    and w0, w0, w9
    FD d1, 0x4070000000000000       ; 256
    fcmp d0, d1
    cset w9, mi
    and w0, w0, w9
    LEAVE
Lpl_start:
    ldr w9, [x2]
    cbz w9, 1f
Lgrace:                             ; 100 ticks of dolphin's grace
    ADR x9, _awater_grace_fn
    ldr x9, [x9]
    mov w0, #100
    cbz x9, 1f
    br x9
1:  ret
Lpl_stop:
    str wzr, [x2]
    b _nav_stop
Lpl_tick:
    GBEG
    ldr w9, [x21]
    cbz w9, 9f
    bl Lswims
    mov w23, w0
    fmov d8, d0
    ADR x22, _ai_player
    ldr w9, [x22, #PV_FLAGS]
    tst w9, #TIF_PRESENT
    b.eq 9f
    mov x0, x19
    ldr d0, [x22, #PV_POS]
    ldr d1, [x22, #PV_EYEY]
    ldr d2, [x22, #PV_POS+16]
    fmov s3, #21.0
    fmov s4, #1.0
    bl _ai_look_speed
    fmov d1, #6.25
    fcmp d8, d1
    b.pl 1f
    mov x0, x19
    bl _nav_stop
    b 2f
1:  mov x0, x19
    mov x1, #1
    mov w2, #1
    fmov d0, #4.0
    bl _nav_move_who
2:  cbz w23, 9f
    mov w1, #6
    bl _aw_bound
    cbnz w0, 9f
    bl Lgrace
9:  LEAVE

; ================================================================ DolphinJumpGoal
; State: u32 it was in the water
GOALDEF _gl_dol_jump, GF_MOVE | GF_JUMP | GF_NOINT, Lju_use, Lju_cont, Lju_start, Lju_stop, Lju_tick
Lju_use:
    GBEG
    mov w1, #5
    bl _aw_bound
    cbnz w0, 8f
    ldr s0, [x19, #EN_YAW]
    bl Lstep
    mov w23, w10
    mov w24, w11
    ADR x25, Lahead
    mov w26, #6
1:  ldrb w27, [x25], #1             ; clear water there, and two blocks of air above
    mov x0, x19
    bl Lfeet
    madd w1, w23, w27, w1
    madd w3, w24, w27, w3
    stp w1, w3, [x21, #8]
    str w2, [x21, #16]
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_get
    mov w28, w0
    bl _path_rec
    ldrb w9, [x0, #PB_FLAGS]
    tst w9, #PBF_FWATER
    b.eq 8f
    mov w0, w28
    bl _st_rec
    ldrh w1, [x0]                   ; ST_BLOCK
    XID w0, X_TJUMP
    bl _tag_has
    cbnz w0, 8f
.irp n, 1, 2
    ldp w1, w3, [x21, #8]
    ldr w2, [x21, #16]
    add w2, w2, #\n
    bl Lcell
    tst w0, #PBF_AIR
    b.eq 8f
.endr
    subs w26, w26, #1
    b.ne 1b
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
Lju_cont:
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.ne 8f
    tst w9, #EF2_INWATER
    b.eq 7f
    ldr d0, [x0, #EN_VEL+8]
    fmul d0, d0, d0
    FD d1, 0x3f9eb851e0000000       ; 0.03f
    fcmp d0, d1
    b.ge 7f
    ldr s0, [x0, #EN_PITCH]
    fcmp s0, #0.0
    b.eq 7f
    fabs s0, s0
    fmov s1, #10.0
    fcmp s0, s1
    b.ge 7f
8:  mov w0, #0
    ret
7:  mov w0, #1
    ret
Lju_start:
    GBEG
    ldr s0, [x19, #EN_YAW]
    bl Lstep
    scvtf d3, w10
    scvtf d4, w11
    FD d5, 0x3fe3333333333333       ; 0.6
    fmul d3, d3, d5
    fmul d4, d4, d5
    FD d5, 0x3fe6666666666666       ; 0.7
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    fadd d0, d0, d3
    fadd d1, d1, d5
    fadd d2, d2, d4
    stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
    mov x0, x19
    bl _nav_stop
    LEAVE
Lju_stop:
    str wzr, [x0, #EN_PITCH]
    ret
Lju_tick:
    GBEG
    ldr w9, [x21]
    cbnz w9, 1f
    mov x0, x19
    bl Lfeet
    bl Lcell
    ubfx w0, w0, #3, #1             ; PBF_FWATER
    str w0, [x21]
    cbz w0, 1f
    mov x0, x19
    XID w1, X_JUMP
    fmov s0, #1.0
    fmov s1, #1.0
    bl _aw_play
1:  ldp d8, d9, [x19, #EN_VEL]      ; it lies along its flight
    ldr d10, [x19, #EN_VEL+16]
    ldr s11, [x19, #EN_PITCH]
    fmul d0, d9, d9
    FD d1, 0x3f9eb851e0000000
    fcmp d0, d1
    b.pl 2f
    fcmp s11, #0.0
    b.eq 2f
    fneg s0, s11                    ; Mth.rotLerp to level
    FS s1, 0x43b40000
    bl _fmodf
    FS s1, 0x43b40000
    FS s2, 0x43340000
    fcmp s0, s2
    b.lt 11f
    fsub s0, s0, s1
11: fneg s2, s2
    fcmp s0, s2
    b.pl 12f
    fadd s0, s0, s1
12: FS s1, 0x3e4ccccd               ; 0.2
    fmul s0, s1, s0
    fadd s0, s11, s0
    str s0, [x19, #EN_PITCH]
    b 9f
2:  fmul d1, d8, d8
    fmul d2, d10, d10
    fadd d3, d1, d0
    fadd d3, d3, d2
    fsqrt d3, d3
    FD d4, 0x3ee4f8b580000000       ; 1e-5f
    fcmp d3, d4
    b.ls 9f
    fadd d1, d1, d2
    fsqrt d1, d1
    fneg d0, d9
    bl _atan2                       ; Math.atan2, not the table
    FS s1, 0x42652ee0               ; Mth.RAD_TO_DEG
    fcvt d1, s1
    fmul d0, d0, d1
    fcvt s0, d0
    str s0, [x19, #EN_PITCH]
9:  LEAVE

; ================================================================ its toys
; drop(x19) -> w0 1: Dolphin.ItemGoal.dropItem: thrown from its eye the way it faces
Ldrop:
    ENTER
    ldr w9, [x19, #EN_EQUIP + SK_ITEM]
    cbz w9, 8f
    bl _aw_float
    FS s1, 0x40c90fdb               ; 2 pi
    fmul s8, s0, s1
    bl _aw_float
    FS s1, 0x3ca3d70a               ; 0.02
    fmul s9, s1, s0
    FS s2, 0x3c8efa35               ; pi/180
    ldp s0, s1, [x19, #EN_YAW]      ; and the pitch
    fmul s10, s0, s2
    fmul s11, s1, s2
.macro TRIGF out, fn, in
    fcvt d0, \in
    bl \fn
    fmov \out, s0
.endm
    TRIGF s12, _jm_sin, s10
    TRIGF s13, _jm_cos, s10
    TRIGF s14, _jm_sin, s11
    TRIGF s15, _jm_cos, s11
    TRIGF s10, _jm_cos, s8
    TRIGF s11, _jm_sin, s8
    FS s1, 0x3e99999a               ; 0.3
    fneg s12, s12
    fmul s12, s1, s12
    fmul s12, s12, s15
    fmul s10, s10, s9
    fadd s12, s12, s10
    fmul s14, s1, s14
    fmov s2, #1.5
    fmul s14, s14, s2
    fmul s13, s1, s13
    fmul s13, s13, s15
    fmul s11, s11, s9
    fadd s13, s13, s11
    fcvt d8, s1
    mov x0, x19
    bl _ent_eye_y
    fsub d1, d0, d8
    ldr d0, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr x0, [x19, #EN_LEVEL]
    add x1, x19, #EN_EQUIP
    bl _ent_drop
    cbz x0, 1f
    fcvt d0, s12
    fcvt d1, s14
    fcvt d2, s13
    stp d0, d1, [x0, #EN_VEL]
    str d2, [x0, #EN_VEL+16]
    mov w9, #40
    str w9, [x0, #EN_PICKUP]
    ldr q0, [x19, #EN_UUID]
    str q0, [x0, #IE_THROWER]
    ldr w9, [x0, #IE_BITS]
    orr w9, w9, #1
    str w9, [x0, #IE_BITS]
1:  add x0, x19, #EN_EQUIP
    bl _item_clear
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; Dolphin.MoveToItemGoal. State: i64 the time until which it rests
GOALDEF _gl_dol_item, GF_MOVE, Lit_use, 0, Lit_start, Lit_stop, Lit_tick
Lit_use:
    GBEG
    ldr x9, [x21]
    ldr x10, [x19, #EN_LEVEL]
    ldr x10, [x10, #LVL_TIME]
    cmp x9, x10
    b.gt 8f
    bl Ltoy
    cmp x0, #0
    cset w0, ne
    LEAVE
8:  mov w0, #0
    LEAVE
Lit_start:
    GBEG
    bl Lit_go
    cbz w0, 1f
    mov x0, x19
    XID w1, X_PLAY
    fmov s0, #1.0
    fmov s1, #1.0
    bl _aw_play
1:  str xzr, [x21]
    LEAVE
Lit_tick:
    GBEG
    bl Lit_go
    LEAVE
Lit_go:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Ltoy
    cbz x0, 1f
    mov x1, x0
    mov x0, x19
    mov w2, #0
    FD d0, 0x3ff3333340000000       ; 1.2f
    bl _nav_move_who
    mov w0, #1
1:  ldp x29, x30, [sp], #16
    ret
Lit_stop:
    GBEG
    bl Ldrop
    cbz w0, 9f
    mov w1, #100
    bl _aw_bound
    ldr x9, [x19, #EN_LEVEL]
    ldr x9, [x9, #LVL_TIME]
    add x9, x9, w0, uxtw
    str x9, [x21]
9:  LEAVE

; Dolphin.PlayWithItemsGoal
GOALDEF _gl_dol_play, 0, Lplay_use, 0, 0, Lplay_drop, Lplay_drop
Lplay_use:
    ldr w9, [x0, #EN_EQUIP + SK_ITEM]
    cmp w9, #0
    cset w0, ne
    ret
Lplay_drop:
    GBEG
    bl Ldrop
    LEAVE

; loot(x19): Mob.aiStep and Dolphin.pickUpItem: with an empty mouth it takes the first whole stack in its box grown by one
; sideways
Lloot:
    ldr w9, [x19, #EN_EQUIP + SK_ITEM]
    cbnz w9, 1f
    ldr w9, [x19, #W_DFLAGS]
    tst w9, #WDF_PICKUP
    b.eq 1f
    ADR x9, _ai_world
    ldr w9, [x9, #AW_FLAGS]
    tst w9, #AWF_GRIEF
    b.ne 2f
1:  ret
2:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x20, [sp, #16]
    ADR x1, Lloose
    fmov d0, #1.0
    movi d1, #0
    bl Lfirst
    cbz x0, 9f
    mov x20, x0
    add x0, x19, #EN_EQUIP
    add x1, x20, #EN_STACK
    bl _item_copy
    mov x0, x19
    mov w1, #0
    fmov s0, #2.0                   ; it always falls out again
    bl _gear_set_chance
    mov x0, x20
    bl _ent_remove
9:  ldr x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ================================================================ FollowPlayerRiddenEntityGoal
; Parameters: u32 0 a boat, 1 a nautilus. State: u32 following, i32 ticks to the next look, u32 it leads
GOALDEF _gl_dol_ridden, 0, Lri_use, Lri_cont, Lri_start, Lri_stop, Lri_tick
; rides(x19, x22) -> x0 EN *what the player rides of that kind, or 0; w1 1 when it moves
Lrides:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    tst w10, #TIF_PRESENT
    b.eq 8f
    ldr w0, [x9, #PV_VEHICLE]
    cbz w0, 8f
    ldr x10, [x9, #PV_LEVEL]
    ldr x11, [x19, #EN_LEVEL]
    cmp x10, x11
    b.ne 8f
    bl _ent_by_id
    cbz x0, 8f
    ldr w9, [x0, #EN_TYPE]
    ldr w10, [x22]
    cbnz w10, 1f
    cmp w9, #256
    b.hs 8f
    ADR x10, _veh_kind
    ldr w10, [x10, w9, uxtw #2]
    tst w10, #VC_BOAT
    b.eq 8f
    b 2f
1:  ADR x10, Lnautili
    ldp w11, w12, [x10]
    ldr w13, [x10, #8]
    cbz w11, 8f
    cmp w9, w12
    ccmp w9, w13, #4, ne
    b.ne 8f
2:  ldr d0, [x0, #EN_VEL]
    ldr d1, [x0, #EN_VEL+16]
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fsqrt d0, d0
    FD d1, 0x3ee4f8b588e368f1       ; 1e-5
    fcmp d0, d1
    cset w1, gt
    b 9f
8:  mov x0, #0
    mov w1, #0
9:  ldp x29, x30, [sp], #16
    ret
Lri_use:
    GBEG
    bl Lrides
    cbz w1, 8f
    ldr w9, [x21]
    cbnz w9, 7f
    ldp d0, d1, [x19, #EN_POS]      ; within 5 blocks, box to box
    ldr d2, [x19, #EN_POS+16]
    ldp s3, s4, [x19, #EN_WIDTH]
    ldp d5, d6, [x0, #EN_POS]
    ldr d7, [x0, #EN_POS+16]
    ldp s16, s17, [x0, #EN_WIDTH]
    fadd s3, s3, s16
    fcvt d3, s3
    fmov d16, #0.5
    fmul d3, d3, d16
    fmov d18, #5.0
    fadd d3, d3, d18                ; the most between the middles
    fabd d0, d0, d5
    fabd d2, d2, d7
    fcmp d0, d3
    b.pl 8f
    fcmp d2, d3
    b.pl 8f
    fcvt d4, s4
    fcvt d17, s17
    fadd d4, d4, d18
    fadd d4, d4, d1
    fcmp d6, d4                     ; its floor below our ceiling
    b.pl 8f
    fadd d6, d6, d17
    fsub d1, d1, d18
    fcmp d6, d1
    b.ls 8f
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
Lri_cont:
    GBEG
    bl Lrides
    ldr w9, [x21]
    and w0, w1, w9
    LEAVE
Lri_start:
    GBEG
    bl Lrides
    cmp x0, #0
    cset w0, ne
    stp w0, wzr, [x21]
    str wzr, [x21, #8]
    LEAVE
Lri_stop:
    str wzr, [x2]
    ret
Lri_tick:
    GBEG
    bl Lrides
    cbz x0, 9f
    ldr w9, [x21, #8]
    FS s0, 0x3c75c28f               ; 0.015
    FS s1, 0x3c23d70a               ; 0.01 in front
    cmp w9, #0
    fcsel s0, s1, s0, ne
    bl Lpush
    ldr w9, [x21, #4]
    sub w9, w9, #1
    str w9, [x21, #4]
    cmp w9, #0
    b.gt 9f
    mov w9, #5
    str w9, [x21, #4]
    ADR x23, _ai_player
    ldr s0, [x23, #PV_YAW]
    bl Lstep
    ldp d0, d1, [x23, #PV_POS]
    ldr d2, [x23, #PV_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    sub w2, w2, #1
    ldr w9, [x21, #8]
    mov w12, #-1                    ; the block behind the player, then ten ahead
    mov w13, #10
    cmp w9, #0
    csel w12, w13, w12, ne
    madd w1, w10, w12, w1
    madd w3, w11, w12, w3
    fmov d3, #1.0
    bl Lgo
    add x1, x23, #PV_POS
    bl Ldist2
    ldr w9, [x21, #8]
    cbnz w9, 1f
    fmov d1, #16.0
    fcmp d0, d1
    b.pl 9f
    mov w10, #1
    stp wzr, w10, [x21, #4]
    b 9f
1:  FD d1, 0x4062000000000000       ; 144
    fcmp d0, d1
    b.le 9f
    str xzr, [x21, #4]
9:  LEAVE

; ================================================================ the animal
; spares(EN*, who) -> w0 1: a young one attacks nobody
Lspares:
    ldr w9, [x0, #W_AGE]
    lsr w0, w9, #31
    ret
; grown(EN*, EN *other) -> w0 1: and is not called to help
Lgrown:
    ldr w9, [x1, #W_AGE]
    mvn w9, w9
    lsr w0, w9, #31
    ret
; bite(EN*, who) -> w0 1
Lbite:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _awater_bite
    cbz w0, 1f
    ldr x0, [sp, #16]
    XID w1, X_ATTACK
    fmov s0, #1.0
    fmov s1, #1.0
    bl _aw_play
    mov w0, #1
1:  ldp x29, x30, [sp], #32
    ret

; _dol_new(x19 EN*)
FN _dol_new
    mov w9, #DO_MAXAIR
    str w9, [x19, #EN_AIR]
    str w9, [x19, #E_AIRMAX]
    mov w10, #DO_WET
    STPO w10, w9, x19, DO_MOIST     ; and DO_AIR
    ldr w9, [x19, #W_DFLAGS]
    orr w9, w9, #WDF_PICKUP
    str w9, [x19, #W_DFLAGS]
    ret
; _dol_tick(EN*): what air it has, for _dol_pre
FN _dol_tick
    ldr w9, [x0, #EN_AIR]
    str w9, [x0, #DO_AIR]
    ret
; _dol_pre(EN*): Dolphin.increaseAirSupply: one breath fills it up. Then its AI
FN _dol_pre
    ldr w9, [x0, #EN_AIR]
    ldr w10, [x0, #DO_AIR]
    mov w11, #DO_MAXAIR
    cmp w9, w10
    csel w9, w11, w9, gt
    str w9, [x0, #EN_AIR]
    b _ai_step

; _dol_post(EN*): Dolphin.tick: out of water it dries, and hops about on the ground; its trail
FN _dol_post
    ldr w9, [x0, #E_PF]
    tst w9, #PF_NOAI
    b.eq 1f
    mov w9, #DO_MAXAIR
    str w9, [x0, #EN_AIR]
0:  ret
1:  ldr w9, [x0, #EN_FLAGS]
    tbz w9, #0, 0b
    ENTER 32
    mov x19, x0
    tst w9, #EF2_INWATER
    b.ne 2f
    bl _ent_in_rain
    cbnz w0, 2f
    ldr w9, [x19, #DO_MOIST]
    sub w9, w9, #1
    str w9, [x19, #DO_MOIST]
    cmp w9, #0
    b.gt 11f
    mov x0, x19
    XID w1, X_DRYOUT
    fmov s0, #1.0
    mov x2, #0
    bl _ent_hurt
11: ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.eq 3f
    bic w9, w9, #EF2_GROUND
    str w9, [x19, #EN_FLAGS]
    bl Lhop1
    fmov d8, d0
    bl Lhop1
    ldp d1, d2, [x19, #EN_VEL]
    ldr d3, [x19, #EN_VEL+16]
    fmov d4, #0.5
    fadd d1, d1, d8
    fadd d2, d2, d4
    fadd d3, d3, d0
    stp d1, d2, [x19, #EN_VEL]
    str d3, [x19, #EN_VEL+16]
    bl _aw_float
    FS s1, 0x43b40000               ; 360
    fmul s0, s0, s1
    str s0, [x19, #EN_YAW]
    b 3f
2:  mov w9, #DO_WET
    str w9, [x19, #DO_MOIST]
3:  bl Lloot
    ldr w9, [x19, #EN_FLAGS]        ; the trail: fast in water
    tst w9, #EF2_ALIVE
    b.eq 9f
    tst w9, #EF2_INWATER
    b.eq 9f
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    FD d1, 0x3f9eb851eb851eb8       ; 0.03
    fcmp d0, d1
    b.ls 9f
    mov x0, sp
    ldr s0, [x19, #EN_PPITCH]
    ldr s1, [x19, #EN_PHEADYAW]
    bl _jm_look
    ldr s0, [x19, #EN_YAW]
    FS s1, 0x3c8efa35               ; pi/180
    fmul s10, s0, s1
    fcvt d0, s10
    bl _jm_cos
    FS s1, 0x3e99999a               ; 0.3
    fmul s0, s0, s1
    fcvt d8, s0
    fcvt d0, s10
    bl _jm_sin
    FS s1, 0x3e99999a
    fmul s0, s0, s1
    fcvt d9, s0
    bl _aw_float
    FS s1, 0x3f333333               ; 0.7
    fmul s0, s0, s1
    FS s1, 0x3f99999a               ; 1.2
    fsub s0, s1, s0
    fcvt d0, s0
    ldp d1, d2, [sp]
    ldr d3, [sp, #16]
    fmul d1, d1, d0
    fmul d3, d3, d0
    ldp d10, d11, [x19, #EN_POS]
    ldr d12, [x19, #EN_POS+16]
    fsub d10, d10, d1
    fsub d11, d11, d2
    fsub d12, d12, d3
    ADR x20, _awater_pt_fn
    ldr x20, [x20]
    cbz x20, 9f
    mov w21, #4
4:  mov w0, #WPT_DOLPHIN
    fadd d0, d10, d8
    fmov d1, d11
    fadd d2, d12, d9
    movi d3, #0
    movi d4, #0
    movi d5, #0
    blr x20
    fneg d8, d8
    fneg d9, d9
    subs w21, w21, #1
    b.ne 4b
9:  LEAVE
Lhop1:                              ; -> d0: (f * 2 - 1) * 0.2
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _aw_float
    fadd s0, s0, s0
    fmov s1, #1.0
    fsub s0, s0, s1
    FS s1, 0x3e4ccccd
    fmul s0, s0, s1
    fcvt d0, s0
    ldp x29, x30, [sp], #16
    ret

; _dol_travel(EN*): Dolphin.travelInWater: at its own speed, sinking a little while it is after nobody
FN _dol_travel
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.ne 1f
    b _ax_travel
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _ax_travel
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ldr x9, [x0, #EN_TARGET]
    cbnz x9, 2f
    FD d1, 0x3f747ae147ae147b       ; 0.005
    ldr d0, [x0, #EN_VEL+8]
    fsub d0, d0, d1
    str d0, [x0, #EN_VEL+8]
2:  ret

; _dol_call(EN*) -> w1: its ambient sound
FN _dol_call
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.eq 1f
    XID w1, X_WATER
1:  ret

; _dol_finalize: see _awater_finalize_g: a later one of a pack is young one time in ten
FN _dol_finalize
    mov w9, #DO_MAXAIR
    str w9, [x19, #EN_AIR]
    str wzr, [x19, #EN_PITCH]
    cbnz w22, 1f
    MOV32 w9, 0x3dcccccd
    str w9, [x21, #WG_CHANCE]
1:  b _aw_fin_age

; _dol_click(x19 EN*, w22 item) -> w0 PR_CONSUMED or -1: Dolphin.mobInteract: a fish
FN _dol_click
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, w22
    bl _awater_food
    cbz w0, 8f
    mov x0, x19
    XID w1, X_EAT
    fmov s0, #1.0
    fmov s1, #1.0
    bl _aw_play
    ldr w9, [x19, #W_AGE]
    ldr w10, [x19, #W_BITS]
    tbz w9, #31, 1f
    tst w10, #WB_LOCKED
    b.ne 1f
    neg w0, w9                      ; a young one grows by a tenth
    bl _awater_tenth
    mov w1, w0
    mov x0, x19
    bl _awater_age_up
    b 2f
1:  mov w9, #1
    str w9, [x19, #DO_FISH]
2:  mov w0, #PR_CONSUMED
    b 9f
8:  mov w0, #-1
9:  ldp x29, x30, [sp], #16
    ret

; _dol_write(x19 EN*, x20 NW*), _dol_read(x19, x20 const NV *compound)
FN _dol_write
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w2, [x19, #DO_FISH]
    mov x0, x20
    CSTR x1, "GotFish"
    bl _nbtw_byte
    ldrsw x2, [x19, #DO_MOIST]
    mov x0, x20
    CSTR x1, "Moistness"
    bl _nbtw_int
    ldp x29, x30, [sp], #16
    ret
FN _dol_read
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    CSTR x2, "GotFish"
    bl _aw_num
    tst w0, #0xff
    cset w0, ne
    str w0, [x19, #DO_FISH]
    CSTR x2, "Moistness"
    mov w3, #DO_WET
    bl Lnumor
    str w0, [x19, #DO_MOIST]
    CSTR x2, "Air"
    mov w3, #DO_MAXAIR
    bl Lnumor
    str w0, [x19, #EN_AIR]
    str w0, [x19, #DO_AIR]
    ldp x29, x30, [sp], #16
    ret
; numor(x20 compound, x2 key, w3 without it) -> w0
Lnumor:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str w3, [sp, #72]
    add x0, sp, #16
    mov x1, x20
    bl _nbtr_get
    cbz w0, 1f
    add x0, sp, #16
    bl _nbtr_int
    b 2f
1:  ldr w0, [sp, #72]
2:  ldp x29, x30, [sp], #80
    ret

; Without locate.s and mobgear.s
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.globl _loc_near, _gear_set_chance
.weak_definition _loc_near
.weak_definition _gear_set_chance
_loc_near:
_gear_set_chance:
    mov x0, #0
    ret
