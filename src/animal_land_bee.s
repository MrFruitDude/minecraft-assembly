; The bee: nectar, hives, anger, one sting. The hive itself (storage, honey, letting out) is blkgame.s's.
; Ported from reference/horizon crates/horizon-client/src/mobs/bee.rs and game/mobs/beehives.rs.
; State is in AI_USER, 128 bytes; docs/PARITY-animal_land.md lists it.
.set LAND_DEFS_ONLY, 1
.include "../animal_land.s"

.set BU_HIVE, AI_USER           ; i32[3], valid with BUB_HIVE
.set BU_BITS, AI_USER+12        ; u32
.set BU_FLOWER, AI_USER+16      ; i32[3], valid with BUB_FLOWER
.set BU_NBLACK, AI_USER+28      ; i32
.set BU_END, AI_USER+32         ; i64 game time its anger ends, -1 calm
.set BU_ANGRYAT, AI_USER+40     ; WH persistentAngerTarget
.set BU_BLACK, AI_USER+56       ; i32[3][3] hives it gave up on, oldest first
.set BU_STAYOUT, AI_USER+92     ; i32 three countdowns in one row
.set BU_HIVECD, AI_USER+96
.set BU_FLOWERCD, AI_USER+100
.set BU_VALHIVE, AI_USER+104    ; i32 drawn once
.set BU_VALFLOWER, AI_USER+108
.set BU_UNDER, AI_USER+112      ; i32 ticks under water
.set BU_STING, AI_USER+116      ; i32 ticks since it stung
.set BU_NONECTAR, AI_USER+120   ; i32
.set BU_CROPS, AI_USER+124      ; i32
.set BUB_HIVE, 1
.set BUB_FLOWER, 2
.set BUB_POLL, 4                ; pollinating
.set BUB_ROLL, 8
.set BUB_ENTER, 16              ; goes into its hive at the end of the tick
.set LDB_NECTAR, 13             ; bits of LD_FLAGS: LDF_A, LDF_B, LDF_ANGRY
.set LDB_STUNG, 14
.set LDB_ANGRY, 12
.set BEE_CACHE, 7               ; unreachable flowers remembered

    LAND_ROW _land_bee, "bee", "bee_food", "", "entity.bee.hurt", "entity.bee.death", Lai_bee
    LAND_HOOKS new=Lbee_new, click=Lbee_click, step=Lbee_step, hurt=Lbee_hurt, eat=0, write=Lbee_write, read=Lbee_read
    LAND_NUM LSF_AGEABLE | LSF_ANIMAL | LSF_SCALE, 120, 0.4, 0.5, 0.5, 0.0

.section __DATA,__const
.p2align 3
Lai_bee:
    .quad Lg_bee, Lt_bee
    .long SPF_ANIMAL | SPF_FLOAT | SPF_HOVERS, NAV_FLY, MV_FLY, LK_DEFAULT
    .float 20.0, 0, 0, 0, 0, 0, 0, 0
    .float 0.6, 48.0, 0, 0              ; SP_FLYSPEED, SP_PATHLEN
    .quad Lm_bee, Lbee_sting, Lbee_walk, Lbee_server, 0, 0, Lbee_stable
    .space SP_SIZE - SP_STABLE - 8
Lm_bee:
    LMALUS PT_NEARFIRE, 16.0
    LMALUS PT_FIRE, -1.0
    LMALUS PT_WATER, -1.0
    LMALUS PT_WATERBORDER, 16.0
    LMALUS PT_COCOA, -1.0
    LMALUS PT_FENCE, -1.0
    .long -1, 0
.p2align 3
Lg_bee:
    GOAL 0, _gl_bee_attack, Lp_attack
    GOAL 1, _gl_bee_enter
    GOAL 2, _gl_breed, Lp_breed
    GOAL 3, _gl_tempt, Lp_tempt
    GOAL 3, _gl_bee_validhive
    GOAL 3, _gl_bee_validflower
    GOAL 4, _gl_bee_pollinate
    GOAL 5, _gl_follow_parent, Lp_follow
    GOAL 5, _gl_bee_locate
    GOAL 5, _gl_bee_gohive
    GOAL 6, _gl_bee_goflower
    GOAL 7, _gl_bee_grow
    GOAL 8, _gl_bee_wander
    GOAL 9, _gl_float
    GOALS_END
Lt_bee:
    GOAL 1, _gl_bee_hurtby, Lp_hurtby
    GOAL 2, _gl_bee_angry, Lp_angry
    GOALS_END
Lp_attack: .quad 0x3ff6666660000000     ; 1.4f
    .long GMLF_FOLLOW, 0
    .quad 0, 0
Lp_breed: .double 1.0
    .quad 0, _land_breed
Lp_tempt: .double 1.25
    .quad _land_bee + LS_TEMPT, 0
    .double 0
Lp_follow: .double 1.25
    .quad 0, 0, 0, 0
Lp_hurtby: .quad 1, 0, 0, Lbee_alert
Lp_angry: .long GNTF_PLAYER | GNTF_SEE, 0
    .quad 0, 0, Lbee_can, Lbee_atplayer, 0, 0, 0
Lbf: .float 0.6, 0.35, 1.2, 0.31415926535897932, 0.33333334, 0.05, 0.3, 0.2, 0.24
.set BF_FLOWER, 0
.set BF_WANT, 4
.set BF_FLY, 8
.set BF_ANGLE, 12
.set BF_OFFSET, 16
.set BF_FIVE, 20
.set BF_THREE, 24
.set BF_ROLLIN, 28
.set BF_ROLLOUT, 32

; what it grows: block, property, highest value. -1 = the flower comes at 2, -2 = berries
.macro CROP name, most
    .section __TEXT,__cstring,cstring_literals
Lcn\@: .asciz "minecraft:\name"
    .section __DATA,__const
    .quad Lcn\@, \most
.endm
.p2align 3
Lcrops:
    CROP wheat, 7
    CROP carrots, 7
    CROP potatoes, 7
    CROP beetroots, 3
    CROP melon_stem, 7
    CROP pumpkin_stem, 7
    CROP sweet_berry_bush, 3
    CROP torchflower_crop, -1
    CROP cave_vines, -2
    CROP cave_vines_plant, -2
.set NCROPS, 10

.data
.p2align 2
Lready: .long 0
Lbehive: .long -1               ; block entity type
Lfire: .long -1
Lsunflower: .long -1
Leyeblossom: .long -1
Ltorchflower: .long -1          ; state
Lwither_rose: .long -1          ; items
Leyeitem: .long -1
Lt_hives: .long -1              ; tags
Lt_attract: .long -1
Lt_grow: .long -1
Lsndpoll: .long -1
Lsndsting: .long -1
Ldsting: .long -1
Lpoison: .long -1
Lwither: .long -1
Lcropid: .space NCROPS*4
.text

; ids, once, with the first bee
Lbee_ids:
    LDG w9, Lready
    cbz w9, 1f
    ret
1:  ENTER
    mov w9, #1
    ADR x10, Lready
    str w9, [x10]
.macro REG sym, reg, name
    CSTR x0, "minecraft:\reg"
    CSTR x1, "minecraft:\name"
    bl _reg_find
    ADR x9, \sym
    str w0, [x9]
.endm
    REG Lbehive, block_entity_type, beehive
    REG Ldsting, damage_type, sting
    REG Lpoison, mob_effect, poison
    REG Lwither, mob_effect, wither
    LFIND Lfire, _blk_find, "minecraft:fire"
    LFIND Lsunflower, _blk_find, "minecraft:sunflower"
    LFIND Leyeblossom, _blk_find, "minecraft:open_eyeblossom"
    LFIND Ltorchflower, _st_find, "minecraft:torchflower"
    LFIND Lwither_rose, _item_find, "minecraft:wither_rose"
    LFIND Leyeitem, _item_find, "minecraft:open_eyeblossom"
    LFIND Lsndpoll, _snd_find, "minecraft:entity.bee.pollinate"
    LFIND Lsndsting, _snd_find, "minecraft:entity.bee.sting"
    LTAG Lt_hives, 0, "minecraft:beehives"
    LTAG Lt_attract, 0, "minecraft:bee_attractive"
    LTAG Lt_grow, 0, "minecraft:bee_growables"
    mov w20, #0
2:  ADR x9, Lcrops
    add x9, x9, w20, uxtw #4
    ldr x0, [x9]
    bl _blk_find
    ADR x9, Lcropid
    str w0, [x9, w20, uxtw #2]
    add w20, w20, #1
    cmp w20, #NCROPS
    b.lo 2b
    LEAVE

.macro BBEGIN locals=0                  ; a goal's function: x19 EN*, x20 AI*, x21 state, x22 params
    ENTER \locals
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
.endm
.macro BF s, off                        ; one of the constants, clobbers x16
    adrp x16, Lbf@PAGE
    add x16, x16, Lbf@PAGEOFF
    ldr \s, [x16, #\off]
.endm

; new(EN*): the constructor's three draws: the validate goals', then the flower cooldown
Lbee_new:
    ENTER
    mov x19, x0
    bl Lbee_ids
    LAI x20, x19
    mov x9, #-1
    str x9, [x20, #BU_END]
    mov x0, x19
    mov w1, #20
    mov w2, #40
    bl _land_between
    str w0, [x20, #BU_VALHIVE]
    mov x0, x19
    mov w1, #20
    mov w2, #40
    bl _land_between
    str w0, [x20, #BU_VALFLOWER]
    bl Lflowerwait
    LEAVE

; flowerwait(x19, x20): a new cooldown for looking for flowers
Lflowerwait:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    mov w1, #20
    mov w2, #60
    bl _land_between
    str w0, [x20, #BU_FLOWERCD]
    ldp x29, x30, [sp], #16
    ret
; dropflower(x19, x20)
Ldropflower:
    ldr w9, [x20, #BU_BITS]
    and w9, w9, #~BUB_FLOWER
    str w9, [x20, #BU_BITS]
    b Lflowerwait
; drophive(x20). Leaf
Ldrophive:
    ldr w9, [x20, #BU_BITS]
    and w9, w9, #~BUB_HIVE
    str w9, [x20, #BU_BITS]
    mov w9, #200
    str w9, [x20, #BU_HIVECD]
    ret
; blacklist(x20): gives its hive up: at most three are remembered. Leaf
Lblacklist:
    ldr w9, [x20, #BU_BITS]
    tbz w9, #0, Ldrophive
    ldr w9, [x20, #BU_NBLACK]
    add x10, x20, #BU_BLACK
    cmp w9, #3
    b.lo 1f
    ldur q0, [x10, #12]                 ; the oldest leaves
    ldr x11, [x10, #28]
    str q0, [x10]
    str x11, [x10, #16]
    mov w9, #2
1:  mov w11, #12
    umaddl x10, w9, w11, x10
    ldr x11, [x20, #BU_HIVE]
    ldr w12, [x20, #BU_HIVE+8]
    str x11, [x10]
    str w12, [x10, #8]
    add w9, w9, #1
    str w9, [x20, #BU_NBLACK]
    b Ldrophive

; pollinating(x20, w1 0 or 1): the pitch stays put meanwhile. Leaf
Lpollinating:
    ldr w9, [x20, #BU_BITS]
    bfi w9, w1, #2, #1
    str w9, [x20, #BU_BITS]
    lsl w9, w1, #1                      ; LK_FIXED or LK_DEFAULT
    str w9, [x20, #AI_LKIND]
    ldr w9, [x20, #AI_FLAGS]            ; and BeeFlyingPathNavigation.tick waits
    bfi w9, w1, #16, #1                 ; AIF_NAVWAIT
    str w9, [x20, #AI_FLAGS]
    ret

; nectar(x19, x20, w1 0 or 1): Bee.setHasNectar. Leaf
Lnectar:
    ldr w9, [x19, #LD_FLAGS]
    bfi w9, w1, #LDB_NECTAR, #1
    str w9, [x19, #LD_FLAGS]
    cbz w1, 1f
    str wzr, [x20, #BU_NONECTAR]
1:  ret

; ---------------------------------------------------------------- anger
; angry(x19, x20) -> w0: NeutralMob.isAngry. Leaf: x9, x10
Langry:
    ldr x9, [x20, #BU_END]
    ldr x10, [x19, #EN_LEVEL]
    ldr x10, [x10, #LVL_TIME]
    sub x10, x9, x10
    cmp x9, #0
    ccmp x10, #0, #4, gt
    cset w0, gt
    ret
; can(EN*) -> w0: angry and still armed
Lbee_can:
    ldr x11, [x0, #EN_AI]
    ldr w12, [x0, #LD_FLAGS]
    tbnz w12, #LDB_STUNG, 1f
    ldr x9, [x11, #BU_END]
    ldr x10, [x0, #EN_LEVEL]
    ldr x10, [x10, #LVL_TIME]
    sub x10, x9, x10
    cmp x9, #0
    ccmp x10, #0, #4, gt
    cset w0, gt
    ret
1:  mov w0, #0
    ret
; atplayer(EN*, who) -> w0: NeutralMob.isAngryAt the player
Lbee_atplayer:
    ldr x11, [x0, #EN_AI]
    ldr x9, [x11, #BU_ANGRYAT+WH_WHO]
    cmp x9, #1
    b.eq 1f
    cbnz x9, 2f
    ldrh w9, [x0, #LX_BITS]
    tst w9, #LXB_U1
    b.ne 2f
    ADR x9, _ai_world
    ldr w9, [x9, #AW_FLAGS]
    tst w9, #AWF_UNIANGER
    b.ne Lbee_can
2:  mov w0, #0
    ret
1:  mov w0, #1
    ret
; calm(x19, x20) -> w0: BaseBeeGoal: none of these run while it is angry
Lcalm:
    stp x29, x30, [sp, #-16]!
    bl Langry
    eor w0, w0, #1
    ldp x29, x30, [sp], #16
    ret
; stopanger(x19, x20): NeutralMob.stopBeingAngry
Lstopanger:
    str xzr, [x20, #AI_HURTBY+WH_WHO]
    str wzr, [x20, #AI_HURTBY+WH_ID]
    ldr w9, [x19, #EN_AGE]
    str w9, [x20, #AI_HURTBYAGE]
    LSTP xzr, xzr, x20, BU_ANGRYAT
    mov x9, #-1
    str x9, [x20, #BU_END]
    ldrh w9, [x19, #LX_BITS]
    and w9, w9, #~LXB_U1
    strh w9, [x19, #LX_BITS]
    mov x0, x19
    mov x1, #0
    b _ai_set_target

; _bee_forgive(EN*): NeutralMob.playerDied: angry at the player, it is so no more (bee.rs forgive_dead_player)
FN _bee_forgive
    ENTER
    mov x19, x0
    ldr x20, [x19, #EN_AI]
    cbz x20, 9f
    ldr x9, [x20, #BU_ANGRYAT+WH_WHO]
    cmp x9, #1
    b.ne 9f
    bl Lstopanger
9:  LEAVE

; anger(x19, x20): NeutralMob.updatePersistentAnger
Langer:
    ENTER
    ldr x22, [x20, #AI_TGT+WH_WHO]
    ldr x21, [x20, #BU_ANGRYAT+WH_WHO]
    ldrh w9, [x19, #LX_BITS]
    and w23, w9, #LXB_U1                ; angry at somebody who is not here
    cmp x21, #1
    b.ls 1f
    cbz x22, 10f
    cmp x22, x21
    b.ne 1f
10: add x0, x20, #BU_ANGRYAT            ; dead or gone: that is over
    bl _ai_who
    cbz x0, 8f
    ldr w9, [x0, #EN_FLAGS]
    tbz w9, #0, 8f
1:  cbz x22, 2f
    cmp x22, x21
    b.eq 2f
    add x0, x20, #BU_ANGRYAT
    mov x1, x22
    bl _ai_remember
    ldrh w9, [x19, #LX_BITS]
    and w9, w9, #~LXB_U1
    strh w9, [x19, #LX_BITS]
    mov x0, x19                         ; 20 to 39 seconds
    mov w1, #400
    mov w2, #780
    bl _land_between
    ldr x9, [x19, #EN_LEVEL]
    ldr x9, [x9, #LVL_TIME]
    add x9, x9, w0, sxtw
    str x9, [x20, #BU_END]
2:  orr x9, x21, x23
    cbz x9, 3f
    bl Langry
    cbnz w0, 3f
    bl Lstopanger
3:  cmp x21, #1
    b.ne 9f
    ldr x9, [x19, #EN_LEVEL]
    ldr w9, [x9, #LVL_DIFFICULTY]
    cbz w9, 8f
    ADR x9, _ai_player
    ldr w9, [x9, #PV_FLAGS]
    tst w9, #(TIF_CREATIVE | TIF_SPECTATOR)
    b.eq 9f
8:  bl Lstopanger
9:  LEAVE

; ---------------------------------------------------------------- places
; near(x19, x1 const i32[3], w2 blocks) -> w0 1 when nearer, from its block. Leaf: x3-x8
Lnear:
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w3, d0
    fcvtms w4, d1
    fcvtms w5, d2
    ldp w6, w7, [x1]
    ldr w8, [x1, #8]
    sub w3, w6, w3
    sub w4, w7, w4
    sub w5, w8, w5
    smull x3, w3, w3
    smaddl x3, w4, w4, x3
    smaddl x3, w5, w5, x3
    mul w2, w2, w2
    cmp x3, w2, uxtw
    cset w0, lo
    ret

; hive(x19, x20) -> BE* or 0: its hive's block entity, unless 48 blocks away
Lhive:
    ldr w9, [x20, #BU_BITS]
    tbz w9, #0, 9f
    stp x29, x30, [sp, #-16]!
    add x1, x20, #BU_HIVE
    mov w2, #48
    bl Lnear
    cbz w0, 8f
    ldr x0, [x19, #EN_LEVEL]
    LLDP w1, w2, x20, BU_HIVE
    ldr w3, [x20, #BU_HIVE+8]
    bl _lvl_be
    cbz x0, 8f
    ldr w9, [x0, #BE_TYPE]
    LDG w10, Lbehive
    cmp w9, w10
    csel x0, x0, xzr, eq
8:  ldp x29, x30, [sp], #16
    ret
9:  mov x0, #0
    ret

; blockat(x19, x1 const i32[3]) -> w0 state, w1 block id
Lblockat:
    mov x9, x1
    ldp w1, w2, [x9]
    ldr w3, [x9, #8]
Lblockxyz:                              ; (x19, w1, w2, w3)
    stp x29, x30, [sp, #-32]!
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_get
    str w0, [sp, #16]
    bl _st_rec
    ldrh w1, [x0, #ST_BLOCK]
    ldr w0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; stay(x19) -> w0 1: night in the overworld, or rain: bees stay in. Leaf
Lstay:
    ldr x9, [x19, #EN_LEVEL]
    LFS s1, 0x3e4ccccd                  ; 0.2f
    ldr s0, [x9, #LVL_RAIN]
    fcmp s0, s1
    b.gt 1f
    ldr w10, [x9, #LVL_DIM]
    cbnz w10, 2f
    ldr x9, [x9, #LVL_DAYTIME]
    mov x10, #24000
    sdiv x11, x9, x10
    msub x9, x11, x10, x9
    add x11, x9, x10
    cmp x9, #0
    csel x9, x11, x9, lt
    mov x10, #12542
    sub x9, x9, x10
    mov x10, #(23460 - 12542)
    cmp x9, x10
    b.hs 2f
1:  mov w0, #1
    ret
2:  mov w0, #0
    ret
; raining(x19) -> w0. Leaf
Lraining:
    ldr x9, [x19, #EN_LEVEL]
    LFS s1, 0x3e4ccccd
    ldr s0, [x9, #LVL_RAIN]
    fcmp s0, s1
    cset w0, gt
    ret

; wants(x19, x20) -> w0: Bee.wantsToEnterHive
Lwants:
    ENTER
    ldr w9, [x20, #BU_STAYOUT]
    cmp w9, #0
    b.gt 8f
    ldr w9, [x20, #BU_BITS]
    tbnz w9, #2, 8f                     ; BUB_POLL
    ldr w21, [x19, #LD_FLAGS]
    tbnz w21, #LDB_STUNG, 8f
    mov x0, x19
    bl _ai_target
    cbnz x0, 8f
    tbnz w21, #LDB_NECTAR, 1f
    ldr w9, [x20, #BU_NONECTAR]
    cmp w9, #3600
    b.gt 1f
    bl Lstay
    cbz w0, 9f
1:  bl Lhive                            ; fire next to it
    cbz x0, 7f
    mov w21, #26
2:  mov w9, #3
    udiv w10, w21, w9
    msub w1, w10, w9, w21
    udiv w11, w10, w9
    msub w2, w11, w9, w10
    LLDP w3, w4, x20, BU_HIVE
    ldr w5, [x20, #BU_HIVE+8]
    add w1, w1, w3
    add w2, w2, w4
    add w3, w11, w5
    sub w1, w1, #1
    sub w2, w2, #1
    sub w3, w3, #1
    bl Lblockxyz
    LDG w9, Lfire
    cmp w1, w9
    b.eq 8f
    subs w21, w21, #1
    b.hs 2b
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; attracts(x19, x1 const i32[3]) -> w0: Bee.attractsBees: not waterlogged, a sunflower only by its head
Lattracts:
    stp x29, x30, [sp, #-32]!
    bl Lblockat
    cbz w0, 9f
    stp w0, w1, [sp, #16]
    LDG w0, Lt_attract
    bl _tag_has
    cbz w0, 9f
    ldr w0, [sp, #16]
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tst w9, #SF_WATERLOGGED
    b.ne 8f
    ldp w0, w1, [sp, #16]
    LDG w9, Lsunflower
    cmp w1, w9
    b.ne 7f
    CSTR x1, "half"
    bl _st_get_str
    cbz x0, 9f
    ldrb w9, [x0]
    cmp w9, #'u'
    cset w0, eq
    b 9f
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #32
    ret

; towards(x19, x20, x1 const i32[3]): Bee.pathfindRandomlyTowards
Ltowards:
    ENTER 64
    mov x21, x1
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w3, d0
    fcvtms w4, d1
    fcvtms w5, d2
    ldp w6, w7, [x21]
    ldr w8, [x21, #8]
    scvtf d0, w6                        ; the middle of its floor
    scvtf d1, w7
    scvtf d2, w8
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    stp d0, d1, [sp]
    str d2, [sp, #16]
    subs w3, w6, w3
    cneg w3, w3, mi
    sub w9, w7, w4
    cmp w9, #0
    cneg w4, w9, lt
    subs w5, w8, w5
    cneg w5, w5, mi
    add w10, w3, w4
    add w10, w10, w5
    mov w3, #0
    cmp w9, #2
    b.le 1f
    mov w3, #4
1:  cmn w9, #2
    b.ge 2f
    mov w3, #-4
2:  lsr w1, w10, #1
    mov w2, w1
    cmp w10, #15
    b.lo 3f
    mov w1, #6
    mov w2, #8
3:  mov x0, x19
    mov x4, sp
    add x5, sp, #32
    BF s0, BF_ANGLE
    fcvt d0, s0
    bl _ai_rand_air_towards
    cbz w0, 9f
    fmov s0, #0.5
    str s0, [x20, #AI_NVISITMUL]
    mov x0, x19
    ldp d0, d1, [sp, #32]
    ldr d2, [sp, #48]
    fmov d3, #1.0
    bl _nav_move_to
9:  LEAVE

; walk(EN*, w1, w2, w3) -> s0: Bee.getWalkTargetValue: air
Lbee_walk:
    stp x29, x30, [sp, #-16]!
    ldr x0, [x0, #EN_LEVEL]
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    fmov s0, #10.0
    movi d1, #0
    tst w9, #SF_AIR
    fcsel s0, s0, s1, ne
    ldp x29, x30, [sp], #16
    ret
; stable(EN*, w1, w2, w3) -> w0: anything below
Lbee_stable:
    stp x29, x30, [sp, #-16]!
    ldr x0, [x0, #EN_LEVEL]
    sub w2, w2, #1
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tst w9, #SF_AIR
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- the tick
; server(EN*, AI*): Bee.customServerAiStep: drowning, the sting's slow death, the time without nectar, anger
Lbee_server:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w9, [x20, #BU_UNDER]
    add w9, w9, #1
    ldr w10, [x19, #EN_FLAGS]
    tst w10, #EF2_INWATER
    csel w9, w9, wzr, ne
    str w9, [x20, #BU_UNDER]
    cmp w9, #20
    b.le 1f
    ADR x9, _ent_g
    ldr w1, [x9, #G_DDROWN]
    fmov s0, #1.0
    mov x0, x19
    mov x2, #0
    bl _ent_hurt
1:  ldr w21, [x19, #LD_FLAGS]
    tbz w21, #LDB_STUNG, 2f
    ldr w22, [x20, #BU_STING]
    add w22, w22, #1
    str w22, [x20, #BU_STING]
    mov w9, #5
    udiv w10, w22, w9
    msub w10, w10, w9, w22
    cbnz w10, 2f
    mov w9, #1200
    subs w1, w9, w22
    csinc w1, w1, wzr, gt               ; at least 1
    add x0, x19, #EN_RNG
    bl _lr_bound
    cbnz w0, 2f
    ADR x9, _ent_g
    ldr w1, [x9, #G_DGENERIC]
    ldr s0, [x19, #EN_HEALTH]
    mov x0, x19
    mov x2, #0
    bl _ent_hurt
2:  tbnz w21, #LDB_NECTAR, 3f
    ldr w9, [x20, #BU_NONECTAR]
    add w9, w9, #1
    str w9, [x20, #BU_NONECTAR]
3:  bl Langer
    bl Langry
    ldr w9, [x20, #AI_FLAGS]            ; the look control waits while it is angry
    bfi w9, w0, #12, #1                 ; AIF_NOLOOK
    str w9, [x20, #AI_FLAGS]
    LEAVE

; step(EN*): the rest of Bee.aiStep and Bee.tick
Lbee_step:
    ENTER TI_SIZE
    mov x19, x0
    LAI x20, x19
    ldr w9, [x20, #BU_BITS]
    tbz w9, #4, 1f                      ; BUB_ENTER
    and w9, w9, #~BUB_ENTER
    str w9, [x20, #BU_BITS]
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 1f
    ldr x0, [x19, #EN_LEVEL]
    LLDP w1, w2, x20, BU_HIVE
    ldr w3, [x20, #BU_HIVE+8]
    bl _bg_hive_free                    ; off its lead first: the hive keeps what it is then
    cbz w0, 1f
    mov x0, x19
    mov w1, #1
    bl _lead_drop
    ldr x0, [x19, #EN_LEVEL]
    LLDP w1, w2, x20, BU_HIVE
    ldr w3, [x20, #BU_HIVE+8]
    mov x4, x19
    bl _bg_hive_enter
    cbz w0, 1f
    mov x0, x19
    bl _ent_remove
    LEAVE
1:  mov w9, #0                          ; three countdowns
    add x10, x20, #BU_STAYOUT
2:  ldr w11, [x10, w9, uxtw #2]
    cmp w11, #0
    cset w12, gt
    sub w11, w11, w12
    str w11, [x10, w9, uxtw #2]
    add w9, w9, #1
    cmp w9, #3
    b.lo 2b
    bl Lresolve
    ; rolling: angry, armed and within two blocks of its target
    bl Langry
    mov w22, w0
    ldr w9, [x19, #LD_FLAGS]
    bfi w9, w0, #LDB_ANGRY, #1
    str w9, [x19, #LD_FLAGS]
    mov w21, #0
    cbz w22, 3f
    tbnz w9, #LDB_STUNG, 3f
    mov x0, x19
    bl _ai_target
    mov x1, sp
    bl _ai_info
    cbz w0, 3f
    ldp d0, d1, [sp, #TI_POS]
    ldr d2, [sp, #TI_POS+16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d0, d3, d0
    fsub d1, d4, d1
    fsub d2, d5, d2
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fmov d1, #4.0
    fcmp d0, d1
    cset w21, mi
3:  ldr w9, [x19, #EN_AGE]
    mov w10, #20
    udiv w11, w9, w10
    msub w9, w11, w10, w9
    cbnz w9, 4f
    bl Lhive
    cbnz x0, 4f
    ldr w9, [x20, #BU_BITS]
    and w9, w9, #~BUB_HIVE
    str w9, [x20, #BU_BITS]
4:  ; Bee.tick: nectar drips, places drawn from the level's random
    ldr w9, [x19, #LD_FLAGS]
    tbz w9, #LDB_NECTAR, 6f
    ldr w9, [x20, #BU_CROPS]
    cmp w9, #10
    b.ge 6f
    add x0, x19, #EN_RNG
    bl _lr_float
    BF s1, BF_FIVE
    fcmp s0, s1
    b.pl 6f
    mov w22, #0
5:  add x0, x19, #EN_RNG
    mov w1, #2
    bl _lr_bound
    cmp w22, w0
    b.gt 6f
    ldr x0, [x19, #EN_LEVEL]
    add x0, x0, #LVL_RNG
    bl _lr_double
    ldr x0, [x19, #EN_LEVEL]
    add x0, x0, #LVL_RNG
    bl _lr_double
    add w22, w22, #1
    b 5b
6:  ldr s0, [x19, #LD_D4]
    str s0, [x19, #LD_D5]
    BF s1, BF_ROLLIN
    BF s2, BF_ROLLOUT
    fadd s1, s0, s1
    fsub s2, s0, s2
    fmov s3, #1.0
    fminnm s1, s1, s3
    movi d3, #0
    fmaxnm s2, s2, s3
    cmp w21, #0
    fcsel s0, s1, s2, ne
    str s0, [x19, #LD_D4]
    bl Lblossom
    LEAVE

; blossom(x19): EyeblossomBlock.entityInside: an open one poisons a bee that touches it
Lblossom:
    ENTER 32
    ldr x9, [x19, #EN_LEVEL]
    ldr w9, [x9, #LVL_DIFFICULTY]
    cbz w9, 9f
    ldr s0, [x19, #EN_WIDTH]
    fmov s1, #0.5
    fmul s0, s0, s1
    fcvt d3, s0
    LFD d4, 0x3ee4f8b588e368f1          ; 1.0E-5: the box is that much smaller
    fsub d3, d3, d4
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr s5, [x19, #EN_HEIGHT]
    fcvt d5, s5
    fsub d6, d0, d3
    fadd d7, d0, d3
    fcvtms w21, d6
    fcvtms w22, d7
    fadd d6, d1, d4
    fadd d7, d1, d5
    fsub d7, d7, d4
    fcvtms w23, d6
    fcvtms w24, d7
    fsub d6, d2, d3
    fadd d7, d2, d3
    fcvtms w25, d6
    fcvtms w26, d7
1:  mov w27, w23
2:  mov w28, w25
3:  mov w1, w21
    mov w2, w27
    mov w3, w28
    bl Lblockxyz
    LDG w9, Leyeblossom
    cmp w1, w9
    b.ne 4f
    LDG w1, Lpoison
    mov x0, x19
    bl _ent_effect
    tbz w0, #31, 9f
    mov x0, x19
    LDG w1, Lpoison
    mov w2, #25
    bl _land_afflict
    b 9f
4:  add w28, w28, #1
    cmp w28, w26
    b.le 3b
    add w27, w27, #1
    cmp w27, w24
    b.le 2b
    add w21, w21, #1
    cmp w21, w22
    b.le 1b
9:  LEAVE

; resolve(x19, x20): a saved angry_at that names a mob: once a second it is looked for nearby
Lresolve:
    ldrh w9, [x19, #LX_BITS]
    tst w9, #LXB_U1
    b.eq 9f
    ldr w9, [x19, #EN_AGE]
    and w9, w9, #15
    cbnz w9, 9f
    ENTER 48 + 64*8
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    LFD d3, 0x4048000000000000          ; 48
    fsub d4, d0, d3
    fsub d5, d1, d3
    fsub d6, d2, d3
    stp d4, d5, [sp]
    fadd d4, d0, d3
    stp d6, d4, [sp, #16]
    fadd d5, d1, d3
    fadd d6, d2, d3
    stp d5, d6, [sp, #32]
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    add x2, sp, #48
    mov w3, #64
    bl _ent_in_box
    add x21, sp, #48
    LLDP x10, x11, x19, LX_U1
1:  cbz w0, 8f
    sub w0, w0, #1
    ldr x1, [x21], #8
    ldp x12, x13, [x1, #EN_UUID]
    cmp x12, x10
    ccmp x13, x11, #0, eq
    b.ne 1b
    add x0, x20, #BU_ANGRYAT
    bl _ai_remember
    ldrh w9, [x19, #LX_BITS]
    and w9, w9, #~LXB_U1
    strh w9, [x19, #LX_BITS]
8:  LEAVE
9:  ret

; hurt(EN*, w1, s0, x2) -> w0 1: a hit ends pollinating
Lbee_hurt:
    LAI x9, x0
    ldr w10, [x9, #BU_BITS]
    and w10, w10, #~BUB_POLL
    str w10, [x9, #BU_BITS]
    str wzr, [x9, #AI_LKIND]
    mov w0, #1
    ret

; sting(EN*, who) -> w0: Bee.doHurtTarget: poison on normal (10 s) and hard (18 s), then it is calm and dying.
; A refused hit changes nothing
Lbee_sting:
    ENTER
    mov x19, x0
    ldr x20, [x0, #EN_AI]
    mov x21, x1
    LROW x9, x19
    ldr s0, [x9, #LS_ATTACK]
    frintz s0, s0
    LDG w2, Ldsting
    bl _land_bite_as
    mov w22, w0
    cbz w0, 9f
    cmp x21, #1                     ; Bee.doHurtTarget: the stinger stays in the player's body (view.s)
    b.ne 0f
    mov w0, #1
    bl _view_stick
0:  ldr x9, [x19, #EN_LEVEL]
    ldr w9, [x9, #LVL_DIFFICULTY]
    mov w2, #200
    mov w10, #360
    cmp w9, #3
    csel w2, w10, w2, eq
    cmp w9, #2
    b.lo 1f
    mov x0, x21
    LDG w1, Lpoison
    bl _land_afflict
1:  ldr w9, [x19, #LD_FLAGS]
    orr w9, w9, #LDF_B
    str w9, [x19, #LD_FLAGS]
    bl Lstopanger
    mov x0, x19
    LDG w1, Lsndsting
    fmov s0, #1.0
    fmov s1, #1.0
    bl _land_play
9:  mov w0, w22
    LEAVE

; click(EN*, w1 item, LVL*, SK*) -> PR_*: two flowers are eaten for what they do to it
Lbee_click:
    LDG w9, Lwither_rose
    LDG w10, Leyeitem
    cmp w1, w9
    b.eq 1f
    cmp w1, w10
    b.eq 2f
    mov w0, #-1
    ret
1:  LDG w3, Lwither
    mov w2, #40
    b 3f
2:  LDG w3, Lpoison
    mov w2, #25
3:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w2, w3, [sp, #16]
    str x0, [sp, #24]
    bl _land_is_food
    cbz w0, 4f
    ldr x0, [sp, #24]
    ldp w2, w1, [sp, #16]
    bl _land_afflict
    mov w0, #PR_CONSUMED
    b 5f
4:  mov w0, #-1
5:  ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- goals: attack and targets
.macro WRAP base, slot
    ADR x9, \base
    ldr x9, [x9, #\slot]
.endm
GOALDEF _gl_bee_attack, GF_MOVE | GF_LOOK | GF_EVERY, Lat_use, Lat_cont, Lat_start, Lat_stop, Lat_tick
Lat_use:
    WRAP _gl_melee, GL_USE
    b Lguard
Lat_cont:
    WRAP _gl_melee, GL_CONT
; guard(EN*, AI*, state, params, x9 the shared goal's function) -> w0: and it is angry and armed
Lguard:
    stp x29, x30, [sp, #-32]!
    str x0, [sp, #16]
    blr x9
    cbz w0, 1f
    ldr x0, [sp, #16]
    bl Lbee_can
1:  ldp x29, x30, [sp], #32
    ret
Lat_start:
    WRAP _gl_melee, GL_START
    br x9
Lat_stop:
    WRAP _gl_melee, GL_STOP
    br x9
Lat_tick:
    WRAP _gl_melee, GL_TICK
    br x9

GOALDEF _gl_bee_hurtby, GF_TARGET, Lhb_use, Lhb_cont, Lhb_start, Lhb_stop, Lnothing
Lnothing:
    ret
Lhb_use:
    WRAP _gl_hurt_by, GL_USE
    br x9
Lhb_cont:
    ldr x10, [x1, #BU_END]
    ldr x11, [x0, #EN_LEVEL]
    ldr x11, [x11, #LVL_TIME]
    sub x11, x10, x11
    cmp x10, #0
    ccmp x11, #0, #4, gt
    b.le 1f
    WRAP _gl_hurt_by, GL_CONT
    br x9
1:  mov w0, #0
    ret
Lhb_start:
    WRAP _gl_hurt_by, GL_START
    br x9
Lhb_stop:
    WRAP _gl_hurt_by, GL_STOP
    br x9
; alert(EN*, EN* other) -> w0: it calls the others only with the attacker in sight
Lbee_alert:
    stp x29, x30, [sp, #-32]!
    str x0, [sp, #16]
    bl _ai_target
    cbz x0, 1f
    mov x1, x0
    ldr x0, [sp, #16]
    bl _ai_sees
1:  ldp x29, x30, [sp], #32
    ret

GOALDEF _gl_bee_angry, GF_TARGET, Lan_use, Lan_cont, Lan_start, Lan_stop, Lnothing
Lan_use:
    WRAP _gl_nearest, GL_USE
    br x9
Lan_cont:
    stp x29, x30, [sp, #-48]!
    stp x0, x1, [sp, #16]
    stp x2, x3, [sp, #32]
    bl Lbee_can
    cbz w0, 1f
    ldr x0, [sp, #16]
    bl _ai_target
    cbz x0, 1f
    ldp x0, x1, [sp, #16]
    ldp x2, x3, [sp, #32]
    ldp x29, x30, [sp], #48
    WRAP _gl_nearest, GL_CONT
    br x9
1:  mov w0, #0
    ldp x29, x30, [sp], #48
    ret
Lan_start:
    WRAP _gl_nearest, GL_START
    br x9
Lan_stop:
    WRAP _gl_nearest, GL_STOP
    br x9

; ---------------------------------------------------------------- goals: the hive
Lno:
    mov w0, #0
    ret

; BeeEnterHiveGoal: into the hive beside it, or forget it when it is full
GOALDEF _gl_bee_enter, 0, Len_use, Lno, Len_start, Lnothing, Lnothing
Len_use:
    BBEGIN
    ldr w9, [x20, #BU_BITS]
    tbz w9, #0, 8f
    LLDP w1, w2, x20, BU_HIVE
    ldr w3, [x20, #BU_HIVE+8]
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d6, #0.5
    fadd d0, d0, d6
    fadd d1, d1, d6
    fadd d2, d2, d6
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
    fmov d1, #4.0
    fcmp d0, d1
    b.pl 8f
    bl Lwants
    cbz w0, 9f
    bl Lhive
    cbz x0, 8f
    ldr x0, [x19, #EN_LEVEL]
    LLDP w1, w2, x20, BU_HIVE
    ldr w3, [x20, #BU_HIVE+8]
    bl _bg_hive_free
    cbnz w0, 7f
    ldr w9, [x20, #BU_BITS]
    and w9, w9, #~BUB_HIVE
    str w9, [x20, #BU_BITS]
    b 8f
7:  bl Lcalm
    b 9f
8:  mov w0, #0
9:  LEAVE
Len_start:                              ; the entity goes at the end of its tick, not in the middle
    ldr w9, [x1, #BU_BITS]
    orr w9, w9, #BUB_ENTER
    str w9, [x1, #BU_BITS]
    ret

; ValidateHiveGoal, ValidateFlowerGoal. State: i64 last time + 1
GOALDEF _gl_bee_validhive, 0, Lvh_use, Lno, Lvh_start, Lnothing, Lnothing
GOALDEF _gl_bee_validflower, 0, Lvf_use, Lno, Lvf_start, Lnothing, Lnothing
Lvh_use:
    ldrsw x9, [x1, #BU_VALHIVE]
    b 1f
Lvf_use:
    ldrsw x9, [x1, #BU_VALFLOWER]
1:  ldr x10, [x2]
    sub x10, x10, #1
    add x10, x10, x9
    ldr x11, [x0, #EN_LEVEL]
    ldr x11, [x11, #LVL_TIME]
    cmp x11, x10
    b.le Lno
    BBEGIN
    bl Lcalm
    LEAVE
Lvh_start:
    BBEGIN
    ldr w9, [x20, #BU_BITS]
    tbz w9, #0, 9f
    ldr x0, [x19, #EN_LEVEL]
    ldr w1, [x20, #BU_HIVE]
    ldr w2, [x20, #BU_HIVE+8]
    bl _lvl_loaded
    cbz w0, 9f
    bl Lhive
    cbnz x0, 9f
    bl Ldrophive
9:  ldr x9, [x19, #EN_LEVEL]
    ldr x9, [x9, #LVL_TIME]
    add x9, x9, #1
    str x9, [x21]
    LEAVE
Lvf_start:
    BBEGIN
    ldr w9, [x20, #BU_BITS]
    tbz w9, #1, 9f
    ldr x0, [x19, #EN_LEVEL]
    ldr w1, [x20, #BU_FLOWER]
    ldr w2, [x20, #BU_FLOWER+8]
    bl _lvl_loaded
    cbz w0, 9f
    add x1, x20, #BU_FLOWER
    bl Lattracts
    cbnz w0, 9f
    bl Ldropflower
9:  ldr x9, [x19, #EN_LEVEL]
    ldr x9, [x9, #LVL_TIME]
    add x9, x9, #1
    str x9, [x21]
    LEAVE

; BeeLocateHiveGoal: the nearest hive with room within 20 blocks that it has not given up on
GOALDEF _gl_bee_locate, 0, Llo_use, Lno, Llo_start, Lnothing, Lnothing
Llo_use:
    BBEGIN
    ldr w9, [x20, #BU_HIVECD]
    cbnz w9, 8f
    ldr w9, [x20, #BU_BITS]
    tbnz w9, #0, 8f
    bl Lwants
    cbz w0, 9f
    bl Lcalm
    b 9f
8:  mov w0, #0
9:  LEAVE
Llo_start:
    BBEGIN 48                           ; two results: i64 distance (all ones = none), i32[3]
    mov w9, #200
    str w9, [x20, #BU_HIVECD]
    mov x9, #-1
    str x9, [sp]
    str x9, [sp, #24]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w21, d0
    fcvtms w22, d1
    fcvtms w23, d2
    sub w24, w21, #20
    asr w24, w24, #4                    ; chunks
1:  sub w25, w23, #20
    asr w25, w25, #4
2:  ldr x0, [x19, #EN_LEVEL]
    mov w1, w24
    mov w2, w25
    bl _lvl_chunk
    cbz x0, 7f
    ldr x26, [x0, #CH_BE]
3:  cbz x26, 7f
    ldr w9, [x26, #BE_TYPE]
    LDG w10, Lbehive
    cmp w9, w10
    b.ne 6f
    ldp w1, w2, [x26, #BE_POS]
    ldr w3, [x26, #BE_POS+8]
    sub w4, w1, w21
    sub w5, w2, w22
    sub w6, w3, w23
    smull x27, w4, w4
    smaddl x27, w5, w5, x27
    smaddl x27, w6, w6, x27
    cmp x27, #400
    b.hi 6f
    bl Lblockxyz
    LDG w0, Lt_hives
    bl _tag_has
    cbz w0, 6f
    ldr x0, [x19, #EN_LEVEL]
    ldp w1, w2, [x26, #BE_POS]
    ldr w3, [x26, #BE_POS+8]
    bl _bg_hive_free
    cbz w0, 6f
    mov x0, sp
    bl Lbetter
    ldr w9, [x20, #BU_NBLACK]           ; given up on?
    add x10, x20, #BU_BLACK
4:  cbz w9, 5f
    sub w9, w9, #1
    ldr x11, [x10]
    ldr w12, [x10, #8]
    ldr x13, [x26, #BE_POS]
    ldr w14, [x26, #BE_POS+8]
    add x10, x10, #12
    cmp x11, x13
    ccmp w12, w14, #0, eq
    b.ne 4b
    b 6f
5:  add x0, sp, #24
    bl Lbetter
6:  ldr x26, [x26, #BE_NEXT]
    b 3b
7:  add w25, w25, #1
    add w9, w23, #20
    cmp w25, w9, asr #4
    b.le 2b
    add w24, w24, #1
    add w9, w21, #20
    cmp w24, w9, asr #4
    b.le 1b
    add x9, sp, #24
    ldr x10, [x9]
    tbz x10, #63, 8f
    mov x9, sp                          ; only ones it gave up on: they get another chance
    ldr x10, [x9]
    tbnz x10, #63, 9f
    str wzr, [x20, #BU_NBLACK]
8:  ldr x10, [x9, #8]
    ldr w11, [x9, #16]
    str x10, [x20, #BU_HIVE]
    str w11, [x20, #BU_HIVE+8]
    ldr w9, [x20, #BU_BITS]
    orr w9, w9, #BUB_HIVE
    str w9, [x20, #BU_BITS]
9:  LEAVE
; better(x0 result, x26 BE*, x27 distance): keeps the nearer; equals by x, y, z. Leaf
Lbetter:
    ldr x9, [x0]
    cmp x27, x9
    b.hi 9f                             ; none is all ones
    b.lo 1f
    ldp w9, w10, [x0, #8]
    ldr w11, [x0, #16]
    ldp w12, w13, [x26, #BE_POS]
    ldr w14, [x26, #BE_POS+8]
    cmp w12, w9
    b.gt 9f
    b.lt 1f
    cmp w13, w10
    b.gt 9f
    b.lt 1f
    cmp w14, w11
    b.ge 9f
1:  str x27, [x0]
    ldr x9, [x26, #BE_POS]
    ldr w10, [x26, #BE_POS+8]
    str x9, [x0, #8]
    str w10, [x0, #16]
9:  ret

; BeeGoToHiveGoal. State: i32 travelling, i32 stuck, u64 its last path as one number
GOALDEF _gl_bee_gohive, GF_MOVE, Lgh_use, Lgh_use, Lgh_start, Lgh_stop, Lgh_tick
Lgh_use:
    BBEGIN
    ldr w9, [x20, #BU_BITS]
    tbz w9, #0, 8f
    add x1, x20, #BU_HIVE
    mov w2, #48
    bl Lnear
    cbz w0, 9f
    ldr w9, [x20, #AI_HOMER]
    cmn w9, #1
    b.ne 8f
    bl Lwants
    cbz w0, 9f
    add x1, x20, #BU_HIVE               ; there already?
    mov w2, #2
    bl Lnear
    cbnz w0, 8f
    mov w9, #AI_PATH
    add x9, x20, x9
    ldp w10, w11, [x9, #PH_HAS]
    cbz w10, 1f
    ldp w12, w13, [x9, #PH_NEXT]
    cbz w13, 1f
    cmp w12, w11
    b.lo 1f
    ldr x10, [x9, #PH_TARGET]
    ldr w11, [x9, #PH_TARGET+8]
    ldr x12, [x20, #BU_HIVE]
    ldr w13, [x20, #BU_HIVE+8]
    cmp x10, x12
    ccmp w11, w13, #0, eq
    b.eq 8f
1:  add x1, x20, #BU_HIVE
    bl Lblockat
    LDG w0, Lt_hives
    bl _tag_has
    cbz w0, 9f
    bl Lcalm
    b 9f
8:  mov w0, #0
9:  LEAVE
Lgh_start:
    str xzr, [x2]
    ret
Lgh_stop:
    str xzr, [x2]
Lgo_stop:
    fmov s0, #1.0
    str s0, [x1, #AI_NVISITMUL]
    b _nav_stop
Lgh_tick:
    BBEGIN
    ldr w9, [x20, #BU_BITS]
    tbz w9, #0, 9f
    ldr w9, [x21]
    add w9, w9, #1
    str w9, [x21]
    cmp w9, #1200                       ; reducedTickDelay(2400)
    b.gt 7f
    mov x0, x19
    bl _nav_done
    cbz w0, 9f
    add x1, x20, #BU_HIVE
    mov w2, #16
    bl Lnear
    cbnz w0, 2f
    add x1, x20, #BU_HIVE
    mov w2, #48
    bl Lnear
    cbnz w0, 1f
    bl Ldrophive
    b 9f
1:  add x1, x20, #BU_HIVE
    bl Ltowards
    b 9f
2:  ; straight home
    add x1, x20, #BU_HIVE
    mov w2, #3
    bl Lnear
    mov w4, #2
    sub w4, w4, w0
    fmov s0, #10.0
    str s0, [x20, #AI_NVISITMUL]
    LLDP w1, w2, x20, BU_HIVE
    ldr w3, [x20, #BU_HIVE+8]
    mov x0, x19
    bl _nav_create
    mov x1, x0
    mov x0, x19
    fmov d0, #1.0
    bl _nav_start
    mov w9, #AI_PATH
    add x9, x20, x9
    ldr w10, [x9, #PH_HAS]
    cbz w10, 7f
    ldr w10, [x9, #PH_REACHED]
    cbz w10, 7f
    ldr w10, [x9, #PH_LEN]              ; the same way as last time?
    add x9, x9, #PH_NODES
    MOV64 x11, 0xcbf29ce484222325
    MOV64 x12, 0x100000001b3
3:  cbz w10, 4f
    ldp x13, x14, [x9], #16
    eor x11, x11, x13
    mul x11, x11, x12
    eor x11, x11, x14
    mul x11, x11, x12
    ror x11, x11, #29
    sub w10, w10, #1
    b 3b
4:  orr x11, x11, #1                    ; never 0, which is "none"
    ldr x9, [x21, #8]
    cmp x9, x11
    b.eq 5f
    str x11, [x21, #8]
    b 9f
5:  ldr w9, [x21, #4]
    add w9, w9, #1
    str w9, [x21, #4]
    cmp w9, #60
    b.le 9f
    bl Ldrophive
    str wzr, [x21, #4]
    b 9f
7:  bl Lblacklist
9:  LEAVE

; ---------------------------------------------------------------- goals: flowers
; BeeGoToKnownFlowerGoal. State: i32 travelling
GOALDEF _gl_bee_goflower, GF_MOVE, Lgf_use, Lgf_use, Lgf_start, Lgf_stop, Lgf_tick
Lgf_use:
    BBEGIN
    ldr w9, [x20, #BU_BITS]
    tbz w9, #1, 8f
    ldr w9, [x20, #AI_HOMER]
    cmn w9, #1
    b.ne 8f
    ldr w9, [x20, #BU_NONECTAR]
    cmp w9, #600
    b.le 8f
    add x1, x20, #BU_FLOWER
    mov w2, #2
    bl Lnear
    cbnz w0, 8f
    bl Lcalm
    b 9f
8:  mov w0, #0
9:  LEAVE
Lgf_start:
    str wzr, [x2]
    ret
Lgf_stop:
    str wzr, [x2]
    b Lgo_stop
Lgf_tick:
    BBEGIN
    ldr w9, [x20, #BU_BITS]
    tbz w9, #1, 9f
    ldr w9, [x21]
    add w9, w9, #1
    str w9, [x21]
    cmp w9, #1200
    b.gt 8f
    mov x0, x19
    bl _nav_done
    cbz w0, 9f
    add x1, x20, #BU_FLOWER
    mov w2, #48
    bl Lnear
    cbz w0, 8f
    add x1, x20, #BU_FLOWER
    bl Ltowards
    b 9f
8:  bl Ldropflower
9:  LEAVE

; BeePollinateGoal
.set PS_GOOD, 0                 ; i32 successful ticks
.set PS_SOUND, 4                ; i32 of the last sound
.set PS_TICKS, 8                ; i32
.set PS_HOVERS, 12              ; u32 PS_HOVER is set
.set PS_HOVER, 16               ; f64[3]
.set PS_NCACHE, 40              ; u32
.set PS_CACHE, 48               ; u64[BEE_CACHE] flowers out of reach: x 14, z 14, y 10 bits, then the time 26
GOALDEF _gl_bee_pollinate, GF_MOVE | GF_EVERY, Lpo_use, Lpo_cont, Lpo_start, Lpo_stop, Lpo_tick
Lpo_use:
    BBEGIN
    ldr w9, [x20, #BU_FLOWERCD]
    cmp w9, #0
    b.gt 8f
    ldr w9, [x19, #LD_FLAGS]
    tbnz w9, #LDB_NECTAR, 8f
    bl Lraining
    cbnz w0, 8f
    bl Lflower
    cbz w0, 7f
    LLDP w1, w2, x20, BU_FLOWER
    ldr w3, [x20, #BU_FLOWER+8]
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    BF s3, BF_FLY
    fcvt d3, s3
    mov x0, x19
    bl _nav_move_to
    bl Lcalm
    b 9f
7:  bl Lflowerwait
8:  mov w0, #0
9:  LEAVE

; flower(x19, x20, x21 state) -> w0 1 with BU_FLOWER: the first flower it can reach within 5 blocks, nearest
; first by Manhattan distance, then x, y, and +z before -z
Lflower:
    ENTER 16 + 8 + BEE_CACHE*8
    str wzr, [sp, #12]                  ; new cache
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    fmov s8, w9
    fmov s9, w10
    fmov s10, w11
    mov w22, #0                         ; depth
1:  mov w9, #5
    cmp w22, #5
    csel w23, w22, w9, lo               ; most x
    neg w24, w23                        ; x
2:  cmp w24, #0
    cneg w9, w24, lt
    sub w9, w22, w9
    mov w10, #5
    cmp w9, #5
    csel w25, w9, w10, lo               ; most y
    neg w26, w25                        ; y
3:  cmp w24, #0
    cneg w9, w24, lt
    cmp w26, #0
    cneg w10, w26, lt
    sub w27, w22, w9
    sub w27, w27, w10                   ; z
    cmp w27, #5
    b.gt 6f
4:  fmov w9, s8
    fmov w10, s9
    fmov w11, s10
    add w9, w9, w24
    add w10, w10, w26
    add w11, w11, w27
    stp w9, w10, [sp]
    str w11, [sp, #8]
    mov x1, sp
    bl Lattracts
    cbz w0, 5f
    ldp w9, w10, [sp]
    ldr w11, [sp, #8]
    and x28, x9, #0x3fff
    bfi x28, x11, #14, #14
    bfi x28, x10, #28, #10
    ; tried in vain not long ago?
    ldr x12, [x19, #EN_LEVEL]
    ldr x12, [x12, #LVL_TIME]
    ldr w9, [x21, #PS_NCACHE]
    add x10, x21, #PS_CACHE
41: cbz w9, 42f
    sub w9, w9, #1
    ldr x11, [x10], #8
    eor x13, x11, x28
    lsl x13, x13, #26
    cbnz x13, 41b
    lsr x13, x11, #38                   ; until
    sub w13, w13, w12
    sbfx w13, w13, #0, #26
    cmp w13, #0
    b.le 42f
    mov x0, x11
    b 43f
42: mov x0, x19
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    mov w4, #1
    bl _nav_create
    cbz x0, 421f
    ldr w9, [x0, #PH_REACHED]
    cbnz w9, 7f
421: ldr x12, [x19, #EN_LEVEL]
    ldr x12, [x12, #LVL_TIME]
    add x12, x12, #600
    mov x0, x28
    bfi x0, x12, #38, #26
43: ldr w9, [sp, #12]
    cmp w9, #BEE_CACHE
    b.hs 5f                             ; more than that are searched again
    add x10, sp, #24
    str x0, [x10, w9, uxtw #3]
    add w9, w9, #1
    str w9, [sp, #12]
5:  neg w27, w27
    tbnz w27, #31, 4b                   ; -z after +z
6:  add w26, w26, #1
    cmp w26, w25
    b.le 3b
    add w24, w24, #1
    cmp w24, w23
    b.le 2b
    add w22, w22, #1
    cmp w22, #15
    b.le 1b
    mov w0, #0
    b 8f
7:  ldr x9, [sp]
    ldr w10, [sp, #8]
    str x9, [x20, #BU_FLOWER]
    str w10, [x20, #BU_FLOWER+8]
    ldr w9, [x20, #BU_BITS]
    orr w9, w9, #BUB_FLOWER
    str w9, [x20, #BU_BITS]
    mov w0, #1
8:  ldr w9, [sp, #12]
    str w9, [x21, #PS_NCACHE]
    add x10, sp, #24
    add x11, x21, #PS_CACHE
81: cbz w9, 9f
    ldr x12, [x10], #8
    str x12, [x11], #8
    sub w9, w9, #1
    b 81b
9:  LEAVE

Lpo_cont:
    BBEGIN
    ldr w9, [x20, #BU_BITS]
    mov w10, #(BUB_POLL | BUB_FLOWER)
    bics wzr, w10, w9
    b.ne 8f
    bl Lraining
    cbnz w0, 8f
    ldr w9, [x21, #PS_GOOD]
    cmp w9, #400
    b.le 1f
    add x0, x19, #EN_RNG
    bl _lr_float
    BF s1, BF_ROLLIN                    ; 0.2f
    fcmp s0, s1
    b.pl 8f
1:  bl Lcalm
    b 9f
8:  mov w0, #0
9:  LEAVE
Lpo_start:
    str xzr, [x2]                       ; PS_GOOD, PS_SOUND. Where it hovered last stays, as in vanilla
    str wzr, [x2, #PS_TICKS]
    BBEGIN
    mov w1, #1
    bl Lpollinating
    str wzr, [x20, #BU_NONECTAR]
    LEAVE
Lpo_stop:
    BBEGIN
    ldr w9, [x21, #PS_GOOD]
    cmp w9, #400
    b.le 1f
    mov w1, #1
    bl Lnectar
1:  mov w1, #0
    bl Lpollinating
    mov x0, x19
    bl _nav_stop
    mov w9, #200
    str w9, [x20, #BU_FLOWERCD]
    LEAVE
; wanted(x19, x21): it drifts to the place it hovers at
Lwanted:
    ldp d0, d1, [x21, #PS_HOVER]
    ldr d2, [x21, #PS_HOVER+16]
    BF s3, BF_WANT
    fcvt d3, s3
    mov x0, x19
    b _ai_want
; distto(x19, x1 f64[3]) -> d0. Leaf
Ldistto:
    ldp d0, d1, [x1]
    ldr d2, [x1, #16]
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
    fsqrt d0, d0
    ret
; shift(x19) -> d0: up to a third of a block aside
Lshift:
    stp x29, x30, [sp, #-16]!
    add x0, x19, #EN_RNG
    bl _lr_float
    fmov s1, #2.0
    fmul s0, s0, s1
    fmov s1, #1.0
    fsub s0, s0, s1
    BF s1, BF_OFFSET
    fmul s0, s0, s1
    fcvt d0, s0
    ldp x29, x30, [sp], #16
    ret
Lpo_tick:
    BBEGIN 32
    ldr w9, [x20, #BU_BITS]
    tbz w9, #1, 9f
    ldr w9, [x21, #PS_TICKS]
    add w9, w9, #1
    str w9, [x21, #PS_TICKS]
    cmp w9, #600
    b.le 1f
    bl Ldropflower
    mov w1, #0
    bl Lpollinating
    mov w9, #200
    str w9, [x20, #BU_FLOWERCD]
    b 9f
1:  LLDP w1, w2, x20, BU_FLOWER
    ldr w3, [x20, #BU_FLOWER+8]
    scvtf d8, w1
    scvtf d9, w2
    scvtf d10, w3
    fmov d3, #0.5
    fadd d8, d8, d3
    fadd d10, d10, d3
    BF s3, BF_FLOWER
    fcvt d3, s3
    fadd d9, d9, d3
    stp d8, d9, [sp]
    str d10, [sp, #16]
    mov x1, sp
    bl Ldistto
    fmov d1, #1.0
    fcmp d0, d1
    mov w9, #1
    b.gt 2f
    ldr w10, [x21, #PS_HOVERS]
    cbnz w10, 3f
2:  stp d8, d9, [x21, #PS_HOVER]
    str d10, [x21, #PS_HOVER+16]
    str w9, [x21, #PS_HOVERS]
    b.le 3f
    bl Lwanted
    b 9f
3:  add x1, x21, #PS_HOVER
    bl Ldistto
    LFD d1, 0x3fb999999999999a          ; 0.1
    fcmp d0, d1
    b.hi 6f
    add x0, x19, #EN_RNG                ; there: now and then another spot over the flower
    mov w1, #25
    bl _lr_bound
    mov w22, w0
    cbnz w0, 5f
    bl Lshift
    fadd d11, d8, d0
    bl Lshift
    fadd d12, d10, d0
    stp d11, d9, [x21, #PS_HOVER]
    str d12, [x21, #PS_HOVER+16]
    mov x0, x19
    bl _nav_stop
5:  mov x0, x19
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _ai_look_at
    cbnz w22, 7f
6:  bl Lwanted
7:  ldr w9, [x21, #PS_GOOD]
    add w9, w9, #1
    str w9, [x21, #PS_GOOD]
    add x0, x19, #EN_RNG
    bl _lr_float
    BF s1, BF_FIVE
    fcmp s0, s1
    b.pl 9f
    ldp w9, w10, [x21, #PS_GOOD]
    add w10, w10, #60
    cmp w9, w10
    b.le 9f
    str w9, [x21, #PS_SOUND]
    mov x0, x19
    LDG w1, Lsndpoll
    fmov s0, #1.0
    fmov s1, #1.0
    bl _land_play
9:  LEAVE

; BeeGrowCropGoal: with nectar and a hive it grows what it flies over
GOALDEF _gl_bee_grow, 0, Lgr_use, Lgr_use, Lnothing, Lnothing, Lgr_tick
Lgr_use:
    BBEGIN
    ldr w9, [x20, #BU_CROPS]
    cmp w9, #10
    b.ge 8f
    add x0, x19, #EN_RNG
    bl _lr_float
    BF s1, BF_THREE
    fcmp s0, s1
    b.mi 8f
    ldr w9, [x19, #LD_FLAGS]
    tbz w9, #LDB_NECTAR, 8f
    bl Lhive
    cbz x0, 8f
    bl Lcalm
    b 9f
8:  mov w0, #0
9:  LEAVE
Lgr_tick:
    BBEGIN
    add x0, x19, #EN_RNG
    mov w1, #15                         ; reducedTickDelay(30)
    bl _lr_bound
    cbnz w0, 9f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w22, d0
    fcvtms w23, d1
    fcvtms w24, d2
    mov w25, #2
1:  sub w23, w23, #1
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl Lblockxyz
    bl Lgrown
    tbnz w0, #31, 2f
    mov w26, w0
    ldr x0, [x19, #EN_LEVEL]
    mov w1, #2011
    mov w2, w22
    mov w3, w23
    mov w4, w24
    mov w5, #15
    bl _lvl_event
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w22
    mov w2, w23
    mov w3, w24
    mov w4, w26
    mov w5, #UPD_ALL
    bl _lvl_set
    ldr w9, [x20, #BU_CROPS]
    add w9, w9, #1
    str w9, [x20, #BU_CROPS]
2:  subs w25, w25, #1
    b.ne 1b
9:  LEAVE

; grown(w0 state, w1 block) -> w0 the state a bee grows it to, or -1
Lgrown:
    ENTER 16
    mov w19, w0
    mov w20, w1
    LDG w0, Lt_grow
    bl _tag_has
    cbz w0, 8f
    ADR x9, Lcropid
    mov w21, #0
1:  ldr w10, [x9, w21, uxtw #2]
    cmp w10, w20
    b.eq 2f
    add w21, w21, #1
    cmp w21, #NCROPS
    b.lo 1b
    b 8f
2:  ADR x9, Lcrops
    add x9, x9, w21, uxtw #4
    ldr w22, [x9, #8]
    cmn w22, #2
    b.ne 3f
    mov w0, w19
    CSTR x1, "berries"
    bl _st_get_str
    cbz x0, 8f
    ldrb w9, [x0]
    cmp w9, #'t'
    b.eq 8f
    mov w0, w19
    CSTR x1, "berries"
    CSTR x2, "true"
    bl _st_with
    b 9f
3:  mov w0, w19
    CSTR x1, "age"
    bl _st_get_str
    cbz x0, 8f
    ldrb w9, [x0]
    sub w10, w9, #'0'
    tbz w22, #31, 4f
    cmp w10, #1
    b.lt 5f
    LDG w0, Ltorchflower
    b 9f
4:  cmp w10, w22
    b.ge 8f
5:  add w9, w9, #1
    str w9, [sp]                        ; one digit and its end
    mov w0, w19
    CSTR x1, "age"
    mov x2, sp
    bl _st_with
    b 9f
8:  mov w0, #-1
9:  LEAVE

; BeeWanderGoal: to a random spot ahead, or back towards a hive more than 24 blocks away
GOALDEF _gl_bee_wander, GF_MOVE, Lwa_use, Lwa_cont, Lwa_start, Lnothing, Lnothing
Lwa_use:
    BBEGIN
    mov x0, x19
    bl _nav_done
    cbz w0, 9f
    add x0, x19, #EN_RNG
    mov w1, #10
    bl _lr_bound
    cmp w0, #0
    cset w0, eq
9:  LEAVE
Lwa_cont:
    stp x29, x30, [sp, #-16]!
    bl _nav_done
    eor w0, w0, #1
    ldp x29, x30, [sp], #16
    ret
Lwa_start:
    BBEGIN 32
    bl Lhive
    cbz x0, 3f
    add x1, x20, #BU_HIVE
    mov w2, #24
    bl Lnear
    cbnz w0, 3f
    LLDP w1, w2, x20, BU_HIVE
    ldr w3, [x20, #BU_HIVE+8]
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d6, #0.5
    fadd d0, d0, d6
    fadd d1, d1, d6
    fadd d2, d2, d6
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d8, d0, d3
    fsub d1, d1, d4
    fsub d9, d2, d5
    fmul d3, d8, d8
    fmul d4, d1, d1
    fmul d5, d9, d9
    fadd d3, d3, d4
    fadd d3, d3, d5
    fsqrt d3, d3                        ; 24 blocks away: never close to 0
    fdiv d8, d8, d3
    fdiv d9, d9, d3
    mov x0, x19
    mov w1, #8
    mov w2, #7
    mov w3, #3
    mov w4, #1
    mov x5, sp
    fmov d0, d8
    fmov d1, d9
    bl _ai_rand_hover
    cbnz w0, 4f
    mov x0, x19
    mov w1, #8
    mov w2, #4
    mov w3, #-2
    mov x4, sp
    fmov d0, d8
    fmov d1, d9
    bl _ai_rand_air
    b 35f
3:  mov x0, x19
    mov x1, sp
    bl _ai_rand_fly
35: cbz w0, 9f
4:  ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    mov w4, #1
    mov x0, x19
    bl _nav_create
    mov x1, x0
    mov x0, x19
    fmov d0, #1.0
    bl _nav_start
9:  LEAVE

; ---------------------------------------------------------------- what the hive asks (blkgame.s)
; _animal_bee_ask(EN*, i32 flower[3]) -> w0 bit 0 it has nectar, bit 1 it knows a flower, then written
FN _animal_bee_ask
    LAI x9, x0
    ldr w10, [x0, #LD_FLAGS]
    ubfx w0, w10, #LDB_NECTAR, #1
    ldr w10, [x9, #BU_BITS]
    tbz w10, #1, 1f
    ldr x11, [x9, #BU_FLOWER]
    ldr w12, [x9, #BU_FLOWER+8]
    str x11, [x1]
    str w12, [x1, #8]
    orr w0, w0, #2
1:  ret

; _animal_bee_left(EN*, const i32 hive[3], w2 ticks inside, const i32 *flower or 0, w4 1 = honey delivered):
; after its NBT is loaded and before the honey's draw: BeehiveBlockEntity.setBeeReleaseData
FN _animal_bee_left
    ENTER
    mov x19, x0
    mov x21, x1
    mov w22, w2
    mov x23, x3
    mov w24, w4
    bl _land_new
    LAI x20, x19
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_NOGRAV
    str w9, [x19, #EN_FLAGS]
    ldr x9, [x21]
    ldr w10, [x21, #8]
    str x9, [x20, #BU_HIVE]
    str w10, [x20, #BU_HIVE+8]
    ldr w9, [x20, #BU_BITS]
    orr w9, w9, #BUB_HIVE
    str w9, [x20, #BU_BITS]
    ldrh w9, [x19, #LX_BITS]
    tst w9, #LXB_LOCKED
    b.ne 2f
    ldr w1, [x19, #LX_AGE]
    cbz w1, 2f
    tbz w1, #31, 1f
    add w1, w1, w22
    cmp w1, #0
    csel w1, w1, wzr, lt
    b 11f
1:  sub w1, w1, w22
    cmp w1, #0
    csel w1, w1, wzr, gt
11: mov x0, x19
    bl _land_set_age
2:  ldr w9, [x19, #LX_LOVE]
    subs w9, w9, w22
    csel w9, w9, wzr, gt
    str w9, [x19, #LX_LOVE]
    cbz x23, 3f
    ldr w9, [x20, #BU_BITS]
    tbnz w9, #1, 3f
    ldr x0, [x19, #EN_LEVEL]
    add x0, x0, #LVL_RNG
    bl _lr_float
    LFS s1, 0x3f666666                  ; 0.9f
    fcmp s0, s1
    b.pl 3f
    ldr x9, [x23]
    ldr w10, [x23, #8]
    str x9, [x20, #BU_FLOWER]
    str w10, [x20, #BU_FLOWER+8]
    ldr w9, [x20, #BU_BITS]
    orr w9, w9, #BUB_FLOWER
    str w9, [x20, #BU_BITS]
3:  cbz w24, 4f
    mov w1, #0
    bl Lnectar
    str wzr, [x20, #BU_CROPS]
4:  mov x0, x19
    bl _land_sync
    LEAVE

; _animal_bee_angry(EN*): goes for the player
FN _animal_bee_angry
    mov x1, #1
    b _ai_set_target

; _animal_bee_sedate(EN*): smoke: it stays out of a hive for 400 ticks
FN _animal_bee_sedate
    LAI x9, x0
    mov w10, #400
    str w10, [x9, #BU_STAYOUT]
    ret

; _animal_bees_anger(LVL*, w1 x, w2 y, w3 z): BeehiveBlock.angerNearbyBees: those without a target, if the
; player is about too
FN _animal_bees_anger
    ENTER 48 + 128*8
    mov x19, x0
    ADR x20, _ai_player
    ldr w9, [x20, #PV_FLAGS]
    tst w9, #TIF_PRESENT
    b.eq 9f
    ldr x9, [x20, #PV_LEVEL]
    cmp x9, x19
    b.ne 9f
    sub w1, w1, #8
    sub w2, w2, #6
    sub w3, w3, #8
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d6, #17.0
    fmov d7, #13.0
    fadd d3, d0, d6
    fadd d4, d1, d7
    fadd d5, d2, d6
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    ldp d16, d17, [x20, #PV_BOX]
    ldp d18, d19, [x20, #PV_BOX+16]
    ldp d20, d21, [x20, #PV_BOX+32]
    fcmp d16, d3
    b.pl 9f
    fcmp d17, d4
    b.pl 9f
    fcmp d18, d5
    b.pl 9f
    fcmp d19, d0
    b.le 9f
    fcmp d20, d1
    b.le 9f
    fcmp d21, d2
    b.le 9f
    mov x1, sp
    add x2, sp, #48
    mov w3, #128
    bl _ent_in_box
    mov w21, w0
    add x22, sp, #48
1:  cbz w21, 9f
    sub w21, w21, #1
    ldr x23, [x22], #8
    ADR x9, _land_bee
    ldr w9, [x9, #LS_TYPE]
    ldr w10, [x23, #EN_TYPE]
    cmp w9, w10
    b.ne 1b
    ldr x9, [x23, #EN_AI]
    cbz x9, 1b
    mov x0, x23
    bl _ai_target
    cbnz x0, 1b
    add x0, x19, #LVL_RNG               ; which player
    mov w1, #1
    bl _lr_bound
    mov x0, x23
    mov x1, #1
    bl _ai_set_target
    b 1b
9:  LEAVE

; ---------------------------------------------------------------- saving
; write(EN*, NW*)
Lbee_write:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr x21, [x0, #EN_AI]
    cbz x21, 9f                         ; without a mind there is nothing of its own to tell
    ldr w22, [x21, #BU_BITS]
    tbz w22, #0, 1f
    mov x0, x20
    CSTR x1, "hive_pos"
    add x2, x21, #BU_HIVE
    mov w3, #3
    bl _nbtw_ints
1:  tbz w22, #1, 2f
    mov x0, x20
    CSTR x1, "flower_pos"
    add x2, x21, #BU_FLOWER
    mov w3, #3
    bl _nbtw_ints
2:  ldr w23, [x19, #LD_FLAGS]
    ubfx w2, w23, #LDB_NECTAR, #1
    LNUM _nbtw_byte, "HasNectar"
    ubfx w2, w23, #LDB_STUNG, #1
    LNUM _nbtw_byte, "HasStung"
    ldrsw x2, [x21, #BU_NONECTAR]
    LNUM _nbtw_int, "TicksSincePollination"
    ldrsw x2, [x21, #BU_STAYOUT]
    LNUM _nbtw_int, "CannotEnterHiveTicks"
    ldrsw x2, [x21, #BU_CROPS]
    LNUM _nbtw_int, "CropsGrownSincePollination"
    ldr x2, [x21, #BU_END]
    LNUM _nbtw_long, "anger_end_time"
    add x2, x19, #LX_U1
    ldrh w9, [x19, #LX_BITS]
    tst w9, #LXB_U1
    b.ne 3f
    add x0, x21, #BU_ANGRYAT
    bl _ai_who
    cbz x0, 9f
    add x2, x0, #EN_UUID
    ADR x9, _passive_player_uuid
    cmp x0, #1
    csel x2, x9, x2, eq
3:  mov x0, x20
    CSTR x1, "angry_at"
    bl _land_uuid_write
9:  LEAVE

; read(EN*, const NV*)
Lbee_read:
    ENTER 64
    mov x19, x0
    mov x20, x1
    LAI x21, x19
.macro BRINT key
    mov x0, x20
    CSTR x1, "\key"
    mov w2, #0
    bl _land_nbt_int
.endm
    BRINT "HasNectar"
    tst w0, #0xff
    cset w22, ne
    BRINT "HasStung"
    tst w0, #0xff
    cset w0, ne
    ldr w9, [x19, #LD_FLAGS]
    bfi w9, w22, #LDB_NECTAR, #1
    bfi w9, w0, #LDB_STUNG, #1
    str w9, [x19, #LD_FLAGS]
    BRINT "TicksSincePollination"
    str w0, [x21, #BU_NONECTAR]
    BRINT "CannotEnterHiveTicks"
    str w0, [x21, #BU_STAYOUT]
    BRINT "CropsGrownSincePollination"
    str w0, [x21, #BU_CROPS]
    mov x0, x20
    CSTR x1, "hive_pos"
    add x2, x21, #BU_HIVE
    bl _land_nbt_pos
    mov w22, w0
    mov x0, x20
    CSTR x1, "flower_pos"
    add x2, x21, #BU_FLOWER
    bl _land_nbt_pos
    orr w9, w22, w0, lsl #1
    str w9, [x21, #BU_BITS]
    ; anger_end_time, or an old AngerTime counted from now
    mov x9, #-1
    str x9, [x21, #BU_END]
    mov x0, sp
    mov x1, x20
    CSTR x2, "anger_end_time"
    bl _nbtr_get
    sub w9, w0, #1
    cmp w9, #5
    b.hi 1f
    mov x0, sp
    bl _nbtr_int
    str x0, [x21, #BU_END]
    b 2f
1:  mov x0, sp
    mov x1, x20
    CSTR x2, "AngerTime"
    bl _nbtr_get
    sub w9, w0, #1
    cmp w9, #5
    b.hi 2f
    mov x0, sp
    bl _nbtr_int
    ldr x9, [x19, #EN_LEVEL]
    ldr x9, [x9, #LVL_TIME]
    add x9, x9, w0, sxtw
    str x9, [x21, #BU_END]
2:  LSTP xzr, xzr, x21, BU_ANGRYAT
    mov x0, x20
    CSTR x1, "angry_at"
    add x2, x19, #LX_U1
    bl _land_uuid_read
    ldrh w9, [x19, #LX_BITS]
    and w9, w9, #~LXB_U1
    cbz w0, 4f
    LLDP x10, x11, x19, LX_U1
    ADR x12, _passive_player_uuid
    ldp x12, x13, [x12]
    cmp x10, x12
    ccmp x11, x13, #0, eq
    b.ne 3f
    mov x10, #1
    str x10, [x21, #BU_ANGRYAT]
    b 4f
3:  orr w9, w9, #LXB_U1
4:  strh w9, [x19, #LX_BITS]
    LEAVE

; without blkgame.s's hives no bee finds room
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
    .globl _bg_hive_free
    .weak_definition _bg_hive_free
_bg_hive_free:
    mov w0, #0
    ret
    .globl _bg_hive_enter
    .weak_definition _bg_hive_enter
_bg_hive_enter:
    mov w0, #0
    ret
    .globl _view_stick
    .weak_definition _view_stick
_view_stick:                    ; view.s
    ret
