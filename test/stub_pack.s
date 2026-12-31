; A tiny hand-made data pack for unit tests: the pack.s interface of docs/PARITY.md over the tables
; below. Link it instead of pack.s. Ids are this file's own: tests look things up by name or use the
; SP_* order of the state list. Coefficients and shapes are the ones the vanilla blocks have.
.include "macros.inc"
.include "parity.inc"

; ---------------------------------------------------------------- strings
.section __TEXT,__const
Lstrings: .byte 0
.macro STR label, text
\label: .asciz "\text"
.endm
STR Bair, "minecraft:air"
STR Bstone, "minecraft:stone"
STR Bslab, "minecraft:stone_slab"
STR Bwater, "minecraft:water"
STR Bice, "minecraft:ice"
STR Blava, "minecraft:lava"
STR Bcobweb, "minecraft:cobweb"
STR Bslime, "minecraft:slime_block"
STR Bsoul, "minecraft:soul_sand"
STR Bhoney, "minecraft:honey_block"
STR Bladder, "minecraft:ladder"
STR Bbubble, "minecraft:bubble_column"
STR Bfence, "minecraft:oak_fence"
STR Bsand, "minecraft:sand"
STR Bhay, "minecraft:hay_block"
STR Bfire, "minecraft:fire"
STR Bmagma, "minecraft:magma_block"
STR Bpowder, "minecraft:powder_snow"
STR Banvil, "minecraft:anvil"
STR Bchipped, "minecraft:chipped_anvil"
STR Bdamaged, "minecraft:damaged_anvil"
STR Bmoving, "minecraft:moving_piston"
STR Btrap, "minecraft:oak_trapdoor"
STR Bconcpow, "minecraft:white_concrete_powder"
STR Bconc, "minecraft:white_concrete"
STR Bgravel, "minecraft:gravel"
STR Btnt, "minecraft:tnt"
STR Isword, "minecraft:iron_sword"
STR Iingot, "minecraft:netherite_ingot"
STR Ihelmet, "minecraft:iron_helmet"
STR Tplayer, "minecraft:player"
STR Titem, "minecraft:item"
STR Torb, "minecraft:experience_orb"
STR Tfalling, "minecraft:falling_block"
STR Tcow, "minecraft:cow"
STR Tzombie, "minecraft:zombie"
STR Tblaze, "minecraft:blaze"
STR Tbat, "minecraft:bat"
STR Llast, ""

.macro S label
    .long \label - Lstrings
.endm

; ---------------------------------------------------------------- shapes
.p2align 3
Lshapes:
    .long 0, 0      ; 0 nothing
    .long 0, 1      ; 1 full cube
    .long 1, 1      ; 2 bottom slab
    .long 2, 1      ; 3 soul sand
    .long 3, 1      ; 4 honey block
    .long 4, 1      ; 5 ladder facing north
    .long 5, 1      ; 6 fence post
    .long 6, 1      ; 7 open trapdoor facing north
Lboxes:
    .double 0, 0, 0, 1, 1, 1
    .double 0, 0, 0, 1, 0.5, 1
    .double 0, 0, 0, 1, 0.875, 1
    .double 0.0625, 0, 0.0625, 0.9375, 0.9375, 0.9375
    .double 0, 0, 0.8125, 1, 1, 1
    .double 0.375, 0, 0.375, 0.625, 1.5, 0.625
    .double 0, 0, 0.8125, 1, 1, 1
Lboxes_end:

; ---------------------------------------------------------------- states
.set SOLID, SF_COLLIDES | SF_FULLCOLL | SF_OCCLUDES | SF_SOLIDRENDER | SF_LEGACYSOLID
.set PART, SF_COLLIDES | SF_LEGACYSOLID
.set LIQUID, SF_REPLACEABLE
; block, flags, friction bits, speed, jump, shape, fluid, amount, sturdy faces
.macro STATE block, flags, fric, speed, jump, shape, fluid, amount, sturdy
    .short \block, 0
    .long \flags, 0x3f800000, 0x3f800000
    .long \fric, \speed, \jump
    .short \shape, \shape
    .byte 0, 0, \fluid, \amount, \sturdy, 0, 0, 0
    .long 0
    .space 4
.endm
.set F06, 0x3f19999a
.set F08, 0x3f4ccccd
.set F098, 0x3f7ae148
.set F04, 0x3ecccccd
.set F05, 0x3f000000
.set F1, 0x3f800000
.p2align 4
Lstates:
    STATE 0, SF_AIR|SF_REPLACEABLE, F06, F1, F1, 0, 0, 0, 0      ; 0 air
    STATE 1, SOLID, F06, F1, F1, 1, 0, 0, 63                      ; 1 stone
    STATE 2, PART, F06, F1, F1, 2, 0, 0, 1                        ; 2 bottom slab
    STATE 3, LIQUID, F06, F1, F1, 0, 1, 8, 0                      ; 3 water source
    STATE 4, SOLID, F098, F1, F1, 1, 0, 0, 63                     ; 4 ice
    STATE 3, LIQUID, F06, F1, F1, 0, 1, 7, 0                      ; 5 water level 1
    STATE 3, LIQUID, F06, F1, F1, 0, 1, 6, 0
    STATE 3, LIQUID, F06, F1, F1, 0, 1, 5, 0
    STATE 3, LIQUID, F06, F1, F1, 0, 1, 4, 0
    STATE 3, LIQUID, F06, F1, F1, 0, 1, 3, 0
    STATE 3, LIQUID, F06, F1, F1, 0, 1, 2, 0
    STATE 3, LIQUID, F06, F1, F1, 0, 1, 1, 0                      ; 11 water level 7
    STATE 3, LIQUID, F06, F1, F1, 0, 1, 0x88, 0                   ; 12 falling water
    STATE 5, LIQUID, F06, F1, F1, 0, 2, 8, 0                      ; 13 lava source
    STATE 6, SF_LEGACYSOLID, F06, F1, F1, 0, 0, 0, 0              ; 14 cobweb
    STATE 7, SOLID, F08, F1, F1, 1, 0, 0, 63                      ; 15 slime block
    STATE 8, PART, F06, F04, F1, 3, 0, 0, 63                      ; 16 soul sand
    STATE 9, PART, F06, F04, F05, 4, 0, 0, 63                     ; 17 honey block
    STATE 10, SF_COLLIDES, F06, F1, F1, 5, 0, 0, 8                ; 18 ladder facing north
    STATE 11, LIQUID, F06, F1, F1, 0, 1, 8, 0                     ; 19 bubble column, drag=true
    STATE 11, LIQUID, F06, F1, F1, 0, 1, 8, 0                     ; 20 bubble column, drag=false
    STATE 12, PART, F06, F1, F1, 6, 0, 0, 0                       ; 21 fence post
    STATE 13, SOLID, F06, F1, F1, 1, 0, 0, 63                     ; 22 sand
    STATE 14, SOLID, F06, F1, F1, 1, 0, 0, 63                     ; 23 hay block
    STATE 15, SF_REPLACEABLE, F06, F1, F1, 0, 0, 0, 0             ; 24 fire
    STATE 16, SOLID, F06, F1, F1, 1, 0, 0, 63                     ; 25 magma block
    STATE 17, 0, F06, F1, F1, 0, 0, 0, 0                          ; 26 powder snow
    STATE 18, PART, F06, F1, F1, 1, 0, 0, 0                       ; 27 anvil (as a cube)
    STATE 19, PART, F06, F1, F1, 1, 0, 0, 0                       ; 28 chipped
    STATE 20, PART, F06, F1, F1, 1, 0, 0, 0                       ; 29 damaged
    STATE 21, 0, F06, F1, F1, 0, 0, 0, 0                          ; 30 moving piston
    STATE 22, PART, F06, F1, F1, 7, 0, 0, 0                       ; 31 open trapdoor facing north
    STATE 23, SOLID, F06, F1, F1, 1, 0, 0, 63                     ; 32 concrete powder
    STATE 24, SOLID, F06, F1, F1, 1, 0, 0, 63                     ; 33 concrete
    STATE 25, SOLID, F06, F1, F1, 1, 0, 0, 63                     ; 34 gravel
    STATE 26, SOLID, F06, F1, F1, 1, 0, 0, 63                     ; 35 tnt
Lstates_end:

; ---------------------------------------------------------------- blocks
; name, first state, states, default, item
.macro BLOCK name, first, count, default, item
    S \name
    .long \first, \count, \default, 0
    .short 0, \item
    .long 0, 0
    .short 1, 2, 3, 4, 5, 0             ; break, step, place, hit, fall
    .long 0x3f800000, 0x3f800000
    .space 12
.endm
.p2align 4
Lblocks:
    BLOCK Bair, 0, 1, 0, 0
    BLOCK Bstone, 1, 1, 1, 1
    BLOCK Bslab, 2, 1, 2, 0
    BLOCK Bwater, 3, 10, 3, 0           ; ice sits inside this range: read ST_BLOCK, not the range
    BLOCK Bice, 4, 1, 4, 0
    BLOCK Blava, 13, 1, 13, 0
    BLOCK Bcobweb, 14, 1, 14, 0
    BLOCK Bslime, 15, 1, 15, 0
    BLOCK Bsoul, 16, 1, 16, 0
    BLOCK Bhoney, 17, 1, 17, 0
    BLOCK Bladder, 18, 1, 18, 0
    BLOCK Bbubble, 19, 2, 19, 0
    BLOCK Bfence, 21, 1, 21, 0
    BLOCK Bsand, 22, 1, 22, 2
    BLOCK Bhay, 23, 1, 23, 0
    BLOCK Bfire, 24, 1, 24, 0
    BLOCK Bmagma, 25, 1, 25, 0
    BLOCK Bpowder, 26, 1, 26, 0
    BLOCK Banvil, 27, 1, 27, 6
    BLOCK Bchipped, 28, 1, 28, 0
    BLOCK Bdamaged, 29, 1, 29, 0
    BLOCK Bmoving, 30, 1, 30, 0
    BLOCK Btrap, 31, 1, 31, 0
    BLOCK Bconcpow, 32, 1, 32, 7
    BLOCK Bconc, 33, 1, 33, 0
    BLOCK Bgravel, 34, 1, 34, 8
    BLOCK Btnt, 35, 1, 35, 0
Lblocks_end:

; ---------------------------------------------------------------- items
.macro ITEM name, block, max, dmg, armor, flags
    S \name
    .short \block, \max
    .long \dmg, 0, 0, 0
    .long \armor, 0, 0
    .long 0, 0, \flags, 0, 0
    .space 8
.endm
.p2align 4
Litems:
    ITEM Bair, 0, 64, 0, 0, 0
    ITEM Bstone, 2, 64, 0, 0, 0
    ITEM Bsand, 14, 64, 0, 0, 0
    ITEM Isword, 0, 1, 250, 0, 0
    ITEM Iingot, 0, 64, 0, 0, IF_FIRERESIST
    ITEM Ihelmet, 0, 1, 165, 0x40000000, 0  ; armor 2
    ITEM Banvil, 19, 64, 0, 0, 0
    ITEM Bconcpow, 24, 64, 0, 0, 0
    ITEM Bgravel, 26, 64, 0, 0, 0
Litems_end:

; ---------------------------------------------------------------- entity types
; width, height, eye, category, flags, health, speed, attack, follow, armor, kbres, step (float bits)
.macro ETYPE name, w, h, eye, cat, flags, hp, speed, atk, follow, armor, kb, step
    S \name
    .long \w, \h, \eye
    .byte \cat, \flags
    .short 10, 3, 0
    .long \hp, \speed, \atk, \follow, \armor, \kb, \step
    .space 12
.endm
.p2align 4
Ltypes:
    ETYPE Tplayer, 0x3f19999a, 0x3fe66666, 0x3fcf5c29, 7, 0, 0x41a00000, 0x3dcccccd, 0x3f800000, 0, 0, 0, 0x3f19999a
    ETYPE Titem, 0x3e800000, 0x3e800000, 0x3e59999a, 7, 6, 0, 0, 0, 0, 0, 0, 0
    ETYPE Torb, 0x3f000000, 0x3f000000, 0x3ed9999a, 7, 6, 0, 0, 0, 0, 0, 0, 0
    ETYPE Tfalling, 0x3f7ae148, 0x3f7ae148, 0x3f553f7e, 7, 6, 0, 0, 0, 0, 0, 0, 0
    ETYPE Btnt, 0x3f7ae148, 0x3f7ae148, 0x3e19999a, 7, 7, 0, 0, 0, 0, 0, 0, 0
    ETYPE Tcow, 0x3f666666, 0x3fb33333, 0x3fa66666, 1, 6, 0x41200000, 0x3e4ccccd, 0, 0x41800000, 0, 0, 0x3f19999a
    ETYPE Tzombie, 0x3f19999a, 0x3ff9999a, 0x3fdeb852, 0, 6, 0x41a00000, 0x3e6b851f, 0x40400000, 0x420c0000, 0x40000000, 0, 0x3f19999a
    ETYPE Tblaze, 0x3f19999a, 0x3fe66666, 0x3fc3d70a, 0, 7, 0x41a00000, 0x3e6b851f, 0x40c00000, 0x42400000, 0, 0, 0x3f19999a
    ETYPE Tbat, 0x3f000000, 0x3f666666, 0x3ee66666, 2, 6, 0x40c00000, 0x3f333333, 0, 0, 0, 0, 0x3f19999a
Ltypes_end:

; ---------------------------------------------------------------- tags: registry, name, member names
.macro TAG reg, name, members:vararg
    .section __TEXT,__cstring,cstring_literals
Ltn\@: .asciz "minecraft:\name"
Ltm\@: .asciz \members
    .section __DATA,__const
    .quad \reg, Ltn\@, Ltm\@
.endm
.section __DATA,__const
.p2align 3
Ltags:
    TAG 0, climbable, "|ladder|"
    TAG 0, fall_damage_resetting, "|ladder|cobweb|"
    TAG 0, fences, "|oak_fence|"
    TAG 0, walls, "||"
    TAG 0, fence_gates, "||"
    TAG 0, suppresses_bounce, "|honey_block|"
    TAG 0, blocks_fluid_flow, "|ladder|"
    TAG 0, beds, "||"
    TAG 0, anvil, "|anvil|chipped_anvil|damaged_anvil|"
    TAG 5, is_fire, "|in_fire|on_fire|lava|hot_floor|"
    TAG 5, is_freezing, "|freeze|"
    TAG 5, bypasses_armor, "|on_fire|in_wall|cramming|drown|generic|fall|out_of_world|freeze|stalagmite|"
    TAG 5, bypasses_cooldown, "|generic_kill|"
    TAG 5, bypasses_invulnerability, "|out_of_world|generic_kill|"
    TAG 5, bypasses_effects, "|starve|"
    TAG 5, bypasses_resistance, "|out_of_world|generic_kill|"
    TAG 5, bypasses_enchantments, "|sonic_boom|"
    TAG 5, no_knockback, "|explosion|in_fire|on_fire|lava|hot_floor|in_wall|cramming|drown|cactus|fall|out_of_world|generic|freeze|stalagmite|"
    TAG 5, damages_helmet, "|falling_anvil|falling_block|"
Ltags_end:

; damage types and effects: one name per slot, the slot is the id
.macro NAME text
    .section __TEXT,__cstring,cstring_literals
Lnm\@: .asciz "minecraft:\text"
    .section __DATA,__const
    .quad Lnm\@
.endm
Ldamage:
    NAME generic
    NAME in_fire
    NAME on_fire
    NAME lava
    NAME drown
    NAME in_wall
    NAME fall
    NAME out_of_world
    NAME cramming
    NAME mob_attack
    NAME player_attack
    NAME hot_floor
    NAME falling_block
    NAME falling_anvil
    NAME freeze
    NAME stalagmite
    NAME cactus
    NAME explosion
    NAME generic_kill
    NAME starve
    NAME sonic_boom
Ldamage_end:
Leffects:
    NAME speed
    NAME jump_boost
    NAME resistance
    NAME fire_resistance
    NAME water_breathing
    NAME levitation
    NAME slow_falling
    NAME poison
Leffects_end:

; state, property, value. The first line of a state and property wins.
.macro PROP state, prop, value
    .section __TEXT,__cstring,cstring_literals
Lpp\@: .asciz "\prop"
Lpv\@: .asciz "\value"
    .section __DATA,__const
    .quad \state, Lpp\@, Lpv\@
.endm
Lprops:
    PROP 18, facing, north
    PROP 19, drag, true
    PROP 20, drag, false
    PROP 31, facing, north
    PROP 31, open, true
    PROP 31, half, bottom
Lprops_end:
Lsections:
    .quad Lstrings, Llast + 1
    .quad Lstates, Lstates_end
    .quad Lblocks, Lblocks_end
    .quad 0, 0
    .quad 0, 0
    .quad Lshapes, Lboxes
    .quad Lboxes, Lboxes_end
    .quad Litems, Litems_end
    .quad Ltypes, Ltypes_end

; ---------------------------------------------------------------- functions
; _pack_sec(w0 section, u64 *bytes or NULL) -> pointer
; blocks.s names it; nothing here opens a file
FN _pack_open
    mov w0, #0
    ret
FN _pack_sec
    cmp w0, #8
    b.hi 1f
    ADR x9, Lsections
    add x9, x9, w0, uxtw #4
    ldp x0, x10, [x9]
    cbz x1, 2f
    sub x10, x10, x0
    str x10, [x1]
    ret
1:  mov x0, #0
    cbz x1, 2f
    str xzr, [x1]
2:  ret

; _pack_str(w0 offset) -> cstr
FN _pack_str
    ADR x9, Lstrings
    add x0, x9, w0, uxtw
    ret

FN _st_rec
    ADR x9, Lstates
    mov w10, #ST_SIZE
    umaddl x0, w0, w10, x9
    ret
FN _item_rec
    ADR x9, Litems
    ubfiz x10, x0, #6, #32
    add x0, x9, x10
    ret

; Lfind(cstr, x1 records, x2 end, x3 stride) -> index of the record whose first u32 names it, or -1
Lfind:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov w23, #0
    ADR x24, Lstrings
1:  cmp x20, x21
    b.hs 2f
    ldr w1, [x20]
    add x1, x24, x1
    mov x0, x19
    bl _strcmp
    cbz w0, 3f
    add x20, x20, x22
    add w23, w23, #1
    b 1b
2:  mov w23, #-1
3:  mov w0, w23
    LEAVE
.macro FINDER name, from, to, stride
FN \name
    ADR x1, \from
    ADR x2, \to
    mov x3, #\stride
    b Lfind
.endm
    FINDER _blk_find, Lblocks, Lblocks_end, BK_SIZE
    FINDER _item_find, Litems, Litems_end, IT_SIZE
    FINDER _ent_find, Ltypes, Ltypes_end, ET_SIZE

; _snd_find(cstr) -> a stable made-up id 100..16483 from the name's bytes: no sound is ever missing
FN _snd_find
    mov w9, #7
1:  ldrb w10, [x0], #1
    cbz w10, 2f
    mov w11, #31
    madd w9, w9, w11, w10
    b 1b
2:  and w9, w9, #0x3fff
    add w0, w9, #100
    ret

; Lname(cstr, x1 list, x2 end) -> index or -1
Lname:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, #0
1:  cmp x20, x21
    b.hs 2f
    ldr x1, [x20], #8
    mov x0, x19
    bl _strcmp
    cbz w0, 3f
    add w22, w22, #1
    b 1b
2:  mov w22, #-1
3:  mov w0, w22
    LEAVE
FN _eff_find
    ADR x1, Leffects
    ADR x2, Leffects_end
    b Lname
; _reg_find(cstr registry, cstr name): damage types only
FN _reg_find
    mov x0, x1
    ADR x1, Ldamage
    ADR x2, Ldamage_end
    b Lname

; _json_file(cstr name, u64* size) -> NULL: no such row, so nothing bounces in player.s
FN _json_file
    mov x0, #0
    ret

; _tag_find(w0 registry, cstr name) -> index or -1
FN _tag_find
    ENTER
    mov w19, w0
    mov x20, x1
    ADR x21, Ltags
    ADR x22, Ltags_end
    mov w23, #0
1:  cmp x21, x22
    b.hs 3f
    ldp x9, x0, [x21], #24
    cmp w9, w19
    b.ne 2f
    mov x1, x20
    bl _strcmp
    cbz w0, 4f
2:  add w23, w23, #1
    b 1b
3:  mov w23, #-1
4:  mov w0, w23
    LEAVE

; _tag_has(w0 tag, w1 id) -> 1 or 0: looks for "|name|" in the member text
FN _tag_has
    ENTER 80
    tbnz w0, #31, 9f
    mov w9, #24
    ADR x10, Ltags
    umaddl x19, w0, w9, x10
    ldr x9, [x19]
    cbnz x9, 1f
    ADR x9, Lblocks
    ubfiz x10, x1, #6, #32
    add x9, x9, x10
    ldr w9, [x9]
    ADR x10, Lstrings
    add x9, x10, x9
    b 2f
1:  cmp w1, #(Ldamage_end - Ldamage) / 8
    b.hs 9f
    ADR x9, Ldamage
    ldr x9, [x9, w1, uxtw #3]
2:  add x9, x9, #10                 ; past "minecraft:"
    mov x10, sp
    mov w11, #'|'
    strb w11, [x10], #1
3:  ldrb w12, [x9], #1
    cbz w12, 4f
    strb w12, [x10], #1
    b 3b
4:  strb w11, [x10], #1
    strb wzr, [x10]
    ldr x0, [x19, #16]
    mov x1, sp
    bl _strstr
    cmp x0, #0
    cset w0, ne
    LEAVE
9:  mov w0, #0
    LEAVE

; _st_get_str(w0 state, cstr prop) -> cstr or NULL
FN _st_get_str
    ENTER
    mov w19, w0
    mov x20, x1
    ADR x21, Lprops
    ADR x22, Lprops_end
1:  cmp x21, x22
    b.hs 3f
    ldp x9, x0, [x21], #24
    cmp w9, w19
    b.ne 1b
    mov x1, x20
    bl _strcmp
    cbnz w0, 1b
    ldur x0, [x21, #-8]
    LEAVE
3:  mov x0, #0
    LEAVE

; _st_find(cstr) -> the default state of the block, properties ignored, or -1
FN _st_find
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _blk_find
    tbnz w0, #31, 1f
    ADR x9, Lblocks
    ubfiz x10, x0, #6, #32
    add x9, x9, x10
    ldr w0, [x9, #BK_DEFAULT]
1:  ldp x29, x30, [sp], #16
    ret

; _st_with(w0 state, cstr, cstr) -> the state itself: nothing here needs more
FN _st_with
    ret
