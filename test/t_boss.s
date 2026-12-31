; Tests of src/boss.s with the real entity.s, aicore.s, path.s, projectile.s and explode.s on test/stub_level.s:
;   R=-Wa,-defsym; ASFLAGS="$R,REAL_ENTITY=1 $R,REAL_AI=1 $R,REAL_VITALS=1 $R,REAL_EXPLODE=1 $R,REAL_ITEM=1 $R,REAL_PROJ=1" \
;   tools/t.sh boss entity ../test/stub_piston aicore path projectile explode vitals combat item player ray blocks rng nbt \
;     json pack jmath ../test/stub_level ../test/stub_hostile
; The pack is build/pack/26.4.1.pack, made from the player's own install; without it the test skips.
; Expected values: the tests of Horizon's mobs/wither.rs, game/mobs/golems.rs and block_pattern.rs (named where they
; are used), or worked out next to the check. The blocks' own rules are stand-ins here: see the real game's run in
; docs/PARITY-boss.md.
.include "test.inc"
.include "parity.inc"
.include "blk.inc"
.set AI_DEFS_ONLY, 1
.include "../aicore.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.include "../../test/ge_rec.inc"
.set W_COUNT, EN_DATA0+4
.set W_HYAW, EN_DATA0+8
.set W_HPITCH, EN_DATA0+16
.set W_BREAK, EN_EXTRA+0
.set W_SIDE, EN_EXTRA+4
.set W_NEXT, EN_EXTRA+12
.set W_IDLE, EN_EXTRA+20
.set W_PSET, EN_EXTRA+28
.set W_POINT, EN_EXTRA+32
.set NF_W, 0
.set NF_G, 1
.set FLAG_BLUE, 128

.data
.p2align 3
.globl _blk_fx, _bx
_blk_fx: .space 256
_bx:     .space 65536
Lpuffs:  .long 0                    ; _pt_add calls
Lnupd:   .long 0
Lnbroke: .long 0
Lnrose: .long 0
Lnnew: .long 0
Lbiome: .long 0                     ; answer of _spawn_biome_fn
Lnhurtby: .long 0
Lnloot: .long 0
.p2align 3
Lhurtby: .quad 0
Lpump: .long 0
.globl _spawn_biome_fn, _passive_owner
.p2align 3
_spawn_biome_fn: .quad Lbiome_of
_passive_owner: .space 48
Lndrop:  .long 0
Lnxp:    .long 0
Lxpsum:  .long 0
Lnbar:   .long 0                    ; _ui_boss calls, bars taken away
Lngone:  .long 0
Lgshow:  .long 0, 0                 ; bars for somebody else, the last flags
Lggone:  .long 0
.zerofill __DATA,__bss,Lother_seat,2048,4
Lbarp:   .float 0
.p2align 3
Lct:     .quad 0                    ; CT_TEXT of its name, 0: it has none
Lbartxt: .quad 0                    ; the last text _ui_boss got
.globl _sky_boss, _sky_bossfog
_sky_boss: .float 0
_sky_bossfog: .long 0
Lsurv:   .long 1                    ; answer of _bx_survive
Lother:  .long 0, 0                 ; notifications that went on, their kind
Lolddead: .long 0
Lshown:  .long 0
.p2align 3
Lbarid:  .quad 0
Ldropped: .space 32
Lfake:   .space 1024                ; the item entity _ent_drop gives back
Lplist:  .space 64*32               ; {u32 type, colour 3 f32}, {f64 x, y}... see _pt_add
.p2align 4
Lpl:     .space PL_SIZE
.p2align 4
Lvt:     .space VT_SIZE
Lnw:     .space 64
Lnv:     .space 64
Lst:     .space 64                  ; states, by S_
.set S_AIR, 0
.set S_SAND, 4
.set S_SOIL, 8
.set S_SKULL, 12
.set S_WSKULL, 16
.set S_STONE, 20
.set S_DIRT, 24
.set S_BEDROCK, 28
.set S_IRON, 32
.set S_SNOW, 36
.set S_PUMPKIN, 40
.set S_JACK, 44
.set S_ROSE, 48
.set S_LAYER, 52
Lty:     .space 64                  ; entity types, by T_
.set T_WITHER, 0
.set T_COW, 4
.set T_ZOMBIE, 8
.set T_GOLEM, 12
.set T_SNOW, 16
.set T_SKULL, 20
.set T_ITEM, 24
.set T_WIND, 28
.set T_BALL, 32
Ldm:     .space 64                  ; damage types, by D_
.set D_GENERIC, 0
.set D_DROWN, 4
.set D_ARROW, 8
.set D_TRIDENT, 12
.set D_WIND, 16
.set D_THROWN, 20
.set D_VOID, 24
.set D_LAVA, 28
.set D_PLAYER, 32
.text

; ---------------------------------------------------------------- stand-ins
.macro COUNT sym
    ADR x16, \sym
    ldr w17, [x16]
    add w17, w17, #1
    str w17, [x16]
.endm
FN _blk_set
    ADR x9, Lst
    ldr w9, [x9, #S_ROSE]
    cmp w9, w4
    b.ne 1f
    COUNT Lnrose
1:  b _lvl_set
FN _bx_upd
    COUNT Lnupd
    ret
FN _bx_survive
    ADR x9, Lsurv
    ldr w0, [x9]
    ret
; the cell of a packed position becomes air
FN _bx_destroy
    COUNT Lnbroke
    asr x1, x0, #38
    and x2, x0, #0xfff
    sub w2, w2, #2048
    ubfx x3, x0, #12, #26
    mov w16, #0x2000000
    sub w3, w3, w16
    ADR x0, _stub_level
    mov w4, #0
    mov w5, #3
    b _lvl_set
; passive.s's constructor: clears the animal's fields once.
FN _passive_new
    COUNT Lnnew
    add x9, x0, #EN_DATA0
    stp xzr, xzr, [x9]
    ret
FN _ent_drop
    COUNT Lndrop
    ADR x9, Ldropped
    ldp q0, q1, [x1]
    stp q0, q1, [x9]
    ADR x0, Lfake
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
.section __DATA,__const
.p2align 4
.globl _pt_simple
_pt_simple: .float 1, 1, 1, 1, 1, 1, 0, 0
    .space 80
.text
FN _pt_add                          ; keeps {u32 type, f32[3] colour or 0}, {f64[2] x, y} of the first 32, z in Lpz
    ADR x9, Lpuffs
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    cmp w10, #64
    b.hs 1f
    ADR x9, Lplist
    add x9, x9, x10, lsl #5
    stp w0, wzr, [x9]
    str wzr, [x9, #8]
    stp d1, d2, [x9, #16]
    cbz x1, 1f
    ldr w10, [x1, #8]
    str w10, [x9, #4]
1:  mov w0, #1
    ret
FN _ui_boss
    COUNT Lnbar
    cbz x1, 1f
    ADR x9, Lbartxt
    str x1, [x9]
1:  ADR x9, Lbarp
    str s0, [x9]
    ADR x9, Lbarid
    str x0, [x9]
    ret
FN _name_get                        ; entname.s: CT* or 0
    ADR x0, Lct
    ldr x9, [x0]
    cmp x9, #0
    csel x0, x0, xzr, ne
    ret
FN _ui_boss_remove
    COUNT Lngone
    ret
FN _entsave_register_named
    mov w0, #1
    ret
FN _entsave_nbt
    mov w0, #0
    ret
Lothernotify:
    COUNT Lother
    str w5, [x16, #4]
    ret
Lotherdeath:
    COUNT Lolddead
    ret

Lbiome_of:
    ADR x9, Lbiome
    ldr w0, [x9]
    ret
Lhurt_by:
    COUNT Lnhurtby
    ADR x9, Lhurtby
    str x0, [x9]
    ret
FN _sv_seqs
    mov x0, #0
    ret
FN _loot_find
    mov w0, #7
    ret
FN _loot_ctx_init
    mov x9, #20
1:  str xzr, [x0], #8
    subs x9, x9, #1
    b.ne 1b
    ret
; gives one carved pumpkin
FN _loot_run
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    COUNT Lnloot
    cmp w1, #7
    b.ne 1f
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #32]
    ADR x9, Lpump
    ldr w9, [x9]
    mov w10, #1
    stp w9, w10, [sp, #16]
    mov x0, x3
    add x1, sp, #16
    blr x2
1:  ldp x29, x30, [sp], #48
    ret

; ---------------------------------------------------------------- helpers
.macro SUBR
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.endm
.macro RETSUBR
    ldp x29, x30, [sp], #16
    ret
.endm
.macro AT5 a, b, c, x, y, z
    ldr \a, 7785f
    ldr \b, 7785f + 8
    ldr \c, 7785f + 16
    b 7786f
    .p2align 3
7785: .double \x, \y, \z
7786:
.endm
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
; the float in \s has these bits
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
.macro PUT x, y, z, st
    ADR x0, _stub_level
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    WORD w4, Lst, \st
    mov w5, #0
    bl _lvl_set
.endm
.macro CELLIS name, x, y, z, st
    ADR x0, _stub_level
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    bl _lvl_get
    WORD w9, Lst, \st
    cmp w0, w9
    cset w0, eq
    CHECK "\name", x9
.endm

; Lreset(w0 difficulty): an empty level, the player away
Lreset:
    ENTER
    mov w19, w0
    bl _stub_ents_reset
    bl _stub_reset
    ADR x9, _stub_level
    str w19, [x9, #LVL_DIFFICULTY]
    add x0, x9, #LVL_RNG
    mov w1, #42
    bl _lr_seed
    ADR x9, _ai_player
    mov w10, #0
    str w10, [x9, #PV_FLAGS]
    ADR x9, _ent_g
    mov w10, #1
    str w10, [x9, #G_GRIEF]
    str wzr, [x9, #G_LUTRULE]
    ZERO Lpuffs
    ZERO Lnupd
    ZERO Lnbroke
    ZERO Lnrose
    ZERO Lndrop
    ZERO Lnxp
    ZERO Lxpsum
    ZERO Lnbar
    ZERO Lngone
    ZERO Lolddead
    ZERO Lother
    LEAVE
; Lplayer(d0, d1, d2, w0 TIF_* besides PRESENT and ALIVE)
Lplayer:
    ADR x9, _ai_player
    mov w10, #(TIF_PRESENT | TIF_ALIVE)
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
; Lcount(w0 type offset) -> w0 how many, x1 the last one. Lcountblue: blue skulls only
Lcount:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    ADR x9, Lty
    ldr w9, [x9, w0, uxtw]
    str x9, [sp, #16]
    stp xzr, xzr, [sp, #24]
    ADR x0, _stub_level
    ADR x1, 1f
    add x2, sp, #16
    bl _ent_each
    ldp x0, x1, [sp, #24]
    ldp x29, x30, [sp], #48
    ret
1:  ldr w9, [x0, #EN_TYPE]
    ldr w10, [x1]
    cmp w9, w10
    b.ne 2f
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 2f
    ldr x9, [x1, #8]
    add x9, x9, #1
    stp x9, x0, [x1, #8]
2:  ret

; ---------------------------------------------------------------- the shape in every direction
.section __TEXT,__const
.p2align 2
Laxes: .long 1,0,0, 0,1,0, 0,0,1
.text
; cell = middle + a * up + b * side. The middle is (4, 20, -3): x22 up, x23 side, w24 the sign of up
; Lcellat(w0 a, w1 b) -> w1, w2, w3
Lcellat:
    mul w9, w0, w24
    ldp w10, w11, [x22]
    ldr w12, [x22, #8]
    ldp w13, w14, [x23]
    ldr w15, [x23, #8]
    mov w16, w1
    mov w1, #4
    mov w2, #20
    mov w3, #-3
    madd w1, w10, w9, w1
    madd w2, w11, w9, w2
    madd w3, w12, w9, w3
    madd w1, w13, w16, w1
    madd w2, w14, w16, w2
    madd w3, w15, w16, w3
    ret
; Lputat(w0 a, w1 b, w2 state)
Lputat:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w2, [sp, #16]
    bl Lcellat
    ldr w4, [sp, #16]
    mov w5, #0
    ADR x0, _stub_level
    bl _lvl_set
    ldp x29, x30, [sp], #32
    ret
Lt_shape:
    ENTER
    mov w19, #0                         ; up axis * 3 + side axis
1:  mov w9, #3
    udiv w20, w19, w9
    msub w21, w20, w9, w19
    cmp w20, w21
    b.eq 8f
    ADR x9, Laxes
    mov w10, #12
    umaddl x22, w20, w10, x9
    umaddl x23, w21, w10, x9
    mov w24, #1
2:  mov w25, #-1                        ; the skull that comes last
3:  mov w0, #2
    bl Lreset
    mov w26, #-1
4:  mov w0, #0                          ; the arms and the skulls
    mov w1, w26
    WORD w2, Lst, S_SAND
    tst w26, #1
    b.ne 41f
    WORD w2, Lst, S_SOIL                ; soul soil counts as well
41: bl Lputat
    cmp w26, w25
    b.eq 5f
    mov w0, #1
    mov w1, w26
    WORD w2, Lst, S_SKULL
    bl Lputat
5:  add w26, w26, #1
    cmp w26, #1
    b.le 4b
    mov w0, #-1
    mov w1, #0
    WORD w2, Lst, S_SAND
    bl Lputat
    mov w0, #1                          ; the last skull, as the game tells of it
    mov w1, w25
    WORD w2, Lst, S_WSKULL
    bl Lputat
    mov w0, #1
    mov w1, w25
    bl Lcellat
    ADR x0, _stub_level
    WORD w4, Lst, S_WSKULL
    mov w5, #NF_W
    CKCALL _boss_notify
    mov w0, #T_WITHER
    bl Lcount
    mov x27, x1
    EXPECT "a wither stands there", w0, 1
    cbz x27, 7f
    mov w0, #-1                         ; on the foot of the T
    mov w1, #0
    bl Lcellat
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    ldr d3, Lhalf
    ldr d4, Lhalf+8
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d3
    ldp d5, d6, [x27, #EN_POS]
    ldr d7, [x27, #EN_POS+16]
    fcmp d0, d5
    fccmp d1, d6, #0, eq
    fccmp d2, d7, #0, eq
    cset w0, eq
    CHECK "on the foot of the shape", x19
    mov w9, #3                          ; the axis that is neither up nor side: along x it is turned 0, else 90
    sub w9, w9, w20
    sub w9, w9, w21
    cmp w9, #0
    ldr s0, [x27, #EN_YAW]
    mov w9, #90
    scvtf s1, w9
    movi d2, #0
    fcsel s1, s2, s1, eq
    fcmp s0, s1
    cset w0, eq
    CHECK "its direction", x19
    ldr w9, [x27, #W_COUNT]
    EXPECT "it charges", w9, 220
    ldr s0, [x27, #EN_HEALTH]
    FEXPECT "with a third of its health", s0, 100.0
    ldr w9, [x27, #EN_FLAGS]
    and w9, w9, #EF2_PERSIST
    EXPECT "it stays", w9, EF2_PERSIST
7:  WORD w9, _stub_calls, 8
    EXPECT "seven blocks break", w9, 7
    WORD w9, Lnupd, 0
    EXPECT "nine cells update", w9, 9
    mov w26, #-1
71: mov w0, #0
    mov w1, w26
    bl Lcellat
    ADR x0, _stub_level
    bl _lvl_get
    EXPECT "the arms are gone", w0, 0
    mov w0, #1
    mov w1, w26
    bl Lcellat
    ADR x0, _stub_level
    bl _lvl_get
    EXPECT "the skulls are gone", w0, 0
    add w26, w26, #1
    cmp w26, #1
    b.le 71b
    add w25, w25, #1
    cmp w25, #1
    b.le 3b
    neg w24, w24
    tbnz w24, #31, 2b
8:  add w19, w19, #1
    cmp w19, #9
    b.lo 1b
    LEAVE
    .p2align 3
Lhalf: .double 0.5, 0.55

; an upright T at (0, 10, 0) without the middle skull, which is told of. Lbuild(w0 difficulty)
Lbuild:
    SUBR
    bl Lreset
    PUT 0, 9, 0, S_SAND
    PUT 0, 10, 0, S_SAND
    PUT -1, 10, 0, S_SAND
    PUT 1, 10, 0, S_SAND
    PUT -1, 11, 0, S_SKULL
    PUT 1, 11, 0, S_SKULL
    PUT 0, 11, 0, S_SKULL
    RETSUBR
Ltell:                                  ; (w5 NF_*) about (0, 11, 0) -> w0 withers
    SUBR
    ADR x0, _stub_level
    mov w1, #0
    mov w2, #11
    mov w3, #0
    mov w4, #0
    CKCALL _boss_notify
    mov w0, #T_WITHER
    bl Lcount
    RETSUBR
Lt_refuse:
    ENTER
    mov w0, #0
    bl Lbuild
    mov w5, #NF_W
    bl Ltell
    EXPECT "nothing in Peaceful", w0, 0
    CELLIS "the shape stays", 0, 9, 0, S_SAND
    mov w0, #1
    bl Lbuild
    PUT 1, 9, 0, S_STONE                ; '~' must be air
    mov w5, #NF_W
    bl Ltell
    EXPECT "a block beside the foot", w0, 0
    mov w0, #1
    bl Lbuild
    PUT -1, 10, 0, S_STONE
    mov w5, #NF_W
    bl Ltell
    EXPECT "an arm of stone", w0, 0
    mov w0, #1
    bl Lbuild
    PUT 1, 11, 0, S_JACK
    mov w5, #NF_W
    bl Ltell
    EXPECT "two skulls", w0, 0
    mov w0, #1
    bl Lbuild
    mov w5, #NF_W
    bl Ltell
    EXPECT "and the whole shape on easy", w0, 1
    ; what a dispenser asks
    mov w0, #2
    bl Lbuild
    PUT 0, 11, 0, S_AIR
    ADR x0, _stub_level
    mov w1, #0
    mov w2, #11
    mov w3, #0
    CKCALL _boss_can_wither
    EXPECT "a dispenser may complete it", w0, 1
    ADR x0, _stub_level
    mov w1, #0
    mov w2, #30
    mov w3, #0
    CKCALL _boss_can_wither
    EXPECT "but not in the air", w0, 0
    ADR x0, _stub_level
    str wzr, [x0, #LVL_DIFFICULTY]
    mov w1, #0
    mov w2, #11
    mov w3, #0
    CKCALL _boss_can_wither
    EXPECT "nor in Peaceful", w0, 0
    ; others' news goes on
    ZERO Lother
    mov w5, #7
    bl Ltell
    WORD w9, Lother, 0
    EXPECT "other news goes on once", w9, 1
    WORD w9, Lother, 4
    EXPECT "with its kind", w9, 7
    LEAVE

; ---------------------------------------------------------------- golems (golems.rs)
; the player sees a golem or a wither being built. SEEN x, y, z, flags, reach, wanted: the player there, a snow golem's box
; is 0.7 wide and 1.9 high, the player's 0.6 and 1.8
.data
.p2align 3
Lsum:  .long 0, 0                   ; calls
Lsumw: .quad 0                      ; the last mob
.text
FN _adv_entity                      ; (w0 TR_*, EN*)
    cmp w0, #26                     ; summoned_entity
    b.ne 1f
    ADR x9, Lsum
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    str x1, [x9, #8]
1:  ret
.macro SEEN what, x, y, z, flags, wanted
    mov w0, #2
    bl Lreset
    AT \x, \y, \z
    mov w0, #\flags
    bl Lplayer
    ADR x9, _ai_player
    ADR x10, _stub_level
    str x10, [x9, #PV_LEVEL]
    ZERO Lsum
    PUT 5, 5, 5, S_SNOW
    PUT 5, 6, 5, S_SNOW
    PUT 5, 7, 5, S_JACK
    ADR x0, _stub_level
    mov w1, #5
    mov w2, #7
    mov w3, #5
    mov w4, #0
    mov w5, #NF_G
    CKCALL _boss_notify
    mov w0, #T_SNOW
    bl Lcount
    mov x19, x1
    WORD w9, Lsum, 0
    EXPECT "\what", w9, \wanted
.endm
Lt_witness:
    ENTER
    SEEN "near: told once", 7.5, 5.0, 5.5, TIF_PLAYER, 1
    ADR x9, Lsumw
    ldr x9, [x9]
    cmp x9, x19
    cset w9, eq
    EXPECT "with the golem", w9, 1
    SEEN "5.6 away: the boxes meet", 11.125, 5.0, 5.5, TIF_PLAYER, 1      ; 5.625 < 5 + 0.35 + 0.3
    SEEN "5.7 away: they do not", 11.1875, 5.0, 5.5, TIF_PLAYER, 0        ; 5.6875
    SEEN "the other way", 5.5, 5.0, -0.1875, TIF_PLAYER, 0
    SEEN "above it", 5.5, 12.0, 5.5, TIF_PLAYER, 0                        ; 5.05 + 1.9 + 5 = 11.95
    SEEN "just below that", 5.5, 11.875, 5.5, TIF_PLAYER, 1
    SEEN "not a spectator", 7.5, 5.0, 5.5, (TIF_PLAYER | TIF_SPECTATOR), 0
    ; the wither: 50 blocks. It is 0.9 wide: 0.45 + 0.3 + 50 = 50.75 from its middle, which is at 4.5
    mov w20, #0
1:  mov w0, #2
    bl Lreset
    ADR x22, Laxes
    add x23, x22, #0
    add x22, x22, #12                   ; up is y, side is x
    mov w24, #1
    mov w26, #-1
2:  mov w0, #0
    mov w1, w26
    WORD w2, Lst, S_SAND
    bl Lputat
    mov w0, #1
    mov w1, w26
    WORD w2, Lst, S_WSKULL
    bl Lputat
    add w26, w26, #1
    cmp w26, #1
    b.le 2b
    mov w0, #-1
    mov w1, #0
    WORD w2, Lst, S_SAND
    bl Lputat
    ADR x9, Lwfar
    ldr d0, [x9, w20, uxtw #3]
    fmov d1, #20.0
    fmov d2, #-2.5
    mov w0, #TIF_PLAYER
    bl Lplayer
    ADR x9, _ai_player
    ADR x10, _stub_level
    str x10, [x9, #PV_LEVEL]
    ZERO Lsum
    mov w0, #1
    mov w1, #1
    bl Lcellat
    ADR x0, _stub_level
    WORD w4, Lst, S_WSKULL
    mov w5, #NF_W
    CKCALL _boss_notify
    mov w0, #T_WITHER
    bl Lcount
    EXPECT "a wither", w0, 1
    WORD w9, Lsum, 0
    eor w9, w9, w20
    EXPECT "seen from 50.69 blocks, not from 50.81", w9, 1
    add w20, w20, #1
    cmp w20, #2
    b.lo 1b
    LEAVE
.data
.p2align 3
Lwfar: .double 55.1875, 55.3125
.text

Lt_golems:
    ENTER
    mov w0, #0                          ; also in Peaceful
    bl Lreset
    PUT 5, 5, 5, S_IRON
    PUT 5, 6, 5, S_IRON
    PUT 5, 6, 4, S_IRON
    PUT 5, 6, 6, S_IRON
    PUT 5, 7, 5, S_PUMPKIN
    ADR x0, _stub_level
    mov w1, #5
    mov w2, #7
    mov w3, #5
    CKCALL _boss_can_golem
    EXPECT "a pumpkin may go there", w0, 1
    ADR x0, _stub_level
    mov w1, #5
    mov w2, #7
    mov w3, #5
    mov w4, #0
    mov w5, #NF_G
    CKCALL _boss_notify
    mov w0, #T_GOLEM
    bl Lcount
    mov x19, x1
    EXPECT "an iron golem", w0, 1
    cbz x19, 1f
    ldr w9, [x19, #EN_DATA0+8]
    and w9, w9, #512
    EXPECT "built by a player", w9, 512
    WORD w9, Lnnew, 0
    EXPECT "after its constructor", w9, 1
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    AT5 d3, d4, d5, 5.5, 5.05, 5.5
    fcmp d0, d3
    fccmp d1, d4, #0, eq
    fccmp d2, d5, #0, eq
    cset w0, eq
    CHECK "at the foot", x19
1:  CELLIS "its blocks are gone", 5, 6, 6, S_AIR
    WORD w9, _stub_calls, 8
    EXPECT "five of them", w9, 5
    mov w0, #2
    bl Lreset
    PUT 5, 5, 5, S_SNOW
    PUT 5, 6, 5, S_SNOW
    PUT 5, 7, 5, S_JACK
    ADR x0, _stub_level
    mov w1, #5
    mov w2, #7
    mov w3, #5
    mov w4, #0
    mov w5, #NF_G
    CKCALL _boss_notify
    mov w0, #T_SNOW
    bl Lcount
    mov x19, x1
    EXPECT "a snow golem", w0, 1
    CELLIS "its snow is gone", 5, 5, 5, S_AIR
    CELLIS "its pumpkin too", 5, 7, 5, S_AIR
    PUT 5, 5, 5, S_SNOW
    PUT 5, 6, 5, S_SNOW
    ADR x0, _stub_level
    mov w1, #5
    mov w2, #7
    mov w3, #5
    CKCALL _boss_can_golem
    EXPECT "a dispenser may complete it", w0, 1
    mov w0, #2
    bl Lreset
    PUT 5, 6, 5, S_SNOW
    PUT 5, 7, 5, S_JACK
    ADR x0, _stub_level
    mov w1, #5
    mov w2, #7
    mov w3, #5
    mov w4, #0
    mov w5, #NF_G
    CKCALL _boss_notify
    mov w0, #T_SNOW
    bl Lcount
    EXPECT "not from one block", w0, 0
    LEAVE

; ---------------------------------------------------------------- the charge
; Lwither(d0-d2) -> x19 a wither that has charged, its mind made by its first tick
.macro WITHER x, y, z
    MAKE T_WITHER, \x, \y, \z
    mov x19, x0
.endm
.macro TICK
    mov x0, x19
    CKCALL _boss_wither_tick
.endm
Lt_charge:
    ENTER
    mov w0, #2
    bl Lreset
    PUT 2, 21, 0, S_STONE
    PUT 0, 24, 0, S_DIRT
    PUT -2, 20, 0, S_BEDROCK
    PUT 0, 19, 0, S_BEDROCK             ; to stand on
    WITHER 0.5, 20.0, 0.5
    mov x0, x19
    CKCALL _boss_charge
    mov w20, #0
1:  ZERO Lpuffs
    TICK
    add w20, w20, #1
    WORD w9, Lpuffs, 0
    ; three heads smoke, three clouds. At half its health or less the armour adds some
    mov w10, #6                         ; the last tick ends the charge before the cloud
    mov w11, #3
    cmp w20, #220
    csel w10, w10, w11, lo
    cmp w9, w10
    cset w0, hs
    CHECK "smoke and the cloud", x9
    cmp w20, #100
    b.ne 2f
    ldr s0, [x19, #EN_HEALTH]
    FEXPECT "ten more every half second", s0, 200.0
    ldr w9, [x19, #W_COUNT]
    EXPECT "120 to go", w9, 120
    WORD w9, Lpuffs, 0
    EXPECT "above half only six", w9, 6
2:  cmp w20, #219
    b.ne 3f
    ldr w9, [x19, #W_COUNT]
    EXPECT "one to go", w9, 1
    CELLIS "nothing broke so far", 2, 21, 0, S_STONE
    ldr s0, [x19, #EN_VEL]
    fcmp s0, #0.0
    cset w0, eq
    CHECK "it does not wander while it charges", x20
3:  cmp w20, #220
    b.lo 1b
    ldr w9, [x19, #W_COUNT]
    EXPECT "charged on tick 220", w9, 0
    CELLIS "the blast takes stone", 2, 21, 0, S_AIR
    CELLIS "and dirt", 0, 24, 0, S_AIR
    CELLIS "not bedrock", -2, 20, 0, S_BEDROCK
    ldr s0, [x19, #EN_HEALTH]
    FEXPECT "its own blast does not hurt it", s0, 300.0
    LEAVE

; ---------------------------------------------------------------- numbers
.macro ROT name, a, b, m, v
    ldr s0, 7783f
    ldr s1, 7783f+4
    ldr s2, 7783f+8
    b 7784f
    .p2align 2
7783: .float \a, \b, \m
7784:
    CKCALL _boss_rotlerp
    FEXPECT "\name", s0, \v
.endm
Lt_numbers:
    ENTER
    ROT "rotlerp -5 to -20", -5.0, -20.0, 40.0, -20.0           ; head_rotlerp_keeps_negative_angles_unwrapped
    ROT "rotlerp -5 to -100", -5.0, -100.0, 40.0, -45.0
    ROT "rotlerp 355 to 10", 355.0, 10.0, 10.0, 365.0
    ROT "rotlerp 2 to -30", 2.0, -30.0, 10.0, -8.0
    ROT "rotlerp -170 to 170", -170.0, 170.0, 10.0, -180.0
    mov w0, #2
    bl Lreset
    WITHER 0.5, 64.0, 0.5               ; head_positions_scale_with_the_wither, scale 1
    mov x0, x19
    mov w1, #0
    movi d0, #0
    CKCALL _boss_head
    AT5 d3, d4, d5, 0.5, 67.0, 0.5
    fcmp d0, d3
    fccmp d1, d4, #0, eq
    fccmp d2, d5, #0, eq
    cset w0, eq
    CHECK "the middle head", x0
    mov x0, x19                         ; cos 0 = 1: 1.3 along x
    mov w1, #1
    movi d0, #0
    CKCALL _boss_head
    AT5 d3, d4, d5, 1.8, 66.2, 0.5
    fcmp d0, d3
    fccmp d1, d4, #0, eq
    fccmp d2, d5, #0, eq
    cset w0, eq
    CHECK "the right head", x0
    mov x0, x19                         ; half a turn on: -1.3
    mov w1, #2
    movi d0, #0
    CKCALL _boss_head
    AT5 d3, d4, d5, -0.8, 66.2, 0.5
    fabd d0, d0, d3
    fabd d2, d2, d5
    fadd d0, d0, d2
    ldr d6, Leps
    fcmp d0, d6
    cset w0, mi
    CHECK "the left head", x0

    ; steer. Falling at 1: 0.6 of it is left. 10 blocks above it the target: max(-0.6, 0) + 0.3 = 0.3
    fmov d0, #-1.0
    str d0, [x19, #EN_VEL+8]
    str xzr, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+16]
    mov x0, x19
    CKCALL _boss_steer
    ldr d0, [x19, #EN_VEL+8]
    ldr d1, Lsteer
    fcmp d0, d1
    cset w0, eq
    CHECK "without a target it only sinks slower", x0
    mov w9, #1
    str w9, [x19, #W_PSET]
    str x9, [x19, #EN_TARGET]
    AT 6.5, 74.0, 8.5                   ; 6 and 8 away: 10
    str d0, [x19, #W_POINT]
    str d1, [x19, #W_POINT+8]
    str d2, [x19, #W_POINT+16]
    mov x0, x19
    CKCALL _boss_steer
    ldr d0, [x19, #EN_VEL]              ; 6 / 10 * 0.3, 8 / 10 * 0.3
    ldr d1, [x19, #EN_VEL+8]
    ldr d2, [x19, #EN_VEL+16]
    ldr d3, Lsteer+8
    ldr d4, Lsteer+16
    ldr d5, Lsteer+24
    fcmp d0, d3
    fccmp d1, d4, #0, eq
    fccmp d2, d5, #0, eq
    cset w0, eq
    CHECK "up and toward its target", x0
    ldr s0, [x19, #EN_YAW]              ; atan2(8, 6) = 53.13 degrees, less 90
    ldr s1, Lsteer+32
    fabd s0, s0, s1
    ldr s1, Lsteer+36
    fcmp s0, s1
    cset w0, mi
    CHECK "looking where it flies", x0
    LEAVE
    .p2align 3
Leps:   .double 1e-6
Lsteer: .double -0.6, 0.18, 0.3, 0.24
        .float -36.8699, 0.01

; ---------------------------------------------------------------- side heads
; Lfinds() -> w0 what the right head picks in one decision of a charged wither at (0.5, 20, 0.5)
Lfinds:
    ENTER
    WITHER 0.5, 20.0, 0.5
    TICK
    ldr w0, [x19, #W_SIDE]
    LEAVE
.macro PLAYERTEST name, at, flags, want, vis=0
    mov w0, #1
    bl Lreset
    AT \at, 20.0, 0.5
    mov w0, #\flags
    bl Lplayer
    ldr d0, 7785f
    b 7786f
    .p2align 3
7785: .double \vis
7786:
    str d0, [x9, #PV_VIS]           ; getVisibilityPercent, 0 = all of it
    bl Lfinds
    EXPECT "\name", w0, \want
.endm
Lt_side:
    ENTER
    ; side_heads_find_a_hidden_player_from_less_far
    PLAYERTEST "a plain player 18 away", 18.5, 0, -1
    PLAYERTEST "sneaking 18 away", 18.5, TIF_SNEAK, 0, 0.8
    PLAYERTEST "sneaking 15 away", 15.5, TIF_SNEAK, -1, 0.8
    PLAYERTEST "invisible 8 away", 8.5, TIF_INVISIBLE, 0, 0.07
    PLAYERTEST "invisible 1.5 away", 2.0, TIF_INVISIBLE, -1, 0.07
    PLAYERTEST "a creative one", 5.5, TIF_CREATIVE, 0
    PLAYERTEST "a spectator", 5.5, TIF_SPECTATOR, 0
    ; a_withers_side_head_does_not_pick_through_a_wall, .._spares_the_loaded_wither_friends
    mov w0, #1
    bl Lreset
    MAKE T_COW, 5.5, 20.0, 0.5
    ldr w20, [x0, #EN_ID]
    bl Lfinds
    cmp w0, w20
    cset w0, eq
    CHECK "a cow in sight", x20
    mov w0, #1
    bl Lreset
    MAKE T_ZOMBIE, 5.5, 20.0, 0.5
    bl Lfinds
    EXPECT "not a zombie", w0, 0
    mov w0, #1
    bl Lreset
    MAKE T_GOLEM, 5.5, 20.0, 0.5
    bl Lfinds
    cmp w0, #0
    cset w0, ne
    CHECK "an iron golem", x0
    mov w0, #1
    bl Lreset
    MAKE T_ITEM, 5.5, 20.0, 0.5
    bl Lfinds
    EXPECT "nothing that does not live", w0, 0
    mov w0, #1
    bl Lreset
    MAKE T_COW, 5.5, 20.0, 0.5
    mov w20, #18                        ; a wall between them
1:  mov w21, #-4
2:  ADR x0, _stub_level
    mov w1, #3
    mov w2, w20
    mov w3, w21
    WORD w4, Lst, S_BEDROCK
    mov w5, #0
    bl _lvl_set
    add w21, w21, #1
    cmp w21, #5
    b.lt 2b
    add w20, w20, #1
    cmp w20, #30
    b.lt 1b
    bl Lfinds
    EXPECT "not a cow behind a wall", w0, 0
    LEAVE

; idle_blue_skull_volleys_come_only_on_normal_and_hard: 600 ticks alone
Lt_idle:
    ENTER
    mov w20, #1
1:  mov w0, w20
    bl Lreset
    WITHER 0.5, 40.0, 0.5
    mov w21, #0
    mov w22, #0
2:  TICK
    ADR x0, _stub_level                 ; count the new skulls and take them away
    ADR x1, 5f
    ADR x2, Lshown
    str wzr, [x2]
    bl _ent_each
    WORD w9, Lshown, 0
    add w22, w22, w9
    add w21, w21, #1
    cmp w21, #600
    b.lo 2b
    cmp w20, #2
    b.hs 3f
    EXPECT "no blue skulls on easy", w22, 0
    b 4f
    ; 17 decisions of 10 to 19 ticks for each head: 170 to 323 ticks a skull, so 1 to 3 for each
3:  cmp w22, #2
    cset w9, hs
    cmp w22, #6
    cset w0, ls
    and w0, w0, w9
    CHECK "blue skulls on normal and hard", x22
4:  add w20, w20, #1
    cmp w20, #4
    b.lo 1b
    LEAVE
5:  ldr w9, [x0, #EN_TYPE]
    WORD w10, Lty, T_SKULL
    cmp w9, w10
    b.ne 6f
    ldr w9, [x0, #EN_EXTRA]
    tst w9, #FLAG_BLUE
    b.eq 6f
    ldr w9, [x1]
    add w9, w9, #1
    str w9, [x1]
    b _ent_remove
6:  ret

; the player in its sight: every head fires
Lt_fight:
    ENTER
    mov w0, #2
    bl Lreset
    AT 10.5, 20.0, 0.5
    mov w0, #0
    bl Lplayer
    WITHER 0.5, 20.0, 0.5
    mov w20, #0
1:  TICK
    add w20, w20, #1
    cmp w20, #60
    b.lo 1b
    ldr x0, [x19, #EN_TARGET]
    EXPECT "it hunts the player", w0, 1
    ldr w9, [x19, #W_PSET]
    EXPECT "and flies to it", w9, 1
    mov w0, #T_SKULL
    bl Lcount
    mov x21, x1
    ; the side heads pick on their first decision, fire on the second (10 to 19 ticks on) and rest 40 to 59;
    ; the middle one every 40 ticks after its first look
    cmp w0, #3
    cset w0, hs
    CHECK "three heads have fired", x0
    cbz x21, 9f
    ldr w9, [x21, #EN_OWNER]
    ldr w10, [x19, #EN_ID]
    cmp w9, w10
    cset w0, eq
    CHECK "the skulls are its own", x9
    ldr d0, [x21, #EN_VEL]              ; toward the middle of the player from where it is
    ldr d1, [x21, #EN_VEL+8]
    AT5 d3, d4, d5, 10.5, 20.81, 0.5
    ldr d6, [x21, #EN_POS]
    ldr d7, [x21, #EN_POS+8]
    fsub d3, d3, d6
    fsub d4, d4, d7
    fmul d0, d0, d3
    fmul d1, d1, d4
    fadd d0, d0, d1
    fcmp d0, #0.0
    cset w0, gt
    CHECK "and fly to the player", x21
    ldr d0, [x19, #EN_POS]
    ldr d1, Lhalf
    fcmp d0, d1
    cset w0, gt
    CHECK "it came nearer", x20
9:  LEAVE

; ---------------------------------------------------------------- what it breaks
Lt_smash:
    ENTER
    mov w20, #1                         ; griefing on, then off
1:  mov w0, #1
    bl Lreset
    ADR x9, _ent_g
    str w20, [x9, #G_GRIEF]
    PUT 1, 20, 0, S_STONE               ; the_wither_breaks_what_block_parts_allow, vanilla's rule
    PUT 0, 21, 0, S_DIRT
    PUT -1, 23, 1, S_STONE
    PUT 0, 20, 1, S_BEDROCK
    PUT 2, 20, 0, S_STONE               ; too far: half of 0.9 and one block, floored: 1 aside
    PUT 0, 24, 0, S_STONE               ; 3 up
    WITHER 0.5, 20.0, 0.5
    mov w9, #1
    str w9, [x19, #W_BREAK]
    TICK
    WORD w9, Lnbroke, 0
    mov w10, #3
    mul w10, w10, w20
    cmp w9, w10
    cset w0, eq
    CHECK "it breaks three blocks, none without griefing", x9
    WORD w9, _stub_calls, 8
    cmp w9, w20
    cset w0, eq
    CHECK "one sound for all", x9
    CELLIS "bedrock stays", 0, 20, 1, S_BEDROCK
    CELLIS "two aside stays", 2, 20, 0, S_STONE
    CELLIS "four up stays", 0, 24, 0, S_STONE
    subs w20, w20, #1
    b.eq 1b
    LEAVE

; ---------------------------------------------------------------- hits
; HIT name, damage, attacker register or xzr, want (1 lands), health before
.macro HIT name, dmg, who, want, hp
    mov w9, #\hp
    scvtf s0, w9
    str s0, [x19, #EN_HEALTH]
    str wzr, [x19, #EN_INVUL]
    str wzr, [x19, #EN_HURTTIME]
    mov x0, x19
    WORD w1, Ldm, \dmg
    fmov s0, #1.0
    mov x2, \who
    CKCALL _boss_wither_hurt
    mov w21, w0
    EXPECT "\name", w21, \want
    ldr s0, [x19, #EN_HEALTH]
    mov w9, #\hp
    scvtf s1, w9
    fcmp s0, s1
    cset w9, mi
    cmp w9, #\want
    cset w0, eq
    CHECK "\name: health", x9
.endm
Lt_hurt:
    ENTER
    mov w0, #2
    bl Lreset
    WITHER 0.5, 20.0, 0.5
    TICK
    str wzr, [x19, #W_IDLE]
    str wzr, [x19, #W_IDLE+4]
    ; a_wither_refuses_damage_in_wither_immune_to: drown not, generic does
    HIT "drowning", D_DROWN, xzr, 0, 150
    ldr w9, [x19, #W_BREAK]
    EXPECT "a refused hit does not wake it", w9, 0
    HIT "generic", D_GENERIC, xzr, 1, 150
    ldr w9, [x19, #W_BREAK]
    EXPECT "it will break blocks in a second", w9, 20
    ldr w9, [x19, #W_IDLE]
    EXPECT "and shoots sooner", w9, 3
    HIT "lava", D_LAVA, xzr, 0, 200
    ; only_a_powered_withers_armor_refuses_a_wind_charge, isPowered at exactly half
    HIT "an arrow at half health", D_ARROW, #1, 0, 150
    HIT "a trident at half health", D_TRIDENT, #1, 0, 150
    HIT "a wind charge at half health", D_WIND, #1, 0, 150
    HIT "something thrown at half health", D_THROWN, #1, 1, 150
    HIT "a sword at half health", D_PLAYER, #1, 1, 150
    HIT "an arrow above it", D_ARROW, #1, 1, 151
    HIT "a wind charge above it", D_WIND, #1, 1, 151
    ; shielded_from
    MAKE T_ZOMBIE, 3.5, 20.0, 0.5
    mov x20, x0
    HIT "a zombie", D_GENERIC, x20, 0, 200
    MAKE T_WITHER, 9.5, 20.0, 0.5
    mov x20, x0
    HIT "another wither", D_GENERIC, x20, 0, 200
    MAKE T_COW, 3.5, 20.0, 0.5
    mov x20, x0
    HIT "a cow", D_GENERIC, x20, 1, 200
    HIT "itself", D_GENERIC, x19, 0, 200
    mov w9, #50                         ; charging
    str w9, [x19, #W_COUNT]
    HIT "while it charges", D_GENERIC, #1, 0, 200
    HIT "the void while it charges", D_VOID, xzr, 1, 200
    LEAVE

; ---------------------------------------------------------------- death
Lt_death:
    ENTER
    mov w0, #2
    bl Lreset
    WITHER 0.5, 20.0, 0.5
    TICK
    ZERO Lndrop
    ADR x9, Lfake
    str wzr, [x9, #EN_DATA0]
    mov w9, #0x3f800000
    str w9, [x19, #EN_HEALTH]
    str wzr, [x19, #EN_INVUL]
    mov x0, x19
    WORD w1, Ldm, D_PLAYER
    fmov s0, #20.0
    mov x2, #1
    CKCALL _boss_wither_hurt
    WORD w9, Lolddead, 0
    EXPECT "the first death hook ran once", w9, 1
    WORD w9, Lndrop, 0
    EXPECT "one star", w9, 1
    CSTR x0, "minecraft:nether_star"
    bl _item_find
    WORD w9, Ldropped, 0
    cmp w0, w9
    cset w0, eq
    CHECK "it is a nether star", x9
    WORD w9, Lfake, EN_DATA0
    EXPECT "that lasts twice as long", w9, -6000
    WORD w9, Lxpsum, 0
    EXPECT "50 experience", w9, 50
    ldr x9, [x19, #EN_AI]
    cmp x9, #0
    cset w0, eq
    CHECK "its mind is free again", x9
    ; without drops
    mov w0, #2
    bl Lreset
    WITHER 0.5, 20.0, 0.5
    TICK
    ADR x9, _ent_g
    mov w10, #1
    str w10, [x9, #G_LUTRULE]
    mov w9, #0x3f800000
    str w9, [x19, #EN_HEALTH]
    mov x0, x19
    WORD w1, Ldm, D_PLAYER
    fmov s0, #20.0
    mov x2, #1
    CKCALL _boss_wither_hurt
    WORD w9, Lndrop, 0
    EXPECT "no star without drops", w9, 0

    ; a cow a wither kills: the rose stands, or falls where it cannot stand
    mov w20, #1
1:  mov w0, #2
    bl Lreset
    ADR x9, Lsurv
    str w20, [x9]
    WITHER 0.5, 20.0, 0.5
    MAKE T_COW, 7.5, 20.0, 0.5
    mov x21, x0
    mov w9, #0x3f800000
    str w9, [x21, #EN_HEALTH]
    mov x0, x21
    WORD w1, Ldm, D_GENERIC
    fmov s0, #20.0
    mov x2, x19
    CKCALL _ent_hurt
    WORD w9, Lndrop, 0
    mov w10, #1
    sub w10, w10, w20
    cmp w9, w10
    cset w0, eq
    CHECK "a rose drops only where none can stand", x9
    ADR x0, _stub_level
    mov w1, #7
    mov w2, #20
    mov w3, #0
    bl _lvl_get
    WORD w9, Lst, S_ROSE
    mul w9, w9, w20
    cmp w0, w9
    cset w0, eq
    CHECK "a rose stands where it can", x9
    subs w20, w20, #1
    b.eq 1b
    mov w9, #1
    ADR x10, Lsurv
    str w9, [x10]
    ; a cow with a mind: killed by the wither, by a skull named as the attacker, by a skull that flies into it
    mov w20, #0
4:  mov w0, #2
    bl Lreset
    WITHER -6.5, 20.0, 0.5
    MAKE T_COW, 7.5, 20.0, 0.5
    mov x21, x0
    mov w9, #0x3f800000
    str w9, [x21, #EN_HEALTH]
    ADR x1, Lcowmind
    CKCALL _ai_new
    ldr x9, [x21, #EN_AI]
    cmp x9, #0
    cset w0, ne
    CHECK "the cow has a mind", x21
    mov x22, x19
    cbz w20, 5f
    AT 6.4, 20.5, 0.5                   ; not a cell further back: a clip that starts inside the growing margin misses
    ADR x0, _stub_level
    WORD w1, Lty, T_SKULL
    ldr w2, [x19, #EN_ID]
    CKCALL _proj_new
    mov x22, x0
    cmp w20, #2
    b.eq 6f
5:  mov x0, x21
    WORD w1, Ldm, D_GENERIC
    fmov s0, #20.0
    mov x2, x22
    CKCALL _ent_hurt
    b 7f
6:  fmov d0, #1.0
    movi d1, #0
    movi d2, #0
    mov x0, x22
    CKCALL _proj_hurl
    mov w23, #60
8:  mov x0, x22
    CKCALL _proj_tick
    ldr s0, [x21, #EN_HEALTH]
    fcmp s0, #0.0
    b.ls 7f
    subs w23, w23, #1
    b.ne 8b
7:  ldr s0, [x21, #EN_HEALTH]
    fcmp s0, #0.0
    cset w0, ls
    CHECK "it died", x20
    WORD w9, Lnrose, 0
    EXPECT "a rose where a mob with a mind died", w9, 1
    cmp w20, #2                         ; the skull hurts first and explodes then: its blast may take the rose
    b.eq 9f
    CELLIS "and it stands", 7, 20, 0, S_ROSE
9:
    add w20, w20, #1
    cmp w20, #3
    b.lo 4b
    mov w0, #2                          ; the player's kill leaves none
    bl Lreset
    MAKE T_COW, 7.5, 20.0, 0.5
    mov w9, #0x3f800000
    str w9, [x0, #EN_HEALTH]
    WORD w1, Ldm, D_PLAYER
    fmov s0, #20.0
    mov x2, #1
    CKCALL _ent_hurt
    CELLIS "no rose after the player's kill", 7, 20, 0, S_AIR
    LEAVE

.section __DATA,__const
.p2align 3
Lcowmind: .quad 0, 0                    ; SP: no goals, everything the default
    .space 192 - 16
.text
; ---------------------------------------------------------------- saving, bars, init
Lt_save:
    ENTER
    mov w0, #2
    bl Lreset
    WITHER 0.5, 20.0, 0.5
    mov w9, #137
    str w9, [x19, #W_COUNT]
    ADR x0, Lnw
    CKCALL _nbtw_init
    ADR x0, Lnw
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x19
    ADR x1, Lnw
    CKCALL _boss_wither_write
    ADR x0, Lnw
    bl _nbtw_end
    ADR x9, Lnw
    ldr x1, [x9]
    ldr x2, [x9, #8]
    ADR x0, Lnv
    bl _nbtr_root
    CHECK "the wither's compound", #0
    WITHER 0.5, 30.0, 0.5
    mov x0, x19
    ADR x1, Lnv
    CKCALL _boss_wither_read
    ldr w9, [x19, #W_COUNT]
    EXPECT "the charge is saved", w9, 137
    TICK
    ldr w9, [x19, #W_COUNT]
    EXPECT "and goes on", w9, 136
    ADR x0, Lnw
    bl _nbtw_free
    LEAVE

; Lseat(): the parts of _boss_seat and Lother_seat change places
Lseat:
    ENTER
    GOT x19, _boss_seat
    ADR x20, Lother_seat
1:  ldp x9, x10, [x19], #16
    cbz x9, 9f
2:  ldrb w11, [x9]
    ldrb w12, [x20]
    strb w12, [x9], #1
    strb w11, [x20], #1
    subs x10, x10, #1
    b.ne 2b
    b 1b
9:  LEAVE
Lg_show:                            ; what serve.s would send
    COUNT Lgshow
    str w4, [x16, #4]
    ret
Lg_gone:
    COUNT Lggone
    ret
.macro BARS
    ADR x0, _stub_level
    ADR x1, Lpl
    mov w2, #12
    CKCALL _boss_bars
.endm
.macro BARTICK
    ADR x0, _stub_level
    ADR x1, Lpl
    mov w2, #12
    CKCALL _boss_tick
.endm
Lt_bar:
    ENTER
    mov w0, #2
    bl Lreset
    ADR x9, Lpl
    AT 0.5, 20.0, 0.5
    stp d0, d1, [x9]
    str d2, [x9, #16]
    CKCALL _boss_flags
    EXPECT "no bar, no dark sky", w0, 0
    WITHER 160.5, 20.0, 0.5             ; ten chunks
    BARTICK
    WORD w9, Lnbar, 0
    EXPECT "a bar ten chunks away", w9, 1
    WORD w9, Lbarp, 0
    fmov s0, w9
    FEXPECT "full", s0, 1.0
    CKCALL _boss_flags
    EXPECT "the sky darkens", w0, 1
    BARTICK
    WORD w9, Lnbar, 0
    EXPECT "nothing new, nothing sent", w9, 1
    mov w9, #55                         ; 1 - 55 / 220
    str w9, [x19, #W_COUNT]
    BARTICK
    WORD w9, Lbarp, 0
    fmov s0, w9
    FEXPECT "it fills while it charges", s0, 0.75
    str wzr, [x19, #W_COUNT]
    mov w9, #75
    scvtf s0, w9
    str s0, [x19, #EN_HEALTH]
    BARTICK
    WORD w9, Lbarp, 0
    fmov s0, w9
    FEXPECT "then its health", s0, 0.25
    ; a name tag: asked for every 20 ticks, the text with its codes as it is
    ADR x9, Lct
    CSTR x10, "\302\247cRed"
    str x10, [x9]
    mov w24, #20
77: BARTICK
    subs w24, w24, #1
    b.ne 77b
    ADR x9, Lbartxt
    ldr x9, [x9]
    ADR x10, Lct
    ldr x10, [x10]
    cmp x9, x10
    cset w9, eq
    EXPECT "its own name with its color", w9, 1
    ADR x9, Lct
    str xzr, [x9]
    mov w24, #20
78: BARTICK
    subs w24, w24, #1
    b.ne 78b
    ADR x9, Lbartxt
    ldr x0, [x9]
    ldrb w9, [x0]
    cmp w9, #0xc2
    cset w9, ne
    EXPECT "without one the type's", w9, 1
    ; another player's turn: their bars go to them, and this screen hears nothing
    ZERO Lnbar
    ZERO Lngone
    bl Lseat
    ADR x9, _boss_bar_fn
    ADR x10, Lg_show
    ADR x11, Lg_gone
    stp x10, x11, [x9]
    CKCALL _boss_flags
    EXPECT "a new player has no bar", w0, 0
    BARS
    BARS
    WORD w9, Lgshow, 0
    EXPECT "they are told once", w9, 1
    WORD w9, Lgshow, 4
    EXPECT "that it darkens the sky", w9, 1
    ADR x9, Lpl
    ldr d0, [x9]
    str d0, [x9, #16]                   ; far away: kept in z, which is the same
    MOV64 x10, 0x40c3880000000000       ; 10000
    str x10, [x9]
    BARS
    WORD w9, Lggone, 0
    EXPECT "too far for them", w9, 1
    ADR x9, Lpl
    ldr d0, [x9, #16]
    str d0, [x9]
    ADR x9, _boss_bar_fn
    stp xzr, xzr, [x9]
    bl Lseat
    CKCALL _boss_flags
    EXPECT "the first one's bar is as it was", w0, 1
    BARTICK
    WORD w9, Lnbar, 0
    EXPECT "nothing is said again", w9, 0
    WORD w9, Lngone, 0
    EXPECT "and nothing went", w9, 0
    ldr d0, [x19, #EN_POS]
    fmov d1, #1.0
    fadd d0, d0, d1
    str d0, [x19, #EN_POS]
    BARTICK
    WORD w9, Lngone, 0
    EXPECT "gone beyond", w9, 1
    CKCALL _boss_flags
    EXPECT "and the sky is bright", w0, 0
    str xzr, [x19, #EN_POS]
    BARTICK
    mov x0, x19
    bl _ent_remove
    BARTICK
    WORD w9, Lngone, 0
    EXPECT "gone with the wither", w9, 2
    WITHER 0.5, 20.0, 0.5
    BARTICK
    CKCALL _boss_leave
    WORD w9, Lngone, 0
    EXPECT "gone with the world", w9, 3
    CKCALL _boss_flags
    EXPECT "nothing is left of it", w0, 0
    LEAVE

; ---------------------------------------------------------------- the snow golem (golem.rs)
.macro STICK
    mov x0, x19
    CKCALL _boss_snow_tick
.endm
; Lfloor(): stone under everything around 0, 20, 0
Lfloor:
    ENTER
    mov w19, #-4
1:  mov w20, #-4
2:  ADR x0, _stub_level
    mov w1, w19
    mov w2, #19
    mov w3, w20
    WORD w4, Lst, S_STONE
    mov w5, #0
    bl _lvl_set
    add w20, w20, #1
    cmp w20, #4
    b.le 2b
    add w19, w19, #1
    cmp w19, #4
    b.le 1b
    LEAVE
; Lwarm(w0 1 = a biome warmer than 1, 0 = one at most as warm) -> w0 found; into Lbiome
Lwarm:
    ENTER 16
    mov w19, w0
    mov w0, #SEC_BIOMES
    mov x1, sp
    bl _pack_sec
    ldr w10, [sp]
    mov w9, #0
1:  cmp w9, w10
    b.hs 8f
    add x11, x0, x9, lsl #6
    ldr s0, [x11, #BI_TEMP]
    fmov s1, #1.0
    fcmp s0, s1
    cset w12, gt
    cmp w12, w19
    b.eq 2f
    add w9, w9, #1
    b 1b
2:  ADR x10, Lbiome
    str w9, [x10]
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
Lt_snow:
    ENTER 48
    ; the trail: it stands on the corner of four cells
    mov w0, #2
    bl Lreset
    bl Lfloor
    mov w0, #0
    bl Lwarm
    CHECK "a cool biome", #0
    ADR x9, Lsurv
    mov w10, #1
    str w10, [x9]
    MAKE T_SNOW, 1.0, 20.0, 1.0
    mov x19, x0
    GEZERO
    STICK
    WORD w22, Lst, S_LAYER
    GECOUNT "four layers are heard", GE_block_place, 4
    GEIS "the first at the middle of its block, by the golem", 0, GE_block_place, x19, w22, 0.5, 20.5, 0.5
    GEIS "and the last", 3, GE_block_place, x19, w22, 1.5, 20.5, 1.5
    CELLIS "snow behind it", 0, 20, 0, S_LAYER
    CELLIS "beside it", 1, 20, 0, S_LAYER
    CELLIS "and there", 0, 20, 1, S_LAYER
    CELLIS "under it", 1, 20, 1, S_LAYER
    CELLIS "no farther", 2, 20, 1, S_AIR
    ldr s0, [x19, #EN_HEALTH]
    FEXPECT "it does not melt", s0, 4.0
    ; none with the rule off, none where a layer can not lie, none in another block
    mov w0, #2
    bl Lreset
    bl Lfloor
    ADR x9, _ent_g
    str wzr, [x9, #G_GRIEF]
    MAKE T_SNOW, 1.5, 20.0, 1.5
    mov x19, x0
    GEZERO
    STICK
    GECOUNT "nothing to hear without a trail", GE_block_place, 0
    CELLIS "no trail without mob griefing", 1, 20, 1, S_AIR
    ADR x9, _ent_g
    mov w10, #1
    str w10, [x9, #G_GRIEF]
    ZERO Lsurv
    STICK
    CELLIS "none where snow can not lie", 1, 20, 1, S_AIR
    ADR x9, Lsurv
    mov w10, #1
    str w10, [x9]
    STICK
    CELLIS "but then", 1, 20, 1, S_LAYER
    CELLIS "one cell only", 0, 20, 1, S_AIR
    PUT 1, 20, 1, S_ROSE
    STICK
    CELLIS "not in place of a flower", 1, 20, 1, S_ROSE
    ; melting
    mov w0, #1
    bl Lwarm
    CHECK "a hot biome", #0
    mov w20, #0
1:  STICK
    add w20, w20, #1
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    b.ls 2f
    cmp w20, #200
    b.lo 1b
2:  ; 4 health, a point at once and one each time the cooldown of 20 is down to 10
    EXPECT "it melts in the 31st tick", w20, 31
    mov w0, #0
    bl Lwarm
    mov w0, #2
    bl Lreset
    bl Lfloor
    ADR x9, _stub_level
    mov w10, #1
    str w10, [x9, #LVL_DIM]
    MAKE T_SNOW, 1.5, 20.0, 1.5
    mov x19, x0
    STICK
    ADR x9, _stub_level
    str wzr, [x9, #LVL_DIM]
    ldr s0, [x19, #EN_HEALTH]
    FEXPECT "and in the Nether", s0, 3.0
    ; its fight
    mov w0, #2
    bl Lreset
    bl Lfloor
    MAKE T_ZOMBIE, 1.5, 20.0, -3.5
    mov x21, x0
    MAKE T_COW, 2.5, 20.0, 2.5
    MAKE T_SNOW, 1.5, 20.0, 1.5
    mov x19, x0
    mov w20, #0
3:  STICK
    mov w0, #T_BALL
    bl Lcount
    mov x22, x1
    cbnz w0, 4f
    add w20, w20, #1
    cmp w20, #400
    b.lo 3b
4:  EXPECT "a snowball", w0, 1
    cbz x22, 9f
    ldr w9, [x22, #EN_OWNER]
    ldr w10, [x19, #EN_ID]
    cmp w9, w10
    cset w0, eq
    CHECK "it is the golem's", x9
    mov x0, x19
    bl _ai_target
    cmp x0, x21
    cset w0, eq
    CHECK "at the zombie, not the cow", x0
    ; speed 1.6, spread 12: each component off by at most 12 * 0.0172275, in units of the speed
    ldp d0, d1, [x22, #EN_VEL]
    ldr d2, [x22, #EN_VEL+16]
    fmul d3, d0, d0
    fmul d4, d1, d1
    fmul d5, d2, d2
    fadd d3, d3, d4
    fadd d3, d3, d5
    fsqrt d3, d3
    fmov d4, #1.0
    fcmp d3, d4
    cset w9, gt
    fmov d4, #2.25
    fcmp d3, d4
    cset w0, mi
    and w0, w0, w9
    CHECK "about as fast as it should", #0
    fcmp d2, #0.0
    cset w0, mi
    CHECK "towards it", #0
    ldr d0, [x22, #EN_POS+8]
    ldr d1, [x19, #EN_POS+8]
    fsub d0, d0, d1
    AT5 d3, d4, d5, 1.55, 1.65, 0       ; eyes at 1.7, less 0.1
    fcmp d0, d3
    fccmp d0, d4, #0, gt
    cset w0, mi
    CHECK "from below its eyes", #0
    ; shears
9:  mov w0, #2
    bl Lreset
    GEZERO
    MAKE T_SNOW, 1.5, 20.0, 1.5
    mov x19, x0
    CSTR x0, "minecraft:shears"
    bl _item_find
    add x9, sp, #0
    mov w10, #1
    stp w0, w10, [x9]
    stp xzr, xzr, [x9, #8]
    str xzr, [x9, #24]
    CSTR x0, "minecraft:carved_pumpkin"
    bl _item_find
    ADR x9, Lpump
    str w0, [x9]
    mov w23, w0
    MAKE T_COW, 2.5, 20.0, 2.5
    mov x1, sp
    mov w2, #0
    CKCALL _boss_interact
    EXPECT "a cow is not for them", w0, 0
    str wzr, [sp, #4]
    mov x0, x19
    mov x1, sp
    mov w2, #0
    CKCALL _boss_interact
    EXPECT "nor is an empty hand for a golem", w0, 0
    GECOUNT "neither is heard", GE_shear, 0
    mov w9, #1
    str w9, [sp, #4]
    mov x0, x19
    mov x1, sp
    mov w2, #0
    CKCALL _boss_interact
    EXPECT "shears take its pumpkin", w0, 1
    GECOUNT "that is heard once", GE_shear, 1
    GEIS "where it stands, by the player", 0, GE_shear, #1, #-1, 1.5, 20.0, 1.5
    WORD w9, Ldropped, 0
    cmp w9, w23
    cset w0, eq
    CHECK "a carved pumpkin falls", x9
    ldr w9, [sp, #SK_DAMAGE]
    EXPECT "they wear", w9, 1
    ldr w9, [x19, #EN_DATA0+36]
    EXPECT "the model has none", w9, 2048
    mov x0, x19
    mov x1, sp
    mov w2, #0
    CKCALL _boss_interact
    EXPECT "only once", w0, 0
    WORD w9, Lndrop, 0
    EXPECT "one pumpkin", w9, 1
    ; saved
    ADR x20, Lnw
    mov x0, x20
    bl _nbtw_init
    mov x0, x20
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x19
    mov x1, x20
    CKCALL _boss_snow_write
    mov x0, x20
    bl _nbtw_end
    ldp x1, x2, [x20]
    ADR x0, Lnv
    bl _nbtr_root
    CHECK "a compound", #0
    MAKE T_SNOW, 5.5, 20.0, 1.5
    mov x21, x0
    ADR x1, Lnv
    CKCALL _boss_snow_read
    ldr w9, [x21, #EN_DATA0+36]
    EXPECT "sheared after loading", w9, 2048
    mov x0, x20
    bl _nbtw_free
    mov x0, x20
    bl _nbtw_init
    mov x0, x20
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x20
    bl _nbtw_end
    ldp x1, x2, [x20]
    ADR x0, Lnv
    bl _nbtr_root
    mov x0, x21
    ADR x1, Lnv
    CKCALL _boss_snow_read
    ldr w9, [x21, #EN_DATA0+36]
    EXPECT "with it when nothing is said", w9, 0
    LEAVE

; ---------------------------------------------------------------- a player's death and head
.macro HEAD item, who, what
    CSTR x0, "minecraft:\item"
    bl _item_find
    CKCALL _boss_head_type
    mov w19, w0
    CSTR x0, "minecraft:\who"
    bl _ent_find
    add w0, w0, #1
    cmp w0, w19
    cset w0, eq
    CHECK "\what", x19
.endm
Lt_player:
    ENTER 32
    HEAD skeleton_skull, skeleton, "a skull fools skeletons"
    HEAD zombie_head, zombie, "a zombie's head"
    HEAD creeper_head, creeper, "a creeper's"
    HEAD piglin_head, piglin, "a piglin's"
    CSTR x0, "minecraft:wither_skeleton_skull"
    bl _item_find
    CKCALL _boss_head_type
    EXPECT "a wither skeleton's fools nobody", w0, 0
    mov w0, #0
    CKCALL _boss_head_type
    EXPECT "nor does nothing", w0, 0
    mov w0, #2
    bl Lreset
    AT 5.5, 20.0, 5.5
    stp d0, d1, [sp]
    str d2, [sp, #16]
    WITHER 0.5, 25.0, 0.5
    ADR x9, _passive_owner
    stp xzr, xzr, [x9]
    ADR x0, _stub_level
    mov x1, sp
    CKCALL _boss_player_died
    WORD w9, Lnrose, 0
    WORD w10, Lndrop, 0
    add w9, w9, w10
    EXPECT "no rose when nobody did it", w9, 0
    ADR x9, _passive_owner
    ldr w10, [x19, #EN_ID]
    str x19, [x9]
    str w10, [x9, #8]
    ADR x0, _stub_level
    mov x1, sp
    CKCALL _boss_player_died
    CELLIS "a rose where a wither killed the player", 5, 20, 5, S_ROSE
    ADR x0, _stub_level                 ; the cell is taken now
    mov x1, sp
    CKCALL _boss_player_died
    WORD w9, Lndrop, 0
    EXPECT "the next death is not the wither's", w9, 0
    ADR x9, _passive_owner
    ldr w10, [x19, #EN_ID]
    str x19, [x9]
    str w10, [x9, #8]
    ADR x0, _stub_level
    mov x1, sp
    CKCALL _boss_player_died
    WORD w9, Lndrop, 0
    EXPECT "else it falls", w9, 1
    ADR x9, _passive_owner
    str x19, [x9]
    CKCALL _boss_leave
    ADR x9, _passive_owner
    ldr x9, [x9]
    EXPECT "nor does the next world remember it", w9, 0
    MAKE T_ZOMBIE, 0.5, 20.0, 0.5
    ADR x9, _passive_owner
    ldr w10, [x0, #EN_ID]
    str x0, [x9]
    str w10, [x9, #8]
    ADR x0, _stub_level
    mov x1, sp
    CKCALL _boss_player_died
    WORD w9, Lndrop, 0
    EXPECT "none from a zombie", w9, 1
    ; who hurt the player
    ZERO Lnhurtby
    ADR x9, _passive_owner
    stp xzr, xzr, [x9]
    ADR x20, _vit_hooks
    ldr x9, [x20]
    WORD w0, Ldm, D_GENERIC
    fmov s0, #1.0
    mov x1, x19
    mov x2, #0
    CKCALL _t_hit
    ADR x9, Lhurtby
    ldr x9, [x9]
    cmp x9, x19
    cset w0, eq
    CHECK "it is remembered", x0
    mov w0, #0
    fmov s0, #1.0
    mov x1, #1
    mov x2, #0
    CKCALL _t_hit
    mov w0, #0
    fmov s0, #1.0
    mov x1, #0
    mov x2, #0
    CKCALL _t_hit
    WORD w9, Lnhurtby, 0
    EXPECT "nobody and oneself are not", w9, 1
    LEAVE
; what vitals.s does for a hit
FN _t_hit
    ADR x5, _stub_level
    ADR x9, _vit_hooks
    ldr x9, [x9]
    br x9

.globl _main
_main:
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    mov w1, #4
    bl _access
    cbz w0, 1f
    CSTR x0, "SKIP boss: no build/pack/26.4.1.pack\n"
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
    STATE S_SAND, "soul_sand"
    STATE S_SOIL, "soul_soil"
    STATE S_SKULL, "wither_skeleton_skull"
    STATE S_WSKULL, "wither_skeleton_wall_skull"
    STATE S_STONE, "stone"
    STATE S_DIRT, "dirt"
    STATE S_BEDROCK, "bedrock"
    STATE S_IRON, "iron_block"
    STATE S_SNOW, "snow_block"
    STATE S_PUMPKIN, "carved_pumpkin"
    STATE S_JACK, "jack_o_lantern"
    STATE S_ROSE, "wither_rose"
    STATE S_LAYER, "snow"
    TYPE T_WITHER, "wither"
    TYPE T_COW, "cow"
    TYPE T_ZOMBIE, "zombie"
    TYPE T_GOLEM, "iron_golem"
    TYPE T_SNOW, "snow_golem"
    TYPE T_SKULL, "wither_skull"
    TYPE T_ITEM, "item"
    TYPE T_WIND, "wind_charge"
    TYPE T_BALL, "snowball"
    DMG D_GENERIC, "generic"
    DMG D_DROWN, "drown"
    DMG D_ARROW, "arrow"
    DMG D_TRIDENT, "trident"
    DMG D_WIND, "wind_charge"
    DMG D_THROWN, "thrown"
    DMG D_VOID, "out_of_world"
    DMG D_LAVA, "lava"
    DMG D_PLAYER, "player_attack"
    ADR x9, _blk_fx                     ; hooks of others, there before
    ADR x10, Lothernotify
    str x10, [x9, #8*FX_NOTIFY]
    ADR x9, _ent_g
    ADR x10, Lotherdeath
    str x10, [x9, #G_DEATHHOOK]
    ADR x9, _boss_hurt_by_fn
    ADR x10, Lhurt_by
    str x10, [x9]
    CKCALL _boss_init
    CKCALL _boss_init                   ; a second time changes nothing: a loop would never end
    bl Lt_shape
    bl Lt_refuse
    bl Lt_golems
    bl Lt_witness
    bl Lt_snow
    bl Lt_player
    bl Lt_charge
    bl Lt_numbers
    bl Lt_side
    bl Lt_idle
    bl Lt_fight
    bl Lt_smash
    bl Lt_hurt
    bl Lt_death
    bl Lt_save
    bl Lt_bar
    CSTR x0, "boss"
    bl _t_done
    LEAVE
