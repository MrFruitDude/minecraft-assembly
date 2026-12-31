; The skeleton trap with every module as the game links it, on a flat world, with an entry of its own instead of main.s:
;   sh test/skeltrap_run.sh OBJECTS         OBJECTS: a folder with every module of the game assembled
; The numbers come from test/skeltrap_ref.py: Horizon has tests of the same names (trap_scatter_tests.rs), but nothing it
; recorded is compared here. Needs the pack made from an installed game, else SKIP.
.include "test.inc"
.include "parity.inc"
.set LAND_DEFS_ONLY, 1
.include "../animal_land.s"
.include "structure.inc"
.include "skelhorse.inc"
.set HX_SHIELD, 588                     ; hostile.s: HX_DIR
.set LB_VISUAL, EN_DATA0+12             ; lightning.s
.set MAINHAND, EN_EQUIP
.set HEAD, EN_EQUIP+5*SK_SIZE
.set R, 4                               ; chunks around the middle
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,layer,16,2
.zerofill __DATA,__bss,near9,72,3
.zerofill __DATA,__bss,horses,8*16,3    ; EN*, in the order they came
.zerofill __DATA,__bss,riders,8*16,3
.zerofill __DATA,__bss,bolts,8*16,3
.zerofill __DATA,__bss,n_kind,16,2      ; horses, riders, bolts, all
.zerofill __DATA,__bss,t_ids,32,2
.set T_HORSE, 0
.set T_SKEL, 4
.set T_BOLT, 8
.set T_BOW, 12
.set T_ATTACK, 16
.set T_KILL, 20
.set T_RAVAGER, 24
.zerofill __DATA,__bss,nw,NW_SIZE,3
.section __TEXT,__const
layers: .asciz "minecraft:bedrock"
        .asciz "minecraft:dirt"
        .asciz "minecraft:dirt"
        .asciz "minecraft:grass_block"
.p2align 3
.include "skeltrap_ref.inc"
.text

; EQ name, a, value or register, index
.macro EQ name, a, b, idx=0
    cmp \a, \b
    cset x0, eq
    CHECK "\name", \idx
.endm
.macro IS cond, name, idx=0
    cset x0, \cond
    CHECK "\name", \idx
.endm
.macro TID r, k
    ADR \r, t_ids
    ldr w1, [\r, #\k]
.endm
.macro HORSE x, n
    ADR \x, horses
    ldr \x, [\x, #8*\n]
.endm
.macro RIDER x, n
    ADR \x, riders
    ldr \x, [\x, #8*\n]
.endm

; land(): the flat world of the probe, lit by nobody yet
land:
    ENTER
    mov w19, #-R
1:  mov w20, #-R
2:  mov w0, w19
    mov w1, w20
    bl _world_remove
    bl _chunk_free
    mov w0, w19
    mov w1, w20
    bl _chunk_new
    mov x21, x0
    mov w9, #CS_LIT
    str w9, [x21, #CH_STATE]
    bl _world_insert
    mov w22, #0
3:  mov w23, #0
4:  ADR x0, _lvl_main
    and w9, w23, #15
    add w1, w9, w19, lsl #4
    sub w2, w22, #64
    lsr w9, w23, #4
    add w3, w9, w20, lsl #4
    ADR x9, layer
    ldr w4, [x9, w22, uxtw #2]
    bl _lvl_put
    add w23, w23, #1
    cmp w23, #256
    b.lo 4b
    add w22, w22, #1
    cmp w22, #4
    b.lo 3b
    mov w9, #BIOME_PLAINS
    dup v0.16b, w9
    add x10, x21, #CH_BIOME
    mov w11, #16
5:  str q0, [x10], #16
    subs w11, w11, #1
    b.ne 5b
    add w20, w20, #1
    cmp w20, #R
    b.le 2b
    add w19, w19, #1
    cmp w19, #R
    b.le 1b
    LEAVE

; light(): every chunk but the outermost
light:
    ENTER
    mov w19, #-R+1
1:  mov w20, #-R+1
2:  ADR x21, near9
    mov w22, #0
3:  mov w9, #3
    udiv w10, w22, w9
    msub w11, w10, w9, w22
    add w0, w19, w11
    sub w0, w0, #1
    add w1, w20, w10
    sub w1, w1, #1
    bl _world_get_chunk
    str x0, [x21, w22, uxtw #3]
    add w22, w22, #1
    cmp w22, #9
    b.lo 3b
    mov x0, x21
    bl _light_chunk
    add w20, w20, #1
    cmp w20, #R
    b.lt 2b
    add w19, w19, #1
    cmp w19, #R
    b.lt 1b
    LEAVE


; player(d0 x, d1 y, d2 z, w0 more TIF_*, or -1: nobody is there)
player:
    ADR x9, pl
    stp d0, d1, [x9, #PL_POS]
    str d2, [x9, #PL_POS+16]
    stp d0, d1, [x9, #PL_PREV]
    str d2, [x9, #PL_PREV+16]
    MOV32 w10, 0x3fcf5c29               ; 1.62
    str w10, [x9, #PL_EYE]
    ADR x11, _ai_player
    mov w10, #(TIF_ALIVE | TIF_PLAYER | TIF_PRESENT)
    orr w10, w10, w0
    cmn w0, #1
    csel w10, wzr, w10, eq
    str w10, [x11, #PV_FLAGS]
    fmov s3, #20.0
    str s3, [x11, #PV_HEALTH]
    str d0, [x11, #PV_POS]
    str d1, [x11, #PV_POS+8]
    str d2, [x11, #PV_POS+16]
    LFD d4, 0x3fd3333333333333          ; 0.3
    LFD d5, 0x3ffccccccccccccd          ; 1.8
    fsub d16, d0, d4
    fadd d17, d0, d4
    fsub d18, d2, d4
    fadd d19, d2, d4
    fadd d20, d1, d5
    stp d16, d1, [x11, #PV_BOX]
    stp d18, d17, [x11, #PV_BOX+16]
    stp d20, d19, [x11, #PV_BOX+32]
    LFD d6, 0x3ff9eb8520000000
    fadd d6, d1, d6
    str d6, [x11, #PV_EYEY]
    fmov d6, #1.0
    str d6, [x11, #PV_VIS]
    ADR x10, _lvl_main
    str x10, [x11, #PV_LEVEL]
    MOV32 w10, 0x7fffffff
    str w10, [x11, #PV_ID]
    ret

; count(): fills horses, riders, bolts and n_kind
count:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, n_kind
    stp xzr, xzr, [x9]
    ADR x0, _lvl_main
    ADR x1, Lone
    mov x2, #0
    bl _ent_each
    ldp x29, x30, [sp], #16
    ret
Lone:
    ADR x9, n_kind
    ldr w10, [x9, #12]
    add w10, w10, #1
    str w10, [x9, #12]
    ldr w11, [x0, #EN_TYPE]
    ADR x12, t_ids
    ADR x13, horses
    mov w14, #0
1:  ldr w15, [x12, w14, uxtw #2]
    cmp w15, w11
    b.eq 2f
    add x13, x13, #8*16
    add w14, w14, #1
    cmp w14, #3
    b.lo 1b
    ret
2:  ldr w10, [x9, w14, uxtw #2]
    cmp w10, #16
    b.hs 3f
    str x0, [x13, w10, uxtw #3]
3:  add w10, w10, #1
    str w10, [x9, w14, uxtw #2]
    ret

; tick(w0 n): as survive.s does it, without a player's own turn
tick:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov w19, w0
1:  ADR x9, _sv_vit
    stp wzr, wzr, [x9, #VT_INVUL]
    fmov s0, #20.0
    str s0, [x9, #VT_HEALTH]
    ADR x0, _lvl_main
    bl _ent_tick_all
    CKCALL _veh_after
    ADR x0, _lvl_main
    CKCALL _trap_tick
    subs w19, w19, #1
    b.ne 1b
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; clear(): nobody is in the level, nobody rides, the player is far away
clear:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, _lvl_main
    bl _ent_clear
    bl _veh_reset
    ADR x9, _skelhorse_traps
    str wzr, [x9]
    LFD d0, 0x40b3880000000000          ; 5000
    fmov d1, #-20.0
    fmov d2, d0
    mov w0, #0
    bl player
    ldp x29, x30, [sp], #16
    ret

; put() -> x0 the horse a bolt puts down at 8 -60 8
put:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _bolt_trap_fn
    ldr x16, [x9]
    ADR x0, _lvl_main
    mov w1, #8
    mov w2, #-60
    mov w3, #8
    bl _ck_call
    bl count
    HORSE x0, 0
    ldp x29, x30, [sp], #16
    ret
; near(d0 how far away along x): the player beside it
.macro NEAR bits, flags=0
    LFD d3, \bits
    fmov d0, #8.0
    fadd d0, d0, d3
    LFD d1, 0xc04e000000000000          ; -60
    fmov d2, #8.0
    mov w0, #\flags
    bl player
.endm

; ---------------------------------------------------------------- what a bolt puts down, and who sets it off
Tput:
    ENTER
    bl clear
    ADR x0, _lvl_main+LVL_RNG
    mov w1, #4242
    bl _lr_seed
    bl put
    mov x19, x0
    ADR x9, n_kind
    ldr w10, [x9, #12]
    EQ "one entity", w10, #1
    cbz x19, 99f
    ADR x20, R_yaw
    ldr w9, [x19, #EN_YAW]
    ldr w10, [x20]
    EQ "its yaw is the level's first draw", w9, w10
    ldr w9, [x19, #EN_BODYYAW]
    EQ "body", w9, w10
    ldr w9, [x19, #EN_HEADYAW]
    ldr w10, [x20]
    EQ "head", w9, w10
    ADR x0, _lvl_main+LVL_RNG
    bl _lr_long
    ldr x10, [x20, #8]
    EQ "and the only one", x0, x10
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fmov d3, #8.0
    fcmp d0, d3
    fccmp d2, d3, #0, eq
    LFD d3, 0xc04e000000000000
    fccmp d1, d3, #0, eq
    IS eq, "on the corner of the block"
    ldrh w9, [x19, #LX_BITS]
    tst w9, #LXB_TRAP
    IS ne, "a trap"
    ldr w9, [x19, #LX_AGE]
    EQ "grown", w9, #0
    mov w0, #3
    bl tick
    bl count
    ADR x9, n_kind
    ldr w10, [x9, #12]
    EQ "nobody near: nothing happens", w10, #1
    ldr w9, [x19, #LX_TRAPT]
    EQ "three ticks as a trap", w9, #3
.macro HOLDS name, bits, flags
    NEAR \bits, \flags
    ADR x9, _skelhorse_traps
    mov w10, #1
    str w10, [x9]
    ADR x0, _lvl_main
    CKCALL _trap_tick
    bl count
    ADR x9, n_kind
    ldr w10, [x9, #12]
    EQ "\name", w10, #1
.endm
    ldp d0, d1, [x19, #EN_POS]          ; it may have walked: back to its place
    fmov d3, #8.0
    str d3, [x19, #EN_POS]
    LFD d1, 0xc04e000000000000
    str d1, [x19, #EN_POS+8]
    str d3, [x19, #EN_POS+16]
    HOLDS "ten blocks are not near", 0x4024000000000000, 0
    HOLDS "a spectator", 0x4000000000000000, TIF_SPECTATOR
    HOLDS "nobody there", 0x4000000000000000, -1
    NEAR 0x4000000000000000
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    and w10, w10, #~TIF_ALIVE
    str w10, [x9, #PV_FLAGS]
    ADR x9, _skelhorse_traps
    mov w10, #1
    str w10, [x9]
    ADR x0, _lvl_main
    CKCALL _trap_tick
    bl count
    ADR x9, n_kind
    ldr w10, [x9, #12]
    EQ "a dead player", w10, #1
    NEAR 0x4023fffffffffffe             ; the last number below ten but one
    ADR x9, _skelhorse_traps
    mov w10, #1
    str w10, [x9]
    ADR x0, _lvl_main
    CKCALL _trap_tick
    bl count
    ADR x9, n_kind
    ldr w10, [x9, #12]
    EQ "just below ten: four horses, four riders, a bolt", w10, #9
99: LEAVE

; ---------------------------------------------------------------- four horsemen
; spring() -> a trap set off at once, the first horse's random seeded with 777
spring:
    ENTER
    bl clear
    ADR x0, _lvl_main+LVL_RNG
    mov w1, #4242
    bl _lr_seed
    bl put
    mov x19, x0
    mov w1, #777
    add x0, x19, #EN_RNG
    bl _lr_seed
    NEAR 0x4014000000000000             ; 5
    ADR x9, _skelhorse_traps
    mov w10, #1
    str w10, [x9]
    ADR x0, _lvl_main
    CKCALL _trap_tick
    bl count
    LEAVE
Tspring:
    ENTER
    bl spring
    ADR x9, n_kind
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    cmp w10, #4
    ccmp w11, #4, #0, eq
    ccmp w12, #1, #0, eq
    IS eq, "four horses, four skeletons, one bolt"
    ADR x9, n_kind
    ldr w9, [x9, #4]
    cmp w9, #4
    b.ne 99f
    ADR x9, bolts
    ldr x9, [x9]
    ldr w9, [x9, #LB_VISUAL]
    EQ "the bolt is only to be seen", w9, #1
    ADR x25, R_push
    mov w20, #0
1:  ADR x9, horses
    ldr x21, [x9, w20, uxtw #3]
    ADR x9, riders
    ldr x22, [x9, w20, uxtw #3]
    ldr w0, [x22, #EN_ID]
    bl _veh_of
    ldr w9, [x21, #EN_ID]
    EQ "each rides its own", w0, w9, x20
    ldrh w9, [x21, #LX_BITS]
    tst w9, #LXB_TRAP
    IS eq, "no trap any more", x20
    ldr w9, [x21, #LD_FLAGS]
    tst w9, #LDF_TAME
    IS ne, "tame", x20
    ldr w9, [x21, #LX_AGE]
    EQ "grown", w9, #0, x20
    ldr w9, [x22, #EN_FLAGS]
    tst w9, #EF2_PERSIST
    IS ne, "the rider stays", x20
    ldr w9, [x22, #HX_SHIELD]
    EQ "nothing hurts the rider for 60 ticks", w9, #60, x20
    ldrh w9, [x21, #LX_SHIELD]
    mov w10, #60
    cmp w20, #0
    csel w10, wzr, w10, eq
    EQ "nor the new horses", w9, w10, x20
    ldr w9, [x22, #MAINHAND+SK_ITEM]
    ldr w10, [x22, #MAINHAND+SK_COUNT]
    ADR x11, t_ids
    ldr w11, [x11, #T_BOW]
    cmp w9, w11
    ccmp w10, #1, #0, eq
    IS eq, "a bow", x20
    ldr x9, [x22, #MAINHAND+SK_COMP]
    cmp x9, #0
    IS ne, "enchanted", x20
    ldr w9, [x22, #HEAD+SK_COUNT]
    EQ "a helmet", w9, #1, x20
    ldr x9, [x22, #HEAD+SK_COMP]
    cmp x9, #0
    IS ne, "enchanted too", x20
    cbz w20, 2f
    ldr w9, [x21, #EN_FLAGS]
    tst w9, #EF2_PERSIST
    IS ne, "the new horses stay", x20
    ldr x9, [x21, #EN_VEL]
    ldr x10, [x25], #8
    EQ "pushed along x", x9, x10, x20
    ldr x9, [x21, #EN_VEL+16]
    ldr x10, [x25], #8
    EQ "pushed along z", x9, x10, x20
    ldr x9, [x21, #LX_JUMP]
    cmp x9, #0
    IS ne, "its own jump strength", x20
2:  add w20, w20, #1
    cmp w20, #4
    b.lo 1b
    HORSE x0, 0
    add x0, x0, #EN_RNG
    bl _lr_long
    ldr x10, [x25]
    EQ "six pairs drawn from the first horse and no more", x0, x10

    ; and on they ride
    bl spring
    mov w23, #0
3:  mov w0, #1
    bl tick
    mov w20, #0
4:  ADR x9, horses
    ldr x21, [x9, w20, uxtw #3]
    ADR x9, riders
    ldr x22, [x9, w20, uxtw #3]
    ldr w9, [x21, #EN_FLAGS]
    ldr w10, [x22, #EN_FLAGS]
    and w9, w9, w10
    tbz w9, #0, 5f
    LDW s0, x21, LD_D7               ; not while it rears: Tseats has that
    fcmp s0, #0.0
    b.ne 5f
    ldp d0, d1, [x21, #EN_POS]
    ldr d2, [x21, #EN_POS+16]
    ldp d3, d4, [x22, #EN_POS]
    ldr d5, [x22, #EN_POS+16]
    fcmp d0, d3
    fccmp d2, d5, #0, eq
    IS eq, "the rider is over its horse", x23
    fsub d1, d4, d1
    LFD d3, 0x3fe3cccce0000000          ; 1.31875f - 0.7f
    fabd d1, d1, d3
    LFD d3, 0x3ee4f8b588e368f1          ; 1e-5
    fcmp d1, d3
    IS lt, "0.61875 above its feet", x23
    ldr w9, [x21, #EN_BODYYAW]
    ldr w10, [x22, #EN_BODYYAW]
    EQ "its body turns with the horse's", w9, w10, x23
5:  add w20, w20, #1
    cmp w20, #4
    b.lo 4b
    add w23, w23, #1
    cmp w23, #40
    b.lo 3b
    HORSE x9, 1                         ; the pushes took them apart
    HORSE x10, 2
    ldr d0, [x9, #EN_POS]
    ldr d1, [x10, #EN_POS]
    fabd d0, d0, d1
    ldr d1, [x9, #EN_POS+16]
    ldr d2, [x10, #EN_POS+16]
    fabd d1, d1, d2
    fadd d0, d0, d1
    fmov d1, #0.5
    fcmp d0, d1
    IS gt, "they are no longer on one spot"
    ; the player goes 15 blocks away: they come after it, and stop short of 8
    bl count
    HORSE x9, 0
    ldp d0, d1, [x9, #EN_POS]
    ldr d2, [x9, #EN_POS+16]
    fmov d3, #15.0
    fadd d0, d0, d3
    mov w0, #0
    bl player
    HORSE x9, 0
    ldr x9, [x9, #EN_AI]
    ldr w9, [x9, #AI_FLAGS]
    tst w9, #AIF_MOBRIDER
    IS ne, "the horse knows it carries a mob"
    HORSE x9, 0
    ldr x9, [x9, #EN_AI]
    ldr w9, [x9, #AI_GOALDIS]
    and w9, w9, #(GF_MOVE | GF_JUMP | GF_LOOK)
    EQ "and leaves the way to it", w9, #(GF_MOVE | GF_JUMP | GF_LOOK)
    fmov d8, #15.0                      ; the least distance so far
    mov w23, #200
6:  mov w0, #1
    bl tick
    HORSE x9, 0
    ldr d0, [x9, #EN_POS]
    ldr d1, [x9, #EN_POS+16]
    ADR x10, _ai_player
    ldr d2, [x10, #PV_POS]
    ldr d3, [x10, #PV_POS+16]
    fsub d0, d0, d2
    fsub d1, d1, d3
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fsqrt d0, d0
    fminnm d8, d8, d0
    subs w23, w23, #1
    b.ne 6b
    fmov d1, #8.0
    fcmp d8, d1
    IS lt, "it came within eight blocks"
    fmov d1, #6.5
    fcmp d8, d1
    IS gt, "and stopped there"
    ; its rider gone it is its own master again
    RIDER x0, 0
    bl _ent_remove
    mov w0, #2
    bl tick
    mov w23, #100                       ; one that eats (50 ticks) or rears meanwhile thinks of nothing
61: HORSE x9, 0
    ldr x9, [x9, #EN_AI]
    ldr w10, [x9, #AI_FLAGS]
    tst w10, #AIF_MOBRIDER
    b.eq 62f
    mov w0, #1
    bl tick
    subs w23, w23, #1
    b.ne 61b
62: HORSE x9, 0
    ldr x9, [x9, #EN_AI]
    ldr w10, [x9, #AI_FLAGS]
    tst w10, #AIF_MOBRIDER
    IS eq, "nobody on it any more"
    ldr w9, [x9, #AI_GOALDIS]
    tst w9, #(GF_MOVE | GF_JUMP | GF_LOOK)
    IS eq, "its own goals are back"
99: LEAVE

; ---------------------------------------------------------------- sixty ticks
; hit(x0 EN*, w1 damage type, s0 amount, x2 attacker) -> w0
.macro HIT who, dt, by
    mov x0, \who
    ADR x9, t_ids
    ldr w1, [x9, #\dt]
    fmov s0, #1.0
    mov x2, #\by
    CKCALL _ent_hurt
.endm
Tshield:
    ENTER
    bl spring
    HORSE x19, 1
    RIDER x20, 1
.irp who, x19, x20
    mov w9, #59
    str w9, [\who, #EN_AGE]
    ldr w21, [\who, #EN_HEALTH]
    HIT \who, T_ATTACK, 1
    EQ "refused at 59", w0, #0
    ldr w9, [\who, #EN_HEALTH]
    EQ "and not hurt", w9, w21
    HIT \who, T_ATTACK, 0
    EQ "nor by nobody", w0, #0
    ADR x9, _ai_player                  ; a player in creative mode gets through
    ldr w10, [x9, #PV_FLAGS]
    orr w10, w10, #TIF_CREATIVE
    str w10, [x9, #PV_FLAGS]
    HIT \who, T_ATTACK, 0
    EQ "its mode helps only when it strikes itself", w0, #0
    HIT \who, T_ATTACK, 1
    EQ "creative", w0, #1
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    and w10, w10, #~TIF_CREATIVE
    str w10, [x9, #PV_FLAGS]
    str wzr, [\who, #EN_INVUL]
    mov w9, #60
    str w9, [\who, #EN_AGE]
    HIT \who, T_ATTACK, 1
    EQ "taken at 60", w0, #1
    str wzr, [\who, #EN_AGE]
    str wzr, [\who, #EN_INVUL]
    HIT \who, T_KILL, 0
    EQ "/kill asks nobody", w0, #1
.endr
    HORSE x19, 0
    HIT x19, T_ATTACK, 1
    EQ "the first horse has no such time", w0, #1
    LEAVE

; ---------------------------------------------------------------- 15 minutes
Tlife:
    ENTER
    bl clear
    bl put
    mov x19, x0
    MOV32 w9, 17998
    str w9, [x19, #LX_TRAPT]
    mov w0, #2
    bl tick
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    IS eq, "18000 ticks are not too many"
    mov w0, #1
    bl tick
    bl count
    ADR x9, n_kind
    ldr w9, [x9]
    EQ "one more is", w9, #0
    bl put
    mov x19, x0
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x19, #EN_FLAGS]
    mov w0, #5
    bl tick
    ldr w9, [x19, #LX_TRAPT]
    EQ "one that stays has no such clock", w9, #0
    LEAVE

; ---------------------------------------------------------------- saving
; again(x0 EN*) -> x0 the same one, written, everybody removed, and read
again:
    ENTER NV_SIZE
    mov x19, x0
    ADR x0, nw
    bl _nbtw_init
    ADR x0, nw
    CSTR x1, ""
    mov x2, x19
    bl _entsave_put
    ADR x0, nw
    bl _nbtw_end
    ADR x0, _lvl_main
    bl _ent_clear
    bl _veh_reset
    mov x0, sp
    ADR x9, nw
    ldp x1, x2, [x9, #NW_BUF]
    bl _nbtr_root
    EQ "a compound", w0, #1
    ADR x0, _lvl_main
    mov x1, sp
    CKCALL _entsave_summon
    mov x19, x0
    ADR x0, nw
    bl _nbtw_free
    bl count
    mov x0, x19
    LEAVE
Tsave:
    ENTER
    bl clear
    bl put
    mov x19, x0
    mov w9, #1234
    str w9, [x19, #LX_TRAPT]
    mov w9, #77
    str w9, [x19, #LX_TEMPER]
    mov x0, x19
    bl again
    mov x19, x0
    add x9, x0, #1
    cmp x9, #1
    IS hi, "the trap is read", x19
    add x9, x19, #1
    cmp x9, #1
    b.ls 99f
    ldrh w9, [x19, #LX_BITS]
    tst w9, #LXB_TRAP
    IS ne, "still a trap"
    ldr w9, [x19, #LX_TRAPT]
    EQ "its time", w9, #1234
    ldr w9, [x19, #LX_TEMPER]
    EQ "its temper", w9, #77
    ldr w9, [x19, #LD_FLAGS]
    tst w9, #LDF_TAME
    IS eq, "not tame"
    bl spring                           ; one of the four, 20 ticks into its 60
    HORSE x19, 2
    RIDER x20, 2
    ldr x22, [x19, #LX_JUMP]
    mov w9, #20
    str w9, [x19, #EN_AGE]
    str w9, [x20, #EN_AGE]
    mov x0, x19
    bl again
    mov x19, x0
    add x9, x0, #1
    cmp x9, #1
    IS hi, "the horseman is read", x19
    add x9, x19, #1
    cmp x9, #1
    b.ls 99f
    ADR x9, n_kind
    ldp w10, w11, [x9]
    cmp w10, #1
    ccmp w11, #1, #0, eq
    IS eq, "both of them"
    ADR x9, n_kind
    ldr w9, [x9, #4]
    cbz w9, 99f
    RIDER x20, 0
    ldr w0, [x20, #EN_ID]
    bl _veh_of
    ldr w9, [x19, #EN_ID]
    EQ "one on the other", w0, w9
    ldrh w9, [x19, #LX_BITS]
    tst w9, #LXB_TRAP
    IS eq, "no trap"
    ldr w9, [x19, #LD_FLAGS]
    tst w9, #LDF_TAME
    IS ne, "tame"
    ldrh w9, [x19, #LX_SHIELD]
    ldr w10, [x19, #EN_AGE]
    sub w9, w9, w10
    EQ "the horse has 40 ticks left", w9, #40
    ldr w9, [x20, #HX_SHIELD]
    ldr w10, [x20, #EN_AGE]
    sub w9, w9, w10
    EQ "the rider too", w9, #40
    ldr w9, [x20, #EN_FLAGS]
    tst w9, #EF2_PERSIST
    IS ne, "it stays"
    ldr x9, [x20, #HEAD+SK_COMP]
    cmp x9, #0
    IS ne, "with its enchantments"
    mov w0, #1
    bl tick
    ldr d0, [x19, #EN_POS]
    ldr d1, [x20, #EN_POS]
    fcmp d0, d1
    IS eq, "and in the saddle"
99: LEAVE

; ---------------------------------------------------------------- the horse alone
; horse() -> x0 a skeleton horse at 8.5 -60 8.5
horse:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl clear
    ADR x0, _lvl_main
    ADR x9, t_ids
    ldr w1, [x9, #T_HORSE]
    LFD d0, 0x4021000000000000
    LFD d1, 0xc04e000000000000
    fmov d2, d0
    bl _ent_spawn
    ldp x29, x30, [sp], #16
    ret
Tfinal:
    ENTER
    bl horse
    mov x19, x0
    ADR x0, _lvl_main+LVL_RNG
    mov w1, #99
    bl _lr_seed
    mov x0, x19
    ADR x1, _lvl_main
    mov w2, #13
    mov x3, #0
    CKCALL _spawn_finalize_any
    ADR x20, R_final
    ldr x9, [x19, #LX_JUMP]
    ldr x10, [x20]
    EQ "jump strength", x9, x10
    ADR x0, _lvl_main+LVL_RNG
    bl _lr_long
    ldr x10, [x20, #8]
    EQ "three draws of its own, then a Mob's", x0, x10
    LEAVE

Tseats:
    ENTER
    bl horse
    mov x19, x0
    bl _land_new                        ; it would clear what is set here
    ADR x0, _lvl_main
    ADR x9, t_ids
    ldr w1, [x9, #T_SKEL]
    LFD d0, 0x4021000000000000
    LFD d1, 0xc04e000000000000
    fmov d2, d0
    bl _ent_spawn
    mov x20, x0
    ADR x21, R_seats
    mov w22, #0
1:  STW wzr, x19, LD_D7
    cbz w22, 2f
    fmov s0, #0.5
    STW s0, x19, LD_D7
2:  str wzr, [x19, #EN_YAW]
    str wzr, [x19, #EN_PYAW]
    cmp w22, #2
    b.ne 3f
    MOV32 w9, 0x42b40000                ; 90
    str w9, [x19, #EN_YAW]
    str w9, [x19, #EN_PYAW]
3:  cmp w22, #3
    b.ne 4f
    mov x0, x19
    mov w1, #-24000
    bl _land_set_age
4:  ldp x9, x10, [x19, #EN_POS]
    ldr x11, [x19, #EN_POS+16]
    stp x9, x10, [x19, #EN_PREV]
    str x11, [x19, #EN_PREV+16]
    mov x0, x19
    mov x1, x20
    MOV32 w9, 0x3f333333                ; 0.7
    fmov s0, w9
    fcvt d0, s0
    CKCALL _mob_seat
    EQ "seated", w0, #1, x22
    mov w23, #0
5:  ldr d1, [x21], #8
    add x9, x20, #EN_POS
    ldr d0, [x9, w23, uxtw #3]
    fabd d0, d0, d1
    LFD d2, 0x3e7ad7f29abcaf48          ; 1e-7
    fcmp d0, d2
    IS lt, "where it sits", x22
    add x9, x20, #EN_PREV
    ldr d0, [x9, w23, uxtw #3]
    fabd d0, d0, d1
    LFD d2, 0x3e7ad7f29abcaf48
    fcmp d0, d2
    IS lt, "and sat", x22
    add w23, w23, #1
    cmp w23, #3
    b.lo 5b
    add w22, w22, #1
    cmp w22, #4
    b.lo 1b
    LEAVE

Tidle:
    ENTER
    bl horse
    mov x19, x0
    ldr w9, [x19, #E_PF]
    orr w9, w9, #PF_NOAI
    str w9, [x19, #E_PF]
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x19, #EN_FLAGS]
    mov x0, x19
    bl _land_new
    strh wzr, [x19, #LX_AMB]
    add x0, x19, #EN_RNG
    mov w1, #31
    bl _lr_seed
    ADR x20, R_idle
    mov w21, #0
1:  mov w0, #1
    bl tick
    ldr x9, [x19, #EN_RNG]
    and x9, x9, #0xffffffffffff
    ldp x10, x22, [x20], #16
    cmp x9, x10
    cset w23, eq
    IS eq, "its random", x21
    LDW w9, x19, LD_D4
    ldrh w10, [x19, #LX_BITS]
    ubfx w11, w10, #LXB_TAIL, #4
    cmp w11, #0
    cset x11, ne
    orr x9, x9, x11, lsl #32
    ubfx x10, x10, #9, #1
    orr x9, x9, x10, lsl #33
    EQ "head, tail and grazing", x9, x22, x21
    ldr w9, [x19, #LD_FLAGS]
    ubfx w9, w9, #13, #1
    ubfx x10, x22, #32, #1
    EQ "the tail as it is drawn", w9, w10, x21
    cbz w23, 9f
    add w21, w21, #1
    cmp w21, #1200
    b.lo 1b
9:  mov w9, #20                         ; up
    strb w9, [x19, #LX_STAND]
    ADR x20, R_rear
    mov w21, #0
2:  LDW w22, x19, LD_D6
    mov w0, #1
    bl tick
    LDW w9, x19, LD_D6
    ldr x10, [x20], #8
    EQ "on its hind legs", w9, w10, x21
    LDW w9, x19, LD_D7
    EQ "and a tick ago", w9, w22, x21
    add w21, w21, #1
    cmp w21, #30
    b.lo 2b
    mov x0, x19                         ; canAgeUp is false
    mov w1, #-5
    bl _land_set_age
    mov w0, #10
    bl tick
    ldr w9, [x19, #LX_AGE]
    EQ "a young one stays young", w9, #-5
    LEAVE

.globl _skeltrap_test
_skeltrap_test:
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init                     ; opens the pack
    cbz w0, 1f
    CSTR x0, "skeltrap: SKIP, no build/pack/26.4.1.pack"
    bl _puts
    mov w0, #0
    LEAVE
1:  bl _jm_init
    bl _dm_init
    bl _name_init
    bl _sv_init
    cbnz w0, 8f
    ADR x0, _spawn_biome_fn
    bl _gen_biome_hook
    bl _al_init
    cbz w0, 11f
8:  CSTR x0, "the data pack is not complete"
    bl _rt_panic
11: CKCALL _trap_init
    CKCALL _bolt_init                   ; after it in main.s
    ADR x20, layer
    ADR x21, layers
2:  mov x0, x21
    bl _st_find
    str w0, [x20], #4
    mov x0, x21
    bl _strlen
    add x21, x21, x0
    add x21, x21, #1
    ADR x9, layer+16
    cmp x20, x9
    b.lo 2b
    ADR x20, t_ids
.irp k, T_HORSE, T_SKEL, T_BOLT, T_RAVAGER
    .if \k == T_HORSE
    CSTR x0, "minecraft:skeleton_horse"
    .elseif \k == T_SKEL
    CSTR x0, "minecraft:skeleton"
    .elseif \k == T_BOLT
    CSTR x0, "minecraft:lightning_bolt"
    .else
    CSTR x0, "minecraft:ravager"
    .endif
    bl _ent_find
    str w0, [x20, #\k]
.endr
    CSTR x0, "minecraft:bow"
    bl _item_find
    str w0, [x20, #T_BOW]
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:player_attack"
    bl _reg_find
    str w0, [x20, #T_ATTACK]
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:generic_kill"
    bl _reg_find
    str w0, [x20, #T_KILL]
    ADR x0, _sv_inv
    bl _inv_clear
    ADR x0, _sv_vit
    bl _vit_init
    ADR x0, pl
    ADR x1, _lvl_main
    ADR x2, _sv_inv
    bl _vit_bind
    ADR x0, pl
    ADR x1, _sv_vit
    ADR x2, _sv_inv
    ADR x3, _lvl_main
    bl _ent_set_player
    ADR x0, pl
    ADR x1, _lvl_main
    bl _al_enter
    ADR x0, pl
    ADR x1, _lvl_main
    ADR x2, _sv_vit
    ADR x3, _sv_inv
    bl _iu_enter
    bl land
    ADR x19, _lvl_main
    ldr w9, [x19, #LVL_FLAGS]           ; there is a sky
    orr w9, w9, #1
    str w9, [x19, #LVL_FLAGS]
    bl light
    MOV32 w9, 18000                     ; night: nobody burns
    str x9, [x19, #LVL_DAYTIME]
    mov w9, #2
    str w9, [x19, #LVL_DIFFICULTY]
    mov x0, x19
    bl _al_darken
    ADR x9, _ai_world
    mov w10, #AWF_GRIEF
    mov w11, #-63
    stp w10, w11, [x9]
    str w0, [x9, #AW_DARKEN]
    bl Tput
    mov x0, #0
    bl _fflush
    bl Tspring
    mov x0, #0
    bl _fflush
    bl Tshield
    mov x0, #0
    bl _fflush
    bl Tlife
    mov x0, #0
    bl _fflush
    bl Tsave
    mov x0, #0
    bl _fflush
    bl Tfinal
    mov x0, #0
    bl _fflush
    bl Tseats
    mov x0, #0
    bl _fflush
    bl Tidle
    mov x0, #0
    bl _fflush
    mov x0, #0
    bl _fflush
    CSTR x0, "skeltrap"
    bl _t_done
    LEAVE
