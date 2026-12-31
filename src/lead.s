; Leads: who holds whom, the pull, fences' knots, saving. Main thread only. docs/PARITY-lead.md is the manual.
; Ported from reference/horizon crates/horizon-client/src/mobs/leash.rs, game/entities/{leads,boat_leads}.rs,
; horizon-gameplay/src/leads.rs. The rope is entmodel.s's (_entm_leash), who sits on what vehicle.s's.
;
;   _lead_init()                      once, after entity.s and entsave.s: the types, the knot's tick, the hook for who goes
;   _lead_on(const EN*) -> w0, w1     0 none, 1 the player holds it, 2 an entity, 3 a knot, 4 waits for its holder; w1 the id
;   _lead_keeps(EN*) -> w9            1 when it may not despawn for that. Keeps every other register
;   _lead_set(EN*, w1 id or -1)       setLeashedTo: 1 or 0
;   _lead_tie(EN*, const i32[3])      the same to the fence there
;   _lead_drop(EN*, w1 bits)          1 the item falls, 2 with the sound of a torn one, 4 one that waits as well -> 1 when it had one
;   _lead_move(EN *from, EN *to)      a conversion
;   _lead_can(EN*)                    canBeLeashed
;   _lead_cut(EN*)                    its own and all that hang on it fall
;   _lead_let_go()                    a rocket in flight: all the player leads fall
;   _lead_tick(EN*)                   tickLeash, at the end of Entity.baseTick
;   _lead_use(EN*, w1 sneaks)         the click on a mob, a boat or a knot -> 0 no, 1 done, 2 done but not with the item
;   _lead_fence(LVL*, const HT*)      the click on a block -> 1 when it was a fence and something hangs there now
;   _lead_fence_item(LVL*, const HT*, const SK*)   the same for LeadItem.useOn: only with a lead in that hand
;   _lead_shears(LVL*, const double box[6]) -> w0 1   a dispenser's shears: the first one there that holds or wears a lead
;   _lead_write(NW*, EN*)  _lead_read(EN*, const NV *compound)
;   _lead_gone(EN*)                   forgets it, nothing falls
.set AI_DEFS_ONLY, 1
.include "../aicore.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.include "ge.inc"

; LW: a lead
.set LW_ID, 0                           ; i32 who is on it
.set LW_KIND, 4                         ; u32 LDK_*
.set LW_BY, 8                           ; i32 LDK_ENT, LDK_KNOT: the entity at the other end
.set LW_AGE, 12                         ; i32 ticks it has been waiting
.set LW_POS, 16                         ; i32[3] LDK_KNOT, LDK_WAITKNOT: the fence
.set LW_UUID, 32                        ; u64[2] of the holder
.set LW_SPIN, 48                        ; f64 angular momentum
.set LW_OWN, 56                         ; u64 first half of its own uuid: ids come again in another world
.set LW_SIZE, 64
.set LDK_PLAYER, 1
.set LDK_ENT, 2
.set LDK_KNOT, 3
.set LDK_WAIT, 4
.set LDK_WAITKNOT, 5

; what a type is to a lead (ld_class)
.set LC_THING, 0                        ; nothing that could have one
.set LC_NO, 1
.set LC_YES, 2
.set LC_BOAT, 3
.set LC_WOLF, 4
.set LC_NAUTILUS, 5
.set LC_ZNAUTILUS, 6
.set LC_CUBE, 7
.set LC_HUSK, 8
.set LC_ZHORSE, 9
.set LCF_QUAD, 16                       ; supportQuadLeash
.set LCF_FAR, 32                        ; ghasts: snaps at 16, stretches from 10; holds four
.set LCF_LLAMA, 64                      ; follows at double speed
.set LCF_ALOOF, 128                     ; does not walk after its holder
.set NCLASS, 512

.set LG_N, 0                            ; u32
.set LG_CAP, 4
.set LG_ROWS, 8                         ; LW*
.set LG_READY, 16
.set LG_KNOT, 20                        ; entity type
.set LG_ILEAD, 24                       ; items
.set LG_ISHEARS, 28
.set LG_STIED, 32                       ; sounds
.set LG_SUNTIED, 36
.set LG_SBREAK, 40
.set LG_SSNIP, 44
.set LG_NEXT, 48                        ; the free hook before ours
.set LG_BITS, 64                        ; u32[32]: a bit for each id & 1023 that has a row
.set LG_SK, 192                         ; a lead
.set LG_SIZE, 224
.zerofill __DATA,__bss,lg,LG_SIZE,4
.zerofill __DATA,__bss,ld_class,NCLASS,3

; LP: what _lead_pull reads and writes
.set LP_POS, 0                          ; f64[3] who is on the lead
.set LP_YAW, 24                         ; f32
.set LP_QUAD, 28                        ; u32 four ropes
.set LP_W, 32                           ; f64
.set LP_H, 40
.set LP_HPOS, 48                        ; f64[3] who holds it
.set LP_HYAW, 72                        ; f32
.set LP_HW, 80                          ; f64
.set LP_HH, 88
.set LP_HVEL, 96                        ; f64[3]
.set LP_HCEN, 120                       ; f64[3]
.set LP_MOVE, 144                       ; f64[3] known movement of who is on it
.set LP_ELASTIC, 168                    ; f64
.set LP_F, 176                          ; f64[3] out: the force
.set LP_T, 200                          ; f64 out: the torque
.set LP_SIZE, 208

.set PLAYER_ID, 0x7fffffff
.set KN_NATURAL, EN_DATA0               ; leash_knot: u32 1 = goes with its last lead
.set KN_COUNT, EN_DATA0+4               ; i32 checkInterval
.set KN_LOOK, EN_DATA0+8                ; u32 1 = one of its leads is gone
.set PASSIVE_ANGER, EN_DATA0+36         ; passive.s P_ANGER
.set PASSIVE_BITS, EN_DATA0+8           ; passive.s P_BITS, 2 tame
.set NAUT_ANGER, EN_DATA0+20            ; animal_water_nautilus.s NA_ANGER
.set BOAT_STATUS, EN_EXTRA+4            ; vehicle.s: 0 in water, 1 and 2 under it
.set NV_PTR, 0
.set NV_COUNT, 20
.set NV_SIZE, 48
.set TAG_COMPOUND, 10
.set TAG_INTS, 11

.macro WHERE e
    ldp d0, d1, [\e, #EN_POS]
    ldr d2, [\e, #EN_POS+16]
.endm
.macro WHERE_ a, b, c, e
    ldp d\a, d\b, [\e, #EN_POS]
    ldr d\c, [\e, #EN_POS+16]
.endm
.macro DC d, name
    adrp x17, \name@PAGE
    ldr \d, [x17, \name@PAGEOFF]
.endm
.section __TEXT,__const
.p2align 3
ld_1em5:    .double 1.0e-5
ld_0_8:     .double 0.8
ld_0_2:     .double 0.2
ld_0_11:    .double 0.11
ld_0_375:   .double 0.375
ld_0_500001: .double 0.500001
ld_boatw:   .double 1.375
ld_boath2:  .double 0.28125
ld_quad:    .double -0.5, 0.5, 0.5
            .double -0.5, 0.5, -0.5
            .double 0.5, 0.5, -0.5
            .double 0.5, 0.5, 0.5
ld_own:     .double 0.0, 0.5, 0.5
ld_theirs:  .double 0.0, 0.5, 0.0
.macro CLASS name, c
    .byte \c
    .asciz "minecraft:\name"
.endm
ld_names:
    CLASS hoglin, LC_YES
    CLASS zoglin, LC_YES
    CLASS villager, LC_NO
    CLASS wandering_trader, LC_NO
    CLASS turtle, LC_NO
    CLASS panda, LC_NO
    CLASS bat, LC_NO
    CLASS cod, LC_NO
    CLASS salmon, LC_NO
    CLASS tropical_fish, LC_NO
    CLASS pufferfish, LC_NO
    CLASS tadpole, LC_NO
    CLASS wolf, LC_WOLF
    CLASS nautilus, LC_NAUTILUS
    CLASS zombie_nautilus, LC_ZNAUTILUS
    CLASS sulfur_cube, LC_CUBE
    CLASS camel_husk, LC_HUSK | LCF_QUAD
    CLASS zombie_horse, LC_ZHORSE | LCF_QUAD
    CLASS horse, LC_YES | LCF_QUAD
    CLASS donkey, LC_YES | LCF_QUAD
    CLASS mule, LC_YES | LCF_QUAD
    CLASS skeleton_horse, LC_YES | LCF_QUAD
    CLASS camel, LC_YES | LCF_QUAD
    CLASS sniffer, LC_YES | LCF_QUAD
    CLASS ghast, LC_NO | LCF_FAR
    CLASS happy_ghast, LC_YES | LCF_FAR | LCF_ALOOF
    CLASS allay, LC_YES | LCF_ALOOF
    CLASS llama, LC_YES | LCF_LLAMA
    CLASS trader_llama, LC_YES | LCF_LLAMA
    CLASS armor_stand, LC_THING
    CLASS player, LC_THING
    CLASS mannequin, LC_THING
    .byte 255

.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                             ; the linker takes the first label of a section as a strong one, weak or not
.macro WEAK name, w=0
    .globl \name
    .weak_definition \name
\name:
    mov w0, #\w
    ret
.endm
    WEAK _lead_ghast                    ; happy ghast: (EN *holder) notifyLeashHolder
    WEAK _lead_pulled                   ; mount.s: (EN*) onElasticLeashPull: a horse stops grazing, a camel gets up
    WEAK _lead_cube                     ; sulfur cube: (EN*) -> 1 with a block in its body
    WEAK _entm_leash
    .globl _veh_off                     ; vehicle.s: (EN*) a mob gets off what it rides
    .weak_definition _veh_off
_veh_off:
    ldr w0, [x0, #EN_ID]
    b _veh_unlink

; ================================================================ the pull

; _lead_pull(LP*) -> w0 1 when it pulls: Leashable.checkElasticInteractions, computeElasticInteraction. The sums of the
; force and the torque, a quarter of them with four ropes
FN _lead_pull
    ENTER
    mov x19, x0
    ldr s0, [x19, #LP_YAW]
    bl Lturn
    fmov d8, d0                         ; cosine and sine of its yaw, turned back
    fmov d9, d1
    ldr s0, [x19, #LP_HYAW]
    bl Lturn
    fmov d10, d0
    fmov d11, d1
    ldr w9, [x19, #LP_QUAD]
    ADR x20, ld_own
    ADR x21, ld_theirs
    mov w22, #1
    cbz w9, 1f
    ADR x20, ld_quad
    mov x21, x20
    mov w22, #4
1:  mov w0, #0
    movi d12, #0
    movi d13, #0
    movi d14, #0
    movi d15, #0
2:  ldp d0, d1, [x20], #16
    ldr d2, [x20], #8
    ldp d3, d4, [x19, #LP_W]
    fmul d0, d0, d3
    fmul d1, d1, d4
    fmul d2, d2, d3
    fmul d5, d0, d8                     ; Vec3.yRot: the lever d16, d1, d17
    fmul d6, d2, d9
    fadd d16, d5, d6
    fmul d5, d2, d8
    fmul d6, d0, d9
    fsub d17, d5, d6
    ldp d18, d19, [x19, #LP_POS]
    ldr d20, [x19, #LP_POS+16]
    fadd d18, d18, d16
    fadd d19, d19, d1
    fadd d20, d20, d17
    ldp d0, d1, [x21], #16
    ldr d2, [x21], #8
    ldp d3, d4, [x19, #LP_HW]
    fmul d0, d0, d3
    fmul d1, d1, d4
    fmul d2, d2, d3
    fmul d5, d0, d10
    fmul d6, d2, d11
    fadd d21, d5, d6
    fmul d5, d2, d10
    fmul d6, d0, d11
    fsub d23, d5, d6
    ldp d3, d4, [x19, #LP_HPOS]
    ldr d5, [x19, #LP_HPOS+16]
    fadd d3, d3, d21
    fadd d4, d4, d1
    fadd d5, d5, d23
    fsub d0, d3, d18
    fsub d1, d4, d19
    fsub d2, d5, d20
    fmul d3, d0, d0
    fmul d4, d1, d1
    fmul d5, d2, d2
    fadd d3, d3, d4
    fadd d3, d3, d5
    fsqrt d3, d3
    ldr d4, [x19, #LP_ELASTIC]
    fcmp d3, d4
    b.mi 4f
    fdiv d0, d0, d3
    fdiv d1, d1, d3
    fdiv d2, d2, d3
    fsub d3, d3, d4
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    fmul d4, d17, d0                    ; the torque, before the force is weakened
    fmul d5, d16, d2
    fsub d4, d4, d5
    fadd d15, d15, d4
    ldp d5, d6, [x19, #LP_MOVE]
    ldr d7, [x19, #LP_MOVE+16]
    fmul d5, d5, d0
    fmul d6, d6, d1
    fmul d7, d7, d2
    fadd d5, d5, d6
    fadd d5, d5, d7
    fcmp d5, #0.0
    b.lt 3f
    b.vs 3f
    LITS s5, 0x3e99999a                 ; 0.3
    fcvt d5, s5
    fmul d0, d0, d5
    fmul d1, d1, d5
    fmul d2, d2, d5
3:  fadd d12, d12, d0
    fadd d13, d13, d1
    fadd d14, d14, d2
    mov w0, #1
4:  subs w22, w22, #1
    b.ne 2b
    ldr w9, [x19, #LP_QUAD]
    cbz w9, 5f
    fmov d0, #0.25
    fmul d12, d12, d0
    fmul d13, d13, d0
    fmul d14, d14, d0
    fmul d15, d15, d0
5:  stp d12, d13, [x19, #LP_F]
    stp d14, d15, [x19, #LP_F+16]
    LEAVE

; Lturn(s0 yaw in degrees) -> d0, d1 cosine and sine of the angle that takes a point into the world
Lturn:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    LITS s1, F_RAD
    fmul s0, s0, s1
    fneg s0, s0
    fcvt d0, s0
    str d0, [sp, #16]
    bl _jm_cos
    fcvt d1, s0
    ldr d0, [sp, #16]
    str d1, [sp, #24]
    bl _jm_sin
    fcvt d1, s0
    ldr d0, [sp, #24]
    ldp x29, x30, [sp], #32
    ret

; ================================================================ the rows

; Lrow(x0 EN*) -> x9 its LW or 0. Leaf, clobbers x9-x14
Lrow:
    ADR x10, lg
    ldr w11, [x10, #LG_N]
    cbz w11, 8f
    ldr w12, [x0, #EN_ID]
    ubfx w13, w12, #5, #5
    add x14, x10, #LG_BITS
    ldr w13, [x14, w13, uxtw #2]
    lsr w13, w13, w12
    tbz w13, #0, 8f
    ldr x13, [x0, #EN_UUID]
    ldr x9, [x10, #LG_ROWS]
1:  ldr w14, [x9, #LW_ID]
    cmp w14, w12
    b.ne 2f
    ldr x14, [x9, #LW_OWN]
    cmp x14, x13
    b.eq 9f
2:  add x9, x9, #LW_SIZE
    subs w11, w11, #1
    b.ne 1b
8:  mov x9, #0
9:  ret

; Lent(x9 LW*) -> x0 its EN or 0. Keeps x9
Lent:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x9, [sp, #16]
    ldr w0, [x9, #LW_ID]
    bl _ent_by_id
    ldr x9, [sp, #16]
    cbz x0, 1f
    ldr x10, [x0, #EN_UUID]
    ldr x11, [x9, #LW_OWN]
    cmp x10, x11
    csel x0, x0, xzr, eq
1:  ldp x29, x30, [sp], #32
    ret

; Lat(w0 i) -> x9 the LW. Leaf
Lat:
    ADR x9, lg
    ldr x9, [x9, #LG_ROWS]
    add x9, x9, w0, uxtw #4
    add x9, x9, w0, uxtw #4
    add x9, x9, w0, uxtw #4
    add x9, x9, w0, uxtw #4
    ret

; Lbits(): the filter from the rows. Leaf
Lbits:
    ADR x10, lg
    add x11, x10, #LG_BITS
    movi v0.2d, #0
    stp q0, q0, [x11]
    stp q0, q0, [x11, #32]
    stp q0, q0, [x11, #64]
    stp q0, q0, [x11, #96]
    ldr w12, [x10, #LG_N]
    ldr x13, [x10, #LG_ROWS]
    mov w17, #1
1:  cbz w12, 2f
    ldr w14, [x13], #LW_SIZE
    sub w12, w12, #1
    ubfx w15, w14, #5, #5
    lsl w16, w17, w14
    ldr w14, [x11, w15, uxtw #2]
    orr w14, w14, w16
    str w14, [x11, w15, uxtw #2]
    b 1b
2:  ret

; Lcut_row(x9 LW*): it is gone, the last one takes its place. Leaf but for Lbits
Lcut_row:
    ADR x10, lg
    ldr w11, [x10, #LG_N]
    sub w11, w11, #1
    str w11, [x10, #LG_N]
    ldr x12, [x10, #LG_ROWS]
    ubfiz x11, x11, #6, #32
    add x12, x12, x11
    ldp q0, q1, [x12]
    stp q0, q1, [x9]
    ldp q0, q1, [x12, #32]
    stp q0, q1, [x9, #32]
    b Lbits

; Lnew(x19 EN*) -> x9 an LW for it, all else 0, or 0 without memory
Lnew:
    ENTER
    ADR x20, lg
    ldp w21, w22, [x20, #LG_N]
    cmp w21, w22
    b.lo 3f
    mov w23, #0                         ; full: those whose entity is gone make room
1:  cmp w23, w21
    b.hs 2f
    mov w0, w23
    bl Lat
    bl Lent
    add w23, w23, #1
    cbnz x0, 1b
    bl Lcut_row
    sub w23, w23, #1
    ldr w21, [x20, #LG_N]
    b 1b
2:  cmp w21, w22
    b.lo 3f
    lsl w22, w22, #1
    mov w9, #16
    cmp w22, #0
    csel w22, w9, w22, eq
    ldr x0, [x20, #LG_ROWS]
    ubfiz x1, x22, #6, #32
    bl _realloc
    mov x9, #0
    cbz x0, 9f
    str x0, [x20, #LG_ROWS]
    str w22, [x20, #LG_CAP]
3:  add w9, w21, #1
    str w9, [x20, #LG_N]
    mov w0, w21
    bl Lat
    movi v0.2d, #0
    stp q0, q0, [x9]
    stp q0, q0, [x9, #32]
    ldr w10, [x19, #EN_ID]
    str w10, [x9, #LW_ID]
    ldr x10, [x19, #EN_UUID]
    str x10, [x9, #LW_OWN]
    str x9, [sp, #-16]!
    bl Lbits
    ldr x9, [sp], #16
9:  LEAVE

; Lput(x19 EN*, w20 LDK_*, w21 the holder's id, x22 i32[3] or 0, x23 u64[2] or 0) -> w0 1: its lead goes to somebody else,
; or it gets one. setLeashedTo and LeashData.setLeashHolder
Lput:
    ENTER 16
    mov x0, x19
    bl Lrow
    cbnz x9, 1f
    bl Lnew
    mov w0, #0
    cbz x9, 9f
1:  ldp w24, w25, [x9, #LW_KIND]        ; who had it
    stp w20, w21, [x9, #LW_KIND]
    str wzr, [x9, #LW_AGE]
    cbz x22, 2f
    ldr x10, [x22]
    ldr w11, [x22, #8]
    str x10, [x9, #LW_POS]
    str w11, [x9, #LW_POS+8]
2:  cbz x23, 3f
    ldp x10, x11, [x23]
    stp x10, x11, [x9, #LW_UUID]
3:  mov w1, #0
    cmp w20, #LDK_WAIT
    b.hs 4f
    cmp w20, #LDK_PLAYER
    csinv w1, w21, wzr, ne
4:  mov x0, x19
    bl _entm_leash
    cmp w20, #LDK_WAIT
    b.hs 5f
    ldr w0, [x19, #EN_ID]
    bl _veh_of
    cbz w0, 5f
    mov x0, x19
    bl _veh_off
5:  cmp w24, #LDK_KNOT
    b.ne 6f
    cmp w20, #LDK_KNOT
    ccmp w25, w21, #0, eq
    b.eq 6f
    mov w0, w25
    bl Lknot_left
6:  mov w0, #1
9:  LEAVE

; Lknot_left(w0 the knot's id): LeashFenceKnotEntity.notifyLeasheeRemoved. Its own next tick takes it away: whoever cut
; the lead may still hold the knot's record, and a removed one is free at once
Lknot_left:
    ENTER
    mov w19, w0
    mov w1, w0
    bl Lhangs
    cbnz w0, 9f
    mov w0, w19
    bl _ent_by_id
    cbz x0, 9f
    ldr w9, [x0, #EN_TYPE]
    ADR x10, lg
    ldr w10, [x10, #LG_KNOT]
    cmp w9, w10
    b.ne 9f
    mov w9, #1
    str w9, [x0, #KN_NATURAL]
    str w9, [x0, #KN_LOOK]
9:  LEAVE

; Lhangs(w1 id of a knot) -> w0 1 when a lead hangs on it. Leaf
Lhangs:
    ADR x9, lg
    ldr w10, [x9, #LG_N]
    ldr x11, [x9, #LG_ROWS]
    mov w0, #0
1:  cbz w10, 2f
    sub w10, w10, #1
    ldp w12, w13, [x11, #LW_KIND]
    add x11, x11, #LW_SIZE
    cmp w12, #LDK_KNOT
    ccmp w13, w1, #0, eq
    b.ne 1b
    mov w0, #1
2:  ret

; Lknot_at(x0 LVL*, x1 i32[3]) -> x0 the knot there, a new one when there is none, 0 without memory: getOrCreateKnot
Lknot_at:
    ENTER 32
    mov x19, x0
    mov x20, x1
    stp x1, xzr, [sp]
    ADR x1, Lisknot
    mov x2, sp
    bl _ent_each
    ldr x0, [sp, #8]
    cbnz x0, 9f
    ldp w9, w10, [x20]
    ldr w11, [x20, #8]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    DC d3, ld_0_375
    fadd d1, d1, d3
    ADR x9, lg
    ldr w1, [x9, #LG_KNOT]
    mov x0, x19
    bl _ent_spawn
    cbz x0, 9f
    mov w9, #1
    str w9, [x0, #KN_NATURAL]
9:  LEAVE
; Lisknot(EN*, {const i32*, EN **out}): _ent_each
Lisknot:
    ADR x9, lg
    ldr w9, [x9, #LG_KNOT]
    ldr w10, [x0, #EN_TYPE]
    cmp w9, w10
    b.ne 1f
    ldr w10, [x0, #EN_FLAGS]
    tst w10, #EF2_REMOVED
    b.ne 1f
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    fcvtms w10, d0
    fcvtms w11, d1
    fcvtms w12, d2
    ldr x13, [x1]
    ldp w14, w15, [x13]
    ldr w16, [x13, #8]
    cmp w10, w14
    ccmp w11, w15, #0, eq
    ccmp w12, w16, #0, eq
    b.ne 1f
    str x0, [x1, #8]
1:  ret

; ================================================================ who may

; Lclass(x0 EN*) -> w9 LC_* | LCF_*, w10 the LC_* alone. Leaf
Lclass:
    ldr w9, [x0, #EN_TYPE]
    mov w10, #0
    cmp w9, #NCLASS
    csel w9, w10, w9, hs
    ADR x10, ld_class
    ldrb w9, [x10, w9, uxtw]
    and w10, w9, #15
    ret

; Lmobrider(x0 EN*) -> w0 1 when a mob rides it
Lmobrider:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w0, [x0, #EN_ID]
    bl _veh_count
    cmp w0, w1
    cset w0, hi
    ldp x29, x30, [sp], #16
    ret

FN _lead_can
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl Lclass
    mov w0, #0
    ldr w11, [x19, #EN_FLAGS]
    tst w11, #EF2_REMOVED
    b.ne 9f
    cmp w10, #LC_NO
    b.ls 9f
    cmp w10, #LC_BOAT
    b.ls 8f
    cmp w10, #LC_WOLF
    b.ne 1f
    ldr w9, [x19, #PASSIVE_ANGER]
    b 2f
1:  cmp w10, #LC_ZNAUTILUS
    b.hi 3f
    ldr w9, [x19, #NAUT_ANGER]
2:  cmp w9, #0
    b.gt 9f
    cmp w10, #LC_ZNAUTILUS
    b.ne 8f
    b 5f
3:  cmp w10, #LC_CUBE
    b.ne 4f
    mov x0, x19
    bl _lead_cube
    b 9f
4:  cmp w10, #LC_ZHORSE
    b.ne 5f
    ldr w9, [x19, #PASSIVE_BITS]
    tbnz w9, #1, 8f                     ; tame
5:  mov x0, x19
    bl Lmobrider
    eor w0, w0, #1
    b 9f
8:  mov w0, #1
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lcentre(x0 EN*) -> d0-d2 the middle of its box. Leaf, clobbers x9, x10, d3-d7, d16-d18
Lcentre:
    mov x16, x30
    bl Lclass
    mov x30, x16
    cmp w10, #LC_BOAT
    b.eq 1f
    BOXOF x0
    fmov d6, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    fmul d0, d0, d6
    fmul d1, d1, d6
    fmul d2, d2, d6
    ret
1:  WHERE x0
    DC d3, ld_boath2
    fadd d1, d1, d3
    ret

; Lfits(x0 EN*, d0-d2 the middle of the holder) -> w0 1: canHaveALeashAttachedTo. Keeps d0-d2
Lfits:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp d0, d1, [sp, #16]
    str d2, [sp, #32]
    str x0, [sp, #40]
    bl Lclass
    cmp w10, #LC_BOAT
    b.eq 1f
    ldr s0, [x0, #EN_HEALTH]
    fcmp s0, #0.0
    mov w9, #0
    b.le 8f
    bl _lead_can
    mov w9, w0
    cbz w0, 8f
1:  ldr x0, [sp, #40]
    bl Lcentre
    ldp d3, d4, [sp, #16]
    ldr d5, [sp, #32]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d0, d0
    ldr x0, [sp, #40]
    bl Lreach
    fcmp d0, d1
    cset w9, ls
8:  mov w0, w9
    ldp d0, d1, [sp, #16]
    ldr d2, [sp, #32]
    ldp x29, x30, [sp], #64
    ret

; Lreach(x0 EN*) -> d1 where its lead snaps, d2 from where it pulls. Keeps d0. Leaf
Lreach:
    mov x16, x30
    bl Lclass
    mov x30, x16
    fmov d1, #12.0
    fmov d2, #6.0
    tbz w9, #5, 1f                      ; LCF_FAR
    fmov d1, #16.0
    fmov d2, #10.0
1:  ret

; Lplayer() -> w0 1 when the player can hold a lead: x9 PL*, d0-d5 its box. Leaf but for the box
Lplayer:
    ADR x10, _ent_g
    ldr x9, [x10, #G_PLAYER]
    cbz x9, 8f
    ldr w11, [x10, #G_PFLAGS]
    tbnz w11, #0, 8f                    ; EPF_SPECTATOR
    ldr x11, [x10, #G_VIT]
    cbz x11, 1f
    ldr s0, [x11, #VT_HEALTH]
    fcmp s0, #0.0
    b.le 8f
1:  ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    LITSD 6, F_0_6
    PLHEIGHT s7, x9
    fcvt d7, s7
    fmov d16, #0.5
    fmul d6, d6, d16
    fadd d3, d0, d6
    fadd d4, d1, d7
    fadd d5, d2, d6
    fsub d0, d0, d6
    fsub d2, d2, d6
    mov w0, #1
    ret
8:  mov w0, #0
    ret

; Lplayer_mid() -> d0-d2 the middle of the player. Leaf
Lplayer_mid:
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLAYER]
    PLHEIGHT s3, x9
    fcvt d3, s3
    fmov d4, #0.5
    fmul d3, d3, d4
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    fadd d1, d1, d3
    ret

; ================================================================ on and off

; _lead_keeps(x0 EN*) -> w9 1 when it is on a lead and so does not despawn. Keeps everything but x9
FN _lead_keeps
    adrp x9, (lg+LG_N)@PAGE
    ldr w9, [x9, (lg+LG_N)@PAGEOFF]
    cbz w9, 1f
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x10, x11, [sp, #16]
    stp x12, x13, [sp, #32]
    str x14, [sp, #48]
    bl Lrow
    cbz x9, 2f
    ldr w9, [x9, #LW_KIND]
    cmp w9, #LDK_WAIT
    cset w9, lo
2:  ldp x10, x11, [sp, #16]
    ldp x12, x13, [sp, #32]
    ldr x14, [sp, #48]
    ldp x29, x30, [sp], #64
1:  ret

FN _lead_on
    mov x15, x30
    bl Lrow
    mov x30, x15
    mov w0, #0
    mov w1, #0
    cbz x9, 1f
    ldp w0, w1, [x9, #LW_KIND]
    mov w10, #LDK_WAIT
    cmp w0, w10
    csel w0, w10, w0, hi
    cmp w0, #LDK_ENT
    ccmp w0, #LDK_KNOT, #4, ne
    csel w1, w1, wzr, eq
1:  ret

FN _lead_set
    ENTER 16
    mov x19, x0
    mov w21, w1
    bl Lclass
    mov w0, #0
    cbz w10, 9f
    mov x22, #0
    ADR x23, _passive_player_uuid
    mov w20, #LDK_PLAYER
    MOV32 w9, PLAYER_ID
    cmp w21, w9
    ccmn w21, #1, #4, ne
    csel w21, wzr, w21, eq
    b.eq 1f
    ldr w9, [x19, #EN_ID]               ; nobody holds itself
    cmp w9, w21
    b.eq 9f
    mov w0, w21
    bl _ent_by_id
    cbz x0, 9f
    add x23, x0, #EN_UUID
    mov w20, #LDK_ENT
    ADR x9, lg
    ldr w9, [x9, #LG_KNOT]
    ldr w10, [x0, #EN_TYPE]
    cmp w9, w10
    b.ne 1f
    mov w20, #LDK_KNOT
    WHERE x0
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    stp w9, w10, [sp]
    str w11, [sp, #8]
    mov x22, sp
1:  bl Lput
9:  LEAVE

FN _lead_tie
    ENTER
    mov x19, x0
    mov x22, x1
    bl Lclass
    mov w0, #0
    cbz w10, 9f
    ldr x0, [x19, #EN_LEVEL]
    mov x1, x22
    bl Lknot_at
    cbz x0, 9f
    ldr w21, [x0, #EN_ID]
    add x23, x0, #EN_UUID
    mov w20, #LDK_KNOT
    bl Lput
9:  LEAVE

FN _lead_drop
    ENTER
    mov x19, x0
    mov w20, w1
    bl Lrow
    mov w0, #0
    cbz x9, 9f
    ldp w21, w22, [x9, #LW_KIND]
    tbnz w20, #2, 3f
    cmp w21, #LDK_WAIT
    b.hs 9f                             ; one that waits stays, as in dropLeash
3:  bl Loff
    tbz w20, #1, 1f
    WHERE x19
    mov w1, #LG_SBREAK
    ldr x0, [x19, #EN_LEVEL]
    bl Lsound
1:  tbz w20, #0, 2f
    bl Litem
2:  mov w0, #1
9:  LEAVE

; Loff(x19 EN*, x9 its LW*): nobody holds it any more. Mob.onLeashRemoved: no home
Loff:
    ENTER
    ldp w21, w22, [x9, #LW_KIND]
    bl Lcut_row
    ldr x9, [x19, #EN_AI]
    cbz x9, 1f
    cmp w21, #LDK_WAIT
    b.hs 1f
    mov w10, #-1
    str w10, [x9, #AI_HOMER]
1:  mov x0, x19
    mov w1, #0
    bl _entm_leash
    cmp w21, #LDK_KNOT
    b.ne 2f
    mov w0, w22
    bl Lknot_left
2:  LEAVE

; Litem(x19 EN*): a lead falls where it is
Litem:
    ldr x0, [x19, #EN_LEVEL]
    ADR x1, lg+LG_SK
    WHERE x19
    b _ent_drop

; Lsound(x0 LVL*, w1 LG_S*, d0-d2)
Lsound:
    ADR x9, lg
    ldr w1, [x9, w1, uxtw]
    tbnz w1, #31, 1f
    fmov s3, #1.0
    fmov s4, #1.0
    b _lvl_sound
1:  ret

; _lead_cut(EN*): Entity.dropAllLeashConnections
FN _lead_cut
    ENTER
    mov x19, x0
    mov w1, #1
    bl _lead_drop
    mov w20, w0
    ldr w21, [x19, #EN_ID]
    mov w22, #0
    ADR x23, lg
1:  ldr w9, [x23, #LG_N]
    cmp w22, w9
    b.hs 8f
    mov w0, w22
    bl Lat
    add w22, w22, #1
    ldp w10, w11, [x9, #LW_KIND]
    sub w10, w10, #LDK_ENT
    cmp w10, #1                         ; an entity's or a knot's
    ccmp w11, w21, #0, ls
    b.ne 1b
    bl Lent
    cbz x0, 1b
    mov w1, #1
    bl _lead_drop
    mov w20, #1
    sub w22, w22, #1                    ; the last one stands here now
    b 1b
8:  mov w0, w20
    LEAVE

.set SHEARMAX, 32
FN _lead_shears
    ADR x9, lg
    ldr w9, [x9, #LG_N]
    cbnz w9, 1f
    mov w0, #0
    ret
1:  ENTER 8*SHEARMAX+16
    mov x19, x0
    mov x20, x1
    add x2, sp, #16
    mov w3, #SHEARMAX
    bl _ent_in_box
    mov w22, w0
    add x23, sp, #16
2:  cbz w22, 8f
    sub w22, w22, #1
    ldr x21, [x23], #8
    ldr w9, [x21, #EN_FLAGS]
    MOV32 w10, (EF2_REMOVED | EF2_REMOTE)
    tst w9, w10
    b.ne 2b
    mov x0, x21
    bl _lead_cut
    cbz w0, 2b
    mov x0, x19                         ; its own doing: nobody's shears wear
    mov w1, #GE_shear
    mov x2, x21
    mov x3, #0
    mov w4, #-1
    WHERE x21
    bl _ge_post
    mov x0, x19
    mov w1, #LG_SSNIP
    WHERE x21
    frintm d0, d0
    frintm d1, d1
    frintm d2, d2
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    bl Lsound
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

FN _lead_let_go
    ENTER 32
    ADR x23, lg
    ldr w0, [x23, #LG_N]
    cbz w0, 9f
    ADR x9, _ent_g
    ldr x21, [x9, #G_PLAYER]
    mov w0, #0
    cbz x21, 9f
    ldr x24, [x9, #G_PLEVEL]
    bl Lplayer_mid
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    mov w20, #0
    mov w22, #0
1:  mov w0, w22
    mov x1, x24
    bl Lled
    cbz w0, 3f
    cbz x1, 2f
    mov x0, x1
    mov w1, #1
    bl _lead_drop
    mov w20, #1
    b 1b
2:  add w22, w22, #1
    b 1b
3:  cbz w20, 8f
    mov x0, x24
    mov w1, #GE_shear
    mov x2, #0
    mov x3, #0
    mov w4, #-1
    ldp d0, d1, [x21, #PL_POS]
    ldr d2, [x21, #PL_POS+16]
    bl _ge_post
    mov x0, x24
    mov w1, #LG_SBREAK
    ldp d0, d1, [x21, #PL_POS]
    ldr d2, [x21, #PL_POS+16]
    bl Lsound
8:  mov w0, w20
9:  LEAVE

; Lled(w0 i, x1 LVL*, d8-d10 a place) -> w0 0 there is no such row; x1 the mob or boat of row i when the player leads it and
; it is within 16 blocks of the place (leashableInArea), else 0
Lled:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    ADR x9, lg
    ldr w10, [x9, #LG_N]
    cmp w0, w10
    b.hs 8f
    bl Lat
    ldr w10, [x9, #LW_KIND]
    cmp w10, #LDK_PLAYER
    b.ne 7f
    bl Lent
    cbz x0, 7f
    ldr x9, [x0, #EN_LEVEL]
    ldr x10, [sp, #16]
    cmp x9, x10
    b.ne 7f
    str x0, [sp, #24]
    bl Lclass
    WHERE x0
    fmov d3, #16.0
    fmov d4, d3
    cmp w10, #LC_BOAT
    b.ne 1f
    bl Lcentre
    fmov d3, #16.0
    DC d4, ld_boatw
    fmov d5, #0.5
    fmul d4, d4, d5
    fadd d4, d3, d4
1:  fabd d0, d0, d8
    fabd d1, d1, d9
    fabd d2, d2, d10
    fcmp d0, d4
    fccmp d2, d4, #2, ls
    fccmp d1, d3, #2, ls
    b.hi 7f
    ldr x1, [sp, #24]
    mov w0, #1
    b 9f
7:  mov w0, #1
    mov x1, #0
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #32
    ret

FN _lead_move
    ENTER
    mov x19, x0
    mov x20, x1
    bl Lrow
    cbz x9, 9f
    mov x21, x9
    mov x0, x20
    bl Lclass
    cbz w10, 9f
    ldr w9, [x20, #EN_ID]
    str w9, [x21, #LW_ID]
    ldr x9, [x20, #EN_UUID]
    str x9, [x21, #LW_OWN]
    bl Lbits
    mov x0, x19
    mov w1, #0
    bl _entm_leash
    ldp w9, w1, [x21, #LW_KIND]
    cmp w9, #LDK_WAIT
    b.hs 9f
    cmp w9, #LDK_PLAYER
    csinv w1, w1, wzr, ne
    mov x0, x20
    bl _entm_leash
9:  LEAVE

; _lead_gone(EN*): it is not there any more. Its knot looks after itself in its own tick: this may run while the list of
; entities is swept
FN _lead_gone
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl Lrow
    cbz x9, 9f
    ldp w10, w11, [x9, #LW_KIND]
    stp w10, w11, [sp, #24]
    bl Lcut_row
    ldr x0, [sp, #16]
    mov w1, #0
    bl _entm_leash
    ldp w10, w0, [sp, #24]
    cmp w10, #LDK_KNOT
    b.ne 9f
    bl _ent_by_id
    cbz x0, 9f
    mov w9, #1
    str w9, [x0, #KN_LOOK]
9:  ldp x29, x30, [sp], #32
    ret
; Lfreed(EN*): G_FREEHOOK
Lfreed:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _lead_gone
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ADR x9, lg
    ldr x9, [x9, #LG_NEXT]
    cbz x9, 1f
    br x9
1:  ret

; ================================================================ every tick

; _lead_tick(EN*): Leashable.tickLeash. A mob or a boat at the end of its Entity.baseTick
FN _lead_tick
    ADR x9, lg
    ldr w9, [x9, #LG_N]
    cbz w9, 1f
    mov x15, x30
    bl Lrow
    mov x30, x15
    cbnz x9, Ltick
1:  ret
Ltick:
    ENTER LP_SIZE
    mov x19, x0
    mov x20, x9
    mov x21, sp
    ldr w9, [x19, #EN_FLAGS]
    MOV32 w10, (EF2_REMOVED | EF2_REMOTE)
    tst w9, w10
    b.ne 99f
    mov x0, x19
    bl Lclass
    mov w22, w9
    cmp w10, #LC_BOAT
    cset w23, eq                        ; a boat
    ldr w24, [x20, #LW_KIND]
    cmp w24, #LDK_WAIT
    b.lo 1f
    bl Lrestore
    cbz w0, 99f
    mov x0, x19                         ; the table may have moved
    bl Lrow
    cbz x9, 99f
    mov x20, x9
    ldr w24, [x20, #LW_KIND]
1:  cbnz w23, 2f
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    b.gt 2f
    b 71f                               ; it dies
2:  bl Lholder
    cmp w0, #1
    b.hi 99f                            ; the holder is elsewhere
    b.eq 3f
    cbnz w23, 71f
    b 72f
3:  ldr x9, [x19, #EN_AI]               ; PathfinderMob.whenLeashedTo
    cbz x9, 4f
    ldp d0, d1, [x21, #LP_HPOS]
    ldr d2, [x21, #LP_HPOS+16]
    fcvtms w10, d0
    fcvtms w11, d1
    fcvtms w12, d2
    mov w13, #5
    mov w14, #9
    tst w22, #LCF_FAR
    csel w13, w14, w13, ne
    stp w10, w11, [x9, #AI_HOME]
    stp w12, w13, [x9, #AI_HOME+8]
4:  ldr w9, [x21, #LP_QUAD]             ; Lholder: it holds four
    tst w22, #LCF_QUAD
    ccmp w9, #0, #4, ne
    cset w9, ne
    str w9, [x21, #LP_QUAD]
    cbz w9, 5f
    ldr w0, [x20, #LW_BY]
    bl _ent_by_id
    bl _lead_ghast
5:  ; how far apart
    mov x0, x19
    bl Lcentre
    ldp d3, d4, [x21, #LP_HCEN]
    ldr d5, [x21, #LP_HCEN+16]
    fsub d0, d3, d0
    fsub d1, d4, d1
    fsub d2, d5, d2
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d0, d0
    mov x0, x19
    bl Lreach
    str d2, [x21, #LP_ELASTIC]
    fcmp d0, d1
    b.gt 73f
    ; itself
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    stp d3, d4, [x21, #LP_POS]
    str d5, [x21, #LP_POS+16]
    ldr s3, [x19, #EN_YAW]
    str s3, [x21, #LP_YAW]
    ldp s3, s4, [x19, #EN_WIDTH]
    fcvt d3, s3
    fcvt d4, s4
    cbz w23, 51f
    DC d3, ld_boatw
    DC d4, ld_boath2
    fadd d4, d4, d4
51: stp d3, d4, [x21, #LP_W]
    ldr d5, [x21, #LP_HW]
    fsub d2, d2, d5
    fsub d2, d2, d3
    fcmp d0, d2
    cset w25, gt                        ; stretched
    mov x0, x19
    mov w1, w23
    bl Lknown
    stp d0, d1, [x21, #LP_MOVE]
    str d2, [x21, #LP_MOVE+16]
    cbz w25, 6f
    mov x0, x21
    bl _lead_pull
    cbz w0, 6f
    ldp d16, d17, [x21, #LP_F]          ; onElasticLeashPull
    ldp d18, d19, [x21, #LP_F+16]
    fmov d0, #10.0
    fmul d19, d0, d19
    ldr d0, [x20, #LW_SPIN]
    fadd d0, d0, d19
    str d0, [x20, #LW_SPIN]
    DC d3, ld_0_8
    DC d4, ld_0_2
    DC d5, ld_0_11
    fmul d16, d16, d3
    fmul d17, d17, d4
    fmul d18, d18, d3
    ldp d0, d1, [x21, #LP_HVEL]
    ldr d2, [x21, #LP_HVEL+16]
    ldp d3, d4, [x21, #LP_MOVE]
    ldr d6, [x21, #LP_MOVE+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d6
    fmul d0, d0, d5
    fmul d1, d1, d5
    fmul d2, d2, d5
    ldp d3, d4, [x19, #EN_VEL]
    ldr d5, [x19, #EN_VEL+16]
    cbnz w23, 52f
    fadd d16, d16, d0                   ; a mob: one push
    fadd d17, d17, d1
    fadd d18, d18, d2
    fadd d3, d3, d16
    fadd d4, d4, d17
    fadd d5, d5, d18
    stp d3, d4, [x19, #EN_VEL]
    str d5, [x19, #EN_VEL+16]
    fmov d0, #-0.5                      ; checkFallDistanceAccumulation
    fcmp d4, d0
    b.le 511f
    ldr d0, [x19, #EN_FALL]
    fmov d1, #1.0
    fcmp d0, d1
    b.le 511f
    str d1, [x19, #EN_FALL]
511: mov x0, x19
    bl _lead_pulled
    tst w22, #LCF_FAR
    b.eq 8f
    ldr x9, [x19, #EN_AI]               ; HappyGhast.onElasticLeashPull
    cbz x9, 8f
    mov w10, #MOP_WAIT
    str w10, [x9, #AI_MOP]
    b 8f
52: fadd d3, d3, d16                    ; a boat: one after the other
    fadd d4, d4, d17
    fadd d5, d5, d18
    fadd d3, d3, d0
    fadd d4, d4, d1
    fadd d5, d5, d2
    stp d3, d4, [x19, #EN_VEL]
    str d5, [x19, #EN_VEL+16]
    b 8f
6:  ; closeRangeLeashBehaviour
    cbnz w23, 8f
    tst w22, #LCF_ALOOF
    b.ne 8f
    ldr x9, [x19, #EN_AI]
    cbz x9, 8f
    ldr w10, [x9, #AI_FLAGS]
    tst w10, #AIF_PANIC
    b.ne 8f
    ldr w10, [x19, #E_PF]
    tst w10, #PF_NOAI
    b.ne 8f
    ldp d0, d1, [x21, #LP_HPOS]
    ldr d2, [x21, #LP_HPOS+16]
    WHERE_ 3, 4, 5, x19
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d6, d0, d0
    fmul d7, d1, d1
    fmul d16, d2, d2
    fadd d6, d6, d7
    fadd d6, d6, d16
    fsqrt d6, d6
    movi d7, #0
    fcmp d6, #0.0
    b.le 61f
    fmov d16, #2.0
    fsub d16, d6, d16
    fmaxnm d7, d16, d7
    fdiv d7, d7, d6
61: fmul d0, d0, d7
    fmul d1, d1, d7
    fmul d2, d2, d7
    fadd d0, d3, d0
    fadd d1, d4, d1
    fadd d2, d5, d2
    fmov d3, #1.0
    tst w22, #LCF_LLAMA
    b.eq 62f
    fmov d3, #2.0
62: mov x0, x19
    bl _nav_move_to
8:  ldr d8, [x20, #LW_SPIN]
    ldr s0, [x19, #EN_YAW]
    fcvt d0, s0
    fsub d0, d0, d8
    fcvt s0, d0
    str s0, [x19, #EN_YAW]
    fcmp d8, #0.0
    b.eq 99f
    mov w1, w23
    bl Lslows
    fcvt d0, s0
    fmul d0, d8, d0
    str d0, [x20, #LW_SPIN]
99: LEAVE
71: ADR x9, _ie_nodrops                 ; the item only with entity_drops
    ldr w9, [x9]
    cmp w9, #0
    cset w1, eq
    b 79f
72: mov w1, #1
    b 79f
73: ; it snaps: a mob's where the mob is, a boat's where the holder is
    mov w1, #3
    cbz w23, 79f
    ldr x0, [x19, #EN_LEVEL]
    mov w1, #LG_SBREAK
    ldp d0, d1, [x21, #LP_HPOS]
    ldr d2, [x21, #LP_HPOS+16]
    bl Lsound
    mov w1, #1
79: mov x0, x19
    bl _lead_drop
    b 99b

; Lslows(x19 EN*, w1 a boat) -> s0 angularFriction
Lslows:
    ENTER
    mov w20, w1
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.eq 2f
    LITS s0, F_0_500001
    mov x0, x19
    cbz w20, 1f
    WHERE x19
    DC d3, ld_0_500001
    fsub d1, d1, d3
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    ldr x0, [x19, #EN_LEVEL]
    bl _ent_block
    ADR x9, _ent_g
    ldr x9, [x9, #G_STATES]
    mov w10, #ST_SIZE
    umaddl x9, w0, w10, x9
    ldr s0, [x9, #ST_FRICTION]
    b 11f
1:  bl _ent_friction
11: LITS s1, F_0_91
    fmul s0, s0, s1
    b 9f
2:  cbnz w20, 3f
    tst w9, #(EF2_INWATER | EF2_INLAVA)
    b.ne 4f
    b 5f
3:  ldr w9, [x19, #BOAT_STATUS]
    cmp w9, #2
    b.ls 4f
    bl Linlava
    cbnz w0, 4f
5:  LITS s0, F_0_91
    b 9f
4:  LITS s0, F_0_8
9:  LEAVE

; Linlava(x19 EN*) -> w0 1 when lava stands in its box
Linlava:
    ENTER 48
    BOXOF x19
    DC d6, ld_1em5
    fadd d0, d0, d6
    fadd d1, d1, d6
    fadd d2, d2, d6
    fsub d3, d3, d6
    fsub d4, d4, d6
    fsub d5, d5, d6
    str d1, [sp]
    fcvtms w21, d0
    fcvtms w22, d1
    fcvtms w23, d2
    fcvtms w24, d3
    fcvtms w25, d4
    fcvtms w26, d5
    mov w20, w23
1:  mov w28, w22
2:  mov w23, w20
3:  ldr x0, [x19, #EN_LEVEL]
    mov w1, w21
    mov w2, w28
    mov w3, w23
    bl _ent_fluid_at
    cmp w0, #2
    b.ne 4f
    scvtf d1, w28
    fcvt d0, s0
    fadd d0, d1, d0
    ldr d1, [sp]
    fcmp d0, d1
    mov w0, #1
    b.ge 9f
4:  add w23, w23, #1
    cmp w23, w26
    b.le 3b
    add w28, w28, #1
    cmp w28, w25
    b.le 2b
    add w21, w21, #1
    cmp w21, w24
    b.le 1b
    mov w0, #0
9:  LEAVE

; Lknown(x0 EN*, w1 a boat) -> d0-d2 Entity.getKnownMovement: the player's when the player steers it
Lknown:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    cbz w1, 1f
    ldr w0, [x0, #EN_ID]
    bl _veh_count
    mov w0, w1
    b 2f
1:  bl _mount_steered
2:  ldr x9, [sp, #16]
    add x9, x9, #EN_VEL
    cbz w0, 3f
    ADR x10, _ent_g
    ldr x10, [x10, #G_PLAYER]
    cbz x10, 3f
    add x9, x10, #PL_VEL
3:  ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    ldp x29, x30, [sp], #32
    ret

; Lholder(x19 EN*, x20 LW*, x21 LP*) -> w0 1 and the holder's part of the LP, LP_QUAD 1 when it can hold four;
; 0 it is gone; 2 it is in another level or its chunk is not there
Lholder:
    ENTER
    str wzr, [x21, #LP_QUAD]
    ldp w9, w10, [x20, #LW_KIND]
    cmp w9, #LDK_ENT
    b.eq 3f
    b.hi 5f
    ; the player
    ADR x10, _ent_g
    ldr x9, [x10, #G_PLAYER]
    mov w0, #2
    cbz x9, 9f
    ldr x9, [x10, #G_PLEVEL]
    ldr x10, [x19, #EN_LEVEL]
    cmp x9, x10
    b.ne 9f
    bl Lplayer
    cbz w0, 9f
    fsub d3, d3, d0
    fsub d4, d4, d1
    stp d3, d4, [x21, #LP_HW]
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    stp d0, d1, [x21, #LP_HPOS]
    str d2, [x21, #LP_HPOS+16]
    fmov d5, #0.5
    fmul d4, d4, d5
    fadd d1, d1, d4
    stp d0, d1, [x21, #LP_HCEN]
    str d2, [x21, #LP_HCEN+16]
    ldr s0, [x9, #PL_YAW]
    str s0, [x21, #LP_HYAW]
    ldp d0, d1, [x9, #PL_VEL]
    ldr d2, [x9, #PL_VEL+16]
    b 8f
3:  mov w0, w10
    bl _ent_by_id
    cbz x0, 9f
    mov x22, x0
    ldr x9, [x22, #EN_LEVEL]
    ldr x10, [x19, #EN_LEVEL]
    cmp x9, x10
    mov w0, #0
    b.ne 9f
    mov x0, x22
    bl Lclass
    mov w23, w9
    cmp w10, #LC_BOAT
    cset w24, eq
    mov w0, #0
    ldr s0, [x22, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 31f
    ldr s0, [x22, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 9f
31: ubfx w9, w23, #5, #1                ; LCF_FAR
    str w9, [x21, #LP_QUAD]
    mov x0, x22
    bl Lcentre
    stp d0, d1, [x21, #LP_HCEN]
    str d2, [x21, #LP_HCEN+16]
    WHERE x22
    stp d0, d1, [x21, #LP_HPOS]
    str d2, [x21, #LP_HPOS+16]
    ldr s0, [x22, #EN_YAW]
    str s0, [x21, #LP_HYAW]
    DC d3, ld_boatw
    DC d4, ld_boath2
    fadd d4, d4, d4
    cbnz w24, 32f
    BOXOF x22
    fsub d3, d3, d0
    fsub d4, d4, d1
32: stp d3, d4, [x21, #LP_HW]
    movi d0, #0
    movi d1, #0
    movi d2, #0
    ldr w9, [x22, #E_PF]
    tst w9, #PF_NOAI
    b.ne 8f
    mov x0, x22
    mov w1, w24
    bl Lknown
    b 8f
5:  ; a knot stands as long as its fence
    ldr x0, [x19, #EN_LEVEL]
    ldr w1, [x20, #LW_POS]
    ldr w2, [x20, #LW_POS+8]
    bl _lvl_loaded
    mov w9, w0
    mov w0, #2
    cbz w9, 9f
    ldr x0, [x19, #EN_LEVEL]
    ldp w1, w2, [x20, #LW_POS]
    ldr w3, [x20, #LW_POS+8]
    bl _ent_block
    mov w0, #0
    tst w1, #CB_FENCE
    b.eq 9f
    ldr w0, [x20, #LW_BY]
    bl _ent_by_id
    cbnz x0, 6f                         ; it went with its chunk: a new one
    ldr x0, [x19, #EN_LEVEL]
    add x1, x20, #LW_POS
    bl Lknot_at
    cbz x0, 9f
    mov x22, x0
    ldr w1, [x22, #EN_ID]
    str w1, [x20, #LW_BY]
    mov x0, x19
    bl _entm_leash
6:  ldp w9, w10, [x20, #LW_POS]
    ldr w11, [x20, #LW_POS+8]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    DC d4, ld_0_375
    fadd d1, d1, d4
    stp d0, d1, [x21, #LP_HPOS]
    str d2, [x21, #LP_HPOS+16]
    stp d4, d3, [x21, #LP_HW]
    fmov d3, #0.25
    fadd d1, d1, d3
    stp d0, d1, [x21, #LP_HCEN]
    str d2, [x21, #LP_HCEN+16]
    str wzr, [x21, #LP_HYAW]
    movi d0, #0
    movi d1, #0
    movi d2, #0
8:  stp d0, d1, [x21, #LP_HVEL]
    str d2, [x21, #LP_HVEL+16]
    mov w0, #1
9:  LEAVE

; Lrestore(x19 EN*, x20 LW*) -> w0 1 when its holder is there now: restoreLeashFromSave. After 100 ticks the lead falls
Lrestore:
    ENTER 32
    ldr w9, [x20, #LW_KIND]
    cmp w9, #LDK_WAITKNOT
    b.ne 1f
    ldr x9, [x20, #LW_POS]
    ldr w10, [x20, #LW_POS+8]
    str x9, [sp]
    str w10, [sp, #8]
    mov x0, x19
    mov x1, sp
    bl _lead_tie
    LEAVE
1:  ldp x21, x22, [x20, #LW_UUID]
    ADR x9, _passive_player_uuid
    ldp x10, x11, [x9]
    cmp x10, x21
    ccmp x11, x22, #0, eq
    b.ne 2f
    ADR x9, _ent_g                      ; the body must be there
    ldr x10, [x9, #G_PLAYER]
    cbz x10, 3f
    ldr x10, [x9, #G_PLEVEL]
    ldr x11, [x19, #EN_LEVEL]
    cmp x10, x11
    b.ne 3f
    mov w1, #-1
    b 25f
2:  stp x21, x22, [sp]
    str xzr, [sp, #16]
    ldr x0, [x19, #EN_LEVEL]
    ADR x1, Lisuuid
    mov x2, sp
    bl _ent_each
    ldr x9, [sp, #16]
    cbz x9, 3f
    ldr w1, [x9, #EN_ID]
25: mov x0, x19
    bl _lead_set
    LEAVE
3:  ldr w9, [x20, #LW_AGE]
    add w9, w9, #1
    str w9, [x20, #LW_AGE]
    cmp w9, #100
    b.le 8f
    mov x9, x20
    bl Loff
    bl Litem
8:  mov w0, #0
    LEAVE
; Lisuuid(EN*, {u64[2], EN **out}): _ent_each
Lisuuid:
    ldp x9, x10, [x0, #EN_UUID]
    ldp x11, x12, [x1]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.ne 1f
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 1f
    str x0, [x1, #16]
1:  ret

; ================================================================ clicks

; Levent(x0 LVL*, w1 GE_, d0-d2): the player did it
Levent:
    mov x2, #1
    mov x3, #0
    mov w4, #-1
    b _ge_post

; Lhand() -> x0 what the player holds, w1 its item or 0, w2 1 in creative
Lhand:
    ADR x9, _ent_g
    ldp x10, x11, [x9, #G_PLAYER]
    ldr x0, [x9, #G_INV]
    ldr w9, [x0, #IV_SELECTED]
    ubfiz x9, x9, #5, #32
    add x0, x0, x9
    ldp w1, w9, [x0, #SK_ITEM]
    cmp w9, #0
    csel w1, w1, wzr, gt
    ldr w2, [x10, #PL_MODE]
    cmp w2, #GM_CREATIVE
    cset w2, eq
    ret

; Lsnip(x0 LVL*, d8-d10 where, d11 how high the event is): the shears cut something
Lsnip:
    ENTER
    mov x19, x0
    mov w1, #GE_shear
    fmov d0, d8
    fmov d1, d11
    fmov d2, d10
    bl Levent
    mov x0, x19
    mov w1, #LG_SSNIP
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl Lsound
    bl Lhand
    mov w3, w2
    mov w1, #1
    add x2, x19, #LVL_RNG
    bl _combat_durability
    LEAVE

; _lead_use(EN*, w1 sneaks) -> w0: Entity.interact's part, LeashFenceKnotEntity.interact
FN _lead_use
    ENTER 16
    mov x19, x0
    mov w20, w1
    mov w21, #0
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLAYER]
    cbz x9, 9f
    ldr w9, [x19, #EN_FLAGS]
    MOV32 w10, (EF2_REMOVED | EF2_REMOTE)
    tst w9, w10
    b.ne 9f
    ldr w9, [x19, #EN_TYPE]
    ADR x28, lg
    ldr w10, [x28, #LG_KNOT]
    cmp w9, w10
    b.ne 1f
    WHERE x19
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    stp w9, w10, [sp]
    str w11, [sp, #8]
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    mov x2, x19
    mov w3, w20
    bl Lknot_use
    mov w21, w0
    b 9f
1:  mov x0, x19
    bl Lclass
    cbz w10, 9f
    cmp w10, #LC_BOAT
    cset w22, eq
    cbnz w22, 2f
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 9f
    mov x0, x19                         ; a name tag and an egg of its own kind come first
    mov w1, #0
    bl _iu_mob
    mov w21, w0
    cbnz w0, 9f
2:  mov x0, x19
    bl Lcentre
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    fmov d11, d1
    ldr x23, [x19, #EN_LEVEL]
    cbz w20, 4f
    cbnz w22, 3f
    mov x0, x19
    bl _lead_can
    cbz w0, 4f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.ne 4f
3:  ; sneaking: all that the player leads goes to this one
    mov w24, #0
    mov w25, #0
31: mov w0, w24
    mov x1, x23
    bl Lled
    cbz w0, 33f
    add w24, w24, #1
    cbz x1, 31b
    cmp x1, x19
    b.eq 31b
    mov x26, x1
    mov x0, x1
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl Lfits
    cbz w0, 31b
    mov x0, x26
    ldr w1, [x19, #EN_ID]
    bl _lead_set
    mov w25, #1
    b 31b
33: cbz w25, 4f
    mov w1, #GE_entity_action
    mov w24, #LG_STIED
    b 7f
4:  bl Lhand
    ldr w9, [x28, #LG_ISHEARS]
    cmp w1, w9
    b.ne 5f
    mov x0, x19
    bl _lead_cut
    cbz w0, 5f
    mov x0, x23
    bl Lsnip
    mov w21, #1
    b 9f
5:  mov x0, x19
    bl _lead_on
    mov w25, w0
    cmp w0, #LDK_PLAYER
    b.ne 6f
    bl Lhand
    eor w1, w2, #1
    mov x0, x19
    bl _lead_drop
    mov w1, #GE_entity_interact
    mov w24, #LG_SUNTIED
7:  mov x0, x23
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl Levent
    mov x0, x23
    mov w1, w24
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl Lsound
    mov w21, #2
    b 9f
6:  bl Lhand
    ldr w9, [x28, #LG_ILEAD]
    cmp w1, w9
    b.ne 9f
    bl Lplayer_mid
    mov x0, x19
    bl Lfits
    cbz w0, 9f
    mov x0, x19
    mov w1, #1
    bl _lead_drop
    mov x0, x19
    mov w1, #-1
    bl _lead_set
    cbz w0, 9f
    mov x0, x23
    mov w1, #LG_STIED
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl Lsound
    bl Lhand
    mov w1, #1
    bic w2, w2, w22                     ; for a boat it is always used up
    bl _item_consume
    mov w21, #1
9:  mov w0, w21
    LEAVE

FN _lead_fence_item
    ldr w9, [x2, #SK_ITEM]
    ADR x10, lg
    ldr w10, [x10, #LG_ILEAD]
    cmp w9, w10
    b.eq _lead_fence
    mov w0, #0
    ret

FN _lead_fence
    ADR x9, lg
    ldr w9, [x9, #LG_N]
    cbz w9, 1f                          ; nobody is on a lead
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    ldp w9, w10, [x1, #HT_X]
    ldr w11, [x1, #HT_Z]
    stp w9, w10, [sp, #32]
    str w11, [sp, #40]
    mov w1, w9
    mov w2, w10
    mov w3, w11
    bl _ent_block
    mov w0, #0
    tst w1, #CB_FENCE
    b.eq 2f
    ldr x0, [sp, #16]
    add x1, sp, #32
    mov x2, #0
    mov w3, #0
    bl Lknot_use
2:  ldp x29, x30, [sp], #48
    ret
1:  mov w0, #0
    ret

; Lknot_use(x0 LVL*, x1 const i32[3], x2 the knot when that was hit, w3 sneaks) -> w0 1: LeadItem.bindPlayerMobs, and what
; LeashFenceKnotEntity.interact does besides
Lknot_use:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    ADR x28, lg
    ldp w9, w10, [x20]
    ldr w11, [x20, #8]
    scvtf d8, w9
    scvtf d9, w10
    scvtf d10, w11
    fmov d3, #0.5
    fadd d8, d8, d3
    fadd d10, d10, d3
    DC d4, ld_0_375
    fmov d3, #0.25
    fadd d9, d9, d4
    fadd d9, d9, d3
    fsub d11, d9, d3
    cbz x21, 1f
    bl Lhand
    ldr w9, [x28, #LG_ISHEARS]
    cmp w1, w9
    b.ne 1f
    mov x0, x21
    bl _lead_cut
    cbz w0, 1f
    mov x0, x19
    bl Lsnip
    mov w0, #1
    LEAVE
1:  mov w23, #0
    mov w24, #0
2:  mov w0, w23
    mov x1, x19
    bl Lled
    cbz w0, 3f
    add w23, w23, #1
    cbz x1, 2b
    mov x25, x1
    mov x0, x1
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl Lfits
    cbz w0, 2b
    mov x0, x25
    mov x1, x20
    bl _lead_tie
    orr w24, w24, w0
    b 2b
3:  cbnz w24, 6f
    cbz x21, 8f
    cbnz w22, 8f
    ldr w25, [x21, #EN_ID]              ; back into the hand
    mov w23, #0
4:  ldr w9, [x28, #LG_N]
    cmp w23, w9
    b.hs 6f
    mov w0, w23
    bl Lat
    add w23, w23, #1
    ldp w10, w11, [x9, #LW_KIND]
    cmp w10, #LDK_KNOT
    ccmp w11, w25, #0, eq
    b.ne 4b
    bl Lent
    cbz x0, 4b
    mov x26, x0
    bl Lplayer_mid
    mov x0, x26
    bl Lfits
    cbz w0, 4b
    mov x0, x26
    mov w1, #-1
    bl _lead_set
    orr w24, w24, w0
    b 4b
6:  cbz w24, 8f
    fmov d0, d8
    fmov d1, d11
    cbnz x21, 7f
    ldr w9, [x20, #4]
    scvtf d1, w9
    fmov d3, #0.5
    fadd d1, d1, d3
7:  fmov d2, d10
    mov x0, x19
    mov w1, #GE_block_attach
    bl Levent
    mov x0, x19
    mov w1, #LG_STIED
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl Lsound
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; ================================================================ the knot

; Lknot_tick(EN*): BlockAttachedEntity.tick, survives. One that a lead made goes with its last lead, one that was summoned
; when its fence is gone
Lknot_tick:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl _ent_prev
    ldr w9, [x19, #KN_NATURAL]
    cbz w9, 1f
    ldr w9, [x19, #KN_LOOK]
    cbz w9, 9f
    str wzr, [x19, #KN_LOOK]
    ldr w1, [x19, #EN_ID]
    bl Lhangs
    cbnz w0, 9f
    b 3f
1:  ldr w9, [x19, #KN_COUNT]
    add w10, w9, #1
    cmp w9, #100
    csel w10, wzr, w10, ge
    str w10, [x19, #KN_COUNT]
    b.lt 9f
    mov x0, x19
    bl _ent_block_at
    tst w1, #CB_FENCE
    b.ne 9f
2:  ldr x0, [x19, #EN_LEVEL]
    mov w1, #LG_SUNTIED
    WHERE x19
    bl Lsound
3:  mov x0, x19
    bl _ent_remove
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lknot_hurt(EN*, w1 damage type, s0, x2 who) -> w0 1: BlockAttachedEntity.hurtServer: any blow takes it off its fence, and
; with it every lead there
Lknot_hurt:
    ENTER
    mov x19, x0
    mov w0, #0
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 9f
    ldr w9, [x19, #E_PF]
    tst w9, #PF_INVULN
    b.ne 9f
    ldr x0, [x19, #EN_LEVEL]
    mov w1, #LG_SUNTIED
    WHERE x19
    bl Lsound
    mov x0, x19
    bl _lead_cut
    mov x0, x19
    bl _ent_remove
    mov w0, #1
9:  LEAVE

; Lknot_read(EN*, const NV*): recalculateBoundingBox
Lknot_read:
    WHERE x0
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    DC d3, ld_0_375
    fadd d1, d1, d3
    stp d0, d1, [x0, #EN_POS]
    str d2, [x0, #EN_POS+16]
    stp d0, d1, [x0, #EN_PREV]
    str d2, [x0, #EN_PREV+16]
    str xzr, [x0, #KN_NATURAL]
    str wzr, [x0, #KN_LOOK]
    mov w0, #1
    ret

; ================================================================ saving

; _lead_write(NW*, EN*): LeashData.CODEC: the fence's block, or who holds it. One that still waits is written as it came
FN _lead_write
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x0, x1
    bl Lrow
    cbz x9, 9f
    str x9, [sp, #24]
    ldr w10, [x9, #LW_KIND]
    cmp w10, #LDK_KNOT
    ccmp w10, #LDK_WAITKNOT, #4, ne
    ldr x0, [sp, #16]
    CSTR x1, "leash"
    b.ne 1f
    add x2, x9, #LW_POS
    mov w3, #3
    bl _nbtw_ints
    b 9f
1:  bl _nbtw_begin
    ldp x0, x9, [sp, #16]
    CSTR x1, "UUID"
    add x2, x9, #LW_UUID
    bl _entsave_put_uuid
    ldr x0, [sp, #16]
    bl _nbtw_end
9:  ldp x29, x30, [sp], #32
    ret

; _lead_read(EN*, const NV *compound): it waits for its holder from now on. The tag it came with goes, this file writes it
FN _lead_read
    ENTER NV_SIZE+32
    mov x19, x0
    mov x24, x1
    bl Lclass
    cbz w10, 9f
    mov x0, sp
    mov x1, x24
    CSTR x2, "leash"
    bl _nbtr_get
    cbz w0, 9f
    mov w20, w0
    cmp w20, #TAG_INTS
    b.ne 1f
    ldr w9, [sp, #NV_COUNT]
    cmp w9, #3
    b.ne 8f
    ldr x9, [sp, #NV_PTR]
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    rev w10, w10
    rev w11, w11
    rev w12, w12
    add x22, sp, #NV_SIZE
    stp w10, w11, [x22]
    str w12, [x22, #8]
    mov x23, #0
    mov w20, #LDK_WAITKNOT
    b 2f
1:  cmp w20, #TAG_COMPOUND
    b.ne 8f
    mov x0, sp
    CSTR x1, "UUID"
    add x2, sp, #NV_SIZE
    bl _entsave_get_uuid
    cbz w0, 8f
    mov x22, #0
    add x23, sp, #NV_SIZE
    mov w20, #LDK_WAIT
2:  mov w21, #0
    bl Lput
8:  mov x0, x19
    CSTR x1, "leash"
    bl _entsave_untag
9:  LEAVE

; ================================================================

FN _lead_init
    ENTER
    ADR x19, lg
    ldr w9, [x19, #LG_READY]
    cbnz w9, 9f
    mov w9, #1
    str w9, [x19, #LG_READY]
.macro FIND how, name, at
    CSTR x0, "minecraft:\name"
    bl \how
    str w0, [x19, #\at]
.endm
    FIND _ent_find, leash_knot, LG_KNOT
    FIND _item_find, lead, LG_ILEAD
    FIND _item_find, shears, LG_ISHEARS
    FIND _snd_find, item.lead.tied, LG_STIED
    FIND _snd_find, item.lead.untied, LG_SUNTIED
    FIND _snd_find, item.lead.break, LG_SBREAK
    FIND _snd_find, item.shears.snip, LG_SSNIP
    ldr w9, [x19, #LG_ILEAD]
    mov w10, #1
    stp w9, w10, [x19, #LG_SK+SK_ITEM]
    ; the types: monsters no, other living things yes, boats by their names
    ADR x20, ld_class
    ADR x21, _ent_g
    mov w22, #0
1:  ldr w9, [x21, #G_NTYPES]
    cmp w22, w9
    b.hs 4f
    cmp w22, #NCLASS
    b.hs 4f
    ldr x9, [x21, #G_TYPES]
    add x9, x9, x22, lsl #6
    mov w23, #LC_THING
    ldr s0, [x9, #ET_HEALTH]
    fcmp s0, #0.0
    b.le 2f
    ldrb w10, [x9, #ET_CATEGORY]
    mov w23, #LC_YES
    cmp w10, #0
    cinc w23, wzr, eq
    mov w11, #LC_YES
    csel w23, w23, w11, eq
    b 3f
2:  mov w1, w22
    CSTR x0, "minecraft:entity_type"
    bl _reg_name
    cbz x0, 3f
    mov x24, x0
    bl _strlen
    cmp x0, #5
    b.lo 3f
    add x9, x24, x0
    ldur w10, [x9, #-4]
    ldurb w11, [x9, #-5]
    MOV32 w12, 0x74616f62               ; "boat"
    MOV32 w13, 0x74666172               ; "raft"
    cmp w10, w12
    ccmp w10, w13, #4, ne
    b.ne 3f
    cmp w11, #'_'
    b.ne 3f
    mov w23, #LC_BOAT | LCF_QUAD
3:  strb w23, [x20, w22, uxtw]
    add w22, w22, #1
    b 1b
4:  ADR x21, ld_names
5:  ldrb w22, [x21], #1
    cmp w22, #255
    b.eq 6f
    mov x0, x21
    bl _ent_find
    cmp w0, #NCLASS
    b.hs 51f
    strb w22, [x20, w0, uxtw]
51: mov x0, x21
    bl _strlen
    add x21, x21, x0
    add x21, x21, #1
    b 5b
6:  ldr w0, [x19, #LG_KNOT]
    tbnz w0, #31, 7f
    ADR x1, Lknot_tick
    ADR x2, Lknot_hurt
    mov x3, #0
    bl _ent_register
    ldr w0, [x19, #LG_KNOT]
    ADR x1, Lknot_read
    mov x2, #0
    mov w3, #0
    bl _entsave_register
7:  ADR x9, _ent_g
    ldr x10, [x9, #G_FREEHOOK]
    str x10, [x19, #LG_NEXT]
    ADR x10, Lfreed
    str x10, [x9, #G_FREEHOOK]
9:  LEAVE
