; The world border: its extent, still or on its way to another size, what stands in its way (the player's own body), the red
; warning, the wall, the damage outside, /worldborder and world_border.dat. A server tells it by six packets.
; Source: horizon-core/src/geometry/border.rs, horizon-client-render/src/{worldborder,border_render,collisions}.rs,
; hud_overlays.rs border_warning, horizon-gameplay/src/commands/worldborder.rs, game/network/remote/apply_packet.rs,
; terrain_cmds.rs border_damage, interface/scoreboard/mod.rs load_border and save_border. Main thread.
; What is simpler or missing: docs/PARITY-border.md.
;
; _bd_init()                        once, after _assets_open, _gfx_init and _veh_init: the picture, the player's collision
; _bd_reload()                      the picture again, for a new resource pack
; _bd_reset()                       vanilla's border: the world is left. Our own world is saved before that
; _bd_save() -> w0 0 or -1          beside _sb_save. Another dimension's is saved and read by _bd_tick itself
; _bd_tick(PL* or 0)                once a tick, after _player_tick. PL*: a world of our own, with its file and the damage outside.
;                                   0: a server's
; _bd_frame(const FP*, const PL*, w2 chunks drawn, s0 partial tick)   the wall and the warning of this frame
; _bd_in(w0 x, w1 z) -> w0 1        that block is inside (WorldBorder.isWithinBounds(BlockPos)). Leaf
; _bd_distance(d0 x, d1 z) -> d0    negative outside. Leaf
; _bd_bounds() -> x0 f64[4]          lowest x, z, highest x, z: _port_border of portal.s. Leaf
; _bd_on_packet                     listener of play.s for the packets 45 and 91 to 95: fn(ctx, const u64 *fields, w2 id)
; _bd_fields(u64 out[8])            the fields of packet 45 as play.s has them, for guests; _bd_version u32 rises with every
;                                   change that is not the border's own movement
; _bd_run(CX*, w1 C_WB_*) -> x0     /worldborder, for KC_HOOK; HOOK_NO when it is another command
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "command.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"

DCONSTS
.text

.macro LDD d, s                     ; clobbers x16
    adrp x16, \s@PAGE
    ldr \d, [x16, \s@PAGEOFF]
.endm

.set NW_BUF, 0
.set NW_LEN, 8
.set NW_SIZE, 32
.set NV_SIZE, 48
.set NT_INT, 3
.set NT_LONG, 4
.set NT_DOUBLE, 6
.set NT_COMPOUND, 10
.set DATA_VERSION, 5141
.set PATHCAP, 1024
.set BT_BORDER, 4                   ; beams.inc
.set MAXSIZE, 0x418c9c3700000000    ; 59999968.0
.set MAXCENTER, 0x417c9c3700000000  ; 29999984.0
.set HALF, 0x3fd3333340000000       ; 0.3f, half the player's width
.set HUGE, 0x42374876e8000000       ; 1.0e11
.set PINF, 0x7ff0000000000000

.macro LDX r, s
    adrp x\r, \s@PAGE
    ldr x\r, [x\r, \s@PAGEOFF]
.endm
.macro LDW r, s
    adrp x\r, \s@PAGE
    ldr w\r, [x\r, \s@PAGEOFF]
.endm

; the border. One, for the level the player is in
.set B_CX, 0                        ; f64 centre
.set B_CZ, 8
.set B_SIZE, 16                     ; f64 now and at the last tick; the same while it stands
.set B_PREV, 24
.set B_FROM, 32                     ; f64, f64, i64, i64: on its way
.set B_TO, 40
.set B_DUR, 48
.set B_LEFT, 56
.set B_ABS, 64                      ; f64 absoluteMaxSize
.set B_DMG, 72                      ; f64
.set B_SAFE, 80                     ; f64
.set B_WDIST, 88                    ; i32
.set B_WTIME, 92                    ; i32 ticks
.set B_KEPT, 96                     ; up to here default_border fills
.set B_MOVING, 96                   ; u32
.set B_LOADED, 100                  ; u32 LVL_DIM + 1 of the world of our own it is of, 0 none
.set B_SAVED, 104                   ; u32 there is a file
.set B_DIRTY, 108                   ; u32
.set B_BOUNDS, 112                  ; f64 min x, min z, max x, max z at partial tick 0: collision, distance, damage
.set B_TOTAL, 144
.section __TEXT,__const
.p2align 3
default_border:
    .double 0.0, 0.0, 59999968.0, 59999968.0
    .quad 0, 0, 0, 0
    .double 29999984.0, 0.2, 5.0
    .long 5, 300
.globl _bd_version
.zerofill __DATA,__common,_bd_version,4,2
.zerofill __DATA,__bss,bd,B_TOTAL,3
.zerofill __DATA,__bss,bd_next_boxes,8,3 ; who was asked for boxes before
.zerofill __DATA,__bss,bd_hurt,4,2
.zerofill __DATA,__bss,bd_dir,PATHCAP,3
.zerofill __DATA,__bss,bd_path,PATHCAP,3
.text

.macro FINITE d, to                 ; leaves for `to` unless it is a number and not infinite; clobbers d30
    fsub d30, \d, \d
    fcmp d30, #0.0
    b.ne \to
.endm

; ---------------------------------------------------------------- its extent

; Lat(d0 partial tick) -> d0-d3 min x, min z, max x, max z. Leaf: x9, d4-d7
Lat:
    ADR x9, bd
    ldp d4, d5, [x9, #B_SIZE]
    fsub d4, d4, d5
    fmadd d4, d0, d4, d5
    fmov d5, #0.5
    fmul d4, d4, d5
    ldp d5, d6, [x9, #B_CX]
    ldr d7, [x9, #B_ABS]
    fsub d0, d5, d4
    fsub d1, d6, d4
    fadd d2, d5, d4
    fadd d3, d6, d4
    fneg d6, d7
.irp d, d0, d1, d2, d3
    fmax \d, \d, d6
    fmin \d, \d, d7
.endr
    ret

; Lderive(): what follows from the extent. x9-x11, d0-d7
Lderive:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    movi d0, #0
    bl Lat
    stp d0, d1, [x9, #B_BOUNDS]
    stp d2, d3, [x9, #B_BOUNDS+16]
    ADR x10, _port_border               ; where the portals and the creatures look
    stp d0, d1, [x10]
    stp d2, d3, [x10, #16]
    ldp x29, x30, [sp], #16
    ret

FN _bd_bounds
    ADR x0, _port_border
    ret

; Lchanged(): somebody has changed it
Lchanged:
    ADR x9, bd
    mov w10, #1
    str w10, [x9, #B_DIRTY]
    ADR x9, _bd_version
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    b Lderive

; Lstill(d0 size): setSize without its limits
Lstill:
    ADR x9, bd
    stp d0, d0, [x9, #B_SIZE]
    str wzr, [x9, #B_MOVING]
    b Lchanged

; Lclamped(d0) -> d0 in 1 .. MAX_SIZE. Leaf: d1, x9
Lclamped:
    fmov d1, #1.0
    fmax d0, d0, d1
    MOV64 x9, MAXSIZE
    fmov d1, x9
    fmin d0, d0, d1
    ret

; Lset_size(d0): setSize
Lset_size:
    FINITE d0, 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lclamped
    ldp x29, x30, [sp], #16
    b Lstill
1:  ret

; Llerp(d0 from, d1 to, x0 ticks): lerpSizeBetween
Llerp:
    FINITE d0, 1f
    FINITE d1, 1f
    fcmp d0, #0.0
    b.mi 1f
    fcmp d1, #0.0
    b.mi 1f
    tbnz x0, #63, 1f
    fcmp d0, d1
    b.eq Lstill
    ADR x9, bd
    stp d0, d1, [x9, #B_FROM]
    stp x0, x0, [x9, #B_DUR]
    cmp x0, #0
    fcsel d0, d1, d0, eq                ; no time at all is the end of it
    stp d0, d0, [x9, #B_SIZE]
    mov w10, #1
    str w10, [x9, #B_MOVING]
    b Lchanged
1:  ret

; Lset_center(d0, d1)
Lset_center:
    FINITE d0, 1f
    FINITE d1, 1f
    ADR x9, bd
    stp d0, d1, [x9, #B_CX]
    b Lchanged
1:  ret

; Lstep(): one tick of its movement
Lstep:
    ADR x9, bd
    ldr w10, [x9, #B_MOVING]
    cbz w10, 1f
    str w10, [x9, #B_DIRTY]
    ldp x11, x12, [x9, #B_DUR]
    sub x12, x12, #1
    str x12, [x9, #B_LEFT]
    ldr d0, [x9, #B_SIZE]
    str d0, [x9, #B_PREV]
    ldp d2, d1, [x9, #B_FROM]           ; from, to
    cmp x12, #0
    b.le 2f
    scvtf d3, x11
    scvtf d4, x12
    fsub d4, d3, d4
    fdiv d4, d4, d3
    fmov d3, #1.0
    fcmp d4, d3
    b.pl 3f
    fsub d1, d1, d2
    fmadd d1, d4, d1, d2
3:  str d1, [x9, #B_SIZE]
    b Lderive
2:  stp d1, d1, [x9, #B_SIZE]
    str wzr, [x9, #B_MOVING]
    b Lderive
1:  ret

; _bd_distance(d0 x, d1 z) -> d0
FN _bd_distance
    ADR x9, bd+B_BOUNDS
    ldp d2, d3, [x9]
    ldp d4, d5, [x9, #16]
    fsub d2, d0, d2
    fsub d4, d4, d0
    fsub d3, d1, d3
    fsub d5, d5, d1
    fmin d0, d2, d4
    fmin d0, d0, d3
    fmin d0, d0, d5
    ret

; Lwithin(d0 x, d1 z, d2 margin) -> w0 1. Leaf: x9, d3-d6
Lwithin:
    ADR x9, bd+B_BOUNDS
    ldp d3, d4, [x9]
    ldp d5, d6, [x9, #16]
    fsub d3, d3, d2
    fsub d4, d4, d2
    fadd d5, d5, d2
    fadd d6, d6, d2
    fcmp d0, d3
    fccmp d1, d4, #8, ge                ; N alone: less
    cset w0, ge
    fcmp d0, d5
    csel w0, w0, wzr, mi
    fcmp d1, d6
    csel w0, w0, wzr, mi
    ret

FN _bd_in
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    scvtf d0, w0
    scvtf d1, w1
    movi d2, #0
    bl Lwithin
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- the player's collision

; bd_boxes(const double bounds[6], double *out or 0, w2 most) -> w0 how many: _player_boxes_fn. After the boats the four sides
; of the border, for a player who is inside or nearly (isInsideCloseToBorder): solid from the whole block on
bd_boxes:
    ENTER 192
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, #0
    LDX 9, bd_next_boxes
    cbz x9, 1f
    blr x9
    mov w22, w0
1:  cmp w22, w21
    b.hs 9f
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLAYER]
    cbz x9, 9f
    ldr d8, [x9, #PL_POS]
    ldr d9, [x9, #PL_POS+16]
    ldp d2, d3, [x19]                   ; margin: the wider side of what it moves through, at least a block
    ldp d4, d5, [x19, #16]              ; d4 min z, d5 max x
    ldr d6, [x19, #40]
    fsub d2, d5, d2
    fsub d4, d6, d4
    fabs d2, d2
    fabs d4, d4
    fmax d2, d2, d4
    fmov d3, #1.0
    fmax d10, d2, d3
    fmov d0, d8
    fmov d1, d9
    bl _bd_distance
    fadd d1, d10, d10
    fcmp d0, d1
    b.pl 9f
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl Lwithin
    cbz w0, 9f
    ADR x9, bd+B_BOUNDS
    ldp d0, d1, [x9]
    ldp d2, d3, [x9, #16]
    frintm d0, d0
    frintm d1, d1
    frintp d2, d2
    frintp d3, d3
    MOV64 x9, HUGE
    fmov d4, x9
    fneg d5, d4
    mov x9, sp
    mov w10, #4
2:  stp d5, d5, [x9]                    ; everywhere, four times
    stp d5, d4, [x9, #16]
    stp d4, d4, [x9, #32]
    add x9, x9, #48
    subs w10, w10, #1
    b.ne 2b
    str d0, [sp, #24]                   ; west of it: up to min x
    str d2, [sp, #48]                   ; east: from max x
    str d1, [sp, #96+40]                ; north: up to min z
    str d3, [sp, #144+16]               ; south: from max z
    ldp d16, d17, [x19]
    ldp d18, d19, [x19, #16]
    ldp d20, d21, [x19, #32]
    mov x9, sp
    mov w10, #4
    mov w11, #48
    cbz x20, 3f
    umaddl x20, w22, w11, x20
3:  ldp q0, q1, [x9]
    ldr q2, [x9, #32]
    ldp d3, d4, [x9], #16
    ldp d5, d6, [x9], #16
    ldp d7, d22, [x9], #16
    fcmp d3, d19                        ; do they touch? min x < their max x and so on
    b.ge 4f
    fcmp d6, d16
    b.le 4f
    fcmp d5, d21
    b.ge 4f
    fcmp d22, d18
    b.le 4f
    add w22, w22, #1
    cbz x20, 9f                         ; whether there is one was the question
    stp q0, q1, [x20], #32
    str q2, [x20], #16
    cmp w22, w21
    b.hs 9f
4:  subs w10, w10, #1
    b.ne 3b
9:  mov w0, w22
    LEAVE

; ---------------------------------------------------------------- set up

FN _bd_init
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _player_boxes_fn
    ldr x10, [x9]
    ADR x11, bd_boxes
    cmp x10, x11
    b.eq 1f
    ADR x12, bd_next_boxes
    str x10, [x12]
    str x11, [x9]
1:  CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:outside_border"
    bl _reg_find
    ADR x9, bd_hurt
    str w0, [x9]
    bl _bd_reset
    ldp x29, x30, [sp], #16
    b _bd_reload

FN _bd_reload
    ENTER 32
    CSTR x0, "assets/minecraft/textures/misc/forcefield.png"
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
    mov w0, #BT_BORDER
    mov x1, x21
    ldp w2, w3, [sp, #8]
    bl _gfx_set_beam
    mov x0, x21
    bl _free
9:  LEAVE

FN _bd_reset
    ADR x9, bd
    ADR x10, default_border
.set at, 0
.rept B_KEPT / 32
    ldp q0, q1, [x10, #at]
    stp q0, q1, [x9, #at]
    .set at, at + 32
.endr
    stp xzr, xzr, [x9, #B_MOVING]
    ADR x9, _gfx_border
    str wzr, [x9]
    ADR x9, _ov_border
    str wzr, [x9]
    ADR x9, _bd_version
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    b Lderive

; ---------------------------------------------------------------- what a server says of it

FN _bd_on_packet
    ENTER
    mov x19, x1
    cmp w2, #45
    b.ne 1f
    ldp d0, d1, [x19]
    bl Lset_center
    ldr x0, [x19, #32]
    cmp x0, #0
    b.le 2f
    ldp d0, d1, [x19, #16]
    bl Llerp
    b 3f
2:  ldr d0, [x19, #24]
    bl Lset_size
3:  ADR x20, bd
    ldr w9, [x19, #40]
    tbnz w9, #31, 4f
    scvtf d0, w9
    str d0, [x20, #B_ABS]
4:  ldr w9, [x19, #48]
    ldr w10, [x19, #56]
    stp w9, w10, [x20, #B_WDIST]
    b 8f
1:  sub w9, w2, #91
    cmp w9, #4
    b.hi 9f
    ADR x20, bd
    cbnz w9, 5f
    ldp d0, d1, [x19]
    bl Lset_center
    b 9f
5:  cmp w9, #2
    b.hi 7f
    b.eq 6f
    ldp d0, d1, [x19]
    ldr x0, [x19, #16]
    bl Llerp
    b 9f
6:  ldr d0, [x19]
    bl Lset_size
    b 9f
7:  ldr w10, [x19]
    cmp w9, #3
    b.eq 71f
    str w10, [x20, #B_WDIST]
    b 8f
71: str w10, [x20, #B_WTIME]
8:  bl Lchanged
9:  LEAVE

FN _bd_fields
    ADR x9, bd
    ldp x10, x11, [x9, #B_CX]
    stp x10, x11, [x0]
    ldp d0, d1, [x9, #B_FROM]
    ldr x12, [x9, #B_LEFT]
    ldr d2, [x9, #B_SIZE]
    ldr w10, [x9, #B_MOVING]
    cmp w10, #0
    fcsel d1, d1, d2, ne
    csel x12, x12, xzr, ne
    stp d2, d1, [x0, #16]
    ldr d0, [x9, #B_ABS]
    fcvtzs x10, d0
    stp x12, x10, [x0, #32]
    ldrsw x10, [x9, #B_WDIST]
    ldrsw x11, [x9, #B_WTIME]
    stp x10, x11, [x0, #48]
    ret

; ---------------------------------------------------------------- world_border.dat

.macro GETD key, reg, to            ; that double of the NV at sp+NV_SIZE into d0, or `to` without
    add x0, sp, #2*NV_SIZE
    add x1, sp, #NV_SIZE
    CSTR x2, "\key"
    bl _nbtr_get
    cmp w0, #NT_DOUBLE
    b.ne \to
    add x0, sp, #2*NV_SIZE
    bl _nbtr_num
.endm
.macro GETI key, type, to           ; likewise a whole number into x0
    add x0, sp, #2*NV_SIZE
    add x1, sp, #NV_SIZE
    CSTR x2, "\key"
    bl _nbtr_get
    cmp w0, #\type
    b.ne \to
    add x0, sp, #2*NV_SIZE
    bl _nbtr_int
.endm
; Lunpack(x0 the file's bytes, x1 how many, not yet unzipped): WorldBorder::unpack
Lunpack:
    ENTER 3*NV_SIZE+16
    ADR x20, bd
    add x2, sp, #3*NV_SIZE
    mov x3, #0x1000000
    bl _nbt_inflate
    mov x19, x0
    cbz x0, 9f
    mov x0, sp
    mov x1, x19
    ldr x2, [sp, #3*NV_SIZE]
    bl _nbtr_root
    cbz w0, 8f
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "data"
    bl _nbtr_get
    cmp w0, #NT_COMPOUND
    b.ne 8f
    GETD damage_per_block, d0, 1f
    str d0, [x20, #B_DMG]
1:  GETD safe_zone, d0, 1f
    str d0, [x20, #B_SAFE]
1:  GETI warning_blocks, NT_INT, 1f
    str w0, [x20, #B_WDIST]
1:  GETI warning_time, NT_INT, 1f
    str w0, [x20, #B_WTIME]
1:  movi d8, #0
    movi d9, #0
    GETD center_x, d0, 1f
    fmov d8, d0
1:  GETD center_z, d0, 1f
    fmov d9, d0
1:  fmov d0, d8
    fmov d1, d9
    bl Lset_center
    GETD size, d0, 1f
    bl Lset_size
1:  GETI lerp_time, NT_LONG, 8f
    mov x21, x0
    cmp x0, #0
    b.le 8f
    ldr d0, [x20, #B_SIZE]
    GETD lerp_target, d0, 1f
    b 2f
1:  ldr d0, [x20, #B_SIZE]
2:  bl Lclamped
    fmov d1, d0
    ldr d0, [x20, #B_SIZE]
    mov x0, x21
    bl Llerp
8:  mov x0, x19
    bl _rt_free
9:  LEAVE

; Lensure(): the border is that of the level of our own which is there
Lensure:
    ENTER 16
    ADR x19, bd
    ADR x9, _lvl_main
    ldr w20, [x9, #LVL_DIM]
    add w20, w20, #1
    ldr w9, [x19, #B_LOADED]
    cmp w9, w20
    b.eq 9f
    bl _bd_save                         ; that of the dimension that was
    bl _bd_reset
    str w20, [x19, #B_LOADED]
    ADR x0, bd_dir
    mov x1, #PATHCAP
    mov w2, #SP_DIMDATA
    mov x3, #0
    bl _save_path
    ADR x0, bd_path
    mov x1, #PATHCAP
    mov w2, #SP_DIMDATA
    CSTR x3, "world_border.dat"
    bl _save_path
    tbnz w0, #31, 9f
    ADR x0, bd_path
    mov x1, sp
    bl _rt_read_file
    cbnz x0, 1f
    cmp w20, #1
    b.ne 9f
    b 2f                                ; older versions kept the Overworld's at the top
1:  mov x21, x0
    ldr x1, [sp]
    bl Lunpack
    mov x0, x21
    bl _rt_free
    mov w9, #1
    str w9, [x19, #B_SAVED]
    str wzr, [x19, #B_DIRTY]
    b 9f
2:  sub sp, sp, #PATHCAP
    mov x0, sp
    mov x1, #PATHCAP
    mov w2, #SP_DATA
    CSTR x3, "world_border.dat"
    bl _save_path
    tbnz w0, #31, 9f
    mov x0, sp
    add x1, sp, #PATHCAP
    bl _rt_read_file
    cbz x0, 9f
    mov x21, x0
    ldr x1, [sp, #PATHCAP]
    bl Lunpack
    mov x0, x21
    bl _rt_free
    mov w9, #1
    str w9, [x19, #B_SAVED]
9:  LEAVE

.macro WD key, off
    ldr d0, [x19, #\off]
    mov x0, sp
    CSTR x1, "\key"
    bl _nbtw_double
.endm
.macro WI key, off
    ldr w2, [x19, #\off]
    mov x0, sp
    CSTR x1, "\key"
    bl _nbtw_int
.endm
FN _bd_save
    ENTER (NW_SIZE + 16)
    ADR x19, bd
    mov w22, #0
    ldr w9, [x19, #B_LOADED]
    ldr w10, [x19, #B_DIRTY]
    cmp w9, #0
    ccmp w10, #0, #4, ne
    b.eq 9f
    ADR x9, bd_path
    ldrb w9, [x9]
    cbz w9, 9f
    ldr w9, [x19, #B_SAVED]
    cbnz w9, 2f
    ldr w9, [x19, #B_MOVING]
    cbnz w9, 2f
    ADR x10, default_border             ; without a file vanilla's border is not worth one
    ldp x11, x12, [x10, #B_CX]
    ldp x13, x14, [x19, #B_CX]
    cmp x11, x13
    ccmp x12, x14, #0, eq
    ldr x11, [x10, #B_SIZE]
    ldr x13, [x19, #B_SIZE]
    ccmp x11, x13, #0, eq
    ldp x11, x12, [x10, #B_DMG]
    ldp x13, x14, [x19, #B_DMG]
    ccmp x11, x13, #0, eq
    ccmp x12, x14, #0, eq
    ldr x11, [x10, #B_WDIST]
    ldr x13, [x19, #B_WDIST]
    ccmp x11, x13, #0, eq
    b.eq 9f
2:  mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "data"
    bl _nbtw_begin
    WD center_x, B_CX
    WD center_z, B_CZ
    WD size, B_SIZE
    WD damage_per_block, B_DMG
    WD safe_zone, B_SAFE
    WI warning_blocks, B_WDIST
    WI warning_time, B_WTIME
    ldr w20, [x19, #B_MOVING]
    ldr d0, [x19, #B_TO]
    ldr d1, [x19, #B_SIZE]
    cmp w20, #0
    fcsel d0, d0, d1, ne
    mov x0, sp
    CSTR x1, "lerp_target"
    bl _nbtw_double
    cmp w20, #0
    ldr x2, [x19, #B_LEFT]
    csel x2, x2, xzr, ne
    mov x0, sp
    CSTR x1, "lerp_time"
    bl _nbtw_long
    mov x0, sp
    bl _nbtw_end
    mov x0, sp
    CSTR x1, "DataVersion"
    mov w2, #DATA_VERSION
    bl _nbtw_int
    mov x0, sp
    bl _nbtw_end
    ldp x0, x1, [sp, #NW_BUF]
    add x2, sp, #NW_SIZE
    mov w3, #1
    mov x4, #0
    bl _nbt_deflate
    mov x21, x0
    mov x0, sp
    bl _nbtw_free
    mov w22, #-1
    cbz x21, 9f
    ADR x0, bd_dir
    bl _rt_mkdirs
    ADR x0, bd_path
    mov x1, x21
    ldr x2, [sp, #NW_SIZE]
    bl _rt_write_file
    mov w22, w0
    mov x0, x21
    bl _rt_free
    cbnz w22, 9f
    mov w9, #1
    str w9, [x19, #B_SAVED]
    str wzr, [x19, #B_DIRTY]
9:  mov w0, w22
    LEAVE

; ---------------------------------------------------------------- the tick

FN _bd_tick
    ENTER
    mov x19, x0
    cbz x0, 1f
    bl Lensure
1:  bl Lstep
    cbz x19, 9f
    ADR x20, bd
    LDW 9, _sv_dead
    cbnz w9, 9f
    ldr d8, [x19, #PL_POS]              ; border_damage: not all of the body is inside
    ldr d9, [x19, #PL_POS+16]
    MOV64 x9, HALF
    fmov d10, x9
    fsub d0, d8, d10
    fsub d1, d9, d10
    movi d2, #0
    bl Lwithin
    mov w21, w0
    fadd d0, d8, d10
    fadd d1, d9, d10
    movi d2, #0
    bl Lwithin
    tst w0, w21
    b.ne 9f
    fmov d0, d8
    fmov d1, d9
    bl _bd_distance
    ldp d2, d1, [x20, #B_DMG]           ; amount, safe zone
    fadd d0, d0, d1
    fcmp d0, #0.0
    b.pl 9f
    fcmp d2, #0.0
    b.le 9f
    fnmul d0, d0, d2
    frintm d0, d0
    fmov d1, #1.0
    fmax d0, d0, d1
    fcvt s0, d0
    ADR x0, _sv_vit
    ADR x9, bd_hurt
    ldr w1, [x9]
    mov x2, #0
    bl _vit_hurt
9:  LEAVE

; ---------------------------------------------------------------- the picture

; the walls of gfx.s, _gfx_border: BorderWalls of world.metal
.set GB_N, 0                        ; u32 quads
.set GB_SCROLL, 4                   ; f32
.set GB_COLOR, 16                   ; f32[4]
.set GB_V, 32                       ; f32 x y z u v, 16 times

.macro VERT x, y, z, u, v
    stp \x, \y, [x10], #8
    stp \z, \u, [x10], #8
    str \v, [x10], #4
.endm
.set QUAD, 80
; x19 FP, x20 PL, x21 _gfx_border, x22 bd. d8 min x, d9 min z, d10 max x, d11 max z; d12 the distance drawn
FN _bd_frame
    ENTER 4*QUAD+64
    mov x19, x0
    mov x20, x1
    ADR x21, _gfx_border
    ADR x22, bd
    str wzr, [x21, #GB_N]
    lsl w9, w2, #4
    scvtf d12, w9
    mov w10, #2048                      ; the view's end: four times the chunks, or where clouds are drawn
    lsl w9, w9, #2
    cmp w9, w10
    csel w9, w9, w10, gt
    scvtf s13, w9
    fcvt d0, s0
    bl Lat
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    fmov d11, d3
    ; the warning: border_warning of hud_overlays.rs
    ldr d0, [x20, #PL_POS]
    ldr d1, [x20, #PL_POS+16]
    bl _bd_distance
    fcvt s0, d0
    fcvt d0, s0
    movi d1, #0
    ldr w9, [x22, #B_MOVING]
    cbz w9, 1f
    ldp d2, d3, [x22, #B_FROM]
    ldr x9, [x22, #B_DUR]
    cbz x9, 1f
    scvtf d4, x9
    fabd d5, d2, d3
    fdiv d4, d5, d4
    ldr w9, [x22, #B_WTIME]
    scvtf d5, w9
    fmul d4, d4, d5
    ldr d5, [x22, #B_SIZE]
    fabd d5, d3, d5
    fmin d1, d4, d5
1:  ldr w9, [x22, #B_WDIST]
    scvtf d2, w9
    fmax d1, d1, d2
    movi d3, #0
    fcmp d0, d1
    b.pl 2f
    fdiv d0, d0, d1
    fcvt s0, d0
    fmov s3, #1.0
    fsub s3, s3, s0
2:  ADR x9, _ov_border
    str s3, [x9]

    ; BorderRenderState: is any of it near
    ldr d14, [x19, #FP_CAMX]
    ldr d15, [x19, #FP_CAMZ]
    fsub d0, d10, d12                   ; deep inside
    fcmp d14, d0
    b.pl 3f
    fadd d0, d8, d12
    fcmp d14, d0
    b.le 3f
    fsub d0, d11, d12
    fcmp d15, d0
    b.pl 3f
    fadd d0, d9, d12
    fcmp d15, d0
    b.gt 9f
3:  fsub d0, d8, d12                    ; far outside
    fcmp d14, d0
    b.mi 9f
    fadd d0, d10, d12
    fcmp d14, d0
    b.gt 9f
    fsub d0, d9, d12
    fcmp d15, d0
    b.mi 9f
    fadd d0, d11, d12
    fcmp d15, d0
    b.gt 9f
    fmov d0, d14
    fmov d1, d15
    bl _bd_distance
    fdiv d0, d0, d12
    fmov d1, #1.0
    fsub d0, d1, d0
    fmul d0, d0, d0
    fmul d0, d0, d0
    fmin d0, d0, d1
    fcvt s3, d0
    fcmp s3, #0.0
    b.le 9f
    ldr w9, [x22, #B_MOVING]            ; BorderStatus.getColor
    MOV32 w10, 0x20a0ff
    cbz w9, 4f
    ldp d0, d1, [x22, #B_FROM]
    fcmp d1, d0
    MOV32 w10, 0x40ff80
    MOV32 w11, 0xff3030
    csel w10, w11, w10, mi
4:  mov w9, #255
    ucvtf s4, w9
    ubfx w9, w10, #16, #8
    ucvtf s0, w9
    ubfx w9, w10, #8, #8
    ucvtf s1, w9
    and w9, w10, #0xff
    ucvtf s2, w9
    fdiv s0, s0, s4
    fdiv s1, s1, s4
    fdiv s2, s2, s4
    stp s0, s1, [x21, #GB_COLOR]
    stp s2, s3, [x21, #GB_COLOR+8]
    bl _rt_time_ns                      ; once round in three seconds
    MOV32 w9, 1000000
    udiv x0, x0, x9
    mov w9, #3000
    udiv x10, x0, x9
    msub x0, x10, x9, x0
    ucvtf s0, w0
    ucvtf s1, w9
    fdiv s0, s0, s1
    str s0, [x21, #GB_SCROLL]

    ; how near each side is, before the bounds move in by a hundredth: north, south, west, east, the nearest first
    add x9, sp, #4*QUAD
    fsub d0, d15, d9
    fsub d1, d11, d15
    fsub d2, d14, d8
    fsub d3, d10, d14
    stp d0, d1, [x9]
    stp d2, d3, [x9, #16]
    MOV32 w10, 0x03010002               ; which of the quads below that is, a byte each
    str w10, [x9, #32]

    ; rebuildWorldBorderBuffer, each frame: the walls as far as the view, from whole blocks on so that the picture stands still
    LITD d7, Lp01
    fadd d8, d8, d7
    fadd d9, d9, d7
    fsub d10, d10, d7
    fsub d11, d11, d7
    fsub d0, d14, d12
    frintm d0, d0
    fmax d0, d0, d8                     ; min x
    fadd d1, d14, d12
    frintp d1, d1
    fmin d1, d1, d10                    ; max x
    fsub d2, d15, d12
    frintm d2, d2
    fmax d2, d2, d9                     ; min z
    fadd d3, d15, d12
    frintp d3, d3
    fmin d3, d3, d11                    ; max z
    fmov s31, #0.5
    fcvtms x9, d0
    and w9, w9, #1
    scvtf s16, w9
    fmul s16, s16, s31                  ; u of x: from, to
    fsub d4, d1, d0
    fcvt s17, d4
    fmul s17, s17, s31
    fadd s17, s17, s16
    fcvtms x9, d2
    and w9, w9, #1
    scvtf s18, w9
    fmul s18, s18, s31                  ; u of z
    fsub d4, d3, d2
    fcvt s19, d4
    fmul s19, s19, s31
    fadd s19, s19, s18
    ldr d5, [x19, #FP_CAMY]
    fmov d6, #0.5
    fmul d6, d5, d6
    frintm d7, d6
    fsub d6, d7, d6
    fcvt s20, d6                        ; v at the top, then below
    fadd s21, s20, s13
    fneg d5, d5
    fcvt s5, d5
    fsub s22, s5, s13                   ; y of the bottom, of the top, from the camera
    fadd s23, s5, s13
    fsub d0, d0, d14                    ; all from the camera
    fcvt s0, d0
    fsub d1, d1, d14
    fcvt s1, d1
    fsub d2, d2, d15
    fcvt s2, d2
    fsub d3, d3, d15
    fcvt s3, d3
    fsub d11, d11, d15
    fcvt s24, d11                       ; the south wall's z
    fsub d10, d10, d14
    fcvt s25, d10                       ; the east wall's x
    mov x10, sp
    VERT s0, s22, s24, s16, s21         ; south
    VERT s1, s22, s24, s17, s21
    VERT s1, s23, s24, s17, s20
    VERT s0, s23, s24, s16, s20
    VERT s0, s22, s2, s18, s21          ; west
    VERT s0, s22, s3, s19, s21
    VERT s0, s23, s3, s19, s20
    VERT s0, s23, s2, s18, s20
    VERT s1, s22, s2, s16, s21          ; north
    VERT s0, s22, s2, s17, s21
    VERT s0, s23, s2, s17, s20
    VERT s1, s23, s2, s16, s20
    VERT s25, s22, s3, s18, s21         ; east
    VERT s25, s22, s2, s19, s21
    VERT s25, s23, s2, s19, s20
    VERT s25, s23, s3, s18, s20

    add x10, x21, #GB_V
    mov w11, #0
    MOV64 x9, PINF
    fmov d7, x9
    add x12, sp, #4*QUAD
5:  mov w13, #-1                        ; the nearest that is left; the first of two as near
    fmov d6, d12
    mov w14, #0
6:  ldr d0, [x12, w14, uxtw #3]
    fcmp d0, d6
    b.pl 7f
    fmov d6, d0
    mov w13, w14
7:  add w14, w14, #1
    cmp w14, #4
    b.lo 6b
    tbnz w13, #31, 8f
    str d7, [x12, w13, uxtw #3]
    add x9, x12, #32
    ldrb w9, [x9, w13, uxtw]
    mov w14, #QUAD
    umull x9, w9, w14
    add x9, sp, x9
    ldp q0, q1, [x9]
    ldp q2, q3, [x9, #32]
    ldr q4, [x9, #64]
    stp q0, q1, [x10], #32
    stp q2, q3, [x10], #32
    str q4, [x10], #16
    add w11, w11, #1
    cmp w11, #4
    b.lo 5b
8:  str w11, [x21, #GB_N]
9:  LEAVE

; ---------------------------------------------------------------- /worldborder

.macro M key
    CSTR x0, "\key"
    bl _cx_msg
.endm
.macro MF dreg, decimals            ; its next argument: "%.<decimals>f"
    fmov d0, \dreg
    mov w1, #\decimals
    bl Lfixed
.endm
.macro OKRET r=wzr
    mov w19, \r
    bl _cx_ok
    sxtw x0, w19
    LEAVE
.endm
.macro FAIL key
    CSTR x0, "\key"
    bl _cx_failk
.endm
; Lfixed(d0, w1 decimals): String.format as the next argument of the message. Lseconds(x0 ticks)
Lseconds:
    scvtf d0, x0
    fmov d1, #20.0
    fdiv d0, d0, d1
    mov w1, #2
Lfixed:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x19, [sp, #16]
    str d0, [sp, #24]
    str w1, [sp, #32]
    mov x0, #400
    bl _cx_al
    mov x19, x0
    ldr d0, [sp, #24]
    ldr w1, [sp, #32]
    bl _num_fixed
    strb wzr, [x19, x0]
    mov x1, x19
    bl _cx_arg_s
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
; Larg(x1 name) -> x0 AV_I of it, w1 1; or 0, 0
Larg:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _cx_get
    mov w1, #0
    cbz x0, 1f
    ldr x0, [x0, #AV_I]
    mov w1, #1
1:  ldp x29, x30, [sp], #16
    ret

FN _bd_run
    ENTER 32
    mov x28, x0
    sub w20, w1, #C_WB_GET
    cmp w20, #C_WB_WTIME - C_WB_GET
    b.hi 9f
    bl Lensure
    ADR x27, bd
    ldr d8, [x27, #B_SIZE]
    adr x9, Lwb_tab
    ldrsw x10, [x9, w20, uxtw #2]
    add x9, x9, x10
    br x9
Lwb_tab:
    .long Lwb_get-Lwb_tab, Lwb_size-Lwb_tab, Lwb_size-Lwb_tab, Lwb_center-Lwb_tab
    .long Lwb_damage-Lwb_tab, Lwb_damage-Lwb_tab, Lwb_wdist-Lwb_tab, Lwb_wtime-Lwb_tab
9:  MOV64 x0, HOOK_NO
    LEAVE

Lwb_get:
    M "commands.worldborder.get"
    MF d8, 0
    fmov d0, #0.5
    fadd d0, d8, d0
    fcvtms w21, d0
    OKRET w21

Lwb_size:                           ; add, set
    CSTR x1, "distance"
    bl Larg
    fmov d9, x0
    CSTR x1, "time"
    bl Larg
    mov x21, x0
    cmp w20, #C_WB_ADD - C_WB_GET
    b.ne 1f
    fadd d9, d8, d9
    cbz w1, 1f                          ; what is left of a change on its way counts too
    ldr w9, [x27, #B_MOVING]
    ldr x10, [x27, #B_LEFT]
    cmp w9, #0
    csel x10, x10, xzr, ne
    add x21, x21, x10
1:  fcmp d8, d9
    b.ne 2f
    FAIL "commands.worldborder.set.failed.nochange"
2:  fmov d0, #1.0
    fcmp d9, d0
    b.pl 3f
    FAIL "commands.worldborder.set.failed.small"
3:  MOV64 x9, MAXSIZE
    fmov d0, x9
    fcmp d9, d0
    b.le 4f
    M "commands.worldborder.set.failed.big"
    MOV64 x1, MAXSIZE
    mov w2, #A_DBL
    bl _cx_arg
    bl _cx_failm
4:  cmp x21, #0
    b.le 6f
    fmov d0, d8
    fmov d1, d9
    mov x0, x21
    bl Llerp
    fcmp d9, d8
    CSTR x0, "commands.worldborder.set.grow"
    CSTR x9, "commands.worldborder.set.shrink"
    csel x0, x0, x9, gt
    bl _cx_msg
    MF d9, 1
    mov x0, x21
    bl Lseconds
    b 7f
6:  fmov d0, d9
    bl Lset_size
    M "commands.worldborder.set.immediate"
    MF d9, 1
7:  fsub d0, d9, d8
    fcvtzs w21, d0
    OKRET w21

Lwb_center:
    CSTR x1, "pos"
    bl _cx_get
    mov x1, sp
    bl _cx_pos
    ldr d0, [sp]                        ; Vec2Argument.getVec2 gives floats
    ldr d1, [sp, #16]
    fcvt s0, d0
    fcvt s1, d1
    fcvt d9, s0
    fcvt d10, s1
    ldp d0, d1, [x27, #B_CX]
    fcmp d9, d0
    fccmp d10, d1, #0, eq
    b.ne 1f
    FAIL "commands.worldborder.center.failed"
1:  MOV64 x9, MAXCENTER
    fmov d0, x9
    fabs d1, d9
    fabs d2, d10
    fmax d1, d1, d2
    fcmp d1, d0
    b.le 2f
    M "commands.worldborder.set.failed.far"
    MOV64 x1, MAXCENTER
    mov w2, #A_DBL
    bl _cx_arg
    bl _cx_failm
2:  fmov d0, d9
    fmov d1, d10
    bl Lset_center
    M "commands.worldborder.center.success"
    MF d9, 2
    MF d10, 2
    OKRET

Lwb_damage:                         ; amount, buffer
    cmp w20, #C_WB_AMOUNT - C_WB_GET
    cset w22, eq
    add x23, x27, #B_DMG
    add x9, x27, #B_SAFE
    csel x23, x23, x9, eq
    CSTR x1, "damagePerBlock"
    CSTR x9, "distance"
    cmp w22, #0
    csel x1, x1, x9, ne
    bl Larg
    fmov d9, x0
    ldr d0, [x23]
    fcmp d0, d9
    b.ne 1f
    CSTR x0, "commands.worldborder.damage.amount.failed"
    CSTR x9, "commands.worldborder.damage.buffer.failed"
    cmp w22, #0
    csel x0, x0, x9, ne
    bl _cx_failk
1:  str d9, [x23]
    bl Lchanged
    CSTR x0, "commands.worldborder.damage.amount.success"
    CSTR x9, "commands.worldborder.damage.buffer.success"
    cmp w22, #0
    csel x0, x0, x9, ne
    bl _cx_msg
    MF d9, 2
    fcvtzs w21, d9
    OKRET w21

Lwb_wdist:
    CSTR x1, "distance"
    bl Larg
    mov w21, w0
    ldr w9, [x27, #B_WDIST]
    cmp w9, w21
    b.ne 1f
    FAIL "commands.worldborder.warning.distance.failed"
1:  str w21, [x27, #B_WDIST]
    bl Lchanged
    M "commands.worldborder.warning.distance.success"
    sxtw x1, w21
    bl _cx_arg_i
    OKRET w21

Lwb_wtime:
    CSTR x1, "time"
    bl Larg
    mov w21, w0
    ldr w9, [x27, #B_WTIME]
    cmp w9, w21
    b.ne 1f
    FAIL "commands.worldborder.warning.time.failed"
1:  str w21, [x27, #B_WTIME]
    bl Lchanged
    M "commands.worldborder.warning.time.success"
    sxtw x0, w21
    bl Lseconds
    OKRET w21
