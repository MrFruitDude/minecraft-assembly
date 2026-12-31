; Sky, fog and light of the day as Horizon has them. Sources, all below reference/horizon/crates:
;   hr/  horizon-client-render/src    hw/  horizon-world/src    hc/  horizon-client/src/game
; The clock's colours come from the pack (timeline/day, timeline/moon, dimension_type/*), the biomes' from
; biomecol.s. What only the clock decides is worked out when LVL_DAYTIME changes, the light map when one of its
; inputs does. All f32 steps are Rust's, in its order and without fused ones, except where it says mul_add.
;
; _sky_init(void) -> 0, or -1 when the pack lacks the timelines. After _pack_open, _assets_open, _gfx_init, _bc_init.
; _sky_frame(FP*, const PL*, const LVL*, w3 client ticks, w4 render distance in chunks, s0 seconds, s1 partial tick):
;   after FP_VIEWPROJ and FP_CAMX..Z are set. Fills FP_SKY and the older fields FP_FOG, FP_SKYTOP, FP_SUNDIR, FP_DAY,
;   FP_TIME, FP_FOGSTART, FP_FOGEND, FP_CLOUD (clouds.s; NULL: none).
; _sky_reload(void): reads the pictures of the sky and the clouds again, after another choice of resource packs. Main
;   thread, between two frames.
; _sky_far(w0 render distance in chunks) -> s0 the far plane: hr/camera.rs depth_far. After _sky_init.
; _sky_endflash(EF*, i64 the End's clock) -> 1 when a flash starts: one tick of it. For the test too.
; _sky_eval(const SI*, SK*): the sums alone, for the test. Needs _sky_init.
; Main thread only.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "sky.inc"
.include "sound.inc"

.macro FS r, bits
    MOV32 w16, \bits
    fmov \r, w16
.endm

; A track of a timeline
.set KF_MAX, 48
.set TR_N, 0                ; keyframes, 0 = the timeline has no such track
.set TR_OP, 4               ; 0 override, 1 multiply, 2 maximum
.set TR_PERIOD, 8
.set TR_EASE, 12            ; 1 cubic bezier, 2 steps
.set TR_CX, 16              ; f32[4]: a, b, c of x
.set TR_CY, 32
.set TR_T, 48               ; i32[KF_MAX]
.set TR_V, TR_T+4*KF_MAX    ; f32[KF_MAX][4]
.set TR_SIZE, TR_V+16*KF_MAX
; Tracks, in the order of track_names
.set T_SKY, 0
.set T_FOG, 1
.set T_CLOUD, 2
.set T_LIGHT, 3
.set T_FACTOR, 4
.set T_STARS, 5
.set T_SUNRISE, 6
.set T_SUN, 7
.set T_MOON, 8
.set T_STARANGLE, 9
.set T_PHASE, 10
.set NTRACKS, 11

; A dimension type
.set DM_SKY, 0              ; vec4 each
.set DM_FOG, 16
.set DM_CLOUD, 32
.set DM_LIGHT, 48
.set DM_AMBIENT, 64
.set DM_FACTOR, 80          ; f32
.set DM_FOGSTART, 84
.set DM_FOGEND, 88
.set DM_CLOUDEND, 92
.set DM_CLOUDY, 96
.set DM_SKYBOX, 100         ; u32 0 overworld, 1 none, 2 end
.set DM_DAY, 104            ; u32 follows timeline/day and timeline/moon
.set DM_WEATHER, 108        ; u32
.set DM_SIZE, 112

; A weather, hw/environment_system.rs weather_maps
.set WX_TINT, 0             ; vec4: fog and sunrise times this
.set WX_NIGHT, 16           ; vec4: the sky light towards this by .w
.set WX_GRAYB, 32           ; f32: sky colour, brightness and factor of blend_to_gray
.set WX_GRAYF, 36
.set WX_CLOUDB, 40
.set WX_CLOUDF, 44
.set WX_ALPHA, 48
.set WX_SIZE, 64

.set CB_N, 16

.zerofill __DATA,__bss,tracks,NTRACKS*TR_SIZE,4
.zerofill __DATA,__bss,now,NTRACKS*16,4     ; the tracks at now_time
.zerofill __DATA,__bss,dims,3*DM_SIZE,4
.zerofill __DATA,__bss,wx,2*WX_SIZE,4       ; rain, thunder
.zerofill __DATA,__bss,bright,64,4          ; f32[16] l / (4 - 3 l) of a light level
.zerofill __DATA,__bss,blocklight,256,4     ; vec4[16]: its colour before brightness
.zerofill __DATA,__bss,rimsc,128,4          ; f32[16][2] sin, cos of the fan's rim
.zerofill __DATA,__bss,rains,256,4          ; u8 by CH_BIOME: it has precipitation
.zerofill __DATA,__bss,lmkey,64,4           ; inputs of the light map in SK
.zerofill __DATA,__bss,si,SI_SIZE,4
.zerofill __DATA,__bss,sk,SK_SIZE,4
.zerofill __DATA,__bss,jv,JV_SIZE,3
.zerofill __DATA,__bss,flickrng,LR_SIZE,4
.zerofill __DATA,__bss,ids,32,3             ; effect ids: blindness, darkness, night_vision, conduit_power, fire_resistance
.zerofill __DATA,__bss,st,80,4              ; between ticks:
.set ST2_TICK, 0            ; u32 the last tick seen
.set ST2_RAIN, 4            ; f32 previous, current
.set ST2_THUNDER, 12
.set ST2_DARK, 20
.set ST2_RAINFOG, 28
.set ST2_FLICKER, 32
.set ST2_VISION, 36         ; u32
.set ST2_READY, 40
.set ST2_GAMMA, 44          ; options, read once a tick
.set ST2_DARKSCALE, 48
.set ST2_NOFLASH, 56
.set ST2_NOCLOUDS, 60
.set ST2_FAST, 52
.set ST2_FLASH, 64          ; _sky_flash of this tick
.zerofill __DATA,__bss,ef,EF_SIZE,3
.zerofill __DATA,__bss,efclock,8,3          ; the End's clock at the last tick
.zerofill __DATA,__bss,efwait,4,2           ; ticks until the flash is heard, 0: none is on its way
.zerofill __DATA,__bss,efsound,4,2          ; its handle, 0: none
.zerofill __DATA,__bss,camkey,32,3          ; eye and tick of bcout
.zerofill __DATA,__bss,bcout,48,4
.zerofill __DATA,__bss,snow,4,2             ; block id of powder_snow
.section __DATA,__data
.p2align 3
now_time: .quad 0x7fffffffffffffff
lmvalid: .long 0
; For others to set. Lightning: ticks the sky stays lit (LightningBolt sets 2). A boss bar that darkens the sky, 0..1,
; and one that makes fog (the wither's, the dragon's).
.globl _sky_flash, _sky_boss, _sky_bossfog, _sky_flat
_sky_flash: .long 0
_sky_boss: .float 0
_sky_bossfog: .long 0
_sky_flat: .long 0          ; a flat world: ClientLevelData.isFlat

.section __TEXT,__const
.p2align 4
; hw/environment_system.rs weather_maps: gray, fog, blue, cloud, alpha
wx_raw: .float 0.6, 0.75, 0.5, 0.6, 0.24, 0.5, 0.3125
        .float 0.24, 0.94, 0.25, 0.3, 0.095, 0.94, 0.52734375
c_gray: .float 0.3, 0.59, 0.11, 0
c_flash: .float 0.8, 0.8, 1.0, 0            ; hc/../game.rs: the flash layer
c_boss: .float 0.7, 0.6, 0.6, 1.0           ; hr/gfx.rs lightmap_table, hr/fog.rs setup_fog
c_lava: .float 153, 26, 0, 255              ; hr/fog.rs setup_fog: 0x991A00 and
c_powder: .float 159, 186, 204, 255         ; 0x9FBACC, over 255
c_255: .float 255, 255, 255, 255
; near plane corners: up, left (hr/camera.rs NearPlane::points)
corners: .float 0, 0,  1, 1,  1, -1,  -1, 1,  -1, -1

; Lists that are walked: not in __cstring, whose strings the linker may move
track_names:
    .asciz "tracks|minecraft:visual/sky_color"
    .asciz "tracks|minecraft:visual/fog_color"
    .asciz "tracks|minecraft:visual/cloud_color"
    .asciz "tracks|minecraft:visual/sky_light_color"
    .asciz "tracks|minecraft:visual/sky_light_factor"
    .asciz "tracks|minecraft:visual/star_brightness"
    .asciz "tracks|minecraft:visual/sunrise_sunset_color"
    .asciz "tracks|minecraft:visual/sun_angle"
    .asciz "tracks|minecraft:visual/moon_angle"
    .asciz "tracks|minecraft:visual/star_angle"
    .asciz "tracks|minecraft:visual/moon_phase"
phase_names:                                ; hr/environment.rs moon_phase_index, and the pictures' names
    .asciz "full_moon"
    .asciz "waning_gibbous"
    .asciz "third_quarter"
    .asciz "waning_crescent"
    .asciz "new_moon"
    .asciz "waxing_crescent"
    .asciz "first_quarter"
    .asciz "waxing_gibbous"
effect_names:
    .asciz "minecraft:blindness"
    .asciz "minecraft:darkness"
    .asciz "minecraft:night_vision"
    .asciz "minecraft:conduit_power"
    .asciz "minecraft:fire_resistance"
biome_names:                                ; BIOME_*, as in biomecol.s
    .asciz "minecraft:ocean"
    .asciz "minecraft:beach"
    .asciz "minecraft:plains"
    .asciz "minecraft:forest"
    .asciz "minecraft:birch_forest"
    .asciz "minecraft:taiga"
    .asciz "minecraft:desert"
    .asciz "minecraft:snowy_plains"
    .asciz "minecraft:windswept_hills"
    .asciz "minecraft:swamp"
dim_names:
    .asciz "dimension_type/overworld"
    .asciz "dimension_type/the_nether"
    .asciz "dimension_type/the_end"
.text

; ---------------------------------------------------------------- reading the pack

; Lvalue(const JV*) -> v0: a number in .x, a colour string as r, g, b, a over 255, a moon phase as its index
Lvalue:
    ENTER 64
    mov x19, x0
    ldr w9, [x19, #JV_TYPE]
    ldr x0, [x19, #JV_PTR]
    cmp w9, #'s'
    b.eq 1f
    mov x1, #0
    bl _strtod
    fcvt s0, d0
    LEAVE
1:  ldrb w9, [x0]
    cmp w9, #'#'
    b.ne 3f
    add x0, x0, #1
    mov x1, #0
    mov w2, #16
    bl _strtoul
    ldr x9, [x19, #JV_LEN]
    cmp x9, #9                      ; "#aarrggbb"
    b.eq 2f
    orr w0, w0, #0xff000000
2:  rev w9, w0                      ; bytes a r g b -> r in bits 8..15
    ror w9, w9, #8                  ; bytes r g b a
    fmov s0, w9
    ushll v0.8h, v0.8b, #0
    ushll v0.4s, v0.4h, #0
    ucvtf v0.4s, v0.4s
    ADR x9, c_255
    ldr q1, [x9]
    fdiv v0.4s, v0.4s, v1.4s
    LEAVE
3:  mov x0, x19
    mov x1, sp
    mov x2, #64
    bl _json_str
    ADR x20, phase_names
    mov w21, #0
4:  mov x0, sp
    mov x1, x20
    bl _strcmp
    cbz w0, 5f
    mov x0, x20
    bl _strlen
    add x20, x20, x0
    add x20, x20, #1
    add w21, w21, #1
    cmp w21, #8
    b.ne 4b
    mov w21, #0
5:  ucvtf s0, w21
    LEAVE

; Lcurve(s0 v1, s1 v2, x0 out): hw/environment_timeline.rs Curve::from_controls
Lcurve:
    fmov s2, #3.0
    fmov s3, #1.0
    FS s4, 0xc0c00000               ; -6
    fmul s5, s2, s0                 ; 3 v1
    fmul s6, s2, s1                 ; 3 v2
    fsub s7, s5, s6
    fadd s7, s7, s3
    fmul s4, s4, s0
    fadd s4, s4, s6
    stp s7, s4, [x0]
    str s5, [x0, #8]
    ret

; Ltrackload(x0 text, x1 len, x2 path of the track, x3 TR*, w4 period)
Ltrackload:
    ENTER 96
    mov x19, x3
    mov w20, w4
    add x3, sp, #64
    bl _json_find
    cmp w0, #1
    b.ne 9f
    str w20, [x19, #TR_PERIOD]
    ldp x20, x21, [sp, #64]         ; the track's own text
    ; modifier
    mov x0, x20
    mov x1, x21
    CSTR x2, "modifier"
    ADR x3, jv
    bl _json_find
    cmp w0, #1
    b.ne 2f
    ADR x9, jv
    ldr x9, [x9]
    ldrb w9, [x9]                   ; multiply, maximum
    ldr x10, [sp, #64]
    ADR x10, jv
    ldr x11, [x10, #JV_LEN]
    mov w12, #1
    cmp w9, #'m'
    b.ne 9f                         ; no track of ours has another
    cmp x11, #8                     ; "multiply"
    b.eq 1f
    cmp x11, #7
    b.ne 9f
    mov w12, #2
1:  str w12, [x19, #TR_OP]
2:  ; ease
    mov w22, #0
3:  str x22, [sp]
    mov x0, sp
    add x0, x0, #16
    mov x1, #40
    CSTR x2, "ease|cubic_bezier|%ld"
    bl _snprintf
    mov x0, x20
    mov x1, x21
    add x2, sp, #16
    ADR x3, jv
    bl _json_find
    cmp w0, #1
    b.ne 4f
    ADR x0, jv
    bl Lvalue
    ADR x9, si                      ; free until the first frame
    str s0, [x9, x22, lsl #2]
    add x22, x22, #1
    cmp x22, #4
    b.ne 3b
    mov w9, #1
    str w9, [x19, #TR_EASE]
    ADR x23, si
    ldr s0, [x23]                   ; x1, y1, x2, y2
    ldr s1, [x23, #8]
    add x0, x19, #TR_CX
    bl Lcurve
    ldr s0, [x23, #4]
    ldr s1, [x23, #12]
    add x0, x19, #TR_CY
    bl Lcurve
    stp xzr, xzr, [x23]
4:  mov x22, #0
5:  str x22, [sp]
    add x0, sp, #16
    mov x1, #40
    CSTR x2, "keyframes|%ld|ticks"
    bl _snprintf
    mov x0, x20
    mov x1, x21
    add x2, sp, #16
    ADR x3, jv
    bl _json_find
    cmp w0, #1
    b.ne 8f
    ADR x0, jv
    add x1, sp, #56
    bl _json_u64
    ldr x9, [sp, #56]
    add x10, x19, #TR_T
    str w9, [x10, x22, lsl #2]
    str x22, [sp]
    add x0, sp, #16
    mov x1, #40
    CSTR x2, "keyframes|%ld|value"
    bl _snprintf
    mov x0, x20
    mov x1, x21
    add x2, sp, #16
    ADR x3, jv
    bl _json_find
    cmp w0, #1
    b.ne 8f
    ADR x9, jv
    ldr x10, [x9]
    ldr w9, [x9, #JV_TYPE]
    cmp w9, #'s'
    b.ne 6f
    ldrb w10, [x10]
    cmp w10, #'#'
    b.eq 6f
    mov w9, #2                      ; names step
    str w9, [x19, #TR_EASE]
6:  ADR x0, jv
    bl Lvalue
    add x9, x19, #TR_V
    str q0, [x9, x22, lsl #4]
    add x22, x22, #1
    cmp x22, #KF_MAX
    b.ne 5b
8:  str w22, [x19, #TR_N]
9:  LEAVE

; Lattr(x0 text, x1 len, x2 attribute path) -> w0 1 and v0, or 0: v0 is lost then
Lattr:
    ENTER
    ADR x3, jv
    bl _json_find
    cmp w0, #1
    b.ne 9f
    ADR x0, jv
    bl Lvalue
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE
.macro DATTR name, field, q=1
    mov x0, x20
    mov x1, x21
    CSTR x2, "attributes|minecraft:visual/\name"
    bl Lattr
    cbz w0, 77f
.if \q
    str q0, [x19, #\field]
.else
    str s0, [x19, #\field]
.endif
77:
.endm

; Ldim(x0 cstr name, x1 DM*, w2 number) -> w0 0 or -1. Defaults: hw/environment_attributes.rs
Ldim:
    ENTER 32
    mov x19, x1
    mov w22, w2
    mov x1, sp
    bl _json_file
    cbz x0, 9f
    mov x20, x0
    ldr x21, [sp]
    fmov v0.4s, #1.0
    str q0, [x19, #DM_LIGHT]
    fmov s1, #1.0
    str s1, [x19, #DM_FACTOR]
    str wzr, [x19, #DM_FOGSTART]
    MOV32 w9, 0x44800000            ; 1024
    str w9, [x19, #DM_FOGEND]
    MOV32 w9, 0x45000000            ; 2048
    str w9, [x19, #DM_CLOUDEND]
    MOV32 w9, 0x4340547b            ; 192.33
    str w9, [x19, #DM_CLOUDY]
    DATTR "sky_color", DM_SKY
    DATTR "fog_color", DM_FOG
    DATTR "cloud_color", DM_CLOUD
    DATTR "sky_light_color", DM_LIGHT
    DATTR "ambient_light_color", DM_AMBIENT
    DATTR "sky_light_factor", DM_FACTOR, 0
    DATTR "fog_start_distance", DM_FOGSTART, 0
    DATTR "fog_end_distance", DM_FOGEND, 0
    DATTR "cloud_fog_end_distance", DM_CLOUDEND, 0
    DATTR "cloud_height", DM_CLOUDY, 0
    mov x0, x20
    mov x1, x21
    CSTR x2, "skybox"
    ADR x3, jv
    bl _json_find
    cmp w0, #1
    b.ne 1f
    ADR x9, jv
    ldr x9, [x9]
    ldrb w9, [x9]
    mov w10, #1
    cmp w9, #'n'                    ; none
    b.eq 2f
    mov w10, #2
    cmp w9, #'e'                    ; end
    b.eq 2f
1:  mov w10, #0
2:  str w10, [x19, #DM_SKYBOX]
    ; timelines: the tag in_overworld has day and moon, those of the others have nothing to see
    mov x0, x20
    mov x1, x21
    CSTR x2, "timelines"
    ADR x3, jv
    bl _json_find
    cmp w0, #1
    b.ne 3f
    ADR x9, jv
    ldp x0, x1, [x9]
    CSTR x2, "#minecraft:in_overworld"
    mov x3, #23
    cmp x1, x3
    b.ne 3f
    mov x1, x2
    mov x2, x3
    bl _memcmp
    cmp w0, #0
    cset w9, eq
    str w9, [x19, #DM_DAY]
3:
    ; can_have_weather: a sky, no ceiling, not the End
    cmp w22, #2
    b.eq 4f
    mov x0, x20
    mov x1, x21
    CSTR x2, "has_skylight"
    ADR x3, jv
    bl _json_find
    ADR x9, jv
    ldr w9, [x9, #JV_TYPE]
    cmp w9, #'t'
    b.ne 4f
    mov x0, x20
    mov x1, x21
    CSTR x2, "has_ceiling"
    ADR x3, jv
    bl _json_find
    ADR x9, jv
    ldr w9, [x9, #JV_TYPE]
    cmp w9, #'f'
    cset w9, eq
    str w9, [x19, #DM_WEATHER]
4:  mov w0, #0
    LEAVE
9:  mov w0, #-1
    LEAVE

; byte(v): floor(v * 255) / 255
.macro BYTE_ r, k
    fmul \r, \r, \k
    frintm \r, \r
    fdiv \r, \r, \k
.endm

FN _sky_init
    ENTER 32
    ; the clock's tracks
    CSTR x0, "timeline/day"
    mov x1, sp
    bl _json_file
    cbz x0, 9f
    mov x19, x0
    CSTR x0, "timeline/moon"
    add x1, sp, #8
    bl _json_file
    cbz x0, 9f
    mov x20, x0
    ADR x0, tracks
    MOV32 x1, NTRACKS*TR_SIZE
    bl _bzero
    ADR x21, track_names
    ADR x22, tracks
    mov w23, #0
1:  mov x24, x19
    ldr x25, [sp]
    cmp w23, #T_PHASE
    b.ne 2f
    mov x24, x20
    ldr x25, [sp, #8]
2:  mov x0, x24
    mov x1, x25
    CSTR x2, "period_ticks"
    ADR x3, jv
    bl _json_find
    cmp w0, #1
    b.ne 9f
    ADR x0, jv
    add x1, sp, #16
    bl _json_u64
    mov x0, x24
    mov x1, x25
    mov x2, x21
    mov x3, x22
    ldr w4, [sp, #16]
    bl Ltrackload
    ldr w9, [x22, #TR_N]
    cbz w9, 9f
    mov x0, x21
    bl _strlen
    add x21, x21, x0
    add x21, x21, #1
    add x22, x22, #TR_SIZE
    add w23, w23, #1
    cmp w23, #NTRACKS
    b.ne 1b
    MOV64 x9, 0x7fffffffffffffff
    ADR x10, now_time
    str x9, [x10]
    ADR x10, lmvalid
    str wzr, [x10]
    ; the dimensions
    ADR x0, dims
    mov x1, #3*DM_SIZE
    bl _bzero
    ADR x21, dim_names
    ADR x22, dims
    mov w23, #0
3:  mov x0, x21
    mov x1, x22
    mov w2, w23
    bl Ldim
    cbnz w0, 9f
    mov x0, x21
    bl _strlen
    add x21, x21, x0
    add x21, x21, #1
    add x22, x22, #DM_SIZE
    add w23, w23, #1
    cmp w23, #3
    b.ne 3b
    bl Ltables
    ; names to ids
    ADR x21, effect_names
    ADR x22, ids
    mov w23, #5
4:  mov x0, x21
    bl _eff_find
    str w0, [x22], #4
    mov x0, x21
    bl _strlen
    add x21, x21, x0
    add x21, x21, #1
    subs w23, w23, #1
    b.ne 4b
    CSTR x0, "minecraft:powder_snow"
    bl _blk_find
    ADR x9, snow
    str w0, [x9]
    bl Lrains
    ADR x0, st
    mov x1, #64
    bl _bzero
    ADR x0, flickrng
    mov x1, #0                      ; Horizon's is seeded by the clock; ours makes runs repeatable
    bl _lr_seed
    bl _sky_reload
    mov w0, #0
    LEAVE
9:  mov w0, #-1
    LEAVE

; Ltables: weather, light level and fan tables
Ltables:
    ENTER
    ADR x9, wx_raw
    ADR x10, wx
    mov w11, #2
    FS s7, 0x437f0000               ; 255
    fmov s6, #1.0
1:  ldp s0, s1, [x9]                ; gray
    stp s0, s1, [x10, #WX_GRAYB]
    ldp s0, s1, [x9, #16]           ; cloud
    stp s0, s1, [x10, #WX_CLOUDB]
    ldp s0, s1, [x9, #8]            ; fog, blue
    BYTE_ s0, s7
    BYTE_ s1, s7
    stp s0, s0, [x10, #WX_TINT]
    stp s1, s6, [x10, #WX_TINT+8]
    FS s0, 0x3ef5c28f               ; 0.48, Timelines.NIGHT_SKY_LIGHT_COLOR
    BYTE_ s0, s7
    ldr s1, [x9, #24]
    str s1, [x10, #WX_ALPHA]
    BYTE_ s1, s7
    stp s0, s0, [x10, #WX_NIGHT]
    stp s6, s1, [x10, #WX_NIGHT+8]
    add x9, x9, #28
    add x10, x10, #WX_SIZE
    subs w11, w11, #1
    b.ne 1b
    ; hr/gfx.rs vanilla_lightmap_pixels: brightness, and the block light's colour. block_light_tint -10100 is #ffd88c
    ADR x9, bright
    ADR x10, blocklight
    MOV32 w12, 0x8cd8ff             ; bytes red, green, blue
    fmov s16, w12
    ushll v16.8h, v16.8b, #0
    ushll v16.4s, v16.4h, #0
    ucvtf v16.4s, v16.4s
    dup v17.4s, v7.s[0]
    fdiv v16.4s, v16.4s, v17.4s
    fmov v18.4s, #1.0
    fmov s5, #15.0
    fmov s4, #4.0
    fmov s3, #3.0
    fmov s2, #2.0
    FS s19, 0x3f666666              ; 0.9
    mov w11, #0
2:  ucvtf s0, w11
    fdiv s0, s0, s5
    fmul s1, s3, s0
    fsub s1, s4, s1
    fdiv s1, s0, s1
    str s1, [x9, w11, uxtw #2]
    fmul s1, s2, s0
    fsub s1, s1, s6
    fmul s1, s1, s1
    fmul s1, s19, s1
    fsub s20, s6, s1                ; Vec3::lerp: a * (1 - t) + b * t
    fmul v21.4s, v16.4s, v20.s[0]
    fmul v22.4s, v18.4s, v1.s[0]
    fadd v21.4s, v21.4s, v22.4s
    str q21, [x10, w11, uxtw #4]
    add w11, w11, #1
    cmp w11, #16
    b.ne 2b
    ADR x19, rimsc
    mov w20, #0
3:  ucvtf s0, w20                   ; i * TAU / 16
    FS s1, 0x40c90fdb
    fmul s0, s0, s1
    fmov s1, #16.0
    fdiv s8, s0, s1
    fmov s0, s8
    bl _sinf
    str s0, [x19], #4
    fmov s0, s8
    bl _cosf
    str s0, [x19], #4
    add w20, w20, #1
    cmp w20, #16
    b.ne 3b
    LEAVE

; Lrains: which CH_BIOME has precipitation
Lrains:
    ENTER 16
    mov w0, #SEC_BIOMES
    mov x1, sp
    bl _pack_sec
    cbz x0, 9f
    mov x19, x0
    ldr x9, [sp]
    mov x10, #BI_SIZE
    udiv x20, x9, x10
    ADR x21, biome_names
    mov w22, #0
1:  sub w0, w22, #10                ; BC_PACK of biomecol.s
    cmp w22, #10
    b.hs 2f
    mov x0, x21
    bl _biome_find
    mov w23, w0
    mov x0, x21
    bl _strlen
    add x21, x21, x0
    add x21, x21, #1
    mov w0, w23
2:  mov w9, #1
    cmp w0, w20
    b.hs 3f
    mov w0, w0
    add x9, x19, x0, lsl #6
    ldr w9, [x9, #BI_FLAGS]
    and w9, w9, #1
3:  ADR x10, rains
    strb w9, [x10, w22, uxtw]
    add w22, w22, #1
    cmp w22, #256
    b.ne 1b
9:  LEAVE

; ---------------------------------------------------------------- pictures and stars

.set PIC_N, 11              ; sun, eight moons, end sky, end flash
.set PIC_MAX, 1024          ; texels a side at most: eleven pictures of a pack's 1024 are 44 MB

FN _sky_reload
    ENTER
    bl Lpictures
    bl _clouds_init                 ; without a picture the old clouds stay
    LEAVE

; Lpictures: the player's own pictures and the stars, for the renderer. A picture that is not there stays clear.
Lpictures:
    ENTER 2*8*PIC_N+176
    .set LP_PIX, 0          ; pointers, then w and h
    .set LP_DIM, 8*PIC_N
    .set LP_NAME, 16*PIC_N
    ADR x19, phase_names
    mov w20, #0
    mov w21, #1                     ; side
1:  add x0, sp, #LP_NAME+16
    mov x1, #144
    CSTR x2, "assets/minecraft/textures/environment/celestial/sun.png"
    cbz w20, 2f
    CSTR x2, "assets/minecraft/textures/environment/end_sky.png"
    cmp w20, #PIC_N-2
    b.eq 2f
    CSTR x2, "assets/minecraft/textures/environment/celestial/end_flash.png"
    b.hi 2f
    CSTR x2, "assets/minecraft/textures/environment/celestial/moon/%s.png"
    str x19, [sp, #LP_NAME]
    ; snprintf wants its variadic argument at sp
    sub sp, sp, #16
    str x19, [sp]
    bl _snprintf
    add sp, sp, #16
    mov x0, x19
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1
    b 3f
2:  bl _snprintf
3:  add x0, sp, #LP_NAME+16
    add x1, sp, #LP_NAME
    bl _assets_read
    mov x22, x0
    mov x23, #0
    cbz x0, 4f
    ldr x1, [sp, #LP_NAME]
    add x2, sp, #LP_DIM
    add x2, x2, w20, uxtw #3
    add x3, x2, #4
    bl _png_decode
    mov x23, x0
    mov x0, x22
    bl _free
4:  str x23, [sp, w20, uxtw #3]
    cbz x23, 5f
    add x9, sp, #LP_DIM
    add x9, x9, w20, uxtw #3
    ldr w9, [x9]
    cmp w9, w21
    csel w21, w9, w21, hi
5:  add w20, w20, #1
    cmp w20, #PIC_N
    b.ne 1b
    mov w9, #PIC_MAX
    cmp w21, w9
    csel w21, w9, w21, hi
    ; all to one size, so that they fit one array. Nearest texel, which is how they are drawn
    mul w9, w21, w21
    lsl w24, w9, #2                 ; bytes a layer
    mov w9, #PIC_N
    umull x0, w24, w9
    mov x1, #1
    bl _calloc
    mov x25, x0
    mov x26, x0
    mov w20, #0
6:  ldr x22, [sp, w20, uxtw #3]
    cbz x22, 9f
    add x9, sp, #LP_DIM
    add x9, x9, w20, uxtw #3
    ldp w10, w11, [x9]
    mov w12, #0                     ; y
7:  mul w13, w12, w11
    udiv w13, w13, w21
    mul w13, w13, w10
    mov w14, #0
8:  mul w15, w14, w10
    udiv w15, w15, w21
    add w15, w15, w13
    ldr w16, [x22, w15, uxtw #2]
    madd w17, w12, w21, w14
    str w16, [x26, w17, uxtw #2]
    add w14, w14, #1
    cmp w14, w21
    b.lo 8b
    add w12, w12, #1
    cmp w12, w21
    b.lo 7b
    mov x0, x22
    bl _free
9:  add x26, x26, w24, uxtw
    add w20, w20, #1
    cmp w20, #PIC_N
    b.ne 6b
    MOV32 x0, 1500*48
    bl _malloc
    mov x26, x0
    bl _sky_stars
    mov w4, w0
    mov x3, x26
    mov x0, x25
    mov w1, w21
    mov w2, #PIC_N
    bl _gfx_set_sky
    mov x0, x26
    bl _free
    mov x0, x25
    bl _free
    LEAVE

; NORM v: v / length(v), as glam: v * (1 / sqrt(dot)). Clobbers s28-s31
.macro DOT3 r, a, b
    fmul v31.4s, \a\().4s, \b\().4s
    mov s30, v31.s[1]
    fadd \r, s31, s30
    mov s30, v31.s[2]
    fadd \r, \r, s30
.endm
.macro CROSS o, a, b                ; a.yzx * b.zxy - b.yzx * a.zxy
    ext v28.16b, \a\().16b, \a\().16b, #4
    mov v28.s[2], \a\().s[0]
    ext v29.16b, \b\().16b, \b\().16b, #4
    mov v29.s[2], \b\().s[0]
    ; v28 = a.yzx, v29 = b.yzx; zxy is yzx of yzx
    ext v30.16b, v29.16b, v29.16b, #4
    mov v30.s[2], v29.s[0]
    ext v31.16b, v28.16b, v28.16b, #4
    mov v31.s[2], v28.s[0]
    fmul v30.4s, v28.4s, v30.4s
    fmul v31.4s, v29.4s, v31.4s
    fsub \o\().4s, v30.4s, v31.4s
    mov \o\().s[3], wzr
.endm

; _sky_stars(x0 f32 out[1500][4][3]) -> w0 stars. hr/gfx/stars.rs star_triangles: corners 0..3 of each quad
FN _sky_stars
    ENTER 80
    mov x19, x0
    mov w20, #0
    mov w21, #1500
    mov x0, sp
    MOV32 x1, 10842
    bl _lr_seed
1:  mov x0, sp
    bl _lr_float
    fmov s8, s0
    mov x0, sp
    bl _lr_float
    fmov s9, s0
    mov x0, sp
    bl _lr_float
    fmov s10, s0
    mov x0, sp
    bl _lr_float
    fmov s1, #2.0
    fmov s2, #1.0
    fmul s8, s8, s1
    fsub s8, s8, s2
    fmul s9, s9, s1
    fsub s9, s9, s2
    fmul s10, s10, s1
    fsub s10, s10, s2
    FS s3, 0x3dcccccd               ; 0.1
    FS s4, 0x3e19999a               ; 0.15
    fmul s0, s0, s3
    fadd s11, s4, s0                ; size
    fmul s0, s8, s8
    fmul s3, s9, s9
    fadd s0, s0, s3
    fmul s3, s10, s10
    fadd s0, s0, s3
    FS s3, 0x3c23d70b               ; 0.010000001
    fcmp s0, s3
    b.ls 8f
    fcmp s0, s2
    b.ge 8f
    fsqrt s0, s0
    fdiv s0, s2, s0
    movi v12.4s, #0
    mov v12.s[0], v8.s[0]
    mov v12.s[1], v9.s[0]
    mov v12.s[2], v10.s[0]
    fmul v12.4s, v12.4s, v0.s[0]
    FS s1, 0x42c80000               ; 100
    fmul v12.4s, v12.4s, v1.s[0]    ; center
    str q12, [sp, #32]
    str s11, [sp, #48]
    mov x0, sp
    bl _lr_double
    MOV64 x9, 0x401921fb54442d18    ; TAU
    fmov d1, x9
    fmul d0, d0, d1
    fcvt s0, d0
    fneg s8, s0
    fmov s0, s8
    bl _sinf
    fmov s9, s0
    fmov s0, s8
    bl _cosf
    fmov s10, s0                    ; s9 sin, s10 cos
    ldr q12, [sp, #32]
    ldr s11, [sp, #48]
    DOT3 s0, v12, v12
    fsqrt s0, s0
    fmov s1, #1.0
    fdiv s0, s1, s0
    fmul v16.4s, v12.4s, v0.s[0]
    fneg v16.4s, v16.4s             ; forward
    movi v17.4s, #0
    mov v17.s[1], v1.s[0]           ; Y
    CROSS v18, v17, v16
    DOT3 s0, v18, v18
    fsqrt s0, s0
    fdiv s0, s1, s0
    fmul v18.4s, v18.4s, v0.s[0]    ; right. Never along Y with this seed: the test compares every star
    CROSS v19, v16, v18             ; up
    fmul v0.4s, v18.4s, v10.s[0]
    fmul v1.4s, v19.4s, v9.s[0]
    fadd v20.4s, v0.4s, v1.4s       ; r2
    fmul v0.4s, v19.4s, v10.s[0]
    fmul v1.4s, v18.4s, v9.s[0]
    fsub v21.4s, v0.4s, v1.4s       ; u2
    fmul v20.4s, v20.4s, v11.s[0]
    fmul v21.4s, v21.4s, v11.s[0]
    fadd v22.4s, v12.4s, v20.4s     ; + r
    fsub v23.4s, v12.4s, v20.4s     ; - r
    fsub v0.4s, v22.4s, v21.4s
    fadd v1.4s, v22.4s, v21.4s
    fadd v2.4s, v23.4s, v21.4s
    fsub v3.4s, v23.4s, v21.4s
.irp i, 0, 1, 2, 3
    str d\i, [x19], #8
    st1 {v\i\().s}[2], [x19], #4
.endr
    add w20, w20, #1
8:  subs w21, w21, #1
    b.ne 1b
    mov w0, w20
    LEAVE

; ---------------------------------------------------------------- the clock: hw/environment_timeline.rs

; Lease(x9 TR*, s0 x) -> s0. Clobbers s1-s7, s16-s23. TrackSampler's Easing::apply
Lease:
    ldp s16, s17, [x9, #TR_CX]
    ldr s18, [x9, #TR_CX+8]
    fmov s1, s0                     ; t
    FS s7, 0x3727c5ac               ; 1e-5
    fmov s19, #3.0
    fmov s20, #2.0
    fmov s21, #0.25
    fmul s22, s19, s16              ; 3 a
    fmul s23, s20, s17              ; 2 b
    mov w10, #4
.macro SAMPLE r, a, b, c
    fmul \r, \a, s1
    fadd \r, \r, \b
    fmul \r, \r, s1
    fadd \r, \r, \c
    fmul \r, \r, s1
.endm
1:  SAMPLE s2, s16, s17, s18
    fsub s2, s2, s0
    fabs s3, s2
    fcmp s3, s7
    b.mi 8f
    fmul s3, s22, s1
    fadd s3, s3, s23
    fmul s3, s3, s1
    fadd s3, s3, s18
    fcmp s3, s7
    b.mi 2f
    fdiv s2, s2, s3
    fmin s2, s2, s21
    fneg s4, s21
    fmax s2, s2, s4
    fsub s1, s1, s2
    subs w10, w10, #1
    b.ne 1b
2:  movi v4.2s, #0                  ; t0
    fmov s5, #1.0                   ; t1
3:  fcmp s4, s5
    b.pl 8f
    SAMPLE s2, s16, s17, s18
    fsub s2, s2, s0
    fabs s3, s2
    fcmp s3, s7
    b.mi 8f
    fcmp s2, #0.0
    fcsel s4, s1, s4, mi
    fcsel s5, s5, s1, mi
    fadd s1, s5, s4
    fdiv s1, s1, s20
    b 3b
8:  ldp s16, s17, [x9, #TR_CY]
    ldr s18, [x9, #TR_CY+8]
    SAMPLE s0, s16, s17, s18
    ret

; Lclock(x0 day time): the tracks at that time into now[]
Lclock:
    ADR x1, now_time
    ldr x2, [x1]
    cmp x2, x0
    b.ne 1f
    ret
1:  str x0, [x1]
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, tracks
    ADR x11, now
    mov w12, #NTRACKS
2:  ldr w13, [x9, #TR_N]
    ldrsw x14, [x9, #TR_PERIOD]
    sdiv x15, x0, x14               ; rem_euclid
    msub x15, x15, x14, x0
    add x16, x15, x14
    cmp x15, #0
    csel x15, x16, x15, lt          ; t
    add x1, x9, #TR_T
    add x2, x9, #TR_V
    sub w3, w13, #1                 ; the last keyframe
    ldr q0, [x2]
    cbz w3, 7f                      ; a single one is constant
    mov w4, #0
3:  ldrsw x5, [x1, w4, uxtw #2]
    cmp x15, x5
    b.lt 4f
    add w4, w4, #1
    cmp w4, w13
    b.ne 3b
    ldrsw x6, [x1, w3, uxtw #2]     ; from the last on into the next round
    ldr q0, [x2, w3, uxtw #4]
    ldrsw x5, [x1]
    add x5, x5, x14
    ldr q1, [x2]
    b 6f
4:  ldr q1, [x2, w4, uxtw #4]
    cbz w4, 5f
    sub w7, w4, #1
    ldrsw x6, [x1, w7, uxtw #2]
    ldr q0, [x2, w7, uxtw #4]
    b 6f
5:  ldrsw x6, [x1, w3, uxtw #2]     ; from the last of the round before
    sub x6, x6, x14
    ldr q0, [x2, w3, uxtw #4]
6:  ; q0 at x6 to q1 at x5
    cmp x15, x6
    b.le 7f
    ldr w7, [x9, #TR_EASE]
    cmp w7, #2
    b.eq 7f
    str q0, [sp, #-32]!
    str q1, [sp, #16]
    sub x7, x15, x6
    sub x8, x5, x6
    scvtf s0, x7
    scvtf s1, x8
    fdiv s0, s0, s1
    ldr w7, [x9, #TR_EASE]
    cbz w7, 61f
    bl Lease
61: fmov s4, s0
    ldr q1, [sp, #16]
    ldr q0, [sp], #32
    fsub v1.4s, v1.4s, v0.4s
    fmul v1.4s, v1.4s, v4.s[0]
    fadd v0.4s, v1.4s, v0.4s
7:  str q0, [x11], #16
    MOV32 x7, TR_SIZE
    add x9, x9, x7
    subs w12, w12, #1
    b.ne 2b
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- the sums

; LERPV o, a, b, t: a + (b - a) * t. o may be a. Clobbers v31
.macro LERPV o, a, b, t
    fsub v31.4s, \b\().4s, \a\().4s
    fmul v31.4s, v31.4s, \t\().s[0]
    fadd \o\().4s, v31.4s, \a\().4s
.endm
.macro LERPS o, a, b, t
    fsub s31, \b, \a
    fmul s31, s31, \t
    fadd \o, s31, \a
.endm
; GRAY o, s, brightness, factor: blend_to_gray, the fourth channel stays. Clobbers v28-v31
.macro GRAY o, s, br, fa
    fmul v30.4s, \s\().4s, v27.4s           ; v27 = c_gray
    mov s31, v30.s[1]
    fadd s29, s30, s31
    mov s31, v30.s[2]
    fadd s29, s29, s31
    fmul s29, s29, \br
    movi v31.4s, #0
    fmax s29, s29, s31
    fmov s31, #1.0
    fmin s29, s29, s31
    dup v29.4s, v29.s[0]
    mov v29.s[3], \s\().s[3]
    LERPV \o, \s, v29, \fa
.endm

; Lweather(x9 WX*, s26 level > 0): that weather over v16 sky, v17 fog, v18 cloud, v19 sky light, s20 its factor,
; s21 stars, v22 sunrise. Clobbers v0-v7, v28-v31
Lweather:
    ldp s4, s5, [x9, #WX_GRAYB]
    GRAY v0, v16, s4, v5
    LERPV v16, v16, v0, v26
    ldr q6, [x9, #WX_TINT]
    fmul v0.4s, v17.4s, v6.4s
    LERPV v17, v17, v0, v26
    ldp s4, s5, [x9, #WX_CLOUDB]
    GRAY v0, v18, s4, v5
    LERPV v18, v18, v0, v26
    ldr q7, [x9, #WX_NIGHT]
    fsub v31.4s, v7.4s, v19.4s
    fmul v31.4s, v31.4s, v7.s[3]
    fadd v0.4s, v31.4s, v19.4s
    LERPV v19, v19, v0, v26
    ldr s4, [x9, #WX_ALPHA]
    FS s5, 0x3e75c28f               ; 0.24
    LERPS s0, s20, s5, s4
    LERPS s20, s20, s0, s26
    movi v0.4s, #0
    LERPS s21, s21, s0, s26
    fmul v0.4s, v22.4s, v6.4s
    LERPV v22, v22, v0, v26
    ret

; LFOG: k = 1 / (end - start), and -start * k, for the shader's saturate(d * k + o)
.macro FOGK s, e, at
    fsub s30, \e, \s
    fmov s31, #1.0
    fdiv s30, s31, s30
    fnmul s31, \s, s30
    stp s30, s31, [x20, #\at]
.endm

FN _sky_eval
    ENTER 64
    mov x19, x0
    mov x20, x1
    ldr x0, [x19, #SI_TIME]
    bl Lclock
    ldr w9, [x19, #SI_DIM]
    cmp w9, #2
    csel w9, wzr, w9, hi            ; a dimension of a server: as the overworld
    mov w10, #DM_SIZE
    ADR x21, dims
    umaddl x21, w9, w10, x21
    ; hr/environment.rs sample: dimension, biomes, clock, weather
    ldr q16, [x19, #SI_BIOMESKY]
    ldr q0, [x21, #DM_SKY]
    cbz w9, 1f
    mov v16.16b, v0.16b             ; no biome of the others sets another sky (pack, worldgen/biome)
1:  ldr q17, [x19, #SI_BIOMEFOG]
    ldr q18, [x21, #DM_CLOUD]
    ldr q19, [x21, #DM_LIGHT]
    ldr s20, [x21, #DM_FACTOR]
    movi v21.4s, #0
    movi v22.4s, #0
    movi v23.4s, #0                 ; angles of sun, moon and stars, phase
    ldr w9, [x21, #DM_DAY]
    cbz w9, 2f
    ADR x9, now
    ldp q0, q1, [x9]                ; T_SKY, T_FOG
    fmul v16.4s, v16.4s, v0.4s
    fmul v17.4s, v17.4s, v1.4s
    ldp q0, q1, [x9, #32]           ; T_CLOUD, T_LIGHT
    fmul v18.4s, v18.4s, v0.4s
    fmul v19.4s, v19.4s, v1.4s
    ldr s0, [x9, #16*T_FACTOR]
    fmul s20, s20, s0
    ldr s0, [x9, #16*T_STARS]
    fmax s21, s21, s0
    ldr q22, [x9, #16*T_SUNRISE]
    ldr s23, [x9, #16*T_SUN]
    ldr s0, [x9, #16*T_MOON]
    mov v23.s[1], v0.s[0]
    ldr s0, [x9, #16*T_STARANGLE]
    mov v23.s[2], v0.s[0]
    ldr s0, [x9, #16*T_PHASE]
    mov v23.s[3], v0.s[0]
2:  movi v24.4s, #0                 ; rain, thunder as the view has them
    movi v25.4s, #0
    ldr w9, [x21, #DM_WEATHER]
    cbz w9, 4f
    ldp s24, s25, [x19, #SI_RAIN]
    ADR x9, c_gray
    ldr q27, [x9]
    fsub s26, s24, s25
    fcmp s26, #0.0
    b.le 3f
    ADR x9, wx
    bl Lweather
3:  fcmp s25, #0.0
    b.le 4f
    fmov s26, s25
    ADR x9, wx+WX_SIZE
    bl Lweather
4:  fmov s1, #1.0
    movi v0.4s, #0
    fmin s20, s20, s1
    fmax s20, s20, s0
    fmin s21, s21, s1
    fmax s21, s21, s0
    ldr s0, [x19, #SI_ENDLIGHT]     ; hc/world/end.rs end_flash_sky: a third under a boss's fog
    fmov s1, #3.0
    fdiv s1, s0, s1
    ldr w9, [x19, #SI_BOSSFOG]
    cmp w9, #0
    fcsel s0, s1, s0, ne
    fadd s20, s20, s0
    ldr w9, [x19, #SI_FLASH]
    cbz w9, 5f
    ADR x9, c_flash
    ldr q2, [x9]
    FS s3, 0x3e6147ae               ; 0.22
    LERPV v16, v16, v2, v3
    fmov s20, #1.0
5:  str q16, [x20, #SK_COLOR]
    mov s0, v23.s[3]
    fmov s1, #1.0
    fadd s0, s0, s1                 ; its layer: the sun comes first
    str s0, [x20, #SK_COLOR+12]
    str q22, [x20, #SK_SUNRISE]
    str q19, [x20, #SK_LIGHT]
    str s20, [x20, #SK_FACTOR]
    str s21, [x20, #SK_STARS]
    ldr q0, [x20, #SK_ANGLES]
    str q23, [x20, #SK_ANGLES]
    ldr q1, [x21, #DM_AMBIENT]
    str q1, [x20, #SK_AMBIENT]
    ldr s0, [x21, #DM_CLOUDY]
    str s0, [x20, #SK_CLOUDY]
    stp s24, s25, [sp]
    stp q17, q18, [sp, #16]

    str q18, [x20, #SK_CLOUD]       ; clouds.s shades the faces
    fmov s2, #1.0
    FS s5, 0x437f0000               ; 255
    ; hc/interface/frame_geometry.rs body_color: rain takes sun and moon away
    ldr s0, [sp]
    fsub s0, s2, s0
    movi v1.4s, #0
    fmax s0, s0, s1
    fmin s0, s0, s2
    fmul s0, s0, s5
    frinta s0, s0
    fdiv s0, s0, s5
    str s0, [x20, #SK_BODY]

    ; ------------------------------------------------ hr/fog.rs setup_fog
    ldr w22, [x19, #SI_FOGTYPE]
    ldr w23, [x19, #SI_DISTANCE]
    ldr w24, [x21, #DM_SKYBOX]
    ADR x9, c_255
    ldr q5, [x9]
    cmp w22, #FOG_LAVA
    b.eq 10f
    cmp w22, #FOG_POWDER
    b.eq 11f
    ldr q8, [x19, #SI_WATERFOG]
    cmp w22, #FOG_WATER
    b.eq 20f
    ldr q8, [sp, #16]
    cbnz w24, 14f
    cmp w23, #4
    b.lt 14f
    ; towards the sun the fog takes the sunrise's colour
    ldr s9, [x20, #SK_SUNRISE+12]
    fcmp s9, #0.0
    b.le 14f
    ldr s0, [x20, #SK_ANGLES]
    FS s1, 0x3c8efa35               ; to_radians
    fmul s0, s0, s1
    bl _sinf
    fmov s1, #1.0
    fmov s2, #-1.0
    fcmp s0, #0.0
    fcsel s1, s2, s1, gt
    ldr s0, [x19, #SI_FORWARDX]
    fmul s0, s0, s1
    fcmp s0, #0.0
    b.le 14f
    fmul s0, s0, s9
    ldr q8, [sp, #16]
    ldr q1, [x20, #SK_SUNRISE]
    LERPV v8, v8, v1, v0
    b 14f
10: ADR x9, c_lava
    b 12f
11: ADR x9, c_powder
12: ldr q8, [x9]
    fdiv v8.4s, v8.4s, v5.4s
    b 20f
14: str q8, [sp, #48]
    ldr q9, [x20, #SK_COLOR]
    ldp s0, s1, [sp]
    fmov s2, #1.0
    fmov s3, #0.5
    fcmp s0, #0.0
    b.le 15f
    fmul s4, s0, s3
    fsub s4, s2, s4
    FS s5, 0x3ecccccd               ; 0.4
    fmul s5, s0, s5
    fsub s5, s2, s5
    dup v4.4s, v4.s[0]
    mov v4.s[2], v5.s[0]
    fmul v9.4s, v9.4s, v4.4s
15: fcmp s1, #0.0
    b.le 16f
    fmul s4, s1, s3
    fsub s4, s2, s4
    fmul v9.4s, v9.4s, v4.s[0]
16: str q9, [sp, #16]
    scvtf s0, w23                   ; min(32, distance) / 32
    FS s1, 0x42000000
    fmin s0, s1, s0
    fdiv s0, s0, s1
    movi v3.4s, #0
    fmax s0, s0, s3
    fmin s0, s0, s2
    fmov s1, #0.75
    fmov s3, #0.25
    fmadd s0, s0, s1, s3            ; mul_add
    fmov s1, #0.25
    bl _powf
    fmov s1, #1.0
    fsub s0, s1, s0
    ldr q8, [sp, #48]
    ldr q9, [sp, #16]
    LERPV v8, v8, v9, v0
20: ; void darkness, blindness, the darkness effect
    fmov s2, #1.0
    FS s0, 0x42000000               ; 32
    ldr w9, [x19, #SI_FLAT]
    cmp w9, #0
    fcsel s0, s0, s2, eq
    ldr w9, [x19, #SI_MINY]
    scvtf s1, w9
    fadd s1, s0, s1
    ldr d3, [x19, #SI_CAMY]
    fcvt s3, d3
    fsub s1, s1, s3
    fdiv s1, s1, s0
    movi v3.4s, #0
    fmax s1, s1, s3
    fmin s1, s1, s2                 ; darkness
    ldr w25, [x19, #SI_BLIND]       ; ticks, -1 for ever, -2 none
    fmov s10, #20.0
    cmn w25, #2
    b.eq 22f
    tbnz w25, #31, 21f
    cmp w25, #20
    b.ge 21f
    scvtf s0, w25
    fdiv s0, s0, s10
    fmax s1, s1, s0
    b 23f
21: fmov s1, #1.0
    b 23f
22: ldr s0, [x19, #SI_DARK]         ; below 0: no such effect
    fcmp s0, #0.0
    b.lt 23f
    fmax s1, s1, s0
23: fcmp s1, #0.0
    b.le 24f
    cmp w22, #FOG_LAVA
    b.hs 24f
    fsub s0, s2, s1
    fmul s0, s0, s0
    fmul v8.4s, v8.4s, v0.s[0]
24: ldr s0, [x19, #SI_BOSS]
    fcmp s0, #0.0
    b.le 25f
    ADR x9, c_boss
    ldr q1, [x9]
    fmul v1.4s, v8.4s, v1.4s
    LERPV v8, v8, v1, v0
25: ; brighter by water vision or night vision
    ldr s11, [x19, #SI_VISION]
    ldr s0, [x19, #SI_NIGHT]
    cmp w22, #FOG_WATER
    fcsel s0, s11, s0, eq
    fcmeq v3.4s, v8.4s, #0.0
    mov v3.s[3], wzr
    umaxv s3, v3.4s
    fmov w9, s3
    cbnz w9, 26f
    mov v3.16b, v8.16b
    mov v3.s[3], wzr
    fmaxv s3, v3.4s
    fdiv s3, s2, s3
    fmul v3.4s, v8.4s, v3.s[0]
    LERPV v8, v8, v3, v0
26: mov v8.s[3], v2.s[0]
    str q8, [x20, #SK_FOG]

    ; distances: s12 start, s13 end, s14 sky, s15 clouds; s9 render distance
    lsl w9, w23, #4
    scvtf s9, w9
    ldr w26, [x19, #SI_BOSSFOG]
    cmp w22, #FOG_LAVA
    b.lo 32f
    ldr w9, [x19, #SI_SPECTATOR]
    cbz w9, 30f
    fmov s12, #-8.0
    fmov s13, #0.5
    fmul s13, s9, s13
    b 34f
30: movi v12.4s, #0
    fmov s13, #2.0
    cmp w22, #FOG_POWDER
    b.eq 34f
    fmov s13, #5.0
    ldr w9, [x19, #SI_FIRE]
    cbnz w9, 34f
    fmov s12, #0.25
    fmov s13, #1.0
    b 34f
32: cmn w25, #2
    b.eq 33f
    fmov s0, #5.0                   ; blindness_fog_distance, hr/pack_palette.rs
    fmov s13, s0
    tbnz w25, #31, 321f
    fsub s0, s0, s9
    scvtf s1, w25
    fdiv s1, s1, s10
    fmov s2, #1.0
    fmin s1, s1, s2
    fmul s0, s0, s1
    fadd s13, s9, s0
321:
    fmov s0, #0.25
    fmul s12, s13, s0
    FS s0, 0x3f4ccccd               ; 0.8
    fmul s14, s13, s0
    fmov s15, s14
    b 36f
33: ldr s0, [x19, #SI_DARK]
    fcmp s0, #0.0
    b.lt 35f
    fmov s1, #15.0                  ; darkness_fog_distance
    fsub s1, s1, s9
    fmul s1, s1, s0
    fadd s13, s9, s1
    fmov s0, #0.75
    fmul s12, s13, s0
34: fmov s14, s13
    fmov s15, s13
    b 36f
35: cmp w22, #FOG_WATER
    b.ne 351f
    fmov s12, #-8.0
    ldr s13, [x19, #SI_WATEREND]    ; 96 times the biome's share
    fmov s0, #0.25
    fmax s0, s11, s0
    fmul s13, s13, s0
    b 34b
351: ; the open air
    ldr s0, [x19, #SI_RAINFOG]
    ldp s1, s2, [x21, #DM_FOGSTART] ; start, end
    FS s3, 0xc3200000               ; -160
    fmul s3, s3, s0
    fadd s12, s1, s3
    FS s3, 0x42c00000               ; 96
    fmin s4, s2, s3
    FS s5, 0xc3800000               ; -256
    fmul s5, s5, s0
    fadd s5, s2, s5
    fmax s13, s4, s5
    FS s6, 0x44000000               ; 512
    fmin s14, s9, s6
    ldr w9, [x19, #SI_CLOUDRANGE]
    lsl w9, w9, #4
    scvtf s15, w9
    ldr s6, [x21, #DM_CLOUDEND]
    fmin s15, s15, s6
    cbz w26, 36f
    fmov s6, #10.0
    fmin s12, s12, s6
    fmin s13, s13, s3               ; boss_fog_distance 96
    fmov s14, s13
    fmov s15, s13
36: fmov s0, #10.0
    fdiv s0, s9, s0
    fmov s1, #4.0
    fmax s0, s0, s1
    FS s1, 0x42800000               ; 64
    fmin s0, s0, s1
    fsub s0, s9, s0
    add x9, x20, #SK_DIST
    stp s12, s13, [x9]
    stp s0, s9, [x9, #8]
    stp s14, s15, [x20, #SK_SKYEND]
    FOGK s12, s13, SK_FOGK
    FOGK s0, s9, SK_FOGK+8
    ldr w9, [x19, #SI_CARDINAL]     ; lighting.rs cardinal
    fmov s0, #0.5
    fmov s1, #1.0
    FS s2, 0x3f666666               ; 0.9
    cmp w9, #0
    fcsel s0, s0, s2, eq
    fcsel s1, s1, s2, eq
    mov v0.s[1], v1.s[0]
    str q0, [x20, #SK_FACES]

    ; ------------------------------------------------ what is drawn
    ; hr/fog.rs sky_pass_skipped
    mov w9, #0
    cmp w22, #FOG_LAVA
    b.hs 45f
    cmn w25, #2
    b.ne 45f
    ldr s0, [x19, #SI_DARK]
    fcmp s0, #0.0
    b.ge 45f
    cbnz w26, 45f
    cmp w24, #1
    b.eq 45f
    cmp w24, #2
    b.eq 44f
    mov w9, #DRAW_DISC|DRAW_BODY
    ldr s0, [x20, #SK_SUNRISE+12]   ; hr/terrain.wgsl sunrise_weight: not at 0.001 or less
    FS s1, 0x3a83126f
    fcmp s0, s1
    orr w10, w9, #DRAW_FAN
    csel w9, w10, w9, gt
    ldr s0, [x20, #SK_STARS]
    fcmp s0, #0.0
    orr w10, w9, #DRAW_STARS
    csel w9, w10, w9, gt
    ldr s0, [x20, #SK_BODY]
    fcmp s0, #0.0
    and w10, w9, #~DRAW_BODY
    csel w9, w9, w10, gt
    ; hc/interface/render_tick.rs dark_disc: below y 63, or below a flat world
    cmp w22, #FOG_WATER
    b.eq 45f
    ldr w10, [x19, #SI_FLAT]
    ldr w11, [x19, #SI_MINY]
    mov w12, #63
    cmp w10, #0
    csel w11, w12, w11, eq
    scvtf d0, w11
    ldr d1, [x19, #SI_CAMY]
    fcmp d1, d0
    orr w10, w9, #DRAW_DARK
    csel w9, w10, w9, mi
    b 45f
44: cmp w22, #FOG_WATER             ; the End: black behind six tiled pictures
    b.eq 45f
    mov w9, #DRAW_END
    ldr s0, [x19, #SI_ENDFLASH]     ; end_flash_geometry: over 1e-5, brightness and alpha in 255ths
    FS s1, 0x3727c5ac
    fcmp s0, s1
    b.le 45f
    mov w9, #DRAW_END|DRAW_FLASH
    fmov s1, #1.0
    fmin s0, s0, s1
    FS s1, 0x437f0000
    fmul s0, s0, s1
    fcvtzu w10, s0
    ucvtf s0, w10
    fdiv s0, s0, s1
    str s0, [x20, #SK_BODY]
45: ldr s0, [x20, #SK_CLOUD+12]     ; hr/clouds.rs visible: not without a 255th of alpha
    fmov s1, #1.0
    fmin s0, s0, s1
    FS s1, 0x437f0000
    fmul s0, s0, s1
    fcvtzs w11, s0
    ldr w10, [x19, #SI_NOCLOUDS]
    cmp w11, #0
    ccmp w10, #0, #0, gt
    b.ne 46f
    orr w9, w9, #DRAW_CLOUDS
46: str w9, [x20, #SK_DRAW]
    ldr q0, [x20, #SK_FOG]
    movi v1.4s, #0
    tst w9, #DRAW_END
    b.eq 47f
    mov v0.16b, v1.16b
47: str q0, [x20, #SK_CLEAR]
    mov x0, x20
    bl Lcelestial
    ldr w9, [x20, #SK_DRAW]
    tst w9, #DRAW_FLASH
    b.eq 48f
    mov x0, x19
    mov x1, x20
    bl Lflashturn
48:
    mov x0, x19
    mov x1, x20
    bl Llightmap
    LEAVE

; Lcelestial(x0 SK*): the turns of sun, moon and stars and the fan of the sunrise, from SK_ANGLES and SK_SUNRISE
Lcelestial:
    ENTER
    mov x20, x0
    ; hc/interface/frame_geometry.rs frame(): rotation_y(-90) * rotation_x(angle)
    FS s0, 0xbfc90fdb
    bl _sinf
    fmov s10, s0
    FS s0, 0xbfc90fdb
    bl _cosf
    fmov s11, s0
    add x21, x20, #SK_TURN
    add x22, x20, #SK_ANGLES
    mov w23, #0
1:  ldr s0, [x22, w23, uxtw #2]
    FS s1, 0x3c8efa35
    fmul s8, s0, s1
    fmov s0, s8
    bl _sinf
    fmov s9, s0
    cbnz w23, 2f
    fmov s12, s0
2:  fmov s0, s8
    bl _cosf
    fneg s1, s10
    movi v5.4s, #0
    stp s11, s5, [x21]
    stp s1, s5, [x21, #8]
    fmul s2, s10, s9
    fmul s3, s11, s9
    stp s2, s0, [x21, #16]
    stp s3, s5, [x21, #24]
    fmul s2, s10, s0
    fmul s3, s11, s0
    fneg s4, s9
    stp s2, s4, [x21, #32]
    stp s3, s5, [x21, #40]
    fmov s1, #1.0
    stp wzr, wzr, [x21, #48]
    str wzr, [x21, #56]
    str s1, [x21, #60]
    add x21, x21, #64
    add w23, w23, #1
    cmp w23, #3
    b.ne 1b
    ; hr/gfx/sunrise_fan.rs vertices
    ldr w9, [x20, #SK_DRAW]
    tbz w9, #DRAW_FAN_BIT, 9f
    movi v0.4s, #0
    FS s1, 0x43340000               ; 180
    fcmp s12, #0.0
    fcsel s0, s1, s0, mi
    FS s1, 0x42b40000               ; 90
    fadd s0, s0, s1
    FS s1, 0x3c8efa35
    fmul s8, s0, s1
    fmov s0, s8
    bl _sinf
    fmov s9, s0
    fmov s0, s8
    bl _cosf
    fmov s10, s0                    ; s9 sin, s10 cos
    add x21, x20, #SK_FAN
    FS s1, 0xc2c80000               ; -100
    FS s2, 0x42c80000
    fmul s1, s1, s9
    fmul s2, s2, s10
    fmov s3, #1.0
    movi v4.4s, #0
    fneg s5, s4
    stp s1, s5, [x21]               ; rotate_x90: x, -z, y
    stp s2, s3, [x21, #8]
    add x21, x21, #16
    ADR x22, rimsc
    ldr s16, [x20, #SK_SUNRISE+12]
    FS s17, 0x42f00000              ; 120
    FS s18, 0x42200000              ; 40
    mov w23, #16
3:  ldp s0, s1, [x22], #8
    fmul s2, s0, s17                ; l
    fmul s3, s1, s17
    fneg s4, s1
    fmul s4, s4, s18
    fmul s4, s4, s16
    fmul s5, s2, s10
    fmul s6, s3, s9
    fsub s5, s5, s6                 ; x
    fmul s6, s2, s9
    fmul s7, s3, s10
    fadd s6, s6, s7                 ; y
    fneg s4, s4
    stp s5, s4, [x21]
    movi v7.4s, #0
    stp s6, s7, [x21, #8]
    add x21, x21, #16
    subs w23, w23, #1
    b.ne 3b
9:  LEAVE

; Lflashturn(x0 SI*, x1 SK*): hc/world/end.rs flash_pose, rotation_y(180 - y) * rotation_x(-90 - x), for a quad at 100
Lflashturn:
    ENTER
    mov x19, x0
    add x20, x1, #SK_FLASHTURN
    ldp s0, s1, [x19, #SI_ENDX]
    FS s2, 0xc2b40000               ; -90
    fsub s0, s2, s0
    FS s2, 0x43340000               ; 180
    fsub s1, s2, s1
    FS s2, 0x3c8efa35               ; to_radians
    fmul s8, s0, s2
    fmul s9, s1, s2
    fmov s0, s8
    bl _sinf
    fmov s10, s0
    fmov s0, s8
    bl _cosf
    fmov s11, s0
    fmov s0, s9
    bl _sinf
    fmov s12, s0
    fmov s0, s9
    bl _cosf                        ; s0 cos y, s12 sin y, s11 cos x, s10 sin x
    fneg s1, s12
    str s0, [x20]
    str wzr, [x20, #4]
    str s1, [x20, #8]
    str wzr, [x20, #12]
    fmul s1, s12, s10
    fmul s2, s0, s10
    stp s1, s11, [x20, #16]
    str s2, [x20, #24]
    str wzr, [x20, #28]
    fmul s1, s12, s11
    fmul s2, s0, s11
    fneg s3, s10
    stp s1, s3, [x20, #32]
    str s2, [x20, #40]
    str wzr, [x20, #44]
    fmov s1, #1.0
    stp xzr, xzr, [x20, #48]
    str s1, [x20, #60]
    LEAVE

; _sky_endflash(EF*, i64 the End's clock) -> 1 when a flash starts: hc/world/end.rs EndFlash::tick, started_this_tick
FN _sky_endflash
    ENTER LR_SIZE
    mov x19, x0
    mov x9, #600
    sdiv x10, x1, x9
    msub x21, x10, x9, x1
    tbz x21, #63, 1f                ; div_euclid, rem_euclid
    add x21, x21, x9
    sub x10, x10, #1
1:  ldr w11, [x19, #EF_KNOWN]
    ldr x12, [x19, #EF_SEED]
    cmp w11, #1
    ccmp x12, x10, #0, eq
    b.eq 2f
    mov w11, #1
    str x10, [x19, #EF_SEED]
    str w11, [x19, #EF_KNOWN]
    mov x0, sp
    mov x1, x10
    bl _lr_seed
    mov x0, sp
    bl _lr_float
    mov x0, sp
    mov w1, #201                    ; 0 to 200
    bl _lr_bound
    str w0, [x19, #EF_OFFSET]
    mov x0, sp
    mov w1, #281                    ; 100 to min(380, 600 - offset), which is 380
    bl _lr_bound
    add w0, w0, #100
    str w0, [x19, #EF_DURATION]
    mov x0, sp
    bl _lr_float
    FS s1, 0x428c0000               ; 70
    fmul s0, s0, s1
    FS s1, 0x42700000               ; 60
    fsub s0, s0, s1
    str s0, [x19, #EF_X]
    mov x0, sp
    bl _lr_float
    FS s1, 0x43b40000               ; 360
    fmul s0, s0, s1
    FS s1, 0x43340000               ; 180
    fsub s0, s0, s1
    str s0, [x19, #EF_Y]
2:  ldr w9, [x19, #EF_NOW]
    str w9, [x19, #EF_OLD]
    movi v0.4s, #0
    ldp w9, w10, [x19, #EF_OFFSET]
    subs w9, w21, w9
    b.lt 3f
    cmp w9, w10
    b.gt 3f
    scvtf s0, w9
    FS s1, 0x40490fdb               ; PI
    fmul s0, s0, s1
    scvtf s1, w10
    fdiv s0, s0, s1
    bl _sinf
3:  str s0, [x19, #EF_NOW]
    ldr s1, [x19, #EF_OLD]
    fcmp s0, #0.0
    cset w0, gt
    fcmp s1, #0.0
    csel w0, w0, wzr, le
    LEAVE

; Lendplace(x0 EF*, x1 eye) -> d0-d2: ten blocks towards the flash. hr/sound_engine.rs directional_position
Lendplace:
    ENTER
    mov x19, x0
    mov x20, x1
    FS s2, 0x3c8efa35
    ldp s0, s1, [x19, #EF_X]
    fnmul s8, s0, s2                ; x
    fnmul s9, s1, s2
    FS s2, 0x40490fdb
    fsub s9, s9, s2                 ; y
    fcvt d0, s8
    bl _jm_cos
    fneg s10, s0
    fcvt d0, s8
    bl _jm_sin
    fmov s11, s0
    fcvt d0, s9
    bl _jm_sin
    fmul s12, s0, s10
    fcvt d0, s9
    bl _jm_cos
    fmul s2, s0, s10
    fmov d5, #10.0
    ldp d3, d4, [x20]
    ldr d6, [x20, #16]
    fcvt d0, s12
    fcvt d1, s11
    fcvt d2, s2
    fmul d0, d0, d5
    fmul d1, d1, d5
    fmul d2, d2, d5
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d6
    LEAVE

; Lend_tick(x0 the End's clock, x1 eye): hc/world/end.rs tick_end_flash. Its sound comes 30 ticks after it starts and
; stays where the flash is, seen from the ear.
Lend_tick:
    ENTER
    mov x20, x1
    mov x1, x0
    ADR x19, ef
    mov x0, x19
    bl _sky_endflash
    ADR x21, efwait
    ADR x22, efsound
    mov w23, w0
    ldr w9, [x21]
    cbz w9, 1f
    subs w9, w9, #1
    str w9, [x21]
    b.ne 2f
    CSTR x0, "minecraft:weather.end_flash"
    bl _se_find
    tbnz w0, #31, 2f
    mov w24, w0
    mov x0, x19
    mov x1, x20
    bl Lendplace
    mov w0, w24
    mov w1, #CAT_WEATHER
    fmov s3, #1.0
    fmov s4, #1.0
    mov w2, #SEF_FLAT
    bl _se_start
    str w0, [x22]
    b 2f
1:  ldr w24, [x22]
    cbz w24, 2f
    mov w0, w24
    bl _se_playing
    cbnz w0, 11f
    str wzr, [x22]
    b 2f
11: mov x0, x19
    mov x1, x20
    bl Lendplace
    mov w0, w24
    bl _se_move
2:  cbz w23, 9f
    mov w9, #30
    str w9, [x21]
9:  LEAVE

; Llightmap(x0 SI*, x1 SK*): hr/gfx.rs vanilla_lightmap_pixels and lightmap_table, 16 rows of sky by 16 of block light
Llightmap:
    ; unchanged inputs, unchanged table
    ldr q0, [x1, #SK_AMBIENT]
    ldr q1, [x1, #SK_LIGHT]
    ldr s2, [x1, #SK_FACTOR]
    mov v1.s[3], v2.s[0]
    ldp s2, s3, [x0, #SI_GAMMA]     ; gamma, darkness
    mov v2.s[1], v3.s[0]
    ldp s3, s4, [x0, #SI_LIGHTNIGHT] ; night vision, flicker
    mov v2.s[2], v3.s[0]
    mov v2.s[3], v4.s[0]
    ldr s3, [x0, #SI_BOSS]
    mov v0.s[3], v3.s[0]
    ADR x9, lmkey
    ldp q4, q5, [x9]
    ldr q6, [x9, #32]
    ldr x10, [x9, #48]
    cmeq v4.4s, v4.4s, v0.4s
    cmeq v5.4s, v5.4s, v1.4s
    cmeq v6.4s, v6.4s, v2.4s
    and v4.16b, v4.16b, v5.16b
    and v4.16b, v4.16b, v6.16b
    uminv s4, v4.4s
    fmov w11, s4
    ADR x12, lmvalid
    ldr w13, [x12]
    cmp x10, x1
    csel w11, w11, wzr, eq
    cmp w11, #0
    ccmp w13, #0, #4, ne
    b.eq 1f
    ret
1:  stp q0, q1, [x9]
    str q2, [x9, #32]
    str x1, [x9, #48]
    mov w13, #1
    str w13, [x12]
    stp d8, d9, [sp, #-32]!
    stp d10, d11, [sp, #16]
    ; v16 ambient, v17 sky light, s18 factor, s19 gamma, s20 darkness, s21 night, s22 flicker, s23 boss
    ldr q16, [x1, #SK_AMBIENT]
    ldr q17, [x1, #SK_LIGHT]
    ldr s18, [x1, #SK_FACTOR]
    fmov s19, s2
    mov s20, v2.s[1]
    mov s21, v2.s[2]
    mov s22, v2.s[3]
    fmov s23, s3
    dup v20.4s, v20.s[0]
    FS s0, 0x3f19999a               ; 0.6: night_vision_color #999999
    fmul s0, s0, s21
    dup v0.4s, v0.s[0]
    fmax v16.4s, v16.4s, v0.4s
    FS s0, 0x3fb33333               ; 1.4
    fadd s22, s0, s22
    fmov v30.4s, #1.0
    movi v31.4s, #0
    ADR x9, c_boss
    ldr q29, [x9]
    ADR x9, c_255
    ldr q28, [x9]
    FS s27, 0x358637bd              ; 1e-6
    fsub s26, s30, s23              ; 1 - boss
    fsub s25, s30, s19              ; 1 - gamma
    add x10, x1, #SK_LIGHTMAP
    ADR x11, bright
    ADR x12, blocklight
    mov w13, #0
2:  ldr s0, [x11, w13, uxtw #2]
    fmul s0, s0, s18
    fmul v0.4s, v17.4s, v0.s[0]
    fadd v7.4s, v16.4s, v0.4s       ; the row's sky part
    mov w14, #0
3:  ldr s0, [x11, w14, uxtw #2]
    fmul s0, s0, s22
    ldr q1, [x12, w14, uxtw #4]
    fmul v1.4s, v1.4s, v0.s[0]
    fadd v0.4s, v7.4s, v1.4s
    fmul v1.4s, v0.4s, v29.4s       ; lerp towards the boss's colour
    fmul v0.4s, v0.4s, v26.s[0]
    fmul v1.4s, v1.4s, v23.s[0]
    fadd v0.4s, v0.4s, v1.4s
    fsub v0.4s, v0.4s, v20.4s
    fmax v0.4s, v0.4s, v31.4s
    fmin v0.4s, v0.4s, v30.4s
    mov v0.s[3], wzr
    fmaxv s1, v0.4s
    fmax s1, s1, s27
    fsub s2, s30, s1
    fmul s2, s2, s2
    fmul s2, s2, s2
    fsub s2, s30, s2
    fdiv s2, s2, s1
    fmul v2.4s, v0.4s, v2.s[0]
    fmul v0.4s, v0.4s, v25.s[0]
    fmul v2.4s, v2.4s, v19.s[0]
    fadd v0.4s, v0.4s, v2.4s
    mov v0.s[3], v30.s[0]
    fmul v0.4s, v0.4s, v28.4s
    fcvtzu v0.4s, v0.4s
    xtn v0.4h, v0.4s
    uqxtn v0.8b, v0.8h
    str s0, [x10], #4
    add w14, w14, #1
    cmp w14, #16
    b.ne 3b
    add w13, w13, #1
    cmp w13, #16
    b.ne 2b
    ldp d10, d11, [sp, #16]
    ldp d8, d9, [sp], #32
    ret

; ---------------------------------------------------------------- a frame

; Lfluid(w0 x, w1 y, w2 z) -> w0 fluid 0..2 (3: powder snow), d0 its surface: hr/fog.rs camera_fluid_height
Lfluid:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    bl _world_get_block
    STATEREC 22, 0, 9
    ldrb w23, [x22, #ST_FLUID]
    cbnz w23, 1f
    ldrh w9, [x22, #ST_BLOCK]
    ADR x10, snow
    ldr w10, [x10]
    cmp w9, w10
    mov w0, #3
    csel w0, w0, wzr, eq
    LEAVE
1:  ldrb w24, [x22, #ST_FLEVEL]
    mov w0, w19
    add w1, w20, #1
    mov w2, w21
    bl _world_get_block
    STATEREC 22, 0, 9
    ldrb w9, [x22, #ST_FLUID]
    ldrb w10, [x22, #ST_STURDY]
    fmov d0, #1.0
    cmp w9, w23
    b.eq 2f
    cmp w24, #8                     ; a source, not falling
    b.ne 3f
    tbnz w10, #0, 2f
3:  and w9, w24, #0x7f
    scvtf d0, w9
    fmov d1, #9.0
    fdiv d0, d0, d1
2:  scvtf d1, w20
    fadd d0, d0, d1
    mov w0, w23
    LEAVE

; Lfogtype(x0 const f64 eye[3], x1 SI*, s0 yaw, s1 pitch, s2, s3 half width and height of the near plane)
; -> w0 FOG_*, SI_FORWARDX
; hr/fog.rs camera_fog_type, hr/camera.rs near_plane
Lfogtype:
    ENTER 64
    mov x19, x0
    mov x20, x1
    fcvt d14, s2
    fcvt d15, s3
    MOV64 x9, 0x3f91df46a2529d39    ; f64 to_radians
    fmov d2, x9
    fcvt d0, s0
    fcvt d1, s1
    fmul d8, d0, d2
    fmul d9, d1, d2
    fmov d0, d8
    bl _sin
    fmov d10, d0                    ; sin, cos yaw
    fmov d0, d8
    bl _cos
    fmov d11, d0
    fmov d0, d9
    bl _sin
    fmov d12, d0                    ; sin, cos pitch
    fmov d0, d9
    bl _cos
    fmov d13, d0
    fnmul d0, d10, d13
    fcvt s0, d0
    str s0, [x20, #SI_FORWARDX]
    ; the eye itself: only water
    ldp d0, d1, [x19]
    ldr d2, [x19, #16]
    fcvtms w0, d0
    fcvtms w1, d1
    fcvtms w2, d2
    bl Lfluid
    cmp w0, #1
    b.ne 1f
    ldr d1, [x19, #8]
    fcmp d1, d0
    b.mi 8f
1:  ; the near plane's middle and corners: lava, powder snow
    fmov d8, d15
    fmov d9, d14
    MOV32 w9, 0x3d4ccccd            ; 0.05
    fmov s0, w9
    fcvt d14, s0
    ADR x21, corners
    mov w22, #5
2:  ldp s0, s1, [x21], #8
    fcvt d0, s0
    fcvt d1, s1
    fmul d0, d0, d8                 ; up
    fmul d1, d1, d9                 ; left
    ; forward (-sy cp, -sp, cy cp)   up (-sy sp, cp, cy sp)   left (cy, 0, sy)
    fmul d2, d14, d13
    fmul d3, d0, d12
    fadd d2, d2, d3                 ; along the look, level
    fmul d3, d1, d11
    fmsub d3, d2, d10, d3
    fmul d4, d1, d10
    fmadd d4, d2, d11, d4
    fmul d5, d0, d13
    fmsub d5, d14, d12, d5
    ldp d6, d7, [x19]
    ldr d16, [x19, #16]
    fadd d3, d3, d6
    fadd d5, d5, d7
    fadd d4, d4, d16
    str d5, [sp]
    fcvtms w0, d3
    fcvtms w1, d5
    fcvtms w2, d4
    bl Lfluid
    cmp w0, #3
    b.eq 7f
    cmp w0, #2
    b.ne 3f
    ldr d1, [sp]
    fcmp d1, d0
    b.ls 6f
3:  subs w22, w22, #1
    b.ne 2b
    mov w0, #FOG_AIR
    LEAVE
6:  mov w0, #FOG_LAVA
    LEAVE
7:  mov w0, #FOG_POWDER
    LEAVE
8:  mov w0, #FOG_WATER
    LEAVE

; Loptions: what the player set, once a tick
Loptions:
    ENTER
    ADR x19, st
    CSTR x0, "gamma"
    bl _cl_opt_d
    fcvt s0, d0
    str s0, [x19, #ST2_GAMMA]
    CSTR x0, "darknessEffectScale"
    bl _cl_opt_d
    fcvt s0, d0
    str s0, [x19, #ST2_DARKSCALE]
    CSTR x0, "hideLightningFlashes"
    bl _cl_opt_i
    str w0, [x19, #ST2_NOFLASH]
    CSTR x0, "renderClouds"         ; "false" is the first of its names
    bl _cl_opt_i
    cmp w0, #0
    cset w0, eq
    str w0, [x19, #ST2_NOCLOUDS]
    CSTR x0, "renderClouds"
    bl _cl_opt_i
    cmp w0, #1                      ; "fast"
    cset w0, eq
    str w0, [x19, #ST2_FAST]
    CSTR x0, "cloudRange"
    bl _cl_opt_i
    ADR x9, si
    str w0, [x9, #SI_CLOUDRANGE]
    LEAVE

; Ltick(x0 LVL*, x1 eye, w2 spectator): one step of what eases. si has fog type and darkness' ticks
; x20 = st in all of it
Lsky_tick:
    ENTER 16
    mov x19, x0
    mov x21, x1
    mov w22, w2
    ADR x20, st
    ; the levels of the weather before and now
    ldr s0, [x20, #ST2_RAIN+4]
    ldr s1, [x19, #LVL_RAIN]
    ldr s2, [x20, #ST2_THUNDER+4]
    ldr s3, [x19, #LVL_THUNDER]
    ldr w9, [x20, #ST2_READY]
    cmp w9, #0
    fcsel s0, s1, s0, eq
    fcsel s2, s3, s2, eq
    stp s0, s1, [x20, #ST2_RAIN]
    stp s2, s3, [x20, #ST2_THUNDER]
    mov w9, #1
    str w9, [x20, #ST2_READY]
    ; hr/fog.rs tick_flicker
    ADR x23, flickrng
    mov x0, x23
    bl _lr_float
    fmov s8, s0
    mov x0, x23
    bl _lr_float
    fmov s9, s0
    mov x0, x23
    bl _lr_float
    fmov s10, s0
    mov x0, x23
    bl _lr_float
    fsub s8, s8, s9
    fmul s8, s8, s10
    fmul s8, s8, s0
    FS s1, 0x3dcccccd               ; 0.1
    fmul s8, s8, s1
    ldr s0, [x20, #ST2_FLICKER]
    fadd s0, s0, s8
    FS s1, 0x3f666666               ; 0.9
    fmul s0, s0, s1
    str s0, [x20, #ST2_FLICKER]
    ; FogState::tick: water vision
    ADR x24, si
    ldr w10, [x20, #ST2_VISION]
    mov w11, #10
    cmp w22, #0
    csinc w12, w11, wzr, ne
    add w12, w10, w12
    mov w13, #600
    cmp w12, w13
    csel w12, w12, w13, lo
    subs w10, w10, w11
    csel w10, w10, wzr, hs
    ldr w9, [x24, #SI_FOGTYPE]
    cmp w9, #FOG_WATER
    csel w10, w12, w10, eq
    str w10, [x20, #ST2_VISION]
    ; update_rain_fog: towards the rain where the sky reaches the eye, half of it where none falls
    ldp d0, d1, [x21]
    ldr d2, [x21, #16]
    fcvtms w0, d0
    fcvtms w1, d1
    fcvtms w2, d2
    stp w0, w2, [sp]
    bl _world_get_light
    ubfx w9, w0, #4, #4
    ucvtf s0, w9
    fmov s1, #8.0
    fsub s0, s0, s1
    fmov s1, #7.0
    fdiv s0, s0, s1
    movi v1.4s, #0
    fmax s0, s0, s1
    fmov s1, #1.0
    fmin s8, s0, s1
    ldp w22, w23, [sp]
    asr w0, w22, #4
    asr w1, w23, #4
    bl _world_get_chunk
    mov w9, #1
    cbz x0, 1f
    and w10, w22, #15
    bfi w10, w23, #4, #4
    add x0, x0, #CH_BIOME
    ldrb w10, [x0, w10, uxtw]
    ADR x11, rains
    ldrb w9, [x11, w10, uxtw]
1:  ldr s0, [x20, #ST2_RAIN+4]
    fmul s0, s0, s8
    fmov s1, #1.0
    fmov s2, #0.5
    cmp w9, #0
    fcsel s1, s1, s2, ne
    fmul s0, s0, s1
    ldr s1, [x20, #ST2_RAINFOG]
    fsub s0, s0, s1
    FS s2, 0x3e4ccccd               ; 0.2
    fmul s0, s0, s2
    fadd s0, s0, s1
    str s0, [x20, #ST2_RAINFOG]
    ; hc/blocks/sculk.rs darkness_blend_tick
    ldr s0, [x20, #ST2_DARK+4]
    movi v1.4s, #0
    ldr w9, [x24, #SI_DARKTICKS]
    cmn w9, #2
    b.eq 2f
    movi v2.4s, #0
    fmov s3, #1.0
    cmp w9, #22                     ; ends within 22 ticks. -1 never does
    ccmp w9, #0, #8, le             ; N set when it is longer
    fcsel s2, s3, s2, mi
    fsub s2, s2, s0
    fmov s4, #22.0
    fdiv s3, s3, s4
    fneg s4, s3
    fmax s2, s2, s4
    fmin s2, s2, s3
    fadd s1, s0, s2
2:  stp s0, s1, [x20, #ST2_DARK]
    ADR x9, _sky_flash              ; what this tick shows, then one less
    ldr w10, [x9]
    str w10, [x20, #ST2_FLASH]
    subs w10, w10, #1
    csel w10, w10, wzr, ge
    str w10, [x9]
    LEAVE

; Lnightscale(w0 ticks, s0 partial) -> s0: hc/blocks/sculk.rs night_vision_scale
Lnightscale:
    cmp w0, #200
    b.hi 1f                         ; -1 too
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    scvtf s1, w0
    fsub s0, s1, s0
    FS s1, 0x40490fdb               ; PI
    fmul s0, s0, s1
    FS s1, 0x3e4ccccd               ; 0.2
    fmul s0, s0, s1
    bl _sinf
    FS s1, 0x3e99999a               ; 0.3
    fmul s0, s0, s1
    FS s1, 0x3f333333               ; 0.7
    fadd s0, s1, s0
    ldp x29, x30, [sp], #16
    ret
1:  fmov s0, #1.0
    ret

FN _sky_far
    ADR x9, si
    ldr w9, [x9, #SI_CLOUDRANGE]
    cmp w9, #0
    mov w10, #128                   ; before the first frame: the option's default
    csel w9, w9, w10, ne
    lsl w9, w9, #4
    lsl w0, w0, #6
    cmp w0, w9
    csel w0, w0, w9, gt
    scvtf s0, w0
    ret

FN _sky_frame
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    mov w23, w4
    fmov s8, s1
    ADR x24, si
    ADR x25, st
    str s0, [x19, #FP_TIME]
    str w23, [x24, #SI_DISTANCE]
    ldr w9, [x21, #LVL_DIM]
    str w9, [x24, #SI_DIM]
    ldr w9, [x21, #LVL_FLAGS]
    ubfx w9, w9, #3, #1
    str w9, [x24, #SI_CARDINAL]
    ldr x9, [x21, #LVL_DAYTIME]
    str x9, [x24, #SI_TIME]
    ldr w9, [x21, #LVL_MINY]
    str w9, [x24, #SI_MINY]
    ldr d0, [x19, #FP_CAMY]
    str d0, [x24, #SI_CAMY]
    ldr w9, [x25, #ST2_READY]
    cbnz w9, 1f
    bl Loptions
    sub w9, w22, #1
    str w9, [x25, #ST2_TICK]
1:  ; effects: how long each lasts, -2 without it
    mov w9, #-2
    mov w10, #-2
    mov w11, #-2
    mov w12, #-2
    mov w13, #-2
    ADR x14, _sv_vit
    ldr w15, [x14, #VT_NEFF]
    add x14, x14, #VT_EFF
    ADR x17, ids
    ldp w1, w2, [x17]
    ldp w3, w4, [x17, #8]
    ldr w5, [x17, #16]
2:  cbz w15, 3f
    ldr w6, [x14, #EI_ID]
    ldr w7, [x14, #EI_DUR]
    add x14, x14, #EI_SIZE
    sub w15, w15, #1
    cmp w6, w1
    csel w9, w7, w9, eq
    cmp w6, w2
    csel w10, w7, w10, eq
    cmp w6, w3
    csel w11, w7, w11, eq
    cmp w6, w4
    csel w12, w7, w12, eq
    cmp w6, w5
    csel w13, w7, w13, eq
    b 2b
3:  str w9, [x24, #SI_BLIND]
    str w10, [x24, #SI_DARKTICKS]
    mov w26, w11
    mov w27, w12
    cmn w13, #2
    cset w9, ne
    str w9, [x24, #SI_FIRE]
    ldr w9, [x20, #PL_MODE]
    cmp w9, #3                      ; spectator
    cset w28, eq
    str w28, [x24, #SI_SPECTATOR]
    ; where the eye is
    ldp s0, s1, [x20, #PL_YAW]
    ldp q3, q4, [x19, #FP_VIEWPROJ] ; its first two rows are the view's times 1 / tan of half the angles
    ldr q5, [x19, #FP_VIEWPROJ+32]
    fmul v3.4s, v3.4s, v3.4s
    fmla v3.4s, v4.4s, v4.4s
    fmla v3.4s, v5.4s, v5.4s
    fsqrt v3.4s, v3.4s
    FS s4, 0x3d4ccccd               ; 0.05
    dup v4.4s, v4.s[0]
    fdiv v3.4s, v4.4s, v3.4s
    fmov s2, s3
    mov s3, v3.s[1]
    add x0, x19, #FP_CAMX
    mov x1, x24
    bl Lfogtype
    str w0, [x24, #SI_FOGTYPE]
    ; ticks since the last frame
    ldr w9, [x25, #ST2_TICK]
    sub w23, w22, w9
    str w22, [x25, #ST2_TICK]
    cbz w23, 5f
    ldr w9, [x21, #LVL_DIM]
    cmp w9, #2
    b.ne 31f
    ; the End's clock: a server sends it as the day time, our own worlds keep it apart from the overworld's
    ldr x0, [x21, #LVL_DAYTIME]
    ADR x9, _rm_active
    ldr w9, [x9]
    cbnz w9, 30f
    bl _gc_end_clock
30: str x0, [sp]
    ADR x9, efclock
    ldr x10, [x9]
    str x0, [x9]
    str x10, [sp, #8]
31: cmp w23, #10
    mov w9, #10
    csel w23, w23, w9, lo
    bl Loptions
4:  mov x0, x21
    add x1, x19, #FP_CAMX
    mov w2, w28
    bl Lsky_tick
    ldr w9, [x21, #LVL_DIM]
    cmp w9, #2
    b.ne 41f
    ldp x0, x9, [sp]                ; several ticks in a frame: one after the other, unless the clock stands
    sub x10, x0, w23, uxtw
    add x10, x10, #1
    cmp x9, x10
    csel x10, x9, x10, gt
    cmp x10, x0
    csel x0, x10, x0, lt
    add x1, x19, #FP_CAMX
    bl Lend_tick
41:
    subs w23, w23, #1
    b.ne 4b
5:  ; the biomes' colours, when the eye moved. biomecol.s keeps a water vision of its own, which nobody ticks: so its
    ; water colour is the biome's and its distance a quarter of the full one
    ADR x9, camkey
    ldp x10, x11, [x19, #FP_CAMX]
    ldr x12, [x19, #FP_CAMZ]
    ldp x13, x14, [x9]
    ldp x15, x16, [x9, #16]
    cmp x10, x13
    ccmp x11, x14, #0, eq
    ccmp x12, x15, #0, eq
    ccmp x16, x22, #0, eq
    b.eq 6f
    stp x10, x11, [x9]
    stp x12, x22, [x9, #16]
    add x0, x19, #FP_CAMX
    ADR x1, bcout
    bl _bc_camera
    ADR x9, bcout
    ldp q0, q1, [x9]
    ldr q2, [x9, #32]
    str q0, [x24, #SI_BIOMESKY]
    str q1, [x24, #SI_BIOMEFOG]
    str q2, [x24, #SI_WATERFOG]
    mov s3, v2.s[3]
    fmov s4, #4.0
    fmul s3, s3, s4
    str s3, [x24, #SI_WATEREND]
6:  ; hr/world.rs Weather::levels
    ldp s0, s1, [x25, #ST2_RAIN]
    LERPS s0, s0, s1, s8
    ldp s1, s2, [x25, #ST2_THUNDER]
    LERPS s1, s1, s2, s8
    fmul s1, s1, s0
    stp s0, s1, [x24, #SI_RAIN]
    ldr s0, [x25, #ST2_RAINFOG]
    str s0, [x24, #SI_RAINFOG]
    ldr s0, [x25, #ST2_FLICKER]
    str s0, [x24, #SI_FLICKER]
    ldr w9, [x25, #ST2_NOCLOUDS]
    str w9, [x24, #SI_NOCLOUDS]
    ADR x9, _sky_flash
    ldr w10, [x25, #ST2_FLASH]
    ldr w11, [x25, #ST2_NOFLASH]
    cmp w11, #0
    csel w10, w10, wzr, eq
    str w10, [x24, #SI_FLASH]
    movi v0.4s, #0
    movi v1.4s, #0
    ldr w10, [x21, #LVL_DIM]
    cmp w10, #2
    b.ne 61f
    ADR x10, ef
    ldp s0, s1, [x10, #EF_OLD]
    LERPS s0, s0, s1, s8
    ldr d2, [x10, #EF_X]
    str d2, [x24, #SI_ENDX]
    movi v1.4s, #0
    cmp w11, #0                     ; the picture stays when the player hides flashes
    fcsel s1, s0, s1, eq
61: stp s1, s0, [x24, #SI_ENDLIGHT]
    ldp w10, w11, [x9, #4]          ; _sky_boss, _sky_bossfog
    stp w10, w11, [x24, #SI_BOSS]
    ldr w10, [x9, #12]
    str w10, [x24, #SI_FLAT]
    ; hr/fog.rs water_vision
    movi v0.4s, #0
    ldr w9, [x24, #SI_FOGTYPE]
    cmp w9, #FOG_WATER
    b.ne 7f
    ldr w9, [x25, #ST2_VISION]
    fmov s0, #1.0
    cmp w9, #600
    b.hs 7f
    ucvtf s1, w9
    FS s2, 0x42c80000               ; 100
    fdiv s3, s1, s2
    fmin s3, s3, s0
    fsub s4, s1, s2
    movi v5.4s, #0
    fmax s4, s4, s5
    FS s2, 0x43fa0000               ; 500
    fdiv s4, s4, s2
    FS s2, 0x3f19999a               ; 0.6
    fmul s3, s3, s2
    FS s2, 0x3ecccccc               ; 0.39999998
    fmul s4, s4, s2
    fadd s0, s3, s4
7:  str s0, [x24, #SI_VISION]
    ; night vision, or in water what conduit power gives the light
    fmov s9, s0
    movi v10.4s, #0
    cmn w26, #2
    b.eq 71f
    mov w0, w26
    fmov s0, s8
    bl Lnightscale
    fmov s9, s0
    fmov s10, s0
    b 72f
71: cmn w27, #2
    fcsel s9, s9, s10, ne
72: str s9, [x24, #SI_LIGHTNIGHT]
    ldr w9, [x24, #SI_DARKTICKS]
    cmn w9, #2
    movi v0.4s, #0
    fcsel s10, s10, s0, eq          ; none in the fog while darkness is on
    str s10, [x24, #SI_NIGHT]
    ; darkness: hc/blocks/sculk.rs darkness_lighting
    fmov s1, #-1.0
    str s1, [x24, #SI_DARK]
    ldr s2, [x25, #ST2_GAMMA]
    stp s2, s0, [x24, #SI_GAMMA]
    b.eq 8f
    ldp s0, s1, [x25, #ST2_DARK]
    LERPS s0, s0, s1, s8
    str s0, [x24, #SI_DARK]
    ldr s9, [x25, #ST2_DARKSCALE]
    fmul s10, s0, s9                ; modifier
    ucvtf s0, w22
    fsub s0, s0, s8
    FS s1, 0x40490fdb
    fmul s0, s0, s1
    FS s1, 0x3ccccccd               ; 0.025
    fmul s0, s0, s1
    bl _cosf
    FS s1, 0x3ee66666               ; 0.45
    fmul s0, s0, s1
    fmul s0, s0, s10
    movi v1.4s, #0
    fmax s0, s0, s1
    fmul s0, s0, s9
    ldr s2, [x25, #ST2_GAMMA]
    fsub s2, s2, s10
    fmax s2, s2, s1
    stp s2, s0, [x24, #SI_GAMMA]
8:  mov x0, x24
    ADR x1, sk
    bl _sky_eval

    ; ---- into the frame
    ADR x20, sk
    str x20, [x19, #FP_SKY]
    ldr w23, [x20, #SK_DRAW]
    mov w9, #DRAW_BODY|DRAW_STARS
    tst w23, w9
    b.eq 9f
    add x0, x20, #SK_SUNVP
    add x1, x19, #FP_VIEWPROJ
    add x2, x20, #SK_TURN
    bl _mat_mul
    add x0, x20, #SK_SUNVP+64
    add x1, x19, #FP_VIEWPROJ
    add x2, x20, #SK_TURN+64
    bl _mat_mul
    add x0, x20, #SK_SUNVP+128
    add x1, x19, #FP_VIEWPROJ
    add x2, x20, #SK_TURN+128
    bl _mat_mul
9:  tst w23, #DRAW_FLASH
    b.eq 92f
    add x0, x20, #SK_SUNVP
    add x1, x19, #FP_VIEWPROJ
    add x2, x20, #SK_FLASHTURN
    bl _mat_mul
92: ldr q0, [x20, #SK_CLEAR]
    ldr q1, [x20, #SK_FOG]
    str q1, [x19, #FP_FOG]
    ldr q0, [x20, #SK_COLOR]
    fmov s1, #1.0
    mov v0.s[3], v1.s[0]
    str q0, [x19, #FP_SKYTOP]
    ldr d0, [x20, #SK_DIST+8]
    str d0, [x19, #FP_FOGSTART]
    ldr s0, [x20, #SK_FACTOR]
    str s0, [x19, #FP_DAY]
    ldr q0, [x20, #SK_TURN+16]      ; where up went: towards the sun
    str q0, [x19, #FP_SUNDIR]
    mov x0, #0
    tst w23, #DRAW_CLOUDS
    b.eq 91f
    mov x0, x19
    mov x1, x20
    ldr w2, [x25, #ST2_FAST]
    ldr w3, [x24, #SI_CLOUDRANGE]
    ldr x4, [x21, #LVL_TIME]
    fmov s0, s8
    bl _clouds_frame
91: str x0, [x19, #FP_CLOUD]
    LEAVE
