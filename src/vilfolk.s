; What villagers are to each other and to the player: gossip and reputation, the prices that follow, food and
; what they carry, handing it over, picking things up, calling iron golems and the birth of a child.
; Ported from reference/horizon/crates/horizon-client/src/gossip.rs, mobs/villager.rs and
; horizon-gameplay/src/villagers.rs. Main thread.
;
; villager.s calls _vf_init, _vf_tick, _vf_free, _vf_nbt_write, _vf_nbt_read and _vil_reputation, and has weak
; stand-ins for them; vilbrain.s calls _vf_meet, _vf_golem, _vf_can_breed, _vf_eat and _vf_birth.
; What a villager carries is TD_INV: its occupied slots in order, TD_INVN of them.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "advance.inc"
.set AI_DEFS_ONLY, 1
.include "../aicore.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.set VILLAGER_DEFS_ONLY, 1
.include "../villager.s"
; loot.s
.set LC_LEVEL, 0
.set LC_POS, 8
.set LC_FLAGS, 72
.set LC_SEQS, 144
.set LC_SIZE, 160
.set LCF_POS, 1

.set TAG_LIST, 9
.set TAG_STRING, 8
.set TAG_COMPOUND, 10
.set NW_SIZE, 32
.set TAG_INTS, 11
.set NV_PTR, 0
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_SIZE, 48
.set NI_SIZE, 32
.set G_DEATHHOOK, 336           ; entity.s
.set G_GRIEF, 324
.set OWNER_PLAYER, 0x7fffffff   ; EN_OWNER of what the player shot
.set P_AGE, EN_DATA0+12         ; passive.s

; GS: what a villager holds against or for somebody. Sorted by uuid, as four signed ints
.set GS_ID, 0                   ; two u64 as in EN_UUID
.set GS_V, 16                   ; i32[5] by GT_*
.set GS_SIZE, 40
.set GT_MAJNEG, 0
.set GT_MINNEG, 1
.set GT_MINPOS, 2
.set GT_MAJPOS, 3
.set GT_TRADE, 4
.set SLOTS_MAX, 8
.set PER_EVENT, 25              ; REPUTATION_CHANGE_PER_EVENT
.set PER_TRADE, 2

.zerofill __DATA,__bss,vf_ready,4,2
.zerofill __DATA,__bss,vf_items,16,3    ; the pack's item records, their count
.zerofill __DATA,__bss,vf_nextdeath,8,3
.zerofill __DATA,__bss,vf_ids,64,2
.set F_VILLAGER, 0
.set F_ITEM, 4
.set F_GOLEM, 8
.set F_WHEAT, 12
.set F_SEEDS, 16
.set F_BEETS, 20
.set F_MEAL, 24
.set F_BREAD, 28
.set F_PICKS, 32
.set F_POWDER, 36               ; block ids
.set F_WATER, 40
.set F_LAVA, 44
.set F_ETLEN, 48
.zerofill __DATA,__bss,vf_badfloor,8192,3 ; u8 by block: a summoned golem does not stand on it
.macro VF w, at
    adrp x17, vf_ids@PAGE
    add x17, x17, vf_ids@PAGEOFF
    ldr \w, [x17, #\at]
.endm

.section __TEXT,__const
.p2align 2
Lweight: .long -5, -1, 1, 5, 1
Lmost:   .long 100, 200, 25, 20, 25
Ldaily:  .long 10, 20, 1, 0, 2
Lretold: .long 10, 20, 5, 20, 20
.section __DATA,__const
.p2align 3
.macro WORDS names:vararg
    .irp n, \names
    .section __TEXT,__cstring,cstring_literals
9:  .asciz "\n"
    .section __DATA,__const
    .quad 9b
    .endr
.endm
Lkinds: WORDS major_negative, minor_negative, minor_positive, major_positive, trading
Lfloors: WORDS minecraft:cobweb, minecraft:cactus, minecraft:glass_pane, minecraft:conduit, minecraft:ice, minecraft:tnt
    WORDS minecraft:glowstone, minecraft:beacon, minecraft:sea_lantern, minecraft:frosted_ice, minecraft:tinted_glass, minecraft:glass
    .quad 0
Lends: WORDS _stained_glass_pane, _stained_glass, leaves
    .quad 0
.text

; ---------------------------------------------------------------- gossip

; gos_find(x0 TD*, x1, x2 uuid) -> x0 GS* or 0, w3 its place, also when it is not there. Leaf: keeps x1, x2
gos_find:
    ldr x9, [x0, #TD_GOS]
    ldr w10, [x0, #TD_GOS+8]
    mov x11, #0x8000000080000000
    eor x12, x1, x11
    eor x13, x2, x11
    mov w3, #0
1:  cmp w3, w10
    b.hs 3f
    ldp x14, x15, [x9]
    eor x14, x14, x11
    eor x15, x15, x11
    cmp x14, x12
    b.hi 3f
    b.lo 2f
    cmp x15, x13
    b.hi 3f
    b.eq 4f
2:  add x9, x9, #GS_SIZE
    add w3, w3, #1
    b 1b
3:  mov x9, #0
4:  mov x0, x9
    ret

; gos_entry(x0 TD*, x1, x2 uuid) -> x0 GS*, made if there is none
gos_entry:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    bl gos_find
    cbnz x0, 9f
    mov w22, w3
    ldp w23, w24, [x19, #TD_GOS+8]
    cmp w23, w24
    b.lo 1f
    lsl w24, w24, #1
    cmp w24, #4
    mov w9, #4
    csel w24, w24, w9, hi
    mov w9, #GS_SIZE
    umull x0, w24, w9
    bl _rt_alloc
    mov x25, x0
    mov w9, #GS_SIZE
    umull x2, w23, w9
    ldr x26, [x19, #TD_GOS]
    cbz x26, 2f
    mov x1, x26
    bl _memcpy
    mov x0, x26
    bl _rt_free
2:  str x25, [x19, #TD_GOS]
    str w24, [x19, #TD_GOS+12]
1:  ldr x9, [x19, #TD_GOS]
    mov w10, #GS_SIZE
    umaddl x25, w22, w10, x9
    sub w9, w23, w22
    umull x2, w9, w10
    mov x1, x25
    add x0, x25, #GS_SIZE
    bl _memmove
    stp x20, x21, [x25]
    stp xzr, xzr, [x25, #GS_V]
    str xzr, [x25, #GS_V+16]
    add w23, w23, #1
    str w23, [x19, #TD_GOS+8]
    mov x0, x25
9:  LEAVE

; gos_tidy(x0 TD*, x1 GS*) -> w0 1: nothing was left of it and it is gone
gos_tidy:
    ldp x9, x10, [x1, #GS_V]
    ldr w11, [x1, #GS_V+16]
    orr x9, x9, x10
    orr x9, x9, x11
    cbz x9, 1f
    mov w0, #0
    ret
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x9, [x0, #TD_GOS]
    ldr w10, [x0, #TD_GOS+8]
    sub w10, w10, #1
    str w10, [x0, #TD_GOS+8]
    mov w11, #GS_SIZE
    umaddl x9, w10, w11, x9         ; the last one
    sub x2, x9, x1
    mov x0, x1
    add x1, x1, #GS_SIZE
    bl _memmove
    mov w0, #1
    ldp x29, x30, [sp], #16
    ret

; gos_add(x0 TD*, x1, x2 uuid, w3 GT_*, w4 amount): GossipContainer.add
gos_add:
    ENTER
    mov x19, x0
    mov w20, w3
    mov w21, w4
    bl gos_entry
    mov x1, x0
    add x9, x0, #GS_V
    ldr w10, [x9, w20, uxtw #2]
    ADR x11, Lmost
    ldr w11, [x11, w20, uxtw #2]
    adds w12, w10, w21              ; nothing yet: the amount itself
    cmp w12, w11
    csel w12, w12, w11, le          ; what it holds never passes the most
    cmp w12, #2
    csel w12, w12, wzr, ge
    str w12, [x9, w20, uxtw #2]
    mov x0, x19
    bl gos_tidy
    LEAVE

; gos_rep(x0 TD*, x1, x2 uuid) -> w0: getReputation. Leaf
gos_rep:
    mov x16, x30
    bl gos_find
    mov x30, x16
    cbz x0, 2f
    add x9, x0, #GS_V
    ADR x10, Lweight
    mov w0, #0
    mov w11, #5
1:  ldr w12, [x9], #4
    ldr w13, [x10], #4
    madd w0, w12, w13, w0
    subs w11, w11, #1
    b.ne 1b
2:  ret

; gos_decay(x0 TD*): a day has passed
gos_decay:
    ENTER
    mov x19, x0
    mov w20, #0
    ADR x22, Ldaily
1:  ldr w9, [x19, #TD_GOS+8]
    cmp w20, w9
    b.hs 9f
    ldr x9, [x19, #TD_GOS]
    mov w10, #GS_SIZE
    umaddl x1, w20, w10, x9
    mov w11, #0
2:  add x9, x1, #GS_V
    ldr w12, [x9, w11, uxtw #2]
    ldr w13, [x22, w11, uxtw #2]
    sub w12, w12, w13
    cmp w12, #2
    csel w12, w12, wzr, ge
    str w12, [x9, w11, uxtw #2]
    add w11, w11, #1
    cmp w11, #5
    b.lo 2b
    mov x0, x19
    bl gos_tidy
    cbnz w0, 1b
    add w20, w20, #1
    b 1b
9:  LEAVE

; gos_pick(x0 TD*, w1 choice or -1) -> x0 GS*, w1 GT_*, w2 its number, for a choice below the total; for -1 w3 the
; total. An entry counts as often as its weight times its value. Leaf
gos_pick:
    ldr x9, [x0, #TD_GOS]
    ldr w10, [x0, #TD_GOS+8]
    ADR x11, Lweight
    mov w2, #0
    mov w3, #0
1:  cbz w10, 9f
    mov w12, #0
2:  add x13, x9, #GS_V
    ldr w14, [x13, w12, uxtw #2]
    cbz w14, 3f
    ldr w15, [x11, w12, uxtw #2]
    mul w14, w14, w15
    cmp w14, #0
    cneg w14, w14, mi
    add w3, w3, w14
    cmp w1, w3
    b.lt 4f
5:  add w2, w2, #1
3:  add w12, w12, #1
    cmp w12, #5
    b.lo 2b
    add x9, x9, #GS_SIZE
    sub w10, w10, #1
    b 1b
4:  tbnz w1, #31, 5b
    mov x0, x9
    mov w1, w12
9:  ret

; gos_hear(x0 TD* who hears, x1 TD* who tells, x2 LR*) -> w0 how much of it: GossipContainer.transferFrom, 10 draws
gos_hear:
    ENTER 48
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, #0                     ; picked
    mov w23, #10
    mov x0, x20
    mov w1, #-1
    bl gos_pick
    mov w24, w3
    cbz w24, 9f
1:  mov x0, x21
    mov w1, w24
    bl _lr_bound
    mov w1, w0
    mov x0, x20
    bl gos_pick
    mov x9, sp                      ; one that was drawn before counts once
    mov w10, #0
2:  cmp w10, w22
    b.hs 3f
    ldr w11, [x9, w10, uxtw #2]
    cmp w11, w2
    b.eq 5f
    add w10, w10, #1
    b 2b
3:  str w2, [x9, w22, uxtw #2]
    add w22, w22, #1
    mov w25, w1
    add x9, x0, #GS_V
    ldr w26, [x9, w25, uxtw #2]
    ADR x9, Lretold
    ldr w9, [x9, w25, uxtw #2]
    sub w26, w26, w9
    cmp w26, #2
    b.lt 5f
    ldp x1, x2, [x0]
    mov x0, x19
    bl gos_entry
    add x9, x0, #GS_V
    ldr w10, [x9, w25, uxtw #2]
    cmp w10, w26
    csel w10, w10, w26, gt
    str w10, [x9, w25, uxtw #2]
5:  subs w23, w23, #1
    b.ne 1b
9:  mov w0, w22
    LEAVE

; player_id() -> x1, x2 the uuid of the player here. Leaf
player_id:
    ADR x9, _passive_player_uuid
    ldp x1, x2, [x9]
    ret

; _vil_reputation(EN*) -> w0 what the player's deeds count for: Villager.getPlayerReputation
FN _vil_reputation
    ldr x0, [x0, #P_TD]
    cbz x0, 1f
    ADR x9, _passive_player_uuid
    ldp x1, x2, [x9]
    b gos_rep
1:  mov w0, #0
    ret

; event(x0 EN*, w1 entity event): what a client shows: 12 hearts, 13 anger, 14 joy
event:
    ADR x9, _passive_event_fn
    ldr x9, [x9]
    cbz x9, 1f
    br x9
1:  ret

; reprice(x0 EN*): Villager.updateSpecialPrices while the player trades with it
reprice:
    ENTER
    mov x19, x0
    ADR x20, _vil_ts
    ldr w9, [x20, #TS_OPEN]
    cbz w9, 9f
    ldr w9, [x20, #TS_FLAGS]
    tbnz w9, #1, 9f                 ; TSF_CLIENT
    ldr w9, [x20, #TS_ENT]
    ldr w10, [x19, #EN_ID]
    cmp w9, w10
    b.ne 9f
    bl _vil_reputation
    str w0, [x20, #TS_REP]
    mov w2, w0
    ldr w3, [x20, #TS_HERO]
    ldr x9, [x19, #P_TD]
    ldr x0, [x9, #TD_LIST+OL_PTR]
    ldr w1, [x9, #TD_LIST+OL_N]
    bl _vil_prices
    ADR x0, _sv_menu
    bl _vil_update
9:  LEAVE

; ---------------------------------------------------------------- food and what it carries

; food(w0 item) -> w0 its villager_food nutrition, 0 = none. Leaf: clobbers x9, x10
food:
    ADR x9, vf_items
    ldp x9, x10, [x9]
    cmp x10, w0, uxtw
    b.ls 1f
    mov w0, w0
    add x9, x9, x0, lsl #6
    ldrb w0, [x9, #IT_VFOOD]
    ret
1:  mov w0, #0
    ret

; food_all(x0 TD*) -> w0 countFoodPointsInInventory. Leaf
food_all:
    mov x16, x30
    ldr w11, [x0, #TD_INVN]
    add x12, x0, #TD_INV
    mov w13, #0
1:  cbz w11, 2f
    ldr w0, [x12, #SK_ITEM]
    bl food
    ldr w14, [x12, #SK_COUNT]
    madd w13, w0, w14, w13
    add x12, x12, #SK_SIZE
    sub w11, w11, #1
    b 1b
2:  mov w0, w13
    ret x16

; count(x0 TD*, w1 item) -> w0. Leaf
count:
    ldr w9, [x0, #TD_INVN]
    add x10, x0, #TD_INV
    mov w0, #0
1:  cbz w9, 2f
    ldp w11, w12, [x10, #SK_ITEM]
    cmp w11, w1
    csel w12, w12, wzr, eq
    add w0, w0, w12
    add x10, x10, #SK_SIZE
    sub w9, w9, #1
    b 1b
2:  ret

; ---- for vilfarm.s: as the ones without _vf_
FN _vf_count
    b count
FN _vf_drop_slot
    b drop_slot
FN _vf_take
    b take
FN _vf_put
    b put

; drop_slot(x0 TD*, w1 slot): it is empty now, those behind it move up
drop_slot:
    ENTER
    mov x19, x0
    add x20, x0, #TD_INV
    mov w1, w1
    add x20, x20, x1, lsl #5
    mov w21, w1
    mov x0, x20
    bl _item_clear
    ldr w22, [x19, #TD_INVN]
    sub w22, w22, #1
    str w22, [x19, #TD_INVN]
1:  cmp w21, w22
    b.hs 9f
    mov x0, x20
    add x1, x20, #SK_SIZE
    bl _item_move
    add x20, x20, #SK_SIZE
    add w21, w21, #1
    b 1b
9:  LEAVE

; room(x0 TD*, x1 const SK*) -> w0 1: some of it fits: SimpleContainer.canAddItem
room:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w21, [x19, #TD_INVN]
    cmp w21, #SLOTS_MAX
    b.lo 8f
    mov x0, x20
    bl _item_max
    mov w22, w0
    add x23, x19, #TD_INV
1:  cbz w21, 7f
    ldr w9, [x23, #SK_COUNT]
    cmp w9, w22
    b.ge 2f
    mov x0, x23
    mov x1, x20
    bl _item_same
    cbnz w0, 8f
2:  add x23, x23, #SK_SIZE
    sub w21, w21, #1
    b 1b
7:  mov w0, #0
    LEAVE
8:  mov w0, #1
    LEAVE

; put(x0 TD*, x1 SK*): SimpleContainer.addItem; what does not fit stays in the stack
put:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, x1
    bl _item_max
    mov w22, w0
    ldr w21, [x19, #TD_INVN]
    add x23, x19, #TD_INV
1:  cbz w21, 3f
    ldr w9, [x20, #SK_COUNT]
    cmp w9, #0
    b.le 9f
    ldr w9, [x23, #SK_COUNT]
    cmp w9, w22
    b.ge 2f
    mov x0, x23
    mov x1, x20
    bl _item_same
    cbz w0, 2f
    ldr w9, [x23, #SK_COUNT]
    ldr w10, [x20, #SK_COUNT]
    sub w11, w22, w9
    cmp w11, w10
    csel w11, w11, w10, lt
    add w9, w9, w11
    sub w10, w10, w11
    str w9, [x23, #SK_COUNT]
    str w10, [x20, #SK_COUNT]
2:  add x23, x23, #SK_SIZE
    sub w21, w21, #1
    b 1b
3:  ldr w9, [x20, #SK_COUNT]        ; x23: the first free slot
    cmp w9, #0
    b.le 9f
    ldr w21, [x19, #TD_INVN]
    cmp w21, #SLOTS_MAX
    b.hs 9f
    add w21, w21, #1
    str w21, [x19, #TD_INVN]
    mov x0, x23
    mov x1, x20
    mov w2, w22
    bl _item_split
    add x23, x23, #SK_SIZE
    b 3b
9:  mov x0, x20
    bl _item_tidy
    LEAVE

; take(x0 TD*, w1 item, w2 n): SimpleContainer.removeItemType
take:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, #0
1:  cbz w21, 9f
    ldr w9, [x19, #TD_INVN]
    cmp w22, w9
    b.hs 9f
    add x23, x19, #TD_INV
    add x23, x23, x22, lsl #5
    ldp w9, w10, [x23, #SK_ITEM]
    cmp w9, w20
    b.ne 2f
    cmp w10, w21
    csel w11, w10, w21, lt
    sub w21, w21, w11
    subs w10, w10, w11
    str w10, [x23, #SK_COUNT]
    b.ne 2f
    mov x0, x19
    mov w1, w22
    bl drop_slot
    b 1b
2:  add w22, w22, #1
    b 1b
9:  LEAVE

; _vf_eat(EN*): Villager.eatAndDigestFood
FN _vf_eat
    ENTER
    bl _vil_data
    mov x19, x0
    mov w22, #0
1:  ldr w9, [x19, #TD_FOOD]
    cmp w9, #12
    b.ge 9f
    ldr w10, [x19, #TD_INVN]
    cmp w22, w10
    b.hs 9f
    add x23, x19, #TD_INV
    add x23, x23, x22, lsl #5
    ldr w0, [x23, #SK_ITEM]
    bl food
    cbz w0, 3f
    ldr w9, [x19, #TD_FOOD]
    ldr w10, [x23, #SK_COUNT]
2:  cbz w10, 4f
    cmp w9, #12
    b.ge 4f
    add w9, w9, w0
    sub w10, w10, #1
    b 2b
4:  str w9, [x19, #TD_FOOD]
    str w10, [x23, #SK_COUNT]
    cbnz w10, 3f
    mov x0, x19
    mov w1, w22
    bl drop_slot
    b 1b
3:  add w22, w22, #1
    b 1b
9:  ldr w9, [x19, #TD_FOOD]
    sub w9, w9, #12
    str w9, [x19, #TD_FOOD]
    LEAVE

; _vf_can_breed(EN*) -> w0 1: Villager.canBreed but for its bed: adult, rested and enough to eat
FN _vf_can_breed
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr w9, [x0, #P_AGE]
    cbnz w9, 1f
    ldr x9, [x0, #P_TD]
    cbz x9, 1f
    bl _vbr_asleep
    cbnz w0, 1f
    ldr x19, [x19, #P_TD]
    mov x0, x19
    bl food_all
    ldr w9, [x19, #TD_FOOD]
    add w0, w0, w9
    cmp w0, #12
    cset w0, ge
    b 2f
1:  mov w0, #0
2:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; is_farmer(x0 EN*) -> flags eq. Leaf: clobbers w9
.macro IS_FARMER x
    ldrb w9, [\x, #P_VAR2]
    cmp w9, #5                      ; villager.s's order of names
.endm
; asked(w1 item) -> flags eq: VillagerProfession.FARMER's requestedItems. Leaf: clobbers w9, x17
asked:
    .irp f, F_WHEAT, F_SEEDS, F_BEETS
    VF w9, \f
    cmp w1, w9
    b.eq 1f
    .endr
    VF w9, F_MEAL
    cmp w1, w9
1:  ret

; half(x0 TD*, w1 0 food 1 wheat 2 what farmers ask for, x2 SK* out, empty) -> w0 1: half of a big stack leaves:
; TradeWithVillager.throwHalfStack
half:
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov w22, #0
1:  ldr w9, [x19, #TD_INVN]
    cmp w22, w9
    b.hs 8f
    add x23, x19, #TD_INV
    add x23, x23, x22, lsl #5
    ldr w0, [x23, #SK_ITEM]
    cmp w20, #1
    b.hi 3f
    b.eq 2f
    bl food
    cbnz w0, 4f
    b 7f
2:  VF w9, F_WHEAT
    cmp w0, w9
    b.eq 4f
    b 7f
3:  mov w1, w0
    bl asked
    b.ne 7f
4:  mov x0, x23
    bl _item_max
    ldr w9, [x23, #SK_COUNT]
    lsr w2, w9, #1
    cmp w9, w0, lsr #1
    b.gt 5f
    subs w2, w9, #24
    b.le 7f
5:  mov x0, x21
    mov x1, x23
    bl _item_split
    ldr w9, [x23, #SK_COUNT]
    cmp w9, #0
    b.gt 6f
    mov x0, x19
    mov w1, w22
    bl drop_slot
6:  mov w0, #1
    LEAVE
7:  add w22, w22, #1
    b 1b
8:  mov w0, #0
    LEAVE

; toss(x0 EN*, x1 SK*, x2 const f64 to[3]): BehaviorUtils.throwItem. The stack is used up
toss:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    MOV32 w9, 0x3e99999a            ; 0.3f
    fmov s8, w9
    fcvt d8, s8
    ldr s1, [x19, #E_EYE]
    fcvt d1, s1
    ldr d2, [x19, #EN_POS+8]
    fadd d1, d2, d1
    fsub d1, d1, d8
    ldr d0, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr x0, [x19, #EN_LEVEL]
    mov x1, x20
    bl _ent_drop
    cbz x0, 9f
    ldp d0, d1, [x21]
    ldr d2, [x21, #16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d3, d0, d0
    fmul d4, d1, d1
    fmul d5, d2, d2
    fadd d3, d3, d4
    fadd d3, d3, d5
    fsqrt d3, d3
    MOV64 x9, 0x3ee4f8b580000000    ; 1e-5f
    fmov d4, x9
    fcmp d3, d4
    b.mi 1f
    fdiv d0, d0, d3
    fdiv d1, d1, d3
    fdiv d2, d2, d3
    fmul d0, d0, d8
    fmul d1, d1, d8
    fmul d2, d2, d8
    b 2f
1:  movi d0, #0
    movi d1, #0
    movi d2, #0
2:  stp d0, d1, [x0, #EN_VEL]
    str d2, [x0, #EN_VEL+16]
9:  mov x0, x20
    bl _item_clear
    LEAVE

; _vf_rocket(EN*, w1 dye 0..15, w2 flight 0..2): CelebrateVillagersSurvivedRaid.getFirework: a burst of one
; colour rises from its eyes. Nobody owns it (creatures/mod.rs villager_firework)
.set RK_SK, 256
.set RK_NW, 288
.set RK_SIZE, 320
FN _vf_rocket
    ENTER RK_SIZE
    mov x19, x0
    mov w21, w2
    ADR x9, _recipe_colours
    add x9, x9, w1, uxtw #4
    ldr w9, [x9, #12]
    sub sp, sp, #16
    stp x21, x9, [sp]
    add x0, sp, #16
    mov x1, #RK_SK
    CSTR x2, "{\"minecraft:fireworks\":{flight_duration:%db,explosions:[{shape:\"burst\",colors:[I;%d]}]}}"
    bl _snprintf
    add sp, sp, #16
    CSTR x0, "minecraft:firework_rocket"
    bl _item_find
    tbnz w0, #31, 9f
    mov w1, w0
    mov w2, #1
    stp xzr, xzr, [sp, #RK_SK]
    stp xzr, xzr, [sp, #RK_SK+16]
    add x0, sp, #RK_SK
    bl _item_set
    add x0, sp, #RK_NW
    bl _nbtw_init
    mov x0, sp
    add x1, sp, #RK_NW
    bl _snbt_compound
    cbz w0, 1f
    mov x0, sp                      ; the text is read: its place holds the NV
    add x9, sp, #RK_NW
    ldp x1, x2, [x9]
    bl _nbtr_root
    cbz w0, 1f
    add x0, sp, #RK_SK
    mov x1, sp
    bl _item_comp_set
1:  add x0, sp, #RK_NW
    bl _nbtw_free
    CSTR x0, "minecraft:firework_rocket"
    bl _ent_find
    tbnz w0, #31, 8f
    mov w1, w0
    ldr x0, [x19, #EN_LEVEL]
    mov w2, #0
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr s3, [x19, #E_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    bl _proj_new
    cbz x0, 8f
    mov x20, x0
    mov w1, w21
    mov w2, #1
    mov w3, #0
    bl _proj_rocket
    mov x0, x20
    add x1, sp, #RK_SK
    mov w2, #0
    bl _proj_set_item
8:  add x0, sp, #RK_SK
    bl _item_clear
9:  LEAVE

; _vf_gift(EN*): GiveGiftToHero.throwGift: what the pack's table for its job gives, thrown at the player
FN _vf_gift
    ENTER LC_SIZE+96
    mov x19, x0
    CSTR x20, "baby"
    ldr w9, [x0, #EN_FLAGS]
    tbnz w9, #7, 1f                 ; EF2_BABY
    CSTR x20, "unemployed"
    bl _vil_profname
    cbz x0, 1f
    add x21, x0, #10                ; behind minecraft:
    mov x0, x21
    CSTR x1, "none"
    bl _strcmp
    cbz w0, 1f
    mov x0, x21
    CSTR x1, "nitwit"
    bl _strcmp
    cmp w0, #0
    csel x20, x20, x21, eq
1:  str x20, [sp, #-16]!
    add x0, sp, #16+LC_SIZE
    mov x1, #96
    CSTR x2, "minecraft:gameplay/hero_of_the_village/%s_gift"
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #LC_SIZE
    bl _loot_find
    tbnz w0, #31, 9f
    mov w22, w0
    mov x0, sp
    bl _loot_ctx_init
    ldr x9, [x19, #EN_LEVEL]
    str x9, [sp, #LC_LEVEL]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    stp d0, d1, [sp, #LC_POS]
    str d2, [sp, #LC_POS+16]
    mov w9, #LCF_POS
    str w9, [sp, #LC_FLAGS]
    ADR x9, _vil_env
    ldr x9, [x9, #VE_SEQS]
    str x9, [sp, #LC_SEQS]
    mov x0, sp
    mov w1, w22
    ADR x2, given
    mov x3, x19
    bl _loot_run
9:  LEAVE
given:                              ; (EN*, const SK*)
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    stp xzr, xzr, [sp, #32]
    stp xzr, xzr, [sp, #48]
    add x0, sp, #32
    bl _item_copy
    mov x0, x19
    add x1, sp, #32
    ADR x2, _ai_player + PV_POS
    bl toss
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #64
    ret

; _vf_meet(EN*, EN* other): TradeWithVillager.tick while they stand together: gossip, food, wares, a golem
FN _vf_meet
    ENTER 32
    mov x19, x0
    mov x20, x1
    bl _vil_data
    mov x21, x0
    mov x0, x20
    bl _vil_data
    mov x22, x0
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    ldr x9, [x19, #EN_LEVEL]
    ldr x23, [x9, #LVL_TIME]
    mov w24, #0                     ; it was time to gossip
    mov w25, #0                     ; and there was something new
    .irp t, x21, x22
    ldr x9, [\t, #TD_GTIME]
    add x10, x9, #1200
    cmp x23, x9
    ccmp x23, x10, #0, ge
    b.lt 1f
    .endr
    mov w24, #1
    mov x0, x21
    mov x1, x22
    add x2, x19, #EN_RNG
    bl gos_hear
    mov w25, w0
    str x23, [x21, #TD_GTIME]
    str x23, [x22, #TD_GTIME]
1:  mov x0, x21
    bl food_all
    cmp w0, #24
    b.lt 3f
    IS_FARMER x19
    b.eq 2f
    mov x0, x22
    bl food_all
    cmp w0, #12
    b.ge 3f
2:  mov w1, #0
    bl 7f
3:  IS_FARMER x19
    b.ne 4f
    mov x0, x21
    VF w1, F_WHEAT
    bl count
    cmp w0, #32
    b.le 5f
    mov w1, #1
    bl 7f
    b 5f
4:  IS_FARMER x20
    b.ne 5f
    mov w1, #2
    bl 7f
5:  cbz w24, 9f
    mov x0, x19
    mov w1, #5
    bl _vf_golem
    cbz w25, 9f
    mov x0, x19
    bl reprice
9:  LEAVE
7:  mov x26, x30
    mov x0, x21
    mov x2, sp
    bl half
    cbz w0, 8f
    mov x0, x19
    mov x1, sp
    add x2, x20, #EN_POS
    bl toss
8:  ret x26

; ---------------------------------------------------------------- things on the ground

; wants(x19 EN*, x20 TD*, x1 const SK*) -> w0 1: Villager.wantsToPickUp
wants:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    ldr w0, [x1, #SK_ITEM]
    bl food
    cbnz w0, 1f
    ldr x9, [sp, #16]
    ldr w1, [x9, #SK_ITEM]
    VF w0, F_PICKS
    bl _tag_has
    cbnz w0, 1f
    IS_FARMER x19
    b.ne 2f
    ldr x9, [sp, #16]
    ldr w1, [x9, #SK_ITEM]
    bl asked
    b.ne 2f
1:  mov x0, x20
    ldr x1, [sp, #16]
    bl room
    b 3f
2:  mov w0, #0
3:  ldp x29, x30, [sp], #32
    ret

; around(x19 EN*, d3 sideways, d4 up and down, x1 f64 out[6]): its box grown. Leaf
around:
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp s5, s6, [x19, #EN_WIDTH]
    fcvt d5, s5
    fcvt d6, s6
    fmov d7, #0.5
    fmul d5, d5, d7
    fadd d5, d5, d3
    fadd d6, d1, d6
    fadd d6, d6, d4
    fsub d16, d0, d5
    fsub d17, d1, d4
    fsub d18, d2, d5
    fadd d0, d0, d5
    fadd d2, d2, d5
    stp d16, d17, [x1]
    stp d18, d0, [x1, #16]
    stp d6, d2, [x1, #32]
    ret

; loose(x0 EN*) -> flags eq: an item that lies there. Leaf: clobbers w9-w11, x17
loose:
    ldp w9, w10, [x0, #EN_TYPE]
    VF w11, F_ITEM
    cmp w9, w11
    b.ne 1f
    MOV32 w11, (EF2_REMOVED|EF2_REMOTE)
    tst w10, w11
1:  ret

; look(x19 EN*, x20 TD*): NearestItemSensor.doTick when it is due: the nearest thing it wants and sees
.set LOOK_CAP, 256
look:
    ENTER 48+LOOK_CAP*8
    mov x0, x19
    bl _vbr_items_due
    cbz w0, 9f
    mov w9, #32
    scvtf d3, w9
    fmov d4, #16.0
    mov x1, sp
    bl around
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    add x2, sp, #48
    mov w3, #LOOK_CAP
    bl _ent_in_box
    mov w21, w0
    add x22, sp, #48
    mov x23, #0
    MOV64 x9, 0x4090000000000000    ; 32 * 32
    fmov d8, x9
1:  cbz w21, 8f
    sub w21, w21, #1
    ldr x24, [x22], #8
    mov x0, x24
    bl loose
    b.ne 1b
    ldp d0, d1, [x24, #EN_POS]
    ldr d2, [x24, #EN_POS+16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d9, d0, d2
    fcmp d9, d8
    b.pl 1b
    add x1, x24, #EN_STACK
    bl wants
    cbz w0, 1b
    mov x0, x19
    mov x1, x24
    bl _ai_sees
    cbz w0, 1b
    fmov d8, d9
    mov x23, x24
    b 1b
8:  mov x0, x19
    mov x1, x23
    bl _vbr_item_is
9:  LEAVE

; grab(x19 EN*, x20 TD*): Mob.aiStep's looting for an InventoryCarrier
.set GRAB_CAP, 32
grab:
    ADR x9, _ent_g
    ldr w9, [x9, #G_GRIEF]
    cbnz w9, 1f
    ret
1:  ENTER 48+GRAB_CAP*8
    fmov d3, #1.0
    movi d4, #0
    mov x1, sp
    bl around
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    add x2, sp, #48
    mov w3, #GRAB_CAP
    bl _ent_in_box
    mov w21, w0
    add x22, sp, #48
2:  cbz w21, 9f
    sub w21, w21, #1
    ldr x24, [x22], #8
    mov x0, x24
    bl loose
    b.ne 2b
    ldr w9, [x24, #EN_PICKUP]
    cmp w9, #0
    b.gt 2b
    add x1, x24, #EN_STACK
    bl wants
    cbz w0, 2b
    mov x0, x20
    add x1, x24, #EN_STACK
    bl put
    ldr w9, [x24, #EN_STACK+SK_COUNT]
    cmp w9, #0
    b.gt 2b
    mov x0, x24
    bl _ent_remove
    b 2b
9:  LEAVE

; ---------------------------------------------------------------- every tick

; _vf_tick(EN*): after its brain
FN _vf_tick
    ENTER
    mov x19, x0
    ADR x9, vf_ready
    ldr w9, [x9]
    cbnz w9, 1f
    bl init
1:  mov x0, x19
    bl _vil_data
    mov x20, x0
    ldr x24, [x19, #EN_LEVEL]
    cbz x24, 9f
    ldr x23, [x24, #LVL_TIME]
    ; Villager.customServerAiStep: the TRADE reputation event
    ldr w9, [x20, #TD_TRADED]
    cbz w9, 2f
    str wzr, [x20, #TD_TRADED]
    bl player_id
    mov x0, x20
    mov w3, #GT_TRADE
    mov w4, #PER_TRADE
    bl gos_add
    mov x0, x19
    mov w1, #14
    bl event
    mov x0, x19
    bl reprice
2:  ; maybeDecayGossip
    ldr x9, [x20, #TD_DECAY]
    cbz x9, 3f
    mov x10, #24000
    add x9, x9, x10
    cmp x23, x9
    b.lt 4f
    mov x0, x20
    bl gos_decay
3:  str x23, [x20, #TD_DECAY]
4:  ; Villager.setLastHurtByMob
    ldr x21, [x19, #EN_AI]
    cbz x21, 7f
    ldr w22, [x21, #AI_HURTBYAGE]
    ldr w9, [x20, #TD_HURTAGE]
    cmp w9, w22
    b.eq 7f
    str w22, [x20, #TD_HURTAGE]
    add x0, x21, #AI_HURTBY
    bl _ai_who
    mov x25, x0
    ldr w9, [x21, #AI_PLAYERHIT]    ; also what the player shot, which may be gone
    add w10, w22, #1
    cmp w9, w10
    b.eq 5f
    cbz x25, 7f
    cmp x25, #1
    b.eq 5f
    ldp x1, x2, [x25, #EN_UUID]
    mov w26, #0
    b 6f
5:  bl player_id
    mov w26, #1
6:  mov x0, x20
    mov w3, #GT_MINNEG
    mov w4, #PER_EVENT
    bl gos_add
    cbz w26, 7f
    mov x0, x19
    mov w1, #13
    bl event
7:  bl look
    bl grab
9:  LEAVE

; death(EN*, w1 damage type, x2 attacker): G_DEATHHOOK: Villager.tellWitnessesThatIWasMurdered
death:
    ENTER
    mov x19, x0
    mov x20, x2
    mov w21, w1
    ldr w9, [x19, #EN_TYPE]
    VF w10, F_VILLAGER
    cmp w9, w10
    b.ne 10f
    bl _vbr_wake
10: ADR x9, vf_nextdeath
    ldr x9, [x9]
    cbz x9, 1f
    mov x0, x19
    mov w1, w21
    mov x2, x20
    blr x9
1:  ldr w9, [x19, #EN_TYPE]
    VF w10, F_VILLAGER
    cmp w9, w10
    b.ne 9f
    cbz x20, 9f
    cmp x20, #1
    b.eq 2f
    ldr x9, [x20, #EN_AI]
    cbz x9, 11f
    mov x0, x19
    mov x1, x20
    bl infect
    LEAVE
11:
    ldr w9, [x20, #EN_OWNER]
    mov w10, #OWNER_PLAYER
    cmp w9, w10
    b.ne 9f
2:  mov x0, x19
    ADR x1, witness
    bl _vbr_witnesses
9:  LEAVE
witness:                            ; (EN*)
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _vil_data
    bl player_id
    mov w3, #GT_MAJNEG
    mov w4, #PER_EVENT
    bl gos_add
    ldr x0, [sp, #16]
    bl reprice
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- zombie villagers (game/mobs/zombie_villagers.rs)
; hostile.s keeps their type, job, level and cure. Their trades, experience, gossip and who cures them are tags in the
; compound that entsave.s keeps beside every entity, so they are saved like everything nobody else writes.
.set HD_FLAGS, 288                  ; hostile.s
.set HDF_DOORS, 8
.set LE_BUSY, 20                    ; entity.s
.set RSN_CONVERSION, 11

; compound(x0 NW*, x1 NV *out): what was written, as a compound without a name
compound:
    ENTER 16
    mov x19, x0
    mov x20, x1
    strb wzr, [sp]
    mov x1, sp
    mov x2, #1
    bl _nbtw_raw
    ldp x9, x10, [x19]              ; NW_BUF, NW_LEN
    add x10, x9, x10
    stp x9, x10, [x20, #NV_PTR]
    mov w9, #TAG_COMPOUND
    str w9, [x20, #NV_TYPE]
    LEAVE
; keep_tags(x0 EN*, x1 const NV *compound, x2 names ending in 0): these tags of it go into the entity's own
keep_tags:
    ENTER NV_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x2
1:  ldr x22, [x21], #8
    cbz x22, 9f
    mov x0, sp
    mov x1, x20
    mov x2, x22
    bl _nbtr_get
    cbz w0, 1b
    mov x0, x19
    mov x1, x22
    mov x2, sp
    bl _entsave_tag
    b 1b
9:  LEAVE
; carry(x0 EN *from, x1 EN *to): ConversionType.convertCommon: how it moves and stands, its effects
carry:
    ldr q0, [x0, #EN_YAW]
    str q0, [x1, #EN_YAW]
    str q0, [x1, #EN_PYAW]
    ldp x9, x10, [x0, #EN_VEL]
    ldr x11, [x0, #EN_VEL+16]
    stp x9, x10, [x1, #EN_VEL]
    str x11, [x1, #EN_VEL+16]
    ldr x9, [x0, #EN_FALL]
    str x9, [x1, #EN_FALL]
    ldr w9, [x0, #EN_FIRE]
    str w9, [x1, #EN_FIRE]
    ldr w9, [x0, #EN_HURTTIME]
    str w9, [x1, #EN_HURTTIME]
    ldr w9, [x0, #EN_FLAGS]
    ldr w10, [x1, #EN_FLAGS]
    mov w11, #EF2_PERSIST | EF2_NOGRAV
    orr w11, w11, #EF2_GROUND
    and w9, w9, w11
    orr w10, w10, w9
    str w10, [x1, #EN_FLAGS]
    ldr w9, [x0, #E_NEFF]
    str w9, [x1, #E_NEFF]
    add x10, x0, #E_EFF
    add x11, x1, #E_EFF
    mov w12, #E_MAXEFF
1:  ldr q0, [x10], #EI_SIZE
    str q0, [x11], #EI_SIZE
    subs w12, w12, #1
    b.ne 1b
    ret
.section __DATA,__const
.p2align 3
.macro NAMES names:vararg
.irp n, \names
    .section __TEXT,__cstring,cstring_literals
99: .asciz "\n"
    .section __DATA,__const
    .quad 99b
.endr
    .quad 0
.endm
Lof_villager: NAMES Offers, Xp, Gossips
Lzombies: NAMES minecraft:zombie, minecraft:husk, minecraft:drowned, minecraft:frostbite, minecraft:zombie_villager, minecraft:zombified_piglin
.text

; seat(x0 EN *old, x1 EN *new in its place): ConversionType.SINGLE: it sits where the old one sat, who rode that rides it, and
; it is on the old one's lead
seat:
    ENTER 16                        ; u32 ids: old, new
    mov x19, x0
    ldr w20, [x0, #EN_ID]
    ldr w21, [x1, #EN_ID]
    stp w20, w21, [sp]
    bl _lead_move
    mov w0, w20
    bl _veh_unlink
    cbz w0, 1f
    mov w1, w21
    bl _veh_link
1:  mov w0, w20
    bl _veh_count
    cbz w0, 2f
    ldr x0, [x19, #EN_LEVEL]
    ADR x1, reseat
    mov x2, sp
    bl _ent_each
2:  LEAVE
reseat:                             ; (EN*, u32[2])
    ENTER
    mov x20, x1
    ldr w21, [x0, #EN_ID]
    mov w0, w21
    bl _veh_of
    ldp w9, w10, [x20]
    cmp w0, w9
    b.ne 9f
    mov w0, w10
    mov w1, w21
    bl _veh_link
9:  LEAVE

; infect(x0 EN *villager, just dead, x1 EN *who killed it): Zombie.killedEntity: always on Hard, half the time on Normal. It
; is gone without dying. Only inside a tick: elsewhere (/damage by a zombie) its record would be freed under the caller
infect:
    ENTER NW_SIZE+2*NV_SIZE         ; NW, NV its compound, NV
    mov x19, x0
    mov x20, x1
    ldr x21, [x0, #EN_LEVEL]
    ldr x9, [x21, #LVL_ENTS]
    ldr w9, [x9, #LE_BUSY]
    cbz w9, 9f
    ADR x22, Lzombies
1:  ldr x0, [x22], #8
    cbz x0, 9f
    bl _ent_find
    ldr w9, [x20, #EN_TYPE]
    cmp w0, w9
    b.ne 1b
    ldr w9, [x21, #LVL_DIFFICULTY]
    cmp w9, #2
    b.lo 9f
    b.hi 2f
    add x0, x20, #EN_RNG
    bl _lr_bool
    cbnz w0, 9f
2:  CSTR x0, "minecraft:zombie_villager"
    bl _ent_find
    tbnz w0, #31, 9f
    mov w1, w0
    mov x0, x21
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _ent_spawn
    cbz x0, 9f
    mov x22, x0
    mov x1, x21
    mov w2, #RSN_CONVERSION
    mov x3, #0
    bl _spawn_finalize_any
    mov x0, x19
    mov x1, x22
    bl carry
    mov x0, x19
    mov x1, x22
    bl _name_copy
    ; its data: _hostile_nbt_read takes what a zombie villager saves
    mov x0, x19
    bl _vil_offers
    mov x0, sp
    bl _nbtw_init
    mov x0, x19
    mov x1, sp
    bl _vil_nbt_write
    mov x0, sp
    CSTR x1, "IsBaby"
    ldr w2, [x19, #EN_FLAGS]
    ubfx x2, x2, #7, #1             ; EF2_BABY
    bl _nbtw_byte
    mov x0, sp
    CSTR x1, "CanBreakDoors"
    ldr w2, [x22, #HD_FLAGS]
    ubfx x2, x2, #3, #1             ; HDF_DOORS
    bl _nbtw_byte
    mov x0, sp
    add x1, sp, #NW_SIZE
    bl compound
    mov x0, x22
    add x1, sp, #NW_SIZE
    bl _hostile_nbt_read
    mov x0, x22
    add x1, sp, #NW_SIZE
    ADR x2, Lof_villager
    bl keep_tags
    mov x0, sp
    bl _nbtw_free
    ; what it holds
    mov w23, #0
3:  add x1, x19, #EN_EQUIP
    add x1, x1, x23, lsl #5         ; SK_SIZE
    ldr w9, [x1, #SK_COUNT]
    cmp w9, #0
    b.le 4f
    add x0, x22, #EN_EQUIP
    add x0, x0, x23, lsl #5
    bl _item_copy
4:  add w23, w23, #1
    cmp w23, #6
    b.ne 3b
    mov x0, x21
    mov w1, #1026
    ldp d0, d1, [x20, #EN_POS]
    ldr d2, [x20, #EN_POS+16]
    fcvtms w2, d0
    fcvtms w3, d1
    fcvtms w4, d2
    mov w5, #0
    bl _lvl_event
    mov x0, x19
    mov x1, x22
    bl seat
    mov x0, x19
    bl _ent_remove
9:  LEAVE

; cure_by(EN *zombie villager): the player gave it the apple: _iu_cure_fn, before the cure begins
cure_by:
    ENTER NW_SIZE+2*NV_SIZE
    mov x19, x0
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, "ConversionPlayer"
    ADR x2, _passive_player_uuid
    bl _entsave_put_uuid
    mov x0, sp
    add x1, sp, #NW_SIZE
    bl compound
    mov x0, x19
    add x1, sp, #NW_SIZE
    ADR x2, Lby
    bl keep_tags
    mov x0, sp
    bl _nbtw_free
    LEAVE
.section __DATA,__const
.p2align 3
Lby: NAMES ConversionPlayer
.text

; cured(EN *zombie villager, EN *the villager in its place, finalized): _iu_cure_fn+8: ZombieVillager.finishConversion
cured:
    ENTER NW_SIZE+3*NV_SIZE         ; NW, NV root, NV its compound, u64[2]
    mov x19, x0
    mov x20, x1
    bl carry
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, "z"
    mov x2, x19
    bl _entsave_put
    mov x0, sp
    add x1, sp, #NW_SIZE
    bl compound
    add x0, sp, #NW_SIZE+NV_SIZE
    add x1, sp, #NW_SIZE
    CSTR x2, "z"
    bl _nbtr_get
    cbz w0, 3f
    mov x0, x20
    add x1, sp, #NW_SIZE+NV_SIZE
    bl _vil_nbt_read
    mov x0, x20
    bl _vil_data
    mov x21, x0
    ldr w9, [x21, #TD_FLAGS]
    orr w9, w9, #TDF_FINAL
    str w9, [x21, #TD_FLAGS]
    ; the player who cured it, when still in this level
    add x0, sp, #NW_SIZE+NV_SIZE
    CSTR x1, "ConversionPlayer"
    add x2, sp, #NW_SIZE+2*NV_SIZE
    bl _entsave_get_uuid
    cbz w0, 3f
    bl player_id
    ldp x9, x10, [sp, #NW_SIZE+2*NV_SIZE]
    cmp x9, x1
    ccmp x10, x2, #0, eq
    b.ne 3f
    ADR x9, _ai_player
    ldr x9, [x9, #PV_LEVEL]
    ldr x10, [x19, #EN_LEVEL]
    cmp x9, x10
    b.ne 3f
    mov x0, x21
    mov w3, #GT_MAJPOS
    mov w4, #20
    bl gos_add
    bl player_id
    mov x0, x21
    mov w3, #GT_MINPOS
    mov w4, #PER_EVENT
    bl gos_add
    mov w0, #TR_CURED_ZOMBIE_VILLAGER
    mov x1, x20
    bl _adv_entity
3:  mov x0, sp
    bl _nbtw_free
    mov x0, x19
    mov x1, x20
    bl seat
    ; Mob.dropPreservedEquipment: what it picked up falls, the rest is gone. What cannot be taken off goes into its pocket,
    ; at the piece's number among the hands or the armour
    mov x0, x20
    bl _vil_data
    mov x21, x0
    mov w22, #0
4:  add x23, x19, #EN_EQUIP
    add x23, x23, x22, lsl #5       ; SK_SIZE
    ldr w9, [x23, #SK_COUNT]
    cmp w9, #0
    b.le 5f
    mov x0, x23
    CSTR x1, "minecraft:binding_curse"
    bl _item_ench_level
    cmp w0, #0
    b.le 41f
    sub w9, w22, #2                 ; feet 0, legs 1, chest 2, head 3
    cmp w22, #2
    csel w9, w22, w9, lo
    ldr w10, [x21, #TD_INVN]
    cmp w9, w10
    csel w9, w9, w10, lo            ; the next free one when it has less
    cinc w10, w10, hs
    str w10, [x21, #TD_INVN]
    add x24, x21, #TD_INV
    add x24, x24, w9, uxtw #4
    add x24, x24, w9, uxtw #4       ; SK_SIZE
    mov x0, x24
    bl _item_clear
    mov x0, x24
    mov x1, x23
    bl _item_copy
    b 5f
41: mov x0, x19
    mov w1, w22
    bl _gear_chance
    fmov s1, #1.0
    fcmp s0, s1
    b.le 5f
    ldr x0, [x19, #EN_LEVEL]
    mov x1, x23
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _ent_drop
5:  add w22, w22, #1
    cmp w22, #6
    b.ne 4b
    LEAVE

; _vf_init(): a world opens: the hooks are new
FN _vf_init
    ADR x9, _iu_cure_fn
    ADR x10, cure_by
    ADR x11, cured
    stp x10, x11, [x9]
    ADR x9, vf_ready
    str wzr, [x9]
    ret
init:
    ENTER 16
    ADR x19, vf_ids
    .macro LOOKUP fn, off, name
    CSTR x0, "minecraft:\name"
    bl \fn
    str w0, [x19, #\off]
    .endm
    LOOKUP _ent_find, F_VILLAGER, "villager"
    LOOKUP _ent_find, F_ITEM, "item"
    LOOKUP _ent_find, F_GOLEM, "iron_golem"
    LOOKUP _item_find, F_WHEAT, "wheat"
    LOOKUP _item_find, F_SEEDS, "wheat_seeds"
    LOOKUP _item_find, F_BEETS, "beetroot_seeds"
    LOOKUP _item_find, F_MEAL, "bone_meal"
    LOOKUP _item_find, F_BREAD, "bread"
    mov w0, #1
    CSTR x1, "minecraft:villager_picks_up"
    bl _tag_find
    str w0, [x19, #F_PICKS]
    mov w0, #SEC_ITEMS
    mov x1, sp
    bl _pack_sec
    ldr x9, [sp]
    lsr x9, x9, #6
    cmp x0, #0
    csel x9, x9, xzr, ne
    ADR x10, vf_items
    stp x0, x9, [x10]
    ; blocks by name
    mov w9, #-1
    str w9, [x19, #F_POWDER]
    stp w9, w9, [x19, #F_WATER]
    mov w0, #SEC_BLOCKS
    mov x1, sp
    bl _pack_sec
    cbz x0, 8f
    mov x20, x0
    ldr x21, [sp]
    add x21, x21, x20
    mov w22, #0
    ADR x26, vf_badfloor
1:  cmp x20, x21
    b.hs 8f
    ldr w0, [x20, #BK_NAME]
    bl _pack_str
    mov x23, x0
    .macro BLOCKID name, off
    mov x0, x23
    CSTR x1, "minecraft:\name"
    bl _strcmp
    cbnz w0, 7f
    str w22, [x19, #\off]
7:
    .endm
    BLOCKID powder_snow, F_POWDER
    BLOCKID water, F_WATER
    BLOCKID lava, F_LAVA
    ADR x24, Lfloors
2:  ldr x1, [x24], #8
    cbz x1, 3f
    mov x0, x23
    bl _strcmp
    cbnz w0, 2b
    b 5f
3:  mov x0, x23
    bl _strlen
    mov x25, x0
    ADR x24, Lends
4:  ldr x1, [x24], #8
    cbz x1, 6f
    str x1, [sp, #8]
    mov x0, x1
    bl _strlen
    subs x9, x25, x0
    b.lo 4b
    add x0, x23, x9
    ldr x1, [sp, #8]
    bl _strcmp
    cbnz w0, 4b
5:  mov w9, #1
    cmp w22, #8192
    b.hs 6f
    strb w9, [x26, w22, uxtw]
6:  add x20, x20, #BK_SIZE
    add w22, w22, #1
    b 1b
8:  ADR x9, _ent_g
    ldr x10, [x9, #G_DEATHHOOK]
    ADR x11, death
    cmp x10, x11
    b.eq 9f
    str x11, [x9, #G_DEATHHOOK]
    ADR x9, vf_nextdeath
    str x10, [x9]
9:  mov w9, #1
    ADR x10, vf_ready
    str w9, [x10]
    LEAVE

; ---------------------------------------------------------------- iron golems

; block(x19 LVL*, w1 x, w2 y, w3 z) -> x0 ST*, w1 its block
block:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    bl _lvl_get
    bl _st_rec
    ldrh w1, [x0, #ST_BLOCK]
    ldp x29, x30, [sp], #16
    ret

; _vf_golem(EN*, w1 how many must agree): Villager.spawnGolemIfNeeded
.set GOL_CAP, 256
FN _vf_golem
    ENTER 48+GOL_CAP*8
    mov x19, x0
    mov w20, w1
    ADR x9, vf_ready
    ldr w9, [x9]
    cbz w9, 9f
    bl _vbr_wants_golem
    cbz w0, 9f
    fmov d3, #10.0
    fmov d4, #10.0
    mov x1, sp
    bl around
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    add x2, sp, #48
    mov w3, #GOL_CAP
    bl _ent_in_box
    ; only villagers stay in the list
    add x21, sp, #48
    mov w22, #0                     ; villagers
    mov w23, #0                     ; of them for it
    mov w24, #0
    mov w25, w0
1:  cmp w24, w25
    b.hs 2f
    ldr x26, [x21, w24, uxtw #3]
    add w24, w24, #1
    ldp w9, w10, [x26, #EN_TYPE]
    VF w11, F_VILLAGER
    cmp w9, w11
    b.ne 1b
    tst w10, #EF2_REMOVED
    b.ne 1b
    str x26, [x21, w22, uxtw #3]
    add w22, w22, #1
    mov x0, x26
    bl _vbr_wants_golem
    add w23, w23, w0
    b 1b
2:  cmp w23, #5
    mov w9, #5
    csel w23, w23, w9, lo
    cmp w23, w20
    b.lt 9f
    mov x0, x19
    bl summon
    cbz w0, 9f
3:  cbz w22, 9f
    sub w22, w22, #1
    ldr x0, [x21, w22, uxtw #3]
    bl _vbr_golem_seen
    b 3b
9:  LEAVE

; summon(x0 EN*) -> w0 1: SpawnUtil.trySpawnMob(IRON_GOLEM, 10 tries, 8 across, 6 up and down, LEGACY_IRON_GOLEM)
summon:
    ENTER 48+16*8
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    fcvtms w20, d0
    fcvtms w21, d1
    fcvtms w22, d2
    ldr x19, [x0, #EN_LEVEL]
    mov x0, x19
    mov x1, #0
    mov w2, #0
    bl _spawn_setup
    mov w28, #10
1:  add x0, x19, #LVL_RNG
    mov w1, #17
    bl _lr_bound
    sub w23, w0, #8
    add w23, w23, w20
    add x0, x19, #LVL_RNG
    mov w1, #17
    bl _lr_bound
    sub w25, w0, #8
    add w25, w25, w22
    add w24, w21, #6
    mov w1, w23
    mov w2, w24
    mov w3, w25
    bl block
    mov w26, #13
2:  mov x27, x0                     ; the block above
    sub w24, w24, #1
    mov w1, w23
    mov w2, w24
    mov w3, w25
    bl block
    ADR x9, vf_badfloor
    cmp w1, #8192
    b.hs 3f
    ldrb w9, [x9, w1, uxtw]
    cbnz w9, 3f
    ldr w9, [x0, #ST_FLAGS]
    tst w9, #SF_LEGACYSOLID
    b.ne 21f
    VF w9, F_POWDER
    cmp w1, w9
    b.ne 3f
21: ldr w9, [x27, #ST_FLAGS]
    tst w9, #SF_AIR
    b.ne 4f
    ldrh w10, [x27, #ST_BLOCK]
    VF w9, F_WATER
    cmp w10, w9
    b.eq 4f
    VF w9, F_LAVA
    cmp w10, w9
    b.eq 4f
3:  subs w26, w26, #1
    b.ne 2b
    b 8f
4:  mov x26, x0                     ; the floor
    add w24, w24, #1
    add x0, x19, #LVL_RNG
    bl _lr_float
    MOV32 w9, 0x43b40000            ; 360
    fmov s1, w9
    fmul s8, s0, s1
    MOV32 w9, 0x43340000            ; 180
    fmov s2, w9
    fcmp s8, s2
    b.lt 41f
    fsub s8, s8, s1
41: scvtf d0, w23
    scvtf d1, w24
    scvtf d2, w25
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    mov x0, x19
    VF w1, F_GOLEM
    bl _ent_spawn
    cbz x0, 9f
    mov x27, x0
    str s8, [x27, #EN_YAW]
    str s8, [x27, #EN_PYAW]
    stp s8, s8, [x27, #EN_HEADYAW]
    stp s8, s8, [x27, #EN_PHEADYAW]
    bl _passive_new
    mov x0, x27
    mov x1, x19
    mov w2, #0
    bl _passive_finalize
    mov x0, x27
    mov x1, x26
    bl fits
    cbnz w0, 6f
    mov x0, x27
    bl _ent_remove
8:  subs w28, w28, #1
    b.ne 1b
9:  mov w0, #0
    LEAVE
6:  mov w0, #1
    LEAVE

; fits(x0 EN* golem, x1 ST* its floor, x19 LVL*, w23, w24, w25 its block) -> w0 1: IronGolem.checkSpawnObstruction
fits:
    ENTER 48+32*8
    mov x20, x0
    ldrb w9, [x1, #ST_STURDY]
    tbz w9, #1, 8f                  ; a full face on top
    VF w0, F_GOLEM
    mov w1, w23
    mov w2, w24
    mov w3, w25
    bl _spawn_empty_ok
    cbnz w0, 1f
    mov w1, w23
    mov w2, w24
    mov w3, w25
    bl block
    VF w9, F_WATER
    cmp w1, w9
    b.ne 8f
1:  mov w21, #1
2:  VF w0, F_GOLEM
    mov w1, w23
    add w2, w24, w21
    mov w3, w25
    bl _spawn_empty_ok
    cbz w0, 8f
    add w21, w21, #1
    cmp w21, #2
    b.ls 2b
    ; nobody in the way. Of the entities one cannot build into only the living count here
    mov x22, x19
    mov x19, x20
    movi d3, #0
    movi d4, #0
    mov x1, sp
    bl around
    mov x0, x22
    mov x1, sp
    add x2, sp, #48
    mov w3, #32
    bl _ent_in_box
    mov w21, w0
    add x22, sp, #48
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    mov x23, x0
3:  cbz w21, 4f
    sub w21, w21, #1
    ldr x9, [x22], #8
    cmp x9, x20
    b.eq 3b
    ldp w10, w11, [x9, #EN_TYPE]
    tst w11, #EF2_REMOVED
    b.ne 3b
    mov w12, #ET_SIZE
    umaddl x10, w10, w12, x23
    ldr s0, [x10, #ET_HEALTH]
    fcmp s0, #0.0
    b.le 3b
    b 8f
4:  ADR x9, _ai_player              ; the player, 0.6 by 1.8
    ldp d0, d1, [x9, #PV_POS]
    ldr d2, [x9, #PV_POS+16]
    MOV32 w10, 0x3e99999a
    fmov s3, w10
    fcvt d3, s3
    MOV32 w10, 0x3fe66666
    fmov s4, w10
    fcvt d4, s4
    ldp d16, d17, [sp]
    ldp d18, d19, [sp, #16]
    ldp d20, d21, [sp, #32]
    fsub d5, d0, d3
    fcmp d5, d19
    b.ge 7f
    fadd d5, d0, d3
    fcmp d5, d16
    b.le 7f
    fcmp d1, d20
    b.ge 7f
    fadd d5, d1, d4
    fcmp d5, d17
    b.le 7f
    fsub d5, d2, d3
    fcmp d5, d21
    b.ge 7f
    fadd d5, d2, d3
    fcmp d5, d18
    b.gt 8f
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; ---------------------------------------------------------------- children

; _vf_birth(EN* parent, EN* partner, x2 const i32 bed[3] or 0, w3 type of villager): VillagerMakeLove.tryToGiveBirth
; after the parent's own half. -> x0 the child or 0
FN _vf_birth
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    mov x0, x20
    bl _vf_eat
    cbnz x21, 1f
    mov x0, x20
    mov w1, #13
    bl event
    mov x0, x19
    mov w1, #13
    bl event
    b 8f
1:  mov x0, x20
    mov w1, #6000
    bl _passive_set_age
    ldr x0, [x19, #EN_LEVEL]
    ldr w1, [x19, #EN_TYPE]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _ent_spawn
    cbz x0, 8f
    mov x23, x0
    bl _passive_new
    str xzr, [x23, #EN_YAW]
    str xzr, [x23, #EN_PYAW]
    str xzr, [x23, #EN_HEADYAW]
    str xzr, [x23, #EN_PHEADYAW]
    mov x0, x23
    mov w1, #-24000
    bl _passive_set_age
    strb w22, [x23, #P_VAR]
    strb wzr, [x23, #P_VAR2]
    mov w9, #1
    strb w9, [x23, #P_COLOR]
    mov x0, x23
    bl _vil_data                    ; VillagerDataFinalized is set in a new one
    mov x0, x23
    mov x1, x21
    bl _vbr_own_bed
    mov x0, x23
    mov w1, #12
    bl event
    mov x0, x23
    LEAVE
8:  mov x0, #0
    LEAVE

; ---------------------------------------------------------------- saving

; _vf_free(TD*)
FN _vf_free
    ENTER
    mov x19, x0
    ldr x0, [x19, #TD_GOS]
    bl _rt_free
    stp xzr, xzr, [x19, #TD_GOS]
1:  ldr w1, [x19, #TD_INVN]
    cbz w1, 2f
    sub w1, w1, #1
    mov x0, x19
    bl drop_slot
    b 1b
2:  LEAVE

.macro PUT fn, key                  ; x2 = value
    mov x0, x20
    CSTR x1, "\key"
    bl \fn
.endm
; _vf_nbt_write(EN*, NW*)
FN _vf_nbt_write
    ENTER 16
    mov x19, x0
    mov x20, x1
    bl _vil_data
    mov x21, x0
    ldr w2, [x21, #TD_FOOD]
    mov w9, #127
    cmp w2, w9
    csel w2, w2, w9, lt
    cmn w2, #128
    mov w9, #-128
    csel w2, w2, w9, gt
    PUT _nbtw_byte, "FoodLevel"
    ldr x2, [x21, #TD_DECAY]
    PUT _nbtw_long, "LastGossipDecay"
    mov w2, #1                      ; every villager picks things up
    PUT _nbtw_byte, "CanPickUpLoot"
    ; Gossips
    mov w22, #0
    ldr x23, [x21, #TD_GOS]
    ldr w24, [x21, #TD_GOS+8]
    mov w9, #GS_SIZE
    umaddl x24, w24, w9, x23
    mov x9, x23
1:  cmp x9, x24
    b.hs 2f
    mov w10, #0
11: add x11, x9, #GS_V
    ldr w11, [x11, w10, uxtw #2]
    cmp w11, #0
    cinc w22, w22, ne
    add w10, w10, #1
    cmp w10, #5
    b.lo 11b
    add x9, x9, #GS_SIZE
    b 1b
2:  mov w2, #TAG_COMPOUND
    mov w3, w22
    PUT _nbtw_list, "Gossips"
3:  cmp x23, x24
    b.hs 5f
    mov w25, #0
4:  add x9, x23, #GS_V
    ldr w26, [x9, w25, uxtw #2]
    cbz w26, 41f
    mov x0, x20
    mov x1, #0
    bl _nbtw_begin
    ldp x9, x10, [x23]
    ror x9, x9, #32                 ; native ints, the high half first
    ror x10, x10, #32
    stp x9, x10, [sp]
    mov x2, sp
    mov w3, #4
    PUT _nbtw_ints, "Target"
    ADR x9, Lkinds
    ldr x2, [x9, w25, uxtw #3]
    PUT _nbtw_string, "Type"
    mov w2, w26
    PUT _nbtw_int, "Value"
    mov x0, x20
    bl _nbtw_end
41: add w25, w25, #1
    cmp w25, #5
    b.lo 4b
    add x23, x23, #GS_SIZE
    b 3b
5:  mov w2, #TAG_COMPOUND
    ldr w3, [x21, #TD_INVN]
    PUT _nbtw_list, "Inventory"
    ldr w22, [x21, #TD_INVN]
    add x23, x21, #TD_INV
6:  cbz w22, 9f
    mov x0, x20
    mov x1, #0
    mov x2, x23
    bl _item_nbt_write
    add x23, x23, #SK_SIZE
    sub w22, w22, #1
    b 6b
9:  LEAVE

; num(x20 compound, x1 key, sp room at x2 NV*) -> x0 an integer of any kind, else 0
num:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x2, [sp, #16]
    mov x0, x2
    mov x2, x1
    mov x1, x20
    bl _nbtr_get
    sub w9, w0, #1
    cmp w9, #4
    ldr x0, [sp, #16]
    b.hs 1f
    bl _nbtr_int
    b 2f
1:  mov x0, #0
2:  ldp x29, x30, [sp], #32
    ret

; _vf_nbt_read(EN*, const NV *compound)
FN _vf_nbt_read
    ENTER 4*NV_SIZE+NI_SIZE+SK_SIZE
    ; [sp] NV, [sp,#48] NV an element, [sp,#96] NV, [sp,#192] NI, [sp,#224] SK
    mov x19, x0
    mov x20, x1
    bl _vil_data
    mov x21, x0
    bl _vf_free
    str wzr, [x21, #TD_HURTAGE]
    str xzr, [x21, #TD_GTIME]
    CSTR x1, "FoodLevel"
    mov x2, sp
    bl num
    sxtb w0, w0
    str w0, [x21, #TD_FOOD]
    CSTR x1, "LastGossipDecay"
    mov x2, sp
    bl num
    str x0, [x21, #TD_DECAY]
    mov x0, sp
    mov x1, x20
    CSTR x2, "Gossips"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 5f
    add x0, sp, #192
    mov x1, sp
    bl _nbtr_iter
1:  add x0, sp, #192
    add x1, sp, #48
    bl _nbtr_next
    cbz w0, 5f
    cmp w0, #TAG_COMPOUND
    b.ne 1b
    add x0, sp, #96
    add x1, sp, #48
    CSTR x2, "Target"
    bl _nbtr_get
    cmp w0, #TAG_INTS
    b.ne 1b
    ldr w9, [sp, #96+NV_COUNT]
    cmp w9, #4
    b.ne 1b
    ldr x9, [sp, #96+NV_PTR]
    ldp x22, x23, [x9]
    rev x22, x22
    rev x23, x23
    add x0, sp, #96
    add x1, sp, #48
    CSTR x2, "Type"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 1b
    ADR x24, Lkinds
    mov w25, #0
2:  add x0, sp, #96
    ldr x1, [x24, w25, uxtw #3]
    bl _nbtr_is
    cbnz w0, 3f
    add w25, w25, #1
    cmp w25, #5
    b.lo 2b
    b 1b
3:  add x0, sp, #96
    add x1, sp, #48
    CSTR x2, "Value"
    bl _nbtr_get
    cmp w0, #3                      ; an int
    b.ne 1b
    add x0, sp, #96
    bl _nbtr_int
    mov w26, w0
    cmp w26, #0
    b.le 1b
    mov x0, x21
    mov x1, x22
    mov x2, x23
    bl gos_entry
    add x9, x0, #GS_V
    str w26, [x9, w25, uxtw #2]
    b 1b
5:  mov x0, sp
    mov x1, x20
    CSTR x2, "Inventory"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 9f
    add x0, sp, #192
    mov x1, sp
    bl _nbtr_iter
6:  add x0, sp, #192
    add x1, sp, #48
    bl _nbtr_next
    cbz w0, 9f
    add x22, sp, #224
    stp xzr, xzr, [x22]
    stp xzr, xzr, [x22, #16]
    mov x0, x22
    add x1, sp, #48
    bl _item_nbt_read
    cbz w0, 6b
    mov x0, x21
    mov x1, x22
    bl put
    mov x0, x22
    bl _item_clear
    b 6b
9:  LEAVE

.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                         ; the linker takes the first label of a section as a strong one
.globl _lead_move
.weak_definition _lead_move
_lead_move:                         ; lead.s: (EN *from, EN *to), before from is removed
    ret
.text
