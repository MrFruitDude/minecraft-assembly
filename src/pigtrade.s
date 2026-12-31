; The gold of piglins: what they pick up, wear, eat and stash, how they admire it in the other hand, what they give for an
; ingot, and what a death or a change of kind leaves of their pack. What they remember and do is piglin.s's.
; Ported from reference/horizon crates/horizon-gameplay/src/piglins.rs, horizon-client/src/game/mobs/piglins.rs,
; mobs/piglin.rs (admire_seen, finish_conversion_drops) and mobs/drops.rs. Main thread only.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "advance.inc"
.set AI_DEFS_ONLY, 1
.include "../aicore.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.set ANIMAL_DEFS_ONLY, 1
.include "../animal_land_ops.s"
.include "piglin.inc"
.set HD_FLAGS, EN_DATA0+8       ; hostile.s
.set HDF_LOOT, 16               ; CanPickUpLoot
.set IE_BITS, EN_DATA0+4        ; itement.s: u32 1 IE_THROWER is set
.set IE_THROWER, EN_EXTRA       ; as EN_UUID
.set PR_CONSUMED, 2             ; passive.s: a click that uses one of the stack up
.set PR_PASS, 0
; LC of loot.s
.set LC_LEVEL, 0
.set LC_SEQS, 144
.set LC_SIZE, 160
.set NV_SIZE, 48                ; nbt.s
.set NI_SIZE, 32
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set ITEM_CAP, 1024             ; item entities looked at in one tick
.set EAT_TICKS, 200
.set OFFHAND, EN_EQUIP + SK_SIZE

; ids that init looks up: item tags, then items, then what lies on the ground
.set PT_LOVED, 0
.set PT_FOOD, 4
.set PT_REPEL, 8
.set PT_BABY, 12                ; #ignored_by_piglin_babies
.set PT_ARMS, 16                ; #piglin_preferred_weapons
.set PT_INGOT, 20
.set PT_NUGGET, 24
.set PT_SHIELD, 28
.set PT_ETITEM, 32              ; entity type item
.set PT_TABLE, 36               ; loot table
.zerofill __DATA,__bss,Lpt,40,3
; the item entities of the tick that Litime is the level time of, and their level
.zerofill __DATA,__bss,Litems,ITEM_CAP*8,4
.zerofill __DATA,__bss,Lilvl,8,3
.zerofill __DATA,__bss,Litime,8,3
.zerofill __DATA,__bss,Lin,4,2
.section __DATA,__const
.p2align 3
Lops: .space AO_INTERACT
    .quad _piglin_give
    .space AO_SIZE - AO_INTERACT - 8
.section __TEXT,__const
; IT_EQSLOT -> 0 main hand, 1 off hand, 2 feet .. 5 head; what goes nowhere else is for the main hand
Lslots: .byte 0, 2, 3, 4, 5, 0, 1, 0, 0
.p2align 3
Lv03:  .quad 0x3fd3333340000000 ; 0.30000001192092896
Lv0212: .quad 0x3fcb333340000000 ; an item's eyes: 0.2125f
.text
.p2align 2

.macro SUB
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.endm
.macro RETSUB
    ldp x29, x30, [sp], #16
    ret
.endm
; w0 1 when the item w\r is in the tag at \at of Lpt
.macro INTAG at, r
    ADR x9, Lpt
    ldr w0, [x9, #\at]
    mov w1, \r
    bl _tag_has
.endm
; x19 EN*, x20 AI*, x21 PR* of a piglin, else on to \out. \n bytes of frame
.macro PIG n, out
    ENTER \n
    mov x19, x0
    ldr x20, [x0, #EN_AI]
    bl _piglin_rec
    mov x21, x0
    cbz x20, \out
    cbz x0, \out
    ldr w9, [x0, #PR_KIND]
    cmp w9, #PK_PIGLIN
    b.ne \out
.endm

; _pigtrade_init(): the names. After the pack and the loot tables are there
FN _pigtrade_init
    ENTER
    ADR x19, Lpt
    .irp p, loved, food, repellents
    mov w0, #1
    CSTR x1, "minecraft:piglin_\p"
    bl _tag_find
    str w0, [x19], #4
    .endr
    mov w0, #1
    CSTR x1, "minecraft:ignored_by_piglin_babies"
    bl _tag_find
    str w0, [x19], #4
    mov w0, #1
    CSTR x1, "minecraft:piglin_preferred_weapons"
    bl _tag_find
    str w0, [x19], #4
    .irp i, gold_ingot, gold_nugget, shield
    CSTR x0, "minecraft:\i"
    bl _item_find
    str w0, [x19], #4
    .endr
    CSTR x0, "minecraft:item"
    bl _ent_find
    str w0, [x19], #4
    mov w9, #-1                         ; looked up when the first trade is due
    str w9, [x19]
    ADR x9, Litime
    mov x10, #-1
    str x10, [x9]
    CSTR x0, "minecraft:piglin"
    bl _ent_find
    ADR x1, Lops
    bl _animal_ops_set
    LEAVE

; ================================================================ what it wants
; pt_wanted(x19 EN*, w22 item) -> w0 1: loved, or for a grown one a preferred weapon
pt_wanted:
    SUB
    INTAG PT_LOVED, w22
    cbnz w0, 9f
    ldr w9, [x19, #EN_FLAGS]
    tbnz w9, #7, 9f                     ; EF2_BABY
    INTAG PT_ARMS, w22
9:  RETSUB
; pt_slot(x23 SK*) -> w0 0 to 5
pt_slot:
    SUB
    mov x0, x23
    bl _item_eqslot
    ADR x9, Lslots
    cmp w0, #8
    csel w0, w0, wzr, ls
    ldrb w0, [x9, w0, uxtw]
    RETSUB
; pt_replace(x19 EN*, x23 const SK*, w1 slot) -> w0 1: Piglin.canReplaceCurrentItem
pt_replace:
    ENTER
    mov w24, w1
    add x25, x19, #EN_EQUIP
    add x25, x25, x24, lsl #5
    ldr w9, [x25, #SK_COUNT]
    cmp w9, #0
    b.le 8f
    mov x0, x25
    CSTR x1, "minecraft:binding_curse"
    bl _item_ench_level
    cmp w0, #0
    b.gt 7f
    ldr w22, [x23, #SK_ITEM]
    bl pt_wanted
    mov w26, w0
    ldr w22, [x25, #SK_ITEM]
    bl pt_wanted
    cmp w26, w0
    b.ne 1f
    mov x0, x19
    mov x1, x23
    mov w2, w24
    bl _gear_beats
    LEAVE
1:  mov w0, w26
    LEAVE
7:  mov w0, #0
    LEAVE
8:  mov w0, #1
    LEAVE
; pt_space(x21 PR*, x23 const SK*) -> w0 1: its pack takes at least one of it
pt_space:
    ENTER
    mov x0, x23
    bl _item_max
    mov w22, w0
    add x24, x21, #PR_PACK
    mov w25, #PACK_SLOTS
1:  ldr w9, [x24, #SK_COUNT]
    cmp w9, #0
    b.le 8f
    cmp w9, w22
    b.ge 2f
    mov x0, x24
    mov x1, x23
    bl _item_same
    cbnz w0, 8f
2:  add x24, x24, #SK_SIZE
    subs w25, w25, #1
    b.ne 1b
    mov w0, #0
    LEAVE
8:  mov w0, #1
    LEAVE
; pt_holdsloved(x19) -> w0 1: its other hand holds something loved
pt_holdsloved:
    ldr w9, [x19, #OFFHAND + SK_COUNT]
    mov w0, #0
    cmp w9, #0
    b.le 1f
    SUB
    ldr w1, [x19, #OFFHAND + SK_ITEM]
    INTAG PT_LOVED, w1
    ldp x29, x30, [sp], #16
1:  ret
; pt_wants(x19 EN*, x20 AI*, x21 PR*, x23 const SK*) -> w0 1: Piglin.wantsToPickUp, PiglinAi.wantsToPickup
pt_wants:
    ENTER
    ldr w9, [x19, #HD_FLAGS]
    tst w9, #HDF_LOOT
    b.eq 7f
    ldr w22, [x23, #SK_ITEM]
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #7, 1f                      ; EF2_BABY
    INTAG PT_BABY, w22
    cbnz w0, 7f
1:  INTAG PT_REPEL, w22
    cbnz w0, 7f
    ldr w9, [x21, #PR_ADMOFF]
    ldr x10, [x20, #AI_TGT]
    cmp w9, #0
    ccmp x10, #0, #4, gt
    b.ne 7f
    ADR x9, Lpt
    ldr w10, [x9, #PT_INGOT]
    cmp w22, w10
    b.eq 3f
    ldr w10, [x9, #PT_NUGGET]
    cmp w22, w10
    b.eq 4f
    INTAG PT_FOOD, w22
    cbz w0, 2f
    ldr w9, [x21, #PR_ATE]
    cmp w9, #0
    b.gt 7f
    b 4f
2:  INTAG PT_LOVED, w22
    cbz w0, 5f
    bl pt_holdsloved
    cbnz w0, 7f
    b 4f
3:  bl pt_holdsloved
    eor w0, w0, #1
    LEAVE
4:  bl pt_space
    LEAVE
5:  bl pt_slot
    mov w1, w0
    bl pt_replace
    LEAVE
7:  mov w0, #0
    LEAVE

; ================================================================ where it goes
; pt_throw(x19 EN*, x23 SK*, x0 const f64 to[3]): BehaviorUtils.throwItem: at 0.3 a tick from under its eyes. The stack is
; copied; itement.s gives it the ten ticks
pt_throw:
    ENTER
    mov x24, x0
    ADR x9, Lv03
    ldr d8, [x9]
    ldr s1, [x19, #E_EYE]
    fcvt d1, s1
    ldr d2, [x19, #EN_POS + 8]
    fadd d1, d2, d1
    adr x9, 1f
    ldr d3, [x9]
    b 2f
    .p2align 3
1:  .double 0.3
2:  fsub d1, d1, d3
    ldr d0, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    ldr x0, [x19, #EN_LEVEL]
    mov x1, x23
    bl _ent_drop
    cbz x0, 9f
    ldp d0, d1, [x24]
    ldr d2, [x24, #16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS + 16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d3, d0, d0
    fmul d4, d1, d1
    fmul d5, d2, d2
    fadd d3, d3, d4
    fadd d3, d3, d5
    fsqrt d3, d3
    MOV64 x9, 0x3eb0c6f7a0b5ed8d        ; 1e-6
    fmov d4, x9
    fmaxnm d3, d3, d4
    fdiv d0, d0, d3
    fdiv d1, d1, d3
    fdiv d2, d2, d3
    fmul d0, d0, d8
    fmul d1, d1, d8
    fmul d2, d2, d8
    stp d0, d1, [x0, #EN_VEL]
    str d2, [x0, #EN_VEL + 16]
    ldp x9, x10, [x19, #EN_UUID]        ; ItemEntity.setThrower
    add x11, x0, #IE_THROWER
    stp x9, x10, [x11]
    ldr w9, [x0, #IE_BITS]
    orr w9, w9, #1
    str w9, [x0, #IE_BITS]
9:  LEAVE
; pt_random(x19 EN*, x0 f64 out[3]): somewhere within four blocks, a block up. From the level's random numbers
pt_random:
    ENTER
    mov x24, x0
    ldr x25, [x19, #EN_LEVEL]
    add x25, x25, #LVL_RNG
    mov x0, x25
    bl _lr_float
    fmov s1, #8.0
    fmov s2, #4.0
    fmul s0, s0, s1
    fsub s0, s0, s2
    fcvt d0, s0
    ldr d1, [x19, #EN_POS]
    fadd d0, d1, d0
    str d0, [x24]
    ldr d0, [x19, #EN_POS + 8]
    fmov d1, #1.0
    fadd d0, d0, d1
    str d0, [x24, #8]
    mov x0, x25
    bl _lr_float
    fmov s1, #8.0
    fmov s2, #4.0
    fmul s0, s0, s1
    fsub s0, s0, s2
    fcvt d0, s0
    ldr d1, [x19, #EN_POS + 16]
    fadd d0, d1, d0
    str d0, [x24, #16]
    LEAVE
; pt_give(x19 EN*, x1 const SK*): PiglinAi.throwItems, one stack: to a player nearer than 16 blocks, else anywhere. Before
; the first one its arm swings. Also a loot table's emit
pt_give:
    ENTER 32
    mov x19, x0
    mov x23, x1
    ldr w9, [x23, #SK_COUNT]
    cmp w9, #0
    b.le 9f
    ldr w9, [x19, #EN_SWING]
    sub w9, w9, #1
    cmp w9, #3
    b.lo 1f
    mov w9, #1
    str w9, [x19, #EN_SWING]
1:  ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    mov w11, #(TIF_PRESENT | TIF_ALIVE | TIF_SPECTATOR)
    and w10, w10, w11
    cmp w10, #(TIF_PRESENT | TIF_ALIVE)
    b.ne 2f
    ldp d0, d1, [x9, #PV_POS]
    ldr d2, [x9, #PV_POS + 16]
    fmov d6, #1.0
    fadd d7, d1, d6
    stp d0, d7, [sp]
    str d2, [sp, #16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS + 16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    mov w9, #256
    scvtf d1, w9
    fcmp d0, d1
    b.mi 3f
2:  mov x0, sp
    bl pt_random
3:  mov x0, sp
    bl pt_throw
9:  LEAVE

; pt_add(x21 PR*, x23 SK*): SimpleContainer.addItem: onto stacks of its kind, then into empty places. What does not fit
; stays in x23
pt_add:
    ENTER
    mov x0, x23
    bl _item_max
    mov w22, w0
    mov w26, #0                         ; first only where there is some
1:  add x24, x21, #PR_PACK
    mov w25, #PACK_SLOTS
2:  ldr w9, [x23, #SK_COUNT]
    cmp w9, #0
    b.le 9f
    ldr w9, [x24, #SK_COUNT]
    cmp w9, #0
    cset w9, le
    cmp w9, w26
    b.ne 3f
    mov x0, x24
    mov x1, x23
    mov w2, w22
    bl _item_merge
3:  add x24, x24, #SK_SIZE
    subs w25, w25, #1
    b.ne 2b
    add w26, w26, #1
    cmp w26, #2
    b.ne 1b
9:  LEAVE
; pt_stash(x19, x21, x23 SK*): PiglinAi.putInInventory: into its pack, and the rest is thrown away. x23 is empty then
pt_stash:
    ENTER 32
    bl pt_add
    ldr w9, [x23, #SK_COUNT]
    cmp w9, #0
    b.le 9f
    mov x0, sp
    bl pt_random
    mov x0, sp
    bl pt_throw
9:  mov x0, x23
    bl _item_clear
    LEAVE
; pt_equip(x19, x21, x23 const SK*) -> w0 1 when it wears or holds it now: Mob.equipItemIfPossible for a piglin
pt_equip:
    ENTER
    bl pt_slot
    mov w24, w0
    mov w1, w0
    bl pt_replace
    cbnz w0, 1f
    cmp w24, #1
    b.ls 8f
    mov w24, #0                         ; armour that beats nothing goes into an empty hand
    ldr w9, [x19, #EN_EQUIP + SK_COUNT]
    cmp w9, #0
    b.gt 8f
1:  mov x0, x19
    mov x1, x23
    mov w2, w24
    mov w3, #1
    bl _gear_put
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; pt_keep(x19, x21, x23 SK*): it wears it, or it goes into the pack. x23 is empty then
pt_keep:
    ENTER
    ldr w9, [x23, #SK_ITEM]
    ADR x10, Lpt
    ldr w10, [x10, #PT_NUGGET]
    cmp w9, w10
    b.eq 1f
    bl pt_equip
    cbz w0, 1f
    mov x0, x23
    bl _item_clear
    LEAVE
1:  bl pt_stash
    LEAVE

; ================================================================ admiring
; pt_admire(x19 EN*, x21 PR*, x23 SK*, one item): PiglinAi.holdInOffhand, admireGoldItem. x23 is empty then
pt_admire:
    ENTER
    ldr w9, [x19, #OFFHAND + SK_COUNT]
    cmp w9, #0
    b.le 1f
    ldr x0, [x19, #EN_LEVEL]            ; what that hand held falls, whole
    add x1, x19, #OFFHAND
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    bl _ent_drop
1:  ldr w9, [x23, #SK_ITEM]
    ADR x10, Lpt
    ldr w10, [x10, #PT_INGOT]
    cmp w9, w10
    b.eq 2f
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x19, #EN_FLAGS]
2:  add x0, x19, #OFFHAND
    mov x1, x23
    bl _item_swap
    mov x0, x23
    bl _item_clear
    mov x0, x19
    mov w1, #1
    fmov s0, #2.0
    bl _gear_set_chance
    str wzr, [x21, #PR_SEENADM]
    mov w9, #ADMIRE_TICKS
    str w9, [x21, #PR_USING]
    str wzr, [x21, #PR_HASPOINT]
    mov x0, x19
    bl _nav_stop
    LEAVE

; _piglin_give(EN*, SK *held or 0, LVL*) -> w0 PR_CONSUMED: the player hands an ingot over: PiglinAi.mobInteract
FN _piglin_give
    ENTER 32
    mov x19, x0
    mov x24, x1
    cbz x1, 8f
    bl _piglin_rec
    mov x21, x0
    cbz x0, 8f
    ldr w9, [x21, #PR_KIND]
    cmp w9, #PK_PIGLIN
    b.ne 8f
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 8f                      ; EF2_ALIVE
    tbnz w9, #7, 8f                     ; EF2_BABY
    ldr w9, [x21, #PR_USING]
    ldr w10, [x21, #PR_SEENADM]
    ldr w11, [x21, #PR_ADMOFF]
    orr w9, w9, w10
    orr w9, w9, w11
    cbnz w9, 8f
    ldp w9, w10, [x24]
    ADR x11, Lpt
    ldr w11, [x11, #PT_INGOT]
    cmp w9, w11
    b.ne 8f
    cmp w10, #0
    b.le 8f
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x23, sp
    mov x0, x23
    mov x1, x24
    bl _item_copy                       ; alive.s takes the one from the stack
    mov w9, #1
    str w9, [x23, #SK_COUNT]
    bl pt_admire
    mov w0, #PR_CONSUMED
    LEAVE
8:  mov w0, #PR_PASS
    LEAVE

; pt_shield(x0 const SK*) -> w0 1: it can block, so it stays in that hand: DataComponents.BLOCKS_ATTACKS. The pack does
; not say which items block by themselves: of the game's it is the shield
pt_shield:
    ldr w9, [x0, #SK_ITEM]
    ADR x10, Lpt
    ldr w10, [x10, #PT_SHIELD]
    stp x29, x30, [sp, #-(16 + NV_SIZE)]!
    mov x29, sp
    add x2, sp, #16
    cmp w9, w10
    b.eq 1f
    CSTR x1, "minecraft:blocks_attacks"
    bl _item_comp_get
    cmp w0, #0
    cset w0, ne
    b 2f
1:  CSTR x1, "!minecraft:blocks_attacks"
    bl _item_comp_get
    cmp w0, #0
    cset w0, eq
2:  ldp x29, x30, [sp], #(16 + NV_SIZE)
    ret

; _piglin_admired(EN*): the admiring is over, or a hit ended it (PR_HITSTOP: then it gives nothing for an ingot):
; PiglinAi.stopHoldingOffHandItem
FN _piglin_admired
    PIG 32, 9f
    ldr w28, [x21, #PR_HITSTOP]
    str wzr, [x21, #PR_HITSTOP]
    ldr w9, [x19, #OFFHAND + SK_COUNT]
    cmp w9, #0
    b.le 9f
    add x0, x19, #OFFHAND
    bl pt_shield
    cbnz w0, 9f
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x23, sp
    mov x0, x23
    add x1, x19, #OFFHAND
    bl _item_move
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #7, 4f                      ; EF2_BABY
    bl pt_equip
    cbnz w0, 8f
    ldr w9, [x19, #EN_EQUIP + SK_COUNT] ; a child holds it, and parts with what it held
    cmp w9, #0
    b.le 3f
    ldr w1, [x19, #EN_EQUIP + SK_ITEM]
    INTAG PT_LOVED, w1
    cbz w0, 2f
    add x23, x19, #EN_EQUIP
    bl pt_stash
    mov x23, sp
    b 3f
2:  mov x0, x19
    add x1, x19, #EN_EQUIP
    bl pt_give
3:  add x0, x19, #EN_EQUIP
    mov x1, x23
    bl _item_swap
    mov x0, x19
    mov w1, #0
    fmov s0, #2.0
    bl _gear_set_chance
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x19, #EN_FLAGS]
    b 8f
4:  ldr w9, [x23, #SK_ITEM]
    ADR x10, Lpt
    ldr w10, [x10, #PT_INGOT]
    cmp w9, w10
    b.eq 5f
    bl pt_keep
    b 9f
5:  cbnz w28, 8f                        ; lost to the hit
    bl pt_barter
8:  mov x0, x23
    bl _item_clear
9:  LEAVE

; pt_barter(x19): what the table gives for an ingot flies to the player: PiglinAi.getBarterResponseItems
pt_barter:
    ENTER LC_SIZE
    ADR x20, Lpt
    ldr w1, [x20, #PT_TABLE]
    tbz w1, #31, 1f
    CSTR x0, "minecraft:gameplay/piglin_bartering"
    bl _loot_find
    str w0, [x20, #PT_TABLE]
    tbnz w0, #31, 9f
1:  mov x0, sp
    bl _loot_ctx_init
    ldr x9, [x19, #EN_LEVEL]
    str x9, [sp, #LC_LEVEL]
    bl _sv_seqs
    str x0, [sp, #LC_SEQS]
    mov x0, sp
    ldr w1, [x20, #PT_TABLE]
    ADR x2, pt_give
    mov x3, x19
    bl _loot_run
9:  LEAVE

; ================================================================ what lies around
; pt_list(x0 LVL*) -> w0 how many are in Litems: the item entities of this tick, looked for once
pt_list:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, Litime
    ADR x10, Lilvl
    ldr x11, [x0, #LVL_TIME]
    ldr x12, [x9]
    ldr x13, [x10]
    cmp x11, x12
    ccmp x13, x0, #0, eq
    b.eq 1f
    str x11, [x9]
    str x0, [x10]
    ADR x9, Lin
    str wzr, [x9]
    ADR x1, pt_note
    mov x2, #0
    bl _ent_each
1:  ADR x9, Lin
    ldr w0, [x9]
    ldp x29, x30, [sp], #16
    ret
pt_note:
    ldr w9, [x0, #EN_TYPE]
    ADR x10, Lpt
    ldr w10, [x10, #PT_ETITEM]
    cmp w9, w10
    b.ne 1f
    ADR x9, Lin
    ldr w10, [x9]
    cmp w10, #ITEM_CAP
    b.hs 1f
    ADR x11, Litems
    str x0, [x11, w10, uxtw #3]
    add w10, w10, #1
    str w10, [x9]
1:  ret
; pt_reach(x19 EN*, x0 EN *item) -> w0 1: its box, a block wider to the sides, meets the item's. Leaf but for _ent_box
pt_reach:
    stp x29, x30, [sp, #-128]!
    mov x29, sp
    str x0, [sp, #112]
    add x1, sp, #16
    bl _ent_box
    mov x0, x19
    add x1, sp, #64
    bl _ent_box
    fmov d6, #1.0
    ldp d0, d1, [sp, #16]
    ldp d2, d3, [sp, #32]
    ldp d4, d5, [sp, #48]
    ldp d16, d17, [sp, #64]
    ldp d18, d19, [sp, #80]
    ldp d20, d21, [sp, #96]
    fsub d16, d16, d6
    fsub d18, d18, d6
    fadd d19, d19, d6
    fadd d21, d21, d6
    mov w0, #0
    fcmp d16, d3
    b.pl 1f
    fcmp d17, d4
    b.pl 1f
    fcmp d18, d5
    b.pl 1f
    fcmp d0, d19
    b.pl 1f
    fcmp d1, d20
    b.pl 1f
    fcmp d2, d21
    b.pl 1f
    mov w0, #1
1:  ldp x29, x30, [sp], #128
    ret
; pt_sees(x19 EN*, x0 EN *item) -> w0 1: nothing between its eyes and the item's
pt_sees:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS + 16]
    ADR x9, Lv0212
    ldr d3, [x9]
    fadd d1, d1, d3
    stp d0, d1, [sp, #40]
    str d2, [sp, #56]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    ldr s3, [x19, #E_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    stp d0, d1, [sp, #16]
    str d2, [sp, #32]
    ldr x0, [x19, #EN_LEVEL]
    add x1, sp, #16
    add x2, sp, #40
    mov w3, #0
    bl _ai_clear
    ldp x29, x30, [sp], #64
    ret

; pt_seen(x19, x21, w0 1 = something it wants is in sight, d0 its squared distance, w1 1 = and that is loved): the memories
; ADMIRING_ITEM and TIME_TRYING_TO_REACH_ADMIRE_ITEM: admire_seen
pt_seen:
    ldr w9, [x19, #OFFHAND + SK_COUNT]
    cmp w9, #0
    csel w9, w9, wzr, gt
    ldr w10, [x21, #PR_USING]
    cmp w9, #0
    ccmp w10, #0, #4, ne
    b.ne 9f                             ; it holds one: that goes on
    ldr w11, [x21, #PR_SEENADM]
    cbz w11, 5f
    cbnz w9, 9f
    cbz w0, 3f
    mov w9, #81
    scvtf d1, w9
    fcmp d0, d1
    b.pl 3f
    ldr w9, [x21, #PR_REACHT]           ; ticks + 1
    cmp w9, #201
    b.gt 2f
    add w9, w9, #1
    str w9, [x21, #PR_REACHT]
    ret
2:  str wzr, [x21, #PR_REACHT]          ; tired of trying
    mov w9, #200
    str w9, [x21, #PR_WALKOFF]
3:  str wzr, [x21, #PR_SEENADM]
    ret
5:  ldr w9, [x21, #PR_ADMOFF]
    ldr w10, [x21, #PR_WALKOFF]
    orr w9, w9, w10
    cmp w9, #0
    ccmp w1, #0, #4, eq
    b.eq 9f
    mov w9, #ADMIRE_TICKS
    str w9, [x21, #PR_SEENADM]
9:  ret

; _piglin_look(EN*): after its tick: takes what it wants from around its feet, and where its brain had a turn looks for
; more: piglin_pickups. hostile.s calls it for each piglin that ticked
FN _piglin_look
    ADR x9, _ent_g
    ldr w9, [x9, #G_GRIEF]
    cbnz w9, 1f
    ret
1:  PIG SK_SIZE, 9f
    ldr w9, [x19, #EN_FLAGS]
    MOV32 w10, (EF2_ALIVE | EF2_REMOVED | EF2_REMOTE)
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
    b.ne 9f
    ldr w9, [x19, #EN_AGE]
    add w9, w9, #1
    ldr w10, [x21, #PR_TURN]
    cmp w9, w10
    cset w28, eq                        ; its brain had a turn
    ldr x0, [x19, #EN_LEVEL]
    bl pt_list
    mov w24, w0
    ADR x25, Litems
    mov x26, #0                         ; the nearest in reach
    mov x27, #0                         ; and in sight
    MOV64 x9, 0x7ff0000000000000
    fmov d8, x9
    fmov d9, x9
2:  cbz w24, 5f
    sub w24, w24, #1
    ldr x22, [x25], #8
    ldp w9, w10, [x22, #EN_TYPE]
    ADR x11, Lpt
    ldr w11, [x11, #PT_ETITEM]
    cmp w9, w11
    b.ne 2b
    MOV32 w11, (EF2_REMOVED | EF2_REMOTE)
    tst w10, w11
    b.ne 2b
    ldr w9, [x22, #EN_STACK + SK_COUNT]
    cmp w9, #0
    b.le 2b
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    ldp d3, d4, [x22, #EN_POS]
    ldr d5, [x22, #EN_POS + 16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d10, d0, d2
    mov w9, #1024
    scvtf d1, w9
    fcmp d10, d1
    b.pl 2b
    add x23, x22, #EN_STACK
    bl pt_wants
    cbz w0, 2b
    ldr w9, [x22, #EN_PICKUP]
    cbnz w9, 3f
    fcmp d10, d8
    b.pl 3f
    mov x0, x22
    bl pt_reach
    cbz w0, 3f
    mov x26, x22
    fmov d8, d10
3:  cbz w28, 2b
    fcmp d10, d9
    b.pl 2b
    mov x0, x22
    bl pt_sees
    cbz w0, 2b
    mov x27, x22
    fmov d9, d10
    b 2b
5:  cbz w28, 6f
    mov w0, #0
    cbz x27, 51f
    ldr w1, [x27, #EN_STACK]
    INTAG PT_LOVED, w1
51: mov w1, w0
    cmp x27, #0
    cset w0, ne
    fmov d0, d9
    bl pt_seen
6:  mov x22, x26
    cbnz x22, 7f
    cbz w28, 9f
    str wzr, [x21, #PR_HASPOINT]
    cbz x27, 9f
    mov w9, #81                         ; it walks to one within nine blocks
    scvtf d0, w9
    fcmp d9, d0
    b.hi 9f
    ldp x9, x10, [x27, #EN_POS]
    ldr x11, [x27, #EN_POS + 16]
    stp x9, x10, [x21, #PR_POINT]
    str x11, [x21, #PR_POINT + 16]
    mov w9, #1
    str w9, [x21, #PR_HASPOINT]
    b 9f
7:  mov x0, x22                         ; the advancement of whoever threw it, while the stack is whole
    mov x1, x19
    bl _land_picked
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x23, sp
    ldr w24, [x22, #EN_STACK]
    ADR x9, Lpt
    ldr w9, [x9, #PT_NUGGET]
    ldr w10, [x22, #EN_STACK + SK_COUNT]
    cmp w24, w9
    mov w2, #1
    csel w2, w10, w2, eq                ; nuggets whole, the rest one by one
    mov x0, x23
    add x1, x22, #EN_STACK
    bl _item_split
    ldr w9, [x22, #EN_STACK + SK_COUNT]
    cmp w9, #0
    b.gt 71f
    mov x0, x22
    bl _ent_remove
71: INTAG PT_LOVED, w24
    cbz w0, 72f
    bl pt_admire
    b 9f
72: mov x0, x19
    bl _nav_stop
    INTAG PT_FOOD, w24
    cbz w0, 73f
    mov w9, #EAT_TICKS
    str w9, [x21, #PR_ATE]
    mov x0, x23
    bl _item_clear
    b 9f
73: bl pt_keep
9:  LEAVE

; ================================================================ the end of it
; pt_empty(x19, x21): its whole pack falls at its feet
pt_empty:
    ENTER
    add x23, x21, #PR_PACK
    mov w24, #PACK_SLOTS
1:  ldr w9, [x23, #SK_COUNT]
    cmp w9, #0
    b.le 2f
    ldr x0, [x19, #EN_LEVEL]
    mov x1, x23
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    bl _ent_drop
2:  mov x0, x23
    bl _item_clear
    add x23, x23, #SK_SIZE
    subs w24, w24, #1
    b.ne 1b
    LEAVE
; _piglin_death(EN*): Piglin.dropCustomDeathLoot, after what it wears: mobgear.s
FN _piglin_death
    PIG 0, 9f
    bl pt_empty
9:  LEAVE
; _piglin_drops(EN*): before it turns into another: what it admires and its pack: Piglin.finishConversion
FN _piglin_drops
    PIG 0, 9f
    ldr w9, [x19, #OFFHAND + SK_COUNT]
    cmp w9, #0
    b.le 1f
    ldr w9, [x21, #PR_USING]
    ldr w10, [x21, #PR_SEENADM]
    orr w9, w9, w10
    cbz w9, 1f
    ldr x0, [x19, #EN_LEVEL]
    add x1, x19, #OFFHAND
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    bl _ent_drop
    add x0, x19, #OFFHAND
    bl _item_clear
    str wzr, [x21, #PR_USING]
1:  bl pt_empty
9:  LEAVE

; _pigtrade_write(EN*, NW*): Inventory: InventoryCarrier.writeInventoryToTag. Only for a piglin with a mind
FN _pigtrade_write
    ENTER
    mov x20, x1
    bl _piglin_rec
    cbz x0, 9f
    add x21, x0, #PR_PACK
    mov w22, #PACK_SLOTS
    mov w3, #0
    mov x9, x21
1:  ldr w10, [x9, #SK_COUNT]
    cmp w10, #0
    cinc w3, w3, gt
    add x9, x9, #SK_SIZE
    subs w22, w22, #1
    b.ne 1b
    mov w2, #TAG_COMPOUND
    CSTR x1, "Inventory"
    mov x0, x20
    bl _nbtw_list
    mov w22, #PACK_SLOTS
2:  ldr w10, [x21, #SK_COUNT]
    cmp w10, #0
    b.le 3f
    mov x0, x20
    mov x1, #0
    mov x2, x21
    bl _item_nbt_write
3:  add x21, x21, #SK_SIZE
    subs w22, w22, #1
    b.ne 2b
9:  LEAVE

; _pigtrade_read(EN*, const NV* its tag): the same back: SimpleContainer.fromItemList
FN _pigtrade_read
    ENTER 2*NV_SIZE + NI_SIZE + SK_SIZE
    mov x20, x1
    bl _piglin_rec
    mov x21, x0
    cbz x0, 9f
    add x24, x21, #PR_PACK
    mov w25, #PACK_SLOTS
1:  mov x0, x24
    bl _item_clear
    add x24, x24, #SK_SIZE
    subs w25, w25, #1
    b.ne 1b
    mov x0, sp
    mov x1, x20
    CSTR x2, "Inventory"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 9f
    add x0, sp, #2*NV_SIZE
    mov x1, sp
    bl _nbtr_iter
    add x23, sp, #2*NV_SIZE + NI_SIZE
2:  add x0, sp, #2*NV_SIZE
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    cbz w0, 9f
    stp xzr, xzr, [x23]
    stp xzr, xzr, [x23, #16]
    mov x0, x23
    add x1, sp, #NV_SIZE
    bl _item_nbt_read
    cbz w0, 2b
    bl pt_add
    mov x0, x23
    bl _item_clear
    b 2b
9:  LEAVE

.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
.long 0
; without animal_land.s, mobgear.s, loot.s or survive.s: a test
.irp f, _animal_ops_set, _land_picked, _gear_beats, _gear_put, _gear_set_chance, _loot_ctx_init, _loot_run, _sv_seqs
    .globl \f
    .weak_definition \f
\f:
    mov x0, #0
    ret
.endr
.globl _loot_find
.weak_definition _loot_find
_loot_find:
    mov w0, #-1
    ret
.text
