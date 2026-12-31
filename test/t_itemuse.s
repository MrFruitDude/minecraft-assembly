; Tests of src/itemuse.s with the real modules around it, on a real level (stone floor, top at y 64):
;   tools/t.sh itemuse entity path projectile explode vitals combat item player ray blocks rng nbt json pack jmath \
;     hostile aicore passive spawn itement blockplace blocktick redstone fluidtick blockent recipe loot menu level world \
;     entname entsave score netbuf ../test/stub_land
; The pack is build/pack/26.4.1.pack, made from the player's own install; without it the test skips.
; Expected numbers: Horizon's own tests (named at the check) or worked out next to the check.
.include "test.inc"
.include "parity.inc"
.include "ge.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"

.set PLAYER_ID, 0x7fffffff
.set PJ_FLAGS, EN_EXTRA+0
.set PJ_PUNCH, EN_EXTRA+36
.set PJF_ANGLED, 512
.set PJF_CRIT, 4
.set PJ_BASE, EN_EXTRA+16
.set NV_SIZE, 48

.zerofill __DATA,__bss,Tpl,PL_SIZE,4
.zerofill __DATA,__bss,Tvt,VT_SIZE,4
.zerofill __DATA,__bss,Tiv,IV_SIZE,4
.zerofill __DATA,__bss,Tst,16,3         ; _iu_state
.zerofill __DATA,__bss,Tdir,24,3
; sounds: {i32 id, f32 volume, f32 pitch, f32 y}
.set MAXSND, 64
.zerofill __DATA,__bss,Tsnd,MAXSND*16,4
.zerofill __DATA,__bss,Tnsnd,4,2
; entities found by FIND
.set MAXENT, 32
.zerofill __DATA,__bss,Tent,MAXENT*8,3
.zerofill __DATA,__bss,Tnent,4,2
.zerofill __DATA,__bss,Ttype,4,2

; what explode.s and projectile.s know about the player, as alive.s fills it
.set XC_PLAYER, 32
.zerofill __DATA,__bss,Txc,96,3
.zerofill __DATA,__bss,Txp,96,3
.zerofill __DATA,__bss,Teff,16*16,3
.set P_AGE, EN_DATA0+12
.set P_VAR, EN_DATA0+1

.text
.include "../../test/save_path.inc"
FN _save_dat_read
    mov x0, #0
    ret
FN _save_dat_write
    mov w0, #0
    ret
FN _gui_trd
    ret
; trial.s: the answer, then what it was asked: i32 x, y, z, entity type
.zerofill __DATA,__bss,Ttrial,20,2
FN _trial_egg_item
    ADR x9, Ttrial
    ldr w0, [x9]
    stp w1, w2, [x9, #4]
    stp w3, w4, [x9, #12]
    ret
; blkgame.s: an egg's name, and its data, which are tested there
FN _bg_eggdata
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _iu_set_name
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
.p2align 2
; ---------------------------------------------------------------- macros
.macro EQ name, a, b                    ; two w registers or an immediate
    mov w16, \a                     ; not w9-w12: the callers' values are there
    mov w17, \b
    cmp w16, w17
    cset x0, eq
    sxtw x9, w16
    CHECK "\name", x9
.endm
.zerofill __DATA,__bss,Tfelt,16+16*32,3  ; how many, then i32 GE_*, who, x, y, z each
.macro FELT name, ev, who, x, y, z, n=1 ; that game event came \n times since the last FELT
    mov w0, #GE_\ev
    mov w1, #\who
    mov w2, #\x
    mov w3, #\y
    mov w4, #\z
    bl Tfelt_is
    mov w9, w0
    cmp w9, #\n
    cset x0, eq
    CHECK "\name", x9
.endm
.macro UNFELT                           ; forget them
    ADR x9, Tfelt
    str wzr, [x9]
.endm
.macro FEQ name, s, bits                ; the bits of an f32
    fmov w10, \s
    MOV32 w11, \bits
    cmp w10, w11
    cset x0, eq
    CHECK "\name", x10
.endm
.macro BETWEEN name, s, lo, hi          ; an f32, bounds as f32 bits
    fmov s30, \s
    MOV32 w10, \lo
    fmov s16, w10
    MOV32 w10, \hi
    fmov s17, w10
    fcmp s30, s16
    cset w0, ge
    fcmp s30, s17
    cset w11, ls
    and w0, w0, w11
    fmov w10, s30
    CHECK "\name", x10
.endm
.macro GIVE slot, name, n
    mov w0, \slot
    CSTR x1, "minecraft:\name"
    mov w2, \n
    bl Tgive
.endm
; Two enchantments and a damage on the stack in a slot; an empty name is none
.macro ENCH slot, e1, l1, e2, l2, dmg=#0
    mov w0, \slot
    CSTR x1, "\e1"
    mov w2, \l1
    CSTR x3, "\e2"
    mov w4, \l2
    mov w5, \dmg
    bl Tench
.endm
.macro SLOT r, slot                     ; x\r = SK*
    ADR x\r, Tiv
    add x\r, x\r, #\slot*SK_SIZE
.endm
.macro COUNT name, slot, n
    SLOT 9, \slot
    ldr w9, [x9, #SK_COUNT]
    EQ "\name", w9, #\n
.endm
.macro ITEMIS name, slot, item
    CSTR x0, "minecraft:\item"
    bl _item_find
    SLOT 9, \slot
    ldr w9, [x9, #SK_ITEM]
    EQ "\name", w9, w0
.endm
.macro START name, hand, want           ; _iu_start without a block
    mov w0, \hand
    mov x1, #0
    CKCALL _iu_start
    EQ "\name", w0, \want
.endm
.macro FIND name, type, n               ; how many entities of a type; they are in Tent
    CSTR x0, "minecraft:\type"
    bl Tfind
    EQ "\name", w0, #\n
.endm
.macro ENTN r, i
    ADR x\r, Tent
    ldr x\r, [x\r, #8*\i]
.endm
.macro HEARD name, i, sound             ; sound number i
    CSTR x0, "minecraft:\sound"
    bl _snd_find
    ADR x9, Tnsnd
    ldr w9, [x9]
    ADR x10, Tsnd
    ldr w10, [x10, #16*\i]
    cmp w9, #\i
    csinv w10, w10, wzr, hi
    EQ "\name", w10, w0
.endm
.macro NSOUNDS name, n
    ADR x9, Tnsnd
    ldr w9, [x9]
    EQ "\name", w9, #\n
.endm
.macro VOLPITCH i                       ; s0 volume, s1 pitch
    ADR x10, Tsnd
    ldp s0, s1, [x10, #16*\i+4]
.endm
.macro TICKS n
    mov w0, #\n
    bl Tticks
.endm

.macro PUT x, y, z, state               ; a block
    CSTR x0, "minecraft:\state"
    bl _st_find
    mov w4, w0
    ADR x0, _lvl_main
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    mov w5, #(UPD_CLIENTS|UPD_KNOWNSHAPE)
    bl _lvl_set
.endm
.macro BLOCKIS name, x, y, z, state
    CSTR x0, "minecraft:\state"
    bl _st_find
    mov w19, w0
    ADR x0, _lvl_main
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    bl _lvl_get
    EQ "\name", w0, w19
.endm
.macro LOOK yaw, pitch                  ; f32 bits
    ADR x9, Tpl
    MOV32 w10, \yaw
    str w10, [x9, #PL_YAW]
    MOV32 w10, \pitch
    str w10, [x9, #PL_PITCH]
.endm
.macro FLY n
    mov w0, #\n
    bl Tfly
.endm

; ---------------------------------------------------------------- helpers
; Tfly(w0 n): every projectile moves for n ticks; the first 40 are enough to land
Tfly:
    ENTER
    mov w19, w0
1:  cbz w19, 2f
    ADR x0, _lvl_main
    ADR x1, _proj_tick
    mov x2, #0
    bl _ent_each
    sub w19, w19, #1
    b 1b
2:  LEAVE

; Tpotion(w0 slot, cstr potion or 0, w2 short form, cstr effect or 0, w4 custom colour or 0): potion_contents;
; the custom effect has amplifier 1 and lasts 300 ticks
Tpotion:
    ENTER 32
    mov w19, w0
    mov x20, x1
    mov w21, w2
    mov x22, x3
    mov w23, w4
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    cbz w21, 1f
    mov x0, sp
    CSTR x1, "minecraft:potion_contents"
    mov x2, x20
    bl _nbtw_string
    b 5f
1:  mov x0, sp
    CSTR x1, "minecraft:potion_contents"
    bl _nbtw_begin
    cbz x20, 2f
    mov x0, sp
    CSTR x1, "potion"
    mov x2, x20
    bl _nbtw_string
2:  cbz w23, 3f
    mov x0, sp
    CSTR x1, "custom_color"
    mov w2, w23
    bl _nbtw_int
3:  cbz x22, 4f
    mov x0, sp
    CSTR x1, "custom_effects"
    mov w2, #10
    mov w3, #1
    bl _nbtw_list
    mov x0, sp
    mov x1, #0
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "id"
    mov x2, x22
    bl _nbtw_string
    mov x0, sp
    CSTR x1, "amplifier"
    mov w2, #1
    bl _nbtw_byte
    mov x0, sp
    CSTR x1, "duration"
    mov w2, #300
    bl _nbtw_int
    mov x0, sp
    bl _nbtw_end
4:  mov x0, sp
    bl _nbtw_end
5:  mov x0, sp
    bl _nbtw_end
    mov w0, w19
    mov x1, sp
    bl Tcomps
    LEAVE

; the level's sound hook
Tonsound:
    ADR x9, Tnsnd
    ldr w10, [x9]
    cmp w10, #MAXSND
    b.hs 1f
    add w11, w10, #1
    str w11, [x9]
    ADR x9, Tsnd
    add x9, x9, x10, lsl #4
    fcvt s1, d1
    str w1, [x9]
    stp s3, s4, [x9, #4]
    str s1, [x9, #12]
1:  ret

; Tgive(w0 slot, cstr item, w2 count)
Tgive:
    ENTER
    mov w19, w0
    mov w20, w2
    mov x0, x1
    bl _item_find
    mov w1, w0
    mov w2, w20
    ADR x0, Tiv
    add x0, x0, x19, lsl #5
    bl _item_set
    LEAVE

; Tench(w0 slot, cstr, level, cstr, level, w5 damage)
Tench:
    ENTER 96
    mov w19, w0
    mov x20, x1
    mov w21, w2
    mov x22, x3
    mov w23, w4
    mov w24, w5
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    cbz w24, 1f
    mov x0, sp
    CSTR x1, "minecraft:damage"
    mov w2, w24
    bl _nbtw_int
1:  mov x0, sp
    CSTR x1, "minecraft:enchantments"
    bl _nbtw_begin
    ldrb w9, [x20]
    cbz w9, 2f
    mov x0, sp
    mov x1, x20
    mov w2, w21
    bl _nbtw_int
2:  ldrb w9, [x22]
    cbz w9, 3f
    mov x0, sp
    mov x1, x22
    mov w2, w23
    bl _nbtw_int
3:  mov x0, sp
    bl _nbtw_end
    mov x0, sp
    bl _nbtw_end
    mov w0, w19
    mov x1, sp
    bl Tcomps
    LEAVE

; Tcomps(w0 slot, NW*): the finished compound becomes the stack's components
Tcomps:
    ENTER 64
    mov x20, x1
    ADR x19, Tiv
    add x19, x19, w0, uxtw #4
    add x19, x19, w0, uxtw #4
    mov x0, sp
    ldp x1, x2, [x20]
    bl _nbtr_root
    CHECK "test components", #0
    mov x0, x19
    mov x1, sp
    bl _item_comp_set
    mov x0, x20
    bl _nbtw_free
    LEAVE

; Tfind(cstr type) -> w0 count, Tent filled
Tfind:
    ENTER
    bl _ent_find
    ADR x9, Ttype
    str w0, [x9]
    ADR x9, Tnent
    str wzr, [x9]
    ADR x0, _lvl_main
    ADR x1, Tone
    mov x2, #0
    bl _ent_each
    ADR x9, Tnent
    ldr w0, [x9]
    LEAVE
Tone:
    ldr w9, [x0, #EN_TYPE]
    ADR x10, Ttype
    ldr w10, [x10]
    cmp w9, w10
    b.ne 1f
    ADR x9, Tnent
    ldr w10, [x9]
    cmp w10, #MAXENT
    b.hs 1f
    add w11, w10, #1
    str w11, [x9]
    ADR x9, Tent
    str x0, [x9, x10, lsl #3]
1:  ret

; Treset(w0 GM_*): a fresh player at (8.5, 64, 8.5) looking along +z, nothing around
Treset:
    ENTER
    mov w20, w0
    ADR x0, _lvl_main
    bl _ent_clear
    mov w19, #0
1:  ADR x0, Tiv
    add x0, x0, x19, lsl #5
    bl _item_clear
    add w19, w19, #1
    cmp w19, #IV_N
    b.lo 1b
    ADR x9, Tiv
    str wzr, [x9, #IV_SELECTED]
    ADR x0, Tpl
    mov x1, #PL_SIZE
    bl _bzero
    ADR x9, Tpl
    fmov d0, #8.5
    mov x10, #0x4050000000000000    ; 64
    fmov d1, x10
    stp d0, d1, [x9, #PL_POS]
    str d0, [x9, #PL_POS+16]
    stp d0, d1, [x9, #PL_PREV]
    str d0, [x9, #PL_PREV+16]
    MOV32 w10, 0x3fcf5c29           ; 1.62
    str w10, [x9, #PL_EYE]
    str w10, [x9, #PL_EYEPREV]
    mov w10, #PF_GROUND
    str w10, [x9, #PL_FLAGS]
    mov w10, #GM_SURVIVAL
    cmp w20, #0
    csel w10, w20, w10, ne
    str w10, [x9, #PL_MODE]
    ADR x0, Tvt
    bl _vit_init
    ADR x0, Tpl
    ADR x1, _lvl_main
    ADR x2, Tiv
    bl _vit_bind
    ADR x0, Tpl
    ADR x1, Tvt
    ADR x2, Tiv
    ADR x3, _lvl_main
    bl _ent_set_player
    ADR x0, Tpl
    ADR x1, _lvl_main
    ADR x2, Tvt
    ADR x3, Tiv
    CKCALL _iu_enter
    ADR x9, Txc
    ADR x10, Txp
    str x10, [x9, #XC_PLAYER]
    ADR x11, _xpl_cb
    str x9, [x11]
    mov x0, x10
    mov x1, #96
    bl _bzero
    ADR x10, Txp
    ADR x9, Tpl
    ldp q0, q1, [x9]
    str q0, [x10]                   ; XP_POS
    str d1, [x10, #16]
    MOV32 w11, 0x3f19999a
    MOV32 w12, 0x3fe66666
    stp w11, w12, [x10, #24]
    ldr w11, [x9, #PL_EYE]
    str w11, [x10, #32]
    ADR x11, Tvt
    str x11, [x10, #40]
    ADR x9, _lvl_main
    str wzr, [x9, #LVL_RAIN]
    ADR x9, Tnsnd
    str wzr, [x9]
    LEAVE

; Tticks(w0 n): the player's part of n game ticks, as survive.s does it
Tticks:
    ENTER
    mov w19, w0
1:  cbz w19, 2f
    CKCALL _iu_tick
    ADR x0, Tvt
    ADR x1, Tpl
    ADR x2, _lvl_main
    bl _vit_tick
    sub w19, w19, #1
    b 1b
2:  LEAVE

; Tspeed(EN*) -> s0 length of its velocity, s1 degrees of its direction from +z towards -x (yaw)
Tspeed:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldp d0, d1, [x0, #EN_VEL]
    ldr d2, [x0, #EN_VEL+16]
    fmul d3, d0, d0
    fmadd d3, d1, d1, d3
    fmadd d3, d2, d2, d3
    fsqrt d3, d3
    str d3, [sp, #16]
    fneg d0, d0
    fmov d1, d2
    bl _atan2
    ADR x9, Tdeg
    ldr d1, [x9]
    fmul d1, d0, d1
    fcvt s1, d1
    ldr d0, [sp, #16]
    fcvt s0, d0
    ldp x29, x30, [sp], #32
    ret
.section __TEXT,__const
.p2align 3
Tdeg: .double 57.29577951308232
; crossbow.rs, test of shot_direction: angle, then the three f32 of the direction
Tdirs:
    .float 0.0, -0.5819517, 0.28771475, 0.7606264
    .float 10.0, -0.43519765, 0.28334376, 0.85458726
    .float -10.0, -0.71102345, 0.28334373, 0.6435543
.text

; ================================================================ tests
; Every kind of throw: item, entity, sound
.macro THROWN item, type, sound, lo, hi
    mov w0, #0
    bl Treset
    GIVE #0, \item, #3
    START "\item is used", #0, #1
    FIND "\item: one flies", \type, 1
    COUNT "\item: one less", 0, 2
    ENTN 19, 0
    ldr w9, [x19, #EN_OWNER]
    MOV32 w10, PLAYER_ID
    cmp w9, w10
    cset x0, eq
    CHECK "\item: belongs to the player", x9
    ldr w20, [x19, #EN_STACK]
    CSTR x0, "minecraft:\item"
    bl _item_find
    EQ "\item: carries its item", w20, w0
    mov x0, x19
    bl Tspeed
    BETWEEN "\item: speed", s0, \lo, \hi
    NSOUNDS "\item: one sound", 1
    HEARD "\item: its sound", 0, \sound
    VOLPITCH 0
    fmov s20, s1
    FEQ "\item: volume", s0, 0x3f000000
    BETWEEN "\item: pitch", s20, 0x3eaaaaa9, 0x3f000001     ; 0.4/1.2 to 0.4/0.8
.endm

Tthrows:
    ENTER
    THROWN snowball, snowball, entity.snowball.throw, 0x3fb33333, 0x3fcccccd
    ; from 0.1f below the eyes: 64 + 1.62f - 0.1f
    ldr d0, [x19, #EN_POS+8]
    fcvt s0, d0
    BETWEEN "0.1 below the eyes", s0, 0x42830a3c, 0x42830a3e
    THROWN egg, egg, entity.egg.throw, 0x3fb33333, 0x3fcccccd
    THROWN blue_egg, egg, entity.egg.throw, 0x3fb33333, 0x3fcccccd
    THROWN brown_egg, egg, entity.egg.throw, 0x3fb33333, 0x3fcccccd
    THROWN ender_pearl, ender_pearl, entity.ender_pearl.throw, 0x3fb33333, 0x3fcccccd
    THROWN splash_potion, splash_potion, entity.splash_potion.throw, 0x3ee66666, 0x3f0ccccd
    THROWN lingering_potion, lingering_potion, entity.lingering_potion.throw, 0x3ee66666, 0x3f0ccccd
    THROWN experience_bottle, experience_bottle, entity.experience_bottle.throw, 0x3f266666, 0x3f400000
    THROWN wind_charge, wind_charge, entity.wind_charge.throw, 0x3fb33333, 0x3fcccccd
    ; off hand, creative, last one
    mov w0, #0
    bl Treset
    GIVE #40, snowball, #1
    START "off hand throws", #1, #1
    COUNT "the last one is gone", 40, 0
    START "an empty hand is not mine", #1, #0
    mov w0, #GM_CREATIVE
    bl Treset
    GIVE #0, snowball, #1
    START "creative throws", #0, #1
    COUNT "and keeps it", 0, 1
    GIVE #0, stone, #1
    START "stone is not mine", #0, #0
    GIVE #0, bread, #1
    START "bread is not mine", #0, #0
    GIVE #0, shield, #1
    START "the shield is not mine", #0, #0
    ; the dead do nothing
    GIVE #0, snowball, #1
    ADR x9, Tvt
    str wzr, [x9, #VT_HEALTH]
    START "the dead do not throw", #0, #0
    LEAVE

.macro CD name, slot, partial, bits     ; what is left of a cooldown
    SLOT 0, \slot
    fmov s0, \partial
    CKCALL _iu_cooldown
    FEQ "\name", s0, \bits
.endm

; Horizon: horizon-items cooldowns.rs tests: 20 ticks: 1, half after 10, 0.475 with half a tick more
Tcooldowns:
    ENTER
    mov w0, #0
    bl Treset
    GIVE #0, ender_pearl, #5
    GIVE #1, snowball, #5
    CD "no cooldown before", 0, wzr, 0
    START "a pearl", #0, #1
    CD "it is full", 0, wzr, 0x3f800000
    CD "others have none", 1, wzr, 0
    START "a second pearl is refused", #0, #3
    COUNT "and stays", 0, 4
    ADR x9, Tiv
    mov w10, #1
    str w10, [x9, #IV_SELECTED]
    START "a snowball is not", #0, #1
    ADR x9, Tiv
    str wzr, [x9, #IV_SELECTED]
    TICKS 10
    CD "half of it", 0, wzr, 0x3f000000
    CD "between ticks", 0, #0.5, 0x3ef33333
    TICKS 9
    START "still on after 19", #0, #3
    TICKS 1
    CD "over after 20", 0, wzr, 0
    START "the next pearl", #0, #1
    ; a component of its own: 2 seconds, a named group
    mov w0, #0
    bl Treset
    GIVE #0, snowball, #5
    GIVE #1, stone, #5
    mov w0, #0
    bl Tcdcomp
    mov w0, #1
    bl Tcdcomp
    START "a snowball with a cooldown", #0, #1
    TICKS 20
    CD "40 ticks", 0, wzr, 0x3f000000
    CD "the group has it too", 1, wzr, 0x3f000000
    GIVE #2, snowball, #5
    CD "a plain one does not", 2, wzr, 0
    LEAVE

Tcdcomp:                                ; (w0 slot)
    ENTER 32
    mov w19, w0
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "minecraft:use_cooldown"
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "seconds"
    fmov s0, #2.0
    bl _nbtw_float
    mov x0, sp
    CSTR x1, "cooldown_group"
    CSTR x2, "minecraft:pearls"
    bl _nbtw_string
    mov x0, sp
    bl _nbtw_end
    mov x0, sp
    bl _nbtw_end
    mov w0, w19
    mov x1, sp
    bl Tcomps
    LEAVE

.macro STATE name, kind, ticks, pull
    ADR x0, Tst
    CKCALL _iu_state
    ADR x9, Tst
    ldp w20, w21, [x9]
    ldp w22, w23, [x9, #8]
    EQ "\name: kind", w20, #\kind
    EQ "\name: ticks", w22, #\ticks
    MOV32 w9, \pull
    EQ "\name: pull", w23, w9
.endm
.macro STOP name, want
    CKCALL _iu_stop
    EQ "\name", w0, #\want
.endm
.macro DAMAGE name, slot, n
    SLOT 9, \slot
    ldr w9, [x9, #SK_DAMAGE]
    EQ "\name", w9, #\n
.endm
.macro PICKUP name, i, n                ; 1 anybody, 2 creative only
    ENTN 9, \i
    ldr w9, [x9, #EN_PICKUP]
    EQ "\name", w9, #\n
.endm

Tbow:
    ENTER
    mov w0, #0
    bl Treset
    GIVE #0, bow, #1
    START "a bow without arrows", #0, #3
    GIVE #20, arrow, #2
    START "a bow draws", #0, #2
    STATE "just drawn", 1, 0, 0
    STOP "let go at once", 1
    FIND "nothing flies", arrow, 0
    STOP "no draw to end", 0
    START "again", #0, #2
    TICKS 10
    ; 10 ticks: f = 0.5, (0.25 + 1) / 3
    STATE "half drawn", 1, 10, 0x3ed55555
    START "the button is still down", #0, #2
    STATE "it goes on", 1, 10, 0x3ed55555
    TICKS 10
    STATE "full", 1, 20, 0x3f800000
    STOP "shoot", 1
    FIND "an arrow", arrow, 1
    COUNT "taken from the inventory", 20, 1
    DAMAGE "the bow wears", 0, 1
    PICKUP "can be picked up", 0, 1
    ENTN 19, 0
    mov x0, x19
    bl Tspeed
    BETWEEN "speed 3", s0, 0x40366666, 0x4049999a
    NSOUNDS "one sound", 1
    HEARD "arrow.shoot", 0, entity.arrow.shoot
    VOLPITCH 0
    fmov s20, s1
    FEQ "volume 1", s0, 0x3f800000
    BETWEEN "pitch", s20, 0x3f8ffffe, 0x3faaaaac            ; 1/1.6 + 0.5 .. 1/1.2 + 0.5
    mov x0, x19
    bl Tcrit
    EQ "a full draw is critical", w0, #1
    ; the off hand's arrows come first, a spectral one stays spectral
    GIVE #40, spectral_arrow, #4
    START "with spectral arrows", #0, #2
    TICKS 5
    STOP "a short draw", 1
    COUNT "from the off hand", 40, 3
    FIND "a spectral arrow", spectral_arrow, 1
    ENTN 0, 0
    bl Tcrit
    EQ "not critical", w0, #0
    ; Infinity and Multishot-less creative
    mov w0, #0
    bl Treset
    GIVE #0, bow, #1
    ENCH #0, minecraft:infinity, #1, minecraft:power, #5
    GIVE #1, arrow, #1
    START "Infinity", #0, #2
    TICKS 20
    STOP "shoots", 1
    COUNT "takes none", 1, 1
    FIND "but flies", arrow, 1
    PICKUP "for creative players only", 0, 2
    ENTN 0, 0
    ldr d0, [x0, #PJ_BASE]
    fcvt s0, d0
    FEQ "Power V: 2 + 0.5 * 5 + 0.5", s0, 0x40a00000
    GIVE #1, spectral_arrow, #2
    START "Infinity and spectral arrows", #0, #2
    TICKS 20
    STOP "shoots", 1
    COUNT "takes one", 1, 1
    mov w0, #GM_CREATIVE
    bl Treset
    GIVE #0, bow, #1
    START "creative needs no arrow", #0, #2
    TICKS 20
    STOP "shoots", 1
    FIND "flies", arrow, 1
    PICKUP "nobody takes it", 0, 2
    DAMAGE "and nothing wears", 0, 0
    ; a bow at its end
    mov w0, #0
    bl Treset
    GIVE #0, bow, #1
    ENCH #0, minecraft:punch, #2, minecraft:flame, #1, #383
    GIVE #1, arrow, #9
    START "a worn bow", #0, #2
    TICKS 20
    STOP "shoots", 1
    FIND "flies", arrow, 1
    COUNT "it broke", 0, 0
    COUNT "one arrow", 1, 8
    HEARD "its break", 0, entity.item.break
    HEARD "then the shot", 1, entity.arrow.shoot
    ENTN 9, 0
    ldr w9, [x9, #EN_FIRE]
    EQ "Flame: 100 s", w9, #2000
    ENTN 9, 0
    ldr w9, [x9, #PJ_PUNCH]
    EQ "Punch", w9, #2
    ; Multishot on a bow: three arrows, fanned
    mov w0, #0
    bl Treset
    GIVE #0, bow, #1
    ENCH #0, minecraft:multishot, #1, , #0
    GIVE #1, arrow, #9
    START "a bow with Multishot", #0, #2
    TICKS 20
    STOP "shoots", 1
    FIND "three", arrow, 3
    COUNT "for one arrow", 1, 8
    DAMAGE "and three uses", 0, 3
    PICKUP "the first can be taken", 0, 1
    PICKUP "the second not", 1, 2
    PICKUP "the third not", 2, 2
    bl Tfan
    ; another slot ends the draw
    mov w0, #0
    bl Treset
    GIVE #0, bow, #1
    GIVE #1, arrow, #9
    START "drawn", #0, #2
    TICKS 20
    ADR x9, Tiv
    mov w10, #1
    str w10, [x9, #IV_SELECTED]
    TICKS 1
    STATE "another slot ends it", 0, 0, 0
    STOP "no shot", 0
    FIND "nothing flies", arrow, 0
    ADR x9, Tiv
    str wzr, [x9, #IV_SELECTED]
    START "drawn again", #0, #2
    TICKS 20
    CKCALL _iu_cancel
    STOP "swapped hands: no shot", 0
    FIND "nothing flies", arrow, 0
    COUNT "all arrows are there", 1, 9
    LEAVE

; Tcrit(EN*) -> w0 1 for a critical arrow
Tcrit:
    ldr w0, [x0, #PJ_FLAGS]
    and w0, w0, #PJF_CRIT
    cmp w0, #0
    cset w0, ne
    ret

; the three in Tent: one straight, one at +10 and one at -10 degrees, give or take the 1.0 uncertainty
Tfan:
    ENTER
    ENTN 0, 0
    bl Tspeed
    BETWEEN "straight", s1, 0xc0000000, 0x40000000
    ENTN 0, 1
    bl Tspeed
    fmov s8, s1
    ENTN 0, 2
    bl Tspeed
    fmov s9, s1
    fadd s0, s8, s9
    BETWEEN "one on each side", s0, 0xc0800000, 0x40800000
    fabs s0, s8
    BETWEEN "10 degrees", s0, 0x41000000, 0x41400000
    fabs s0, s9
    BETWEEN "10 degrees too", s0, 0x41000000, 0x41400000
    LEAVE

; Tcharged(w0 slot) -> w0 how many projectiles are in it
Tcharged:
    ENTER 64
    ADR x19, Tiv
    add x19, x19, w0, uxtw #4
    add x0, x19, w0, uxtw #4
    ldr x9, [x0, #SK_COMP]
    mov w19, #0
    cbz x9, 1f
    CSTR x1, "minecraft:charged_projectiles"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 1f
    ldr w19, [sp, #20]
1:  mov w0, w19
    LEAVE

.macro CHARGED name, slot, n
    mov w0, #\slot
    bl Tcharged
    EQ "\name", w0, #\n
.endm
.macro LEVELIS name, slot, ench, n
    SLOT 0, \slot
    CSTR x1, "minecraft:\ench"
    bl _item_ench_level
    EQ "\name", w0, #\n
.endm

Tcrossbow:
    ENTER
    mov w0, #0
    bl Treset
    GIVE #0, crossbow, #1
    START "a crossbow without arrows", #0, #3
    GIVE #9, arrow, #5
    START "it loads", #0, #2
    TICKS 5
    NSOUNDS "quiet before 0.2", 0
    TICKS 1
    HEARD "0.2 of 25 ticks", 0, item.crossbow.loading_start
    TICKS 7
    NSOUNDS "only one before 0.5", 1
    TICKS 1
    HEARD "0.5", 1, item.crossbow.loading_middle
    STATE "on the way", 2, 14, 0x3f0f5c29                   ; 14/25
    TICKS 11
    CHARGED "not yet after 25 looks", 0, 0
    TICKS 1
    CHARGED "loaded at 25", 0, 1
    HEARD "loading_end", 2, item.crossbow.loading_end
    NSOUNDS "three in all", 3
    COUNT "one arrow", 9, 4
    TICKS 5
    COUNT "only one", 9, 4
    STOP "the button is up", 1
    NSOUNDS "nothing more", 3
    CHARGED "still loaded", 0, 1
    FIND "nothing flew", arrow, 0
    START "it shoots", #0, #1
    CHARGED "and is empty", 0, 0
    FIND "an arrow", arrow, 1
    PICKUP "can be picked up", 0, 1
    DAMAGE "one use", 0, 1
    HEARD "its sound", 3, item.crossbow.shoot
    VOLPITCH 3
    fmov s20, s1
    FEQ "volume 1", s0, 0x3f800000
    FEQ "pitch 1", s20, 0x3f800000
    ENTN 0, 0
    bl Tspeed
    BETWEEN "speed 3.15", s0, 0x40400000, 0x40533333
    ENTN 0, 0
    bl Tcrit
    EQ "critical", w0, #1
    ; let go early
    START "again", #0, #2
    TICKS 20
    STOP "too early", 1
    CHARGED "not loaded", 0, 0
    ; Multishot and Quick Charge, damage 7
    mov w0, #0
    bl Treset
    GIVE #0, crossbow, #1
    ENCH #0, minecraft:multishot, #1, minecraft:quick_charge, #2, #7
    GIVE #9, arrow, #5
    START "Quick Charge II", #0, #2
    TICKS 15
    CHARGED "15 ticks: 0.75 s", 0, 0
    HEARD "its own sound", 0, item.crossbow.quick_charge_2
    NSOUNDS "and no middle one", 1
    TICKS 1
    CHARGED "three", 0, 3
    COUNT "for one arrow", 9, 4
    DAMAGE "the damage stays", 0, 7
    LEVELIS "Multishot stays", 0, multishot, 1
    LEVELIS "Quick Charge stays", 0, quick_charge, 2
    STOP "up", 1
    START "shoots", #0, #1
    FIND "three arrows", arrow, 3
    DAMAGE "three uses", 0, 10
    LEVELIS "Multishot is still there", 0, multishot, 1
    LEVELIS "and Quick Charge", 0, quick_charge, 2
    PICKUP "the first", 0, 1
    PICKUP "the second", 1, 2
    PICKUP "the third", 2, 2
    ENTN 9, 1
    ldr x9, [x9, #EN_STACK+SK_COMP]
    cmp x9, #0
    cset x0, eq
    CHECK "no marker left on the arrow", x9
    bl Tfan
    ; the button let go exactly when it is full
    mov w0, #0
    bl Treset
    GIVE #0, crossbow, #1
    ENCH #0, minecraft:quick_charge, #3, minecraft:piercing, #4
    GIVE #40, firework_rocket, #2
    GIVE #9, arrow, #5
    START "Quick Charge III", #0, #2
    TICKS 10
    CHARGED "10 ticks", 0, 0
    STOP "let go at 10", 1
    CHARGED "loads", 0, 1
    COUNT "the rocket in the off hand goes first", 40, 1
    COUNT "not the arrows", 9, 5
    START "shoots a rocket", #0, #1
    FIND "it flies", firework_rocket, 1
    ENTN 19, 0
    ldr w9, [x19, #PJ_FLAGS]
    and w9, w9, #PJF_ANGLED
    EQ "at an angle", w9, #PJF_ANGLED
    mov x0, x19
    bl Tspeed
    BETWEEN "speed 1.6", s0, 0x3fc00000, 0x3fd9999a
    DAMAGE "three uses for a rocket", 0, 3
    ; direction, crossbow.rs
    ADR x19, Tdirs
    mov w20, #3
1:  ADR x0, Tdir
    MOV32 w9, 0x4215ae14                                    ; 37.42
    fmov s0, w9
    MOV32 w9, 0xc185c28f                                    ; -16.72
    fmov s1, w9
    ldr s2, [x19], #4
    CKCALL _iu_shot_dir
    ADR x21, Tdir
    mov w22, #3
2:  ldr d0, [x21], #8
    fcvt s0, d0
    fmov w9, s0
    ldr w10, [x19], #4
    EQ "shot_direction", w9, w10
    subs w22, w22, #1
    b.ne 2b
    subs w20, w20, #1
    b.ne 1b
    LEAVE

Ttrident:
    ENTER
    mov w0, #0
    bl Treset
    GIVE #0, trident, #1
    ENCH #0, minecraft:loyalty, #3, minecraft:impaling, #2, #5
    START "a trident", #0, #2
    TICKS 9
    STOP "9 ticks", 1
    FIND "too short", trident, 0
    COUNT "still in the hand", 0, 1
    START "again", #0, #2
    TICKS 10
    STATE "ready", 3, 10, 0x3f800000
    STOP "10 ticks", 1
    FIND "it flies", trident, 1
    COUNT "and left the hand", 0, 0
    ENTN 19, 0
    ldr w9, [x19, #PJ_PUNCH]
    EQ "Loyalty", w9, #3
    ldr w9, [x19, #EN_STACK+SK_DAMAGE]
    EQ "worn by one", w9, #6
    PICKUP "can be picked up", 0, 1
    mov x0, x19
    bl Tspeed
    BETWEEN "speed 2.5", s0, 0x40166666, 0x4029999a
    HEARD "trident.throw", 0, item.trident.throw
    add x0, x19, #EN_STACK
    CSTR x1, "minecraft:impaling"
    bl _item_ench_level
    EQ "its enchantments fly along", w0, #2
    ; one use left: 250 - 1
    GIVE #0, trident, #1
    ENCH #0, minecraft:loyalty, #1, , #0, #249
    START "nearly broken", #0, #3
    mov w0, #GM_CREATIVE
    bl Treset
    GIVE #0, trident, #1
    START "creative", #0, #2
    TICKS 12
    STOP "throws", 1
    COUNT "and keeps it", 0, 1
    PICKUP "creative players only", 0, 2
    ; Riptide
    mov w0, #0
    bl Treset
    GIVE #0, trident, #1
    ENCH #0, minecraft:riptide, #3, , #0
    START "Riptide on dry land", #0, #3
    ADR x9, _lvl_main
    fmov s0, #1.0
    str s0, [x9, #LVL_RAIN]
    START "in the rain", #0, #2
    TICKS 10
    ADR x9, Tpl
    ldr w10, [x9, #PL_FLAGS]
    orr w10, w10, #PF_INWATER
    str w10, [x9, #PL_FLAGS]
    MOV32 w10, 0xc2b40000                                   ; straight up
    str w10, [x9, #PL_PITCH]
    STOP "off it goes", 1
    FIND "no trident flies", trident, 0
    COUNT "it stays in the hand", 0, 1
    DAMAGE "worn", 0, 1
    HEARD "riptide_3", 0, item.trident.riptide_3
    ADR x9, Tpl
    ldr d0, [x9, #PL_VEL+8]
    fcvt s0, d0
    BETWEEN "Riptide III: 1.5 + 2 * 0.75", s0, 0x403ffffe, 0x40400001
    ADR x9, Tpl
    ldr d0, [x9, #PL_POS+8]
    fcvt s0, d0
    BETWEEN "lifted by 1.2", s0, 0x42826665, 0x42826667
    STATE "spinning", 4, 0, 0
    TICKS 19
    STATE "19 ticks", 4, 19, 0
    TICKS 1
    STATE "over", 0, 0, 0
    ADR x9, _player_spin
    ldr x9, [x9]
    ldr w9, [x9]
    EQ "player.s reads the ticks", w9, #0
    ; a wall ends it. motion.rs check_auto_spin_attack
    bl Tspin
    TICKS 1
    STATE "no wall", 4, 1, 0
    ADR x9, Tpl
    ldr w10, [x9, #PL_FLAGS]
    orr w10, w10, #PF_HCOLLIDE
    str w10, [x9, #PL_FLAGS]
    TICKS 1
    STATE "a wall", 0, 0, 0
    ; a pig whose feet are 0.8 above the player's: over one who lies, in the way of one who stands
    bl Tspin
    bl Tspinpig
    ADR x9, Tpl
    MOV32 w10, PF_LOW
    str w10, [x9, #PL_FLAGS]
    mov w10, #4                     ; Pose.SPIN_ATTACK
    strb w10, [x9, #140]            ; PL_POSE
    TICKS 1                         ; the box is still the one of the tick before
    STATE "standing", 0, 0, 0
    ADR x9, Tpl
    ldrb w10, [x9, #140]
    EQ "stands at once", w10, #0
    bl Tspin
    ADR x9, Tpl
    MOV32 w10, PF_LOW
    str w10, [x9, #PL_FLAGS]
    TICKS 1
    bl Tspinpig
    TICKS 1
    STATE "lying", 4, 2, 0
    LEAVE

; Tspin(): a Riptide spin has just begun at 8.5 64 8.5, in the rain, nothing around
Tspin:
    ENTER
    mov w0, #0
    bl Treset
    GIVE #0, trident, #1
    ENCH #0, minecraft:riptide, #3, , #0
    ADR x9, _lvl_main
    fmov s0, #1.0
    str s0, [x9, #LVL_RAIN]
    START "a spin", #0, #2
    TICKS 10
    STOP "goes", 1
    ADR x9, Tpl
    ldp d0, d1, [x9, #PL_PREV]
    stp d0, d1, [x9, #PL_POS]
    LEAVE
Tspinpig:
    ENTER
    CSTR x0, "minecraft:pig"
    bl _ent_find
    mov w1, w0
    ADR x0, _lvl_main
    fmov d0, #8.5
    MOV64 x9, 0x4050333333333333    ; 64.8
    fmov d1, x9
    fmov d2, #8.5
    bl _ent_spawn
    LEAVE

.macro POTION name, n, colour            ; what _iu_potion says about slot 0
    mov x0, #0
    SLOT 1, 0
    ADR x2, Teff
    CKCALL _iu_potion
    mov w20, w1
    EQ "\name: effects", w0, #\n
    MOV32 w9, \colour
    EQ "\name: colour", w20, w9
.endm
.macro EFFECT name, i, id, amp, ticks, flags
    CSTR x0, "minecraft:\id"
    bl _eff_find
    ADR x19, Teff
    ldp w20, w21, [x19, #16*\i]
    ldp w22, w23, [x19, #16*\i+8]
    EQ "\name: id", w20, w0
    EQ "\name: amplifier", w21, #\amp
    EQ "\name: ticks", w22, #\ticks
    EQ "\name: flags", w23, #\flags
.endm

; Colours from Horizon's potions.rs table, mixed by hand: (4 * slowness + 3 * resistance) / 7 per channel and so on
Tpotions:
    ENTER
    mov w0, #0
    bl Treset
    GIVE #0, splash_potion, #1
    POTION "no contents", 0, 0xff385dc6
    mov w0, #0
    CSTR x1, "minecraft:turtle_master"
    mov w2, #1
    mov x3, #0
    mov w4, #0
    bl Tpotion
    POTION "turtle master", 2, 0xff8d82e6
    EFFECT "slowness", 0, slowness, 3, 400, 6
    EFFECT "resistance", 1, resistance, 2, 400, 6
    mov w0, #0
    CSTR x1, "minecraft:water"
    mov w2, #0
    mov x3, #0
    mov w4, #0
    bl Tpotion
    POTION "water", -1, 0xff385dc6
    mov w0, #0
    CSTR x1, "minecraft:poison"
    mov w2, #0
    CSTR x3, "minecraft:wither"
    MOV32 w4, 0x00123456
    bl Tpotion
    POTION "its own colour", 2, 0x00123456
    EFFECT "poison", 0, poison, 0, 900, 6
    EFFECT "the custom one", 1, wither, 1, 300, 6
    ; a splash of healing at the thrower's feet
    mov w0, #0
    bl Treset
    GIVE #0, splash_potion, #1
    mov w0, #0
    CSTR x1, "minecraft:healing"
    mov w2, #1
    mov x3, #0
    mov w4, #0
    bl Tpotion
    ADR x9, Tvt
    fmov s0, #10.0
    str s0, [x9, #VT_HEALTH]
    LOOK 0, 0x42b40000
    START "throw it down", #0, #1
    FLY 40
    FIND "it broke", splash_potion, 0
    ADR x9, Tvt
    ldr s0, [x9, #VT_HEALTH]
    BETWEEN "healed by up to 4", s0, 0x41400000, 0x41600000  ; 12 to 14
    ; water puts fires out
    mov w0, #0
    bl Treset
    PUT 9, 64, 8, "candle[lit=true]"
    PUT 7, 64, 8, "campfire[lit=true]"
    PUT 8, 64, 9, "fire"
    GIVE #0, splash_potion, #1
    mov w0, #0
    CSTR x1, "minecraft:water"
    mov w2, #1
    mov x3, #0
    mov w4, #0
    bl Tpotion
    LOOK 0, 0x42b40000
    START "throw water down", #0, #1
    FLY 40
    FIND "it broke", splash_potion, 0
    BLOCKIS "the candle is out", 9, 64, 8, "candle[lit=false]"
    BLOCKIS "the campfire is out", 7, 64, 8, "campfire[lit=false]"
    BLOCKIS "the fire is gone", 8, 64, 9, "air"
    PUT 9, 64, 8, "air"
    PUT 7, 64, 8, "air"
    ; a lingering one leaves a cloud
    mov w0, #0
    bl Treset
    GIVE #0, lingering_potion, #1
    mov w0, #0
    CSTR x1, "minecraft:poison"
    mov w2, #1
    mov x3, #0
    mov w4, #0
    bl Tpotion
    LOOK 0, 0x42b40000
    START "a lingering one", #0, #1
    FLY 20
    FIND "a cloud", area_effect_cloud, 1
    ; experience
    mov w0, #0
    bl Treset
    GIVE #0, experience_bottle, #1
    LOOK 0, 0x42b40000
    START "a bottle of experience", #0, #1
    FLY 20
    CSTR x0, "minecraft:experience_orb"
    bl Tfind
    cmp w0, #0
    cset w0, gt
    CHECK "orbs", #0
    LEAVE

Tpearl:
    ENTER
    mov w0, #0
    bl Treset
    PUT 8, 64, 14, stone
    PUT 8, 65, 14, stone
    PUT 8, 66, 14, stone
    GIVE #0, ender_pearl, #1
    ADR x9, Tpl
    fmov s0, #7.0
    str s0, [x9, #PL_FALL]
    fmov d0, #0.25
    str d0, [x9, #PL_VEL]
    START "a pearl", #0, #1
    FLY 40
    FIND "it landed", ender_pearl, 0
    ADR x9, Tpl
    ldr d0, [x9, #PL_POS+16]
    fcvt s0, d0
    BETWEEN "the player is a tick before the wall", s0, 0x41400000, 0x41600000
    ADR x9, Tpl
    ldr d0, [x9, #PL_POS+16]
    ldr d1, [x9, #PL_PREV+16]
    fcmp d0, d1
    cset x0, eq
    CHECK "without a slide", #0
    ADR x9, Tpl
    ldr w9, [x9, #PL_FALL]
    EQ "nothing left to fall", w9, #0
    ADR x9, Tpl
    ldr d0, [x9, #PL_VEL]
    fmov d1, #0.25
    fcmp d0, d1
    cset x0, eq
    CHECK "the speed stays", #0
    ADR x9, Tvt
    ldr s0, [x9, #VT_HEALTH]
    FEQ "for 5 health", s0, 0x41700000
    HEARD "teleport", 1, entity.player.hurt
    ; the dead stay where they are
    mov w0, #0
    bl Treset
    GIVE #0, ender_pearl, #1
    START "a last pearl", #0, #1
    ADR x9, Tvt
    str wzr, [x9, #VT_HEALTH]
    FLY 40
    ADR x9, Tpl
    ldr d0, [x9, #PL_POS+16]
    fmov d1, #8.5
    fcmp d0, d1
    cset x0, eq
    CHECK "the dead are not moved", #0
    PUT 8, 64, 14, air
    PUT 8, 65, 14, air
    PUT 8, 66, 14, air
    LEAVE

; Tat(x0 const f64[3], x1 the level's random afterwards) -> w0 1 when the player stands exactly there, without a slide
Tat:
    ADR x9, Tpl
    ldp x10, x11, [x9, #PL_POS]
    ldr x12, [x9, #PL_POS+16]
    ldp x13, x14, [x9, #PL_PREV]
    ldr x15, [x9, #PL_PREV+16]
    ldp x2, x3, [x0]
    ldr x4, [x0, #16]
    ADR x9, _lvl_main
    ldr x5, [x9, #LVL_RNG]
    cmp x10, x2
    ccmp x11, x3, #0, eq
    ccmp x12, x4, #0, eq
    ccmp x13, x2, #0, eq
    ccmp x14, x3, #0, eq
    ccmp x15, x4, #0, eq
    ccmp x5, x1, #0, eq
    cset w0, eq
    ret
; Teat(x0 seed of the level's random): eats the chorus fruit in slot 0. The draws come after the last tick.
Teat:
    ENTER
    mov x19, x0
    ADR x0, Tvt
    mov w1, #0
    bl _vit_use_start
    EQ "chorus fruit can always be eaten", w0, #1
    TICKS 31
    COUNT "not yet eaten", 0, 2
    CKCALL _iu_ate
    EQ "nothing happens before", w0, #0
    TICKS 1
    COUNT "one is eaten", 0, 1
    ADR x9, Tnsnd
    str wzr, [x9]
    ADR x0, _lvl_main + LVL_RNG
    mov x1, x19
    bl _lr_seed
    CKCALL _iu_ate
    LEAVE
; chorus fruit. Places and random states: java.util.Random written out in Python, 16 blocks around (8.5, 64, 8.5),
; down to the stone at y 63; the fraction of the height stays (consume.rs takes whole blocks off)
.section __DATA,__const
.p2align 3
Tch1: .quad 0x401ed5bd725f9cc4, 0x40502c976e9df186, 0x401495d14d71434a    ; the third try: the first two begin in or under the floor
Tch2: .quad 0x401aae65fde9065a, 0x4050000000000000, 0x3ff5615007da6ba0    ; the dimension ends at y 64
Tch3: .quad 0x40209f33f37675c0, 0x40502945e59bbc4d, 0x40229d14a20a7f96    ; from y 70.6 down
Tch0: .quad 0x4021000000000000, 0x4050000000000000, 0x4021000000000000
.text
Tchorus:
    ENTER
    ADR x19, _lvl_main
    ldp w20, w21, [x19, #LVL_DMINY]
    ldr w22, [x19, #LVL_LOGICAL]
    mov w9, #-64
    mov w10, #384
    stp w9, w10, [x19, #LVL_DMINY]
    str w10, [x19, #LVL_LOGICAL]
    mov w0, #0
    bl Treset
    GIVE #0, chorus_fruit, #2
    ADR x9, Tpl
    fmov s0, #7.0
    str s0, [x9, #PL_FALL]
    MOV64 x0, 12607452008
    bl Teat
    EQ "the player is gone", w0, #1
    ADR x0, Tch1
    MOV64 x1, 0xd71434b20517
    bl Tat
    CHECK "to the third place tried", #0
    ADR x9, Tpl
    ldr w9, [x9, #PL_FALL]
    EQ "no fall is left", w9, #0
    NSOUNDS "one sound", 1
    HEARD "of the fruit", 0, item.chorus_fruit.teleport
    CD "its cooldown", 0, wzr, 0x3f800000
    CKCALL _iu_ate
    EQ "only once", w0, #0
    TICKS 10
    CD "half of 20 ticks", 0, wzr, 0x3f000000
    ; from high up: whole blocks come off, the fraction stays
    mov w0, #0
    bl Treset
    GIVE #0, chorus_fruit, #2
    MOV64 x0, 100859616064
    bl Teat
    ADR x0, Tch3
    MOV64 x1, 0x414ff2c64123
    bl Tat
    CHECK "down to the floor", #0
    ; the top of the dimension
    mov w0, #0
    bl Treset
    GIVE #0, chorus_fruit, #2
    mov w9, #129
    str w9, [x19, #LVL_LOGICAL]
    MOV64 x0, 1575931501
    bl Teat
    ADR x0, Tch2
    ldr x1, [x19, #LVL_RNG]
    bl Tat
    CHECK "not above the dimension's top", #0
    ; nowhere to go: 16 tries of three draws, no sound, and the cooldown all the same
    mov w0, #0
    bl Treset
    GIVE #0, chorus_fruit, #2
    mov w9, #127
    str w9, [x19, #LVL_LOGICAL]
    mov x0, #7
    bl Teat
    EQ "no place", w0, #0
    ADR x0, Tch0
    MOV64 x1, 0x4157082a6aca
    bl Tat
    CHECK "after 48 draws", #0
    NSOUNDS "and no sound", 0
    CD "but a cooldown", 0, wzr, 0x3f800000
    ; water where the feet would be, then a slab of stone at the head: neither will do
    mov w9, #384
    str w9, [x19, #LVL_LOGICAL]
    mov w23, #0
1:  mov w0, #0
    bl Treset
    GIVE #0, chorus_fruit, #2
    mov w0, w23
    bl Tlayer
    mov x0, #7
    bl Teat
    EQ "not into water or stone", w0, #0
    add w23, w23, #1
    cmp w23, #2
    b.ne 1b
    mov w0, #2
    bl Tlayer
    stp w20, w21, [x19, #LVL_DMINY]
    str w22, [x19, #LVL_LOGICAL]
    LEAVE
; Tlayer(w0 0 water in y 64 to 72, 1 stone in every second block above the floor, 2 air again) around the player
Tlayer:
    ENTER
    mov w19, w0
    CSTR x0, "minecraft:water"
    CSTR x1, "minecraft:stone"
    CSTR x2, "minecraft:air"
    cmp w19, #1
    csel x0, x1, x0, eq
    csel x0, x2, x0, hi
    bl _st_find
    mov w24, w0
    CSTR x0, "minecraft:air"
    bl _st_find
    mov w25, w0
    mov w20, #64
1:  mov w21, #0
2:  mov w22, #0
3:  ADR x0, _lvl_main
    mov w1, w21
    mov w2, w20
    mov w3, w22
    mov w4, w24
    cmp w19, #1
    b.ne 4f
    tst w20, #1                     ; stone at 65, 67, ...: a gap of one block is too low
    csel w4, w25, w4, eq
4:  mov w5, #(UPD_CLIENTS|UPD_KNOWNSHAPE)
    bl _lvl_set
    add w22, w22, #1
    cmp w22, #18
    b.ne 3b
    add w21, w21, #1
    cmp w21, #18
    b.ne 2b
    add w20, w20, #1
    cmp w20, #74
    b.ne 1b
    LEAVE

.macro SHOOT state, pitch=0                 ; a snowball at a block 3 away, at the height of the eyes
    mov w0, #0
    bl Treset
    PUT 8, 65, 12, "\state"
    GIVE #0, snowball, #1
    LOOK 0, \pitch
    START "snowball at \state", #0, #1
    FLY 20
    FIND "it broke at \state", snowball, 0
.endm
.macro BURN state                       ; a burning arrow
    mov w0, #0
    bl Treset
    PUT 8, 65, 12, "\state"
    GIVE #0, bow, #1
    ENCH #0, minecraft:flame, #1, , #0
    GIVE #1, arrow, #1
    START "bow at \state", #0, #2
    TICKS 20
    LOOK 0, 0x40800000              ; a little down: a campfire is 7/16 high
    STOP "shot at \state", 1
    FLY 20
.endm

; Tdelay(w0 z) -> w0 game ticks until the block tick waiting at (8, 65, z), -1 for none
Tdelay:
    ENTER 16
    mov w22, w0
    ADR x0, _lvl_main
    mov w1, #0
    mov w2, #0
    bl _lvl_chunk
    mov w1, #0
    add x2, sp, #8
    str wzr, [sp, #8]
    bl _lvl_ticks
    mov x19, x0
    ldr w20, [sp, #8]
    mov w21, #-1
    mov x9, x19
1:  cbz w20, 2f
    sub w20, w20, #1
    ldp w10, w11, [x9, #TICK_X]
    ldr w12, [x9, #TICK_Z]
    ldr w13, [x9, #TICK_DELAY]
    add x9, x9, #TICK_SIZE
    sub w11, w11, #65
    cmp w10, #8
    ccmp w11, #0, #0, eq
    ccmp w12, w22, #0, eq
    b.ne 1b
    mov w21, w13
2:  cbz x19, 3f
    mov x0, x19
    bl _free
3:  mov w0, w21
    LEAVE

; A trident at a dripstone 0.1 in front of it with a speed (f64 bits) along +z
.macro SPEAR bits
    mov w0, #0
    bl Treset
    PUT 8, 65, 12, "pointed_dripstone[vertical_direction=up,thickness=tip]"
    CSTR x0, "minecraft:trident"
    bl _ent_find
    mov w1, w0
    ADR x0, _lvl_main
    MOV32 w2, PLAYER_ID
    fmov d0, #8.5
    MOV64 x9, 0x4050500000000000    ; 65.25
    fmov d1, x9
    MOV64 x9, 0x4028333333333333    ; 12.1
    fmov d2, x9
    bl _proj_new
    MOV64 x9, \bits
    str x9, [x0, #EN_VEL+16]
    FLY 1
.endm

; Twindgap(x0 bits of z before the tick, w1 want: 1 hit at age 5, 2 at age 6, 0 never): a wind charge of 1.475 a tick
; and a pig whose box starts at 32.5 - 0.45. ProjectileUtil.computeMargin (projectiles.rs hit_margin) grows that box
; by 0.15 at age 5 and 0.2 at age 6; Aabb::clip (geometry/mod.rs clip_direction) asks only faces ahead of the start
Twindgap:
    ENTER
    mov x20, x0
    mov w21, w1
    mov w0, #0
    bl Treset
    CSTR x0, "minecraft:pig"
    bl _ent_find
    mov w1, w0
    ADR x0, _lvl_main
    fmov d0, #8.5
    mov x9, #0x4050000000000000
    fmov d1, x9
    MOV64 x9, 0x4040400000000000    ; 32.5
    fmov d2, x9
    bl _ent_spawn
    CSTR x0, "minecraft:wind_charge"
    bl _ent_find
    mov w1, w0
    ADR x0, _lvl_main
    mov w2, #0
    fmov d0, #8.5
    MOV64 x9, 0x4050200000000000    ; 64.5
    fmov d1, x9
    fmov d2, x20
    bl _proj_new
    mov x19, x0
    MOV64 x9, 0x3ff799999999999a    ; 1.475
    str x9, [x19, #EN_VEL+16]
    mov w9, #4                      ; raised to 5 by the tick
    str w9, [x19, #EN_AGE]
    mov w22, #0
    mov w23, #1
1:  FLY 1
    CSTR x0, "minecraft:wind_charge"
    bl Tfind
    cbz w0, 2f
    add w23, w23, #1
    cmp w23, #4
    b.ls 1b
    b 3f
2:  mov w22, w23
3:  EQ "the margin of a wind charge", w22, w21
    LEAVE

Tblocks:
    ENTER
    ; where the margin grows over a charge in flight it passes through
    MOV64 x0, 0x403e800000000000    ; 30.5, to 31.975: in front of 31.9 no more
    mov w1, #1
    bl Twindgap
    MOV64 x0, 0x403e666666666666    ; 30.4, to 31.875: between 31.85 and 31.9
    mov w1, #0
    bl Twindgap
    MOV64 x0, 0x403e59999999999a    ; 30.35, to 31.825: still in front of 31.85
    mov w1, #2
    bl Twindgap
    ; how long a target stays on, and the pitch of a chime by the level's random
    SHOOT "target"
    ADR x0, _lvl_main
    mov w1, #8
    mov w2, #65
    mov w3, #12
    bl _lvl_get
    mov w19, w0
    CSTR x0, "minecraft:target[power=0]"
    bl _st_find
    sub w19, w19, w0
    mov w9, w19
    sub w9, w9, #1
    cmp w9, #15
    cset w0, lo
    CHECK "the target is on", x19
    mov w0, #12
    bl Tdelay
    EQ "8 ticks for a snowball", w0, #8
    mov w0, #0
    bl Treset
    PUT 8, 65, 4, "target[power=0]"      ; behind: the first one still has its tick
    LOOK 0x43340000, 0
    GIVE #0, bow, #1
    GIVE #1, arrow, #1
    START "a bow at a target", #0, #2
    TICKS 20
    STOP "shot at a target", 1
    FLY 20
    PUT 8, 65, 4, air
    mov w0, #4
    bl Tdelay
    EQ "20 for an arrow", w0, #20
    mov w0, #0
    bl Treset
    PUT 8, 65, 12, amethyst_block
    CSTR x0, "minecraft:snowball"
    bl _ent_find
    mov w1, w0
    ADR x0, _lvl_main
    mov w2, #0
    fmov d0, #8.5
    MOV64 x9, 0x4050500000000000
    fmov d1, x9
    fmov d2, #11.5
    bl _proj_new
    fmov d0, #1.0
    str d0, [x0, #EN_VEL+16]
    ADR x0, _lvl_main
    add x0, x0, #LVL_RNG
    mov x1, #7
    bl _lr_seed
    FLY 1
    HEARD "chimes at once", 0, block.amethyst_block.chime
    ADR x0, _lvl_main
    add x0, x0, #LVL_RNG
    mov x1, #7
    bl _lr_seed
    ADR x0, _lvl_main
    add x0, x0, #LVL_RNG
    bl _lr_float
    MOV32 w9, 0x3f99999a            ; 1.2
    fmov s1, w9
    fmul s0, s0, s1
    fmov s1, #0.5
    fadd s20, s0, s1
    VOLPITCH 0
    fcmp s1, s20
    cset w0, eq
    fmov w9, s1
    CHECK "0.5 + random * 1.2", x9
    ; dripstone: only a trident, and only faster than 0.6 (trident.rs a_players_trident_breaks_pointed_dripstone)
    SPEAR 0x3fe0000000000000
    BLOCKIS "0.5 is too slow", 8, 65, 12, "pointed_dripstone[vertical_direction=up,thickness=tip]"
    SPEAR 0x3ff0000000000000
    BLOCKIS "1.0 breaks it", 8, 65, 12, air
    mov w0, #0
    bl Treset
    SHOOT "pointed_dripstone[vertical_direction=down,thickness=tip]", 0xc0000000
    BLOCKIS "a snowball does not", 8, 65, 12, "pointed_dripstone[vertical_direction=down,thickness=tip]"
    PUT 8, 65, 12, air
    SHOOT "bell[attachment=floor,facing=north]"
    HEARD "the bell rings", 1, block.bell.use
    SHOOT "amethyst_block"
    HEARD "amethyst chimes", 1, block.amethyst_block.chime
    VOLPITCH 1
    BETWEEN "0.5 to 1.7", s1, 0x3f000000, 0x3fd9999a
    SHOOT "large_amethyst_bud[facing=north]"
    HEARD "a bud too", 1, block.amethyst_block.chime
    SHOOT "stone"
    NSOUNDS "stone is silent", 1
    SHOOT "decorated_pot"
    BLOCKIS "the pot broke", 8, 65, 12, air
    PUT 8, 64, 12, end_stone
    SHOOT "chorus_flower"
    BLOCKIS "the flower broke", 8, 65, 12, air
    PUT 8, 64, 12, air
    SHOOT "candle[lit=false]"
    BLOCKIS "a snowball lights nothing", 8, 65, 12, "candle[lit=false]"
    UNFELT
    SHOOT "big_dripleaf[facing=north,tilt=none]", 0xc0e00000
    BLOCKIS "the leaf tilts", 8, 65, 12, "big_dripleaf[facing=north,tilt=full]"
    HEARD "with a sound", 1, block.big_dripleaf.tilt_down
    FELT "and sculk hears it", block_change, 2, 8, 65, 12
    BURN "campfire[lit=false,facing=north]"
    BLOCKIS "the campfire burns", 8, 65, 12, "campfire[lit=true,facing=north]"
    BURN "campfire[lit=false,facing=north,waterlogged=true]"
    BLOCKIS "not under water", 8, 65, 12, "campfire[lit=false,facing=north,waterlogged=true]"
    BURN "tnt"
    BLOCKIS "TNT goes off", 8, 65, 12, air
    FIND "one", tnt, 1
    PUT 8, 65, 12, air
    ; a trident breaks dripstone
    mov w0, #0
    bl Treset
    PUT 8, 66, 12, stone
    PUT 8, 65, 12, "pointed_dripstone[vertical_direction=down,thickness=tip]"
    GIVE #0, trident, #1
    START "a trident", #0, #2
    TICKS 10
    LOOK 0, 0xc0000000
    STOP "at dripstone", 1
    FLY 20
    BLOCKIS "breaks it", 8, 65, 12, air
    PUT 8, 66, 12, air
    ; whose armour holds: netherite is 0.1 a piece
    mov w0, #0
    bl Treset
    ADR x0, _lvl_main
    CSTR x0, "minecraft:zombie"
    bl _ent_find
    mov w1, w0
    ADR x0, _lvl_main
    fmov d0, #4.5
    mov x9, #0x4050000000000000
    fmov d1, x9
    fmov d2, #4.5
    bl _ent_spawn
    mov x19, x0
    CSTR x0, "minecraft:netherite_boots"
    bl _item_find
    mov w1, w0
    add x0, x19, #EN_EQUIP+2*SK_SIZE
    mov w2, #1
    bl _item_set
    ADR x20, _proj_hooks
    ldr x20, [x20]
    ldr x16, [x20, #72]
    mov x0, #0
    mov x1, x19
    bl _ck_call
    fcvt s0, d0
    FEQ "boots of netherite", s0, 0x3dcccccd
    ; a chick from each egg
.irp egg, egg, brown_egg, blue_egg
    CSTR x0, "minecraft:\egg"
    bl _item_find
    mov w21, w0
    CSTR x0, "minecraft:chicken"
    bl _ent_find
    mov w1, w0
    ADR x0, _lvl_main
    fmov d0, #4.5
    mov x9, #0x4050000000000000
    fmov d1, x9
    fmov d2, #4.5
    bl _ent_spawn
    mov x22, x0
    str w21, [x19, #EN_STACK]
    ldr x16, [x20, #56]
    mov x0, #0
    mov x1, x22
    mov x2, x19
    bl _ck_call
    ldr w9, [x22, #P_AGE]
    MOV32 w10, -24000
    cmp w9, w10
    cset x0, eq
    CHECK "\egg: a baby", x9
    ldrb w9, [x22, #P_VAR]
    mov w10, #Tvar_\egg
    cmp w9, w10
    cset x0, eq
    CHECK "\egg: its kind", x9
.endr
    str wzr, [x19, #EN_STACK]
    LEAVE
.set Tvar_egg, 0
.set Tvar_brown_egg, 1
.set Tvar_blue_egg, 2

; ---------------------------------------------------------------- buckets, bottles, rockets, spawn eggs
.zerofill __DATA,__bss,Tht,HT_SIZE,3
.zerofill __DATA,__bss,Tkeep,SK_SIZE*2,3
; _iu_start on a block: its position, the face and the point (f64 as tenths)
.macro STARTON name, hand, want, x, y, z, face, px, py, pz
    ADR x9, Tht
    mov w10, #\x
    mov w11, #\y
    stp w10, w11, [x9]
    mov w10, #\z
    mov w11, #\face
    stp w10, w11, [x9, #8]
    fmov d3, #10.0
    mov w10, #\px
    scvtf d0, w10
    fdiv d0, d0, d3
    mov w10, #\py
    scvtf d1, w10
    fdiv d1, d1, d3
    mov w10, #\pz
    scvtf d2, w10
    fdiv d2, d2, d3
    stp d0, d1, [x9, #HT_POINT]
    str d2, [x9, #HT_POINT+16]
    mov w0, \hand
    mov x1, x9
    CKCALL _iu_start
    EQ "\name", w0, \want
.endm
; where Tent's first one stands: tenths, times ten and rounded
.macro STANDS name, x, y, z
    ENTN 19, 0
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    mov w9, #100
    scvtf d3, w9
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    fcvtns w20, d0
    fcvtns w21, d1
    fcvtns w22, d2
    EQ "\name: x", w20, #\x
    EQ "\name: y", w21, #\y
    EQ "\name: z", w22, #\z
.endm
.macro FRESH mode=0
    mov w0, #\mode
    bl Treset
.endm

; A pool at (8, 64, 11), three blocks from the eyes at (8.5, 65.62, 8.5). Pitch 20.47 degrees looks at its middle:
; atan2(1.12, 3) by hand; the ray enters the block at y 64.69, below the surface at 64 + 8/9
Tfluids:
    ENTER
    FRESH
    PUT 8, 64, 11, "water[level=0]"
    LOOK 0, 0x41a3c73a
    GIVE #0, bucket, #1
    START "a bucket at a pool", #0, #1
    ITEMIS "is full", 0, water_bucket
    BLOCKIS "the pool is gone", 8, 64, 11, air
    HEARD "it fills", 0, item.bucket.fill
    ; flowing water is looked through
    FRESH
    PUT 8, 64, 11, "water[level=1]"
    LOOK 0, 0x41a3c73a
    GIVE #0, bucket, #1
    START "a bucket at a stream", #0, #0
    ITEMIS "stays empty", 0, bucket
    ; eyes in a pool, looking straight up: the point 0.001 of 4.5 blocks along is tested, 4.5 mm higher. 2 mm below
    ; the surface it is out of the water, 10 mm below it is still in (y = 64 + 8/9 - depth - 1.62)
.irp c, 0, 1
    FRESH
    PUT 8, 64, 8, "water[level=0]"
    LOOK 0, 0xc2b40000
    ADR x9, Tpl
    MOV64 x10, 0x404fa2296a48b43a+\c*(0x404fa123456b851e-0x404fa2296a48b43a)
    str x10, [x9, #PL_POS+8]
    GIVE #0, bucket, #1
.if \c
    START "eyes 10 mm under water", #0, #1
.else
    START "eyes 2 mm under water", #0, #0
.endif
    PUT 8, 64, 8, air
.endr
    ; a stack of buckets: the full one goes beside it
    FRESH
    PUT 8, 64, 11, "lava[level=0]"
    LOOK 0, 0x41a3c73a
    GIVE #0, bucket, #3
    UNFELT
    START "one of three at lava", #0, #1
    FELT "a bucket is filled", fluid_pickup, 1, 8, 64, 11
    COUNT "two left", 0, 2
    ITEMIS "and lava", 1, lava_bucket
    ; a creative player keeps the bucket and gets one full one, once
    FRESH 1
    PUT 8, 64, 11, "water[level=0]"
    LOOK 0, 0x41a3c73a
    GIVE #0, bucket, #1
    START "creative", #0, #1
    ITEMIS "keeps the bucket", 0, bucket
    ITEMIS "gets the full one", 1, water_bucket
    PUT 8, 64, 11, "water[level=0]"
    START "creative again", #0, #1
    COUNT "no second one", 2, 0
    ; the block in front of the pool is nearer
    FRESH
    PUT 8, 64, 11, "water[level=0]"
    LOOK 0, 0x41a3c73a
    GIVE #0, bucket, #1
    STARTON "a stone before the pool", #0, #3, 8, 64, 10, 2, 85, 650, 100
    BLOCKIS "keeps the pool", 8, 64, 11, "water[level=0]"
    ; and one behind it is not
    STARTON "a stone behind the pool", #0, #1, 8, 64, 12, 2, 85, 643, 120
    ITEMIS "fills the bucket", 0, water_bucket
    ; pouring out
    UNFELT
    STARTON "pours on the floor", #0, #1, 8, 63, 10, 1, 85, 640, 105
    FELT "a bucket is emptied", fluid_place, 1, 8, 64, 10
    ITEMIS "is empty", 0, bucket
    BLOCKIS "a source there", 8, 64, 10, "water[level=0]"
    PUT 8, 64, 10, air
    FRESH
    GIVE #0, water_bucket, #1
    START "water at nothing", #0, #0
    GIVE #0, milk_bucket, #1
    STARTON "milk is drunk", #0, #0, 8, 63, 10, 1, 85, 640, 105
    GIVE #0, powder_snow_bucket, #1
    STARTON "powder snow is placed", #0, #0, 8, 63, 10, 1, 85, 640, 105
    ; a mob in front: no block is given, but the bucket's own ray goes through mobs. 40 degrees down from 1.62
    ; meets the floor 1.93 ahead, in z 10
    FRESH
    LOOK 0, 0x42200000
    GIVE #0, water_bucket, #1
    START "water behind a mob", #0, #1
    ITEMIS "is poured", 0, bucket
    BLOCKIS "behind it", 8, 64, 10, "water[level=0]"
    PUT 8, 64, 10, air
    PUT 8, 64, 10, stone
    GIVE #0, glass_bottle, #1
    PUT 8, 64, 11, "water[level=0]"
    LOOK 0, 0x41a3c73a
    START "a bottle, a stone, a pool", #0, #0
    PUT 8, 64, 10, air
    START "without the stone", #0, #1
    PUT 8, 64, 11, air
    FRESH
    ; a fish comes out and stays
    GIVE #0, cod_bucket, #1
    UNFELT
    STARTON "a cod", #0, #1, 8, 63, 10, 1, 85, 640, 105
    FELT "a cod is put there", entity_place, 1, 8, 64, 10
    ITEMIS "its bucket", 0, bucket
    FIND "swims", cod, 1
    STANDS "in its water", 850, 6400, 1050
    ldr w9, [x19, #EN_DATA0+8]
    and w9, w9, #2048
    EQ "from a bucket", w9, #2048
    PUT 8, 64, 10, air
    ; bottles
    FRESH
    PUT 8, 64, 11, "water[level=0]"
    LOOK 0, 0x41a3c73a
    GIVE #0, glass_bottle, #2
    UNFELT
    START "a bottle at a pool", #0, #1
    FELT "a bottle is filled", fluid_pickup, 1, 8, 64, 11
    COUNT "one left", 0, 1
    ITEMIS "a potion", 1, potion
    mov x0, #0
    SLOT 1, 1
    ADR x2, Teff
    CKCALL _iu_potion
    EQ "of water", w0, #-1
    HEARD "it fills", 0, item.bottle.fill
    BLOCKIS "the pool stays", 8, 64, 11, "water[level=0]"
    PUT 8, 64, 11, "lava[level=0]"
    START "not with lava", #0, #0
    PUT 8, 64, 11, "oak_slab[type=bottom,waterlogged=true]"
    START "a waterlogged slab gives water", #0, #1
    PUT 8, 64, 11, air
    ; mud
    FRESH
    PUT 8, 63, 10, dirt
    GIVE #0, potion, #1
    mov w0, #0
    CSTR x1, "minecraft:water"
    mov w2, #0
    mov x3, #0
    mov w4, #0
    bl Tpotion
    STARTON "from below", #0, #0, 8, 63, 10, 0, 85, 630, 105
    START "in the air it is drunk", #0, #0
    UNFELT
    STARTON "water on dirt", #0, #1, 8, 63, 10, 1, 85, 640, 105
    FELT "a bottle is poured", fluid_place, 2, 8, 63, 10
    BLOCKIS "mud", 8, 63, 10, mud
    ITEMIS "the bottle", 0, glass_bottle
    HEARD "splash", 0, entity.generic.splash
    HEARD "empty", 1, item.bottle.empty
    PUT 8, 63, 10, dirt
    GIVE #0, potion, #1
    mov w0, #0
    CSTR x1, "minecraft:healing"
    mov w2, #0
    mov x3, #0
    mov w4, #0
    bl Tpotion
    STARTON "another potion", #0, #0, 8, 63, 10, 1, 85, 640, 105
    PUT 8, 63, 10, stone
    ; dragon's breath: radius 3 to 2.5
    FRESH
    ADR x0, _lvl_main
    mov w1, #0
    mov x2, #0
    fmov d0, #13.0
    mov x9, #0x4050000000000000
    fmov d1, x9
    fmov d2, #8.5
    bl _cloud_spawn
    mov x23, x0
    GIVE #0, glass_bottle, #1
    UNFELT
    START "4.5 blocks from its middle", #0, #1
    FELT "breath is taken", fluid_pickup, 1, 8, 64, 8
    ITEMIS "breath", 0, dragon_breath
    ldr s0, [x23, #EN_DATA0]
    FEQ "the cloud shrinks", s0, 0x40200000
    HEARD "it fills", 0, item.bottle.fill_dragonbreath
    ; the box is 2.3 wide on each side now: 13 - 2.5 = 10.5 < 10.8; at 11 it is out
    fmov d0, #14.0
    str d0, [x23, #EN_POS]
    mov x0, x23
    bl _ent_resized
    GIVE #0, glass_bottle, #1
    START "too far", #0, #0
    ; a rocket stands 0.15 above the block
    FRESH
    GIVE #0, firework_rocket, #2
    START "a rocket in the air", #0, #0
    STARTON "a rocket on the floor", #0, #1, 8, 63, 10, 1, 85, 640, 105
    COUNT "one left", 0, 1
    FIND "flies", firework_rocket, 1
    STANDS "above the point", 850, 6415, 1050
    LEAVE

.macro EGGON name, item, mob, y, z, face, wx, wy, wz
    GIVE #0, \item, #2
    STARTON "\name", #0, #1, 8, \y, \z, \face, 85, 640, 105
    COUNT "\name: one left", 0, 1
    FIND "\name: it is there", \mob, 1
    STANDS "\name", \wx, \wy, \wz
    ADR x0, _lvl_main
    bl _ent_clear
.endm
Teggs:
    ENTER
    FRESH
    EGGON "a pig on the floor", pig_spawn_egg, pig, 63, 10, 1, 850, 6400, 1050
    PUT 8, 64, 10, "oak_slab[type=bottom]"
    EGGON "on a slab", pig_spawn_egg, pig, 64, 10, 1, 850, 6450, 1050
    PUT 8, 64, 10, short_grass
    EGGON "in the grass", pig_spawn_egg, pig, 64, 10, 1, 850, 6400, 1050
    PUT 8, 64, 10, stone
    UNFELT
    EGGON "beside a stone", pig_spawn_egg, pig, 64, 10, 2, 850, 6400, 950
    FELT "a pig is put there", entity_place, 1, 8, 64, 9
    PUT 8, 65, 9, stone
    PUT 8, 64, 10, air
    EGGON "under a block", pig_spawn_egg, pig, 65, 9, 0, 850, 6400, 950
    PUT 8, 65, 9, air
    ; on a pool, without a block in reach: at the bottom of the source
    PUT 8, 64, 11, "water[level=0]"
    LOOK 0, 0x41a3c73a
    GIVE #0, cod_spawn_egg, #1
    START "a cod in a pool", #0, #1
    FIND "swims", cod, 1
    STANDS "in the pool", 850, 6400, 1150
    PUT 8, 64, 11, air
    GIVE #0, cod_spawn_egg, #1
    START "without water", #0, #0
    COUNT "it is still there", 0, 1
    ; a zombie groans at once
    FRESH
    GIVE #0, zombie_spawn_egg, #1
    STARTON "a zombie", #0, #1, 8, 63, 10, 1, 85, 640, 105
    FIND "stands", zombie, 1
    ENTN 19, 0
    ldr x9, [x19, #EN_AI]
    cmp x9, #0
    cset w0, ne
    CHECK "it can think", x9
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.ne 1f
    HEARD "it groans", 0, entity.zombie.ambient
1:  ; not in peaceful
    ADR x0, _lvl_main
    bl _ent_clear
    ADR x9, _lvl_main
    str wzr, [x9, #LVL_DIFFICULTY]
    GIVE #0, zombie_spawn_egg, #1
    STARTON "peaceful", #0, #3, 8, 63, 10, 1, 85, 640, 105
    COUNT "keeps the egg", 0, 1
    GIVE #0, pig_spawn_egg, #1
    STARTON "a pig is welcome", #0, #1, 8, 63, 10, 1, 85, 640, 105
    ADR x9, _lvl_main
    mov w10, #2
    str w10, [x9, #LVL_DIFFICULTY]
    ; a spawner takes the kind: trial.s does that, here the stand-in below answers
    FRESH
    PUT 8, 64, 10, spawner
    GIVE #0, blaze_spawn_egg, #2
    ADR x9, Ttrial
    mov w10, #1
    str w10, [x9]
    STARTON "an egg on a spawner", #0, #1, 8, 64, 10, 1, 85, 650, 105
    COUNT "and is used up", 0, 1
    FIND "none yet", blaze, 0
    CSTR x0, "minecraft:blaze"
    bl _ent_find
    ADR x9, Ttrial
    ldp w19, w20, [x9, #4]
    ldp w21, w22, [x9, #12]
    EQ "it is told of blazes", w22, w0
    EQ "in this block, x", w19, #8
    EQ "in this block, y", w20, #64
    EQ "in this block, z", w21, #10
    ADR x9, Ttrial
    mov w10, #2
    str w10, [x9]
    STARTON "spawners are switched off", #0, #3, 8, 64, 10, 1, 85, 650, 105
    COUNT "the egg stays", 0, 1
    FIND "and still none", blaze, 0
    ADR x9, Ttrial
    str wzr, [x9]
    PUT 8, 64, 10, air
    LEAVE

; ---------------------------------------------------------------- the right click on a mob
; Tmob(cstr type) -> EN* finalized at (12.5, 64, 12.5), an adult
Tmob:
    ENTER
    bl _ent_find
    mov w1, w0
    ADR x0, _lvl_main
    mov x9, #0x4029000000000000     ; 12.5
    fmov d0, x9
    mov x10, #0x4050000000000000
    fmov d1, x10
    fmov d2, x9
    bl _ent_spawn
    mov x19, x0
    ADR x1, _lvl_main
    mov w2, #9
    mov x3, #0
    bl _spawn_finalize_any
    ldr w0, [x19, #EN_TYPE]
    bl _passive_owns
    cbz w0, 1f
    mov x0, x19
    mov w1, #0
    bl _passive_set_age
1:  ldr w9, [x19, #EN_FLAGS]
    and w9, w9, #~EF2_BABY
    str w9, [x19, #EN_FLAGS]
    mov x0, x19
    LEAVE
; Tname(w0 slot, cstr): custom_name
Tname:
    ENTER 32
    mov w19, w0
    mov x20, x1
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "minecraft:custom_name"
    mov x2, x20
    bl _nbtw_string
    mov x0, sp
    bl _nbtw_end
    mov w0, w19
    mov x1, sp
    bl Tcomps
    LEAVE
.macro CLICK name, want                 ; _iu_mob on x23
    mov x0, x23
    mov w1, #0
    CKCALL _iu_mob
    EQ "\name", w0, \want
.endm
.macro MOB name
    CSTR x0, "minecraft:\name"
    bl Tmob
    mov x23, x0
.endm

Tmobs:
    ENTER
    ; name tags
    FRESH
    MOB pig
    GIVE #0, name_tag, #2
    CLICK "a tag without a name", #0
    COUNT "stays", 0, 2
    mov w0, #0
    CSTR x1, "Rosa"
    bl Tname
    mov x0, x23
    CKCALL _iu_name
    cmp x0, #0
    cset w9, eq
    mov x10, x0
    mov w0, w9
    CHECK "no name yet", x10
    CLICK "a name", #1
    COUNT "one tag less", 0, 1
    mov x0, x23
    CKCALL _iu_name
    cbz x0, 1f
    CSTR x1, "Rosa"
    bl _strcmp
    mov w9, w0
    b 2f
1:  mov w9, #99
2:  EQ "Rosa", w9, #0
    ldr w9, [x23, #EN_FLAGS]
    and w9, w9, #EF2_PERSIST
    EQ "she stays", w9, #EF2_PERSIST
    mov w0, #0
    CSTR x1, "Trudi"
    bl Tname
    CLICK "another name", #1
    mov x0, x23
    CKCALL _iu_name
    cbz x0, 3f
    CSTR x1, "Trudi"
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    CHECK "takes the place of the first", x0
3:  ; an egg of its own kind
.irp kind, pig, sheep, wolf, cat, chicken, cow, rabbit, horse, squid
    FRESH
    MOB \kind
    strb wzr, [x23, #P_VAR]
    mov w9, #5
    strb w9, [x23, #EN_DATA0+4]
    GIVE #0, \kind\()_spawn_egg, #2
    CLICK "\kind: an egg", #1
    COUNT "\kind: one left", 0, 1
    FIND "\kind: two", \kind, 2
    ENTN 19, 1
    ldr w9, [x19, #P_AGE]
    EQ "\kind: a baby", w9, #-24000
    ldrb w9, [x19, #P_VAR]
    EQ "\kind: its coat", w9, #0
    ldr x9, [x19, #EN_POS]
    ldr x10, [x23, #EN_POS]
    cmp x9, x10
    cset w0, eq
    CHECK "\kind: where it stands", x9
    ldr w9, [x19, #EN_YAW]
    EQ "\kind: looks south", w9, #0
.endr
    ; a sheep of colour 5 has a lamb of colour 5
    FRESH
    MOB sheep
    mov w9, #5
    strb w9, [x23, #EN_DATA0+4]
    GIVE #0, sheep_spawn_egg, #1
    CLICK "a coloured sheep", #1
    FIND "two", sheep, 2
    ENTN 19, 1
    ldrb w9, [x19, #EN_DATA0+4]
    EQ "its lamb", w9, #5
    ; a tame wolf's pup is tame
    FRESH
    MOB wolf
    mov x0, x23
    mov w1, #1
    bl _passive_set_tame
    mov x9, #77
    str x9, [x23, #EN_EXTRA]
    ldr w9, [x23, #EN_DATA0+8]
    orr w9, w9, #64
    str w9, [x23, #EN_DATA0+8]
    GIVE #0, wolf_spawn_egg, #1
    CLICK "a tame wolf", #1
    FIND "two", wolf, 2
    ENTN 19, 1
    ldr w9, [x19, #EN_DATA0+8]
    mov w10, #(2|64)
    and w9, w9, w10
    EQ "tame and owned", w9, #(2|64)
    ldr w9, [x19, #EN_EXTRA]
    EQ "by the same", w9, #77
    ; hostile ones
.irp kind, zombie, husk, drowned, piglin, hoglin
    FRESH
    MOB \kind
    GIVE #0, \kind\()_spawn_egg, #1
    CLICK "\kind: an egg", #1
    FIND "\kind: two", \kind, 2
    ENTN 19, 1
    ldr w9, [x19, #EN_FLAGS]
    and w9, w9, #EF2_BABY
    EQ "\kind: a baby", w9, #EF2_BABY
    ldr s0, [x19, #EN_HEIGHT]
    fmov s1, #1.0
    fcmp s0, s1
    cset w0, ls
    fmov w9, s0
    CHECK "\kind: small", x9
.endr
    FRESH
    MOB creeper
    GIVE #0, creeper_spawn_egg, #1
    CLICK "creepers have no young", #0
    MOB cod
    GIVE #0, cod_spawn_egg, #1
    CLICK "cod neither", #0
    GIVE #0, pig_spawn_egg, #1
    CLICK "the wrong egg", #0
    COUNT "is kept", 0, 1
    ; curing
    FRESH
    MOB zombie_villager
    GIVE #0, golden_apple, #2
    CLICK "an apple without weakness", #1
    COUNT "is not eaten", 0, 2
    CSTR x0, "minecraft:weakness"
    bl _eff_find
    mov w1, w0
    mov x0, x23
    mov w2, #0
    mov w3, #1000
    mov w4, #6
    bl _ent_add_effect
    CLICK "with weakness", #1
    COUNT "it is", 0, 1
    ldr w20, [x23, #EN_DATA0]       ; HD_A: ticks + 1
    sub w20, w20, #1
    sub w9, w20, #3600
    cmp w9, #2400
    cset w0, ls
    CHECK "3600 to 6000 ticks", x20
    HEARD "it screams", 0, entity.zombie_villager.cure
    ; the end of it: one tick left
    mov w9, #2
    str w9, [x23, #EN_DATA0]
    ldr w9, [x23, #EN_FLAGS]
    orr w9, w9, #EF2_BABY
    str w9, [x23, #EN_FLAGS]
    MOV32 w9, 0x42b40000            ; yaw 90
    str w9, [x23, #EN_YAW]
    ADR x9, _hostile_cured
    ldr x16, [x9]
    mov x0, x23
    bl _ck_call
    EQ "cured", w0, #1
    FIND "no zombie", zombie_villager, 0
    FIND "a villager", villager, 1
    ENTN 19, 0
    STANDS "in its place", 1250, 6400, 1250
    ldr w9, [x19, #EN_YAW]
    MOV32 w10, 0x42b40000
    EQ "looking where it looked", w9, w10
    ldr w9, [x19, #P_AGE]
    EQ "still a child", w9, #-24000
    CSTR x0, "minecraft:nausea"
    bl _eff_find
    mov w1, w0
    mov x0, x19
    bl _ent_effect
    EQ "it is dizzy", w0, #0
    ; the enderman's block: a torch needs its floor, a fence joins the next one
    FRESH
    PUT 9, 64, 5, oak_fence
.macro PLACED name, y, state, want
    CSTR x0, "minecraft:\state"
    bl _st_find
    mov w4, w0
    ADR x0, _lvl_main
    mov w1, #8
    mov w2, #\y
    mov w3, #5
    ADR x9, _hostile_place
    ldr x16, [x9]
    bl _ck_call
    mov w19, w0
.ifnb \want
    CSTR x0, "minecraft:\want"
    bl _st_find
.else
    mov w0, #-1
.endif
    EQ "\name", w19, w0
.endm
    PLACED "a fence", 64, "oak_fence", "oak_fence[east=true]"
    PLACED "a cactus in the air", 66, "cactus", 
    PUT 9, 64, 5, air
    LEAVE

; ---------------------------------------------------------------- the eye of ender
.zerofill __DATA,__bss,Tsg,16,2         ; the nearest stronghold: 1 = there is one, x, z; whether it was asked
.zerofill __DATA,__bss,Tsgat,8,2        ; for which place
.zerofill __DATA,__bss,Tge,16,3         ; the last game event: id, f64 y
.zerofill __DATA,__bss,Tev,16,2         ; the last level event: number, x, y, z
.section __TEXT,__const
.p2align 3
; from test/t_itemuse_eye_ref.py
; Teye_far: seed 1, corner -960 1440, shatters, nearest 0.00
Teye_far:
    .quad 0x3eb1b487, 0
    .quad 2  , 0x4020f764913d294e, 0x40503a8f5c0f5c29, 0x40210cb8cd9b6c62
    .quad      0xbfa12bd920dcf4bf, 0x3f9e7d566cf41f21, 0x3fa961528196f0f3        ; at 8.483 64.915 8.525
    .quad 40 , 0x3ffbefc837f0d68b, 0x40522401e5f243e0, 0x40327b9579a48e98
    .quad      0x3fa19b0a8bc93466, 0x3fb90e56de386434, 0xbfaa05ac119ef009        ; at 1.746 72.563 18.483
    .quad 80 , 0x3ffc691cc0823cce, 0x40523ffc74b92949, 0x4032706024e61769
    .quad      0xbed235709329c2ff, 0xbf99665bc56c26aa, 0x3edae9e1e124b425        ; at 1.776 73.000 18.439
    .quad 81 , 0x3ffc691833261804, 0x40523e660efcd287, 0x40327060908d9eee
    .quad      0xbecd129477d412a2, 0xbfa1b0025da80d30, 0x3ed57c491f2cb6c1        ; at 1.776 72.975 18.439
    .quad 1, 72, 18 ; event 2003
; Teye_near: seed 2, corner 16 16, drops, nearest 0.00
Teye_near:
    .quad 0x3ec27ed9, 1
    .quad 2  , 0x402109999999999a, 0x405038a3d6f0a3d7, 0x402109999999999a
    .quad      0x3fa326e978d4fdf4, 0xbf9e7d566cf41f21, 0x3fa326e978d4fdf4        ; at 8.519 64.885 8.519
    .quad 40 , 0x40300874d83337c9, 0x404c9e629a1b783a, 0x40300874d83337c9
    .quad      0xbfa3a2ee64b975d2, 0xbfb90e56de386434, 0xbfa3a2ee64b975d2        ; at 16.033 57.237 16.033
    .quad 80 , 0x402fffff44108655, 0x404b23bf66b5c4ca, 0x402fffff44108655
    .quad      0x3ed44f23c8188296, 0xbfb21d1c362bcd01, 0x3ed44f23c8188296        ; at 16.000 54.279 16.000
    .quad 81 , 0x402fffffe689a496, 0x404b1ab0d89aaee3, 0x402fffffe689a496
    .quad      0x3ed0368b0a641231, 0xbfb21d1534ed445c, 0x3ed0368b0a641231        ; at 16.000 54.209 16.000
    .quad 0x3fb48ddab340d18e, 0x3fc999999999999a, 0xbf44d2cdbae40800 ; the item: 0.0803 -0.0006
; Teye_west: seed 14, corner -1600 -32, shatters, nearest 0.00
Teye_west:
    .quad 0x3ed65fd0, 0
    .quad 2  , 0xc00a3d6dd177b21f, 0x4050ba8f5c0f5c29, 0xbffc0253d7c23d95
    .quad      0xbfaea34078d17a7f, 0x3f9e7d566cf41f21, 0xbf5292d35ad6ee57        ; at -3.280 66.915 -1.751
    .quad 40 , 0xc02e99f4153c4efa, 0x4052a401e5f243e0, 0xbfffa71ada228c75
    .quad      0x3faf69a5a206086b, 0x3fb90e56de386434, 0x3f530b1956ddafee        ; at -15.301 74.563 -1.978
    .quad 80 , 0xc02e7ee4a61d0761, 0x4052bffc74b92949, 0xbfffa300f1efa331
    .quad      0xbee03e90ccbc1520, 0xbf99665bc56c26aa, 0xbe83b21b2c0f4ee5        ; at -15.248 75.000 -1.977
    .quad 81 , 0xc02e7ee5aa06142d, 0x4052be660efcd287, 0xbfffa3011953d989
    .quad      0xbed9efad77e96e67, 0xbfa1b0025da80d30, 0xbe7f725cb603dc36        ; at -15.248 74.975 -1.977
    .quad -16, 74, -2 ; event 2003
.text
.p2align 2
FN _sg_nearest_stronghold
    ADR x9, Tsgat
    stp w1, w2, [x9]
    ADR x9, Tsg
    ldp w0, w10, [x9]
    ldp w11, w12, [x9, #8]
    add w12, w12, #1
    str w12, [x9, #12]
    cbz w0, 1f
    stp w10, wzr, [x3]
    str w11, [x3, #8]
1:  ret
FN _ge_post
    ADR x9, Tge
    str w1, [x9]
    str d1, [x9, #8]
    fcvtms w10, d0
    fcvtms w11, d1
    fcvtms w12, d2
; w1 GE_*, w2 who, w10-w12 the block: one more line in Tfelt
Tfeel:
    ADR x9, Tfelt
    ldr w13, [x9]
    and w14, w13, #15
    add w13, w13, #1
    str w13, [x9], #16
    add x9, x9, x14, lsl #5
    stp w1, w2, [x9]
    stp w10, w11, [x9, #8]
    str w12, [x9, #16]
    ret
; a block's own event: x0 where, w1 GE_*; Tfelt says 2 for who
FN _bx_ge
FN _bx_ge0
    mov w9, w1
    mov x10, x0
    and x11, x10, #0xfff            ; UNP of blk.inc
    sub w11, w11, #2048
    ubfx x12, x10, #12, #26
    mov w13, #0x2000000
    sub w12, w12, w13
    asr x10, x10, #38
    mov w1, w9
    mov w2, #2
    b Tfeel
; Tfelt_is(w0 GE_*, w1 who, w2-w4 block) -> w0 how many of the events since the last question were that
Tfelt_is:
    ADR x9, Tfelt
    ldr w13, [x9]
    str wzr, [x9], #16
    mov w14, #0
1:  cbz w13, 3f
    sub w13, w13, #1
    ldp w10, w11, [x9]
    cmp w10, w0
    ccmp w11, w1, #0, eq
    ldp w10, w11, [x9, #8]
    ccmp w10, w2, #0, eq
    ccmp w11, w3, #0, eq
    ldr w10, [x9, #16]
    ccmp w10, w4, #0, eq
    cinc w14, w14, eq
    add x9, x9, #32
    b 1b
3:  mov w0, w14
    ret
Tonevent:
    ADR x9, Tev
    stp w1, w2, [x9]
    stp w3, w4, [x9, #8]
    ret
; Tsteps(w0 n): every entity's own tick, n times
Tsteps:
    ENTER
    mov w19, w0
1:  cbz w19, 2f
    ADR x0, _lvl_main
    ADR x1, _ent_tick
    mov x2, #0
    bl _ent_each
    sub w19, w19, #1
    b 1b
2:  LEAVE
.macro RING x, z                        ; the nearest stronghold's corner
    ADR x9, Tsg
    mov w10, #1
    mov w11, #\x
    stp w10, w11, [x9]
    mov w11, #\z
    stp w11, wzr, [x9, #8]
.endm
.macro LEVELSEED n
    ADR x0, _lvl_main
    add x0, x0, #LVL_RNG
    mov x1, #\n
    bl _lr_seed
.endm
; Tflight(x19 table): throws the eye in slot 0 and follows it to its end
Tflight:
    ENTER
    mov x21, x19
    ADR x9, Tev
    str wzr, [x9]
    ADR x9, Tge
    str wzr, [x9]
    START "an eye is thrown", #0, #1
    FIND "it flies", eye_of_ender, 1
    ADR x9, Tent
    ldr x20, [x9]
    HEARD "its sound", 0, entity.ender_eye.launch
    VOLPITCH 0
    fmov w9, s1
    ldr w10, [x21]
    EQ "at its pitch", w9, w10
    ADR x9, Tpl
    ldr d0, [x9, #PL_POS+8]
    fcvt s0, d0
    ADR x9, Tsnd
    ldr s1, [x9, #12]
    fcmp s0, s1
    cset x0, eq
    CHECK "from the feet", #0
    ADR x9, Tge
    ldr w9, [x9]
    EQ "heard as a shot", w9, #GE_projectile_shoot
    ADR x9, Tge
    ldr x9, [x9, #8]
    ldr x10, [x20, #EN_POS+8]
    cmp x9, x10
    cset x0, eq
    CHECK "where it starts", #0
    add x22, x21, #16
    mov w23, #0                     ; ticks so far
1:  ldr w24, [x22]
    cmp w24, #81
    b.eq 2f
    sub w0, w24, w23
    bl Tsteps
    mov w23, w24
    add x0, x20, #EN_POS
    add x1, x22, #8
    mov x2, #24
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "where it is after", x24
    add x0, x20, #EN_VEL
    add x1, x22, #32
    mov x2, #24
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "its motion after", x24
    add x22, x22, #56
    b 1b
2:  FIND "80 ticks are not the end", eye_of_ender, 1
    mov w0, #1
    bl Tsteps
    FIND "the 81st is", eye_of_ender, 0
    HEARD "it breaks", 1, entity.ender_eye.death
    NSOUNDS "two sounds in all", 2
    ldr x9, [x21, #8]
    cbz x9, 5f
    FIND "it drops", item, 1
    ADR x9, Tent
    ldr x20, [x9]
    add x0, x20, #EN_POS
    add x1, x22, #8
    mov x2, #24
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "where it was", #0
    add x0, x20, #EN_VEL
    add x1, x22, #56
    mov x2, #24
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "with a small push", #0
    ldr w9, [x20, #EN_PICKUP]
    EQ "to pick up at once", w9, #0
    CSTR x0, "minecraft:ender_eye"
    bl _item_find
    ldp w19, w22, [x20, #EN_STACK]
    EQ "as an eye", w19, w0
    EQ "one of them", w22, #1
    ADR x9, Tev
    ldr w9, [x9]
    EQ "nothing shatters", w9, #0
    LEAVE
5:  FIND "nothing drops", item, 0
    ADR x19, Tev
    ldr w9, [x19]
    EQ "it shatters", w9, #2003
    ldr w9, [x19, #4]
    ldr w10, [x22, #56]
    EQ "in block x", w9, w10
    ldr w9, [x19, #8]
    ldr w10, [x22, #64]
    EQ "in block y", w9, w10
    ldr w9, [x19, #12]
    ldr w10, [x22, #72]
    EQ "in block z", w9, w10
    LEAVE

Teyes:
    ENTER
    ADR x9, _lvl_hooks
    ADR x10, Tonevent
    str x10, [x9, #64]
    ; far away: 12 blocks on and 8 up
    mov w0, #0
    bl Treset
    RING -960, 1440
    GIVE #0, ender_eye, #3
    LEVELSEED 1
    ADR x19, Teye_far
    bl Tflight
    COUNT "one is used", 0, 2
    ADR x9, Tsgat
    ldp w20, w21, [x9]
    EQ "asked for the block, x", w20, #8
    EQ "asked for the block, z", w21, #8
    ; the button is still down: nothing more until it is up
    START "a held button throws one", #0, #2
    TICKS 3
    START "for as long as it is held", #0, #2
    COUNT "still two", 0, 2
    ADR x9, Tvt
    ldr w9, [x9, #VT_USETICKS]
    cmp w9, #0
    cset w0, ne
    CHECK "the eye is in use", #0
    ADR x0, Tst
    CKCALL _iu_state
    ADR x9, Tst
    ldr w9, [x9]
    EQ "but the arm shows nothing", w9, #0
    STOP "letting go ends the use", 1
    ADR x9, Tvt
    ldr w9, [x9, #VT_USETICKS]
    EQ "nothing is used now", w9, #0
    START "the next press throws again", #0, #1
    COUNT "one left", 0, 1
    ; the eye taken out of the hand ends the use as well
    GIVE #0, stone, #1
    TICKS 1
    GIVE #0, ender_eye, #1
    START "another stack, another throw", #0, #1
    COUNT "the last one is gone", 0, 0
    ; near: to the corner itself, at y 0; from the off hand; its components stay
    mov w0, #0
    bl Treset
    RING 16, 16
    GIVE #0, ender_eye, #1
    LEVELSEED 2
    ADR x19, Teye_near
    bl Tflight
    mov w0, #0
    bl Treset
    GIVE #40, ender_eye, #2
    ENCH #40, minecraft:unbreaking, #2, minecraft:mending, #1
    LEVELSEED 2
    START "from the off hand", #1, #1
    COUNT "one of the two", 40, 1
    mov w0, #81
    bl Tsteps
    FIND "it comes down", item, 1
    ENTN 19, 0
    SLOT 1, 40
    add x0, x19, #EN_STACK
    bl _item_same
    EQ "with all it had", w0, #1
    ; from the other side of zero, where whole blocks lie below
    mov w0, #0
    bl Treset
    RING -1600, -32
    ADR x9, Tpl
    fmov d0, #-3.25
    MOV64 x10, 0x4050800000000000   ; 66
    fmov d1, x10
    fmov d2, #-1.75
    stp d0, d1, [x9, #PL_POS]
    str d2, [x9, #PL_POS+16]
    GIVE #0, ender_eye, #1
    LEVELSEED 14
    ADR x19, Teye_west
    bl Tflight
    ADR x9, Tsgat
    ldp w20, w21, [x9]
    EQ "asked for block -4", w20, #-4
    EQ "and -2", w21, #-2
    ; nowhere to fly to
    mov w0, #0
    bl Treset
    ADR x9, Tsg
    str wzr, [x9]
    GIVE #0, ender_eye, #1
    START "without a stronghold it is only held", #0, #2
    COUNT "and kept", 0, 1
    FIND "nothing flies", eye_of_ender, 0
    NSOUNDS "nothing is heard", 0
    RING 16, 16
    START "nor later in the same press", #0, #2
    FIND "still nothing", eye_of_ender, 0
    STOP "up again", 1
    mov w0, #GM_CREATIVE
    bl Treset
    GIVE #0, ender_eye, #1
    START "creative throws an eye", #0, #1
    COUNT "and keeps the eye", 0, 1
    ; a block does not stop it, a portal's frame does
    mov w0, #0
    bl Treset
    GIVE #0, ender_eye, #2
    STARTON "at a stone", #0, #1, 8, 63, 9, 1, 85, 640, 95
    STOP "up from the stone", 1
    PUT 8, 64, 10, "end_portal_frame[eye=true]"
    STARTON "a full frame takes none", #0, #0, 8, 64, 10, 1, 85, 650, 105
    PUT 8, 64, 10, "end_portal_frame[eye=false]"
    STARTON "an empty one is not mine", #0, #0, 8, 64, 10, 1, 85, 648, 105
    COUNT "one was thrown", 0, 1
    PUT 8, 64, 10, air
    ; a summoned one keeps its motion and shatters
    mov w0, #0
    bl Treset
    ADR x9, Tev
    str wzr, [x9]
    CSTR x0, "minecraft:eye_of_ender"
    bl _ent_find
    mov w1, w0
    ADR x0, _lvl_main
    fmov d0, #4.5
    MOV64 x10, 0x4051800000000000   ; 70
    fmov d1, x10
    fmov d2, #4.5
    bl _ent_spawn
    CHECK "one is summoned", x0
    FIND "there it is", eye_of_ender, 1
    ENTN 19, 0
    fmov d0, #0.125
    fmov d1, #-0.25
    stp d0, d1, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+16]
    mov w0, #80
    bl Tsteps
    ldp d0, d1, [x19, #EN_POS]
    fmov d2, #14.5                  ; 4.5 + 80 / 8
    fcmp d0, d2
    cset x0, eq
    CHECK "it flies straight on", #0
    MOV64 x10, 0x4049000000000000   ; 70 - 80 / 4
    fmov d2, x10
    fcmp d1, d2
    cset x0, eq
    CHECK "and down", #0
    mov x0, x19
    mov w1, #1
    fmov s0, #10.0
    mov x2, #0
    bl _ent_hurt
    EQ "nothing hurts it", w0, #0
    mov w0, #1
    bl Tsteps
    FIND "it is gone", eye_of_ender, 0
    FIND "and leaves nothing", item, 0
    ADR x9, Tev
    ldr w9, [x9]
    EQ "but splinters", w9, #2003
    ADR x9, _lvl_hooks
    str xzr, [x9, #64]
    LEAVE

.globl _main
_main:
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    mov w1, #4
    bl _access
    cbz w0, 1f
    CSTR x0, "SKIP itemuse: no build/pack/26.4.1.pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    bl _jm_init
    mov w19, #-3
2:  mov w20, #-3
3:  mov w0, w19
    mov w1, w20
    bl _chunk_new
    mov w9, #CS_GENERATED
    str w9, [x0, #CH_STATE]
    bl _world_insert
    add w20, w20, #1
    cmp w20, #3
    b.le 3b
    add w19, w19, #1
    cmp w19, #3
    b.le 2b
    ; the floor
    CSTR x0, "minecraft:stone"
    bl _st_find
    mov w21, w0
    mov w19, #-24
4:  mov w20, #-24
5:  ADR x0, _lvl_main
    mov w1, w19
    mov w2, #63
    mov w3, w20
    mov w4, w21
    mov w5, #UPD_CLIENTS
    bl _lvl_set
    add w20, w20, #1
    cmp w20, #40
    b.lt 5b
    add w19, w19, #1
    cmp w19, #40
    b.lt 4b
    ADR x9, _lvl_main
    mov w10, #1
    str w10, [x9, #LVL_AUTH]
    mov w10, #2
    str w10, [x9, #LVL_DIFFICULTY]
    add x0, x9, #LVL_RNG
    mov x1, #42
    bl _lr_seed
    mov x0, #43
    bl _vit_seed
    bl _recipe_init
    bl _be_init
    bl _ent_init
    bl _entsave_init
    bl _sb_init
    bl _name_init
    bl _itement_init
    bl _loot_init
    bl _blk_init
    ADR x0, Tvt
    bl _vit_init
    bl _proj_init
    bl _ai_init
    bl _passive_init
    bl _hostile_init
    bl _spawn_init
    CKCALL _iu_init
    ADR x9, _lvl_hooks
    ADR x10, Tonsound
    str x10, [x9, #56]
    bl Tthrows
    bl Tcooldowns
    bl Tbow
    bl Tcrossbow
    bl Ttrident
    bl Tpotions
    bl Tpearl
    bl Tchorus
    bl Tblocks
    bl Tfluids
    bl Teggs
    bl Tmobs
    bl Teyes
    CSTR x0, "itemuse"
    bl _t_done
    LEAVE
