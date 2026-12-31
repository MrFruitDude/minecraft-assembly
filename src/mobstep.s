; What mobs sound like when they move: footsteps, strokes in water and the chime of amethyst. Main thread only.
; Ported from reference/horizon/crates/horizon-client/src/mobs: living.rs (movement_emission, next_step,
; amethyst_step_chime), ai/step.rs (inherited_step_sound), ai.rs (movement_sounds, swim_sound), equine.rs (play_step,
; swim_volume, skeleton_horse_swim_sound). The game events of steps are sculk.s's.
;
;   _mob_step(EN*)      from _ent_move, once the mob has moved (E_MOVED) and before the block under it slows it. A stroke
;                       draws two numbers of the mob's own random, so it belongs exactly there
;
; State: the two words E_STEPD (how far it walked) and E_STEPN (when the next step is due, 0 = the first metre) of the
; entity. The gallop and the chime are kept for the last few that needed them.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"

.set E_STEPD, 1004                      ; f32 moveDist
.set E_STEPN, 1020                      ; f32 nextStep, 0 for 1.0
.set PV_VEHICLE, 148                    ; aicore.s
.set K_STEP, 3                          ; passive.s
.set LDF_A, 0x2000                      ; animal_land.s: a sulfur cube with a block inside

; a row per entity type
.set R_KIND, 0                          ; u32 SK_*, and R_EVENTS
.set R_SND, 4                           ; i32 its own step
.set R_VOL, 8                           ; f32
.set R_STRIDE, 12                       ; f32 0 = the next whole metre
.set R_SWIM, 16                         ; i32
.set R_SND2, 20                         ; i32 the other one: a baby's, on sand, in lava
.set R_SIZE, 24
.set MAXTYPES, 256
.set R_EVENTS, 256                      ; only sculk hears it: a bat, a squid, a guardian
.set SK_BLOCK, 0                        ; what the block sounds like
.set SK_OWN, 1
.set SK_NONE, 2                         ; playStepSound is empty
.set SK_FARM, 3                         ; passive.s knows, by its voice
.set SK_HORSE, 4
.set SK_SAND, 5                         ; a camel
.set SK_LAVA, 6                         ; a strider
.set SK_COPPER, 7                       ; by its weathering
.set SK_YOUNG, 8                        ; a turtle
.set SK_CUBE, 9                         ; a sulfur cube, silent with a block inside
.set SK_STILL, 10                       ; emits nothing at all: a shulker

.zerofill __DATA,__bss,rows,MAXTYPES*R_SIZE,4
.zerofill __DATA,__bss,ready,4,2
.zerofill __DATA,__bss,gallop,8,3       ; {i32 the ridden horse, i32 steps}
; What of it is the player's: {address, bytes}, ended by 0, for serve.s (docs/seat.txt)
.section __DATA,__const
.p2align 3
.globl _mobstep_seat
_mobstep_seat:
    .quad gallop, 8
    .quad 0
.set CH_N, 8                            ; mobs on amethyst at a time
.zerofill __DATA,__bss,chimes,CH_N*16,3 ; {i32 entity, i32 tick of the last chime, f32 intensity, -}
.zerofill __DATA,__bss,chnext,4,2

.section __DATA,__const
.p2align 3
.macro STEP type, kind, snd="", vol=0x3e19999a, stride=0, snd2=""
    .section __TEXT,__cstring,cstring_literals
Lst\@: .asciz "minecraft:\type"
.ifnb \snd
Lsn\@: .asciz "minecraft:entity.\snd"
.endif
.ifnb \snd2
Lsm\@: .asciz "minecraft:entity.\snd2"
.endif
    .section __DATA,__const
    .quad Lst\@
.ifnb \snd
    .quad Lsn\@
.else
    .quad 0
.endif
.ifnb \snd2
    .quad Lsm\@
.else
    .quad 0
.endif
    .long \kind, \vol, \stride, 0
.endm
.set T_SIZE, 40
table:
.irp n, allay, bee, cod, salmon, tropical_fish, pufferfish, tadpole, happy_ghast, nautilus, zombie_nautilus
    STEP \n, SK_NONE
.endr
.irp n, armadillo, frog, goat, panda, parrot, polar_bear, sniffer, creaking, hoglin, zoglin, piglin, piglin_brute, ravager, skeleton, stray, bogged, parched, wither_skeleton, spider, zombie, husk, drowned, frostbite, zombie_villager, llama
    STEP \n, SK_OWN, \n\().step
.endr
    STEP trader_llama, SK_OWN, llama.step
    STEP cave_spider, SK_OWN, spider.step
    STEP zombified_piglin, SK_OWN, zombie.step
    STEP mooshroom, SK_OWN, cow.step
    STEP silverfish, SK_OWN | R_EVENTS, silverfish.step
    STEP endermite, SK_OWN | R_EVENTS, endermite.step
.irp n, bat, squid, glow_squid, guardian, elder_guardian, breeze
    STEP \n, SK_BLOCK | R_EVENTS
.endr
.irp n, chicken, cow, pig, wolf, sheep
    STEP \n, SK_FARM, \n\().step
.endr
.irp n, horse, donkey, mule, skeleton_horse, zombie_horse
    STEP \n, SK_HORSE
.endr
    STEP turtle, SK_YOUNG, turtle.shamble, 0x3e19999a, 0x3e19999a, turtle.shamble_baby
    STEP camel, SK_SAND, camel.step, 0x3f800000, 0, camel.step_sand
    STEP camel_husk, SK_SAND, camel_husk.step, 0x3ecccccd, 0, camel_husk.step_sand
    STEP iron_golem, SK_OWN, iron_golem.step, 0x3f800000
    STEP copper_golem, SK_COPPER, copper_golem.step, 0x3f800000
    STEP strider, SK_LAVA, strider.step, 0x3f800000, 0x3f19999a, strider.step_lava
    STEP warden, SK_OWN, warden.step, 0x41200000, 0x3f0ccccd
    STEP sulfur_cube, SK_CUBE
    STEP shulker, SK_STILL
    .quad 0
.macro SWIM snd, types:vararg
    .irp t, \types
    .section __TEXT,__cstring,cstring_literals
Lsw\@\t: .asciz "minecraft:\t"
Lss\@\t: .asciz "minecraft:entity.\snd\().swim"
    .section __DATA,__const
    .quad Lsw\@\t, Lss\@\t
    .endr
.endm
swims:
    SWIM drowned, drowned
    SWIM axolotl, axolotl
    SWIM dolphin, dolphin
    SWIM fish, cod, salmon, tropical_fish, pufferfish, tadpole
    SWIM nautilus, nautilus
    SWIM zombie_nautilus, zombie_nautilus
    SWIM turtle, turtle
    SWIM skeleton_horse, skeleton_horse
    SWIM hostile, zombie, husk, frostbite, zombie_villager, zombified_piglin, giant, skeleton, stray, bogged, parched, wither_skeleton
    SWIM hostile, creeper, spider, cave_spider, enderman, endermite, silverfish, witch, pillager, vindicator, evoker, illusioner
    SWIM hostile, ravager, vex, piglin, piglin_brute, zoglin, hoglin, blaze, guardian, elder_guardian, breeze, creaking, warden, wither
    .quad 0
; single sounds
names:
.irp n, entity.baby_nautilus.swim, entity.skeleton_horse.step_water, entity.skeleton_horse.gallop_water, entity.horse.gallop, entity.horse.breathe, entity.baby_horse.breathe, entity.horse.step_wood, entity.horse.step, entity.baby_horse.step, entity.copper_golem_weathered.step, entity.copper_golem_oxidized.step, block.amethyst_block.chime
    .section __TEXT,__cstring,cstring_literals
9: .asciz "minecraft:\n"
    .section __DATA,__const
    .quad 9b
.endr
    .quad 0
.set N_BABYNAUT, 0
.set N_STEPWATER, 4
.set N_GALLOPWATER, 8
.set N_GALLOP, 12
.set N_BREATHE, 16
.set N_BREATHEBABY, 20
.set N_WOOD, 24
.set N_STEP, 28
.set N_STEPBABY, 32
.set N_WEATHERED, 36
.set N_OXIDIZED, 40
.set N_CHIME, 44
.zerofill __DATA,__bss,snds,64,3
.zerofill __DATA,__bss,ids,64,3         ; i32
.set I_HORSE, 0                         ; types
.set I_DONKEY, 4
.set I_MULE, 8
.set I_SKELETON, 12
.set I_NAUT, 16
.set I_SNOW, 20                         ; blocks
.set I_WATER, 24
.set I_LAVA, 28
.set I_BUBBLE, 32
.set I_SAND, 36                         ; tags
.set I_CRYSTAL, 40
.set I_WOODSTEP, 44                     ; sounds
.set I_WOODPLACE, 48
.set I_NETHERWOOD, 52
.set I_STEM, 56
.text

.macro ID off, fn, text
    CSTR x0, "minecraft:\text"
    bl \fn
    str w0, [x20, #\off]
.endm
.macro IDT off, reg, text
    mov w0, #\reg
    CSTR x1, "minecraft:\text"
    bl _tag_find
    str w0, [x20, #\off]
.endm
; prepare(): the rows, once
prepare:
    ENTER
    CSTR x0, "minecraft:entity.generic.swim"
    bl _snd_find
    ADR x19, rows
    mov w9, #MAXTYPES
1:  stp wzr, wzr, [x19]
    str w0, [x19, #R_SWIM]
    add x19, x19, #R_SIZE
    subs w9, w9, #1
    b.ne 1b
    ADR x20, table
2:  ldr x0, [x20]
    cbz x0, 5f
    bl _ent_find
    cmp w0, #MAXTYPES
    b.hs 4f                             ; not in this version
    ADR x21, rows
    mov w9, #R_SIZE
    umaddl x21, w0, w9, x21
    ldp w9, w10, [x20, #24]
    ldr w11, [x20, #32]
    str w9, [x21, #R_KIND]
    stp w10, w11, [x21, #R_VOL]
    mov w9, #-1
    str w9, [x21, #R_SND]
    str w9, [x21, #R_SND2]
    ldr x0, [x20, #8]
    cbz x0, 3f
    bl _snd_find
    str w0, [x21, #R_SND]
3:  ldr x0, [x20, #16]
    cbz x0, 4f
    bl _snd_find
    str w0, [x21, #R_SND2]
4:  add x20, x20, #T_SIZE
    b 2b
5:  ADR x20, swims
6:  ldr x0, [x20]
    cbz x0, 7f
    bl _ent_find
    mov w22, w0
    ldr x0, [x20, #8]
    add x20, x20, #16
    cmp w22, #MAXTYPES
    b.hs 6b
    bl _snd_find
    tbnz w0, #31, 6b
    ADR x21, rows
    mov w9, #R_SIZE
    umaddl x21, w22, w9, x21
    str w0, [x21, #R_SWIM]
    b 6b
7:  ADR x20, names
    ADR x21, snds
8:  ldr x0, [x20], #8
    cbz x0, 9f
    bl _snd_find
    str w0, [x21], #4
    b 8b
9:  ADR x20, ids
    ID I_HORSE, _ent_find, "horse"
    ID I_DONKEY, _ent_find, "donkey"
    ID I_MULE, _ent_find, "mule"
    ID I_SKELETON, _ent_find, "skeleton_horse"
    ID I_NAUT, _ent_find, "nautilus"
    ID I_SNOW, _blk_find, "snow"
    ID I_WATER, _blk_find, "water"
    ID I_LAVA, _blk_find, "lava"
    ID I_BUBBLE, _blk_find, "bubble_column"
    IDT I_SAND, 0, "camel_sand_step_sound_blocks"
    IDT I_CRYSTAL, 0, "crystal_sound_blocks"
    ID I_WOODSTEP, _snd_find, "block.wood.step"
    ID I_WOODPLACE, _snd_find, "block.wood.place"
    ID I_NETHERWOOD, _snd_find, "block.nether_wood.step"
    ID I_STEM, _snd_find, "block.stem.step"
    CSTR x0, "minecraft:block.cherry_wood.step"
    bl _snd_find
    ADR x9, moreword
    str w0, [x9]
    CSTR x0, "minecraft:block.bamboo_wood.step"
    bl _snd_find
    ADR x9, moreword
    str w0, [x9, #4]
    LEAVE
.zerofill __DATA,__bss,moreword,8,2     ; the steps of cherry and bamboo wood
.macro LID w, off
    ADR x16, ids
    ldr \w, [x16, #\off]
.endm

; say(x19 EN*, w0 sound, s0 volume, s1 pitch): at its feet; nothing from a silent one
say:
    ldr w9, [x19, #E_PF]
    tst w9, #PF_SILENT
    b.ne 1f
    tbnz w0, #31, 1f
    mov w1, w0
    fmov s3, s0
    fmov s4, s1
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr x0, [x19, #EN_LEVEL]
    b _lvl_sound
1:  ret

; ridden(x19 EN*) -> w0: the player sits on it
ridden:
    ADR x9, _ai_player
    ldr w9, [x9, #PV_VEHICLE]
    ldr w10, [x19, #EN_ID]
    cmp w9, w10
    ccmp w9, #0, #4, eq
    cset w0, ne
    ret
; canter(x19 EN*) -> w0 which step of the ride this is, from 1
canter:
    ADR x9, gallop
    ldp w10, w0, [x9]
    ldr w11, [x19, #EN_ID]
    cmp w10, w11
    csinc w0, wzr, w0, ne
    csinc w0, w0, wzr, eq
    stp w11, w0, [x9]
    ret

FN _mob_step
    ldr s0, [x0, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 9f
    add x9, x0, #E_MOVED                ; it did not move, and no step is owing
    ldp x10, x11, [x9]
    ldr x9, [x9, #16]
    orr x10, x10, x11
    orr x10, x10, x9
    lsl x10, x10, #1
    cbnz x10, 1f
    LD2 s0, s1, x0, E_STEPD, 16
    fcmp s0, s1
    b.le 9f
    fmov s2, #1.0
    fcmp s0, s2
    b.gt 1f
9:  ret
1:  ENTER 48
    mov x19, x0
    ADR x9, ready
    ldr w10, [x9]
    cbnz w10, 2f
    mov w10, #1
    str w10, [x9]
    bl prepare
2:  ldr w9, [x19, #EN_TYPE]
    cmp w9, #MAXTYPES
    b.hs Lend
    ADR x20, rows
    mov w10, #R_SIZE
    umaddl x20, w9, w10, x20
    ldrb w9, [x20, #R_KIND]
    cmp w9, #SK_STILL
    b.eq Lend
    mov x0, x19                         ; what it stands on
    mov x1, sp
    MOV32 w9, 0x3727c5ac                ; 1.0e-5f
    fmov s0, w9
    bl _ent_on_pos
    mov w21, w0
    mov w9, #(CB_CLIMB | CB_POWDER)
    tst w1, w9
    cset w22, ne
    add x9, x19, #E_MOVED
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    cmp w22, #0
    movi d3, #0
    fcsel d1, d1, d3, ne                ; up and down count on a ladder alone
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d0, d0
    MOV32 w9, 0x3f19999a                ; 0.6f
    fmov s1, w9
    fcvt d1, s1
    fmul d0, d0, d1
    fcvt s0, d0
    ldr s8, [x19, #E_STEPD]
    fadd s8, s8, s0
    str s8, [x19, #E_STEPD]
    ldr s1, [x19, #E_STEPN]
    fmov s2, #1.0
    fcmp s1, #0.0
    fcsel s1, s1, s2, ne
    fcmp s8, s1
    b.le Lend
    mov w0, w21
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    mov w10, #SF_AIR
    tst w9, w10
    b.ne Lend
    mov x0, x19
    mov x1, sp
    MOV32 w9, 0x3e4ccccd                ; 0.2f
    fmov s0, w9
    bl _ent_on_pos
    mov w21, w0
    bl _st_rec
    mov x23, x0
    ldr w24, [x19, #EN_FLAGS]
    ldr w9, [x0, #ST_FLAGS]
    mov w10, #SF_AIR
    tst w9, w10
    b.ne 3f
    ubfx w9, w24, #1, #1                ; EF2_GROUND
    orr w9, w9, w22
    cbz w9, 3f
    bl footfall
    ldr w9, [x20, #R_KIND]
    tst w9, #R_EVENTS
    b.ne 4f
    bl chime
    b 4f
3:  tst w24, #EF2_INWATER
    b.eq Lend
    bl next
    bl stroke
    b Lend
4:  bl next
Lend:
    LEAVE

; next(x19, x20, s8 how far it walked): when the next step is due. Leaf
next:
    ldr s0, [x20, #R_STRIDE]
    fcmp s0, #0.0
    b.eq 1f
    fadd s0, s8, s0
    b 2f
1:  fcvtzs w9, s8
    add w9, w9, #1
    scvtf s0, w9
2:  str s0, [x19, #E_STEPN]
    ret

; stroke(x19, x20, w24 flags): Entity.waterSwimSound
stroke:
    ENTER 16
    ldr w9, [x20, #R_KIND]
    tst w9, #R_EVENTS
    b.ne 9f
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    MOV32 w9, 0x3e4ccccd                ; 0.2f
    fmov s3, w9
    fcvt d3, s3
    fmul d0, d0, d0
    fmul d0, d0, d3
    fmul d1, d1, d1
    fmul d2, d2, d2
    fmul d2, d2, d3
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d0, d0
    fcvt s0, d0
    MOV32 w9, 0x3eb33333                ; 0.35f
    fmov s1, w9
    fmul s0, s0, s1
    fmov s1, #1.0
    fminnm s8, s0, s1
    add x0, x19, #EN_RNG
    bl _lr_float
    fmov s9, s0
    add x0, x19, #EN_RNG
    bl _lr_float
    fsub s0, s9, s0
    MOV32 w9, 0x3ecccccd                ; 0.4f
    fmov s1, w9
    fmul s0, s0, s1
    fmov s1, #1.0
    fadd s9, s1, s0
    ldr w21, [x20, #R_SWIM]
    ldr w23, [x19, #EN_TYPE]
    LID w9, I_NAUT
    cmp w23, w9
    b.ne 1f
    tst w24, #EF2_BABY
    b.eq 8f
    ADR x9, snds
    ldr w21, [x9, #N_BABYNAUT]
    b 8f
1:  LID w9, I_SKELETON
    cmp w23, w9
    b.ne 8f
    tst w24, #EF2_GROUND
    b.ne 2f
    fmov s1, #25.0                      ; it swims, never loudly
    fmul s8, s8, s1
    MOV32 w9, 0x3dcccccd
    fmov s1, w9
    fminnm s8, s8, s1
    b 8f
2:  MOV32 w9, 0x3e99999a                ; it splashes at 0.3
    fmov s8, w9
    bl ridden
    mov w10, #1
    cbz w0, 3f
    bl canter
    mov w10, w0
3:  ADR x9, snds
    ldr w11, [x9, #N_STEPWATER]
    cmp w10, #5
    csel w21, w11, w21, le
    b.le 8f
    mov w11, #3
    udiv w12, w10, w11
    msub w12, w12, w11, w10
    cbnz w12, 8f
    ldr w21, [x9, #N_GALLOPWATER]
8:  mov w0, w21
    fmov s0, s8
    fmov s1, s9
    bl say
9:  LEAVE

; footfall(x19, x20, x23 ST* of the block, w24 flags): playStepSound
footfall:
    ldr w9, [x20, #R_KIND]
    tst w9, #R_EVENTS
    b.ne 9f
    ENTER 16
    ldr w9, [x20, #R_KIND]
    ldr s8, [x20, #R_VOL]
    fmov s9, #1.0
    ldr w0, [x20, #R_SND]
    and w9, w9, #0xff
    cmp w9, #SK_NONE
    b.eq 8f
    cmp w9, #SK_OWN
    b.eq 7f
    cmp w9, #SK_FARM
    b.eq 2f
    cmp w9, #SK_HORSE
    b.eq 3f
    cmp w9, #SK_SAND
    b.eq 4f
    cmp w9, #SK_LAVA
    b.eq 41f
    cmp w9, #SK_COPPER
    b.eq 5f
    cmp w9, #SK_YOUNG
    b.eq 6f
    cmp w9, #SK_CUBE
    b.ne 1f
    ldr w10, [x19, #EN_DATA0+36]
    tst w10, #LDF_A
    b.ne 8f
1:  mov x0, x23                         ; the block's own
    bl ofblock
    b 7f
2:  mov x0, x19
    bl _passive_footstep
    b 7f
3:  bl hoof
    b 8f
4:  LID w0, I_SAND
    ldrh w1, [x23, #ST_BLOCK]
    bl _tag_has
    cmp w0, #0
    ldr w0, [x20, #R_SND]
    ldr w9, [x20, #R_SND2]
    csel w0, w0, w9, eq
    b 7f
41: tst w24, #EF2_INLAVA
    b.eq 7f
    ldr w0, [x20, #R_SND2]
    b 7f
5:  ldr w9, [x19, #EN_DATA0]            ; 0 new, 1 exposed, 2 weathered, 3 oxidized
    ADR x10, snds
    cmp w9, #2
    b.lo 7f
    ldr w0, [x10, #N_WEATHERED]
    b.eq 7f
    ldr w0, [x10, #N_OXIDIZED]
    b 7f
6:  tst w24, #EF2_BABY
    b.eq 7f
    ldr w0, [x20, #R_SND2]
7:  fmov s0, s8
    fmov s1, s9
    bl say
8:  LEAVE
9:  ret

; record(w0 block) -> x0 its BK*. Leaf
record:
    ADR x9, _ent_g
    ldr x9, [x9, #G_BLOCKS]
    mov w0, w0
    add x0, x9, x0, lsl #6
    ret

; ofblock(x0 ST*) -> w0 its step, s8 volume, s9 pitch
ofblock:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldrh w0, [x0, #ST_BLOCK]
    bl record
    ldp s8, s9, [x0, #BK_VOLUME]
    MOV32 w9, 0x3e19999a                ; 0.15f
    fmov s0, w9
    fmul s8, s8, s0
    ldrh w0, [x0, #BK_SNDSTEP]
    mov w9, #0xffff
    cmp w0, w9
    csinv w0, w0, wzr, ne
    ldp x29, x30, [sp], #16
    ret

; hoof(x19, x21, x23, w24): AbstractHorse.playStepSound
hoof:
    ENTER 16
    ldrh w9, [x23, #ST_BLOCK]
    LID w10, I_WATER
    cmp w9, w10
    b.eq 9f
    LID w10, I_LAVA
    cmp w9, w10
    b.eq 9f
    LID w10, I_BUBBLE
    cmp w9, w10
    b.eq 9f
    mov x0, x19                         ; snow lying on the block steps for it
    mov x1, sp
    MOV32 w9, 0x3e4ccccd
    fmov s0, w9
    bl _ent_on_pos
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    add w2, w2, #1
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_get
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    LID w10, I_SNOW
    cmp w9, w10
    csel x23, x0, x23, eq
    mov x0, x23
    bl ofblock
    mov w25, w0
    ADR x26, snds
    bl ridden
    cbz w0, 3f
    ldr w9, [x19, #EN_TYPE]             ; donkeys and mules never gallop
    LID w10, I_DONKEY
    cmp w9, w10
    b.eq 3f
    LID w10, I_MULE
    cmp w9, w10
    b.eq 3f
    bl canter
    cmp w0, #5
    b.le 6f
    mov w9, #3
    udiv w10, w0, w9
    msub w10, w10, w9, w0
    cbnz w10, 9f
    ldr w0, [x26, #N_GALLOP]
    fmov s0, s8
    fmov s1, s9
    bl say
    ldr w9, [x19, #EN_TYPE]             ; now and then a horse breathes too
    LID w10, I_HORSE
    cmp w9, w10
    b.ne 9f
    add x0, x19, #EN_RNG
    mov w1, #10
    bl _lr_bound
    cbnz w0, 9f
    mov x0, x23
    ldrh w0, [x0, #ST_BLOCK]
    bl record
    ldr s0, [x0, #BK_VOLUME]
    MOV32 w9, 0x3f19999a
    fmov s1, w9
    fmul s0, s0, s1
    fmov s1, s9
    tst w24, #EF2_BABY
    ldp w9, w10, [x26, #N_BREATHE]
    csel w0, w9, w10, eq
    bl say
    b 9f
3:  LID w9, I_WOODSTEP                  ; isWoodSoundType
    cmp w25, w9
    b.ne 4f
    ldrh w0, [x23, #ST_BLOCK]
    bl record
    ldrh w9, [x0, #BK_SNDPLACE]
    LID w10, I_WOODPLACE
    cmp w9, w10
    b.eq 6f
    b 5f
4:  LID w9, I_NETHERWOOD
    cmp w25, w9
    b.eq 6f
    LID w9, I_STEM
    cmp w25, w9
    b.eq 6f
    ADR x9, moreword
    ldp w9, w10, [x9]
    cmp w25, w9
    ccmp w25, w10, #4, ne
    b.eq 6f
5:  tst w24, #EF2_BABY
    ldp w9, w10, [x26, #N_STEP]
    csel w0, w9, w10, eq
    b 7f
6:  ldr w0, [x26, #N_WOOD]
7:  fmov s0, s8
    fmov s1, s9
    bl say
9:  LEAVE

; chime(x19, x23): Entity.playAmethystStepSound, at most once in 20 ticks, louder with every step
chime:
    ENTER
    LID w0, I_CRYSTAL
    ldrh w1, [x23, #ST_BLOCK]
    bl _tag_has
    cbz w0, 9f
    ldr w21, [x19, #EN_ID]
    ldr w22, [x19, #EN_AGE]
    ADR x25, chimes
    mov w9, #CH_N
1:  ldr w10, [x25]
    cmp w10, w21
    b.eq 2f
    add x25, x25, #16
    subs w9, w9, #1
    b.ne 1b
    ADR x10, chnext                     ; its first: the oldest place is its
    ldr w9, [x10]
    add w11, w9, #1
    and w11, w11, #(CH_N - 1)
    str w11, [x10]
    ADR x25, chimes
    add x25, x25, w9, uxtw #4
    stp w21, wzr, [x25]
    str xzr, [x25, #8]
2:  ldr w9, [x25, #4]
    sub w10, w22, w9
    cmp w10, #20
    b.lt 9f
    MOV64 x9, 0x3fefe76c8b439581        ; 0.997
    fmov d0, x9
    scvtf d1, w10
    bl _pow
    fcvt s0, d0
    ldr s1, [x25, #8]
    fmul s0, s1, s0
    MOV32 w9, 0x3d8f5c29                ; 0.07f
    fmov s1, w9
    fadd s0, s0, s1
    fmov s1, #1.0
    fminnm s8, s0, s1
    str s8, [x25, #8]
    str w22, [x25, #4]
    add x0, x19, #EN_RNG
    bl _lr_float
    MOV32 w9, 0x3f99999a                ; 1.2f
    fmov s2, w9
    fmul s0, s8, s0
    fmul s0, s0, s2
    fmov s1, #0.5
    fadd s1, s1, s0
    fmul s0, s8, s2
    MOV32 w9, 0x3dcccccd                ; 0.1f
    fmov s2, w9
    fadd s0, s2, s0
    ADR x9, snds
    ldr w0, [x9, #N_CHIME]
    bl say
9:  LEAVE
