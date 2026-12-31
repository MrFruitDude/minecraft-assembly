; Tests of src/mobgear.s on the real entity.s, item.s, entsave.s and pack.s:
;   tools/t.sh mobgear entsave entity item pack rng nbt json jmath ../test/stub_level
; The pack is build/pack/26.4.1.pack, made from the player's own install; without it the test skips.
; Expected values: the rules of Horizon's drops.rs, equip.rs and mob_looting.rs, by hand. Where chance decides, the test
; makes the same draws in the order finish_death makes them, for many seeds. Loot tables, _mobench and riding are stand-ins.
.include "test.inc"
.include "parity.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.include "../../test/save_path.inc"
.include "../../test/ge_rec.inc"
.set NV_SIZE, 48
.set NW_SIZE, 32
.set HD_FLAGS, EN_DATA0+8
.set HDF_LOOT, 16
.set LC_STATE, 44
.set LC_TOOL, 48
.set SEEDS, 600
.set F_DEFAULT, 0x3dae147b      ; 0.085
.set F_LOOT3, 0x3deb851f        ; 0.085 + (0.01 + 0.01 * 2): Looting 3
.set F_TWO, 0x40000000

.macro SEED r                  ; x1: neighbouring small seeds would all begin with 0.73
    MOV64 x9, 0x9e3779b97f4a7c15
    mul x1, \r, x9
.endm
.macro EXPECT what, reg, value
    mov w3, \reg
    MOV32 w4, \value
    cmp w3, w4
    cset w0, eq
    uxtw x5, w3
    CHECK "\what", x5
.endm
.data
.p2align 3
Lgood:   .long 0
.p2align 3
Llr:     .space 32
Lwas:    .space 32
Linv:    .space IV_SIZE
.p2align 3
Lndrop:  .long 0                ; what _ent_drop got: how many, and the last
.p2align 3
Lgot:    .space 32
Lnw:     .space NW_SIZE
Lnv:     .space NV_SIZE
Lveh:    .long 0
Lbstate: .long 0
Lbtool:  .long 0
Lbench:  .long 0
.text
.p2align 2
FN _phys_collide
    brk #1
FN _ent_drop
    ADR x9, Lndrop
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ADR x9, Lgot
    ldp q0, q1, [x1]
    stp q0, q1, [x9]
    mov x0, #0
    ret
FN _veh_of
    ADR x9, Lveh
    ldr w0, [x9]
    ret
FN _loot_ctx_init
    stp xzr, xzr, [x0, #LC_STATE-12]
    ret
FN _loot_entity
    ret
FN _sv_seqs
    mov x0, #0
    ret
FN _mobench
    ADR x9, Lbench
    str w2, [x9]
    ret
; the block's table: hands on one stack of what it was asked with
FN _loot_block
    ldr w9, [x0, #LC_STATE]
    ADR x10, Lbstate
    str w9, [x10]
    ldr x9, [x0, #LC_TOOL]
    ldr w10, [x9]
    ADR x11, Lbtool
    str w10, [x11]
    mov x3, x1
    mov x1, x9
    mov x0, x2
    br x3

.macro ITEM reg, name
    CSTR x0, "minecraft:\name"
    bl _item_find
    mov \reg, w0
.endm
; x19 = a new mob at 8.5, 64, 8.5 with an AI of its own; its random starts at \seed
.macro MOB name, seed=1
    ADR x0, _stub_level
    bl _ent_clear
    CSTR x0, "minecraft:\name"
    bl _ent_find
    mov w1, w0
    ADR x0, _stub_level
    fmov d0, #8.5
    MOV64 x9, 0x4050000000000000
    fmov d1, x9
    fmov d2, #8.5
    bl _ent_spawn
    mov x19, x0
    ADR x9, Lgood
    str x9, [x19, #EN_AI]           ; only asked whether there is one
    add x0, x19, #EN_RNG
    mov x1, #\seed
    bl _lr_seed
    ADR x9, Lndrop
    str wzr, [x9]
.endm
.macro WEAR slot, name, n=1, dmg=0
    CSTR x0, "minecraft:\name"
    bl _item_find
    mov w1, w0
    mov x0, x19
    add x0, x0, #EN_EQUIP+\slot*SK_SIZE
    mov w2, #\n
    bl _item_set
    mov w9, #\dmg
    str w9, [x19, #EN_EQUIP+\slot*SK_SIZE+SK_DAMAGE]
.endm
; the stack at x20 (a temporary one in the frame)
.macro STACK name, n=1, dmg=0
    CSTR x0, "minecraft:\name"
    bl _item_find
    mov w1, w0
    mov x0, x20
    mov w2, #\n
    bl _item_set
    mov w9, #\dmg
    str w9, [x20, #SK_DAMAGE]
.endm
.macro TAKE what, n, slot=0, count=0
    mov x0, x19
    mov x1, x20
    CKCALL _gear_equip
    EXPECT "\what", w0, \n
  .if \n
    ldr w9, [x19, #EN_EQUIP+\slot*SK_SIZE]
    ldr w10, [x20]
    sub w9, w9, w10
    EXPECT "\what: in its slot", w9, 0
    ldr w9, [x19, #EN_EQUIP+\slot*SK_SIZE+SK_COUNT]
    EXPECT "\what: as many", w9, \count
  .endif
.endm
.macro CHANCE what, slot, bits
    mov x0, x19
    mov w1, #\slot
    CKCALL _gear_chance
    fmov w9, s0
    EXPECT "\what", w9, \bits
.endm
.macro SET slot, bits
    mov x0, x19
    mov w1, #\slot
    MOV32 w9, \bits
    fmov s0, w9
    CKCALL _gear_set_chance
.endm
.macro DROPS what, n
    ADR x9, Lndrop
    ldr w9, [x9]
    EXPECT "\what", w9, \n
.endm
; components for the stack at \at: {"\comp": {"\key": 1}} or {"\comp": "\key"}
.macro COMP at, comp, key, level=1
    ADR x0, Lnw
    bl _nbtw_init
    ADR x0, Lnw
    CSTR x1, ""
    bl _nbtw_begin
    ADR x0, Lnw
    CSTR x1, "minecraft:\comp"
  .if \level
    bl _nbtw_begin
    ADR x0, Lnw
    CSTR x1, "minecraft:\key"
    mov w2, #\level
    bl _nbtw_int
    ADR x0, Lnw
    bl _nbtw_end
  .else
    CSTR x2, "\key"
    bl _nbtw_string
  .endif
    mov x0, \at
    bl Lapply
.endm
; Lapply(x0 SK*): closes the writer's root and gives it to the stack
Lapply:
    ENTER
    mov x19, x0
    ADR x0, Lnw
    bl _nbtw_end
    ADR x9, Lnw
    ldp x1, x2, [x9]
    ADR x0, Lnv
    bl _nbtr_root
    ldr w20, [x19, #SK_DAMAGE]
    mov x0, x19
    ADR x1, Lnv
    bl _item_comp_set
    str w20, [x19, #SK_DAMAGE]
    ADR x0, Lnw
    bl _nbtw_free
    LEAVE

FN _main
    ENTER 64
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP mobgear: no build/pack/26.4.1.pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  bl _ent_init
    bl _entsave_init
    CKCALL _gear_init
    CKCALL _gear_init
    bl _stub_reset
    bl Lt_chance
    bl Lt_drop
    bl Lt_wear
    bl Lt_equip
    bl Lt_tick
    bl Lt_carried
    CSTR x0, "mobgear"
    bl _t_done
    LEAVE

Lt_chance:
    ENTER NV_SIZE
    MOB zombie
    CHANCE "a sword drops at 0.085", 0, F_DEFAULT
    CHANCE "a saddle always", 7, F_TWO
    WEAR 5, white_banner
    CHANCE "a banner on a zombie is a hat", 5, F_DEFAULT
    SET 5, 0
    CHANCE "a stored 0", 5, 0
    CHANCE "the others stay", 4, F_DEFAULT
    mov x0, x19
    CSTR x1, "drop_chances"
    mov x2, sp
    bl _entsave_nbt
    EXPECT "a compound", w0, 10
    SET 5, F_DEFAULT
    mov x0, x19
    CSTR x1, "drop_chances"
    mov x2, sp
    bl _entsave_nbt
    EXPECT "nothing kept when all are the default", w0, 0
    MOB vex
    CHANCE "a vex keeps its sword", 0, 0
    CHANCE "not its off hand", 1, F_DEFAULT
    MOB pillager
    CHANCE "a raider without a banner", 5, F_DEFAULT
    WEAR 5, white_banner
    WEAR 0, crossbow
    CHANCE "a captain's banner", 5, F_TWO
    SET 1, 0x3f000000
    CHANCE "storing another slot keeps it", 5, F_TWO
    CHANCE "the slot", 1, 0x3f000000
    CHANCE "its crossbow", 0, F_DEFAULT
    LEAVE

; DIE: _gear_drop as Ldeath calls it
.macro DIE attacker, player
    ADR x0, _stub_level
    mov x1, x19
    mov x2, \attacker
    mov w3, #\player
    CKCALL _gear_drop
.endm
; Lsame() -> w0 1 when the mob x19's random is as Lwas
.macro KEEPRNG
    ldp q0, q1, [x19, #EN_RNG]
    ADR x9, Lwas
    stp q0, q1, [x9]
.endm
.macro SAMERNG what
    ADR x9, Lwas
    ldr x10, [x9]
    ldr x11, [x19, #EN_RNG]
    cmp x10, x11
    cset w0, eq
    CHECK "\what", #0
.endm
Lt_drop:
    ENTER
    ADR x9, _ent_g
    ADR x10, Linv
    str x10, [x9, #G_INV]
    MOB zombie
    WEAR 0, iron_sword
    KEEPRNG
    DIE #0, 0
    DROPS "nothing when no player did it", 0
    SAMERNG "and no draw"
    ldr w9, [x19, #EN_EQUIP+SK_COUNT]
    EXPECT "it still has it", w9, 1
    SET 0, 0
    DIE #1, 1
    DROPS "never at chance 0", 0
    SAMERNG "nor a draw"
    MOB zombie
    WEAR 5, diamond_helmet, 1, 7
    SET 5, F_TWO
    DIE #0, 0
    DROPS "above 1 it drops for anyone", 1
    ADR x9, Lgot
    ldr w9, [x9, #SK_DAMAGE]
    EXPECT "as worn as it was", w9, 7
    ldr w9, [x19, #EN_EQUIP+5*SK_SIZE+SK_COUNT]
    EXPECT "the slot is empty", w9, 0
    MOB zombie
    WEAR 5, diamond_helmet
    SET 5, 0x3f800000
    DIE #0, 0
    DROPS "1 is not above 1: not without a player", 0
    MOB zombie
    WEAR 5, diamond_helmet
    add x20, x19, #EN_EQUIP+5*SK_SIZE
    COMP x20, enchantments, vanishing_curse
    SET 5, F_TWO
    KEEPRNG
    DIE #1, 1
    DROPS "a vanishing thing is gone", 0
    SAMERNG "without a draw"
    MOB zombie
    WEAR 5, diamond_helmet, 1, 363
    SET 5, F_TWO
    DIE #1, 1
    DROPS "worn through (363 of 363): nothing falls", 0
    ldr w9, [x19, #EN_EQUIP+5*SK_SIZE+SK_COUNT]
    EXPECT "but it is off", w9, 0
    MOB zombie
    WEAR 1, stick, 9
    SET 1, F_TWO
    DIE #0, 0
    ADR x9, Lgot
    ldr w9, [x9, #SK_COUNT]
    EXPECT "a whole stack", w9, 9
    str xzr, [x19, #EN_AI]
    WEAR 1, stick, 9
    DIE #0, 0
    DROPS "what has no mind has its own way", 1
    LEAVE

; Lodds(w0 0 the player's bare hand, 1 Looting 3, 2 Looting 3 through an arrow, w1 threshold): an iron sword (250) and an
; iron chestplate (240) on SEEDS zombies, next to the draws by hand
Lodds:
    ENTER 64
    mov w26, w0
    fmov s10, w1
    mov w25, #0                     ; mistakes
    mov w27, #0                     ; drops
    mov w24, #1
    ADR x9, Linv
    mov x20, x9
    STACK iron_sword
    cbz w26, 1f
    COMP x20, enchantments, looting, 3
1:  MOB zombie
    mov w28, #1
    cmp w26, #2
    b.ne 11f
    ADR x28, Lfakearrow
11: add x0, x19, #EN_RNG
    SEED x24
    bl _lr_seed
    WEAR 0, iron_sword
    WEAR 4, iron_chestplate
    ADR x0, Llr
    SEED x24
    bl _lr_seed
    mov w21, #0                     ; how many should fall
    mov w23, #0                     ; damage of the last
    mov w22, #250
2:  ADR x0, Llr
    bl _lr_float
    fcmp s0, s10
    b.ge 3f
    ADR x0, Llr
    sub w1, w22, #3
    bl _lr_bound
    add w1, w0, #1
    ADR x0, Llr
    bl _lr_bound
    cbz w0, 3f                      ; worn through
    add w21, w21, #1
    sub w23, w22, w0
3:  cmp w22, #240
    mov w22, #240
    b.ne 2b
    DIE x28, 1
    ADR x9, Lndrop
    ldr w9, [x9]
    add w27, w27, w9
    cmp w9, w21
    cinc w25, w25, ne
    cbz w21, 4f
    ADR x9, Lgot
    ldr w9, [x9, #SK_DAMAGE]
    cmp w9, w23
    cinc w25, w25, ne
4:  ADR x9, Llr
    ldr x10, [x9]
    ldr x11, [x19, #EN_RNG]
    cmp x10, x11
    cinc w25, w25, ne
    add w24, w24, #1
    cmp w24, #SEEDS
    b.ls 1b
    EXPECT "seeds with another outcome than by hand", w25, 0
    cmp w27, #0
    cset w0, gt
    CHECK "some fell", x27
    mov w0, w27
    LEAVE
.data
.p2align 3
Lfakearrow: .space EN_SIZE
.text
Lt_wear:
    ENTER 16
    ADR x9, Lfakearrow
    mov w10, #0x7fffffff
    str w10, [x9, #EN_OWNER]
    mov w0, #0
    MOV32 w1, F_DEFAULT
    bl Lodds
    mov w20, w0
    mov w0, #1
    MOV32 w1, F_LOOT3
    bl Lodds
    mov w21, w0
    mov w0, #2
    MOV32 w1, F_LOOT3
    bl Lodds
    cmp w21, w20
    ccmp w0, w21, #0, gt
    cset w0, eq
    CHECK "Looting finds more, an arrow as many", x21
    stp x20, x21, [sp]
    CSTR x0, "  of 1200 pieces %lld fell, with Looting 3 %lld\n"
    bl _printf
    LEAVE

Lt_equip:
    ENTER 32
    mov x20, sp
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    MOB zombie
    STACK stick, 5
    GEZERO
    TAKE "an empty hand takes the stack", 5, 0, 5
    ldp d8, d9, [x19, #EN_POS]
    GECOUNT "which is heard", GE_equip, 1
    ADR x9, ge_rec
    ldr x10, [x9, #8]
    ldr w11, [x9, #4]
    ldp d0, d1, [x9, #24]
    cmp x10, x19
    ccmn w11, #1, #0, eq
    fccmp d0, d8, #0, eq
    fccmp d1, d9, #0, eq
    cset w0, eq
    CHECK "where the mob is, by the mob", #0
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_PERSIST
    cset w0, ne
    CHECK "it stays for good", #0
    CHANCE "and drops it", 0, F_TWO
    STACK wooden_sword
    TAKE "a sword beats a stick", 1, 0, 1
    DROPS "the sticks always fall now", 1
    STACK stone_sword
    TAKE "stone beats wood", 1, 0, 1
    STACK wooden_sword
    GEZERO
    TAKE "wood does not beat stone", 0
    GECOUNT "what it leaves is not heard", GE_equip, 0
    STACK stone_sword, 1, 3
    TAKE "nor a worn one a new one", 0
    STACK iron_helmet
    TAKE "a helmet goes on the head", 1, 5, 1
    STACK leather_helmet
    TAKE "a worse one is no use with a full hand", 0
    STACK diamond_helmet
    TAKE "a better one is", 1, 5, 1
    STACK netherite_helmet
    TAKE "the tougher of two with 3 armor", 1, 5, 1
    STACK diamond_helmet
    TAKE "not back", 0
    STACK shield
    TAKE "a shield into the off hand", 1, 1, 1
    STACK shield
    TAKE "which is never replaced", 0
    STACK saddle
    TAKE "no saddle", 0
    STACK wolf_armor
    TAKE "no wolf armor", 0
    MOB zombie
    STACK iron_boots
    TAKE "boots", 1, 2, 1
    STACK leather_boots
    TAKE "worse boots go into an empty hand", 1, 0, 1
    MOB zombie
    STACK carved_pumpkin, 3
    TAKE "one pumpkin of three on the head", 1, 5, 1
    TAKE "the rest into the hand", 3, 0, 3
    MOB zombie
    WEAR 5, leather_helmet
    WEAR 0, stick
    add x21, x19, #EN_EQUIP+5*SK_SIZE
    COMP x21, enchantments, binding_curse
    STACK diamond_helmet
    TAKE "a bound helmet stays on", 0
    ; the same thing twice
    MOB zombie
    WEAR 0, iron_sword, 1, 10
    STACK iron_sword, 1, 10
    TAKE "the same again is no use", 0
    STACK iron_sword, 1, 9
    TAKE "less worn", 1, 0, 1
    STACK iron_sword, 1, 9
    COMP x20, custom_name, "Bob", 0
    TAKE "with a name", 1, 0, 1
    STACK iron_sword, 1, 99
    COMP x20, enchantments, sharpness, 1
    TAKE "with more enchantments, however worn", 1, 0, 1
    ; what they like
    MOB skeleton
    WEAR 0, bow
    STACK diamond_sword
    TAKE "a skeleton keeps its bow", 0
    MOB skeleton
    WEAR 0, diamond_sword
    STACK bow
    TAKE "and takes one for a sword", 1, 0, 1
    MOB zombie
    WEAR 0, diamond_sword
    STACK bow
    TAKE "a zombie does not", 0
    MOB drowned
    WEAR 0, nautilus_shell
    STACK trident
    TAKE "a drowned never gives its shell away", 0
    ; the stack's own list of who may wear it
    .macro ALLOW kind:vararg
        STACK iron_helmet
        ADR x0, Lnw
        bl _nbtw_init
        ADR x0, Lnw
        CSTR x1, ""
        bl _nbtw_begin
        ADR x0, Lnw
        CSTR x1, "minecraft:equippable"
        bl _nbtw_begin
        ADR x0, Lnw
        CSTR x1, "slot"
        CSTR x2, "feet"
        bl _nbtw_string
        \kind
        ADR x0, Lnw
        bl _nbtw_end
        mov x0, x20
        bl Lapply
    .endm
    .macro ONE name
        ADR x0, Lnw
        CSTR x1, "allowed_entities"
        CSTR x2, "\name"
        bl _nbtw_string
    .endm
    .macro MANY n, name
        ADR x0, Lnw
        CSTR x1, "allowed_entities"
        mov w2, #8
        mov w3, #\n
        bl _nbtw_list
      .if \n
        ADR x0, Lnw
        mov x1, #0
        CSTR x2, "minecraft:cow"
        bl _nbtw_string
        ADR x0, Lnw
        mov x1, #0
        CSTR x2, "\name"
        bl _nbtw_string
      .endif
    .endm
    MOB zombie
    ALLOW ONE "zombie"
    TAKE "a helmet for zombies' feet", 1, 2, 1
    MOB zombie
    ALLOW ONE "minecraft:skeleton"
    TAKE "for skeletons only", 0
    MOB zombie
    ALLOW MANY 2, "zombie"
    TAKE "in a list", 1, 2, 1
    MOB zombie
    ALLOW MANY 0, ""
    TAKE "for nobody", 0
    MOB zombie
    ALLOW ONE "#minecraft:skeletons"
    TAKE "a tag without it", 0
    MOB skeleton
    ALLOW ONE "#skeletons"
    TAKE "a tag with it", 1, 2, 1
    ; what was there by nature falls when float - 0.1 < 0.085
    mov w24, #1
    mov w25, #0
    mov w26, #0
1:  MOB zombie
    add x0, x19, #EN_RNG
    SEED x24
    bl _lr_seed
    WEAR 0, wooden_sword
    STACK iron_sword
    mov x0, x19
    mov x1, x20
    bl _gear_equip
    ADR x0, Llr
    SEED x24
    bl _lr_seed
    ADR x0, Llr
    bl _lr_float
    MOV32 w9, 0x3dcccccd
    fmov s1, w9
    fsub s0, s0, s1
    MOV32 w9, F_DEFAULT
    fmov s1, w9
    fcmp s0, s1
    cset w9, mi
    ADR x10, Lndrop
    ldr w10, [x10]
    add w26, w26, w10
    cmp w9, w10
    cinc w25, w25, ne
    add w24, w24, #1
    cmp w24, #SEEDS
    b.ls 1b
    EXPECT "the old sword falls or not as by hand", w25, 0
    cmp w26, #SEEDS/10
    cset w0, gt
    CHECK "and falls at times", x26
    LEAVE

; GROUND name, n, dx (f64 bits), delay: an item entity beside the mob; w0 = 1 after a tick when it is gone or smaller
.macro GROUND name, n=1, x=0x4021000000000000, delay=0
    ADR x0, _stub_level
    CSTR x0, "minecraft:item"
    bl _ent_find
    mov w1, w0
    ADR x0, _stub_level
    MOV64 x9, \x
    fmov d0, x9
    MOV64 x9, 0x4050000000000000
    fmov d1, x9
    fmov d2, #8.5
    bl _ent_spawn
    mov x20, x0
    CSTR x0, "minecraft:\name"
    bl _item_find
    mov w1, w0
    add x0, x20, #EN_STACK
    mov w2, #\n
    bl _item_set
    mov w9, #\delay
    str w9, [x20, #EN_PICKUP]
.endm
.macro LOOKS flags=HDF_LOOT
    mov w9, #\flags
    str w9, [x19, #HD_FLAGS]
    ADR x0, _stub_level
    CKCALL _gear_tick
.endm
.macro GONE what, yes
    ldr w9, [x20, #EN_FLAGS]
    ubfx w9, w9, #15, #1
    EXPECT "\what", w9, \yes
.endm
.set IE_BITS, EN_DATA0+4
.set IE_THROWER, EN_EXTRA
.data
.p2align 3
Ladv: .long 0, 0                    ; calls, the stack's count
    .quad 0                         ; the mob
.text
FN _adv_item_entity                 ; (w0 TR_*, SK*, EN*)
    ADR x9, Ladv
    cmp w0, #21                     ; thrown_item_picked_up_by_entity
    b.ne 1f
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ldr w10, [x1, #SK_COUNT]
    str w10, [x9, #4]
    str x2, [x9, #8]
1:  ret
Lt_tick:
    ENTER
    MOB zombie
    GROUND iron_sword
    LOOKS 0
    GONE "one that does not pick up things", 0
    LOOKS
    GONE "one that does", 1
    ldr w9, [x19, #EN_EQUIP+SK_COUNT]
    EXPECT "it has the sword", w9, 1
    MOB zombie
    GROUND iron_sword, 1, 0x4023d70a3d70a3d7        ; 9.92: 0.3 + 1 + 0.125 = 1.425 is the reach
    LOOKS
    GONE "1.42 away", 1
    MOB zombie
    GROUND iron_sword, 1, 0x4023e147ae147ae1        ; 9.94
    LOOKS
    GONE "1.44 away", 0
    MOB zombie
    GROUND iron_sword, 1, 0x4021000000000000, 1
    LOOKS
    GONE "not before its delay is over", 0
    ADR x9, _ent_g
    str wzr, [x9, #G_GRIEF]
    str wzr, [x20, #EN_PICKUP]
    LOOKS
    GONE "not without mobGriefing", 0
    ADR x9, _ent_g
    mov w10, #1
    str w10, [x9, #G_GRIEF]
    LOOKS
    GONE "then again", 1
    MOB zombie
    GROUND carved_pumpkin, 5
    WEAR 0, iron_sword
    str wzr, [x20, #IE_BITS]
    mov x9, #0x51                   ; somebody else threw it
    mov x10, #0x52
    str x9, [x20, #IE_THROWER]
    str x10, [x20, #(IE_THROWER+8)]
    GOT x11, _passive_player_uuid
    stp x9, x9, [x11]
    mov w9, #1
    str w9, [x20, #IE_BITS]
    LOOKS
    GONE "a part of a stack", 0
    ADR x9, Ladv
    ldr w9, [x9]
    EXPECT "not thrown by the player", w9, 0
    ldr w9, [x20, #EN_STACK+SK_COUNT]
    EXPECT "four stay", w9, 4
    MOB zombie
    GROUND carved_pumpkin, 5
    WEAR 0, iron_sword
    str wzr, [x20, #IE_BITS]
    mov x9, #0x51
    str x9, [x20, #IE_THROWER]
    str x9, [x20, #(IE_THROWER+8)]
    LOOKS
    ADR x9, Ladv
    ldr w9, [x9]
    EXPECT "nobody threw it", w9, 0
    MOB zombie
    GROUND carved_pumpkin, 5
    WEAR 0, iron_sword
    mov x9, #0x51
    str x9, [x20, #IE_THROWER]
    str x9, [x20, #(IE_THROWER+8)]
    mov w9, #1
    str w9, [x20, #IE_BITS]
    LOOKS
    ADR x9, Ladv
    ldr w9, [x9]
    EXPECT "an item of the player's: told once", w9, 1
    ADR x9, Ladv
    ldr w9, [x9, #4]
    EXPECT "with the whole stack", w9, 5
    ADR x9, Ladv
    ldr x9, [x9, #8]
    cmp x9, x19
    cset w9, eq
    EXPECT "and the mob", w9, 1
    MOB zombie
    GROUND glow_ink_sac
    LOOKS
    GONE "no glow ink for a zombie", 0
    MOB zombified_piglin
    GROUND glow_ink_sac
    LOOKS
    GONE "but for a zombified piglin", 1
    MOB piglin_brute
    GROUND diamond_axe
    LOOKS
    GONE "a brute leaves a diamond axe", 0
    MOB piglin_brute
    GROUND golden_axe
    LOOKS
    GONE "not a golden one", 1
    MOB skeleton
    GROUND iron_spear
    LOOKS
    GONE "no spear for a skeleton", 0
    MOB zombie
    GROUND iron_spear
    LOOKS
    GONE "one for a zombie", 1
    MOB wither_skeleton
    GROUND bow
    LOOKS
    GONE "a wither skeleton dislikes a bow", 0
    MOB zombie
    GROUND egg
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_BABY
    str w9, [x19, #EN_FLAGS]
    ADR x9, Lveh
    mov w10, #77
    str w10, [x9]
    LOOKS
    GONE "a baby that rides leaves an egg", 0
    ADR x9, Lveh
    str wzr, [x9]
    LOOKS
    GONE "on foot it takes it", 1
    MOB pillager
    GROUND iron_sword
    LOOKS
    GONE "a pillager has its own way", 0
    MOB cow
    GROUND iron_sword
    LOOKS
    GONE "a cow has none", 0
    LEAVE

Lt_carried:
    ENTER
    MOB enderman
    DIE #0, 0
    DROPS "an enderman with empty hands", 0
    mov w9, #321
    str w9, [x19, #EN_DATA0]
    DIE #0, 0
    DROPS "its block falls, whoever did it", 1
    ADR x9, Lbstate
    ldr w9, [x9]
    EXPECT "the table of that state", w9, 321
    ITEM w20, diamond_axe
    ADR x9, Lbtool
    ldr w9, [x9]
    sub w9, w9, w20
    EXPECT "broken with a diamond axe", w9, 0
    ADR x9, Lbench
    ldr w9, [x9]
    EXPECT "with the enderman's enchantment", w9, 6
    LEAVE
