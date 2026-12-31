; climate.s: the zoom (wg_zoom), the climate search (wg_climate) and the biomes of whole chunks (wg_biomes)
; against the oracle, the search against a plain scan of the table, and time per chunk.
;   tools/t.sh climate density vterrain noise rng jmath pack json
.include "test.inc"
.include "worldgen.inc"
.include "test/wgtest.inc"
.zerofill __DATA,__bss,names,4*256,4
.zerofill __DATA,__bss,table,8192*64,4          ; i64[7] distances' bounds as i32 min[7], max[7], biome
.zerofill __DATA,__bss,tablen,8,3
.zerofill __DATA,__bss,quick,512,4              ; WG with a seed only
.section __DATA,__const
.p2align 3
files: .quad Lf0, Lf1
params: .quad Lp0, Lp1, Lp2, Lp3, Lp4, Lp5, Lp6
.section __TEXT,__cstring,cstring_literals
Lf0: .asciz "build/bench/horizon/horizon-macos-arm64/.local/datagen/out/reports/biome_parameters/minecraft/overworld.json"
Lf1: .asciz "build/bench/horizon/horizon-macos-arm64/.local/datagen/out/reports/biome_parameters/minecraft/nether.json"
Lp0: .asciz "temperature"
Lp1: .asciz "humidity"
Lp2: .asciz "continentalness"
Lp3: .asciz "erosion"
Lp4: .asciz "weirdness"
Lp5: .asciz "depth"
Lp6: .asciz "offset"
.text

; x0 = WG*: adds the biomes, from the pack's report or from the loose file
Linit:
    ENTER 32
    mov x19, x0
    ldr w20, [x0, #WG_DIM]
    mov x1, #0
    cmp w20, #2
    b.eq 1f
    ADR x9, files
    ldr x0, [x9, w20, uxtw #3]
    mov x1, sp
    bl _rt_read_file
    mov x1, x0
    ldr x2, [sp]
1:  mov x0, x19
    CKCALL _cm_init
    LEAVE

FN _main
    ENTER 32
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
2:  CSTR x0, "SKIP all: no data pack or no biome parameter report\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  ADR x9, files
    ldr x0, [x9]
    mov x1, sp
    bl _rt_read_file
    cbz x0, 2b
    bl _free
    bl Tzoom
    mov w0, #0
    bl Tscan
    mov w0, #1
    bl Tscan
    mov w0, #0
    bl Ttime
    mov w0, #1
    bl Ttime
    mov w0, #2
    bl Ttime
    bl Tclimate
    bl Tbiomes
    CSTR x0, "climate"
    bl _t_done
    LEAVE

Tzoom:
    ENTER 32
    CSTR x0, "wg_zoom.bin"
    mov x1, #48
    bl Lfx2
    cbz x0, 9f
    mov x19, x0
    mov x20, x1
    mov x21, #0
    mov x22, #0
    mov x23, x1
1:  ldr x0, [x19]
    mov w1, #0
    bl Lworld
    mov x24, x0
    ldr x9, [x0, #WG_CLIM]
    ldr x9, [x9, #16]               ; CL_ZSEED
    ldr x10, [x19, #8]
    cmp x9, x10
    cset x0, eq
    CHECK "obfuscated seed", x21
    mov x0, x24
    ldp w1, w2, [x19, #16]
    ldr w3, [x19, #24]
    mov x4, sp
    CKCALL _cl_zoom
    ldr x9, [sp]
    ldur x10, [x19, #28]
    ldr w11, [sp, #8]
    ldr w12, [x19, #36]
    cmp x9, x10
    ccmp w11, w12, #0, eq
    cset x0, eq
    add x22, x22, x0
    CHECK "zoom", x21
    add x19, x19, #48
    add x21, x21, #1
    cmp x21, x20
    b.ne 1b
    stp x22, x20, [sp]
    CSTR x0, "zoom: %ld of %ld blocks pick the same quarter\n"
    bl _printf
9:  LEAVE

; w0 = dimension: the search against a scan of all entries, on random climates and on ones that sit on bounds.
; Ties between different biomes are only counted: the scan does not know the tree order.
Tscan:
    ENTER 64
    mov w19, w0
    ADR x9, files
    ldr x0, [x9, w0, uxtw #3]
    mov x1, sp
    bl _rt_read_file
    ldr x1, [sp]
    bl _jd_parse
    CSTR x1, "biomes"
    bl _jd_need
    ldr w20, [x0, #JN_COUNT]
    ldr x21, [x0, #JN_CHILD]
    ADR x22, table
1:  mov x0, x21
    CSTR x1, "parameters"
    bl _jd_need
    mov x23, x0
    mov x24, #0
2:  ADR x9, params
    ldr x1, [x9, x24, lsl #3]
    mov x0, x23
    bl _jd_need
    mov x25, x0
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_ARR
    b.ne 3f
    ldr x0, [x25, #JN_CHILD]
    ldr x25, [x0, #JN_NEXT]
3:  bl _jd_f32
    MOV32 w9, 0x461c4000
    fmov s1, w9
    fmul s0, s0, s1
    fcvtzs w9, s0
    str w9, [x22, x24, lsl #2]
    mov x0, x25
    bl _jd_f32
    MOV32 w9, 0x461c4000
    fmov s1, w9
    fmul s0, s0, s1
    fcvtzs w9, s0
    add x10, x22, x24, lsl #2
    str w9, [x10, #28]
    add x24, x24, #1
    cmp x24, #7
    b.ne 2b
    mov x0, x21
    CSTR x1, "biome"
    bl _jd_need
    mov x1, sp
    mov w2, #64
    bl _jd_id
    bl _biome_find
    str w0, [x22, #56]
    add x22, x22, #64
    ldr x21, [x21, #JN_NEXT]
    cbnz x21, 1b
    mov x0, #1
    mov w1, w19
    bl Lworld
    mov x21, x0
    MOV64 x26, 0x9e3779b97f4a7c15
    mov w22, #0                     ; query
    mov w27, #0                     ; ties
4:  mov w23, #0
5:  ; next pseudo random number: half the queries take bounds of entries
    MOV64 x9, 6364136223846793005
    mul x26, x26, x9
    add x26, x26, #11
    lsr x9, x26, #33
    tbz w22, #0, 6f
    udiv w10, w9, w20
    msub w10, w10, w20, w9
    ADR x11, table
    add x11, x11, x10, lsl #6
    add x11, x11, x23, lsl #2
    ldr w10, [x11]
    ldr w11, [x11, #28]
    tst w9, #0x10000
    csel w9, w10, w11, eq
    b 7f
6:  mov w10, #26000
    udiv w11, w9, w10
    msub w9, w11, w10, w9
    mov w10, #13000
    sub w9, w9, w10
7:  str w9, [sp, x23, lsl #2]
    add w23, w23, #1
    cmp w23, #6
    b.ne 5b
    ; scan
    ADR x9, table
    mov w10, w20
    mov x11, #-1                    ; best
    mov w12, #0                     ; its biome
    mov w28, #0                     ; another biome is as near
8:  mov x13, #0
    mov x14, #0
9:  cmp w14, #6
    mov w15, #0
    b.eq 91f
    ldr w15, [sp, x14, lsl #2]
91: add x16, x9, x14, lsl #2
    ldr w17, [x16]
    ldr w16, [x16, #28]
    sub w16, w15, w16
    add w16, w16, #1
    subs w17, w17, w15
    csel w17, w17, wzr, gt
    cmp w16, #0
    csel w17, w16, w17, gt
    umaddl x13, w17, w17, x13
    add w14, w14, #1
    cmp w14, #7
    b.ne 9b
    ldr w15, [x9, #56]
    cmp x13, x11
    b.hi 93f
    b.eq 92f
    mov x11, x13
    mov w12, w15
    mov w28, #0
    b 93f
92: cmp w15, w12
    csinc w28, w28, wzr, eq
93: add x9, x9, #64
    subs w10, w10, #1
    b.ne 8b
    str w12, [sp, #32]
    mov x0, x21
    mov x1, sp
    CKCALL _cl_search
    ldr w9, [sp, #32]
    cmp w0, w9
    cset x0, eq
    orr w0, w0, w28
    add w27, w27, w28
    CHECK "search = scan", x22
    add w22, w22, #1
    cmp w22, #1000
    b.ne 4b
    stp x20, x22, [sp]
    str x27, [sp, #16]
    CSTR x0, "search: %ld entries, %ld queries equal a full scan (%ld with ties between biomes)\n"
    bl _printf
    LEAVE

; w0 = dimension: time per chunk
Ttime:
    ENTER 32
    mov w19, w0
    mov x0, #1234
    mov w1, w19
    bl Lworld
    mov x20, x1
    bl _rt_time_ns
    mov x21, x0
    mov w22, #0
1:  mov x0, x20
    and w1, w22, #31
    lsr w2, w22, #5
    CKCALL _cl_chunk
    add w22, w22, #1
    cmp w22, #1024
    b.ne 1b
    bl _rt_time_ns
    sub x9, x0, x21
    lsr x9, x9, #10
    str x9, [sp, #8]
    str x19, [sp]
    mov w9, #100
    stp w9, w9, [x20, #WT_CX]
    bl _rt_time_ns
    mov x21, x0
    mov x0, x20
    CKCALL _cm_begin
    mov w22, #0
2:  mov x0, x20
    and w1, w22, #15
    add w1, w1, #1600
    ubfx w3, w22, #4, #4
    add w3, w3, #1600
    lsr w2, w22, #8
    CKCALL _cl_at
    add w22, w22, #1
    cmp w22, #0x4000
    b.ne 2b
    bl _rt_time_ns
    sub x9, x0, x21
    lsr x9, x9, #14
    str x9, [sp, #16]
    CSTR x0, "dimension %ld: %ld ns per chunk of biomes, %ld ns per block with zoom\n"
    bl _printf
    LEAVE

; names of the oracle's biomes -> w0 = 1 when the file is there
Lnames:
    ENTER
    CSTR x0, "wg_biome_names.bin"
    mov x1, #64
    bl Lfx2
    cbz x0, 9f
    mov x19, x0
    mov x20, x1
    ADR x21, names
1:  mov x0, x19
    bl _biome_find
    str w0, [x21], #4
    add x19, x19, #64
    subs x20, x20, #1
    b.ne 1b
    mov w0, #1
9:  LEAVE

Tclimate:
    ENTER 32
    bl Lnames
    cbz w0, 9f
    CSTR x0, "wg_climate.bin"
    mov x1, #80
    bl Lfx2
    cbz x0, 9f
    mov x19, x0
    mov x20, x1
    mov x21, #0
    mov x22, #0
1:  ldr x0, [x19]
    ldr w1, [x19, #8]
    bl Lworld
    ldr x9, [x19, #32]
    ldr x10, [x19, #40]
    stp w9, w10, [sp]
    ldr x9, [x19, #48]
    ldr x10, [x19, #56]
    stp w9, w10, [sp, #8]
    ldr x9, [x19, #72]              ; weirdness before depth
    ldr x10, [x19, #64]
    stp w9, w10, [sp, #16]
    mov x1, sp
    CKCALL _cl_search
    ldr w9, [x19, #12]
    ADR x10, names
    ldr w9, [x10, w9, uxtw #2]
    cmp w0, w9
    cset x0, eq
    add x22, x22, x0
    CHECK "climate search", x21
    add x19, x19, #80
    add x21, x21, #1
    cmp x21, x20
    b.ne 1b
    stp x22, x20, [sp]
    CSTR x0, "climate search: %ld of %ld points have the same biome\n"
    bl _printf
9:  LEAVE

Tbiomes:
    ENTER 32
    bl Lnames
    cbz w0, 9f
    CSTR x0, "wg_biomes.bin"
    mov x1, #3104
    bl Lfx2
    cbz x0, 9f
    mov x19, x0
    mov x20, x1
    mov x21, #0
    mov x22, #0
    mov x23, #0
1:  ldr x0, [x19]
    ldr w1, [x19, #8]
    bl Lworld
    mov x0, x1
    ldp w1, w2, [x19, #12]
    CKCALL _cl_chunk
    ldr w9, [x19, #24]
    lsl w9, w9, #2                  ; quarters
    add x10, x19, #32
    ADR x11, names
    mov w12, #0
    mov w13, w9
2:  ldrh w14, [x0], #2
    ldrh w15, [x10], #2
    ldr w15, [x11, w15, uxtw #2]
    cmp w14, w15
    cinc w12, w12, eq
    subs w13, w13, #1
    b.ne 2b
    add x22, x22, x12
    add x23, x23, x9
    cmp w12, w9
    cset x0, eq
    CHECK "biomes of a chunk", x21
    add x19, x19, #3104
    add x21, x21, #1
    cmp x21, x20
    b.ne 1b
    stp x22, x23, [sp]
    str x20, [sp, #16]
    CSTR x0, "biomes: %ld of %ld quarters match in %ld chunks\n"
    bl _printf
9:  LEAVE
