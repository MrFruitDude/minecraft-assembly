; Distant terrain beyond the full chunks (docs/LOD.md): which tiles there are, the threads that make them, their memory
; and the draw. Off unless _lod_set or MCASM_LOD asks for it; off, nothing here is allocated, compiled or started.
; After reference/horizon/crates/horizon-client-render/src/lod.rs and gfx/lod.rs.
;
; A tile is 16 x 16 cells of 1 << level blocks. The plan starts from tiles of the highest level and splits the near ones.
; A tile that still lacks some of its four children is drawn itself, so nothing is missing once the coarsest are there.
;   main thread: _lod_far, _lod_frame, then _lod_draw from within the world pass of gfx.s
;   workers:     take the most wanted tile, sample and mesh it (lodgen.s), copy it into the shared buffer
; One mutex guards the tiles, the pages and the wish list.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "worldgen.inc"
.include "sky.inc"
.include "lod.inc"

.set MAX_TILES, 16384
.set BUCKETS, 4096
.set PAGE_QUADS, 64
.set STORE_MIB, 64
.set PAGES, STORE_MIB*1048576/(PAGE_QUADS*LQ_SIZE)      ; 87381 of 768 bytes
.set MAX_WORKERS, 3
.set STACK, 1 << 20
.set QOS_UTILITY, 0x11          ; behind the game, its ticks and the chunk workers
.set MAX_DISTANCE, 1024
.set SPLIT, 8                   ; a tile splits when it is nearer than this many of its sides
.set FLYING, 128                ; height from which on the camera's own counts as distance
.set MARGIN, 2                  ; chunks around a tile that must be there before nobody needs it
.set SLOTS, 4                   ; frames of the GPU that may still read
.set REST, 8                    ; frames between two plans while tiles arrive
.set EYE_AIR, 512               ; the air's fog ends farther away only in the open

; TL: a tile
.set TL_X, 0                    ; i32 in tiles of its level
.set TL_Z, 4
.set TL_LEVEL, 8                ; u8
.set TL_ST, 9                   ; u8 TS_*
.set TL_NEXT, 10                ; u16 in its bucket or on the free list, NONE at the end
.set TL_SEEN, 12                ; u32 last plan that wanted it
.set TL_FIRST, 16               ; u32 first quad in the store
.set TL_COUNT, 20               ; u32
.set TL_LOW, 24                 ; i32 lowest and highest surface
.set TL_HIGH, 28
.set TL_SHIFT, 5
.set TS_NONE, 0                 ; nobody has begun
.set TS_WORK, 1
.set TS_READY, 2
.set NONE, 0xffff
.set NEARBIT, 31                ; in the draw list: touches the area of the mask

; SC: colours of a state
.set SC_TOP, 0                  ; u32 red, green, blue, 0x80 | tint. 0: not looked up yet
.set SC_SIDE, 4
.set SC_OVER, 8                 ; u32 of the picture laid over the side, as grass has
.set SC_SHARE, 12               ; u32 the share of the side it covers, of 256
.set SC_SHIFT, 4

; FC: the constants of lod.metal
.set FC_VIEWPROJ, 0
.set FC_FOG, 64
.set FC_FOGK, 80
.set FC_WATER, 96               ; share of the water's colour, sea level, what the water lies lower, shade of a top
.set FC_CORNER, 112
.set FC_SKY, 128                ; u32[16] the light map without light of blocks
.set FC_BASE, 192               ; i32 its block x and z, a multiple of 128 below; f32 how far it is from there
.set FC_PART, 200
.set FC_BYTES, 208

; the module's state
.set L_MUTEX, 0                 ; 64 bytes
.set L_DIST, 64                 ; u32 chunks, 0 = off
.set L_ASKED, 68                ; u32 the environment has been read
.set L_RUN, 72                  ; u32 workers are there, for L_SEED
.set L_STOP, 76                 ; u32
.set L_SEED, 80                 ; i64
.set L_WG, 88                   ; WG*, their own
.set L_ZONE, 96                 ; malloc zone of the generator and the samplers
.set L_NWORK, 104               ; u32
.set L_BUSY, 108                ; u32 tiles being made
.set L_THREADS, 112             ; pthread_t[MAX_WORKERS]
.set L_PLAN, 136                ; u32 number of the plan
.set L_AGE, 140                 ; u32 frames since
.set L_NEWS, 144                ; u32 a tile has arrived
.set L_FULL, 148                ; u32 no room was left
.set L_CAMX, 152                ; i32 camera's block
.set L_CAMY, 156
.set L_CAMZ, 160
.set L_AT, 164                  ; i32[2] eighths the last plan was for
.set L_MASKX, 172               ; i32 chunk of the mask's corner
.set L_MASKZ, 176
.set L_QHEAD, 180               ; u32 quarantine: next to leave, next to enter
.set L_QTAIL, 184
.set L_NVIS, 188                ; u32 tiles and quads of the last frame
.set L_VISQ, 192
.set L_NDRAW, 196               ; u32
.set L_NWANT, 200               ; u32
.set L_FREETILE, 204            ; u32 head of the free list
.set L_NTILES, 208              ; u32 in use
.set L_NPAGES, 212              ; u32 pages of tiles, without those in quarantine
.set L_CURSOR, 216              ; u32 page the next search starts at
.set L_FRAMES, 220              ; u32 frames of the renderer with distant terrain on
.set L_BUF, 224                 ; MTLBuffer of the store
.set L_QUADS, 232               ; its bytes
.set L_TBUF, 240                ; MTLBuffer of Tile[SLOTS][MAX_TILES/2]
.set L_TILEAT, 248
.set L_PIPE, 256                ; pipeline states: plain, beside the mask
.set L_BEGAN, 272               ; u64 when the workers started
.set L_SAID, 280                ; u32 the log has the time it took
.set L_LOG, 284                 ; u32 MCASM_LOD_LOG
.set L_WAIT, 288                ; u32 MCASM_LOD_WAIT: a frame waits for all its tiles
.set L_SNOW, 292                ; u32 colours: snow, ice, water without its tint
.set L_ICE, 296
.set L_WATER, 300               ; its share of what one sees in the top byte
.set L_BYLEVEL, 304             ; u32[8]
.set L_STALE, 432               ; u32 full chunks have come or gone since the plan
.set L_ON, 436                  ; u32 the last frame had distant terrain
.set L_COND, 336                ; 48: there is work, or L_STOP
.set L_DONE, 384                ; 48: a worker has finished a tile
.set L_BESIDE, 440              ; u32 the plan is for the overworld as a wormhole shows it, while he is in another dimension
.set L_SOIL, 448                ; u16[8] blocks trees stand on
.set L_SCAN, 464                ; u32 tile the next look for lod_spread begins with
.set L_PLAIN, 480               ; pipeline states without rays, for a mouth's cube map: the full chunks there have the game's own light
.set L_SIZE, 496
.set MAXQ, MAX_TILES             ; quarantine: all of them at once
.set MAXVIS, 8192

.comm _hr_library, 8, 3
.ifdef HARNESS
.comm _drawn, 48, 3              ; for tests: what was drawn since the last report (main.s, "drawn:"), for the frame, for pictures of his own
                                 ; level and for those of the far one, each u32 the levels their sections are of as 1 << dimension, sections, tiles
.endif
.comm _hr_on, 4, 2
.comm _gfx_world_format, 4, 2
.comm _lod_land, 32, 3           ; LAN_*: with rays, what they meet of distant terrain
.zerofill __DATA,__bss,lod,L_SIZE,6
.globl _lod_beside_fn
.zerofill __DATA,__common,_lod_beside_fn,8,3    ; 0, or fn(f64 out[3], u64 mask[64]) -> w0 1: he is not in the overworld but sees it from there, and
                                                ; these chunks around that place are drawn, as _stream_meshed says (wormhole.s)
.zerofill __DATA,__bss,tiles,MAX_TILES << TL_SHIFT,6
.zerofill __DATA,__bss,heads,BUCKETS*2,6
.zerofill __DATA,__bss,pages,PAGES + 64,6       ; u8 1 = used
.zerofill __DATA,__bss,quarantine,MAXQ*16,6     ; {u32 frame, first page, pages, -}
.zerofill __DATA,__bss,wants,MAX_TILES*8,6      ; {u32 key, tile}: the least key first
.zerofill __DATA,__bss,draws,MAX_TILES*4,6      ; u32 tile | NEARBIT
.zerofill __DATA,__bss,sorted,MAX_TILES*4,6
.zerofill __DATA,__bss,mask,512,6               ; u64[64]
.zerofill __DATA,__bss,plan_mask,520,6          ; the one of the plan, and its corner
.zerofill __DATA,__bss,shades,65536 << SC_SHIFT,6

; WD: the trees of a biome of the pack
.set WD_KIND, 0                 ; u8[4] TK
.set WD_MEAN, 4                 ; u32 for wide cells: the mean of the leaves, their share of 256, and how much higher it is
.set WD_UPTO, 8                 ; u16[4] of 4096 places of 4 x 4 blocks, how many have a tree of this kind or one before it
.set WD_COLOR, 16               ; u32[4] their leaves
.set WD_SHARE, 32               ; u8
.set WD_LIFT, 33                ; u8
.set WD_SHIFT, 6
.zerofill __DATA,__bss,woods,256 << WD_SHIFT,6
.set TREE_LEVEL, 2              ; cells up to 1 << 2 blocks show single trees

.section __TEXT,__const
.globl lod_metal
lod_metal:
    .incbin "src/shaders/lod.metal"
    .byte 0
.text

.macro LOCK
    ADR x0, lod
    bl _pthread_mutex_lock
.endm
.macro UNLOCK
    ADR x0, lod
    bl _pthread_mutex_unlock
.endm

; ---------------------------------------------------------------------------------------------------
; Settings
; ---------------------------------------------------------------------------------------------------

; _lod_set(w0 chunks): how far distant terrain reaches from now on, 0 for none. Main thread
FN _lod_set
    ADR x9, lod
    mov w10, #MAX_DISTANCE
    cmp w0, w10
    csel w0, w0, w10, lo
    str w0, [x9, #L_DIST]
    mvn w10, wzr
    str w10, [x9, #L_AGE]           ; plan at once
    ret

; lod_env(): the first time, MCASM_LOD, MCASM_LOD_LOG and MCASM_LOD_WAIT. Main thread
lod_env:
    ENTER
    ADR x19, lod
    mov w9, #1
    str w9, [x19, #L_ASKED]
    CSTR x0, "MCASM_LOD_LOG"
    bl _getenv
    cmp x0, #0
    cset w9, ne
    str w9, [x19, #L_LOG]
    CSTR x0, "MCASM_LOD_WAIT"
    bl _getenv
    cmp x0, #0
    cset w9, ne
    str w9, [x19, #L_WAIT]
    CSTR x0, "MCASM_LOD"
    bl _getenv
    cbz x0, 9f
    bl _atoi
    cmp w0, #0
    csel w0, w0, wzr, gt
    bl _lod_set
9:  LEAVE

; _lod_far(s0 far plane) -> s0 the far plane with distant terrain. Main thread, before the projection is made. Where the last
; frame had none, in another dimension or on a server, it stays
FN _lod_far
    ADR x9, lod
    ldp w11, w10, [x9, #L_DIST]     ; and L_ASKED
    ldr w12, [x9, #L_ON]
    ands w12, w12, w10
    b.eq 1f
    mov w10, w11
    cbz w10, 1f
    lsl w10, w10, #5                ; twice the distance
    scvtf s1, w10
    fmax s0, s0, s1
1:  ret

; _lod_stats(u32 out[6]): tiles in memory, wanted, pages used, their number; tiles and quads of the last frame
FN _lod_stats
    ADR x9, lod
    ldr w10, [x9, #L_NTILES]
    ldr w11, [x9, #L_NWANT]
    stp w10, w11, [x0]
    ldr w10, [x9, #L_NPAGES]
    MOV32 w11, PAGES
    stp w10, w11, [x0, #8]
    ldp w10, w11, [x9, #L_NVIS]
    stp w10, w11, [x0, #16]
    ret

; _lod_drawn(i32 out[][4], w1 room) -> w0 tiles of the last plan, nearest first: first block x, z, side, quads. For tests
FN _lod_drawn
    ADR x9, lod
    ldr w9, [x9, #L_NDRAW]
    cmp w9, w1
    csel w9, w9, w1, lo
    ADR x10, sorted
    ADR x11, tiles
    mov w12, #0
1:  cmp w12, w9
    b.eq 2f
    ldr w13, [x10, w12, uxtw #2]
    ubfiz x13, x13, #TL_SHIFT, #16
    add x13, x11, x13
    ldp w14, w15, [x13, #TL_X]
    ldrb w16, [x13, #TL_LEVEL]
    ldr w13, [x13, #TL_COUNT]
    add w17, w16, #4
    lsl w14, w14, w17
    lsl w15, w15, w17
    mov w17, #16
    lsl w17, w17, w16
    stp w14, w15, [x0], #8
    stp w17, w13, [x0], #8
    add w12, w12, #1
    b 1b
2:  mov w0, w9
    ret

; ---------------------------------------------------------------------------------------------------
; Start and end
; ---------------------------------------------------------------------------------------------------

; lod_start(x0 seed): the generator, the store and the workers. Main thread. The first time in a process it compiles the
; shaders too. -> w0 1, or 0 without a Metal device
lod_start:
    ENTER 96
    ADR x19, lod
    str x0, [x19, #L_SEED]
    ldr x9, [x19, #L_BUF]
    cbnz x9, 1f
    bl lod_metal_init
    cbz w0, 9f
    mov x0, x19
    mov x1, #0
    bl _pthread_mutex_init
    add x0, x19, #L_COND
    mov x1, #0
    bl _pthread_cond_init
    add x0, x19, #L_DONE
    mov x1, #0
    bl _pthread_cond_init
1:  bl lod_clear
    bl lod_fixed                    ; each time: another resource pack may be in
    ; a generator of its own, in a zone of its own: the game may close its worlds whenever it likes
    mov x0, #0
    mov w1, #0
    bl _malloc_create_zone
    str x0, [x19, #L_ZONE]
    bl _wa_as
    mov x20, x0
    ldr x0, [x19, #L_SEED]
    mov w1, #0
    mov x2, #0
    mov x3, #0
    bl _wg_make
    str x0, [x19, #L_WG]
    mov x0, x20
    bl _wa_as
    str wzr, [x19, #L_STOP]
    str wzr, [x19, #L_SAID]
    bl _rt_time_ns
    str x0, [x19, #L_BEGAN]
    ; a quarter of the cores, 1 to MAX_WORKERS
    mov w0, #58                     ; _SC_NPROCESSORS_ONLN
    bl _sysconf
    lsr w21, w0, #2
    cmp w21, #MAX_WORKERS
    mov w9, #MAX_WORKERS
    csel w21, w21, w9, lo
    cmp w21, #1
    csinc w21, w21, wzr, hi
    mov x0, sp
    bl _pthread_attr_init
    mov x0, sp
    mov x1, #STACK
    bl _pthread_attr_setstacksize
    mov x0, sp
    mov w1, #QOS_UTILITY
    mov w2, #0
    bl _pthread_attr_set_qos_class_np
    mov w22, #0
2:  add x0, x19, #L_THREADS
    add x0, x0, w22, uxtw #3
    mov x1, sp
    ADR x2, worker
    mov x3, #0
    bl _pthread_create
    cbnz w0, 3f
    add w22, w22, #1
    cmp w22, w21
    b.lo 2b
3:  str w22, [x19, #L_NWORK]
    mov x0, sp
    bl _pthread_attr_destroy
    mov w9, #1
    str w9, [x19, #L_RUN]
    mov w0, #1
9:  LEAVE

; _lod_stop(): ends the workers and gives their memory back; the next _lod_frame starts anew. Call it before the pictures of
; the blocks change (rpload.s) and nothing else: closing a world does not need it, for the workers never look at one. Main thread
FN _lod_stop
    ENTER
    ADR x19, lod
    ldr w9, [x19, #L_RUN]
    cbz w9, 9f
    LOCK
    mov w9, #1
    str w9, [x19, #L_STOP]
    add x0, x19, #L_COND
    bl _pthread_cond_broadcast
    UNLOCK
    ldr w20, [x19, #L_NWORK]
1:  cbz w20, 2f
    sub w20, w20, #1
    add x9, x19, #L_THREADS
    ldr x0, [x9, w20, uxtw #3]
    mov x1, #0
    bl _pthread_join
    b 1b
2:  ldr x0, [x19, #L_ZONE]
    bl _malloc_destroy_zone
    stp xzr, xzr, [x19, #L_WG]      ; and L_ZONE
    str wzr, [x19, #L_RUN]
    str wzr, [x19, #L_NDRAW]
    str wzr, [x19, #L_ON]
    ADR x0, shades
    mov x1, #65536 << SC_SHIFT
    bl _bzero
9:  LEAVE

; lod_clear(): no tiles. Pages the GPU may still read stay in quarantine. No worker may run
lod_clear:
    ENTER
    ADR x19, lod
    ADR x20, tiles
    mov w21, #0
1:  add x0, x20, x21, lsl #TL_SHIFT
    ldrb w9, [x0, #TL_ST]
    cmp w9, #TS_READY
    b.ne 2f
    bl lod_unpage
2:  add x9, x20, x21, lsl #TL_SHIFT
    add w21, w21, #1
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    mov w10, #NONE
    cmp w21, #MAX_TILES
    csel w10, w10, w21, eq
    strh w10, [x9, #TL_NEXT]
    b.ne 1b
    ADR x0, heads
    mov w1, #0xff
    mov x2, #BUCKETS*2
    bl _memset
    bl lod_forget
    str wzr, [x19, #L_FREETILE]
    str wzr, [x19, #L_NTILES]
    str wzr, [x19, #L_NWANT]
    str wzr, [x19, #L_NDRAW]
    str wzr, [x19, #L_BUSY]
    str wzr, [x19, #L_FULL]
    LEAVE

; lod_metal_init() -> w0 1: buffers and pipelines, once in a process
lod_metal_init:
    ENTER 16
    ADR x19, lod
    bl _MTLCreateSystemDefaultDevice
    cbz x0, 9f
    mov x20, x0
    MOV32 x2, STORE_MIB*1048576
    mov x3, #0                      ; shared
    MSG "newBufferWithLength:options:"
    cbz x0, 9f
    mov x21, x0
    MSG "contents"
    str x0, [x19, #L_QUADS]
    mov x0, x20
    mov x2, #SLOTS*MAXVIS*16
    mov x3, #0
    MSG "newBufferWithLength:options:"
    cbz x0, 9f
    str x0, [x19, #L_TBUF]
    MSG "contents"
    str x0, [x19, #L_TILEAT]
    ADR x9, _hr_library             ; with rays: heights and colours for them
    ldr x9, [x9]
    cbz x9, 13f
    mov x0, x20
    MOV32 x2, LDA_SIZE
    mov x3, #0
    MSG "newBufferWithLength:options:"
    cbz x0, 9f
    ADR x9, _lod_land
    str x0, [x9, #LAN_BUF]
    MSG "contents"
    ADR x9, _lod_land
    str x0, [x9, #LAN_ADDR]
13: CLS x0, NSString
    ADR x2, lod_metal
    MSG "stringWithUTF8String:"
    mov x2, x0
    mov x0, x20
    mov x3, #0
    str xzr, [sp]
    mov x4, sp
    MSG "newLibraryWithSource:options:error:"
    CSTR x9, "lod: the shaders do not compile"
    cbz x0, 8f
    mov x22, x0
    ADR x9, _hr_library             ; rthw.s: shaders in its light
    ldr x9, [x9]
    cbz x9, 11f
    mov x22, x9
    mov x0, x9
    bl _objc_retain
11: mov w23, #0
1:  CLS x0, MTLRenderPipelineDescriptor
    MSG "new"
    mov x24, x0
    ADR x9, _hr_library
    ldr x9, [x9]
    cmp x9, #0
    ccmp w23, #2, #2, ne            ; 2 and 3: those without rays, and all of them when there are none
    cset w26, lo                    ; with rays, one of the first two
    CSTR x0, "lod_vs"
    CSTR x9, "lod_rt_vs"
    cmp w26, #0
    csel x0, x0, x9, eq
    bl lod_function
    mov x2, x0
    mov x0, x24
    MSG "setVertexFunction:"
    CSTR x0, "lod_fs"
    CSTR x9, "lod_near_fs"
    cbz w26, 12f
    CSTR x0, "lod_rt_fs"
    CSTR x9, "lod_rt_near_fs"
12: tst w23, #1
    csel x0, x0, x9, eq
    bl lod_function
    mov x2, x0
    mov x0, x24
    MSG "setFragmentFunction:"
    mov x0, x24
    mov x2, #252                    ; Depth32Float
    MSG "setDepthAttachmentPixelFormat:"
    mov x0, x24
    MSG "colorAttachments"
    mov x2, #0
    MSG "objectAtIndexedSubscript:"
    ADR x9, _gfx_world_format
    ldr w9, [x9]
    mov w2, #80                     ; BGRA8Unorm
    cmp w9, #0
    csel w2, w9, w2, ne
    MSG "setPixelFormat:"
    mov x0, x20
    mov x2, x24
    str xzr, [sp]
    mov x3, sp
    MSG "newRenderPipelineStateWithDescriptor:error:"
    CSTR x9, "lod: no pipeline"
    cbz x0, 8f
    add x9, x19, #L_PIPE
    add x10, x19, #L_PLAIN - 16
    cmp w23, #2
    csel x9, x9, x10, lo
    str x0, [x9, w23, uxtw #3]
    mov x0, x24
    bl _objc_release
    add w23, w23, #1
    ADR x9, _hr_library
    ldr x9, [x9]
    cmp x9, #0
    mov w10, #2
    mov w11, #4
    csel w10, w10, w11, eq
    cmp w23, w10
    b.ne 1b
    mov x0, x22
    bl _objc_release
    str x21, [x19, #L_BUF]          ; now it is there
    mov w0, #1
    LEAVE
8:  mov x0, x9
    bl _rt_panic
9:  mov w0, #0
    LEAVE

; lod_function(cstr) -> function of the library x22. It stays, as the pipelines do
lod_function:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x2, x0
    CLS x0, NSString
    MSG "stringWithUTF8String:"
    mov x2, x0
    mov x0, x22
    MSG "newFunctionWithName:"
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------------------------------------------
; Memory
; ---------------------------------------------------------------------------------------------------

; lod_page(w0 quads, more than 0) -> w0 first page or -1. With the mutex. Leaf
lod_page:
    ADR x8, lod
    ADR x7, pages
    add w1, w0, #PAGE_QUADS - 1
    lsr w1, w1, #6                  ; pages
    MOV32 w2, PAGES
    ldr w3, [x8, #L_CURSOR]
    mov w4, #0                      ; free ones in a row up to w3
    add w5, w2, w1                  ; left to look at
1:  cmp w3, w2
    b.lo 2f
    mov w3, #0
    mov w4, #0
2:  ldrb w9, [x7, w3, uxtw]
    add w3, w3, #1
    cmp w9, #0
    csinc w4, wzr, w4, ne
    cmp w4, w1
    b.eq 3f
    subs w5, w5, #1
    b.ne 1b
    mov w0, #-1
    ret
3:  str w3, [x8, #L_CURSOR]
    sub w0, w3, w1
    ldr w9, [x8, #L_NPAGES]
    add w9, w9, w1
    str w9, [x8, #L_NPAGES]
    add x7, x7, w0, uxtw
    mov w9, #1
4:  strb w9, [x7], #1
    subs w1, w1, #1
    b.ne 4b
    ret

; lod_unpage(TL*): its pages are free once no frame of the GPU can read them. With the mutex. Leaf
lod_unpage:
    ldp w1, w2, [x0, #TL_FIRST]
    cbz w2, 9f
    str wzr, [x0, #TL_COUNT]
    lsr w1, w1, #6
    add w2, w2, #PAGE_QUADS - 1
    lsr w2, w2, #6
    ADR x8, lod
    ldp w3, w4, [x8, #L_QHEAD]
    sub w5, w4, w3
    cmp w5, #MAXQ
    b.hs 9f                         ; never: there are not that many plans in four frames. The pages would stay used
    ADR x7, quarantine
    and w5, w4, #MAXQ - 1
    add x7, x7, w5, uxtw #4
    ldr w6, [x8, #L_FRAMES]
    stp w6, w1, [x7]
    str w2, [x7, #8]
    add w4, w4, #1
    str w4, [x8, #L_QTAIL]
    ldr w6, [x8, #L_NPAGES]         ; no tile has them any more
    sub w6, w6, w2
    str w6, [x8, #L_NPAGES]
9:  ret

; lod_forget(): no heights for rays. Leaf
lod_forget:
    ADR x9, _lod_land
    str wzr, [x9, #LAN_HIGH]
    ldr x9, [x9, #LAN_ADDR]
    cbz x9, 2f
    MOV32 w10, LDA_NONE
    dup v0.4s, w10
    mov w10, #LDA_MOST/32
1:  stp q0, q0, [x9], #32
    subs w10, w10, #1
    b.ne 1b
2:  ret

; lod_spread(): puts tiles that have come into the heights rays meet: a place for 32 x 32 tiles of each level about the camera, which
; holds all that is drawn of it and what coarser ones stand behind. A look at some of the tiles a frame. Main thread, without the mutex
.set SPREAD_LOOK, 2048                  ; tiles looked at in a frame
.set SPREAD_MOST, 64                    ; and put in
lod_spread:
    ENTER
    ADR x19, lod
    ADR x20, _lod_land
    ldr x21, [x20, #LAN_ADDR]
    cbz x21, 9f
    mov x0, x19
    ldr w9, [x19, #L_WAIT]
    mov w22, #MAX_TILES
    mov w23, w22
    cbnz w9, 1f
    mov w22, #SPREAD_LOOK
    mov w23, #SPREAD_MOST
    bl _pthread_mutex_trylock
    cbnz w0, 9f                         ; a worker is at it: in the next frame
    b 2f
1:  bl _pthread_mutex_lock
2:  ldr w24, [x19, #L_SCAN]
    ADR x25, tiles
3:  add w24, w24, #1
    and w24, w24, #MAX_TILES - 1
    add x9, x25, x24, lsl #TL_SHIFT
    ldrb w10, [x9, #TL_ST]
    cmp w10, #TS_READY
    b.ne 8f
    ldp w11, w12, [x9, #TL_X]
    ldrb w13, [x9, #TL_LEVEL]
    ldr w14, [x19, #L_CAMX]             ; within 16 tiles of the camera's: no other one has its place
    ldr w15, [x19, #L_CAMZ]
    add w16, w13, #4
    asr w14, w14, w16
    asr w15, w15, w16
    sub w14, w11, w14
    sub w15, w12, w15
    add w14, w14, #16
    add w15, w15, #16
    orr w14, w14, w15
    cmp w14, #31
    b.hi 8f
    and w14, w11, #31
    and w15, w12, #31
    orr w14, w14, w15, lsl #5
    orr w14, w14, w13, lsl #10          ; its place
    ubfx w15, w11, #5, #16
    ubfx w16, w12, #5, #16
    orr w15, w15, w16, lsl #16
    add x26, x21, x14, lsl #2
    ldr w16, [x26]
    cmp w16, w15
    b.eq 8f
    MOV32 w16, LDA_NONE                 ; not while it changes
    str w16, [x26]
    dmb ish
    add x16, x21, #LDA_MOST
    ldr w17, [x9, #TL_HIGH]
    strh w17, [x16, x14, lsl #1]
    scvtf s0, w17
    ldr s1, [x20, #LAN_HIGH]
    fmax s0, s0, s1
    str s0, [x20, #LAN_HIGH]
    MOV32 w16, LDA_TOPS
    add x16, x21, x16
    add x16, x16, x14, lsl #9           ; i16[256]
    MOV32 w17, LDA_COLORS
    add x17, x21, x17
    add x17, x17, x14, lsl #10          ; u16[256][2]
    ldp w10, w11, [x9, #TL_FIRST]       ; and TL_COUNT
    mov w12, #LQ_SIZE
    ldr x9, [x19, #L_QUADS]
    umaddl x9, w10, w12, x9
4:  cbz w11, 7f
    ldr w0, [x9, #LQ_COLOR]
    ldr w10, [x9, #LQ_AT]
    ldrsh w1, [x9, #LQ_Y1]
    ubfx w2, w0, #3, #5                 ; red
    ubfx w3, w0, #10, #6
    ubfx w4, w0, #19, #5
    orr w2, w4, w2, lsl #11
    orr w2, w2, w3, lsl #5
    ubfx w3, w10, #5, #5                ; z
    and w4, w10, #31
    add w3, w4, w3, lsl #4              ; its first cell
    ubfx w4, w10, #10, #5               ; so many along x
    ubfx w5, w10, #15, #5               ; and z
    tst w10, #7 << 20
    b.ne 6f
    orr w2, w2, w2, lsl #16
41: add x6, x16, x3, lsl #1
    add x7, x17, x3, lsl #2
    mov w8, w4
5:  strh w1, [x6], #2
    str w2, [x7], #4
    subs w8, w8, #1
    b.ne 5b
    add w3, w3, #16
    subs w5, w5, #1
    b.ne 41b
    b 65f
6:  add x7, x17, x3, lsl #2             ; a side, after all tops: one cell wide
    cmp w4, #1
    mov w6, #4
    mov w8, #64
    csel w6, w6, w8, hi
    mul w5, w4, w5
61: strh w2, [x7, #2]
    add x7, x7, x6
    subs w5, w5, #1
    b.ne 61b
65: add x9, x9, #LQ_SIZE
    sub w11, w11, #1
    b 4b
7:  MOV32 w10, LDA_BLOCKS               ; the highest of each 4 x 4 cells
    add x10, x21, x10
    add x10, x10, x14, lsl #5
    mov w11, #4
71: ldp q0, q1, [x16], #32
    ldp q2, q3, [x16], #32
    ldp q4, q5, [x16], #32
    ldp q6, q7, [x16], #32
    smax v0.8h, v0.8h, v2.8h
    smax v1.8h, v1.8h, v3.8h
    smax v4.8h, v4.8h, v6.8h
    smax v5.8h, v5.8h, v7.8h
    smax v0.8h, v0.8h, v4.8h
    smax v1.8h, v1.8h, v5.8h
    smaxp v0.8h, v0.8h, v1.8h
    smaxp v0.8h, v0.8h, v0.8h
    str d0, [x10], #8
    subs w11, w11, #1
    b.ne 71b
    dmb ish
    str w15, [x26]
    subs w23, w23, #1
    b.eq 85f
8:  subs w22, w22, #1
    b.ne 3b
85: str w24, [x19, #L_SCAN]
    UNLOCK
9:  LEAVE

; lod_release(): what has been in quarantine long enough is free again. With the mutex. Leaf
lod_release:
    ADR x8, lod
    ADR x7, quarantine
    ADR x6, pages
    ldp w3, w4, [x8, #L_QHEAD]
    ldr w5, [x8, #L_FRAMES]
1:  cmp w3, w4
    b.eq 3f
    and w9, w3, #MAXQ - 1
    add x9, x7, w9, uxtw #4
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    sub w10, w5, w10
    cmp w10, #SLOTS
    b.lo 3f
    add x11, x6, w11, uxtw
2:  strb wzr, [x11], #1
    subs w12, w12, #1
    b.ne 2b
    add w3, w3, #1
    b 1b
3:  str w3, [x8, #L_QHEAD]
    ret

; HASH: bucket of level w0, x w1, z w2 -> x\r its u16*. Clobbers x9, x10
.macro HASH r
    MOV32 w9, 0x9e3779b1
    mul w9, w1, w9
    MOV32 w10, 0x85ebca6b
    mul w10, w2, w10
    eor w9, w9, w10, ror #13
    MOV32 w10, 0xc2b2ae35
    madd w9, w0, w10, w9
    eor w9, w9, w9, lsr #15
    and w9, w9, #BUCKETS - 1
    ADR \r, heads
    add \r, \r, x9, lsl #1
.endm

; lod_find(w0 level, w1 x, w2 z) -> x3 TL* or 0. Leaf, keeps x0-x2
lod_find:
    HASH x3
    ldrh w9, [x3]
    ADR x10, tiles
1:  mov w11, #NONE
    cmp w9, w11
    b.eq 2f
    add x3, x10, x9, lsl #TL_SHIFT
    ldp w11, w12, [x3]
    ldrb w13, [x3, #TL_LEVEL]
    ldrh w9, [x3, #TL_NEXT]
    cmp w11, w1
    ccmp w12, w2, #0, eq
    ccmp w13, w0, #0, eq
    b.ne 1b
    ret
2:  mov x3, #0
    ret

; lod_evict(w0 plans a tile has not been wanted for): gives such tiles up. With the mutex
lod_evict:
    ENTER
    ADR x19, lod
    mov w20, w0
    ldr w21, [x19, #L_PLAN]
    ADR x22, heads
    ADR x23, tiles
    mov w24, #0
1:  add x25, x22, w24, uxtw #1      ; where the number of the next is
2:  ldrh w9, [x25]
    mov w10, #NONE
    cmp w9, w10
    b.eq 5f
    add x26, x23, x9, lsl #TL_SHIFT
    ldrb w10, [x26, #TL_ST]
    ldr w11, [x26, #TL_SEEN]
    sub w11, w21, w11
    cmp w10, #TS_WORK               ; its worker has the number
    ccmp w11, w20, #0, ne
    b.lo 4f
    mov w27, w9
    ldrh w10, [x26, #TL_NEXT]
    strh w10, [x25]
    mov x0, x26
    bl lod_unpage
    ldr w10, [x19, #L_FREETILE]
    strh w10, [x26, #TL_NEXT]
    strb wzr, [x26, #TL_ST]
    str w27, [x19, #L_FREETILE]
    ldr w10, [x19, #L_NTILES]
    sub w10, w10, #1
    str w10, [x19, #L_NTILES]
    b 2b
4:  add x25, x26, #TL_NEXT
    b 2b
5:  add w24, w24, #1
    cmp w24, #BUCKETS
    b.ne 1b
    LEAVE

; ---------------------------------------------------------------------------------------------------
; Plan
; ---------------------------------------------------------------------------------------------------

; lod_under(w0 first block x, w1 z, w2 side, w3 margin) -> w0 bit 0: a full chunk is drawn somewhere in it or in the margin of
; so many chunks around; bit 1: everywhere there. Leaf
lod_under:
    ADR x8, lod
    ADR x7, mask
    mov w13, w3
    ldp w3, w4, [x8, #L_MASKX]
    asr w0, w0, #4
    asr w1, w1, #4
    lsr w2, w2, #4
    sub w0, w0, w3
    sub w1, w1, w4
    sub w3, w0, w13                 ; first and one past the last, with the margin
    sub w4, w1, w13
    add w5, w0, w2
    add w6, w1, w2
    add w5, w5, w13
    add w6, w6, w13
    mov w8, #2                      ; may be all under
    orr w9, w3, w4
    tbz w9, #31, 1f
    mov w8, #0
1:  mov w9, #64
    cmp w5, w9
    ccmp w6, w9, #0, le
    csel w8, w8, wzr, le
    cmp w3, #0
    csel w3, w3, wzr, gt
    cmp w4, #0
    csel w4, w4, wzr, gt
    cmp w5, w9
    csel w5, w5, w9, lt
    cmp w6, w9
    csel w6, w6, w9, lt
    mov w0, #0
    cmp w3, w5
    b.ge 4f
    cmp w4, w6
    b.ge 4f
    sub w5, w5, w3                  ; 1..64 bits from w3 on
    mov x10, #-1
    mov w9, #64
    sub w9, w9, w5
    lsr x10, x10, x9
    lsl x10, x10, x3
2:  ldr x11, [x7, w4, uxtw #3]
    and x11, x11, x10
    cmp x11, #0
    cset w12, ne
    orr w0, w0, w12
    cmp x11, x10
    csel w8, w8, wzr, eq
    add w4, w4, #1
    cmp w4, w6
    b.lt 2b
    orr w0, w0, w8
4:  ret

; lod_want(w0 level, w1 x, w2 z, w3 how pressing, the least first; x4 its TL* or 0): it is wanted. With the mutex. x19 = lod
lod_want:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x8, x4
    mov w7, w3
    cbnz x8, 5f
    ldr w9, [x19, #L_FREETILE]
    mov w10, #NONE
    cmp w9, w10
    b.eq 9f
    ADR x10, tiles
    add x8, x10, x9, lsl #TL_SHIFT
    ldrh w11, [x8, #TL_NEXT]
    str w11, [x19, #L_FREETILE]
    ldr w11, [x19, #L_NTILES]
    add w11, w11, #1
    str w11, [x19, #L_NTILES]
    mov w12, w9
    stp w1, w2, [x8]
    strb w0, [x8, #TL_LEVEL]
    strb wzr, [x8, #TL_ST]
    str xzr, [x8, #TL_FIRST]
    ldr w9, [x19, #L_PLAN]
    str w9, [x8, #TL_SEEN]
    HASH x3
    ldrh w9, [x3]
    strh w9, [x8, #TL_NEXT]
    strh w12, [x3]
5:  ldrb w9, [x8, #TL_ST]
    cbnz w9, 9f                     ; somebody is at it
    ADR x11, tiles
    sub x11, x8, x11
    lsr x11, x11, #TL_SHIFT
    ldr w9, [x19, #L_NWANT]
    ADR x12, wants
    add x12, x12, w9, uxtw #3
    stp w7, w11, [x12]
    add w9, w9, #1
    str w9, [x19, #L_NWANT]
9:  ldp x29, x30, [sp], #16
    ret

; lod_carpet(): with rays, what lies under the full chunks too, at 4 blocks a cell: water mirrors the land there by its colours. Never drawn,
; and after all that is. With the mutex. x19 = lod
.set CARPET, 2                          ; its level
.set CARPET_WIDE, 6                     ; tiles of 64 blocks each way: 384 blocks
lod_carpet:
    ENTER
    ldr w20, [x19, #L_CAMX]
    ldr w21, [x19, #L_CAMZ]
    asr w20, w20, #CARPET + 4
    asr w21, w21, #CARPET + 4
    mov w22, #-CARPET_WIDE
1:  mov w23, #-CARPET_WIDE
2:  mov w0, #CARPET
    add w1, w20, w23
    add w2, w21, w22
    bl lod_find
    cbz x3, 3f
    ldr w9, [x19, #L_PLAN]
    ldr w10, [x3, #TL_SEEN]
    cmp w9, w10
    b.eq 5f                             ; lod_visit had it already, and wants it if it is not there
    str w9, [x3, #TL_SEEN]
3:  mov x4, x3
    cmp w22, #0                         ; the nearest first
    cneg w9, w22, lt
    cmp w23, #0
    cneg w10, w23, lt
    add w3, w9, w10
    MOV32 w9, 1 << 28
    add w3, w3, w9
    cbz x4, 4f
    ldrb w9, [x4, #TL_ST]
    cbnz w9, 5f
4:  bl lod_want
5:  add w23, w23, #1
    cmp w23, #CARPET_WIDE
    b.le 2b
    add w22, w22, #1
    cmp w22, #CARPET_WIDE
    b.le 1b
    LEAVE

; lod_visit(w0 level, w1 x, w2 z, w3 how far away the tile is that it is a part of) -> w0 1 when all of the tile that is in reach is drawn. With the mutex
lod_visit:
    ENTER
    ADR x19, lod
    mov w20, w0
    mov w21, w1
    mov w22, w2
    fmov s8, w3
    add w9, w20, #4
    mov w23, #16
    lsl w23, w23, w20               ; side
    lsl w24, w21, w9
    lsl w25, w22, w9                ; first block
    ; gap to the camera
    ldr w9, [x19, #L_CAMX]
    ldr w10, [x19, #L_CAMZ]
.macro GAP d, first, cam
    sub \d, \first, \cam
    sub w11, \cam, \first
    sub w11, w11, w23
    cmp \d, w11
    csel \d, \d, w11, gt
    cmp \d, #0
    csel \d, \d, wzr, gt
.endm
    GAP w26, w24, w9
    GAP w12, w25, w10
    ldr w9, [x19, #L_DIST]
    lsl w9, w9, #4
    umull x9, w9, w9
    umull x10, w26, w26
    umaddl x10, w12, w12, x10
    cmp x10, x9
    b.hi Lcovered
    cmp w26, w12
    csel w26, w26, w12, gt
    mov w0, w24
    mov w1, w25
    mov w2, w23
    mov w3, #MARGIN
    bl lod_under
    tbnz w0, #1, Lcovered
    ands w27, w0, #1                ; beside full chunks
    b.eq 11f
    mov w0, w24
    mov w1, w25
    mov w2, w23
    mov w3, #0
    bl lod_under
    bfi w27, w0, #1, #1             ; bit 1: one is in it
11:
    ldr w9, [x19, #L_CAMY]
    subs w9, w9, #FLYING
    csel w9, w9, wzr, gt
    cmp w26, w9
    csel w26, w26, w9, gt           ; distance
    mov w0, w20
    mov w1, w21
    mov w2, w22
    bl lod_find
    mov x28, x3
    cbz x28, 1f
    ldr w9, [x19, #L_PLAN]
    str w9, [x28, #TL_SEEN]
1:  cbz w20, 3f
    tbnz w27, #1, 12f               ; at the edge down to single chunks: so there is always a wall at it, and nothing to cut
    mov w9, #SPLIT
    mul w9, w23, w9
    cmp w26, w9
    b.ge 3f
12: ; the four children, unless one is missing
    ldr w23, [x19, #L_NDRAW]
    mov w24, #1
    mov w25, #0
2:  sub w0, w20, #1
    and w9, w25, #1
    add w1, w9, w21, lsl #1
    lsr w9, w25, #1
    add w2, w9, w22, lsl #1
    mov w3, w26
    bl lod_visit
    and w24, w24, w0
    add w25, w25, #1
    cmp w25, #4
    b.ne 2b
    cbnz w24, Lcovered
    cbz x28, 4f
    ldrb w9, [x28, #TL_ST]
    cmp w9, #TS_READY
    b.ne 4f
    str w23, [x19, #L_NDRAW]        ; itself in their place
3:  cbz x28, 4f
    ldrb w9, [x28, #TL_ST]
    cmp w9, #TS_READY
    b.ne 4f
    ldr w9, [x28, #TL_COUNT]
    cbz w9, Lcovered
    ldr w9, [x19, #L_NDRAW]
    ADR x10, draws
    ADR x11, tiles
    sub x11, x28, x11
    lsr x11, x11, #TL_SHIFT
    orr w11, w11, w27, lsl #NEARBIT
    str w11, [x10, w9, uxtw #2]
    add w9, w9, #1
    str w9, [x19, #L_NDRAW]
Lcovered:
    mov w0, #1
    LEAVE
4:  ; not there yet. The coarsest first, so that the world is there at once. Then what is largest on the screen: a tile gives way when all four
    ; in its place are there, so they are as pressing as each other, by how far away it is itself, in its own sides
    fmov w9, s8
    lsl w9, w9, #7
    lsr w9, w9, w20
    mov w10, #LOD_MAXLEVEL
    sub w10, w10, w20
    add w3, w10, w9, lsl #3
    cmp w20, #LOD_MAXLEVEL
    csinc w3, wzr, w3, eq
    mov w0, w20
    mov w1, w21
    mov w2, w22
    mov x4, x28
    bl lod_want
9:  mov w0, #0
    LEAVE

; lod_plan(): what to draw and what is wanted, for the camera in L_CAM. With the mutex
lod_plan:
    ENTER
    ADR x19, lod
    bl lod_release
    ldr w9, [x19, #L_PLAN]
    add w9, w9, #1
    str w9, [x19, #L_PLAN]
    str wzr, [x19, #L_NDRAW]
    str wzr, [x19, #L_NWANT]
    str wzr, [x19, #L_AGE]
    str wzr, [x19, #L_NEWS]
    str wzr, [x19, #L_STALE]
    ADR x9, mask
    ADR x10, plan_mask
    mov w11, #512/64
0:  ldp q0, q1, [x9], #32
    ldp q2, q3, [x9], #32
    stp q0, q1, [x10], #32
    stp q2, q3, [x10], #32
    subs w11, w11, #1
    b.ne 0b
    ldur x9, [x19, #L_MASKX]
    str x9, [x10]
    ldr w9, [x19, #L_CAMX]
    ldr w10, [x19, #L_CAMZ]
    asr w11, w9, #3
    asr w12, w10, #3
    stp w11, w12, [x19, #L_AT]
    ldr w13, [x19, #L_DIST]
    lsl w13, w13, #4
    sub w20, w9, w13
    add w21, w9, w13
    sub w22, w10, w13
    add w23, w10, w13
.irp r, w20, w21, w22, w23
    asr \r, \r, #(LOD_MAXLEVEL + 4)
.endr
1:  mov w24, w20
2:  mov w0, #LOD_MAXLEVEL
    mov w1, w24
    mov w2, w22
    mov w3, #0
    bl lod_visit
    add w24, w24, #1
    cmp w24, w21
    b.le 2b
    add w22, w22, #1
    cmp w22, w23
    b.le 1b
    ADR x9, _lod_land
    ldr x9, [x9, #LAN_BUF]
    cbz x9, 11f
    bl lod_carpet
11: ; the finest are nearest: front to back, roughly
    add x9, x19, #L_BYLEVEL
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    ldr w10, [x19, #L_NDRAW]
    ADR x11, draws
    ADR x12, tiles
    ADR x13, sorted
    cbz w10, 7f
    mov w14, #0
3:  ldr w15, [x11, w14, uxtw #2]
    ubfiz x16, x15, #TL_SHIFT, #16
    add x16, x12, x16
    ldrb w16, [x16, #TL_LEVEL]
    ldr w17, [x9, x16, lsl #2]
    add w17, w17, #1
    str w17, [x9, x16, lsl #2]
    add w14, w14, #1
    cmp w14, w10
    b.ne 3b
    mov w14, #0                     ; counts to first places
    mov w15, #0
4:  ldr w16, [x9, w14, uxtw #2]
    str w15, [x9, w14, uxtw #2]
    add w15, w15, w16
    add w14, w14, #1
    cmp w14, #8
    b.ne 4b
    mov w14, #0
5:  ldr w15, [x11, w14, uxtw #2]
    ubfiz x16, x15, #TL_SHIFT, #16
    add x16, x12, x16
    ldrb w16, [x16, #TL_LEVEL]
    ldr w17, [x9, x16, lsl #2]
    str w15, [x13, w17, uxtw #2]
    add w17, w17, #1
    str w17, [x9, x16, lsl #2]
    add w14, w14, #1
    cmp w14, w10
    b.ne 5b
7:  ; room for the next ones: first what has long been out of sight
    MOV32 w20, PAGES*7/8
    mov w21, #64
8:  ldr w9, [x19, #L_NPAGES]
    ldr w10, [x19, #L_NTILES]
    ldr w11, [x19, #L_FULL]
    mov w12, #MAX_TILES*7/8
    cmp w9, w20
    ccmp w10, w12, #2, ls
    ccmp w11, #0, #0, ls
    b.eq 9f
    mov w0, w21
    bl lod_evict
    bl lod_release
    str wzr, [x19, #L_FULL]         ; the workers try again
    cmp w21, #1
    mov w21, #1
    b.ne 8b
9:  ldr w9, [x19, #L_NWANT]
    cbz w9, 10f
    add x0, x19, #L_COND
    bl _pthread_cond_broadcast
    LEAVE
10: ; all there
    ldr w9, [x19, #L_BUSY]
    ldr w10, [x19, #L_SAID]
    orr w9, w9, w10
    cbnz w9, 11f
    mov w9, #1
    str w9, [x19, #L_SAID]
    ldr w9, [x19, #L_LOG]
    cbz w9, 11f
    bl lod_say
11: LEAVE

; lod_say(): to stderr, how long the first whole view took and what it holds
lod_say:
    ENTER 64
    ADR x19, lod
    bl _rt_time_ns
    ldr x9, [x19, #L_BEGAN]
    sub x0, x0, x9
    MOV32 x9, 1000000
    udiv x20, x0, x9
    ldr w21, [x19, #L_NDRAW]
    mov x22, #0
    mov w10, #0
    ADR x11, draws
    ADR x12, tiles
    cbz w21, 2f
1:  ldr w13, [x11, w10, uxtw #2]
    ubfiz x13, x13, #TL_SHIFT, #16
    add x13, x12, x13
    ldr w13, [x13, #TL_COUNT]
    add x22, x22, x13
    add w10, w10, #1
    cmp w10, w21
    b.ne 1b
2:  ldr w9, [x19, #L_DIST]
    stp x9, x20, [sp]
    ldr w10, [x19, #L_NTILES]
    stp x21, x10, [sp, #16]
    ldr w9, [x19, #L_NPAGES]
    mov w10, #PAGE_QUADS*LQ_SIZE
    umull x9, w9, w10
    lsr x9, x9, #10
    stp x22, x9, [sp, #32]
    ldr w9, [x19, #L_NWORK]
    str x9, [sp, #48]
    mov w0, #2
    CSTR x1, "LOD distance %lu full after %lu ms  drawn %lu  tiles %lu  quads %lu  store %lu KiB  workers %lu\n"
    bl _dprintf
    LEAVE

; _lod_frame(FP*, const LVL*, i64 seed, w3 where the player is: 2 = in a server's world): the plan for this frame, and its fog. Main thread, after
; _sky_frame. Only the overworld of a world of our own: nobody else's seed is known, and the other dimensions have no
; surface under an open sky. But a wormhole may show the overworld from there: then the plan is for that place, and _lod_draw is not asked for
FN _lod_frame
    ENTER 32
    ADR x19, lod
    mov x20, x0
    mov x21, x1
    mov x22, x2
    mov w23, w3
    ldr w9, [x19, #L_ASKED]
    cbnz w9, 1f
    bl lod_env
1:  ldr w9, [x19, #L_DIST]
    cbz w9, Loff
    cmp w23, #2
    b.eq Loff
    mov w27, #0
    ldr w9, [x21, #LVL_DIM]
    cbz w9, 11f
    ADR x9, _lod_beside_fn
    ldr x9, [x9]
    cbz x9, Loff
    mov x0, sp
    ADR x1, mask
    blr x9
    cbz w0, Loff
    mov w27, #1
11: str w27, [x19, #L_BESIDE]
    ldr w9, [x19, #L_RUN]
    cbz w9, 2f
    ldr x9, [x19, #L_SEED]
    cmp x9, x22
    b.eq 3f
    bl _lod_stop
2:  mov x0, x22
    bl lod_start
    cbz w0, Loff
    mvn w9, wzr
    str w9, [x19, #L_AGE]
3:  GOT x9, _gfx_far_fn
    ADR x10, _lod_draw
    cmp w27, #0
    csel x10, x10, xzr, eq
    str x10, [x9]
    cset w0, eq
    bl lod_turn
    ldp d0, d1, [x20, #FP_CAMX]
    ldr d2, [x20, #FP_CAMZ]
    cbz w27, 31f
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    ldr w9, [x19, #L_FRAMES]            ; nobody draws, but faces of a cube map take tiles: the quarantine counts on it
    add w9, w9, #1
    str w9, [x19, #L_FRAMES]
31:
    fcvtms w24, d0
    fcvtms w25, d1
    fcvtms w26, d2
    stp w24, w25, [x19, #L_CAMX]
    str w26, [x19, #L_CAMZ]
    ; where full chunks are drawn
    asr w1, w24, #4
    asr w2, w26, #4
    sub w9, w1, #32
    sub w10, w2, #32
    stp w9, w10, [x19, #L_MASKX]
    ADR x0, mask
    cbnz w27, 32f
    bl _stream_meshed
32: ADR x0, mask
    ADR x1, plan_mask
    mov x2, #512
    bl _memcmp
    ADR x9, plan_mask
    ldr x9, [x9, #512]
    ldur x10, [x19, #L_MASKX]
    cmp x9, x10
    ccmp w0, #0, #0, eq
    cset w9, ne
    str w9, [x19, #L_STALE]
    ; a new plan when the camera is elsewhere, and from time to time when tiles or full chunks have come or gone
    ldr w9, [x19, #L_AGE]
    cmn w9, #1
    b.eq 5f
    add w9, w9, #1
    str w9, [x19, #L_AGE]
    ldr w10, [x19, #L_WAIT]
    cbnz w10, 5f
    ldp w10, w11, [x19, #L_AT]
    cmp w10, w24, asr #3
    b.ne 5f
    cmp w11, w26, asr #3
    b.ne 5f
    cmp w9, #REST
    b.lo 6f
    ldr w10, [x19, #L_NEWS]
    ldr w11, [x19, #L_STALE]
    orr w10, w10, w11
    cbnz w10, 5f
    cmp w9, #REST*8
    b.lo 6f
5:  LOCK
    bl lod_plan
51: ldr w9, [x19, #L_WAIT]
    cbz w9, 53f
    ldr w9, [x19, #L_NWANT]
    ldr w10, [x19, #L_BUSY]
    orr w9, w9, w10
    cbz w9, 53f
52: ldr w9, [x19, #L_FULL]
    cbnz w9, 53f
    add x0, x19, #L_DONE            ; a picture for a test: all of it, however long it takes
    mov x1, x19
    bl _pthread_cond_wait
    ldr w9, [x19, #L_BUSY]
    cbnz w9, 52b
    bl lod_plan
    b 51b
53: UNLOCK
6:  bl lod_spread
    ADR x9, _lod_land
    eor w10, w27, #1                ; seen from elsewhere: the rays are there, not here
    str w10, [x9, #LAN_ON]
    cbnz w27, 9f
    ldr x0, [x20, #FP_SKY]
    bl lod_fog
9:  LEAVE

; _lod_beside(SK*) -> w0 1: the other place the plan is for has distant terrain, and that sky's fog begins where it ends. For _lod_face
FN _lod_beside
    ADR x9, lod
    ldr w10, [x9, #L_BESIDE]
    ldr w11, [x9, #L_NDRAW]
    cmp w10, #0
    ccmp w11, #0, #4, ne
    b.ne 1f
    mov w0, #0
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x9
    bl lod_fog
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    mov w0, #1
    ret

; _lod_through(): he has come to that other place. This frame already has its distant terrain, and a far plane for it (_lod_far)
FN _lod_through
    ADR x9, lod
    ldr w10, [x9, #L_BESIDE]
    cbz w10, 1f
    str wzr, [x9, #L_BESIDE]
    str w10, [x9, #L_ON]
1:  ret

; lod_fog(x0 SK* or 0): its fog begins where distant terrain ends. x19 = lod. Leaf
lod_fog:
    mov x9, x0
    cbz x9, 9f
    ldr w10, [x19, #L_DIST]
    lsl w10, w10, #4
    scvtf s0, w10                   ; end
    add x10, x9, #SK_DIST
    ldp s1, s2, [x10]               ; the air's start and end
    ldr s3, [x10, #12]              ; end for full chunks
    fcmp s0, s3
    b.ls 9f                         ; nearer than the full chunks
    mov w10, #EYE_AIR
    scvtf s4, w10
    fcmp s2, s4
    b.lt 7f                         ; in water, lava, darkness or a boss's fog
    mov w10, #1024
    scvtf s4, w10
    fdiv s4, s0, s4
    fmov s5, #1.0
    fmaxnm s4, s4, s5
    fmul s1, s1, s4
    fmul s2, s2, s4
.macro FOGK s, e, at
    fsub s6, \e, \s
    fmov s7, #1.0
    fdiv s6, s7, s6
    fnmul s7, \s, s6
    stp s6, s7, [x9, #\at]
.endm
    FOGK s1, s2, SK_FOGK
7:  fmov s4, #10.0
    fdiv s4, s0, s4
    mov w10, #64
    scvtf s5, w10
    fminnm s4, s4, s5
    fsub s4, s0, s4
    FOGK s4, s0, SK_FOGK+8
9:  ret
Loff:
    ADR x9, _lod_land
    str wzr, [x9, #LAN_ON]
    str wzr, [x19, #L_BESIDE]
    GOT x9, _gfx_far_fn
    str xzr, [x9]
    str wzr, [x19, #L_NDRAW]
    mov w0, #0
    bl lod_turn
    LEAVE

; lod_turn(w0 1 = this frame has distant terrain): remembers it, and says so in the log when it changes. x19 = lod
lod_turn:
    ldr w9, [x19, #L_ON]
    str w0, [x19, #L_ON]
    cmp w9, w0
    b.eq 1f
    ldr w9, [x19, #L_LOG]
    cbz w9, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    uxtw x10, w0
    ldr x9, [x19, #L_SEED]
    str x10, [sp, #-16]!
    str x9, [sp, #8]
    mov w0, #2
    CSTR x1, "LOD on %lu seed %ld\n"
    bl _dprintf
    add sp, sp, #16
    ldp x29, x30, [sp], #32
1:  ret

; ---------------------------------------------------------------------------------------------------
; Workers
; ---------------------------------------------------------------------------------------------------

.set WK_CELLS, 0
.set WK_QUADS, WK_CELLS + 256*LC_SIZE
.set WK_HEIGHTS, WK_QUADS + LOD_MAXQUADS*LQ_SIZE
.set WK_SIZE, WK_HEIGHTS + 16
worker:
    ENTER WK_SIZE
    ADR x19, lod
    ldr x0, [x19, #L_ZONE]
    bl _wa_as
    ldr x0, [x19, #L_WG]
    bl _lg_new
    mov x20, x0
    mov w9, #1
    str w9, [x20, #LG_FLOOR]        ; the water shows it
    LOCK
1:  ldr w9, [x19, #L_STOP]
    cbnz w9, 9f
    ldr w9, [x19, #L_FULL]
    cbnz w9, 2f
    ; the least key
    ldr w10, [x19, #L_NWANT]
    ADR x11, wants
    mov w12, #-1
    mov x13, #0
    cbz w10, 2f
3:  ldr w14, [x11]
    cmp w14, w12
    csel x13, x11, x13, lo
    csel w12, w14, w12, lo
    add x11, x11, #8
    subs w10, w10, #1
    b.ne 3b
    cbnz x13, 4f
2:  add x0, x19, #L_COND
    mov x1, x19
    bl _pthread_cond_wait
    b 1b
4:  mov w9, #-1
    ldr w21, [x13, #4]
    str w9, [x13]                   ; taken
    ADR x22, tiles
    add x22, x22, x21, lsl #TL_SHIFT
    mov w9, #TS_WORK
    strb w9, [x22, #TL_ST]
    ldr w9, [x19, #L_BUSY]
    add w9, w9, #1
    str w9, [x19, #L_BUSY]
    ldp w23, w24, [x22, #TL_X]
    ldrb w25, [x22, #TL_LEVEL]
    UNLOCK
    add w9, w25, #4
    lsl w1, w23, w9
    lsl w2, w24, w9
    mov w3, w25
    add x4, sp, #WK_CELLS
    mov x0, x20
    bl _lg_tile
    add w9, w25, #4
    lsl w1, w23, w9
    lsl w2, w24, w9
    mov w3, w25
    add x0, sp, #WK_CELLS
    bl lod_paint
    add x0, sp, #WK_CELLS
    add x1, sp, #WK_QUADS - WK_QUADS % 4096
    add x1, x1, #WK_QUADS % 4096
    mov x26, x1
    add x2, sp, #WK_HEIGHTS - WK_HEIGHTS % 4096
    add x2, x2, #WK_HEIGHTS % 4096
    mov x27, x2
    bl _lg_mesh
    mov w28, w0
    LOCK
    ldr w9, [x19, #L_BUSY]
    sub w9, w9, #1
    str w9, [x19, #L_BUSY]
    mov w0, w28                     ; never 0: a tile has tops
    bl lod_page
    tbz w0, #31, 5f
    mov w9, #1
    str w9, [x19, #L_FULL]
    strb wzr, [x22, #TL_ST]
    b 6f
5:  lsl w9, w0, #6
    stp w9, w28, [x22, #TL_FIRST]
    ldr x10, [x27]
    str x10, [x22, #TL_LOW]
    mov w10, #LQ_SIZE
    ldr x0, [x19, #L_QUADS]
    umaddl x0, w9, w10, x0
    mov x1, x26
    umull x2, w28, w10
    bl _memcpy
    mov w9, #TS_READY
    strb w9, [x22, #TL_ST]
    mov w9, #1
    str w9, [x19, #L_NEWS]
6:  add x0, x19, #L_DONE
    bl _pthread_cond_signal
    b 1b
9:  UNLOCK
    mov x0, #0
    LEAVE

; ---------------------------------------------------------------------------------------------------
; Colours
; ---------------------------------------------------------------------------------------------------

; lod_fixed(): the colours of snow, ice and water. Main thread
lod_fixed:
    ENTER
    ADR x19, lod
    CSTR x0, "minecraft:block/snow"
    bl lod_named
    orr w0, w0, #LCK_DRY << 24
    str w0, [x19, #L_SNOW]
    CSTR x0, "minecraft:block/ice"
    bl lod_named
    str w0, [x19, #L_ICE]
    CSTR x0, "minecraft:block/water_still"
    bl lod_named
    str w0, [x19, #L_WATER]
    bl lod_woods
    LEAVE

; lod_named(cstr) -> w0 colour of a picture, white without it
lod_named:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _model_tile_find
    ldp x29, x30, [sp], #16
    tbz w0, #31, lod_mean
    mov w0, #-1
    ret

; lod_mean(w0 tile) -> w0 the mean of its texels one can see, bytes red, green, blue, alpha. Of the squares, which is close to
; the linear light the mip levels of near terrain are made with (mip.s). w1 how many of 256 texels those are. Any thread
lod_mean:
    ENTER
    mov w19, w0
    ubfx w0, w0, #14, #2
    cmp w0, #3
    b.hs 8f
    bl _model_tile_side
    mul w20, w0, w0
    mov w23, w20
    ubfiz x0, x20, #2, #32
    bl _malloc
    cbz x0, 8f
    mov x21, x0
    mov w0, w19
    mov x1, x21
    bl _model_tile_draw
    mov x9, x21
    mov w10, #0                     ; sums
    mov w11, #0
    mov w12, #0
    mov w13, #0                     ; texels
    mov w16, #0
1:  ldr w14, [x9], #4
    lsr w15, w14, #24
    cbz w15, 2f
    add w16, w16, w15
    and w15, w14, #255
    madd w10, w15, w15, w10
    ubfx w15, w14, #8, #8
    madd w11, w15, w15, w11
    ubfx w15, w14, #16, #8
    madd w12, w15, w15, w12
    add w13, w13, #1
2:  subs w20, w20, #1
    b.ne 1b
    mov w22, #-1
    cbz w13, 3f
    ucvtf s1, w13
.irp r, w10, w11, w12
    ucvtf s0, \r
    fdiv s0, s0, s1
    fsqrt s0, s0
    fcvtnu \r, s0
.endr
    udiv w16, w16, w13
    lsl w9, w13, #8
    udiv w23, w9, w23
    orr w22, w10, w11, lsl #8
    orr w22, w22, w12, lsl #16
    orr w22, w22, w16, lsl #24
3:  mov x0, x21
    bl _free
    mov w0, w22
    mov w1, w23
    LEAVE
8:  mov w0, #-1
    mov w1, #256
    LEAVE

; lod_shade(w0 state): fills its SC. Two workers may do it at once: they write the same
lod_shade:
    ENTER MQ_SIZE
    mov w19, w0
    mov w1, #0
    mov w2, #0
    mov w3, #0
    mov x4, sp
    bl _model_quads
    mov w20, w0                     ; runs
    mov x21, #0                     ; first quad up, first to the north and what is over it
    mov x22, #0
    mov x24, #0
    add x9, sp, #MQ_RUN0
1:  cbz w20, 4f
    ldp x10, x11, [x9], #16
2:  cbz x11, 3f
    ldrb w12, [x10, #BQ_FACE]
    cmp w12, #1
    ccmp x21, #0, #0, eq
    csel x21, x10, x21, eq
    cmp w12, #2
    ccmp x22, #0, #4, eq
    ccmp x24, #0, #0, ne
    csel x24, x10, x24, eq
    cmp w12, #2
    ccmp x22, #0, #0, eq
    csel x22, x10, x22, eq
    add x10, x10, #BQ_SIZE
    sub x11, x11, #1
    b 2b
3:  sub w20, w20, #1
    b 1b
4:  mov x0, x22
    bl 5f
    mov w23, w0
    mov w25, #0
    cbz x24, 41f
    mov x0, x24
    bl 5f
    mov w24, w0
    mov w25, w1
41: mov x0, x21
    bl 5f
    ADR x9, shades
    add x9, x9, w19, uxtw #SC_SHIFT
    stp w24, w25, [x9, #SC_OVER]
    str w23, [x9, #SC_SIDE]
    stlr w0, [x9]                   ; last: now it is there
    LEAVE
5:  ; x0 quad or 0 -> w0 its colour, 0x80 | tint in the top byte
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov w10, #0x80
    str w10, [sp, #16]
    cbnz x0, 6f
    mov w0, w19
    bl _model_particle
    b 7f
6:  ldrb w9, [x0, #BQ_TINT]
    cmp w9, #TINT_DRYFOLIAGE + 1
    csel w9, w9, wzr, lo
    orr w9, w9, #0x80
    str w9, [sp, #16]
    ldrh w0, [x0, #BQ_TILE]
7:  bl lod_mean
    ldr w9, [sp, #16]
    bfi w0, w9, #24, #8
    ldp x29, x30, [sp], #32
    ret

; lod_tinted(w0 colour with its tint, w1 biome of the pack) -> w0 colour, 255 on top. x23 = _bc_colours. Leaf
lod_tinted:
    ubfx w9, w0, #24, #7
    mov w10, #-1
    cbz w9, 1f
    cmp w9, #TINT_DRYFOLIAGE
    mov w11, #3
    sub w12, w9, #1
    csel w11, w11, w12, eq          ; grass, foliage, water, dry foliage
    cmp w11, #3
    b.hi 1f                         ; birch and spruce are not on the ground
    add x11, x23, x11, lsl #10
    add w12, w1, #10                ; BC_PACK of biomecol.s
    ldr w10, [x11, w12, uxtw #2]
1:
lod_times:                              ; (w0, w10 two colours) -> w0 their product. Leaf
    fmov s0, w0
    fmov s1, w10
    umull v0.8h, v0.8b, v1.8b
    movi v2.8b, #255
    uaddw v0.8h, v0.8h, v2.8b       ; about / 255
    shrn v0.8b, v0.8h, #8
    fmov w0, s0
    orr w0, w0, #0xff000000
    ret

; lod_mix(w0, w1 colours, w2 share of the first, of 256) -> w0, 255 on top. Uses w9. Leaf
lod_mix:
    mov w9, #256
    sub w9, w9, w2
    fmov s0, w0
    fmov s1, w1
    ushll v0.8h, v0.8b, #0
    ushll v1.8h, v1.8b, #0
    dup v2.8h, w2
    dup v3.8h, w9
    mul v0.8h, v0.8h, v2.8h
    mla v0.8h, v1.8h, v3.8h
    shrn v0.8b, v0.8h, #8
    fmov w0, s0
    orr w0, w0, #LCK_DRY << 24
    ret

; lod_paint(LC*, w1 x, w2 z first block, w3 level): the colours of a tile's cells, and trees on them
.set PT_X, 0
.set PT_Z, 4
.set PT_LEVEL, 8
.set PT_GROUND, 16              ; i16[256] without trees
lod_paint:
    ENTER PT_GROUND + 512
    stp w1, w2, [sp, #PT_X]
    str w3, [sp, #PT_LEVEL]
    mov x19, x0
    add x9, sp, #PT_GROUND
    mov x10, x0
    mov w11, #256
0:  ldrh w12, [x10], #LC_SIZE
    strh w12, [x9], #2
    subs w11, w11, #1
    b.ne 0b
    ADR x20, lod
    bl _bc_colours
    mov x23, x0
    ADR x21, shades
    mov w22, #256
1:  ldrb w24, [x19, #LC_BIOME]
    ldrb w25, [x19, #LC_FLAGS]
    ldrsh w9, [x19, #LC_WATER]
    mov w10, #LC_DRY
    cmp w9, w10
    b.eq 3f
    ; the floor, with the light the water leaves it: one step a block. Where none is left its colour does not matter, and
    ; the same everywhere makes few quads
    ldrsh w10, [x19, #LC_TOP]
    sub w9, w9, w10
    mov w10, #16
    subs w28, w10, w9
    csel w28, w28, wzr, gt
    orr w28, w28, #LCK_WET
    MOV32 w0, 0x807f83              ; gravel
    cmp w28, #LCK_WET
    b.eq 21f
    ldrh w26, [x19, #LC_STATE]
    add x27, x21, x26, lsl #SC_SHIFT
    ldar w9, [x27]
    cbnz w9, 20f
    mov w0, w26
    bl lod_shade
20: ldr w0, [x27, #SC_TOP]
    mov w1, w24
    bl lod_tinted
21: ubfx w9, w0, #19, #5
    ubfx w10, w0, #10, #6
    bfi w9, w10, #5, #6
    ubfx w10, w0, #3, #5
    bfi w9, w10, #11, #5
    strh w9, [x19, #LC_STATE]
    bfi w0, w28, #24, #8
    str w0, [x19, #LC_CSIDE]        ; seen through full chunks' water at the edge
    ldr w0, [x20, #L_WATER]
    mov w9, #0x80 | TINT_WATER
    bfi w0, w9, #24, #8
    mov w1, w24
    bl lod_tinted
    tbnz w25, #1, 2f                ; LCF_ICE
    bfi w0, w28, #24, #8
    str w0, [x19, #LC_CTOP]
    b 6f
2:  ; ice lets the water through. No floor: the light would be that of the day anyway
    strh wzr, [x19, #LC_STATE]
    ldr w9, [x20, #L_ICE]
    ldrb w10, [x20, #L_WATER + 3]
    fmov s0, w0
    dup v1.8b, w10
    umull v0.8h, v0.8b, v1.8b
    uqrshrn v0.8b, v0.8h, #8        ; the water over the dark
    fmov s2, w9
    lsr w9, w9, #24
    dup v1.8b, w9
    mvn v3.8b, v1.8b
    umull v0.8h, v0.8b, v3.8b
    umlal v0.8h, v2.8b, v1.8b
    uqrshrn v0.8b, v0.8h, #8
    fmov w0, s0
    orr w0, w0, #LCK_DRY << 24
    str w0, [x19, #LC_CTOP]
    b 6f
3:  ldrh w26, [x19, #LC_STATE]
    add x27, x21, x26, lsl #SC_SHIFT
    ldar w9, [x27]
    cbnz w9, 4f
    mov w0, w26
    bl lod_shade
4:  ldr w0, [x27, #SC_SIDE]
    mov w1, w24
    bl lod_tinted
    ldr w28, [x27, #SC_SHARE]
    tbnz w25, #0, 42f               ; LCF_SNOW
    cbz w28, 44f
    mov w26, w0
    ldr w0, [x27, #SC_OVER]
    bl lod_tinted
    b 43f
42: mov w26, w0                     ; a layer of snow is an eighth high, and snowy grass has a white rim
    mov w9, #32
    cmp w28, #0
    mov w28, #80
    csel w28, w28, w9, ne
    ldr w0, [x20, #L_SNOW]
43: mov w1, w26
    mov w2, w28
    bl lod_mix
44: str w0, [x19, #LC_CSIDE]
    ldr w0, [x20, #L_SNOW]
    tbnz w25, #0, 5f                ; LCF_SNOW
    ldr w0, [x27, #SC_TOP]
    mov w1, w24
    bl lod_tinted
    ldr w9, [x27, #SC_SHARE]
    cbz w9, 5f
    fmov s0, w0                     ; grass has plants on it: measured against real ground, 0.94 of the colour
    mov w9, #241
    dup v1.8b, w9
    umull v0.8h, v0.8b, v1.8b
    uqrshrn v0.8b, v0.8h, #8
    fmov w0, s0
    orr w0, w0, #LCK_DRY << 24
5:  str w0, [x19, #LC_CTOP]
    ADR x2, woods
    add x2, x2, x24, lsl #WD_SHIFT
    ldrh w9, [x2, #WD_UPTO + 6]
    cbz w9, 55f
    ldrh w9, [x19, #LC_STATE]
    ldr q1, [x20, #L_SOIL]
    dup v0.8h, w9
    cmeq v0.8h, v0.8h, v1.8h
    umaxv h0, v0.8h
    fmov w9, s0
    cbz w9, 55f
    ; few trees stand on steep ground, and here they would hang down it: none from 3 blocks in 2 on.
    ; For single trees over 4 blocks from the corner of each 8 x 8, columns that all their levels have: so the levels agree
    mov w12, #256
    sub w12, w12, w22
    add x13, sp, #PT_GROUND
    ldr w9, [sp, #PT_LEVEL]
    cmp w9, #TREE_LEVEL
    b.hi 52f
    mov w10, #8
    lsr w10, w10, w9                ; cells in 8 blocks
    sub w11, w10, #1
    orr w11, w11, w11, lsl #4
    bic w14, w12, w11
    lsr w10, w10, #1
    add w15, w14, w10
    add w16, w14, w10, lsl #4
    ldrsh w14, [x13, w14, uxtw #1]
    ldrsh w15, [x13, w15, uxtw #1]
    ldrsh w16, [x13, w16, uxtw #1]
    subs w15, w15, w14
    cneg w15, w15, mi
    subs w16, w16, w14
    cneg w16, w16, mi
    cmp w15, #6
    ccmp w16, #6, #0, lt
    b.ge 55f
    b 51f
52:
.irp step, 0, 4                      ; along x, along z: both neighbours in the tile, at its border the cell itself for one
    tst w12, #15 << \step
    cset w14, ne
    sub w14, w12, w14, lsl #\step
    mvn w15, w12
    tst w15, #15 << \step
    cset w15, ne
    add w15, w12, w15, lsl #\step
    ldrsh w10, [x13, w14, uxtw #1]
    ldrsh w11, [x13, w15, uxtw #1]
    subs w10, w10, w11
    cneg w10, w10, mi
    sub w14, w15, w14
    lsr w14, w14, #\step
    lsl w14, w14, w9                ; blocks between them
    add w14, w14, w14, lsl #1
    cmp w14, w10, lsl #1
    b.le 55f
.endr
    b 53f
51: ldp w10, w11, [sp, #PT_X]       ; the column the sampler took
    and w0, w12, #15
    lsr w1, w12, #4
    lsl w0, w0, w9
    lsl w1, w1, w9
    add w0, w0, w10
    add w1, w1, w11
    ldr x3, [x20, #L_SEED]
    bl lod_tree
    cbz w0, 55f
    ldrh w9, [x19, #LC_TOP]
    add w9, w9, w0
    strh w9, [x19, #LC_TOP]
    add x9, x2, w1, uxtw #2
    ldr w0, [x9, #WD_COLOR]
    str w0, [x19, #LC_CSIDE]
    tbnz w25, #0, 55f               ; LCF_SNOW: it lies on the leaves too
    str w0, [x19, #LC_CTOP]
    b 55f
53: ldrb w10, [x2, #WD_LIFT]
    ldrh w9, [x19, #LC_TOP]
    add w9, w9, w10
    strh w9, [x19, #LC_TOP]
    ldr w26, [x2, #WD_MEAN]
    ldrb w28, [x2, #WD_SHARE]
    mov w0, w26
    ldr w1, [x19, #LC_CSIDE]
    mov w2, w28
    bl lod_mix
    str w0, [x19, #LC_CSIDE]
    lsr w9, w28, #1                 ; under snow half of the leaves is seen from the side
    tst w25, #LCF_SNOW
    csel w2, w28, w9, eq
    mov w0, w26
    ldr w1, [x19, #LC_CTOP]
    bl lod_mix
    str w0, [x19, #LC_CTOP]
55: strh wzr, [x19, #LC_STATE]
6:  add x19, x19, #LC_SIZE
    subs w22, w22, #1
    b.ne 1b
    LEAVE

; ---------------------------------------------------------------------------------------------------
; Trees: not those of the world, but as many and as high. A place of 4 x 4 blocks has one or none, by a hash of its position and
; the seed, so all levels that show single trees show the same ones, and nothing changes when a tile is made again. Each column
; uses its own ground and biome, so a tile needs nothing from its neighbours. Wide cells get the biome's mean instead.
; ---------------------------------------------------------------------------------------------------

; leaves: picture, constant tint, TINT_* of the biome
.section __DATA,__const
.p2align 3
.set LFN, 0
.macro LEAF id, name, rgb, tint
    .set LF_\id, LFN
    .set LFN, LFN + 1
    .section __TEXT,__cstring,cstring_literals
Lleaf_\id: .asciz "minecraft:block/\name"
    .section __DATA,__const
    .quad Lleaf_\id
    .long \rgb, \tint
.endm
leaves:
    LEAF OAK, oak_leaves, 0xffffff, TINT_FOLIAGE
    LEAF BIRCH, birch_leaves, 0x55a780, 0       ; bytes red, green, blue
    LEAF SPRUCE, spruce_leaves, 0x619961, 0
    LEAF DARKOAK, dark_oak_leaves, 0xffffff, TINT_FOLIAGE
    LEAF JUNGLE, jungle_leaves, 0xffffff, TINT_FOLIAGE
    LEAF MANGROVE, mangrove_leaves, 0xffffff, TINT_FOLIAGE
    LEAF ACACIA, acacia_leaves, 0xffffff, TINT_FOLIAGE
    LEAF CHERRY, cherry_leaves, 0xffffff, 0
    LEAF ORANGE, orange_poplar_leaves, 0xffffff, 0
    LEAF RED, red_poplar_leaves, 0xffffff, 0
    LEAF YELLOW, yellow_poplar_leaves, 0xffffff, 0
    LEAF PALEOAK, pale_oak_leaves, 0xffffff, 0
    LEAF REDCAP, red_mushroom_block, 0xffffff, 0
    LEAF BROWNCAP, brown_mushroom_block, 0xffffff, 0
.set LEAF_DIM, 0xf2f4ff         ; a crown is full of holes and shade, and logs show: measured against real forests
.set MEAN_DIM, 0xc1cabb         ; the mean has no sides of crowns in the shade: measured, single trees against it in the same place

; TK: u8 leaf, blocks above the ground, up to so many more, then how much lower the crown is 0 to 4 blocks from the trunk,
; NO = it ends before. From the sizes in the game's tree features
.set NO, 255
.set TKN, 0
.macro TREE id, leaf, high, more, r0, r1, r2, r3, r4
    .set TK_\id, TKN
    .set TKN, TKN + 1
    .byte LF_\leaf, \high, \more, \r0, \r1, \r2, \r3, \r4
.endm
.section __TEXT,__const
.p2align 3
kinds:
    TREE OAK, OAK, 5, 2, 0, 0, 2, NO, NO
    TREE FANCY, OAK, 6, 7, 0, 0, 1, 2, NO
    TREE BIRCH, BIRCH, 6, 2, 0, 0, 2, NO, NO
    TREE TALLBIRCH, BIRCH, 6, 8, 0, 0, 2, NO, NO
    TREE SPRUCE, SPRUCE, 7, 4, 0, 2, 4, NO, NO
    TREE PINE, SPRUCE, 8, 4, 0, 2, 3, NO, NO
    TREE DARKOAK, DARKOAK, 7, 3, 0, 0, 0, 1, NO
    TREE JUNGLE, JUNGLE, 5, 8, 0, 0, 2, NO, NO
    TREE MEGAJUNGLE, JUNGLE, 13, 16, 0, 0, 1, 1, 2
    TREE BUSH, OAK, 2, 1, 0, 0, 1, NO, NO
    TREE MANGROVE, MANGROVE, 7, 5, 0, 0, 1, 2, NO
    TREE ACACIA, ACACIA, 6, 3, 0, 0, 0, 1, NO
    TREE CHERRY, CHERRY, 9, 2, 0, 0, 0, 1, 2
    TREE ORANGE, ORANGE, 10, 5, 0, 1, 2, 4, NO
    TREE RED, RED, 10, 5, 0, 1, 2, 4, NO
    TREE YELLOW, YELLOW, 10, 5, 0, 1, 2, 4, NO
    TREE MEGASPRUCE, SPRUCE, 17, 13, 0, 1, 3, 5, NO
    TREE PALEOAK, PALEOAK, 7, 3, 0, 0, 0, 1, NO
    TREE REDCAP, REDCAP, 6, 3, 0, 0, 1, NO, NO
    TREE BROWNCAP, BROWNCAP, 5, 2, 0, 0, 0, 0, NO
    TREE SWAMPOAK, OAK, 6, 3, 0, 0, 1, 2, NO
rings: .byte 0, 1, 1, 9, 2, 2, 9, 9, 3, 3, 3, 9, 9, 4, 9, 9, 4, 4       ; by the square of the distance

; Biomes: up to four kinds of trees, each with how many of 4096 places have one. From the tries a chunk in the biome's features,
; less those that fail because a crown is there already: 256/A * (1 - exp(-tries*A/256)) for crowns of A blocks
.section __DATA,__const
.p2align 3
.macro WOOD name, k0, n0, k1=OAK, n1=0, k2=OAK, n2=0, k3=OAK, n3=0
    .section __TEXT,__cstring,cstring_literals
Lwood_\name: .asciz "minecraft:\name"
    .section __DATA,__const
    .quad Lwood_\name
    .byte TK_\k0, TK_\k1, TK_\k2, TK_\k3, 0, 0, 0, 0
    .short \n0, \n1, \n2, \n3
.endm
biomes:
    WOOD bamboo_jungle, MEGAJUNGLE, 1068, BUSH, 659, FANCY, 94
    WOOD birch_forest, BIRCH, 1744
    WOOD cherry_grove, CHERRY, 1028
    WOOD dappled_forest, ORANGE, 392, RED, 327, YELLOW, 147, SPRUCE, 44
    WOOD dark_forest, DARKOAK, 1103, OAK, 391, BIRCH, 110, REDCAP, 87
    WOOD flower_forest, OAK, 871, BIRCH, 242, FANCY, 97
    WOOD forest, OAK, 1225, BIRCH, 345, FANCY, 138
    WOOD frozen_river, OAK, 23, FANCY, 3
    WOOD grove, SPRUCE, 1256, PINE, 628
    WOOD ice_spikes, SPRUCE, 25
    WOOD jungle, BUSH, 1326, JUNGLE, 1023, MEGAJUNGLE, 518, FANCY, 345
    WOOD mangrove_swamp, MANGROVE, 1723
    WOOD meadow, FANCY, 1, TALLBIRCH, 1
    WOOD mushroom_fields, REDCAP, 121, BROWNCAP, 121
    WOOD old_growth_birch_forest, TALLBIRCH, 877, BIRCH, 866
    WOOD old_growth_pine_taiga, SPRUCE, 750, MEGASPRUCE, 549, PINE, 380
    WOOD old_growth_spruce_taiga, SPRUCE, 739, MEGASPRUCE, 561, PINE, 374
    WOOD pale_garden, PALEOAK, 1596
    WOOD plains, OAK, 8, FANCY, 4
    WOOD river, OAK, 23, FANCY, 3
    WOOD savanna, ACACIA, 210, OAK, 52
    WOOD savanna_plateau, ACACIA, 210, OAK, 52
    WOOD snowy_plains, SPRUCE, 25
    WOOD snowy_taiga, SPRUCE, 1244, PINE, 630
    WOOD sparse_jungle, JUNGLE, 227, BUSH, 145, FANCY, 51
    WOOD sunflower_plains, OAK, 8, FANCY, 4
    WOOD swamp, SWAMPOAK, 464
    WOOD taiga, SPRUCE, 1244, PINE, 630
    WOOD windswept_forest, SPRUCE, 462, OAK, 206, FANCY, 23
    WOOD windswept_gravelly_hills, SPRUCE, 17, OAK, 8, FANCY, 1
    WOOD windswept_hills, SPRUCE, 17, OAK, 8, FANCY, 1
    WOOD windswept_savanna, ACACIA, 376, OAK, 93
    WOOD wooded_badlands, OAK, 1056
    .quad 0
.section __DATA,__const
soils: .quad Lsoil0, Lsoil1, Lsoil2, Lsoil3, Lsoil4, Lsoil5, Lsoil6, Lsoil7
.section __TEXT,__cstring,cstring_literals
Lsoil0: .asciz "minecraft:grass_block"
Lsoil1: .asciz "minecraft:grass_block[snowy=true]"
Lsoil2: .asciz "minecraft:dirt"
Lsoil3: .asciz "minecraft:coarse_dirt"
Lsoil4: .asciz "minecraft:podzol"
Lsoil5: .asciz "minecraft:mycelium"
Lsoil6: .asciz "minecraft:mud"
Lsoil7: .asciz "minecraft:snow_block"
.text

; lod_woods(): the tables of soils and of each biome's trees. Main thread, before the workers. x19 = lod
.set WS_LEAF, 0                 ; u32[LFN]
.set WS_SIZE, (LFN*4 + 15) & ~15
.set WOOD_SPAN, 64              ; the means come from so many columns squared
lod_woods:
    ENTER WS_SIZE
    ADR x19, lod
    ADR x20, soils
    add x21, x19, #L_SOIL
    mov w22, #8
1:  ldr x0, [x20], #8
    bl _st_find
    strh w0, [x21], #2              ; -1 is no block
    subs w22, w22, #1
    b.ne 1b
    ADR x20, leaves
    mov w22, #0
2:  ldr x0, [x20], #16
    bl lod_named
    ldur w10, [x20, #-8]
    bl lod_times
    MOV32 w10, LEAF_DIM
    bl lod_times
    ldur w9, [x20, #-4]
    orr w9, w9, #0x80
    bfi w0, w9, #24, #8
    str w0, [sp, w22, uxtw #2]
    add w22, w22, #1
    cmp w22, #LFN
    b.ne 2b
    bl _bc_colours
    mov x23, x0
    ADR x20, biomes
3:  ldr x0, [x20], #24
    cbz x0, 9f
    bl _biome_find
    cmp w0, #256 - 10               ; what BC_PACK leaves
    b.hs 3b
    mov w24, w0
    ADR x21, woods
    add x21, x21, x0, lsl #WD_SHIFT
    mov w22, #0
    mov w25, #0
4:  sub x9, x20, #16
    ldrb w10, [x9, w22, uxtw]
    strb w10, [x21, w22, uxtw]      ; WD_KIND
    add x9, x9, #8
    ldrh w11, [x9, w22, uxtw #1]
    add w25, w25, w11               ; 4096 in all: every place has one
    add x9, x21, #WD_UPTO
    strh w25, [x9, w22, uxtw #1]
    ADR x9, kinds
    add x9, x9, x10, lsl #3
    ldrb w9, [x9]
    ldr w0, [sp, w9, uxtw #2]
    mov w1, w24
    bl lod_tinted
    add x9, x21, #WD_COLOR
    str w0, [x9, w22, uxtw #2]
    add w22, w22, #1
    cmp w22, #4
    b.ne 4b
    ; the mean of many columns
    movi v4.2d, #0                  ; colours
    mov w25, #0                     ; columns with leaves
    mov w26, #0                     ; blocks they are higher
    mov w22, #0
5:  and w0, w22, #WOOD_SPAN - 1
    lsr w1, w22, #6
    mov x2, x21
    ldr x3, [x19, #L_SEED]
    bl lod_tree
    cbz w0, 6f
    add w25, w25, #1
    add w26, w26, w0
    add x9, x21, w1, uxtw #2
    ldr s0, [x9, #WD_COLOR]
    ushll v0.8h, v0.8b, #0
    uaddw v4.4s, v4.4s, v0.4h
6:  add w22, w22, #1
    cmp w22, #WOOD_SPAN*WOOD_SPAN
    b.ne 5b
    cbz w25, 7f
    dup v1.4s, w25
    ucvtf v1.4s, v1.4s
    ucvtf v4.4s, v4.4s
    fdiv v4.4s, v4.4s, v1.4s
    fcvtnu v4.4s, v4.4s
    xtn v4.4h, v4.4s
    xtn v4.8b, v4.8h
    fmov w0, s4
    MOV32 w10, MEAN_DIM
    bl lod_times
    str w0, [x21, #WD_MEAN]
7:  lsr w9, w25, #4                 ; of 256
    mov w10, #512                   ; one looks at crowns from the side: they hide the ground behind them, 1 - (1 - share)^2
    sub w10, w10, w9
    mul w9, w9, w10
    lsr w9, w9, #8
    mov w10, #255
    cmp w9, w10
    csel w9, w9, w10, lo
    strb w9, [x21, #WD_SHARE]
    mul w9, w9, w26                 ; as high as the crowns by the same share
    lsl w10, w25, #8
    add w9, w9, w10, lsr #1
    udiv w9, w9, w10                ; 0 columns: 0
    strb w9, [x21, #WD_LIFT]
    b 3b
9:  LEAVE

; lod_tree(w0 x, w1 z, x2 WD*, x3 seed) -> w0 blocks its leaves are above the ground in this column, 0 without, w1 which of the
; four kinds. x2 and x3 stay. A crown reaches 4 blocks, so 3 x 3 places are enough
lod_tree:
    stp x19, x20, [sp, #-16]!
    asr w4, w0, #2
    asr w5, w1, #2
    sub w4, w4, #1
    sub w5, w5, #1
    mov w6, #0
    mov w7, #0
    MOV64 x8, 0x9e3779b97f4a7c15
    MOV64 x9, 0xd1b54a32d192ed03
    MOV64 x10, 0xbf58476d1ce4e5b9
    MOV64 x11, 0x94d049bb133111eb
    ADR x12, kinds
    mov w13, #2
1:  mov w14, #2
2:  add w16, w4, w14
    add w17, w5, w13
    sxtw x16, w16
    sxtw x17, w17
    mul x16, x16, x8
    mul x17, x17, x9
    eor x15, x16, x17
    eor x15, x15, x3
    eor x15, x15, x15, lsr #30
    mul x15, x15, x10
    eor x15, x15, x15, lsr #27
    mul x15, x15, x11
    eor x15, x15, x15, lsr #31
    ubfx x20, x15, #32, #12
    ldrh w17, [x2, #WD_UPTO + 6]
    cmp w20, w17
    b.hs 5f
    add w16, w4, w14                ; the trunk
    lsl w16, w16, #2
    bfxil w16, w15, #8, #2
    sub w16, w16, w0
    mul w16, w16, w16
    add w17, w5, w13
    lsl w17, w17, #2
    bfxil w17, w15, #10, #2
    sub w17, w17, w1
    madd w16, w17, w17, w16
    cmp w16, #17
    b.hi 5f
    add x17, x12, #TKN*8            ; rings
    ldrb w16, [x17, w16, uxtw]
    cmp w16, #4
    b.hi 5f
    mov x17, #0
3:  add x19, x2, x17, lsl #1
    ldrh w19, [x19, #WD_UPTO]
    cmp w20, w19
    b.lo 4f
    add x17, x17, #1
    b 3b
4:  ldrb w19, [x2, x17]
    add x19, x12, x19, lsl #3
    add x20, x19, x16
    ldrb w20, [x20, #3]
    cmp w20, #NO
    b.eq 5f
    ldrb w16, [x19, #2]
    ldrb w19, [x19, #1]
    ubfx w15, w15, #16, #8
    madd w16, w16, w15, w15
    add w16, w19, w16, lsr #8
    sub w16, w16, w20
    cmp w16, w6
    csel w6, w16, w6, gt
    csel w7, w17, w7, gt
5:  subs w14, w14, #1
    b.pl 2b
    subs w13, w13, #1
    b.pl 1b
    mov w0, w6
    mov w1, w7
    ldp x19, x20, [sp], #16
    ret

; ---------------------------------------------------------------------------------------------------
; Drawing
; ---------------------------------------------------------------------------------------------------

; _lod_draw(encoder, const FP*): distant terrain, behind the full chunks that are in the depth buffer already. From gfx.s, in the
; world pass, with depth writes and culling of the backs on. Binds buffers 10 to 13 and nothing else.
.set DW_FC, 0
.set DW_LOW, FC_BYTES                   ; f32[3]
.set DW_HIGH, DW_LOW + 16
.set DW_PLANES, DW_HIGH + 16            ; f32[24]
.set DW_OWN, DW_PLANES + 96              ; u32 1: _lod_draw, 0: _lod_face
.set DW_TILE, DW_OWN + 16               ; Tile, for _lod_face
.set DW_SIZE, DW_TILE + 16
; _lod_face(encoder, const FP*, w2 1: a picture of the level he is in, 0: of the one a wormhole shows) -> w0 tiles drawn: the same for a picture
; beside the frame's own, of which FP_VIEWPROJ, FP_CAMX..Z, FP_FOG and FP_SKY tell. It goes without the frame's list of places and its counters,
; and comes before its _lod_draw. There is one plan, of the overworld: in a picture of the other level it draws nothing
FN _lod_face
    ENTER DW_SIZE
    ADR x19, lod
    mov w25, #0
    ldr w22, [x19, #L_NDRAW]
    cbz w22, 9f
    ldr w9, [x19, #L_BESIDE]
    cmp w9, w2
    b.eq 9f
    mov w23, #0
    str wzr, [sp, #DW_OWN]
    b lod_any
9:  mov w0, w25
    LEAVE
FN _lod_draw
    ENTER DW_SIZE
    mov w9, #1
    str w9, [sp, #DW_OWN]
    ADR x19, lod
    ldr w22, [x19, #L_NDRAW]
    stp wzr, wzr, [x19, #L_NVIS]
    ldr w23, [x19, #L_FRAMES]       ; also with nothing to draw: the quarantine counts on it
    add w9, w23, #1
    str w9, [x19, #L_FRAMES]
    mov w25, #0
    cbz w22, 9f
lod_any:
    mov w25, #0
    mov x20, x0
    mov x21, x1
    ldr x9, [x21, #FP_SKY]
    cbz x9, 9f                      ; the title: no world is drawn
    ; the constants
    ldp q0, q1, [x21, #FP_VIEWPROJ]
    ldp q2, q3, [x21, #FP_VIEWPROJ + 32]
    ldr q4, [x21, #FP_FOG]
    stp q0, q1, [sp, #FC_VIEWPROJ]
    stp q2, q3, [sp, #FC_VIEWPROJ + 32]
    str q4, [sp, #FC_FOG]
    ldr x9, [x21, #FP_SKY]
    ldr q5, [x9, #SK_FOGK]
    ldr s7, [x9, #SK_FACES + 4]
    add x10, x9, #SK_LIGHTMAP
    add x11, sp, #FC_SKY
    mov w12, #16
0:  ldr w13, [x10], #16*4
    str w13, [x11], #4
    subs w12, w12, #1
    b.ne 0b
    str q5, [sp, #FC_FOGK]
    ldrb w9, [x19, #L_WATER + 3]
    ucvtf s0, w9
    mov w9, #255
    ucvtf s1, w9
    fdiv s0, s0, s1
    ldr x9, [x19, #L_WG]
    ldr w9, [x9, #WG_SEA]
    scvtf s1, w9
    MOV32 w9, 0x3e4ccccd            ; 0.2: as low as near waves get, or the wall at their edge would look over them
    fmov s2, w9
    stp s0, s1, [sp, #FC_WATER]
    stp s2, s7, [sp, #FC_WATER + 8]
    ldp w9, w10, [x19, #L_MASKX]
    lsl w9, w9, #4
    lsl w10, w10, #4
    scvtf d0, w9
    scvtf d1, w10
    ldr d2, [x21, #FP_CAMX]
    ldr d3, [x21, #FP_CAMZ]
    fsub d0, d2, d0
    fsub d1, d3, d1
    fcvt s0, d0
    fcvt s1, d1
    stp s0, s1, [sp, #FC_CORNER]
    ldr d0, [x21, #FP_CAMY]         ; for the light of rays: how high the eye is, 1 = heights of the near land hold there
    fcvt s0, d0
    ldr w9, [sp, #DW_OWN]
    scvtf s1, w9
    stp s0, s1, [sp, #FC_CORNER + 8]
    fcvtms w9, d2
    fcvtms w10, d3
    and w9, w9, #~127
    and w10, w10, #~127
    stp w9, w10, [sp, #FC_BASE]
    scvtf d0, w9
    scvtf d1, w10
    fsub d0, d2, d0
    fsub d1, d3, d1
    fcvt s0, d0
    fcvt s1, d1
    stp s0, s1, [sp, #FC_PART]
    add x0, sp, #DW_PLANES
    add x1, x21, #FP_VIEWPROJ
    bl _frustum_extract
    ; what stays bound
    mov x0, x20
    ldr x2, [x19, #L_BUF]
    mov x3, #0
    mov x4, #10
    MSG "setVertexBuffer:offset:atIndex:"
    and w9, w23, #SLOTS - 1
    mov w10, #MAXVIS*16 >> 12
    lsl w10, w10, #12
    umull x23, w9, w10
    mov x0, x20
    ldr x2, [x19, #L_TBUF]
    mov x3, x23
    mov x4, #11
    MSG "setVertexBuffer:offset:atIndex:"
    ldr x9, [x19, #L_TILEAT]
    add x23, x9, x23                ; Tile[] of this frame
    mov x0, x20
    mov x2, sp
    mov x3, #FC_BYTES
    mov x4, #12
    MSG "setVertexBytes:length:atIndex:"
    mov x0, x20
    mov x2, sp
    mov x3, #FC_BYTES
    mov x4, #12
    MSG "setFragmentBytes:length:atIndex:"
    mov x0, x20
    ADR x2, mask
    mov x3, #512
    mov x4, #13
    MSG "setFragmentBytes:length:atIndex:"
    mov w28, #-1                    ; pipeline that is set
    mov w24, #0                     ; place in the list
    mov w25, #0                     ; tiles drawn
    ldp d8, d9, [x21, #FP_CAMX]
    ldr d10, [x21, #FP_CAMZ]
2:  ADR x9, sorted
    ldr w26, [x9, w24, uxtw #2]
    ADR x27, tiles
    ubfiz x9, x26, #TL_SHIFT, #16
    add x27, x27, x9
    ldrb w9, [x27, #TL_LEVEL]
    ldp w10, w11, [x27, #TL_X]
    add w12, w9, #4
    lsl w10, w10, w12
    lsl w11, w11, w12
    mov w13, #1
    lsl w13, w13, w9                ; blocks a cell
    scvtf d0, w10
    scvtf d1, w11
    fsub d0, d0, d8
    fsub d1, d1, d10
    fneg d2, d9
    fcvt s0, d0                     ; its first block, y 0, from the camera
    fcvt s1, d1
    fcvt s2, d2
    scvtf s3, w13
    fmov s4, #16.0
    fmul s4, s4, s3                 ; side
    fmov s11, s0
    fmov s12, s1
    fmov s13, s2
    fmov s14, s3
    mov w9, #-64                    ; borders reach down to the bottom
    scvtf s5, w9
    ldr w9, [x27, #TL_HIGH]
    scvtf s6, w9
    fadd s5, s5, s2
    fadd s6, s6, s2
    fadd s7, s0, s4
    fadd s16, s1, s4
    stp s0, s5, [sp, #DW_LOW]
    str s1, [sp, #DW_LOW + 8]
    stp s7, s6, [sp, #DW_HIGH]
    str s16, [sp, #DW_HIGH + 8]
    add x0, sp, #DW_PLANES
    add x1, sp, #DW_LOW
    add x2, sp, #DW_HIGH
    bl _frustum_box
    cbz w0, 5f
    ; the full chunks of this very frame, not those of the plan: nothing where they are and all around is one. A tile over a
    ; full chunk at the edge gives it the walls it lacks to the outside
    ldr w9, [x19, #L_STALE]
    orr w9, w9, w26, lsr #NEARBIT
    mov w26, #0
    cbz w9, 22f
    ldp w0, w1, [x27, #TL_X]
    ldrb w26, [x27, #TL_LEVEL]
    add w9, w26, #4
    lsl w0, w0, w9
    lsl w1, w1, w9
    mov w2, #1
    lsl w2, w2, w9
    mov w3, #1
    bl lod_under
    tbnz w0, #1, 5f
    cmp w26, #0
    cinc w26, w0, ne                ; 1, and 2 when the edge cuts through it
    cmp w0, #0
    csel w26, w26, wzr, ne
22: add x9, x23, w25, uxtw #4
    ldr w10, [sp, #DW_OWN]
    cbnz w10, 23f
    add x9, sp, #DW_TILE
23: stp s11, s13, [x9]
    stp s12, s14, [x9, #8]
    cmp w26, w28
    b.eq 3f
    mov w28, w26
    cmp w26, #0
    cset w9, ne
    ADR x11, _hr_library
    ldr x11, [x11]
    ADR x10, _hr_on                 ; the pictures of a wormhole's mouth have the light of _hr_side then. 0 while rays pause (rtmend.s)
    ldr w10, [x10]
    cmp x11, #0
    ccmp w10, #0, #0, ne            ; with rays, but none in this frame
    add x10, x19, #L_PIPE
    add x11, x19, #L_PLAIN
    csel x10, x11, x10, eq
    ldr x2, [x10, w9, uxtw #3]
    mov x0, x20
    MSG "setRenderPipelineState:"
    cmp w26, #2                     ; there it has no wall: its inside is better than the sky
    mov x2, #2
    csel x2, xzr, x2, eq
    mov x0, x20
    MSG "setCullMode:"
3:  ldr w9, [sp, #DW_OWN]
    cbnz w9, 31f
    mov x0, x20
    add x2, sp, #DW_TILE
    mov x3, #16
    mov x4, #11
    MSG "setVertexBytes:length:atIndex:"
    ldp w9, w10, [x27, #TL_FIRST]
    mov w12, #6
    umull x3, w9, w12
    umull x4, w10, w12
    mov x0, x20
    mov x2, #3
    MSG "drawPrimitives:vertexStart:vertexCount:"
    add w25, w25, #1
    b 5f
31: ldp w9, w10, [x27, #TL_FIRST]
    ldr w11, [x19, #L_VISQ]
    add w11, w11, w10
    str w11, [x19, #L_VISQ]
    mov w12, #6
    umull x3, w9, w12
    umull x4, w10, w12
    mov x0, x20
    mov x2, #3                      ; triangles
    mov x5, #1
    mov w6, w25
    MSG "drawPrimitives:vertexStart:vertexCount:instanceCount:baseInstance:"
    add w25, w25, #1
    mov w9, #MAXVIS
    cmp w25, w9
    b.eq 6f
5:  add w24, w24, #1
    cmp w24, w22
    b.ne 2b
6:  ldr w9, [sp, #DW_OWN]
    cbz w9, 9f
    str w25, [x19, #L_NVIS]
.ifdef HARNESS
    ADR x9, _drawn                  ; the frame's
    ldr w10, [x9, #8]
    add w10, w10, w25
    str w10, [x9, #8]
.endif
9:  mov w0, w25
    LEAVE
