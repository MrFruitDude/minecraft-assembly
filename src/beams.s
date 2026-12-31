; Beacon beams, the surfaces of End portals and End gateways, and the gateway's own beam.
; What there is gets collected once a tick from the block entities of the loaded chunks; a frame only subtracts the camera.
; Main thread. The beacon's levels and the colours of its beam are work.s's.
; Horizon, below reference/horizon/crates: horizon-client-render/src/block_entity_render.rs (beam_at, beacon_beam,
; gateway_beam, portal_cube, end_portal_transform, gateway_faces), horizon-client/src/game/blocks/beacon.rs (beacon_geometry,
; beam). The shaders beam_vs and portal_vs of world.metal make the corners.
;   _beam_init()                after _blocks_init, _assets_open and _gfx_init
;   _beam_reload()              the four pictures again, for a new resource pack
;   _beam_frame(FP*, LVL*, w2 client ticks, w3 render distance in chunks, s0 partial tick)   once the camera is set
;   _beam_gate_used(BE*) -> w0 1 when it was ready: something goes through that gateway, or a server's block event 1 says so.
;                               It cools down for 40 ticks and shows its beam (triggerCooldown)
; A gateway's age and cooldown are counted here, once a tick, while it is within the render distance (block_entity_anim.rs
; EndGateway). Its age is read from the saved block but not written back.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "beams.inc"

.set MAX_PLACES, 1024
.set MAX_SECTIONS, 1024
; A place in the world
.set BP_AT, 0                   ; i32[3]
.set BP_KIND, 12                ; u32 KIND_*
.set BP_N, 16                   ; beacon: sections; gateway: bits of the faces to be seen
.set BP_FIRST, 20               ; beacon: its first section
.set BP_AGE, 24                 ; i64 gateway
.set BP_COOL, 32                ; i32 gateway
.set BP_SIZE, 40
.set KIND_BEACON, 0
.set KIND_PORTAL, 1
.set KIND_GATE, 2
; work.s has these two
.set BN_LEVELS, BE_DATA
; A gateway's own, behind the header, which blockent.s leaves alone for blocks it only keeps
.set GW_AGE, BE_DATA            ; i64
.set GW_COOL, BE_DATA+8         ; i32
.set GW_KNOWN, BE_DATA+12       ; u32 1 once the age has been read
.set BN_BEAM, BE_DATA+16        ; {u32 count, u32 room, then {u32 RGB, i32 height}}

.zerofill __DATA,__bss,ids,16,2         ; block ids: beacon, end_portal, end_gateway; 1 when ready
.zerofill __DATA,__bss,lasttick,4,2
.zerofill __DATA,__bss,nplaces,4,2
.zerofill __DATA,__bss,nsections,4,2
.zerofill __DATA,__bss,places,MAX_PLACES*BP_SIZE,3
.zerofill __DATA,__bss,sections,MAX_SECTIONS*8,3
.zerofill __DATA,__bss,beams,(MAX_SECTIONS+MAX_PLACES)*BI_SIZE,3
.zerofill __DATA,__bss,portals,MAX_PLACES*PI_SIZE,3

; nbt.s
.set TAG_COMPOUND, 10
.set NV_PTR, 0
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_KEY, 32

.section __TEXT,__literal8,8byte_literals
.p2align 3
c_pi:   .quad 0x400921fb60000000        ; the f32 PI
.text

FN _beam_init
    ENTER
    ADR x19, ids
    CSTR x0, "minecraft:beacon"
    bl _blk_find
    str w0, [x19]
    CSTR x0, "minecraft:end_portal"
    bl _blk_find
    str w0, [x19, #4]
    CSTR x0, "minecraft:end_gateway"
    bl _blk_find
    str w0, [x19, #8]
    mov w9, #1
    str w9, [x19, #12]
    bl _beam_reload
    LEAVE

FN _beam_reload
    ENTER 16
    mov w0, #BT_BEACON
    CSTR x1, "assets/minecraft/textures/entity/beacon/beacon_beam.png"
    bl Lpicture
    mov w0, #BT_GATE
    CSTR x1, "assets/minecraft/textures/entity/end_portal/end_gateway_beam.png"
    bl Lpicture
    mov w0, #BT_SKY
    CSTR x1, "assets/minecraft/textures/environment/end_sky.png"
    bl Lpicture
    mov w0, #BT_PORTAL
    CSTR x1, "assets/minecraft/textures/entity/end_portal/end_portal.png"
    bl Lpicture
    LEAVE
; Lpicture(w0 BT_*, x1 name): from the player's own install to the renderer
Lpicture:
    ENTER 32
    mov w19, w0
    mov x0, x1
    mov x1, sp
    bl _assets_read
    mov x20, x0
    cbz x0, 9f
    ldr x1, [sp]
    add x2, sp, #8
    add x3, sp, #12
    bl _png_decode
    mov x21, x0
    mov x0, x20
    bl _free
    cbz x21, 9f
    mov w0, w19
    mov x1, x21
    ldp w2, w3, [sp, #8]
    bl _gfx_set_beam
    mov x0, x21
    bl _free
9:  LEAVE

; ---------------------------------------------------------------- once a tick

; Lcollect(x20 LVL*, w21 render distance)
Lcollect:
    ENTER 32
    ADR x9, nplaces
    str wzr, [x9]
    ADR x9, nsections
    str wzr, [x9]
    ADR x9, eye
    ldp w22, w23, [x9]              ; the camera's chunk
    neg w24, w21
1:  neg w25, w21
2:  add w0, w22, w25
    add w1, w23, w24
    bl _world_get_chunk
    cbz x0, 8f
    ldr w9, [x0, #CH_STATE]
    cmp w9, #CS_LIT
    b.lo 8f
    ldr x26, [x0, #CH_BE]
3:  cbz x26, 8f
    ldr w0, [x26, #BE_STATE]
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    ADR x10, ids
    ldp w11, w12, [x10]
    cmp w9, w11
    b.eq 4f
    cmp w9, w12
    b.eq 5f
    ldr w11, [x10, #8]
    cmp w9, w11
    b.eq 6f
7:  ldr x26, [x26, #BE_NEXT]
    b 3b
8:  add w25, w25, #1
    cmp w25, w21
    b.le 2b
    add w24, w24, #1
    cmp w24, w21
    b.le 1b
    LEAVE
4:  ldr w9, [x26, #BN_LEVELS]       ; no pyramid, no beam
    cmp w9, #0
    b.le 7b
    ldr x27, [x26, #BN_BEAM]
    cbz x27, 7b
    ldr w28, [x27], #8
    cbz w28, 7b
    ADR x9, nsections
    ldr w10, [x9]
    add w11, w10, w28
    cmp w11, #MAX_SECTIONS
    b.hi 7b
    mov w0, #KIND_BEACON
    bl Lplace
    cbz x0, 7b
    ADR x9, nsections
    ldr w10, [x9]
    add w11, w10, w28
    str w11, [x9]
    stp w28, w10, [x0, #BP_N]
    ADR x9, sections
    add x9, x9, x10, lsl #3
41: ldr x10, [x27], #8
    str x10, [x9], #8
    subs w28, w28, #1
    b.ne 41b
    b 7b
5:  mov w0, #KIND_PORTAL
    bl Lplace
    b 7b
6:  mov w0, #KIND_GATE
    bl Lplace
    cbz x0, 7b
    mov x27, x0
    mov x0, x26
    mov x1, x20
    bl Lgate_tick
    ldr x9, [x26, #GW_AGE]
    str x9, [x27, #BP_AGE]
    ldr w9, [x26, #GW_COOL]
    str w9, [x27, #BP_COOL]
61: mov w28, #0                     ; Block.shouldRenderFace: a whole face of a block that occludes hides ours
62: ADR x9, normals
    add x9, x9, w28, uxtw #2
    ldrsb w1, [x9]
    ldrsb w2, [x9, #1]
    ldrsb w3, [x9, #2]
    ldp w10, w11, [x26, #BE_POS]
    ldr w12, [x26, #BE_POS+8]
    add w1, w1, w10
    add w2, w2, w11
    add w3, w3, w12
    mov x0, x20
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    ldrb w10, [x0, #ST_STURDY]
    eor w11, w28, #1
    lsr w10, w10, w11
    tst w9, #SF_OCCLUDES
    csel w10, w10, wzr, ne
    tbnz w10, #0, 63f
    mov w9, #1
    lsl w9, w9, w28
    ldr w10, [x27, #BP_N]
    orr w10, w10, w9
    str w10, [x27, #BP_N]
63: add w28, w28, #1
    cmp w28, #6
    b.ne 62b
    b 7b

; Lgate_tick(BE*, LVL*): portalTick of the server's copy, then beamAnimationTick of the one that is drawn
Lgate_tick:
    ENTER 96
    mov x19, x0
    mov x20, x1
    ldr w9, [x19, #GW_KNOWN]
    cbnz w9, 2f
    mov w9, #1
    str w9, [x19, #GW_KNOWN]
    ldr x9, [x19, #BE_RAW]          ; {u32 length, u32} and the entries of its compound
    cbz x9, 2f
    ldr w10, [x9], #8
    add x10, x9, x10
    stp x9, x10, [sp, #NV_PTR]
    mov w11, #TAG_COMPOUND
    stp w11, wzr, [sp, #NV_TYPE]
    stp xzr, xzr, [sp, #NV_COUNT+4]
    str xzr, [sp, #NV_KEY]
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "Age"
    bl _nbtr_get
    cbz w0, 2f
    add x0, sp, #48
    bl _nbtr_int
    str x0, [x19, #GW_AGE]
2:  ldr x9, [x19, #GW_AGE]
    add x9, x9, #1
    str x9, [x19, #GW_AGE]
    ldr w10, [x19, #GW_COOL]
    cbnz w10, 3f
    ldr w11, [x20, #LVL_AUTH]
    cbz w11, 9f
    mov x12, #2400                  ; it also shows itself now and then
    sdiv x11, x9, x12
    msub x11, x11, x12, x9
    cbnz x11, 9f
    mov w10, #40
3:  sub w10, w10, #1
    str w10, [x19, #GW_COOL]
9:  LEAVE

FN _beam_gate_used
    ldr w9, [x0, #GW_COOL]
    cbnz w9, 1f
    mov w9, #40
    str w9, [x0, #GW_COOL]
    mov w0, #1
    ret
1:  mov w0, #0
    ret

; Lplace(w0 kind, x26 BE*) -> x0 BP* or 0 when the list is full. Leaf
Lplace:
    ADR x9, nplaces
    ldr w10, [x9]
    cmp w10, #MAX_PLACES
    b.hs 1f
    add w11, w10, #1
    str w11, [x9]
    ADR x9, places
    mov w11, #BP_SIZE
    umaddl x9, w10, w11, x9
    ldr x10, [x26, #BE_POS]
    ldr w11, [x26, #BE_POS+8]
    str x10, [x9]
    stp w11, w0, [x9, #8]
    stp xzr, xzr, [x9, #BP_N]
    str xzr, [x9, #BP_COOL]
    mov x0, x9
    ret
1:  mov x0, #0
    ret

.section __TEXT,__const
normals: .byte 0,-1,0,0, 0,1,0,0, 0,0,-1,0, 0,0,1,0, -1,0,0,0, 1,0,0,0       ; Direction: down up north south west east
.zerofill __DATA,__bss,eye,8,2
.text

; ---------------------------------------------------------------- every frame

FN _beam_frame
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov w21, w3
    fmov s15, s0
    str xzr, [x19, #FP_NBEAM]       ; and FP_NPORTAL
    ADR x9, ids
    ldr w9, [x9, #12]
    cbz w9, 9f
    ADR x9, lasttick
    ldr w10, [x9]
    cmp w10, w2
    b.eq 1f
    str w2, [x9]
    ldr d0, [x19, #FP_CAMX]
    ldr d1, [x19, #FP_CAMZ]
    fcvtms w10, d0
    fcvtms w11, d1
    asr w10, w10, #4
    asr w11, w11, #4
    ADR x9, eye
    stp w10, w11, [x9]
    bl Lcollect
1:  ADR x9, nplaces
    ldr w22, [x9]
    cbz w22, 9f
    ADR x23, places
    ADR x24, beams
    ADR x25, portals
    ; how far the pictures have run: game time mod 40, and the part of a day of 24000 ticks
    ldr x9, [x20, #LVL_TIME]
    mov x10, #40
    sdiv x11, x9, x10
    msub x11, x11, x10, x9
    scvtf s14, w11
    fadd s14, s14, s15
    MOV32 x10, 24000
    sdiv x11, x9, x10
    msub x11, x11, x10, x9
    scvtf s13, w11
    fadd s13, s13, s15
    scvtf s0, w10
    fdiv s13, s13, s0
2:  ldp w9, w10, [x23]              ; from the camera
    ldp w11, w26, [x23, #BP_KIND-4]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    ldp d3, d4, [x19, #FP_CAMX]
    ldr d5, [x19, #FP_CAMX+16]
    fsub d8, d0, d3
    fsub d9, d1, d4
    fsub d10, d2, d5
    fmov d3, #0.5
    fadd d0, d8, d3
    fadd d2, d10, d3
    fmul d4, d0, d0
    fmadd d4, d2, d2, d4            ; horizontal, squared
    cbz w26, Lbeacon
    fadd d1, d9, d3
    fmadd d4, d1, d1, d4
    mov w9, #64*64                  ; VIEW_DISTANCE, and 256 for gateways
    mov w10, #256*256
    cmp w26, #KIND_GATE
    csel w9, w10, w9, eq
    ucvtf d1, w9
    fcmp d4, d1
    b.gt 8f
    fcvt s0, d8
    fcvt s1, d9
    fcvt s2, d10
    cmp w26, #KIND_GATE
    b.eq Lgate
    fmov s3, #0.375                 ; TRANSFORMATION: from 6/16 up to 12/16, above and below only
    fmov s4, #0.75
    mov w9, #3
    mov w10, #15
Lportal:
    stp s0, s1, [x25]
    stp s2, s13, [x25, #8]
    stp s3, s4, [x25, #16]
    stp w9, w10, [x25, #24]
    add x25, x25, #PI_SIZE
8:  add x23, x23, #BP_SIZE
    subs w22, w22, #1
    b.ne 2b
    ADR x9, beams
    str x9, [x19, #FP_BEAMS]
    sub x10, x24, x9
    mov w11, #BI_SIZE
    udiv w10, w10, w11
    ADR x9, portals
    str x9, [x19, #FP_PORTALS]
    sub x11, x25, x9
    lsr w11, w11, #5
    str w10, [x19, #FP_NBEAM]
    str w11, [x19, #FP_NPORTAL]
9:  LEAVE

Lbeacon:
    fsqrt d4, d4
    lsl w9, w21, #4                 ; nearer than the render distance
    scvtf d1, w9
    fcmp d4, d1
    b.ge 8b
    fcvt s4, d4                     ; wider the further away
    mov w9, #96
    scvtf s1, w9
    fdiv s4, s4, s1
    fmov s1, #1.0
    fmaxnm s4, s4, s1
    bl _ov_scoping                  ; not through a spyglass, beacon.rs scoping(). It leaves d0..d31 and x13.. alone
    cmp w0, #0
    fcsel s4, s1, s4, ne
    MOV32 w9, 0x3e4ccccd            ; 0.2
    fmov s5, w9
    fmul s5, s5, s4
    fmov s6, #0.25
    fmul s6, s6, s4
    fcvt s0, d8
    fcvt s1, d9
    fcvt s2, d10
    fmov s3, #1.0
    ldp w9, w10, [x23, #BP_N]
    ADR x11, sections
    add x11, x11, x10, lsl #3
    mov w12, #0                     ; where it starts
1:  ldp w13, w14, [x11], #8
    cmp w9, #1
    mov w15, #2048                  ; the last one
    csel w14, w15, w14, eq
    add w15, w12, w14
    scvtf s7, w12
    scvtf s16, w15
    mov w12, w15
    stp s0, s1, [x24, #BI_AT]
    stp s2, s3, [x24, #BI_AT+8]
    stp s7, s16, [x24, #BI_LOW]
    str w13, [x24, #BI_COLOR]
    str s14, [x24, #BI_TIME]
    stp s5, s6, [x24, #BI_CORE]
    add x24, x24, #BI_SIZE
    subs w9, w9, #1
    b.ne 1b
    b 8b

Lgate:                              ; TheEndGatewayRenderer.extractRenderState
    ldr x9, [x23, #BP_AGE]
    ldr w10, [x23, #BP_COOL]
    cmp x9, #200
    b.lt 1f
    cmp w10, #0
    b.le 3f
    scvtf s3, w10                   ; it cools down: 40 ticks
    fsub s3, s3, s15
    mov w9, #40
    mov w28, #50
    MOV32 w27, 0x8932b8             ; DyeColor.PURPLE
    b 2f
1:  scvtf s3, x9                    ; new: 200 ticks
    fadd s3, s3, s15
    mov w9, #200
    ldr w28, [x20, #LVL_DMINY]
    ldr w11, [x20, #LVL_DHEIGHT]
    add w28, w28, w11
    sub w28, w28, #1
    MOV32 w27, 0xc74ebd             ; DyeColor.MAGENTA
2:  scvtf s4, w9
    fdiv s3, s3, s4
    movi d5, #0
    fmaxnm s3, s3, s5
    fmov s5, #1.0
    fminnm s3, s3, s5
    cmp w9, #40
    b.ne 21f
    fsub s3, s5, s3
21: adrp x9, c_pi@PAGE
    ldr d4, [x9, c_pi@PAGEOFF]
    fcvt s4, d4
    fmul s3, s3, s4
    fcvt d0, s3
    bl _sin
    fcvt s11, d0                    ; the scale
    fcvt d0, s11
    scvtf d1, w28
    fmul d0, d0, d1
    fcvtms w9, d0
    fcvt s0, d8
    fcvt s1, d9
    fcvt s2, d10
    cmp w9, #0
    b.le 3f
    scvtf s7, w9
    fneg s6, s7
    stp s0, s1, [x24, #BI_AT]
    stp s2, s11, [x24, #BI_AT+8]
    stp s6, s7, [x24, #BI_LOW]
    orr w27, w27, #BI_GATE
    str w27, [x24, #BI_COLOR]
    str s14, [x24, #BI_TIME]
    MOV32 w9, 0x3e19999a            ; 0.15
    MOV32 w10, 0x3e333333           ; 0.175
    stp w9, w10, [x24, #BI_CORE]
    add x24, x24, #BI_SIZE
3:  movi d3, #0
    fmov s4, #1.0
    ldr w9, [x23, #BP_N]
    mov w10, #16
    b Lportal

; stands in for overlay.s where that is not linked
.section __TEXT,__fallback,regular,pure_instructions
    nop
.globl _ov_scoping
.weak_definition _ov_scoping
.p2align 2
_ov_scoping:
    mov w0, #0
    ret
.text
