; Bouncing on slime, beds and shelf mushrooms, sliding down honey, Weaving, Soul Speed's and Swift Sneak's part in moving, and the
; attributes a server can set, in player.s, every tick bit for bit against test/fixtures/bounce.bin, which test/climb_oracle.rs works
; out with Horizon's own movement_restitution.rs, movement_support.rs, living_motion.rs, living_air.rs and living_fluid.rs. As
; t_player_fx.s. The numbers of the bouncing blocks come from the pack's row mcasm/bounce: without it this test is skipped.
;   TN=player_bounce tools/t.sh player entity ../test/stub_flow ../test/stub_piston world blocks pack rng nbt jmath
.include "test.inc"
.include "contract.inc"
.include "parity.inc"

.set NKINDS, 32
.set AIR_KIND, 99                   ; climb_oracle.rs AIR
.set T_POSE, 140                    ; PL_POSE
.set T_TICKS, 142                   ; PL_GLIDETICKS
.set T_SWIM_BIT, 26                 ; PF_SWIM

.section __DATA,__const
.p2align 3
Lkinds:                             ; the kinds of climb_oracle.rs
    .quad K0, K1, K2, K3, K4, K5, K6, K7, K8, K9, K10, K11, K12
    .quad K13, K14, K15, K16, K17, K18, K19, K20, K21, K22, K23, K24, K25, K26, K27, K28, K29, K30, K31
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
K13: .asciz "minecraft:water[level=1]"
K14: .asciz "minecraft:water[level=2]"
K15: .asciz "minecraft:water[level=3]"
K16: .asciz "minecraft:water[level=4]"
K17: .asciz "minecraft:water[level=5]"
K18: .asciz "minecraft:water[level=6]"
K19: .asciz "minecraft:water[level=7]"
K20: .asciz "minecraft:water[level=8]"
K21: .asciz "minecraft:lava"
K22: .asciz "minecraft:lava[level=2]"
K23: .asciz "minecraft:bubble_column[drag=false]"
K24: .asciz "minecraft:bubble_column[drag=true]"
K25: .asciz "minecraft:soul_sand"
K26: .asciz "minecraft:honey_block"
K27: .asciz "minecraft:ice"
K28: .asciz "minecraft:slime_block"
K29: .asciz "minecraft:red_bed[facing=north,occupied=false,part=foot]"
K30: .asciz "minecraft:shelf_mushroom[age=1,facing=south]"
K31: .asciz "minecraft:soul_soil"
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,now,8,3         ; the tick of the fixture
.zerofill __DATA,__bss,table,8,3       ; its attributes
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

; effects(x0 PL): _player_fx_fn, from the tick's bits (climb_oracle.rs Fx::bits)
effects:
    ADR x9, now
    ldr x9, [x9]
    ldr d0, [x9, #80]
    ldr w10, [x9, #16]
    ADR x11, _player_fx
    ldr w13, [x9, #20]              ; the row of the table: _player_attr, then MV_ADD
    lsr w13, w13, #8
    mov w14, #88
    ADR x12, table
    ldr x12, [x12]
    umaddl x12, w13, w14, x12
    ldr d1, [x12, #80]
    stp d0, d1, [x11]
    ADR x13, _player_attr
    ldp q2, q3, [x12]
    stp q2, q3, [x13]
    ldp q2, q3, [x12, #32]
    stp q2, q3, [x13, #32]
    ldr q2, [x12, #64]
    str q2, [x13, #64]
    and w12, w10, #0xff
    sub w12, w12, #1
    ubfx w13, w10, #8, #8
    sub w13, w13, #1
    stp w12, w13, [x11, #16]
    ubfx w12, w10, #16, #2          ; Slow Falling, Dolphin's Grace
    ubfx w13, w10, #20, #1          ; fast lava
    orr w12, w12, w13, lsl #2
    ubfx w13, w10, #22, #1          ; Weaving
    orr w12, w12, w13, lsl #3
    ubfx w13, w10, #18, #2          ; Depth Strider: a third per level, 1 at most
    scvtf s0, w13
    MOV32 w14, 0x3eaaaaab
    fmov s1, w14
    fmul s0, s0, s1
    fmov s1, #1.0
    fminnm s0, s0, s1
    str w12, [x11, #24]
    str s0, [x11, #28]
    ret
; flow(w0 x, w1 y, w2 z, x3 double out[3]): _player_flow_fn, as glide.s's
flow:
    mov x4, x3
    mov w3, w2
    mov w2, w1
    mov w1, w0
    ADR x0, _lvl_main
    b _ent_flow

; state(x19 PL) -> w10 as in bounce.bin: 1 ground, 2 sprints, 4 swims, pose << 8. Without 8 and 32, in water or lava: PF_INWATER is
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
    mov w19, #-5
3:  mov w20, #-6
4:  mov w0, w19
    mov w1, w20
    bl _chunk_new
    mov w9, #CS_GENERATED
    str w9, [x0, #CH_STATE]
    bl _world_insert
    add w20, w20, #1
    cmp w20, #8
    b.le 4b
    add w19, w19, #1
    cmp w19, #5
    b.le 3b
    mov w19, #-80
5:  mov w20, #-96
6:  mov w0, w19
    mov w1, #63
    mov w2, w20
    ADR x9, states
    ldr w3, [x9]
    bl _world_set_block
    add w20, w20, #1
    cmp w20, #144
    b.ne 6b
    add w19, w19, #1
    cmp w19, #96
    b.ne 5b

    CSTR x0, "mcasm/bounce"
    mov x1, #0
    bl _json_file
    cbnz x0, 51f
    CSTR x0, "SKIP the pack has no mcasm/bounce\n"
    bl _printf
    b 99f
51:
    bl _ent_init
    cmp w0, #1
    cset x0, eq
    CHECK "entity tables", #0
    ADR x9, effects
    ADR x10, _player_fx_fn
    str x9, [x10]
    ADR x9, flow
    ADR x10, _player_flow_fn
    str x9, [x10]

    CSTR x0, "test/fixtures/bounce.bin"
    add x1, sp, #16
    bl _rt_read_file
    cbnz x0, 7f
    CSTR x0, "SKIP bounce.bin\n"
    bl _printf
    b 99f
7:  ldr w28, [x0]                   ; cases
    ldr w9, [x0, #4]
    add x27, x0, #8
    ADR x10, table
    str x27, [x10]
    mov w10, #88
    umaddl x27, w9, w10, x27
    mov w26, #0
    mov w25, #0                     ; ticks
10: cmp w26, w28
    b.eq 90f
    ADR x19, pl
    ldp d0, d1, [x27]
    ldr d2, [x27, #16]
    mov x0, x19
    CKCALL _player_init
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
    ADR x9, now
    str x24, [x9]
    ldr w9, [x24]
    str w9, [x19, #PL_INPUT]
    fmov s0, #20.0                  ; falls do not matter here
    str s0, [x19, #PL_HEALTH]
    ldr w9, [x24, #8]
    str w9, [x19, #PL_PITCH]
    ldr w9, [x24, #12]
    str w9, [x19, #PL_YAW]
    mov x0, x19
    CKCALL _player_tick
    ldp x9, x10, [x24, #24]
    ldr x11, [x24, #40]
    ldp x12, x13, [x19, #PL_POS]
    ldr x14, [x19, #PL_POS+16]
    cmp x9, x12
    ccmp x10, x13, #0, eq
    ccmp x11, x14, #0, eq
    ldp x9, x10, [x24, #48]
    ldr x11, [x24, #64]
    ldp x12, x13, [x19, #PL_VEL]
    ldr x14, [x19, #PL_VEL+16]
    ccmp x9, x12, #0, eq
    ccmp x10, x13, #0, eq
    ccmp x11, x14, #0, eq
    cset w20, eq
    ldr w9, [x24, #4]
    mov w10, #(8 | 32)
    bic w9, w9, w10
    bl state
    cmp w9, w10
    csel w20, w20, wzr, eq
    ldrb w9, [x24, #20]             ; honey, soul block, landed
    ldrb w10, [x19, #141]           ; PL_GLIDEBITS
    mov w11, #(4 | 16 | 32)
    and w10, w10, w11
    cmp w9, w10
    csel w20, w20, wzr, eq
    ldr d0, [x24, #72]              ; the fall is an f32 here and an f64 there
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
    ldp d0, d1, [x24, #24]
    ldr d2, [x24, #40]
    ldp d3, d4, [x19, #PL_POS]
    ldr d5, [x19, #PL_POS+16]
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    CSTR x0, "  want %.17g %.17g %.17g\n  have %.17g %.17g %.17g\n"
    bl _printf
    ldp d0, d1, [x24, #56]
    ldp d2, d3, [x19, #PL_VEL+8]
    ldr s4, [x19, #PL_FALL]
    fcvt d4, s4
    ldr d5, [x24, #72]
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d5, d4, [sp, #32]
    CSTR x0, "  speed y z want %.17g %.17g have %.17g %.17g, fall %.9g %.9g\n"
    bl _printf
    ldr w9, [x24, #4]
    bl state
    ldrb w11, [x24, #20]
    orr w9, w9, w11, lsl #16
    ldrb w11, [x19, #141]
    orr w10, w10, w11, lsl #16
    ldr w11, [x24]
    stp x9, x10, [sp]
    str x11, [sp, #16]
    CSTR x0, "  state want %#llx have %#llx, keys %#llx\n"
    bl _printf
    add sp, sp, #64
    mov x0, #0
    CHECK "case * 1000 + tick", x21
21: add x24, x24, #88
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
    CSTR x0, "  bounce.bin               %d ticks in %d cases\n"
    bl _printf
99: CSTR x0, "player bounce"
    bl _t_done
    LEAVE
