; locate.s: the nearest biome against the answers of a real Horizon server, structures against the recordings of
; t_structloc.s, the points of interest in a chunk built here. Questions and answers: test/cmd_server.py; made into
; build/t_locate/biomes.bin {i64 seed, i32 dimension, from[3], found, to[3], char name[64]}[]
; and poi.bin by test/loc_fix.py.
;   ASFLAGS=-Ibuild/gen TN=locate tools/t.sh <MODS without main>
.include "test.inc"
.include "parity.inc"
.include "worldgen.inc"
.include "structure.inc"
.set LB, 104
.set MAXB, 1024
.zerofill __DATA,__bss,buf,LB*MAXB,3
.zerofill __DATA,__bss,sbuf,88*256,3
.zerofill __DATA,__bss,want,32,3
.set SL_WANT, 0                 ; u64[4] biomes of the longest search
.set SL_ROW, 32                 ; its row
.set SL_US, 40                  ; and time
.set SL_SROW, 48                ; the same of the structures
.set SL_SUS, 56
.zerofill __DATA,__bss,slow,64,3
.text

; load(x0 path, x1 buffer, x2 bytes of a row, x3 rows at most) -> w0 rows, 0 without the file
load:
    ENTER
    mov x20, x1
    mov x21, x2
    mov x22, x3
    CSTR x1, "rb"
    bl _fopen
    cbz x0, 1f
    mov x19, x0
    mov x0, x20
    mov x1, x21
    mov x2, x22
    mov x3, x19
    bl _fread
    mov x20, x0
    mov x0, x19
    bl _fclose
    mov x0, x20
1:  LEAVE

; gen(x0 seed, w1 dimension): starts that generator when another one is running. x27, w28: the one that is
gen:
    stp x29, x30, [sp, #-16]!
    cmp x0, x27
    ccmp w1, w28, #0, eq
    b.eq 1f
    mov x27, x0
    mov w28, w1
    ADR x9, _lvl_main                       ; heights of the search: the server's console stood in the overworld, and
    mov w10, #-64                           ; cmd_locate takes those of the world it is in, whatever "execute in" says
    mov w11, #384
    stp w10, w11, [x9, #LVL_DMINY]
    mov w0, w28                             ; the dimension this thread works for: _gen_world and _gen_lend answer for that one
    bl _dim_as
    mov x0, x27
    mov w1, w28
    bl _gen_init_dim
    cmp w0, #1
    cset w0, eq
    CHECK "a generator", x28
1:  ldp x29, x30, [sp], #16
    ret

FN _main
    ENTER 80
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP all: no data pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    mov x27, #-1
    mov w28, #-1
    bl Lpoi
    bl Lpoitime
    ; ---- biomes
    CSTR x0, "build/t_locate/biomes.bin"
    ADR x1, buf
    mov x2, #LB
    mov x3, #MAXB
    bl load
    mov w26, w0
    ADR x19, buf
    cbnz w26, 2f
    CSTR x0, "SKIP biomes: no recorded answers, see test/loc_fix.py\n"
    bl _printf
    b Lstruct
2:  mov w25, #0
    str xzr, [sp, #64]                      ; the longest search
Lbio:
    ldr x0, [x19]
    ldr w1, [x19, #8]
    bl gen
    ADR x9, want
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    add x20, x19, #40                       ; name
    mov w23, #0
3:  mov w0, #SEC_BIOMES                     ; the ones it means
    mov x1, sp
    bl _pack_sec
    ldr x9, [sp]
    cmp x9, x23, lsl #6
    b.ls 5f
    add x0, x0, x23, lsl #6
    ldr w0, [x0]
    bl _pack_str
    mov x1, x20
    ldrb w9, [x20]
    cmp w9, #'#'
    b.eq 31f
    bl _strcmp
    cbnz w0, 4f
    b 32f
31: mov w0, #4                              ; TG_REG: biome
    add x1, x20, #1
    bl _tag_find
    mov w1, w23
    bl _tag_has
    cbz w0, 4f
32: lsr w9, w23, #6
    ADR x10, want
    ldr x11, [x10, x9, lsl #3]
    mov x12, #1
    lsl x12, x12, x23
    orr x11, x11, x12
    str x11, [x10, x9, lsl #3]
4:  add w23, w23, #1
    b 3b
5:  mov w0, #1                              ; the same search beside the game, at the same time
    ADR x1, want
    add x2, x19, #12
    CKCALL _loc_start
    str w0, [sp, #72]
    bl Lnow
    mov x24, x0
    ADR x0, want
    add x1, x19, #12
    add x2, sp, #16
    str xzr, [sp, #16]
    str wzr, [sp, #24]
    CKCALL _loc_biome
    mov w21, w0
    bl Lnow
    sub x24, x0, x24
    ldr x9, [sp, #64]
    cmp x24, x9
    b.ls 51f
    str x24, [sp, #64]
    ADR x9, slow                            ; the longest one, for Lends
    ADR x10, want
    ldp q0, q1, [x10]
    stp q0, q1, [x9]
    stp x19, x24, [x9, #SL_ROW]
51: ldr w9, [x19, #24]                      ; found?
    cbz w9, 6f
    ldp w10, w11, [sp, #16]
    ldr w12, [sp, #24]
    ldp w13, w14, [x19, #28]
    ldr w15, [x19, #36]
    cmp w10, w13
    ccmp w11, w14, #0, eq
    ccmp w12, w15, #0, eq
    cset w0, eq
    cmp w21, #0
    csel w0, w0, wzr, ge
    b 7f
6:  cmn w21, #1
    cset w0, eq
7:  mov w22, w0
    CHECK "the biome is where the server says", x25
    mov w0, #1
    ldr w1, [sp, #72]
    add x3, sp, #16
    sxtw x4, w21
    bl Lbeside
    CHECK "the same beside the game", x25
    cbnz w22, 8f
    ldp w10, w11, [sp, #16]
    ldr w12, [sp, #24]
    ldp w13, w14, [x19, #28]
    ldr w15, [x19, #36]
    sub sp, sp, #80
    stp x20, x21, [sp]
    stp x10, x11, [sp, #16]
    stp x12, x13, [sp, #32]
    stp x14, x15, [sp, #48]
    str x24, [sp, #64]
    CSTR x0, "%s: biome %d at %d %d %d, server %d %d %d, %ld us\n"
    bl _printf
    add sp, sp, #80
8:  add x19, x19, #LB
    add w25, w25, #1
    cmp w25, w26
    b.ne Lbio
    ldr x9, [sp, #64]
    stp x26, x9, [sp, #-16]!
    CSTR x0, "%d biome searches, the longest %ld us\n"
    bl _printf
    add sp, sp, #16
Lstruct:
    CSTR x0, "build/t_sg/located.bin"
    ADR x1, sbuf
    mov x2, #88
    mov x3, #256
    bl load
    mov w26, w0
    ADR x19, sbuf
    cbnz w26, 1f
    CSTR x0, "SKIP structures: no recorded answers, see test/sg_locate.py\n"
    bl _printf
    b Ldone
1:  mov w25, #0
2:  ldr x0, [x19]
    ldr w1, [x19, #8]
    bl gen
    mov w9, #64
    stp wzr, w9, [sp]
    str wzr, [sp, #8]
    add x0, x19, #24
    mov x1, sp
    add x2, sp, #16
    str x0, [sp, #32]
    mov w0, #0
    add x1, x19, #24
    mov x2, sp
    CKCALL _loc_start
    str w0, [sp, #72]
    bl Lnow
    mov x24, x0
    ldr x0, [sp, #32]
    mov x1, sp
    add x2, sp, #16
    CKCALL _loc_structure
    mov x21, x0
    bl Lnow
    sub x24, x0, x24
    ADR x9, slow
    ldr x10, [x9, #SL_SUS]
    cmp x24, x10
    b.ls 21f
    stp x19, x24, [x9, #SL_SROW]
21:
    mov w0, #0
    ldr w1, [sp, #72]
    add x3, sp, #16
    mov x4, x21
    bl Lbeside
    CHECK "the structure too beside the game", x25
    mov x0, x21
    cbz x0, 3f
    add x1, x19, #24
    bl _strcmp
    cbnz w0, 3f
    ldr w9, [sp, #16]
    ldr w10, [sp, #24]
    ldp w11, w12, [x19, #12]
    cmp w9, w11
    ccmp w10, w12, #0, eq
    cset w0, eq
    b 4f
3:  mov w0, #0
4:  CHECK "the structure is where the server says", x25
    add x19, x19, #88
    add w25, w25, #1
    cmp w25, w26
    b.ne 2b
    mov x0, #1234
    mov w1, #0
    bl gen
    bl Lnow
    mov x21, x0
    CSTR x0, "minecraft:ruined_portal_nether"
    mov x1, sp
    add x2, sp, #16
    CKCALL _loc_structure
    mov x20, x0
    bl Lnow
    sub x21, x0, x21
    MOV32 w9, 1000000                       ; it would be most of a minute
    cmp x21, x9
    ccmp x20, #0, #0, lo
    cset w0, eq
    CHECK "a structure of another dimension is not looked for", 0
    CSTR x0, "minecraft:nowhere"
    mov x1, sp
    add x2, sp, #16
    CKCALL _loc_structure
    cmp x0, #0
    cset w0, eq
    CHECK "no such structure", 0
    str x26, [sp, #-16]!
    CSTR x0, "%d structures looked for\n"
    bl _printf
    add sp, sp, #16
    ADR x9, sbuf
    ldr x0, [x9]
    mov w1, #0
    bl gen
    bl Lnear
    bl Lends
Ldone:
    bl _gen_free
    ADR x0, want
    mov x1, sp
    add x2, sp, #16
    CKCALL _loc_biome
    cmn w0, #2
    cset w0, eq
    CHECK "without a generator it says so", 0
    CSTR x0, "locate"
    bl _t_done
    LEAVE

; Lbeside(w0 0 structure 1 biome, w1 what _loc_start said, x3 what was found, x4 the answer to it) -> w0 1: on a thread of
; its own the same comes out. A search that does not begin is one without an answer
Lbeside:
    ENTER 16
    mov x20, x3
    mov x21, x4
    mov w22, w0
    cbz w1, 3f
1:  CKCALL _loc_poll
    cbnz w0, 2f
    mov w0, #200
    bl _usleep
    b 1b
2:  mov x0, sp
    CKCALL _loc_take
    cbz w22, 21f
    sxtw x0, w0
21: cmp x0, x21
    b.ne 9f
    CKCALL _loc_poll                        ; taken: there is none any more
    cbnz w0, 9f
    cbz w22, 22f
    tbnz x21, #63, 8f                       ; none found: no place
22: cbz x21, 8f
    ldr x9, [sp]
    ldr x10, [x20]
    ldr w11, [sp, #8]
    ldr w12, [x20, #8]
    cmp x9, x10
    ccmp x11, x12, #0, eq
    cset w0, eq
    LEAVE
3:  cbnz w22, 4f
    cbz x21, 8f
4:  tbnz x21, #63, 8f
9:  mov w0, #0
    LEAVE
8:  mov w0, #1
    LEAVE

; Lends: a search that takes long, ended by the end of its generator, by another one and by hand
.set ROUNDS, 12
Lends:
    ENTER 48
    stp xzr, xzr, [sp, #32]                 ; the longest end, how many structures and how many biomes had an answer by then
    mov w25, #0
1:  mov w0, w25
    bl Lslow
    CHECK "a long search begins", x25
    ADR x9, slow                            ; ended at another point of it each time, up to three quarters
    ldr x10, [x9, #SL_US]
    ldr x9, [x9, #SL_SUS]
    tst w25, #2
    csel x9, x9, x10, eq
    mul x9, x9, x25
    lsr x0, x9, #4
    bl _usleep
    CKCALL _loc_poll
    ubfx w10, w25, #1, #1
    add x11, sp, #40
    ldr w9, [x11, w10, uxtw #2]
    add w9, w9, w0
    str w9, [x11, w10, uxtw #2]
    bl Lnow
    mov x24, x0
    tbnz w25, #0, 2f
    bl _gen_free                            ; as a change of dimension does
    mov x27, #-1
    b 3f
2:  CKCALL _loc_stop
3:  bl Lnow
    sub x24, x0, x24
    ldr x9, [sp, #32]
    cmp x24, x9
    csel x9, x24, x9, hi
    str x9, [sp, #32]
    CKCALL _loc_poll
    cmp w0, #0
    cset w0, eq
    CHECK "an ended search has no answer", x25
    add w25, w25, #1
    cmp w25, #ROUNDS
    b.ne 1b
    ldp w9, w10, [sp, #40]                  ; at most one of six, or the test shows nothing
    cmp w9, #1
    ccmp w10, #1, #2, ls
    cset w0, ls
    CHECK "searches of both kinds were still under way", 0
    ldr x9, [sp, #32]
    MOV32 w11, 100000
    cmp x9, x11
    cset w0, lo
    CHECK "it ends within a tenth of a second", 0
    ldr x9, [sp, #32]
    ldp w10, w11, [sp, #40]
    ADR x12, slow
    ldr x13, [x12, #SL_US]
    ldr x12, [x12, #SL_SUS]
    sub sp, sp, #48
    stp x12, x13, [sp]
    stp x9, x10, [sp, #16]
    str x11, [sp, #32]
    CSTR x0, "ended: a structure of %ld us, a biome of %ld us; the longest wait %ld us; too late %d and %d of 6\n"
    bl _printf
    add sp, sp, #48
    ; the next generator still answers right, and another search takes the place of one under way
    ADR x19, sbuf
    ldr x0, [x19]
    ldr w1, [x19, #8]
    bl gen
    mov w0, #0
    bl Lslow
    ldr x0, [x19]                           ; the row's own generator again, which ends that one
    ldr w1, [x19, #8]
    bl gen
    ldr x0, [x19]
    mov w0, #1
    ADR x1, slow
    ADR x2, slow
    ldr x2, [x2, #32]
    add x2, x2, #12
    CKCALL _loc_start                       ; and one that the next takes the place of
    mov w9, #64
    stp wzr, w9, [sp]
    str wzr, [sp, #8]
    mov w0, #0
    add x1, x19, #24
    mov x2, sp
    CKCALL _loc_start
    CHECK "the second search begins", 0
5:  CKCALL _loc_poll
    cbnz w0, 6f
    mov w0, #200
    bl _usleep
    b 5b
6:  add x0, sp, #16
    CKCALL _loc_take
    cbz x0, 7f
    add x1, x19, #24
    bl _strcmp
    cbnz w0, 7f
    ldr w9, [sp, #16]
    ldr w10, [sp, #24]
    ldp w11, w12, [x19, #12]
    cmp w9, w11
    ccmp w10, w12, #0, eq
    cset w0, eq
    b 8f
7:  mov w0, #0
8:  CHECK "and has its own answer", 0
    LEAVE
; Lnear(): how long a dolphin's search takes, which runs in the game's own tick: from NEARS places of the overworld that is
; running, twice each. Only printed; the answers are those of the search checked above, with a smaller radius
.set NEARS, 8
Lnear:
    ENTER 48
    mov w19, #0
    stp xzr, xzr, [sp, #32]                 ; the longest, all together
    mov w23, #0                             ; how many were found
1:  lsr w9, w19, #1
    mov w10, #1700                          ; places apart from each other, on both sides of 0
    mul w10, w9, w10
    sub w10, w10, #1, lsl #12
    mov w11, #62
    mov w12, #1300
    mul w12, w9, w12
    stp w10, w11, [sp]
    str w12, [sp, #8]
    bl Lnow
    mov x24, x0
    CSTR x0, "#minecraft:dolphin_located"
    mov x1, sp
    add x2, sp, #16
    mov w3, #50
    CKCALL _loc_near
    cmp x0, #0
    cinc w23, w23, ne
    bl Lnow
    sub x24, x0, x24
    ldp x9, x10, [sp, #32]
    cmp x24, x9
    csel x9, x24, x9, hi
    add x10, x10, x24
    stp x9, x10, [sp, #32]
    add w19, w19, #1
    cmp w19, #NEARS*2
    b.ne 1b
    ldp x9, x10, [sp, #32]
    lsr x10, x10, #4                        ; of NEARS*2 searches
    sub sp, sp, #32
    stp x23, x9, [sp]
    str x10, [sp, #16]
    CSTR x0, "a dolphin's search: %d of 16 found something, the longest %ld us, on average %ld us\n"
    bl _printf
    add sp, sp, #32
    LEAVE

; Lnow() -> x0 microseconds. Not clock(): that counts what both threads work
Lnow:
    stp x29, x30, [sp, #-16]!
    mov w0, #4                              ; CLOCK_MONOTONIC_RAW
    bl _clock_gettime_nsec_np
    mov x9, #1000
    udiv x0, x0, x9
    ldp x29, x30, [sp], #16
    ret

; Lslow(w0 round) -> w0 1 it has begun: by twos the longest of the structures, and the longest of the biomes
Lslow:
    mov x27, #-1                            ; `gen` starts one here and keeps it in registers that LEAVE gives back: forget it
    ENTER 16
    mov w20, w0
    tbnz w20, #1, 1f
    ADR x21, slow
    ldr x19, [x21, #SL_SROW]
    ldr x0, [x19]
    ldr w1, [x19, #8]
    bl gen
    mov w9, #64
    stp wzr, w9, [sp]
    str wzr, [sp, #8]
    mov w0, #0
    add x1, x19, #24
    mov x2, sp
    CKCALL _loc_start
    LEAVE
1:  ADR x21, slow
    ldr x19, [x21, #32]
    ldr x0, [x19]
    ldr w1, [x19, #8]
    bl gen
    mov w0, #1
    mov x1, x21
    add x2, x19, #12
    CKCALL _loc_start
    LEAVE

; ---- how long the game waits for one in 33 x 33 chunks, all that lie within its 256 blocks, stone up to 64 and no such place:
; nothing ends that search early
.set PT_R, 16
.set PT_TOP, 64
Lpoitime:
    ENTER 48
    CSTR x0, "minecraft:stone"
    bl _st_find
    mov w24, w0
    mov w20, #-PT_R
1:  mov w21, #-PT_R
2:  mov w0, w20
    mov w1, w21
    bl _world_get_chunk
    mov x22, x0
    cbnz x0, 3f
    mov w0, w20
    mov w1, w21
    bl _chunk_new
    mov x22, x0
    mov w9, #CS_GENERATED
    str w9, [x0, #CH_STATE]
    bl _world_insert
3:  add x9, x22, #CH_BLOCKS
    dup v0.8h, w24
    mov w10, #(PT_TOP - MIN_Y) * 32
4:  str q0, [x9], #16
    subs w10, w10, #1
    b.ne 4b
    mov w9, #PT_TOP - 1
    str w9, [x22, #CH_MAXY]
    add w21, w21, #1
    cmp w21, #PT_R
    b.le 2b
    add w20, w20, #1
    cmp w20, #PT_R
    b.le 1b
    stp xzr, xzr, [sp, #16]
    mov w25, #0
5:  mov w0, #8                              ; CLOCK_UPTIME_RAW
    bl _clock_gettime_nsec_np
    mov x23, x0
    CSTR x0, "minecraft:meeting"
    mov w1, #-1
    add x2, sp, #16
    mov x3, sp
    CKCALL _loc_poi
    cmp x0, #0
    cset w0, eq
    CHECK "no point of interest in stone", x25
    mov w0, #8
    bl _clock_gettime_nsec_np
    sub x26, x0, x23
    mov x9, #1000
    udiv x26, x26, x9
    str x26, [sp, #-16]!
    CSTR x0, "a point of interest in 33 x 33 chunks of stone: %ld us\n"
    bl _printf
    add sp, sp, #16
    add w25, w25, #1
    cmp w25, #3
    b.ne 5b
    LEAVE

; ---- points of interest: the blocks the server was given, then what it was asked
.set PB, 160                    ; {u32 1 a block 0 a question, i32 from[3], u32 found, i32 to[3], char text[64], char type[64]}
.zerofill __DATA,__bss,pbuf,PB*256,3
Lpoi:
    ENTER 48
    CSTR x0, "build/t_locate/poi.bin"
    ADR x1, pbuf
    mov x2, #PB
    mov x3, #256
    bl load
    mov w26, w0
    ADR x19, pbuf
    cbnz w26, 1f
    CSTR x0, "SKIP points of interest: no recorded answers, see test/loc_fix.py\n"
    bl _printf
    LEAVE
1:  mov w20, #-2                            ; air around 0, 0
2:  mov w21, #-2
3:  mov w0, w20
    mov w1, w21
    bl _world_get_chunk
    cbnz x0, 31f
    mov w0, w20
    mov w1, w21
    bl _chunk_new
    mov w9, #CS_GENERATED
    str w9, [x0, #CH_STATE]
    bl _world_insert
31: add w21, w21, #1
    cmp w21, #3
    b.ne 3b
    add w20, w20, #1
    cmp w20, #3
    b.ne 2b
    mov w25, #0
4:  add x20, x19, #32                       ; text
    ldr w9, [x19]
    cbz w9, 5f
    mov x0, x20
    bl _st_find
    mov w3, w0
    tbnz w3, #31, 45f
    ldp w0, w1, [x19, #4]
    ldr w2, [x19, #12]
    bl _world_set_block
    b 8f
45: mov w0, #0
    CHECK "a block it knows", x25
    b 8f
5:  mov w1, #-1
    ldrb w9, [x20]
    cmp w9, #'#'
    b.ne 6f
    sub sp, sp, #144
    add x9, x20, #1
    str x9, [sp]
    add x0, sp, #16
    mov x1, #128
    CSTR x2, "minecraft:point_of_interest_type#%s"
    bl _snprintf
    mov w0, #7
    add x1, sp, #16
    bl _tag_find
    add sp, sp, #144
    mov w1, w0
6:  mov x0, x20
    add x2, x19, #4
    mov x3, sp
    CKCALL _loc_poi
    ldr w9, [x19, #16]
    cbz w9, 7f
    cbz x0, 65f
    add x1, x19, #96
    bl _strcmp
    cbnz w0, 65f
    ldp w9, w10, [sp]
    ldr w11, [sp, #8]
    ldp w12, w13, [x19, #20]
    ldr w14, [x19, #28]
    cmp w9, w12
    ccmp w11, w14, #0, eq                   ; the server does not say how high
    cset w0, eq
    b 75f
65: mov w0, #0
    b 75f
7:  cmp x0, #0
    cset w0, eq
75: CHECK "the point of interest is the server's", x25
8:  add x19, x19, #PB
    add w25, w25, #1
    cmp w25, w26
    b.ne 4b
    LEAVE
