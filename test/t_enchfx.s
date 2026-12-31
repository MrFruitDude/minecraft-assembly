; enchfx.s with the real vitals, combat, item, pack and NBT modules over the stub level and entities:
;   tools/t.sh enchfx combat vitals item pack rng jmath nbt json
; The draws were worked out with a separate java.util.Random in Python, the rest by hand from the rules in enchant_effects.rs.
; Needs build/pack/26.4.1.pack; prints SKIP without it.
.include "test.inc"
.include "test/stub_vitals.s"
.include "stats.inc"
.set T_PF, 696                          ; entity.s E_PF
.set FX_UNOBSTRUCTED, 6                 ; blk.inc
.set T_INV, 256                         ; entity.s: G_INV
.set T_VIT, 248                         ; G_VIT
.zerofill __DATA,__common,_ent_g,8704,4
.globl _ent_g
.zerofill __DATA,__common,_blk_fx,256,3
.globl _blk_fx
.zerofill __DATA,__bss,efx,16,3         ; the last _ent_add_effect: effect, amplifier, ticks, calls
.zerofill __DATA,__bss,posts,4,2
.zerofill __DATA,__bss,dice,64,4
.zerofill __DATA,__bss,sw,64,4
.zerofill __DATA,__bss,sv,64,4

FN _ent_add_effect
    ADR x9, efx
    stp w1, w2, [x9]
    ldr w10, [x9, #12]
    add w10, w10, #1
    stp w3, w10, [x9, #8]
    mov w0, #1
    ret
FN _ge_post
    ADR x9, posts
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
.zerofill __DATA,__bss,horn,64,4        ; _se_start: calls, event, category, volume; _srv_horn: calls, event, volume; dings, whom
FN _se_start
    ADR x9, horn
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w0, [x9]
    str w1, [x9, #8]
    str s3, [x9, #12]
    mov w0, #7
    ret
FN _srv_horn
    ADR x9, horn
    ldr w10, [x9, #16]
    add w10, w10, #1
    stp w10, w0, [x9, #16]
    str s0, [x9, #24]
    ret
FN _srv_ding
    ADR x9, horn
    ldr w10, [x9, #28]
    add w10, w10, #1
    stp w10, w0, [x9, #28]
    ret
.data
.p2align 2
.globl _xpl_player_id
_xpl_player_id: .long 0x7fffffff
.text
.p2align 2
; in the way at x = 2, z = 0 only
blocked:
    cmp w1, #2
    ccmp w3, #0, #0, eq
    cset w0, ne
    ret

; /attribute, as gamecmd.s: adds what the test says to the base: a number, an amount
.zerofill __DATA,__bss,told,16,3
FN _gc_attr
    ADR x9, told
    ldr w10, [x9]
    cmp w10, w0
    b.ne 1f
    ldr d1, [x9, #8]
    fadd d0, d0, d1
1:  ret
FN _gc_attr_mob
    mov w0, w1
    b _gc_attr

; animal_land_cube.s: what the block in a cube gives it
FN _cube_blast
    fmov d0, #0.25
    ret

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
    bl Mending
    bl Thorns
    bl Weapons
    bl Stew
    bl Frost
    bl Horns
    bl Arrows
    bl RecordedImpaling
    bl Attributes
    bl MobAttributes
9:  CSTR x0, "enchfx"
    bl _t_done
    LEAVE

.macro WORN slot, points
    mov w9, #\points
    str w9, [x22, #(\slot*SK_SIZE+SK_DAMAGE)]
.endm
.macro ISWORN name, slot, points
    ldr w23, [x22, #(\slot*SK_SIZE+SK_DAMAGE)]
    IS "\name", w23, \points
.endm
.macro SEED lr, n
    \lr
    mov x1, #\n
    bl _lr_seed
.endm
.macro DICE
    ADR x0, dice
.endm
.macro LEVELDICE
    add x0, x21, #LVL_RNG
.endm
.macro FOEDICE
    ADR x0, foe
    add x0, x0, #EN_RNG
.endm
; the state of a random, against the number of draws taken from a seed
.macro DREW name, lr, seed, n
    \lr
    ldr x23, [x0]
    ADR x0, sv
    mov x1, #\seed
    bl _lr_seed
    mov w24, #\n
    cbz w24, 5f
4:  ADR x0, sv
    bl _lr_int
    subs w24, w24, #1
    b.ne 4b
5:  ADR x0, sv
    ldr x9, [x0]
    cmp x9, x23
    cset w0, eq
    CHECK "\name", x23
.endm
.macro MEND name, amount, want
    mov x0, x22
    ldr w1, =\amount
    ADR x2, dice
    CKCALL _mend_xp
    IS0 "\name", \want
.endm

Mending:
    BEGIN
    bl Fresh
    ITEM 0, iron_sword, 1
    WORN 0, 50
    SEED DICE, 1
    MEND "nothing has Mending", 10, 10
    ISWORN "nothing repaired", 0, 50
    DREW "nothing drawn", DICE, 1, 0
    ENCH 0, mending, 1
    WORN 0, 50
    MEND "all of it into the sword", 10, 0
    ISWORN "two points each", 0, 30
    DREW "one draw for one candidate", DICE, 1, 1
    WORN 0, 5
    MEND "what is left over: 10 - 5 * 10 / 20", 10, 8
    ISWORN "whole again", 0, 0
    MEND "an undamaged one takes nothing", 7, 7
    WORN 0, 1
    MEND "1 of 6 points costs 0 of 3", 3, 3
    ISWORN "for free", 0, 0
    MEND "none", 0, 0
    ; a stack in the hotbar that is not held does not count
    bl Fresh
    ITEM 1, iron_sword, 1
    ENCH 1, mending, 1
    WORN 1, 50
    MEND "not in the hand", 10, 10
    ; two of them, hand before boots: seed 1 draws 1, then only one is left
    bl Fresh
    ITEM 0, iron_sword, 1
    ENCH 0, mending, 1
    WORN 0, 100
    ITEM 36, iron_boots, 1
    ENCH 36, mending, 1
    WORN 36, 4
    SEED DICE, 1
    MEND "boots, then the sword", 10, 0
    ISWORN "the boots", 36, 0
    ISWORN "8 left, 16 points", 0, 84
    DREW "two draws", DICE, 1, 2
    END

.macro HITBY type, direct, alive, name, blows
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:\type"
    bl _reg_find
    mov w3, w0
    bl _sv_reset
    SEED LEVELDICE, 1
    SEED FOEDICE, 9
    mov x0, x22
    mov x1, x21
    ADR x2, foe
    mov x4, #\direct
    mov w5, #\alive
    stp x3, x4, [sp, #-32]!
    str x5, [sp, #16]
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:\type"
    bl _reg_find
    mov w3, w0
    ldr x5, [sp, #16]
    ldr x4, [sp, #8]
    add sp, sp, #32
    mov x0, x22
    mov x1, x21
    ADR x2, foe
    CKCALL _thorns_hit
    ADR x9, _sv_hits
    ldr w23, [x9]
    IS "\name", w23, \blows
.endm
.macro THORNY slot, item
    ITEM \slot, \item, 1
    ENCH \slot, thorns, 3
.endm
; TYPE name: the attacker is one
.macro TYPE name
    CSTR x0, "minecraft:\name"
    bl _ent_find
    ADR x9, foe
    str w0, [x9, #EN_TYPE]
.endm
.macro BLOW name, n, want
    ADR x9, _sv_hit
    ldr s0, [x9, #(\n*32+12)]
    NEAR "\name", \want
.endm
Thorns:
    BEGIN
    bl Fresh
    fmov d0, #0.5
    fmov d1, #2.5
    bl Foe
    HITBY mob_attack, 0, 1, "without Thorns", 0
    DREW "no roll", LEVELDICE, 1, 0
    ; seed 1: 0.73, 0.10, 0.41, 0.407 against 0.45
    THORNY 36, diamond_boots
    THORNY 37, diamond_leggings
    THORNY 38, diamond_chestplate
    THORNY 39, diamond_helmet
    HITBY mob_attack, 0, 1, "three of four pieces", 3
    DREW "a roll for each piece", LEVELDICE, 1, 4
    DREW "a draw for each blow", FOEDICE, 9, 3
    BLOW "first", 0, 3.9206462
    BLOW "second", 1, 2.0109236
    BLOW "third", 2, 4.0657439
    ISWORN "the boots did not", 36, 0
    ISWORN "leggings", 37, 2
    ISWORN "chestplate", 38, 2
    ISWORN "helmet", 39, 2
    ADR x9, _sv_hit
    ldr w23, [x9, #16]
    IS "by the player", w23, 1
    ldr w23, [x9, #8]
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:thorns"
    bl _reg_find
    cmp w0, w23
    cset w0, eq
    CHECK "with thorns", x23
    ; what answers
    HITBY arrow, 8, 1, "an arrow", 3
    HITBY trident, 8, 1, "a trident", 3
    HITBY fireball, 8, 1, "a fireball", 3
    HITBY wither_skull, 8, 1, "a skull", 3
    HITBY wither_skull, 8, 0, "a deadly skull", 0
    HITBY mob_projectile, 8, 1, "a bullet", 3
    HITBY spear, 0, 1, "a spear", 3
    HITBY thrown, 8, 1, "a snowball", 0
    HITBY sonic_boom, 0, 1, "a boom", 0
    HITBY explosion, 8, 1, "an explosion", 0
    HITBY thorns, 0, 1, "Thorns", 0
    HITBY indirect_magic, 0, 1, "a guardian's ray", 0
    TYPE evoker
    HITBY indirect_magic, 0, 1, "fangs", 3
    TYPE pufferfish
    HITBY mob_attack, 0, 1, "a pufferfish", 0
    TYPE ender_dragon
    HITBY mob_attack, 0, 1, "a dragon asks by itself", 0
    TYPE ravager
    HITBY mob_attack, 0, 1, "a bite", 3
    ADR x9, foe
    mov w10, #10
    str w10, [x9, #EN_DATA0+12]
    HITBY mob_attack, 0, 1, "a roar", 0
    ; a creative player's armor does not wear
    ADR x9, foe
    str wzr, [x9, #EN_DATA0+12]
    WORN 39, 0
    ADR x9, _ent_g
    mov w10, #4                         ; EPF_CREATIVE
    str w10, [x9, #272]
    HITBY mob_attack, 0, 1, "creative", 3
    ISWORN "no wear", 39, 0
    ADR x9, _ent_g
    str wzr, [x9, #272]
    ; the last use
    WORN 39, 362
    HITBY mob_attack, 0, 1, "and once more", 3
    ldr w23, [x22, #(39*SK_SIZE+SK_COUNT)]
    IS "the helmet broke", w23, 0
    END

; Horizon's recording, docs/FIXTURES2.md. efx_values.bin, 16 bytes: u32 kind, level; f32 start, result. Kind 0: Impaling on a cod,
; 1: on a zombie. Kinds 2 and 3 are in t_mace.s
RecordedImpaling:
    ENTER 0
    CSTR x0, "build/fixtures2/efx_values.bin"
    mov w1, #16
    mov w2, #46
    bl Recording
    cbz x0, 9f
    mov x23, x0
    mov x24, x1
    mov x25, #0
    CSTR x0, "minecraft:cod"
    bl _ent_find
    mov w27, w0
    CSTR x0, "minecraft:zombie"
    bl _ent_find
    mov w28, w0
1:  ldp w26, w2, [x23]
    cmp w26, #1
    b.hi 7f
    str w2, [sp, #-16]!
    ITEM 0, trident, 1
    ldr w2, [sp], #16
    mov x0, x22
    CSTR x1, "minecraft:impaling"
    bl _sv_ench
    cmp w26, #0
    csel w1, w27, w28, eq
    mov x0, x22
    CKCALL _ench_impaling
    ldp s1, s2, [x23, #8]
    fadd s0, s1, s0
    fcmp s0, s2
    cset w0, eq
    CHECK "efx_values impaling", x25
    add x25, x25, #1
7:  add x23, x23, #16
    cmp x23, x24
    b.lo 1b
    CSTR x0, "efx_values.bin: %ld blows of a trident compared\n"
    mov x1, x25
    bl Told
9:  LEAVE

.macro IMPALE name, level, type, want
    ITEM 0, trident, 1
    ENCH 0, impaling, \level
    CSTR x0, "minecraft:\type"
    bl _ent_find
    mov w1, w0
    mov x0, x22
    CKCALL _ench_impaling
    NEAR "\name", \want
.endm
Weapons:
    BEGIN
    bl Fresh
    IMPALE "Impaling I", 1, cod, 2.5
    IMPALE "Impaling V", 5, guardian, 12.5
    IMPALE "on land", 5, zombie, 0.0
    mov x0, #0
    mov w1, #1
    CKCALL _ench_impaling
    NEAR "a bare hand", 0.0
    fmov d0, #0.5
    fmov d1, #2.5
    bl Foe
    ITEM 0, iron_sword, 1
    ENCH 0, bane_of_arthropods, 4
    SEED FOEDICE, 5
    ADR x0, foe
    mov x1, x22
    CKCALL _bane_slow
    ADR x9, efx
    ldr w23, [x9, #12]
    IS "a zombie is not slowed", w23, 0
    TYPE spider
    ADR x0, foe
    mov x1, x22
    CKCALL _bane_slow
    ADR x9, efx
    ldr w23, [x9, #12]
    IS "a spider is", w23, 1
    ADR x9, efx
    ldr w23, [x9, #8]
    IS "35 ticks", w23, 35
    ADR x9, efx
    ldr w23, [x9, #4]
    IS "Slowness IV", w23, 3
    DREW "three draws", FOEDICE, 5, 3
    END

; Entry(x0 effect, w1 ticks or 0): one entry of the list in sw
Entry:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    ADR x0, sw
    mov x1, #0
    bl _nbtw_begin
    ADR x0, sw
    CSTR x1, "id"
    ldr x2, [sp, #16]
    bl _nbtw_string
    ldr w2, [sp, #24]
    cbz w2, 1f
    ADR x0, sw
    CSTR x1, "duration"
    bl _nbtw_int
1:  ADR x0, sw
    bl _nbtw_end
    ldp x29, x30, [sp], #32
    ret
Stew:
    BEGIN
    bl Fresh
    ITEM 0, suspicious_stew, 1
    mov x0, x19
    mov x1, x22
    CKCALL _stew_eat
    ISI "a plain stew", VT_NEFF, 0
    ADR x0, sw
    bl _nbtw_init
    ADR x0, sw
    CSTR x1, ""
    bl _nbtw_begin
    ADR x0, sw
    CSTR x1, "minecraft:suspicious_stew_effects"
    mov w2, #10
    mov w3, #3
    bl _nbtw_list
    CSTR x0, "minecraft:night_vision"
    mov w1, #100
    bl Entry
    CSTR x0, "minecraft:no_such_effect"
    mov w1, #100
    bl Entry
    CSTR x0, "minecraft:jump_boost"
    mov w1, #0
    bl Entry
    ADR x0, sw
    bl _nbtw_end
    ADR x9, sw
    ldp x1, x2, [x9]
    ADR x0, sv
    bl _nbtr_root
    IS0 "the list was built", 1
    mov x0, x22
    ADR x1, sv
    bl _item_comp_set
    mov x0, x19
    mov x1, x22
    CKCALL _stew_eat
    ISI "two effects", VT_NEFF, 2
    ISI "for 100 ticks", VT_EFF+EI_DUR, 100
    ISI "strength I", VT_EFF+EI_AMP, 0
    ISI "160 without a number", VT_EFF+EI_SIZE+EI_DUR, 160
    AMP jump_boost
    IS0 "jump boost", 0
    ADR x0, sw
    bl _nbtw_free
    END

; Pond(): water at y 59 from -8 to 8, a stone at (0, 59, 0) to stand on
Pond:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x23, x24, [sp, #16]
    str x25, [sp, #32]
    CSTR x0, "minecraft:water"
    bl _st_find
    mov w25, w0
    mov w23, #-8
1:  mov w24, #-8
2:  mov x0, x21
    mov w1, w23
    mov w2, #59
    mov w3, w24
    mov w4, w25
    mov w5, #3
    bl _lvl_set
    add w24, w24, #1
    cmp w24, #8
    b.le 2b
    add w23, w23, #1
    cmp w23, #8
    b.le 1b
    ldr x25, [sp, #32]
    ldp x23, x24, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
; Ice() -> w0 blocks of frosted ice there
Ice:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x23, x24, [sp, #16]
    stp x25, x26, [sp, #32]
    CSTR x0, "minecraft:frosted_ice"
    bl _st_find
    mov w25, w0
    mov w26, #0
    mov w23, #-8
1:  mov w24, #-8
2:  mov x0, x21
    mov w1, w23
    mov w2, #59
    mov w3, w24
    bl _lvl_get
    cmp w0, w25
    cinc w26, w26, eq
    add w24, w24, #1
    cmp w24, #8
    b.le 2b
    add w23, w23, #1
    cmp w23, #8
    b.le 1b
    mov w0, w26
    ldp x25, x26, [sp, #32]
    ldp x23, x24, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
.macro STEP landed, riding
    mov x0, x20
    mov x1, x21
    mov x2, x22
    mov w3, #\landed
    mov w4, #\riding
    CKCALL _frost_tick
.endm
.macro ICE name, want
    bl Ice
    IS0 "\name", \want
.endm
Frost:
    BEGIN
    bl Fresh
    bl _frost_enter
    bl Pond
    FLAGS PF_GROUND
    STEP 1, 0
    ICE "bare feet", 0
    mov x0, x22
    CKCALL _frost_immune
    IS0 "bare feet burn", 0
    ITEM 36, diamond_boots, 1
    ENCH 36, frost_walker, 1
    mov x0, x22
    CKCALL _frost_immune
    IS0 "these do not", 1
    FLAGS 0
    STEP 0, 0
    ICE "in the air", 0
    FLAGS PF_GROUND
    STEP 0, 0
    ICE "the boots were seen in the air already", 0
    STEP 1, 1
    ICE "riding", 0
    STEP 1, 0
    ICE "Frost Walker I on landing", 25
    ADR x9, posts
    ldr w23, [x9]
    IS "an event each", w23, 25
    bl Pond
    STEP 0, 0
    ICE "standing still", 0
    fmov d0, #1.5
    str d0, [x20, #PL_POS]
    STEP 0, 0
    ICE "the next block", 25
    ; other boots, at once; the edge of the disk counts from the feet, not from the block
    bl Pond
    ENCH 36, frost_walker, 2
    STEP 0, 0
    ICE "Frost Walker II, new on the feet", 45
    bl Pond
    BLOCK stone, 1, 60, 0
    BLOCK stone, 1, 59, 1
    CSTR x0, "minecraft:water[level=1]"
    bl _st_find
    mov w4, w0
    mov x0, x21
    mov w1, #0
    mov w2, #59
    mov w3, #0
    mov w5, #3
    bl _lvl_set
    ADR x9, _blk_fx
    ADR x10, blocked
    str x10, [x9, #8*FX_UNOBSTRUCTED]
    STEP 1, 0
    ICE "covered, stone, flowing, in the way", 41
    ; broken boots, newly worn
    bl Pond
    BLOCK air, 1, 60, 0
    WORN 36, 429
    STEP 0, 0
    ICE "broken boots", 0
    ; a spectator who comes back
    mov w9, #GM_SPECTATOR
    str w9, [x20, #PL_MODE]
    WORN 36, 0
    FLAGS 0
    STEP 0, 0
    str wzr, [x20, #PL_MODE]
    FLAGS PF_GROUND
    STEP 0, 0
    ICE "back from spectating", 44
    END

; Instrument(x0 cstr or 0, w1 1 = the instrument itself): what the stack in the hand says about its instrument
Instrument:
    ENTER 128
    mov x20, x0
    mov w21, w1
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "minecraft:instrument"
    mov x2, x20
    cbnz w21, 1f
    bl _nbtw_string
    b 2f
1:  bl _nbtw_begin
    mov x0, sp
    CSTR x1, "sound_event"
    mov x2, x20
    cmp w21, #2
    b.eq 3f
    bl _nbtw_string
    b 4f
3:  bl _nbtw_begin                      ; {sound_id: ...}
    mov x0, sp
    CSTR x1, "sound_id"
    mov x2, x20
    bl _nbtw_string
    mov x0, sp
    bl _nbtw_end
4:  mov x0, sp
    CSTR x1, "use_duration"
    FK s0, 2.53
    bl _nbtw_float
    mov x0, sp
    CSTR x1, "range"
    FK s0, 40.0
    bl _nbtw_float
    mov x0, sp
    bl _nbtw_end
2:  mov x0, sp
    bl _nbtw_end
    add x0, sp, #64
    ldp x1, x2, [sp]
    bl _nbtr_root
    ADR x0, iv
    add x1, sp, #64
    bl _item_comp_set
    mov x0, sp
    bl _nbtw_free
    LEAVE
.macro HORN name, sound, ticks, vol
    ADR x9, horn
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    mov x0, x22
    CKCALL _horn_ticks
    IS0 "\name lasts", \ticks
    mov x0, x22
    mov x1, x20
    mov x2, x21
    CKCALL _horn_play
    IS0 "\name plays for", \ticks
    CSTR x0, "minecraft:\sound"
    bl _snd_find
    ADR x9, horn
    ldp w10, w11, [x9]
    ldp w12, w13, [x9, #16]
    cmp w11, w0
    ccmp w13, w0, #0, eq
    ccmp w10, #1, #0, eq
    ccmp w12, #1, #0, eq
    cset w23, eq
    IS "\name is heard here and elsewhere", w23, 1
    ADR x9, horn
    ldr w23, [x9, #8]
    IS "\name is a record", w23, 2
    ldr s0, [x9, #12]
    NEAR "\name volume", \vol
    ADR x9, horn
    ldr s0, [x9, #24]
    NEAR "\name volume elsewhere", \vol
.endm
.macro NOHORN name
    ADR x9, horn
    stp xzr, xzr, [x9]
    mov x0, x22
    mov x1, x20
    mov x2, x21
    CKCALL _horn_play
    IS0 "\name", 0
    ADR x9, horn
    ldr w23, [x9]
    IS "\name is silent", w23, 0
.endm
.macro SAYS text, how=0
    CSTR x0, "\text"
    mov w1, #\how
    bl Instrument
.endm
Horns:
    BEGIN
    bl Fresh
    ITEM 0, goat_horn, 1
    HORN "a plain horn", item.goat_horn.sound.0, 140, 16.0
    ADR x9, posts
    ldr w23, [x9]
    cmp w23, #0
    cset w23, ne
    IS "sculk hears it", w23, 1
    SAYS "minecraft:sing_goat_horn"
    HORN "sing", item.goat_horn.sound.1, 140, 16.0
    SAYS "minecraft:seek_goat_horn"
    HORN "seek", item.goat_horn.sound.2, 140, 16.0
    SAYS "feel_goat_horn"
    HORN "feel, without minecraft:", item.goat_horn.sound.3, 140, 16.0
    SAYS "minecraft:admire_goat_horn"
    HORN "admire", item.goat_horn.sound.4, 140, 16.0
    SAYS "minecraft:call_goat_horn"
    HORN "call", item.goat_horn.sound.5, 140, 16.0
    SAYS "minecraft:yearn_goat_horn"
    HORN "yearn", item.goat_horn.sound.6, 140, 16.0
    SAYS "minecraft:dream_goat_horn"
    HORN "dream", item.goat_horn.sound.7, 140, 16.0
    SAYS "minecraft:dreamy_goat_horn"
    NOHORN "an instrument nobody knows"
    SAYS "minecraft:block.bell.use", 1
    HORN "an own instrument", block.bell.use, 50, 2.5
    SAYS "minecraft:block.bell.use", 2
    HORN "an own instrument with its sound inline", block.bell.use, 50, 2.5
    ITEM 0, stick, 1
    NOHORN "a stick"
    mov x0, x22
    bl _item_clear
    NOHORN "nothing"
    END

.macro DING name, owner, flags, want
    ADR x0, foe
    MOV32 w9, \owner
    str w9, [x0, #EN_OWNER]
    MOV32 w9, \flags
    str w9, [x0, #T_PF]
    ADR x9, horn
    str xzr, [x9, #28]
    CKCALL _arrow_told
    ADR x9, horn
    ldr w23, [x9, #28]
    IS "\name", w23, \want
.endm
Arrows:
    BEGIN
    fmov d0, #0.5
    fmov d1, #2.5
    bl Foe
    DING "a guest hears that their arrow hurt somebody", 1234, 0, 1
    ADR x9, horn
    ldr w23, [x9, #32]
    IS "that guest", w23, 1234
    DING "a silent arrow", 1234, 32768, 0
    DING "one's own arrow", 0x7fffffff, 0, 0
    DING "a dispenser's", 0, 0, 0
    END

.macro TELL which, amount
    DK d0, \amount
    ADR x9, told
    mov w10, #\which
    str w10, [x9]
    str d0, [x9, #8]
.endm
.macro ATTR name, which, want
    mov x0, x19
    mov w1, #\which
    CKCALL _vit_attr
    NEARD "\name", \want
.endm
.macro IGNITE name, want
    str wzr, [x19, #VT_FIRE]
    mov x0, x19
    mov w1, #100
    CKCALL _vit_ignite
    ldr w23, [x19, #VT_FIRE]
    IS "\name", w23, \want
.endm
Attributes:
    BEGIN
    bl Fresh
    ADR x9, _ent_g
    str x22, [x9, #T_INV]
    TELL 0, 0.0
    ATTR "attack knockback", 13, 0.0
    ATTR "burning time", 14, 1.0
    ATTR "oxygen bonus", 15, 0.0
    ATTR "blast resistance", 16, 0.0
    ATTR "camera distance", 17, 4.0
    ATTR "no such number", 18, 0.0
    CKCALL _blast_resist
    NEARD "nothing worn", 0.0
    ITEM 36, diamond_boots, 1
    ENCH 36, blast_protection, 1
    CKCALL _blast_resist
    NEARD "Blast Protection I", 0.15000000596046448
    ENCH 36, blast_protection, 4
    CKCALL _blast_resist
    NEARD "Blast Protection IV", 0.6000000238418579
    ITEM 0, diamond_helmet, 1
    ENCH 0, blast_protection, 4
    CKCALL _blast_resist
    NEARD "not in the hand", 0.6000000238418579
    ITEM 39, diamond_helmet, 1
    ENCH 39, blast_protection, 4
    CKCALL _blast_resist
    NEARD "two of them take it all", 1.0
    TELL 16, -0.7
    CKCALL _blast_resist
    NEARD "less what /attribute takes", 0.5000000476837158
    TELL 13, 2.0
    ATTR "/attribute knockback", 13, 2.0
    TELL 17, 6.0
    CKCALL _fx_camera
    NEAR "a camera further away", 10.0
    TELL 0, 0.0
    CKCALL _fx_camera
    NEAR "the camera", 4.0
    IGNITE "burns", 100
    TELL 14, 2.0
    IGNITE "burns three times as long", 300
    ITEM 38, diamond_chestplate, 1
    ENCH 38, fire_protection, 4
    IGNITE "less with Fire Protection IV", 120
    TELL 14, -1.0
    IGNITE "not at all", 0
    ; the air: at least what the helmet gives
    ITEM 39, diamond_helmet, 1
    ENCH 39, respiration, 3
    TELL 0, 0.0
    ATTR "Respiration III", 15, 3.0
    mov x0, x22
    CKCALL _player_oxygen
    NEARD "Respiration III breathes", 3.0
    TELL 15, 2.0
    mov x0, x22
    CKCALL _player_oxygen
    NEARD "and more", 5.0
    TELL 15, -2.0
    mov x0, x22
    CKCALL _player_oxygen
    NEARD "never less", 3.0
    TELL 0, 0.0
    mov x0, #0
    CKCALL _player_oxygen
    NEARD "without an inventory", 0.0
    END

; Breath(w0 n) -> w0 the answers of _mob_breath in n ticks, the first in bit 0
Breath:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x23, x24, [sp, #16]
    mov w23, #0
    mov w24, w0
1:  ADR x0, foe
    CKCALL _mob_breath
    lsr w23, w23, #1
    orr w23, w23, w0, lsl #15
    subs w24, w24, #1
    b.ne 1b
    mov w0, w23
    ldp x23, x24, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
.macro WEARS slot, from                 ; the mob gets what lies in the player's slot
    ADR x9, foe
    ldp q0, q1, [x22, #\from*SK_SIZE]
    stp q0, q1, [x9, #EN_EQUIP+\slot*SK_SIZE]
.endm
.macro FIRE name, ticks, want
    ADR x0, foe
    mov w1, #\ticks
    CKCALL _fire_for
    IS0 "\name", \want
.endm
MobAttributes:
    BEGIN
    bl Fresh
    fmov d0, #0.5
    fmov d1, #2.5
    bl Foe
    TELL 0, 0.0
    SEED FOEDICE, 42
    mov w0, #16
    bl Breath
    IS0 "a bare head uses its air", 0
    DREW "without a draw", FOEDICE, 42, 0
    ADR x0, foe
    CKCALL _blast_resist_mob
    NEARD "a bare mob", 0.0
    ITEM 5, diamond_helmet, 1
    ENCH 5, respiration, 1
    WEARS 5, 5
    mov w0, #16
    bl Breath                           ; nextDouble of seed 42 >= 0.5
    IS0 "Respiration I", 38451
    DREW "two draws each", FOEDICE, 42, 32
    ITEM 6, diamond_boots, 1
    ENCH 6, blast_protection, 3
    WEARS 2, 6
    ADR x0, foe
    CKCALL _blast_resist_mob
    NEARD "Blast Protection III", 0.45000001788139343
    TELL 16, 3.0
    ADR x0, foe
    CKCALL _blast_resist_mob
    NEARD "not above 1", 1.0
    TELL 0, 0.0
    ; a sulfur cube: as the block in it, and what it wears
    CSTR x0, "minecraft:sulfur_cube"
    bl _ent_find
    ADR x9, foe
    ldr w23, [x9, #EN_TYPE]
    str w0, [x9, #EN_TYPE]
    ADR x0, foe
    CKCALL _blast_resist_mob
    NEARD "an empty cube", 0.45000001788139343
    ADR x0, foe
    mov w9, #1 << 18
    str w9, [x0, #T_PF]
    CKCALL _blast_resist_mob
    NEARD "a cube with a block", 0.70000001788139343
    ADR x9, foe
    str w23, [x9, #EN_TYPE]
    ADR x0, foe
    CKCALL _blast_resist_mob
    NEARD "no cube", 0.45000001788139343
    ADR x9, foe
    str wzr, [x9, #T_PF]
    ; how long it burns
    FIRE "a mob burns", 100, 100
    ITEM 7, diamond_chestplate, 1
    ENCH 7, fire_protection, 1
    WEARS 4, 7
    FIRE "Fire Protection I", 100, 85
    FIRE "and in lava", 300, 255
    ENCH 7, fire_protection, 4
    WEARS 4, 7
    FIRE "Fire Protection IV", 160, 64
    TELL 14, 2.0
    FIRE "the levels come off the base", 100, 240
    TELL 14, -2.0
    FIRE "never below nothing", 100, 0
    TELL 0, 0.0
    WEARS 3, 7
    FIRE "two of them", 100, 0
    WEARS 1, 7
    ADR x0, foe
    str wzr, [x0, #EN_MAXHP]
    CKCALL _blast_resist_mob
    NEARD "a thing", 0.0
    FIRE "a thing burns", 100, 100
    mov x0, #0
    mov w1, #100
    CKCALL _fire_for
    IS0 "nobody", 100
    ; the player: Fire Protection IV on the chest is a share there
    ADR x9, _ent_g
    str x19, [x9, #T_VIT]
    ITEM 38, diamond_chestplate, 1
    ENCH 38, fire_protection, 4
    TELL 14, 2.0
    mov x0, #1
    mov w1, #100
    CKCALL _fire_for
    IS0 "the player", 120
    TELL 0, 0.0
    ADR x9, _ent_g
    str xzr, [x9, #T_VIT]
    mov x0, #1
    mov w1, #100
    CKCALL _fire_for
    IS0 "without vitals", 100
    ADR x9, foe
    movi v0.16b, #0
    stp q0, q0, [x9, #EN_EQUIP+2*SK_SIZE]
    stp q0, q0, [x9, #EN_EQUIP+5*SK_SIZE]
    END
