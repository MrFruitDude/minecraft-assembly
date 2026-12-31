; The exit portal of the End and the platform where players arrive, in a world that is being played.
; Horizon: horizon-client/src/game/world/end.rs (ensure_exit_portal, podium_ground, podium_level, activate_exit_portal,
; place_podium, end_arrival_transition). The generation features of the same shapes are in feat_end.s; no vanilla biome
; has the podium, so no generated chunk holds one: it comes when a player first gets there.
; Keeps nothing between calls. The caller sees to it that the chunks are there: -1..0 by -1..0 for the portal, 6 by -1..0
; for the platform.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "endportal.inc"

.macro XGET x, y, z                 ; w0 the state; x19 EO*
    mov w1, \x
    mov w2, \y
    mov w3, \z
    ldp x0, x9, [x19, #EO_CTX]
    blr x9
.endm
.macro XSET x, y, z, flags
    mov w1, \x
    mov w2, \y
    mov w3, \z
    mov w5, #\flags
    ldr x0, [x19, #EO_CTX]
    ldr x9, [x19, #EO_SET]
    blr x9
.endm
.macro STATE name, at               ; [sp + at] = its default state
    CSTR x0, "\name"
    bl _st_find
    tbnz w0, #31, Lmissing
    str w0, [sp, #\at]
.endm

; _eport_level(EO*) -> w0 y of the portal that stands there (its rim), 0 none. Read from all its bedrock, so that a broken
; middle column does not hide it: the best match of at least 3, the highest of equals.
FN _eport_level
    ENTER 16
    mov x19, x0
    STATE "minecraft:bedrock", 0
    ldr w20, [sp]
    mov w21, #0                     ; best
    mov w22, #0                     ; its y
    mov w23, #1                     ; y
1:  mov w24, #0                     ; matches
    mov w25, #0
2:  add w10, w23, w25               ; the column, 4 high
    XGET #0, w10, #0
    cmp w0, w20
    cinc w24, w24, eq
    add w25, w25, #1
    cmp w25, #4
    b.lt 2b
    mov w25, #-4                    ; z
3:  mov w26, #-4                    ; x
4:  mul w9, w25, w25
    madd w9, w26, w26, w9
    cmp w9, #12                     ; < 12.25
    b.gt 6f
    sub w27, w23, #1
    cmp w9, #5                      ; disc below: flat + 1 < 6.25
    b.le 5f
    mov w27, w23
    cmp w9, #7                      ; rim: flat >= 6.25
    b.lt 6f
5:  XGET w26, w27, w25
    cmp w0, w20
    cinc w24, w24, eq
6:  add w26, w26, #1
    cmp w26, #4
    b.le 4b
    add w25, w25, #1
    cmp w25, #4
    b.le 3b
    cmp w24, #3
    b.lt 7f
    cmp w24, w21
    b.lt 7f
    mov w21, w24
    mov w22, w23
7:  add w23, w23, #1
    cmp w23, #253
    b.lt 1b
    mov w0, w22
    LEAVE

Lmissing:
    CSTR x0, "endportal: a block is missing in the pack"
    bl _rt_panic

; _eport_ground(EO*) -> w0 y where a new portal goes: the ground at 0, 0, below bedrock that lies above y 63, at least 1
FN _eport_ground
    ENTER 16
    mov x19, x0
    STATE "minecraft:bedrock", 0
    ldr w20, [sp]
    ldr x9, [x19, #EO_TOP]
    cbz x9, 1f
    ldr x0, [x19, #EO_CTX]
    mov w1, #0
    mov w2, #0
    blr x9
    sub w21, w0, #1
    b 3f
1:  mov w0, #0
    CSTR x1, "minecraft:blocks_motion_in_heightmap_no_leaves"
    bl _tag_find
    mov w22, w0
    mov w21, #255
2:  XGET #0, w21, #0
    bl _st_rec
    ldrb w9, [x0, #ST_FLUID]
    cbnz w9, 3f
    ldrh w1, [x0, #ST_BLOCK]
    mov w0, w22
    bl _tag_has
    cbnz w0, 3f
    subs w21, w21, #1
    b.pl 2b
3:  cmp w21, #63
    b.le 4f
    XGET #0, w21, #0
    cmp w0, w20
    b.ne 4f
    sub w21, w21, #1
    b 3b
4:  mov w0, #1
    cmp w21, #1
    csel w0, w21, w0, gt
    LEAVE

; _eport_place(EO*, w1 x, w2 y, w3 z, w4 open): the podium with its portal's level at y; open: with the portal in it
.set PL_BEDROCK, 0
.set PL_AIR, 4
.set PL_STONE, 8
.set PL_INSIDE, 12
FN _eport_place
    ENTER 32
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    STATE "minecraft:bedrock", PL_BEDROCK
    STATE "minecraft:air", PL_AIR
    STATE "minecraft:end_stone", PL_STONE
    STATE "minecraft:end_portal", PL_INSIDE
    ldr w9, [sp, #PL_AIR]
    ldr w10, [sp, #PL_INSIDE]
    cmp w23, #0
    csel w10, w10, w9, ne
    str w10, [sp, #PL_INSIDE]
    mov w24, #-1                    ; dy. Horizon goes up to 32; from 4 on everything is outside the ball
1:  mov w25, #-4                    ; dz
2:  mov w26, #-4                    ; dx
3:  mul w9, w24, w24
    madd w9, w25, w25, w9
    madd w9, w26, w26, w9
    cmp w9, #12                     ; 3.5 * 3.5 = 12.25
    b.gt 5f
    cmp w9, #6                      ; 2.5 * 2.5 = 6.25
    cset w10, gt                    ; the rim
    ldp w11, w12, [sp, #PL_BEDROCK]
    ldp w13, w14, [sp, #PL_STONE]
    cmp w10, #0
    csel w4, w13, w11, ne           ; below: end stone around, bedrock inside
    csel w15, w11, w14, ne          ; the level itself: bedrock around
    cmp w24, #0
    csel w4, w15, w4, eq
    csel w4, w12, w4, gt
    add w10, w20, w26
    add w11, w21, w24
    add w12, w22, w25
    XSET w10, w11, w12, 0
5:  add w26, w26, #1
    cmp w26, #4
    b.le 3b
    add w25, w25, #1
    cmp w25, #4
    b.le 2b
    add w24, w24, #1
    cmp w24, #3
    b.le 1b
    mov w24, #0                     ; the column
6:  ldr w4, [sp, #PL_BEDROCK]
    add w10, w21, w24
    XSET w20, w10, w22, 0
    add w24, w24, #1
    cmp w24, #4
    b.lt 6b
    ADR x23, Ltorches
    mov w24, #4
7:  ldp x0, x9, [x23]
    str x9, [sp, #16]               ; dx, dz
    bl _st_find
    tbnz w0, #31, Lmissing
    mov w4, w0
    ldp w10, w12, [sp, #16]
    add w10, w20, w10
    add w11, w21, #2
    add w12, w22, w12
    XSET w10, w11, w12, 0
    add x23, x23, #16
    subs w24, w24, #1
    b.ne 7b
    LEAVE

    .section __TEXT,__cstring,cstring_literals
Lnorth: .asciz "minecraft:wall_torch[facing=north]"
Lsouth: .asciz "minecraft:wall_torch[facing=south]"
Lwest: .asciz "minecraft:wall_torch[facing=west]"
Least: .asciz "minecraft:wall_torch[facing=east]"
    .section __DATA,__const
    .p2align 3
Ltorches:                           ; state, dx, dz
    .quad Lnorth
    .long 0, -1
    .quad Lsouth
    .long 0, 1
    .quad Lwest
    .long -1, 0
    .quad Least
    .long 1, 0
    .text

; _eport_ensure(EO*, w1 won, i32 place[3]) -> w0 0 found one, 1 built one; place is its portal's place, to be kept with the
; world. Call it when the middle of the End is there and the world knows no place yet: with a place known, a portal that
; somebody broke stays broken. won: the dragon was killed before, so it is open.
FN _eport_ensure
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    stp wzr, wzr, [x21]
    str wzr, [x21, #8]
    bl _eport_level
    cbz w0, 1f
    str w0, [x21, #4]
    mov w0, #0
    b 9f
1:  mov x0, x19
    bl _eport_ground
    str w0, [x21, #4]
    mov w2, w0
    mov x0, x19
    mov w1, #0
    mov w3, #0
    mov w4, w20
    bl _eport_place
    mov w0, #1
9:  LEAVE

; _eport_open(EO*, w1 known, i32 place[3]): the dragon is dead. known 1: place is the portal's; 0: it is looked for, and
; place filled in, to be kept. known -1: neither known nor are the chunks there: 0 61 0, place stays as it is.
FN _eport_open
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov w22, #0
    mov w23, #61
    mov w24, #0
    tbnz w20, #31, 3f
    cbnz w20, 2f
    bl _eport_level
    cbnz w0, 1f
    mov x0, x19
    bl _eport_ground
1:  stp wzr, w0, [x21]
    str wzr, [x21, #8]
2:  ldp w22, w23, [x21]
    ldr w24, [x21, #8]
3:  mov x0, x19
    mov w1, w22
    mov w2, w23
    mov w3, w24
    mov w4, #1
    bl _eport_place
    LEAVE

; _eport_platform(EO*) -> w0 blocks changed: 5x5 obsidian at y 48 around 100, 0 with three free blocks above, made again
; whenever somebody arrives. What stood there drops. The traveller goes to 100.5 49 0.5, facing west (yaw 90).
FN _eport_platform
    ENTER 16
    mov x19, x0
    STATE "minecraft:obsidian", 0
    STATE "minecraft:air", 4
    mov w20, #0
    mov w21, #-2                    ; dz
1:  mov w22, #98                    ; x
2:  mov w23, #48                    ; y
3:  ldp w24, w9, [sp]
    cmp w23, #48
    csel w24, w24, w9, eq
    XGET w22, w23, w21
    cmp w0, w24
    b.eq 4f
    add w20, w20, #1
    mov w4, w24
    XSET w22, w23, w21, EOF_DROP
4:  add w23, w23, #1
    cmp w23, #52
    b.lt 3b
    add w22, w22, #1
    cmp w22, #102
    b.le 2b
    add w21, w21, #1
    cmp w21, #2
    b.le 1b
    mov w0, w20
    LEAVE
