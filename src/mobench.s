; Enchantments on what mobs are given: EnchantmentHelper.enchantItemFromProvider with the game's
; enchantment providers. hostile.s calls it through _hostile_enchant when a mob spawns.
; Ported from reference/horizon: crates/horizon-items/src/enchant.rs (enchant_from_provider, vanilla_providers),
; horizon-client/src/mobs/finalize.rs (enchant_by_cost). The providers' values are those of
; data/minecraft/enchantment_provider in the player's jar; the pack does not carry these files.
;
;   _mobench_init() -> 0, or -1 if a tag or enchantment is missing. After _loot_init, _work_init and _hostile_init.
;   _mobench(SK*, LR* random, s0 the difficulty's special multiplier, w2 ME_*)
.include "macros.inc"
.include "parity.inc"

.set TAGS_ENCH, 6               ; registry of enchantment tags in SEC_TAGS, as villager.s
.set MAXPOOL, 64                ; as loot.s takes them

; The providers
.set ME_SPAWN, 0                ; mob_spawn_equipment
.set ME_CROSSBOW, 1             ; pillager_spawn_crossbow
.set ME_WAVE3, 2                ; raid/pillager_post_wave_3
.set ME_WAVE5, 3                ; raid/pillager_post_wave_5
.set ME_AXE, 4                  ; raid/vindicator
.set ME_AXE5, 5                 ; raid/vindicator_post_wave_5
.set ME_ENDERMAN, 6             ; enderman_loot_drop
.set ME_COUNT, 7

.set MINCOST, 5                 ; mob_spawn_equipment: cost 5 to 5 + 17 x special
.set COSTSPAN, 17

.section __TEXT,__cstring,cstring_literals
Ln_pierce: .asciz "minecraft:piercing"
Ln_quick:  .asciz "minecraft:quick_charge"
Ln_sharp:  .asciz "minecraft:sharpness"
Ln_silk:   .asciz "minecraft:silk_touch"
.section __DATA,__const
.p2align 3
; {name, level} of the providers with one enchantment, from ME_CROSSBOW on
Lsingles:
    .quad Ln_pierce, 1, Ln_quick, 1, Ln_quick, 2, Ln_sharp, 1, Ln_sharp, 2, Ln_silk, 1

.zerofill __DATA,__bss,Lpool,4 + MAXPOOL*4,3   ; {u32 n, enchantments}: #on_mob_spawn_equipment in the game's order
.zerofill __DATA,__bss,Lone,ME_COUNT*8,3        ; {u32 enchantment, i32 level} by ME_*; -1 = missing

; _mobench_init() -> 0 or -1
FN _mobench_init
    ENTER
    mov w22, #0                     ; the answer
    ADR x19, Lpool
    str wzr, [x19]
    mov w0, #TAGS_ENCH
    CSTR x1, "minecraft:on_mob_spawn_equipment"
    bl _tag_find
    tbnz w0, #31, 4f
    mov w20, w0
    ; Its members in the game's own order, which decides who a draw picks: SEC_RECDATA's directory {n, n x index},
    ; 0 where ascending is the order
    mov w0, #SEC_RECDATA
    mov x1, #0
    bl _pack_sec
    ldr w9, [x0, #8]
    cbz w9, 1f
    add x9, x0, w9, uxtw #2
    ldr w10, [x9], #4
    cmp w20, w10
    b.hs 1f
    ldr w9, [x9, w20, uxtw #2]
    cbz w9, 1f
    add x21, x0, w9, uxtw #2
    ldr w23, [x21], #4
    b 2f
1:  mov w0, #SEC_TAGS
    mov x1, #0
    bl _pack_sec
    add x9, x0, w20, uxtw #4
    ldp w20, w23, [x9, #TG_FIRST]
    mov w0, #SEC_TAGIDS
    mov x1, #0
    bl _pack_sec
    add x21, x0, w20, uxtw #2
2:  mov w9, #MAXPOOL
    cmp w23, w9
    csel w23, w23, w9, lo
    str w23, [x19], #4
    mov x0, x19
    mov x1, x21
    ubfiz x2, x23, #2, #32
    bl _memcpy
    b 5f
4:  mov w22, #-1

5:  ADR x19, Lone
    add x19, x19, #8
    ADR x20, Lsingles
    mov w21, #ME_COUNT - 1
6:  ldp x0, x23, [x20], #16
    bl _ench_find
    cmp w0, #0
    csinv w22, w22, wzr, ge
    stp w0, w23, [x19], #8
    subs w21, w21, #1
    b.ne 6b
    ADR x9, _hostile_enchant
    ADR x10, _mobench
    str x10, [x9]
    mov w0, w22
    LEAVE

; _mobench(SK*, LR* random, s0 special, w2 ME_*): draws what the provider gives and puts it on the item, each
; enchantment at least at its level. Only ME_SPAWN draws.
FN _mobench
    ENTER MAXPOOL*8
    mov x19, x0
    mov x20, x1
    cmp w2, #ME_COUNT
    b.hs 9f
    cbz w2, 1f
    ADR x9, Lone
    ldr x9, [x9, w2, uxtw #3]
    tbnz w9, #31, 9f
    str x9, [sp]
    mov w2, #1
    b 2f
1:  mov w9, #COSTSPAN
    scvtf s1, w9
    fmul s0, s0, s1
    fcvtzs w1, s0
    add w1, w1, #1                  ; between(5, 5 + span) = 5 + nextInt(span + 1)
    mov x0, x20
    bl _lr_bound
    add w2, w0, #MINCOST
    mov x0, sp
    ldr w1, [x19, #SK_ITEM]
    ADR x3, Lpool
    mov x4, x20
    bl _loot_ench_select_lr
    cbz w0, 9f
    mov w2, w0
2:  mov x0, x19
    mov x1, sp
    bl _work_ench_apply
9:  LEAVE
