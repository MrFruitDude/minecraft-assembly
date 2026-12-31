; Vanilla terrain: the generator of a dimension, its per-thread worker, the noise fill and the aquifer.
; Port of horizon-world/src/worldgen/aquifer.rs, aquifer/noise_based.rs and terrain.rs (fill_noise).
; The aquifer's densities are pure functions of the position (docs/PARITY-worldgen.md, "Caches"), so cells
; are resolved in any order and only when a block asks for them.
.include "macros.inc"
.include "contract.inc"
.include "worldgen.inc"

.set WAY_BELOW, -32512

; AC: aquifer grid cell, index (gx*3 + gz)*WG_NY + gy
.set AC_X, 0            ; i32 the cell's drawn point
.set AC_Y, 4
.set AC_Z, 8
.set AC_STATE, 16       ; i32 fluid state, -1 = not computed yet
.set AC_LEVEL, 20       ; i32 fluid below this y
.set AC_SIZE, 32
; BD: the 12 cells around the blocks of one 16x12x16 band, in vanilla's x, y, z loop order.
; Index (gx*2 + gz)*(WG_NY - 2) + gy - 1
.set BD_X, 0            ; i32[12]
.set BD_Y, 48
.set BD_Z, 96
.set BD_CELL, 144       ; u32[12] byte offset in WT_CELLS
.set BD_SIZE, 192
; LV: preliminary surface levels of quarter columns, direct-mapped, kept from chunk to chunk
.set LV_QX, 0
.set LV_QZ, 4
.set LV_LEVEL, 8
.set LV_USED, 12
.set LV_BITS, 7         ; 128 x 128 columns

.section __TEXT,__const
.p2align 4
Laq_order: .long 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4   ; ties go to the later cell
Laq_consts:
    .double 0.8, 1.1, 1.2000000000000002
; quarter columns a cell looks at (SURFACE_OFFSETS), in blocks
Laq_offsets:
    .byte 0,0, -32,-16, -16,-16, 0,-16, 16,-16, -48,0, -32,0, -16,0, 16,0, -32,16, -16,16, 0,16, 16,16
.section __DATA,__const
.p2align 3
Lwg_names:
    .quad Lwg_o, Lwg_n, Lwg_e, Lwg_do, Lwg_dn, Lwg_de
.section __TEXT,__cstring,cstring_literals
Lwg_o: .asciz "overworld"
Lwg_n: .asciz "nether"
Lwg_e: .asciz "end"
Lwg_do: .asciz "dimension_type/overworld"
Lwg_dn: .asciz "dimension_type/the_nether"
Lwg_de: .asciz "dimension_type/the_end"
.text

; w = w floor-divided by the constant n, |w| < 2^16. Clobbers w16, w17.
.macro FDIV w, n
    mov w16, #\n
    add \w, \w, w16, lsl #12
    udiv \w, \w, w16
    sub \w, \w, #1, lsl #12
.endm

; _wg_new(i64 seed, w1 dimension 0 overworld, 1 nether, 2 end) -> WG*: compiles the noise settings of the
; open data pack. climate.s, surface.s and carver.s add their parts afterwards. Panics on missing data.
FN _wg_new
    ENTER 64
    mov x21, x0
    mov w22, w1
    mov w0, #1
    mov w1, #WG_SIZE
    bl _wa_calloc
    cbz x0, Lwg_oom
    mov x19, x0
    str x21, [x19, #WG_SEED]
    str w22, [x19, #WG_DIM]
    ADR x9, Lwg_names
    ldr x1, [x9, w22, uxtw #3]
    CSTR x0, "noise_settings"
    bl _jd_file
    mov x20, x0
    str x0, [x19, #WG_JN]
    CSTR x1, "legacy_random_source"
    bl _jd_need
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_TRUE
    cset w23, eq
    str w23, [x19, #WG_LEGACY]
    mov x0, x20
    CSTR x1, "noise"
    bl _jd_need
    mov x24, x0
    CSTR x1, "min_y"
    bl _jd_need
    bl _jd_i32
    str w0, [x19, #WG_MINY]
    mov x0, x24
    CSTR x1, "height"
    bl _jd_need
    bl _jd_i32
    str w0, [x19, #WG_HEIGHT]
    mov x0, x20
    CSTR x1, "sea_level"
    bl _jd_need
    bl _jd_i32
    str w0, [x19, #WG_SEA]
    mov w9, #-54
    cmp w0, w9
    csel w9, w0, w9, lt
    str w9, [x19, #WG_LAVAY]
    mov x0, x20
    CSTR x1, "default_fluid"
    bl _jd_need
    mov x1, sp
    mov w2, #64
    bl _jd_id
    bl _st_find
    tbnz w0, #31, Lwg_bad
    str w0, [x19, #WG_FLUID]
.irp n, AIR, LAVA, WATER
    .ifc \n, AIR
    CSTR x0, "minecraft:air"
    .endif
    .ifc \n, LAVA
    CSTR x0, "minecraft:lava"
    .endif
    .ifc \n, WATER
    CSTR x0, "minecraft:water"
    .endif
    bl _st_find
    tbnz w0, #31, Lwg_bad
    str w0, [x19, #WG_\n]
.endr
    ; heights of the dimension type
    ADR x9, Lwg_names
    add x9, x9, #24
    ldr x0, [x9, w22, uxtw #3]
    mov x1, sp
    bl _json_file
    cbz x0, Lwg_bad
    ldr x1, [sp]
    bl _jd_parse
    mov x24, x0
    CSTR x1, "min_y"
    bl _jd_need
    bl _jd_i32
    str w0, [x19, #WG_DMINY]
    mov x0, x24
    CSTR x1, "height"
    bl _jd_need
    bl _jd_i32
    str w0, [x19, #WG_DHEIGHT]
    mov x0, x24
    bl _free
    ; the aquifer's rows: one below the lowest block's, one above the highest block's
    ldp w9, w10, [x19, #WG_MINY]
    add w10, w10, w9
    add w9, w9, #1
    FDIV w9, 12
    FDIV w10, 12
    sub w9, w9, #1
    str w9, [x19, #WG_GMINY]
    sub w10, w10, w9
    add w10, w10, #2
    str w10, [x19, #WG_NY]
    ; densities
    mov x0, x21
    mov w1, w23
    bl _dg_new
    str x0, [x19, #WG_DG]
    mov x1, x20
    add x2, x19, #WG_NODES
    bl _dg_router
    mov x0, x20
    CSTR x1, "aquifers"
    bl _jd_get
    cmp x0, #0
    cset w9, ne
    str w9, [x19, #WG_HASAQ]
    ; random sources
    mov x0, sp
    mov x1, x21
    mov w2, w23
    bl _gr_seed
    mov x0, sp
    add x1, x19, #WG_ROOT
    bl _gr_fork
    mov x0, sp
    add x1, x19, #WG_ROOT
    CSTR x2, "minecraft:aquifer"
    bl _pr_hash
    mov x0, sp
    add x1, x19, #WG_AQ
    bl _gr_fork
    mov x0, x19
    LEAVE
Lwg_oom:
    CSTR x0, "worldgen: out of memory"
    b _rt_panic
Lwg_bad:
    CSTR x0, "worldgen: the data pack lacks a block or file of the dimension"
    b _rt_panic

; _wt_new(WG*) -> WT*: one thread's worker. Call it after all init functions of the generator.
FN _wt_new
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x20, x0
    mov w0, #1
    mov w1, #WT_SIZE
    bl _wa_calloc
    cbz x0, Lwg_oom
    mov x19, x0
    str x20, [x19, #WT_WG]
.irp o, WT_SC, WT_SCB, WT_SCC
    ldr x0, [x20, #WG_DG]
    bl _dn_new
    str x0, [x19, #\o]
.endr
    ldr w0, [x20, #WG_HEIGHT]
    lsl w0, w0, #10
    add w0, w0, #16
    bl _wa_malloc
    cbz x0, Lwg_oom
    str x0, [x19, #WT_DENS]
    ldr w0, [x20, #WG_NY]
    mov w9, #9*AC_SIZE
    mul w0, w0, w9
    bl _wa_malloc
    cbz x0, Lwg_oom
    str x0, [x19, #WT_CELLS]
    ldr w0, [x20, #WG_NY]
    mov w9, #4*BD_SIZE
    mul w0, w0, w9
    bl _wa_malloc
    cbz x0, Lwg_oom
    str x0, [x19, #WT_BANDS]
    mov w0, #1 << (2*LV_BITS)
    mov w1, #16
    bl _wa_calloc
    cbz x0, Lwg_oom
    str x0, [x19, #WT_LEV]
    mov x0, x19
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _wt_begin(WT*, w1 cx, w2 cz): samples the chunk's final density and prepares its aquifer
FN _wt_begin
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ldr x20, [x0, #WT_WG]
    stp w1, w2, [x0, #WT_CX]
    str xzr, [x0, #WT_BAND]
    mov w9, #1
    str w9, [x0, #WT_READY]
    lsl w1, w1, #4
    lsl w2, w2, #4
    ldp w9, w10, [x20, #WG_MINY]
    mov w11, #16
    stp w11, w10, [sp, #32 + VOL_SX]
    stp w11, w1, [sp, #32 + VOL_SZ]
    stp w9, w2, [sp, #32 + VOL_MY]
    mov w11, #1
    stp w11, w11, [sp, #32 + VOL_DX]
    str w11, [sp, #32 + VOL_DZ]
    ldr x0, [x0, #WT_SC]
    bl _dn_reset
    ldr x0, [x19, #WT_SC]
    ldr w1, [x20, #WG_NODES + 4*RF_FINAL]
    add x2, sp, #32
    ldr x3, [x19, #WT_DENS]
    bl _den_volume
    ldr w9, [x20, #WG_HASAQ]
    cbz w9, 1f
    mov x0, x19
    bl aq_begin
1:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #80
    ret

; _wt_column(WT*, w1 block x, w2 block z): prepares the aquifer for one column, as NoiseBasedAquifer::sharing does
; for a volume of one column. Then _aq_at answers for it. No densities. Use a WT of its own: the terrain's needs
; _wt_begin afterwards.
FN _wt_column
    ENTER
    mov x19, x0
    ldr x20, [x0, #WT_WG]
    mov w21, w1
    mov w22, w2
    asr w1, w1, #4
    asr w2, w2, #4
    ldp w9, w10, [x0, #WT_CX]
    ldr w11, [x0, #WT_READY]
    cmp w9, w1
    ccmp w10, w2, #0, eq
    ccmp w11, #0, #4, eq
    b.ne 1f
    stp w1, w2, [x0, #WT_CX]
    str xzr, [x0, #WT_BAND]
    mov w9, #1
    str w9, [x0, #WT_READY]
    ldr x0, [x0, #WT_SC]
    bl _dn_reset
    ldr w9, [x20, #WG_HASAQ]
    cbz w9, 9f
    mov x0, x19
    bl aq_begin
1:  ldr w9, [x20, #WG_HASAQ]
    cbz w9, 9f
    ; the highest surface level of the 7 x 7 quarter columns its own cells lie in
    sub w23, w21, #5
    sub w24, w22, #5
    asr w23, w23, #4
    asr w24, w24, #4
    lsl w23, w23, #2
    lsl w24, w24, #2
    ldr x25, [x19, #WT_LEV]
    mov w26, #0x80000000
    mov w21, #0
2:  mov w22, #0
3:  add w0, w23, w21
    add w1, w24, w22
    bl aq_slot
    ldr w10, [x9, #LV_LEVEL]
    cmp w10, w26
    csel w26, w10, w26, gt
    add w22, w22, #1
    cmp w22, #7
    b.ne 3b
    add w21, w21, #1
    cmp w21, #7
    b.ne 2b
    add w26, w26, #8 + 12
    FDIV w26, 12
    add w26, w26, #1
    mov w9, #12
    mul w26, w26, w9
    add w26, w26, #11 - 1
    str w26, [x19, #WT_SKIP]
9:  LEAVE

; aq_begin(WT*): NoiseBasedAquifer::new for the worker's chunk
aq_begin:
    ENTER 64
    mov x19, x0
    ldr x20, [x0, #WT_WG]
    ldr x21, [x19, #WT_CELLS]
    ldr w27, [x20, #WG_NY]
    ; draw every cell's point
    mov w22, #0                     ; gx*3 + gz
1:  mov w23, #0                     ; gy
    mov w9, #3
    udiv w10, w22, w9
    msub w11, w10, w9, w22
    ldp w12, w13, [x19, #WT_CX]
    add w24, w12, w10
    sub w24, w24, #1                ; cell x
    add w25, w13, w11
    sub w25, w25, #1                ; cell z
2:  ldr w26, [x20, #WG_GMINY]
    add w26, w26, w23               ; cell y
    mov x0, sp
    add x1, x20, #WG_AQ
    mov w2, w24
    mov w3, w26
    mov w4, w25
    bl _pr_at
    mov x0, sp
    mov w1, #10
    bl _gr_bound
    add w9, w0, w24, lsl #4
    str w9, [x21, #AC_X]
    mov x0, sp
    mov w1, #9
    bl _gr_bound
    mov w9, #12
    madd w9, w26, w9, w0
    str w9, [x21, #AC_Y]
    mov x0, sp
    mov w1, #10
    bl _gr_bound
    add w9, w0, w25, lsl #4
    str w9, [x21, #AC_Z]
    mov w9, #-1
    str w9, [x21, #AC_STATE]
    add x21, x21, #AC_SIZE
    add w23, w23, #1
    cmp w23, w27
    b.ne 2b
    add w22, w22, #1
    cmp w22, #9
    b.ne 1b
    ; the cells of every band
    ldr x21, [x19, #WT_CELLS]
    ldr x22, [x19, #WT_BANDS]
    mov w23, #0                     ; gx*2 + gz
3:  mov w24, #1                     ; gy
4:  mov w9, #0                      ; slot
    lsr w10, w23, #1
    and w11, w23, #1
    add w10, w10, w10, lsl #1
    add w10, w10, w11               ; first column of cells
5:  mov w11, #6                     ; dx = slot / 6, dy = slot % 6 / 2 - 1, dz = slot & 1
    udiv w12, w9, w11
    msub w13, w12, w11, w9
    add w12, w12, w12, lsl #1
    add w12, w12, w10
    and w14, w9, #1
    add w12, w12, w14               ; column
    lsr w13, w13, #1
    add w13, w13, w24
    sub w13, w13, #1                ; row
    madd w12, w12, w27, w13
    lsl w12, w12, #5
    add x13, x21, x12
    ldp w14, w15, [x13, #AC_X]
    ldr w16, [x13, #AC_Z]
    add x13, x22, w9, uxtw #2
    str w14, [x13, #BD_X]
    str w15, [x13, #BD_Y]
    str w16, [x13, #BD_Z]
    str w12, [x13, #BD_CELL]
    add w9, w9, #1
    cmp w9, #12
    b.ne 5b
    add x22, x22, #BD_SIZE
    add w24, w24, #1
    sub w9, w27, #1
    cmp w24, w9
    b.ne 4b
    add w23, w23, #1
    cmp w23, #4
    b.ne 3b
    ; the highest surface level of the 11 x 11 quarter columns the cells lie in
    ldp w23, w24, [x19, #WT_CX]
    lsl w23, w23, #2
    lsl w24, w24, #2
    sub w23, w23, #4
    sub w24, w24, #4
    ldr x25, [x19, #WT_LEV]
    mov w21, #0
    mov w22, #0
6:  add w0, w23, w21
    add w1, w24, w22
    bl aq_slot
    b.ne 7f
    add w22, w22, #1
    cmp w22, #11
    b.ne 6b
    mov w22, #0
    add w21, w21, #1
    cmp w21, #11
    b.ne 6b
    b 9f
7:  ; some are missing: sample them all
    mov w9, #11
    mov w10, #1
    stp w9, w10, [sp, #VOL_SX]
    lsl w11, w23, #2
    lsl w12, w24, #2
    stp w9, w11, [sp, #VOL_SZ]
    stp wzr, w12, [sp, #VOL_MY]
    mov w9, #4
    stp w9, w10, [sp, #VOL_DX]
    str w9, [sp, #VOL_DZ]
    ldr x0, [x19, #WT_SC]
    bl _dn_mark
    mov x26, x0
    ldr x0, [x19, #WT_SC]
    mov x1, #4*124
    bl _dn_alloc
    mov x28, x0
    mov x3, x0
    ldr x0, [x19, #WT_SC]
    ldr w1, [x20, #WG_NODES + 4*RF_LEVEL]
    mov x2, sp
    bl _den_volume
    mov w21, #0
    mov w22, #0
8:  add w0, w23, w21
    add w1, w24, w22
    bl aq_slot
    ldr s0, [x28], #4
    fcvtms w10, s0
    mov w11, #1
    stp w0, w1, [x9, #LV_QX]
    stp w10, w11, [x9, #LV_LEVEL]
    add w22, w22, #1
    cmp w22, #11
    b.ne 8b
    mov w22, #0
    add w21, w21, #1
    cmp w21, #11
    b.ne 8b
    ldr x0, [x19, #WT_SC]
    mov x1, x26
    bl _dn_release
9:  mov w26, #0x80000000
    mov w21, #0
    mov w22, #0
10: add w0, w23, w21
    add w1, w24, w22
    bl aq_slot
    ldr w10, [x9, #LV_LEVEL]
    cmp w10, w26
    csel w26, w10, w26, gt
    add w22, w22, #1
    cmp w22, #11
    b.ne 10b
    mov w22, #0
    add w21, w21, #1
    cmp w21, #11
    b.ne 10b
    add w26, w26, #8 + 12
    FDIV w26, 12
    add w26, w26, #1
    mov w9, #12
    mul w26, w26, w9
    add w26, w26, #11 - 1
    str w26, [x19, #WT_SKIP]
    LEAVE

; aq_slot(w0 qx, w1 qz, x25 = table) -> x9 slot; eq when it holds the column. Clobbers w10-w12.
aq_slot:
    and w9, w0, #(1 << LV_BITS) - 1
    bfi w9, w1, #LV_BITS, #LV_BITS
    add x9, x25, x9, lsl #4
    ldp w10, w11, [x9, #LV_QX]
    ldr w12, [x9, #LV_USED]
    cmp w10, w0
    ccmp w11, w1, #0, eq
    ccmp w12, #1, #0, eq
    ret

; aq_level(w0 block x, w1 block z, x19 = WT, x20 = WG) -> w0 surface_level of its quarter column
aq_level:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x25, [sp, #16]
    asr w0, w0, #2
    asr w1, w1, #2
    ldr x25, [x19, #WT_LEV]
    bl aq_slot
    b.ne 1f
    ldr w0, [x9, #LV_LEVEL]
    ldr x25, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
1:  mov x25, x9
    mov w9, #1
    stp w0, w1, [x25, #LV_QX]
    str w9, [x25, #LV_USED]
    lsl w2, w0, #2
    mov w3, #0
    lsl w4, w1, #2
    ldr x0, [x19, #WT_SC]
    ldr w1, [x20, #WG_NODES + 4*RF_LEVEL]
    bl _den_value
    fcvtms w0, s0
    str w0, [x25, #LV_LEVEL]
    ldr x25, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; level, state = the global fluid at y (GlobalFluidPicker), x20 = WG
.macro PICK level, state, y
    ldr w16, [x20, #WG_LAVAY]
    ldp w17, \state, [x20, #WG_SEA]
    cmp \y, w16
    mov \level, #-54
    csel \level, \level, w17, lt
    ldr w17, [x20, #WG_LAVA]
    csel \state, w17, \state, lt
.endm

; aq_fluid(AC*, x19 = WT, x20 = WG): computes the fluid of a cell (compute_fluid, compute_surface_level)
aq_fluid:
    ENTER
    mov x21, x0
    ldp w22, w23, [x21, #AC_X]      ; x, y
    ldr w24, [x21, #AC_Z]
    MOV32 w25, 0x7fffffff           ; lowest surface
    mov w26, #0                     ; fluid above the cell's own column
    mov w27, #0
1:  ADR x9, Laq_offsets
    add x9, x9, w27, uxtw #1
    ldrsb w0, [x9]
    ldrsb w1, [x9, #1]
    add w0, w0, w22
    add w1, w1, w24
    bl aq_level
    cmp w0, w25
    csel w25, w0, w25, lt
    add w9, w0, #8                  ; adjusted
    cbnz w27, 2f
    sub w10, w23, #12
    cmp w10, w9
    b.gt Laqf_global
2:  add w10, w23, #12
    cmp w10, w9
    cset w12, gt                    ; above
    cmp w27, #0
    ccmp w12, #0, #0, ne
    b.eq 3f                         ; neither above nor the center: skip
    PICK w13, w14, w9
    ldr w15, [x20, #WG_AIR]
    cmp w9, w13
    ccmp w14, w15, #4, lt
    b.eq 3f                         ; air
    cmp w27, #0
    csinc w26, w26, wzr, ne
    cbz w12, 3f
    stp w14, w13, [x21, #AC_STATE]
    b 9f
3:  add w27, w27, #1
    cmp w27, #13
    b.ne 1b
    ; exclusion
    ldr x0, [x19, #WT_SC]
    ldr w1, [x20, #WG_NODES + 4*RF_EXCLUSION]
    mov w2, w22
    mov w3, w23
    mov w4, w24
    bl _den_value
    fcmp s0, #0.0
    b.gt Laqf_dry
    ; the closer to the surface below a fluid, the more floods
    fmov d9, #1.0
    movi d8, #0
    cbz w26, 4f
    add w9, w25, #8
    sub w9, w9, w23
    scvtf d0, w9
    movi d1, #0
    fsub d0, d0, d1
    mov w9, #64
    scvtf d1, w9
    fdiv d0, d0, d1                 ; alpha
    fcmp d0, #0.0
    fmov d8, d9
    b.mi 4f
    movi d8, #0
    fcmp d0, d9
    b.gt 4f
    fneg d1, d9
    fmul d1, d0, d1
    fadd d8, d9, d1
4:  ldr x0, [x19, #WT_SC]
    ldr w1, [x20, #WG_NODES + 4*RF_FLOODEDNESS]
    mov w2, w22
    mov w3, w23
    mov w4, w24
    bl _den_value
    fcvt d0, s0
    fneg d2, d9
    fmaxnm d0, d0, d2
    fminnm d0, d0, d9
    fsub d1, d8, d9
    fdiv d1, d1, d2                 ; alpha
    ADR x9, Laqf_c
    ldp d3, d4, [x9]
    fmul d4, d1, d4
    fadd d3, d3, d4                 ; flooded above this
    ldp d5, d6, [x9, #16]
    fmul d6, d1, d6
    fadd d5, d5, d6                 ; wet above this
    fsub d3, d0, d3
    fsub d5, d0, d5
    fcmp d3, #0.0
    b.gt 6f
    fcmp d5, #0.0
    b.le Laqf_dry
    b.vs Laqf_dry
    ; a level of its own
    ldr x0, [x19, #WT_SC]
    ldr w1, [x20, #WG_NODES + 4*RF_SPREAD]
    asr w2, w22, #4
    mov w3, w23
    FDIV w3, 40
    mov w28, w3
    asr w4, w24, #4
    bl _den_value
    fmov s1, #10.0
    fmul s0, s0, s1
    fcvt d0, s0
    fmov d1, #3.0
    fdiv d0, d0, d1
    fcvtms w9, d0
    add w9, w9, w9, lsl #1
    mov w10, #40
    madd w9, w28, w10, w9
    add w9, w9, #20
    cmp w9, w25
    csel w25, w9, w25, lt           ; level
    b 7f
6:  PICK w25, w14, w23
7:  PICK w13, w26, w23
    ; deep fluids may be lava
    cmn w25, #10
    b.gt 8f
    ldr w9, [x20, #WG_LAVA]
    cmp w9, w26
    b.eq 8f
    ldr x0, [x19, #WT_SC]
    ldr w1, [x20, #WG_NODES + 4*RF_LAVA]
    asr w2, w22, #6
    mov w3, w23
    FDIV w3, 40
    asr w4, w24, #6
    bl _den_value
    fcvt d0, s0
    fabs d0, d0
    ADR x9, Laqf_c
    ldr d1, [x9, #32]
    fcmp d0, d1
    ldr w9, [x20, #WG_LAVA]
    csel w26, w9, w26, gt
8:  stp w26, w25, [x21, #AC_STATE]
9:  LEAVE
Laqf_dry:
    MOV32 w25, WAY_BELOW
    PICK w13, w26, w23
    b 8b
Laqf_global:
    PICK w25, w26, w23
    b 8b
.section __TEXT,__const
.p2align 3
Laqf_c:
    .double -0.3
    .quad 0x3ff199999999999a        ; 0.8 - -0.3
    .double -0.8
    .quad 0x3ff3333333333334        ; 0.4 - -0.8
    .double 0.3
.text

; fluid of cell c at y: w = y < level ? state : air
.macro ACAT w, c, y
    ldp \w, w16, [\c, #AC_STATE]
    ldr w17, [x20, #WG_AIR]
    cmp \y, w16
    csel \w, \w, w17, lt
.endm

; aq_pressure(AC *a, AC *b) -> d0. Of _aq_at's registers: x19, x20, position w21-w23, d10 = barrier or NaN.
aq_pressure:
    ACAT w2, x0, w22
    ACAT w3, x1, w22
    ldr w4, [x20, #WG_LAVA]
    ldr w5, [x20, #WG_WATER]
    cmp w2, w4
    ccmp w3, w5, #0, eq
    b.eq 1f
    cmp w2, w5
    ccmp w3, w4, #0, eq
    b.ne 2f
1:  fmov d0, #2.0
    ret
2:  ldr w2, [x0, #AC_LEVEL]
    ldr w3, [x1, #AC_LEVEL]
    subs w4, w2, w3
    b.ne 3f
    movi d0, #0
    ret
3:  cneg w4, w4, mi                 ; gap
    add w5, w2, w3
    scvtf d1, w5
    fmov d2, #0.5
    fmul d1, d2, d1                 ; middle
    scvtf d0, w22
    fadd d0, d0, d2
    fsub d0, d0, d1                 ; above the middle
    scvtf d1, w4
    fmov d2, #2.0
    fdiv d1, d1, d2
    fabs d3, d0
    fsub d1, d1, d3                 ; edge
    fcmp d0, #0.0
    b.gt 4f
    fmov d3, #3.0
    fadd d1, d3, d1
    fmov d4, #10.0
    b 5f
4:  movi d3, #0
    fadd d1, d3, d1
    fmov d3, #1.5
    fmov d4, #2.5
5:  fcmp d1, #0.0
    fcsel d3, d3, d4, gt
    fdiv d1, d1, d3                 ; q
    movi d0, #0
    fneg d3, d2
    fcmp d1, d3
    b.mi 7f
    fcmp d1, d2
    b.gt 7f
    fcmp d10, d10
    b.vc 6f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str d1, [sp, #16]
    ldr x0, [x19, #WT_SC]
    ldr w1, [x20, #WG_NODES + 4*RF_BARRIER]
    mov w2, w21
    mov w3, w22
    mov w4, w23
    bl _den_value
    fcvt d10, s0
    ldr d1, [sp, #16]
    ldp x29, x30, [sp], #32
    fmov d2, #2.0
6:  fmov d0, d10
7:  fadd d0, d0, d1
    fmul d0, d2, d0
    ret

; _aq_at(WT*, w1 x, w2 y, w3 z, d0 density) -> w0 state (air included) or -1 = rock; w1 = 1 when the fluid
; there needs an update. A block of the worker's chunk, after _wt_begin. compute_substance.
FN _aq_at
    fcmp d0, #0.0
    b.le 1f
    b.vs 1f
    mov w0, #-1
    mov w1, #0
    ret
1:  ldr x4, [x0, #WT_WG]
    ldr w5, [x4, #WG_LAVAY]
    cmp w2, w5
    b.lt 3f
    ldr w5, [x4, #WG_HASAQ]
    cbz w5, 2f
    ldr w5, [x0, #WT_SKIP]
    cmp w2, w5
    b.le Laq_near
2:  ldp w5, w6, [x4, #WG_SEA]
    ldr w7, [x4, #WG_AIR]
    cmp w2, w5
    csel w0, w6, w7, lt
    mov w1, #0
    ret
3:  ldr w0, [x4, #WG_LAVA]
    mov w1, #0
    ret
; next smallest key of v20-v22 to w, which it leaves
.macro NEAREST w
    umin v23.4s, v20.4s, v21.4s
    umin v23.4s, v23.4s, v22.4s
    uminv s23, v23.4s
    fmov \w, s23
    dup v24.4s, v23.s[0]
    cmeq v25.4s, v20.4s, v24.4s
    cmeq v26.4s, v21.4s, v24.4s
    cmeq v27.4s, v22.4s, v24.4s
    orr v20.16b, v20.16b, v25.16b
    orr v21.16b, v21.16b, v26.16b
    orr v22.16b, v22.16b, v27.16b
.endm
; c = the cell of key k, its fluid computed
.macro CELL c, k
    mvn w9, \k
    and x9, x9, #15
    add x9, x28, x9, lsl #2
    ldr w9, [x9, #BD_CELL]
    ldr x10, [x19, #WT_CELLS]
    add \c, x10, x9
    ldr w9, [\c, #AC_STATE]
    tbz w9, #31, 91f
    mov x0, \c
    bl aq_fluid
91:
.endm
Laq_near:
    ENTER 16
    mov x19, x0
    mov x20, x4
    mov w21, w1
    mov w22, w2
    mov w23, w3
    fmov d8, d0
    ; the band and its distances to the column
    ldp w9, w10, [x19, #WT_CX]
    sub w11, w21, #5
    sub w12, w23, #5
    asr w11, w11, #4
    asr w12, w12, #4
    sub w11, w11, w9
    sub w12, w12, w10
    add w11, w11, #1
    add w12, w12, #1
    add w11, w12, w11, lsl #1
    ldp w9, w10, [x20, #WG_NY]
    sub w9, w9, #2
    add w12, w22, #1
    FDIV w12, 12
    sub w12, w12, w10
    sub w12, w12, #1
    madd w11, w11, w9, w12
    mov w9, #BD_SIZE
    ldr x28, [x19, #WT_BANDS]
    umaddl x28, w11, w9, x28
    ldr x9, [x19, #WT_BAND]
    ldp w10, w11, [x19, #WT_BX]
    cmp x9, x28
    ccmp w10, w21, #0, eq
    ccmp w11, w23, #0, eq
    add x12, x19, #WT_H
    b.eq 1f
    str x28, [x19, #WT_BAND]
    stp w21, w23, [x19, #WT_BX]
    dup v0.4s, w21
    dup v1.4s, w23
    ld1 {v2.4s-v4.4s}, [x28]
    add x9, x28, #BD_Z
    ld1 {v5.4s-v7.4s}, [x9]
    sub v2.4s, v2.4s, v0.4s
    sub v3.4s, v3.4s, v0.4s
    sub v4.4s, v4.4s, v0.4s
    sub v5.4s, v5.4s, v1.4s
    sub v6.4s, v6.4s, v1.4s
    sub v7.4s, v7.4s, v1.4s
    mul v16.4s, v2.4s, v2.4s
    mul v17.4s, v3.4s, v3.4s
    mul v18.4s, v4.4s, v4.4s
    mla v16.4s, v5.4s, v5.4s
    mla v17.4s, v6.4s, v6.4s
    mla v18.4s, v7.4s, v7.4s
    st1 {v16.4s-v18.4s}, [x12]
    b 2f
1:  ld1 {v16.4s-v18.4s}, [x12]
2:  ; keys: distance * 16 + order
    dup v0.4s, w22
    add x9, x28, #BD_Y
    ld1 {v2.4s-v4.4s}, [x9]
    ADR x9, Laq_order
    ld1 {v5.4s-v7.4s}, [x9]
    sub v2.4s, v2.4s, v0.4s
    sub v3.4s, v3.4s, v0.4s
    sub v4.4s, v4.4s, v0.4s
    mla v16.4s, v2.4s, v2.4s
    mla v17.4s, v3.4s, v3.4s
    mla v18.4s, v4.4s, v4.4s
    shl v20.4s, v16.4s, #4
    shl v21.4s, v17.4s, #4
    shl v22.4s, v18.4s, #4
    orr v20.16b, v20.16b, v5.16b
    orr v21.16b, v21.16b, v6.16b
    orr v22.16b, v22.16b, v7.16b
    NEAREST w26
    NEAREST w27
    lsr w9, w26, #4
    lsr w10, w27, #4
    sub w25, w10, w9                ; gap
    cmp w25, #25
    b.lt 3f
    CELL x24, w26
    cmp w25, #44
    cset w25, le
    cbz w25, 9f
    CELL x26, w27
    ldr x9, [x24, #AC_STATE]
    ldr x10, [x26, #AC_STATE]
    cmp x9, x10
    cset w25, ne
9:  ACAT w0, x24, w22
    mov w1, w25
    LEAVE
3:  NEAREST w9
    NEAREST w10
    stp w9, w10, [sp]
    CELL x24, w26
    ; water right above lava keeps flowing
    ACAT w9, x24, w22
    ldr w10, [x20, #WG_WATER]
    cmp w9, w10
    b.ne 4f
    sub w9, w22, #1
    PICK w11, w12, w9
    ldr w10, [x20, #WG_LAVA]
    cmp w9, w11
    ccmp w12, w10, #0, lt
    mov w25, #1
    b.eq 9b
4:  MOV64 x9, 0x7ff8000000000000
    fmov d10, x9
    CELL x25, w27
; d = 1 - (distance of key a - distance of key b) / 25; lt when the gap is below 25
.macro SIMILAR d, a, b
    lsr w9, \a, #4
    lsr w10, \b, #4
    sub w9, w9, w10
    scvtf \d, w9
    fmov d1, #25.0
    fdiv \d, \d, d1
    fmov d1, #1.0
    fsub \d, d1, \d
    cmp w9, #25
.endm
    SIMILAR d9, w27, w26
    ldr x9, [x24, #AC_STATE]
    ldr x10, [x25, #AC_STATE]
    cmp x9, x10
    b.eq 5f
    mov x0, x24
    mov x1, x25
    bl aq_pressure
    fmul d0, d9, d0
    fadd d0, d8, d0
    fcmp d0, #0.0
    b.gt Laq_rock
5:  ldr w9, [sp]
    CELL x28, w9
    ldr x9, [x24, #AC_STATE]
    ldr x10, [x28, #AC_STATE]
    cmp x9, x10
    b.eq 6f
    ldr w11, [sp]
    SIMILAR d2, w11, w26
    b.ge 6f
    fmul d11, d9, d2
    mov x0, x24
    mov x1, x28
    bl aq_pressure
    fmul d0, d11, d0
    fadd d0, d8, d0
    fcmp d0, #0.0
    b.gt Laq_rock
6:  ldr x9, [x25, #AC_STATE]
    ldr x10, [x28, #AC_STATE]
    cmp x9, x10
    b.eq 7f
    ldr w11, [sp]
    SIMILAR d2, w11, w27
    b.ge 7f
    fmul d11, d9, d2
    mov x0, x25
    mov x1, x28
    bl aq_pressure
    fmul d0, d11, d0
    fadd d0, d8, d0
    fcmp d0, #0.0
    b.gt Laq_rock
7:  ; the update flag
    ldr x9, [x24, #AC_STATE]
    ldr x10, [x25, #AC_STATE]
    ldr x11, [x28, #AC_STATE]
    lsr w12, w26, #4
    lsr w13, w27, #4
    ldp w14, w15, [sp]
    lsr w14, w14, #4
    lsr w15, w15, #4
    cmp x9, x10
    mov w25, #1
    b.ne 9b
    sub w13, w14, w13
    cmp w13, #44
    ccmp x10, x11, #4, le
    b.ne 9b
    sub w14, w14, w12
    cmp w14, #44
    b.gt 8f
    cmp x9, x11
    b.ne 9b
    sub w15, w15, w12
    cmp w15, #44
    b.gt 8f
    ldr w9, [sp, #4]
    ldr x28, [x19, #WT_BAND]
    CELL x26, w9
    ldr x9, [x24, #AC_STATE]
    ldr x10, [x26, #AC_STATE]
    cmp x9, x10
    b.ne 9b
8:  mov w25, #0
    b 9b
Laq_rock:
    mov w0, #-1
    mov w1, #0
    LEAVE

; _vt_fill(WT*, u16 *out, w2 rock state): the noise stage of the worker's chunk alone (fill_noise), after
; _wt_begin. out[(y - min y)*256 + z*16 + x], the height of the noise settings.
FN _vt_fill
    ENTER 16
    mov x19, x0
    mov x20, x1
    str w2, [sp]
    ldr x21, [x0, #WT_WG]
    ldr w22, [x21, #WG_HEIGHT]
    ldr x23, [x0, #WT_DENS]
    mov w24, #0                     ; x*16 + z
1:  mov w25, w22
    ubfx w9, w24, #4, #4
    and w10, w24, #15
    add w9, w9, w10, lsl #4
    add x26, x20, w9, uxtw #1       ; the column's bottom block
2:  sub w25, w25, #1
    ldr s0, [x23, w25, uxtw #2]
    ldr w0, [sp]
    fcmp s0, #0.0
    b.gt 3f
    fcvt d0, s0
    mov x0, x19
    ldp w1, w3, [x19, #WT_CX]
    lsr w9, w24, #4
    add w1, w9, w1, lsl #4
    and w9, w24, #15
    add w3, w9, w3, lsl #4
    ldr w2, [x21, #WG_MINY]
    add w2, w2, w25
    bl _aq_at
    ldr w9, [sp]
    cmp w0, #0
    csel w0, w9, w0, lt
3:  lsl w9, w25, #9
    strh w0, [x26, x9]
    cbnz w25, 2b
    add x23, x23, w22, uxtw #2
    add w24, w24, #1
    cmp w24, #256
    b.ne 1b
    LEAVE
