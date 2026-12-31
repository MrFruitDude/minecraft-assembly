; Features of the End: chorus plants, gateways, islands, the arrival platform, the exit podium and the obsidian
; spikes. Horizon: chorus_plant.rs, end_gateway.rs, feature.rs, end_podium.rs, end_spike.rs, generator_decoration.rs.
; Interface: src/inc/feature.inc. Status and proof: docs/PARITY-features2.md.
.include "feat2.inc"
.text
.p2align 2

; Lints(x0 JN* list of three, x1 i32[3] out)
Lints:
    stp x29, x30, [sp, #-48]!
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    ldr x19, [x0, #JN_CHILD]
    mov x20, x1
    mov w21, #3
1:  cbz x19, 2f
    mov x0, x19
    bl _jd_i32
    str w0, [x20], #4
    ldr x19, [x19, #JN_NEXT]
    subs w21, w21, #1
    b.ne 1b
    cbnz x19, 2f
    ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret
2:  CSTR x0, "features: expected a list of three numbers"
    bl _rt_panic

; Lbool(x0 JN* or NULL) -> w0 is it true
Lbool:
    cbz x0, 1f
    ldrb w0, [x0, #JN_TYPE]
    cmp w0, #JT_TRUE
    cset w0, eq
1:  ret

; Lnint3(x0 where to write, x1 i32[3], x2 name) -> x0: an int array of three as NBT
Lnint3:
    stp x29, x30, [sp, #-32]!
    str x1, [sp, #16]
    mov w1, #11
    bl _f2_ntag
    ldr x1, [sp, #16]
    mov w9, #3
    rev w9, w9
    str w9, [x0], #4
    ldp w9, w10, [x1]
    ldr w11, [x1, #8]
    rev w9, w9
    rev w10, w10
    rev w11, w11
    stp w9, w10, [x0], #8
    str w11, [x0], #4
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- end_island (feature.rs)
FEATURE "end_island", _end_island_compile, _end_island_place
FN _end_island_compile
    COMPILE 16
    CFGST "minecraft:end_stone", 0
    COMPILED

FN _end_island_place
    PLACE 16
    RBOUND #3
    add w0, w0, #4
    scvtf s8, w0                    ; radius
1:  fneg s0, s8
    fcvtms w27, s0                  ; low
    fcvtps w28, s8                  ; high
    fmov s0, #1.0
    fadd s0, s8, s0
    fmul s9, s0, s0
    mov w25, w27                    ; dx
2:  mov w26, w27                    ; dz
3:  mul w9, w25, w25
    madd w9, w26, w26, w9
    scvtf s0, w9
    fcmp s0, s9
    b.hi 4f
    add w9, w22, w25
    add w10, w24, w26
    ldr w4, [x21]
    SET w9, w23, w10, w4, 3
4:  add w26, w26, #1
    cmp w26, w28
    b.le 3b
    add w25, w25, #1
    cmp w25, w28
    b.le 2b
    RBOUND #2
    scvtf s0, w0
    fmov s1, #0.5
    fadd s0, s0, s1
    fsub s8, s8, s0
    sub w23, w23, #1
    fcmp s8, s1
    b.gt 1b
    RETURN 1

; ---------------------------------------------------------------- end_platform (feature.rs)
FEATURE "end_platform", _end_platform_compile, _end_platform_place
FN _end_platform_compile
    COMPILE 16
    CFGST "minecraft:obsidian", 0
    CFGST "minecraft:air", 4
    COMPILED

FN _end_platform_place
    PLACE
    mov w25, #-2                    ; dz
1:  mov w26, #-2                    ; dx
2:  mov w27, #-1                    ; dy
3:  add w9, w22, w26
    add w10, w23, w27
    add w11, w24, w25
    GET w9, w10, w11
    ldp w9, w10, [x21]
    tst w27, w27
    csel w28, w9, w10, mi
    cmp w0, w28
    b.eq 4f
    add w9, w22, w26
    add w10, w23, w27
    add w11, w24, w25
    SET w9, w10, w11, w28, 3
4:  add w27, w27, #1
    cmp w27, #3
    b.lt 3b
    add w26, w26, #1
    cmp w26, #2
    b.le 2b
    add w25, w25, #1
    cmp w25, #2
    b.le 1b
    RETURN 1

; ---------------------------------------------------------------- end_gateway (end_gateway.rs)
.set EG_AIR, 0
.set EG_BEDROCK, 4
.set EG_GATE, 8
.set EG_HASEXIT, 12
.set EG_EXIT, 16                    ; i32[3]
.set EG_EXACT, 28
FEATURE "end_gateway", _end_gateway_compile, _end_gateway_place
FN _end_gateway_compile
    COMPILE 32
    CFGST "minecraft:air", EG_AIR
    CFGST "minecraft:bedrock", EG_BEDROCK
    CFGST "minecraft:end_gateway", EG_GATE
    mov x0, x20
    CSTR x1, "exact"
    bl _jd_need
    bl Lbool
    str w0, [x21, #EG_EXACT]
    mov x0, x20
    CSTR x1, "exit"
    bl _jd_get
    cbz x0, 1f
    add x1, x21, #EG_EXIT
    bl Lints
    mov w9, #1
    str w9, [x21, #EG_HASEXIT]
1:  COMPILED

FN _end_gateway_place
    PLACE 128
    mov w25, #-1                    ; dz
1:  mov w26, #-2                    ; dy
2:  mov w27, #-1                    ; dx
3:  ldp w9, w10, [x21, #EG_AIR]
    orr w11, w25, w27               ; 0: the middle column
    cbz w26, 4f
    cmp w26, #0
    cneg w12, w26, lt
    cmp w12, #2
    b.eq 31f
    and w11, w25, w27               ; the layers next to the gateway are a cross
    tst w11, #1
    csel w4, w9, w10, ne
    b 5f
31: cmp w11, #0
    csel w4, w10, w9, eq
    b 5f
4:  ldr w10, [x21, #EG_GATE]
    cmp w11, #0
    csel w4, w10, w9, eq
5:  add w9, w22, w27
    add w10, w23, w26
    add w11, w24, w25
    SET w9, w10, w11, w4, 3
    orr w9, w25, w27
    orr w9, w9, w26
    cbnz w9, 6f
    ldr w9, [x21, #EG_HASEXIT]
    cbz w9, 6f
    bl Leg_exit
6:  add w27, w27, #1
    cmp w27, #1
    b.le 3b
    add w26, w26, #1
    cmp w26, #2
    b.le 2b
    add w25, w25, #1
    cmp w25, #1
    b.le 1b
    RETURN 1
; the gateway's block entity (end_gateway_exit_nbt), when the block is there
Leg_exit:
    str x30, [x29, #160]
    GET w22, w23, w24
    ldr w9, [x21, #EG_GATE]
    cmp w0, w9
    b.ne 9f
    mov x0, sp
    mov w1, #8
    CSTR x2, "id"
    bl _f2_ntag
    CSTR x1, "minecraft:end_gateway"
    bl _f2_nstr
    mov w1, #4
    CSTR x2, "Age"
    bl _f2_ntag
    str xzr, [x0], #8
    add x1, x21, #EG_EXIT
    CSTR x2, "exit_portal"
    bl Lnint3
    ldr w9, [x21, #EG_EXACT]
    cbz w9, 1f
    mov w1, #1
    CSTR x2, "ExactTeleport"
    bl _f2_ntag
    mov w9, #1
    strb w9, [x0], #1
1:  strb wzr, [x0], #1
    mov x4, sp
    sub x5, x0, x4
    mov w1, w22
    mov w2, w23
    mov w3, w24
    mov x0, x19
    bl _dc_be
9:  ldr x30, [x29, #160]
    ret

; ---------------------------------------------------------------- end_podium (end_podium.rs)
.set EP_BEDROCK, 0
.set EP_AIR, 4
.set EP_STONE, 8
.set EP_PORTAL, 12
.set EP_TORCH, 16                   ; north, east, south, west
.set EP_ACTIVE, 32
FEATURE "end_podium", _end_podium_compile, _end_podium_place
FN _end_podium_compile
    COMPILE 48
    CFGST "minecraft:bedrock", EP_BEDROCK
    CFGST "minecraft:air", EP_AIR
    CFGST "minecraft:end_stone", EP_STONE
    CFGST "minecraft:end_portal", EP_PORTAL
    mov x0, x20
    CSTR x1, "active"
    bl _jd_get
    bl Lbool
    str w0, [x21, #EP_ACTIVE]
    mov x22, #0
1:  CSTR x0, "minecraft:wall_torch"
    bl _f2_state
    HORIZ w9, x22
    ADR x10, _f2_dirname
    ldr x2, [x10, x9, lsl #3]
    CSTR x1, "facing"
    bl _f2_with
    tbnz w0, #31, 9f
    add x9, x21, x22, lsl #2
    str w0, [x9, #EP_TORCH]
    add x22, x22, #1
    cmp x22, #4
    b.lo 1b
    COMPILED
9:  CSTR x0, "features: wall_torch has no facing"
    bl _rt_panic

; Horizon walks up to 32 blocks above; everything more than 3 above is outside the ball, so this stops there.
FN _end_podium_place
    PLACE 16
    mov w25, #-4                    ; dz
1:  mov w26, #-1                    ; dy
2:  mov w27, #-4                    ; dx
3:  mul w9, w25, w25
    madd w9, w26, w26, w9
    madd w9, w27, w27, w9
    cmp w9, #12                     ; 3.5 * 3.5 = 12.25
    b.gt 8f
    cmp w9, #6                      ; 2.5 * 2.5 = 6.25
    cset w10, le                    ; inner
    ldp w11, w12, [x21, #EP_BEDROCK]
    ldp w13, w14, [x21, #EP_STONE]
    ldr w15, [x21, #EP_ACTIVE]
    tst w26, w26
    b.mi 4f
    b.ne 5f
    mov w28, w11                    ; the rim
    cbz w10, 7f
    mov w28, w12
    cbz w15, 7f
    mov w28, w14
    b 6f
4:  mov w28, w11
    cbnz w10, 7f
    mov w28, w13
    b 6f
5:  mov w28, w12
6:  cbz w15, 7f                     ; an active podium replaces only what differs
    add w9, w22, w27
    add w10, w23, w26
    add w11, w24, w25
    GET w9, w10, w11
    cmp w0, w28
    b.eq 8f
    add w1, w22, w27
    add w2, w23, w26
    add w3, w24, w25
    mov x0, x19
    bl _dc_destroy
7:  add w9, w22, w27
    add w10, w23, w26
    add w11, w24, w25
    SET w9, w10, w11, w28, 3
8:  add w27, w27, #1
    cmp w27, #4
    b.le 3b
    add w26, w26, #1
    cmp w26, #3
    b.le 2b
    add w25, w25, #1
    cmp w25, #4
    b.le 1b
    mov w25, #0
1:  add w9, w23, w25
    ldr w4, [x21, #EP_BEDROCK]
    SET w22, w9, w24, w4, 3
    add w25, w25, #1
    cmp w25, #4
    b.lt 1b
    mov x25, #0
2:  HORIZ w26, x25
    add w27, w23, #2
    STEP x26, w22, w27, w24
    add x9, x21, x25, lsl #2
    ldr w4, [x9, #EP_TORCH]
    mov w5, #3
    mov x0, x19
    bl _dc_set
    add x25, x25, #1
    cmp x25, #4
    b.lo 2b
    RETURN 1

; ---------------------------------------------------------------- end_spike (end_spike.rs)
.set ES_LIST, 0                     ; i32[5] each: center x, center z, radius, height, guarded
.set ES_N, 8
.set ES_INVUL, 12
.set ES_HASBEAM, 16
.set ES_BEAM, 20
.set ES_OBSIDIAN, 32
.set ES_AIR, 36
.set ES_BEDROCK, 40
.set ES_FIRE, 44
.set ES_BARS, 48                    ; iron bars by bits north 1, south 2, west 4, east 8
FEATURE "end_spike", _end_spike_compile, _end_spike_place
.section __TEXT,__cstring,cstring_literals
Lfalse: .asciz "false"
Ltrue: .asciz "true"
.text
FN _end_spike_compile
    COMPILE 112
    CFGST "minecraft:obsidian", ES_OBSIDIAN
    CFGST "minecraft:air", ES_AIR
    CFGST "minecraft:bedrock", ES_BEDROCK
    CFGST "minecraft:fire", ES_FIRE
    mov x22, #0                     ; the sixteen kinds of bars
1:  CSTR x0, "minecraft:iron_bars"
    bl _f2_state
    mov x23, #0
2:  ADR x9, _f2_dirname
    add x9, x9, x23, lsl #3
    ldr x1, [x9, #16]               ; north, south, west, east
    ADR x2, Lfalse
    ADR x3, Ltrue
    lsr w9, w22, w23
    tst w9, #1
    csel x2, x3, x2, ne
    bl _f2_with
    tbnz w0, #31, 9f
    add x23, x23, #1
    cmp x23, #4
    b.lo 2b
    add x9, x21, x22, lsl #2
    str w0, [x9, #ES_BARS]
    add x22, x22, #1
    cmp x22, #16
    b.lo 1b
    mov x0, x20
    CSTR x1, "crystal_invulnerable"
    bl _jd_get
    bl Lbool
    str w0, [x21, #ES_INVUL]
    mov x0, x20
    CSTR x1, "crystal_beam_target"
    bl _jd_get
    cbz x0, 3f
    add x1, x21, #ES_BEAM
    bl Lints
    mov w9, #1
    str w9, [x21, #ES_HASBEAM]
3:  mov x0, x20
    CSTR x1, "spikes"
    bl _jd_need
    ldr x24, [x0, #JN_CHILD]
    ldr w22, [x0, #JN_COUNT]
    cbz w22, 6f
    str w22, [x21, #ES_N]
    add w1, w22, w22, lsl #2
    lsl w1, w1, #2
    mov x0, x19
    bl _fc_alloc
    str x0, [x21, #ES_LIST]
    mov x23, x0
4:  cbz x24, 7f
.macro SPIKEINT key, off
    mov x0, x24
    CSTR x1, "\key"
    bl _jd_get
    cbz x0, 5f
    bl _jd_i32
    str w0, [x23, #\off]
5:
.endm
    SPIKEINT "centerX", 0
    SPIKEINT "centerZ", 4
    SPIKEINT "radius", 8
    SPIKEINT "height", 12
    mov x0, x24
    CSTR x1, "guarded"
    bl _jd_get
    bl Lbool
    str w0, [x23, #16]
    add x23, x23, #20
    ldr x24, [x24, #JN_NEXT]
    b 4b
6:  mov x0, x19
    mov w1, #200
    bl _fc_alloc
    str x0, [x21, #ES_LIST]
    mov w9, #10
    str w9, [x21, #ES_N]
    ldr x1, [x19, #DD_WG]
    ldr x1, [x1, #WG_SEED]
    bl _f2_spikes
7:  COMPILED
9:  CSTR x0, "features: iron_bars lack a side"
    bl _rt_panic

; _f2_spikes(x0 i32[10][5] out, x1 i64 seed): the ten spikes of a world (spikes_for_seed). Also for the dragon
; fight, which needs the same list.
FN _f2_spikes
    ENTER (LR_SIZE + 48)
    mov x19, x0
    mov x0, sp
    bl _lr_seed
    mov x0, sp
    bl _lr_long
    and x1, x0, #65535
    mov x0, sp
    bl _lr_seed
    add x20, sp, #LR_SIZE           ; i32[10] sizes, shuffled
    mov x21, #0
1:  str w21, [x20, x21, lsl #2]
    add x21, x21, #1
    cmp x21, #10
    b.lo 1b
2:  mov x0, sp
    mov w1, w21
    bl _lr_bound
    sub x9, x21, #1
    ldr w10, [x20, x9, lsl #2]
    ldr w11, [x20, w0, uxtw #2]
    str w11, [x20, x9, lsl #2]
    str w10, [x20, w0, uxtw #2]
    sub x21, x21, #1
    cmp x21, #2
    b.hs 2b
    mov x21, #0
3:  F64 d1, 0x400921fb54442d18      ; pi
    fmov d2, #10.0
    fdiv d2, d1, d2
    scvtf d0, w21
    fmul d0, d2, d0
    fsub d0, d0, d1
    fadd d8, d0, d0                 ; angle
    MOV64 x9, 0x4045000000000000    ; 42.0
    fmov d9, x9
    fmov d0, d8
    bl _fj_cos
    fmul d0, d9, d0
    fcvtms w22, d0
    fmov d0, d8
    bl _fj_sin
    fmul d0, d9, d0
    fcvtms w23, d0
    ldr w9, [x20, x21, lsl #2]
    mov w10, #3
    udiv w10, w9, w10
    add w10, w10, #2
    add w11, w9, w9, lsl #1
    add w11, w11, #76
    sub w9, w9, #1
    cmp w9, #2
    cset w9, lo
    stp w22, w23, [x19]
    stp w10, w11, [x19, #8]
    str w9, [x19, #16]
    add x19, x19, #20
    add x21, x21, #1
    cmp x21, #10
    b.lo 3b
    LEAVE

.set EL_X, 176                      ; the spike, behind the text of the crystal's NBT
.set EL_Z, 180
.set EL_R, 184
.set EL_H, 188
.set EL_GUARD, 192
.set EL_LEFT, 196
.set EL_NEXT, 200
FN _end_spike_place
    PLACE 208
    ldr x9, [x21, #ES_LIST]
    ldr w10, [x21, #ES_N]
    str x9, [sp, #EL_NEXT]
    str w10, [sp, #EL_LEFT]
1:  ldr x9, [sp, #EL_NEXT]
    ldp w10, w11, [x9]
    ldp w12, w13, [x9, #8]
    ldr w14, [x9, #16]
    add x9, x9, #20
    str x9, [sp, #EL_NEXT]
    stp w10, w11, [sp, #EL_X]
    stp w12, w13, [sp, #EL_R]
    str w14, [sp, #EL_GUARD]
    asr w10, w10, #4
    cmp w10, w22, asr #4
    b.ne 2f
    asr w11, w11, #4
    cmp w11, w24, asr #4
    b.ne 2f
    bl Les_one
2:  ldr w9, [sp, #EL_LEFT]
    subs w9, w9, #1
    str w9, [sp, #EL_LEFT]
    b.ne 1b
    RETURN 1

Les_one:
    str x30, [x29, #160]
    ldr w9, [sp, #EL_R]
    neg w25, w9                     ; dz
1:  ldr w26, [x19, #DW_MINY]        ; y
2:  ldr w9, [sp, #EL_R]
    neg w27, w9                     ; dx
3:  ldp w9, w10, [sp, #EL_R]
    mul w9, w9, w9
    add w9, w9, #1
    mul w11, w25, w25
    madd w11, w27, w27, w11
    ldp w4, w5, [x21, #ES_OBSIDIAN]
    cmp w11, w9
    ccmp w26, w10, #0, le           ; inside the circle and below the top; nv = 00 otherwise: not less
    b.lt 4f
    mov w4, w5
    cmp w26, #65
    b.le 5f
4:  ldp w9, w10, [sp, #EL_X]
    add w9, w9, w27
    add w10, w10, w25
    SET w9, w26, w10, w4, 3
5:  ldr w9, [sp, #EL_R]
    add w27, w27, #1
    cmp w27, w9
    b.le 3b
    ldr w9, [sp, #EL_H]
    add w9, w9, #10
    add w26, w26, #1
    cmp w26, w9
    b.le 2b
    ldr w9, [sp, #EL_R]
    add w25, w25, #1
    cmp w25, w9
    b.le 1b
    ldr w9, [sp, #EL_GUARD]
    cbz w9, 7f
    mov w25, #-2                    ; the cage: dx
1:  mov w26, #-2                    ; dz
2:  mov w27, #0                     ; dy
3:  cmp w27, #3
    cset w9, eq                     ; top
    cmp w25, #0
    cneg w10, w25, lt
    cmp w10, #2
    cset w10, eq
    orr w10, w10, w9                ; x edge
    cmp w26, #0
    cneg w11, w26, lt
    cmp w11, #2
    cset w11, eq
    orr w11, w11, w9                ; z edge
    orr w9, w10, w11
    cbz w9, 6f
    cmn w26, #2
    csel w12, wzr, w10, eq          ; north
    cmp w26, #2
    csel w13, wzr, w10, eq          ; south
    orr w12, w12, w13, lsl #1
    cmn w25, #2
    csel w13, wzr, w11, eq          ; west
    orr w12, w12, w13, lsl #2
    cmp w25, #2
    csel w13, wzr, w11, eq          ; east
    orr w12, w12, w13, lsl #3
    add x9, x21, w12, uxtw #2
    ldr w4, [x9, #ES_BARS]
    ldp w9, w10, [sp, #EL_X]
    ldr w11, [sp, #EL_H]
    add w9, w9, w25
    add w10, w10, w26
    add w11, w11, w27
    SET w9, w11, w10, w4, 3
6:  add w27, w27, #1
    cmp w27, #3
    b.le 3b
    add w26, w26, #1
    cmp w26, #2
    b.le 2b
    add w25, w25, #1
    cmp w25, #2
    b.le 1b
7:  RFLOAT
    F32 s1, 0x43b40000              ; 360
    fmul s8, s0, s1
    bl Les_crystal
    ldp w25, w26, [sp, #EL_X]
    ldr w27, [sp, #EL_H]
    ldr w4, [x21, #ES_BEDROCK]
    SET w25, w27, w26, w4, 3
    add w27, w27, #1
    ldr w4, [x21, #ES_FIRE]
    SET w25, w27, w26, w4, 3
    ldr x30, [x29, #160]
    ret
; the crystal as an entity (end_crystal_nbt), s8 = yaw
Les_crystal:
    str x30, [x29, #168]
    mov x0, sp
    mov w1, #8
    CSTR x2, "id"
    bl _f2_ntag
    CSTR x1, "minecraft:end_crystal"
    bl _f2_nstr
    mov w1, #9
    CSTR x2, "Pos"
    bl _f2_ntag
    mov w9, #6                      ; doubles
    strb w9, [x0], #1
    mov w9, #3
    rev w9, w9
    str w9, [x0], #4
    ldp w9, w10, [sp, #EL_X]
    ldr w11, [sp, #EL_H]
    add w11, w11, #1
    fmov d3, #0.5
    scvtf d0, w9
    scvtf d1, w11
    scvtf d2, w10
    fadd d0, d0, d3
    fadd d2, d2, d3
    fmov x9, d0
    fmov x10, d1
    fmov x11, d2
    rev x9, x9
    rev x10, x10
    rev x11, x11
    stp x9, x10, [x0], #16
    str x11, [x0], #8
    mov w1, #9
    CSTR x2, "Rotation"
    bl _f2_ntag
    mov w9, #5                      ; floats
    strb w9, [x0], #1
    mov w9, #2
    rev w9, w9
    str w9, [x0], #4
    fmov w9, s8
    rev w9, w9
    stp w9, wzr, [x0], #8
    mov w1, #1
    CSTR x2, "Invulnerable"
    bl _f2_ntag
    ldr w9, [x21, #ES_INVUL]
    strb w9, [x0], #1
    mov w1, #1
    CSTR x2, "ShowBottom"
    bl _f2_ntag
    mov w9, #1
    strb w9, [x0], #1
    ldr w9, [x21, #ES_HASBEAM]
    cbz w9, 1f
    add x1, x21, #ES_BEAM
    CSTR x2, "beam_target"
    bl Lnint3
1:  strb wzr, [x0], #1
    mov x4, sp
    sub x5, x0, x4
    ldp w1, w3, [sp, #EL_X]
    ldr w2, [sp, #EL_H]
    add w2, w2, #1
    mov x0, x19
    bl _dc_ent
    ldr x30, [x29, #168]
    ret

; ---------------------------------------------------------------- chorus_plant (chorus_plant.rs)
.set CH_SUPPORT, 0
.set CH_LINK, 8                     ; BS* chorus plants
.set CH_LINK2, 16                   ; .. and flowers
.set CH_FLOWER, 24
.set CH_PLANT, 32                   ; u32[64] by bits down, up, north, east, south, west
FEATURE "chorus_plant", _chorus_compile, _chorus_place
.section __TEXT,__const
Lch_dirs: .byte 0, 1, 2, 5, 3, 4
.text
FN _chorus_compile
    COMPILE (32 + 256)
    CFGSET "#minecraft:supports_chorus_plant", CH_SUPPORT
    CFGSET "minecraft:chorus_plant", CH_LINK
    CFGSET "minecraft:chorus_flower", CH_LINK2
    CSTR x0, "minecraft:chorus_flower"
    bl _f2_state
    CSTR x1, "age"
    CSTR x2, "5"
    bl _f2_with
    tbnz w0, #31, 9f
    str w0, [x21, #CH_FLOWER]
    mov x22, #0
1:  CSTR x0, "minecraft:chorus_plant"
    bl _f2_state
    mov x23, #0
2:  ADR x9, Lch_dirs
    ldrb w9, [x9, x23]
    ADR x10, _f2_dirname
    ldr x1, [x10, x9, lsl #3]
    ADR x2, Lfalse
    ADR x3, Ltrue
    lsr w9, w22, w23
    tst w9, #1
    csel x2, x3, x2, ne
    bl _f2_with
    tbnz w0, #31, 9f
    add x23, x23, #1
    cmp x23, #6
    b.lo 2b
    add x9, x21, x22, lsl #2
    str w0, [x9, #CH_PLANT]
    add x22, x22, #1
    cmp x22, #64
    b.lo 1b
    COMPILED
9:  CSTR x0, "features: chorus states are missing"
    bl _rt_panic

FN _chorus_place
    PLACE
    GET w22, w23, w24
    SFLAGS 9, 0, x19
    tbz w9, #0, 9f                  ; SFL_AIR
    sub w2, w23, #1
    GET w22, w2, w24
    ldr x9, [x21, #CH_SUPPORT]
    BSHAS x9, 0, 10, 11
    b.eq 9f
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl Lch_connect
    mov w25, w22
    mov w26, w23
    mov w27, w24
    mov w23, #0
    bl Lch_grow
    RETURN 1
9:  RETURN 0

; connect: the plant at w1, w2, w3 with the sides its neighbours ask for
Lch_connect:
    stp x29, x30, [sp, #-48]!
    stp w1, w2, [sp, #16]
    stp w3, wzr, [sp, #24]          ; z, bits
    str xzr, [sp, #32]
1:  ldr x10, [sp, #32]
    ADR x9, Lch_dirs
    ldrb w10, [x9, x10]
    ldp w11, w12, [sp, #16]
    ldr w13, [sp, #24]
    GETDIR x10, w11, w12, w13
    ldr x9, [x21, #CH_LINK]
    BSHAS x9, 0, 10, 11
    b.ne 2f
    ldr x9, [x21, #CH_LINK2]
    BSHAS x9, 0, 10, 11
    b.ne 2f
    ldr x9, [sp, #32]
    cbnz x9, 3f
    ldr x9, [x21, #CH_SUPPORT]
    BSHAS x9, 0, 10, 11
    b.eq 3f
2:  ldr w9, [sp, #32]
    mov w10, #1
    lsl w10, w10, w9
    ldr w9, [sp, #28]
    orr w9, w9, w10
    str w9, [sp, #28]
3:  ldr x9, [sp, #32]
    add x9, x9, #1
    str x9, [sp, #32]
    cmp x9, #6
    b.lo 1b
    ldp w1, w2, [sp, #16]
    ldp w3, w9, [sp, #24]
    add x9, x21, w9, uxtw #2
    ldr w4, [x9, #CH_PLANT]
    mov w5, #2
    mov x0, x19
    bl _dc_set
    ldp x29, x30, [sp], #48
    ret

; neighbors_empty: w0 = is there air on the four sides of w1, w2, w3, side w4 (or -1) not asked
Lch_sides:
    stp x29, x30, [sp, #-48]!
    stp w1, w2, [sp, #16]
    stp w3, w4, [sp, #24]
    str xzr, [sp, #32]
1:  ldr x10, [sp, #32]
    ldr w9, [sp, #28]
    cmp w9, w10
    b.eq 2f
    HORIZ w10, x10
    ldp w11, w12, [sp, #16]
    ldr w13, [sp, #24]
    GETDIR x10, w11, w12, w13
    SFLAGS 9, 0, x19
    and w0, w9, #SFL_AIR
    cbz w0, 3f
2:  ldr x10, [sp, #32]
    add x10, x10, #1
    str x10, [sp, #32]
    cmp x10, #4
    b.lo 1b
    mov w0, #1
3:  ldp x29, x30, [sp], #48
    ret

; grow: from w25, w26, w27, depth w23; w22 and w24 are the root's x and z
.set GL_STEP, 0
.set GL_TRIES, 4
.set GL_SIDE, 8
.set GL_DONE, 12
.set GL_X, 16
.set GL_Z, 20
Lch_grow:
    ENTER 32
    stp w25, w27, [sp, #GL_X]
    str wzr, [sp, #GL_DONE]
    RBOUND #4
    cmp w23, #0
    cinc w0, w0, eq
    add w28, w0, #1                 ; height
    mov w9, #1
1:  str w9, [sp, #GL_STEP]
    mov w1, w25
    add w2, w26, w9
    mov w3, w27
    mov w4, #-1
    bl Lch_sides
    cbz w0, 9f
    ldr w9, [sp, #GL_STEP]
    mov w1, w25
    add w2, w26, w9
    mov w3, w27
    bl Lch_connect
    ldr w9, [sp, #GL_STEP]
    mov w1, w25
    add w2, w26, w9
    sub w2, w2, #1
    mov w3, w27
    bl Lch_connect
    ldr w9, [sp, #GL_STEP]
    add w9, w9, #1
    cmp w9, w28
    b.le 1b
    add w26, w26, w28               ; the top
    cmp w23, #4
    b.hs 6f
    RBOUND #4
    cmp w23, #0
    cinc w0, w0, eq
    cbz w0, 6f
    str w0, [sp, #GL_TRIES]
2:  RBOUND #4
    str w0, [sp, #GL_SIDE]
    mov w10, w0
    HORIZ w10, x10
    ldp w11, w12, [sp, #GL_X]
    STEP x10, w11, w26, w12
    mov w25, w1                     ; the branch
    mov w27, w3
    subs w9, w25, w22
    cneg w9, w9, lt
    cmp w9, #8
    b.hs 5f
    subs w9, w27, w24
    cneg w9, w9, lt
    cmp w9, #8
    b.hs 5f
    GET w25, w26, w27
    SFLAGS 9, 0, x19
    tbz w9, #0, 5f
    sub w2, w26, #1
    GET w25, w2, w27
    SFLAGS 9, 0, x19
    tbz w9, #0, 5f
    ldr w4, [sp, #GL_SIDE]
    eor w4, w4, #2                  ; the opposite side
    mov w1, w25
    mov w2, w26
    mov w3, w27
    bl Lch_sides
    cbz w0, 5f
    mov w9, #1
    str w9, [sp, #GL_DONE]
    mov w1, w25
    mov w2, w26
    mov w3, w27
    bl Lch_connect
    ldp w1, w3, [sp, #GL_X]
    mov w2, w26
    bl Lch_connect
    add w23, w23, #1
    bl Lch_grow
    sub w23, w23, #1
5:  ldr w9, [sp, #GL_TRIES]
    subs w9, w9, #1
    str w9, [sp, #GL_TRIES]
    b.ne 2b
6:  ldr w9, [sp, #GL_DONE]
    cbnz w9, 9f
    ldp w9, w10, [sp, #GL_X]
    ldr w4, [x21, #CH_FLOWER]
    SET w9, w26, w10, w4, 2
9:  LEAVE
