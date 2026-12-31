; Minecarts, a part of vehicle.s (included there at the end: it uses its local helpers).
; Ported from reference/horizon crates/horizon-gameplay/src/minecarts.rs, minecarts/seat.rs and
; crates/horizon-client/src/game/entities/{minecarts.rs,minecart_moves.rs,minecarts/*.rs}: the movement of
; OldMinecartBehavior. Not here: the minecart_improvements experiment, command blocks and spawners in carts.

.section __TEXT,__const
.p2align 3
; AbstractMinecart.EXITS: two ends {x, y, z, 0} per shape
Lexits:
    .byte 0,0,-1,0,  0,0,1,0            ; north_south
    .byte -1,0,0,0,  1,0,0,0            ; east_west
    .byte -1,-1,0,0, 1,0,0,0            ; ascending_east
    .byte -1,0,0,0,  1,-1,0,0           ; ascending_west
    .byte 0,0,-1,0,  0,-1,1,0           ; ascending_north
    .byte 0,-1,-1,0, 0,0,1,0            ; ascending_south
    .byte 0,0,1,0,   1,0,0,0            ; south_east
    .byte 0,0,1,0,   -1,0,0,0           ; south_west
    .byte 0,0,-1,0,  -1,0,0,0           ; north_west
    .byte 0,0,-1,0,  1,0,0,0            ; north_east
Lshapes:
    .asciz "north_south"
    .asciz "east_west"
    .asciz "ascending_east"
    .asciz "ascending_west"
    .asciz "ascending_north"
    .asciz "ascending_south"
    .asciz "south_east"
    .asciz "south_west"
    .asciz "north_west"
    .asciz "north_east"
.p2align 3
Lslide:     .double 0.0078125
Lslidew:    .double 0.0015625
Lkeepride:  .double 0.997
Lkeep96:    .double 0.96
Lkeep98:    .double 0.98
Lkeep8:     .double 0.8
Lboost:     .double 0.06
Lhurl:      .double 0.009999999776482582        ; (double)0.1f squared
Lkeep95:    .double 0.95
Lpi:        .double 3.141592653589793
Lhalt:      .double 0.03
L1em4:      .double 1.0e-4
Lcartp4:    .double 0.4
Lcartp1:    .double 0.1
Lminlen:    .double 9.999999747378752e-6
.text
; _veh_rails: u8 per block state: shape + 1 (0 = no rail), bit 4 powered, bits 5-6 RK_*
.zerofill __DATA,__common,_veh_rails,65536,4
.globl _veh_rails
.set RK_POWERED, 1
.set RK_DETECTOR, 2
.set RK_ACTIVATOR, 3
.zerofill __DATA,__bss,cart_ids,64,3
.zerofill __DATA,__bss,cart_met,16,3    ; u32 cactus, fire, soul fire, lava cauldron: how often the ticking cart met one

; Lcart_init(): called once by _veh_init
Lcart_init:
    ENTER 32
    ADR x19, cart_ids
    CSTR x0, "minecraft:entity.tnt.primed"
    bl _snd_find
    str w0, [x19, #CI_PRIMED]
    mov w0, #1
    CSTR x1, "minecraft:furnace_minecart_fuel"
    bl _tag_find
    str w0, [x19, #CI_FUEL]
    mov w0, #5
    CSTR x1, "minecraft:is_explosion"
    bl _tag_find
    str w0, [x19, #CI_BLAST]
    CSTR x0, "minecraft:furnace[facing=north,lit=true]"
    bl _st_find
    str w0, [x19, #CI_LIT]
    CSTR x0, "minecraft:minecart"
    bl _item_find
    str w0, [x19, #CI_PLAIN]
    CSTR x0, "minecraft:villager"
    bl _ent_find
    str w0, [x19, #CI_VILLAGER]
    CSTR x0, "minecraft:wandering_trader"
    bl _ent_find
    str w0, [x19, #CI_TRADER]
    CSTR x0, "minecraft:shulker"
    bl _ent_find
    str w0, [x19, #CI_SHULKER]
    CSTR x0, "minecraft:iron_golem"
    bl _ent_find
    str w0, [x19, #CI_GOLEM]
    CSTR x0, "minecraft:particle_type"
    CSTR x1, "minecraft:large_smoke"
    bl _reg_find
    bl _pt_type
    str w0, [x19, #CI_SMOKE]
    CSTR x0, "minecraft:particle_type"
    CSTR x1, "minecraft:smoke"
    bl _reg_find
    bl _pt_type
    str w0, [x19, #CI_PUFF]
    ; every state of every rail
    mov w0, #0
    CSTR x1, "minecraft:rails"
    bl _tag_find
    tbnz w0, #31, 9f
    mov w20, w0
    ADR x21, _ent_g
    ldr x22, [x21, #G_BLOCKS]
    mov w23, #0
1:  ldr w9, [x21, #G_NBLOCKS]
    cmp w23, w9
    b.hs 9f
    mov w0, w20
    mov w1, w23
    bl _tag_has
    cbz w0, 6f
    ldr w0, [x22, #BK_NAME]
    bl _pack_str
    mov x24, x0
    mov w25, #0
    CSTR x1, "powered_rail"
    bl _strstr
    cbz x0, 2f
    mov w25, #RK_POWERED
2:  mov x0, x24
    CSTR x1, "detector_rail"
    bl _strstr
    cbz x0, 3f
    mov w25, #RK_DETECTOR
3:  mov x0, x24
    CSTR x1, "activator_rail"
    bl _strstr
    cbz x0, 4f
    mov w25, #RK_ACTIVATOR
4:  ldp w26, w27, [x22, #BK_FIRST]
5:  cbz w27, 6f
    sub w27, w27, #1
    lsl w28, w25, #5
    mov w0, w26
    CSTR x1, "shape"
    bl _st_get_str
    bl Lshape
    orr w28, w28, w0
    mov w0, w26
    CSTR x1, "powered"
    bl _st_get_str
    cbz x0, 51f
    ldrb w9, [x0]
    cmp w9, #'t'
    b.ne 51f
    orr w28, w28, #16
51: lsr w9, w26, #16
    cbnz w9, 52f
    ADR x9, _veh_rails
    strb w28, [x9, w26, uxtw]
52: add w26, w26, #1
    b 5b
6:  add x22, x22, #BK_SIZE
    add w23, w23, #1
    b 1b
9:  LEAVE

; Lshape(x0 cstr or 0) -> w0 1..10: a word that is no shape counts as north_south
Lshape:
    ENTER
    mov x19, x0
    cbz x19, 8f
    ADR x20, Lshapes
    mov w21, #1
1:  mov x0, x19
    mov x1, x20
    bl _strcmp
    cbz w0, 7f
2:  ldrb w9, [x20], #1
    cbnz w9, 2b
    add w21, w21, #1
    cmp w21, #10
    b.ls 1b
8:  mov w21, #1
7:  mov w0, w21
    LEAVE

; Lcart_make(x0 EN*): the constructor's values, the first time only. Leaf, keeps x0
Lcart_make:
    ldr w9, [x0, #C_FLAGS]
    tbnz w9, #0, 1f
    mov w9, #(CF_MADE | CF_FIRST)
    str w9, [x0, #C_FLAGS]
    mov w9, #1
    str w9, [x0, #V_HDIR]
    fmov s16, #4.0
    fmov s17, #1.0
    str s16, [x0, #C_POWER]
    str s17, [x0, #C_SPEEDF]
1:  ret

; ---------------------------------------------------------------- rails

; Lrail(x0 LVL*, w1 x, w2 y, w3 z) -> w0 its byte of _veh_rails, 0 = no rail there
Lrail:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _lvl_get
    lsr w9, w0, #16
    ADR x10, _veh_rails
    and w11, w0, #0xffff
    ldrb w10, [x10, w11, uxtw]
    cmp w9, #0
    csel w0, w10, wzr, eq
    ldp x29, x30, [sp], #16
    ret

; Lrail_at(x20 LVL*, d0 x, d1 y, d2 z) -> w0 the rail under that point or in its block, 0 = none; w1-w3 where. Keeps d0-d2
Lrail_at:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp d0, d1, [sp, #32]
    str d2, [sp, #48]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    sub w2, w2, #1
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    mov x0, x20
    bl Lrail
    cbnz w0, 1f
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    add w2, w2, #1
    str w2, [sp, #20]
    mov x0, x20
    bl Lrail
1:  ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    ldp d0, d1, [sp, #32]
    ldr d2, [sp, #48]
    ldp x29, x30, [sp], #64
    ret

; Lends(w0 rail) -> x10 its two ends, w9 its shape 0..9. Leaf
Lends:
    and w9, w0, #15
    sub w9, w9, #1
    ADR x10, Lexits
    add x10, x10, w9, uxtw #3
    ret

; d\n = \base + 0.5 + the exit's coordinate / 2; d6 is 0.5. Clobbers w9, d7
.macro ENDAT n, base, off, half=d6
    ldrsb w9, [x10, #\off]
    scvtf d7, w9
    fmul d7, d7, d6
    fadd d\n, \base, \half
    fadd d\n, d\n, d7
.endm
; Lalong(x10 ends, w1 x, w2 y, w3 z, d0 x, d2 z) -> d16-d18 the first end, d19-d21 from there to the other one (y
; twice), d22 how far along the point is. Leaf, keeps d0-d2
Lalong:
    scvtf d3, w1
    scvtf d4, w2
    scvtf d5, w3
    fmov d6, #0.5
    mov x9, #0x3fb0000000000000     ; 0.0625
    fmov d23, x9
    ENDAT 16, d3, 0
    ENDAT 17, d4, 1, d23
    ENDAT 18, d5, 2
    ENDAT 19, d3, 4
    ENDAT 20, d4, 5, d23
    ENDAT 21, d5, 6
    fsub d19, d19, d16
    fsub d20, d20, d17
    fadd d20, d20, d20
    fsub d21, d21, d18
    fsub d22, d2, d5
    fcmp d19, #0.0
    b.eq 1f
    fsub d22, d0, d3
    fcmp d21, #0.0
    b.eq 1f
    fsub d22, d0, d16
    fmul d22, d22, d19
    fsub d23, d2, d18
    fmul d23, d23, d21
    fadd d22, d22, d23
    fadd d22, d22, d22
1:  ret

; Lrail_pos(x20 LVL*, d0 x, d1 y, d2 z) -> w0 1 and d0-d2 the point on the rail, or 0 (getPos)
Lrail_pos:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lrail_at
    cbz w0, 9f
    bl Lends
    bl Lalong
    fmul d0, d19, d22
    fadd d0, d16, d0
    fmul d1, d20, d22
    fadd d1, d17, d1
    fmul d2, d21, d22
    fadd d2, d18, d2
    fmov d3, #1.0
    fadd d3, d1, d3
    fadd d4, d1, d6                 ; + 0.5
    fcmp d20, #0.0
    fcsel d1, d3, d1, mi
    fcsel d1, d4, d1, gt
    mov w0, #1
9:  ldp x29, x30, [sp], #16
    ret

; Lrail_off(x20 LVL*, d0 x, d1 y, d2 z, d3 how far) -> as Lrail_pos, for the point that far along the rail (getPosOffs)
Lrail_off:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str d3, [sp, #16]
    bl Lrail_at
    cbz w0, 9f
    bl Lends
    scvtf d1, w2
    fmov d4, #1.0
    fadd d4, d1, d4
    sub w9, w9, #2
    cmp w9, #3
    fcsel d1, d4, d1, ls
    ldrsb w11, [x10]
    ldrsb w12, [x10, #4]
    sub w11, w12, w11
    scvtf d4, w11
    ldrsb w11, [x10, #2]
    ldrsb w12, [x10, #6]
    sub w11, w12, w11
    scvtf d5, w11
    fmul d6, d4, d4
    fmul d7, d5, d5
    fadd d6, d6, d7
    fsqrt d6, d6
    fdiv d4, d4, d6
    fdiv d5, d5, d6
    ldr d3, [sp, #16]
    fmul d4, d4, d3
    fadd d0, d0, d4
    fmul d5, d5, d3
    fadd d2, d2, d5
    bl Lstep_y
    bl Lrail_pos
9:  ldp x29, x30, [sp], #32
    ret

; Lstep_y(x10 ends, w1 x, w3 z of the rail, d0 x, d1 y, d2 z) -> d1: past the lower end of a slope it goes one down. Leaf
Lstep_y:
    fcvtms w11, d0
    sub w11, w11, w1
    fcvtms w12, d2
    sub w12, w12, w3
    ldrsb w9, [x10, #1]
    cbz w9, 1f
    ldrsb w13, [x10]
    ldrsb w14, [x10, #2]
    cmp w11, w13
    ccmp w12, w14, #0, eq
    b.eq 2f
1:  ldrsb w9, [x10, #5]
    cbz w9, 3f
    ldrsb w13, [x10, #4]
    ldrsb w14, [x10, #6]
    cmp w11, w13
    ccmp w12, w14, #0, eq
    b.ne 3f
2:  scvtf d3, w9
    fadd d1, d1, d3
3:  ret

; ---------------------------------------------------------------- the move

; Lmax(x19 cart) -> d0 how far it goes in a tick at most. Leaf
Lmax:
    LITD d0, Lcartp4
    LITD d1, Lpoint2
    ldr w9, [x19, #C_FLAGS]
    tst w9, #CF_WATER
    fcsel d0, d1, d0, ne
    fmov d1, #0.5
    fmov d2, #0.75
    fcsel d1, d2, d1, ne
    fmul d1, d0, d1
    ldr w9, [x19, #EN_TYPE]
    ADR x10, _veh_kind
    ldr w9, [x10, w9, uxtw #2]
    tst w9, #VK_FURNACE
    fcsel d0, d1, d0, ne
    ret

; Lspeed(x19) -> d0 sqrt(x * x + z * z) of its motion, d1 x, d2 z. Leaf
Lspeed:
    ldr d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    fmul d0, d1, d1
    fmul d3, d2, d2
    fadd d0, d0, d3
    fsqrt d0, d0
    ret

; Lgo(x19 cart, x20 LVL*, const double want[3]): AbstractMinecart.move: Entity.move, what the blocks there do, the fall
.set GO_WANT, 0
.set GO_MOVED, 24
.set GO_FROM, 48
Lgo:
    ENTER 80
    ldp d0, d1, [x0]
    ldr d2, [x0, #16]
    ; cobwebs spend the speed
    add x9, x19, #E_STUCK
    ldp d3, d4, [x9]
    ldr d5, [x9, #16]
    fmul d6, d3, d3
    fmul d7, d4, d4
    fadd d6, d6, d7
    fmul d7, d5, d5
    fadd d6, d6, d7
    LITD d7, Leps
    fcmp d6, d7
    b.le 1f
    fmul d0, d0, d3
    fmul d1, d1, d4
    fmul d2, d2, d5
    stp xzr, xzr, [x9]
    str xzr, [x9, #16]
    stp xzr, xzr, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+16]
1:  stp d0, d1, [sp, #GO_WANT]
    str d2, [sp, #GO_WANT+16]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    stp d0, d1, [sp, #GO_FROM]
    str d2, [sp, #GO_FROM+16]
    mov x0, x19
    add x1, sp, #GO_WANT
    add x2, sp, #GO_MOVED
    fmov d0, #2.0
    bl Lcollide
    add x0, sp, #GO_WANT
    add x1, sp, #GO_MOVED
    bl _ent_applies
    cbz w0, 2f
    ldp d0, d1, [sp, #GO_FROM]
    ldr d2, [sp, #GO_FROM+16]
    ldp d3, d4, [sp, #GO_MOVED]
    ldr d5, [sp, #GO_MOVED+16]
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    stp d0, d1, [x19, #EN_POS]
    str d2, [x19, #EN_POS+16]
2:  ldr d0, [sp, #GO_WANT+8]
    ldr d1, [sp, #GO_MOVED+8]
    fcmp d1, d0
    cset w21, ne                    ; stopped upwards or downwards
    fcmp d0, #0.0
    cset w22, mi
    fcmp d1, d0
    csel w22, w22, wzr, gt          ; on the ground
    ; sideways
    LITD d6, L1em5
    mov w23, #0
.irp i, 0,16
    ldr d0, [sp, #GO_WANT+\i]
    ldr d1, [sp, #GO_MOVED+\i]
    fsub d0, d1, d0
    fabs d0, d0
    fcmp d0, d6
    b.lt 3f
    mov w23, #1
    str xzr, [x19, #EN_VEL+\i]
3:
.endr
    cbz w21, 4f
    str xzr, [x19, #EN_VEL+8]
4:  ldr w9, [x19, #EN_FLAGS]
    bfi w9, w22, #1, #1             ; EF2_GROUND, HCOLLIDE, VCOLLIDE
    bfi w9, w23, #2, #1
    bfi w9, w21, #3, #1
    str w9, [x19, #EN_FLAGS]
    mov x0, x19
    add x1, sp, #GO_MOVED
    bl _ent_support
    bl Lmet
    ; the fall
    ldr d8, [sp, #GO_FROM+8]
    ldr d0, [x19, #EN_POS+8]
    fsub d8, d8, d0                 ; how far down
    ldr d0, [x19, #EN_FALL]
    fcmp d0, #0.0
    b.ne 5f
    fcmp d8, #0.0
    b.le 9f
5:  mov x0, x19                     ; only what is where the move ends
    add x1, x19, #EN_POS
    bl _ent_break_fall
    movi d0, #0
    bl Lfell
    fmov d0, d8
    bl Lfell
9:  LEAVE

; Lfell(x19, d0 how far down): updateFallDistanceAndCheckFallDamage
Lfell:
    ENTER
    movi d1, #0
    fmaxnm d0, d0, d1
    ldr d2, [x19, #EN_FALL]
    fadd d0, d2, d0
    ldr w9, [x19, #E_PF]
    ldr w10, [x19, #C_FLAGS]
    and w9, w9, #PF_TOUCHW
    and w10, w10, #CF_WATER
    orr w9, w9, w10
    cmp w9, #0
    fcsel d0, d0, d1, eq
    str d0, [x19, #EN_FALL]
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.eq 9f
    str xzr, [x19, #EN_FALL]
    fcmp d0, #0.0
    b.le 9f
    bl Llands
9:  LEAVE

; Llands(x19, d0 distance): Block.fallOn for a cart: TNT that fell three blocks goes off, and the fall is its riders'
Llands:
    ENTER 16
    fmov d8, d0
    mov x0, x19
    LITS s0, F_0_2
    mov x1, sp
    bl _ent_on_pos
    tst w1, #CB_POWDER
    b.ne 9f
    bl _ent_bounce                  ; keeps w1
    fmov s0, #1.0
    fsub s0, s0, s1
    fcvt d0, s0
    fmul d8, d8, d0                 ; a bed or a shelf mushroom takes its share
    ADR x21, _ent_g
    ldr w22, [x21, #G_DFALL]
    fmov s9, #1.0
    MOV32 w16, (CB_HAY | CB_HONEY)
    tst w1, w16
    b.eq 1f
    LITS s9, F_0_2
1:  tst w1, #CB_SLIME
    b.eq 2f
    movi d9, #0
2:  tst w1, #CB_STALAG
    b.eq 3f
    fmov d0, #2.5
    fadd d8, d8, d0
    fmov s9, #2.0
    ldr w22, [x21, #G_DSTALAG]
3:  bl Lcartkind
    tst w0, #VK_TNT
    b.eq 4f
    fmov d1, #3.0
    fcmp d8, d1
    b.lt 4f
    ldr w9, [x19, #C_FLAGS]
    tst w9, #CF_BLAST
    b.ne 4f
    orr w9, w9, #CF_BLAST
    str w9, [x19, #C_FLAGS]
    fmov d1, #10.0
    fdiv d1, d8, d1
    fmul d1, d1, d1
    str d1, [x19, #C_BLAST]
4:  ; whoever sits in it
    mov w23, #0
5:  ADR x9, veh_nlinks
    ldr w9, [x9]
    cmp w23, w9
    b.hs 9f
    ADR x9, veh_links
    ldr x24, [x9, w23, uxtw #3]
    add w23, w23, #1
    ldr w9, [x19, #EN_ID]
    cmp w9, w24
    b.ne 5b
    lsr x24, x24, #32
    MOV32 w9, PLAYER_ID
    cmp w24, w9
    b.eq 6f
    mov w0, w24
    bl Lrides
    cbz x0, 5b
    fmov d0, d8
    fmov s1, s9
    mov w1, w22
    bl _ent_fall_damage
    b 5b
6:  ldr x25, [x21, #G_VIT]
    cbz x25, 5b
    fmov d0, d8
    fmov s1, s9
    fmov d2, #3.0
    bl _vit_fall_calc
    cmp w0, #0
    b.le 5b
    scvtf s0, w0
    mov x0, x25
    mov w1, w22
    mov x2, #0
    bl _vit_hurt
    b 5b
9:  LEAVE

; Lcartkind(x19) -> w0 its _veh_kind. Leaf, clobbers x16, x17
Lcartkind:
    mov x0, x19
    b Lkind

; Lmet(x19, x20 LVL*): applyEffectsFromBlocks where it is now: bubbles, cobwebs, powder snow. cart_met counts what will
; hurt it at the end of the tick
Lmet:
    ENTER 16
    BOXOF x19
    fmov d8, d1
    LITD d6, L1em5
    DEFLATE
    fcvtms w21, d0
    fcvtms w22, d1
    fcvtms w9, d2
    str w9, [sp]
    fcvtms w24, d3
    fcvtms w25, d4
    fcvtms w26, d5
    mov w28, #0
    ADR x9, cart_met
    str x9, [sp, #8]
1:  mov w27, w22
2:  ldr w23, [sp]
3:  mov x0, x20
    mov w1, w21
    mov w2, w27
    mov w3, w23
    bl _ent_block
    MOV32 w9, (CB_COBWEB | CB_POWDER | CB_BUBBLE | CB_CACTUS | CB_FIRE | CB_SOULFIRE | CB_LAVACAULD)
    ands w1, w1, w9
    b.eq 6f
    orr w28, w28, w1
    ldr x9, [sp, #8]
    tst w1, #CB_CACTUS
    b.eq 4f
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
4:  tst w1, #CB_FIRE
    b.eq 41f
    ldr w10, [x9, #4]
    add w10, w10, #1
    str w10, [x9, #4]
41: tst w1, #CB_SOULFIRE
    b.eq 42f
    ldr w10, [x9, #8]
    add w10, w10, #1
    str w10, [x9, #8]
42: tst w1, #CB_LAVACAULD
    b.eq 5f
    scvtf d0, w27                   ; the lava in it ends 1/16 below the rim
    fmov d1, #0.9375
    fadd d0, d0, d1
    fcmp d8, d0
    b.pl 5f
    ldr w10, [x9, #12]
    add w10, w10, #1
    str w10, [x9, #12]
5:  tst w1, #CB_COBWEB
    b.eq 6f
    str xzr, [x19, #EN_FALL]
    fmov d0, #0.25
    LITSD 1, F_0_05
    fmov d2, d0
    mov x0, x19
    bl _ent_stuck
6:  add w23, w23, #1
    cmp w23, w26
    b.le 3b
    add w27, w27, #1
    cmp w27, w25
    b.le 2b
    add w21, w21, #1
    cmp w21, w24
    b.le 1b
    tst w28, #CB_BUBBLE
    b.eq 7f
    ; _ent_bubbles looks at the way from EN_PREV; here only the end counts
    ldp x21, x22, [x19, #EN_PREV]
    ldr x23, [x19, #EN_PREV+16]
    ldp x9, x10, [x19, #EN_POS]
    ldr x11, [x19, #EN_POS+16]
    stp x9, x10, [x19, #EN_PREV]
    str x11, [x19, #EN_PREV+16]
    mov x0, x19
    bl _ent_bubbles
    stp x21, x22, [x19, #EN_PREV]
    str x23, [x19, #EN_PREV+16]
    str xzr, [x19, #EN_FALL]
7:  ldr x9, [sp, #8]
    ldr w9, [x9, #12]
    cbz w9, 8f
    str wzr, [x19, #E_FROZEN]
    b 9f
8:  tst w28, #CB_POWDER
    b.eq 9f
    ldr w9, [x19, #E_FROZEN]
    add w9, w9, #1
    mov w10, #140
    cmp w9, w10
    csel w9, w9, w10, lt
    str w9, [x19, #E_FROZEN]
9:  LEAVE

; Lpress(x19, x20 LVL*): what feels an entity (plates, detector rails, tripwire) in the blocks its box is in feels it now
Lpress:
    ENTER
    mov x0, x19
    bl _ent_moved
    BOXOF x19
    LITSD 6, F_1EM5
    DEFLATE
    fcvtms w21, d0
    fcvtms w22, d1
    fcvtms w23, d2
    fcvtms w24, d3
    fcvtms w25, d4
    fcvtms w26, d5
1:  mov w27, w22
2:  mov w28, w23
3:  mov x0, x20
    mov w1, w21
    mov w2, w27
    mov w3, w28
    bl _blk_inside
    add w28, w28, #1
    cmp w28, w26
    b.le 3b
    add w27, w27, #1
    cmp w27, w25
    b.le 2b
    add w21, w21, #1
    cmp w21, w24
    b.le 1b
    LEAVE

; Ltrack(x19 cart, x20 LVL*, w0 rail, w1-w3 where, x4 const double intent[2]): OldMinecartBehavior.moveAlongTrack
.set TR_WANT, 0
.set TR_OLDY, 24
.set TR_HAD, 32
Ltrack:
    ENTER 48
    mov w24, w0
    mov w21, w1
    mov w22, w2
    mov w23, w3
    ldp d12, d13, [x4]
    str xzr, [x19, #EN_FALL]
    ldr w0, [x19, #EN_ID]
    bl _veh_count
    cmp w0, #0
    cset w26, ne                    ; somebody rides
    ldp d8, d1, [x19, #EN_POS]
    ldr d9, [x19, #EN_POS+16]
    fmov d0, d8
    fmov d2, d9
    bl Lrail_pos
    str w0, [sp, #TR_HAD]
    str d1, [sp, #TR_OLDY]
    ubfx w9, w24, #5, #2
    ubfx w28, w24, #4, #1
    cmp w9, #RK_POWERED
    csel w27, w28, wzr, eq          ; it drives
    eor w28, w28, #1
    csel w28, w28, wzr, eq          ; it brakes
    mov w0, w24
    bl Lends
    mov x25, x10
    ; down the slope
    LITD d0, Lslide
    LITD d1, Lslidew
    ldr w11, [x19, #C_FLAGS]
    tst w11, #CF_WATER
    fcsel d0, d1, d0, ne
    ldr d2, [x19, #EN_VEL]
    ldr d3, [x19, #EN_VEL+16]
    scvtf d10, w22                  ; y
    cmp w9, #2
    b.lo 1f
    cmp w9, #5
    b.hi 1f
    fmov d1, #1.0
    fadd d10, d10, d1
    fsub d4, d2, d0
    fadd d5, d2, d0
    fadd d6, d3, d0
    fsub d7, d3, d0
    cmp w9, #2
    fcsel d2, d4, d2, eq
    cmp w9, #3
    fcsel d2, d5, d2, eq
    cmp w9, #4
    fcsel d3, d6, d3, eq
    cmp w9, #5
    fcsel d3, d7, d3, eq
1:  ldrsb w11, [x25]
    ldrsb w12, [x25, #4]
    sub w11, w12, w11
    scvtf d4, w11                   ; xd
    ldrsb w11, [x25, #2]
    ldrsb w12, [x25, #6]
    sub w11, w12, w11
    scvtf d5, w11                   ; zd
    fmul d6, d4, d4
    fmul d7, d5, d5
    fadd d6, d6, d7
    fsqrt d6, d6                    ; length
    fmul d7, d2, d4
    fmul d16, d3, d5
    fadd d7, d7, d16
    fcmp d7, #0.0
    b.pl 2f
    fneg d4, d4
    fneg d5, d5
2:  fmul d7, d2, d2
    fmul d16, d3, d3
    fadd d7, d7, d16
    fsqrt d7, d7
    fmov d16, #2.0
    fminnm d7, d7, d16              ; pow
    fmul d2, d7, d4
    fdiv d2, d2, d6
    fmul d3, d7, d5
    fdiv d3, d3, d6
    ; the rider leans
    cbz w26, 3f
    fcmp d12, #0.0
    movi d4, #0
    fccmp d13, d4, #0, eq
    b.eq 3f
    fmul d4, d2, d2
    fmul d5, d3, d3
    fadd d4, d4, d5
    LITD d5, Lp01
    fcmp d4, d5
    b.pl 3f
    LITD d5, Lp001
    fmul d4, d12, d5
    fadd d2, d2, d4
    fmul d4, d13, d5
    fadd d3, d3, d4
    mov w28, #0
3:  cbz w28, 5f
    fmul d4, d2, d2
    fmul d5, d3, d3
    fadd d4, d4, d5
    fsqrt d4, d4
    LITD d5, Lhalt
    fcmp d4, d5
    b.pl 4f
    movi d2, #0
    movi d3, #0
    str xzr, [x19, #EN_VEL+8]
    b 5f
4:  fmov d4, #0.5
    fmul d2, d2, d4
    fmul d3, d3, d4
    str xzr, [x19, #EN_VEL+8]
5:  str d2, [x19, #EN_VEL]
    str d3, [x19, #EN_VEL+16]
    ; onto the line between the two ends
    mov x10, x25
    mov w1, w21
    mov w2, w22
    mov w3, w23
    fmov d0, d8
    fmov d2, d9
    bl Lalong
    fmul d0, d19, d22
    fadd d0, d16, d0
    fmul d2, d21, d22
    fadd d2, d18, d2
    stp d0, d10, [x19, #EN_POS]
    str d2, [x19, #EN_POS+16]
    bl Lmax
    fneg d1, d0
    fmov d2, #1.0
    fmov d3, #0.75
    cmp w26, #0
    fcsel d2, d3, d2, ne
    ldr d4, [x19, #EN_VEL]
    ldr d5, [x19, #EN_VEL+16]
    fmul d4, d2, d4
    fmul d5, d2, d5
    fmaxnm d4, d4, d1
    fminnm d4, d4, d0
    fmaxnm d5, d5, d1
    fminnm d5, d5, d0
    str d4, [sp, #TR_WANT]
    str xzr, [sp, #TR_WANT+8]
    str d5, [sp, #TR_WANT+16]
    mov x0, sp
    bl Lgo
    and w9, w24, #15
    sub w9, w9, #3
    cmp w9, #3
    b.hi 51f
    bl Lpress                       ; on a slope still at the height of its top end
51:
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    mov x10, x25
    mov w1, w21
    mov w3, w23
    bl Lstep_y
    str d1, [x19, #EN_POS+8]
    mov w0, w26
    bl Lslow
    ; what the slope gives or takes
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl Lrail_pos
    ldr w9, [sp, #TR_HAD]
    tst w9, w0
    b.eq 6f
    fmov d10, d1
    bl Lspeed
    ldr d3, [sp, #TR_OLDY]
    fsub d3, d3, d10
    LITD d4, Lp05
    fmul d3, d3, d4
    str d10, [x19, #EN_POS+8]
    fcmp d0, #0.0
    b.le 6f
    fadd d3, d0, d3
    fdiv d3, d3, d0
    fmul d1, d1, d3
    fmul d2, d2, d3
    str d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
6:  ; in the next block it goes straight on
    ldr d0, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w9, d0
    fcvtms w10, d2
    subs w9, w9, w21
    sub w10, w10, w23
    ccmp w10, #0, #0, eq
    b.eq 7f
    scvtf d10, w9
    scvtf d11, w10
    bl Lspeed
    fmul d1, d0, d10
    fmul d2, d0, d11
    str d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
7:  cbz w27, 9f
    bl Lspeed
    LITD d3, Lp01
    fcmp d0, d3
    b.le 8f
    LITD d3, Lboost
    fdiv d4, d1, d0
    fmul d4, d4, d3
    fadd d1, d1, d4
    fdiv d4, d2, d0
    fmul d4, d4, d3
    fadd d2, d2, d4
    str d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
    b 9f
8:  ; it starts away from a block at its end
    and w9, w24, #15
    cmp w9, #2
    b.hi 9f
    cset w25, ls
    cmp w9, #2
    cset w25, eq                    ; 1 east and west, 0 north and south
    mov w26, #-1
81: mov x0, x20
    madd w1, w25, w26, w21
    mov w2, w22
    eor w9, w25, #1
    madd w3, w9, w26, w23
    bl _blk_conductor
    cbnz w0, 82f
    cmp w26, #0
    neg w26, w26
    b.lt 81b
    b 9f
82: LITD d0, Lp02
    fneg d1, d0
    cmp w26, #0
    fcsel d0, d0, d1, lt
    cmp w25, #0
    mov w9, #EN_VEL
    mov w10, #EN_VEL+16
    csel w9, w9, w10, ne
    str d0, [x19, x9]
9:  LEAVE

; Lslow(x19, w0 1 when somebody rides): applyNaturalSlowdown
Lslow:
    ENTER
    mov w21, w0
    bl Lcartkind
    mov w22, w0
    ldr d8, [x19, #EN_VEL]
    ldr d9, [x19, #EN_VEL+16]
    ldr w9, [x19, #C_FLAGS]
    and w23, w9, #CF_WATER
    mov w9, #(VK_CHEST | VK_HOPPER)
    tst w22, w9
    b.ne 5f
    tst w22, #VK_FURNACE
    b.eq 3f
    ldr d0, [x19, #C_PUSH]
    ldr d1, [x19, #C_PUSH+8]
    ldr d2, [x19, #C_PUSH+16]
    fmul d3, d0, d0
    fmul d4, d1, d1
    fadd d3, d3, d4
    fmul d4, d2, d2
    fadd d3, d3, d4                 ; the push squared
    LITD d4, Leps
    fcmp d3, d4
    b.gt 1f
    LITD d3, Lkeep98
    fmul d8, d8, d3
    fmul d9, d9, d3
    b 3f
1:  bl Lpush_along
    LITD d3, Lkeep8
    fmul d8, d8, d3
    fadd d8, d8, d0
    fmul d9, d9, d3
    fadd d9, d9, d2
    cbz w23, 3f
    LITD d3, Lcartp1
    fmul d8, d8, d3
    fmul d9, d9, d3
3:  LITD d0, Lkeep96
    LITD d1, Lkeepride
    cmp w21, #0
    fcsel d0, d1, d0, ne
    fmul d8, d8, d0
    fmul d9, d9, d0
    cbz w23, 8f
    LITSD 0, 0x3f733333             ; 0.95
    b 7f
5:  ; the emptier the further
    bl Lfullness
    LITS s1, 0x3f7ae148             ; 0.98
    tbnz w0, #31, 6f                ; its loot is not known yet
    mov w9, #15
    sub w9, w9, w0
    scvtf s0, w9
    LITS s2, 0x3a83126f             ; 0.001
    fmul s0, s0, s2
    fadd s1, s1, s0
6:  LITS s2, 0x3f733333
    fmul s2, s1, s2
    cmp w23, #0
    fcsel s0, s2, s1, ne
    fcvt d0, s0
7:  fmul d8, d8, d0
    fmul d9, d9, d0
8:  str d8, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+8]
    str d9, [x19, #EN_VEL+16]
    LEAVE

; Lpush_along(x19 with a push, d0-d2 the push, d3 its square, d8 and d9 the motion) -> d0-d2 the push turned along the
; motion, kept (MinecartFurnace.calculateNewPushAlong). Leaf
Lpush_along:
    fmul d4, d0, d0
    fmul d5, d2, d2
    fadd d4, d4, d5
    LITD d5, L1em4
    fcmp d4, d5
    b.le 9f
    fmul d4, d8, d8
    fmul d5, d9, d9
    fadd d4, d4, d5
    LITD d5, Lp001
    fcmp d4, d5
    b.le 9f
    ldr d6, [x19, #EN_VEL+8]        ; the fall is in it too
    fmul d4, d8, d8
    fmul d5, d6, d6
    fadd d4, d4, d5
    fmul d5, d9, d9
    fadd d4, d4, d5                 ; the motion squared
    fmul d5, d0, d8
    fmul d7, d1, d6
    fadd d5, d5, d7
    fmul d7, d2, d9
    fadd d5, d5, d7                 ; push . motion
    fmov d7, #1.0
    fdiv d4, d7, d4
    fmul d0, d8, d5
    fmul d1, d6, d5
    fmul d2, d9, d5
    fmul d0, d0, d4
    fmul d1, d1, d4
    fmul d2, d2, d4
    fmul d4, d0, d0
    fmul d5, d1, d1
    fadd d4, d4, d5
    fmul d5, d2, d2
    fadd d4, d4, d5
    fsqrt d4, d4
    LITD d5, Lminlen
    fcmp d4, d5
    b.pl 1f
    movi d0, #0
    movi d1, #0
    movi d2, #0
    b 2f
1:  fdiv d0, d0, d4
    fdiv d1, d1, d4
    fdiv d2, d2, d4
2:  fsqrt d3, d3
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    str d0, [x19, #C_PUSH]
    str d1, [x19, #C_PUSH+8]
    str d2, [x19, #C_PUSH+16]
9:  ret

; Lfullness(x19) -> w0 what a comparator says to it, 0..15, or -1 while its loot is not drawn
Lfullness:
    ENTER
    ldr x20, [x19, #V_PTR]
    mov w0, #0
    cbz x20, 9f
    ldr w9, [x20, #HO_LOOT]
    mov w0, #-1
    cbnz w9, 9f
    ldr w21, [x20, #HO_N]
    mov w22, w21
    add x23, x20, #HO_SK
    movi d8, #0
1:  cbz w22, 2f
    sub w22, w22, #1
    mov x24, x23
    add x23, x23, #SK_SIZE
    mov x0, x24
    bl _item_empty
    cbnz w0, 1b
    mov x0, x24
    bl _item_max
    mov w9, #64
    cmp w0, w9
    csel w0, w0, w9, lt
    scvtf s1, w0
    ldr s0, [x24, #SK_COUNT]
    scvtf s0, s0
    fdiv s0, s0, s1
    fadd s8, s8, s0
    b 1b
2:  scvtf s1, w21
    fdiv s8, s8, s1
    fmov s0, #14.0
    fmul s0, s8, s0
    fcvtms w0, s0
    fcmp s8, #0.0
    cinc w0, w0, gt
9:  LEAVE

; Lderail(x19, x20 LVL*): comeOffTrack
Lderail:
    ENTER 32
    bl Lmax
    fneg d1, d0
    ldr d2, [x19, #EN_VEL]
    ldr d3, [x19, #EN_VEL+8]
    ldr d4, [x19, #EN_VEL+16]
    fmaxnm d2, d2, d1
    fminnm d2, d2, d0
    fmaxnm d4, d4, d1
    fminnm d4, d4, d0
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.eq 1f
    fmov d0, #0.5
    fmul d2, d2, d0
    fmul d3, d3, d0
    fmul d4, d4, d0
1:  stp d2, d3, [x19, #EN_VEL]
    str d4, [x19, #EN_VEL+16]
    stp d2, d3, [sp]
    str d4, [sp, #16]
    mov x0, sp
    bl Lgo
    mov x0, x19
    bl _ent_speed_factor
    fcvt d0, s0
    ldp d2, d3, [x19, #EN_VEL]
    ldr d4, [x19, #EN_VEL+16]
    fmul d2, d2, d0
    fmul d4, d4, d0
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.ne 2f
    LITSD 0, 0x3f733333             ; 0.95
    fmul d2, d2, d0
    fmul d3, d3, d0
    fmul d4, d4, d0
2:  stp d2, d3, [x19, #EN_VEL]
    str d4, [x19, #EN_VEL+16]
    LEAVE

; _veh_cart_move(EN*, d0 x, d1 z: where the rider leans) -> w0 the rail it went along, 0 = none: AbstractMinecart.tick up
; to where it faces
FN _veh_cart_move
    ENTER 16
    mov x19, x0
    stp d0, d1, [sp]
    ldr x20, [x19, #EN_LEVEL]
    bl Lcart_make
    bl _ent_prev
    ldr w9, [x19, #C_FLAGS]
    bic w9, w9, #CF_BLAST
    str w9, [x19, #C_FLAGS]
    ADR x10, cart_met
    stp xzr, xzr, [x10]
    ldr w9, [x19, #V_HURT]
    cmp w9, #0
    b.le 1f
    sub w9, w9, #1
    str w9, [x19, #V_HURT]
1:  ldr s0, [x19, #V_DMG]
    fcmp s0, #0.0
    b.le 2f
    fmov s1, #1.0
    fsub s0, s0, s1
    str s0, [x19, #V_DMG]
2:  LITD d0, Lp04
    LITD d1, Lp005
    ldr w9, [x19, #C_FLAGS]
    tst w9, #CF_WATER
    fcsel d0, d1, d0, ne
    movi d1, #0
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_NOGRAV
    fcsel d0, d1, d0, ne
    ldr d1, [x19, #EN_VEL+8]
    fsub d1, d1, d0
    str d1, [x19, #EN_VEL+8]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl Lrail_at
    mov w21, w0
    ldr w9, [x19, #C_FLAGS]
    cmp w0, #0
    cset w10, ne
    bfi w9, w10, #2, #1             ; CF_RAILS
    str w9, [x19, #C_FLAGS]
    cbz w0, 3f
    mov x4, sp
    bl Ltrack
    b 4f
3:  bl Lderail
4:  ldr w9, [x19, #C_FLAGS]
    str w9, [sp]
    bic w9, w9, #CF_FIRST
    str w9, [x19, #C_FLAGS]
    ; where it faces
    str wzr, [x19, #EN_PITCH]
    ldr s8, [x19, #EN_YAW]
    LITS s9, F_180
    ldr d1, [x19, #EN_PREV]
    ldr d0, [x19, #EN_PREV+16]
    ldr d2, [x19, #EN_POS]
    ldr d3, [x19, #EN_POS+16]
    fsub d1, d1, d2                 ; xd
    fsub d0, d0, d3                 ; zd
    fmul d2, d1, d1
    fmul d3, d0, d0
    fadd d2, d2, d3
    LITD d3, Lp001
    fcmp d2, d3
    b.le 5f
    bl _proj_atan2
    fcvt d1, s9
    fmul d0, d0, d1
    LITD d1, Lpi
    fdiv d0, d0, d1
    fcvt s8, d0
    ldr w9, [x19, #C_FLAGS]
    fadd s0, s8, s9
    tst w9, #CF_FLIP
    fcsel s8, s0, s8, ne
5:  ldr s0, [x19, #EN_PYAW]
    fsub s0, s8, s0
    fadd s0, s0, s9
    LITS s1, F_360
    bl _fmodf
    LITS s1, F_360
    fadd s1, s0, s1
    fcmp s0, #0.0
    fcsel s0, s1, s0, mi
    fsub s0, s0, s9
    LITS s1, 0x432a0000             ; 170
    fneg s2, s1
    fcmp s0, s2
    b.lt 6f
    fcmp s0, s1
    b.lt 7f
6:  fadd s8, s8, s9
    ldr w9, [x19, #C_FLAGS]
    eor w9, w9, #CF_FLIP
    str w9, [x19, #C_FLAGS]
7:  fmov s0, s8
    LITS s1, F_360
    bl _fmodf
    str s0, [x19, #EN_YAW]
    mov w0, w21
    LEAVE

; ---------------------------------------------------------------- others in the way

; Lshove(d0 x, d1 z from the cart to who pushes) -> w0 1, d0 x, d1 z what the cart loses (AbstractMinecart.push). Leaf
Lshove:
    fmul d2, d0, d0
    fmul d3, d1, d1
    fadd d2, d2, d3
    LITSD 3, 0x38d1b717             ; 1.0e-4
    mov w0, #0
    fcmp d2, d3
    b.lt 1f
    fsqrt d2, d2
    fmov d4, #1.0
    fdiv d3, d4, d2
    fminnm d3, d3, d4
    LITSD 5, F_0_05
    fdiv d0, d0, d2
    fmul d0, d0, d3
    fmul d0, d0, d5
    fdiv d1, d1, d2
    fmul d1, d1, d3
    fmul d1, d1, d5
    mov w0, #1
1:  ret

; Lcart_near(x19, x20 LVL*, d6 how much wider) -> w0 how many entities meet its box, in veh_near as they joined
Lcart_near:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    fmov d19, d6                    ; BOXOF takes d6
    BOXOF x19
    fsub d0, d0, d19
    fsub d2, d2, d19
    fadd d3, d3, d19
    fadd d5, d5, d19
    STBOX sp, 32
    mov x0, x20
    add x1, sp, #32
    ADR x2, veh_near
    mov w3, #MAX_NEAR
    bl _ent_in_box
    str w0, [sp, #16]
    mov w1, w0
    bl Lby_join
    ldr w0, [sp, #16]
    ldp x29, x30, [sp], #80
    ret

; Lcart_pushed(x19, x20 LVL*): the player and the mobs that walk into the cart (LivingEntity.pushEntities)
Lcart_pushed:
    ENTER 48
    bl Lplayer_box
    cbz w0, 2f
    STBOX sp
    MOV32 w0, PLAYER_ID
    bl _veh_of
    ldr w9, [x19, #EN_ID]
    cmp w0, w9
    b.eq 2f
    BOXOF x19
    ldp d6, d7, [sp]
    ldr d16, [sp, #16]
    ldp d17, d18, [sp, #24]
    ldr d19, [sp, #40]
    fcmp d6, d3
    b.pl 2f
    fcmp d17, d0
    b.le 2f
    fcmp d7, d4
    b.pl 2f
    fcmp d18, d1
    b.le 2f
    fcmp d16, d5
    b.pl 2f
    fcmp d19, d2
    b.le 2f
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLAYER]
    ldr d0, [x9, #PL_POS]
    ldr d1, [x9, #PL_POS+16]
    bl Lshove_it
2:  movi d6, #0
    bl Lcart_near
    mov w21, w0
    ADR x22, veh_near
3:  cbz w21, 9f
    sub w21, w21, #1
    ldr x23, [x22], #8
    ldr w9, [x23, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 3b
    ldr s0, [x23, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 3b
    ldr s0, [x23, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 3b
    ADR x9, _ent_g
    ldr x9, [x9, #G_TBITS]
    ldr w10, [x23, #EN_TYPE]
    ldr w9, [x9, w10, uxtw #2]
    tst w9, #TB_BAT
    b.ne 3b
    ldr w0, [x23, #EN_ID]
    bl _veh_of
    ldr w9, [x19, #EN_ID]
    cmp w0, w9
    b.eq 3b
    ldr d0, [x23, #EN_POS]
    ldr d1, [x23, #EN_POS+16]
    bl Lshove_it
    cbz w0, 3b
    fmov d8, d0
    fmov d9, d1
    mov x0, x23
    bl Lpushable
    cbz w0, 3b
    ldr w0, [x23, #EN_ID]
    bl _veh_count
    cbnz w0, 3b
    fmov d2, #0.25
    fmul d8, d8, d2
    fmul d9, d9, d2
    ldr d0, [x23, #EN_VEL]
    ldr d1, [x23, #EN_VEL+16]
    fadd d0, d0, d8
    fadd d1, d1, d9
    str d0, [x23, #EN_VEL]
    str d1, [x23, #EN_VEL+16]
    b 3b
9:  LEAVE

; Lshove_it(x19, d0 x, d1 z of who pushes) -> as Lshove, and the cart has lost it
Lshove_it:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr d2, [x19, #EN_POS]
    ldr d3, [x19, #EN_POS+16]
    fsub d0, d0, d2
    fsub d1, d1, d3
    bl Lshove
    cbz w0, 1f
    ldr d2, [x19, #EN_VEL]
    ldr d3, [x19, #EN_VEL+16]
    fsub d2, d2, d0
    fsub d3, d3, d1
    str d2, [x19, #EN_VEL]
    str d3, [x19, #EN_VEL+16]
1:  ldp x29, x30, [sp], #16
    ret

; Lcart_carts(x19, x20 LVL*): pushAndPickupEntities for the carts beside it: AbstractMinecart.push(this one) of each
Lcart_carts:
    ENTER 32
    bl Lcartkind
    and w28, w0, #VK_FURNACE
    LITSD 6, F_0_2
    bl Lcart_near
    mov w21, w0
    ADR x22, veh_near
1:  cbz w21, 9f
    sub w21, w21, #1
    ldr x23, [x22], #8
    cmp x23, x19
    b.eq 1b
    ldr w9, [x23, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 1b
    mov x0, x23
    bl Lkind
    and w27, w0, #VK_FURNACE
    and w0, w0, #VK_CLASS
    cmp w0, #VC_CART
    b.ne 1b
    ldr d0, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS+16]
    ldr d2, [x23, #EN_POS]
    ldr d3, [x23, #EN_POS+16]
    fsub d8, d0, d2
    fsub d9, d1, d3
    fmov d0, d8
    fmov d1, d9
    bl Lshove
    cbz w0, 1b
    fmov d10, d0                    ; xa, za
    fmov d11, d1
    fmul d0, d8, d8
    fmul d1, d9, d9
    fadd d0, d0, d1
    fsqrt d0, d0
    fmov d1, #1.0
    fdiv d0, d1, d0
    fmul d8, d8, d0                 ; the way to this one
    fmul d9, d9, d0
    ; only along the way the other one faces
    ldr s0, [x23, #EN_YAW]
    LITS s1, F_RAD
    fmul s0, s0, s1
    fcvt d12, s0
    fmov d0, d12
    bl _jm_cos
    fcvt d13, s0
    fmov d0, d12
    bl _jm_sin
    fcvt d14, s0
    fmul d0, d13, d13
    fmul d1, d14, d14
    fadd d0, d0, d1
    fsqrt d0, d0
    fmov d1, #1.0
    fdiv d0, d1, d0
    fmul d13, d13, d0
    fmul d14, d14, d0
    fmul d0, d8, d13
    fmul d1, d9, d14
    fadd d0, d0, d1
    fabs d0, d0
    LITSD 1, F_0_8
    fcmp d0, d1
    b.lt 1b
    ldr d0, [x23, #EN_VEL]          ; mt
    ldr d1, [x23, #EN_VEL+16]
    ldr d2, [x19, #EN_VEL]          ; mo
    ldr d3, [x19, #EN_VEL+16]
    LITD d4, Lpoint2
    LITD d5, Lkeep95
    cmp w27, w28
    b.eq 4f
    cbz w28, 3f
    ; this one drives
    fmul d0, d0, d4
    fmul d1, d1, d4
    fsub d6, d2, d10
    fsub d7, d3, d11
    fadd d0, d0, d6
    fadd d1, d1, d7
    fmul d2, d2, d5
    fmul d3, d3, d5
    b 5f
3:  fmul d2, d2, d4                 ; the other one does
    fmul d3, d3, d4
    fadd d6, d0, d10
    fadd d7, d1, d11
    fadd d2, d2, d6
    fadd d3, d3, d7
    fmul d0, d0, d5
    fmul d1, d1, d5
    b 5f
4:  fmov d16, #0.5
    fadd d6, d2, d0
    fmul d6, d6, d16
    fadd d7, d3, d1
    fmul d7, d7, d16
    fmul d0, d0, d4
    fmul d1, d1, d4
    fmul d2, d2, d4
    fmul d3, d3, d4
    fsub d16, d6, d10
    fadd d0, d0, d16
    fsub d16, d7, d11
    fadd d1, d1, d16
    fadd d16, d6, d10
    fadd d2, d2, d16
    fadd d16, d7, d11
    fadd d3, d3, d16
5:  str d0, [x23, #EN_VEL]
    str d1, [x23, #EN_VEL+16]
    str d2, [x19, #EN_VEL]
    str d3, [x19, #EN_VEL+16]
    b 1b
9:  LEAVE

; Lcart_mobs(x19, x20 LVL*): an empty plain cart that rolls takes the first mob in its way along; the others are pushed
Lcart_mobs:
    ENTER
    bl Lcartkind
    tst w0, #VK_SEAT
    b.eq 9f
    ldr d0, [x19, #EN_VEL]
    ldr d1, [x19, #EN_VEL+16]
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    LITD d1, Lp01
    fcmp d0, d1
    b.lt 9f
    ldr w0, [x19, #EN_ID]
    bl _veh_count
    mov w28, w0
    LITSD 6, F_0_2
    bl Lcart_near
    mov w22, w0
    ADR x23, veh_near
    ADR x24, cart_ids
1:  cbz w22, 9f
    sub w22, w22, #1
    ldr x21, [x23], #8
    ldr w9, [x21, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 1b
    ldr w25, [x21, #EN_TYPE]
    ldr w9, [x24, #CI_SHULKER]
    cmp w25, w9
    cset w26, eq
    mov x0, x21
    bl Lpushable
    cbnz w0, 2f
    cbz w26, 1b
    ldr s0, [x21, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 1b
2:  ldr w0, [x21, #EN_ID]
    bl _veh_of
    ldr w9, [x19, #EN_ID]
    cmp w0, w9
    b.eq 1b
    cbnz w0, 3f
    cbnz w28, 3f
    ldr w9, [x24, #CI_GOLEM]
    cmp w25, w9
    b.eq 3f
    ; one that may not get in yet is not pushed either
    and w9, w25, #255
    ADR x10, veh_rider
    ldr w9, [x10, w9, uxtw #2]
    tst w9, #RF_NEVER
    b.ne 1b
    ADR x9, veh_ticks
    ldr w9, [x9]
    ldr w10, [x21, #E_RREADY]
    cmp w9, w10
    b.lt 1b
    mov x0, x21
    bl Lboard
    mov w28, w0
    b 1b
3:  cbnz w26, 1b
    ldr d0, [x21, #EN_POS]
    ldr d1, [x21, #EN_POS+16]
    bl Limpulse
    cbz w0, 1b
    bl Lrecoil
    ldr d2, [x21, #EN_VEL]
    ldr d3, [x21, #EN_VEL+16]
    fadd d2, d2, d0
    fadd d3, d3, d1
    str d2, [x21, #EN_VEL]
    str d3, [x21, #EN_VEL+16]
    b 1b
9:  LEAVE

; ---------------------------------------------------------------- TNT

; Lcart_prime(x19, w0 who lit it: an entity id, PLAYER_ID, 0 nobody): MinecartTNT.primeFuse
Lcart_prime:
    ADR x9, _xpl_rules
    ldr w9, [x9]
    tst w9, #XR_TNT
    b.eq 2f
    mov w9, #81
    str w9, [x19, #V_FUSE]
    ldr w9, [x19, #EN_OWNER]
    cmp w9, #0
    csel w9, w9, w0, gt
    str w9, [x19, #EN_OWNER]
    ldr w9, [x19, #E_PF]
    tst w9, #PF_SILENT
    b.ne 2f
    ADR x9, cart_ids
    ldr w1, [x9, #CI_PRIMED]
    tbnz w1, #31, 2f
    ldr x0, [x19, #EN_LEVEL]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fmov s3, #1.0
    fmov s4, #1.0
    b _lvl_sound
2:  ret

; Lcart_blast(x19, d0 the square of its speed) -> w0 1 when it is gone: MinecartTNT.explode
Lcart_blast:
    ENTER
    fmov d8, d0
    ldr w22, [x19, #V_FUSE]
    ADR x9, _xpl_rules
    ldr w21, [x9]
    ands w21, w21, #XR_TNT
    b.ne 1f
    cbz w22, 9f                     ; the rule keeps it whole
    b 2f
1:  fsqrt d8, d8
    fmov d0, #5.0
    fminnm d8, d8, d0
    add x0, x19, #EN_RNG
    bl _lr_double
    ldr s1, [x19, #C_POWER]
    ldr s2, [x19, #C_SPEEDF]
    fcvt d1, s1
    fcvt d2, s2
    fmul d2, d2, d0
    fmov d0, #1.5
    fmul d2, d2, d0
    fmul d2, d2, d8
    fadd d1, d1, d2
    fcvt s9, d1
2:  mov w0, #1
    bl Leject
    ldr x20, [x19, #EN_LEVEL]
    ldp d10, d11, [x19, #EN_POS]
    ldr d12, [x19, #EN_POS+16]
    mov x0, x19
    bl _ent_remove
    cbz w21, 8f
    mov x0, x20
    mov w1, #XK_TNT
    mov w9, #XK_TNT_MINECART
    cmp w22, #0
    csel w1, w9, w1, ne             ; a lit one spares rails
    mov x2, x19
    mov x3, #0
    fmov d0, d10
    fmov d1, d11
    fmov d2, d12
    fmov s3, s9
    bl _explode_as
8:  mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; Lcart_tnt(x19, x20 LVL*) -> w0 1 when it went off: MinecartTNT.tick
Lcart_tnt:
    ENTER
    ldr w9, [x19, #C_FLAGS]
    tst w9, #CF_BLAST
    b.eq 1f
    bic w9, w9, #CF_BLAST
    str w9, [x19, #C_FLAGS]
    ldr d0, [x19, #C_BLAST]
    bl Lcart_blast
    cbnz w0, 9f
1:  ldr w9, [x19, #V_FUSE]
    cbz w9, 3f
    subs w9, w9, #1
    b.eq 2f
    str w9, [x19, #V_FUSE]
    fmov d1, #0.5
    ADR x9, cart_ids
    ldr w0, [x9, #CI_PUFF]
    bl Lcart_puff
    b 3f
2:  bl Lspeed2
    bl Lcart_blast
    cbnz w0, 9f
3:  ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_HCOLLIDE
    b.eq 8f
    bl Lspeed2
    LITD d1, Lhurl
    fcmp d0, d1
    b.lt 8f
    bl Lcart_blast
    b 9f
8:  mov w0, #0
9:  LEAVE

; Lspeed2(x19) -> d0 the square of its horizontal speed. Leaf
Lspeed2:
    ldr d0, [x19, #EN_VEL]
    ldr d1, [x19, #EN_VEL+16]
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    ret

; Lcart_puff(x19, w0 T_*, d1 how high)
Lcart_puff:
    tbnz w0, #31, 1f
    mov x1, #0
    ldr d0, [x19, #EN_POS]
    ldr d3, [x19, #EN_POS+8]
    fadd d1, d3, d1
    ldr d2, [x19, #EN_POS+16]
    movi d3, #0
    movi d4, #0
    movi d5, #0
    b _pt_add
1:  ret

; ---------------------------------------------------------------- the tick

; Lvoid(x19 vehicle, x20 LVL*) -> w0 1 when it fell out of the world: gone, what it holds as well (Entity.onBelowWorld)
Lvoid:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w9, [x20, #LVL_MINY]
    sub w9, w9, #64
    scvtf d0, w9
    ldr d1, [x19, #EN_POS+8]
    mov w0, #0
    fcmp d1, d0
    b.pl 1f
    mov w0, #1
    bl Leject
    ldr w0, [x19, #EN_ID]
    bl _sv_vehicle_gone
    mov w0, #0
    bl Lspill
    mov x0, x19
    bl _ent_remove
    mov w0, #1
1:  ldp x29, x30, [sp], #16
    ret

; _veh_cart_tick(EN*): what the entity list calls. With a living player in it _veh_ride_tick has moved it
FN _veh_cart_tick
    ENTER
    mov x19, x0
    ldr w0, [x19, #EN_ID]
    bl _veh_count
    cbz w1, 1f
    ADR x9, _ent_g
    ldr x9, [x9, #G_VIT]
    cbz x9, 9f
    ldr s0, [x9, #VT_HEALTH]
    fcmp s0, #0.0
    b.gt 9f
1:  movi d0, #0
    movi d1, #0
    bl Lcart_tick
9:  LEAVE

; Lcart_tick(x19, d0 x, d1 z the way its rider leans) -> w0 1 while it is there: AbstractMinecart.tick
Lcart_tick:
    ENTER 16
    stp d0, d1, [sp]
    ldr x20, [x19, #EN_LEVEL]
    bl Lvoid
    cbnz w0, 9f
    mov x0, x19
    bl Lcart_make
    bl Lcartkind
    mov w22, w0
    ldr w9, [x19, #C_FLAGS]
    and w23, w9, #CF_FIRST
    bl Lcart_pushed
    mov x0, x19
    ldp d0, d1, [sp]
    bl _veh_cart_move
    mov w21, w0
    mov x0, x19
    bl _ent_moved
    ubfx w9, w21, #5, #2
    cmp w9, #RK_ACTIVATOR
    b.ne 1f
    ubfx w0, w21, #4, #1
    bl Lactivate
1:  bl Lmet
    bl Lcart_carts
    bl Lcart_mobs
    ; water and lava
    mov x0, x19
    bl _ent_fluids
    ldr d0, [x19, #E_WATERH]
    fcmp d0, #0.0
    cset w24, gt
    ldr w9, [x19, #C_FLAGS]
    bic w9, w9, #CF_WATER
    orr w10, w9, #CF_WATER
    csel w9, w10, w9, gt
    str w9, [x19, #C_FLAGS]
    cbz w24, 2f
    str xzr, [x19, #EN_FALL]
2:  bl Lcart_douse
    ; what it carries
    tst w22, #VK_FURNACE
    b.eq 3f
    bl Lcart_furnace
    b 5f
3:  tst w22, #VK_TNT
    b.eq 4f
    bl Lcart_tnt
    cbnz w0, 9f
4:  tst w22, #VK_HOPPER
    b.eq 5f
    bl Lcart_hopper
5:  mov w0, w23
    bl Lcart_harm
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    cset w0, eq
    LEAVE
9:  mov w0, #0
    LEAVE

; Lcart_douse(x19): water and rain put it out
Lcart_douse:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w9, [x19, #EN_FIRE]
    cmp w9, #0
    b.le 2f
    ldr w9, [x19, #C_FLAGS]
    tst w9, #CF_WATER
    b.ne 1f
    mov x0, x19
    bl _ent_in_rain
    cbz w0, 2f
1:  str wzr, [x19, #EN_FIRE]
2:  ldp x29, x30, [sp], #16
    ret

; Lactivate(x19, w0 powered): activateMinecart
Lactivate:
    ENTER
    mov w21, w0
    bl Lcartkind
    mov w22, w0
    tst w22, #VK_HOPPER
    b.eq 1f
    ldr w9, [x19, #C_FLAGS]
    bfi w9, w21, #6, #1             ; CF_OFF
    str w9, [x19, #C_FLAGS]
1:  cbz w21, 9f
    tst w22, #VK_TNT
    b.eq 2f
    ldr w9, [x19, #V_FUSE]
    cbnz w9, 9f
    mov w0, #0
    bl Lcart_prime
2:  tst w22, #VK_SEAT
    b.eq 9f
    mov w0, #0
    bl Leject
    ldr w9, [x19, #V_HURT]
    cbnz w9, 9f
    ldr w9, [x19, #V_HDIR]
    neg w9, w9
    str w9, [x19, #V_HDIR]
    mov w9, #10
    str w9, [x19, #V_HURT]
    LITS s0, 0x42480000             ; 50
    str s0, [x19, #V_DMG]
9:  LEAVE

; Lcart_furnace(x19): MinecartFurnace.tick
Lcart_furnace:
    ENTER
    ldr w21, [x19, #C_FUEL]
    cmp w21, #0
    b.le 1f
    sub w21, w21, #1
    str w21, [x19, #C_FUEL]
1:  cmp w21, #0
    b.gt 2f
    str xzr, [x19, #C_PUSH]
    str xzr, [x19, #C_PUSH+8]
    str xzr, [x19, #C_PUSH+16]
    b 3f
2:  add x0, x19, #EN_RNG
    mov w1, #4
    bl _lr_bound
    cbnz w0, 3f
    LITD d1, Lkeep8
    ADR x9, cart_ids
    ldr w0, [x9, #CI_SMOKE]
    bl Lcart_puff
3:  ldr w9, [x19, #C_FLAGS]
    tst w9, #CF_SHOWN
    b.ne 9f
    ADR x9, cart_ids
    ldr w9, [x9, #CI_LIT]
    cmp w21, #0
    csel w9, w9, wzr, gt
    str w9, [x19, #V_SHOW]
9:  LEAVE

; Lcart_hopper(x19, x20 LVL*): MinecartHopper.tick: one item a tick from the container above, or one that lies there
Lcart_hopper:
    ENTER 96
    ldr w9, [x19, #C_FLAGS]
    tst w9, #CF_OFF
    b.ne 9f
    mov x0, x19
    mov w1, #0
    bl _veh_unpack
    cbz w1, 9f
    ldr x21, [x19, #V_PTR]
    ldr w9, [x21, #HO_LOOT]
    cbnz w9, 9f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fmov d3, #1.5
    fadd d3, d1, d3
    fcvtms w9, d0
    fcvtms w10, d3
    sub w10, w10, #1                ; the block above this one is the one it takes from
    fcvtms w11, d2
    stp w9, w10, [x21, #BE_POS]
    str w11, [x21, #BE_POS+8]
    str x20, [x21, #BE_LEVEL]
    fmov d6, #0.5
    fsub d3, d0, d6
    fadd d4, d0, d6
    fsub d5, d2, d6
    fadd d7, d2, d6
    fmov d16, #0.6875
    fadd d16, d1, d16
    fmov d17, #2.0
    fadd d17, d1, d17
    stp d3, d16, [sp]
    stp d5, d4, [sp, #16]
    stp d17, d7, [sp, #32]
    BOXOF x19
    fmov d6, #0.25
    fsub d0, d0, d6
    fsub d2, d2, d6
    fadd d3, d3, d6
    fadd d5, d5, d6
    STBOX sp, 48
    mov x0, x21
    mov x1, sp
    add x2, sp, #48
    bl _be_cart_suck
9:  LEAVE

; Lcart_harm(x19, x20 LVL*, w0 its first tick): what the blocks it was in do to it: fire, cactus, lava
; (Horizon does this when all carts have moved, here each does it by itself)
Lcart_harm:
    ENTER
    mov w27, w0
    ADR x28, _ent_g
    ADR x21, cart_met
    ldp w22, w23, [x21, #4]         ; fire, soul fire
    ldr w24, [x21]                  ; cactus
    ldr w25, [x21, #12]             ; lava in a cauldron
    stp xzr, xzr, [x21]
    adds w9, w22, w23
    b.eq 3f
    mov w0, #160
    bl Lignite
1:  cbz w22, 2f
    sub w22, w22, #1
    fmov s0, #1.0
    ldr w1, [x28, #G_DINFIRE]
    bl Lharm
    cbnz w0, 9f
    b 1b
2:  cbz w23, 3f
    sub w23, w23, #1
    fmov s0, #2.0
    ldr w1, [x28, #G_DINFIRE]
    bl Lharm
    cbnz w0, 9f
    b 2b
3:  cbz w24, 4f
    sub w24, w24, #1
    fmov s0, #1.0
    ldr w1, [x28, #G_DCACTUS]
    bl Lharm
    cbnz w0, 9f
    b 3b
4:  cbz w25, 5f
    mov w0, #300
    bl Lignite
    bl Lcart_douse
    mov w0, w25
    bl Lburn
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 9f
5:  bl Linlava
    cbz w0, 9f
    cmp w27, #0
    mov w0, #1
    cinc w0, w0, eq                 ; isInLava says no in the first tick
    bl Lburn
    cbnz w27, 9f
    ldr d0, [x19, #EN_FALL]
    fmov d1, #0.5
    fmul d0, d0, d1
    str d0, [x19, #EN_FALL]
9:  LEAVE

; Lharm(x19, w1 damage type, s0 how much) -> w0 1 when it is gone
Lharm:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    mov x2, #0
    bl _veh_hurt
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    cset w0, ne
    ldp x29, x30, [sp], #16
    ret

; Lignite(x19, w0 ticks). Leaf
Lignite:
    str wzr, [x19, #E_FROZEN]
    ldr w9, [x19, #EN_FIRE]
    cmp w9, w0
    csel w9, w9, w0, gt
    str w9, [x19, #EN_FIRE]
    ret

; ---------------------------------------------------------------- riders

; Lcart_seat(x19 cart, x21 mob) -> d0 how far above the cart it is (cart_seat_offset)
Lcart_seat:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lhang
    LITSD 1, 0x3e400000             ; 0.1875
    movi d2, #0
    ADR x9, cart_ids
    ldp w10, w11, [x9, #CI_VILLAGER]
    ldr w9, [x21, #EN_TYPE]
    cmp w9, w10
    fcsel d1, d2, d1, eq
    cmp w9, w11
    fcsel d1, d2, d1, eq
    fsub d0, d1, d0
    ldp x29, x30, [sp], #16
    ret

; Lcart_exit(x0 cart, double out[3], s1 width, s2 height, s3 height when it crouches or 0) -> w0 0 standing, 1 crouching,
; 3 lying, 2 on top of the cart: AbstractMinecart.getDismountLocationForPassenger. Who cannot crouch does not lie either
.set CE_CROUCH, 0
.set CE_BOX, 8
.set CE_FACE, 56
Lcart_exit:
    ENTER 80
    mov x19, x0
    mov x21, x1
    fmov s14, s1
    fmov s15, s2
    str s3, [sp, #CE_CROUCH]
    ldr x20, [x19, #EN_LEVEL]
    ldr s0, [x19, #EN_YAW]
    fcvt d0, s0
    LITSD 1, 0x42b40000             ; 90
    fdiv d0, d0, d1
    fmov d1, #0.5
    fadd d0, d0, d1
    fcvtms w9, d0
    ldr w10, [x19, #C_FLAGS]
    mov w11, #1
    mov w12, #3
    tst w10, #CF_FLIP
    csel w11, w12, w11, ne
    add w9, w9, w11
    and w9, w9, #3
    ADR x10, Lfaces4
    add x10, x10, w9, uxtw #1
    ldrsb w22, [x10]                ; where it goes, x and z
    ldrsb w23, [x10, #1]
    fmov s0, #1.0
    fminnm s0, s14, s0
    fmov s1, #0.5
    fmul s0, s0, s1
    fcvt d13, s0                    ; reach
    mov w27, #0                     ; the pose
1:  mov w26, #0                     ; the height
2:  mov w25, #0                     ; the side
3:  ; x = r * -fz + f * fx, z = r * fx + f * fz
    ADR x9, Lsides
    add x9, x9, w25, uxtw #1
    ldrsb w10, [x9]                 ; right
    ldrsb w11, [x9, #1]             ; ahead
    mul w12, w11, w22
    msub w12, w10, w23, w12
    mul w13, w11, w23
    madd w13, w10, w22, w13
    ldr d0, [x19, #EN_POS]
    fcvtms w9, d0
    add w1, w9, w12
    ldr d0, [x19, #EN_POS+16]
    fcvtms w9, d0
    add w3, w9, w13
    ldr d0, [x19, #EN_POS+8]
    fcvtms w2, d0
    cmp w26, #1
    cinc w2, w2, eq
    cset w9, hi
    sub w2, w2, w9
    stp w1, w2, [sp, #CE_FACE]
    str w3, [sp, #CE_FACE+8]
    bl Lfloor
    cbz w0, 5f
    ldp w1, w2, [sp, #CE_FACE]
    ldr w3, [sp, #CE_FACE+8]
    fmov d1, #0.5
    scvtf d8, w1
    fadd d8, d8, d1
    scvtf d9, w2
    fadd d9, d9, d0
    scvtf d10, w3
    fadd d10, d10, d1
    ldr s4, [sp, #CE_CROUCH]
    LITS s5, F_0_6
    cmp w27, #1
    fcsel s4, s5, s4, hi
    fcsel s4, s15, s4, lo
    fcvt d7, s4
    fsub d0, d8, d13
    fmov d1, d9
    fsub d2, d10, d13
    fadd d3, d8, d13
    fadd d4, d9, d7
    fadd d5, d10, d13
    STBOX sp, CE_BOX
    mov x0, x20
    add x1, sp, #CE_BOX
    bl Lfree
    cbnz w0, 8f
5:  add w25, w25, #1
    cmp w25, #8
    b.lo 3b
    add w26, w26, #1
    mov w9, #3
    cmp w27, #2                     ; not a block lower when lying: POSE_DISMOUNT_HEIGHTS
    cset w10, eq
    sub w9, w9, w10
    cmp w26, w9
    b.lo 2b
    add w27, w27, #1
    cmp w27, #3
    b.hs 7f
    ldr s0, [sp, #CE_CROUCH]
    fcmp s0, #0.0
    b.gt 1b
7:  ldp d8, d9, [x19, #EN_POS]
    ldr d10, [x19, #EN_POS+16]
    ldr s0, [x19, #EN_HEIGHT]
    fcvt d0, s0
    fadd d9, d9, d0
    mov w27, #1                     ; answers 2
    b 9f
8:  cmp w27, #2                     ; lying is 3
    b.lo 91f
9:  add w27, w27, #1
91: stp d8, d9, [x21]
    str d10, [x21, #16]
    mov w0, w27
    LEAVE
.section __TEXT,__const
Lfaces4: .byte 0, 1,  -1, 0,  0, -1,  1, 0      ; south west north east
Lsides:  .byte 1, 0,  -1, 0,  1, -1,  -1, -1,  1, 1,  -1, 1,  0, -1,  0, 1
.text
.p2align 2

; Lcart_wet(x20 PL*, w21 PF_* so far) -> w21: a rider is in what the cart rolls through
Lcart_wet:
    ENTER
    mov w22, w21
    ADR x9, _ent_g
    ldr x23, [x9, #G_PLEVEL]
    mov w24, #0
1:  ldp d0, d8, [x20, #PL_POS]
    ldr d2, [x20, #PL_POS+16]
    cbz w24, 2f
    ldr s3, [x20, #PL_EYE]
    fcvt d3, s3
    fadd d8, d8, d3
2:  mov x0, x23
    fcvtms w1, d0
    fcvtms w2, d8
    fcvtms w3, d2
    bl _ent_fluid_at
    cbz w0, 3f
    fcvtms w9, d8
    scvtf d1, w9
    fcvt d0, s0
    fadd d0, d1, d0
    fcmp d0, d8
    b.le 3f
    cmp w0, #1
    mov w9, #PF_INWATER
    mov w10, #PF_INLAVA
    csel w9, w9, w10, eq
    mov w10, #PF_EYEWATER
    csel w10, w10, wzr, eq
    cmp w24, #0
    csel w9, w9, w10, eq
    orr w22, w22, w9
3:  add w24, w24, #1
    cmp w24, #2
    b.lo 1b
    mov w0, w22
    LEAVE

; ---------------------------------------------------------------- new carts, clicks

; _veh_cart_new(LVL*, w1 entity type, d0 x, d1 y, d2 z) -> EN* or 0: a new minecart stands there
FN _veh_cart_new
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _ent_spawn
    cbz x0, 1f
    bl Lcart_make
1:  ldp x29, x30, [sp], #16
    ret

; _veh_use_on(LVL*, PL*, SK*, const HT*) -> w0 0 the stack is no minecart, 1 it stands on the rail there and one item is
; used up, 2 that is no rail: the click is over (MinecartItem.useOn)
FN _veh_use_on
    ENTER
    mov x20, x0
    mov x21, x1
    mov x22, x2
    mov x23, x3
    mov x0, x22
    bl _item_empty
    cbnz w0, 8f
    CSTR x0, "minecraft:item"
    ldr w1, [x22, #SK_ITEM]
    bl _reg_name
    cbz x0, 8f
    bl _ent_find                    ; the item has the name of its entity
    cmp w0, #256
    b.hs 8f
    mov w24, w0
    ADR x9, _veh_kind
    ldr w9, [x9, w24, uxtw #2]
    and w9, w9, #VK_CLASS
    cmp w9, #VC_CART
    b.ne 8f
    mov x0, x20
    ldp w1, w2, [x23, #HT_X]
    ldr w3, [x23, #HT_Z]
    bl Lrail
    cbz w0, 7f
    ldp w1, w2, [x23, #HT_X]
    ldr w3, [x23, #HT_Z]
    and w9, w0, #15
    sub w9, w9, #3
    fmov d6, #0.5
    movi d3, #0
    cmp w9, #3
    fcsel d3, d6, d3, ls            ; higher on a slope
    scvtf d0, w1
    fadd d0, d0, d6
    scvtf d1, w2
    mov x9, #0x3fb0000000000000     ; 0.0625
    fmov d7, x9
    fadd d1, d1, d7
    fadd d1, d1, d3
    scvtf d2, w3
    fadd d2, d2, d6
    mov x0, x20
    mov w1, w24
    bl _veh_cart_new
    cbz x0, 7f
    ldr w9, [x21, #PL_MODE]
    cmp w9, #GM_CREATIVE
    cset w2, eq
    mov x0, x22
    mov w1, #1
    bl _item_consume
    mov w0, #1
    LEAVE
7:  mov w0, #2
    LEAVE
8:  mov w0, #0
    LEAVE

; Lcart_click(x19, w22 its _veh_kind, w21 1 when the player sneaks) -> w0 1 when the right click was for it
Lcart_click:
    ENTER
    mov w9, #(VK_CHEST | VK_HOPPER)
    tst w22, w9
    b.eq 1f
    bl Lopen_hold
    b 8f
1:  tst w22, #VK_SEAT
    b.eq 2f
    cbnz w21, 9f
    ldr w0, [x19, #EN_ID]
    bl _veh_count
    cbnz w0, 9f
    bl Lget_in
    cbz w0, 9f
    b 8f
2:  tst w22, #VK_FURNACE
    b.eq 9f
    ; coal
    ADR x9, _ent_g
    ldp x23, x24, [x9, #G_INV]
    ldr x24, [x9, #G_PLAYER]
    cbz x23, 8f
    cbz x24, 8f
    ldr w9, [x23, #IV_SELECTED]
    ubfiz x9, x9, #5, #32
    add x23, x23, x9
    mov x0, x23
    bl _item_empty
    cbnz w0, 8f
    ADR x9, cart_ids
    ldr w0, [x9, #CI_FUEL]
    ldr w1, [x23, #SK_ITEM]
    bl _tag_has
    cbz w0, 8f
    ldr w9, [x19, #C_FUEL]
    mov w10, #3600
    add w9, w9, w10
    mov w10, #32000
    cmp w9, w10
    b.gt 8f
    str w9, [x19, #C_FUEL]
    cmp w9, #0
    b.le 3f
    ldr d0, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS+16]
    ldr d2, [x24, #PL_POS]
    ldr d3, [x24, #PL_POS+16]
    fsub d0, d0, d2
    fsub d1, d1, d3
    str d0, [x19, #C_PUSH]
    str xzr, [x19, #C_PUSH+8]
    str d1, [x19, #C_PUSH+16]
3:  ldr w9, [x24, #PL_MODE]
    cmp w9, #GM_CREATIVE
    cset w2, eq
    mov x0, x23
    mov w1, #1
    bl _item_consume
8:  mov w0, #0
    bl _sv_swing
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; _veh_container(LVL*, const double box[6]) -> BE* or 0: what hoppers reach in that box: one of the chest and hopper
; carts and chest boats there, picked at random. Its BE_LEVEL and BE_POS are where it is now
FN _veh_container
    ENTER
    mov x20, x0
    mov x21, x1
    ADR x2, veh_near
    mov w3, #MAX_NEAR
    bl _ent_in_box
    mov w22, w0
    mov w1, w0
    bl Lby_join
    ; the holds move to the front, carts before boats
    mov w23, #0
    mov w24, #VC_CART
1:  mov w25, #0
2:  cmp w25, w22
    b.hs 4f
    ADR x9, veh_near
    ldr x0, [x9, w25, uxtw #3]
    add w25, w25, #1
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 2b
    bl Lkind
    mov w9, #(VK_CHEST | VK_HOPPER)
    tst w0, w9
    b.eq 2b
    and w0, w0, #VK_CLASS
    cmp w0, w24
    b.ne 2b
    ADR x9, veh_near
    sub w10, w25, #1
    ldr x11, [x9, w10, uxtw #3]
    ADR x9, cart_holds
    str x11, [x9, w23, uxtw #3]
    add w23, w23, #1
    b 2b
4:  cmp w24, #VC_CART
    mov w24, #VC_BOAT
    b.eq 1b
    cbz w23, 9f
    add x0, x20, #LVL_RNG
    mov w1, w23
    bl _lr_bound
    ADR x9, cart_holds
    ldr x19, [x9, w0, uxtw #3]
    mov x0, x19
    mov w1, #0
    bl _veh_unpack
    cbz w1, 9f
    ldr x0, [x19, #V_PTR]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    stp w9, w10, [x0, #BE_POS]
    str w11, [x0, #BE_POS+8]
    str x20, [x0, #BE_LEVEL]
    LEAVE
9:  mov x0, #0
    LEAVE
.zerofill __DATA,__bss,cart_holds,MAX_NEAR*8,3

; ---------------------------------------------------------------- saving

; w0 = the byte, short or int at \key of the compound in x20, or \default when there is none
.macro CARTINT key, default
    CSTR x0, "\key"
    mov w1, #\default
    bl Lcart_int
.endm
Lcart_int:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str w1, [sp, #16]
    mov x2, x0
    mov x1, x20
    add x0, sp, #32
    bl _nbtr_get
    mov w9, w0
    ldr w0, [sp, #16]
    cbz w9, 1f
    cmp w9, #6
    b.hi 1f
    add x0, sp, #32
    bl _nbtr_int
1:  ldp x29, x30, [sp], #80
    ret
; Lcart_num(x0 key, d0 default) -> d0
Lcart_num:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str d0, [sp, #16]
    mov x2, x0
    mov x1, x20
    add x0, sp, #32
    bl _nbtr_get
    ldr d0, [sp, #16]
    cbz w0, 1f
    cmp w0, #6
    b.hi 1f
    add x0, sp, #32
    bl _nbtr_num
1:  ldp x29, x30, [sp], #80
    ret

; Lcart_read(EN*, const NV*): a cart out of its compound
Lcart_read:
    ENTER
    mov x19, x0
    mov x20, x1
    bl Lcart_make
    mov w21, #CF_MADE
    CARTINT "FlippedRotation", 0
    tst w0, #255
    cset w9, ne
    bfi w21, w9, #1, #1             ; CF_FLIP
    CARTINT "HasTicked", 0          ; it is saved while it has not
    tst w0, #255
    cset w9, ne
    bfi w21, w9, #5, #1             ; CF_FIRST
    CARTINT "Enabled", 1
    tst w0, #255
    cset w9, eq
    bfi w21, w9, #6, #1             ; CF_OFF
    CARTINT "DisplayOffset", 0
    str w0, [x19, #V_SHOWOFF]
    mov x0, x20
    CSTR x1, "DisplayState"
    bl _entsave_state
    tbnz w0, #31, 1f
    cmp w0, #0
    csinv w0, w0, wzr, ne           ; air: nothing is shown
    str w0, [x19, #V_SHOW]
    orr w21, w21, #CF_SHOWN
1:  str w21, [x19, #C_FLAGS]
    bl Lcartkind
    mov w22, w0
    tst w22, #VK_FURNACE
    b.eq 2f
    CARTINT "Fuel", 0
    sxth w0, w0
    str w0, [x19, #C_FUEL]
    CSTR x0, "PushX"
    movi d0, #0
    bl Lcart_num
    str d0, [x19, #C_PUSH]
    CSTR x0, "PushZ"
    movi d0, #0
    bl Lcart_num
    str d0, [x19, #C_PUSH+16]
2:  tst w22, #VK_TNT
    b.eq 3f
    CSTR x0, "fuse"
    mov w1, #-1
    bl Lcart_int
    add w0, w0, #1
    cmp w0, #0
    csel w0, w0, wzr, gt
    str w0, [x19, #V_FUSE]
.irp i, 0,1
.if \i == 0
    CSTR x0, "explosion_power"
    fmov d0, #4.0
.else
    CSTR x0, "explosion_speed_factor"
    fmov d0, #1.0
.endif
    bl Lcart_num
    fcvt s0, d0
    movi d1, #0
    fmaxnm s0, s0, s1
    LITS s1, 0x43000000             ; 128
    fminnm s0, s0, s1
    str s0, [x19, #C_POWER+\i*4]
.endr
3:  mov x0, x19
    mov x1, x20
    bl Lhold_read
    LEAVE

.macro PUTCART kind, key, v
    sxtw x2, \v
    mov x0, x20
    CSTR x1, "\key"
    bl _nbtw_\kind
.endm
; Lcart_write(EN*, NW*): what a cart has beside the common tags. DisplayState and DisplayOffset stay as they were loaded
Lcart_write:
    ENTER
    mov x19, x0
    mov x20, x1
    bl Lcart_make
    ldr w21, [x19, #C_FLAGS]
    bl Lcartkind
    mov w22, w0
    ubfx w9, w21, #1, #1
    PUTCART byte, FlippedRotation, w9
    ubfx w9, w21, #5, #1
    PUTCART byte, HasTicked, w9
    tst w22, #VK_HOPPER
    b.eq 1f
    ubfx w9, w21, #6, #1
    eor w9, w9, #1
    PUTCART byte, Enabled, w9
1:  tst w22, #VK_FURNACE
    b.eq 2f
    ldr d0, [x19, #C_PUSH]
    mov x0, x20
    CSTR x1, "PushX"
    bl _nbtw_double
    ldr d0, [x19, #C_PUSH+16]
    mov x0, x20
    CSTR x1, "PushZ"
    bl _nbtw_double
    ldrsh w9, [x19, #C_FUEL]
    PUTCART short, Fuel, w9
2:  tst w22, #VK_TNT
    b.eq 5f
    ldr w9, [x19, #V_FUSE]
    sub w9, w9, #1
    PUTCART int, fuse, w9
    ldr s8, [x19, #C_POWER]
    fmov s1, #4.0
    CSTR x1, "explosion_power"
    bl Lcart_putf
    ldr s8, [x19, #C_SPEEDF]
    fmov s1, #1.0
    CSTR x1, "explosion_speed_factor"
    bl Lcart_putf
5:  mov x0, x19
    mov x1, x20
    bl Lhold_write
    LEAVE
; Lcart_putf(x19, x20 NW*, x1 key, s8 value, s1 default): only when it differs
Lcart_putf:
    fcmp s8, s1
    b.eq 1f
    mov x0, x20
    fmov s0, s8
    b _nbtw_float
1:  mov x0, x19
    b _entsave_untag

; ---------------------------------------------------------------- drawing

; _veh_cart_pose(EN*, s0 how far into the tick, float out[3]) -> w0 1 on a rail: out is how far from its place it is
; drawn, s0 the yaw, s1 the pitch (cart_geometry). 0: as it is
FN _veh_cart_pose
    ENTER 80
    mov x19, x0
    mov x21, x1
    ldr x20, [x19, #EN_LEVEL]
    cbz x20, 9f
    fcvt d3, s0
    add x9, x19, #EN_PREV
    add x10, x19, #EN_POS
.irp i, 0,1,2
    ldr d\i, [x9, #8*\i]
    ldr d4, [x10, #8*\i]
    fsub d4, d4, d\i
    fmul d4, d4, d3
    fadd d\i, d\i, d4
    str d\i, [sp, #8*\i]
.endr
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    bl Lrail_pos
    cbz w0, 9f
    stp d0, d1, [sp, #24]
    str d2, [sp, #40]
    LITSD 3, 0x3e99999a             ; 0.3
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl Lrail_off
    cbnz w0, 1f
    ldp d0, d1, [sp, #24]
    ldr d2, [sp, #40]
1:  stp d0, d1, [sp, #48]           ; ahead
    str d2, [sp, #64]
    LITSD 3, 0xbe99999a
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl Lrail_off
    cbnz w0, 2f
    ldp d0, d1, [sp, #24]
    ldr d2, [sp, #40]
2:  ldp d3, d4, [sp, #48]
    ldr d5, [sp, #64]
    fadd d6, d4, d1                 ; the height between the two
    fmov d7, #0.5
    fmul d6, d6, d7
    fsub d11, d0, d3                ; from ahead to behind
    fsub d12, d1, d4
    fsub d13, d2, d5
    ldr d0, [sp, #24]
    fsub d0, d0, d8
    fcvt s0, d0
    fsub d1, d6, d9
    fcvt s1, d1
    ldr d2, [sp, #40]
    fsub d2, d2, d10
    fcvt s2, d2
    stp s0, s1, [x21]
    str s2, [x21, #8]
    fmul d0, d11, d11
    fmul d1, d12, d12
    fadd d0, d0, d1
    fmul d1, d13, d13
    fadd d0, d0, d1
    fcmp d0, #0.0
    b.eq 9f
    fsqrt d0, d0
    fdiv d11, d11, d0
    fdiv d12, d12, d0
    fdiv d13, d13, d0
    fmov d0, d13
    fmov d1, d11
    bl _atan2
    LITSD 1, F_180
    fmul d0, d0, d1
    LITD d1, Lpi
    fdiv d0, d0, d1
    fcvt s14, d0
    fmov d0, d12
    bl _atan
    LITSD 1, 0x42920000             ; 73
    fmul d0, d0, d1
    fcvt s1, d0
    fmov s0, s14
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE
