; Terrain: height, caves, water, biomes and surface blocks as a pure function of (seed, x, z).
;
; How it works. The world is sampled on a lattice of 4x8x4 blocks, as vanilla does. A lattice column
; ("node") has the 2D climate noises, from which a base height H and a roughness A follow, and for
; each of its 49 levels a vector of four fields:
;   T   terrain, in blocks: H - y + A * noise. Above 0 is ground, else air or water
;   C   cheese caves: below 0 is hollow
;   S1, S2  spaghetti caves: hollow where both are within -1..1 (a tube along the line S1 = S2 = 0)
; A block interpolates the four fields between its eight lattice points and then decides. Interpolating
; the two signed spaghetti noises, not their combination, keeps the tubes smooth.
;
; _terrain_base and _terrain_surface run the same code (scan_column), so they cannot disagree.
; Water is every block with T <= 0 up to y 62. It depends on that one block only, so there are no
; walls at chunk borders. Caves near sea level need T > GUARD, so they never touch water.
;
; Nodes are kept in a small per-thread cache, because neighbouring columns share them. The cache only
; saves time: an entry holds the coordinates and the _gen_init it was made for. Nothing global changes
; after _gen_init.
;
; From Horizon: noise seeding by name, the octaves of the offset and ridge noises, the shifted
; coordinates, peaks and valleys, the temperature and humidity bands, the formulas of the surface depth
; and of the vertical gradients.
; Not from Horizon, which reads them from the game's data at run time: the other octaves (those of
; continentalness are the ones this repository's normal.bin fixture uses), the coordinate scales, the
; ranges of the bedrock and deepslate gradients, all height curves, the cave rules, the biome table and
; the choice of surface blocks.
.include "macros.inc"
.include "contract.inc"

; Noises, in the order of noise_defs
.set N_OFFSET, 0
.set N_CONT, 1
.set N_EROSION, 2
.set N_RIDGE, 3
.set N_TEMP, 4
.set N_VEGET, 5
.set N_TERRAIN, 6
.set N_JAGGED, 7
.set N_CHEESE, 8
.set N_SPAG1, 9
.set N_SPAG2, 10
.set N_THICK, 11
.set N_SURFACE, 12
.set N_PATCH, 13
.set NUM_NOISES, 14

; LC: one lattice column
.set LEVELS, WORLD_H/8 + 1
.set LC_X, 0                        ; lattice coordinates, x >> 2
.set LC_Z, 4
.set LC_GEN, 8                      ; the _gen_init it belongs to, 0 = empty
.set LC_CLIMATE, 16                 ; temperature, humidity, continentalness, erosion
.set LC_SHAPE, 32                   ; H, height from mountains, swampiness 0..1, A
.set LC_TOP, 48                     ; at this level and above T <= 0
.set LC_PINCH, 12                    ; how much thinner spaghetti gets at the surface, below 0: thicker
.set LC_TUBE, 52                    ; spaghetti thickness
.set LC_DONE, 56                     ; u64: bit per level whose fields are computed
.set LC_FIELDS, 64
.set LC_SIZE, LC_FIELDS + LEVELS*16
.set CACHE_SIZE, 256*LC_SIZE        ; 16x16 nodes, by the low bits of their coordinates

; CS: result of scan_column
.set CS_CLIMATE, 0
.set CS_SHAPE, 16
.set CS_SOLID, 32                   ; y of the topmost solid block
.set CS_GROUND, 36                  ; y of the topmost block with T > 0, solid or hollow
.set CS_START, 40                   ; y of the first block looked at. All above are open
.set CS_SLOPE, 44                   ; f32: steepness of H, blocks per block
.set CS_BIOME, 48
.set CS_CLASS, 64                   ; per block: K_*
.set CS_SIZE, 64 + WORLD_H
.set K_OPEN, 0                      ; air or water
.set K_CAVE, 1
.set K_SOLID, 2

.set LAVA_TOP, -55                  ; hollow blocks up to here hold lava

.zerofill __DATA,__bss,noises,NUM_NOISES*NN_SIZE,4
.zerofill __DATA,__bss,root_pos,16,4        ; positional factories, two longs each
.zerofill __DATA,__bss,bedrock_pos,16,4
.zerofill __DATA,__bss,deepslate_pos,16,4
.zerofill __DATA,__bss,gen_seed,8,3
.zerofill __DATA,__bss,gen_count,4,2        ; number of _gen_init calls
.zerofill __DATA,__bss,cache_key,8,3        ; pthread_key_t

; Name, base octave, amplitude count, amplitudes
.macro NOISE name, base, amps:vararg
    .section __TEXT,__cstring,cstring_literals
Lnname\@: .asciz "minecraft:\name"
    .section __DATA,__const
    .p2align 3
    .quad Lnname\@
    .long \base, (Lnend\@ - Lnamps\@) / 8
Lnamps\@: .double \amps
Lnend\@:
    .zero 72 - (Lnend\@ - Lnamps\@)
.endm
.set ND_SIZE, 88
.section __DATA,__const
.p2align 3
noise_defs:
    NOISE offset, -3, 1, 1, 1, 0
    NOISE continentalness, -9, 1, 1, 2, 2, 2, 1, 1, 1, 1
    NOISE erosion, -9, 1, 1, 0.5, 0.5
    NOISE ridge, -7, 1, 2, 1, 0, 0, 0
    NOISE temperature, -9, 1.5, 0.5, 0.5
    NOISE vegetation, -8, 1, 1, 0.5
    NOISE terrain, -6, 0.7, 1, 0.8, 0.5
    NOISE jagged, -5, 1, 0.8
    NOISE cave_cheese, -6, 1, 1, 0.5
    NOISE spaghetti_3d_1, -6, 1
    NOISE spaghetti_3d_2, -6, 1
    NOISE spaghetti_3d_thickness, -7, 1
    NOISE surface, -6, 1, 1, 1
    NOISE surface_secondary, -6, 1, 1, 0.5

; Piecewise linear curves: count, then x, y pairs. Flat outside.
.section __TEXT,__const
.p2align 2
; continentalness -> base height
curve_base:
    .long 9
    .float -1.10, 32, -0.55, 37, -0.36, 45, -0.23, 56, -0.18, 62, -0.12, 65, 0.05, 67, 0.35, 71, 0.90, 80
; erosion -> share of mountains
curve_mountain:
    .long 7
    .float -0.70, 1.0, -0.40, 0.90, -0.22, 0.55, -0.08, 0.25, 0.08, 0.10, 0.30, 0.03, 0.45, 0.0
; peaks and valleys -> share of the mountain's height
curve_peak:
    .long 6
    .float -1.0, 0.0, -0.75, 0.05, -0.3, 0.28, 0.2, 0.52, 0.7, 0.85, 1.0, 1.0
; Least T for a cave, by layer: none in the five layers of bedrock, GUARD = 10 up to y 65, then less,
; 0 from y 70 where caves may open up
.p2align 4
guard:
    .rept 5
    .float 1.0e9
    .endr
    .rept 66 - MIN_Y - 5
    .float 10.0
    .endr
    .float 8, 6, 4, 2
    .rept MAX_Y - 70
    .float 0
    .endr
; Biome by temperature band (rows, cold to hot) and humidity band (dry to wet)
biome_table:
    .byte BIOME_SNOWY,  BIOME_SNOWY,  BIOME_SNOWY,  BIOME_SNOWY,        BIOME_SNOWY
    .byte BIOME_PLAINS, BIOME_PLAINS, BIOME_TAIGA,  BIOME_TAIGA,        BIOME_TAIGA
    .byte BIOME_PLAINS, BIOME_PLAINS, BIOME_FOREST, BIOME_BIRCH_FOREST, BIOME_FOREST
    .byte BIOME_PLAINS, BIOME_PLAINS, BIOME_FOREST, BIOME_FOREST,       BIOME_BIRCH_FOREST
    .byte BIOME_DESERT, BIOME_DESERT, BIOME_DESERT, BIOME_DESERT,       BIOME_DESERT
.text

; r = a float constant. Clobbers x9.
.macro F32 r, v
    .section __TEXT,__literal4,4byte_literals
Lf32_\@: .float \v
    .text
    adrp x9, Lf32_\@@PAGE
    ldr \r, [x9, Lf32_\@@PAGEOFF]
.endm
.macro F64 r, v
    .section __TEXT,__literal8,8byte_literals
Lf64_\@: .double \v
    .text
    adrp x9, Lf64_\@@PAGE
    ldr \r, [x9, Lf64_\@@PAGEOFF]
.endm
; r = clamp(r, 0, 1). Clobbers s16, s17.
.macro SAT r
    movi d16, #0
    fmov s17, #1.0
    fmaxnm \r, \r, s16
    fminnm \r, \r, s17
.endm
; out = clamp((in - from) * scale, 0, 1). Clobbers x9, s16, s17.
.macro RAMP out, in, from, scale
    F32 s16, \from
    F32 s17, \scale
    fsub \out, \in, s16
    fmul \out, \out, s17
    SAT \out
.endm
; x0 = noise i
.macro NN i
    adrp x0, (noises + \i*NN_SIZE)@PAGE
    add x0, x0, (noises + \i*NN_SIZE)@PAGEOFF
.endm

; _gen_init(i64 seed). Main thread, not while chunks are being generated. May be called again.
FN _gen_init
    ENTER 48
    ADR x9, gen_seed
    str x0, [x9]
    mov x1, x0
    add x0, sp, #16
    bl _xr_seed
    add x0, sp, #16
    ADR x1, root_pos
    bl _xr_fork_pos
    ; each noise has a generator named after it
    ADR x19, noise_defs
    ADR x20, noises
    mov w21, #NUM_NOISES
1:  add x0, sp, #16
    ADR x1, root_pos
    ldr x2, [x19]
    bl _xr_hash
    mov x0, x20
    add x1, sp, #16
    ldp w2, w4, [x19, #8]
    add x3, x19, #16
    bl _normal_init
    add x19, x19, #ND_SIZE
    MOV32 w9, NN_SIZE
    add x20, x20, x9
    subs w21, w21, #1
    b.ne 1b
    ; the two vertical gradients have positional generators of their own
.irp name, bedrock_floor, deepslate
    add x0, sp, #16
    ADR x1, root_pos
    CSTR x2, "minecraft:\name"
    bl _xr_hash
    add x0, sp, #16
.ifc \name, deepslate
    ADR x1, deepslate_pos
.else
    ADR x1, bedrock_pos
.endif
    bl _xr_fork_pos
.endr
    ADR x19, gen_count
    ldr w9, [x19]
    cbnz w9, 2f
    ADR x0, cache_key
    GOT x1, _free
    bl _pthread_key_create
    cbnz w0, 9f
    ldr w9, [x19]
2:  add w9, w9, #1
    str w9, [x19]
    LEAVE
9:  CSTR x0, "_gen_init: no thread key"
    b _rt_panic

; get_cache() -> x0: this thread's node cache. Freed when the thread ends.
get_cache:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ADR x9, cache_key
    ldr x0, [x9]
    bl _pthread_getspecific
    cbnz x0, 1f
    MOV32 x0, CACHE_SIZE
    bl _rt_alloc
    str x0, [sp, #16]
    mov x1, x0
    ADR x9, cache_key
    ldr x0, [x9]
    bl _pthread_setspecific
    ldr x0, [sp, #16]
1:  ldp x29, x30, [sp], #32
    ret

; curve(x0 table, s0) -> s0. Leaf. Clobbers x0, w9, s1-s5.
curve:
    ldr w9, [x0], #4
    ldp s1, s2, [x0], #8
    fcmp s0, s1
    b.le 3f
1:  subs w9, w9, #1
    b.eq 3f
    ldp s3, s4, [x0], #8
    fcmp s0, s3
    b.lt 2f
    fmov s1, s3
    fmov s2, s4
    b 1b
2:  fsub s0, s0, s1
    fsub s3, s3, s1
    fdiv s0, s0, s3
    fsub s4, s4, s2
    fmadd s0, s0, s4, s2
    ret
3:  fmov s0, s2
    ret

; node(w0 lattice x, w1 lattice z, x2 cache) -> x0 = its LC, with climate and shape filled in
node:
    and w9, w0, #15
    bfi w9, w1, #4, #4
    mov w10, #LC_SIZE
    madd x3, x9, x10, x2
    ADR x9, gen_count
    ldr w4, [x9]
    ldp w10, w11, [x3, #LC_X]
    ldr w12, [x3, #LC_GEN]
    cmp w10, w0
    ccmp w11, w1, #0, eq
    ccmp w12, w4, #0, eq
    b.ne 1f
    mov x0, x3
    ret
1:  ENTER 16
    mov x19, x3
    stp w0, w1, [x19, #LC_X]
    str w4, [x19, #LC_GEN]
    str xzr, [x19, #LC_DONE]
    sxtw x0, w0
    sxtw x1, w1
    lsl x0, x0, #2
    lsl x1, x1, #2
    scvtf d8, x0                    ; block x
    scvtf d9, x1                    ; block z

    ; The climate is read at shifted coordinates, which makes its borders ragged
    fmov d10, #0.25
    NN N_OFFSET
    fmul d0, d8, d10
    fmul d1, d9, d10
    bl _normal_get2
    fmov s1, #4.0
    fmul s0, s0, s1
    fcvt d11, s0
    NN N_OFFSET
    fmul d0, d9, d10
    fmul d1, d8, d10
    movi d2, #0
    bl _normal_get3
    fmov s1, #4.0
    fmul s0, s0, s1
    fcvt d12, s0
.macro CLIMATE noise, scale, out:vararg
    F64 d3, \scale
    fmul d0, d8, d3
    fmul d1, d9, d3
    fadd d0, d0, d11
    fadd d1, d1, d12
    NN \noise
    bl _normal_get2
    str s0, \out
.endm
    CLIMATE N_TEMP, 0.40, [x19, #LC_CLIMATE]
    CLIMATE N_VEGET, 0.40, [x19, #LC_CLIMATE+4]
    CLIMATE N_CONT, 0.40, [x19, #LC_CLIMATE+8]
    CLIMATE N_EROSION, 0.40, [x19, #LC_CLIMATE+12]
    CLIMATE N_RIDGE, 0.21, [sp]

    NN N_THICK
    fmov d0, d8
    fmov d1, d9
    bl _normal_get2
    ; tubes close below the surface, except in the parts of the land where cave entrances are
    RAMP s3, s0, 0.12, 8.0
    F32 s1, 0.97
    F32 s2, 1.6
    fmsub s3, s3, s2, s1
    str s3, [x19, #LC_PINCH]
    F32 s1, 0.035
    F32 s2, 0.075
    fmadd s0, s0, s1, s2
    F32 s1, 0.03
    fmaxnm s0, s0, s1
    str s0, [x19, #LC_TUBE]

    ; s8 = base height, s9 = share of mountains here, s10 = pv, s11 = |ridge|
    ldr s0, [sp]
    fabs s11, s0
    F32 s1, 0.6666667
    F32 s2, 0.33333334
    fmov s3, #-3.0
    fsub s0, s11, s1
    fabs s0, s0
    fsub s0, s0, s2
    fmul s10, s0, s3                ; peaks and valleys: -1 at the ridge noise's zeros
    ADR x0, curve_base
    ldr s0, [x19, #LC_CLIMATE+8]
    bl curve
    fmov s8, s0
    ADR x0, curve_mountain
    ldr s0, [x19, #LC_CLIMATE+12]
    bl curve
    ldr s1, [x19, #LC_CLIMATE+8]
    RAMP s2, s1, -0.14, 3.6         ; no mountains at the coast
    fmul s9, s0, s2
    fmov s13, s2                    ; s13 = inland
    ADR x0, curve_peak
    fmov s0, s10
    bl curve
    fmul s12, s0, s9                ; s12 = mountain height, first 0..1
    fmov d14, d12
    ; sharp peaks: a fast noise that only adds, high up in the mountains
    RAMP s15, s10, 0.0, 1.4
    fmul s15, s15, s9
    F64 d3, 0.75
    ldp w0, w1, [x19, #LC_X]
    scvtf d0, w0
    scvtf d1, w1
    fmov d2, #4.0
    fmul d0, d0, d2
    fmul d1, d1, d2
    fmul d0, d0, d3
    fmul d1, d1, d3
    NN N_JAGGED
    bl _normal_get2
    fabs s0, s0
    F32 s1, 42.0
    fmul s0, s0, s1
    fmul s15, s15, s0
    F32 s1, 105.0
    fmadd s12, s12, s1, s15
    fadd s8, s8, s12
    ; low hills follow the ridges too, higher where erosion is low
    ldr s1, [x19, #LC_CLIMATE+12]
    fmov s2, #0.5
    fsub s1, s2, s1
    SAT s1
    fmul s15, s1, s13               ; s15 = hilliness 0..1
    fmov s1, #1.0
    fadd s0, s10, s1
    fmov s1, #8.0
    fmul s0, s0, s1
    fmadd s8, s0, s15, s8

    ; rivers run along the ridge noise's zeros: H goes down to 56 there
    RAMP s0, s11, 0.02, 14.0
    fmov s1, #3.0
    fmov s2, #2.0
    fmsub s1, s0, s2, s1
    fmul s1, s1, s0
    fmul s1, s1, s0                 ; smoothstep
    F32 s2, 56.0
    fminnm s2, s2, s8
    fsub s3, s8, s2
    fmadd s8, s3, s1, s2
    fmul s12, s12, s1

    ; swamps: flat, humid, neither cold nor hot. H close to the water
    ldp s4, s5, [x19, #LC_CLIMATE]
    ldr s6, [x19, #LC_CLIMATE+12]
    RAMP s0, s6, 0.22, 10.0
    RAMP s1, s5, 0.0, 10.0
    fmul s0, s0, s1
    RAMP s1, s4, -0.25, 10.0
    fmul s0, s0, s1
    RAMP s1, s4, 0.45, 10.0
    fmsub s0, s0, s1, s0
    RAMP s1, s13, 0.02, 10.0
    fmul s0, s0, s1                 ; s0 = swampiness
    F32 s1, 62.2
    fsub s1, s1, s8
    fmadd s8, s0, s1, s8
    fmsub s12, s12, s0, s12

    ; A = 1.5 + 11 * hilliness + the mountains' part
    F32 s1, 48.0
    fmul s1, s14, s1
    fmov s2, #1.5
    fadd s1, s1, s2
    fmov s2, #11.0
    fmadd s1, s15, s2, s1
    fmov s2, #0.75
    fmul s2, s2, s0
    fmsub s1, s1, s2, s1

    stp s8, s12, [x19, #LC_SHAPE]
    stp s0, s1, [x19, #LC_SHAPE+8]
    ; level from which T <= 0 whatever the noise: ceil((H + A + 64) / 8)
    fadd s0, s8, s1
    F32 s2, 64.0
    fadd s0, s0, s2
    fmov s2, #0.125
    fmul s0, s0, s2
    fcvtps w0, s0
    mov w1, #LEVELS-1
    cmp w0, w1
    csel w0, w0, w1, lt
    cmp w0, #1
    csinc w0, w0, wzr, gt
    str w0, [x19, #LC_TOP]
    mov x0, x19
    LEAVE

; fields(x0 LC, w1 level): computes the four fields there
fields:
    ENTER 0
    mov x19, x0
    mov w21, w1
    ldr x9, [x19, #LC_DONE]
    mov x10, #1
    lsl x10, x10, x21
    orr x9, x9, x10
    str x9, [x19, #LC_DONE]
    ldp w0, w1, [x19, #LC_X]
    sxtw x0, w0
    sxtw x1, w1
    lsl x0, x0, #2
    lsl x1, x1, #2
    scvtf d8, x0                    ; block x
    scvtf d9, x1                    ; block z
    ldr s10, [x19, #LC_SHAPE]       ; H
    ldr s11, [x19, #LC_SHAPE+12]    ; A
    add x22, x19, #LC_FIELDS
    add x22, x22, w21, uxtw #4      ; the level's fields
    lsl w9, w21, #3
    sub w9, w9, #-MIN_Y
    scvtf d12, w9                   ; block y
    scvtf s0, w9
    fsub s13, s10, s0               ; s13 = blocks below H
    ; s15 = 1 at the surface and above, 0 from 36 blocks down
    F32 s1, 0.0278
    fmov s2, #1.0
    fmsub s15, s13, s1, s2
    SAT s15

    ; T. The 3D noise counts near the surface only: the sign is clear without it further away
    fmov s14, s13
    F32 s1, 24.0
    fadd s1, s1, s11
    fabs s2, s13
    fcmp s2, s1
    b.ge 1f
    NN N_TERRAIN
    F64 d3, 0.9
    F64 d4, 1.35
    fmul d0, d8, d3
    fmul d1, d12, d4
    fmul d2, d9, d3
    bl _normal_get3
    fmov s1, #1.0
    fmov s2, #-1.0
    fminnm s0, s0, s1
    fmaxnm s0, s0, s2
    fmadd s14, s0, s11, s13
1:  str s14, [x22]

    ; C, the cheese caves: large rooms, flatter than wide. None up in the air and at the bottom level.
    ; Only "below 0" counts for C, so a plain high value next to real ones is safe.
    fmov s0, #9.0
    fneg s1, s11
    fcmp s13, s1
    b.le 2f
    cbz w21, 2f
    NN N_CHEESE
    F64 d3, 0.8
    F64 d4, 1.3
    fmul d0, d8, d3
    fmul d1, d12, d4
    fmul d2, d9, d3
    bl _normal_get3
    F32 s1, 0.46
    fmov s2, #0.5
    fadd s0, s0, s1
    fmadd s0, s15, s2, s0
2:  str s0, [x22, #4]

    ; S1 and S2, the spaghetti caves. These are signed and hollow around 0,
    ; so they need their true value at every level: next to a made-up one they would cross 0 together
    ; and leave a thin sheet of false caves.
    ldr s0, [x19, #LC_TUBE]
    ldr s1, [x19, #LC_PINCH]
    fmul s1, s1, s15
    fmsub s0, s0, s1, s0
    fmov s1, #1.0
    fdiv s15, s1, s0                ; 1 / thickness
.irp n, 1, 2
    NN N_SPAG\n
    fmov d0, d8
    F64 d4, 1.4
    fmul d1, d12, d4
    fmov d2, d9
    bl _normal_get3
    fmul s0, s0, s15
    str s0, [x22, #4+4*\n]
.endr
    LEAVE

; \dst = the four fields at \off in the nodes x24-x27, interpolated at (s8, s9) within the cell.
; Clobbers v16-v19.
.macro BILERP dst, off:vararg
    ldr q16, [x24, \off]
    ldr q17, [x25, \off]
    ldr q18, [x26, \off]
    ldr q19, [x27, \off]
    fsub v17.4s, v17.4s, v16.4s
    fsub v19.4s, v19.4s, v18.4s
    fmla v16.4s, v17.4s, v8.s[0]
    fmla v18.4s, v19.4s, v8.s[0]
    fsub v18.4s, v18.4s, v16.4s
    fmla v16.4s, v18.4s, v9.s[0]
    mov \dst\().16b, v16.16b
.endm

; scan_column(x0 CS, w1 x, w2 z, x3 cache, w4 all): goes down one block column. With all = 0 it stops
; at the topmost solid block and leaves CS_CLASS alone, else it classifies every block.
scan_column:
    ENTER 0
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov x22, x3
    mov w23, w4
    asr w0, w20, #2
    asr w1, w21, #2
    mov x2, x22
    bl node
    mov x24, x0
    asr w0, w20, #2
    add w0, w0, #1
    asr w1, w21, #2
    mov x2, x22
    bl node
    mov x25, x0
    asr w0, w20, #2
    asr w1, w21, #2
    add w1, w1, #1
    mov x2, x22
    bl node
    mov x26, x0
    asr w0, w20, #2
    add w0, w0, #1
    asr w1, w21, #2
    add w1, w1, #1
    mov x2, x22
    bl node
    mov x27, x0
    and w9, w20, #3
    and w10, w21, #3
    scvtf s8, w9, #2                ; position in the cell, 0 to 3/4
    scvtf s9, w10, #2
    BILERP v0, #LC_CLIMATE
    BILERP v1, #LC_SHAPE
    stp q0, q1, [x19, #CS_CLIMATE]
    ; slope of H along x and z, from the same bilinear patch
    ldr s0, [x24, #LC_SHAPE]
    ldr s1, [x25, #LC_SHAPE]
    ldr s2, [x26, #LC_SHAPE]
    ldr s3, [x27, #LC_SHAPE]
    fsub s4, s1, s0
    fsub s5, s3, s2
    fsub s5, s5, s4
    fmadd s4, s5, s9, s4            ; along x
    fsub s6, s2, s0
    fsub s7, s3, s1
    fsub s7, s7, s6
    fmadd s6, s7, s8, s6            ; along z
    fabs s4, s4
    fabs s6, s6
    fmaxnm s4, s4, s6
    fmov s5, #0.25
    fmul s4, s4, s5
    str s4, [x19, #CS_SLOPE]
    ; w28 = level to start at: all four nodes are open from there up
    ldr w28, [x24, #LC_TOP]
.irp n, x25, x26, x27
    ldr w9, [\n, #LC_TOP]
    cmp w9, w28
    csel w28, w9, w28, gt
.endr
    lsl w9, w28, #3
    sub w9, w9, #(1-MIN_Y)
    str w9, [x19, #CS_START]
    mov w9, #MIN_Y                  ; not found yet
    stp w9, w9, [x19, #CS_SOLID]
    mov w22, #0                     ; 1 when CS_GROUND is known, 3 when CS_SOLID is too
    cbz w23, 1f
    add x9, x19, #CS_CLASS
    movi v0.2d, #0
    .rept WORLD_H/32
    stp q0, q0, [x9], #32
    .endr

1:  ; one cell: between level w28 and level w28 - 1
    sub w28, w28, #1
.irp n, x24, x25, x26, x27
    ldr x9, [\n, #LC_DONE]
    lsr x9, x9, x28
    and w10, w9, #3
    cmp w10, #3
    b.eq 3f
    tbnz w9, #0, 2f
    mov x0, \n
    mov w1, w28
    bl fields
    ldr x9, [\n, #LC_DONE]
    lsr x9, x9, x28
2:  tbnz w9, #1, 3f
    mov x0, \n
    add w1, w28, #1
    bl fields
3:
.endr
    add w9, w28, #1
    lsl w9, w9, #4
    add w9, w9, #LC_FIELDS
    lsl w10, w28, #4
    add w10, w10, #LC_FIELDS
    BILERP v1, x9
    BILERP v2, x10
    fsub v1.4s, v1.4s, v2.4s
    fmov v3.4s, #0.125
    fmul v1.4s, v1.4s, v3.4s        ; change per block
    fmov v3.4s, #7.0
    fmla v2.4s, v1.4s, v3.4s        ; fields of the cell's top block
    lsl w10, w28, #3
    add w10, w10, #7                ; w10 = layer of the block
    ADR x11, guard
    add x12, x19, #CS_CLASS
    fmov s7, #1.0
3:  fcmp s2, #0.0
    b.le 6f
    mov w9, #K_CAVE
    ldr s4, [x11, w10, uxtw #2]
    fcmp s2, s4
    b.le 4f
    mov s5, v2.s[1]
    ext v6.16b, v2.16b, v2.16b, #8
    fcmp s5, #0.0
    b.mi 5f
    fabs v6.2s, v6.2s
    fmaxp s6, v6.2s
    fcmp s6, s7
    b.mi 5f
4:  mov w9, #K_SOLID
5:  ; the first block of the ground, the first solid one
    cmp w22, #3
    b.eq 8f
    sub w13, w10, #-MIN_Y
    cbnz w22, 7f
    str w13, [x19, #CS_GROUND]
    mov w22, #1
7:  cmp w9, #K_SOLID
    b.ne 8f
    str w13, [x19, #CS_SOLID]
    mov w22, #3
    cbz w23, 9f
8:  cbz w23, 6f
    strb w9, [x12, w10, uxtw]
6:  fsub v2.4s, v2.4s, v1.4s
    tst w10, #7
    sub w10, w10, #1
    b.ne 3b
    cbnz w28, 1b

9:  ; Biome, from the ground's height and the climate here
    ldr w0, [x19, #CS_GROUND]
    ldp s1, s2, [x19, #CS_SHAPE+4]  ; mountain height, swampiness
    fmov s3, #0.5
    fcmp s2, s3
    mov w9, #BIOME_SWAMP
    b.gt 7f
    mov w9, #BIOME_OCEAN            ; water that is not a swamp: seas, rivers, lakes
    cmp w0, #SEA_LEVEL-1
    b.lt 7f
    ldp s4, s5, [x19, #CS_CLIMATE]  ; temperature, humidity
    ldr s6, [x19, #CS_CLIMATE+8]    ; continentalness
    F32 s3, -0.095
    cmp w0, #SEA_LEVEL+2
    cset w10, le
    fcmp s6, s3
    ccmp w10, #1, #0, mi
    mov w9, #BIOME_BEACH
    b.eq 7f
    F32 s3, 38.0
    fcmp s1, s3
    mov w9, #BIOME_MOUNTAINS
    b.gt 7f
    ; Horizon's temperature and humidity bands
    mov w10, #0
.irp v, -0.45, -0.15, 0.2, 0.55
    F32 s3, \v
    fcmp s4, s3
    cinc w10, w10, pl
.endr
    mov w11, #0
.irp v, -0.35, -0.1, 0.1, 0.3
    F32 s3, \v
    fcmp s5, s3
    cinc w11, w11, pl
.endr
    add w10, w10, w10, lsl #2
    add w10, w10, w11
    ADR x9, biome_table
    ldrb w9, [x9, w10, uxtw]
7:  str w9, [x19, #CS_BIOME]
    LEAVE

; _terrain_surface(w0 x, w1 z) -> w0 = y of the topmost solid block of the base terrain (the ground
; below water and ice), w1 = biome. Any thread.
FN _terrain_surface
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    sub sp, sp, #CS_SIZE
    bl get_cache
    mov x3, x0
    mov x0, sp
    ldp w1, w2, [x29, #16]
    mov w4, #0
    bl scan_column
    ldr w0, [sp, #CS_SOLID]
    ldr w1, [sp, #CS_BIOME]
    mov sp, x29
    ldp x29, x30, [sp], #32
    ret

; surface_blocks(x0 CS, s0 patch noise, w1 depth) -> w0 top block, w1 filler, w2 last filler depth,
; w3 blocks of sandstone below, w4 block of the top under water, w5 1 = water freezes. Leaf.
surface_blocks:
    ldr w10, [x0, #CS_BIOME]
    ldr w11, [x0, #CS_SOLID]
    ldr s1, [x0, #CS_CLIMATE]       ; temperature
    ldr s2, [x0, #CS_SLOPE]
    mov w2, w1
    mov w3, #0
    ; what lies under water: sand near the shore, gravel in the deep, patches of clay
    fmov s3, #0.5
    fmov s4, #-0.25
    mov w4, #OB_SAND
    mov w12, #OB_GRAVEL
    cmp w11, #52
    csel w4, w4, w12, gt
    fcmp s0, s4
    csel w4, w12, w4, mi
    mov w12, #OB_DIRT
    cmp w10, #BIOME_SWAMP
    csel w4, w12, w4, eq
    mov w12, #OB_CLAY
    fcmp s0, s3
    csel w4, w12, w4, gt
    ; ice where the temperature band is the coldest, with a ragged edge
    F32 s3, -0.45
    fmov s4, #0.25
    fmadd s5, s0, s4, s1
    fcmp s5, s3
    cset w5, mi

    mov w0, #OB_GRASS_BLOCK
    mov w1, #OB_DIRT
    cmp w10, #BIOME_SNOWY
    b.eq 2f
    cmp w10, #BIOME_MOUNTAINS
    b.eq 3f
    cmp w10, #BIOME_BEACH
    b.eq 1f
    cmp w10, #BIOME_DESERT
    b.ne 9f
1:  mov w0, #OB_SAND
    mov w1, #OB_SAND
    mov w3, #4
    ret
2:  mov w0, #OB_SNOWY_GRASS
9:  ret
3:  ; Mountains. Snow above a line that rises with the temperature, bare stone where it is steep or
    ; high, grass below.
    scvtf s6, w11
    F32 s3, 142.0
    F32 s4, 45.0
    fmadd s3, s1, s4, s3
    fmov s4, #12.0
    fmadd s3, s0, s4, s3            ; snow line
    F32 s7, 3.0
    fcmp s2, s7
    b.gt 5f
    fcmp s6, s3
    b.gt 4f
    F32 s4, 32.0
    fsub s4, s3, s4
    fcmp s6, s4
    b.gt 5f
    F32 s4, 1.4
    fcmp s2, s4
    b.gt 5f
    F32 s3, -0.45
    fcmp s1, s3
    b.mi 2b
    fmov s4, #0.625
    fcmp s0, s4
    b.gt 6f
    ret
4:  mov w0, #OB_SNOW_BLOCK
    mov w1, #OB_SNOW_BLOCK
    lsr w2, w2, #1
    ret
5:  mov w0, #OB_STONE
    mov w1, #OB_STONE
    ret
6:  mov w0, #OB_GRAVEL
    mov w1, #OB_GRAVEL
    ret

; The generator works on the old ids, one byte per block in the first half of CH_BLOCKS, with the same
; index order. _gen_widen turns them into states at the end.

; _terrain_base(chunk*): biomes and working bytes of the chunk without ores, plants and trees.
; Overwrites all blocks. Leaves CH_STATE, CH_HEIGHT and CH_MAXY alone. Any thread.
.set TB_XR, CS_SIZE
.set TB_FILLER, CS_SIZE + XR_SIZE
FN _terrain_base
    ENTER CS_SIZE+XR_SIZE+16
    mov x19, x0
    ldp w20, w21, [x19, #CH_X]
    lsl w20, w20, #4                ; first block x and z
    lsl w21, w21, #4
    bl get_cache
    mov x22, x0
    add x0, x19, #CH_BLOCKS
    MOV32 x1, WORLD_H*256
    bl _bzero
    mov w23, #0                     ; w23 = column, z*16+x
1:  and w9, w23, #15
    add w24, w20, w9
    add w25, w21, w23, lsr #4
    mov x0, sp
    mov w1, w24
    mov w2, w25
    mov x3, x22
    mov w4, #1
    bl scan_column
    ldr w9, [sp, #CS_BIOME]
    add x10, x19, w23, uxtw
    strb w9, [x10, #CH_BIOME]
    ; depth of the dirt or sand (Horizon's surface_depth), and the patch noise
    NN N_SURFACE
    scvtf d0, w24
    scvtf d1, w25
    bl _normal_get2
    fcvt d8, s0
    add x0, sp, #TB_XR
    ADR x1, root_pos
    mov w2, w24
    mov w3, #0
    mov w4, w25
    bl _xr_at
    add x0, sp, #TB_XR
    bl _xr_double
    fmov d1, #2.75
    fmov d2, #3.0
    fmov d3, #0.25
    fmul d1, d8, d1
    fadd d1, d1, d2
    fmul d0, d0, d3
    fadd d0, d1, d0
    fcvtzs w26, d0
    NN N_PATCH
    scvtf d0, w24
    scvtf d1, w25
    bl _normal_get2
    mov x0, sp
    mov w1, w26
    bl surface_blocks

    ; Down the column. w6 = solid blocks since the last open one, 99 below a cave
    ldr w9, [sp, #CS_START]
    mov w10, #SEA_LEVEL-1
    cmp w9, w10
    csel w9, w9, w10, gt            ; w9 = y
    ldr w16, [sp, #CS_SOLID]
    add x11, sp, #CS_CLASS-MIN_Y
    add x12, x19, #CH_BLOCKS
    add x12, x12, w23, uxtw
    add w13, w9, #-MIN_Y
    add x12, x12, x13, lsl #8      ; the block
    mov w6, #0
    mov w17, #OB_AIR                 ; the block above
    mov w7, #0                      ; no sandstone yet: the column may start with a cave
2:  ldrb w13, [x11, w9, sxtw]
    cmp w13, #K_CAVE
    b.hi 4f
    b.eq 3f
    ; open: water up to the sea level, perhaps with ice on top
    mov w6, #0
    mov w17, #OB_AIR
    cmp w9, #SEA_LEVEL-1
    b.gt 8f
    mov w17, #OB_WATER
    mov w14, #OB_WATER
    b.ne 7f
    cmp w16, w9
    b.ge 7f
    mov w15, #OB_ICE
    cmp w5, #0
    csel w14, w15, w14, ne
    b 7f
3:  ; hollow
    mov w6, #99
    cmp w9, #LAVA_TOP
    b.gt 8f
    mov w14, #OB_LAVA
    b 7f
4:  ; Solid. The topmost block always gets the biome's top block, also at the bottom of an open shaft
    cmp w9, w16
    b.ne 5f
    cmp w9, #SEA_LEVEL-1
    b.lt 5f
    mov w6, #0
5:  cbnz w6, 6f
    mov w14, w0
    mov w15, w1
    mov w7, w3
    mov w6, #1
    cmp w17, #OB_WATER
    b.ne 55f
    mov w14, w4
    mov w15, w4
    mov w7, #0
55: mov w17, #OB_AIR
    str w15, [sp, #TB_FILLER]       ; filler of this run
    b 7f
6:  add w6, w6, #1
    ldr w14, [sp, #TB_FILLER]
    sub w8, w6, #1
    cmp w8, w2
    b.le 7f
    mov w14, #OB_SANDSTONE
    sub w8, w8, w2
    cmp w8, w7
    b.le 7f
    mov w14, #OB_STONE
    mov w15, #OB_DEEPSLATE
    cmp w9, #0
    csel w14, w14, w15, gt
7:  strb w14, [x12]
8:  sub x12, x12, #256
    sub w9, w9, #1
    cmp w9, #MIN_Y
    b.ge 2b
    add w23, w23, #1
    cmp w23, #256
    b.ne 1b

    ; The mixed bands: deepslate thins out from y 0 to 8, bedrock from -64 to -59
    mov x0, x19
    mov w1, #0
    mov w2, #8
    mov w3, #OB_STONE
    mov w4, #OB_DEEPSLATE
    ADR x5, deepslate_pos
    bl gradient
    mov x0, x19
    mov w1, #MIN_Y
    mov w2, #MIN_Y+5
    mov w3, #OB_DEEPSLATE
    mov w4, #OB_BEDROCK
    ADR x5, bedrock_pos
    bl gradient
    LEAVE

; gradient(x0 chunk, w1 low, w2 high, w3 from, w4 to, x5 factory): replaces block `from` with `to`
; at y = low always, and up to high with a chance that falls to 0 there (Horizon's gradient()).
gradient:
    ENTER 48
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov x24, x5
    sub w9, w21, w20
    scvtf d8, w9
    mov w25, w20                    ; y
1:  sub w9, w25, w20
    scvtf d9, w9
    fdiv d9, d9, d8
    fneg d9, d9
    fmov d0, #1.0
    fadd d9, d0, d9                 ; chance
    mov w26, #0
    add w9, w25, #-MIN_Y
    add x27, x19, #CH_BLOCKS
    add x27, x27, x9, lsl #8
2:  ldrb w9, [x27, w26, uxtw]
    cmp w9, w22
    b.ne 3f
    mov x0, sp
    mov x1, x24
    ldp w2, w4, [x19, #CH_X]
    lsl w2, w2, #4
    lsl w4, w4, #4
    and w9, w26, #15
    add w2, w2, w9
    add w4, w4, w26, lsr #4
    mov w3, w25
    bl _xr_at
    mov x0, sp
    bl _xr_float
    fcvt d0, s0
    fcmp d0, d9
    b.pl 3f
    strb w23, [x27, w26, uxtw]
3:  add w26, w26, #1
    cmp w26, #256
    b.ne 2b
    add w25, w25, #1
    cmp w25, w21
    b.ne 1b
    LEAVE

; _gen_chunk(chunk*): the finished chunk. Any thread.
FN _gen_chunk
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl _terrain_base
    ADR x9, gen_seed
    ldr x1, [x9]
    mov x0, x19
    bl _features_apply
    mov x0, x19
    bl _gen_widen
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _gen_widen(chunk*): working bytes to block states, then heights. Any thread.
FN _gen_widen
    ADR x9, _old_state
    ld2 {v16.16b, v17.16b}, [x9], #32   ; low and high bytes of 64 states
    ld2 {v18.16b, v19.16b}, [x9], #32
    ld2 {v20.16b, v21.16b}, [x9], #32
    ld2 {v22.16b, v23.16b}, [x9]
    mov v24.16b, v16.16b
    mov v25.16b, v18.16b
    mov v26.16b, v20.16b
    mov v27.16b, v22.16b
    mov v28.16b, v17.16b
    mov v29.16b, v19.16b
    mov v30.16b, v21.16b
    mov v31.16b, v23.16b
    ; From the top down: 16 blocks are read before their 32 bytes are written
    add x1, x0, #CH_BLOCKS
    MOV32 x3, WORLD_H*256
    add x2, x1, x3, lsl #1
    add x1, x1, x3
1:  ldr q0, [x1, #-16]!
    tbl v1.16b, {v24.16b-v27.16b}, v0.16b
    tbl v2.16b, {v28.16b-v31.16b}, v0.16b
    zip1 v3.16b, v1.16b, v2.16b
    zip2 v4.16b, v1.16b, v2.16b
    stp q3, q4, [x2, #-32]!
    subs x3, x3, #16
    b.ne 1b
    b _chunk_rescan
