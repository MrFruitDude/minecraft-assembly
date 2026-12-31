; Axolotl and tadpole: what is theirs alone. How they decide is animal_water_brain.s; growing, food, love, clicks,
; buckets and saving are animal_water.s, which calls the functions here through its rows. Ported from
; reference/horizon crates/horizon-client/src/mobs: axolotl.rs, aquatic.rs, finalize.rs, conversion.rs, entity_nbt.rs, and
; src/game/mobs/creatures/mod.rs.
.set AWATER_DEFS_ONLY, 1
.include "../animal_water.s"
.set BRAIN_DEFS_ONLY, 1
.include "../animal_water_brain.s"

; axolotl: ED_D0 its colour, D1 to D4 how far it plays dead, swims, stands, moves (f32 0..1); a baby's animation D5
; since D6 (its age + 1), as entmodel.s has them
.set AX_VAR, EN_DATA0
.set AX_EASE, EN_DATA0+4
.set AX_STATE, EN_DATA0+20
.set AX_SINCE, EN_DATA0+24
.set AX_COUNT, W_U              ; u8[4] 0..10 behind D1 to D4
.set AX_RUNS, W_U+4             ; i32 the baby's animation + 1
.set AX_AIR, W_U+8              ; i32 its air: the common rules must not change it
.set AX_MAXAIR, 6000
.set AX_BLUE, 4
.set AX_DEADT, 200
.set RSN_BUCKET, 16
.set RSN_CONVERSION, 11
.set TAD_GROWN, 24000
.set NEVER, 0x4000000000000000  ; a time to live beyond this was none

.zerofill __DATA,__bss,Lx,32,3
.set X_DRYOUT, 0                ; damage type
.set X_IDLEA, 4                 ; sounds
.set X_IDLEW, 8
.set X_ATTACK, 12
.set X_GROW, 16
.set X_FROG, 20                 ; entity type
.macro XID w, off               ; clobbers x16
    adrp x16, Lx@PAGE
    add x16, x16, Lx@PAGEOFF
    ldr \w, [x16, #\off]
.endm

.section __DATA,__const
.p2align 3
.macro SWSP name, goals, flags, nav, look, custom, hurt, m0, m1, m2, m3, head=0, malus=Lm_water
\name: .quad \goals, 0
    .long \flags, \nav, MV_SWIM, LK_SWIM
    .float \m0, \m1, \m2, \m3, \look, \head, \head
    .space SP_MALUS - SP_HEADY - 4
    .quad \malus, \hurt
    .space SP_CUSTOM - SP_HURT - 8
    .quad \custom
    .space SP_SIZE - SP_CUSTOM - 8
.endm
.globl _ax_ai, _tad_ai
    SWSP _ax_ai, Lg_none, 0, NAV_AMPHI, 20, _brain_tick, Lax_bite, 85, 10, 0.1, 0.5, 1, Lm_animal  ; it turns its whole body
    SWSP _tad_ai, Lg_tad, SPF_SWIMGRAV, NAV_WATER, 10, _brain_tick, 0, 85, 10, 0.02, 0.1
Lm_animal:
    .long PT_NEARFIRE
    .float 16
    .long PT_FIRE
    .float -1
Lm_water:
    .long PT_WATER
    .float 0
    .long -1, 0
Lg_none:
    GOALS_END
Lg_tad:                         ; AbstractFish.registerGoals, beside its brain
    GOAL 0, _gl_panic, Lp_panic
    GOAL 2, _gl_avoid, Lp_avoid
    GOAL 4, _gl_stroll, Lp_swim
    GOALS_END
Lp_panic: .double 1.25
    .quad 0, 0, 0, 0
Lp_avoid: .double 1.6, 1.4
    .float 8
    .long 1
    .quad 0, 0, 0
Lp_swim: .double 1.0
    .long 40, GSTF_SWIM
    .quad 0, 0, 0
Lease:                          ; (1 - cos(pi i / 10)) / 2: Animation.factor
    .float 0, 0.024471742, 0.0954915, 0.20610737, 0.3454915, 0.5, 0.6545085, 0.79389262, 0.9045085, 0.97552826, 1
.section __TEXT,__const
Lcolours:                       ; Axolotl.Variant
    .asciz "lucy"
    .asciz "wild"
    .asciz "gold"
    .asciz "cyan"
    .asciz "blue"
    .byte 0
.text
.p2align 2

; _ax_init(): ids by name, once
FN _ax_init
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    ADR x19, Lx
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:dry_out"
    bl _reg_find
    str w0, [x19, #X_DRYOUT]
.irp at, X_IDLEA, X_IDLEW, X_ATTACK, X_GROW
    .ifc \at, X_IDLEA
    CSTR x0, "minecraft:entity.axolotl.idle_air"
    .endif
    .ifc \at, X_IDLEW
    CSTR x0, "minecraft:entity.axolotl.idle_water"
    .endif
    .ifc \at, X_ATTACK
    CSTR x0, "minecraft:entity.axolotl.attack"
    .endif
    .ifc \at, X_GROW
    CSTR x0, "minecraft:entity.tadpole.grow_up"
    .endif
    bl _snd_find
    str w0, [x19, #\at]
.endr
    CSTR x0, "minecraft:frog"
    bl _ent_find
    str w0, [x19, #X_FROG]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ================================================================ axolotl
; _ax_new(x19 EN*)
FN _ax_new
    mov w9, #AX_MAXAIR
    str w9, [x19, #EN_AIR]
    str w9, [x19, #E_AIRMAX]
    str w9, [x19, #AX_AIR]
    mov x0, x19
    ADR x1, _brain_axolotl
    b _brain_init

; _ax_tick(EN*): Axolotl.handleAirSupply: full in water and rain, else one less a tick. Without AI it only fills up
FN _ax_tick
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr w9, [x0, #EN_AIR]
    ldr w10, [x0, #E_PF]
    mov w11, #AX_MAXAIR
    tst w10, #PF_NOAI
    b.eq 1f
    add w10, w9, #4
    cmp w10, w11
    csel w10, w10, w11, lt
    cmp w9, w11
    csel w9, w10, w9, lt
    b 8f
1:  ldr w10, [x0, #EN_FLAGS]
    tst w10, #EF2_INWATER
    b.ne 2f
    bl _ent_in_rain
    cbnz w0, 2f
    ldr w9, [x19, #EN_AIR]
    sub w9, w9, #1
    cmn w9, #20
    b.gt 8f
    str wzr, [x19, #AX_AIR]
    str wzr, [x19, #EN_AIR]
    mov x0, x19
    XID w1, X_DRYOUT
    fmov s0, #2.0
    mov x2, #0
    bl _ent_hurt
    b 9f
2:  mov w9, #AX_MAXAIR
8:  str w9, [x19, #EN_AIR]
    str w9, [x19, #AX_AIR]
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _ax_hurt(EN*, w1 damage type, s0 amount, x2 attacker): axolotl.rs before_damage: one hit in three may make it play
; dead, and the draws come on land too. A shot that nobody fired does not count as somebody here
FN _ax_hurt
    ENTER
    mov x19, x0
    fmov s8, s0
    mov x20, x2
    ldr w9, [x0, #E_PF]
    tst w9, #PF_NOAI
    b.ne 9f
    mov w1, #3
    bl _aw_bound
    cbnz w0, 9f
    mov w1, #3
    bl _aw_bound
    scvtf s0, w0
    fcmp s0, s8
    b.mi 1f
    ldr s0, [x19, #EN_HEALTH]
    ldr s1, [x19, #EN_MAXHP]
    fdiv s0, s0, s1
    fmov s1, #0.5
    fcmp s0, s1
    b.pl 9f
1:  ldr s0, [x19, #EN_HEALTH]
    fcmp s8, s0
    b.pl 9f
    cbz x20, 9f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.eq 9f
    mov x0, x19
    bl _brain_dead
    cbnz w0, 9f
    mov x0, x19
    mov w1, #AX_DEADT
    mov x2, #-1
    bl _brain_play_dead
9:  LEAVE

; bite(EN*, who) -> w0 1: Axolotl.doHurtTarget
Lax_bite:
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

; _ax_call(EN*) -> w1: its ambient sound: none while it plays dead
FN _ax_call
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _brain_dead
    ldr x9, [sp, #16]
    ldp x29, x30, [sp], #32
    mov w1, #-1
    cbnz w0, 1f
    ldr w9, [x9, #EN_FLAGS]
    XID w1, X_IDLEA
    XID w10, X_IDLEW
    tst w9, #EF2_INWATER
    csel w1, w10, w1, ne
1:  ret

; _ax_travel(EN*): Axolotl.travelInWater: at its own speed, and nothing pulls it down
FN _ax_travel
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.ne 1f
    tst w9, #EF2_INLAVA
    b.eq 2f
    b _ent_travel_fluid
2:  b _ent_travel_air
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr s0, [x0, #EN_SPEED]
    bl _ent_move_relative
    mov x0, x19
    bl _ent_move
    bl _aw_slow9
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _ax_post(EN*): its own air again, then Axolotl.tickAdultAnimations and tickBabyAnimations
FN _ax_post
    ldr w9, [x0, #AX_AIR]
    str w9, [x0, #EN_AIR]
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl _brain_dead
    mov w13, w0                     ; plays dead
    ldr w10, [x19, #EN_FLAGS]
    ubfx w11, w10, #4, #1           ; in water
    ubfx w12, w10, #1, #1           ; on the ground
    ldr s0, [x19, #EN_LIMBSPD]      ; does it move
    FS s1, 0x3727c5ac               ; 1e-5
    fcmp s0, s1
    cset w9, gt
    ldp s0, s1, [x19, #EN_YAW]      ; and the pitch
    ldp s2, s3, [x19, #EN_PYAW]
    fcmp s0, s2
    csinc w9, w9, wzr, eq
    fcmp s1, s3
    csinc w9, w9, wzr, eq
    bic w14, w11, w13
    orr w15, w13, w11
    bic w15, w12, w15
    orr w14, w13, w14, lsl #1
    orr w14, w14, w15, lsl #2
    orr w14, w14, w9, lsl #3
    add x15, x19, #AX_COUNT
    add x16, x19, #AX_EASE
    ADR x8, Lease
    mov w7, #4
1:  ldrb w6, [x15]
    cmp w6, #10
    cinc w5, w6, lo
    cmp w6, #0
    cset w4, ne
    sub w6, w6, w4
    tst w14, #1
    csel w6, w5, w6, ne
    strb w6, [x15], #1
    ldr w6, [x8, w6, uxtw #2]
    str w6, [x16], #4
    lsr w14, w14, #1
    subs w7, w7, #1
    b.ne 1b
    tbz w10, #7, 9f                 ; EF2_BABY: one of seven animations
    mov w14, #6
    cbnz w13, 5f
    add w15, w11, w12, lsl #1       ; 1 swims, 2 on land, 3 on the ground under water, 0 neither
    MOV32 w14, 0x02000102           ; moving, by that number: 2, 1, 0, 2
    MOV32 w16, 0x05030403           ; still: 3, 4, 3, 5
    cmp w9, #0
    csel w14, w14, w16, ne
    lsl w15, w15, #3
    lsr w14, w14, w15
    and w14, w14, #0xff
5:  add w15, w14, #1
    ldr w9, [x19, #AX_RUNS]
    cmp w9, w15
    b.eq 9f
    str w15, [x19, #AX_RUNS]
    ldr w9, [x19, #EN_AGE]
    add w9, w9, #1
    STPO w14, w9, x19, AX_STATE
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _ax_finalize: see _awater_finalize_g: a pack has two of the four common colours, from its third on they are babies
FN _ax_finalize
    cmp w23, #RSN_BUCKET
    b.ne 0f
    b _aw_fin_done
0:  mov w24, #0
    cbnz w22, 1f
    mov w1, #4
    bl _aw_lbound
    mov w25, w0
    mov w1, #4
    bl _aw_lbound
    orr w9, w25, w0, lsl #8
    str w9, [x21, #WG_VAR]
    str wzr, [x21, #WG_BABIES]
    b 2f
1:  ldr w9, [x21, #WG_SIZE]
    cmp w9, #2
    cset w24, ge
2:  mov w1, #2
    bl _aw_lbound
    ldr w9, [x21, #WG_VAR]
    lsl w0, w0, #3
    lsr w9, w9, w0
    and w9, w9, #0xff
    str w9, [x19, #AX_VAR]
    cbz w24, 3f
    mov x0, x19
    mov w1, #-24000
    bl _awater_set_age
3:  b _aw_fin_age

; offspring(x19 parent, x20 partner) -> w0 colour: getBreedOffspring: one in 1200 is blue, else one of theirs. The
; draws are the parent's
Loffspring:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, #1200
    bl _aw_bound
    cbnz w0, 1f
    mov w1, #1
    bl _aw_bound
    mov w0, #AX_BLUE
    b 2f
1:  add x0, x19, #EN_RNG
    bl _lr_bool
    cmp w0, #0
    csel x9, x19, x20, ne
    ldr w0, [x9, #AX_VAR]
2:  ldp x29, x30, [sp], #16
    ret

; child(x21 EN*, w22 colour): as it was born
Lchild:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x21
    bl _awater_new
    str w22, [x21, #AX_VAR]
    ldr w9, [x21, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x21, #EN_FLAGS]
    mov x0, x21
    mov w1, #-24000
    bl _awater_set_age
    ldp x29, x30, [sp], #16
    ret

; _ax_egg_baby(EN *child, EN *parent): a spawn egg on an axolotl
FN _ax_egg_baby
    ENTER
    mov x21, x0
    mov x19, x1
    mov x20, x1
    bl Loffspring
    mov w22, w0
    bl Lchild
    LEAVE

; _aw_rest(x19 parent, x20 partner): finalizeSpawnChildFromBreeding: both wait 6000 ticks
FN _aw_rest
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w9, #6000
.irp e, x19, x20
    str w9, [\e, #W_AGE]
    str wzr, [\e, #W_LOVE]
    ldr w10, [\e, #W_BITS]
    and w10, w10, #~WB_CAUSE
    str w10, [\e, #W_BITS]
.endr
    mov x0, x19
    bl _aw_sync
    mov x0, x20
    bl _aw_sync
    ldp x29, x30, [sp], #16
    ret
; _aw_breed_orb(x19 parent, x23 LVL*): one to seven experience when mobs drop anything
FN _aw_breed_orb
    ADR x9, _passive_mob_drops
    ldr w9, [x9]
    cbnz w9, 1f
    ret
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, #7
    bl _aw_bound
    add w1, w0, #1
    adrp x9, _passive_orb_fn@PAGE
    ldr x9, [x9, _passive_orb_fn@PAGEOFF]
    cbz x9, 2f
    mov x0, x23
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    blr x9
2:  ldp x29, x30, [sp], #16
    ret

; _awater_breed(EN *parent, EN *partner): Animal.spawnChildFromBreeding: both rest, one to seven experience when
; mobs drop anything, the child where the parent is
FN _awater_breed
    ENTER
    mov x19, x0
    mov x20, x1
    ldr x23, [x0, #EN_LEVEL]
    bl _aw_rest
    bl Loffspring
    mov w22, w0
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
    movi v0.2d, #0                  ; it looks south
    add x9, x21, #EN_YAW
    stp q0, q0, [x9]
    bl Lchild
9:  mov x0, x21
    LEAVE

; ---------------------------------------------------------------- its data
; brain memories of a save: value, and how long it lasts when that is limited
.macro MEMO key                     ; opens memories.key
    mov x0, x20
    CSTR x1, "minecraft:\key"
    bl _nbtw_begin
.endm
; memend(x20 NW*, x2 ttl): closes it
Lmemend:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x9, #NEVER
    cmp x2, x9
    b.ge 1f
    tbnz x2, #63, 1f
    mov x0, x20
    CSTR x1, "ttl"
    bl _nbtw_long
1:  mov x0, x20
    bl _nbtw_end
    ldp x29, x30, [sp], #16
    ret
; ttl(x21 BR*, w0 M_*) -> x2 what is left, -1 when it is for good. Leaf
Lttl:
    ldr w9, [x21, #BR_TTL]
    lsr w9, w9, w0
    add x10, x21, #BR_TTLS
    ldr x2, [x10, w0, uxtw #3]
    mov x10, #-1
    tst w9, #1
    csel x2, x2, x10, ne
    ret
; _ax_write(x19 EN*, x20 NW*)
FN _ax_write
    ENTER
    ldrsw x2, [x19, #AX_VAR]
    mov x0, x20
    CSTR x1, "Variant"
    bl _nbtw_int
    mov x0, x20
    CSTR x1, "Brain"
    bl _nbtw_begin
    mov x0, x20
    CSTR x1, "memories"
    bl _nbtw_begin
    mov x0, x19
    bl _brain_of
    cbz x0, 4f
    mov x21, x0
    LACKS M_HUNTCD, 1f
    MEMO "has_hunting_cooldown"
    mov x0, x20
    CSTR x1, "value"
    mov w2, #1
    bl _nbtw_byte
    mov w0, #M_HUNTCD
    bl Lttl
    bl Lmemend
1:
.macro MEMI key, m, at
    LACKS \m, 7f
    MEMO "\key"
    mov x0, x20
    CSTR x1, "value"
    ldrsw x2, [x21, #\at]
    bl _nbtw_int
    mov w0, #\m
    bl Lttl
    bl Lmemend
7:
.endm
    MEMI "play_dead_ticks", M_DEAD, BR_DEADT
    MEMI "temptation_cooldown_ticks", M_TEMPTCD, BR_TEMPTCD
4:  mov x0, x20
    bl _nbtw_end
    mov x0, x20
    bl _nbtw_end
    LEAVE

.set VX, 48                         ; an NV of nbt.s
; memory(x20 NV *memories, x2 key, x21 NV *room for two) -> w0 its type, x1 value, x2 ttl or -1
Lmemory:
    ENTER
    mov x22, #-1
    mov x0, x21
    mov x1, x20
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    add x0, x21, #VX
    mov x1, x21
    CSTR x2, "ttl"
    bl _nbtr_get
    cbz w0, 1f
    add x0, x21, #VX
    bl _nbtr_int
    mov x22, x0
1:  add x0, x21, #VX
    mov x1, x21
    CSTR x2, "value"
    bl _nbtr_get
    cbz w0, 8f
    add x0, x21, #VX
    bl _nbtr_int
    mov x1, x0
    mov x2, x22
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; _ax_read(x19 EN*, x20 const NV *compound)
FN _ax_read
    ENTER 4*VX
    mov x0, sp                      ; a save without Air has all of it
    mov x1, x20
    CSTR x2, "Air"
    bl _nbtr_get
    mov w9, #AX_MAXAIR
    cbz w0, 1f
    mov x0, sp
    bl _nbtr_int
    mov w9, w0
1:  str w9, [x19, #EN_AIR]
    str w9, [x19, #AX_AIR]
    CSTR x2, "Variant"
    bl _aw_num
    mov w9, #5                      ; an unknown colour is lucy
    cmp w0, w9
    csel w0, w0, wzr, lo
    str w0, [x19, #AX_VAR]
    mov x0, x19
    mov x1, #0
    bl _brain_hunting
    mov x0, sp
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
    add x20, sp, #VX
    add x21, sp, #2*VX
    CSTR x2, "minecraft:has_hunting_cooldown"
    bl Lmemory
    cbz w0, 2f
    mov x9, #NEVER
    cmn x2, #1
    csel x1, x9, x2, eq
    mov x0, x19
    bl _brain_hunting
2:  CSTR x2, "minecraft:play_dead_ticks"
    bl Lmemory
    cbz w0, 3f
    mov x0, x19
    bl _brain_play_dead
3:  CSTR x2, "minecraft:temptation_cooldown_ticks"
    bl Lmemory
    cbz w0, 9f
    mov x0, x19
    bl _brain_tempt_cooldown
9:  LEAVE

; agedata(x19 EN*, x20 NW*): what both add to a bucket's data
Lagedata:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldrsw x2, [x19, #W_AGE]
    mov x0, x20
    CSTR x1, "Age"
    bl _nbtw_int
    ldr w2, [x19, #W_BITS]
    ubfx w2, w2, #1, #1             ; WB_LOCKED
    mov x0, x20
    CSTR x1, "AgeLocked"
    bl _nbtw_byte
    ldp x29, x30, [sp], #16
    ret
; _ax_bucket_data(x19 EN*, x20 NW*), _ax_bucket_save: Axolotl.saveToBucketTag and its component
FN _ax_bucket_data
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x21, [sp, #16]
    bl Lagedata
    mov x0, x19
    bl _brain_of
    cbz x0, 1f
    mov x21, x0
    LACKS M_HUNTCD, 1f
    mov w0, #M_HUNTCD
    bl Lttl
    cmp x2, #0
    b.le 1f
    mov x0, x20
    CSTR x1, "HuntingCooldown"
    bl _nbtw_long
1:  ldr x21, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
FN _ax_bucket_save
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w1, [x19, #AX_VAR]
    ADR x0, Lcolours
    bl _aw_nth
    mov x2, x0
    mov x0, x20
    CSTR x1, "minecraft:axolotl/variant"
    bl _nbtw_string
    ldp x29, x30, [sp], #16
    ret
; bdata(x19 EN*, x22 NV* data, w1 TAG of ...): Age and AgeLocked back
Lbdata:
    ENTER
    mov x20, x22
    CSTR x1, "Age"
    bl Lhasnum
    cbz w0, 1f
    mov x0, x19
    bl _awater_set_age
1:  CSTR x1, "AgeLocked"
    bl Lhasnum
    cbz w0, 2f
    mov w0, w1
    mov w1, #WB_LOCKED
    bl _aw_bit
2:  LEAVE
; hasnum(x22 NV *compound, x1 key) -> w0 its type, x1 the number
Lhasnum:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    mov x2, x1
    mov x1, x22
    add x0, sp, #16
    bl _nbtr_get
    str w0, [sp, #72]
    cbz w0, 1f
    add x0, sp, #16
    bl _nbtr_int
    mov x1, x0
1:  ldr w0, [sp, #72]
    ldp x29, x30, [sp], #80
    ret
; _ax_bucket_load(x19 EN*, x20 const SK*, x22 NV* its data or 0)
FN _ax_bucket_load
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cbz x22, 2f
    bl Lbdata
    CSTR x1, "Variant"              ; buckets of an older Horizon
    bl Lhasnum
    cbz w0, 1f
    and w1, w1, #0xff
    cmp w1, #5
    csel w1, w1, wzr, lo
    str w1, [x19, #AX_VAR]
1:  CSTR x1, "HuntingCooldown"
    bl Lhasnum
    cmp w0, #0
    csel x1, x1, xzr, ne
    mov x0, x19
    bl _brain_hunting
2:  CSTR x1, "minecraft:axolotl/variant"
    ADR x2, Lcolours
    bl _aw_bcomp
    tbnz w0, #31, 3f
    str w0, [x19, #AX_VAR]
3:  ldp x29, x30, [sp], #16
    ret

; ================================================================ tadpole
; _tad_new(x19 EN*): Tadpole.fromBucket is always true, so none of them ever despawns
FN _tad_new
    ldr w9, [x19, #W_BITS]
    orr w9, w9, #WB_BUCKET
    str w9, [x19, #W_BITS]
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x19, #EN_FLAGS]
    mov x0, x19
    ADR x1, _brain_tadpole
    b _brain_init

; _tad_post(EN*): Tadpole.aiStep: it grows, NoAI or not, and is a frog after 24000 ticks
FN _tad_post
    ldr w9, [x0, #W_BITS]
    tst w9, #WB_LOCKED
    b.ne 1f
    ldr w9, [x0, #W_AGE]
    add w9, w9, #1
    str w9, [x0, #W_AGE]
    mov w10, #TAD_GROWN
    cmp w9, w10
    b.ge 2f
1:  b _awater_lock_step
2:  ENTER
    mov x19, x0
    XID w1, X_GROW
    FS s0, 0x3e19999a               ; 0.15
    fmov s1, #1.0
    bl _aw_play
    mov x0, x19
    bl _awater_lock_step
    XID w1, X_FROG
    tbnz w1, #31, 9f
    ldr x20, [x19, #EN_LEVEL]
    mov x0, x20
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _ent_spawn
    cbz x0, 9f
    mov x21, x0
    ; conversion.rs single and common, without equipment
    ldp s0, s1, [x19, #EN_YAW]
    ldr s2, [x19, #EN_HEADYAW]
    ldr s3, [x19, #EN_BODYYAW]
    stp s0, s1, [x21, #EN_YAW]
    stp s2, s3, [x21, #EN_HEADYAW]
    stp s0, s1, [x21, #EN_PYAW]
    stp s2, s3, [x21, #EN_PHEADYAW]
    ldp x9, x10, [x19, #EN_VEL]
    ldr x11, [x19, #EN_VEL+16]
    stp x9, x10, [x21, #EN_VEL]
    str x11, [x21, #EN_VEL+16]
    ldr x9, [x19, #EN_FALL]
    str x9, [x21, #EN_FALL]
    ldr w9, [x19, #EN_HURTTIME]
    str w9, [x21, #EN_HURTTIME]
    ldr w9, [x19, #EN_INVUL]
    str w9, [x21, #EN_INVUL]
    ldr w9, [x19, #E_NEFF]
    str w9, [x21, #E_NEFF]
    add x0, x21, #E_EFF
    add x1, x19, #E_EFF
    mov w2, #(E_MAXEFF*EI_SIZE)
    bl _memcpy
    ldr w9, [x19, #EN_FLAGS]
    ldr w10, [x21, #EN_FLAGS]
    mov w11, #(EF2_GROUND | EF2_NOGRAV)
    and w9, w9, w11
    bic w10, w10, #EF2_GROUND
    orr w10, w10, w9
    str w10, [x21, #EN_FLAGS]
    ldr w9, [x19, #E_PF]
    ldr w10, [x21, #E_PF]
    MOV32 w11, (PF_NOAI | PF_SILENT | PF_INVULN)
    and w9, w9, w11
    orr w10, w10, w9
    str w10, [x21, #E_PF]
    mov x0, x19
    mov x1, x21
    bl _name_copy
    mov x0, x21
    mov x1, x20
    mov w2, #RSN_CONVERSION
    mov x3, #0
    bl _spawn_finalize_any
    ldr w9, [x21, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x21, #EN_FLAGS]
    mov x0, x19
    bl _ent_remove
9:  LEAVE

; _tad_click(x19 EN*, w22 item) -> w0 PR_CONSUMED or -1: Tadpole.feed: a tenth of the time it still needs
FN _tad_click
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w9, [x19, #W_BITS]
    tst w9, #WB_LOCKED
    b.ne 8f
    mov w0, w22
    bl _awater_food
    cbz w0, 8f
    ldr w9, [x19, #W_AGE]
    mov w0, #TAD_GROWN
    sub w0, w0, w9
    bl _awater_tenth
    mov w10, #20
    ldr w9, [x19, #W_AGE]
    madd w9, w0, w10, w9
    str w9, [x19, #W_AGE]
    mov w0, #PR_CONSUMED
    b 9f
8:  mov w0, #-1
9:  ldp x29, x30, [sp], #16
    ret

; _tad_write(x19 EN*, x20 NW*), _tad_read(x19, x20 compound), and the same for its bucket
FN _tad_bucket_data
FN _tad_write
    b Lagedata
FN _tad_read
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x22, [sp, #16]
    mov x22, x20
    bl Ltad_load
    ldr x22, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
FN _tad_bucket_load
    cbz x22, 1f
Ltad_load:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lbdata
    ldr w9, [x19, #W_BITS]          ; and always one from a bucket
    orr w9, w9, #WB_BUCKET
    str w9, [x19, #W_BITS]
    ldp x29, x30, [sp], #16
1:  ret

; Without entname.s and spawn.s
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.globl _name_copy, _spawn_finalize_any
.weak_definition _name_copy
.weak_definition _spawn_finalize_any
_name_copy:
_spawn_finalize_any:
    ret
