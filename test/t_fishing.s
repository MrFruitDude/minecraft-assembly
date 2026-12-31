; Fishing. test/fixtures/fishing.bin holds casts, catches and whole lives of hooks that Horizon's own functions worked out
; (test/fishing_oracle.rs): place, speed, random and every counter are compared bit for bit each tick, and what is heard and
; seen as one number. Then the click of the rod with what it calls, counted by test/stub_fish.s.
;   TN=fishing tools/t.sh fishing entity explode player ray blocks jmath rng nbt json pack ../test/stub_fish
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.include "test.inc"
.include "fish.inc"
.include "ge.inc"
DCONSTS
.set XC_PLAYER, 32
.set XP_WIDTH, 24
.set XP_FLAGS, 36
.set XP_VT, 40
.set XP_PUSH, 48
.set LC_POS, 8
.set LC_LUCK, 56
.set LC_FLAGS, 72

; a cast, a catch and a scene of the fixture
.set CA_EYE, 8
.set CA_YAW, 32
.set CA_PLACE, 40
.set CA_RNG, 88
.set CA_SIZE, 96
.set RE_HOOK, 8
.set RE_OWNER, 32
.set RE_FLY, 56
.set RE_PULL, 80
.set RE_XP, 104
.set RE_AFTER, 120
.set RE_SIZE, 128
.set SC_NFILL, 0
.set SC_NTARGET, 4
.set SC_TICKS, 8
.set SC_WHAT, 12                    ; 1 a server's hook, 2 a guest's
.set SC_OWNER, 16
.set SC_BORDER, 40
.set SC_HASBORDER, 72
.set SC_LIGHT, 76
.set SC_RAIN, 80
.set SC_RIDES, 84
.set SC_TIME, 88
.set SC_RNG, 96
.set SC_UUID, 104
.set SC_POS, 112
.set SC_VEL, 136
.set SC_STATE, 160                  ; state, nibble, lured, wait, angle, lure, age, ground, out, open, left, life
.set SC_SIZE, 208
.set FI_SIZE, 32
.set TA_WHAT, 0
.set TA_ON, 4
.set TA_GONE, 8
.set TA_POS, 16
.set TA_WAY, 40
.set TA_SIZE, 64
.set TK_POS, 0
.set TK_VEL, 24
.set TK_RNG, 48
.set TK_SEEN, 56
.set TK_HEARD, 64
.set TK_ALIVE, 72                   ; then state, ground, nibble, lured, wait, angle, out, open, left, life, whom it holds
.set TK_SIZE, 120
.set ME, 900
.set T_LOCAL, 8
.set S_ROD, 0

.zerofill __DATA,__bss,Lplayer,PL_SIZE,4
.zerofill __DATA,__bss,Lvit,VT_SIZE,4
.zerofill __DATA,__bss,Linv,4096,4
.zerofill __DATA,__bss,Lxc,96,4
.zerofill __DATA,__bss,Lxp,96,4
.zerofill __DATA,__bss,Lwho,1024,4      ; EN* or 1 of each target
.zerofill __DATA,__bss,Lstates,64,4
.zerofill __DATA,__bss,Ltypes,64,4
.zerofill __DATA,__bss,Lcast,16,4       ; i32: the bobber's type, the rod
.section __DATA,__const
.p2align 3
Lstate_t:
    .quad N0, N1, N2, N3, N4, N5, N6, N7, N8, N9, N10, 0
Ltype_t:
    .quad M0, M1, M2, M3, M4, M5, M6, M7, M2, 0
.section __TEXT,__cstring,cstring_literals
N0: .asciz "minecraft:air"
N1: .asciz "minecraft:stone"
N2: .asciz "minecraft:water[level=0]"
N3: .asciz "minecraft:water[level=3]"
N4: .asciz "minecraft:water[level=8]"
N5: .asciz "minecraft:lily_pad"
N6: .asciz "minecraft:stone_slab[type=bottom,waterlogged=false]"
N7: .asciz "minecraft:stone_slab[type=bottom,waterlogged=true]"
N8: .asciz "minecraft:seagrass"
N9: .asciz "minecraft:ice"
N10: .asciz "minecraft:cave_air"
M0: .asciz "minecraft:cow"
M1: .asciz "minecraft:breeze"
M2: .asciz "minecraft:player"
M3: .asciz "minecraft:armor_stand"
M4: .asciz "minecraft:oak_boat"
M5: .asciz "minecraft:minecart"
M6: .asciz "minecraft:item"
M7: .asciz "minecraft:tnt"
.text

; x0, x1: \n 8-byte words alike? -> w0. Leaf, x2, x9, x10
Lsame:
    mov w9, #1
1:  ldr x10, [x0], #8
    ldr x11, [x1], #8
    cmp x10, x11
    csel w9, w9, wzr, eq
    subs w2, w2, #1
    b.ne 1b
    mov w0, w9
    ret
.macro SAME name, a, at, b, bt, n, idx
    add x0, \a, #\at
    add x1, \b, #\bt
    mov w2, #\n
    bl Lsame
    CHECK "\name", \idx
.endm
.macro V3 to, at, from, off
    ldp x9, x10, [\from, #\off]
    ldr x11, [\from, #\off+16]
    stp x9, x10, [\to, #\at]
    str x11, [\to, #\at+16]
.endm

FN _main
    ENTER 32
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    cbz w0, 1f
    CSTR x0, "SKIP no pack\n"
    bl _printf
    LEAVE
1:  bl _jm_init
    CKCALL _fish_init
    CSTR x0, "minecraft:fishing_bobber"
    bl _ent_find
    ADR x9, Lcast
    str w0, [x9]
    CSTR x0, "minecraft:fishing_rod"
    bl _item_find
    ADR x9, Lcast
    str w0, [x9, #4]
    ADR x19, Lstate_t
    ADR x20, Lstates
2:  ldr x0, [x19], #8
    cbz x0, 3f
    bl _st_find
    str w0, [x20], #4
    cmp w0, #0
    cset w0, ge
    CHECK "a state of the scenes is in the pack", x20
    b 2b
3:  ADR x19, Ltype_t
    ADR x20, Ltypes
4:  ldr x0, [x19], #8
    cbz x0, 5f
    bl _ent_find
    str w0, [x20], #4
    b 4b
5:  ADR x9, _veh_kind               ; as vehicle.s fills it
    ADR x10, Ltypes
    ldr w11, [x10, #16]
    mov w12, #1
    str w12, [x9, w11, uxtw #2]
    ldr w11, [x10, #20]
    mov w12, #2
    str w12, [x9, w11, uxtw #2]
    ADR x9, Lxp
    ADR x10, Lvit
    str x10, [x9, #XP_VT]
    MOV32 w11, 0x3f19999a
    MOV32 w12, 0x3fe66666
    stp w11, w12, [x9, #XP_WIDTH]
    fmov s0, #20.0
    str s0, [x10, #VT_HEALTH]
    ADR x11, Linv
    ADR x12, Lcast
    ldr w12, [x12, #4]
    mov w13, #1
    stp w12, w13, [x11]
    bl Tuse
    CSTR x0, "test/fixtures/fishing.bin"
    mov x1, #0
    bl _rt_read_file
    cbnz x0, 6f
    CSTR x0, "SKIP fishing.bin\n"
    bl _printf
    b 9f
6:  ldp w20, w21, [x0]
    ldr w22, [x0, #8]
    add x19, x0, #16
    mov x0, x19
    mov w1, w20
    bl Tcasts
    mov w9, #CA_SIZE
    umaddl x19, w20, w9, x19
    mov x0, x19
    mov w1, w22
    bl Treels
    mov w9, #RE_SIZE
    umaddl x19, w22, w9, x19
    mov w22, #0
7:  mov x0, x19
    mov w1, w22
    bl Tscene
    mov x19, x0
    add w22, w22, #1
    cmp w22, w21
    b.lo 7b
9:  CSTR x0, "fishing"
    bl _t_done
    LEAVE

; Lempty(): no entity, all air, nobody there, nothing counted
Lempty:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, _fs_level
    CKCALL _ent_clear
    bl _fs_reset
    bl _fs_fold
    ADR x9, _fs_calls
    movi v0.16b, #0
    stp q0, q0, [x9]
    stp q0, q0, [x9, #32]
    ADR x9, _fs_felt
    str xzr, [x9]
    ADR x9, _fs_drops
    str wzr, [x9]
    ADR x9, _fs_orbs
    str wzr, [x9]
    ADR x9, _fs_seen
    str xzr, [x9]
    ADR x0, _fs_on
    mov w1, #0
    mov w2, #4096
    bl _memset
    ADR x9, _fs_nloot
    str wzr, [x9]
    ADR x9, _fs_break
    str wzr, [x9]
    ADR x9, _fs_bounds
    str wzr, [x9]
    ADR x9, _xpl_cb
    str xzr, [x9]
    ADR x9, _ent_g
    stp xzr, xzr, [x9, #G_PLAYER]
    str xzr, [x9, #G_INV]
    mov w10, #2000                  ; no id of the scenes
    str w10, [x9, #G_NEXTID]
    ldp x29, x30, [sp], #16
    ret
; Lme(d0-d2 feet): the local player fishes there with a rod in the main hand
Lme:
    ADR x9, Lplayer
    stp d0, d1, [x9, #PL_POS]
    str d2, [x9, #PL_POS+16]
    ADR x10, Lxp
    stp d0, d1, [x10]
    str d2, [x10, #16]
    ADR x11, _ent_g
    ADR x12, Lvit
    ADR x13, Linv
    ADR x14, _fs_level
    stp x9, x12, [x11, #G_PLAYER]
    stp x13, x14, [x11, #G_INV]
    ADR x11, Lxc
    str x10, [x11, #XC_PLAYER]
    ADR x12, _xpl_cb
    str x11, [x12]
    ADR x12, _xpl_player_id
    mov w13, #ME
    str w13, [x12]
    ret

; Tcasts(x0 rows, w1 how many)
Tcasts:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, #0
1:  bl Lempty
    ldr x9, [x19]
    ADR x10, _ent_g
    str x9, [x10, #G_SEED]
    ADR x0, _fs_level
    mov w1, #ME
    ldp d0, d1, [x19, #CA_EYE]
    ldr d2, [x19, #CA_EYE+16]
    ldp s3, s4, [x19, #CA_YAW]
    mov w2, #100
    mov w3, #3
    CKCALL _fish_cast
    mov x22, x0
    SAME "a cast: where it begins", x22, EN_POS, x19, CA_PLACE, 3, x21
    SAME "a cast: how it flies", x22, EN_VEL, x19, CA_PLACE+24, 3, x21
    SAME "a cast: its random", x22, EN_RNG, x19, CA_RNG, 1, x21
    mov w0, #ME
    bl _fish_of
    cmp x0, x22
    cset w0, eq
    CHECK "a cast is found by who fishes", x21
    add x19, x19, #CA_SIZE
    add w21, w21, #1
    cmp w21, w20
    b.lo 1b
    LEAVE

; Tscene(x0 SC*, w1 number) -> x0 behind it
.set S_BOUND, 0
Tscene:
    ENTER 16
    mov x19, x0
    mov w20, w1
    bl Lempty
    ldp w27, w28, [x19]             ; fills, targets
    add x21, x19, #SC_SIZE
    cbz w27, 2f
1:  mov x0, x21
    bl Lfill
    add x21, x21, #FI_SIZE
    subs w27, w27, #1
    b.ne 1b
2:  ldp w9, w10, [x19, #SC_LIGHT]
    ADR x11, _fs_light
    stp w9, w10, [x11]              ; and the rain
    ldr w9, [x19, #SC_HASBORDER]
    ADR x11, _fs_bounds
    str w9, [x11]
    ADR x11, _fs_border
    ldp x9, x10, [x19, #SC_BORDER]
    stp x9, x10, [x11]
    ldp x9, x10, [x19, #SC_BORDER+16]
    stp x9, x10, [x11, #16]
    ; the hook
    ADR x0, _fs_level
    ADR x9, Lcast
    ldr w1, [x9]
    ldp d0, d1, [x19, #SC_POS]
    ldr d2, [x19, #SC_POS+16]
    CKCALL _ent_spawn
    mov x22, x0
    mov w9, #ME
    str w9, [x22, #EN_OWNER]
    str wzr, [x22, #E_STEP]
    V3 x22, EN_VEL, x19, SC_VEL
    ldp x9, x10, [x19, #SC_RNG]
    str x9, [x22, #EN_RNG]
    str x10, [x22, #EN_UUID+8]
    ldp w9, w10, [x19, #SC_STATE]
    str w9, [x22, #FH_STATE]
    str w10, [x22, #FH_NIBBLE]
    ldp w9, w10, [x19, #SC_STATE+8]
    str w9, [x22, #FH_LURED]
    str w10, [x22, #FH_WAIT]
    ldp w9, w10, [x19, #SC_STATE+16]
    str w9, [x22, #FH_ANGLE]
    str w10, [x22, #FH_LURE]
    ldp w9, w10, [x19, #SC_STATE+24]
    str w9, [x22, #EN_AGE]
    ldr w11, [x22, #EN_FLAGS]
    bfi w11, w10, #1, #1            ; EF2_GROUND
    str w11, [x22, #EN_FLAGS]
    ldp w9, w10, [x19, #SC_STATE+32]
    str w9, [x22, #FH_OUT]
    str w10, [x22, #FH_OPEN]
    ldp w9, w10, [x19, #SC_STATE+40]
    str w9, [x22, #FH_LEFT]
    str w10, [x22, #FH_LIFE]
    ; who fishes
    ldr w9, [x19, #SC_WHAT]
    tbnz w9, #1, 3f
    ldp d0, d1, [x19, #SC_OWNER]
    ldr d2, [x19, #SC_OWNER+16]
    bl Lme
    b 4f
3:  ADR x0, _fs_level               ; a guest: an entity with a rod
    ADR x9, Ltypes
    ldr w1, [x9, #8]
    ldp d0, d1, [x19, #SC_OWNER]
    ldr d2, [x19, #SC_OWNER+16]
    CKCALL _ent_spawn
    mov x23, x0
    mov w1, #ME
    bl _ent_set_id
    fmov s0, #20.0
    str s0, [x23, #EN_HEALTH]
    ADR x9, Lcast
    ldr w9, [x9, #4]
    mov w10, #1
    str w9, [x23, #EN_EQUIP+SK_SIZE]
    str w10, [x23, #EN_EQUIP+SK_SIZE+SK_COUNT]
    ADR x9, _xpl_player_id
    mov w10, #ME+1
    str w10, [x9]
4:  ldr w9, [x19, #SC_RIDES]
    cbz w9, 5f
    add w9, w9, #99
    ADR x10, _fs_on
    str w9, [x10, #ME*4]
5:  mov w23, #0                     ; the targets
    mov x24, x21
6:  cmp w23, w28
    b.hs 8f
    ldp w25, w26, [x24]
    add w9, w23, #100
    cbz w26, 61f
    add w10, w26, #99
    ADR x11, _fs_on
    str w10, [x11, w9, uxtw #2]
61: cmp w25, #T_LOCAL
    b.eq 7f
    ADR x0, _fs_level
    ADR x9, Ltypes
    ldr w1, [x9, w25, uxtw #2]
    ldp d0, d1, [x24, #TA_POS]
    ldr d2, [x24, #TA_POS+16]
    CKCALL _ent_spawn
    mov x26, x0
    fmov s0, #20.0
    cmp w25, #4
    b.hs 62f
    str s0, [x26, #EN_HEALTH]
62: add w1, w23, #100
    bl _ent_set_id
    b 71f
7:  ldp d0, d1, [x24, #TA_POS]
    ldr d2, [x24, #TA_POS+16]
    bl Lme
    ADR x9, _xpl_player_id
    add w10, w23, #100
    str w10, [x9]
    mov x26, #1
71: ADR x9, Lwho
    str x26, [x9, w23, uxtw #3]
    add x24, x24, #TA_SIZE
    add w23, w23, #1
    b 6b
8:  mov x25, x24                    ; its ticks
    mov w26, #0
10: ldr w9, [x19, #SC_TICKS]
    cmp w26, w9
    b.ge 99f
    mov w23, #0
    mov x24, x21
11: cmp w23, w28                    ; the targets go on
    b.hs 14f
    ADR x9, Lwho
    ldr x27, [x9, w23, uxtw #3]
    cbz x27, 13f
    ldr w9, [x24, #TA_GONE]
    cbz w9, 12f
    add w10, w26, #1
    cmp w10, w9
    b.lt 12f
    ADR x9, Lwho
    str xzr, [x9, w23, uxtw #3]
    cmp x27, #1
    b.eq 111f
    mov x0, x27
    bl _ent_remove
    b 13f
111:
    ADR x9, _xpl_cb
    str xzr, [x9]
    b 13f
12: cbz w26, 13f
    ADR x9, Lxp
    add x10, x27, #EN_POS
    cmp x27, #1
    csel x9, x9, x10, eq
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    ldp d3, d4, [x24, #TA_WAY]
    ldr d5, [x24, #TA_WAY+16]
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    stp d0, d1, [x9]
    str d2, [x9, #16]
    b.eq 13f
    mov x0, x27
    bl _ent_moved
13: add x24, x24, #TA_SIZE
    add w23, w23, #1
    b 11b
14: ADR x9, _fs_level
    ldr x10, [x19, #SC_TIME]
    add x10, x10, w26, uxtw
    str x10, [x9, #LVL_TIME]
    ADR x9, _fs_seen
    str xzr, [x9]
    bl _fs_fold
    mov w9, #1000
    madd w27, w20, w9, w26          ; scene and tick, to be shown
    ldr w9, [x19, #SC_WHAT]
    mov x0, x22
    tbnz w9, #0, 15f
    CKCALL _fish_tick
    b 16f
15: CKCALL _fish_client_tick
16: ldr w9, [x22, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    cset w9, eq
    ldr w10, [x25, #TK_ALIVE]
    cmp w9, w10
    cset w0, eq
    CHECK "it is there, or gone", x27
    ldr w9, [x25, #TK_ALIVE]
    ldr w10, [x22, #EN_FLAGS]
    ands w10, w10, #EF2_REMOVED
    ccmp w9, #0, #4, eq
    b.eq 98f
    SAME "where it is", x22, EN_POS, x25, TK_POS, 3, x27
    SAME "how it moves", x22, EN_VEL, x25, TK_VEL, 3, x27
    SAME "its random", x22, EN_RNG, x25, TK_RNG, 1, x27
    ADR x9, _fs_seen
    ldr x9, [x9]
    ldr x10, [x25, #TK_SEEN]
    cmp x9, x10
    cset w0, eq
    CHECK "what is seen", x27
    bl _fs_fold
    ldr x10, [x25, #TK_HEARD]
    cmp x0, x10
    cset w0, eq
    CHECK "what is heard and felt", x27
    ldr w9, [x22, #FH_STATE]
    ldr w10, [x25, #TK_ALIVE+4]
    cmp w9, w10
    cset w0, eq
    CHECK "flies, floats or holds", x27
    ldr w9, [x22, #EN_FLAGS]
    ubfx w9, w9, #1, #1
    ldr w10, [x25, #TK_ALIVE+8]
    cmp w9, w10
    cset w0, eq
    CHECK "on the ground", x27
.macro WORD name, at, from
    ldr w9, [x22, #\at]
    ldr w10, [x25, #TK_ALIVE+\from]
    cmp w9, w10
    cset w0, eq
    CHECK "\name", x27
.endm
    WORD "how long it still bites", FH_NIBBLE, 12
    WORD "how long until one comes", FH_LURED, 16
    WORD "how long until it bites", FH_WAIT, 20
    WORD "from where it comes", FH_ANGLE, 24
    ldr w9, [x19, #SC_WHAT]
    tbnz w9, #0, 17f
    WORD "how long out of the water", FH_OUT, 28
    WORD "open water", FH_OPEN, 32
    WORD "has left who cast it", FH_LEFT, 36
    WORD "how long on the ground", FH_LIFE, 40
    ldr w9, [x22, #FH_NIBBLE]
    cmp w9, #0
    cset w9, gt
    ldr w10, [x22, #FH_BITING]
    cmp w9, w10
    cset w0, eq
    ldr w9, [x19, #SC_STATE+4]      ; not in a scene that begins with a bite
    cmp w9, #0
    csinc w0, w0, wzr, eq
    CHECK "the others are told that it bites", x27
17: ldr w9, [x22, #FH_HOOKED]
    subs w9, w9, #100
    csel w9, w9, wzr, gt
    ldr w10, [x25, #TK_ALIVE+44]
    cmp w9, w10
    cset w0, eq
    CHECK "what it holds", x27
98: ldr w9, [x25, #TK_ALIVE]
    add x25, x25, #TK_SIZE
    add w26, w26, #1
    cbnz w9, 10b
    ldr w9, [x19, #SC_TICKS]        ; it is gone: the rest is empty
    sub w9, w9, w26
    mov w10, #TK_SIZE
    umaddl x25, w9, w10, x25
99: mov x0, x25
    LEAVE

; Lfill(x0 {from[3], to[3], kind})
Lfill:
    ENTER
    mov x19, x0
    ldr w9, [x19, #24]
    ADR x10, Lstates
    ldr w24, [x10, w9, uxtw #2]
    ldr w20, [x19]
1:  ldr w21, [x19, #4]
2:  ldr w22, [x19, #8]
3:  ADR x0, _fs_level
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w4, w24
    bl _lvl_set
    add w22, w22, #1
    ldr w9, [x19, #20]
    cmp w22, w9
    b.le 3b
    add w21, w21, #1
    ldr w9, [x19, #16]
    cmp w21, w9
    b.le 2b
    add w20, w20, #1
    ldr w9, [x19, #12]
    cmp w20, w9
    b.le 1b
    LEAVE

; ---------------------------------------------------------------- the click
.macro CALLS name, at, n
    ADR x9, _fs_calls
    ldr w9, [x9, #\at*4]
    cmp w9, #\n
    mov w10, w9
    cset w0, eq
    CHECK "\name", x10
.endm
; _fish_use for the local player with the rod in their main hand
.macro CLICK
    ADR x0, Lplayer
    ADR x1, _fs_level
    ADR x2, Linv
    mov w3, #0
    ADR x4, Lvit
    CKCALL _fish_use
.endm
; the last sound: which (_snd_name's number), how loud, and its pitch from 0.4/1.2 to 0.4/0.8, or for a rod that breaks 0.8 to 1.2
.macro HEARS name, n, loud, low, high, at=_fs_last
    ADR x9, \at
    ldr w0, [x9]
    bl _snd_name
    ADR x9, \at
    ldp s0, s1, [x9, #32]
    LITS s2, \loud
    LITS s3, \low
    LITS s4, \high
    cmp w0, #\n
    fccmp s0, s2, #0, eq
    fccmp s1, s3, #8, eq
    fccmp s1, s4, #2, ge
    cset w0, ls
    CHECK "\name", xzr
    ADR x9, \at
    str wzr, [x9]
.endm
; the hook of the local player -> x22
.macro HOOK
    mov w0, #ME
    bl _fish_of
    mov x22, x0
.endm
.macro DROD n
    ADR x9, Linv
    mov w10, #\n
    str w10, [x9, #SK_COUNT]
.endm
Lstart:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lempty
    fmov d0, #0.5
    fmov d1, #1.0
    fmov d2, #0.5
    bl Lme
    DROD 1
    ADR x9, Lplayer
    MOV32 w10, 0x3fcf5c29           ; 1.62
    str w10, [x9, #PL_EYE]
    str xzr, [x9, #PL_YAW]
    str wzr, [x9, #PL_MODE]
    ldp x29, x30, [sp], #16
    ret

Tuse:
    ENTER
    bl Lstart
    CLICK
    cmp w0, #1
    cset w0, eq
    CHECK "a click is taken", xzr
    HOOK
    cmp x22, #0
    cset w0, ne
    CHECK "a click casts", xzr
    HEARS "the throw is heard", 13, 0x3f000000, 0x3eaaaa00, 0x3f000001
    CALLS "a cast is counted as a use", 0, 1
    CALLS "a cast wears nothing", 6, 0
    ADR x9, _fs_felt
    ldr x9, [x9]
    mov w10, #GE_item_interact_start
    cmp w9, #1
    lsr x9, x9, #32
    ccmp w9, w10, #0, eq
    cset w0, eq
    CHECK "a cast is felt", x9
    ldr w9, [x22, #FH_OPEN]
    ldr w10, [x22, #FH_STATE]
    cmp w9, #1
    ccmp w10, #FS_FLYING, #0, eq
    cset w0, eq
    CHECK "a cast begins flying, in open water", x9
    CLICK                           ; nothing on it: no wear
    HOOK
    cmp x22, #0
    cset w0, eq
    CHECK "a second click reels in", xzr
    HEARS "reeling in is heard", 14, 0x3f800000, 0x3eaaaa00, 0x3f000001
    CALLS "reeling in is no use", 0, 1
    CALLS "nothing caught, no wear", 6, 0
    ADR x9, _fs_felt
    ldr w9, [x9, #4]
    cmp w9, #GE_item_interact_finish
    cset w0, eq
    CHECK "reeling in is felt", x9
    ADR x9, _fs_drops
    ldr w9, [x9]
    cmp w9, #0
    cset w0, eq
    CHECK "nothing caught, nothing comes", x9
    ; on the ground: two
    bl Lstart
    CLICK
    HOOK
    ldr w9, [x22, #EN_FLAGS]
    orr w9, w9, #EF2_GROUND
    str w9, [x22, #EN_FLAGS]
    CLICK
    CALLS "reeled in from the ground", 7, 2
    ; a cow: five, and it is pulled
    bl Lstart
    CLICK
    HOOK
    mov w0, #0
    bl Lcatch
    CLICK
    CALLS "reeled in with a cow", 7, 5
    CALLS "the trigger with the cow", 5, 1
    CALLS "it is told of the cow", 8, 2
    ldr d0, [x23, #EN_VEL+16]
    fcmp d0, #0.0
    cset w0, mi
    CHECK "the cow is pulled", xzr
    ; an item: three
    bl Lstart
    CLICK
    HOOK
    mov w0, #6
    bl Lcatch
    mov w9, #321
    str w9, [x23, #EN_STACK]
    CLICK
    CALLS "reeled in with an item", 7, 3
    CALLS "the trigger with that item", 9, 321
    ; a cow that has gone: five all the same
    bl Lstart
    CLICK
    HOOK
    mov w0, #0
    bl Lcatch
    mov x0, x23
    bl _ent_remove
    CLICK
    CALLS "reeled in when the cow is gone", 7, 5
    CALLS "no trigger without it", 5, 0
    ; too far away: gone without wear
    bl Lstart
    CLICK
    HOOK
    mov w0, #0
    bl Lcatch
    fmov d0, #0.5
    fmov d1, #1.0
    MOV64 x9, 0xc040800000000000    ; -33
    fmov d2, x9
    bl Lme
    CLICK
    CALLS "too far away: no wear", 6, 0
    HOOK
    cmp x22, #0
    cset w0, eq
    CHECK "too far away: gone", xzr
    ; the rod breaks
    bl Lstart
    CLICK
    HOOK
    mov w0, #0
    bl Lcatch
    ADR x9, _fs_break
    mov w10, #1
    str w10, [x9]
    ADR x9, _fs_felt
    str xzr, [x9]
    CLICK
    CALLS "a broken rod is counted", 1, 1
    ADR x9, _fs_felt
    ldr w9, [x9]
    cmp w9, #0
    cset w0, eq
    CHECK "a broken rod is not felt", x9
    HEARS "a broken rod is heard", 15, 0x3f4ccccd, 0x3f4ccccd, 0x3f99999b, _fs_prev
    ; the one who fishes puts the rod away, or dies
    bl Lstart
    CLICK
    HOOK
    ADR x9, Linv
    mov w10, #1
    str w10, [x9]
    mov x0, x22
    CKCALL _fish_tick
    ADR x9, Lcast
    ldr w10, [x9, #4]
    ADR x9, Linv
    str w10, [x9]
    HOOK
    cmp x22, #0
    cset w0, eq
    CHECK "no rod in the hand, no hook", xzr
    bl Lstart                       ; in the other hand it stays
    CLICK
    HOOK
    ADR x9, Linv
    ldr x10, [x9]
    str xzr, [x9]
    add x9, x9, #40*SK_SIZE
    str x10, [x9]
    mov x0, x22
    CKCALL _fish_tick
    HOOK
    ADR x9, Linv
    add x11, x9, #40*SK_SIZE
    ldr x10, [x11]
    str xzr, [x11]
    str x10, [x9]
    cmp x22, #0
    cset w0, ne
    CHECK "a rod in the other hand keeps it", xzr
    ADR x9, Lvit
    str wzr, [x9, #VT_HEALTH]
    mov x0, x22
    CKCALL _fish_tick
    ADR x9, Lvit
    fmov s0, #20.0
    str s0, [x9, #VT_HEALTH]
    HOOK
    cmp x22, #0
    cset w0, eq
    CHECK "the hook goes with who fishes", xzr
    bl Lstart                       ; and with one who turns spectator
    CLICK
    HOOK
    ADR x9, Lplayer
    mov w10, #GM_SPECTATOR
    str w10, [x9, #PL_MODE]
    mov x0, x22
    CKCALL _fish_tick
    ADR x9, Lplayer
    str wzr, [x9, #PL_MODE]
    HOOK
    cmp x22, #0
    cset w0, eq
    CHECK "spectators do not fish", xzr
    ; a guest's turn while the host's hook is out: each has their own
    bl Lstart
    CLICK
    HOOK
    mov x23, x22
    ADR x9, _srv_who
    mov w10, #77
    str w10, [x9]
    CLICK
    mov w0, #77
    bl _fish_of
    mov x24, x0
    cmp x24, #0
    ccmp x24, x23, #4, ne
    cset w0, ne
    CHECK "a guest casts a hook of their own", xzr
    cbz x24, 7f
    ldr w9, [x24, #EN_OWNER]
    cmp w9, #77
    cset w0, eq
    CHECK "it is the guest's", x9
    CLICK
    mov w0, #77
    bl _fish_of
    cmp x0, #0
    cset w0, eq
    CHECK "the guest reels in theirs", xzr
7:  ADR x9, _srv_who
    str wzr, [x9]
    HOOK
    cmp x22, x23
    cset w0, eq
    CHECK "and the host's stays", xzr
    CLICK
    HOOK
    cmp x22, #0
    cset w0, eq
    CHECK "until the host reels in", xzr
    ; Lure and Luck of the Sea on the rod
    bl Tench
    LEAVE

; Lcatch(w0 what, x22 the hook) -> x23 it hangs on the hook
Lcatch:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, Ltypes
    ldr w1, [x9, w0, uxtw #2]
    ADR x0, _fs_level
    fmov d0, #0.5
    fmov d1, #1.0
    fmov d2, #6.0
    bl _ent_spawn
    mov x23, x0
    ldr w9, [x23, #EN_ID]
    add w9, w9, #1
    str w9, [x22, #FH_HOOKED]
    mov w9, #FS_HOOKED
    str w9, [x22, #FH_STATE]
    V3 x22, EN_POS, x23, EN_POS
    ldp x29, x30, [sp], #16
    ret

Tench:
    ENTER
.irp l, 1, 2, 3
    bl Lstart
    ADR x9, _fs_ench
    mov w10, #\l
    str w10, [x9]
    CLICK
    HOOK
    ldr w9, [x22, #FH_LURE]
    mov w10, #\l*100                ; 5 seconds a level
    cmp w9, w10
    cset w0, eq
    CHECK "Lure takes off 100 ticks a level", x9
    ldr w9, [x22, #FH_LUCK]
    cmp w9, #\l
    cset w0, eq
    CHECK "Luck of the Sea is one a level", x9
.endr
    ADR x9, _fs_ench
    str wzr, [x9]
    LEAVE

; Treels(x0 rows, w1 how many): something bites and four stacks come, the third of them empty
Treels:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, #0
1:  bl Lstart
    ldp d0, d1, [x19, #RE_OWNER]
    ldr d2, [x19, #RE_OWNER+16]
    bl Lme
    CLICK
    HOOK
    V3 x22, EN_POS, x19, RE_HOOK
    ldr x9, [x19]
    str x9, [x22, #EN_RNG]
    mov w9, #FS_BOBBING
    str w9, [x22, #FH_STATE]
    mov w9, #3
    str w9, [x22, #FH_NIBBLE]
    str w9, [x22, #FH_LUCK]
    and w9, w21, #1
    str w9, [x22, #FH_OPEN]
    ADR x9, _fs_luck
    fmov d0, #0.5
    str d0, [x9]
    ADR x23, _fs_loot
    CSTR x0, "minecraft:cod"
    bl _item_find
    mov w9, #1
    stp w0, w9, [x23]
    stp w0, wzr, [x23, #64]
    CSTR x0, "minecraft:stick"
    bl _item_find
    mov w9, #1
    stp w0, w9, [x23, #32]
    CSTR x0, "minecraft:salmon"
    bl _item_find
    mov w9, #1
    stp w0, w9, [x23, #96]
    ADR x9, _fs_nloot
    mov w10, #4
    str w10, [x9]
    ADR x9, _fs_calls
    str wzr, [x9, #24]
    ldp d0, d1, [x19, #RE_HOOK]     ; more than 32 away it is lost
    ldp d2, d3, [x19, #RE_HOOK+16]
    ldp d4, d5, [x19, #RE_OWNER+8]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    MOV64 x9, 0x4090000000000000    ; 1024
    fmov d1, x9
    fcmp d0, d1
    cset w24, gt
    CLICK
    ADR x25, _fs_drops
    ldr w9, [x25]
    cbz w24, 2f
    cmp w9, #0
    cset w0, eq
    CHECK "a catch that is too far away", x21
    b 8f
2:  cmp w9, #3
    cset w0, eq
    CHECK "three stacks fly", x21
    SAME "how a catch flies", x25, 16+1024*2+EN_VEL, x19, RE_FLY, 3, x21
    SAME "where it begins", x25, 16+EN_POS, x19, RE_HOOK, 3, x21
    ldr w9, [x25, #16+EN_PICKUP]
    cmp w9, #0
    cset w0, eq
    CHECK "it can be picked up at once", x21
    ADR x26, _fs_orbs
    ldr w9, [x26]
    cmp w9, #4
    cset w0, eq
    CHECK "an orb for each stack, the empty one too", x21
.irp i, 0, 1, 2, 3
    ldr w9, [x26, #8+32*\i+24]
    ldr w10, [x19, #RE_XP+4*\i]
    cmp w9, w10
    cset w0, eq
    CHECK "what an orb is worth", x21
.endr
    ldp d0, d1, [x26, #8]
    ldr d2, [x26, #24]
    ldp d3, d4, [x19, #RE_OWNER]
    ldr d5, [x19, #RE_OWNER+16]
    fmov d6, #0.5
    fadd d4, d4, d6
    fadd d5, d5, d6
    fcmp d0, d3
    fccmp d1, d4, #0, eq
    fccmp d2, d5, #0, eq
    cset w0, eq
    CHECK "the orbs come at who fishes", x21
    CALLS "a fish caught, twice", 2, 2
    CALLS "the trigger for each stack", 4, 3
    CALLS "a catch wears one", 7, 1
    ADR x9, _fs_lc
    ldr s0, [x9, #LC_LUCK]
    fmov s1, #3.5
    fcmp s0, s1
    cset w0, eq
    CHECK "the luck of rod and player", x21
    SAME "where the table is asked", x9, LC_POS, x19, RE_HOOK, 3, x21
    ADR x9, _fs_le
    ldr w9, [x9, #4]
    and w10, w21, #1
    ubfx w9, w9, #5, #1             ; LEF_OPENWATER
    cmp w9, w10
    cset w0, eq
    CHECK "the table knows of open water", x21
    ; a cow on the hook, at the same places
8:  bl Lstart
    ldp d0, d1, [x19, #RE_OWNER]
    ldr d2, [x19, #RE_OWNER+16]
    bl Lme
    CLICK
    HOOK
    mov w0, #0
    bl Lcatch
    V3 x22, EN_POS, x19, RE_HOOK
    LITD d0, Lpull
    LITD d1, Lpull+8
    LITD d2, Lpull+16
    stp d0, d1, [x23, #EN_VEL]
    str d2, [x23, #EN_VEL+16]
    CLICK
    cbnz w24, 9f
    SAME "how the hook pulls", x23, EN_VEL, x19, RE_PULL, 3, x21
9:  add x19, x19, #RE_SIZE
    add w21, w21, #1
    cmp w21, w20
    b.lo 1b
    LEAVE
.section __TEXT,__const
.p2align 3
Lpull: .double 0.1, -0.2, 0.3
