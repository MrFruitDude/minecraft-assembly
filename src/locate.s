; Where the next structure, biome or point of interest is: what /locate asks for. gamecmd.s calls it. Main thread only.
;
; Structures and biomes come from the generator, also where no chunk is loaded: a worker is taken out of worldgen.s's pool
; for it, as its biome map does. Points of interest come from the loaded chunks.
;   _loc_structure(cstr name or "#tag", const i32 from[3], i32 out[3]) -> x0 cstr the name of the one found, NULL when there is none
;   _loc_biome(const u64 want[4], const i32 from[3], i32 out[3]) -> w0 biome id, -1 none, -2 this world has no such generator
;   _loc_start, _loc_poll, _loc_take, _loc_stop: the first two of them on a thread of their own, for a /locate that was typed
;   _side_start, _side_done, _side_join: any function on a thread of its own, for a caller that waits or asks again later
;   _loc_poi(cstr name, w1 TG index or -1, const i32 from[3], i32 out[3]) -> x0 cstr the name of the type, NULL when there is none
; Rules, below reference/horizon/crates: horizon-client/src/game/administration/commands/mod.rs, cmd_locate and cmd_locate_poi;
; horizon-world/src/worldgen/generator.rs, find_closest_biome, and generator/queries.rs; horizon-world/src/poi.rs.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "worldgen.inc"
.include "structure.inc"

.set RADIUS_STRUCT, 100         ; chunks or cells, as _sg_locate counts them
.set RADIUS_BIOME, 6400         ; blocks to each side
.set STEP_XZ, 32
.set STEP_Y, 64
.set MAXY, 40                   ; heights tried in a column
.set RANGE_POI, 256             ; blocks
.set MAXSD, 256

; ---------------------------------------------------------------- a search
; What one search needs is put together on the main thread (`prep_*`), so that `run` reads nothing of the world and can be on a
; thread of its own. The functions that answer at once have their LJ on the stack, the search of a typed /locate has `job`.
.set LJ_KIND, 0                 ; u32 0 structure, 1 biome
.set LJ_FROM, 4                 ; i32[3]
.set LJ_R, 16                   ; radius for structures
.set LJ_OUT, 20                 ; i32[4]: structure, x, y, z
.set LJ_RES, 36                 ; i32: 1 found (a biome: its id), 0 none (a biome: -1)
.set LJ_STOP, 40                ; u32 not 0: end the search
.set LJ_HERE, 44                ; u32 1 the game waits for it: the window may go on drawing. Never on a thread of its own
.set LJ_NY, 48                  ; u32 heights
.set LJ_DIM, 52                 ; the dimension it is about
.set LJ_WANT, 64                ; u8[MAXSD] structures, or u64[4] biomes
.set LJ_YS, LJ_WANT + MAXSD     ; i32[MAXY] heights, for biomes
.set LJ_SIZE, (LJ_YS + MAXY*4 + 15) & ~15

; run(LJ*): the search itself, on any thread that holds no worker
run:
    ENTER
    mov x19, x0
    ldr w9, [x19, #LJ_KIND]
    cmp w9, #0
    csetm w9, ne
    str w9, [x19, #LJ_RES]
    bl _gen_lend
    cbz x0, 9f
    mov x20, x0
    mov x22, x1
    ldr w9, [x19, #LJ_KIND]
    cbnz w9, Lbiomes
    add x1, x19, #LJ_STOP
    bl _sg_locate_stop
    mov x0, x20
    add x1, x19, #LJ_WANT
    ldr w2, [x19, #LJ_FROM]
    ldr w3, [x19, #LJ_FROM+8]
    ldr w4, [x19, #LJ_R]
    mov x5, #0
    mov x6, #0
    add x7, x19, #LJ_OUT
    ldr w9, [x19, #LJ_HERE]
    cbnz w9, 6f
    bl _sg_locate
    b 7f
6:  bl _mw_search                           ; _sg_locate; the window may go on drawing meanwhile: mapfind.s
7:
    cmp w0, #1                              ; 0 none, -1 stopped
    cset w9, eq
    str w9, [x19, #LJ_RES]
8:  mov x0, x22
    bl _gen_return
9:  LEAVE
Lbiomes:
    mov x0, x20
    bl _sg_worker
    mov x23, x0
    ldr w21, [x19, #LJ_NY]
    ; BlockPos.spiralAround(ZERO, radius, EAST, SOUTH): legs of 1, 1, 2, 2, 3 ... columns, east, south, west, north
    mov w24, #0                             ; column, in steps
    mov w25, #0
    mov w26, #-1                            ; leg
    mov w27, #0                             ; columns left in it
1:  add x9, x19, #LJ_STOP
    ldar w9, [x9]
    cbnz w9, 8b
    mov w28, #0
2:  cmp w28, w21
    b.hs 4f
    add x9, x19, #LJ_YS
    ldr w2, [x9, w28, uxtw #2]
    ldr w1, [x19, #LJ_FROM]
    ldr w3, [x19, #LJ_FROM+8]
    add w1, w1, w24, lsl #5
    add w3, w3, w25, lsl #5
    asr w1, w1, #2
    asr w2, w2, #2
    asr w3, w3, #2
    mov x0, x23
    bl _sg_biome
    ubfx w9, w0, #6, #2
    add x10, x19, #LJ_WANT
    ldr x9, [x10, x9, lsl #3]
    lsr x9, x9, x0
    tbnz x9, #0, 6f
    add w28, w28, #1
    b 2b
4:  cbnz w27, 5f                            ; the next leg
    mov w9, #4*(RADIUS_BIOME/STEP_XZ)
    cmp w26, w9
    b.ge 8b
    add w26, w26, #1
    lsr w27, w26, #1
    add w27, w27, #1
5:  sub w27, w27, #1
    and w9, w26, #3
    ADR x10, Ldirs
    add x10, x10, x9, lsl #1
    ldrsb w11, [x10]
    ldrsb w12, [x10, #1]
    add w24, w24, w11
    add w25, w25, w12
    b 1b
6:  str w0, [x19, #LJ_RES]
    ldr w9, [x19, #LJ_FROM]
    ldr w10, [x19, #LJ_FROM+8]
    add w9, w9, w24, lsl #5
    add w10, w10, w25, lsl #5
    add x11, x19, #LJ_YS
    ldr w11, [x11, w28, uxtw #2]
    stp w9, w11, [x19, #LJ_OUT+4]
    str w10, [x19, #LJ_OUT+12]
    b 8b

; answer(LJ*, x1 i32 out[3]) -> as _loc_structure or _loc_biome. Main thread
answer:
    ENTER
    mov x19, x0
    ldr w9, [x19, #LJ_KIND]
    ldr w0, [x19, #LJ_RES]
    cbz w9, 1f
    tbnz w0, #31, 9f
    b 2f
1:  cbz w0, 9f
2:  ldp w10, w11, [x19, #LJ_OUT+4]
    ldr w12, [x19, #LJ_OUT+12]
    stp w10, w11, [x1]
    str w12, [x1, #8]
    cbnz w9, 9f
    ldr w0, [x19, #LJ_DIM]                  ; the player may be in another one by now
    bl _dim_as
    mov w20, w0
    bl _gen_world
    cbz x0, 3f
    ldr w1, [x19, #LJ_OUT]
    bl _sg_name
3:  mov x21, x0
    mov w0, w20
    bl _dim_as
    mov x0, x21
9:  LEAVE

; ---------------------------------------------------------------- structures

; prep_structure(LJ*, x1 cstr, x2 from, w3 radius) -> w0 1, 0 when there is nothing to look for. Main thread
prep_structure:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w24, w3
    mov x1, #LJ_SIZE
    bl _bzero
    str w24, [x19, #LJ_R]
    bl _dim_here
    str w0, [x19, #LJ_DIM]
    ldr x9, [x21]
    ldr w10, [x21, #8]
    stp w9, wzr, [x19, #LJ_FROM]
    lsr x9, x9, #32
    stp w9, w10, [x19, #LJ_FROM+4]
    bl _gen_world
    cbz x0, 9f
    ldr x9, [x0, #WG_STRUCT]
    cbz x9, 8f
    ldr w9, [x9, #SG_NSD]
    cmp w9, #MAXSD
    b.hi 8f
    mov x1, x20
    add x2, x19, #LJ_WANT
    bl _sg_want
    cbz w0, 9f
    ; Those that no biome of this dimension has cannot be found: looking at all their places would take up to a minute
    bl _gen_world
    ldr x9, [x0, #WG_STRUCT]
    ldr x10, [x9, #SG_SD]
    ldr w11, [x9, #SG_NSD]
    ldur q0, [x9, #SG_BIO]
    ldur q1, [x9, #SG_BIO+16]
    add x12, x19, #LJ_WANT
    mov w0, #0
1:  ldrb w13, [x12]
    cbz w13, 3f
    ldp q2, q3, [x10, #SD_BIOMES]
    and v2.16b, v2.16b, v0.16b
    and v3.16b, v3.16b, v1.16b
    orr v2.16b, v2.16b, v3.16b
    umaxv b2, v2.16b
    fmov w14, s2
    cbz w14, 2f
    mov w0, #1
    b 3f
2:  strb wzr, [x12]
3:  add x10, x10, #SD_BYTES
    add x12, x12, #1
    subs w11, w11, #1
    b.ne 1b
9:  LEAVE
8:  mov w0, #0
    LEAVE

FN _loc_structure
    mov w3, #RADIUS_STRUCT
; _loc_near(cstr, from, out, w3 radius) -> as _loc_structure: a dolphin looks 50 wide
FN _loc_near
    ENTER LJ_SIZE
    mov x21, x2
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl prep_structure
    cbz w0, 9f
    mov x0, sp
    mov w9, #1
    str w9, [x0, #LJ_HERE]
    bl run
    mov x0, sp
    mov x1, x21
    bl answer
    LEAVE
9:  mov x0, #0
    LEAVE

; ---------------------------------------------------------------- biomes

; heights(w0 origin, w1 lowest, w2 highest, i32 *out) -> w0 how many: Mth.outFromOrigin in steps of STEP_Y. Leaf
heights:
    cmp w0, w1
    csel w4, w0, w1, gt
    cmp w4, w2
    csel w4, w4, w2, lt                     ; the middle
    mov w5, w4                              ; cursor
    mov w6, #0
1:  subs w7, w4, w5
    cneg w7, w7, mi                         ; how far it is
    sub w8, w4, w7
    add w9, w4, w7
    cmp w8, w1
    ccmp w9, w2, #4, lt                     ; below the lowest, and above the highest: done
    b.gt 9f
    cmp w6, #MAXY
    b.hs 9f
    str w5, [x3, w6, uxtw #2]
    add w6, w6, #1
    add w10, w9, #STEP_Y                    ; the same distance and a step further up
    sub w11, w8, #STEP_Y                    ; or down
    cmp w5, w4
    csel w11, w11, w8, le                   ; it was up last: now as far down
    ccmp w10, w2, #0, le
    b.le 2f                                 ; up is possible, and its turn
    cmp w11, w1
    csel w10, w11, w10, ge
2:  mov w5, w10
    b 1b
9:  mov w0, w6
    ret

; prep_biome(LJ*, x1 const u64 want[4], x2 from) -> w0 1, -1 none of them is in this dimension, -2 no such generator. Main thread
prep_biome:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x1, #LJ_SIZE
    bl _bzero
    bl _dim_here
    str w0, [x19, #LJ_DIM]
    mov w9, #1
    str w9, [x19, #LJ_KIND]
    ldp w9, w10, [x21]
    ldr w11, [x21, #8]
    stp w9, w10, [x19, #LJ_FROM]
    str w11, [x19, #LJ_FROM+8]
    bl _gen_world
    cbz x0, 8f
    ldr x9, [x0, #WG_STRUCT]
    cbz x9, 8f
    ldp q0, q1, [x20]                       ; only those of this dimension, or the whole way is for nothing
    ldur q2, [x9, #SG_BIO]
    ldur q3, [x9, #SG_BIO+16]
    and v0.16b, v0.16b, v2.16b
    and v1.16b, v1.16b, v3.16b
    stp q0, q1, [x19, #LJ_WANT]
    orr v0.16b, v0.16b, v1.16b
    umaxv b0, v0.16b
    fmov w9, s0
    cbz w9, 9f
    ADR x9, _lvl_main
    ldp w1, w2, [x9, #LVL_DMINY]
    add w2, w2, w1
    add w1, w1, #1
    ldr w0, [x19, #LJ_FROM+4]
    add x3, x19, #LJ_YS
    bl heights
    str w0, [x19, #LJ_NY]
    mov w0, #1
    LEAVE
9:  mov w0, #-1
    LEAVE
8:  mov w0, #-2
    LEAVE

FN _loc_biome
    ENTER LJ_SIZE
    mov x21, x2
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl prep_biome
    tbnz w0, #31, 9f
    mov x0, sp
    bl run
    mov x0, sp
    mov x1, x21
    bl answer
9:  LEAVE

.section __TEXT,__const
Ldirs: .byte 1, 0, 0, 1, -1, 0, 0, -1
.text

; ---------------------------------------------------------------- the search of a typed /locate, beside the game
.set STACK_BYTES, 0x100000      ; as the workers of jobs.s
.set QOS_USER_INITIATED, 0x19
.zerofill __DATA,__bss,job,LJ_SIZE,4
.text

; Any function on a thread of its own. The caller has the record, BG_BYTES zeros at first, so several can run at once. What the
; function works on belongs to it until _side_done or _side_join says so, and how it is asked to end early is between the caller and
; the function. A function that borrows a worker of the generator has to be over before _gen_free.
.set BG_THREAD, 0               ; pthread_t, 0 = nothing runs
.set BG_FN, 8
.set BG_ARG, 16
.set BG_DONE, 24                ; u32 written last by the thread
.set BG_DIM, 28                 ; the dimension its caller worked for, for _gen_world and _gen_lend
.set BG_BYTES, 32
.zerofill __DATA,__bss,job_bg,BG_BYTES,3        ; its thread
.text

thread:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr w0, [x19, #BG_DIM]
    bl _dim_as
    ldp x9, x0, [x19, #BG_FN]
    blr x9
    add x9, x19, #BG_DONE
    mov w10, #1
    stlr w10, [x9]
    mov x0, #0
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _side_start(BG*, x1 fn(x0 arg), x2 arg) -> w0 1 it runs, 0 no thread to be had: call the function yourself. Waits for what the
; record still runs
FN _side_start
    ENTER 64                                ; pthread_attr_t
    mov x19, x0
    mov x20, x1
    mov x21, x2
    bl _side_join
    stp x20, x21, [x19, #BG_FN]
    str wzr, [x19, #BG_DONE]
    bl _dim_here
    str w0, [x19, #BG_DIM]
    mov x0, sp
    bl _pthread_attr_init
    mov x0, sp
    mov x1, #STACK_BYTES
    bl _pthread_attr_setstacksize
    mov x0, sp
    mov w1, #QOS_USER_INITIATED
    mov w2, #0
    bl _pthread_attr_set_qos_class_np
    mov x0, x19
    mov x1, sp
    ADR x2, thread
    mov x3, x19
    bl _pthread_create
    mov w20, w0
    mov x0, sp
    bl _pthread_attr_destroy
    cbz w20, 1f
    str xzr, [x19, #BG_THREAD]
1:  cmp w20, #0
    cset w0, eq
    LEAVE

; _side_done(BG*) -> w0 1 the function is over, 0 it runs or nothing was started. Leaf, for any thread but only until _side_join
FN _side_done
    ldr x9, [x0, #BG_THREAD]
    cbz x9, 1f
    add x9, x0, #BG_DONE
    ldar w0, [x9]
    ret
1:  mov w0, #0
    ret

; _side_join(BG*): waits until the function is over and gives the thread back. Nothing when none runs
FN _side_join
    mov x9, x0
    ldr x0, [x9, #BG_THREAD]
    cbz x0, 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    str xzr, [x9, #BG_THREAD]
    mov x1, #0
    bl _pthread_join
    ldp x29, x30, [sp], #16
1:  ret

; _loc_start(w0 0 structure or 1 biome, x1 name or want, x2 from) -> w0 1 it looks, 0 it cannot or there is nothing to look
; for: ask the function that answers at once. A search still under way ends without an answer
FN _loc_start
    ENTER
    mov w19, w0
    mov x20, x1
    mov x21, x2
    bl _loc_stop
    ADR x22, job
    mov x0, x22
    mov x1, x20
    mov x2, x21
    cbnz w19, 1f
    mov w3, #RADIUS_STRUCT
    bl prep_structure
    b 2f
1:  bl prep_biome
2:  cmp w0, #1
    b.ne 9f
    ADR x0, job_bg
    ADR x1, run
    mov x2, x22
    bl _side_start
    LEAVE
9:  mov w0, #0
    LEAVE

; _loc_poll() -> w0 1 there is an answer for _loc_take. Leaf
FN _loc_poll
    ADR x0, job_bg
    b _side_done

; _loc_take(i32 out[3]) -> as _loc_structure or _loc_biome. Waits for the search
FN _loc_take
    ENTER
    mov x19, x0
    ADR x0, job_bg
    bl _side_join
    ADR x0, job
    mov x1, x19
    bl answer
    LEAVE

; _loc_stop(): no search is under way any more, and none has an answer
; _loc_stop_in(w0 dimension): the same if it searched there. _gen_close calls it: the thread has one of its workers
FN _loc_stop_in
    ADR x9, job_bg
    ldr w9, [x9, #BG_DIM]
    cmp w9, w0
    b.eq _loc_stop
    ret
FN _loc_stop
    ADR x9, job + LJ_STOP
    mov w10, #1
    stlr w10, [x9]
    ADR x0, job_bg
    b _side_join

; ---------------------------------------------------------------- points of interest

; poi.rs, vanilla_poi: the types and their blocks. A name with * in front is the end of a block's name
.section __DATA,__const
.p2align 3
.macro POI type, block
    .section __TEXT,__cstring,cstring_literals
771: .asciz "minecraft:\type"
772: .asciz "\block"
    .section __DATA,__const
    .quad 771b, 772b
.endm
pois:
    POI "armorer", "minecraft:blast_furnace"
    POI "butcher", "minecraft:smoker"
    POI "cartographer", "minecraft:cartography_table"
    POI "cleric", "minecraft:brewing_stand"
    POI "farmer", "minecraft:composter"
    POI "fisherman", "minecraft:barrel"
    POI "fletcher", "minecraft:fletching_table"
    POI "leatherworker", "minecraft:cauldron"
    POI "leatherworker", "minecraft:lava_cauldron"
    POI "leatherworker", "minecraft:water_cauldron"
    POI "leatherworker", "minecraft:powder_snow_cauldron"
    POI "librarian", "minecraft:lectern"
    POI "mason", "minecraft:stonecutter"
    POI "shepherd", "minecraft:loom"
    POI "toolsmith", "minecraft:smithing_table"
    POI "weaponsmith", "minecraft:grindstone"
    POI "meeting", "minecraft:bell"
    POI "beehive", "minecraft:beehive"
    POI "bee_nest", "minecraft:bee_nest"
    POI "nether_portal", "minecraft:nether_portal"
    POI "lodestone", "minecraft:lodestone"
    POI "test_instance", "minecraft:test_instance_block"
    POI "home", "*_bed"
    POI "lightning_rod", "*lightning_rod"
pois_end:
.set NPOI, 24
.if (pois_end - pois) - NPOI*16
.error "NPOI is the number of rows"
.endif
.set STATES, 65536
.zerofill __DATA,__bss,kinds,STATES,4          ; row of `pois` + 1 of each state that is wanted
.text

; fits(x0 block name, x1 pattern) -> w0 1
fits:
    ENTER
    mov x19, x0
    mov x20, x1
    ldrb w9, [x20]
    cmp w9, #'*'
    b.ne 5f
    add x20, x20, #1
    bl _strlen
    mov x21, x0
    mov x0, x20
    bl _strlen
    cmp x21, x0
    b.lo 9f
    add x9, x19, x21
    sub x19, x9, x0
5:  mov x0, x19
    mov x1, x20
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    LEAVE
9:  mov w0, #0
    LEAVE

.set LP_OUT, 0
.set LP_CX0, 8
.set LP_CZ0, 12
.set LP_CX1, 16
.set LP_CZ1, 20
.set LP_BEST, 24                ; u32 squared distance, 32: its row + 1
.set LP_BYTES, 48
FN _loc_poi
    ENTER LP_BYTES
    mov x19, x0
    mov w20, w1
    mov x21, x2
    str x3, [sp, #LP_OUT]
    ADR x0, kinds
    mov x1, #STATES
    bl _bzero
    ; which states count
    mov w22, #0
1:  ADR x23, pois
    add x23, x23, x22, lsl #4
    ldr x24, [x23]
    tbnz w20, #31, 2f
    CSTR x0, "minecraft:point_of_interest_type"
    mov x1, x24
    bl _reg_find
    mov w1, w0
    mov w0, w20
    bl _tag_has
    b 3f
2:  mov x0, x19
    mov x1, x24
    bl _strcmp
    cmp w0, #0
    cset w0, eq
3:  cbz w0, 5f
    ldr x1, [x23, #8]
    add w0, w22, #1
    bl mark
5:  add w22, w22, #1
    cmp w22, #NPOI
    b.ne 1b
    ; the chunks, west to east, each from north to south
    ldr w9, [x21]
    ldr w10, [x21, #8]
    sub w11, w9, #RANGE_POI
    sub w12, w10, #RANGE_POI
    add w9, w9, #RANGE_POI
    add w10, w10, #RANGE_POI
    asr w11, w11, #4
    asr w12, w12, #4
    asr w9, w9, #4
    asr w10, w10, #4
    stp w11, w12, [sp, #LP_CX0]
    stp w9, w10, [sp, #LP_CX1]
    mov w9, #RANGE_POI*RANGE_POI + 1
    stp w9, wzr, [sp, #LP_BEST]
    mov w22, w11
1:  ldr w23, [sp, #LP_CZ0]
2:  ADR x0, _lvl_main
    mov w1, w22
    mov w2, w23
    bl _lvl_chunk
    cbz x0, 3f
    ldr w9, [x0, #CH_STATE]
    cmp w9, #CS_GENERATED
    b.lo 3f
    bl scan
3:  add w23, w23, #1
    ldr w9, [sp, #LP_CZ1]
    cmp w23, w9
    b.le 2b
    add w22, w22, #1
    ldr w9, [sp, #LP_CX1]
    cmp w22, w9
    b.le 1b
    ldr w9, [sp, #LP_BEST+4]
    mov x0, #0
    cbz w9, 9f
    ADR x10, pois
    add x10, x10, x9, lsl #4
    ldur x0, [x10, #-16]
9:  LEAVE

; mark(w0 value, x1 pattern): kinds of the states of the blocks whose name fits. Of a bed only the head
mark:
    ENTER 16
    mov w19, w0
    mov x20, x1
    mov w0, #SEC_BLOCKS
    mov x1, sp
    bl _pack_sec
    cbz x0, 9f
    mov x21, x0
    ldr x9, [sp]
    add x22, x0, x9                         ; end
    CSTR x23, "minecraft:straw_bed"
1:  cmp x21, x22
    b.hs 9f
    ldr w0, [x21, #BK_NAME]
    bl _pack_str
    mov x24, x0
    mov x1, x20
    bl fits
    cbz w0, 8f
    mov x0, x24
    mov x1, x23
    bl _strcmp
    cbz w0, 8f
    ldp w25, w26, [x21, #BK_FIRST]
    add w26, w26, w25
2:  cmp w25, w26
    b.hs 8f
    ldrb w9, [x20, #1]
    cmp w9, #'_'                            ; "*_bed"
    b.ne 3f
    mov w0, w25
    CSTR x1, "part"
    bl _st_get_str
    cbz x0, 4f
    CSTR x1, "head"
    bl _strcmp
    cbnz w0, 4f
3:  lsr w9, w25, #16
    cbnz w9, 4f
    ADR x9, kinds
    strb w19, [x9, w25, uxtw]
4:  add w25, w25, #1
    b 2b
8:  add x21, x21, #BK_SIZE
    b 1b
9:  LEAVE

; scan(x0 chunk, w22, w23 its place, x21 from): keeps the nearest in LP_BEST and LP_OUT of the caller. The first of several
; equally near ones stays. Leaf
scan:
    ADR x1, kinds
    add x2, x0, #CH_BLOCKS
    ldr w4, [x0, #CH_MAXY]
    mov w3, #0                              ; index: y, z, x
    sub w4, w4, #MIN_Y - 1
    lsl w4, w4, #8                          ; nothing but air above it
    ldp w5, w6, [x21]
    ldr w7, [x21, #8]
    ldp w8, w17, [sp, #LP_BEST]
    lsl w14, w22, #4
    lsl w15, w23, #4
    sub w5, w14, w5                         ; the chunk's corner, seen from there
    sub w7, w15, w7
    mov w9, #MIN_Y
    sub w6, w9, w6
1:  ldr q0, [x2], #16
    umaxv h1, v0.8h
    fmov w9, s1
    cbz w9, 7f                              ; eight times air
    mov w10, #0
2:  ldurh w11, [x2, #-16]
    ldrb w11, [x1, x11]
    cbz w11, 6f
    add w12, w3, w10
    and w13, w12, #15
    add w13, w13, w5
    mul w9, w13, w13
    ubfx w13, w12, #4, #4
    add w13, w13, w7
    madd w9, w13, w13, w9
    lsr w13, w12, #8
    add w13, w13, w6
    madd w9, w13, w13, w9
    cmp w9, w8
    b.hs 6f
    mov w8, w9
    mov w17, w11
    ldr x13, [sp, #LP_OUT]
    and w9, w12, #15
    add w9, w9, w14
    str w9, [x13]
    ubfx w9, w12, #4, #4
    add w9, w9, w15
    str w9, [x13, #8]
    lsr w9, w12, #8
    add w9, w9, #MIN_Y
    str w9, [x13, #4]
6:  add x2, x2, #2
    add w10, w10, #1
    cmp w10, #8
    b.ne 2b
    sub x2, x2, #16
7:  add w3, w3, #8
    cmp w3, w4
    b.lo 1b
    stp w8, w17, [sp, #LP_BEST]
    ret

; without mapfind.s
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    nop
.globl _mw_search
.weak_definition _mw_search
_mw_search:
    b _sg_locate
.text
