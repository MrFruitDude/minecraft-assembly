; Mining: dig speed, progress per tick, correct tool, tool wear with unbreaking and experience from blocks.
; Ported from reference/horizon: crates/horizon-items/src/mining.rs, items.rs (mining_speed, correct_for_drops,
; mining_damage), crates/horizon-client-render/src/effects.rs (haste, fatigue), crates/horizon-client/src/game/
; items/hand.rs (what the player contributes), game/blocks/block_breaking.rs (wear) and
; crates/horizon-world/src/level/removal.rs (experience).
;
; Exports
;   _mine_init() -> 0, or -1 without a pack. Looks the ids up; call once after _pack_open.
;   _mine_tool_speed(const SK*, w1 state) -> s0 speed of the tool's rules, 1.0 for a hand
;   _mine_correct(const SK*, w1 state) -> 1 if the tool makes the block drop
;   _mine_harvest(const SK*, w1 state) -> 1 if breaking it with this drops anything (no tool needed, or correct)
;   _mine_mods(MM*, const SK *tool, const SK *head, const VT*, w4 flags MF_*)
;   _mine_speed(s0 tool speed, const MM*) -> s0
;   _mine_rate(s0 hardness, w0 harvest, s1 speed) -> s0 progress per tick
;   _mine_progress(w0 state, const SK *tool, const SK *head, const VT*, w4 flags MF_*) -> s0 progress per tick
;   _mine_ticks(s0 progress) -> w0 ticks until the block breaks, 0 = at once (progress >= 1), -1 = never
;   _mine_submerged(LVL*, d0, d1, d2 eye) -> 1 if the eyes are in water
;   _mine_wear(const SK*, w1 state) -> points the tool loses for this block, before unbreaking
;   _mine_unbreak(const SK*, w1 points, LR*) -> points left after unbreaking
;   _mine_hurt(SK*, w1 state, LR*, w3 creative) -> as _item_hurt: 0 unchanged, 1 damaged, 2 broke
;   _mine_xp(w0 state, const SK *tool, LR*) -> experience to drop, 0 = none
;   _xp_orb(w0 value) -> size of the next orb
; A tool may be NULL or an empty stack: a bare hand.
.include "macros.inc"
.include "parity.inc"

.set MF_SUBMERGED, 1
.set MF_GROUND, 2
; MM: what the player adds to the tool
.set MM_EFF, 0          ; f32 mining_efficiency attribute, 0 without efficiency
.set MM_HASTE, 4        ; f32 factor, 1 without
.set MM_FATIGUE, 8      ; f32 factor, 1 without
.set MM_BREAK, 12       ; f32 block_break_speed attribute, 1 by default
.set MM_SUBMERGED, 16   ; f32 submerged_mining_speed, used when the flag is set
.set MM_FLAGS, 20       ; u32 MF_*
.set MM_SIZE, 32

.zerofill __DATA,__bss,ids,32,3
.set ID_HASTE, 0
.set ID_CONDUIT, 4
.set ID_FATIGUE, 8
.set ID_SHEARS, 12
.set ID_FIRE, 16        ; block tag
.set ID_ARMOR, 20       ; item tag

FN _mine_init
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x19, [sp, #32]              ; [sp, #16] rules, [sp, #24] bytes of a section
    ADR x19, ids
    CSTR x0, "minecraft:haste"
    bl _eff_find
    str w0, [x19, #ID_HASTE]
    CSTR x0, "minecraft:conduit_power"
    bl _eff_find
    str w0, [x19, #ID_CONDUIT]
    CSTR x0, "minecraft:mining_fatigue"
    bl _eff_find
    str w0, [x19, #ID_FATIGUE]
    CSTR x0, "minecraft:shears"
    bl _item_find
    str w0, [x19, #ID_SHEARS]
    mov w0, #0
    CSTR x1, "minecraft:fire"
    bl _tag_find
    str w0, [x19, #ID_FIRE]
    mov w0, #1
    CSTR x1, "minecraft:enchantable/armor"
    bl _tag_find
    str w0, [x19, #ID_ARMOR]
    ; any id missing means there is no usable pack
    ldp w1, w2, [x19]
    ldp w3, w4, [x19, #8]
    ldr w5, [x19, #ID_FIRE]
    orr w1, w1, w2
    orr w1, w1, w3
    orr w1, w1, w4
    orr w1, w1, w5
    orr w1, w1, w0
    asr w19, w1, #31
    ; _pack_open leaves this to us: every tool's rules lie inside SEC_TOOLRULES
    mov w0, #SEC_TOOLRULES
    add x1, sp, #24
    bl _pack_sec
    mov w0, #SEC_TOOLS
    ldr x9, [sp, #24]
    lsr x9, x9, #4                  ; TR_SIZE
    str x9, [sp, #16]
    add x1, sp, #24
    bl _pack_sec
    ldp x9, x10, [sp, #16]
1:  subs x10, x10, #TL_SIZE
    b.lt 2f
    ldp w11, w12, [x0, #TL_RULE0]
    add x0, x0, #TL_SIZE
    add x11, x11, x12
    cmp x11, x9
    b.ls 1b
    mov w19, #-1
2:  mov w0, w19
    ldr x19, [x29, #32]
    ldp x29, x30, [sp], #48
    ret

; _mine_tool(const SK* or NULL) -> not 0 when the item has a tool component: mining with it counts as using it
FN _mine_tool
; Ltool(x0 SK* or NULL) -> x0 TL* or NULL
Ltool:
    cbz x0, 9f
    ldr w1, [x0, #SK_COUNT]
    cmp w1, #0
    b.le 8f
    ldr w0, [x0, #SK_ITEM]
    cbz w0, 8f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _item_rec
    cbz x0, 7f
    ldrh w0, [x0, #IT_TOOL]
    cbz w0, 7f
    str x0, [sp, #-32]!
    mov w0, #SEC_TOOLS
    add x1, sp, #16
    bl _pack_sec
    ldr x1, [sp], #32
    add x0, x0, x1, lsl #4
    b 6f
7:  mov x0, #0
6:  ldp x29, x30, [sp], #16
    ret
8:  mov x0, #0
9:  ret

; Lrule(x0 SK*, w1 state, w2 field: TR_SPEED or TR_DROPS) -> x0 TR* of the first rule that sets the field and
; covers the block, or NULL; x1 TL* or NULL. items.rs mining_speed, correct_for_drops
Lrule:
    ENTER 16
    mov w20, w1
    mov w21, w2
    bl Ltool
    mov x19, x0
    cbz x19, 8f
    mov w0, w20
    bl _st_rec
    ldrh w22, [x0, #ST_BLOCK]
    mov w0, #SEC_TOOLRULES
    mov x1, sp
    bl _pack_sec
    ldp w23, w24, [x19, #TL_RULE0]
    add x23, x0, w23, uxtw #4
1:  cbz w24, 8f
    sub w24, w24, #1
    ldr w0, [x23, w21, uxtw]
    cmp w21, #TR_SPEED
    b.ne 2f
    tbnz w0, #31, 4f                ; negative speed: not set
    b 3f
2:  cbz w0, 4f
3:  ldp w0, w1, [x23]
    cbnz w0, 5f
    cmp w1, w22
    b.eq 7f
    b 4f
5:  sub w0, w0, #1
    mov w1, w22
    bl _tag_has
    cbnz w0, 7f
4:  add x23, x23, #TR_SIZE
    b 1b
7:  mov x0, x23
    b 9f
8:  mov x0, #0
9:  mov x1, x19
    LEAVE

FN _mine_tool_speed
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w2, #TR_SPEED
    bl Lrule
    fmov s0, #1.0
    cbz x0, 1f
    ldr s0, [x0, #TR_SPEED]
    b 2f
1:  cbz x1, 2f
    ldr s0, [x1, #TL_SPEED]
2:  ldp x29, x30, [sp], #16
    ret

FN _mine_correct
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w2, #TR_DROPS
    bl Lrule
    cbz x0, 1f
    ldr w0, [x0, #TR_DROPS]
    cmp w0, #2
    cset w0, eq
1:  ldp x29, x30, [sp], #16
    ret

FN _mine_harvest
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    mov w0, w1
    bl _st_rec
    ldr w2, [x0, #ST_FLAGS]
    mov w0, #1
    tst w2, #SF_NEEDTOOL
    b.eq 1f
    ldp x0, x1, [sp, #16]
    bl _mine_correct
1:  ldp x29, x30, [sp], #32
    ret

; Lamp(x0 VT* or NULL, w1 effect id) -> w0 amplifier, or -1 without the effect. Leaf.
Lamp:
    cbz x0, 8f
    ldr w2, [x0, #VT_NEFF]
    mov w3, #16
    cmp w2, w3
    csel w2, w2, w3, lo
    add x3, x0, #VT_EFF
1:  cbz w2, 8f
    ldp w4, w0, [x3], #EI_SIZE
    sub w2, w2, #1
    cmp w4, w1
    b.ne 1b
    ret
8:  mov w0, #-1
    ret

; Lench(x0 SK* or NULL, x1 cstr) -> level, 0 for no or an empty stack
Lench:
    cbz x0, 1f
    ldr w2, [x0, #SK_COUNT]
    cmp w2, #0
    b.le 1f
    b _item_ench_level
1:  mov w0, #0
    ret

; _mine_mods(MM*, tool, head, VT*, w4 flags). hand.rs, effects.rs haste_mining_factor and mining_fatigue_scale;
; the enchantments' attributes from data/minecraft/enchantment/efficiency.json (level squared + 1) and
; aqua_affinity.json (0.2 * (1 + 4 * level))
FN _mine_mods
    ENTER
    mov x19, x0
    mov x20, x2
    mov x21, x3
    str w4, [x19, #MM_FLAGS]
    fmov s0, #1.0
    str s0, [x19, #MM_BREAK]
    ; efficiency works from the main hand
    mov x0, x1
    CSTR x1, "minecraft:efficiency"
    bl Lench
    mul w1, w0, w0
    add w1, w1, #1
    cmp w0, #0
    csel w1, w1, wzr, gt
    scvtf s0, w1
    str s0, [x19, #MM_EFF]
    ; haste or conduit power, the stronger one: 1 + (amplifier + 1) * 0.2
    ADR x22, ids
    mov x0, x21
    ldr w1, [x22, #ID_HASTE]
    bl Lamp
    mov w23, w0
    mov x0, x21
    ldr w1, [x22, #ID_CONDUIT]
    bl Lamp
    cmp w0, w23
    csel w0, w0, w23, gt
    fmov s0, #1.0
    tbnz w0, #31, 1f
    add w0, w0, #1
    scvtf s1, w0
    MOV32 w1, 0x3e4ccccd            ; 0.2f
    fmov s2, w1
    fmul s1, s1, s2
    fadd s0, s0, s1
1:  str s0, [x19, #MM_HASTE]
    ; mining fatigue: (float) pow(0.3, amplifier + 1)
    mov x0, x21
    ldr w1, [x22, #ID_FATIGUE]
    bl Lamp
    fmov s0, #1.0
    tbnz w0, #31, 2f
    add w0, w0, #1
    scvtf d1, w0
    MOV64 x1, 0x3fd3333333333333    ; 0.3
    fmov d0, x1
    bl _pow
    fcvt s0, d0
2:  str s0, [x19, #MM_FATIGUE]
    ; aqua affinity works from the head
    mov x0, x20
    CSTR x1, "minecraft:aqua_affinity"
    bl Lench
    lsl w0, w0, #2
    add w0, w0, #1
    scvtf d0, w0
    MOV64 x1, 0x3fc999999999999a    ; 0.2
    fmov d1, x1
    fmul d0, d1, d0
    fcvt s0, d0
    str s0, [x19, #MM_SUBMERGED]
    ADR x9, _mine_server            ; a server's values have the enchantments in them
    ldp s0, s1, [x9]
    ldr s2, [x9, #8]
    ldr s3, [x19, #MM_EFF]
    fcmp s0, s0
    fcsel s0, s3, s0, vs
    str s0, [x19, #MM_EFF]
    ldr s3, [x19, #MM_SUBMERGED]
    fcmp s1, s1
    fcsel s1, s3, s1, vs
    str s1, [x19, #MM_SUBMERGED]
    ldr s3, [x19, #MM_BREAK]
    fcmp s2, s2
    fcsel s2, s3, s2, vs
    str s2, [x19, #MM_BREAK]
    LEAVE
; f32[3] mining_efficiency, submerged_mining_speed, block_break_speed as a server says them, NaN: it has not. attrwire.s
.section __DATA,__data
.p2align 2
.globl _mine_server
_mine_server: .long 0x7fc00000, 0x7fc00000, 0x7fc00000
.text
.p2align 2

; mining.rs destroy_speed, in its order of roundings. Leaf.
FN _mine_speed
    fmov s1, #1.0
    ldp s2, s3, [x0, #MM_EFF]
    ldp s4, s5, [x0, #MM_FATIGUE]
    fcmp s0, s1
    b.le 1f
    fadd s0, s0, s2
1:  fmul s0, s0, s3
    fmul s0, s0, s4
    fmul s0, s0, s5
    ldp s2, s3, [x0, #MM_SUBMERGED]
    fmov w1, s3
    tbz w1, #0, 2f
    fmul s0, s0, s2
2:  tbnz w1, #1, 3f
    fmov s2, #5.0
    fdiv s0, s0, s2
3:  ret

; mining.rs destroy_progress. Leaf.
FN _mine_rate
    fmov s2, #-1.0
    fcmp s0, s2
    b.eq 1f
    mov w1, #30
    mov w2, #100
    cmp w0, #0
    csel w1, w1, w2, ne
    scvtf s2, w1
    fdiv s0, s1, s0
    fdiv s0, s0, s2
    ret
1:  movi d0, #0
    ret

FN _mine_progress
    ENTER MM_SIZE
    mov w19, w0
    mov x20, x1
    mov x0, sp
    bl _mine_mods
    mov x0, x20
    mov w1, w19
    bl _mine_tool_speed
    mov x0, sp
    bl _mine_speed
    fmov s8, s0
    mov x0, x20
    mov w1, w19
    bl _mine_harvest
    mov w21, w0
    mov w0, w19
    bl _st_rec
    ldr s0, [x0, #ST_HARD]
    mov w0, w21
    fmov s1, s8
    bl _mine_rate
    LEAVE

; ceil(1 / progress), as mining.rs's own break-time table counts. A client that adds progress up in f32 every tick
; may need one tick more or less through rounding. Leaf.
FN _mine_ticks
    fmov s1, #1.0
    fcmp s0, s1
    b.ge 3f
    fcmp s0, #0.0
    b.le 4f
    b.vs 4f
    fdiv s0, s1, s0
    fcvtps w0, s0
    ret
3:  mov w0, #0
    ret
4:  mov w0, #-1
    ret

; Lin(x19 LVL*, w20 x, w0 y, w22 z, d8 eye y) -> 1 if the water in that cell reaches the eyes
Lin:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x23, x24, [sp, #16]
    mov w23, w0
    mov x0, x19
    mov w1, w20
    mov w2, w23
    mov w3, w22
    bl _lvl_get
    bl _st_rec
    ldrb w1, [x0, #ST_FLUID]
    cmp w1, #1
    b.ne 8f
    ldrb w24, [x0, #ST_FLEVEL]
    mov x0, x19
    mov w1, w20
    add w2, w23, #1
    mov w3, w22
    bl _lvl_get
    bl _st_rec
    fmov d1, #1.0
    ldrb w1, [x0, #ST_FLUID]
    cmp w1, #1
    b.eq 2f
    ldrb w1, [x0, #ST_STURDY]
    cmp w24, #8                     ; a source that does not fall
    b.ne 1f
    tbnz w1, #0, 2f                 ; under a full bottom face
1:  and w24, w24, #0x7f
    scvtf s1, w24
    fmov s2, #9.0
    fdiv s1, s1, s2
    fcvt d1, s1
2:  scvtf d2, w23
    fadd d1, d2, d1
    fcmp d8, d1
    cset w0, ls
    b 9f
8:  mov w0, #0
9:  ldp x23, x24, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; hand.rs mining_eyes_in_water
FN _mine_submerged
    ENTER
    mov x19, x0
    fmov d8, d1
    fcvtms w20, d0
    fcvtms w21, d1
    fcvtms w22, d2
    mov w0, w21
    bl Lin
    cbnz w0, 9f
    ; eyes exactly on a cell boundary also look at the cell below
    scvtf d0, w21
    fcmp d8, d0
    b.ne 8f
    sub w0, w21, #1
    bl Lin
    b 9f
8:  mov w0, #0
9:  LEAVE

; block_breaking.rs mine_block_with_held
FN _mine_wear
    ENTER
    mov x19, x0
    mov w20, w1
    bl Ltool
    cbz x0, 8f
    ldr w21, [x0, #TL_DMGPER]
    cmp w21, #0
    b.le 8f
    mov x0, x19
    bl _item_maxdmg
    cmp w0, #0
    b.le 8f
    mov w0, w20
    bl _st_rec
    ADR x22, ids
    ldr w1, [x19, #SK_ITEM]
    ldr w2, [x22, #ID_SHEARS]
    cmp w1, w2
    b.ne 1f
    ; shears wear on everything but fire
    ldrh w1, [x0, #ST_BLOCK]
    ldr w0, [x22, #ID_FIRE]
    bl _tag_has
    cbnz w0, 8f
    b 2f
1:  ldr s0, [x0, #ST_HARD]
    fcmp s0, #0.0
    b.eq 8f
2:  mov w0, w21
    b 9f
8:  mov w0, #0
9:  LEAVE

; loot.rs apply_value_effect remove_binomial with the chances of data/minecraft/enchantment/unbreaking.json:
; armour (2 + 2(l-1)) / (10 + 5(l-1)), anything else (1 + (l-1)) / (2 + (l-1)). One nextFloat per point.
FN _mine_unbreak
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    cmp w20, #0
    b.le 9f
    CSTR x1, "minecraft:unbreaking"
    bl Lench
    mov w22, w0
    cmp w22, #0
    b.le 9f
    ADR x9, ids
    ldr w0, [x9, #ID_ARMOR]
    ldr w1, [x19, #SK_ITEM]
    bl _tag_has
    sub w1, w22, #1
    scvtf s0, w1
    cbnz w0, 1f
    fmov s1, #1.0
    fmov s2, #2.0
    fadd s8, s1, s0
    fadd s9, s2, s0
    b 2f
1:  fmov s1, #2.0
    fmov s2, #10.0
    fmov s3, #5.0
    fmul s4, s1, s0
    fmul s5, s3, s0
    fadd s8, s1, s4
    fadd s9, s2, s5
2:  fdiv s8, s8, s9                 ; p
    ; many points at once: a normal approximation, one gaussian
    cmp w20, #128
    b.le 4f
    scvtf s0, w20
    fmov s1, #1.0
    fmov s2, #20.0
    fsub s3, s1, s8
    fmul s4, s0, s8
    fmul s5, s0, s3
    fcmp s4, s2
    b.lt 4f
    fcmp s5, s2
    b.lt 4f
    fmul s5, s4, s3                 ; value * p * (1 - p)
    fcvt d9, s4
    frintm d9, d9
    fcvt d10, s5
    fsqrt d10, d10
    mov x0, x21
    bl _lr_gauss
    fmul d0, d0, d10
    fadd d0, d9, d0
    fcvtas w0, d0                   ; Math.round; only a negative tie differs, and that clamps to 0
    cmp w0, #0
    csel w0, w0, wzr, gt
    cmp w0, w20
    csel w0, w0, w20, lt
    sub w20, w20, w0
    b 9f
4:  mov w23, w20
5:  mov x0, x21
    bl _lr_float
    fcmp s0, s8
    cset w0, mi
    sub w20, w20, w0
    subs w23, w23, #1
    b.ne 5b
9:  mov w0, w20
    LEAVE

FN _mine_hurt
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    cbnz w3, 8f                     ; creative players wear nothing out and draw nothing
    bl _mine_wear
    mov w22, w0
    cbz w22, 8f
    mov x0, x19
    bl _item_damageable             ; no roll for an unbreakable item
    cbz w0, 8f
    mov x0, x19
    mov w1, w22
    mov x2, x21
    bl _mine_unbreak
    mov w1, w0
    mov x0, x19
    mov w2, #0
    bl _item_hurt
    b 9f
8:  mov w0, #0
9:  LEAVE

; removal.rs break_experience and spill.rs: the roll happens before silk touch cancels it; a spawner ignores the tool
FN _mine_xp
    ENTER
    mov x20, x1
    mov x21, x2
    bl _st_rec
    ldrh w0, [x0, #ST_BLOCK]
    bl _loot_xp_rule
    cbz x0, 8f
    mov x19, x0
    ldr w9, [x19, #4]
    cbz w9, 1f
    cmp w9, #1
    b.eq 2f
    ; spawner: 15 + two rolls of 15
    mov x0, x21
    mov w1, #15
    bl _lr_bound
    mov w22, w0
    mov x0, x21
    mov w1, #15
    bl _lr_bound
    add w0, w0, w22
    add w0, w0, #15
    b 9f
1:  ldp w2, w1, [x19, #8]
    sub w1, w1, w2
    add w1, w1, #1
    mov x0, x21
    bl _lr_bound
    ldr w2, [x19, #8]
    add w22, w0, w2
    b 3f
2:  ldr w22, [x19, #8]
3:  mov x0, x20
    CSTR x1, "minecraft:silk_touch"
    bl Lench
    cmp w0, #0
    b.gt 8f
    cmp w22, #0
    csel w0, w22, wzr, gt
    b 9f
8:  mov w0, #0
9:  LEAVE

.const
.p2align 1
Lorbs: .short 2477, 1237, 617, 307, 149, 73, 37, 17, 7, 3, 1, 0

; removal.rs orb_value: the largest orb not above the value, 1 for 0. Leaf.
FN _xp_orb
    ADR x1, Lorbs
1:  ldrh w2, [x1], #2
    cbz w2, 2f
    cmp w0, w2
    b.lo 1b
    mov w0, w2
    ret
2:  mov w0, #1
    ret
