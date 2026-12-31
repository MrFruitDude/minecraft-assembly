; Tests of src/dragon.s with the real entity.s, aicore.s, projectile.s, explode.s and vitals.s on test/stub_level.s:
;   R=-Wa,-defsym; ASFLAGS="$R,DRG_TEST=1 $R,REAL_ENTITY=1 $R,REAL_AI=1 $R,REAL_VITALS=1 $R,REAL_EXPLODE=1 $R,REAL_ITEM=1 $R,REAL_PROJ=1" \
;   tools/t.sh dragon entity ../test/stub_piston aicore path projectile explode vitals combat item player ray blocks rng nbt \
;     json pack jmath ../test/stub_level ../test/stub_hostile
; The pack is build/pack/26.4.1.pack, made from the player's own install; without it the test skips.
; Expected values: the tests of Horizon's game/mobs/dragon/tests.rs and mobs/dragon_contacts.rs (named where they are
; used), test/dragon_flight.py (a separate translation of the flight), or worked out next to the check.
.include "test.inc"
.include "parity.inc"
.set DRG_DEFS_ONLY, 1
.include "../dragon.s"
.include "../../test/ge_rec.inc"

.data
.p2align 3
.globl _blk_fx, _bx, _boss_hurt_time
_blk_fx: .space 256
_bx:     .space 65536
_boss_hurt_time: .quad -1000
Lpuffs:  .long 0                    ; _pt_add calls
Lnset:   .long 0                    ; _blk_set calls
Lnxp:    .long 0
Lxpsum:  .long 0
Lngone:  .long 0                    ; _ef_crystal_gone calls, its w1, w2, w3
    .long 0, 0, 0
.p2align 3
Lnheard: .quad 0, 0                     ; _sculk_mob_died calls, _ef_killed calls before it, EN*
Lnbloom: .quad 0                        ; _sculk_xp calls, the experience
Lnkilled: .long 0                   ; _ef_killed calls
Lown:    .long -1                   ; answer of _ef_own
Lfirst:  .long 0                    ; answer of _ef_first
Lndeath: .long 0                    ; death hook calls, G_LUTRULE during the last one
    .long 0
.p2align 3
Lpufflist: .space 64*48             ; {f64 x, y, z, dx, dy, dz} of the first 64
.p2align 4
Lpl:     .space PL_SIZE
.p2align 4
Lvt:     .space VT_SIZE
Lst:     .space 64                  ; states, by S_
.set S_STONE, 0
.set S_OBSIDIAN, 4
.set S_FIRE, 8
Lty:     .space 64                  ; entity types, by T_
.set T_DRAGON, 0
.set T_CRYSTAL, 4
.set T_COW, 8
.set T_SKULL, 12
.set T_ARROW, 16
.set T_BALL, 20
.set T_CLOUD, 24
Ldm:     .space 64                  ; damage types, by D_
.set D_PLAYER, 0
.set D_ARROW, 4
.set D_TRIDENT, 8
.set D_THROWN, 12
.set D_WIND, 16
.set D_FIREBALL, 20
.set D_SKULL, 24
.set D_BLAST, 28
.set D_KILL, 32
.set D_MOB, 36
.text

; ---------------------------------------------------------------- stand-ins
.macro SUBR
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.endm
.macro RETSUBR
    ldp x29, x30, [sp], #16
    ret
.endm
.macro COUNT sym
    ADR x16, \sym
    ldr w17, [x16]
    add w17, w17, #1
    str w17, [x16]
.endm
FN _blk_set
    COUNT Lnset
    b _lvl_set
FN _bx_upd
    ret
FN _bx_destroy
    ret
FN _ent_drop
    mov x0, #0
    ret
FN _xp_spawn
    COUNT Lnxp
    ADR x9, Lxpsum
    ldr w10, [x9]
    add w10, w10, w1
    str w10, [x9]
    ret
FN _pt_type
    ret
FN _pt_add_with
FN _pt_add
    ADR x9, Lpuffs
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    cmp w10, #64
    b.hs 1f
    ADR x9, Lpufflist
    mov w11, #48
    umaddl x9, w10, w11, x9
    stp d0, d1, [x9]
    stp d2, d3, [x9, #16]
    stp d4, d5, [x9, #32]
1:  mov w0, #1
    ret
FN _entsave_untag
    ret
FN _entsave_register_named
    mov w0, #1
    ret
FN _ef_own
    ADR x9, Lown
    ldr w0, [x9]
    ret
FN _ef_first
    ADR x9, Lfirst
    ldr w0, [x9]
    ret
FN _ef_killed
    COUNT Lnkilled
    ret
FN _ef_crystal_gone
    COUNT Lngone
    stp w1, w2, [x16, #4]
    str w3, [x16, #12]
    ret
; what a catalyst would do: which death, and in which order with the fight
FN _sculk_mob_died
    COUNT Lnheard
    str x0, [x16, #8]
    ADR x9, Lnkilled
    ldr w9, [x9]
    str w9, [x16, #4]
    mov w0, #1
    ret
FN _sculk_xp
    COUNT Lnbloom
    str w1, [x16, #4]
    mov w0, #0
    ret
Ldeath:
    COUNT Lndeath
    ADR x9, _ent_g
    ldr w9, [x9, #G_LUTRULE]
    str w9, [x16, #4]
    ret

; ---------------------------------------------------------------- helpers
.macro STATE off, name
    CSTR x0, "minecraft:\name"
    bl _st_find
    ADR x9, Lst
    str w0, [x9, #\off]
.endm
.macro TYPE off, name
    CSTR x0, "minecraft:\name"
    bl _ent_find
    ADR x9, Lty
    str w0, [x9, #\off]
.endm
.macro DMG off, name
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:\name"
    bl _reg_find
    ADR x9, Ldm
    str w0, [x9, #\off]
.endm
.macro EXPECT name, r, v
    mov w10, \r                        ; first: \r may be w9
    MOV32 w9, \v
    cmp w10, w9
    cset w0, eq
    CHECK "\name", x10
.endm
.macro FEXPECT name, s, v
    fmov w10, \s
    ldr w9, 7780f
    b 7781f
    .p2align 2
7780: .float \v
7781:
    cmp w10, w9
    cset w0, eq
    CHECK "\name", x10
.endm
.macro HEALTH name, e, v
    ldr s0, [\e, #EN_HEALTH]
    FEXPECT "\name", s0, \v
.endm
.macro WORD w, base, off
    ADR x16, \base
    ldr \w, [x16, #\off]
.endm
.macro ZERO sym
    ADR x16, \sym
    str wzr, [x16]
.endm
.macro AT x, y, z
    ldr d0, 7780f
    ldr d1, 7780f + 8
    ldr d2, 7780f + 16
    b 7781f
    .p2align 3
7780: .double \x, \y, \z
7781:
.endm
; Lreset(): an empty level, the player away
Lreset:
    ENTER
    bl _stub_ents_reset
    bl _stub_reset
    ADR x9, _stub_level
    mov w10, #2
    str w10, [x9, #LVL_DIFFICULTY]
    str wzr, [x9, #LVL_DIM]
    mov x10, #10000
    str x10, [x9, #LVL_TIME]
    add x0, x9, #LVL_RNG
    mov w1, #42
    bl _lr_seed
    ADR x9, _ai_player
    str wzr, [x9, #PV_FLAGS]
    ADR x9, _boss_hurt_time
    str xzr, [x9]
    ADR x9, _ent_g
    mov w10, #1
    str w10, [x9, #G_GRIEF]
    str wzr, [x9, #G_LUTRULE]
    ADR x10, Ldeath
    str x10, [x9, #G_DEATHHOOK]
    ADR x10, Lpl
    str x10, [x9, #G_PLAYER]
    str xzr, [x10, #PL_VEL]
    str xzr, [x10, #PL_VEL+8]
    str xzr, [x10, #PL_VEL+16]
    ZERO Lpuffs
    ZERO Lnset
    ZERO Lnxp
    ZERO Lxpsum
    ZERO Lngone
    ZERO Lnkilled
    ZERO Lnheard
    ZERO Lnbloom
    ZERO Lndeath
    ZERO Lfirst
    ADR x9, Lown
    mov w10, #-1
    str w10, [x9]
    LEAVE
; Lplayer(d0, d1, d2, w0 TIF_* besides PRESENT and ALIVE)
Lplayer:
    ADR x9, _ai_player
    mov w10, #(TIF_PRESENT | TIF_ALIVE | TIF_PLAYER)
    orr w10, w10, w0
    str w10, [x9, #PV_FLAGS]
    mov w10, #0x41a00000
    str w10, [x9, #PV_HEALTH]
    str d0, [x9, #PV_POS]
    str d1, [x9, #PV_POS+8]
    str d2, [x9, #PV_POS+16]
    ldr d3, 7782f
    fsub d4, d0, d3
    fsub d5, d2, d3
    fadd d6, d0, d3
    fadd d7, d2, d3
    ldr d3, 7782f+8
    fadd d3, d1, d3
    str d4, [x9, #PV_BOX]
    str d1, [x9, #PV_BOX+8]
    str d5, [x9, #PV_BOX+16]
    str d6, [x9, #PV_BOX+24]
    str d3, [x9, #PV_BOX+32]
    str d7, [x9, #PV_BOX+40]
    ldr d3, 7782f+16
    fadd d3, d1, d3
    str d3, [x9, #PV_EYEY]
    ADR x10, _stub_level
    str x10, [x9, #PV_LEVEL]
    str xzr, [x9, #PV_VIS]
    str wzr, [x9, #PV_HEADTYPE]
    ret
    .p2align 3
7782: .double 0.3, 1.8, 1.62
; Lmake(w1 type offset in Lty, d0-d2) -> EN*, random seeded with 1
Lmake:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ADR x9, Lty
    ldr w1, [x9, w1, uxtw]
    ADR x0, _stub_level
    CKCALL _ent_spawn
    str x0, [sp, #16]
    add x0, x0, #EN_RNG
    mov w1, #1
    bl _lr_seed
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
.macro MAKE t, x, y, z
    AT \x, \y, \z
    mov w1, #\t
    bl Lmake
.endm
; Ldragon(w0 P_*) -> x19 EN*, x20 DR*: a dragon at 0, 70, 0 in this phase, its parts all at its feet
Ldragon:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    bl Lreset
    MAKE T_DRAGON, 0.0, 70.0, 0.0
    mov x19, x0
    CKCALL _drg_of
    mov x20, x0
    ldr w9, [sp, #16]
    str w9, [x20, #DR_PHASE]
    add x9, x20, #DR_PARTS
    mov w10, #NPARTS
1:  ldp x11, x12, [x19, #EN_POS]
    ldr x13, [x19, #EN_POS+16]
    stp x11, x12, [x9, #EN_POS]
    str x13, [x9, #EN_POS+16]
    add x9, x9, #E_STRIDE
    subs w10, w10, #1
    b.ne 1b
    ADR x21, _stub_level
    ldp x29, x30, [sp], #32
    ret
; HIT part, damage, amount, attacker -> w0
.macro HIT part, dmg, v, by
    ldr s0, 7780f
    b 7781f
    .p2align 2
7780: .float \v
7781:
    mov w9, #\part
    add x0, x20, #DR_PARTS
    add x0, x0, x9, lsl #10
    WORD w1, Ldm, \dmg
    mov x2, \by
    CKCALL _ent_hurt
.endm
.macro COOL                         ; the window after a hit is over
    str wzr, [x19, #EN_INVUL]
.endm

; ---------------------------------------------------------------- nodes and paths
.section __TEXT,__const
.p2align 2
Lcolumns: ; tests.rs dragon_path_nodes_match_the_vanilla_sine_table
    .long 60,0, 51,29, 29,51, 0,60, -30,51, -52,29, -60,0, -52,-30, -30,-52, 0,-60, 29,-52, 51,-30
    .long 40,0, 28,28, 0,40, -29,28, -40,0, -29,-29, 0,-40, 28,-29, 20,0, 0,20, -20,0, 0,-20
Lpnodes: ; the nodes of path.rs' own test
    .irpc r, 0
    .long 60,73,0, 52,73,30, 30,73,52, 0,73,60, -30,73,52, -52,73,30, -60,73,0, -52,73,-30, -30,73,-52, 0,73,-60, 30,73,-52, 52,73,-30
    .long 40,83,0, 28,83,28, 0,83,40, -28,83,28, -40,83,0, -28,83,-28, 0,83,-40, 28,83,-28, 20,73,0, 0,73,20, -20,73,0, 0,73,-20
    .endr
Lway1: .long 15, 21, 20, 19
Lway2: .long 19, 20, 21, 15
.text
; the heights of the ring while only the chunks -2..1 are there: 13, 15, 17, 19 and 20 to 23 are measured, once, the others
; count as 73 and wait
.macro NODEIS name, i, y
    ldr w9, [x20, #(DR_NODES + \i*12 + 4)]
    cmp w9, #\y
    cset w0, eq
    CHECK "\name", x9
.endm
.macro PILLAR x, z
    ADR x0, _stub_level
    mov w1, #\x
    mov w2, #61
    mov w3, #\z
    WORD w4, Lst, S_STONE
    mov w5, #3
    bl _lvl_set
.endm
Lt_ring_late:
    ENTER
    mov w0, #P_HOLDING
    bl Ldragon
    bl dg_nodes
    ldr w9, [x20, #DR_NODESET]
    mov w10, #0xa000
    movk w10, #0x00fa, lsl #16
    cmp w9, w10
    cset w0, eq
    CHECK "the nodes whose chunks are there", x9
    NODEIS "one of them", 13, 73
    NODEIS "one that is not there", 12, 73
    PILLAR 28, 28
    PILLAR -29, 28
    bl dg_nodes
    NODEIS "measured once", 13, 73
    ldr w9, [x20, #DR_NODESET]          ; as if its chunk had not been there
    and w9, w9, #0xffffdfff
    str w9, [x20, #DR_NODESET]
    bl dg_nodes
    NODEIS "measured when it has come", 13, 77
    NODEIS "without the others", 15, 73
    LEAVE
Lt_nodes:
    ENTER 512
    ADR x19, Lcolumns
    mov w20, #0
1:  mov w0, w20
    CKCALL _drg_column
    ldp w9, w10, [x19], #8
    cmp w0, w9
    ccmp w1, w10, #0, eq
    cset w0, eq
    CHECK "a node's column", x20
    add w20, w20, #1
    cmp w20, #24
    b.lo 1b
    mov w21, #0
2:  ADR x0, Lpnodes
    mov w1, #0
    mov w2, #15
    mov w3, #19
    ADR x22, Lway1
    cbz w21, 3f
    mov w2, #19
    mov w3, #15
    ADR x22, Lway2
3:  mov x4, #0
    mov x5, sp
    CKCALL _drg_path
    EXPECT "four points", w0, 4
    mov w23, #0
4:  ldr w9, [x22, w23, uxtw #2]         ; the node's three numbers
    mov w10, #12
    ADR x11, Lpnodes
    umaddl x11, w9, w10, x11
    mov x12, sp
    umaddl x12, w23, w10, x12
    ldr x13, [x11]
    ldr w14, [x11, #8]
    ldr x15, [x12]
    ldr w16, [x12, #8]
    cmp x13, x15
    ccmp w14, w16, #0, eq
    cset w0, eq
    CHECK "a point of the way", x23
    add w23, w23, #1
    cmp w23, #4
    b.lo 4b
    add w21, w21, #1
    cmp w21, #2
    b.lo 2b
    movi d0, #0                         ; strafe_fireball_uses_the_float_dot_at_the_edge_of_its_arc
    ldr d1, 9f
    fmov d2, #-1.0
    CKCALL _drg_aims
    EXPECT "within its arc", w0, 1
    movi d0, #0
    ldr d1, 9f+8
    fmov d2, #-1.0
    CKCALL _drg_aims
    EXPECT "just outside", w0, 0
    LEAVE
    .p2align 3
9:  .double 0.16734260908141957, 0.1673427885018913

; ---------------------------------------------------------------- flight
.section __TEXT,__const
.p2align 3
Lflights:
.include "dragon_flight.inc"
.text
Lt_flight:
    ENTER
    ADR x22, Lflights
    mov w23, #0
1:  mov w0, #0
    bl Ldragon
    ldr w0, [x22], #8
    str w0, [x20, #DR_PHASE]
    ldp d0, d1, [x22]
    ldp d2, d3, [x22, #16]
    stp d0, d1, [x19, #EN_POS]
    str d2, [x19, #EN_POS+16]
    fcvt s3, d3
    str s3, [x19, #EN_YAW]
    add x9, x20, #DR_HIST
    mov w10, #64
2:  str d1, [x9]
    str s3, [x9, #8]
    add x9, x9, #16
    subs w10, w10, #1
    b.ne 2b
    ldp x9, x10, [x22, #32]
    ldr x11, [x22, #48]
    stp x9, x10, [x19, #EN_VEL]
    str x11, [x19, #EN_VEL+16]
    ldp x9, x10, [x22, #56]
    ldr x11, [x22, #72]
    stp x9, x10, [x20, #DR_TARGET]
    str x11, [x20, #DR_TARGET+16]
    mov w9, #1
    str w9, [x20, #DR_TSET]
    add x22, x22, #80
    mov w24, #0                         ; ticks
    mov w25, #0                         ; stops
3:  mov x0, x19
    CKCALL _ent_tick
    add w24, w24, #1
    ldr w9, [x22]
    cmp w9, w24
    b.ne 3b
    ldr w9, [x22, #4]
    ldr w10, [x19, #EN_YAW]
    cmp w9, w10
    cset w0, eq
    CHECK "its yaw in flight", x24
    add x22, x22, #8
    add x26, x19, #EN_POS
    bl 7f
    CHECK "its place in flight", x24
    add x26, x19, #EN_VEL
    bl 7f
    CHECK "its speed in flight", x24
    mov w27, #0
4:  add x26, x20, #DR_PARTS
    add x26, x26, x27, lsl #10
    add x26, x26, #EN_POS
    bl 7f
    CHECK "a part in flight", x27
    add w27, w27, #1
    cmp w27, #NPARTS
    b.lo 4b
    add w25, w25, #1
    cmp w25, #3
    b.lo 3b
    add w23, w23, #1
    cmp w23, #2
    b.lo 1b
    LEAVE
7:  ldp x9, x10, [x22], #16             ; three doubles of [x26] against the list
    ldr x11, [x22], #8
    ldp x12, x13, [x26]
    ldr x14, [x26, #16]
    cmp x9, x12
    ccmp x10, x13, #0, eq
    ccmp x11, x14, #0, eq
    cset w0, eq
    ret

; ---------------------------------------------------------------- damage (tests.rs)
Lt_hurt:
    ENTER
    ; a_perched_dragon_shrugs_arrows_off, .._off_the_damage_types_of_the_tag
    adr x22, 7f
1:  ldr w23, [x22], #4
    tbnz w23, #31, 2f
    mov w0, #P_SCANNING
    bl Ldragon
    ADR x9, Ldm
    ldr w1, [x9, w23, uxtw]
    add x0, x20, #DR_PARTS
    fmov s0, #1.0
    mov x2, #1
    CKCALL _ent_hurt
    EXPECT "it shrugs that off while it sits", w0, 0
    HEALTH "without harm", x19, 200.0
    mov w9, #P_CHARGING
    str w9, [x20, #DR_PHASE]
    ADR x9, Ldm
    ldr w1, [x9, w23, uxtw]
    add x0, x20, #DR_PARTS
    fmov s0, #1.0
    mov x2, #1
    CKCALL _ent_hurt
    EXPECT "in flight it lands", w0, 1
    HEALTH "and hurts", x19, 199.0
    b 1b
7:  .long D_ARROW, D_TRIDENT, D_THROWN, D_WIND, -1
2:  mov w0, #P_SCANNING
    bl Ldragon
    HIT 0, D_PLAYER, 9.0, #1
    EXPECT "a blow lands while it sits", w0, 1
    HEALTH "nine", x19, 191.0
    mov w0, #P_HOVER                    ; the hovering one takes arrows
    bl Ldragon
    HIT 0, D_ARROW, 9.0, #1
    EXPECT "an arrow while it hovers", w0, 1
    HEALTH "nine again", x19, 191.0
    MAKE T_ARROW, 5.0, 70.0, 5.0        ; what it shrugs off burns
    mov x22, x0
    mov w9, #P_SCANNING
    str w9, [x20, #DR_PHASE]
    COOL
    HIT 0, D_ARROW, 9.0, x22
    EXPECT "the arrow bounces", w0, 0
    ldr w9, [x22, #EN_FIRE]
    EXPECT "and burns for a second", w9, 20
    ; a_melee_hit_knocks_a_flying_dragon_and_not_a_perched_one
    mov w0, #P_SCANNING
    bl Ldragon
    bl 80f
    HIT 0, D_PLAYER, 9.0, #1
    adr x9, 71f
    bl 81f
    CHECK "a sitting one is not pushed", x0
    mov w0, #P_FLAMING
    bl Ldragon
    bl 80f
    HIT 0, D_PLAYER, 60.0, #1
    ldr w9, [x20, #DR_PHASE]
    EXPECT "sixty make it take off", w9, P_TAKEOFF
    adr x9, 71f
    bl 81f
    CHECK "nor pushed", x0
    mov w0, #P_CHARGING
    bl Ldragon
    bl 80f
    HIT 0, D_PLAYER, 9.0, #1
    adr x9, 72f
    bl 81f
    CHECK "a flying one is", x0
    HIT 0, D_PLAYER, 20.0, #1
    EXPECT "a stronger one in the window lands", w0, 1
    adr x9, 72f
    bl 81f
    CHECK "without a push", x0
    ; a_part_refuses_fire
    mov w0, #P_CHARGING
    bl Ldragon
    HIT 0, D_FIREBALL, 6.0, #1
    EXPECT "fire on the head", w0, 0
    HIT 2, D_FIREBALL, 6.0, #1
    EXPECT "fire on the body", w0, 0
    HEALTH "no harm", x19, 200.0
    ; only_a_player_owned_wither_skull_takes_the_dragons_health
    mov w0, #P_SCANNING
    bl Ldragon
    MAKE T_SKULL, 5.0, 70.0, 5.0
    mov x22, x0
    MAKE T_COW, 9.0, 70.0, 5.0
    ldr w9, [x0, #EN_ID]
    str w9, [x22, #EN_OWNER]
    HIT 2, D_SKULL, 8.0, x22
    EXPECT "a mob's skull lands", w0, 1
    HEALTH "but does nothing", x19, 200.0
    MOV32 w9, PLAYER_ID
    str w9, [x22, #EN_OWNER]
    HIT 0, D_SKULL, 8.0, x22
    HEALTH "the player's on the head", x19, 192.0
    COOL
    HIT 2, D_SKULL, 8.0, x22
    HEALTH "on the body", x19, 189.0
    ; the_cooldown_lets_only_the_excess_through
    mov w0, #P_CHARGING
    bl Ldragon
    HIT 0, D_PLAYER, 6.0, #1
    HIT 0, D_PLAYER, 4.0, #1
    HEALTH "the weaker one is lost", x19, 194.0
    HIT 0, D_PLAYER, 10.0, #1
    HEALTH "the stronger one adds the rest", x19, 190.0
    mov w9, #10
    str w9, [x19, #EN_INVUL]
    HIT 0, D_PLAYER, 3.0, #1
    HEALTH "ten ticks on", x19, 187.0
    ; parts_and_sources
    mov w0, #P_CHARGING
    bl Ldragon
    HIT 3, D_PLAYER, 0.001, #1
    EXPECT "too little for a tail", w0, 0
    HIT 2, D_PLAYER, 20.0, #1
    HEALTH "a quarter plus one", x19, 194.0
    COOL
    HIT 0, D_MOB, 20.0, #0
    EXPECT "nobody's hit", w0, 1
    HEALTH "costs nothing", x19, 194.0
    HIT 0, D_BLAST, 20.0, #0
    HEALTH "an explosion does", x19, 174.0
    COOL
    fmov s0, #20.0                      ; the dragon itself is its body
    mov x0, x19
    WORD w1, Ldm, D_PLAYER
    mov x2, #1
    CKCALL _ent_hurt
    HEALTH "through the dragon", x19, 168.0
    COOL
    mov w9, #P_DYING
    str w9, [x20, #DR_PHASE]
    HIT 0, D_PLAYER, 20.0, #1
    EXPECT "not while it is dying", w0, 0
    ; deferred_killing_blow_clamps_health_until_handle_killing_blow
    mov w0, #P_CHARGING
    bl Ldragon
    fmov s0, #5.0
    str s0, [x19, #EN_HEALTH]
    HIT 0, D_PLAYER, 10.0, #1
    HEALTH "the last blow leaves one", x19, 1.0
    ldr w9, [x20, #DR_PHASE]
    EXPECT "it flies home to die", w9, P_DYING
    WORD w9, Lndeath, 0
    EXPECT "the kill counts once", w9, 1
    WORD w9, Lndeath, 4
    EXPECT "without a mob's loot", w9, 1
    ADR x9, _ent_g
    ldr w9, [x9, #G_LUTRULE]
    EXPECT "the rule is back", w9, 0
    ldr w9, [x19, #EN_FLAGS]
    and w9, w9, #EF2_ALIVE
    EXPECT "it is alive", w9, 1
    mov w0, #P_FLAMING
    bl Ldragon
    fmov s0, #5.0
    str s0, [x19, #EN_HEALTH]
    HIT 0, D_PLAYER, 10.0, #1
    HEALTH "a sitting one dies there", x19, 0.0
    ldr w9, [x20, #DR_PHASE]
    EXPECT "in its phase", w9, P_FLAMING
    ; a_quarter_of_its_health_while_perched_makes_it_take_off
    mov w0, #P_FLAMING
    bl Ldragon
    HIT 0, D_PLAYER, 30.0, #1
    ldr w9, [x20, #DR_PHASE]
    EXPECT "thirty do not", w9, P_FLAMING
    COOL
    HIT 0, D_PLAYER, 21.0, #1
    ldr w9, [x20, #DR_PHASE]
    EXPECT "fifty-one do", w9, P_TAKEOFF
    ldr s0, [x20, #DR_SITDMG]
    FEXPECT "the count starts again", s0, 0.0
    LEAVE
80: ldr q0, 71f                         ; velocity (1, -0.3, 0.5), the player at 3, 70, 4
    ldr d1, 71f+16
    str q0, [x19, #EN_VEL]
    str d1, [x19, #EN_VEL+16]
    SUBR
    AT 3.0, 70.0, 4.0
    mov w0, #0
    bl Lplayer
    RETSUBR
81: ldp x10, x11, [x19, #EN_VEL]
    ldr x12, [x19, #EN_VEL+16]
    ldp x13, x14, [x9]
    ldr x15, [x9, #16]
    cmp x10, x13
    ccmp x11, x14, #0, eq
    ccmp x12, x15, #0, eq
    cset w0, eq
    ret
    .p2align 4
71: .double 1.0, -0.3, 0.5
    .p2align 4
    ; 0.5 - 0.6p, -0.3, 0.25 - 0.8p with p = 0.4 as a float: worked out in Python
72: .quad 0x3fd0a3d706666666, 0xbfd3333333333333, 0xbfb1eb8533333334

; ---------------------------------------------------------------- contacts (dragon_contacts.rs)
; Lcow(): x19 dragon of phase w0 around 0, 0, 0 whose first wing holds the cow x22 at 1, 0, 0 with 40 health
Lcow:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Ldragon
    add x9, x20, #DR_PARTS
    mov w10, #0
1:  mov w11, #100
    scvtf d0, w11
    cmp w10, #6
    movi d1, #0
    fcsel d0, d1, d0, eq
    cmp w10, #2
    fcsel d0, d1, d0, eq
    stp d0, d1, [x9, #EN_POS]
    str d1, [x9, #EN_POS+16]
    add x9, x9, #E_STRIDE
    add w10, w10, #1
    cmp w10, #NPARTS
    b.lo 1b
    MAKE T_COW, 1.0, 0.0, 0.0
    mov x22, x0
    mov w9, #0x42200000
    stp w9, w9, [x22, #EN_HEALTH]
    mov w9, #100
    str w9, [x22, #EN_AGE]
    ADR x9, Lfakeai                     ; what remembers who hurt it, and when
    str x9, [x22, #EN_AI]
    str wzr, [x9, #AI_HURTBYAGE]
    ldp x29, x30, [sp], #16
    ret
.macro PUSHED name                  ; (4, 0.2 as a float, 0)
    ldp x9, x10, [x22, #EN_VEL]
    ldr x11, [x22, #EN_VEL+16]
    mov x12, #0x4010000000000000
    ldr x13, 7780f
    b 7781f
    .p2align 3
7780: .quad 0x3fc99999a0000000
7781:
    cmp x9, x12
    ccmp x10, x13, #0, eq
    ccmp x11, #0, #0, eq
    cset w0, eq
    CHECK "\name", x9
.endm
Lt_contact:
    ENTER
    mov w0, #P_HOLDING
    bl Lcow
    bl dg_contacts
    HEALTH "a wing hurts by five", x22, 35.0
    mov w0, #P_SCANNING
    bl Lcow
    bl dg_contacts
    HEALTH "a sitting one's wing does not", x22, 40.0
    PUSHED "but it pushes"
    mov w0, #P_HOLDING
    bl Lcow
    mov w9, #1
    str w9, [x19, #EN_HURTTIME]
    bl dg_contacts
    HEALTH "a hurt dragon touches nobody", x22, 40.0
    ldr x9, [x22, #EN_VEL]
    cmp x9, #0
    cset w0, eq
    CHECK "nor pushes", x9
    mov w0, #P_SCANNING                 ; the head hurts always
    bl Lcow
    add x9, x20, #DR_PARTS
    movi d0, #0
    str d0, [x9, #EN_POS]
    mov w10, #6*1024
    add x9, x9, x10
    mov w10, #100
    scvtf d0, w10
    str d0, [x9, #EN_POS]
    bl dg_contacts
    HEALTH "the head hurts by ten", x22, 30.0
    mov w0, #P_HOLDING                  ; recent_mob_attack_suppresses_wing_damage
    bl Lcow
    ldr x9, [x22, #EN_AI]
    mov w10, #99
    str w10, [x9, #AI_HURTBYAGE]
    bl dg_contacts
    HEALTH "a cow that was hurt just now is spared", x22, 40.0
    PUSHED "and pushed"
    mov w0, #P_HOLDING                  ; the player likewise
    bl Lcow
    AT 1.0, 0.0, 0.0
    mov w0, #0
    bl Lplayer
    ADR x0, Lvt
    mov w1, #0x41a00000
    str w1, [x0, #VT_HEALTH]
    str wzr, [x0, #VT_INVUL]
    bl dg_contacts
    ADR x9, Lpl
    ldr x9, [x9, #PL_VEL]
    mov x10, #0x4010000000000000
    cmp x9, x10
    cset w0, eq
    CHECK "the wing throws the player", x9
    ADR x9, Lvt
    ldr s0, [x9, #VT_HEALTH]
    FEXPECT "and hurts by five", s0, 15.0
    LEAVE

; ---------------------------------------------------------------- blocks (walls_tests.rs: what breaks and what does not)
; Lfill(w22 state): x, z -8..7 and y 60..81. Lleft() -> w0 how many are left
Lfill:
    ENTER
    mov w23, #-8
1:  mov w24, #60
2:  mov w25, #-8
3:  ADR x0, _stub_level
    mov w1, w23
    mov w2, w24
    mov w3, w25
    mov w4, w22
    mov w5, #0
    bl _lvl_set
    add w25, w25, #1
    cmp w25, #8
    b.lt 3b
    add w24, w24, #1
    cmp w24, #82
    b.lt 2b
    add w23, w23, #1
    cmp w23, #8
    b.lt 1b
    LEAVE
Lt_walls:
    ENTER
    mov w0, #P_HOLDING
    bl Ldragon
    mov w22, #0                         ; the stub level ends at 63: a dragon at 40
    add x9, x20, #DR_PARTS
    mov w10, #NPARTS
    mov w11, #40
    scvtf d0, w11
1:  str d0, [x9, #EN_POS+8]
    add x9, x9, #E_STRIDE
    subs w10, w10, #1
    b.ne 1b
    mov w22, #0
    bl 7f
    WORD w22, Lst, S_STONE
    bl 7f
    ldr w9, [x20, #DR_INWALL]
    EXPECT "stone breaks", w9, 0
    ; the body's box is 5 wide and 3 high at 0, 40, 0: cells -3..2, 40..43, -3..2, and the smaller ones are inside
    WORD w9, Lnset, 0
    EXPECT "every cell its boxes touch", w9, 144
    WORD w9, _stub_calls, 8
    EXPECT "one puff a box that broke something", w9, 3
    ADR x9, _ent_g
    str wzr, [x9, #G_GRIEF]
    ZERO Lnset
    bl 7f
    ldr w9, [x20, #DR_INWALL]
    EXPECT "not where mobs may not", w9, 1
    WORD w9, Lnset, 0
    EXPECT "nothing broke", w9, 0
    ADR x9, _ent_g
    mov w10, #1
    str w10, [x9, #G_GRIEF]
    WORD w22, Lst, S_OBSIDIAN
    bl 7f
    ldr w9, [x20, #DR_INWALL]
    EXPECT "obsidian holds", w9, 1
    WORD w22, Lst, S_FIRE
    bl 7f
    ldr w9, [x20, #DR_INWALL]
    EXPECT "fire is no wall", w9, 0
    WORD w9, Lnset, 0
    EXPECT "and stays", w9, 0
    LEAVE
7:  ENTER                               ; x, z -8..7 and y 34..50 of w22, then checkWalls
    mov w23, #-8
1:  mov w24, #34
2:  mov w25, #-8
3:  ADR x0, _stub_level
    mov w1, w23
    mov w2, w24
    mov w3, w25
    mov w4, w22
    mov w5, #0
    bl _lvl_set
    add w25, w25, #1
    cmp w25, #8
    b.lt 3b
    add w24, w24, #1
    cmp w24, #51
    b.lt 2b
    add w23, w23, #1
    cmp w23, #8
    b.lt 1b
    bl dg_walls
    LEAVE

; ---------------------------------------------------------------- the body's rotation (75 degrees, still for ten ticks)
Lt_body:
    ENTER
    mov w0, #P_HOLDING
    bl Ldragon
    ldr w9, [x19, #E_PF]
    orr w9, w9, #PF_NOAI
    str w9, [x19, #E_PF]
    mov w9, #100
    scvtf s0, w9
    str s0, [x19, #EN_HEADYAW]
    mov x0, x19
    CKCALL _ent_tick
    ldr s0, [x19, #EN_BODYYAW]
    FEXPECT "the body follows to 75 degrees", s0, 25.0
    mov w22, #20
1:  mov x0, x19
    CKCALL _ent_tick
    subs w22, w22, #1
    b.ne 1b
    ldr s0, [x19, #EN_BODYYAW]
    FEXPECT "and all the way when the head is still", s0, 100.0
    ldr s0, [x20, #DR_FLAP]
    FEXPECT "wings half way", s0, 0.5
    ; a beat: cos(flap * TAU) comes up through -0.3 between 0.6 (-0.81) and 0.71 (-0.25)
    LITS s0, 0x3f19999a                 ; 0.6
    LITS s1, 0x3f35c28f                 ; 0.71
    stp s0, s1, [sp, #-16]!
    str s0, [x20, #DR_OFLAP]
    str s1, [x20, #DR_FLAP]
    ldr q0, 8f
    str q0, [x19, #EN_POS]
    ldr d0, 8f+16
    str d0, [x19, #EN_POS+16]
    GEZERO
    mov x0, x19
    CKCALL _ent_tick
    GECOUNT "a beat is heard a tick later", GE_flap, 1
    GEIS "from the dragon, where the tick began", 0, GE_flap, x19, #-1, 3.5, 70.25, -4.5
    GEZERO
    ldp s0, s1, [sp], #16
    str s1, [x20, #DR_OFLAP]
    str s0, [x20, #DR_FLAP]
    mov x0, x19
    CKCALL _ent_tick
    GECOUNT "not on the way down", GE_flap, 0
    LEAVE
    .p2align 4
8:  .double 3.5, 70.25, -4.5, 0

; ---------------------------------------------------------------- charge (tests.rs the_charge_ends_...)
; Lcharge(w0 1 = near after the point) -> w0 ticks after reaching it
Lcharge:
    ENTER
    mov w22, w0
    mov w0, #P_CHARGING
    bl Ldragon
    mov w9, #1
    str w9, [x20, #DR_TSET]
    fmov d0, #20.0
    bl 7f
    bl dg_tick_phase
    ldr w9, [x20, #DR_COUNT]
    EXPECT "far from the point", w9, 0
    fmov d0, #7.0
    bl 7f
    bl dg_tick_phase
    ldr w9, [x20, #DR_COUNT]
    EXPECT "the point starts the count", w9, 1
    fmov d0, #7.0
    fmov d1, #20.0
    cmp w22, #0
    fcsel d0, d0, d1, ne
    bl 7f
    mov w23, #0
1:  bl dg_tick_phase
    add w23, w23, #1
    ldr w9, [x20, #DR_PHASE]
    cmp w9, #P_CHARGING
    b.eq 1b
    EXPECT "then it circles", w9, P_HOLDING
    mov w0, w23
    LEAVE
7:  ldp d1, d2, [x19, #EN_POS]
    ldr d3, [x19, #EN_POS+16]
    fadd d1, d1, d0
    stp d1, d2, [x20, #DR_TARGET]
    str d3, [x20, #DR_TARGET+16]
    ret

; ---------------------------------------------------------------- the ring it circles on
; (tests.rs the_holding_pattern_aims_at_the_outer_ring_with_no_crystal_left). Lring(w0 crystals or -1, w1 holding)
Lring:
    ENTER
    mov w22, w0
    mov w23, w1
    mov w0, #P_HOLDING
    bl Ldragon
    ADR x9, Lown
    str w22, [x9]
    bl dg_nodes
    add x9, x20, #(DR_NODES + 14*12)
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    scvtf d0, w10
    scvtf d1, w11
    scvtf d2, w12
    stp d0, d1, [x19, #EN_POS]
    str d2, [x19, #EN_POS+16]
    mov w24, #0                         ; a seed whose first nextInt(8) keeps the direction
1:  sub sp, sp, #LR_SIZE
    mov x0, sp
    mov w1, w24
    bl _lr_seed
    mov x0, sp
    mov w1, #8
    bl _lr_bound
    add sp, sp, #LR_SIZE
    mov w9, w24
    add w24, w24, #1
    cbz w0, 1b
    add x0, x19, #EN_RNG
    mov w1, w9
    bl _lr_seed
    mov w9, #1
    str w9, [x20, #DR_CLOCK]
    mov w9, #-1
    str w9, [x20, #DR_PATHN]
    mov w0, w23
    bl dg_ring
    ldr w9, [x20, #DR_PATHN]
    mov w0, #-1
    cmp w9, #0
    b.le 9f
    sub w9, w9, #1                      ; which node its last point is
    mov w10, #12
    add x11, x20, #DR_PATH
    umaddl x11, w9, w10, x11
    mov w0, #0
2:  add x12, x20, #DR_NODES
    umaddl x12, w0, w10, x12
    ldr x13, [x11]
    ldr w14, [x11, #8]
    ldr x15, [x12]
    ldr w16, [x12, #8]
    cmp x13, x15
    ccmp w14, w16, #0, eq
    b.eq 9f
    add w0, w0, #1
    cmp w0, #24
    b.lo 2b
9:  LEAVE

; ---------------------------------------------------------------- crystals
Lt_crystal:
    ENTER
    mov w0, #P_HOLDING
    bl Ldragon
    fmov s0, #20.0
    str s0, [x19, #EN_HEALTH]
    MAKE T_CRYSTAL, 30.0, 70.0, 0.0
    mov x22, x0
    MAKE T_CRYSTAL, -20.0, 75.0, 0.0
    mov x23, x0
    MAKE T_CRYSTAL, 45.0, 70.0, 0.0     ; out of its reach: its box ends at 40
    bl dg_seek
    ldr w9, [x23, #EN_ID]
    cmp w0, w9
    cset w0, eq
    CHECK "the nearest crystal", x9
    str w9, [x20, #DR_NEAR]
    mov x0, x19
    CKCALL _drg_healer
    cmp x0, x23
    cset w0, eq
    CHECK "its beam", x0
    ldr w9, [x19, #E_PF]                ; still, so that nothing but the crystal counts
    orr w9, w9, #PF_NOAI
    str w9, [x19, #E_PF]
    mov w24, #100
1:  mov x0, x19
    CKCALL _ent_tick
    subs w24, w24, #1
    b.ne 1b
    HEALTH "a crystal heals one in ten ticks", x19, 30.0
    ldr w9, [x19, #E_PF]
    and w9, w9, #~PF_NOAI
    str w9, [x19, #E_PF]
    ldr w9, [x23, #EN_ID]
    str w9, [x20, #DR_NEAR]
    mov w24, w9
    AT 3.0, 100.0, 4.0
    mov w0, #0
    bl Lplayer
    mov x0, x23                         ; the player's arrow ends it
    WORD w1, Ldm, D_PLAYER
    fmov s0, #1.0
    mov x2, #1
    CKCALL _ent_hurt
    EXPECT "a hit ends a crystal", w0, 1
    ldr w9, [x23, #EN_FLAGS]
    and w9, w9, #EF2_REMOVED
    EXPECT "it is gone", w9, EF2_REMOVED
    WORD w9, Lngone, 0
    EXPECT "the fight hears of it", w9, 1
    WORD w9, Lngone, 8
    EXPECT "and of the player", w9, 1
    WORD w9, Lngone, 4
    cmp w9, w24
    cset w0, eq
    CHECK "which one", x9
    COOL
    fmov s0, #30.0
    str s0, [x19, #EN_HEALTH]
    str w24, [x20, #DR_NEAR]
    mov x0, x19
    mov w1, w24
    mov w2, #1
    mov w3, #1
    CKCALL _drg_crystal_gone
    HEALTH "the one that healed it costs ten", x19, 20.0
    ldr w9, [x20, #DR_WANT]
    EXPECT "it goes for the player", w9, 1
    ldr w9, [x20, #DR_NEAR]
    EXPECT "no beam", w9, 0
    MAKE T_CRYSTAL, 0.5, 30.0, 0.5      ; a chain: one next to it goes with the blast
    mov x22, x0
    MAKE T_CRYSTAL, 2.5, 30.0, 0.5
    mov x23, x0
    ZERO Lngone
    mov x0, x22
    WORD w1, Ldm, D_PLAYER
    fmov s0, #1.0
    mov x2, #1
    CKCALL _ent_hurt
    ldr w9, [x23, #EN_FLAGS]
    and w9, w9, #EF2_REMOVED
    EXPECT "its blast takes the next one", w9, EF2_REMOVED
    WORD w9, Lngone, 0
    EXPECT "both are told", w9, 2
    MAKE T_CRYSTAL, 0.5, 30.0, 0.5
    mov x22, x0
    WORD w1, Ldm, D_FIREBALL
    fmov s0, #6.0
    mov x2, #1
    CKCALL _ent_hurt
    EXPECT "fire does not", w0, 0
    ZERO Lngone
    mov x0, x22                         ; /kill: the fight hears of it, nobody did it
    CKCALL _drg_killed
    WORD w9, Lngone, 0
    EXPECT "a killed one is told", w9, 1
    WORD w9, Lngone, 4
    ldr w10, [x22, #EN_ID]
    cmp w9, w10
    cset w9, eq
    EXPECT "that one", w9, 1
    WORD w9, Lngone, 8
    EXPECT "by nobody", w9, 0
    ldr w9, [x22, #EN_FLAGS]
    and w9, w9, #EF2_REMOVED
    EXPECT "it is still there meanwhile", w9, 0
    mov x0, x19                         ; the dragon itself: nothing
    CKCALL _drg_killed
    WORD w9, Lngone, 0
    EXPECT "only crystals", w9, 1
    mov x0, x22
    WORD w1, Ldm, D_MOB
    fmov s0, #6.0
    mov x2, x19
    CKCALL _ent_hurt
    EXPECT "nor the dragon", w0, 0
    ADR x9, _stub_level                 ; it burns in the End only
    str wzr, [x9, #LVL_DIM]
    mov x0, x22
    CKCALL _ent_tick
    bl 7f
    EXPECT "no fire here", w0, 0
    ADR x9, _stub_level
    mov w10, #2
    str w10, [x9, #LVL_DIM]
    mov x0, x22
    CKCALL _ent_tick
    bl 7f
    WORD w9, Lst, S_FIRE
    cmp w0, w9
    cset w0, eq
    CHECK "fire in the End", x9
    LEAVE
7:  SUBR
    ADR x0, _stub_level
    mov w1, #0
    mov w2, #30
    mov w3, #0
    bl _lvl_get
    RETSUBR

; ---------------------------------------------------------------- death (death.rs)
; Ldie(w0 own fight's, w1 its first): the ticks of a death. x19, x20 as after Ldragon
Ldie:
    ENTER
    mov w22, w0
    mov w23, w1
    mov w0, #P_DYING
    bl Ldragon
    ADR x9, Lown
    sub w10, w22, #1
    str w10, [x9]
    ADR x9, Lfirst
    str w23, [x9]
    str wzr, [x19, #EN_HEALTH]
    mov w24, #199
1:  mov x0, x19
    CKCALL _ent_tick
    subs w24, w24, #1
    b.ne 1b
    ldr w9, [x19, #EN_FLAGS]
    and w9, w9, #EF2_REMOVED
    EXPECT "it takes 200 ticks", w9, 0
    ldr d0, [x19, #EN_POS+8]            ; 70 + 199 * 0.1
    fcvtms w9, d0
    EXPECT "and rises", w9, 89
    mov x0, x19
    CKCALL _ent_tick
    ldr w9, [x19, #EN_FLAGS]
    and w9, w9, #EF2_REMOVED
    EXPECT "then it is gone", w9, EF2_REMOVED
    LEAVE
Lt_death:
    ENTER
    mov w0, #1
    mov w1, #1
    bl Ldie
    ; ticks 155, 160 .. 200: ten times 12000 * 0.08 = 960, then 12000 * 0.2 = 2400
    WORD w9, Lxpsum, 0
    EXPECT "12000 experience the first time", w9, 12000
    WORD w9, Lnxp, 0
    EXPECT "in eleven heaps", w9, 11
    WORD w9, Lnkilled, 0
    EXPECT "the fight is won", w9, 1
    WORD w9, Lnheard, 0
    EXPECT "the death is heard once", w9, 1
    WORD w9, Lnheard, 4
    EXPECT "after the fight heard", w9, 1
    WORD w9, Lnbloom, 0
    EXPECT "a catalyst blooms for it", w9, 1
    WORD w9, Lnbloom, 4
    EXPECT "without its experience", w9, 0
    mov w0, #1
    mov w1, #0
    bl Ldie
    WORD w9, Lxpsum, 0
    EXPECT "500 the next time", w9, 500
    mov w0, #0
    mov w1, #0
    bl Ldie
    WORD w9, Lnkilled, 0
    EXPECT "no fight's dragon", w9, 0
    WORD w9, Lxpsum, 0
    EXPECT "leaves 500", w9, 500
    mov w0, #P_HOLDING                  ; /kill
    bl Ldragon
    mov x0, x19
    WORD w1, Ldm, D_KILL
    fmov s0, #1.0
    mov x2, #0
    CKCALL _ent_hurt
    ldr w9, [x19, #EN_FLAGS]
    and w9, w9, #EF2_REMOVED
    EXPECT "/kill takes it at once", w9, EF2_REMOVED
    WORD w9, Lnheard, 0
    EXPECT "that is heard once too", w9, 1
    WORD w9, Lnheard, 4
    EXPECT "before a fight hears", w9, 0
    WORD w9, Lnbloom, 0
    EXPECT "a catalyst blooms for it", w9, 1
    WORD w9, Lnbloom, 4
    EXPECT "without its experience", w9, 0
    LEAVE

; ---------------------------------------------------------------- finding the parts, fireball, breath
Lt_box:
    ENTER 64
    mov w0, #P_HOLDING
    bl Ldragon
    mov w9, #1
    str w9, [x20, #DR_TICKS]
    ldr q0, 8f
    ldr q1, 8f+16
    ldr q2, 8f+32
    stp q0, q1, [sp]
    str q2, [sp, #32]
    ADR x0, _stub_level
    mov x1, sp
    ADR x2, Lfound
    mov w3, #16
    mov w4, #1
    CKCALL _drg_in_box
    EXPECT "eight parts for the dragon", w0, 8
    ADR x9, Lfound
    ldr x0, [x9]
    CKCALL _drg_whole
    cmp x0, x19
    cset w0, eq
    CHECK "a part's dragon", x0
    ADR x0, _stub_level
    mov x1, sp
    ADR x2, Lfound
    mov w3, #16
    mov w4, #0
    CKCALL _drg_in_box
    EXPECT "and itself when asked", w0, 9
    ADR x0, _stub_level
    mov x1, sp
    ADR x2, Lfound
    mov w3, #3
    mov w4, #1
    CKCALL _drg_in_box
    EXPECT "no more than there is room for", w0, 3
    LEAVE
    .p2align 4
8:  .double -0.1, 70.1, -0.1, 0.1, 70.2, 0.1
.zerofill __DATA,__bss,Lfound,16*8,3
.zerofill __DATA,__bss,Lfakeai,AI_SIZE,4
.text

; a_landing_dragon_breathes_eight_puffs_from_its_head, a_flaming_dragon_breathes_a_fan_on_every_second_tick,
; only_the_landing_and_flaming_phases_breathe: how many
Lt_breath:
    ENTER
    adr x22, 8f
1:  ldp w23, w24, [x22], #8
    tbnz w23, #31, 9f
    ldr w25, [x22], #4
    mov w0, w23
    bl Ldragon
    str w24, [x20, #DR_COUNT]
    bl dg_client
    WORD w9, Lpuffs, 0
    cmp w9, w25
    cset w0, eq
    CHECK "puffs of its breath", x23
    b 1b
9:  AT 0.5, 20.0, 0.5                   ; a cloud of radius 5: 79 puffs, ceil(pi * 25)
    ADR x0, _stub_level
    mov w1, #1
    mov x2, #0
    CKCALL _cloud_spawn
    mov x22, x0
    fmov s0, #5.0
    str s0, [x22, #PC_RADIUS]
    ZERO Lpuffs
    CKCALL _drg_puffs
    WORD w9, Lpuffs, 0
    EXPECT "puffs over the whole cloud", w9, 79
    ; its fireball, dragon.rs Strafe: on the fifth tick it sees the player, from one block before its head and one above the
    ; head's feet, a tenth of the way to 0.9 above the player's feet. Yaw 0 looks along +z and flies along -z.
    ; By hand: head (0, 72, -6.5), so (0, 73, -7.5); player (0, 57.1, -27.5): (0, -15, -20) is 25 long
    mov w0, #P_STRAFE
    bl Ldragon
    AT 0.0, 57.1, -27.5
    mov w0, #0
    bl Lplayer
    AT 0.0, 72.0, -6.5
    add x9, x20, #DR_PARTS
    stp d0, d1, [x9, #EN_POS]
    str d2, [x9, #EN_POS+16]
    mov w9, #1
    str w9, [x20, #DR_WHO]
    mov w9, #3
    str w9, [x20, #DR_COUNT]
    AT 0.0, 75.0, 0.0                   ; d8-d11 as dg_tick has them: the podium's height, where the dragon is
    fmov d8, #1.0
    fmov d9, d0
    ldr d10, [x19, #EN_POS+8]
    fmov d11, d2
    bl dg_tick_phase
    ldr w9, [x20, #DR_PHASE]
    EXPECT "the fourth tick: not yet", w9, P_STRAFE
    fmov d8, #1.0
    movi d9, #0
    ldr d10, [x19, #EN_POS+8]
    movi d11, #0
    bl dg_tick_phase
    ldr w9, [x20, #DR_PHASE]
    EXPECT "after the shot it circles", w9, P_HOLDING
    ldr q0, 7f
    ldr q1, 7f+16
    ldr q2, 7f+32
    sub sp, sp, #64
    stp q0, q1, [sp]
    str q2, [sp, #32]
    ADR x0, _stub_level
    mov x1, sp
    ADR x2, Lfound
    mov w3, #4
    CKCALL _ent_in_box
    add sp, sp, #64
    EXPECT "the dragon and one fireball", w0, 2
    ADR x9, Lfound
    ldr x22, [x9, #8]
    ldr w9, [x22, #EN_TYPE]
    WORD w10, Lty, T_BALL
    cmp w9, w10
    cset w0, eq
    CHECK "a dragon's fireball", x9
    AT 0.0, 73.0, -7.5
    ldp d3, d4, [x22, #EN_POS]
    ldr d5, [x22, #EN_POS+16]
    fcmp d0, d3
    fccmp d1, d4, #0, eq
    fccmp d2, d5, #0, eq
    cset w0, eq
    CHECK "where it starts", x0
    AT 0.0, -0.06, -0.08
    ldp d3, d4, [x22, #EN_VEL]
    ldr d5, [x22, #EN_VEL+16]
    fabd d0, d0, d3
    fabd d1, d1, d4
    fabd d2, d2, d5
    fadd d0, d0, d1
    fadd d0, d0, d2
    ldr d1, 7f+48
    fcmp d0, d1
    cset w0, mi
    CHECK "how it flies", x0
    LEAVE
    .p2align 4
7:  .double -1.0, 72.5, -8.0, 1.0, 73.5, -7.0, 1.0e-12, 0
8:  .long P_LANDING, 0, 8, P_FLAMING, 0, 48, P_FLAMING, 1, 0, P_FLAMING, 8, 48, P_FLAMING, 10, 0
    .long P_HOLDING, 0, 0, P_ATTACKING, 3, 0, P_DYING, 0, 0, -1, 0


.globl _main
_main:
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    mov w1, #4
    bl _access
    cbz w0, 1f
    CSTR x0, "SKIP dragon: no build/pack/26.4.1.pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    bl _jm_init
    bl _ent_init
    bl _proj_init
    bl _ai_init
    ADR x0, Lvt
    bl _vit_init
    ADR x9, _ent_g
    ADR x10, Lvt
    str x10, [x9, #G_VIT]
    CKCALL _drg_init
    STATE S_STONE, "stone"
    STATE S_OBSIDIAN, "obsidian"
    STATE S_FIRE, "fire"
    TYPE T_DRAGON, "ender_dragon"
    TYPE T_CRYSTAL, "end_crystal"
    TYPE T_COW, "cow"
    TYPE T_SKULL, "wither_skull"
    TYPE T_ARROW, "arrow"
    TYPE T_BALL, "dragon_fireball"
    TYPE T_CLOUD, "area_effect_cloud"
    DMG D_PLAYER, "player_attack"
    DMG D_ARROW, "arrow"
    DMG D_TRIDENT, "trident"
    DMG D_THROWN, "thrown"
    DMG D_WIND, "wind_charge"
    DMG D_FIREBALL, "fireball"
    DMG D_SKULL, "wither_skull"
    DMG D_BLAST, "explosion"
    DMG D_KILL, "generic_kill"
    DMG D_MOB, "mob_attack"
    bl Lt_nodes
    bl Lt_ring_late
    bl Lt_flight
    bl Lt_hurt
    bl Lt_contact
    bl Lt_walls
    bl Lt_body
    mov w0, #1
    bl Lcharge
    EXPECT "six ticks when near", w0, 6
    mov w0, #0
    bl Lcharge
    EXPECT "ten when away", w0, 10
    mov w0, #3
    mov w1, #1
    bl Lring
    EXPECT "circling with crystals", w0, 3
    mov w0, #3
    mov w1, #0
    bl Lring
    EXPECT "strafing with crystals", w0, 3
    mov w0, #0
    mov w1, #1
    bl Lring
    EXPECT "circling without: no path", w0, -1
    mov w0, #0
    mov w1, #0
    bl Lring
    EXPECT "strafing without", w0, 15
    mov w0, #-1
    mov w1, #1
    bl Lring
    EXPECT "no fight's dragon", w0, 15
    bl Lt_crystal
    bl Lt_death
    bl Lt_box
    bl Lt_breath
    CSTR x0, "dragon"
    bl _t_done
    LEAVE
