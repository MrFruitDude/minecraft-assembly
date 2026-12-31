; The minds of piglins, piglin brutes and hoglins: what they see and remember, whom they are angry at, whom they run
; from, the hunt, the visits and the goals made of it. Gold, trades and the pack are pigtrade.s's; the species rows, the
; finalisation, the conversion and the hoglin's throw are hostile.s's. The manual is docs/PARITY-piglin.md.
; Ported from reference/horizon crates/horizon-client/src/mobs/piglin.rs. Everything runs on the main thread.
.set AI_DEFS_ONLY, 1
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "../aicore.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.set ANIMAL_DEFS_ONLY, 1
.include "../animal_land_ops.s"
.include "piglin.inc"
.set HD_FLAGS, 288      ; hostile.s, published there: u32 HDF_*

.set NEAR_CAP, 512      ; how many a look around takes in
.zerofill __DATA,__bss,_piglin_recs,PR_SIZE*(PR_COUNT+1),4  ; the last one is for whoever finds no other place
.zerofill __DATA,__bss,Lhint,4,2        ; where the search for a free one starts
.zerofill __DATA,__bss,Lkinds,256,4     ; u8 PK_* by entity type
.zerofill __DATA,__bss,Lrepel,4096,4    ; u8 by block: 1 piglins cannot stand it, 2 hoglins, 4 only while lit, 8 it is their gold
.zerofill __DATA,__bss,Lnw,NEAR_CAP*8,4 ; who[], filled by pl_near, nearest first
.zerofill __DATA,__bss,Lnd,NEAR_CAP*8,4 ; f64[] their squared distances
.zerofill __DATA,__bss,Lnb,NEAR_CAP*8,4 ; EN*[] as they were met
.zerofill __DATA,__bss,Lloved,4,2       ; the tag #piglin_loved
.zerofill __DATA,__bss,Lhogfood,4,2    ; and #hoglin_food
.zerofill __DATA,__bss,Lxbow,4,2        ; the crossbow's item id

; subroutine with its return address saved
.macro SUB
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.endm
.macro RETSUB
    ldp x29, x30, [sp], #16
    ret
.endm
; frame, x19 EN*, x20 AI*, x21 PR*; without a mind on to \out
.macro MIND n, out
    ENTER \n
    mov x19, x0
    ldr x20, [x0, #EN_AI]
    bl _piglin_rec
    mov x21, x0
    cbz x20, \out
    cbz x0, \out
.endm
; the start of a goal's function: also x22 its state, x23 its parameters
.macro PGOAL n, out
    ENTER \n
    mov x19, x0
    mov x20, x1
    mov x22, x2
    mov x23, x3
    bl _piglin_rec
    mov x21, x0
    cbz x0, \out
.endm
; x0 = the level's random numbers
.macro LEVELRNG
    ldr x0, [x19, #EN_LEVEL]
    add x0, x0, #LVL_RNG
.endm
; \f = the f32, \d = the f64 constant \v
.macro FCONST f, v
    ldr \f, 7770f
    b 7771f
    .p2align 2
7770: .float \v
7771:
.endm
.macro DCONST d, v
    adr x9, 7770f
    ldr \d, [x9]
    b 7771f
7770: .double \v
7771:
.endm

; sounds
.set PS_AMBIENT, 0
.set PS_ANGRY, 1
.set PS_RETREAT, 2
.set PS_ADMIRE, 3
.set PS_CELEBRATE, 4
.set PS_JEALOUS, 5
.set PS_HGAMBIENT, 6
.set PS_HGANGRY, 7
.set PS_HGRETREAT, 8
.set PS_BRUTE, 9
.set PS_COUNT, 10
.zerofill __DATA,__bss,Lsnd,4*PS_COUNT,2
.macro NM text
    .section __TEXT,__cstring,cstring_literals
Lnm\@: .asciz "\text"
    .section __DATA,__const
    .quad Lnm\@
.endm
.section __DATA,__const
.p2align 3
Lsndnames:
    NM "minecraft:entity.piglin.ambient"
    NM "minecraft:entity.piglin.angry"
    NM "minecraft:entity.piglin.retreat"
    NM "minecraft:entity.piglin.admiring_item"
    NM "minecraft:entity.piglin.celebrate"
    NM "minecraft:entity.piglin.jealous"
    NM "minecraft:entity.hoglin.ambient"
    NM "minecraft:entity.hoglin.angry"
    NM "minecraft:entity.hoglin.retreat"
    NM "minecraft:entity.piglin_brute.angry"
Lkindnames:                             ; in the order of PK_*, from 1
    NM "minecraft:piglin"
    NM "minecraft:piglin_brute"
    NM "minecraft:hoglin"
    NM "minecraft:zombified_piglin"
    NM "minecraft:zoglin"
    NM "minecraft:wither_skeleton"
    NM "minecraft:wither"
    NM "minecraft:ghast"
    .quad 0
Ltn_nemesis:
    NM "minecraft:wither_skeleton"
    NM "minecraft:wither"
    .quad 0
Ltn_hoglin:
    NM "minecraft:hoglin"
    .quad 0
Ltn_piglins:
    NM "minecraft:piglin"
    NM "minecraft:piglin_brute"
    .quad 0
.data
.p2align 2
Ltl_nemesis: .space 4 + 8 * 4
Ltl_hoglin:  .space 4 + 8 * 4
Ltl_piglins: .space 4 + 8 * 4
.text

; _piglin_init(): looks up the names. After the pack is open, before the first mob
FN _piglin_init
    ENTER
    ADR x19, Lsndnames
    ADR x20, Lsnd
    mov w21, #PS_COUNT
1:  ldr x0, [x19], #8
    bl _snd_find
    str w0, [x20], #4
    subs w21, w21, #1
    b.ne 1b
    ADR x19, Lkindnames
    ADR x20, Lkinds
    mov w21, #1
2:  ldr x0, [x19], #8
    bl _ent_find
    cmp w0, #256
    b.hs 3f                             ; not in this pack
    strb w21, [x20, w0, uxtw]
3:  add w21, w21, #1
    cmp w21, #PK_GHAST
    b.ls 2b
.irp l, nemesis, hoglin, piglins
    ADR x0, Ltl_\l
    ADR x1, Ltn_\l
    bl _ai_types
.endr
    mov w0, #1
    CSTR x1, "minecraft:piglin_loved"
    bl _tag_find
    ADR x9, Lloved
    str w0, [x9]
    CSTR x0, "minecraft:crossbow"
    bl _item_find
    ADR x9, Lxbow
    str w0, [x9]
    mov w0, #0
    CSTR x1, "minecraft:piglin_repellents"
    bl _tag_find
    mov w19, w0
    mov w0, #0
    CSTR x1, "minecraft:hoglin_repellents"
    bl _tag_find
    mov w20, w0
    mov w0, #0
    CSTR x1, "minecraft:guarded_by_piglins"
    bl _tag_find
    mov w24, w0
    ADR x21, Lrepel
    mov w22, #0
4:  mov w0, w19
    mov w1, w22
    bl _tag_has
    mov w23, w0
    mov w0, w20
    mov w1, w22
    bl _tag_has
    orr w23, w23, w0, lsl #1
    mov w0, w24
    mov w1, w22
    bl _tag_has
    orr w23, w23, w0, lsl #3
    strb w23, [x21, w22, uxtw]
    add w22, w22, #1
    cmp w22, #4096
    b.ne 4b
    CSTR x0, "minecraft:soul_campfire"
    bl _blk_find
    cmp w0, #4096
    b.hs 5f
    ldrb w9, [x21, w0, uxtw]
    orr w9, w9, #4
    strb w9, [x21, w0, uxtw]
5:  mov w0, #1
    CSTR x1, "minecraft:hoglin_food"
    bl _tag_find
    ADR x9, Lhogfood
    str w0, [x9]
    CSTR x0, "minecraft:hoglin"
    bl _ent_find
    ADR x1, Lhogops
    bl _animal_ops_set
    bl _pigtrade_init
    LEAVE

; ================================================================ records
; _piglin_loot(EN*) -> w0 1 a piglin or a brute: what a save says nothing about, it picks up. Leaf
FN _piglin_loot
    ldr w9, [x0, #EN_TYPE]
    mov w0, #0
    cmp w9, #256
    b.hs 1f
    ADR x10, Lkinds
    ldrb w9, [x10, w9, uxtw]
    cmp w9, #PK_PIGLIN
    mov w10, #PK_BRUTE
    ccmp w9, w10, #4, ne
    cset w0, eq
1:  ret

; _piglin_rec(EN*) -> PR* or 0. Leaf, x9-x14
FN _piglin_rec
    ldr w9, [x0, #EN_PIGLIN]
    subs w9, w9, #1
    b.lo 9f
    cmp w9, #PR_COUNT
    b.hi 9f
    mov w10, #PR_SIZE
    ADR x11, _piglin_recs
    umaddl x11, w9, w10, x11
    ldr x10, [x11, #PR_EN]
    ldp w12, w13, [x11, #PR_ID]
    ldr w14, [x0, #EN_ID]
    cmp x10, x0
    ccmp w12, w14, #0, eq
    ldr w14, [x0, #EN_TYPE]
    ccmp w13, w14, #0, eq
    b.ne 9f
    mov x0, x11
    ret
9:  mov x0, #0
    ret

; pl_kind(x0 who) -> w0 PK_* or 0. Leaf, x9
pl_kind:
    cmp x0, #1
    b.ls 1f
    ldr w0, [x0, #EN_TYPE]
    cmp w0, #256
    b.hs 1f
    ADR x9, Lkinds
    ldrb w0, [x9, w0, uxtw]
    ret
1:  mov w0, #0
    ret

; _piglin_new(EN*) -> PR* or 0: the memory of a new piglin, brute or hoglin, all empty, and the delays of its senses
; (Sensor.randomlyDelayStart). Nothing for anybody else or who has one
FN _piglin_new
    ENTER
    mov x19, x0
    bl _piglin_rec
    mov x21, x0
    cbnz x0, 9f
    mov x0, x19
    bl pl_kind
    mov w22, w0
    sub w0, w0, #1
    cmp w0, #PK_HOGLIN - 1
    b.hi 9f
    ADR x20, _piglin_recs
    ADR x23, Lhint
    ldr w24, [x23]
    mov w25, #PR_COUNT
    mov w26, #PR_SIZE
1:  cmp w24, #PR_COUNT
    csel w24, w24, wzr, lo
    umaddl x21, w24, w26, x20
    ldr x9, [x21, #PR_EN]
    cbz x9, 3f
    ldr w10, [x9, #EN_FLAGS]            ; its owner is gone, or somebody else by now
    mov w11, #EF2_REMOVED
    tst w10, w11
    b.ne 2f
    mov x0, x9
    bl _piglin_rec
    cmp x0, x21
    b.ne 2f
    add w24, w24, #1
    subs w25, w25, #1
    b.ne 1b
    mov w24, #PR_COUNT
    umaddl x21, w24, w26, x20
2:  add x27, x21, #PR_PACK
    mov w28, #PACK_SLOTS
4:  mov x0, x27
    bl _item_clear
    add x27, x27, #SK_SIZE
    subs w28, w28, #1
    b.ne 4b
3:  mov x0, x21
    mov w1, #PR_SIZE
    bl _bzero
    str x19, [x21, #PR_EN]
    ldr w9, [x19, #EN_ID]
    ldr w10, [x19, #EN_TYPE]
    stp w9, w10, [x21, #PR_ID]
    str w22, [x21, #PR_KIND]
    mov x9, #-1
    str x9, [x21, #PR_HUNT]
    add w24, w24, #1
    str w24, [x19, #EN_PIGLIN]
    str w24, [x23]
    bl pl_delays
9:  mov x0, x21
    LEAVE

; pl_delays(x19, x21): the draws of its senses' first turns: nearest living, players, items (or adults), who hurt it (not
; a hoglin), its own
pl_delays:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x22, [sp, #16]
    mov w22, #3
1:  bl 5f
    subs w22, w22, #1
    b.ne 1b
    ldr w9, [x21, #PR_KIND]
    cmp w9, #PK_HOGLIN
    b.eq 2f
    bl 5f
    str w0, [x21, #PR_HURTIN]
2:  bl 5f
    str w0, [x21, #PR_SENSE]
    ldr x22, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
5:  add x0, x19, #EN_RNG
    mov w1, #20
    b _lr_bound

; _piglin_sound(EN*) -> w0 the sound of what it is doing, or -1: the type's own. getAmbientSound
FN _piglin_sound
    MIND 0, 8f
    ldr w9, [x21, #PR_KIND]
    cmp w9, #PK_BRUTE
    b.eq 8f
    ldr w0, [x21, #PR_ACT]
    bl pl_actsound
    LEAVE
8:  mov w0, #-1
    LEAVE

; pl_actsound(w0 activity) -> w0 the sound id: getSoundForActivity
pl_actsound:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x22, [sp, #16]
    mov w22, w0
    mov x0, x19
    bl _hostile_zombifies
    ldr w9, [x21, #PR_KIND]
    cmp w9, #PK_HOGLIN
    b.eq 5f
    mov w1, #PS_ANGRY
    cmp w22, #PA_FIGHT
    b.eq 8f
    mov w1, #PS_RETREAT
    cbnz w0, 8f
    cmp w22, #PA_AVOID
    b.ne 1f
    ldr w9, [x21, #PR_AVOIDTTL]
    cmp w9, #0
    b.le 1f
    add x1, x21, #PR_AVOIDAT
    bl pl_dist
    mov w1, #PS_RETREAT
    mov w9, #144
    scvtf d1, w9
    fcmp d0, d1
    b.mi 8f
1:  mov w1, #PS_ADMIRE
    cmp w22, #PA_ADMIRE
    b.eq 8f
    mov w1, #PS_CELEBRATE
    cmp w22, #PA_CELEBRATE
    b.eq 8f
    mov w1, #PS_JEALOUS
    ldr w9, [x21, #PR_LOVED]
    cbnz w9, 8f
    mov w1, #PS_RETREAT
    ldr w9, [x21, #PR_HASREP]
    cbnz w9, 8f
    mov w1, #PS_AMBIENT
    b 8f
5:  mov w1, #PS_HGRETREAT
    cbnz w0, 8f
    cmp w22, #PA_AVOID
    b.eq 8f
    mov w1, #PS_HGANGRY
    cmp w22, #PA_FIGHT
    b.eq 8f
    mov w1, #PS_HGRETREAT
    ldr w9, [x21, #PR_HASREP]
    cbnz w9, 8f
    mov w1, #PS_HGAMBIENT
8:  ADR x9, Lsnd
    ldr w0, [x9, w1, uxtw #2]
    ldr x22, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ================================================================ small things
; pl_dist(x1 f64[3]) -> d0 its squared distance from x19. Leaf, d1-d5
pl_dist:
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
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
; pl_block(x0 f64[3], x1 i32 out[3]). Leaf
pl_block:
    ldp d0, d1, [x0]
    ldr d2, [x0, #16]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    stp w9, w10, [x1]
    str w11, [x1, #8]
    ret
; pl_apart(x0 i32[3], x1 i32[3]) -> w0 Manhattan distance, x1 the squared one. Leaf
pl_apart:
    ldp w9, w10, [x0]
    ldr w11, [x0, #8]
    ldp w12, w13, [x1]
    ldr w14, [x1, #8]
    sub w9, w9, w12
    sub w10, w10, w13
    sub w11, w11, w14
    smull x12, w9, w9
    smaddl x12, w10, w10, x12
    smaddl x1, w11, w11, x12
    cmp w9, #0
    cneg w9, w9, mi
    cmp w10, #0
    cneg w10, w10, mi
    cmp w11, #0
    cneg w11, w11, mi
    add w0, w9, w10
    add w0, w0, w11
    ret
; pl_between(w0 from, w1 to) -> w0 one of them, both included, from the level's random numbers
pl_between:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    sub w1, w1, w0
    add w1, w1, #1
    LEVELRNG
    bl _lr_bound
    ldr w1, [sp, #16]
    add w0, w0, w1
    ldp x29, x30, [sp], #32
    ret
; pl_now() -> x0 the game time. Leaf
pl_now:
    ldr x0, [x19, #EN_LEVEL]
    ldr x0, [x0, #LVL_TIME]
    ret
; pl_drop(): it forgets its target
pl_drop:
    mov x0, x19
    mov x1, #0
    b _ai_set_target
; pl_target() -> x0 its target or 0
pl_target:
    add x0, x20, #AI_TGT
    b _ai_who

; pl_reach(x0 who, x1 EN* self) -> d0: the squared range it notices them from: the follow range, less for whom it sees
; badly unless that is its target already, 2 at least. Leaf
pl_reach:
    ldr x9, [x1, #EN_AI]
    movi d0, #0
    cbz x9, 5f
    ldr d0, [x9, #AI_FOLLOW]
    ldr x10, [x9, #AI_TGT]
    cmp x10, x0
    b.eq 5f
    fmov d1, #1.0
    cmp x0, #1
    b.ne 1f
    ADR x9, _ai_player
    ldr d2, [x9, #PV_VIS]
    fcmp d2, #0.0
    fcsel d1, d1, d2, eq
    ldr w10, [x9, #PV_HEADTYPE]
    ldr w11, [x1, #EN_TYPE]
    add w11, w11, #1
    cmp w10, w11
    b.ne 4f
    fmov d2, #0.5
    fmul d1, d1, d2
    b 4f
1:  ldr w9, [x0, #EN_FLAGS]
    tbz w9, #13, 4f                     ; EF2_INVISIBLE: by the armour it wears
    add x9, x0, #EN_EQUIP + 2*SK_SIZE
    mov w10, #4
    mov w11, #0
2:  ldr w12, [x9, #SK_ITEM]
    ldr w13, [x9, #SK_COUNT]
    cmp w12, #0
    ccmp w13, #0, #4, ne
    cinc w11, w11, gt
    add x9, x9, #SK_SIZE
    subs w10, w10, #1
    b.ne 2b
    scvtf s1, w11
    fmov s2, #0.25
    fmul s1, s1, s2
    FCONST s2, 0.1
    fmaxnm s1, s1, s2
    fcvt d1, s1
    DCONST d2, 0.7
    fmul d1, d2, d1
4:  fmul d0, d0, d1
5:  fmov d1, #2.0
    fmaxnm d0, d0, d1
    fmul d0, d0, d0
    ret

; pl_notice(x0 who, x1 EN* self, w2 PN_*) -> w0 1: TargetingConditions: alive, near enough, and what w2 asks for
.set PN_COMBAT, 1       ; no player that is creative or in a peaceful world
.set PN_SIGHT, 2        ; in sight
.set PN_SPARES, 4       ; and nobody it must never attack
pl_notice:
    ENTER TI_SIZE
    mov x22, x0
    mov x19, x1
    mov w23, w2
    cbz x0, 8f
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    ldr w9, [sp, #TI_FLAGS]
    tbz w9, #0, 8f
    tst w9, #(TIF_SPECTATOR | TIF_HIDDEN)
    b.ne 8f
    ldr x10, [x19, #EN_LEVEL]
    cmp x22, #1
    b.ne 2f
    ADR x11, _ai_player
    ldr x11, [x11, #PV_LEVEL]
    cbz x11, 1f
    cmp x11, x10
    b.ne 8f
1:  tbz w23, #0, 3f
    tst w9, #TIF_CREATIVE
    b.ne 8f
    ldr w11, [x10, #LVL_DIFFICULTY]
    cbz w11, 8f
    b 3f
2:  ldr x11, [x22, #EN_LEVEL]
    cmp x11, x10
    b.ne 8f
    tbz w23, #2, 3f
    mov x0, x22
    bl pl_kind
    cmp w0, #PK_GHAST
    b.eq 8f
3:  mov x0, x22
    mov x1, x19
    bl pl_reach
    fmov d8, d0
    mov x1, sp                          ; TI_POS is 0
    bl pl_dist
    fcmp d0, d8
    b.hi 8f
    mov w0, #1
    tbz w23, #1, 9f
    mov x0, x19
    mov x1, x22
    bl _ai_sees
    LEAVE
8:  mov w0, #0
9:  LEAVE

; ================================================================ senses
; pl_near(w0 1 everybody alive, 0 only those of Lkinds and the player, d0 how far) -> w0 n: Lnw and Lnd get who is around
; x19, nearest first (NEAREST_LIVING_ENTITIES, with its follow range)
pl_near:
    ENTER 48
    mov w22, w0
    fmov d8, d0
    mov x0, x19
    mov x1, sp
    bl _ent_box
    dup v1.2d, v8.d[0]
    ldp q2, q3, [sp]
    ldr q4, [sp, #32]
    fneg d5, d8                         ; min x y | min z, max x | max y z
    mov v5.d[1], v8.d[0]
    fsub v2.2d, v2.2d, v1.2d
    fadd v3.2d, v3.2d, v5.2d
    fadd v4.2d, v4.2d, v1.2d
    stp q2, q3, [sp]
    str q4, [sp, #32]
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    ADR x2, Lnb
    mov w3, #NEAR_CAP
    bl _ent_in_box
    mov w23, w0
    ADR x24, Lnb
    ADR x25, Lnw
    ADR x26, Lnd
    ADR x28, Lkinds
    mov w27, #0
1:  cbz w23, 5f
    sub w23, w23, #1
    ldr x0, [x24], #8
    cmp x0, x19
    b.eq 1b
    ldr w9, [x0, #EN_FLAGS]
    mov w10, #(EF2_ALIVE | EF2_REMOVED)
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
    b.ne 1b
    ldr w9, [x0, #EN_TYPE]
    cbnz w22, 2f
    cmp w9, #256
    b.hs 1b
    ldrb w9, [x28, w9, uxtw]
    cbz w9, 1b
2:  ldr x9, [x0, #EN_AI]                ; what has none is a thing
    cbz x9, 1b
    add x1, x0, #EN_POS
    bl 7f
    b 1b
5:  ADR x9, _ai_player                  ; the player, met last
    ldr w10, [x9, #PV_FLAGS]
    mov w11, #(TIF_PRESENT | TIF_ALIVE)
    bics wzr, w11, w10
    b.ne 6f
    ldr x10, [x9, #PV_LEVEL]
    ldr x11, [x19, #EN_LEVEL]
    cmp x10, #0
    ccmp x10, x11, #4, ne
    b.ne 6f
    add x10, x9, #PV_BOX
    ldp q0, q1, [x10]
    ldr q2, [x10, #32]
    ldp q3, q4, [sp]
    ldr q5, [sp, #32]
    mov d6, v4.d[1]                     ; 3 min x y, 4 min z max x, 5 max y z; the player's 0, 1, 2 likewise
    fcmp d0, d6
    b.pl 6f
    mov d7, v1.d[1]
    fcmp d7, d3
    b.le 6f
    mov d6, v0.d[1]
    fcmp d6, d5
    b.pl 6f
    mov d6, v3.d[1]
    fcmp d2, d6
    b.le 6f
    mov d6, v5.d[1]
    fcmp d1, d6
    b.pl 6f
    mov d6, v2.d[1]
    fcmp d6, d4
    b.le 6f
    mov x0, #1
    add x1, x9, #PV_POS
    bl 7f
6:  mov w0, w27
    LEAVE
; (x0 who, x1 its place): sorted in behind everybody as near
7:  mov x15, x30
    bl pl_dist
    mov x30, x15
    cmp w27, #NEAR_CAP
    b.hs 79f
    mov w9, w27
    add w27, w27, #1
71: cbz w9, 72f
    sub w10, w9, #1
    ldr d1, [x26, w10, uxtw #3]
    fcmp d1, d0
    b.le 72f
    ldr x11, [x25, w10, uxtw #3]
    str d1, [x26, w9, uxtw #3]
    str x11, [x25, w9, uxtw #3]
    mov w9, w10
    b 71b
72: str d0, [x26, w9, uxtw #3]
    str x0, [x25, w9, uxtw #3]
79: ret

; pl_visible(x0 who) -> w0 1: Sensor.isEntityTargetable for x19
pl_visible:
    mov x1, x19
    mov w2, #PN_SIGHT
    b pl_notice

; pl_loved() -> w0 1: the player holds something of #piglin_loved in either hand and is no spectator
pl_loved:
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    mov w0, #0
    tst w10, #TIF_SPECTATOR
    b.ne 9f
    SUB
    ldr w1, [x9, #PV_MAIN]
    ADR x9, Lloved
    ldr w0, [x9]
    bl _tag_has
    cbnz w0, 1f
    ADR x9, _ai_player
    ldr w1, [x9, #PV_OFF]
    ADR x9, Lloved
    ldr w0, [x9]
    bl _tag_has
1:  RETSUB
9:  ret

; pl_repellent(): the nearest block it cannot stand, 8 to the sides and 4 up or down: Manhattan distance, then x, y,
; and south before north
pl_repellent:
    ENTER 16
    ldr w9, [x21, #PR_KIND]
    cmp w9, #PK_HOGLIN
    cset w22, eq
    add w22, w22, #1                    ; the bit of Lrepel
    str wzr, [x21, #PR_HASREP]
    add x0, x19, #EN_POS
    mov x1, sp
    bl pl_block
    mov w28, #99                        ; best distance
    mov w23, #-8                        ; dx
1:  mov w24, #-4                        ; dy
2:  mov w25, #-8                        ; dz
    cmp w23, #0
    cneg w26, w23, mi
    cmp w24, #0
    cneg w9, w24, mi
    add w26, w26, w9
    cmp w26, w28
    b.gt 5f
3:  cmp w25, #0
    cneg w27, w25, mi
    add w27, w26, w27
    ; nearer; or as near at the same x and y with dz > 0, where the one met was its mirror image to the north
    cmp w27, w28
    b.lt 31f
    b.gt 4f
    cmp w25, #0
    b.le 4f
    ldp w9, w10, [x21, #PR_REP]
    ldp w11, w12, [sp]
    add w11, w11, w23
    add w12, w12, w24
    cmp w9, w11
    ccmp w10, w12, #0, eq
    b.ne 4f
31: ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    add w1, w1, w23
    add w2, w2, w24
    add w3, w3, w25
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_get
    cbz w0, 4f
    str w0, [sp, #12]
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    cmp w9, #4096
    b.hs 4f
    ADR x10, Lrepel
    ldrb w9, [x10, w9, uxtw]
    tst w9, w22
    b.eq 4f
    tbz w9, #2, 32f                     ; a soul campfire: only while it burns
    cmp w22, #1
    b.ne 32f
    ldr w0, [sp, #12]
    CSTR x1, "lit"
    bl _st_get
    cbnz w0, 4f                         ; true comes first
32: mov w28, w27
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    add w1, w1, w23
    add w2, w2, w24
    add w3, w3, w25
    mov w9, #1
    stp w9, w1, [x21, #PR_HASREP]
    stp w2, w3, [x21, #PR_REP + 4]
4:  add w25, w25, #1
    cmp w25, #8
    b.le 3b
5:  add w24, w24, #1
    cmp w24, #4
    b.le 2b
    add w23, w23, #1
    cmp w23, #8
    b.le 1b
    LEAVE

; pl_sense(): what its own sensor finds: PiglinSpecificSensor, PiglinBruteSpecificSensor or HoglinSpecificSensor
pl_sense:
    ENTER
    ldr w22, [x21, #PR_KIND]
    cmp w22, #PK_BRUTE
    b.eq 1f
    bl pl_repellent
1:  mov w0, #0
    ldr d0, [x20, #AI_FOLLOW]
    bl pl_near
    mov w23, w0
    ADR x24, Lnw
    str wzr, [x21, #PR_NNEAR]
    cmp w22, #PK_BRUTE
    b.eq 2f
    str wzr, [x21, #PR_LOVED]
    str wzr, [x21, #PR_GOLDLESS]
    stp wzr, wzr, [x21, #PR_NPIG]
    str wzr, [x21, #PR_NADULT]
    str xzr, [x21, #PR_NEARPIG]
    str xzr, [x21, #PR_ZOMB]
    str xzr, [x21, #PR_NEMESIS]
    str xzr, [x21, #PR_BABYHOG]
2:  cbz w23, 90f
    sub w23, w23, #1
    ldr x25, [x24], #8
    mov x0, x25
    bl pl_kind
    mov w26, w0
    cmp x25, #1
    b.eq 7f
    ldr w9, [x25, #EN_FLAGS]
    ubfx w27, w9, #7, #1                ; a baby
    cmp w22, #PK_HOGLIN
    b.eq 6f
    sub w9, w26, #1                     ; piglins and brutes
    cmp w9, #1
    b.hi 3f
    cbnz w27, 2b
    ldr w9, [x21, #PR_NNEAR]
    cmp w9, #ID_CAP
    b.hs 21f
    ldr w10, [x25, #EN_ID]
    add x11, x21, #PR_NEAR
    str w10, [x11, w9, uxtw #2]
    add w9, w9, #1
    str w9, [x21, #PR_NNEAR]
21: cmp w22, #PK_BRUTE
    b.eq 2b
    mov x0, x25
    bl pl_visible
    cbz w0, 2b
    ldr w9, [x21, #PR_NPIG]
    add w9, w9, #1
    str w9, [x21, #PR_NPIG]
22: ldr w9, [x21, #PR_NADULT]
    cmp w9, #ID_CAP
    b.hs 2b
    ldr w10, [x25, #EN_ID]
    add x11, x21, #PR_ADULTS
    str w10, [x11, w9, uxtw #2]
    add w9, w9, #1
    str w9, [x21, #PR_NADULT]
    b 2b
3:  cmp w22, #PK_BRUTE
    b.eq 2b
    mov w9, #PR_NEMESIS
    cmp w26, #PK_WITHERSKEL
    b.eq 4f
    cmp w26, #PK_WITHER
    b.eq 4f
    mov w9, #PR_ZOMB
    cmp w26, #PK_ZPIGLIN
    b.eq 4f
    cmp w26, #PK_ZOGLIN
    b.eq 4f
    cmp w26, #PK_HOGLIN
    b.ne 2b
    mov w9, #PR_BABYHOG
    cbnz w27, 4f
    mov x0, x25
    bl pl_visible
    ldr w9, [x21, #PR_NHOG]
    add w9, w9, w0
    str w9, [x21, #PR_NHOG]
    b 2b
4:  add x28, x21, x9                    ; the nearest of its sort
    ldr x9, [x28]
    cbnz x9, 2b
    mov x0, x25
    bl pl_visible
    cbz w0, 2b
    mov x0, x28
    mov x1, x25
    bl _ai_remember
    b 2b
6:  cbnz w27, 2b                        ; a hoglin: adult piglins, not the brutes, and its own
    cmp w26, #PK_PIGLIN
    b.eq 61f
    cmp w26, #PK_HOGLIN
    b.ne 2b
    mov x0, x25
    bl pl_visible
    cbz w0, 2b
    ldr w9, [x21, #PR_NHOG]
    add w9, w9, #1
    str w9, [x21, #PR_NHOG]
    b 22b
61: mov x0, x25
    bl pl_visible
    cbz w0, 2b
    ldr w9, [x21, #PR_NPIG]
    add w9, w9, #1
    str w9, [x21, #PR_NPIG]
    cmp w9, #1
    b.ne 2b
    add x0, x21, #PR_NEARPIG
    mov x1, x25
    bl _ai_remember
    b 2b
7:  cmp w22, #PK_PIGLIN                 ; the player: gold in its hands, gold on its body
    b.ne 2b
    mov x0, #1
    bl pl_visible
    cbz w0, 2b
    bl pl_loved
    str w0, [x21, #PR_LOVED]
    ADR x9, _hostile_gold
    ldr w9, [x9]
    cbnz w9, 2b
    mov x0, #1
    mov x1, x19
    mov w2, #PN_COMBAT
    bl pl_notice
    cbz w0, 2b
    ADR x9, _ai_player
    ldr w9, [x9, #PV_ID]
    add w9, w9, #1
    str w9, [x21, #PR_GOLDLESS]
    b 2b
90: LEAVE

; pl_goldless() -> w0 1: the player it noticed without gold is this one. Leaf
pl_goldless:
    ldr w9, [x21, #PR_GOLDLESS]
    ADR x10, _ai_player
    ldr w10, [x10, #PV_ID]
    add w10, w10, #1
    cmp w9, #0
    ccmp w9, w10, #0, ne
    cset w0, eq
    ret

; pl_senses(): Brain.tickSensors, those that change something
pl_senses:
    SUB
    ldr w9, [x21, #PR_KIND]
    cmp w9, #PK_PIGLIN
    b.ne 1f
    ldr w9, [x21, #PR_HURTIN]
    subs w9, w9, #1
    mov w10, #20
    csel w9, w9, w10, gt
    str w9, [x21, #PR_HURTIN]
    b.gt 1f
    ldr w9, [x20, #AI_LASTDMG]          ; HurtBySensor: forgotten after 40 ticks
    ldr w10, [x20, #AI_LASTDMGAGE]
    ldr w11, [x19, #EN_AGE]
    sub w10, w11, w10
    cmp w10, #40
    cset w10, le
    bic w10, w10, w9, lsr #31
    str w10, [x21, #PR_HURT]
1:  ldr w9, [x21, #PR_SENSE]
    subs w9, w9, #1
    mov w10, #20
    csel w9, w9, w10, gt
    str w9, [x21, #PR_SENSE]
    b.gt 2f
    bl pl_sense
2:  RETSUB

; ================================================================ whom it knows
; on to \to when x19 is a baby. w9
.macro BABY to
    ldr w9, [x19, #EN_FLAGS]
    tbnz w9, #7, \to                    ; EF2_BABY
.endm
; pl_where(x0 who, not 0) -> x0 its f64[3] position. Leaf, x9
pl_where:
    ADR x9, _ai_player
    add x9, x9, #PV_POS
    cmp x0, #1
    add x0, x0, #EN_POS
    csel x0, x9, x0, eq
    ret
; pl_far(x0 who, not 0) -> d0 its squared distance from x19. x9, d1-d5
pl_far:
    mov x10, x30
    bl pl_where
    mov x1, x0
    mov x30, x10
    b pl_dist
; pl_alive(x0 who) -> w0 1. Leaf, x9
pl_alive:
    cmp x0, #1
    b.lo 1f
    b.ne 2f
    ADR x9, _ai_player
    ldr w0, [x9, #PV_FLAGS]
    and w0, w0, #1                      ; TIF_ALIVE
    ret
1:  mov w0, #0
    ret
2:  ldr w0, [x0, #EN_FLAGS]
    mov w9, #(EF2_ALIVE | EF2_REMOVED)
    and w0, w0, w9
    cmp w0, #EF2_ALIVE
    cset w0, eq
    ret
; pl_offhand() -> w0 1: its other hand holds something. Leaf
pl_offhand:
    ldr w9, [x19, #EN_EQUIP + SK_SIZE + SK_ITEM]
    ldr w10, [x19, #EN_EQUIP + SK_SIZE + SK_COUNT]
    cmp w9, #0
    ccmp w10, #0, #4, ne
    cset w0, gt
    ret
; pl_canhunt() -> w0 1: AbstractPiglin.canHunt of x19: a piglin without CannotHunt. Leaf
pl_canhunt:
    ldr w9, [x21, #PR_KIND]
    ldr w10, [x19, #HD_FLAGS]
    cmp w9, #PK_PIGLIN
    cset w0, eq
    bic w0, w0, w10, lsr #21            ; HDF_NOHUNT
    ret
; pl_huntable(x0 who) -> w0 1: an adult hoglin that can be hunted. x9, x10
pl_huntable:
    mov x10, x0
    mov x11, x30
    bl pl_kind
    mov x30, x11
    cmp w0, #PK_HOGLIN
    cset w0, eq
    cbz w0, 1f
    ldr w9, [x10, #EN_FLAGS]
    bic w0, w0, w9, lsr #7              ; EF2_BABY
    ldr w9, [x10, #HD_FLAGS]
    bic w0, w0, w9, lsr #21             ; HDF_NOHUNT: CannotBeHunted
1:  ret

; pl_nearzomb() -> x0 the zombified piglin or zoglin it sees nearer than 6 blocks, or 0: isNearZombified
pl_nearzomb:
    SUB
    add x0, x21, #PR_ZOMB
    bl _ai_who
    cbz x0, 1f
    str x0, [sp, #-16]!
    bl pl_far
    ldr x0, [sp], #16
    mov w9, #36
    scvtf d1, w9
    fcmp d0, d1
    csel x0, x0, xzr, mi
1:  RETSUB

; pl_angryvalid() -> x0 whom it is angry at, if it may attack that one, seen or not, or 0
pl_angryvalid:
    ldr w9, [x21, #PR_ANGER]
    cmp w9, #0
    b.gt 1f
    mov x0, #0
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    add x0, x21, #PR_ANGRY
    bl _ai_who
    str x0, [sp, #16]
    mov x1, x19
    mov w2, #(PN_COMBAT | PN_SPARES)
    bl pl_notice
    ldr x9, [sp, #16]
    cmp w0, #0
    csel x0, x9, xzr, ne
    ldp x29, x30, [sp], #32
    ret

; pl_playerseen() -> x0 1: a player it sees and may attack, or 0
pl_playerseen:
    SUB
    mov x0, #1
    mov x1, x19
    mov w2, #(PN_COMBAT | PN_SIGHT)
    bl pl_notice
    mov w0, w0
    RETSUB
; pl_univseen() -> x0 1: the same while UNIVERSAL_ANGER lasts
pl_univseen:
    ldr w9, [x21, #PR_UNIV]
    cmp w9, #0
    b.gt pl_playerseen
    mov x0, #0
    ret

; pl_angryfind() -> x0 the anger's part of findNearestValidAttackTarget, or 0: piglin_angry_branch, brute_angry_branch
pl_angryfind:
    SUB
    ldr w9, [x21, #PR_KIND]
    cmp w9, #PK_BRUTE
    b.eq 1f
    BABY 8f
    ldr w9, [x21, #PR_ACT]
    cmp w9, #PA_AVOID
    b.eq 8f
    bl pl_nearzomb
    cbnz x0, 8f
1:  bl pl_angryvalid
    cbnz x0, 9f
    ldr w9, [x21, #PR_KIND]
    cmp w9, #PK_PIGLIN
    b.ne 8f
    bl pl_univseen
    b 9f
8:  mov x0, #0
9:  RETSUB

; pl_nemesis() -> x0 a wither skeleton or a wither: the one its sensor found, while it lives, else the nearest it sees
pl_nemesis:
    SUB
    ldr w9, [x21, #PR_KIND]
    cmp w9, #PK_PIGLIN
    b.ne 1f
    add x0, x21, #PR_NEMESIS
    bl _ai_who
    cbz x0, 1f
    ldr w9, [x0, #EN_FLAGS]
    tbnz w9, #0, 2f                     ; EF2_ALIVE
1:  mov x0, x19
    ldr d0, [x20, #AI_FOLLOW]
    ADR x1, Ltl_nemesis
    mov x2, #0
    bl _ai_nearest
2:  RETSUB

; pl_find() -> x0 whom it should attack now, or 0: findNearestValidAttackTarget, whole and in its order
pl_find:
    SUB
    ldr w9, [x21, #PR_KIND]
    cmp w9, #PK_BRUTE
    b.eq 5f
    bl pl_nearzomb
    cbnz x0, 8f
    bl pl_angryvalid
    cbnz x0, 9f
    bl pl_univseen
    cbnz x0, 9f
    bl pl_nemesis
    cbnz x0, 9f
    bl pl_goldless
    cbz w0, 8f
    bl pl_playerseen
    b 9f
5:  bl pl_angryvalid
    cbnz x0, 9f
    bl pl_playerseen
    cbnz x0, 9f
    bl pl_nemesis
    b 9f
8:  mov x0, #0
9:  RETSUB

; pl_activity() -> w0 PA_*: setActiveActivityToFirstValid
pl_activity:
    SUB
    ldr w9, [x21, #PR_KIND]
    cmp w9, #PK_PIGLIN
    b.ne 2f
    ldr w9, [x21, #PR_SEENADM]
    cmp w9, #0
    b.gt 1f
    ldr w9, [x21, #PR_USING]
    cmp w9, #0
    b.le 2f
    bl pl_offhand
    cbz w0, 2f
1:  mov w0, #PA_ADMIRE
    b 9f
2:  bl pl_target
    cbz x0, 3f
    mov w0, #PA_FIGHT
    b 9f
3:  mov w0, #PA_AVOID
    ldr w9, [x21, #PR_AVOIDTTL]
    cmp w9, #0
    b.gt 9f
    ldr w9, [x21, #PR_KIND]
    cmp w9, #PK_PIGLIN
    b.ne 8f
    mov w0, #PA_CELEBRATE
    ldr w9, [x21, #PR_CELEB]
    ldr w10, [x21, #PR_HASHOME]
    cmp w9, #0
    ccmp w10, #0, #4, gt
    b.ne 9f
    mov w0, #PA_RIDE
    ldr w9, [x21, #PR_RIDETTL]
    cmp w9, #0
    b.gt 9f
8:  mov w0, #PA_IDLE
9:  RETSUB

; ================================================================ anger
; pl_huntwait(): no hunt for 30 to 120 seconds: dontKillAnyMoreHoglinsForAWhile
pl_huntwait:
    SUB
    mov w0, #600
    mov w1, #2400
    bl pl_between
    str x0, [x21, #PR_HUNT]
    RETSUB

; pl_anger(x0 who, w1 1 = it is a hoglin that is hunted from now on): setAngerTarget without the target itself
pl_anger:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    mov w9, #600
    str w9, [x21, #PR_ANGER]
    str xzr, [x21, #PR_CANT]
    mov x1, x0
    add x0, x21, #PR_ANGRY
    bl _ai_remember
    ldr w9, [sp, #24]
    cbz w9, 1f
    bl pl_canhunt
    cbz w0, 1f
    bl pl_huntwait
1:  ldr x9, [sp, #16]
    cmp x9, #1
    b.eq 2f
    mov w9, #1                          ; what a save said of a player holds no longer
    str w9, [x21, #PR_GUARDED]
2:  ldp x29, x30, [sp], #32
    ret

; pl_give(x0 EN* another piglin or brute, x1 who): it is told of an enemy: takes it unless it is angry at somebody nearer
; or cannot attack it (broadcastAngerTarget, setAngerTargetIfCloserThanCurrent, setAngerTarget)
pl_give:
    ENTER
    mov x19, x0
    mov x22, x1
    bl pl_alive
    cbz w0, 9f
    ldr x20, [x19, #EN_AI]
    cbz x20, 9f
    mov x0, x19
    bl _piglin_rec
    cbz x0, 9f
    mov x21, x0
    ldr w23, [x21, #PR_KIND]
    cmp w23, #PK_HOGLIN
    b.eq 9f
    mov x0, x22
    bl pl_kind
    cmp w0, #PK_HOGLIN
    cset w24, eq
    b.ne 1f
    bl pl_canhunt                       ; a hoglin: only for those that hunt, and only one that is hunted
    cbz w0, 9f
    mov x0, x22
    bl pl_huntable
    cbz w0, 9f
1:  ldr w9, [x21, #PR_ANGER]
    cmp w9, #0
    b.le 2f
    add x0, x21, #PR_ANGRY
    bl _ai_who
    cbz x0, 2f
    cmp x0, x22
    b.eq 9f
    bl pl_far
    fmov d8, d0
    mov x0, x22
    bl pl_far
    fcmp d8, d0
    b.mi 9f
2:  mov x0, x22
    mov x1, x19
    mov w2, #PN_COMBAT
    bl pl_notice
    cbz w0, 9f
    mov x0, x19
    mov x1, x22
    bl _ai_set_target
    mov x0, x22
    mov w1, w24
    bl pl_anger
    cmp x22, #1
    ccmp w23, #PK_PIGLIN, #0, eq
    b.ne 9f
    ADR x9, _ai_world
    ldr w9, [x9, #AW_FLAGS]
    tst w9, #AWF_UNIANGER
    b.eq 9f
    mov w9, #600
    str w9, [x21, #PR_UNIV]
9:  LEAVE

; pl_tell(x0 who): broadcastAngerTarget: every adult piglin and brute its sensor listed hears of it
pl_tell:
    ENTER
    mov x22, x0
    bl pl_alive
    cbz w0, 9f
    ldr w23, [x21, #PR_NNEAR]
    add x24, x21, #PR_NEAR
1:  cbz w23, 9f
    sub w23, w23, #1
    ldr w0, [x24], #4
    bl _ent_by_id
    cbz x0, 1b
    mov x1, x22
    bl pl_give
    b 1b
9:  LEAVE

; _piglin_open(EN*) -> w0 1: nothing that fills its block at 31 points between its middle and the player's eyes
; (game/mobs/piglins.rs can_see)
FN _piglin_open
    ENTER 48
    mov x19, x0
    ldp d8, d9, [x0, #EN_POS]
    ldr d10, [x0, #EN_POS + 16]
    ldr s0, [x0, #EN_HEIGHT]
    fcvt d0, s0
    fmov d1, #0.5
    fmul d0, d0, d1
    fadd d9, d9, d0
    ADR x9, _ai_player
    ldp d11, d12, [x9, #PV_POS]
    ldr d13, [x9, #PV_POS + 16]
    DCONST d0, 1.62
    fadd d12, d12, d0
    fsub d11, d11, d8
    fsub d12, d12, d9
    fsub d13, d13, d10
    mov w22, #1
1:  scvtf d14, w22
    fmov d0, #0.125
    fmul d14, d14, d0
    fmov d0, #0.25
    fmul d14, d14, d0                   ; / 32
    fmul d0, d11, d14
    fmul d1, d12, d14
    fmul d2, d13, d14
    fadd d0, d8, d0
    fadd d1, d9, d1
    fadd d2, d10, d2
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_get
    cbz w0, 2f
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tst w9, #SF_FULLCOLL
    b.ne 8f
2:  add w22, w22, #1
    cmp w22, #32
    b.ne 1b
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; pl_univ(x0 EN*, w1 1 = it was hit itself): under the universal_anger rule it is angry at the nearest player it can attack
; and see (set_universal_anger_target); who was hit takes the player who did it, if it sees none
pl_univ:
    ENTER
    mov x19, x0
    mov w22, w1
    ldr x20, [x19, #EN_AI]
    cbz x20, 9f
    bl _piglin_rec
    cbz x0, 9f
    mov x21, x0
    mov x0, x19
    bl pl_alive
    cbz w0, 9f
    cbnz w22, 1f
    BABY 9f
    ADR x9, _ai_player
    ldr w9, [x9, #PV_FLAGS]
    mov w10, #(TIF_ALIVE | TIF_CREATIVE | TIF_SPECTATOR)
    and w9, w9, w10
    cmp w9, #TIF_ALIVE
    b.ne 9f
    mov x0, #1
    bl pl_far
    ldr d1, [x20, #AI_FOLLOW]
    fmul d1, d1, d1
    fcmp d0, d1
    b.hi 9f
    mov x0, x19
    bl _piglin_open
    cbz w0, 9f
1:  mov x0, x19
    mov x1, #1
    bl _ai_set_target
    bl pl_guardanger
    ldr w9, [x21, #PR_KIND]
    cmp w9, #PK_PIGLIN
    b.ne 9f
    mov w9, #600
    str w9, [x21, #PR_UNIV]
9:  LEAVE

; pl_guardanger(): ANGRY_AT is the player, with the UUID a save keeps, for 600 ticks
pl_guardanger:
    SUB
    mov w9, #600
    str w9, [x21, #PR_ANGER]
    str xzr, [x21, #PR_CANT]
    mov w9, #2
    str w9, [x21, #PR_GUARDED]
    ADR x9, _passive_player_uuid
    ldp x10, x11, [x9]
    add x9, x21, #PR_UUID
    stp x10, x11, [x9]
    add x0, x21, #PR_ANGRY
    mov x1, #1
    bl _ai_remember
    RETSUB

; pl_tellall(): broadcastUniversalAnger, x19 first
pl_tellall:
    ENTER
    mov x0, x19
    mov w1, #1
    bl pl_univ
    ldr w23, [x21, #PR_NNEAR]
    add x24, x21, #PR_NEAR
1:  cbz w23, 9f
    sub w23, w23, #1
    ldr w0, [x24], #4
    bl _ent_by_id
    cbz x0, 1b
    mov w1, #0
    bl pl_univ
    b 1b
9:  LEAVE

; ================================================================ retreat
; pl_setavoid(x0 who or 0, x1 f64[3] where, w2 ticks): AVOID_TARGET. Leaf but for _ai_remember
pl_setavoid:
    SUB
    ldp x9, x10, [x1]
    ldr x11, [x1, #16]
    stp x9, x10, [x21, #PR_AVOIDAT]
    str x11, [x21, #PR_AVOIDAT + 16]
    add w2, w2, #1
    str w2, [x21, #PR_AVOIDTTL]
    mov x1, x0
    add x0, x21, #PR_AVOID
    bl _ai_remember
    RETSUB

; pl_flee(x0 who or 0, x1 f64[3] where): forgets its target and its way and avoids that one for 5 to 20 seconds; a piglin
; also forgets its anger and does not hunt for a while: setAvoidTarget, setAvoidTargetAndDontHuntForAWhile
pl_flee:
    ENTER
    mov x22, x0
    mov x23, x1
    ldr w24, [x21, #PR_KIND]
    cmp w24, #PK_HOGLIN
    b.eq 1f
    str wzr, [x21, #PR_ANGER]
    str xzr, [x21, #PR_ANGRY]
1:  bl pl_drop
    mov x0, x19
    bl _nav_stop
    mov w0, #100
    mov w1, #400
    bl pl_between
    mov w2, w0
    mov x0, x22
    mov x1, x23
    bl pl_setavoid
    cmp w24, #PK_HOGLIN
    b.eq 9f
    bl pl_huntwait
9:  LEAVE

; pl_retreat(x0 who or 0, x1 f64[3] where): from the nearest of that one, whom it avoids and whom it attacks:
; retreatFromNearestTarget
pl_retreat:
    ENTER
    mov x22, x0
    mov x23, x1
    bl pl_dist
    fmov d8, d0
    ldr w9, [x21, #PR_AVOIDTTL]
    cmp w9, #0
    b.le 1f
    add x1, x21, #PR_AVOIDAT
    bl pl_dist
    fcmp d0, d8
    b.pl 1f
    fmov d8, d0
    add x0, x21, #PR_AVOID
    bl _ai_who
    mov x22, x0
    add x23, x21, #PR_AVOIDAT
1:  bl pl_target
    cbz x0, 2f
    mov x24, x0
    bl pl_far
    fcmp d0, d8
    b.pl 2f
    mov x22, x24
    mov x0, x24
    bl pl_where
    mov x23, x0
2:  mov x0, x22
    mov x1, x23
    bl pl_flee
    LEAVE

; pl_retreatall(x0 who, x1 f64[3] where): broadcastRetreat: the adults of its kind that it sees do so when their next turn
; starts. The brutes do not
pl_retreatall:
    ENTER
    mov x22, x0
    mov x23, x1
    ldr w24, [x21, #PR_NADULT]
    add x25, x21, #PR_ADULTS
    ldr w26, [x21, #PR_KIND]
1:  cbz w24, 9f
    sub w24, w24, #1
    ldr w0, [x25], #4
    bl _ent_by_id
    cbz x0, 1b
    bl _piglin_rec
    cbz x0, 1b
    ldr w9, [x0, #PR_KIND]
    cmp w9, w26
    b.ne 1b
    ldr w9, [x0, #PR_NRET]
    cmp w9, #RET_CAP
    b.hs 1b
    add w10, w9, #1
    str w10, [x0, #PR_NRET]
    mov w10, #RET_SIZE
    umaddl x0, w9, w10, x0
    add x0, x0, #PR_RET
    ldp x9, x10, [x23]
    ldr x11, [x23, #16]
    stp x9, x10, [x0, #WH_SIZE]
    str x11, [x0, #WH_SIZE + 16]
    mov x1, x22
    bl _ai_remember
    b 1b
9:  LEAVE

; pl_hogsmore() -> w0 1: a piglin sees more hoglins than piglins with itself: hoglinsOutnumberPiglins. Leaf
pl_hogsmore:
    ldp w9, w10, [x21, #PR_NPIG]
    add w9, w9, #1
    cmp w10, w9
    cset w0, gt
    ret
; pl_pigsmore() -> w0 1: an adult hoglin sees more piglins than hoglins with itself: piglinsOutnumberHoglins. Leaf
pl_pigsmore:
    ldp w9, w10, [x21, #PR_NPIG]
    add w10, w10, #1
    cmp w9, w10
    cset w0, gt
    ldr w9, [x19, #EN_FLAGS]
    bic w0, w0, w9, lsr #7              ; EF2_BABY
    ret

; ================================================================ somebody hit it
; pl_further(x0 who) -> w0 1: more than 4 blocks further away than its target
pl_further:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl pl_target
    cbz x0, 1f
    bl pl_far
    str d0, [sp, #24]
    ldr x0, [sp, #16]
    bl pl_far
    ldr d1, [sp, #24]
    fmov d2, #16.0
    fadd d1, d1, d2
    fcmp d0, d1
    cset x0, gt
1:  ldp x29, x30, [sp], #32
    ret

; pl_hoghurt(x22 who, x23 f64[3] where) -> w0 1 its hurt-by goal may answer, 0 the hit is used up: HoglinAi.wasHurtBy
pl_hoghurt:
    ENTER
    str wzr, [x21, #PR_PACIFIED]
    str xzr, [x21, #PR_BREED]
    BABY 7f
    mov x0, x22
    bl pl_kind
    cmp w0, #PK_HOGLIN
    b.eq 8f
    cmp w0, #PK_PIGLIN
    b.ne 1f
    ldr w9, [x21, #PR_ACT]
    cmp w9, #PA_AVOID
    b.eq 8f
1:  mov x0, x22
    bl pl_further
    cbnz w0, 8f
    mov x0, x22
    mov x1, x19
    mov w2, #(PN_COMBAT | PN_SIGHT)
    bl pl_notice
    cbz w0, 8f
    mov x0, x22
    bl pl_hogtell
    mov w0, #1
    LEAVE
7:  mov x0, x22
    mov x1, x23
    bl pl_retreat
8:  mov w0, #0
    LEAVE

; pl_hogtell(x0 who): HoglinAi.broadcastAttackTarget: the adults it sees go for it too, unless they are pacified or after
; somebody nearer; either way they leave their partner
pl_hogtell:
    ENTER
    mov x22, x0
    ldr w23, [x21, #PR_NADULT]
    add x24, x21, #PR_ADULTS
1:  cbz w23, 9f
    sub w23, w23, #1
    ldr w0, [x24], #4
    bl _ent_by_id
    cbz x0, 1b
    mov x19, x0
    ldr x20, [x0, #EN_AI]
    cbz x20, 1b
    bl _piglin_rec
    cbz x0, 1b
    mov x21, x0
    ldr w9, [x21, #PR_PACIFIED]
    cmp w9, #0
    b.gt 1b
    str xzr, [x21, #PR_BREED]
    bl pl_target
    cbz x0, 2f
    mov x25, x0
    bl pl_alive
    cbz w0, 2f
    mov x0, x25
    bl pl_far
    fmov d8, d0
    mov x0, x22
    bl pl_far
    fcmp d8, d0
    b.mi 1b
2:  mov x0, x19
    mov x1, x22
    bl _ai_set_target
    b 1b
9:  LEAVE

; pl_pighurt(x22 who, x23 f64[3] where) -> w0 as pl_hoghurt: PiglinAi.wasHurtBy, PiglinBruteAi.wasHurtBy
pl_pighurt:
    ENTER
    ldr w24, [x21, #PR_KIND]
    mov x0, x22
    bl pl_kind
    mov w25, w0
    cmp w25, #PK_PIGLIN                 ; nobody answers a piglin, no brute a brute
    b.eq 7f
    cmp w25, #PK_BRUTE
    ccmp w24, #PK_BRUTE, #0, eq
    b.eq 7f
    bl pl_offhand
    cbz w0, 1f
    str wzr, [x21, #PR_USING]           ; the admired thing is put away, for nothing
    mov w9, #1
    str w9, [x21, #PR_HITSTOP]
    mov x0, x19
    bl _piglin_admired
1:  str wzr, [x21, #PR_SEENADM]
    cmp x22, #1
    b.ne 2f
    mov w9, #400
    str w9, [x21, #PR_ADMOFF]
2:  str xzr, [x21, #PR_CELEB]           ; and PR_DANCE
    cmp w24, #PK_PIGLIN
    b.ne 3f
    str wzr, [x21, #PR_HASHOME]
3:  ldr w9, [x21, #PR_AVOIDTTL]         ; it avoids another sort: no longer
    cmp w9, #0
    b.le 5f
    add x0, x21, #PR_AVOID
    bl _ai_who
    cmp x0, #1
    b.lo 4f
    ccmp x22, #1, #4, ne
    b.eq 45f                            ; one of them is the player
    ldr w9, [x0, #EN_TYPE]
    ldr w10, [x22, #EN_TYPE]
    cmp w9, w10
    b.eq 5f
4:  str wzr, [x21, #PR_AVOIDTTL]
    b 5f
45: cmp x0, x22
    b.ne 4b
5:  ldr w9, [x19, #EN_FLAGS]
    tbz w9, #7, 6f
    mov x0, x22                         ; a baby runs five seconds and calls the others
    mov x1, x23
    mov w2, #100
    bl pl_setavoid
    mov x0, x22
    mov x1, x19
    mov w2, #PN_COMBAT
    bl pl_notice
    cbz w0, 8f
    mov x0, x22
    bl pl_tell
    b 8f
6:  cmp w25, #PK_HOGLIN
    ccmp w24, #PK_PIGLIN, #0, eq
    b.ne 61f
    bl pl_hogsmore
    cbz w0, 61f
    mov x0, x22
    mov x1, x23
    bl pl_flee
    mov x0, x22
    mov x1, x23
    bl pl_retreatall
    b 8f
61: ldr w9, [x21, #PR_ACT]              ; maybeRetaliate
    cmp w9, #PA_AVOID
    b.eq 8f
    mov x0, x22
    mov x1, x19
    mov w2, #PN_COMBAT
    bl pl_notice
    cbz w0, 8f
    mov x0, x22
    bl pl_further
    cbnz w0, 8f
    ADR x9, _ai_world
    ldr w9, [x9, #AW_FLAGS]
    cmp x22, #1
    b.ne 62f
    tst w9, #AWF_UNIANGER
    b.eq 62f
    bl pl_tellall
    b 7f
62: mov x0, x22
    cmp w25, #PK_HOGLIN
    cset w1, eq
    bl pl_anger
    mov x0, x22
    bl pl_tell
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; _piglin_before(EN*): before its goals run: the retreats it was told of, a hit it has not answered yet, and the
; celebration (before_goals). A brute's every living tick, the others' only with a mind
FN _piglin_before
    MIND 0, 9f
    ldr w24, [x21, #PR_NRET]
    str wzr, [x21, #PR_NRET]
    add x25, x21, #PR_RET
1:  cbz w24, 2f
    sub w24, w24, #1
    mov x0, x25
    bl _ai_who
    add x1, x25, #WH_SIZE
    bl pl_retreat
    add x25, x25, #RET_SIZE
    b 1b
2:  add x0, x20, #AI_HURTBY
    bl _ai_who
    cbz x0, 5f
    mov x22, x0
    ldr w9, [x20, #AI_HURTBYAGE]
    ldr w10, [x21, #PR_HURTSEEN]
    cmp w9, w10
    b.eq 5f
    str w9, [x21, #PR_HURTSEEN]
    bl pl_where
    mov x23, x0
    ldr w9, [x21, #PR_KIND]
    cmp w9, #PK_HOGLIN
    b.eq 3f
    bl pl_pighurt
    b 4f
3:  bl pl_hoghurt
4:  cbnz w0, 5f
    stp xzr, xzr, [x20, #AI_HURTBY]
5:  ldr w9, [x21, #PR_KIND]
    cmp w9, #PK_PIGLIN
    b.ne 9f
    bl pl_celebrate
9:  LEAVE

; pl_celebrate(): StartCelebratingIfTargetDead: 300 ticks where its target died, one time in ten with a dance if that was
; a hoglin
pl_celebrate:
    ENTER 32
    ldr w9, [x21, #PR_CELEB]
    cmp w9, #0
    b.le 1f
    subs w9, w9, #1
    str w9, [x21, #PR_CELEB]
    b.ne 9f
    str wzr, [x21, #PR_DANCE]
    str wzr, [x21, #PR_HASHOME]
1:  bl pl_target
    cbz x0, 9f
    mov x22, x0
    bl pl_alive
    cbnz w0, 9f
    mov x0, x22
    bl pl_kind
    cmp w0, #PK_HOGLIN
    b.ne 2f
    bl pl_now                           ; wantsToDance: a random of its own, seeded with the time
    mov x1, x0
    mov x0, sp
    bl _lr_seed
    mov x0, sp
    bl _lr_float
    FCONST s1, 0.1
    fcmp s0, s1
    b.pl 2f
    mov w9, #1
    str w9, [x21, #PR_DANCE]
2:  mov w9, #300
    str w9, [x21, #PR_CELEB]
    mov x0, x22
    bl pl_where
    add x1, x21, #PR_HOME
    bl pl_block
    mov w9, #1
    str w9, [x21, #PR_HASHOME]
9:  LEAVE

; ================================================================ the brain's turn
; counts the i32 \at of the mind down to 0. w9
.macro COUNT at
    ldr w9, [x21, #\at]
    cmp w9, #0
    cset w10, gt
    sub w9, w9, w10
    str w9, [x21, #\at]
.endm
; pl_tickanger() -> w0 1: its anger ended in this tick
pl_tickanger:
    mov w0, #0
    ldr w9, [x21, #PR_ANGER]
    subs w9, w9, #1
    b.lt 1f
    str w9, [x21, #PR_ANGER]
    b.ne 1f
    str xzr, [x21, #PR_ANGRY]
    mov w0, #1
1:  ret

; pl_forget() -> w0 1: an anger ended: Brain.forgetOutdatedMemories
pl_forget:
    SUB
    COUNT PR_AVOIDTTL
    COUNT PR_RIDETTL
    ldr w9, [x21, #PR_KIND]
    cmp w9, #PK_PIGLIN
    b.eq 1f
    COUNT PR_PACIFIED
    mov w0, #0
    b 9f
1:  ldr x9, [x21, #PR_HUNT]             ; for ever stays; 0 is still there in its last tick
    mov x10, #0x7fffffffffffffff
    cmp x9, x10
    b.eq 2f
    cmp x9, #0
    mov x10, #-1
    sub x9, x9, #1
    csel x9, x9, x10, gt
    str x9, [x21, #PR_HUNT]
2:  bl pl_tickanger
    COUNT PR_ADMOFF
    COUNT PR_WALKOFF
    COUNT PR_SEENADM
    COUNT PR_ATE
    ldr w9, [x21, #PR_UNIV]
    cmp w9, #1
    cset w10, eq
    orr w0, w0, w10
    COUNT PR_UNIV
9:  RETSUB

; _piglin_step(EN*, AI*): Brain.tick after the goals: brain_step, brute_step. The conversion is hostile.s's
FN _piglin_step
    MIND 0, 9f
    ldr w22, [x21, #PR_KIND]
    cmp w22, #PK_BRUTE
    b.eq 7f
    bl pl_forget
    mov w23, w0
    bl pl_senses
    ldr w9, [x21, #PR_AVOIDTTL]
    cmp w9, #0
    b.le 1f
    add x0, x21, #PR_AVOID
    bl _ai_who
    cbz x0, 1f
    bl pl_where
    ldp x9, x10, [x0]
    ldr x11, [x0, #16]
    stp x9, x10, [x21, #PR_AVOIDAT]
    str x11, [x21, #PR_AVOIDAT + 16]
1:  cmp w22, #PK_HOGLIN
    b.eq 4f
    ldr w9, [x19, #EN_AGE]
    add w9, w9, #1
    str w9, [x21, #PR_TURN]
    bl pl_startavoid
    ldr w9, [x21, #PR_USING]            ; what it admires, until the time is up
    cmp w9, #0
    b.le 2f
    bl pl_offhand
    cbz w0, 2f
    ldr w9, [x21, #PR_USING]
    subs w9, w9, #1
    str w9, [x21, #PR_USING]
    b.ne 2f
    mov x0, x19
    bl _piglin_admired
2:  mov w0, w23
    bl pl_check
    ldr w9, [x21, #PR_ACT]
    cmp w9, #PA_IDLE
    b.ne 5f
    bl pl_babyride
    b 5f
4:  ldr w9, [x21, #PR_PACIFIED]         ; BecomePassiveIfMemoryPresent(NEAREST_REPELLENT, 200)
    cmp w9, #0
    b.gt 5f
    ldr w9, [x21, #PR_HASREP]
    cbz w9, 5f
    ldr w9, [x21, #PR_ACT]
    cmp w9, #PA_AVOID
    b.eq 5f
    mov w9, #200
    str w9, [x21, #PR_PACIFIED]
    bl pl_drop
5:  ldr w9, [x21, #PR_ACT]
    cmp w9, #PA_AVOID
    b.ne 6f
    bl pl_calm
    cbz w0, 6f
    str wzr, [x21, #PR_AVOIDTTL]
6:  ldr w9, [x21, #PR_ACT]
    cmp w9, #PA_RIDE
    ccmp w22, #PK_PIGLIN, #0, eq
    b.ne 61f
    bl pl_riding
61: bl pl_update
    LEAVE
7:  bl pl_tickanger
    mov w23, w0
    bl pl_senses
    mov w0, w23
    bl pl_check
    bl pl_update
    LEVELRNG                            ; maybePlayActivitySound: drawn whether it fights or not
    bl _lr_float
    FCONST s1, 0.0125
    fcmp s0, s1
    b.pl 9f
    bl pl_growl
9:  LEAVE

; pl_growl(): a brute that fights says so
pl_growl:
    ldr w9, [x21, #PR_ACT]
    cmp w9, #PA_FIGHT
    b.ne 1f
    ADR x9, Lsnd
    ldr w1, [x9, #PS_BRUTE * 4]
    mov x0, x19
    b _hostile_voice
1:  ret

; pl_startavoid(): babyAvoidNemesis and avoidZombified, for 100 to 140 ticks, while it avoids nobody
pl_startavoid:
    SUB
    ldr w9, [x21, #PR_AVOIDTTL]
    cmp w9, #0
    b.gt 9f
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #7, 1f
    add x0, x21, #PR_NEMESIS
    bl _ai_who
    cbnz x0, 2f
1:  bl pl_nearzomb
    cbz x0, 9f
2:  str x0, [sp, #-16]!
    mov w0, #100
    mov w1, #140
    bl pl_between
    mov w2, w0
    ldr x0, [sp]
    bl pl_where
    mov x1, x0
    ldr x0, [sp], #16
    bl pl_setavoid
9:  RETSUB

; pl_calm() -> w0 1: wantsToStopFleeing
pl_calm:
    SUB
    ldr w9, [x21, #PR_AVOIDTTL]
    cmp w9, #0
    b.le 8f
    ldr w9, [x21, #PR_KIND]
    cmp w9, #PK_HOGLIN
    b.ne 1f
    BABY 7f
    bl pl_pigsmore
    eor w0, w0, #1
    b 9f
1:  add x0, x21, #PR_AVOID
    bl _ai_who
    mov x10, x0
    bl pl_kind
    cmp w0, #PK_HOGLIN
    b.ne 2f
    bl pl_hogsmore
    eor w0, w0, #1
    b 9f
2:  sub w9, w0, #PK_ZPIGLIN             ; and zoglins: not the nearest one it sees any more
    cmp w9, #1
    b.hi 7f
    ldr x9, [x21, #PR_ZOMB]
    cmp x9, x10
    cset w0, ne
    b 9f
7:  mov w0, #0
    b 9f
8:  mov w0, #1
9:  RETSUB

; pl_check(w0 1 = an anger ended): gives up a target that is dead, that nothing makes it attack any more, or that
; findNearestValidAttackTarget would not pick now: check_target
pl_check:
    ENTER
    mov w23, w0
    ldr w24, [x21, #PR_KIND]
    ldr x9, [x20, #AI_TGT]
    cbz x9, 9f
    cmp x9, #1
    b.eq 1f
    bl pl_target
    bl pl_alive
    cbz w0, 8f
    b 2f
1:  cbz w23, 2f                         ; hostile_to_player
    cmp w24, #PK_BRUTE
    b.eq 2f                             ; a brute always is
    BABY 8f
    ldr w9, [x21, #PR_ACT]
    cmp w9, #PA_AVOID
    b.eq 8f
    ldr w9, [x21, #PR_ANGER]
    ldr x10, [x21, #PR_ANGRY]
    cmp w9, #0
    ccmp x10, #1, #0, gt
    b.eq 2f
    ldr w9, [x21, #PR_UNIV]
    ADR x10, _hostile_gold
    ldr w10, [x10]
    cmp w9, #0
    ccmp w10, #0, #4, le
    b.ne 8f
2:  cmp w24, #PK_BRUTE
    b.eq 3f
    bl pl_activity                      ; the rest is the fight's, not of one that admires
    cmp w0, #PA_FIGHT
    b.ne 9f
    bl pl_nearzomb
    cbnz x0, 8f
    BABY 9f
3:  bl pl_find
    ldr x9, [x20, #AI_TGT]
    cmp x0, x9
    b.eq 9f
8:  bl pl_drop
9:  LEAVE

; pl_update(): updateActivity: what it does from now on, with the sound that goes with it
pl_update:
    ENTER
    bl pl_activity
    mov w22, w0
    ldr w23, [x21, #PR_ACT]
    str w22, [x21, #PR_ACT]
    bl pl_target
    ldr w9, [x19, #EN_FLAGS]            ; setAggressive: it has a target, whatever it does
    cmp x0, #0
    cset w10, ne
    bfi w9, w10, #10, #1                ; EF2_AGGRESSIVE
    str w9, [x19, #EN_FLAGS]
    ldr w9, [x19, #HD_FLAGS]            ; for the crossbow goal and the model
    cmp w22, #PA_FIGHT
    cset w10, eq
    bfi w9, w10, #23, #1                ; HDF_FIGHT
    ldr w10, [x21, #PR_DANCE]
    bfi w9, w10, #24, #1                ; it dances
    str w9, [x19, #HD_FLAGS]
    cmp w22, w23
    b.eq 2f
    ldr w9, [x21, #PR_KIND]
    cmp w9, #PK_BRUTE
    b.eq 1f
    mov w0, w22
    bl pl_actsound
    mov w1, w0
    mov x0, x19
    bl _hostile_voice
    b 2f
1:  bl pl_growl
2:  ldr w9, [x21, #PR_KIND]
    cmp w9, #PK_PIGLIN
    b.ne 9f
    bl pl_getoff
9:  LEAVE

; ================================================================ goals
; what a goal of another file does: x9 = its function \field
.macro BASE goal, field
    ADR x9, \goal
    ldr x9, [x9, #\field]
.endm
; \name: only the same function of \goal
.macro PASS name, goal, field
\name:
    BASE \goal, \field
    br x9
.endm
; the params of _gl_nearest
.macro P_NEAREST flags, types=0, interval=0, when=0
    .long \flags, \interval
    .quad \types, 0, 0, \when
    .double 0, 0
    .quad 0
.endm

; pl_go(d0 speed) -> w0 1: takes the way found last
pl_go:
    mov x0, x19
    mov w9, #AI_PEND
    add x1, x20, x9
    b _nav_start
; pl_way(x0 i32[3] block, w1 reach) -> x0 PH* or 0: a way there
pl_way:
    mov w4, w1
    ldp w1, w2, [x0]
    ldr w3, [x0, #8]
    mov x0, x19
    b _nav_create
; pl_middle(x0 i32[3], x1 f64 out[3]): Vec3.atBottomCenterOf. Leaf, d0-d3
pl_middle:
    ldp w9, w10, [x0]
    ldr w11, [x0, #8]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    stp d0, d1, [x1]
    str d2, [x1, #16]
    ret
; pl_awayfrom(x0 f64[3]) -> x0 PH* or 0: a way to somewhere further from there, of up to ten draws
pl_awayfrom:
    ENTER 32
    mov x24, x0
    mov w25, #10
1:  mov x0, x19
    mov w1, #16
    mov w2, #7
    mov x3, x24
    mov x4, sp
    bl _ai_rand_land_away
    cbnz w0, 2f
    subs w25, w25, #1
    b.ne 1b
    mov x0, #0
    LEAVE
2:  mov x0, sp
    mov x1, sp
    bl pl_block
    mov x0, sp
    mov w1, #0
    bl pl_way
    LEAVE

; pl_nearseen(w0 PK_* or 0 for anybody) -> x0 who: the nearest within 8 blocks that it sees
pl_nearseen:
    ENTER
    mov w22, w0
    cmp w0, #0
    cset w0, eq
    fmov d0, #8.0
    bl pl_near
    mov w23, w0
    ADR x24, Lnw
    ADR x25, Lnd
    mov w9, #64
    scvtf d8, w9
1:  cbz w23, 8f
    sub w23, w23, #1
    ldr x26, [x24], #8
    ldr d0, [x25], #8
    fcmp d0, d8
    b.gt 8f
    cbz w22, 2f
    mov x0, x26
    bl pl_kind
    cmp w0, w22
    b.ne 1b
2:  mov x0, x26
    bl pl_visible
    cbz w0, 1b
    mov x0, x26
    LEAVE
8:  mov x0, #0
    LEAVE

; ---------------------------------------------------------------- FightMelee
.set FM_WALK, 0         ; u32 it wants to walk
.set FM_TGT, 4          ; i32[3] where its way leads
.set FM_END, 16         ; i64 game time until it gives the way up, 0 none
.set FM_RETRY, 24       ; i32 turns without a try
.set FM_NEXT, 28        ; i32 EN_AGE from which it hits again
GOALDEF _gl_pl_fight, GF_MOVE | GF_LOOK | GF_EVERY, Lfm_use, Lfm_cont, Lfm_start, Lfm_stop, Lfm_tick
Lfm_use:
    PGOAL TI_SIZE, 9f
    bl pl_canfight
9:  LEAVE
Lfm_cont:
    PGOAL TI_SIZE, 9f
    bl pl_tired
    cbz w0, 1f
    mov w0, #0
    b 9f
1:  bl pl_canfight
9:  LEAVE
; pl_canfight() -> w0 1: a target, no creative player, nothing in its hand that is no melee weapon to a piglin
pl_canfight:
    ENTER TI_SIZE
    ldr w9, [x21, #PR_KIND]
    cmp w9, #PK_PIGLIN
    b.ne 1f
    ldr w9, [x19, #EN_EQUIP + SK_COUNT]
    cmp w9, #0
    b.le 1f
    ldr w9, [x19, #EN_EQUIP + SK_ITEM]
    ADR x10, Lxbow
    ldr w10, [x10]
    cmp w9, w10
    b.eq 8f
    add x0, x19, #EN_EQUIP
    bl _spear_of
    cbnz x0, 8f
1:  bl pl_target
    cbz x0, 8f
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    ldr w9, [sp, #TI_FLAGS]
    mov w10, #(TIF_ALIVE | TIF_CREATIVE | TIF_SPECTATOR | TIF_HIDDEN)
    and w9, w9, w10
    cmp w9, #TIF_ALIVE
    b.ne 8f
    mov w0, #1
    ldr w9, [x20, #AI_HOMER]            ; isWithinHome
    cmn w9, #1
    b.eq 9f
    mov x0, sp                          ; TI_POS is 0
    add x1, sp, #TI_POS + 24
    bl pl_block
    add x0, x20, #AI_HOME
    add x1, sp, #TI_POS + 24
    bl pl_apart
    ldr w9, [x20, #AI_HOMER]
    smull x9, w9, w9
    cmp x1, x9
    cset w0, lt
    b 9f
8:  mov w0, #0
9:  LEAVE
; pl_tired() -> w0 1: for more than 200 ticks it has found no way to its target. Leaf
pl_tired:
    ldr x9, [x21, #PR_CANT]
    mov w0, #0
    cbz x9, 1f
    ldr x10, [x19, #EN_LEVEL]
    ldr x10, [x10, #LVL_TIME]
    add x10, x10, #1
    sub x10, x10, x9
    cmp x10, #200
    cset w0, gt
1:  ret
Lfm_start:
    PGOAL 0, 9f
    str xzr, [x21, #PR_CANT]
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_AGGRESSIVE
    str w9, [x19, #EN_FLAGS]
9:  LEAVE
Lfm_stop:
    PGOAL TI_SIZE, 9f
    bl pl_tired
    cbnz w0, 1f
    ldr x9, [x20, #AI_TGT]
    cmp x9, #1
    b.ne 2f
    ADR x9, _ai_player
    ldr w9, [x9, #PV_FLAGS]
    tst w9, #TIF_CREATIVE
    b.eq 2f
1:  bl pl_drop
2:  str xzr, [x22, #FM_END]
    str wzr, [x22, #FM_WALK]
    ldr w9, [x19, #EN_FLAGS]
    and w9, w9, #~EF2_AGGRESSIVE
    str w9, [x19, #EN_FLAGS]
    mov x0, x19
    bl _nav_stop
9:  LEAVE
Lfm_tick:
    PGOAL TI_SIZE + 32, 9f
    bl pl_target
    cbz x0, 9f
    mov x24, x0
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    add x25, sp, #TI_SIZE               ; the target's block, its own behind it
    add x0, x19, #EN_POS
    add x1, x25, #12
    bl pl_block
    mov x0, sp
    mov x1, x25
    bl pl_block
    mov x0, x25
    add x1, x25, #12
    bl pl_apart
    cmp w0, #0
    cset w26, eq                        ; it stands there
    ; MoveToTargetSink.checkExtraStartConditions
    cbz w26, 1f
    str xzr, [x21, #PR_CANT]
1:  ldr x9, [x22, #FM_END]
    ldr w10, [x22, #FM_WALK]
    cbnz x9, 3f
    cbz w10, 3f
    ldr w9, [x22, #FM_RETRY]
    subs w9, w9, #1
    b.lt 2f
    str w9, [x22, #FM_RETRY]
    b 3f
2:  cbnz w26, 3f
    mov x0, x25
    bl pl_fightway
    cbz x0, 3f
    LEVELRNG
    mov w1, #101
    bl _lr_bound
    mov w27, w0
    bl pl_now
    add x9, x0, w27, sxtw
    add x9, x9, #150
    str x9, [x22, #FM_END]
    bl 7f
3:  ldr d0, [sp, #TI_POS]
    ldr d1, [sp, #TI_EYEY]
    ldr d2, [sp, #TI_POS + 16]
    fmov s3, #30.0
    fmov s4, #30.0
    mov x0, x19
    bl _ai_look_speed
    mov x0, x19
    mov x1, x24
    bl _ai_sees
    cbz w0, 4f
    mov x0, x19
    mov x1, x24
    bl _ai_in_reach
4:  eor w9, w0, #1
    str w9, [x22, #FM_WALK]
    cbz w0, 5f
    ldr w9, [x19, #EN_AGE]
    ldr w10, [x22, #FM_NEXT]
    cmp w9, w10
    b.lt 5f
    add w9, w9, #21
    str w9, [x22, #FM_NEXT]
    bl pl_swing
    ldr x9, [x20, #AI_SPEC]
    ldr x9, [x9, #SP_HURT]
    mov x0, x19
    mov x1, x24
    blr x9
    ldr x9, [x19, #EN_AI]
    cmp x9, x20
    b.ne 9f
5:  ldr x27, [x22, #FM_END]             ; MoveToTargetSink.tick
    cbz x27, 9f
    bl pl_now
    cmp x0, x27
    b.gt 6f
    ldr w9, [x22, #FM_WALK]
    cbz w9, 6f
    cbnz w26, 6f
    mov x0, x19
    bl _nav_done
    cbnz w0, 6f
    mov x0, x25
    add x1, x22, #FM_TGT
    bl pl_apart
    cmp x1, #4
    b.le 9f
    mov x0, x25
    bl pl_fightway
    cbz x0, 9f
    bl 7f
    b 9f
6:  cbz w26, 61f
    str xzr, [x21, #PR_CANT]
    b 62f
61: ldr w9, [x22, #FM_WALK]
    cbz w9, 62f
    ldr w9, [x20, #AI_FLAGS]
    tst w9, #AIF_STUCK
    b.eq 62f
    LEVELRNG
    mov w1, #40
    bl _lr_bound
    str w0, [x22, #FM_RETRY]
62: str xzr, [x22, #FM_END]
    str wzr, [x22, #FM_WALK]
    mov x0, x19
    bl _nav_stop
9:  LEAVE
7:  ldr x9, [x25]                       ; off it goes
    ldr w10, [x25, #8]
    stur x9, [x22, #FM_TGT]
    str w10, [x22, #FM_TGT + 8]
    fmov d0, #1.0
    b pl_go
; pl_swing(): Mob.swing
pl_swing:
    ldr w9, [x19, #EN_SWING]
    sub w9, w9, #1
    cmp w9, #3
    b.lo 1f                             ; not while the arm is still going up
    mov w9, #1
    str w9, [x19, #EN_SWING]
1:  ret
; pl_fightway(x0 i32[3] block) -> x0 PH* or 0: tryComputePath: any way to it, even one that ends before; without one a step
; in its direction. When none reaches it, that is remembered with the time
pl_fightway:
    ENTER 48
    mov x23, x0
    mov w1, #0
    bl pl_way
    mov x24, x0
    cbz x0, 1f
    ldr w9, [x0, #PH_REACHED]
    cbz w9, 2f
    str xzr, [x21, #PR_CANT]
    LEAVE
1:  mov x0, x23
    mov x1, sp
    bl pl_middle
    DCONST d0, 1.5707963705062866
    mov x0, x19
    mov w1, #10
    mov w2, #7
    mov x3, sp
    add x4, sp, #24
    bl _ai_rand_towards
    mov x24, #0
    cbz w0, 2f
    add x0, sp, #24
    mov x1, sp
    bl pl_block
    mov x0, sp
    mov w1, #0
    bl pl_way
    mov x24, x0
2:  ldr x9, [x21, #PR_CANT]
    cbnz x9, 3f
    bl pl_now
    add x0, x0, #1
    str x0, [x21, #PR_CANT]
3:  mov x0, x24
    LEAVE

; ---------------------------------------------------------------- BackUpIfTooClose
GOALDEF _gl_pl_backup, GF_EVERY, Lbu_use, Lbu_use, 0, 0, Lbu_tick
Lbu_use:
    PGOAL TI_SIZE, 9f
    mov x1, sp
    bl pl_tooclose
9:  LEAVE
Lbu_tick:
    PGOAL TI_SIZE, 9f
    mov x1, sp
    bl pl_tooclose
    cbz w0, 9f
    ldr d0, [sp, #TI_POS]
    ldr d1, [sp, #TI_EYEY]
    ldr d2, [sp, #TI_POS + 16]
    mov x0, x19
    bl _ai_look_at
    fmov s0, #-0.75
    movi d1, #0
    mov x0, x19
    bl _ai_strafe
    ldr s0, [x19, #EN_HEADYAW]          ; rotateIfNecessary with 0 degrees
    str s0, [x19, #EN_YAW]
9:  LEAVE
; pl_tooclose(x1 TI out) -> w0 1: a crossbow in its hand, no way under way, its target in sight within 5 blocks
pl_tooclose:
    ENTER
    mov x24, x1
    ldr w9, [x19, #EN_EQUIP + SK_COUNT]
    cmp w9, #0
    b.le 8f
    ldr w9, [x19, #EN_EQUIP + SK_ITEM]
    ADR x10, Lxbow
    ldr w10, [x10]
    cmp w9, w10
    b.ne 8f
    mov x0, x19
    bl _nav_done
    cbz w0, 9f
    bl pl_target
    cbz x0, 8f
    mov x25, x0
    mov x1, x24
    bl _ai_info
    cbz w0, 9f
    mov x1, x24
    bl pl_dist
    mov w9, #25
    scvtf d1, w9
    fcmp d0, d1
    b.pl 8f
    mov x0, x19
    mov x1, x25
    bl _ai_sees
    LEAVE
8:  mov w0, #0
9:  LEAVE

; ---------------------------------------------------------------- SetWalkTargetAwayFrom
.set WP_SPEED, 0        ; f64
.set WP_FAR, 8          ; f64 the distance it wants
.set WP_CUT, 16         ; u32 1: a walk under way may be cut short
.set WP_FROM, 20        ; u32 0 whom it avoids, 1 the nearest adult piglin
GOALDEF _gl_pl_away, GF_MOVE | GF_EVERY, Lwa_use, Lwa_cont, Lwa_start, 0, Lwa_tick
Lwa_use:
    PGOAL 0, 9f
    bl pl_awaystep
9:  LEAVE
Lwa_cont:
    PGOAL 0, 9f
    bl pl_awaysource
    cbz x0, 9f
    mov x0, x19
    bl _nav_done
    eor w0, w0, #1
9:  LEAVE
Lwa_start:
    PGOAL 0, 9f
    ldr d0, [x23, #WP_SPEED]
    bl pl_go
9:  LEAVE
Lwa_tick:
    PGOAL 0, 9f
    bl pl_awaystep
    cbz w0, 9f
    ldr d0, [x23, #WP_SPEED]
    bl pl_go
9:  LEAVE
; pl_awaysource(x23 params) -> x0 f64[3] or 0: where the one it keeps away from stands, while that is its business
pl_awaysource:
    SUB
    ldr w9, [x23, #WP_FROM]
    ldr w10, [x21, #PR_ACT]
    cbnz w9, 1f
    cmp w10, #PA_AVOID
    b.ne 8f
    ldr w9, [x21, #PR_AVOIDTTL]
    cmp w9, #0
    b.le 8f
    add x0, x21, #PR_AVOIDAT
    b 9f
1:  cbnz w10, 8f
    BABY 8f
    add x0, x21, #PR_NEARPIG
    bl _ai_who
    cbz x0, 9f
    bl pl_where
    b 9f
8:  mov x0, #0
9:  RETSUB
; pl_awaystep(x23 params) -> w0 1: a new way is found
pl_awaystep:
    ENTER
    bl pl_awaysource
    cbz x0, 9f
    mov x24, x0
    mov x0, x19
    bl _nav_done
    mov w25, w0
    ldr w9, [x23, #WP_CUT]
    orr w9, w9, w0
    cbz w9, 8f
    mov x1, x24
    bl pl_dist
    ldr d1, [x23, #WP_FAR]
    fmul d1, d1, d1
    fcmp d0, d1
    b.pl 8f
    cbnz w25, 2f
    ldr d0, [x20, #AI_NSPD]             ; it walks like that already, and away from it: let it
    ldr d1, [x23, #WP_SPEED]
    fcmp d0, d1
    b.ne 2f
    mov w9, #AI_PATH
    add x9, x20, x9
    ldr w10, [x9, #PH_HAS]
    cbz w10, 2f
    ldr w10, [x9, #PH_LEN]
    cbz w10, 2f
    add x9, x9, w10, uxtw #4
    ldp w10, w11, [x9, #PH_NODES - 16]
    ldr w12, [x9, #PH_NODES - 8]
    scvtf d0, w10
    scvtf d1, w11
    scvtf d2, w12
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS + 16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    ldp d6, d7, [x24]
    ldr d16, [x24, #16]
    fsub d3, d6, d3
    fsub d4, d7, d4
    fsub d5, d16, d5
    fmul d0, d0, d3
    fmul d1, d1, d4
    fmul d2, d2, d5
    fadd d0, d0, d1
    fadd d0, d0, d2
    fcmp d0, #0.0
    b.mi 8f
2:  mov x0, x24
    bl pl_awayfrom
    cmp x0, #0
    cset w0, ne
    LEAVE
8:  mov w0, #0
9:  LEAVE

; ---------------------------------------------------------------- away from a block it cannot stand
GOALDEF _gl_pl_repel, GF_MOVE, Lrp_use, Lgo_on, Lgo_1, 0, 0
Lrp_use:
    PGOAL 32, 9f
    ldr w9, [x21, #PR_HASREP]
    cbz w9, 8f
    ldr w9, [x21, #PR_ACT]
    cmp w9, #PA_AVOID
    b.eq 8f
    ldr w9, [x21, #PR_KIND]
    cmp w9, #PK_HOGLIN
    b.eq 1f
    ldr w9, [x21, #PR_ACT]
    cmp w9, #PA_RIDE
    b.eq 8f
    ldr w9, [x21, #PR_USING]
    cmp w9, #0
    b.gt 8f
    bl pl_target
    cbnz x0, 8f
    mov x0, x19
    bl _nav_done
    cbz w0, 9f
1:  add x0, x21, #PR_REP
    mov x1, sp
    bl pl_middle
    mov x1, sp
    bl pl_dist
    mov w9, #64
    scvtf d1, w9
    fcmp d0, d1
    b.pl 8f
    mov x0, sp
    bl pl_awayfrom
    cmp x0, #0
    cset w0, ne
    LEAVE
8:  mov w0, #0
9:  LEAVE
; it goes on while it walks (and, a piglin, does not ride)
Lgo_on:
    PGOAL 0, 9f
    ldr w9, [x21, #PR_ACT]
    mov w0, #0
    cmp w9, #PA_RIDE
    b.eq 9f
    mov x0, x19
    bl _nav_done
    eor w0, w0, #1
9:  LEAVE
; it takes the way it found, at 1.0
Lgo_1:
    fmov d0, #1.0
    b 1f
; the same at 0.6
Lgo_06:
    DCONST d0, 0.6
1:  mov w10, #AI_PEND
    add x1, x1, x10
    b _nav_start

; ---------------------------------------------------------------- targets
; a goal that finds its target itself is _gl_nearest in everything else
PASS Lnr_start, _gl_nearest, GL_START
PASS Lnr_stop, _gl_nearest, GL_STOP
PASS Lnr_tick, _gl_nearest, GL_TICK
; pl_found(x0 who or 0, x22 state) -> w0 1
pl_found:
    cbz x0, 1f
    SUB
    mov x1, x0
    mov x0, x22
    bl _ai_remember
    mov w0, #1
    RETSUB
1:  ret
; pl_keep(w1 1 = in sight) -> w0: TargetGoal.canContinueToUse
pl_keep:
    ADR x3, Lp_unseen
    ADR x9, Lp_seen
    cmp w1, #0
    csel x3, x9, x3, ne
    mov x0, x19
    mov x1, x20
    mov x2, x22
    BASE _gl_nearest, GL_CONT
    br x9
; pl_fifth() -> w0 0 one time in five: the interval of ten, halved
pl_fifth:
    add x0, x19, #EN_RNG
    mov w1, #5
    b _lr_bound

; AngryTarget: whom it is angry at, seen or not
GOALDEF _gl_pl_angry, GF_TARGET, Lan_use, Lan_cont, Lnr_start, Lnr_stop, Lnr_tick
Lan_use:
    PGOAL 0, 9f
    bl pl_fifth
    cbnz w0, 8f
    bl pl_angryfind
    bl pl_found
    LEAVE
8:  mov w0, #0
9:  LEAVE
Lan_cont:
    PGOAL 0, 9f
    bl pl_angryvalid
    ldr x9, [x20, #AI_TGT]
    cmp x0, #0
    ccmp x0, x9, #0, ne
    cset w1, ne
    bl pl_keep
9:  LEAVE

; NemesisTarget
GOALDEF _gl_pl_nemesis, GF_TARGET, Lne_use, Lne_cont, Lnr_start, Lnr_stop, Lnr_tick
Lne_use:
    PGOAL 0, 9f
    bl pl_fifth
    cbnz w0, 8f
    bl pl_attackgate
    cbz w0, 9f
    bl pl_nemesis
    bl pl_found
    LEAVE
8:  mov w0, #0
9:  LEAVE
Lne_cont:
    PGOAL 0, 9f
    mov w1, #1
    bl pl_keep
9:  LEAVE
; pl_attackgate() -> w0 1: an adult that does not run away, has no zombified piglin near it and nobody to be angry at
pl_attackgate:
    SUB
    BABY 8f
    ldr w9, [x21, #PR_ACT]
    cmp w9, #PA_AVOID
    b.eq 8f
    bl pl_nearzomb
    cbnz x0, 8f
    bl pl_angryvalid
    cbnz x0, 8f
    bl pl_univseen
    cbnz x0, 8f
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  RETSUB
; the gates of _gl_nearest. fn(EN*) -> w0
Lwh_goldless:                           ; piglin_gold_less_player
    MIND 0, 9f
    bl pl_attackgate
    cbz w0, 9f
    bl pl_goldless
    cbz w0, 9f
    add x0, x21, #PR_NEMESIS
    bl _ai_who
    cmp x0, #0
    cset w0, eq
9:  LEAVE
Lwh_bruteplayer:                        ; brute_player_gate: nobody but the player to be angry at
    MIND 0, 9f
    bl pl_angryvalid
    cmp x0, #1
    cset w0, ls
9:  LEAVE
Lwh_brutenemesis:                       ; brute_nemesis_gate
    MIND 0, 9f
    bl pl_angryvalid
    cbnz x0, 8f
    bl pl_playerseen
    eor w0, w0, #1
    LEAVE
8:  mov w0, #0
9:  LEAVE
Lwh_hoglin:                             ; hoglin_seeks_player
    MIND 0, 9f
    ldr w9, [x21, #PR_PACIFIED]
    cmp w9, #0
    b.gt 8f
    ldr x9, [x21, #PR_BREED]
    cbnz x9, 8f
    ldr w9, [x21, #PR_ACT]
    cmp w9, #PA_AVOID
    cset w0, ne
    LEAVE
8:  mov w0, #0
9:  LEAVE

; HuntHoglin: StartHuntingHoglin
GOALDEF _gl_pl_hunt, GF_TARGET, Lhu_use, Lne_cont, Lhu_start, Lnr_stop, Lnr_tick
Lhu_use:
    PGOAL 48, 9f
    BABY 8f
    ldr x9, [x21, #PR_HUNT]
    cmp x9, #0
    b.gt 8f
    ldr w9, [x21, #PR_ANGER]
    cmp w9, #0
    b.gt 8f
    ldr w9, [x21, #PR_ACT]
    cmp w9, #PA_AVOID
    b.eq 8f
    bl pl_target
    cbnz x0, 8f
    bl pl_canhunt
    cbz w0, 9f
    mov x0, x19
    ldr d0, [x20, #AI_FOLLOW]
    ADR x1, Ltl_hoglin
    ADR x2, Lhu_prey
    bl _ai_nearest
    cbz x0, 9f
    mov x24, x0
    ; not while another adult that has hunted lately is around
    ldp d8, d9, [x19, #EN_POS]
    ldr d10, [x19, #EN_POS + 16]
    ldr s0, [x20, #AI_EYE]
    fcvt d0, s0
    fadd d9, d9, d0
    ldr d11, [x20, #AI_FOLLOW]
    fsub d0, d8, d11
    fsub d1, d9, d11
    fsub d2, d10, d11
    fadd d3, d8, d11
    fadd d4, d9, d11
    fadd d5, d10, d11
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    ADR x2, Lnb
    mov w3, #NEAR_CAP
    bl _ent_in_box
    mov w25, w0
    ADR x26, Lnb
1:  cbz w25, 5f
    sub w25, w25, #1
    ldr x27, [x26], #8
    cmp x27, x19
    b.eq 1b
    mov x0, x27
    bl pl_kind
    cmp w0, #PK_PIGLIN
    b.ne 1b
    ldr w9, [x27, #EN_FLAGS]
    tbnz w9, #7, 1b
    mov x0, x27
    bl _piglin_rec
    cbz x0, 1b
    ldr x9, [x0, #PR_HUNT]
    cmp x9, #0
    b.le 1b
    ldp d0, d1, [x27, #EN_POS]
    ldr d2, [x27, #EN_POS + 16]
    fabd d0, d0, d8
    fabd d1, d1, d9
    fabd d2, d2, d10
    fmaxnm d0, d0, d1
    fmaxnm d0, d0, d2
    fcmp d0, d11
    b.gt 1b
    b 8f
5:  mov x0, x24
    bl pl_found
    LEAVE
8:  mov w0, #0
9:  LEAVE
; fn(EN* self, EN*) -> w0
Lhu_prey:
    mov x0, x1
    b pl_huntable
Lhu_start:
    PGOAL 0, 9f
    str wzr, [x22, #16]
    mov x0, x22
    bl _ai_who
    cbz x0, 9f
    mov x24, x0
    mov x1, x0
    mov x0, x19
    bl _ai_set_target
    mov x0, x24
    mov w1, #1
    bl pl_anger
    bl pl_huntwait
    ldr w25, [x21, #PR_NNEAR]           ; the others join in, who have no target yet
    add x26, x21, #PR_NEAR
1:  cbz w25, 2f
    sub w25, w25, #1
    ldr w0, [x26], #4
    bl _ent_by_id
    cbz x0, 1b
    mov x1, x24
    bl pl_joinhunt
    b 1b
2:  ldr w25, [x21, #PR_NADULT]          ; and whom it sees waits as long as it does before the next hunt
    add x26, x21, #PR_ADULTS
3:  cbz w25, 9f
    sub w25, w25, #1
    ldr w0, [x26], #4
    bl _ent_by_id
    cbz x0, 3b
    bl pl_huntlater
    b 3b
9:  LEAVE
; pl_joinhunt(x0 EN* another, x1 the hoglin)
pl_joinhunt:
    MIND 0, 9f
    mov x24, x1
    bl pl_canhunt
    cbz w0, 9f
    mov x0, x19
    bl pl_alive
    cbz w0, 9f
    bl pl_target
    cbnz x0, 9f
    mov x0, x24
    mov x1, x19
    mov w2, #PN_COMBAT
    bl pl_notice
    cbz w0, 9f
    mov x0, x19
    mov x1, x24
    bl _ai_set_target
    mov x0, x24
    mov w1, #1
    bl pl_anger
9:  LEAVE
; pl_huntlater(x0 EN*)
pl_huntlater:
    MIND 0, 9f
    bl pl_huntwait
9:  LEAVE

; ---------------------------------------------------------------- IdleMovement: RunOne of a stroll, a walk to whom it looks
; at, and nothing for a while. Its params are those of the stroll, then IP_LOVED
.set IM_LR, 0           ; LR of its own, for the order
.set IM_ORDER, 32       ; u8[3] 0 stroll, 1 walk, 2 pause; [3] 1 once it is set up
.set IM_RUN, 36         ; i32 what it does now + 1
.set IM_STROLL, 40      ; the stroll's state, 28 bytes
.set IM_UNTIL, 68       ; i32 EN_AGE the pause lasts to
.set IM_WHO, 72         ; WH whom it walks to
.set IM_AT, 88          ; i32[3] the block the way leads to
.set IM_NEXT, 100       ; i32 game time (its low half) of the next try after a failed one
.set IP_LOVED, 40       ; u32 1: not while a player holds something it loves
GOALDEF _gl_pl_idle, GF_MOVE, Lim_use, Lim_cont, Lim_start, Lim_stop, Lim_tick
Lim_use:
    PGOAL 32, 9f
    ldr w9, [x21, #PR_ACT]
    cmp w9, #PA_RIDE
    b.eq 8f
    ldrb w9, [x22, #IM_ORDER + 3]
    cbnz w9, 1f
    mov w9, #0x0100
    movk w9, #0x0102, lsl #16
    str w9, [x22, #IM_ORDER]
    mov x0, x22
    ldrsw x1, [x19, #EN_ID]
    bl _lr_seed
1:  mov w24, #0                         ; ShufflingList.shuffle: -random^(1/weight), smallest first
2:  mov x0, x22
    bl _lr_float
    fcvt d0, s0
    add x9, x22, #IM_ORDER
    ldrb w9, [x9, w24, uxtw]
    cmp w9, #2
    b.eq 3f
    fsqrt d0, d0
3:  fneg d0, d0
    mov w10, w24                        ; keys on the stack, sorted in behind those as small
4:  cbz w10, 5f
    sub w11, w10, #1
    ldr d1, [sp, w11, uxtw #3]
    fcmp d1, d0
    b.le 5f
    str d1, [sp, w10, uxtw #3]
    add x12, x22, #IM_ORDER
    ldrb w13, [x12, w11, uxtw]
    strb w13, [x12, w10, uxtw]
    mov w10, w11
    b 4b
5:  str d0, [sp, w10, uxtw #3]
    add x12, x22, #IM_ORDER
    strb w9, [x12, w10, uxtw]
    add w24, w24, #1
    cmp w24, #3
    b.ne 2b
    mov w24, #0
6:  add x9, x22, #IM_ORDER
    ldrb w25, [x9, w24, uxtw]
    cmp w25, #1
    b.hi 7f
    b.eq 61f
    bl pl_stroll_regs
    BASE _gl_stroll, GL_USE
    blr x9
    b 62f
61: bl pl_lookwalk
62: cbnz w0, 7f
    add w24, w24, #1                    ; the pause always starts, so this ends
    b 6b
7:  add w25, w25, #1
    str w25, [x22, #IM_RUN]
    mov w0, #1
    LEAVE
8:  mov w0, #0
9:  LEAVE
; the arguments of the stroll's functions
pl_stroll_regs:
    mov x0, x19
    mov x1, x20
    add x2, x22, #IM_STROLL
    mov x3, x23
    ret
Lim_cont:
    PGOAL 16, 9f
    ldr w9, [x21, #PR_ACT]
    cmp w9, #PA_RIDE
    b.eq 8f
    ldr w9, [x22, #IM_RUN]
    cmp w9, #2
    b.eq 2f
    b.gt 3f
    cbz w9, 8f
    bl pl_stroll_regs
    BASE _gl_stroll, GL_CONT
    blr x9
    LEAVE
2:  mov x0, x19
    bl _nav_done
    cbnz w0, 8f
    add x0, x19, #EN_POS
    mov x1, sp
    bl pl_block
    mov x0, sp
    add x1, x22, #IM_AT
    bl pl_apart
    cmp w0, #3
    b.le 8f
    add x0, x22, #IM_WHO
    bl _ai_who
    cmp x0, #0
    cset w0, ne
    LEAVE
3:  ldr w9, [x19, #EN_AGE]
    ldr w10, [x22, #IM_UNTIL]
    cmp w9, w10
    cset w0, lt
    LEAVE
8:  mov w0, #0
9:  LEAVE
Lim_start:
    PGOAL 0, 9f
    ldr w9, [x22, #IM_RUN]
    cmp w9, #2
    b.eq 2f
    b.gt 3f
    bl pl_stroll_regs
    BASE _gl_stroll, GL_START
    blr x9
    b 9f
2:  ldr d0, [x23, #GP_SPEED]
    bl pl_go
    b 9f
3:  LEVELRNG
    mov w1, #31
    bl _lr_bound
    ldr w9, [x19, #EN_AGE]
    add w9, w9, w0
    add w9, w9, #30
    str w9, [x22, #IM_UNTIL]
9:  LEAVE
Lim_stop:
    PGOAL 0, 9f
    ldr w9, [x22, #IM_RUN]
    str wzr, [x22, #IM_RUN]
    cmp w9, #2
    b.gt 9f
    stp xzr, xzr, [x22, #IM_WHO]
    mov x0, x19
    bl _nav_stop
9:  LEAVE
Lim_tick:                               ; the one it walks to has moved more than two blocks: a new way
    PGOAL 16, 9f
    ldr w9, [x22, #IM_RUN]
    cmp w9, #2
    b.ne 9f
    add x0, x22, #IM_WHO
    bl _ai_who
    cbz x0, 9f
    bl pl_where
    mov x1, sp
    bl pl_block
    add x0, x22, #IM_AT
    mov x1, sp
    bl pl_apart
    cmp w0, #2
    b.le 9f
    mov x0, sp
    mov w1, #3
    bl pl_way
    cbz x0, 9f
    ldr d0, [x23, #GP_SPEED]
    bl pl_go
    ldr x9, [sp]
    ldr w10, [sp, #8]
    str x9, [x22, #IM_AT]
    str w10, [x22, #IM_AT + 8]
9:  LEAVE
; pl_lookwalk() -> w0 1: SetWalkTargetFromLookTarget: the nearest it sees within 8 blocks is further than 3 away
pl_lookwalk:
    ENTER 32
    ldr w9, [x21, #PR_ACT]
    cbnz w9, 7f                         ; PA_IDLE is 0
    ldr w9, [x23, #IP_LOVED]
    ldr w10, [x21, #PR_LOVED]
    tst w9, w10
    b.ne 7f
    bl pl_now
    ldr w9, [x22, #IM_NEXT]
    cbz w9, 1f
    subs w9, w0, w9
    b.mi 8f
1:  mov w0, #0
    bl pl_nearseen
    cbz x0, 7f
    mov x24, x0
    bl pl_far
    fmov d1, #9.0
    fcmp d0, d1
    b.le 7f
    mov x0, x24
    bl pl_where
    mov x1, sp
    bl pl_block
    add x0, x19, #EN_POS
    add x1, sp, #16
    bl pl_block
    mov x0, sp
    add x1, sp, #16
    bl pl_apart
    cmp w0, #3
    b.le 7f
    mov x0, sp
    mov w1, #3
    bl pl_way
    cbz x0, 2f
    ldr w9, [x0, #PH_LEN]
    cmp w9, #1
    b.ls 2f
    add x0, x22, #IM_WHO
    mov x1, x24
    bl _ai_remember
    ldr x9, [sp]
    ldr w10, [sp, #8]
    str x9, [x22, #IM_AT]
    str w10, [x22, #IM_AT + 8]
    mov w0, #1
    LEAVE
2:  LEVELRNG
    mov w1, #40
    bl _lr_bound
    mov w24, w0
    bl pl_now
    add w0, w0, w24
    str w0, [x22, #IM_NEXT]
    b 8f
7:  stp xzr, xzr, [x22, #IM_WHO]
8:  mov w0, #0
    LEAVE

; ---------------------------------------------------------------- InteractWith: over to the nearest of a sort. Its param: u32 PK_*
; State: WH whom
GOALDEF _gl_pl_visit, GF_MOVE, Lvi_use, Lvi_cont, Lgo_06, Lvi_stop, 0
PASS Lvi_stop, _gl_stroll, GL_STOP
Lvi_use:
    PGOAL 32, 9f
    ldr w9, [x21, #PR_ACT]
    cmp w9, #PA_RIDE
    b.eq 8f
    ldr w0, [x23]
    bl pl_nearseen
    cbz x0, 8f
    mov x24, x0
    bl pl_far
    fmov d1, #4.0
    fcmp d0, d1
    b.le 8f
    mov x0, x24
    bl pl_where
    mov x1, sp
    bl pl_block
    add x0, x19, #EN_POS
    add x1, sp, #16
    bl pl_block
    mov x0, sp
    add x1, sp, #16
    bl pl_apart
    cmp w0, #2
    b.le 8f
    mov x0, sp
    mov w1, #2
    bl pl_way
    cbz x0, 9f
    mov x0, x24
    bl pl_found
    LEAVE
8:  stp xzr, xzr, [x22]
    mov w0, #0
9:  LEAVE
Lvi_cont:
    PGOAL 0, 9f
    ldr w9, [x21, #PR_ACT]
    cmp w9, #PA_RIDE
    b.eq 8f
    mov x0, x19
    bl _nav_done
    cbnz w0, 8f
    mov x0, x22
    bl _ai_who
    cbz x0, 9f
    bl pl_far
    fmov d1, #4.0
    fcmp d0, d1
    cset w0, gt
    LEAVE
8:  mov w0, #0
9:  LEAVE

; ---------------------------------------------------------------- StrollToPoi(HOME): a brute back to where it lives
; State: i64 game time of the next try
GOALDEF _gl_pl_home, GF_MOVE, Lho_use, Lgo_on, Lgo_06, Lvi_stop, 0
Lho_use:
    PGOAL 32, 9f
    ldr w9, [x21, #PR_HASHOME]          ; 1 + its LVL_DIM
    ldr x10, [x19, #EN_LEVEL]
    ldr w10, [x10, #LVL_DIM]
    add w10, w10, #1
    cmp w9, w10
    b.ne 8f
    add x0, x21, #PR_HOME
    mov x1, sp
    bl pl_middle
    mov x1, sp
    bl pl_dist
    mov w9, #10000
    scvtf d1, w9
    fcmp d0, d1
    b.pl 8f
    mov w9, #100
    scvtf d1, w9
    fcmp d0, d1
    b.le 8f
    bl pl_now
    ldr x9, [x22]
    cmp x0, x9
    b.lt 8f
    add x0, x0, #80
    str x0, [x22]
    add x0, x21, #PR_HOME
    mov w1, #2
    bl pl_way
    cmp x0, #0
    cset w0, ne
    LEAVE
8:  mov w0, #0
9:  LEAVE

; ---------------------------------------------------------------- gold: LookAtLoved, Admire, AdmireSeen, GoToWantedItem
GOALDEF _gl_pl_loved, GF_LOOK | GF_EVERY, Llo_use, Llo_use, 0, 0, Llo_tick
Llo_use:
    PGOAL 0, 9f
    bl pl_watched
9:  LEAVE
Llo_tick:
    PGOAL 0, 9f
    bl pl_watched
    cbz w0, 9f
    ADR x9, _ai_player
    ldr d0, [x9, #PV_POS]
    ldr d1, [x9, #PV_EYEY]
    ldr d2, [x9, #PV_POS + 16]
    mov x0, x19
    bl _ai_look_at
9:  LEAVE
; pl_watched() -> w0 1: the player holds gold near it and it sees them
pl_watched:
    SUB
    ldr w9, [x21, #PR_ACT]
    mov w10, #196
    cbz w9, 1f                          ; PA_IDLE
    cmp w9, #PA_CELEBRATE
    b.eq 1f
    mov w10, #64
    cmp w9, #PA_RIDE
    b.ne 8f
1:  scvtf d0, w10
    str d0, [sp, #-16]!
    mov x0, #1
    bl pl_far
    ldr d1, [sp], #16
    fcmp d0, d1
    b.gt 8f
    bl pl_loved
    cbz w0, 9f
    mov x0, x19
    ldr d0, [x20, #AI_FOLLOW]
    bl _ai_sees_player
    b 9f
8:  mov w0, #0
9:  RETSUB

GOALDEF _gl_pl_admire, GF_MOVE | GF_LOOK, Lad_use, Lad_use, Lad_start, 0, 0
Lad_use:
    PGOAL 0, 9f
    bl pl_offhand
    ldr w9, [x21, #PR_USING]
    cmp w9, #0
    csel w0, w0, wzr, gt
9:  LEAVE
Lad_start:
    b _nav_stop

GOALDEF _gl_pl_admseen, GF_MOVE | GF_LOOK | GF_EVERY, Las_use, Las_use, 0, 0, Las_tick
Las_use:
    PGOAL 0, 9f
    bl pl_offhand
    ldr w9, [x21, #PR_SEENADM]
    cmp w9, #0
    ccmp w0, #0, #0, gt
    cset w0, eq
9:  LEAVE
Las_tick:
    PGOAL 0, 9f
    ldr w9, [x21, #PR_HASPOINT]
    cbz w9, 9f
    mov x0, x19
    bl _nav_done
    cbz w0, 9f
    bl pl_topoint
9:  LEAVE
; pl_topoint() -> w0 1: to PR_POINT at 1.0
pl_topoint:
    ldp d0, d1, [x21, #PR_POINT]
    ldr d2, [x21, #PR_POINT + 16]
    fmov d3, #1.0
    mov x0, x19
    b _nav_move_to

GOALDEF _gl_pl_wanted, GF_MOVE, Lgw_use, Lgw_cont, 0, Lgw_stop, 0
Lgw_use:
    PGOAL 0, 9f
    ldr w9, [x21, #PR_HASPOINT]
    cbz w9, 8f
    ldr w9, [x21, #PR_USING]
    cbnz w9, 8f
    bl pl_topoint
    LEAVE
8:  mov w0, #0
9:  LEAVE
Lgw_cont:
    PGOAL 0, 9f
    ldr w9, [x21, #PR_HASPOINT]
    mov w0, #0
    cbz w9, 9f
    mov x0, x19
    bl _nav_done
    eor w0, w0, #1
9:  LEAVE
Lgw_stop:
    PGOAL 0, 9f
    str wzr, [x21, #PR_HASPOINT]
9:  LEAVE

; ---------------------------------------------------------------- Celebrate: near the spot where its target fell
GOALDEF _gl_pl_celebrate, GF_MOVE, Lce_use, Lce_use, Lce_walk, 0, Lce_tick
Lce_use:
    PGOAL 0, 9f
    mov w0, #0
    ldr w9, [x21, #PR_CELEB]
    cmp w9, #0
    b.le 9f
    ldr w9, [x21, #PR_USING]
    cbnz w9, 9f
    ldr w0, [x21, #PR_HASHOME]
9:  LEAVE
Lce_tick:
    PGOAL 0, 9f
    mov x0, x19
    bl _nav_done
    cbz w0, 9f
    bl pl_celebwalk
9:  LEAVE
Lce_walk:
    PGOAL 0, 9f
    bl pl_celebwalk
9:  LEAVE
; pl_celebwalk(): back to within two blocks of it, or four and slower when it dances
pl_celebwalk:
    ENTER 32
    ldr w9, [x21, #PR_HASHOME]
    cbz w9, 9f
    add x0, x21, #PR_HOME
    mov x1, sp
    bl pl_middle
    fmov d8, #4.0
    fmov d9, #1.0
    ldr w9, [x21, #PR_DANCE]
    cbz w9, 1f
    fmov d8, #16.0
    DCONST d9, 0.6
1:  mov x1, sp
    bl pl_dist
    fcmp d0, d8
    b.mi 9f
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    fmov d3, d9
    mov x0, x19
    bl _nav_move_to
9:  LEAVE

; ---------------------------------------------------------------- a hoglin's fight, love and parent
; InFight: the melee goal, which hits and walks only while its mind is in the fight
GOALDEF _gl_pl_infight, GF_MOVE | GF_LOOK | GF_EVERY, Lif_use, Lif_cont, Lif_start, Lif_stop, Lif_tick
PASS Lif_use, _gl_melee, GL_USE
PASS Lif_cont, _gl_melee, GL_CONT
PASS Lif_start, _gl_melee, GL_START
PASS Lif_stop, _gl_melee, GL_STOP
Lif_tick:
    PGOAL 0, 9f
    ldr w9, [x21, #PR_ACT]
    cmp w9, #PA_FIGHT
    b.ne 9f
    bl pl_same
    BASE _gl_melee, GL_TICK
    blr x9
9:  LEAVE
; the arguments its own function got
pl_same:
    mov x0, x19
    mov x1, x20
    mov x2, x22
    mov x3, x23
    ret
; NotRetreating(FollowParent)
GOALDEF _gl_pl_parent, 0, Lpa_use, Lpa_cont, Lpa_start, Lpa_stop, Lpa_tick
Lpa_use:
    PGOAL 0, 9f
    bl pl_calmact
    cbz w0, 9f
    bl pl_same
    BASE _gl_follow_parent, GL_USE
    blr x9
9:  LEAVE
Lpa_cont:
    PGOAL 0, 9f
    bl pl_calmact
    cbz w0, 9f
    bl pl_same
    BASE _gl_follow_parent, GL_CONT
    blr x9
9:  LEAVE
PASS Lpa_start, _gl_follow_parent, GL_START
PASS Lpa_stop, _gl_follow_parent, GL_STOP
PASS Lpa_tick, _gl_follow_parent, GL_TICK
; pl_calmact() -> w0 1: it does not run away. Leaf
pl_calmact:
    ldr w9, [x21, #PR_ACT]
    cmp w9, #PA_AVOID
    cset w0, ne
    ret
; NotRetreating(Breed): its partner is its BREED_TARGET, and a hit that makes it forget that ends the walk
GOALDEF _gl_pl_breed, GF_MOVE | GF_LOOK, Lbe_use, Lbe_cont, Lbe_start, Lbe_stop, Lbe_tick
Lbe_use:
    PGOAL 0, 9f
    mov w0, #0
    ldr x9, [x21, #PR_BREED]
    cbnz x9, 9f
    bl pl_calmact
    cbz w0, 9f
    bl pl_same
    BASE _gl_breed, GL_USE
    blr x9
9:  LEAVE
Lbe_cont:
    PGOAL 0, 9f
    mov w0, #0
    ldr x9, [x21, #PR_BREED]
    ldr x10, [x22]
    cmp x9, x10
    b.ne 9f
    bl pl_calmact
    cbz w0, 9f
    bl pl_same
    BASE _gl_breed, GL_CONT
    blr x9
9:  LEAVE
Lbe_start:
    PGOAL 0, 9f
    ldp x9, x10, [x22]
    stp x9, x10, [x21, #PR_BREED]
9:  LEAVE
Lbe_stop:
    PGOAL 0, 9f
    stp xzr, xzr, [x21, #PR_BREED]
    mov x0, x19
    bl _nav_stop
    bl pl_same
    BASE _gl_breed, GL_STOP
    blr x9
9:  LEAVE
PASS Lbe_tick, _gl_breed, GL_TICK

; ================================================================ who has which
.section __DATA,__const
.p2align 3
Lp_unseen:  P_NEAREST 0
Lp_seen:    P_NEAREST GNTF_SEE
Lp_ignore:  .quad 0, Ltl_piglins, 0, 0
Lp_hurt:    .quad 0, 0, 0, 0
Lp_goldless: P_NEAREST GNTF_SEE | GNTF_PLAYER, when=Lwh_goldless
Lp_brutepl: P_NEAREST GNTF_SEE | GNTF_PLAYER, when=Lwh_bruteplayer
Lp_brutene: P_NEAREST GNTF_SEE | GNTF_MOBS, Ltl_nemesis, when=Lwh_brutenemesis
Lp_hogpl:   P_NEAREST GNTF_SEE | GNTF_PLAYER, when=Lwh_hoglin
Lp_look8:   .float 8.0, 0
            .quad 0, 0
Lp_door:    .quad 1
Lp_xbow:    .double 1.0, 64.0, 49.0
Lp_fleepig: .double 1.0, 12.0
            .long 1, 0
Lp_fleehog: .double 1.3, 15.0
            .long 0, 0
Lp_shy:     .double 0.4, 8.0
            .long 0, 1
.macro P_IDLE speed, loved
    .double \speed
    .long 0, GSTF_DRY
    .float 0.001
    .long 0
    .quad 0, 0
    .long \loved, 0
.endm
Lp_idle06:  P_IDLE 0.6, 1
Lp_idle04:  P_IDLE 0.4, 0
Lp_piglin:  .long PK_PIGLIN, 0
Lp_brute:   .long PK_BRUTE, 0
Lp_hogmelee: .double 1.0
            .long GMLF_FOLLOW, 41, 16, 0
            .quad 0
Lp_love:    .double 1.0
            .quad 0, _hoglin_child
Lp_parent:  .double 1.1

.globl _piglin_goals, _piglin_targets, _brute_goals, _brute_targets, _hoglin_goals, _hoglin_targets
_piglin_goals:                          ; no float goal: it sinks
    GOAL 0, _gl_open_door, Lp_door
    GOAL 1, _gl_pl_admire
    GOAL 1, _gl_pl_admseen
    GOAL 2, _gl_pl_away, Lp_fleepig
    GOAL 3, _gl_crossbow, Lp_xbow
    GOAL 3, _gl_pl_backup
    GOAL 3, _gl_piglin_spear
    GOAL 3, _gl_pl_fight
    GOAL 4, _gl_pl_repel
    GOAL 4, _gl_pl_wanted
    GOAL 4, _gl_pl_celebrate
    GOAL 5, _gl_pl_visit, Lp_piglin
    GOAL 5, _gl_pl_idle, Lp_idle06
    GOAL 5, _gl_pl_loved
    GOAL 6, _gl_look_player, Lp_look8
    GOAL 7, _gl_look_around
    GOALS_END
_piglin_targets:
    GOAL 1, _gl_hurt_by, Lp_ignore
    GOAL 2, _gl_pl_angry
    GOAL 3, _gl_pl_nemesis
    GOAL 4, _gl_nearest, Lp_goldless
    GOAL 5, _gl_pl_hunt
    GOALS_END
_brute_goals:
    GOAL 2, _gl_pl_fight
    GOAL 5, _gl_pl_visit, Lp_piglin
    GOAL 5, _gl_pl_visit, Lp_brute
    GOAL 5, _gl_pl_home
    GOAL 5, _gl_stroll, Lp_idle06
    GOAL 6, _gl_look_player, Lp_look8
    GOALS_END
_brute_targets:
    GOAL 1, _gl_hurt_by, Lp_ignore
    GOAL 2, _gl_pl_angry
    GOAL 3, _gl_nearest, Lp_brutepl
    GOAL 4, _gl_nearest, Lp_brutene
    GOALS_END
_hoglin_goals:
    GOAL 1, _gl_pl_away, Lp_fleehog
    GOAL 2, _gl_pl_infight, Lp_hogmelee
    GOAL 3, _gl_pl_breed, Lp_love
    GOAL 3, _gl_pl_repel
    GOAL 3, _gl_pl_away, Lp_shy
    GOAL 4, _gl_pl_parent, Lp_parent
    GOAL 5, _gl_pl_idle, Lp_idle04
    GOAL 6, _gl_look_player, Lp_look8
    GOALS_END
_hoglin_targets:
    GOAL 1, _gl_hurt_by, Lp_hurt
    GOAL 2, _gl_nearest, Lp_hogpl
    GOALS_END
.text

; ================================================================ a baby that rides
; pl_babyride(): babySometimesRideBabyHoglin: every 10 to 40 seconds of asking it wants to ride the baby hoglin it sees, for
; 10 to 30 seconds
pl_babyride:
    SUB
    add x0, x21, #PR_BABYHOG
    bl _ai_who
    cbz x0, 9f
    ldr w9, [x21, #PR_RIDETTL]
    cmp w9, #0
    b.gt 9f
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #7, 9f                      ; EF2_BABY
    ldr w9, [x21, #PR_RIDEWAIT]
    cbnz w9, 1f
    mov w0, #200
    mov w1, #800
    bl pl_between
    sub w0, w0, #1
    str w0, [x21, #PR_RIDEWAIT]
    b 9f
1:  subs w9, w9, #1
    str w9, [x21, #PR_RIDEWAIT]
    b.ne 9f
    mov w0, #200
    mov w1, #600
    bl pl_between
    add w0, w0, #1
    str w0, [x21, #PR_RIDETTL]
    str wzr, [x21, #PR_RIDEAIMED]
    add x0, x21, #PR_BABYHOG
    bl _ai_who
    mov x1, x0
    add x0, x21, #PR_RIDE
    bl _ai_remember
9:  RETSUB
; pl_vehicle() -> x0 the EN* it rides or 0, w1 1 when it rides something, there or not
pl_vehicle:
    SUB
    ldr w0, [x19, #EN_ID]
    bl _veh_of
    mov w1, #0
    cbz w0, 9f
    bl _ent_by_id
    mov w1, #1
9:  RETSUB
; pl_riding(): the ride activity: Mount, then DismountOrSkipMounting
pl_riding:
    ENTER
    bl pl_vehicle
    mov x22, x0
    mov w23, w1
    cbnz w23, 1f
    bl pl_mount
    bl pl_vehicle
    mov x22, x0
    cbnz w1, 1f
    ldr w9, [x21, #PR_RIDETTL]
    cmp w9, #0
    b.le 9f
    add x0, x21, #PR_RIDE
    bl _ai_who
    mov x22, x0
1:  cbz x22, 8f                         ; gone counts as dead
    ldr w9, [x22, #EN_FLAGS]
    tbz w9, #0, 8f                      ; EF2_ALIVE
    tbz w9, #7, 8f                      ; EF2_BABY
    ldr w9, [x21, #PR_HURT]
    cbnz w9, 8f
    add x1, x22, #EN_POS
    bl pl_dist
    mov w9, #64
    scvtf d1, w9
    fcmp d0, d1
    b.pl 8f
    mov x0, x22                         ; one on a piglin: while that is unhurt and rides itself
    bl pl_kind
    cmp w0, #PK_PIGLIN
    b.ne 9f
    mov x0, x22
    bl _piglin_rec
    cbz x0, 2f
    ldr w9, [x0, #PR_HURT]
    cbnz w9, 8f
2:  ldr w0, [x22, #EN_ID]
    bl _veh_of
    cbnz w0, 9f
8:  mov x0, x19
    bl _veh_off
    str wzr, [x21, #PR_RIDETTL]
9:  LEAVE
; pl_mount(): on its feet: gets on what it wants to ride once that is nearer than a block, else walks there at 0.8
pl_mount:
    ENTER 32
    ldr w9, [x21, #PR_RIDETTL]
    cmp w9, #0
    b.le 9f
    add x0, x21, #PR_RIDE
    bl _ai_who
    cbz x0, 9f
    mov x22, x0
    add x0, x22, #EN_POS
    mov x1, sp
    bl pl_block
    add x0, x19, #EN_POS
    add x1, sp, #16
    bl pl_block
    mov x0, sp
    add x1, sp, #16
    bl pl_apart
    mov w23, w0                         ; 1 or less: it is there
    mov x0, x19
    bl _nav_done
    cbnz w0, 3f
    cmp w23, #1
    b.gt 1f
    mov x0, x19
    bl _nav_stop
    b 9f
1:  ldr w9, [x21, #PR_RIDEAIMED]
    cbz w9, 2f
    mov x0, sp
    add x1, x21, #PR_RIDEAIM
    bl pl_apart
    cmp x1, #4                          ; it has moved more than two blocks
    b.ls 9f
2:  bl pl_aimride
    b 9f
3:  add x1, x22, #EN_POS
    bl pl_dist
    fmov d1, #1.0
    fcmp d0, d1
    b.pl 5f
    ; Piglin.startRiding: onto the top of up to three on that hoglin, if nobody sits there
    mov w24, #3
4:  mov x0, x22
    mov x1, sp
    mov w2, #1
    bl _veh_riders
    cbz w0, 41f
    subs w24, w24, #1
    b.eq 9f
    ldr x22, [sp]
    b 4b
41: cmp x22, x19
    b.eq 9f
    ldr w0, [x22, #EN_ID]
    bl _veh_count                       ; the player neither
    cbnz w0, 9f
    ldr w0, [x22, #EN_ID]
    ldr w1, [x19, #EN_ID]
    bl _veh_link
    cbz w0, 9f
    mov x0, x19
    mov w1, #1
    bl _lead_drop
    b 9f
5:  ldp d0, d1, [x22, #EN_POS]
    ldr d2, [x22, #EN_POS + 16]
    ldr s3, [x22, #E_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    mov x0, x19
    bl _ai_look_at
    cmp w23, #1
    b.le 9f
    bl pl_aimride
9:  LEAVE
; pl_aimride(x22 EN* there): a way to it, and which block that was
pl_aimride:
    SUB
    ldp d0, d1, [x22, #EN_POS]
    ldr d2, [x22, #EN_POS + 16]
    adr x9, 1f
    ldr d3, [x9]
    b 2f
    .p2align 3
1:  .double 0.8
2:  mov x0, x19
    bl _nav_move_to
    cbz w0, 9f
    add x0, x22, #EN_POS
    add x1, x21, #PR_RIDEAIM
    bl pl_block
    mov w9, #1
    str w9, [x21, #PR_RIDEAIMED]
9:  RETSUB
; pl_getoff(): a baby that rides a baby piglin or hoglin and has nothing to ride any more gets off: isBabyRidingBaby
pl_getoff:
    SUB
    ldr w9, [x21, #PR_RIDETTL]
    cmp w9, #0
    b.gt 9f
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #7, 9f                      ; EF2_BABY
    bl pl_vehicle
    cbz x0, 9f
    ldr w9, [x0, #EN_FLAGS]
    tbz w9, #7, 9f
    bl pl_kind
    cmp w0, #PK_PIGLIN
    ccmp w0, #PK_HOGLIN, #4, ne
    b.ne 9f
    mov x0, x19
    bl _veh_off
9:  RETSUB
; ================================================================ what hostile.s tells it
; _piglin_waits(EN*, w1 ticks): no hunt for so long: a new piglin's HUNTED_RECENTLY
FN _piglin_waits
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    bl _piglin_rec
    cbz x0, 1f
    ldr w9, [sp, #16]
    str x9, [x0, #PR_HUNT]
1:  ldp x29, x30, [sp], #32
    ret

; _piglin_home(EN*): a new brute lives where it stands: its HOME, valid in this dimension
FN _piglin_home
    MIND 0, 9f
    add x0, x19, #EN_POS
    add x1, x21, #PR_HOME
    bl pl_block
    ldr x9, [x19, #EN_LEVEL]
    ldr w9, [x9, #LVL_DIM]
    add w9, w9, #1
    str w9, [x21, #PR_HASHOME]
9:  LEAVE

; _piglin_hoghit(EN*, x1 who): an adult hoglin strikes: it flees from a piglin while those are more, and the others with
; it, else they all go for that one: HoglinAi.onHitTarget
FN _piglin_hoghit
    ENTER
    mov x22, x1
    mov x19, x0
    ldr x20, [x0, #EN_AI]
    bl _piglin_rec
    mov x21, x0
    cbz x20, 9f
    cbz x0, 9f
    cbz x22, 9f
    BABY 9f
    mov x0, x22
    bl pl_where
    mov x23, x0
    mov x0, x22
    bl pl_kind
    cmp w0, #PK_PIGLIN
    b.ne 1f
    bl pl_pigsmore
    cbz w0, 1f
    mov x0, x22
    mov x1, x23
    bl pl_flee
    mov x0, x22
    mov x1, x23
    bl pl_retreatall
    b 9f
1:  mov x0, x22
    bl pl_hogtell
9:  LEAVE

; ================================================================ their gold
; _piglin_guarded(LVL*, w1 block state, w2 1 = only those that see the player): the player mines or opens that block:
; _piglin_anger when it is in #guarded_by_piglins
FN _piglin_guarded
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x2, [sp, #16]
    mov w0, w1
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    ldp x0, x1, [sp, #16]
    ldp x29, x30, [sp], #32
    ADR x10, Lrepel
    cmp w9, #4096
    b.hs 1f
    ldrb w9, [x10, w9, uxtw]
    tbnz w9, #3, _piglin_anger
1:  ret

; _piglin_anger(LVL*, w1 1 = only those that see the player): PiglinAi.angerNearbyPiglins: each idle adult piglin within 16
; blocks goes for the player, if that one is neither creative nor a spectator
FN _piglin_anger
    ADR x9, _ai_player
    ldr w9, [x9, #PV_FLAGS]
    tst w9, #(TIF_CREATIVE | TIF_SPECTATOR)
    b.ne 1f
    uxtw x2, w1
    ADR x1, pl_robbed
    b _ent_each
1:  ret
; pl_robbed(EN*, x1 only who sees): one entity of the level. anger_piglins
pl_robbed:
    ldr w9, [x0, #EN_TYPE]
    cmp w9, #256
    b.hs 1f
    ADR x10, Lkinds
    ldrb w9, [x10, w9, uxtw]
    cmp w9, #PK_PIGLIN
    b.eq 2f
1:  ret
2:  MIND 0, 9f
    mov w22, w1                         ; _piglin_rec leaves x1 alone
    ldr w9, [x19, #EN_FLAGS]
    MOV32 w10, (EF2_ALIVE | EF2_REMOVED | EF2_REMOTE | 128) ; EF2_BABY
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
    b.ne 9f
    bl pl_activity
    cbnz w0, 9f                         ; PA_IDLE
    ADR x9, _ai_player
    ldp d0, d1, [x9, #PV_POS]
    ldr d2, [x9, #PV_POS + 16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS + 16]
    fabd d0, d0, d3
    fabd d1, d1, d4
    fabd d2, d2, d5
    fmaxnm d0, d0, d1
    fmaxnm d0, d0, d2
    fmov d1, #16.0
    fcmp d0, d1
    b.gt 9f
    cbz w22, 3f
    mov x0, x19
    bl _piglin_open
    cbz w0, 9f
3:  mov x0, x19
    mov x1, #1
    bl _ai_set_target
    bl pl_guardanger
9:  LEAVE

; ================================================================ hoglins that are fed
.section __DATA,__const
.p2align 3
Lhogops: .space AO_INTERACT
    .quad _hoglin_give
    .space AO_SIZE - AO_INTERACT - 8
.text
; _hoglin_give(EN*, SK *held or 0, LVL*) -> w0 as _passive_interact: 0 not its food, 2 it takes one, 5 the click ends there:
; Hoglin.mobInteract, Animal.mobInteract. A child grows by a tenth of what is left, a grown one falls in love
FN _hoglin_give
    ENTER
    mov x19, x0
    ldr x20, [x0, #EN_AI]
    cbz x1, 8f
    cbz x20, 8f
    ldr w9, [x1, #SK_COUNT]
    cmp w9, #0
    b.le 8f
    ldr w1, [x1, #SK_ITEM]
    ADR x9, Lhogfood
    ldr w0, [x9]
    bl _tag_has
    cbz w0, 8f
    mov x0, x19
    bl _piglin_rec
    cbz x0, 8f
    mov x21, x0
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 8f                      ; EF2_ALIVE
    ldp w22, w10, [x20, #AI_GROWTH]     ; and AI_INLOVE
    tbnz w22, #31, 1f
    cmp w22, #0
    ccmp w10, #0, #0, eq
    b.gt 7f
    cbnz w22, 7f
    mov w9, #600
    str w9, [x20, #AI_INLOVE]
    mov w9, #1
    str w9, [x21, #PR_FED]
    mov x0, x19
    mov w1, #18
    bl pl_event
    b 3f
1:  neg w9, w22                         ; getSpeedUpSecondsWhenFeeding, ageUp(seconds, true)
    mov w10, #20
    sdiv w9, w9, w10
    scvtf s0, w9
    FCONST s1, 0.1
    fmul s0, s0, s1
    fcvtzs w9, s0
    madd w23, w9, w10, w22
    cmp w23, #0
    csel w23, w23, wzr, lt
    ldr w9, [x21, #PR_FORCED]
    sub w10, w23, w22
    add w9, w9, w10
    str w9, [x21, #PR_FORCED]
    mov x0, x19
    mov w1, w23
    bl _hostile_grow
    cbnz w23, 3f
    mov x0, x19                         ; grown up: that becomes a pause before it breeds
    ldr w1, [x21, #PR_FORCED]
    bl _hostile_grow
3:  ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x19, #EN_FLAGS]
    mov w0, #2
    LEAVE
7:  mov w0, #5
    LEAVE
8:  mov w0, #0
    LEAVE
; pl_event(EN*, w1 entity event): for the particles, if somebody listens
pl_event:
    adrp x9, _passive_event_fn@GOTPAGE
    ldr x9, [x9, _passive_event_fn@GOTPAGEOFF]
    ldr x9, [x9]
    cbz x9, 1f
    br x9
1:  ret
; _hoglin_love(EN*): Animal.aiStep, once a living tick: its love runs down. Each tenth tick draws a heart, which nobody shows,
; like those of passive.s
FN _hoglin_love
    ENTER
    mov x19, x0
    ldr x20, [x0, #EN_AI]
    cbz x20, 9f
    ldp w9, w10, [x20, #AI_GROWTH]
    cbz w10, 9f
    ldr w11, [x19, #EN_FLAGS]
    tbz w11, #0, 9f                     ; EF2_ALIVE
    cmp w9, #0
    csel w10, w10, wzr, eq
    cmp w10, #0
    cset w9, gt
    sub w10, w10, w9
    str w10, [x20, #AI_INLOVE]
    cbz w9, 9f
    mov w11, #10
    udiv w12, w10, w11
    msub w12, w12, w11, w10
    cbnz w12, 9f
    mov w22, #3
1:  add x0, x19, #EN_RNG
    bl _lr_gauss
    subs w22, w22, #1
    b.ne 1b
    mov w22, #3
2:  add x0, x19, #EN_RNG
    bl _lr_double
    subs w22, w22, #1
    b.ne 2b
9:  LEAVE
; _hoglin_child(EN*, EN *partner): the end of its love: Animal.spawnChildFromBreeding: both rest for 6000 ticks, 1 to 7
; experience, and a child where it stands
FN _hoglin_child
    ENTER
    mov x19, x0
    mov x20, x1
    ldr x21, [x0, #EN_LEVEL]
    mov w23, #0                         ; the player fed one of them
    mov w24, #2
1:  mov x0, x19
    bl _piglin_rec
    cbz x0, 2f
    ldr w9, [x0, #PR_FED]
    orr w23, w23, w9
    str wzr, [x0, #PR_FED]
2:  ldr x9, [x19, #EN_AI]
    cbz x9, 3f
    mov w10, #6000
    stp w10, wzr, [x9, #AI_GROWTH]
3:  mov x9, x19                         ; the partner, then itself again
    mov x19, x20
    mov x20, x9
    subs w24, w24, #1
    b.ne 1b
    mov x0, x19
    mov w1, #18
    bl pl_event
    adrp x9, _passive_mob_drops@GOTPAGE
    ldr x9, [x9, _passive_mob_drops@GOTPAGEOFF]
    ldr w9, [x9]
    cbz w9, 4f
    add x0, x19, #EN_RNG
    mov w1, #7
    bl _lr_bound
    add w1, w0, #1
    adrp x9, _passive_orb_fn@GOTPAGE
    ldr x9, [x9, _passive_orb_fn@GOTPAGEOFF]
    ldr x9, [x9]
    cbz x9, 4f
    mov x0, x21
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    blr x9
4:  mov x0, x21
    ldr w1, [x19, #EN_TYPE]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    bl _ent_spawn
    cbz x0, 9f
    mov x22, x0
    movi v0.2d, #0
    add x9, x22, #EN_YAW                ; all eight angles: it looks south
    stp q0, q0, [x9]
    bl _hostile_ready
    mov x0, x22
    mov w1, #-24000
    bl _hostile_grow
    ldr w9, [x22, #EN_FLAGS]            ; Hoglin.getBreedOffspring: setPersistenceRequired
    orr w9, w9, #EF2_PERSIST
    str w9, [x22, #EN_FLAGS]
    cbz w23, 9f
    mov x0, x19
    mov x1, x20
    mov x2, x22
    bl _adv_bred
9:  LEAVE

; ================================================================ saves: Brain.Packed
.section __TEXT,__cstring,cstring_literals
Ldimnames: .asciz "minecraft:overworld"
Lnether:   .asciz "minecraft:the_nether"
Lend:      .asciz "minecraft:the_end"
.section __DATA,__const
.p2align 3
Ldims: .quad Ldimnames, Lnether, Lend, 0
.text
; opens the compound \name of the NW* in x20
.macro OPEN name
    CSTR x1, "\name"
    mov x0, x20
    bl _nbtw_begin
.endm
.macro SHUT
    mov x0, x20
    bl _nbtw_end
.endm
; pl_ttl(x0 i64 ticks): "ttl" and the end of a memory; the largest number is for ever and has none. x20 NW*
pl_ttl:
    SUB
    mov x9, #0x7fffffffffffffff
    cmp x0, x9
    b.eq 1f
    mov x2, x0
    CSTR x1, "ttl"
    mov x0, x20
    bl _nbtw_long
1:  SHUT
    RETSUB
; pl_true(x1 its name, x2 i64 ticks): a memory that is just there. x20 NW*
pl_true:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x2, [sp, #16]
    mov x0, x20
    bl _nbtw_begin
    mov x2, #1
    CSTR x1, "value"
    mov x0, x20
    bl _nbtw_byte
    ldr x0, [sp, #16]
    bl pl_ttl
    ldp x29, x30, [sp], #32
    ret

; _piglin_write(EN*, NW*): Brain, with what of its memories a save keeps: write_brain; a brute's home: put_brain
FN _piglin_write
    ENTER 16
    mov x19, x0
    mov x20, x1
    bl _piglin_rec
    mov x21, x0
    cbz x0, 9f
    ldr w22, [x21, #PR_KIND]
    cmp w22, #PK_HOGLIN
    b.ne 11f
    ldr x9, [x19, #EN_AI]               ; a hoglin's love, while it lasts
    cbz x9, 9f
    ldrsw x2, [x9, #AI_INLOVE]
    cmp w2, #0
    b.le 9f
    CSTR x1, "InLove"
    mov x0, x20
    bl _nbtw_int
    ldr w9, [x21, #PR_FED]
    cbz w9, 9f
    ADR x9, _passive_player_uuid
    ldp x9, x10, [x9]
    ror x9, x9, #32
    ror x10, x10, #32
    stp x9, x10, [sp]
    mov x2, sp
    mov w3, #4
    CSTR x1, "LoveCause"
    mov x0, x20
    bl _nbtw_ints
    b 9f
11: OPEN "Brain"
    OPEN "memories"
    ldr w9, [x21, #PR_ANGER]
    ldr w10, [x21, #PR_GUARDED]
    cmp w10, #2
    ccmp w9, #0, #4, eq
    b.le 1f
    OPEN "minecraft:angry_at"
    ldr x9, [x21, #PR_UUID]             ; as four ints, the high one of each half first
    ldr x10, [x21, #PR_UUID + 8]
    ror x9, x9, #32
    ror x10, x10, #32
    stp x9, x10, [sp]
    mov x2, sp
    mov w3, #4
    CSTR x1, "value"
    mov x0, x20
    bl _nbtw_ints
    ldrsw x0, [x21, #PR_ANGER]
    bl pl_ttl
1:  cmp w22, #PK_BRUTE
    b.ne 2f
    ldr w9, [x21, #PR_HASHOME]
    sub w23, w9, #1
    cmp w23, #2
    b.hi 3f
    OPEN "minecraft:home"
    OPEN "value"
    ADR x9, Ldims
    ldr x2, [x9, w23, uxtw #3]
    CSTR x1, "dimension"
    mov x0, x20
    bl _nbtw_string
    add x2, x21, #PR_HOME
    mov w3, #3
    CSTR x1, "pos"
    mov x0, x20
    bl _nbtw_ints
    SHUT
    SHUT
    b 3f
2:  ldr x2, [x21, #PR_HUNT]
    tbnz x2, #63, 21f
    CSTR x1, "minecraft:hunted_recently"
    bl pl_true
21: ldrsw x2, [x21, #PR_UNIV]
    cmp x2, #0
    b.le 3f
    CSTR x1, "minecraft:universal_anger"
    bl pl_true
3:  SHUT
    SHUT
    cmp w22, #PK_PIGLIN
    b.ne 9f
    mov x0, x19
    mov x1, x20
    bl _pigtrade_write
9:  LEAVE

; pl_memory(x0 NV* memories, x1 its name, x2 NV *value out) -> w0 the value's type or 0, x1 its ttl: none is for ever
pl_memory:
    ENTER 96
    mov x22, x2
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nbtr_get
    cmp w0, #10
    b.ne 8f
    mov x24, #0x7fffffffffffffff
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "ttl"
    bl _nbtr_get
    sub w0, w0, #1
    cmp w0, #5                          ; numbers only
    b.hi 1f
    add x0, sp, #48
    bl _nbtr_int
    cmp x0, #0
    csel x24, x0, xzr, gt
1:  mov x0, x22
    mov x1, sp
    CSTR x2, "value"
    bl _nbtr_get
    mov x1, x24
    b 9f
8:  mov w0, #0
9:  LEAVE
; pl_istrue(x0 NV* memories, x1 name) -> x0 its ticks, or -1 when it is not there
pl_istrue:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    add x2, sp, #16
    bl pl_memory
    str x1, [sp, #64]
    cmp w0, #1
    b.ne 1f
    add x0, sp, #16
    bl _nbtr_int
    cbz x0, 1f
    ldr x0, [sp, #64]
    b 2f
1:  mov x0, #-1
2:  ldp x29, x30, [sp], #80
    ret

; _piglin_read(EN*, NV* its tag): the same back: read_brain. A brute's home too, which reference/horizon forgets and the
; game does not
FN _piglin_read
    ENTER 160
    mov x19, x0
    mov x20, x1
    bl _piglin_rec
    mov x21, x0
    cbz x0, 9f
    ldr w22, [x21, #PR_KIND]
    cmp w22, #PK_HOGLIN
    b.ne 11f
    mov x0, sp
    mov x1, x20
    CSTR x2, "InLove"
    bl _nbtr_get
    sub w0, w0, #1
    cmp w0, #5                          ; numbers only
    b.hi 9f
    mov x0, sp
    bl _nbtr_int
    ldr x9, [x19, #EN_AI]
    cbz x9, 9f
    str w0, [x9, #AI_INLOVE]
    mov x0, sp
    mov x1, x20
    CSTR x2, "LoveCause"
    bl _nbtr_get
    cmp w0, #11
    cset w9, eq
    str w9, [x21, #PR_FED]
    b 9f
11: mov x9, #-1
    str x9, [x21, #PR_HUNT]             ; only a new one waits without having been told
    str wzr, [x21, #PR_UNIV]
    cmp w22, #PK_PIGLIN
    b.ne 1f
    mov x0, x19
    mov x1, x20
    bl _pigtrade_read
1:  add x0, sp, #48
    mov x1, x20
    CSTR x2, "Brain"
    bl _nbtr_get
    cmp w0, #10
    b.ne 9f
    mov x0, sp
    add x1, sp, #48
    CSTR x2, "memories"
    bl _nbtr_get
    cmp w0, #10
    b.ne 9f
    mov x0, sp
    CSTR x1, "minecraft:angry_at"
    add x2, sp, #48
    bl pl_memory
    cmp w0, #11
    b.ne 2f
    ldr w9, [sp, #48 + 20]              ; NV_COUNT
    cmp w9, #4
    b.ne 2f
    ldr x9, [sp, #48]
    ldp x10, x11, [x9]
    rev x10, x10
    rev x11, x11
    str x10, [x21, #PR_UUID]
    str x11, [x21, #PR_UUID + 8]
    mov w9, #2
    str w9, [x21, #PR_GUARDED]
    mov w9, #0x7fffffff
    cmp x1, x9
    csel x9, x1, x9, lo
    str w9, [x21, #PR_ANGER]
    cbz w9, 2f
    add x0, x21, #PR_ANGRY
    mov x1, #1
    bl _ai_remember
2:  cmp w22, #PK_BRUTE
    b.eq 4f
    mov x0, sp
    CSTR x1, "minecraft:hunted_recently"
    bl pl_istrue
    str x0, [x21, #PR_HUNT]
    mov x0, sp
    CSTR x1, "minecraft:universal_anger"
    bl pl_istrue
    cmp x0, #0
    csel x0, x0, xzr, gt
    mov w9, #0x7fffffff
    cmp x0, x9
    csel x0, x0, x9, lo
    str w0, [x21, #PR_UNIV]
    b 9f
4:  str wzr, [x21, #PR_HASHOME]
    mov x0, sp
    CSTR x1, "minecraft:home"
    add x2, sp, #48
    bl pl_memory
    cmp w0, #10
    b.ne 9f
    add x0, sp, #96
    add x1, sp, #48
    CSTR x2, "pos"
    bl _nbtr_get
    cmp w0, #11
    b.ne 9f
    ldr w9, [sp, #96 + 20]
    cmp w9, #3
    b.ne 9f
    ldr x9, [sp, #96]
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    rev w10, w10
    rev w11, w11
    rev w12, w12
    add x9, x21, #PR_HOME
    stp w10, w11, [x9]
    str w12, [x9, #8]
    add x0, sp, #96
    add x1, sp, #48
    CSTR x2, "dimension"
    bl _nbtr_get
    ADR x23, Ldims
    mov w24, #0
5:  ldr x1, [x23, w24, uxtw #3]
    cbz x1, 9f
    add x0, sp, #96
    bl _nbtr_is
    add w24, w24, #1
    cbz w0, 5b
    str w24, [x21, #PR_HASHOME]
9:  LEAVE

.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
.long 0
.globl _pigtrade_init, _pigtrade_write, _pigtrade_read
.weak_definition _pigtrade_init
.weak_definition _pigtrade_write
.weak_definition _pigtrade_read
_pigtrade_init:
_pigtrade_write:
_pigtrade_read:
    ret
; without vehicle.s and lead.s nobody rides
.irp f, _animal_ops_set, _hostile_ready, _hostile_grow, _adv_bred, _veh_of, _veh_off, _veh_riders, _veh_count, _veh_link, _lead_drop
    .globl \f
    .weak_definition \f
\f:
    mov w0, #0
    ret
.endr
.globl _piglin_admired, _hostile_voice, _hostile_zombifies
.weak_definition _piglin_admired
.weak_definition _hostile_voice
.weak_definition _hostile_zombifies
_piglin_admired:
_hostile_voice:
    ret
_hostile_zombifies:
    mov w0, #0
    ret
.text
; passive.s's; empty without it
.comm _passive_player_uuid,16,3
.comm _passive_event_fn,8,3
.comm _passive_orb_fn,8,3
.comm _passive_mob_drops,4,2
