; entmodel.s: a minecart on a rail lies as _veh_cart_pose of vehicle.s says (minecarts.rs cart_geometry): the same as
; one off the rails at that place with that yaw and pitch. sh build/t_entmodel/cart.sh
.include "test.inc"
.include "parity.inc"
.zerofill __DATA,__bss,frame,512,4
.zerofill __DATA,__bss,verts,2048*128,4
.zerofill __DATA,__bss,ent,EN_SIZE,4
.zerofill __DATA,__bss,emc,20,4
.zerofill __DATA,__bss,eo,24,4
.zerofill __DATA,__bss,mats,192,4
.zerofill __DATA,__bss,rail,4,2
.zerofill __DATA,__bss,now,8,3          ; the pose of the turn
.section __TEXT,__const
.p2align 3
poses:  ; on the rail: moved by, yaw, pitch
    .float 0.25, 0.5, -0.125, 90, 45
    .float 0, 0.0625, 0, 0, 0
    .float -0.5, 0, 0.375, -135, -45
    .float 0, 0.75, 0, 270, 30
posesend:
.text
FN _world_get_block
    mov w0, #0
    ret
FN _world_get_light
    mov w0, #0xF0
    ret
; (EN*, f32 out[3], s0 partial tick) -> w0 1 on a rail, s0 yaw, s1 pitch
FN _veh_cart_pose
    ADR x9, rail
    ldr w0, [x9]
    cbz w0, 1f
    ADR x9, now
    ldr x9, [x9]
    ldp s2, s3, [x9]
    ldr s4, [x9, #8]
    stp s2, s3, [x1]
    str s4, [x1, #8]
    ldp s0, s1, [x9, #12]
1:  ret
.p2align 2
draw:                               ; (x0 where the matrix goes)
    ENTER
    mov x21, x0
    ADR x0, eo
    bl _entm_frame
    ADR x0, frame
    ADR x1, verts
    mov w2, #2048
    ADR x3, ent
    ADR x4, emc
    fmov s0, #0.5
    CKCALL _entm_build
    mov w22, w0
    CSTR x0, "bottom"
    mov x1, x21
    CKCALL _entm_part
    cmp w22, #0
    cset w9, gt
    and w0, w0, w9
    LEAVE
; far(x0, x1 matrices) -> s0 the largest difference
far:
    mov w9, #16
    movi d0, #0
1:  ldr s1, [x0], #4
    ldr s2, [x1], #4
    fabd s1, s1, s2
    fmax s0, s0, s1
    subs w9, w9, #1
    b.ne 1b
    ret
place:                              ; x23 the pose, or 0: stands where it lies on the rail, or beside it
    MOV64 x9, 0x4008000000000000    ; 3
    fmov d0, x9
    fmov d1, d0
    fmov d2, d0
    movi d3, #0
    movi d4, #0
    cbz x23, 1f
    ldp s5, s6, [x23]
    ldr s7, [x23, #8]
    fcvt d5, s5
    fcvt d6, s6
    fcvt d7, s7
    fadd d0, d0, d5
    fadd d1, d1, d6
    fadd d2, d2, d7
    ldp s3, s4, [x23, #12]
1:  stp d0, d1, [x19, #EN_POS]
    str d2, [x19, #EN_POS+16]
    stp d0, d1, [x19, #EN_PREV]
    str d2, [x19, #EN_PREV+16]
    str s3, [x19, #EN_YAW]
    str s3, [x19, #EN_PYAW]
    str s4, [x19, #EN_PITCH]
    str s4, [x19, #EN_PPITCH]
    ret

FN _main
    ENTER
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbnz w0, 98f
    bl _assets_open
    cbnz w0, 98f
    bl _model_init
    cbnz w0, 98f
    bl _entm_init
    cbz w0, 0f
98: CSTR x0, "SKIP: no pack"
    bl _puts
    b 99f
0:  ADR x19, ent
    CSTR x0, "minecraft:minecart"
    bl _ent_find
    str w0, [x19, #EN_TYPE]
    mov w9, #7
    str w9, [x19, #EN_ID]
    ADR x20, mats
    ADR x24, poses
    mov w26, #0
1:  ADR x9, now
    str x24, [x9]
    mov x23, x24
    bl place
    ADR x9, rail
    str wzr, [x9]
    mov x0, x20
    bl draw
    CHECK "it is drawn", x26
    mov x23, #0
    bl place
    add x0, x20, #64
    bl draw
    ADR x9, rail
    mov w10, #1
    str w10, [x9]
    add x0, x20, #128
    bl draw
    mov x0, x20
    add x1, x20, #128
    bl far
    MOV32 w9, 0x38D1B717            ; 1e-4
    fmov s1, w9
    fcmp s0, s1
    cset w0, ls
    CHECK "it lies as the rail does", x26
    add x0, x20, #64
    add x1, x20, #128
    bl far
    MOV32 w9, 0x3D000000            ; 1/32
    fmov s1, w9
    fcmp s0, s1
    cset w0, gt
    CHECK "not as it stood", x26
    add w26, w26, #1
    add x24, x24, #20
    ADR x9, posesend
    cmp x24, x9
    b.lo 1b
99: CSTR x0, "entcart"
    bl _t_done
    LEAVE
