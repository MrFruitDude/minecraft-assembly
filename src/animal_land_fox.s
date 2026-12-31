; The fox: sleeps by day in the shade, stalks and pounces, carries things in its mouth, eats berries, trusts
; who bred it. Ported from reference/horizon crates/horizon-client/src/mobs/fox.rs and
; horizon-gameplay/src/foxes.rs.
; Its two trusted players are LX_U1 (with LXB_U1) and LX_OWN (with LXB_FOX2).
.set LAND_DEFS_ONLY, 1
.include "../animal_land.s"

; bits of LD_FLAGS
.set FF_SIT, LDF_SITTING
.set FF_CROUCH, LDF_A
.set FF_SLEEP, LDF_B
.set FF_FACE, LDF_C             ; lies on its face
.set FF_POUNCE, LDF_ANGRY
.set FF_INTEREST, 1<<20         ; not drawn itself: LD_D4 follows it
.set FF_DEFEND, 1<<21
.set FF_ALL, FF_SIT | FF_CROUCH | FF_SLEEP | FF_FACE | FF_POUNCE | FF_INTEREST | FF_DEFEND
.set LXB_FOX2, LXB_USER
.set LX_EATEN, LX_OWN+16        ; i32 ticksSinceEaten
.set FU_SLEEP, AI_USER          ; i32 goal ticks until it may fall asleep
.set FU_SHELTER, AI_USER+4      ; i32
.set FU_WAITED, AI_USER+8       ; i32 ticks at the berries
.set MB_REACHED, 24             ; of _gl_walk_block's state: aicore.s
.set MB_POS, 0

    LAND_ROW _land_fox, "fox", "fox_food", "entity.fox.ambient", "entity.fox.hurt", "entity.fox.death", Lai_fox
    LAND_HOOKS new=Lfox_new, finalize=Lfox_fin, pre=Lfox_pre, step=Lfox_step, hurtend=Lfox_hurtend, ambient=Lfox_ambient, eat=Lfox_eat, child=Lfox_child, write=Lfox_write, read=Lfox_read, loot=Lfox_loot
    LAND_NUM LSF_AGEABLE | LSF_ANIMAL | LSF_SCALE | LSF_ORBLATE, 120, 1.0, 0.6, 0.6, 0.34375

.section __DATA,__const
.p2align 3
Lai_fox:
    .quad Lg_fox, Lt_fox
    .long SPF_ANIMAL | SPF_FLOAT, NAV_GROUND, MV_GROUND, LK_DEFAULT
    .float 0, 0, 0, 0, 0, 0, 0, 0
    .float 0, 0, 0, 0
    .quad Lm_fox, Lfox_bite, 0, 0, Lfox_move, Lfox_look, 0
    .space SP_SIZE - SP_STABLE - 8
Lm_fox:
    LMALUS PT_NEARFIRE, 16.0
    LMALUS PT_FIRE, -1.0
    LMALUS PT_NEARDAMAGE, 0.0
    LMALUS PT_DAMAGE, 0.0
    .long -1, 0
.p2align 3
Lg_fox:
    GOAL 0, _gl_fox_float, Lw_float
    GOAL 1, _gl_fox_face
    GOAL 2, _gl_fox_panic, Lw_panic
    GOAL 3, _gl_fox_breed, Lw_breed
    GOAL 4, _gl_avoid, Lp_player
    GOAL 4, _gl_avoid, Lp_wolf
    GOAL 4, _gl_avoid, Lp_bear
    GOAL 5, _gl_fox_stalk
    GOAL 6, _gl_fox_pounce
    GOAL 6, _gl_fox_shelter
    GOAL 7, _gl_fox_melee, Lw_melee
    GOAL 7, _gl_fox_sleep
    GOAL 8, _gl_fox_follow, Lw_follow
    GOAL 9, _gl_fox_village
    GOAL 10, _gl_fox_berries, Lp_berries
    GOAL 10, _gl_leap, Lp_leap
    GOAL 11, _gl_stroll, Lp_stroll
    GOAL 11, _gl_fox_items
    GOAL 12, _gl_fox_look, Lw_look
    GOAL 13, _gl_fox_perch
    GOALS_END
Lt_fox:
    GOAL 3, _gl_fox_defend
    GOAL 4, _gl_nearest, Lp_landred
    GOAL 4, _gl_nearest, Lp_turtlered
    GOAL 6, _gl_nearest, Lp_fishred
    GOAL 4, _gl_nearest, Lp_fishsnow
    GOAL 6, _gl_nearest, Lp_landsnow
    GOAL 6, _gl_nearest, Lp_turtlesnow
    GOALS_END
Lw_float: .quad _gl_float, 0, 0, Lclear, 0
Lw_panic: .quad _gl_panic, Lp_panic, Lnotdefending, 0, 0
Lw_breed: .quad _gl_breed, Lp_breed, 0, Lclear, 0
Lw_melee: .quad _gl_melee, Lp_melee, Lmaybite, Lcalmdown, 0
Lw_follow: .quad _gl_follow_parent, Lp_follow, 0, Lclear, 0
Lw_look: .quad _gl_look_player, Lp_look, Lmaylook, 0, 1
Lp_panic: .double 2.2
    .quad 0, 0, 0, 0
Lp_breed: .double 1.0
    .quad 0, _land_breed
Lp_melee: .quad 0x3ff3333340000000      ; 1.2f
    .long GMLF_FOLLOW | GMLF_NOSWING, 0
    .quad 0, 0
Lp_follow: .double 1.25
    .quad 0, 0, 0, 0
Lp_look: .float 24.0, 0
    .quad 0, 0
Lp_leap: .float 0.4, 0
Lp_stroll: .double 1.0
    .long 0, GSTF_DRY
    .float 0.001
    .long 0
    .quad 0, 0
.macro AVOID sym, dist, players, types, filter, when
\sym: .double 1.6, 1.4
    .float \dist
    .long \players
    .quad \types, \filter, \when
.endm
    AVOID Lp_player, 16.0, 1, 0, Lstranger, 0
    AVOID Lp_wolf, 8.0, 0, Ltl_wolf, Lwild, Lnotdefending
    AVOID Lp_bear, 8.0, 0, Ltl_bear, 0, Lnotdefending
.macro NEAR sym, interval, types, filter, gate
\sym: .long GNTF_MOBS, \interval
    .quad \types, \filter, \gate, 0, 0, 0, 0
.endm
    NEAR Lp_landred, 10, Ltl_land, 0, Lred
    NEAR Lp_turtlered, 10, Ltl_turtle, Lbabyashore, Lred
    NEAR Lp_fishred, 20, Ltl_fish, 0, Lred
    NEAR Lp_fishsnow, 20, Ltl_fish, 0, Lsnow
    NEAR Lp_landsnow, 10, Ltl_land, 0, Lsnow
    NEAR Lp_turtlesnow, 10, Ltl_turtle, Lbabyashore, Lsnow
Lp_berries: .quad 0x3ff3333340000000, 12 | 1 << 32, Lripe, 0
    .double 2.0
    .quad Lawake
Lnames: .quad Lnred, Lnsnow, 0
.macro NAMES sym, names:vararg
    .section __TEXT,__cstring,cstring_literals
    .irp n, \names
Lnm_\n: .asciz "minecraft:\n"
    .endr
    .section __DATA,__const
    .p2align 3
\sym:
    .irp n, \names
    .quad Lnm_\n
    .endr
    .quad 0
.endm
    NAMES Lnn_wolf, wolf
    NAMES Lnn_bear, polar_bear
    NAMES Lnn_land, chicken, rabbit
    NAMES Lnn_turtle, turtle
    NAMES Lnn_fish, cod, salmon, tropical_fish
    NAMES Lnn_tame, cat, parrot, nautilus
    NAMES Lnn_held, emerald, egg, rabbit_foot, rabbit_hide, wheat, leather, feather
.section __TEXT,__cstring,cstring_literals
Lnred: .asciz "red"
Lnsnow: .asciz "snow"

.zerofill __DATA,__bss,Ltl_wolf,8,2
.zerofill __DATA,__bss,Ltl_bear,8,2
.zerofill __DATA,__bss,Ltl_land,16,2
.zerofill __DATA,__bss,Ltl_turtle,8,2
.zerofill __DATA,__bss,Ltl_fish,16,2
.zerofill __DATA,__bss,Ltl_tame,16,2
.zerofill __DATA,__bss,Lheld,32,2
.data
.p2align 2
Lready: .long 0
Lbush: .long -1                 ; blocks
Lvines: .long -1
Lvineplant: .long -1
Lpowder: .long -1
Lsnowblock: .long -1
Lsweet: .long -1                ; items
Lglow: .long -1
Linvisible: .long -1
Lt_snowy: .long -1              ; biome tag
Ltype: .long -1
Litemtype: .long -1
Ls_sleep: .long -1              ; sounds
Ls_screech: .long -1
Ls_ambient: .long -1
Ls_eat: .long -1
Ls_aggro: .long -1
Ls_bite: .long -1
Ls_sniff: .long -1
Ls_spit: .long -1
Ls_pick: .long -1
Ls_vine: .long -1
.text

; ids, once, with the first fox
Lids:
    LDG w9, Lready
    cbz w9, 1f
    ret
1:  ENTER
    mov w9, #1
    ADR x10, Lready
    str w9, [x10]
    LFIND Lbush, _blk_find, "minecraft:sweet_berry_bush"
    LFIND Lvines, _blk_find, "minecraft:cave_vines"
    LFIND Lvineplant, _blk_find, "minecraft:cave_vines_plant"
    LFIND Lpowder, _blk_find, "minecraft:powder_snow"
    LFIND Lsnowblock, _blk_find, "minecraft:snow"
    LFIND Lsweet, _item_find, "minecraft:sweet_berries"
    LFIND Lglow, _item_find, "minecraft:glow_berries"
    LREG Linvisible, mob_effect, invisibility
    LTAG Lt_snowy, 4, "minecraft:spawns_snow_foxes"
    LFIND Ltype, _ent_find, "minecraft:fox"
    LFIND Litemtype, _ent_find, "minecraft:item"
    LFIND Ls_sleep, _snd_find, "minecraft:entity.fox.sleep"
    LFIND Ls_screech, _snd_find, "minecraft:entity.fox.screech"
    LFIND Ls_ambient, _snd_find, "minecraft:entity.fox.ambient"
    LFIND Ls_eat, _snd_find, "minecraft:entity.fox.eat"
    LFIND Ls_aggro, _snd_find, "minecraft:entity.fox.aggro"
    LFIND Ls_bite, _snd_find, "minecraft:entity.fox.bite"
    LFIND Ls_sniff, _snd_find, "minecraft:entity.fox.sniff"
    LFIND Ls_spit, _snd_find, "minecraft:entity.fox.spit"
    LFIND Ls_pick, _snd_find, "minecraft:block.sweet_berry_bush.pick_berries"
    LFIND Ls_vine, _snd_find, "minecraft:block.cave_vines.pick_berries"
.macro TYPES tl, names
    ADR x0, \tl
    ADR x1, \names
    bl _ai_types
.endm
    TYPES Ltl_wolf, Lnn_wolf
    TYPES Ltl_bear, Lnn_bear
    TYPES Ltl_land, Lnn_land
    TYPES Ltl_turtle, Lnn_turtle
    TYPES Ltl_fish, Lnn_fish
    TYPES Ltl_tame, Lnn_tame
    mov w19, #0
2:  ADR x9, Lnn_held
    ldr x0, [x9, w19, uxtw #3]
    cbz x0, 3f
    bl _item_find
    ADR x9, Lheld
    str w0, [x9, w19, uxtw #2]
    add w19, w19, #1
    b 2b
3:  LEAVE

; ---------------------------------------------------------------- small questions. Leaf, x0 EN*, w9-w10
.macro FTEST bits, cc                   ; w0 = whether any (ne) or none (eq) of the bits is set
    ldr w9, [x0, #LD_FLAGS]
    MOV32 w10, \bits
    tst w9, w10
    cset w0, \cc
    ret
.endm
; canmove: awake, not sitting, not on its face
Lcanmove:
    FTEST (FF_SLEEP | FF_SIT | FF_FACE), eq
Lawake:
    FTEST FF_SLEEP, eq
Lmaybite:
    FTEST (FF_SIT | FF_SLEEP | FF_CROUCH | FF_FACE), eq
Lmaylook:
    FTEST (FF_FACE | FF_INTEREST), eq
Lnotdefending:
    ldr w9, [x0, #LD_FLAGS]
    ldr x10, [x0, #EN_TARGET]           ; without a target it is over
    ubfx w9, w9, #21, #1
    cmp x10, #0
    csinc w0, wzr, w9, eq
    eor w9, w9, #1
    csinc w0, w9, wzr, ne
    ret
Lred:
    ldr w9, [x0, #LD_D0]
    cmp w9, #0
    cset w0, eq
    ret
Lsnow:
    ldr w9, [x0, #LD_D0]
    cmp w9, #0
    cset w0, ne
    ret
; clearbits(x0, w1 bits)
.macro FCLEAR e, bits
    ldr w9, [\e, #LD_FLAGS]
    MOV32 w10, \bits
    bic w9, w9, w10
    str w9, [\e, #LD_FLAGS]
.endm
.macro FSET e, bits
    ldr w9, [\e, #LD_FLAGS]
    MOV32 w10, \bits
    orr w9, w9, w10
    str w9, [\e, #LD_FLAGS]
.endm
; clear(EN*): clearStates
Lclear:
    FCLEAR x0, FF_ALL
    ret
Lcalmdown:
    FCLEAR x0, FF_INTEREST
    ret
; wild(EN*, EN*) -> w0: nobody's pet
Lwild:
    mov w0, #1
    ldr x9, [x1, #EN_AI]
    cbz x9, 1f
    ldr w9, [x9, #AI_FLAGS]
    tst w9, #AIF_TAME
    cset w0, eq
1:  ret
; babyashore(EN*, who): a baby turtle out of the water
Lbabyashore:
    ldr w9, [x1, #EN_FLAGS]
    mov w10, #(EF2_BABY | EF2_INWATER)
    and w9, w9, w10
    cmp w9, #EF2_BABY
    cset w0, eq
    ret
; trusts(EN*, const u64 uuid[2]) -> w0. Leaf: x9-x14
Ltrusts:
    ldp x9, x10, [x1]
    ldrh w14, [x0, #LX_BITS]
    tst w14, #LXB_U1
    b.eq 1f
    LLDP x11, x12, x0, LX_U1
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.eq 8f
1:  tst w14, #LXB_FOX2
    b.eq 7f
    LLDP x11, x12, x0, LX_OWN
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.eq 8f
7:  mov w0, #0
    ret
8:  mov w0, #1
    ret
; trust(EN*, const u64 uuid[2]): addTrustedEntity: the first place, then always the second. Leaf
Ltrust:
    ldp x9, x10, [x1]
    ldrh w11, [x0, #LX_BITS]
    tst w11, #LXB_U1
    b.ne 1f
    LSTP x9, x10, x0, LX_U1
    orr w11, w11, #LXB_U1
    strh w11, [x0, #LX_BITS]
    ret
1:  LSTP x9, x10, x0, LX_OWN
    orr w11, w11, #LXB_FOX2
    strh w11, [x0, #LX_BITS]
    ret
; stranger(EN*, who 1): the player neither sneaks, watches only, nor is trusted
Lstranger:
    ADR x9, _ai_player
    ldr w9, [x9, #PV_FLAGS]
    mov w10, #(TIF_SNEAK | TIF_SPECTATOR)
    tst w9, w10
    b.ne 1f
    stp x29, x30, [sp, #-16]!
    ADR x1, _passive_player_uuid
    bl Ltrusts
    eor w0, w0, #1
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #0
    ret

; tgt(x19, x1 TI*) -> x0 who, 0 when there is none that lives; TI is filled in when x0 is set
Ltgt:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x1, xzr, [sp, #16]
    mov x0, x19
    bl _ai_target
    cbz x0, 9f
    str x0, [sp, #24]
    ldr x1, [sp, #16]
    bl _ai_info
    cbz w0, 8f
    ldr x1, [sp, #16]
    ldr w9, [x1, #TI_FLAGS]
    ldr x0, [sp, #24]
    tst w9, #TIF_ALIVE
    csel x0, x0, xzr, ne
    b 9f
8:  mov x0, #0
9:  ldp x29, x30, [sp], #32
    ret
; dist2(x19, x1 f64[3]) -> d0. Leaf
Ldist2:
    ldp d0, d1, [x1]
    ldr d2, [x1, #16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fmul d3, d3, d3
    fmul d4, d4, d4
    fmul d5, d5, d5
    fadd d0, d3, d4
    fadd d0, d0, d5
    ret
; lookat(x19, x1 TI*): at its eyes, with the head's own speed
Llookat:
    MOV32 w9, 0x42960000                ; its getMaxHeadYRot 75 and getMaxHeadXRot 40 at most
    MOV32 w10, 0x42200000
    mov x0, x19
    ldr d0, [x1, #TI_POS]
    ldr d1, [x1, #TI_EYEY]
    ldr d2, [x1, #TI_POS+16]
    fmov s3, w9
    fmov s4, w10
    b _ai_look_speed

; alertable(EN*) -> w0: somebody within 12 blocks who would wake it
Lalertable:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    mov w11, #(TIF_ALIVE | TIF_CREATIVE | TIF_SPECTATOR | TIF_HIDDEN | TIF_SNEAK)
    and w11, w10, w11
    cmp w11, #TIF_ALIVE
    b.ne 1f
    tst w10, #TIF_PRESENT
    b.eq 1f
    ldr x10, [x9, #PV_LEVEL]
    ldr x11, [x19, #EN_LEVEL]
    cmp x10, x11
    b.ne 1f
    ldr d0, [x9, #PV_POS+8]
    ldr d1, [x19, #EN_POS+8]
    fabd d0, d0, d1
    fmov d1, #6.0
    fcmp d0, d1
    b.hi 1f
    ldr d6, [x9, #PV_VIS]               ; how far it notices the player
    fmov d1, #1.0
    fcmp d6, #0.0
    fcsel d6, d1, d6, eq
    fmov d1, #12.0
    fmul d6, d6, d1
    fmov d1, #2.0
    fmaxnm d6, d6, d1
    fmul d6, d6, d6
    add x1, x9, #PV_POS
    bl Ldist2
    fcmp d0, d6
    mov w0, #1
    b.ls 9f
1:  mov x0, x19
    ADR x1, Lwakes
    fmov d0, #12.0
    fmov d1, #7.0
    bl _land_any
    cmp x0, #0
    cset w0, ne
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; wakes(EN*, EN *it) -> w0
Lwakes:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w9, [x20, #EN_TYPE]
    LDG w10, Ltype
    cmp w9, w10
    b.eq 8f
    LDG w10, Litemtype
    cmp w9, w10
    b.eq 8f
    mov w0, w9
    bl Lismob
    cbz w0, 9f
    ldr d0, [x20, #EN_POS+8]
    ldr d1, [x19, #EN_POS+8]
    fabd d0, d0, d1
    fmov d1, #6.0
    fcmp d0, d1
    b.hi 8f
    fmov d8, #12.0
    LDG w1, Linvisible
    tbnz w1, #31, 1f
    mov x0, x20
    bl _ent_effect
    cmp w0, #0
    b.lt 1f
    fmov d8, #2.0
1:  add x1, x20, #EN_POS
    bl Ldist2
    fmul d8, d8, d8
    fcmp d0, d8
    b.hi 8f
    ldr w10, [x20, #EN_TYPE]            ; a pet does not
    ADR x9, Ltl_tame
    ldr w11, [x9], #4
2:  cbz w11, 3f
    sub w11, w11, #1
    ldr w12, [x9], #4
    cmp w12, w10
    b.ne 2b
    b 4f
3:  ADR x9, Ltl_wolf
    ldr w12, [x9, #4]
    cmp w12, w10
    b.ne 7f
4:  mov x1, x20
    bl Lwild
    b 9f
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE
; ismob(w0 entity type) -> w0: something that lives: it has a health attribute
Lismob:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    ldr w9, [sp, #16]
    mov w10, #ET_SIZE
    umaddl x0, w9, w10, x0
    ldr s0, [x0, #ET_HEALTH]
    fcmp s0, #0.0
    cset w0, gt
    ldp x29, x30, [sp], #32
    ret
; say(e, sym): a sound at its feet at 1/1
.macro FSAY e, sym
    mov x0, \e
    LDG w1, \sym
    fmov s0, #1.0
    fmov s1, #1.0
    bl _land_play
.endm
; pathclear(x19, x1 const f64 to[3]) -> w0: six points on the way, each with three replaceable blocks above
Lpathclear:
    ENTER
    ldp d8, d9, [x19, #EN_POS]
    ldr d10, [x19, #EN_POS+16]
    ldr d11, [x1]
    ldr d12, [x1, #16]
    fsub d11, d11, d8                   ; x, z difference
    fsub d12, d12, d10
    fdiv d13, d12, d11                  ; slope
    mov w20, #0
1:  scvtf s0, w20
    fmov s1, #6.0
    fdiv s0, s0, s1
    fcvt d0, s0
    fcmp d13, #0.0
    b.ne 2f
    movi d2, #0
    fmul d1, d11, d0
    b 3f
2:  fmul d2, d12, d0
    fdiv d1, d2, d13
3:  fadd d1, d1, d8
    fadd d2, d2, d10
    fcvtms w21, d1
    fcvtms w22, d2
    mov w23, #1
4:  scvtf d0, w23
    fadd d0, d0, d9
    fcvtms w2, d0
    mov x0, x19
    mov w1, w21
    mov w3, w22
    bl _land_block
    ldr w9, [x2, #ST_FLAGS]
    tst w9, #SF_REPLACEABLE
    b.eq 8f
    add w23, w23, #1
    cmp w23, #4
    b.lt 4b
    add w20, w20, #1
    cmp w20, #6
    b.lt 1b
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; ---------------------------------------------------------------- controls
Lfox_move:
    ldr w9, [x0, #LD_FLAGS]
    MOV32 w10, (FF_SLEEP | FF_SIT | FF_FACE)
    tst w9, w10
    b.ne 1f
    b _ai_move
1:  ret
Lfox_look:
    ldr w9, [x0, #LD_FLAGS]
    MOV32 w10, FF_SLEEP
    tst w9, w10
    b.ne 1f
    MOV32 w10, (FF_POUNCE | FF_CROUCH | FF_INTEREST | FF_FACE)
    tst w9, w10                         ; stalking keeps its pitch
    mov w10, #LK_FIXED
    mov w11, #LK_DEFAULT
    csel w10, w10, w11, ne
    str w10, [x1, #AI_LKIND]
    b _ai_look
1:  ret

; bite(EN*, who): FoxMeleeAttackGoal: hurts, and is heard either way
Lfox_bite:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl Lhurt
    FSAY x19, Ls_bite
    mov w0, #1
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; hurt(EN*, who): doHurtTarget with its attack damage
Lhurt:
    LROW x9, x0
    ldr s0, [x9, #LS_ATTACK]
    b _land_bite

; ---------------------------------------------------------------- goals
.macro FWRAP sym, flags
    LWRAP \sym, \flags
.endm
    FWRAP _gl_fox_float, GF_JUMP | GF_EVERY
    FWRAP _gl_fox_panic, GF_MOVE
    FWRAP _gl_fox_breed, GF_MOVE | GF_LOOK
    FWRAP _gl_fox_melee, GF_MOVE | GF_LOOK | GF_EVERY
    FWRAP _gl_fox_follow, 0
    FWRAP _gl_fox_look, GF_LOOK

; FaceplantGoal. State: i32 countdown
GOALDEF _gl_fox_face, GF_MOVE | GF_LOOK | GF_JUMP, Lface_use, Lface_cont, Lface_start, Lface_stop, Lface_tick
Lface_use:
    FTEST FF_FACE, ne
Lface_cont:
    ldr w11, [x2]
    ldr w9, [x0, #LD_FLAGS]
    MOV32 w10, FF_FACE
    tst w9, w10
    ccmp w11, #0, #4, ne
    cset w0, gt
    ret
Lface_start:
    mov w9, #20
    str w9, [x2]
    ret
Lface_stop:
    FCLEAR x0, FF_FACE
    ret
Lface_tick:
    ldr w9, [x2]
    sub w9, w9, #1
    str w9, [x2]
    ret

; StalkPreyGoal
GOALDEF _gl_fox_stalk, GF_MOVE | GF_LOOK, Lstalk_use, 0, Lstalk_start, Lstalk_stop, Lstalk_tick
Lstalk_use:
    LBEGIN TI_SIZE
    ldr w9, [x19, #LD_FLAGS]
    MOV32 w10, (FF_SLEEP | FF_CROUCH | FF_INTEREST)
    tst w9, w10
    b.ne 8f
    ldr w9, [x20, #AI_FLAGS]
    tst w9, #AIF_JUMPING
    b.ne 8f
    ldr x9, [x19, #EN_TARGET]
    cbz x9, 8f
    mov x1, sp
    bl Ltgt
    cmp x0, #1
    b.ls 8f
    ldr w10, [x0, #EN_TYPE]
    ADR x9, Ltl_land
    ldp w11, w12, [x9]
    ldr w13, [x9, #8]
    cbz w11, 8f
    cmp w10, w12
    ccmp w10, w13, #4, ne
    b.ne 8f
    mov x1, sp
    bl Ldist2
    LFD d1, 0x4042000000000000          ; 36
    fcmp d0, d1
    cset w0, gt
    b 9f
8:  mov w0, #0
9:  LEAVE
Lstalk_start:
    FCLEAR x0, (FF_SIT | FF_FACE)
    ret
Lstalk_stop:
    LBEGIN TI_SIZE
    mov x1, sp
    bl Ltgt
    cbz x0, 1f
    mov x1, sp
    bl Lpathclear
    cbz w0, 1f
    FSET x19, (FF_CROUCH | FF_INTEREST)
    mov x0, x19
    bl _nav_stop
    mov x1, sp
    bl Llookat
    b 9f
1:  FCLEAR x19, (FF_CROUCH | FF_INTEREST)
9:  LEAVE
Lstalk_tick:
    LBEGIN TI_SIZE
    mov x1, sp
    bl Ltgt
    cbz x0, 9f
    mov x23, x0
    mov x1, sp
    bl Llookat
    mov x1, sp
    bl Ldist2
    LFD d1, 0x4042000000000000
    fcmp d0, d1
    b.hi 1f
    FSET x19, (FF_CROUCH | FF_INTEREST)
    mov x0, x19
    bl _nav_stop
    b 9f
1:  mov x0, x19
    mov x1, x23
    mov w2, #0
    fmov d0, #1.5
    bl _nav_move_who
9:  LEAVE

; FoxPounceGoal
GOALDEF _gl_fox_pounce, GF_MOVE | GF_JUMP | GF_NOINT, Lpounce_use, Lpounce_cont, Lpounce_start, Lpounce_stop, Lpounce_tick
Lpounce_use:
    LBEGIN TI_SIZE
    ldr s0, [x19, #LD_D5]
    fmov s1, #5.0
    fcmp s0, s1
    b.ne 8f
    mov x1, sp
    bl Ltgt
    cbz x0, 8f
    mov x1, sp
    bl Lpathclear
    cbnz w0, 9f
    FCLEAR x19, (FF_CROUCH | FF_INTEREST)
8:  mov w0, #0
9:  LEAVE
Lpounce_cont:
    LBEGIN TI_SIZE
    mov x1, sp
    bl Ltgt
    cbz x0, 8f
    ldr w9, [x19, #LD_FLAGS]
    MOV32 w10, FF_FACE
    tst w9, w10
    b.ne 8f
    ldr d0, [x19, #EN_VEL+8]
    fmul d0, d0, d0
    LFS s1, 0x3d4ccccd                  ; 0.05f
    fcvt d1, s1
    fcmp d0, d1
    b.ge 7f
    ldr s0, [x19, #EN_PITCH]
    fabs s0, s0
    fmov s1, #15.0
    fcmp s0, s1
    b.ge 7f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.ne 8f
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE
; poke(x19, x1 TI*): looks at it at the pounce's speed
Lpoke:
    mov x0, x19
    ldr d0, [x1, #TI_POS]
    ldr d1, [x1, #TI_EYEY]
    ldr d2, [x1, #TI_POS+16]
    fmov s4, #30.0
    fadd s3, s4, s4
    b _ai_look_speed
Lpounce_start:
    LBEGIN TI_SIZE
    ldr w9, [x20, #AI_FLAGS]
    orr w9, w9, #AIF_JUMPING
    str w9, [x20, #AI_FLAGS]
    FCLEAR x19, FF_INTEREST
    FSET x19, FF_POUNCE
    mov x1, sp
    bl Ltgt
    cbz x0, 1f
    mov x1, sp
    bl Lpoke
    ldp d0, d1, [sp, #TI_POS]
    ldr d2, [sp, #TI_POS+16]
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
    movi d6, #0
    LFS s7, 0x3727c5ac                  ; Vec3.normalize: 1.0e-5f
    fcvt d7, s7
    fdiv d0, d0, d3
    fdiv d2, d2, d3
    fcmp d3, d7
    fcsel d0, d6, d0, mi
    fcsel d2, d6, d2, mi
    LFD d3, 0x3fe999999999999a          ; 0.8
    LFD d4, 0x3feccccccccccccd          ; 0.9
    fmul d0, d0, d3
    fmul d2, d2, d3
    ldp d5, d6, [x19, #EN_VEL]
    ldr d7, [x19, #EN_VEL+16]
    fadd d5, d5, d0
    fadd d6, d6, d4
    fadd d7, d7, d2
    stp d5, d6, [x19, #EN_VEL]
    str d7, [x19, #EN_VEL+16]
1:  mov x0, x19
    bl _nav_stop
    LEAVE
Lpounce_stop:
    FCLEAR x0, (FF_CROUCH | FF_INTEREST | FF_POUNCE)
    str wzr, [x0, #LD_D5]
    ret
Lpounce_tick:
    LBEGIN TI_SIZE
    mov x1, sp
    bl Ltgt
    mov x23, x0
    cbz x23, 1f
    mov x1, sp
    bl Lpoke
1:  ldr w9, [x19, #LD_FLAGS]
    MOV32 w10, FF_FACE
    tst w9, w10
    b.ne 4f
    ldr d8, [x19, #EN_VEL+8]
    ldr s9, [x19, #EN_PITCH]
    fmul d0, d8, d8
    LFS s1, 0x3cf5c28f                  ; 0.03f
    fcvt d1, s1
    fcmp d0, d1
    b.ge 2f
    fcmp s9, #0.0
    b.eq 2f
    LFS s1, 0x3e4ccccd                  ; 0.2f: levels out
    fneg s2, s9
    fmul s1, s1, s2
    fadd s9, s9, s1
    str s9, [x19, #EN_PITCH]
    b 4f
2:  ldr d0, [x19, #EN_VEL]
    ldr d1, [x19, #EN_VEL+16]
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fsqrt d0, d0
    fmov d2, #1.0                       ; on the way up it points higher
    ldr w9, [x20, #AI_FLAGS]
    tst w9, #AIF_JUMPING
    b.eq 3f
    fcmp d8, #0.0
    b.le 3f
    fmov d2, #6.5
3:  fmul d8, d8, d2
    fmul d1, d0, d0
    fmul d2, d8, d8
    fadd d1, d1, d2
    fsqrt d1, d1
    LFS s2, 0x3727c5ac
    fcvt d2, s2
    fcmp d1, d2
    b.le 4f
    fdiv d0, d0, d1
    bl _acos
    LFS s1, 0x42652ee0                  ; RAD_TO_DEG, as a float division gives it
    fcvt d1, s1
    fmov d2, #-1.0
    fmov d3, #1.0
    movi d4, #0
    fcmp d8, #0.0                       ; signum(-y)
    fcsel d2, d2, d3, gt
    fcsel d2, d4, d2, eq
    fmul d0, d2, d0
    fmul d0, d0, d1
    fcvt s0, d0
    LFS s1, 0x42b40000                  ; 90, which % 360 leaves alone
    fneg s2, s1
    fminnm s0, s0, s1
    fmaxnm s0, s0, s2
    str s0, [x19, #EN_PITCH]
4:  cbz x23, 5f
    mov x1, sp
    bl Ldist2
    fmov d1, #4.0
    fcmp d0, d1
    b.hi 5f
    mov x0, x19
    mov x1, x23
    bl Lhurt
    b 9f
5:  ldr s0, [x19, #EN_PITCH]
    fcmp s0, #0.0
    b.le 9f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.eq 9f
    ldr d0, [x19, #EN_VEL+8]
    fcvt s0, d0
    fcmp s0, #0.0
    b.eq 9f
    mov x0, x19
    bl _land_feet
    bl _land_block
    LDG w9, Lsnowblock
    cmp w1, w9
    b.ne 9f
    LFS s0, 0x42700000                  ; 60
    str s0, [x19, #EN_PITCH]
    mov x0, x19
    mov x1, #0
    bl _ai_set_target
    FCLEAR x19, FF_DEFEND
    FSET x19, FF_FACE
9:  LEAVE

; SeekShelterGoal. State: f64[3] where to
GOALDEF _gl_fox_shelter, GF_MOVE, Lshel_use, Lshel_cont, Lshel_start, 0, 0
Lshel_use:
    LBEGIN
    ldr w9, [x19, #LD_FLAGS]
    MOV32 w10, FF_SLEEP
    tst w9, w10
    b.ne 8f
    ldr x9, [x19, #EN_TARGET]
    cbnz x9, 8f
    mov x0, x19
    bl _land_feet
    stp w1, w2, [x21, #24]
    str w3, [x21, #32]
    ldr x0, [x19, #EN_LEVEL]
    bl _ai_sky
    mov w23, w0
    mov x0, x19
    bl _land_thunder
    tst w0, w23
    b.ne 2f
    ldr w9, [x20, #FU_SHELTER]
    cmp w9, #0
    b.le 1f
    sub w9, w9, #1
    str w9, [x20, #FU_SHELTER]
    b 8f
1:  mov w9, #100
    str w9, [x20, #FU_SHELTER]
    ADR x9, _ai_world
    ldr w9, [x9, #AW_FLAGS]
    tst w9, #AWF_BRIGHT
    b.eq 8f
    cbz w23, 8f
2:  mov w24, #10                        ; getHidePos
3:  add x0, x19, #EN_RNG
    mov w1, #20
    bl _lr_bound
    ldr w25, [x21, #24]
    add w25, w25, w0
    sub w25, w25, #10
    add x0, x19, #EN_RNG
    mov w1, #6
    bl _lr_bound
    ldr w26, [x21, #28]
    add w26, w26, w0
    sub w26, w26, #3
    add x0, x19, #EN_RNG
    mov w1, #20
    bl _lr_bound
    ldr w27, [x21, #32]
    add w27, w27, w0
    sub w27, w27, #10
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w25
    mov w2, w26
    mov w3, w27
    bl _ai_sky
    cbnz w0, 4f
    mov x0, x19
    mov w1, w25
    mov w2, w26
    mov w3, w27
    bl _ai_walk_value
    fcmp s0, #0.0
    b.mi 5f
4:  subs w24, w24, #1
    b.ne 3b
    b 8f
5:  scvtf d0, w25
    scvtf d1, w26
    scvtf d2, w27
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    stp d0, d1, [x21]
    str d2, [x21, #16]
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE
Lshel_cont:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _nav_done
    eor w0, w0, #1
    ldp x29, x30, [sp], #16
    ret
Lshel_start:
    FCLEAR x0, FF_ALL
    ldp d0, d1, [x2]
    ldr d2, [x2, #16]
    fmov d3, #1.25
    b _nav_move_to

; SleepGoal
GOALDEF _gl_fox_sleep, GF_MOVE | GF_LOOK | GF_JUMP, Lsleep_use, Lsleep_cont, Lsleep_start, Lsleep_stop, 0
Lsleep_use:
    LBEGIN
    ldp s0, s1, [x19, #EN_MOVE]
    ldr s2, [x19, #EN_MOVE+8]
    fcmp s0, #0.0
    b.ne 8f
    fcmp s1, #0.0
    b.ne 8f
    fcmp s2, #0.0
    b.ne 8f
    mov x0, x19
    mov x1, x20
    bl Lsleep_cont
    cbnz w0, 9f
    ldr w9, [x19, #LD_FLAGS]
    MOV32 w10, FF_SLEEP
    tst w9, w10
    cset w0, ne
    b 9f
8:  mov w0, #0
9:  LEAVE
Lsleep_cont:                            ; canSleep
    LBEGIN
    ldr w9, [x20, #FU_SLEEP]
    cmp w9, #0
    b.le 1f
    sub w9, w9, #1
    str w9, [x20, #FU_SLEEP]
    b 8f
1:  ADR x9, _ai_world
    ldr w9, [x9, #AW_FLAGS]
    tst w9, #AWF_BRIGHT
    b.eq 8f
    mov x0, x19                         ; hasShelter
    bl _land_feet
    mov w23, w1
    mov w24, w2
    mov w25, w3
    ldr s0, [x19, #EN_HEIGHT]
    fcvt d0, s0
    ldr d1, [x19, #EN_POS+8]
    fadd d0, d0, d1
    fcvtms w26, d0
    ldr x0, [x19, #EN_LEVEL]
    mov w2, w26
    bl _ai_sky
    cbnz w0, 8f
    mov x0, x19
    mov w1, w23
    mov w2, w26
    mov w3, w25
    bl _ai_walk_value
    fcmp s0, #0.0
    b.mi 8f
    mov x0, x19
    bl Lalertable
    cbnz w0, 8f
    mov x0, x19
    mov w1, w23
    mov w2, w24
    mov w3, w25
    bl _land_block
    LDG w9, Lpowder
    cmp w1, w9
    cset w0, ne
    b 9f
8:  mov w0, #0
9:  LEAVE
Lsleep_start:
    LBEGIN
    FCLEAR x19, (FF_SIT | FF_CROUCH | FF_INTEREST)
    FSET x19, FF_SLEEP
    ldr w9, [x20, #AI_FLAGS]
    and w9, w9, #~AIF_JUMPING
    str w9, [x20, #AI_FLAGS]
    bl _nav_stop
    mov x0, x19
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    movi d3, #0
    bl _ai_want
    LEAVE
Lsleep_stop:
    LBEGIN
    add x0, x19, #EN_RNG
    mov w1, #70
    bl _lr_bound
    str w0, [x20, #FU_SLEEP]
    FCLEAR x19, FF_ALL
    LEAVE

; FoxStrollThroughVillageGoal. The level knows no villages: only the draw it makes first is left of it
GOALDEF _gl_fox_village, GF_MOVE, Lvill_use, 0, 0, 0, 0
Lvill_use:
    ADR x9, _ai_world
    ldr w9, [x9, #AW_FLAGS]
    tst w9, #AWF_BRIGHT
    b.ne 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x0, #EN_RNG
    mov w1, #100
    bl _lr_bound
    ldp x29, x30, [sp], #16
1:  mov w0, #0
    ret

; FoxEatBerriesGoal around _gl_walk_block, whose parameters and state it has
GOALDEF _gl_fox_berries, GF_MOVE | GF_JUMP | GF_EVERY, Lberry_use, Lberry_cont, Lberry_start, 0, Lberry_tick
.macro WALKBLOCK off
    ADR x9, _gl_walk_block
    ldr x9, [x9, #\off]
    br x9
.endm
Lberry_use:
    WALKBLOCK GL_USE
Lberry_cont:
    WALKBLOCK GL_CONT
Lberry_start:
    str wzr, [x1, #FU_WAITED]
    FCLEAR x0, FF_SIT
    WALKBLOCK GL_START
Lberry_tick:
    LBEGIN
    ldr w9, [x21, #MB_REACHED]
    cbz w9, 2f
    ldr w9, [x20, #FU_WAITED]
    cmp w9, #40
    b.ge 1f
    add w9, w9, #1
    str w9, [x20, #FU_WAITED]
    b 3f
1:  ADR x9, _ai_world
    ldr w9, [x9, #AW_FLAGS]
    tst w9, #AWF_GRIEF
    b.eq 3f
    bl Lpick
    b 3f
2:  add x0, x19, #EN_RNG
    bl _lr_float
    LFS s1, 0x3d4ccccd                  ; 0.05f
    fcmp s0, s1
    b.pl 3f
    FSAY x19, Ls_sniff
3:  mov x0, x19
    mov x1, x20
    mov x2, x21
    mov x3, x22
    ADR x9, _gl_walk_block
    ldr x9, [x9, #GL_TICK]
    blr x9
    LEAVE
; ripe(EN*, x, y, z) -> w0: a berry bush of age 2 or 3, or glow berries
Lripe:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _land_block
    LDG w9, Lbush
    LDG w10, Lvines
    LDG w11, Lvineplant
    cmp w1, w9
    b.eq 1f
    cmp w1, w10
    ccmp w1, w11, #4, ne
    b.ne 8f
    CSTR x1, "berries"
    bl _st_get_str
    cbz x0, 8f
    ldrb w9, [x0]
    cmp w9, #'t'
    cset w0, eq
    b 9f
1:  CSTR x1, "age"
    bl _st_get_str
    cbz x0, 8f
    ldrb w9, [x0]
    cmp w9, #'2'
    cset w0, hs
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #16
    ret
; pick(x19, x21 state): the fruit of the block it stands at
Lpick:
    ENTER
    ldp w23, w24, [x21, #MB_POS]
    ldr w25, [x21, #MB_POS+8]
    scvtf d8, w23
    scvtf d9, w24
    scvtf d10, w25
    fmov d0, #0.5
    fadd d8, d8, d0
    fadd d9, d9, d0
    fadd d10, d10, d0
    mov x0, x19
    mov w1, w23
    mov w2, w24
    mov w3, w25
    bl _land_block
    mov w26, w0
    LDG w9, Lbush
    cmp w1, w9
    b.ne 3f
    CSTR x1, "age"
    bl _st_get_str
    mov w27, #0
    cbz x0, 1f
    ldrb w9, [x0]
    cmp w9, #'3'
    cset w27, eq
1:  add x0, x19, #EN_RNG
    mov w1, #2
    bl _lr_bound
    add w27, w27, w0
    add w27, w27, #1
    ldr w9, [x19, #EN_EQUIP + SK_ITEM]
    cbnz w9, 2f
    add x0, x19, #EN_EQUIP              ; one into its mouth
    LDG w1, Lsweet
    mov w2, #1
    bl _item_set
    sub w27, w27, #1
2:  LDG w1, Lsweet
    bl Ldropberries
    mov w0, w26
    CSTR x1, "age"
    CSTR x2, "1"
    bl _st_with
    bl Lputstate
    LDG w1, Ls_pick
    fmov s4, #1.0
    b 4f
3:  LDG w1, Lglow
    mov w27, #1
    bl Ldropberries
    mov w0, w26
    CSTR x1, "berries"
    CSTR x2, "false"
    bl _st_with
    bl Lputstate
    add x0, x19, #EN_RNG
    bl _lr_float
    LFS s1, 0x3ecccccd                  ; 0.4f
    fmul s0, s0, s1
    LFS s1, 0x3f4ccccd                  ; 0.8f
    fadd s4, s0, s1
    LDG w1, Ls_vine
4:  tbnz w1, #31, 9f
    ldr w9, [x19, #E_PF]
    tst w9, #PF_SILENT
    b.ne 9f
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    fmov s3, #1.0
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_sound
9:  LEAVE
; within pick: w27 of item w1 at the block's middle; the state w0 there
Ldropberries:
    cmp w27, #0
    b.le 1f
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp xzr, xzr, [sp, #16]             ; _item_set releases what was there
    stp xzr, xzr, [sp, #32]
    add x0, sp, #16
    mov w2, w27
    bl _item_set
    ldr x0, [x19, #EN_LEVEL]
    add x1, sp, #16
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _ent_drop
    ldp x29, x30, [sp], #48
1:  ret
Lputstate:
    mov w4, w0
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w23
    mov w2, w24
    mov w3, w25
    mov w5, #UPD_ALL
    b _lvl_set

; FoxSearchForItemsGoal
GOALDEF _gl_fox_items, GF_MOVE, Litem_use, 0, Litem_go, 0, Litem_go
Litem_use:
    LBEGIN
    ldr w9, [x19, #EN_EQUIP + SK_ITEM]
    cbnz w9, 8f
    ldr x9, [x19, #EN_TARGET]
    cbnz x9, 8f
    add x0, x20, #AI_HURTBY
    bl _ai_who
    cbnz x0, 8f
    mov x0, x19
    bl Lcanmove
    cbz w0, 9f
    add x0, x19, #EN_RNG
    mov w1, #5
    bl _lr_bound
    cbnz w0, 8f
    bl Lnearitem
    cmp x0, #0
    cset w0, ne
    b 9f
8:  mov w0, #0
9:  LEAVE
Litem_go:
    LBEGIN
    ldr w9, [x19, #EN_EQUIP + SK_ITEM]
    cbnz w9, 9f
    bl Lnearitem
    cbz x0, 9f
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    mov x1, x0
    mov x0, x19
    mov w2, #0
    LFD d0, 0x3ff3333340000000          ; 1.2f
    bl _nav_move_who
9:  LEAVE
; nearitem(x19) -> EN* or 0: the first item lying within 8 blocks
Lnearitem:
    mov x0, x19
    ADR x1, Lloose
    fmov d0, #8.0
    fmov d1, #8.0
    b _land_any
Lloose:
    ldr w9, [x1, #EN_TYPE]
    LDG w10, Litemtype
    ldr w11, [x1, #EN_PICKUP]
    cmp w9, w10
    ccmp w11, #0, #0, eq
    cset w0, eq
    ret

; PerchAndSearchGoal. State: f64[2] where it looks, i32 time, i32 looks left
GOALDEF _gl_fox_perch, GF_MOVE | GF_LOOK, Lperch_use, Lperch_cont, Lperch_start, Lperch_stop, Lperch_tick
Lperch_use:
    LBEGIN
    add x0, x20, #AI_HURTBY
    bl _ai_who
    cbnz x0, 8f
    add x0, x19, #EN_RNG
    bl _lr_float
    LFS s1, 0x3ca3d70a                  ; 0.02f
    fcmp s0, s1
    b.pl 8f
    ldr w9, [x19, #LD_FLAGS]
    MOV32 w10, (FF_SLEEP | FF_POUNCE | FF_CROUCH)
    tst w9, w10
    b.ne 8f
    ldr x9, [x19, #EN_TARGET]
    cbnz x9, 8f
    mov x0, x19
    bl _nav_done
    cbz w0, 9f
    mov x0, x19
    bl Lalertable
    eor w0, w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE
Lperch_cont:
    ldr w9, [x2, #20]
    cmp w9, #0
    cset w0, gt
    ret
Lperch_start:
    LBEGIN
    bl Lresetlook
    add x0, x19, #EN_RNG
    mov w1, #3
    bl _lr_bound
    add w0, w0, #2
    str w0, [x21, #20]
    FSET x19, FF_SIT
    mov x0, x19
    bl _nav_stop
    LEAVE
Lperch_stop:
    FCLEAR x0, FF_SIT
    ret
Lperch_tick:
    LBEGIN
    ldr w9, [x21, #16]
    sub w9, w9, #1
    str w9, [x21, #16]
    cmp w9, #0
    b.gt 1f
    ldr w9, [x21, #20]
    sub w9, w9, #1
    str w9, [x21, #20]
    bl Lresetlook
1:  mov x0, x19
    bl _ent_eye_y
    fmov d1, d0
    ldp d3, d4, [x21]
    ldr d0, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fadd d0, d0, d3
    fadd d2, d2, d4
    mov x0, x19
    LFS s3, 0x42960000                  ; getMaxHeadYRot, getMaxHeadXRot
    LFS s4, 0x42200000
    bl _ai_look_speed
    LEAVE
; resetlook(x19, x21)
Lresetlook:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    add x0, x19, #EN_RNG
    bl _lr_double
    LFD d1, 0x401921fb54442d18          ; 2 pi
    fmul d0, d0, d1
    str d0, [sp, #16]
    bl _cos
    str d0, [x21]
    ldr d0, [sp, #16]
    bl _sin
    str d0, [x21, #8]
    add x0, x19, #EN_RNG
    mov w1, #20
    bl _lr_bound
    add w0, w0, #81                     ; reducedTickDelay(80 + n)
    lsr w0, w0, #1
    str w0, [x21, #16]
    ldp x29, x30, [sp], #32
    ret

; DefendTrustedTargetGoal: whoever hurt a player it trusts. State: WH who and i32 as _gl_nearest has them, then
; i64 the hurt it has answered and i64 the one it answers now
GOALDEF _gl_fox_defend, GF_TARGET, Ldef_use, Ldef_cont, Ldef_start, Ldef_stop, 0
.section __DATA,__const
.p2align 3
Lp_defend: .space 64
.text
Ldef_use:
    LBEGIN
    add x0, x19, #EN_RNG
    mov w1, #5
    bl _lr_bound
    cbnz w0, 8f
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    tst w10, #TIF_PRESENT
    b.eq 8f
    ldr x10, [x9, #PV_LEVEL]
    ldr x11, [x19, #EN_LEVEL]
    cmp x10, x11
    b.ne 8f
    mov x0, x19
    ADR x1, _passive_player_uuid
    bl Ltrusts
    cbz w0, 9f
    ADR x23, _passive_owner
    add x0, x23, #OW_BY
    bl _ai_who
    mov x24, x0
    cmp x0, #1                          ; the player is trusted themself
    b.ls 8f
    ldr x25, [x23, #OW_BYT]
    ldr x9, [x21, #24]
    cmp x9, x25
    b.eq 8f
    mov x0, x19
    mov x1, x24
    ldr d0, [x20, #AI_FOLLOW]
    bl _ai_can_target
    cbz w0, 9f
    str x25, [x21, #32]
    mov x0, x21
    mov x1, x24
    bl _ai_remember
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE
Ldef_cont:
    ADR x3, Lp_defend
    ADR x9, _gl_nearest
    ldr x9, [x9, #GL_CONT]
    br x9
Ldef_start:
    LBEGIN
    ADR x9, _gl_nearest
    ldr x9, [x9, #GL_START]
    ADR x3, Lp_defend
    blr x9
    ldr x9, [x21, #32]
    str x9, [x21, #24]
    FSAY x19, Ls_aggro
    FCLEAR x19, FF_SLEEP
    FSET x19, FF_DEFEND
    LEAVE
Ldef_stop:
    FCLEAR x0, FF_DEFEND
    mov x1, #0
    b _ai_set_target

; ---------------------------------------------------------------- its life
; new(EN*)
Lfox_new:
    ENTER
    mov x19, x0
    bl Lids
    LAI x20, x19
    add x0, x19, #EN_RNG
    mov w1, #70
    bl _lr_bound
    mov w1, #50
    LSTP w0, w1, x20, FU_SLEEP
    FSET x19, LDF_PICKUP
    LEAVE

; food(w0 item) -> x0 its FD row when it is food, or 0
Lfood:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    cbz w0, 8f
    bl _item_rec
    cbz x0, 9f
    ldrh w9, [x0, #IT_FOOD]
    cbz w9, 8f
    str x9, [sp, #16]
    mov w0, #SEC_FOODS
    mov x1, #0
    bl _pack_sec
    ldr x9, [sp, #16]
    add x0, x0, x9, lsl #5
    ldrb w9, [x0, #26]                  ; FDX_FOOD of vitals.s
    cmp w9, #0
    csel x0, x0, xzr, ne
    b 9f
8:  mov x0, #0
9:  ldp x29, x30, [sp], #32
    ret

; pre(EN*): Fox.aiStep up to its super
Lfox_pre:
    ENTER (TI_SIZE + 15) & ~15
    mov x19, x0
    ldr x20, [x19, #EN_AI]
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 9f
    LDW w22, x19, LX_EATEN
    add w22, w22, #1
    STW w22, x19, LX_EATEN
    ldr x9, [x19, #EN_TARGET]
    cbz x9, 1f
    mov x1, sp
    bl Ltgt
    cbnz x0, 3f
    b 2f
1:  FCLEAR x19, FF_DEFEND
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.eq 2f
    cmp w22, #560
    b.le 2f
    ldr w9, [x19, #LD_FLAGS]
    MOV32 w10, FF_SLEEP
    tst w9, w10
    b.ne 2f
    ldr w0, [x19, #EN_EQUIP + SK_ITEM]
    bl Lfood
    cbz x0, 2f
    mov x21, x0
    cmp w22, #600
    b.gt 15f
    add x0, x19, #EN_RNG
    bl _lr_float
    LFS s1, 0x3dcccccd                  ; 0.1f
    fcmp s0, s1
    b.pl 2f
    FSAY x19, Ls_eat
    mov x0, x19
    mov w1, #45                         ; crumbs
    bl _land_event
    b 2f
15: bl Lswallow
2:  FCLEAR x19, (FF_CROUCH | FF_INTEREST)
3:  ldr w9, [x19, #LD_FLAGS]
    MOV32 w10, FF_SLEEP
    tst w9, w10
    b.eq 9f
    str wzr, [x19, #EN_MOVE]
    str wzr, [x19, #EN_MOVE+8]
    ldr w9, [x20, #AI_FLAGS]
    and w9, w9, #~AIF_JUMPING
    str w9, [x20, #AI_FLAGS]
9:  mov x0, x19
    bl _ai_step
    LEAVE

; triangle(x19, s0 spread) -> s0: 1 + spread * (f - f)
Ltriangle:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str s0, [sp, #16]
    add x0, x19, #EN_RNG
    bl _lr_float
    str s0, [sp, #20]
    add x0, x19, #EN_RNG
    bl _lr_float
    ldp s1, s2, [sp, #16]
    fsub s0, s2, s0
    fmul s0, s1, s0
    fmov s1, #1.0
    fadd s0, s0, s1
    ldp x29, x30, [sp], #32
    ret
; swallow(x19, x21 FD*): ItemStack.finishUsingItem for the item in its mouth
Lswallow:
    ENTER
    mov w20, #64                        ; 16 crumbs a server does not show, four draws each
1:  add x0, x19, #EN_RNG
    bl _lr_float
    subs w20, w20, #1
    b.ne 1b
    ldr w22, [x21, #20]                 ; FDX_SOUND
    cbz w22, 3f
    sub w22, w22, #1
    ldrb w9, [x21, #24]
    cmp w9, #2                          ; it drinks
    b.eq 2f
    add x0, x19, #EN_RNG
    bl _lr_bool
    fmov s8, #1.0
    fmov s0, #0.5
    cmp w0, #0
    fcsel s8, s0, s8, ne
    LFS s0, 0x3e4ccccd                  ; 0.2f
    bl Ltriangle
    b 25f
2:  add x0, x19, #EN_RNG
    bl _lr_float
    LFS s1, 0x3f666666                  ; 0.9f
    fmov s2, #1.0
    fsub s2, s2, s1
    fmul s0, s0, s2
    fadd s0, s0, s1
    fmov s8, #0.5
25: fmov s1, s0
    fmov s0, s8
    mov x0, x19
    mov w1, w22
    bl _land_play
    LFS s0, 0x3ecccccd                  ; 0.4f: FoodProperties.onConsume
    bl Ltriangle
    fmov s1, s0
    fmov s0, #1.0
    mov x0, x19
    mov w1, w22
    bl _land_play
3:  ldr w20, [x21, #FD_EFFECTS]
    cbz w20, 7f
    mov w0, #SEC_RECDATA
    mov x1, #0
    bl _pack_sec
    add x20, x0, w20, uxtw #2
    ldr w22, [x20], #4                  ; n * {kind, words, payload}
4:  cbz w22, 7f
    sub w22, w22, #1
    ldp w23, w24, [x20], #8
    mov x25, x20
    add x20, x20, w24, uxtw #2
    cmp w23, #1                         ; effects with a chance. The others: docs/PARITY-animal_land.md
    b.eq 5f
    cmp w23, #2
    b.ne 4b
    ldr w26, [x25], #4                  ; takes effects away
45: cbz w26, 4b
    sub w26, w26, #1
    mov x0, x19
    ldr w1, [x25], #4
    bl _ent_remove_effect
    b 45b
5:  add x0, x19, #EN_RNG
    bl _lr_float
    ldr s1, [x25], #4
    fcmp s0, s1
    b.pl 4b
    ldr w26, [x25], #4
6:  cbz w26, 4b
    sub w26, w26, #1
    mov x0, x19
    ldp w1, w3, [x25], #8               ; effect, duration
    ldp w2, w4, [x25], #8               ; amplifier, flags
    bl _ent_add_effect
    b 6b
7:  ldr w9, [x19, #EN_EQUIP + SK_COUNT]
    cmp w9, #1
    b.le 8f
    sub w9, w9, #1
    str w9, [x19, #EN_EQUIP + SK_COUNT]
    b 9f
8:  add x0, x19, #EN_EQUIP
    bl _item_clear
    ldr w1, [x21, #28]                  ; FDX_REMAIN
    cbz w1, 9f
    add x0, x19, #EN_EQUIP
    mov w2, #1
    bl _item_set
9:  STW wzr, x19, LX_EATEN
    LEAVE

; step(EN*): Fox.aiStep after its super, Fox.tick, and what it picks up
Lfox_step:
    ENTER
    mov x19, x0
    ldr x20, [x19, #EN_AI]
    ldr w21, [x19, #EN_FLAGS]
    cbz x20, 5f
    tbz w21, #0, 5f
    tst w21, #EF2_INWATER
    b.ne 1f
    ldr x9, [x19, #EN_TARGET]
    cbnz x9, 1f
    bl _land_thunder
    cbz w0, 2f
1:  FCLEAR x19, FF_SLEEP
2:  ldr w9, [x19, #LD_FLAGS]
    MOV32 w10, FF_SLEEP
    and w10, w9, w10
    and w11, w21, #EF2_INWATER
    orr w10, w10, w11
    cbz w10, 3f
    FCLEAR x19, FF_SIT
3:  mov x0, x19
    bl Lnotdefending
    cbnz w0, 4f
    add x0, x19, #EN_RNG
    bl _lr_float
    LFS s1, 0x3d4ccccd                  ; 0.05f
    fcmp s0, s1
    b.pl 4f
    FSAY x19, Ls_aggro
4:  ldr w9, [x19, #LD_FLAGS]
    MOV32 w10, FF_FACE
    tst w9, w10
    b.eq 45f
    add x0, x19, #EN_RNG
    bl _lr_float
    LFS s1, 0x3e4ccccd                  ; 0.2f
    fcmp s0, s1
    b.pl 45f
    mov x0, x19
    bl _land_feet
    bl _land_block
    mov w5, w0
    mov x0, x19
    bl _land_feet
    mov w4, w3
    mov w3, w2
    mov w2, w1
    ldr x0, [x19, #EN_LEVEL]
    mov w1, #2001
    bl _lvl_event
45: bl Lloot
5:  ldr w9, [x19, #LD_FLAGS]            ; the part a client does too
    movi d1, #0
    fmov s2, #1.0
    MOV32 w10, FF_INTEREST
    tst w9, w10
    fcsel s1, s2, s1, ne
    LLDP s0, s3, x19, LD_D4
    LFS s4, 0x3eb0ef3b                  ; 0.11 pi: entmodel.s wants the angle
    fmul s1, s1, s4
    fsub s1, s1, s0
    LFS s2, 0x3ecccccd                  ; 0.4f
    fmul s1, s1, s2
    fadd s0, s0, s1
    LFS s2, 0x3e4ccccd                  ; 0.2f
    fadd s3, s3, s2
    fmov s2, #5.0
    fminnm s3, s3, s2
    movi d2, #0
    tst w9, #FF_CROUCH
    fcsel s3, s3, s2, ne
    LSTP s0, s3, x19, LD_D4
    ldr w9, [x19, #EN_AGE]
    scvtf s0, w9
    LFS s1, 0x3f2b851f                  ; 0.67f
    fmul s0, s0, s1
    fmov s1, #3.0
    fmul s0, s0, s1
    str s0, [x19, #LD_D6]
    LEAVE

; loot(x19): Mob.aiStep's looting: what lies in its box grown by one sideways
Lloot:
    ldr w9, [x19, #LD_FLAGS]
    tst w9, #LDF_PICKUP
    b.eq 9f
    ADR x9, _ai_world
    ldr w9, [x9, #AW_FLAGS]
    tst w9, #AWF_GRIEF
    b.eq 9f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w0, [x19, #EN_EQUIP + SK_ITEM]
    cbz w0, 1f
    LDW w9, x19, LX_EATEN               ; with food in its mouth, or just taken, it wants nothing
    cmp w9, #0
    b.le 8f
    bl Lfood
    cbnz x0, 8f
1:  mov x0, x19
    ADR x1, Lwants
    fmov d0, #1.0
    movi d1, #0
    bl _land_any
    cbz x0, 8f
    bl Ltake
8:  ldp x29, x30, [sp], #16
9:  ret
; wants(EN*, EN *it): Fox.canHoldItem
Lwants:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr w9, [x1, #EN_STACK + SK_ITEM]
    ldr w10, [x0, #EN_EQUIP + SK_ITEM]
    stp w9, w10, [sp, #16]
    bl Lloose
    cbz w0, 9f
    ldp w0, w10, [sp, #16]
    cbz w10, 8f
    bl Lfood
    cmp x0, #0
    cset w0, ne
    b 9f
8:  mov w0, #1
9:  ldp x29, x30, [sp], #32
    ret
; take(x19, x0 EN *item): Fox.pickUpItem
Ltake:
    ENTER 64
    mov x20, x0
    ldr w9, [x20, #EN_STACK + SK_COUNT]
    cmp w9, #1
    b.le 1f
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x0, sp                          ; the rest stays at its feet
    add x1, x20, #EN_STACK
    bl _item_copy
    ldr w9, [sp, #SK_COUNT]
    sub w9, w9, #1
    str w9, [sp, #SK_COUNT]
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _ent_drop
    mov x0, sp
    bl _item_clear
1:  ldr w9, [x19, #EN_EQUIP + SK_ITEM]
    cbz w9, 3f
    add x0, sp, #32                     ; spat out ahead of it
    ldr s0, [x19, #EN_PPITCH]           ; getViewVector(0): as it looked a tick ago
    ldr s1, [x19, #EN_PHEADYAW]
    bl _land_view
    ldp d3, d4, [sp, #32]
    ldr d4, [sp, #48]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fadd d0, d0, d3
    fmov d5, #1.0
    fadd d1, d1, d5
    fadd d2, d2, d4
    ldr x0, [x19, #EN_LEVEL]
    add x1, x19, #EN_EQUIP
    bl _ent_drop
    cbz x0, 2f
    mov w9, #40
    str w9, [x0, #EN_PICKUP]
    ldr q0, [x19, #EN_UUID]             ; IE_THROWER of itement.s
    str q0, [x0, #EN_EXTRA]
    ldr w9, [x0, #EN_DATA0+4]
    orr w9, w9, #1
    str w9, [x0, #EN_DATA0+4]
2:  FSAY x19, Ls_spit
    add x0, x19, #EN_EQUIP
    bl _item_clear
3:  mov x0, x20
    mov x1, x19
    bl _land_picked
    add x0, x19, #EN_EQUIP
    add x1, x20, #EN_STACK
    bl _item_copy
    mov w9, #1
    str w9, [x19, #EN_EQUIP + SK_COUNT]
    STW wzr, x19, LX_EATEN
    mov x0, x20
    bl _ent_remove
    LEAVE

; ambient(EN*) -> w0 sound. Fox.playAmbientSound asks getAmbientSound for the screech, and when it is none,
; Mob.playAmbientSound asks once more: two draws in the dark
Lfox_ambient:
    ENTER
    mov x19, x0
    LDG w21, Ls_sleep
    ldr w9, [x19, #LD_FLAGS]
    MOV32 w10, FF_SLEEP
    tst w9, w10
    b.ne 9f
    LDG w21, Ls_ambient
    ADR x9, _ai_world
    ldr w9, [x9, #AW_FLAGS]
    tst w9, #AWF_BRIGHT
    b.ne 9f
    mov w22, #2
2:  add x0, x19, #EN_RNG
    bl _lr_float
    LFS s1, 0x3dcccccd                  ; 0.1f
    fcmp s0, s1
    b.pl 8f
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    mov w11, #(TIF_PRESENT | TIF_SPECTATOR)
    and w10, w10, w11
    cmp w10, #TIF_PRESENT
    b.ne 1f
    ldr x10, [x9, #PV_LEVEL]
    ldr x11, [x19, #EN_LEVEL]
    cmp x10, x11
    b.ne 1f
    ldp s6, s7, [x19, #EN_WIDTH]
    fcvt d6, s6
    fcvt d7, s7
    fmov d5, #0.5
    fmul d6, d6, d5
    fmov d5, #16.0
    fadd d6, d6, d5
    fadd d7, d7, d5
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fadd d7, d1, d7                     ; its box grown by 16
    fsub d1, d1, d5
    ldp d16, d17, [x9, #PV_BOX]
    ldp d18, d19, [x9, #PV_BOX+16]
    ldp d20, d21, [x9, #PV_BOX+32]
    fsub d3, d0, d6
    fadd d0, d0, d6
    fsub d4, d2, d6
    fadd d2, d2, d6
    fcmp d16, d0
    b.ge 1f
    fcmp d19, d3
    b.le 1f
    fcmp d17, d7
    b.ge 1f
    fcmp d20, d1
    b.le 1f
    fcmp d18, d2
    b.ge 1f
    fcmp d21, d4
    b.gt 8f
1:  LDG w21, Ls_screech
    cmp w22, #1                         ; the second answer has the common volume
    b.eq 9f
    mov x0, x19                         ; the screech, twice as loud
    bl _ent_voice_pitch
    fmov s1, s0
    fmov s0, #2.0
    mov x0, x19
    LDG w1, Ls_screech
    bl _land_play
    mov w21, #-1
    b 9f
8:  subs w22, w22, #1
    b.ne 2b
9:  mov w0, w21
    LEAVE

Lfox_eat:
    LDG w1, Ls_eat
    fmov s0, #1.0
    fmov s1, #1.0
    b _land_play

; hurtend(EN*, w1, w2, x3): a kit drops what it holds too, though it has no loot
Lfox_hurtend:
    ldr s0, [x0, #EN_HEALTH]
    fcmp s0, #0.0
    b.hi 1f
    b _land_drop_hand
1:  ret
; loot(EN*, LE*, w2): Fox.dropAllDeathLoot: its mouth first
Lfox_loot:
    cbz w2, 1f
    b _land_drop_hand
1:  ret

; ---------------------------------------------------------------- where it comes from
; fin(EN*, LVL*, w2 reason, x3 PG*): the biome or the first of the group decides the coat, the third is a kit
Lfox_fin:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x3
    mov w22, #0
    adrp x9, _passive_biome_fn@PAGE
    ldr x9, [x9, _passive_biome_fn@PAGEOFF]
    cbz x9, 1f
    bl _land_feet
    mov x0, x20
    blr x9
    mov w1, w0
    tbnz w1, #31, 1f
    LDG w0, Lt_snowy
    bl _tag_has
    mov w22, w0
1:  ldr w9, [x21, #PG_KIND]
    cbnz w9, 2f
    mov x0, x21
    mov w1, #0
    movi d0, #0
    bl _land_fin_group
    str w22, [x21, #PG_VAR]
    b 3f
2:  ldr w22, [x21, #PG_VAR]
    ldr w9, [x21, #PG_SIZE]
    cmp w9, #2
    b.lt 3f
    mov x0, x19
    MOV32 w1, -24000
    bl _land_set_age
3:  str w22, [x19, #LD_D0]
    bl Lmouth
    mov x0, x19
    mov x1, x20
    mov x3, x21
    bl _land_fin_age
    LEAVE
; mouth(x19, x20 LVL*): one in five holds something
Lmouth:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x20, #LVL_RNG
    bl _lr_float
    LFS s1, 0x3e4ccccd                  ; 0.2f
    fcmp s0, s1
    b.pl 9f
    add x0, x20, #LVL_RNG
    bl _lr_float
    mov w23, #0                         ; emerald
    LFS s1, 0x3d4ccccd                  ; 0.05f
    fcmp s0, s1
    b.mi 8f
    mov w23, #1                         ; egg
    LFS s1, 0x3e4ccccd                  ; 0.2f
    fcmp s0, s1
    b.mi 8f
    LFS s1, 0x3ecccccd                  ; 0.4f
    fcmp s0, s1
    b.pl 1f
    add x0, x20, #LVL_RNG
    bl _lr_bool
    mov w23, #3                         ; hide, or a foot
    sub w23, w23, w0
    b 8f
1:  mov w23, #4                         ; wheat
    LFS s1, 0x3f19999a                  ; 0.6f
    fcmp s0, s1
    b.mi 8f
    mov w23, #5                         ; leather
    LFS s1, 0x3f4ccccd                  ; 0.8f
    fcmp s0, s1
    b.mi 8f
    mov w23, #6                         ; feather
8:  ADR x9, Lheld
    ldr w1, [x9, w23, uxtw #2]
    tbnz w1, #31, 9f
    add x0, x19, #EN_EQUIP
    mov w2, #1
    bl _item_set
9:  ldp x29, x30, [sp], #16
    ret

; child(EN *child, EN *parent, EN *partner): a coin for the coat; it trusts who fed them
Lfox_child:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    add x0, x20, #EN_RNG
    bl _lr_bool
    cmp w0, #0
    csel x9, x20, x21, ne
    ldr w9, [x9, #LD_D0]
    str w9, [x19, #LD_D0]
    cmp x20, x21
    b.eq 3f
    LLDP x9, x10, x20, LX_CAUSE
    LLDP x11, x12, x21, LX_CAUSE
    orr x13, x9, x10
    cbz x13, 1f
    mov x0, x19
    add x1, x20, #LX_CAUSE
    bl Ltrust
1:  LLDP x9, x10, x20, LX_CAUSE
    LLDP x11, x12, x21, LX_CAUSE
    orr x13, x11, x12
    cbz x13, 9f
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.eq 9f
    mov x0, x19
    add x1, x21, #LX_CAUSE
    bl Ltrust
    b 9f
3:  mov x0, x19                         ; a spawn egg used on its parent
    ADR x1, _passive_player_uuid
    bl Ltrust
9:  LEAVE

; ---------------------------------------------------------------- saving
Lfox_write:
    ENTER
    mov x19, x0
    mov x20, x1
    ldrh w21, [x19, #LX_BITS]
    ubfx w22, w21, #2, #1               ; LXB_U1
    ubfx w9, w21, #8, #1                ; LXB_FOX2
    add w22, w22, w9
    mov x0, x20
    CSTR x1, "Trusted"
    mov w2, #11                         ; int arrays
    mov w9, #0
    cmp w22, #0
    csel w2, w2, w9, ne
    mov w3, w22
    bl _nbtw_list
    tbz w21, #2, 1f
    mov x0, x20
    mov x1, #0
    add x2, x19, #LX_U1
    bl _land_uuid_write
1:  tbz w21, #8, 2f
    mov x0, x20
    mov x1, #0
    add x2, x19, #LX_OWN
    bl _land_uuid_write
2:  ldr w23, [x19, #LD_FLAGS]
    ubfx w2, w23, #14, #1
    LNUM _nbtw_byte, "Sleeping"
    ldr w9, [x19, #LD_D0]
    ADR x10, Lnames
    cmp w9, #1
    cset w9, hs
    ldr x2, [x10, w9, uxtw #3]
    LNUM _nbtw_string, "Type"
    ubfx w2, w23, #7, #1
    LNUM _nbtw_byte, "Sitting"
    ubfx w2, w23, #13, #1
    LNUM _nbtw_byte, "Crouching"
    LEAVE

Lfox_read:
    ENTER 144                           ; NV, NV of an element, NI
    mov x19, x0
    mov x20, x1
    ldrh w9, [x19, #LX_BITS]
    and w9, w9, #~LXB_U1
    and w9, w9, #~LXB_FOX2
    strh w9, [x19, #LX_BITS]
    mov x0, sp
    mov x1, x20
    CSTR x2, "Trusted"
    bl _nbtr_get
    cmp w0, #9
    b.ne 2f
    add x0, sp, #96
    mov x1, sp
    bl _nbtr_iter
1:  add x0, sp, #96
    add x1, sp, #48
    bl _nbtr_next
    cbz w0, 2f
    cmp w0, #11
    b.ne 1b
    add x1, sp, #48
    add x2, sp, #128
    bl _land_uuid_of
    cbz w0, 1b
    mov x0, x19
    add x1, sp, #128
    bl Ltrust
    b 1b
2:  mov x0, x20
    CSTR x1, "Type"
    ADR x2, Lnames
    bl _land_nbt_name
    cmp w0, #1
    cset w9, eq
    str w9, [x19, #LD_D0]
    mov w22, #0
.macro FBIT key, bit
    mov x0, x20
    CSTR x1, "\key"
    mov w2, #0
    bl _land_nbt_int
    tst w0, #0xff
    cset w0, ne
    bfi w22, w0, #\bit, #1
.endm
    FBIT "Sleeping", 14
    FBIT "Sitting", 7
    FBIT "Crouching", 13
    FCLEAR x19, FF_ALL
    ldr w9, [x19, #LD_FLAGS]
    orr w9, w9, w22
    str w9, [x19, #LD_FLAGS]
    LEAVE
