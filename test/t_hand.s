; the first-person hand of entmodel.s against test/hand_ref.py, and its state tick by tick.
;   python3 -I test/hand_ref.py <entity-models.json> build/t_entmodel/hand.bin
;   TN=hand MCASM_MINECRAFT_DIR=... tools/t.sh entmodel assets font jmath rng pack model item nbt json
.include "test.inc"
.include "parity.inc"
.set CAP, 4096
.set HC_HAND, 48
.set HC_H, 56
.set HC_SW, 64
.set HC_PITCH, 72
.set HC_BOBS, 80
.set HC_PART, 96
.set HC_USE, 100
.set HC_MAT, 112
.set HC_SIZE, 176
; HS of docs/PARITY-entmodel.md
.set HS_MAIN, 0
.set HS_SWTICKS, 16
.set HS_SWDUR, 20
.set HS_SWHAND, 24
.set HS_SWON, 28
.set HS_SWOLD, 32
.set HS_SWANIM, 36
.set HS_XBOB, 40
.set HS_USEDUR, 64
.set HS_FLAGS, 72
.set HS_VIS, 80
.set HS_SIZE, 176
.zerofill __DATA,__bss,frame,FP_SIZE,4
.zerofill __DATA,__bss,verts,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,hs,HS_SIZE,4
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,vt,VT_SIZE,4
.zerofill __DATA,__bss,mtx,128,4
.zerofill __DATA,__bss,worst,16,4
.section __TEXT,__const
.p2align 2
emc: .float 0, 0, 12, 7
     .long 0
eps: .float 0.0002
; first_person/tests.rs a_swing_lasts_its_duration_and_restarts_after_half
swings: .float 0, 0.16666667, 0.33333334, 0.5, 0.6666667, 0.8333333, 1, 0, 0
; by hand: attack speed 4 is 5 ticks; ((ticks + 1) / 5)^3, 0.4 a tick at most
rise: .float 0.064, 0.4,  0.216, 0.8,  0.512, 1.0,  0.912, 1.0,  1.0, 1.0
; a sword comes into the hand: down, the stack is replaced under 0.1, then up as the swap ticks allow
swap: .float 0.6, 0.2, 0.0, 0.4, 0.8, 1.0
.text
near:                               ; near(x0 a, x1 b, w2 count) -> w0 1 when all within eps
    ADR x9, eps
    ldr s4, [x9]
    ADR x9, worst
    ldr s5, [x9]
    mov w10, #1
1:  ldr s0, [x0], #4
    ldr s1, [x1], #4
    fabd s0, s0, s1
    fmax s5, s5, s0
    fcmp s0, s4
    csel w10, w10, wzr, ls
    subs w2, w2, #1
    b.ne 1b
    str s5, [x9]
    mov w0, w10
    ret
cases:
    ENTER 16
    CSTR x0, "build/t_entmodel/hand.bin"
    mov x1, sp
    bl _rt_read_file
    mov x19, x0
    CHECK "reference file", x19
    cbz x19, 9f
    ldr w28, [x19], #8
    ADR x20, hs
    ADR x21, vt
    ADR x22, pl
1:  mov x0, x20
    mov x1, #0
    mov x2, #0
    CKCALL _hand_init
    ldr w9, [x19, #HC_HAND]
    ldr w10, [x19, #HC_HAND+4]
    str w10, [x20, #HS_FLAGS]
    ldp s0, s1, [x19, #HC_H]        ; before, now
    add x11, x20, x9, lsl #3
    stp s1, s0, [x11, #HS_MAIN]
    ldp s0, s1, [x19, #HC_SW]
    stp s0, s1, [x20, #HS_SWOLD]
    mov w10, #1
    stp w9, w10, [x20, #HS_SWHAND]
    ldr q0, [x19, #HC_BOBS]
    stur q0, [x20, #HS_XBOB]
    ldp s0, s1, [x19, #HC_PITCH]
    str s0, [x22, #PL_PITCH]
    str s1, [x22, #PL_YAW]
    ldp w10, w11, [x19, #HC_USE]
    str w10, [x21, #VT_USETICKS]
    str w9, [x21, #VT_USEHAND]
    str w11, [x20, #HS_USEDUR]
    mov w23, #0
    ldrb w9, [x19]
    cmp w9, #'-'
    b.eq 2f
    mov x0, x19
    bl _item_find
    mov w23, w0
    cmp w0, #0
    cset x0, gt
    CHECK "item", x19
    ldr w9, [x19, #HC_HAND]
    add x10, x20, #HS_VIS
    add x10, x10, x9, lsl #5
    mov w9, #1
    stp w23, w9, [x10]
2:  ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    mov x3, x20
    ADR x4, emc
    mov x5, x22
    mov x6, x21
    ldr s0, [x19, #HC_PART]
    CKCALL _entm_build_hand
    cmp w0, #0
    cset x0, gt
    CHECK "quads", x28
    cbz w23, 3f
    ldr w0, [x19, #HC_HAND]
    ADR x1, mtx
    CKCALL _entm_hand_at
    b 4f
3:  ldr w9, [x19, #HC_HAND+4]
    CSTR x0, "right_arm"
    CSTR x10, "left_arm"
    cmp w9, #0
    csel x0, x0, x10, eq
    ADR x1, mtx
    CKCALL _entm_part
4:  CHECK "drawn", x28
    ADR x0, mtx
    add x1, x19, #HC_MAT
    mov w2, #16
    bl near
    mov w24, w0
    cbnz w0, 5f
    mov x0, x19
    bl _puts
5:  mov w0, w24
    CHECK "matrix", x28
    add x19, x19, #HC_SIZE
    subs w28, w28, #1
    b.ne 1b
9:  LEAVE
tick:
    ADR x0, hs
    ADR x1, pl
    ADR x2, iv
    ADR x3, vt
    fmov s0, #5.0
    b _hand_tick
.macro ISF off, sym, i, what        ; hs float against a table
    ADR x0, hs
    add x0, x0, #\off
    ADR x1, \sym
    add x1, x1, \i, lsl #2
    mov w2, #1
    bl near
    CHECK "\what", \i
.endm
states:
    ENTER 16
    ADR x19, hs
    ADR x21, vt
    ADR x22, iv
    mov x0, x21
    mov w1, #0
    mov x2, #VT_SIZE
    bl _memset
    mov x0, x19
    mov x1, #1
    mov x2, #2
    CKCALL _hand_init
    ; a swing
    mov x0, x19
    mov w1, #0
    mov x2, x21
    CKCALL _hand_swing
    CHECK "starts", x0
    mov x23, #0
1:  bl tick
    ISF HS_SWANIM, swings, x23, "swing"
    add x23, x23, #1
    cmp x23, #9
    b.lo 1b
    ldr w9, [x19, #HS_SWON]
    cmp w9, #0
    cset x0, eq
    CHECK "over", x0
    mov x0, x19
    mov w1, #0
    mov x2, x21
    bl _hand_swing
    bl tick
    bl tick
    mov x0, x19
    mov w1, #0
    mov x2, x21
    CKCALL _hand_swing
    eor x0, x0, #1
    CHECK "not in the first half", x0
    bl tick
    bl tick
    mov x0, x19
    mov w1, #0
    mov x2, x21
    CKCALL _hand_swing
    CHECK "again after it", x0
    ; durations: haste II 4, mining fatigue III 12, both 4, conduit power I 5 (6 - 1 - amplifier, 6 + 2 levels)
    mov x0, x19
    bl _hand_clear
.macro EFFECT name, amp, slot
    CSTR x0, "minecraft:\name"
    bl _eff_find
    mov w9, #EI_SIZE*\slot
    add x9, x9, x21
    mov w10, #\amp
    stp w0, w10, [x9, #VT_EFF]
    mov w9, #\slot+1
    str w9, [x21, #VT_NEFF]
.endm
.macro LASTS n
    str wzr, [x19, #HS_SWON]
    mov x0, x19
    mov w1, #1
    mov x2, x21
    CKCALL _hand_swing
    ldr w9, [x19, #HS_SWDUR]
    cmp w9, #\n
    cset x0, eq
    CHECK "swing of \n ticks", x9
.endm
    LASTS 6
    EFFECT haste, 1, 0
    LASTS 4
    EFFECT mining_fatigue, 2, 1
    LASTS 4
    EFFECT mining_fatigue, 2, 0
    LASTS 12
    EFFECT conduit_power, 0, 0
    LASTS 5
    str wzr, [x21, #VT_NEFF]
    ; heights with empty hands
    mov x0, x19
    CKCALL _hand_clear
    mov x23, #0
2:  bl tick
    lsl x24, x23, #1
    ISF HS_MAIN, rise, x24, "main hand rises"
    add x24, x24, #1
    ISF (HS_MAIN+8), rise, x24, "off hand rises"
    add x23, x23, #1
    cmp x23, #5
    b.lo 2b
    CSTR x0, "minecraft:diamond_sword"
    bl _item_find
    mov w25, w0
    mov w9, #1
    stp w0, w9, [x22]
    mov x23, #0
3:  bl tick
    ISF HS_MAIN, swap, x23, "swap"
    ldr w9, [x19, #HS_VIS]
    cmp x23, #2                     ; shown from the third tick on
    csel w10, w25, wzr, hs
    cmp w9, w10
    cset x0, eq
    CHECK "visible stack", x23
    add x23, x23, #1
    cmp x23, #6
    b.lo 3b
    mov w9, #7                      ; wear does not move the hand
    str w9, [x22, #SK_DAMAGE]
    bl tick
    ldr s0, [x19, #HS_MAIN]
    fmov s1, #1.0
    fcmp s0, s1
    ldr w9, [x19, #HS_VIS+SK_DAMAGE]
    ccmp w9, #7, #0, eq
    cset x0, eq
    CHECK "damage does not count", x9
    add x9, x22, #SK_SIZE           ; the same sword in the next slot does
    ldp q0, q1, [x22]
    stp q0, q1, [x9]
    mov w10, #2
    str w10, [x9, #SK_COUNT]
    mov w9, #1
    str w9, [x22, #IV_SELECTED]
    bl tick
    ldr s0, [x19, #HS_MAIN]
    fmov s1, #0.75
    fcmp s0, s1
    cset x0, mi
    CHECK "another slot, another count", x0
    str wzr, [x22, #IV_SELECTED]
    mov x0, x19
    mov w1, #0
    CKCALL _hand_used
    ldr w0, [x19, #HS_MAIN]
    cmp w0, #0
    cset x0, eq
    CHECK "used", x0
    mov w9, #31                     ; food, first seen a tick late
    str w9, [x21, #VT_USETICKS]
    bl tick
    ldr w9, [x19, #HS_USEDUR]
    cmp w9, #32
    cset x0, eq
    CHECK "use duration", x9
    mov w9, #30
    str w9, [x21, #VT_USETICKS]
    bl tick
    ldr w9, [x19, #HS_USEDUR]
    cmp w9, #32
    cset x0, eq
    CHECK "use duration stays", x9
    str wzr, [x21, #VT_USETICKS]
    ; F1, spectator, no room
    mov w9, #4
    str w9, [x19, #HS_FLAGS]
    mov w0, #CAP
    bl hands
    cmp w0, #0
    cset x0, eq
    CHECK "hidden", x0
    str wzr, [x19, #HS_FLAGS]
    mov w0, #0
    bl hands
    cmp w0, #0
    cset x0, eq
    CHECK "no room", x0
    ; a bow being drawn hides the shield; the shield alone is five or more quads through its model
    CSTR x0, "minecraft:shield"
    bl _item_find
    mov w9, #1
    stp w0, w9, [x19, #HS_VIS+SK_SIZE]
    CSTR x0, "minecraft:bow"
    bl _item_find
    mov w9, #1
    stp w0, w9, [x19, #HS_VIS]
    mov w0, #CAP
    bl hands
    mov w23, w0
    mov w0, #1
    ADR x1, mtx
    bl _entm_hand_at
    CHECK "shield beside the bow", x0
    MOV32 w9, 71990
    str w9, [x21, #VT_USETICKS]
    str wzr, [x21, #VT_USEHAND]
    MOV32 w9, 72000
    str w9, [x19, #HS_USEDUR]
    mov w0, #CAP
    bl hands
    mov w0, #1
    ADR x1, mtx
    bl _entm_hand_at
    eor x0, x0, #1
    CHECK "no shield while drawing", x0
    mov x0, x19
    CKCALL _hand_clear
    LEAVE
hands:
    mov w2, w0
    ADR x0, frame
    ADR x1, verts
    ADR x3, hs
    ADR x4, emc
    ADR x5, pl
    ADR x6, vt
    fmov s0, #0.5
    adrp x16, _entm_build_hand@PAGE
    add x16, x16, _entm_build_hand@PAGEOFF
    b _ck_call
; bob: by hand. Standing: identity. Walk 0.5 (backwards -0.5) at bob 0.1: sin(-pi/2) = -1, cos = 0, so x = -0.05,
; y = 0, then Rz(-0.3 deg) and Rx(|cos(-pi/2 - 0.2)| * 0.1 * 5 = 0.0993347 deg)
.section __TEXT,__const
.p2align 2
ident: .float 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1
bobbed: .float 0.9999863, -0.0052360, 0, 0, 0.0052359, 0.9999848, 0.0017337, 0, -0.0000091, -0.0017337, 0.9999985, 0, -0.05, 0, 0, 1
.text
bobs:
    ENTER
    ADR x21, vt
    fmov s0, #20.0
    str s0, [x21, #VT_HEALTH]
    str wzr, [x21, #VT_HURTTIME]
    ADR x0, mtx
    mov x1, x21
    movi d0, #0
    movi d1, #0
    movi d2, #0
    movi d3, #0
    fmov s4, #0.5
    movi d5, #0
    CKCALL _entm_bob
    ADR x0, mtx
    ADR x1, ident
    mov w2, #16
    bl near
    CHECK "standing still", x0
    ADR x0, mtx
    mov x1, #0
    fmov s0, #0.5
    fmov s1, #0.5
    adrp x9, lf01@PAGE
    ldr s2, [x9, lf01@PAGEOFF]
    fmov s3, s2
    fmov s4, #0.25
    movi d5, #0
    CKCALL _entm_bob
    ADR x0, mtx
    ADR x1, bobbed
    mov w2, #16
    bl near
    CHECK "bobbing", x0
    LEAVE
.section __TEXT,__const
.p2align 2
lf01: .float 0.1
.text
FN _main
    ENTER 16
    bl _jm_init
    bl _assets_open
    cbnz w0, 8f
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbnz w0, 8f
    bl _model_init
    cbnz w0, 8f
    CKCALL _entm_init
    cmp w0, #0
    cset x0, eq
    CHECK "init", x0
    GOT x0, _model_item
    GOT x1, _model_quads
    GOT x2, _model_tint_rgb
    bl _entm_set_models
    bl cases
    bl states
    bl bobs
    ADR x9, worst
    ldr s0, [x9]
    fcvt d0, s0
    str d0, [sp]
    CSTR x0, "worst difference %g\n"
    bl _printf
    CSTR x0, "hand"
    bl _t_done
    LEAVE
8:  CSTR x0, "SKIP hand: needs the game's jar, build/pack/26.4.1.pack and build/t_entmodel/hand.bin (test/hand_ref.py)"
    bl _puts
    mov w0, #0
    LEAVE
