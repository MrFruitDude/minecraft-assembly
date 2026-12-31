; Rain and snow: the columns around the camera, splashes, the sound of the rain, and what falls on the ground (ice, snow
; layers, cauldrons). Ported from hr/weather.rs, hw/level/weather.rs, horizon-client game/interface/frame_geometry.rs
; (weather_geometry) and render_tick.rs (tickWeatherEffects). docs/PARITY-weather.md. Main thread.
; The cycle of rain and thunder is gamecmd.s's, the dark sky is sky.s's, lightning is lightning.s's.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "worldgen.inc"
.include "feature.inc"
.include "featpriv.inc"
.include "blk.inc"

.set WXDIM, 32                      ; columns along a side of the tables
.set MAXCOLS, 31*31                 ; radius 15
; WC: what is known about a column
.set WC_X, 0
.set WC_Z, 4
.set WC_VALID, 8                    ; u32 1: the numbers from WC_SPEED on are of this column
.set WC_STAMP, 12                   ; u32 tick of WC_TOP and WC_LIGHT
.set WC_CY, 16                      ; i32 the camera's block row they and WC_KIND are for
.set WC_TOP, 20                     ; i32 first block that nothing stops
.set WC_LIGHT, 24                   ; u32 sky << 4 | block
.set WC_KIND, 28                    ; u32 0 nothing falls, 1 rain, 2 snow
.set WC_KSTAMP, 32                  ; u32 when that was looked up, in steps of 128 ticks
.set WC_SPEED, 36                   ; f32 rain: speed 3..4, ticks it is ahead
.set WC_AHEAD, 40
.set WC_DU, 44                      ; f32 snow: drift along u and v
.set WC_DV, 48
.set WC_U, 56                       ; f64 where it starts
.set WC_V, 64
.set WC_SIZE, 72
; WQ: a column to draw, 48 bytes. Its corners from the camera: (x0, y1, z0) u0 v0, (x1, y1, z1) u0 + 1 v0, (x1, y0, z1), (x0, y0, z0) v1
.set WQ_X0, 0                       ; f32 x0 z0 x1 z1
.set WQ_Y0, 16                      ; f32 y0 y1 u0 v0
.set WQ_V1, 32
.set WQ_COLOR, 36                   ; RGBA8
.set WQ_LIGHT, 40                   ; sky | block << 8, 0..240
.set WQ_KIND, 44                    ; 0 rain, 1 snow
.set PM_SEALEVEL, 284               ; as in play.s
.set WQ_SIZE, 48

.zerofill __DATA,__bss,cols,WXDIM*WXDIM*WC_SIZE,3
.zerofill __DATA,__bss,sizes,WXDIM*WXDIM*8,3            ; f32[2]: half a column's width along x and z
.zerofill __DATA,__bss,quads,MAXCOLS*WQ_SIZE,4          ; rain, then snow
.zerofill __DATA,__bss,snows,MAXCOLS*WQ_SIZE,4
.zerofill __DATA,__bss,noises,TN_SIZE,3
.zerofill __DATA,__bss,wdd,DD_SIZE,3                    ; as much of a DD and a DW as _dc_warmb reads
.zerofill __DATA,__bss,wdw,DW_SIZE,3
.zerofill __DATA,__bss,ready,4,2
.zerofill __DATA,__bss,now,4,2                          ; ticks of _wx_tick
.zerofill __DATA,__bss,level_was,8,2                    ; f32 rain level a tick ago, now
.zerofill __DATA,__bss,ids,32,2
.set ID_RAIN, 0                     ; particle types T_*
.set ID_SMOKE, 4
.set ID_MAGMA, 8                    ; blocks
.set ID_CAMP, 12
.set ID_SOULCAMP, 16
.set ID_SNOW, 20
.set ID_WATER, 24
.set ID_SNOWSTATE, 28               ; state: one layer
.comm _lvl_chunk_fn,8,3             ; level.s: fn(LVL*, chunk*, w2 random ticks) for every chunk that ticks

.macro F32 r, bits
    MOV32 w16, \bits
    fmov \r, w16
.endm
.set F_0001, 0x3a83126f
.set F_001, 0x3c23d70a
.set F_0225, 0x3e666666
.set F_08, 0x3f4ccccd
.set F_02, 0x3e4ccccd

; ================================================================ setting up

; _wx_reload(): the pictures of rain and snow, for a new resource pack too. Main thread, between two frames, after _gfx_init and
; _pt_init. The first call sets up everything else.
FN _wx_reload
    ENTER 16
    ADR x9, ready
    ldr w10, [x9]
    cbnz w10, 1f
    mov w10, #1
    str w10, [x9]
    bl setup
1:  mov w19, #0
2:  CSTR x0, "assets/minecraft/textures/environment/rain.png"
    CSTR x9, "assets/minecraft/textures/environment/snow.png"
    cmp w19, #0
    csel x0, x0, x9, eq
    mov x1, sp
    bl _assets_read
    cbz x0, 5f                      ; without its picture nothing is seen of it
    mov x20, x0
    ldr x1, [sp]
    mov x2, sp
    add x3, sp, #4
    bl _png_decode
    mov x21, x0
    mov x0, x20
    bl _free
    cbz x21, 5f
    mov w0, w19
    mov x1, x21
    ldp w2, w3, [sp]
    bl _gfx_set_weather
    mov x0, x21
    bl _free
5:  add w19, w19, #1
    cmp w19, #2
    b.ne 2b
    LEAVE

setup:
    ENTER GR_SIZE
    ; WeatherEffectRenderer: half the width of a column, across the line to the camera
    ADR x9, sizes
    mov w10, #0
1:  and w11, w10, #WXDIM-1
    lsr w12, w10, #5
    sub w11, w11, #16
    sub w12, w12, #16
    scvtf s0, w11
    scvtf s1, w12
    fmul s2, s0, s0
    fmul s3, s1, s1
    fadd s2, s2, s3
    fcvt d2, s2
    fsqrt d2, d2
    fcvt s2, d2
    fneg s1, s1
    fdiv s1, s1, s2
    fdiv s0, s0, s2
    fmov s3, #2.0
    fdiv s1, s1, s3
    fdiv s0, s0, s3
    stp s1, s0, [x9], #8
    add w10, w10, #1
    cmp w10, #WXDIM*WXDIM
    b.ne 1b
    ; the temperature noises, as decorate.s makes them: they are the same in every world
    ADR x20, noises
    mov w21, #0
2:  mov w1, #3456
    cbz w21, 3f
    mov w1, #2345
    cmp w21, #3
    b.eq 3f
    b.lo 4f
    mov w1, #1234
3:  mov x0, sp
    mov w2, #1
    bl _gr_seed
4:  mov x0, x20
    mov x1, sp
    movi d0, #0
    bl _pn_init
    add x20, x20, #PN_SIZE
    add w21, w21, #1
    cmp w21, #5
    b.ne 2b
    ADR x19, wdd
    ADR x9, noises
    str x9, [x19, #DD_TEMP]
    mov w0, #SEC_BIOMES
    mov x1, #0
    bl _pack_sec
    str x0, [x19, #DD_BIOMES]
    ADR x9, wdw
    str x19, [x9, #DW_DD]
    ADR x19, ids
.irp n, magma_block, campfire, soul_campfire, snow, water
    CSTR x0, "minecraft:\n"
    bl _blk_find
    str w0, [x19, #ID_MAGMA]
    add x19, x19, #4
.endr
    CSTR x0, "minecraft:snow"
    bl _st_find
    str w0, [x19, #ID_MAGMA]
    ADR x19, ids
    CSTR x0, "minecraft:particle_type"
    CSTR x1, "minecraft:rain"
    bl _reg_find
    bl _pt_type
    str w0, [x19, #ID_RAIN]
    CSTR x0, "minecraft:particle_type"
    CSTR x1, "minecraft:smoke"
    bl _reg_find
    bl _pt_type
    str w0, [x19, #ID_SMOKE]
    ADR x9, _lvl_chunk_fn
    ADR x10, _wx_chunk
    str x10, [x9]
    LEAVE

; ================================================================ what falls where

; warm(w1 x, w2 y, w3 z, w4 biome) -> w0 1 at 0.15 and more
warm:
    ADR x9, _rm_active
    ldr w9, [x9]
    mov w10, #SEA_LEVEL             ; of our own worlds: there are no flat ones
    cbz w9, 1f
    ADR x10, _play_me
    ldr w10, [x10, #PM_SEALEVEL]    ; a server names it: -63 in its flat worlds
1:  ADR x9, wdd
    str w10, [x9, #DD_CTX+8]
    ADR x0, wdw
    b _dc_warmb

; biome(LVL*, w1 x, w2 y, w3 z) -> w0 the pack's id or below 0
biome:
    ADR x9, _spawn_biome_fn
    ldr x9, [x9]
    br x9

; w\r = BI_FLAGS of biome w\b
.macro BIFLAGS r, b
    ADR x9, wdd
    ldr x9, [x9, #DD_BIOMES]
    add x9, x9, x\b, lsl #6         ; BI_SIZE. The id came as a w register, its upper half is 0
    ldr w\r, [x9, #BI_FLAGS]
.endm

; _wx_kind(LVL*, w1 x, w2 y, w3 z) -> w0 0 nothing, 1 rain, 2 snow: what falls there when it rains (Biome.getPrecipitationAt).
; Nothing where no chunk is.
FN _wx_kind
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w2, w3
    bl _lvl_loaded
    cbz w0, 9f
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl biome
    tbnz w0, #31, 8f
    mov w4, w0
    BIFLAGS 9, 4
    and w0, w9, #1
    cbz w0, 9f
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl warm
    mov w9, #2
    sub w0, w9, w0
9:  LEAVE
8:  mov w0, #0
    LEAVE

; _wx_can(LVL*) -> w0 1: Level.canHaveWeather, a sky without ceiling and not the End. Leaf, keeps all but x0 and x9.
FN _wx_can
    ldr w9, [x0, #LVL_DIM]
    ldr w0, [x0, #LVL_FLAGS]
    and w0, w0, #3
    cmp w0, #1
    ccmp w9, #2, #4, eq
    cset w0, ne
    ret

; _wx_rain_at(LVL*, w1 x, w2 y, w3 z) -> w0 1: Level.isRainingAt. Rain, not snow, falls into that block under the open sky.
; Fits the slot FX_RAINAT of the blocks.
FN _wx_rain_at
    ldr s0, [x0, #LVL_RAIN]
    F32 s1, F_02
    fcmp s0, s1
    b.gt 1f
    mov w0, #0
    ret
1:  ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    bl _wx_can
    cbz w0, 9f
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _lvl_light
    ubfx w9, w0, #4, #4
    mov w0, #0
    cmp w9, #15
    b.ne 9f
    mov x0, x19
    mov w1, w20
    mov w2, w22
    bl _lvl_height
    mov w9, w0
    mov w0, #0
    cmp w9, w21
    b.gt 9f
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _wx_kind
    cmp w0, #1
    cset w0, eq
9:  LEAVE

; ================================================================ on the ground

; _wx_chunk(LVL*, chunk*, w2 random ticks a section gets): ServerLevel.tickChunk before the sections: as many draws of the
; level's random, and at each 0 of 48 the weather comes to one column. In _lvl_chunk_fn.
FN _wx_chunk
    ENTER
    mov x19, x0
    mov w20, w2
    ldp w21, w22, [x1, #CH_X]
    lsl w21, w21, #4
    lsl w22, w22, #4
    cmp w20, #0
    b.le 9f
1:  add x0, x19, #LVL_RNG
    mov w1, #48
    bl _lr_bound
    cbnz w0, 2f
    bl _lvl_random_pos
    and w1, w0, #15
    ubfx w2, w0, #8, #4
    add w1, w1, w21
    add w2, w2, w22
    mov x0, x19
    bl _wx_precip
2:  subs w20, w20, #1
    b.ne 1b
9:  LEAVE

; _wx_precip(LVL*, w1 x, w2 z): ServerLevel.tickPrecipitation for one column (hw/level/weather.rs precipitation_info): water
; freezes, dry weather or not; in rain snow lies down and cauldrons fill (_blk_precip)
FN _wx_precip
    ENTER
    mov x19, x0
    mov w20, w1
    mov w22, w2
    bl _lvl_height
    mov w21, w0                     ; the first free block
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl biome
    tbnz w0, #31, 9f
    mov w23, w0
    BIFLAGS 24, 23                  ; bit 0: anything falls in this biome
    mov w25, #0                     ; bits for _blk_precip
    mov w1, w20
    sub w2, w21, #1
    mov w3, w22
    mov w4, w23
    bl warm
    mov w9, #2
    sub w26, w9, w0                 ; 1 rain, 2 snow, at the block below
    tst w24, #1
    csel w27, w26, wzr, ne
    ; Biome.shouldFreeze
    cmp w26, #2
    b.ne 3f
    sub w1, w21, #1
    bl inside
    cbz w0, 3f
    mov x0, x19
    mov w1, w20
    sub w2, w21, #1
    mov w3, w22
    bl _lvl_get
    STATEREC 9, 0, 10
    ldrh w10, [x9, #ST_BLOCK]
    ADR x11, ids
    ldr w11, [x11, #ID_WATER]
    cmp w10, w11
    b.ne 3f
    ldrb w10, [x9, #ST_FLEVEL]
    cmp w10, #8                     ; a source, nothing that falls
    b.ne 3f
    sub w1, w21, #1
    bl dim
    cbz w0, 3f
    mov w28, #0                     ; not in the midst of water: west, east, north, south
1:  ADR x9, sides
    add x9, x9, w28, uxtw #1
    ldrsb w1, [x9]
    ldrsb w3, [x9, #1]
    mov x0, x19
    add w1, w1, w20
    sub w2, w21, #1
    add w3, w3, w22
    bl _lvl_get
    STATEREC 9, 0, 10
    ldrb w10, [x9, #ST_FLUID]
    cmp w10, #1
    b.ne 2f
    add w28, w28, #1
    cmp w28, #4
    b.ne 1b
    b 3f
2:  mov w25, #1
3:  ldr s0, [x19, #LVL_RAIN]        ; all that follows happens in rain only
    F32 s1, F_02
    fcmp s0, s1
    b.gt 4f
    cbz w25, 9f
    b 7f
4:  ; Biome.shouldSnow
    tbz w24, #0, 7f
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w4, w23
    bl warm
    cbnz w0, 7f
    mov w1, w21
    bl inside
    cbz w0, 7f
    mov w1, w21
    bl dim
    cbz w0, 7f
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _lvl_get
    STATEREC 9, 0, 10
    ldr w10, [x9, #ST_FLAGS]
    ldrh w11, [x9, #ST_BLOCK]
    ADR x9, ids
    ldp w12, w13, [x9, #ID_SNOW]
    ldr w1, [x9, #ID_SNOWSTATE]
    cmp w11, w12
    b.eq 5f
    tst w10, #SF_AIR
    b.eq 7f
5:  adrp x28, _bx@PAGE
    add x28, x28, _bx@PAGEOFF
    str x19, [x28, #BX_LVL]
    PK x0, w20, w21, w22
    bl _bx_survive
    cbz w0, 7f
    orr w25, w25, #2
7:  orr w9, w25, w27
    cbz w9, 9f
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w4, w25
    mov w5, w27
    bl _blk_precip
9:  LEAVE
; inside(w1 y) -> w0 1 within the level x19. Leaf.
inside:
    ldp w9, w10, [x19, #LVL_MINY]
    sub w9, w1, w9
    cmp w9, w10
    cset w0, lo
    ret
; dim(w1 y) -> w0 1: less than 10 of block light at that height of column w20, w22
dim:
    str x30, [sp, #-16]!
    mov x0, x19
    mov w2, w1
    mov w1, w20
    mov w3, w22
    bl _lvl_light
    and w0, w0, #15
    cmp w0, #10
    cset w0, lo
    ldr x30, [sp], #16
    ret
.section __TEXT,__const
sides: .byte -1, 0, 1, 0, 0, -1, 0, 1
.text
.p2align 2

; ================================================================ a tick

; _wx_tick(LVL*, const double eye[3]): once a tick, after the blocks around have been animated (_pt_animate): the level the frames
; go by, the splashes and the sound of the rain. ClientLevel.tickWeatherEffects
FN _wx_tick
    ENTER 80
    mov x19, x0
    ADR x9, now
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ldp d0, d1, [x1]
    ldr d2, [x1, #16]
    fcvtms w20, d0                  ; the camera's block
    fcvtms w21, d1
    fcvtms w22, d2
    bl _wx_can
    ldr s8, [x19, #LVL_RAIN]
    fmov s0, wzr
    cmp w0, #0
    fcsel s8, s8, s0, ne
    ADR x9, level_was
    ldr s1, [x9, #4]
    stp s1, s8, [x9]
    fcmp s8, #0.0
    b.le 9f
    CSTR x0, "weatherRadius"
    bl _cl_opt_i
    mov w23, w0
    CSTR x0, "particles"
    bl _cl_opt_i
    mov w24, w0
    ldr x1, [x19, #LVL_TIME]
    MOV32 x9, 312987231
    mul x1, x1, x9
    mov x0, sp                      ; [sp] LR
    bl _lr_seed
    lsl w25, w23, #1
    add w25, w25, #1                ; diameter
    mul w9, w25, w25
    scvtf s0, w9
    F32 s1, F_0225
    fmul s0, s1, s0
    fmul s0, s0, s8
    fmul s0, s0, s8
    fcvtzs w26, s0
    cmp w24, #1
    b.ne 1f
    lsr w26, w26, #1
1:  str wzr, [sp, #64]              ; 1: [sp, #48] is where the last one fell
    cmp w26, #0
    b.le 7f
2:  mov x0, sp
    mov w1, w25
    bl _lr_bound
    add w27, w20, w0
    sub w27, w27, w23
    mov x0, sp
    mov w1, w25
    bl _lr_bound
    add w28, w22, w0
    sub w28, w28, w23
    mov x0, x19
    mov w1, w27
    mov w2, w28
    bl _lvl_height
    str w0, [sp, #72]
    ldr w9, [x19, #LVL_MINY]
    cmp w0, w9
    b.le 6f
    sub w9, w0, w21
    add w9, w9, #10
    cmp w9, #20
    b.hi 6f
    mov w2, w0
    mov x0, x19
    mov w1, w27
    mov w3, w28
    bl _wx_kind
    cmp w0, #1
    b.ne 6f
    ldr w9, [sp, #72]
    sub w9, w9, #1
    stp w27, w9, [sp, #48]
    mov w9, #1
    stp w28, wzr, [sp, #56]
    str w9, [sp, #64]
    cmp w24, #2                     ; minimal: one is enough for the sound
    b.ge 7f
    mov x0, sp
    bl _lr_double
    fmov d9, d0
    mov x0, sp
    bl _lr_double
    fmov d10, d0
    mov x0, x19
    ldp w1, w2, [sp, #48]
    ldr w3, [sp, #56]
    bl _lvl_get
    str w0, [sp, #68]
    fmov d0, d9
    fmov d1, d10
    bl _pt_top                      ; how high the block is there
    ldr w9, [sp, #68]
    STATEREC 10, 9, 11
    movi d1, #0
    ldrb w12, [x10, #ST_FLUID]
    cbz w12, 3f
    ldrb w11, [x10, #ST_FLEVEL]
    and w11, w11, #15
    ucvtf d1, w11
    fmov d2, #9.0
    fdiv d1, d1, d2
3:  fmaxnm d1, d0, d1
    ADR x11, ids                    ; smoke over what is hot
    ldp w0, w1, [x11, #ID_RAIN]
    cmp w12, #2
    b.eq 5f
    ldrh w12, [x10, #ST_BLOCK]
    ldp w13, w14, [x11, #ID_MAGMA]
    ldr w15, [x11, #ID_SOULCAMP]
    cmp w12, w13
    b.eq 5f
    cmp w12, w14
    ccmp w12, w15, #4, ne
    b.ne 4f
    ldrb w12, [x10, #ST_LIGHT]
    cbz w12, 4f
5:  mov w0, w1
4:  ldp w9, w10, [sp, #48]
    ldr w11, [sp, #56]
    scvtf d3, w9
    fadd d0, d3, d9
    scvtf d3, w10
    fadd d1, d3, d1
    scvtf d3, w11
    fadd d2, d3, d10
    movi d3, #0
    movi d4, #0
    movi d5, #0
    mov x1, #0
    bl _pt_add
6:  subs w26, w26, #1
    b.ne 2b
7:  ldr w9, [sp, #64]
    cbz w9, 9f
    mov x0, x19
    mov w1, w20
    mov w2, w22
    bl _lvl_height
    mov w5, w0
    mov x0, sp
    ldp w1, w2, [sp, #48]
    ldr w3, [sp, #56]
    mov w4, w21
    bl _se_rain
9:  LEAVE

; _wx_leave(): another world, or none
FN _wx_leave
    ADR x9, level_was
    str xzr, [x9]
    ADR x0, cols
    mov w1, #0
    MOV32 x2, WXDIM*WXDIM*WC_SIZE
    b _memset

; ================================================================ a frame

; _wx_quads(FP*, s0 partial tick): fills FP_WX and FP_WXQUADS. After FP_VIEWPROJ and the camera are set.
FN _wx_quads
.ifdef FP_WX
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    str wzr, [x19, #FP_WXQUADS]
    ADR x9, level_was
    ldp s1, s2, [x9]
    fsub s2, s2, s1
    fmul s2, s2, s0
    fadd s1, s1, s2
    fcmp s1, #0.0
    b.le 9f
    stp s0, s1, [sp, #24]
    CSTR x0, "weatherRadius"
    bl _cl_opt_i
    mov w3, w0
    ldp s0, s1, [sp, #24]
    ADR x0, _lvl_main
    add x1, x19, #FP_CAMX
    ldr x2, [x0, #LVL_TIME]
    add x4, x19, #FP_VIEWPROJ
    ADR x5, quads
    str x5, [x19, #FP_WX]
    bl _wx_columns
    str w0, [x19, #FP_WXQUADS]
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #48
.endif
    ret

; column(x0 WC*, w1 x, w2 z): the numbers that belong to a column for good, from generators of its own
column:
    ENTER 32
    mov x19, x0
    stp w1, w2, [x19, #WC_X]
    mov w9, #1
    stp w9, wzr, [x19, #WC_VALID]
    str wzr, [x19, #WC_KSTAMP]
    mul w9, w1, w1
    mov w10, #3121
    mul w9, w9, w10
    MOV32 w10, 45238971
    madd w9, w1, w10, w9
    mul w10, w2, w2
    MOV32 w11, 418711
    mul w10, w10, w11
    mov w11, #13761
    madd w10, w2, w11, w10
    eor w11, w9, w10
    sxtw x20, w11
    add w9, w9, w10
    and w9, w9, #255
    ucvtf s0, w9
    str s0, [x19, #WC_AHEAD]
    mov x0, sp
    mov x1, x20
    bl _lr_seed
    mov x0, sp
    bl _lr_float
    fmov s1, #3.0
    fadd s0, s1, s0
    str s0, [x19, #WC_SPEED]
    mov x0, sp
    mov x1, x20
    bl _lr_seed
    mov x0, sp
    bl _lr_double
    str d0, [x19, #WC_U]
    mov x0, sp
    bl _lr_gauss
    fcvt s0, d0
    str s0, [x19, #WC_DU]
    mov x0, sp
    bl _lr_double
    str d0, [x19, #WC_V]
    mov x0, sp
    bl _lr_gauss
    fcvt s0, d0
    str s0, [x19, #WC_DV]
    LEAVE

; _wx_columns(LVL*, const double camera[3], i64 game time, w3 radius, const float viewproj[16] or NULL, WQ out[MAXCOLS], s0 partial
; tick, s1 rain level) -> w0 how many: rain, then snow, each by z and x. The camera's own column has no width and is left out.
; weather_geometry and column_quad
.set C_LVL, 0
.set C_CAM, 8
.set C_OUT, 16
.set C_VP, 24
.set C_CX, 32
.set C_CZ, 36
.set C_NOW, 40
.set C_REL, 48                      ; f32 the column's middle from the camera
.set C_LIMIT, 56                    ; i32 last x and z
.set C_PX, 64                       ; f32[4] each: the sides of what is seen, a x + c z + k < 0 is outside
.set C_PZ, 80
.set C_PK, 96
.set C_FRAME, 112
FN _wx_columns
    cmp w3, #0
    b.gt 1f
    mov w0, #0                      ; the camera's own column alone
    ret
1:  ENTER C_FRAME
    stp x0, x1, [sp, #C_LVL]
    stp x5, x4, [sp, #C_OUT]
    mov x19, x5                     ; next rain
    ADR x20, snows                  ; next snow
    fmov s8, s0
    fmov s9, s1
    mov w9, #15
    cmp w3, w9
    csel w21, w3, w9, lt            ; radius
    mul w9, w21, w21
    scvtf s13, w9
    and w9, w2, #131071
    ucvtf s10, w9                   ; the time, short enough for an f32
    fadd s11, s10, s8
    and w9, w2, #511
    ucvtf s12, w9
    fadd s12, s12, s8
    fneg s12, s12
    mov w9, #512
    scvtf s0, w9
    fdiv s12, s12, s0               ; how far snow has fallen
    ldp d14, d3, [x1]
    ldr d15, [x1, #16]
    fcvtms w9, d14
    fcvtms w22, d3                  ; the camera's row
    fcvtms w10, d15
    stp w9, w10, [sp, #C_CX]
    ADR x11, now
    ldr w11, [x11]
    add w11, w11, #1
    str w11, [sp, #C_NOW]
    cbz x4, 1f
    ; the four sides of what the camera sees. A column reaches as far down and up as the radius
    ld4 {v16.4s, v17.4s, v18.4s, v19.4s}, [x4]      ; rows of the matrix
    fadd v4.4s, v19.4s, v16.4s
    fsub v5.4s, v19.4s, v16.4s
    fadd v6.4s, v19.4s, v17.4s
    fsub v7.4s, v19.4s, v17.4s
    sub sp, sp, #64
    mov x9, sp
    st4 {v4.4s, v5.4s, v6.4s, v7.4s}, [x9]
    ldp q0, q1, [sp]                ; a, b
    ldp q2, q4, [sp, #32]           ; c, d
    add sp, sp, #64
    stp q0, q2, [sp, #C_PX]
    scvtf d5, w22
    fsub d5, d5, d3
    fcvt s5, d5
    fmla v4.4s, v1.4s, v5.s[0]
    fabs v1.4s, v1.4s
    add w9, w21, #1
    scvtf s5, w9
    fmla v4.4s, v1.4s, v5.s[0]
    fabs v0.4s, v0.4s
    fabs v2.4s, v2.4s
    fadd v4.4s, v4.4s, v0.4s
    fadd v4.4s, v4.4s, v2.4s
    str q4, [sp, #C_PK]
1:  ldp w9, w10, [sp, #C_CX]
    add w11, w9, w21
    add w12, w10, w21
    stp w11, w12, [sp, #C_LIMIT]
    sub w24, w10, w21               ; z
2:  ldr w9, [sp, #C_CX]
    sub w23, w9, w21                ; x
3:  ldp w9, w10, [sp, #C_CX]
    sub w9, w23, w9
    sub w10, w24, w10
    orr w11, w9, w10
    cbz w11, 8f                     ; the camera's own
    add w9, w9, #16
    add w10, w10, #16
    add w28, w9, w10, lsl #5        ; its place in `sizes`
    fmov d2, #0.5
    scvtf d0, w23
    fadd d0, d0, d2
    fsub d0, d0, d14
    fcvt s0, d0
    scvtf d1, w24
    fadd d1, d1, d2
    fsub d1, d1, d15
    fcvt s1, d1
    stp s0, s1, [sp, #C_REL]
    ldr x9, [sp, #C_VP]
    cbz x9, 4f
    ldp q2, q3, [sp, #C_PX]
    ldr q4, [sp, #C_PK]
    fmla v4.4s, v2.4s, v0.s[0]
    fmla v4.4s, v3.4s, v1.s[0]
    fminv s4, v4.4s
    fcmp s4, #0.0
    b.mi 8f
4:  and w9, w23, #WXDIM-1
    bfi w9, w24, #5, #5
    mov w26, w9
    mov w10, #WC_SIZE
    ADR x25, cols
    umaddl x25, w9, w10, x25
    ldp w10, w11, [x25, #WC_X]
    ldr w12, [x25, #WC_VALID]
    cmp w10, w23
    ccmp w11, w24, #0, eq
    ccmp w12, #1, #0, eq
    b.eq 5f
    mov x0, x25
    mov w1, w23
    mov w2, w24
    bl column
5:  ldr w27, [sp, #C_NOW]
    ldp w9, w10, [x25, #WC_STAMP]
    cmp w9, w27
    ccmp w10, w22, #0, eq
    b.eq 7f
    ; height and light once a tick; what falls there does not change while the camera keeps its height
    ldr x0, [sp, #C_LVL]
    add w9, w27, w26
    lsr w9, w9, #7
    add w26, w9, #1
    ldr w9, [x25, #WC_KSTAMP]
    cmp w9, w26
    ccmp w10, w22, #0, eq
    b.eq 6f
    str wzr, [x25, #WC_KSTAMP]
    mov w1, w23
    mov w2, w24
    bl _lvl_loaded
    str wzr, [x25, #WC_KIND]
    cbz w0, 6f                      ; asked again the next tick
    str w26, [x25, #WC_KSTAMP]
    ldr x0, [sp, #C_LVL]
    mov w1, w23
    mov w2, w22
    mov w3, w24
    bl _wx_kind
    str w0, [x25, #WC_KIND]
6:  ldr x0, [sp, #C_LVL]
    mov w1, w23
    mov w2, w24
    bl _lvl_height
    str w0, [x25, #WC_TOP]
    cmp w0, w22
    csel w2, w0, w22, gt
    ldr x0, [sp, #C_LVL]
    mov w1, w23
    mov w3, w24
    bl _lvl_light
    str w0, [x25, #WC_LIGHT]
    stp w27, w22, [x25, #WC_STAMP]
7:  ldr w9, [x25, #WC_TOP]
    sub w10, w22, w21
    add w11, w22, w21
    cmp w10, w9
    csel w10, w10, w9, gt           ; bottom
    cmp w11, w9
    csel w11, w11, w9, gt           ; top
    ldr w12, [x25, #WC_KIND]
    cmp w10, w11
    ccmp w12, #0, #4, ne
    b.eq 8f
    ; column_quad
    ldp s0, s1, [sp, #C_REL]
    fmul s2, s0, s0
    fmul s3, s1, s1
    fadd s2, s2, s3
    fdiv s2, s2, s13
    fmov s3, #1.0
    fminnm s2, s2, s3               ; 1 at the rim
    F32 s4, F_08
    cmp w12, #1
    fcsel s3, s3, s4, eq            ; rain 1, snow 0.8
    fmov s4, #0.5
    fsub s4, s4, s3
    fmul s4, s2, s4
    fadd s4, s3, s4
    fmul s4, s4, s9
    mov w13, #255
    scvtf s5, w13
    fmul s4, s4, s5
    fcvtms w13, s4
    mov w14, #0xffffff
    orr w13, w14, w13, lsl #24      ; colour
    ADR x14, sizes
    add x14, x14, w28, uxtw #3
    ldp s4, s5, [x14]
    fsub s16, s0, s4                ; x0 z0 x1 z1
    fsub s17, s1, s5
    fadd s18, s0, s4
    fadd s19, s1, s5
    ldr x14, [sp, #C_CAM]
    ldr d6, [x14, #8]
    scvtf d7, w10
    fsub d7, d7, d6
    fcvt s20, d7                    ; y0 y1
    scvtf d7, w11
    fsub d7, d7, d6
    fcvt s21, d7
    ldr w14, [x25, #WC_LIGHT]
    lsr w15, w14, #4                ; sky
    and w14, w14, #15               ; block
    cmp w12, #1
    b.ne 71f
    ; rain: straight down
    ldp s0, s1, [x25, #WC_SPEED]
    fadd s1, s10, s1
    fadd s1, s1, s8
    fneg s1, s1
    fmov s2, #31.0
    fmov s3, #1.0
    fadd s2, s2, s3                 ; 32
    fdiv s1, s1, s2
    fmul s1, s1, s0
    fdiv s3, s1, s2                 ; % 32: exact, for 32 is a power of two
    frintz s3, s3
    fmul s3, s3, s2
    fsub s1, s1, s3
    fmov s0, wzr
    mov x16, x19
    add x19, x19, #WQ_SIZE
    mov w17, #0
    b 72f
71: ; snow: slowly, and to the side. It is brighter than its light
    ldp s2, s3, [x25, #WC_DU]
    ldp d4, d5, [x25, #WC_U]
    F32 s0, F_001
    fmul s0, s11, s0
    fmul s0, s0, s2
    fcvt d0, s0
    fadd d0, d4, d0
    fcvt s0, d0
    F32 s2, F_0001
    fmul s1, s11, s3
    fmul s1, s1, s2
    fcvt d1, s1
    fadd d1, d5, d1
    fcvt s1, d1
    fadd s1, s12, s1
    add w14, w14, w14, lsl #1
    add w14, w14, #15
    lsr w14, w14, #2
    add w15, w15, w15, lsl #1
    add w15, w15, #15
    lsr w15, w15, #2
    mov x16, x20
    add x20, x20, #WQ_SIZE
    mov w17, #1
72: stp s16, s17, [x16, #WQ_X0]
    stp s18, s19, [x16, #WQ_X0+8]
    stp s20, s21, [x16, #WQ_Y0]
    fmov s4, #0.25
    scvtf s2, w10
    fmul s2, s2, s4
    fadd s2, s2, s1                 ; v goes by a quarter a block; the lower height belongs to the upper edge, as in vanilla
    scvtf s3, w11
    fmul s3, s3, s4
    fadd s3, s3, s1
    stp s0, s2, [x16, #WQ_Y0+8]
    str s3, [x16, #WQ_V1]
    lsl w15, w15, #4
    lsl w14, w14, #4
    orr w14, w15, w14, lsl #8
    stp w13, w14, [x16, #WQ_COLOR]
    str w17, [x16, #WQ_KIND]
8:  ldr w9, [sp, #C_LIMIT]
    add w23, w23, #1
    cmp w23, w9
    b.le 3b
    ldr w9, [sp, #C_LIMIT+4]
    add w24, w24, #1
    cmp w24, w9
    b.le 2b
    ; vanilla draws all the rain before the snow
    ADR x1, snows
    subs x2, x20, x1
    mov x0, x19
    add x19, x19, x2
    b.eq 9f
    bl _memcpy
9:  ldr x9, [sp, #C_OUT]
    sub x0, x19, x9
    mov w9, #WQ_SIZE
    udiv w0, w0, w9
    LEAVE
