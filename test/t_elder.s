; Tests of src/elder.s against stand-ins; no pack. build/t_elder/unit.sh builds it.
; Expected values: Horizon's mobs/guardian.rs elder_home_tests, mobs/goals.rs within_home_tests, and the numbers of
; elder_server_ai_step and elder_curse_player (1200 ticks, 50 blocks, 6000 ticks of level 2, 1199).
.include "test.inc"
.include "parity.inc"
.set AI_DEFS_ONLY, 1
.include "../aicore.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.data
.p2align 3
.globl _ent_g, _sb_me, _pt_simple
_pt_simple: .quad 0
_ent_g:  .space 1024
_sb_me:  .asciz "Player"
.p2align 3
Lteam:   .quad 0, 0
Lnsound: .long 0
Lnpt:    .long 0
Lneff:   .long 0
Lto:     .long 0, 0
.p2align 3
Lasked:  .double 0, 0, 0, 0             ; what _ai_rand_towards was asked: to, angle
Lwent:   .double 0, 0, 0, 0
Leff:    .space EI_SIZE
.p2align 4
Len:     .space EN_SIZE
Lai:     .space 8192
Lpl:     .space PL_SIZE
Lvt:     .space VT_SIZE
Lnw:     .space 64
Lroot:   .space 48
.text
.macro COUNT sym
    ADR x16, \sym
    ldr w17, [x16]
    add w17, w17, #1
    str w17, [x16]
.endm
FN _eff_find
    mov w0, #4
    ret
FN _snd_find
    mov w0, #77
    ret
FN _entsave_register_named
FN _hostile_nbt_read
FN _hostile_nbt_write
    ret
FN _pt_type
    mov w0, #5
    ret
FN _pt_add
    cmp w0, #5
    b.ne 1f
    COUNT Lnpt
1:  ret
FN _lvl_sound
    cmp w1, #77
    b.ne 1f
    COUNT Lnsound
1:  ret
FN _sb_who
    ret
FN _sb_team_of
    ADR x9, _sb_me
    cmp x0, x9
    ADR x10, Lteam
    ldp x11, x12, [x10]
    csel x0, x12, x11, eq
    ret
FN _vit_effect_add
    ldr q0, [x1]
    ADR x9, Leff
    str q0, [x9]
    COUNT Lneff
    mov w0, #1
    ret
FN _ai_rand_towards
    ADR x9, Lasked
    ldp q1, q2, [x3]
    str q1, [x9]
    str d2, [x9, #16]
    str d0, [x9, #24]
    ADR x9, Lto
    stp w1, w2, [x9]
    mov w0, #1
    ret
FN _nav_done
    mov w0, #0
    ret
FN _nav_move_to
    ADR x9, Lwent
    stp d0, d1, [x9]
    stp d2, d3, [x9, #16]
    mov w0, #1
    ret
.macro WORD w, base, off=0
    ADR x16, \base
    ldr \w, [x16, #\off]
.endm
.macro EXPECT name, r, v
    mov w10, \r
    MOV32 w9, \v
    cmp w10, w9
    cset w0, eq
    CHECK "\name", x10
.endm
.macro FEXPECT name, sym, off, v
    ADR x9, \sym
    ldr d0, [x9, #\off]
    ldr d1, 7780f
    b 7781f
    .p2align 3
7780: .double \v
7781: fcmp d0, d1
    cset w0, eq
    CHECK "\name", x0
.endm
.macro PLACE sym, off, x, y, z
    ADR x9, \sym
    ldr d0, 7780f
    ldr d1, 7780f + 8
    ldr d2, 7780f + 16
    b 7781f
    .p2align 3
7780: .double \x, \y, \z
7781: str d0, [x9, #\off]
    str d1, [x9, #\off+8]
    str d2, [x9, #\off+16]
.endm
; a new one at 10.7, 64.2, -20.9 with id 1200 and age 0; the player four blocks away in survival. x19 EN*, x20 AI*
Lreset:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, Len
    mov w1, #EN_SIZE
    bl _bzero
    ADR x0, Lvt
    mov w1, #VT_SIZE
    bl _bzero
    ADR x19, Len
    ADR x20, Lai
    str x20, [x19, #EN_AI]
    mov w9, #-1
    str w9, [x20, #AI_HOMER]
    mov w9, #1200
    str w9, [x19, #EN_ID]
    ADR x9, _ent_g
    ADR x10, Lpl
    ADR x11, Lvt
    stp x10, x11, [x9, #G_PLAYER]
    str xzr, [x9, #G_PLEVEL]
    str wzr, [x10, #PL_MODE]
    mov w12, #0x41a00000
    str w12, [x11, #VT_HEALTH]
    PLACE Len, EN_POS, 10.7, 64.2, -20.9
    PLACE Lpl, PL_POS, 14.7, 64.2, -20.9
    ADR x9, Lteam
    stp xzr, xzr, [x9]
    ADR x9, Lnsound
    str xzr, [x9]
    str wzr, [x9, #8]
    ldp x29, x30, [sp], #16
    ret
.macro THINK
    mov x0, x19
    mov x1, x20
    CKCALL _elder_custom
.endm
.macro CURSED name, n
    THINK
    WORD w9, Lneff
    EXPECT "\name", w9, \n
.endm
.macro ACTIVE amp, dur                  ; the player has it already
    ADR x9, Lvt
    mov w10, #1
    str w10, [x9, #VT_NEFF]
    add x9, x9, #VT_EFF
    mov w10, #4
    mov w11, #\amp
    stp w10, w11, [x9]
    MOV32 w10, \dur
    str w10, [x9, #EI_DUR]
.endm
Lt_curse:
    ENTER
    bl Lreset
    CURSED "its minute", 1
    WORD w9, Leff, EI_AMP
    EXPECT "level three", w9, 2
    WORD w9, Leff, EI_DUR
    EXPECT "five minutes", w9, 6000
    WORD w9, Leff, EI_FLAGS
    EXPECT "seen, with an icon", w9, 6
    WORD w9, Lnsound
    EXPECT "its cry", w9, 1
    WORD w9, Lnpt
    EXPECT "the apparition", w9, 1
    mov w9, #1
    str w9, [x19, #EN_AGE]
    CURSED "not the next tick", 1
    MOV32 w9, 1199
    str w9, [x19, #EN_AGE]
    CURSED "nor the one before", 1
    MOV32 w9, 1200
    str w9, [x19, #EN_AGE]
    CURSED "but a minute later", 2
    bl Lreset
    mov w9, #PF_SILENT
    str w9, [x19, #E_PF]
    CURSED "a silent one", 1
    WORD w9, Lnsound
    EXPECT "without the cry", w9, 0
    WORD w9, Lnpt
    EXPECT "but seen", w9, 1
    bl Lreset
    PLACE Lpl, PL_POS, 60.7, 64.2, -20.9
    CURSED "fifty blocks away", 0
    PLACE Lpl, PL_POS, 60.6, 64.2, -20.9
    CURSED "a bit nearer", 1
    bl Lreset
    ADR x9, Lpl
    mov w10, #GM_CREATIVE
    str w10, [x9, #PL_MODE]
    CURSED "creative", 0
    ADR x9, Lpl
    mov w10, #GM_ADVENTURE
    str w10, [x9, #PL_MODE]
    CURSED "adventure", 1
    bl Lreset
    ADR x9, Lvt
    str wzr, [x9, #VT_HEALTH]
    CURSED "the dead", 0
    bl Lreset
    mov w9, #8
    ADR x10, Lteam
    stp x9, x9, [x10]
    CURSED "its own team", 0
    ADR x10, Lteam
    str xzr, [x10, #8]
    CURSED "only it has a team", 1
    bl Lreset
    ACTIVE 2, 1200
    CURSED "cursed for more than a minute", 0
    ACTIVE 2, -1
    CURSED "cursed for ever", 0
    ACTIVE 2, 1199
    CURSED "it ends within the minute", 1
    ACTIVE 1, 6000
    CURSED "a weaker one", 2
    LEAVE
.macro HOME name, x, y, z, r
    ldr w9, [x20, #AI_HOME]
    EXPECT "\name x", w9, \x
    ldr w9, [x20, #AI_HOME+4]
    EXPECT "\name y", w9, \y
    ldr w9, [x20, #AI_HOME+8]
    EXPECT "\name z", w9, \z
    ldr w9, [x20, #AI_HOMER]
    EXPECT "\name radius", w9, \r
.endm
.macro USE name, v
    mov x0, x19
    mov x1, x20
    ADR x2, Lwent
    CKCALL _elder_home_use
    EXPECT "\name", w0, \v
.endm
Lt_home:
    ENTER
    bl Lreset
    THINK
    HOME "where it stands", 10, 64, -21, 16
    USE "at home", 0
    PLACE Len, EN_POS, 25.9, 64.0, -20.5
    USE "15 blocks off", 0
    PLACE Len, EN_POS, 26.0, 64.0, -20.5
    USE "16 blocks off", 1
    FEXPECT "to the middle of its block x", Lasked, 0, 10.5
    FEXPECT "y", Lasked, 8, 64.0
    FEXPECT "z", Lasked, 16, -20.5
    FEXPECT "within a quarter turn", Lasked, 24, 1.5707963267948966
    WORD w9, Lto
    EXPECT "16 wide", w9, 16
    WORD w9, Lto, 4
    EXPECT "7 high", w9, 7
    THINK
    HOME "it keeps it", 10, 64, -21, 16
    mov x0, x19
    CKCALL _elder_home_cont
    EXPECT "until it is there", w0, 1
    mov x0, x19
    mov x1, x20
    ADR x2, Lasked
    CKCALL _elder_home_start
    FEXPECT "it goes there", Lwent, 0, 10.5
    FEXPECT "at its speed", Lwent, 24, 1.0
    LEAVE
; a compound with home_radius and home_pos as _elder_write makes it, read into another
Lt_save:
    ENTER
    bl Lreset
    mov w9, #100
    mov w10, #50
    stp w9, w10, [x20, #AI_HOME]
    mov w9, #-100
    str w9, [x20, #AI_HOME+8]
    mov w9, #24
    str w9, [x20, #AI_HOMER]
    bl Lround
    HOME "saved", 100, 50, -100, 24
    THINK
    HOME "kept", 100, 50, -100, 24
    mov w9, #-1
    str w9, [x20, #AI_HOMER]
    bl Lround
    ldr w9, [x20, #AI_HOMER]
    EXPECT "none saved, none read", w9, -1
    LEAVE
Lround:
    ENTER
    ADR x0, Lnw
    bl _nbtw_init
    ADR x0, Lnw
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x19
    ADR x1, Lnw
    CKCALL _elder_write
    ADR x0, Lnw
    bl _nbtw_end
    ADR x9, Lnw
    ldp x1, x2, [x9]
    ADR x0, Lroot
    bl _nbtr_root
    EXPECT "it can be read", w0, 1
    mov w9, #-1
    str w9, [x20, #AI_HOMER]
    str xzr, [x20, #AI_HOME]
    str wzr, [x20, #AI_HOME+8]
    mov x0, x19
    ADR x1, Lroot
    CKCALL _elder_read
    LEAVE
.globl _main
_main:
    ENTER
    CKCALL _elder_init
    bl Lt_curse
    bl Lt_home
    bl Lt_save
    CSTR x0, "elder"
    bl _t_done
    LEAVE
