; entmodel.s: leads. Every corner of the band between a mob or boat and who holds it, its colours and its light.
; The rows come from test/rope_ref.py. sh build/t_entmodel/rope.sh, or
;   python3 -I test/rope_ref.py > build/t_entrope/rows.inc
;   MCASM_MINECRAFT_DIR=... TN=entrope tools/t.sh entmodel assets font jmath rng pack model item nbt gui text json
.include "test.inc"
.include "parity.inc"
.set CAP, 4096
.set LAY_SOLID, 17
.set HS_FLAGS, 72
.set EYE, 2000                              ; of our entities: the eye height
.set EREC, 132                              ; bytes of a row's entity
.zerofill __DATA,__bss,frame,FP_SIZE,4
.zerofill __DATA,__bss,verts,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,ents,3*4096,4        ; the mob, who holds it, another one
.zerofill __DATA,__bss,eo,32,4
.zerofill __DATA,__bss,pl,PL_SIZE+64,4
.zerofill __DATA,__bss,hs,512,4
.zerofill __DATA,__bss,iv,8192,4
.zerofill __DATA,__bss,vt,512,4
.zerofill __DATA,__bss,body,8,3             ; what _view_body answers
.zerofill __DATA,__bss,there,4,2            ; how many of the entities _ent_by_id knows
.zerofill __DATA,__bss,worst,4,2
.include "build/t_entrope/rows.inc"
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
    ADR x9, ents
    ADR x10, there
    ldr w10, [x10]
1:  cbz w10, 2f
    ldr w11, [x9, #EN_ID]
    cmp w11, w0
    b.eq 3f
    add x9, x9, #4096
    sub w10, w10, #1
    b 1b
2:  mov x9, #0
3:  mov x0, x9
    ret
FN _world_get_light
    add w9, w0, w0, lsl #1                  ; sky 3x + 5y + 7z, block x + 2y + 11z
    add w10, w1, w1, lsl #2
    add w9, w9, w10
    lsl w10, w2, #3
    sub w10, w10, w2
    add w9, w9, w10
    mov w11, #11
    mul w10, w2, w11
    add w10, w10, w0
    add w10, w10, w1, lsl #1
    and w0, w10, #15
    bfi w0, w9, #4, #4
    ret
; make(x0 EN*, x1 cstr type, x2 row, w3 id)
make:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    mov x1, #4096
    bl _bzero
    mov x0, x20
    bl _ent_find
    stp w22, w0, [x19]
    MOV32 w9, 0x9E3779B1
    mul w9, w9, w22
    str x9, [x19, #EN_UUID]
    ldp q0, q1, [x21]
    ldp q2, q3, [x21, #32]
    ldr d4, [x21, #64]
    stp q0, q1, [x19, #EN_POS]              ; pos, prev, vel follow each other
    str q2, [x19, #EN_POS+32]
    str q3, [x19, #EN_POS+48]
    str d4, [x19, #EN_POS+64]
    add x21, x21, #72
    ldp w9, w10, [x21]
    stp w9, w10, [x19, #EN_YAW]
    ldp w9, w10, [x21, #8]
    stp w9, w10, [x19, #EN_PYAW]
    ldp w9, w10, [x21, #16]
    str w9, [x19, #EN_BODYYAW]
    str w10, [x19, #EN_PBODYYAW]
    ldp w9, w10, [x21, #24]
    stp w9, w10, [x19, #EN_WIDTH]
    ldp w9, w10, [x21, #32]
    str w9, [x19, #EYE]
    str w10, [x19, #EN_DATA0+36]
    ldp w9, w10, [x21, #40]
    str w9, [x19, #EN_FLAGS]
    str w10, [x19, #EN_DATA0+4]
    ldp w9, w10, [x21, #48]
    str w9, [x19, #EN_DATA0+8]
    str w10, [x19, #EN_DATA0+12]
    ldr w9, [x21, #56]
    str w9, [x19, #EN_AGE]
    fmov s0, #8.0
    str s0, [x19, #EN_HEALTH]
    LEAVE
; draw(s0 partial) -> w0 quads. The camera is at the origin
draw:
    ENTER
    fmov s8, s0
    ADR x20, frame
    mov x0, x20
    CKCALL _entm_frame
    mov x0, x20
    ADR x1, verts
    mov w2, #CAP
    ADR x3, ents
    fmov s0, s8
    ADR x4, eo
    CKCALL _entm_build
    mov w21, w0
    mov x0, x20
    CKCALL _entm_frame_end
    mov w0, w21
    LEAVE
; after(x0 cstr) -> x0 what follows it, a multiple of 8
after:
    ldrb w9, [x0], #1
    cbnz w9, after
    add x0, x0, #7
    and x0, x0, #~7
    ret
.macro IS text, reg, val, i=#0
    cmp \reg, \val
    cset w0, eq
    CHECK "\text", \i
.endm

; compare(x0 EV*, x1 rows, w2 quads, w3 light) -> w0 bits: 1 places, 2 colours, 4 light, no picture
compare:
    mov w4, #7
    ADR x9, worst
    ldr s7, [x9]
1:  cbz w2, 3f
    ldr w5, [x1], #4
    mov w6, #4
2:  ldr d0, [x0]
    ldr s1, [x0, #8]
    mov v0.d[1], v1.d[0]
    ldr d2, [x1], #8
    ldr s3, [x1], #4
    mov v2.d[1], v3.d[0]
    fabd v0.4s, v0.4s, v2.4s
    mov v0.s[3], wzr
    fmaxv s0, v0.4s
    fmax s7, s7, s0
    MOV32 w10, 0x37A7C5AC                   ; 2e-5
    fmov s1, w10
    fcmp s0, s1
    b.ls 21f
    and w4, w4, #~1
21: ldr w10, [x0, #EV_COLOR]
    cmp w10, w5
    b.eq 22f
    and w4, w4, #~2
22: ldr w10, [x0, #EV_LIGHT]
    ldr w11, [x0, #EV_LAYER]
    cmp w10, w3
    b.ne 23f
    cmp w11, #1<<LAY_SOLID
    b.eq 24f
23: and w4, w4, #~4
24: add x0, x0, #EV_SIZE
    subs w6, w6, #1
    b.ne 2b
    sub w2, w2, #1
    b 1b
3:  str s7, [x9]
    mov w0, w4
    ret

test_ropes:
    ENTER 16
    ADR x25, ropes
    mov x26, #0
1:  ldr x0, [x25], #8
    cbz x0, 9f
    bl after
    mov x24, x0
    bl after
    mov x23, x0
    bl after
    mov x22, x0
    ADR x19, ents
    add x20, x19, #4096
    ADR x9, there
    mov w10, #2
    str w10, [x9]
    mov x0, x19
    mov x1, x24
    mov x2, x22
    add w3, w26, w26
    add w3, w3, #100
    bl make
    mov x0, x20
    mov x1, x23
    add x2, x22, #EREC
    add w3, w26, w26
    add w3, w3, #101
    bl make
    add x22, x22, #2*EREC
    ldr s8, [x22]
    ldp w27, w28, [x22, #4]                 ; the own player's, quads
    ADR x9, body
    str xzr, [x9]
    ADR x21, pl                             ; the own player has the same place and look
    ldp q0, q1, [x20, #EN_POS]
    ldr q2, [x20, #EN_POS+32]
    str q0, [x21, #PL_POS]
    str d1, [x21, #PL_POS+16]
    ext v3.16b, v1.16b, v2.16b, #8
    str q3, [x21, #PL_PREV]
    mov d4, v2.d[1]
    str d4, [x21, #PL_PREV+16]
    ldr w9, [x20, #EN_YAW]
    str w9, [x21, #PL_YAW]
    ldr w9, [x20, #EN_PITCH]
    str w9, [x21, #PL_PITCH]
    ldr w9, [x20, #EYE]
    str w9, [x21, #PL_EYE]
    ldr w9, [x20, #EN_DATA0+36]
    ubfx w9, w9, #1, #1
    ADR x0, hs
    str w9, [x0, #HS_FLAGS]
    mov x1, x21
    ADR x2, iv
    ADR x3, vt
    fmov s0, #5.0
    CKCALL _hand_tick
    mov x0, x21
    CKCALL _entm_be_tick
    fmov s0, s8
    bl draw                                 ; nobody holds it
    mov w21, w0
    mov x0, x19
    ldr w1, [x20, #EN_ID]
    cmp w27, #0
    csinv w1, w1, wzr, eq
    CKCALL _entm_leash
2:  fmov s0, s8
    bl draw
    sub w0, w0, w21
    IS "as many quads more", w0, w28, x26
    b.ne 8f
    ADR x0, verts
    add x0, x0, x21, lsl #7
    add x1, x22, #16
    mov w2, w28
    ldr w3, [x22, #12]
    bl compare
    str w0, [sp]
    and w0, w0, #1
    CHECK "where its corners are", x26
    ldr w0, [sp]
    ubfx w0, w0, #1, #1
    CHECK "dark and light in turn", x26
    ldr w0, [sp]
    ubfx w0, w0, #2, #1
    CHECK "the light between both ends", x26
    cbnz w27, 8f                            ; and once more, a player's own body seen from outside
    mov w27, #1
    mov x0, x23
    CSTR x1, "minecraft:player"
    bl _strcmp
    cbnz w0, 8f
    ADR x9, body
    str x20, [x9]
    mov x0, x19
    mov w1, #-1
    CKCALL _entm_leash
    b 2b
8:  mov x0, x19
    mov w1, #0
    CKCALL _entm_leash
    fmov s0, s8
    bl draw
    IS "let go", w0, w21, x26
    add x26, x26, #1
    b 1b
9:  LEAVE

; test_who: the table
test_who:
    ENTER
    ADR x25, ropes
    ldr x0, [x25]
    bl after
    mov x21, x0
    bl after
    bl after
    mov x22, x0
    ADR x19, ents
    add x20, x19, #4096
    ADR x23, there
    mov w9, #2
    str w9, [x23]
    ADR x9, body
    str xzr, [x9]
.irp e, x19, x20
    mov x0, \e
    mov x1, x21
    mov x2, x22
    mov w3, #7
.ifc \e, x20
    mov w3, #8
.endif
    bl make
.endr
    movi d0, #0
    bl draw
    mov w24, w0
    mov x0, x19
    CKCALL _entm_leashed
    IS "nobody at first", w0, #0
    mov x0, x19
    mov w1, #8
    CKCALL _entm_leash
    mov x0, x20
    mov w1, #7
    CKCALL _entm_leash
    mov x0, x19
    CKCALL _entm_leashed
    IS "held by the other", w0, #8
    movi d0, #0
    bl draw
    sub w0, w0, w24
    IS "a lead", w0, #48
    mov w9, #1
    str w9, [x23]
    movi d0, #0
    bl draw
    IS "none when who holds it is not there", w0, w24
    mov w9, #2
    str w9, [x23]
    mov x0, x19                             ; the first of two goes, the other stays
    mov w1, #0
    CKCALL _entm_leash
    mov x0, x19
    CKCALL _entm_leashed
    IS "let go", w0, #0
    mov x0, x20
    CKCALL _entm_leashed
    IS "the other one is still held", w0, #7
    ldr x9, [x20, #EN_UUID]
    mvn x9, x9
    str x9, [x20, #EN_UUID]
    mov x0, x20
    CKCALL _entm_leashed
    IS "another mob with the same number is not", w0, #0
    add x25, x19, #8192                     ; 3000 come and go, and the first is still held
    mov x0, x19
    mov w1, #8
    CKCALL _entm_leash
    mov w26, #0
1:  add w9, w26, #1000
    str w9, [x25, #EN_ID]
    str x9, [x25, #EN_UUID]
    mov x0, x25
    mov w1, #8
    CKCALL _entm_leash
    add w26, w26, #1
    cmp w26, #3000
    b.lo 1b
    mov x0, x19
    CKCALL _entm_leashed
    IS "one that is there is kept", w0, #8
    mov x0, x25
    CKCALL _entm_leashed
    IS "there is room for a new one", w0, #8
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
    bl test_ropes
    bl test_who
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
    CSTR x0, "entrope"
    bl _t_done
    LEAVE
88: CSTR x0, "SKIP entrope: needs the game's jar and build/pack/26.4.1.pack"
    bl _puts
    mov w0, #0
    LEAVE
