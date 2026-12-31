; The local player's survival state (VT): health, hunger, air, fire, frost, falling, armour, status
; effects, experience, death, eating and drinking. One player only: what VT has no field for (weaker
; effects hidden behind stronger ones, the fall distance, the item in use) lives in this module.
; Main thread only. Ported from reference/horizon; every function names its source file.
;   hw = crates/horizon-world/src    hc = crates/horizon-client/src    hr = crates/horizon-client-render/src
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "needle.inc"
.include "score.inc"
.include "stats.inc"
.include "advance.inc"

; ---------------------------------------------------------------- module state
.set S_PL, 0            ; PL*, LVL*, IV* of the player: _vit_bind, refreshed by _vit_tick
.set S_LVL, 8
.set S_IV, 16
.set S_DROPFN, 24       ; death drops go to fn(ctx, const SK*, const double pos_and_velocity[6])
.set S_DROPCTX, 32
.set S_FALL, 40         ; f64 fall distance
.set S_IMPY, 48         ; f64 height the last wind burst or smash threw the player from
.set S_IMPON, 56        ; u32 S_IMPY is set
.set S_GRACE, 60        ; i32 ticks before landing forgets it
.set S_RNG, 64          ; LR: the entity's own random
.set S_USEITEM, 96      ; u32 item id in use
.set S_USEKIND, 100     ; u32 UK_*
.set S_USEDUR, 104      ; i32 its full duration
.set S_SHIELDCD, 108    ; i32 ticks until a disabled shield works again
.set S_TICK, 112        ; i32 the player's age
.set S_LASTLVL, 116     ; i32 age at the last level-up sound
.set S_PSNOW, 120       ; u32 touched powder snow this tick
.set S_WASGROUND, 124   ; u32 stood on the ground last tick
.set S_RULES, 128       ; u32 VR_*
.set S_SEEDED, 132      ; u32
.set S_BURN, 136        ; f64 burning time attribute, refreshed when something ignites the player
.set S_NHID, 144        ; u8[16] hidden instances behind each effect
.set S_HID, 160         ; EI[16][HIDMAX], strongest first
.set HIDMAX, 4
.set S_FIREBITS, 160 + 16*HIDMAX*EI_SIZE   ; u32 touched fire (1) or soul fire (2) this tick
.set S_BY, S_FIREBITS + 16     ; the hit being dealt: EN *attacker (1 = the player, 0 = nobody), EN *direct
.set S_LANDED, S_BY + 16   ; f64 the fall that is ending, while _vit_land deals its damage
.set S_XPSEED, S_LANDED + 8   ; i32 what the enchanting table offers next
.set S_SIZE, S_LANDED + 16

; _vit_hooks: the combat history, deathmsg.s. 0 = not there
.set VH_HIT, 0          ; fn(w0 type, s0 what comes through, x1 attacker, x2 direct, x3 IV*, x4 PL*, x5 LVL*, d1 fall)
.set VH_TICK, 8         ; fn(PL*, LVL*) before the movement
.set VH_LANDED, 16      ; fn() on the ground, after the fall damage
.set VH_RESET, 24       ; fn() a new life
.macro HOOK at             ; the hook if there is one. Clobbers what a call clobbers
    ADR x9, _vit_hooks
    ldr x9, [x9, #\at]
    cbz x9, Lhk\@
    blr x9
Lhk\@:
.endm

.set UK_NONE, 0
.set UK_EAT, 1          ; eating or drinking
.set UK_BLOCK, 2        ; shield
.set UK_SCOPE, 4         ; spyglass: overlay.s shows it and makes its sounds
.set UK_DRAW, 3         ; bow, crossbow, trident: the caller acts on release

.set VR_KEEPINV, 1      ; game rules, _vit_rules
.set VR_NOREGEN, 2
.set VR_NOFALL, 4
.set VR_NODROWN, 8
.set VR_NOFIRE, 16
.set VR_NOFREEZE, 32

; one damage type
.set DT_FLAGS, 0        ; u32 DF_*
.set DT_EXH, 4          ; f32 exhaustion
.set DT_SCALE, 8        ; u8 0 never, 1 when caused by a living non-player, 2 always
.set DT_FX, 9           ; u8 index of its hurt sound after SN_HURT
.set DT_PROT, 12        ; u32 bit per protection enchantment that works against it
.set DT_MSG, 16         ; char[48] message id: "death.attack.<id>"
.set DT_SIZE, 64
.set DT_MAX, 128
.set DF_NOARMOR, 1<<0   ; the order of Ltagnames
.set DF_NOEFFECTS, 1<<1
.set DF_NORESIST, 1<<2
.set DF_NOENCH, 1<<3
.set DF_FIRE, 1<<4
.set DF_FREEZE, 1<<5
.set DF_HELMET, 1<<6
.set DF_NOCOOLDOWN, 1<<7
.set DF_NOIMPACT, 1<<8
.set DF_NOKNOCK, 1<<9
.set DF_NOINVUL, 1<<10
.set DF_FALL, 1<<11
.set DF_DROWN, 1<<12
.set B_NOARMOR, 0
.set B_NOEFFECTS, 1
.set B_NORESIST, 2
.set B_NOENCH, 3
.set B_FIRE, 4
.set B_HELMET, 6
.set B_NOCOOLDOWN, 7
.set B_NOKNOCK, 9
.set B_NOINVUL, 10
.set NTAGS, 13

; Damage types this module deals, the order of Ldmgnames
.set D_FALL, 0
.set D_STALAG, 1
.set D_INFIRE, 2
.set D_ONFIRE, 3
.set D_LAVA, 4
.set D_FLOOR, 5
.set D_CAMP, 6
.set D_CACTUS, 7
.set D_BERRY, 8
.set D_DROWN, 9
.set D_FROST, 10
.set D_STARVE, 11
.set D_WALL, 12
.set D_VOID, 13
.set D_MAGIC, 14
.set D_WITHER, 15

; Effects with rules here, the order of Lfxnames
.set FX_SPEED, 0
.set FX_SLOW, 1
.set FX_HASTE, 2
.set FX_FATIGUE, 3
.set FX_STRENGTH, 4
.set FX_HEAL, 5
.set FX_HARM, 6
.set FX_JUMP, 7
.set FX_REGEN, 8
.set FX_RESIST, 9
.set FX_FIRERES, 10
.set FX_WATER, 11
.set FX_HUNGER, 12
.set FX_WEAK, 13
.set FX_POISON, 14
.set FX_WITHER, 15
.set FX_HEALTH, 16
.set FX_ABSORB, 17
.set FX_SATUR, 18
.set FX_LEVIT, 19
.set FX_LUCK, 20
.set FX_UNLUCK, 21
.set FX_SLOWFALL, 22
.set FX_CONDUIT, 23
.set FX_NAUTILUS, 24
.set FX_FREEZE, 25
.set NFX, 26

; Sounds, the order of Lsndnames
.set SN_HURT, 0         ; hurt, thorns, drowning, burning, poking, freezing
.set SN_DEATH, 6
.set SN_SMALL, 7
.set SN_BIG, 8
.set SN_HONEYSLIDE, 9
.set SN_BURN, 10
.set SN_LEVELUP, 11
.set SN_BURP, 12
.set SN_EGG, 13
.set SN_TOTEM, 14
.set SN_BLOCK, 15
.set SN_SHIELDBREAK, 16
.set SN_ITEMBREAK, 17
.set SN_SHELF, 18
.set NSN, 19

; What a block state does to a player. Low 5 bits of Lkind, filled at init.
.set K_MASK, 31
.set K_HAY, 1
.set K_HONEY, 2
.set K_SLIME, 3
.set K_SNOW, 4          ; powder snow
.set K_STALAG, 5        ; dripstone tip pointing up
.set K_FARM, 6
.set K_EGG, 7           ; turtle egg
.set K_MAGMA, 8
.set K_CACTUS, 9
.set K_CAMP, 10         ; lit campfire
.set K_SOULCAMP, 11
.set K_LAVACAULD, 12
.set K_CAULD, 13        ; water or powder snow cauldron, fill level in bits 5-6
.set K_BERRY, 14        ; bush that pricks
.set K_BERRY0, 15       ; bush that only slows
.set K_ROSE, 16
.set K_WEB, 17
.set K_FIRE, 18
.set K_SOULFIRE, 19
.set K_BUBBLE, 20
.set K_SHELF, 21        ; shelf mushroom
.set KB_SUFFOCATE, 7    ; bit

; Fields the pack builder adds to FD (tools/pack/build.py items())
.set FDX_SOUND, 20      ; u32 sound id + 1
.set FDX_FOOD, 26       ; u8 it is food, not only a drink
.set FDX_REMAIN, 28     ; u32 item id left over

.set NV_PTR, 0           ; the two NV fields read directly here (src/nbt.s)
.set NV_COUNT, 20

.set MAXAIR, 300
.set FULLFROZEN, 140

.zerofill __DATA,__bss,Lvst,S_SIZE,4
.zerofill __DATA,__common,_vit_hooks,32,3
.globl _vit_hooks
.zerofill __DATA,__bss,Ldt,DT_MAX*DT_SIZE,4
.zerofill __DATA,__bss,Ldmg,4*16,4
.zerofill __DATA,__bss,Lfx,4*NFX,4
.zerofill __DATA,__bss,Lfxloc,256,4             ; effect id -> FX_* + 1
.zerofill __DATA,__bss,Lsnd,4*NSN,4
.zerofill __DATA,__bss,Lprot,8*5,4              ; f32 base, f32 per level of each protection enchantment
.zerofill __DATA,__bss,Lfireprot,8,4            ; burning time per level: base, per level
.zerofill __DATA,__bss,Lresp,8,4                ; oxygen bonus: base, per level
.zerofill __DATA,__bss,Litems,32,4              ; ids: shield, totem, bow, crossbow, trident, turtle helmet, spyglass
.zerofill __DATA,__bss,Lmisc,32,4
.zerofill __DATA,__bss,Lkind,65536,4
; What of it is the player's: {address, bytes}, ended by 0. serve.s lets a guest's take its place (docs/seat.txt)
.section __DATA,__const
.p2align 3
.globl _vit_seat
_vit_seat:
    .quad Lvst, S_SIZE
    .quad 0
.text
.set M_DIRT, 0          ; Lmisc: default state of dirt
.set M_NDT, 4           ; damage types
.set M_FREEZEIMM, 8     ; item tag freeze_immune_wearables
.set M_PLAYERTYPE, 12   ; entity type of players
.set M_AXES, 16         ; item tag axes
.set I_SHIELD, 0
.set I_TOTEM, 4
.set I_BOW, 8
.set I_CROSSBOW, 12
.set I_TRIDENT, 16
.set I_TURTLE, 20
.set I_SPYGLASS, 24

; d = 64-bit constant
.macro LITD d, name
    adrp x17, \name@PAGE
    ldr \d, [x17, \name@PAGEOFF]
.endm
; s = f32 with these bits
.macro LITS s, bits
    MOV32 w17, \bits
    fmov \s, w17
.endm
; pointer to a string in a table
.macro NAME text
    .section __TEXT,__cstring,cstring_literals
Lnm\@: .asciz "\text"
    .section __DATA,__const
    .quad Lnm\@
.endm
; r = damage type id D_x
.macro DMG r, d
    adrp x17, (Ldmg+4*\d)@PAGE
    ldr \r, [x17, (Ldmg+4*\d)@PAGEOFF]
.endm

.set F_0_2, 0x3e4ccccd
.set F_0_1, 0x3dcccccd
.set F_0_5, 0x3f000000
.set F_0_8, 0x3f4ccccd
.set F_0_4, 0x3ecccccd
.set F_0_9, 0x3f666666
.set F_0_75, 0x3f400000
.set F_0_01, 0x3c23d70a
.set F_0_005, 0x3ba3d70a
.set F_0_05, 0x3d4ccccd
.set F_100, 0x42c80000
.set F_40, 0x42200000
.set F_MAX, 0x7f7fffff

.section __TEXT,__const
.p2align 3
Lk1em6:   .double 1.0e-6
Lk1em5:   .double 1.0e-5
Lkhalfw:  .double 0.30000001192092896           ; 0.6f / 2
Lkstand:  .double 1.7999999523162842            ; 1.8f
Lkwall:   .double 0.24000000953674316           ; (0.6f * 0.8f) / 2
Lk0002:   .double 0.003000000026077032          ; 0.003f
Lk02:     .double 0.20000000298023224           ; 0.2f
Lk15:     .double -0.15000000596046448          ; -0.15f
Lk01:     .double 0.10000000149011612           ; 0.1f
Lk1em5f:  .double 9.999999747378752e-06         ; 1.0e-5f
Lk001:    .double 0.01
Lkpt4:    .double 0.4
Lkpt4f:   .double 0.4000000059604645            ; 0.4f
Lk180pi:  .double 57.29577951308232             ; 180 / pi
Lk160:    .double 160.0
Lk300:    .double 300.0
Lkpt3:    .double 0.3
Lkeye03:  .double 0.30000001192092896           ; 0.3f

.section __DATA,__const
.p2align 3
Ltagnames:
    NAME "minecraft:bypasses_armor"
    NAME "minecraft:bypasses_effects"
    NAME "minecraft:bypasses_resistance"
    NAME "minecraft:bypasses_enchantments"
    NAME "minecraft:is_fire"
    NAME "minecraft:is_freezing"
    NAME "minecraft:damages_helmet"
    NAME "minecraft:bypasses_cooldown"
    NAME "minecraft:no_impact"
    NAME "minecraft:no_knockback"
    NAME "minecraft:bypasses_invulnerability"
    NAME "minecraft:is_fall"
    NAME "minecraft:is_drowning"
    .quad 0
Ldmgnames:
    NAME "minecraft:fall"
    NAME "minecraft:stalagmite"
    NAME "minecraft:in_fire"
    NAME "minecraft:on_fire"
    NAME "minecraft:lava"
    NAME "minecraft:hot_floor"
    NAME "minecraft:campfire"
    NAME "minecraft:cactus"
    NAME "minecraft:sweet_berry_bush"
    NAME "minecraft:drown"
    NAME "minecraft:freeze"
    NAME "minecraft:starve"
    NAME "minecraft:in_wall"
    NAME "minecraft:out_of_world"
    NAME "minecraft:magic"
    NAME "minecraft:wither"
    .quad 0
Lfxnames:
    NAME "minecraft:speed"
    NAME "minecraft:slowness"
    NAME "minecraft:haste"
    NAME "minecraft:mining_fatigue"
    NAME "minecraft:strength"
    NAME "minecraft:instant_health"
    NAME "minecraft:instant_damage"
    NAME "minecraft:jump_boost"
    NAME "minecraft:regeneration"
    NAME "minecraft:resistance"
    NAME "minecraft:fire_resistance"
    NAME "minecraft:water_breathing"
    NAME "minecraft:hunger"
    NAME "minecraft:weakness"
    NAME "minecraft:poison"
    NAME "minecraft:wither"
    NAME "minecraft:health_boost"
    NAME "minecraft:absorption"
    NAME "minecraft:saturation"
    NAME "minecraft:levitation"
    NAME "minecraft:luck"
    NAME "minecraft:unluck"
    NAME "minecraft:slow_falling"
    NAME "minecraft:conduit_power"
    NAME "minecraft:breath_of_the_nautilus"
    NAME "minecraft:freezing"
    .quad 0
Lsndnames:
    NAME "minecraft:entity.player.hurt"
    NAME "minecraft:entity.player.hurt"
    NAME "minecraft:entity.player.hurt_drown"
    NAME "minecraft:entity.player.hurt_on_fire"
    NAME "minecraft:entity.player.hurt_sweet_berry_bush"
    NAME "minecraft:entity.player.hurt_freeze"
    NAME "minecraft:entity.player.death"
    NAME "minecraft:entity.player.small_fall"
    NAME "minecraft:entity.player.big_fall"
    NAME "minecraft:block.honey_block.slide"
    NAME "minecraft:entity.generic.burn"
    NAME "minecraft:entity.player.levelup"
    NAME "minecraft:entity.player.burp"
    NAME "minecraft:entity.turtle.egg_break"
    NAME "minecraft:item.totem.use"
    NAME "minecraft:item.shield.block"
    NAME "minecraft:item.shield.break"
    NAME "minecraft:entity.item.break"
    NAME "minecraft:block.shelf_mushroom.bounce"
    .quad 0
Litemnames:
    NAME "minecraft:shield"
    NAME "minecraft:totem_of_undying"
    NAME "minecraft:bow"
    NAME "minecraft:crossbow"
    NAME "minecraft:trident"
    NAME "minecraft:turtle_helmet"
    NAME "minecraft:spyglass"
    .quad 0
; hurt sounds by the JSON name of the effect, in SN_HURT order after "hurt"
Lfxjson:
    NAME "thorns"
    NAME "drowning"
    NAME "burning"
    NAME "poking"
    NAME "freezing"
    .quad 0
Lprotnames:
    NAME "minecraft:protection"
    NAME "minecraft:fire_protection"
    NAME "minecraft:blast_protection"
    NAME "minecraft:projectile_protection"
    NAME "minecraft:feather_falling"
    .quad 0
; Blocks with a rule: name, K_*
.macro KB text, k
    NAME "\text"
    .quad \k
.endm
Lkindnames:
    KB "minecraft:hay_block", K_HAY
    KB "minecraft:honey_block", K_HONEY
    KB "minecraft:slime_block", K_SLIME
    KB "minecraft:powder_snow", K_SNOW
    KB "minecraft:pointed_dripstone", K_STALAG
    KB "minecraft:farmland", K_FARM
    KB "minecraft:turtle_egg", K_EGG
    KB "minecraft:magma_block", K_MAGMA
    KB "minecraft:cactus", K_CACTUS
    KB "minecraft:campfire", K_CAMP
    KB "minecraft:soul_campfire", K_SOULCAMP
    KB "minecraft:lava_cauldron", K_LAVACAULD
    KB "minecraft:water_cauldron", K_CAULD
    KB "minecraft:powder_snow_cauldron", K_CAULD
    KB "minecraft:sweet_berry_bush", K_BERRY
    KB "minecraft:wither_rose", K_ROSE
    KB "minecraft:cobweb", K_WEB
    KB "minecraft:fire", K_FIRE
    KB "minecraft:soul_fire", K_SOULFIRE
    KB "minecraft:bubble_column", K_BUBBLE
    KB "minecraft:shelf_mushroom", K_SHELF
    .quad 0
; hc/mobs/suffocation.rs bind: blocks that always suffocate, then never
Lalways:
    NAME "minecraft:dirt_path"
    NAME "minecraft:farmland"
    NAME "minecraft:mud"
    NAME "minecraft:soul_sand"
    .quad 0
Lnever:
    NAME "minecraft:mangrove_roots"
    NAME "minecraft:moving_piston"
    NAME "minecraft:glass"
    NAME "minecraft:tinted_glass"
    NAME "minecraft:copper_grate"
    .quad 0
Lneverend:
    NAME "_leaves"
    NAME "_stained_glass"
    NAME "_copper_grate"
    .quad 0
.text
.p2align 2

; ---------------------------------------------------------------- setup: names to ids, data files

; Lresolve(x0 zero-ended table of names, x1 i32 *out, x2 find function)
Lresolve:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov x20, x1
    mov x21, x2
1:  ldr x0, [x19], #8
    cbz x0, 2f
    blr x21
    str w0, [x20], #4
    b 1b
2:  ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; Lfinddmg(cstr) -> damage type id or -1
Lfinddmg:
    mov x1, x0
    CSTR x0, "minecraft:damage_type"
    b _reg_find
; Lfinddtag(cstr) -> tag index of a damage type tag or -1
Lfinddtag:
    mov x1, x0
    mov w0, #5
    b _tag_find

; Ljson(cstr folder with '/', cstr "minecraft:name", u64 *len) -> text of the data file or NULL
Ljson:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    sub sp, sp, #128
    mov x19, x1
    mov x20, x2
    mov x1, x0
    mov x0, sp
    mov x2, #128
    bl _strlcpy
    mov x0, x19
    mov w1, #':'
    bl _strchr
    cmp x0, #0
    csinc x1, x19, x0, eq
    mov x0, sp
    mov x2, #128
    bl _strlcat
    mov x0, sp
    mov x1, x20
    bl _json_file
    mov sp, x29
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lnum(text, len, path) -> s0 the number there, w0 1 or 0 (then s0 = 0)
Lnum:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    sub sp, sp, #80
    mov x3, sp
    bl _json_find
    cmp w0, #1
    b.ne 8f
    ldr w9, [sp, #JV_TYPE]
    cmp w9, #'n'
    b.ne 8f
    ldp x1, x2, [sp, #JV_PTR]
    mov x9, #47
    cmp x2, x9
    csel x2, x2, x9, lo
    add x0, sp, #32
    strb wzr, [x0, x2]
    bl _memcpy
    add x0, sp, #32
    mov x1, #0
    bl _strtod
    fcvt s0, d0
    mov w0, #1
    b 9f
8:  movi d0, #0
    mov w0, #0
9:  mov sp, x29
    ldp x29, x30, [sp], #16
    ret

; Lstreq(const JV *string, cstr) -> 1 if equal
Lstreq:
    ldp x9, x10, [x0, #JV_PTR]
1:  ldrb w12, [x1], #1
    cbz x10, 2f
    ldrb w11, [x9], #1
    sub x10, x10, #1
    cmp w11, w12
    b.eq 1b
    mov w0, #0
    ret
2:  cmp w12, #0
    cset w0, eq
    ret

; Lends(cstr, cstr suffix) -> 1 or 0
Lends:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov x20, x1
    bl _strlen
    mov x21, x0
    mov x0, x20
    bl _strlen
    subs x9, x21, x0
    b.lo 1f
    add x0, x19, x9
    mov x1, x20
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    b 2f
1:  mov w0, #0
2:  ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; Lin(cstr, zero-ended name table) -> 1 if it is in the table
Lin:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x1
1:  ldr x1, [x20], #8
    cbz x1, 2f
    mov x0, x19
    bl _strcmp
    cbnz w0, 1b
    mov w0, #1
    b 3f
2:  mov w0, #0
3:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lsetup(): everything looked up by name. Missing data leaves 0 or -1, which switches its rule off.
Lsetup:
    ENTER 256
    bl _combat_init
    ADR x0, Ldmgnames
    ADR x1, Ldmg
    ADR x2, Lfinddmg
    bl Lresolve
    ADR x0, Lfxnames
    ADR x1, Lfx
    ADR x2, _eff_find
    bl Lresolve
    ADR x0, Lsndnames
    ADR x1, Lsnd
    ADR x2, _snd_find
    bl Lresolve
    ADR x0, Litemnames
    ADR x1, Litems
    ADR x2, _item_find
    bl Lresolve
    ; effect id -> rule
    ADR x0, Lfxloc
    mov w1, #0
    mov x2, #256
    bl _memset
    ADR x9, Lfx
    ADR x10, Lfxloc
    mov w11, #0
1:  ldr w12, [x9, w11, uxtw #2]
    add w11, w11, #1
    cmp w12, #256
    b.hs 2f
    strb w11, [x10, w12, uxtw]
2:  cmp w11, #NFX
    b.lo 1b
    ADR x28, Lmisc
    mov w0, #1
    CSTR x1, "minecraft:freeze_immune_wearables"
    bl _tag_find
    str w0, [x28, #M_FREEZEIMM]
    mov w0, #1
    CSTR x1, "minecraft:axes"
    bl _tag_find
    str w0, [x28, #M_AXES]
    CSTR x0, "minecraft:player"
    bl _ent_find
    str w0, [x28, #M_PLAYERTYPE]
    bl Lsetench
    bl Lsetdmg
    bl Lsetkinds
    LEAVE

; Lsetench(): the numbers of the enchantments worn. data/minecraft/enchantment as hc's
; enchant.rs reads them: value = base + per_level_above_first * (level - 1).
Lsetench:
    ENTER 32
    ADR x19, Lprotnames
    ADR x20, Lprot
1:  ldr x21, [x19], #8
    cbz x21, 2f
    str xzr, [x20]
    CSTR x0, "enchantment/"
    mov x1, x21
    mov x2, sp
    bl Ljson
    mov x22, x0
    cbz x0, 3f
    ldr x1, [sp]
    CSTR x2, "effects|minecraft:damage_protection|0|effect|value|base"
    bl Lnum
    str s0, [x20]
    mov x0, x22
    ldr x1, [sp]
    CSTR x2, "effects|minecraft:damage_protection|0|effect|value|per_level_above_first"
    bl Lnum
    str s0, [x20, #4]
3:  add x20, x20, #8
    b 1b
2:  ADR x20, Lfireprot
    str xzr, [x20]
    CSTR x0, "enchantment/"
    CSTR x1, "minecraft:fire_protection"
    bl 5f
    ADR x20, Lresp
    str xzr, [x20]
    CSTR x0, "enchantment/"
    CSTR x1, "minecraft:respiration"
    bl 5f
    LEAVE
; the first attribute effect of an enchantment into x20
5:  str x30, [sp, #8]
    mov x2, sp
    bl Ljson
    mov x22, x0
    cbz x0, 6f
    ldr x1, [sp]
    CSTR x2, "effects|minecraft:attributes|0|amount|base"
    bl Lnum
    str s0, [x20]
    mov x0, x22
    ldr x1, [sp]
    CSTR x2, "effects|minecraft:attributes|0|amount|per_level_above_first"
    bl Lnum
    str s0, [x20, #4]
6:  ldr x30, [sp, #8]
    ret

; Lsetdmg(): the table of damage types. hw/damage_source.rs
Lsetdmg:
    ENTER 256
    ADR x0, Ldt
    mov w1, #0
    mov w2, #(DT_MAX*DT_SIZE)
    bl _memset
    ADR x0, Ltagnames
    add x1, sp, #64
    ADR x2, Lfinddtag
    bl Lresolve
    mov w19, #0                     ; id
    ADR x20, Ldt
1:  cmp w19, #DT_MAX
    b.hs 9f
    CSTR x0, "minecraft:damage_type"
    mov w1, w19
    bl _reg_name
    cbz x0, 9f
    mov x21, x0
    ; tags
    mov w22, #0
    mov w23, #0
2:  add x9, sp, #64
    ldr w0, [x9, w22, uxtw #2]
    tbnz w0, #31, 3f
    mov w1, w19
    bl _tag_has
    lsl w0, w0, w22
    orr w23, w23, w0
3:  add w22, w22, #1
    cmp w22, #NTAGS
    b.lo 2b
    str w23, [x20, #DT_FLAGS]
    ; the file
    CSTR x0, "damage_type/"
    mov x1, x21
    mov x2, sp
    bl Ljson
    mov x22, x0
    cbz x0, 6f
    ldr x1, [sp]
    CSTR x2, "exhaustion"
    bl Lnum
    str s0, [x20, #DT_EXH]
    mov x0, x22
    ldr x1, [sp]
    CSTR x2, "message_id"
    add x3, sp, #16
    bl _json_find
    cmp w0, #1
    b.ne 4f
    add x0, sp, #16
    add x1, x20, #DT_MSG
    mov x2, #(DT_SIZE-DT_MSG)
    bl _json_str
4:  mov x0, x22
    ldr x1, [sp]
    CSTR x2, "scaling"
    add x3, sp, #16
    bl _json_find
    cmp w0, #1
    b.ne 5f
    add x0, sp, #16
    CSTR x1, "always"
    bl Lstreq
    lsl w24, w0, #1
    add x0, sp, #16
    CSTR x1, "when_caused_by_living_non_player"
    bl Lstreq
    orr w0, w0, w24
    strb w0, [x20, #DT_SCALE]
5:  mov x0, x22
    ldr x1, [sp]
    CSTR x2, "effects"
    add x3, sp, #16
    bl _json_find
    cmp w0, #1
    b.ne 6f
    ADR x25, Lfxjson
    mov w24, #1
51: ldr x1, [x25], #8
    cbz x1, 6f
    add x0, sp, #16
    bl Lstreq
    cbnz w0, 52f
    add w24, w24, #1
    b 51b
52: strb w24, [x20, #DT_FX]
6:  ; which protection enchantments ask for this type
    ADR x25, Lprotnames
    mov w24, #0                     ; mask
    mov w26, #0
7:  ldr x1, [x25], #8
    cbz x1, 8f
    mov w0, w19
    bl Lprotects
    lsl w0, w0, w26
    orr w24, w24, w0
    add w26, w26, #1
    b 7b
8:  str w24, [x20, #DT_PROT]
    add x20, x20, #DT_SIZE
    add w19, w19, #1
    b 1b
9:  ADR x9, Lmisc
    str w19, [x9, #M_NDT]
    LEAVE

; Lprotects(w0 damage type, x1 enchantment name) -> 1 if its requirements hold for the type: every
; {id, expected} of the damage source predicate. Without a file 0, without requirements 1.
Lprotects:
    ENTER 384
    mov w19, w0
    CSTR x0, "enchantment/"
    mov x2, sp
    bl Ljson
    mov x20, x0
    cbz x0, 8f
    ldr x1, [sp]
    CSTR x2, "effects|minecraft:damage_protection|0|requirements"
    add x3, sp, #16
    bl _json_find
    cmp w0, #1
    b.ne 7f
    ldp x20, x21, [sp, #16]         ; the requirements object
    CSTR x22, "predicate|tags"
    mov x0, x20
    mov x1, x21
    mov x2, x22
    add x3, sp, #16
    bl _json_find
    cbnz w0, 1f
    CSTR x22, "terms|0|predicate|tags"
1:  mov w23, #0                     ; term
2:  CSTR x9, "id"
    bl 6f
    cmp w0, #1
    b.ne 7f                         ; no more terms: all held
    add x0, sp, #16
    add x1, sp, #200
    mov x2, #100
    bl _json_str
    tbnz w0, #31, 8f
    mov w0, #5
    add x1, sp, #200
    ldrb w9, [x1]                   ; the file writes "#minecraft:is_fire"
    cmp w9, #'#'
    cinc x1, x1, eq
    bl _tag_find
    mov w24, #0
    tbnz w0, #31, 3f
    mov w1, w19
    bl _tag_has
    mov w24, w0
3:  CSTR x9, "expected"
    bl 6f
    cmp w0, #1
    b.ne 4f
    ldr w9, [sp, #16+JV_TYPE]
    cmp w9, #'t'
    cset w9, eq
    cmp w9, w24
    b.ne 8f
4:  add w23, w23, #1
    b 2b
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; looks up "<path>|<term>|<x9>" into sp+16; keeps its caller's frame
6:  str x30, [sp, #8]
    add x0, sp, #64
    mov x1, #128
    sub sp, sp, #32
    str x22, [sp]
    str x23, [sp, #8]
    str x9, [sp, #16]
    CSTR x2, "%s|%d|%s"
    bl _snprintf
    add sp, sp, #32
    mov x0, x20
    mov x1, x21
    add x2, sp, #64
    add x3, sp, #16
    bl _json_find
    ldr x30, [sp, #8]
    ret

; Lsetkinds(): Lkind of every state
Lsetkinds:
    ENTER 32
    ADR x0, Lkind
    mov w1, #0
    MOV32 w2, 65536
    bl _memset
    ADR x28, Lkind
    ADR x19, Lkindnames
1:  ldp x0, x20, [x19], #16
    cbz x0, 3f
    bl _blk_find
    tbnz w0, #31, 1b
    bl Lstates
    cbz w22, 1b
2:  mov w0, w21
    mov w1, w20
    bl Lstatekind
    strb w0, [x28, w21, uxtw]
    add w21, w21, #1
    subs w22, w22, #1
    b.ne 2b
    b 1b
3:  CSTR x0, "minecraft:dirt"
    bl _blk_find
    mov w9, #0
    tbnz w0, #31, 4f
    bl Lblk
    ldr w9, [x0, #BK_DEFAULT]
4:  ADR x10, Lmisc
    str w9, [x10, #M_DIRT]
    ; which states suffocate
    mov w0, #0
    CSTR x1, "minecraft:causes_suffocation"
    bl _tag_find
    mov w24, w0
    mov w0, #SEC_BLOCKS
    mov x1, sp
    bl _pack_sec
    cbz x0, 9f
    ldr x25, [sp]
    lsr x25, x25, #6                ; BK_SIZE = 64
    mov w26, #0
5:  cmp w26, w25
    b.hs 9f
    mov w0, w26
    bl Lsuffrule
    mov w27, w0
    mov w0, w26
    bl Lstates
    cbz w22, 7f
6:  mov w0, w21
    mov w1, w27
    bl Lsuffstate
    cbz w0, 61f
    ldrb w9, [x28, w21, uxtw]
    orr w9, w9, #(1<<KB_SUFFOCATE)
    strb w9, [x28, w21, uxtw]
61: add w21, w21, #1
    subs w22, w22, #1
    b.ne 6b
7:  add w26, w26, #1
    b 5b
9:  LEAVE

; Lblk(w0 block) -> BK*
Lblk:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov w19, w0
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    add x0, x0, x19, lsl #6
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lstates(w0 block) -> w21 first state, w22 how many, none past the table
Lstates:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lblk
    ldp w21, w22, [x0, #BK_FIRST]
    add w9, w21, w22
    cmp w9, #16, lsl #12
    csel w22, w22, wzr, ls
    ldp x29, x30, [sp], #16
    ret

; Lpropis(w0 state, x1 property, x2 value) -> 1 if it has that value
Lpropis:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x2
    bl _st_get_str
    cbz x0, 1f
    mov x1, x19
    bl _strcmp
    cmp w0, #0
    cset w0, eq
1:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lstatekind(w0 state, w1 K_* of its block) -> the state's own kind
Lstatekind:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov w19, w0
    mov w20, w1
    cmp w1, #K_STALAG
    b.eq 1f
    cmp w1, #K_CAMP
    b.eq 2f
    cmp w1, #K_SOULCAMP
    b.eq 2f
    cmp w1, #K_CAULD
    b.eq 3f
    cmp w1, #K_BERRY
    b.ne 9f
    CSTR x1, "age"
    CSTR x2, "0"
    bl Lpropis
    add w20, w20, w0                ; K_BERRY0 = K_BERRY + 1
    b 9f
1:  CSTR x1, "vertical_direction"
    CSTR x2, "up"
    bl Lpropis
    cbz w0, 8f
    mov w0, w19
    CSTR x1, "thickness"
    CSTR x2, "tip"
    bl Lpropis
    cbz w0, 8f
    b 9f
2:  CSTR x1, "lit"
    CSTR x2, "true"
    bl Lpropis
    cbnz w0, 9f
8:  mov w20, #0
    b 9f
3:  CSTR x1, "level"
    bl _st_get_str
    mov w9, #1
    cbz x0, 4f
    ldrb w9, [x0]
    sub w9, w9, #'0'
4:  bfi w20, w9, #5, #2
9:  mov w0, w20
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lsuffrule(w0 block, w24 tag causes_suffocation) -> 0 never, 1 when a full block, 2 always,
; 3 unless an extended piston. hc/mobs/suffocation.rs bind. A shulker box counts as shut.
Lsuffrule:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov w19, w0
    bl Lblk
    mov x21, x0
    ldr w0, [x21, #BK_NAME]
    bl _pack_str
    mov x20, x0
    CSTR x1, "shulker_box"
    bl Lends
    cbnz w0, 5f
    mov x0, x20
    ADR x1, Lalways
    bl Lin
    cbnz w0, 5f
    mov x0, x20
    ADR x1, Lnever
    bl Lin
    cbnz w0, 8f
    ADR x21, Lneverend
1:  ldr x1, [x21], #8
    cbz x1, 2f
    mov x0, x20
    bl Lends
    cbnz w0, 8f
    b 1b
2:  mov x0, x20
    CSTR x1, "minecraft:piston"
    bl _strcmp
    cbz w0, 6f
    mov x0, x20
    CSTR x1, "minecraft:sticky_piston"
    bl _strcmp
    cbz w0, 6f
    tbnz w24, #31, 8f
    mov w0, w24
    mov w1, w19
    bl _tag_has
    b 9f
5:  mov w0, #2
    b 9f
6:  mov w0, #3
    b 9f
8:  mov w0, #0
9:  ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; Lsuffstate(w0 state, w1 rule) -> 1 if this state suffocates
Lsuffstate:
    cbz w1, 8f
    cmp w1, #2
    b.eq 7f
    b.hi 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _st_rec
    ldr w0, [x0, #ST_FLAGS]
    ubfx w0, w0, #1, #1             ; SF_FULLCOLL
    ldp x29, x30, [sp], #16
    ret
1:  CSTR x1, "extended"
    CSTR x2, "false"
    b Lpropis
7:  mov w0, #1
    ret
8:  mov w0, #0
    ret

; ---------------------------------------------------------------- binding and small accessors

; _vit_init(VT*): looks everything up in the open data pack and starts a new life: health 20,
; food 20, saturation 5 (hw/food.rs FoodData::default), air 300, no effects, no experience.
FN _vit_init
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl Lsetup
    ADR x9, Lvst
    ldr w10, [x9, #S_SEEDED]
    cbnz w10, 1f
    bl _rt_time_ns
    bl _vit_seed
1:  str wzr, [x19, #VT_SPAWN+12]
    ADR x9, _vit_lastdeath
    str wzr, [x9]
    mov x0, x19
    bl Lnewlife
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lnewlife(VT*): the start values, keeping only the respawn point
Lnewlife:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    mov w1, #0
    mov x2, #VT_SPAWN
    bl _memset
    LITS s0, 0x41a00000             ; 20
    str s0, [x19, #VT_HEALTH]
    mov w9, #20
    str w9, [x19, #VT_FOOD]
    fmov s0, #5.0
    str s0, [x19, #VT_SAT]
    mov w9, #MAXAIR
    str w9, [x19, #VT_AIR]
    mov w9, #-20
    str w9, [x19, #VT_FIRE]
    ADR x9, Lvst
    str xzr, [x9, #S_FALL]
    str xzr, [x9, #S_IMPON]
    stp xzr, xzr, [x9, #S_USEITEM]
    stp wzr, wzr, [x9, #S_TICK]
    stp wzr, wzr, [x9, #S_PSNOW]
    stp xzr, xzr, [x9, #S_NHID]
    fmov d0, #1.0
    str d0, [x9, #S_BURN]
    str xzr, [x9, #S_LANDED]
    HOOK VH_RESET
    mov x0, x19
    bl Lmirror
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _vit_bind(PL*, LVL*, IV*): the body, level and inventory that go with the VT. _vit_tick refreshes
; the first two, so this is needed once after start and whenever the inventory moves.
FN _vit_bind
    ADR x9, Lvst
    stp x0, x1, [x9, #S_PL]
    str x2, [x9, #S_IV]
    ret

; _vit_seed(i64): seeds the player's own random
FN _vit_seed
    ADR x9, Lvst
    mov w10, #1
    str w10, [x9, #S_SEEDED]
    mov x1, x0
    add x0, x9, #S_RNG
    b _lr_seed

; _vit_xpseed() -> i32*, the seed of the enchanting table's offers: work.s
FN _vit_xpseed
    ADR x0, Lvst+S_XPSEED
    ret

; _vit_random() -> LR*, the player's own random
FN _vit_random
    ADR x0, Lvst+S_RNG
    ret

; _vit_rules(w0 VR_* bits): 1 keep inventory, 2 no natural regeneration, 4 no fall damage,
; 8 no drowning damage, 16 no fire damage, 32 no freeze damage
FN _vit_rules
    ADR x9, Lvst
    str w0, [x9, #S_RULES]
    ret

; _vit_on_death(fn, ctx): fn(ctx, const SK*, const double position_and_velocity[6]) gets every
; dropped stack. The callee copies it (and retains SK_COMP if it keeps it). NULL = _ent_drop.
FN _vit_on_death
    ADR x9, Lvst
    stp x0, x1, [x9, #S_DROPFN]
    ret

; _vit_fall() -> d0 fall distance. _vit_fall_reset(): ladders, portals, teleports, mounts
FN _vit_fall
    ADR x9, Lvst
    ldr d0, [x9, #S_FALL]
    ret
FN _vit_fall_reset
    ADR x9, Lvst
    str xzr, [x9, #S_FALL]
    ret

; _vit_impulse(d0 y): a wind burst threw the player from height y: only the fall below it hurts.
; hw/living_fall.rs set_ignore_fall_damage
FN _vit_impulse
    ADR x9, Lvst
    str d0, [x9, #S_IMPY]
    mov w10, #1
    ldr w11, [x9, #S_GRACE]
    mov w12, #40
    cmp w11, w12
    csel w11, w11, w12, gt
    stp w10, w11, [x9, #S_IMPON]
    ret

; _vit_cause(w0 damage type) -> its message id for "death.attack.<id>", "" when unknown
FN _vit_cause
    cmp w0, #DT_MAX
    csel w0, w0, wzr, lo
    ADR x9, Ldt
    add x0, x9, x0, lsl #6
    add x0, x0, #DT_MSG
    ret

; Lmirror(VT*): PL_HEALTH follows VT_HEALTH, for the HUD and the save. Leaves x0.
Lmirror:
    ADR x9, Lvst
    ldr x9, [x9, #S_PL]
    cbz x9, 1f
    ldr w10, [x0, #VT_HEALTH]
    str w10, [x9, #PL_HEALTH]
1:  ret

; Lcreative() -> w0 1 for a creative player or a spectator: invulnerable, may fly. Clobbers x9.
Lcreative:
    ADR x9, Lvst
    ldr x9, [x9, #S_PL]
    mov w0, #0
    cbz x9, 1f
    ldr w9, [x9, #PL_MODE]
    and w0, w9, #1
1:  ret

; Lslot(w0 IV slot) -> x0 its SK* if something is in it, else NULL. Clobbers x9, x10.
Lslot:
    ADR x9, Lvst
    ldr x9, [x9, #S_IV]
    cbz x9, 1f
    mov w0, w0
    add x0, x9, x0, lsl #5
    ldp w9, w10, [x0, #SK_ITEM]
    cmp w9, #0
    ccmp w10, #0, #4, ne
    csel x0, x0, xzr, gt
    ret
1:  mov x0, #0
    ret

; Lhandslot(w0 0 main, 1 off) -> w0 IV slot. Clobbers x9.
Lhandslot:
    cbnz w0, 1f
    ADR x9, Lvst
    ldr x9, [x9, #S_IV]
    cbz x9, 2f
    ldr w0, [x9, #IV_SELECTED]
    ret
1:  mov w0, #40
2:  ret

; Linvchanged(): counts an inventory change. Clobbers x9, x10.
Linvchanged:
    ADR x9, Lvst
    ldr x9, [x9, #S_IV]
    cbz x9, 1f
    ldr w10, [x9, #IV_CHANGED]
    add w10, w10, #1
    str w10, [x9, #IV_CHANGED]
1:  ret

; Lsay(w0 SN_*, s0 volume, s1 pitch): a sound at the player's feet
Lsay:
    ADR x9, Lsnd
    ldr w1, [x9, w0, uxtw #2]
; Lsayid(w1 sound id, s0 volume, s1 pitch)
Lsayid:
    tbnz w1, #31, 1f
    ADR x9, Lvst
    ldp x10, x0, [x9, #S_PL]
    cbz x10, 1f
    cbz x0, 1f
    fmov s3, s0
    fmov s4, s1
    ldp d0, d1, [x10, #PL_POS]
    ldr d2, [x10, #PL_POS+16]
    b _lvl_sound
1:  ret

; Lfloat() -> s0 nextFloat of the player's random
Lfloat:
    ADR x0, Lvst+S_RNG
    b _lr_float

; Ltriangle(s0 mode, s1 deviation) -> s0 mode + deviation * (nextFloat - nextFloat)
Ltriangle:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp s0, s1, [sp, #16]
    bl Lfloat
    str s0, [sp, #24]
    bl Lfloat
    ldp s1, s2, [sp, #20]
    fsub s0, s2, s0
    fmul s0, s1, s0
    ldr s1, [sp, #16]
    fadd s0, s1, s0
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- effects: hr/effects.rs

; _vit_effect(const VT*, w1 effect id) -> amplifier, or -1 without the effect
FN _vit_effect
    ldr w9, [x0, #VT_NEFF]
    add x10, x0, #VT_EFF
1:  cbz w9, 2f
    ldp w11, w12, [x10], #EI_SIZE
    sub w9, w9, #1
    cmp w11, w1
    b.ne 1b
    mov w0, w12
    ret
2:  mov w0, #-1
    ret

; Lamp(x0 VT*, w1 FX_*) -> amplifier or -1. Flags: N set when absent. Clobbers x9-x12.
Lamp:
    ADR x9, Lfx
    ldr w1, [x9, w1, uxtw #2]
    str x30, [sp, #-16]!
    bl _vit_effect
    ldr x30, [sp], #16
    cmp w0, #0
    ret

; Lfind(VT*, w1 id) -> index or -1
Lfind:
    ldr w9, [x0, #VT_NEFF]
    add x10, x0, #VT_EFF
    mov w11, #0
1:  cmp w11, w9
    b.hs 2f
    ldr w12, [x10], #EI_SIZE
    cmp w12, w1
    b.eq 3f
    add w11, w11, #1
    b 1b
2:  mov w11, #-1
3:  mov w0, w11
    ret

; EIs a and b in w registers: shorter r, a, b -> r = 1 if duration a ends before b (-1 = never)
.macro SHORTER r, a, b
    cmp \a, \b
    cset \r, lt
    cmn \b, #1
    csinc \r, \r, wzr, ne           ; anything is shorter than forever
    cmn \a, #1
    csel \r, wzr, \r, eq            ; and forever is shorter than nothing
.endm

; _vit_effect_add(VT*, const EI*) -> 1 if it changed anything. Instant effects are kept
; too and act when the effects tick (hr/effects.rs periodic); potions use _vit_effect_instant. The
; merge is MobEffectInstance.update (hr/effects.rs update): a stronger effect replaces a weaker
; one and hides it if that one lasts longer; a weaker, longer one is kept behind.
; Holds 16 effects with 4 hidden ones each; a 17th effect is refused.
FN _vit_effect_add
    ENTER 128
    mov x19, x0
    ldp w20, w21, [x1, #EI_ID]
    ldp w22, w23, [x1, #EI_DUR]
    cmp w20, #256
    b.hs Lrefuse
    cmp w21, #0
    csel w21, w21, wzr, gt
    mov w9, #255
    cmp w21, w9
    csel w21, w21, w9, lt
    ADR x9, Lfxloc
    ldrb w24, [x9, w20, uxtw]       ; FX_* + 1
    ADR x28, Lvst
    mov x0, x19
    mov w1, w20
    bl Lfind
    tbz w0, #31, 3f
    ; new
    ldr w25, [x19, #VT_NEFF]
    cmp w25, #16
    b.hs Lrefuse
    add x9, x19, #VT_EFF
    add x9, x9, w25, uxtw #4
    stp w20, w21, [x9, #EI_ID]
    stp w22, w23, [x9, #EI_DUR]
    add x9, x28, #S_NHID
    strb wzr, [x9, w25, uxtw]
    add w25, w25, #1
    str w25, [x19, #VT_NEFF]
    mov w26, #1
    b Lstarted
3:  ; the chain: itself, then what it hides, at sp with room for one more
    mov w25, w0
    add x9, x19, #VT_EFF
    add x9, x9, w25, uxtw #4
    ldr q0, [x9]
    str q0, [sp]
    add x10, x28, #S_HID
    add x10, x10, x25, lsl #6      ; HIDMAX * EI_SIZE = 64
    ldp q0, q1, [x10]
    ldp q2, q3, [x10, #32]
    stp q0, q1, [sp, #16]
    stp q2, q3, [sp, #48]
    add x11, x28, #S_NHID
    ldrb w27, [x11, w25, uxtw]
    add w27, w27, #1                ; its length
    mov w26, #0                     ; changed, of the first one
    mov x12, sp                     ; the instance at hand
    mov w13, #0                     ; its place
4:  mov w14, #0                     ; changed
    mov w8, #0                      ; go on with the next one
    ldp w1, w2, [x12, #EI_AMP]
    cmp w21, w1
    b.le 6f
    SHORTER w3, w22, w2
    cbz w3, 5f
    ; hide a copy of it: move the rest of the chain down
    mov w4, w27
41: cmp w4, w13
    b.ls 42f
    sub w5, w4, #1
    add x6, sp, w5, uxtw #4
    ldr q0, [x6]
    str q0, [x6, #16]
    mov w4, w5
    b 41b
42: add w27, w27, #1
5:  stp w21, w22, [x12, #EI_AMP]
    mov w14, #1
    b 7f
6:  SHORTER w3, w2, w22
    cbz w3, 7f
    cmp w21, w1
    b.ne 61f
    str w22, [x12, #EI_DUR]
    mov w14, #1
    b 7f
61: add w4, w13, #1
    cmp w4, w27
    b.lo 62f
    add x6, sp, w4, uxtw #4
    stp w20, w21, [x6, #EI_ID]
    stp w22, w23, [x6, #EI_DUR]
    add w27, w27, #1
    b 7f
62: mov w8, #1
7:  ; ambient changes when the effect did or when it stops being ambient; the rest is copied
    ldr w5, [x12, #EI_FLAGS]
    bic w6, w5, w23
    and w6, w6, #1
    orr w6, w6, w14
    cbz w6, 71f
    bfxil w5, w23, #0, #1
    mov w14, #1
71: eor w6, w5, w23
    tst w6, #6
    b.eq 72f
    and w6, w6, #6
    eor w5, w5, w6
    mov w14, #1
72: str w5, [x12, #EI_FLAGS]
    cbnz w13, 8f
    mov w26, w14
8:  cbz w8, 9f
    add x12, x12, #EI_SIZE
    add w13, w13, #1
    b 4b
9:  ldr q0, [sp]
    add x9, x19, #VT_EFF
    str q0, [x9, w25, uxtw #4]
    ldp q0, q1, [sp, #16]
    ldp q2, q3, [sp, #48]
    stp q0, q1, [x10]
    stp q2, q3, [x10, #32]
    sub w27, w27, #1
    cmp w27, #HIDMAX
    mov w9, #HIDMAX
    csel w27, w27, w9, lo
    strb w27, [x11, w25, uxtw]
Lstarted:
    ; onEffectStarted: absorption fills its hearts even when nothing changed
    cmp w24, #(FX_ABSORB+1)
    b.ne 1f
    add w9, w21, #1
    lsl w9, w9, #2
    scvtf s0, w9
    ldr s1, [x19, #VT_ABSORB]
    fmax s0, s0, s1
    str s0, [x19, #VT_ABSORB]
1:  mov x0, x19
    bl Lclampattrs
    mov w0, w26
    LEAVE
Lrefuse:
    mov w0, #0
    LEAVE

; Lremove(VT*, w1 index): takes an effect out and closes the gap, hidden ones included
Lremove:
    ADR x9, Lvst
    ldr w10, [x0, #VT_NEFF]
    sub w10, w10, #1
    str w10, [x0, #VT_NEFF]
    add x11, x0, #VT_EFF
    add x11, x11, w1, uxtw #4
    add x12, x9, #S_HID
    mov w1, w1
    add x12, x12, x1, lsl #6
    add x13, x9, #S_NHID
    add x13, x13, w1, uxtw
1:  cmp w1, w10
    b.hs 2f
    ldr q0, [x11, #16]
    str q0, [x11], #16
    ldp q0, q1, [x12, #64]
    ldp q2, q3, [x12, #96]
    stp q0, q1, [x12], #32
    stp q2, q3, [x12], #32
    ldrb w14, [x13, #1]
    strb w14, [x13], #1
    add w1, w1, #1
    b 1b
2:  ret

; _vit_effect_remove(VT*, w1 effect id) -> 1 if it was there
FN _vit_effect_remove
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl Lfind
    tbnz w0, #31, 1f
    mov w1, w0
    mov x0, x19
    bl Lremove
    mov x0, x19
    bl Lclampattrs
    mov w0, #1
    b 2f
1:  mov w0, #0
2:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _vit_effects_clear(VT*)
FN _vit_effects_clear
    str wzr, [x0, #VT_NEFF]
; Lclampattrs(VT*): a lower maximum takes health and absorption down with it. Keeps nothing.
Lclampattrs:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    mov w1, #AT_MAXHEALTH
    bl _vit_attr
    fcvt s0, d0
    ldr s1, [x19, #VT_HEALTH]
    fmin s0, s0, s1
    str s0, [x19, #VT_HEALTH]
    mov x0, x19
    mov w1, #AT_MAXABSORB
    bl _vit_attr
    fcvt s0, d0
    ldr s1, [x19, #VT_ABSORB]
    fmin s0, s0, s1
    str s0, [x19, #VT_ABSORB]
    mov x0, x19
    bl Lmirror
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lshifted(w0 4 or 6, w1 amplifier, d0 scale) -> w0 (scale * (w0 << amplifier) + 0.5) as int
Lshifted:
    lsl w0, w0, w1                  ; the shift counts modulo 32, as Java's
    scvtf d1, w0
    fmul d0, d0, d1
    fmov d1, #0.5
    fadd d0, d0, d1
    fcvtzs w0, d0
    ret

; _vit_effect_instant(VT*, w1 effect id, w2 amplifier, d0 scale): instant health, instant damage and
; saturation; scale is 1 for a drunk potion and the distance factor of a splash.
; Any other effect: nothing.
FN _vit_effect_instant
    cmp w1, #256
    b.hs 9f
    ADR x9, Lfxloc
    ldrb w9, [x9, w1, uxtw]
    mov w1, w2
    cmp w9, #(FX_HEAL+1)
    b.eq 1f
    cmp w9, #(FX_HARM+1)
    b.eq 2f
    cmp w9, #(FX_SATUR+1)
    b.eq 3f
9:  ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov w0, #4
    bl Lshifted
    cmp w0, #0                      ; a shift into the sign heals nothing
    csel w0, w0, wzr, gt
    scvtf s0, w0
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    b _vit_heal
2:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov w0, #6
    bl Lshifted
    scvtf s0, w0
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    DMG w1, D_MAGIC
    mov x2, #0
    b _vit_hurt
3:  add w1, w2, #1                  ; amplifier + 1 food with modifier 1.0
    scvtf s0, w1
    fadd s0, s0, s0
    b Lfeed

; Ltickeffects(VT*): one tick of every effect, then their actions in order. hr/effects.rs tick
Ltickeffects:
    ENTER 128
    mov x19, x0
    ADR x20, Lvst
    mov w21, #0                     ; index
    mov w22, #0                     ; actions at sp: i32 FX_*, i32 amplifier
    mov w27, #0                     ; something ended or fell back
1:  ldr w9, [x19, #VT_NEFF]
    cmp w21, w9
    b.hs 6f
    add x23, x19, #VT_EFF
    add x23, x23, w21, uxtw #4
    ldp w24, w25, [x23, #EI_ID]
    ldr w26, [x23, #EI_DUR]
    ADR x9, Lfxloc
    ldrb w24, [x9, w24, uxtw]
    cmn w26, #1
    b.eq 2f
    cmp w26, #0
    b.le 5f
    mov w0, w26
    b 3f
2:  ldr w0, [x20, #S_TICK]
3:  sub w1, w24, #1
    mov w2, w25
    bl Lperiodic
    cbz w0, 31f
    add x9, sp, w22, uxtw #3
    sub w10, w24, #1
    stp w10, w25, [x9]
    add w22, w22, #1
31: cmp w24, #(FX_ABSORB+1)
    b.ne 32f
    ldr s0, [x19, #VT_ABSORB]
    fcmp s0, #0.0
    b.ls 5f                         ; its hearts are gone
32: ; count down, hidden ones too; -1 and 0 stay
    add x10, x20, #S_NHID
    ldrb w11, [x10, w21, uxtw]
    add x12, x20, #S_HID
    add x12, x12, x21, lsl #6
    mov w13, #0
33: cmp w13, w11
    b.hs 34f
    add x14, x12, w13, uxtw #4
    ldr w15, [x14, #EI_DUR]
    cmp w15, #0
    cset w16, gt
    sub w15, w15, w16
    str w15, [x14, #EI_DUR]
    add w13, w13, #1
    b 33b
34: cmp w26, #0
    cset w16, gt
    sub w26, w26, w16
    str w26, [x23, #EI_DUR]
    cbnz w26, 4f
    cbz w11, 5f
    ; it ran out: the strongest hidden one takes over
    mov w27, #1
    ldr q0, [x12]
    str q0, [x23]
    ldp q0, q1, [x12, #16]
    ldr q2, [x12, #48]
    stp q0, q1, [x12]
    str q2, [x12, #32]
    sub w11, w11, #1
    strb w11, [x10, w21, uxtw]
    ldr w9, [x23, #EI_DUR]
    cbz w9, 5f
4:  add w21, w21, #1
    b 1b
5:  mov w27, #1
    mov x0, x19
    mov w1, w21
    bl Lremove
    b 1b
6:  cbz w27, 7f
    mov x0, x19
    bl Lclampattrs
7:  mov w21, #0
8:  cmp w21, w22
    b.hs 9f
    add x9, sp, w21, uxtw #3
    ldp w1, w2, [x9]
    mov x0, x19
    bl Lact
    add w21, w21, #1
    b 8b
9:  LEAVE

; Lperiodic(w0 time, w1 FX_*, w2 amplifier) -> 1 if the effect acts this tick. hr/effects.rs periodic
Lperiodic:
    mov w9, #50
    cmp w1, #FX_REGEN
    b.eq 1f
    mov w9, #25
    cmp w1, #FX_POISON
    b.eq 1f
    mov w9, #40
    cmp w1, #FX_WITHER
    b.eq 1f
    cmp w1, #FX_HEAL                ; instant ones: in every tick they are there
    ccmp w1, #FX_HARM, #4, ne
    ccmp w1, #FX_SATUR, #4, ne
    b.eq 3f
    cmp w1, #FX_HUNGER
    ccmp w1, #FX_FREEZE, #4, ne
    cset w0, eq
    ret
3:  cmp w0, #0
    cset w0, gt
    ret
1:  lsr w9, w9, w2                  ; modulo 32
    cbz w9, 2f
    sdiv w10, w0, w9
    msub w10, w10, w9, w0
    cmp w10, #0
    cset w0, eq
    ret
2:  mov w0, #1
    ret

; Lact(VT*, w1 FX_*, w2 amplifier)
Lact:
    cmp w1, #FX_REGEN
    b.eq 1f
    cmp w1, #FX_POISON
    b.eq 2f
    cmp w1, #FX_WITHER
    b.eq 3f
    cmp w1, #FX_FREEZE
    b.eq Lfreezeonce
    cmp w1, #FX_HUNGER
    b.ne 4f
    add w2, w2, #1                  ; hunger: 0.005 per level
    scvtf s0, w2
    LITS s1, F_0_005
    fmul s0, s1, s0
    b _vit_exhaust
1:  fmov s0, #1.0
    b _vit_heal
2:  ldr s0, [x0, #VT_HEALTH]
    fmov s1, #1.0
    fcmp s0, s1
    b.le 9f
    fmov s0, s1
    DMG w1, D_MAGIC
    mov x2, #0
    b _vit_hurt
3:  fmov s0, #1.0
    DMG w1, D_WITHER
    mov x2, #0
    b _vit_hurt
4:  ADR x9, Lfx
    ldr w1, [x9, w1, uxtw #2]
    fmov d0, #1.0
    b _vit_effect_instant
9:  ret

; ---------------------------------------------------------------- attributes

.set AT_SPEED, 0        ; movement speed multiplier
.set AT_ATKSPEED, 1     ; attack speed, base 4
.set AT_ATTACK, 2       ; attack damage, base 1, without enchantments
.set AT_MAXHEALTH, 3
.set AT_MAXABSORB, 4
.set AT_SAFEFALL, 5
.set AT_LUCK, 6
.set AT_DIG, 7          ; mining speed factor of haste, conduit power and mining fatigue
.set AT_ARMOR, 8
.set AT_TOUGH, 9
.set AT_KBRES, 10

; the same numbers as a server says them, NaN: it has not. attrwire.s
.section __DATA,__data
.p2align 3
.globl _vit_server
_vit_server: .quad 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000
.text
.p2align 2

; _vit_attr(const VT*, w1 which) -> d0 the attribute with effects and equipment in it:
;   0 speed multiplier, 1 attack speed, 2 attack damage, 3 max health, 4 max absorption,
;   5 safe fall distance, 6 luck, 7 mining speed factor, 8 armor, 9 toughness, 10 knockback resistance
; hr/effects.rs modifiers (each amount times amplifier + 1), hc/attack_strength.rs base 4.0
FN _vit_attr
    ENTER 0
    mov x19, x0
    cmp w1, #11
    b.hs 99f
    ADR x9, _vit_server             ; on a server its value has all of this in it
    ldr d0, [x9, w1, uxtw #3]
    fcmp d0, d0
    b.vs 98f
    LEAVE
98: ADR x9, Lattrs
    ldr w10, [x9, w1, uxtw #2]
    add x9, x9, w10, sxtw
    br x9
.p2align 2
Lattrs:
    .long Lat0-Lattrs, Lat1-Lattrs, Lat2-Lattrs, Lat3-Lattrs, Lat4-Lattrs, Lat5-Lattrs
    .long Lat6-Lattrs, Lat7-Lattrs, Lat8-Lattrs, Lat9-Lattrs, Lat10-Lattrs
; d8 *= 1 + k * (amplifier + 1) when the effect is on
.macro TIMES fx, k
    mov x0, x19
    mov w1, #\fx
    bl Lamp
    b.mi 1f
    add w0, w0, #1
    scvtf d0, w0
    LITD d1, \k
    fmul d0, d1, d0
    fmov d1, #1.0
    fadd d0, d1, d0
    fmul d8, d8, d0
1:
.endm
; d8 += k * (amplifier + 1)
.macro PLUS fx, k
    mov x0, x19
    mov w1, #\fx
    bl Lamp
    b.mi 1f
    add w0, w0, #1
    scvtf d0, w0
    fmov d1, #\k
    fmul d0, d1, d0
    fadd d8, d8, d0
1:
.endm
; d8, the base and what is added to it, with what /attribute did: before effects multiply it
.macro OWN which
    mov w0, #\which
    fmov d0, d8
    bl _gc_attr
    fmov d8, d0
.endm
99: movi d0, #0
    LEAVE
Lat0:
    fmov d8, #1.0
    OWN AT_SPEED
    TIMES FX_SPEED, Lk02
    TIMES FX_SLOW, Lk15
    b Lfloor0
Lat1:
    mov w20, #IT_ATKSPD
    fmov d8, #4.0
    bl Lheldstat
    OWN AT_ATKSPEED
    TIMES FX_HASTE, Lk01
    mov x0, x19
    mov w1, #FX_FATIGUE
    bl Lamp
    b.mi Lfloor0
    add w0, w0, #1
    scvtf d0, w0
    LITD d1, Lk01
    fnmul d0, d1, d0
    fmov d1, #1.0
    fadd d0, d1, d0
    fmul d8, d8, d0
    b Lfloor0
Lat2:
    mov w20, #IT_ATKDMG
    fmov d8, #1.0
    bl Lheldstat
    PLUS FX_STRENGTH, 3.0
    PLUS FX_WEAK, -4.0
    OWN AT_ATTACK
    b Lfloor0
Lat3:
    fmov d8, #20.0
    PLUS FX_HEALTH, 4.0
    OWN AT_MAXHEALTH
    b Ldone
Lat4:
    movi d8, #0
    PLUS FX_ABSORB, 4.0
    OWN AT_MAXABSORB
    b Ldone
Lat5:
    fmov d8, #3.0
    PLUS FX_JUMP, 1.0
    OWN AT_SAFEFALL
    b Ldone
Lat6:
    movi d8, #0
    PLUS FX_LUCK, 1.0
    PLUS FX_UNLUCK, -1.0
    OWN AT_LUCK
    b Ldone
Lat7:
    ; 1 + (amplifier + 1) * 0.2 of the better of haste and conduit power, then 0.3^(amplifier + 1)
    fmov s8, #1.0
    mov x0, x19
    mov w1, #FX_HASTE
    bl Lamp
    mov w20, w0
    mov x0, x19
    mov w1, #FX_CONDUIT
    bl Lamp
    cmp w0, w20
    csel w0, w0, w20, gt
    tbnz w0, #31, 1f
    add w0, w0, #1
    scvtf s0, w0
    LITS s1, F_0_2
    fmul s0, s0, s1
    fadd s8, s8, s0
1:  mov x0, x19
    mov w1, #FX_FATIGUE
    bl Lamp
    b.mi 2f
    add w0, w0, #1
    scvtf d1, w0
    LITD d0, Lkpt3
    bl _pow
    fcvt s0, d0
    fmul s8, s8, s0
2:  fcvt d8, s8
    mov w0, #AT_DIG                 ; the attribute block_break_speed is a factor of its own
    fmov d0, #1.0
    bl _gc_attr
    fmul d8, d8, d0
    b Ldone
Lat8:
    mov w20, #IT_ARMOR
    mov w22, #AT_ARMOR
    b 1f
Lat9:
    mov w20, #IT_TOUGH
    mov w22, #AT_TOUGH
    b 1f
Lat10:
    mov w20, #IT_KBRES
    mov w22, #AT_KBRES
1:  movi d8, #0
    mov w21, #36
2:  mov w0, w21
    bl Lslot
    cbz x0, 3f
    ldr w0, [x0, #SK_ITEM]
    bl _item_rec
    cbz x0, 3f
    ldrb w9, [x0, #IT_EQSLOT]       ; only in the slot it is made for
    sub w10, w21, #35
    cmp w9, w10
    b.ne 3f
    ldr s0, [x0, w20, uxtw]
    fcvt d0, s0
    fadd d8, d8, d0
3:  add w21, w21, #1
    cmp w21, #40
    b.lo 2b
    mov w0, w22
    fmov d0, d8
    bl _gc_attr
    fmov d8, d0
    b Ldone
Lfloor0:
    movi d0, #0
    fmaxnm d8, d8, d0
Ldone:
    fmov d0, d8
    LEAVE
; d8 += the f32 at offset w20 of the item in the main hand
Lheldstat:
    str x30, [sp, #-16]!
    mov w0, #0
    bl Lhandslot
    bl Lslot
    cbz x0, 1f
    ldr w0, [x0, #SK_ITEM]
    bl _item_rec
    cbz x0, 1f
    ldr s0, [x0, w20, uxtw]
    fcvt d0, s0
    fadd d8, d8, d0
1:  ldr x30, [sp], #16
    ret

; ---------------------------------------------------------------- damage

; _vit_heal(VT*, s0 amount): nothing for the dead. hw/living_health.rs heal, set_health
FN _vit_heal
    ldr s1, [x0, #VT_HEALTH]
    fcmp s1, #0.0
    b.le 1f
    b.vs 1f
    fadd s0, s1, s0
; Lsethealth(VT*, s0): clamped to 0..maximum
Lsethealth:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    str s0, [sp, #24]
    mov x19, x0
    mov w1, #AT_MAXHEALTH
    bl _vit_attr
    fcvt s1, d0
    ldr s0, [sp, #24]
    movi d2, #0
    fmax s0, s0, s2
    fmin s0, s0, s1
    str s0, [x19, #VT_HEALTH]
    mov x0, x19
    bl Lmirror
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
1:  ret

; _vit_armor(s0 damage, s1 armor, s2 toughness) -> s0 what armour leaves. hw/damage_reduction.rs
FN _vit_armor
    frintm s1, s1                   ; armour points count whole
    fmov s3, #4.0
    fdiv s2, s2, s3
    fmov s3, #2.0
    fadd s2, s3, s2                 ; 2 + toughness / 4
    fdiv s2, s0, s2
    fsub s2, s1, s2
    LITS s3, F_0_2
    fmul s3, s1, s3
    fcmp s2, s3
    fcsel s2, s3, s2, mi
    fmov s3, #20.0
    fcmp s2, s3
    fcsel s2, s3, s2, gt
    fmov s3, #25.0
    fdiv s2, s2, s3
    fmov s3, #1.0
    fsub s2, s3, s2
    fmul s0, s0, s2
    ret

; _vit_epf(s0 damage, s1 protection points) -> s0 what enchantments leave. hw/damage_reduction.rs
FN _vit_epf
    movi d2, #0
    fcmp s1, s2
    fcsel s1, s2, s1, mi
    fmov s3, #20.0
    fcmp s1, s3
    fcsel s1, s3, s1, gt
    fmov s3, #25.0
    fdiv s1, s1, s3
    fmov s3, #1.0
    fsub s1, s3, s1
    fmul s0, s0, s1
    ret

; Lprotection(w0 DT_PROT mask) -> s0 protection points of everything worn
Lprotection:
    ENTER 0
    mov w19, w0
    movi d8, #0
    cbz w19, 9f
    mov w20, #36
1:  mov w0, w20
    bl Lslot
    mov x21, x0
    cbz x0, 4f
    ldr x9, [x0, #SK_COMP]          ; no components, no enchantments
    cbz x9, 4f
    ADR x22, Lprotnames
    ADR x23, Lprot
    mov w24, w19
2:  ldr x1, [x22], #8
    cbz x1, 4f
    tbz w24, #0, 3f
    mov x0, x21
    bl _item_ench_level
    cmp w0, #0
    b.le 3f
    ldp s0, s1, [x23]
    sub w0, w0, #1
    scvtf s2, w0
    fmul s1, s1, s2
    fadd s0, s0, s1
    fadd s8, s8, s0
3:  lsr w24, w24, #1
    add x23, x23, #8
    b 2b
4:  add w20, w20, #1
    cmp w20, #40
    b.lo 1b
9:  fmov s0, s8
    LEAVE

; Lwear(s0 damage, w0 1 when the source is fire, w1 first slot): worn pieces from that slot up to the
; helmet lose max(damage / 4, 1) durability. hw/living_damage.rs hurt_armor
Lwear:
    ENTER 0
    fcmp s0, #0.0
    b.le 9f
    mov w19, w0
    mov w20, w1
    fmov s1, #4.0
    fdiv s0, s0, s1
    fmov s1, #1.0
    fmax s0, s0, s1
    fcvtzs w21, s0
    bl Lcreative
    orr w22, w0, #2                 ; 2: Unbreaking as armour has it
1:  mov w0, w20
    bl Lslot
    mov x23, x0
    cbz x0, 2f
    cbz w19, 11f
    ldr w0, [x23, #SK_ITEM]
    bl _item_rec
    ldr w9, [x0, #IT_FLAGS]
    tst w9, #IF_FIRERESIST
    b.ne 2f
11: ldr w24, [x23, #SK_ITEM]
    mov x0, x23
    mov w1, w21
    ADR x2, Lvst+S_RNG
    mov w3, w22
    bl _combat_durability
    cbz w0, 12f
    mov w0, w24
    bl _stat_broke
    bl Lbroke
12: bl Linvchanged
2:  add w20, w20, #1
    cmp w20, #40
    b.lo 1b
9:  LEAVE

; Lbroke(): the sound of a worn or held item that just broke
Lbroke:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lfloat
    LITS s1, F_0_4
    fmul s1, s0, s1
    LITS s0, F_0_8
    fadd s1, s0, s1
    mov w0, #SN_ITEMBREAK
    ldp x29, x30, [sp], #16
    b Lsay

; _vit_exhaust(VT*, s0 amount): not in creative, not as a spectator. hw/food.rs add_exhaustion
FN _vit_exhaust
    ADR x9, Lvst
    ldr x9, [x9, #S_PL]
    cbz x9, 1f
    ldr w9, [x9, #PL_MODE]
    tbnz w9, #0, 2f                 ; nor for a spectator
Ladd_exh:                           ; in every mode: what healing costs. FoodData.addExhaustion
1:  ldr s1, [x0, #VT_EXH]
    fadd s0, s1, s0
    LITS s1, F_40
    fmin s0, s0, s1
    str s0, [x0, #VT_EXH]
2:  ret

; Lactual(VT*, w1 type, s0 damage): armour, resistance, enchantments, absorption, then health.
; hw/living_damage.rs actually_hurt, hw/damage_reduction.rs
Lactual:
    ENTER 0
    mov x19, x0
    mov w20, w1
    fmov s8, s0
    ADR x9, Ldt
    add x21, x9, x20, lsl #6
    ldr w22, [x21, #DT_FLAGS]
    tbnz w22, #B_NOARMOR, 1f
    ubfx w0, w22, #B_FIRE, #1
    mov w1, #36
    bl Lwear
    mov x0, x19
    mov w1, #AT_ARMOR
    bl _vit_attr
    fmov d9, d0
    mov x0, x19
    mov w1, #AT_TOUGH
    bl _vit_attr
    fcvt s2, d0
    fcvt s1, d9
    fmov s0, s8
    bl _vit_armor
    fmov s8, s0
1:  tbnz w22, #B_NOEFFECTS, 4f
    tbnz w22, #B_NORESIST, 2f
    mov x0, x19
    mov w1, #FX_RESIST
    bl Lamp
    b.mi 2f
    add w0, w0, #1
    mov w9, #5
    mul w0, w0, w9
    mov w9, #25
    sub w0, w9, w0
    fmov s10, s8
    scvtf s0, w0
    fmul s0, s8, s0
    fmov s1, #25.0
    fdiv s0, s0, s1
    movi d1, #0
    fmax s8, s0, s1
    fsub s0, s10, s8
    mov w0, #STC_DAMAGE_RESISTED
    bl _stat_tenths
2:  fcmp s8, #0.0
    b.hi 3f
    movi d8, #0
    b 4f
3:  tbnz w22, #B_NOENCH, 4f
    ldr w0, [x21, #DT_PROT]
    bl Lprotection
    fcmp s0, #0.0
    b.le 4f
    fmov s1, s0
    fmov s0, s8
    bl _vit_epf
    fmov s8, s0
4:  ldr s0, [x19, #VT_ABSORB]
    fsub s1, s8, s0
    movi d2, #0
    fmax s9, s1, s2                 ; what absorption lets through
    fsub s1, s8, s9
    fsub s0, s0, s1
    fmax s0, s0, s2
    str s0, [x19, #VT_ABSORB]
    fmov s0, s1
    mov w0, #STC_DAMAGE_ABSORBED
    bl _stat_tenths
    ; the combat history
    ADR x9, Lvst
    ldr x1, [x9, #S_BY]
    ldr x2, [x9, #S_BY+8]
    ldp x4, x5, [x9, #S_PL]
    ldr x3, [x9, #S_IV]
    ldr d0, [x9, #S_FALL]
    ldr d1, [x9, #S_LANDED]
    fmax d1, d0, d1
    mov w0, w20
    fmov s0, s9
    HOOK VH_HIT
    fcmp s9, #0.0
    b.eq 9f
    ldr s0, [x21, #DT_EXH]
    mov x0, x19
    bl _vit_exhaust
    ldr s0, [x19, #VT_HEALTH]
    fsub s0, s0, s9
    mov x0, x19
    bl Lsethealth
    fmov s0, s9
    mov w0, #STC_DAMAGE_TAKEN
    bl _stat_tenths
9:  LEAVE

; _vit_knockback(VT*, d0 power, d1 xd, d2 zd): pushes the player away from (xd, zd), the vector from
; the player to the attacker. hw/living_motion.rs knockback
FN _vit_knockback
    ENTER 0
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    ADR x20, Lvst
    ldr x19, [x20, #S_PL]
    cbz x19, 9f
    mov w1, #AT_KBRES
    bl _vit_attr
    fmov d1, #1.0
    fsub d0, d1, d0
    fmul d8, d8, d0
    fcmp d8, #0.0
    b.le 9f
1:  fmul d0, d9, d9
    fmul d1, d10, d10
    fadd d0, d0, d1
    LITD d1, Lk1em5f
    fcmp d0, d1
    b.pl 2f
    ; straight on top of each other: some direction
    add x0, x20, #S_RNG
    bl _lr_double
    fmov d9, d0
    add x0, x20, #S_RNG
    bl _lr_double
    fsub d9, d9, d0
    LITD d1, Lk001
    fmul d9, d9, d1
    add x0, x20, #S_RNG
    bl _lr_double
    fmov d10, d0
    add x0, x20, #S_RNG
    bl _lr_double
    fsub d10, d10, d0
    LITD d1, Lk001
    fmul d10, d10, d1
    b 1b
2:  fsqrt d0, d0
    fdiv d9, d9, d0
    fdiv d10, d10, d0
    fmul d9, d9, d8
    fmul d10, d10, d8
    fmov d3, #2.0
    ldp d0, d1, [x19, #PL_VEL]
    ldr d2, [x19, #PL_VEL+16]
    fdiv d0, d0, d3
    fsub d0, d0, d9
    fdiv d2, d2, d3
    fsub d2, d2, d10
    ldr w9, [x19, #PL_FLAGS]
    tbz w9, #0, 3f                  ; PF_GROUND
    fdiv d1, d1, d3
    fadd d1, d1, d8
    LITD d3, Lkpt4
    fmin d1, d3, d1
3:  stp d0, d1, [x19, #PL_VEL]
    str d2, [x19, #PL_VEL+16]
9:  LEAVE

; Lblock(VT*, w1 type, s0 damage, x2 EN* attacker or 0, x3 position or 0, w4 1 = shot or blown up)
;   -> s0 damage the raised shield takes. hw/living_hurt.rs apply_blocking, hw/blocking_item_damage.rs
Lblock:
    ENTER 0
    mov x19, x0
    mov x22, x2
    mov x23, x3
    mov w24, w4
    fmov s8, s0
    movi d9, #0
    ADR x20, Lvst
    ldr w9, [x20, #S_USEKIND]
    cmp w9, #UK_BLOCK
    b.ne 9f
    fcmp s8, #0.0
    b.le 9f
    ldr w9, [x20, #S_USEDUR]
    ldr w10, [x19, #VT_USETICKS]
    sub w9, w9, w10
    cmp w9, #5                      ; 0.25 s until it is up
    b.lt 9f
    ldr x0, [x20, #S_PL]
    cbz x0, 9f
    mov x2, x23
    bl _combat_block
    fmov s9, s0
    mov w25, w0
    cbz w1, 9f
    ldr w0, [x19, #VT_USEHAND]
    bl Lhandslot
    bl Lslot
    cbz x0, 1f
    ldr w27, [x0, #SK_ITEM]
    mov w0, w27
    bl _stat_used
1:  fcmp s9, #0.0
    b.le 9f
    ; the shield wears
    cbz w25, 2f
    ldr w0, [x19, #VT_USEHAND]
    bl Lhandslot
    bl Lslot
    cbz x0, 2f
    mov x21, x0
    bl Lcreative
    mov w3, w0
    mov x0, x21
    mov w1, w25
    add x2, x20, #S_RNG
    bl _combat_durability
    mov w26, w0
    bl Linvchanged
    cbz w26, 2f
    mov w0, w27
    bl _stat_broke
    bl Lbroke
    bl Lendinuse
2:  ; the attacker's own blow: pushes, and an axe disables the shield
    cbz x22, 9f
    cbnz w24, 9f
    mov x0, x19
    mov x1, x22
    bl _ill_blocked                 ; a ravager is stunned, or throws the player off
    cbnz w0, 9f
    fcmp s9, s8
    b.pl 3f
    ldr x9, [x20, #S_PL]
    ldr d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    ldr d3, [x22, #EN_POS]
    ldr d4, [x22, #EN_POS+16]
    fsub d1, d1, d3
    fsub d2, d2, d4
    fmov d0, #0.5
    mov x0, x19
    bl _vit_knockback
3:  mov x0, x22
    bl _warden_disables             ; a warden's blow does as an axe
    cbnz w0, 4f
    ldr w9, [x22, #EN_EQUIP+SK_COUNT]
    cmp w9, #0
    b.le 9f
    ADR x9, Lmisc
    ldr w0, [x9, #M_AXES]
    ldr w1, [x22, #EN_EQUIP+SK_ITEM]
    bl _tag_has
    cbz w0, 9f
4:  mov w9, #100                    ; an axe's 5 s times the shield's cooldown scale of 1
    str w9, [x20, #S_SHIELDCD]
    bl Lendinuse
    bl Lfloat
    LITS s1, F_0_4
    fmul s1, s0, s1
    LITS s0, F_0_8
    fadd s1, s0, s1
    mov w0, #SN_SHIELDBREAK
    bl Lsay
9:  fmov s0, s9
    LEAVE

; Lendinuse(): nothing is in use any more. Clobbers x9.
Lendinuse:
    ADR x9, Lvst
    stp wzr, wzr, [x9, #S_USEITEM]
    str wzr, [x9, #S_USEDUR]
    ret

.zerofill __DATA,__common,_vit_died_fn,8,3     ; fn(w0 entity type of the killer or -1) or 0: the player dies
.globl _vit_died_fn
; _vit_hurt(VT*, w1 damage type id, s0 amount, x2 EN *attacker, 1 or 0) -> 1 if the hit counted
FN _vit_hurt
    mov x3, #0
    b _vit_hurt_from
; _vit_hurt_from(VT*, w1 type, s0 amount, x2 EN *attacker, 1 or 0, x3 const double position[3]):
; the same for a projectile or explosion at that position; NULL = the attacker's own blow.
FN _vit_hurt_from
    mov x4, #0
    b _vit_hurt_by
; _vit_hurt_by(VT*, w1 type, s0 amount, x2 EN *attacker, 1 or 0, x3 position or NULL, x4 EN *direct or 0): the same,
; and what dealt it, the arrow or the crystal: the death message names it when nobody caused the hit.
; Order of hw/player_hurt.rs player_hurt_server and hw/living_hurt.rs hurt_server.
FN _vit_hurt_by
    ENTER 32
    stp x2, x4, [sp, #16]
    mov x19, x0
    mov w20, w1
    fmov s8, s0
    cmp x2, #1
    csel x22, x2, xzr, hi
    mov x23, x3
    cmp x3, #0
    cset w24, ne
    cbnz x3, 1f
    cbz x22, 1f
    add x23, x22, #EN_POS
1:  ADR x28, Lvst
    ADR x9, Lmisc
    ldr w9, [x9, #M_NDT]
    cmp w20, w9
    b.hs Lno
    ADR x9, Ldt
    add x21, x9, x20, lsl #6
    ldr w26, [x21, #DT_FLAGS]
    ; immune by a game rule
    ldr w9, [x28, #S_RULES]
    mov w10, #VR_NOFALL
    tst w26, #DF_FALL
    csel w11, w10, wzr, ne
    mov w10, #VR_NODROWN
    tst w26, #DF_DROWN
    csel w10, w10, wzr, ne
    orr w11, w11, w10
    mov w10, #VR_NOFIRE
    tst w26, #DF_FIRE
    csel w10, w10, wzr, ne
    orr w11, w11, w10
    mov w10, #VR_NOFREEZE
    tst w26, #DF_FREEZE
    csel w10, w10, wzr, ne
    orr w11, w11, w10
    tst w9, w11
    b.ne Lno
    tbnz w26, #B_NOINVUL, 2f
    bl Lcreative
    cbnz w0, Lno
2:  ldr s0, [x19, #VT_HEALTH]
    fcmp s0, #0.0
    b.le Lno
    ; difficulty
    ldrb w9, [x21, #DT_SCALE]
    cbz w9, 5f
    cmp w9, #2
    b.eq 3f
    cbz x22, 5f
    ldr s0, [x22, #EN_MAXHP]        ; living, and not a player
    fcmp s0, #0.0
    b.le 5f
    ADR x9, Lmisc
    ldr w9, [x9, #M_PLAYERTYPE]
    ldr w10, [x22, #EN_TYPE]
    cmp w9, w10
    b.eq 5f
3:  bl Ldifficulty
    cbnz w0, 31f
    movi d8, #0
31: cmp w0, #1
    b.ne 32f
    fmov s1, #2.0
    fdiv s0, s8, s1
    fmov s1, #1.0
    fadd s0, s0, s1
    fmin s8, s0, s8
32: cmp w0, #3
    b.ne 5f
    fmov s1, #3.0
    fmul s0, s8, s1
    fmov s1, #2.0
    fdiv s8, s0, s1
5:  fcmp s8, #0.0
    b.eq Lno
    tbz w26, #B_FIRE, 6f
    mov x0, x19
    mov w1, #FX_FIRERES
    bl Lamp
    b.pl Lno
6:  fcmp s8, #0.0
    movi d0, #0
    fcsel s8, s0, s8, mi
    ; shield
    mov x0, x19
    mov w1, w20
    fmov s0, s8
    mov x2, x22
    mov x3, x23
    mov w4, w24
    bl Lblock
    fmov s10, s0
    fsub s8, s8, s0
    ; helmet
    tbz w26, #B_HELMET, 7f
    mov w0, #39
    bl Lslot
    cbz x0, 7f
    fmov s0, s8
    ubfx w0, w26, #B_FIRE, #1
    mov w1, #39
    bl Lwear
    LITS s0, F_0_75
    fmul s8, s8, s0
7:  fabs s0, s8
    LITS s1, F_MAX
    fcmp s0, s1
    b.le 71f
    fmov s8, s1                     ; infinite or NaN
71: ; within half a second only the difference to the last hit counts
    mov w25, #1
    fmov s0, s8
    ldr w9, [x19, #VT_INVUL]
    cmp w9, #10
    b.le 8f
    tbnz w26, #B_NOCOOLDOWN, 8f
    mov w25, #0
    ldr s1, [x19, #VT_LASTHURT]
    fcmp s8, s1
    b.ls Lno
    fsub s0, s8, s1
    b 81f
8:  mov w9, #20
    str w9, [x19, #VT_INVUL]
81: str s8, [x19, #VT_LASTHURT]
    str w20, [x19, #VT_CAUSE]
    ldp x9, x10, [sp, #16]
    str x9, [x28, #S_BY]
    str x10, [x28, #S_BY+8]
    mov x0, x19
    mov w1, w20
    bl Lactual
    cbz w25, Lafter
    mov w9, #10
    str w9, [x19, #VT_HURTTIME]
    fcmp s10, #0.0
    b.le 82f
    ; blocked: the sound, with the level's random
    ldr x0, [x28, #S_LVL]
    cbz x0, 82f
    add x0, x0, #LVL_RNG
    bl _lr_float
    LITS s1, F_0_4
    fmul s1, s0, s1
    LITS s0, F_0_8
    fadd s1, s0, s1
    fmov s0, #1.0
    mov w0, #SN_BLOCK
    bl Lsay
    fcmp s8, #0.0
    b.ls Lafter                     ; nothing came through: no push
82: tbnz w26, #B_NOKNOCK, Lafter
    cbz x23, Lafter
    ldr x9, [x28, #S_PL]
    cbz x9, Lafter
    ldr d1, [x23]
    ldr d3, [x9, #PL_POS]
    fsub d1, d1, d3
    ldr d2, [x23, #16]
    ldr d3, [x9, #PL_POS+16]
    fsub d2, d2, d3
    fcmp s10, #0.0
    b.gt 83f
    ; indicateDamage: the view tilts away from it
    stp d1, d2, [sp]
    fmov d0, d2
    bl _atan2
    LITD d3, Lk180pi
    fmul d0, d0, d3
    fcvt s0, d0
    ldr x9, [x28, #S_PL]
    ldr s1, [x9, #PL_YAW]
    fsub s0, s0, s1
    str s0, [x19, #VT_HURTDIR]
    ldp d1, d2, [sp]
83: LITD d0, Lkpt4f
    mov x0, x19
    bl _vit_knockback
Lafter:
    ldr s0, [x19, #VT_HEALTH]
    fcmp s0, #0.0
    b.gt 1f
    tbnz w26, #B_NOINVUL, 10f
    mov x0, x19
    bl Ltotem
    cbnz w0, 2f
10: cbz w25, 11f
    mov w0, #SN_DEATH
    bl Lhurtsound
11: add x9, x28, #S_BY
    ldp x1, x3, [x9]
    cmp x1, #1
    b.ls 91f
    cmp x3, #0
    csel x3, x1, x3, eq
    mov w0, #TR_ENTITY_KILLED_PLAYER
    mov w2, w20
    bl _adv_killed
91: ADR x9, _vit_died_fn
    ldr x9, [x9]
    cbz x9, 12f
    mov w0, #-1
    ldr x10, [x28, #S_BY]
    cmp x10, #1
    b.ls 13f
    ldr w0, [x10, #EN_TYPE]
13: blr x9
12: mov x0, x19
    bl Ldie
    b 2f
1:  cbz w25, 2f
    ldrb w9, [x21, #DT_FX]
    add w0, w9, #SN_HURT
    bl Lhurtsound
2:  mov x0, x19
    bl Lmirror
    fmov s0, s10
    mov w0, #STC_DAMAGE_BLOCKED_BY_SHIELD
    bl _stat_tenths
    add x9, x28, #S_BY
    ldp x9, x1, [x9]
    cmp x1, #0
    csel x1, x9, x1, eq             ; its own blow
    fcmp s10, #0.0
    cset w2, gt
    fadd s0, s8, s10
    mov w0, w20
    bl _adv_hurt_me
    ; a fully blocked hit does not count
    fcmp s10, #0.0
    b.le 3f
    fcmp s8, #0.0
    b.ls Lno
3:  mov w0, #1
    LEAVE
Lno:
    mov w0, #0
    LEAVE

; Ldifficulty() -> w0 0 peaceful .. 3 hard. Clobbers x9.
Ldifficulty:
    ADR x9, Lvst
    ldr x9, [x9, #S_LVL]
    mov w0, #2
    cbz x9, 1f
    ldr w0, [x9, #LVL_DIFFICULTY]
1:  ret

; Lhurtsound(w0 SN_*): volume 1, pitch (nextFloat - nextFloat) * 0.2 + 1
Lhurtsound:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov w19, w0
    fmov s0, #1.0
    LITS s1, F_0_2
    bl Ltriangle
    fmov s1, s0
    fmov s0, #1.0
    mov w0, w19
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    b Lsay

; Ltotem(VT*) -> 1 if a totem of undying in either hand saved the player: health 1, effects gone,
; Regeneration II 900, Absorption II 100, Fire Resistance 800. horizon-items/src/items.rs
Ltotem:
    ENTER 16
    mov x19, x0
    mov w20, #0
1:  mov w0, w20
    bl Lhandslot
    bl Lslot
    cbz x0, 2f
    ADR x9, Litems
    ldr w9, [x9, #I_TOTEM]
    ldr w10, [x0, #SK_ITEM]
    cmp w9, w10
    b.eq 3f
2:  add w20, w20, #1
    cmp w20, #2
    b.lo 1b
    mov w0, #0
    LEAVE
3:  mov x21, x0
    bl _ov_totem                    ; its picture and particles
    ldr w0, [x21, #SK_ITEM]
    bl _stat_used
    mov w0, #TR_USED_TOTEM
    mov x1, x21
    bl _adv_item
    mov x0, x21
    mov w1, #1
    mov w2, #0
    bl _item_consume
    bl Linvchanged
    fmov s0, #1.0
    str s0, [x19, #VT_HEALTH]
    mov x0, x19
    bl _vit_effects_clear
    mov w1, #FX_REGEN
    mov w2, #1
    mov w3, #900
    bl Lgive
    mov w1, #FX_ABSORB
    mov w2, #1
    mov w3, #100
    bl Lgive
    mov w1, #FX_FIRERES
    mov w2, #0
    mov w3, #800
    bl Lgive
    mov w0, #SN_TOTEM
    fmov s0, #1.0
    fmov s1, #1.0
    bl Lsay
    mov w0, #1
    LEAVE

; Lgive(x19 VT*, w1 FX_*, w2 amplifier, w3 ticks): a plain effect with particles and icon
Lgive:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ADR x9, Lfx
    ldr w9, [x9, w1, uxtw #2]
    mov w10, #6
    stp w9, w2, [sp, #16]
    stp w3, w10, [sp, #24]
    mov x0, x19
    add x1, sp, #16
    bl _vit_effect_add
    ldp x29, x30, [sp], #32
    ret

; Ldie(VT*): the effects end and, unless the game rule keeps it, everything carried drops from just
; below the eyes. hw/living_hurt.rs die, hc's inventory drop_all
Ldie:
    ENTER 64
    mov x19, x0
    ADR x20, Lvst
    str wzr, [x19, #VT_HEALTH]
    str wzr, [x19, #VT_DEATHTIME]
    bl Lendinuse
    mov x0, x19
    bl _vit_effects_clear
    ldp x9, x10, [x20, #S_PL]       ; setLastDeathLocation: the recovery compass points there
    cbz x9, 1f
    cbz x10, 1f
    ldr w11, [x10, #LVL_DIM]
    ADR x12, _vit_lastdeath
    add w11, w11, #1
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    fcvtms w13, d0
    fcvtms w14, d1
    fcvtms w15, d2
    stp w11, w13, [x12]
    stp w14, w15, [x12, #8]
1:  ldr w9, [x20, #S_RULES]
    tbnz w9, #0, 9f                 ; VR_KEEPINV
    ldr x21, [x20, #S_IV]
    ldr x22, [x20, #S_PL]
    cbz x21, 9f
    cbz x22, 9f
    mov w23, #0
1:  mov w0, w23
    bl Lslot
    mov x24, x0
    cbz x0, 4f
    CSTR x1, "minecraft:vanishing_curse"
    bl _item_ench_level
    cmp w0, #0
    b.gt 3f
    bl Lfloat
    LITS s1, F_0_5
    fmul s8, s0, s1
    bl Lfloat
    LITS s1, 0x40c90fdb             ; 2 pi
    fmul s9, s0, s1
    fcvt d0, s9
    bl _jm_sin
    fneg s0, s0
    fmul s0, s0, s8
    fcvt d0, s0
    str d0, [sp, #24]
    LITD d0, Lk02
    str d0, [sp, #32]
    fcvt d0, s9
    bl _jm_cos
    fmul s0, s0, s8
    fcvt d0, s0
    str d0, [sp, #40]
    ldp d0, d1, [x22, #PL_POS]
    ldr d2, [x22, #PL_POS+16]
    ldr s3, [x22, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    LITD d3, Lkeye03
    fsub d1, d1, d3
    stp d0, d1, [sp]
    str d2, [sp, #16]
    ldp x9, x0, [x20, #S_DROPFN]
    cbz x9, 2f
    mov x1, x24
    mov x2, sp
    blr x9
    b 3f
2:  ldr x0, [x20, #S_LVL]
    cbz x0, 3f
    mov x1, x24
    bl _ent_drop
    cbz x0, 3f
    ldp d0, d1, [sp, #24]
    ldr d2, [sp, #40]
    stp d0, d1, [x0, #EN_VEL]
    str d2, [x0, #EN_VEL+16]
    mov w9, #40
    str w9, [x0, #EN_PICKUP]
3:  mov x0, x24
    bl _item_clear
4:  add w23, w23, #1
    cmp w23, #IV_N
    b.lo 1b
    bl Linvchanged
9:  mov x0, x19
    bl Lmirror
    LEAVE

; _vit_respawn(VT*, PL*) -> 1 if VT_SPAWN holds a respawn point of their own. A new life; the caller puts
; the player there or at the world spawn. Experience is gone unless the game rule keeps it.
FN _vit_respawn
    ENTER 16
    mov x19, x0
    mov x20, x1
    ldp w21, w22, [x19, #VT_XPLEVEL]
    ldr w23, [x19, #VT_XPTOTAL]
    ldr w24, [x19, #VT_SCORE]
    bl Lnewlife
    ADR x9, Lvst
    ldr w10, [x9, #S_RULES]
    tbz w10, #0, 1f
    stp w21, w22, [x19, #VT_XPLEVEL]
    str w23, [x19, #VT_XPTOTAL]
    str w24, [x19, #VT_SCORE]
1:  cbz x20, 2f
    ldr w9, [x19, #VT_HEALTH]
    str w9, [x20, #PL_HEALTH]
    str wzr, [x20, #PL_FALL]
    stp xzr, xzr, [x20, #PL_VEL]
    str xzr, [x20, #PL_VEL+16]
2:  ldr w0, [x19, #VT_SPAWN+12]
    cmp w0, #0
    cset w0, ne
    LEAVE

; ---------------------------------------------------------------- experience: hc/experience.rs

; _vit_xp_need(w0 level) -> points from this level to the next. Leaf.
FN _vit_xp_need
    cmp w0, #30
    b.ge 1f
    cmp w0, #15
    b.ge 2f
    lsl w0, w0, #1
    add w0, w0, #7
    ret
1:  sub w0, w0, #30
    add w0, w0, w0, lsl #3
    add w0, w0, #112
    ret
2:  sub w0, w0, #15
    add w0, w0, w0, lsl #2
    add w0, w0, #37
    ret

; _vit_xp_reward(const VT*) -> points the player leaves behind when dying: 7 per level, at most 100
FN _vit_xp_reward
    ldr w0, [x0, #VT_XPLEVEL]
    mov w9, #7
    smull x0, w0, w9
    cmp x0, #0
    csel x0, x0, xzr, gt
    mov x9, #100
    cmp x0, x9
    csel x0, x0, x9, lt
    ret

; _vit_xp_add(VT*, w1 points): negative takes away
FN _vit_xp_add
    ENTER 0
    mov x19, x0
    ldr w9, [x19, #VT_SCORE]
    add w9, w9, w1
    str w9, [x19, #VT_SCORE]
    ldr w20, [x19, #VT_XPLEVEL]
    scvtf s8, w1
    mov w0, w20
    bl _vit_xp_need
    scvtf s0, w0
    fdiv s0, s8, s0
    ldr s1, [x19, #VT_XPPROG]
    fadd s8, s1, s0
    ldr w9, [x19, #VT_XPTOTAL]
    adds w9, w9, w1
    b.vc 1f
    MOV32 w9, 0x7fffffff            ; saturated, then never below 0
    cmp w1, #0
    csel w9, w9, wzr, ge
1:  cmp w9, #0
    csel w9, w9, wzr, gt
    str w9, [x19, #VT_XPTOTAL]
2:  fcmp s8, #0.0
    b.pl 4f
    mov w0, w20
    bl _vit_xp_need
    scvtf s0, w0
    fmul s9, s8, s0
    str s8, [x19, #VT_XPPROG]
    mov w21, w20
    mov x0, x19
    mov w1, #-1
    str w20, [x19, #VT_XPLEVEL]
    bl _vit_xp_levels
    ldr w20, [x19, #VT_XPLEVEL]
    movi d8, #0
    cmp w21, #0
    b.le 2b
    mov w0, w20
    bl _vit_xp_need
    scvtf s0, w0
    fdiv s0, s9, s0
    fmov s1, #1.0
    fadd s8, s1, s0
    b 2b
4:  fmov s0, #1.0
    fcmp s8, s0
    b.lt 5f
    b.vs 5f
    fsub s9, s8, s0
    mov w0, w20
    bl _vit_xp_need
    scvtf s0, w0
    fmul s9, s9, s0
    mov x0, x19
    mov w1, #1
    str w20, [x19, #VT_XPLEVEL]
    bl _vit_xp_levels
    ldr w20, [x19, #VT_XPLEVEL]
    mov w0, w20
    bl _vit_xp_need
    scvtf s0, w0
    fdiv s8, s9, s0
    b 4b
5:  str s8, [x19, #VT_XPPROG]
    LEAVE

; _vit_xp_levels(VT*, w1 levels): enchanting takes them with a negative number. Below 0 everything is
; gone. Every fifth level sounds, at most once in 100 ticks.
FN _vit_xp_levels
    ldr w9, [x0, #VT_XPLEVEL]
    adds w10, w9, w1
    b.vc 1f
    MOV32 w11, 0x7fffffff
    eor w10, w11, w1, asr #31
1:  tbz w10, #31, 2f
    stp wzr, wzr, [x0, #VT_XPLEVEL]
    str wzr, [x0, #VT_XPTOTAL]
    ret
2:  str w10, [x0, #VT_XPLEVEL]
    cmp w1, #0
    b.le 3f
    mov w11, #5
    udiv w12, w10, w11
    msub w12, w12, w11, w10
    cbnz w12, 3f
    ADR x9, Lvst
    ldr w11, [x9, #S_TICK]
    scvtf s0, w11
    LITS s1, F_100
    fsub s0, s0, s1
    ldr w12, [x9, #S_LASTLVL]
    scvtf s1, w12
    fcmp s1, s0
    b.pl 3f
    str w11, [x9, #S_LASTLVL]
    fmov s0, #1.0
    cmp w10, #30
    b.gt 4f
    scvtf s0, w10
    fmov s1, #30.0
    fdiv s0, s0, s1
4:  LITS s1, F_0_75
    fmul s0, s0, s1
    fmov s1, #1.0
    mov w0, #SN_LEVELUP
    b Lsay
3:  ret

; ---------------------------------------------------------------- food: hw/food.rs

; Lfeed(VT*, w1 nutrition, s0 saturation): FoodData.add
Lfeed:
    ldr w9, [x0, #VT_FOOD]
    add w9, w9, w1
    cmp w9, #0
    csel w9, w9, wzr, gt
    mov w10, #20
    cmp w9, w10
    csel w9, w9, w10, lt
    str w9, [x0, #VT_FOOD]
    ldr s1, [x0, #VT_SAT]
    fadd s0, s1, s0
    movi d1, #0
    fmax s0, s0, s1
    scvtf s1, w9
    fmin s0, s0, s1
    str s0, [x0, #VT_SAT]
    ret

; _vit_food_tick(VT*): FoodData.tick. Exhaustion takes saturation, then food; a fed player heals, a
; starving one is hurt down to 10 health on easy, 1 on normal and 0 on hard.
FN _vit_food_tick
    ENTER 0
    mov x19, x0
    bl Ldifficulty
    mov w20, w0
    ldr s0, [x19, #VT_EXH]
    fmov s1, #4.0
    fcmp s0, s1
    b.le 2f
    fsub s0, s0, s1
    str s0, [x19, #VT_EXH]
    ldr s0, [x19, #VT_SAT]
    fcmp s0, #0.0
    b.le 1f
    fmov s1, #1.0
    fsub s0, s0, s1
    movi d1, #0
    fmax s0, s0, s1
    str s0, [x19, #VT_SAT]
    b 2f
1:  cbz w20, 2f
    ldr w9, [x19, #VT_FOOD]
    subs w9, w9, #1
    csel w9, w9, wzr, gt
    str w9, [x19, #VT_FOOD]
2:  ldr w21, [x19, #VT_FOOD]
    ; may heal: hurt, alive, and the game rule allows it
    ADR x9, Lvst
    ldr w9, [x9, #S_RULES]
    tst w9, #VR_NOREGEN
    b.ne 5f
    mov x0, x19
    mov w1, #AT_MAXHEALTH
    bl _vit_attr
    fcvt s1, d0
    ldr s0, [x19, #VT_HEALTH]
    fcmp s0, #0.0
    b.le 5f
    fcmp s0, s1
    b.pl 5f
    ldr s8, [x19, #VT_SAT]
    fcmp s8, #0.0
    b.le 3f
    cmp w21, #20
    b.lt 3f
    ; full and saturated: every half second
    ldr w9, [x19, #VT_FOODTIMER]
    add w9, w9, #1
    str w9, [x19, #VT_FOODTIMER]
    cmp w9, #10
    b.lt 9f
    fmov s0, #6.0
    fmin s8, s8, s0
    fdiv s0, s8, s0
    mov x0, x19
    bl _vit_heal
    fmov s0, s8
    b 4f
3:  cmp w21, #18
    b.lt 5f
    ldr w9, [x19, #VT_FOODTIMER]
    add w9, w9, #1
    str w9, [x19, #VT_FOODTIMER]
    cmp w9, #80
    b.lt 9f
    fmov s0, #1.0
    mov x0, x19
    bl _vit_heal
    fmov s0, #6.0
4:  mov x0, x19
    bl Ladd_exh
    b 8f
5:  cmp w21, #0
    b.gt 8f
    ldr w9, [x19, #VT_FOODTIMER]
    add w9, w9, #1
    str w9, [x19, #VT_FOODTIMER]
    cmp w9, #80
    b.lt 9f
    ldr s0, [x19, #VT_HEALTH]
    fmov s1, #10.0
    fcmp s0, s1
    b.gt 6f
    cmp w20, #3
    b.eq 6f
    fmov s1, #1.0
    fcmp s0, s1
    b.le 8f
    cmp w20, #2
    b.ne 8f
6:  mov x0, x19
    DMG w1, D_STARVE
    fmov s0, #1.0
    mov x2, #0
    bl _vit_hurt
8:  str wzr, [x19, #VT_FOODTIMER]
9:  LEAVE

; Lfd(const SK*) -> FD* or NULL. Also none for what has food and nothing to consume it by: a bucket with a fish in it
; (Item.use asks for the component consumable only)
Lfd:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr w0, [x0, #SK_ITEM]
    bl _item_rec
    cbz x0, 1f
    ldrh w9, [x0, #IT_FOOD]
    mov x0, #0
    cbz w9, 1f
    str x9, [sp, #16]
    mov w0, #SEC_FOODS
    mov x1, #0
    bl _pack_sec
    cbz x0, 1f
    ldr x9, [sp, #16]
    add x0, x0, x9, lsl #5
    ldr w9, [x0, #FD_TICKS]
    ldr w10, [x0, #FDX_SOUND]
    orr w9, w9, w10
    cmp w9, #0
    csel x0, x0, xzr, ne
1:  ldp x29, x30, [sp], #32
    ret

; Lmunch(x0 FD*): the sound of a bite or a gulp. hw/consumable.rs emit
Lmunch:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    ldr w19, [x0, #FDX_SOUND]
    cbz w19, 9f
    ldrb w9, [x0, #24]              ; animation, 2 = drink
    cmp w9, #2
    b.ne 1f
    bl Lfloat
    LITS s2, F_0_9
    fmov s1, #1.0
    fsub s1, s1, s2
    fmul s0, s0, s1
    fadd s1, s2, s0
    fmov s0, #0.5
    b 2f
1:  ADR x0, Lvst+S_RNG
    bl _lr_bool
    mov w20, w0
    fmov s0, #1.0
    LITS s1, F_0_2
    bl Ltriangle
    fmov s1, s0
    fmov s0, #1.0
    fmov s2, #0.5
    cmp w20, #0
    fcsel s0, s2, s0, ne
2:  sub w1, w19, #1
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    b Lsayid
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _vit_eat(VT*, const SK*) -> item id left over (bowl, bottle) or 0. What finishing the item does: the
; sounds, food, and its effects. Leaves the stack alone. hw/consumable.rs on_consume
FN _vit_eat
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov x0, x1
    bl Lfd
    mov x21, x0
    cbz x0, 9f
    bl Lmunch
    ldrb w9, [x21, #FDX_FOOD]
    cbz w9, 1f
    fmov s0, #1.0
    LITS s1, F_0_4
    bl Ltriangle
    fmov s1, s0
    fmov s0, #1.0
    ldr w1, [x21, #FDX_SOUND]
    sub w1, w1, #1
    bl Lsayid
    mov x0, x19
    ldr w1, [x21, #FD_NUTRITION]
    ldr s0, [x21, #FD_SATURATION]
    bl Lfeed
    bl Lfloat
    LITS s2, F_0_9
    fmov s1, #1.0
    fsub s1, s1, s2
    fmul s0, s0, s1
    fadd s1, s0, s2
    fmov s0, #0.5
    mov w0, #SN_BURP
    bl Lsay
1:  ldr w1, [x21, #FD_EFFECTS]
    cbz w1, 2f
    mov x0, x19
    bl Lconsumefx
2:  mov x0, x19
    mov x1, x20
    fmov d0, #1.0
    bl _vit_potion
    mov x0, x19
    mov x1, x20
    bl _rdr_drink                   ; an ominous bottle
    ldr w0, [x21, #FDX_REMAIN]
    LEAVE
9:  mov w0, #0
    LEAVE

; Lwords() -> x0 the pack's word table, w1 how many
Lwords:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov w0, #SEC_RECDATA
    add x1, sp, #16
    bl _pack_sec
    ldr x1, [sp, #16]
    lsr x1, x1, #2
    ldp x29, x30, [sp], #32
    ret

; Lgivelist(x19 VT*, x1 word list {n, n * {effect, duration, amplifier, flags}}, d0 scale of instant ones)
Lgivelist:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x20, x21, [sp, #16]
    str d8, [sp, #32]
    fmov d8, d0
    ldr w21, [x1], #4
    mov x20, x1
1:  cbz w21, 9f
    sub w21, w21, #1
    ldp w1, w9, [x20], #8           ; effect, duration
    ldp w2, w10, [x20], #8          ; amplifier, flags
    stp w1, w2, [sp, #48]
    stp w9, w10, [sp, #56]
    ADR x11, Lfxloc
    cmp w1, #256
    b.hs 1b
    ldrb w11, [x11, w1, uxtw]
    cmp w11, #(FX_HEAL+1)
    ccmp w11, #(FX_HARM+1), #4, ne
    ccmp w11, #(FX_SATUR+1), #4, ne
    mov x0, x19
    b.ne 2f
    fmov d0, d8
    bl _vit_effect_instant
    b 1b
2:  add x1, sp, #48
    bl _vit_effect_add
    b 1b
9:  ldr d8, [sp, #32]
    ldp x20, x21, [sp, #16]
    ldp x29, x30, [sp], #64
    ret

; Lconsumefx(VT*, w1 word index): the consume effects of an item. hw/consume_effect.rs. The random
; teleport of chorus fruit is left to the caller, see _vit_teleport.
Lconsumefx:
    ENTER 0
    mov x19, x0
    mov w20, w1
    bl Lwords
    add x20, x0, w20, uxtw #2
    ldr w21, [x20], #4
1:  cbz w21, 9f
    sub w21, w21, #1
    ldp w22, w23, [x20], #8         ; kind, payload words
    mov x24, x20
    add x20, x20, w23, uxtw #2
    cmp w22, #1
    b.eq 2f
    cmp w22, #2
    b.eq 3f
    cmp w22, #3
    b.eq 5f
    cmp w22, #4
    b.eq 6f
    cmp w22, #5
    b.ne 1b
    ldr w1, [x24]
    fmov s0, #1.0
    fmov s1, s0
    bl Lsayid
    b 1b
2:  bl Lfloat
    ldr s1, [x24], #4
    fcmp s0, s1
    b.pl 1b
    mov x1, x24
    fmov d0, #1.0
    bl Lgivelist
    b 1b
3:  ldr w25, [x24], #4
4:  cbz w25, 1b
    sub w25, w25, #1
    ldr w1, [x24], #4
    mov x0, x19
    bl _vit_effect_remove
    b 4b
5:  mov x0, x19
    bl _vit_effects_clear
    b 1b
6:  ldr s0, [x24]
    ADR x9, Ltele
    str s0, [x9]
    b 1b
9:  LEAVE
.zerofill __DATA,__bss,Ltele,4,2

; _vit_teleport() -> s0 diameter of the random teleport the last eaten item asks for, 0 = none; cleared
FN _vit_teleport
    ADR x9, Ltele
    ldr s0, [x9]
    str wzr, [x9]
    ret

; _vit_potion(VT*, const SK*, d0 scale) -> 1 if the stack has potion contents. Gives its effects; scale
; weakens the instant ones, as for a splash at a distance (1 when drunk). A splash also shortens the
; others, which the caller does itself. horizon-items potion contents
FN _vit_potion
    ENTER 240
    mov x19, x0
    fmov d8, d0
    mov x0, x1
    CSTR x1, "minecraft:potion_contents"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 8f
    mov w20, w0
    cmp w0, #8                      ; short form: only the name
    b.ne 1f
    ldp q0, q1, [sp]
    ldr q2, [sp, #32]
    stp q0, q1, [sp, #48]
    str q2, [sp, #80]
    b 2f
1:  add x0, sp, #48
    mov x1, sp
    CSTR x2, "potion"
    bl _nbtr_get
    cmp w0, #8
    b.ne 4f
2:  add x0, sp, #48
    add x1, sp, #128
    mov x2, #80
    bl _nbtr_str
    tbnz w0, #31, 4f
    CSTR x0, "minecraft:potion"
    add x1, sp, #128
    bl _reg_find
    tbnz w0, #31, 4f
    mov w21, w0
    bl Lwords
    cmp w1, #2
    b.lo 4f
    ldr w9, [x0, #4]                ; the potion table
    add x9, x0, w9, uxtw #2
    ldr w10, [x9], #4
    cmp w21, w10
    b.hs 4f
    ldr w9, [x9, w21, uxtw #2]
    add x1, x0, w9, uxtw #2
    fmov d0, d8
    bl Lgivelist
4:  cmp w20, #10
    b.ne 7f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "custom_effects"
    bl _nbtr_get
    cmp w0, #9
    b.ne 7f
    add x0, sp, #96
    add x1, sp, #48
    bl _nbtr_iter
5:  add x0, sp, #96
    add x1, sp, #48
    bl _nbtr_next
    cmp w0, #10
    b.ne 7f
    add x0, sp, #48
    add x1, sp, #208
    mov w2, #-1
    bl Lreadeffect
    cbz w0, 5b
    ldr w1, [sp, #208+EI_ID]
    ldr w2, [sp, #208+EI_AMP]
    ADR x11, Lfxloc
    ldrb w11, [x11, w1, uxtw]
    cmp w11, #(FX_HEAL+1)
    ccmp w11, #(FX_HARM+1), #4, ne
    ccmp w11, #(FX_SATUR+1), #4, ne
    mov x0, x19
    b.ne 6f
    fmov d0, d8
    bl _vit_effect_instant
    b 5b
6:  add x1, sp, #208
    bl _vit_effect_add
    b 5b
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; _vit_use_start(VT*, w1 hand 0 main, 1 off) -> 0 nothing to use there, 1 in use, 2 used up at once.
; Food needs room in the stomach. hw/consumable.rs start_consuming, hw/item_use_lifecycle.rs
FN _vit_use_start
    ENTER 0
    mov x19, x0
    mov w20, w1
    ADR x28, Lvst
    ldr s0, [x19, #VT_HEALTH]
    fcmp s0, #0.0
    b.le 8f
    mov w0, w1
    bl Lhandslot
    bl Lslot
    cbz x0, 8f
    mov x21, x0
    ldr w22, [x0, #SK_ITEM]
    ADR x9, Litems
    ldr w10, [x9, #I_SHIELD]
    cmp w22, w10
    b.ne 1f
    ldr w10, [x28, #S_SHIELDCD]
    cmp w10, #0
    b.gt 8f
    mov w23, #UK_BLOCK
    b 2f
1:  mov w23, #UK_DRAW
    ldr w10, [x9, #I_BOW]
    ldr w11, [x9, #I_CROSSBOW]
    ldr w12, [x9, #I_TRIDENT]
    cmp w22, w10
    ccmp w22, w11, #4, ne
    ccmp w22, w12, #4, ne
    b.eq 2f
    mov x0, x21
    bl _spear_of
    cbnz x0, 2f
    mov w0, w22                     ; a bundle: BundleItem.getUseDuration
    bl _bdl_is
    mov w24, #200
    cbnz w0, 5f
    ADR x9, Litems
    ldr w10, [x9, #I_SPYGLASS]
    cmp w22, w10
    b.ne 3f
    mov w0, w22                     ; SpyglassItem.use, fov.rs use_spyglass
    bl _stat_used
    mov w23, #UK_SCOPE
    mov w24, #1200
    b 5f
2:  MOV32 w24, 72000
    b 5f
3:  mov x0, x21
    bl Lfd
    cbz x0, 8f
    mov w23, #UK_EAT
    ldr w24, [x0, #FD_TICKS]
    ldr w9, [x0, #FD_ALWAYS]
    cbnz w9, 4f
    ldrb w9, [x0, #FDX_FOOD]
    cbz w9, 4f
    bl Lcreative
    cbnz w0, 4f
    ldr w9, [x19, #VT_FOOD]
    cmp w9, #20
    b.ge 8f
4:  cbnz w24, 5f
    str w20, [x19, #VT_USEHAND]
    mov x0, x19
    bl Lfinish
    mov w0, #2
    LEAVE
5:  stp w22, w23, [x28, #S_USEITEM]
    str w24, [x28, #S_USEDUR]
    str w24, [x19, #VT_USETICKS]
    str w20, [x19, #VT_USEHAND]
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; _vit_use_stop(VT*) -> ticks the item was in use, 0 if none was: the draw of a bow
FN _vit_use_stop
    ADR x9, Lvst
    ldr w10, [x9, #S_USEKIND]
    ldr w11, [x9, #S_USEDUR]
    ldr w12, [x0, #VT_USETICKS]
    sub w11, w11, w12
    cmp w10, #UK_NONE
    csel w11, wzr, w11, eq
    str wzr, [x0, #VT_USETICKS]
    mov w0, w11
    b Lendinuse

; _vit_using(const VT*) -> 0 nothing, 1 eating or drinking, 2 blocking (raised or about to), 3 drawing, 4 a spyglass
FN _vit_using
    ADR x9, Lvst
    ldr w0, [x9, #S_USEKIND]
    ret

; Lusetick(VT*): updateUsingItem. Changing the item in the hand stops it.
Lusetick:
    ENTER 0
    mov x19, x0
    ADR x28, Lvst
    ldr w20, [x28, #S_USEKIND]
    cbz w20, 9f
    ldr w0, [x19, #VT_USEHAND]
    bl Lhandslot
    bl Lslot
    cbz x0, 8f
    ldr w9, [x0, #SK_ITEM]
    ldr w10, [x28, #S_USEITEM]
    cmp w9, w10
    b.ne 8f
    mov x21, x0
    mov x1, x0
    mov w0, #TR_USING_ITEM
    bl _adv_item
    mov x0, x21
    ldr w21, [x19, #VT_USETICKS]
    cmp w20, #UK_EAT
    b.ne 1f
    bl Lfd
    cbz x0, 8f
    ; a bite every 4 ticks once 21.875 % are over
    ldr w9, [x28, #S_USEDUR]
    scvtf s0, w9
    LITS s1, 0x3e600000             ; 0.21875
    fmul s0, s0, s1
    fcvtzs w10, s0
    sub w9, w9, w21
    cmp w9, w10
    b.le 1f
    tst w21, #3
    b.ne 1f
    bl Lmunch
1:  sub w21, w21, #1
    str w21, [x19, #VT_USETICKS]
    cbnz w21, 9f
    cmp w20, #UK_EAT
    b.ne 8f
    mov x0, x19
    bl Lfinish
8:  bl Lendinuse
    str wzr, [x19, #VT_USETICKS]
9:  LEAVE

; Lfinish(VT*): the item in VT_USEHAND is eaten: effects, one less, and what is left over
Lfinish:
    ENTER 48
    mov x19, x0
    ldr w0, [x19, #VT_USEHAND]
    bl Lhandslot
    bl Lslot
    cbz x0, 9f
    mov x20, x0
    ldr w0, [x20, #SK_ITEM]
    bl _stat_used
    mov w0, #TR_CONSUME_ITEM
    mov x1, x20
    bl _adv_item
    mov x1, x20
    mov x0, x19
    bl _vit_eat
    mov w21, w0
    bl Lcreative
    cbnz w0, 9f
    mov x0, x20
    mov w1, #1
    mov w2, #0
    bl _item_consume
    bl Linvchanged
    cbz w21, 9f
    mov x0, x20
    bl _item_empty
    cbz w0, 1f
    mov x0, x20
    mov w1, w21
    mov w2, #1
    bl _item_set
    b 9f
1:  ; the stack is still there: the bottle goes into the pockets or on the ground
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x0, sp
    mov w1, w21
    mov w2, #1
    bl _item_set
    ADR x22, Lvst
    ldr x0, [x22, #S_IV]
    mov x1, sp
    bl _inv_add
    mov x0, sp
    bl _item_empty
    cbnz w0, 9f
    ldr x0, [x22, #S_LVL]
    ldr x9, [x22, #S_PL]
    cbz x0, 2f
    cbz x9, 2f
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    mov x1, sp
    bl _ent_drop
2:  mov x0, sp
    bl _item_clear
9:  LEAVE

; ---------------------------------------------------------------- falling: hw/fall_damage.rs, hw/living_landing.rs

; _vit_fall_calc(d0 distance, s1 multiplier, d2 safe distance) -> w0 damage. calculateFallDamage. Leaf.
FN _vit_fall_calc
    LITD d3, Lk1em6
    fadd d0, d0, d3
    fsub d0, d0, d2
    fcvt d1, s1
    fmul d0, d0, d1
    fcvtms w0, d0
    ret

; Lcausefall(VT*, d0 distance, s1 multiplier, w1 D_*, w2 state landed on) -> 1 if it hurt. The part of an
; impulse (wind charge) that only brought the player back down does not count.
Lcausefall:
    ENTER 0
    mov x19, x0
    fmov d8, d0
    fmov s9, s1
    mov w20, w1
    mov w21, w2
    ADR x28, Lvst
    bl Lcreative                    ; mayfly
    cbnz w0, 9f
    fmov d0, d8
    bl _stat_fall
    ldr w9, [x28, #S_IMPON]
    cbz w9, 1f
    ldr d0, [x28, #S_IMPY]
    ldr x9, [x28, #S_PL]
    cbz x9, 1f
    ldr d1, [x9, #PL_POS+8]
    fsub d0, d0, d1
    fmin d8, d8, d0
    fcmp d8, #0.0
    b.gt 0f
    str xzr, [x28, #S_IMPON]
    b 9f
0:  ldr w9, [x28, #S_GRACE]
    cbnz w9, 1f
    str xzr, [x28, #S_IMPON]
1:  mov x0, x19
    mov w1, #AT_SAFEFALL
    bl _vit_attr
    fmov d2, d0
    fmov d0, d8
    fmov s1, s9
    bl _vit_fall_calc
    mov w22, w0
    cmp w0, #0
    b.le 9f
    str xzr, [x28, #S_IMPON]
    cmp w22, #4
    mov w9, #SN_BIG
    mov w0, #SN_SMALL
    csel w0, w9, w0, gt
    fmov s0, #1.0
    fmov s1, #1.0
    bl Lsay
    mov w0, w21
    fmov s0, #0.5
    LITS s1, F_0_75
    bl Lfallsound
    ADR x9, Ldmg
    ldr w1, [x9, w20, uxtw #2]
    scvtf s0, w22
    mov x0, x19
    mov x2, #0
    bl _vit_hurt
    LEAVE
9:  mov w0, #0
    LEAVE

; Lfallsound(w0 state, s0 volume factor, s1 pitch factor): the fall sound of a block; none on air
Lfallsound:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp s0, s1, [sp, #16]
    cbz w0, 9f
    bl _st_rec
    cbz x0, 9f
    ldrh w0, [x0, #ST_BLOCK]
    bl Lblk
    ldrh w1, [x0, #BK_SNDFALL]
    ldp s2, s3, [x0, #BK_VOLUME]
    ldp s0, s1, [sp, #16]
    fmul s0, s2, s0
    fmul s1, s3, s1
    ldp x29, x30, [sp], #32
    b Lsayid
9:  ldp x29, x30, [sp], #32
    ret

; Lsoften(w20 state) -> d0 the share of a fall that a landing on it leaves: block_landing.rs fall_on, 1 less its fallDistanceReduction,
; which beds and shelf mushrooms have. The pack's mcasm/bounce: {u32 block, f32 restitution, f32 reduction}
Lsoften:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov w0, w20
    bl _st_rec
    str x0, [sp, #24]
    CSTR x0, "mcasm/bounce"
    add x1, sp, #16
    bl _json_file
    fmov s1, #1.0
    ldr x9, [sp, #24]
    cbz x9, 9f
    cbz x0, 9f
    ldrh w9, [x9, #ST_BLOCK]
    ldr x10, [sp, #16]
1:  subs x10, x10, #12
    b.lo 9f
    ldr w11, [x0]
    ldr s0, [x0, #8]
    add x0, x0, #12
    cmp w11, w9
    b.ne 1b
    fsub s1, s1, s0
9:  fcvt d0, s1
    ldp x29, x30, [sp], #32
    ret

; _vit_land(VT*, w1 state, w2 x, w3 y, w4 z, d0 fall distance): Block.fallOn of what the player landed
; on. Hay and honey soften, slime saves unless sneaking, a dripstone tip hurts double, farmland is
; trampled and turtle eggs break.
FN _vit_land
    ENTER 16
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    fmov d8, d0
    ADR x28, Lvst
    fmov s9, #1.0                   ; multiplier
    mov w24, #D_FALL
    cmp w1, #16, lsl #12
    b.hs 8f
    ADR x9, Lkind
    ldrb w25, [x9, w1, uxtw]
    and w25, w25, #K_MASK
    cmp w25, #K_HAY
    b.eq 1f
    cmp w25, #K_HONEY
    b.eq 2f
    cmp w25, #K_SLIME
    b.eq 3f
    cmp w25, #K_SNOW
    b.eq 4f
    cmp w25, #K_STALAG
    b.eq 5f
    cmp w25, #K_FARM
    b.eq 6f
    cmp w25, #K_EGG
    b.eq 7f
    cmp w25, #K_SHELF
    b.ne 8f
    ldp x9, x0, [x28, #S_PL]        ; block_landing.rs bounce_on: heard when the player bounces, at the block
    cbz x9, 8f
    cbz x0, 8f
    ldrb w9, [x9, #PL_GLIDEBITS]
    tbz w9, #3, 8f                  ; player.s GB_SHELF
    ADR x9, Lsnd
    ldr w1, [x9, #(4 * SN_SHELF)]
    tbnz w1, #31, 8f
    fmov d3, #0.5
    scvtf d0, w21
    scvtf d1, w22
    scvtf d2, w23
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    fmov s3, #1.0
    fmov s4, #1.0
    bl _lvl_sound
    b 8f
1:  LITS s9, F_0_2
    b 8f
2:  mov w0, #SN_HONEYSLIDE
    fmov s0, #1.0
    fmov s1, #1.0
    bl Lsay
    mov x0, x19
    fmov d0, d8
    LITS s1, F_0_2
    mov w1, #D_FALL
    mov w2, w20
    bl Lcausefall
    cbz w0, 9f
    mov w0, w20
    fmov s0, #0.5
    LITS s1, F_0_75
    bl Lfallsound
    b 9f
3:  ldr x9, [x28, #S_PL]
    cbz x9, 9f
    ldr w9, [x9, #PL_INPUT]
    tbnz w9, #5, 9f                 ; IN_SNEAK: no damage either, block_landing.rs Rule::Slime
    bl Lcreative
    cbnz w0, 9f
    fmov d0, d8                     ; a fall all the same
    bl _stat_fall
    b 9f
4:  fmov d0, #4.0
    fcmp d8, d0
    b.lt 9f
    fmov d0, #7.0
    fcmp d8, d0
    mov w9, #SN_BIG
    mov w0, #SN_SMALL
    csel w0, w0, w9, lt
    fmov s0, #1.0
    fmov s1, #1.0
    bl Lsay
    b 9f
5:  fmov d0, #2.5
    fadd d8, d8, d0
    fmov s9, #2.0
    mov w24, #D_STALAG
    b 8f
6:  ldr x0, [x28, #S_LVL]
    cbz x0, 8f
    add x0, x0, #LVL_RNG
    bl _lr_float
    fcvt d0, s0
    fmov d1, #0.5
    fsub d1, d8, d1
    fcmp d0, d1
    b.pl 8f
    ldr x0, [x28, #S_LVL]
    mov w1, w21
    mov w2, w22
    mov w3, w23
    ADR x9, Lmisc
    ldr w4, [x9, #M_DIRT]
    mov w5, #3
    bl _lvl_set
    b 8f
7:  mov w0, #3
    bl Leggs
8:  bl Lsoften
    fmul d0, d8, d0
    mov x0, x19
    fmov s1, s9
    mov w1, w24
    mov w2, w20
    bl Lcausefall
9:  LEAVE

; Leggs(w0 bound; w20 state, w21 x, w22 y, w23 z of a turtle egg, x28): one egg breaks with chance 1/bound
Leggs:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr x9, [x28, #S_LVL]
    cbz x9, 9f
    mov w1, w0
    add x0, x9, #LVL_RNG
    bl _lr_bound
    cbnz w0, 9f
    ldr x0, [x28, #S_LVL]
    add x0, x0, #LVL_RNG
    bl _lr_float
    LITS s1, F_0_2
    fmul s0, s0, s1
    LITS s1, F_0_9
    fadd s1, s1, s0
    LITS s0, 0x3f333333             ; 0.7
    mov w0, #SN_EGG
    bl Lsay
    mov w0, w20
    CSTR x1, "eggs"
    bl _st_get                      ; 0 = one egg
    mov w4, #0
    mov w5, #3
    cmp w0, #0
    b.le 1f
    add w0, w0, #'0'                ; one less, as text: index n means n + 1 eggs
    strb w0, [sp, #16]
    strb wzr, [sp, #17]
    mov w0, w20
    CSTR x1, "eggs"
    add x2, sp, #16
    bl _st_with
    mov w4, w0
    mov w5, #2
1:  ldr x0, [x28, #S_LVL]
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _lvl_set
    ldr x0, [x28, #S_LVL]
    mov w1, #2001
    mov w2, w21
    mov w3, w22
    mov w4, w23
    mov w5, w20
    bl _lvl_event
9:  ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- the tick

; Lburn(VT*) -> d0 burning time: 1 less 0.15 per level of Fire Protection worn, at least 0
Lburn:
    ENTER 0
    fmov d8, #1.0
    mov w20, #36
1:  mov w0, w20
    bl Lslot
    cbz x0, 2f
    ldr x9, [x0, #SK_COMP]
    cbz x9, 2f
    CSTR x1, "minecraft:fire_protection"
    bl _item_ench_level
    cmp w0, #0
    b.le 2f
    ADR x9, Lfireprot
    ldp s0, s1, [x9]
    sub w0, w0, #1
    scvtf s2, w0
    fmul s1, s1, s2
    fadd s0, s0, s1
    fcvt d0, s0
    fadd d8, d8, d0
2:  add w20, w20, #1
    cmp w20, #40
    b.lo 1b
    movi d0, #0
    fmaxnm d0, d8, d0
    ADR x9, Lvst
    str d0, [x9, #S_BURN]
    LEAVE

; _vit_ignite(VT*, w1 ticks): sets the player on fire for that long, less with Fire Protection; never
; shortens a fire. hw/living_fluid.rs ignite
FN _vit_ignite
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    str w1, [sp, #24]
    bl Lburn
    ldr x0, [sp, #16]
    ldr w1, [sp, #24]
    scvtf d1, w1
    fmul d0, d1, d0
    fcvtps w9, d0
    ldr w10, [x0, #VT_FIRE]
    cmp w9, w10
    csel w9, w9, w10, gt
    str w9, [x0, #VT_FIRE]
    ldp x29, x30, [sp], #32
    ret

; _vit_tick(VT*, PL*, LVL*): one tick of everything; call it right after _player_tick
FN _vit_tick
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _vit_pre
    ldr x0, [sp, #16]
    bl _vit_post
    ldp x29, x30, [sp], #32
    ret

; _vit_pre(VT*, PL*, LVL*): what vanilla does before the player moves: clocks, peaceful regeneration,
; burning, air, lava, effects. hw/living_air.rs, hw/living_fluid.rs, hc/hunger.rs
FN _vit_pre
    ENTER 0
    mov x19, x0
    mov x20, x1
    mov x21, x2
    ADR x28, Lvst
    stp x1, x2, [x28, #S_PL]
    mov x0, x20
    mov x1, x21
    HOOK VH_TICK
    ldr s0, [x19, #VT_HEALTH]
    fcmp s0, #0.0
    b.gt 1f
    ldr w9, [x19, #VT_DEATHTIME]
    cmp w9, #20
    cinc w9, w9, lt
    str w9, [x19, #VT_DEATHTIME]
    b 99f
1:  ldr w22, [x28, #S_TICK]
    add w22, w22, #1
    str w22, [x28, #S_TICK]
    ldp w9, w10, [x19, #VT_INVUL]
    cmp w9, #0
    cset w11, gt
    sub w9, w9, w11
    cmp w10, #0
    cset w11, gt
    sub w10, w10, w11
    stp w9, w10, [x19, #VT_INVUL]
    ldr w9, [x28, #S_SHIELDCD]
    cmp w9, #0
    cset w11, gt
    sub w9, w9, w11
    str w9, [x28, #S_SHIELDCD]
    ldr w9, [x28, #S_GRACE]
    cmp w9, #0
    cset w11, gt
    sub w9, w9, w11
    str w9, [x28, #S_GRACE]
    ldr w23, [x20, #PL_FLAGS]
    ; peaceful: a health point and saturation every second, food every half
    bl Ldifficulty
    cbnz w0, 3f
    ldr w9, [x28, #S_RULES]
    tst w9, #VR_NOREGEN
    b.ne 3f
    mov w10, #10
    udiv w9, w22, w10
    msub w9, w9, w10, w22
    cbnz w9, 3f
    mov w10, #20
    udiv w9, w22, w10
    msub w9, w9, w10, w22
    cbnz w9, 2f
    fmov s0, #1.0
    mov x0, x19
    bl _vit_heal
    ldr s0, [x19, #VT_SAT]
    fmov s1, #20.0
    fcmp s0, s1
    b.pl 2f
    fmov s1, #1.0
    fadd s0, s0, s1
    str s0, [x19, #VT_SAT]
2:  ldr w9, [x19, #VT_FOOD]
    cmp w9, #20
    cinc w9, w9, lt
    str w9, [x19, #VT_FOOD]
3:  ; burning
    bl Lcreative
    mov w24, w0
    ldr w25, [x19, #VT_FIRE]
    cbz w24, 31f
    cmp w25, #1
    csinc w25, w25, wzr, lt
    ldr x9, [x28, #S_PL]
    ldr w9, [x9, #PL_MODE]
    cmp w9, #GM_SPECTATOR           ; does not burn at all
    csel w25, wzr, w25, eq
31: cmp w25, #0
    b.le 4f
    mov w10, #20
    udiv w9, w25, w10
    msub w9, w9, w10, w25
    cbnz w9, 32f
    tbnz w23, #7, 32f               ; PF_INLAVA hurts more
    mov x0, x19
    DMG w1, D_ONFIRE
    fmov s0, #1.0
    mov x2, #0
    bl _vit_hurt
32: sub w25, w25, #1
4:  tbz w23, #4, 41f                ; PF_INWATER
    cmp w25, #0
    csel w25, w25, wzr, lt
41: str w25, [x19, #VT_FIRE]
    bl Lair
    ; lava
    tbz w23, #7, 6f
    mov x0, x19
    mov w1, #300
    bl _vit_ignite
    str wzr, [x19, #VT_FROZEN]
    bl Llavahurt
6:  mov x0, x19
    bl Ltickeffects
    ; a turtle shell gives water breathing until the head goes under
    tbnz w23, #6, 7f                ; PF_EYEWATER
    mov w0, #39
    bl Lslot
    cbz x0, 7f
    ldr w9, [x0, #SK_ITEM]
    ADR x10, Litems
    ldr w10, [x10, #I_TURTLE]
    cmp w9, w10
    b.ne 7f
    mov w1, #FX_WATER
    ADR x9, Lfx
    ldr w9, [x9, #4*FX_WATER]
    stp w9, wzr, [sp, #-16]!
    mov w9, #200
    mov w10, #4                     ; icon only
    stp w9, w10, [sp, #8]
    mov x0, x19
    mov x1, sp
    bl _vit_effect_add
    add sp, sp, #16
7:  mov x0, x19
    bl Lusetick
99: mov x0, x19
    bl Lmirror
    LEAVE

; Llavahurt(x19 VT*): 4 damage, and the hiss if it hurt
Llavahurt:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    DMG w1, D_LAVA
    fmov s0, #4.0
    mov x2, #0
    bl _vit_hurt
    cbz w0, 1f
    bl Lfloat
    LITS s1, F_0_4
    fmul s0, s0, s1
    fmov s1, #2.0
    fadd s1, s1, s0
    LITS s0, F_0_4
    mov w0, #SN_BURN
    bl Lsay
1:  ldp x29, x30, [sp], #16
    ret

; Lair(x19 VT*, x20 PL*, x21 LVL*, w23 PL_FLAGS, w24 creative): breathing. hw/living_air.rs
Lair:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    tbz w23, #6, 5f
    cbz x21, 5f
    ; an air bubble column is no water
    ldp d0, d1, [x20, #PL_POS]
    ldr d2, [x20, #PL_POS+16]
    ldr s3, [x20, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    mov x0, x21
    bl _lvl_get
    ADR x9, Lkind
    ldrb w9, [x9, w0, uxtw]
    and w9, w9, #K_MASK
    cmp w9, #K_BUBBLE
    b.eq 5f
    cbnz w24, 5f
    mov x0, x19
    mov w1, #FX_WATER
    bl Lamp
    b.pl 5f
    mov x0, x19
    mov w1, #FX_CONDUIT
    bl Lamp
    b.pl 5f
    mov x0, x19
    mov w1, #FX_NAUTILUS
    bl Lamp
    b.pl 9f                         ; holds the breath
    ; Respiration: sometimes none is used
    mov w0, #39
    bl Lslot
    cbz x0, 2f
    CSTR x1, "minecraft:respiration"
    bl _item_ench_level
    cmp w0, #0
    b.le 2f
    ADR x9, Lresp
    ldp s0, s1, [x9]
    sub w0, w0, #1
    scvtf s2, w0
    fmul s1, s1, s2
    fadd s0, s0, s1
    fcvt d0, s0
    fcmp d0, #0.0
    b.le 2f
    fmov d1, #1.0
    fadd d0, d0, d1
    fdiv d0, d1, d0
    str d0, [sp, #16]
    ADR x0, Lvst+S_RNG
    bl _lr_double
    ldr d1, [sp, #16]
    fcmp d0, d1
    b.ge 3f
2:  ldr w9, [x19, #VT_AIR]
    sub w9, w9, #1
    str w9, [x19, #VT_AIR]
3:  ldr w9, [x19, #VT_AIR]
    cmn w9, #20
    b.gt 9f
    str wzr, [x19, #VT_AIR]
    mov x0, x19
    DMG w1, D_DROWN
    fmov s0, #2.0
    mov x2, #0
    bl _vit_hurt
    b 9f
5:  ldr w9, [x19, #VT_AIR]
    mov w10, #MAXAIR
    cmp w9, w10
    b.ge 9f
    add w9, w9, #4
    cmp w9, w10
    csel w9, w9, w10, lt
    str w9, [x19, #VT_AIR]
9:  ldp x29, x30, [sp], #32
    ret

; _vit_post(VT*): what follows the movement: falling, the blocks touched, frost, exhaustion from moving,
; hunger, suffocation and the void. PL_PREV is where the tick began.
FN _vit_post
    mov w1, #0
    b Lpost
; _vit_way(VT*, PL*, LVL*): of that only what one way costs, from PL_PREV to where the player is: falling, landing, exhaustion.
; For a guest of the open world, who may say more than one move between two ticks (serve.s): one call for each
FN _vit_way
    ADR x9, Lvst
    stp x1, x2, [x9, #S_PL]
    mov w1, #1
Lpost:
    ENTER 128
    mov x19, x0
    str w1, [sp, #112]              ; 1 = a way only
    ADR x28, Lvst
    ldp x20, x21, [x28, #S_PL]
    cbz x20, 99f
    cbz x21, 99f
    ldr s0, [x19, #VT_HEALTH]
    fcmp s0, #0.0
    b.le 98f
    ldr w22, [x20, #PL_FLAGS]
    ldp d8, d9, [x20, #PL_POS]
    ldr d10, [x20, #PL_POS+16]
    ldp d11, d12, [x20, #PL_PREV]
    ldr d13, [x20, #PL_PREV+16]
    ; the box
    LITD d0, Lkhalfw
    fsub d1, d8, d0
    fadd d2, d8, d0
    fsub d3, d10, d0
    fadd d4, d10, d0
    LITD d5, Lkstand
    fmov d6, #1.5
    tst w22, #PF_SNEAK
    fcsel d5, d6, d5, ne
    MOV64 x9, 0x3fe3333340000000    ; 0.6f, swimming, crawling or gliding
    fmov d6, x9
    tst w22, #PF_LOW
    fcsel d5, d6, d5, ne
    fadd d5, d9, d5
    stp d1, d9, [sp]
    stp d3, d2, [sp, #16]
    stp d5, d4, [sp, #32]
    mov x0, x21
    mov x1, sp
    bl Ltouch
    mov w23, w0                     ; bit per K_* touched
    tbz w23, #K_HONEY, 90f
    mov w0, #TR_SLIDE_DOWN_BLOCK    ; w1 the honey's state
    bl _adv_state
90:
    ; what the player sticks in or slides along, and slow falling, stop the fall
    MOV32 w9, (PF_FLY | PF_CLIMB)   ; a ladder too: living_air.rs handle_on_climbable
    tst w22, w9
    b.ne 1f
    MOV32 w9, (1<<K_WEB | 1<<K_BERRY | 1<<K_BERRY0 | 1<<K_SNOW | 1<<K_HONEY)
    tst w23, w9
    b.ne 1f
    mov x0, x19
    mov w1, #FX_SLOWFALL
    bl Lamp
    b.pl 1f
    mov x0, x19
    mov w1, #FX_LEVIT
    bl Lamp
    b.mi 2f
1:  str xzr, [x28, #S_FALL]
2:  tst w22, #PF_FLY
    b.ne 4f
    ; Entity.checkFallDamage
    fsub d0, d9, d12
    ldr d14, [x28, #S_FALL]
    ldrb w9, [x20, #PL_GLIDEBITS]
    tbz w9, #1, 20f
    fmov d1, #1.0                   ; a glide that does not dive (motion.rs)
    fminnm d14, d14, d1
20: fcmp d0, #0.0
    b.pl 21f
    fsub d14, d14, d0
21: tbz w22, #4, 22f
    movi d14, #0
22: tbz w22, #7, 23f
    fmov d0, #0.5
    fmul d14, d14, d0
23: tbz w23, #K_HONEY, 24f          ; the slide comes after this move's fall
    movi d14, #0
24: str d14, [x28, #S_FALL]
    tbz w22, #0, 4f
    fcmp d14, #0.0
    b.le 4f
    str xzr, [x28, #S_FALL]
    str d14, [x28, #S_LANDED]
    LITD d0, Lk02                   ; the block 0.2 under the feet
    fsub d1, d9, d0
    fcvtms w1, d1
    bl Lsupport
    stp w1, w2, [sp, #64]
    str w3, [sp, #72]
    mov w4, w3
    mov w3, w2
    mov w2, w1
    mov w1, w0
    mov x0, x19
    fmov d0, d14
    bl _vit_land
    str xzr, [x28, #S_LANDED]
4:  ; standing on magma, or a turtle egg
    tbz w22, #0, 5f
    HOOK VH_LANDED
    ldr w9, [sp, #112]
    cbnz w9, 5f
    ldr w9, [x20, #PL_INPUT]
    tbnz w9, #5, 5f                 ; IN_SNEAK
    LITD d0, Lk1em5
    fsub d1, d9, d0
    fcvtms w1, d1
    bl Lsupport
    ADR x9, Lkind
    ldrb w9, [x9, w0, uxtw]
    and w9, w9, #K_MASK
    cmp w9, #K_EGG
    b.eq 41f
    cmp w9, #K_MAGMA
    b.ne 5f
    fmov s0, #1.0
    DMG w1, D_FLOOR
    bl Lhit
    b 5f
41: stp x20, x21, [sp, #80]         ; Leggs takes the cell in w20-w23
    stp x22, x23, [sp, #96]
    mov w20, w0
    mov w21, w1
    mov w22, w2
    mov w23, w3
    mov w0, #100
    bl Leggs
    ldp x20, x21, [sp, #80]
    ldp x22, x23, [sp, #96]
5:  ldr w9, [sp, #112]
    cbnz w9, 6f
    mov w0, w23
    bl Lcontacts
    bl Lfirecontact
    bl Lfreeze
6:  ; movement costs
    tst w22, #PF_FLY
    b.ne 7f
    fsub d0, d8, d11
    fsub d1, d9, d12
    fsub d2, d10, d13
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    movi d3, #0
    LITS s4, F_0_01
    MOV32 w9, (PF_EYEWATER | PF_SWIM)
    tst w22, w9
    b.eq 61f                        ; swimming or eyes under water: all three axes
    fadd d0, d0, d1
    b 63f
61: tbnz w22, #4, 63f               ; in water
    tbz w22, #0, 64f
    tbz w22, #2, 64f                ; walking is free
    LITS s4, F_0_1
63: fadd d0, d0, d2
    fsqrt d0, d0
    fcvt s0, d0
    LITS s1, F_100
    fmul s0, s0, s1
    fcvt d0, s0
    fmov d1, #0.5
    fadd d0, d0, d1
    fcvtms w9, d0                   ; centimetres, Math.round
    cmp w9, #0
    b.le 64f
    scvtf s0, w9
    fmul s0, s4, s0
    LITS s1, F_0_01
    fmul s0, s0, s1
    mov x0, x19
    bl _vit_exhaust
64: ; a jump: left the ground upwards with the key down
    ldr w9, [x28, #S_WASGROUND]
    cbz w9, 7f
    mov w9, #(PF_GROUND | PF_INWATER)
    tst w22, w9
    b.ne 7f
    ldr w9, [x20, #PL_INPUT]
    tbz w9, #4, 7f                  ; IN_JUMP
    fcmp d9, d12
    b.le 7f
    LITS s0, F_0_05
    LITS s1, F_0_2
    tst w22, #PF_SPRINT
    fcsel s0, s1, s0, ne
    mov x0, x19
    bl _vit_exhaust
    mov w0, #STC_JUMP
    mov w1, #1
    bl _stat_custom
7:  and w9, w22, #PF_GROUND
    str w9, [x28, #S_WASGROUND]
    ldr w9, [sp, #112]
    cbnz w9, 98f
    mov x0, x19
    bl _vit_food_tick
    ; the void
    ldr w9, [x21, #LVL_DMINY]
    sub w9, w9, #64
    scvtf d0, w9
    fcmp d9, d0
    b.pl 8f
    fmov s0, #4.0
    DMG w1, D_VOID
    bl Lhit
8:  bl Lwall
    cbz w0, 97f
    fmov s0, #1.0
    DMG w1, D_WALL
    bl Lhit
97: mov x0, x19
    ldr x1, [x28, #S_IV]
    cbz x1, 98f
    bl _combat_tick
98: mov x0, x19
    bl Lmirror
99: LEAVE

; Lhit(x19 VT*, w1 type, s0 amount): damage without an attacker
Lhit:
    mov x0, x19
    mov x2, #0
    b _vit_hurt

; Lsupport(w1 y; d8, d10 the player's x and z, x21 LVL*) -> w0 state, w1 x, w2 y, w3 z of the block that
; carries the player in that layer: under the centre, else the nearest one under the box that can carry,
; else the layer below for fences and walls. Entity.getOnPos, with "has a collision shape" standing in for
; the shape test.
Lsupport:
    ENTER 32
    mov w22, w1
    mov w27, #0                     ; layers tried
1:  fcvtms w23, d8
    fcvtms w24, d10
    mov w1, w23
    mov w3, w24
    bl 8f
    tst w1, #SF_COLLIDES
    b.ne 7f
    LITD d0, Lkhalfw
    fsub d1, d8, d0
    fcvtms w25, d1
    fadd d1, d8, d0
    fcvtms w9, d1
    fsub d1, d10, d0
    fcvtms w26, d1
    fadd d1, d10, d0
    fcvtms w10, d1
    stp w9, w10, [sp]
    fmov d9, #8.0                   ; best squared distance
    mov w28, #-1
2:  mov w23, w25
3:  mov w1, w23
    mov w3, w26
    bl 8f
    tst w1, #SF_COLLIDES
    b.eq 4f
    fmov d2, #0.5
    scvtf d0, w23
    fadd d0, d0, d2
    fsub d0, d0, d8
    scvtf d1, w26
    fadd d1, d1, d2
    fsub d1, d1, d10
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fcmp d0, d9
    b.pl 4f
    fmov d9, d0
    mov w28, w0
    str w23, [sp, #8]
    str w26, [sp, #12]
4:  ldp w9, w10, [sp]
    add w23, w23, #1
    cmp w23, w9
    b.le 3b
    add w26, w26, #1
    cmp w26, w10
    b.le 2b
    tbnz w28, #31, 5f
    mov w0, w28
    ldp w23, w24, [sp, #8]
    b 7f
5:  sub w22, w22, #1
    add w27, w27, #1
    cmp w27, #2
    b.lo 1b
    add w22, w22, #2                ; nothing carries: the cell itself
    fcvtms w23, d8
    fcvtms w24, d10
    mov w0, #0
7:  mov w1, w23
    mov w2, w22
    mov w3, w24
    LEAVE
8:  ; state w0 and flags w1 of cell (w1, w22, w3)
    str x30, [sp, #16]
    mov x0, x21
    mov w2, w22
    bl _lvl_get
    str w0, [sp, #24]
    bl _st_rec
    ldr w1, [x0, #ST_FLAGS]
    ldr w0, [sp, #24]
    ldr x30, [sp, #16]
    ret

; Ltouch(LVL*, const double box[6]) -> bit per K_*, w1 the honey's state when it is one, of the cells the box, less 1e-5, reaches into.
; Honey only counts when the player slides down its side; cauldrons and lava cauldrons when the box
; reaches their content. Entity.checkInsideBlocks. Uses d8-d10 and x20 of _vit_post.
Ltouch:
    ENTER 64
    mov x19, x0
    mov w28, #0
    LITD d7, Lk1em5
    ldp d0, d1, [x1]
    ldp d2, d3, [x1, #16]
    ldp d4, d5, [x1, #32]
    fadd d11, d0, d7
    fadd d12, d1, d7
    fadd d13, d2, d7
    fsub d14, d3, d7
    fsub d15, d4, d7
    fsub d5, d5, d7
    str d5, [sp, #32]
    fcvtms w9, d11
    fcvtms w23, d12
    fcvtms w24, d13
    fcvtms w10, d14
    fcvtms w11, d15
    fcvtms w12, d5
    stp w9, w10, [sp]               ; x range, then last y and z
    stp w11, w12, [sp, #8]
1:  fcvtms w25, d13
2:  ldr w26, [sp]
3:  mov x0, x19
    mov w1, w26
    mov w2, w23
    mov w3, w25
    bl _lvl_get
    cbz w0, 7f
    ADR x9, Lkind
    ldrb w27, [x9, w0, uxtw]
    and w9, w27, #K_MASK
    cbz w9, 7f
    cmp w9, #K_HONEY
    b.eq 4f
    cmp w9, #K_CAULD
    b.eq 5f
    cmp w9, #K_LAVACAULD
    b.eq 5f
6:  mov w10, #1
    lsl w10, w10, w9
    orr w28, w28, w10
7:  ldr w10, [sp, #4]
    add w26, w26, #1
    cmp w26, w10
    b.le 3b
    ldr w10, [sp, #12]
    add w25, w25, #1
    cmp w25, w10
    b.le 2b
    ldr w10, [sp, #8]
    add w23, w23, #1
    cmp w23, w10
    b.le 1b
    mov w0, w28
    ldr w1, [sp, #40]
    LEAVE
4:  str w0, [sp, #40]
    ldrb w10, [x20, #PL_GLIDEBITS]  ; player.s GB_HONEY: it slid down in this tick
    tbnz w10, #2, 6b
    b 7b
5:  ; content box: 2/16 .. 14/16 wide, up to 15/16 or (6 + 3 * level) / 16
    mov w10, #15
    cmp w9, #K_LAVACAULD
    b.eq 51f
    ubfx w10, w27, #5, #2
    add w10, w10, w10, lsl #1
    add w10, w10, #6
51: fmov d3, #0.125
    fmov d4, #0.875
    scvtf d0, w10, #4               ; sixteenths
    scvtf d1, w23
    fadd d0, d0, d1
    fcmp d12, d0
    b.pl 7b
    fmov d2, #0.25
    fadd d1, d1, d2
    fcmp d15, d1
    b.le 7b
    scvtf d0, w26
    fadd d1, d0, d4
    fcmp d11, d1
    b.pl 7b
    fadd d1, d0, d3
    fcmp d14, d1
    b.le 7b
    scvtf d0, w25
    fadd d1, d0, d4
    fcmp d13, d1
    b.pl 7b
    ldr d2, [sp, #32]
    fadd d1, d0, d3
    fcmp d2, d1
    b.gt 6b
    b 7b

; Lcontacts(w0 bits of Ltouch; x19 VT*, x20 PL*, d8-d13 position now and before): pricks and burns.
; Each kind acts once a tick.
Lcontacts:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x24, [sp, #16]
    mov w24, w0
    tbz w24, #K_CACTUS, 1f
    fmov s0, #1.0
    DMG w1, D_CACTUS
    bl Lhit
1:  tbz w24, #K_CAMP, 2f
    fmov s0, #1.0
    DMG w1, D_CAMP
    bl Lhit
2:  tbz w24, #K_SOULCAMP, 3f
    fmov s0, #2.0
    DMG w1, D_CAMP
    bl Lhit
3:  tbz w24, #K_BERRY, 4f
    fabd d0, d8, d11
    fabd d1, d10, d13
    fmax d0, d0, d1
    LITD d1, Lk0002
    fcmp d0, d1
    b.lt 4f
    fmov s0, #1.0
    DMG w1, D_BERRY
    bl Lhit
4:  tbz w24, #K_ROSE, 5f
    bl Ldifficulty
    cbz w0, 5f
    bl Lcreative
    cbnz w0, 5f
    mov w1, #FX_WITHER
    mov w2, #0
    mov w3, #40
    bl Lgive
5:  tbz w24, #K_LAVACAULD, 6f
    mov x0, x19
    mov w1, #300
    bl _vit_ignite
    str wzr, [x19, #VT_FROZEN]
    bl Llavahurt
6:  mov w9, #(1<<K_CAULD | 1<<K_SNOW)
    tst w24, w9
    b.eq 7f
    ldr w9, [x19, #VT_FIRE]
    cmp w9, #0
    csel w9, w9, wzr, lt
    str w9, [x19, #VT_FIRE]
7:  ubfx w9, w24, #K_SNOW, #1
    str w9, [x28, #S_PSNOW]
    ubfx w9, w24, #K_FIRE, #2       ; 1 fire, 2 soul fire
    str w9, [x28, #S_FIREBITS]
    ldr x24, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lfirecontact(x19 VT*, w22 PL_FLAGS, x28): standing in fire catches fire after 20 ticks, then keeps it going.
; hw/living_fluid.rs fire contact, BaseFireBlock.fireIgnite
Lfirecontact:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr w9, [x28, #S_FIREBITS]
    cbz w9, 5f
    str w9, [sp, #16]
    str wzr, [x19, #VT_FROZEN]
    tbnz w22, #4, 4f
    ldr w9, [x19, #VT_FIRE]
    tbnz w9, #31, 1f
    add x0, x21, #LVL_RNG
    mov w1, #2
    bl _lr_bound
    ldr w9, [x19, #VT_FIRE]
    add w9, w9, w0
1:  add w9, w9, #1
    str w9, [x19, #VT_FIRE]
    tbnz w9, #31, 4f
    mov x0, x19
    mov w1, #160
    bl _vit_ignite
4:  ldr w9, [sp, #16]
    fmov s0, #1.0
    fmov s1, #2.0
    tst w9, #2
    fcsel s0, s1, s0, ne
    DMG w1, D_INFIRE
    bl Lhit
    b 9f
5:  ldr w9, [x19, #VT_FIRE]
    cmp w9, #0
    b.gt 9f
    mov w9, #-20
    str w9, [x19, #VT_FIRE]
9:  ldp x29, x30, [sp], #32
    ret

; Lfreeze(x19 VT*, x28): powder snow freezes over 140 ticks, then hurts every 40. Leather keeps it off.
Lfreeze:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x24, x25, [sp, #16]
    mov w24, #1                     ; can freeze
    ldr w9, [x19, #VT_FIRE]
    cmp w9, #0
    csel w24, wzr, w24, gt
    mov w25, #36
1:  mov w0, w25
    bl Lslot
    cbz x0, 2f
    ldr w1, [x0, #SK_ITEM]
    ADR x9, Lmisc
    ldr w0, [x9, #M_FREEZEIMM]
    bl _tag_has
    cmp w0, #0
    csel w24, w24, wzr, eq
2:  add w25, w25, #1
    cmp w25, #40
    b.lo 1b
    bl Lcreative
    cmp w0, #0
    csel w24, w24, wzr, eq
    mov x0, x19
    mov w1, #FX_FREEZE
    bl Lamp
    mov w25, w0
    ldr w9, [x19, #VT_FROZEN]
    ldr w10, [x28, #S_PSNOW]
    cbz w24, 3f
    cbz w10, 4f
    add w9, w9, #1
    b 5f
4:  tbz w25, #31, 5f                ; the effect holds it
3:  subs w9, w9, #2
    csel w9, w9, wzr, gt
5:  mov w11, #FULLFROZEN
    cmp w9, w11
    csel w9, w9, w11, lt
    str w9, [x19, #VT_FROZEN]
    b.lt 9f
    cbz w24, 9f
    ldr w9, [x28, #S_TICK]
    mov w10, #40
    udiv w11, w9, w10
    msub w11, w11, w10, w9
    cbnz w11, 9f
    fmov s0, #1.0
    fmov s1, #1.5
    cmp w25, #0
    fcsel s0, s1, s0, ge
    DMG w1, D_FROST
    bl Lhit
9:  ldp x24, x25, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lfreezeonce(VT*): one tick of the freezing effect
Lfreezeonce:
    ldr w9, [x0, #VT_FROZEN]
    add w9, w9, #1
    mov w10, #FULLFROZEN
    cmp w9, w10
    csel w9, w9, w10, lt
    str w9, [x0, #VT_FROZEN]
    ret

; Lwall() -> 1 if the player's head is inside a block that suffocates: a box 0.48 wide and 1e-6 high
; around the eyes meets its collision shape. hw/suffocation.rs. x20 PL*, x21 LVL*, d8-d10 position.
Lwall:
    ENTER 80
    LITD d0, Lkwall
    fsub d11, d8, d0
    fadd d12, d8, d0
    fsub d13, d10, d0
    fadd d14, d10, d0
    ldr s0, [x20, #PL_EYE]
    fcvt d0, s0
    fadd d0, d9, d0
    LITD d1, Lk1em6
    fmov d2, #0.5
    fmul d1, d1, d2
    fsub d9, d0, d1
    fadd d15, d0, d1
    mov w0, #SEC_SHAPES
    mov x1, #0
    bl _pack_sec
    mov x27, x0
    mov w0, #SEC_BOXES
    mov x1, #0
    bl _pack_sec
    mov x28, x0
    cbz x27, 8f
    cbz x28, 8f
    fcvtms w22, d9                  ; y
1:  fcvtms w23, d13                 ; z
2:  fcvtms w24, d11                 ; x
3:  mov x0, x21
    mov w1, w24
    mov w2, w22
    mov w3, w23
    bl _lvl_get
    ADR x9, Lkind
    ldrb w9, [x9, w0, uxtw]
    tbz w9, #KB_SUFFOCATE, 6f
    str w0, [sp, #64]
    mov w3, w0
    mov w0, w24
    mov w1, w22
    mov w2, w23
    GOT x9, _wh_unseen
    blr x9
    cbnz w0, 6f
    ldr w0, [sp, #64]
    bl _st_rec
    ldrh w9, [x0, #ST_COLL]
    add x9, x27, x9, lsl #3
    ldp w10, w11, [x9]
    mov w12, #48
    umaddl x10, w10, w12, x28
4:  cbz w11, 6f
    sub w11, w11, #1
    ldp d0, d1, [x10]
    ldp d2, d3, [x10, #16]
    ldp d4, d5, [x10, #32]
    add x10, x10, #48
    scvtf d6, w24
    scvtf d7, w22
    scvtf d16, w23
    fadd d0, d0, d6
    fadd d3, d3, d6
    fadd d1, d1, d7
    fadd d4, d4, d7
    fadd d2, d2, d16
    fadd d5, d5, d16
    fcmp d11, d3
    b.pl 4b
    fcmp d12, d0
    b.le 4b
    fcmp d9, d4
    b.pl 4b
    fcmp d15, d1
    b.le 4b
    fcmp d13, d5
    b.pl 4b
    fcmp d14, d2
    b.le 4b
    mov w0, #1
    LEAVE
6:  fcvtms w9, d12
    add w24, w24, #1
    cmp w24, w9
    b.le 3b
    fcvtms w9, d14
    add w23, w23, #1
    cmp w23, w9
    b.le 2b
    fcvtms w9, d15
    add w22, w22, #1
    cmp w22, w9
    b.le 1b
8:  mov w0, #0
    LEAVE

; ---------------------------------------------------------------- NBT: hc player data, hr/effects.rs

; Leffectname(w0 effect id) -> cstr
Leffectname:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    mov w0, #SEC_EFFECTS
    mov x1, #0
    bl _pack_sec
    cbz x0, 1f
    ldr w9, [sp, #16]
    add x0, x0, w9, uxtw #4
    ldr w0, [x0, #EF_NAME]
    bl _pack_str
1:  ldp x29, x30, [sp], #32
    ret

; Lwriteeffect(x19 NW*, x1 const EI*): the fields of one instance, without its id
Lwriteeffect:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x20, [sp, #16]
    mov x20, x1
    mov x0, x19
    CSTR x1, "duration"
    ldrsw x2, [x20, #EI_DUR]
    bl _nbtw_int
    ldr w2, [x20, #EI_AMP]
    cbz w2, 1f
    sxtb x2, w2
    mov x0, x19
    CSTR x1, "amplifier"
    bl _nbtw_byte
1:  ldr w9, [x20, #EI_FLAGS]
    tbz w9, #0, 2f
    mov x0, x19
    CSTR x1, "ambient"
    mov x2, #1
    bl _nbtw_byte
2:  ldr w9, [x20, #EI_FLAGS]
    tbnz w9, #1, 3f
    mov x0, x19
    CSTR x1, "show_particles"
    mov x2, #0
    bl _nbtw_byte
3:  ldr w2, [x20, #EI_FLAGS]
    ubfx x2, x2, #2, #1
    mov x0, x19
    CSTR x1, "show_icon"
    bl _nbtw_byte
    ldr x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; name, field, kind: one number of VT into the compound at x19, VT in x20
.macro PUTI fn, key, off
    mov x0, x19
    CSTR x1, "\key"
    ldrsw x2, [x20, #\off]
    bl \fn
.endm
.macro PUTF key, off
    mov x0, x19
    CSTR x1, "\key"
    ldr s0, [x20, #\off]
    bl _nbtw_float
.endm

; behind VT_SPAWN, whose fourth word is 1 for a place of /spawnpoint and 3 for a bed or an anchor (blkgame.s)
.set VT_SPAWNYAW, 372               ; f32
.set VT_SPAWNPITCH, 376             ; f32
.set VT_SPAWNDIM, 380               ; i32 LVL_DIM
; _vit_nbt_write(NW*, const VT*): the player's fields into the open compound, under vanilla's names
FN _vit_nbt_write
    ENTER 16
    mov x19, x0
    mov x20, x1
    ADR x28, Lvst
    PUTF "Health", VT_HEALTH
    PUTF "AbsorptionAmount", VT_ABSORB
    PUTI _nbtw_int, "foodLevel", VT_FOOD
    PUTI _nbtw_int, "foodTickTimer", VT_FOODTIMER
    PUTF "foodSaturationLevel", VT_SAT
    PUTF "foodExhaustionLevel", VT_EXH
    PUTI _nbtw_int, "XpLevel", VT_XPLEVEL
    PUTF "XpP", VT_XPPROG
    PUTI _nbtw_int, "XpTotal", VT_XPTOTAL
    PUTI _nbtw_int, "Score", VT_SCORE
    mov x0, x19
    CSTR x1, "XpSeed"
    ldrsw x2, [x28, #S_XPSEED]
    bl _nbtw_int
    PUTI _nbtw_short, "Air", VT_AIR
    PUTI _nbtw_short, "Fire", VT_FIRE
    PUTI _nbtw_short, "HurtTime", VT_HURTTIME
    PUTI _nbtw_short, "DeathTime", VT_DEATHTIME
    ldr w9, [x20, #VT_FROZEN]
    cmp w9, #0
    b.le 1f
    PUTI _nbtw_int, "TicksFrozen", VT_FROZEN
1:  ldr w9, [x20, #VT_INVUL]
    cmp w9, #0
    b.le 2f
    PUTI _nbtw_int, "invulnerable_time", VT_INVUL
2:  mov x0, x19
    CSTR x1, "fall_distance"
    ldr d0, [x28, #S_FALL]
    bl _nbtw_double
    ldr w9, [x20, #VT_SPAWN+12]
    cbz w9, 3f
    mov x0, x19
    CSTR x1, "respawn"
    bl _nbtw_begin
    mov x0, x19
    CSTR x2, "minecraft:overworld"
    ldr w9, [x20, #VT_SPAWNDIM]
    cbz w9, 21f
    CSTR x2, "minecraft:the_nether"
    cmp w9, #1
    b.eq 21f
    CSTR x2, "minecraft:the_end"
21: CSTR x1, "dimension"
    bl _nbtw_string
    mov x0, x19
    CSTR x1, "pos"
    add x2, x20, #VT_SPAWN
    mov w3, #3
    bl _nbtw_ints
    mov x0, x19
    CSTR x1, "yaw"
    ldr s0, [x20, #VT_SPAWNYAW]
    bl _nbtw_float
    mov x0, x19
    CSTR x1, "pitch"
    ldr s0, [x20, #VT_SPAWNPITCH]
    bl _nbtw_float
    mov x0, x19
    CSTR x1, "forced"
    ldr w9, [x20, #VT_SPAWN+12]
    cmp w9, #1
    cset x2, eq
    bl _nbtw_byte
    mov x0, x19
    bl _nbtw_end
3:  ADR x22, _vit_lastdeath
    ldr w21, [x22]
    sub w21, w21, #1
    cmp w21, #3
    b.hs 32f
    mov x0, x19
    CSTR x1, "LastDeathLocation"
    bl _nbtw_begin
    mov x0, x19
    CSTR x2, "minecraft:overworld"
    cbz w21, 31f
    CSTR x2, "minecraft:the_nether"
    cmp w21, #1
    b.eq 31f
    CSTR x2, "minecraft:the_end"
31: CSTR x1, "dimension"
    bl _nbtw_string
    mov x0, x19
    CSTR x1, "pos"
    add x2, x22, #4
    mov w3, #3
    bl _nbtw_ints
    mov x0, x19
    bl _nbtw_end
32: ldr w21, [x20, #VT_NEFF]
    cbz w21, 9f
    mov x0, x19
    CSTR x1, "active_effects"
    mov w2, #10
    mov w3, w21
    bl _nbtw_list
    mov w22, #0
4:  mov x0, x19
    mov x1, #0
    bl _nbtw_begin
    add x23, x20, #VT_EFF
    add x23, x23, w22, uxtw #4
    ldr w0, [x23, #EI_ID]
    bl Leffectname
    mov x2, x0
    mov x0, x19
    CSTR x1, "id"
    bl _nbtw_string
    mov x1, x23
    bl Lwriteeffect
    add x9, x28, #S_NHID
    ldrb w24, [x9, w22, uxtw]
    add x25, x28, #S_HID
    add x25, x25, x22, lsl #6
    mov w26, #0
5:  cmp w26, w24
    b.hs 6f
    mov x0, x19
    CSTR x1, "hidden_effect"
    bl _nbtw_begin
    add x1, x25, w26, uxtw #4
    bl Lwriteeffect
    add w26, w26, #1
    b 5b
6:  mov x0, x19                     ; the hidden ones, then the effect
    bl _nbtw_end
    cbz w26, 7f
    sub w26, w26, #1
    b 6b
7:  add w22, w22, #1
    cmp w22, w21
    b.lo 4b
    ; _nbtw_list closes by its count
9:  LEAVE

; Lreadeffect(const NV *compound, EI *out, w2 effect id or -1 to read "id") -> 1, or 0 when unknown
Lreadeffect:
    ENTER 160
    mov x19, x0
    mov x20, x1
    mov w21, w2
    tbz w2, #31, 1f
    mov x0, sp
    mov x1, x19
    CSTR x2, "id"
    bl _nbtr_get
    cmp w0, #8
    b.ne 9f
    mov x0, sp
    add x1, sp, #48
    mov x2, #100
    bl _nbtr_str
    tbnz w0, #31, 9f
    add x0, sp, #48
    bl _eff_find
    mov w21, w0
    tbnz w0, #31, 9f
1:  str w21, [x20, #EI_ID]
    CSTR x2, "amplifier"
    mov x3, #0
    bl 8f
    and w0, w0, #255
    str w0, [x20, #EI_AMP]
    CSTR x2, "duration"
    mov x3, #0
    bl 8f
    str w0, [x20, #EI_DUR]
    CSTR x2, "ambient"
    mov x3, #0
    bl 8f
    cmp w0, #0
    cset w22, ne
    CSTR x2, "show_particles"
    mov x3, #1
    bl 8f
    cmp w0, #0
    cset w23, ne
    CSTR x2, "show_icon"
    mov x3, x23
    bl 8f
    cmp w0, #0
    cset w9, ne
    orr w22, w22, w23, lsl #1
    orr w22, w22, w9, lsl #2
    str w22, [x20, #EI_FLAGS]
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE
; number under key x2, else x3
8:  stp x30, x3, [sp, #48]
    mov x0, sp
    mov x1, x19
    bl _nbtr_get
    ldp x30, x3, [sp, #48]
    cbz w0, 81f
    str x30, [sp, #48]
    mov x0, sp
    bl _nbtr_int
    ldr x30, [sp, #48]
    ret
81: mov x0, x3
    ret

; w0 / s0 = number under a key, or the default; NV at sp, compound in x20
.macro GETI key, default, off
    mov w2, #\default
    CSTR x0, "\key"
    bl Lgeti
    str w0, [x19, #\off]
.endm
.macro GETF key, bits, off
    MOV32 w2, \bits
    CSTR x0, "\key"
    bl Lgetf
    str s0, [x19, #\off]
.endm

; _vit_nbt_read(VT*, const NV *player compound): a missing field has the value of a new player.
; hc's player data load; hr/effects.rs read
FN _vit_nbt_read
    ENTER 208
    mov x19, x0
    mov x20, x1
    ADR x28, Lvst
    str wzr, [x19, #VT_SPAWN+12]
    ADR x9, _vit_lastdeath
    str wzr, [x9]
    bl Lnewlife
    GETI "foodLevel", 20, VT_FOOD
    GETI "foodTickTimer", 0, VT_FOODTIMER
    GETF "foodSaturationLevel", 0x40a00000, VT_SAT
    GETF "foodExhaustionLevel", 0, VT_EXH
    GETI "XpLevel", 0, VT_XPLEVEL
    GETF "XpP", 0, VT_XPPROG
    GETI "XpTotal", 0, VT_XPTOTAL
    GETI "Score", 0, VT_SCORE
    GETI "Air", 300, VT_AIR
    GETI "Fire", -20, VT_FIRE
    GETI "HurtTime", 0, VT_HURTTIME
    GETI "DeathTime", 0, VT_DEATHTIME
    GETI "TicksFrozen", 0, VT_FROZEN
    GETI "invulnerable_time", 0, VT_INVUL
    mov x0, sp
    mov x1, x20
    CSTR x2, "XpSeed"
    bl _nbtr_get
    cbz w0, 10f
    mov x0, sp
    bl _nbtr_int
    cbnz w0, 11f
10: bl _vit_random                  ; none yet
    bl _lr_int
11: ADR x9, Lvst
    str w0, [x9, #S_XPSEED]
    mov x0, sp
    mov x1, x20
    CSTR x2, "fall_distance"
    bl _nbtr_get
    cbz w0, 1f
    mov x0, sp
    bl _nbtr_num
    str d0, [x28, #S_FALL]
1:  mov x0, sp
    mov x1, x20
    CSTR x2, "respawn"
    bl _nbtr_get
    cmp w0, #10
    b.ne 2f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "pos"
    bl _nbtr_get
    cmp w0, #11
    b.ne 2f
    ldr w9, [sp, #48+NV_COUNT]
    cmp w9, #3
    b.ne 2f
    ldr x9, [sp, #48+NV_PTR]
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    rev w10, w10
    rev w11, w11
    rev w12, w12
    mov w13, #3                     ; a bed's or an anchor's, unless it is forced
    add x9, x19, #VT_SPAWN
    stp w10, w11, [x9]
    stp w12, w13, [x9, #8]
    str wzr, [x19, #VT_SPAWNYAW]
    str wzr, [x19, #VT_SPAWNPITCH]
    str wzr, [x19, #VT_SPAWNDIM]
.macro SPAWNKEY key, l
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "\key"
    bl _nbtr_get
    cbz w0, \l
.endm
    SPAWNKEY "forced", 21f
    add x0, sp, #48
    bl _nbtr_int
    cbz w0, 21f
    mov w9, #1
    str w9, [x19, #VT_SPAWN+12]
21: SPAWNKEY "yaw", 22f
    add x0, sp, #48
    bl _nbtr_num
    fcvt s0, d0
    str s0, [x19, #VT_SPAWNYAW]
22: SPAWNKEY "pitch", 23f
    add x0, sp, #48
    bl _nbtr_num
    fcvt s0, d0
    str s0, [x19, #VT_SPAWNPITCH]
23: SPAWNKEY "dimension", 2f
    add x0, sp, #48
    CSTR x1, "minecraft:the_nether"
    bl _nbtr_is
    cbz w0, 24f
    mov w9, #1
    str w9, [x19, #VT_SPAWNDIM]
    b 2f
24: add x0, sp, #48
    CSTR x1, "minecraft:the_end"
    bl _nbtr_is
    cbz w0, 2f
    mov w9, #2
    str w9, [x19, #VT_SPAWNDIM]
2:  mov x0, sp
    mov x1, x20
    CSTR x2, "LastDeathLocation"
    bl _nbtr_get
    cmp w0, #10
    b.ne 27f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "pos"
    bl _nbtr_get
    ldr w9, [sp, #48+NV_COUNT]
    cmp w0, #11
    ccmp w9, #3, #0, eq
    b.ne 27f
    ldr x9, [sp, #48+NV_PTR]
    ADR x21, _vit_lastdeath
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    rev w10, w10
    rev w11, w11
    rev w12, w12
    stp w10, w11, [x21, #4]
    str w12, [x21, #12]
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "dimension"
    bl _nbtr_get
    cbz w0, 27f
.irp d, overworld, the_nether, the_end
    add x0, sp, #48
    CSTR x1, "minecraft:\d"
    bl _nbtr_is
    cbnz w0, 26f
    ldr w9, [x21]
    sub w9, w9, #1
    str w9, [x21]
.endr
    str wzr, [x21]                  ; a dimension we do not have
    b 27f
26: ldr w9, [x21]                   ; 0, -1, -2 -> 1, 2, 3
    mov w10, #1
    sub w9, w10, w9
    str w9, [x21]
27: mov x0, sp
    mov x1, x20
    CSTR x2, "active_effects"
    bl _nbtr_get
    cmp w0, #9
    b.ne 7f
    add x0, sp, #96
    mov x1, sp
    bl _nbtr_iter
3:  ldr w21, [x19, #VT_NEFF]
    cmp w21, #16
    b.hs 7f
    add x0, sp, #96
    add x1, sp, #48
    bl _nbtr_next
    cmp w0, #10
    b.ne 7f
    add x22, x19, #VT_EFF
    add x22, x22, w21, uxtw #4
    add x0, sp, #48
    mov x1, x22
    mov w2, #-1
    bl Lreadeffect
    cbz w0, 3b
    mov x0, x19                     ; a second one of the same kind replaces nothing
    ldr w1, [x22, #EI_ID]
    bl Lfind
    tbz w0, #31, 3b
    add w9, w21, #1
    str w9, [x19, #VT_NEFF]
    add x23, x28, #S_HID
    add x23, x23, x21, lsl #6
    mov w24, #0
4:  cmp w24, #HIDMAX
    b.hs 5f
    add x0, sp, #144
    add x1, sp, #48
    CSTR x2, "hidden_effect"
    bl _nbtr_get
    cmp w0, #10
    b.ne 5f
    ldp q0, q1, [sp, #144]
    ldr q2, [sp, #176]
    stp q0, q1, [sp, #48]
    str q2, [sp, #80]
    add x0, sp, #48
    add x1, x23, w24, uxtw #4
    ldr w2, [x22, #EI_ID]
    bl Lreadeffect
    add w24, w24, #1
    b 4b
5:  add x9, x28, #S_NHID
    strb w24, [x9, w21, uxtw]
    b 3b
7:  ; health last: its maximum depends on the effects
    GETF "AbsorptionAmount", 0, VT_ABSORB
    MOV32 w2, 0x41a00000
    CSTR x0, "Health"
    bl Lgetf
    str s0, [x19, #VT_HEALTH]
    mov x0, x19
    bl Lclampattrs
    LEAVE
; the two readers use the frame of _vit_nbt_read: NV at sp
Lgeti:
    stp x30, x2, [sp, #192]
    mov x2, x0
    mov x0, sp
    mov x1, x20
    bl _nbtr_get
    cbz w0, 1f
    mov x0, sp
    bl _nbtr_int
    ldr x30, [sp, #192]
    ret
1:  ldp x30, x0, [sp, #192]
    ret
Lgetf:
    stp x30, x2, [sp, #192]
    mov x2, x0
    mov x0, sp
    mov x1, x20
    bl _nbtr_get
    cbz w0, 1f
    mov x0, sp
    bl _nbtr_num
    fcvt s0, d0
    ldr x30, [sp, #192]
    ret
1:  ldp x30, x0, [sp, #192]
    fmov s0, w0
    ret

.include "statweak.inc"
.include "advweak.inc"
; raiders.s has it; the tests of this module link without
.section __TEXT,__fallback,regular,pure_instructions
    .globl _rdr_drink
    .weak_definition _rdr_drink
_rdr_drink:
    ret
    .globl _ov_totem                ; overlay.s
    .weak_definition _ov_totem
_ov_totem:
    ret
    .globl _ill_blocked
    .weak_definition _ill_blocked
_ill_blocked:
    mov w0, #0
    ret
    .globl _warden_disables
    .weak_definition _warden_disables
_warden_disables:
    mov w0, #0
    ret
    .globl _spear_of
    .weak_definition _spear_of
_spear_of:
    mov x0, #0
    ret
    .globl _bdl_is
    .weak_definition _bdl_is
_bdl_is:
    mov w0, #0
    ret
.text
.p2align 2
.include "attrweak.inc"

; Without wormhole.s nothing is hidden
.text
.globl _wh_unseen
.weak_definition _wh_unseen
.p2align 2
_wh_unseen:
    mov w0, #0
    ret
