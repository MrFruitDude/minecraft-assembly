; Sky, fog and light map against test/sky_ref.py, a port of its own from Horizon's Rust: 364 cases (noon, dusk, night,
; midnight, dawn, each dry, in rain and in a thunderstorm; eight moon phases; fluids; effects; the three dimensions; 300
; at random) and every star, bit for bit. Then what _sky_frame finds in a small made-up world, tick by tick.
;   uv run --no-project --with numpy python3 test/sky_ref.py       writes build/t_sky/ref.bin
;   tools/t.sh sky clouds pack json rng jmath
.include "test.inc"
.include "parity.inc"
.include "sky.inc"
.include "sound.inc"

.set RF_CASE, 32+SI_SIZE+SK_SIZE
.zerofill __DATA,__bss,out,SK_SIZE,4
.zerofill __DATA,__bss,starsout,72000,4
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,lvl,LVL_SIZE,4
.zerofill __DATA,__bss,recs,8*ST_SIZE,4
.zerofill __DATA,__bss,times,8*1001,3
.zerofill __DATA,__bss,flashst,EF_SIZE,3
.zerofill __DATA,__bss,heard,64,3           ; place of the sound, how often started, moved, its category and flags
.globl _rm_active
.zerofill __DATA,__common,_rm_active,4,2
.globl _sv_vit, _st_base
.zerofill __DATA,__common,_sv_vit,VT_SIZE,4
.section __DATA,__data
.p2align 3
_st_base: .quad recs
filled: .long 0                     ; state of all blocks below y 64
nlayers: .long 0
nstars: .long 0
bccalls: .long 0
light: .long 0xf0
.p2align 3
endclock: .quad 0
hides: .long 1
.section __TEXT,__const
.p2align 2
; name, offset, count, 1 = whole numbers, DRAW_* it needs
fields:
.macro FIELD at, n, int=0, need=0
    .long \at, \n, \int, \need
.endm
    FIELD SK_COLOR, 4
    FIELD SK_FOGK, 4
    FIELD SK_SUNRISE, 4
    FIELD SK_CLOUD, 4
    FIELD SK_SKYEND, 4
    FIELD SK_FOG, 4
    FIELD SK_CLEAR, 4
    FIELD SK_FACES, 4
    FIELD SK_DRAW, 1, 1
    FIELD SK_CLOUDY, 2
    FIELD SK_FLASHTURN, 16, 0, DRAW_FLASH
    FIELD SK_DIST, 4
    FIELD SK_ANGLES, 4
    FIELD SK_LIGHT, 3
    FIELD SK_AMBIENT, 3
    FIELD SK_TURN, 48
    FIELD SK_LIGHTMAP, 256, 1
    FIELD SK_FAN, 68, 0, DRAW_FAN
    .long -1
.text
; ---- stand-ins
FN _gfx_set_sky                     ; (rgba, side, layers, stars, count)
    ADR x9, nlayers
    stp w2, w4, [x9]
    ret
FN _assets_read
    mov x0, #0
    ret
FN _png_decode
    mov x0, #0
    ret
FN _bc_camera
    ADR x9, bccalls
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    fmov v0.4s, #0.5
    stp q0, q0, [x1]
    MOV32 w9, 0x41c00000            ; 96 / 4
    mov v0.s[3], w9
    str q0, [x1, #32]
    ret
FN _cl_opt_d                        ; gamma and darknessEffectScale
    fmov d0, #0.5
    ret
FN _cl_opt_i                        ; hideLightningFlashes, renderClouds, cloudRange
    ldrb w9, [x0]
    mov x0, #1
    cmp w9, #'h'
    b.ne 1f
    ADR x9, hides
    ldr w0, [x9]
1:  ret
FN _gc_end_clock
    ADR x9, endclock
    ldr x0, [x9]
    ret
FN _se_find
    mov w0, #7
    ret
FN _se_start
    ADR x9, heard
    ldr w10, [x9, #24]
    add w10, w10, #1
    str w10, [x9, #24]
    stp w1, w2, [x9, #32]
    b 1f
FN _se_move
    ADR x9, heard
    ldr w10, [x9, #28]
    add w10, w10, #1
    str w10, [x9, #28]
1:  stp d0, d1, [x9]
    str d2, [x9, #16]
    mov w0, #5
    ret
FN _se_playing
    mov w0, #1
    ret
FN _world_get_chunk
    mov x0, #0
    ret
FN _world_get_light
    ADR x9, light
    ldr w0, [x9]
    ret
FN _world_get_block
    ADR x9, filled
    ldr w0, [x9]
    cmp w1, #64
    csel w0, w0, wzr, lt
    ret

compare:
    ldr x0, [x0]
    ldr x1, [x1]
    cmp x0, x1
    cset w0, hi
    csinv w0, w0, wzr, hs
    ret

; differ(x0 got, x1 want, w2 count, w3 whole numbers) -> x0 how many differ. Of zeros the sign does not count.
differ:
    mov x9, #0
1:  ldr s0, [x0], #4
    ldr s1, [x1], #4
    fmov w10, s0
    fmov w11, s1
    cmp w10, w11
    b.eq 2f
    cbnz w3, 3f
    fcmp s0, s1
    b.eq 2f
3:  add x9, x9, #1
2:  subs w2, w2, #1
    b.ne 1b
    mov x0, x9
    ret

; frame(w0 tick): partial 0
frame:
    mov w3, w0
    ADR x0, fpar
    ADR x1, pl
    ADR x2, lvl
    mov w4, #12
    fmov s0, #1.0
    movi d1, #0
    b _sky_frame
.macro FRAME t
    mov w0, #\t
    bl frame
    ADR x9, fpar
    ldr x21, [x9, #FP_SKY]
.endm
; EXPECT name, offset, bits
.macro EXPECT name, at, bits
    ldr w20, [x21, #\at]
    MOV32 w9, \bits
    cmp w20, w9
    cset x0, eq
    CHECK "\name", x20
.endm

; speed(cstr name, w1 step of the tick, w2 step of the clock): median of 1001 frames
speed:
    ENTER 16
    mov x23, x0
    mov w24, w1
    mov w25, w2
    ADR x20, times
    mov w21, #1001
    mov w26, #5000
1:  add w26, w26, w24
    ADR x9, lvl
    ldr x10, [x9, #LVL_DAYTIME]
    add x10, x10, w25, uxtw
    str x10, [x9, #LVL_DAYTIME]
    bl _rt_time_ns
    mov x22, x0
    mov w0, w26
    bl frame
    bl _rt_time_ns
    sub x0, x0, x22
    str x0, [x20], #8
    subs w21, w21, #1
    b.ne 1b
    ADR x0, times
    mov x1, #1001
    mov x2, #8
    ADR x3, compare
    bl _qsort
    ADR x9, times
    ldr x0, [x9, #8*500]
    stp x23, x0, [sp]
    CSTR x0, "%s: %ld ns a frame\n"
    bl _printf
    LEAVE

FN _main
    ENTER 32
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cmp w0, #0
    cset x0, eq
    CHECK "pack", xzr
    CKCALL _sky_init
    cmp w0, #0
    cset x0, eq
    CHECK "_sky_init", xzr
    ADR x9, nlayers
    ldr w20, [x9]
    cmp w20, #11
    cset x0, eq
    CHECK "layers of the sky pictures", x20

    CSTR x0, "build/t_sky/ref.bin"
    add x1, sp, #16
    bl _rt_read_file
    mov x19, x0
    cmp x0, #0
    cset x0, ne
    CHECK "build/t_sky/ref.bin (test/sky_ref.py)", xzr
    cbz x19, 9f
    ldp w22, w9, [x19]
    ldp w10, w28, [x19, #8]
    cmp w9, #SI_SIZE
    mov w11, #SK_SIZE
    ccmp w10, w11, #0, eq
    cset x0, eq
    CHECK "ref.bin has the layout of sky.inc", x10
    add x23, x19, #16
1:  add x0, x23, #32
    ADR x1, out
    CKCALL _sky_eval
    ADR x24, fields
    mov w25, #0
2:  ldr w9, [x24]
    tbnz w9, #31, 4f
    ldr w10, [x24, #12]
    ADR x11, out
    ldr w12, [x11, #SK_DRAW]
    bics wzr, w10, w12
    b.ne 3f
    add x0, x11, x9
    add x1, x23, #32+SI_SIZE
    add x1, x1, x9
    ldp w2, w3, [x24, #4]
    bl differ
    ldr w9, [x24]
    cbz x0, 3f
    add w25, w25, #1
    stp x23, x9, [sp, #-32]!        ; which one
    str x0, [sp, #16]
    CSTR x0, "%s: SK + %ld, %ld differ\n"
    bl _printf
    add sp, sp, #32
3:  add x24, x24, #16
    b 2b
4:  cmp w25, #0
    cset x0, eq
    mov x1, x23
    mov x2, x25
    bl _t_check
    add x23, x23, #RF_CASE
    subs w22, w22, #1
    b.ne 1b
    ADR x0, starsout
    CKCALL _sky_stars
    cmp w0, w28
    cset x0, eq
    CHECK "number of stars", x28
    ADR x0, starsout
    mov x1, x23
    mov w9, #12
    mul w2, w28, w9
    mov w3, #0
    bl differ
    mov x20, x0
    cmp x0, #0
    cset x0, eq
    CHECK "stars", x20
    ; every tick of the End flash
    mov w9, #48
    umaddl x23, w28, w9, x23
    ldr x22, [x23], #8
    mov x25, #0
5:  ADR x0, flashst
    ldr x1, [x23]
    CKCALL _sky_endflash
    mov w24, w0
    ADR x0, flashst+EF_OFFSET
    add x1, x23, #8
    mov w2, #6
    mov w3, #0
    bl differ
    ldr w9, [x23, #32]
    cmp w9, w24
    cinc x0, x0, ne
    add x25, x25, x0
    add x23, x23, #40
    subs x22, x22, #1
    b.ne 5b
    cmp x25, #0
    cset x0, eq
    CHECK "26805 ticks of the End flash", x25

    ; ---- the frame. States: 0 air, 1 water, 2 lava at level 8, 3 powder snow, 4 lava at level 4
9:  ADR x20, recs
    mov w9, #1
    mov w10, #8
    strb w9, [x20, #ST_SIZE+ST_FLUID]
    strb w10, [x20, #ST_SIZE+ST_FLEVEL]
    mov w9, #2
    strb w9, [x20, #2*ST_SIZE+ST_FLUID]
    strb w10, [x20, #2*ST_SIZE+ST_FLEVEL]
    CSTR x0, "minecraft:powder_snow"
    bl _blk_find
    strh w0, [x20, #3*ST_SIZE+ST_BLOCK]
    ADR x20, lvl
    mov x9, #6000
    str x9, [x20, #LVL_DAYTIME]
    mov w9, #-64
    str w9, [x20, #LVL_MINY]
    ADR x20, fpar
    fmov s0, #1.0
    str s0, [x20, #FP_VIEWPROJ]
    str s0, [x20, #FP_VIEWPROJ+20]
    str s0, [x20, #FP_VIEWPROJ+40]
.macro EYEY hi                      ; the high half of an f64
    mov x9, #\hi
    lsl x9, x9, #48
    ADR x10, fpar
    str x9, [x10, #FP_CAMY]
.endm
    EYEY 0x4051                     ; 68
    mov w0, #100
    CKCALL frame
    FRAME 100
    EXPECT "air: disc, sun, clouds", SK_DRAW, DRAW_DISC|DRAW_BODY|DRAW_CLOUDS
    ADR x9, bccalls
    ldr w20, [x9]
    cmp w20, #1
    cset x0, eq
    CHECK "one look at the biomes for a tick and place", x20
    EXPECT "full light", SK_LIGHTMAP+1020, 0xffffffff
    ; in water at 63.5
    ADR x9, filled
    mov w10, #1
    str w10, [x9]
    MOV64 x9, 0x404fc00000000000
    ADR x10, fpar
    str x9, [x10, #FP_CAMY]
    FRAME 101
    EXPECT "water: fog from -8", SK_DIST, 0xc1000000
    EXPECT "a quarter of 96", SK_DIST+4, 0x41c00000
    EXPECT "water: sky, sun and clouds", SK_DRAW, DRAW_DISC|DRAW_BODY|DRAW_CLOUDS
    mov w22, #102
1:  mov w0, w22
    bl frame
    add w22, w22, #1
    cmp w22, #201
    b.ne 1b
    ; 100 ticks: 0.6 of 96
    EXPECT "100 ticks in water", SK_DIST+4, 0x42666667
1:  mov w0, w22
    bl frame
    add w22, w22, #1
    cmp w22, #720
    b.ne 1b
    EXPECT "all of 96", SK_DIST+4, 0x42c00000
    ; a source below air reaches 8/9: 63.95 is out of it
    MOV64 x9, 0x404ff9999999999a
    ADR x10, fpar
    str x9, [x10, #FP_CAMY]
    FRAME 720
    EXPECT "above the water", SK_DRAW, DRAW_DISC|DRAW_BODY|DRAW_CLOUDS
    ; lava at the near plane while the eye is above its surface: 63.9 looking down
    ADR x9, filled
    mov w10, #2
    str w10, [x9]
    MOV64 x9, 0x404ff33333333333
    ADR x10, fpar
    str x9, [x10, #FP_CAMY]
    MOV32 w9, 0x42b40000            ; 90
    ADR x10, pl
    str w9, [x10, #PL_PITCH]
    FRAME 721
    EXPECT "lava", SK_DIST+4, 0x3f800000
    EXPECT "nothing of the sky in lava", SK_DRAW, DRAW_CLOUDS
    ADR x10, pl
    str wzr, [x10, #PL_PITCH]
    MOV64 x9, 0x404ffae147ae147b    ; 63.96
    ADR x10, fpar
    str x9, [x10, #FP_CAMY]
    FRAME 721
    EXPECT "just above lava", SK_DRAW, DRAW_DISC|DRAW_BODY|DRAW_CLOUDS
    ADR x9, filled
    mov w10, #3
    str w10, [x9]
    FRAME 721
    EXPECT "powder snow", SK_DIST+4, 0x40000000
    ADR x9, filled
    str wzr, [x9]
    EYEY 0x4051
    ; rain comes and the view follows a tick late
    ADR x9, lvl
    fmov s0, #1.0
    str s0, [x9, #LVL_RAIN]
    FRAME 722
    EXPECT "sun before the rain", SK_BODY, 0x3f800000
    FRAME 723
    EXPECT "no sun in rain", SK_BODY, 0
    ; two ticks of rain fog under open sky: 0.2, 0.36, start -160 times that
    EXPECT "rain draws the fog near", SK_DIST, 0xc2666667
    ADR x9, lvl
    str wzr, [x9, #LVL_RAIN]
    FRAME 724
    ; effects
    CSTR x0, "minecraft:darkness"
    bl _eff_find
    ADR x9, _sv_vit
    mov w10, #1
    str w10, [x9, #VT_NEFF]
    str w0, [x9, #VT_EFF+EI_ID]
    mov w10, #-1
    str w10, [x9, #VT_EFF+EI_DUR]
    mov w22, #725
1:  mov w0, w22
    bl frame
    add w22, w22, #1
    cmp w22, #760
    b.ne 1b
    EXPECT "darkness: 15 blocks", SK_DIST+4, 0x41700000
    EXPECT "darkness: no sky", SK_DRAW, DRAW_CLOUDS
    CSTR x0, "minecraft:blindness"
    bl _eff_find
    ADR x9, _sv_vit
    str w0, [x9, #VT_EFF+EI_ID]
    FRAME 760
    EXPECT "blindness: 5 blocks", SK_DIST+4, 0x40a00000
    ADR x9, _sv_vit
    str wzr, [x9, #VT_NEFF]
    ; the flash of a lightning is hidden by the option here: 1
    ADR x9, _sky_flash
    mov w10, #2
    str w10, [x9]
    FRAME 761
    ADR x9, _sky_flash
    ldr w20, [x9]
    cmp w20, #1
    cset x0, eq
    CHECK "a flash counts down", x20

    ; the End: the flash of clock 0..599 starts, is seen, lights and is heard 30 ticks later
    bl _jm_init
    ADR x9, lvl
    mov w10, #2
    str w10, [x9, #LVL_DIM]
    ADR x9, hides
    str wzr, [x9]
    mov w22, #0
    mov w23, #-1                    ; first tick with a flash
    mov w24, #-1                    ; first tick with the sound
    movi d8, #0                     ; brightest light
1:  ADR x9, endclock
    str x22, [x9]
    add w0, w22, #800
    bl frame
    ADR x9, fpar
    ldr x21, [x9, #FP_SKY]
    ldr s0, [x21, #SK_FACTOR]
    fmaxnm s8, s8, s0
    ldr w9, [x21, #SK_DRAW]
    tst w9, #DRAW_FLASH
    b.eq 2f
    cmn w23, #1
    csel w23, w22, w23, eq
2:  ADR x9, heard
    ldr w9, [x9, #24]
    cbz w9, 3f
    cmn w24, #1
    csel w24, w22, w24, eq
3:  add w22, w22, #1
    cmp w22, #600
    b.ne 1b
    ADR x9, flashst
    str wzr, [x9, #EF_KNOWN]
    mov x0, x9
    mov x1, #0
    bl _sky_endflash
    ADR x9, flashst
    ldr w9, [x9, #EF_OFFSET]
    add w9, w9, #2                  ; a tick after the offset it is above 0, partial 0 shows the tick before
    cmp w23, w9
    cset x0, eq
    CHECK "the flash is seen from its offset on", x23
    add w9, w9, #29
    cmp w24, w9
    cset x0, eq
    CHECK "and heard 30 ticks after it starts", x24
    ADR x9, heard
    ldp w10, w11, [x9, #24]
    ldp w12, w13, [x9, #32]
    cmp w10, #1
    ccmp w11, #31, #0, eq
    ccmp w12, #CAT_WEATHER, #0, hi
    ccmp w13, #SEF_FLAT, #0, eq
    cset x0, eq
    CHECK "once, among the weather, and it moves along", x11
    fmov s1, #0.5
    fcmp s8, s1
    cset x0, gt
    fmov w20, s8
    CHECK "it lights the End", x20
    ADR x9, heard                   ; ten blocks from the eye
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    ADR x9, fpar
    ldp d3, d4, [x9, #FP_CAMX]
    ldr d5, [x9, #FP_CAMZ]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fmadd d0, d2, d2, d0
    fsqrt d0, d0
    fmov d1, #10.0
    fabd d0, d0, d1
    fmov d1, #0.125
    fcmp d0, d1
    cset x0, lt
    CHECK "ten blocks from the eye", xzr
    ADR x9, lvl
    str wzr, [x9, #LVL_DIM]
    ADR x9, hides
    mov w10, #1
    str w10, [x9]

    CSTR x0, "same tick"
    mov w1, #0
    mov w2, #0
    bl speed
    CSTR x0, "a tick each"
    mov w1, #1
    mov w2, #1
    bl speed
    ADR x9, lvl
    mov x10, #12500
    str x10, [x9, #LVL_DAYTIME]
    CSTR x0, "same tick at dusk"
    mov w1, #0
    mov w2, #0
    bl speed
    CSTR x0, "sky"
    bl _t_done
    LEAVE
