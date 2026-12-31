; Structures: which chunks they start in, the starts themselves (made once, kept while they are near), which starts
; reach a chunk, the terrain adaptation around them and their placement during decoration.
; Port of horizon-world/src/worldgen/generator_structures.rs, structure/start.rs, long_set.rs,
; structure/stronghold.rs (rings) and horizon-core/src/density/beardifier.rs.
; The data comes compiled from the pack (section 29, tools/pack/structure.py). See docs/PARITY-structure.md.
;
; Nothing here runs on the main thread except _sg_make. A worker that needs a start another one is making waits for it.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "worldgen.inc"
.include "feature.inc"
.include "structure.inc"

; climate.s keeps these to itself: u16* biome of a leaf, u32 leaves. Keep them equal to its CL_BIOMES and CL_N.
.set CLX_BIOMES, 8
.set CLX_N, 32
.set BUCKETS, 4096
.set KEEP, 3000                 ; reference searches a start stays without being used
.set MAXSTARTS, 2048            ; entries from which on old ones are dropped

.zerofill __DATA,__bss,kernel,24*24*24*4,4      ; f32, index ((z*24) + x)*24 + y
.section __TEXT,__cstring,cstring_literals
Le0: .asciz "minecraft:the_end"
Le1: .asciz "minecraft:end_highlands"
Le2: .asciz "minecraft:end_midlands"
Le3: .asciz "minecraft:small_end_islands"
Le4: .asciz "minecraft:end_barrens"
.section __DATA,__const
.p2align 3
Lends: .quad Le0, Le1, Le2, Le3, Le4
.section __TEXT,__const
.p2align 2
; router nodes in the order _cl_search takes them
Laxes: .long RF_TEMPERATURE, RF_VEGETATION, RF_CONTINENTS, RF_EROSION, RF_RIDGES, RF_DEPTH
.text

; the field f of the box at x10 = the lesser, or greater, of itself and w. Clobbers w17
.macro MINF w, f
    ldr w17, [x10, #\f]
    cmp \w, w17
    csel w17, \w, w17, lt
    str w17, [x10, #\f]
.endm
.macro MAXF w, f
    ldr w17, [x10, #\f]
    cmp \w, w17
    csel w17, \w, w17, gt
    str w17, [x10, #\f]
.endm

; ---------------------------------------------------------------- one world

; _sg_make(WG*): the structures of a dimension. Main thread, once per world, after _wg_make. Cheap: the biome searches
; of the stronghold rings wait until a worker needs one.
FN _sg_make
    ENTER 32
    mov x19, x0
    mov w0, #SEC_TPL
    mov x1, sp
    bl _pack_sec
    cbz x0, 9f
    mov x21, x0
    mov w0, #1
    mov w1, #SG_BYTES
    bl _wa_calloc
    cbz x0, Loom
    mov x20, x0
    stp x19, x21, [x20, #SG_WG]
    ldp w9, w10, [x21, #TH_NSD]
    add x10, x21, w10, uxtw
    str x10, [x20, #SG_SD]
    str w9, [x20, #SG_NSD]
    ldp w9, w10, [x21, #TH_NSS]
    add x10, x21, w10, uxtw
    str x10, [x20, #SG_SS]
    str w9, [x20, #SG_NSS]
    add x0, x20, #SG_LOCK
    mov x1, #0
    bl _pthread_mutex_init
    add x0, x20, #SG_COND
    mov x1, #0
    bl _pthread_cond_init
    mov w0, #BUCKETS
    mov w1, #8
    bl _wa_calloc
    cbz x0, Loom
    str x0, [x20, #SG_BUCK]
    ldr w0, [x21, #TH_NELEM]
    mov w1, #8
    bl _wa_calloc
    cbz x0, Loom
    str x0, [x20, #SG_FEAT]
    ; biomes of the dimension
    add x22, x20, #SG_BIO
    ldr w9, [x19, #WG_DIM]
    cmp w9, #2
    b.eq 3f
    ldr x9, [x19, #WG_CLIM]
    ldr x10, [x9, #CLX_BIOMES]
    ldr w11, [x9, #CLX_N]
2:  ldrh w12, [x10], #2
    bl setbio
    subs w11, w11, #1
    b.ne 2b
    b 5f
3:  mov w23, #0
4:  ADR x9, Lends
    ldr x0, [x9, x23, lsl #3]
    bl _biome_find
    add x9, x20, #SG_END
    str w0, [x9, x23, lsl #2]
    mov w12, w0
    bl setbio
    add w23, w23, #1
    cmp w23, #5
    b.ne 4b
    ; structures by step
5:  mov w23, #0
6:  ldr w9, [x20, #SG_NSD]
    cmp w23, w9
    b.hs 7f
    ldr x9, [x20, #SG_SD]
    mov w10, #SD_BYTES
    umaddl x9, w23, w10, x9
    ldrb w9, [x9, #SD_STEP]
    add x10, x20, #SG_STEPS
    add x10, x10, x9, lsl #6
    ldrb w11, [x10]
    add w11, w11, #1
    cmp w11, #64
    b.hs Lbad
    strb w11, [x10]
    strb w23, [x10, w11, uxtw]
    add w23, w23, #1
    b 6b
    ; sets with a structure whose biomes occur here
7:  mov w23, #0
8:  ldr w9, [x20, #SG_NSS]
    cmp w23, w9
    b.hs 8f
    mov w0, w23
    bl ss_at
    mov x24, x0
    ldrb w25, [x24, #SS_N]
    ldr w26, [x24, #SS_LIST]
    add x26, x21, x26
1:  ldrh w0, [x26], #4
    ldr x9, [x20, #SG_SD]
    mov w10, #SD_BYTES
    umaddl x9, w0, w10, x9
    ldp q0, q1, [x9, #SD_BIOMES]
    ldp q2, q3, [x20, #SG_BIO]
    and v0.16b, v0.16b, v2.16b
    and v1.16b, v1.16b, v3.16b
    orr v0.16b, v0.16b, v1.16b
    umaxv s0, v0.4s
    fmov w9, s0
    cbnz w9, 2f
    subs w25, w25, #1
    b.ne 1b
    b 3f
2:  ldr w9, [x20, #SG_NPOSS]
    add x10, x20, #SG_POSS
    strb w23, [x10, w9, uxtw]
    add w9, w9, #1
    str w9, [x20, #SG_NPOSS]
    cmp w9, #32
    b.hi Lbad
    ldrb w9, [x24, #SS_KIND]
    cbz w9, 3f
    mov x0, x24
    bl rings_make
3:  add w23, w23, #1
    b 8b
8:  str x20, [x19, #WG_STRUCT]
    bl _sg_kernel
    bl _tpl_make
    bl _sp_make
    bl spots_make
9:  LEAVE
; sets bit w12 of the bits at x22
setbio:
    lsr w13, w12, #6
    ldr x14, [x22, w13, uxtw #3]
    mov x15, #1
    lsl x15, x15, x12
    orr x14, x14, x15
    str x14, [x22, w13, uxtw #3]
    ret
; w0 = number of a set, x20 = SG -> x0 SS*
ss_at:
    ldr x9, [x20, #SG_SS]
    mov w10, #SS_BYTES
    umaddl x0, w0, w10, x9
    ret
Loom:
    CSTR x0, "structure: out of memory"
    bl _rt_panic
Lbad:
    CSTR x0, "structure: more structures than the tables hold"
    bl _rt_panic

; rings_make(SS*), x20 = SG: ring_searches. Vanilla has one such set.
rings_make:
    ENTER 32
    mov x21, x0
    ldr w9, [x20, #SG_NRINGS]
    cbnz w9, Lbad
    ldp w22, w23, [x21, #SS_A]      ; distance, spread
    ldr w24, [x21, #SS_C]           ; count
    str w24, [x20, #SG_NRINGS]
    mov w0, w24
    mov w1, #RN_BYTES
    bl _wa_calloc
    cbz x0, Loom
    mov x25, x0
    str x0, [x20, #SG_RINGS]
    ldr x9, [x20, #SG_WG]
    ldr x1, [x9, #WG_SEED]
    mov x0, sp
    bl _lr_seed
    mov x0, sp
    bl _lr_double
    MOV64 x9, 0x400921fb54442d18    ; pi
    fmov d14, x9
    fmov d15, #2.0
    fmul d8, d0, d14
    fmul d8, d8, d15                ; angle
    mov w26, #0                     ; in circle
    mov w27, #0                     ; circle
    mov w28, #0                     ; i
1:  cmp w28, w24
    b.ge 9f
    mov x0, sp
    bl _lr_double
    fmov d1, #0.5
    fsub d0, d0, d1
    scvtf d1, w22
    fmov d2, #2.5
    fmul d1, d1, d2
    fmul d0, d0, d1
    mul w9, w22, w27
    mov w10, #6
    mul w9, w9, w10
    add w9, w9, w22, lsl #2
    scvtf d1, w9
    fadd d9, d1, d0                 ; distance
    fmov d0, d8
    bl _cos
    bl 8f
    str w0, [x25, #RN_X]
    fmov d0, d8
    bl _sin
    bl 8f
    str w0, [x25, #RN_Z]
    mov x0, sp
    bl _lr_long
    str x0, [x25, #RN_SEED]
    add x25, x25, #RN_BYTES
    fmul d0, d14, d15
    scvtf d1, w23
    fdiv d0, d0, d1
    fadd d8, d8, d0
    add w26, w26, #1
    cmp w26, w23
    b.ne 2f
    add w27, w27, #1
    mov w26, #0
    lsl w9, w23, #1
    add w10, w27, #1
    sdiv w9, w9, w10
    add w23, w23, w9
    sub w9, w24, w28
    cmp w23, w9
    csel w23, w23, w9, lt
    mov x0, sp
    bl _lr_double
    fmul d0, d0, d14
    fmul d0, d0, d15
    fadd d8, d8, d0
2:  add w28, w28, #1
    b 1b
9:  LEAVE
8:  fmul d0, d0, d9                 ; floor(d0 * distance + 0.5)
    fmov d1, #0.5
    fadd d0, d0, d1
    fcvtms x0, d0
    ret

; _sg_kernel() -> x0 f32[13824]: the weights of the beard, e^(-d^2/16). Main thread; fills the table once.
FN _sg_kernel
    ENTER
    ADR x19, kernel
    ldr w9, [x19]
    cbnz w9, 9f
    mov w20, #0
1:  mov w9, #24
    udiv w10, w20, w9
    msub w11, w10, w9, w20          ; y
    udiv w12, w10, w9               ; z
    msub w10, w12, w9, w10          ; x
    fmov d4, #12.0
    fmov d5, #0.5
    scvtf d0, w10
    scvtf d1, w11
    scvtf d2, w12
    fsub d0, d0, d4
    fsub d1, d1, d4
    fadd d1, d1, d5
    fsub d2, d2, d4
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fneg d1, d0
    fmov d2, #16.0
    fdiv d1, d1, d2
    MOV64 x9, 0x4005bf0a8b145769    ; e
    fmov d0, x9
    bl _pow
    fcvt s0, d0
    str s0, [x19, w20, uxtw #2]
    add w20, w20, #1
    MOV32 w9, 24*24*24
    cmp w20, w9
    b.ne 1b
9:  mov x0, x19
    LEAVE

; ---------------------------------------------------------------- one worker

; _sg_worker(WT*) -> SW*, made on first use, or 0 when the world has no structures
FN _sg_worker
sw_get:
    ldr x9, [x0, #WT_STRUCT]
    cbz x9, 1f
    mov x0, x9
    ret
1:  ldr x9, [x0, #WT_WG]
    ldr x10, [x9, #WG_STRUCT]
    cbnz x10, 2f
    mov x0, #0
    ret
2:  ENTER
    mov x21, x0
    mov x22, x9
    mov x23, x10
    mov w0, #1
    mov w1, #SW_BYTES
    bl _wa_calloc
    cbz x0, Loom
    mov x20, x0
    stp x23, x22, [x20, #SW_SG]
    ldr x9, [x23, #SG_SEC]
    stp x21, x9, [x20, #SW_WT]
    ldr w0, [x22, #WG_HEIGHT]
    lsl w0, w0, #2
    add w0, w0, #32
    bl _wa_malloc
    cbz x0, Loom
    str x0, [x20, #SW_COL]
    mov w0, #64*16 + MAXREF*8
    bl _wa_malloc
    cbz x0, Loom
    str x0, [x20, #SW_HTAB]
    add x9, x0, #64*16
    str x9, [x20, #SW_REF]
    mov w10, #64
    mov w11, #0x80000000            ; no column has this x
1:  str w11, [x0], #16
    subs w10, w10, #1
    b.ne 1b
    mov w0, #MAXCAND*CA_BYTES
    bl _wa_malloc
    cbz x0, Loom
    str x0, [x20, #SW_CAND]
    MOV32 x0, BRD_BYTES
    bl calloc1
    str x0, [x20, #SW_BEARD]
    str x20, [x21, #WT_STRUCT]
    mov x0, x20
    LEAVE
calloc1:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x1, x0
    mov w0, #1
    bl _wa_calloc
    cbz x0, Loom
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- seeds

; seed_salt(LR*, x1 seed, w2 x, w3 z, w4 salt): setLargeFeatureWithSalt
seed_salt:
    MOV64 x9, 341873128712
    MOV64 x10, 132897987541
    sxtw x2, w2
    sxtw x3, w3
    madd x1, x2, x9, x1
    madd x1, x3, x10, x1
    add x1, x1, w4, sxtw
    b _lr_seed
; _sg_large_seed(LR*, x1 seed, w2 x, w3 z): setLargeFeatureSeed
FN _sg_large_seed
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    str x23, [sp, #48]
    mov x19, x0
    mov x20, x1
    sxtw x21, w2
    sxtw x22, w3
    bl _lr_seed
    mov x0, x19
    bl _lr_long
    mul x21, x21, x0
    mov x0, x19
    bl _lr_long
    mul x22, x22, x0
    eor x1, x21, x22
    eor x1, x1, x20
    mov x0, x19
    ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #64
    b _lr_seed

; ---------------------------------------------------------------- where sets start

; allows(SG*, x1 SS*, w2 cx, w3 cz) -> w0: candidate_allows_start for a chunk the placement names
allows:
    ENTER 32
    mov x20, x0
    mov x21, x1
    mov w22, w2
    mov w23, w3
    ldr x9, [x20, #SG_WG]
    ldr x24, [x9, #WG_SEED]
    ldr s8, [x21, #SS_FREQ]
    fmov s0, #1.0
    fcmp s8, s0
    b.ge 5f
    mov x0, sp
    mov x1, x24
    mov w2, w22
    mov w3, w23
    ldrb w9, [x21, #SS_REDUCE]
    cmp w9, #1
    b.eq 1f
    b.hi 2f
    ldr w2, [x21, #SS_SALT]         ; the default puts the salt where x belongs
    mov w3, w22
    mov w4, w23
    bl seed_salt
    b 3f
1:  asr w9, w22, #4
    asr w10, w23, #4
    eor w9, w9, w10, lsl #4
    sxtw x9, w9
    eor x1, x9, x24
    bl _lr_seed
    mov x0, sp
    bl _lr_int
    fmov s0, #1.0
    fdiv s0, s0, s8
    fcvtzs w1, s0
    mov x0, sp
    bl _lr_bound
    cbnz w0, 8f
    b 5f
2:  cmp w9, #2
    b.ne 4f
    MOV32 w4, 10387320
    bl seed_salt
3:  mov x0, sp
    bl _lr_float
    fcmp s0, s8
    b.pl 8f
    b 5f
4:  bl _sg_large_seed
    mov x0, sp
    bl _lr_double
    fcvt d1, s8
    fcmp d0, d1
    b.pl 8f
5:  ldrh w0, [x21, #SS_EXCL]
    mov w9, #0xffff
    cmp w0, w9
    b.eq 7f
    bl ss_at
    mov x1, x0
    ldrh w9, [x21, #SS_RANGE]
    sub w2, w22, w9
    add w3, w22, w9
    sub w4, w23, w9
    add w5, w23, w9
    mov x0, x20
    mov x6, #0
    bl candidates
    cbnz w0, 8f
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; candidates(SG*, x1 SS*, w2 min cx, w3 max cx, w4 min cz, w5 max cz, x6 CA *out or NULL, w7 set number) -> w0 count:
; the start chunks of a set in a rectangle. Without out it stops at the first one. At most MAXCAND/2 of them.
; A set of rings needs their positions: only _sg_begin asks for those, after rings_near.
candidates:
    ENTER 64
    mov x20, x0
    mov x21, x1
    stp w2, w3, [sp]
    stp w4, w5, [sp, #8]
    mov x22, x6
    str w7, [sp, #16]
    mov w23, #0
    ldrb w9, [x21, #SS_KIND]
    cbnz w9, 6f
    ldr w24, [x21, #SS_A]
    mov w0, w2
    bl divf
    mov w25, w0                     ; gx
1:  mul w9, w25, w24
    ldr w10, [sp, #4]
    cmp w9, w10
    b.gt 9f
    ldr w0, [sp, #8]
    bl divf
    mov w26, w0                     ; gz
2:  mul w9, w26, w24
    ldr w10, [sp, #12]
    cmp w9, w10
    b.gt 5f
    bl potential
    ldp w11, w12, [sp]
    cmp w2, w11
    ccmp w2, w12, #0, ge
    b.gt 4f
    ldp w11, w12, [sp, #8]
    cmp w3, w11
    ccmp w3, w12, #0, ge
    b.gt 4f
    bl 7f
4:  add w26, w26, #1
    b 2b
5:  add w25, w25, #1
    b 1b
    ; rings
6:  ldr x24, [x20, #SG_RINGS]
    ldr w25, [x20, #SG_NRINGS]
    cbz w25, 9f
1:  ldr w9, [x24, #RN_DONE]
    cbz w9, 2f
    ldp w2, w3, [x24, #RN_FX]
    ldp w11, w12, [sp]
    cmp w2, w11
    ccmp w2, w12, #0, ge
    b.gt 2f
    ldp w11, w12, [sp, #8]
    cmp w3, w11
    ccmp w3, w12, #0, ge
    b.gt 2f
    bl 7f
2:  add x24, x24, #RN_BYTES
    subs w25, w25, #1
    b.ne 1b
9:  mov w0, w23
    LEAVE
; w2, w3 = chunk inside the rectangle: takes it when the other rules allow it
7:  stp x29, x30, [sp, #-32]!
    stp w2, w3, [sp, #16]
    mov x0, x20
    mov x1, x21
    bl allows
    ldp w2, w3, [sp, #16]
    ldp x29, x30, [sp], #32
    cbz w0, 8f
    cbz x22, 6f
    ldr w9, [sp, #16]
    stp w2, w3, [x22]
    str w9, [x22, #8]
    add x22, x22, #CA_BYTES
    add w23, w23, #1
    cmp w23, #MAXCAND/2
    b.hs Lbad
8:  ret
6:  mov w0, #1
    LEAVE
; x20 SG, x21 SS, w24 its spacing, w25 gx, w26 gz -> w2, w3 the one chunk of that cell (potential_chunk)
potential:
    ldr w9, [x21, #SS_B]
    sub w10, w24, w9
    mul w2, w25, w24
    mul w3, w26, w24
    cmp w10, #1
    b.ne 1f
    ret                             ; one place: every draw is 0
1:  ENTER 32
    mov w27, w10                    ; limit
    mov x0, sp
    ldr x9, [x20, #SG_WG]
    ldr x1, [x9, #WG_SEED]
    mov w2, w25
    mov w3, w26
    ldr w4, [x21, #SS_SALT]
    bl spread
    madd w2, w25, w24, w0
    madd w3, w26, w24, w1
    LEAVE
; w0 floor-divided by w24. Clobbers w9, w10
divf:
    sdiv w9, w0, w24
    msub w10, w9, w24, w0
    cmp w10, #0
    csetm w10, lt
    add w0, w9, w10
    ret
; spread(LR*, seed, w2 gx, w3 gz, w4 salt), w27 = limit, x21 = SS -> w0, w1 the chunk inside the cell
spread:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x22, x23, [sp, #32]
    mov x19, x0
    bl seed_salt
    ldrb w22, [x21, #SS_TRI]
    bl 1f
    mov w20, w0
    bl 1f
    mov w1, w0
    mov w0, w20
    ldp x19, x20, [sp, #16]
    ldp x22, x23, [sp, #32]
    ldp x29, x30, [sp], #48
    ret
1:  str x30, [sp, #-16]!
    mov x0, x19
    mov w1, w27
    bl _lr_bound
    cbz w22, 2f
    mov w23, w0
    mov x0, x19
    mov w1, w27
    bl _lr_bound
    add w0, w0, w23
    lsr w0, w0, #1
2:  ldr x30, [sp], #16
    ret

; rings_near(SW*, w1 cx, w2 cz, w3 margin): finds the ring positions that may lie within margin chunks of a chunk.
; Each is found once: 57 x 57 biomes, on the worker that first comes near.
.set RSPAN, 57
rings_near:
    ENTER 80
    mov x19, x0
    mov w21, w1
    mov w22, w2
    add w23, w3, #(28*4 + 8 + 15)/16
    ldr x20, [x19, #SW_SG]
    ldr w24, [x20, #SG_NRINGS]
    cbz w24, 9f
    ldr x25, [x20, #SG_RINGS]
1:  ldp w9, w10, [x25, #RN_X]
    subs w9, w9, w21
    cneg w9, w9, mi
    subs w10, w10, w22
    cneg w10, w10, mi
    cmp w9, w23
    ccmp w10, w23, #0, le
    b.gt 2f
    add x9, x25, #RN_DONE
    ldar w9, [x9]
    cbnz w9, 2f
    mov x0, x19
    mov x1, x25
    bl ring_find
2:  add x25, x25, #RN_BYTES
    subs w24, w24, #1
    b.ne 1b
9:  LEAVE

; ring_find(SW*, RN*): RingSearch::find
ring_find:
    ENTER 128
    mov x19, x0
    mov x25, x1
    ldr x20, [x19, #SW_SG]
    ldr x21, [x19, #SW_WG]
    ldr x22, [x19, #SW_WT]
    ldr x22, [x22, #WT_SCC]
    MOV32 w0, RSPAN*RSPAN*4*6
    bl _malloc                      ; the six climates of every place
    cbz x0, Loom
    mov x23, x0
    ldp w9, w10, [x25, #RN_X]
    lsl w9, w9, #4
    lsl w10, w10, #4
    add w9, w9, #8
    add w10, w10, #8
    asr w26, w9, #2
    asr w27, w10, #2
    sub w26, w26, #28               ; first quarter
    sub w27, w27, #28
    mov w9, #RSPAN
    mov w10, #1
    stp w9, w10, [sp, #32]
    str w9, [sp, #40]
    lsl w11, w26, #2
    lsl w12, w27, #2
    stp w11, wzr, [sp, #44]
    str w12, [sp, #52]
    mov w9, #4
    stp w9, w9, [sp, #56]
    str w9, [sp, #64]
    ; volumes round their output up to four values
    mov w0, #RSPAN*RSPAN*4 + 32
    bl _malloc
    cbz x0, Loom
    mov x24, x0
    mov x0, x22
    bl _dn_reset
    mov w28, #0
1:  ADR x9, Laxes
    ldr w9, [x9, w28, uxtw #2]
    add x9, x21, x9, lsl #2
    ldr w1, [x9, #WG_NODES]
    mov x0, x22
    add x2, sp, #32
    mov x3, x24
    bl _den_volume
    add x10, x23, w28, uxtw #2
    mov x11, x24
    mov w12, #RSPAN*RSPAN
    MOV32 w9, 0x461c4000            ; 10000
    fmov s31, w9
2:  ldr s0, [x11], #4
    bl quant
    str w9, [x10], #24
    subs w12, w12, #1
    b.ne 2b
    add w28, w28, #1
    cmp w28, #6
    b.ne 1b
    mov x0, x24
    bl _free
    ; the preferred biomes of the only set with rings
    mov w28, #0
3:  mov w0, w28
    bl ss_at
    ldrb w11, [x0, #SS_KIND]
    add w28, w28, #1
    cbz w11, 3b
4:  add x24, x0, #SS_PREF
    mov x0, sp
    ldr x1, [x25, #RN_SEED]
    bl _lr_seed
    mov w28, #0                     ; found
    ldp w9, w10, [x25, #RN_X]
    stp w9, w10, [sp, #72]
    str wzr, [sp, #80]              ; dz
5:  str wzr, [sp, #84]              ; dx
6:  ldp w9, w10, [sp, #80]
    mov w11, #RSPAN
    madd w9, w10, w11, w9           ; x*57 + z
    mov w11, #24
    umaddl x1, w9, w11, x23
    mov x0, x21
    bl _cl_search
    BITS x24, 0, 9, 10
    b.eq 8f
    cbz w28, 7f
    mov x0, sp
    add w1, w28, #1
    bl _lr_bound
    cbnz w0, 1f
7:  ldp w9, w10, [sp, #80]
    add w10, w10, w26
    add w9, w9, w27
    asr w10, w10, #2                ; quarter to chunk
    asr w9, w9, #2
    stp w10, w9, [sp, #72]
1:  add w28, w28, #1
8:  ldr w9, [sp, #84]
    add w9, w9, #1
    str w9, [sp, #84]
    cmp w9, #RSPAN
    b.ne 6b
    ldr w9, [sp, #80]
    add w9, w9, #1
    str w9, [sp, #80]
    cmp w9, #RSPAN
    b.ne 5b
    mov x0, x23
    bl _free
    ldp w9, w10, [sp, #72]
    stp w9, w10, [x25, #RN_FX]      ; two workers find the same
    mov w9, #1
    add x10, x25, #RN_DONE
    stlr w9, [x10]
    LEAVE
; s0 climate, s31 10000 -> w9 quantized, kept within +-2^20 as climate.s does. Clobbers x16.
quant:
    fmul s0, s0, s31
    fcvtzs x9, s0
    mov x16, #0x100000
    cmp x9, x16
    csel x9, x9, x16, lt
    cmn x9, x16
    csneg x9, x9, x16, gt
    ret

; ---------------------------------------------------------------- biomes

; _sg_biome(SW*, w1 qx, w2 qy, w3 qz) -> w0 biome of a quarter
FN _sg_biome
    ENTER 32
    mov x19, x0
    ldr x20, [x19, #SW_WG]
    ldr x21, [x19, #SW_WT]
    ldr x21, [x21, #WT_SCC]
    ldr w9, [x20, #WG_DIM]
    cmp w9, #2
    b.eq 5f
    lsl w22, w1, #2
    lsl w23, w2, #2
    lsl w24, w3, #2
    mov w25, #0
    add x12, x19, #SW_MOK
    ldp w9, w10, [x12]
    ldr w11, [x12, #8]
    cmp w10, w1
    ccmp w11, w3, #0, eq
    ccmp w9, #0, #4, eq
    b.eq 1f
    ldr w9, [x20, #WG_DMINY]        ; asked before?
    sub w9, w2, w9, asr #2
    cmp w9, #128
    b.hs 2f
    add x10, x19, #SW_MBIO
    ldrh w0, [x10, w9, uxtw #1]
    mov w11, #0xffff
    cmp w0, w11
    b.eq 2f
    LEAVE
2:  ldur q0, [x12, #SW_MCL-SW_MOK]  ; all but the depth is the same over the whole column
    ldr w9, [x19, #SW_MCL+16]
    str q0, [sp]
    str w9, [sp, #16]
    mov w25, #5
1:  ADR x9, Laxes
    ldr w9, [x9, w25, uxtw #2]
    add x9, x20, x9, lsl #2
    ldr w1, [x9, #WG_NODES]
    mov x0, x21
    mov w2, w22
    mov w3, w23
    mov w4, w24
    bl _den_value
    MOV32 w9, 0x461c4000
    fmov s31, w9
    bl quant
    str w9, [sp, x25, lsl #2]
    add w25, w25, #1
    cmp w25, #6
    b.ne 1b
    ldr q0, [sp]
    ldr w9, [sp, #16]
    add x12, x19, #SW_MOK
    stur q0, [x12, #SW_MCL-SW_MOK]
    str w9, [x19, #SW_MCL+16]
    asr w10, w22, #2
    asr w11, w24, #2
    mov w9, #1
    ldp w13, w14, [x12]
    ldr w15, [x12, #8]
    cmp w14, w10
    ccmp w15, w11, #0, eq
    ccmp w13, #0, #4, eq
    b.ne 3f
    movi v0.16b, #255               ; another column
    add x13, x19, #SW_MBIO
    .rept 4
    stp q0, q0, [x13], #32
    stp q0, q0, [x13], #32
    .endr
    stp w9, w10, [x12]
    str w11, [x12, #8]
    mov x0, x20                     ; nearly all of the search is the same for the whole column too
    mov x1, sp
    add x2, x19, #SW_KEYS
    bl _cl_keys
3:  mov x0, x20
    add x1, x19, #SW_KEYS
    ldr w2, [sp, #20]
    bl _cl_depth
    ldr w9, [x20, #WG_DMINY]
    sub w9, w23, w9
    asr w9, w9, #2
    cmp w9, #128
    b.hs 4f
    add x10, x19, #SW_MBIO
    strh w0, [x10, w9, uxtw #1]
4:  LEAVE
    ; EndBiomeSource: one answer per chunk
5:  ldr x22, [x19, #SW_SG]
    add x22, x22, #SG_END
    asr w9, w1, #2
    asr w10, w3, #2
    smull x11, w9, w9
    smaddl x11, w10, w10, x11
    cmp x11, #1, lsl #12
    b.gt 6f
    ldr w0, [x22]
    LEAVE
6:  lsl w3, w2, #2
    lsl w2, w9, #4
    add w2, w2, #8
    lsl w4, w10, #4
    add w4, w4, #8
    ldr w1, [x20, #WG_NODES + 4*RF_EROSION]
    mov x0, x21
    bl _den_value
    mov w10, #1
    fmov s1, #0.25
    fcmp s0, s1
    b.gt 7f
    MOV32 w11, 0xbd800000           ; -0.0625
    fmov s1, w11
    mov w10, #2
    fcmp s0, s1
    b.ge 7f
    MOV32 w11, 0xbe600000           ; -0.21875
    fmov s1, w11
    fcmp s0, s1
    mov w10, #4
    mov w11, #3
    csel w10, w11, w10, mi
7:  ldr w0, [x22, x10, lsl #2]
    LEAVE

; _sg_biome_ok(SW*, w1 x, w2 y, w3 z) -> w0 1: the biome of that block's quarter is one of the structure's (SW_SD)
FN _sg_biome_ok
    ldr w9, [x0, #SW_LIVE]
    cmp w9, #3
    b.eq 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    asr w1, w1, #2
    asr w2, w2, #2
    asr w3, w3, #2
    bl _sg_biome
    ldr x9, [x19, #SW_SD]
    add x9, x9, #SD_BIOMES
    BITS x9, 0, 10, 11
    cset w0, ne
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
9:  mov w0, #1
    ret

; _sg_column_ok(SW*, w1 x, w2 z, w3 min y, w4 max y) -> w0 1: a quarter of the column has one of the structure's biomes
FN _sg_column_ok
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    asr w22, w3, #2
    asr w23, w4, #2
    mov w24, #16                    ; from the sea level up first: where most of them are
    cmp w24, w22
    csel w24, w22, w24, lt
    cmp w24, w23
    csel w24, w22, w24, gt
    mov w25, w24
1:  mov x0, x19
    mov w1, w20
    lsl w2, w25, #2
    mov w3, w21
    bl _sg_biome_ok
    cbnz w0, 9f
    add w25, w25, #1
    cmp w25, w23
    csel w25, w25, w22, le
    cmp w25, w24
    b.ne 1b
9:  LEAVE

; ---------------------------------------------------------------- heights of a column, without a chunk

; _sg_column(SW*, w1 x, w2 z) -> x0 float* final density of the column from WG_MINY up
FN _sg_column
    ENTER 48
    ldp w9, w10, [x0, #SW_COLX]
    ldr w11, [x0, #SW_COLOK]
    cmp w9, w1
    ccmp w10, w2, #0, eq
    ccmp w11, #0, #4, eq
    b.ne 9f
    mov x19, x0
    stp w1, w2, [x19, #SW_COLX]
    mov w9, #1
    stp w9, wzr, [x19, #SW_COLOK]
    ldr x20, [x19, #SW_WG]
    ldp w10, w11, [x20, #WG_MINY]
    stp w9, w11, [sp]               ; 1 x height x 1
    stp w9, w1, [sp, #8]
    stp w10, w2, [sp, #16]
    stp w9, w9, [sp, #24]
    str w9, [sp, #32]
    ldr x21, [x19, #SW_WT]
    ldr x0, [x21, #WT_SC]
    bl _dn_reset
    ldr x0, [x21, #WT_SC]
    ldr w1, [x20, #WG_NODES + 4*RF_FINAL]
    mov x2, sp
    ldr x3, [x19, #SW_COL]
    bl _den_volume
    mov x0, x19
9:  ldr x0, [x0, #SW_COL]
    LEAVE

; _sg_state(SW*, w1 y) -> w0 state at y in the column _sg_column was asked for, -1 = the dimension's rock
FN _sg_state
    ldr x9, [x0, #SW_WG]
    ldr w9, [x9, #WG_MINY]
    sub w9, w1, w9
    ldr x10, [x0, #SW_COL]
    ldr s0, [x10, w9, uxtw #2]
    fcmp s0, #0.0
    b.le 1f
    mov w0, #-1
    ret
1:  stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str d8, [sp, #32]
    mov x19, x0
    mov w20, w1
    fcvt d8, s0
    ldr w9, [x19, #SW_AQOK]
    cbnz w9, 2f
    mov w9, #1
    str w9, [x19, #SW_AQOK]
    ldr x0, [x19, #SW_WT]
    ldp w1, w2, [x19, #SW_COLX]
    bl _wt_column
2:  ldr x0, [x19, #SW_WT]
    ldp w1, w3, [x19, #SW_COLX]
    mov w2, w20
    fmov d0, d8
    bl _aq_at
    ldr d8, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; _sg_height(SW*, w1 x, w2 z, w3 1 WORLD_SURFACE_WG, 2 OCEAN_FLOOR_WG) -> w0 first free y above the ground
; (base_height). The lowest y of the dimension when there is none.
FN _sg_height
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    and w9, w1, #7
    bfi w9, w2, #3, #3
    ldr x23, [x19, #SW_HTAB]
    add x23, x23, x9, lsl #4
    ldp w10, w11, [x23, #HC_X]
    cmp w10, w1
    ccmp w11, w2, #0, eq
    b.ne 1f
    ldp w0, w9, [x23, #HC_SURF]
    cmp w22, #2
    b.ne 9f
    mov w0, w9
    mov w10, #0x7fffffff
    cmp w0, w10
    b.ne 9f
1:  mov x0, x19
    mov w1, w20
    mov w2, w21
    bl _sg_column
    ldr x24, [x19, #SW_WG]
    ldr w25, [x24, #WG_DMINY]
    stp w20, w21, [x23, #HC_X]
    stp w25, w25, [x23, #HC_SURF]
    ldp w26, w27, [x24, #WG_MINY]
    add w27, w27, w26               ; y + 1
    mov w28, #0
2:  cmp w27, w26
    b.le 8f
    mov x0, x19
    sub w1, w27, #1
    bl _sg_state
    tbnz w0, #31, 5f
    cbnz w28, 4f
    ldr w9, [x24, #WG_AIR]
    cmp w0, w9
    b.eq 4f
    str w27, [x23, #HC_SURF]        ; a fluid
    mov w28, #1
    cmp w22, #2
    b.eq 4f
    mov w9, #0x7fffffff
    str w9, [x23, #HC_FLOOR]
    b 8f
4:  sub w27, w27, #1
    b 2b
5:  str w27, [x23, #HC_FLOOR]
    cbnz w28, 8f
    str w27, [x23, #HC_SURF]
8:  ldp w0, w9, [x23, #HC_SURF]
    cmp w22, #2
    csel w0, w9, w0, eq
9:  LEAVE

; _sg_center(SW*, w1 1 WORLD_SURFACE_WG, 2 OCEAN_FLOOR_WG) -> w0 y, w1 1: top_of_chunk_center of SW_CX, SW_CZ;
; w1 = 0 when no biome of the column fits
FN _sg_center
    ENTER
    mov x19, x0
    mov w20, w1
    ldp w21, w22, [x19, #SW_CX]
    lsl w21, w21, #4
    lsl w22, w22, #4
    add w21, w21, #8
    add w22, w22, #8
    mov x0, x19
    mov w1, w21
    mov w2, w22
    ldr x9, [x19, #SW_WG]
    ldp w3, w4, [x9, #WG_DMINY]
    add w4, w4, w3
    sub w4, w4, #1
    sub w3, w3, #1
    bl _sg_column_ok
    cbz w0, 9f
    mov x0, x19
    mov w1, w21
    mov w2, w22
    mov w3, w20
    bl _sg_height
    sub w0, w0, #1
    mov w1, #1
    LEAVE
9:  mov w1, #0
    LEAVE

; ---------------------------------------------------------------- pieces under construction

; _sg_piece(SW*) -> x0 PI*, a new zeroed piece at the end of SW_PC. Older PI* are void afterwards.
FN _sg_piece
    ldp w9, w10, [x0, #SW_NPC]
    cmp w9, w10
    b.hs 2f
1:  ldr x11, [x0, #SW_PC]
    add x11, x11, x9, lsl #7
    add w9, w9, #1
    str w9, [x0, #SW_NPC]
    mov x0, x11
    movi v0.16b, #0
    stp q0, q0, [x0]
    stp q0, q0, [x0, #32]
    stp q0, q0, [x0, #64]
    stp q0, q0, [x0, #96]
    mov w9, #255
    strb w9, [x0, #PI_ORI]
    ret
2:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    lsl w1, w10, #1
    mov w9, #64
    cmp w1, w9
    csel w1, w1, w9, hi
    str w1, [x19, #SW_CAPPC]
    lsl x1, x1, #7
    lsl x2, x10, #7
    ldr x0, [x19, #SW_PC]
    bl grow
    str x0, [x19, #SW_PC]
    mov x0, x19
    ldr w9, [x0, #SW_NPC]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    b 1b

; grow(x0 old block or 0, x1 bytes, x2 bytes used) -> x0: in the world's zone
grow:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov x20, x2
    mov x0, x1
    bl _wa_malloc
    cbz x0, Loom
    mov x21, x0
    cbz x19, 1f
    mov x1, x19
    mov x2, x20
    bl _memcpy
    mov x0, x19
    bl _free
1:  mov x0, x21
    ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; _sg_junction(SW*, w1 piece, w2 source x, w3 ground y, w4 source z, w5 delta y, w6 projection): appends to a piece
FN _sg_junction
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    mov w25, w6
    ldp w26, w10, [x19, #SW_NJU]
    cmp w26, w10
    b.lo 1f
    lsl w1, w10, #1
    mov w9, #64
    cmp w1, w9
    csel w1, w1, w9, hi
    str w1, [x19, #SW_CAPJU]
    ldr x0, [x19, #SW_JU]
    mov w9, #JU_BYTES
    umull x1, w1, w9
    umull x2, w10, w9
    bl grow
    str x0, [x19, #SW_JU]
1:  ldr x9, [x19, #SW_JU]
    mov w10, #JU_BYTES
    umaddl x11, w26, w10, x9
    stp w21, w22, [x11, #JU_X]
    stp w23, w24, [x11, #JU_Z]
    stp w25, wzr, [x11, #JU_PROJ]
    add w26, w26, #1
    str w26, [x19, #SW_NJU]
    ldr x12, [x19, #SW_PC]
    add x12, x12, x20, lsl #7
    ldr w13, [x12, #PI_JTAIL]
    str w26, [x12, #PI_JTAIL]
    cbz w13, 2f
    sub w13, w13, #1
    umaddl x11, w13, w10, x9
    str w26, [x11, #JU_NEXT]
    LEAVE
2:  str w26, [x12, #PI_JHEAD]
    LEAVE

; ---------------------------------------------------------------- starts

; hash of w1 set, w2 cx, w3 cz -> x9 address of the bucket. x20 = SG
.macro BUCKET
    MOV32 w9, 0x9e3779b1
    mul w10, w2, w9
    add w10, w10, w3
    mul w10, w10, w9
    add w10, w10, w1
    mul w10, w10, w9
    lsr w10, w10, #20
    ldr x9, [x20, #SG_BUCK]
    add x9, x9, x10, lsl #3
.endm

; start_get(SW*, w1 set, w2 cx, w3 cz) -> x0 SR* there is and now has one more pin, or 0
start_get:
    ENTER
    mov x19, x0
    mov w21, w1
    mov w22, w2
    mov w23, w3
    ldr x20, [x19, #SW_SG]
    add x0, x20, #SG_LOCK
    bl _pthread_mutex_lock
1:  mov w1, w21
    mov w2, w22
    mov w3, w23
    BUCKET
    mov x24, x9
    ldr x25, [x24]
2:  cbz x25, 4f
    ldp w9, w10, [x25, #SR_CX]
    ldp w11, w12, [x25, #SR_SET]
    cmp w9, w22
    ccmp w10, w23, #0, eq
    ccmp w11, w21, #0, eq
    b.eq 3f
    ldr x25, [x25, #SR_NEXT]
    b 2b
3:  cbnz w12, 5f
    add x0, x20, #SG_COND           ; another worker is making it
    add x1, x20, #SG_LOCK
    bl _pthread_cond_wait
    b 1b
4:  ; make it
    mov w0, #SR_BYTES
    bl calloc1
    mov x25, x0
    stp w22, w23, [x25, #SR_CX]
    str w21, [x25, #SR_SET]
    ldr x9, [x24]
    str x9, [x25, #SR_NEXT]
    str x25, [x24]
    ldr w9, [x20, #SG_COUNT]
    add w9, w9, #1
    str w9, [x20, #SG_COUNT]
    add x0, x20, #SG_LOCK
    bl _pthread_mutex_unlock
    mov x0, x19
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl start_make
    mov x26, x0
    cbz x0, Lsg_made
    mov x1, x0
    mov x0, x19
    bl start_saved
Lsg_made:
    add x0, x20, #SG_LOCK
    bl _pthread_mutex_lock
    mov w9, #1
    cbz x26, 6f
    ; the finished block takes the place of the marker
7:  ldr x9, [x24]
    cmp x9, x25
    b.eq 8f
    mov x24, x9                     ; SR_NEXT is the first field
    b 7b
8:  ldr x9, [x25, #SR_NEXT]
    str x9, [x26, #SR_NEXT]
    str x26, [x24]
    mov x0, x25
    bl _free
    mov x25, x26
    mov w9, #2
6:  str w9, [x25, #SR_STATE]
    add x0, x20, #SG_COND
    bl _pthread_cond_broadcast
5:  ldr w9, [x20, #SG_CLOCK]
    str w9, [x25, #SR_USED]
    ldr w9, [x25, #SR_STATE]
    mov x26, #0
    cmp w9, #2
    b.ne 9f
    mov x26, x25
    ldr w9, [x25, #SR_PINS]
    add w9, w9, #1
    str w9, [x25, #SR_PINS]
9:  add x0, x20, #SG_LOCK
    bl _pthread_mutex_unlock
    mov x0, x26
    LEAVE

; start_saved(SW*, SR*): a start that was made anew takes over what a save says of its pieces: heights they settled at, spawners and
; chests that are there. The save is the entry "structures" of its chunk (terrain.rs, StructureStart::load); a start whose
; pieces are not the same ones stays as the seed gives it. Pieces of pools, portals, fossils, monuments, cities and mansions
; have nothing that changes
start_saved:
    ENTER 5*NV_SIZE+NI_SIZE         ; the entry, starts, this one, Children, a child
    mov x19, x1
    ldr x20, [x0, #SW_SG]
    ldr x21, [x19, #SR_PC]
    ldrb w9, [x21, #PI_KIND]
    MOV32 w10, (1<<PK_POOL)|(1<<PK_PORTAL)|(1<<PK_FOSSIL)|(1<<PK_MONUMENT)|(1<<PK_CITY)|(1<<PK_MANSION)
    lsr w10, w10, w9
    tbnz w10, #0, 9f
    ldp w0, w1, [x19, #SR_CX]
    CSTR x2, "structures"
    GOT x16, _save_entry_get
    blr x16
    cbz x0, 9f
    mov x22, x0
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nbtr_root
    cbz w0, 8f
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "starts"
    bl _nbtr_get
    cbz w0, 8f
    ldr x0, [x20, #SG_WG]
    ldr w1, [x19, #SR_SD]
    bl _sg_name
    mov x2, x0
    add x0, sp, #2*NV_SIZE
    add x1, sp, #NV_SIZE
    bl _nbtr_get
    cbz w0, 8f
    add x0, sp, #3*NV_SIZE
    add x1, sp, #2*NV_SIZE
    CSTR x2, "Children"
    bl _nbtr_get
    cbz w0, 8f
    mov w25, #0                     ; first only looks
1:  add x0, sp, #5*NV_SIZE
    add x1, sp, #3*NV_SIZE
    bl _nbtr_iter
    mov x23, x21
    ldr w24, [x19, #SR_NPC]
2:  add x0, sp, #5*NV_SIZE
    add x1, sp, #4*NV_SIZE
    bl _nbtr_next
    cbz w24, 3f
    cbz w0, 8f                      ; too few
    mov x0, x23
    add x1, sp, #4*NV_SIZE
    mov w2, w25
    bl _sp_saved
    cbz w0, 8f
    add x23, x23, #PI_BYTES
    sub w24, w24, #1
    b 2b
3:  cbnz w0, 8f                     ; too many
    add w25, w25, #1
    cmp w25, #2
    b.lo 1b
8:  mov x0, x22
    bl _free
9:  LEAVE

; start_state(SR*) -> x0 a number of what placing pieces can change. Leaf
start_state:
    ldr x9, [x0, #SR_PC]
    ldr w10, [x0, #SR_NPC]
    mov x0, #0
1:  ldp x11, x12, [x9, #PI_D]
    ldr w13, [x9, #PI_BOX+4]
    ldr w14, [x9, #PI_D+16]
    eor x0, x11, x0, ror #7
    eor x0, x12, x0, ror #7
    orr x13, x14, x13, lsl #32
    eor x0, x13, x0, ror #7
    add x9, x9, #PI_BYTES
    subs w10, w10, #1
    b.ne 1b
    ret

; start_make(SW*, w1 set, w2 cx, w3 cz) -> x0 a finished SR* or 0: create_starts for one set
start_make:
    ENTER 32 + 256
    mov x19, x0
    mov w22, w1
    stp w2, w3, [x19, #SW_CX]
    ldr x20, [x19, #SW_SG]
    ; the shared parts of the terrain worker
    str wzr, [x19, #SW_COLOK]
    mov w0, w1
    bl ss_at
    mov x21, x0
    ldrb w23, [x21, #SS_N]
    ldr w9, [x21, #SS_LIST]
    ldr x10, [x20, #SG_SEC]
    add x24, x10, x9
    cmp w23, #1
    b.ne 1f
    ldrh w1, [x24]
    mov x0, x19
    bl generate
    cbnz x0, 9f
    LEAVE
1:  ; draw one by weight; when it does not fit, draw among the others
    add x9, sp, #32
    mov w10, w23
    mov w25, #0                     ; total weight
2:  ldr w11, [x24], #4
    str w11, [x9], #4
    add w25, w25, w11, lsr #16
    subs w10, w10, #1
    b.ne 2b
    mov x0, sp
    ldr x9, [x19, #SW_WG]
    ldr x1, [x9, #WG_SEED]
    ldp w2, w3, [x19, #SW_CX]
    bl _sg_large_seed
3:  mov x0, sp
    mov w1, w25
    bl _lr_bound
    add x26, sp, #32
4:  ldr w11, [x26], #4
    subs w0, w0, w11, lsr #16
    b.pl 4b
    sub x26, x26, #4
    ldrh w1, [x26]
    lsr w9, w11, #16
    sub w25, w25, w9
    mov x0, x19
    bl generate
    cbnz x0, 9f
    subs w23, w23, #1
    b.eq 8f
    add x9, sp, #32                 ; closes the gap
    add x9, x9, w23, uxtw #2
5:  cmp x26, x9
    b.hs 3b
    ldr w10, [x26, #4]
    str w10, [x26], #4
    b 5b
8:  mov x0, #0
    LEAVE
9:  str w22, [x0, #SR_SET]
    LEAVE

; generate(SW*, w1 structure) -> x0 SR* or 0
generate:
    ENTER
    mov x19, x0
    mov w21, w1
    ldr x20, [x19, #SW_SG]
    ldr x9, [x20, #SG_SD]
    mov w10, #SD_BYTES
    umaddl x22, w1, w10, x9
    str x22, [x19, #SW_SD]
    ; vanilla asks for the biomes later, but a structure of another dimension can never fit
    ldp q0, q1, [x22, #SD_BIOMES]
    ldp q2, q3, [x20, #SG_BIO]
    and v0.16b, v0.16b, v2.16b
    and v1.16b, v1.16b, v3.16b
    orr v0.16b, v0.16b, v1.16b
    umaxv s0, v0.4s
    fmov w9, s0
    ldr w10, [x19, #SW_LIVE]
    cmp w10, #3
    ccmp w9, #0, #0, ne             ; any will do, or one of them is here
    b.eq 8f
    str wzr, [x19, #SW_NPC]
    str wzr, [x19, #SW_NJU]
    add x0, x19, #SW_LR
    ldr x9, [x19, #SW_WG]
    ldr x1, [x9, #WG_SEED]
    ldp w2, w3, [x19, #SW_CX]
    bl _sg_large_seed
    mov x0, x19
    ldrb w9, [x22, #SD_KIND]
    cbnz w9, 1f
    bl _jig_start
    b 2f
1:  bl _sp_start
2:  cbz w0, 8f
    ldr w23, [x19, #SW_NPC]
    cbz w23, 8f
    ; one block: SR, pieces, junctions
    ldr w24, [x19, #SW_NJU]
    lsl w25, w23, #7
    mov w9, #JU_BYTES
    mul w26, w24, w9
    add w0, w25, w26
    add w0, w0, #SR_BYTES
    bl calloc1
    mov x27, x0
    ldp w9, w10, [x19, #SW_CX]
    stp w9, w10, [x27, #SR_CX]
    stp w21, w23, [x27, #SR_SD]
    add x0, x27, #SR_BYTES
    str x0, [x27, #SR_PC]
    add x9, x0, x25
    str x9, [x27, #SR_JU]
    ldr x1, [x19, #SW_PC]
    mov x2, x25
    bl _memcpy
    ldr x0, [x27, #SR_JU]
    ldr x1, [x19, #SW_JU]
    mov x2, x26
    cbz x2, 3f
    bl _memcpy
3:  add x0, x27, #SR_LOCK
    mov x1, #0
    bl _pthread_mutex_init
    ; boxes
    ldr x9, [x27, #SR_PC]
    ldr q0, [x9]
    ldr d1, [x9, #16]
    add x10, x27, #SR_PBOX
    str q0, [x10]
    str d1, [x10, #16]
4:  ldp w11, w12, [x9]
    ldp w13, w14, [x9, #8]
    ldp w15, w16, [x9, #16]
    MINF w11, 0
    MINF w12, 4
    MINF w13, 8
    MAXF w14, 12
    MAXF w15, 16
    MAXF w16, 20
    add x9, x9, #PI_BYTES
    subs w23, w23, #1
    b.ne 4b
    ldrb w9, [x22, #SD_ADAPT]
    cmp w9, #0
    mov w9, #12
    csel w9, wzr, w9, eq
    add x11, x27, #SR_BOX
    mov w12, #6
5:  ldr w13, [x10], #4
    cmp w12, #3
    cneg w14, w9, hi
    add w13, w13, w14
    str w13, [x11], #4
    subs w12, w12, #1
    b.ne 5b
    mov x0, x27
    LEAVE
8:  mov x0, #0
    LEAVE

; ---------------------------------------------------------------- which starts reach a chunk

; unpin(SW*): gives the starts of the last chunk back and drops old ones when there are many
unpin:
    ENTER
    mov x19, x0
    ldr x20, [x19, #SW_SG]
    str wzr, [x19, #SW_REFOK]
    add x0, x20, #SG_LOCK
    bl _pthread_mutex_lock
    ldr w9, [x20, #SG_CLOCK]
    add w21, w9, #1
    str w21, [x20, #SG_CLOCK]
    ldr w10, [x19, #SW_NREF]
    str wzr, [x19, #SW_NREF]
    ldr x11, [x19, #SW_REF]
1:  cbz w10, 2f
    ldr x12, [x11], #8
    ldr w13, [x12, #SR_PINS]
    sub w13, w13, #1
    str w13, [x12, #SR_PINS]
    sub w10, w10, #1
    b 1b
2:  ldr w9, [x20, #SG_COUNT]
    MOV32 w10, MAXSTARTS
    cmp w9, w10
    b.lo 9f
    tst w21, #255                   ; look only now and then
    b.ne 9f
    ldr x22, [x20, #SG_BUCK]
    mov w23, #BUCKETS
3:  mov x24, x22
4:  ldr x25, [x24]
    cbz x25, 6f
    ldp w9, w10, [x25, #SR_PINS]
    ldr w11, [x25, #SR_STATE]
    sub w10, w21, w10
    MOV32 w12, KEEP
    cmp w10, w12
    ccmp w9, #0, #0, hi
    ccmp w11, #0, #4, eq
    b.eq 5f
    ldr w9, [x25, #SR_DIRTY]        ; until _sg_flush has written it
    cbnz w9, 5f
    ldr x9, [x25, #SR_NEXT]
    str x9, [x24]
    mov x0, x25
    bl _free
    ldr w9, [x20, #SG_COUNT]
    sub w9, w9, #1
    str w9, [x20, #SG_COUNT]
    b 4b
5:  mov x24, x25
    b 4b
6:  add x22, x22, #8
    subs w23, w23, #1
    b.ne 3b
9:  add x0, x20, #SG_LOCK
    bl _pthread_mutex_unlock
    LEAVE

; refs_get(SW*, w1 cx, w2 cz): SW_REF = the starts whose reach touches the chunk, in vanilla's order (references)
refs_get:
    ENTER 16
    ldp w9, w10, [x0, #SW_REFX]
    ldr w11, [x0, #SW_REFOK]
    cmp w9, w1
    ccmp w10, w2, #0, eq
    ccmp w11, #0, #4, eq
    b.ne 99f
    mov x19, x0
    mov w21, w1
    mov w22, w2
    ldr x20, [x19, #SW_SG]
    bl unpin
    mov x0, x19
    mov w1, w21
    mov w2, w22
    mov w3, #8
    bl rings_near
    ; candidates of every set, then by x, z, set
    ldr x23, [x19, #SW_CAND]
    mov w24, #0                     ; how many
    mov w25, #0
1:  ldr w9, [x20, #SG_NPOSS]
    cmp w25, w9
    b.hs 2f
    add x9, x20, #SG_POSS
    ldrb w26, [x9, w25, uxtw]
    mov w0, w26
    bl ss_at
    mov x1, x0
    mov x0, x20
    sub w2, w21, #8
    add w3, w21, #8
    sub w4, w22, #8
    add w5, w22, #8
    mov w9, #CA_BYTES
    umaddl x6, w24, w9, x23
    mov w7, w26
    bl candidates
    add w24, w24, w0
    cmp w24, #MAXCAND/2
    b.hs Lbad
    add w25, w25, #1
    b 1b
2:  mov w9, #1                      ; insertion sort: a handful, and stable, so the sets stay in order
3:  cmp w9, w24
    b.hs 6f
    mov w10, #CA_BYTES
    umaddl x11, w9, w10, x23
    ldp w12, w13, [x11]
    ldr w14, [x11, #8]
4:  cmp x11, x23
    b.eq 5f
    ldp w15, w16, [x11, #-CA_BYTES]
    cmp w15, w12
    b.lt 5f
    b.gt 7f
    cmp w16, w13
    b.le 5f
7:  ldr w17, [x11, #-4]
    stp w15, w16, [x11]
    str w17, [x11, #8]
    sub x11, x11, #CA_BYTES
    b 4b
5:  stp w12, w13, [x11]
    str w14, [x11, #8]
    add w9, w9, #1
    b 3b
6:  mov w25, #0
    mov w26, #0                     ; references
    ldr x27, [x19, #SW_REF]
1:  cmp w25, w24
    b.hs 4f
    mov w9, #CA_BYTES
    umaddl x9, w25, w9, x23
    ldp w2, w3, [x9]
    ldr w1, [x9, #8]
    mov x0, x19
    bl start_get
    cbz x0, 3f
    add x9, x0, #SR_BOX
    lsl w10, w21, #4
    lsl w11, w22, #4
    ldr w12, [x9]
    ldr w13, [x9, #8]
    ldr w14, [x9, #12]
    ldr w15, [x9, #20]
    cmp w14, w10
    ccmp w15, w11, #8, ge
    add w10, w10, #15
    add w11, w11, #15
    ccmp w12, w10, #0, ge
    ccmp w13, w11, #0, le
    b.gt 2f
    str x0, [x27, w26, uxtw #3]
    add w26, w26, #1
    str w26, [x19, #SW_NREF]
    cmp w26, #MAXREF
    b.hs Lbad
    b 3f
2:  mov x28, x0                     ; it stops short of the chunk
    add x0, x20, #SG_LOCK
    bl _pthread_mutex_lock
    ldr w9, [x28, #SR_PINS]
    sub w9, w9, #1
    str w9, [x28, #SR_PINS]
    add x0, x20, #SG_LOCK
    bl _pthread_mutex_unlock
3:  add w25, w25, #1
    b 1b
4:  cmp w26, #1
    b.ls 5f
    mov x0, x27
    mov w1, w26
    bl set_order
5:  mov w9, #1
    str w9, [x19, #SW_REFOK]
    stp w21, w22, [x19, #SW_REFX]
99: LEAVE

; set_order(SR **refs, w1 count): the starts of each structure take the order in which a LongOpenHashSet returns their
; chunks, within the places they have (long_set.rs)
.macro MIX r, t
    MOV64 \t, 0x9e3779b97f4a7c15
    mul \r, \r, \t
    eor \r, \r, \r, lsr #32
    eor \r, \r, \r, lsr #16
.endm
.set SO_TAB, MAXREF*8                       ; u16[1024] place + 1
.set SO_NEW, SO_TAB + 1024*2
.set SO_SEEN, SO_NEW + 1024*2               ; u8[MAXREF] structure done
.set SO_SIZE, SO_SEEN + 256
set_order:
    ENTER SO_SIZE
    mov x19, x0
    mov w20, w1
    mov x0, sp                      ; the old order
    mov x1, x19
    lsl w2, w20, #3
    bl _memcpy
    mov w21, #0                     ; first of its structure
Lso_next:
    cmp w21, w20
    b.hs 9f
    ldr x9, [sp, w21, uxtw #3]
    ldr w22, [x9, #SR_SD]
    mov w10, #0
2:  cmp w10, w21                    ; dealt with?
    b.hs 3f
    ldr x11, [sp, w10, uxtw #3]
    ldr w11, [x11, #SR_SD]
    add w10, w10, #1
    cmp w11, w22
    b.ne 2b
    b Lso_done
3:  add x0, sp, #SO_TAB
    mov w1, #1024*2
    bl _bzero
    mov w23, #32                    ; slots
    mov w24, #0                     ; keys
    mov w25, #0                     ; place + 1 of the key 0
    mov w26, w21
Lso_key:
    cmp w26, w20
    b.hs 6f
    ldr x9, [sp, w26, uxtw #3]
    ldr w10, [x9, #SR_SD]
    cmp w10, w22
    b.ne 5f
    ldr x10, [x9, #SR_CX]           ; x | z << 32
    add w11, w26, #1
    add w24, w24, #1
    cbnz x10, 1f
    mov w25, w11
    b 2f
1:  add x15, sp, #SO_TAB
    sub w16, w23, #1
    bl 7f
2:  lsr w9, w23, #1                 ; three quarters full: twice the slots
    add w9, w9, w9, lsr #1
    cmp w24, w9
    b.ls 5f
    lsl w23, w23, #1
    cmp w23, #1024
    b.hi Lbad
    add x0, sp, #SO_NEW
    mov w1, #1024*2
    bl _bzero
    add x15, sp, #SO_NEW
    sub w16, w23, #1
    lsr w14, w23, #1
3:  sub w14, w14, #1
    add x9, sp, #SO_TAB
    ldrh w11, [x9, w14, uxtw #1]
    cbz w11, 4f
    sub w9, w11, #1
    ldr x9, [sp, w9, uxtw #3]
    ldr x10, [x9, #SR_CX]
    bl 7f
4:  cbnz w14, 3b
    add x0, sp, #SO_TAB
    add x1, sp, #SO_NEW
    mov w2, #1024*2
    bl _memcpy
5:  add w26, w26, #1
    b Lso_key
6:  ; hand the places out
    mov w26, w21
    cbz w25, 1f
    mov w11, w25
    bl Lput
1:  add x9, sp, #SO_TAB
    sub w23, w23, #1
    ldrh w11, [x9, w23, uxtw #1]
    cbz w11, 2f
    bl Lput
2:  cbnz w23, 1b
Lso_done:
    add w21, w21, #1
    b Lso_next
9:  LEAVE
7:  MIX x10, x12                    ; x10 key, w11 value into the table x15 with mask w16
    and w10, w10, w16
1:  ldrh w12, [x15, w10, uxtw #1]
    cbz w12, 2f
    add w10, w10, #1
    and w10, w10, w16
    b 1b
2:  strh w11, [x15, w10, uxtw #1]
    ret
; the start w11 - 1 goes to the next place of structure w22 from w26 on
Lput:
    ldr x10, [sp, w26, uxtw #3]
    ldr w10, [x10, #SR_SD]
    cmp w10, w22
    b.eq 1f
    add w26, w26, #1
    b Lput
1:  sub w11, w11, #1
    ldr x10, [sp, w11, uxtw #3]
    str x10, [x19, w26, uxtw #3]
    add w26, w26, #1
    ret

; _sg_begin(WT*, w1 cx, w2 cz): makes the starts around a chunk and the terrain adaptation they ask for. Before the
; chunk's _wt_begin; it uses the worker's density and aquifer state for its own columns.
FN _sg_begin
    ENTER
    mov x21, x0
    mov w22, w1
    mov w23, w2
    bl sw_get
    cbz x0, 9f
    mov x19, x0
    mov x1, #0                      ; starts are measured on untouched terrain
    bl beard_set
    mov x0, x19
    mov w1, w22
    mov w2, w23
    bl refs_get
    mov x0, x19
    bl beard_make
    mov x1, x0
    mov x0, x19
    bl beard_set
9:  LEAVE

; _sg_untouched(SW*): heights are asked for without any structure from here on
FN _sg_untouched
    mov x1, #0
    b beard_set
; beard_set(SW*, BRD* or 0): what the node beardifier of the terrain's density graph reads
beard_set:
    ldr x9, [x0, #SW_WT]
    str wzr, [x9, #WT_READY]
    ldr x9, [x9, #WT_SC]
    str x1, [x9, #SC_BEARD]
    ret

; beard_make(SW*) -> x0 BRD* or 0: the pieces near the chunk of SW_REF that shape its terrain
beard_make:
    ENTER
    mov x19, x0
    ldr x20, [x19, #SW_SG]
    ldr x21, [x19, #SW_BEARD]
    stp wzr, wzr, [x21, #BRD_NR]
    ldp w22, w23, [x19, #SW_REFX]
    lsl w22, w22, #4                ; block x, z
    lsl w23, w23, #4
    ldr x24, [x19, #SW_REF]
    ldr w25, [x19, #SW_NREF]
    mov w9, #0x7fffffff
    mov w10, #0x80000000
    stp w9, w9, [x21, #BRD_BOX]
    stp w9, w10, [x21, #BRD_BOX + 8]
    stp w10, w10, [x21, #BRD_BOX + 16]
1:  cbz w25, 9f
    sub w25, w25, #1
    ldr x26, [x24], #8
    ldr w9, [x26, #SR_SD]
    ldr x10, [x20, #SG_SD]
    mov w11, #SD_BYTES
    umaddl x9, w9, w11, x10
    ldrb w27, [x9, #SD_ADAPT]
    cbz w27, 1b
    ldr w28, [x26, #SR_NPC]
    ldr x0, [x26, #SR_PC]
2:  cbz w28, 1b
    sub w28, w28, #1
    ldp w1, w2, [x0, #PI_BOX]
    ldp w3, w4, [x0, #PI_BOX + 8]
    ldp w5, w6, [x0, #PI_BOX + 16]
    sub w9, w22, #12
    add w10, w22, #27
    cmp w4, w9
    ccmp w1, w10, #0, ge
    b.gt 8f
    sub w9, w23, #12
    add w10, w23, #27
    cmp w6, w9
    ccmp w3, w10, #0, ge
    b.gt 8f
    ldrb w9, [x0, #PI_KIND]
    mov w7, #0
    cbnz w9, 3f
    ldr w9, [x0, #PI_EL]
    ldr x10, [x20, #SG_SEC]
    ldr w11, [x10, #TH_ELEM]
    add x10, x10, x11
    add x10, x10, x9, lsl #5
    ldrb w9, [x10, #EL_PROJ]
    cbnz w9, 4f
    ldr w7, [x0, #PI_GLD]
3:  ldr w9, [x21, #BRD_NR]
    cmp w9, #MAXBR
    b.hs Lbad
    add x10, x21, #BRD_R
    add x10, x10, x9, lsl #5
    stp w1, w2, [x10]
    stp w3, w4, [x10, #8]
    stp w5, w6, [x10, #16]
    stp w7, w27, [x10, #BR_GROUND]
    add w9, w9, #1
    str w9, [x21, #BRD_NR]
    bl 7f
4:  ldrb w9, [x0, #PI_KIND]
    cbnz w9, 8f
    ldr w12, [x0, #PI_JHEAD]
5:  cbz w12, 8f
    ldr x9, [x26, #SR_JU]
    mov w10, #JU_BYTES
    sub w12, w12, #1
    umaddl x9, w12, w10, x9
    ldr w12, [x9, #JU_NEXT]
    ldp w1, w2, [x9, #JU_X]
    ldr w3, [x9, #JU_Z]
    sub w10, w22, #12
    add w11, w22, #27
    cmp w1, w10
    ccmp w1, w11, #0, gt
    b.ge 5b
    sub w10, w23, #12
    add w11, w23, #27
    cmp w3, w10
    ccmp w3, w11, #0, gt
    b.ge 5b
    ldr w9, [x21, #BRD_NJ]
    cmp w9, #MAXBJ
    b.hs Lbad
    MOV32 w10, BRD_J
    add x10, x21, x10
    add x10, x10, x9, lsl #4
    stp w1, w2, [x10]
    stp w3, wzr, [x10, #8]
    add w9, w9, #1
    str w9, [x21, #BRD_NJ]
    mov w4, w1
    mov w5, w2
    mov w6, w3
    bl 7f
    b 5b
8:  add x0, x0, #PI_BYTES
    b 2b
9:  ldp w9, w10, [x21, #BRD_NR]
    orr w9, w9, w10
    mov x0, #0
    cbz w9, 1f
    ldp w1, w2, [x21, #BRD_BOX]
    ldp w3, w4, [x21, #BRD_BOX + 8]
    ldp w5, w6, [x21, #BRD_BOX + 16]
    sub w1, w1, #24
    sub w2, w2, #24
    sub w3, w3, #24
    add w4, w4, #24
    add w5, w5, #24
    add w6, w6, #24
    stp w1, w2, [x21, #BRD_BOX]
    stp w3, w4, [x21, #BRD_BOX + 8]
    stp w5, w6, [x21, #BRD_BOX + 16]
    mov x0, x21
1:  LEAVE
7:  mov x10, x21                    ; BRD_BOX around w1-w3, w4-w6
    MINF w1, 0
    MINF w2, 4
    MINF w3, 8
    MAXF w4, 12
    MAXF w5, 16
    MAXF w6, 20
    ret

; ---------------------------------------------------------------- terrain adaptation

; s0 = beard(w1 dx, w2 distance y, w3 dz, w4 ground delta), 0 to 23 each after adding 12 for the first three; x5 = kernel.
; Clobbers w6-w9, d1-d7. s16 = 0.5, d17 = 0.5, d18 = 1.5, x15 = the magic number
.macro BEARD
    add w6, w1, #12
    add w7, w2, #12
    add w8, w3, #12
    movi d0, #0
    cmp w6, #24
    ccmp w7, #24, #2, lo
    ccmp w8, #24, #2, lo
    b.hs 77f
    mov w9, #24
    madd w8, w8, w9, w6
    madd w8, w8, w9, w7
    scvtf s1, w4
    fadd s1, s1, s16                ; vertical
    scvtf s2, w1
    scvtf s3, w3
    fmul s2, s2, s2
    fmul s4, s1, s1
    fadd s2, s2, s4
    fmul s3, s3, s3
    fadd s2, s2, s3
    fmul s2, s2, s16
    fcvt d2, s2
    fmul d3, d17, d2                ; fast_inverse_sqrt
    fmov x9, d2
    sub x9, x15, x9, asr #1
    fmov d4, x9
    fmul d3, d3, d4
    fmul d3, d3, d4
    fsub d3, d18, d3
    fmul d3, d4, d3
    fcvt s3, d3
    fneg s1, s1
    fmul s1, s1, s3
    fmul s1, s1, s16
    ldr s2, [x5, w8, uxtw #2]
    fmul s0, s1, s2
77:
.endm
; s0 = bury(s1, s2, s3)
.macro BURY
    fmul s1, s1, s1
    fmul s2, s2, s2
    fadd s1, s1, s2
    fmul s3, s3, s3
    fadd s1, s1, s3
    movi d0, #0
    MOV32 w9, 0x42100000            ; 36
    fmov s2, w9
    fcmp s1, s2
    b.ge 78f
    fsqrt s1, s1
    fmov s2, #6.0
    fdiv s1, s1, s2
    fmov s2, #1.0
    fsub s0, s2, s1
78:
.endm
.macro BEARD_CONSTS
    ADR x5, kernel
    fmov s16, #0.5
    fmov d17, #0.5
    fmov d18, #1.5
    MOV64 x15, 0x5fe6eb50c7b537aa
    MOV32 w9, 0x3f4ccccd            ; 0.8
    fmov s19, w9
    MOV32 w9, 0x3ecccccd            ; 0.4
    fmov s20, w9
.endm

; first and last index of an axis whose coordinate lies in \lo .. \hi (w registers, clobbered) -> the same registers.
; \f = offset of the axis in the VOL at x20
.macro CLIP lo, hi, f
    ldr w9, [x20, #VOL_MX + \f]
    ldr w10, [x20, #VOL_DX + \f]
    ldr w11, [x20, #VOL_SX + \f]
    sub \lo, \lo, w9
    add \lo, \lo, w10
    sub \lo, \lo, #1                ; ceiling
    cmp \lo, #0
    csel \lo, \lo, wzr, gt
    udiv \lo, \lo, w10
    subs \hi, \hi, w9
    b.mi 79f
    udiv \hi, \hi, w10
    sub w11, w11, #1
    cmp \hi, w11
    csel \hi, \hi, w11, lt
    cmp \lo, \hi
    b.gt 79f
.endm
; \d = max(0, \lo - \p, \p - \hi). Clobbers \t
.macro OUTSIDE d, p, lo, hi, t
    sub \d, \lo, \p
    sub \t, \p, \hi
    cmp \d, \t
    csel \d, \d, \t, gt
    cmp \d, #0
    csel \d, \d, wzr, gt
.endm

; _beard_volume(const BRD* or NULL, const VOL*, float *out): the node beardifier over a volume. Every piece adds its share
; only where it has one, in the pieces' order, so the sums are those of the point by point formula. Leaf but for the stack.
.set BV_VAL, 0                  ; f32 of a single point
FN _beard_volume
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    ldp w9, w10, [x20, #VOL_SX]
    ldr w11, [x20, #VOL_SZ]
    mul w9, w9, w10
    mul w1, w9, w11
    lsl w1, w1, #2
    mov x0, x21
    bl _bzero
    cbz x19, 99f
    BEARD_CONSTS
    ldr w22, [x19, #BRD_NR]
    add x23, x19, #BRD_R
1:  cbz w22, 5f
    sub w22, w22, #1
    ldp w24, w25, [x23]             ; low
    ldp w26, w27, [x23, #8]         ; low z, high x
    ldp w28, w30, [x23, #16]        ; high y, z
    ldp w12, w13, [x23, #BR_GROUND]
    add x23, x23, #BR_BYTES
    add w12, w12, w25               ; ground
    ; where it can add anything
    sub w6, w24, #12
    add w7, w27, #12
    CLIP w6, w7, 0
    sub w8, w26, #12
    add w14, w30, #12
    CLIP w8, w14, 8
    sub w16, w12, #12
    cmp w25, w12
    b.ge 2f
    sub w16, w25, #12
2:  add w17, w28, #12
    add w9, w12, #12
    cmp w17, w9
    csel w17, w17, w9, gt
    CLIP w16, w17, 4
    ; frame of the loops: x first, last | z | y
    stp w6, w7, [sp, #-32]!
    stp w8, w14, [sp, #8]
    stp w16, w17, [sp, #16]
    str x22, [sp, #24]
    mov w22, w6
3:  ldr w9, [x20, #VOL_MX]
    ldr w10, [x20, #VOL_DX]
    madd w9, w22, w10, w9
    OUTSIDE w1, w9, w24, w27, w10
    ldr w14, [sp, #8]
4:  ldr w9, [x20, #VOL_MZ]
    ldr w10, [x20, #VOL_DZ]
    madd w9, w14, w10, w9
    OUTSIDE w3, w9, w26, w30, w10
    ldr w9, [x20, #VOL_SZ]
    ldr w10, [x20, #VOL_SY]
    madd w9, w22, w9, w14
    mul w9, w9, w10
    add x0, x21, w9, uxtw #2        ; the column
    ldr w16, [sp, #16]
6:  ldr w9, [x20, #VOL_MY]
    ldr w10, [x20, #VOL_DY]
    madd w11, w16, w10, w9          ; y
    sub w4, w11, w12
    cmp w13, #AD_BURY
    b.eq 7f
    cmp w13, #AD_ENCAPS
    b.eq 8f
    mov w2, w4
    cmp w13, #AD_THIN
    b.eq 2f
    OUTSIDE w2, w11, w12, w28, w10
2:  BEARD
    fmul s0, s0, s19
    b 9f
7:  scvtf s1, w1
    scvtf s2, w4
    scvtf s3, w3
    fmul s2, s2, s16
    BURY
    b 9f
8:  OUTSIDE w2, w11, w25, w28, w10
    scvtf s1, w1
    scvtf s2, w2
    scvtf s3, w3
    fmul s1, s1, s16
    fmul s2, s2, s16
    fmul s3, s3, s16
    BURY
    fmul s0, s0, s19
9:  ldr s1, [x0, w16, uxtw #2]
    fadd s1, s1, s0
    str s1, [x0, w16, uxtw #2]
    ldr w9, [sp, #20]
    cmp w16, w9
    add w16, w16, #1
    b.ne 6b
    ldr w9, [sp, #12]
    cmp w14, w9
    add w14, w14, #1
    b.ne 4b
    ldr w9, [sp, #4]
    cmp w22, w9
    add w22, w22, #1
    b.ne 3b
    ldr x22, [sp, #24]
    add sp, sp, #32
79: b 1b
    ; junctions
5:  ldr w22, [x19, #BRD_NJ]
    MOV32 x23, BRD_J
    add x23, x19, x23
1:  cbz w22, 99f
    sub w22, w22, #1
    ldp w24, w25, [x23]
    ldr w26, [x23, #8]
    add x23, x23, #16
    sub w12, w24, #12
    add w13, w24, #11
    CLIP w12, w13, 0
    sub w14, w26, #12
    add w16, w26, #11
    CLIP w14, w16, 8
    sub w17, w25, #12
    add w27, w25, #11
    CLIP w17, w27, 4
3:  ldr w9, [x20, #VOL_MX]
    ldr w10, [x20, #VOL_DX]
    madd w9, w12, w10, w9
    sub w1, w9, w24
    mov w28, w14
4:  ldr w9, [x20, #VOL_MZ]
    ldr w10, [x20, #VOL_DZ]
    madd w9, w28, w10, w9
    sub w3, w9, w26
    ldr w9, [x20, #VOL_SZ]
    ldr w10, [x20, #VOL_SY]
    madd w9, w12, w9, w28
    mul w9, w9, w10
    add x0, x21, w9, uxtw #2
    mov w30, w17
6:  ldr w9, [x20, #VOL_MY]
    ldr w10, [x20, #VOL_DY]
    madd w9, w30, w10, w9
    sub w2, w9, w25
    mov w4, w2
    BEARD
    fmul s0, s0, s20
    ldr s1, [x0, w30, uxtw #2]
    fadd s1, s1, s0
    str s1, [x0, w30, uxtw #2]
    cmp w30, w27
    add w30, w30, #1
    b.ne 6b
    cmp w28, w16
    add w28, w28, #1
    b.ne 4b
    cmp w12, w13
    add w12, w12, #1
    b.ne 3b
79: b 1b
99: LEAVE

; _beard_value(const BRD* or NULL, w1 x, w2 y, w3 z) -> s0
FN _beard_value
    movi d0, #0
    cbz x0, 1f
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    mov w9, #1
    stp w9, w9, [sp, #16]
    stp w9, w1, [sp, #24]
    stp w2, w3, [sp, #32]
    stp w9, w9, [sp, #40]
    str w9, [sp, #48]
    add x1, sp, #16
    add x2, sp, #64
    bl _beard_volume
    ldr s0, [sp, #64]
    ldp x29, x30, [sp], #80
1:  ret

; ---------------------------------------------------------------- placing

; _sg_place(DW*, w1 cx, w2 cz, w3 step, x4 PC*[9]): the structures of a step (place_structures, place_in_chunk). Inside
; the decoration of a chunk, before the features of the step.
FN _sg_place
    ENTER
    mov x21, x0
    mov w22, w1
    mov w23, w2
    mov w24, w3
    cmp w3, #11
    b.hs 99f
    ldr x0, [x21, #DW_WT]
    bl sw_get
    cbz x0, 99f
    mov x19, x0
    ldr x20, [x19, #SW_SG]
    str x21, [x19, #SW_DW]
    str wzr, [x19, #SW_LIVE]
    ; starts not made yet are measured on untouched terrain
    ldr w9, [x19, #SW_REFOK]
    ldp w10, w11, [x19, #SW_REFX]
    cmp w10, w22
    ccmp w11, w23, #0, eq
    ccmp w9, #0, #4, eq
    b.ne 1f
    mov x1, #0
    bl beard_set
1:  mov x0, x19
    mov w1, w22
    mov w2, w23
    bl refs_get
    ldr w9, [x19, #SW_NREF]
    cbz w9, 99f
    lsl w9, w22, #4
    lsl w10, w23, #4
    ldp w11, w12, [x21, #DW_MINY]
    add w11, w11, #1
    sub w12, w12, #1
    add w13, w9, #15
    add w14, w10, #15
    stp w9, w11, [x19, #SW_BOX]
    stp w10, w13, [x19, #SW_BOX+8]
    stp w12, w14, [x19, #SW_BOX+16]
    add x25, x20, #SG_STEPS
    add x25, x25, x24, lsl #6       ; count, then structures
    mov w26, #0
Lstructure:
    ldrb w9, [x25]
    cmp w26, w9
    b.hs 99f
    add x9, x25, x26
    ldrb w27, [x9, #1]
    mov w28, #0                     ; reference
    mov w22, #0                     ; its stream is seeded
Lref:
    ldr w9, [x19, #SW_NREF]
    cmp w28, w9
    b.hs Lnextstructure
    ldr x9, [x19, #SW_REF]
    ldr x9, [x9, x28, lsl #3]
    ldr w10, [x9, #SR_SD]
    cmp w10, w27
    b.ne Lnextref
    str x9, [x19, #SW_SR]
    cbnz w22, 2f
    mov w22, #1
    mov x0, x21
    mov w1, w26
    mov w2, w24
    bl _dc_seed
2:  mov x0, x21
    ADR x1, place_start
    mov x2, x19
    bl _dc_guard
    cbnz w0, Lnextref
    ldr w9, [x19, #SW_ERRS]
    add w9, w9, #1
    str w9, [x19, #SW_ERRS]
Lnextref:
    add w28, w28, #1
    b Lref
Lnextstructure:
    add w26, w26, #1
    b Lstructure
99: LEAVE

; place_start(DW*, SW*): the pieces of SW_SR that touch the chunk
place_start:
    ENTER 32
    mov x19, x1
    mov x21, x0
    ldr x20, [x19, #SW_SR]
    ldr x23, [x20, #SR_PC]
    ldr w24, [x20, #SR_NPC]
    ldrb w25, [x23, #PI_KIND]
    cbz w25, 1f
    bl start_lock                   ; pieces built by code change while they are placed
    mov x0, x20
    bl start_state
    str x0, [sp, #16]
1:  ldp w9, w10, [x23, #PI_BOX]     ; middle of the first piece, at its lowest
    ldp w11, w12, [x23, #PI_BOX+8]
    ldr w13, [x23, #PI_BOX+20]
    sub w12, w12, w9
    add w12, w12, #1
    add w12, w12, w12, lsr #31      ; halves towards zero
    add w9, w9, w12, asr #1
    sub w13, w13, w11
    add w13, w13, #1
    add w13, w13, w13, lsr #31
    add w11, w11, w13, asr #1
    stp w9, w10, [x19, #SW_PREF]
    str w11, [x19, #SW_PREF+8]
2:  ldp w9, w10, [x23, #PI_BOX]
    ldp w11, w12, [x23, #PI_BOX+8]
    ldp w13, w14, [x23, #PI_BOX+16]
    ldp w1, w2, [x19, #SW_BOX]
    ldp w3, w4, [x19, #SW_BOX+8]
    ldp w5, w6, [x19, #SW_BOX+16]
    cmp w9, w4
    ccmp w12, w1, #8, le
    b.lt 4f
    cmp w10, w5
    b.gt 4f
    cmp w13, w2
    b.lt 4f
    cmp w11, w6
    b.gt 4f
    cmp w14, w3
    b.lt 4f
    mov x0, x19
    mov x1, x23
    ldrb w9, [x23, #PI_KIND]
    cbnz w9, 3f
    bl _jig_place
    b 4f
3:  bl _sp_place
4:  add x23, x23, #PI_BYTES
    subs w24, w24, #1
    b.ne 2b
    cbz w25, 9f
    mov x0, x19
    ldr x1, [x20, #SR_PC]
    bl _sp_after
9:  cbz w25, 10f
    mov x0, x20
    bl start_state
    mov x26, x0
    add x0, x20, #SR_LOCK
    bl _pthread_mutex_unlock
    ldr x9, [sp, #16]
    cmp x9, x26
    b.eq 10f
    ldr x21, [x19, #SW_SG]
    add x0, x21, #SG_LOCK
    bl _pthread_mutex_lock
    ldr w9, [x20, #SR_DIRTY]
    cbnz w9, Lps_known
    mov w9, #1
    str w9, [x20, #SR_DIRTY]
    ldr w9, [x21, #SG_NDIRTY]
    add w9, w9, #1
    str w9, [x21, #SG_NDIRTY]
Lps_known:
    add x0, x21, #SG_LOCK
    bl _pthread_mutex_unlock
10: mov w0, #1
    LEAVE
start_lock:
    add x0, x20, #SR_LOCK
    b _pthread_mutex_lock

; For /place structure (level/growth.rs place_structure): a start that belongs to no chunk of the world. Between chunks only.
; _sg_start(SW*, w1 structure, w2 cx, w3 cz) -> x0 SR*, 0: it cannot stand there. Any biome will do. SR_BOX is its reach
FN _sg_start
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    str w1, [sp, #24]
    stp w2, w3, [x0, #SW_CX]
    mov w9, #3
    str w9, [x0, #SW_LIVE]
    bl _sg_untouched
    ldr x0, [sp, #16]
    ldr w1, [sp, #24]
    bl generate
    ldr x9, [sp, #16]
    str wzr, [x9, #SW_LIVE]
    cbz x0, 1f
    mov w9, #1                      ; no save knows it: so that placing it does not count it among those to write
    str w9, [x0, #SR_DIRTY]
1:  ldp x29, x30, [sp], #32
    ret
; _sg_start_put(SW*, x1 DW*, x2 SR*, x3 const i32 box[6] of one chunk) -> w0 1, 0 when it stopped early. Draws from DW_RND
FN _sg_start_put
    str x1, [x0, #SW_DW]
    str x2, [x0, #SW_SR]
    str wzr, [x0, #SW_LIVE]
    ldr q0, [x3]
    ldr d1, [x3, #16]
    str q0, [x0, #SW_BOX]
    str d1, [x0, #SW_BOX+16]
    mov x2, x0
    mov x0, x1
    ADR x1, place_start
    b _dc_guard
; _sg_set(DW*, w1 x, w2 y, w3 z, w4 state, w5 UPD_* flags) -> w0: _dc_set for the pieces. sgplace.s has the blocks of one DW noted in
; _sg_log, for the running world wants them in this order: every block changes the shapes of those that stand around it already
.zerofill __DATA,__bss,__sg_log,24,3
.globl _sg_log
.set _sg_log, __sg_log              ; DW* or 0, SL* next, SL* end
FN _sg_set
    ADR x9, __sg_log
    ldr x10, [x9]
    cmp x10, x0
    b.eq 1f
    b _dc_set
1:  stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp x2, x3, [sp, #32]
    ADR x9, __sg_log
    ldp x10, x11, [x9, #8]
    cmp x10, x11
    b.hs 2f
    bfi w4, w5, #16, #16            ; flags << 16 | state
    stp w1, w2, [x10]
    stp w3, w4, [x10, #8]
    and w4, w4, #0xffff
2:  bl _dc_set
    cbz w0, 3f
    ADR x9, __sg_log
    ldp x10, x11, [x9, #8]
    add x12, x10, #16
    cmp x10, x11
    csel x10, x12, x10, lo
    str x10, [x9, #8]
3:  ldp x1, x2, [sp, #24]
    ldr x3, [sp, #40]
    ldp x29, x30, [sp], #48
    ret
; _sg_note(DW*, w1 x, w2 y, w3 z, w4, w5): for the same list, what a template does at its end: w4 SGN_SHAPES with w5 the flags, the block
; takes its shape from its neighbours; SGN_FACE with the direction << 8 in w5 too: it and the one there. Keeps x0 to x7. Leaf
FN _sg_note
    ADR x9, __sg_log
    ldp x10, x11, [x9]
    cmp x10, x0
    b.ne 1f
    ldr x10, [x9, #16]
    cmp x11, x10
    b.hs 1f
    mov w12, w4
    bfi w12, w5, #16, #16
    stp w1, w2, [x11]
    stp w3, w12, [x11, #8]
    add x11, x11, #16
    str x11, [x9, #8]
1:  ret
; _sg_start_free(SR*)
FN _sg_start_free
    b _free

; ---------------------------------------------------------------- searches and questions of the running game

; _sg_find(const WG*, cstr name) -> w0 number of a structure ("minecraft:mansion"), or -1. Any thread
FN _sg_find
    ENTER
    mov x19, x1
    mov w22, #-1
    ldr x20, [x0, #WG_STRUCT]
    cbz x20, 9f
    ldr w21, [x20, #SG_NSD]
    ldr x23, [x20, #SG_SD]
1:  subs w21, w21, #1
    b.mi 9f
    mov w9, #SD_BYTES
    umaddl x9, w21, w9, x23
    ldr w0, [x9, #SD_NAME]
    bl _pack_str
    mov x1, x19
    bl _strcmp
    cbnz w0, 1b
    mov w22, w21
9:  mov w0, w22
    LEAVE

; _sg_name(const WG*, w1 number) -> x0 cstr. Any thread
FN _sg_name
    ldr x9, [x0, #WG_STRUCT]
    ldr x11, [x9, #SG_SD]
    mov w12, #SD_BYTES
    umaddl x11, w1, w12, x11
    ldr w0, [x11, #SD_NAME]
    b _pack_str

; _sg_want(const WG*, cstr name of a structure or "#minecraft:village", x2 u8 want[SG_NSD]) -> w0 how many; adds to want.
; Any thread. The numbers of the pack's tags are those of the structures: both count the sorted names
FN _sg_want
    ENTER 128
    mov x19, x2
    ldrb w9, [x1]
    cmp w9, #'#'
    b.eq 1f
    bl _sg_find
    tbnz w0, #31, 9f
    mov w9, #1
    strb w9, [x19, w0, uxtw]
    mov w0, #1
    LEAVE
1:  ldr x20, [x0, #WG_STRUCT]
    cbz x20, 9f
    add x3, x1, #1
    str x3, [sp]
    add x0, sp, #16
    mov x1, #112
    CSTR x2, "minecraft:worldgen/structure#%s"
    bl _snprintf
    mov w0, #7                      ; registries without a number of their own
    add x1, sp, #16
    bl _tag_find
    mov w21, w0
    mov w22, #0
    ldr w23, [x20, #SG_NSD]
2:  subs w23, w23, #1
    b.mi 3f
    mov w0, w21
    mov w1, w23
    bl _tag_has
    cbz w0, 2b
    mov w9, #1
    strb w9, [x19, w23, uxtw]
    add w22, w22, #1
    b 2b
3:  mov w0, w22
    LEAVE
9:  mov w0, #0
    LEAVE

; _sg_locate_stop(WT*, x1 const u32*): the next _sg_locate of this worker ends once there is no 0 any more: it answers -1
FN _sg_locate_stop
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    bl sw_get
    ldr x1, [sp, #16]
    cbz x0, 1f
    str x1, [x0, #SW_STOP]
1:  ldp x29, x30, [sp], #32
    ret
.macro STOPPED to
    ldr x9, [x19, #SW_STOP]
    cbz x9, Lgo\@
    ldar w9, [x9]
    cbnz w9, \to
Lgo\@:
.endm

; what the search is after, in its frame
.set LO_WANT, 0                 ; u8*
.set LO_X, 8                    ; i32 from
.set LO_Z, 12
.set LO_SKIP, 16                ; fn(arg, w1 structure, w2 cx, w3 cz) -> w0 1 pass over it, or 0
.set LO_ARG, 24
.set LO_OUT, 32                 ; i32[4]
.set LO_BEST, 40                ; i64 squared distance, -1 none yet
.set LO_R, 48                   ; i32 radius
.set LO_HIT, 52                 ; u32 this ring has one
.set LO_CAN, 64                 ; u8[256] LO_WANT without those that no biome of this dimension has
.set LO_BYTES, 64 + 256

; _sg_locate(WT*, x1 const u8 want[SG_NSD], w2 x, w3 z, w4 radius (100 for /locate, 50 for maps and eyes), x5 skip fn or 0,
;   x6 its argument, x7 i32 out[4]) -> w0 1: out = structure, x, y, z (y 0), 0 none, -1 stopped (_sg_locate_stop). The nearest start as ChunkGenerator.
; findNearestMapStructure looks for it: every ring position, then the cells of the spreads in growing squares, up to the
; first square with one. Horizon: generator_structures.rs, locate_in. On a worker, never between a chunk's _sg_begin and
; its end: it takes the worker's terrain state. Starts it has to make for the answer are not kept.
FN _sg_locate
    ENTER LO_BYTES
    mov x19, x0
    stp w2, w3, [sp, #LO_X]
    str x1, [sp, #LO_WANT]
    stp x5, x6, [sp, #LO_SKIP]
    str x7, [sp, #LO_OUT]
    mov x9, #-1
    str x9, [sp, #LO_BEST]
    stp w4, wzr, [sp, #LO_R]
    bl sw_get
    cbz x0, 99f
    mov x19, x0
    ldr x20, [x19, #SW_SG]
    ; generate refuses a structure without a biome of this dimension everywhere: not looked for
    ldr x9, [sp, #LO_WANT]
    add x10, sp, #LO_CAN
    str x10, [sp, #LO_WANT]
    ldp q2, q3, [x20, #SG_BIO]
    ldr x11, [x20, #SG_SD]
    ldr w12, [x20, #SG_NSD]
    mov w13, #0                     ; any
0:  ldp q0, q1, [x11, #SD_BIOMES]
    add x11, x11, #SD_BYTES
    and v0.16b, v0.16b, v2.16b
    and v1.16b, v1.16b, v3.16b
    orr v0.16b, v0.16b, v1.16b
    umaxv s0, v0.4s
    fmov w14, s0
    ldrb w15, [x9], #1
    cmp w14, #0
    csel w15, wzr, w15, eq
    strb w15, [x10], #1
    orr w13, w13, w15
    subs w12, w12, #1
    b.ne 0b
    cbz w13, 8f
    mov x1, #0                      ; starts are measured on untouched terrain
    bl beard_set
    ; rings
    mov w28, #0
1:  ldr w9, [x20, #SG_NPOSS]
    cmp w28, w9
    b.hs 4f
    add x9, x20, #SG_POSS
    ldrb w0, [x9, w28, uxtw]
    add w28, w28, #1
    bl ss_at
    mov x21, x0
    ldrb w9, [x21, #SS_KIND]
    cbz w9, 1b
    ldr x0, [sp, #LO_WANT]
    bl set_wanted
    cbz w0, 1b
    mov x26, #-1                    ; the nearest one with a start that is wanted
    mov x22, #0
2:  STOPPED Lstopped
    mov x0, x19
    ldp w1, w2, [sp, #LO_X]
    mov x3, x26
    mov x4, x22
    bl ring_next
    cbz x0, 1b
    mov x22, x0
    mov x26, x1
    ldp w24, w25, [x22, #RN_FX]
    mov x0, x20
    mov x1, x21
    mov w2, w24
    mov w3, w25
    bl allows
    cbz w0, 2b
    mov x1, sp
    mov w2, w24
    mov w3, w25
    bl found_at
    tbnz w0, #31, 2b
    mov w4, w0
    mov x1, sp
    mov w2, w24
    mov w3, w25
    bl located
    b 1b
    ; spreads
4:  mov w22, #0                     ; r
1:  mov w28, #0
2:  ldr w9, [x20, #SG_NPOSS]
    cmp w28, w9
    b.hs 7f
    add x9, x20, #SG_POSS
    ldrb w0, [x9, w28, uxtw]
    add w28, w28, #1
    bl ss_at
    mov x21, x0
    ldrb w9, [x21, #SS_KIND]
    cbnz w9, 2b
    ldr x0, [sp, #LO_WANT]
    bl set_wanted
    cbz w0, 2b
    ldr w24, [x21, #SS_A]
    neg w23, w22                    ; dx, dz
    neg w27, w22
3:  ; only the edge of the square
    cmp w23, #0
    cneg w9, w23, lt
    cmp w27, #0
    cneg w10, w27, lt
    cmp w9, w22
    ccmp w10, w22, #4, ne
    b.eq 4f
    mov w27, w22                    ; on to its other side
4:  STOPPED Lstopped
    ldr w0, [sp, #LO_X]
    asr w0, w0, #4
    bl divf
    add w25, w0, w23
    ldr w0, [sp, #LO_Z]
    asr w0, w0, #4
    bl divf
    add w26, w0, w27
    bl potential
    mov w25, w2
    mov w26, w3
    mov x0, x20
    mov x1, x21
    bl allows
    cbz w0, 5f
    mov x1, sp
    mov w2, w25
    mov w3, w26
    bl found_at
    tbnz w0, #31, 5f
    mov w4, w0
    mov x1, sp
    mov w2, w25
    mov w3, w26
    bl located
    mov w9, #1
    str w9, [sp, #LO_HIT]
    b 2b                            ; the first one of a set in a square counts
5:  add w27, w27, #1
    cmp w27, w22
    b.le 3b
    neg w27, w22
    add w23, w23, #1
    cmp w23, w22
    b.le 3b
    b 2b
7:  ldp w9, w10, [sp, #LO_R]
    cbnz w10, 8f
    add w22, w22, #1
    cmp w22, w9
    b.le 1b
8:  str xzr, [x19, #SW_STOP]
    ldr x9, [sp, #LO_BEST]
    cmn x9, #1
    cset w0, ne
    LEAVE
Lstopped:
    str xzr, [x19, #SW_STOP]
    mov w0, #-1
    LEAVE
99: mov w0, #0
    LEAVE

; ring_next(SW*, w1 x, w2 z, x3 squared distance, x4 RN*) -> x0 RN* or 0, x1 its squared distance: the nearest ring position
; behind that one, in the order of distance, then of the list. x3 = -1 to begin with. A position is searched for only when
; it can be the answer: the search moves it by 128 blocks at most on each axis
.set RMOVE, 182                 ; more than 128 * sqrt 2
ring_next:
    ENTER
    mov x19, x0
    mov w21, w1
    mov w22, w2
    mov x23, x3
    mov x24, x4
    ldr x20, [x19, #SW_SG]
1:  ldr x25, [x20, #SG_RINGS]
    ldr w26, [x20, #SG_NRINGS]
    mov x27, #0                     ; the best
    mov x28, #-1
2:  cbz w26, 6f
    add x9, x25, #RN_DONE
    ldar w4, [x9]
    ldp w0, w1, [x25, #RN_X]
    cbz w4, 3f
    ldp w0, w1, [x25, #RN_FX]
3:  lsl w0, w0, #4
    lsl w1, w1, #4
    add w0, w0, #8
    add w1, w1, #8
    mov w2, w21
    mov w3, w22
    bl dist
    cbz w4, 4f
    cmp x0, x23                     ; had already?
    b.lt 5f
    ccmp x25, x24, #2, eq           ; further away: goes on
    b.ls 5f
    cmp x0, x28                     ; -1 is above everything
    b.hs 5f
    b 41f
4:  scvtf d0, x0                    ; the least it can become
    fsqrt d0, d0
    mov w9, #RMOVE
    scvtf d1, w9
    fsub d0, d0, d1
    movi d1, #0
    fmax d0, d0, d1
    fmul d0, d0, d0
    fcvtms x0, d0
    cmp x0, x28                     ; before a found one just as near
    b.hi 5f
41: mov x27, x25
    mov x28, x0
5:  add x25, x25, #RN_BYTES
    sub w26, w26, #1
    b 2b
6:  cbz x27, 9f
    add x9, x27, #RN_DONE
    ldar w9, [x9]
    cbnz w9, 9f
    mov x0, x19
    mov x1, x27
    bl ring_find
    b 1b
9:  mov x0, x27
    mov x1, x28
    LEAVE

; dist(w0 x, w1 z, w2 x, w3 z) -> x0 squared distance
dist:
    sub w0, w0, w2
    sub w1, w1, w3
    smull x0, w0, w0
    smaddl x0, w1, w1, x0
    ret

; set_wanted(x0 want, x20 SG, x21 SS) -> w0 1: one of the set's structures is. Leaf
set_wanted:
    ldrb w9, [x21, #SS_N]
    ldr w10, [x21, #SS_LIST]
    ldr x11, [x20, #SG_SEC]
    add x10, x11, x10
1:  ldrh w11, [x10], #4
    ldrb w11, [x0, x11]
    cbnz w11, 2f
    subs w9, w9, #1
    b.ne 1b
    mov w0, #0
    ret
2:  mov w0, #1
    ret

; located(x1 LO*, w2 cx, w3 cz, w4 structure, x21 SS): takes it when it is nearer than the best
located:
    stp x29, x30, [sp, #-32]!
    str w4, [sp, #16]
    ldp w9, w10, [x21, #SS_LOCATE]
    ldr w11, [x21, #SS_LOCATE+8]
    add w12, w9, w2, lsl #4
    add w13, w11, w3, lsl #4
    mov w0, w12
    ldp w2, w3, [x1, #LO_X]
    mov x14, x1
    mov w1, w13
    bl dist
    ldr x9, [x14, #LO_BEST]
    cmp x0, x9
    b.hs 1f
    str x0, [x14, #LO_BEST]
    ldr x9, [x14, #LO_OUT]
    ldr w4, [sp, #16]
    stp w4, w12, [x9]
    stp w10, w13, [x9, #8]
1:  ldp x29, x30, [sp], #32
    ret

; found_at(x19 SW, x20 SG, x1 LO*, w2 cx, w3 cz) -> w0 the first wanted structure that starts in the chunk, or -1.
; The chunk's starts come in the order of their sets, whichever set led here (starts_at)
found_at:
    ENTER
    mov x22, x1
    mov w23, w2
    mov w24, w3
    mov w25, #0
1:  ldr w9, [x20, #SG_NPOSS]
    cmp w25, w9
    b.hs 8f
    add x9, x20, #SG_POSS
    ldrb w26, [x9, w25, uxtw]
    add w25, w25, #1
    mov w0, w26
    bl ss_at
    mov x21, x0
    ldr x0, [x22, #LO_WANT]
    bl set_wanted
    cbz w0, 1b
    mov x0, x20
    mov x1, x21
    mov w2, w23
    mov w3, w23
    mov w4, w24
    mov w5, w24
    mov x6, #0
    mov w7, w26
    bl candidates
    cbz w0, 1b
    mov x0, x19
    mov w1, w26
    mov w2, w23
    mov w3, w24
    bl start_kind
    tbnz w0, #31, 1b
    mov w27, w0
    ldr x9, [x22, #LO_WANT]
    ldrb w9, [x9, w27, uxtw]
    cbz w9, 1b
    ldp x9, x0, [x22, #LO_SKIP]
    cbz x9, 7f
    mov w1, w27
    mov w2, w23
    mov w3, w24
    blr x9
    cbnz w0, 1b
7:  mov w0, w27
    LEAVE
8:  mov w0, #-1
    LEAVE

; start_kind(SW*, w1 set, w2 cx, w3 cz) -> w0 structure of the start, or -1. One that is not kept yet is made and dropped
; again: a long search must not fill the table.
start_kind:
    ENTER
    mov x19, x0
    mov w21, w1
    mov w22, w2
    mov w23, w3
    ldr x20, [x19, #SW_SG]
    add x0, x20, #SG_LOCK
    bl _pthread_mutex_lock
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl held
    mov w24, #-1
    mov w25, #0
    cbz x0, 1f
    ldr w25, [x0, #SR_STATE]
    ldr w9, [x0, #SR_SD]
    cmp w25, #2
    csel w24, w9, w24, eq
1:  add x0, x20, #SG_LOCK
    bl _pthread_mutex_unlock
    cbnz w25, 9f
    mov x0, x19
    mov w1, w21
    mov w2, w22
    mov w3, w23
    mov w9, #1
    str w9, [x19, #SW_PEEK]
    bl start_make
    str wzr, [x19, #SW_PEEK]
    cbz x0, 9f
    ldr w24, [x0, #SR_SD]
    bl _free
9:  mov w0, w24
    LEAVE

; held(x20 SG, w1 set, w2 cx, w3 cz) -> x0 SR* in the table, or 0. SG_LOCK is held. Leaf
held:
    BUCKET
    ldr x0, [x9]
1:  cbz x0, 2f
    ldp w9, w10, [x0, #SR_CX]
    ldr w11, [x0, #SR_SET]
    cmp w9, w2
    ccmp w10, w3, #0, eq
    ccmp w11, w1, #0, eq
    b.eq 2f
    ldr x0, [x0, #SR_NEXT]
    b 1b
2:  ret

; set_of(x20 SG, w1 structure) -> w0 the possible set that has it, or -1. Leaf
set_of:
    ldr w9, [x20, #SG_NPOSS]
    add x10, x20, #SG_POSS
1:  subs w9, w9, #1
    b.mi 3f
    ldrb w0, [x10], #1
    mov w12, #SS_BYTES
    ldr x11, [x20, #SG_SS]
    umaddl x11, w0, w12, x11
    ldrb w12, [x11, #SS_N]
    ldr w13, [x11, #SS_LIST]
    ldr x14, [x20, #SG_SEC]
    add x13, x14, x13
2:  ldrh w14, [x13], #4
    cmp w14, w1
    b.eq 4f
    subs w12, w12, #1
    b.ne 2b
    b 1b
3:  mov w0, #-1
4:  ret

; _sg_nearest_stronghold(const LVL*, w1 x, w2 z, x3 i32 out[3]) -> w0 1: where an eye of ender flies, or 0: none in this
; dimension. The corner of the ring chunk whose block 8, 8 is nearest, y 0; whether a stronghold starts there is not
; asked. Main thread. Horizon: horizon-client/src/game/world/end.rs, throw_ender_eye
FN _sg_nearest_stronghold
    ENTER
    mov x19, x0
    mov w21, w1
    mov w22, w2
    mov x23, x3
    GOT x16, _gen_world
    blr x16
    cbz x0, 9f
    ldr w9, [x0, #WG_DIM]
    ldr w10, [x19, #LVL_DIM]
    cmp w9, w10
    b.ne 9f
    ldr x9, [x0, #WG_STRUCT]
    cbz x9, 9f
    ldr w9, [x9, #SG_NRINGS]
    cbz w9, 9f
    GOT x16, _gen_lend
    blr x16
    cbz x0, 9f
    mov x24, x1
    bl sw_get
    mov w1, w21
    mov w2, w22
    mov x3, #-1
    mov x4, #0
    bl ring_next
    mov x25, x0
    mov x0, x24
    GOT x16, _gen_return
    blr x16
    cbz x25, 9f
    ldp w9, w10, [x25, #RN_FX]
    lsl w9, w9, #4
    lsl w10, w10, #4
    stp w9, wzr, [x23]
    str w10, [x23, #8]
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; A worker for the main thread's questions, where worldgen.s does not lend one of its own: made once per world.
; _gen_lend() -> x0 WT* or 0, x1 what _gen_return(x0) wants back. Called through the GOT, or these would stay
.globl _gen_lend, _gen_return, _gen_world
.weak_definition _gen_lend
.weak_definition _gen_return
.weak_definition _gen_world
.p2align 2
_gen_lend:
    ENTER
    GOT x16, _gen_world
    blr x16
    cbz x0, 9f
    ldr x20, [x0, #WG_STRUCT]
    cbz x20, 8f
    ldr x19, [x20, #SG_OWN]
    cbnz x19, 7f
    bl _wt_new
    mov x19, x0
    str x0, [x20, #SG_OWN]
7:  mov x0, x19
    mov x1, x19
    LEAVE
8:  mov x0, #0
9:  LEAVE
_gen_return:
    ret
_gen_world:
    mov x0, #0
    ret
; save.s, without which nothing was ever saved
.globl _save_entry_get, _save_entry_set, _save_side_fill
.weak_definition _save_entry_get
.weak_definition _save_entry_set
.weak_definition _save_side_fill
.p2align 2
_save_entry_get:
_save_entry_set:
_save_side_fill:
    mov x0, #0
    ret

; _sg_refs(WT*, w1 cx, w2 cz, x3 {i32 structure, cx, cz}[] out, w4 room) -> w0 how many: the chunk's structure references,
; in vanilla's order within a structure. Costs nothing between a chunk's _sg_begin and the next one's
FN _sg_refs
    ENTER
    mov x21, x3
    mov w22, w4
    mov w23, w1
    mov w24, w2
    bl sw_get
    cbz x0, 9f
    mov x19, x0
    ldr w9, [x19, #SW_REFOK]
    ldp w10, w11, [x19, #SW_REFX]
    cmp w10, w23
    ccmp w11, w24, #0, eq
    ccmp w9, #0, #4, eq
    b.ne 1f
    mov x1, #0
    bl beard_set
1:  mov x0, x19
    mov w1, w23
    mov w2, w24
    bl refs_get
    ldr w0, [x19, #SW_NREF]
    cmp w0, w22
    csel w0, w0, w22, lo
    ldr x9, [x19, #SW_REF]
    mov w10, w0
2:  cbz w10, 3f
    ldr x11, [x9], #8
    ldr w12, [x11, #SR_SD]
    ldp w13, w14, [x11, #SR_CX]
    stp w12, w13, [x21], #8
    str w14, [x21], #4
    sub w10, w10, #1
    b 2b
3:  LEAVE
9:  mov w0, #0
    LEAVE

; _sg_inside(const WG*, w1 structure, w2 cx, w3 cz: one of a chunk's references, x4 const i32 pos[3]) -> w0 bits: 1 pos is
; in the start's box (getStructureAt), 2 in one of its pieces as placed (structureHasPieceAt); or -1, the start is not
; held: ask a worker for _sg_hold. Any thread, makes nothing (cached_structures_reaching_in)
FN _sg_inside
    ENTER 16
    mov x19, x4
    mov w22, w2
    mov w23, w3
    mov w24, #0
    ldr x20, [x0, #WG_STRUCT]
    cbz x20, 9f
    mov w21, w1
    bl set_of
    tbnz w0, #31, 9f
    mov w25, w0
    add x0, x20, #SG_LOCK
    bl _pthread_mutex_lock
    mov w24, #-1
    mov w1, w25
    mov w2, w22
    mov w3, w23
    bl held
    mov x26, x0
    cbz x0, 8f
    ldr w9, [x26, #SR_STATE]
    cbz w9, 8f
    mov w24, #0
    cmp w9, #2
    b.ne 8f
    ldr w9, [x26, #SR_SD]
    cmp w9, w21
    b.ne 8f
    ldr w9, [x20, #SG_CLOCK]
    str w9, [x26, #SR_USED]
    ldr w9, [x26, #SR_PINS]
    add w9, w9, #1
    str w9, [x26, #SR_PINS]
    add x0, x20, #SG_LOCK
    bl _pthread_mutex_unlock
    add x0, x26, #SR_BOX
    mov w1, #0
    bl within
    mov w24, w0
    add x0, x26, #SR_LOCK           ; boxes move while the pieces are placed
    bl _pthread_mutex_lock
    ldr x27, [x26, #SR_PC]
    ldr w28, [x26, #SR_NPC]
1:  mov x0, x27
    bl _sp_dy
    mov w1, w0
    mov x0, x27
    bl within
    cbnz w0, 2f
    add x27, x27, #PI_BYTES
    subs w28, w28, #1
    b.ne 1b
    b 3f
2:  orr w24, w24, #2
3:  add x0, x26, #SR_LOCK
    bl _pthread_mutex_unlock
    add x0, x20, #SG_LOCK
    bl _pthread_mutex_lock
    ldr w9, [x26, #SR_PINS]
    sub w9, w9, #1
    str w9, [x26, #SR_PINS]
8:  add x0, x20, #SG_LOCK
    bl _pthread_mutex_unlock
9:  mov w0, w24
    LEAVE
; within(x0 const i32 box[6], w1 how far it moved up, x19 pos) -> w0. Leaf
within:
    ldp w9, w10, [x0]
    ldp w11, w12, [x0, #8]
    ldp w13, w14, [x0, #16]
    ldp w15, w16, [x19]
    ldr w17, [x19, #8]
    sub w16, w16, w1
    cmp w15, w9
    ccmp w15, w12, #0, ge
    b.gt 1f
    cmp w16, w10
    ccmp w16, w13, #0, ge
    b.gt 1f
    cmp w17, w11
    ccmp w17, w14, #0, ge
    b.gt 1f
    mov w0, #1
    ret
1:  mov w0, #0
    ret
; _sg_hold(WT*, w1 structure, w2 cx, w3 cz) -> w0 1: the start is held now. On a worker, between chunks
FN _sg_hold
    ENTER
    mov w21, w1
    mov w22, w2
    mov w23, w3
    bl sw_get
    cbz x0, 9f
    mov x19, x0
    ldr x20, [x19, #SW_SG]
    mov x1, #0
    bl beard_set
    mov w1, w21
    bl set_of
    tbnz w0, #31, 9f
    mov w1, w0
    mov x0, x19
    mov w2, w22
    mov w3, w23
    bl start_get
    cbz x0, 9f
    mov x24, x0
    add x0, x20, #SG_LOCK
    bl _pthread_mutex_lock
    ldr w9, [x24, #SR_PINS]
    sub w9, w9, #1
    str w9, [x24, #SR_PINS]
    add x0, x20, #SG_LOCK
    bl _pthread_mutex_unlock
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; _sg_save(WT*, w1 cx, w2 cz, NW*): the compound "structures" of a chunk in a save, starts and References, into the
; compound that is open. On a worker, never between a chunk's _sg_begin and its end. What placing pieces changed is in it,
; so it belongs into the save as late as the chunk itself. Horizon: StructureStart::save, terrain.rs (structures)
FN _sg_save
    ENTER 16
    mov x21, x3
    mov w22, w1
    mov w23, w2
    bl sw_get
    mov x19, x0
    mov x0, x21
    CSTR x1, "structures"
    bl _nbtw_begin
    mov x0, x21
    CSTR x1, "starts"
    bl _nbtw_begin
    cbz x19, 8f
    ldr x20, [x19, #SW_SG]
    mov x0, x19
    mov x1, #0
    bl beard_set
    mov x0, x19
    mov w1, w22
    mov w2, w23
    mov w3, #0
    bl rings_near
    mov w24, #0
1:  ldr w9, [x20, #SG_NPOSS]
    cmp w24, w9
    b.hs 8f
    add x9, x20, #SG_POSS
    ldrb w25, [x9, w24, uxtw]
    add w24, w24, #1
    mov w0, w25
    bl ss_at
    mov x1, x0
    mov x0, x20
    mov w2, w22
    mov w3, w22
    mov w4, w23
    mov w5, w23
    mov x6, #0
    mov w7, w25
    bl candidates
    cbz w0, 1b
    mov x0, x19
    mov w1, w25
    mov w2, w22
    mov w3, w23
    bl start_get
    cbz x0, 1b
    mov x26, x0
    add x0, x26, #SR_LOCK
    bl _pthread_mutex_lock
    mov x0, x19
    mov x1, x26
    mov x2, x21
    bl start_save
    add x0, x26, #SR_LOCK
    bl _pthread_mutex_unlock
    add x0, x20, #SG_LOCK
    bl _pthread_mutex_lock
    ldr w9, [x26, #SR_PINS]
    sub w9, w9, #1
    str w9, [x26, #SR_PINS]
    add x0, x20, #SG_LOCK
    bl _pthread_mutex_unlock
    b 1b
8:  mov x0, x21
    bl _nbtw_end
    mov x0, x21
    CSTR x1, "References"
    bl _nbtw_begin
    cbz x19, 9f
    mov x0, x19
    mov w1, w22
    mov w2, w23
    bl refs_get
    ; the starts of one structure go into one array: at its first one all of them
    ldr w24, [x19, #SW_NREF]
    ldr x25, [x19, #SW_REF]
    lsl w0, w24, #3
    add w0, w0, #8
    bl _malloc
    cbz x0, Loom
    mov x28, x0
    mov w26, #0
2:  cmp w26, w24
    b.hs 7f
    ldr x9, [x25, x26, lsl #3]
    ldr w27, [x9, #SR_SD]
    mov w10, #0
3:  cmp w10, w26                    ; was it there before?
    b.hs 4f
    ldr x11, [x25, x10, lsl #3]
    ldr w11, [x11, #SR_SD]
    add w10, w10, #1
    cmp w11, w27
    b.ne 3b
    b 6f
4:  mov w3, #0
5:  ldr x11, [x25, x10, lsl #3]
    ldr w12, [x11, #SR_SD]
    cmp w12, w27
    b.ne 1f
    ldr x12, [x11, #SR_CX]          ; x in the low half, z above it: ChunkPos.toLong
    str x12, [x28, w3, uxtw #3]
    add w3, w3, #1
1:  add w10, w10, #1
    cmp w10, w24
    b.lo 5b
    str w3, [sp]
    ldr x0, [x20, #SG_WG]
    mov w1, w27
    bl _sg_name
    mov x1, x0
    mov x0, x21
    mov x2, x28
    ldr w3, [sp]
    bl _nbtw_longs
6:  add w26, w26, #1
    b 2b
7:  mov x0, x28
    bl _free
9:  mov x0, x21
    bl _nbtw_end
    mov x0, x21
    bl _nbtw_end
    LEAVE

; structures(WT*, w1 cx, w2 cz, NW*): the bytes of a compound with that entry only: 3 before it, 1 behind
structures:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov x22, x3
    mov x0, x22
    bl _nbtw_init
    mov x0, x22
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov x3, x22
    bl _sg_save
    mov x0, x22
    bl _nbtw_end
    LEAVE

; _sg_chunk(WT*, chunk*): completes the CH_SIDE of a chunk that is generated, before its first save: its structures, and an entry
; for every block with a block entity. On the worker that made it, when no chunk is begun
FN _sg_chunk
    ENTER NW_SIZE
    mov x19, x1
    mov x20, x0
    ldp w1, w2, [x19, #CH_X]
    mov x3, sp
    bl structures
    mov x0, x19
    ldp x1, x2, [sp, #NW_BUF]
    add x1, x1, #3
    sub x2, x2, #4
    GOT x16, _save_side_fill
    blr x16
    mov x0, sp
    bl _nbtw_free
    mov x0, x20                     ; the mobs its structures bring
    bl sw_get
    cbz x0, 9f
    ldr x9, [x0, #SW_SG]
    ldr x1, [x19, #CH_X]
    ldr x2, [x0, #SW_REF]
    ldr w3, [x0, #SW_NREF]
    mov x0, x9
    bl spot_put
9:  LEAVE

; _sg_flush(): the starts whose pieces changed go into the records of their chunks, so that what is built of a structure after a
; restart fits what stands (minecraft: the start's chunk is saved with them). A chunk that is not generated yet gets a record of an
; unfinished one with only this. Any thread that has just saved a chunk, between chunks
FN _sg_flush
    ENTER NW_SIZE
1:  GOT x16, _gen_world
    blr x16
    cbz x0, 9f
    ldr x20, [x0, #WG_STRUCT]
    cbz x20, 9f
    ldr w9, [x20, #SG_NDIRTY]
    cbz w9, 9f
    add x0, x20, #SG_LOCK
    bl _pthread_mutex_lock
    ldr x22, [x20, #SG_BUCK]
    mov w23, #BUCKETS
    mov w24, #0
2:  ldr x25, [x22], #8
3:  cbz x25, 4f
    ldr w9, [x25, #SR_DIRTY]
    cbnz w9, 5f
    ldr x25, [x25, #SR_NEXT]
    b 3b
4:  subs w23, w23, #1
    b.ne 2b
    b 6f
5:  str wzr, [x25, #SR_DIRTY]
    ldr w9, [x20, #SG_NDIRTY]
    sub w9, w9, #1
    str w9, [x20, #SG_NDIRTY]
    ldp w21, w22, [x25, #SR_CX]
    mov w24, #1
6:  add x0, x20, #SG_LOCK
    bl _pthread_mutex_unlock
    cbz w24, 9f
    GOT x16, _gen_lend
    blr x16
    cbz x0, 9f
    mov x26, x1
    mov w1, w21
    mov w2, w22
    mov x3, sp
    bl structures
    mov x0, x26
    GOT x16, _gen_return
    blr x16
    mov w0, w21
    mov w1, w22
    CSTR x2, "structures"
    ldp x3, x4, [sp, #NW_BUF]
    add x3, x3, #3
    sub x4, x4, #4
    mov w5, #1
    GOT x16, _save_entry_set
    blr x16
    mov x0, sp
    bl _nbtw_free
    b 1b
9:  LEAVE

; start_save(SW*, SR*, NW*): one start under its name
start_save:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    ldr x22, [x19, #SW_SG]
    ldr x0, [x22, #SG_WG]
    ldr w1, [x20, #SR_SD]
    bl _sg_name
    mov x1, x0
    mov x0, x21
    bl _nbtw_begin
    mov x0, x21
    CSTR x1, "ChunkX"
    ldrsw x2, [x20, #SR_CX]
    bl _nbtw_int
    mov x0, x21
    CSTR x1, "ChunkZ"
    ldrsw x2, [x20, #SR_CZ]
    bl _nbtw_int
    mov x0, x21
    CSTR x1, "references"
    ldrsw x2, [x20, #SR_REFS]
    bl _nbtw_int
    ldr x23, [x20, #SR_PC]
    ldr w24, [x20, #SR_NPC]
    mov w3, #0
    mov x9, x23
    mov w10, w24
1:  ldrb w11, [x9, #PI_KIND]
    cmp w11, #PK_MROOM              ; those are not saved
    cinc w3, w3, ne
    add x9, x9, #PI_BYTES
    subs w10, w10, #1
    b.ne 1b
    mov x0, x21
    CSTR x1, "Children"
    mov w2, #10
    bl _nbtw_list
2:  ldrb w9, [x23, #PI_KIND]
    cmp w9, #PK_MROOM
    b.eq 5f
    mov x0, x23
    mov x1, x20
    mov x2, x21
    mov x3, x22
    cbz w9, 3f
    bl _sp_save
    b 4f
3:  bl _jig_save
4:  mov x0, x21
    bl _nbtw_end
5:  add x23, x23, #PI_BYTES
    subs w24, w24, #1
    b.ne 2b
    mov x0, x21
    bl _nbtw_end
    LEAVE

; ---------------------------------------------------------------- mobs that structures bring (natural spawning)
; Which mobs spawn at a place depends on the structures that hold it. Asked for every attempt on the main thread, so a worker
; writes down for each chunk that refers to a structure with spawn_overrides the boxes it needs, before the chunk is shown.
; What is written never changes and stays until the world ends; the main thread reads it without a lock.
.set SPOTS, 1024            ; buckets, a power of 2
.set SP_NEXT, 0             ; SP* in the bucket
.set SP_KEY, 8              ; u32 chunk x, z
.set SP_N, 16               ; u32 structures; then as many SPE, then the boxes
.set SP_LIST, 24
.set SPE_SO, 0              ; SO* of spawn.s
.set SPE_BOX, 8             ; i32[6] reach of the start
.set SPE_NPC, 32            ; u32 pieces that touch the chunk, as they were placed
.set SPE_AT, 36             ; u32 where their i32[6] are, from the SP
.set SPE_BYTES, 40
.set PD_NEXT, 0             ; a loaded chunk's references, until _sg_loaded: PD*, u32 chunk x, z, u32 how many, then
.set PD_KEY, 8              ; {u32 structure, i32 cx, cz}
.set PD_N, 16
.set PD_LIST, 20
.set PD_MAX, 16
.set PD_BYTES, PD_LIST + PD_MAX*12
.set SPO_HAS, 0             ; of spawn.s SO: u8 bit per category it has a list for
.set SPO_PIECE, 1           ; u8 bit per category: the list counts inside a piece only
.set SPO_FORT, 2
.set SPO_MAX, 64
.zerofill __DATA,__bss,spo_tab,SPO_MAX*8,3      ; SO* per structure of the pack, 0 without spawn_overrides. Once per process
.zerofill __DATA,__bss,spo_ok,4,2
; spawn.s
.globl _spawn_structure, _spawn_structure_pick, _spawn_structure_fn
.weak_definition _spawn_structure
.weak_definition _spawn_structure_pick
.weak_definition _spawn_structure_fn
.p2align 2
_spawn_structure:
_spawn_structure_pick:
    mov x0, #0
    mov w1, #0
    ret
.data                               ; not at the start of the section
.p2align 3
    .quad 0
_spawn_structure_fn: .quad 0
.text

; HASH out, key: SP** offset of the bucket of a chunk
.macro SPOT o, k, t
    lsr \t, \k, #32
    add \o, \k, \t, lsl #5
    sub \o, \o, \t
    and \o, \o, #(SPOTS-1)
.endm

; spots_make(x19 WG*, x20 SG*): the lists of the structures, and this world's empty table. Main thread
spots_make:
    ENTER
    ADR x21, spo_tab
    ADR x22, spo_ok
    ldr w9, [x22]
    cbnz w9, 4f
    mov w9, #1
    str w9, [x22]
    ldr w23, [x20, #SG_NSD]
    cmp w23, #SPO_MAX
    b.hi Lbad
    mov w24, #0
1:  cmp w24, w23
    b.hs 4f
    mov x0, x19
    mov w1, w24
    bl _sg_name
    GOT x16, _spawn_structure
    blr x16
    cbz x0, 3f
    ldrb w9, [x0, #SPO_HAS]
    ldrb w10, [x0, #SPO_FORT]
    orr w9, w9, w10
    cbz w9, 3f
    str x0, [x21, w24, uxtw #3]
    mov w9, #2                      ; there is one with a list
    str w9, [x22]
3:  add w24, w24, #1
    b 1b
4:  mov w0, #SPOTS
    mov w1, #8
    bl _wa_calloc
    cbz x0, Loom
    str x0, [x20, #SG_SPOT]
    ADR x10, _sg_spawns
    GOT x9, _spawn_structure_fn
    str x10, [x9]
    LEAVE

; _sg_spawns(LVL*, w1 category, w2 x, w3 y, w4 z, w5 1 = nether bricks below) -> x0 SW* list or 0 = the biome's, w1 count:
; _spawn_structure_fn. Main thread; no lock, no search, no allocation (spawn_selection.rs vanilla_mobs_with_weight, structures.rs
; reaching)
FN _sg_spawns
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp w1, w5, [sp, #16]
    stp w2, w3, [sp, #24]
    str w4, [sp, #32]
    GOT x16, _gen_world
    blr x16
    cbz x0, 8f
    ldr x9, [x0, #WG_STRUCT]
    cbz x9, 8f
    ldr x9, [x9, #SG_SPOT]
    cbz x9, 8f
    ldr w10, [sp, #24]
    ldr w11, [sp, #32]
    asr w10, w10, #4
    asr w11, w11, #4
    orr x10, x10, x11, lsl #32
    SPOT x12, x10, x13
    add x9, x9, x12, lsl #3
    ldar x0, [x9]
1:  cbz x0, 8f
    ldr x11, [x0, #SP_KEY]
    cmp x11, x10
    b.eq 2f
    ldr x0, [x0, #SP_NEXT]
    b 1b
2:  add x1, sp, #24
    ldp w2, w3, [sp, #16]
    bl spot_ask
    ldp x29, x30, [sp], #48
    ret
8:  mov x0, #0
    mov w1, #0
    ldp x29, x30, [sp], #48
    ret
; spot_ask(SP*, const i32 pos[3], w2 category, w3 bricks): what the structures of that chunk say of the place
spot_ask:
    ENTER MAXREF*16
    mov x20, x0
    mov x19, x1
    mov w21, w2
    mov w22, w3
    ldr w23, [x20, #SP_N]
    add x24, x20, #SP_LIST
    mov x25, sp
1:  add x0, x24, #SPE_BOX
    mov w1, #0
    bl within
    str w0, [x25, #12]
    ldr x9, [x24, #SPE_SO]
    str x9, [x25]
    ldp w26, w27, [x24, #SPE_NPC]
    add x27, x20, x27
    mov w0, #0
2:  cbz w26, 3f
    mov x0, x27
    mov w1, #0
    bl within
    add x27, x27, #24
    sub w26, w26, #1
    cbz w0, 2b
3:  str w0, [x25, #8]
    add x25, x25, #16
    add x24, x24, #SPE_BYTES
    subs w23, w23, #1
    b.ne 1b
    mov x0, sp
    ldr w1, [x20, #SP_N]
    mov w2, w21
    mov w3, w22
    GOT x16, _spawn_structure_pick
    blr x16
    LEAVE

; touching(SR*, x1 chunk x | z << 32, x2 i32[6] out[] or 0) -> w0 how many pieces, as placed, touch the chunk's columns
touching:
    ENTER
    mov x19, x0
    lsl w20, w1, #4
    lsr x9, x1, #32
    lsl w21, w9, #4
    mov x22, x2
    mov w23, #0
    add x0, x19, #SR_LOCK
    bl _pthread_mutex_lock
    ldr x24, [x19, #SR_PC]
    ldr w25, [x19, #SR_NPC]
1:  cbz w25, 9f
    ldp w9, w10, [x24, #PI_BOX]     ; min x, y
    ldp w11, w12, [x24, #PI_BOX+8]  ; min z, max x
    ldp w13, w14, [x24, #PI_BOX+16] ; max y, z
    add w15, w20, #15
    add w16, w21, #15
    cmp w9, w15
    ccmp w12, w20, #8, le
    ccmp w11, w16, #0, ge
    ccmp w14, w21, #8, le
    b.lt 3f
    add w23, w23, #1
    cbz x22, 3f
    mov x0, x24
    bl _sp_dy
    ldp w9, w10, [x24, #PI_BOX]
    ldp x11, x12, [x24, #PI_BOX+8]
    add w10, w10, w0
    add w13, w12, w0
    bfi x12, x13, #0, #32
    stp w9, w10, [x22]
    stp x11, x12, [x22, #8]
    add x22, x22, #24
3:  add x24, x24, #PI_BYTES
    sub w25, w25, #1
    b 1b
9:  add x0, x19, #SR_LOCK
    bl _pthread_mutex_unlock
    mov w0, w23
    LEAVE

; spot_put(SG*, x1 chunk x | z << 32, SR*[] refs in the chunk's order, w3 how many): writes the chunk down unless it is known.
; Worker; the starts are pinned
spot_put:
    ENTER
    mov x20, x0
    mov x21, x1
    mov x22, x2
    mov w23, w3
    ldr x28, [x20, #SG_SPOT]
    cbz x28, 9f
    SPOT x9, x21, x10
    add x28, x28, x9, lsl #3
    ; how large: x24 structures, x25 pieces
    mov w24, #0
    mov w25, #0
    mov w26, #0
1:  cmp w26, w23
    b.hs 2f
    ldr x0, [x22, x26, lsl #3]
    add w26, w26, #1
    bl so_of
    cbz x9, 1b
    add w24, w24, #1
    ldrb w9, [x9, #SPO_PIECE]
    cbz w9, 1b
    mov x1, x21
    mov x2, #0
    bl touching
    add w25, w25, w0
    b 1b
2:  cbz w24, 9f
    ldar x9, [x28]
3:  cbz x9, 4f
    ldr x10, [x9, #SP_KEY]
    cmp x10, x21
    b.eq 9f
    ldr x9, [x9, #SP_NEXT]
    b 3b
4:  mov w9, #SPE_BYTES
    umull x0, w24, w9
    mov w9, #24
    umaddl x0, w25, w9, x0
    add x0, x0, #SP_LIST
    mov w1, #1
    bl _wa_calloc
    cbz x0, Loom
    mov x19, x0
    str x21, [x19, #SP_KEY]
    str w24, [x19, #SP_N]
    add x27, x19, #SP_LIST          ; SPE
    mov w9, #SPE_BYTES
    umaddl x25, w24, w9, x27        ; boxes
    mov w26, #0
5:  cmp w26, w23
    b.hs 7f
    ldr x0, [x22, x26, lsl #3]
    add w26, w26, #1
    bl so_of
    cbz x9, 5b
    str x9, [x27, #SPE_SO]
    ldr q0, [x0, #SR_BOX]
    ldr d1, [x0, #SR_BOX+16]
    str q0, [x27, #SPE_BOX]
    str d1, [x27, #SPE_BOX+16]
    sub x10, x25, x19
    stp wzr, w10, [x27, #SPE_NPC]
    ldrb w9, [x9, #SPO_PIECE]
    cbz w9, 6f
    mov x1, x21
    mov x2, x25
    bl touching
    str w0, [x27, #SPE_NPC]
    mov w9, #24
    umaddl x25, w0, w9, x25
6:  add x27, x27, #SPE_BYTES
    b 5b
7:  add x0, x20, #SG_LOCK
    bl _pthread_mutex_lock
    ldr x9, [x28]
    str x9, [x19, #SP_NEXT]
    stlr x19, [x28]                 ; whole before anyone can find it
    add x0, x20, #SG_LOCK
    bl _pthread_mutex_unlock
9:  LEAVE
; so_of(x0 SR*) -> x9 its SO* or 0. Leaf, keeps x0
so_of:
    ldr w10, [x0, #SR_SD]
    ADR x9, spo_tab
    ldr x9, [x9, w10, uxtw #3]
    ret

; _sg_seen(chunk*, const u8 *nbt, u64 len): save.s calls it for a record it has read. The references its "structures" name to
; structures with spawn_overrides wait for _sg_loaded, which has a worker. Only what the save says counts, as in Horizon
; (save.rs decode_structure_refs): a chunk of an older world has none. Any thread
FN _sg_seen
    ENTER 4*NV_SIZE+NI_SIZE         ; the record, structures, References, an entry
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ADR x9, spo_ok
    ldr w9, [x9]
    cmp w9, #1                      ; 1 = no structure has a list
    b.ls 9f
    GOT x16, _gen_world
    blr x16
    cbz x0, 9f
    mov x26, x0
    ldr x20, [x0, #WG_STRUCT]
    cbz x20, 9f
    mov x0, sp
    mov x1, x21
    mov x2, x22
    bl _nbtr_root
    cbz w0, 9f
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "structures"
    bl _nbtr_get
    cbz w0, 9f
    add x0, sp, #2*NV_SIZE
    add x1, sp, #NV_SIZE
    CSTR x2, "References"
    bl _nbtr_get
    cbz w0, 9f
    mov x25, #0                     ; PD*
    add x0, sp, #4*NV_SIZE
    add x1, sp, #2*NV_SIZE
    bl _nbtr_iter
1:  add x0, sp, #4*NV_SIZE
    add x1, sp, #3*NV_SIZE
    bl _nbtr_next
    cbz w0, 7f
    cmp w0, #12                     ; long array
    b.ne 1b
    ldr w9, [sp, #3*NV_SIZE+NV_COUNT]
    cbz w9, 1b
    mov w23, #0                     ; which structure?
2:  ldr w9, [x20, #SG_NSD]
    cmp w23, w9
    b.hs 1b
    ADR x9, spo_tab
    ldr x9, [x9, w23, uxtw #3]
    cbz x9, 3f
    mov x0, x26
    mov w1, w23
    bl _sg_name
    mov x24, x0
    bl _strlen
    ldr w9, [sp, #3*NV_SIZE+NV_KEYLEN]
    cmp x0, x9
    b.ne 3f
    mov x2, x0
    mov x0, x24
    ldr x1, [sp, #3*NV_SIZE+NV_KEY]
    bl _memcmp
    cbz w0, 4f
3:  add w23, w23, #1
    b 2b
4:  cbnz x25, 5f
    mov w0, #1
    mov w1, #PD_BYTES
    bl _wa_calloc
    cbz x0, Loom
    mov x25, x0
    ldr x9, [x19, #CH_X]
    str x9, [x25, #PD_KEY]
5:  ldr x9, [sp, #3*NV_SIZE+NV_PTR]
    ldr w10, [sp, #3*NV_SIZE+NV_COUNT]
    ldr w11, [x25, #PD_N]
6:  cmp w11, #PD_MAX
    b.hs 7f
    ldr x12, [x9], #8
    rev x12, x12                    ; x in the low half, z above it
    add x13, x25, #PD_LIST
    mov w14, #12
    umaddl x13, w11, w14, x13
    str w23, [x13]
    str w12, [x13, #4]
    lsr x12, x12, #32
    str w12, [x13, #8]
    add w11, w11, #1
    str w11, [x25, #PD_N]
    subs w10, w10, #1
    b.ne 6b
    b 1b
7:  cbz x25, 9f
    add x0, x20, #SG_LOCK
    bl _pthread_mutex_lock
    ldr x9, [x20, #SG_PEND]
    str x9, [x25, #PD_NEXT]
    str x25, [x20, #SG_PEND]
    add x0, x20, #SG_LOCK
    bl _pthread_mutex_unlock
9:  LEAVE

; _sg_loaded(chunk*): stream.s calls it for a chunk that came from the disk, before it is shown: makes the starts _sg_seen noted,
; from the seed and the save, and writes their boxes down. A thread that has no worker
FN _sg_loaded
    ENTER PD_MAX*8
    ldr x21, [x0, #CH_X]
    GOT x16, _gen_world
    blr x16
    cbz x0, 9f
    ldr x20, [x0, #WG_STRUCT]
    cbz x20, 9f
    ldr x9, [x20, #SG_PEND]
    cbz x9, 9f
    add x0, x20, #SG_LOCK
    bl _pthread_mutex_lock
    mov x19, #0
    add x10, x20, #SG_PEND
1:  ldr x9, [x10]                   ; all of this chunk; the first one found is the last one read
    cbz x9, 3f
    ldr x11, [x9, #PD_KEY]
    cmp x11, x21
    b.eq 2f
    mov x10, x9
    b 1b
2:  ldr x11, [x9, #PD_NEXT]
    str x11, [x10]
    cbnz x19, 1b
    mov x19, x9
    b 1b
3:  add x0, x20, #SG_LOCK
    bl _pthread_mutex_unlock
    cbz x19, 9f
    GOT x16, _gen_lend
    blr x16
    cbz x0, 9f
    mov x22, x1
    bl sw_get
    mov x23, x0
    cbz x0, 8f
    mov x1, #0
    bl beard_set
    mov w24, #0
    mov w25, #0                     ; starts
    add x26, x19, #PD_LIST
4:  ldr w9, [x19, #PD_N]
    cmp w24, w9
    b.hs 6f
    ldr w1, [x26]
    bl set_of
    tbnz w0, #31, 5f
    mov w1, w0
    mov x0, x23
    ldp w2, w3, [x26, #4]
    bl start_get
    cbz x0, 5f
    str x0, [sp, w25, uxtw #3]
    add w25, w25, #1
    ldr w9, [x0, #SR_SD]            ; the seed may put another one of the set there
    ldr w10, [x26]
    cmp w9, w10
    b.eq 5f
    sub w25, w25, #1
    bl unpin_one
5:  add x26, x26, #12
    add w24, w24, #1
    b 4b
6:  mov x0, x20
    mov x1, x21
    mov x2, sp
    mov w3, w25
    bl spot_put
7:  cbz w25, 8f
    sub w25, w25, #1
    ldr x0, [sp, w25, uxtw #3]
    bl unpin_one
    b 7b
8:  mov x0, x22
    GOT x16, _gen_return
    blr x16
9:  LEAVE
; unpin_one(SR*), x20 = SG
unpin_one:
    ENTER
    mov x19, x0
    add x0, x20, #SG_LOCK
    bl _pthread_mutex_lock
    ldr w9, [x19, #SR_PINS]
    sub w9, w9, #1
    str w9, [x19, #SR_PINS]
    add x0, x20, #SG_LOCK
    bl _pthread_mutex_unlock
    LEAVE
