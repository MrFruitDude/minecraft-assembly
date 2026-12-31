; The blocks of a chunk: material rules (surface, bedrock, ore veins, deepslate), badlands pillars, icebergs,
; and the walk that joins them with the aquifer and the carving mask.
; Port of horizon-world/src/worldgen/material_condition.rs, material_condition/rule.rs, material_surface.rs,
; material_extensions.rs, biome_temperature.rs and material_stage.rs (build_terrain_fused).
; A rule is compiled to a list of tests with a jump each for "no", and results.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "worldgen.inc"
.include "lod.inc"

.set MAXSLOT, 32        ; noises the rules read
.set MAXORE, 8
.set MAXRI, 4096

; RI: one instruction
.set RI_OP, 0           ; u8 RO_*
.set RI_NOT, 1          ; u8 1: the test is inverted
.set RI_ELSE, 4         ; u32 bytes from the program's start: where to go when the test fails
.set RI_A, 8            ; 24 bytes of operands
.set RI_SIZE, 32
.set RO_RET, 0          ; i32 state, u32 BF_*
.set RO_BANDS, 1
.set RO_ORE, 2          ; u32 number
.set RO_HOLE, 3
.set RO_STEEP, 4
.set RO_BIOME, 5        ; u64[3] set of biomes
.set RO_NOISE, 6        ; u32 slot, u32 3D, f64 min, f64 max
.set RO_YABOVE, 7       ; i32 anchor, i32 factor of the surface depth, u32 add the stone above
.set RO_WATER, 8        ; i32 offset, the same
.set RO_STONE, 9        ; i32 offset, u32 add the surface depth, i32 secondary range, u32 ceiling
.set RO_GRAD, 10        ; i32 true at, i32 false at, PR*
.set RO_PRELIM, 11
.set RO_END, 12         ; no result
; what the walk has to know about a rule's block
.set BF_UNCARVABLE, 1
.set BF_DIRT, 2
.set BF_FLUID, 4

; OR: an ore vein
.set OR_ORE, 0          ; states
.set OR_RAW, 4
.set OR_FILLER, 8
.set OR_CHANCE, 12      ; f32 of raw ore
.set OR_FORE, 16        ; u32 BF_* of the states
.set OR_FRAW, 20
.set OR_FFILL, 24
.set OR_DENS, 28        ; u32 nodes
.set OR_RICH, 32
.set OR_GAP, 36
.set OR_LOW, 40         ; i32 rows where the density can be positive
.set OR_HIGH, 44
.set OR_BASE, 48        ; i32 first row sampled
.set OR_ROWS, 52        ; u32
.set OR_SIZE, 64

; SF: a generator's rules (WG_SURF)
.set SF_WG, 0
.set SF_PROG, 8         ; RI*
.set SF_N, 16           ; u32 bytes of the program
.set SF_NSLOT, 20       ; u32
.set SF_NORE, 24        ; u32
.set SF_TAG, 28         ; tag uncarvable
.set SF_STONE, 32       ; states
.set SF_DIRT, 36
.set SF_ICE, 40         ; packed ice
.set SF_SNOW, 44        ; snow block
.set SF_BADLANDS, 48    ; biomes with an extension, -1 outside the overworld
.set SF_FROZEN, 52
.set SF_DFROZEN, 56
.set SF_MELT, 60        ; f32[2] temperatures of the two frozen oceans
.set SF_FMOD, 68        ; u32[2] with the frozen temperature modifier
.set SF_SURFN, 80       ; NS*: surface, surface_secondary, clay_bands_offset
.set SF_SECN, 88
.set SF_CLAYN, 96
.set SF_EXT, 104        ; NS*[6]: badlands surface, pillar, roof, iceberg surface, pillar, roof
.set SF_TEMPN, 152      ; PN*[4]: frozen temperature layers, biome information
.set SF_ORERND, 192     ; PR
.set SF_SLOTS, 224      ; NS*[MAXSLOT]. Slots 0 and 1 are the surface and secondary noise in 2D
.set SF_IDS, SF_SLOTS + MAXSLOT*8       ; NS* with bit 0 = 3D, to find a slot again
.set SF_ORES, SF_IDS + MAXSLOT*8        ; OR[MAXORE]
.set SF_BANDS, SF_ORES + MAXORE*OR_SIZE ; u32[192]
.set SF_SIZE, SF_BANDS + 192*4

; SW: a worker's part (WT_SURF)
.set SW_BX, 0           ; i32 block of the column
.set SW_BZ, 4
.set SW_Y, 8            ; i32
.set SW_ABOVE, 12       ; i32 rock blocks from the surface down to this one
.set SW_BELOW, 16       ; i32 and up from the ceiling below
.set SW_WATER, 20       ; i32 surface of the fluid above or INT_MIN
.set SW_DEPTH, 24       ; i32 surface depth
.set SW_GX, 28          ; i32 slope
.set SW_GZ, 32
.set SW_BIOME, 36       ; i32 biome of the block, -1 = not looked up
.set SW_COL, 40         ; u32 number of the column, to tell old noise values
.set SW_BLK, 44         ; u32 number of the block
.set SW_MIN, 48         ; i32 minimum surface level
.set SW_XZ, 52          ; u32 x*16 + z
.set SW_SLOT, 64        ; {f64 value, u32 number}[MAXSLOT]
.set SW_ORES, SW_SLOT + MAXSLOT*16      ; {float *density, float *richness, u32 any}[MAXORE], 32 bytes each
.set SW_CELLS, SW_ORES + MAXORE*32      ; u16*: air state, fluid state (bit 15: needs an update) or ROCK
.set SW_PLANE, SW_CELLS + 8             ; float* preliminary surface
.set SW_SNOISE, SW_CELLS + 16           ; float* surface noise
.set SW_TOPS, SW_CELLS + 24             ; i32* highest cell that is not air, x*16 + z
.set SW_SIZE, SW_CELLS + 64
.set ROCK, 0xffff

.section __TEXT,__const
.p2align 3
Lsf_c: ; doubles
    .double 2.75, 8.25, 0.2, 0.75, 1.28, 1.17, 0.05, 0.09, 0.3, 0.8, 0.01, 0.15, 1.8, 1.2
.set LC_275, 0
.set LC_825, 8
.set LC_02, 16
.set LC_075, 24
.set LC_128, 32
.set LC_117, 40
.set LC_005, 48
.set LC_009, 56
.set LC_03, 64
.set LC_08, 72
.set LC_001, 80
.set LC_015, 88
.set LC_18, 96
.set LC_12, 104
.section __TEXT,__cstring,cstring_literals
Lsn0: .asciz "minecraft:badlands_surface"
Lsn1: .asciz "minecraft:badlands_pillar"
Lsn2: .asciz "minecraft:badlands_pillar_roof"
Lsn3: .asciz "minecraft:iceberg_surface"
Lsn4: .asciz "minecraft:iceberg_pillar"
Lsn5: .asciz "minecraft:iceberg_pillar_roof"
Lsb0: .asciz "minecraft:terracotta"
Lsb1: .asciz "minecraft:orange_terracotta"
Lsb2: .asciz "minecraft:yellow_terracotta"
Lsb3: .asciz "minecraft:brown_terracotta"
Lsb4: .asciz "minecraft:red_terracotta"
Lsb5: .asciz "minecraft:white_terracotta"
Lsb6: .asciz "minecraft:light_gray_terracotta"
Lss0: .asciz "minecraft:stone"
Lss1: .asciz "minecraft:dirt"
Lss2: .asciz "minecraft:packed_ice"
Lss3: .asciz "minecraft:snow_block"
.section __DATA,__const
.p2align 3
Lsf_ext: .quad Lsn0, Lsn1, Lsn2, Lsn3, Lsn4, Lsn5
Lsf_clay: .quad Lsb0, Lsb1, Lsb2, Lsb3, Lsb4, Lsb5, Lsb6
Lsf_states: .quad Lss0, Lss1, Lss2, Lss3
.text

; ---------------------------------------------------------------------------------------------------
; Compiler
; ---------------------------------------------------------------------------------------------------

Lsf_bad:
    CSTR x0, "surface: unknown material rule or missing data"
    b _rt_panic
Lsf_oom:
    CSTR x0, "surface: out of memory"
    b _rt_panic

; sf_state(cstr) -> w0 state; panics
sf_state:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _st_find
    tbnz w0, #31, Lsf_bad
    ldp x29, x30, [sp], #16
    ret

; sf_flags(SF*, w1 state) -> w0 BF_*
sf_flags:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov w20, w1
    ldr w9, [x0, #SF_DIRT]
    cmp w1, w9
    mov w21, #BF_DIRT
    csel w21, w21, wzr, eq
    mov w0, w1
    bl _st_rec
    ldrb w9, [x0, #ST_FLUID]
    cbz w9, 1f
    orr w21, w21, #BF_FLUID
1:  ldrh w1, [x0, #ST_BLOCK]
    ldr w0, [x19, #SF_TAG]
    bl _tag_has
    orr w0, w0, w21
    ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; sf_block(SF*, JN *block state) -> w0 state, w1 BF_*
sf_block:
    stp x29, x30, [sp, #-176]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x0, x1
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_STR
    b.ne Lsf_bad                    ; vanilla's rules name blocks without properties
    add x1, sp, #32
    mov w2, #128
    bl _jd_id
    bl sf_state
    mov w20, w0
    mov w1, w0
    mov x0, x19
    bl sf_flags
    mov w1, w0
    mov w0, w20
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #176
    ret

; sf_emit(SF*, w1 op) -> x0 RI*, zeroed
sf_emit:
    ldr w9, [x0, #SF_N]
    mov w10, #MAXRI*RI_SIZE
    cmp w9, w10
    b.hs Lsf_bad
    ldr x10, [x0, #SF_PROG]
    add w11, w9, #RI_SIZE
    str w11, [x0, #SF_N]
    add x0, x10, x9
    stp xzr, xzr, [x0]
    stp xzr, xzr, [x0, #16]
    strb w1, [x0, #RI_OP]
    ret

; sf_int(JN *object, cstr key) -> w0, a number or 0/1 for a boolean
sf_int:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _jd_need
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_TRUE
    b.eq 1f
    cmp w9, #JT_FALSE
    b.eq 2f
    bl _jd_i32
    b 3f
1:  mov w0, #1
    b 3f
2:  mov w0, #0
3:  ldp x29, x30, [sp], #16
    ret

; sf_anchor(SF*, JN *anchor) -> w0 y: VerticalAnchor
sf_anchor:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    ldr x19, [x0, #SF_WG]
    mov x20, x1
    mov w21, #0
    mov x0, x1
    CSTR x1, "absolute"
    bl _jd_get
    cbnz x0, 1f
    ldr w21, [x19, #WG_MINY]
    mov x0, x20
    CSTR x1, "above_bottom"
    bl _jd_get
    cbnz x0, 1f
    ldr w9, [x19, #WG_HEIGHT]
    add w21, w21, w9
    sub w21, w21, #1
    mov x0, x20
    CSTR x1, "below_top"
    bl _jd_get
    cbz x0, Lsf_bad
    bl _jd_i32
    sub w0, w21, w0
    b 2f
1:  bl _jd_i32
    add w0, w0, w21
2:  ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; sf_slot(SF*, NS*, w2 3D) -> w0 slot
sf_slot:
    orr x9, x1, x2
    add x10, x0, #SF_IDS
    ldr w11, [x0, #SF_NSLOT]
    mov w12, #0
1:  cmp w12, w11
    b.eq 2f
    ldr x13, [x10, x12, lsl #3]
    cmp x13, x9
    b.eq 3f
    add w12, w12, #1
    b 1b
2:  cmp w12, #MAXSLOT
    b.eq Lsf_bad
    str x9, [x10, x12, lsl #3]
    add x13, x0, x12, lsl #3
    str x1, [x13, #SF_SLOTS]
    add w11, w11, #1
    str w11, [x0, #SF_NSLOT]
3:  mov w0, w12
    ret

; "is the type of node r t? then go to label"
.macro ISTYPE t, label
    mov x0, x21
    CSTR x1, "minecraft:\t"
    bl _jd_is
    cbnz x0, \label
.endm

; sf_cond(SF*, JN*, w2 inverted) -> x0 RI*: emits the test of one condition
sf_cond:
    ENTER 176
    mov x19, x0
    mov x20, x1
    mov w22, w2
    ldrb w9, [x20, #JN_TYPE]
    cmp w9, #JT_STR
    b.ne 1f
    mov x0, x20                     ; a named one
    add x1, sp, #48
    mov w2, #128
    bl _jd_id
    mov x1, x0
    CSTR x0, "material_condition"
    bl _jd_file
    mov x23, x0
    mov x1, x0
    mov x0, x19
    mov w2, w22
    bl sf_cond
    mov x24, x0
    mov x0, x23
    bl _free
    mov x0, x24
    LEAVE
1:  mov x0, x20
    CSTR x1, "type"
    bl _jd_need
    mov x21, x0
    ISTYPE not, Lsc_not
    ISTYPE hole, Lsc_hole
    ISTYPE steep, Lsc_steep
    ISTYPE biome, Lsc_biome
    ISTYPE noise_threshold, Lsc_noise
    ISTYPE y_above, Lsc_yabove
    ISTYPE water, Lsc_water
    ISTYPE stone_depth, Lsc_stone
    ISTYPE vertical_gradient, Lsc_grad
    ISTYPE above_preliminary_surface, Lsc_prelim
    b Lsf_bad
Lsc_not:
    mov x0, x20
    CSTR x1, "invert"
    bl _jd_need
    mov x1, x0
    mov x0, x19
    eor w2, w22, #1
    bl sf_cond
    LEAVE
.macro EMIT op
    mov x0, x19
    mov w1, #\op
    bl sf_emit
    mov x23, x0
    strb w22, [x0, #RI_NOT]
.endm
; operand at o = the number or boolean under the key
.macro OPERAND o, key
    mov x0, x20
    CSTR x1, "\key"
    bl sf_int
    str w0, [x23, #\o]
.endm
Lsc_hole:
    EMIT RO_HOLE
    b Lsc_done
Lsc_steep:
    EMIT RO_STEEP
    b Lsc_done
Lsc_prelim:
    EMIT RO_PRELIM
    b Lsc_done
Lsc_biome:
    EMIT RO_BIOME
    mov x0, x20
    CSTR x1, "biome_is"
    bl _jd_need
    mov x24, x0
    mov w25, #0
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_ARR
    b.ne 2f
    mov w25, #1
    ldr x24, [x0, #JN_CHILD]
2:  cbz x24, Lsc_done
    ldr x9, [x24, #JN_PTR]
    ldrb w9, [x9]
    cmp w9, #'#'
    b.eq Lsf_bad                    ; vanilla lists the biomes themselves
    mov x0, x24
    add x1, sp, #48
    mov w2, #128
    bl _jd_id
    bl _biome_find
    cmp w0, #192
    b.hs Lsf_bad
    lsr w9, w0, #6
    add x9, x23, x9, lsl #3
    ldr x10, [x9, #RI_A]
    mov x11, #1
    lsl x11, x11, x0
    orr x10, x10, x11
    str x10, [x9, #RI_A]
    cbz w25, Lsc_done
    ldr x24, [x24, #JN_NEXT]
    b 2b
Lsc_noise:
    EMIT RO_NOISE
    mov x0, x20
    CSTR x1, "min_threshold"
    bl _jd_need
    bl _jd_f64
    str d0, [x23, #RI_A + 8]
    mov x0, x20
    CSTR x1, "max_threshold"
    bl _jd_need
    bl _jd_f64
    str d0, [x23, #RI_A + 16]
    mov x0, x20
    CSTR x1, "is_3d"
    bl _jd_get
    cbz x0, 3f
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_TRUE
    cset w9, eq
    str w9, [x23, #RI_A + 4]
3:  mov x0, x20
    CSTR x1, "noise"
    bl _jd_need
    add x1, sp, #48
    mov w2, #128
    bl _jd_id
    mov x1, x0
    ldr x9, [x19, #SF_WG]
    ldr x0, [x9, #WG_DG]
    bl _dg_noise
    mov x1, x0
    mov x0, x19
    ldr w2, [x23, #RI_A + 4]
    bl sf_slot
    str w0, [x23, #RI_A]
    b Lsc_done
Lsc_yabove:
    EMIT RO_YABOVE
    mov x0, x20
    CSTR x1, "anchor"
    bl _jd_need
    mov x1, x0
    mov x0, x19
    bl sf_anchor
    str w0, [x23, #RI_A]
    b 4f
Lsc_water:
    EMIT RO_WATER
    OPERAND RI_A, offset
4:  OPERAND RI_A + 4, surface_depth_multiplier
    OPERAND RI_A + 8, add_stone_depth
    b Lsc_done
Lsc_stone:
    EMIT RO_STONE
    OPERAND RI_A, offset
    OPERAND RI_A + 4, add_surface_depth
    OPERAND RI_A + 8, secondary_depth_range
    mov x0, x20
    CSTR x1, "surface_type"
    bl _jd_need
    CSTR x1, "ceiling"
    bl _jd_is
    str w0, [x23, #RI_A + 12]
    b Lsc_done
Lsc_grad:
    EMIT RO_GRAD
    mov x0, x20
    CSTR x1, "true_at_and_below"
    bl _jd_need
    mov x1, x0
    mov x0, x19
    bl sf_anchor
    str w0, [x23, #RI_A]
    mov x0, x20
    CSTR x1, "false_at_and_above"
    bl _jd_need
    mov x1, x0
    mov x0, x19
    bl sf_anchor
    str w0, [x23, #RI_A + 4]
    mov x0, x20
    CSTR x1, "random_name"
    bl _jd_need
    add x1, sp, #48
    mov w2, #128
    bl _jd_id
    mov x24, x0
    mov w0, #1
    mov w1, #PR_SIZE
    bl _wa_calloc
    cbz x0, Lsf_oom
    str x0, [x23, #RI_A + 8]
    mov x0, sp
    ldr x1, [x19, #SF_WG]
    add x1, x1, #WG_ROOT
    mov x2, x24
    bl _pr_hash
    mov x0, sp
    ldr x1, [x23, #RI_A + 8]
    bl _gr_fork
Lsc_done:
    mov x0, x23
    LEAVE

; sf_rule(SF*, JN*): emits a rule. Without a result it runs on behind its end.
sf_rule:
    ENTER 176
    mov x19, x0
    mov x20, x1
    ldrb w9, [x20, #JN_TYPE]
    cmp w9, #JT_STR
    b.ne 1f
    mov x0, x20
    add x1, sp, #48
    mov w2, #128
    bl _jd_id
    mov x1, x0
    CSTR x0, "material_rule"
    bl _jd_file
    mov x20, x0
    mov x1, x0
    mov x0, x19
    bl sf_rule
    mov x0, x20
    bl _free
    LEAVE
1:  mov x0, x20
    CSTR x1, "type"
    bl _jd_need
    mov x21, x0
    mov w22, #0
    ISTYPE block, Lsr_block
    ISTYPE sequence, Lsr_seq
    ISTYPE condition, Lsr_cond
    ISTYPE bandlands, Lsr_bands
    ISTYPE ore_vein, Lsr_ore
    b Lsf_bad
Lsr_block:
    EMIT RO_RET
    mov x0, x20
    CSTR x1, "result_state"
    bl _jd_need
    mov x1, x0
    mov x0, x19
    bl sf_block
    stp w0, w1, [x23, #RI_A]
    LEAVE
Lsr_bands:
    EMIT RO_BANDS
    LEAVE
Lsr_seq:
    mov x0, x20
    CSTR x1, "sequence"
    bl _jd_need
    ldr x24, [x0, #JN_CHILD]
2:  cbz x24, 3f
    mov x0, x19
    mov x1, x24
    bl sf_rule
    ldr x24, [x24, #JN_NEXT]
    b 2b
3:  LEAVE
Lsr_cond:
    mov x0, x20
    CSTR x1, "if_true"
    bl _jd_need
    mov x1, x0
    mov x0, x19
    mov w2, #0
    bl sf_cond
    mov x23, x0
    mov x0, x20
    CSTR x1, "then_run"
    bl _jd_need
    mov x1, x0
    mov x0, x19
    bl sf_rule
    ldr w9, [x19, #SF_N]
    str w9, [x23, #RI_ELSE]
    LEAVE
Lsr_ore:
    EMIT RO_ORE
    ldr w9, [x19, #SF_NORE]
    cmp w9, #MAXORE
    b.eq Lsf_bad
    str w9, [x23, #RI_A]
    add w10, w9, #1
    str w10, [x19, #SF_NORE]
    add x25, x19, #SF_ORES
    add x25, x25, x9, lsl #6
.macro ORESTATE o, f, key
    mov x0, x20
    CSTR x1, "\key"
    bl _jd_need
    mov x1, x0
    mov x0, x19
    bl sf_block
    str w0, [x25, #\o]
    str w1, [x25, #\f]
.endm
    ORESTATE OR_ORE, OR_FORE, ore_block
    ORESTATE OR_RAW, OR_FRAW, raw_ore_block
    ORESTATE OR_FILLER, OR_FFILL, filler_block
    mov x0, x20
    CSTR x1, "raw_ore_chance"
    bl _jd_need
    bl _jd_f32
    str s0, [x25, #OR_CHANCE]
.macro ORENODE o, key
    mov x0, x20
    CSTR x1, "\key"
    bl _jd_need
    mov x1, x0
    ldr x9, [x19, #SF_WG]
    ldr x0, [x9, #WG_DG]
    bl _dg_compile
    str w0, [x25, #\o]
.endm
    ORENODE OR_DENS, density
    ORENODE OR_RICH, richness
    ORENODE OR_GAP, filler_gap
    ; the rows where the density can be positive: a choice by y with nothing outside (positive_y_bounds)
    ldr x9, [x19, #SF_WG]
    ldp w26, w27, [x9, #WG_MINY]
    add w27, w27, w26
    sub w27, w27, #1
    mov x0, x20
    CSTR x1, "density"
    bl _jd_need
    mov x24, #0
    mov x28, x0
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_STR
    b.ne 4f
    add x1, sp, #48
    mov w2, #128
    bl _jd_id
    mov x1, x0
    CSTR x0, "density_function"
    bl _jd_file
    mov x24, x0
    mov x28, x0
4:  mov x0, x28
    CSTR x1, "type"
    bl _jd_get
    CSTR x1, "minecraft:range_choice"
    bl _jd_is
    cbz x0, 5f
    mov x0, x28
    CSTR x1, "input"
    bl _jd_need
    CSTR x1, "minecraft:y"
    bl _jd_is
    cbz x0, 5f
    mov x0, x28
    CSTR x1, "when_out_of_range"
    bl _jd_need
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_NUM
    b.ne 5f
    bl _jd_f32
    fcmp s0, #0.0
    b.gt 5f
    mov x0, x28
    CSTR x1, "min_inclusive"
    bl _jd_need
    bl _jd_f32
    fcvtps w9, s0
    cmp w9, w26
    csel w26, w9, w26, gt
    mov x0, x28
    CSTR x1, "max_exclusive"
    bl _jd_need
    bl _jd_f32
    fcvtps w9, s0
    sub w9, w9, #1
    cmp w9, w27
    csel w27, w9, w27, lt
5:  mov x0, x24
    bl _free
    cmp w26, w27
    b.gt Lsf_bad
    stp w26, w27, [x25, #OR_LOW]
    ldr x9, [x19, #SF_WG]
    ldr w9, [x9, #WG_MINY]
    and w10, w26, #~7               ; where the cells start
    cmp w10, w9
    csel w10, w10, w9, gt
    sub w11, w27, w10
    add w11, w11, #1
    stp w10, w11, [x25, #OR_BASE]
    LEAVE

; sf_bands(SF*): the terracotta layers of badlands (ClayBands::generate)
.set SB_ST, 48          ; u32[7] terracotta, orange, yellow, brown, red, white, light gray
sf_bands:
    ENTER 96
    mov x19, x0
    add x20, x0, #SF_BANDS
    mov w21, #0
1:  ADR x9, Lsf_clay
    ldr x0, [x9, x21, lsl #3]
    bl sf_state
    add x9, sp, #SB_ST
    str w0, [x9, x21, lsl #2]
    add w21, w21, #1
    cmp w21, #7
    b.ne 1b
    mov x0, sp
    ldr x1, [x19, #SF_WG]
    add x1, x1, #WG_ROOT
    CSTR x2, "minecraft:clay_bands"
    bl _pr_hash
    ldr w9, [sp, #SB_ST]
    mov w10, #0
2:  str w9, [x20, x10, lsl #2]
    add w10, w10, #1
    cmp w10, #192
    b.ne 2b
    mov w21, #0
3:  mov x0, sp
    mov w1, #5
    bl _gr_bound
    add w21, w21, w0
    add w21, w21, #1
    cmp w21, #192
    b.hs 4f
    ldr w9, [sp, #SB_ST + 4]
    str w9, [x20, x21, lsl #2]
4:  add w21, w21, #1
    cmp w21, #192
    b.lo 3b
.irp p, 1, 2, 3
    mov w22, #1
    .if \p == 2
    mov w22, #2
    .endif
    ldr w23, [sp, #SB_ST + 4 + 4*\p]
    bl 7f
.endr
    mov x0, sp
    mov w1, #7
    bl _gr_bound
    add w22, w0, #9
    mov w21, #0
5:  cmp w21, #192
    b.hs 6f
    ldr w9, [sp, #SB_ST + 20]
    str w9, [x20, x21, lsl #2]
    cmp w21, #1
    b.ls 51f
    bl 8f
    cbz w0, 51f
    ldr w9, [sp, #SB_ST + 24]
    sub w10, w21, #1
    str w9, [x20, x10, lsl #2]
51: add w23, w21, #1
    cmp w23, #192
    b.hs 52f
    bl 8f
    cbz w0, 52f
    ldr w9, [sp, #SB_ST + 24]
    str w9, [x20, x23, lsl #2]
52: mov x0, sp
    mov w1, #16
    bl _gr_bound
    add w21, w21, w0
    add w21, w21, #4
    subs w22, w22, #1
    b.ne 5b
6:  LEAVE
; make_bands: 6..15 bands of the state w23, w22 .. w22 + 2 high
7:  mov x28, x30
    mov x0, sp
    mov w1, #10
    bl _gr_bound
    add w24, w0, #6
71: mov x0, sp
    mov w1, #3
    bl _gr_bound
    add w25, w0, w22
    mov x0, sp
    mov w1, #192
    bl _gr_bound
    mov w26, w0
72: cmp w26, #192
    b.hs 73f
    str w23, [x20, x26, lsl #2]
    add w26, w26, #1
    subs w25, w25, #1
    b.ne 72b
73: subs w24, w24, #1
    b.ne 71b
    ret x28
; nextBoolean -> w0
8:  mov x28, x30
    ldr w9, [sp, #GR_KIND]
    mov x0, sp
    cbnz w9, 81f
    bl _xr_bool
    ret x28
81: bl _lr_bool
    ret x28

; _sf_init(WG*): compiles the dimension's material rule and prepares what the walk needs. After _wg_new, before
; the first _wt_new.
FN _sf_init
    ENTER 64
    mov x20, x0
    mov w0, #1
    mov w1, #SF_SIZE
    bl _wa_calloc
    cbz x0, Lsf_oom
    mov x19, x0
    str x0, [x20, #WG_SURF]
    str x20, [x19, #SF_WG]
    mov w0, #MAXRI*RI_SIZE
    bl _wa_malloc
    cbz x0, Lsf_oom
    str x0, [x19, #SF_PROG]
    mov w0, #0
    CSTR x1, "minecraft:uncarvable"
    bl _tag_find
    str w0, [x19, #SF_TAG]
    mov w21, #0
1:  ADR x9, Lsf_states
    ldr x0, [x9, x21, lsl #3]
    bl sf_state
    add x9, x19, x21, lsl #2
    str w0, [x9, #SF_STONE]
    add w21, w21, #1
    cmp w21, #4
    b.ne 1b
.macro NOISE o, name
    ldr x0, [x20, #WG_DG]
    CSTR x1, "minecraft:\name"
    bl _dg_noise
    str x0, [x19, #\o]
.endm
    NOISE SF_SURFN, surface
    NOISE SF_SECN, surface_secondary
    NOISE SF_CLAYN, clay_bands_offset
    mov x0, x19
    ldr x1, [x19, #SF_SURFN]
    mov w2, #0
    bl sf_slot
    mov x0, x19
    ldr x1, [x19, #SF_SECN]
    mov w2, #0
    bl sf_slot
    mov x0, sp
    add x1, x20, #WG_ROOT
    CSTR x2, "minecraft:ore"
    bl _pr_hash
    mov x0, sp
    add x1, x19, #SF_ORERND
    bl _gr_fork
    mov x0, x19
    bl sf_bands
    ; rules
    ldr x0, [x20, #WG_JN]
    CSTR x1, "material_rule"
    bl _jd_need
    mov x1, x0
    mov x0, x19
    bl sf_rule
    mov x0, x19
    mov w1, #RO_END
    bl sf_emit
    ; extensions
    mov w9, #-1
    stp w9, w9, [x19, #SF_BADLANDS]
    str w9, [x19, #SF_DFROZEN]
    ldr w9, [x20, #WG_DIM]
    cbnz w9, 9f
    mov w21, #0
2:  ADR x9, Lsf_ext
    ldr x1, [x9, x21, lsl #3]
    ldr x0, [x20, #WG_DG]
    bl _dg_noise
    add x9, x19, x21, lsl #3
    str x0, [x9, #SF_EXT]
    add w21, w21, #1
    cmp w21, #6
    b.ne 2b
.macro BIOME o, name
    CSTR x0, "minecraft:\name"
    bl _biome_find
    tbnz w0, #31, Lsf_bad
    str w0, [x19, #\o]
.endm
    BIOME SF_BADLANDS, eroded_badlands
    BIOME SF_FROZEN, frozen_ocean
    BIOME SF_DFROZEN, deep_frozen_ocean
    mov w0, #SEC_BIOMES
    mov x1, #0
    bl _pack_sec
    ldp w9, w10, [x19, #SF_FROZEN]
    mov w11, #BI_SIZE
    umaddl x9, w9, w11, x0
    umaddl x10, w10, w11, x0
    ldr w11, [x9, #BI_TEMP]
    ldr w12, [x10, #BI_TEMP]
    stp w11, w12, [x19, #SF_MELT]
    ldr w11, [x9, #BI_FLAGS]
    ldr w12, [x10, #BI_FLAGS]
    ubfx w11, w11, #1, #1
    ubfx w12, w12, #1, #1
    stp w11, w12, [x19, #SF_FMOD]
    ; noises of the frozen temperature: three from one random source, one from another
    mov w0, #4
    mov w1, #PN_SIZE
    bl _wa_calloc
    cbz x0, Lsf_oom
    mov x22, x0
    mov w21, #0
3:  add x9, x19, x21, lsl #3
    str x22, [x9, #SF_TEMPN]
    cbz w21, 4f
    cmp w21, #3
    b.ne 5f
4:  cmp w21, #0
    mov w9, #3456
    mov w10, #2345
    csel w1, w9, w10, eq
    mov x0, sp
    mov w2, #1
    bl _gr_seed
5:  mov x0, x22
    mov x1, sp
    movi d0, #0
    bl _pn_init
    add x22, x22, #PN_SIZE
    add w21, w21, #1
    cmp w21, #4
    b.ne 3b
9:  LEAVE

; ---------------------------------------------------------------------------------------------------
; Rules on a block
; ---------------------------------------------------------------------------------------------------

; sf_noise(x0 = SF*, x20 = SW*, w1 slot, w2 = 3D) -> d0
sf_noise:
    add x9, x20, #SW_SLOT
    add x9, x9, x1, lsl #4
    ldp w10, w11, [x20, #SW_COL]
    cmp w2, #0
    csel w10, w10, w11, eq
    ldr w11, [x9, #8]
    cmp w10, w11
    b.ne 1f
    ldr d0, [x9]
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x9, [sp, #16]
    str w10, [x9, #8]
    add x0, x0, x1, lsl #3
    ldr x0, [x0, #SF_SLOTS]
    ldp w10, w11, [x20, #SW_BX]
    scvtf d0, w10
    scvtf d2, w11
    movi d1, #0
    cbz w2, 2f
    ldr w10, [x20, #SW_Y]
    scvtf d1, w10
2:  bl _ns_get3
    fcvt d0, s0
    ldr x9, [sp, #16]
    str d0, [x9]
    ldp x29, x30, [sp], #32
    ret

; sf_apply(x19 = WT*, x20 = SW*) -> w0 state or -1, w1 BF_*: the rule's result for the block SW describes
.macro HANDLER op
    .long Lro_\op - Lro_table
.endm
sf_apply:
    mov w9, #-1
    str w9, [x20, #SW_BIOME]
sf_apply_in:                        ; with the biome already in SW_BIOME
    stp x29, x30, [sp, #-96]!
    mov x29, sp
    stp x21, x22, [sp, #16]
    stp x23, x24, [sp, #32]
    ldr x22, [x19, #WT_WG]
    ldr x22, [x22, #WG_SURF]
    ldr x23, [x22, #SF_PROG]
    ldr w9, [x20, #SW_BLK]
    add w9, w9, #1
    str w9, [x20, #SW_BLK]
    adrp x24, Lro_table@PAGE
    add x24, x24, Lro_table@PAGEOFF
    mov x21, x23
.macro DISPATCH
    ldrb w9, [x21, #RI_OP]
    ldrsw x9, [x24, x9, lsl #2]
    add x9, x9, x24
    br x9
.endm
    DISPATCH
; w8 = outcome of the test
Lro_test:
    ldrb w9, [x21, #RI_NOT]
    ldr w10, [x21, #RI_ELSE]
    add x11, x21, #RI_SIZE
    add x10, x23, x10
    cmp w8, w9
    csel x21, x11, x10, ne
    DISPATCH
Lro_next:
    add x21, x21, #RI_SIZE
    DISPATCH
Lro_ret:
    ldp w0, w1, [x21, #RI_A]
Lro_out:
    ldp x21, x22, [sp, #16]
    ldp x23, x24, [sp, #32]
    ldp x29, x30, [sp], #96
    ret
Lro_end:
    mov w0, #-1
    mov w1, #0
    b Lro_out
Lro_bands:
    ldp w10, w11, [x20, #SW_BX]
    scvtf d0, w10
    movi d1, #0
    scvtf d2, w11
    ldr x0, [x22, #SF_CLAYN]
    bl _ns_get3
    fmov s1, #4.0
    fmul s0, s0, s1
    fcvt d0, s0
    fmov d1, #0.5
    fadd d0, d0, d1
    fcvtms w9, d0
    ldr w10, [x20, #SW_Y]
    add w9, w9, w10
    add w9, w9, #192
    mov w10, #192
    sdiv w11, w9, w10
    msub w9, w11, w10, w9
    add x10, x22, #SF_BANDS
    ldr w0, [x10, w9, sxtw #2]
    mov w1, #0
    b Lro_out
Lro_hole:
    ldr w9, [x20, #SW_DEPTH]
    cmp w9, #0
    cset w8, le
    b Lro_test
Lro_steep:
    ldp w9, w10, [x20, #SW_GX]
    cmn w9, #4
    cset w8, le
    cmp w10, #4
    csinc w8, w8, wzr, lt
    b Lro_test
Lro_biome:
    ldr w0, [x20, #SW_BIOME]
    tbz w0, #31, 1f
    ldp w1, w3, [x20, #SW_BX]
    ldr w2, [x20, #SW_Y]
    mov x0, x19
    bl _cl_at
    str w0, [x20, #SW_BIOME]
1:  lsr w9, w0, #6
    add x9, x21, x9, lsl #3
    ldr x9, [x9, #RI_A]
    lsr x9, x9, x0
    and w8, w9, #1
    b Lro_test
Lro_noise:
    ldp w1, w2, [x21, #RI_A]
    mov x0, x22
    bl sf_noise
    ldp d1, d2, [x21, #RI_A + 8]
    fcmp d0, d1
    cset w8, ge
    fcmp d0, d2
    csel w8, w8, wzr, ls
    b Lro_test
Lro_yabove:
    ldp w9, w10, [x21, #RI_A]
    ldr w11, [x21, #RI_A + 8]
    ldp w12, w13, [x20, #SW_Y]
    ldr w14, [x20, #SW_DEPTH]
    madd w9, w10, w14, w9
    cmp w11, #0
    csel w13, w13, wzr, ne
    add w12, w12, w13
    cmp w12, w9
    cset w8, ge
    b Lro_test
Lro_water:
    ldr w15, [x20, #SW_WATER]
    mov w8, #1
    mov w16, #0x80000000
    cmp w15, w16
    b.eq Lro_test
    ldp w9, w10, [x21, #RI_A]
    ldr w11, [x21, #RI_A + 8]
    ldp w12, w13, [x20, #SW_Y]
    ldr w14, [x20, #SW_DEPTH]
    madd w9, w10, w14, w9
    add w9, w9, w15
    cmp w11, #0
    csel w13, w13, wzr, ne
    add w12, w12, w13
    cmp w12, w9
    cset w8, ge
    b Lro_test
Lro_stone:
    ldp w9, w10, [x21, #RI_A]
    ldp w11, w12, [x21, #RI_A + 8]
    ldp w13, w14, [x20, #SW_ABOVE]
    cmp w12, #0
    csel w13, w14, w13, ne
    add w9, w9, #1
    ldr w14, [x20, #SW_DEPTH]
    cmp w10, #0
    csel w14, w14, wzr, ne
    add w9, w9, w14
    cbz w11, 2f
    ; most blocks are too deep or shallow for any secondary depth: the noise is in -2..2, sampled only if needed
    stp w9, w13, [sp, #48]
    mov x0, x22
    mov w1, #1
    mov w2, #0
    bl sf_noise
    ldp w9, w13, [sp, #48]
    ldr w11, [x21, #RI_A + 8]
    fmov d1, #1.0
    fmov d2, #2.0
    fadd d0, d0, d1
    fdiv d0, d0, d2
    scvtf d1, w11
    fmul d0, d0, d1
    fcvtzs w11, d0
    add w9, w9, w11
2:  cmp w13, w9
    cset w8, le
    b Lro_test
Lro_grad:
    ldp w9, w10, [x21, #RI_A]
    ldr w11, [x20, #SW_Y]
    mov w8, #1
    cmp w11, w9
    b.le Lro_test
    mov w8, #0
    cmp w11, w10
    b.ge Lro_test
    ; 1 + (y - low) / (high - low) * (0 - 1)
    scvtf d0, w11
    scvtf d1, w9
    scvtf d2, w10
    fsub d0, d0, d1
    fsub d2, d2, d1
    fdiv d0, d0, d2
    fneg d0, d0
    fmov d1, #1.0
    fadd d0, d1, d0
    str d0, [sp, #88]
    ldr x1, [x21, #RI_A + 8]
    ldp w2, w4, [x20, #SW_BX]
    mov w3, w11
    sub sp, sp, #GR_SIZE
    mov x0, sp
    bl _pr_at
    mov x0, sp
    bl _gr_float
    add sp, sp, #GR_SIZE
    fcvt d0, s0
    ldr d1, [sp, #88]
    fcmp d0, d1
    cset w8, mi
    b Lro_test
Lro_prelim:
    ldr w9, [x20, #SW_MIN]
    ldr w10, [x20, #SW_Y]
    cmp w10, w9
    cset w8, ge
    b Lro_test
Lro_ore:
    ldr w9, [x21, #RI_A]
    add x10, x20, #SW_ORES
    add x10, x10, x9, lsl #5
    ldr w11, [x10, #16]
    cbz w11, Lro_next               ; no ore in this chunk
    add x9, x22, x9, lsl #6
    add x9, x9, #SF_ORES
    ldr w11, [x20, #SW_Y]
    ldp w12, w13, [x9, #OR_LOW]
    cmp w11, w12
    ccmp w11, w13, #0, ge
    b.gt Lro_next
    cmp w11, w12
    b.lt Lro_next
    ldp w12, w13, [x9, #OR_BASE]
    ldr w14, [x20, #SW_XZ]
    sub w11, w11, w12
    madd w11, w14, w13, w11
    ldp x12, x13, [x10]
    ldr s0, [x12, x11, lsl #2]
    fcmp s0, #0.0
    b.ls Lro_next
    ldr s1, [x13, x11, lsl #2]
    stp s0, s1, [sp, #48]
    str x9, [sp, #56]
    sub sp, sp, #GR_SIZE
    mov x0, sp
    add x1, x22, #SF_ORERND
    ldp w2, w4, [x20, #SW_BX]
    ldr w3, [x20, #SW_Y]
    bl _pr_at
    mov x0, sp
    bl _gr_float
    ldr s1, [sp, #GR_SIZE + 48]
    fcmp s0, s1
    b.gt 4f
    mov x0, sp
    bl _gr_float
    ldr s1, [sp, #GR_SIZE + 52]
    fcmp s0, s1
    b.pl 3f
    ldr x9, [sp, #GR_SIZE + 56]
    ldr x0, [x19, #WT_SC]
    ldr w1, [x9, #OR_GAP]
    ldp w2, w4, [x20, #SW_BX]
    ldr w3, [x20, #SW_Y]
    bl _den_value
    fcmp s0, #0.0
    b.pl 3f
    mov x0, sp
    bl _gr_float
    ldr x9, [sp, #GR_SIZE + 56]
    ldr s1, [x9, #OR_CHANCE]
    ldp w0, w2, [x9, #OR_ORE]
    ldp w1, w3, [x9, #OR_FORE]
    fcmp s0, s1
    csel w0, w2, w0, mi
    csel w1, w3, w1, mi
    add sp, sp, #GR_SIZE
    b Lro_out
3:  ldr x9, [sp, #GR_SIZE + 56]
    ldr w0, [x9, #OR_FILLER]
    ldr w1, [x9, #OR_FFILL]
    add sp, sp, #GR_SIZE
    b Lro_out
4:  add sp, sp, #GR_SIZE
    b Lro_next
.p2align 2
Lro_table:
    HANDLER ret
    HANDLER bands
    HANDLER ore
    HANDLER hole
    HANDLER steep
    HANDLER biome
    HANDLER noise
    HANDLER yabove
    HANDLER water
    HANDLER stone
    HANDLER grad
    HANDLER prelim
    HANDLER end

; ---------------------------------------------------------------------------------------------------
; Extensions
; ---------------------------------------------------------------------------------------------------

; ext_noise(x22 = SF*, w1 number, d8 x, d9 z, d0 scale) -> s0
ext_noise:
    add x0, x22, x1, lsl #3
    ldr x0, [x0, #SF_EXT]
    fmul d2, d9, d0
    fmul d0, d8, d0
    movi d1, #0
    b _ns_get3

; ext_shape(x22 = SF*, w1 first noise, d0 pillar scale, w2 = 0 badlands, 1 iceberg, x20 = SW) -> d0 amplitude
; min(|surface * 8.25|, pillar * 15), x and z in d8 and d9
ext_shape:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x1, [sp, #16]
    str d0, [sp, #24]
    ldp w9, w10, [x20, #SW_BX]
    scvtf d8, w9
    scvtf d9, w10
    fmov d0, #1.0
    bl ext_noise
    fcvt d0, s0
    ADR x9, Lsf_c
    ldr d1, [x9, #LC_825]
    fmul d0, d0, d1
    fabs d0, d0
    str d0, [sp, #32]
    ldr x1, [sp, #16]
    add w1, w1, #1
    ldr d0, [sp, #24]
    bl ext_noise
    fmov s1, #15.0
    fmul s0, s0, s1
    fcvt d1, s0
    ldr d0, [sp, #32]
    fcmp d0, d1
    fcsel d0, d0, d1, ls
    ldp x29, x30, [sp], #48
    ret

; ext_badlands(x19 = WT*, x20 = SW*, x0 cells, w1 top cell) -> w0 new top cell: eroded_badlands_column
ext_badlands:
    ENTER
    mov x23, x0
    mov w24, w1
    ldr x25, [x19, #WT_WG]
    ldr x22, [x25, #WG_SURF]
    ADR x9, Lsf_c
    ldr d0, [x9, #LC_02]
    mov w1, #0
    bl ext_shape
    fcmp d0, #0.0
    b.ls 9f
    fmov d10, d0
    ADR x9, Lsf_c
    ldr d0, [x9, #LC_075]
    mov w1, #2
    bl ext_noise
    fcvt d0, s0
    fmov d1, #1.5
    fmul d0, d0, d1
    fabs d0, d0                     ; roof
    mov w9, #50
    scvtf d1, w9
    fmul d0, d0, d1
    frintp d0, d0
    fmov d1, #24.0
    fadd d0, d0, d1
    fmul d1, d10, d10
    fmov d2, #2.5
    fmul d1, d1, d2
    fcmp d1, d0
    fcsel d0, d1, d0, ls
    mov w9, #64
    scvtf d1, w9
    fadd d0, d1, d0
    fcvtms w26, d0
    ldp w9, w10, [x25, #WG_MINY]
    sub w26, w26, w9                ; as a cell
    sub w10, w10, #1
    cmp w26, w10
    csel w26, w26, w10, lt
    add w9, w24, #1
    cmp w9, w26
    b.gt 9f
    ldr w10, [x25, #WG_WATER]
    ldr w11, [x25, #WG_AIR]
    mov w12, #ROCK
    mov w9, w26
1:  tbnz w9, #31, 2f
    ldrh w13, [x23, w9, uxtw #1]
    cmp w13, w12
    b.eq 2f
    and w13, w13, #0x7fff
    cmp w13, w10
    b.eq 9f
    sub w9, w9, #1
    b 1b
2:  mov w9, w26
3:  tbnz w9, #31, 9f
    ldrh w13, [x23, w9, uxtw #1]
    cmp w13, w11
    b.ne 9f
    strh w12, [x23, w9, uxtw #1]
    cmp w9, w24
    csel w24, w9, w24, gt
    sub w9, w9, #1
    b 3b
9:  mov w0, w24
    LEAVE

; ext_melts(x22 = SF*, w1 = 0 frozen or 1 deep frozen ocean, x20 = SW) -> w0: warm enough at the sea's surface to
; melt icebergs slightly. x, z in d8, d9.
ext_melts:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp d10, d11, [sp, #16]
    str x21, [sp, #32]
    add x9, x22, x1, lsl #2
    ldr s0, [x9, #SF_MELT]
    str s0, [sp, #40]
    ldr w10, [x9, #SF_FMOD]
    cbz w10, 3f
    ; TemperatureModifier::Frozen
    ADR x9, Lsf_c
    ldr d0, [x9, #LC_005]
    fmul d10, d8, d0
    fmul d11, d9, d0
    str wzr, [sp, #44]
    mov w21, #0
1:  add x9, x22, x21, lsl #3
    ldr x0, [x9, #SF_TEMPN]
    mov w10, #1
    lsl w10, w10, w21
    scvtf d3, w10
    fmov d2, #1.0
    fdiv d3, d2, d3                 ; frequency 1, 1/2, 1/4
    fmul d0, d10, d3
    fmul d1, d11, d3
    bl _simplex_get2
    fcvt s0, d0
    mov w10, #1
    lsl w10, w10, w21
    scvtf s1, w10
    fmov s2, #7.0
    fdiv s1, s1, s2                 ; amplitude 1/7, 2/7, 4/7
    fmul s0, s1, s0
    ldr s1, [sp, #44]
    fadd s0, s1, s0
    str s0, [sp, #44]
    add w21, w21, #1
    cmp w21, #3
    b.ne 1b
    fmov s1, #7.0
    fmul s0, s0, s1
    fcvt d10, s0
    ldr x0, [x22, #SF_TEMPN + 24]
    ADR x9, Lsf_c
    ldr d2, [x9, #LC_02]
    fmul d0, d8, d2
    fmul d1, d9, d2
    bl _simplex_get2
    fcvt s0, d0
    fcvt d0, s0
    fadd d0, d10, d0
    ADR x9, Lsf_c
    ldr d1, [x9, #LC_03]
    fcmp d0, d1
    b.pl 3f
    ldr d2, [x9, #LC_009]
    fmul d0, d8, d2
    fmul d1, d9, d2
    ldr x0, [x22, #SF_TEMPN + 24]
    bl _simplex_get2
    fcvt s0, d0
    fcvt d0, s0
    ADR x9, Lsf_c
    ldr d1, [x9, #LC_08]
    fcmp d0, d1
    b.pl 3f
    MOV32 w9, 0x3e4ccccd            ; 0.2
    str w9, [sp, #40]
3:  ldr s0, [sp, #40]
    MOV32 w9, 0x3dcccccd            ; 0.1
    fmov s1, w9
    fcmp s0, s1
    cset w0, gt
    ldp d10, d11, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #64
    ret

; ext_iceberg(x19 = WT*, x20 = SW*, x0 bottom block of the column, w1 deep, w2 top cell + 1, x3 its mask byte or
; NULL, w4 mask bit): frozen_ocean_with_melt
ext_iceberg:
    ENTER 64
    mov x23, x0
    mov w24, w1
    mov w25, w2
    mov x27, x3
    mov w28, w4
    ldr x26, [x19, #WT_WG]
    ldr x22, [x26, #WG_SURF]
    ADR x9, Lsf_c
    ldr d0, [x9, #LC_128]
    mov w1, #3
    bl ext_shape
    ADR x9, Lsf_c
    ldr d1, [x9, #LC_18]
    fcmp d0, d1
    b.ls 9f
    fmov d10, d0
    ldr d0, [x9, #LC_117]
    mov w1, #5
    bl ext_noise
    fcvt d0, s0
    fmov d1, #1.5
    fmul d0, d0, d1
    fabs d0, d0
    mov w9, #40
    scvtf d1, w9
    fmul d0, d0, d1
    frintp d0, d0
    fmov d1, #14.0
    fadd d0, d0, d1
    fmul d1, d10, d10
    ADR x9, Lsf_c
    ldr d2, [x9, #LC_12]
    fmul d1, d1, d2
    fcmp d1, d0
    fcsel d10, d1, d0, ls           ; height
    mov w1, w24
    bl ext_melts
    fmov d2, #2.0
    cbz w0, 1f
    fsub d10, d10, d2
1:  fcmp d10, d2
    b.ls 9f
    ldr w9, [x26, #WG_SEA]
    scvtf d0, w9
    fsub d1, d0, d10
    fmov d2, #7.0
    fsub d1, d1, d2
    fcvtzs w10, d1                  ; bottom
    fadd d1, d10, d0
    fcvtzs w11, d1                  ; top
    stp w10, w11, [sp, #48]
    mov x0, sp
    add x1, x26, #WG_ROOT
    ldp w2, w4, [x20, #SW_BX]
    mov w3, #0
    bl _pr_at
    mov x0, sp
    mov w1, #4
    bl _gr_bound
    add w21, w0, #2                 ; snow limit
    mov x0, sp
    mov w1, #10
    bl _gr_bound
    ldr w9, [x26, #WG_SEA]
    add w24, w9, w0
    add w24, w24, #18               ; snow height
    ldr w9, [x26, #WG_MINY]
    add w25, w25, w9
    ldr w10, [sp, #52]
    add w10, w10, #1
    cmp w25, w10
    csel w25, w25, w10, gt          ; y
    ADR x9, Lsf_c
    ldp d11, d12, [x9, #LC_001]
    mov w9, #0
    str w9, [sp, #56]               ; snow blocks
2:  ldr w9, [x20, #SW_MIN]
    ldr w10, [x26, #WG_DMINY]
    cmp w9, w10
    csel w9, w9, w10, gt
    cmp w25, w9
    b.lt 9f
    ldr w11, [x26, #WG_DHEIGHT]
    sub w9, w25, w10
    cmp w9, w11
    ldr w12, [x26, #WG_AIR]
    b.hs 3f
    lsl w9, w9, #9
    ldrh w12, [x23, x9]
3:  mov w22, w12
    ldr w10, [x26, #WG_AIR]
    cmp w12, w10
    b.ne 4f
    ldr w10, [sp, #52]
    cmp w25, w10
    b.ge 6f
    mov x0, sp
    bl _gr_double
    fcmp d0, d11
    b.gt 5f
    b 6f
4:  ldr w10, [x26, #WG_WATER]
    cmp w12, w10
    b.ne 6f
    ldr w10, [sp, #48]
    ldr w11, [x26, #WG_SEA]
    cmp w25, w10
    b.le 6f
    cmp w25, w11
    b.ge 6f
    mov x0, sp
    bl _gr_double
    fcmp d0, d12
    b.le 6f
5:  ; fill
    ldr x9, [x26, #WG_SURF]
    ldp w10, w11, [x9, #SF_ICE]
    ldr w12, [sp, #56]
    cmp w12, w21
    b.gt 51f
    cmp w25, w24
    b.le 51f
    add w12, w12, #1
    str w12, [sp, #56]
    mov w10, w11
51: ldr w11, [x26, #WG_DMINY]
    sub w9, w25, w11
    ldr w11, [x26, #WG_DHEIGHT]
    cmp w9, w11
    b.hs 6f
    cbz x27, 52f
    lsl w11, w9, #5
    ldrb w11, [x27, x11]
    tst w11, w28
    b.ne 6f                         ; carved
52: lsl w9, w9, #9
    strh w10, [x23, x9]
6:  sub w25, w25, #1
    b 2b
9:  LEAVE

; ---------------------------------------------------------------------------------------------------
; Chunk
; ---------------------------------------------------------------------------------------------------

; sw_get(WT*) -> x0 SW*, made on first use
sw_get:
    ldr x9, [x0, #WT_SURF]
    cbz x9, 1f
    mov x0, x9
    ret
1:  stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0
    ldr x20, [x0, #WT_WG]
    mov w0, #1
    mov w1, #SW_SIZE
    bl _wa_calloc
    cbz x0, Lsf_oom
    mov x21, x0
    str x0, [x19, #WT_SURF]
    ldr w9, [x20, #WG_HEIGHT]
    lsl w0, w9, #9
    add w0, w0, #64
    bl _wa_malloc
    cbz x0, Lsf_oom
    str x0, [x21, #SW_CELLS]
    mov w0, #3*1024 + 64
    bl _wa_malloc
    cbz x0, Lsf_oom
    str x0, [x21, #SW_PLANE]
    add x9, x0, #1024 + 16
    str x9, [x21, #SW_SNOISE]
    add x9, x9, #1024 + 16
    str x9, [x21, #SW_TOPS]
    ldr x22, [x20, #WG_SURF]
    ldr w20, [x22, #SF_NORE]
    add x22, x22, #SF_ORES
    add x19, x21, #SW_ORES
2:  cbz w20, 3f
    ldr w9, [x22, #OR_ROWS]
    lsl w0, w9, #11
    add w0, w0, #32
    bl _wa_malloc
    cbz x0, Lsf_oom
    ldr w9, [x22, #OR_ROWS]
    add x9, x0, x9, lsl #10
    add x9, x9, #16
    stp x0, x9, [x19]
    add x22, x22, #OR_SIZE
    add x19, x19, #32
    sub w20, w20, #1
    b 2b
3:  mov x0, x21
    ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; sf_cells(x19 = WT*, x20 = SW*): rock, fluid or air of every cell, and each column's highest that is not air
sf_cells:
    ENTER
    ldr x21, [x19, #WT_WG]
    ldr w22, [x21, #WG_HEIGHT]
    ldr x23, [x19, #WT_DENS]
    ldr x24, [x20, #SW_CELLS]
    ; from this row up, what is not rock is air
    ldr w9, [x21, #WG_SEA]
    ldr w10, [x21, #WG_LAVAY]
    cmp w9, w10
    csel w9, w9, w10, gt
    ldr w10, [x21, #WG_HASAQ]
    cbz w10, 1f
    ldr w10, [x19, #WT_SKIP]
    add w10, w10, #1
    cmp w9, w10
    csel w9, w9, w10, gt
1:  ldr w10, [x21, #WG_MINY]
    sub w9, w9, w10
    add w9, w9, #7
    and w9, w9, #~7
    cmp w9, #0
    csel w9, w9, wzr, gt
    cmp w9, w22
    csel w28, w9, w22, lt
    mov w25, #0                     ; x*16 + z
2:  mov w26, #0
3:  cmp w26, w28
    b.eq 7f
    add x9, x23, x26, lsl #2
    ldp q0, q1, [x9]
    fcmgt v2.4s, v0.4s, #0.0
    fcmgt v3.4s, v1.4s, #0.0
    uzp1 v2.8h, v2.8h, v3.8h
    add x27, x24, x26, lsl #1
    str q2, [x27]                   ; ROCK is all ones
    uminv h3, v2.8h
    fmov w9, s3
    cbnz w9, 6f
4:  ldrh w9, [x27]
    cbnz w9, 5f
    ldr s0, [x23, x26, lsl #2]
    fcvt d0, s0
    mov x0, x19
    ldp w1, w3, [x19, #WT_CX]
    lsr w9, w25, #4
    add w1, w9, w1, lsl #4
    and w9, w25, #15
    add w3, w9, w3, lsl #4
    ldr w2, [x21, #WG_MINY]
    add w2, w2, w26
    bl _aq_at
    ldr w9, [x21, #WG_AIR]          ; the aquifer may ask for an update where it leaves air: only fluids get one
    cmp w0, w9
    csel w1, wzr, w1, eq
    bfi w0, w1, #15, #1             ; rock has no update and is -1
    cmp w0, #0
    mov w9, #ROCK
    csel w0, w9, w0, lt
    strh w0, [x27]
5:  add x27, x27, #2
    add w26, w26, #1
    tst w26, #7
    b.ne 4b
    b 3b
6:  add w26, w26, #8
    b 3b
7:  ldr w9, [x21, #WG_AIR]
    dup v4.8h, w9
8:  cmp w26, w22
    b.hs 9f
    add x9, x23, x26, lsl #2
    ldp q0, q1, [x9]
    fcmgt v2.4s, v0.4s, #0.0
    fcmgt v3.4s, v1.4s, #0.0
    uzp1 v2.8h, v2.8h, v3.8h
    bic v3.16b, v4.16b, v2.16b
    orr v2.16b, v2.16b, v3.16b
    add x9, x24, x26, lsl #1
    str q2, [x9]
    add w26, w26, #8
    b 8b
9:  ; the top
    mov w9, w22
10: cbz w9, 12f
    sub w9, w9, #8
    add x10, x24, x9, lsl #1
    ldr q0, [x10]
    cmeq v0.8h, v0.8h, v4.8h
    uminv h1, v0.8h
    fmov w10, s1
    cbnz w10, 10b
    add w9, w9, #7
    ldr w11, [x21, #WG_AIR]
11: ldrh w10, [x24, x9, lsl #1]
    cmp w10, w11
    b.ne 13f
    sub w9, w9, #1
    b 11b
12: mov w9, #-1
13: ldr x10, [x20, #SW_TOPS]
    str w9, [x10, x25, lsl #2]
    add x23, x23, x22, lsl #2
    add x24, x24, x22, lsl #1
    add w25, w25, #1
    cmp w25, #256
    b.ne 2b
    LEAVE

; sf_prepare(x19 = WT*, x20 = SW*): the chunk's bulk samples for the rules
sf_prepare:
    ENTER 64
    ldr x21, [x19, #WT_WG]
    ldr x22, [x21, #WG_SURF]
    mov w9, #16
    mov w10, #1
    stp w9, w10, [sp, #VOL_SX]
    ldp w11, w12, [x19, #WT_CX]
    lsl w11, w11, #4
    lsl w12, w12, #4
    stp w9, w11, [sp, #VOL_SZ]
    stp wzr, w12, [sp, #VOL_MY]
    stp w10, w10, [sp, #VOL_DX]
    str w10, [sp, #VOL_DZ]
    ldr x0, [x19, #WT_SC]
    ldr w1, [x21, #WG_NODES + 4*RF_SURFACE]
    mov x2, sp
    ldr x3, [x20, #SW_PLANE]
    bl _den_volume
    ldr x0, [x20, #SW_SNOISE]
    mov x1, #1024
    bl _bzero
    ldr x0, [x22, #SF_SURFN]
    ldr x1, [x20, #SW_SNOISE]
    mov x2, sp
    fmov d0, #1.0
    fmov d1, #1.0
    fmov s2, #1.0
    bl _ns_vol
    ldr w23, [x22, #SF_NORE]
    add x24, x22, #SF_ORES
    add x25, x20, #SW_ORES
1:  cbz w23, 9f
    ldp w9, w10, [x24, #OR_BASE]
    str w10, [sp, #VOL_SY]
    str w9, [sp, #VOL_MY]
    lsl w26, w10, #8
    ldr x0, [x19, #WT_SC]
    ldr w1, [x24, #OR_DENS]
    mov x2, sp
    ldr x3, [x25]
    bl _den_volume
    ldr x9, [x25]
    movi v0.4s, #0
2:  ldr q1, [x9], #16
    fcmgt v1.4s, v1.4s, #0.0
    orr v0.16b, v0.16b, v1.16b
    subs w26, w26, #4
    b.gt 2b
    umaxv s0, v0.4s
    fmov w9, s0
    str w9, [x25, #16]
    cbz w9, 3f
    ldr x0, [x19, #WT_SC]
    ldr w1, [x24, #OR_RICH]
    mov x2, sp
    ldr x3, [x25, #8]
    bl _den_volume
3:  add x24, x24, #OR_SIZE
    add x25, x25, #32
    sub w23, w23, #1
    b 1b
9:  LEAVE

; _sf_chunk(WT*, u16 *blocks, const u8 *mask or NULL, u8 *marks): the blocks of the worker's chunk over the height
; of the dimension, index (y - bottom)*256 + z*16 + x (ChunkTerrainBuilder.fillChunk). mask: bit per block, same
; index, to carve away. marks: bit per block, set where a fluid needs an update once the chunk is in the world.
; Both have height*32 bytes. After _wt_begin and _cm_begin.
.set SC_MASK, 0
.set SC_MARKS, 8
.set SC_OUT, 16
.set SC_BIT, 24         ; u32 of the column in a row of the mask
.set SC_TOPB, 28        ; u32 top cell + 1 before the extensions
.set SC_CBIO, 32        ; i32 biome above the column
.set SC_RES, 36         ; i32 result of the rule
.set SC_RFL, 40         ; u32
.set SC_SHIFT, 44       ; i32 rows between the bottoms of the noise and the dimension
.set SC_MCOL, 48        ; marks of the column
; w0 = 1 when the cell in w23 is carved; x28 = mask of the column or NULL. Clobbers w9, w10.
.macro CARVED
    mov w0, #0
    cbz x28, 31f
    ldr w9, [sp, #SC_SHIFT]
    add w9, w9, w23
    lsl w9, w9, #5
    ldrb w9, [x28, x9]
    ldr w10, [sp, #SC_BIT]
    tst w9, w10
    cset w0, ne
31:
.endm
; block of the cell in w23 = w. Clobbers w10.
.macro PUT w
    ldr w10, [sp, #SC_SHIFT]
    add w10, w10, w23
    lsl w10, w10, #9
    strh \w, [x21, x10]
.endm
; notes that the cell in w23 needs a fluid update. Clobbers x9-x12.
.macro MARK
    ldr w10, [sp, #SC_SHIFT]
    add w10, w10, w23
    lsl w10, w10, #5
    ldr x9, [sp, #SC_MCOL]
    ldrb w11, [x9, x10]
    ldr w12, [sp, #SC_BIT]
    orr w11, w11, w12
    strb w11, [x9, x10]
.endm
FN _sf_chunk
    ENTER 64
    mov x19, x0
    stp x2, x3, [sp, #SC_MASK]
    str x1, [sp, #SC_OUT]
    bl sw_get
    mov x20, x0
    ldr x21, [x19, #WT_WG]
    ldr w9, [x21, #WG_AIR]
    dup v0.8h, w9
    ldr w10, [x21, #WG_DHEIGHT]
    lsl w11, w10, #9
    ldr x9, [sp, #SC_OUT]
1:  stp q0, q0, [x9], #32
    subs w11, w11, #32
    b.ne 1b
    lsl w1, w10, #5
    ldr x0, [sp, #SC_MARKS]
    bl _bzero
    ldr w9, [x21, #WG_MINY]
    ldr w10, [x21, #WG_DMINY]
    sub w9, w9, w10
    str w9, [sp, #SC_SHIFT]
    bl sf_cells
    bl sf_prepare
    mov w22, #0                     ; x*16 + z
Lsk_column:
    ; the column
    lsr w9, w22, #4                 ; x
    and w10, w22, #15               ; z
    str w22, [x20, #SW_XZ]
    ldp w11, w12, [x19, #WT_CX]
    add w11, w9, w11, lsl #4
    add w12, w10, w12, lsl #4
    stp w11, w12, [x20, #SW_BX]
    ldr x13, [x20, #SW_TOPS]
    cmp w9, #15
    add w14, w22, #16
    csel w14, w14, w22, lo
    subs w15, w22, #16
    csel w15, w15, w22, hs
    ldr w14, [x13, x14, lsl #2]
    ldr w15, [x13, x15, lsl #2]
    sub w14, w14, w15
    cmp w10, #15
    cinc w15, w22, lo
    cmp w10, #0
    cset w16, ne
    sub w16, w22, w16
    ldr w15, [x13, x15, lsl #2]
    ldr w16, [x13, x16, lsl #2]
    sub w15, w15, w16
    stp w14, w15, [x20, #SW_GX]
    ldr w23, [x13, x22, lsl #2]     ; top cell
    add w14, w9, w10, lsl #4
    ldr x15, [sp, #SC_OUT]
    add x21, x15, x14, lsl #1       ; bottom block of the column
    lsr w15, w14, #3
    and w14, w14, #7
    mov w16, #1
    lsl w16, w16, w14
    str w16, [sp, #SC_BIT]
    ldp x28, x16, [sp, #SC_MASK]
    add x16, x16, x15
    str x16, [sp, #SC_MCOL]
    cbz x28, 1f
    add x28, x28, x15
1:  ; surface depth
    ldr x9, [x19, #WT_WG]
    sub sp, sp, #GR_SIZE
    mov x0, sp
    add x1, x9, #WG_ROOT
    ldp w2, w4, [x20, #SW_BX]
    mov w3, #0
    bl _pr_at
    mov x0, sp
    bl _gr_double
    add sp, sp, #GR_SIZE
    fmov d1, #0.25
    fmul d0, d0, d1
    ldr x9, [x20, #SW_SNOISE]
    ldr s1, [x9, x22, lsl #2]
    fcvt d1, s1
    ldr w10, [x20, #SW_COL]
    add w10, w10, #1
    str w10, [x20, #SW_COL]
    str d1, [x20, #SW_SLOT]         ; the rules read this noise too
    str w10, [x20, #SW_SLOT + 8]
    ADR x9, Lsf_c
    ldr d2, [x9, #LC_275]
    fmul d1, d1, d2
    fmov d2, #3.0
    fadd d1, d1, d2
    fadd d0, d1, d0
    fcvtzs w9, d0
    str w9, [x20, #SW_DEPTH]
    ldr x10, [x20, #SW_PLANE]
    ldr s0, [x10, x22, lsl #2]
    fcvtms w10, s0
    add w9, w9, w10
    sub w9, w9, #8
    str w9, [x20, #SW_MIN]
    ; extensions by the biome above the column
    ldr x9, [x19, #WT_WG]
    ldr w10, [x9, #WG_HEIGHT]
    ldr x11, [x20, #SW_CELLS]
    mul w10, w10, w22
    add x26, x11, x10, lsl #1       ; cells of the column
    add w10, w23, #1
    str w10, [sp, #SC_TOPB]
    mov w0, #-1
    ldr w11, [x9, #WG_DIM]
    cbnz w11, 2f
    ldr w11, [x9, #WG_MINY]
    add w2, w10, w11
    ldp w1, w3, [x20, #SW_BX]
    mov x0, x19
    bl _cl_at
2:  str w0, [sp, #SC_CBIO]
    ldr x9, [x19, #WT_WG]
    ldr x9, [x9, #WG_SURF]
    ldr w10, [x9, #SF_BADLANDS]
    cmp w0, w10
    b.ne 3f
    tbnz w0, #31, 3f
    mov x0, x26
    mov w1, w23
    bl ext_badlands
    mov w23, w0
3:  mov w24, #0                     ; rock above
    mov w25, #0x7fffffff            ; lowest cell of the current rock
    mov w27, #0                     ; a carved surface waits for its next block
    mov w9, #0x80000000
    str w9, [x20, #SW_WATER]
    tbnz w23, #31, Lsk_walked
Lsk_cell:
    ldrh w9, [x26, w23, uxtw #1]
    mov w10, #ROCK
    cmp w9, w10
    b.eq Lsk_rock
    ldr x10, [x19, #WT_WG]
    ldr w11, [x10, #WG_AIR]
    cmp w9, w11
    b.ne 4f
    mov w24, #0
    mov w9, #0x80000000
    str w9, [x20, #SW_WATER]
    cbz w27, Lsk_next
    CARVED
    mov w27, w0
    b Lsk_next
4:  ; fluid
    ldr w11, [x20, #SW_WATER]
    mov w12, #0x80000000
    cmp w11, w12
    b.ne 5f
    ldr w11, [x10, #WG_MINY]
    add w11, w11, w23
    add w11, w11, #1
    str w11, [x20, #SW_WATER]
5:  and w11, w9, #0x7fff
    PUT w11
    tbz w9, #15, 6f
    MARK
6:  cbz w27, Lsk_next
    CARVED
    mov w27, w0
    b Lsk_next
Lsk_rock:
    cmp w23, w25
    b.gt 8f
    ; down to the end of this rock
    mov w25, w23
    mov w10, #ROCK
7:  sub w11, w25, #8
    tbnz w11, #31, 71f
    add x12, x26, w11, uxtw #1
    ldr q0, [x12]
    uminv h0, v0.8h
    fmov w12, s0
    cmp w12, w10
    b.ne 71f
    mov w25, w11
    b 7b
71: cbz w25, 72f
    sub w11, w25, #1
    ldrh w12, [x26, w11, uxtw #1]
    cmp w12, w10
    b.ne 8f
    mov w25, w11
    b 71b
72: mov w25, #-32512                ; it reaches the bottom
8:  add w24, w24, #1
    ldr x10, [x19, #WT_WG]
    ldr w10, [x10, #WG_MINY]
    add w10, w10, w23
    sub w11, w23, w25
    add w11, w11, #1
    stp w10, w24, [x20, #SW_Y]
    str w11, [x20, #SW_BELOW]
    bl sf_apply
    stp w0, w1, [sp, #SC_RES]
    cbz x28, 9f
    CARVED
    cbz w0, 9f
    ldr w9, [sp, #SC_RFL]
    tbnz w9, #0, 9f                 ; uncarvable
    ; what fills the hole
    mov x0, x19
    ldp w1, w3, [x20, #SW_BX]
    ldr w2, [x20, #SW_Y]
    movi d0, #0
    bl _aq_at
    tbnz w0, #31, 9f
    cmp w24, #1
    csinc w27, w27, wzr, ne
    ldr x9, [x19, #WT_WG]
    ldr w9, [x9, #WG_AIR]
    cmp w0, w9
    b.eq Lsk_next
    PUT w0
    cbz w1, Lsk_next
    MARK
    b Lsk_next
9:  cbz w27, 10f
    mov w27, #0
    ldr w9, [sp, #SC_RFL]
    tbz w9, #1, 10f                 ; dirt under a carved surface becomes the surface
    mov w9, #1
    str w9, [x20, #SW_ABOVE]
    bl sf_apply
    stp w0, w1, [sp, #SC_RES]
10: ldp w0, w1, [sp, #SC_RES]
    tbnz w0, #31, Lsk_next
    PUT w0
    tbz w1, #2, Lsk_next
    MARK
Lsk_next:
    subs w23, w23, #1
    b.pl Lsk_cell
Lsk_walked:
    ldr w9, [sp, #SC_CBIO]
    tbnz w9, #31, 11f
    ldr x10, [x19, #WT_WG]
    ldr x10, [x10, #WG_SURF]
    ldp w11, w12, [x10, #SF_FROZEN]
    cmp w9, w11
    mov w1, #0
    b.eq 12f
    cmp w9, w12
    mov w1, #1
    b.ne 11f
12: mov x0, x21
    ldr w2, [sp, #SC_TOPB]
    mov x3, x28
    ldr w4, [sp, #SC_BIT]
    bl ext_iceberg
11: add w22, w22, #1
    cmp w22, #256
    b.ne Lsk_column
    LEAVE

; _sf_column(WT*, w1 x, w2 z, i32 out[4]): {surface depth, preliminary surface as f32 bits, state of the terracotta
; band at y 80, 0} and d0 = secondary depth. For tests and structures; a pure function of the position.
FN _sf_column
    ENTER GR_SIZE
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov x22, x3
    ldr x23, [x0, #WT_WG]
    ldr x24, [x23, #WG_SURF]
    mov x0, sp
    add x1, x23, #WG_ROOT
    mov w2, w20
    mov w3, #0
    mov w4, w21
    bl _pr_at
    mov x0, sp
    bl _gr_double
    fmov d1, #0.25
    fmul d8, d0, d1
    ldr x0, [x24, #SF_SURFN]
    scvtf d0, w20
    movi d1, #0
    scvtf d2, w21
    bl _ns_get3
    fcvt d0, s0
    ADR x9, Lsf_c
    ldr d1, [x9, #LC_275]
    fmul d0, d0, d1
    fmov d1, #3.0
    fadd d0, d0, d1
    fadd d0, d0, d8
    fcvtzs w9, d0
    str w9, [x22]
    ldr x0, [x19, #WT_SC]
    ldr w1, [x23, #WG_NODES + 4*RF_SURFACE]
    mov w2, w20
    mov w3, #0
    mov w4, w21
    bl _den_value
    str s0, [x22, #4]
    ldr x0, [x24, #SF_CLAYN]
    scvtf d0, w20
    movi d1, #0
    scvtf d2, w21
    bl _ns_get3
    fmov s1, #4.0
    fmul s0, s0, s1
    fcvt d0, s0
    fmov d1, #0.5
    fadd d0, d0, d1
    fcvtms w9, d0
    add w9, w9, #80 + 192
    mov w10, #192
    sdiv w11, w9, w10
    msub w9, w11, w10, w9
    add x10, x24, #SF_BANDS
    ldr w9, [x10, w9, sxtw #2]
    stp w9, wzr, [x22, #8]
    ldr x0, [x24, #SF_SECN]
    scvtf d0, w20
    movi d1, #0
    scvtf d2, w21
    bl _ns_get3
    fcvt d0, s0
    LEAVE

; _sf_point(WT*, const SP*) -> w0 state: what the rules put on the highest rock of a column that belongs to no chunk, for
; distant terrain (lodgen.s). The caller has the height, the biome, the preliminary level and the surface noise. No slope
; unless given, no ore, no pillars or icebergs. The worker must not be one that _sf_chunk uses.
FN _sf_point
    stp x29, x30, [sp, #-(48 + GR_SIZE)]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0
    mov x21, x1
    bl sw_get
    mov x20, x0
    ldp w9, w10, [x21, #SP_X]
    stp w9, w10, [x20, #SW_BX]
    ldp w9, w10, [x21, #SP_Y]
    str w9, [x20, #SW_Y]
    str w10, [x20, #SW_WATER]
    mov w9, #1
    mov w10, #32
    stp w9, w10, [x20, #SW_ABOVE]
    ldp w9, w10, [x21, #SP_GX]
    stp w9, w10, [x20, #SW_GX]
    ldr w9, [x21, #SP_BIOME]
    str w9, [x20, #SW_BIOME]
    ; surface depth, as in _sf_chunk
    ldr x9, [x19, #WT_WG]
    add x0, sp, #48
    add x1, x9, #WG_ROOT
    ldp w2, w4, [x20, #SW_BX]
    mov w3, #0
    bl _pr_at
    add x0, sp, #48
    bl _gr_double
    fmov d1, #0.25
    fmul d0, d0, d1
    ldr s1, [x21, #SP_NOISE]
    fcvt d1, s1
    ldr w10, [x20, #SW_COL]
    add w10, w10, #1
    str w10, [x20, #SW_COL]
    str d1, [x20, #SW_SLOT]
    str w10, [x20, #SW_SLOT + 8]
    ADR x9, Lsf_c
    ldr d2, [x9, #LC_275]
    fmul d1, d1, d2
    fmov d2, #3.0
    fadd d1, d1, d2
    fadd d0, d1, d0
    fcvtzs w9, d0
    str w9, [x20, #SW_DEPTH]
    ldr s0, [x21, #SP_PRELIM]
    fcvtms w10, s0
    add w9, w9, w10
    sub w9, w9, #8
    str w9, [x20, #SW_MIN]
    bl sf_apply_in
    tbz w0, #31, 1f
    ldr x9, [x19, #WT_WG]           ; no rule: the rock itself
    ldr x9, [x9, #WG_SURF]
    ldr w0, [x9, #SF_STONE]
1:  ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #48 + GR_SIZE
    ret

; _sf_noises(const WG*) -> x0 NS* the surface noise, for whoever samples it in bulk before _sf_point
FN _sf_noises
    ldr x9, [x0, #WG_SURF]
    ldr x0, [x9, #SF_SURFN]
    ret
