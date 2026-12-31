; save.s: round trips, region borders, rewriting with changing sizes, damaged files, chunks built by
; hand, threads and level.dat. Expected chunks are generated again from (x, z, version), never kept
; from what was loaded.
; Leaves build/t_save/dimensions/minecraft/overworld/region/r.0.0.mca and build/t_save/r.0.0.txt, which lists its chunks the way
; `oracle region build/t_save/dimensions/minecraft/overworld/region/r.0.0.mca` prints them. The two outputs must be equal.
;   tools/t.sh save world blocks nbt pack
.include "test.inc"
.include "testold.inc"
.include "parity.inc"
.set NW_BUF, 0
.set NW_LEN, 8
.set NUM_REWRITE, 40
.set THREADS, 4
.set NUM_BORDERS, 8

.zerofill __DATA,__bss,chunk_a,8,3
.zerofill __DATA,__bss,chunk_b,8,3
.zerofill __DATA,__bss,chunk_c,8,3
.zerofill __DATA,__bss,loaded,4,2       ; what the last load returned
.zerofill __DATA,__bss,versions,4096,3  ; version + 1 of each chunk in r.0.0
.zerofill __DATA,__bss,w,32,3
.zerofill __DATA,__bss,ld1,LD_SIZE,3
.zerofill __DATA,__bss,ld2,LD_SIZE,3
.zerofill __DATA,__bss,thread_bad,8,3
.zerofill __DATA,__bss,race_stop,4,2

.const
.p2align 1
id_counts: .short 1, 2, 16, 17, 50, 700
.p2align 2
borders:                                ; chunk x, z
    .long -1,-1, -32,-32, -33,5, 31,31, 32,0, 0,-1, -1,31, 1000000,-1000000
.text

; x = random 64 bits from the state in \s
.macro RAND s
    eor \s, \s, \s, lsl #13
    eor \s, \s, \s, lsr #7
    eor \s, \s, \s, lsl #17
.endm
.macro IS value
    mov w9, w0
    MOV32 w10, \value
    cmp w9, w10
    cset x0, eq
.endm

; fill(chunk, w1 version): content that depends only on position and version. version % 6 picks how
; many states each filled section has: 1, 2, 16, 17, 50 or 700, neighbours in the list of all states,
; so that they differ in single properties. The rest of the column is air.
fill:
    ENTER
    mov x19, x0
    ldp w9, w10, [x19, #CH_X]
    MOV64 x20, 0x9e3779b97f4a7c15
    eor x20, x20, x9
    eor x20, x20, x10, lsl #20
    add x11, x1, #1
    MOV64 x12, 0xbf58476d1ce4e5b9
    mul x11, x11, x12
    eor x20, x20, x11
    mov w9, #6
    udiv w10, w1, w9
    msub w10, w10, w9, w1
    ADR x9, id_counts
    ldrh w21, [x9, w10, uxtw #1]        ; states per section
    add x0, x19, #CH_BLOCKS
    MOV32 x1, WORLD_H*512
    bl _bzero
    RAND x20
    lsr x9, x20, #33
    mov x10, #NSECT
    udiv x11, x9, x10
    msub x22, x11, x10, x9
    add x22, x22, #1                    ; filled sections, 1 to 24
    add x23, x19, #CH_BLOCKS
    ADR x15, _st_count
    ldr w15, [x15]
1:  RAND x20
    lsr x24, x20, #40                   ; first id of this section
    mov x9, #0
2:  RAND x20
    lsr x10, x20, #32
    udiv x11, x10, x21
    msub x10, x11, x21, x10
    cmp x9, x21                         ; every id shows up at least once
    csel x10, x9, x10, lo
    add x10, x10, x24
    udiv x11, x10, x15
    msub x10, x11, x15, x10
    strh w10, [x23, x9, lsl #1]
    add x9, x9, #1
    cmp x9, #4096
    b.lo 2b
    add x23, x23, #8192
    subs x22, x22, #1
    b.ne 1b
    add x9, x19, #CH_BIOME
    mov w10, #256
    mov x13, #10
    ldp w11, w12, [x19, #CH_X]          ; the same in every version: a saved chunk keeps its biomes
    MOV64 x20, 0x9e3779b97f4a7c15
    eor x20, x20, x11
    eor x20, x20, x12, lsl #20
3:  RAND x20
    lsr x11, x20, #32
    udiv x12, x11, x13
    msub x11, x12, x13, x11
    add w11, w11, #10                   ; biomes of the pack; ours come back as those, see t_foreign.s
    strb w11, [x9], #1
    subs w10, w10, #1
    b.ne 3b
    LEAVE

; same(a, b) -> 1 if blocks, biomes, heights and top are equal
same:
    ENTER
    mov x19, x0
    mov x20, x1
    add x0, x19, #CH_MAXY
    add x1, x20, #CH_MAXY
    mov x2, #CH_BIOME+256-CH_MAXY       ; CH_MAXY, CH_HEIGHT, CH_BIOME
    bl _memcmp
    mov w21, w0
    add x0, x19, #CH_BLOCKS
    add x1, x20, #CH_BLOCKS
    MOV32 x2, WORLD_H*512
    bl _memcmp
    orr w0, w0, w21
    cmp w0, #0
    cset w0, eq
    LEAVE

; save_v(w0 cx, w1 cz, w2 version) -> what _save_chunk returned
save_v:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    ADR x22, chunk_a
    ldr x22, [x22]
    stp w19, w20, [x22, #CH_X]
    mov x0, x22
    mov w1, w21
    bl fill
    mov x0, x22
    CKCALL _save_chunk
    orr w9, w19, w20                    ; note it if it is in r.0.0
    cmp w9, #31
    b.hi 1f
    ADR x9, versions
    orr w10, w19, w20, lsl #5
    add w11, w21, #1
    str w11, [x9, w10, uxtw #2]
1:  LEAVE

; verify_v(w0 cx, w1 cz, w2 version) -> 1 if it loads and is that version
verify_v:
    ENTER
    mov w21, w2
    ADR x22, chunk_b
    ldr x22, [x22]
    ADR x23, chunk_c
    ldr x23, [x23]
    stp w0, w1, [x22, #CH_X]
    stp w0, w1, [x23, #CH_X]
    mov x0, x22                         ; stale contents must not survive
    mov x1, #0
    MOV32 x2, WORLD_H*256
    mov w3, #B_STONE
    bl _o_fill
    mov w9, #1
    str w9, [x22, #CH_MODIFIED]
    mov x0, x22
    CKCALL _save_load_chunk
    ADR x9, loaded
    str w0, [x9]
    cmp w0, #1
    mov w0, #0
    b.ne 9f
    ldr w9, [x22, #CH_MODIFIED]
    cbnz w9, 9f
    mov x0, x23
    mov w1, w21
    bl fill
    mov x0, x23
    bl _chunk_rescan
    mov x0, x22
    mov x1, x23
    bl same
9:  LEAVE

; check_region(path, u32 out[2]): checks the file's structure on its own: whole sectors, no entry
; outside the file or on top of another, lengths that fit, zlib, zero padding, a timestamp.
; -> 1 or 0; out = chunks, sectors they use
check_region:
    ENTER 32
    mov x26, x1
    add x1, sp, #0
    bl _rt_read_file
    mov w25, #0
    mov x19, x0
    cbz x0, 9f
    ldr x20, [sp]
    tst x20, #4095
    b.ne 8f
    lsr x20, x20, #12
    cmp x20, #2
    b.lo 8f
    mov x0, x20
    bl _rt_alloc
    mov x21, x0                         ; sector taken?
    mov w9, #0x0101
    strh w9, [x21]
    mov x22, #0
    mov w23, #0
    mov w24, #0
1:  ldr w9, [x19, x22, lsl #2]
    rev w9, w9
    cbz w9, 6f
    lsr w10, w9, #8
    and w11, w9, #255
    cbz w11, 7f
    add w12, w10, w11
    cmp x12, x20
    b.hi 7f
    add w23, w23, #1
    add w24, w24, w11
    add x13, x21, x10
2:  ldrb w14, [x13]                     ; also catches starts below 2
    cbnz w14, 7f
    mov w14, #1
    strb w14, [x13], #1
    subs w11, w11, #1
    b.ne 2b
    add x13, x19, x10, lsl #12
    add x15, x19, x12, lsl #12          ; end of its sectors
    ldr w14, [x13]
    rev w14, w14
    cbz w14, 7f
    ldrb w16, [x13, #4]
    cmp w16, #2
    b.ne 7f
    add x13, x13, #4
    add x13, x13, x14
    sub x16, x15, x13                   ; padding: 0 to 4095 zero bytes
    cmp x16, #4095
    b.hi 7f
3:  cmp x13, x15
    b.hs 4f
    ldrb w14, [x13], #1
    cbnz w14, 7f
    b 3b
4:  add x13, x19, #1, lsl #12
    ldr w14, [x13, x22, lsl #2]
    cbz w14, 7f
6:  add x22, x22, #1
    cmp x22, #1024
    b.lo 1b
    mov w25, #1
    stp w23, w24, [x26]
7:  mov x0, x21
    bl _free
8:  mov x0, x19
    bl _free
9:  mov w0, w25
    LEAVE

.macro REGION r, name
    CSTR \r, "build/t_save/dimensions/minecraft/overworld/region/\name"
.endm
.macro DAMAGE r
    CSTR \r, "build/t_save/damage/dimensions/minecraft/overworld/region/r.0.0.mca"
.endm

FN _main
    ENTER 32
    bl _o_init
    mov x19, #3
    ADR x20, chunk_a
1:  mov w0, #0
    mov w1, #0
    bl _chunk_new
    str x0, [x20], #8
    subs x19, x19, #1
    b.ne 1b
    CSTR x0, "build/t_save"
    CKCALL _save_init
    IS 0
    CHECK "init", #0
.macro REMOVE name
    REGION x0, "\name"
    bl _unlink
.endm
    REMOVE "r.0.0.mca"
    REMOVE "r.-1.-1.mca"
    REMOVE "r.-2.0.mca"
    REMOVE "r.1.0.mca"
    REMOVE "r.0.-1.mca"
    REMOVE "r.-1.0.mca"
    REMOVE "r.31250.-31250.mca"
    REMOVE "r.3.-4.mca"
    CSTR x0, "build/t_save/level.dat"
    bl _unlink

    ; Nothing saved yet: absent, and the chunk is left alone
    mov w0, #0
    mov w1, #0
    mov w2, #0
    bl verify_v
    ADR x9, loaded
    ldr w0, [x9]
    IS 0
    CHECK "absent file", #0
    ADR x9, chunk_b
    ldr x9, [x9]
    MOV32 w10, CH_BLOCKS+5000
    ldrh w0, [x9, x10]
    bl _o_id
    IS B_STONE
    CHECK "absent leaves the chunk alone", #0

    ; 1, 2, 16, 17 and 50 ids per section
    mov w19, #0
2:  mov w0, w19
    mov w1, #0
    mov w2, w19
    bl save_v
    IS 0
    CHECK "save", x19
    mov w0, w19
    mov w1, #0
    mov w2, w19
    bl verify_v
    uxtw x0, w0
    CHECK "round trip", x19
    add w19, w19, #1
    cmp w19, #10
    b.lo 2b
    mov w0, #20
    mov w1, #20
    mov w2, #0
    bl verify_v
    ADR x9, loaded
    ldr w0, [x9]
    IS 0
    CHECK "absent chunk in an existing file", #0

    ; Region borders and negative coordinates, all written before the first is read
    ADR x20, borders
    mov x19, #0
3:  add x9, x20, x19, lsl #3
    ldp w0, w1, [x9]
    add w2, w19, #20
    bl save_v
    IS 0
    CHECK "border save", x19
    add x19, x19, #1
    cmp x19, #NUM_BORDERS
    b.lo 3b
    mov x19, #0
4:  add x9, x20, x19, lsl #3
    ldp w0, w1, [x9]
    add w2, w19, #20
    bl verify_v
    uxtw x0, w0
    CHECK "border load", x19
    add x19, x19, #1
    cmp x19, #NUM_BORDERS
    b.lo 4b

    ; The Nether and the End begin at y 0: a column without a block has the biome of their lowest cells there. First an empty
    ; chunk, then one with a single block
    mov x24, #0
40: mov w0, #2
    bl _save_dim
    IS 0
    CHECK "to the End", x24
    CSTR x0, "minecraft:end_highlands"
    bl _biome_find
    add w23, w0, #10                    ; BC_PACK
    MOV32 x0, CH_SIZE
    mov x1, #1
    bl _calloc
    mov x22, x0
    add x9, x22, #CH_BIOME
    mov w10, #256
41: strb w23, [x9], #1
    subs w10, w10, #1
    b.ne 41b
    mov w9, #2                          ; the End's: save.s refuses any other there
    str w9, [x22, #CH_DIM]
    mov w9, #5
    add w10, w24, #7
    stp w9, w10, [x22, #CH_X]
    mov w0, #B_STONE
    bl _o_state
    MOV32 x9, (64*256+100)*2+CH_BLOCKS
    cbz x24, 42f
    strh w0, [x22, x9]
42: mov x0, x22
    bl _save_chunk
    IS 0
    CHECK "a void chunk is saved", x24
    add x0, x22, #CH_BIOME
    mov w1, #0
    mov x2, #256
    bl _memset
    mov x0, x22
    bl _save_load_chunk
    IS 1
    CHECK "and loaded", x24
    add x9, x22, #CH_BIOME
    mov w10, #256
    mov x0, #0
43: ldrb w11, [x9], #1
    cmp w11, w23
    cinc x0, x0, ne
    subs w10, w10, #1
    b.ne 43b
    IS 0
    CHECK "columns of the void keep their biome", x24
    ldr x0, [x22, #CH_BIOMES]
    bl _free
    mov x0, x22
    bl _free
    add x24, x24, #1
    cmp x24, #2
    b.lo 40b
    mov w0, #0
    bl _save_dim
    IS 0
    CHECK "back to the overworld", #0
.macro EXISTS name, chunks
    REGION x0, "\name"
    mov x1, sp
    bl check_region
    ldr w9, [sp]
    cmp w9, #\chunks
    ccmp w0, #1, #0, eq
    cset x0, eq
    CHECK "region \name", #0
.endm
    EXISTS "r.-1.-1.mca", 2
    EXISTS "r.-2.0.mca", 1
    EXISTS "r.0.0.mca", 11
    EXISTS "r.1.0.mca", 1
    EXISTS "r.0.-1.mca", 1
    EXISTS "r.-1.0.mca", 1
    EXISTS "r.31250.-31250.mca", 1

    ; 40 chunks written 600 times in random order, a new size each time
    MOV64 x21, 0x123456789abcdef
    MOV32 w22, 600
    bl _rt_time_ns
    mov x25, x0
5:  RAND x21
    lsr x9, x21, #32
    mov x10, #NUM_REWRITE
    udiv x11, x9, x10
    msub x9, x11, x10, x9
    cmp w22, #NUM_REWRITE               ; the last round writes each once
    sub w10, w22, #1
    csel w9, w10, w9, ls
    mov w10, #7
    mul w0, w9, w10
    and w0, w0, #31
    mov w10, #13
    lsr w11, w9, #5
    madd w1, w9, w10, w11
    and w1, w1, #31
    add w2, w22, #1000
    bl save_v
    IS 0
    CHECK "rewrite", x22
    and w9, w22, #7                     ; the structure must hold at any time
    cbnz w9, 6f
    REGION x0, "r.0.0.mca"
    mov x1, sp
    bl check_region
    uxtw x0, w0
    CHECK "structure while rewriting", x22
6:  subs w22, w22, #1
    b.ne 5b
    bl _rt_time_ns
    sub x25, x0, x25
    bl verify_all
    REGION x0, "r.0.0.mca"
    mov x1, sp
    bl check_region
    uxtw x0, w0
    CHECK "structure after rewriting", #0
    REGION x0, "r.0.0.mca"              ; freed sectors are used again: 600 chunks went in
    add x1, sp, #8
    bl _rt_read_file
    bl _free
    ldr x9, [sp, #8]
    lsr x9, x9, #12
    ldr w10, [sp, #4]
    lsl w10, w10, #1
    cmp w9, w10
    cset x0, lo
    CHECK "file size", x9

    ; One chunk, small and large in turn: the file must not grow without end
    mov w19, #0
7:  mov w0, #64
    mov w1, #0
    mov w2, w19
    bl save_v
    add w19, w19, #1
    cmp w19, #100
    b.lo 7b
    mov w0, #64
    mov w1, #0
    mov w2, #99
    bl verify_v
    uxtw x0, w0
    CHECK "one chunk rewritten", #0
    REGION x0, "r.2.0.mca"
    add x1, sp, #8
    bl _rt_read_file
    bl _free
    ldr x9, [sp, #8]
    cmp x9, #100*4096                   ; the largest takes 31
    cset x0, lo
    CHECK "one chunk file size", x9
    REMOVE "r.2.0.mca"

    ; Ids that do not exist are written as air
    ADR x9, chunk_a
    ldr x20, [x9]
    stp wzr, wzr, [x20, #CH_X]
    mov w9, #7
    str w9, [x20, #CH_X]
    mov w9, #-9
    str w9, [x20, #CH_Z]
    mov x0, x20
    mov w1, #0
    bl fill
    mov w9, #0xffff
    strh w9, [x20, #CH_BLOCKS]
    ADR x9, _st_count
    ldr w9, [x9]
    strh w9, [x20, #CH_BLOCKS+2]
    mov x0, x20
    CKCALL _save_chunk
    ADR x9, chunk_b
    ldr x19, [x9]
    ldr x9, [x20, #CH_X]
    str x9, [x19, #CH_X]
    mov x0, x19
    CKCALL _save_load_chunk
    ldr w9, [x19, #CH_BLOCKS]
    cmp w0, #1
    ccmp w9, #0, #0, eq
    cset x0, eq
    CHECK "bad ids become air", #0

    bl level
    bl threads
    bl damage
    bl by_hand
    ; The file for Horizon must still be as the rewriting left it
    CSTR x0, "build/t_save"
    bl _save_init
    bl verify_all
    bl listing
    CSTR x0, "save"
    bl _t_done
    LEAVE

; verify_all: every chunk noted in `versions`
verify_all:
    ENTER
    ADR x20, versions
    mov x19, #0
1:  ldr w2, [x20, x19, lsl #2]
    cbz w2, 2f
    sub w2, w2, #1
    and w0, w19, #31
    lsr w1, w19, #5
    bl verify_v
    uxtw x0, w0
    CHECK "chunk in r.0.0", x19
2:  add x19, x19, #1
    cmp x19, #1024
    b.lo 1b
    LEAVE

; listing: build/t_save/r.0.0.txt from the generated chunks
listing:
    ENTER 48
    CSTR x0, "build/t_save/r.0.0.txt"
    CSTR x1, "w"
    bl _fopen
    mov x19, x0
    ADR x20, versions
    mov x9, #0
    mov x10, #0
1:  ldr w11, [x20, x9, lsl #2]
    cmp w11, #0
    cinc x10, x10, ne
    add x9, x9, #1
    cmp x9, #1024
    b.lo 1b
    str x10, [sp]
    mov x0, x19
    CSTR x1, "chunks %ld\n"
    bl _fprintf
    mov x21, #0
2:  ldr w1, [x20, x21, lsl #2]
    cbz w1, 6f
    sub w1, w1, #1
    ADR x9, chunk_c
    ldr x22, [x9]
    and w9, w21, #31
    lsr w10, w21, #5
    stp w9, w10, [x22, #CH_X]
    stp x9, x10, [sp]
    mov x0, x22
    bl fill
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    mov x23, x0
    mov w0, #SEC_STRINGS
    mov x1, #0
    bl _pack_sec
    mov x24, x0
    MOV64 x9, 0xcbf29ce484222325
    MOV64 x10, 0x100000001b3
    mov x11, #0                         ; not air
    add x12, x22, #CH_BLOCKS
    MOV32 w13, WORLD_H*256
3:  ldrh w14, [x12], #2
    cmp w14, #0
    cinc x11, x11, ne
    STATEREC 15, 14, 16
    ldrh w15, [x15, #ST_BLOCK]
    add x15, x23, x15, lsl #6           ; BK_SIZE
    ldr w15, [x15, #BK_NAME]
    add x15, x24, x15
4:  ldrb w14, [x15], #1                 ; the name and its NUL
    eor x9, x9, x14
    mul x9, x9, x10
    cbnz w14, 4b
    subs w13, w13, #1
    b.ne 3b
    stp x11, x9, [sp, #16]
    mov x0, x19
    CSTR x1, "chunk %ld %ld solid %ld names %016lx\n"
    bl _fprintf
6:  add x21, x21, #1
    cmp x21, #1024
    b.lo 2b
    mov x0, x19
    bl _fclose
    LEAVE

; ---------------------------------------------------------------- level.dat
level:
    ENTER 16
    ADR x19, ld1
    ADR x20, ld2
    mov x0, x20
    mov w1, #0x77
    mov x2, #LD_SIZE
    bl _memset
    mov x0, x20
    CKCALL _save_load_level
    IS 0
    ldrb w9, [x20]
    cmp w9, #0x77
    csel x0, x0, xzr, eq
    CHECK "no level.dat", #0
    MOV64 x9, -123456789012345
    str x9, [x19, #LD_SEED]
    MOV64 x9, 0x7123456789
    str x9, [x19, #LD_TIME]
    add x21, x19, #LD_PLAYER
    mov x9, #0                          ; every player field a different value, all finite floats
    MOV32 w10, 0x3f800001
1:  add w11, w10, w9, lsl #8
    str w11, [x21, x9]
    add x9, x9, #4
    cmp x9, #PL_SIZE
    b.lo 1b
    mov x0, x19
    CKCALL _save_level
    IS 0
    CHECK "save level", #0
    mov x0, x20
    CKCALL _save_load_level
    IS 1
    CHECK "load level", #0
    ; Expected: the same, with the values that only matter within a tick reset. The gaps behind the
    ; hotbar and at the end are not saved.
.irp o, PL_HOTBAR+18, PL_BOBPREV+4, PL_BOBPREV+6
    strh wzr, [x21, #\o]
    strh wzr, [x20, #LD_PLAYER+\o]
.endr
    ldr q0, [x21, #PL_POS]
    str q0, [x21, #PL_PREV]
    ldr x9, [x21, #PL_POS+16]
    str x9, [x21, #PL_PREV+16]
    str wzr, [x21, #PL_INPUT]
    ldr w9, [x21, #PL_EYE]
    str w9, [x21, #PL_EYEPREV]
    ldr w9, [x21, #PL_BOB]
    str w9, [x21, #PL_BOBPREV]
    mov x9, #0
2:  ldr w10, [x19, x9]
    ldr w11, [x20, x9]
    str x9, [sp]
    cmp w10, w11
    cset x0, eq
    CHECK "level field at", x9
    ldr x9, [sp]
    add x9, x9, #4
    cmp x9, #LD_PLAYER+PL_SIZE
    b.lo 2b
    ; Cut short: refused, nothing changed
    CSTR x0, "build/t_save/level.dat"
    mov x1, #100
    bl _truncate
    str xzr, [x20, #LD_SEED]
    mov x0, x20
    CKCALL _save_load_level
    IS 0
    ldr x9, [x20, #LD_SEED]
    cmp x9, #0
    csel x0, x0, xzr, eq
    CHECK "cut level.dat", #0
    mov x0, x19                         ; and saved over
    CKCALL _save_level
    mov x0, x20
    CKCALL _save_load_level
    IS 1
    CHECK "level after damage", #0
    LEAVE

; ---------------------------------------------------------------- threads
; Four threads save and load their own chunks in one region at the same time
threads:
    ENTER 32
    mov x19, #0
1:  add x0, sp, x19, lsl #3
    mov x1, #0
    ADR x2, worker
    mov x3, x19
    bl _pthread_create
    add x19, x19, #1
    cmp x19, #THREADS
    b.lo 1b
    mov x19, #0
2:  ldr x0, [sp, x19, lsl #3]
    mov x1, #0
    bl _pthread_join
    add x19, x19, #1
    cmp x19, #THREADS
    b.lo 2b
    ADR x9, thread_bad
    ldr x9, [x9]
    cmp x9, #0
    cset x0, eq
    CHECK "threads", x9
    ; Blocks change while the chunk is being saved, as when the player builds during a save: every
    ; saved version must still load
    ADR x9, chunk_a
    ldr x20, [x9]
    mov w9, #96
    mov w10, #-100
    stp w9, w10, [x20, #CH_X]
    ADR x9, chunk_b
    ldr x21, [x9]
    stp w9, w10, [x21, #CH_X]
    mov w9, #96
    str w9, [x21, #CH_X]
    add x0, x20, #CH_BLOCKS
    MOV32 x1, WORLD_H*512
    bl _bzero
    mov x0, sp
    mov x1, #0
    ADR x2, racer
    mov x3, x20
    bl _pthread_create
    mov x19, #200
3:  mov x0, x20
    CKCALL _save_chunk
    mov x0, x21
    CKCALL _save_load_chunk
    IS 1
    CHECK "saved while edited", x19
    subs x19, x19, #1
    b.ne 3b
    ADR x9, race_stop
    mov w10, #1
    str w10, [x9]
    ldr x0, [sp]
    mov x1, #0
    bl _pthread_join
    LEAVE
; racer(chunk): writes new ids all over the lowest sections until told to stop
racer:
    ADR x1, race_stop
    add x2, x0, #CH_BLOCKS
    MOV64 x3, 0x9e3779b97f4a7c15
    ADR x4, _st_count
    ldr w4, [x4]
1:  RAND x3
    lsr x5, x3, #32
    udiv w6, w5, w4
    msub w5, w6, w4, w5
    and x6, x3, #0x7fff
    strh w5, [x2, x6, lsl #1]
    mov w7, #300                        ; leave it for a moment
2:  subs w7, w7, #1
    b.ne 2b
    strh wzr, [x2, x6, lsl #1]
    ldr w7, [x1]
    cbz w7, 1b
    mov x0, #0
    ret
worker:
    ENTER
    mov w19, w0
    add w0, w19, #96                    ; region 3, -4
    mov w1, #-128
    bl _chunk_new
    mov x20, x0
    add w0, w19, #96
    mov w1, #-128
    bl _chunk_new
    mov x21, x0
    mov w22, #0
1:  and w9, w22, #7                     ; 8 chunks each
    sub w9, w9, #128
    str w9, [x20, #CH_Z]
    str w9, [x21, #CH_Z]
    mov x0, x20
    mov w1, w22
    bl fill
    mov x0, x20
    bl _chunk_rescan
    mov x0, x20
    bl _save_chunk
    mov w23, w0
    mov x0, x21
    bl _save_load_chunk
    cmp w0, #1
    ccmp w23, #0, #0, eq
    b.ne 2f
    mov x0, x20
    mov x1, x21
    bl same
    cbnz w0, 3f
2:  ADR x9, thread_bad
    mov x10, #1
    ldadd x10, x10, [x9]
3:  add w22, w22, #1
    cmp w22, #60
    b.lo 1b
    mov x0, x20
    bl _chunk_free
    mov x0, x21
    bl _chunk_free
    mov x0, #0
    LEAVE

; ---------------------------------------------------------------- damage

; Six chunks (0..5, 0), versions 100..105, in a fresh file
fresh:
    ENTER
    DAMAGE x0
    bl _unlink
    mov w19, #0                     ; nothing there: loads lift the protection of the last case
2:  mov w0, w19
    mov w1, #0
    mov w2, #0
    bl verify_v
    add w19, w19, #1
    cmp w19, #6
    b.lo 2b
    mov w19, #0
1:  mov w0, w19
    mov w1, #0
    add w2, w19, #100
    bl save_v
    add w19, w19, #1
    cmp w19, #6
    b.lo 1b
    LEAVE

; patch(u64 offset, bytes, len): changes the damage file in place
patch:
    ENTER 16
    mov x20, x0
    mov x21, x1
    mov x22, x2
    DAMAGE x0
    mov w1, #2
    str xzr, [sp]
    bl _open
    mov w19, w0
    mov x1, x21
    mov x2, x22
    mov x3, x20
    bl _pwrite
    mov w0, w19
    bl _close
    LEAVE

; where(w0 slot) -> x0 file offset of its record, x1 its header entry
where:
    ENTER 16
    mov w19, w0
    DAMAGE x0
    mov x1, sp
    bl _rt_read_file
    ldr w20, [x0, w19, uxtw #2]
    rev w20, w20
    bl _free
    lsr w0, w20, #8
    lsl x0, x0, #12
    mov w1, w20
    LEAVE

; only_bad(w0 mask, w1 name index): chunks in the mask load as -1, the others are intact.
; bad_or_kept(.., w2 mask): the same, but those in the second mask load as -2 and refuse a save
only_bad:
    mov w2, #0
bad_or_kept:
    ENTER
    mov w20, w0
    mov w21, w1
    mov w22, w2
    mov w19, #0
1:  mov w0, w19
    mov w1, #0
    add w2, w19, #100
    bl verify_v
    lsr w9, w20, w19
    tbz w9, #0, 2f
    ADR x9, loaded
    ldr w9, [x9]
    lsr w10, w22, w19
    and w10, w10, #1
    add w9, w9, w10
    cmn w9, #1
    cset w23, eq
    cbz w10, 3f
    mov w0, w19
    mov w1, #0
    mov w2, #77
    bl save_v
    cmn w0, #1
    csel w23, w23, wzr, eq
3:  mov w0, w23
2:  uxtw x0, w0
    mov w9, #10
    madd w9, w21, w9, w19
    uxtw x9, w9
    CHECK "damage (case*10 + chunk)", x9
    add w19, w19, #1
    cmp w19, #6
    b.lo 1b
    LEAVE

.macro PATCH_WORD value                 ; big-endian word at x0
    MOV32 w9, \value
    rev w9, w9
    str w9, [sp]
    mov x1, sp
    mov x2, #4
    bl patch
.endm
.macro PATCH_BYTE value
    mov w9, #\value
    strb w9, [sp]
    mov x1, sp
    mov x2, #1
    bl patch
.endm

damage:
    ENTER 32
    CSTR x0, "build/t_save/damage"
    bl _save_init
    ; The notes about r.0.0 belong to the other folder
    mov x0, #4096
    bl _rt_alloc
    mov x28, x0
    ADR x1, versions
    mov x2, #4096
    bl _memcpy

    ; 1: garbage in the zlib stream. Saving neighbours and the chunk itself repairs only it.
    bl fresh
    mov w0, #2
    bl where
    add x0, x0, #40
    CSTR x1, "this is not deflate data at all, not at all"
    mov x2, #40
    bl patch
    mov w0, #4
    mov w1, #1
    bl only_bad
    mov w0, #9
    mov w1, #9
    mov w2, #109
    bl save_v
    mov w0, #4
    mov w1, #1
    bl only_bad
    mov w0, #2
    mov w1, #0
    mov w2, #102
    bl save_v
    mov w0, #0
    mov w1, #1
    bl only_bad

    ; 2: record lengths: huge, one more than its sectors hold, zero
    mov w0, #3
    bl where
    PATCH_WORD 0x7fffffff
    mov w0, #8
    mov w1, #2
    bl only_bad
    mov w0, #3
    bl where
    and w9, w1, #255
    lsl w9, w9, #12
    sub w9, w9, #3
    rev w9, w9
    str w9, [sp]
    mov x1, sp
    mov x2, #4
    bl patch
    mov w0, #8
    mov w1, #3
    bl only_bad
    mov w0, #3
    bl where
    PATCH_WORD 0
    mov w0, #8
    mov w1, #4
    bl only_bad

    ; 5: compression ids: LZ4, external, unknown
    bl fresh
    mov w0, #3
    bl where
    add x0, x0, #4
    PATCH_BYTE 4
    mov w0, #1
    bl where
    add x0, x0, #4
    PATCH_BYTE 130
    mov w0, #0
    bl where
    add x0, x0, #4
    PATCH_BYTE 0
    mov w0, #0b001011                   ; external without its .mcc file: damaged, as for Minecraft
    mov w1, #5
    mov w2, #0b001000
    bl bad_or_kept

    ; 6: header entries inside the header, without sectors, past the end
    bl fresh
    mov x0, #4*4
    PATCH_WORD 0x00000101
    mov x0, #4*3
    PATCH_WORD 0x00000200
    mov x0, #4*2
    PATCH_WORD 0xffffff01
    mov w0, #0b011100
    mov w1, #6
    bl only_bad
    mov w0, #9                          ; a save drops them, the good chunks stay
    mov w1, #9
    mov w2, #109
    bl save_v
    mov w19, #0
1:  mov w0, w19
    mov w1, #0
    add w2, w19, #100
    bl verify_v
    ADR x9, loaded
    ldr w9, [x9]
    sub w10, w19, #2
    cmp w10, #3                         ; 2, 3, 4 are absent now
    cset w11, hs
    cmp w9, w11
    ccmp w0, w11, #0, eq
    cset x0, eq
    CHECK "after dropping entries", x19
    add w19, w19, #1
    cmp w19, #6
    b.lo 1b
    DAMAGE x0
    mov x1, sp
    bl check_region
    uxtw x0, w0
    CHECK "structure after dropping entries", #0

    ; 7: chunk 5 points at chunk 0's sectors: refused by position. Saving 5 again must not free or
    ; overwrite them.
    bl fresh
    mov w0, #0
    bl where
    rev w1, w1
    str w1, [sp]
    mov x0, #4*5
    mov x1, sp
    mov x2, #4
    bl patch
    mov w0, #0b100000
    mov w1, #7
    bl only_bad
    mov w19, #3                         ; a few times, so freed sectors would be reused
2:  mov w0, #5
    mov w1, #0
    mov w2, #105
    bl save_v
    mov w0, #0
    mov w1, #7
    bl only_bad
    subs w19, w19, #1
    b.ne 2b

    ; 8: cut at every 1000 bytes. Each chunk is intact, damaged or, in an empty file, absent; and
    ; saving another one keeps the intact ones.
    bl fresh
    DAMAGE x0
    mov x1, sp
    bl _rt_read_file
    mov x20, x0
    ldr x21, [sp]
    mov x22, #0
3:  DAMAGE x0
    mov x1, x20
    mov x2, x22
    bl _rt_write_file
    mov w23, #0                         ; mask of intact chunks
    mov w19, #0
4:  mov w0, w19
    mov w1, #0
    add w2, w19, #100
    bl verify_v
    lsl w9, w0, w19
    orr w23, w23, w9
    ADR x9, loaded
    ldr w9, [x9]
    cmp x22, #0                         ; expected when not intact: 0 for an empty file, else -1
    csetm w10, ne
    cmp w9, w10
    cset w10, eq
    orr w0, w0, w10
    uxtw x0, w0
    CHECK "cut file", x22
    add w19, w19, #1
    cmp w19, #6
    b.lo 4b
    mov w0, #30
    mov w1, #30
    mov w2, #111
    bl save_v
    IS 0
    CHECK "save into a cut file", x22
    mov w0, #30
    mov w1, #30
    mov w2, #111
    bl verify_v
    uxtw x0, w0
    CHECK "load from a cut file", x22
    mov w19, #0
5:  lsr w9, w23, w19
    tbz w9, #0, 6f
    mov w0, w19
    mov w1, #0
    add w2, w19, #100
    bl verify_v
    uxtw x0, w0
    CHECK "intact chunk after a save into a cut file", x22
6:  add w19, w19, #1
    cmp w19, #6
    b.lo 5b
    add x22, x22, #1000
    cmp x22, x21
    b.ls 3b
    cmp w23, #0b011111                  ; the last cut only hits the last chunk, if any
    cset x0, hs
    CHECK "last cut keeps the first five", x23

    ; 9: 100 files with a random header in front of the real chunks: no crash, and what is saved
    ; afterwards loads
    MOV64 x24, 0xfeedfacecafebeef
    mov w22, #100
7:  mov x9, #0
8:  RAND x24
    str x24, [x20, x9]
    tst w22, #1                         ; half of them with small sector numbers that hit the file
    b.eq 9f
    MOV32 w10, 0xff7f0000
    and w10, w24, w10
    str w10, [x20, x9]
9:  add x9, x9, #8
    cmp x9, #8192
    b.lo 8b
    DAMAGE x0
    mov x1, x20
    mov x2, x21
    bl _rt_write_file
    mov w19, #0
10: mov w0, w19
    mov w1, #0
    mov w2, #0
    bl verify_v
    add w19, w19, #1
    cmp w19, #32
    b.lo 10b
    mov w0, #3
    mov w1, #17
    mov w2, w22
    bl save_v
    mov w0, #3
    mov w1, #17
    mov w2, w22
    bl verify_v
    uxtw x0, w0
    CHECK "save under a garbage header", x22
    subs w22, w22, #1
    b.ne 7b
    mov x0, x20
    bl _free

    ; 10: no permission: an error, not a crash, and not "absent"
    bl fresh
    DAMAGE x0
    mov w1, #0
    bl _chmod
    mov w0, #0
    mov w1, #0
    mov w2, #1
    bl save_v
    IS -1
    CHECK "save without permission", #0
    mov w0, #0
    mov w1, #0
    mov w2, #1
    bl verify_v
    ADR x9, loaded
    ldr w0, [x9]
    IS -2
    CHECK "load without permission", #0
    DAMAGE x0
    mov w1, #0644
    bl _chmod
    mov w0, #0                      ; readable again, but not read again: still protected
    mov w1, #0
    mov w2, #1
    bl save_v
    IS -1
    CHECK "protected until it is read", #0
    mov w0, #0
    mov w1, #0
    mov w2, #100
    bl verify_v
    uxtw x0, w0
    CHECK "the unreadable chunk is intact", #0
    mov w0, #0
    mov w1, #0
    mov w2, #101
    bl save_v
    IS 0
    CHECK "saved again after a good read", #0

    ADR x0, versions
    mov x1, x28
    mov x2, #4096
    bl _memcpy
    LEAVE

; ---------------------------------------------------------------- chunks built by hand

; A chunk at (0,0) with one section, stored uncompressed. Fields of a case:
.set C_WANT, 0          ; expected result
.set C_VERSION, 4
.set C_Y, 8
.set C_FORM, 12         ; palette entries: 0 {id}, 1 bare strings, 2 {Name}, 3 snowy=true, 4 axis=x, 5 axis=q,
                        ; 6 nonsense=1
.set C_COUNT, 16        ; palette length; the last entry has C_NAME, the others are air
.set C_WORDS, 20        ; longs in data, -1 for none
.set C_WORD0, 24        ; the first two longs, the others are 0
.set C_WORD1, 32
.set C_NAME, 40
.set C_STATUS, 48       ; or NULL
.set C_BLOCK, 56        ; expected id of the cells below, -1 for none
.set C_CELL1, 60        ; three cells that must have it; every other block must be air unless
.set C_CELL2, 64        ; C_COUNT is 1, where the whole section has it
.set C_CELL3, 68
.set C_TWICE, 72        ; write the section twice
.set C_STATE, 80        ; or NULL; the state the cells have, instead of C_BLOCK
.set C_SIZE, 88
.macro TEXT text
    .section __TEXT,__cstring,cstring_literals
Ltext\@: .asciz "\text"
    .section __DATA,__const
    .quad Ltext\@
.endm
.section __DATA,__const
.p2align 3
hand:
.macro HAND want, version, y, form, count, words, word0, word1, name, status, block, c1, c2, c3, twice, state
    .long \want, \version, \y, \form, \count, \words
    .quad \word0, \word1
    TEXT "\name"
    .ifb \status
    .quad 0
    .else
    TEXT "\status"
    .endif
    .long \block, \c1, \c2, \c3, \twice, 0
    .ifb \state
    .quad 0
    .else
    TEXT "\state"
    .endif
.endm
    ; 0-3: a single entry without data, by {id} and by bare name, and at the top and bottom section
    HAND 1, 5141, 0, 0, 1, -1, 0, 0, "minecraft:stone", "minecraft:full", B_STONE, 0, 1, 4095, 0
    HAND 1, 5141, 0, 1, 1, -1, 0, 0, "minecraft:stone", "", B_STONE, 0, 1, 4095, 0
    HAND 1, 5141, 19, 0, 1, -1, 0, 0, "minecraft:dirt", "full", B_DIRT, 0, 1, 4095, 0
    HAND 1, 5141, -4, 0, 1, -1, 0, 0, "minecraft:dirt", "full", B_DIRT, 0, 1, 4095, 0
    ; 4: outside the world: ignored
    HAND 1, 5141, -5, 0, 1, -1, 0, 0, "minecraft:dirt", "full", -1, 0, 0, 0, 0
    ; 5: 4 bits, 16 per word: cells 1 and 15 of word 0, cell 16 from word 1
    HAND 1, 5141, 2, 0, 2, 256, 0x1000000000000010, 1, "minecraft:sand", "minecraft:full", B_SAND, 1, 15, 16, 0
    ; 6: 17 entries take 5 bits, 12 per word and 4 left over: cells 1, 11 and 12
    HAND 1, 5141, 2, 0, 17, 342, 0x0800000000000200, 16, "minecraft:sand", "minecraft:full", B_SAND, 1, 11, 12, 0
    ; 7: snowy grass
    HAND 1, 5141, 0, 3, 1, -1, 0, 0, "minecraft:grass_block", "minecraft:full", B_SNOWY_GRASS, 0, 1, 4095, 0
    HAND 1, 5141, 0, 0, 1, -1, 0, 0, "minecraft:grass_block", "minecraft:full", B_GRASS_BLOCK, 0, 1, 4095, 0
    ; 9: unknown name: refused, counted
    HAND -2, 5141, 0, 0, 1, -1, 0, 0, "minecraft:no_such_block", "minecraft:full", -1, 0, 0, 0, 0
    ; 10: not finished by vanilla's generator: absent
    HAND 0, 5141, 0, 0, 1, -1, 0, 0, "minecraft:stone", "minecraft:noise", -1, 0, 0, 0, 0
    ; 11-19: refused, as Horizon does
    HAND -2, 5140, 0, 0, 1, -1, 0, 0, "minecraft:stone", "minecraft:full", -1, 0, 0, 0, 0
    HAND -1, 5141, 0, 2, 1, -1, 0, 0, "minecraft:stone", "minecraft:full", -1, 0, 0, 0, 0
    HAND -1, 5141, 0, 0, 0, -1, 0, 0, "minecraft:stone", "minecraft:full", -1, 0, 0, 0, 0
    HAND -1, 5141, 0, 0, 2, -1, 0, 0, "minecraft:stone", "minecraft:full", -1, 0, 0, 0, 0
    HAND -1, 5141, 0, 0, 2, 255, 0, 0, "minecraft:stone", "minecraft:full", -1, 0, 0, 0, 0
    HAND -1, 5141, 0, 0, 2, 257, 0, 0, "minecraft:stone", "minecraft:full", -1, 0, 0, 0, 0
    HAND -1, 5141, 0, 0, 17, 256, 0, 0, "minecraft:stone", "minecraft:full", -1, 0, 0, 0, 0
    HAND -1, 5141, 0, 0, 2, 256, 0x20, 0, "minecraft:stone", "minecraft:full", -1, 0, 0, 0, 0
    HAND -1, 5141, 0, 0, 1, -1, 0, 0, "minecraft:stone", "minecraft:full", -1, 0, 0, 0, 1
    ; 20-22: properties: a known value, an unknown one, and an unknown name, which is ignored
    HAND 1, 5141, 0, 4, 1, -1, 0, 0, "minecraft:oak_log", "minecraft:full", 0, 0, 1, 4095, 0, "minecraft:oak_log[axis=x]"
    HAND -2, 5141, 0, 5, 1, -1, 0, 0, "minecraft:oak_log", "minecraft:full", -1, 0, 0, 0, 0
    HAND 1, 5141, 0, 6, 1, -1, 0, 0, "minecraft:oak_log", "minecraft:full", B_OAK_LOG, 0, 1, 4095, 0
    ; 23: a block this game did not have: missing properties take the default's values
    HAND 1, 5141, 0, 0, 1, -1, 0, 0, "minecraft:oak_stairs", "minecraft:full", 0, 0, 1, 4095, 0, "minecraft:oak_stairs"
hand_end:
.text

.macro PUT_INT key, value
    ADR x0, w
    CSTR x1, "\key"
    mov w2, \value
    bl _nbtw_int
.endm
.macro BEGIN key
    ADR x0, w
    CSTR x1, "\key"
    bl _nbtw_begin
.endm
.macro BEGIN_ELEMENT
    ADR x0, w
    mov x1, #0
    bl _nbtw_begin
.endm
.macro END
    ADR x0, w
    bl _nbtw_end
.endm

; build(case): its NBT into w
build:
    ENTER 257*8+8
    mov x19, x0
    ADR x0, w
    bl _nbtw_init
    BEGIN ""
    ldr w20, [x19, #C_VERSION]
    PUT_INT "DataVersion", w20
    PUT_INT "xPos", wzr
    PUT_INT "zPos", wzr
    ldr x2, [x19, #C_STATUS]
    cbz x2, 1f
    ADR x0, w
    CSTR x1, "status"
    bl _nbtw_string
1:  ldr w20, [x19, #C_TWICE]
    ADR x0, w
    CSTR x1, "sections"
    mov w2, #10
    add w3, w20, #1
    bl _nbtw_list
2:  BEGIN_ELEMENT
    ADR x0, w
    CSTR x1, "Y"
    ldr w2, [x19, #C_Y]
    bl _nbtw_byte
    BEGIN "block_states"
    ldr w21, [x19, #C_COUNT]
    ldr w22, [x19, #C_FORM]
    ADR x0, w
    CSTR x1, "palette"
    cmp w22, #1
    mov w2, #10
    mov w3, #8
    csel w2, w3, w2, eq
    mov w3, w21
    bl _nbtw_list
3:  cbz w21, 6f
    subs w21, w21, #1
    CSTR x23, "minecraft:air"
    ldr x9, [x19, #C_NAME]
    csel x23, x9, x23, eq               ; the last one
    cmp w22, #1
    b.eq 5f
    BEGIN_ELEMENT
    CSTR x24, "id"
    CSTR x9, "Name"
    cmp w22, #2
    csel x24, x9, x24, eq
    ADR x0, w
    mov x1, x24
    mov x2, x23
    bl _nbtw_string
    cmp w22, #3
    b.lo 4f
    BEGIN "properties"
    ADR x0, w
    CSTR x1, "snowy"
    CSTR x2, "true"
    cmp w22, #3
    b.eq 41f
    CSTR x1, "axis"
    CSTR x2, "x"
    cmp w22, #5
    b.lo 41f
    CSTR x2, "q"
    b.eq 41f
    CSTR x1, "nonsense"
    CSTR x2, "1"
41: bl _nbtw_string
    END
4:  END
    b 3b
5:  ADR x0, w
    mov x1, #0
    mov x2, x23
    bl _nbtw_string
    b 3b
6:  ldr w21, [x19, #C_WORDS]
    tbnz w21, #31, 7f
    mov x0, sp
    mov x1, #257*8
    bl _bzero
    ldp x9, x10, [x19, #C_WORD0]
    stp x9, x10, [sp]
    ADR x0, w
    CSTR x1, "data"
    mov x2, sp
    mov w3, w21
    cmp w3, #257                        ; the longer arrays are zero past the buffer's end too
    b.hi 8f
    bl _nbtw_longs
    b 7f
8:  bl long_array
7:  END
    END
    subs w20, w20, #1
    b.pl 2b
    END
    LEAVE

; long_array(NW*, name, u64 first[2], w3 count): the rest is zero
long_array:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    lsl x0, x22, #3
    bl _rt_alloc
    mov x23, x0
    ldr q0, [x21]
    str q0, [x23]
    mov x0, x19
    mov x1, x20
    mov x2, x23
    mov w3, w22
    bl _nbtw_longs
    mov x0, x23
    bl _free
    LEAVE

; store(bytes, len, w2 compression): a region file whose only chunk, (0,0), is this
store:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    add x22, x20, #8192
    add x22, x22, #4096
    add x22, x22, #5
    and x22, x22, #~4095
    mov x0, x22
    bl _rt_alloc
    mov x23, x0
    sub x9, x22, #8192
    lsr x9, x9, #12
    orr w9, w9, #0x200
    rev w9, w9
    str w9, [x23]
    add x24, x23, #8192
    add w9, w20, #1
    rev w9, w9
    str w9, [x24]
    strb w21, [x24, #4]
    add x0, x24, #5
    mov x1, x19
    mov x2, x20
    bl _memcpy
    DAMAGE x0
    mov x1, x23
    mov x2, x22
    bl _rt_write_file
    mov x0, x23
    bl _free
    LEAVE

by_hand:
    ENTER 32
    ADR x9, chunk_b
    ldr x20, [x9]
    str xzr, [x20, #CH_X]
    ADR x19, hand
    mov w21, #0
1:  mov x0, x19
    bl build
    ADR x9, w
    ldp x0, x1, [x9]
    mov w2, #3
    bl store
    ADR x9, _save_unknown
    str xzr, [x9]
    mov x0, x20
    mov x1, #0
    MOV32 x2, WORLD_H*256
    mov w3, #B_BRICKS
    bl _o_fill
    mov x0, x20
    CKCALL _save_load_chunk
    ldr w9, [x19, #C_WANT]
    cmp w0, w9
    cset x0, eq
    CHECK "hand-built chunk", x21
    ldr w9, [x19, #C_WANT]
    cmp w9, #1
    b.eq 2f
    ; Not loaded: the blocks are still the bricks
    MOV32 x9, CH_BLOCKS+WORLD_H*256
    ldrh w9, [x20, x9]
    OLDST 10, B_BRICKS
    cmp w9, w10
    cset x0, eq
    CHECK "refused chunk untouched", x21
    b 45f
2:  ; Count the expected cells, then all blocks that are not air
    ldr w22, [x19, #C_BLOCK]
    mov w23, #0                         ; expected number of blocks
    tbnz w22, #31, 3f
    ADR x9, _old_state
    ldrh w22, [x9, w22, uxtw #1]
    ldr x0, [x19, #C_STATE]
    cbz x0, 21f
    bl _st_find
    mov w22, w0
21: ldr w9, [x19, #C_Y]
    add w9, w9, #4
    add x10, x20, #CH_BLOCKS
    add x10, x10, x9, lsl #13
    ldp w11, w12, [x19, #C_CELL1]
    ldr w13, [x19, #C_CELL3]
    ldrh w11, [x10, x11, lsl #1]
    ldrh w12, [x10, x12, lsl #1]
    ldrh w13, [x10, x13, lsl #1]
    cmp w11, w22
    ccmp w12, w22, #0, eq
    ccmp w13, w22, #0, eq
    cset x0, eq
    CHECK "cells", x21
    ldr w9, [x19, #C_COUNT]
    mov w23, #3
    mov w10, #4096
    cmp w9, #1
    csel w23, w10, w23, eq
3:  add x9, x20, #CH_BLOCKS
    MOV32 w10, WORLD_H*256
    mov w11, #0
4:  ldrh w12, [x9], #2
    cmp w12, #0
    cinc w11, w11, ne
    subs w10, w10, #1
    b.ne 4b
    cmp w11, w23
    cset x0, eq
    CHECK "number of blocks", x21
    ldrb w9, [x20, #CH_BIOME+255]       ; no biomes of ours: plains
    cmp w9, #BIOME_PLAINS
    cset x0, eq
    CHECK "default biome", x21
45: ADR x9, _save_unknown
    ldr x9, [x9]
    cmp w21, #9
    ccmp w21, #21, #4, ne
    cset w10, eq
    cmp x9, x10
    cset x0, eq
    CHECK "unknown names", x21
5:  ADR x0, w
    bl _nbtw_free
    add w21, w21, #1
    add x19, x19, #C_SIZE
    ADR x9, hand_end
    cmp x19, x9
    b.lo 1b

    ; The same chunk as gzip
    ADR x0, hand
    bl build
    ADR x9, w
    ldp x0, x1, [x9]
    mov x2, sp
    mov w3, #1
    mov x4, #0
    bl _nbt_deflate
    mov x22, x0
    ldr x1, [sp]
    mov w2, #1
    bl store
    mov x0, x22
    bl _free
    mov x0, x20
    CKCALL _save_load_chunk
    IS 1
    CHECK "gzip chunk", #0

    ; Random damage in the NBT itself, where no checksum catches it: never a crash, and a chunk
    ; that loads has only known blocks and biomes. Case 6 has all the parts.
    ADR x0, hand+6*C_SIZE
    bl build
    MOV64 x24, 0x1234567deadbeef
    mov w25, #3000
    mov w27, #0
6:  ADR x9, w
    ldp x26, x23, [x9]
    RAND x24
    lsr x9, x24, #32
    udiv x10, x9, x23
    msub x22, x10, x23, x9
    and w9, w25, #1                     ; every other time within the first 600 bytes
    cbz w9, 7f
    mov x10, #600
    udiv x11, x22, x10
    msub x22, x11, x10, x22
7:  ldrb w9, [x26, x22]
    str w9, [sp]
    strb w24, [x26, x22]
    mov x0, x26
    mov x1, x23
    mov w2, #3
    bl store
    ldr w9, [sp]
    strb w9, [x26, x22]
    mov x0, x20
    bl _save_load_chunk
    cmp w0, #1
    b.ne 10f
    add w27, w27, #1
    mov w11, #0
    add x9, x20, #CH_BLOCKS
    MOV32 w10, WORLD_H*256
    ADR x13, _st_count
    ldr w13, [x13]
8:  ldrh w12, [x9], #2
    cmp w12, w13
    cinc w11, w11, hs
    subs w10, w10, #1
    b.ne 8b
    cmp w11, #0
    cset x0, eq
    CHECK "blocks of a damaged chunk", x25
10: subs w25, w25, #1
    b.ne 6b
    cmp w27, #100
    cset x0, hi
    CHECK "damaged chunks that still load", x27
    ADR x0, w
    bl _nbtw_free
    LEAVE
