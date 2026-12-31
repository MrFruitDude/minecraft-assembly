; entmodel.s against Horizon itself: the poses that tools/oracle2 wrote (em_pose.bin), every corner of the body under
; its matrices. sh build/t_entmodel/fix.sh:
;   python3 -I test/entpose_fix.py em_pose.bin entity-models.json build/t_entfix/ref.bin
;   MCASM_MINECRAFT_DIR=... TN=entfix tools/t.sh entmodel assets font jmath rng pack model item nbt json
.include "test.inc"
.include "parity.inc"
.set CAP, 8192
.set RC_NAME, 0
.set RC_NF, 32
.set RC_NP, 36
.set RC_NC, 40
.set RC_OVER, 44
.set RC_PART, 48
.set RC_CASE, 52
.set RC_BITS, 56
.set RC_MOUNT, 60
.set RC_SIZE, 80
.zerofill __DATA,__bss,frame,FP_SIZE,4
.zerofill __DATA,__bss,verts,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,ent,EN_SIZE,4
.zerofill __DATA,__bss,mtx,64,4
.zerofill __DATA,__bss,worst,16,4
.set AI_USING, 100                  ; aicore.s
.zerofill __DATA,__bss,first,4,2
.zerofill __DATA,__bss,steed,EN_SIZE,4
.zerofill __DATA,__bss,steed_on,4,2     ; 1: what they ride is there
.zerofill __DATA,__bss,want,64,4
.zerofill __DATA,__bss,seat,32,3        ; ridewire.s RD: next, who, on
.globl _ride_list
.zerofill __DATA,__common,_ride_list,8,3
.zerofill __DATA,__bss,brain,4096,4
.zerofill __DATA,__bss,rides,16,3   ; i32 id of the one that rides; const f32[5] for _mount_draw
.section __TEXT,__const
.p2align 2
emc: .float 0, 0, 12, 7
     .long 0
eps: .float 0.0006
.data
.p2align 3
loaded:                             ; CM: {minecraft:charged_projectiles: [{id: "minecraft:arrow"}]}
    .long 1000000, 1f-0f
    .quad 1
0:  .byte 10, 0, 0
    .byte 9, 0, 29
    .ascii "minecraft:charged_projectiles"
    .byte 10, 0, 0, 0, 1
    .byte 8, 0, 2
    .ascii "id"
    .byte 0, 15
    .ascii "minecraft:arrow"
    .byte 0, 0
1:
.text
; vehicle.s and mount.s
FN _veh_of
    ADR x9, rides
    ldr w9, [x9]
    cmp w9, w0
    cset w0, eq
    ret
FN _mount_draw
    ADR x9, rides
    ldr x1, [x9, #8]
    mov w0, #0
    ret
; entity.s and play.s: only number 1 and number 9 are there
FN _ent_by_id
    cmp w0, #1
    b 1f
FN _play_ent
    cmp w0, #9
1:  cset w9, eq
    ADR x10, steed_on
    ldr w10, [x10]
    ADR x0, steed
    tst w9, w10
    csel x0, x0, xzr, ne
    ret
; near(x0 a, x1 b, w2 count) -> w0 1 when all within eps, s6 the largest difference here
near:
    ADR x9, eps
    ldr s4, [x9]
    ADR x9, worst
    ldr s5, [x9]
    movi d6, #0
    mov w10, #1
1:  ldr s0, [x0], #4
    ldr s1, [x1], #4
    fabd s0, s0, s1
    fmax s6, s6, s0                 ; a NaN stays
    fcmp s0, s4
    csel w10, w10, wzr, ls
    subs w2, w2, #1
    b.ne 1b
    fmax s5, s5, s6
    str s5, [x9]
    mov w0, w10
    ret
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
    GOT x0, _model_item
    GOT x1, _model_quads
    GOT x2, _model_tint_rgb
    bl _entm_set_models
    CSTR x0, "build/t_entfix/ref.bin"
    mov x1, sp
    bl _rt_read_file
    cbz x0, 8f
    bl reference
    bl riders
    bl loading
    bl slides
    bl shots
    bl bright
    ADR x9, worst
    ldr s0, [x9]
    fcvt d0, s0
    str d0, [sp, #-16]!
    CSTR x0, "worst difference %g blocks\n"
    bl _printf
    add sp, sp, #16
    CSTR x0, "entfix"
    bl _t_done
    LEAVE
8:  CSTR x0, "SKIP entfix: needs the game's jar, build/pack/26.4.1.pack and build/t_entfix/ref.bin (test/entpose_fix.py)"
    bl _puts
    mov w0, #0
    LEAVE
reference:
    ENTER 80
    mov x19, x0
    ADR x20, ent
    mov w28, #0
1:  ldrb w9, [x19]
    cbz w9, 9f
    mov x0, x20
    mov w1, #0
    mov x2, #EN_SIZE
    bl _memset
    CSTR x9, "minecraft:"
    ldr x10, [x9]
    ldrh w11, [x9, #8]
    str x10, [sp]
    strh w11, [sp, #8]
    add x0, sp, #10
    mov x1, x19
    bl _strcpy
    mov x0, sp
    bl _ent_find
    str w0, [x20, #EN_TYPE]
    ldr w9, [x19, #RC_NF]
    add x21, x19, #RC_SIZE
2:  ldp w10, w11, [x21], #8
    str w11, [x20, x10]
    subs w9, w9, #1
    b.ne 2b
    ldr w26, [x19, #RC_BITS]
    ldr w27, [x19, #RC_CASE]
    ADR x9, rides
    ldr w10, [x20, #EN_ID]
    tst w26, #1
    csinv w10, w10, wzr, ne
    str w10, [x9]
    add x10, x19, #RC_MOUNT
    str x10, [x9, #8]
    ADR x9, brain
    str x9, [x20, #EN_AI]
    ubfx w10, w26, #8, #8
    str w10, [x9, #AI_USING]
    tbz w26, #1, 3f
    ADR x9, loaded
    add x10, x20, #EN_EQUIP
    str x9, [x10, #SK_COMP]
3:  ADR x0, frame
    ADR x1, verts
    MOV32 w2, CAP
    mov x3, x20
    ldr s0, [x19, #RC_PART]
    ADR x4, emc
    bl _entm_build
    mov w22, w0
    ldr w9, [x19, #RC_NC]
    cmp w0, w9, lsr #2
    cset w0, hs
    CHECK "enough quads", x27
    ldr w9, [x19, #RC_NC]
    ADR x10, first
    sub w9, w22, w9, lsr #2         ; the first corner of the body
    tst w26, #4
    csel w9, w9, wzr, ne
    str w9, [x10]
    ldr w23, [x19, #RC_NP]
    mov w24, #1
4:  cbz w23, 5f
    mov x0, x21
    ADR x1, mtx
    ldrb w9, [x21]
    cmp w9, #64                     ; '@': what a hand holds
    b.eq 42f
    bl _entm_part
    b 43f
42: ldrb w0, [x21, #1]
    sub w0, w0, #48
    bl _entm_hand_at
43:
    mov w25, w0
    add x0, x21, #32
    ADR x1, mtx
    mov w2, #16
    bl near
    ands w0, w0, w25
    b.ne 41f
    mov w24, #0
    fcvt d6, s6
    stp x27, x21, [sp, #-32]!
    str d6, [sp, #16]
    CSTR x0, "  case %lld  part %s  off by %.4f\n"
    bl _printf
    add sp, sp, #32
41: add x21, x21, #96
    sub w23, w23, #1
    b 4b
5:  mov w0, w24
    CHECK "part matrices", x27
    ldr w23, [x19, #RC_NC]          ; the body comes first, in part order; a sulfur cube's is around its core and last
    cbz w23, 7f
    ADR x24, verts
    ADR x9, first
    ldr w9, [x9]
    add x24, x24, x9, lsl #7        ; 4 * EV_SIZE
    mov w25, #1
    ldr w26, [x19, #RC_OVER]
6:  mov x0, x24
    mov x1, x21
    mov w2, #3
    bl near
    and w25, w25, w0
    ldr w9, [x24, #EV_LIGHT]
    lsr w9, w9, #8
    mov w10, #16
    tst w9, w10                     ; hurt is red whatever the white column says (world.metal)
    csel w9, w10, w9, ne
    cmp w26, w9
    cset w0, eq
    and w25, w25, w0
    add x24, x24, #EV_SIZE
    add x21, x21, #12
    subs w23, w23, #1
    b.ne 6b
    mov w0, w25
    CHECK "corners and overlay", x27
7:  mov x19, x21
    add w28, w28, #1
    b 1b
9:  str x28, [sp, #-16]!
    CSTR x0, "%lld poses\n"
    bl _printf
    add sp, sp, #16
    cmp w28, #1700
    cset w0, hs
    CHECK "all poses", x28
    LEAVE

; what the fixture has no room for
.section __TEXT,__const
.p2align 2
; riders.rs solve_body_rot by hand. The steed's body turns from 30 to 50, half way it is at 40:
; head, where the rider's body is then
turns: .float 60, 40                ; 20 off: as the steed
    .float 120, 56                  ; 80 off: 40 + 80 / 5
    .float 200, 132                 ; 160 off is 85: 200 - 85 + 17
    .float -20, 28                  ; -60 off: 40 - 12
    .float -159, -227               ; -199 is 161 off, so 85: -159 - 85 + 17
turns_end:
.text
; pose(s0 body, s1 head, x0 EN_ID, x1 out): the matrix of a zombie's body
pose:
    ENTER 16
    mov x21, x1
    ADR x20, ent
    str w0, [x20, #EN_ID]
    str s0, [x20, #EN_BODYYAW]
    str s0, [x20, #EN_PBODYYAW]
    str s1, [x20, #EN_HEADYAW]
    str s1, [x20, #EN_PHEADYAW]
    CSTR x22, "body"
    bl draw
    LEAVE
; draw(x20 EN*, x22 part, x21 out)
draw:
    ENTER
    ADR x0, frame
    ADR x1, verts
    MOV32 w2, CAP
    mov x3, x20
    fmov s0, #0.5
    ADR x4, emc
    bl _entm_build
    mov x0, x22
    mov x1, x21
    bl _entm_part
    CHECK "it has that part", x20
    LEAVE
fresh: ; (x0 name): ent is one of these, alive
    ENTER
    mov x19, x0
    ADR x20, ent
    mov x0, x20
    mov w1, #0
    mov x2, #EN_SIZE
    bl _memset
    mov x0, x19
    bl _ent_find
    str w0, [x20, #EN_TYPE]
    mov w9, #EF2_ALIVE
    str w9, [x20, #EN_FLAGS]
    MOV32 w9, 0x41A00000            ; 20
    str w9, [x20, #EN_HEALTH]
    str w9, [x20, #EN_MAXHP]
    LEAVE
riders:
    ENTER
    CSTR x0, "minecraft:zombie"
    bl fresh
    ADR x19, steed
    MOV32 w9, 0x41F00000            ; 30
    str w9, [x19, #EN_PBODYYAW]
    MOV32 w9, 0x42480000            ; 50
    str w9, [x19, #EN_BODYYAW]
    str w9, [x19, #EN_MAXHP]
    ADR x9, steed_on
    mov w10, #1
    str w10, [x9]
    ADR x9, seat
    mov w10, #6
    mov w11, #9
    stp w10, w11, [x9, #8]
    GOT x10, _ride_list
    str x9, [x10]
    ADR x9, rides
    mov w10, #5
    str w10, [x9]
    ADR x23, turns
1:  ldr s1, [x23]                   ; nobody rides: its own body where the rider's has to be
    ldr s0, [x23, #4]
    mov w0, #4
    ADR x1, want
    bl pose
    mov w24, #5                     ; 5 rides in our own world, 6 on a server
2:  fmov s0, #10.0
    ldr s1, [x23]
    mov w0, w24
    ADR x1, mtx
    bl pose
    ADR x0, mtx
    ADR x1, want
    mov w2, #16
    bl near
    ldr s0, [x23]
    fcvtzs w27, s0
    sxtw x27, w27
    CHECK "a rider's body turns with a living steed, head at", x27
    add w24, w24, #1
    cmp w24, #6
    b.ls 2b
    add x23, x23, #8
    ADR x9, turns_end
    cmp x23, x9
    b.lo 1b
    str wzr, [x19, #EN_MAXHP]       ; a boat: the rider's own
    fmov s0, #10.0
    fmov s1, #30.0
    mov w0, #4
    ADR x1, want
    bl pose
    fmov s0, #10.0
    fmov s1, #30.0
    mov w0, #5
    ADR x1, mtx
    bl pose
    ADR x0, mtx
    ADR x1, want
    mov w2, #16
    bl near
    CHECK "not with what does not live", x19
    ADR x9, steed_on
    str wzr, [x9]
    GOT x9, _ride_list
    str xzr, [x9]
    LEAVE
; a pillager of a server's loads its crossbow: nobody but entmodel.s counts how long
loading:
    ENTER
    CSTR x0, "minecraft:pillager"
    bl fresh
    ADR x20, ent
    ADR x9, rides
    str wzr, [x9]
    mov w9, #77
    str w9, [x20, #EN_ID]
    mov w9, #512                    ; HDF_CHARGING
    str w9, [x20, #EN_DATA0+8]
    CSTR x22, "left_arm"
    ADR x21, mtx
    mov w23, #100
1:  str w23, [x20, #EN_AGE]
    bl draw
    bl draw                         ; two pictures in a tick
    add w23, w23, #1
    cmp w23, #110
    b.ls 1b
    mov w24, #10
    bl 5f
    CHECK "ten ticks of loading", x23
    mov w9, #140
    str w9, [x20, #EN_AGE]
    ADR x21, mtx
    bl draw
    mov w24, #0
    bl 5f
    CHECK "the next crossbow from the start", x23
    LEAVE
5:  str x30, [sp, #-16]!            ; as one whose AI has used it for w24 ticks
    ADR x9, brain
    str w24, [x9, #AI_USING]
    str x9, [x20, #EN_AI]
    ADR x21, want
    bl draw
    str xzr, [x20, #EN_AI]
    ADR x0, mtx
    ADR x1, want
    mov w2, #16
    bl near
    ldr x30, [sp], #16
    ret

; mobs/shulker.rs client_set_pos and render_offset: ticks left t, at partial p the model is ((t - p) / 6)^2 of the way
; back to the block it left. Horizon's own test: from 0, 0, 0 to 3, 1, 0 with 6 ticks left it is at -3, -1, 0
.section __TEXT,__const
.p2align 2
.macro SLIDE id, age, x, y, z, part, dx, dy, dz
    .long \id, \age
    .float \x, \y, \z, \part, \dx, \dy, \dz
.endm
t_slides:
    SLIDE 40, 10, 0.5, 0, 0.5, 0,    0, 0, 0            ; first seen
    SLIDE 40, 11, 3.5, 1, 0.5, 0,    -3, -1, 0          ; 6 left
    SLIDE 40, 11, 3.5, 1, 0.5, 0.5,  -2.5208333, -0.8402778, 0     ; (5.5 / 6)^2
    SLIDE 40, 12, 3.5, 1, 0.5, 0,    -2.0833333, -0.6944444, 0     ; 25 / 36
    SLIDE 40, 13, 3.5, 1, 0.5, 0.5,  -1.0208333, -0.3402778, 0     ; (3.5 / 6)^2
    SLIDE 40, 14, 0.5, 0, 0.5, 0,    0, 0, 0            ; back to the block it came from: no new slide
    SLIDE 40, 15, 0.5, 0, 0.5, 0.5,  0, 0, 0
    SLIDE 40, 18, -1.5, 0, -2.5, 0,  0.8888889, 0, 1.3333333       ; not drawn for two ticks: it began at 16, 4 left
    SLIDE 40, 21, -1.5, 0, -2.5, 0.5, 0.0138889, 0, 0.0208333      ; 1 left, (0.5 / 6)^2
    SLIDE 40, 22, -1.5, 0, -2.5, 0,  0, 0, 0            ; over
    SLIDE 40, 40, 4.5, 0, 0.5, 0,    0, 0, 0            ; out of sight for longer
    SLIDE 40, 40, 5.5, 0, 0.5, 0,    -1, 0, 0           ; within a tick, as a packet does
    SLIDE 40, 41, 5.5, 2, 0.5, 0,    0, -2, 0           ; another before the first is over
    SLIDE 296, 41, 9.5, 0, 0.5, 0,   0, 0, 0            ; another one in the same place of the table
    SLIDE 41, 0, 0.5, 0, 0.5, 0,     0, 0, 0
    SLIDE 41, 0, 2.5, 0, 0.5, 0,     0, 0, 0            ; age 0: nothing
    SLIDE 5, 10, 0.5, 0, 0.5, 0,     0, 0, 0
    SLIDE 5, 11, 2.5, 0, 0.5, 0,     0, 0, 0            ; a passenger
t_slides_end:
.text
slides:
    ENTER 16
    CSTR x0, "minecraft:shulker"
    bl fresh
    ADR x20, ent
    ADR x9, rides
    mov w10, #5
    str w10, [x9]
    ADR x23, t_slides
    CSTR x22, "base"
1:  ldp w9, w10, [x23]
    str w9, [x20, #EN_ID]
    str w10, [x20, #EN_AGE]
    ldp s0, s1, [x23, #8]
    ldp s2, s8, [x23, #16]
    fcvt d0, s0
    fcvt d1, s1
    fcvt d2, s2
    stp d0, d1, [x20, #EN_POS]
    str d2, [x20, #EN_POS+16]
    fmov d3, #0.25                  ; it glides nowhere while it slides: any last position will do, but only then
    ldp s4, s5, [x23, #24]
    ldr s6, [x23, #32]
    fabs s4, s4
    fabs s5, s5
    fabs s6, s6
    fadd s4, s4, s5
    fadd s4, s4, s6
    fcmp s4, #0.0
    movi d4, #0
    fcsel d3, d4, d3, eq
    fadd d0, d0, d3
    stp d0, d1, [x20, #EN_PREV]
    str d2, [x20, #EN_PREV+16]
    ADR x21, mtx
    bl draw_at
    ; the same where nothing slides: number 0, at the place it should be
    str wzr, [x20, #EN_ID]
    ldp s0, s1, [x23, #24]
    ldr s2, [x23, #32]
    fcvt d0, s0
    fcvt d1, s1
    fcvt d2, s2
    ldp d3, d4, [x20, #EN_POS]
    ldr d5, [x20, #EN_POS+16]
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    stp d0, d1, [x20, #EN_POS]
    str d2, [x20, #EN_POS+16]
    stp d0, d1, [x20, #EN_PREV]
    str d2, [x20, #EN_PREV+16]
    ADR x21, want
    bl draw_at
    ADR x0, mtx
    ADR x1, want
    mov w2, #16
    bl near
    ADR x9, t_slides
    sub x9, x23, x9
    mov x10, #36
    udiv x24, x9, x10
    CHECK "a shulker's slide, row", x24
    add x23, x23, #36
    ADR x9, t_slides_end
    cmp x23, x9
    b.lo 1b
    ADR x9, rides
    str wzr, [x9]
    LEAVE
; draw with the partial tick in s8
draw_at:
    ENTER
    ADR x0, frame
    ADR x1, verts
    MOV32 w2, CAP
    mov x3, x20
    fmov s0, s8
    ADR x4, emc
    bl _entm_build
    mov x0, x22
    mov x1, x21
    bl _entm_part
    CHECK "it has that part", x20
    LEAVE
; a breeze's shot: the last word of our own, the third of a server's, whose flags the other one's third word is
shots:
    ENTER
    CSTR x0, "minecraft:breeze"
    bl fresh
    ADR x20, ent
    mov w9, #100
    str w9, [x20, #EN_AGE]
    CSTR x22, "head"
    ADR x21, want
    bl draw                         ; at rest
    mov w9, #90
    str w9, [x20, #EN_DATA0+8]      ; flags
    ADR x21, mtx
    bl draw
    ADR x0, mtx
    ADR x1, want
    mov w2, #16
    bl near
    CHECK "flags are no shot", x20
    str wzr, [x20, #EN_DATA0+8]
    mov w9, #90
    str w9, [x20, #EN_DATA0+28]
    ADR x21, mtx
    bl draw
    bl other
    CHECK "a breeze shoots", x20
    str wzr, [x20, #EN_DATA0+28]
    mov w9, #90
    str w9, [x20, #EN_DATA0+8]
    ldr w9, [x20, #EN_FLAGS]
    orr w9, w9, #EF2_REMOTE
    str w9, [x20, #EN_FLAGS]
    ADR x21, want
    bl draw
    ADR x0, mtx
    ADR x1, want
    mov w2, #16
    bl near
    CHECK "a server's the same", x20
    LEAVE
; other -> w0 1 when mtx and want differ
other:
    ADR x9, mtx
    ADR x10, want
    mov w0, #0
    mov w11, #16
1:  ldr s0, [x9], #4
    ldr s1, [x10], #4
    fabd s0, s0, s1
    fmov s1, #0.125
    fcmp s0, s1
    csinc w0, w0, wzr, le
    subs w11, w11, #1
    b.ne 1b
    ret
; the light of what is thrown: sky 12, block 7 around it
bright:
    ENTER
    CSTR x0, "minecraft:eye_of_ender"
    mov w23, #12<<4 | 15
    bl 5f
    CHECK "an eye of ender shines", x22
    CSTR x0, "minecraft:ender_pearl"
    mov w23, #12<<4 | 7
    bl 5f
    CHECK "a pearl does not", x22
    LEAVE
5:  str x30, [sp, #-16]!
    bl fresh
    ADR x0, frame
    ADR x1, verts
    MOV32 w2, CAP
    ADR x3, ent
    movi d0, #0
    ADR x4, emc
    bl _entm_build
    mov w22, w0
    cbz w0, 9f
    lsl w9, w0, #2
    ADR x10, verts
    mov w0, #1
6:  ldrb w11, [x10, #EV_LIGHT]
    cmp w11, w23
    csel w0, w0, wzr, eq
    add x10, x10, #EV_SIZE
    subs w9, w9, #1
    b.ne 6b
9:  ldr x30, [sp], #16
    ret
