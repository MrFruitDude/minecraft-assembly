; vitals.s and combat.s against the real entity.s: real zombies are looked for, struck, pushed and die, and
; strike back. Only the level is a stand-in.
;   TN=vitent tools/t.sh vitals combat entity ../test/stub_piston player ray blocks item pack rng nbt json jmath ../test/stub_world
; With ASFLAGS="-Wa,-defsym,REAL_DROP=1" and itement at the end, a dead player's things are real items too.
; Expected values: hand arithmetic from the attributes in the pack (zombie: 20 health, 2 armor, no knockback
; resistance) with hw/combat_rules.rs (armor) and hw/knockback.rs (the push).
.set REAL_ENT, 1
.include "test.inc"
.include "test/stub_vitals.s"

.zerofill __DATA,__bss,zed,8,3          ; EN*: the zombie ahead
.zerofill __DATA,__bss,out,8*16,3
.section __TEXT,__const
.p2align 3
Lnear:  .double -8.0, 52.0, -8.0, 9.0, 70.0, 9.0
Leye:   .double 0.5, 61.62, 0.5
Lahead: .double 0.0, 0.0, 1.0
.text
.p2align 2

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
    CKCALL _ent_init
    IS0 "entity tables", 1
    mov x0, x20
    mov x1, x19
    mov x2, x22
    mov x3, x21
    bl _ent_set_player
    bl Fists
    bl Swords
    bl Looking
    bl Sweeps
    bl Dying
    bl Struck
    bl Leaving
9:  CSTR x0, "vitent"
    bl _t_done
    LEAVE

; the block world of player.s and ray.s, which entity.s only borrows a function from: nothing there
FN _world_get_block
    mov w0, #0
    ret
FN _world_get_chunk
    mov x0, #0
    ret
FN _world_set_block
    ret

; Spawn(x0 type name, d0 x, d1 y, d2 z) -> x0 EN*
Spawn:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp d0, d1, [sp, #16]
    str d2, [sp, #32]
    bl _ent_find
    mov w1, w0
    mov x0, x21
    ldp d0, d1, [sp, #16]
    ldr d2, [sp, #32]
    CKCALL _ent_spawn
    ldp x29, x30, [sp], #48
    ret
; Start(): no entity but a zombie 2 blocks ahead (+z), a fresh player, fully charged
Start:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x21
    bl _ent_clear
    bl Fresh
    FLAGS PF_GROUND
    SETI VT_ATKSTR, 100
    CSTR x0, "minecraft:zombie"
    fmov d0, #0.5
    DK d1, 60.0
    fmov d2, #2.5
    bl Spawn
    ADR x9, zed
    str x0, [x9]
    cmp x0, #0
    cset w0, ne
    CHECK "a zombie", #0
    ldp x29, x30, [sp], #16
    ret
; Strike() -> w0 landed
Strike:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    SETI VT_ATKSTR, 100
    mov x0, x19
    mov x1, x20
    mov x2, x22
    mov x3, x21
    ADR x4, zed
    ldr x4, [x4]
    CKCALL _combat_attack
    ldp x29, x30, [sp], #16
    ret
.macro ZEDF name, off, want
    ADR x9, zed
    ldr x9, [x9]
    ldr s0, [x9, #\off]
    NEAR "\name", \want
.endm
.macro ZEDV name, off, want
    ADR x9, zed
    ldr x9, [x9]
    ldr d0, [x9, #EN_VEL+\off]
    DK d1, \want
    fabd d1, d0, d1
    DK d2, 0.00001
    fcmp d1, d2
    cset w0, ls
    fmov x10, d0
    CHECK "\name", x10
.endm

Fists:
    BEGIN
    bl Start
    ZEDF "20 health", EN_HEALTH, 20.0
    bl Strike
    IS0 "a fist lands", 1
    ZEDF "1 through 2 armor", EN_HEALTH, 19.06   ; 1 - (2 - 1/2)/25
    ZEDV "pushed away", 16, 0.4
    ZEDV "not aside", 0, 0.0
    ISF "0.1 exhaustion", VT_EXH, 0.1
    bl Strike
    IS0 "not again at once", 0
    ZEDF "no more harm", EN_HEALTH, 19.06
    ITEM 0, diamond_sword, 1
    bl Strike
    IS0 "a harder blow counts", 1
    ZEDF "by what it adds", EN_HEALTH, 13.156    ; 6 * (1 - 0.4/25)
    bl Start
    FLAGS PF_GROUND|PF_SPRINT
    bl Strike
    IS0 "a sprinting fist", 1
    ZEDV "is pushed further", 16, 0.7            ; 0.4 / 2 + 0.5
    END

Swords:
    BEGIN
    bl Start
    ITEM 0, diamond_sword, 1
    ENCH 0, smite, 5
    bl Strike
    IS0 "Smite lands", 1
    ZEDF "Smite V on the undead", EN_HEALTH, 0.812 ; 7 + 12.5, 0.4 armor left: 19.5 * (1 - 0.4/25) = 19.188
    bl Start
    ITEM 0, diamond_sword, 1
    ENCH 0, fire_aspect, 1
    bl Strike
    ADR x9, zed
    ldr x9, [x9]
    ldr w23, [x9, #EN_FIRE]
    IS "4 seconds of fire", w23, 80
    ldr w23, [x22, #SK_DAMAGE]
    IS "the sword wears", w23, 1
    bl Start
    ITEM 0, diamond_sword, 1
    ENCH 0, knockback, 2
    bl Strike
    ZEDV "Knockback II", 16, 1.2                 ; 0.4 / 2 + 2 * 0.5
    END

; Look() -> w0 found, x1 EN*, d0 distance
Look:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov x0, x21
    ADR x1, Leye
    ADR x2, Lahead
    fmov d0, #3.0
    add x3, sp, #16
    CKCALL _combat_pick
    ldr x1, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
Looking:
    BEGIN
    bl Start
    bl Look
    mov x23, x1
    fmov x24, d0
    IS0 "sees it", 1
    ADR x9, zed
    ldr x9, [x9]
    cmp x9, x23
    cset w0, eq
    CHECK "the zombie", x23
    fmov d0, x24
    DK d1, 1.7
    fabd d1, d0, d1
    DK d2, 0.00001
    fcmp d1, d2
    cset w0, ls
    CHECK "1.7 blocks to its front", x24
    ; an item in between is looked through
    CSTR x0, "minecraft:item"
    fmov d0, #0.5
    DK d1, 61.5
    fmov d2, #1.5
    bl Spawn
    mov x24, x0
    bl Look
    ADR x9, zed
    ldr x9, [x9]
    cmp x9, x1
    cset w0, eq
    CHECK "through an item", x1
    ADR x9, zed
    ldr x0, [x9]
    bl _ent_remove
    bl Look
    IS0 "gone when removed", 0
    END

Sweeps:
    BEGIN
    bl Start
    ITEM 0, diamond_sword, 1
    CSTR x0, "minecraft:zombie"
    fmov d0, #1.5
    DK d1, 60.0
    fmov d2, #2.5
    bl Spawn
    mov x23, x0
    CSTR x0, "minecraft:item"
    fmov d0, #0.5
    DK d1, 60.0
    fmov d2, #2.0
    bl Spawn
    mov x24, x0
    bl Strike
    IS0 "a sweep lands", 1
    ZEDF "7 on the first", EN_HEALTH, 13.112     ; 7 * (1 - 0.4/25)
    ldr s0, [x23, #EN_HEALTH]
    NEAR "1 on the neighbour", 19.06
    ldr w9, [x24, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    cset w0, eq
    CHECK "the item lies on", x9
    END

Dying:
    BEGIN
    bl Start
    ITEM 0, diamond_sword, 1
    ADR x9, zed
    ldr x9, [x9]
    fmov s0, #1.0
    str s0, [x9, #EN_HEALTH]
    bl Strike
    IS0 "the last blow", 1
    ADR x9, zed
    ldr x9, [x9]
    ldr s0, [x9, #EN_HEALTH]
    fcmp s0, #0.0
    cset w0, ls
    CHECK "dead", #0
    ldr w9, [x9, #EN_FLAGS]
    tst w9, #EF2_ALIVE
    cset w0, eq
    CHECK "not alive", x9
    bl Strike
    IS0 "not twice", 0
    END

; the zombie strikes the player
Struck:
    BEGIN
    bl Start
    ADR x23, zed
    ldr x23, [x23]
    HURT mob_attack, 3.0, x23
    IS0 "the player is hurt", 1
    ISF "3 hearts' halves", VT_HEALTH, 17.0
    ldr d0, [x20, #PL_VEL+16]
    fcvt s0, d0
    NEAR "away from the zombie", -0.4
    ; entity.s fire on it: vitals sees a burning zombie the same way
    HURT mob_attack, 3.0, x23
    IS0 "cooling down", 0
    END

; a player dies: with itement.s its things lie there as entities
Leaving:
    BEGIN
    bl Start
    ITEM 3, dirt, 5
    ITEM 7, diamond_sword, 1
    HURT out_of_world, 1000.0
    ldr w23, [x22, #3*SK_SIZE+SK_COUNT]
    IS "empty pockets", w23, 0
.ifdef REAL_DROP
    mov x0, x21
    ADR x1, Lnear
    ADR x2, out
    mov w3, #16
    CKCALL _ent_in_box
    IS0 "the zombie and two stacks", 3
    CSTR x0, "minecraft:item"
    bl _ent_find
    mov w24, w0
    ADR x9, out
    ldr x23, [x9, #8]
    ldr w9, [x23, #EN_TYPE]
    cmp w9, w24
    cset w0, eq
    CHECK "an item entity", x9
    ldr w24, [x23, #EN_STACK+SK_COUNT]
    IS "five of them", w24, 5
    ldr w24, [x23, #EN_PICKUP]
    IS "for 40 ticks nobody's", w24, 40
    ldr d0, [x23, #EN_VEL+8]
    fcvt s0, d0
    NEAR "thrown up", 0.2
.else
    ADR x9, _sv_drops
    ldr w23, [x9]
    IS "two stacks", w23, 2
.endif
    END
