; The game's world generator: whole chunks of any of the three dimensions as vanilla makes them. Terrain, surface, carvers and biomes
; come from vterrain.s, climate.s, surface.s and carver.s, features and structures from decorate.s and structure.s.
;
; Decoration writes into the eight neighbours of a chunk, so a chunk is finished when it and all its neighbours are
; decorated. Until then it is a proto chunk (PC) in the store below. Where two decorations overlap, their order shows in
; the blocks. It is vanilla's order around the player (decoration_order.rs in Horizon): a chunk waits for every
; undecorated chunk within two of it that comes earlier. So the blocks do not depend on the number of threads.
;
; The store pulls: a thread that wants a chunk makes whatever is missing for it, one step after another, and sleeps
; only while other threads hold everything it could do. One lock guards the slots and is never held during work.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "worldgen.inc"

.set DIM, 64                    ; slots per side, more than 2*(24 + 4) + 1
.set BIOME_BASE, 10             ; CH_BIOME from here on: biome id of the pack + 10 (biomecol.s)
.set PC_TINT, 22528             ; u8[256] CH_BIOME of the finished chunk
.set MARKB, WORLD_H*32          ; bytes of a bit per block

; SL: slot of a chunk, index (z & 63)*64 + (x & 63)
.set SL_X, 0                    ; i32
.set SL_Z, 4
.set SL_USED, 8                 ; u8 the slot belongs to X, Z
.set SL_STATE, 9                ; u8 SS_*
.set SL_DEC, 10                 ; u8 decorated
.set SL_DONE, 11                ; u8 finished: handed out as a chunk
.set SL_BUSY, 12                ; u8 a decoration uses it
.set SL_TOUCH, 13               ; u8 holds blocks of a decoration
.set SL_PC, 16                  ; PC*. In SS_NONE: 0, or the packed proto (PZ_*), which `make` unpacks
.set SL_NEXT, 24                ; SL* another chunk with the same place in the table. Such a slot stays until _gen_close
.set SL_SIZE, 32
; A packed proto: the fields PC_X, PC_Z, PC_FLAGS, PC_LINK, PC_WRITING and PC_FETCHED of the one it was, and
.set PZ_DATA, 96                ; {RH, data} as pc_pack makes it
.set PZ_LEN, 104                ; u32 bytes of data
.set PZ_SIZE, 112
.set PCF_PACKED, 1 << 31        ; in PC_FLAGS
.ifndef IDLE_NS                 ; a test may want it shorter
.set IDLE_NS, 10000000000
.endif                          ; protos are packed when nobody has wanted a chunk for so long
.set SS_NONE, 0
.set SS_MAKING, 1               ; a thread makes it or takes it away
.set SS_READY, 2

; GW: what one thread needs. Taken from a list and put back, so there are as many as threads work at once.
.set PX_SIZE, PX_DATA + 8           ; PX_DATA points to the NBT, which lies right behind when it is ours
.set GW_NEXT, 0
.set GW_WT, 8
.set GW_DW, 16
.set GW_MASK, 24                ; u8*
.set GW_MARKS, 32               ; u8*
.set GW_BLOCKS, 40              ; u16*
.set GW_REST, 48                ; u32 its scratch memory was given back
.set GW_GEN, 56                 ; GEN* it belongs to
.set GW_ZWAS, 64                ; the zone its thread had before (_wa_as)
.set GW_SIZE, 80

; GEN: a generator, one for each dimension that can be open. Below the entry points x28 = GEN* everywhere in this file.
; The blocks are static and never move: a timer may come back to one that was closed long ago (idle).
; GS: its state, guarded by GS_LOCK from GS_FREE on
.set GS_WG, 0
.set GS_DECO, 8                 ; u32 there is a decorator
.set GS_AUTO, 12                ; u32 nobody has called _gen_center yet
.set GS_FREE, 16                ; GW*
.set GS_AREAS, 24               ; AR[GS_CAPAREA], those from GS_NAREAS on free: around players other than the one of GS_CX
.set GS_CAPAREA, 32
.set GS_SWEEP, 40               ; u32 slots may have fallen out of range
.set GS_LIVE, 44                ; u32 proto chunks, now and at most
.set GS_PEAK, 48
.set GS_MADE, 52                ; u32 proto chunks made, decorations done, protos dropped with decoration in them
.set GS_DECS, 56
.set GS_LOST, 60                ; without a file for them
.set GS_FLUSH, 64               ; PC* protos that wait for the file, linked by PC_LINK
.set GS_FD, 72                  ; i32 the file + 1, 0 = none
.set GS_NREC, 76                ; u32 records in GS_RECS, also those that are free for others; room
.set GS_CAPREC, 80
.set GS_WROTE, 84               ; u32 protos written, read back
.set GS_READ, 88
.set GS_RECS, 96                ; RX*
.set GS_END, 104                ; u64 length of the file
.set GS_DIM, 112                ; u32 0 overworld, 1 nether, 2 end
.set GS_SHIFT, 116              ; u32 bytes of CH_BLOCKS below the dimension's lowest layer: chunks always start at y -64
.set GS_NAREAS, 120             ; u32 areas in use, free ones between them too
.set GS_ACTIVE, 124             ; u32 threads in _gen_chunk
.set GS_TIMER, 132              ; u32 _gen_pack is ordered
.set GS_PACKING, 136            ; u32 it runs
.set GS_ZONE, 144               ; the memory of its world (_wa_as)
.set GS_CENTER, 152             ; AR
.set GS_CX, GS_CENTER           ; i32 centre, radius of the order, -1 none
.set GS_CZ, GS_CENTER + 4
.set GS_RADIUS, GS_CENTER + 8
.set GS_NEAR, 176               ; AR*[GS_CAPAREA + 1], what `near` found
.set GS_SIZE, 272               ; up to here _gen_close clears it
.set GS_LOCK, 272               ; pthread_mutex_t
.set GS_COND, 336               ; pthread_cond_t
.set GS_INIT, 400               ; u32 lock and condition are set up
.set GS_USES, 404               ; u32 counts the calls of _gen_chunk. Never goes back, so an old timer knows that it is one
.set GEN_SLOTS, 4096            ; SL[DIM*DIM]
.set GEN_BM, GEN_SLOTS + DIM*DIM*SL_SIZE    ; BM*[BM_DIM*BM_DIM]
.set BM_DIM, 32                 ; chunks along a side of the table, a power of two
.set GEN_OB, GEN_BM + BM_DIM*BM_DIM*8       ; OB
.set GEN_SIZE, 212992           ; 13 pages

; AR: an area. Its chunks have places in an order of their own (order)
.set AR_X, 0                    ; i32
.set AR_Z, 4
.set AR_RADIUS, 8               ; i32, -1: free
.set AR_RANKS, 16               ; u16[side*side] with side = 2*radius + 9, by x, then z; 65535 none. 0: not made yet
.set AR_SIZE, 24
.set RMAX, 26                   ; the largest radius: view distance 24 and two more

; The file of unfinished protos: records of {RH, zlib data}. RX: where one is; X = Z = NOBODY when it is free.
.set NOBODY, 0x7fffffff
.set NW_BUF, 0                  ; the writer of nbt.s
.set NW_LEN, 8
.set TAG_SHORT, 2
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set RH_MAGIC, 0                ; u32 RMAGIC, or RDEAD once it is not needed any more
.set RH_X, 4                    ; i32
.set RH_Z, 8
.set RH_ROOM, 12                ; u32 bytes for the data, those in use, bytes when unpacked
.set RH_LEN, 16
.set RH_RAW, 20
.set RH_SIZE, 24
.set RX_X, 0
.set RX_Z, 4
.set RX_AT, 8                   ; u64
.set RX_ROOM, 16                ; u32
.set RX_SIZE, 24
.set RMAGIC, 0x31305057         ; "WP01"
.set RDEAD, 0x58585057
.set PC_LINK, 80                ; PC*
.set PC_WRITING, 88             ; u32 a thread writes it
.set PC_FETCHED, 92             ; u32 it had left the store before

; OB: the order's work. Cells of a square of up to 57 chunks, index x*side + z
.set OB_CELLS, 3728             ; (2*RMAX + 9)^2, and some
.set OB_LEVEL, 0                ; u8[] level - 31 from the tickets, 255 none
.set OB_QUEUED, OB_LEVEL+OB_CELLS   ; u8[] level it is queued at, 255 not at all
.set OB_FULL, OB_QUEUED+OB_CELLS    ; u8[]
.set OB_SEEN, OB_FULL+OB_CELLS      ; u8[]
.set OB_QUEUE, OB_SEEN+OB_CELLS     ; u16[4][]: a cell enters each level's queue at most once
.set OB_KEYS, OB_QUEUE+4*2*OB_CELLS ; u64[(2*RMAX + 1)^2]
.set OB_SIZE, OB_KEYS+8*2816

.if GEN_OB + OB_SIZE > GEN_SIZE
.error "worldgen: GEN_SIZE is too small"
.endif
.zerofill __DATA,__bss,gens,3*GEN_SIZE,14       ; GEN[3], by dimension. Pages nobody touches cost nothing
.zerofill __DATA,__bss,running,8,3              ; GEN* the names without one mean on the main thread, 0 none
.zerofill __DATA,__bss,opaque,65536,4           ; u8 per state: bit PH_* set when it counts for that map
.zerofill __DATA,__bss,airs,8,3                 ; u32 the states of cave air and void air
.zerofill __DATA,__bss,ready,4,2                ; opaque and airs are filled
.text

; A call that a strong symbol in another file may take over. Inside this file the assembler would bind it to the stub.
.macro HOOK name
    adrp x16, \name@GOTPAGE
    ldr x16, [x16, \name@GOTPAGEOFF]
    blr x16
.endm
.macro LOCK
    add x0, x28, #GS_LOCK
    bl _pthread_mutex_lock
.endm
.macro UNLOCK
    add x0, x28, #GS_LOCK
    bl _pthread_mutex_unlock
.endm
; r = GEN* of the dimension in w\d, 0 to 2
.macro GEN_AT r, d
    ADR \r, gens
    mov w16, #GEN_SIZE & 0xffff
    movk w16, #GEN_SIZE >> 16, lsl #16
    umaddl \r, w\d, w16, \r
.endm
.macro RUNNING r
    adrp \r, running@PAGE
    ldr \r, [\r, running@PAGEOFF]
.endm

; the chunk at r belongs to this dimension
.macro MARK_DIM r
.ifdef CH_DIM
    ldr w9, [x28, #GS_DIM]
    str w9, [\r, #CH_DIM]
.endif
.endm

; ---------------------------------------------------------------- worlds

; _gen_has(w0 dimension) -> w0 1: _gen_init_dim makes its ground, 0: it would refuse. Starts nothing. dimension.s opens the
; Nether and the End by it.
FN _gen_has
    cmp w0, #2
    cset w0, ls
    ret

; Up to three generators can be open, one for each dimension, and work at the same time. All that takes a GEN* first works for
; that one. The names without it mean the running one (main thread), or the one of the dimension the thread works for
; (gen_here), as each says.

; _gen_init(i64 seed): _gen_init_dim for the overworld.
; _gen_init_dim(i64 seed, w1 dimension: 0 overworld, 1 nether, 2 end) -> w0 1; 0: there is no generator for it, and the world
; before goes on. Starts a world, which is the running one. Main thread, after _pack_open, _jm_init and _blocks_init, while no
; thread is in _gen_chunk (after _stream_shutdown). Frees the running one before.
FN _gen_init
    mov w1, #0
    b _gen_init_dim
FN _gen_init_dim
    cmp w1, #2
    b.hi 9f
    GEN_AT x9, 1
    ldr x10, [x9, #GS_WG]
    cbz x10, 1f
    RUNNING x10
    cmp x9, x10
    b.eq 1f
9:  mov w0, #0                      ; open beside the running one: _gen_use
    ret
1:  ENTER
    mov x20, x0
    mov w22, w1
    bl _gen_free
    mov x0, x20
    mov w1, w22
    bl _gen_open
    bl _gen_use
    mov w0, #1
    LEAVE

; _gen_open(i64 seed, w1 dimension 0 to 2) -> GEN*, beside those that are open; 0: no such dimension, or it is open already.
; Main thread, as _gen_init_dim, but others may be at work.
FN _gen_open
    cmp w1, #2
    b.ls 1f
    mov x0, #0
    ret
1:  ENTER
    mov x20, x0
    mov w22, w1
    GEN_AT x28, 22
    mov x0, #0
    ldr x9, [x28, #GS_WG]
    cbnz x9, 9f
    ldr w9, [x28, #GS_INIT]
    cbnz w9, 2f
    mov w9, #1
    str w9, [x28, #GS_INIT]
    add x0, x28, #GS_LOCK
    mov x1, #0
    bl _pthread_mutex_init
    add x0, x28, #GS_COND
    mov x1, #0
    bl _pthread_cond_init
2:  ADR x9, ready
    ldr w10, [x9]
    cbnz w10, 3f
    mov w10, #1
    str w10, [x9]
    bl opaque_init
3:  mov x0, #0
    mov w1, #0
    bl _malloc_create_zone
    str x0, [x28, #GS_ZONE]
    bl _wa_as
    mov x23, x0
    mov x0, x20
    mov w1, w22
    mov x2, #0
    mov x3, #0
    bl _wg_make
    mov x21, x0
    ldr w9, [x0, #WG_DMINY]
    add w9, w9, #64
    lsl w9, w9, #9
    stp w22, w9, [x28, #GS_DIM]     ; and GS_SHIFT
    bl spawn_compile
    HOOK _tpl_make                  ; fossils and wells need templates without structures too
    mov x0, x21
    HOOK _sg_make
    mov x0, x21
    HOOK _dc_make
    ldr x9, [x21, #WG_DECO]
    cmp x9, #0
    cset w9, ne
    mov w10, #1
    stp w9, w10, [x28, #GS_DECO]    ; and GS_AUTO
    mov w9, #-1
    str w9, [x28, #GS_RADIUS]
    mov w0, #8
    bl areas_room
    str x21, [x28, #GS_WG]          ; now it is open
    mov x0, x23
    bl _wa_as
    mov x0, x28
9:  LEAVE

.section __DATA,__const
.p2align 3
.globl _gen_level
_gen_level: .quad running, 8, 0     ; each level has its own (_dim_enter): on the main thread the names without a GEN* mean its generator
.text
; _gen_use(GEN* or 0): the running one from now on. Main thread
FN _gen_use
    ADR x9, running
    str x0, [x9]
    ret

; gen_here() -> x0 GEN* for the names without one that any thread may call: that of the dimension the thread works for
; (_dim_here: its job's, or the level in place), 0 if that one is not open. Without rt.s's _dim_here the running one.
gen_here:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    HOOK _dim_here
    ldp x29, x30, [sp], #16
    tbnz w0, #31, 1f
    cmp w0, #2
    b.hi 2f
    mov w9, w0
    GEN_AT x0, 9
    ldr x9, [x0, #GS_WG]
    cmp x9, #0
    csel x0, x0, xzr, ne
    ret
1:  RUNNING x0
    ret
2:  mov x0, #0
    ret

; _gen_zone() -> the zone of that generator, 0 none: density.s asks for threads without a worker of their own
FN _gen_zone
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl gen_here
    ldp x29, x30, [sp], #16
    cbz x0, 1f
    ldr x0, [x0, #GS_ZONE]
1:  ret

; _gen_world() -> WG* of the dimension the thread works for, 0 without one. Any thread
FN _gen_world
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl gen_here
    ldp x29, x30, [sp], #16
    cbz x0, 1f
    ldr x0, [x0, #GS_WG]
1:  ret

; _gen_free(): _gen_close for the running one, if there is one
; _gen_close(GEN*): ends its world, writes the protos it must keep and frees its memory. Main thread, while no thread is in
; _gen_chunk or holds a worker of this one; others may be at work. When it was the running one, none is.
FN _gen_free
    RUNNING x0
    cbnz x0, _gen_close
    ret
FN _gen_close
    ENTER
    mov x28, x0
    ldr x9, [x28, #GS_WG]
    cbz x9, 9f
    ldr w0, [x28, #GS_DIM]          ; the search of a typed /locate may have a worker. Without the lock, which it needs to give it back
    HOOK _loc_stop_in
    bl bm_clear
    add x20, x28, #GEN_SLOTS
    mov w21, #DIM*DIM
    LOCK
    ldr w9, [x28, #GS_USES]         ; a pack_all under way ends early
    add w9, w9, #1
    str w9, [x28, #GS_USES]
0:  ldr w9, [x28, #GS_PACKING]
    cbz w9, 1f
    add x0, x28, #GS_COND
    add x1, x28, #GS_LOCK
    bl _pthread_cond_wait
    b 0b
1:  mov w9, #1                      ; and none begins: flush_one lets the lock go, and the slots are empty by then
    str w9, [x28, #GS_PACKING]
11: mov x19, x20
12: ldr x9, [x19, #SL_PC]
    cbz x9, 2f
    bl drop
2:  ldr x19, [x19, #SL_NEXT]        ; those behind the first go with the zone, as the areas do
    cbnz x19, 12b
    add x20, x20, #SL_SIZE
    subs w21, w21, #1
    b.ne 11b
3:  bl flush_one
    cbnz w0, 3b
    ldr w0, [x28, #GS_FD]
    cbz w0, 4f
    sub w0, w0, #1
    bl _close
    ldr x0, [x28, #GS_RECS]
    bl _free
4:  add x0, x28, #GEN_SLOTS
    MOV32 x1, DIM*DIM*SL_SIZE
    bl _bzero
    ldr x19, [x28, #GS_ZONE]
    mov x0, x28
    mov x1, #GS_SIZE
    bl _bzero
    UNLOCK                          ; a timer that waits for the lock finds GS_WG 0
    cbz x19, 5f
    mov x0, x19
    bl _malloc_destroy_zone
5:  ADR x9, running
    ldr x10, [x9]
    cmp x10, x28
    b.ne 9f
    str xzr, [x9]
9:  LEAVE

; _gen_center(w0 cx, w1 cz, w2 radius): the player's chunk and the view distance, 1..RMAX, or -1: nobody is there. They decide the order of the
; decoration and what is kept. Before the first _gen_chunk of a world, then whenever one changes. Main thread; _gen_center_of(GEN*,
; w1 cx, w2 cz, w3 radius): any
FN _gen_center
    RUNNING x9
    cbnz x9, 1f
    ret                             ; a server's world
1:  mov w3, w2
    mov w2, w1
    mov w1, w0
    mov x0, x9
FN _gen_center_of
    ENTER
    mov x28, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    LOCK
    str wzr, [x28, #GS_AUTO]
    mov w0, w20
    mov w1, w21
    mov w2, w22
    bl set_center
    add x0, x28, #GS_COND                    ; a thread may wait for a chunk that nobody wants any more
    bl _pthread_cond_broadcast
    UNLOCK
    LEAVE

; _gen_areas(const i32 *list, w1 n): chunk x, z and radius (1..RMAX, 0: free) of each other place whose surroundings are wanted
; as well: the guests of an open world, the dragon's island. Any number, any distance apart. Their ground is decorated in the
; order it would have if they were alone there; where two meet, the order of the centre holds, then that of the first in the list.
; Whenever one changes; none after _gen_init. An area that keeps its index and does not change costs nothing.
; Main thread; _gen_areas_of(GEN*, x1 list, w2 n): any
FN _gen_areas
    RUNNING x9
    cbnz x9, 1f
    ret
1:  mov w2, w1
    mov x1, x0
    mov x0, x9
FN _gen_areas_of
    ENTER
    mov x28, x0
    mov x20, x1
    mov w21, w2
    LOCK
    ldr x9, [x28, #GS_WG]
    cbz x9, 9f                      ; closed
    ldr w9, [x28, #GS_CAPAREA]
    cmp w21, w9
    b.ls 1f
    mov w0, w21
    bl areas_room
1:  ldr x19, [x28, #GS_AREAS]
    ldr w25, [x28, #GS_NAREAS]
    str w21, [x28, #GS_NAREAS]
    cmp w25, w21
    csel w25, w25, w21, hi          ; those behind the new end become free
    mov w22, #0
    mov w23, #0                     ; one changed
    mov w24, #0                     ; one that was there changed
2:  cmp w22, w25
    b.hs 6f
    mov w2, #0
    mov w3, #0
    mov w4, #-1
    cmp w22, w21
    b.hs 3f
    ldp w9, w10, [x20], #8
    ldr w11, [x20], #4
    cmp w11, #0
    b.le 3f
    mov w2, w9
    mov w3, w10
    mov w4, w11
    cmp w4, #RMAX
    b.gt Lwide
3:  ldp w9, w10, [x19, #AR_X]
    ldr w11, [x19, #AR_RADIUS]
    cmp w9, w2
    ccmp w10, w3, #0, eq
    ccmp w11, w4, #0, eq
    b.eq 5f
    mov w23, #1
    cmp w11, #0
    csinc w24, w24, wzr, lt
    stp w2, w3, [x19, #AR_X]
    str w4, [x19, #AR_RADIUS]
    mov x0, x19
    bl forget_ranks
5:  add x19, x19, #AR_SIZE
    add w22, w22, #1
    b 2b
6:  cbz w24, 7f
    str w24, [x28, #GS_SWEEP]
7:  cbz w23, 9f
    add x0, x28, #GS_COND
    bl _pthread_cond_broadcast
9:  UNLOCK
    LEAVE
Lwide:
    CSTR x0, "worldgen: an area with too large a radius"
    bl _rt_panic

; areas_room(w0 n): room for n areas at least. With the lock, or while nobody else knows the generator
areas_room:
    ENTER
    ldr w20, [x28, #GS_CAPAREA]
    lsl w21, w20, #1
    cmp w21, w0
    csel w21, w21, w0, hi
    mov w9, #AR_SIZE
    umull x1, w21, w9
    ldr x0, [x28, #GS_ZONE]
    bl _malloc_zone_malloc
    cbz x0, Loom
    mov x22, x0
    ldr x23, [x28, #GS_AREAS]
    mov w9, #AR_SIZE
    umull x2, w20, w9
    mov x1, x23
    cbz x2, 1f
    bl _memcpy
1:  mov w9, #AR_SIZE
    umaddl x9, w20, w9, x22
    mov w10, #-1
2:  stp xzr, x10, [x9, #AR_X]       ; w10 as x10: AR_RADIUS -1
    str xzr, [x9, #AR_RANKS]
    add x9, x9, #AR_SIZE
    add w20, w20, #1
    cmp w20, w21
    b.lo 2b
    str x22, [x28, #GS_AREAS]
    str w21, [x28, #GS_CAPAREA]
    cbz x23, 3f
    ldr x0, [x28, #GS_ZONE]
    mov x1, x23
    bl _malloc_zone_free
    ldr x0, [x28, #GS_ZONE]
    ldr x1, [x28, #GS_NEAR]
    bl _malloc_zone_free
3:  add w1, w21, #1
    lsl x1, x1, #3
    ldr x0, [x28, #GS_ZONE]
    bl _malloc_zone_malloc
    cbz x0, Loom
    str x0, [x28, #GS_NEAR]
    LEAVE

; forget_ranks(x0 AR*): its order is not the one it had. With the lock
forget_ranks:
    ldr x1, [x0, #AR_RANKS]
    cbz x1, 1f
    str xzr, [x0, #AR_RANKS]
    ldr x0, [x28, #GS_ZONE]
    b _malloc_zone_free
1:  ret

; set_center(w0 cx, w1 cz, w2 radius), with the lock.
set_center:
    ldp w9, w10, [x28, #GS_CX]
    ldr w11, [x28, #GS_RADIUS]
    cmp w9, w0
    ccmp w10, w1, #0, eq
    ccmp w11, w2, #0, eq
    b.eq 1f
    cmp w2, #RMAX
    b.gt Lwide
    stp w0, w1, [x28, #GS_CX]
    mov w9, #1
    str w2, [x28, #GS_RADIUS]
    str w9, [x28, #GS_SWEEP]
    add x0, x28, #GS_CENTER
    b forget_ranks
1:  ret

; _gen_stats(u32 out[7]): proto chunks now, at most, made, decorations, protos lost with decoration in them, written to
; the file, read back. _gen_stats_of(GEN*, x1 out)
FN _gen_stats
    mov x1, x0
    RUNNING x0
    cbnz x0, _gen_stats_of
    stp xzr, xzr, [x1]
    str xzr, [x1, #16]
    str wzr, [x1, #24]
    ret
FN _gen_stats_of
    mov x9, x0
    mov x0, x1
    ldp w10, w11, [x9, #GS_LIVE]
    stp w10, w11, [x0]
    ldp w10, w11, [x9, #GS_MADE]
    stp w10, w11, [x0, #8]
    ldr w10, [x9, #GS_LOST]
    str w10, [x0, #16]
    ldp w10, w11, [x9, #GS_WROTE]
    stp w10, w11, [x0, #20]
    ret

; Which heightmaps a state counts for (heightmap.rs)
opaque_init:
    ENTER
    ADR x19, airs
    CSTR x0, "minecraft:cave_air"
    bl _st_find
    str w0, [x19]
    CSTR x0, "minecraft:void_air"
    bl _st_find
    str w0, [x19, #4]
    mov w0, #0
    CSTR x1, "minecraft:blocks_motion_in_heightmap"
    bl _tag_find
    mov w21, w0
    mov w0, #0
    CSTR x1, "minecraft:blocks_motion_in_heightmap_no_leaves"
    bl _tag_find
    mov w22, w0
    orr w9, w21, w22
    tbnz w9, #31, 9f
    ADR x9, _st_count
    ldr w23, [x9]
    ADR x24, opaque
    mov w19, #0
1:  mov w0, w19
    bl _st_rec
    mov x20, x0
    ldrh w1, [x20, #ST_BLOCK]
    mov w0, w21
    bl _tag_has
    mov w25, w0
    ldrh w1, [x20, #ST_BLOCK]
    mov w0, w22
    bl _tag_has
    ldr w9, [x20, #ST_FLAGS]
    ldrb w10, [x20, #ST_FLUID]
    cmp w10, #0
    cset w10, ne
    tst w9, #SF_AIR
    mov w11, #(1 << PH_SURFACE_WG) | (1 << PH_SURFACE)
    csel w11, w11, wzr, eq
    mov w12, #(1 << PH_FLOOR_WG) | (1 << PH_FLOOR)
    cmp w25, #0
    csel w12, w12, wzr, ne
    orr w11, w11, w12
    orr w12, w25, w10
    orr w11, w11, w12, lsl #PH_MOTION
    orr w12, w0, w10
    orr w11, w11, w12, lsl #PH_NOLEAVES
    strb w11, [x24, w19, uxtw]
    add w19, w19, #1
    cmp w19, w23
    b.ne 1b
    LEAVE
9:  CSTR x0, "worldgen: the data pack lacks the heightmap tags"
    b _rt_panic

; ---------------------------------------------------------------- a chunk

; _gen_chunk(chunk*) -> w0 1: blocks, heights and biomes of the finished chunk; 0: it lies too far from the centre
; by now and nothing was written. Any thread; the dimension is the one it works for.
; _gen_chunk_of(GEN*, chunk*): the same without asking
.set GF_KEEP, 0
FN _gen_chunk
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl gen_here
    ldr x1, [sp, #16]
    ldp x29, x30, [sp], #32
    cbnz x0, _gen_chunk_of
    CSTR x0, "worldgen: a chunk for a dimension whose generator is not open"
    b _rt_panic
FN _gen_chunk_of
    mov w2, #0
; gen_chunk(GEN*, chunk*, w2 1: the store keeps the chunk, it will be asked for again)
gen_chunk:
    ENTER 16
    mov x28, x0
    mov x19, x1
    str w2, [sp, #GF_KEEP]
    ldp w20, w21, [x19, #CH_X]
    MARK_DIM x19
    LOCK
    ldr w9, [x28, #GS_ACTIVE]
    add w9, w9, #1
    str w9, [x28, #GS_ACTIVE]
    ldr w9, [x28, #GS_USES]
    add w9, w9, #1
    str w9, [x28, #GS_USES]
    bl gw_take
    mov x22, x0
    ldr w9, [x28, #GS_DECO]
    cbnz w9, Lagain
    UNLOCK
    ; Without a decorator the terrain is all there is
    ldr x0, [x22, #GW_WT]
    mov w1, w20
    mov w2, w21
    HOOK _sg_begin
    ldr x0, [x22, #GW_WT]
    mov w1, w20
    mov w2, w21
    add x3, x19, #CH_BLOCKS
    ldr w9, [x28, #GS_SHIFT]
    add x3, x3, x9
    ldp x5, x4, [x22, #GW_MASK]
    bl _wg_chunk
    mov x0, x19
    bl outside
    mov x0, x19
    bl _chunk_rescan
    ldr x0, [x22, #GW_WT]
    add x1, x19, #CH_HEIGHT
    add x2, x19, #CH_BIOME
    bl tint
    mov x0, x19
    mov x1, #0
    ldr x2, [x22, #GW_MARKS]
    bl extras
    LOCK
    b Lok

Lagain:                             ; the lock is held
    ldr w9, [x28, #GS_AUTO]
    cbz w9, 1f
    mov w0, w20
    mov w1, w21
    mov w3, #2
    bl in_ring
    cbnz w0, 1f
    mov w0, w20
    mov w1, w21
    mov w2, #1
    bl set_center
1:  mov w0, w20
    mov w1, w21
    mov w3, #2
    bl in_ring
    cbz w0, Lstale
    ldr w9, [x28, #GS_SWEEP]
    cbz w9, 3f
    str wzr, [x28, #GS_SWEEP]
    bl sweep
3:  mov w24, #-1                    ; dz
    mov w26, #0                     ; decorated ones
4:  mov w23, #-1                    ; dx
5:  add w0, w20, w23
    add w1, w21, w24
    bl claim
    ldrb w9, [x0, #SL_DEC]
    cbz w9, 6f
    add w26, w26, #1
    b 7f
6:  add w0, w20, w23
    add w1, w21, w24
    bl first_of
    bl advance
    cbnz w0, Lagain
7:  add w23, w23, #1
    cmp w23, #1
    b.le 5b
    add w24, w24, #1
    cmp w24, #1
    b.le 4b
    cmp w26, #9
    b.ne Lwait
    mov w0, w20
    mov w1, w21
    bl claim
    mov x25, x0
    ldrb w9, [x25, #SL_STATE]
    cmp w9, #SS_READY
    b.eq 8f
    cmp w9, #SS_NONE
    b.ne Lwait
    bl make                         ; its proto is gone though it is decorated
    b Lagain
8:  ldrb w9, [x25, #SL_BUSY]
    cbnz w9, Lwait
    mov w9, #SS_MAKING
    strb w9, [x25, #SL_STATE]
    UNLOCK
    mov x0, x19
    ldr x1, [x25, #SL_PC]
    bl finish
    ldr x0, [x22, #GW_WT]
    mov x1, x19
    HOOK _sg_chunk
    ldr w9, [sp, #GF_KEEP]
    cbz w9, 9f
    LOCK
    mov w9, #SS_READY
    strb w9, [x25, #SL_STATE]
    add x0, x28, #GS_COND
    bl _pthread_cond_broadcast
    b Lok
9:  ldr x0, [x25, #SL_PC]
    bl pc_free
    LOCK
    str xzr, [x25, #SL_PC]
    mov w9, #1
    strb wzr, [x25, #SL_STATE]
    strb wzr, [x25, #SL_TOUCH]
    strb w9, [x25, #SL_DONE]
    ldr w9, [x28, #GS_LIVE]
    sub w9, w9, #1
    str w9, [x28, #GS_LIVE]
    mov w0, w20
    mov w1, w21
    bl rec_find
    cbz x0, 91f
    bl rec_kill
91: bl flush_one
    add x0, x28, #GS_COND
    bl _pthread_cond_broadcast
Lok:
    mov w19, #1
Lout:
    bl flush_one                    ; two with each chunk, so the list cannot grow for long
    mov x0, x22
    bl gw_give
    bl done
    UNLOCK
    mov w0, w19
    LEAVE
Lwait:
    mov x0, x22                     ; a worker takes 1.5 MB: none for those who only wait
    bl gw_give
    add x0, x28, #GS_COND
    add x1, x28, #GS_LOCK
    bl _pthread_cond_wait
    bl gw_take
    mov x22, x0
    b Lagain
Lstale:
    mov w19, #0
    b Lout

; in_ring(w0 x, w1 z, w3 ring, x28 = GEN*) -> w0 1 if the chunk is within ring w3 of the centre or of one of the other areas,
; as in stream.s: max(|dx| - w3, 0)^2 + max(|dz| - w3, 0)^2 <= radius^2. Leaf, uses x0-x7.
.macro RING                             ; flags: le = inside the area at w2, w4 with radius w5
    subs w2, w0, w2
    cneg w2, w2, mi
    subs w4, w1, w4
    cneg w4, w4, mi
    subs w2, w2, w3
    csel w2, w2, wzr, pl
    subs w4, w4, w3
    csel w4, w4, wzr, pl
    smull x2, w2, w2
    smaddl x2, w4, w4, x2
    smull x5, w5, w5
    cmp x2, x5
.endm
in_ring:
    ldr w5, [x28, #GS_RADIUS]
    tbnz w5, #31, 1f
    ldp w2, w4, [x28, #GS_CX]
    RING
    b.le 2f
1:  ldr w6, [x28, #GS_NAREAS]
    ldr x7, [x28, #GS_AREAS]
0:  cbz w6, 3f
    sub w6, w6, #1
    ldp w2, w4, [x7, #AR_X]
    ldr w5, [x7, #AR_RADIUS]
    add x7, x7, #AR_SIZE
    tbnz w5, #31, 0b
    RING
    b.gt 0b
2:  mov w0, #1
    ret
3:  mov w0, #0
    ret

; near(w19 x, w20 z) -> x25 AR*[], w26 how many: the centre, then the areas in their order, whose order may hold a chunk up to
; two away from this one. Their orders are made. With the lock; good until it is let go.
near:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x21, x22, [sp, #16]
    stp x23, x24, [sp, #32]
    ldr x25, [x28, #GS_NEAR]
    mov w26, #0
    add x21, x28, #GS_CENTER
    ldr x22, [x28, #GS_AREAS]
    ldr w23, [x28, #GS_NAREAS]
1:  ldr w9, [x21, #AR_RADIUS]
    tbnz w9, #31, 2f
    ldp w10, w11, [x21, #AR_X]
    subs w10, w10, w19
    cneg w10, w10, mi
    subs w11, w11, w20
    cneg w11, w11, mi
    add w9, w9, #6
    cmp w10, w9
    ccmp w11, w9, #0, le
    b.gt 2f
    str x21, [x25, w26, uxtw #3]
    add w26, w26, #1
    ldr x9, [x21, #AR_RANKS]
    cbnz x9, 2f
    ldr w9, [x21, #AR_RADIUS]
    add w9, w9, w9
    add w9, w9, #9
    umull x24, w9, w9
    lsl x24, x24, #1
    ldr x0, [x28, #GS_ZONE]
    mov x1, x24
    bl _malloc_zone_malloc
    cbz x0, Loom
    str x0, [x21, #AR_RANKS]
    mov w1, #255
    mov x2, x24
    bl _memset
    ldp w0, w1, [x21, #AR_X]
    ldr w2, [x21, #AR_RADIUS]
    mov x3, #0
    ldr x4, [x21, #AR_RANKS]
    bl order
2:  mov x21, x22
    add x22, x22, #AR_SIZE
    subs w23, w23, #1
    b.pl 1b
    ldp x21, x22, [sp, #16]
    ldp x23, x24, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; rank_of(w0 x, w1 z; x25, w26 of near) -> w0 its place in the first order that has it, 65535 none. Leaf, uses x0-x7 and x9.
rank_of:
    mov x2, x25
    mov w3, w26
1:  cbz w3, 2f
    sub w3, w3, #1
    ldr x4, [x2], #8
    ldp w5, w6, [x4, #AR_X]
    ldr w7, [x4, #AR_RADIUS]
    add w9, w7, #4
    sub w5, w0, w5
    add w5, w5, w9
    sub w6, w1, w6
    add w6, w6, w9
    add w9, w9, w7
    add w9, w9, #5                  ; side
    cmp w5, w9
    ccmp w6, w9, #2, lo
    b.hs 1b
    madd w5, w5, w9, w6
    ldr x4, [x4, #AR_RANKS]
    ldrh w5, [x4, w5, uxtw #1]
    mov w9, #65535
    cmp w5, w9
    b.eq 1b
    mov w0, w5
    ret
2:  mov w0, #65535
    ret

; SLOT_AT: w0 x, w1 z -> x0 SL*, the first of its place in the table; uses x2.
.macro SLOT_AT
    and w0, w0, #DIM-1
    bfi w0, w1, #6, #6
    add x2, x28, #GEN_SLOTS
    add x0, x2, x0, lsl #5
.endm
; slot_of(w0 x, w1 z) -> x0 the chunk's SL*, 0 without one. Leaf, uses x0-x2 and x7.
slot_of:
    mov w7, w0
    orr x7, x7, x1, lsl #32
    SLOT_AT
1:  ldr x1, [x0, #SL_X]             ; and SL_Z
    ldrb w2, [x0, #SL_USED]
    cmp x1, x7
    ccmp w2, #0, #4, eq
    b.ne 2f
    ldr x0, [x0, #SL_NEXT]
    cbnz x0, 1b
2:  ret

; claim(w0 x, w1 z) -> x0 the chunk's slot. Without one it gets that of a chunk nobody wants any more, or a new one. With the lock.
claim:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov w20, w0
    mov w21, w1
    bl slot_of
    cbnz x0, 9f
    mov w0, w20
    mov w1, w21
    SLOT_AT
    mov x22, x0
    mov x19, x0
1:  ldrb w9, [x19, #SL_USED]
    cbz w9, 4f
    ldrb w9, [x19, #SL_STATE]
    ldrb w10, [x19, #SL_BUSY]
    cmp w9, #SS_MAKING
    ccmp w10, #0, #0, ne
    b.ne 2f
    ldp w0, w1, [x19, #SL_X]
    mov w3, #5
    bl in_ring
    cbnz w0, 2f
    bl drop
    b 4f
2:  ldr x19, [x19, #SL_NEXT]
    cbnz x19, 1b
    ldr x0, [x28, #GS_ZONE]
    mov x1, #1
    mov x2, #SL_SIZE
    bl _malloc_zone_calloc
    cbz x0, Loom
    mov x19, x0
    ldr x9, [x22, #SL_NEXT]
    str x9, [x19, #SL_NEXT]
    str x19, [x22, #SL_NEXT]
4:  stp w20, w21, [x19, #SL_X]
    mov x9, #1
    stp x9, xzr, [x19, #SL_USED]    ; clears the other flags and SL_PC
    mov x0, x19
9:  ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; drop(x19 SL*): takes away the proto of a slot that nobody uses. With the lock.
drop:
    ldr x0, [x19, #SL_PC]
    cbz x0, 1f
    str xzr, [x19, #SL_PC]
    mov x9, x28
    ldr w12, [x0, #PC_FLAGS]
    ldr w11, [x9, #GS_LIVE]
    sub w11, w11, #1
    add w11, w11, w12, lsr #31      ; a packed one is not counted
    str w11, [x9, #GS_LIVE]
    ldrb w10, [x19, #SL_TOUCH]
    ldr w11, [x0, #PC_FLAGS]
    tst w11, #PCF_FULL
    ccmp w10, #0, #4, eq
    b.ne pc_keep                    ; blocks of a decoration, in an unfinished chunk
    b pc_free
1:  ret

; sweep(x28 = GEN*): drops the protos outside ring 5. With the lock.
sweep:
    ENTER
    add x21, x28, #GEN_SLOTS
    mov w20, #DIM*DIM
0:  mov x19, x21
1:  ldr x9, [x19, #SL_PC]
    cbz x9, 2f
    ldrb w9, [x19, #SL_STATE]
    ldrb w10, [x19, #SL_BUSY]
    cmp w9, #SS_MAKING
    ccmp w10, #0, #0, ne
    b.ne 2f
    ldp w0, w1, [x19, #SL_X]
    mov w3, #5
    bl in_ring
    cbnz w0, 2f
    bl drop
    str xzr, [x19, #SL_USED]
2:  ldr x19, [x19, #SL_NEXT]
    cbnz x19, 1b
    add x21, x21, #SL_SIZE
    subs w20, w20, #1
    b.ne 0b
    LEAVE

; first_of(w0 x, w1 z) -> w0 x, w1 z of the chunk to decorate first: follows the earliest undecorated chunk within
; two that comes before it, until there is none (DecorationOrder::blocked). With the lock, x28 = GEN*.
first_of:
    ENTER
    mov w19, w0
    mov w20, w1
1:  bl near
    mov w0, w19
    mov w1, w20
    bl rank_of
    mov w21, w0                     ; best rank so far
    mov w22, w19
    mov w23, w20
    mov w24, #-2                    ; dz
2:  mov w27, #-2                    ; dx
3:  add w0, w19, w27
    add w1, w20, w24
    bl rank_of
    cmp w0, w21
    b.hs 4f
    mov w8, w0
    add w0, w19, w27
    add w1, w20, w24
    bl slot_of
    cbz x0, 31f
    ldrb w9, [x0, #SL_DEC]
    cbnz w9, 4f                     ; decorated
31: add w0, w19, w27
    add w1, w20, w24
    mov w3, #3
    mov x9, x25                     ; in ring 3 of one of them?
    mov w10, w26
32: cbz w10, 4f
    sub w10, w10, #1
    ldr x7, [x9], #8
    ldp w2, w4, [x7, #AR_X]
    ldr w5, [x7, #AR_RADIUS]
    RING
    b.gt 32b
    mov w21, w8
    add w22, w19, w27
    add w23, w20, w24
4:  add w27, w27, #1
    cmp w27, #2
    b.le 3b
    add w24, w24, #1
    cmp w24, #2
    b.le 2b
    cmp w22, w19
    ccmp w23, w20, #0, eq
    mov w19, w22
    mov w20, w23
    b.ne 1b
    mov w0, w19
    mov w1, w20
    LEAVE

; advance(w0 x, w1 z, x22 = GW*, x28 = GEN*) -> w0 1 after a step towards the decoration of the chunk, during which the
; lock was let go; 0 if other threads hold all it takes
advance:
    ENTER 96
    mov w19, w0
    mov w20, w1
    mov w23, #0                     ; index in the table
    mov w24, #0                     ; something is in use
1:  mov w9, #3
    udiv w10, w23, w9
    msub w11, w10, w9, w23
    add w0, w19, w11
    sub w0, w0, #1
    add w1, w20, w10
    sub w1, w1, #1
    bl claim
    ldrb w9, [x0, #SL_STATE]
    cbz w9, 4f
    ldrb w10, [x0, #SL_BUSY]
    cmp w9, #SS_READY
    ccmp w10, #0, #0, eq
    b.ne 3f
    ldr x9, [x0, #SL_PC]
    str x9, [sp, x23, lsl #3]
    b 2f
3:  mov w24, #1
2:  add w23, w23, #1
    cmp w23, #9
    b.ne 1b
    mov w0, #0
    cbnz w24, 9f
    mov w0, w19
    mov w1, w20
    bl slot_of
    mov x25, x0
    ldrb w9, [x25, #SL_DEC]
    mov w0, #1                      ; a saved chunk turned out to be there
    cbnz w9, 9f
    mov w0, #1
    bl set_busy
    UNLOCK
    ldr x0, [x22, #GW_DW]
    mov w1, w19
    mov w2, w20
    mov x3, sp
    HOOK _dc_chunk
    LOCK
    ldr x9, [sp, #4*8]
    ldr w10, [x9, #PC_FLAGS]
    orr w10, w10, #PCF_DECORATED
    str w10, [x9, #PC_FLAGS]
    mov w9, #1
    strb w9, [x25, #SL_DEC]
    ldr w9, [x28, #GS_DECS]
    add w9, w9, #1
    str w9, [x28, #GS_DECS]
    mov w0, #0
    bl set_busy
    add x0, x28, #GS_COND
    bl _pthread_cond_broadcast
    mov w0, #1
9:  LEAVE
4:  bl make
    mov w0, #1
    LEAVE

; set_busy(w0 1 or 0, w19 x, w20 z): marks the nine slots around a chunk, which are there. Uses x0-x7.
set_busy:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w3, w0
    mov w4, #-1
1:  mov w5, #-1
2:  add w0, w19, w5
    add w1, w20, w4
    bl slot_of
    mov w6, #1
    strb w3, [x0, #SL_BUSY]
    strb w6, [x0, #SL_TOUCH]
    add w5, w5, #1
    cmp w5, #1
    b.le 2b
    add w4, w4, #1
    cmp w4, #1
    b.le 1b
    ldp x29, x30, [sp], #16
    ret

; make(x0 SL* in SS_NONE, x22 = GW*, x28 = GEN*): fetches or makes its proto. Lets go of the lock meanwhile.
make:
    ENTER
    mov x19, x0
    mov w9, #SS_MAKING
    strb w9, [x19, #SL_STATE]
    ldr x20, [x19, #SL_PC]
    str xzr, [x19, #SL_PC]
    UNLOCK
    cbz x20, 1f
    mov x0, x20
    bl pz_open
    mov x20, x0
    cbnz x0, 2f
1:  mov x0, x22
    ldp w1, w2, [x19, #SL_X]
    ldrb w3, [x19, #SL_DONE]
    bl pc_make
    mov x20, x0
2:
    LOCK
    str x20, [x19, #SL_PC]
    mov w9, #SS_READY
    strb w9, [x19, #SL_STATE]
    ldr w9, [x20, #PC_FLAGS]
    tst w9, #PCF_FULL | PCF_DECORATED
    cset w9, ne
    ldrb w10, [x19, #SL_DEC]
    orr w9, w9, w10
    strb w9, [x19, #SL_DEC]
    ldr w9, [x20, #PC_FETCHED]
    ldrb w10, [x19, #SL_TOUCH]
    orr w9, w9, w10
    strb w9, [x19, #SL_TOUCH]
    ldp w9, w10, [x28, #GS_LIVE]
    add w9, w9, #1
    cmp w9, w10
    csel w10, w9, w10, hi
    stp w9, w10, [x28, #GS_LIVE]
    ldr w9, [x28, #GS_MADE]
    add w9, w9, #1
    str w9, [x28, #GS_MADE]
    add x0, x28, #GS_COND
    bl _pthread_cond_broadcast
    LEAVE

; gw_take() -> GW*, with the lock, which it lets go to make a new one. Until gw_give on the same thread, what the generator's
; modules allocate there comes from this world's memory.
gw_take:
    ENTER
    ldr x0, [x28, #GS_ZONE]
    bl _wa_as
    mov x23, x0
    ldr x0, [x28, #GS_FREE]
    cbz x0, 1f
    ldr x9, [x0, #GW_NEXT]
    str x9, [x28, #GS_FREE]
    str x23, [x0, #GW_ZWAS]
    ldr w9, [x0, #GW_REST]
    cbz w9, 0f
    mov w1, #0
    bl rest
0:  LEAVE
1:  UNLOCK
    mov x0, #1
    mov x1, #GW_SIZE
    bl _wa_calloc
    cbz x0, Loom
    mov x20, x0
    stp x28, x23, [x20, #GW_GEN]    ; and GW_ZWAS
    ldr x0, [x28, #GS_WG]
    bl _wt_new
    str x0, [x20, #GW_WT]
    mov x21, x0
    mov x0, #1                      ; zeroed: a lower dimension fills only its own layers and marks
    MOV32 x1, 2*MARKB + WORLD_H*512
    bl _wa_calloc
    cbz x0, Loom
    add x9, x0, #MARKB
    stp x0, x9, [x20, #GW_MASK]
    add x9, x9, #MARKB
    str x9, [x20, #GW_BLOCKS]
    ldr w9, [x28, #GS_DECO]
    cbz w9, 2f
    mov x0, x21
    HOOK _dc_new
    str x0, [x20, #GW_DW]
    str x0, [x21, #WT_DECO]
2:  LOCK
    mov x0, x20
    LEAVE
Loom:
    CSTR x0, "worldgen: out of memory"
    b _rt_panic

; rest(GW*, w1 1 or 0) -> GW*: its scratch memory goes back to the system, or is wanted again (_dn_rest)
rest:
    ENTER
    mov x19, x0
    mov w20, w1
    str w1, [x0, #GW_REST]
.irp o, WT_SC, WT_SCB, WT_SCC
    ldr x9, [x19, #GW_WT]
    ldr x0, [x9, #\o]
    mov w1, w20
    bl _dn_rest
.endr
    mov x0, x19
    LEAVE

; _gen_lend() -> x0 WT*, x1 what _gen_return wants back; x0 0 when there is no generator for the dimension the thread works for.
; A worker for a question outside a chunk, such as /locate (locate.s) or _sg_flush. _gen_return(x0), on the same thread and before
; that generator closes. Any thread that holds no worker. _gen_lend_of(GEN*): of that one
FN _gen_lend
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl gen_here
    ldp x29, x30, [sp], #16
    cbnz x0, _gen_lend_of
    mov x1, #0
    ret
FN _gen_lend_of
    ENTER
    mov x28, x0
    LOCK
    bl gw_take
    mov x20, x0
    UNLOCK
    ldr x0, [x20, #GW_WT]
    mov x1, x20
    LEAVE
FN _gen_return
    ENTER
    mov x19, x0
    ldr x28, [x0, #GW_GEN]
    LOCK
    mov x0, x19
    bl gw_give
    UNLOCK
    LEAVE

; gw_give(GW*), with the lock
gw_give:
    ldr x10, [x28, #GS_FREE]
    str x10, [x0, #GW_NEXT]
    str x0, [x28, #GS_FREE]
    ldr x0, [x0, #GW_ZWAS]
    b _wa_as

; done(): a chunk is finished, with the lock. The last one of those under way orders the packing.
done:
    mov x9, x28
    ldr w10, [x9, #GS_ACTIVE]
    sub w10, w10, #1
    str w10, [x9, #GS_ACTIVE]
    ldr w11, [x9, #GS_TIMER]
    ldr w12, [x9, #GS_DECO]
    cmp w10, #0
    ccmp w11, #0, #0, eq
    ccmp w12, #0, #4, eq
    b.ne 1f
    ret
1:  mov w10, #1
    str w10, [x9, #GS_TIMER]
; order_pack(): in IDLE_NS on a thread of the system that runs when little else does
order_pack:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x0, #0                      ; DISPATCH_TIME_NOW
    MOV64 x1, IDLE_NS
    bl _dispatch_time
    mov x19, x0
    mov x0, #17                     ; QOS_CLASS_UTILITY. A lower one could be left without a processor while it holds a chunk that others wait for
    mov x1, #0
    bl _dispatch_get_global_queue
    mov x1, x0
    mov x0, x19
    ldr w2, [x28, #GS_USES]         ; what it is given
    ldr w9, [x28, #GS_DIM]
    orr x2, x2, x9, lsl #32
    ADR x3, idle
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    b _dispatch_after_f

; idle(x0 GS_USES when it was ordered, the dimension above it): packs if no chunk was wanted since, else waits again
idle:
    ENTER
    mov w20, w0
    lsr x9, x0, #32
    GEN_AT x28, 9
    LOCK
    ldr x9, [x28, #GS_WG]
    cbz x9, 9f                      ; the world is closed; the next one orders its own
    ldr w9, [x28, #GS_TIMER]
    cbz w9, 9f
    ldr w9, [x28, #GS_USES]
    ldr w10, [x28, #GS_ACTIVE]
    str wzr, [x28, #GS_TIMER]
    cbnz w10, 9f                    ; whoever is the last orders again
    cmp w9, w20
    b.eq 1f
    mov w9, #1
    str w9, [x28, #GS_TIMER]
    UNLOCK
    bl order_pack
    LEAVE
1:  bl pack_all
9:  UNLOCK
    LEAVE

; _gen_pack(): packs all protos that nobody uses, as after a while without work. For tests. Main thread;
; _gen_pack_of(GEN*): any
FN _gen_pack
    RUNNING x0
    cbnz x0, _gen_pack_of
    ret
FN _gen_pack_of
    ENTER
    mov x28, x0
    LOCK
    ldr x9, [x28, #GS_WG]
    cbz x9, 1f
    bl pack_all
1:  UNLOCK
    LEAVE

; pack_all(), with the lock, which it lets go for each. Ends when a chunk is wanted.
; A proto holds 60 to 200 KB of memory, packed about 5.
pack_all:
    ENTER 16
    ldr w9, [x28, #GS_PACKING]
    cbnz w9, 9f
    mov w9, #1
    str w9, [x28, #GS_PACKING]
    add x26, x28, #GEN_SLOTS
    mov w20, #DIM*DIM
    ldr w21, [x28, #GS_USES]
0:  mov x19, x26
1:  ldrb w9, [x19, #SL_STATE]
    ldrb w10, [x19, #SL_BUSY]
    cmp w9, #SS_READY
    ccmp w10, #0, #0, eq
    b.ne 2f
    mov w9, #SS_MAKING
    strb w9, [x19, #SL_STATE]
    ldr x22, [x19, #SL_PC]
    UNLOCK
    mov x0, x22
    mov x1, sp
    bl pc_pack
    mov x23, x0
    ldr w24, [sp]
    add x1, x24, #RH_SIZE           ; pc_pack asked for the most it could be
    bl _realloc
    cmp x0, #0
    csel x23, x23, x0, eq
    mov x0, #PZ_SIZE
    bl _rt_alloc
    mov x25, x0
    mov x1, #PZ_SIZE
    bl _bzero
    ldp w9, w10, [x22, #PC_X]
    stp w9, w10, [x25, #PC_X]
    ldr w9, [x22, #PC_FLAGS]
    orr w9, w9, #PCF_PACKED
    str w9, [x25, #PC_FLAGS]
    str x23, [x25, #PZ_DATA]
    str w24, [x25, #PZ_LEN]
    mov x0, x22
    bl pc_free
    LOCK
    str x25, [x19, #SL_PC]
    strb wzr, [x19, #SL_STATE]
    ldr w9, [x28, #GS_LIVE]
    sub w9, w9, #1
    str w9, [x28, #GS_LIVE]
    add x0, x28, #GS_COND
    bl _pthread_cond_broadcast
    ldr w9, [x28, #GS_USES]
    cmp w9, w21
    b.ne 3f
2:  ldr x19, [x19, #SL_NEXT]
    cbnz x19, 1b
    add x26, x26, #SL_SIZE
    subs w20, w20, #1
    b.ne 0b
    ldr x19, [x28, #GS_FREE]        ; and the workers that wait
21: cbz x19, 3f
    ldr w9, [x19, #GW_REST]
    cbnz w9, 22f
    mov x0, x19
    mov w1, #1
    bl rest
22: ldr x19, [x19, #GW_NEXT]
    b 21b
3:  str wzr, [x28, #GS_PACKING]
    add x0, x28, #GS_COND                    ; _gen_free may wait
    bl _pthread_cond_broadcast
9:  LEAVE

; pz_open(packed proto) -> PC*, or 0: it makes no sense. Frees the packed one. Without the lock.
pz_open:
    ENTER 16
    mov x19, x0
    ldr x20, [x19, #PZ_DATA]
    ldr w21, [x20, #RH_RAW]
    str x21, [sp]
    mov x0, x21
    bl _rt_alloc
    mov x22, x0
    mov x1, sp
    add x2, x20, #RH_SIZE
    ldr w3, [x19, #PZ_LEN]
    bl _uncompress
    mov x23, #0
    cbnz w0, 1f
    ldr x9, [sp]
    cmp x9, x21
    b.ne 1f
    mov x0, x22
    mov x1, x21
    bl pc_unpack
    mov x23, x0
1:  mov x0, x22
    bl _free
    mov x0, x19
    bl pc_free
    mov x0, x23
    LEAVE

; ---------------------------------------------------------------- proto chunks

; pc_new(w0 x, w1 z) -> PC*, zeroed. Pages of air above the terrain never get memory.
pc_new:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    mov x0, #0
    MOV32 x1, PC_SIZE
    mov w2, #3                      ; PROT_READ | PROT_WRITE
    mov w3, #0x1002                 ; MAP_PRIVATE | MAP_ANON
    mov w4, #-1
    mov x5, #0
    bl _mmap
    cmn x0, #1
    b.eq Loom
    ldp w9, w10, [sp, #16]
    stp w9, w10, [x0, #PC_X]
    ldr x9, [x28, #GS_WG]
    ldp w10, w11, [x9, #WG_DMINY]
    stp w10, w11, [x0, #PC_MINY]
    ldp x29, x30, [sp], #32
    ret

; pc_free(PC*, also a packed one)
pc_free:
    ENTER
    mov x19, x0
    ldr w9, [x19, #PC_FLAGS]
    tbz w9, #31, 0f
    ldr x0, [x19, #PZ_DATA]
    bl _free
    mov x0, x19
    bl _free
    LEAVE
0:
.irp list, PC_BE, PC_ENT
    ldr x20, [x19, #\list]
1:  cbz x20, 2f
    mov x0, x20
    ldr x20, [x20, #PX_NEXT]
    bl _free
    b 1b
2:
.endr
    ldr x0, [x19, #PC_BTICKS]
    bl _free
    ldr x0, [x19, #PC_FTICKS]
    bl _free
    mov x0, x19
    MOV32 x1, PC_SIZE
    bl _munmap
    LEAVE

.set NV_PTR, 0                  ; a value of nbt.s
.set NV_END, 8
.set NV_COUNT, 20
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set NV_SIZE, 48
.set NI_SIZE, 32

; pc_resume(PC*, nbt, length): what an unfinished chunk of a save holds besides its blocks: the marks, ticks, block entities and
; entities (vanillagen.rs restore_proto). The structures that reach into it are found again by structure.s.
.set RS_ROOT, 0
.set RS_LIST, 48
.set RS_V, 96
.set RS_W, 144
.set RS_IT, 192
.set RS_IT2, 224
.set RS_NAME, 256
.set RS_NAMECAP, 256
pc_resume:
    ENTER RS_NAME+RS_NAMECAP
    mov x19, x0
    mov x0, sp
    bl _nbtr_root
    cbz w0, 9f
    ; marks: a list for each section, of shorts x | y << 4 | z << 8
    mov x20, #PC_MARKS
    add x20, x19, x20
    add x0, sp, #RS_LIST
    mov x1, sp
    CSTR x2, "PostProcessing"
    bl _nbtr_get
    cbz w0, 3f
    add x0, sp, #RS_IT
    add x1, sp, #RS_LIST
    bl _nbtr_iter
    mov w21, #0                     ; layer
1:  ldr w9, [x19, #PC_HEIGHT]
    cmp w21, w9
    b.hs 3f
    add x0, sp, #RS_IT
    add x1, sp, #RS_V
    bl _nbtr_next
    cbz w0, 3f
    add x0, sp, #RS_IT2
    add x1, sp, #RS_V
    bl _nbtr_iter
2:  add x0, sp, #RS_IT2
    add x1, sp, #RS_W
    bl _nbtr_next
    cbz w0, 21f
    add x0, sp, #RS_W
    bl _nbtr_int
    ubfx w9, w0, #4, #4             ; y
    ubfx w10, w0, #8, #4            ; z
    and w0, w0, #15
    add w9, w9, w21
    orr w0, w0, w10, lsl #4
    orr w0, w0, w9, lsl #8
    lsr w9, w0, #3
    and w10, w0, #7
    mov w11, #1
    lsl w11, w11, w10
    ldrb w12, [x20, w9, uxtw]
    orr w12, w12, w11
    strb w12, [x20, w9, uxtw]
    b 2b
21: add w21, w21, #16
    b 1b
3:
    ; ticks
.irp key, block_ticks, fluid_ticks
.ifc \key, block_ticks
    mov w22, #PC_BTICKS
.else
    mov w22, #PC_FTICKS
.endif
    add x22, x19, x22
    add x0, sp, #RS_LIST
    mov x1, sp
    CSTR x2, "\key"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 5f
    ldr w23, [sp, #RS_LIST+NV_COUNT]
    cbz w23, 5f
    mov w9, #TICK_SIZE
    umull x0, w23, w9
    bl _rt_alloc
    str x0, [x22]
    mov x24, x0
    add x0, sp, #RS_IT
    add x1, sp, #RS_LIST
    bl _nbtr_iter
    mov w25, #0
4:  add x0, sp, #RS_IT
    add x1, sp, #RS_V
    bl _nbtr_next
    cbz w0, 41f
.irp f, x, y, z, t, p
    add x0, sp, #RS_W
    add x1, sp, #RS_V
    CSTR x2, "\f"
    bl _nbtr_get
    mov x9, #0
    cbz w0, 42f
    add x0, sp, #RS_W
    bl _nbtr_int
    mov x9, x0
42:
.ifc \f, x
    str w9, [x24, #TICK_X]
.endif
.ifc \f, y
    str w9, [x24, #TICK_Y]
.endif
.ifc \f, z
    str w9, [x24, #TICK_Z]
.endif
.ifc \f, t
    str w9, [x24, #TICK_DELAY]
.endif
.ifc \f, p
    str w9, [x24, #TICK_PRIO]
.endif
.endr
    add x0, sp, #RS_W
    add x1, sp, #RS_V
    CSTR x2, "i"
    bl _nbtr_get
    cbz w0, 4b
    add x0, sp, #RS_W
    add x1, sp, #RS_NAME
    mov w2, #RS_NAMECAP
    bl _nbtr_str
    tbnz w0, #31, 4b
    add x0, sp, #RS_NAME
    bl _st_find
    tbnz w0, #31, 4b
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
.ifc \key, fluid_ticks
    ldrb w9, [x0, #ST_FLUID]
    cbz w9, 4b
.endif
    str w9, [x24, #TICK_KIND]
    add x24, x24, #TICK_SIZE
    add w25, w25, #1
    b 4b
41: stp w25, w23, [x22, #8]
5:
.endr
    ; block entities and entities. Those of blocks go without their place, which PX has.
.irp key, block_entities, entities
.ifc \key, block_entities
    add x22, x19, #PC_BE
.else
    add x22, x19, #PC_ENT
.endif
    add x0, sp, #RS_LIST
    mov x1, sp
    CSTR x2, "\key"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 8f
    add x0, sp, #RS_IT
    add x1, sp, #RS_LIST
    bl _nbtr_iter
6:  add x0, sp, #RS_IT
    add x1, sp, #RS_V
    bl _nbtr_next
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    ldp x9, x10, [sp, #RS_V+NV_PTR]
    sub x0, x10, x9
    add x0, x0, #PX_SIZE
    bl _rt_alloc
    mov x23, x0
    stp xzr, xzr, [x23]
    stp xzr, xzr, [x23, #16]
    add x24, x23, #PX_SIZE
    str x24, [x23, #PX_DATA]
.ifc \key, block_entities
    add x0, sp, #RS_IT2
    add x1, sp, #RS_V
    bl _nbtr_iter
7:  add x0, sp, #RS_IT2
    add x1, sp, #RS_W
    bl _nbtr_next
    cbz w0, 72f
    ldr w9, [sp, #RS_W+NV_KEYLEN]
    ldr x25, [sp, #RS_W+NV_KEY]
    cmp w9, #1
    b.ne 71f
    ldrb w26, [x25]
    sub w26, w26, #'x'
    cmp w26, #3
    b.hs 71f
    add x0, sp, #RS_W
    bl _nbtr_int
    add x9, x23, #PX_X
    str w0, [x9, w26, uxtw #2]
    b 7b
71: sub x1, x25, #3                 ; the whole entry: type, u16 length, key, payload
    ldr x26, [sp, #RS_W+NV_END]
    sub x26, x26, x1
    mov x0, x24
    mov x2, x26
    bl _memcpy
    add x24, x24, x26
    b 7b
72: strb wzr, [x24], #1
.else
    ldp x1, x10, [sp, #RS_V+NV_PTR]
    sub x2, x10, x1
    mov x0, x24
    add x24, x24, x2
    bl _memcpy
.endif
    add x9, x23, #PX_SIZE
    sub x9, x24, x9
    str x9, [x23, #PX_LEN]
    str x23, [x22]
    mov x22, x23                    ; PX_NEXT is its first field
    b 6b
8:
.endr
9:  LEAVE

; pc_make(GW*, w1 x, w2 z, w3 finished before) -> PC*: the chunk from the save as a full proto, or new terrain
pc_make:
    ENTER 16
    mov x22, x0
    mov w20, w1
    mov w21, w2
    mov w23, w3
    mov w0, w20
    mov w1, w21
    bl pc_fetch
    cbz x0, 0f
    LEAVE
0:  mov x24, #0
    cbnz w23, 10f                   ; its save can be under way: the long question waits for it
    mov w0, w20
    mov w1, w21
    HOOK _save_absent
    cbnz w0, 1f
10: mov w0, w20
    mov w1, w21
    bl _chunk_new
    mov x24, x0
    MARK_DIM x24
    HOOK _save_load_chunk
    cmp w0, #1
    b.eq 11f
    cbnz w0, 1f
    mov x0, x24                     ; an unfinished chunk that another program left there?
    mov x1, sp
    HOOK _save_load_proto
    cbz w0, 1f
    cmp w0, #2
    mov w9, #PCF_DECORATED
    csel w27, w9, wzr, eq
    mov w0, w20
    mov w1, w21
    bl pc_new
    mov x19, x0
    str w27, [x19, #PC_FLAGS]
    ldp x1, x2, [sp]
    bl pc_resume
    ldr x0, [sp]
    bl _free
    b 12f
11:
    ; A finished chunk. The biomes around it are those of the generator.
    mov w0, w20
    mov w1, w21
    bl pc_new
    mov x19, x0
    mov w9, #PCF_FULL
    str w9, [x19, #PC_FLAGS]
12: add x0, x19, #PC_BLOCKS
    add x1, x24, #CH_BLOCKS
    ldr w9, [x28, #GS_SHIFT]
    add x1, x1, x9
    ldr w2, [x19, #PC_HEIGHT]
    bl copy_blocks
    mov x25, x0
    ldr x0, [x22, #GW_WT]
    stp w20, w21, [x0, #WT_CX]
    str wzr, [x0, #WT_READY]
    bl _cm_begin
    b 2f
1:  ldr x0, [x22, #GW_WT]
    mov w1, w20
    mov w2, w21
    HOOK _sg_begin
    ldr x0, [x22, #GW_WT]
    mov w1, w20
    mov w2, w21
    ldr x3, [x22, #GW_BLOCKS]
    ldp x5, x4, [x22, #GW_MASK]
    bl _wg_chunk
    mov w0, w20
    mov w1, w21
    bl pc_new
    mov x19, x0
    cmp w23, #0
    mov w9, #PCF_FULL
    csel w9, w9, wzr, ne
    str w9, [x19, #PC_FLAGS]
    add x0, x19, #PC_BLOCKS
    ldr x1, [x22, #GW_BLOCKS]
    ldr w2, [x19, #PC_HEIGHT]
    bl copy_blocks
    mov x25, x0
    mov x0, #PC_MARKS
    add x0, x19, x0
    ldr x1, [x22, #GW_MARKS]
    mov x2, #MARKB
    bl _memcpy
2:  mov x0, x24
    bl _chunk_free
    mov x0, x19
    mov x4, x25
    bl prime
    ; biomes: the grid of climate.s has the same layout
    ldr x0, [x22, #GW_WT]
    add x1, x19, #PC_QUARTS
    bl _cm_quarts
    add x9, x19, #PC_QUARTS
    add x10, x19, #PC_BIOSET
    ldr w11, [x19, #PC_HEIGHT]
    lsr w11, w11, #2
    mov w12, #1                     ; x of the quarter column
3:  mov w13, #1
4:  mov w14, #6
    madd w14, w12, w14, w13
    mul w14, w14, w11
    add x14, x9, w14, uxtw #1
    mov w15, w11
5:  ldrh w16, [x14], #2
    lsr w17, w16, #6
    mov x0, #1
    lsl x0, x0, x16
    ldr x1, [x10, w17, uxtw #3]
    orr x1, x1, x0
    str x1, [x10, w17, uxtw #3]
    subs w15, w15, #1
    b.ne 5b
    add w13, w13, #1
    cmp w13, #5
    b.ne 4b
    add w12, w12, #1
    cmp w12, #5
    b.ne 3b
    ldr x0, [x22, #GW_WT]
    add x1, x19, #PC_MAPS + PH_SURFACE*512
    add x2, x19, #PC_TINT & 0xfff000, lsl #0
    add x2, x2, #PC_TINT & 0xfff
    bl tint
    mov x0, x19
    LEAVE

; _gen_proto(w0 x, w1 z) -> PC*: one proto chunk outside the store, for tests. Never freed.
FN _gen_proto
    ENTER
    mov w20, w0
    mov w21, w1
    RUNNING x28
    LOCK
    bl gw_take
    mov x22, x0
    UNLOCK
    mov x0, x22
    mov w1, w20
    mov w2, w21
    mov w3, #0
    bl pc_make
    mov x20, x0
    LOCK
    mov x0, x22
    bl gw_give
    UNLOCK
    mov x0, x20
    LEAVE

; copy_blocks(u16 *to, const u16 *from, w2 layers) -> x0 bytes copied: up to the highest that is not air; the rest of `to` is
; zero. Nobody should read that either: a page takes memory from its first read on.
copy_blocks:
    lsl x2, x2, #9
1:  add x9, x1, x2
    ldp q0, q1, [x9, #-32]
    orr v0.16b, v0.16b, v1.16b
    umaxv s0, v0.4s
    fmov w9, s0
    cbnz w9, 2f
    subs x2, x2, #32
    b.ne 1b
    mov x0, #0
    ret
2:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x2, [sp, #16]
    bl _memcpy
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; prime(PC*, x4 bytes of PC_BLOCKS above which there is air): all six heightmaps from the blocks
prime:
    add x1, x0, #PC_BLOCKS
    ldp w2, w3, [x0, #PC_MINY]
    add x4, x4, #511
    lsr x4, x4, #9                  ; layers to look at
    add x5, x0, #PC_MAPS
    ADR x6, opaque
    mov w7, #0                      ; column
3:  mov w8, #63                     ; maps without a value
    mov w9, w4
    add x10, x1, x4, lsl #9
    add x10, x10, w7, uxtw #1
4:  cbz w9, 6f
    sub x10, x10, #512
    ldrh w11, [x10]
    ldrb w11, [x6, w11, uxtw]
    ands w11, w11, w8
    b.eq 5f
    bic w8, w8, w11
    add w12, w2, w9
7:  rbit w13, w11
    clz w13, w13
    add w14, w7, w13, lsl #8
    strh w12, [x5, w14, uxtw #1]
    sub w13, w11, #1
    ands w11, w11, w13
    b.ne 7b
    cbz w8, 8f
5:  sub w9, w9, #1
    b 4b
6:  rbit w13, w8                    ; nothing down to the bottom
    clz w13, w13
    add w14, w7, w13, lsl #8
    strh w2, [x5, w14, uxtw #1]
    sub w13, w8, #1
    ands w8, w8, w13
    b.ne 6b
8:  add w7, w7, #1
    cmp w7, #256
    b.ne 3b
    ret

; outside(chunk*): air in the layers above and below the dimension. A new chunk has it already, one that a damaged save
; began to fill may not; so it reads first, and pages nobody has touched stay without memory. Leaf.
outside:
    ldr w10, [x28, #GS_SHIFT]
    ldr x9, [x28, #GS_WG]
    ldr w11, [x9, #WG_DHEIGHT]
    add x9, x0, #CH_BLOCKS
    add x11, x10, x11, lsl #9       ; first byte above
    MOV32 x12, WORLD_H*512
    mov x13, #0
1:  cmp x13, x10
    csel x13, x13, x11, ne          ; over the dimension's own
    cmp x13, x12
    b.hs 3f
    add x14, x9, x13
    ldp q0, q1, [x14]
    orr v0.16b, v0.16b, v1.16b
    umaxv s0, v0.4s
    fmov w15, s0
    cbz w15, 2f
    stp xzr, xzr, [x14]
    stp xzr, xzr, [x14, #16]
2:  add x13, x13, #32
    b 1b
3:  ret

; hollow(chunk*): a section with nothing but kinds of air in it is one of plain air, also where a carver left cave air. So Horizon
; reads and saves it (terrain.rs, non_air). Leaf.
hollow:
    ADR x9, airs
    ldp w10, w11, [x9]              ; cave air, void air
    dup v4.8h, w10
    dup v5.8h, w11
    add x0, x0, #CH_BLOCKS
    mov w12, #WORLD_H/16
1:  mov x13, x0
    mov w14, #8192/32
    movi v6.16b, #0                 ; anything but zero
2:  ldp q0, q1, [x13], #32
    orr v6.16b, v6.16b, v0.16b
    orr v6.16b, v6.16b, v1.16b
    cmeq v2.8h, v0.8h, #0
    cmeq v3.8h, v1.8h, #0
    cmeq v16.8h, v0.8h, v4.8h
    cmeq v17.8h, v1.8h, v4.8h
    cmeq v18.8h, v0.8h, v5.8h
    cmeq v19.8h, v1.8h, v5.8h
    orr v2.16b, v2.16b, v16.16b
    orr v3.16b, v3.16b, v17.16b
    orr v2.16b, v2.16b, v18.16b
    orr v3.16b, v3.16b, v19.16b
    and v2.16b, v2.16b, v3.16b
    uminv b2, v2.16b
    fmov w15, s2
    cbz w15, 4f                     ; a block
    subs w14, w14, #1
    b.ne 2b
    umaxv s6, v6.4s
    fmov w15, s6
    cbz w15, 4f                     ; plain already
    mov w14, #8192/32
    mov x13, x0
3:  stp xzr, xzr, [x13], #16
    stp xzr, xzr, [x13], #16
    subs w14, w14, #1
    b.ne 3b
4:  add x0, x0, #8192
    subs w12, w12, #1
    b.ne 1b
    ret

; tint(WT*, const i16 *heights, u8 *out): CH_BIOME of the worker's chunk, the biome at that height of each column
tint:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    ldp w22, w23, [x19, #WT_CX]
    lsl w22, w22, #4
    lsl w23, w23, #4
    mov w24, #0
1:  mov x0, x19
    and w9, w24, #15
    add w1, w22, w9
    ldrsh w2, [x20], #2
    add w3, w23, w24, lsr #4
    bl _cl_at
    add w0, w0, #BIOME_BASE
    strb w0, [x21], #1
    add w24, w24, #1
    cmp w24, #256
    b.ne 1b
    LEAVE

; finish(chunk*, PC*): the chunk from its proto
finish:
    ENTER
    mov x19, x0
    mov x20, x1
    add x0, x19, #CH_BLOCKS
    ldr w9, [x28, #GS_SHIFT]
    add x0, x0, x9
    add x1, x20, #PC_BLOCKS
    ldr w2, [x20, #PC_HEIGHT]
    lsl x2, x2, #9
    bl _chunk_copy
    mov x0, x19
    bl outside
    mov x0, x19
    bl hollow
    MOV32 x9, PC_TINT
    add x9, x20, x9
    add x10, x19, #CH_BIOME
    mov w11, #4
1:  ldp q0, q1, [x9], #32
    ldp q2, q3, [x9], #32
    stp q0, q1, [x10], #32
    stp q2, q3, [x10], #32
    subs w11, w11, #1
    b.ne 1b
    mov x0, x19
    bl _chunk_rescan
    mov x0, x19
    mov x1, x20
    mov x2, #PC_MARKS
    add x2, x20, x2
    bl extras
    LEAVE

; extras(chunk*, PC* or 0, const u8 *marks): CH_SIDE, what the game takes in once the chunk is in the map
; (_save_adopt): block entities, the ticks features asked for, and the marked blocks as "PostProcessing". Those are updated
; when the chunk is lit and its neighbours are there (_save_post in save.s; LevelChunk.postProcessGeneration): a fluid ticks, any
; other block takes the shape its neighbours give it.
; Entities are in a list "entities", which _save_adopt hands to _ew_born. _sg_chunk (structure.s) adds what is
; missing of block entities, and the chunk's structures.
extras:
    ENTER 32+128                    ; [sp] NW, [sp,#32] the marks of one word
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x0, sp
    bl _nbtw_init
    ldr x9, [x19, #CH_SIDE]
    cbnz x9, 9f
    mov w22, #0                     ; ticks for fluids, for blocks
    mov w23, #0
    mov x25, #0                     ; any marks?
    mov w24, #0
1:  ldr x9, [x21, x24, lsl #3]
    orr x25, x25, x9
    add w24, w24, #1
    cmp w24, #MARKB/8
    b.ne 1b
    mov x27, #0                     ; block entities, entities
    mov x26, #0
    cbz x20, 4f
    ldp w9, w10, [x20, #PC_NBT]
    ldr w10, [x20, #PC_NFT]
    add w22, w22, w10
    add w23, w23, w9
    ldp x26, x27, [x20, #PC_BE]
4:  orr w9, w22, w23
    orr x9, x9, x26
    orr x9, x9, x27
    orr x9, x9, x25
    cbz x9, 9f
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x26
    CSTR x1, "block_entities"
    mov w2, #1
    bl px_list
    mov x0, x27
    CSTR x1, "entities"
    mov w2, #0
    bl px_list
    cbz x25, 40f
    bl post_list
40: mov w28, #0                     ; 1 for blocks
5:  mov x0, sp
    CSTR x1, "fluid_ticks"
    CSTR x9, "block_ticks"
    cmp w28, #0
    csel x1, x1, x9, eq
    mov w2, #TAG_COMPOUND
    csel w3, w22, w23, eq
    cbz w3, 8f
    bl _nbtw_list
    cbz x20, 8f
    cmp w28, #0
    ldr x24, [x20, #PC_BTICKS]
    ldr x9, [x20, #PC_FTICKS]
    csel x24, x9, x24, eq
    ldr w25, [x20, #PC_NBT]
    ldr w9, [x20, #PC_NFT]
    csel w25, w9, w25, eq
72: cbz w25, 8f
    ldp w2, w3, [x24, #TICK_X]
    ldp w4, w0, [x24, #TICK_Z]
    ldp w5, w6, [x24, #TICK_DELAY]
    bl put_tick
    add x24, x24, #TICK_SIZE
    sub w25, w25, #1
    b 72b
8:  add w28, w28, #1
    cmp w28, #2
    b.ne 5b
    mov x0, sp
    bl _nbtw_end
    ldr x20, [sp, #NW_LEN]
    add x0, x20, #8
    bl _rt_alloc
    str x0, [x19, #CH_SIDE]
    str x20, [x0], #8
    ldr x1, [sp, #NW_BUF]
    mov x2, x20
    bl _memcpy
    mov x0, sp
    bl _nbtw_free
9:  LEAVE

; post_list(x19 chunk*, x21 its marks): "PostProcessing" into the writer of extras, whose stack pointer is this one's caller's. A list for
; each section of the dimension from its lowest up, with shorts x | y << 4 | z << 8, as in Minecraft's files
post_list:
    mov x9, sp
    ENTER
    mov x20, x9
    ldr x9, [x28, #GS_WG]
    ldr w9, [x9, #WG_DHEIGHT]
    lsr w22, w9, #4
    mov x0, x20
    CSTR x1, "PostProcessing"
    mov w2, #TAG_LIST
    mov w3, w22
    bl _nbtw_list
    mov w23, #0                     ; section
1:  add x24, x21, x23, lsl #9       ; its marks, 512 bytes
    mov w25, #0                     ; how many
    mov w9, #0
2:  ldr d0, [x24, x9]
    cnt v0.8b, v0.8b
    addv b0, v0.8b
    fmov w10, s0
    add w25, w25, w10
    add w9, w9, #8
    cmp w9, #512
    b.ne 2b
    cmp w25, #0
    mov w9, #TAG_SHORT
    csel w9, wzr, w9, eq
    strb w9, [x20, #32]
    rev w9, w25
    str w9, [x20, #33]
    mov x0, x20
    add x1, x20, #32
    mov x2, #5
    bl _nbtw_raw
    cbz w25, 7f
    mov w26, #0                     ; word
4:  ldr x9, [x24, x26, lsl #3]
    cbz x9, 6f
    add x10, x20, #32
5:  rbit x11, x9
    clz x11, x11
    sub x12, x9, #1
    and x9, x9, x12
    add w11, w11, w26, lsl #6       ; y << 8 | z << 4 | x
    and w12, w11, #15
    lsr w13, w11, #8
    orr w12, w12, w13, lsl #4
    ubfx w13, w11, #4, #4
    orr w12, w12, w13, lsl #8
    rev16 w12, w12
    strh w12, [x10], #2
    cbnz x9, 5b
    mov x0, x20
    add x1, x20, #32
    sub x2, x10, x1
    bl _nbtw_raw
6:  add w26, w26, #1
    cmp w26, #64
    b.ne 4b
7:  add w23, w23, #1
    cmp w23, w22
    b.ne 1b
    LEAVE

; put_tick(w0 block or 1 water 2 lava, w2 x, w3 y, w4 z, w5 delay, w6 priority, w28 = 1 for blocks): into the writer of
; extras, whose stack pointer is in the frame above
put_tick:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp w2, w3, [sp, #16]
    stp w4, w5, [sp, #24]
    str w6, [sp, #32]
    str w0, [sp, #36]
    stp x20, x21, [sp, #48]
    add x20, sp, #64
    cbnz w28, 1f
    CSTR x2, "minecraft:water"
    CSTR x9, "minecraft:lava"
    cmp w0, #1
    csel x2, x2, x9, eq
    b 2f
1:  mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    ldr w9, [sp, #36]
    add x9, x0, x9, lsl #6          ; BK_SIZE
    ldr w0, [x9, #BK_NAME]
    bl _pack_str
    mov x2, x0
2:  mov x0, x20
    CSTR x1, "i"
    bl _nbtw_string
.irp f, x, y, z, t, p
    mov x0, x20
    CSTR x1, "\f"
.ifc \f, x
    ldrsw x2, [sp, #16]
.endif
.ifc \f, y
    ldrsw x2, [sp, #20]
.endif
.ifc \f, z
    ldrsw x2, [sp, #24]
.endif
.ifc \f, t
    ldrsw x2, [sp, #28]
.endif
.ifc \f, p
    ldrsw x2, [sp, #32]
.endif
    bl _nbtw_int
.endr
    mov x0, x20
    bl _nbtw_end
    ldp x20, x21, [sp, #48]
    ldp x29, x30, [sp], #64
    ret

; px_list(x0 PX*, x1 name, w2 1: each gets its position): a list of compounds into the writer of extras, if there are any
px_list:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x20, x21, [sp, #16]
    str x22, [sp, #32]
    add x20, sp, #48
    mov x21, x0
    mov w22, w2
    mov w3, #0
1:  cbz x0, 2f
    add w3, w3, #1
    ldr x0, [x0, #PX_NEXT]
    b 1b
2:  cbz w3, 4f
    mov x0, x20
    mov w2, #TAG_COMPOUND
    bl _nbtw_list
3:  cbz w22, 31f
.irp f, x, y, z
    mov x0, x20
    CSTR x1, "\f"
.ifc \f, x
    ldrsw x2, [x21, #PX_X]
.endif
.ifc \f, y
    ldrsw x2, [x21, #PX_Y]
.endif
.ifc \f, z
    ldrsw x2, [x21, #PX_Z]
.endif
    bl _nbtw_int
.endr
31: mov x0, x20
    ldp x2, x1, [x21, #PX_LEN]      ; and PX_DATA
    bl _nbtw_raw
    ldr x21, [x21, #PX_NEXT]
    cbnz x21, 3b
4:  ldp x20, x21, [sp, #16]
    ldr x22, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; ---------------------------------------------------------------- the file of unfinished protos
; A proto that holds blocks of a decoration cannot be made again alone: its neighbours, whose trees reach into it, may be
; finished. Horizon keeps such chunks in the save. So do we, in a file of our own beside the regions, because the save
; format's unfinished chunks are not for the game to load. Any thread writes them, one per chunk it is asked for.

; _gen_store(cstr path) -> 0, or -1 when the file cannot be used; then such protos are lost when the player leaves them.
; Main thread, after _gen_init and before _gen_center. A new world: remove the file first. _gen_store_of(GEN*, x1 path)
FN _gen_store
    mov x1, x0
    RUNNING x0
    cbnz x0, _gen_store_of
    mov w0, #-1
    ret
FN _gen_store_of
    ENTER 128
    mov x28, x0
    mov x20, x1
    mov x0, x1
    mov w1, #0x202                  ; O_RDWR | O_CREAT
    mov x9, #0644
    str x9, [sp]
    bl _open
    tbnz w0, #31, 8f
    mov w21, w0
    mov x22, #0                     ; read the headers one after the other
1:  mov w0, w21
    add x1, sp, #16
    mov x2, #RH_SIZE
    mov x3, x22
    bl _pread
    cmp x0, #RH_SIZE
    b.ne 5f
    ldr w9, [sp, #16+RH_MAGIC]
    ldr w23, [sp, #16+RH_ROOM]
    add x23, x23, #RH_SIZE
    ldp w0, w1, [sp, #16+RH_X]
    MOV32 w10, RMAGIC
    cmp w9, w10
    b.eq 4f
    MOV32 w10, RDEAD
    cmp w9, w10
    b.ne 5f                         ; a tail that was never finished
    mov w0, #NOBODY
    mov w1, #NOBODY
4:  mov x2, x22
    ldr w3, [sp, #16+RH_ROOM]
    bl rec_add
    add x22, x22, x23
    b 1b
5:  ; behind the last record there may be rubbish; the next one overwrites it
    str x22, [x28, #GS_END]
    mov w0, w21
    mov x1, x22
    bl _ftruncate
    add w9, w21, #1
    str w9, [x28, #GS_FD]
    mov w0, #0
    LEAVE
8:  mov w0, #-1
    LEAVE

; rec_add(w0 x, w1 z, x2 at, w3 room): with the lock or alone
rec_add:
    ENTER 32
    stp w0, w1, [sp]
    stp x2, x3, [sp, #8]
    ldp w20, w21, [x28, #GS_NREC]
    cmp w20, w21
    b.lo 1f
    add w21, w21, w21
    add w21, w21, #256
    ldr x0, [x28, #GS_RECS]
    mov w9, #RX_SIZE
    umull x1, w21, w9
    bl _realloc
    cbz x0, Loom
    str x0, [x28, #GS_RECS]
    str w21, [x28, #GS_CAPREC]
1:  ldr x0, [x28, #GS_RECS]
    mov w9, #RX_SIZE
    umaddl x0, w20, w9, x0
    ldp x9, x10, [sp]
    stp x9, x10, [x0]
    ldr w9, [sp, #16]
    str w9, [x0, #RX_ROOM]
    add w20, w20, #1
    str w20, [x28, #GS_NREC]
    LEAVE

; rec_find(w0 x, w1 z) -> x0 RX* or 0. With the lock. Leaf.
rec_find:
    mov w0, w0
    orr x3, x0, x1, lsl #32
    ldr x0, [x28, #GS_RECS]
    ldr w1, [x28, #GS_NREC]
1:  cbz w1, 2f
    ldr x2, [x0], #RX_SIZE
    sub w1, w1, #1
    cmp x2, x3
    b.ne 1b
    sub x0, x0, #RX_SIZE
    ret
2:  mov x0, #0
    ret

; rec_kill(RX*): the record is free for another chunk. With the lock.
rec_kill:
    ENTER 16
    mov w9, #NOBODY
    stp w9, w9, [x0, #RX_X]
    ldr x3, [x0, #RX_AT]
    MOV32 w9, RDEAD
    str w9, [sp]
    ldr w0, [x28, #GS_FD]
    sub w0, w0, #1
    mov x1, sp
    mov x2, #4
    bl _pwrite
    LEAVE

; rec_free(w0 bytes) -> x0 RX* of a free record with room for them, or 0. With the lock. Leaf.
rec_free:
    ldr x10, [x28, #GS_RECS]
    ldr w9, [x28, #GS_NREC]
    MOV64 x12, 0x7fffffff7fffffff
1:  cbz w9, 2f
    ldr x11, [x10]
    ldr w13, [x10, #RX_ROOM]
    cmp x11, x12
    ccmp w13, w0, #0, eq
    b.hs 3f
    add x10, x10, #RX_SIZE
    sub w9, w9, #1
    b 1b
2:  mov x10, #0
3:  mov x0, x10
    ret

; pc_keep(PC*): a proto leaves the store. With the lock. It waits for the file, or goes at once if there is none.
pc_keep:
    mov x9, x28
    ldr w10, [x9, #GS_FD]
    cbz w10, 1f
    ldr x10, [x9, #GS_FLUSH]
    str x10, [x0, #PC_LINK]
    str x0, [x9, #GS_FLUSH]
    ret
1:  ldr w10, [x9, #GS_LOST]
    add w10, w10, #1
    str w10, [x9, #GS_LOST]
    b pc_free

; flush_one(x28 = GEN*) -> w0 1 if a proto was written, 0 if none waits. With the lock, which it lets go meanwhile.
flush_one:
    ENTER 16
    ldr x19, [x28, #GS_FLUSH]
1:  cbz x19, 8f
    ldr w9, [x19, #PC_WRITING]
    cbz w9, 2f
    ldr x19, [x19, #PC_LINK]
    b 1b
2:  mov w9, #1
    str w9, [x19, #PC_WRITING]
    UNLOCK
    ldr w9, [x19, #PC_FLAGS]
    tbz w9, #31, 20f
    ldr w9, [x19, #PZ_LEN]          ; packed already
    str w9, [sp]
    ldr x0, [x19, #PZ_DATA]
    str xzr, [x19, #PZ_DATA]
    b 201f
20: mov x0, x19
    mov x1, sp
    bl pc_pack                      ; [sp] length of the data
201:
    mov x20, x0
    ldr w21, [sp]
    LOCK
    ldp w0, w1, [x19, #PC_X]
    bl rec_find
    mov x22, x0
    cbz x0, 3f
    ldr w9, [x22, #RX_ROOM]
    cmp w21, w9
    b.hi 21f
    str w9, [x20, #RH_ROOM]         ; it fits where the last one was
    ldr x23, [x22, #RX_AT]
    b 4f
21: bl rec_kill
3:  mov w0, w21
    bl rec_free
    cbz x0, 31f
    ldp w9, w10, [x19, #PC_X]
    stp w9, w10, [x0, #RX_X]
    ldr x23, [x0, #RX_AT]
    ldr w9, [x0, #RX_ROOM]
    str w9, [x20, #RH_ROOM]
    b 4f
31: ldr x23, [x28, #GS_END]
    add w9, w21, w21, lsr #3        ; some room to grow
    str w9, [x20, #RH_ROOM]
    add x10, x23, x9
    add x10, x10, #RH_SIZE
    str x10, [x28, #GS_END]
    ldp w0, w1, [x19, #PC_X]
    mov x2, x23
    mov w3, w9
    bl rec_add
4:  ldr w24, [x28, #GS_FD]
    ldr w9, [x28, #GS_WROTE]
    add w9, w9, #1
    str w9, [x28, #GS_WROTE]
    UNLOCK
    sub w0, w24, #1
    mov x1, x20
    add x22, x21, #RH_SIZE
    mov x2, x22
    mov x3, x23
    bl _pwrite
    mov x21, x0
    mov x0, x20
    bl _free
    LOCK
    cmp x21, x22
    b.eq 5f
    ldp w0, w1, [x19, #PC_X]        ; the disk is full: it will be made again
    bl rec_find
    cbz x0, 5f
    bl rec_kill
    ldr w9, [x28, #GS_LOST]
    add w9, w9, #1
    str w9, [x28, #GS_LOST]
5:  add x9, x28, #GS_FLUSH          ; out of the list
6:  ldr x10, [x9]
    cmp x10, x19
    add x11, x10, #PC_LINK
    csel x9, x9, x11, eq
    b.ne 6b
    ldr x10, [x19, #PC_LINK]
    str x10, [x9]
    mov x0, x19
    bl pc_free
    add x0, x28, #GS_COND
    bl _pthread_cond_broadcast
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; pc_pack(PC*, u32 *len) -> malloc'd {RH, data}, all but RH_ROOM filled in
pc_pack:
    ENTER 16
    mov x19, x0
    mov x20, x1
    ; {blocks, used bytes, the header, block entities, entities, ticks}
    mov x21, #PC_BLOCKS
    ldr w9, [x19, #PC_NBT]
    ldr w10, [x19, #PC_NFT]
    add w9, w9, w10
    mov w10, #TICK_SIZE
    umull x9, w9, w10
    add x21, x21, x9
    add x21, x21, #16
.irp list, PC_BE, PC_ENT
    ldr x9, [x19, #\list]
1:  cbz x9, 2f
    ldr x10, [x9, #PX_LEN]
    add x21, x21, x10
    add x21, x21, #PX_SIZE
    ldr x9, [x9, #PX_NEXT]
    b 1b
2:
.endr
    MOV32 x22, WORLD_H*512          ; bytes of blocks
    add x9, x19, #PC_BLOCKS
3:  add x10, x9, x22
    ldp x11, x12, [x10, #-16]
    orr x11, x11, x12
    cbnz x11, 4f
    subs x22, x22, #16
    b.ne 3b
4:  add x21, x21, x22
    mov x0, x21
    bl _rt_alloc
    mov x23, x0
    mov x1, x19
    mov x2, #PC_BLOCKS
    add x2, x2, x22
    bl _memcpy
    mov x9, #PC_BLOCKS
    add x24, x23, x9
    add x24, x24, x22
    str w22, [x23, #PC_WRITING]     ; its place holds the bytes of blocks
    ldr w2, [x19, #PC_NBT]
    mov w9, #TICK_SIZE
    umull x25, w2, w9
    mov x0, x24
    ldr x1, [x19, #PC_BTICKS]
    mov x2, x25
    cbz x2, 5f
    bl _memcpy
5:  add x24, x24, x25
    ldr w2, [x19, #PC_NFT]
    mov w9, #TICK_SIZE
    umull x25, w2, w9
    mov x0, x24
    ldr x1, [x19, #PC_FTICKS]
    mov x2, x25
    cbz x2, 6f
    bl _memcpy
6:  add x24, x24, x25
.irp list, PC_BE, PC_ENT
    ldr x26, [x19, #\list]
1:  cbz x26, 2f
    mov x0, x24
    mov x1, x26
    mov x2, #PX_SIZE
    bl _memcpy
    mov x9, #1                      ; there is one
    str x9, [x24, #PX_NEXT]
    str xzr, [x24, #PX_DATA]
    add x24, x24, #PX_SIZE
    ldr x25, [x26, #PX_LEN]
    mov x0, x24
    ldr x1, [x26, #PX_DATA]
    mov x2, x25
    bl _memcpy
    add x24, x24, x25
    ldr x26, [x26, #PX_NEXT]
    b 1b
2:  str xzr, [x24], #8
.endr
    sub x21, x24, x23
    mov x0, x21
    bl _compressBound
    str x0, [sp]
    add x0, x0, #RH_SIZE
    bl _rt_alloc
    mov x24, x0
    add x0, x0, #RH_SIZE
    mov x1, sp
    mov x2, x23
    mov x3, x21
    mov w4, #1
    bl _compress2
    cbnz w0, Loom
    ldr x9, [sp]
    str w9, [x20]
    MOV32 w10, RMAGIC
    ldp w11, w12, [x19, #PC_X]
    stp w10, w11, [x24]
    str w12, [x24, #RH_Z]
    stp w9, w21, [x24, #RH_LEN]
    mov x0, x23
    bl _free
    mov x0, x24
    LEAVE

; pc_fetch(w0 x, w1 z) -> PC* that had left the store, from the list or the file, or 0. Without the lock.
pc_fetch:
    ENTER 16
    mov w20, w0
    mov w21, w1
    LOCK
1:  add x9, x28, #GS_FLUSH
2:  ldr x19, [x9]
    cbz x19, 4f
    ldp w10, w11, [x19, #PC_X]
    cmp w10, w20
    ccmp w11, w21, #0, eq
    b.eq 3f
    add x9, x19, #PC_LINK
    b 2b
3:  ldr w10, [x19, #PC_WRITING]
    cbz w10, 31f
    add x0, x28, #GS_COND
    add x1, x28, #GS_LOCK
    bl _pthread_cond_wait
    b 1b
31: ldr x10, [x19, #PC_LINK]
    str x10, [x9]
    ldr w10, [x19, #PC_FLAGS]
    tbz w10, #31, 9f
    UNLOCK
    mov x0, x19
    bl pz_open
    mov x19, x0
    LOCK
    b 9f
4:  mov w0, w20
    mov w1, w21
    bl rec_find
    cbz x0, 9f
    ldr x22, [x0, #RX_AT]
    ldr w23, [x0, #RX_ROOM]
    ldr w24, [x28, #GS_FD]
    UNLOCK
    add x0, x23, #RH_SIZE
    bl _rt_alloc
    mov x25, x0
    mov x1, x0
    sub w0, w24, #1
    add x2, x23, #RH_SIZE
    mov x3, x22
    bl _pread
    subs x27, x0, #RH_SIZE
    b.lo 5f
    ldp w9, w10, [x25, #RH_X]
    cmp w9, w20
    ccmp w10, w21, #0, eq
    b.ne 5f
    ldp w22, w24, [x25, #RH_LEN]
    cmp x22, x27
    b.hi 5f
    mov w9, #PC_BLOCKS
    cmp w24, w9
    b.lo 5f
    lsr w9, w24, #26                ; 64 MB
    cbnz w9, 5f
    str x24, [sp]
    mov x0, x24
    bl _rt_alloc
    mov x26, x0
    mov x1, sp
    add x2, x25, #RH_SIZE
    mov x3, x22
    bl _uncompress
    cbnz w0, 41f
    ldr x9, [sp]
    cmp x9, x24
    b.ne 41f
    mov x0, x26
    mov x1, x24
    bl pc_unpack
    mov x19, x0
41: mov x0, x26
    bl _free
5:  mov x0, x25
    bl _free
    LOCK
    cbz x19, 9f
    ldr w9, [x28, #GS_READ]
    add w9, w9, #1
    str w9, [x28, #GS_READ]
9:  cbz x19, 91f
    mov w9, #1
    str w9, [x19, #PC_FETCHED]
91: UNLOCK
    mov x0, x19
    LEAVE

; pc_unpack(bytes, x1 length) -> PC*, or 0 if they make no sense
pc_unpack:
    ENTER
    mov x19, x0
    add x20, x0, x1                 ; the end
    ldp w0, w1, [x19, #PC_X]
    bl pc_new
    mov x21, x0
    ldr w22, [x19, #PC_WRITING]
    ldp w9, w10, [x19, #PC_MINY]
    ldp w11, w12, [x21, #PC_MINY]
    cmp w9, w11
    ccmp w10, w12, #0, eq
    b.ne 8f
    MOV32 w9, WORLD_H*512
    cmp w22, w9
    b.hi 8f
    mov x24, #PC_BLOCKS
    add x24, x24, x22
    add x24, x19, x24
    cmp x24, x20
    b.hi 8f
    ldr w9, [x19, #PC_FLAGS]
    str w9, [x21, #PC_FLAGS]
    add x0, x21, #PC_BIOSET         ; what is before belongs to the run that wrote it
    add x1, x19, #PC_BIOSET
    sub x2, x24, x1
    bl _memcpy
    ; ticks
.irp o, PC_BTICKS, PC_FTICKS
    ldr w25, [x19, #\o + 8]
    cbz w25, 1f
    lsr w9, w25, #20
    cbnz w9, 8f
    mov w9, #TICK_SIZE
    umull x26, w25, w9
    sub x9, x20, x24
    cmp x26, x9
    b.hi 8f
    mov x0, x26
    bl _rt_alloc
    str x0, [x21, #\o]
    stp w25, w25, [x21, #\o + 8]
    mov x1, x24
    mov x2, x26
    bl _memcpy
    add x24, x24, x26
1:
.endr
.irp o, PC_BE, PC_ENT
    add x27, x21, #\o
1:  sub x9, x20, x24
    cmp x9, #8
    b.lo 8f
    ldr x10, [x24]
    cbz x10, 2f
    cmp x9, #PX_SIZE
    b.lo 8f
    ldr x26, [x24, #PX_LEN]
    sub x9, x9, #PX_SIZE
    cmp x26, x9
    b.hi 8f
    add x26, x26, #PX_SIZE
    mov x0, x26
    bl _rt_alloc
    str x0, [x27]
    mov x27, x0
    mov x1, x24
    mov x2, x26
    bl _memcpy
    str xzr, [x27, #PX_NEXT]
    add x9, x27, #PX_SIZE
    str x9, [x27, #PX_DATA]
    add x24, x24, x26
    b 1b
2:  add x24, x24, #8
.endr
    mov x0, x21
    LEAVE
8:  mov x0, x21
    bl pc_free
    mov x0, #0
    LEAVE

; ---------------------------------------------------------------- the world spawn

; WG_SPAWN: the spawn targets: u32 how many, then for each u32 count and that many {u32 node, i32 min, i32 max}
.set SPAWN_ROOM, 1024
; spawn_compile(x21 = WG*): before the first _wt_new, because it may add nodes
spawn_compile:
    ENTER 160
    mov x0, #1
    mov x1, #SPAWN_ROOM
    bl _wa_calloc
    cbz x0, Loom
    str x0, [x21, #WG_SPAWN]
    mov x19, x0
    add x20, x0, #4                 ; next word
    ldr x0, [x21, #WG_JN]
    CSTR x1, "spawn_target"
    bl _jd_get
    cbz x0, 9f
    ldr x22, [x0, #JN_CHILD]
1:  cbz x22, 9f
    ldr w9, [x19]
    add w9, w9, #1
    str w9, [x19]
    mov x23, x20                    ; its count
    add x20, x20, #4
    ldr x24, [x22, #JN_CHILD]
2:  cbz x24, 6f
    add x9, x20, #12
    sub x9, x9, x19
    cmp x9, #SPAWN_ROOM - 8
    b.hi 8f
    ldr w2, [x24, #JN_KEYLEN]
    cmp w2, #150
    b.hi 8f
    strb wzr, [sp, x2]
    mov x0, sp
    ldr x1, [x24, #JN_KEY]
    bl _memcpy
    ldr x0, [x21, #WG_DG]
    mov x1, sp
    bl _dg_named
    str w0, [x20], #4
    ; an interval, or one number for both ends
    mov x25, x24
    mov x26, x24
    ldrb w9, [x24, #JN_TYPE]
    cmp w9, #JT_ARR
    b.ne 3f
    ldr x25, [x24, #JN_CHILD]
    cbz x25, 8f
    ldr x26, [x25, #JN_NEXT]
    cbz x26, 8f
3:  mov x0, x25
    bl _jd_f32
    bl quantize
    str w0, [x20], #4
    mov x0, x26
    bl _jd_f32
    bl quantize
    str w0, [x20], #4
    ldr w9, [x23]
    add w9, w9, #1
    str w9, [x23]
    ldr x24, [x24, #JN_NEXT]
    b 2b
6:  ldr x22, [x22, #JN_NEXT]
    b 1b
8:  CSTR x0, "worldgen: unknown form of spawn_target"
    b _rt_panic
9:  LEAVE

; quantize(s0) -> x0: climate.rs
quantize:
    MOV32 w9, 0x461c4000            ; 10000
    fmov s1, w9
    fmul s0, s0, s1
    fcvtzs x0, s0
    ret

; fitness(w0 x, w1 z, x19 = GW*) -> x0: how well the climate of the column fits (spawn_finder.rs)
fitness:
    ENTER
    mov w20, w0
    mov w21, w1
    ldr x22, [x19, #GW_WT]
    ldr x23, [x22, #WT_WG]
    ldr x23, [x23, #WG_SPAWN]
    ldr w24, [x23], #4
    mov x25, #0x7fffffffffffffff
1:  cbz w24, 9f
    ldr w26, [x23], #4
    mov x27, #0
2:  cbz w26, 3f
    ldr x0, [x22, #WT_SCB]
    ldr w1, [x23]
    and w2, w20, #~3
    mov w3, #0
    and w4, w21, #~3
    bl _den_value
    bl quantize
    ldpsw x9, x10, [x23, #4]
    sub x11, x0, x10                ; above the interval
    sub x12, x9, x0                 ; below it
    cmp x11, #0
    csel x13, x12, x11, le
    cmp x13, #0
    csel x13, x13, xzr, gt
    madd x27, x13, x13, x27
    add x23, x23, #12
    sub w26, w26, #1
    b 2b
3:  cmp x27, x25
    csel x25, x27, x25, lt
    sub w24, w24, #1
    b 1b
9:  lsl x25, x25, #22
    smaddl x25, w20, w20, x25
    smaddl x0, w21, w21, x25
    LEAVE

; radial(s0 largest radius, s1 increment, x19 = GW*, w20 x, w21 z, x22 fitness): moves w20, w21, x22 to the best
radial:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x23, x24, [sp, #16]
    stp x25, x26, [sp, #32]
    stp d8, d9, [sp, #48]
    stp d10, d11, [sp, #64]
    fmov s8, s0
    fmov s9, s1
    fmov s10, s1                    ; radius
    movi d11, #0                    ; angle
    mov w23, w20
    mov w24, w21
1:  fcmp s10, s8
    b.hi 9f
    fcvt d0, s11
    bl _sin
    fcvt d1, s10
    fmul d0, d0, d1
    fcvtzs w25, d0
    add w25, w25, w23
    fcvt d0, s11
    bl _cos
    fcvt d1, s10
    fmul d0, d0, d1
    fcvtzs w26, d0
    add w26, w26, w24
    mov w0, w25
    mov w1, w26
    bl fitness
    cmp x0, x22
    b.ge 2f
    mov w20, w25
    mov w21, w26
    mov x22, x0
2:  fdiv s0, s9, s10
    fadd s11, s11, s0
    fcvt d0, s11
    MOV64 x9, 0x401921fb54442d18    ; 2 pi
    fmov d1, x9
    fcmp d0, d1
    b.le 1b
    movi d11, #0
    fadd s10, s10, s9
    b 1b
9:  ldp x23, x24, [sp, #16]
    ldp x25, x26, [sp, #32]
    ldp d8, d9, [sp, #48]
    ldp d10, d11, [sp, #64]
    ldp x29, x30, [sp], #80
    ret

; _gen_origin() -> w0 x, w1 z: where the spawn search starts (NoiseSpawnFinder), in the running world. Main thread.
FN _gen_origin
    ENTER
    RUNNING x28
    LOCK
    bl gw_take
    mov x19, x0
    UNLOCK
    mov w20, #0
    mov w21, #0
    ldr x9, [x19, #GW_WT]
    ldr x9, [x9, #WT_WG]
    ldr x9, [x9, #WG_SPAWN]
    ldr w9, [x9]
    cbz w9, 1f
    mov w0, #0
    mov w1, #0
    bl fitness
    mov x22, x0
    MOV32 w9, 0x45000000            ; 2048, then 512
    fmov s0, w9
    MOV32 w9, 0x44000000
    fmov s1, w9
    bl radial
    MOV32 w9, 0x44000000            ; 512, then 32
    fmov s0, w9
    MOV32 w9, 0x42000000
    fmov s1, w9
    bl radial
1:  LOCK
    mov x0, x19
    bl gw_give
    UNLOCK
    mov w0, w20
    mov w1, w21
    LEAVE

; _gen_spawn(i32 out[3], w1 view distance): the world spawn of a new world, a block position (setInitialSpawn): the
; first column in a spiral of chunks around the origin with solid ground under open sky. Main thread, after _gen_init
; and before the stream starts. Leaves the centre at that chunk.
FN _gen_spawn
    ENTER 16
    mov x19, x0
    str w1, [sp]                    ; the view distance
    RUNNING x28
    bl _gen_origin
    asr w20, w0, #4
    asr w21, w1, #4
    mov w22, #0                     ; the walk
    mov w23, #0
    mov w24, #0
    mov w25, #-1
    mov w26, #121
1:  add w9, w22, #5
    add w10, w23, #5
    cmp w9, #10
    ccmp w10, #10, #2, ls
    b.hi 2f
    add w0, w20, w22
    add w1, w21, w23
    ldr w2, [sp]
    bl _gen_center
    add w0, w20, w22
    add w1, w21, w23
    bl _chunk_new
    mov x27, x0
    mov x1, x0
    mov x0, x28
    mov w2, #1
    bl gen_chunk
    mov x0, x27
    mov x1, x19
    bl spawn_in
    cbnz w0, 9f
    mov x0, x27
    bl _chunk_free
2:  neg w9, w23
    cmp w22, w23
    b.eq 3f
    cmp w22, #0
    ccmp w22, w9, #0, lt
    b.eq 3f
    mov w9, #1
    sub w9, w9, w23
    cmp w22, #0
    ccmp w22, w9, #0, gt
    b.ne 4f
3:  mov w9, w24
    neg w24, w25
    mov w25, w9
4:  add w22, w22, w24
    add w23, w23, w25
    subs w26, w26, #1
    b.ne 1b
    ; nowhere: the middle of the origin's chunk
    mov w0, w20
    mov w1, w21
    ldr w2, [sp]
    bl _gen_center
    lsl w9, w20, #4
    add w9, w9, #8
    mov w10, #64
    lsl w11, w21, #4
    add w11, w11, #8
    stp w9, w10, [x19]
    str w11, [x19, #8]
    LEAVE
9:  mov x0, x27
    bl _chunk_free
    LEAVE

; w\r, if 0, becomes w9 when the state's bits in w13 have the map's
.macro PEAK r, map
    ubfx w14, w13, #\map, #1
    cmp w\r, #0
    csel w14, w14, wzr, eq
    cmp w14, #0
    csel w\r, w9, w\r, ne
.endm
; spawn_in(chunk*, i32 out[3]) -> w0 1 if a column of the chunk will do (getSpawnPosInChunk, level_respawn_pos)
spawn_in:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr x9, [x28, #GS_WG]
    ldp w22, w23, [x9, #WG_DMINY]   ; lowest y, layers
    adrp x28, _bx@GOTPAGE           ; what _bx_facefull works on, in place of the GEN*
    ldr x28, [x28, _bx@GOTPAGEOFF]
    ADR x21, opaque
    mov w24, #0                     ; x*16 + z
1:  lsr w9, w24, #4
    bfi w9, w24, #4, #4
    add x25, x19, #CH_BLOCKS
    add x25, x25, w9, uxtw #1       ; the column's lowest block
    ; the first free layer above the ground, above anything and above the sea floor
    mov w26, #0
    mov w10, #0
    mov w11, #0
    mov w9, w23
2:  cbz w9, 3f
    sub w12, w9, #1
    lsl w13, w12, #9
    ldrh w13, [x25, w13, uxtw]
    ldrb w13, [x21, w13, uxtw]
    PEAK 10, PH_SURFACE
    PEAK 11, PH_FLOOR
    PEAK 26, PH_MOTION
    mov w9, w12
    cbz w26, 2b
    cbz w10, 2b
    cbz w11, 2b
3:  cmp w10, w26
    ccmp w10, w11, #0, ls
    b.hi 7f                         ; water or plants on top
    add w26, w26, #1
    cmp w26, w23
    csel w26, w26, w23, lo
    cmp w26, w23
    b.lo 4f
    sub w26, w23, #1
4:  lsl w9, w26, #9
    ldrh w27, [x25, w9, uxtw]
    mov w0, w27
    bl _st_rec
    ldrb w9, [x0, #ST_FLUID]
    cbnz w9, 7f
    mov w0, w27
    mov w1, #1                      ; up
    HOOK _bx_facefull
    cbnz w0, 8f
    subs w26, w26, #1
    b.pl 4b
7:  add w24, w24, #1
    cmp w24, #256
    b.ne 1b
    mov w0, #0
    LEAVE
8:  ldp w9, w10, [x19, #CH_X]
    lsr w11, w24, #4
    add w9, w11, w9, lsl #4
    and w11, w24, #15
    add w10, w11, w10, lsl #4
    add w11, w26, w22
    add w11, w11, #1
    stp w9, w11, [x20]
    str w10, [x20, #8]
    mov w0, #1
    LEAVE

; ---------------------------------------------------------------- biomes for the game

; The quarters' biomes of a chunk, kept for _gen_biome: {i32 cx, cz, u16 start[17]} and from BM_RUNS on for each column
; z*4 + x its runs from the bottom {u8 biome, u8 the row after its last}. A column has few of them.
.set BM_CX, 0
.set BM_START, 8
.set BM_RUNS, 42
.zerofill __DATA,__bss,bm_was,8,3   ; what answered before _gen_biome_hook

; _gen_biome_hook(x0 where a biome function is kept, _spawn_biome_fn): puts _gen_biome there. The one it finds goes on
; answering where the generator has no say. Before the pointer is copied anywhere (_al_init).
FN _gen_biome_hook
    ADR x9, _gen_biome
    ldr x10, [x0]
    cmp x10, x9
    b.eq 1f
    str x9, [x0]
    ADR x11, bm_was
    str x10, [x11]
1:  ret

; _gen_biome(LVL*, w1 x, w2 y, w3 z) -> w0 the pack's id of the biome of a block, those of caves included. A chunk that
; brought its own biomes (_save_biome) or comes from our older terrain keeps them. Main thread.
FN _gen_biome
    ENTER 16
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    ldr w9, [x0, #LVL_DIM]
    cmp w9, #2
    b.hi 8f
    GEN_AT x28, 9
    ldr x23, [x28, #GS_WG]
    cbz x23, 8f
    asr w0, w20, #4
    asr w1, w22, #4
    bl _world_get_chunk
    cbz x0, 1f
    and w9, w20, #15
    bfi w9, w22, #4, #4
    add x10, x0, #CH_BIOME
    ldrb w9, [x10, w9, uxtw]
    cmp w9, #10
    b.lo 8f
    and w1, w20, #15
    mov w2, w21
    and w3, w22, #15
    HOOK _save_biome
    tbz w0, #31, 9f
1:  mov x0, x23
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov x4, sp
    bl _cl_zoom
    ldr w20, [sp]
    ldr w22, [sp, #8]
    asr w0, w20, #2
    asr w1, w22, #2
    bl bm_get
    and w9, w20, #3
    bfi w9, w22, #2, #2             ; the column
    ldr w10, [sp, #4]
    ldp w11, w12, [x23, #WG_DMINY]
    sub w10, w10, w11, asr #2
    lsr w12, w12, #2
    sub w12, w12, #1
    cmp w10, w12
    csel w10, w10, w12, lt
    cmp w10, #0
    csel w10, w10, wzr, gt          ; its row, kept inside the world
    add x11, x0, #BM_START
    ldrh w11, [x11, w9, uxtw #1]
    add x0, x0, #BM_RUNS
    add x0, x0, x11, lsl #1
2:  ldrb w11, [x0, #1]
    cmp w10, w11
    b.lo 3f
    add x0, x0, #2
    b 2b
3:  ldrb w0, [x0]
9:  LEAVE
8:  ADR x9, bm_was
    ldr x9, [x9]
    cbz x9, 7f
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    blr x9
    LEAVE
7:  mov w0, #0
    LEAVE

; bm_get(w0 cx, w1 cz) -> BM*, made on first use
bm_get:
    and w9, w0, #BM_DIM-1
    and w10, w1, #BM_DIM-1
    orr w9, w9, w10, lsl #5
    add x10, x28, #GEN_BM
    add x10, x10, x9, lsl #3
    ldr x9, [x10]
    cbz x9, 1f
    ldp w11, w12, [x9, #BM_CX]
    cmp w11, w0
    ccmp w12, w1, #0, eq
    b.ne 1f
    mov x0, x9
    ret
1:  ENTER BM_RUNS + 2*1536 + 6
    mov x19, x10
    mov w20, w0
    mov w21, w1
    LOCK
    bl gw_take
    mov x22, x0
    UNLOCK
    ldr x0, [x22, #GW_WT]
    ldr x9, [x0, #WT_WG]
    ldr w23, [x9, #WG_DHEIGHT]
    lsr w23, w23, #2                ; rows
    mov w1, w20
    mov w2, w21
    bl _cl_chunk
    stp w20, w21, [sp, #BM_CX]
    add x9, sp, #BM_START
    add x10, sp, #BM_RUNS
    mov w11, #0                     ; runs
    mov w12, #0                     ; column
2:  strh w11, [x9], #2
    add x13, x0, x12, lsl #1
    ldrh w14, [x13]
    mov w15, #1                     ; row
3:  cmp w15, w23
    b.hs 4f
    add x13, x13, #32
    ldrh w16, [x13]
    cmp w16, w14
    b.eq 5f
4:  strb w14, [x10], #1
    strb w15, [x10], #1
    add w11, w11, #1
    mov w14, w16
5:  add w15, w15, #1
    cmp w15, w23
    b.ls 3b
    add w12, w12, #1
    cmp w12, #16
    b.ne 2b
    strh w11, [x9]
    LOCK
    mov x0, x22
    bl gw_give
    UNLOCK
    ldr x0, [x19]
    bl _free
    add x9, sp, #BM_START
    ldrh w9, [x9, #32]
    mov w10, #BM_RUNS
    add w24, w10, w9, lsl #1
    mov x0, x24
    bl _malloc
    cbz x0, Loom
    str x0, [x19]
    mov x1, sp
    mov x2, x24
    bl _memcpy
    ldr x0, [x19]
    LEAVE

; bm_clear(): forgets them all
bm_clear:
    ENTER
    add x19, x28, #GEN_BM
    mov w20, #BM_DIM*BM_DIM
1:  ldr x0, [x19]
    cbz x0, 2f
    bl _free
2:  str xzr, [x19], #8
    subs w20, w20, #1
    b.ne 1b
    LEAVE

; _gen_biomes(w0 cx, w1 cz, u16 *out) -> w0 1: the biome of every block of a chunk, index as in CH_BLOCKS; 0: no
; generator runs, nothing written. Layers above and below the dimension are left as they are. Any thread, for save.s;
; the dimension is the one it works for. _gen_biomes_of(GEN*, w1 cx, w2 cz, x3 out)
FN _gen_biomes
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    str x2, [sp, #24]
    bl gen_here
    ldp w1, w2, [sp, #16]
    ldr x3, [sp, #24]
    ldp x29, x30, [sp], #32
    cbnz x0, _gen_biomes_of
    ret                             ; w0 0
FN _gen_biomes_of
    ENTER 48
    mov x28, x0
    ldr w19, [x28, #GS_SHIFT]
    add x19, x3, x19
    mov w20, w1
    mov w21, w2
    LOCK
    bl gw_take
    str x0, [sp, #32]
    UNLOCK
    ldr x9, [sp, #32]
    ldr x22, [x9, #GW_WT]
    stp w20, w21, [x22, #WT_CX]
    mov x0, x22
    bl _cm_begin
    ldr x9, [x22, #WT_WG]
    ldp w10, w11, [x9, #WG_DMINY]
    stp w10, w11, [sp]
    ; cells of 4 blocks between the middles of the quarters: the first and the last of a chunk are halves
    mov w25, #0                     ; first y
1:  mov w26, #0                     ; first z
2:  mov w27, #0                     ; first x
3:  ldp w10, w11, [sp]
    add w12, w25, #2
    bic w12, w12, #3
    add w12, w12, #2                ; the ends
    cmp w12, w11
    csel w12, w12, w11, lo
    add w13, w26, #2
    bic w13, w13, #3
    add w13, w13, #2
    cmp w13, #16
    mov w14, #16
    csel w13, w13, w14, lo
    add w15, w27, #2
    bic w15, w15, #3
    add w15, w15, #2
    cmp w15, #16
    csel w15, w15, w14, lo
    stp w12, w13, [sp, #8]
    str w15, [sp, #16]
    ; all corners alike: no need to look at the blocks
    mov w0, w25
    mov w1, w26
    mov w2, w27
    mov x3, x22
    bl cell_same
    str w0, [sp, #20]
    mov w23, w25                    ; y
4:  mov w24, w26                    ; z
5:  mov w21, w27                    ; x
6:  ldr w0, [sp, #20]
    tbz w0, #31, 7f
    mov x0, x22
    ldp w1, w3, [x22, #WT_CX]
    add w1, w21, w1, lsl #4
    add w3, w24, w3, lsl #4
    ldr w2, [sp]
    add w2, w2, w23
    bl _cl_at
7:  lsl w9, w23, #8
    orr w9, w9, w24, lsl #4
    orr w9, w9, w21
    strh w0, [x19, w9, uxtw #1]
    add w21, w21, #1
    ldr w9, [sp, #16]
    cmp w21, w9
    b.lo 6b
    add w24, w24, #1
    ldr w9, [sp, #12]
    cmp w24, w9
    b.lo 5b
    add w23, w23, #1
    ldr w9, [sp, #8]
    cmp w23, w9
    b.lo 4b
    ldr w27, [sp, #16]
    cmp w27, #16
    b.lo 3b
    ldr w26, [sp, #12]
    cmp w26, #16
    b.lo 2b
    ldr w25, [sp, #8]
    ldr w9, [sp, #4]
    cmp w25, w9
    b.lo 1b
    LOCK
    ldr x0, [sp, #32]
    bl gw_give
    UNLOCK
    mov w0, #1
    LEAVE

; cell_same(w0 y from the bottom, w1 z, w2 x in the chunk, x3 = WT* after _cm_begin) -> w0 the biome that all eight
; corners of the block's cell have, or -1. Leaf.
cell_same:
    ldr x9, [x3, #WT_CLIM]
    ldr w10, [x9]                   ; WC_NQ
    ldr x9, [x9, #8]                ; WC_GRID: ((qx + 1)*6 + qz + 1)*rows + qy
    sub w0, w0, #2
    add w1, w1, #2                  ; (z - 2 >> 2) + 1
    add w2, w2, #2
    asr w0, w0, #2
    lsr w1, w1, #2
    lsr w2, w2, #2
    mov w11, #6
    madd w11, w2, w11, w1
    mul w11, w11, w10
    add x9, x9, x11, lsl #1
    sub w12, w10, #1
    add w13, w0, #1
    cmp w0, #0
    csel w0, w0, wzr, ge
    cmp w13, w12
    csel w13, w13, w12, lt
    lsl w10, w10, #1                ; next z
    add w11, w10, w10, lsl #1
    lsl w11, w11, #1                ; next x
    add x12, x9, x0, lsl #1
    add x13, x9, x13, lsl #1
    ldrh w0, [x12]
    ldrh w1, [x12, x10]
    ldrh w2, [x13]
    ldrh w3, [x13, x10]
    add x12, x12, x11
    add x13, x13, x11
    ldrh w4, [x12]
    ldrh w5, [x12, x10]
    ldrh w6, [x13]
    ldrh w7, [x13, x10]
    cmp w0, w1
    ccmp w0, w2, #0, eq
    ccmp w0, w3, #0, eq
    ccmp w0, w4, #0, eq
    ccmp w0, w5, #0, eq
    ccmp w0, w6, #0, eq
    ccmp w0, w7, #0, eq
    csinv w0, w0, wzr, eq
    ret

; ---------------------------------------------------------------- the order

; _gen_order(w0 cx, w1 cz, w2 radius 0..RMAX, i32 *out) -> w0 count: the chunks decorated around a player there, in
; order, as pairs x, z (vanilla_order). For tests; one thread, while no chunk is generated.
FN _gen_order
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x28, [sp, #16]
    ADR x28, gens                   ; for its GEN_OB; no world is needed
    mov x4, #0
    bl order
    ldr x28, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; order(w0 cx, w1 cz, w2 radius, x3 = out or 0, x4 = ranks or 0) -> w0 count
order:
    ENTER 96
    .set OF_ACTIVE, 0               ; {i32 x, z, chunks not full, 0}[4]
    .set OF_HEAD, 64                ; u16[4] of the queues
    .set OF_TAIL, 72
    .set OF_OUT, 80
    mov w20, w0
    mov w21, w1
    mov w22, w2
    stp x3, x4, [sp, #OF_OUT]
    add x19, x28, #GEN_OB
    add w23, w22, w22
    add w23, w23, #9                ; side
    stp xzr, xzr, [sp, #OF_HEAD]
    mov x0, x19
    mov w1, #255
    mov x2, #OB_FULL
    bl _memset
    mov x0, #OB_FULL
    add x0, x19, x0
    mov x1, #OB_QUEUE - OB_FULL
    bl _bzero
    ; the tickets: by distance, then by the place in the hash set from its end, then x and z
    MOV32 x24, OB_KEYS
    add x24, x19, x24
    mov w27, #0
    mov w9, #0
    sub w10, wzr, w22               ; dx
    MOV64 x15, 0x9e3779b97f4a7c15
1:  sub w11, wzr, w22               ; dz
2:  add w12, w20, w10
    add w13, w21, w11
    orr x12, x12, x13, lsl #32
    mul x12, x12, x15
    eor x12, x12, x12, lsr #32
    eor x12, x12, x12, lsr #16
    mvn w12, w12
    and w12, w12, #8191
    cmp w10, #0
    cneg w13, w10, mi
    cmp w11, #0
    cneg w14, w11, mi
    cmp w13, w14
    csel w13, w13, w14, hi
    orr w12, w27, w12, lsl #16
    orr x12, x12, x13, lsl #32
    str x12, [x24, w27, uxtw #3]
    add w27, w27, #1
    add w11, w11, #1
    cmp w11, w22
    b.le 2b
    add w10, w10, #1
    cmp w10, w22
    b.le 1b
    mov x0, x24
    mov w1, w27
    mov x2, #8
    ADR x3, by_key
    bl _qsort
    mov w25, #0                     ; chunks in the order
    mov w26, #0                     ; tickets taken
    mov w28, #0                     ; tickets in flight
3:  ; at most four tickets at a time
    cmp w28, #4
    ccmp w26, w27, #2, lo
    b.hs 4f
    bl add_ticket
    b 3b
4:  ; the lowest level with something queued
    mov w8, #0
5:  add x9, sp, #OF_HEAD
    add x9, x9, w8, uxtw #1
    ldrh w10, [x9]
    ldrh w11, [x9, #8]
    cmp w10, w11
    b.ne 6f
    add w8, w8, #1
    cmp w8, #4
    b.ne 5b
    mov w0, w25
    LEAVE
6:  add w11, w10, #1
    strh w11, [x9]
    mov w12, #OB_CELLS
    madd w12, w12, w8, w10
    mov w13, #OB_QUEUE
    add x13, x19, x13
    ldrh w0, [x13, w12, uxtw #1]    ; cell
    add x14, x19, #OB_QUEUED
    ldrb w15, [x14, w0, uxtw]
    cmp w15, w8
    b.ne 4b                         ; queued again at a lower level since
    mov w15, #255
    strb w15, [x14, w0, uxtw]
    udiv w1, w0, w23                ; x, z within the square
    msub w2, w1, w23, w0
    cmp w8, #2
    cset w3, ls                     ; reach
    ldp x16, x17, [sp, #OF_OUT]
    sub w4, w1, w3
7:  sub w5, w2, w3
8:  madd w6, w4, w23, w5
    mov w7, #OB_SEEN
    add x7, x19, x7
    ldrb w9, [x7, w6, uxtw]
    cbnz w9, 10f
    mov w9, #1
    strb w9, [x7, w6, uxtw]
    add w9, w20, w4
    sub w9, w9, w22
    sub w9, w9, #4
    add w10, w21, w5
    sub w10, w10, w22
    sub w10, w10, #4
    cbz x16, 9f
    add x11, x16, w25, uxtw #3
    stp w9, w10, [x11]
9:  cbz x17, 11f
    strh w25, [x17, w6, uxtw #1]
11: add w25, w25, #1
10: add w5, w5, #1
    add w9, w2, w3
    cmp w5, w9
    b.le 8b
    add w4, w4, #1
    add w9, w1, w3
    cmp w4, w9
    b.le 7b
    ; the chunk is full: tickets around it have one less to wait for. Those that wait for nothing go.
    mov w9, #OB_FULL
    add x9, x19, x9
    strb w3, [x9, w0, uxtw]
    cmp w3, #0
    mov w9, #-100
    csel w1, w1, w9, ne
    mov w9, #0
    mov w10, #0                     ; kept
    mov x11, sp
12: cmp w9, w28
    b.hs 14f
    add x12, x11, w9, uxtw #4
    ldp w13, w14, [x12]
    ldr w15, [x12, #8]
    subs w16, w13, w1
    cneg w16, w16, mi
    subs w17, w14, w2
    cneg w17, w17, mi
    cmp w16, #2
    ccmp w17, #2, #2, ls
    cset w16, ls
    sub w15, w15, w16
    add w9, w9, #1
    cbz w15, 12b
    add x12, x11, w10, uxtw #4
    stp w13, w14, [x12]
    str w15, [x12, #8]
    add w10, w10, #1
    b 12b
14: mov w28, w10
    b 3b

; add_ticket: the next ticket of order, in its registers. Leaf.
add_ticket:
    ldr x9, [x24, w26, uxtw #3]
    add w26, w26, #1
    and w9, w9, #0xffff
    add w10, w22, w22
    add w10, w10, #1
    udiv w1, w9, w10
    msub w2, w1, w10, w9
    add w1, w1, #4                  ; its place in the square
    add w2, w2, #4
    mov w9, #OB_FULL
    add x3, x19, x9
    mov w4, #0                      ; full ones in the 5 x 5
    sub w5, w1, #2
1:  madd w6, w5, w23, w2
    sub w6, w6, #2
    mov w7, #5
2:  ldrb w8, [x3, w6, uxtw]
    add w4, w4, w8
    add w6, w6, #1
    subs w7, w7, #1
    b.ne 2b
    add w5, w5, #1
    add w9, w1, #2
    cmp w5, w9
    b.le 1b
    mov w9, #25
    sub w4, w9, w4
    add x9, sp, w28, uxtw #4
    stp w1, w2, [x9]
    str w4, [x9, #8]
    add w28, w28, #1
    add x4, x19, #OB_QUEUED
    mov w5, #OB_QUEUE
    add x5, x19, x5
    mov w6, #-3                     ; dx
4:  mov w7, #-3                     ; dz
5:  add w9, w1, w6
    add w10, w2, w7
    madd w9, w9, w23, w10           ; cell
    cmp w6, #0
    cneg w10, w6, mi
    cmp w7, #0
    cneg w11, w7, mi
    cmp w10, w11
    csel w10, w10, w11, hi          ; level
    ldrb w11, [x19, w9, uxtw]
    cmp w10, w11
    b.hs 6f
    strb w10, [x19, w9, uxtw]
    ldrb w11, [x3, w9, uxtw]
    cbnz w11, 6f
    ldrb w11, [x4, w9, uxtw]
    cmp w10, w11
    b.hs 6f
    strb w10, [x4, w9, uxtw]
    add x11, sp, #OF_TAIL
    add x11, x11, w10, uxtw #1
    ldrh w12, [x11]
    add w13, w12, #1
    strh w13, [x11]
    mov w13, #OB_CELLS
    madd w12, w10, w13, w12
    strh w9, [x5, w12, uxtw #1]
6:  add w7, w7, #1
    cmp w7, #3
    b.le 5b
    add w6, w6, #1
    cmp w6, #3
    b.le 4b
    ret

by_key:
    ldr x0, [x0]
    ldr x1, [x1]
    cmp x0, x1
    cset w0, hi
    csinv w0, w0, wzr, hs
    ret

; ---------------------------------------------------------------- stubs until the other modules are linked
; Not at the start of the section: ld takes a weak symbol there for a normal one.

.macro STUB name
    .globl \name
    .weak_definition \name
    .p2align 2
\name:
.endm
STUB _sg_chunk
    ret
STUB _loc_stop_in                   ; locate.s
    ret
STUB _dc_make
    ret                             ; WG_DECO stays 0
STUB _dc_new
STUB _dc_chunk
STUB _tpl_make
STUB _sg_make
STUB _sg_begin
STUB _sg_place
STUB _save_absent
STUB _save_load_chunk
STUB _save_load_proto
    mov x0, #0
    ret
STUB _dim_here                      ; rt.s
STUB _save_biome
    mov w0, #-1
    ret
STUB _bx_facefull                   ; blockplace.s; for tests without it nearly the same: isFaceSturdy
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    bl _st_rec
    ldrb w0, [x0, #ST_STURDY]
    ldr w1, [sp, #16]
    lsr w0, w0, w1
    and w0, w0, #1
    ldp x29, x30, [sp], #32
    ret

.section __DATA,__data
    .quad 0                         ; see above
    .globl _bx
    .weak_definition _bx            ; blockplace.s
    .p2align 4
_bx: .quad 0
.text
