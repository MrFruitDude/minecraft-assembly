; entmodel.s: text of signs, bells, lids, flames. The numbers of the tables come from test/be_ref.py.
;   MCASM_MINECRAFT_DIR=... TN=entbe tools/t.sh entmodel assets font jmath rng pack model item nbt gui text json
.include "test.inc"
.include "parity.inc"
.set CAP, 2048
.zerofill __DATA,__bss,frame,FP_SIZE,4
.zerofill __DATA,__bss,verts,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,ent,EN_SIZE,4
.zerofill __DATA,__bss,be,256,4
.zerofill __DATA,__bss,mtx,64,4
.zerofill __DATA,__bss,style,16,4       ; dye, glow, side, line
.zerofill __DATA,__bss,text_at,8,3
.section __TEXT,__const
.p2align 2
emc: .float 0, 0, 12, 7
     .long 0
eps: .float 0.0002
bell: .float 0.172839, 0.984950
.section __DATA,__const
.p2align 3
.macro SIGN state, back, line, glow, v:vararg
    .section __TEXT,__cstring,cstring_literals
Ls\@: .asciz "\state"
    .section __DATA,__const
    .quad Ls\@
    .long \back, \line, \glow
    .float \v
.endm
.set SI_ROW, 56
.macro FLAME w, h, yaw, n, v:vararg
    .float \w, \h, \yaw
    .long \n
    .float \v
.endm
.set FL_ROW, 64
signs:
    SIGN "minecraft:oak_sign[rotation=0]", 0, 0, 0, 0.458333, 1.041667, 0.546667, 0.458333, 0.958333, 0.546667, 0.520833, 1.041667, 0.546667
    SIGN "minecraft:oak_sign[rotation=3]", 0, 3, 1, 0.440459, 0.729167, 0.479563, 0.440459, 0.645833, 0.479563, 0.464377, 0.729167, 0.537305
    SIGN "minecraft:oak_sign[rotation=10]", 1, 2, 0, 0.437539, 0.833333, 0.503536, 0.437539, 0.750000, 0.503536, 0.481733, 0.833333, 0.547730
    SIGN "minecraft:oak_wall_sign[facing=south]", 0, 1, 0, 0.458333, 0.625000, 0.109167, 0.458333, 0.541667, 0.109167, 0.520833, 0.625000, 0.109167
    SIGN "minecraft:oak_wall_sign[facing=west]", 1, 1, 0, 0.984167, 0.625000, 0.541667, 0.984167, 0.541667, 0.541667, 0.984167, 0.625000, 0.479167
    SIGN "minecraft:oak_wall_sign[facing=north]", 0, 1, 0, 0.541667, 0.625000, 0.890833, 0.541667, 0.541667, 0.890833, 0.479167, 0.625000, 0.890833
    SIGN "minecraft:oak_wall_sign[facing=east]", 0, 1, 1, 0.109688, 0.625000, 0.541667, 0.109688, 0.541667, 0.541667, 0.109688, 0.625000, 0.479167
    SIGN "minecraft:oak_hanging_sign[rotation=5]", 0, 3, 1, 0.453433, 0.178437, 0.419827, 0.453433, 0.065937, 0.419827, 0.421144, 0.178437, 0.497779
    SIGN "minecraft:oak_hanging_sign[rotation=12]", 1, 3, 0, 0.427000, 0.178437, 0.443750, 0.427000, 0.065937, 0.443750, 0.427000, 0.178437, 0.528125
    SIGN "minecraft:oak_wall_hanging_sign[facing=south]", 0, 0, 0, 0.443750, 0.558125, 0.573000, 0.443750, 0.445625, 0.573000, 0.528125, 0.558125, 0.573000
    SIGN "minecraft:oak_wall_hanging_sign[facing=west]", 0, 0, 0, 0.427000, 0.558125, 0.443750, 0.427000, 0.445625, 0.443750, 0.427000, 0.558125, 0.528125
    SIGN "minecraft:oak_wall_hanging_sign[facing=north]", 1, 0, 0, 0.443750, 0.558125, 0.573000, 0.443750, 0.445625, 0.573000, 0.528125, 0.558125, 0.573000
    SIGN "minecraft:oak_wall_hanging_sign[facing=east]", 0, 0, 0, 0.573000, 0.558125, 0.556250, 0.573000, 0.445625, 0.556250, 0.573000, 0.558125, 0.471875
signs_end:
flames:
    FLAME 0.6, 1.8, 0, 5, 0.420000, 0.000000, -0.218400, -0.420000, 1.176000, -0.218400, 0.275562, 1.512000, -0.117600, -0.275562, 2.688000, -0.117600
    FLAME 1.4, 0.9, 130, 2, -0.179498, 0.000000, 1.128683, 1.080366, 2.744000, -0.372764, -0.161548, 0.882000, 1.015814, 0.972329, 3.626000, -0.335488
flames_end:
.text
; blockent.s stands aside: one side has one line
FN _be_sign_line
    ADR x9, style
    ldp w10, w11, [x9, #8]
    mov x0, #0
    cmp w1, w10
    ccmp w2, w11, #0, eq
    b.ne 1f
    ADR x9, text_at
    ldr x0, [x9]
1:  ret
FN _be_sign_style
    ADR x9, style
    ldp w0, w1, [x9]
    mov w2, #0
    ret
; near(x0 a, x1 b, w2 count) -> x0 1 when all are within eps
near:
    ADR x9, eps
    ldr s4, [x9]
    mov w10, #1
1:  ldr s0, [x0], #4
    ldr s1, [x1], #4
    fabd s0, s0, s1
    fcmp s0, s4
    csel w10, w10, wzr, ls
    subs w2, w2, #1
    b.ne 1b
    mov w0, w10
    ret
; place(x0 cstr state): that block at 0, 0, 0 as a BE
place:
    ENTER
    bl _st_find
    ADR x9, be
    str w0, [x9, #BE_STATE]
    LEAVE
; build(s0 partial) -> w0 quads
build:
    stp x29, x30, [sp, #-16]!
    ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    ADR x3, be
    ADR x4, emc
    CKCALL _entm_build_be
    ldp x29, x30, [sp], #16
    ret
; event(w0 value) for the block in be
event:
    ENTER
    mov w20, w0
    ADR x19, be
    ldr w0, [x19, #BE_STATE]
    bl _st_rec
    ldrh w1, [x0, #ST_BLOCK]
    add x0, x19, #BE_POS
    mov w2, #1
    mov w3, w20
    CKCALL _entm_block_event
    LEAVE
; ticks(w0 n)
ticks:
    ENTER
    mov w19, w0
1:  cbz w19, 2f
    mov x0, #0
    CKCALL _entm_be_tick
    sub w19, w19, #1
    b 1b
2:  LEAVE
; open(s0 partial, s1 expected) -> x0 1 when the lid is that far open
open:
    ENTER
    fmov s8, s1
    ADR x0, be
    CKCALL _entm_be_open
    fabd s0, s0, s8
    ADR x9, eps
    ldr s1, [x9]
    fcmp s0, s1
    cset x0, ls
    LEAVE
.macro OPEN name, partial, want
    LF_ s0, \partial
    LF_ s1, \want
    bl open
    CHECK "\name", x0
.endm
.macro LF_ r, v
    .section __TEXT,__literal4,4byte_literals
    .p2align 2
Lk\@: .float \v
    .text
    adrp x9, Lk\@@PAGE
    ldr \r, [x9, Lk\@@PAGEOFF]
.endm

test_signs:
    ENTER 32
    CSTR x0, "Hi"
    ADR x9, text_at
    str x0, [x9]
    ADR x19, signs
    mov w20, #0
1:  ldr x0, [x19]
    bl place
    ldp w9, w10, [x19, #8]
    ldr w21, [x19, #16]
    ADR x11, style
    mov w12, #14                    ; red
    stp w12, w21, [x11]
    stp w9, w10, [x11, #8]
    fmov s0, #0.5
    bl build
    mov w22, w0
    mov w9, #2                      ; two letters, eight times more around glowing ones
    mov w10, #18
    cmp w21, #0
    csel w9, w9, w10, eq
    cmp w22, w9
    cset x0, eq
    CHECK "sign: quads", x20
    sub w9, w22, #2                 ; the text comes last
    ADR x23, verts
    add x23, x23, x9, lsl #7
    mov x0, x23
    add x1, x19, #20
    mov w2, #3
    bl near
    mov w24, w0
    add x0, x23, #EV_SIZE
    add x1, x19, #32
    mov w2, #3
    bl near
    and w24, w24, w0
    add x0, x23, #128
    add x1, x19, #44
    mov w2, #3
    bl near
    and w0, w0, w24
    CHECK "sign: place", x20
    ldp w10, w11, [x23, #EV_COLOR]
    MOV32 w12, 0xFF000066           ; 255 * 0.4
    MOV32 w13, 0xFF0000FF
    cmp w21, #0
    csel w12, w12, w13, eq
    mov w13, #0xC7                  ; sky 12, block 7
    mov w14, #0xFF
    csel w13, w13, w14, eq
    cmp w10, w12
    ccmp w11, w13, #0, eq
    cset x0, eq
    CHECK "sign: colour and light", x20
    ldr w10, [x23, #EV_LAYER]
    mov w11, #1<<28
    cmp w10, w11
    cset x0, eq
    CHECK "sign: glyphs of the GUI atlas", x20
    cbz w21, 2f
    ADR x9, verts                   ; the first copy: up and left by a pixel, dark, 0.05 pixels behind
    ldr w10, [x9, #EV_COLOR]
    MOV32 w12, 0xFF000066
    cmp w10, w12
    cset x0, eq
    CHECK "sign: outline", x20
2:  add w20, w20, #1
    add x19, x19, #SI_ROW
    ADR x9, signs_end
    cmp x19, x9
    b.lo 1b
    ; black that glows: black with its own outline, from far too
    CSTR x0, "minecraft:oak_sign"
    bl place
    ADR x11, style
    mov w12, #15
    mov w13, #1
    stp w12, w13, [x11]
    stp wzr, wzr, [x11, #8]
    movi d0, #0
    bl build
    ADR x9, verts
    ldr w10, [x9, #EV_COLOR]
    MOV32 w12, 0xFFCCEBF0
    cmp w10, w12
    ccmp w0, #18, #0, eq
    ldr w10, [x9, #16*128+EV_COLOR]
    mov w12, #0xFF000000
    ccmp w10, w12, #0, eq
    cset x0, eq
    CHECK "black glows", x10
    ADR x9, frame                   ; 20 blocks away
    fmov d0, #20.0
    str d0, [x9, #FP_CAMX]
    movi d0, #0
    bl build
    cmp w0, #18
    cset x0, eq
    CHECK "black, 20 blocks away", x0
    ADR x11, style
    mov w12, #14
    str w12, [x11]
    movi d0, #0
    bl build
    cmp w0, #2
    cset x0, eq
    CHECK "red, 20 blocks away", x0
    ADR x9, frame
    mov w10, #65
    scvtf d0, w10
    str d0, [x9, #FP_CAMX]
    movi d0, #0
    bl build
    cmp w0, #0
    cset x0, eq
    CHECK "65 blocks away", x0
    ADR x9, frame
    str xzr, [x9, #FP_CAMX]
    ; W is 6 wide: 15 fit into 90, 10 into the 60 of a hanging sign
    CSTR x0, "WWWWWWWWWWWWWWWWWWWWWWWWWWWWWW"
    ADR x9, text_at
    str x0, [x9]
    ADR x11, style
    str wzr, [x11, #4]
    movi d0, #0
    bl build
    cmp w0, #15
    cset x0, eq
    CHECK "a line that is too long", x0
    CSTR x0, "minecraft:oak_hanging_sign"
    bl place
    movi d0, #0
    bl build
    cmp w0, #10
    cset x0, eq
    CHECK "the same on a hanging sign", x0
    CSTR x0, ""
    ADR x9, text_at
    str x0, [x9]
    movi d0, #0
    bl build
    cmp w0, #0
    cset x0, eq
    CHECK "no text", x0
    LEAVE

test_bell:
    ENTER
    CSTR x0, "minecraft:bell[attachment=floor,facing=north]"
    bl place
    movi d0, #0
    bl build
    cmp w0, #12                     ; two boxes
    cset x0, eq
    CHECK "bell: quads", x0
    mov w20, #2                     ; north, south, west, east
1:  mov w0, w20
    bl event
    CHECK "bell: event", x0
    mov w0, #3
    bl ticks
    fmov s0, #0.5
    bl build
    CSTR x0, "bell_body"
    ADR x1, mtx
    CKCALL _entm_part
    ; its own +y leans: x turned by +a sends y to +z, z turned by +a sends y to -x
    ADR x9, bell
    ldp s2, s3, [x9]
    fneg s4, s2
    movi d5, #0
    cmp w20, #3
    fcsel s6, s4, s2, ne            ; z of the lean: north -, south +
    cmp w20, #3
    fcsel s6, s6, s5, ls
    fcsel s7, s5, s2, ls            ; x of the lean: east, z turned by -a, +
    cmp w20, #4
    fcsel s7, s4, s7, eq            ; west -
    str s7, [sp, #-16]!
    stp s3, s6, [sp, #4]
    ADR x0, mtx+16
    mov x1, sp
    mov w2, #3
    bl near
    add sp, sp, #16
    CHECK "bell: lean", x20
    add w20, w20, #1
    cmp w20, #6
    b.lo 1b
    mov w0, #47                     ; 50 ticks after the hit it hangs still
    bl ticks
    fmov s0, #0.5
    bl build
    CSTR x0, "bell_body"
    ADR x1, mtx
    CKCALL _entm_part
    ADR x9, mtx
    ldr s0, [x9, #20]
    fmov s1, #1.0
    fcmp s0, s1
    cset x0, eq
    CHECK "bell: rest", x0
    LEAVE

test_lids:
    ENTER
    CSTR x0, "minecraft:chest[facing=north]"
    bl place
    OPEN "chest: closed", 0.5, 0
    mov w0, #1
    bl event
    mov w0, #3
    bl ticks
    OPEN "chest: opening", 0.5, 0.25
    mov w0, #20
    bl ticks
    OPEN "chest: open", 0.5, 1.0
    movi d0, #0
    bl build
    cmp w0, #18
    cset x0, eq
    CHECK "chest: quads", x0
    mov w0, #0
    bl event
    mov w0, #1
    bl ticks
    OPEN "chest: closing", 0.5, 0.95
    mov w0, #12
    bl ticks
    OPEN "chest: closed again", 0.5, 0
    CSTR x0, "minecraft:red_shulker_box"
    bl place
    mov w0, #1
    bl event
    mov w0, #2
    bl ticks
    OPEN "box: opening", 0.5, 0.15
    mov w0, #2                      ; a second player
    bl event
    mov w0, #12
    bl ticks
    OPEN "box: open", 0.5, 1.0
    mov w0, #0
    bl event
    mov w0, #4
    bl ticks
    OPEN "box: closing", 1.0, 0.6
    mov w0, #12
    bl ticks
    OPEN "box: closed", 0.5, 0
    CSTR x0, "minecraft:stone"
    bl place
    mov w0, #1
    bl event
    cmp w0, #0
    cset x0, eq
    CHECK "stone has no events", x0
    movi d0, #0
    bl build
    cmp w0, #0
    cset x0, eq
    CHECK "stone is not drawn", x0
    CSTR x0, "minecraft:chest"
    bl place
    mov w0, #1
    bl event
    mov w0, #5
    bl ticks
    CKCALL _entm_be_clear
    OPEN "forgotten", 0.5, 0
    LEAVE

; count(w0 quads) -> w0 those with a tile and block light 15, x1 the first
fire_quads:
    ADR x9, verts
    mov w10, #0
    mov x1, #0
1:  cbz w0, 3f
    ldp w11, w12, [x9, #EV_LAYER]
    ldr w13, [x9, #EV_LIGHT]
    tbz w11, #29, 2f
    cmp w13, #0xCF
    b.ne 2f
    add w10, w10, #1
    cmp x1, #0
    csel x1, x9, x1, eq
2:  add x9, x9, #128
    sub w0, w0, #1
    b 1b
3:  mov w0, w10
    ret
; burn(x0 cstr type, w1 fire ticks, w2 HD_FLAGS): built at 0, 0, 0 -> w0 flames, x1 the first
burn:
    ENTER
    mov x20, x0
    mov w21, w1
    mov w22, w2
    ADR x19, ent
    mov x0, x20
    bl _ent_find
    str w0, [x19, #EN_TYPE]
    str w21, [x19, #EN_FIRE]
    str w22, [x19, #EN_DATA0+8]
    mov w9, #EF2_ALIVE
    str w9, [x19, #EN_FLAGS]
    ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    mov x3, x19
    fmov s0, #0.5
    ADR x4, emc
    CKCALL _entm_build
    bl fire_quads
    LEAVE
test_flames:
    ENTER
    ADR x19, flames
    mov w20, #0
1:  ADR x9, ent
    ldp s0, s1, [x19]
    stp s0, s1, [x9, #EN_WIDTH]
    ldr w10, [x19, #8]
    ADR x9, emcw
    str w10, [x9]
    CSTR x0, "minecraft:zombie"
    mov w1, #20
    bl burn_yaw
    mov x21, x1
    ldr w9, [x19, #12]
    cmp w0, w9
    cset x0, eq
    CHECK "flames: layers", x20
    cbz x21, 2f
    ldr w22, [x19, #12]
    sub w22, w22, #1
    mov x0, x21
    add x1, x19, #16
    mov w2, #3
    bl near
    mov w23, w0
    add x0, x21, #2*EV_SIZE
    add x1, x19, #28
    mov w2, #3
    bl near
    and w23, w23, w0
    add x24, x21, x22, lsl #7
    mov x0, x24
    add x1, x19, #40
    mov w2, #3
    bl near
    and w23, w23, w0
    add x0, x24, #2*EV_SIZE
    add x1, x19, #52
    mov w2, #3
    bl near
    and w0, w0, w23
    CHECK "flames: place", x20
2:  add w20, w20, #1
    add x19, x19, #FL_ROW
    ADR x9, flames_end
    cmp x19, x9
    b.lo 1b
    CSTR x0, "minecraft:zombie"
    mov w1, #0
    mov w2, #0
    bl burn
    cmp w0, #0
    cset x0, eq
    CHECK "no fire", x0
    CSTR x0, "minecraft:magma_cube"
    mov w1, #20
    mov w2, #0
    bl burn
    cmp w0, #0
    cset x0, eq
    CHECK "a magma cube does not burn", x0
    CSTR x0, "minecraft:blaze"
    mov w1, #0
    mov w2, #1
    bl burn
    cmp w0, #0
    cset x0, ne
    CHECK "a charged blaze", x0
    CSTR x0, "minecraft:blaze"
    mov w1, #20
    mov w2, #0
    bl burn
    cmp w0, #0
    cset x0, eq
    CHECK "a calm blaze", x0
    LEAVE
.zerofill __DATA,__bss,emcw,32,4
; as burn, with the light of emc and the yaw in emcw
burn_yaw:
    ENTER
    mov x19, x0
    mov w20, w1
    ADR x9, emc
    ADR x10, emcw
    ldp w11, w12, [x9, #8]
    stp w11, w12, [x10, #8]
    ADR x22, ent
    mov x0, x19
    bl _ent_find
    str w0, [x22, #EN_TYPE]
    str w20, [x22, #EN_FIRE]
    str wzr, [x22, #EN_DATA0+8]
    mov w9, #EF2_ALIVE
    str w9, [x22, #EN_FLAGS]
    ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    mov x3, x22
    fmov s0, #0.5
    ADR x4, emcw
    CKCALL _entm_build
    bl fire_quads
    LEAVE

; quads(x0 cstr type, w1 HD_A, w2 HD_FLAGS, w3 HD_E): one at 0, 0, 0 that does not burn -> w0
quads:
    ENTER
    mov x20, x0
    mov w21, w1
    mov w22, w2
    mov w23, w3
    ADR x19, ent
    bl _ent_find
    str w0, [x19, #EN_TYPE]
    str wzr, [x19, #EN_FIRE]
    str w21, [x19, #EN_DATA0]
    str w22, [x19, #EN_DATA0+8]
    str w23, [x19, #EN_DATA0+20]
    mov w9, #7
    str w9, [x19, #EN_AGE]
    mov w9, #EF2_ALIVE
    str w9, [x19, #EN_FLAGS]
    ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    mov x3, x19
    fmov s0, #0.5
    ADR x4, emc
    CKCALL _entm_build
    LEAVE
; SHAKES name, type, HD_A, flags, HD_E, 1 = it does: the first corner is elsewhere than without them
.macro SHAKES name, type, a, flags, e, yes
    CSTR x0, "minecraft:\type"
    mov w1, #0
    mov w2, #\flags
    mov w3, #0
    bl quads
    ADR x9, verts
    ldr x24, [x9]
    CSTR x0, "minecraft:\type"
    mov w1, #\a
    mov w2, #\flags
    mov w3, #\e
    bl quads
    ADR x9, verts
    ldr x9, [x9]
    cmp x9, x24
    cset x0, ne
    cmp x0, #\yes
    cset x0, eq
    CHECK "\name", x9
.endm
.macro LIT type, want
    CSTR x0, "minecraft:\type"
    mov w1, #1
    mov w2, #0
    mov w3, #0
    bl quads
    ADR x9, verts
    ldr w10, [x9, #EV_LIGHT]
    and w10, w10, #0xff
    cmp w10, #\want
    ccmp w0, #0, #4, eq
    cset x0, ne
    CHECK "light of \type", x10
.endm
test_hostile:
    ENTER
    ; docs/PARITY-hostile.md, mob_light.rs mob_packed_light, projectiles.rs block_light_override
    SHAKES "husk in snow", husk, 0, 0, 5, 1
    SHAKES "drowned in snow", drowned, 0, 0, 5, 1
    SHAKES "zombie in water", zombie, 5, 0, 0, 1
    SHAKES "piglin", piglin, 5, 0, 0, 1
    SHAKES "hoglin", hoglin, 5, 0, 0, 1
    SHAKES "immune piglin", piglin, 5, 1048576, 0, 0
    LIT blaze, 0xCF
    LIT magma_cube, 0xCF
    LIT glow_squid, 0xCF
    LIT shulker_bullet, 0xCF
    LIT dragon_fireball, 0xFF
    LIT small_fireball, 0xCF
    LIT wither_skull, 0xCF
    LIT snowball, 0xC7
    LIT zombie, 0xC7
    ADR x19, ent                    ; a zombie villager: level 284, profession + 1 292, type 296
    mov w9, #3
    str w9, [x19, #EN_DATA0+4]
    mov w9, #1
    str w9, [x19, #EN_DATA0+12]
    mov w9, #4
    str w9, [x19, #EN_DATA0+16]
    CSTR x0, "minecraft:zombie_villager"
    mov w1, #0
    mov w2, #0
    mov w3, #0
    bl quads
    mov w20, w0
    mov w9, #14                     ; toolsmith: its clothes and the badge on top
    str w9, [x19, #EN_DATA0+12]
    CSTR x0, "minecraft:zombie_villager"
    mov w1, #0
    mov w2, #0
    mov w3, #0
    bl quads
    cmp w0, w20
    cset x0, hi
    CHECK "clothes of a zombie villager", x20
    LEAVE

FN _main
    ENTER 16
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbnz w0, 8f
    bl _assets_open
    cbnz w0, 8f
    bl _model_init
    cbnz w0, 8f
    bl _entm_init
    cbnz w0, 8f
    bl _gui_open
    bl _text_open
    GOT x0, _model_item
    GOT x1, _model_quads
    GOT x2, _model_tint_rgb
    bl _entm_set_models
    bl test_signs
    bl test_bell
    bl test_lids
    bl test_flames
    bl test_hostile
    CSTR x0, "entbe"
    bl _t_done
    LEAVE
8:  CSTR x0, "SKIP entbe: needs the game's jar and build/pack/26.4.1.pack"
    bl _puts
    mov w0, #0
    LEAVE
