; Chunk streaming: loads or generates, lights, meshes, saves and unloads chunks around the player.
;
; Ownership. The main thread alone touches the map, the records below, the mesh handles and CH_STATE,
; CH_PINS, CH_DIRTY, CH_LDIRTY and CH_MODIFIED. A job writes only its own job record, and the first
; light of a chunk, which nobody reads before the chunk is CS_LIT. Submitting and polling a job order
; the memory between the threads.
;
; Rings. A chunk's ring is the smallest k with max(|dx|-k,0)^2 + max(|dz|-k,0)^2 <= radius^2: ring 0 is
; meshed and drawn, ring 1 lit, ring 2 generated, ring 3 kept so that walking to and fro costs nothing,
; and anything outside is unloaded. Meshes go when a chunk leaves ring 1. So all nine chunks around a
; meshed chunk are loaded, and a chunk that gets its first light has no meshed neighbour.
; The largest radius, 24, spans 55 of the 64 map slots.
;
; Edits. A worker may read blocks while _world_set_block changes them. That is harmless, because the
; edit also sets dirty flags. They are collected before the next jobs start, so whatever the torn read
; gave is computed again. A chunk has at most one light, one mesh and one save job at a time, so results
; arrive in order. New light goes to a copy, is compared with the old and installed here together with
; the marks on the sections it touches, in the neighbours too. The meshes of an edit are made as one
; group once its light is done, and swapped in during a single update, so no hole or wrong light shows.
;
; _world_set_block marks neighbours of blocks that touch a border, but the mesher looks 2 blocks out.
; It sets CH_MODIFIED to 1 only in the chunk that holds the block. This module turns that into 2 (still
; modified, but seen), so a 1 tells which chunk was edited and whose sections to mark all around.
;
; Unloading. A modified chunk leaves the map for the parked list and is freed once it is saved. If it is
; wanted again before that, it comes back from there, never from the older copy on disk.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"

.set MAX_RADIUS, 24
.set SPAN, MAX_RADIUS + 2
.set ALL, (1 << NSECT) - 1
.set LIGHT_REACH, 1                 ; blocks beyond a section whose light its mesh depends on
.set NUM_SLOTS, MAP_DIM*MAP_DIM
.set TAG, 0x4d525453                ; JB_TAG of this module's jobs

; Time within one update, in ns from its start
.set T_TAKE, 1000000                ; no further finished chunk put into the map; the times below begin after it
.set NEAR_TAKE, 8                   ; but those this near (distance squared, in chunks: 5 x 5) at once
.set MAX_OFF, 256                   ; no further load job while so many wait for that
.set T_UPLOAD, 600000               ; no further upload after this
.set T_SWEEP, 800000                ; no further unload
.set T_START, 1000000               ; no further job, except for edits
.set T_PUMP, 200000                 ; for a level without a player: no further unload, no further job
.set T_AHEAD, 1000000              ; the same for the one at _stream_ahead, half of it for uploads
.set T_EDIT, 1500000                ; stop waiting for the meshes of an edit
.set RETRY_NS, 2000000000           ; before a failed save of a parked chunk is tried again
.set PATIENCE, 8                    ; updates a mesh waits for light that keeps changing
.set SAVES, 2                       ; save jobs at once: they share a lock, more would block workers
.ifdef HARNESS
.globl _stream_light_jobs
.globl _stream_load_jobs
.zerofill __DATA,__bss,_stream_load_jobs,4,2   ; the same for loading
.zerofill __DATA,__bss,_stream_light_jobs,4,2  ; lifetime submissions, on the main thread
.endif

; Records. The first NUM_SLOTS belong to the slots of the map; chunks whose places are a multiple of MAP_DIM apart share one, and then further
; records hang on it by R_NEXT. A record belongs to one chunk from the start of its loading to its unloading, and stays where it is and
; in its slot for good: an empty one is used again.
.set R_CHUNK, 0
.set R_X, 8
.set R_Z, 12
.set R_STATE, 16                    ; u8 RS_*
.set R_RING, 17                     ; u8 0..4
.set R_LREQ, 18                     ; u8 needs light
.set R_LJOB, 19                     ; u8 light job running
.set R_MJOB, 20                     ; u8 mesh job running or its result not uploaded
.set R_SJOB, 21                     ; u8 save job running
.set R_LIT, 22                      ; u8 has light, perhaps out of date
.set R_MESHED, 23                   ; u8 has valid meshes, perhaps out of date
.set R_HAVE, 24                     ; u8 CH_MESH may hold handles
.set R_HOT, 25                      ; u8 R_MREQ comes from an edit
.set R_LHOT, 26                     ; u8 R_LREQ comes from an edit
.set R_WAIT, 27                     ; u8 updates the mesh has waited for light
.set R_MREQ, 28                     ; u32 sections that need a mesh
.set R_OMASK, 32                    ; u32 sections with opaque quads
.set R_TMASK, 36                    ; u32 sections with translucent quads
.set R_EPOCH, 40                    ; u32 changes when the meshes are given up
.set R_SFAIL, 44                    ; u32 flush in which saving failed
.set R_GONE, 48                     ; u8 the server took it away: unload it as soon as no job uses it
.set R_HRING, 49                    ; u8 0..4 ring around the player alone, who is the only one to need meshes
.set R_VEIL, 50                     ; u8 _stream_touch: 1 marked, 2 a mesh job started since, 0 its meshes are in place
.set R_NEXT, 56                     ; u32 number of the next record of the slot, or 0
.set R_SHIFT, 6
.set RECS_BYTES, MAX_RECS << R_SHIFT
.set MAX_RECS, 65536                ; address space, not memory: more chunks than fit in it
.set R_SIZE, 1 << R_SHIFT
.set RS_EMPTY, 0
.set RS_LOADING, 1
.set RS_LIVE, 2
.set RS_ABSENT, 3                   ; in a level without a player: nothing is saved there, and nobody makes it. As long as an area wants it

; Light job
.set LJ_N, 0                        ; the nine chunks; the first field links unused ones
.set LJ_MASKS, 72                   ; u32[9] sections to mesh again per chunk
.set LJ_SECT, 108                   ; u32 sections of the chunk itself with new light
.set LJ_FIRST, 112                  ; u32 no light yet: written in place, nothing to compare
.set LJ_HOT, 116
.set LJ_COPY, 128                   ; a chunk: copy of the blocks, and the new light
.set LJ_SIZE, LJ_COPY + CH_SIZE

; Mesh job
.set MJ_N, 0
.set MJ_MASK, 72                    ; u32 sections
.set MJ_EPOCH, 76
.set MJ_NEXT, 80
.set MJ_GROUP, 88                   ; u32 part of an edit
.set MJ_OUT, 96                     ; MO[NSECT]
.set MJ_SIZE, MJ_OUT + NSECT*MO_SIZE

; Parked chunk
.set PK_CHUNK, 0
.set PK_SAVING, 8                   ; u32
.set PK_SFAIL, 12                   ; u32 as R_SFAIL
.set PK_RETRY, 16                   ; earliest time of the next try
.set PK_SIZE, 32

; Module state
.set ST_CENTER, 0                   ; i32 chunk x, z. Workers have their own, `views`, to skip loads that came too late.
.set ST_RADIUS, 8                   ; i32
.set ST_THREADS, 12
.set ST_RUN, 16
.set ST_RECENTER, 20                ; the rings must be computed again
.set ST_NORDER, 24                  ; entries of `order`
.set ST_NDRAW, 28                   ; those of ring 0, which come first
.set ST_NGEN, 32                    ; jobs under way, by kind
.set ST_NLIGHT, 36
.set ST_NMESH, 40                   ; including results not uploaded
.set ST_NSAVE, 44
.set ST_NHOTL, 48                   ; light jobs of edits
.set ST_NGROUP, 52                  ; unfinished mesh jobs of the current edit group
.set ST_GENCAP, 56                  ; most load jobs at once
.set ST_GENFULL, 60                 ; the cap held something back
.set ST_HOTWAIT, 64                 ; updates an edit group has waited to start
.set ST_SWEEP, 68                   ; records left to look at for unloading
.set ST_SWPOS, 72
.set ST_AGAIN, 76                   ; something was still in use, sweep once more
.set ST_FLUSHID, 80
.set ST_FAILS, 84                   ; failed saves in this flush
.set ST_NPARK, 88
.set ST_PARKCAP, 92
.set ST_NCHUNKS, 96                 ; in the map
.set ST_DRAWN, 100
.set ST_QUADS, 104
.set ST_SAVEBAD, 108                ; the last save failed (logged once)
.set ST_NLOGGED, 112
.set ST_PARK, 120
.set ST_POOL, 128                   ; unused light jobs
.set ST_UPHEAD, 136                 ; mesh results to upload, oldest first
.set ST_UPTAIL, 144
.set ST_GROUP, 152                  ; results of the current edit group
.set ST_STARTEND, 160               ; time after which this update starts no more jobs
.set ST_LATE, 168                   ; u32 that time has come
.set ST_ASAVE, 172                  ; u32 a save in the background is under way
.set ST_ASLEFT, 176                 ; u32 records it has not looked at yet
.set ST_ASRES, 180                  ; i32 0, or -1 once a save has failed
.set ST_LOGGED, 184                 ; damaged chunks already reported
.set MAX_LOGGED, 64
.set ST_NEXTRA, ST_LOGGED + MAX_LOGGED*8 ; records beyond the first NUM_SLOTS
.set ST_NSERVED, ST_NEXTRA + 8      ; entries of `served`
.set ST_NEWAREAS, ST_NSERVED + 4    ; they have changed since the rings were computed
.set ST_TURN, ST_NSERVED + 8        ; whose chunks come first
.set ST_NSLOTS, ST_NSERVED + 12     ; room in `areas`, 0 until the first one
.set ST_NGORDER, ST_NSERVED + 16    ; entries of `gorder`, 0 until the first guest
.set ST_SIZE, ST_NSERVED + 24

; Surroundings other than the player's, by slot: 0 to 7 the guests of an open world, 8 the level itself (the dragon's
; island), from 9 on what a ticket holds: what is wanted and what is served, i32 chunk x, z, radius each (0 none). The list
; grows as it is needed, up to MAX_SLOTS
.set MAX_SLOTS, 65536
.set GA_WANT, 0
.set GA_HAVE, 12
.set GA_SIZE, 24
.set AR_SIZE, 12                    ; an entry of `served`: i32 x, z, radius
.set SCAN_AREAS, 8

.globl _stream_lit_fn
.zerofill __DATA,__common,_stream_lit_fn,8,3 ; fn(chunk*, w1 sections): new light is in, in the player's level. While guests are there (servechunk.s)
.globl _stream_fill_fn
.zerofill __DATA,__common,_stream_fill_fn,8,3 ; fn(chunk*) fills a new chunk instead of _gen_chunk, on a worker. Changes only without chunks
.globl _stream_ahead
.zerofill __DATA,__bss,_stream_ahead,4,2 ; u32 dimension + 1 of a level whose chunks are loaded before those the player's level waits for (wormhole.s), 0 none
.zerofill __DATA,__bss,st,ST_SIZE,4
.set TIDY_AFTER, 60                 ; updates
.zerofill __DATA,__bss,tidy,4,2     ; u32 updates at rest until freed memory goes back, 0 nothing to give back
.zerofill __DATA,__bss,rec0,NUM_SLOTS*R_SIZE,7 ; empty ones, until _stream_init
.data
.p2align 3
recs: .quad rec0                    ; the level's own from then on (own_recs)
.text
.zerofill __DATA,__bss,remote,4,2   ; 1 = a server gives and takes the chunks: no loading, no saving
; Offsets from the centre in rings 0..2, nearest first: i8 dx, i8 dz, u8 ring, 0
.zerofill __DATA,__bss,order,(2*SPAN+1)*(2*SPAN+1)*4,4
.zerofill __DATA,__bss,areas,8,3    ; allocated (more): GA[ST_NSLOTS], and room for twice as many AR. 0 without any
.zerofill __DATA,__bss,served,16,3  ; two pointers into it: AR[ST_NSERVED], GA_HAVE of those who have one, then the other half, unused
; What is wanted in each dimension, for the workers: `st`, `served` and the like are those of the level in place, and that may change
; while a job runs (publish)
.set VW_CENTER, 0                   ; i32 chunk x, z
.set VW_RADIUS, 8
.set VW_N, 12
.set VW_LIST, 16                    ; AR[VW_N]. In front of it (-16) the list before, which a worker may still read: `unshare` frees them
.set VW_CAP, 24                     ; its room
.set VW_SIZE, 128
.zerofill __DATA,__bss,views,4*VW_SIZE,4
; Results that came while another level than theirs was in place, and chunks a frame had no time for, by dimension: first, last. A JB
; each, then the next one, then how near a chunk is
.zerofill __DATA,__bss,later,4*16,3
.zerofill __DATA,__bss,put_off,4,2  ; u32 chunks take_chunks has left there, of the level in place. Only for the rest of its update
.globl _stream_take
.data
.p2align 2
_stream_take: .long T_TAKE          ; tests change it: 0 is one chunk with each update
.text
; Offsets from a guest, nearest first: i8 dx, i8 dz, u8 smallest radius that has it inside, u8 smallest that has it one step
; outside
.zerofill __DATA,__bss,gorder,(2*SPAN+1)*(2*SPAN+1)*4,4
; Draw lists. The translucent one is filled from its end.
.set MAX_DRAWS, (2*MAX_RADIUS+1)*(2*MAX_RADIUS+1)*NSECT
.zerofill __DATA,__bss,opaque,MAX_DRAWS*DR_SIZE,4
.zerofill __DATA,__bss,translucent,MAX_DRAWS*DR_SIZE,4

; Lists of the opaque quads of a section that can face the camera, six u16 indices each, in the order of the mesh. What is left
; out the GPU would cull, so the picture stays the same, also where two quads have the same depth and the later one wins.
; A section without a list that fits is drawn whole: always right, so lists may come late.
; They lie in one ring (_gfx_lists), written at its head. A list is gone once the head comes near it again. At most one batch is
; written for each frame given to the GPU, and LS_SLACK is more than four batches, so nothing a frame in flight reads is
; written over.
.set DR_LIST, 24                    ; as in gfx.s: 0, else 1 + place in the ring in 16 bytes
.set MH_LPOS, MH_OQUADS+4           ; u32 low half of where the list begins, in 16 bytes, counted over all that was ever written
.set MH_LINFO, MH_TQUADS+4          ; u32 its quads | directions << 14 | high part of the place << 21. 0: no list
.set LS_PTR, 0                      ; the ring or NULL
.set LS_HEAD, 8                     ; u64 where the next list goes, in 16 bytes since the start
.set LS_CAP, 16                     ; u32 size of the ring in 16 bytes, a power of two
.set LS_LIVE, 20                    ; u32 how far behind the head a list can still be used
.set LS_LOG, 24                     ; u32 log2 of its bytes
.set LS_DONE, 28                    ; u32 _gfx_submits at the last batch
.set LS_MAY, 32                     ; u32 this call may write one
.set LS_NTODO, 36
.set LS_TODO, 48                    ; {MH*, u32 directions, 0}[MAX_TODO]
.set MAX_TODO, 256
.set LS_SIZE, LS_TODO + 16*MAX_TODO
.set LS_BATCH, 16384                ; quads looked at in a batch; the last section may go beyond
.set LS_SLACK, 1 << 18              ; a batch is under 40,000: 32,767 quads of 12 bytes, a gap at the end of the ring, rounding
.set LIST_QUADS, 16383              ; most quads u16 indices reach
.set DIR_OTHER, 64                  ; tilted, moving, small or sticking out: always listed
.set DIR_ALL, 127
.zerofill __DATA,__bss,lists,LS_SIZE,4
.section __TEXT,__const
.p2align 4
; Directions by the axis x, y, z of the normal: 1 down, 2 up, 4 north, 8 south, 16 west, 32 east
dir_pos: .long 32, 2, 8, 0
dir_neg: .long 16, 1, 4, 0
tb_yzx: .byte 4,5,6,7, 8,9,10,11, 0,1,2,3, 12,13,14,15
tb_zxy: .byte 8,9,10,11, 0,1,2,3, 4,5,6,7, 12,13,14,15
quad_ix: .short 0, 1, 2, 0, 2, 3, 0, 0
quad_ext: .short 256, 256, 256, -1  ; the last lane is no coordinate
.text

; Internal functions keep these for the whole module: x28 = st, x27 = what recs points to.
.macro BASES
    ADR x28, st
    RECS x27
.endm
.macro RECS r
    adrp \r, recs@PAGE
    ldr \r, [\r, recs@PAGEOFF]
.endm
; \w = the number of records, from \st
.macro NRECS w, st=x28
    ldr \w, [\st, #ST_NEXTRA]
    add \w, \w, #NUM_SLOTS
.endm
; Empties the place of a record, so that no chunk's fits. Clobbers x17.
.macro NOWHERE r
    mov w17, #0x80000000
    str x17, [\r, #R_X]
.endm
; \r = the record of chunk (\cx,\cz), or if it has none another one of its slot: compare R_X and R_Z. Clobbers x\t, x16, x17 and the flags.
.macro REC r, cx, cz, t, base=x27
    and w\t, \cx, #(MAP_DIM-1)
    bfi w\t, \cz, #6, #6
    add \r, \base, x\t, lsl #R_SHIFT
    ldr w17, [\r, #R_NEXT]
    cbz w17, 99f                    ; nearly always
    mov w16, \cx
    mov w17, \cz
    orr x16, x16, x17, lsl #32
98: ldr x17, [\r, #R_X]
    cmp x17, x16
    b.eq 99f
    ldr w17, [\r, #R_NEXT]
    cbz w17, 99f
    add \r, \base, x17, lsl #R_SHIFT
    b 98b
99:
.endm
; Adds \n to counter \f. Clobbers w9.
.macro COUNT f, n
    ldr w9, [x28, #\f]
    add w9, w9, #\n
    str w9, [x28, #\f]
.endm
; Goes to \to in a server's world. Clobbers x\t.
.macro IF_REMOTE t, to
    adrp x\t, remote@PAGE
    ldr w\t, [x\t, remote@PAGEOFF]
    cbnz w\t, \to
.endm
; Goes to \to if the clock has passed \t. Calls, so everything caller-saved dies.
.macro IF_LATE t, to
    bl _rt_time_ns
    cmp x0, \t
    b.hs \to
.endm

; ---------------------------------------------------------------- jobs, on worker threads

; gen_job(x0 = cx | cz << 32) -> the finished chunk, bit 0 set if its save was damaged; 0 if all players
; have moved so far away that it is not worth starting; 2 if it is not saved and its level has no generator
.p2align 2
gen_job:
    ENTER
    mov x19, x0
    lsr x22, x19, #32
    bl _dim_here                    ; where it was asked for
    mov w23, w0
    ADR x10, views
    add x10, x10, x0, lsl #7
    mov w0, w19
    mov w1, w22
    bl ring_view                    ; an area that changes right now is no harm: scan asks again
    cmp w0, #3
    mov x0, #0
    b.hi 9f
    mov w0, w19
    mov w1, w22
    bl _chunk_new
    mov x20, x0
    str w23, [x20, #CH_DIM]         ; not that of the level in place. gen_done says CH_LFLAGS
    mov w0, w19
    mov w1, w22
    bl _save_absent                 ; a new place has no save to open and read
    mov w21, #0
    cbnz w0, 3f
    mov x0, x20
    bl _save_load_chunk
    mov w21, w0
    cmp w0, #1
    b.ne 3f
    mov x0, x20
    GOT x16, _sg_loaded             ; its structures that bring their own mobs
    blr x16
    b 1f
3:  ADR x9, _dim_player             ; it changes only while no job runs
    ldr w9, [x9]
    cmp w9, w23
    b.eq 4f
    GOT x16, _gen_world             ; another level may be without
    blr x16
    cbnz x0, 2f
    mov x0, x20
    bl _chunk_free
    mov x0, #2                      ; not there
    b 9f
4:  mov x0, x20
    ADR x16, _stream_fill_fn
    ldr x16, [x16]
    cbz x16, 2f
    blr x16
    b 1f
2:  mov x0, x20
    bl _gen_chunk
    cbz w0, 8f
    str wzr, [x20, #CH_MODIFIED]
    ; Saved at once, on this thread: what its neighbours' trees left in it cannot be made again for it alone. If the
    ; disk refuses, it goes when the player does.
    mov x0, x20
    bl _save_chunk
    mov x0, x20
    GOT x16, _sg_flush              ; and what placing this chunk's pieces of structures changed in them
    blr x16
1:  stp wzr, wzr, [x20, #CH_STATE]  ; and CH_PINS
    stp wzr, wzr, [x20, #CH_DIRTY]  ; and CH_LDIRTY
    str wzr, [x20, #CH_MODIFIED]
    orr x0, x20, x21, lsr #31
    b 9f
8:  mov x0, x20
    GOT x16, _sg_flush              ; the player has left the place
    blr x16
    mov x0, x20
    bl _chunk_free
    mov x0, #0
9:  LEAVE

; light_job(LJ*): new light for the middle chunk, and which sections it changes
.p2align 2
light_job:
    ENTER 80
    mov x19, x0
    ldr w9, [x19, #LJ_FIRST]
    cbz w9, 1f
    bl _light_chunk
    b 9f
    ; Light a copy of the chunk. If an edit changes a block meanwhile, the chunk is lit again.
1:  ldr x20, [x19, #LJ_N+4*8]
    add x21, x19, #LJ_COPY
    ldp q0, q1, [x19]
    ldp q2, q3, [x19, #32]
    ldr x9, [x19, #64]
    stp q0, q1, [sp]
    stp q2, q3, [sp, #32]
    str x9, [sp, #64]
    str x21, [sp, #4*8]
    ldr w9, [x20, #CH_MAXY]
    str w9, [x21, #CH_MAXY]
    ldr x9, [x20, #CH_LVL]
    str x9, [x21, #CH_LVL]
    ldr w9, [x20, #CH_LFLAGS]
    str w9, [x21, #CH_LFLAGS]
    add x0, x21, #CH_BLOCKS
    add x1, x20, #CH_BLOCKS
    MOV32 x2, WORLD_H*512
    bl _memcpy
    mov x0, sp
    bl _light_chunk

    ; Compare layer by layer. w3-w11 collect the sections per neighbour, in the order of n: a change
    ; within LIGHT_REACH of a side matters to the chunk there, one near a section's top or bottom to
    ; the section there. w12 collects the sections that really changed.
    MOV32 x9, CH_LIGHT
    add x0, x20, x9
    add x1, x21, x9
.irp r, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13
    mov w\r, #0
.endr
.if LIGHT_REACH - 1
    .error "the comparison looks at the outermost row and column only"
.endif
2:  ldr q0, [x0]                    ; north row
    ldr q4, [x1]
    ldr q2, [x0, #240]              ; south row
    ldr q5, [x1, #240]
    eor v0.16b, v0.16b, v4.16b
    eor v2.16b, v2.16b, v5.16b
    movi v1.16b, #0                 ; all rows
    mov w14, #4
3:  ld1 {v16.16b-v19.16b}, [x0], #64
    ld1 {v20.16b-v23.16b}, [x1], #64
    eor v16.16b, v16.16b, v20.16b
    eor v17.16b, v17.16b, v21.16b
    eor v18.16b, v18.16b, v22.16b
    eor v19.16b, v19.16b, v23.16b
    orr v16.16b, v16.16b, v17.16b
    orr v18.16b, v18.16b, v19.16b
    orr v1.16b, v1.16b, v16.16b
    orr v1.16b, v1.16b, v18.16b
    subs w14, w14, #1
    b.ne 3b
    umaxv b3, v1.16b
    fmov w14, s3
    cbz w14, 5f
    lsr w15, w13, #4
    mov w16, #1
    lsl w16, w16, w15
    orr w12, w12, w16
    and w15, w13, #15
    cmp w15, #0
    lsr w14, w16, #1
    csel w14, w14, wzr, eq
    cmp w15, #15
    lsl w15, w16, #1
    csel w15, w15, wzr, eq
    orr w16, w16, w14
    orr w16, w16, w15
.macro BAND v, west, mid, east
    umov w14, \v\().b[0]
    cmp w14, #0
    csel w15, w16, wzr, ne
    orr \west, \west, w15
    umaxv b3, \v\().16b
    fmov w14, s3
    cmp w14, #0
    csel w15, w16, wzr, ne
    orr \mid, \mid, w15
    umov w14, \v\().b[15]
    cmp w14, #0
    csel w15, w16, wzr, ne
    orr \east, \east, w15
.endm
    BAND v0, w3, w4, w5
    BAND v1, w6, w7, w8
    BAND v2, w9, w10, w11
5:  add w13, w13, #1
    cmp w13, #WORLD_H
    b.ne 2b
    mov x14, x19
.irp r, 3, 4, 5, 6, 7, 8, 9, 10, 11
    and w\r, w\r, #ALL
    str w\r, [x14, #LJ_MASKS]
    add x14, x14, #4
.endr
    str w12, [x19, #LJ_SECT]
9:  mov x0, #0
    LEAVE

; mesh_job(MJ*): meshes the sections in MJ_MASK
.p2align 2
mesh_job:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ldr w20, [x19, #MJ_MASK]
1:  cbz w20, 9f
    rbit w9, w20
    clz w1, w9
    sub w9, w20, #1
    and w20, w20, w9
    add x2, x19, #MJ_OUT
    add x2, x2, x1, lsl #5          ; MO_SIZE
    mov x0, x19
    bl _mesh_section
    b 1b
9:  mov x0, #0
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- job results

; start(x0 fn, x1 argument, w2 priority): submits a job. If the workers are stopped the work is done
; here and now, which matters for saves at the end of the game. Then its result has been handled when
; this returns, so callers finish their own bookkeeping first.
.p2align 2
start:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    MOV32 x3, TAG
    stp x0, x1, [sp, #16+JB_FN]
    stp xzr, x3, [sp, #16+JB_A1]
    mov w4, w2
    mov x2, #0
    bl _jobs_submit
    cbz w0, 1f
    ; Waking a worker costs microseconds, so a hundred jobs in one update are noticeable
    bl _rt_time_ns
    ldr x9, [x28, #ST_STARTEND]
    cmp x0, x9
    cset w9, hi
    str w9, [x28, #ST_LATE]
    b 9f
1:  ldp x9, x0, [sp, #16+JB_FN]
    blr x9
    str x0, [sp, #16+JB_RESULT]
    add x0, sp, #16
    bl handle
9:  ldp x29, x30, [sp], #64
    ret

; is_chunk(x0 JB*) -> z clear: a finished chunk that has to go into the map. Uses x9-x11
.p2align 2
is_chunk:
    ldp x9, x10, [x0, #JB_TAG]      ; and JB_RESULT
    MOV32 x11, TAG
    cmp x9, x11
    b.ne 1f
    ldr x9, [x0, #JB_FN]
    ADR x11, gen_job
    cmp x9, x11
    b.ne 1f
    cmp x10, #2                     ; 0 and 2: there is none
    cset w9, hi
    tst w9, w9
    ret
1:  cmp x9, x9
    ret

; poll_all() -> w0 number of finished jobs taken, of the level in place only: those of another wait for it in `later`. Results of
; other modules' jobs are dropped.
; poll_off(): the same, but finished chunks wait there too, for take_chunks. Their records say "being loaded" until then, as if the
; job still ran, and it counts in ST_NGEN: so nobody has to know. For what happens every frame; who waits for all jobs uses poll_all.
.p2align 2
poll_off:
    mov w0, #1
    b 1f
poll_all:
    mov w0, #0
1:  stp x29, x30, [sp, #-96]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #80]
    mov w19, #0
    mov w21, w0
    ADR x9, _dim_place
    ldr w9, [x9]
    ADR x22, later
    add x22, x22, x9, lsl #4        ; where the pointer to the next one is
1:  ldr x20, [x22]
    cbz x20, 2f
    cbz w21, 3f
    mov x0, x20
    bl is_chunk
    b.eq 3f
    add x22, x20, #JB_SIZE
    b 1b
3:  ldr x9, [x20, #JB_SIZE]
    str x9, [x22]
    add w19, w19, #1
    mov x0, x20
    bl handle
    mov x0, x20
    bl _rt_free
    b 1b
2:  bl later_end
7:  add x0, sp, #32
    bl _jobs_poll
    cbz w0, 9f
    ldr w20, [sp, #32+JB_DIM]
    ADR x9, _dim_place
    ldr w9, [x9]
    cmp w9, w20
    b.ne 4f
    cbz w21, 8f
    add x0, sp, #32
    bl is_chunk
    b.ne 5f
8:  add w19, w19, #1
    add x0, sp, #32
    bl handle
    b 7b
4:  ldr x9, [sp, #32+JB_TAG]
    MOV32 x10, TAG
    cmp x9, x10
    b.ne 7b
5:  mov x0, #JB_SIZE+16
    bl _rt_alloc                    ; zeroed
    ldp q0, q1, [sp, #32]
    ldr q2, [sp, #64]
    stp q0, q1, [x0]
    str q2, [x0, #32]
    ADR x10, later
    add x10, x10, x20, lsl #4
    ldp x9, x11, [x10]
    cbz x9, 5f
    str x0, [x11, #JB_SIZE]
    b 6f
5:  str x0, [x10]
6:  str x0, [x10, #8]
    b 7b
9:  mov w0, w19
    ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #80]
    ldp x29, x30, [sp], #96
    ret

; later_end(): finds the last one again, after some were taken out. Uses x9-x11
.p2align 2
later_end:
    ADR x9, _dim_place
    ldr w9, [x9]
    ADR x10, later
    add x10, x10, x9, lsl #4
    ldr x9, [x10]
    str x9, [x10, #8]
1:  cbz x9, 2f
    str x9, [x10, #8]
    ldr x9, [x9, #JB_SIZE]
    b 1b
2:  ret

; take_chunks(w0 ns) -> x0 how long it took: puts chunks poll_off has put off into the map. All that are next to the player or a guest, so that
; nobody stands in or runs into one that is not there although it is finished; and those nobody wants any more, which are only freed and
; would hold up their places. Then the nearest first until the time is up, one at least. After recenter: it goes by where he is now.
; A row of the edge comes with every chunk he passes, 53 at once at 24 chunks, and each takes 0.1 to 0.6 ms: all of them in one
; frame took 7 to 11.
.p2align 2
take_chunks:
    ENTER
    ADR x9, put_off
    str wzr, [x9]
    ADR x9, _dim_place
    ldr w9, [x9]
    ADR x20, later
    add x20, x20, x9, lsl #4
    ldr x9, [x20]
    cbz x9, 8f
    mov w19, w0
    bl _rt_time_ns
    mov x25, x0
    mov w24, #0                     ; left
    mov x21, x20
1:  ldr x22, [x21]
    cbz x22, 4f
    ldp w0, w1, [x22, #JB_A0]
    bl ring_at
    cmp w0, #3
    b.hi 2f
    ldp w0, w1, [x22, #JB_A0]
    bl how_near
    str w0, [x22, #JB_SIZE+8]
    cmp w0, #NEAR_TAKE
    b.ls 2f
    add w24, w24, #1
    add x21, x22, #JB_SIZE
    b 1b
2:  bl take_one
    b 1b
4:  cbz w24, 7f
    ; Twice the time from 128 on, three times from 192 and so on: or whoever flies very fast leaves them behind for good
    lsr w9, w24, #6
    cmp w9, #1
    csinc w9, w9, wzr, hi
    umaddl x19, w9, w19, x25
    ; The nearest, and of equals the one that was finished first
41: mov x21, #0
    mov w10, #-1
    mov x11, x20
5:  ldr x12, [x11]
    cbz x12, 6f
    ldr w13, [x12, #JB_SIZE+8]
    cmp w13, w10
    csel w10, w13, w10, lo
    csel x21, x11, x21, lo
    add x11, x12, #JB_SIZE
    b 5b
6:  ldr x22, [x21]
    bl take_one
    sub w24, w24, #1
    cbz w24, 7f
    IF_LATE x19, 7f
    b 41b
7:  ADR x9, put_off
    str w24, [x9]
    bl later_end
    bl _rt_time_ns
    sub x0, x0, x25
    LEAVE
8:  mov x0, #0
    LEAVE

; take_one(x21 where the pointer to it is, x22 the one): out of the list and into the map
.p2align 2
take_one:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x9, [x22, #JB_SIZE]
    str x9, [x21]
    mov x0, x22
    bl gen_done
    mov x0, x22
    bl _rt_free
    ldp x29, x30, [sp], #16
    ret

; how_near(w0 cx, w1 cz) -> w0 square of its distance to the player's chunk or to the nearest guest's, in chunks; 0xfffffffe without
; any. Leaf, uses x0-x8
.p2align 2
how_near:
    mov w8, #-2
    ldr w2, [x28, #ST_RADIUS]
    cmp w2, #0
    b.le 1f
    ldp w3, w4, [x28, #ST_CENTER]
    sub w3, w3, w0
    sub w4, w4, w1
    mul w3, w3, w3
    madd w8, w4, w4, w3
1:  ldr w2, [x28, #ST_NSLOTS]
    cbz w2, 9f
    mov w5, #8                      ; the guests
    cmp w2, w5
    csel w2, w2, w5, lo
    ADR x7, areas
    ldr x7, [x7]
2:  ldp w3, w4, [x7]                ; GA_WANT
    ldr w5, [x7, #8]
    add x7, x7, #GA_SIZE
    cbz w5, 3f
    sub w3, w3, w0
    sub w4, w4, w1
    mul w3, w3, w3
    madd w3, w4, w4, w3
    cmp w3, w8
    csel w8, w3, w8, lo
3:  subs w2, w2, #1
    b.ne 2b
9:  mov w0, w8
    ret
.if JB_SIZE - 48
    .error "poll_all copies 48 bytes"
.endif

; handle(x0 JB*): takes in one result
.p2align 2
handle:
    ldr x9, [x0, #JB_TAG]
    MOV32 x10, TAG
    cmp x9, x10
    b.ne 9f
    ldr x9, [x0, #JB_FN]
    ADR x10, mesh_job
    cmp x9, x10
    b.eq mesh_done
    ADR x10, light_job
    cmp x9, x10
    b.eq light_done
    ADR x10, gen_job
    cmp x9, x10
    b.eq gen_done
    ADR x10, _save_chunk
    cmp x9, x10
    b.eq save_done
    ADR x10, frozen_job
    cmp x9, x10
    b.eq frozen_done
9:  ret

; ring_at(w0 cx, w1 cz) -> w0 smallest ring of the chunk around anyone, w1 the one around the player. A guest needs no meshes,
; so his rings start with 1: light within his radius, blocks one step further, and one more is kept. Uses x0-x13.
; In the level in place. ring_view(also x10 its record in `views`): in that one, on any thread.
.p2align 2
ring_at:
    ADR x11, _dim_place
    ldr w11, [x11]
    ADR x10, views
    add x10, x10, x11, lsl #7
ring_view:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w12, w0
    mov w13, w1
    ldp w2, w3, [x10, #VW_CENTER]
    sub w0, w0, w2
    sub w1, w1, w3
    ldr w2, [x10, #VW_RADIUS]
    add x9, x10, #VW_N
    ldar w9, [x9]                   ; first the number, then the list: that one has room for as many
    ldr x11, [x10, #VW_LIST]
    bl ring_in
    mov w1, w0
    cbz w9, 9f
    mov w8, w0
    mov w10, w0
1:  ldp w0, w1, [x11], #8
    ldr w2, [x11], #4
    sub w0, w12, w0
    sub w1, w13, w1
    add w3, w2, #3                  ; most are far away: outside ring 3 in the square around it already
    add w4, w0, w3
    add w5, w1, w3
    lsl w3, w3, #1
    cmp w4, w3
    ccmp w5, w3, #2, ls
    b.hi 2f
    bl ring_in
    add w0, w0, #1
    cmp w0, w10
    csel w10, w0, w10, lo
2:  subs w9, w9, #1
    b.ne 1b
    mov w0, w10
    mov w1, w8
9:  ldp x29, x30, [sp], #16
    ret
.if VW_SIZE - 128
    .error "views are found by a shift"
.endif

; publish(): the centre, the radius and what is served of the level in place, for ring_at and the workers. After every change. A
; worker that reads meanwhile sees no area, or whole ones; what it starts too much or too little scan and gen_done put right.
.p2align 2
publish:
    ADR x9, _dim_place
    ldr w9, [x9]
    ADR x10, views
    add x10, x10, x9, lsl #7
    str wzr, [x10, #VW_N]
    dmb ish
    ldr x9, [x28, #ST_CENTER]
    str x9, [x10, #VW_CENTER]
    ldr w9, [x28, #ST_RADIUS]
    str w9, [x10, #VW_RADIUS]
    ldr w9, [x28, #ST_NSERVED]
    cbz w9, 9f
    ldr w12, [x10, #VW_CAP]         ; `more` has made room for all
    cmp w9, w12
    csel w9, w9, w12, lo
    ADR x11, served
    ldr x11, [x11]
    ldr x12, [x10, #VW_LIST]
    mov w13, w9
1:  ldr x14, [x11], #8
    ldr w15, [x11], #4
    str x14, [x12], #8
    str w15, [x12], #4
    subs w13, w13, #1
    b.ne 1b
    add x10, x10, #VW_N
    stlr w9, [x10]
9:  ret

; more(w0 slot) -> w0 0, or -1 without memory: makes room for that slot, in the level in place and in what the workers see
; of it. Nothing has changed if it fails.
.p2align 2
more:
    ENTER
    ldr w20, [x28, #ST_NSLOTS]
    mov w21, w20
    cmp w21, #0
    mov w9, #16
    csel w21, w21, w9, ne
1:  cmp w21, w0
    b.hi 2f
    lsl w21, w21, #1
    b 1b
2:  mov w0, w21
    mov w1, #GA_SIZE + 2*AR_SIZE
    bl _calloc
    cbz x0, 8f
    mov x22, x0
    add w0, w21, #2                 ; 16 bytes in front
    mov w1, #AR_SIZE
    bl _calloc
    cbz x0, 7f
    mov x23, x0
    ADR x24, areas
    ldr x25, [x24]
    mov x0, x22
    mov x1, x25
    mov w9, #GA_SIZE
    umull x2, w20, w9
    cbz x2, 3f
    bl _memcpy
3:  mov w9, #GA_SIZE
    umaddl x26, w21, w9, x22        ; the first half for `served`
    ADR x19, served
    ldr x1, [x19]
    ldr w9, [x28, #ST_NSERVED]
    mov w10, #AR_SIZE
    umull x2, w9, w10
    mov x0, x26
    cbz x2, 4f
    bl _memcpy
4:  mov w9, #AR_SIZE
    umaddl x9, w21, w9, x26
    stp x26, x9, [x19]
    str x22, [x24]
    str w21, [x28, #ST_NSLOTS]
    mov x0, x25
    bl _free                        ; no worker reads that one
    ADR x9, _dim_place
    ldr w9, [x9]
    ADR x10, views
    add x10, x10, x9, lsl #7
    str wzr, [x10, #VW_N]
    dmb ish
    ldr x9, [x10, #VW_LIST]
    str x9, [x23], #16
    str x23, [x10, #VW_LIST]
    str w21, [x10, #VW_CAP]
    bl publish
    mov w0, #0
    LEAVE
7:  mov x0, x22
    bl _free
8:  mov w0, #-1
    LEAVE

; unshare(): the level in place has no areas any more, and none of its jobs runs: gives their memory back
.p2align 2
unshare:
    ENTER
    ADR x19, areas
    ldr x0, [x19]
    str xzr, [x19]
    bl _free
    ADR x9, served
    stp xzr, xzr, [x9]
    str wzr, [x28, #ST_NSLOTS]
    str wzr, [x28, #ST_NSERVED]
    ADR x9, _dim_place
    ldr w9, [x9]
    ADR x10, views
    add x10, x10, x9, lsl #7
    ldr x20, [x10, #VW_LIST]
    str wzr, [x10, #VW_N]
    str wzr, [x10, #VW_CAP]
    str xzr, [x10, #VW_LIST]
1:  cbz x20, 2f
    sub x0, x20, #16
    ldr x20, [x0]
    bl _free
    b 1b
2:  LEAVE

; ring_of(w0 dx, w1 dz from the centre) -> w0 ring 0..3, or 4 for outside. Leaf, uses x0-x7.
; ring_in(w0 dx, w1 dz, w2 radius): around another place
.p2align 2
ring_of:
    ldr w2, [x28, #ST_RADIUS]
ring_in:
    tbnz w2, #31, 8f                ; shutting down: everything is outside
    cmp w0, #0
    cneg w0, w0, mi
    cmp w1, #0
    cneg w1, w1, mi
    mul w2, w2, w2
    mov w3, #0
1:  mul x4, x0, x0
    madd x4, x1, x1, x4
    cmp x4, x2
    b.ls 9f
    subs w0, w0, #1
    csel w0, w0, wzr, pl
    subs w1, w1, #1
    csel w1, w1, wzr, pl
    add w3, w3, #1
    cmp w3, #4
    b.ne 1b
    adrp x2, remote@PAGE            ; what the server gave stays until the server takes it away
    ldr w2, [x2, remote@PAGEOFF]
    sub w3, w3, w2
    b 9f
8:  mov w3, #4
9:  mov w0, w3
    ret

; pin9(x0 chunk *n[9], w1 change): adds to CH_PINS of all nine. Leaf, uses x0-x3.
.p2align 2
pin9:
    mov w2, #9
1:  ldr x3, [x0], #8
    ldr w4, [x3, #CH_PINS]
    add w4, w4, w1
    str w4, [x3, #CH_PINS]
    subs w2, w2, #1
    b.ne 1b
    ret

; own_recs(): the level gets its records, if it has none yet
.p2align 2
own_recs:
    ADR x9, recs
    ldr x10, [x9]
    ADR x11, rec0
    cmp x10, #0
    ccmp x10, x11, #4, ne
    b.eq 1f
    ret
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, #0                      ; pages nobody touches cost nothing. malloc could give a used block, which it clears: 7 MB for good
    mov x1, #RECS_BYTES
    mov w2, #3                      ; PROT_READ | PROT_WRITE
    mov w3, #0x1002                 ; MAP_ANON | MAP_PRIVATE
    mov w4, #-1
    mov x5, #0
    bl _mmap
    cmn x0, #1
    b.eq 8f
    ADR x9, recs
    str x0, [x9]
    mov x27, x0
    str wzr, [x28, #ST_NEXTRA]
    str wzr, [x28, #ST_SWPOS]
    ldp x29, x30, [sp], #16
    ret
8:  CSTR x0, "stream: out of memory"
    bl _rt_panic

; rec_for(w0 cx, w1 cz) -> x0 the chunk's record, or an empty one of its slot, a new one if need be. 0 when there are no more. Leaf, uses
; x0-x5, x17.
.p2align 2
rec_for:
    and w2, w0, #(MAP_DIM-1)
    bfi w2, w1, #6, #6
    add x2, x27, x2, lsl #R_SHIFT
    mov x3, #0
1:  ldrb w4, [x2, #R_STATE]
    cbnz w4, 2f
    cmp x3, #0
    csel x3, x2, x3, eq
    b 3f
2:  ldp w4, w5, [x2, #R_X]
    cmp w4, w0
    ccmp w5, w1, #0, eq
    b.eq 9f
3:  ldr w4, [x2, #R_NEXT]
    cbz w4, 4f
    add x2, x27, x4, lsl #R_SHIFT
    b 1b
4:  cbnz x3, 8f
    NRECS w5
    cmp w5, #MAX_RECS
    b.hs 8f
    str w5, [x2, #R_NEXT]
    add x3, x27, x5, lsl #R_SHIFT
    sub w5, w5, #NUM_SLOTS - 1
    str w5, [x28, #ST_NEXTRA]
    NOWHERE x3
8:  mov x2, x3
9:  mov x0, x2
    ret

; room(w0 cx, w1 cz) -> x0 an empty record for a chunk whose slot has others, or 0 while one of those is about to leave, or while it loads itself
.p2align 2
room:
    ENTER
    mov w19, w0
    mov w20, w1
    and w9, w0, #(MAP_DIM-1)
    bfi w9, w1, #6, #6
    add x21, x27, x9, lsl #R_SHIFT
1:  ldrb w9, [x21, #R_STATE]
    cbz w9, 2f
    ldp w0, w1, [x21, #R_X]
    cmp w0, w19
    ccmp w1, w20, #0, eq
    b.eq 8f
    bl ring_at
    cmp w0, #3
    b.hi 8f
2:  ldr w9, [x21, #R_NEXT]
    cbz w9, 3f
    add x21, x27, x9, lsl #R_SHIFT
    b 1b
3:  mov w0, w19
    mov w1, w20
    bl rec_for
    LEAVE
8:  mov x0, #0
    LEAVE

; install(x0 chunk, w1 save job running): puts a chunk with final blocks into the map and its record
.p2align 2
install:
    ENTER
    mov x19, x0
    mov w20, w1
    ldp w21, w22, [x19, #CH_X]
    mov w0, w21
    mov w1, w22
    bl rec_for
    mov x23, x0
    cbz x0, 8f
    mov w0, w21
    mov w1, w22
    bl ring_at
    stp xzr, xzr, [x23, #16]
    stp xzr, xzr, [x23, #32]
    str xzr, [x23, #R_GONE]
    strb w1, [x23, #R_HRING]
    str x19, [x23, #R_CHUNK]
    stp w21, w22, [x23, #R_X]
    mov w9, #RS_LIVE
    strb w9, [x23, #R_STATE]
    strb w0, [x23, #R_RING]
    strb w20, [x23, #R_SJOB]
    mov w9, #1
    strb w9, [x23, #R_LREQ]
    MOV32 w9, ALL
    str w9, [x23, #R_MREQ]
    mov w9, #CS_GENERATED
    str w9, [x19, #CH_STATE]
    IF_REMOTE 9, 2f
1:  stp wzr, wzr, [x19, #CH_DIRTY]
    COUNT ST_NCHUNKS, 1
    mov x0, x19
    bl _world_add
    ; The record was free, so the place was too, unless someone else put a chunk there
    cbz x0, 7f
    bl retire
7:  ldrb w9, [x23, #R_HRING]
    cmp w9, #2
    b.hi 9f
    mov x0, x19                     ; the player's are found first
    bl _world_first
9:  mov x0, x19                     ; its block entities and ticks, if it was just loaded
    bl _save_adopt
    LEAVE
8:  CSTR x0, "stream: too many chunks"
    bl _rt_panic
2:  mov w9, #CS_LIT                 ; it came with the server's light
    str w9, [x19, #CH_STATE]
    strb wzr, [x23, #R_LREQ]
    mov w9, #1
    strb w9, [x23, #R_LIT]
    b 1b

; retire(x0 chunk outside the map): frees it, or parks it until it is saved
.p2align 2
retire:
    IF_REMOTE 9, 1f
    ldr w9, [x0, #CH_MODIFIED]
    cbnz w9, 2f
1:  b _chunk_free
2:  ENTER
    mov x19, x0
    ldp w20, w21, [x28, #ST_NPARK]  ; and ST_PARKCAP
    ldr x0, [x28, #ST_PARK]
    cmp w20, w21
    b.lo 1f
    add w21, w21, w21
    add w21, w21, #64
    lsl x1, x21, #5                 ; PK_SIZE
    bl _realloc
    cbz x0, 8f
    str x0, [x28, #ST_PARK]
    str w21, [x28, #ST_PARKCAP]
1:  add x9, x0, x20, lsl #5
    stp x19, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    COUNT ST_NPARK, 1
    LEAVE
8:  CSTR x0, "stream: out of memory"
    bl _rt_panic

; unpark(x0 PK*): takes an entry out of the list. The last entry moves into its place.
.p2align 2
unpark:
    ldr w9, [x28, #ST_NPARK]
    sub w9, w9, #1
    str w9, [x28, #ST_NPARK]
    ldr x10, [x28, #ST_PARK]
    add x10, x10, x9, lsl #5
    ldp q0, q1, [x10]
    stp q0, q1, [x0]
    ret

; gen_done(x0 JB*): a chunk is loaded or generated
.p2align 2
gen_done:
    ENTER
    ldr x19, [x0, #JB_A0]
    ldr x20, [x0, #JB_RESULT]
    COUNT ST_NGEN, -1
    lsr x21, x19, #32
    REC x22, w19, w21, 9
    stp xzr, xzr, [x22]             ; the record is free until the chunk is installed
    stp xzr, xzr, [x22, #16]
    NOWHERE x22
    cbz x20, 9f
    cmp x20, #2
    b.eq 3f
    tbz x20, #0, 1f
    and x20, x20, #~1
    mov x0, x19
    bl log_damaged
1:  mov w0, w19
    mov w1, w21
    bl ring_at
    cmp w0, #3
    b.hi 2f
    ADR x9, _lvl_main
    ldr w9, [x9, #LVL_FLAGS]
    str w9, [x20, #CH_LFLAGS]
    mov x0, x20
    mov w1, #0
    bl install
    b 9f
2:  mov x0, x20                     ; the player is gone, and nobody can have changed it
    bl _chunk_free
9:  LEAVE
3:  mov w9, #RS_ABSENT              ; so that scan does not ask again and again
    strb w9, [x22, #R_STATE]
    stp w19, w21, [x22, #R_X]
    LEAVE

; log_damaged(x0 = cx | cz << 32): once per chunk, and not more than MAX_LOGGED in all
.p2align 2
log_damaged:
    ENTER 128
    add x9, x28, #ST_LOGGED
    ldr w10, [x28, #ST_NLOGGED]
    mov w11, #0
1:  cmp w11, w10
    b.eq 2f
    ldr x12, [x9, x11, lsl #3]
    add w11, w11, #1
    cmp x12, x0
    b.ne 1b
    b 9f
2:  cmp w10, #MAX_LOGGED
    b.eq 9f
    str x0, [x9, x10, lsl #3]
    add w10, w10, #1
    str w10, [x28, #ST_NLOGGED]
    sxtw x9, w0
    asr x10, x0, #32
    stp x9, x10, [sp]
    add x0, sp, #16
    mov x1, #112
    CSTR x2, "stream: the saved chunk %d %d cannot be used, generating it again\n"
    bl _snprintf
    add x0, sp, #16
    bl _rt_log
9:  LEAVE

; light_done(x0 JB*): installs new light and marks the sections it touches
.p2align 2
light_done:
    ENTER
    ldr x19, [x0, #JB_A0]
    COUNT ST_NLIGHT, -1
    ldr w10, [x19, #LJ_HOT]
    ldr w9, [x28, #ST_NHOTL]
    sub w9, w9, w10
    str w9, [x28, #ST_NHOTL]
    ldr x20, [x19, #LJ_N+4*8]
    ldp w9, w10, [x20, #CH_X]
    REC x21, w9, w10, 11
    strb wzr, [x21, #R_LJOB]
    mov x0, x19
    mov w1, #-1
    bl pin9
    ldr w9, [x19, #LJ_FIRST]
    cbz w9, 1f
    mov w9, #CS_LIT
    str w9, [x20, #CH_STATE]
    mov w9, #1
    strb w9, [x21, #R_LIT]
    b 8f
    ; Copy the sections that changed
1:  ldr w22, [x19, #LJ_SECT]
    MOV32 x9, CH_LIGHT
    add x23, x20, x9
    add x24, x19, #LJ_COPY
    add x24, x24, x9
2:  cbz w22, 3f
    rbit w9, w22
    clz w9, w9
    sub w10, w22, #1
    and w22, w22, w10
    lsl x9, x9, #12
    add x0, x23, x9
    add x1, x24, x9
    mov x2, #4096
    bl _memcpy
    b 2b
    ; Only an edit changes light, so what is meshed already follows as part of the edit
3:  mov x22, #0
4:  ldr x9, [x19, x22, lsl #3]
    add x10, x19, x22, lsl #2
    ldr w0, [x10, #LJ_MASKS]
    cbz w0, 5f
    ldp w10, w11, [x9, #CH_X]
    REC x1, w10, w11, 12
    bl want_mesh
5:  add x22, x22, #1
    cmp x22, #9
    b.ne 4b
    ADR x9, _stream_lit_fn
    ldr x9, [x9]
    cbz x9, 8f
    ADR x10, _dim_place                 ; the guests are where the player is
    ldr w10, [x10]
    ADR x11, _dim_player
    ldr w11, [x11]
    cmp w10, w11
    b.ne 8f
    mov x0, x20
    ldr w1, [x19, #LJ_SECT]
    blr x9
8:  ldr w9, [x28, #ST_NLIGHT]       ; nothing more to light: one is enough to keep
    cbnz w9, 82f
81: ldr x0, [x28, #ST_POOL]
    cbz x0, 82f
    ldr x9, [x0]
    str x9, [x28, #ST_POOL]
    bl _free
    b 81b
82: ldr x9, [x28, #ST_POOL]
    str x9, [x19]
    str x19, [x28, #ST_POOL]
    LEAVE

; want_mesh(w0 sections, x1 record): marks them for an edit. Leaf, uses x9.
.p2align 2
want_mesh:
    ldr w9, [x1, #R_MREQ]
    orr w9, w9, w0
    str w9, [x1, #R_MREQ]
    ldrb w9, [x1, #R_MESHED]        ; without meshes yet there is nothing to swap
    cbz w9, 1f
    strb w9, [x1, #R_HOT]
1:  ret

; mesh_done(x0 JB*): queues the meshes for upload. The chunk itself stays pinned until then.
.p2align 2
mesh_done:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    ldr x19, [x0, #JB_A0]
    mov x0, x19
    mov w1, #-1
    bl pin9
    ldr x9, [x19, #MJ_N+4*8]
    ldr w10, [x9, #CH_PINS]
    add w10, w10, #1
    str w10, [x9, #CH_PINS]
    ldr w9, [x19, #MJ_GROUP]
    cbz w9, 1f
    COUNT ST_NGROUP, -1
    ldr x9, [x28, #ST_GROUP]
    str x9, [x19, #MJ_NEXT]
    str x19, [x28, #ST_GROUP]
    b 9f
1:  str xzr, [x19, #MJ_NEXT]
    ldp x9, x10, [x28, #ST_UPHEAD]
    str x19, [x28, #ST_UPTAIL]
    cbz x9, 2f
    str x19, [x10, #MJ_NEXT]
    b 9f
2:  str x19, [x28, #ST_UPHEAD]
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; frozen_done(x0 JB*): the same for a copy
.p2align 2
frozen_done:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldr x9, [x0, #JB_A0]
    ldr x10, [x9]
    str x10, [x0, #JB_A0]
    mov x0, x9
    bl _free
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    b save_done

; save_done(x0 JB*)
.p2align 2
save_done:
    ENTER
    ldr x19, [x0, #JB_A0]
    ldr w20, [x0, #JB_RESULT]       ; 0 or -1
    COUNT ST_NSAVE, -1
    ldr w9, [x19, #CH_PINS]
    sub w9, w9, #1
    str w9, [x19, #CH_PINS]
    mov x0, x19
    bl _save_snapshot_drop
    cbz w20, 1f
    COUNT ST_FAILS, 1
    str w20, [x28, #ST_ASRES]
    ldr w9, [x19, #CH_MODIFIED]     ; an edit during the save has set it to 1, which must stay
    cbnz w9, 1f
    mov w9, #2
    str w9, [x19, #CH_MODIFIED]
1:  ldr w9, [x28, #ST_SAVEBAD]
    str w20, [x28, #ST_SAVEBAD]
    cbz w20, 2f
    cbnz w9, 2f
    CSTR x0, "stream: cannot save chunks, keeping them in memory\n"
    bl _rt_log
2:  ldr w21, [x28, #ST_FLUSHID]
    ; The chunk is in the map or parked
    ldp w9, w10, [x19, #CH_X]
    REC x22, w9, w10, 11
    ldr x9, [x22, #R_CHUNK]
    cmp x9, x19
    b.ne 3f
    strb wzr, [x22, #R_SJOB]
    cbz w20, 9f
    str w21, [x22, #R_SFAIL]
    b 9f
3:  mov x0, x19
    bl find_parked
    cbz x0, 9f
    mov x22, x0
    str wzr, [x22, #PK_SAVING]
    ldr w9, [x19, #CH_MODIFIED]
    cbnz w9, 4f
    bl unpark
    mov x0, x19
    bl _chunk_free
    b 9f
4:  str w21, [x22, #PK_SFAIL]
    bl _rt_time_ns
    MOV32 x9, RETRY_NS
    add x0, x0, x9
    str x0, [x22, #PK_RETRY]
9:  LEAVE

; find_parked(x0 chunk) -> its PK* or 0. Leaf.
.p2align 2
find_parked:
    ldr x9, [x28, #ST_PARK]
    ldr w10, [x28, #ST_NPARK]
1:  cbz w10, 2f
    ldr x11, [x9, #PK_CHUNK]
    cmp x11, x0
    b.eq 3f
    add x9, x9, #PK_SIZE
    sub w10, w10, #1
    b 1b
2:  mov x9, #0
3:  mov x0, x9
    ret

; adopt(w0 cx, w1 cz) -> 1 if the chunk was parked and is back in the map
.p2align 2
adopt:
    ldr x9, [x28, #ST_PARK]
    ldr w10, [x28, #ST_NPARK]
1:  cbz w10, 2f
    ldr x11, [x9, #PK_CHUNK]
    ldp w12, w13, [x11, #CH_X]
    cmp w12, w0
    ccmp w13, w1, #0, eq
    b.eq 3f
    add x9, x9, #PK_SIZE
    sub w10, w10, #1
    b 1b
2:  mov w0, #0
    ret
3:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr w12, [x9, #PK_SAVING]
    stp x11, x12, [sp, #16]
    mov x0, x9
    bl unpark
    ldp x0, x1, [sp, #16]
    bl install
    mov w0, #1
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- meshes on the GPU

; upload(x0 MJ*): installs the meshes of one job, or drops them if the chunk's meshes were given up
; after it started. Frees the job.
.p2align 2
upload:
    ENTER
    mov x19, x0
    ldr x20, [x19, #MJ_N+4*8]
    ldr w9, [x20, #CH_PINS]
    sub w9, w9, #1
    str w9, [x20, #CH_PINS]
    COUNT ST_NMESH, -1
    ldp w9, w10, [x20, #CH_X]
    REC x21, w9, w10, 11
    strb wzr, [x21, #R_MJOB]
    ldp w22, w9, [x19, #MJ_MASK]    ; and MJ_EPOCH
    ldr w10, [x21, #R_EPOCH]
    cmp w9, w10
    cset w23, eq                    ; w23 = keep
    ldrb w11, [x21, #R_VEIL]
    cmp w11, #2
    b.ne 11f
    eor w11, w23, #1                ; given up: it has to be made once more
    strb w11, [x21, #R_VEIL]
11: cbz w23, 1f
    strb w23, [x21, #R_MESHED]
    strb w23, [x21, #R_HAVE]
1:  cbz w22, 9f
    rbit w9, w22
    clz w24, w9
    sub w9, w22, #1
    and w22, w22, w9
    add x25, x19, #MJ_OUT
    add x25, x25, x24, lsl #5       ; MO_SIZE
    add x26, x20, #CH_MESH
    add x26, x26, x24, lsl #5       ; MH_SIZE
    mov w9, #1
    lsl w24, w9, w24                ; w24 = the section's bit
    cbz w23, 2f
    str wzr, [x26, #MH_LINFO]       ; the list goes with its mesh
    mov x0, x25
    mov x1, x26
    mov w2, w24
    add x3, x21, #R_OMASK
    mov x4, x21
    bl swap
    add x0, x25, #MO_TBUF
    add x1, x26, #MH_TBUF
    mov w2, w24
    add x3, x21, #R_TMASK
    mov x4, x21
    bl swap
2:  ldr x0, [x25, #MO_OBUF]
    bl _free
    ldr x0, [x25, #MO_TBUF]
    bl _free
    b 1b
9:  mov x0, x19
    bl _rt_free
    LEAVE

; swap(x0 {buffer, u32 quads}, x1 {handle, u32 quads}, w2 section bit, x3 u32 *mask, x4 record):
; replaces one mesh. If the GPU has no memory the old one stays and the section is asked for again.
.p2align 2
swap:
    ENTER
    mov x19, x1
    mov w20, w2
    mov x21, x3
    mov x22, x4
    ldr w23, [x0, #8]
    ldr x0, [x0]
    mov w1, w23
    bl _gfx_mesh_upload
    cbnz x0, 1f
    cbz w23, 1f
    ldr w9, [x22, #R_MREQ]
    orr w9, w9, w20
    str w9, [x22, #R_MREQ]
    b 9f
1:  ldr x9, [x19]
    str x0, [x19]
    str w23, [x19, #8]
    ldr w10, [x21]
    bic w11, w10, w20
    orr w10, w10, w20
    cmp w23, #0
    csel w10, w10, w11, ne
    str w10, [x21]
    mov x0, x9
    bl _gfx_mesh_free
9:  LEAVE

; upload_group(): when all meshes of an edit are finished, installs them together
.p2align 2
upload_group:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr w9, [x28, #ST_NGROUP]
    cbnz w9, 9f
1:  ldr x0, [x28, #ST_GROUP]
    cbz x0, 9f
    ldr x9, [x0, #MJ_NEXT]
    str x9, [x28, #ST_GROUP]
    bl upload
    b 1b
9:  ldp x29, x30, [sp], #32
    ret

; upload_some(x0 deadline): installs finished meshes, one chunk at least
.p2align 2
upload_some:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
1:  ldr x0, [x28, #ST_UPHEAD]
    cbz x0, 9f
    ldr x9, [x0, #MJ_NEXT]
    str x9, [x28, #ST_UPHEAD]
    bl upload
    IF_LATE x19, 9f
    b 1b
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; free_meshes(x0 record): releases all handles of its chunk
.p2align 2
free_meshes:
    ldrb w9, [x0, #R_HAVE]
    cbnz w9, 1f
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    strb wzr, [x0, #R_HAVE]
    ldr x19, [x0, #R_CHUNK]
    add x19, x19, #CH_MESH
    mov w20, #2*NSECT               ; a handle every 16 bytes
2:  ldr x0, [x19]
    stp xzr, xzr, [x19], #16
    cbz x0, 3f
    bl _gfx_mesh_free
3:  subs w20, w20, #1
    b.ne 2b
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- moving and unloading

; recenter(): after a new centre, radius or area. Computes every ring and gives up the meshes outside the player's ring 1
; at once, so that none is kept while its neighbours unload. The sweep frees things bit by bit.
.p2align 2
recenter:
    ENTER
    mov x19, x27
    NRECS w20
    MOV32 w23, ALL
1:  ldrb w9, [x19, #R_STATE]
    cmp w9, #RS_LIVE
    b.ne 3f
    ldp w0, w1, [x19, #R_X]
    bl ring_at
    ldrb w9, [x19, #R_GONE]
    mov w10, #4
    cmp w9, #0
    csel w0, w0, w10, eq
    csel w1, w1, w10, eq
    ldrb w9, [x19, #R_HRING]
    strb w0, [x19, #R_RING]
    strb w1, [x19, #R_HRING]
    cmp w9, #1
    ccmp w1, #1, #2, ls
    b.ls 2f
    strb wzr, [x19, #R_HOT]         ; also one that comes near: its edits were not in view
    cmp w1, #1
    b.ls 2f
    strb wzr, [x19, #R_MESHED]
    str w23, [x19, #R_MREQ]
    stp wzr, wzr, [x19, #R_OMASK]   ; and R_TMASK
    ldr w9, [x19, #R_EPOCH]
    add w9, w9, #1
    str w9, [x19, #R_EPOCH]
2:  ldr w9, [x28, #ST_NEXTRA]       ; do slots have more than one? Then the player's chunks are to be found first
    cbz w9, 4f
    ldrb w9, [x19, #R_HRING]
    cmp w9, #2
    b.hi 4f
    ldr x0, [x19, #R_CHUNK]
    bl _world_first
4:  add x19, x19, #R_SIZE
    subs w20, w20, #1
    b.ne 1b
    str wzr, [x28, #ST_RECENTER]
    str wzr, [x28, #ST_NEWAREAS]
    NRECS w9
    str w9, [x28, #ST_SWEEP]
    LEAVE
3:  cmp w9, #RS_ABSENT
    b.ne 4b
    ldp w0, w1, [x19, #R_X]
    bl ring_at
    cmp w0, #3
    b.ls 4b                         ; still wanted, and still not there
    NOWHERE x19
    strb wzr, [x19, #R_STATE]
    b 4b

; serve_areas(): all that is wanted is served, after a change of the areas, of the centre or of the radius. The generator learns of it at
; once, as the next scan asks it for chunks there: it gets the whole list by slot, with holes, and so knows which ones stayed.
.p2align 2
serve_areas:
    ENTER
    ldr w21, [x28, #ST_NSLOTS]
    cbz w21, 9f
    ADR x9, served
    ldr x22, [x9, #8]               ; the new list, in the unused half
    ADR x19, areas
    ldr x19, [x19]
    mov w20, #0                     ; served
    mov w23, #0                     ; slots up to the last one in use
    mov w24, #0
1:  ldr x9, [x19]
    ldr w10, [x19, #8]
    str x9, [x19, #GA_HAVE]
    str w10, [x19, #GA_HAVE + 8]
    add w24, w24, #1
    cbz w10, 7f
    str x9, [x22], #8
    str w10, [x22], #4
    add w20, w20, #1
    mov w23, w24
7:  add x19, x19, #GA_SIZE
    subs w21, w21, #1
    b.ne 1b
    ADR x19, served
    ldr w9, [x28, #ST_NSERVED]
    cmp w9, w20
    b.ne 8f
    ldp x0, x1, [x19]
    mov w9, #AR_SIZE
    umull x2, w20, w9
    bl _memcmp
    cbz w0, 9f
8:  ldp x9, x10, [x19]              ; the halves change places
    stp x10, x9, [x19]
    str w20, [x28, #ST_NSERVED]
    mov w9, #1
    str w9, [x28, #ST_NEWAREAS]
    ldr x0, [x19, #8]               ; the half that is unused now
    mov x11, x0
    ADR x10, areas
    ldr x10, [x10]
    mov w1, w23
    cbz w23, 83f
82: ldr x12, [x10]
    ldr w13, [x10, #8]
    add x10, x10, #GA_SIZE
    str x12, [x11], #8
    str w13, [x11], #4
    subs w23, w23, #1
    b.ne 82b
83: GOT x16, _gen_areas             ; the generator of the level in place. A bl would stay with the stub below
    blr x16
    ldr w9, [x28, #ST_NGORDER]
    cbnz w9, 9f
    bl sort_gorder
9:  bl publish
    LEAVE

; sort_gorder(): fills `gorder`, in steps of one chunk of distance
.p2align 2
sort_gorder:
    ENTER
    ADR x9, gorder
    mov w10, #0                     ; distance, rounded up
    mov w11, #0                     ; entries
1:  mov w12, #-SPAN                 ; dz
2:  mov w13, #-SPAN                 ; dx
3:  mul w14, w13, w13
    madd w14, w12, w12, w14
    scvtf d0, w14
    fsqrt d0, d0
    fcvtpu w14, d0
    cmp w14, w10
    b.ne 5f
    cmp w13, #0
    cneg w14, w13, mi
    subs w14, w14, #1
    csel w14, w14, wzr, pl
    cmp w12, #0
    cneg w15, w12, mi
    subs w15, w15, #1
    csel w15, w15, wzr, pl
    mul w14, w14, w14
    madd w14, w15, w15, w14
    scvtf d0, w14
    fsqrt d0, d0
    fcvtpu w14, d0
    and w15, w13, #255
    bfi w15, w12, #8, #8
    bfi w15, w10, #16, #8
    bfi w15, w14, #24, #8
    str w15, [x9], #4
    add w11, w11, #1
5:  add w13, w13, #1
    cmp w13, #SPAN
    b.le 3b
    add w12, w12, #1
    cmp w12, #SPAN
    b.le 2b
    add w10, w10, #1
    cmp w10, #SPAN
    b.le 1b
    str w11, [x28, #ST_NGORDER]
    LEAVE

; sweep(x0 deadline): unloads chunks outside ring 3 that no job uses, and frees meshes outside the player's ring 1.
; Goes on where it stopped last time. Looks again in the next update if something was in use.
.p2align 2
sweep:
    ENTER
    mov x19, x0
1:  ldr w20, [x28, #ST_SWEEP]
    cbz w20, 9f
    ldr w9, [x28, #ST_SWPOS]
    add x21, x27, x9, lsl #R_SHIFT
    add w9, w9, #1
    NRECS w10
    cmp w9, w10
    csel w9, w9, wzr, lo
    str w9, [x28, #ST_SWPOS]
    sub w20, w20, #1
    str w20, [x28, #ST_SWEEP]
    ldrb w9, [x21, #R_STATE]
    cmp w9, #RS_LIVE
    b.ne 1b
    ldrb w9, [x21, #R_HRING]
    cmp w9, #1
    b.ls 1b
    ldrb w9, [x21, #R_RING]
    cmp w9, #3
    b.hi 2f
    ldrb w9, [x21, #R_HAVE]
    cbz w9, 1b
    mov x0, x21
    bl free_meshes
    b 3f
2:  ldr x9, [x21, #R_CHUNK]
    ldr w9, [x9, #CH_PINS]
    cbz w9, 4f
    mov w9, #1
    str w9, [x28, #ST_AGAIN]
    b 1b
4:  mov x0, x21
    bl unload
3:  IF_LATE x19, 8f
    b 1b
9:  ldr w9, [x28, #ST_AGAIN]
    cbz w9, 8f
    str wzr, [x28, #ST_AGAIN]
    NRECS w9
    str w9, [x28, #ST_SWEEP]
8:  LEAVE

; unload(x0 record of a chunk without pins)
.p2align 2
unload:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ldr x20, [x19, #R_CHUNK]
    bl free_meshes
    ldp w0, w1, [x19, #R_X]
    bl _world_remove
    stp xzr, xzr, [x19]
    stp xzr, xzr, [x19, #16]
    stp xzr, xzr, [x19, #32]
    str xzr, [x19, #R_GONE]         ; R_NEXT stays
    NOWHERE x19
    COUNT ST_NCHUNKS, -1
    mov w9, #CS_GENERATED
    str w9, [x20, #CH_STATE]
    mov x0, x20
    bl retire
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- saving

; save(x0 chunk): starts its save. The caller has marked the owner as saving. The flag is cleared before
; the job reads the blocks, so an edit from now on marks the chunk again. Block entities and ticks are written
; down here, as this thread changes them while the job runs.
.p2align 2
save:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    str wzr, [x0, #CH_MODIFIED]
    bl _save_snapshot
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ldr w9, [x0, #CH_PINS]
    add w9, w9, #1
    str w9, [x0, #CH_PINS]
    COUNT ST_NSAVE, 1
    mov x1, x0
    ADR x0, _save_chunk
    mov w2, #1
    b start

; save_frozen(x0 chunk): save of the chunk as it is now, whatever becomes of its blocks before a worker gets to them
.set FZ_CHUNK, 64                   ; what is before it: the chunk it is a copy of
.p2align 2
save_frozen:
    ENTER
    mov x19, x0
    str wzr, [x19, #CH_MODIFIED]
    bl _save_snapshot
    MOV32 x0, FZ_CHUNK+CH_SIZE
    bl _malloc
    cbz x0, 8f
    mov x20, x0
    str x19, [x20]
    add x0, x20, #FZ_CHUNK
    mov x1, x19
    MOV32 x2, CH_SIZE
    bl _memcpy
    ldr w9, [x19, #CH_PINS]
    add w9, w9, #1
    str w9, [x19, #CH_PINS]
    COUNT ST_NSAVE, 1
    mov x1, x20
    ADR x0, frozen_job
    mov w2, #1
    bl start
    LEAVE
8:  CSTR x0, "stream: out of memory"
    bl _rt_panic
.p2align 2
frozen_job:
    add x0, x0, #FZ_CHUNK
    b _save_chunk

; _stream_tally() -> w0 how many chunks have changes that are not saved, w1 how many save jobs are under way; of every level. Main thread
.zerofill __DATA,__bss,tallies,8,2
FN _stream_tally
    ADR x9, tallies
    str xzr, [x9]
    ADR x0, tally
    b every
; _stream_freeze(): all those are saved as they are now, by the workers. When no save job is under way. Main thread
FN _stream_freeze
    ADR x0, freeze
every:                              ; x0 fn: in the level in place, then in all others
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    IF_REMOTE 9, 1f
    blr x0
    ldr x0, [sp, #16]
    mov w1, #0
    mov w2, #0
    GOT x16, _dim_each
    blr x16
1:  ADR x9, tallies
    ldp w0, w1, [x9]
    ldp x29, x30, [sp], #32
    ret
.p2align 2
tally:
    ENTER
    BASES
    ldr w0, [x28, #ST_NPARK]
    ldr w1, [x28, #ST_NSAVE]
    NRECS w10
    mov x11, x27
    cbz x27, 3f
1:  ldrb w9, [x11, #R_STATE]
    cmp w9, #RS_LIVE
    b.ne 2f
    ldr x9, [x11, #R_CHUNK]
    ldr w9, [x9, #CH_MODIFIED]
    cmp w9, #0
    cinc w0, w0, ne
2:  add x11, x11, #R_SIZE
    subs w10, w10, #1
    b.ne 1b
3:  ADR x9, tallies
    ldp w10, w11, [x9]
    add w0, w0, w10
    add w1, w1, w11
    stp w0, w1, [x9]
    mov w0, #0
    LEAVE
.p2align 2
freeze:
    ENTER
    BASES
    cbz x27, 9f
    str wzr, [x28, #ST_ASAVE]
    str wzr, [x28, #ST_ASRES]
    mov x19, x27
    NRECS w20
1:  ldrb w9, [x19, #R_STATE]
    cmp w9, #RS_LIVE
    b.ne 2f
    ldr x21, [x19, #R_CHUNK]
    ldr w9, [x21, #CH_MODIFIED]
    cbz w9, 2f
    ldrb w9, [x19, #R_SJOB]
    cbnz w9, 2f
    mov x0, x19
    bl collect                      ; it needs CH_MODIFIED, which the save clears
    mov w9, #1
    strb w9, [x19, #R_SJOB]
    mov x0, x21
    bl save_frozen
2:  add x19, x19, #R_SIZE
    subs w20, w20, #1
    b.ne 1b
    ldr w20, [x28, #ST_NPARK]       ; from the end, because a finished chunk is replaced by the last one
3:  cbz w20, 9f
    sub w20, w20, #1
    ldr x9, [x28, #ST_PARK]
    add x9, x9, x20, lsl #5         ; PK_SIZE
    ldr w10, [x9, #PK_SAVING]
    cbnz w10, 3b
    mov w10, #1
    str w10, [x9, #PK_SAVING]
    ldr x0, [x9, #PK_CHUNK]
    bl save_frozen
    b 3b
9:  mov w0, #0
    LEAVE

; _stream_saves_end(): waits until no save job is under way, of any level. Main thread
FN _stream_saves_end
    ADR x0, saves_end
    b every
.p2align 2
saves_end:
    ENTER
    BASES
    cbz x27, 9f
1:  bl poll_all
    ldr w9, [x28, #ST_NSAVE]
    cbz w9, 9f
    bl _jobs_pending
    cbz x0, 9f                      ; the workers were stopped with ours queued: _stream_shutdown sees to it
    mov w0, #50
    bl _usleep
    b 1b
9:  mov w0, #0
    LEAVE

; save_parked(x0 time, w1 most save jobs, w2 flush id or 0) -> w0 1 if a chunk still has to be started.
; In a flush each chunk is tried once and the time does not matter.
.p2align 2
save_parked:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, #0
    ADR x9, _set_hold               ; now what is written has to be of one moment (saveset.s)
    ldr w9, [x9]
    cmp w9, #0
    ccmp w21, #0, #0, ne
    b.eq 9f
    ldr w23, [x28, #ST_NPARK]
    ; From the end, because a finished chunk is replaced by the last one
1:  cbz w23, 9f
    sub w23, w23, #1
    ldr x9, [x28, #ST_PARK]
    add x9, x9, x23, lsl #5         ; PK_SIZE
    ldr w10, [x9, #PK_SAVING]
    cbnz w10, 1b
    cbz w21, 2f
    ldr w10, [x9, #PK_SFAIL]
    cmp w10, w21
    b.eq 1b
    b 3f
2:  ldr x10, [x9, #PK_RETRY]
    cmp x10, x19
    b.hi 1b
3:  mov w22, #1
    ldr w10, [x28, #ST_NSAVE]
    cmp w10, w20
    b.hs 9f
    mov w22, #0
    mov w10, #1
    str w10, [x9, #PK_SAVING]
    ldr x0, [x9, #PK_CHUNK]
    bl save
    b 1b
9:  mov w0, w22
    LEAVE

; async_pass(): goes on with the save in the background. It looks at each record once, from the last to the first: new ones come behind.
.p2align 2
async_pass:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    ldr w20, [x28, #ST_ASLEFT]
    ADR x9, _set_hold
    ldr w9, [x9]
    cbnz w9, 8f
1:  ldr w9, [x28, #ST_NSAVE]
    cbz w20, 3f
    cmp w9, #SAVES
    b.hs 8f
    sub w20, w20, #1
    add x19, x27, x20, lsl #R_SHIFT
    ldrb w9, [x19, #R_STATE]
    cmp w9, #RS_LIVE
    b.ne 1b
    ldr x21, [x19, #R_CHUNK]
    ldr w9, [x21, #CH_MODIFIED]
    cbz w9, 1b
    ldrb w9, [x19, #R_SJOB]         ; an unloaded chunk that came back: its own save marks it again
    cbnz w9, 1b
    mov x0, x19
    bl collect                      ; it needs CH_MODIFIED, which the save clears
    mov w9, #1
    strb w9, [x19, #R_SJOB]
    mov x0, x21
    bl save
    b 1b
    ; All looked at. Parked chunks without a job are those that failed and wait for another try.
3:  cbnz w9, 8f
    str wzr, [x28, #ST_ASAVE]
    ldr w9, [x28, #ST_NPARK]
    cbz w9, 8f
    mov w9, #-1
    str w9, [x28, #ST_ASRES]
8:  str w20, [x28, #ST_ASLEFT]
    ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; ---------------------------------------------------------------- choosing work

; collect(x0 record): takes the dirty flags that _world_set_block left in its chunk
.p2align 2
collect:
    ldr x9, [x0, #R_CHUNK]
    ldp w10, w11, [x9, #CH_DIRTY]
    stp wzr, wzr, [x9, #CH_DIRTY]
    cbz w11, 1f
    mov w12, #1
    strb w12, [x0, #R_LREQ]
    ldrb w12, [x0, #R_LIT]
    cbz w12, 1f
    strb w12, [x0, #R_LHOT]
1:  cbz w10, 9f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x2, x0
    mov w0, w10
    mov x1, x2
    mov x3, x9
    bl want_mesh
    ldr w9, [x3, #CH_MODIFIED]
    cmp w9, #1
    b.ne 8f
    ; The edited block is in this chunk. Mark one section further in all nine.
    mov w9, #2
    str w9, [x3, #CH_MODIFIED]
    orr w10, w0, w0, lsl #1
    orr w0, w10, w0, lsr #1
    and w0, w0, #ALL
    ldp w4, w5, [x2, #R_X]
    mov w6, #-1
2:  mov w7, #-1
3:  add w10, w4, w7
    add w11, w5, w6
    REC x1, w10, w11, 12
    ldrb w13, [x1, #R_STATE]
    ldp w14, w15, [x1, #R_X]
    cmp w13, #RS_LIVE
    ccmp w14, w10, #0, eq
    ccmp w15, w11, #0, eq
    b.ne 4f
    bl want_mesh
4:  add w7, w7, #1
    cmp w7, #1
    b.le 3b
    add w6, w6, #1
    cmp w6, #1
    b.le 2b
8:  ldp x29, x30, [sp], #16
9:  ret

.set NEAR_CHUNKS, 49                ; about 4 chunks around the player

; try_light(x0 record): starts its light job if the nine chunks are there
.p2align 2
try_light:
    ENTER 80
    mov x19, x0
    ldp w0, w1, [x19, #R_X]
    mov x2, sp
    bl _world_neighbors
    cbz w0, 9f
    ldr x20, [x28, #ST_POOL]
    cbz x20, 1f
    ldr x9, [x20]
    str x9, [x28, #ST_POOL]
    b 2f
1:  MOV32 x0, LJ_SIZE
    bl _malloc
    cbz x0, 9f                      ; try again in the next update
    mov x20, x0
2:  ldp q0, q1, [sp]
    ldp q2, q3, [sp, #32]
    ldr x9, [sp, #64]
    stp q0, q1, [x20]
    stp q2, q3, [x20, #32]
    str x9, [x20, #64]
    mov x0, x20
    mov w1, #1
    bl pin9
    ldrb w9, [x19, #R_LIT]
    eor w9, w9, #1
    ldrb w21, [x19, #R_LHOT]
    stp w9, w21, [x20, #LJ_FIRST]   ; and LJ_HOT
    cbz w9, 3f
    ldr x9, [x19, #R_CHUNK]
    mov w10, #CS_LIGHTING
    str w10, [x9, #CH_STATE]
3:  strb wzr, [x19, #R_LREQ]
    strb wzr, [x19, #R_LHOT]
    mov w9, #1
    strb w9, [x19, #R_LJOB]
    COUNT ST_NLIGHT, 1
.ifdef HARNESS
    ADR x9, _stream_light_jobs
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
.endif
    ldr w9, [x28, #ST_NHOTL]
    add w9, w9, w21
    str w9, [x28, #ST_NHOTL]
    ADR x0, light_job
    mov x1, x20
    mov w2, #2
    cmp w21, #0
    csel w2, wzr, w2, ne
    bl start
9:  LEAVE

; scan() -> w0 1 if a chunk of ring 0 needs a mesh. Around the player and around the guests. They take turns in who comes
; first, as the jobs may not be enough for all.
.p2align 2
scan:
    ENTER
    str wzr, [x28, #ST_GENFULL]
    mov w20, #0
    ldr w19, [x28, #ST_NSERVED]
    cbz w19, 1f
    ldr w20, [x28, #ST_TURN]
    add w20, w20, #1
    str w20, [x28, #ST_TURN]
    tbz w20, #0, 1f
    bl scan_guests
1:  ldp w0, w1, [x28, #ST_CENTER]
    mov w2, #-1
    bl scan_in
    mov w21, w0
    cbz w19, 2f
    tbnz w20, #0, 2f
    bl scan_guests
2:  mov w0, w21
    LEAVE

.p2align 2
scan_guests:
    ENTER
    ldr w19, [x28, #ST_NSERVED]
    ldr w22, [x28, #ST_TURN]
    mov w9, #SCAN_AREAS
    cmp w19, w9, lsl #1
    csel w23, w19, w9, ls           ; so many each time, which has room for all guests
    lsr w9, w22, #1
    udiv w20, w9, w23
    msub w20, w20, w23, w9          ; who comes first of them
    mov w21, w23
1:  mov w0, w20
    bl scan_area
    add w20, w20, #1
    cmp w20, w23
    csel w20, w20, wzr, lo
    subs w21, w21, #1
    b.ne 1b
    subs w24, w19, w23
    b.eq 9f
    mov w9, #SCAN_AREAS             ; of the others as many in turn, so that a hundred at rest cost no more than a few
    mul w9, w22, w9
    udiv w20, w9, w24
    msub w20, w20, w24, w9
    mov w21, #SCAN_AREAS
2:  add w0, w23, w20
    bl scan_area
    add w20, w20, #1
    cmp w20, w24
    csel w20, w20, wzr, lo
    subs w21, w21, #1
    b.ne 2b
9:  LEAVE

; scan_area(w0 index in `served`)
.p2align 2
scan_area:
    ADR x9, served
    ldr x9, [x9]
    mov w10, #AR_SIZE
    umaddl x9, w0, w10, x9
    ldp w0, w1, [x9]
    ldr w2, [x9, #8]
    b scan_in

; scan_in(w0 cx, w1 cz, w2 radius of a guest, or -1 for the player) -> w0 1 if a chunk of ring 0 needs a mesh. Goes through
; the player's rings 0 to 2 or the guest's 1 and 2, nearest first: takes the dirty flags and starts loading and lighting.
.p2align 2
scan_in:
    ENTER 16
    mov w19, w0
    mov w20, w1
    str w2, [sp]
    ADR x21, order
    ldr w22, [x28, #ST_NORDER]
    mov w23, #0
    tbnz w2, #31, 1f
    ADR x21, gorder
    ldr w22, [x28, #ST_NGORDER]
1:  cbz w22, 9f
    sub w22, w22, #1
    ldr w10, [sp]
    ldr w9, [x21], #4
    tbz w10, #31, 8f
11: add w24, w19, w9, sxtb
    sbfx w9, w9, #8, #8
    add w25, w20, w9
    REC x26, w24, w25, 10
    ldrb w9, [x26, #R_STATE]
    cbz w9, 5f
    ldp w10, w11, [x26, #R_X]
    cmp w9, #RS_LIVE
    ccmp w10, w24, #0, eq
    ccmp w11, w25, #0, eq
    b.ne 12f
    ldr x9, [x26, #R_CHUNK]
    ldr x9, [x9, #CH_DIRTY]         ; and CH_LDIRTY
    cbz x9, 2f
    mov x0, x26
    bl collect
2:  ldrh w9, [x26, #R_LREQ]         ; and R_LJOB
    cmp w9, #1
    b.ne 4f
    ldrb w9, [x26, #R_RING]
    cmp w9, #1
    b.hi 4f
    ; Changes near the player start at once. Further out hundreds of chunks can change together (water of new terrain
    ; that starts to flow), so there the limit holds.
    ldrb w9, [x26, #R_LHOT]
    cbz w9, 31f
    ldrb w9, [x26, #R_HRING]
    cmp w9, #1
    b.hi 30f
    ldr w9, [sp]
    tbz w9, #31, 4f                 ; the player's: when his turn comes
    ldr w9, [x28, #ST_NORDER]
    sub w9, w9, w22
    cmp w9, #NEAR_CHUNKS
    b.ls 3f
    b 31f
30: strb wzr, [x26, #R_LHOT]        ; out of view: no frame has to wait for it
31: ldr w9, [x28, #ST_NLIGHT]
    ldr w10, [x28, #ST_THREADS]
    ldr w11, [x28, #ST_LATE]
    cmp w9, w10, lsl #2
    ccmp w11, #0, #0, lo
    b.ne 4f
3:  mov x0, x26
    bl try_light
4:  ldrb w9, [x26, #R_RING]
    cbnz w9, 1b
    ldr w9, [x26, #R_MREQ]
    cmp w9, #0
    csinc w23, w23, wzr, eq
    b 1b
12: cmp w10, w24
    ccmp w11, w25, #0, eq
    b.eq 1b                         ; still loading, or not there
    IF_REMOTE 9, 1b
    mov w0, w24                     ; only others are in the slot
    mov w1, w25
    bl room
    cbz x0, 1b
    mov x26, x0
    ; It has a free record
5:  IF_REMOTE 9, 1b
    ldr w9, [x28, #ST_NPARK]
    cbz w9, 6f
    mov w0, w24
    mov w1, w25
    bl adopt
    cbnz w0, 1b
6:  ldr w9, [x28, #ST_LATE]
    cbnz w9, 1b
    ADR x10, put_off
    ldr w10, [x10]
    cmp w10, #MAX_OFF
    b.hs 1b
    ldr w9, [x28, #ST_GENCAP]
    ldr w11, [x28, #ST_NGEN]
    sub w11, w11, w10
    cmp w11, w9
    b.lo 7f
    mov w10, #1
    str w10, [x28, #ST_GENFULL]
    b 1b
7:  stp w24, w25, [x26, #R_X]
    mov w9, #RS_LOADING
    strb w9, [x26, #R_STATE]
    COUNT ST_NGEN, 1
.ifdef HARNESS
    ADR x10, _stream_load_jobs
    ldr w9, [x10]
    add w9, w9, #1
    str w9, [x10]
.endif
    ADR x9, _stream_ahead
    ldr w9, [x9]
    ADR x10, _dim_place
    ldr w10, [x10]
    add w10, w10, #1
    cmp w9, w10
    mov w2, #3
    mov w9, #2
    csel w2, w9, w2, eq
    ADR x0, gen_job
    mov w1, w24
    bfi x1, x25, #32, #32
    bl start
    b 1b
    ; An offset from a guest
8:  ubfx w11, w9, #16, #8
    add w12, w10, #2
    cmp w11, w12
    b.hi 9f                         ; and all that follow are further away
    cmp w10, w9, lsr #24
    b.lo 1b
    b 11b
9:  mov w0, w23
    LEAVE

; nine(x0 record, x1 chunk *out[9]) -> w0 2 if all nine have final light, 1 if they have light but some
; is about to change, 0 if one has none. Leaf, uses x1-x15.
.p2align 2
nine:
    ldp w2, w3, [x0, #R_X]
    mov w4, #2
    mov w6, #-1
1:  mov w7, #-1
2:  add w8, w2, w7
    add w9, w3, w6
    REC x10, w8, w9, 11
    ldp w11, w12, [x10, #R_X]
    ldrb w13, [x10, #R_LIT]
    cmp w11, w8
    ccmp w12, w9, #0, eq
    b.ne 8f
    cbz w13, 8f
    ldrh w11, [x10, #R_LREQ]        ; and R_LJOB
    cmp w11, #0
    csinc w4, w4, wzr, eq
    ldr x11, [x10, #R_CHUNK]
    str x11, [x1], #8
    add w7, w7, #1
    cmp w7, #1
    b.le 2b
    add w6, w6, #1
    cmp w6, #1
    b.le 1b
    mov w0, w4
    ret
8:  mov w0, #0
    ret

; start_mesh(x0 record, x1 chunk *n[9], w2 1 for an edit): meshes the sections it needs
.p2align 2
start_mesh:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov x0, #MJ_SIZE
    bl _rt_alloc
    mov x22, x0
    ldp q0, q1, [x20]
    ldp q2, q3, [x20, #32]
    ldr x9, [x20, #64]
    stp q0, q1, [x22]
    stp q2, q3, [x22, #32]
    str x9, [x22, #64]
    ldr w9, [x19, #R_MREQ]
    ldr w10, [x19, #R_EPOCH]
    stp w9, w10, [x22, #MJ_MASK]
    str w21, [x22, #MJ_GROUP]
    str wzr, [x19, #R_MREQ]
    strb wzr, [x19, #R_HOT]
    strb wzr, [x19, #R_WAIT]
    ldrb w9, [x19, #R_VEIL]
    cmp w9, #0
    csetm w9, ne
    and w9, w9, #2
    strb w9, [x19, #R_VEIL]
    mov w9, #1
    strb w9, [x19, #R_MJOB]
    mov x0, x22
    mov w1, #1
    bl pin9
    COUNT ST_NMESH, 1
    ldr w9, [x28, #ST_NGROUP]
    add w9, w9, w21
    str w9, [x28, #ST_NGROUP]
    ADR x0, mesh_job
    mov x1, x22
    eor w2, w21, #1
    bl start
    LEAVE

; The records of ring 0, nearest first: x26 = the next one that is loaded. x21 order, w22 entries left,
; w19 and w20 centre. Ends at \done.
.macro EACH_BEGIN
    ldp w19, w20, [x28, #ST_CENTER]
    ADR x21, order
    ldr w22, [x28, #ST_NDRAW]
.endm
.macro EACH_NEXT again, done
    cbz w22, \done
    sub w22, w22, #1
    ldr w9, [x21], #4
    add w10, w19, w9, sxtb
    sbfx w9, w9, #8, #8
    add w11, w20, w9
    REC x26, w10, w11, 12
    ldrb w9, [x26, #R_STATE]
    ldp w12, w13, [x26, #R_X]
    cmp w9, #RS_LIVE
    ccmp w12, w10, #0, eq
    ccmp w13, w11, #0, eq
    b.ne \again
.endm

; hot_pass() -> w0 1 while an edit is not on the GPU yet. Starts the meshes of all edited chunks
; together, once the light around them is final. An edit made in every update would put that off for
; ever, so after a few updates it starts anyway. Whatever light comes later marks its sections again.
.p2align 2
hot_pass:
    ENTER 80
    mov w0, #1
    ldr w9, [x28, #ST_NGROUP]
    cbnz w9, 9f
    mov w23, #0                     ; edited chunks
    mov w24, #0                     ; those that have to wait
    EACH_BEGIN
1:  EACH_NEXT 1b, 2f
    ldrb w9, [x26, #R_HOT]
    cbz w9, 1b
    ldr w9, [x28, #ST_NDRAW]        ; far away they come one after the other, as new ones do: water of new terrain changes
    sub w9, w9, w22                 ; hundreds of chunks together, whose meshes would all wait in memory for each other
    cmp w9, #NEAR_CHUNKS
    b.ls 11f
    strb wzr, [x26, #R_HOT]
    b 1b
11: mov w23, #1
    ldrb w9, [x26, #R_MJOB]
    orr w24, w24, w9
    mov x0, x26
    mov x1, sp
    bl nine
    cmp w0, #2
    csinc w24, w24, wzr, eq
    b 1b
2:  cbnz w23, 3f
    str wzr, [x28, #ST_HOTWAIT]
    ldr w9, [x28, #ST_NHOTL]
    cmp w9, #0
    cset w0, ne
    b 9f
3:  cbz w24, 4f
    mov w0, #1
    ldr w9, [x28, #ST_HOTWAIT]
    cmp w9, #PATIENCE
    b.lo 9f
4:  str wzr, [x28, #ST_HOTWAIT]
    EACH_BEGIN
5:  EACH_NEXT 5b, 6f
    ldrb w9, [x26, #R_HOT]
    ldrb w10, [x26, #R_MJOB]
    cmp w10, #0
    ccmp w9, #0, #4, eq
    b.eq 5b
    mov x0, x26
    mov x1, sp
    bl nine
    cbz w0, 5b
    mov x0, x26
    mov x1, sp
    mov w2, #1
    bl start_mesh
    b 5b
6:  mov w0, #1
9:  LEAVE

; mesh_pass(): starts mesh jobs for chunks that have none yet
.p2align 2
mesh_pass:
    ENTER 80
    EACH_BEGIN
1:  EACH_NEXT 1b, 9f
    ldr w9, [x26, #R_MREQ]
    cbz w9, 1b
    ldrb w9, [x26, #R_MJOB]
    ldrb w10, [x26, #R_HOT]
    orr w9, w9, w10
    cbnz w9, 1b
    ldr w9, [x28, #ST_NMESH]
    ldr w10, [x28, #ST_THREADS]
    ldr w11, [x28, #ST_LATE]
    cmp w9, w10, lsl #2
    ccmp w11, #0, #0, lo
    b.ne 9f
    mov x0, x26
    mov x1, sp
    bl nine
    cbz w0, 1b
    cmp w0, #2
    b.eq 2f
    ldrb w9, [x26, #R_WAIT]
    add w9, w9, #1
    strb w9, [x26, #R_WAIT]
    cmp w9, #PATIENCE
    b.lo 1b
2:  mov x0, x26
    mov x1, sp
    mov w2, #0
    bl start_mesh
    b 1b
9:  LEAVE

; ---------------------------------------------------------------- exported

; _stream_init(w0 radius): starts streaming. Uses the running workers, or starts them.
FN _stream_init
    ENTER
    BASES
    mov w19, w0
    mov w0, #0
    bl _jobs_init
    str w0, [x28, #ST_THREADS]
    lsl w0, w0, #1
    str w0, [x28, #ST_GENCAP]
    mov w9, #1
    str w9, [x28, #ST_RUN]
    bl own_recs
    mov w0, w19
    bl _stream_radius
    LEAVE

; _stream_begin(): in place of _stream_init for a level without a player (_dim_load): it loads what _stream_area asks for, as far as it is
; saved. Main thread
FN _stream_begin
    ENTER
    BASES
    mov w0, #0
    bl _jobs_init
    str w0, [x28, #ST_THREADS]
    lsl w0, w0, #1
    str w0, [x28, #ST_GENCAP]
    mov w9, #-100                   ; every chunk is outside, but for the areas
    str w9, [x28, #ST_RADIUS]
    mov w9, #1
    str w9, [x28, #ST_RUN]
    bl own_recs
    bl publish
    LEAVE

; _stream_look(w0 cx, w1 cz, w2 radius): such a level is seen from there (a wormhole), or 0: not any more. As if a player stood there: it is
; loaded that far, or made where it is not saved, and gets its meshes, water too, but from _stream_pump. Main thread
FN _stream_look
    ENTER
    BASES
    ldr w9, [x28, #ST_RUN]
    cbz w9, 9f
    IF_REMOTE 9, 9f
    mov w19, w0
    mov w20, w1
    cmp w2, #0
    b.le 5f
    ldp w9, w10, [x28, #ST_CENTER]
    cmp w9, w19
    ccmp w10, w20, #0, eq
    b.eq 1f
    stp w19, w20, [x28, #ST_CENTER]
    mov w9, #1
    str w9, [x28, #ST_RECENTER]
1:  mov w0, w2
    bl _stream_radius
    ldr w9, [x28, #ST_RECENTER]
    cbz w9, 9f
    ldr w2, [x28, #ST_RADIUS]
    b 6f
5:  ldr w9, [x28, #ST_RADIUS]
    tbnz w9, #31, 9f
    mov w9, #-100
    str w9, [x28, #ST_RADIUS]
    str wzr, [x28, #ST_NORDER]
    str wzr, [x28, #ST_NDRAW]
    mov w9, #1
    str w9, [x28, #ST_RECENTER]
    mov w2, #-1
6:  mov w0, w19
    mov w1, w20
    bl _gen_center
    bl serve_areas                  ; and publish
9:  LEAVE

; _stream_pump(): in place of _stream_update for such a level: results, unloading, saves, loading and light. Meshes only where _stream_look
; wants them, and no wait for edits: their light comes with a later step. Main thread, once per frame
FN _stream_pump
    ENTER
    BASES
    ldr w9, [x28, #ST_RUN]
    cbz w9, 9f
    bl _rt_time_ns
    mov x21, x0
    ADR x9, _stream_ahead
    ldr w9, [x9]
    ADR x10, _dim_place
    ldr w10, [x10]
    add w10, w10, #1
    MOV32 x19, T_PUMP
    MOV32 x11, T_AHEAD
    cmp w9, w10
    csel x20, x11, x19, eq
    lsr x11, x11, #1
    csel x19, x11, x19, eq
    add x9, x20, x21
    str x9, [x28, #ST_STARTEND]
    str wzr, [x28, #ST_LATE]
    bl poll_off
    ldr w9, [x28, #ST_RECENTER]
    ldr w10, [x28, #ST_NEWAREAS]
    orr w9, w9, w10
    cbz w9, 1f
    bl recenter
1:  mov w0, w20                     ; as long as it may start jobs
    bl take_chunks
    add x21, x21, x0
    add x9, x20, x21
    str x9, [x28, #ST_STARTEND]
    bl upload_group
    add x0, x19, x21
    bl upload_some
    add x0, x19, x21
    bl sweep
    ldr w9, [x28, #ST_NPARK]
    cbz w9, 2f
    mov x0, x21
    mov w1, #SAVES
    mov w2, #0
    bl save_parked
2:  ldr w9, [x28, #ST_ASAVE]
    cbz w9, 3f
    bl async_pass
3:  bl scan
    ldr w9, [x28, #ST_NHOTL]
    orr w0, w0, w9
    cbz w0, 9f
    COUNT ST_HOTWAIT, 1
    bl hot_pass
    bl mesh_pass
9:  LEAVE

; _stream_lit(w0 cx, w1 cz) -> w0 0 while a light job of that chunk waits or runs, else 1
FN _stream_lit
    RECS x8
    REC x9, w0, w1, 10, x8
    ldp w10, w11, [x9, #R_X]
    ldrh w9, [x9, #R_LREQ]          ; and R_LJOB
    cmp w10, w0
    ccmp w11, w1, #0, eq
    ccmp w9, #0, #4, eq
    cset w0, eq
    ret

; _stream_radius(w0 radius in chunks, 1..24): takes effect with the next update
FN _stream_radius
    .set COUNTS, 2*(SPAN*SPAN) + 2
    ENTER COUNTS*4 + 8
    BASES
    cmp w0, #1
    csinc w0, w0, wzr, gt
    mov w9, #MAX_RADIUS
    cmp w0, w9
    csel w0, w0, w9, lt
    ldr w9, [x28, #ST_RADIUS]
    cmp w0, w9
    b.eq 9f
    str w0, [x28, #ST_RADIUS]
    mov w9, #1
    str w9, [x28, #ST_RECENTER]
    bl publish

    ; Counting sort of the offsets by squared distance. First how many there are of each,
    mov x0, sp
    mov x1, #COUNTS*4
    bl _bzero
    ADR x24, order
    mov w23, #0                     ; pass
1:  mov w19, #-SPAN                 ; dz
2:  mov w20, #-SPAN                 ; dx
3:  mov w0, w20
    mov w1, w19
    bl ring_of
    cmp w0, #2
    b.hi 5f
    mul w9, w20, w20
    madd w9, w19, w19, w9
    add x9, sp, x9, lsl #2
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    cbz w23, 5f
    and w11, w20, #255
    bfi w11, w19, #8, #8
    bfi w11, w0, #16, #8
    str w11, [x24, x10, lsl #2]
5:  add w20, w20, #1
    cmp w20, #SPAN
    b.le 3b
    add w19, w19, #1
    cmp w19, #SPAN
    b.le 2b
    cbnz w23, 9f
    ; then where each distance starts. Ring 0 is every distance up to the radius.
    mov w9, #0
    mov x10, #0
    ldr w12, [x28, #ST_RADIUS]
    mul w12, w12, w12
6:  ldr w11, [sp, x10, lsl #2]
    str w9, [sp, x10, lsl #2]
    add w9, w9, w11
    cmp w10, w12
    b.ne 7f
    str w9, [x28, #ST_NDRAW]
7:  add x10, x10, #1
    cmp x10, #COUNTS
    b.ne 6b
    str w9, [x28, #ST_NORDER]
    mov w23, #1
    b 1b
9:  LEAVE

; _stream_area(w0 slot 0..65535, w1 cx, w2 cz, w3 radius 1..24, 0 none) -> w0 0, or -1 if it is held back: the surroundings of a
; guest, in slot 8 some place the level needs, or from 9 on what a ticket holds, are loaded as well, with light within the radius and one more chunk of blocks, but no meshes. The next update starts
; with it. Held back is only what there is no memory for. For every guest in each tick:
; it costs next to nothing while he stays in his chunk. _stream_shutdown takes all away. Main thread.
FN _stream_area
    ADR x8, st
    ldr w9, [x8, #ST_RUN]
    ADR x10, remote
    ldr w10, [x10]
    lsr w12, w0, #16
    orr w10, w10, w12
    cmp w9, #0
    ccmp w10, #0, #0, ne
    b.ne 8f
    mov w10, #MAX_RADIUS
    cmp w3, w10
    csel w3, w3, w10, lt
    cmp w3, #0
    csel w3, w3, wzr, gt
    csel w1, w1, wzr, gt
    csel w2, w2, wzr, gt
    ldr w10, [x8, #ST_NSLOTS]
    cmp w0, w10
    b.hs 3f
    ADR x9, areas
    ldr x9, [x9]
    mov w10, #GA_SIZE
    umaddl x9, w0, w10, x9
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    cmp w10, w1
    ccmp w11, w2, #0, eq
    ccmp w12, w3, #0, eq
    b.ne 2f
1:  cbz w3, 7f
    ldp w10, w11, [x9, #GA_HAVE]
    ldr w12, [x9, #GA_HAVE + 8]
    cmp w10, w1
    ccmp w11, w2, #0, eq
    ccmp w12, w3, #0, eq
    b.ne 8f
7:  mov w0, #0
    ret
8:  mov w0, #-1
    ret
3:  cbz w3, 7b                      ; nothing there to take away
2:  ENTER
    mov w20, w0
    mov w21, w1
    mov w22, w2
    mov w23, w3
    BASES
    ldr w9, [x28, #ST_NSLOTS]
    cmp w20, w9
    b.lo 4f
    bl more
    cbnz w0, 5f
4:  ADR x19, areas
    ldr x19, [x19]
    mov w9, #GA_SIZE
    umaddl x19, w20, w9, x19
    stp w21, w22, [x19]
    str w23, [x19, #8]
    bl serve_areas
    ldp x9, x10, [x19]              ; wanted x, z and radius, served x
    ldr x11, [x19, #GA_HAVE + 4]    ; served z and radius
    lsr x12, x10, #32
    cmp w9, w12
    lsr x9, x9, #32
    ccmp w9, w11, #0, eq
    lsr x11, x11, #32
    ccmp w10, w11, #0, eq
    csetm w0, ne
    cmp w10, #0
    csel w0, w0, wzr, ne
5:  LEAVE

; _stream_update(d0 x, d1 z): one step for a player at these block coordinates. Main thread, once per
; frame, after the frame's edits. Takes in finished jobs, uploads meshes, unloads, starts new jobs.
FN _stream_update
    ENTER
    BASES
    ldr w9, [x28, #ST_RUN]
    cbz w9, 9f
    fcvtms w19, d0
    fcvtms w20, d1
    asr w19, w19, #4
    asr w20, w20, #4
    bl _rt_time_ns
    mov x21, x0
    MOV32 x9, T_START
    add x9, x9, x21
    str x9, [x28, #ST_STARTEND]
    str wzr, [x28, #ST_LATE]
    bl poll_off
    ; Making a landscape leaves hundreds of megabytes of freed memory in malloc's hands. When loading, light and
    ; meshes have come to rest a worker gives them back to the system, once.
    ldp w9, w10, [x28, #ST_NGEN]    ; and ST_NLIGHT
    ldr w13, [x28, #ST_NMESH]
    ADR x12, tidy
    ldr w11, [x12]
    cbz w9, 31f
    mov w11, #TIDY_AFTER
    b 32f
31: cbz w11, 33f
    orr w10, w10, w13
    cbnz w10, 33f
    subs w11, w11, #1
    b.ne 32f
    str w11, [x12]
    GOT x0, _malloc_zone_pressure_relief
    mov x1, #0                      ; all zones, as much as there is
    mov w2, #3
    bl start
    b 33f
32: str w11, [x12]
33:
    ldp w9, w10, [x28, #ST_CENTER]
    ldr w11, [x28, #ST_RECENTER]
    cmp w9, w19
    ccmp w10, w20, #0, eq
    ccmp w11, #0, #0, eq
    b.eq 10f
    bfi x19, x20, #32, #32
    str x19, [x28, #ST_CENTER]
    mov w0, w19
    lsr x1, x19, #32
    ldr w2, [x28, #ST_RADIUS]
    bl _gen_center                  ; nothing happens without a world of our own
    bl serve_areas
    b 11f
10: ldr w9, [x28, #ST_NEWAREAS]
    cbz w9, 1f
11: bl recenter
1:  ADR x9, _stream_take
    ldr w0, [x9]
    bl take_chunks
    add x21, x21, x0                ; uploads and jobs have their own time
    MOV32 x9, T_START
    add x9, x9, x21
    str x9, [x28, #ST_STARTEND]
    bl upload_group
    MOV32 x0, T_UPLOAD
    add x0, x0, x21
    bl upload_some
    MOV32 x0, T_SWEEP
    add x0, x0, x21
    bl sweep
    ldr w9, [x28, #ST_NPARK]
    cbz w9, 1f
    mov x0, x21
    mov w1, #SAVES
    mov w2, #0
    bl save_parked
1:  ldr w9, [x28, #ST_ASAVE]
    cbz w9, 2f
    bl async_pass

    ; Load jobs: enough that the workers do not run dry between two updates, but no more, because the
    ; order is only decided when a job starts. Idle workers raise the cap, a long queue lowers it.
2:  ldr w9, [x28, #ST_THREADS]
    ldr w10, [x28, #ST_NGEN]
    ADR x11, put_off
    ldr w11, [x11]
    sub w10, w10, w11               ; those are finished
    ldp w11, w12, [x28, #ST_GENCAP] ; and ST_GENFULL
    cbz w12, 4f
    cmp w10, w9
    b.hs 3f
    add w11, w11, w11, lsr #1
    lsl w12, w9, #3
    cmp w11, w12
    csel w11, w11, w12, lo
    b 4f
3:  cmp w10, w11, lsr #1
    b.ls 4f
    sub w11, w11, #1
    lsl w12, w9, #1
    cmp w11, w12
    csel w11, w11, w12, hi
4:  str w11, [x28, #ST_GENCAP]

    bl scan
    ldr w9, [x28, #ST_NHOTL]
    orr w0, w0, w9
    cbz w0, 9f
    COUNT ST_HOTWAIT, 1
    bl hot_pass
    mov w22, w0
    bl mesh_pass
    ; An edit usually takes less than a millisecond, so wait a little to show it in this frame
    MOV32 x23, T_EDIT
    add x23, x23, x21
5:  cbz w22, 9f
    IF_LATE x23, 9f
    bl poll_off
    cbz w0, 6f
    bl upload_group
    bl hot_pass
    mov w22, w0
    b 5b
6:  mov w9, #64
7:  yield
    subs w9, w9, #1
    b.ne 7b
    b 5b
9:  LEAVE

; _stream_place() -> w0 the radius seen from a chunk, w1 and w2 that chunk; 0 for a level that is only loaded in areas. Leaf, main thread
FN _stream_place
    ADR x8, st
    ldp w1, w2, [x8, #ST_CENTER]
    ldr w0, [x8, #ST_RADIUS]
    cmp w0, #0
    csel w0, w0, wzr, gt
    ret

; _stream_reach() -> w0 as many chunks around the centre as all have their meshes, w1 the radius. Leaf, main thread
FN _stream_reach
    ADR x8, st
    ldr w1, [x8, #ST_RADIUS]
    ldr w9, [x8, #ST_RUN]
    cmp w9, #0
    ccmp w1, #0, #4, ne
    b.le 8f
    RECS x7
    ldp w5, w6, [x8, #ST_CENTER]
    ADR x3, order
    ldr w4, [x8, #ST_NDRAW]
1:  cbz w4, 7f
    sub w4, w4, #1
    ldr w9, [x3], #4
    sxtb w10, w9
    sbfx w11, w9, #8, #8
    add w12, w5, w10
    add w13, w6, w11
    REC x14, w12, w13, 14, x7
    ldp w15, w16, [x14, #R_X]
    ldrb w17, [x14, #R_MESHED]
    cmp w15, w12
    ccmp w16, w13, #0, eq
    ccmp w17, #0, #4, eq
    b.ne 1b
    mul w9, w10, w10                    ; the nearest that is missing, as they are in the order of their distance
    madd w9, w11, w11, w9
    mov w0, #0
2:  add w10, w0, #1
    mul w10, w10, w10
    cmp w10, w9
    b.hs 9f
    add w0, w0, #1
    b 2b
7:  mov w0, w1
    ret
8:  mov w0, #0
    mov w1, #0
9:  ret

; _stream_ready() -> 1 when everything within the radius is meshed and no edit is under way
FN _stream_ready
    ADR x8, st
    RECS x7
    ldr w9, [x8, #ST_RUN]
    cbz w9, 8f
    ldr w9, [x8, #ST_RECENTER]
    cbnz w9, 8f
    ldp w1, w2, [x8, #ST_CENTER]
    ADR x3, order
    ldr w4, [x8, #ST_NORDER]
1:  cbz w4, 7f
    sub w4, w4, #1
    ldr w9, [x3], #4
    ubfx w10, w9, #16, #8
    cmp w10, #1
    b.hi 1b
    add w11, w1, w9, sxtb
    sbfx w9, w9, #8, #8
    add w12, w2, w9
    REC x5, w11, w12, 9, x7
    ldp w13, w14, [x5, #R_X]
    ldrb w9, [x5, #R_LIT]
    cmp w9, #1
    ccmp w13, w11, #0, eq
    ccmp w14, w12, #0, eq
    b.ne 8f
    ldrh w9, [x5, #R_LREQ]          ; and R_LJOB
    ldr x13, [x5, #R_CHUNK]
    ldr x13, [x13, #CH_DIRTY]       ; and CH_LDIRTY
    orr x9, x9, x13
    cbnz x9, 8f
    cbnz w10, 1b
    ldrb w9, [x5, #R_MESHED]
    cbz w9, 8f
    ldrb w9, [x5, #R_MJOB]
    ldr w13, [x5, #R_MREQ]
    orr w9, w9, w13
    cbz w9, 1b
8:  mov w0, #0
    ret
7:  mov w0, #1
    ret

; _stream_meshed(u64 rows[64], w1 chunk x, w2 chunk z): a bit for each column _stream_draws would draw with the camera in that
; chunk. The chunk is column 32 of row 32, x along the bits. For distant terrain (lod.s), main thread
FN _stream_meshed
    movi v0.2d, #0
    mov x9, #0
1:  str q0, [x0, x9]
    add x9, x9, #16
    cmp x9, #512
    b.ne 1b
    ADR x8, st
    ldr w3, [x8, #ST_NDRAW]
    ldr w9, [x8, #ST_RUN]
    cmp w9, #0
    csel w3, wzr, w3, eq
    RECS x7
    ADR x6, order
2:  cbz w3, 3f
    sub w3, w3, #1
    ldr w9, [x6], #4
    sxtb w10, w9
    sbfx w11, w9, #8, #8
    add w12, w1, w10
    add w13, w2, w11
    REC x14, w12, w13, 14, x7
    ldp w15, w16, [x14, #R_X]
    ldrb w17, [x14, #R_MESHED]
    cmp w15, w12
    ccmp w16, w13, #0, eq
    b.ne 2b
    cbz w17, 2b
    add w10, w10, #32
    add w11, w11, #32
    ldr x15, [x0, w11, uxtw #3]
    mov x16, #1
    lsl x16, x16, x10
    orr x15, x15, x16
    str x15, [x0, w11, uxtw #3]
    b 2b
3:  ret

; _stream_solid(SM out[], w1 room, w2 how many chunks far each way, w3 0) -> w0 how many: the opaque and cutout meshes, w3 1: those one can see
; through, of the chunks that are drawn, wherever the camera looks, nearest first. For the rays (rthw.s), which meet what is out of sight as well. Main thread. SM: 24
; bytes, {u64 buffer, u32 quads, i32 x, y, z of the lowest block}. Leaf
FN _stream_solid
    fmov s0, w3
    ADR x8, st
    ldr w3, [x8, #ST_NDRAW]
    ldr w9, [x8, #ST_RUN]
    cmp w9, #0
    csel w3, wzr, w3, eq
    ldp w4, w5, [x8, #ST_CENTER]
    RECS x7
    ADR x6, order
    mov w8, w2
    mov w2, #0
1:  cbz w3, 9f
    sub w3, w3, #1
    ldr w9, [x6], #4
    sxtb w10, w9
    sbfx w11, w9, #8, #8
    cmp w10, #0
    cneg w12, w10, mi
    cmp w11, #0
    cneg w13, w11, mi
    cmp w12, w8
    ccmp w13, w8, #2, ls
    b.hi 1b
    add w12, w4, w10
    add w13, w5, w11
    REC x14, w12, w13, 15, x7
    ldp w9, w10, [x14, #R_X]
    fmov w17, s0
    add x16, x14, x17, lsl #2       ; R_TMASK
    ldr w11, [x16, #R_OMASK]
    cmp w9, w12
    ccmp w10, w13, #0, eq
    b.ne 1b
    cbz w11, 1b
    ldr x15, [x14, #R_CHUNK]
    add x15, x15, #CH_MESH
    add x15, x15, x17, lsl #4       ; MH_TBUF
    lsl w12, w12, #4
    lsl w13, w13, #4
2:  rbit w9, w11
    clz w9, w9
    sub w10, w11, #1
    and w11, w11, w10
    add x16, x15, x9, lsl #5        ; MH_SIZE
    ldr x10, [x16, #MH_OBUF]
    ldr w16, [x16, #MH_OQUADS]
    cbz x10, 3f
    cbz w16, 3f
    cmp w2, w1
    b.hs 9f
    add w2, w2, #1
    lsl w9, w9, #4
    sub w9, w9, #-(MIN_Y)
    str x10, [x0], #8
    stp w16, w12, [x0], #8
    stp w9, w13, [x0], #8
3:  cbnz w11, 2b
    b 1b
9:  mov w0, w2
    ret

; _stream_heights(s16 to[1024*1024], s16 most[64*64], u32 *at, w3 how many chunks) -> w0 how far they reach in blocks, 0 without a world:
; how high each column is, by its place in the world, z * 1024 + x, and the highest of a chunk. A few chunks for each call, from where the
; last call stopped, -1: all that is there is of another world. For the sun's rays over land that is far away (rthw.s). Main thread. Leaf
.zerofill __DATA,__bss,heights_at,8,2   ; i32 chunk x, z they are about
FN _stream_heights
    ADR x8, st
    ldr w4, [x8, #ST_NDRAW]
    ldr w9, [x8, #ST_RUN]
    cbz w9, 9f
    cbz w4, 9f
    ldp w5, w6, [x8, #ST_CENTER]
    ; a chunk's place is that of others 64 chunks away. When the middle has moved, what is out of reach goes, or, after a long way, all: only
    ; chunks that are drawn are brought up to date below, and the reach has corners
    ADR x10, heights_at
    ldp w11, w12, [x10]
    ldr w9, [x2]
    cmp w11, w5
    ccmp w12, w6, #0, eq
    b.ne 6f
    cmn w9, #1
    b.ne 7f
6:  stp w5, w6, [x10]
    subs w11, w11, w5
    cneg w11, w11, mi
    subs w12, w12, w6
    cneg w12, w12, mi
    cmp w11, w12
    csel w11, w11, w12, hi
    ldr w13, [x8, #ST_RADIUS]
    mov w14, #31
    cmp w13, w14
    csel w13, w13, w14, lo
    mov w14, #64
    sub w14, w14, w13, lsl #1
    cmp w11, w14
    ccmn w9, #1, #4, lo
    csinv w13, w13, wzr, ne             ; -1: all
    mov w14, #0
    mov w15, #-32768
61: sub w10, w14, w5                    ; how far from the middle, -32 to 31
    sbfx w10, w10, #0, #6
    cmp w10, #0
    cneg w10, w10, lt
    lsr w11, w14, #6
    sub w11, w11, w6
    sbfx w11, w11, #0, #6
    cmp w11, #0
    cneg w11, w11, lt
    cmp w10, w11
    csel w10, w10, w11, gt
    cmp w10, w13
    b.le 62f
    strh w15, [x1, w14, uxtw #1]
62: add w14, w14, #1
    cmp w14, #4096
    b.ne 61b
7:  RECS x7
1:  cbz w3, 8f
    sub w3, w3, #1
    ldr w9, [x2]
    add w9, w9, #1
    cmp w9, w4
    csel w9, w9, wzr, lo
    str w9, [x2]
    ADR x10, order
    ldr w9, [x10, w9, uxtw #2]
    sxtb w10, w9
    sbfx w11, w9, #8, #8
    add w12, w5, w10
    add w13, w6, w11
    REC x14, w12, w13, 15, x7
    and w10, w12, #63
    and w11, w13, #63
    add x15, x0, x10, lsl #5
    add x15, x15, x11, lsl #15
    add x16, x1, x10, lsl #1
    add x16, x16, x11, lsl #7
    ldr x9, [x14, #R_CHUNK]
    cbz x9, 3f
    ldp w10, w11, [x14, #R_X]
    cmp w10, w12
    ccmp w11, w13, #0, eq
    b.ne 3f
    add x9, x9, #CH_HEIGHT
    ldr q2, [x9]
    mov w10, #16
2:  ldp q0, q1, [x9], #32
    stp q0, q1, [x15]
    add x15, x15, #2048
    smax v2.8h, v2.8h, v0.8h
    smax v2.8h, v2.8h, v1.8h
    subs w10, w10, #1
    b.ne 2b
    smaxv h2, v2.8h
    str h2, [x16]
    b 1b
3:  mov w10, #-32768                ; not there: nothing in the way
    strh w10, [x16]
    b 1b
8:  ldr w0, [x8, #ST_RADIUS]
    mov w9, #31
    cmp w0, w9
    csel w0, w0, w9, lo
    lsl w0, w0, #4
    ret
9:  mov w0, #0
    ret

; _stream_stats(u32 out[4]): chunks in memory, jobs under way, and sections and quads of the last
; _stream_draws
FN _stream_stats
    ADR x8, st
    ldr w1, [x8, #ST_NCHUNKS]
    ldr w2, [x8, #ST_NPARK]
    add w1, w1, w2
    ldp w2, w3, [x8, #ST_NGEN]
    ldp w4, w5, [x8, #ST_NMESH]
    add w2, w2, w3
    add w4, w4, w5
    add w2, w2, w4
    ldp w3, w4, [x8, #ST_DRAWN]
    stp w1, w2, [x0]
    stp w3, w4, [x0, #8]
    ret

; _stream_draws(FP*, const float planes[24]): lists the visible meshes for the camera at FP_CAMX..Z.
; Columns come nearest first and their sections from the camera's height outwards. A ray from the camera
; never meets sections in another order, so the translucent list is right when read backwards.
; Same operations as _frustum_box: (d + max(a*x)) + max(b*y), then + max(c*z).
; Keep each product rounded separately. The planes never change within this call
; and the X and Z terms never change within a column, including its first test.
; v16..19 = a,b,c,d of the side planes, v20..23 the near and far planes.
; v24..25 = d + max(a*x), v26..27 = max(c*z). s0,s1 bound the current Y range.
.macro DRAW_TEST outside
    fmul v2.4s, v17.4s, v0.s[0]
    fmul v3.4s, v17.4s, v1.s[0]
    fmul v4.2s, v21.2s, v0.s[0]
    fmul v5.2s, v21.2s, v1.s[0]
    fmax v2.4s, v2.4s, v3.4s
    fmax v4.2s, v4.2s, v5.2s
    fadd v2.4s, v24.4s, v2.4s
    fadd v4.2s, v25.2s, v4.2s
    fadd v2.4s, v2.4s, v26.4s
    fadd v4.2s, v4.2s, v27.2s
    fcmlt v2.4s, v2.4s, #0.0
    fcmlt v4.2s, v4.2s, #0.0
    orr v2.16b, v2.16b, v4.16b
    umaxv s2, v2.4s
    fmov w9, s2
    cbnz w9, \outside
.endm
; FACING w, m: the directions \w that can be seen in the section whose lowest corner is v28, but with y = s0. A side counts as
; seen until the camera is \m + D*D*s30 blocks behind the nearest plane it can have in the section, D = the farthest corner.
; The constant part is for the sway of walking, which moves the eye by 0.12 at most. The other is for quads seen nearly
; edge on: moving their corners to the GPU's grid of 1/256 pixel could turn them around. Clobbers v2-v5.
.macro FACING w, m
    mov v2.16b, v28.16b
    mov v2.s[1], v0.s[0]
    fmov v4.4s, #8.0
    fadd v3.4s, v2.4s, v4.4s
    fabs v3.4s, v3.4s
    fadd v3.4s, v3.4s, v4.4s
    fmul v3.4s, v3.4s, v3.4s
    faddp v3.4s, v3.4s, v3.4s
    faddp s3, v3.2s
    fmadd s3, s3, s30, \m
    dup v3.4s, v3.s[0]
    fcmgt v4.4s, v3.4s, v2.4s
    fmov v5.4s, #16.0
    fadd v2.4s, v2.4s, v5.4s
    fneg v3.4s, v3.4s
    fcmgt v5.4s, v2.4s, v3.4s
    and v4.16b, v4.16b, v6.16b
    and v5.16b, v5.16b, v7.16b
    orr v4.16b, v4.16b, v5.16b
    addv s4, v4.4s
    fmov \w, s4
    orr \w, \w, #DIR_OTHER
.endm
FN _stream_draws
    ENTER 112                       ; f32[NSECT+1] relative Y positions
    mov x19, x0
    mov x20, x1
    bl lists_ready
    mov x0, x19
    mov x1, x20
    ld4 {v16.4s-v19.4s}, [x1], #64
    ld4 {v20.2s-v23.2s}, [x1]
    ; s30 = 1 / (32 * pixels a block covers one block away), the smaller of both ways. Left minus right plane is twice the
    ; first row of the matrix, bottom minus top minus twice the second. No frame yet: infinite, and all is drawn.
.irp r, 16, 17, 18
    rev64 v2.4s, v\r\().4s
    fsub v2.4s, v\r\().4s, v2.4s
.if \r == 16
    fmul v3.4s, v2.4s, v2.4s
.else
    fmla v3.4s, v2.4s, v2.4s
.endif
.endr
    fsqrt v3.4s, v3.4s
    ADR x9, _gfx_pixels
    ldp s4, s5, [x9]
    ucvtf s4, s4
    ucvtf s5, s5
    mov s2, v3.s[2]
    fmul s3, s3, s4
    fmul s2, s2, s5
    fmin s3, s3, s2
    fmov s2, #0.125
    fdiv s30, s2, s3
    fmov s31, #2.0
    fmov s29, #6.0                  ; for new lists: they stay good for a few blocks
    ADR x9, dir_pos
    ldp q6, q7, [x9]                ; and dir_neg
    ADR x8, lists
    ; Nothing is called from here to Ldone. x0 = frame, x8 = lists, x1 = translucent end, w2 = quads,
    ; w3 = columns left, w4/w5 = camera chunk, x6 = records, w7 = section split.
    ADR x1, translucent
    MOV32 x10, MAX_DRAWS*DR_SIZE
    add x1, x1, x10
    mov w2, #0
    ldp d12, d13, [x0, #FP_CAMX]
    ldr d14, [x0, #FP_CAMZ]
    fmov d15, #16.0
    fcvtms w9, d12
    fcvtms w10, d14
    asr w4, w9, #4
    asr w5, w10, #4
    ; w23 = sections up to the camera's, 0..25, so 0 below the world
    fcvtms w9, d13
    mov w10, #MIN_Y-16
    cmp w9, w10
    csel w9, w9, w10, gt
    mov w10, #MAX_Y
    cmp w9, w10
    csel w9, w9, w10, lt
    sub w9, w9, #MIN_Y-16
    lsr w23, w9, #4
    mov w7, #1
    lsl w7, w7, w23
    sub w7, w7, #1
    mov x10, sp
    mov w9, #MIN_Y
1:  scvtf d0, w9
    fsub d0, d0, d13
    fcvt s0, d0
    str s0, [x10], #4
    add w9, w9, #16
    cmp w9, #MAX_Y
    b.le 1b
    ADR x9, st
    ldr w3, [x9, #ST_NDRAW]
    RECS x6
    ADR x24, order
    ADR x26, opaque

Lcolumn:
    subs w3, w3, #1
    b.mi Ldone
    ldr w9, [x24], #4
    mov x27, x6
    add w10, w4, w9, sxtb
    sbfx w9, w9, #8, #8
    add w11, w5, w9
    REC x25, w10, w11, 12
    ldp w12, w13, [x25, #R_X]
    ldp w21, w22, [x25, #R_OMASK]   ; and R_TMASK
    cmp w12, w10
    ccmp w13, w11, #0, eq
    b.ne Lcolumn
    orr w19, w21, w22
    cbz w19, Lcolumn
    ; Edges of the column relative to the camera
    lsl w10, w10, #4
    lsl w11, w11, #4
    scvtf d0, w10
    scvtf d1, w11
    fsub d0, d0, d12
    fsub d1, d1, d14
    fadd d2, d0, d15
    fadd d3, d1, d15
    fcvt s8, d0
    fcvt s9, d1
    fcvt s10, d2
    fcvt s11, d3
    ; The horizontal terms of the six planes for all sections in this column.
    fmul v24.4s, v16.4s, v8.s[0]
    fmul v2.4s, v16.4s, v10.s[0]
    fmul v25.2s, v20.2s, v8.s[0]
    fmul v3.2s, v20.2s, v10.s[0]
    fmul v26.4s, v18.4s, v9.s[0]
    fmul v4.4s, v18.4s, v11.s[0]
    fmul v27.2s, v22.2s, v9.s[0]
    fmul v5.2s, v22.2s, v11.s[0]
    fmax v24.4s, v24.4s, v2.4s
    fmax v25.2s, v25.2s, v3.2s
    fmax v26.4s, v26.4s, v4.4s
    fmax v27.2s, v27.2s, v5.2s
    fadd v24.4s, v19.4s, v24.4s
    fadd v25.2s, v23.2s, v25.2s
    ; The whole column first, from its lowest to its highest mesh
    rbit w9, w19
    clz w9, w9
    clz w10, w19
    mov w11, #32
    sub w10, w11, w10
    ldr s0, [sp, x9, lsl #2]
    ldr s1, [sp, x10, lsl #2]
    DRAW_TEST Lcolumn
    movi v28.2d, #0
    mov v28.s[0], v8.s[0]
    mov v28.s[2], v9.s[0]
    ldr x27, [x25, #R_CHUNK]
    add x27, x27, #CH_MESH
    prfm pldl1keep, [x27, #256]
    ; w19 = sections up to the camera's, highest first; w20 = those above, lowest first
    bic w20, w19, w7
    and w19, w19, w7
Lsection:
    orr w9, w19, w20
    cbz w9, Lcolumn
    clz w9, w19
    mov w10, #31
    sub w9, w10, w9                 ; -1 when none is left
    rbit w10, w20
    clz w10, w10                    ; 32 when none is left
    sub w11, w23, #1
    sub w11, w11, w9
    sub w12, w10, w23
    add w12, w12, #1
    cbz w19, 2f
    cbz w20, 1f
    cmp w11, w12
    b.gt 2f
1:  mov w28, w9
    mov w10, #1
    lsl w10, w10, w28
    bic w19, w19, w10
    b 3f
2:  mov w28, w10
    sub w9, w20, #1
    and w20, w20, w9
3:  add x11, sp, x28, lsl #2
    ldp s0, s1, [x11]
    DRAW_TEST Lsection
    add x9, x27, x28, lsl #5        ; MH_SIZE
    lsr w11, w21, w28
    tbz w11, #0, 4f
    ldr x12, [x9, #MH_OBUF]
    ldr w13, [x9, #MH_OQUADS]
    add w2, w2, w13                 ; the stats count whole sections, listed or not
    mov w14, #0
    FACING w15, s31
    cmp w15, #DIR_ALL
    b.eq 6f
    ldr w16, [x9, #MH_LPOS]
    ldr w17, [x9, #MH_LINFO]
    lsr w10, w17, #21
    orr x16, x16, x10, lsl #32
    ldr x10, [x8, #LS_HEAD]
    sub x10, x10, x16
    ldr w11, [x8, #LS_LIVE]
    cmp x10, x11
    b.hi 7f                         ; written over
    ubfx w10, w17, #14, #7
    bics wzr, w15, w10
    b.ne 7f                         ; none, or it lacks a direction
    ldr w11, [x8, #LS_CAP]
    sub w11, w11, #1
    and w14, w16, w11
    add w14, w14, #1
    and w13, w17, #LIST_QUADS
    cmp w10, w15
    b.eq 6f
    ; Asks for a list: there is none, or one with a direction too many
7:  ldr w10, [x8, #LS_NTODO]
    cmp w10, #MAX_TODO
    b.hs 6f
    ldr w11, [x9, #MH_OQUADS]
    mov w16, #LIST_QUADS
    cmp w11, w16
    b.hi 6f
    FACING w16, s29
    cmp w16, #DIR_ALL
    b.eq 6f
    cbz w14, 8f
    ubfx w11, w17, #14, #7
    bics wzr, w11, w16
    b.eq 6f
8:  add x11, x8, #LS_TODO
    add x11, x11, x10, lsl #4
    str x9, [x11]
    str w16, [x11, #8]
    add w10, w10, #1
    str w10, [x8, #LS_NTODO]
6:  stp s8, s0, [x26, #DR_X]
    str s9, [x26, #DR_Z]
    str w13, [x26, #DR_QUADS]
    str x12, [x26, #DR_BUF]
    str w14, [x26, #DR_LIST]
    add x26, x26, #DR_SIZE
4:  lsr w11, w22, w28
    tbz w11, #0, 5f
    ldr x12, [x9, #MH_TBUF]
    ldr w13, [x9, #MH_TQUADS]
    sub x1, x1, #DR_SIZE
    stp s8, s0, [x1, #DR_X]
    str s9, [x1, #DR_Z]
    str w13, [x1, #DR_QUADS]
    str x12, [x1, #DR_BUF]
    str wzr, [x1, #DR_LIST]
    add w2, w2, w13
5:  b Lsection

Ldone:
    ADR x9, opaque
    sub x10, x26, x9
    lsr x10, x10, #5                ; DR_SIZE
    str x9, [x0, #FP_DRAWS]
    str w10, [x0, #FP_NDRAWS]
    ADR x12, translucent
    MOV32 x13, MAX_DRAWS*DR_SIZE
    add x12, x12, x13
    sub x12, x12, x1
    lsr x12, x12, #5
    str x1, [x0, #FP_TDRAWS]
    str w12, [x0, #FP_NTDRAWS]
    ADR x9, st
    add w10, w10, w12
    stp w10, w2, [x9, #ST_DRAWN]
    ; The lists that were asked for, nearest first, for the next frames. None that is drawn now is touched.
    ADR x19, lists
    ldr w9, [x19, #LS_MAY]
    ldr w20, [x19, #LS_NTODO]
    cbz w9, 9f
    cbz w20, 9f
    ADR x9, _gfx_submits
    ldr w9, [x9]
    str w9, [x19, #LS_DONE]
    add x21, x19, #LS_TODO
    mov w22, #LS_BATCH
1:  ldr x0, [x21]
    ldr w1, [x21, #8]
    add x21, x21, #16
    bl build_list
    subs w22, w22, w0
    b.le 9f
    subs w20, w20, #1
    b.ne 1b
9:  LEAVE

; lists_ready(): the ring, as large as the radius asks for, and whether this call may write to it. Before anything is listed,
; because all of a frame's lists must come from the ring it is drawn with.
.p2align 2
lists_ready:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    ADR x19, lists
    ADR x9, st
    ldr w9, [x9, #ST_RADIUS]
    mov w10, #23                    ; 8 MB, 16 from 7 on, 32 from 15 on
    cmp w9, #6
    cinc w10, w10, gt
    cmp w9, #14
    cinc w10, w10, gt
    ldr w11, [x19, #LS_LOG]
    cmp w10, w11
    b.eq 1f
    str w10, [x19, #LS_LOG]
    mov w0, #1
    lsl w0, w0, w10
    lsr w11, w0, #4
    sub w12, w11, #LS_SLACK
    stp w11, w12, [x19, #LS_CAP]    ; and LS_LIVE
    ldr x9, [x19, #LS_HEAD]
    add x9, x9, #1024, lsl #12      ; 64 MB on: no list so far is alive, and the head is where it was in any ring
    str x9, [x19, #LS_HEAD]
    bl _gfx_lists_new
    str x0, [x19, #LS_PTR]
1:  ADR x9, _gfx_submits
    ldr w9, [x9]
    ldr w10, [x19, #LS_DONE]
    ldr x11, [x19, #LS_PTR]
    cmp w9, w10
    ccmp x11, #0, #4, ne
    cset w10, ne
    mov w11, #MAX_TODO              ; a full list of wishes takes no more
    csel w11, wzr, w11, ne
    stp w10, w11, [x19, #LS_MAY]    ; and LS_NTODO
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; build_list(x0 MH*, w1 directions with DIR_OTHER) -> w0 quads looked at. Writes the list of the section's opaque quads that
; have one of these directions at the head of the ring. LIST_QUADS at most.
.p2align 2
build_list:
    ENTER
    mov x19, x0
    mov w20, w1
    ldr x0, [x19, #MH_OBUF]
    bl _gfx_mesh_data
    mov x1, x0
    ldr w2, [x19, #MH_OQUADS]
    ADR x21, lists
    ; Room for all of its quads and for what the last store writes too much, in one piece
    add w9, w2, w2, lsl #1
    lsl w9, w9, #2
    add w9, w9, #31
    lsr w9, w9, #4
    ldr x22, [x21, #LS_HEAD]        ; x22 = where it begins
    ldr w11, [x21, #LS_CAP]
    sub w12, w11, #1
    and w12, w22, w12
    sub w13, w11, w12
    cmp w9, w13
    b.ls 1f
    add x22, x22, x13
    mov w12, #0
1:  ldr x3, [x21, #LS_PTR]
    add x3, x3, x12, lsl #4
    mov x4, x3
    ADR x9, tb_yzx
    ldp q16, q17, [x9], #32         ; and tb_zxy, then quad_ix and quad_ext
    ldr q22, [x9], #16
    ldr d25, [x9]
    ADR x9, dir_pos
    ldp q20, q21, [x9]
    movi v18.4s, #0x80, lsl #8      ; twice the area of a triangle that is half of half a block's side
    neg v19.4s, v18.4s
    movi v23.8h, #4
    movi v24.4s, #0x10, lsl #8      ; the far side of the section
    mov w5, w2
    cbz w5, 3f
    ; A direction needs: both triangles across the same axis, turned the same way, no smaller than half a side and no longer
    ; than a block, in a plane that the section reaches from the side it is seen from, and no vertex that moves.
2:  ldp q0, q1, [x1], #32
    ldp q2, q3, [x1], #32
    ssubl v4.4s, v1.4h, v0.4h       ; a, b, c: from the first vertex to the others
    ssubl v5.4s, v2.4h, v0.4h
    ssubl v6.4s, v3.4h, v0.4h
    tbl v26.16b, {v4.16b}, v16.16b
    tbl v27.16b, {v5.16b}, v17.16b
    mul v28.4s, v26.4s, v27.4s
    tbl v26.16b, {v4.16b}, v17.16b
    tbl v27.16b, {v5.16b}, v16.16b
    mls v28.4s, v26.4s, v27.4s      ; a x b
    tbl v29.16b, {v6.16b}, v17.16b
    mul v30.4s, v27.4s, v29.4s
    tbl v26.16b, {v5.16b}, v17.16b
    tbl v29.16b, {v6.16b}, v16.16b
    mls v30.4s, v26.4s, v29.4s      ; b x c
    cmge v26.4s, v28.4s, v18.4s
    cmge v27.4s, v30.4s, v18.4s
    and v26.16b, v26.16b, v27.16b
    cmge v27.4s, v19.4s, v28.4s
    cmge v29.4s, v19.4s, v30.4s
    and v27.16b, v27.16b, v29.16b
    sshll v31.4s, v0.4h, #0
    cmge v4.4s, v31.4s, #0
    cmge v5.4s, v24.4s, v31.4s
    and v26.16b, v26.16b, v4.16b
    and v27.16b, v27.16b, v5.16b
    cmeq v28.4s, v28.4s, #0
    cmeq v30.4s, v30.4s, #0
    and v28.16b, v28.16b, v30.16b
    orr v4.16b, v26.16b, v27.16b
    orr v4.16b, v4.16b, v28.16b
    uminv s4, v4.4s                 ; each axis: across, or not at all
    fmov w9, s4
    smax v5.4h, v0.4h, v1.4h
    smax v6.4h, v2.4h, v3.4h
    smax v5.4h, v5.4h, v6.4h
    smin v6.4h, v0.4h, v1.4h
    smin v7.4h, v2.4h, v3.4h
    smin v6.4h, v6.4h, v7.4h
    sub v5.4h, v5.4h, v6.4h
    cmhi v5.4h, v5.4h, v25.4h
    fmov x10, d5
    orr v6.16b, v0.16b, v1.16b
    orr v7.16b, v2.16b, v3.16b
    orr v6.16b, v6.16b, v7.16b
    umov w11, v6.b[MV_FLAGS]
    and w11, w11, #MVF_WAVE_WATER|MVF_WAVE_PLANT
    and v26.16b, v26.16b, v20.16b
    and v27.16b, v27.16b, v21.16b
    orr v26.16b, v26.16b, v27.16b
    addv s26, v26.4s
    fmov w12, s26
    sub w13, w12, #1
    and w13, w13, w12               ; 0 when it is one direction
    orr x10, x10, x11
    orr x10, x10, x13
    cmp w12, #0
    ccmp x10, #0, #0, ne
    ccmp w9, #0, #4, eq
    mov w14, #DIR_OTHER
    csel w12, w12, w14, ne
    str q22, [x4]                   ; stays when its direction is wanted
    add x14, x4, #12
    tst w12, w20
    csel x4, x14, x4, ne
    add v22.8h, v22.8h, v23.8h
    subs w5, w5, #1
    b.ne 2b
3:  sub x9, x4, x3
    add x10, x9, #15
    add x10, x22, x10, lsr #4
    str x10, [x21, #LS_HEAD]
    mov w10, #12
    udiv w9, w9, w10
    orr w9, w9, w20, lsl #14
    lsr x10, x22, #32
    orr w9, w9, w10, lsl #21
    str w22, [x19, #MH_LPOS]
    str w9, [x19, #MH_LINFO]
    mov w0, w2
    LEAVE

; _stream_save_async(): has every chunk that is modified now saved by the workers, a few with each
; _stream_update, and returns at once. A chunk edited after its turn waits for the next save. Main thread.
; This, _stream_save_status, _stream_flush, _stream_shutdown and _stream_drop: in the player's level they stand for every other one that is
; loaded as well. _stream_shutdown lets go of those first (_dim_drop_all); when one cannot be saved, nothing else has happened yet.
FN _stream_save_async
    IF_REMOTE 8, 1f
    ADR x8, st
    ldr w9, [x8, #ST_RUN]
    cbz w9, 1f
    mov w9, #1
    NRECS w10, x8
    str w9, [x8, #ST_ASAVE]
    stp w10, wzr, [x8, #ST_ASLEFT]  ; and ST_ASRES
    ADR x0, _stream_save_async
    mov w2, #0
    GOT x16, _dim_each
    br x16
1:  ret

; _stream_save_status() -> 1 while that is under way, else how the last save of any kind ended: 0 when all
; is well, -1 if something could not be saved and is kept in memory. Main thread.
FN _stream_save_status
    ADR x8, st
    ldr w9, [x8, #ST_ASAVE]
    ldr w2, [x8, #ST_ASRES]
    cmp w9, #0
    csinc w2, w2, wzr, eq
    ADR x0, _stream_save_status
    GOT x16, _dim_each
    br x16

; _stream_where(w0 cx, w1 cz) -> w0 where a chunk is: 0 on disk at most, 1 being loaded, or out of the map and not saved yet, 2 in the
; map. Main thread
FN _stream_where
    ENTER
    BASES
    REC x9, w0, w1, 9
    ldrb w10, [x9, #R_STATE]
    ldp w11, w12, [x9, #R_X]
    cmp w11, w0
    ccmp w12, w1, #0, eq
    b.ne 1f
    cmp w10, #RS_LIVE
    b.eq 8f
    cmp w10, #RS_LOADING
    b.eq 7f
1:  ldr w9, [x28, #ST_NPARK]
    ldr x10, [x28, #ST_PARK]
2:  cbz w9, 6f
    ldr x11, [x10], #PK_SIZE
    sub w9, w9, #1
    ldp w12, w13, [x11, #CH_X]
    cmp w12, w0
    ccmp w13, w1, #0, eq
    b.ne 2b
7:  mov w0, #1
    LEAVE
6:  mov w0, #0
    LEAVE
8:  mov w0, #2
    LEAVE

; _stream_flush() -> 0 when every modified chunk is saved, -1 if some could not be (they stay loaded and
; modified). Waits for the disk.
FN _stream_flush
    IF_REMOTE 8, 5f
    ENTER
    BASES
    COUNT ST_FLUSHID, 1
    mov w19, w9
    str wzr, [x28, #ST_FAILS]
    str wzr, [x28, #ST_ASAVE]       ; this does all that a save in the background still had to do
1:  bl poll_all
    mov w20, w0
    ; Start what may be started. w21 = something is left to start
    mov w21, #0
    mov x22, x27
    NRECS w23
2:  ldrb w9, [x22, #R_STATE]
    cmp w9, #RS_LIVE
    b.ne 3f
    ldr x24, [x22, #R_CHUNK]
    ldr w9, [x24, #CH_MODIFIED]
    cbz w9, 3f
    ldrb w9, [x22, #R_SJOB]
    cbnz w9, 3f
    ldr w9, [x22, #R_SFAIL]
    cmp w9, w19
    b.eq 3f
    mov w21, #1
    ldr w9, [x28, #ST_NSAVE]
    cmp w9, #SAVES
    b.hs 4f
    mov x0, x22
    bl collect                      ; it needs CH_MODIFIED, which the save clears
    mov w9, #1
    strb w9, [x22, #R_SJOB]
    mov x0, x24
    bl save
3:  add x22, x22, #R_SIZE
    subs w23, w23, #1
    b.ne 2b
4:  mov x0, #0
    mov w1, #SAVES
    mov w2, w19
    bl save_parked
    orr w21, w21, w0
    ldr w9, [x28, #ST_NSAVE]
    orr w9, w9, w21
    cbz w9, 8f
    cbnz w20, 1b
    ldr w9, [x28, #ST_NSAVE]
    cbz w9, 1b
    ; Nothing came back. If nothing is pending either, the workers were stopped with our jobs queued.
    bl _jobs_pending
    cbz x0, 7f
    mov w0, #50
    bl _usleep
    b 1b
7:  mov w0, #-1
    b 9f
8:  ldr w9, [x28, #ST_FAILS]
    cmp w9, #0
    csetm w0, ne
9:  str w0, [x28, #ST_ASRES]
    mov w2, w0
    ADR x0, _stream_flush
    GOT x16, _dim_each
    blr x16
    LEAVE
5:  mov w0, #0                      ; a server's world is never written
    ret

; _stream_settle(): waits until no job uses any chunk. Results that come meanwhile are taken in as always, no new job starts
; before the next _stream_update. For who changes what the jobs read, such as the models; _stream_remesh_all follows. Main thread.
FN _stream_settle
    ENTER
    BASES
1:  bl poll_all
    mov w19, w0
    bl upload_group
    mov x0, #-1
    bl upload_some
    ldp w9, w10, [x28, #ST_NGEN]
    ldp w11, w12, [x28, #ST_NMESH]
    orr w9, w9, w10
    orr w9, w9, w11
    orr w9, w9, w12
    cbz w9, 2f
    cbnz w19, 1b
    bl _jobs_pending
    cbz x0, 2f
    mov w0, #50
    bl _usleep
    b 1b
2:  LEAVE

; _stream_shutdown() -> 0, or -1 if chunks could not be saved. Those stay in memory, so it can be called
; again; everything else is freed. Call before _jobs_shutdown.
FN _stream_shutdown
    ENTER
    BASES
    mov w0, #0
    GOT x16, _dim_drop_all
    blr x16
    mov w19, w0
    cbnz w0, 9f
    ; With no radius every chunk is outside, and queued loads end at once
    mov w9, #-100
    str w9, [x28, #ST_RADIUS]
    str wzr, [x28, #ST_NORDER]
    str wzr, [x28, #ST_NDRAW]
    str wzr, [x28, #ST_RUN]
    ADR x0, areas
    ldr x0, [x0]
    ldr w1, [x28, #ST_NSLOTS]
    mov w9, #GA_SIZE
    umull x1, w1, w9
    cbz x1, 2f
    bl _bzero
2:  bl serve_areas
    bl recenter
    bl _stream_settle
    bl unshare

    ; Now no job uses a chunk. Should the workers have been stopped too early, the jobs they dropped
    ; still hold pins, and dropped saves have to be done again.
    mov x19, x27
    NRECS w20
3:  ldrb w9, [x19, #R_STATE]
    cbz w9, 5f
    cmp w9, #RS_LIVE
    b.eq 4f
    stp xzr, xzr, [x19]
    stp xzr, xzr, [x19, #16]
    NOWHERE x19
    b 5f
4:  ldr x9, [x19, #R_CHUNK]
    str wzr, [x9, #CH_PINS]
    ldrb w10, [x19, #R_SJOB]
    cbz w10, 6f
    mov w10, #2
    str w10, [x9, #CH_MODIFIED]
6:  mov x0, x19
    bl unload
5:  add x19, x19, #R_SIZE
    subs w20, w20, #1
    b.ne 3b
    ldr x9, [x28, #ST_PARK]
    ldr w10, [x28, #ST_NPARK]
1:  cbz w10, 2f
    ldr w11, [x9, #PK_SAVING]
    cbz w11, 3f
    str wzr, [x9, #PK_SAVING]
    ldr x11, [x9, #PK_CHUNK]
    str wzr, [x11, #CH_PINS]
    mov w12, #2
    str w12, [x11, #CH_MODIFIED]
3:  add x9, x9, #PK_SIZE
    sub w10, w10, #1
    b 1b
2:  stp wzr, wzr, [x28, #ST_NGEN]   ; and ST_NLIGHT
    stp wzr, wzr, [x28, #ST_NMESH]  ; and ST_NSAVE
    stp wzr, wzr, [x28, #ST_NHOTL]  ; and ST_NGROUP
    stp wzr, wzr, [x28, #ST_DRAWN]  ; and ST_QUADS
    str wzr, [x28, #ST_SWEEP]
    str wzr, [x28, #ST_AGAIN]

    ; Everything modified is parked by now
    bl _stream_flush
    mov w19, w0
1:  ldr x0, [x28, #ST_POOL]
    cbz x0, 2f
    ldr x9, [x0]
    str x9, [x28, #ST_POOL]
    bl _free
    b 1b
2:  ldr w9, [x28, #ST_NPARK]
    cbnz w9, 9f
    ldr x0, [x28, #ST_PARK]
    str xzr, [x28, #ST_PARK]
    str wzr, [x28, #ST_PARKCAP]
    bl _free
    str wzr, [x28, #ST_NLOGGED]     ; the next world has its own damage
    str wzr, [x28, #ST_SAVEBAD]
9:  mov w0, w19
    LEAVE

; _stream_drop(): gives up the chunks a _stream_shutdown that returned -1 has kept, unsaved. Without it they would go into
; the world that is opened next. Only between _stream_shutdown and _stream_init. Main thread.
FN _stream_drop
    ENTER
    BASES
    mov w0, #1                      ; the others, whatever becomes of their changes
    GOT x16, _dim_drop_all
    blr x16
1:  ldr w9, [x28, #ST_NPARK]
    cbz w9, 2f
    ldr x9, [x28, #ST_PARK]
    ldr x19, [x9, #PK_CHUNK]
    mov x0, x19
    bl find_parked
    bl unpark
    mov x0, x19
    bl _chunk_free
    b 1b
2:  ldr x0, [x28, #ST_PARK]
    str xzr, [x28, #ST_PARK]
    str wzr, [x28, #ST_PARKCAP]
    bl _free
    str wzr, [x28, #ST_NLOGGED]
    str wzr, [x28, #ST_SAVEBAD]
    str wzr, [x28, #ST_ASRES]
    LEAVE

; ---------------------------------------------------------------- a server's world

; _stream_remote(w0 1 = the chunks come from a server, 0 = our own world). Only while the stream is shut down.
; With 1 nothing is loaded, generated, parked or saved; chunks come by _stream_put and go by _stream_forget, by a
; newer _stream_put or by _stream_shutdown, never because the player is far away.
FN _stream_remote
    ADR x9, remote
    cmp w0, #0
    cset w0, ne
    str w0, [x9]
    ret

; hold(x22 record): waits until no job uses its chunk. Its results are taken meanwhile. Clobbers x23.
.p2align 2
hold:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
1:  ldr x9, [x22, #R_CHUNK]
    ldr w9, [x9, #CH_PINS]
    cbz w9, 2f
    bl poll_all
    mov w23, w0
    bl upload_group
    mov x0, #-1
    bl upload_some
    cbnz w23, 1b
    mov w0, #50
    bl _usleep
    b 1b
2:  ldp x29, x30, [sp], #16
    ret

; _stream_put(chunk*): a chunk from _chunk_new with blocks, heights and light. The store owns it from now on. One
; that is there already is replaced, after waiting for the jobs that use it. Main thread.
FN _stream_put
    ENTER
    BASES
    mov x19, x0
    ldp w20, w21, [x19, #CH_X]
    REC x22, w20, w21, 9
    ldrb w9, [x22, #R_STATE]
    cbz w9, 1f
    ldp w9, w10, [x22, #R_X]
    cmp w9, w20
    ccmp w10, w21, #0, eq
    b.ne 1f                         ; others of its slot stay
    bl hold
    mov x0, x22
    bl unload
1:  mov x0, x19
    mov w1, #0
    bl install
    mov w0, w20
    mov w1, w21
    bl _stream_remesh
    LEAVE

; _stream_hold(w0 cx, w1 cz) -> chunk* or NULL. No job uses the chunk when it returns, so that its light may be
; written until the next _stream_* call. _stream_remesh follows. Main thread.
FN _stream_hold
    ENTER
    BASES
    REC x22, w0, w1, 9
    ldrb w9, [x22, #R_STATE]
    ldp w10, w11, [x22, #R_X]
    cmp w9, #RS_LIVE
    ccmp w10, w0, #0, eq
    ccmp w11, w1, #0, eq
    mov x0, #0
    b.ne 1f
    bl hold
    ldr x0, [x22, #R_CHUNK]
1:  LEAVE

; _stream_remesh(w0 cx, w1 cz): the meshes of the chunk and of the eight around it are made again
FN _stream_remesh
    ENTER
    BASES
    mov w20, w0
    mov w21, w1
    mov w23, #-1
3:  mov w24, #-1
4:  add w9, w20, w24
    add w10, w21, w23
    REC x1, w9, w10, 11
    ldrb w11, [x1, #R_STATE]
    ldp w12, w13, [x1, #R_X]
    cmp w11, #RS_LIVE
    ccmp w12, w9, #0, eq
    ccmp w13, w10, #0, eq
    b.ne 41f
    MOV32 w0, ALL
    bl want_mesh
41: add w24, w24, #1
    cmp w24, #1
    b.le 4b
    add w23, w23, #1
    cmp w23, #1
    b.le 3b
    LEAVE

; _stream_pending(w0 x, w1 y, w2 z) -> w0 1 while the mesh of the section of that block may be older than its blocks.
; Main thread
FN _stream_pending
    ENTER
    BASES
    asr w9, w0, #4
    asr w10, w2, #4
    REC x3, w9, w10, 11
    ldrb w11, [x3, #R_STATE]
    ldp w12, w13, [x3, #R_X]
    cmp w11, #RS_LIVE
    ccmp w12, w9, #0, eq
    ccmp w13, w10, #0, eq
    mov w0, #0
    b.ne 9f
    sub w1, w1, #MIN_Y
    lsr w1, w1, #4
    cmp w1, #NSECT
    b.hs 9f
    ldr x9, [x3, #R_CHUNK]
    ldr w9, [x9, #CH_DIRTY]
    ldr w10, [x3, #R_MREQ]
    orr w9, w9, w10
    lsr w9, w9, w1
    ldrb w10, [x3, #R_MJOB]
    orr w9, w9, w10
    and w0, w9, #1
9:  LEAVE

; _stream_touch(w0 x, w1 y, w2 z, w3 1 have them made again, 0 ask, 2 ask for jobs) -> w0 1 while a mesh that shows how that block looks was not
; made after the last mark; with 2: while one of them is being made. All that are marked at once are swapped at once near the player, as those of an
; edit. Main thread. For blocks that only look different (wormhole.s)
FN _stream_touch
    ENTER
    BASES
    mov w19, w0
    mov w20, w2
    mov w21, w3
    mov w22, #0
    sub w9, w1, #MIN_Y+2                ; the mesher looks 2 blocks out
    mov w10, #0
    mov w12, #1
.rept 2
    asr w11, w9, #4
    cmp w11, #NSECT
    lsl w13, w12, w11
    csel w13, w13, wzr, lo
    orr w10, w10, w13
    add w9, w9, #4
.endr
    mov w23, w10
    mov w24, #0                         ; bit 0: x + 2, bit 1: z + 2
1:  sub w9, w19, #2
    sub w10, w20, #2
    ubfiz w11, w24, #2, #1
    add w9, w9, w11
    lsr w11, w24, #1
    add w10, w10, w11, lsl #2
    asr w9, w9, #4
    asr w10, w10, #4
    REC x1, w9, w10, 11
    ldrb w11, [x1, #R_STATE]
    ldp w12, w13, [x1, #R_X]
    cmp w11, #RS_LIVE
    ccmp w12, w9, #0, eq
    ccmp w13, w10, #0, eq
    b.ne 3f
    cmp w21, #1
    b.ne 2f
    mov w0, w23
    bl want_mesh
    strb w21, [x1, #R_VEIL]
2:  ldrb w9, [x1, #R_VEIL]
    ldrb w10, [x1, #R_MJOB]
    cmp w21, #2
    csel w9, w10, w9, eq
    cmp w9, #0
    csinc w22, w22, wzr, eq
3:  add w24, w24, #1
    cmp w24, #4
    b.ne 1b
    mov w0, w22
    LEAVE

; _stream_remesh_all(void): every mesh is made again, the old one stays until then. For a setting the mesher bakes
; in, such as the biome blend. Main thread.
FN _stream_remesh_all
    RECS x1
    ADR x9, st
    NRECS w10, x9
    MOV32 w0, ALL
1:  ldrb w11, [x1, #R_STATE]
    cmp w11, #RS_LIVE
    b.ne 2f
    ldr w9, [x1, #R_MREQ]
    orr w9, w9, w0
    str w9, [x1, #R_MREQ]
2:  add x1, x1, #R_SIZE
    subs w10, w10, #1
    b.ne 1b
    ret

; _stream_forget(w0 cx, w1 cz): the server took the chunk away. It leaves with one of the next updates. Main thread.
FN _stream_forget
    ENTER
    BASES
    REC x2, w0, w1, 9
    ldrb w9, [x2, #R_STATE]
    ldp w10, w11, [x2, #R_X]
    cmp w9, #RS_LIVE
    ccmp w10, w0, #0, eq
    ccmp w11, w1, #0, eq
    b.ne 1f
    mov w9, #1
    strb w9, [x2, #R_GONE]
    str w9, [x28, #ST_RECENTER]
1:  LEAVE

; structure.s and worldgen.s; not at the start of the section, see STUB in worldgen.s
.text
.globl _gen_areas, _sg_flush, _sg_loaded, _dim_each, _dim_drop_all, _gen_world
.weak_definition _gen_world
.weak_definition _dim_each
.weak_definition _dim_drop_all
.weak_definition _gen_areas
.weak_definition _sg_flush
.weak_definition _sg_loaded
.p2align 2
_dim_each:                          ; without dimension.s
    mov w0, w2
    ret
_gen_world:
_dim_drop_all:
    mov x0, #0
    ret
_gen_areas:
_sg_flush:
_sg_loaded:
    ret

; What is a level's own: {address, bytes}, ended by 0. _dim_enter exchanges it, so no worker may use it: they have
; `views`. `gorder` is the same for all, and with it ST_NGORDER; `later` is by dimension
.section __DATA,__const
.p2align 3
.globl _stream_level
_stream_level:
    .quad st, ST_NGORDER
    .quad recs, 8 + (1 << 33) + ((RECS_BYTES >> 16) << 48)    ; mapped: own_recs
    .quad order, (2*SPAN+1)*(2*SPAN+1)*4
    .quad areas, 8 + (1 << 32)      ; allocated: more
    .quad served, 16
    .quad 0
.text
