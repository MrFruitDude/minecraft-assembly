; mace.s with the real vitals, combat, item, pack and NBT modules over the stub level and entities:
;   tools/t.sh mace combat vitals item pack rng jmath nbt json        (combat.s and vitals.s with the mace patches)
; The numbers were worked out in Python from the rules in items/mace.rs, enchant_effects.rs and health.rs. SKIP without a pack.
.include "test.inc"
.include "test/stub_vitals.s"
.include "stats.inc"
.set XC_PLAYER, 32
.set XC_KNOCK, 72
.set XC_SPARE, 80
.set XP_PUSH, 48
.set T_ITEMS, 40                        ; entity.s: G_ITEMS, G_INV, E_KBRES
.set T_INV, 256
.set T_KBRES, 776
.zerofill __DATA,__common,_ent_g,8704,4
.globl _ent_g
.zerofill __DATA,__common,_blk_fx,256,3
.globl _blk_fx
.zerofill __DATA,__common,_xpl_cb,8,3
.globl _xpl_cb
.zerofill __DATA,__bss,cb,96,4
.zerofill __DATA,__bss,cbp,96,4
.zerofill __DATA,__bss,near2,EN_SIZE*4,4
.zerofill __DATA,__bss,blast,64,4       ; calls, flags, power, knock, centre, what set it off, spare
.data
.p2align 3
.globl _passive_player_uuid
_passive_player_uuid: .quad 0x1122334455667788, 0x99aabbccddeeff00

; _explode(LVL*, w1 flags, x2 who, XC*, d0-d2, s3): keeps what it was given, and pushes the player by (1, 2, 3)
FN _explode
    ADR x9, blast
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w1, [x9]
    ldr s4, [x3, #XC_KNOCK]
    stp s3, s4, [x9, #8]
    stp d0, d1, [x9, #16]
    str d2, [x9, #32]
    ldr x10, [x3, #XC_SPARE]
    stp x2, x10, [x9, #40]
    ldr x10, [x3, #XC_PLAYER]
    cbz x10, 1f
    fmov d0, #1.0
    fmov d1, #2.0
    fmov d2, #3.0
    stp d0, d1, [x10, #XP_PUSH]
    str d2, [x10, #XP_PUSH+16]
1:  ret

FN _main
    ENTER 0
    ADR x19, vt
    ADR x20, pl
    ADR x21, _stub_level
    ADR x22, iv
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP: no build/pack/26.4.1.pack\n"
    bl _printf
    b 9f
1:  mov w0, #42
    bl _vit_seed
    mov x0, x19
    CKCALL _vit_init
    mov w0, #SEC_ITEMS
    mov x1, #0
    bl _pack_sec
    ADR x9, _ent_g
    str x0, [x9, #T_ITEMS]
    str x22, [x9, #T_INV]
    ADR x9, _xpl_cb
    ADR x10, cb
    str x10, [x9]
    ADR x9, cbp
    str x9, [x10, #XC_PLAYER]
    bl Bonus
    bl Hit
    bl Push
    bl Burst
    bl Winds
    bl Sorting
    bl Breach
    bl Blow
    bl RecordedSmash
    bl RecordedBreach
9:  CSTR x0, "mace"
    bl _t_done
    LEAVE

; Fell(d0): fell that many blocks up to now, and hangs at y 60 in the air
.macro FELL n
    DK d0, \n
    bl Fell
.endm
Fell:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    DK d1, 60.0
    fadd d0, d0, d1
    str d0, [x20, #PL_PREV+8]
    FLAGS 0
    TICKS 1
    SETI VT_ATKSTR, 100
    ldp x29, x30, [sp], #16
    ret
; Ready(): a fresh player with a mace, a zombie on the ground 2 blocks ahead
Ready:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Fresh
    ITEM 0, mace, 1
    fmov d0, #0.5
    fmov d1, #2.5
    bl Foe
    ADR x9, foe
    mov w10, #(EF2_ALIVE|EF2_GROUND)
    str w10, [x9, #EN_FLAGS]
    ldp x29, x30, [sp], #16
    ret
.macro BONUS name, want
    mov x0, x22
    mov x1, x20
    CKCALL _mace_bonus
    NEAR "\name", \want
.endm
.macro ISTYPE name, want                ; the type of a blow whose usual one is 77
    mov x0, x22
    mov x1, x20
    mov w2, #77
    CKCALL _mace_type
    mov w23, w0
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:mace_smash"
    bl _reg_find
    cmp w23, w0
    cset w23, eq
    IS "\name", w23, \want
.endm
.macro BFALL n, want
    bl Ready
    FELL \n
    BONUS "fell \n", \want
.endm
Bonus:
    BEGIN
    BFALL 1.5, 0.0
    BFALL 1.6, 6.4
    BFALL 3.0, 12.0
    BFALL 5.0, 16.0
    BFALL 8.0, 22.0
    BFALL 10.0, 24.0
    ISTYPE "a smash", 1
    ENCH 0, density, 3
    BONUS "Density III from 10", 39.0
    ENCH 0, density, 5
    bl _vit_fall_reset
    BONUS "no fall", 0.0
    ISTYPE "no smash", 0
    FELL 20.5
    BONUS "Density V from 20.5", 85.75
    ldr w9, [x20, #PL_FLAGS]
    orr w9, w9, #(1<<27)
    str w9, [x20, #PL_FLAGS]
    BONUS "gliding", 0.0
    ISTYPE "gliding, no smash", 0
    bl Ready
    ITEM 0, diamond_axe, 1
    FELL 10.0
    BONUS "an axe", 0.0
    ISTYPE "an axe is no smash", 0
    mov x0, #0
    mov x1, x20
    CKCALL _mace_bonus
    NEAR "nothing in the hand", 0.0
    END

.macro SMASH
    mov x0, x20
    mov x1, x21
    ADR x2, foe
    mov x3, x22
    CKCALL _mace_hit
.endm
.macro CALLS name, sounds, events
    ADR x9, _stub_calls
    ldp w23, w24, [x9, #4]
    IS "\name: sounds", w23, \sounds
    IS "\name: events", w24, \events
.endm
.macro IMPULSE name, y, on, grace
    bl _vit_impulse_at
    ldr d0, [x0]
    ldp w23, w24, [x0, #8]
    NEARD "\name y", \y
    IS "\name on", w23, \on
    IS "\name grace", w24, \grace
.endm
.macro NOIMPULSE
    bl _vit_impulse_at
    stp xzr, xzr, [x0]
.endm
Hit:
    BEGIN
    bl Ready
    FELL 10.0
    NOIMPULSE
    SMASH
    ldr d0, [x20, #PL_VEL+8]
    NEARD "hangs in the air", 0.009999999776482582
    IMPULSE "a smash", 60.0, 1, 40
    CALLS "a smash", 1, 1
    ; an earlier start further down stays, one above does not; more grace than 40 stays
    bl _vit_impulse_at
    DK d0, 50.0
    str d0, [x0]
    mov w9, #90
    str w9, [x0, #12]
    SMASH
    IMPULSE "a lower start", 50.0, 1, 90
    bl _vit_impulse_at
    DK d0, 75.0
    str d0, [x0]
    SMASH
    IMPULSE "a higher start", 60.0, 1, 90
    ; no fall: nothing
    bl Ready
    NOIMPULSE
    SMASH
    CALLS "no smash", 0, 0
    IMPULSE "no smash", 0.0, 0, 0
    ldr d0, [x20, #PL_VEL+8]
    NEARD "no smash falls on", 0.0
    END

; Near(w0 i, d0-d2 from the victim): a copy of the victim there, and _ent_in_box answers with the victim and i+1 of them. -> x0 it
Near:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp d0, d1, [sp, #16]
    str d2, [sp, #32]
    str w0, [sp, #40]
    mov w9, #EN_SIZE
    ADR x10, near2
    umaddl x0, w0, w9, x10
    ADR x1, foe
    mov x2, #EN_SIZE
    bl _memcpy
    ldp d0, d1, [sp, #16]
    ldr d2, [sp, #32]
    ldp d3, d4, [x0, #EN_POS]
    ldr d5, [x0, #EN_POS+16]
    fadd d0, d3, d0
    fadd d1, d4, d1
    fadd d2, d5, d2
    stp d0, d1, [x0, #EN_POS]
    str d2, [x0, #EN_POS+16]
    ldr w9, [sp, #40]
    ADR x10, _sv_ents
    ADR x11, foe
    str x11, [x10]
    add x10, x10, #8
    str x0, [x10, w9, uxtw #3]
    add w9, w9, #2
    ADR x10, _sv_nents
    str w9, [x10]
    ldp x29, x30, [sp], #48
    ret
.macro NEARBY i, x, y, z
    DK d0, \x
    DK d1, \y
    DK d2, \z
    mov w0, #\i
    bl Near
.endm
.macro VEL name, i, x, y, z
    ADR x23, near2+\i*EN_SIZE
    ldr d0, [x23, #EN_VEL]
    NEARD "\name x", \x
    ldr d0, [x23, #EN_VEL+8]
    NEARD "\name y", \y
    ldr d0, [x23, #EN_VEL+16]
    NEARD "\name z", \z
.endm
.macro TYPED i, name
    CSTR x0, "minecraft:\name"
    bl _ent_find
    ADR x9, near2+\i*EN_SIZE
    str w0, [x9, #EN_TYPE]
.endm
.macro SPARED name, i
    VEL "\name", \i, 0.0, 0.0, 0.0
.endm
Push:
    BEGIN
    bl Ready
    FELL 4.0
    NEARBY 0, 2.0, 0.0, 0.0
    NEARBY 1, 0.0, 0.0, 3.6
    NEARBY 2, 0.0, 0.0, 0.0
    SMASH
    VEL "2 blocks away", 0, 1.0499999821186066, 0.699999988079071, 0.0
    SPARED "3.6 blocks away", 1
    VEL "in the victim", 2, 0.0, 0.699999988079071, 0.0
    ADR x9, foe
    ldr d0, [x9, #EN_VEL+8]
    NEARD "not the victim", 0.0
    ; from more than 5 blocks, twice; a resistance of a half takes half of it
    bl Ready
    FELL 6.0
    NEARBY 0, 0.0, 1.0, -1.5
    NEARBY 1, 1.0, 0.0, 1.0
    fmov s0, #0.5
    str s0, [x0, #T_KBRES]
    SMASH
    VEL "heavy", 0, 0.0, 0.699999988079071, -1.977046408586534
    VEL "half resisting", 1, 1.0324115963251764, 0.699999988079071, 1.0324115963251764
    ; who is spared: the player's wolf, an allay with a friend, a marker, the dragon, the dead. Somebody else's wolf is not
    bl Ready
    FELL 4.0
    NEARBY 0, 2.0, 0.0, 0.0
    TYPED 0, wolf
    mov w10, #66
    str w10, [x9, #EN_DATA0+8]
    ADR x10, _passive_player_uuid
    ldp x10, x11, [x10]
    str x10, [x9, #EN_EXTRA]
    str x11, [x9, #EN_EXTRA+8]
    NEARBY 1, 2.0, 0.0, 0.0
    TYPED 1, wolf
    mov w10, #66
    str w10, [x9, #EN_DATA0+8]
    NEARBY 2, 2.0, 0.0, 0.0
    TYPED 2, allay
    mov w10, #1
    str w10, [x9, #EN_EXTRA+76]
    NEARBY 3, 2.0, 0.0, 0.0
    TYPED 3, armor_stand
    mov w10, #1
    str w10, [x9, #EN_EXTRA+76]
    SMASH
    SPARED "my wolf", 0
    VEL "a stranger's wolf", 1, 1.0499999821186066, 0.699999988079071, 0.0
    SPARED "an allay's friend", 2
    SPARED "a marker", 3
    bl Ready
    FELL 4.0
    NEARBY 0, 2.0, 0.0, 0.0
    TYPED 0, ender_dragon
    NEARBY 1, 2.0, 0.0, 0.0
    str wzr, [x0, #EN_FLAGS]
    NEARBY 2, 2.0, 0.0, 0.0
    MOV32 w10, (EF2_ALIVE|EF2_REMOTE)
    str w10, [x0, #EN_FLAGS]
    NEARBY 3, 2.0, 0.0, 0.0
    TYPED 3, armor_stand
    SMASH
    SPARED "the dragon", 0
    SPARED "the dead", 1
    SPARED "a server's", 2
    VEL "a plain stand", 3, 1.0499999821186066, 0.699999988079071, 0.0
    END

.macro AFTER
    ADR x9, blast
    str wzr, [x9]
    mov x0, x20
    mov x1, x21
    mov x2, x22
    CKCALL _mace_after
.endm
.macro ISFALL name, want
    bl _vit_fall
    NEARD "\name", \want
.endm
.macro BLASTS name, want
    ADR x9, blast
    ldr w23, [x9]
    IS "\name", w23, \want
.endm
.macro WB level, knock
    bl Ready
    ENCH 0, wind_burst, \level
    FELL 6.0
    AFTER
    BLASTS "Wind Burst \level", 1
    ldr s0, [x9, #12]
    NEAR "Wind Burst \level pushes", \knock
.endm
Burst:
    BEGIN
    WB 1, 1.2
    ADR x9, blast
    ldr w23, [x9, #4]
    IS "trigger, wind, blocklike", w23, 2179
    ldr s0, [x9, #8]
    NEAR "radius", 3.5
    ADR x9, blast
    ldr d0, [x9, #24]
    NEARD "at the feet", 60.0
    ADR x9, blast
    ldp x23, x24, [x9, #40]
    orr x23, x23, x24
    cmp x23, #0
    cset w23, eq
    IS "set off by nobody", w23, 1
    ldr d0, [x20, #PL_VEL]
    NEARD "pushed x", 1.0
    ldr d0, [x20, #PL_VEL+16]
    NEARD "pushed z", 3.0
    ISFALL "the fall is over", 0.0
    ADR x9, cbp
    ldr d0, [x9, #XP_PUSH]
    NEARD "the game's own push is left alone", 0.0
    WB 2, 1.75
    WB 3, 2.2
    WB 4, 2.55
    ; exactly 1.5 bursts, but is no smash
    bl Ready
    ENCH 0, wind_burst, 1
    FELL 1.5
    AFTER
    BLASTS "from 1.5", 1
    ISFALL "no smash keeps the fall", 1.5
    bl Ready
    ENCH 0, wind_burst, 1
    FELL 1.4
    AFTER
    BLASTS "from 1.4", 0
    bl Ready
    ENCH 0, wind_burst, 1
    FELL 6.0
    ldr w9, [x20, #PL_FLAGS]
    orr w9, w9, #PF_FLY
    str w9, [x20, #PL_FLAGS]
    AFTER
    BLASTS "flying", 0
    bl Ready
    FELL 6.0
    AFTER
    BLASTS "without it", 0
    ISFALL "a smash without it", 0.0
    bl Ready
    ITEM 0, diamond_axe, 1
    FELL 6.0
    AFTER
    ISFALL "an axe", 6.0
    END

.macro WIND own, y
    mov w0, #\own
    DK d0, \y
    CKCALL _wind_player
.endm
Winds:
    BEGIN
    bl Fresh
    NOIMPULSE
    WIND 1, 64.5
    IMPULSE "own charge", 64.5, 1, 40
    WIND 0, 70.0
    IMPULSE "a stranger's", 64.5, 1, 0
    END

.section __TEXT,__const
.p2align 2
cells:  .long 1,5,5,9, -2,7,7,8, 1,5,-5,7, 1,4,9,6, -2,7,6,5
sorted: .long -2,7,6,5, -2,7,7,8, 1,4,9,6, 1,5,-5,7, 1,5,5,9
.zerofill __DATA,__bss,list,80,4
.text
Sorting:
    BEGIN
    ADR x0, list
    ADR x1, cells
    mov x2, #80
    bl _memcpy
    ADR x0, list
    mov w1, #5
    CKCALL _wind_sort
    ADR x0, list
    ADR x1, sorted
    mov x2, #80
    bl _memcmp
    IS0 "by x, y, z", 0
    END

.macro CUT name, type, who, share, want
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:\type"
    bl _reg_find
    mov x1, \who
    FK s0, \share
    CKCALL _breach_cut
    NEAR "\name", \want
.endm
.macro ARMOR name, who, direct, armor, tough, want
    ADR x0, \who
    mov x1, \direct
    FK s0, 10.0
    FK s1, \armor
    FK s2, \tough
    CKCALL _breach_armor
    NEAR "\name", \want
.endm
Breach:
    BEGIN
    bl Ready
    CUT "no Breach", player_attack, #1, 0.6, 0.6
    ENCH 0, breach, 4
    CUT "Breach IV", player_attack, #1, 0.7, 0.1
    CUT "a smash", mace_smash, #1, 0.8, 0.2
    CUT "Thorns", thorns, #1, 0.7, 0.1
    CUT "not below nothing", player_attack, #1, 0.3, 0.0
    CUT "an arrow", arrow, #1, 0.7, 0.7
    ADR x23, foe
    CUT "a zombie", player_attack, x23, 0.7, 0.7
    CUT "nobody", player_attack, #0, 0.7, 0.7
    ITEM 0, dirt, 1
    mov w9, #3
    str w9, [x22, #IV_SELECTED]
    CUT "an empty hand", player_attack, #1, 0.7, 0.7
    ; the player's armor against what a mob holds
    ARMOR "a mob without a weapon", foe, #0, 20.0, 8.0, 3.0
    ITEM 5, mace, 1
    ENCH 5, breach, 4
    ADR x9, foe
    ldp q0, q1, [x22, #5*SK_SIZE]
    stp q0, q1, [x9, #EN_EQUIP]
    ARMOR "Breach IV against 20", foe, #0, 20.0, 8.0, 9.0
    ADR x23, near2
    ARMOR "what it shot", foe, x23, 20.0, 8.0, 3.0
    ADR x23, foe
    ARMOR "itself", foe, x23, 20.0, 8.0, 9.0
    ADR x9, foe
    movi v0.16b, #0
    stp q0, q0, [x9, #EN_EQUIP]
    END

; ---------------------------------------------------------------- Horizon's recordings, docs/FIXTURES2.md
; efx_smash.bin, 48 bytes: u32 kind, level, index, 0; f64 a; f64 out[3]. Kind 0: Density, the fall in a, the damage. Kind 1: a push
; with heavy 1 or 2 in level and the resistance in a, at the index-th offset, of who moves by (0.1, -0.2, 0.3)
RecordedSmash:
    ENTER 0
    CSTR x0, "build/fixtures2/efx_smash.bin"
    mov w1, #48
    mov w2, #72
    bl Recording
    cbz x0, 9f
    mov x23, x0
    mov x24, x1
    mov x25, #0
1:  bl Ready
    ldp w26, w27, [x23]
    cbnz w26, 3f
    cbz w27, 2f
    mov x0, x22
    CSTR x1, "minecraft:density"
    mov w2, w27
    bl _sv_ench
2:  ldr d0, [x23, #16]
    bl Fell
    mov x0, x22
    mov x1, x20
    CKCALL _mace_bonus
    fcvt d0, s0
    ldr d1, [x23, #24]
    fcmp d0, d1
    cset w0, eq
    CHECK "efx_smash damage", x25
    b 7f
3:  cmp w27, #1
    fmov d0, #4.0
    fmov d1, #6.0
    fcsel d0, d0, d1, eq
    bl Fell
    ldr w9, [x23, #8]
    ADR x10, offsets
    mov w11, #24
    umaddl x10, w9, w11, x10
    ldp d0, d1, [x10]
    ldr d2, [x10, #16]
    mov w0, #0
    bl Near
    ldr d0, [x23, #16]
    fcvt s0, d0
    str s0, [x0, #T_KBRES]
    DK d0, 0.1
    DK d1, -0.2
    stp d0, d1, [x0, #EN_VEL]
    DK d0, 0.3
    str d0, [x0, #EN_VEL+16]
    SMASH
    ADR x9, near2
    ldp x10, x11, [x9, #EN_VEL]
    ldr x12, [x9, #EN_VEL+16]
    ldp x13, x14, [x23, #24]
    ldr x15, [x23, #40]
    cmp x10, x13
    ccmp x11, x14, #0, eq
    ccmp x12, x15, #0, eq
    cset w0, eq
    CHECK "efx_smash push", x25
7:  add x25, x25, #1
    add x23, x23, #48
    cmp x23, x24
    b.lo 1b
    CSTR x0, "efx_smash.bin: %ld blows compared\n"
    mov x1, x25
    bl Told
9:  LEAVE
.section __TEXT,__const
.p2align 3
offsets: .double 0, 0, 0, 1, 0, 0, -1.5, 0.5, 2, 0, 3.4, 0, 2.5, 0, 2.5, 0, 0, -3.5
.text
.p2align 2

; efx_values.bin, 16 bytes: u32 kind, level; f32 start, result. Kind 3: Breach on what armor holds off, which Horizon then keeps
; between 0 and 1. Kind 2 is in the smashes above, 0 and 1 in t_enchfx.s
RecordedBreach:
    ENTER 0
    CSTR x0, "build/fixtures2/efx_values.bin"
    mov w1, #16
    mov w2, #46
    bl Recording
    cbz x0, 9f
    mov x23, x0
    mov x24, x1
    mov x25, #0
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:player_attack"
    bl _reg_find
    mov w28, w0
1:  ldp w9, w27, [x23]
    cmp w9, #3
    b.ne 7f
    bl Ready
    mov x0, x22
    CSTR x1, "minecraft:breach"
    mov w2, w27
    bl _sv_ench
    ldr s0, [x23, #8]
    mov w0, w28
    mov x1, #1
    CKCALL _breach_cut
    ldr s1, [x23, #12]
    movi d2, #0
    fmaxnm s1, s1, s2
    fcmp s0, s1
    cset w0, eq
    CHECK "efx_values breach", x25
    add x25, x25, #1
7:  add x23, x23, #16
    cmp x23, x24
    b.lo 1b
    CSTR x0, "efx_values.bin: %ld shares of armor compared\n"
    mov x1, x25
    bl Told
9:  LEAVE

; a whole attack
Blow:
    BEGIN
    bl Ready
    ENCH 0, density, 1
    FELL 10.0
    NOIMPULSE
    mov x0, x19
    mov x1, x20
    mov x2, x22
    mov x3, x21
    ADR x4, foe
    CKCALL _combat_attack
    IS0 "a smash lands", 1
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:mace_smash"
    bl _reg_find
    ADR x9, _sv_hit
    ldr w10, [x9, #8]
    cmp w0, w10
    cset w23, eq
    IS "as mace_smash", w23, 1
    ADR x9, _sv_hit
    ldr s0, [x9, #12]
    NEAR "a smash from 10 with Density I", 52.5     ; (6 + 24 + 5) * 1.5
    ldr w23, [x22, #SK_DAMAGE]
    IS "it wears", w23, 1
    ISFALL "the fall is over", 0.0
    IMPULSE "an attack", 60.0, 1, 40
    bl Ready
    mov w9, #PF_GROUND
    str w9, [x20, #PL_FLAGS]
    SETI VT_ATKSTR, 100
    mov x0, x19
    mov x1, x20
    mov x2, x22
    mov x3, x21
    ADR x4, foe
    CKCALL _combat_attack
    ADR x9, _sv_hit
    ldr s0, [x9, #12]
    NEAR "from the ground", 6.0
    END
