; Spears with every module as the game links it, on a flat world, with an entry of its own instead of main.s:
;   sh test/spear_run.sh OBJECTS
; What is expected: the table from Horizon's source and the push from test/spear_use_ref.py; damage by hand, base + floor(blocks per
; second * multiplier), as Horizon's own test has it (5 blocks a second with an iron spear: 4 more). Nothing Horizon recorded is
; compared here. Needs the pack made from an installed game, else SKIP.
.include "test.inc"
.include "parity.inc"
.set LAND_DEFS_ONLY, 1
.include "../animal_land.s"
.include "structure.inc"
.set R, 4                               ; chunks around the middle
.set AT_ATTACK, 2                       ; _vit_attr
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,layer,16,2
.zerofill __DATA,__bss,near9,72,3
.zerofill __DATA,__bss,nw,NW_SIZE,3
.zerofill __DATA,__bss,t_ids,40,2
.set T_PIG, 0
.set T_ZOMBIE, 4
.set T_PIGLIN, 8
.set T_STONE, 12
.set T_DRAGON, 16
.set T_CRYSTAL, 20
.set T_WIND, 24
.set T_BREEZEWIND, 28
.set T_FIREBALL, 32
.set T_ARROW, 36
.section __TEXT,__const
layers: .asciz "minecraft:bedrock"
        .asciz "minecraft:dirt"
        .asciz "minecraft:dirt"
        .asciz "minecraft:grass_block"
.p2align 3
.include "spear_ref.inc"
.section __DATA,__const
.p2align 3
kinds:  .quad Kwood, Kstone, Kcopper, Kiron, Kgold, Kdiamond, Knether
.section __TEXT,__cstring,cstring_literals
Kwood:    .asciz "minecraft:wooden_spear"
Kstone:   .asciz "minecraft:stone_spear"
Kcopper:  .asciz "minecraft:copper_spear"
Kiron:    .asciz "minecraft:iron_spear"
Kgold:    .asciz "minecraft:golden_spear"
Kdiamond: .asciz "minecraft:diamond_spear"
Knether:  .asciz "minecraft:netherite_spear"
.text
.macro EQ name, a, b, idx=0
    cmp \a, \b
    cset x0, eq
    CHECK "\name", \idx
.endm
.macro IS cond, name, idx=0
    cset x0, \cond
    CHECK "\name", \idx
.endm
; HEALTH name, EN*, whole number
.macro HEALTH name, e, n
    ldr s0, [\e, #EN_HEALTH]
    fcvtzs w9, s0
    scvtf s1, w9
    fcmp s0, s1
    ccmp w9, #\n, #0, eq
    IS eq, "\name", x9
.endm
.macro GIVE item, comps
    CSTR x1, "\item"
    CSTR x2, "\comps"
    ADR x0, _sv_inv
    bl give
.endm
; PIG reg, how far ahead: hanging at the height of the eyes, without a mind of its own
; BESIDE name, a, b: a's middle is within two blocks of b's
.macro BESIDE name, a, b
    ldp d0, d1, [\a, #EN_POS]
    ldr d2, [\a, #EN_POS+16]
    ldp d3, d4, [\b, #EN_POS]
    ldr d5, [\b, #EN_POS+16]
    fabd d0, d0, d3
    fabd d1, d1, d4
    fabd d2, d2, d5
    fadd d0, d0, d1
    fadd d0, d0, d2
    fmov d1, #2.0
    fcmp d0, d1
    IS ls, "\name"
.endm

.macro PIG r, bits
    LFD d2, \bits
    bl pig
    mov \r, x0
.endm
; RUN speed bits: the player's last move, blocks a second straight ahead
.macro PACE bits
    LFD d0, \bits
    bl pace
.endm
.macro USED n
    mov w0, #\n
    bl used
.endm
.set V4_5, 0x4012000000000000
.set V5, 0x4014000000000000
.set V5_2, 0x4014cccccccccccd
.set V10_9, 0x4025cccccccccccd
.set V11_1, 0x4026333333333333
.set V0_9, 0x3feccccccccccccd
.set D1_3, 0x3ff4cccccccccccd
.set D1_7, 0x3ffb333333333333
.set D2, 0x4000000000000000
.set D3, 0x4008000000000000
.set D3_5, 0x400c000000000000
.set D4_5, 0x4012000000000000
.set D5_2, 0x4014cccccccccccd
.set D5_4, 0x401599999999999a

; land(): a flat world, grass at -61
land:
    ENTER
    mov w19, #-R
1:  mov w20, #-R
2:  mov w0, w19
    mov w1, w20
    bl _world_remove
    bl _chunk_free
    mov w0, w19
    mov w1, w20
    bl _chunk_new
    mov x21, x0
    mov w9, #CS_LIT
    str w9, [x21, #CH_STATE]
    bl _world_insert
    mov w22, #0
3:  mov w23, #0
4:  ADR x0, _lvl_main
    and w9, w23, #15
    add w1, w9, w19, lsl #4
    sub w2, w22, #64
    lsr w9, w23, #4
    add w3, w9, w20, lsl #4
    ADR x9, layer
    ldr w4, [x9, w22, uxtw #2]
    bl _lvl_put
    add w23, w23, #1
    cmp w23, #256
    b.lo 4b
    add w22, w22, #1
    cmp w22, #4
    b.lo 3b
    mov w9, #BIOME_PLAINS
    dup v0.16b, w9
    add x10, x21, #CH_BIOME
    mov w11, #16
5:  str q0, [x10], #16
    subs w11, w11, #1
    b.ne 5b
    add w20, w20, #1
    cmp w20, #R
    b.le 2b
    add w19, w19, #1
    cmp w19, #R
    b.le 1b
    LEAVE
; light(): every chunk but the outermost
light:
    ENTER
    mov w19, #-R+1
1:  mov w20, #-R+1
2:  ADR x21, near9
    mov w22, #0
3:  mov w9, #3
    udiv w10, w22, w9
    msub w11, w10, w9, w22
    add w0, w19, w11
    sub w0, w0, #1
    add w1, w20, w10
    sub w1, w1, #1
    bl _world_get_chunk
    str x0, [x21, w22, uxtw #3]
    add w22, w22, #1
    cmp w22, #9
    b.lo 3b
    mov x0, x21
    bl _light_chunk
    add w20, w20, #1
    cmp w20, #R
    b.lt 2b
    add w19, w19, #1
    cmp w19, #R
    b.lt 1b
    LEAVE

; give(SK*, cstr item, cstr components or "")
give:
    ENTER 64
    mov x19, x0
    mov x20, x1
    mov x21, x2
    bl _item_clear
    mov x0, x20
    bl _item_find
    mov w1, w0
    mov w2, #1
    mov x0, x19
    bl _item_set
    ldrb w9, [x21]
    cbz w9, 9f
    ADR x0, nw
    bl _nbtw_init
    mov x0, x21
    ADR x1, nw
    bl _snbt_comps
    CHECK "test components", #0
    ADR x9, nw
    ldp x1, x2, [x9]
    mov x0, sp
    bl _nbtr_root
    CHECK "test compound", #0
    mov x0, x19
    mov x1, sp
    bl _item_comp_set
    ADR x0, nw
    bl _nbtw_free
9:  LEAVE

; clear(): nobody else is there; the player stands at 8.5 -60 8.5 and looks along z, full and rested
clear:
    ENTER
    ADR x0, _lvl_main
    bl _ent_clear
    bl _veh_reset
    bl _iu_cancel
    ADR x19, pl
    LFD d0, 0x4021000000000000
    LFD d1, 0xc04e000000000000
    stp d0, d1, [x19, #PL_POS]
    str d0, [x19, #PL_POS+16]
    stp d0, d1, [x19, #PL_PREV]
    str d0, [x19, #PL_PREV+16]
    stp xzr, xzr, [x19, #PL_VEL]
    str xzr, [x19, #PL_VEL+16]
    stp wzr, wzr, [x19, #PL_YAW]
    mov w9, #PF_GROUND
    stp w9, wzr, [x19, #PL_FLAGS]
    str wzr, [x19, #PL_MODE]
    MOV32 w10, 0x3fcf5c29               ; 1.62
    stp w10, w10, [x19, #PL_EYE]
    ADR x9, _sv_vit
    fmov s0, #20.0
    str s0, [x9, #VT_HEALTH]
    mov w10, #20
    str w10, [x9, #VT_FOOD]
    str wzr, [x9, #VT_INVUL]
    str wzr, [x9, #VT_FIRE]
    ADR x9, _lvl_main                   ; no contact is left over
    ldr x10, [x9, #LVL_TIME]
    add x10, x10, #1000
    str x10, [x9, #LVL_TIME]
    bl _al_player
    LEAVE
; pig(d2 how far ahead) -> x0
pig:
    ENTER
    LFD d0, 0x4021000000000000
    fadd d2, d0, d2
    LFD d1, 0xc04d666666666666          ; -58.8
    ADR x0, _lvl_main
    ADR x9, t_ids
    ldr w1, [x9, #T_PIG]
    bl _ent_spawn
    mov x19, x0
    bl still
    mov x0, x19
    LEAVE
; still(EN*): NoAI, and it has not moved
still:
    ldr w9, [x0, #E_PF]
    orr w9, w9, #PF_NOAI
    str w9, [x0, #E_PF]
    ldp q0, q1, [x0, #EN_POS]
    str q0, [x0, #EN_PREV]
    str d1, [x0, #EN_PREV+16]
    stp xzr, xzr, [x0, #EN_VEL]
    str xzr, [x0, #EN_VEL+16]
    ret
; pace(d0 blocks a second)
pace:
    ADR x9, pl
    fmov d1, #20.0
    fdiv d0, d0, d1
    ldr d1, [x9, #PL_POS+16]
    fsub d1, d1, d0
    str d1, [x9, #PL_PREV+16]
    ret
; used(w0 ticks): the item's turn in the tick in which it has been in use for so long
used:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _sv_vit
    MOV32 w10, 72000
    sub w10, w10, w0
    str w10, [x9, #VT_USETICKS]
    bl _iu_tick
    ldp x29, x30, [sp], #16
    ret
; later(w0 ticks)
later:
    ADR x9, _lvl_main
    ldr x10, [x9, #LVL_TIME]
    add x10, x10, w0, sxtw
    str x10, [x9, #LVL_TIME]
    ret
; heal(EN*): as if nothing had hit it
heal:
    fmov s0, #10.0
    str s0, [x0, #EN_HEALTH]
    str wzr, [x0, #EN_INVUL]
    ret
begin:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, #0
    mov x1, #0
    bl _iu_start
    EQ "a spear comes down", w0, #2
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- the kinds
Tkinds:
    ENTER
    ADR x20, R_kinds
    mov w21, #0
1:  ADR x9, kinds
    ldr x1, [x9, w21, uxtw #3]
    CSTR x2, ""
    ADR x0, _sv_inv
    bl give
    ADR x0, _sv_inv
    bl _spear_of
    cmp x0, #0
    mov x22, x0
    IS ne, "a spear", x21
    cbz x22, 3f
    mov w23, #0
2:  ldr w9, [x22, w23, uxtw #2]
    ldr w10, [x20, w23, uxtw #2]
    lsl w11, w21, #4
    orr w11, w11, w23
    EQ "its numbers", w9, w10, x11
    add w23, w23, #1
    cmp w23, #8
    b.lo 2b
3:  add x20, x20, #32
    add w21, w21, #1
    cmp w21, #7
    b.lo 1b
    GIVE "minecraft:trident", ""
    ADR x0, _sv_inv
    bl _spear_of
    EQ "a trident is none", x0, #0
    bl _iu_spear
    EQ "nor for the left button", w0, #0
    bl _iu_jab
    EQ "which goes on", w0, #0
    ADR x20, R_looks
    mov w21, #0
    sub sp, sp, #32
4:  mov x0, sp
    ADR x1, dir
    add x2, x1, #24
    fmov d0, #0.75
    ldp s1, s2, [x20], #8
    bl _spear_impulse
    mov w22, #0
5:  ldr x9, [sp, w22, uxtw #3]
    ldr x10, [x20], #8
    lsl w11, w21, #4
    orr w11, w11, w22
    EQ "a push turned by the look", x9, x10, x11
    add w22, w22, #1
    cmp w22, #3
    b.lo 5b
    add w21, w21, #1
    cmp w21, #R_looks_N
    b.lo 4b
    LEAVE
.section __TEXT,__const
.p2align 3
dir: .double 0.25, -0.5, 1.0, 1.0, 0.5, 2.0
.text

; ---------------------------------------------------------------- the player's charge
Tcharge:
    ENTER
    bl clear
    GIVE "minecraft:iron_spear", ""
    PIG x19, D3
    PACE V5
    bl begin
    USED 11
    HEALTH "not before its delay", x19, 10
    USED 12
    HEALTH "1 + 4", x19, 5
    ldr d0, [x19, #EN_VEL+16]
    fcmp d0, #0.0
    IS eq, "5 a second do not push"
    mov x0, x19
    bl heal
    mov w0, #9
    bl later
    USED 21
    HEALTH "not the same one within ten ticks", x19, 10
    mov w0, #1
    bl later
    USED 22
    HEALTH "but then", x19, 5
    ; too slow
    bl clear
    PIG x19, D3
    bl begin
    PACE V4_5
    USED 30
    HEALTH "4.5 a second are too slow", x19, 10
    PACE V5
    mov w0, #1
    bl later
    USED 31
    HEALTH "and were no contact", x19, 5
    ; how long: 12 + 225
    bl clear
    PIG x19, D3
    PACE V5
    bl begin
    USED 238
    HEALTH "after its time", x19, 10
    USED 237
    HEALTH "in its last tick", x19, 5
    ; it pushes
    bl clear
    PIG x19, D3
    PACE V5_2
    ADR x9, pl
    fmov d0, #1.0
    str d0, [x9, #PL_VEL]
    mov w10, #(PF_GROUND | PF_SPRINT)
    str w10, [x9, #PL_FLAGS]
    bl begin
    USED 20
    HEALTH "5.2 a second", x19, 5
    ldr d0, [x19, #EN_VEL+16]
    fcmp d0, #0.0
    IS gt, "push it away"
    ADR x9, pl
    ldr d0, [x9, #PL_VEL]
    LFD d1, 0x3fe3333333333333
    fcmp d0, d1
    IS eq, "and slow the player down"
    ADR x9, pl
    ldr w10, [x9, #PL_FLAGS]
    tst w10, #PF_SPRINT
    IS eq, "who sprints no more"
    ; it throws off
    bl clear
    PIG x19, D3
    LFD d2, 0x4049000000000000          ; 50, out of the way
    bl pig
    mov x20, x0
    ldr w0, [x20, #EN_ID]
    ldr w1, [x19, #EN_ID]
    bl _veh_link
    PACE V10_9
    bl begin
    USED 20
    ldr w0, [x19, #EN_ID]
    bl _veh_of
    cmp w0, #0
    IS ne, "10.9 a second leave it on what it rides"
    mov x0, x19
    bl heal
    mov w0, #10
    bl later
    mov x0, x20                         ; its speed is what carries it
    bl still
    PACE V11_1
    USED 63
    ldr w0, [x19, #EN_ID]
    bl _veh_of
    cmp w0, #0
    IS ne, "nor 11.1 after 50 ticks"
    mov x0, x19
    bl heal
    mov w0, #10
    bl later
    USED 62
    ldr w0, [x19, #EN_ID]
    bl _veh_of
    EQ "11.1 do not", w0, #0
    BESIDE "and it stands beside what it rode", x19, x20
    LEAVE

.macro AT name, bits, health
    bl clear
    PIG x19, \bits
    PACE V5
    bl begin
    USED 20
    HEALTH "\name", x19, \health
.endm
Treach:
    ENTER
    GIVE "minecraft:iron_spear", ""
    AT "too near", D1_3, 10
    AT "near enough", D1_7, 5
    AT "far", D5_2, 5
    AT "too far", D5_4, 10
    bl clear
    PIG x19, D5_4
    ADR x9, pl
    mov w10, #GM_CREATIVE
    str w10, [x9, #PL_MODE]
    PACE V5
    bl begin
    USED 20
    HEALTH "two blocks more in creative mode", x19, 5
    ; two, one behind the other
    bl clear
    PIG x19, D2
    PIG x20, D3_5
    PACE V5
    bl begin
    USED 20
    HEALTH "the first", x19, 5
    HEALTH "and the one behind", x20, 5
    ; behind a wall
    bl clear
    PIG x19, D4_5
    ADR x0, _lvl_main
    mov w1, #8
    mov w2, #-59
    mov w3, #11
    ADR x9, t_ids
    ldr w4, [x9, #T_STONE]
    bl _lvl_put
    PACE V5
    bl begin
    USED 20
    HEALTH "not through a block", x19, 10
    ADR x0, _lvl_main
    mov w1, #8
    mov w2, #-59
    mov w3, #11
    mov w4, #0
    bl _lvl_put
    USED 20
    HEALTH "only the block was in the way", x19, 5
    ; Invulnerable
    bl clear
    PIG x19, D3
    ldr w9, [x19, #E_PF]
    orr w9, w9, #1024
    str w9, [x19, #E_PF]
    PACE V5_2
    bl begin
    USED 20
    HEALTH "nor what nothing hurts", x19, 10
    ldr d0, [x19, #EN_VEL+16]
    fcmp d0, #0.0
    IS eq, "which is not pushed either"
    ; a hostile mob in its first ticks
    bl clear
    mov w0, #T_ZOMBIE
    LFD d2, 0x4027000000000000          ; 11.5
    bl mob
    mov x19, x0
    ldr s8, [x19, #EN_HEALTH]
    mov w1, #60
    bl _hostile_shield
    PACE V5
    bl begin
    USED 20
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, s8
    IS eq, "nor a mob under its shield"
    mov x0, x19
    mov w1, #0
    bl _hostile_shield
    mov w0, #10
    bl later
    USED 21
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, s8
    IS mi, "only the shield kept it"
    ; the stack's own reach: Horizon's test has the same
    GIVE "minecraft:iron_spear", "[attack_range={min_reach:0.0,max_reach:6.5,hitbox_margin:0.125}]"
    AT "a reach of its own, near", D1_3, 5
    AT "and far", D5_4, 5
    GIVE "minecraft:iron_spear", "[!minecraft:attack_range]"
    AT "without one three blocks", D3, 5
    AT "and no more", D4_5, 10
    LEAVE

; what using it does to the legs, and letting go
Thands:
    ENTER
    bl clear
    GIVE "minecraft:iron_spear", ""
    bl begin
    ADR x9, _player_use_fn
    ldr x16, [x9]
    bl _ck_call
    fmov s1, #1.0
    fcmp s0, s1
    ccmp w0, #1, #0, eq
    IS eq, "a spear slows nobody and lets sprint", x0
    ADR x0, _sv_vit
    sub sp, sp, #16
    mov x0, sp
    bl _iu_state
    ldr w9, [sp]
    EQ "nothing to see for the bow's picture", w9, #0
    bl _iu_jab
    EQ "no jab with it down", w0, #2
    bl _iu_stop
    EQ "the button is up", w0, #1
    ADR x9, _sv_vit
    ldr w9, [x9, #VT_USETICKS]
    EQ "nothing is in use", w9, #0
    bl _iu_spear
    EQ "it breaks no blocks", w0, #1
    GIVE "minecraft:iron_spear", "[use_effects={speed_multiplier:0.5f,can_sprint:false}]"
    bl begin
    ADR x9, _player_use_fn
    ldr x16, [x9]
    bl _ck_call
    fmov s1, #0.5
    fcmp s0, s1
    ccmp w0, #3, #0, eq
    IS eq, "the stack's own effects", x0
    bl _iu_stop
    GIVE "minecraft:trident", ""
    mov w0, #0
    mov x1, #0
    bl _iu_start
    ADR x9, _player_use_fn
    ldr x16, [x9]
    bl _ck_call
    EQ "a trident does as before", w0, #3
    bl _iu_cancel
    LEAVE

; ---------------------------------------------------------------- the jab
Tjab:
    ENTER
    bl clear
    GIVE "minecraft:iron_spear", ""
    PIG x19, D3
    ADR x0, _sv_vit
    mov w1, #AT_ATTACK
    bl _vit_attr
    fcvt s8, d0                         ; vitals.s has its own test
    ADR x9, _sv_vit
    mov w10, #100
    str w10, [x9, #VT_ATKSTR]
    ADR x9, pl
    fmov d0, #1.0
    str d0, [x9, #PL_VEL]
    bl _iu_jab
    EQ "it jabs", w0, #1
    ldr s0, [x19, #EN_HEALTH]
    fmov s1, #10.0
    fsub s1, s1, s8
    fcmp s0, s1
    IS eq, "with the attack damage"
    fmov s1, #1.0
    fcmp s8, s1
    IS gt, "which is more than a fist's"
    ldr d0, [x19, #EN_VEL+16]
    fcmp d0, #0.0
    IS gt, "and pushes"
    ADR x9, _sv_inv
    ldr w9, [x9, #SK_DAMAGE]
    EQ "it wears", w9, #1
    ADR x9, _sv_vit
    ldr w9, [x9, #VT_ATKSTR]
    EQ "the strength begins anew", w9, #0
    mov x0, x19
    bl heal
    bl _iu_jab
    EQ "too early: nothing", w0, #2
    HEALTH "nobody is hurt", x19, 10
    ; Lunge
    GIVE "minecraft:iron_spear", "[enchantments={'minecraft:lunge':2}]"
    bl clear
    ADR x9, _sv_vit
    mov w10, #100
    str w10, [x9, #VT_ATKSTR]
    str wzr, [x9, #VT_EXH]
    bl _iu_jab
    EQ "a jab into the air", w0, #1
    ADR x9, pl                          ; looking along z: magnitude 0.458 for each level, nothing up
    ldr d0, [x9, #PL_VEL+16]
    MOV32 w10, 0x3f6a7efa               ; 0.458f + 0.458f
    fmov s1, w10
    fcvt d1, s1
    fcmp d0, d1
    IS eq, "darts forward"
    ADR x9, pl
    ldr d0, [x9, #PL_VEL+8]
    ldr d1, [x9, #PL_VEL]
    movi d2, #0
    fcmp d0, d2
    fccmp d1, d2, #0, eq
    IS eq, "and only forward"
    ADR x9, _sv_inv
    ldr w9, [x9, #SK_DAMAGE]
    EQ "which wears it", w9, #1
    ADR x9, _sv_vit
    ldr s0, [x9, #VT_EXH]
    fmov s1, #8.0
    fcmp s0, s1
    IS eq, "and is hard work"
    bl clear
    ADR x9, _sv_vit
    mov w10, #100
    str w10, [x9, #VT_ATKSTR]
    mov w10, #6
    str w10, [x9, #VT_FOOD]
    bl _iu_jab
    ADR x9, pl
    ldr d0, [x9, #PL_VEL+16]
    fcmp d0, #0.0
    IS eq, "not when hungry"
    LEAVE

; ---------------------------------------------------------------- from here on Horizon's own tests give the numbers: spear_dragon_tests.rs,
; spear_projectile_tests.rs, item_attack_tests.rs. Its player stands at 0.5 64 0.5, ours 8 124 8 further
.set DR_TICKS, 92                       ; dragon.s
.set P_HOLDING, 0
.set OW_HIT, 24                         ; passive.s
.set VR_ID, 0                           ; vehicle.s
.set V6, 0x4018000000000000
.set V2, 0x4000000000000000
.set V0_2, 0x3fc999999999999a
.set V0_1, 0x3fb999999999999a
.set V0_12, 0x3fbeb851eb851eb8
.set V0_06, 0x3faeb851eb851eb8
; spawnat(w0 T_*, d0 beside, d1 above the feet, d2 ahead) -> x0
spawnat:
    ENTER
    mov w19, w0
    LFD d3, 0x4021000000000000
    fadd d0, d0, d3
    fadd d2, d2, d3
    LFD d3, 0xc04e000000000000
    fadd d1, d1, d3
    ADR x0, _lvl_main
    ADR x9, t_ids
    ldr w1, [x9, w19, uxtw]
    bl _ent_spawn
    mov x19, x0
    bl still
    mov x0, x19
    LEAVE
.macro PUTAT r, t, x, y, z
    LFD d0, \x
    LFD d1, \y
    LFD d2, \z
    mov w0, #\t
    bl spawnat
    mov \r, x0
.endm
; ready(): the attack has its full strength, and nothing was spent yet
ready:
    ADR x9, _sv_vit
    mov w10, #100
    str w10, [x9, #VT_ATKSTR]
    str wzr, [x9, #VT_EXH]
    ADR x9, _sv_inv
    str wzr, [x9, #SK_DAMAGE]
    ret
; NEAR name, d register, bits: within 1e-6
.macro NEAR name, r, bits
    LFD d31, \bits
    fsub d31, \r, d31
    fabs d31, d31
    LFD d30, 0x3eb0c6f7a0b5ed8d
    fcmp d31, d30
    IS mi, "\name"
.endm
.macro WEAR name, n
    ADR x9, _sv_inv
    ldr w9, [x9, #SK_DAMAGE]
    EQ "\name", w9, #\n
.endm
; TIRED name, bits of the f32
.macro TIRED name, bits
    ADR x9, _sv_vit
    ldr s0, [x9, #VT_EXH]
    fcvt d0, s0
    NEAR "\name", d0, \bits
.endm
; stabbed() -> x0 SPS* of the player's use
stabbed:
    ADR x9, _iu_seat
    ldp x0, x9, [x9]
    add x0, x0, x9
    sub x0, x0, #528
    ret
; living() -> w0 how many living things this use stabbed: what spear_mobs is told
living:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl stabbed
    ldr w9, [x0, #8]
    add x10, x0, #16
    mov w0, #0
1:  cbz w9, 2f
    ldr w11, [x10, #4]
    add w0, w0, w11
    add x10, x10, #16
    sub w9, w9, #1
    b 1b
2:  ldp x29, x30, [sp], #16
    ret
; hitby(EN*, s0 amount): another blow before, which leaves its half second
hitby:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    str s0, [sp, #24]
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:generic"
    bl _reg_find
    mov w1, w0
    ldr x0, [sp, #16]
    ldr s0, [sp, #24]
    mov x2, #0
    bl _ent_hurt
    EQ "the first blow", w0, #1
    ldp x29, x30, [sp], #32
    ret
.macro LEVELTIME r
    ADR x9, _lvl_main
    ldr \r, [x9, #LVL_TIME]
.endm

; ---------------------------------------------------------------- a stab within the half second after another blow
Tswallow:
    ENTER
    ; a jab does no damage, but pushes, wears and tires; Fire Aspect does not catch
    bl clear
    GIVE "minecraft:iron_spear", "[enchantments={'minecraft:fire_aspect':1}]"
    bl ready
    PIG x19, D3
    mov x0, x19
    fmov s0, #5.0
    bl hitby
    stp xzr, xzr, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+16]
    bl _iu_jab
    EQ "it jabs all the same", w0, #1
    HEALTH "no more than the first blow", x19, 5
    ldr d0, [x19, #EN_VEL+16]
    fcmp d0, #0.0
    IS gt, "but it is pushed"
    ldr w9, [x19, #EN_FIRE]
    cmp w9, #0
    IS le, "and does not burn", x9
    WEAR "the spear wears", 1
    TIRED "it tires", V0_1
    ; the same when it lands: 4 seconds of fire
    bl clear
    bl ready
    PIG x19, D3
    bl _iu_jab
    HEALTH "1 + 2", x19, 7
    ldr w9, [x19, #EN_FIRE]
    EQ "Fire Aspect", w9, #80
    ; a harder one takes the difference
    bl clear
    bl ready
    PIG x19, D3
    mov x0, x19
    fmov s0, #1.0
    bl hitby
    bl _iu_jab
    HEALTH "the harder blow counts", x19, 7
    ; a charge too slow to push: nothing happened, so it is no contact and the next tick may hit
    GIVE "minecraft:iron_spear", ""
    bl clear
    bl ready
    PIG x19, D3
    mov x0, x19
    fmov s0, #5.0
    bl hitby
    bl stabbed
    str xzr, [x0]
    PACE V5
    bl begin
    USED 20
    HEALTH "swallowed", x19, 5
    WEAR "without wear", 0
    TIRED "or effort", 0
    bl living
    EQ "nobody is remembered", w0, #0
    bl stabbed
    ldr x9, [x0]
    cmp x9, #0
    IS eq, "and nothing is felt", x9
    str wzr, [x19, #EN_INVUL]
    mov w0, #1
    bl later
    fmov s0, #10.0
    str s0, [x19, #EN_HEALTH]
    USED 21
    HEALTH "the next tick hits", x19, 5
    WEAR "and wears", 1
    ; fast enough to push: affected without damage, and remembered
    bl clear
    bl ready
    PIG x19, D3
    mov x0, x19
    fmov s0, #8.0
    bl hitby
    stp xzr, xzr, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+16]
    PACE V6
    bl begin
    USED 20
    HEALTH "no damage", x19, 2
    ldr d0, [x19, #EN_VEL+16]
    fcmp d0, #0.0
    IS gt, "a push"
    WEAR "that is a stab", 1
    bl living
    EQ "and a contact", w0, #1
    LEAVE

; ---------------------------------------------------------------- several
Tseveral:
    ENTER
    GIVE "minecraft:iron_spear", ""
    bl clear
    bl ready
    PIG x19, D2
    PIG x20, D3
    PIG x21, D3_5
    PIG x22, D1_3
    PIG x23, D5_4
    bl _iu_jab
    HEALTH "a jab: the first", x19, 7
    HEALTH "the second", x20, 7
    HEALTH "the third", x21, 7
    HEALTH "not the one too near", x22, 10
    HEALTH "nor too far", x23, 10
    WEAR "wear for each", 3
    TIRED "effort for each", 0x3fd3333333333333
    ; each has its own ten ticks
    bl clear
    bl ready
    PIG x19, D2
    PACE V5
    bl begin
    USED 20
    HEALTH "a charge: the first", x19, 5
    LEVELTIME x24
    bl stabbed
    ldr x9, [x0]
    sub x9, x9, #1
    cmp x9, x24
    IS eq, "it is felt", x9
    PIG x20, D3
    mov x0, x19
    bl heal
    mov w0, #9
    bl later
    USED 29
    HEALTH "not yet again", x19, 10
    HEALTH "but the second", x20, 5
    bl living
    EQ "two so far", w0, #2
    bl stabbed
    ldr x9, [x0]
    sub x9, x9, #1
    cmp x9, x24
    IS eq, "not felt again so soon", x9
    mov x0, x20
    bl heal
    mov w0, #1
    bl later
    USED 30
    HEALTH "the first after its ten", x19, 5
    HEALTH "the second after its own", x20, 10
    bl stabbed
    ldr x9, [x0]
    sub x9, x9, #1
    cmp x9, x24
    IS eq, "ten ticks are still too soon", x9
    PIG x21, D3_5
    mov w0, #1
    bl later
    USED 31
    HEALTH "a third", x21, 5
    LEVELTIME x24
    bl stabbed
    ldr x9, [x0]
    sub x9, x9, #1
    cmp x9, x24
    IS eq, "eleven are not", x9
    bl living
    EQ "three", w0, #3
    ; more than it can remember
    bl clear
    bl ready
    mov w25, #40
1:  PIG x19, D3
    subs w25, w25, #1
    b.ne 1b
    PACE V5
    bl begin
    USED 20
    HEALTH "the last of forty", x19, 5
    WEAR "all of them", 40
    bl living
    EQ "as many as there is room for", w0, #32
    bl _iu_cancel
    bl begin
    bl living
    EQ "a new use knows nobody", w0, #0
    ; how fast it goes itself, and what carries it
    bl clear
    PIG x19, D3
    ldr d0, [x19, #EN_POS+16]           ; two blocks a second, away
    LFD d1, V0_1
    fsub d0, d0, d1
    str d0, [x19, #EN_PREV+16]
    PACE V5
    bl begin
    USED 20
    HEALTH "it runs away", x19, 10
    ldr d0, [x19, #EN_POS+16]
    LFD d1, V0_1
    fadd d0, d0, d1
    str d0, [x19, #EN_PREV+16]
    USED 20
    HEALTH "towards it: 1 + floor(7 * 0.95)", x19, 3
    bl clear
    PIG x19, D3
    LFD d2, 0x4049000000000000
    bl pig
    mov x20, x0
    ldr w0, [x20, #EN_ID]
    ldr w1, [x19, #EN_ID]
    bl _veh_link
    ldr d0, [x20, #EN_POS+16]
    LFD d1, V0_1
    fsub d0, d0, d1
    str d0, [x20, #EN_PREV+16]
    PACE V5
    bl begin
    USED 20
    HEALTH "it is carried away", x19, 10
    ; beside the way: half a pig is 0.45, the margin 0.125
.irp s, 0x0000000000000000, 0x8000000000000000
    bl clear
    PUTAT x19, T_PIG, (0x3fe0000000000000 | \s), 0x3ff3333333333333, D3
    PUTAT x20, T_PIG, (0x3fe3333333333333 | \s), 0x3ff3333333333333, D3
    PACE V5
    bl begin
    USED 20
    HEALTH "half a block beside", x19, 5
    HEALTH "not 0.6", x20, 10
.endr
    ; a pig is 0.9 high: over 1.62 + 0.125 and under 1.62 - 0.125 it is missed
    bl clear
    PUTAT x19, T_PIG, 0, 0x3ffb333333333333, D3 ; 1.7
    PUTAT x20, T_PIG, 0, 0x3ffccccccccccccd, D3 ; 1.8
    PUTAT x21, T_PIG, 0, 0x3fe4cccccccccccd, D3 ; 0.65
    PUTAT x22, T_PIG, 0, 0x3fe1eb851eb851ec, D3 ; 0.56
    PACE V5
    bl begin
    USED 20
    HEALTH "just above", x19, 5
    HEALTH "too high", x20, 10
    HEALTH "just below", x21, 5
    HEALTH "too low", x22, 10
    ; from another slot, in creative mode, and as a spectator
    bl clear
    ADR x0, _sv_inv + 3*SK_SIZE
    CSTR x1, "minecraft:iron_spear"
    CSTR x2, ""
    bl give
    ADR x0, _sv_inv
    bl _item_clear
    ADR x9, _sv_inv
    mov w10, #3
    str w10, [x9, #IV_SELECTED]
    ADR x9, _sv_vit
    mov w10, #100
    str w10, [x9, #VT_ATKSTR]
    PIG x19, D3
    bl _iu_jab
    HEALTH "the fourth slot", x19, 7
    ADR x9, _sv_inv + 3*SK_SIZE
    ldr w9, [x9, #SK_DAMAGE]
    EQ "that one wears", w9, #1
    ADR x9, _sv_inv
    str wzr, [x9, #IV_SELECTED]
    ADR x0, _sv_inv + 3*SK_SIZE
    bl _item_clear
    GIVE "minecraft:iron_spear", ""
    bl clear
    bl ready
    PIG x19, D3
    ADR x9, pl
    mov w10, #GM_CREATIVE
    str w10, [x9, #PL_MODE]
    bl _iu_jab
    HEALTH "in creative mode", x19, 7
    WEAR "nothing wears", 0
    TIRED "or tires", 0
    bl clear
    bl ready
    PIG x19, D3
    ADR x9, pl
    mov w10, #GM_SPECTATOR
    str w10, [x9, #PL_MODE]
    bl _iu_jab
    EQ "a spectator does not jab", w0, #2
    HEALTH "at all", x19, 10
    ; the off hand
    bl clear
    ADR x0, _sv_inv + 40*SK_SIZE
    CSTR x1, "minecraft:iron_spear"
    CSTR x2, ""
    bl give
    ADR x0, _sv_inv
    bl _item_clear
    PIG x19, D3
    PACE V5
    mov w0, #1
    mov x1, #0
    bl _iu_start
    EQ "in the off hand", w0, #2
    USED 20
    HEALTH "it charges too", x19, 5
    ADR x9, _sv_inv + 40*SK_SIZE
    ldr w9, [x9, #SK_DAMAGE]
    EQ "and wears there", w9, #1
    bl _iu_cancel
    ADR x0, _sv_inv + 40*SK_SIZE
    bl _item_clear
    GIVE "minecraft:iron_spear", ""
    ; a_jab_cuts_the_attackers_speed_to_three_fifths
    bl clear
    bl ready
    PIG x19, D2
    ADR x9, pl
    LFD d0, V0_2
    LFD d1, V0_1
    str d0, [x9, #PL_VEL]
    str d1, [x9, #PL_VEL+16]
    mov w10, #(PF_GROUND | PF_SPRINT)
    str w10, [x9, #PL_FLAGS]
    bl _iu_jab
    ADR x9, pl
    ldr d0, [x9, #PL_VEL]
    NEAR "0.2 to 0.12", d0, V0_12
    ADR x9, pl
    ldr d0, [x9, #PL_VEL+16]
    NEAR "0.1 to 0.06", d0, V0_06
    ADR x9, pl
    ldr w10, [x9, #PL_FLAGS]
    tst w10, #PF_SPRINT
    IS eq, "no more sprint"
    LEAVE

; ---------------------------------------------------------------- the dragon
; dragon() -> x0: its head a block wide from 2.5 blocks ahead, its body, five wide, from 3.9, the other parts far away
dragon:
    ENTER
    PUTAT x19, T_DRAGON, 0, 0, 0x4028000000000000
    mov w1, #P_HOLDING
    bl _drg_set_phase
    mov x0, x19
    bl _drg_of
    mov w9, #1
    str w9, [x0, #DR_TICKS]
    mov w20, #0
1:  mov x0, x19
    mov w1, w20
    bl _drg_part
    LFD d0, 0x4021000000000000
    LFD d1, 0x4053000000000000          ; 76: 200 there
    fmov d2, d0
    cbnz w20, 2f
    LFD d1, 0xc04d733333333333          ; -58.9
    LFD d2, 0x4027000000000000          ; 11.5
2:  cmp w20, #2
    b.ne 3f
    LFD d1, 0xc04dc00000000000          ; -59.5
    LFD d2, 0x402dcccccccccccd          ; 14.9
3:  stp d0, d1, [x0, #EN_POS]
    str d2, [x0, #EN_POS+16]
    add w20, w20, #1
    cmp w20, #8
    b.lo 1b
    mov x0, x19
    LEAVE
; DHEALTH name, bits of the f32
.macro DHEALTH name, bits
    ldr w9, [x19, #EN_HEALTH]
    MOV32 w10, \bits
    EQ "\name", w9, w10
.endm
Tdragon:
    ENTER
    GIVE "minecraft:iron_spear", ""
    ; a_jab_stabs_every_part_of_the_dragon_it_meets
    bl clear
    bl ready
    bl dragon
    mov x19, x0
    bl _iu_jab
    EQ "the spear jabbed", w0, #1
    DHEALTH "3 on the head, nothing more on the body", 0x43450000
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    fabs d0, d0
    fabs d1, d1
    fabs d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fcmp d0, #0.0
    IS eq, "a part is pushed, not the dragon"
    WEAR "for both parts", 2
    TIRED "for both", V0_2
    ; a_charge_stabs_the_dragon_once_through_its_body
    bl clear
    bl ready
    bl dragon
    mov x19, x0
    PACE V6
    bl begin
    USED 12
    DHEALTH "6 on the body are 2.5", 0x43458000
    ldr d0, [x19, #EN_VEL+16]
    NEAR "it is pushed", d0, 0x3fd99999a0000000
    WEAR "two parts are one contact", 1
    mov w0, #9
    bl later
    USED 21
    WEAR "not within ten ticks", 1
    mov w0, #1
    bl later
    USED 22
    WEAR "then again", 2
    ; the player's mount rides it
    bl clear
    bl ready
    bl dragon
    mov x19, x0
    LFD d2, 0x4049000000000000
    bl pig
    mov x20, x0
    ldr w0, [x19, #EN_ID]
    ldr w1, [x20, #EN_ID]
    bl _veh_link
    ldr w0, [x20, #EN_ID]
    MOV32 w1, 0x7fffffff
    bl _veh_link
    ADR x9, _veh_ride
    ldr w10, [x20, #EN_ID]
    str w10, [x9, #VR_ID]
    bl _iu_jab
    DHEALTH "nobody stabs what carries him", 0x43480000
    WEAR "nor wears the spear", 0
    bl _veh_reset
    ; spear_jab_and_charge_break_a_vulnerable_crystal_without_wear
    ADR x9, _lvl_main                   ; peaceful: the blast leaves the player alone
    str wzr, [x9, #LVL_DIFFICULTY]
    mov w25, #0
1:  bl clear
    bl ready
    PUTAT x19, T_CRYSTAL, 0, 0x3fe0000000000000, D3_5
    ldr w9, [x19, #E_PF]
    orr w9, w9, #1024
    str w9, [x19, #E_PF]
    PUTAT x20, T_CRYSTAL, 0, 0x3fe0000000000000, D3_5
    cbnz w25, 2f
    bl _iu_jab
    EQ "a jab at crystals", w0, #1
    b 3f
2:  PACE V6
    bl begin
    USED 12
    bl living
    EQ "a crystal does not live", w0, #0
3:  ldr w9, [x19, #EN_FLAGS]
    MOV32 w10, EF2_REMOVED
    tst w9, w10
    IS eq, "the invulnerable one stands", x25
    ldr w9, [x20, #EN_FLAGS]
    MOV32 w10, EF2_REMOVED
    tst w9, w10
    IS ne, "the other is gone", x25
    WEAR "no wear", 0
    ADR x0, pl                          ; the blast's push waits for the player's next tick
    bl _player_tick
    bl _sv_tick
    bl land                             ; the blast dug
    bl light
    add w25, w25, #1
    cmp w25, #2
    b.lo 1b
    ADR x9, _lvl_main
    mov w10, #2
    str w10, [x9, #LVL_DIFFICULTY]
    LEAVE

; ---------------------------------------------------------------- fireballs and wind charges
; shot(w0 T_*, d3 its speed along z) -> x0: a mob's, three blocks ahead at the height of the eyes, six ticks old
shot:
    ENTER
    fmov d8, d3
    mov w19, w0
    movi d0, #0
    LFD d1, 0x3ff828f5c28f5c29          ; 1.51
    LFD d2, D3
    mov w0, w19
    bl spawnat
    str d8, [x0, #EN_VEL+16]
    mov w9, #7
    str w9, [x0, #EN_OWNER]
    str w9, [x0, #EN_AGE]
    LEAVE
.macro SHOT r, t, v
    mov w0, #\t
    LFD d3, \v
    bl shot
    mov \r, x0
.endm
.macro OWNER name, e, id
    ldr w9, [\e, #EN_OWNER]
    MOV32 w10, \id
    EQ "\name", w9, w10
.endm
.set VM1_5, 0xbff8000000000000
.set VM0_1, 0xbfb999999999999a
Tshots:
    ENTER
    GIVE "minecraft:iron_spear", ""
    ; a_jab_deflects_a_wind_charge
.irp t, T_WIND, T_BREEZEWIND, T_FIREBALL
    bl clear
    bl ready
    SHOT x19, \t, VM1_5
    bl _iu_jab
    OWNER "the jab took it over", x19, 0x7fffffff
    ldr d0, [x19, #EN_VEL+16]
    LFD d1, 0x3feccccccccccccd
    fcmp d0, d1
    IS gt, "it flies along the view"
    WEAR "no wear for a shot", 0
    TIRED "no effort for one that turned", 0
.endr
    ; a_jab_at_a_fresh_wind_charge_keeps_its_motion_and_costs_exhaustion
    bl clear
    bl ready
    SHOT x19, T_WIND, VM1_5
    str wzr, [x19, #EN_AGE]
    ADR x9, pl
    LFD d0, V0_2
    LFD d1, V0_1
    str d0, [x9, #PL_VEL]
    str d1, [x9, #PL_VEL+16]
    ADR x9, _passive_owner              ; it struck somebody before
    str x19, [x9, #OW_HIT]
    bl _iu_jab
    OWNER "the fresh one keeps its owner", x19, 7
    ldr d0, [x19, #EN_VEL+16]
    fmov d1, #-1.5
    fcmp d0, d1
    IS eq, "and its way"
    ADR x9, _passive_owner
    ldr x9, [x9, #OW_HIT]
    EQ "whom the player struck last is forgotten", x9, #0
    TIRED "it tires", V0_1
    ADR x9, pl
    ldr d0, [x9, #PL_VEL]
    NEAR "and slows down", d0, V0_12
    WEAR "without wear", 0
    ; a_kinetic_charge_deflects_a_fireball, a_deflected_projectile_does_not_count_toward_spear_mobs
    bl clear
    bl ready
    SHOT x19, T_FIREBALL, VM0_1
    PACE V6
    bl begin
    USED 13
    OWNER "the charge took it over", x19, 0x7fffffff
    ldr d0, [x19, #EN_VEL+16]
    LFD d1, 0x3feccccccccccccd
    fcmp d0, d1
    IS gt, "along the view"
    bl stabbed
    ldr w9, [x0, #8]
    EQ "it is remembered", w9, #1
    bl living
    EQ "but does not live", w0, #0
    ; too slow to push (5 a second and 5.1 are needed): not turned, but a contact all the same
    bl clear
    SHOT x19, T_FIREBALL, VM0_1
    bl stabbed
    str xzr, [x0]
    PACE V5
    bl begin
    USED 13
    OWNER "too slow to turn it", x19, 7
    bl stabbed
    ldr w9, [x0, #8]
    EQ "a contact all the same", w9, #1
    bl stabbed
    ldr x9, [x0]
    cmp x9, #0
    IS eq, "that nobody feels", x9
    PACE V6
    mov w0, #9
    bl later
    USED 22
    OWNER "for ten ticks", x19, 7
    mov w0, #1
    bl later
    USED 23
    OWNER "then it turns", x19, 0x7fffffff
    ; an arrow is nothing to stab
    bl clear
    bl ready
    SHOT x19, T_ARROW, VM1_5
    bl _iu_jab
    OWNER "an arrow flies on", x19, 7
    TIRED "a jab at nothing", 0
    LEAVE

; ---------------------------------------------------------------- Lunge's conditions: post_piercing_attack
; dart(): a jab with an iron spear of Lunge I, at full strength -> d0 how fast it sent the player along z
dart:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _sv_vit
    mov w10, #100
    str w10, [x9, #VT_ATKSTR]
    bl _iu_jab
    EQ "a jab with Lunge", w0, #1
    ADR x9, pl
    ldr d0, [x9, #PL_VEL+16]
    ldp x29, x30, [sp], #16
    ret
.macro DARTS cond, name
    bl dart
    fcmp d0, #0.0
    IS \cond, "\name"
.endm
Tlunge:
    ENTER
    GIVE "minecraft:iron_spear", "[enchantments={'minecraft:lunge':1}]"
    bl clear
    ADR x9, _sv_vit
    mov w10, #7
    str w10, [x9, #VT_FOOD]
    DARTS gt, "seven are enough"
    bl clear
    ADR x9, _sv_vit
    str wzr, [x9, #VT_FOOD]
    ADR x9, pl
    mov w10, #GM_CREATIVE
    str w10, [x9, #PL_MODE]
    DARTS gt, "hungry in creative mode"
.irp f, PF_GLIDE, PF_INWATER
    bl clear
    ADR x9, pl
    MOV32 w10, \f
    str w10, [x9, #PL_FLAGS]
    DARTS eq, "not in water or gliding"
.endr
    bl clear
    LFD d2, 0x4049000000000000
    bl pig
    mov x20, x0
    ldr w0, [x20, #EN_ID]
    MOV32 w1, 0x7fffffff
    bl _veh_link
    DARTS eq, "not riding"
    bl _veh_reset
    ; it breaks at the jab
    bl clear
    PIG x19, D3
    ADR x0, _sv_inv
    ldr w0, [x0, #SK_ITEM]
    bl _item_rec
    ldr w9, [x0, #IT_MAXDMG]
    sub w9, w9, #1
    ADR x10, _sv_inv
    str w9, [x10, #SK_DAMAGE]
    bl dart
    LFD d1, 0
    fcmp d0, d1
    IS eq, "nor when it broke"
    HEALTH "though it hit", x19, 7
    ADR x9, _sv_inv
    ldr w9, [x9, #SK_COUNT]
    EQ "it is gone", w9, #0
    LEAVE

; ---------------------------------------------------------------- mobs
; mob(w0 T_*, d2 z) -> x0: at 8.5 -60 z, looking along z, its AI made, holding what the inventory's first slot holds
mob:
    ENTER
    LFD d0, 0x4021000000000000
    LFD d1, 0xc04e000000000000
    fmov d8, d2
    ADR x9, t_ids
    ldr w1, [x9, w0, uxtw]
    ADR x0, _lvl_main
    bl _ent_spawn
    mov x19, x0
    bl _hostile_tick
    add x0, x19, #EN_EQUIP
    ADR x1, _sv_inv
    bl _item_copy
    LFD d0, 0x4021000000000000
    LFD d1, 0xc04e000000000000
    stp d0, d1, [x19, #EN_POS]
    str d8, [x19, #EN_POS+16]
    str wzr, [x19, #EN_YAW]
    str wzr, [x19, #EN_PITCH]
    str wzr, [x19, #EN_HEADYAW]
    str wzr, [x19, #EN_BODYYAW]
    mov x0, x19
    bl still
    mov x0, x19
    LEAVE
; charge(EN*, w1 ticks since the delay, d0 blocks a second)
charge:
    ENTER
    fmov d1, #20.0
    fdiv d0, d0, d1
    ldr d1, [x0, #EN_POS+16]
    fsub d1, d1, d0
    str d1, [x0, #EN_PREV+16]
    ldr x9, [x0, #EN_AI]
    add w1, w1, #13                     ; the delay, and it counts from 1
    stp w1, wzr, [x9, #AI_USING]
    mov x1, #0
    bl _spear_mob_tick
    LEAVE
.macro CHARGE e, n, bits
    mov x0, \e
    mov w1, #\n
    LFD d0, \bits
    bl charge
.endm
Tmob:
    ENTER
    bl clear
    ADR x9, pl                          ; the player is behind it
    LFD d0, 0xc034000000000000
    str d0, [x9, #PL_POS+16]
    str d0, [x9, #PL_PREV+16]
    bl _al_player
    GIVE "minecraft:iron_spear", ""
    mov w0, #T_ZOMBIE
    LFD d2, 0x4021000000000000
    bl mob
    mov x19, x0
    PIG x20, D2
    fmov d0, #1.0
    str d0, [x19, #EN_VEL]
    CHARGE x19, -1, V5
    HEALTH "a mob: not before the delay", x20, 10
    CHARGE x19, 0, V5
    HEALTH "3 + 4", x20, 3
    ldr x9, [x19, #EN_AI]
    ldr w9, [x9, #AI_USING]
    EQ "its use goes on", w9, #14
    ldr d0, [x20, #EN_VEL+16]
    fcmp d0, #0.0
    IS gt, "it pushes at a fifth of the speed"
    ldr d0, [x19, #EN_VEL]
    LFD d1, 0x3fe3333333333333
    fcmp d0, d1
    IS eq, "and gets slower"
    mov x0, x20
    bl heal
    mov w0, #9
    bl later
    CHARGE x19, 9, V5
    HEALTH "not again within ten ticks", x20, 10
    mov w0, #1
    bl later
    CHARGE x19, 10, V5
    HEALTH "then again", x20, 3
    mov x0, x20
    bl heal
    mov w0, #20
    bl later
    CHARGE x19, 20, V0_9
    HEALTH "0.9 a second are too slow", x20, 10
    mov w0, #5
    bl later
    CHARGE x19, 25, V5
    HEALTH "but a mob remembers that contact", x20, 10
    ; Knockback and Fire Aspect
    bl clear
    ADR x9, pl
    LFD d0, 0xc034000000000000
    str d0, [x9, #PL_POS+16]
    str d0, [x9, #PL_PREV+16]
    bl _al_player
    GIVE "minecraft:iron_spear", "[enchantments={'minecraft:knockback':1,'minecraft:fire_aspect':1}]"
    mov w0, #T_ZOMBIE
    LFD d2, 0x4021000000000000
    bl mob
    mov x19, x0
    PIG x20, D2
    fmov d0, #1.0
    str d0, [x19, #EN_VEL]
    CHARGE x19, 0, V5
    ldr d0, [x19, #EN_VEL]
    LFD d1, 0x3fe3333333333333
    fmul d1, d1, d1
    fcmp d0, d1
    IS eq, "Knockback is a second push"
    ldr w9, [x20, #EN_FIRE]
    EQ "four seconds of fire", w9, #80
    ; the player
    bl clear
    GIVE "minecraft:iron_spear", "[enchantments={'minecraft:fire_aspect':1}]"
    mov w0, #T_ZOMBIE
    LFD d2, 0x401a000000000000          ; 6.5: two blocks behind the player
    bl mob
    mov x19, x0
    CHARGE x19, 0, V5
    ADR x9, _sv_vit
    ldr s0, [x9, #VT_HEALTH]
    fmov s1, #13.0
    fcmp s0, s1
    IS eq, "the player: 3 + 4"
    ADR x9, _sv_vit
    ldr w9, [x9, #VT_FIRE]
    EQ "burns four seconds", w9, #80
    ADR x9, pl
    ldr d0, [x9, #PL_VEL+16]
    fcmp d0, #0.0
    IS gt, "and is pushed"
    bl clear
    ADR x9, pl
    mov w10, #GM_SPECTATOR
    str w10, [x9, #PL_MODE]
    bl _al_player
    mov x0, x19
    LFD d2, 0x401a000000000000
    mov w0, #T_ZOMBIE
    bl mob
    mov x19, x0
    CHARGE x19, 0, V5
    ADR x9, _sv_vit
    ldr s0, [x9, #VT_HEALTH]
    fmov s1, #20.0
    fcmp s0, s1
    IS eq, "no spectator"
    LEAVE

; a_riders_charge_motion_and_candidates_come_from_its_root_vehicle, a_stab_of_the_player_ignites_only_if_the_hit_lands
.macro LINK vehicle, rider
    ldr w0, [\vehicle, #EN_ID]
    ldr w1, [\rider, #EN_ID]
    bl _veh_link
.endm
.macro FARPIG r
    LFD d2, 0x4049000000000000
    bl pig
    mov \r, x0
.endm
; tower() -> x19 the zombie, two blocks behind the player, on x20 on x21, which goes 5 blocks a second. x22 rides x20 too
tower:
    ENTER
    bl clear
    mov w0, #T_ZOMBIE
    LFD d2, 0x401a000000000000
    bl mob
    mov x19, x0
    FARPIG x20
    FARPIG x21
    ldr d0, [x21, #EN_POS+16]
    LFD d1, 0x3fd0000000000000
    fsub d0, d0, d1
    str d0, [x21, #EN_PREV+16]
    PIG x22, 0
    LINK x21, x20
    LINK x20, x19
    LINK x20, x22
    ADR x9, towered
    stp x19, x20, [x9]
    stp x21, x22, [x9, #16]
    LEAVE
.zerofill __DATA,__bss,towered,32,3
; PLAYERON e: the player rides that one
.macro PLAYERON e
    ldr w0, [\e, #EN_ID]
    MOV32 w1, 0x7fffffff
    bl _veh_link
    ADR x9, _veh_ride
    ldr w10, [\e, #EN_ID]
    str w10, [x9, #VR_ID]
.endm
.macro TOWER
    bl tower
    ADR x9, towered
    ldp x19, x20, [x9]
    ldp x21, x22, [x9, #16]
.endm
.macro PHEALTH name, bits
    ADR x9, _sv_vit
    ldr w9, [x9, #VT_HEALTH]
    MOV32 w10, \bits
    EQ "\name", w9, w10
.endm
Ttower:
    ENTER
    GIVE "minecraft:iron_spear", "[enchantments={'minecraft:fire_aspect':1}]"
    TOWER
    PIG x23, 0                          ; a bystander
    CHARGE x19, 0, 0
    HEALTH "who rides along is spared", x22, 10
    HEALTH "a bystander is not, at the speed of the lowest", x23, 3
    PHEALTH "nor the player on foot", 0x41500000
    TOWER
    PLAYERON x20
    CHARGE x19, 0, 0
    PHEALTH "the player on the same mount", 0x41a00000
    bl _veh_reset
    TOWER
    PLAYERON x21
    CHARGE x19, 0, 0
    PHEALTH "or further down", 0x41a00000
    bl _veh_reset
    TOWER
    PIG x23, 0
    PLAYERON x23
    ldr d0, [x21, #EN_POS+16]           ; one block a second: 2.2 throw the player off
    LFD d1, 0x3fa999999999999a
    fsub d0, d0, d1
    str d0, [x21, #EN_PREV+16]
    CHARGE x19, 0, 0
    PHEALTH "on another one: 3 + 0", 0x41880000
    bl _veh_reset
    TOWER                               ; a mob throws a mob off
    PIG x23, 0
    FARPIG x24
    LINK x24, x23
    CHARGE x19, 0, 0
    ldr w0, [x23, #EN_ID]
    bl _veh_of
    EQ "a zombie throws a pig off", w0, #0
    BESIDE "which stands beside what it rode", x23, x24
    bl _veh_reset
    ; the half second after another blow
    bl clear
    mov w0, #T_ZOMBIE
    LFD d2, 0x401a000000000000
    bl mob
    mov x19, x0
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:generic"
    bl _reg_find
    mov w1, w0
    ADR x0, _sv_vit
    fmov s0, #8.0
    mov x2, #0
    bl _vit_hurt
    EQ "the blow before", w0, #1
    ADR x9, pl
    str xzr, [x9, #PL_VEL+16]
    CHARGE x19, 0, V5
    PHEALTH "swallowed", 0x41400000
    ADR x9, _sv_vit
    ldr w9, [x9, #VT_FIRE]
    cmp w9, #0
    IS le, "and no fire", x9
    ADR x9, pl
    ldr d0, [x9, #PL_VEL+16]
    fcmp d0, #0.0
    IS gt, "but a push"
    LEAVE

; fight(w0 T_*, cstr spear, w2 ticks): the mob ten blocks away and the player, who stands still -> w0 how often it hit, w1 ticks
; its spear was down, w2 how often it was put away, d0 how far it went from the player after it had been within two blocks
fight:
    ENTER
    mov w19, w0
    mov w26, w2
    mov x20, x1
    bl clear
    ADR x0, _sv_inv
    mov x1, x20
    CSTR x2, ""
    bl give
    mov w0, w19
    LFD d2, 0x4033000000000000          ; 19
    bl mob
    mov x19, x0
    ldr w9, [x19, #E_PF]
    and w9, w9, #~PF_NOAI
    str w9, [x19, #E_PF]
    ADR x0, _sv_inv
    bl _item_clear
    mov w20, #0
    mov w21, #0
    mov w22, #0
    mov w23, #0
    movi d8, #0
    mov w24, #0                         ; it was near
1:  ADR x9, _sv_vit
    stp wzr, wzr, [x9, #VT_INVUL]
    fmov s0, #20.0
    str s0, [x9, #VT_HEALTH]
    bl _al_player
    ADR x0, _lvl_main
    bl _ent_tick_all
    ADR x0, _lvl_main
    ldr x9, [x0, #LVL_TIME]
    add x9, x9, #1
    str x9, [x0, #LVL_TIME]
    ADR x9, _sv_vit
    ldr s0, [x9, #VT_HEALTH]
    fmov s1, #20.0
    fcmp s0, s1
    cset w9, mi
    add w20, w20, w9
    ldr x9, [x19, #EN_AI]
    ldr w9, [x9, #AI_USING]
    cmp w9, #0
    cset w10, gt
    add w21, w21, w10
    cmp w10, w23
    cset w11, lo
    add w22, w22, w11
    mov w23, w10
    LFD d2, 0x4021000000000000
    ldr d0, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS+16]
    fsub d0, d0, d2
    fsub d1, d1, d2
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fsqrt d0, d0
    fmov d1, #2.0
    fcmp d0, d1
    cset w9, mi
    orr w24, w24, w9
    cbz w24, 2f
    fmaxnm d8, d8, d0
2:  subs w26, w26, #1
    b.ne 1b
    mov w0, w20
    mov w1, w21
    mov w2, w22
    fmov d0, d8
    LEAVE
Tfight:
    ENTER
    mov w0, #T_ZOMBIE
    ADR x1, Kiron
    mov w2, #700
    bl fight
    mov w19, w0
    mov w20, w1
    mov w21, w2
    fmov d1, #5.0
    fcmp d0, d1
    IS gt, "it runs past and turns: five blocks away at least"
    cmp w19, #0
    IS gt, "a zombie's charge hits", x19
    cmp w20, #100
    IS gt, "its spear is down for long", x20
    cmp w21, #0
    IS gt, "and is put up again", x21
    mov w0, #T_PIGLIN
    ADR x1, Kgold
    mov w2, #280                        ; then it would be a zombie
    bl fight
    mov w19, w0
    mov w20, w1
    fmov d1, #5.0
    fcmp d0, d1
    IS gt, "and it runs off too"
    cmp w19, #0
    IS gt, "a piglin's", x19
    cmp w20, #20
    IS gt, "down", x20
    LEAVE

; ---------------------------------------------------------------- the real tick
; run(w0 PL_INPUT, w1 ticks) -> x0 the pig, d0 the speed in the tick in which it was hit
run:
    ENTER
    mov w20, w0
    mov w21, w1
    bl clear
    LFD d0, 0x4021000000000000
    LFD d2, 0x4034800000000000          ; 20.5
    LFD d1, 0xc04e000000000000
    ADR x0, _lvl_main
    ADR x9, t_ids
    ldr w1, [x9, #T_PIG]
    bl _ent_spawn
    mov x19, x0
    bl still
    ADR x9, pl                          ; ten degrees down: at the pig from four blocks on
    fmov s0, #10.0
    str s0, [x9, #PL_PITCH]
    bl begin
    movi d8, #0
1:  ADR x0, pl
    str w20, [x0, #PL_INPUT]
    bl _player_tick
    bl _sv_tick
    ADR x0, _lvl_main
    ldr x9, [x0, #LVL_TIME]
    add x9, x9, #1
    str x9, [x0, #LVL_TIME]
    ldr s0, [x19, #EN_HEALTH]
    fmov s1, #10.0
    fcmp s0, s1
    b.eq 2f
    ADR x9, pl
    ldr d0, [x9, #PL_POS+16]
    ldr d1, [x9, #PL_PREV+16]
    fsub d8, d0, d1
    b 3f
2:  subs w21, w21, #1
    b.ne 1b
3:  mov x0, x19
    fmov d0, d8
    LEAVE
Treal:
    ENTER
    GIVE "minecraft:iron_spear", ""
    mov w0, #IN_FWD
    mov w1, #42
    bl run
    mov x19, x0
    ADR x9, pl
    ldr d0, [x9, #PL_POS+16]
    fmov d1, #16.0
    fcmp d0, d1
    IS gt, "walked up to it"
    HEALTH "walking stabs nobody", x19, 10
    mov w0, #(IN_FWD | IN_SPRINT)
    mov w1, #42
    bl run
    mov x19, x0
    fmov d1, #20.0
    fmul d0, d0, d1
    fmov d8, d0
    LFD d1, 0x4016000000000000          ; 5.5
    fcmp d0, d1
    IS gt, "a sprint with the spear down"
    LFD d1, 0x3fef838b8c811c17          ; cos 10 degrees: only what goes along the view counts
    fmul d0, d8, d1
    LFD d1, 0x3fee666660000000          ; 0.95f
    fmul d0, d0, d1
    frintm d0, d0
    fmov d1, #9.0
    fsub d1, d1, d0
    ldr s0, [x19, #EN_HEALTH]
    fcvt d0, s0
    fcmp d0, d1
    IS eq, "hurts by its speed"
    LEAVE

.globl _spear_test
_spear_test:
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init                     ; opens the pack
    cbz w0, 1f
    CSTR x0, "spear: SKIP, no build/pack/26.4.1.pack"
    bl _puts
    mov w0, #0
    LEAVE
1:  bl _jm_init
    bl _dm_init
    bl _name_init
    bl _sv_init
    cbnz w0, 8f
    ADR x0, _spawn_biome_fn
    bl _gen_biome_hook
    bl _al_init
    cbz w0, 11f
8:  CSTR x0, "the data pack is not complete"
    bl _rt_panic
11: bl _book_init
    ADR x20, layer
    ADR x21, layers
2:  mov x0, x21
    bl _st_find
    str w0, [x20], #4
    mov x0, x21
    bl _strlen
    add x21, x21, x0
    add x21, x21, #1
    ADR x9, layer+16
    cmp x20, x9
    b.lo 2b
    ADR x20, t_ids
    CSTR x0, "minecraft:pig"
    bl _ent_find
    str w0, [x20, #T_PIG]
    CSTR x0, "minecraft:zombie"
    bl _ent_find
    str w0, [x20, #T_ZOMBIE]
    CSTR x0, "minecraft:piglin"
    bl _ent_find
    str w0, [x20, #T_PIGLIN]
    CSTR x0, "minecraft:ender_dragon"
    bl _ent_find
    str w0, [x20, #T_DRAGON]
    CSTR x0, "minecraft:end_crystal"
    bl _ent_find
    str w0, [x20, #T_CRYSTAL]
    CSTR x0, "minecraft:wind_charge"
    bl _ent_find
    str w0, [x20, #T_WIND]
    CSTR x0, "minecraft:breeze_wind_charge"
    bl _ent_find
    str w0, [x20, #T_BREEZEWIND]
    CSTR x0, "minecraft:fireball"
    bl _ent_find
    str w0, [x20, #T_FIREBALL]
    CSTR x0, "minecraft:arrow"
    bl _ent_find
    str w0, [x20, #T_ARROW]
    CSTR x0, "minecraft:stone"
    bl _st_find
    str w0, [x20, #T_STONE]
    bl land
    ADR x19, _lvl_main
    ldr w9, [x19, #LVL_FLAGS]           ; there is a sky
    orr w9, w9, #1
    str w9, [x19, #LVL_FLAGS]
    bl light
    ADR x0, pl
    LFD d0, 0x4021000000000000
    LFD d1, 0xc04e000000000000
    fmov d2, d0
    bl _player_init
    ADR x0, pl
    ADR x1, _lvl_main
    bl _sv_enter
    MOV32 w9, 18000                     ; night: nobody burns
    str x9, [x19, #LVL_DAYTIME]
    mov w9, #2
    str w9, [x19, #LVL_DIFFICULTY]
    mov x0, x19
    bl _al_darken
    ADR x9, _ai_world
    mov w10, #AWF_GRIEF
    mov w11, #-63
    stp w10, w11, [x9]
    str w0, [x9, #AW_DARKEN]
.irp t, Tkinds, Tcharge, Treach, Thands, Tjab, Tswallow, Tseveral, Tdragon, Tshots, Tlunge, Tmob, Ttower, Tfight, Treal
    CSTR x0, "\t"
    bl _puts
    mov x0, #0
    bl _fflush
    bl \t
.endr
    mov x0, #0
    bl _fflush
    CSTR x0, "spear"
    bl _t_done
    LEAVE
