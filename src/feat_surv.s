; The block rules generation asks for: canSurvive, isFaceSturdy, canAttachTo and updateShape over the nine proto
; chunks. The rules themselves are blockplace.s and blocktick.s; every worker calls them with its own copy of their
; state (x28) whose BX_GEN points to the readers and tick lists below.
; After reference/horizon crates/horizon-world/src/worldgen/generator_decoration.rs (ShapeLevel, World) and
; level/shapes.rs (quiet_shape_update).
.include "blk.inc"                  ; first: it has a PC_FLAGS and a PC_SIZE of its own
.include "featpriv.inc"

; what DW_BX points to
.set SV_BX, 0
.set SV_LVL, BX_SIZE            ; a level without chunks: heights, dimension, random
.set SV_DW, SV_LVL+LVL_SIZE     ; DW*
.set SV_SIZE, SV_DW+16

; quiet shapes, two bytes per state: what updateShape does with it, and its distance as a leaf's neighbour
.set QS_KEEPS, 255              ; nothing
.set QS_LOUD, 254               ; ask the rule
                                ; else the distance of a dry leaf: it only asks for a tick
.zerofill __DATA,__bss,sv_quiet,8,3
.zerofill __DATA,__bss,sv_nochunks,MAP_DIM*MAP_DIM*8,4

.section __DATA,__const
.p2align 3
sv_gen: .quad sv_get, sv_loaded, sv_light, sv_tick, sv_ftick
.section __TEXT,__const
sv_order: .byte 4, 5, 2, 3, 0, 1, 0xff, 0       ; Block.UPDATE_SHAPE_ORDER
sv_step:  .byte 0,-1,0,0, 0,1,0,0, 0,0,-1,0, 0,0,1,0, -1,0,0,0, 1,0,0,0
.p2align 2
.text

; _dc_makesurv(DD*): once per world, main thread, after _dk_tables. The table depends on the pack alone.
FN _dc_makesurv
    ENTER
    mov x19, x0
    ADR x28, _bx
    ldr w9, [x28, #BX_READY]
    cbnz w9, 1f
    bl _blk_init
    cbz w0, 1f
    CSTR x0, "decoration: no block behaviour in the pack"
    b _rt_panic
1:  ADR x20, sv_quiet
    ldr x21, [x20]
    cbnz x21, 9f
    ldr w22, [x19, #DD_NSTATES]
    lsl w0, w22, #1
    bl _malloc
    cbz x0, 8f
    mov x21, x0
    str x0, [x20]
    ; handlers of the two kinds that are quiet
    CSTR x0, "minecraft:air"
    bl _st_find
    bl sv_handler
    mov x23, x0
    CSTR x0, "minecraft:oak_leaves"
    bl _st_find
    bl sv_handler
    mov x24, x0
    mov w25, #0
2:  ldr x9, [x19, #DD_SF]
    ldr w26, [x9, w25, uxtw #2]
    mov w0, w25
    CSTR x1, "distance"
    bl _st_get_str
    mov w27, #-1
    cbz x0, 3f
    bl _atoi
    mov w27, w0
3:  ; its distance as a neighbour
    mov w9, #127
    cmp w27, #0
    csel w9, w27, w9, ge
    tst w26, #SFL_KEEPLEAF
    csel w9, wzr, w9, ne
    add x10, x21, w25, uxtw #1
    strb w9, [x10, #1]
    ; what it does itself
    mov w0, w25
    bl sv_handler
    mov w9, #QS_LOUD
    tst w26, #SFL_WATERLOGGED
    b.ne 4f
    cmp x0, x24
    csel w9, w27, w9, eq
    cmp x0, x23
    mov w10, #QS_KEEPS
    csel w9, w10, w9, eq
4:  add x10, x21, w25, uxtw #1
    strb w9, [x10]
    add w25, w25, #1
    cmp w25, w22
    b.lo 2b
    ; the rule of nether_portal is the only one that writes shared memory. Generation places none: leave it alone
    CSTR x0, "minecraft:nether_portal"
    bl _blk_find
    ldr x9, [x19, #DD_BLOCKS]
    ubfiz x10, x0, #6, #32
    add x9, x9, x10
    ldp w10, w11, [x9, #BK_FIRST]
    mov w12, #QS_KEEPS
5:  add x9, x21, w10, uxtw #1
    strb w12, [x9]
    add w10, w10, #1
    subs w11, w11, #1
    b.ne 5b
9:  str x21, [x19, #DD_QUIET]
    LEAVE
8:  CSTR x0, "decoration: out of memory"
    b _rt_panic

; sv_handler(w0 state) -> x0 its updateShape handler. x28 = _bx
sv_handler:
    ldr x9, [x28, #BX_ST]
    mov w10, #ST_SIZE
    umaddl x9, w0, w10, x9
    ldrh w9, [x9, #ST_BLOCK]
    ldr x10, [x28, #BX_BCLS]
    ldrh w9, [x10, w9, uxtw #1]
    ldr x10, [x28, #BX_HT+8*M_SHAPE]
    ldr x0, [x10, w9, uxtw #3]
    ret

; _dc_newsurv(DW*): the worker's copy of the rules' state
FN _dc_newsurv
    ENTER
    mov x19, x0
    mov x0, #1
    mov x1, #SV_SIZE
    bl _wa_calloc
    cbz x0, 8b
    mov x20, x0
    str x0, [x19, #DW_BX]
    ADR x1, _bx
    mov x2, #BX_SIZE
    bl _memcpy
    add x21, x20, #SV_LVL
    str x21, [x20, #BX_LVL]
    ADR x9, sv_gen
    str x9, [x20, #BX_GEN]
    str x19, [x20, #SV_DW]
    str wzr, [x20, #BX_NSTK]
    str wzr, [x20, #BX_NADD]
    str wzr, [x20, #BX_CNT]
    ldr x9, [x19, #DW_WG]
    ldp w10, w11, [x9, #WG_DMINY]
    stp w10, w11, [x21, #LVL_MINY]
    ldr w10, [x9, #WG_DIM]
    str w10, [x21, #LVL_DIM]
    ldr x10, [x9, #WG_SEED]
    str x10, [x21, #LVL_SEED]
    mov w10, #1
    str w10, [x21, #LVL_AUTH]
    ADR x10, sv_nochunks
    str x10, [x21, #LVL_CHUNKS]
    LEAVE

; ---- what the rules read and ask for. x28 = the copy ----

; sv_get(x0 P) -> w0 state; state 0 outside the nine chunks
sv_get:
    UNP x0
    ldr x0, [x28, #SV_DW]
    ldp w9, w10, [x0, #DW_X0]
    sub w9, w1, w9
    sub w10, w3, w10
    cmp w9, #48
    b.hs 2f
    cmp w10, #48
    b.hs 2f
    b _dc_get
2:  mov w0, #0
    ret
; sv_loaded(x0 P) -> w0 inside the nine chunks
sv_loaded:
    UNP x0
    ldr x0, [x28, #SV_DW]
    ldp w9, w10, [x0, #DW_X0]
    sub w9, w1, w9
    sub w10, w3, w10
    cmp w9, #48
    cset w0, lo
    cmp w10, #48
    csel w0, w0, wzr, lo
    ret
; sv_light(x0 P) -> w0 0: there is no light yet
sv_light:
    mov w0, #0
    ret
; sv_tick(x0 P, w1 block, w2 delay)
sv_tick:
    mov w4, w1
    mov w5, w2
    UNP x0
    ldr x0, [x28, #SV_DW]
    ldr x9, [x0, #DW_DD]
    ldr x9, [x9, #DD_BLOCKS]
    ubfiz x10, x4, #6, #32
    add x9, x9, x10
    ldr w4, [x9, #BK_DEFAULT]
    b _dc_btick
.if BK_SIZE - 64
    .error "BK_SIZE changed"
.endif
; sv_ftick(x0 P, w1 fluid, w2 delay)
sv_ftick:
    mov w4, w1
    mov w5, w2
    UNP x0
    ldr x0, [x28, #SV_DW]
    b _dc_ftick

; ---- exports ----

; _dc_survives(DW*, x, y, z, w4 state) -> w0 1 when the state may stand there (canSurvive)
FN _dc_survives
    ENTER
    ldr x28, [x0, #DW_BX]
    PK x0, w1, w2, w3
    mov w1, w4
    bl _bx_survive
    LEAVE

; _dc_sturdy(DW*, x, y, z, w4 direction) -> w0 isFaceSturdy (full) of the block there
FN _dc_sturdy
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x4, [sp, #16]
    bl _dc_get
    ldp x9, x4, [sp, #16]
    ldp x29, x30, [sp], #32
    ldr x9, [x9, #DW_DD]
    ldr x9, [x9, #DD_STATES]
    mov w10, #ST_SIZE
    umaddl x9, w0, w10, x9
    ldrb w9, [x9, #ST_STURDY]
    lsr w9, w9, w4
    and w0, w9, #1
    ret

; _dc_attach(DW*, x, y, z, w4 direction) -> w0 1 when that face of the block there holds a multiface block or a
; vine (MultifaceBlock.canAttachTo): sturdy, or its collision shape fills the face
FN _dc_attach
    ENTER
    ldr x28, [x0, #DW_BX]
    eor w19, w4, #1
    bl _dc_get
    mov w1, w19
    bl _bx_attach
    LEAVE

; _dc_occludes(DW*, x, y, z) -> w0 canOcclude of the block there
FN _dc_occludes
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _dc_get
    ldr x9, [sp, #16]
    ldp x29, x30, [sp], #32
    ldr x9, [x9, #DW_DD]
    ldr x9, [x9, #DD_STATES]
    mov w10, #ST_SIZE
    umaddl x9, w0, w10, x9
    ldr w9, [x9, #ST_FLAGS]
    tst w9, #SF_OCCLUDES
    cset w0, ne
    ret

; sv_update(x19 DW*, w0 state, w1 direction, x2 i32[3] its position, x3 i32[3] the neighbour's, w4 its state)
; -> w0 the state after updateShape. Ticks go to the chunks at once.
sv_update:
    ldr x9, [x19, #DW_DD]
    ldr x9, [x9, #DD_QUIET]
    add x10, x9, w0, uxtw #1
    ldrb w10, [x10]
    cmp w10, #QS_KEEPS
    b.eq 9f
    cmp w10, #QS_LOUD
    b.eq 1f
    add x11, x9, w4, uxtw #1
    ldrb w11, [x11, #1]
    add w11, w11, #1
    cmp w10, w11
    b.eq 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    mov w4, w0
    mov w5, #1
    ldr w3, [x2, #8]
    ldp w1, w2, [x2]
    mov x0, x19
    bl _dc_btick
    ldr w0, [sp, #16]
    ldp x29, x30, [sp], #32
9:  ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x28, [sp, #16]
    ldr x28, [x19, #DW_BX]
    mov w5, w1
    mov w1, w0
    ldp w9, w10, [x2]
    ldr w11, [x2, #8]
    PK x0, w9, w10, w11
    ldp w9, w10, [x3]
    ldr w11, [x3, #8]
    PK x3, w9, w10, w11
    mov w2, w5
    bl _bx_shape
    ldr x28, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _dc_shapeface(DW*, x, y, z, w4 direction, w5 UPD_*): the block there and its neighbour in that direction are
; updated against each other (update_shape_at_face)
FN _dc_shapeface
    ENTER 32
    mov x19, x0
    mov w20, w4
    and w21, w5, #~UPD_NEIGHBORS
    stp w1, w2, [sp]
    str w3, [sp, #8]
    ADR x9, sv_step
    add x9, x9, w4, uxtw #2
    ldrsb w10, [x9]
    ldrsb w11, [x9, #1]
    ldrsb w12, [x9, #2]
    add w10, w10, w1
    add w11, w11, w2
    add w12, w12, w3
    stp w10, w11, [sp, #16]
    str w12, [sp, #24]
    bl _dc_get
    mov w22, w0
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    mov x0, x19
    bl _dc_get
    mov w23, w0
    mov w4, w0
    mov w0, w22
    mov w1, w20
    mov x2, sp
    add x3, sp, #16
    bl sv_update
    cmp w0, w22
    b.eq 1f
    mov w22, w0
    mov w4, w0
    mov w5, w21
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    mov x0, x19
    bl _dc_set
1:  mov w0, w23
    eor w1, w20, #1
    add x2, sp, #16
    mov x3, sp
    mov w4, w22
    bl sv_update
    cmp w0, w23
    b.eq 2f
    mov w4, w0
    mov w5, w21
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    mov x0, x19
    bl _dc_set
2:  LEAVE

; _dc_fromshapes(DW*, x, y, z, w4 state) -> w0 the state after an update from each of its six neighbours
; (updateFromNeighbourShapes). Writes no block.
FN _dc_fromshapes
    ENTER 32
    mov x19, x0
    mov w20, w4
    stp w1, w2, [sp]
    str w3, [sp, #8]
    ADR x21, sv_order
1:  ldrb w22, [x21], #1
    cmp w22, #0xff
    b.eq 2f
    ADR x9, sv_step
    add x9, x9, w22, uxtw #2
    ldrsb w10, [x9]
    ldrsb w11, [x9, #1]
    ldrsb w12, [x9, #2]
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    add w1, w1, w10
    add w2, w2, w11
    add w3, w3, w12
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    mov x0, x19
    bl _dc_get
    mov w4, w0
    mov w0, w20
    mov w1, w22
    mov x2, sp
    add x3, sp, #16
    bl sv_update
    mov w20, w0
    b 1b
2:  mov w0, w20
    LEAVE
