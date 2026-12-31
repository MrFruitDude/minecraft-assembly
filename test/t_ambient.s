; Tests for ambient.s. Run: tools/t.sh ambient pack
; What _se_ent is told about carts, bees, guardians, sniffers and what the player rides, in an own world and on a
; server, and whose number a jukebox song is. The names come from the pack, everything around is a stand-in.
.include "test.inc"
.include "contract.inc"
.include "parity.inc"
.include "sound.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.set PLAY_DEFS_ONLY, 1
.include "../play.s"
.text
.set CALLS, 0           ; what the stand-in of _se_ent was given last
.set C_KIND, 4
.set C_ID, 8
.set C_FLAGS, 12
.set C_SPEED, 16
.set C_POS, 24
.zerofill __DATA,__bss,got,64,3
.zerofill __DATA,__bss,en,E_STRIDE,4
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,ticks,4,2
.zerofill __DATA,__bss,server,4,2       ; 1: a server sent its registries
.zerofill __DATA,__bss,water,4,2        ; f32 height of the water in the eyes' block, 0 = none
.globl _play_me, _se_song_fn, _lvl_main
.zerofill __DATA,__common,_play_me,PM_SIZE,4
.zerofill __DATA,__common,_se_song_fn,8,3
.zerofill __DATA,__common,_lvl_main,LVL_SIZE,4
.section __DATA,__data
.p2align 3
.globl _spawn_biome_fn
_spawn_biome_fn: .quad biome
.text
.p2align 2
biome:
    mov w0, #7
    ret
FN _lvl_light
    mov w0, #0
    ret
FN _lvl_get
    mov w0, #0
    ret
FN _block_by_name
    mov w0, #100
    ret
FN _ent_each
    mov x9, x1
    ADR x0, en
    mov x1, x2
    br x9
FN _ent_eye_y
    ldr d0, [x0, #EN_POS+8]
    fmov d1, #1.5
    fadd d0, d0, d1
    ret
FN _ent_fluid_at
    ADR x9, water
    ldr s0, [x9]
    fmov s1, s0
    fcmp s0, #0.0
    cset w0, gt
    mov w1, #0
    ret
FN _se_ent
    ADR x9, got
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w0, [x9]
    stp w1, w2, [x9, #C_ID]
    str s3, [x9, #C_SPEED]
    stp d0, d1, [x9, #C_POS]
    str d2, [x9, #C_POS+16]
    ret
FN _se_tick
    ADR x9, ticks
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
FN _net_reg
    ADR x9, server
    ldr w9, [x9]
    cmp w9, #0
    csel x0, x0, xzr, ne
    ret
FN _net_reg_entry                   ; two songs of its own
    str xzr, [x2, #40]
    CSTR x9, "minecraft:first"
    CSTR x10, "minecraft:second"
    cmp w1, #1
    csel x0, x9, x10, lo
    csel x0, x0, xzr, ls
    ret

.macro WORD base, off, value
    ADR x9, \base
    MOV32 w10, \value
    str w10, [x9, #\off]
.endm
; fresh(cstr type): the entity of that type at 1.5 64 -2.5, 0.3 0.6 0.4 fast, number 77, nothing else set
.p2align 2
fresh:
    ENTER
    mov x19, x0
    ADR x0, en
    mov x1, #E_STRIDE
    bl _bzero
    CSTR x0, "minecraft:entity_type"
    mov x1, x19
    bl _reg_find
    ADR x20, en
    str w0, [x20, #EN_TYPE]
    mov w9, #77
    str w9, [x20, #EN_ID]
    mov w9, #EF2_ALIVE
    str w9, [x20, #EN_FLAGS]
    fmov d0, #1.5
    MOV64 x9, 0x4050000000000000
    fmov d1, x9
    fmov d2, #-2.5
    stp d0, d1, [x20, #EN_POS]
    str d2, [x20, #EN_POS+16]
    MOV64 x9, 0x3fd3333333333333
    MOV64 x10, 0x3fe3333333333333
    stp x9, x10, [x20, #EN_VEL]
    MOV64 x9, 0x3fd999999999999a
    str x9, [x20, #EN_VEL+16]
    WORD water, 0, 0
    WORD _play_me, PM_VEHICLE, 0xffffffff
    LEAVE
.macro FRESH name
    CSTR x0, "minecraft:\name"
    bl fresh
.endm
; tick(w0 flags) -> w0 calls of _se_ent
.p2align 2
tick:
    ENTER
    ADR x9, got
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    mov w1, w0
    ADR x0, pl
    CKCALL _amb_tick
    ADR x9, got
    ldr w0, [x9]
    LEAVE
; told(w0 kind, w1 flags, s0 speed) -> x0 1 when _se_ent hears exactly that, once
.p2align 2
told:
    ENTER
    mov w19, w0
    mov w20, w1
    fmov s8, s0
    mov w0, #TKF_WORLD
    bl tick
    ADR x9, got
    ldp w10, w11, [x9]
    ldp w12, w13, [x9, #C_ID]
    ldr s1, [x9, #C_SPEED]
    fabd s1, s1, s8
    MOV32 w14, 0x358637bd           ; 1e-6
    fmov s2, w14
    fcmp s1, s2
    cset w0, mi
    cmp w12, #77
    csel w0, w0, wzr, eq
    cmp w11, w19
    ccmp w13, w20, #0, eq
    csel w0, w0, wzr, eq
    cmp w10, #1
    csel w0, w0, wzr, eq
    ldp d0, d1, [x9, #C_POS]
    ldr d2, [x9, #C_POS+16]
    fmov d3, #1.5
    fmov d4, #-2.5
    fcmp d0, d3
    csel w0, w0, wzr, eq
    fcmp d2, d4
    csel w0, w0, wzr, eq
    LEAVE
.macro TOLD what, kind, flags, bits
    mov w0, #\kind
    mov w1, #\flags
    MOV32 w9, \bits
    fmov s0, w9
    bl told
    CHECK "\what", #0
.endm
.macro QUIET what
    mov w0, #TKF_WORLD
    bl tick
    cmp w0, #0
    cset x0, eq
    CHECK "\what", #0
.endm
.set FLAT, 0x3f000000               ; 0.5 along the ground
.set LONG, 0x3f47f141               ; sqrt 0.61 with the way up
.set REMOTE, EF2_ALIVE|EF2_REMOTE
.macro RIDE
    WORD en, EN_FLAGS, REMOTE
    WORD _play_me, PM_VEHICLE, 77
.endm
; song(w0 number, cstr) -> x0 1 when that is its name
.p2align 2
song:
    ENTER
    mov x19, x1
    ADR x9, _se_song_fn
    ldr x9, [x9]
    blr x9
    cbz x0, 1f
    mov x1, x19
    bl _strcmp
    cmp w0, #0
    cset x0, eq
1:  LEAVE

FN _main
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP: no build/pack/26.4.1.pack\n"
    bl _printf
    b 9f
1:  CKCALL _amb_init

    FRESH minecart
    TOLD "a cart", SK_CART, 0, FLAT
    WORD _play_me, PM_VEHICLE, 77
    TOLD "a number of a server says nothing in an own world", SK_CART, 0, FLAT
    RIDE
    TOLD "the cart the player sits in", SK_CART, SKF_RIDDEN, FLAT
    WORD _play_me, PM_VEHICLE, 78
    TOLD "somebody else's cart", SK_CART, 0, FLAT
    WORD en, E_PF, PF_SILENT
    QUIET "a silent cart"
    WORD en, E_PF, 0xffff7fff
    TOLD "other flags do not silence it", SK_CART, 0, FLAT
    FRESH chest_minecart
    TOLD "a cart with a chest", SK_CART, 0, FLAT

    FRESH bee
    TOLD "a bee", SK_BEE, 0, FLAT
    WORD en, EN_FLAGS, EF2_ALIVE|EF2_BABY
    WORD en, EN_DATA0+36, 1<<12
    TOLD "a small angry bee", SK_BEE, SKF_BABY|SKF_ANGRY, FLAT
    WORD en, EN_FLAGS, REMOTE
    WORD en, EN_DATA0+36, 20
    TOLD "a server's flags are no anger", SK_BEE, 0, FLAT
    WORD en, EN_DATA0+36, 1<<12
    TOLD "an angry bee on a server", SK_BEE, SKF_ANGRY, FLAT

    FRESH guardian
    WORD en, EN_DATA0+4, 40
    QUIET "a guardian without a beam"
    WORD en, EN_DATA0+8, 1
    TOLD "half charged", SK_GUARDIAN, 0, 0x3f000000
    WORD en, EN_DATA0+4, 0
    TOLD "it begins", SK_GUARDIAN, 0, 0
    WORD en, EN_DATA0+4, 81
    TOLD "never more than full", SK_GUARDIAN, 0, 0x3f800000
    WORD en, EN_DATA0+8, 0xfffffffe
    QUIET "other flags are no beam"
    FRESH elder_guardian
    WORD en, EN_FLAGS, REMOTE
    WORD en, EN_DATA0+8, 1
    WORD en, EN_DATA0+4, 15
    TOLD "the elder is faster", SK_GUARDIAN, 0, 0x3e800000

    FRESH sniffer
    QUIET "a sniffer that walks"
    WORD en, EN_DATA0+36, 1<<13
    TOLD "it searches", SK_SNIFFER, 0, FLAT
    WORD en, EN_TARGET, 1
    QUIET "a sniffer with a target"
    FRESH sniffer
    WORD en, EN_DATA0+4, 300
    TOLD "it digs", SK_SNIFFER, 0, FLAT

    FRESH happy_ghast
    QUIET "a ghast nobody rides"
    RIDE
    TOLD "a ridden ghast", SK_GHAST, 0, LONG
    WORD water, 0, 0x3f800000
    TOLD "in water", SK_GHAST, SKF_UNDERWATER, LONG
    WORD water, 0, 0x3e800000
    TOLD "the water ends below its eyes", SK_GHAST, 0, LONG
    FRESH nautilus
    QUIET "a nautilus nobody rides"
    RIDE
    TOLD "a ridden nautilus", SK_NAUTILUS, 0, LONG
    FRESH zombie_nautilus
    RIDE
    TOLD "a ridden zombie nautilus", SK_NAUTILUS, 0, LONG

    FRESH pig
    RIDE
    QUIET "a pig"
    WORD en, EN_TYPE, 100000
    QUIET "no such type"

    FRESH bee
    mov w0, #TKF_WORLD|TKF_PAUSED
    bl tick
    cmp w0, #0
    cset x0, eq
    CHECK "the game stands still", #0
    ADR x9, ticks
    ldr w20, [x9]
    mov w0, #0
    bl tick
    ADR x9, ticks
    ldr w9, [x9]
    sub w9, w9, w20
    cmp w9, #1
    ccmp w0, #0, #0, eq
    cset x0, eq
    CHECK "the title screen", #0

    mov w0, #0
    CSTR x1, "minecraft:11"
    bl song
    CHECK "the pack's first song", #0
    mov w0, #5000
    ADR x9, _se_song_fn
    ldr x9, [x9]
    blr x9
    cmp x0, #0
    cset x0, eq
    CHECK "past the pack's end", #0
    WORD server, 0, 1
    mov w0, #1
    CSTR x1, "minecraft:second"
    bl song
    CHECK "the server's order", #0
    mov w0, #2
    ADR x9, _se_song_fn
    ldr x9, [x9]
    blr x9
    cmp x0, #0
    cset x0, eq
    CHECK "past the server's end", #0
9:  CSTR x0, "ambient"
    bl _t_done
    LEAVE
