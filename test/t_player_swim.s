; Swimming, crawling, crouching and sprinting in player.s, every tick bit for bit against test/fixtures/swim.bin, which
; test/climb_oracle.rs works out with Horizon's own living_fluid.rs, entity_fluid.rs, swimming.rs and sprint.rs.
;   TN=player_swim tools/t.sh player ../test/stub_piston world blocks pack jmath
.include "test.inc"
.include "contract.inc"
.include "parity.inc"
.include "test/sense.inc"

.set NKINDS, 13
.set AIR_KIND, 99                   ; climb_oracle.rs AIR
.set T_POSE, 140                    ; PL_POSE
.set T_SWIM_BIT, 26                 ; PF_SWIM

.section __DATA,__const
.p2align 3
Lkinds:                             ; the kinds of climb_oracle.rs
    .quad K0, K1, K2, K3, K4, K5, K6, K7, K8, K9, K10, K11, K12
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
K12: .asciz "minecraft:water"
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
    mov w22, w2
1:  cbz w20, 9f
    ldp w0, w1, [x19]
    ldp w2, w3, [x19, #8]
    add x19, x19, #16
    cmp w3, #AIR_KIND
    csel w21, w22, wzr, ne
    ADR x9, states
    csel w3, w3, wzr, ne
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
    ADR x9, use_kind
    ldr w9, [x9]
    ubfx w9, w9, #5, #1             ; + 32: too hungry or blind
    orr w0, w0, w9, lsl #2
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

; state(x19 PL) -> w10 as in swim.bin: 1 ground, 2 sprints, 4 swims, pose << 8. Without 8, in water: PF_INWATER is
; asked again after the move, for the picture and the sounds. Keeps w9. Clobbers w11.
state:
    ldr w11, [x19, #PL_FLAGS]
    and w10, w11, #1                ; PF_GROUND
    ubfx w12, w11, #2, #1           ; PF_SPRINT
    orr w10, w10, w12, lsl #1
    ubfx w12, w11, #T_SWIM_BIT, #1
    orr w10, w10, w12, lsl #2
    ldrb w12, [x19, #T_POSE]
    orr w10, w10, w12, lsl #8
    ret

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
    cmp w20, #3
    b.le 4b
    add w19, w19, #1
    cmp w19, #3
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
    cmp w20, #64
    b.ne 6b
    add w19, w19, #1
    cmp w19, #64
    b.ne 5b

    ; the box of each pose: Pose::dimensions
    ADR x19, pl
    mov w9, #PF_SNEAK
    str w9, [x19, #PL_FLAGS]
    mov x0, x19
    bl _player_height
    fmov w9, s0
    fmov w10, s1
    MOV32 w11, 0x3fc00000           ; 1.5
    MOV32 w12, 0x3fa28f5c           ; 1.27
    cmp w9, w11
    ccmp w10, w12, #0, eq
    cset x0, eq
    CHECK "crouching is 1.5 high", #0
    MOV32 w9, (1 << 25)
    str w9, [x19, #PL_FLAGS]
    mov x0, x19
    bl _player_height
    fmov w9, s0
    fmov w10, s1
    MOV32 w11, 0x3f19999a           ; 0.6
    MOV32 w12, 0x3ecccccd           ; 0.4
    cmp w9, w11
    ccmp w10, w12, #0, eq
    cset x0, eq
    CHECK "swimming is 0.6 high", #0

    CSTR x0, "test/fixtures/swim.bin"
    add x1, sp, #16
    bl _rt_read_file
    cbnz x0, 7f
    CSTR x0, "SKIP swim.bin\n"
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
    ldr w9, [x24, #8]
    str w9, [x19, #PL_PITCH]
    SENSE_BEFORE
    mov x0, x19
    CKCALL _player_tick
    SENSE_AFTER
    ldp x9, x10, [x24, #16]
    ldr x11, [x24, #32]
    ldp x12, x13, [x19, #PL_POS]
    ldr x14, [x19, #PL_POS+16]
    cmp x9, x12
    ccmp x10, x13, #0, eq
    ccmp x11, x14, #0, eq
    ldp x9, x10, [x24, #40]
    ldr x11, [x24, #56]
    ldp x12, x13, [x19, #PL_VEL]
    ldr x14, [x19, #PL_VEL+16]
    ccmp x9, x12, #0, eq
    ccmp x10, x13, #0, eq
    ccmp x11, x14, #0, eq
    cset w20, eq
    ldr w9, [x24, #4]
    and w9, w9, #~8
    bl state
    cmp w9, w10
    csel w20, w20, wzr, eq
    ldr d0, [x24, #64]              ; the fall is an f32 here and an f64 there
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
    ldp d0, d1, [x24, #16]
    ldr d2, [x24, #32]
    ldp d3, d4, [x19, #PL_POS]
    ldr d5, [x19, #PL_POS+16]
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    CSTR x0, "  want %.17g %.17g %.17g\n  have %.17g %.17g %.17g\n"
    bl _printf
    ldp d0, d1, [x24, #48]
    ldp d2, d3, [x19, #PL_VEL+8]
    ldr s4, [x19, #PL_FALL]
    fcvt d4, s4
    ldr d5, [x24, #64]
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d5, d4, [sp, #32]
    CSTR x0, "  speed y z want %.17g %.17g have %.17g %.17g, fall %.9g %.9g\n"
    bl _printf
    ldr w9, [x24, #4]
    bl state
    ldr w11, [x24]
    stp x9, x10, [sp]
    str x11, [sp, #16]
    CSTR x0, "  state want %#llx have %#llx, keys %#llx\n"
    bl _printf
    add sp, sp, #64
    mov x0, #0
    CHECK "case * 1000 + tick", x21
21: add x24, x24, #72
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
    CSTR x0, "  swim.bin               %d ticks in %d cases\n"
    bl _printf
    ; sprint.rs is_sprinting_possible: hunger and blindness keep a sprint from starting and end one
    ADR x19, pl
    mov x0, x19
    fmov d0, #0.5
    MOV64 x9, 0x4055000000000000    ; 84
    fmov d1, x9
    fmov d2, #0.5
    bl _player_init
    mov w9, #(IN_FWD | IN_SPRINT)
    str w9, [x19, #PL_INPUT]
    mov w20, #32
    bl sprints
    cmp w0, #0
    cset x0, eq
    CHECK "no sprint starts hungry", #0
    mov w20, #0
    bl sprints
    CHECK "it starts when fed", #0
    mov w20, #32
    bl sprints
    cmp w0, #0
    cset x0, eq
    CHECK "hunger ends a sprint", #0
    SENSE_END
99: CSTR x0, "player swimming"
    bl _t_done
    LEAVE
