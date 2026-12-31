; What a farmer does to blocks: ripe crops, sowing, bone meal, bread and the composter.
; Ported from reference/horizon/crates/horizon-client/src/mobs/villager_brain.rs (HarvestFarmland, UseBonemeal),
; horizon-gameplay/src/villagers.rs and game/blocks/composter.rs. Main thread.
;
; vilbrain.s decides when and where, and calls in here; villager.s has weak stand-ins. The blocks change through
; blockplace.s and blocktick.s as when a player does it. Needs vilfolk.s for what a villager carries.
.include "blk.inc"                      ; first: it has names of its own for some constants
.set AI_DEFS_ONLY, 1
.include "../aicore.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.set VILLAGER_DEFS_ONLY, 1
.include "../villager.s"

.set IT_COMPOST, 56                     ; u8 percent, as blkgame.s
.set BREAD_MOST, 36                     ; with more it bakes none
.set SEEDS_KEPT, 10
.set SEEDS_ONCE, 20

.zerofill __DATA,__bss,vm_ids,32,2
.set V_READY, 0
.set V_SEEDS, 4                         ; the two it composts
.set V_BEETS, 8
.set V_WHEAT, 12
.set V_BREAD, 16
.set V_MEAL, 20
.set V_SOWN, 24                         ; tag of what it sows
.set V_PLANT, 28                        ; sound
.macro VM w, at
    adrp x17, vm_ids@PAGE
    add x17, x17, vm_ids@PAGEOFF
    ldr \w, [x17, #\at]
.endm
; the villager x20, its level in the block context, the place x19
.macro ATBLOCK
    mov x20, x0
    ldr x0, [x20, #EN_LEVEL]
    ADR x28, _bx
    str x0, [x28, #BX_LVL]
    PK x19, w1, w2, w3
.endm
.text
names:
    VM w9, V_READY
    cbnz w9, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    ADR x19, vm_ids
    .macro ITEMID at, name
    CSTR x0, "minecraft:\name"
    bl _item_find
    str w0, [x19, #\at]
    .endm
    ITEMID V_SEEDS, wheat_seeds
    ITEMID V_BEETS, beetroot_seeds
    ITEMID V_WHEAT, wheat
    ITEMID V_BREAD, bread
    ITEMID V_MEAL, bone_meal
    mov w0, #1
    CSTR x1, "minecraft:villager_plantable_seeds"
    bl _tag_find
    str w0, [x19, #V_SOWN]
    CSTR x0, "minecraft:item.crop.plant"
    bl _snd_find
    str w0, [x19, #V_PLANT]
    mov w9, #1
    str w9, [x19, #V_READY]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
1:  ret

; plot(x0 P) -> w0 0 nothing for a farmer, 1 a growing crop, 2 a ripe one, 3 bare farmland below
plot:
    ENTER
    mov x19, x0
    GET x19
    mov w20, w0
    BSF w20, SF_AIR, 2f
    BNISA w20, Crop, 8f
    mov w21, #3
    BISA w20, Beetroot, 1f
    mov w21, #2                         ; of its getMaxAge: its block never gets there
    BISA w20, TorchflowerCrop, 1f
    mov w21, #7
1:  GP w20, age
    cmp w0, w21
    cset w0, ge
    add w0, w0, #1
    LEAVE
2:  NBI x0, x19, DD
    bl _bx_get
    mov w20, w0
    BNISA w20, Farmland, 8f
    mov w0, #3
    LEAVE
8:  mov w0, #0
    LEAVE

; _vm_plot(EN*, w1 x, w2 y, w3 z) -> as plot
FN _vm_plot
    ENTER
    ATBLOCK
    mov x0, x19
    bl plot
    LEAVE

; _vm_harvest(EN*, w1 x, w2 y, w3 z) -> w0 what was there, as plot: a ripe crop is broken, bare farmland sown
FN _vm_harvest
    ENTER
    ATBLOCK
    bl names
    mov x0, x19
    bl plot
    mov w21, w0
    cmp w21, #2
    b.ne 1f
    mov x0, x19
    mov w1, #1
    bl _bx_destroy
    b 9f
1:  cmp w21, #3
    b.ne 9f
    mov x0, x20
    bl _vil_data
    mov x22, x0
    mov w23, #0
2:  ldr w9, [x22, #TD_INVN]
    cmp w23, w9
    b.hs 9f
    add x24, x22, #TD_INV
    add x24, x24, x23, lsl #5           ; SK_SIZE
    ldr w1, [x24, #SK_ITEM]
    VM w0, V_SOWN
    bl _tag_has
    cbz w0, 3f
    ldr w0, [x24, #SK_ITEM]
    bl _item_rec
    ldrh w25, [x0, #IT_BLOCK]
    cbnz w25, 4f
3:  add w23, w23, #1
    b 2b
4:  sub w25, w25, #1
    ldr w9, [x24, #SK_COUNT]
    subs w9, w9, #1
    str w9, [x24, #SK_COUNT]
    b.ne 5f
    mov x0, x22
    mov w1, w23
    bl _vf_drop_slot
5:  ldr x9, [x28, #BX_BK]
    add x9, x9, x25, lsl #6             ; BK_SIZE
    ldr w1, [x9, #BK_DEFAULT]
    mov x0, x19
    mov w2, #3
    bl _bx_set
    UNP x19
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov s3, #1.0
    fmov s4, #1.0
    VM w1, V_PLANT
    tbnz w1, #31, 9f
    ldr x0, [x28, #BX_LVL]
    bl _lvl_sound
9:  mov w0, w21
    LEAVE

; _vm_meal(EN*) -> w0 how much bone meal it carries, w1 the item
FN _vm_meal
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _vil_data
    str x0, [sp, #-16]!
    bl names
    ldr x0, [sp], #16
    VM w1, V_MEAL
    bl _vf_count
    VM w1, V_MEAL
    ldp x29, x30, [sp], #16
    ret

; _vm_feed(EN*, w1 x, w2 y, w3 z) -> w0 1: its bone meal went on the crop there
FN _vm_feed
    ENTER
    mov x20, x0
    mov w21, w1
    mov w22, w2
    mov w23, w3
    bl _vm_meal
    cbz w0, 9f
    ldr x0, [x20, #EN_LEVEL]
    mov w1, w21
    mov w2, w22
    mov w3, w23
    mov w4, #-1
    bl _blk_bonemeal
    cbz w0, 9f
    mov x0, x20
    bl _vil_data
    VM w1, V_MEAL
    mov w2, #1
    bl _vf_take
    mov w0, #1
9:  LEAVE

; _vm_compost(EN*, w1 x, w2 y, w3 z): WorkAtComposter.useWorkstation: bread from its wheat, then seeds into the composter
FN _vm_compost
    ENTER SK_SIZE
    ATBLOCK
    GET x19
    mov w21, w0
    BNISA w21, Composter, 99f
    bl names
    mov x0, x20
    bl _vil_data
    mov x22, x0
    ; makeBread
    VM w1, V_BREAD
    bl _vf_count
    cmp w0, #BREAD_MOST
    b.gt 1f
    mov x0, x22
    VM w1, V_WHEAT
    bl _vf_count
    mov w9, #3
    udiv w23, w0, w9
    cmp w23, w9
    csel w23, w23, w9, lo
    cbz w23, 1f
    mov x0, x22
    VM w1, V_WHEAT
    add w2, w23, w23, lsl #1
    bl _vf_take
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    VM w9, V_BREAD
    stp w9, w23, [sp, #SK_ITEM]
    mov x0, x22
    mov x1, sp
    bl _vf_put
    ldr w9, [sp, #SK_COUNT]
    cmp w9, #0
    b.le 1f
    ldp d0, d1, [x20, #EN_POS]          ; no room: at its feet
    ldr d2, [x20, #EN_POS+16]
    fmov d3, #0.5
    fadd d1, d1, d3
    ldr x0, [x20, #EN_LEVEL]
    str x0, [x28, #BX_LVL]
    mov x1, sp
    bl _ent_drop
    mov x0, sp
    bl _item_clear
1:  ; compostItems
    GP w21, level
    mov w23, w0
    cmp w23, #8
    b.ne 2f
    mov x0, x19
    VM w1, V_MEAL
    mov w2, #1
    mov w3, #-1
    bl _bx_pop
    mov w0, #0
    bl level
    mov x0, x19
    CSTR x1, "minecraft:block.composter.empty"
    bl sound
    mov w23, #0
2:  mov w24, w23                        ; the level now; w23 before
    mov w25, #SEEDS_ONCE                ; how many still
    mov w26, #0                         ; seen of each, in halves: beetroot seeds high
    ldr w27, [x22, #TD_INVN]
3:  cbz w27, 8f
    cmp w25, #0
    b.le 8f
    sub w27, w27, #1
    add x9, x22, #TD_INV
    add x9, x9, x27, lsl #5
    ldp w10, w11, [x9, #SK_ITEM]
    mov w12, #0
    VM w13, V_SEEDS
    cmp w10, w13
    b.eq 4f
    mov w12, #16
    VM w13, V_BEETS
    cmp w10, w13
    b.ne 3b
4:  lsl w13, w11, w12
    add w26, w26, w13
    lsr w13, w26, w12
    and w13, w13, #0xffff
    sub w13, w13, #SEEDS_KEPT
    cmp w13, w25
    csel w13, w13, w25, lt
    cmp w13, w11
    csel w13, w13, w11, lt
    cmp w13, #0
    b.le 3b
    sub w25, w25, w13
    str w10, [sp]
5:  str w13, [sp, #4]
    cmp w24, #7                         ; it takes nothing until it is ready
    b.hs 8f
    ldr w0, [sp]
    bl layers
    mov w9, w0
    mov x0, x22
    str w9, [sp, #8]
    mov w1, w27
    bl less
    ldr w9, [sp, #8]
    cbz w9, 6f
    add w0, w24, w9
    mov w9, #7
    cmp w0, w9
    csel w0, w0, w9, lt
    mov w24, w0
    bl level
    cmp w24, #7
    b.ne 6f
    mov x0, x19
    bl _bx_get
    mov w1, w0
    mov x0, x19
    mov w2, #20
    bl _bx_ltick
    b 8f
6:  ldr w13, [sp, #4]
    subs w13, w13, #1
    b.ne 5b
    b 3b
8:  mov x0, x19
    mov w1, #1500
    cmp w24, w23
    cset w2, ne
    bl _bx_levent
99: LEAVE

; level(w0): the composter at x19 gets it
level:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x20, x21, [sp, #16]
    mov w21, w0
    GET x19
    mov w20, w0
    SP w20, level, w21
    mov x0, x19
    mov w1, w20
    bl _bx_set3
    ldp x20, x21, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; sound(x0 P, x1 name): with volume and pitch 1, in the middle of the block
sound:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x0, x1
    bl _snd_find
    tbnz w0, #31, 1f
    mov w1, w0
    ldr x0, [sp, #16]
    fmov s0, #1.0
    fmov s1, #1.0
    bl _bx_sound
1:  ldp x29, x30, [sp], #32
    ret
; layers(w0 item, w24 level) -> w0 1: it adds one. The pack's chance; an empty composter always takes the first
layers:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _item_rec
    ldrb w9, [x0, #IT_COMPOST]
    mov w0, #1
    cbz w24, 1f
    str w9, [sp, #-16]!
    ldr x0, [x28, #BX_LVL]
    add x0, x0, #LVL_RNG
    bl _lr_double
    ldr w9, [sp], #16
    ucvtf d1, w9
    mov w10, #100
    ucvtf d2, w10
    fdiv d1, d1, d2
    fcmp d0, d1
    cset w0, mi
1:  ldp x29, x30, [sp], #16
    ret
; less(x0 TD*, w1 slot): one of it is gone
less:
    add x9, x0, #TD_INV
    add x9, x9, w1, uxtw #4
    add x9, x9, w1, uxtw #4
    ldr w10, [x9, #SK_COUNT]
    subs w10, w10, #1
    str w10, [x9, #SK_COUNT]
    b.eq 1f
    ret
1:  b _vf_drop_slot
