; The copper golem: carries items from copper chests to chests, opens doors, weathers until it is a statue, wears a flower.
; Ported from reference/horizon crates/horizon-client/src: mobs/copper_golem.rs, mobs/transport_items.rs, the golem's part of
; mobs/animal_brain.rs and game/mobs/copper_golems.rs. The brain itself is animal_water_brain.s.
.set LAND_DEFS_ONLY, 1
.include "../animal_land.s"
.set BRAIN_DEFS_ONLY, 1
.include "../animal_water_brain.s"
.comm _ie_nodrops,4,2             ; itement.s
.include "ge.inc"

; LD_D0 weathering 0..3; LD_D1 spins its head, LD_D2..D5 at a chest by GG_STATE: age at the start + 1; LD_D6 GG_STATE;
; LD_D7 the block state on its antenna
.set GG_NEXT, LX_U1             ; i64 the game time of the next weathering, -1 not drawn yet, -2 waxed
.set GG_IDLE, LX_U1+8           ; i32 the age at which it spins its head, 0 not drawn yet
.set GG_STATE, LX_U1+12         ; u8 CopperGolemState: 0 idle, 1 takes, 2 finds nothing, 3 drops, 4 cannot drop
.set GG_OPEN, LX_U1+13          ; u8 1: it has the chest at GG_CHEST open
.set GG_CHEST, LX_OWN           ; i32[3]
.set WAXED, -2

; its brain's own part. Lists lie where the goals of others are: it has none
.set M_COOL, M_FREE             ; transport_items_cooldown_ticks, visited, unreachable, doors_to_close
.set M_VISITED, M_FREE+1
.set M_UNREACH, M_FREE+2
.set M_DOORS, M_FREE+3
.set GT_COOL, BR_OWN            ; i32
.set GT_NVIS, BR_OWN+4          ; i32 entries of the lists, valid while the memory is there
.set GT_NUNR, BR_OWN+8
.set GT_NDOOR, BR_OWN+12
.set GT_STATE, BR_OWN+16        ; u32 TS_*
.set GT_ACT, BR_OWN+20          ; u32 what it does at the chest, as GG_STATE, 0 = not decided
.set GT_TICKS, BR_OWN+24        ; i32
.set GT_HAS, BR_OWN+28          ; u32 1: there is a target
.set TS_TRAVEL, 0
.set TS_QUEUE, 1
.set TS_ACT, 2
.set TG_POS, AI_GOALS           ; i32[3] the target, u32 its block state and BE* when it was chosen
.set TG_ST, AI_GOALS+12
.set TG_BE, AI_GOALS+16
.set TG_VIS, AI_GOALS+32        ; i32[3] each
.set TG_UNR, TG_VIS+12*12
.set TG_DOOR, TG_UNR+12*52
.set DOORS, 16                  ; more doors behind it stay open
.set VISMAXN, 10
.set UNRMAXN, 50
.set KEEP, 6000                 ; ticks both lists last
.set MK_ANTENNA, 32             ; mount.s: its saddle slot is this one's antenna

.set TAG_LONG, 4
.set E_EYE, 764                 ; entity.s: f32 eye height
.set KIND_BOX, 1                ; BE_KIND of blockent.s: chest, trapped chest, barrel
.set PH_WAXON, 3003
.set PH_WAXOFF, 3004
.set PH_SCRAPE, 3005

    LAND_ROW _land_copper_golem, "copper_golem", "", "", "entity.copper_golem.hurt", "entity.copper_golem.death", Lai_golem
    LAND_HOOKS new=Lnew, step=Lstep, click=Lclick, hsound=Lhsound, xp=Lnone, write=Lwrite, read=Lread, sync=Lsync, shear=Lshear
    LAND_NUM LSF_BRAIN, 120, 1.0, 0, 0, 0

.section __DATA,__const
.p2align 3
Lkind:
    .quad Llist, Lsensors, Lspeed, 0, 0, Lnofood, 0, 0, 0
    .long 9, 11, 2, 0
    .float 3.0, 10.0, 5.0
    .long 4
    .float 1.0
    .long 40, 41, 0
Lai_golem:
    .quad Lnogoals, 0
    .long SPF_FLOAT | SPF_OPENDOORS, NAV_GROUND, MV_GROUND, LK_DEFAULT
    .float 0, 0, 0, 0, 0, 48, 0, 0
    .float 0, 0, 0, 0
    .quad Lmalus, 0, 0, _brain_tick
    .space SP_SIZE - SP_CUSTOM - 8
Lmalus:
    LMALUS PT_NEARFIRE, 16.0
    LMALUS PT_FIRE, -1.0
    LMALUS PT_NEARDAMAGE, 16.0
    .long -1, 0
.p2align 3
Lnogoals:
    GOALS_END
.macro BEH name, start, tick, stop, flags=0
\name: .quad \start, \tick, \stop, \flags
.endm
    BEH Lbv_carry, Lcarry_start, Lcarry_tick, Lcarry_stop, BVF_NOTIME       ; TransportItemsBetweenContainers
    BEH Lbv_idle, Lidle_start, Lidle_tick, Lidle_stop, BVF_GATE             ; the gate, while it cools down
    BEH Lbv_stroll, Lstroll_start, 0, 0, BVF_ONCE                           ; RandomStroll.stroll(1, 2, 2)
    BEH Lbv_doors, Ldoors_start, 0, 0, BVF_ONCE                             ; InteractWithDoor
; CopperGolemAi.getActivities. The gaze's countdown is left out: nothing of a golem's ever sets that memory
Llist:
    BD _bv_panic, ACT_CORE, 100, 120, 1.5
    BD Lbv_carry, ACT_IDLE, 60, 60
    BD _bv_look, ACT_CORE, 45, 90
    BD _bv_sometimes, ACT_IDLE
    BD _bv_move, ACT_CORE, 150, 250
    BD Lbv_idle, ACT_IDLE, GTF_SHUFFLE, M_WALK+1, 0, 9, 2
    BD Lbv_doors, ACT_CORE
    BD _bv_count, ACT_CORE, 60, 60, 0, M_COOL, GT_COOL
    BD Lbv_stroll, ACT_KID, 0, 0, 1.0                       ; never started: it keeps the count of the list even
    BD Lbv_stroll, ACT_KID, 0, 0, 1.0                       ; 9
    BD _bv_nothing, ACT_KID, 30, 60
Lsensors: .quad _bs_living, _bs_hurt
.section __TEXT,__const
.p2align 2
Lrad90: .float 90.0
Lsides: .byte 0,-1,0,  0,1,0,  0,0,-1,  0,0,1,  -1,0,0,  1,0,0      ; Direction order
    .p2align 2

; OP: a chest half a golem has open (ContainerOpenersCounter), as many as are open at once at most
.set OP_LVL, 0
.set OP_POS, 8                  ; i32[3]
.set OP_N, 20                   ; i32, 0 = a free one
.set OP_SIZE, 24
.set OPS, 64
.zerofill __DATA,__bss,Lops,OPS*OP_SIZE,3
.zerofill __DATA,__bss,Lnops,4,2        ; how many are open: most ticks have nothing to look after
.zerofill __DATA,__bss,Lready,4,2
.comm _mount_kind,1024,2
.data
.p2align 2
Lt_copper: .long -1             ; block tags copper_chests, mob_interactable_doors
Lt_doors: .long -1
Lt_axes: .long -1               ; item tags axes, shearable_from_copper_golem
Lt_shorn: .long -1
Lb_chest: .long -1
Lb_trapped: .long -1
Li_shears: .long -1
Li_comb: .long -1
Li_poppy: .long -1
Le_cat: .long -1
Lb_statue: .long -1             ; block state
Ls_act: .long -1, -1, -1, -1    ; by GG_STATE - 1
Ls_hurt: .long -1, -1, -1       ; plain, weathered, oxidized
Ls_death: .long -1, -1, -1
Ls_spin: .long -1, -1, -1
Ls_open: .long -1, -1, -1, -1   ; plain, weathered and oxidized copper chest, chest
Ls_close: .long -1, -1, -1, -1
Ls_shear: .long -1
Ls_waxon: .long -1
Ls_scrape: .long -1
Ls_statue: .long -1
Ls_spawn: .long -1
Ls_dopen: .long -1
Ls_dclose: .long -1
.text
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                             ; ld takes the first symbol of a section for a strong one
.globl _copper_chest, _gear_set_chance, _gear_chance, _mount_saddle, _entm_stack_state, _ge_post
.weak_definition _copper_chest
.weak_definition _gear_set_chance
.weak_definition _gear_chance
.weak_definition _mount_saddle
.weak_definition _entm_stack_state
.weak_definition _ge_post
_gear_chance:                           ; without mobgear.s nothing is kept or dropped
    movi d0, #0
_gear_set_chance:
_ge_post:
    ret
_mount_saddle:                          ; without mount.s it has no antenna
_entm_stack_state:
_copper_chest:
    mov x0, #0
    ret
.text
.p2align 2

; _golem_init(): from _land_init: the flower in its saddle slot is its antenna. Before the first golem, which may come out of a save
FN _golem_init
    ADR x9, _land_copper_golem
    ldr w9, [x9, #LS_TYPE]
    cmp w9, #255
    b.hi 1f
    ADR x10, _mount_kind
    ldr w11, [x10, w9, uxtw #2]
    orr w11, w11, #MK_ANTENNA
    str w11, [x10, w9, uxtw #2]
1:  ret

; ids, once, with the first golem
Lids:
    LDG w9, Lready
    cbz w9, 1f
    ret
1:  ENTER
    mov w9, #1
    ADR x10, Lready
    str w9, [x10]
    bl _brain_setup
    LTAG Lt_copper, 0, "minecraft:copper_chests"
    LTAG Lt_doors, 0, "minecraft:mob_interactable_doors"
    LTAG Lt_axes, 1, "minecraft:axes"
    LTAG Lt_shorn, 1, "minecraft:shearable_from_copper_golem"
    LFIND Lb_chest, _blk_find, "minecraft:chest"
    LFIND Lb_trapped, _blk_find, "minecraft:trapped_chest"
    LFIND Li_shears, _item_find, "minecraft:shears"
    LFIND Li_comb, _item_find, "minecraft:honeycomb"
    LFIND Li_poppy, _item_find, "minecraft:poppy"
    LFIND Le_cat, _ent_find, "minecraft:cat"
    LFIND Lb_statue, _st_find, "minecraft:oxidized_copper_golem_statue"
.macro SNDAT sym, i, name
    CSTR x0, "minecraft:\name"
    bl _snd_find
    ADR x9, \sym
    str w0, [x9, #4*\i]
.endm
    SNDAT Ls_act, 0, entity.copper_golem.no_item_get
    SNDAT Ls_act, 1, entity.copper_golem.no_item_no_get
    SNDAT Ls_act, 2, entity.copper_golem.item_drop
    SNDAT Ls_act, 3, entity.copper_golem.item_no_drop
.macro BYAGE i, suffix
    SNDAT Ls_hurt, \i, entity.copper_golem\suffix\().hurt
    SNDAT Ls_death, \i, entity.copper_golem\suffix\().death
    SNDAT Ls_spin, \i, entity.copper_golem\suffix\().spin
    SNDAT Ls_open, \i, block.copper_chest\suffix\().open
    SNDAT Ls_close, \i, block.copper_chest\suffix\().close
.endm
    BYAGE 0
    BYAGE 1, _weathered
    BYAGE 2, _oxidized
    SNDAT Ls_open, 3, block.chest.open
    SNDAT Ls_close, 3, block.chest.close
    SNDAT Ls_shear, 0, entity.copper_golem.shear
    SNDAT Ls_waxon, 0, item.honeycomb.wax_on
    SNDAT Ls_scrape, 0, item.axe.scrape
    SNDAT Ls_statue, 0, entity.copper_golem_become_statue
    SNDAT Ls_spawn, 0, entity.copper_golem.spawn
    SNDAT Ls_dopen, 0, block.wooden_door.open
    SNDAT Ls_dclose, 0, block.wooden_door.close
    LEAVE

; new(EN*): the cooldown's draw, then the brain's two; it stays for good
Lnew:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl Lids
    ldr x0, [sp, #16]
    mov x9, #-1
    str x9, [x0, #GG_NEXT]
    ldr w9, [x0, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x0, #EN_FLAGS]
    ldp x29, x30, [sp], #32
; _golem_brain(EN*): a new brain, also for the replay, which seeds it afterwards
FN _golem_brain
    ENTER
    mov x19, x0
    LRND 40
    add w26, w0, #60
    mov x0, x19
    ADR x1, Lkind
    bl _brain_init
    mov x0, x19
    mov w1, w26
    bl _golem_cooldown
    LEAVE
; _golem_cooldown(EN*, w1 ticks, 0 = none): how long until it carries again. Leaf
FN _golem_cooldown
    ldr x9, [x0, #EN_AI]
    cbz x9, 1f
    mov w10, #AI_TARGETS
    add x9, x9, x10
    str w1, [x9, #GT_COOL]
    ldp w10, w11, [x9, #BR_HAVE]
    mov w12, #(1 << M_COOL)
    bic w10, w10, w12
    bic w11, w11, w12
    cmp w1, #0
    csel w12, w12, wzr, gt
    orr w10, w10, w12
    stp w10, w11, [x9, #BR_HAVE]
1:  ret

Lnone:                                  ; no experience, no food
Lnofood:
    mov w0, #0
    ret
Lspeed:
    fmov s0, #1.0
    ret
; age(x0 EN*) -> w9: 0 plain or exposed, 1 weathered, 2 oxidized. Leaf
Lage:
    ldr w9, [x0, #LD_D0]
    subs w9, w9, #1
    csel w9, wzr, w9, le
    ret
Lhsound:
    mov x10, x30
    bl Lage
    mov x30, x10
    ADR x10, Ls_hurt
    ldr w0, [x10, w9, uxtw #2]
    ADR x10, Ls_death
    ldr w1, [x10, w9, uxtw #2]
    ret

; ---------------------------------------------------------------- chests
.macro TPOS                             ; w1-w3 = its target
    LLDP w1, w2, x20, TG_POS
    ldr w3, [x20, #TG_POS+8]
.endm

; conn(x0 LVL*, w1, w2, w3) -> w0 0 single or no chest, 1 left, 2 right; w1-w3 the other half: getConnectedBlockPos
Lconn:
    ENTER
    mov w26, w1
    mov w27, w2
    mov w28, w3
    bl _lvl_get
    mov w25, w0
    CSTR x1, "type"
    bl _st_get_str
    cbz x0, 9f
    ldrb w23, [x0]
    cmp w23, #'s'
    b.eq 8f
    mov w0, w25
    CSTR x1, "facing"
    bl _st_get_str
    cbz x0, 9f
    ldrb w9, [x0]
    mov w1, #0
    mov w3, #0
    mov w10, #1                         ; clockwise: north to east, east to south, south to west, west to north
    cmp w9, #'n'
    csel w1, w10, w1, eq
    cmp w9, #'e'
    csel w3, w10, w3, eq
    cmp w9, #'s'
    csinv w1, w1, wzr, ne
    cmp w9, #'w'
    csinv w3, w3, wzr, ne
    mov w0, #1
    cmp w23, #'l'
    b.eq 1f
    neg w1, w1
    neg w3, w3
    mov w0, #2
1:  add w1, w1, w26
    mov w2, w27
    add w3, w3, w28
    b 9f
8:  mov w0, #0
9:  LEAVE

; catted(x0 BE*) -> w0 1: ChestBlock.isCatSittingOnChest
Lcatted:
    ENTER 48 + 16*8
    ldp w9, w10, [x0, #BE_POS]
    ldr w11, [x0, #BE_POS+8]
    ldr x0, [x0, #BE_LEVEL]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d6, #1.0
    fadd d1, d1, d6
    fadd d3, d0, d6
    fadd d4, d1, d6
    fadd d5, d2, d6
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    mov x1, sp
    add x2, sp, #48
    mov w3, #16
    bl _ent_in_box
    mov w9, w0
    mov w0, #0
    LDG w12, Le_cat
    add x10, sp, #48
1:  cbz w9, 9f
    sub w9, w9, #1
    ldr x11, [x10], #8
    ldr w13, [x11, #EN_TYPE]
    cmp w13, w12
    b.ne 1b
    ldr w13, [x11, #EN_FLAGS]
    tbz w13, #0, 1b                     ; EF2_ALIVE
    ldr w13, [x11, #LD_FLAGS]
    tst w13, #LDF_SITTING
    b.eq 1b
    mov w0, #1
9:  LEAVE

; box(x19 EN*, w1, w2, w3, x4 BE *out[2]) -> w0 1 or 2 halves, 0 when it cannot be opened: ChestBlock.getContainer
Lbox:
    ENTER
    mov x26, x4
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_be
    mov x27, x0
    cbz x0, 9f
    ldr w9, [x0, #BE_KIND]
    ldr w10, [x0, #BE_NITEMS]
    cmp w9, #KIND_BOX
    ccmp w10, #27, #0, eq
    b.ne 8f
    bl _be_blocked
    cbnz w0, 8f
    mov x0, x27
    mov x1, x26
    bl _be_halves
    mov w28, w0
    ldr x0, [x26]
    bl Lcatted
    cbnz w0, 8f
    cmp w28, #2
    b.ne 1f
    ldr x0, [x26, #8]
    bl Lcatted
    cbnz w0, 8f
1:  mov w0, w28
    LEAVE
8:  mov w0, #0
9:  LEAVE

; wanted(x19 EN*, w0 state) -> w0 1: a copper chest while its hand is empty, else a chest or trapped chest
Lwanted:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _st_rec
    ldrh w1, [x0, #ST_BLOCK]
    ldr w9, [x19, #EN_EQUIP + SK_ITEM]
    cbz w9, 1f
    LDG w9, Lb_chest
    LDG w10, Lb_trapped
    cmp w1, w9
    ccmp w1, w10, #4, ne
    cset w0, eq
    b 2f
1:  LDG w0, Lt_copper
    bl _tag_has
2:  ldp x29, x30, [sp], #16
    ret

; opener(x0 LVL*, w1, w2, w3, w4 1 = make one) -> x0 OP* or 0. Leaf
Lopener:
    ADR x9, Lops
    mov w10, #OPS
    mov x13, #0
1:  ldr w11, [x9, #OP_N]
    cbz w11, 2f
    ldr x11, [x9, #OP_LVL]
    ldp w12, w14, [x9, #OP_POS]
    ldr w15, [x9, #OP_POS+8]
    cmp x11, x0
    ccmp w12, w1, #0, eq
    ccmp w14, w2, #0, eq
    ccmp w15, w3, #0, eq
    b.eq 8f
    b 3f
2:  cmp x13, #0
    csel x13, x9, x13, eq
3:  add x9, x9, #OP_SIZE
    subs w10, w10, #1
    b.ne 1b
    mov x9, x13
    cmp w4, #0
    csel x9, x9, xzr, ne
    cbz x9, 8f
    str x0, [x9, #OP_LVL]
    stp w1, w2, [x9, #OP_POS]
    stp w3, wzr, [x9, #OP_POS+8]
8:  mov x0, x9
    ret

; hinge(x0 BE*, w1 1 opens 0 closes): ChestBlockEntity.playSound: none from a left half, from the middle of a double chest
Lhinge:
    ENTER
    mov x19, x0
    mov w20, w1
    ldr x21, [x0, #BE_LEVEL]
    mov x0, x21
    ldp w1, w2, [x19, #BE_POS]
    ldr w3, [x19, #BE_POS+8]
    bl _lvl_get
    mov w22, w0
    bl _st_rec
    ldrh w23, [x0, #ST_BLOCK]
    mov w24, #3                         ; the plain chest's sound
    LDG w9, Lb_chest
    LDG w10, Lb_trapped
    cmp w23, w9
    ccmp w23, w10, #4, ne
    b.eq 1f
    LDG w0, Lt_copper
    mov w1, w23
    bl _tag_has
    cbz w0, 9f                          ; no chest any more
    mov w0, w22
    bl Lstage
    and w24, w0, #3
    subs w24, w24, #1                   ; exposed sounds like plain
    csel w24, w24, wzr, gt
1:  ldp w9, w10, [x19, #BE_POS]
    ldr w11, [x19, #BE_POS+8]
    fmov d3, #0.5
    scvtf d8, w9
    scvtf d9, w10
    scvtf d10, w11
    fadd d8, d8, d3
    fadd d9, d9, d3
    fadd d10, d10, d3
    mov x0, x21
    ldp w1, w2, [x19, #BE_POS]
    ldr w3, [x19, #BE_POS+8]
    bl Lconn
    cbz w0, 2f
    cmp w0, #1
    b.eq 9f
    ldr w9, [x19, #BE_POS]
    ldr w11, [x19, #BE_POS+8]
    sub w1, w1, w9
    sub w3, w3, w11
    fmov d3, #0.5
    scvtf d0, w1
    scvtf d1, w3
    fmul d0, d0, d3
    fmul d1, d1, d3
    fadd d8, d8, d0
    fadd d10, d10, d1
2:  add x0, x21, #LVL_RNG
    bl _lr_float
    LFS s1, 0x3dcccccd                  ; 0.1
    fmul s0, s0, s1
    LFS s1, 0x3f666666                  ; 0.9
    fadd s4, s0, s1
    fmov s3, #0.5
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    ADR x9, Ls_open
    ADR x10, Ls_close
    cmp w20, #0
    csel x9, x9, x10, ne
    ldr w1, [x9, w24, uxtw #2]
    mov x0, x21
    bl _lvl_sound
9:  LEAVE

; tell(x0 BE*, w1 how many golems have it open, w2 1 = a game event too, x3 the golem or 0): the lid, and what sculk hears
Ltell:
    ENTER
    mov x19, x0
    mov w20, w1
    mov x22, x3
    cbz w2, 1f
    ldp w9, w10, [x19, #BE_POS]
    ldr w11, [x19, #BE_POS+8]
    fmov d3, #0.5
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    mov w1, #GE_container_open
    mov w9, #GE_container_close
    cmp w20, #0
    csel w1, w1, w9, ne
    ldr x0, [x19, #BE_LEVEL]
    mov x2, x22
    mov x3, #0
    mov w4, #-1
    bl _ge_post
1:  ldr x0, [x19, #BE_LEVEL]
    ldp w1, w2, [x19, #BE_POS]
    ldr w3, [x19, #BE_POS+8]
    bl _lvl_get
    bl _st_rec
    ldrh w4, [x0, #ST_BLOCK]
    ldr x0, [x19, #BE_LEVEL]
    ldp w1, w2, [x19, #BE_POS]
    ldr w3, [x19, #BE_POS+8]
    mov w5, #1
    mov w6, w20
    bl _lvl_block_event
    LEAVE

; lid(x19 EN*, x0 BE*, w1 1 opens 0 closes): startOpen and stopOpen by a golem
Llid:
    ENTER
    mov x26, x0
    mov w27, w1
    ldr x0, [x26, #BE_LEVEL]
    ldp w1, w2, [x26, #BE_POS]
    ldr w3, [x26, #BE_POS+8]
    mov w4, w27
    bl Lopener
    mov x28, x0
    mov w25, #0                         ; before
    cbz x0, 1f
    ldr w25, [x0, #OP_N]
1:  eor w9, w27, #1
    cmp w25, w9
    b.ne 2f
    mov x0, x26
    mov w1, w27
    bl Lhinge
2:  cbz x28, 9f
    add w9, w25, #1
    sub w10, w25, #1
    cmp w27, #0
    csel w23, w9, w10, ne
    bic w23, w23, w23, asr #31
    str w23, [x28, #OP_N]
    ADR x9, Lnops
    ldr w10, [x9]
    cmp w25, #0
    cset w11, ne
    cmp w23, #0
    cset w12, ne
    add w10, w10, w12
    sub w10, w10, w11
    str w10, [x9]
    cmp w11, w12
    cset w2, ne
    mov x0, x26
    mov w1, w23
    mov x3, x19
    bl Ltell
9:  LEAVE

; _golem_chests(LVL*): once per tick after the entities: ContainerOpenersCounter.recheckOpeners every five: a chest whose
; golem went away, and every double chest, which none closes itself
FN _golem_chests
    LDG w9, Lnops
    cbnz w9, 1f
    ret
1:  ldr x9, [x0, #LVL_TIME]
    mov x10, #5
    sdiv x11, x9, x10
    msub x9, x11, x10, x9
    cbz x9, 2f
    ret
2:  ENTER 48 + 64*8
    mov x19, x0
    ADR x20, Lops
    mov w21, #OPS
3:  ldr w9, [x20, #OP_N]
    ldr x10, [x20, #OP_LVL]
    cmp w9, #0
    ccmp x10, x19, #0, gt
    b.ne 8f
    mov x0, x19
    ldp w1, w2, [x20, #OP_POS]
    ldr w3, [x20, #OP_POS+8]
    bl Lconn
    mov w22, w0
    mov w23, w1
    mov w24, w3
    ldp w9, w10, [x20, #OP_POS]
    ldr w11, [x20, #OP_POS+8]
    scvtf d0, w9                        ; its interaction range 3 and 4 more
    scvtf d1, w10
    scvtf d2, w11
    fmov d6, #7.0
    fmov d7, #8.0
    fadd d3, d0, d7
    fadd d4, d1, d7
    fadd d5, d2, d7
    fsub d0, d0, d6
    fsub d1, d1, d6
    fsub d2, d2, d6
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    mov x0, x19
    mov x1, sp
    add x2, sp, #48
    mov w3, #64
    bl _ent_in_box
    mov w25, #0
    add x26, sp, #48
    ADR x9, _land_copper_golem
    ldr w27, [x9, #LS_TYPE]
4:  cbz w0, 5f
    sub w0, w0, #1
    ldr x9, [x26], #8
    ldr w10, [x9, #EN_TYPE]
    cmp w10, w27
    b.ne 4b
    ldr w10, [x9, #EN_FLAGS]
    tbnz w10, #15, 4b                   ; EF2_REMOVED
    ldrb w10, [x9, #GG_OPEN]
    cbz w10, 4b
    LLDP w10, w11, x9, GG_CHEST
    ldr w12, [x9, #GG_CHEST+8]
    ldp w13, w14, [x20, #OP_POS]
    ldr w15, [x20, #OP_POS+8]
    cmp w11, w14
    b.ne 4b
    cmp w10, w13
    ccmp w12, w15, #0, eq
    b.eq 41f
    cbz w22, 4b
    cmp w10, w23
    ccmp w12, w24, #0, eq
    b.ne 4b
41: add w25, w25, #1
    b 4b
5:  ldr w28, [x20, #OP_N]
    cmp w25, w28
    b.eq 8f
    str w25, [x20, #OP_N]
    cbnz w25, 6f
    ADR x9, Lnops
    ldr w10, [x9]
    sub w10, w10, #1
    str w10, [x9]
6:  mov x0, x19
    ldp w1, w2, [x20, #OP_POS]
    ldr w3, [x20, #OP_POS+8]
    bl _lvl_be
    cbz x0, 8f
    mov x26, x0
    cbnz w25, 7f
    mov w1, #0
    bl Lhinge
7:  mov x0, x26
    mov w1, w25
    cmp w25, #0
    cset w2, eq
    mov x3, #0
    bl Ltell
8:  add x20, x20, #OP_SIZE
    subs w21, w21, #1
    b.ne 3b
    LEAVE

; ---------------------------------------------------------------- where it is and what it sees
; center() -> d0-d2: the middle of its box
Lcenter:
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
; up(d1) -> d1 half its height higher. Leaf
Lup:
    ldr s3, [x19, #EN_HEIGHT]
    fcvt d3, s3
    fmov d4, #0.5
    fmul d3, d3, d4
    fadd d1, d1, d3
    ret

; within(d0-d2, d3 distance) -> w0 1: its box around that point meets the target's collision box, grown by the distance and
; by half a block up and down: isWithinTargetDistance, with the state the target had when it was chosen
Lwithin:
    ENTER
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    fmov d11, d3
    ldr w0, [x20, #TG_ST]
    bl _st_rec
    ldrh w26, [x0, #ST_COLL]
    mov w0, #SEC_SHAPES
    mov x1, #0
    bl _pack_sec
    add x0, x0, x26, lsl #3
    ldp w26, w27, [x0]
    mov w0, #0
    cbz w27, 9f
    mov w0, #SEC_BOXES
    mov x1, #0
    bl _pack_sec
    mov w9, #48
    umaddl x9, w26, w9, x0
    ldp d16, d17, [x9]
    ldp d18, d19, [x9, #16]
    ldp d20, d21, [x9, #32]
1:  subs w27, w27, #1
    b.eq 2f
    add x9, x9, #48
    ldp d0, d1, [x9]
    ldp d2, d3, [x9, #16]
    ldp d4, d5, [x9, #32]
    fmin d16, d16, d0
    fmin d17, d17, d1
    fmin d18, d18, d2
    fmax d19, d19, d3
    fmax d20, d20, d4
    fmax d21, d21, d5
    b 1b
2:  TPOS
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fsub d16, d16, d11                  ; the grown box
    fsub d17, d17, d3
    fsub d18, d18, d11
    fadd d19, d19, d11
    fadd d20, d20, d3
    fadd d21, d21, d11
    fadd d16, d16, d0
    fadd d17, d17, d1
    fadd d18, d18, d2
    fadd d19, d19, d0
    fadd d20, d20, d1
    fadd d21, d21, d2
    ldp s4, s5, [x19, #EN_WIDTH]        ; its own
    fcvt d4, s4
    fcvt d5, s5
    fmul d4, d4, d3
    fmul d5, d5, d3
    fsub d0, d8, d4
    fadd d1, d8, d4
    fcmp d16, d1
    b.pl 8f
    fcmp d0, d19
    b.pl 8f
    fsub d0, d9, d5
    fadd d1, d9, d5
    fcmp d17, d1
    b.pl 8f
    fcmp d0, d20
    b.pl 8f
    fsub d0, d10, d4
    fadd d1, d10, d4
    fcmp d18, d1
    b.pl 8f
    fcmp d0, d21
    b.pl 8f
    mov w0, #1
    LEAVE
8:  mov w0, #0
9:  LEAVE

; reach() -> d3: getInteractionRange: 1 when its path is walked to the end, else half a block. Leaf
Lreach:
    mov w9, #AI_PATH
    add x9, x20, x9
    ldr w10, [x9, #PH_HAS]
    fmov d3, #0.5
    fmov d4, #1.0
    cbz w10, 1f
    ldp w10, w11, [x9, #PH_LEN]         ; and PH_NEXT
    cmp w11, w10
    fcsel d3, d4, d3, ge
1:  ret

; the ray of Lsees: SR
.set SR_LVL, 0
.set SR_FROM, 8                 ; f64[3]
.set SR_TO, 32
.set SR_POS, 56                 ; i32[3] the target
.set SR_SHAPES, 72              ; SH*, boxes
.set SR_OUT, 88
.set SR_SIZE, 112
; sees(d0-d2) -> w0 1: canSeeAnyTargetSide: a ray from there to the middle of one of its faces meets that block first
Lsees:
    ENTER SR_SIZE
    stp d0, d1, [sp, #SR_FROM]
    str d2, [sp, #SR_FROM+16]
    ldr x9, [x19, #EN_LEVEL]
    str x9, [sp, #SR_LVL]
    ldr x9, [x20, #TG_POS]
    ldr w10, [x20, #TG_POS+8]
    add x11, sp, #SR_POS
    str x9, [x11]
    str w10, [x11, #8]
    mov w0, #SEC_SHAPES
    mov x1, #0
    bl _pack_sec
    str x0, [sp, #SR_SHAPES]
    mov w0, #SEC_BOXES
    mov x1, #0
    bl _pack_sec
    str x0, [sp, #SR_SHAPES+8]
    mov w26, #0
1:  ADR x9, Lsides
    add w10, w26, w26, lsl #1
    add x9, x9, w10, uxtw
    ldrsb w10, [x9]
    ldrsb w11, [x9, #1]
    ldrsb w12, [x9, #2]
    scvtf d0, w10
    scvtf d1, w11
    scvtf d2, w12
    TPOS
    scvtf d3, w1
    scvtf d4, w2
    scvtf d5, w3
    fmov d6, #0.5
    fadd d3, d3, d6
    fadd d4, d4, d6
    fadd d5, d5, d6
    fmul d0, d0, d6
    fmul d1, d1, d6
    fmul d2, d2, d6
    fadd d0, d3, d0
    fadd d1, d4, d1
    fadd d2, d5, d2
    stp d0, d1, [sp, #SR_TO]
    str d2, [sp, #SR_TO+16]
    add x0, sp, #SR_FROM
    add x1, sp, #SR_TO
    ADR x2, Lray
    mov x3, sp
    bl _ray_traverse
    cmp x0, #2
    b.eq 8f
    add w26, w26, #1
    cmp w26, #6
    b.lo 1b
    mov w0, #0
    LEAVE
8:  mov w0, #1
    LEAVE
; ray(x0 SR*, w1, w2, w3) -> x0 0 goes on, 1 stops at this block, 2 which is the target
Lray:
    ENTER 48
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    ldr x0, [x0, #SR_LVL]
    bl _lvl_get
    cbz w0, 9f
    bl _st_rec
    ldrh w9, [x0, #ST_COLL]
    ldp x10, x11, [x19, #SR_SHAPES]
    add x10, x10, x9, lsl #3
    ldp w12, w23, [x10]
    mov w9, #48
    umaddl x24, w12, w9, x11
    cbz w23, 7f
    scvtf d8, w20
    scvtf d9, w21
    scvtf d10, w22
    ldp d0, d1, [x19, #SR_FROM]         ; a thousandth of the way in: it may start inside
    ldr d2, [x19, #SR_FROM+16]
    ldp d3, d4, [x19, #SR_TO]
    ldr d5, [x19, #SR_TO+16]
    LFD d6, 0x3f50624dd2f1a9fc          ; 0.001
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fmul d3, d3, d6
    fmul d4, d4, d6
    fmul d5, d5, d6
    fadd d11, d0, d3
    fadd d12, d1, d4
    fadd d13, d2, d5
1:  ldp d0, d1, [x24]
    ldp d2, d3, [x24, #16]
    ldp d4, d5, [x24, #32]
    add x24, x24, #48
    fadd d0, d0, d8
    fadd d1, d1, d9
    fadd d2, d2, d10
    fadd d3, d3, d8
    fadd d4, d4, d9
    fadd d5, d5, d10
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    fcmp d11, d0
    b.lt 2f
    fcmp d12, d1
    b.lt 2f
    fcmp d13, d2
    b.lt 2f
    fcmp d11, d3
    b.pl 2f
    fcmp d12, d4
    b.pl 2f
    fcmp d13, d5
    b.mi 5f
2:  mov x0, sp
    add x1, x19, #SR_FROM
    add x2, x19, #SR_TO
    add x3, x19, #SR_OUT
    bl _aabb_clip
    tbz w0, #31, 5f
    subs w23, w23, #1
    b.ne 1b
7:  mov x0, #0
    LEAVE
5:  add x9, x19, #SR_POS
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    cmp w10, w20
    ccmp w11, w21, #0, eq
    ccmp w12, w22, #0, eq
    cset w0, eq
    add w0, w0, #1
9:  LEAVE

; ---------------------------------------------------------------- the chests it remembers
; lists: x9 the list, w10 how many are valid
.macro VISITED
    ldr w9, [x21, #BR_HAVE]
    ldr w10, [x21, #GT_NVIS]
    tst w9, #(1 << M_VISITED)
    csel w10, w10, wzr, ne
    add x9, x20, #TG_VIS
.endm
.macro UNREACHED
    ldr w9, [x21, #BR_HAVE]
    ldr w10, [x21, #GT_NUNR]
    tst w9, #(1 << M_UNREACH)
    csel w10, w10, wzr, ne
    add x9, x20, #TG_UNR
.endm
; find(x9 list, w10 how many, w1, w2, w3) -> x11 the entry or 0. Leaf, keeps x9 and w10
Lfind:
    mov w12, w10
    mov x11, x9
1:  cbz w12, 2f
    ldp w13, w14, [x11]
    ldr w15, [x11, #8]
    cmp w13, w1
    ccmp w14, w2, #0, eq
    ccmp w15, w3, #0, eq
    b.eq 3f
    add x11, x11, #12
    sub w12, w12, #1
    b 1b
2:  mov x11, #0
3:  ret
; put(x9 list, w10 how many, w1, w2, w3): behind the last one. Leaf
Lput:
    add w11, w10, w10, lsl #1
    add x11, x9, w11, uxtw #2
    stp w1, w2, [x11]
    str w3, [x11, #8]
    ret
; known(w1, w2, w3) -> w0 1: in one of the two. Leaf but for Lfind
Lknown:
    mov x16, x30
    VISITED
    bl Lfind
    cbnz x11, 1f
    UNREACHED
    bl Lfind
1:  cmp x11, #0
    cset w0, ne
    ret x16

.macro MTTLX m                          ; x9 ticks
    mov x11, x9
    MTTL \m, x11
.endm
; setvisited(): setVisitedBlockPos of the target
Lsetvisited:
    ENTER
    TPOS
    VISITED
    bl Lfind
    cbnz x11, 1f
    bl Lput
    add w10, w10, #1
1:  str w10, [x21, #GT_NVIS]
    cmp w10, #VISMAXN
    b.gt 8f
    mov x9, #KEEP
    MTTLX M_VISITED
    LEAVE
8:  bl Lcooldown
    LEAVE
; unreach(): markVisitedBlockPosAsUnreachable
Lunreach:
    ENTER
    TPOS
    VISITED
    bl Lfind
    cbz x11, 2f
    sub w12, w12, #1                    ; those behind it move up
1:  cbz w12, 11f
    ldr x13, [x11, #12]
    ldr w14, [x11, #20]
    str x13, [x11]
    str w14, [x11, #8]
    add x11, x11, #12
    sub w12, w12, #1
    b 1b
11: sub w10, w10, #1
2:  mov w26, w10
    UNREACHED
    bl Lfind
    cbnz x11, 3f
    bl Lput
    add w10, w10, #1
3:  cmp w10, #UNRMAXN
    b.gt 8f
    str w10, [x21, #GT_NUNR]
    str w26, [x21, #GT_NVIS]
    mov x9, #KEEP
    MTTLX M_VISITED
    mov x9, #KEEP
    MTTLX M_UNREACH
    LEAVE
8:  bl Lcooldown
    LEAVE

; notarget(): stopTargetingCurrentTarget
Lnotarget:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    str wzr, [x21, #GT_TICKS]
    str wzr, [x21, #GT_HAS]
    mov x0, x19
    bl _nav_stop
    MCLR M_WALK
    ldp x29, x30, [sp], #16
    ret
; forget(): clearMemoriesAfterMatchingTargetFound
Lforget:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lnotarget
    MCLR M_VISITED
    MCLR M_UNREACH
    ldp x29, x30, [sp], #16
    ret
; cooldown(): enterCooldownAfterNoMatchingTargetFound
Lcooldown:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lforget
    mov w9, #140
    str w9, [x21, #GT_COOL]
    MSET M_COOL
    ldp x29, x30, [sp], #16
    ret
; travel(): onStartTravelling: nothing is open any more. Leaf
Ltravel:
    strb wzr, [x19, #GG_OPEN]
    strb wzr, [x19, #GG_STATE]
    LSTP wzr, wzr, x21, GT_STATE      ; and GT_ACT
    str wzr, [x21, #GT_TICKS]
    ret
; towards(): walkTowardsTarget
Ltowards:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    TPOS
    bl _br_look_block
    fmov s0, #1.0
    mov w4, #0
    bl _br_walk_block
    ldp x29, x30, [sp], #16
    ret
; halt(): stopInPlace
Lhalt:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    bl _nav_stop
    str wzr, [x19, #EN_SPEED]
    str xzr, [x19, #EN_MOVE]
    str xzr, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+16]
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- TransportItemsBetweenContainers
; jumps when somebody or a knot holds its lead (isLeashed: 1 to 3); x19 the golem
.macro LEASHED yes
    stp x29, x30, [sp, #-16]!
    mov x0, x19
    bl _lead_on
    ldp x29, x30, [sp], #16
    sub w0, w0, #1
    cmp w0, #3
    b.lo \yes
.endm
Lcarry_start:
    ldr w9, [x21, #BR_HAVE]
    mov w10, #(1 << M_PANIC)
    movk w10, #((1 << M_COOL) >> 16), lsl #16
    tst w9, w10
    b.ne 1f
    LEASHED 1f
    ldr w9, [x20, #AI_FLAGS]
    orr w9, w9, #AIF_SURFACE            ; it aims at the chest, not at the ground above it
    str w9, [x20, #AI_FLAGS]
    mov w0, #1
    ret
1:  mov w0, #0
    ret
Lcarry_stop:
    mov x10, x30
    bl Ltravel
    ldr w9, [x20, #AI_FLAGS]
    and w9, w9, #~AIF_SURFACE
    str w9, [x20, #AI_FLAGS]
    ret x10
Lcarry_tick:
    ldr w9, [x21, #BR_HAVE]
    mov w10, #(1 << M_PANIC)
    movk w10, #((1 << M_COOL) >> 16), lsl #16
    tst w9, w10
    b.ne 2f
    LEASHED 2f
    b 1f
2:  mov w0, #0
    ret
1:  ENTER 16
    bl Lvalid                           ; updateInvalidTarget
    cbnz w0, 3f
    bl Lnotarget
    bl Lsearch
    cbz w0, 2f
    bl Ltravel
    bl Lsetvisited
    ldr w9, [x21, #GT_HAS]
    cbnz w9, 8f
    b 21f
2:  bl Lcooldown
21: bl Lcarry_stop                      ; it stops, but the behaviour runs on until its next tick
    b 8f
3:  ldr w9, [x21, #GT_STATE]
    cmp w9, #TS_QUEUE
    b.ne 4f
    bl Lothers
    cbnz w0, 8f
    str wzr, [x21, #GT_STATE]
    bl Ltowards
4:  ldr w9, [x21, #GT_STATE]
    cbnz w9, 6f
    bl Lcenter
    fmov d3, #3.0
    bl Lwithin
    cbz w0, 41f
    bl Lothers
    cbz w0, 41f
    bl Lhalt
    mov w9, #TS_QUEUE
    str w9, [x21, #GT_STATE]
    b 8f
41: bl Lcenter
    fmov d5, d1
    bl Lreach
    fmov d1, d5
    bl Lwithin
    cbz w0, 5f
    TPOS
    mov x4, sp
    bl Lbox
    cbz w0, 42f
    mov x0, sp
    bl Ldecide
    str w0, [x21, #GT_ACT]
    mov w9, #TS_ACT
    str w9, [x21, #GT_STATE]
    b 7f
42: bl Lnotarget
    bl Ltravel
    b 8f
5:  bl Ltowards
    b 8f
6:  cmp w9, #TS_ACT
    b.ne 8f
7:  bl Lact
8:  mov w0, #1
    LEAVE

; valid() -> w0 1: hasValidTarget
Lvalid:
    ENTER 16
    ldr w9, [x21, #GT_HAS]
    cbz w9, 8f
    ldr x0, [x19, #EN_LEVEL]
    TPOS
    bl _lvl_get
    bl Lwanted
    cbz w0, 8f
    ldr w0, [x20, #TG_ST]
    bl Lwanted
    cbz w0, 8f
    TPOS
    mov x4, sp
    bl Lbox
    cbz w0, 8f
    ldp x9, x10, [sp]
    ldr x11, [x20, #TG_BE]              ; still the same block entity
    cmp x9, x11
    ccmp x10, x11, #4, ne
    b.ne 8f
    ldr w9, [x21, #GT_STATE]
    cbnz w9, 7f
    ; hasValidTravellingPath
    mov w9, #AI_PATH
    add x0, x20, x9
    ldr w9, [x0, #PH_HAS]
    cbnz w9, 1f
    mov x0, x19
    TPOS
    mov w4, #0
    bl _nav_create
1:  mov x26, x0
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    cbz x26, 2f
    ldr w9, [x26, #PH_LEN]
    cbz w9, 2f
    add x10, x26, #PH_NODES - 16
    add x10, x10, w9, uxtw #4
    ldp w11, w12, [x10]
    ldr w13, [x10, #8]
    scvtf d0, w11
    scvtf d1, w12
    scvtf d2, w13
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
2:  bl Lup
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    bl Lreach
    bl Lwithin
    cbz w0, 3f
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl Lsees
    cbnz w0, 7f
    b 4f
3:  cbz x26, 7f
4:  bl Lunreach
8:  mov w0, #0
    LEAVE
7:  mov w0, #1
    LEAVE

; others() -> w0 1: isAnotherMobInteractingWithTarget: another golem has one of its halves open
Lothers:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    LDG w9, Lnops
    mov x0, #0
    cbz w9, 1f                          ; nobody has anything open
    mov x0, x19
    ADR x1, Lholds
    fmov d0, #12.0
    fmov d1, #12.0
    bl _land_any
1:  cmp x0, #0
    cset w0, ne
    ldp x29, x30, [sp], #16
    ret
; holds(EN* self, EN* it) -> w0 1: it has the target of the first open
Lholds:
    ENTER
    ldr w9, [x1, #EN_TYPE]
    ldr w10, [x0, #EN_TYPE]
    cmp w9, w10
    b.ne 8f
    ldrb w9, [x1, #GG_OPEN]
    cbz w9, 8f
    LLDP w26, w27, x1, GG_CHEST
    ldr w28, [x1, #GG_CHEST+8]
    ldr x20, [x0, #EN_AI]
    ldr x0, [x0, #EN_LEVEL]
    TPOS
    cmp w1, w26
    ccmp w2, w27, #0, eq
    ccmp w3, w28, #0, eq
    b.eq 7f
    bl Lconn
    cbz w0, 8f
    cmp w1, w26
    ccmp w2, w27, #0, eq
    ccmp w3, w28, #0, eq
    b.eq 7f
8:  mov w0, #0
    LEAVE
7:  mov w0, #1
    LEAVE

; search() -> w0 1: getTransportTarget: the nearest wanted chest it has not been to, in the order of the chunks and of
; their block entity maps when two are as near
Lsearch:
    ENTER 64                            ; [sp] BE*[2], +16 its block, +32 how far it looks: sideways, up
    ldp d8, d9, [x19, #EN_POS]
    ldr d10, [x19, #EN_POS+16]
    fcvtms w9, d8
    fcvtms w10, d9
    fcvtms w11, d10
    stp w9, w10, [sp, #16]
    str w11, [sp, #24]
    ldr w12, [x20, #AI_FLAGS]
    mov w13, #32
    mov w14, #8
    mov w15, #1
    tst w12, #AIF_SEATED
    csel w13, w15, w13, ne
    csel w14, w15, w14, ne
    stp w13, w14, [sp, #32]
    lsr w13, w13, #4
    add w13, w13, #1
    str w13, [sp, #40]                  ; chunks around its own
    asr w9, w9, #4
    asr w11, w11, #4
    sub w9, w9, w13
    stp w9, wzr, [sp, #44]
    sub w26, w11, w13                   ; chunk z
    LFS s11, 0x7f7fffff                 ; f32::MAX
    fcvt d11, s11
    mov x28, #0                         ; the best one's chunk
1:  ldr w25, [sp, #44]                  ; chunk x
2:  ldr x0, [x19, #EN_LEVEL]
    mov w1, w25
    mov w2, w26
    bl _lvl_chunk
    cbz x0, 6f
    mov x23, x0
    ldr x24, [x0, #CH_BE]
3:  cbz x24, 6f
    ldr w9, [x24, #BE_KIND]
    cmp w9, #KIND_BOX
    b.ne 5f
    ldr w9, [x24, #BE_NITEMS]
    cmp w9, #27
    b.ne 5f
    ldp w1, w2, [x24, #BE_POS]
    ldr w3, [x24, #BE_POS+8]
    ldp w9, w10, [sp, #16]
    ldr w11, [sp, #24]
    ldp w12, w13, [sp, #32]
    subs w9, w9, w1
    cneg w9, w9, mi
    cmp w9, w12
    b.gt 5f
    subs w11, w11, w3
    cneg w11, w11, mi
    cmp w11, w12
    b.gt 5f
    subs w10, w10, w2
    cneg w10, w10, mi
    cmp w10, w13
    b.gt 5f
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    fsub d0, d0, d8
    fsub d1, d1, d9
    fsub d2, d2, d10
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d12, d0, d2
    fcmp d12, d11
    b.gt 5f
    b.ne 4f
    cmp x28, x23
    b.ne 5f
    mov x0, x23
    mov x1, x24
    ldr x2, [x20, #TG_BE]
    bl Lbefore
    cbz w0, 5f
4:  mov x4, sp
    ldp w1, w2, [x24, #BE_POS]
    ldr w3, [x24, #BE_POS+8]
    bl Lbox
    cbz w0, 5f
    ldr x0, [x19, #EN_LEVEL]
    ldp w1, w2, [x24, #BE_POS]
    ldr w3, [x24, #BE_POS+8]
    bl _lvl_get
    mov w27, w0
    bl Lwanted
    cbz w0, 5f
    ldp w1, w2, [x24, #BE_POS]
    ldr w3, [x24, #BE_POS+8]
    bl Lknown
    cbnz w0, 5f
    ldr x0, [x19, #EN_LEVEL]
    ldp w1, w2, [x24, #BE_POS]
    ldr w3, [x24, #BE_POS+8]
    bl Lconn
    cbz w0, 41f
    stp w1, w2, [sp, #48]
    str w3, [sp, #56]
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_be
    cbz x0, 41f
    ldp w1, w2, [sp, #48]
    ldr w3, [sp, #56]
    bl Lknown
    cbnz w0, 5f
41: fmov d11, d12
    mov x28, x23
    ldr x9, [x24, #BE_POS]
    ldr w10, [x24, #BE_POS+8]
    str x9, [x20, #TG_POS]
    LSTP w10, w27, x20, TG_POS+8      ; and TG_ST
    str x24, [x20, #TG_BE]
5:  ldr x24, [x24, #BE_NEXT]
    b 3b
6:  add w25, w25, #1
    ldr w9, [sp, #44]
    ldr w10, [sp, #40]
    add w9, w9, w10, lsl #1
    cmp w25, w9
    b.le 2b
    add w26, w26, #1
    ldr w9, [sp, #24]
    asr w9, w9, #4
    add w9, w9, w10
    cmp w26, w9
    b.le 1b
    cmp x28, #0
    cset w0, ne
    str w0, [x21, #GT_HAS]
    LEAVE
; before(x0 CH*, x1 BE*, x2 BE*) -> w0 1: the first comes before the second in the chunk's HashMap: by bucket, then as they
; were put in, which is in the order of x, y and z. Leaf
Lbefore:
    ldr x9, [x0, #CH_BE]
    mov w10, #0
1:  cbz x9, 2f
    ldr w11, [x9, #BE_KIND]
    cmp w11, #KIND_BOX
    cinc w10, w10, eq
    ldr x9, [x9, #BE_NEXT]
    b 1b
2:  mov w11, #16                        ; the table doubles when it is three quarters full
3:  add w12, w11, w11, lsl #1
    cmp w10, w12, lsr #2
    b.ls 4f
    lsl w11, w11, #1
    b 3b
4:  sub w11, w11, #1
.macro BUCKET w, be
    ldp w12, w13, [\be, #BE_POS]
    ldr w14, [\be, #BE_POS+8]
    mov w15, #31
    madd w13, w14, w15, w13             ; Vec3i.hashCode
    madd w13, w13, w15, w12
    eor w13, w13, w13, lsr #16
    and \w, w13, w11
.endm
    BUCKET w3, x1
    BUCKET w4, x2
    cmp w3, w4
    b.ne 8f
    mov w5, #0
5:  ldr w3, [x1, w5, uxtw #2]           ; BE_POS is 0
    ldr w4, [x2, w5, uxtw #2]
    cmp w3, w4
    b.ne 8f
    add w5, w5, #1
    cmp w5, #3
    b.lo 5b
8:  cset w0, lt
    ret

; ---------------------------------------------------------------- at the chest
; looks into both halves of BE*[2] at x26, w27 of them: sees what is there
; look(x0 BE*[2]) -> w0 bit 0: something in it, bit 1: an item like the one it holds
Llook:
    ldr w12, [x19, #EN_EQUIP + SK_ITEM]
    ldp x10, x11, [x0]
    mov w0, #0
1:  cbz x10, 3f
    add x13, x10, #BE_ITEMS
    mov w14, #27
2:  ldp w15, w16, [x13], #SK_SIZE       ; SK_ITEM, SK_COUNT
    cmp w16, #0
    ccmp w15, #0, #4, gt
    b.eq 21f
    orr w0, w0, #1
    cmp w15, w12
    b.ne 21f
    orr w0, w0, #2
21: subs w14, w14, #1
    b.ne 2b
    mov x10, x11
    mov x11, #0
    b 1b
3:  ret
; decide(x0 BE*[2]) -> w0 GG_STATE for it: getReachedInteraction
Ldecide:
    mov x17, x30
    bl Llook
    ldr w9, [x19, #EN_EQUIP + SK_ITEM]
    cbz w9, 1f
    cbz w0, 2f                          ; matchesLeavingItemsRequirement: empty, or one like it
    tbnz w0, #1, 2f
    mov w0, #4
    ret x17
2:  mov w0, #3
    ret x17
1:  eor w0, w0, #1
    add w0, w0, #1
    ret x17

; act(): onReachedTarget: 60 ticks at the open chest
Lact:
    ENTER 16
    bl Lcenter
    fmov d3, #2.0
    bl Lwithin
    cbz w0, 8f
    TPOS
    mov x4, sp
    bl Lbox
    mov w26, w0
    cbz w0, 7f
    ldr w9, [x21, #GT_TICKS]
    add w27, w9, #1
    str w27, [x21, #GT_TICKS]
    TPOS
    bl _br_look_block
    bl Lhalt
    ldr w28, [x21, #GT_ACT]
    cbz w28, 5f
    cmp w27, #1
    b.ne 2f
    ldr x0, [sp]
    mov w1, #1
    bl Llid
    cmp w26, #2
    b.ne 1f
    ldr x0, [sp, #8]
    mov w1, #1
    bl Llid
1:  ldr x9, [x20, #TG_POS]
    ldr w10, [x20, #TG_POS+8]
    add x11, x19, #GG_CHEST
    str x9, [x11]
    str w10, [x11, #8]
    mov w9, #1
    strb w9, [x19, #GG_OPEN]
    strb w28, [x19, #GG_STATE]
2:  cmp w27, #9
    b.ne 3f
    ADR x9, Ls_act
    sub w10, w28, #1
    ldr w1, [x9, w10, uxtw #2]
    mov x0, x19
    fmov s0, #1.0
    fmov s1, #1.0
    bl _land_play
3:  cmp w27, #60
    b.ne 5f
    ldrb w9, [x19, #GG_OPEN]
    cmp w26, #1                         ; a double chest is left to _golem_chests
    ccmp w9, #1, #0, eq
    b.ne 4f
    ldr x0, [sp]
    mov w1, #0
    bl Llid
4:  strb wzr, [x19, #GG_OPEN]
5:  cmp w27, #60
    b.lt 9f
    ; doReachedTargetInteraction
    mov x0, sp
    bl Ldecide
    mov x1, sp
    cmp w0, #1
    b.ne 6f
    mov x0, sp
    bl Ltake
    b 8f
6:  cmp w0, #3
    b.ne 7f
    mov x0, sp
    bl Lgive
    b 8f
7:  bl Lnotarget
8:  bl Ltravel
9:  LEAVE

; take(x0 BE*[2]): pickUpItems: up to 16 of the first stack
Ltake:
    ENTER SK_SIZE
    ldp x25, x26, [x0]
1:  mov w27, #0                         ; one of them has something: Ldecide saw it
2:  add x23, x25, #BE_ITEMS
    add x23, x23, x27, lsl #5
    ldp w9, w10, [x23]
    cmp w10, #0
    ccmp w9, #0, #4, gt
    b.ne 3f
    add w27, w27, #1
    cmp w27, #27
    b.lo 2b
    mov x25, x26
    mov x26, #0
    cbnz x25, 1b
    b 9f
3:  stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov w28, #16
    cmp w10, w28
    csel w28, w10, w28, lt
    subs w24, w10, w28                  ; what stays
    b.eq 4f
    mov x0, sp
    mov x1, x23
    bl _item_copy
    str w24, [sp, #SK_COUNT]
4:  add x0, x19, #EN_EQUIP
    mov x1, x23
    bl _item_copy
    str w28, [x19, #EN_EQUIP + SK_COUNT]
    mov x0, x25
    mov w1, w27
    mov x2, sp
    bl _be_set_item
    mov x0, x19
    mov w1, #0
    fmov s0, #2.0                       ; setGuaranteedDrop
    bl _gear_set_chance
9:  bl Lforget
    LEAVE

; give(x0 BE*[2]): putDownItem: into every slot in turn that is empty or has more of it
Lgive:
    ENTER SK_SIZE
    ldp x25, x26, [x0]
1:  mov w27, #0
2:  add x23, x25, #BE_ITEMS
    add x23, x23, x27, lsl #5
    ldp w9, w10, [x23]
    cmp w10, #0
    ccmp w9, #0, #4, gt
    b.ne 3f
    mov x0, x25
    mov w1, w27
    add x2, x19, #EN_EQUIP
    bl _be_set_item
    b 7f
3:  mov x0, x23
    add x1, x19, #EN_EQUIP
    bl _item_same
    cbz w0, 5f
    mov x0, x23
    bl _item_max
    ldr w9, [x23, #SK_COUNT]
    subs w28, w0, w9                    ; room
    b.le 5f
    ldr w10, [x19, #EN_EQUIP + SK_COUNT]
    cmp w10, w28
    csel w11, w10, w28, lt
    add w24, w9, w11
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x0, sp
    mov x1, x23
    bl _item_copy
    str w24, [sp, #SK_COUNT]
    mov x0, x25
    mov w1, w27
    mov x2, sp
    bl _be_set_item
    ldr w10, [x19, #EN_EQUIP + SK_COUNT]
    subs w10, w10, w28
    b.le 6f
    str w10, [x19, #EN_EQUIP + SK_COUNT]
5:  add w27, w27, #1
    cmp w27, #27
    b.lo 2b
    mov x25, x26                        ; the second half, when there is one
    mov x26, #0
    cbnz x25, 1b
    b 8f
6:  add x0, x19, #EN_EQUIP
    bl _item_clear
7:  bl Lforget
    LEAVE
8:  bl Lnotarget
    LEAVE

; ---------------------------------------------------------------- the other behaviours
.macro GATE at
    ADR x9, _bv_gate
    ldr x9, [x9, #\at]
    br x9
.endm
Lidle_start:
    HAVE M_COOL, 1f
    mov w0, #0
    ret
1:  GATE BV_START
Lidle_tick:
    GATE BV_TICK
Lidle_stop:
    GATE BV_STOP

Lstroll_start:
    LACKS M_WALK, 1f
    mov w0, #0
    ret
1:  ENTER 32
    mov x0, x19
    mov w1, #2
    mov w2, #2
    mov x3, sp
    bl _ai_rand_land
    cbz w0, 2f
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    fmov s3, #1.0
    bl _br_walk_point
2:  mov w0, #1
    LEAVE

; ---- doors: BE_X the last node's x and y, BE_ORDER its z and 1 when there is one, BE_AUX the cooldown
Ldoors_start:
    LACKS M_PATH, 8f
    mov w9, #AI_PATH
    add x9, x20, x9
    ldr w10, [x9, #PH_HAS]
    cbz w10, 8f
    ldp w10, w11, [x9, #PH_LEN]         ; and PH_NEXT
    cbz w11, 8f
    cmp w11, w10
    b.ge 8f
    add x9, x9, #PH_NODES
    add x9, x9, w11, uxtw #4
    ldr x10, [x9]
    ldr w11, [x9, #8]
    orr x11, x11, #(1 << 32)
    ldp x12, x13, [x22, #BE_X]
    cmp x10, x12
    ccmp x11, x13, #0, eq
    mov w14, #20
    b.eq 1f
    ldr w14, [x22, #BE_AUX]
    sub w14, w14, #1
    str w14, [x22, #BE_AUX]
    cmp w14, #0
    b.gt 8f
1:  str w14, [x22, #BE_AUX]
    stp x10, x11, [x22, #BE_X]
    ENTER
    mov x26, x9
    sub x0, x26, #16                    ; the one behind it is remembered open or not, the one ahead when it opens it
    mov w1, #1
    bl Lpass
    mov x0, x26
    mov w1, #0
    bl Lpass
    mov x0, x26
    bl Lshut
    mov w0, #1
    LEAVE
8:  mov w0, #0
    ret
; door(x0 i32[3]) -> w0 0 no door it can open, 1 a shut one, 2 an open one; w1 the state
Ldoor:
    ENTER
    ldp w1, w2, [x0]
    ldr w3, [x0, #8]
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_get
    mov w26, w0
    cbz w0, 9f
    bl _st_rec
    ldrh w1, [x0, #ST_BLOCK]
    LDG w0, Lt_doors
    bl _tag_has
    cbz w0, 9f
    mov w0, w26
    CSTR x1, "open"
    bl _st_get_str
    cbz x0, 9f
    ldrb w9, [x0]
    cmp w9, #'t'
    mov w0, #1
    cinc w0, w0, eq
9:  mov w1, w26
    LEAVE
; swing(x0 i32[3], w1 its state, w2 1 opens 0 shuts): DoorBlock.setOpen
Lswing:
    ENTER
    mov x26, x0
    mov w27, w2
    mov w0, w1
    CSTR x2, "true"
    CSTR x3, "false"
    cmp w27, #0
    csel x2, x2, x3, ne
    CSTR x1, "open"
    bl _st_with
    mov w4, w0
    ldr x0, [x19, #EN_LEVEL]
    ldp w1, w2, [x26]
    ldr w3, [x26, #8]
    mov w5, #10
    bl _lvl_set
    ldr x0, [x19, #EN_LEVEL]
    add x0, x0, #LVL_RNG
    bl _lr_float
    LFS s1, 0x3dcccccd                  ; 0.1
    fmul s0, s0, s1
    LFS s1, 0x3f666666                  ; 0.9
    fadd s4, s0, s1
    fmov s3, #1.0
    LDG w1, Ls_dopen
    LDG w2, Ls_dclose
    cmp w27, #0
    csel w1, w1, w2, ne
    ldp w9, w10, [x26]
    ldr w11, [x26, #8]
    fmov d5, #0.5
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fadd d0, d0, d5
    fadd d1, d1, d5
    fadd d2, d2, d5
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_sound
    LEAVE
; pass(x0 i32[3], w1 1 = remember an open one too): a door on its way
Lpass:
    ENTER
    mov x26, x0
    mov w27, w1
    bl Ldoor
    cbz w0, 9f
    cmp w0, #2
    b.eq 1f
    mov x0, x26
    mov w2, #1
    bl Lswing
    b 2f
1:  cbz w27, 9f
2:  HAVE M_DOORS, 3f
    str wzr, [x21, #GT_NDOOR]
    MSET M_DOORS
3:  add x9, x20, #TG_DOOR
    ldr w10, [x21, #GT_NDOOR]
    ldp w1, w2, [x26]
    ldr w3, [x26, #8]
    bl Lfind
    cbnz x11, 9f
    cmp w10, #DOORS
    b.hs 9f
    bl Lput
    add w10, w10, #1
    str w10, [x21, #GT_NDOOR]
9:  LEAVE
; shut(x0 the node ahead; the one behind lies before it): closeDoorsThatIHaveOpenedOrPassedThrough: all the others are
; forgotten, and shut within three blocks
Lshut:
    ENTER 16
    mov x26, x0
    LACKS M_DOORS, 9f
    ldr w28, [x21, #GT_NDOOR]
    str wzr, [x21, #GT_NDOOR]
    add x27, x20, #TG_DOOR
1:  cbz w28, 9f
    sub w28, w28, #1
    ldp w1, w2, [x27], #12
    ldur w3, [x27, #-4]
    stp w1, w2, [sp]
    str w3, [sp, #8]
    ldp w9, w10, [x26]
    ldr w11, [x26, #8]
    cmp w1, w9
    ccmp w2, w10, #0, eq
    ccmp w3, w11, #0, eq
    b.eq 2f
    ldp w9, w10, [x26, #-16]
    ldur w11, [x26, #-8]
    cmp w1, w9
    ccmp w2, w10, #0, eq
    ccmp w3, w11, #0, eq
    b.ne 3f
2:  add x9, x20, #TG_DOOR
    ldr w10, [x21, #GT_NDOOR]
    bl Lput
    add w10, w10, #1
    str w10, [x21, #GT_NDOOR]
    b 1b
3:  scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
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
    fmov d1, #9.0
    fcmp d0, d1
    b.ge 1b
    mov x0, sp
    bl Ldoor
    cmp w0, #2
    b.ne 1b
    mov x0, sp
    mov w2, #0
    bl Lswing
    b 1b
9:  LEAVE

; ---------------------------------------------------------------- its tick
Lsync:                                  ; what the model reads of its antenna. x0 stays
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov w1, #0
    bl _mount_saddle
    cbz x0, 1f
    ldr w9, [x0, #SK_ITEM]
    cbz w9, 2f
    bl _entm_stack_state
    b 1f
2:  mov w0, #0
1:  mov w9, w0
    ldr x0, [sp, #16]
    str w9, [x0, #LD_D7]
    ldp x29, x30, [sp], #32
    ret

; step(EN*): setupAnimationStates and, after the living tick, updateWeathering
Lstep:
    ENTER 32                            ; a JavaRandom's 24 bytes
    mov x19, x0
    ldr w22, [x19, #EN_AGE]
    ldrb w20, [x19, #GG_STATE]
    str w20, [x19, #LD_D6]
    add w23, w22, #1
    cbz w20, 2f
    str wzr, [x19, #LD_D1]
    str wzr, [x19, #GG_IDLE]
    add x9, x19, #LD_D1
    mov w10, #1                         ; the animations of the other states stop
1:  ldr w11, [x9, w10, uxtw #2]
    cmp w11, #0
    csel w11, w11, w23, ne
    cmp w10, w20
    csel w11, w11, wzr, eq
    str w11, [x9, w10, uxtw #2]
    add w10, w10, #1
    cmp w10, #4
    b.ls 1b
    b 5f
2:  add x9, x19, #LD_D2
    stp wzr, wzr, [x9]
    stp wzr, wzr, [x9, #8]
    ldr w9, [x19, #GG_IDLE]
    cmp w9, w22
    b.ne 3f
    str w23, [x19, #LD_D1]
    b 4f
3:  cbnz w9, 4f
    ldrsw x9, [x19, #EN_ID]
    sxtw x10, w22
    eor x1, x9, x10
    mov x0, sp
    bl _lr_seed
    mov x0, sp
    mov w1, #40
    bl _lr_bound
    add w9, w22, w0
    add w9, w9, #200
    str w9, [x19, #GG_IDLE]
4:  ldr w9, [x19, #GG_IDLE]
    add w9, w9, #10
    cmp w9, w22
    b.ne 5f
    str wzr, [x19, #GG_IDLE]
    mov x0, x19
    bl Lage
    ADR x10, Ls_spin
    ldr w1, [x10, w9, uxtw #2]
    bl Lhear
5:  ldr w9, [x19, #EN_FLAGS]
    mov w10, #(EF2_ALIVE | EF2_REMOVED)
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
    b.ne 9f
    ldr x24, [x19, #EN_LEVEL]
    ldr x25, [x24, #LVL_TIME]
    ldr x26, [x19, #GG_NEXT]
    cmn x26, #2
    b.eq 9f
    cmn x26, #1
    b.ne 6f
    bl Lwait
    add x0, x0, x25
    str x0, [x19, #GG_NEXT]
    b 9f
6:  ldr w27, [x19, #LD_D0]
    cmp w27, #3
    b.ge 7f
    cmp x25, x26
    b.lt 9f
    add w27, w27, #1
    str w27, [x19, #LD_D0]
    mov x0, #0
    cmp w27, #3
    b.ge 61f
    bl Lwait
    add x0, x0, x26
61: str x0, [x19, #GG_NEXT]
    b 9f
7:  mov x0, x19                         ; oxidized: on air it may become a statue
    bl Lcell
    mov x0, x24
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tst w9, #SF_AIR
    b.eq 9f
    add x0, x24, #LVL_RNG
    bl _lr_float
    LFS s1, 0x3bbe0ded                  ; 0.0058
    fcmp s0, s1
    b.hi 9f
    mov x0, x19
    bl _golem_statue
9:  LEAVE
; wait() -> x0: 504000 to 552000 ticks, from the level's random
Lwait:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x24, #LVL_RNG
    MOV32 w1, 48001
    bl _lr_bound
    MOV32 w9, 504000
    add w0, w0, w9
    ldp x29, x30, [sp], #16
    ret
; cell(x0 EN*) -> w1, w2, w3: the block it stands in. Leaf
Lcell:
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    ret
; hear(x19 EN*, w1 sound): at its feet at 1/1, also from a silent one
Lhear:
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr x0, [x19, #EN_LEVEL]
    fmov s3, #1.0
    fmov s4, #1.0
    b _lvl_sound

; _golem_statue(EN*): turnToStatue: a statue in its pose stands there; what it held for sure falls
; down. The port's statues have no block entity, so its name is lost
FN _golem_statue
    ENTER
    mov x19, x0
    LRND 4
    CSTR x1, "copper_golem_pose"
    CSTR x2, "standing"
    CSTR x9, "sitting"
    CSTR x10, "running"
    CSTR x11, "star"
    cmp w0, #1
    csel x2, x9, x2, eq
    cmp w0, #2
    csel x2, x10, x2, eq
    cmp w0, #3
    csel x2, x11, x2, eq
    LDG w0, Lb_statue
    tbnz w0, #31, 9f
    bl _st_with
    mov w20, w0
    ldr s0, [x19, #EN_YAW]              ; Direction.fromYRot
    fcvt d0, s0
    ADR x9, Lrad90
    ldr s1, [x9]
    fcvt d1, s1
    fdiv d0, d0, d1
    fmov d1, #0.5
    fadd d0, d0, d1
    fcvtms w9, d0
    ands w9, w9, #3
    CSTR x1, "facing"
    CSTR x2, "south"
    CSTR x10, "west"
    CSTR x11, "north"
    CSTR x12, "east"
    cmp w9, #1
    csel x2, x10, x2, eq
    cmp w9, #2
    csel x2, x11, x2, eq
    cmp w9, #3
    csel x2, x12, x2, eq
    mov w0, w20
    bl _st_with
    CSTR x1, "waterlogged"
    CSTR x2, "false"
    bl _st_with
    mov w4, w0
    mov x0, x19
    bl Lcell
    ldr x0, [x19, #EN_LEVEL]
    mov w5, #3
    bl _lvl_set
    tbnz w0, #31, 9f
    mov w22, #0                         ; dropPreservedEquipment
2:  mov x0, x19
    mov w1, w22
    bl _gear_chance
    fmov s1, #1.0
    fcmp s0, s1
    b.le 3f
    add x0, x19, #EN_EQUIP
    add x0, x0, x22, lsl #5
    movi d0, #0
    bl Lfall
3:  add w22, w22, #1
    cmp w22, #6
    b.lo 2b
    mov x0, x19
    mov w1, #0
    bl _mount_saddle
    cbz x0, 4f
    movi d0, #0
    bl Lfall
4:  strb wzr, [x19, #GG_OPEN]
    ADR x9, _ie_nodrops                 ; its lead falls only under the rule entity_drops
    ldr w9, [x9]
    cmp w9, #0
    cset w1, eq
    mov x0, x19
    bl _lead_drop
    LDG w1, Ls_statue
    bl Lhear
    mov x0, x19
    bl _ent_remove
9:  LEAVE

; fall(x19 EN*, x0 SK*, d0 how high above its feet): the stack falls down there and is gone from it
Lfall:
    ldr w9, [x0, #SK_ITEM]
    ldr w10, [x0, #SK_COUNT]
    cbz w9, 1f
    cmp w10, #0
    b.le 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x1, x0
    fmov d3, d0
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fadd d1, d1, d3
    ldr x0, [x19, #EN_LEVEL]
    bl _ent_drop
    ldr x0, [sp, #16]
    bl _item_clear
    ldp x29, x30, [sp], #32
1:  ret

; ---------------------------------------------------------------- clicks
; click(EN*, w1 item, LVL*, SK*) -> PR_*, -1 = nothing for it: CopperGolem.mobInteract
Lclick:
    ENTER
    mov x19, x0
    mov w20, w1
    ldr x21, [x19, #EN_LEVEL]
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 8f
    cbnz w1, 2f
    ldr w9, [x19, #EN_EQUIP + SK_ITEM]
    cbz w9, 8f
    ; BehaviorUtils.throwItem: from 0.3 below its eyes towards the player's feet
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    LFS s4, 0x3e99999a                  ; 0.3
    fcvt d8, s4
    LDW w9, x19, E_EYE
    fmov s3, w9
    fcvt d3, s3
    fsub d3, d3, d8
    fadd d1, d1, d3
    mov x0, x21
    add x1, x19, #EN_EQUIP
    bl _ent_drop
    cbz x0, 1f
    ADR x9, _ai_player
    ldp d0, d1, [x9, #PV_POS]
    ldr d2, [x9, #PV_POS+16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d3, d0, d0
    fmul d4, d1, d1
    fmul d5, d2, d2
    fadd d3, d3, d4
    fadd d3, d3, d5
    fsqrt d3, d3
    LFD d4, 0x3ee4f8b588e368f1          ; 1.0e-5
    fcmp d3, d4
    fdiv d0, d0, d3
    fdiv d1, d1, d3
    fdiv d2, d2, d3
    fmul d0, d0, d8
    fmul d1, d1, d8
    fmul d2, d2, d8
    movi d4, #0
    fcsel d0, d4, d0, mi
    fcsel d1, d4, d1, mi
    fcsel d2, d4, d2, mi
    stp d0, d1, [x0, #EN_VEL]
    str d2, [x0, #EN_VEL+16]
1:  add x0, x19, #EN_EQUIP
    bl _item_clear
    mov w0, #PR_USED
    LEAVE
2:  LDG w9, Li_shears
    cmp w20, w9
    b.ne 3f
    mov x0, x19
    mov x1, x21
    bl Lshear
    cbz w0, 3f
    mov w0, #PR_TOOL
    LEAVE
3:  ldr x22, [x19, #GG_NEXT]
    LDG w9, Li_comb
    cmp w20, w9
    b.ne 4f
    cmn x22, #2
    b.eq 8f
    mov x9, #WAXED
    str x9, [x19, #GG_NEXT]
    mov w1, #PH_WAXON
    bl Lsparks
    LDG w1, Ls_waxon
    bl Lhear
    mov w0, #PR_CONSUMED
    LEAVE
4:  LDG w0, Lt_axes
    mov w1, w20
    bl _tag_has
    cbz w0, 8f
    mov w23, #PH_WAXOFF
    cmn x22, #2
    b.eq 5f
    ldr w9, [x19, #LD_D0]
    cbz w9, 8f
    sub w9, w9, #1
    str w9, [x19, #LD_D0]
    mov w23, #PH_SCRAPE
5:  mov x9, #-1
    str x9, [x19, #GG_NEXT]
    LSAY x19, Ls_scrape
    mov w1, w23
    bl Lsparks
    mov w0, #PR_TOOL
    LEAVE
8:  mov w0, #-1
    LEAVE
; sparks(x19 EN*, w1 level event): on the block it stands in
Lsparks:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w9, w1
    mov x0, x19
    bl Lcell
    mov w4, w3
    mov w3, w2
    mov w2, w1
    mov w1, w9
    mov w5, #0
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_event
    ldp x29, x30, [sp], #16
    ret

; shear(EN*, LVL*) -> w0 1: CopperGolem.shear: the flower on its antenna falls from above it
Lshear:
    ENTER
    mov x19, x0
    mov w1, #0
    bl _mount_saddle
    cbz x0, 9f
    mov x20, x0
    ldr w1, [x0, #SK_ITEM]
    ldr w9, [x0, #SK_COUNT]
    cmp w9, #0
    ccmp w1, #0, #4, gt
    b.eq 8f
    LDG w0, Lt_shorn
    bl _tag_has
    cbz w0, 9f
    LSAY x19, Ls_shear
    mov x0, x20
    fmov d0, #1.5
    bl Lfall
    str wzr, [x19, #LD_D7]
    mov w0, #1
    LEAVE
8:  mov w0, #0
9:  LEAVE

; _golem_flower(EN*, EN *giver) -> w0 1: receive_gift: an iron golem next to it that has held out its poppy long enough puts
; it on the empty antenna, for good
FN _golem_flower
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x9, _land_copper_golem
    ldr w9, [x9, #LS_TYPE]
    ldr w10, [x19, #EN_TYPE]
    cmp w9, w10
    b.ne 8f
    ldp s0, s1, [x19, #EN_WIDTH]        ; its box meets the giver's, grown by 6, 2 and 6
    ldp s2, s3, [x20, #EN_WIDTH]
    fcvt d0, s0
    fcvt d1, s1
    fcvt d2, s2
    fcvt d3, s3
    fadd d0, d0, d2
    fmov d4, #0.5
    fmul d0, d0, d4
    fmov d4, #6.0
    fadd d0, d0, d4
    ldp d4, d5, [x19, #EN_POS]
    ldr d6, [x19, #EN_POS+16]
    ldp d16, d17, [x20, #EN_POS]
    ldr d18, [x20, #EN_POS+16]
    fabd d4, d4, d16
    fabd d6, d6, d18
    fcmp d4, d0
    b.pl 8f
    fcmp d6, d0
    b.pl 8f
    fmov d7, #2.0
    fadd d1, d1, d5
    fadd d1, d1, d7                     ; its head above the other's feet, and the other way round
    fcmp d1, d17
    b.le 8f
    fadd d3, d3, d17
    fadd d3, d3, d7
    fcmp d3, d5
    b.le 8f
    LDG w20, Li_poppy
    mov x0, x19
    mov w1, #1
    bl _mount_saddle
    cbz x0, 9f
    ldr w9, [x0, #SK_ITEM]
    cbnz w9, 8f
    mov w1, w20
    mov w2, #1
    bl _item_set
    mov x0, x19
    mov w1, #7
    fmov s0, #2.0
    bl _gear_set_chance
    mov x0, x19
    bl Lsync
    mov w0, #1
    LEAVE
8:  mov w0, #0
9:  LEAVE

; _golem_make(LVL*, d0, d1, d2, w1 weathering, s3 yaw) -> EN* or 0: CopperGolem.spawn: built from a pumpkin on copper, or
; out of a statue
FN _golem_make
    ENTER
    mov w20, w1
    fmov s8, s3
    ADR x9, _land_copper_golem
    ldr w1, [x9, #LS_TYPE]
    bl _ent_spawn
    cbz x0, 9f
    bl _land_new                        ; now: in its first tick it would forget its weathering
    mov x19, x0
    str w20, [x19, #LD_D0]
    str s8, [x19, #EN_YAW]
    str s8, [x19, #EN_PYAW]
    stp s8, s8, [x19, #EN_HEADYAW]
    stp s8, s8, [x19, #EN_PHEADYAW]
    LDG w1, Ls_spawn
    bl Lhear
    mov x0, x19
9:  LEAVE

; ---------------------------------------------------------------- built from blocks, and out of a statue
; stage(w0 state) -> w0 0..3 its weathering by its name, + 4 when it is waxed: getWeatherStateFromPattern
Lstage:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _st_rec
    ldrh w1, [x0, #ST_BLOCK]
    CSTR x0, "minecraft:block"
    bl _reg_name
    add x9, x0, #10                     ; behind minecraft:
    mov w0, #0
    ldrh w10, [x9]
    mov w11, #('w' | 'a' << 8)          ; waxed_
    cmp w10, w11
    b.ne 1f
    mov w0, #4
    add x9, x9, #6
1:  ldrb w10, [x9]
    cmp w10, #'e'                       ; exposed, weathered, oxidized
    cinc w0, w0, eq
    cmp w10, #'w'
    add w11, w0, #2
    csel w0, w11, w0, eq
    cmp w10, #'o'
    add w11, w0, #3
    csel w0, w11, w0, eq
    ldp x29, x30, [sp], #16
    ret
; _golem_build(LVL*, w1, w2, w3 where the pumpkin was, w4 the state of the copper under it) -> EN* or 0
FN _golem_build
    ENTER
    mov x19, x0
    fmov d3, #0.5
    scvtf d8, w1
    scvtf d9, w2
    scvtf d10, w3
    fadd d8, d8, d3
    fadd d10, d10, d3
    LFD d3, 0x3fa999999999999a          ; 0.05
    fadd d9, d9, d3
    mov w0, w4
    bl Lstage
    and w1, w0, #3
    mov x0, x19
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    fmov s3, wzr
    bl _golem_make
    LEAVE
; facing(w0 state) -> w0 its Direction: 2 north, 3 south, 4 west, 5 east
Lfacing:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    CSTR x1, "facing"
    bl _st_get_str
    mov w9, #'n'
    cbz x0, 1f
    ldrb w9, [x0]
1:  mov w0, #2
    cmp w9, #'s'
    cinc w0, w0, eq
    mov w10, #4
    cmp w9, #'w'
    csel w0, w10, w0, eq
    mov w10, #5
    cmp w9, #'e'
    csel w0, w10, w0, eq
    ldp x29, x30, [sp], #16
    ret
; _golem_chest(LVL*, w1, w2, w3 where the copper was, w4 its state, w5 the pumpkin's): replaceCopperBlockWithChest
FN _golem_chest
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w5
    mov w0, w4
    bl Lstage
    mov w24, w0
    mov w0, w23
    bl Lfacing
    mov w5, w0
    mov w4, w24
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _copper_chest
    mov w4, w0
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w5, #2
    bl _lvl_set
    LEAVE
; _golem_unstatue(LVL*, w1, w2, w3, w4 state) -> w0 1: an axe on a statue without a trace of weathering: use_golem_statue
FN _golem_unstatue
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w0, w4
    bl _st_rec
    ldrh w24, [x0, #ST_BLOCK]
    CSTR x0, "minecraft:copper_golem_statue"
    bl _blk_find
    cmp w0, w24
    b.ne 8f
    mov w0, w23
    bl Lfacing
    mov w9, #0                          ; Direction.toYRot
    cmp w0, #4
    mov w10, #90
    csel w9, w10, w9, eq
    cmp w0, #2
    mov w10, #180
    csel w9, w10, w9, eq
    cmp w0, #5
    mov w10, #270
    csel w9, w10, w9, eq
    scvtf s3, w9
    fmov d4, #0.5
    scvtf d0, w20
    scvtf d1, w21
    scvtf d2, w22
    fadd d0, d0, d4
    fadd d2, d2, d4
    mov x0, x19
    mov w1, #0
    bl _golem_make
    cbz x0, 9f
    mov w0, w23
    CSTR x1, "waterlogged"
    bl _st_get_str
    CSTR x9, "minecraft:air"
    CSTR x10, "minecraft:water"
    cbz x0, 1f
    ldrb w11, [x0]
    cmp w11, #'t'
    csel x9, x10, x9, eq
1:  mov x0, x9
    bl _st_find
    mov w4, w0
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w5, #3
    bl _lvl_set
    mov w0, #1
    LEAVE
8:  mov w0, #0
9:  LEAVE

; ---------------------------------------------------------------- saving
.section __TEXT,__cstring,cstring_literals
Lw0: .asciz "unaffected"
Lw1: .asciz "exposed"
Lw2: .asciz "weathered"
Lw3: .asciz "oxidized"
.section __DATA,__const
.p2align 3
Lweather: .quad Lw0, Lw1, Lw2, Lw3, 0
.text
Lwrite:                                 ; (EN*, NW*)
    ENTER
    mov x19, x0
    mov x20, x1
    ldr x2, [x19, #GG_NEXT]
    LNUM _nbtw_long, "next_weather_age"
    ldr w9, [x19, #LD_D0]
    ADR x10, Lweather
    ldr x2, [x10, w9, uxtw #3]
    LNUM _nbtw_string, "weather_state"
    LEAVE
Lread:                                  ; (EN*, const NV*)
    ENTER 48
    mov x19, x0
    mov x20, x1
    mov x0, sp
    CSTR x2, "next_weather_age"
    bl _nbtr_get
    mov x21, #-1
    cmp w0, #TAG_LONG
    b.ne 1f
    mov x0, sp
    bl _nbtr_int
    mov x21, x0
1:  str x21, [x19, #GG_NEXT]
    mov x0, x20
    CSTR x1, "weather_state"
    ADR x2, Lweather
    bl _land_nbt_name
    cmp w0, #0
    csel w0, w0, wzr, gt
    str w0, [x19, #LD_D0]
    LEAVE
