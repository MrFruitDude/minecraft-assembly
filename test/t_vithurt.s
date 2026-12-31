; Every hit of the first vit_hurt.bin through _vit_hurt_from: 12000 single hits on victims drawn at random. The recorder
; (then tools/oracle2/src/quick/vitals.rs) has been rewritten since and records six fights instead, which t_vitals.s
; compares; this file can not be made again and is kept as build/t_vitals/first/vit_hurt.bin.
;   TN=vithurt tools/t.sh vitals item pack rng jmath nbt json
; Its own program, without combat.s: the recorded victim is told how much was blocked, so _combat_block here answers
; with that, and _combat_durability writes down what each piece would lose. Everything else is the real vitals.s.
; Prints SKIP without the pack or the recording.
;
; What that recorder did otherwise than a player's hit:
; - it called living_hurt::hurt_server itself, `let result = hurt_server(&mut s, &mut v, damage).unwrap();`, not horizon-world/src/player_hurt.rs around it, whose line 71
;   refuses a hit of 0. Such records must be refused here and change nothing.
; - half its victims were no players (own flag 13). Those do not tire, and lost health takes the
;   rest of their absorption along (living_damage.rs actually_hurt_after_armor, the branches on `player`): their
;   exhaustion, and absorption after lost health, are not compared.
; - its die() only noted that it was called, `self.events |= 64;`. Horizon's player loses all effects then (horizon-client
;   game/items/potions.rs:1501), and with them the room for absorption: 0 is expected after a death.
; - freezing hurts some victims five times as much (flag 12): an entity type tag no player has. The factor is
;   applied after the block (living_hurt.rs hurt_until_helmet), so here the hit and what was blocked arrive times 5.
.include "test.inc"
.include "test/stub_vitals.s"

; what a hit had, by offset in the record
.set R_DAMAGE, 0
.set R_FLAGS, 4
.set R_ARMOR, 8
.set R_TOUGH, 12
.set R_RESIST, 16
.set R_PROT, 20
.set R_BLOCKED, 24
.set R_COST, 28
.set R_BEFORE, 32       ; health, absorption, invulnerable, last hurt, duration, hurt time, no action time
.set R_AFTER, 60
.set R_RESULT, 88
.set R_EVENTS, 92
.set R_ARMORWEAR, 96
.set R_HELMETWEAR, 100
.set R_EXH, 104
.set R_SIZE, 128
; vitals.s keeps its damage types in records of 64 bytes, the message id at 16; _vit_cause points there
.set DT_FLAGS, 0
.set DT_EXH, 4
.set DT_SCALE, 8
.set DT_PROT, 12
.set DT_MSG, 16

.zerofill __DATA,__bss,blocked,4,2      ; f32 what the shield takes
.zerofill __DATA,__bss,wear,8,3         ; i32 chestplate, helmet
.zerofill __DATA,__bss,from,24,3

FN _combat_init
    ret
FN _combat_tick
    ret
FN _combat_block
    ADR x9, blocked
    ldr s0, [x9]
    mov w0, #0
    ret
; _combat_durability(SK*, w1 amount, ...) -> 0
FN _combat_durability
    ADR x9, iv+38*SK_SIZE
    ADR x10, wear
    cmp x0, x9
    b.eq 1f
    add x10, x10, #4
1:  ldr w11, [x10]
    add w11, w11, w1
    str w11, [x10]
    mov w0, #0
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
    bl Hits
9:  CSTR x0, "vithurt"
    bl _t_done
    LEAVE

; Piece(w0 item): x0 its IT record, writable, with no armour of its own
Piece:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    bl _item_rec
    str x0, [sp, #16]
    mov x1, #IT_SIZE
    bl Unlock
    ldr x0, [sp, #16]
    str xzr, [x0, #IT_ARMOR]        ; and toughness
    str wzr, [x0, #IT_KBRES]
    ldp x29, x30, [sp], #32
    ret
; Points(s0) -> w0 durability a piece loses for that much damage: (int)max(1, damage / 4), nothing for 0.
; horizon-client/src/game.rs:901
Points:
    mov w0, #0
    fcmp s0, #0.0
    b.le 1f
    fmov s1, #4.0
    fdiv s0, s0, s1
    fmov s1, #1.0
    fmaxnm s0, s0, s1
    fcvtzs w0, s0
1:  ret

; x26 damage type record, x27 the chestplate's IT, w28 flags of the hit
Hits:
    ENTER 64
    CSTR x0, "build/t_vitals/first/vit_hurt.bin"
    mov w1, #R_SIZE
    mov w2, #12000
    bl Recording
    cbz x0, 9f
    mov x23, x0
    mov x24, x1
    mov x25, #0
    stp xzr, xzr, [sp, #32]         ; refused for 0 damage, exhaustion not compared
    bl Fresh
    CSTR x0, "minecraft:diamond_helmet"
    bl _item_find
    str w0, [sp, #16]
    bl Piece
    CSTR x0, "minecraft:diamond_chestplate"
    bl _item_find
    str w0, [sp, #20]
    bl Piece
    mov x27, x0
    ITEM 40, shield, 1
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:generic"
    bl _reg_find
    str w0, [sp, #24]
    CKCALL _vit_cause
    sub x26, x0, #DT_MSG
    CSTR x0, "minecraft:resistance"
    bl _eff_find
    str w0, [sp, #28]
    CSTR x0, "minecraft:fire_resistance"
    bl _eff_find
    str w0, [sp, #48]
    mov w0, #1                      ; keepInventory
    bl _vit_rules
1:  ldr w28, [x23, #R_FLAGS]
    ; the damage type: vitals.s has the four bypasses first, then fire .. no knockback
    ubfx w9, w28, #6, #4
    bfi w9, w28, #4, #6
    str w9, [x26, #DT_FLAGS]
    ldr w9, [x23, #R_COST]
    str w9, [x26, #DT_EXH]
    strb wzr, [x26, #DT_SCALE]
    mov w9, #1                      ; plain Protection counts
    str w9, [x26, #DT_PROT]
    ; what is worn
    ldp s0, s1, [x23, #R_ARMOR]
    stp s0, s1, [x27, #IT_ARMOR]
    add x0, x22, #38*SK_SIZE
    bl _item_clear
    add x0, x22, #38*SK_SIZE
    ldr w1, [sp, #20]
    mov w2, #1
    bl _item_set
    ldr s0, [x23, #R_PROT]
    fcvtzs w2, s0
    cbz w2, 2f
    add x0, x22, #38*SK_SIZE
    CSTR x1, "minecraft:protection"
    bl _sv_ench
2:  add x0, x22, #39*SK_SIZE
    bl _item_clear
    tbz w28, #11, 3f
    add x0, x22, #39*SK_SIZE
    ldr w1, [sp, #16]
    mov w2, #1
    bl _item_set
3:  ; effects
    mov x0, x19
    CKCALL _vit_effects_clear
    tbz w28, #16, 4f
    ldr w1, [sp, #28]
    ldr w2, [x23, #R_RESIST]
    bl Lasting
4:  tbz w28, #10, 5f
    ldr w1, [sp, #48]
    mov w2, #0
    bl Lasting
5:  tst w28, #1<<14                 ; invulnerable: creative
    mov w9, #GM_CREATIVE
    csel w9, w9, wzr, ne
    str w9, [x20, #PL_MODE]
    ; the state before
    PUT VT_HEALTH, R_BEFORE
    PUT VT_ABSORB, R_BEFORE+4
    PUT VT_INVUL, R_BEFORE+8
    PUT VT_LASTHURT, R_BEFORE+12
    PUT VT_HURTTIME, R_BEFORE+20
    str wzr, [x19, #VT_EXH]
    ; the shield
    ldr s9, [x23, #R_DAMAGE]
    ldr s10, [x23, #R_BLOCKED]
    fmov s0, #5.0
    mov w9, #(1<<1 | 1<<12)
    and w10, w28, w9
    cmp w10, w9
    b.ne 6f
    fmul s9, s9, s0
    fmul s10, s10, s0
6:  mov x0, x19
    bl _vit_use_stop
    fcmp s10, s10
    b.vs 7f
    ADR x9, blocked
    str s10, [x9]
    mov x0, x19
    mov w1, #1
    CKCALL _vit_use_start
    ldr w9, [x19, #VT_USETICKS]
    sub w9, w9, #5
    str w9, [x19, #VT_USETICKS]
7:  ; the hit comes from +z
    ADR x3, from
    ldp d0, d1, [x20, #PL_POS]
    stp d0, d1, [x3]
    ldr d0, [x20, #PL_POS+16]
    fmov d1, #2.0
    fadd d0, d0, d1
    str d0, [x3, #16]
    str xzr, [x20, #PL_VEL]
    stp xzr, xzr, [x20, #PL_VEL+8]
    str wzr, [x20, #PL_FLAGS]
    ADR x9, wear
    str xzr, [x9]
    ADR x9, _stub_calls
    str wzr, [x9, #4]
    mov x0, x19
    ldr w1, [sp, #24]
    fmov s0, s9
    mov x2, #0
    CKCALL _vit_hurt_from
    fcmp s9, #0.0
    b.ne 20f
    ; a hit of 0
    ldr x9, [sp, #32]
    add x9, x9, #1
    str x9, [sp, #32]
    cmp w0, #0
    cset w0, eq
    CHECK "vit_hurt 0 damage is refused", x25
    RECV "vit_hurt 0 damage, health", VT_HEALTH, R_BEFORE
    RECV "vit_hurt 0 damage, absorption", VT_ABSORB, R_BEFORE+4
    RECV "vit_hurt 0 damage, invulnerable", VT_INVUL, R_BEFORE+8
    RECV "vit_hurt 0 damage, last hurt", VT_LASTHURT, R_BEFORE+12
    RECV "vit_hurt 0 damage, hurt time", VT_HURTTIME, R_BEFORE+20
    b 30f
20: ldr w9, [x23, #R_RESULT]
    cmp w0, w9
    cset w0, eq
    CHECK "vit_hurt result", x25
    RECV "vit_hurt health", VT_HEALTH, R_AFTER
    ldr w9, [x23, #R_EVENTS]
    tbz w9, #6, 201f                ; it died
    ldr w10, [x19, #VT_ABSORB]
    cmp w10, #0
    cset w0, eq
    CHECK "vit_hurt no absorption when dead", x25
    b 203f
201: tbnz w28, #13, 202f
    ldr w9, [x23, #R_BEFORE]
    ldr w10, [x23, #R_AFTER]
    cmp w9, w10
    b.ne 203f
202: RECV "vit_hurt absorption", VT_ABSORB, R_AFTER+4
203:
    RECV "vit_hurt invulnerable", VT_INVUL, R_AFTER+8
    RECV "vit_hurt last hurt", VT_LASTHURT, R_AFTER+12
    RECV "vit_hurt hurt time", VT_HURTTIME, R_AFTER+20
    tbz w28, #13, 21f
    RECV "vit_hurt exhaustion", VT_EXH, R_EXH
    b 22f
21: ldr x9, [sp, #40]
    add x9, x9, #1
    str x9, [sp, #40]
22: ; pushed by 0.4, away from +z
    DK d1, -0.4000000059604645      ; 0.4f
    ldr w9, [x23, #R_EVENTS]
    movi d0, #0
    tst w9, #16
    fcsel d1, d1, d0, ne
    ldr d0, [x20, #PL_VEL+16]
    fcmp d0, d1
    cset w0, eq
    CHECK "vit_hurt knockback", x25
    ; one sound for the hurt or the death, one more for a hit on the shield that starts a new half second
    ldr w9, [x23, #R_EVENTS]
    mov w10, #(128 | 32)
    tst w9, w10
    cset w10, ne
    fcmp s10, #0.0
    cset w11, gt
    and w11, w11, w10
    add w10, w10, w11
    ADR x9, _stub_calls
    ldr w9, [x9, #4]
    cmp w9, w10
    cset w0, eq
    CHECK "vit_hurt sounds", x25
    ; durability
    ldr s0, [x23, #R_ARMORWEAR]
    bl Points
    mov w13, w0
    ADR x9, wear
    ldr w10, [x9]
    cmp w10, w13
    cset w0, eq
    CHECK "vit_hurt armour wear", x25
    ldr s0, [x23, #R_ARMORWEAR]
    bl Points
    mov w13, w0
    ldr s0, [x23, #R_HELMETWEAR]
    bl Points
    add w13, w13, w0
    tst w28, #1<<11
    csel w13, w13, wzr, ne
    ADR x9, wear
    ldr w10, [x9, #4]
    cmp w10, w13
    cset w0, eq
    CHECK "vit_hurt helmet wear", x25
30: add x25, x25, #1
    add x23, x23, #R_SIZE
    cmp x23, x24
    b.lo 1b
    CSTR x0, "first vit_hurt.bin: %ld records compared"
    mov x1, x25
    bl Told
    CSTR x0, ", %ld of them hits of 0; %ld of victims that are no players\n"
    ldp x1, x2, [sp, #32]
    bl Told
9:  LEAVE

; Lasting(w1 effect, w2 amplifier): without end
Lasting:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    mov w9, #-1
    stp w9, wzr, [sp, #24]
    mov x0, x19
    add x1, sp, #16
    CKCALL _vit_effect_add
    ldp x29, x30, [sp], #32
    ret
