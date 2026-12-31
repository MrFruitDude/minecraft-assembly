; entmodel.s: the hook of a fishing rod, its line and the rod while the hook is out. The rows come from
; test/fishline_ref.py. sh build/t_entmodel/fish.sh, or
;   python3 -I test/fishline_ref.py > build/t_entfish/rows.inc
;   MCASM_MINECRAFT_DIR=... TN=entfish tools/t.sh entmodel assets font jmath rng pack model item nbt json
.include "test.inc"
.include "parity.inc"
.set CAP, 4096
.set HS_SWOLD, 32
.set HS_FLAGS, 72
.set EYE, 2000                              ; of our entities: the eye height
.set OWNER, 27
; a row
.set R_HOOK, 0
.set R_HOOK0, 24
.set R_CAM, 48
.set R_POS, 72
.set R_POS0, 96
.set R_T, 120
.set R_VIEW, 124
.set R_YAW, 132                             ; and pitch
.set R_EYE, 140
.set R_BODY, 144
.set R_SWING, 152
.set R_FOV, 160                             ; and aspect
.set R_KIND, 168
.set R_CROUCH, 172
.set R_LEFTY, 176
.set R_MAIN, 180
.set R_QUAD, 184
.set R_LINE, 232
.set R_SIZE, 616
.zerofill __DATA,__bss,frame,FP_SIZE,4
.zerofill __DATA,__bss,verts,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,verts2,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,hook,4096,4
.zerofill __DATA,__bss,man,4096,4
.zerofill __DATA,__bss,eo,32,4
.zerofill __DATA,__bss,pl,PL_SIZE+64,4
.zerofill __DATA,__bss,hs,512,4
.zerofill __DATA,__bss,iv,8192,4
.zerofill __DATA,__bss,vt,512,4
.zerofill __DATA,__bss,old,64,4             ; LV that are there already
.zerofill __DATA,__bss,body,8,3             ; what _view_body answers
.zerofill __DATA,__bss,there,4,2            ; 1: the owner is known
.zerofill __DATA,__bss,fisher,4,2           ; whose hook is out
.zerofill __DATA,__bss,rod,4,2
.zerofill __DATA,__bss,worst,4,2
.globl _xpl_player_id
.data
.p2align 2
_xpl_player_id: .long 5
.include "build/t_entfish/rows.inc"
.text
FN _view_body
    ADR x9, body
    ldr x0, [x9]
    ret
FN _ent_eye_y
    ldr d0, [x0, #EN_POS+8]
    ldr s1, [x0, #EYE]
    fcvt d1, s1
    fadd d0, d0, d1
    ret
FN _ent_by_id
    ADR x9, there
    ldr w9, [x9]
    cmp w9, #0
    ccmp w0, #OWNER, #0, ne
    ADR x9, man
    csel x0, x9, xzr, eq
    ret
FN _fish_of
    ADR x9, fisher
    ldr w9, [x9]
    cmp w0, w9
    ADR x9, hook
    csel x0, x9, xzr, eq
    ret
.macro IS text, reg, val, i=#0
    cmp \reg, \val
    cset w0, eq
    CHECK "\text", \i
.endm
; near(x0 f32[3] every x2 bytes, x1 f32[3][w3], w10 how far they may be apart) -> w0 1
near:
    ADR x9, worst
    ldr s7, [x9]
    movi d6, #0
1:  ldr d0, [x0]
    ldr s1, [x0, #8]
    mov v0.d[1], v1.d[0]
    ldr d2, [x1], #8
    ldr s3, [x1], #4
    mov v2.d[1], v3.d[0]
    fabd v0.4s, v0.4s, v2.4s
    mov v0.s[3], wzr
    fmaxv s0, v0.4s
    fmax s6, s6, s0
    add x0, x0, x2
    subs w3, w3, #1
    b.ne 1b
    fmax s7, s7, s6
    str s7, [x9]
    fmov s1, w10
    fcmp s6, s1
    cset w0, ls
    ret
; held(x0 SK*, w1 1 = a rod)
held:
    stp xzr, xzr, [x0]
    stp xzr, xzr, [x0, #16]
    cbz w1, 1f
    ADR x9, rod
    ldr w9, [x9]
    str w9, [x0, #SK_ITEM]
    mov w9, #1
    str w9, [x0, #SK_COUNT]
1:  ret
; draw(x0 EN*, x1 EV*, s0 partial) -> w0 quads
draw:
    ENTER
    mov x3, x0
    ADR x0, frame
    mov w2, #CAP
    ADR x4, eo
    CKCALL _entm_build
    LEAVE

test_rows:
    ENTER
    ADR x19, rows
    mov x26, #0
1:  ADR x20, frame
    mov x0, x20
    mov x1, #FP_SIZE
    bl _bzero
    ldp q0, q1, [x19, #R_CAM]
    str q0, [x20, #FP_CAMX]
    str d1, [x20, #FP_CAMZ]
    ADR x9, eo
    ldr d0, [x19, #R_VIEW]
    str d0, [x9]
    ; the hook
    ADR x21, hook
    mov x0, x21
    mov x1, #4096
    bl _bzero
    CSTR x0, "minecraft:fishing_bobber"
    bl _ent_find
    str w0, [x21, #EN_TYPE]
    mov w9, #900
    str w9, [x21, #EN_ID]
    ldp q0, q1, [x19, #R_HOOK]
    ldr q2, [x19, #R_HOOK+32]
    add x9, x21, #EN_POS
    stp q0, q1, [x9]
    str q2, [x9, #32]
    mov w9, #-1                             ; its words are no flags
    str w9, [x21, #EN_DATA0+36]
    str w9, [x21, #EN_DATA0+32]
    ldr w22, [x19, #R_KIND]
    mov w9, #OWNER
    mov w10, #5
    cmp w22, #2
    csel w9, w9, w10, eq
    str w9, [x21, #EN_OWNER]
    ; whose it is: as an entity
    ADR x23, man
    mov x0, x23
    mov x1, #4096
    bl _bzero
    mov w9, #OWNER
    str w9, [x23, #EN_ID]
    ldp d0, d1, [x19, #R_POS]
    ldr d2, [x19, #R_POS+16]
    ldp d3, d4, [x19, #R_POS0]
    ldr d5, [x19, #R_POS0+16]
    add x9, x23, #EN_POS
    stp d0, d1, [x9]
    stp d2, d3, [x9, #16]
    stp d4, d5, [x9, #32]
    ldr w9, [x19, #R_EYE]
    str w9, [x23, #EYE]
    ldp w9, w10, [x19, #R_BODY]
    str w9, [x23, #EN_PBODYYAW]
    str w10, [x23, #EN_BODYYAW]
    ldr w9, [x19, #R_CROUCH]
    cmp w9, #0
    mov w10, #EF2_SNEAK
    csel w9, w10, wzr, ne
    str w9, [x23, #EN_FLAGS]
    ; and as the own player
    ADR x24, pl
    ADR x25, iv
    stp d0, d1, [x24, #PL_POS]
    str d2, [x24, #PL_POS+16]
    stp d3, d4, [x24, #PL_PREV]
    str d5, [x24, #PL_PREV+16]
    ldr d0, [x19, #R_YAW]
    str d0, [x24, #PL_YAW]
    ldr w9, [x19, #R_EYE]
    str w9, [x24, #PL_EYE]
    mov w9, #3
    str w9, [x25, #IV_SELECTED]
    ldr w1, [x19, #R_MAIN]
    add x0, x25, #3*SK_SIZE
    bl held
    ldr w1, [x19, #R_MAIN]
    eor w1, w1, #1
    add x0, x25, #2*SK_SIZE                 ; another slot has it: that is not the hand
    bl held
    ADR x0, hs
    ldr w9, [x19, #R_LEFTY]
    str w9, [x0, #HS_FLAGS]
    mov x1, x24
    mov x2, x25
    ADR x3, vt
    fmov s0, #5.0
    CKCALL _hand_tick
    ADR x9, hs
    ldr d0, [x19, #R_SWING]
    str d0, [x9, #HS_SWOLD]
    mov x0, x24
    CKCALL _entm_be_tick
    ADR x9, body
    cmp w22, #1
    csel x10, x23, xzr, eq
    str x10, [x9]
    ADR x9, there
    mov w10, #1
    str w10, [x9]
    ; draw
    mov x0, x20
    CKCALL _entm_frame
    mov x0, x21
    ADR x1, verts
    ldr s0, [x19, #R_T]
    bl draw
    IS "one quad", w0, #1, x26
    ADR x0, verts
    add x1, x19, #R_QUAD
    mov x2, #EV_SIZE
    mov w3, #4
    MOV32 w10, 0x37FBA882                   ; 3e-5: the camera of the reference turns by a table of sines
    bl near
    CHECK "the hook's corners", x26
    ADR x9, verts                           ; u0 v1, u1 v1, u1 v0, u0 v0
    ldp s0, s1, [x9, #EV_U]
    ldp s2, s3, [x9, #EV_U+EV_SIZE]
    ldp s4, s5, [x9, #EV_U+2*EV_SIZE]
    ldp s6, s7, [x9, #EV_U+3*EV_SIZE]
    fcmp s0, s6
    fccmp s2, s4, #0, eq
    fccmp s1, s3, #0, eq
    fccmp s5, s7, #0, eq
    fccmp s2, s0, #0, eq
    fccmp s1, s5, #0, gt
    cset w0, gt
    CHECK "its picture upright", x26
    ; the line, first alone, then behind two points of somebody else's
    mov x0, x20
    ldp s0, s1, [x19, #R_FOV]
    CKCALL _entm_lines
    ldr w9, [x20, #FP_NLINES]
    IS "32 points", w9, #32, x26
    ldr x0, [x20, #FP_LINES]
    add x1, x19, #R_LINE
    mov x2, #LV_SIZE
    mov w3, #32
    MOV32 w10, 0x3727C5AC                   ; 1e-5
    bl near
    CHECK "where they are", x26
    ldr x9, [x20, #FP_LINES]
    mov w10, #32
    mov w0, #1
2:  ldr w11, [x9, #LV_COLOR]
    MOV32 w12, 0xff000000
    cmp w11, w12
    csel w0, w0, wzr, eq
    add x9, x9, #LV_SIZE
    subs w10, w10, #1
    b.ne 2b
    CHECK "black", x26
    add x19, x19, #R_SIZE
    add x26, x26, #1
    cmp x26, #ROWS
    b.lo 1b
    LEAVE

; frames with no hook, with one of nobody, and with other lines
test_lists:
    ENTER
    ADR x20, frame
    ADR x21, hook
    ADR x22, old
    mov w9, #0x3f800000
    str w9, [x22]
    str w9, [x22, #LV_SIZE+LV_COLOR]
    mov x0, x20
    CKCALL _entm_frame
    str x22, [x20, #FP_LINES]
    mov w9, #2
    str w9, [x20, #FP_NLINES]
    fmov s0, #30.0
    fmov s1, #1.0
    mov x0, x20
    CKCALL _entm_lines
    ldr x9, [x20, #FP_LINES]
    IS "no hook: the others' stay as they are", x9, x22
    ADR x9, there
    str wzr, [x9]
    mov w9, #OWNER
    str w9, [x21, #EN_OWNER]
    mov x0, x21
    ADR x1, verts
    movi d0, #0
    bl draw
    IS "nobody known has it: no hook", w0, #0
    ADR x9, there
    mov w10, #1
    str w10, [x9]
    mov w23, #0
1:  mov x0, x21
    ADR x1, verts
    movi d0, #0
    bl draw
    add w23, w23, #1
    cmp w23, #70
    b.lo 1b
    IS "the seventieth hook is drawn", w0, #1
    mov x0, x20
    fmov s0, #30.0
    fmov s1, #1.0
    CKCALL _entm_lines
    ldr w9, [x20, #FP_NLINES]
    IS "64 lines behind the other one", w9, #2+64*32
    ldr x9, [x20, #FP_LINES]
    ldr w10, [x9]
    ldr w11, [x9, #LV_SIZE+LV_COLOR]
    cmp w10, w11
    mov w12, #0x3f800000
    ccmp w10, w12, #0, eq
    cset w0, eq
    CHECK "which comes first", #0
    str wzr, [x20, #FP_NLINES]
    mov x0, x20
    fmov s0, #30.0
    fmov s1, #1.0
    CKCALL _entm_lines
    ldr w9, [x20, #FP_NLINES]
    IS "told once", w9, #0
    mov x0, x21                             ; drawn, but its frame never asked for lines
    ADR x1, verts
    movi d0, #0
    bl draw
    mov x0, x20
    CKCALL _entm_frame
    mov x0, x20
    fmov s0, #30.0
    fmov s1, #1.0
    CKCALL _entm_lines
    ldr w9, [x20, #FP_NLINES]
    IS "a new frame forgets", w9, #0
    LEAVE

; differ(w0 quads) -> w0 how many of them are not the same in verts and verts2
differ:
    ADR x9, verts
    ADR x10, verts2
    mov w11, w0
    mov w0, #0
1:  cbz w11, 9f
    mov w12, #16
    mov w13, #0
2:  ldr x14, [x9], #8
    ldr x15, [x10], #8
    eor x14, x14, x15
    orr x13, x13, x14
    subs w12, w12, #1
    b.ne 2b
    cmp x13, #0
    cinc w0, w0, ne
    sub w11, w11, #1
    b 1b
9:  ret
; cast(w0 the main hand's a rod, w1 the off hand's, w2 whose hook is out) -> w0 how many quads of a player change, + 1000 when there are
; more or fewer of them.
; x28 = who is drawn: 0 another player, 1 the own from outside, 2 the own hands
cast:
    ENTER
    mov w23, w2
    ADR x19, man
    ADR x24, iv
    mov w21, w0
    mov w22, w1
    add x0, x19, #EN_EQUIP
    mov w1, w21
    bl held
    add x0, x19, #EN_EQUIP+SK_SIZE
    mov w1, w22
    bl held
    add x0, x24, #3*SK_SIZE
    mov w1, w21
    bl held
    add x0, x24, #40*SK_SIZE                ; the off hand's slot
    mov w1, w22
    bl held
    mov w25, #40
1:  ADR x0, hs
    ADR x1, pl
    mov x2, x24
    ADR x3, vt
    fmov s0, #5.0
    CKCALL _hand_tick
    subs w25, w25, #1
    b.ne 1b
    ADR x9, body
    cmp w28, #1
    csel x10, x19, xzr, eq
    str x10, [x9]
    ADR x9, fisher
    mov w10, #-7
    str w10, [x9]
    ADR x1, verts
    bl 5f
    mov w21, w0
    ADR x9, fisher
    str w23, [x9]
    ADR x1, verts2
    bl 5f
    cmp w0, w21
    b.ne 8f
    bl differ
    b 9f
8:  sub w0, w0, w21                         ; a cast rod has another picture: other quads
    cmp w0, #0
    cneg w0, w0, mi
    add w0, w0, #1000
9:  LEAVE
5:  str x30, [sp, #-16]!
    movi d0, #0
    cmp w28, #2
    b.eq 6f
    mov x0, x19
    bl draw
    b 7f
6:  ADR x0, frame
    mov w2, #CAP
    ADR x3, hs
    ADR x4, eo
    ADR x5, pl
    ADR x6, vt
    CKCALL _entm_build_hand
7:  ldr x30, [sp], #16
    ret

test_cast:
    ENTER
    ADR x19, man
    CSTR x0, "minecraft:player"
    bl _ent_find
    str w0, [x19, #EN_TYPE]
    fmov s0, #20.0
    str s0, [x19, #EN_HEALTH]
    mov w9, #EF2_ALIVE
    str w9, [x19, #EN_FLAGS]
    ADR x9, hs
    str wzr, [x9, #HS_FLAGS]
    mov w28, #0
1:  mov w9, #OWNER
    cmp w28, #0
    mov w10, #5
    csel w27, w9, w10, eq                   ; the owner of the hook of who is drawn
    mov w0, #1
    mov w1, #0
    mov w2, w27
    bl cast
    mov w26, w0
    cmp w0, #0
    cset w0, gt
    CHECK "cast rod in the main hand", x28
    mov w0, #0
    mov w1, #1
    mov w2, w27
    bl cast
    cmp w0, #0
    cset w0, gt
    CHECK "in the off hand", x28
    mov w0, #1
    mov w1, #1
    mov w2, w27
    bl cast
    IS "two rods: only the main hand's", w0, w26, x28
    mov w0, #1
    mov w1, #0
    mov w2, #6
    bl cast
    IS "somebody else's hook changes nothing", w0, #0, x28
    add w28, w28, #1
    cmp w28, #3
    b.lo 1b
    LEAVE

FN _main
    ENTER
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbnz w0, 88f
    bl _assets_open
    cbnz w0, 88f
    bl _model_init
    cbnz w0, 88f
    bl _entm_init
    cbnz w0, 88f
    ADR x0, _model_item
    ADR x1, _model_quads
    ADR x2, _model_tint_rgb
    bl _entm_set_models
    CSTR x0, "minecraft:fishing_rod"
    bl _item_find
    ADR x9, rod
    str w0, [x9]
    ADR x0, hs
    mov x1, #1
    mov x2, #2
    bl _hand_init
    bl test_rows
    bl test_lists
    bl test_cast
    ADR x9, worst
    ldr s0, [x9]
    fcvt d0, s0
    sub sp, sp, #16
    str d0, [sp]
    CSTR x0, "worst: %g blocks"
    bl _printf
    mov w0, #10
    bl _putchar
    add sp, sp, #16
    CSTR x0, "entfish"
    bl _t_done
    LEAVE
88: CSTR x0, "SKIP entfish: needs the game's jar and build/pack/26.4.1.pack"
    bl _puts
    mov w0, #0
    LEAVE
