; Distant terrain, the part without a picture (docs/LOD.md): samples a tile of 16 x 16 columns straight from the
; generator's functions, without a chunk, and makes quads of it. A column is its highest rock, the block the surface rules
; put there, its biome and the water of the sea on it. No caves below it, aquifers, carvers, features or structures.
; After reference/horizon/crates/horizon-client/src/vanillagen/lod.rs (lod_grid).
;
; What makes it cheap: the generator interpolates its terrain between corners 4 x 8 x 4 blocks apart. All columns here lie on
; multiples of 4 and the rows on multiples of 8, so only corners are computed (_dg_corners), and the height between two rows
; comes from the same straight line the generator draws. Only levels 0 and 1 have columns between the corners.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "worldgen.inc"
.include "lod.inc"

; the private part of LG
.set FLAT, 1040         ; bytes of a plane of up to 256 floats
.set ROWS, 52           ; room for the rows of a lattice column, 49 in the overworld
.set LG_FIELDS, 128     ; f32[5][260] climate, index lattice x*n + z
.set LG_DEPTH, LG_FIELDS + 5*FLAT       ; f32[260] RF_DEPTH at DEPTH_Y
.set LG_PRELIM, LG_DEPTH + FLAT         ; f32[260] RF_SURFACE
.set LG_SNOISE, LG_PRELIM + FLAT        ; f32[260] surface noise, index cell x*16 + z
.set LG_BANDS, LG_SNOISE + FLAT         ; u8[256][2] first and last row sampled of a lattice column
.set LG_KEYS, LG_BANDS + 512            ; u64[81][16]
.set LG_DENS, LG_KEYS + 81*128          ; f32[256][ROWS]
.set LG_TMP, LG_DENS + 256*ROWS*4       ; f32[256*ROWS + 4]
.set LG_SIZE, LG_TMP + 256*ROWS*4 + 16
.set NKEYS, 16                          ; CL_KEYS
.set DEPTH_Y, 64
; rows a group starts with, around the preliminary surface of its columns, which is without the peaks' jags
.set BELOW, 8
.set ABOVE, 32
.set MORE, 4            ; rows added while a column has rock in the last one, or none at all

; r = x19 + off
.macro LGA r, off
    mov \r, #(\off) & 0xffff
.if (\off) >> 16
    movk \r, #(\off) >> 16, lsl #16
.endif
    add \r, x19, \r
.endm

.section __TEXT,__const
.p2align 3
fields: .long RF_TEMPERATURE, RF_VEGETATION, RF_CONTINENTS, RF_EROSION, RF_RIDGES
.text

; _lg_new(WG*) -> LG*: a sampler for one thread. Its memory and its WT's come from the zone of _wa_as. Overworld only: the
; other dimensions have a roof or no sea level.
FN _lg_new
    ENTER 16
    mov x20, x0
    mov w0, #1
    MOV32 w1, LG_SIZE
    bl _wa_calloc
    cbz x0, 9f
    mov x19, x0
    str x20, [x19, #LG_WG]
    mov x0, x20
    bl _wt_new
    str x0, [x19, #LG_WT]
    ldr x0, [x20, #WG_DG]
    ldr w1, [x20, #WG_NODES + 4*RF_FINAL]
    bl _dg_corners
    str w0, [x19, #LG_NODE]
    mov w0, #SEC_BIOMES
    mov x1, sp
    bl _pack_sec
    str x0, [x19, #LG_BIOMES]
    mov w9, #4
    str w9, [x19, #LG_GROUP]
    mov x0, x19
    LEAVE
9:  CSTR x0, "lodgen: out of memory"
    bl _rt_panic

; lg_cross(s0 density of row w0, above 0; s1 of the row over it, not above 0) -> w0 y of the highest rock. x21 = WG
lg_cross:
    fsub s2, s0, s1
    fdiv s2, s0, s2
    fmov s3, #8.0
    fmul s2, s2, s3
    fcvtps w9, s2
    subs w9, w9, #1
    csel w9, w9, wzr, gt
    mov w10, #7
    cmp w9, w10
    csel w9, w9, w10, lt
    add w0, w9, w0, lsl #3
    ldr w9, [x21, #WG_MINY]
    add w0, w0, w9
    ret

.set LF_VOL, 0
.set LF_SP, 48
.set LF_STEP, 96        ; i32 blocks between lattice columns
.set LF_OX, 100         ; i32 the first one
.set LF_OZ, 104
.set LF_W, 108          ; i32 blocks of a cell
.set LF_SUB, 112        ; i32 log2 of the cells between two lattice columns, 0 when each has its own
.set LF_CX, 116         ; i32 cell
.set LF_CZ, 120
.set LF_TOP, 124        ; i32
.set LF_OUT, 128        ; LC*
.set LF_T, 136          ; u64
.set LF_SIZE, 144

; adds the time since the last STAGE to LG_NS[i]
.macro STAGE i
    ldr w9, [x19, #LG_TIMED]
    cbz w9, 77f
    bl _rt_time_ns
    ldr x9, [sp, #LF_T]
    str x0, [sp, #LF_T]
    sub x0, x0, x9
    ldr x9, [x19, #LG_NS + 8*\i]
    add x9, x9, x0
    str x9, [x19, #LG_NS + 8*\i]
77:
.endm

; _lg_tile(LG*, w1 x, w2 z, w3 level, LC *out): the tile whose first block is x, z, multiples of 16 << level. Cells wider than
; 4 blocks are sampled in their middle, others at their first corner. Leaves the colours alone.
FN _lg_tile
    ENTER LF_SIZE
    mov x19, x0
    ldp x20, x21, [x19, #LG_WT]
    str x4, [sp, #LF_OUT]
    mov w9, #1
    lsl w9, w9, w3                  ; width
    lsr w10, w9, #1
    cmp w9, #8
    csel w10, w10, wzr, hs          ; middle
    add w11, w1, w10
    add w12, w2, w10
    mov w13, #4
    cmp w9, w13
    csel w14, w9, w13, hs           ; step
    subs w15, w13, #2
    subs w15, w15, w3               ; 2 - level
    csel w15, w15, wzr, gt
    mov w16, #16
    lsr w16, w16, w15
    cmp w15, #0
    cinc w22, w16, ne               ; n: 5, 9, 16
    stp w14, w11, [sp, #LF_STEP]
    stp w12, w9, [sp, #LF_OZ]
    str w15, [sp, #LF_SUB]
    ldr w9, [x19, #LG_TIMED]
    cbz w9, 1f
    bl _rt_time_ns
    str x0, [sp, #LF_T]
1:  ldr x0, [x20, #WT_SC]
    bl _dn_reset
    ldr x0, [x20, #WT_SCB]
    bl _dn_reset

    ; what depends on the column only
    mov w9, #1
    ldp w10, w11, [sp, #LF_STEP]
    ldr w12, [sp, #LF_OZ]
    stp w22, w9, [sp, #LF_VOL + VOL_SX]
    stp w22, w11, [sp, #LF_VOL + VOL_SZ]
    stp wzr, w12, [sp, #LF_VOL + VOL_MY]
    stp w10, w9, [sp, #LF_VOL + VOL_DX]
    str w10, [sp, #LF_VOL + VOL_DZ]
    mov w23, #0
    add x24, x19, #LG_FIELDS
2:  ADR x9, fields
    ldr w9, [x9, w23, uxtw #2]
    add x9, x21, x9, lsl #2
    ldr w1, [x9, #WG_NODES]
    ldr x0, [x20, #WT_SCB]
    add x2, sp, #LF_VOL
    mov x3, x24
    bl _den_volume
    add x24, x24, #FLAT
    add w23, w23, #1
    cmp w23, #5
    b.ne 2b
    mov w9, #DEPTH_Y
    str w9, [sp, #LF_VOL + VOL_MY]
    ldr x0, [x20, #WT_SCB]
    ldr w1, [x21, #WG_NODES + 4*RF_DEPTH]
    add x2, sp, #LF_VOL
    LGA x3, LG_DEPTH
    bl _den_volume
    str wzr, [sp, #LF_VOL + VOL_MY]
    ldr x0, [x20, #WT_SC]
    ldr w1, [x21, #WG_NODES + 4*RF_SURFACE]
    add x2, sp, #LF_VOL
    LGA x3, LG_PRELIM
    bl _den_volume
    ; the surface noise is not interpolated: at the cells themselves
    LGA x0, LG_SNOISE
    mov x1, #FLAT
    bl _bzero
    mov w9, #LOD_CELLS
    ldr w10, [sp, #LF_W]
    str w9, [sp, #LF_VOL + VOL_SX]
    str w9, [sp, #LF_VOL + VOL_SZ]
    str w10, [sp, #LF_VOL + VOL_DX]
    str w10, [sp, #LF_VOL + VOL_DZ]
    mov x0, x21
    bl _sf_noises
    LGA x1, LG_SNOISE
    add x2, sp, #LF_VOL
    fmov d0, #1.0
    fmov d1, #1.0
    fmov s2, #1.0
    bl _ns_vol
    STAGE 0

    ; densities, only near each group's surface
    ldr w25, [x19, #LG_GROUP]
    ldr w9, [sp, #LF_SUB]
    cmp w9, #0
    csel w25, w25, w22, eq          ; cells between columns need the same rows of all four
    mov w23, #0
3:  mov w24, #0
4:  mov x0, sp
    mov w1, w23
    mov w2, w24
    sub w3, w22, w23
    cmp w3, w25
    csel w3, w3, w25, lt
    sub w4, w22, w24
    cmp w4, w25
    csel w4, w4, w25, lt
    bl lg_band
    add w24, w24, w25
    cmp w24, w22
    b.lt 4b
    add w23, w23, w25
    cmp w23, w22
    b.lt 3b
    STAGE 1

    ; biome keys of the shared columns
    ldr w9, [sp, #LF_SUB]
    cbz w9, 7f
    mul w24, w22, w22
    mov w23, #0
5:  mov w0, w23
    LGA x1, LG_KEYS
    add x1, x1, x23, lsl #7
    bl lg_keys
    add w23, w23, #1
    cmp w23, w24
    b.ne 5b
7:
    str wzr, [sp, #LF_CZ]
Lcell_row:
    str wzr, [sp, #LF_CX]
Lcell:
    ldp w9, w10, [sp, #LF_CX]
    ldr w11, [sp, #LF_SUB]
    lsr w12, w9, w11
    lsr w13, w10, w11
    madd w23, w12, w22, w13         ; lattice column, the one before for cells between two
    LGA x26, LG_BANDS
    add x26, x26, w23, uxtw #1
    ldrb w25, [x26]                 ; first row
    ldrb w26, [x26, #1]             ; last
    LGA x24, LG_DENS
    mov w14, #ROWS*4
    umaddl x24, w23, w14, x24
    LGA x15, LG_PRELIM
    add x15, x15, w23, uxtw #2
    ldr s8, [x15]                   ; preliminary surface
    cbnz w11, Lbetween
    ; its own column: highest row in rock
1:  ldr s0, [x24, w26, uxtw #2]
    fcmp s0, #0.0
    b.gt 2f
    sub w26, w26, #1
    cmp w26, w25
    b.ge 1b
    b Lnorock
2:  add w9, w26, #1
    ldr s1, [x24, w9, uxtw #2]      ; -1 behind the last row
    mov w0, w26
    bl lg_cross
    b Lheight
Lbetween:
    ; the straight line between four columns, x and z first, as the generator's interpolation
    mov w12, #1
    lsl w12, w12, w11
    sub w13, w12, #1
    and w9, w9, w13
    and w10, w10, w13
    scvtf s4, w9
    scvtf s5, w10
    scvtf s6, w12
    fdiv s4, s4, s6                 ; share of the next column in x
    fdiv s5, s5, s6                 ; and in z
    ldr s0, [x15]
    ldr s1, [x15, #4]
    add x16, x15, w22, uxtw #2
    ldp s2, s3, [x16]
.macro BILERP                       ; s0, s1 along z, s2, s3 one on in x -> s0
    fsub s1, s1, s0
    fmadd s0, s1, s5, s0
    fsub s3, s3, s2
    fmadd s2, s3, s5, s2
    fsub s2, s2, s0
    fmadd s0, s2, s4, s0
.endm
    BILERP
    fmov s8, s0
    add x12, x24, #ROWS*4
    mov w14, #ROWS*4
    umaddl x13, w22, w14, x24
    add x14, x13, #ROWS*4
    fmov s7, #-1.0                  ; the row above
3:  ldr s0, [x24, w26, uxtw #2]
    ldr s1, [x12, w26, uxtw #2]
    ldr s2, [x13, w26, uxtw #2]
    ldr s3, [x14, w26, uxtw #2]
    BILERP
    fcmp s0, #0.0
    b.gt 4f
    fmov s7, s0
    sub w26, w26, #1
    cmp w26, w25
    b.ge 3b
Lnorock:
    ldr w0, [x21, #WG_MINY]
    b Lheight
4:  fmov s1, s7
    mov w0, w26
    bl lg_cross
Lheight:
    str w0, [sp, #LF_TOP]
    ; biome
    LGA x25, LG_KEYS
    ldr w9, [sp, #LF_SUB]
    cbz w9, 5f
    add x25, x25, x23, lsl #7
    b 6f
5:  mov w0, w23
    mov x1, x25
    bl lg_keys
6:  LGA x9, LG_DEPTH
    ldr s0, [x9, w23, uxtw #2]
    ldr w9, [sp, #LF_TOP]
    and w9, w9, #~3
    mov w10, #DEPTH_Y
    sub w9, w10, w9
    scvtf s1, w9, #7                ; the depth falls by 1 in 128 blocks
    fadd s0, s0, s1
    bl lg_quant
    mov w2, w9
    mov x0, x21
    mov x1, x25
    bl _cl_depth
    and w24, w0, #0xffff            ; biome
    ; the cell
    ldp w9, w10, [sp, #LF_CX]
    ldr x11, [sp, #LF_OUT]
    add w12, w9, w10, lsl #4
    add x25, x11, w12, uxtw #4
    ldr w13, [sp, #LF_TOP]
    strh w13, [x25, #LC_TOP]
    ldr w14, [x21, #WG_SEA]
    add w15, w13, #1
    cmp w15, w14
    mov w16, #LC_DRY
    csel w16, w14, w16, lt
    strh w16, [x25, #LC_WATER]
    mov w17, #0x80000000
    csel w17, w14, w17, lt
    csel w26, w14, w15, lt          ; first free block
    cset w27, lt                    ; under water
    strb w24, [x25, #LC_BIOME]
    ldr w0, [x21, #WG_WATER]
    ldr w1, [x19, #LG_FLOOR]
    bics wzr, w27, w1
    b.ne 7f
    ; the rules
    ldr w0, [sp, #LF_W]
    ldp w1, w2, [sp, #LF_VOL + VOL_MY]      ; z of the first cell in w2
    ldr w1, [sp, #LF_VOL + VOL_MX]
    madd w1, w9, w0, w1
    madd w2, w10, w0, w2
    stp w1, w2, [sp, #LF_SP + SP_X]
    stp w13, w17, [sp, #LF_SP + SP_Y]
    str w24, [sp, #LF_SP + SP_BIOME]
    str s8, [sp, #LF_SP + SP_PRELIM]
    LGA x0, LG_SNOISE
    add w1, w10, w9, lsl #4
    ldr s0, [x0, w1, uxtw #2]
    str s0, [sp, #LF_SP + SP_NOISE]
    stp wzr, wzr, [sp, #LF_SP + SP_GX]
    mov x0, x20
    add x1, sp, #LF_SP
    bl _sf_point
7:  strh w0, [x25, #LC_STATE]
    ; Biome.coldEnoughToSnow without its noise, which moves the snow line by at most 8 blocks
    ldr x9, [x19, #LG_BIOMES]
    add x9, x9, x24, lsl #6         ; BI_SIZE
    ldr s0, [x9, #BI_TEMP]
    ldr w10, [x9, #BI_FLAGS]
    ldr w11, [x21, #WG_SEA]
    add w11, w11, #17
    subs w11, w26, w11
    csel w11, w11, wzr, gt
    scvtf s1, w11
    MOV32 w12, 0x3aa3d70a           ; 0.05 / 40
    fmov s2, w12
    fmsub s0, s1, s2, s0
    MOV32 w12, 0x3e19999a           ; 0.15
    fmov s1, w12
    fcmp s0, s1
    cset w11, mi
    and w12, w11, w10               ; bit 0: it rains or snows there
    and w12, w12, #1
    bic w12, w12, w27
    and w11, w11, w27
    orr w12, w12, w11, lsl #1
    strb w12, [x25, #LC_FLAGS]
    ldp w9, w10, [sp, #LF_CX]
    add w9, w9, #1
    str w9, [sp, #LF_CX]
    cmp w9, #LOD_CELLS
    b.ne Lcell
    add w10, w10, #1
    str w10, [sp, #LF_CZ]
    cmp w10, #LOD_CELLS
    b.ne Lcell_row
    STAGE 2
    ldr x9, [x19, #LG_COLUMNS]
    add x9, x9, #LOD_CELLS*LOD_CELLS
    str x9, [x19, #LG_COLUMNS]
    LEAVE

; lg_quant(s0) -> w9: a climate value as climate.s has it. Clobbers x16, s31
lg_quant:
    MOV32 w9, 0x461c4000            ; 10000
    fmov s31, w9
    fmul s0, s0, s31
    fcvtzs x9, s0
    mov x16, #0x100000
    cmp x9, x16
    csel x9, x9, x16, lt
    cmn x9, x16
    csneg x9, x9, x16, gt
    ret

; lg_keys(w0 lattice column, u64 *keys): _cl_keys of its climate. x19 = LG, x21 = WG
lg_keys:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    mov x2, x1
    add x10, x19, #LG_FIELDS
    add x10, x10, w0, uxtw #2
    add x1, sp, #16
    mov w11, #0
1:  ldr s0, [x10]
    add x10, x10, #FLAT
    MOV32 w9, 0x461c4000
    fmov s31, w9
    fmul s0, s0, s31
    fcvtzs x9, s0
    mov x16, #0x100000
    cmp x9, x16
    csel x9, x9, x16, lt
    cmn x9, x16
    csneg x9, x9, x16, gt
    str w9, [x1, w11, uxtw #2]
    add w11, w11, #1
    cmp w11, #5
    b.ne 1b
    mov x0, x21
    bl _cl_keys
    ldp x29, x30, [sp], #48
    ret

; lg_band(x0 frame of _lg_tile, w1 lattice x, w2 z, w3 columns in x, w4 in z): densities of these columns from the last row
; with none in rock down to one where all have been. x19 = LG, x20 = WT, x21 = WG, w22 = n
.set GB_HI, 0
.set GB_MAX, 4
lg_band:
    ENTER 16
    mov x23, x0
    mov w24, w1
    mov w25, w2
    mov w26, w3
    mov w27, w4
    LGA x9, LG_PRELIM
    madd w10, w24, w22, w25
    add x9, x9, w10, uxtw #2
    ldr s0, [x9]
    fmov s1, s0
    mov w11, w26
1:  mov w12, #0
2:  ldr s2, [x9, w12, uxtw #2]
    fminnm s0, s0, s2
    fmaxnm s1, s1, s2
    add w12, w12, #1
    cmp w12, w27
    b.ne 2b
    add x9, x9, w22, uxtw #2
    subs w11, w11, #1
    b.ne 1b
    ldp w9, w10, [x21, #WG_MINY]
    lsr w10, w10, #3
    fcvtms w11, s0
    fcvtms w12, s1
    sub w11, w11, w9
    sub w12, w12, w9
    sub w11, w11, #BELOW
    add w12, w12, #ABOVE + 8
    asr w11, w11, #3
    asr w12, w12, #3
    cmp w11, #0
    csel w11, w11, wzr, gt
    cmp w11, w10
    csel w28, w11, w10, lt          ; first row
    cmp w12, w28
    csel w12, w12, w28, gt
    cmp w12, w10
    csel w12, w12, w10, lt
    stp w12, w10, [sp, #GB_HI]
    mov w0, w28
    mov w1, w12
    bl lg_rows
    ; higher while there is rock in the last row
3:  ldp w0, w1, [sp, #GB_HI]
    cmp w0, w1
    b.eq 5f
    bl lg_rock
    cbz w0, 5f
    ldp w0, w1, [sp, #GB_HI]
    add w0, w0, #1
    add w9, w0, #MORE - 1
    cmp w9, w1
    csel w1, w9, w1, lt
    str w1, [sp, #GB_HI]
    bl lg_rows
    b 3b
    ; lower while a column has none
5:  cbz w28, 6f
    mov w0, w28
    ldr w1, [sp, #GB_HI]
    bl lg_all
    cbnz w0, 6f
    sub w1, w28, #1
    subs w0, w28, #MORE
    csel w0, w0, wzr, gt
    mov w28, w0
    bl lg_rows
    b 5b
6:  ; the rows, and air over the last
    ldr w13, [sp, #GB_HI]
    fmov s0, #-0.25
    mov w11, #0
7:  add w9, w24, w11
    madd w9, w9, w22, w25
    LGA x10, LG_BANDS
    add x10, x10, w9, uxtw #1
    LGA x12, LG_DENS
    mov w14, #ROWS*4
    umaddl x12, w9, w14, x12
    add x12, x12, w13, uxtw #2
    mov w9, w27
8:  strb w28, [x10], #1
    strb w13, [x10], #1
    str s0, [x12, #4]
    add x12, x12, #ROWS*4
    subs w9, w9, #1
    b.ne 8b
    add w11, w11, #1
    cmp w11, w26
    b.ne 7b
    LEAVE

; for lg_band, with its registers. lg_rock(w0 row) -> w0 1 when a column has rock there. lg_all(w0 first row, w1 last)
; -> w0 1 when every column has some
lg_rock:
    LGA x9, LG_DENS
    madd w10, w24, w22, w25
    mov w14, #ROWS*4
    umaddl x9, w10, w14, x9
    add x9, x9, w0, uxtw #2
    mul w15, w22, w14
    mov w11, w26
1:  mov x10, x9
    mov w12, w27
2:  ldr s0, [x10]
    fcmp s0, #0.0
    b.gt 3f
    add x10, x10, #ROWS*4
    subs w12, w12, #1
    b.ne 2b
    add x9, x9, x15
    subs w11, w11, #1
    b.ne 1b
    mov w0, #0
    ret
3:  mov w0, #1
    ret
lg_all:
    LGA x9, LG_DENS
    madd w10, w24, w22, w25
    mov w14, #ROWS*4
    umaddl x9, w10, w14, x9
    mul w15, w22, w14
    mov w11, w26
1:  mov x10, x9
    mov w12, w27
2:  mov w13, w1
4:  ldr s0, [x10, w13, uxtw #2]
    fcmp s0, #0.0
    b.gt 5f
    sub w13, w13, #1
    cmp w13, w0
    b.ge 4b
    mov w0, #0
    ret
5:  add x10, x10, #ROWS*4
    subs w12, w12, #1
    b.ne 2b
    add x9, x9, x15
    subs w11, w11, #1
    b.ne 1b
    mov w0, #1
    ret

; lg_rows(w0 first row, w1 last): samples them for the columns of lg_band, with its registers
lg_rows:
    ENTER VOL_SIZE
    mov w28, w0
    sub w9, w1, w0
    add w9, w9, #1
    mov w10, w9                     ; rows
    ldp w11, w12, [x23, #LF_STEP]
    ldr w13, [x23, #LF_OZ]
    madd w12, w24, w11, w12
    madd w13, w25, w11, w13
    ldr w14, [x21, #WG_MINY]
    add w14, w14, w28, lsl #3
    mov w15, #8
    stp w26, w10, [sp, #VOL_SX]
    stp w27, w12, [sp, #VOL_SZ]
    stp w14, w13, [sp, #VOL_MY]
    stp w11, w15, [sp, #VOL_DX]
    str w11, [sp, #VOL_DZ]
    mul w9, w26, w27
    umull x9, w9, w10
    ldr x11, [x19, #LG_POINTS]
    add x11, x11, x9
    str x11, [x19, #LG_POINTS]
    ldr x0, [x20, #WT_SC]
    ldr w1, [x19, #LG_NODE]
    mov x2, sp
    LGA x3, LG_TMP
    bl _den_volume
    LGA x9, LG_TMP
    ldr w10, [sp, #VOL_SY]
    mov w11, #0
1:  add w12, w24, w11
    madd w12, w12, w22, w25
    LGA x13, LG_DENS
    mov w14, #ROWS*4
    umaddl x13, w12, w14, x13
    add x13, x13, w28, uxtw #2
    mov w12, w27
2:  mov w14, #0
3:  ldr s0, [x9], #4
    str s0, [x13, w14, uxtw #2]
    add w14, w14, #1
    cmp w14, w10
    b.ne 3b
    add x13, x13, #ROWS*4
    subs w12, w12, #1
    b.ne 2b
    add w11, w11, #1
    cmp w11, w26
    b.ne 1b
    LEAVE

; ---------------------------------------------------------------------------------------------------
; Quads
; ---------------------------------------------------------------------------------------------------

; _lg_mesh(const LC *cells, LQ *out, i32 heights[2]) -> w0 quads, at most LOD_MAXQUADS. One surface: water hides what is under it.
; A top has LC_STATE in LQ_Y0: under water the caller leaves the colour of the floor there. Equal neighbours become one quad. Sides on the border of the tile reach down to SKIRT, so a tile needs to know nothing about
; its neighbours, whatever their level. heights: lowest and highest surface, for culling.
.set SKIRT, -64
.set ML_H, 0            ; i32[18*18] surface, a border of SKIRT around
.set ML_DONE, 1296      ; u8[256] tops already covered
.set ML_SIZE, 1296 + 256
FN _lg_mesh
    ENTER ML_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x1
    mov x8, x2
    mov w9, #SKIRT
    dup v0.4s, w9
    mov x10, sp
    mov w11, #1296/16
1:  str q0, [x10], #16
    subs w11, w11, #1
    b.ne 1b
    movi v0.4s, #0
    mov w11, #16
2:  str q0, [x10], #16
    subs w11, w11, #1
    b.ne 2b
    mov w14, #0x7fff
    mov w15, #-0x8000
    mov x9, x19
    mov w11, #0                     ; z
3:  mov w12, #18
    add w13, w11, #1
    mul w13, w13, w12
    add w13, w13, #1
    add x13, sp, w13, uxtw #2
    mov w12, #LOD_CELLS
4:  ldrsh w16, [x9, #LC_TOP]
    ldrsh w17, [x9, #LC_WATER]
    add w16, w16, #1
    cmp w16, w17
    csel w16, w16, w17, gt          ; LC_DRY is lower than any
    str w16, [x13], #4
    cmp w16, w14
    csel w14, w16, w14, lt
    cmp w16, w15
    csel w15, w16, w15, gt
    add x9, x9, #LC_SIZE
    subs w12, w12, #1
    b.ne 4b
    add w11, w11, #1
    cmp w11, #LOD_CELLS
    b.ne 3b
    stp w14, w15, [x8]
    ; tops: as far as possible along x, then along z
    add x28, sp, #ML_DONE
    mov w22, #0                     ; cell
5:  ldrb w9, [x28, w22, uxtw]
    cbnz w9, 12f
    and w23, w22, #15
    lsr w24, w22, #4
    add x25, x19, w22, uxtw #4
    ldr w26, [x25, #LC_CTOP]
    add w9, w22, w24, lsl #1
    add x27, sp, w9, uxtw #2
    ldr w27, [x27, #19*4]           ; its height
    ldrh w17, [x25, #LC_STATE]
    mov w10, #1                     ; length along x
6:  add w11, w23, w10
    cmp w11, #LOD_CELLS
    b.eq 7f
    add w12, w22, w10
    bl Lsame_top
    b.ne 7f
    add w10, w10, #1
    b 6b
7:  mov w11, #1                     ; along z
8:  add w12, w24, w11
    cmp w12, #LOD_CELLS
    b.eq 10f
    add w12, w22, w11, lsl #4
    add w13, w12, w10
9:  bl Lsame_top
    b.ne 10f
    add w12, w12, #1
    cmp w12, w13
    b.ne 9b
    add w11, w11, #1
    b 8b
10: orr w9, w23, w24, lsl #5
    orr w9, w9, w10, lsl #10
    orr w9, w9, w11, lsl #15
    orr w12, w17, w27, lsl #16
    stp w9, w12, [x20]
    str w26, [x20, #LQ_COLOR]
    add x20, x20, #LQ_SIZE
    mov w9, #1
    add x12, x28, w22, uxtw
11: mov w13, #0
111: strb w9, [x12, w13, uxtw]
    add w13, w13, #1
    cmp w13, w10
    b.ne 111b
    add x12, x12, #16
    subs w11, w11, #1
    b.ne 11b
12: add w22, w22, #1
    cmp w22, #256
    b.ne 5b
    ; sides
    mov w22, #LQ_WEST
13: ADR x9, sides
    add x9, x9, w22, uxtw #4
    ldr w23, [x9, #-16]             ; to what the side looks at, in heights
    ldp w25, w26, [x9, #-12]        ; along the row and from row to row, in cells
    mov w27, #0                     ; row
14: mul w10, w27, w26               ; cell
    mov w11, #0                     ; place in the row
    mov w12, #0                     ; length of the quad being made
15: lsr w13, w10, #4
    add w13, w10, w13, lsl #1
    add w13, w13, #19
    ldr w14, [sp, w13, uxtw #2]     ; height
    add w15, w13, w23
    ldr w15, [sp, w15, uxtw #2]     ; the other's
    add x16, x19, w10, uxtw #4
    ldr w16, [x16, #LC_CSIDE]
    cbz w12, 17f
    cmp w14, w1
    ccmp w15, w2, #0, eq
    ccmp w16, w3, #0, eq
    b.ne 16f
    add w12, w12, #1
    b 18f
16: bl Lside_out
17: cmp w14, w15
    b.le 18f
    mov w1, w14
    mov w2, w15
    mov w3, w16
    mov w4, w10                     ; first cell
    mov w12, #1
18: add w10, w10, w25
    add w11, w11, #1
    cmp w11, #LOD_CELLS
    b.ne 15b
    cbz w12, 19f
    bl Lside_out
19: add w27, w27, #1
    cmp w27, #LOD_CELLS
    b.ne 14b
    add w22, w22, #1
    cmp w22, #LQ_SOUTH + 1
    b.ne 13b
    sub x9, x20, x21
    mov w10, #LQ_SIZE
    udiv w0, w9, w10
    LEAVE

; cell w12 -> eq when it is free and equal to w26, w27 and w17. Clobbers w14-w16, w0
Lsame_top:
    ldrb w14, [x28, w12, uxtw]
    lsr w15, w12, #4
    add w15, w12, w15, lsl #1
    add w15, w15, #19
    add x16, x28, w15, uxtw #2
    sub x16, x16, #ML_DONE
    ldr w15, [x16]
    add x16, x19, w12, uxtw #4
    ldrh w0, [x16, #LC_STATE]
    ldr w16, [x16, #LC_CTOP]
    cmp w14, #0
    ccmp w15, w27, #0, eq
    ccmp w0, w17, #0, eq
    ccmp w16, w26, #0, eq
    ret

; writes the side of w12 cells from w4 on, heights w1 over w2, colour w3, face w22, and starts anew. Clobbers w5-w7
Lside_out:
    and w5, w4, #15
    lsr w6, w4, #4
    orr w5, w5, w6, lsl #5
    cmp w22, #LQ_NORTH
    mov w6, #1 << 15                ; along x: x length, z 1
    orr w6, w6, w12, lsl #10
    mov w7, #1 << 10
    orr w7, w7, w12, lsl #15
    csel w6, w6, w7, hs
    orr w5, w5, w6
    orr w5, w5, w22, lsl #20
    and w6, w2, #0xffff
    orr w6, w6, w1, lsl #16
    stp w5, w6, [x20]
    str w3, [x20, #LQ_COLOR]
    add x20, x20, #LQ_SIZE
    mov w12, #0
    ret

.section __TEXT,__const
.p2align 4
sides:                              ; west, east, north, south
    .long -1, 16, 1, 0
    .long 1, 16, 1, 0
    .long -18, 1, 16, 0
    .long 18, 1, 16, 0
