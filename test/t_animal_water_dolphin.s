; animal_water_dolphin.s over the real entities, paths, items and data pack:
;   python3 test/animal_water_ref.py
;   R=-Wa,-defsym; ASFLAGS="$R,REAL_ENTITY=1 $R,REAL_AI=1" TN=animal_water_dolphin tools/t.sh animal_water animal_land_ops \
;     animal_water_brain animal_water_axolotl animal_water_dolphin animal_water_frog animal_water_allay animal_water_nautilus animal_land \
;     animal_land_goat passive nbt rng jmath json pack entity ../test/stub_piston itement item loot player blocks aicore path ray ../test/stub_passive
; dol.bin: thrown items worked out by test/animal_water_ref.py from the Rust source alone; the hearts at seeds 119 and 1 are
; Horizon's own test (dolphin.rs treasure_play_tests). The other numbers are arithmetic from dolphin.rs and goals.rs.
.set AWATER_DEFS_ONLY, 1
.include "test.inc"
.include "parity.inc"
.include "../animal_water.s"
.set ANIMAL_DEFS_ONLY, 1
.include "../animal_land_ops.s"
.include "../../test/animal_water_help.inc"
.include "advance.inc"

.set FISH, W_U
.set MOIST, W_U+4
.set HOME, AI_USER
.set TIF_SWIM, 512
.set F10, 0x41200000
.set F9, 0x41100000
.set D3, 0x4008000000000000
.set D5, 0x4014000000000000
.set IE_THROWER, EN_EXTRA
.set IE_BITS, EN_DATA0+4
.comm _veh_kind,1024,2
.zerofill __DATA,__bss,gstate,128,3
.zerofill __DATA,__bss,near,16,3        ; how often a treasure was looked for, the radius
.zerofill __DATA,__bss,grace,8,3        ; how often, ticks
.zerofill __DATA,__bss,credit,32,3      ; the last thrower's credit: how often, TR_*, count of the stack, spare, EN*, its mouth then
.zerofill __DATA,__bss,events,8,3       ; how often, the last
.zerofill __DATA,__bss,box6,48,3
.zerofill __DATA,__bss,found,64,3
.section __DATA,__data
.p2align 2
treasure: .long 40, 2, 40
nowhere: .long 0
.text
.globl _adv_item_entity
_adv_item_entity:
    ADR x9, credit
    ldr w10, [x9]
    add w10, w10, #1
    ldr w11, [x1, #SK_COUNT]
    stp w10, w0, [x9]
    str w11, [x9, #8]
    str x2, [x9, #16]
    ldr w11, [x2, #EN_EQUIP + SK_COUNT]
    str w11, [x9, #24]
    ret
; thrown(x0 item EN*, w1 1 by the player, 0 by somebody whose id differs in one bit): and nobody has credit yet
thrown:
    ADR x9, credit
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    ADR x9, _passive_player_uuid
    mov x10, #0x77
    mov x11, #0x99
    stp x10, x11, [x9]
    eor w1, w1, #1
    eor x11, x11, x1
    str x10, [x0, #IE_THROWER]
    str x11, [x0, #(IE_THROWER+8)]
    mov w10, #1
    str w10, [x0, #IE_BITS]
    ret

; GO goal, member (0 use, 8 cont, 16 start, 24 stop, 32 tick), params: one function of a goal, with its state in gstate
.macro GO goal, member, params=0
    ADR x9, \goal
    ldr x9, [x9, #\member]
    mov x0, x19
    ldr x1, [x19, #EN_AI]
    ADR x2, gstate
.ifc \params,0
    mov x3, #0
.else
    ADR x3, \params
.endif
    blr x9
.endm
.macro FRESH
    ADR x9, gstate
    movi v0.2d, #0
    stp q0, q0, [x9]
    stp q0, q0, [x9, #32]
.endm
.macro OWNSEED n
    add x0, x19, #EN_RNG
    mov w1, #\n
    bl _lr_seed
.endm
.macro COUNT sym, v, name
    ADR x9, \sym
    ldr w0, [x9]
    EQ w0, \v, "\name"
.endm
.macro ISD off, want, name          ; a double of x19
    MOV32 x9, \off
    ldr x0, [x19, x9]
    MOV64 x9, \want
    cmp x0, x9
    cset w0, eq
    CHECK "\name", #0
.endm

FN _main
    ENTER 64
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP animal_water_dolphin: no data pack"
    bl _puts
    b Ldone
1:  bl setup
    ADR x9, _awater_grace_fn
    ADR x10, ongrace
    str x10, [x9]
    ADR x9, _passive_event_fn
    ADR x10, onevent
    str x10, [x9]
    ADR x9, _ai_world
    mov w10, #2                     ; AWF_GRIEF
    str w10, [x9]
    bl body
    bl dry
    bl hop
    bl throws
    bl toys
    bl clicks
    bl treasures
    bl swimmer
    bl jump
    bl breath
    bl water
    bl rider
    bl trail
    bl keeping
Ldone:
    CSTR x0, "animal_water_dolphin"
    bl _t_done
    LEAVE
ongrace:
    ADR x9, grace
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w0, [x9]
    ret
onevent:
    ADR x9, events
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w1, [x9]
    ret
.globl _loc_near
_loc_near:                          ; locate.s: (name, from, out, radius)
    ADR x9, near
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w3, [x9]
    ADR x9, nowhere
    ldr w9, [x9]
    cbnz w9, 1f
    ADR x9, treasure
    ldr x10, [x9]
    ldr w11, [x9, #8]
    str x10, [x2]
    str w11, [x2, #8]
    ret
1:  mov x0, #0
    ret
block:                              ; (x0 name, w1, w2, w3)
    ENTER
    mov w19, w1
    mov w20, w2
    mov w21, w3
    bl _st_find
    mov w4, w0
    ADR x0, _stub_level
    mov w1, w19
    mov w2, w20
    mov w3, w21
    mov w5, #0
    bl _lvl_set
    LEAVE

; ---------------------------------------------------------------- what it is
body:
    ENTER
    mov w0, #1
    bl tank
    SPAWN x19, dolphin, DHALF, D3, DHALF
    IS x19, EN_AIR, 4800, "its air"
    IS x19, MOIST, 2400, "its skin is wet"
    IS x19, EN_HEALTH, F10, "10 health"
    IS x19, EN_WIDTH, 0x3f666666, "0.9 wide"
    IS x19, EN_WIDTH+4, 0x3f19999a, "0.6 high"
    ldr x20, [x19, #EN_AI]
    IS x20, AI_HEADX, F1, "its head hardly turns: x"
    IS x20, AI_HEADY, F1, "y"
    mov x0, x19
    mov w1, #-24000
    bl _awater_set_age
    IS x19, EN_WIDTH, 0x3f15c28f, "a young one: width"
    IS x19, EN_WIDTH+4, 0x3ec7ae15, "height"
    IS x19, E_EYE, 0x3dc00000, "eye"
    ; under water its air runs down, one breath gives all of it back
    SPAWN x19, dolphin, DHALF, D3, DHALF
    ALL 1
    PUT x19, EN_AIR, 3000
    ALL 5
    IS x19, EN_AIR, 2995, "under water"
    mov w0, #0
    bl tank
    SPAWN x19, dolphin
    PUT x19, EN_AIR, 3000
    ALL 1
    IS x19, EN_AIR, 4800, "one breath"
    NOAI x19, 1
    PUT x19, EN_AIR, 7
    ALL 1
    IS x19, EN_AIR, 4800, "without AI it never lacks air"
    SPAWN x19, axolotl
    ldr x20, [x19, #EN_AI]
    IS x20, AI_HEADX, F1, "an axolotl's head too: x"
    IS x20, AI_HEADY, F1, "y"
    LEAVE

; ---------------------------------------------------------------- Dolphin.tick on land
dry:
    ENTER
    mov w0, #0
    bl tank
    SPAWN x19, dolphin
    ALL 10
    IS x19, MOIST, 2390, "10 ticks on land"
    PUT x19, MOIST, 2
    ALL 1
    IS x19, EN_HEALTH, F10, "one tick left"
    ALL 1
    IS x19, MOIST, 0, "dry"
    IS x19, EN_HEALTH, F9, "1 damage"
    ALL 9
    IS x19, EN_HEALTH, F9, "not in the ticks after a hit"
    ALL 3
    IS x19, EN_HEALTH, 0x41000000, "then again"
    NOAI x19, 1
    ldr w20, [x19, #MOIST]
    ALL 3
    ldr w0, [x19, #MOIST]
    cmp w0, w20
    cset w0, eq
    CHECK "without AI it does not dry", #0
    mov w0, #1
    bl tank
    SPAWN x19, dolphin, DHALF, D3, DHALF
    PUT x19, MOIST, 5
    ALL 1
    IS x19, MOIST, 2400, "in water at once"
    LEAVE

hop:                                ; on the ground: three floats of its own; seed 7
    ENTER 32
    mov w0, #0
    bl tank
    SPAWN x19, dolphin
    BITS x19, EF2_GROUND
    str xzr, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+8]
    str xzr, [x19, #EN_VEL+16]
    OWNSEED 7
    mov x0, sp
    mov w1, #7
    bl _lr_seed
    mov x0, x19
    bl _dol_post
    ldr w0, [x19, #EN_FLAGS]
    and w0, w0, #EF2_GROUND
    EQ w0, 0, "off the ground"
    ISD EN_VEL+8, DHALF, "up by a half"
.irp o, 0, 16
    mov x0, sp
    bl _lr_float
    fadd s0, s0, s0
    fmov s1, #1.0
    fsub s0, s0, s1
    MOV32 w9, 0x3e4ccccd
    fmov s1, w9
    fmul s0, s0, s1
    fcvt d0, s0
    ldr d1, [x19, #EN_VEL+\o]
    fcmp d0, d1
    cset w0, eq
    CHECK "sideways", #\o
.endr
    mov x0, sp
    bl _lr_float
    MOV32 w9, 0x43b40000
    fmov s1, w9
    fmul s0, s0, s1
    ldr s1, [x19, #EN_YAW]
    fcmp s0, s1
    cset w0, eq
    CHECK "it faces anywhere", #0
    LEAVE

; ---------------------------------------------------------------- items
; item(x0 name, w1 how many, d0-d2) -> x0 EN*
put:
    ENTER 80
    stp d0, d1, [sp]
    str d2, [sp, #16]
    stp xzr, xzr, [sp, #32]
    stp xzr, xzr, [sp, #48]
    mov w19, w1
    bl _item_find
    mov w1, w0
    add x0, sp, #32
    mov w2, w19
    bl _item_set
    ADR x0, _stub_level
    add x1, sp, #32
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    bl _ent_drop
    str xzr, [x0, #EN_VEL]
    str xzr, [x0, #EN_VEL+8]
    str xzr, [x0, #EN_VEL+16]
    LEAVE
; around(x19) -> w0 how many other things near it, x1 the first
around:
    ENTER
    ADR x1, box6
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fmov d3, #2.0
    fsub d4, d0, d3
    fsub d5, d1, d3
    fsub d6, d2, d3
    stp d4, d5, [x1]
    fadd d4, d0, d3
    fadd d5, d1, d3
    stp d6, d4, [x1, #16]
    fadd d6, d2, d3
    stp d5, d6, [x1, #32]
    ADR x0, _stub_level
    ADR x2, found
    mov w3, #8
    bl _ent_in_box
    ADR x9, found
    mov w10, #0
    mov x1, #0
1:  cbz w0, 2f
    ldr x11, [x9], #8
    sub w0, w0, #1
    cmp x11, x19
    b.eq 1b
    cmp w10, #0
    csel x1, x11, x1, eq
    add w10, w10, #1
    b 1b
2:  mov w0, w10
    LEAVE
; hold(x19, w0 count): cod in its mouth
hold:
    ENTER
    mov w20, w0
    CSTR x0, "minecraft:cod"
    bl _item_find
    mov w1, w0
    add x0, x19, #EN_EQUIP
    mov w2, w20
    bl _item_set
    LEAVE

throws:
    ENTER
    CSTR x0, "build/t_animal_water/dol.bin"
    ADR x1, recn
    bl _rt_read_file
    cbnz x0, 1f
    CSTR x0, "SKIP throws: run test/animal_water_ref.py"
    bl _puts
    LEAVE
1:  mov x20, x0
    mov w21, #0
2:  mov w9, #48
    umaddl x22, w21, w9, x20
    mov w0, #1
    bl tank
    SPAWN x19, dolphin, DHALF, D3, DHALF
    FRESH
    GO _gl_dol_play, 0
    cbz w0, 3f
    mov w0, #0
    CHECK "nothing to play with", x21
3:  mov w0, #3
    bl hold
    ldp w9, w10, [x22, #4]
    stp w9, w10, [x19, #EN_YAW]
    add x0, x19, #EN_RNG
    ldr w1, [x22]
    bl _lr_seed
    GO _gl_dol_play, 0
    CHECK "it plays", x21
    GO _gl_dol_play, 32
    ldr w0, [x19, #EN_EQUIP + SK_ITEM]
    cmp w0, #0
    cset w0, eq
    CHECK "its mouth is empty", x21
    ldr x9, [x19, #EN_RNG]
    ldr x10, [x22, #40]
    cmp x9, x10
    cset w0, eq
    CHECK "two draws", x21
    bl around
    mov x23, x1
    cmp w0, #1
    cset w0, eq
    CHECK "one item", x21
    cbz x23, 4f
    ldp x9, x10, [x23, #EN_VEL]
    ldr x11, [x23, #EN_VEL+16]
    ldp x12, x13, [x22, #16]
    ldr x14, [x22, #32]
    cmp x9, x12
    ccmp x10, x13, #0, eq
    ccmp x11, x14, #0, eq
    cset w0, eq
    CHECK "thrown", x21
    ldr w0, [x23, #EN_PICKUP]
    cmp w0, #40
    cset w0, eq
    CHECK "for 40 ticks nobody's", x21
    ldr w0, [x23, #EN_STACK + SK_COUNT]
    cmp w0, #3
    cset w0, eq
    CHECK "all three", x21
    ldr x9, [x23, #IE_THROWER]
    ldr x10, [x19, #EN_UUID]
    cmp x9, x10
    cset w0, eq
    CHECK "its own", x21
4:  add w21, w21, #1
    cmp w21, #64
    b.lo 2b
    LEAVE

toys:
    ENTER
    mov w0, #1
    bl tank
    SPAWN x19, dolphin, DHALF, D3, DHALF
    FRESH
    GO _gl_dol_item, 0
    EQ w0, 0, "no toy"
    AT 0x4014000000000000, D3, DHALF
    CSTR x0, "minecraft:cod"
    mov w1, #2
    bl put
    mov x21, x0
    GO _gl_dol_item, 0
    EQ w0, 0, "not one just dropped"
    PUT x21, EN_PICKUP, 0
    GO _gl_dol_item, 0
    EQ w0, 1, "one that floats"
    bl quiet
    GO _gl_dol_item, 16
    CSTR x0, "minecraft:entity.dolphin.play"
    bl heard
    EQ w0, 1, "it is glad"
    mov x0, x19
    bl _nav_done
    EQ w0, 0, "on its way"
    ; it takes the whole stack
    ldp x9, x10, [x19, #EN_POS]
    stp x9, x10, [x21, #EN_POS]
    ldr x9, [x19, #EN_POS+16]
    str x9, [x21, #EN_POS+16]
    mov x0, x21
    mov w1, #1
    bl thrown
    ADR x9, _ai_world
    str wzr, [x9]
    mov x0, x19
    bl _dol_post
    IS x19, EN_EQUIP + SK_COUNT, 0, "not without mob griefing"
    ADR x9, _ai_world
    mov w10, #2
    str w10, [x9]
    mov x0, x19
    bl _dol_post
    IS x19, EN_EQUIP + SK_COUNT, 2, "two in its mouth"
    ldr w0, [x21, #EN_FLAGS]
    tst w0, #EF2_REMOVED
    cset w0, ne
    CHECK "gone from the water", #0
    ADR x9, credit
    ldp w22, w23, [x9]
    EQ w22, 1, "who threw it is told once"
    EQ w23, TR_THROWN_ITEM_PICKED_UP_BY_ENTITY, "of the right thing"
    ADR x9, credit
    ldr w0, [x9, #8]
    EQ w0, 2, "with the whole stack"
    ADR x9, credit
    ldr w0, [x9, #24]
    EQ w0, 0, "before it is in its mouth"
    ADR x9, credit
    ldr x0, [x9, #16]
    cmp x0, x19
    cset w0, eq
    CHECK "and by whom", #0
    ; stopping drops it, and it rests for up to 100 ticks
    OWNSEED 11
    GO _gl_dol_item, 24
    IS x19, EN_EQUIP + SK_COUNT, 0, "dropped"
    ADR x9, gstate
    ldr x9, [x9]
    ADR x10, _stub_level
    ldr x10, [x10, #LVL_TIME]
    sub x9, x9, x10
    cmp x9, #100
    cset w0, lo
    CHECK "it rests", #0
    ; one that somebody else threw
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    CSTR x0, "minecraft:cod"
    mov w1, #1
    bl put
    str wzr, [x0, #EN_PICKUP]
    mov w1, #0
    bl thrown
    mov x0, x19
    bl _dol_post
    IS x19, EN_EQUIP + SK_COUNT, 1, "it takes that too"
    ADR x9, credit
    ldr w0, [x9]
    EQ w0, 0, "but we threw nothing"
    ; an item on land is no toy
    mov w0, #0
    bl tank
    SPAWN x19, dolphin
    AT D3, D1, DHALF
    CSTR x0, "minecraft:cod"
    mov w1, #1
    bl put
    PUT x0, EN_PICKUP, 0
    FRESH
    GO _gl_dol_item, 0
    EQ w0, 0, "none on land"
    LEAVE

; ---------------------------------------------------------------- Dolphin.mobInteract
clicks:
    ENTER
    mov w0, #1
    bl tank
    SPAWN x19, dolphin, DHALF, D3, DHALF
    HELD stick
    bl click
    EQ w0, PR_PASS, "a stick"
    HELD cod
    bl quiet
    bl click
    EQ w0, PR_CONSUMED, "a cod"
    IS x19, FISH, 1, "it got fish"
    CSTR x0, "minecraft:entity.dolphin.eat"
    bl heard
    EQ w0, 1, "it eats"
    HELD tropical_fish
    bl click
    EQ w0, PR_CONSUMED, "every fish, again and again"
    PUT x19, FISH, 0
    mov x0, x19
    mov w1, #-24000
    bl _awater_set_age
    HELD salmon
    bl click
    EQ w0, PR_CONSUMED, "a young one eats"
    IS x19, W_AGE, -21600, "and grows by a tenth"
    IS x19, FISH, 0, "without leading anybody"
    ldr w9, [x19, #W_BITS]
    orr w9, w9, #WB_LOCKED
    str w9, [x19, #W_BITS]
    bl click
    IS x19, W_AGE, -21600, "one that stays young does not"
    IS x19, FISH, 1, "it leads"
    LEAVE

; ---------------------------------------------------------------- goals
treasures:
    ENTER
    mov w0, #1
    bl tank
    SPAWN x19, dolphin, DHALF, D3, DHALF
    ldr x20, [x19, #EN_AI]
    FRESH
    GO _gl_dol_treasure, 0
    EQ w0, 0, "without fish no treasure"
    PUT x19, FISH, 1
    PUT x19, EN_AIR, 99
    GO _gl_dol_treasure, 0
    EQ w0, 0, "nor out of breath"
    PUT x19, EN_AIR, 100
    GO _gl_dol_treasure, 0
    EQ w0, 1, "with both"
    ADR x9, events
    str xzr, [x9]
    GO _gl_dol_treasure, 16
    COUNT near, 1, "it looks once"
    COUNT near+4, 50, "50 wide"
    COUNT events, 1, "and is happy"
    COUNT events+4, 38, "event 38"
    GO _gl_dol_treasure, 8
    EQ w0, 1, "it goes on"
.irp seed, 119, 1                   ; Horizon's test: nextInt(40) is 0 with 119, not with 1
    mov x0, x19
    bl _nav_stop
    ldr w9, [x19, #EN_AGE]
    sub w9, w9, #1
    ADR x10, gstate
    stp wzr, w9, [x10]
    ADR x9, events
    str xzr, [x9]
    ADR x0, _stub_level
    add x0, x0, #LVL_RNG
    mov w1, #\seed
    bl _lr_seed
    GO _gl_dol_treasure, 32
    COUNT gstate, 0, "it finds a way"
.if \seed == 119
    COUNT events, 1, "hearts at 119"
.else
    COUNT events, 0, "none at 1"
.endif
.endr
    MOV32 w9, HOME
    add x9, x20, x9
    mov w10, #2                     ; the treasure is 2 blocks off
    stp w10, w10, [x9]
    str w10, [x9, #8]
    GO _gl_dol_treasure, 8
    EQ w0, 0, "it is there"
    GO _gl_dol_treasure, 24
    IS x19, FISH, 0, "and has done its part"
    PUT x19, FISH, 1
    ADR x9, nowhere
    mov w10, #1
    str w10, [x9]
    GO _gl_dol_treasure, 16
    GO _gl_dol_treasure, 8
    EQ w0, 0, "no treasure anywhere"
    GO _gl_dol_treasure, 24
    IS x19, FISH, 0, "it gives up"
    LEAVE

swimmer:
    ENTER
    mov w0, #1
    bl tank
    SPAWN x19, dolphin, DHALF, D3, DHALF
    FRESH
    AT D5, D3, DHALF
    mov w0, #0
    bl playerat
    GO _gl_dol_player, 0
    EQ w0, 0, "a player who does not swim"
    AT D5, D3, DHALF
    mov w0, #TIF_SWIM
    bl playerat
    GO _gl_dol_player, 0
    EQ w0, 1, "one who swims"
    GO _gl_dol_player, 16
    COUNT grace, 1, "dolphin's grace"
    COUNT grace+4, 100, "for 100 ticks"
    GO _gl_dol_player, 8
    EQ w0, 1, "it stays"
    mov x9, #1
    str x9, [x19, #EN_TARGET]
    GO _gl_dol_player, 0
    EQ w0, 0, "not with one it fights"
    str xzr, [x19, #EN_TARGET]
    AT 0x4026000000000000, D3, DHALF ; 11
    mov w0, #TIF_SWIM
    bl playerat
    GO _gl_dol_player, 0
    EQ w0, 0, "10.5 blocks is too far to begin"
    ADR x9, gstate
    mov w10, #1
    str w10, [x9]
    GO _gl_dol_player, 8
    EQ w0, 1, "but not to go on"
    AT 0x4031000000000000, D3, DHALF ; 17
    mov w0, #TIF_SWIM
    bl playerat
    GO _gl_dol_player, 8
    EQ w0, 0, "16.5 is"
    LEAVE

jump:
    ENTER
    mov w0, #1
    bl tank                         ; water up to y 6, air from y 7
    SPAWN x19, dolphin, DHALF, 0x4018000000000000, DHALF
    str wzr, [x19, #EN_YAW]         ; south
    mov w21, #0
    mov w22, #0
1:  add x0, x19, #EN_RNG            ; one try in five, by its own random
    mov w1, w21
    bl _lr_seed
    add x0, x19, #EN_RNG
    ldp x9, x10, [x0]
    ldp x11, x12, [x0, #16]
    ADR x0, lrcopy
    stp x9, x10, [x0]
    stp x11, x12, [x0, #16]
    mov w1, #5
    bl _lr_bound
    mov w23, w0
    FRESH
    GO _gl_dol_jump, 0
    cmp w23, #0
    cset w9, eq
    cmp w0, w9
    cset w0, eq
    CHECK "it jumps by seed", x21
    cmp w23, #0
    csel w22, w21, w22, eq
    add w21, w21, #1
    cmp w21, #40
    b.lo 1b
    CSTR x0, "minecraft:stone"      ; a stone 5 blocks ahead
    mov w1, #0
    mov w2, #6
    mov w3, #5
    bl block
    add x0, x19, #EN_RNG
    mov w1, w22
    bl _lr_seed
    GO _gl_dol_jump, 0
    EQ w0, 0, "not over stone"
    MOV32 w9, 0x43340000            ; the other way is free
    str w9, [x19, #EN_YAW]
    add x0, x19, #EN_RNG
    mov w1, w22
    bl _lr_seed
    GO _gl_dol_jump, 0
    EQ w0, 1, "north is free"
    str wzr, [x19, #EN_YAW]
    str xzr, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+8]
    str xzr, [x19, #EN_VEL+16]
    GO _gl_dol_jump, 16
    ISD EN_VEL, 0, "south: x"
    ISD EN_VEL+8, 0x3fe6666666666666, "up 0.7"
    ISD EN_VEL+16, 0x3fe3333333333333, "ahead 0.6"
    bl quiet
    FRESH
    GO _gl_dol_jump, 32
    GO _gl_dol_jump, 32
    CSTR x0, "minecraft:entity.dolphin.jump"
    bl heard
    EQ w0, 1, "one sound"
    IS x19, EN_PITCH, 0xc2459846, "nose up: atan2(-0.7, 0.6)"
    BITS x19, EF2_INWATER
    NOBITS x19, EF2_GROUND
    GO _gl_dol_jump, 8
    EQ w0, 1, "it flies"
    str xzr, [x19, #EN_VEL+8]
    PUT x19, EN_PITCH, F9
    GO _gl_dol_jump, 8
    EQ w0, 0, "level in water it is over"
    GO _gl_dol_jump, 32
    IS x19, EN_PITCH, 0x40e66666, "a fifth back to level: 7.2"
    GO _gl_dol_jump, 24
    IS x19, EN_PITCH, 0, "straight again"
    LEAVE

breath:
    ENTER
    mov w0, #1
    bl tank
    SPAWN x19, dolphin, DHALF, D3, DHALF
    ldr x20, [x19, #EN_AI]
    FRESH
    PUT x19, EN_AIR, 140
    GO _gl_breath_air, 0
    EQ w0, 0, "enough air"
    PUT x19, EN_AIR, 139
    GO _gl_breath_air, 0
    EQ w0, 1, "up for air"
    GO _gl_breath_air, 16
    mov x0, x19
    bl _nav_done
    EQ w0, 0, "it swims"
    LEAVE

water:
    ENTER
    mov w0, #0
    bl tank
    SPAWN x19, dolphin
    BITS x19, EF2_GROUND
    FRESH
    GO _gl_find_water, 0
    EQ w0, 0, "no water anywhere"
    mov w0, #1
    bl tank
    SPAWN x19, dolphin, DHALF, D3, DHALF
    NOBITS x19, EF2_INWATER
    BITS x19, EF2_GROUND
    mov w21, #1
    mov w22, #0
1:  add x0, x19, #EN_RNG
    mov w1, w21
    bl _lr_seed
    GO _gl_find_water, 0
    add w22, w22, w0
    add w21, w21, #1
    cmp w21, #20
    b.ls 1b
    cmp w22, #15
    cset w0, gt
    CHECK "water around", #0
    BITS x19, EF2_INWATER
    GO _gl_find_water, 0
    EQ w0, 0, "not in water"
    LEAVE

.section __DATA,__const
.p2align 2
pboat: .long 0
pnaut: .long 1
.text
rider:
    ENTER
    mov w0, #1
    bl tank
    SPAWN x19, dolphin, DHALF, D3, DHALF
    AT 0x4010000000000000, D3, DHALF
    ADR x0, _stub_level
    CSTR x0, "minecraft:oak_boat"
    bl _ent_find
    mov w1, w0
    ADR x9, _veh_kind
    mov w10, #1
    str w10, [x9, w1, uxtw #2]
    ADR x0, _stub_level
    AT 0x4010000000000000, D3, DHALF
    bl _ent_spawn
    mov x21, x0
    AT 0x4010000000000000, D3, DHALF
    mov w0, #0
    bl playerat
    FRESH
    GO _gl_dol_ridden, 0, pboat
    EQ w0, 0, "a player on foot"
    ldr w9, [x21, #EN_ID]
    ADR x10, _ai_player
    str w9, [x10, #PV_VEHICLE]
    str xzr, [x21, #EN_VEL]
    str xzr, [x21, #EN_VEL+16]
    GO _gl_dol_ridden, 0, pboat
    EQ w0, 0, "a boat at rest"
    MOV64 x9, 0x3fb999999999999a
    str x9, [x21, #EN_VEL]
    GO _gl_dol_ridden, 0, pnaut
    EQ w0, 0, "a boat is no nautilus"
    GO _gl_dol_ridden, 0, pboat
    EQ w0, 1, "a boat that moves"
    GO _gl_dol_ridden, 16, pboat
    GO _gl_dol_ridden, 8, pboat
    EQ w0, 1, "it follows"
    GO _gl_dol_ridden, 32, pboat
    COUNT gstate+8, 1, "near enough: ahead of it"
    COUNT gstate+4, 0, "at once"
    GO _gl_dol_ridden, 32, pboat
    COUNT gstate+4, 5, "again in 5"
    MOV64 x9, 0x4039000000000000    ; the player is 25 blocks on
    ADR x10, _ai_player
    str x9, [x10, #PV_POS]
    ADR x9, gstate
    str wzr, [x9, #4]
    GO _gl_dol_ridden, 32, pboat
    COUNT gstate+8, 0, "too far: behind it again"
    ADR x10, _ai_player
    str wzr, [x10, #PV_VEHICLE]
    GO _gl_dol_ridden, 8, pboat
    EQ w0, 0, "the player got off"
    LEAVE

trail:
    ENTER
    mov w0, #1
    bl tank
    SPAWN x19, dolphin, DHALF, D3, DHALF
    BITS x19, EF2_INWATER
    ADR x9, glows
    str wzr, [x9, #16]
    MOV64 x9, 0x3fc0000000000000    ; 0.125: squared below 0.03
    str x9, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+8]
    str xzr, [x19, #EN_VEL+16]
    mov x0, x19
    bl _dol_post
    COUNT glows+16, 0, "slow: no trail"
    MOV64 x9, 0x3fd0000000000000
    str x9, [x19, #EN_VEL]
    mov x0, x19
    bl _dol_post
    COUNT glows+16, 4, "fast: four particles"
    LEAVE

keeping:
    ENTER
    mov w0, #1
    bl tank
    SPAWN x19, dolphin, DHALF, D3, DHALF
    PUT x19, FISH, 1
    PUT x19, MOIST, 1234
    PUT x19, EN_AIR, 777
    mov x0, x19
    mov w1, #-500
    bl _awater_set_age
    mov x0, x19
    bl copy
    mov x23, x0
    CSTR x0, "GotFish"
    bl savedint
    EQ w0, 1, "GotFish"
    CSTR x0, "Moistness"
    bl savedint
    EQ w0, 1234, "Moistness"
    IS x23, FISH, 1, "saved fish"
    IS x23, MOIST, 1234, "saved skin"
    IS x23, W_AGE, -500, "saved age"
    IS x23, EN_AIR, 4800, "a save without Air has all of it"
    LEAVE
