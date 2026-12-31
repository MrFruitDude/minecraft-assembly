; Ladders, vines, trapdoors, scaffolding, powder snow, cobwebs and berry bushes in player.s, every tick bit for bit
; (and walking with an item in use) against test/fixtures/climb.bin, which test/climb_oracle.rs works out with Horizon's own kernels.
;   TN=player_climb tools/t.sh player ../test/stub_piston world blocks pack jmath
.include "test.inc"
.include "contract.inc"
.include "parity.inc"
.include "test/sense.inc"

.set NKINDS, 12
.section __DATA,__const
.p2align 3
Lkinds:                             ; the kinds of climb_oracle.rs
    .quad K0, K1, K2, K3, K4, K5, K6, K7, K8, K9, K10, K11
.section __TEXT,__cstring
K0: .asciz "minecraft:stone"
K1: .asciz "minecraft:ladder[facing=north]"
K2: .asciz "minecraft:ladder[facing=south]"
K3: .asciz "minecraft:vine[south=true]"
K4: .asciz "minecraft:oak_trapdoor[facing=north,open=true]"
K5: .asciz "minecraft:waxed_copper_trapdoor[facing=south,open=true]"
K6: .asciz "minecraft:scaffolding[distance=0,bottom=false]"
K7: .asciz "minecraft:scaffolding[distance=1,bottom=true]"
K8: .asciz "minecraft:scaffolding[distance=1,bottom=false]"
K9: .asciz "minecraft:powder_snow"
K10: .asciz "minecraft:cobweb"
K11: .asciz "minecraft:sweet_berry_bush[age=2]"
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,use_kind,4,2     ; what use answers: 0 none, else a place in use_speed; + 16: rules out a sprint
.section __TEXT,__const
.p2align 2
use_speed: .long 0, 0x3e4ccccd, 0x3f000000, 0, 0x3f800000
.zerofill __DATA,__bss,states,4*NKINDS,3
.text

; put(x0 blocks of a case, w1 n, w2 1 the block or 0 air)
put:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
1:  cbz w20, 9f
    ldp w0, w1, [x19]
    ldp w2, w3, [x19, #8]
    add x19, x19, #16
    ADR x9, states
    ldr w3, [x9, w3, uxtw #2]
    cmp w21, #0
    csel w3, w3, wzr, ne
    bl _world_set_block
    sub w20, w20, #1
    b 1b
9:  LEAVE

; use() -> w0, s0: _player_use_fn
use:
    ADR x9, use_kind
    ldr w9, [x9]
    and w10, w9, #15
    ADR x11, use_speed
    ldr s0, [x11, w10, uxtw #2]
    cmp w10, #0
    cset w0, ne
    ubfx w9, w9, #4, #1
    orr w0, w0, w9, lsl #1
    ret

; sprints(x19 PL, w20 for use_kind) -> w0 1 when the player sprints after a tick
sprints:
    ENTER
    ADR x9, use_kind
    str w20, [x9]
    mov x0, x19
    bl _player_tick
    ldr w0, [x19, #PL_FLAGS]
    ubfx w0, w0, #2, #1
    LEAVE

FN _main
    ENTER 32
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    cbz w0, 1f
    CSTR x0, "no data pack in build/pack"
    bl _rt_panic
1:  bl _jm_init
    ADR x19, Lkinds
    ADR x20, states
    mov w21, #0
2:  ldr x0, [x19, w21, uxtw #3]
    bl _st_find
    str w0, [x20, w21, uxtw #2]
    cmp w0, #0
    cset x0, gt
    CHECK "state known", x21
    add w21, w21, #1
    cmp w21, #NKINDS
    b.ne 2b

    ; stone at y = 63 under everything
    mov w19, #-1
3:  mov w20, #-1
4:  mov w0, w19
    mov w1, w20
    bl _chunk_new
    mov w9, #CS_GENERATED
    str w9, [x0, #CH_STATE]
    bl _world_insert
    add w20, w20, #1
    cmp w20, #1
    b.le 4b
    add w19, w19, #1
    cmp w19, #1
    b.le 3b
    mov w19, #-16
5:  mov w20, #-16
6:  mov w0, w19
    mov w1, #63
    mov w2, w20
    ADR x9, states
    ldr w3, [x9]
    bl _world_set_block
    add w20, w20, #1
    cmp w20, #32
    b.ne 6b
    add w19, w19, #1
    cmp w19, #32
    b.ne 5b

    ; without an inventory there are no boots, and asking works before the first tick
    ADR x0, pl
    movi d0, #0
    fmov d1, d0
    fmov d2, d0
    bl _player_init
    ADR x0, pl
    CKCALL _player_on_climbable
    cmp w0, #0
    cset x0, eq
    CHECK "nothing to climb in the air", #0
    CSTR x0, "minecraft:leather_boots"
    bl _item_find
    ADR x9, iv
    str w0, [x9, #36*SK_SIZE+SK_ITEM]
    ADR x10, _player_inv
    str x9, [x10]

    CSTR x0, "test/fixtures/climb.bin"
    add x1, sp, #16
    bl _rt_read_file
    cbnz x0, 7f
    CSTR x0, "SKIP climb.bin\n"
    bl _printf
    b 99f
7:  ldr w28, [x0]                   ; cases
    add x27, x0, #4
    mov w26, #0
    mov w25, #0                     ; ticks
10: cmp w26, w28
    b.eq 90f
    ADR x19, pl
    ldp d0, d1, [x27]
    ldr d2, [x27, #16]
    mov x0, x19
    CKCALL _player_init
    SENSE_INIT
    ldr w9, [x27, #24]
    str w9, [x19, #PL_YAW]
    ldr w9, [x27, #28]
    ADR x10, iv
    str w9, [x10, #36*SK_SIZE+SK_COUNT]
    ldp w21, w22, [x27, #32]        ; blocks, ticks
    add x20, x27, #40
    stp x20, x21, [sp]
    mov x0, x20
    mov w1, w21
    mov w2, #1
    bl put
    add x24, x20, w21, uxtw #4
    mov w23, #0
    mov w27, #0                     ; whether this case failed already
20: cmp w23, w22
    b.eq 30f
    ldr w9, [x24]
    lsr w10, w9, #8
    ADR x11, use_kind
    str w10, [x11]
    ADR x10, _player_use_fn
    ADR x11, use
    str x11, [x10]
    and w9, w9, #255
    str w9, [x19, #PL_INPUT]
    SENSE_BEFORE
    mov x0, x19
    CKCALL _player_tick
    SENSE_AFTER
    ldp x9, x10, [x24, #8]
    ldr x11, [x24, #24]
    ldp x12, x13, [x19, #PL_POS]
    ldr x14, [x19, #PL_POS+16]
    cmp x9, x12
    ccmp x10, x13, #0, eq
    ccmp x11, x14, #0, eq
    ldp x9, x10, [x24, #32]
    ldr x11, [x24, #48]
    ldp x12, x13, [x19, #PL_VEL]
    ldr x14, [x19, #PL_VEL+16]
    ccmp x9, x12, #0, eq
    ccmp x10, x13, #0, eq
    ccmp x11, x14, #0, eq
    ldr w9, [x24, #4]
    ldr w10, [x19, #PL_FLAGS]
    and w10, w10, #PF_GROUND
    ccmp w9, w10, #0, eq
    cset w20, eq
    ldr d0, [x24, #56]              ; the fall is an f32 here and an f64 there
    ldr s1, [x19, #PL_FALL]
    fcvt d1, s1
    fabd d0, d0, d1
    MOV32 w9, 0x3727c5ac            ; 1e-5
    fmov s1, w9
    fcvt d1, s1
    fcmp d0, d1
    csel w20, w20, wzr, ls
    cbnz w27, 21f
    cbnz w20, 21f
    mov w27, #1
    mov w9, #1000
    madd w21, w26, w9, w23
    sub sp, sp, #64
    ldp d0, d1, [x24, #8]
    ldr d2, [x24, #24]
    ldp d3, d4, [x19, #PL_POS]
    ldr d5, [x19, #PL_POS+16]
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    CSTR x0, "  want %.17g %.17g %.17g\n  have %.17g %.17g %.17g\n"
    bl _printf
    ldp d0, d1, [x24, #40]
    ldp d2, d3, [x19, #PL_VEL+8]
    ldr s4, [x19, #PL_FALL]
    fcvt d4, s4
    ldr d5, [x24, #56]
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d5, d4, [sp, #32]
    CSTR x0, "  speed y z want %.17g %.17g have %.17g %.17g, fall %.9g %.9g\n"
    bl _printf
    add sp, sp, #64
    mov x0, #0
    CHECK "case * 1000 + tick", x21
21: add x24, x24, #64
    add w23, w23, #1
    add w25, w25, #1
    b 20b
30: cmp w27, #0
    cset x0, eq
    CHECK "case", x26
    ldp x0, x1, [sp]                ; take this case's blocks away; the next one starts after the ticks
    mov w2, #0
    bl put
    mov x27, x24
    add w26, w26, #1
    b 10b
90: cmp w25, #1000
    cset x0, gt
    CHECK "fixture not empty", x25
    str x25, [sp]
    str x26, [sp, #8]
    CSTR x0, "  climb.bin              %d ticks in %d cases\n"
    bl _printf
    ; up a ladder under water: 0.2, then water's drag and a sixteenth of the gravity (living_fluid.rs
    ; dragged_velocity and fluid_falling_adjusted_movement). Worked out by hand: 0.2 * 0.8f - 0.08 / 16
    CSTR x0, "minecraft:ladder[facing=north,waterlogged=true]"
    bl _st_find
    mov w21, w0
    mov w20, #64
91: mov w0, #0
    mov w1, w20
    mov w2, #0
    mov w3, w21
    bl _world_set_block
    add w20, w20, #1
    cmp w20, #70
    b.ne 91b
    ADR x19, pl
    mov x0, x19
    fmov d0, #0.5
    MOV64 x9, 0x4050000000000000    ; 64
    fmov d1, x9
    fmov d2, #0.5
    bl _player_init
    mov w9, #IN_FWD
    str w9, [x19, #PL_INPUT]
    mov w20, #12
92: mov x0, x19
    CKCALL _player_tick
    subs w20, w20, #1
    b.ne 92b
    ldr x9, [x19, #PL_VEL+8]
    MOV64 x10, 0x3fc3d70a428f5c29
    cmp x9, x10
    cset x0, eq
    CHECK "up a ladder in water", #0
    mov x0, x19
    CKCALL _player_on_climbable
    CHECK "on the ladder", #0
    ldr w9, [x19, #PL_FLAGS]        ; never while flying
    orr w9, w9, #PF_FLY
    str w9, [x19, #PL_FLAGS]
    mov x0, x19
    CKCALL _player_on_climbable
    cmp w0, #0
    cset x0, eq
    CHECK "not while flying", #0
    ; sprint.rs can_start and should_stop: such an item keeps a sprint from starting, and does not end one
    mov x0, x19
    fmov d0, #0.5
    MOV64 x9, 0x4055000000000000    ; 84
    fmov d1, x9
    fmov d2, #0.5
    bl _player_init
    mov w9, #(IN_FWD | IN_SPRINT)
    str w9, [x19, #PL_INPUT]
    mov w20, #(16 + 1)
    bl sprints
    cmp w0, #0
    cset x0, eq
    CHECK "no sprint starts while eating", #0
    mov w20, #4
    bl sprints
    CHECK "one starts with a spear", #0
    mov w20, #(16 + 1)
    bl sprints
    CHECK "a sprint goes on while eating", #0
    SENSE_END
99: CSTR x0, "player climbing"
    bl _t_done
    LEAVE
