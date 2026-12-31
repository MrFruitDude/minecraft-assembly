; Lightning: the bolt as an entity of type minecraft:lightning_bolt, what it does where it strikes, where the weather
; sends it, and its faces.
; From Horizon (reference/horizon/crates): hc = horizon-client/src, hr = horizon-client-render/src
;   hc/game/entities/lightning.rs   the strike, its fire, rods, damage and conversions
;   hc/mobs/conversion.rs           what a mob keeps that turns into another
;   hr/gfx/lightning.rs             the shape, from the bolt's seed
;
; _bolt_init(): after _al_init. Registers the entity type and sets _spawn_strike_fn.
; _bolt_spawn(LVL*, w1 1 = only to be seen and heard, d0 x, d1 y, d2 z) -> EN* or 0. /summon needs no call: a new entity of the
;   type sets itself up in its first tick.
; _bolt_frame(FP*, LVL*, w2 tick number, w3 render distance in chunks): after _sky_frame. Fills FP_BOLTS and FP_BOLTQUADS, and
;   ticks the bolts a server sent once for every new tick number.
; _bolt_mesh(x0 i64 seed, f32 *out): BOLT_QUADS * 4 corners of three floats, seen from the foot of the bolt
; _bolt_target(LVL*, w1 x, w2 z, i32 out[3]) -> 1, or 0 where nothing is loaded: where a bolt sent to that column strikes
; _bolt_channel(EN* trident, EN* victim or 1): Channeling of a thrown trident that has just hurt someone (projectile.s)
; _bolt_channel_rod(EN* trident, const RH* hit): and of one that meets a block, when that is a lightning rod
; _bolt_viewers(EN* bolt, EN* out[BOLT_VIEWERS]) -> w0 n: who was near it and not struck, 1 for the player
; _bolt_trap_fn: fn(LVL*, w1 x, w2 y, w3 z) or 0: puts down the horse of a skeleton trap. While nobody sets it there are no traps.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "blk.inc"
.include "sky.inc"

; An entity's own fields. In EN_DATA0 all start at 0
.set LB_STATE, EN_DATA0             ; u32 0 = its first tick is to come
.set LB_LIFE, EN_DATA0+4            ; i32
.set LB_FLASHES, EN_DATA0+8         ; i32
.set LB_VISUAL, EN_DATA0+12         ; u32 1 = neither fire nor damage
.set LB_SEED, EN_DATA0+16           ; i64 of its shape
.set LB_NDONE, EN_DATA0+24          ; u32
.set LB_FIRES, EN_DATA0+28          ; u32 blocks it set on fire
.set LB_CAUSE, EN_DATA0+32          ; u32 1 = from the player's own trident (LightningBolt.cause)
.set LB_DONE, EN_EXTRA              ; i32 ids of those that change only once for each bolt
.set MAXDONE, 20

; entity.s: _ent_g
.set G_TYPEFN, 64                   ; {tick, hurt, death}* per entity type
; hostile.s
.set HD_FLAGS, 288
.set HDF_CHARGED, 1
.set RSN_CONVERSION, 11
; passive.s
.set P_VAR, EN_DATA0+1
; explode.s: the player as explosions see it
.set XC_PLAYER, 32
.set XP_VT, 40

.set FLASH_TICKS, 2                 ; thunder_hit: self.flash
.set ROD_RANGE, 128
.set MAXHIT, 512
.set BOLT_VIEWERS, MAXHIT+1
.set MAXSTRUCK, 1024                ; a power of two
.set MAXBOLTS, 32                   ; drawn at once
.set BOLT_VERTS, BOLT_QUADS*4
.set BOLT_BYTES, BOLT_VERTS*12

.set I_TYPE, 0
.set I_THUNDER, 4
.set I_IMPACT, 8
.set I_MOOCONV, 12
.set I_DAMAGE, 16
.set I_RODS, 20
.set I_PIG, 24
.set I_ZPIG, 28
.set I_VILLAGER, 32
.set I_WITCH, 36
.set I_MOOSHROOM, 40
.set I_TURTLE, 44
.set I_CREEPER, 48
.set I_GOLEM, 52
.set I_SWORD, 56
.set I_SPEAR, 60
.set I_RADIUS, 64                   ; index of the rule fire_spread_radius_around_player
.set I_SPAWNMOBS, 68
.set I_LCG, 72                      ; u32 Level.randValue for the column of a strike
.set I_READY, 76
.set I_TRIDENT, 80                  ; its thunder
.set I_STAND, 84
.set I_SIZE, 88
; projectile.s: what a ray hit
.set RH_LOC, 0                      ; f64[3]
.set RH_POS, 24                     ; i32[3]

.zerofill __DATA,__bss,ids,I_SIZE,3
.zerofill __DATA,__bss,shown,MAXBOLTS*4,2   ; i32 ids of the bolts there are since the last tick
.zerofill __DATA,__bss,nshown,4,2
.zerofill __DATA,__bss,struck,MAXSTRUCK*8,3 ; {i32 bolt, i32 whom it struck}, the oldest go first (hitEntities)
.zerofill __DATA,__bss,nstruck,4,2
.zerofill __DATA,__bss,verts,MAXBOLTS*BOLT_BYTES,4
.globl _bolt_trap_fn
.zerofill __DATA,__common,_bolt_trap_fn,8,3
.data
.p2align 2
lasttick: .long -1

.section __TEXT,__const
.p2align 2
; rx, rz, lx, lz of the four sides
sides:  .float -1, -1,  1, -1
        .float  1, -1,  1,  1
        .float  1,  1, -1,  1
        .float -1,  1, -1, -1
.p2align 3
c_1em6: .double 1.0e-6
c_001:  .double 0.01
c_edge: .quad 0x3ee4f8b580000000    ; 1.0e-5f

.macro ID r, at
    adrp x\r, ids+\at@PAGE
    ldr w\r, [x\r, ids+\at@PAGEOFF]
.endm
.macro FK s, v                      ; an f32 that is no immediate. Clobbers w9
    ldr \s, 77f
    b 78f
    .p2align 2
77: .float \v
78:
.endm
.text

FN _bolt_init
    ADR x9, ids
    ldr w10, [x9, #I_READY]
    cbz w10, 1f
    ret
1:  ENTER
    ADR x19, ids
.macro FINDI fn, name, at
    CSTR x0, "minecraft:\name"
    bl \fn
    str w0, [x19, #\at]
.endm
    FINDI _ent_find, "lightning_bolt", I_TYPE
    FINDI _ent_find, "pig", I_PIG
    FINDI _ent_find, "zombified_piglin", I_ZPIG
    FINDI _ent_find, "villager", I_VILLAGER
    FINDI _ent_find, "witch", I_WITCH
    FINDI _ent_find, "mooshroom", I_MOOSHROOM
    FINDI _ent_find, "turtle", I_TURTLE
    FINDI _ent_find, "creeper", I_CREEPER
    FINDI _ent_find, "copper_golem", I_GOLEM
    FINDI _ent_find, "armor_stand", I_STAND
    FINDI _snd_find, "entity.lightning_bolt.thunder", I_THUNDER
    FINDI _snd_find, "entity.lightning_bolt.impact", I_IMPACT
    FINDI _snd_find, "entity.mooshroom.convert", I_MOOCONV
    FINDI _snd_find, "item.trident.thunder", I_TRIDENT
    FINDI _item_find, "golden_sword", I_SWORD
    FINDI _item_find, "golden_spear", I_SPEAR
    FINDI _rule_find, "fire_spread_radius_around_player", I_RADIUS
    FINDI _rule_find, "spawn_mobs", I_SPAWNMOBS
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:lightning_bolt"
    bl _reg_find
    str w0, [x19, #I_DAMAGE]
    mov w0, #0                      ; block tags
    CSTR x1, "minecraft:lightning_rods"
    bl _tag_find
    str w0, [x19, #I_RODS]
    bl _arc4random
    str w0, [x19, #I_LCG]
    ldr w0, [x19, #I_TYPE]
    tbnz w0, #31, 9f
    ADR x1, bolt_tick
    mov x2, #0
    mov x3, #0
    bl _ent_register
    ldr w0, [x19, #I_TYPE]          ; /summon reads it like one of a chunk. The pack says that none is saved
    mov x1, #0
    mov x2, #0
    mov w3, #0
    bl _entsave_register
    ADR x9, _spawn_strike_fn
    ADR x10, bolt_weather
    str x10, [x9]
    mov w9, #1
    str w9, [x19, #I_READY]
9:  LEAVE

FN _bolt_spawn
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    ID 1, I_TYPE
    bl _ent_spawn
    cbz x0, 1f
    ldr w9, [sp, #16]
    str w9, [x0, #LB_VISUAL]
1:  ldp x29, x30, [sp], #32
    ret

; ================================================================ its life

; bolt_tick(EN*): LightningBolt.tick. One a server sent (EF2_REMOTE) only flashes and sounds.
bolt_tick:
    ENTER
    mov x19, x0
    ldr x20, [x19, #EN_LEVEL]
    bl _ent_prev
    ldr w9, [x19, #EN_FLAGS]
    ubfx w22, w9, #8, #1            ; EF2_REMOTE
    ldr w21, [x19, #LB_VISUAL]
    orr w21, w21, w22               ; w21 harms nothing
    ldr w9, [x19, #LB_STATE]
    cbnz w9, 1f
    mov w9, #1                      ; the constructor: seed, then flashes
    str w9, [x19, #LB_STATE]
    mov w9, #2
    str w9, [x19, #LB_LIFE]
    add x0, x19, #EN_RNG
    bl _lr_long
    str x0, [x19, #LB_SEED]
    add x0, x19, #EN_RNG
    mov w1, #3
    bl _lr_bound
    add w0, w0, #1
    str w0, [x19, #LB_FLASHES]
1:  ldr w23, [x19, #LB_LIFE]
    cmp w23, #2
    b.ne 3f
    FK s8, 0.8
    ID 1, I_THUNDER
    MOV32 w9, 0x461c4000            ; 10000: heard everywhere
    fmov s3, w9
    bl Lsound
    fmov s8, #0.5
    ID 1, I_IMPACT
    fmov s3, #2.0
    bl Lsound
    cbnz w21, 2f
    ldr w9, [x20, #LVL_DIFFICULTY]
    cmp w9, #2                      ; only normal and hard light a fire with the strike itself
    b.lo 11f
    mov w1, #4
    bl Lfire
11: bl Lrod
2:  cbnz w22, 3f
    bl Lfoot
    mov x0, x20
    bl _blk_lightning               ; a skeleton trap's bolt cleans copper too
3:  sub w23, w23, #1
    str w23, [x19, #LB_LIFE]
    tbz w23, #31, 5f
    ldr w9, [x19, #LB_FLASHES]
    cbnz w9, 4f
    cbnz w22, 31f
    bl Ltriggers
31: mov x0, x19
    bl _ent_remove
    LEAVE
4:  add x0, x19, #EN_RNG
    mov w1, #10
    bl _lr_bound
    cmn w23, w0                     ; life < -random
    b.ge 9f
    ldr w9, [x19, #LB_FLASHES]
    sub w9, w9, #1
    str w9, [x19, #LB_FLASHES]
    mov w23, #1
    str w23, [x19, #LB_LIFE]
    add x0, x19, #EN_RNG
    bl _lr_long
    str x0, [x19, #LB_SEED]
    cbnz w21, 5f
    mov w1, #0
    bl Lfire
5:  mov w9, #FLASH_TICKS
    ADR x10, _sky_flash
    str w9, [x10]
    cbnz w21, 9f
    bl Lhit
9:  LEAVE

; Lsound(x19 EN*, w1 sound, s3 volume, s8 lowest pitch): the pitch is up to 0.2 higher
Lsound:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    str s3, [sp, #20]
    add x0, x19, #EN_RNG
    bl _lr_float
    FK s1, 0.2
    fmul s0, s0, s1
    fadd s4, s8, s0
    ldr w1, [sp, #16]
    ldr s3, [sp, #20]
    tbnz w1, #31, 1f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    mov x0, x20
    bl _lvl_sound
1:  ldp x29, x30, [sp], #32
    ret

; Lfoot(x19 EN*) -> w1 x, w2 y, w3 z of the block it struck: the one under a millionth less than its height. Leaf
Lfoot:
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    adrp x9, c_1em6@PAGE
    ldr d3, [x9, c_1em6@PAGEOFF]
    fsub d1, d1, d3
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    ret

; Lfire(x19 EN*, x20 LVL*, w1 sources besides the first): spawnFire. No draw is made where fire may not spread.
Lfire:
    BXENTER 64
    str x20, [x28, #BX_LVL]
    mov w24, w1
    ldp d8, d9, [x19, #EN_POS]
    ldr d10, [x19, #EN_POS+16]
    fcvtms w21, d8
    fcvtms w22, d9
    fcvtms w23, d10
    ; ServerLevel.canSpreadFireAround: -1 always, else a player nearer than that to the block
    ID 9, I_RADIUS
    tbnz w9, #31, 2f
    ADR x10, _sv_rules
    ldr w9, [x10, w9, uxtw #2]
    cmn w9, #1
    b.eq 2f
    bl Lplayer
    cbz x0, 9f
    ldp d0, d1, [x0]
    ldr d2, [x0, #16]
    scvtf d3, w21
    scvtf d4, w22
    scvtf d5, w23
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    scvtf d3, w9
    fmul d3, d3, d3
    fcmp d0, d3
    b.pl 9f
2:  stp w21, w22, [sp]              ; all places are drawn before the first burns
    str w23, [sp, #8]
    add x25, sp, #12
    mov w26, w24
3:  cbz w26, 5f
    mov w27, #0
4:  add x0, x19, #EN_RNG
    mov w1, #3
    bl _lr_bound
    sub w0, w0, #1
    ldr w9, [sp, w27, uxtw #2]
    add w0, w0, w9
    str w0, [x25], #4
    add w27, w27, #1
    cmp w27, #3
    b.ne 4b
    sub w26, w26, #1
    b 3b
5:  mov x25, sp
6:  ldp w1, w2, [x25]
    ldr w3, [x25, #8]
    add x25, x25, #12
    PK x26, w1, w2, w3
    GET x26
    BNSF w0, SF_AIR, 7f
    mov x0, x26
    bl _bx_inworld
    cbz w0, 7f
    mov x0, x26
    bl _bx_fireat
    mov w27, w0
    mov x0, x26
    mov w1, w27
    bl _bx_survive
    cbz w0, 7f
    UNP x26
    mov x0, x20
    mov w4, w27
    mov w5, #UPD_ALL
    bl _lvl_set
    tbnz w0, #31, 7f
    ldr w9, [x19, #LB_FIRES]
    add w9, w9, #1
    str w9, [x19, #LB_FIRES]
7:  subs w24, w24, #1
    b.pl 6b
9:  LEAVE

; Lplayer() -> x0 XP* of the living local player or 0; x1 VT*. Leaf, keeps w9
Lplayer:
    adrp x0, _xpl_cb@PAGE
    ldr x0, [x0, _xpl_cb@PAGEOFF]
    cbz x0, 1f
    ldr x0, [x0, #XC_PLAYER]
    cbz x0, 1f
    ldr x1, [x0, #XP_VT]
    cbz x1, 2f
    ldr s0, [x1, #VT_HEALTH]
    fcmp s0, #0.0
    b.gt 1f
2:  mov x0, #0
1:  ret

; Lrod(x19 EN*, x20 LVL*): LightningRodBlock.onLightningStrike: powered for 8 ticks, and sparks along it
Lrod:
    BXENTER
    str x20, [x28, #BX_LVL]
    bl Lfoot
    PK x21, w1, w2, w3
    GET x21
    mov w22, w0
    BLKOF w1, w22
    ID 0, I_RODS
    bl _tag_has
    cbz w0, 9f
    mov w23, w22
    SP w23, powered, #1
    UNP x21
    mov x0, x20
    mov w4, w23
    mov w5, #UPD_ALL
    bl _lvl_set
    mov x0, x21
    mov w1, w23
    mov w2, #8
    bl _bx_ltick
    mov x0, x21
    mov w1, w22
    bl _bx_rodupd
    GP w22, facing                  ; down up north south west east -> 1 y, 2 z, 0 x
    lsr w9, w0, #1
    cmp w9, #2
    csinc w5, wzr, w9, eq
    UNP x21
    mov w4, w3
    mov w3, w2
    mov w2, w1
    mov x0, x20
    mov w1, #3002
    bl _lvl_event
9:  LEAVE

; ================================================================ whom it hits

; Lonce(x19 bolt, w0 id) -> w0 1 the first time
Lonce:
    ldr w9, [x19, #LB_NDONE]
    add x10, x19, #LB_DONE
    mov w11, #0
1:  cmp w11, w9
    b.eq 2f
    ldr w12, [x10, w11, uxtw #2]
    add w11, w11, #1
    cmp w12, w0
    b.ne 1b
3:  mov w0, #0
    ret
2:  cmp w9, #MAXDONE                ; more than anyone gathers: those stay as they are
    b.hs 3b
    str w0, [x10, w9, uxtw #2]
    add w9, w9, #1
    str w9, [x19, #LB_NDONE]
    mov w0, #1
    ret

; Lhit(x19 EN*, x20 LVL*): thunder_hit: everything whose box reaches into the one 3 around, 3 below and 9 above the bolt
Lhit:
    ENTER 48+MAXHIT*8
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fmov d6, #3.0
    fmov d7, #9.0
    fsub d8, d0, d6
    fsub d9, d1, d6
    fsub d10, d2, d6
    fadd d11, d0, d6
    fadd d12, d1, d7
    fadd d13, d2, d6
    stp d8, d9, [sp]
    stp d10, d11, [sp, #16]
    stp d12, d13, [sp, #32]
    mov x0, x20
    mov x1, sp
    add x2, sp, #48
    mov w3, #MAXHIT
    bl _ent_in_box
    mov w24, w0
    ldr w9, [x19, #LB_CAUSE]
    cbz w9, 13f
    bl Lchanneled
13: add x23, sp, #48
1:  cbz w24, 2f
    sub w24, w24, #1
    ldr x22, [x23], #8
    cmp x22, x19
    b.eq 1b
    ldr w9, [x22, #EN_FLAGS]
    MOV32 w10, (EF2_REMOVED | EF2_REMOTE)
    tst w9, w10
    b.ne 1b
    ldr w0, [x19, #EN_ID]
    ldr w1, [x22, #EN_ID]
    bl Lwasstruck
    cbnz w0, 14f
    ldr w9, [x19, #EN_ID]
    ldr w10, [x22, #EN_ID]
    ADR x11, nstruck
    ldr w12, [x11]
    add w13, w12, #1
    str w13, [x11]
    and w12, w12, #MAXSTRUCK-1
    ADR x11, struck
    add x11, x11, x12, lsl #3
    stp w9, w10, [x11]
14: bl Lstruck
    b 1b
2:  bl Lplayer
    cbz x0, 9f
    mov x22, x1
    ldp d0, d1, [x0]                ; 0.6 wide, 1.8 high, whatever it does
    ldr d2, [x0, #16]
    FK s3, 0.3
    fcvt d3, s3
    FK s4, 1.8
    fcvt d4, s4
    fsub d5, d0, d3
    fcmp d5, d11
    b.pl 9f
    fadd d5, d0, d3
    fcmp d5, d8
    b.ls 9f
    fcmp d1, d12
    b.pl 9f
    fadd d5, d1, d4
    fcmp d5, d9
    b.ls 9f
    fsub d5, d2, d3
    fcmp d5, d13
    b.pl 9f
    fadd d5, d2, d3
    fcmp d5, d10
    b.ls 9f
    ldr w9, [x22, #VT_FIRE]
    adds w9, w9, #1
    str w9, [x22, #VT_FIRE]
    b.ne 3f
    mov x0, x22
    mov w1, #160
    bl _vit_ignite
3:  mov x0, x22
    ID 1, I_DAMAGE
    fmov s0, #5.0
    mov x2, #0
    bl _vit_hurt
9:  LEAVE

; Lchanneled(x19 bolt, x20 LVL*, w24 how many in the caller's list at sp + 48): channeled_lightning with the living mobs of the list.
; Before they are struck: a villager is a witch afterwards. The list as it is stays.
Lchanneled:
    add x0, sp, #48
    ENTER MAXHIT*8
    mov x21, x0
    mov w22, #0
    mov w23, #0
1:  cmp w22, w24
    b.eq 2f
    ldr x9, [x21, w22, uxtw #3]
    add w22, w22, #1
    ldr w10, [x9, #EN_FLAGS]
    MOV32 w11, (EF2_REMOVED | EF2_REMOTE)
    tst w10, w11
    b.ne 1b
    bl Lmob
    cmp w10, #0
    b.le 1b
    mov x10, sp
    str x9, [x10, w23, uxtw #3]
    add w23, w23, #1
    b 1b
2:  mov x0, sp
    mov w1, w23
    bl _adv_channeled
    LEAVE

; Lstruck(x19 bolt, x20 LVL*, x22 EN*): thunderHit of one entity
Lstruck:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w21, [x22, #EN_TYPE]
    ldr s0, [x22, #EN_MAXHP]
    fcmp s0, #0.0
    b.gt 1f
    ADR x9, _ent_g                  ; no mob: items burn, orbs and vehicles are hurt, nothing else notices
    ldr x9, [x9, #G_TYPEFN]
    mov w10, #24
    umaddl x9, w21, w10, x9
    ldr x9, [x9, #8]
    ADR x10, _itement_hurt
    cmp x9, x10
    b.eq 6f
    ADR x10, _orb_hurt
    cmp x9, x10
    b.eq 7f
    ADR x10, _veh_hurt
    cmp x9, x10
    b.eq 7f
    b 9f
1:  ldr s0, [x22, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 9f
    ldr w9, [x20, #LVL_DIFFICULTY]
    cbz w9, 3f
    ID 10, I_PIG
    cmp w21, w10
    b.ne 2f
    ID 1, I_ZPIG
    tbnz w1, #31, 3f
    bl Lconvert
    cbz x0, 3f
    mov x21, x0
    add x0, x22, #EN_RNG            ; pig_thunder_hit: the pig draws for the weapon
    mov w1, #20
    bl _lr_bound
    ID 1, I_SPEAR
    ID 9, I_SWORD
    cmp w0, #0
    csel w1, w1, w9, eq
    add x0, x21, #EN_EQUIP
    mov w2, #1
    bl _item_set
    b 8f
2:  ID 10, I_VILLAGER
    cmp w21, w10
    b.ne 3f
    ID 1, I_WITCH
    tbnz w1, #31, 3f
    bl Lconvert
    cbz x0, 3f
    mov x1, x20
    mov w2, #RSN_CONVERSION
    mov x3, #0
    bl _spawn_finalize_any
    b 8f
3:  ID 10, I_MOOSHROOM
    cmp w21, w10
    b.ne 4f
    ldr w0, [x22, #EN_ID]
    bl Lonce
    cbz w0, 9f
    bl Lvariant
    ldrb w10, [x9]
    cmp w10, #0
    cset w10, eq
    strb w10, [x9]
    ID 1, I_MOOCONV
    tbnz w1, #31, 9f
    ldp d0, d1, [x22, #EN_POS]
    ldr d2, [x22, #EN_POS+16]
    fmov s3, #2.0
    fmov s4, #1.0
    mov x0, x20
    bl _lvl_sound
    b 9f
4:  ID 10, I_TURTLE
    cmp w21, w10
    b.ne 5f
    MOV32 w9, 0x7f7fffff            ; Float.MAX_VALUE
    fmov s0, w9
    b 71f
5:  ID 10, I_CREEPER
    cmp w21, w10
    b.ne 51f
    ldr w9, [x22, #HD_FLAGS]
    orr w9, w9, #HDF_CHARGED
    str w9, [x22, #HD_FLAGS]
51: ID 10, I_GOLEM
    cmp w21, w10
    b.ne 6f
    ldr w0, [x22, #EN_ID]
    bl Lonce
    cbz w0, 6f
    bl Lvariant                     ; one step less oxidised
    ldrb w10, [x9]
    cmp w10, #0
    sub w10, w10, #1
    csel w10, w10, wzr, ne
    strb w10, [x9]
6:  ldr w9, [x22, #EN_FIRE]         ; Entity.thunderHit: 8 seconds of fire for what is one tick away from none
    adds w9, w9, #1
    mov w10, #160
    csel w9, w10, w9, eq
    str w9, [x22, #EN_FIRE]
7:  fmov s0, #5.0
71: mov x0, x22
    ID 1, I_DAMAGE
    mov x2, #0
    bl _ent_hurt
    b 9f
8:  mov x0, x22                     ; it is another one now
    bl _ent_remove
9:  ldp x29, x30, [sp], #16
    ret

; Lvariant(x22 EN*, w21 its type) -> x9 the byte with its variant: passive.s's for its own, else the first one
Lvariant:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, w21
    bl _passive_owns
    add x9, x22, #EN_DATA0
    add x10, x22, #P_VAR
    cmp w0, #0
    csel x9, x10, x9, ne
    ldp x29, x30, [sp], #16
    ret

; Lconvert(x20 LVL*, x22 EN* the old one, w1 the new type) -> x0 EN* or 0: ConversionType.SINGLE without equipment
Lconvert:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x20
    ldp d0, d1, [x22, #EN_POS]
    ldr d2, [x22, #EN_POS+16]
    bl _ent_spawn
    cbz x0, 9f
    ldr q0, [x22, #EN_YAW]          ; yaw, pitch, head, body; those of the last tick are the same
    str q0, [x0, #EN_YAW]
    str q0, [x0, #EN_PYAW]
    ldp d0, d1, [x22, #EN_VEL]
    ldr d2, [x22, #EN_VEL+16]
    stp d0, d1, [x0, #EN_VEL]
    str d2, [x0, #EN_VEL+16]
    ldr d0, [x22, #EN_FALL]
    str d0, [x0, #EN_FALL]
    ldr w9, [x22, #EN_HURTTIME]         ; the damage cooldown is not kept (mobs/conversion.rs common)
    str w9, [x0, #EN_HURTTIME]
    ldr w9, [x22, #EN_FLAGS]
    MOV32 w10, (EF2_GROUND | EF2_NOGRAV | EF2_BABY)
    and w9, w9, w10
    orr w9, w9, #EF2_PERSIST
    ldr w10, [x0, #EN_FLAGS]
    orr w9, w9, w10
    str w9, [x0, #EN_FLAGS]
    str x0, [sp, #-16]!
    mov x1, x0
    mov x0, x22
    bl _name_copy
    ldr x0, [sp], #16
9:  ldp x29, x30, [sp], #16
    ret

; ================================================================ where the weather sends it

; Lrodnear(x19 LVL*, w20 x, w21 y, w22 z, x23 out) -> w0 1: ServerLevel.findLightningRod: the nearest one within 128 blocks that is
; the highest block of its column; the bolt goes to the cell above. Of equally near ones the first by chunk x, chunk z, y, z, x.
Lrodnear:
    ENTER 16
    adrp x28, _bx@PAGE
    add x28, x28, _bx@PAGEOFF
    mov w24, #ROD_RANGE*ROD_RANGE+1     ; best distance so far
    str wzr, [sp]                       ; found
    str wzr, [sp, #4]                   ; the last block asked about, and what it was
    str wzr, [sp, #8]
    sub w25, w20, #ROD_RANGE
    asr w25, w25, #4
1:  sub w26, w22, #ROD_RANGE
    asr w26, w26, #4
2:  mov x0, x19
    mov w1, w25
    mov w2, w26
    bl _lvl_chunk
    cbz x0, 7f
    mov x27, x0
    ldr w9, [x27, #CH_STATE]
    cmp w9, #CS_GENERATED
    b.lo 7f
    mov w15, #0                         ; column
    mov w14, #-1                        ; place in the chunk of the best one here
    ; the highest block that is not air. CH_HEIGHT leaves out what dims no light, rods too: they are at it or above
3:  add x9, x27, #CH_HEIGHT
    ldrsh w13, [x9, w15, uxtw #1]
    ldr w10, [x27, #CH_MAXY]
    ldr w11, [x19, #LVL_MINY]
    sub w12, w10, w11
    lsl w12, w12, #8
    orr w12, w12, w15
    add x11, x27, #CH_BLOCKS
31: cmp w10, w13
    b.le 6f
    sub w10, w10, #1
    sub w12, w12, #256
    ldrh w9, [x11, w12, uxtw #1]
    cbz w9, 31b
    BNSF w9, SF_AIR, 32f
    b 31b
32: add w10, w10, #1
    BLKOF w1, w9
    ldp w9, w0, [sp, #4]
    cmp w1, w9
    b.eq 4f
    str w1, [sp, #4]
    ID 0, I_RODS
    bl Ltaghas
    str w0, [sp, #8]
4:  cbz w0, 6f
    sub w10, w10, #1                    ; its y
    and w0, w15, #15
    add w0, w0, w25, lsl #4
    lsr w1, w15, #4
    add w1, w1, w26, lsl #4
    sub w9, w0, w20
    sub w11, w10, w21
    sub w13, w1, w22
    smull x9, w9, w9
    smaddl x9, w11, w11, x9
    smaddl x9, w13, w13, x9
    cmp x9, x24
    b.hi 6f
    b.lo 5f
    cmp w12, w14                        ; as near as the best: an earlier chunk's stays, here the lower place counts
    b.hs 6f
    cmn w14, #1
    b.eq 6f
5:  mov w24, w9
    mov w14, w12
    add w10, w10, #1
    stp w0, w10, [x23]
    str w1, [x23, #8]
    mov w9, #1
    str w9, [sp]
6:  add w15, w15, #1
    cmp w15, #256
    b.ne 3b
7:  add w26, w26, #1
    add w9, w22, #ROD_RANGE
    cmp w26, w9, asr #4
    b.le 2b
    add w25, w25, #1
    add w9, w20, #ROD_RANGE
    cmp w25, w9, asr #4
    b.le 1b
    ldr w0, [sp]
    LEAVE
; Ltaghas: _tag_has that keeps w10, w12, w14, w15
Ltaghas:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp w10, w12, [sp, #16]
    stp w14, w15, [sp, #24]
    bl _tag_has
    ldp w10, w12, [sp, #16]
    ldp w14, w15, [sp, #24]
    ldp x29, x30, [sp], #48
    ret

; findLightningTargetAround: the nearest rod, else someone alive under the open sky within 3 blocks of the column, else its top
.set T_BOX, 0
.set T_ENTS, 48
.set T_POS, T_ENTS+MAXHIT*8
FN _bolt_target
    ENTER T_POS+(MAXHIT+4)*12
    mov x19, x0
    mov w20, w1
    mov w22, w2
    mov x23, x3
    mov w2, w22
    bl _lvl_loaded
    cbz w0, 9f
    mov x0, x19
    mov w1, w20
    mov w2, w22
    bl _lvl_height
    mov w21, w0
    bl Lrodnear
    cbnz w0, 8f
    sub w9, w20, #3
    scvtf d8, w9
    sub w9, w21, #3
    scvtf d9, w9
    sub w9, w22, #3
    scvtf d10, w9
    add w9, w20, #4
    scvtf d11, w9
    ldp w9, w10, [x19, #LVL_MINY]
    add w9, w9, w10
    add w9, w9, #4                  ; the highest block + 5
    scvtf d12, w9
    add w9, w22, #4
    scvtf d13, w9
    stp d8, d9, [sp]
    stp d10, d11, [sp, #16]
    stp d12, d13, [sp, #32]
    mov x0, x19
    mov x1, sp
    add x2, sp, #T_ENTS
    mov w3, #MAXHIT
    bl _ent_in_box
    mov w24, w0
    add x25, sp, #T_ENTS
    add x26, sp, #T_POS&~4095
    add x26, x26, #T_POS&4095
    mov w27, #0
1:  cbz w24, 2f
    sub w24, w24, #1
    ldr x9, [x25], #8
    ldr s0, [x9, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 1b
    ldr s0, [x9, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 1b
    ldp d0, d1, [x9, #EN_POS]
    ldr d2, [x9, #EN_POS+16]
    bl Lopen
    b 1b
2:  bl Lplayer
    cbz x0, 3f
    ldp d0, d1, [x0]
    ldr d2, [x0, #16]
    ldp s3, s4, [x0, #24]           ; XP_WIDTH, XP_HEIGHT
    fcvt d3, s3
    fmov d5, #0.5
    fmul d3, d3, d5
    fcvt d4, s4
    fsub d5, d0, d3
    fcmp d5, d11
    b.pl 3f
    fadd d5, d0, d3
    fcmp d5, d8
    b.ls 3f
    fcmp d1, d12
    b.pl 3f
    fadd d5, d1, d4
    fcmp d5, d9
    b.ls 3f
    fsub d5, d2, d3
    fcmp d5, d13
    b.pl 3f
    fadd d5, d2, d3
    fcmp d5, d10
    b.ls 3f
    bl Lopen
3:  cbz w27, 4f
    add x0, x19, #LVL_RNG
    mov w1, w27
    bl _lr_bound
    mov w9, #12
    umaddl x9, w0, w9, x26
    ldr x10, [x9]
    str x10, [x23]
    ldr w10, [x9, #8]
    str w10, [x23, #8]
    b 8f
4:  stp w20, w21, [x23]
    str w22, [x23, #8]
8:  mov w0, #1
9:  LEAVE
; Lopen(x19 LVL*, d0-d2 feet, x26 list, w27 its length): joins the list with its block when full sky light is there
Lopen:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    mov x0, x19
    bl _lvl_light
    lsr w0, w0, #4
    cmp w0, #15
    b.ne 1f
    mov w9, #12
    umaddl x9, w27, w9, x26
    ldr x10, [sp, #16]
    str x10, [x9]
    ldr w10, [sp, #24]
    str w10, [x9, #8]
    add w27, w27, #1
1:  ldp x29, x30, [sp], #32
    ret

; ================================================================ a trident with Channeling

; Lchanneler(x0 EN* trident) -> w0 1 when the player threw it and it is enchanted. x19 = the trident, x20 = its LVL*
Lchanneler:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x19, x0
    ldr x20, [x19, #EN_LEVEL]
    ldr w9, [x19, #EN_OWNER]
    mov w0, #0
    cbz w9, 1f
    ADR x10, _xpl_player_id
    ldr w10, [x10]
    cmp w9, w10
    b.ne 1f
    add x0, x19, #EN_STACK
    CSTR x1, "minecraft:channeling"
    bl _item_ench_level
    cmp w0, #0
    cset w0, gt
1:  ldp x29, x30, [sp], #16
    ret

; Lchannel(x20 LVL*, d0-d2 where): channel_lightning: in a thunderstorm and under the open sky a bolt and the trident's thunder
Lchannel:
    ENTER
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    mov x0, x20
    bl _wx_can
    cbz w0, 9f
    ldr s0, [x20, #LVL_THUNDER]
    FK s1, 0.9
    fcmp s0, s1
    b.le 9f
    mov x0, x20
    fcvtms w1, d8
    fcvtms w2, d9
    fcvtms w3, d10
    bl _lvl_light
    lsr w0, w0, #4
    cmp w0, #15
    b.ne 9f
    mov x0, x20
    mov w1, #0
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _bolt_spawn
    cbz x0, 9f
    mov w9, #1
    str w9, [x0, #LB_CAUSE]
    ID 1, I_TRIDENT
    tbnz w1, #31, 9f
    mov x0, x20
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    fmov s3, #5.0
    fmov s4, #1.0
    bl _lvl_sound
9:  LEAVE

FN _bolt_channel
    ENTER
    mov x21, x1
    cmp x21, #1
    b.ls 9f
    mov x9, x21                     ; mobs only; the blow may have killed it
    bl Lmob
    tbnz w10, #31, 9f
    bl Lchanneler
    cbz w0, 9f
    ldp d0, d1, [x21, #EN_POS]
    ldr d2, [x21, #EN_POS+16]
    bl Lchannel
9:  LEAVE

FN _bolt_channel_rod
    ENTER
    mov x21, x1
    bl Lchanneler
    cbz w0, 9f
    adrp x28, _bx@PAGE
    add x28, x28, _bx@PAGEOFF
    mov x0, x20
    ldp w1, w2, [x21, #RH_POS]
    ldr w3, [x21, #RH_POS+8]
    bl _lvl_get
    BLKOF w1, w0
    ID 0, I_RODS
    bl _tag_has
    cbz w0, 9f
    adrp x9, c_edge@PAGE            ; BlockPos.clampLocationWithin
    ldr d3, [x9, c_edge@PAGEOFF]
    fmov d4, #1.0
.irp k, 0, 1, 2
    ldr d\k, [x21, #RH_LOC+8*\k]
    ldr w9, [x21, #RH_POS+4*\k]
    scvtf d5, w9
    fadd d6, d5, d3
    fadd d7, d5, d4
    fsub d7, d7, d3
    fmaxnm d\k, d\k, d6
    fminnm d\k, d\k, d7
.endr
    bl Lchannel
9:  LEAVE

; ================================================================ what the advancements hear

; Lmob(x9 EN*) -> w10 1 a living mob, 0 no longer one, -1 something else; an armor stand is something else, as in Horizon. Leaf, w11, s0
Lmob:
    ldr s0, [x9, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 1f
    ldr w10, [x9, #EN_TYPE]
    ID 11, I_STAND
    cmp w10, w11
    b.eq 1f
    ldr s0, [x9, #EN_HEALTH]
    fcmp s0, #0.0
    cset w10, gt
    ret
1:  mov w10, #-1
    ret

; Lwasstruck(w0 bolt's id, w1 whose id) -> w0 1 if it struck that one. Leaf, x9-x12
Lwasstruck:
    ADR x9, struck
    mov w10, #MAXSTRUCK
    orr x11, x0, x1, lsl #32
    mov w0, #0
1:  ldr x12, [x9], #8
    cmp x12, x11
    b.eq 2f
    subs w10, w10, #1
    b.ne 1b
    ret
2:  mov w0, #1
    ret

; Lnear(x19 bolt, d0-d2 a place, d3 around, d4 down, d5 up) -> flags ls when it is in there, edges too. d6, d7
Lnear:
    ldp d6, d7, [x19, #EN_POS]
    fabd d6, d0, d6
    fcmp d6, d3
    b.hi 1f
    ldr d6, [x19, #EN_POS+16]
    fabd d6, d2, d6
    fcmp d6, d3
    b.hi 1f
    fsub d6, d7, d4
    fcmp d6, d1
    b.hi 1f
    fadd d6, d7, d5
    fcmp d1, d6
1:  ret

; in_viewer_box: 15 around, 15 down, 21 up, by the feet: living mobs, items, the player. The player counts as struck by place.
FN _bolt_viewers
    ENTER 48
    mov x19, x0
    mov x20, x1
    mov w21, #0                     ; how many so far
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fmov d6, #16.0                  ; the boxes in reach; the feet decide below
    fmov d7, #22.0
    fsub d3, d0, d6
    fsub d4, d1, d6
    fsub d5, d2, d6
    stp d3, d4, [sp]
    fadd d3, d0, d6
    stp d5, d3, [sp, #16]
    fadd d4, d1, d7
    fadd d5, d2, d6
    stp d4, d5, [sp, #32]
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    mov x2, x20
    mov w3, #MAXHIT
    bl _ent_in_box
    mov w24, w0
    mov x23, x20
1:  cbz w24, 3f
    sub w24, w24, #1
    ldr x22, [x23], #8
    ldr w9, [x22, #EN_FLAGS]
    MOV32 w10, (EF2_REMOVED | EF2_REMOTE)
    tst w9, w10
    b.ne 1b
    mov x9, x22
    bl Lmob
    cbz w10, 1b
    tbz w10, #31, 12f
    ADR x9, _ent_g                  ; no mob: only an item will do
    ldr x9, [x9, #G_TYPEFN]
    ldr w10, [x22, #EN_TYPE]
    mov w11, #24
    umaddl x9, w10, w11, x9
    ldr x9, [x9, #8]
    ADR x10, _itement_hurt
    cmp x9, x10
    b.ne 1b
12: ldp d0, d1, [x22, #EN_POS]
    ldr d2, [x22, #EN_POS+16]
    fmov d3, #15.0
    fmov d4, #15.0
    fmov d5, #21.0
    bl Lnear
    b.hi 1b
    ldr w0, [x19, #EN_ID]
    ldr w1, [x22, #EN_ID]
    bl Lwasstruck
    cbnz w0, 1b
    str x22, [x20, w21, uxtw #3]    ; never ahead of what is still to be read
    add w21, w21, #1
    b 1b
3:  bl Lplayer
    cbz x0, 9f
    ldp d0, d1, [x0]
    ldr d2, [x0, #16]
    fmov d3, #15.0
    fmov d4, #15.0
    fmov d5, #21.0
    bl Lnear
    b.hi 9f
    fmov d3, #3.0
    fmov d4, #3.0
    fmov d5, #9.0
    bl Lnear
    b.ls 9f
    mov x9, #1
    str x9, [x20, w21, uxtw #3]
    add w21, w21, #1
9:  mov w0, w21
    LEAVE

; Ltriggers(x19 bolt): lightning_strike_triggers, when the bolt is over: for a player less than 256 blocks away, a dead one too
Ltriggers:
    ENTER BOLT_VIEWERS*8+8
    adrp x9, _xpl_cb@PAGE
    ldr x9, [x9, _xpl_cb@PAGEOFF]
    cbz x9, 9f
    ldr x9, [x9, #XC_PLAYER]
    cbz x9, 9f
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    mov w9, #65536                  ; 256 squared
    scvtf d1, w9
    fcmp d0, d1
    b.pl 9f
    mov x0, x19
    mov x1, sp
    bl _bolt_viewers
    mov w3, w0
    mov x0, x19
    ldr w1, [x19, #LB_FIRES]
    mov x2, sp
    bl _adv_bolt
9:  LEAVE

; bolt_weather(LVL*, w1 chunk x, w2 chunk z): the rest of ServerLevel.tickThunder once its chance has come up (_spawn_strike_fn)
bolt_weather:
    BXENTER 16
    mov x19, x0
    lsl w20, w1, #4
    lsl w21, w2, #4
    ADR x9, ids                     ; Level.getBlockRandomPos, a sequence of our own
    ldr w10, [x9, #I_LCG]
    add w10, w10, w10, lsl #1
    MOV32 w11, 1013904223
    add w10, w10, w11
    str w10, [x9, #I_LCG]
    asr w10, w10, #2
    and w11, w10, #15
    add w1, w20, w11
    ubfx w11, w10, #8, #4
    add w2, w21, w11
    mov x3, sp
    bl _bolt_target
    cbz w0, 9f
    ldp w20, w21, [sp]
    ldr w22, [sp, #8]
    PK x23, w20, w21, w22
    str x19, [x28, #BX_LVL]
    mov x0, x23
    bl _bx_rainat                   ; no rain, no thunder: deserts, snow
    cbz w0, 9f
    mov w24, #0                     ; a trap
    ID 9, I_SPAWNMOBS
    tbnz w9, #31, 2f
    ADR x10, _sv_rules
    ldr w9, [x10, w9, uxtw #2]
    cbz w9, 2f
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _spawn_difficulty
    fcvt d8, s0
    add x0, x19, #LVL_RNG
    bl _lr_double
    adrp x9, c_001@PAGE
    ldr d1, [x9, c_001@PAGEOFF]
    fmul d8, d8, d1
    fcmp d0, d8
    b.pl 2f
    GETI x23, DD
    BLKOF w1, w0
    ID 0, I_RODS
    bl _tag_has
    cbnz w0, 2f
    adrp x9, _bolt_trap_fn@PAGE
    ldr x9, [x9, _bolt_trap_fn@PAGEOFF]
    cbz x9, 2f
    mov w24, #1
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    blr x9
2:  scvtf d0, w20
    scvtf d1, w21
    scvtf d2, w22
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    mov x0, x19
    mov w1, w24
    bl _bolt_spawn
9:  LEAVE

; ================================================================ its shape

; LightningBoltRenderer.submit: 4 layers, each the trunk of 8 pieces and two branches of 3, each piece four sides
.set M_RND, 0                       ; LR
.set M_X, 32                        ; f32[8]
.set M_Z, 64
FN _bolt_mesh
    ENTER 96
    mov x26, x0
    mov x20, x1
    mov x1, x26
    mov x0, sp
    bl _lr_seed
    movi d12, #0
    movi d13, #0
    mov w19, #7
1:  add x9, sp, #M_X
    str s12, [x9, w19, uxtw #2]
    add x9, sp, #M_Z
    str s13, [x9, w19, uxtw #2]
    mov w25, #11
    bl Lstep
    fadd s12, s12, s0
    bl Lstep
    fadd s13, s13, s0
    subs w19, w19, #1
    b.pl 1b
    mov w21, #0                     ; layer
2:  mov x1, x26
    mov x0, sp
    bl _lr_seed
    mov w22, #0                     ; branch
3:  mov w9, #7
    sub w23, w9, w22                ; piece, from the top down
    sub w24, w23, #2
    cmp w22, #0
    csel w24, wzr, w24, eq          ; the last one
    mov w9, #31
    mov w10, #11
    csel w25, w10, w9, eq
    add x9, sp, #M_X
    ldr s8, [x9, w23, uxtw #2]
    fsub s8, s8, s12
    add x9, sp, #M_Z
    ldr s9, [x9, w23, uxtw #2]
    fsub s9, s9, s13
4:  fmov s10, s8                    ; the upper end is where the last piece ended
    fmov s11, s9
    bl Lstep
    fadd s8, s8, s0
    bl Lstep
    fadd s9, s9, s0
    FK s2, 0.1
    FK s1, 0.2
    ucvtf s0, w21
    fmul s0, s0, s1
    fadd s14, s2, s0                ; half as wide at the top
    fmov s15, s14                   ; and at the bottom
    cbnz w22, 5f
    fmov s3, #1.0
    ucvtf s0, w23
    fmul s1, s0, s2
    fadd s1, s1, s3
    fmul s14, s14, s1
    fsub s0, s0, s3
    fmul s1, s0, s2
    fadd s1, s1, s3
    fmul s15, s15, s1
5:  lsl w9, w23, #4
    ucvtf s4, w9                    ; y
    fmov s5, #16.0
    fadd s5, s4, s5
    ADR x9, sides
    mov w10, #4
6:  ldp s16, s17, [x9], #16         ; rx, rz
    ldp s18, s19, [x9, #-8]         ; lx, lz
    fmul s0, s16, s15
    fadd s0, s8, s0
    fmul s1, s17, s15
    fadd s1, s9, s1
    stp s0, s4, [x20]
    str s1, [x20, #8]
    fmul s0, s16, s14
    fadd s0, s10, s0
    fmul s1, s17, s14
    fadd s1, s11, s1
    stp s0, s5, [x20, #12]
    str s1, [x20, #20]
    fmul s0, s18, s14
    fadd s0, s10, s0
    fmul s1, s19, s14
    fadd s1, s11, s1
    stp s0, s5, [x20, #24]
    str s1, [x20, #32]
    fmul s0, s18, s15
    fadd s0, s8, s0
    fmul s1, s19, s15
    fadd s1, s9, s1
    stp s0, s4, [x20, #36]
    str s1, [x20, #44]
    add x20, x20, #48
    subs w10, w10, #1
    b.ne 6b
    sub w23, w23, #1
    cmp w23, w24
    b.ge 4b
    add w22, w22, #1
    cmp w22, #3
    b.ne 3b
    add w21, w21, #1
    cmp w21, #4
    b.ne 2b
    LEAVE
; Lstep(w25 spread, the LR at the caller's sp) -> s0 random * spread - spread / 2, whole
Lstep:
    mov x0, sp
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, w25
    bl _lr_bound
    sub w0, w0, w25, lsr #1
    scvtf s0, w0
    ldp x29, x30, [sp], #16
    ret

; Lcollect(EN*, ctx): bolts into shown; those of a server get their tick here, for remote.s and play.s move only what moves
Lcollect:
    ldr w9, [x0, #EN_TYPE]
    ID 10, I_TYPE
    cmp w9, w10
    b.eq 1f
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr w9, [x0, #EN_ID]
    str w9, [sp, #16]
    ldr w10, [x0, #EN_FLAGS]
    tbz w10, #8, 2f                 ; EF2_REMOTE
    bl bolt_tick
    ldr w0, [sp, #16]
    bl _ent_by_id
    cbz x0, 9f
2:  ADR x9, nshown
    ldr w10, [x9]
    cmp w10, #MAXBOLTS
    b.hs 9f
    add w11, w10, #1
    str w11, [x9]
    ADR x9, shown
    ldr w11, [sp, #16]
    str w11, [x9, w10, uxtw #2]
9:  ldp x29, x30, [sp], #32
    ret

FN _bolt_frame
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w3
    str wzr, [x19, #FP_BOLTQUADS]
    ADR x9, lasttick
    ldr w10, [x9]
    cmp w10, w2
    b.eq 1f
    str w2, [x9]
    ADR x9, nshown
    str wzr, [x9]
    ID 9, I_READY
    cbz w9, 9f
    mov x0, x20
    ADR x1, Lcollect
    mov x2, #0
    bl _ent_each
1:  ADR x9, nshown
    ldr w22, [x9]
    cbz w22, 9f
    ; shouldRenderAtSqrDistance: 64 blocks times the view scale (gfx: render distance / 8, 1 to 2.5, times the option)
    CSTR x0, "entityDistanceScaling"
    bl _cl_opt_d
    fcvt s0, d0
    fcvt d0, s0
    scvtf d1, w21
    fmov d2, #8.0
    fdiv d1, d1, d2
    fmov d2, #1.0
    fmaxnm d1, d1, d2
    fmov d2, #2.5
    fminnm d1, d1, d2
    fmul d0, d1, d0
    mov w9, #64
    scvtf d1, w9
    fmul d0, d1, d0
    fmul d8, d0, d0
    ADR x23, shown
    ADR x24, verts
    mov w25, #0
2:  cbz w22, 6f
    sub w22, w22, #1
    ldr w0, [x23], #4
    bl _ent_by_id
    cbz x0, 2b
    ldr w9, [x0, #EN_TYPE]
    ID 10, I_TYPE
    cmp w9, w10
    b.ne 2b
    ldr w9, [x0, #LB_STATE]         ; before its first tick it has no shape
    cbz w9, 2b
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    ldp d3, d4, [x19, #FP_CAMX]
    ldr d5, [x19, #FP_CAMX+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d3, d0, d0
    fmul d4, d1, d1
    fmul d5, d2, d2
    fadd d3, d3, d4
    fadd d3, d3, d5
    fcmp d3, d8
    b.pl 2b
    fcvt s9, d0
    fcvt s10, d1
    fcvt s11, d2
    ldr x0, [x0, #LB_SEED]
    mov x1, x24
    bl _bolt_mesh
    mov w9, #BOLT_VERTS
3:  ldp s0, s1, [x24]
    ldr s2, [x24, #8]
    fadd s0, s9, s0
    fadd s1, s10, s1
    fadd s2, s11, s2
    stp s0, s1, [x24]
    str s2, [x24, #8]
    add x24, x24, #12
    subs w9, w9, #1
    b.ne 3b
    add w25, w25, #BOLT_QUADS
    b 2b
6:  ADR x9, verts
    str x9, [x19, #FP_BOLTS]
    str w25, [x19, #FP_BOLTQUADS]
9:  LEAVE
.include "advweak.inc"
