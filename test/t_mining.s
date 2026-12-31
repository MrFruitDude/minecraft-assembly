; mining.s: dig speed, ticks, wear, unbreaking, experience and eyes in water, on the player's own pack.
;   tools/t.sh mining loot item pack nbt rng
; Every block with twelve tools is compared with a Python reading of the same rules (test/t_loot_ref.py --mine).
; Expected values: the tests of crates/horizon-items/src/mining.rs where a case says so; the others are worked out
; by hand from hardness, tool speed and the /30 or /100 rule, or replayed with a second random of the same seed.
.include "test.inc"
.include "parity.inc"
.include "test/stub_level.s"
.include "test/stub_ench.s"
.set MM_SIZE, 32
.set LR_SEED, 0

.zerofill __DATA,__bss,tool,SK_SIZE,4
.zerofill __DATA,__bss,head,SK_SIZE,4
.zerofill __DATA,__bss,vit,VT_SIZE,4
.zerofill __DATA,__bss,r1,32,4
.zerofill __DATA,__bss,r2,32,4

.macro S text                       ; pointer to a string, in a data table
.ifb \text
    .quad 0
.else
    .section __TEXT,__cstring,cstring_literals
Ls\@: .asciz "minecraft:\text"
    .section __DATA,__data
    .quad Ls\@
.endif
.endm
; one dig: tool, block, tool enchantment and level, aqua affinity on the head, haste, conduit, fatigue amplifiers
; (-1 none), MF_ flags, ticks (0 at once, -1 never), 1 if it drops
.macro DIG tool, block, ench, lvl, aqua, haste, conduit, fatigue, flags, ticks, drops
    S "\tool"
    S "\block"
    S "\ench"
    .long \lvl, \aqua, \haste, \conduit, \fatigue, \flags, \ticks, \drops
.endm
.section __DATA,__data
.p2align 3
digs:
    ; mining.rs stone_breaks_in_vanilla_ticks_per_pickaxe_tier
    DIG "", "stone", "", 0, 0, -1, -1, -1, 2, 150, 0
    DIG "stick", "stone", "", 0, 0, -1, -1, -1, 2, 150, 0
    DIG "wooden_pickaxe", "stone", "", 0, 0, -1, -1, -1, 2, 23, 1
    DIG "stone_pickaxe", "stone", "", 0, 0, -1, -1, -1, 2, 12, 1
    DIG "iron_pickaxe", "stone", "", 0, 0, -1, -1, -1, 2, 8, 1
    DIG "diamond_pickaxe", "stone", "", 0, 0, -1, -1, -1, 2, 6, 1
    DIG "netherite_pickaxe", "stone", "", 0, 0, -1, -1, -1, 2, 5, 1
    DIG "golden_pickaxe", "stone", "", 0, 0, -1, -1, -1, 2, 4, 1
    ; mining.rs fist_and_pickaxe_on_stone_through_the_item_table, efficiency, bedrock, swimming
    DIG "", "dirt", "", 0, 0, -1, -1, -1, 2, 15, 1
    DIG "diamond_pickaxe", "dirt", "", 0, 0, -1, -1, -1, 2, 15, 1
    DIG "diamond_pickaxe", "dirt", "efficiency", 5, 0, -1, -1, -1, 2, 15, 1
    DIG "diamond_pickaxe", "stone", "efficiency", 5, 0, -1, -1, -1, 2, 2, 1
    DIG "diamond_pickaxe", "bedrock", "efficiency", 5, 0, 1, -1, -1, 2, -1, 1
    DIG "diamond_pickaxe", "stone", "", 0, 0, -1, -1, -1, 1, 141, 1
    DIG "", "torch", "", 0, 0, -1, -1, -1, 0, 0, 1
    ; mining.rs haste_then_mining_fatigue_round_one_after_the_other
    DIG "diamond_shovel", "gravel", "efficiency", 4, 0, 0, -1, 0, 2, 2, 1
    ; by hand: ticks = hardness * 30 / speed rounded up, * 100 when it does not drop
    DIG "wooden_pickaxe", "diamond_ore", "", 0, 0, -1, -1, -1, 2, 150, 0      ; 3 * 100 / 2
    DIG "stone_pickaxe", "diamond_ore", "", 0, 0, -1, -1, -1, 2, 75, 0       ; 3 * 100 / 4
    DIG "iron_pickaxe", "diamond_ore", "", 0, 0, -1, -1, -1, 2, 15, 1        ; 3 * 30 / 6
    DIG "iron_pickaxe", "obsidian", "", 0, 0, -1, -1, -1, 2, 834, 0          ; 50 * 100 / 6
    DIG "diamond_pickaxe", "obsidian", "", 0, 0, -1, -1, -1, 2, 188, 1       ; 50 * 30 / 8
    DIG "iron_shovel", "dirt", "", 0, 0, -1, -1, -1, 2, 3, 1                 ; 0.5 * 30 / 6
    DIG "iron_axe", "oak_log", "", 0, 0, -1, -1, -1, 2, 10, 1                ; 2 * 30 / 6
    DIG "shears", "oak_leaves", "", 0, 0, -1, -1, -1, 2, 0, 1                ; 0.2 * 30 / 15 < 1
    DIG "shears", "cobweb", "", 0, 0, -1, -1, -1, 2, 8, 1                    ; 4 * 30 / 15
    DIG "iron_sword", "cobweb", "", 0, 0, -1, -1, -1, 2, 8, 1
    DIG "", "cobweb", "", 0, 0, -1, -1, -1, 2, 400, 0                        ; 4 * 100
    ; water and air: fist on dirt * 0.2, aqua affinity I brings it back, then / 5 off the ground
    DIG "", "dirt", "", 0, 0, -1, -1, -1, 3, 75, 1
    DIG "", "dirt", "", 0, 1, -1, -1, -1, 3, 15, 1
    DIG "", "dirt", "", 0, 1, -1, -1, -1, 1, 75, 1
    DIG "", "dirt", "", 0, 1, -1, -1, -1, 2, 15, 1                           ; no effect out of water
    ; haste II on a fist: 15 / 1.4; the stronger of haste and conduit power: 15 / 1.6
    DIG "", "dirt", "", 0, 0, 1, -1, -1, 2, 11, 1
    DIG "", "dirt", "", 0, 0, 0, 2, -1, 2, 10, 1
    DIG "", "dirt", "", 0, 0, 2, 0, -1, 2, 10, 1
    ; mining fatigue III: 0.3^3 = 0.027: 15 / 0.027
    DIG "", "dirt", "", 0, 0, -1, -1, 2, 2, 556, 1
    .quad 0, 0

.p2align 3
; _mine_speed: tool speed, efficiency, haste, fatigue, break speed, submerged, flags, expected bits (mining.rs)
speeds:
    .float 1.0, 26.0, 1.0, 1.0, 1.0, 0.2
    .long 2, 0x3f800000                 ; 1.0
    .float 8.0, 26.0, 1.0, 1.0, 1.0, 0.2
    .long 2, 0x42080000                 ; 34.0
    .float 8.0, 0.0, 1.4, 1.0, 1.0, 0.2
    .long 2, 0x41333333                 ; 8 * 1.4f
    .float 8.0, 0.0, 1.0, 1.0, 0.5, 0.2
    .long 2, 0x40800000                 ; 4.0
    .float 8.0, 0.0, 1.0, 1.0, 1.0, 0.2
    .long 1, 0x3ea3d70a                 ; 8 * 0.2f / 5
    .float 8.0, 0.0, 1.0, 1.0, 1.0, 0.2
    .long 0, 0x3fcccccd                 ; 1.6
    .float 8.0, 17.0, 1.2, 0.3, 1.0, 0.2
    .long 2, 0x41100001                 ; (25 * 1.2f) * 0.3f, rounded twice
speeds_end:

; wear: tool, block, points
.macro WEAR tool, block, n
    S "\tool"
    S "\block"
    .quad \n
.endm
.p2align 3
wears:
    WEAR "diamond_pickaxe", "stone", 1
    WEAR "diamond_pickaxe", "torch", 0
    WEAR "diamond_sword", "stone", 2
    WEAR "stick", "stone", 0
    WEAR "shears", "short_grass", 1
    WEAR "shears", "fire", 0
    WEAR "shears", "stone", 1
    .quad 0, 0, 0

; experience: block, tool enchantment or none, how it is drawn (0 none, 1 uniform, 2 constant, 3 spawner), min, max.
; Ranges: Minecraft's block constructors as crates/horizon-world/src/level/removal.rs reads them from its facts.
.macro XP block, ench, kind, min, max, silk
    S "\block"
    S "\ench"
    .long \kind, \min, \max, \silk
.endm
xps:
    XP "stone", "", 0, 0, 0, 0
    XP "coal_ore", "", 1, 0, 2, 0
    XP "deepslate_diamond_ore", "", 1, 3, 7, 0
    XP "lapis_ore", "", 1, 2, 5, 0
    XP "redstone_ore", "fortune", 1, 1, 5, 0
    XP "nether_gold_ore", "", 1, 0, 1, 0
    XP "sculk", "", 2, 1, 1, 0
    XP "sculk_shrieker", "", 2, 5, 5, 0
    XP "diamond_ore", "silk_touch", 1, 3, 7, 1
    XP "spawner", "", 3, 0, 0, 0
    XP "spawner", "silk_touch", 3, 0, 0, 0
    .quad 0, 0

.p2align 3
minetools:                          ; docs/oracle/loot.md, mine_speed.bin
.irp t, , wooden_pickaxe, stone_pickaxe, iron_pickaxe, diamond_pickaxe, netherite_pickaxe, golden_pickaxe, diamond_axe, diamond_shovel, diamond_hoe, shears, diamond_sword
    S "\t"
.endr

; removal.rs orb_value
orbs: .long 0,1, 1,1, 2,1, 3,3, 6,3, 7,7, 16,7, 17,17, 73,73, 148,73, 149,149, 2476,1237, 2477,2477, 99999,2477, -1,0

; eyes: water state, state above it, eye y, 1 = in water. The cell is y 0.
.macro EYE below, above, y, want
    S "\below"
    S "\above"
    .double \y
    .quad \want
.endm
.p2align 3
eyes:
    EYE "water", "air", 0.5, 1
    EYE "water", "air", 0.888, 1        ; surface at 8/9 = 0.8889
    EYE "water", "air", 0.8889, 0
    EYE "water", "water", 0.99, 1
    EYE "water", "stone", 0.99, 1       ; a capped source fills its cell
    EYE "water[level=4]", "air", 0.444, 1   ; 4/9 = 0.4444
    EYE "water[level=4]", "air", 0.4445, 0
    EYE "water[level=4]", "stone", 0.4445, 0
    EYE "water", "stone", 1.0, 1        ; exactly on the boundary above a capped source
    EYE "water", "air", 1.0, 0
    EYE "stone", "air", 0.5, 0
    EYE "lava", "air", 0.5, 0
    EYE "oak_slab[waterlogged=true]", "air", 0.5, 1
    .quad 0, 0, 0, 0

; Lseed(w0): both randoms start from the same seed
.text
Lseed:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    sxtw x1, w0
    ADR x0, r1
    bl _lr_seed
    ldr x1, [sp, #16]
    sxtw x1, w1
    ADR x0, r2
    bl _lr_seed
    ldp x29, x30, [sp], #32
    ret
; Lspeeds(x0 path): compares a file of the form docs/oracle/loot.md gives mine_speed.bin. SKIP without it.
Lspeeds:
    ENTER 16
    mov x19, x0
    mov x1, sp
    bl _rt_read_file
    cbnz x0, 1f
    CSTR x0, "SKIP fixture:"
    bl _puts
    mov x0, x19
    bl _puts
    b 9f
1:  mov x19, x0
    ldr x20, [sp]
    add x20, x19, x20
    mov x21, #0
    mov w22, #-1
2:  cmp x19, x20
    b.hs 8f
    ldr w9, [x19, #4]
    cmp w9, w22
    b.eq 3f
    mov w22, w9
    ADR x10, minetools
    ldr x1, [x10, w9, uxtw #3]
    ADR x0, tool
    cbz x1, 4f
    mov w2, #1
    mov x3, #0
    bl _mk_stack
    b 3f
4:  bl _item_clear
3:  ADR x0, tool
    ldr w1, [x19]
    bl _mine_tool_speed
    fmov w0, s0
    ldr w1, [x19, #8]
    cmp w0, w1
    cset w0, eq
    CHECK "tool speed of a block", x21
    ADR x0, tool
    ldr w1, [x19]
    bl _mine_harvest                ; mining.rs has_correct_tool_for_drops: no tool needed, or the correct one
    ldr w1, [x19, #12]
    cmp w0, w1
    cset w0, eq
    CHECK "a block drops with this tool", x21
    ldr w9, [x19, #20]              ; 1 + the tool's rule, only in our own file
    cbz w9, 5f
    ADR x0, tool
    ldr w1, [x19]
    bl _mine_correct
    ldr w1, [x19, #20]
    add w0, w0, #1
    cmp w0, w1
    cset w0, eq
    CHECK "correct tool of a block", x21
5:
    ldr w0, [x19]
    ADR x1, tool
    mov x2, #0
    mov x3, #0
    mov w4, #2
    bl _mine_progress
    fmov w0, s0
    ldr w1, [x19, #16]
    cmp w0, w1
    cset w0, eq
    CHECK "progress on a block", x21
    add x19, x19, #24
    add x21, x21, #1
    b 2b
8:  str x21, [sp]
    CSTR x0, "mining: %llu blocks and tools compared"
    bl _printf
    mov w0, #10
    bl _putchar
9:  LEAVE

; Lblockxp(x0 path): the same for loot_xp.bin
Lblockxp:
    ENTER 16
    mov x19, x0
    mov x1, sp
    bl _rt_read_file
    cbnz x0, 1f
    CSTR x0, "SKIP fixture:"
    bl _puts
    mov x0, x19
    bl _puts
    b 9f
1:  mov x19, x0
    ldr x20, [sp]
    add x20, x19, x20
    ADR x0, tool
    bl _item_clear
2:  cmp x19, x20
    b.hs 9f
    ldr w21, [x19]
    mov w0, #7
    bl Lseed
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    mov w9, #BK_SIZE
    umaddl x9, w21, w9, x0
    ldr w0, [x9, #BK_DEFAULT]
    ADR x1, tool
    ADR x2, r1
    bl _mine_xp
    ldr w1, [x19, #16]
    cmp w0, w1
    cset w0, eq
    CHECK "experience of a block", x21
    add x19, x19, #24
    b 2b
9:  LEAVE

; Lsame() -> 1 if both randoms are at the same place
Lsame:
    ADR x0, r1
    ADR x1, r2
    ldr x0, [x0]
    ldr x1, [x1]
    cmp x0, x1
    cset w0, eq
    ret
; Leff(w0 amplifier or -1, x1 name): adds an effect to vit
Leff:
    tbnz w0, #31, 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    mov x0, x1
    bl _eff_find
    ADR x2, vit
    ldr w3, [x2, #VT_NEFF]
    add w4, w3, #1
    str w4, [x2, #VT_NEFF]
    add x2, x2, x3, lsl #4
    str w0, [x2, #VT_EFF + EI_ID]
    ldr w0, [sp, #16]
    str w0, [x2, #VT_EFF + EI_AMP]
    ldp x29, x30, [sp], #32
9:  ret

.globl _main
_main:
    stp x29, x30, [sp, #-96]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    stp x25, x26, [sp, #64]
    stp d8, d9, [sp, #80]
    CSTR x0, "build/pack/26.4.1.pack"
    mov w1, #4
    bl _access
    cbz w0, 1f
    CSTR x0, "SKIP mining: build/pack/26.4.1.pack is missing"
    bl _puts
    b 99f
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    CKCALL _loot_init
    cmp w0, #0
    cset w0, eq
    CHECK "loot_init", x0
    CKCALL _mine_init
    cmp w0, #0
    cset w0, eq
    CHECK "mine_init", x0

    ; whole digs
    ADR x19, digs
    mov x20, #0
10: ldr x21, [x19, #8]
    cbz x21, 19f
    ADR x0, tool
    ldr x1, [x19]
    cbz x1, 11f
    mov w2, #1
    ldr x3, [x19, #16]
    ldr w4, [x19, #24]
    bl _mk_stack
    b 12f
11: bl _item_clear
12: ADR x0, head
    CSTR x1, "minecraft:turtle_helmet"
    mov w2, #1
    CSTR x3, "minecraft:aqua_affinity"
    ldr w4, [x19, #28]
    cmp w4, #0
    csel x3, x3, xzr, ne
    bl _mk_stack
    ADR x0, vit
    mov w1, #0
    mov x2, #VT_SIZE
    bl _memset
    ldr w0, [x19, #32]
    CSTR x1, "minecraft:haste"
    bl Leff
    ldr w0, [x19, #36]
    CSTR x1, "minecraft:conduit_power"
    bl Leff
    ldr w0, [x19, #40]
    CSTR x1, "minecraft:mining_fatigue"
    bl Leff
    mov x0, x21
    bl _st_find
    mov w22, w0
    cmp w0, #0
    cset w0, ge
    CHECK "dig block exists", x20
    mov w0, w22
    ADR x1, tool
    ADR x2, head
    ADR x3, vit
    ldr w4, [x19, #44]
    CKCALL _mine_progress
    fmov s8, s0
    CKCALL _mine_ticks
    ldr w1, [x19, #48]
    cmp w0, w1
    cset w0, eq
    CHECK "ticks", x20
    ADR x0, tool
    mov w1, w22
    CKCALL _mine_harvest
    ldr w1, [x19, #52]
    cmp w0, w1
    cset w0, eq
    CHECK "drops", x20
    cbnz x20, 13f
    ; fist on stone, to the bit: 1 / 1.5 / 100 in f32
    fmov s0, #1.0
    fmov s1, #1.5
    fdiv s0, s0, s1
    mov w1, #100
    scvtf s1, w1
    fdiv s0, s0, s1
    fmov w0, s0
    fmov w1, s8
    cmp w0, w1
    cset w0, eq
    CHECK "fist on stone bits", x20
13: add x19, x19, #56
    add x20, x20, #1
    b 10b
19: cmp x20, #35
    cset w0, eq
    CHECK "number of digs", x20
    ; a NULL tool, helmet and vitals are a bare hand
    CSTR x0, "minecraft:stone"
    bl _st_find
    mov x1, #0
    mov x2, #0
    mov x3, #0
    mov w4, #2
    CKCALL _mine_progress
    bl _mine_ticks
    cmp w0, #150
    cset w0, eq
    CHECK "null tool", x20

    CSTR x0, "python3 -I test/t_loot_ref.py --mine build/t_mining/ref.bin"
    bl _system
    cmp w0, #0
    cset w0, eq
    CHECK "the reference ran", x0
    CSTR x0, "build/t_mining/ref.bin"
    bl Lspeeds
    CSTR x0, "build/fixtures2/mine_speed.bin"
    bl Lspeeds
    CSTR x0, "build/fixtures2/loot_xp.bin"
    bl Lblockxp

    ; the modifiers alone
    ADR x19, speeds
    mov x20, #0
20: ldr s0, [x19]
    add x0, x19, #4
    CKCALL _mine_speed
    fmov w0, s0
    ldr w1, [x19, #28]
    cmp w0, w1
    cset w0, eq
    CHECK "speed bits", x20
    add x19, x19, #32
    add x20, x20, #1
    ADR x0, speeds_end
    cmp x19, x0
    b.lo 20b

    ; wear
    ADR x19, wears
    mov x20, #0
30: ldr x1, [x19]
    cbz x1, 39f
    ADR x0, tool
    mov w2, #1
    mov x3, #0
    bl _mk_stack
    ldr x0, [x19, #8]
    bl _st_find
    mov w1, w0
    ADR x0, tool
    CKCALL _mine_wear
    ldr w1, [x19, #16]
    cmp w0, w1
    cset w0, eq
    CHECK "wear", x20
    add x19, x19, #24
    add x20, x20, #1
    b 30b
39:
    ; unbreaking III on a tool: each point is lost when nextFloat >= 3/4 (one draw per point)
    ADR x0, tool
    CSTR x1, "minecraft:diamond_pickaxe"
    mov w2, #1
    CSTR x3, "minecraft:unbreaking"
    mov w4, #3
    bl _mk_stack
    fmov s8, #0.75
    mov x20, #0
    mov w24, #0
    mov w0, #7                          ; one stream: the first floats of neighbouring Java seeds are alike
    bl Lseed
40: ADR x0, tool
    mov w1, #5
    ADR x2, r1
    CKCALL _mine_unbreak
    mov w21, w0
    add w24, w24, w0
    mov w22, #5
    mov w23, #0
41: ADR x0, r2
    bl _lr_float
    fcmp s0, s8
    cset w0, ge
    add w23, w23, w0
    subs w22, w22, #1
    b.ne 41b
    cmp w21, w23
    cset w0, eq
    CHECK "unbreaking replay", x20
    bl Lsame
    CHECK "unbreaking draws", x20
    add x20, x20, #1
    cmp x20, #4000
    b.lo 40b
    ; 20000 points, a quarter lost: 5000, five sigma = 306
    MOV32 w1, 4694
    sub w0, w24, w1
    cmp w0, #612
    cset w0, ls
    CHECK "unbreaking share", x24
    ; armour III loses 0.6 + 0.4 / 4 = 0.7 of its points (0.3 = 6/20 saved)
    ADR x0, tool
    CSTR x1, "minecraft:diamond_chestplate"
    mov w2, #1
    CSTR x3, "minecraft:unbreaking"
    mov w4, #3
    bl _mk_stack
    mov w0, #99
    bl Lseed
    mov w24, #0
    mov w20, #20000
42: ADR x0, tool
    mov w1, #1
    ADR x2, r1
    bl _mine_unbreak
    add w24, w24, w0
    subs w20, w20, #1
    b.ne 42b
    MOV32 w1, 13676                     ; 14000 +- 5 * 64.8
    sub w0, w24, w1
    cmp w0, #648
    cset w0, ls
    CHECK "armour share", x24
    ; 1000 points at once: floor(300) + gaussian * sqrt(1000 * p * (1-p)), rounded
    mov w20, #0
43: mov w0, w20
    bl Lseed
    ADR x0, tool
    mov w1, #1000
    ADR x2, r1
    bl _mine_unbreak
    mov w21, w0
    ADR x0, r2
    bl _lr_gauss
    MOV64 x1, 0x406a400000000000        ; 210
    fmov d1, x1
    fsqrt d1, d1
    fmul d0, d0, d1
    mov w1, #300
    scvtf d1, w1
    fadd d0, d0, d1
    fmov d1, #0.5
    fadd d0, d0, d1
    fcvtms w0, d0
    mov w1, #1000
    sub w0, w1, w0
    cmp w0, w21
    cset w0, eq
    CHECK "many points", x20
    bl Lsame
    CHECK "many points draws", x20
    add w20, w20, #1
    cmp w20, #50
    b.lo 43b

    ; the whole wear of one block: a new diamond pickaxe breaks after exactly 1561 blocks, creative never
    ADR x0, tool
    CSTR x1, "minecraft:diamond_pickaxe"
    mov w2, #1
    mov x3, #0
    bl _mk_stack
    CSTR x0, "minecraft:stone"
    bl _st_find
    mov w22, w0
    mov w0, #1
    bl Lseed
    ADR x0, tool
    mov w1, w22
    ADR x2, r1
    mov w3, #1
    CKCALL _mine_hurt
    cmp w0, #0
    cset w0, eq
    CHECK "creative wear", x0
    mov w20, #0
44: add w20, w20, #1
    ADR x0, tool
    mov w1, w22
    ADR x2, r1
    mov w3, #0
    CKCALL _mine_hurt
    cmp w0, #1
    b.eq 44b
    MOV32 w1, 1561
    cmp w20, w1
    cset w0, eq
    CHECK "blocks until it breaks", x20
    ADR x0, tool
    bl _item_empty
    CHECK "broken tool is gone", x20
    bl Lsame
    CHECK "no draw without unbreaking", x20

    ; experience, 200 seeds each
    ADR x19, xps
    mov x20, #0
50: ldr x0, [x19]
    cbz x0, 59f
    bl _st_find
    mov w22, w0
    ADR x0, tool
    CSTR x1, "minecraft:diamond_pickaxe"
    mov w2, #1
    ldr x3, [x19, #8]
    mov w4, #1
    bl _mk_stack
    mov w21, #0
51: mov w0, w21
    bl Lseed
    mov w0, w22
    ADR x1, tool
    ADR x2, r1
    CKCALL _mine_xp
    mov w23, w0
    ldp w24, w25, [x19, #16]            ; kind, min
    ldr w26, [x19, #24]                 ; max
    mov w9, #0
    cbz w24, 55f
    cmp w24, #2
    csel w9, w25, w9, eq
    b.eq 54f
    b.hi 53f
    ADR x0, r2
    sub w1, w26, w25
    add w1, w1, #1
    bl _lr_bound
    add w9, w0, w25
    b 54f
53: ADR x0, r2
    mov w1, #15
    bl _lr_bound
    add w26, w0, #15
    ADR x0, r2
    mov w1, #15
    bl _lr_bound
    add w9, w0, w26
54: ldr w0, [x19, #28]                  ; silk touch: drawn, then dropped
    cmp w0, #0
    csel w9, w9, wzr, eq
55: cmp w23, w9
    cset w0, eq
    CHECK "experience", x20
    bl Lsame
    CHECK "experience draws", x20
    add w21, w21, #1
    cmp w21, #200
    b.lo 51b
    add x19, x19, #32
    add x20, x20, #1
    b 50b
59:
    ADR x19, orbs
60: ldp w20, w21, [x19], #8
    tbnz w20, #31, 61f
    mov w0, w20
    CKCALL _xp_orb
    cmp w0, w21
    cset w0, eq
    CHECK "orb size", x20
    b 60b
61:
    ; eyes in water
    ADR x19, eyes
    mov x20, #0
70: ldr x0, [x19]
    cbz x0, 79f
    bl _stub_reset
    ldr x0, [x19]
    bl _st_find
    mov w4, w0
    cmp w0, #0
    cset w0, ge
    mov w21, w4
    CHECK "eye state exists", x20
    ADR x0, _stub_level
    mov w1, #-3
    mov w2, #0
    mov w3, #5
    mov w4, w21
    bl _lvl_set
    ldr x0, [x19, #8]
    bl _st_find
    mov w4, w0
    ADR x0, _stub_level
    mov w1, #-3
    mov w2, #1
    mov w3, #5
    bl _lvl_set
    ADR x0, _stub_level
    fmov d0, #-2.5
    ldr d1, [x19, #16]
    fmov d2, #5.5
    CKCALL _mine_submerged
    ldr w1, [x19, #24]
    cmp w0, w1
    cset w0, eq
    CHECK "eyes in water", x20
    add x19, x19, #32
    add x20, x20, #1
    b 70b
79:
99: CSTR x0, "mining"
    bl _t_done
    ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x23, x24, [sp, #48]
    ldp x25, x26, [sp, #64]
    ldp d8, d9, [sp, #80]
    ldp x29, x30, [sp], #96
    ret
