; Nether portals as wormholes, an optional mod: docs/WORMHOLES.md. Off unless MCASM_WORMHOLES=1 is in the environment: then each of the
; three entries is one load and one branch, nothing is allocated or compiled, and no other level is opened.
;
; What it does so far: the lit portal nearest to the player is replaced by a spherical mouth of its size, through which the other dimension is
; seen, in a cube map taken once from the centre of the exit's mouth. The blocks stay as they are, only the mesher draws them differently
; (_mesh_veil): the portal and the obsidian of its frame as air, or as the ground where the frame is sunk into it. In turn:
;   0 idle     three chunks around the player a frame are searched for portal blocks. The nearest portal's frame gives centre, radius and axis. Its
;              exit is the one _port_plan and _port_near say, among saved portals only: nothing is built or generated for a look
;   1 loading  the chunks around the exit, WH_RADIUS at most and only as far as every one of them is saved, come through _dim_load and
;              _dim_area with slot 0, which makes nothing tick. Once the exit is lit its frame is measured, and _dim_look has the level's own
;              meshes made by the ordinary jobs. It stays, at rest, until the mouth is given up: whoever goes through needs it (whcross.s)
;   2 there    a face of the far side's cube map is drawn now and then. Once all six are there the meshes without the portal and its frame are
;              asked for, and from the very frame in which they are in place the mouth is drawn (W_SHOWN, _wh_shown). In that frame all six
;              faces of the own side are drawn, so that the old portal is in none of them, and one now and then from there on
;   3 closing  the meshes with the portal are asked for: the mouth is drawn until the frame in which they are in place
; A portal that is broken, left behind or in another world than the one in place ends it.
; The space is the paper's: a throat of 8 radii or what /wormhole throat or MCASM_WORMHOLE_THROAT say, the film's lensing unless
; MCASM_WORMHOLE_LENSING (in radii) says otherwise. What passes
; the mouth at more than its radius comes back bent: the finished world goes into a picture of its own first, and _wh_compose draws it bent
; into the frame. What is not on the screen or hidden there comes from the own side's cube map.
; What it gets wrong: the far side is at rest and shown without its entities, clouds and distant terrain, the own side's cube map has no
; entities.
; For whcross.s, which takes the player through:
;   _wh_pair(x0 WP*) -> w0 1: both sides are there with their meshes, and here is what they are (whcross.inc)
;   _wh_length() -> s0 half the throat's length in radii, _wh_set_length(s0). Leaves, keep all but x9, x10
;   _wh_in, _wh_at: he is within, and his n and l there in this frame. Written by whcross.s
;   _wh_exchange(): after _dim_swap. Here is there and there is here, with all that is
;              held of both: nothing is opened anew and the mouth is drawn in every frame
;   _wh_update(const PL*): once a frame, in the player's level and between ticks (main.s, after _stream_update)
;   _wh_prepass(x0 MTLCommandBuffer, x1 FP*): before the frame's own pass (gfx.s)
;   _wh_draw(x0 its encoder, x1 FP*, x2 MTLCommandBuffer) -> x0 0, or the encoder to go on with, whose pipeline and depth state are others:
;              the same or a new one, with nothing set. Before the translucent terrain (gfx.s)
;   _wh_compose(x0 its encoder, x1 FP*, x2 MTLCommandBuffer) -> x0 the encoder to go on with, or 0: the same. After the world, before names,
;              hands and interface (gfx.s)
; For what else draws or asks:
;   _wh_shown() -> w0 1: the mouth is ready and the portal with its frame hidden. Both begin and end in the same frame. Leaf
;   _wh_unseen(w0 x, w1 y, w2 z, w3 state) -> w0 1: a block of the player's level that is there and not drawn. Leaf (overlay.s, vitals.s, main.s)
;   _player_pass_fn: Lpass, while it is shown (player.s)
;   _wh_hides(d0 x, d1 y, d2 z) -> w0 1: there is a hidden portal or its frame, or right beside it. Leaf (particle.s)
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "portal.inc"
.include "sky.inc"
.include "wormhole.inc"
.include "whcross.inc"
.macro FS s, bits                       ; f32 constant, clobbers w16
    movz w16, #((\bits) & 0xffff)
    movk w16, #(((\bits) >> 16) & 0xffff), lsl #16
    fmov \s, w16
.endm

.comm _wh_in, 4, 2
.comm _wh_at, 16, 4

.set WH_RADIUS, 7               ; chunks around the exit; those two nearer have meshes
.set WH_LEAST, 3                ; fewer are not worth a look
.set WH_NEAR2, 80*80            ; blocks, squared: from here on the far side is loaded, so that it is there before one who flies. No more than SPOTS finds
.set WH_HIDE2, 44*44            ; and from here on it opens: where _stream_touch swaps at once
.set WH_FAR2, 96*96             ; and from here it is given up
.set WH_WIDE2, 48*48            ; from here on the far side is loaded as far as he sees, where that is saved: he may come through
.set WH_WIDER2, 10*10           ; and from here also where it has to be made
.set WH_LESS2, 64*64            ; and from here only the nearest of it again
.set WH_CLOSE, 600              ; frames the meshes with the portal may take
.set WH_AGAIN, 300              ; frames until the next try after one that failed
.set WH_PATIENCE, 7200          ; frames the chunks may take
.set WH_FACE, 512               ; texels
.set WH_MIPS, 10
.set WH_EVERY, 4                ; frames between two faces, once all are there
.set WH_IDLE, 32                ; and while nothing of the mouth or its bend was on the screen
.set WH_OWN, 28                 ; chunks around the mouth in the own side's cube map, as far as they are loaded. Beyond is distant terrain
.set WH_AHEAD, 9                ; six frames a map takes, and half of the time until the next one
.set WH_COMES, 60               ; frames until all of the bend is there
.set MAXD, 8192
.set SPOTS, 11                  ; chunks each way that are searched
.set WH_SEARCH, 3               ; of them in a frame
.set UNI, 2048                  ; UNIFORM_BYTES of gfx.s
.set U_SKY, 240

.set W_STATE, 0
.set W_HOME, 4
.set W_DEST, 8
.set W_AT, 12                   ; i32[3] a block of the portal here
.set W_BLOCK, 24                ; its state
.set W_EXIT, 28                 ; i32[3] and one of the exit
.set W_R, 40
.set W_LOOKR, 44                ; i32 radius that _dim_look was asked for. 0: not yet, -1: it was his own level until just now
.set W_REACH, 48                ; so many chunks around the exit have their meshes
.set W_SAVED, 52                ; and so many are saved, 0 while that is not known
.set W_KNOWN, 56                ; the exit's frame has been measured
.set W_AXIS, 60
.set W_TRIES, 64
.set W_FACES, 68                ; that are drawn, up to 6
.set W_FACE, 72
.set W_FRAME, 76
.set W_AGAIN, 80
.set W_SPOT, 84
.set W_RHO, 88
.set W_CARD, 92                 ; the exit's shades of faces and its lowest block
.set W_CENTRE, 96               ; f64[3] of the mouth here
.set W_FAR, 120                 ; f64[3] and there
.set W_MINY, 144
.set W_M, 160                   ; f32[12] _whg_matrix
.set W_BC, 208                  ; f32[12] _bc_camera there
.set W_VEILED, 256              ; u32 its blocks are hidden
.set W_TURN, 260                ; u32 which of the lists in `veil` is next
.set W_VE, 264                  ; VE* the last one
.set W_CLOSE, 272               ; u32 frames it has waited for meshes
.set W_SHOWN, 276               ; u32 2 while the portal is hidden in the meshes that are drawn, and the mouth is drawn; else 0
.set W_BOX, 288                 ; f64[6] around the hidden blocks and what comes out of the portal: lowest corner, highest corner
.set W_PL, 336                  ; const PL* the player
.set W_RECT, 344                ; i32: height of the lowest portal blocks, how many are above each other
.set W_AXIS2, 352               ; the exit's axis
.set W_ROW, 356                 ; i32 row of chunks that is looked for in the saves next, from -W_ROWS on
.set W_ROWS, 360
.set W_NEAR, 364                ; the least distance of a chunk that is not saved, squared
.set W_BOX2, 368                ; as W_BOX to the end of W_RECT, of the exit. W_PL is between them
.set W_RECT2, 424
.set W_SIZE, 432
; Metal objects
.set O_PIPE, 0
.set O_CUBE, 8                  ; the far side and
.set O_CUBEZ, 16                ; its depth
.set O_DEV, 24                  ; and the depth state that writes: _gfx_handles
.set O_WRITE, 32
.set O_OWN, 40                  ; his own side, the same two
.set O_OWNZ, 48
.set O_LENS, 56                 ; pipeline of _wh_compose
.set O_ROWS, 64                 ; and of the table
.set O_TABLE, 72                ; buffer: E(b, r) of the shader
.set O_SCENE, 80                ; the finished world, the size of the frame
.set O_SCENEZ, 88
.set O_SCENEW, 96               ; u32 its size
.set O_KEPT, 104                ; the frame's own target meanwhile
.set O_PASS, 112                ; u64[4] _gfx_pass
.set O_SOLID, 144               ; the depth of what is opaque, where water writes its own into O_SCENEZ
.set O_TURNS, 152               ; pipeline of the next
.set O_PATHS, 160               ; how far every ray has turned, for this frame's distance of the camera
.set O_LIGHT, 168               ; buffer: WhLight, once there are rays, and its address
.set O_LIGHTAT, 176
.set O_SPARE, 184               ; colour and depth of the picture that is drawn from another place (Lmove). It changes places with one of the two when it is done
.set O_SPAREZ, 192
.set O_SIZE, 200
; The picture's own state
.set D_FACES, 0                 ; as W_FACES and W_FACE, of the own side
.set D_FACE, 4
.set D_SHOWS, 8                 ; `mouth` holds this frame's mouth
.set D_SPLIT, 12                ; the world goes into O_SCENE
.set D_A, 16                    ; f32 half the throat's length and
.set D_M, 20                    ; M, both in radii
.set D_READ, 24                 ; they have been read
.set D_COMES, 28                ; frames it has been shown
.set D_SOLID, 32                ; O_SOLID is this frame's
.set D_IDLE, 36                 ; u32 1: Lunbent said so in the last frame
.set D_HALF, 40                 ; u32 0 to 2: which six of O_LIGHT are the own side's, the far side's and O_SPARE's
.set D_HALFFAR, 44
.set D_HALFNEW, 48
.set D_NEWFACES, 52             ; as D_FACES and D_FACE, of O_SPARE
.set D_NEWFACE, 56
.set D_NEWSIDE, 60              ; u32 1: that is of the own side, 0: of the far one
.set D_AT, 64                   ; f32[4] where the own side's faces are drawn from, in radii from the mouth's centre, and their near plane, blocks
.set D_ATFAR, 80                ; the same of the far side and
.set D_ATNEW, 96                ; of O_SPARE
.set D_NEAR, 112                ; u32 1: always from the centre
.set D_WAS, 116                 ; f32 his l in the last frame, and where he will be in it when a map that is begun now is seen
.set D_SOON, 120
.set D_SIZE, 128

.comm _gfx_world_format, 4, 2
.comm _hr_on, 4, 2                       ; rthw.s: rays are on
.zerofill __DATA,__bss,on,4,2                   ; 0 not asked yet, 1 off, 2 on
.zerofill __DATA,__bss,ws,W_SIZE,4
.zerofill __DATA,__bss,obj,O_SIZE,3
.zerofill __DATA,__bss,ids,8,2                  ; u32 nether_portal along x, along z
.zerofill __DATA,__bss,spots,16*SPOTS*SPOTS,3   ; i32[3] the nearest portal block of a chunk, u32 1: there is one
.zerofill __DATA,__bss,seen,MAXD*DR_SIZE,4      ; those one face shows
.zerofill __DATA,__bss,sky,SK_SIZE,4
.zerofill __DATA,__bss,veils,16,3               ; what _mesh_veil points to: VE* here, VE* over there
.set VEILS, 6
.zerofill __DATA,__bss,veil,VEILS*VE_SIZE,4     ; in turn, as a job may still read the last ones
.zerofill __DATA,__bss,ground,16,2              ; u32 blocks that are ground though not opaque: dirt path, farmland, water, lava
.zerofill __DATA,__bss,frame,8,2                ; u32 obsidian, dirt
.zerofill __DATA,__bss,dr,D_SIZE,4
.zerofill __DATA,__bss,mouth,WM_SIZE,4
.zerofill __DATA,__bss,ownfp,FP_SIZE,4
.zerofill __DATA,__bss,wet,MAXD*DR_SIZE,4       ; what is translucent of it
.ifdef HARNESS
.zerofill __DATA,__bss,place,40,3               ; f64[4] centre and radius for pictures, u32 1 none 2 there
.endif
.section __TEXT,__const
source: .incbin "src/shaders/wormhole.metal"
    .byte 0

; ---------------------------------------------------------------- once a frame
FN _wh_update
    ADR x9, on
    ldr w9, [x9]
    cmp w9, #1
    b.ne 1f
    ret
1:  ENTER 32
    mov x20, x0
    cbnz w9, 2f
    CSTR x0, "MCASM_WORMHOLES"
    bl _getenv
    mov w9, #1
    cbz x0, 11f
    ldrb w10, [x0]
    cmp w10, #'1'
    cinc w9, w9, eq
11: ADR x10, on
    str w9, [x10]
    cmp w9, #1
    b.eq 9f
    CSTR x0, "minecraft:nether_portal[axis=x]"
    bl _st_find
    mov w21, w0
    CSTR x0, "minecraft:nether_portal[axis=z]"
    bl _st_find
    ADR x9, ids
    stp w21, w0, [x9]
    CSTR x0, "minecraft:obsidian"
    bl _st_find
    mov w21, w0
    CSTR x0, "minecraft:dirt"
    bl _st_find
    ADR x9, frame
    stp w21, w0, [x9]
    ADR x21, ground
.irp n, dirt_path, farmland, water, lava
    CSTR x0, "minecraft:\n"
    bl _st_find
    bl _st_rec
    ldrh w0, [x0, #ST_BLOCK]
    str w0, [x21], #4
.endr
    ADR x9, veils
    ADR x10, _mesh_veil
    str x9, [x10]
    ADR x9, Lbeside
    ADR x10, _lod_beside_fn
    str x9, [x10]
    bl Lread
2:  ADR x19, ws
    str x20, [x19, #W_PL]
    ADR x9, _dim_player                 ; never in another level than the player's, and none of a server's
    ldr w22, [x9]
    ADR x9, _dim_place
    ldr w9, [x9]
    cmp w9, w22
    b.ne 9f
    ADR x23, _lvl_main
    ldr w9, [x23, #LVL_AUTH]
    cmp w9, #0
    ccmp w22, #1, #2, ne
    b.hi 8f                             ; nor in the End
    ldp d0, d1, [x20, #PL_POS]
    ldr d2, [x20, #PL_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    stp w9, w10, [sp]
    str w11, [sp, #8]
    mov w24, #WH_SEARCH
3:  mov x0, sp
    bl Lspot
    ldr w9, [x19, #W_SPOT]
    cbz w9, 31f                         ; all of them have been looked at: that is a moment to choose
    subs w24, w24, #1
    b.ne 3b
31: ldr w9, [x19, #W_STATE]
    cbz w9, 5f
    cmp w9, #3
    b.eq 8f
    ; is the portal still there, in this dimension and near enough
    ldr w9, [x19, #W_HOME]
    cmp w9, w22
    b.ne 8f
    ldp w0, w1, [x19, #W_AT]
    ldr w2, [x19, #W_AT+8]
    bl _world_get_block
    ldr w9, [x19, #W_BLOCK]
    cmp w0, w9
    b.ne 8f
    add x0, x19, #W_AT
    mov x1, sp
    bl Ldist
    mov w24, w0
    mov w9, #WH_FAR2
    cmp w0, w9
    b.hi 8f
    mov x0, sp                          ; another one much nearer takes over
    bl Lnearest
    cbz x1, 4f
    ldr w9, [x19, #W_VEILED]            ; sooner while nothing is to be seen of this one yet
    add w10, w0, w0, lsr #1
    lsl w11, w0, #2
    cmp w9, #0
    csel w9, w10, w11, eq
    cmp w24, w9
    b.ls 4f
    add x0, x19, #W_AT
    bl Ldist
    cmp w0, #24*24
    b.hi 8f
4:  ldr w9, [x19, #W_STATE]
    cmp w9, #1
    b.eq 41f
    mov w0, w24
    bl Llook
    ldr w9, [x19, #W_FACES]
    cmp w9, #6
    b.lo 9f
    ldr w9, [x19, #W_VEILED]
    cbnz w9, 42f
    cmp w24, #WH_HIDE2
    b.hi 9f
42: bl Lhide
    cbz w0, 8f
    b 9f
41: bl Lload
    b 9f
5:  ldr w9, [x19, #W_AGAIN]
    cbz w9, 6f
    sub w9, w9, #1
    str w9, [x19, #W_AGAIN]
    b 9f
6:  ldr w9, [x19, #W_SPOT]              ; the nearest of all, not the first that is found
    cbnz w9, 9f
    mov x0, sp
    bl Lnearest
    cbz x1, 9f
    mov w9, #WH_NEAR2
    cmp w0, w9
    b.hi 9f
    mov x0, x1
    bl Lbegin
    b 9f
8:  bl Lend
9:  LEAVE

; Ldist(x0, x1 i32[3]) -> w0 their distance squared, at most 2^30. Leaf, keeps x1
Ldist:
    ldp w9, w10, [x0]
    ldr w11, [x0, #8]
    ldp w12, w13, [x1]
    ldr w14, [x1, #8]
    sub w9, w9, w12
    sub w10, w10, w13
    sub w11, w11, w14
    smull x0, w9, w9
    smaddl x0, w10, w10, x0
    smaddl x0, w11, w11, x0
    mov x9, #(1 << 30)
    cmp x0, x9
    csel x0, x0, x9, lo
    ret

; Lnearest(x0 i32 from[3]) -> w0 distance squared, x1 the portal block nearest to it among those found, or 0. Leaf
Lnearest:
    mov x8, x30
    mov x1, x0
    ADR x15, spots
    mov w16, #SPOTS*SPOTS
    mov w17, #-1
    mov x7, #0
1:  ldr w9, [x15, #12]
    cbz w9, 2f
    mov x0, x15
    bl Ldist
    cmp w0, w17
    b.hs 2f
    mov w17, w0
    mov x7, x15
2:  add x15, x15, #16
    subs w16, w16, #1
    b.ne 1b
    mov w0, w17
    mov x1, x7
    ret x8

; Lspot(x0 i32 from[3]): looks through the next chunk around it for portal blocks and keeps the nearest one
Lspot:
    ENTER
    mov x20, x0
    ADR x19, ws
    ldr w21, [x19, #W_SPOT]
    add w9, w21, #1
    cmp w9, #SPOTS*SPOTS
    csel w9, wzr, w9, eq
    str w9, [x19, #W_SPOT]
    ADR x22, spots
    add x22, x22, x21, lsl #4
    str wzr, [x22, #12]
    mov w9, #SPOTS
    udiv w10, w21, w9
    msub w9, w10, w9, w21
    ldr w0, [x20]
    ldr w1, [x20, #8]
    asr w0, w0, #4
    asr w1, w1, #4
    add w0, w0, w9
    add w1, w1, w10
    sub w0, w0, #SPOTS/2
    sub w1, w1, #SPOTS/2
    bl _world_get_chunk
    cbz x0, 9f
    ldr w9, [x0, #CH_STATE]
    cmp w9, #CS_GENERATED
    b.lo 9f
    ldp w23, w24, [x0]                  ; CH_X, CH_Z
    lsl w23, w23, #4
    lsl w24, w24, #4
    ADR x9, _lvl_main
    ldr w25, [x9, #LVL_MINY]
    ADR x9, ids
    ldp w26, w27, [x9]
    dup v0.8h, w26
    dup v1.8h, w27
    add x28, x0, #CH_BLOCKS
    mov w21, #0                         ; cell
    mov w7, #-1                         ; the least distance
1:  ldp q2, q3, [x28]
    ldp q4, q5, [x28, #32]
    cmeq v16.8h, v2.8h, v0.8h
    cmeq v17.8h, v3.8h, v0.8h
    cmeq v18.8h, v4.8h, v0.8h
    cmeq v19.8h, v5.8h, v0.8h
    cmeq v2.8h, v2.8h, v1.8h
    cmeq v3.8h, v3.8h, v1.8h
    cmeq v4.8h, v4.8h, v1.8h
    cmeq v5.8h, v5.8h, v1.8h
    orr v2.16b, v2.16b, v16.16b
    orr v3.16b, v3.16b, v17.16b
    orr v4.16b, v4.16b, v18.16b
    orr v5.16b, v5.16b, v19.16b
    orr v2.16b, v2.16b, v3.16b
    orr v4.16b, v4.16b, v5.16b
    orr v2.16b, v2.16b, v4.16b
    umaxp v2.4s, v2.4s, v2.4s
    fmov x9, d2
    cbz x9, 4f
    mov w5, #0
2:  ldrh w9, [x28, w5, uxtw #1]
    cmp w9, w26
    ccmp w9, w27, #4, ne
    b.ne 3f
    add w9, w21, w5
    and w10, w9, #15
    ubfx w11, w9, #4, #4
    add w10, w10, w23
    add w11, w11, w24
    add w12, w25, w9, lsr #8
    ldp w13, w14, [x20]
    ldr w15, [x20, #8]
    sub w13, w10, w13
    sub w14, w12, w14
    sub w15, w11, w15
    mul w9, w13, w13
    madd w9, w14, w14, w9
    madd w9, w15, w15, w9
    cmp w9, w7
    b.hs 3f
    mov w7, w9
    stp w10, w12, [x22]
    mov w9, #1
    stp w11, w9, [x22, #8]
3:  add w5, w5, #1
    cmp w5, #32
    b.lo 2b
4:  add x28, x28, #64
    add w21, w21, #32
    lsr w9, w21, #15                    ; 98304 cells
    cmp w9, #3
    b.lo 1b
9:  LEAVE

; ---------------------------------------------------------------- the other side
; Lbegin(x0 i32 block[3]): a portal here gets its mouth, if it has an exit already and that has saved chunks around it
.set B_RC, 0
.set B_PT, 32
.set B_OUT, 96                          ; i32[3]
.set B_AT, 112                          ; i32[3]
.set B_SIZE, 128
Lbegin:
    ENTER B_SIZE
    ADR x19, ws
    ADR x20, _lvl_main
    ldp w9, w10, [x0]
    ldr w11, [x0, #8]
    stp w9, w10, [sp, #B_AT]
    str w11, [sp, #B_AT+8]
    stp w9, w10, [x19, #W_AT]
    str w11, [x19, #W_AT+8]
    mov w0, w9
    mov w1, w10
    mov w2, w11
    bl _world_get_block
    str w0, [x19, #W_BLOCK]
    ADR x9, ids
    ldp w9, w10, [x9]
    cmp w0, w9
    ccmp w0, w10, #4, ne
    b.ne 8f                             ; gone since it was found
    mov x0, x20
    add x1, sp, #B_AT
    add x2, sp, #B_RC
    bl _port_rect
    cbz w0, 8f
    add x0, sp, #B_RC
    add x1, x19, #W_CENTRE
    bl _whg_mouth
    str s0, [x19, #W_RHO]
    ldr w9, [sp, #B_RC+RC_AXIS]
    str w9, [x19, #W_AXIS]
    mov x0, x20
    add x1, sp, #B_AT
    add x2, x19, #W_CENTRE
    add x3, sp, #B_PT
    mov w4, #0
    FS s0, 0x3f19999a                   ; a player's box
    FS s1, 0x3fe66666
    bl _port_plan
    ldr w21, [sp, #B_PT+PT_DIM]
    ldr w22, [x20, #LVL_DIM]
    cmp w21, #1
    b.hi 8f
    mov w0, w21                         ; a level that somebody else holds is not read beside its saves: later
    bl _dim_enter
    tbnz w0, #31, 1f
    bl _dim_enter
    b 8f
1:  MOV32 x0, 8*PT_MAXLIST
    bl _malloc
    cbz x0, 8f
    mov x23, x0
    mov w0, w21
    bl _dim_as
    mov w24, w0
    ldr w1, [sp, #B_PT+PT_AT]
    ldr w2, [sp, #B_PT+PT_AT+8]
    asr w1, w1, #4
    asr w2, w2, #4
    mov w3, #9                          ; as _port_centre
    mov w9, #2
    cmp w21, #1
    csel w3, w9, w3, eq
    CSTR x0, "minecraft:nether_portal"
    mov x4, x23
    mov w5, #PT_MAXLIST
    bl _save_find
    mov w2, w0
    add x0, sp, #B_PT
    mov x1, x23
    add x3, sp, #B_OUT
    bl _port_near
    mov w25, w0
    mov w26, #0
    cbz w25, 5f
    ; how far around it every chunk is saved: a missing one would be generated, and that goes into the save
    ldr w27, [sp, #B_OUT]
    ldr w28, [sp, #B_OUT+8]
    asr w27, w27, #4
    asr w28, w28, #4
    mov w26, #(WH_RADIUS+3)*(WH_RADIUS+3)
    mov w20, #-(WH_RADIUS+2)            ; z
2:  mov w25, #-(WH_RADIUS+2)            ; x
3:  mul w9, w25, w25
    madd w9, w20, w20, w9
    cmp w9, w26
    b.hs 4f                             ; no nearer than one that is missing
    add w0, w27, w25
    add w1, w28, w20
    bl _save_absent
    cbz w0, 4f
    mul w9, w25, w25
    madd w26, w20, w20, w9
4:  add w25, w25, #1
    cmp w25, #WH_RADIUS+2
    b.le 3b
    add w20, w20, #1
    cmp w20, #WH_RADIUS+2
    b.le 2b
5:  mov w0, w24
    bl _dim_as
    mov x0, x23
    bl _free
    mov w23, #WH_RADIUS                 ; the largest whose two rings around it are there
6:  add w9, w23, #2
    mul w9, w9, w9
    cmp w9, w26
    b.ls 7f
    sub w23, w23, #1
    cmp w23, #WH_LEAST
    b.hs 6b
    b 8f
7:  mov w0, w21
    bl _dim_load
    cbnz w0, 8f
    mov w0, w21
    mov w1, #0                          ; a guest's place, and guests are in the player's level only
    mov w2, w27
    mov w3, w28
    mov w4, w23
    bl _dim_area
    mov w9, #1
    stp w9, w22, [x19, #W_STATE]        ; W_HOME
    str w21, [x19, #W_DEST]
    ADR x9, _stream_ahead
    add w10, w21, #1
    str w10, [x9]
    ldp w9, w10, [sp, #B_OUT]
    ldr w11, [sp, #B_OUT+8]
    stp w9, w10, [x19, #W_EXIT]
    str w11, [x19, #W_EXIT+8]
    stp w23, wzr, [x19, #W_R]           ; W_LOOKR
    stp wzr, wzr, [x19, #W_REACH]       ; W_SAVED
    str wzr, [x19, #W_ROWS]
    str wzr, [x19, #W_KNOWN]
    stp wzr, wzr, [x19, #W_TRIES]       ; W_FACES
    str wzr, [x19, #W_FACE]
    LEAVE
8:  mov w9, #WH_AGAIN
    str w9, [x19, #W_AGAIN]
    LEAVE

; Lload(): state 1. Once the exit's chunks are lit: its frame, then the level is looked at from there until its meshes are made
.set L_N, 0                             ; chunk*[9]
.set L_RC, 80
.set L_SIZE, 112
Lload:
    ENTER L_SIZE
    ADR x19, ws
    ldr w9, [x19, #W_TRIES]
    add w9, w9, #1
    str w9, [x19, #W_TRIES]
    mov w10, #WH_PATIENCE
    cmp w9, w10
    b.hi 80f
    ldr w0, [x19, #W_DEST]
    bl _dim_enter
    mov w20, w0
    tbnz w0, #31, 81f                   ; somebody closed it: all of them go with a change of dimension
    ldr w22, [x19, #W_EXIT]
    ldr w23, [x19, #W_EXIT+8]
    asr w22, w22, #4
    asr w23, w23, #4
    ldr w9, [x19, #W_KNOWN]
    cbnz w9, 2f
    mov w0, w22
    mov w1, w23
    bl Llit
    cbz w0, 70f
    ADR x0, _lvl_main
    add x1, x19, #W_EXIT
    add x2, sp, #L_RC
    bl _port_rect
    cbz w0, 60f                         ; it was in the save a moment ago
    add x0, sp, #L_RC
    add x1, x19, #W_FAR
    bl _whg_mouth
    ldr w0, [x19, #W_AXIS]
    ldr w1, [sp, #L_RC+RC_AXIS]
    str w1, [x19, #W_AXIS2]
    add x2, x19, #W_M
    bl _whg_matrix
    bl Lthere
    add x0, sp, #L_RC
    add x1, x19, #W_BOX2
    bl Lbounds
    bl Lslot                            ; the exit's own frame does not stand in the picture
    mov x21, x0
    add x1, sp, #L_RC
    bl Lcells
    ADR x9, veils
    dmb ish
    str x21, [x9, #8]
    mov w9, #1
    str w9, [x19, #W_KNOWN]
    mov w0, w20
    bl _dim_enter
    ldr w3, [x19, #W_R]
    sub w3, w3, #2
    str w3, [x19, #W_LOOKR]
    ldr w0, [x19, #W_DEST]
    mov w1, w22
    mov w2, w23
    bl _dim_look
    ldr w0, [x19, #W_DEST]              ; that holds it from now on
    mov w1, #0
    mov w2, #0
    mov w3, #0
    mov w4, #0
    bl _dim_area
    LEAVE
2:  bl _stream_ready
    mov w21, w0
    bl _stream_reach
    mov w22, w0
    mov w0, w20
    bl _dim_enter
    cbz w21, 71f
    str w22, [x19, #W_REACH]
    mov w9, #2
    str w9, [x19, #W_STATE]
.ifdef HARNESS
    ldr w9, [x19, #W_R]
    ldr w11, [x19, #W_TRIES]
    stp x9, x22, [sp]
    str x11, [sp, #16]
    CSTR x0, "wormhole ready: radius %d, meshes as far as %d, %d frames\n"
    bl _printf
.endif
71: LEAVE
60: mov w0, w20
    bl _dim_enter
80: bl Lend
81: ldr w9, [x19, #W_STATE]
    cbz w9, 9f
    ADR x9, _stream_ahead
    str wzr, [x9]
    bl Lfree
    str wzr, [x19, #W_STATE]
9:  mov w9, #WH_AGAIN
    str w9, [x19, #W_AGAIN]
    LEAVE
70: mov w0, w20
    bl _dim_enter
    LEAVE

; Lthere(): of the level in place what the far side's sky wants to know, at W_FAR
Lthere:
    ENTER
    ADR x19, ws
    add x0, x19, #W_FAR
    add x1, x19, #W_BC
    bl _bc_camera
    ADR x9, _lvl_main
    ldr w10, [x9, #LVL_FLAGS]
    ubfx w10, w10, #3, #1
    str w10, [x19, #W_CARD]
    ldr w10, [x9, #LVL_DMINY]
    str w10, [x19, #W_MINY]
    LEAVE

; Lslot() -> x0 a VE that nobody reads. Leaf
Lslot:
    ADR x9, ws
    ldr w10, [x9, #W_TURN]
    ADR x11, veils
    ldp x11, x12, [x11]
1:  add w10, w10, #1
    cmp w10, #VEILS
    csel w10, wzr, w10, hs
    ADR x0, veil
    mov w13, #VE_SIZE
    umaddl x0, w10, w13, x0
    cmp x0, x11
    ccmp x0, x12, #4, ne
    b.eq 1b
    str w10, [x9, #W_TURN]
    ret

; Lwithin() -> w0 1: he is in the throat, or his eyes are in the ball
Lwithin:
    ADR x9, _wh_in
    ldr w0, [x9]
    cbnz w0, 1f
    ADR x9, ws
    ldr x10, [x9, #W_PL]
    ldp d0, d1, [x10, #PL_POS]
    ldr d2, [x10, #PL_POS+16]
    ldr s3, [x10, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    ldp d3, d4, [x9, #W_CENTRE]
    ldr d5, [x9, #W_CENTRE+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fmadd d0, d2, d2, d0
    ldr s1, [x9, #W_RHO]
    fcvt d1, s1
    fmul d1, d1, d1
    fcmp d0, d1
    cset w0, lo
1:  ret

; Llook(w0 his distance to the portal, squared): how far the level over there is loaded and has its meshes. As far as he sees once he is near,
; as he may go through, else only what is worth a look. In the ball it stays as it is
Llook:
    ENTER
    ADR x19, ws
    mov w20, w0
    bl Lwithin
    cbnz w0, 9f
    bl _stream_reach
    mov w21, w1                         ; his own radius
    ldr w22, [x19, #W_R]
    sub w22, w22, #2
    cmp w22, w21
    csel w22, w22, w21, lo
    ldr w23, [x19, #W_LOOKR]
    cmp w20, #WH_WIDER2
    b.ls 3f
    cmp w20, #WH_WIDE2
    b.hi 4f
    mov w0, w21
    bl Lsaves
    cbz w0, 9f                          ; it is still counting
    ldr w9, [x19, #W_SAVED]
    cmp w9, w21
    csel w21, w9, w21, lo
3:  cmp w21, w22
    csel w22, w21, w22, hi
    b 5f
4:  cmp w23, w22                        ; what it has it keeps for a while
    b.le 5f
    cmp w20, #WH_LESS2
    csel w22, w23, w22, ls
5:  cmp w22, w23
    b.eq 9f
    str w22, [x19, #W_LOOKR]
.ifdef HARNESS
    ldr w9, [x19, #W_SAVED]
    stp x22, x9, [sp, #-16]!
    CSTR x0, "wormhole looks %d chunks far, %d are saved\n"
    bl _printf
    add sp, sp, #16
.endif
    ldr w0, [x19, #W_DEST]
    ldr w1, [x19, #W_EXIT]
    ldr w2, [x19, #W_EXIT+8]
    asr w1, w1, #4
    asr w2, w2, #4
    mov w3, w22
    bl _dim_look
9:  LEAVE

; Lsaves(w0 radius) -> w0 1: W_SAVED says how far around the exit every chunk is saved, that radius at most. A row of chunks a call: each of them
; is a look into a file
Lsaves:
    ENTER
    ADR x19, ws
    add w20, w0, #2                     ; two rings around the last mesh
    ldr w9, [x19, #W_ROWS]
    cmp w9, w20
    b.eq 1f
    str w20, [x19, #W_ROWS]             ; from the beginning
    neg w9, w20
    str w9, [x19, #W_ROW]
    add w9, w20, #1
    mul w9, w9, w9
    str w9, [x19, #W_NEAR]
    str wzr, [x19, #W_SAVED]
1:  ldr w9, [x19, #W_SAVED]
    cbnz w9, 8f
    ldr w21, [x19, #W_ROW]
    ldr w26, [x19, #W_NEAR]
    ldr w0, [x19, #W_DEST]
    bl _dim_as
    mov w24, w0
    ldr w22, [x19, #W_EXIT]
    ldr w23, [x19, #W_EXIT+8]
    asr w22, w22, #4
    asr w23, w23, #4
    neg w25, w20
2:  mul w9, w25, w25
    madd w27, w21, w21, w9
    cmp w27, w26
    b.hs 3f
    add w0, w22, w25
    add w1, w23, w21
    bl _save_absent
    cmp w0, #0
    csel w26, w27, w26, ne
3:  add w25, w25, #1
    cmp w25, w20
    b.le 2b
    mov w0, w24
    bl _dim_as
    add w21, w21, #1
    str w21, [x19, #W_ROW]
    str w26, [x19, #W_NEAR]
    mov w0, #0
    cmp w21, w20
    b.le 9f
    mov w9, #1                          ; the largest whose two rings around it are there
4:  add w10, w9, #3
    mul w10, w10, w10
    cmp w10, w26
    b.hi 5f
    add w9, w9, #1
    b 4b
5:  str w9, [x19, #W_SAVED]
8:  mov w0, #1
9:  LEAVE

; Llit(w0 cx, w1 cz), x29's frame of Lload at the caller's sp -> w0 1: it and its eight neighbours have light, and are in L_N
Llit:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    add x2, sp, #32+L_N
    bl _world_neighbors
    cbz w0, 9f
    add x9, sp, #32+L_N
    mov w10, #9
1:  ldr x11, [x9], #8
    ldr w11, [x11, #CH_STATE]
    cmp w11, #CS_LIT
    b.lo 8f
    subs w10, w10, #1
    b.ne 1b
    ldp w0, w1, [sp, #16]
    bl _stream_lit
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #32
    ret

; Lgive(): the level over there is not needed any more. What it has goes, saved in the background, unless somebody else holds it
Lgive:
    ENTER
    ADR x19, ws
    ldr w0, [x19, #W_DEST]
    mov w1, #0
    mov w2, #0
    mov w3, #0
    mov w4, #0
    bl _dim_area
    ldr w0, [x19, #W_DEST]
    mov w1, #0
    mov w2, #0
    mov w3, #0
    bl _dim_look
    str wzr, [x19, #W_LOOKR]
    LEAVE

; Lend(): back to idle, from any state, with all that is held. A portal that is hidden is shown first, which takes a frame or more: until then
; the state is 3, and this is called again in each
Lend:
    ENTER
    ADR x19, ws
    ldr w9, [x19, #W_STATE]
    cbz w9, 9f
    ldr w9, [x19, #W_VEILED]
    cbz w9, 3f
    ADR x9, _dim_player
    ldr w9, [x9]
    ldr w10, [x19, #W_HOME]
    cmp w9, w10
    b.ne 3f                             ; he has left that level, and its meshes are gone
    ldr w9, [x19, #W_STATE]
    cmp w9, #3
    b.eq 2f
    ldr w9, [x19, #W_SHOWN]             ; meshes without the portal are on their way: the mouth has to come first
    cbnz w9, 11f
    ldr w9, [x19, #W_CLOSE]
    add w9, w9, #1
    str w9, [x19, #W_CLOSE]
    cmp w9, #WH_CLOSE
    b.hs 11f
    bl Lhide
    b 9f
11:
    mov w9, #3
    str w9, [x19, #W_STATE]
    str wzr, [x19, #W_CLOSE]
    ADR x9, veils
    str xzr, [x9]
    mov w0, #1
    bl Lmark
.ifdef HARNESS
    CSTR x0, "wormhole closing\n"
    bl _printf
.endif
    b 9f
2:  ldr w9, [x19, #W_CLOSE]
    add w9, w9, #1
    str w9, [x19, #W_CLOSE]
    cmp w9, #WH_CLOSE
    b.hs 3f
    mov w0, #0
    bl Lmark
    cbnz w0, 9f
3:  ADR x9, _stream_ahead
    str wzr, [x9]
    bl Lgive
    ADR x9, veils
    stp xzr, xzr, [x9]
    str wzr, [x19, #W_VEILED]
    str wzr, [x19, #W_SHOWN]
    str wzr, [x19, #W_CLOSE]
    ADR x9, _player_pass_fn
    str xzr, [x9]
    bl Lfree
    str wzr, [x19, #W_STATE]
    str wzr, [x19, #W_AGAIN]
9:  LEAVE

; ---------------------------------------------------------------- hiding the portal
; Lhide() -> w0 1: the portal at W_AT and its frame are drawn as if they were not there, or will be as soon as the meshes are made. 0: it is not
; there. Called in each frame of state 2
Lhide:
    ENTER 32
    ADR x19, ws
    ldr w9, [x19, #W_SHOWN]
    cbnz w9, 8f
    ldr w9, [x19, #W_VEILED]
    cbz w9, 1f
    mov w0, #0
    bl Lmark
    cbnz w0, 8f
    mov w9, #2
    str w9, [x19, #W_SHOWN]
    ADR x9, Lpass
    ADR x10, _player_pass_fn
    str x9, [x10]
.ifdef HARNESS
    ldr s0, [x19, #W_RHO]
    fcvt d0, s0
    ldr x20, [x19, #W_VE]
    ldr w9, [x20, #VE_N]
    ldp d1, d2, [x19, #W_CENTRE]
    ldr d3, [x19, #W_CENTRE+16]
    sub sp, sp, #48
    str d0, [sp]
    str x9, [sp, #8]
    stp d1, d2, [sp, #16]
    str d3, [sp, #32]
    CSTR x0, "wormhole shown: radius %.2f, %d blocks hidden at %.1f %.1f %.1f\n"
    bl _printf
    add sp, sp, #48
.endif
    b 8f
1:  bl Lwithin                          ; he stands in the portal: it opens once he is out, as nobody is within but he who came in
    cbnz w0, 8f
    ADR x0, _lvl_main
    add x1, x19, #W_AT
    mov x2, sp
    bl _port_rect
    cbz w0, 9f
    bl Lslot
    mov x20, x0
    mov x1, sp
    bl Lcells
    str x20, [x19, #W_VE]
    ; A mesh that is being made could see the list too early and come alone. But where they are made all the time it does not wait for ever
    mov w0, #2
    bl Lmark
    ldr w9, [x19, #W_CLOSE]
    add w9, w9, #1
    str w9, [x19, #W_CLOSE]
    cmp w9, #WH_CLOSE
    ccmp w0, #0, #4, lo
    b.ne 8f
    mov x0, sp
    add x1, x19, #W_BOX
    bl Lbounds
    ADR x9, veils
    dmb ish
    str x20, [x9]
    mov w9, #1
    str w9, [x19, #W_VEILED]
    str wzr, [x19, #W_CLOSE]
    mov w0, #1
    bl Lmark
8:  mov w0, #1
9:  LEAVE

; Lbounds(x0 const RC*, x1 where W_BOX to W_RECT go, all but W_PL). Leaf
Lbounds:
    ; Particles come from a quarter of a block beside the portal, and those of its blocks anywhere in them
    ldp w9, w10, [x0, #RC_POS]
    ldr w11, [x0, #RC_POS+8]
    ldp w12, w13, [x0, #RC_W]
    str w10, [x1, #W_RECT-W_BOX]
    str w13, [x1, #W_RECT+4-W_BOX]
    ldr w14, [x0, #RC_AXIS]
    cmp w14, #0
    csinc w15, w12, wzr, ne             ; blocks along x and z
    csinc w16, w12, wzr, eq
    add w12, w9, w15
    add w13, w10, w13
    add w14, w11, w16
    fmov d6, #1.0
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    scvtf d3, w12
    scvtf d4, w13
    scvtf d5, w14
    fsub d0, d0, d6
    fsub d1, d1, d6
    fsub d2, d2, d6
    fadd d3, d3, d6
    fadd d4, d4, d6
    fadd d5, d5, d6
    stp d0, d1, [x1]
    stp d2, d3, [x1, #16]
    stp d4, d5, [x1, #32]
    ret

; Lmark(w0 as w3 of _stream_touch) -> its answer for any block of W_VE
Lmark:
    ENTER
    mov w20, w0
    ADR x9, ws
    ldr x19, [x9, #W_VE]
    ldr w21, [x19, #VE_N]
    add x19, x19, #VE_CELLS
    mov w22, #0
1:  cbz w21, 2f
    ldp w0, w1, [x19]
    ldr w2, [x19, #8]
    mov w3, w20
    bl _stream_touch
    orr w22, w22, w0
    add x19, x19, #VE_CELL
    sub w21, w21, #1
    b 1b
2:  mov w0, w22
    LEAVE

; Lcells(x0 VE*, x1 const RC*): what is hidden of that portal in the level in place. The portal becomes air. So does the obsidian around it, but
; for what stands in the ground: that looks like the block before or behind it. Grass dies under a frame: where it stood on dirt, that looks like
; the ground beside it too
.macro AT u, v, k                       ; w0 = the state there: along the portal, up, along its normal. From x20 RC*, w26 its axis
    mov w0, \u
    mov w1, \v
    mov w2, \k
    bl Lat
.endm
Lcells:
    ENTER 16
    mov x19, x0
    mov x20, x1
    ldp w24, w25, [x20, #RC_W]
    ldr w26, [x20, #RC_AXIS]
    ADR x9, _dim_place
    ldr w9, [x9]
    stp w9, wzr, [x19]                  ; VE_DIM, VE_N
    eor w9, w26, #1
    str w9, [x19, #VE_STEP]
    add x23, x19, #VE_CELLS
    mov w22, #-1
1:  mov w21, #-1
2:  AT w21, w22, #0
    mov w27, w0
    mov w28, #0
    cmp w21, w24                        ; -1 counts as large
    ccmp w22, w25, #2, lo
    b.hs 3f
    ADR x9, ids
    ldp w9, w10, [x9]
    cmp w27, w9
    ccmp w27, w10, #4, ne
    b.eq 7f
    b 8f
3:  ADR x9, frame
    ldr w9, [x9]
    cmp w27, w9
    b.ne 8f
    ; Another portal that shares this block keeps it. A corner belongs to none
    mov w9, w21
    mov w10, w22
    cmp w21, w24
    b.hs 31f
    add w11, w22, #1                    ; below or above
    sub w12, w22, #1
    cmp w22, #0
    csel w10, w12, w11, lt
    b 32f
31: cmp w22, w25
    b.hs 33f
    add w11, w21, #1
    sub w12, w21, #1
    cmp w21, #0
    csel w9, w12, w11, lt
32: AT w9, w10, #0
    ADR x9, ids
    ldp w9, w10, [x9]
    cmp w0, w9
    ccmp w0, w10, #4, ne
    b.eq 8f
33: ; w28 = 0, or the ground before it (bit 0) and behind it (1); bits 2 and 3: with nothing solid upon it
    mov w28, #0
.irp k, 1, -1
    AT w21, w22, #\k
.if \k == 1
    str w0, [sp]
.else
    str w0, [sp, #4]
.endif
    bl Lground
.if \k == 1
    orr w28, w28, w0
.else
    orr w28, w28, w0, lsl #1
.endif
    cbz w0, 34f
    add w9, w22, #1
    AT w21, w9, #\k
    bl Lopaque
    eor w0, w0, #1
.if \k == 1
    orr w28, w28, w0, lsl #2
.else
    orr w28, w28, w0, lsl #3
.endif
34:
.endr
    ldp w9, w10, [sp]
    tst w28, #4                         ; the one that is ground from above comes first
    csel w11, w9, w10, ne
    tst w28, #12
    csel w11, w11, w9, ne
    and w12, w28, #3
    cmp w12, #3
    b.eq 35f                            ; between two of them
    cmn w22, #1
    ccmp w28, #4, #0, eq                ; the lowest row at the edge of the ground, but not one that stands against a wall
    csel w11, w11, wzr, hs
35: mov w28, w11
7:  bl Lcell
8:  add w21, w21, #1
    cmp w21, w24
    b.le 2b
    add w22, w22, #1
    cmp w22, w25
    b.le 1b
    mov w21, #-1
4:  mov w22, #-2                        ; under the lowest row, or where its corner would be
    AT w21, #-1, #0
    ADR x9, frame
    ldr w9, [x9]
    cmp w0, w9
    b.eq 42f
    mov w22, #-1
    AT w21, #0, #0
    ADR x9, frame
    ldr w9, [x9]
    cmp w0, w9
    b.ne 6f
42: AT w21, w22, #0
    mov w27, w0
    ADR x9, frame
    ldr w9, [x9, #4]
    cmp w27, w9
    b.ne 6f
.irp k, 1, -1
    add w9, w22, #1
    AT w21, w9, #\k
    bl Lopaque
    cbnz w0, 5f
    AT w21, w22, #\k
    mov w28, w0
    bl Lopaque
    cmp w0, #0
    ccmp w28, w27, #4, ne
    b.ne 41f
5:
.endr
    b 6f
41: bl Lcell
6:  add w21, w21, #1
    cmp w21, w24
    b.le 4b
    mov w22, #1
    mov w21, #-1
43: AT w21, #-2, #0
    bl Lopaque
    and w22, w22, w0
    add w21, w21, #1
    cmp w21, w24
    b.le 43b
    str w22, [x19, #VE_SOFT]
    LEAVE
; Lcell(): one more of Lcells: the block at w21 along, w22 up has the state w27 and is drawn as w28
Lcell:
    mov x8, x30
    mov w0, w21
    mov w1, w22
    mov w2, #0
    bl Lplace
    stp w0, w1, [x23]
    str w2, [x23, #8]
    strh w27, [x23, #12]
    strh w28, [x23, #14]
    add x23, x23, #VE_CELL
    ldr w9, [x19, #VE_N]
    add w9, w9, #1
    str w9, [x19, #VE_N]
    ret x8
; Lplace(w0 along, w1 up, w2 along the normal) -> w0-w2 the block's place. Lat: its state
Lplace:
    ldp w9, w10, [x20, #RC_POS]
    ldr w11, [x20, #RC_POS+8]
    cmp w26, #0
    csel w12, w0, w2, ne
    csel w13, w2, w0, ne
    add w0, w9, w12
    add w1, w10, w1
    add w2, w11, w13
    ret
Lat:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lplace
    bl _world_get_block
    ldp x29, x30, [sp], #16
    ret
; Lopaque(w0 state) -> w0 1: a whole block that nothing is seen through. Leaf
Lopaque:
    STFAST 9, 0, FS_ATTR
    and w0, w9, #MA_OPAQUE
    ret
; Lground(w0 state) -> w0 1: or one of `ground`
Lground:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl Lopaque
    cbnz w0, 9f
    ldr x0, [sp, #16]
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    ADR x10, ground
    ldp w11, w12, [x10]
    ldp w13, w14, [x10, #8]
    cmp w9, w11
    ccmp w9, w12, #4, ne
    ccmp w9, w13, #4, ne
    ccmp w9, w14, #4, ne
    cset w0, eq
9:  ldp x29, x30, [sp], #32
    ret

FN _wh_shown
    ADR x9, ws
    ldr w9, [x9, #W_SHOWN]
    lsr w0, w9, #1
    ret
FN _wh_unseen
    ADR x9, _wh_in                      ; within there is no block at all
    ldr w9, [x9]
    cbnz w9, 1f
    mov x8, x30
    mov w13, w0
    mov w14, w1
    mov w15, w2
    mov w16, w3
    bl Lunseen
    mov w0, w9
    ret x8
1:  mov w0, w9
    ret
; Lunseen(w13 x, w14 y, w15 z, w16 state) -> w9 1. Leaf, uses x9-x12, x17
Lunseen:
    ADR x9, ws
    ldr w10, [x9, #W_SHOWN]
    cbz w10, 8f
    ldr w10, [x9, #W_HOME]
    ADR x11, _dim_player
    ldr w11, [x11]
    cmp w10, w11
    b.ne 8f
    ldr x9, [x9, #W_VE]
    ldr w10, [x9, #VE_N]
    add x9, x9, #VE_CELLS
1:  cbz w10, 8f
    sub w10, w10, #1
    ldp w11, w12, [x9]
    ldr w17, [x9, #8]
    add x9, x9, #VE_CELL
    cmp w11, w13
    ccmp w12, w14, #0, eq
    ccmp w17, w15, #0, eq
    b.ne 1b
    ldrh w11, [x9, #12-VE_CELL]
    ldrh w12, [x9, #14-VE_CELL]
    cmp w11, w16                        ; another block meanwhile is drawn
    ccmp w12, #0, #0, eq
    cset w9, eq
    ret
8:  mov w9, #0
    ret
; _wh_heights(x0 i16[1024*1024] how high the columns of his level are, by x and z less a multiple of 1024): without the blocks that are not drawn
; at the top of a column. Leaf
FN _wh_heights
    ADR x9, ws
    ldr w10, [x9, #W_SHOWN]
    cbz w10, 9f
    ldr w10, [x9, #W_HOME]
    ADR x11, _dim_player
    ldr w11, [x11]
    cmp w10, w11
    b.ne 9f
    ldr x1, [x9, #W_VE]
    ldr w2, [x1, #VE_N]
    add x1, x1, #VE_CELLS
1:  mov x9, x1                          ; what lies under one of them may come before it in the list
    mov w10, w2
    mov w3, #0
2:  cbz w10, 4f
    sub w10, w10, #1
    ldp w11, w12, [x9]
    ldr w13, [x9, #8]
    ldrh w14, [x9, #14]
    add x9, x9, #VE_CELL
    cbnz w14, 2b                        ; drawn as another
    and w11, w11, #1023
    and w13, w13, #1023
    orr w11, w11, w13, lsl #10
    ldrsh w13, [x0, w11, uxtw #1]
    add w14, w12, #1
    cmp w13, w14
    b.ne 2b
    strh w12, [x0, w11, uxtw #1]
    mov w3, #1
    b 2b
4:  cbnz w3, 1b
9:  ret
; Lpass(w1 state, w2 x, w3 y, w4 z, x5 PL) -> w9 1: he goes through it, _player_pass_fn. Those beside and above the portal do not stop him: from
; there too he comes into the ball. Those below carry him when he is above them, as scaffolding does. The lowest row does that and no more only where it stands on the
; ground: elsewhere he would fall through
Lpass:
    ADR x9, ws
    ldr x10, [x9, #W_PL]
    cmp x5, x10
    b.ne 8f
    mov x7, x30
    mov w13, w2
    mov w14, w3
    mov w15, w4
    mov w16, w1
    bl Lunseen
    mov x30, x7
    cbz w9, 9f
    ADR x10, ws
    ldr w11, [x10, #W_RECT]
    subs w11, w3, w11
    b.ge 9f
    add w13, w3, #1
    scvtf d0, w13
    ADR x13, Lbelow
    ldr d1, [x13]
    fsub d0, d0, d1
    ldr d1, [x5, #PL_POS+8]
    fcmp d1, d0
    b.ge 8f
    ldr x10, [x10, #W_VE]
    ldr w9, [x10, #VE_SOFT]
9:  ret
8:  mov w9, #0
    ret
.p2align 3
Lbelow: .quad 0x3ee4f8b580000000        ; 1.0e-5f, as in player.s
FN _wh_hides
    ADR x9, ws
    ldr w10, [x9, #W_SHOWN]
    cbz w10, 8f
    add x10, x9, #W_BOX
    ldp d3, d4, [x10]
    ldp d5, d6, [x10, #16]
    ldp d7, d16, [x10, #32]
    fcmp d0, d3
    fccmp d1, d4, #0, ge
    fccmp d2, d5, #0, ge
    b.lt 8f
    fcmp d0, d6
    fccmp d1, d7, #0, le
    fccmp d2, d16, #0, le
    b.gt 8f
    mov w0, #1
    ret
8:  mov w0, #0
    ret
; Lfree(): the pictures. Frames under way hold their own references
Lfree:
    ENTER
    ADR x19, ws
    str wzr, [x19, #W_FACES]
    ADR x20, obj
    ADR x9, dr
    str wzr, [x9, #D_FACES]
    str wzr, [x9, #D_COMES]
    stp wzr, wzr, [x9, #D_NEWFACES]
.macro DROP o
    ldr x0, [x20, #\o]
    str xzr, [x20, #\o]
    bl _objc_release
.endm
    DROP O_CUBE
    DROP O_CUBEZ
    DROP O_OWN
    DROP O_OWNZ
    DROP O_SPARE
    DROP O_SPAREZ
    DROP O_SCENE
    DROP O_SCENEZ
    DROP O_SOLID
    DROP O_LIGHT
    LEAVE

; Llight(x0 MTLCommandBuffer, x1 RtAir, w2 where in O_LIGHT): how much light the eye lets in there
.set AIR_EXPOSED, 124           ; as in rthw.s
Llight:
    ENTER
    mov x20, x1
    mov w21, w2
    ADR x22, obj
    cbz x1, 9f
    MSG "blitCommandEncoder"
    mov x19, x0
    mov x2, x20
    mov x3, #AIR_EXPOSED
    ldr x4, [x22, #O_LIGHT]
    mov x5, x21
    mov x6, #4
    MSG "copyFromBuffer:sourceOffset:toBuffer:destinationOffset:size:"
    mov x0, x19
    MSG "endEncoding"
9:  LEAVE
; Lnow(x0 MTLCommandBuffer): the same for this frame, of both sides
Lnow:
    ENTER
    mov x19, x0
    ADR x9, _hr_on
    ldr w9, [x9]
    ADR x10, obj
    ldr x10, [x10, #O_LIGHT]
    cmp x10, #0
    ccmp w9, #0, #4, ne
    b.eq 9f
    GOT x16, _hr_airs
    blr x16
    mov x21, x1
    mov x1, x0
    mov x0, x19
    mov w2, #WL_NOW                     ; his own
    bl Llight
    mov x0, x19
    mov x1, x21
    mov w2, #WL_NOW+4
    bl Llight
9:  LEAVE

; ---------------------------------------------------------------- pictures
; texture(w0 format, w1 type 2 plain or 5 cube, w2 mips, w3 usage, w4 storage, w5 width, w6 height) -> +1 or 0
texture:
    ENTER
    mov w20, w0
    mov w21, w1
    mov w22, w2
    mov w23, w3
    mov w24, w4
    mov w26, w5
    mov w27, w6
    CLS x0, MTLTextureDescriptor
    MSG "new"
    mov x25, x0
.macro SET sel, v
    mov x0, x25
    mov x2, \v
    MSG "\sel"
.endm
    SET "setTextureType:", x21
    SET "setPixelFormat:", x20
    SET "setWidth:", x26
    SET "setHeight:", x27
    SET "setMipmapLevelCount:", x22
    SET "setUsage:", x23
    SET "setStorageMode:", x24
    ADR x9, obj
    ldr x0, [x9, #O_DEV]
    mov x2, x25
    MSG "newTextureWithDescriptor:"
    mov x26, x0
    mov x0, x25
    bl _objc_release
    mov x0, x26
    LEAVE

; pictures(x0 u64[2] colour, depth, w1 type, w2 mips, w3 width, w4 height) -> w0 1: both are there, to be drawn and read
pictures:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    ldr x0, [x19]
    cbnz x0, 1f
    ADR x9, _gfx_world_format           ; BGRA8, or as the world is drawn
    ldr w9, [x9]
    mov w0, #80
    cmp w9, #0
    csel w0, w9, w0, ne
    mov w1, w20
    mov w2, w21
    mov w3, #5                          ; read and target
    mov w4, #2                          ; the GPU's own
    mov w5, w22
    mov w6, w23
    bl texture
    str x0, [x19]
1:  ldr x0, [x19, #8]
    cbnz x0, 2f
    mov w0, #252                        ; 32 bit depth
    mov w1, w20
    mov w2, #1
    mov w3, #5
    mov w4, #2
    mov w5, w22
    mov w6, w23
    bl texture
    str x0, [x19, #8]
2:  ldp x9, x10, [x19]
    cmp x9, #0
    ccmp x10, #0, #4, ne
    cset w0, ne
    LEAVE

; function(x0 library, x1 name) -> +1
function:
    ENTER
    mov x19, x0
    mov x2, x1
    CLS x0, NSString
    MSG "stringWithUTF8String:"
    mov x2, x0
    mov x0, x19
    MSG "newFunctionWithName:"
    LEAVE

; pipeline(x0 library, x1 vertex function, x2 fragment function) -> +1 or 0: into pictures of the frame's formats
pipeline:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x23, x2
    CLS x0, MTLRenderPipelineDescriptor
    MSG "new"
    mov x21, x0
    mov x0, x19
    mov x1, x20
    bl function
    mov x22, x0
    mov x2, x0
    mov x0, x21
    MSG "setVertexFunction:"
    mov x0, x22
    bl _objc_release
    mov x0, x19
    mov x1, x23
    bl function
    mov x22, x0
    mov x2, x0
    mov x0, x21
    MSG "setFragmentFunction:"
    mov x0, x22
    bl _objc_release
    mov x0, x21
    MSG "colorAttachments"
    mov x2, #0
    MSG "objectAtIndexedSubscript:"
    ADR x9, _gfx_world_format           ; BGRA8, or as the world is drawn
    ldr w9, [x9]
    mov w2, #80
    cmp w9, #0
    csel w2, w9, w2, ne
    MSG "setPixelFormat:"
    mov x0, x21
    mov x2, #252
    MSG "setDepthAttachmentPixelFormat:"
    ADR x9, obj
    ldr x0, [x9, #O_DEV]
    mov x2, x21
    mov x3, #0
    MSG "newRenderPipelineStateWithDescriptor:error:"
    mov x22, x0
    mov x0, x21
    bl _objc_release
    mov x0, x22
    LEAVE

; kernel(x0 library, x1 name) -> +1 or 0
kernel:
    ENTER
    bl function
    mov x20, x0
    mov x2, x0
    ADR x9, obj
    ldr x0, [x9, #O_DEV]
    mov x3, #0
    MSG "newComputePipelineStateWithFunction:error:"
    mov x19, x0
    mov x0, x20
    bl _objc_release
    mov x0, x19
    LEAVE

; Lnumber(x0 name, d0 without it) -> d0 the environment's, within 0..32
Lnumber:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str d0, [sp, #16]
    bl _getenv
    ldr d0, [sp, #16]
    cbz x0, 1f
    bl _atof
    movi d1, #0
    fmaxnm d0, d0, d1
    mov w9, #32
    scvtf d1, w9
    fminnm d0, d0, d1
1:  ldp x29, x30, [sp], #32
    ret

; Lread(): how long the throat is and how wide its bend, once
Lread:
    ENTER 32
    ADR x24, dr
    ldr w9, [x24, #D_READ]
    cbnz w9, 1f
    mov w9, #1
    str w9, [x24, #D_READ]
    CSTR x0, "horizonWormholeThroat"    ; 8, or what /wormhole throat said (whcross.s)
    bl _cl_opt_i
    scvtf d0, w0
    mov w9, #100
    scvtf d1, w9
    fdiv d0, d0, d1
    CSTR x0, "MCASM_WORMHOLE_THROAT"
    bl Lnumber
    MOV64 x9, 0x3f847ae147ae147b        ; 0.01, the film's: no way at all, but not none
    fmov d1, x9
    fmaxnm d0, d0, d1
    fmov d1, #0.5
    fmul d0, d0, d1
    fcvt s0, d0
    str s0, [x24, #D_A]
    CSTR x0, "MCASM_WORMHOLE_LENSING"
    MOV64 x9, 0x3fa999999999999a        ; 0.05, the film's
    fmov d0, x9
    bl Lnumber
    MOV64 x9, 0x3ff6df5ad96a6a01        ; 1.42953: W = 1.42953 M
    fmov d1, x9
    fdiv d0, d0, d1
    fcvt s0, d0
    str s0, [x24, #D_M]
    mov w9, #1
    mov w10, #2
    stp w9, w10, [x24, #D_HALFFAR]
    CSTR x0, "MCASM_WORMHOLE_EXIT"      ; 0: the cube maps are always drawn from the centres
    fmov d0, #1.0
    bl Lnumber
    fcmp d0, #0.0
    cset w9, eq
    str w9, [x24, #D_NEAR]
1:  LEAVE

; Lmake(x0 MTLCommandBuffer) -> w0 1: pipelines, table and pictures are there. The shader is compiled the first time a portal is ready: a
; pause of its own
Lmake:
    ENTER 48
    mov x23, x0
    ADR x19, obj
    ADR x24, dr
    bl Lread
    ldr x9, [x19, #O_TABLE]
    cbnz x9, 2f
    add x0, x19, #O_DEV
    bl _gfx_handles
    CLS x0, NSString
    ADR x2, source
    MSG "stringWithUTF8String:"
    mov x2, x0
    ldr x0, [x19, #O_DEV]
    mov x3, #0
    mov x4, #0
    MSG "newLibraryWithSource:options:error:"
    cbz x0, 8f
    mov x20, x0
    CSTR x1, "mouth_vs"
    CSTR x2, "mouth_fs"
    bl pipeline
    str x0, [x19, #O_PIPE]
    mov x0, x20
    CSTR x1, "lens_vs"
    CSTR x2, "lens_fs"
    bl pipeline
    str x0, [x19, #O_LENS]
    mov x0, x20
    CSTR x1, "wormhole_table"
    bl kernel
    str x0, [x19, #O_ROWS]
    mov x0, x20
    CSTR x1, "wormhole_paths"
    bl kernel
    str x0, [x19, #O_TURNS]
    mov x0, x20
    bl _objc_release
    mov w0, #25                         ; R16Float
    mov w1, #2
    mov w2, #1
    mov w3, #3                          ; read and written
    mov w4, #2
    mov w5, #WT_PATH
    mov w6, #WT_ROWS
    bl texture
    str x0, [x19, #O_PATHS]
    ldp x9, x10, [x19, #O_LENS]         ; O_ROWS
    ldr x11, [x19, #O_PIPE]
    ldp x12, x13, [x19, #O_TURNS]       ; O_PATHS
    cmp x9, #0
    ccmp x10, #0, #4, ne
    ccmp x11, #0, #4, ne
    ccmp x12, #0, #4, ne
    ccmp x13, #0, #4, ne
    b.eq 8f
    ldr x0, [x19, #O_DEV]
    MOV32 x2, WT_FLOATS*4
    mov x3, #32                         ; the GPU's own
    MSG "newBufferWithLength:options:"
    str x0, [x19, #O_TABLE]
    cbz x0, 8f
    mov x0, x23                         ; it is filled once, in this frame
    MSG "computeCommandEncoder"
    cbz x0, 8f
    mov x20, x0
    ldr x2, [x19, #O_ROWS]
    MSG "setComputePipelineState:"
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    fmov s0, #1.0
    ldp s1, s2, [x24, #D_A]
    stp s0, s1, [sp, #WG_RHO]
    str s2, [sp, #WG_M]
    mov x0, x20
    mov x2, sp
    mov x3, #WG_SIZE
    mov x4, #0
    MSG "setBytes:length:atIndex:"
    mov x0, x20
    ldr x2, [x19, #O_TABLE]
    mov x3, #0
    mov x4, #1
    MSG "setBuffer:offset:atIndex:"
    mov x9, #WT_ROWS
    mov x10, #1
    stp x9, x10, [sp]
    mov x9, #16
    stp x10, x9, [sp, #16]
    stp x10, x10, [sp, #32]
    mov x0, x20
    mov x2, sp
    add x3, sp, #24
    MSG "dispatchThreads:threadsPerThreadgroup:"
    mov x0, x20
    MSG "endEncoding"
2:  add x0, x19, #O_CUBE
    mov w1, #5
    mov w2, #WH_MIPS
    mov w3, #WH_FACE
    mov w4, #WH_FACE
    bl pictures
    cbz w0, 8f
    ldr s0, [x24, #D_M]
    fcmp s0, #0.0
    b.eq 3f
    add x0, x19, #O_OWN
    mov w1, #5
    mov w2, #WH_MIPS
    mov w3, #WH_FACE
    mov w4, #WH_FACE
    bl pictures
    cbz w0, 8f
3:  mov w0, #1
    LEAVE
8:  ADR x9, on                          ; not on this machine: from now on it is off
    mov w10, #1
    str w10, [x9]
    CSTR x0, "wormhole: no pipeline or no memory, switched off\n"
    bl _printf
    mov w0, #0
    LEAVE

; Lsky(x0 FP*): the light, the colours and the fog over there into `sky`
Lsky:
    ENTER SI_SIZE
    ADR x19, ws
    mov x0, sp
    mov x1, #SI_SIZE
    bl _bzero
    ldp q0, q1, [x19, #W_BC]
    stp q0, q1, [sp, #SI_BIOMESKY]
    ldr q0, [x19, #W_BC+32]
    str q0, [sp, #SI_WATERFOG]
    ADR x9, _lvl_main
    ldr x10, [x9, #LVL_DAYTIME]
    str x10, [sp, #SI_TIME]
    ldr x10, [x19, #W_FAR+8]
    str x10, [sp, #SI_CAMY]
    ldr w10, [x19, #W_DEST]
    ldr w11, [x19, #W_REACH]            ; the fog hides where the meshes end
    cmp w11, #2
    mov w12, #2
    csel w11, w11, w12, hi
    stp w10, w11, [sp, #SI_DIM]
    ldr w10, [x19, #W_MINY]
    str w10, [sp, #SI_MINY]
    mov w10, #-2                        ; no effects
    stp w10, w10, [sp, #SI_BLIND]
    fmov s0, #-1.0
    str s0, [sp, #SI_DARK]
    CSTR x0, "renderClouds"             ; "false" is the first of its names
    bl _cl_opt_i
    cmp w0, #0
    cset w10, eq
    str w10, [sp, #SI_NOCLOUDS]
    CSTR x0, "cloudRange"
    bl _cl_opt_i
    str w0, [sp, #SI_CLOUDRANGE]
    ldr w10, [x19, #W_CARD]
    str w10, [sp, #SI_CARDINAL]
    CSTR x0, "gamma"
    bl _cl_opt_d
    fcvt s0, d0
    str s0, [sp, #SI_GAMMA]
    mov x0, sp
    ADR x1, sky
    bl _sky_eval
    LEAVE

; Lwhere(x0 out f64[3]) -> s0: centre and radius of the mouth here. Leaf
Lwhere:
    ADR x9, ws
    ldp d0, d1, [x9, #W_CENTRE]
    ldr d2, [x9, #W_CENTRE+16]
    ldr s3, [x9, #W_RHO]
.ifdef HARNESS                          ; MCASM_WORMHOLE_AT="x y z radius", for pictures
    ADR x10, place
    ldr w11, [x10, #32]
    cmp w11, #2
    b.ne 1f
    ldp d0, d1, [x10]
    ldp d2, d3, [x10, #16]
    fcvt s3, d3
1:
.endif
    stp d0, d1, [x0]
    str d2, [x0, #16]
    fmov s0, s3
    ret
.ifdef HARNESS
Lbyhand:
    ENTER 16
    ADR x19, place
    ldr w9, [x19, #32]
    cbnz w9, 9f
    mov w9, #1
    str w9, [x19, #32]
    CSTR x0, "MCASM_WORMHOLE_AT"
    bl _getenv
    cbz x0, 9f
    mov w20, #0
1:  mov x1, sp
    bl _strtod
    str d0, [x19, w20, uxtw #3]
    ldr x0, [sp]
    add w20, w20, #1
    cmp w20, #4
    b.lo 1b
    mov w9, #2
    str w9, [x19, #32]
9:  LEAVE
.endif

; What a face of a cube map takes: uniforms of gfx.s, then
.set P_PLANES, UNI                      ; f32[24]
.set P_BOX, UNI+96                      ; f32[8]
.set P_CENTRE, UNI+128                  ; f64[3]
.set P_NSEEN, UNI+152
.set P_NWET, UNI+156
.set P_CLOUD, UNI+160                    ; CD_SIZE
.set P_CDP, UNI+160+CD_SIZE              ; P_CLOUD or 0
.set P_FAR, UNI+168+CD_SIZE              ; u32 the far side has distant terrain
.set P_HALF, UNI+172+CD_SIZE             ; u32 which six of O_LIGHT
.set P_AT, UNI+176+CD_SIZE               ; f32[4]* D_AT, D_ATFAR or D_ATNEW
.set P_SIZE, UNI+192+CD_SIZE
; Lbox(x0 P*, s0, s1, s2 its least corner, s3, s4 how wide and how high) -> w0 0: it cannot be seen. Keeps s0..s2 in P_BOX
Lbox:
    fadd s5, s0, s3
    fadd s6, s1, s4
    fadd s7, s2, s3
    add x1, x0, #P_BOX
    stp s0, s1, [x1]
    str s2, [x1, #8]
    add x2, x1, #16
    stp s5, s6, [x2]
    str s7, [x2, #8]
    add x0, x0, #P_PLANES
    b _frustum_box

; Lnear(x0 P*, w1 chunks): so far around P_CENTRE, in the level in place, the meshes one face shows, into `seen` and `wet`. The frame's own list
; has only what his eyes see
Lnear:
    ENTER
    mov x19, x0
    mov w28, w1
    ldr d0, [x19, #P_CENTRE]
    ldr d1, [x19, #P_CENTRE+16]
    fcvtms w20, d0
    fcvtms w21, d1
    asr w20, w20, #4
    asr w21, w21, #4
    mov w24, #0                         ; how many
    mov w25, #0
    neg w22, w28
1:  neg w23, w28
2:  mul w9, w22, w22
    madd w9, w23, w23, w9
    mul w10, w28, w28
    cmp w9, w10
    b.hi 7f
    add w0, w20, w22
    add w1, w21, w23
    bl _world_get_chunk
    cbz x0, 7f
    mov x26, x0
    add w9, w20, w22
    add w10, w21, w23
    lsl w9, w9, #4
    lsl w10, w10, #4
    scvtf d0, w9
    scvtf d2, w10
    mov w9, #MIN_Y
    scvtf d1, w9
    add x9, x19, #P_CENTRE
    ldp d3, d4, [x9]
    ldr d5, [x9, #16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fcvt s8, d0
    fcvt s9, d1
    fcvt s10, d2
    fmov s0, s8
    fmov s1, s9
    fmov s2, s10
    fmov s3, #16.0
    FS s4, 0x43c00000                   ; 384
    mov x0, x19
    bl Lbox
    cbz w0, 7f
    add x26, x26, #CH_MESH
    mov w27, #NSECT
3:  ldr w9, [x26, #MH_OQUADS]
    ldr w10, [x26, #MH_TQUADS]
    orr w9, w9, w10
    cbz w9, 5f
    fmov s0, s8
    fmov s1, s9
    fmov s2, s10
    fmov s3, #16.0
    fmov s4, s3
    mov x0, x19
    bl Lbox
    cbz w0, 5f
    ldr w9, [x26, #MH_OQUADS]
    ldr x10, [x26, #MH_OBUF]
    cmp w9, #0
    ccmp x10, #0, #4, ne
    mov w11, #MAXD
    ccmp w24, w11, #2, ne
    b.hs 4f
    ADR x11, seen
    add x11, x11, x24, lsl #5           ; DR_SIZE
    stp s8, s9, [x11, #DR_X]
    str s10, [x11, #DR_Z]
    str w9, [x11, #DR_QUADS]
    str x10, [x11, #DR_BUF]
    add w24, w24, #1
4:  ldr w9, [x26, #MH_TQUADS]
    ldr x10, [x26, #MH_TBUF]
    cmp w9, #0
    ccmp x10, #0, #4, ne
    mov w11, #MAXD
    ccmp w25, w11, #2, ne
    b.hs 5f
    ADR x11, wet
    add x11, x11, x25, lsl #5
    stp s8, s9, [x11, #DR_X]
    str s10, [x11, #DR_Z]
    str w9, [x11, #DR_QUADS]
    str x10, [x11, #DR_BUF]
    add w25, w25, #1
5:  fmov s0, #16.0
    fadd s9, s9, s0
    add x26, x26, #MH_SIZE
    subs w27, w27, #1
    b.ne 3b
7:  add w23, w23, #1
    cmp w23, w28
    b.le 2b
    add w22, w22, #1
    cmp w22, w28
    b.le 1b
    str w24, [x19, #P_NSEEN]
    str w25, [x19, #P_NWET]
    LEAVE

; Lbeside(x0 f64 out[3], x1 u64 mask[64]) -> w0 1: _lod_beside_fn. The far side is the overworld and is looked at from its mouth
Lbeside:
    ENTER
    mov x20, x1
    ADR x19, ws
    ldr w9, [x19, #W_STATE]
    ldr w10, [x19, #W_KNOWN]
    cmp w9, #0
    ccmp w10, #0, #4, ne
    b.eq 8f
    ldr w9, [x19, #W_DEST]
    cbnz w9, 8f
    ldp d0, d1, [x19, #W_FAR]
    ldr d2, [x19, #W_FAR+16]
    stp d0, d1, [x0]
    str d2, [x0, #16]
    fcvtms w21, d0
    fcvtms w22, d2
    mov w0, #0
    bl _dim_enter
    tbnz w0, #31, 8f
    mov w23, w0
    mov x0, x20
    asr w1, w21, #4
    asr w2, w22, #4
    bl _stream_meshed
    mov w0, w23
    bl _dim_enter
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; Lmore(x0 encoder): _gfx_more_fn of the own side's faces, and of the far one's where that has distant terrain
Lmore:
    mov w2, #0
    b 1f
Lmore_own:
    mov w2, #1
1:  ADR x1, ownfp
.ifndef HARNESS
    b _lod_face
.else
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x2, [sp, #16]
    bl _lod_face
    ldr x2, [sp, #16]
    ADR x9, _drawn+32
    sub x9, x9, x2, lsl #4
    ldr w10, [x9, #8]
    add w10, w10, w0
    str w10, [x9, #8]
    ldp x29, x30, [sp], #32
    ret
.comm _drawn, 48, 3                     ; lod.s
; TOLD at: the sections Lnear has found, and the level it looked in
.macro TOLD at
    ADR x9, _dim_place
    ldr w9, [x9]
    mov w10, #1
    lsl w10, w10, w9
    ADR x11, _drawn+\at
    ldp w12, w13, [x11]
    orr w12, w12, w10
    ldr w9, [sp, #P_NSEEN]
    ldr w10, [sp, #P_NWET]
    add w13, w13, w9
    add w13, w13, w10
    stp w12, w13, [x11]
.endm
.endif

; Lface(x0 MTLCommandBuffer, x1 FP*, w2 1 the own side, 0 the far one, w3 1: into O_SPARE): the next face of that cube map, colour and depth
Lface:
    ENTER P_SIZE
    mov x20, x0
    mov x21, x1
    mov w28, w2
    mov w26, w3
    ADR x19, ws
    ADR x22, obj
    mov x0, sp
    mov x1, #UNI
    bl _bzero
    ADR x9, dr
    add x10, x9, #D_AT
    add x11, x9, #D_ATFAR
    ldp w12, w13, [x9, #D_HALF]         ; D_HALFFAR
    cmp w28, #0
    csel x10, x10, x11, ne
    csel w12, w12, w13, ne
    add x11, x9, #D_ATNEW
    ldr w13, [x9, #D_HALFNEW]
    cmp w26, #0
    csel x10, x11, x10, ne
    csel w12, w13, w12, ne
    str x10, [sp, #P_AT]
    str w12, [sp, #P_HALF]
    str w26, [sp, #P_NSEEN]
    cbnz w28, 1f
    bl Lsky
    ADR x23, sky
    mov w0, #0
    ldr w9, [x19, #W_DEST]
    cbnz w9, 11f
    mov x0, x23
    bl _lod_beside
11: str w0, [sp, #P_FAR]
    ldr w9, [x21, #FP_TIME]
    str w9, [sp, #FP_TIME]
    ldr q0, [x23, #SK_FOG]
    str q0, [sp, #FP_FOG]
    ldr q0, [x23, #SK_COLOR]
    fmov s1, #1.0
    mov v0.s[3], v1.s[0]
    str q0, [sp, #FP_SKYTOP]
    add x26, x19, #W_FACES              ; W_FACE
    add x27, x22, #O_CUBE
    b 2f
1:  ldr x23, [x21, #FP_SKY]
    mov x0, sp
    mov x1, x21
    mov x2, #FP_CAMX
    bl _memcpy
    ADR x26, dr                         ; D_FACES, D_FACE
    add x27, x22, #O_OWN
2:  ldr w9, [sp, #P_NSEEN]
    cbz w9, 21f
    ADR x26, dr
    add x26, x26, #D_NEWFACES           ; D_NEWFACE
    add x27, x22, #O_SPARE
21: add x0, sp, #P_CENTRE
    bl Lwhere
    cbnz w28, 22f
    ldp d1, d2, [x19, #W_FAR]
    ldr d3, [x19, #W_FAR+16]
    add x9, sp, #P_CENTRE
    stp d1, d2, [x9]
    str d3, [x9, #16]
22: FS s1, 0x3f13a764                   ; nearer than radius / sqrt 3 in any direction is within the mouth
    fmul s1, s0, s1
    ldr x10, [sp, #P_AT]
    ldp w9, w11, [x26]
    ldr w12, [sp, #P_NSEEN]
    orr w9, w9, w12
    cbnz w9, 23f
    stp xzr, xzr, [x10]                 ; the first ones are drawn from the centre
    str s1, [x10, #12]
23: ldr q2, [x10]                       ; from there
    fmul v3.4s, v2.4s, v0.s[0]
    fcvtl v4.2d, v3.2s
    fcvtl2 v5.2d, v3.4s
    add x9, sp, #P_CENTRE
    ldr q6, [x9]
    ldr d7, [x9, #16]
    fadd v6.2d, v6.2d, v4.2d
    fadd d7, d7, d5
    str q6, [x9]
    str d7, [x9, #16]
    mov s0, v2.s[3]
    FS s1, 0x47000000                   ; 32768: distant terrain reaches 1000 chunks
    ldr w0, [x26, #4]
    mov x1, sp
    bl _whg_face
    add x0, sp, #U_SKY
    mov x1, x23
    mov x2, #SK_GPU
    bl _memcpy
    mov w24, #0                         ; sun, moon and stars, turned and seen from there
3:  add x0, sp, #U_SKY+SK_SUNVP
    add x0, x0, x24, lsl #6
    mov x1, sp
    add x2, x23, #SK_TURN
    add x2, x2, x24, lsl #6
    bl _mat_mul
    add w24, w24, #1
    cmp w24, #3
    b.lo 3b
    add x0, sp, #P_PLANES               ; what this face sees
    mov x1, sp
    bl _frustum_extract
    cbnz w28, 4f
    ldr w0, [x19, #W_DEST]
    bl _dim_enter
    mov w25, w0
    tbnz w0, #31, 9f                    ; it is gone with a change of dimension: the picture stays as it is
    bl _stream_reach
    str w0, [x19, #W_REACH]             ; for the next one's fog
    add w1, w1, #2
    mov x0, sp
    bl Lnear
.ifdef HARNESS
    TOLD 32
.endif
    mov w0, w25
    bl _dim_enter
    b 5f
4:  mov x0, sp
    mov w1, #WH_OWN
    bl Lnear
.ifdef HARNESS
    TOLD 16
.endif
5:  ADR x9, _hr_on                      ; rthw.s: the light of this side
    ldr w9, [x9]
    cbz w9, 51f
    mov x0, x20
    mov x1, x21
    mov x2, x23
    add x3, sp, #P_CENTRE
    mov w4, w28
    GOT x16, _hr_side
    blr x16
    ldr x0, [x22, #O_LIGHT]
    cbnz x0, 50f
    ldr x0, [x22, #O_DEV]
    mov x2, #WL_SIZE
    mov x3, #0
    MSG "newBufferWithLength:options:"
    str x0, [x22, #O_LIGHT]
    cbz x0, 51f
    MSG "gpuAddress"
    str x0, [x22, #O_LIGHTAT]
50: GOT x16, _hr_airs                   ; that of this side now
    blr x16
    mov x1, x0
    ldr w9, [sp, #P_HALF]
    mov w10, #6
    ldr w2, [x26, #4]
    madd w2, w9, w10, w2
    lsl w2, w2, #2
    mov x0, x20
    bl Llight
51: CLS x0, MTLRenderPassDescriptor
    MSG "renderPassDescriptor"
    mov x24, x0
    MSG "colorAttachments"
    mov x2, #0
    MSG "objectAtIndexedSubscript:"
    mov x25, x0
    ldr x2, [x27]
    MSG "setTexture:"
    mov x0, x25
    ldr w2, [x26, #4]
    MSG "setSlice:"
    mov x0, x25
    mov x2, #2                          ; clear
    MSG "setLoadAction:"
    mov x0, x25
    mov x2, #1
    MSG "setStoreAction:"
    ldr q0, [x23, #SK_CLEAR]
    fcvtl2 v2.2d, v0.4s
    fcvtl v0.2d, v0.2s
    mov d1, v0.d[1]
    fmov d3, #1.0
    mov x0, x25
    MSG "setClearColor:"
    mov x0, x24
    MSG "depthAttachment"
    mov x25, x0
    ldr x2, [x27, #8]
    MSG "setTexture:"
    mov x0, x25
    ldr w2, [x26, #4]
    MSG "setSlice:"
    mov x0, x25
    mov x2, #2
    MSG "setLoadAction:"
    mov x0, x25
    mov x2, #1
    MSG "setStoreAction:"
    mov x0, x25
    movi d0, #0
    MSG "setClearDepth:"
    mov x0, x20
    mov x2, x24
    MSG "renderCommandEncoderWithDescriptor:"
    cbz x0, 9f
    mov x24, x0
    mov x1, sp
    ADR x2, seen
    ldr w3, [sp, #P_NSEEN]
    ldr w6, [sp, #P_NWET]
    mov x4, x23
    ADR x5, wet
    mov x7, #0
    str xzr, [sp, #P_CDP]
    cbz w28, 55f
    ldr x9, [x21, #FP_CLOUD]
    cbz x9, 6f
    add x7, sp, #P_CLOUD                ; his own clouds, from the mouth
    str x7, [sp, #P_CDP]
    ldp q0, q1, [x9]
    ldp q2, q3, [x9, #32]
    ldp q4, q5, [x9, #64]
    ldr q6, [x9, #96]
    add x10, sp, #P_CENTRE
    ldp d16, d17, [x10]
    ldr d18, [x10, #16]
    ldp d19, d20, [x21, #FP_CAMX]
    ldr d21, [x21, #FP_CAMZ]
    fsub d16, d19, d16
    fsub d17, d20, d17
    fsub d18, d21, d18
    fcvt s16, d16
    fcvt s17, d17
    fcvt s18, d18
    movi v7.4s, #0
    mov v7.s[0], v16.s[0]
    mov v7.s[1], v17.s[0]
    mov v7.s[2], v18.s[0]
    fadd v0.4s, v0.4s, v7.4s
    stp q0, q1, [x7]
    stp q2, q3, [x7, #32]
    stp q4, q5, [x7, #64]
    str q6, [x7, #96]
.if CD_SIZE != 112
    .error "CD_SIZE"
.endif
    b 6f
55: ldr w9, [x23, #SK_DRAW]             ; those over there
    tst w9, #DRAW_CLOUDS
    b.eq 7f
    bl _clouds_other
    CSTR x0, "renderClouds"
    bl _cl_opt_i
    cmp w0, #1                          ; "fast"
    cset w25, eq
    CSTR x0, "cloudRange"
    bl _cl_opt_i
    mov w3, w0
    mov w2, w25
    ADR x0, ownfp
    add x9, sp, #P_CENTRE
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    add x9, x0, #FP_CAMX
    stp d0, d1, [x9]
    str d2, [x9, #16]
    mov x1, x23
    ADR x9, _lvl_main
    ldr x4, [x9, #LVL_TIME]
    movi v0.2s, #0
    bl _clouds_frame
    add x7, sp, #P_CLOUD
    str x7, [sp, #P_CDP]
    ldp q0, q1, [x0]
    ldp q2, q3, [x0, #32]
    ldp q4, q5, [x0, #64]
    ldr q6, [x0, #96]
    stp q0, q1, [x7]
    stp q2, q3, [x7, #32]
    stp q4, q5, [x7, #64]
    str q6, [x7, #96]
    bl _clouds_other
    mov x0, x24
    mov x1, sp
    ADR x2, seen
    ldr w3, [sp, #P_NSEEN]
    ldr w6, [sp, #P_NWET]
    mov x4, x23
    ADR x5, wet
    ldr x7, [sp, #P_CDP]
    b 7f
6:  cbz w28, 7f
    ADR x0, ownfp                       ; the frame's, seen from the mouth
    mov x1, x21
    mov x2, #FP_SIZE
    bl _memcpy
    ADR x0, ownfp
    ldp q0, q1, [sp]
    ldp q2, q3, [sp, #32]
    stp q0, q1, [x0, #FP_VIEWPROJ]
    stp q2, q3, [x0, #FP_VIEWPROJ+32]
    add x9, sp, #P_CENTRE
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    add x9, x0, #FP_CAMX
    stp d0, d1, [x9]
    str d2, [x9, #16]
    ADR x9, Lmore_own
    ADR x10, _gfx_more_fn
    str x9, [x10]
    mov x0, x24                         ; what this file has put into registers for the call
    mov x1, sp
    ADR x2, seen
    ldr w3, [sp, #P_NSEEN]
    ldr w6, [sp, #P_NWET]
    mov x4, x23
    ADR x5, wet
    ldr x7, [sp, #P_CDP]
7:  cbnz w28, 71f
    ldr w9, [sp, #P_FAR]
    cbz w9, 71f
    ADR x9, ownfp                       ; what _lod_face asks for
    ldp q0, q1, [sp]
    ldp q2, q3, [sp, #32]
    stp q0, q1, [x9, #FP_VIEWPROJ]
    stp q2, q3, [x9, #FP_VIEWPROJ+32]
    ldr q0, [sp, #FP_FOG]
    str q0, [x9, #FP_FOG]
    str x4, [x9, #FP_SKY]
    add x10, sp, #P_CENTRE
    ldp d0, d1, [x10]
    ldr d2, [x10, #16]
    add x10, x9, #FP_CAMX
    stp d0, d1, [x10]
    str d2, [x10, #16]
    ADR x9, Lmore
    ADR x10, _gfx_more_fn
    str x9, [x10]
71: bl _gfx_terrain
    ADR x9, _hr_on
    ldr w9, [x9]
    cbz w9, 72f
    mov x0, #0                          ; the frame's again
    GOT x16, _hr_side
    blr x16
72:
    ADR x10, _gfx_more_fn
    str xzr, [x10]
    mov x0, x24
    MSG "endEncoding"
    ldp w9, w10, [x26]
    add w10, w10, #1
    cmp w10, #6
    csel w10, wzr, w10, eq
    cmp w9, #6
    cinc w9, w9, lo
    stp w9, w10, [x26]
    cmp w9, #6
    b.lo 9f
    mov x0, x20                         ; the smaller ones: near the rim a pixel takes in much
    MSG "blitCommandEncoder"
    mov x24, x0
    ldr x2, [x27]
    MSG "generateMipmapsForTexture:"
    mov x0, x24
    MSG "endEncoding"
9:  LEAVE

; ---- close to an end. d radii before it a ray at the small angle t to the axis comes out d t beside n and (1 + d) t from the axis: all of them as if
; from one place on the axis, 1 / (1 + d) of the radius from the centre. In the end that is the ball's surface at n, where his eyes are then, far
; away it is the centre. A cube map from there sees what they see, and what is near in its own size. So close to an end the maps are drawn from
; there, that of the side he is at and that of the side he comes out on. The place goes with him, for nothing to jump
; RAMP s, from, per: 1 below from, 0 from from + 1 / per on
.macro RAMP s, from, per
    FS s16, \from
    FS s17, \per
    fsub \s, \s, s16
    fmul \s, \s, s17
    movi d16, #0
    fmaxnm \s, \s, s16
    fmov s17, #1.0
    fminnm \s, \s, s17
    fmov s16, #3.0
    fsub s16, s16, \s
    fsub s16, s16, \s
    fmul s16, s16, \s
    fmul s16, s16, \s
    fsub \s, s17, s16
.endm
; Lwant(x0 FP*, w1 1 the own side, 0 the far one) -> q0: from where, as D_AT
Lwant:
    ENTER 32
    mov x20, x0
    mov w21, w1
    ADR x19, ws
    ADR x22, dr
    mov x0, sp
    bl Lwhere
    fmov s8, s0
    ldr s9, [x22, #D_A]
    ADR x9, _wh_in
    ldr w9, [x9]
    cbz w9, 1f
    ADR x9, _wh_at
    ldr q1, [x9]
    movi d11, #0
    b 2f
1:  ldp d1, d2, [sp]
    ldr d3, [sp, #16]
    ldp d4, d5, [x20, #FP_CAMX]
    ldr d6, [x20, #FP_CAMZ]
    fsub d1, d4, d1
    fsub d2, d5, d2
    fsub d3, d6, d3
    fcvt s1, d1
    fcvt s2, d2
    fcvt s3, d3
    mov v1.s[1], v2.s[0]
    mov v1.s[2], v3.s[0]
    mov v1.s[3], wzr
    fmul v2.4s, v1.4s, v1.4s
    faddp v2.4s, v2.4s, v2.4s
    faddp s2, v2.2s
    fsqrt s2, s2
    FS s3, 0x3a83126f                   ; 0.001, in a boat
    fmaxnm s2, s2, s3
    fdiv s3, s2, s8
    fmov s4, #1.0
    fsub s11, s3, s4                    ; how far out he is
    dup v2.4s, v2.s[0]
    fdiv v1.4s, v1.4s, v2.4s
2:  mov v1.s[3], wzr
    ldr s10, [x22, #D_SOON]             ; l
    fadd s0, s9, s10
    fsub s2, s9, s10
    cmp w21, #0
    fcsel s0, s2, s0, ne                ; radii to that end
    fmov s12, #1.0
    movi d5, #0
    fmaxnm s5, s0, s5
    fadd s12, s12, s5
    RAMP s0, 0x40400000, 0x3f000000     ; 3 to 5: farther off it does not show
    RAMP s11, 0x3dcccccd, 0x3f8e38e4    ; 0.1 to 1
    fmul s0, s0, s11
    fdiv s0, s0, s12
    cbnz w21, 3f
    ldp q2, q3, [x19, #W_M]
    ldr q4, [x19, #W_M+32]
    fmul v5.4s, v2.4s, v1.s[0]
    fmla v5.4s, v3.4s, v1.s[1]
    fmla v5.4s, v4.4s, v1.s[2]
    mov v1.16b, v5.16b
3:  fmov s2, #1.0
    fsub s2, s2, s0
    FS s3, 0x3f13a764
    fmul s2, s2, s3
    fmul s2, s2, s8
    FS s3, 0x3d4ccccd                   ; the frame's own near plane
    fmaxnm s2, s2, s3
    fmul v0.4s, v1.4s, v0.s[0]
    mov v0.s[3], v2.s[0]
    LEAVE

; Lmove(x0 MTLCommandBuffer, x1 FP*) -> w0 1: a face of one of the two cube maps was drawn from another place than its last ones. When there are
; six they are the map
Lmove:
    ENTER 32
    mov x20, x0
    mov x21, x1
    ADR x19, ws
    ADR x22, dr
    ADR x23, obj
    ldr w9, [x22, #D_NEAR]
    cbnz w9, 8f
    ldr s0, [x22, #D_A]
    fneg s4, s0
    fmov s1, s0
    ADR x9, _wh_in
    ldr w9, [x9]
    cbz w9, 11f
    ADR x9, _wh_at
    ldr s1, [x9, #12]
11: ldr s2, [x22, #D_WAS]
    str s1, [x22, #D_WAS]
    fsub s2, s1, s2
    mov w9, #WH_AHEAD
    ucvtf s3, w9
    fmadd s1, s2, s3, s1
    fminnm s1, s1, s0
    fmaxnm s1, s1, s4
    str s1, [x22, #D_SOON]
    ldr s0, [x22, #D_M]
    fcmp s0, #0.0
    b.eq 8f
    ldr w9, [x19, #W_SHOWN]
    ldr w10, [x19, #W_FACES]
    ldr w11, [x22, #D_FACES]
    cmp w9, #2
    ccmp w10, #6, #0, eq
    ccmp w11, #6, #0, eq
    b.ne 8f
    ldr w9, [x22, #D_NEWFACES]
    cbnz w9, 3f
    mov w24, #1
    FS s8, 0x39d1b717                   ; 0.02 radii, squared
    mov w25, #-1
1:  mov x0, x21
    mov w1, w24
    bl Lwant
    add x9, x22, #D_AT
    add x10, x22, #D_ATFAR
    cmp w24, #0
    csel x9, x9, x10, ne
    ldr q1, [x9]
    fsub v1.4s, v0.4s, v1.4s
    mov v1.s[3], wzr
    fmul v1.4s, v1.4s, v1.4s
    faddp v1.4s, v1.4s, v1.4s
    faddp s1, v1.2s
    fcmp s1, s8
    b.le 2f
    b.vs 2f
    fmov s8, s1                         ; the one that is farther off
    mov w25, w24
    str q0, [x22, #D_ATNEW]
2:  subs w24, w24, #1
    b.eq 1b
    tbnz w25, #31, 9f
    str w25, [x22, #D_NEWSIDE]
    add x0, x23, #O_SPARE
    mov w1, #5
    mov w2, #WH_MIPS
    mov w3, #WH_FACE
    mov w4, #WH_FACE
    bl pictures
    cbz w0, 9f                          ; no memory
3:  mov x0, x20
    mov x1, x21
    ldr w2, [x22, #D_NEWSIDE]
    mov w3, #1
    bl Lface
    ldr w9, [x22, #D_NEWFACES]
    cmp w9, #6
    b.lo 7f
    stp wzr, wzr, [x22, #D_NEWFACES]
    ldr w9, [x22, #D_NEWSIDE]
    cmp w9, #0
    add x10, x23, #O_OWN
    add x11, x23, #O_CUBE
    csel x10, x10, x11, ne
    add x11, x22, #D_AT
    add x12, x22, #D_ATFAR
    csel x11, x11, x12, ne
    add x12, x22, #D_HALF
    add x13, x22, #D_HALFFAR
    csel x12, x12, x13, ne
    ldr q0, [x10]
    ldur q1, [x23, #O_SPARE]
    str q1, [x10]
    stur q0, [x23, #O_SPARE]
    ldr q0, [x22, #D_ATNEW]
    str q0, [x11]
    ldr w9, [x12]
    ldr w10, [x22, #D_HALFNEW]
    str w10, [x12]
    str w9, [x22, #D_HALFNEW]
7:  mov w0, #1
    LEAVE
8:  stp wzr, wzr, [x22, #D_NEWFACES]
9:  mov w0, #0
    LEAVE

; Lmouth(x0 FP*) -> w0 1: a mouth is to be seen in this frame, and `mouth` says where and how
Lmouth:
    ENTER 32
    mov x21, x0
    ADR x19, ws
    ADR x20, dr
    ldr w9, [x19, #W_HOME]
    ADR x10, _dim_player
    ldr w10, [x10]
    cmp w9, w10
    b.ne 8f
    ldr w10, [x19, #W_SHOWN]            ; 2 while the portal is hidden
    cmp w10, #2
    b.ne 8f
    ldr x10, [x21, #FP_DRAWS]           ; the title has none. In a world the list can be empty: all he sees is the sky and the mouth
    cbz x10, 8f
    ldr s8, [x20, #D_M]
    ldr w10, [x19, #W_FACES]
    ldr w11, [x20, #D_FACES]
    mov w12, #6
    fcmp s8, #0.0
    csel w11, w11, w12, ne
    cmp w10, #6
    ccmp w11, #6, #0, eq
    b.ne 8f
    ADR x22, mouth
    mov x0, x22
    mov x1, #WM_SIZE
    bl _bzero
    mov x0, sp
    bl Lwhere
    fmov s9, s0
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    ldp d3, d4, [x21, #FP_CAMX]
    ldr d5, [x21, #FP_CAMZ]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d3, d0, d0
    fmadd d3, d1, d1, d3
    fmadd d3, d2, d2, d3
    fsqrt d3, d3
    fcvt s3, d3
    ADR x9, _wh_in                      ; who is within is somewhere in the throat
    ldr w9, [x9]
    cbz w9, 1f
    ADR x9, _wh_at
    ldr q3, [x9]
    str q3, [x22, #WM_AT]
1:
    fcvt s0, d0
    fcvt s1, d1
    fcvt s2, d2
    ldr w9, [x20, #D_COMES]
    cmp w9, #WH_COMES
    cinc w9, w9, lo
    str w9, [x20, #D_COMES]
    ucvtf s3, w9
    mov w10, #WH_COMES
    ucvtf s4, w10
    fdiv s3, s3, s4
    stp s0, s1, [x22, #WM_CENTRE]
    stp s2, s3, [x22, #WM_CENTRE+8]
    ldp q0, q1, [x21, #FP_VIEWPROJ]
    ldp q2, q3, [x21, #FP_VIEWPROJ+32]
    stp q0, q1, [x22, #WM_VIEWPROJ]
    stp q2, q3, [x22, #WM_VIEWPROJ+32]
    add x0, x22, #WM_INVVP
    add x1, x21, #FP_VIEWPROJ           ; FP_INVVP is not kept up
    bl _mat_inverse
    ldr s0, [x20, #D_A]
    stp s9, s0, [x22, #WM_GEO+WG_RHO]   ; WG_A
    ; Walking sways the camera a little off his eyes. In the throat that is a little of l and of n too; of n less and less towards the middle, so
    ; that it is nothing where one side's axes change for the other's
    ldr q1, [x22, #WM_INVVP+32]
    dup v2.4s, v1.s[3]
    fdiv v1.4s, v1.4s, v2.4s
    dup v2.4s, v9.s[0]
    fdiv v1.4s, v1.4s, v2.4s            ; in radii
    ADR x9, _wh_in
    ldr w9, [x9]
    cbnz w9, 3f
    ; and one still outside may have it in the ball already: a little way into the throat
    ldr q3, [x22, #WM_CENTRE]
    fdiv v3.4s, v3.4s, v2.4s
    fsub v1.4s, v1.4s, v3.4s
    mov v1.s[3], wzr
    fmul v4.4s, v1.4s, v1.4s
    faddp v4.4s, v4.4s, v4.4s
    faddp s4, v4.2s
    fsqrt s4, s4
    fmov s5, #1.0
    fsub s6, s4, s5                     ; how far within, below 0
    fcmp s6, #0.0
    b.ge 2f
    FS s7, 0xbd4ccccd                   ; -0.05: further in is who does not go through it, in a boat
    fmaxnm s6, s6, s7
    fadd s6, s6, s0
    fneg s16, s0
    fmaxnm s6, s6, s16
    dup v4.4s, v4.s[0]
    fdiv v1.4s, v1.4s, v4.4s
    mov v1.s[3], v6.s[0]
    str q1, [x22, #WM_AT]
    b 2f
3:
    ldr q3, [x22, #WM_AT]
    fmul v4.4s, v1.4s, v3.4s
    faddp v5.4s, v4.4s, v4.4s
    mov s16, v4.s[2]
    fadd s5, s5, s16
    mov s6, v3.s[3]
    fadd s7, s6, s5
    fneg s16, s0
    fmaxnm s7, s7, s16                  ; more than a: already out of this end (wh_dist)
    fabs s6, s6
    fdiv s6, s6, s0
    fmls v1.4s, v3.4s, v5.s[0]          ; what is across n
    fmla v3.4s, v1.4s, v6.s[0]
    mov v3.s[3], wzr
    fmul v4.4s, v3.4s, v3.4s
    faddp v4.4s, v4.4s, v4.4s
    faddp s4, v4.2s
    fsqrt s4, s4
    dup v4.4s, v4.s[0]
    fdiv v3.4s, v3.4s, v4.4s
    mov v3.s[3], v7.s[0]
    str q3, [x22, #WM_AT]
2:
    str s8, [x22, #WM_GEO+WG_M]
    ldp q0, q1, [x19, #W_M]
    ldr q2, [x19, #W_M+32]
    stp q0, q1, [x22, #WM_M]
    str q2, [x22, #WM_M+32]
    ldr s0, [x20, #D_ATFAR+12]          ; the planes of Lface
    ldr s3, [x20, #D_AT+12]
    FS s1, 0x47000000
    fmov s2, #1.0
    add x9, x22, #WM_FAR
    stp s0, s1, [x9]
    str s2, [x9, #8]
    fcmp s8, #0.0
    fcsel s2, s2, s8, ne
    stp s3, s1, [x9, #16]
    str s2, [x9, #24]
    ldp q0, q1, [x20, #D_AT]            ; D_ATFAR
    mov v0.s[3], wzr
    mov v1.s[3], wzr
    add x9, x22, #WM_ATFAR
    stp q1, q0, [x9]                    ; WM_ATOWN
    ADR x9, _hr_on
    ldr w9, [x9]
    cbz w9, 4f
    ADR x9, obj
    ldp x10, x11, [x9, #O_LIGHT]
    cbz x10, 4f
    str x11, [x22, #WM_LIGHT]
    ldp w9, w10, [x20, #D_HALF]         ; D_HALFFAR
    str w9, [x22, #WM_HALF]
    str w10, [x22, #WM_HALF+4]
4:  mov w0, #1
    LEAVE
8:  str wzr, [x20, #D_COMES]
    mov w0, #0
    LEAVE

; Lunbent() -> w0 1: no pixel of the frame shows anything of `mouth`, neither itself nor what is bent: wh_share and lens_fs draw the world as
; it is then. That is so 1.95 from the way to the centre for whoever is 3 radii away, and beyond 16 radii beside it. Leaf
Lunbent:
    ADR x9, mouth
    ldr q0, [x9, #WM_INVVP+32]          ; the camera, as wh_eye
    dup v1.4s, v0.s[3]
    fdiv v0.4s, v0.4s, v1.4s
    ldr q2, [x9, #WM_CENTRE]
    fsub v2.4s, v2.4s, v0.4s
    mov v2.s[3], wzr                    ; the way to the centre
    fmul v3.4s, v2.4s, v2.4s
    faddp v3.4s, v3.4s, v3.4s
    faddp s3, v3.2s
    fsqrt s3, s3
    ldr s4, [x9, #WM_GEO+WG_RHO]
    fdiv s5, s3, s4                     ; radii
    fmov s1, #3.0
    fcmp s5, s1
    b.lt 8f
    b.vs 8f
    ; All pixels' ways lie between the corners', and what is that far from the centre is less than half of all ways: the corners are enough
    ldp q6, q7, [x9, #WM_INVVP]
    ldr q16, [x9, #WM_INVVP+48]
    FS s17, 0xbebe0e40                  ; cos 1.9511
    fmul s17, s17, s3
    mov w10, #0
1:  fneg v18.4s, v6.4s
    tst w10, #1
    b.ne 2f
    mov v18.16b, v6.16b
2:  fneg v19.4s, v7.4s
    tst w10, #2
    b.ne 3f
    mov v19.16b, v7.16b
3:  fadd v18.4s, v18.4s, v19.4s
    fadd v18.4s, v18.4s, v16.4s
    fmls v18.4s, v0.4s, v18.s[3]
    mov v18.s[3], wzr
    fmul v19.4s, v18.4s, v18.4s
    faddp v19.4s, v19.4s, v19.4s
    faddp s19, v19.2s
    fsqrt s19, s19
    fmul v20.4s, v18.4s, v2.4s
    faddp v20.4s, v20.4s, v20.4s
    faddp s20, v20.2s
    fmul s19, s19, s17
    fcmp s20, s19
    b.hi 4f                             ; or not a number
    add w10, w10, #1
    cmp w10, #4
    b.lo 1b
    b 9f
4:  fmov s1, #18.0                      ; nearer than that something behind him is bent too
    fcmp s5, s1
    b.lt 8f
    ld4 {v20.4s, v21.4s, v22.4s, v23.4s}, [x9]      ; WM_VIEWPROJ, its rows
    ldr q2, [x9, #WM_CENTRE]
    fmov s1, #1.0
    mov v2.s[3], v1.s[0]
    FS s1, 0xc180cccd                   ; -16.1
    fmul s4, s4, s1
.macro BESIDE op, row
    \op v18.4s, v23.4s, \row\().4s
    fmul v19.4s, v18.4s, v2.4s
    faddp v19.4s, v19.4s, v19.4s
    faddp s19, v19.2s
    mov v18.s[3], wzr
    fmul v18.4s, v18.4s, v18.4s
    faddp v18.4s, v18.4s, v18.4s
    faddp s18, v18.2s
    fsqrt s18, s18
    fmul s18, s18, s4
    fcmp s19, s18
    b.ls 9f
.endm
    BESIDE fadd, v20
    BESIDE fsub, v20
    BESIDE fadd, v21
    BESIDE fsub, v21
8:  mov w0, #0
    ret
9:  mov w0, #1
    ret

; ---------------------------------------------------------------- for whoever goes through (whcross.s)
FN _wh_pair
    ADR x9, on
    ldr w9, [x9]
    ADR x10, ws
    ldr w11, [x10, #W_STATE]
    cmp w9, #2
    ccmp w11, #2, #0, eq
    b.ne 8f
    ldr w11, [x10, #W_SHOWN]
    ldr w12, [x10, #W_LOOKR]
    ldr w13, [x10, #W_HOME]
    ADR x14, _dim_player
    ldr w14, [x14]
    cmp w11, #2
    ccmp w12, #0, #4, eq
    ccmp w13, w14, #0, ne
    b.ne 8f
    ldr w12, [x10, #W_DEST]
    stp w13, w12, [x0, #WP_HOME]
    ldr w11, [x10, #W_AXIS]
    ldr w12, [x10, #W_AXIS2]
    stp w11, w12, [x0, #WP_AXIS]
    ldr w11, [x10, #W_RHO]
    str w11, [x0, #WP_RHO]
    ldp q0, q1, [x10, #W_CENTRE]        ; and W_FAR
    ldr q2, [x10, #W_CENTRE+32]
    stp q0, q1, [x0, #WP_CENTRE]
    str q2, [x0, #WP_CENTRE+32]
    ldr x11, [x10, #W_EXIT]
    ldr w12, [x10, #W_EXIT+8]
    str x11, [x0, #WP_EXIT]
    str w12, [x0, #WP_EXIT+8]
    ADR x11, veils
    ldp x12, x11, [x11]
    stp x11, x12, [x0, #WP_VE]          ; and WP_OWN
    ldr w11, [x10, #W_RECT]
    ldr w12, [x10, #W_RECT2]
    stp w11, w12, [x0, #WP_FLOOR]
    ldr w11, [x10, #W_AT]
    ldur x12, [x10, #W_AT+4]
    str w11, [x0, #WP_AT]
    stur x12, [x0, #WP_AT+4]
    mov w0, #1
    ret
8:  mov w0, #0
    ret

.macro TRADE off, n                     ; [x19 + off] and [x20 + n]: 4 bytes change places
    ldr w9, [x19, #\off]
    ldr w10, [x20, #\n]
    str w10, [x19, #\off]
    str w9, [x20, #\n]
.endm
.macro TRADEX off, n
    ldr x9, [x19, #\off]
    ldr x10, [x20, #\n]
    str x10, [x19, #\off]
    str x9, [x20, #\n]
.endm
FN _wh_exchange
    ENTER
    ADR x19, ws
    mov x20, x19
    TRADE W_HOME, W_DEST
    TRADE W_AXIS, W_AXIS2
.irp o, 0, 4, 8
    TRADE W_AT+\o, W_EXIT+\o
.endr
.irp o, 0, 8, 16
    TRADEX W_CENTRE+\o, W_FAR+\o
.endr
.irp o, 0, 8, 16, 24, 32, 40
    TRADEX W_BOX+\o, W_BOX2+\o
.endr
    TRADEX W_RECT, W_RECT2
    ldp w0, w1, [x19, #W_AT]
    ldr w2, [x19, #W_AT+8]
    bl _world_get_block
    str w0, [x19, #W_BLOCK]
    ldr w0, [x19, #W_AXIS]
    ldr w1, [x19, #W_AXIS2]
    add x2, x19, #W_M
    bl _whg_matrix
    ldr w0, [x19, #W_DEST]              ; the one he left
    bl _dim_enter
    mov w21, w0
    bl Lthere
    bl _stream_reach
    str w0, [x19, #W_REACH]
    mov w0, w21
    bl _dim_enter
    mov w9, #-1                         ; seen from where he stood, as far as he saw, until he is out of the ball
    str w9, [x19, #W_LOOKR]
    ADR x9, _stream_ahead
    str wzr, [x9]
    mov w10, #WH_RADIUS
    str w10, [x19, #W_R]
    str wzr, [x19, #W_ROWS]
    str wzr, [x19, #W_SAVED]
    str wzr, [x19, #W_CLOSE]
    ADR x9, veils
    ldp x10, x11, [x9]
    stp x11, x10, [x9]
    str x11, [x19, #W_VE]
    ; the pictures: what was ahead is around him now
    ADR x20, dr
    TRADEX W_FACES, D_FACES             ; and W_FACE, D_FACE
    ADR x19, obj
    mov x20, x19
    TRADEX O_CUBE, O_OWN
    TRADEX O_CUBEZ, O_OWNZ
    ADR x20, dr
    ldp w9, w10, [x20, #D_HALF]         ; D_HALFFAR
    stp w10, w9, [x20, #D_HALF]
    ldp q0, q1, [x20, #D_AT]            ; D_ATFAR
    stp q1, q0, [x20, #D_AT]
    ldr w9, [x20, #D_NEWSIDE]
    eor w9, w9, #1
    str w9, [x20, #D_NEWSIDE]
    ldr s0, [x20, #D_WAS]
    fneg s0, s0
    str s0, [x20, #D_WAS]
    ADR x9, _hr_on
    ldr w9, [x9]
    cbz w9, 1f
    GOT x16, _hr_exchange
    blr x16
1:  bl _clouds_other
    ADR x0, spots
    mov x1, #16*SPOTS*SPOTS
    bl _bzero
.ifdef HARNESS
    CSTR x0, "wormhole crossed\n"
    bl _printf
.endif
    LEAVE

FN _wh_length
    ADR x9, dr
    ldr s0, [x9, #D_A]
    ret
; _wh_set_length(s0): that from now on. Leaf
FN _wh_set_length
    ADR x9, dr
    str s0, [x9, #D_A]
    ret
; _wh_on() -> w0 1: the mod is on. Leaf
FN _wh_on
    ADR x9, on
    ldr w9, [x9]
    cmp w9, #2
    cset w0, eq
    ret

; Lpaths(x0 MTLCommandBuffer) -> w0 1: O_PATHS for `mouth`
Lpaths:
    ENTER 48
    ADR x19, obj
    MSG "computeCommandEncoder"
    cbz x0, 9f
    mov x20, x0
    ldr x2, [x19, #O_TURNS]
    MSG "setComputePipelineState:"
    mov x0, x20
    ADR x2, mouth
    mov x3, #WM_SIZE
    mov x4, #0
    MSG "setBytes:length:atIndex:"
    mov x0, x20
    ldr x2, [x19, #O_TABLE]
    mov x3, #0
    mov x4, #1
    MSG "setBuffer:offset:atIndex:"
    mov x0, x20
    ldr x2, [x19, #O_PATHS]
    mov x3, #0
    MSG "setTexture:atIndex:"
    mov x9, #WT_PATH
    mov x10, #WT_ROWS
    mov x11, #1
    mov x12, #8
    stp x9, x10, [sp]
    stp x11, x12, [sp, #16]
    stp x12, x11, [sp, #32]
    mov x0, x20
    mov x2, sp
    add x3, sp, #24
    MSG "dispatchThreads:threadsPerThreadgroup:"
    mov x0, x20
    MSG "endEncoding"
    mov w0, #1
9:  LEAVE

FN _wh_prepass
    ADR x9, on
    ldr w9, [x9]
    cmp w9, #2
    b.eq 1f
    ret
1:  ADR x9, dr
    str xzr, [x9, #D_SHOWS]             ; D_SPLIT
    str wzr, [x9, #D_SOLID]
    ADR x9, ws
    ldr w10, [x9, #W_STATE]
    sub w10, w10, #2                    ; also in state 3: it is drawn until the portal is back
    cmp w10, #1
    b.ls 2f
    ret
2:  ENTER
    mov x20, x0
    mov x21, x1
    ADR x19, ws
    ADR x22, dr
    ADR x23, obj
.ifdef HARNESS
    bl Lbyhand
.endif
    ldr x9, [x21, #FP_SKY]              ; the title
    cbz x9, 9f
    mov x0, x20
    bl Lmake
    cbz w0, 9f
    ldr w24, [x19, #W_FRAME]
    add w24, w24, #1
    str w24, [x19, #W_FRAME]
    ldr w10, [x19, #W_FACES]
    ldr w26, [x22, #D_IDLE]
    cmp w26, #0
    mov w26, #WH_EVERY
    mov w11, #WH_IDLE
    csel w26, w11, w26, ne
    str wzr, [x22, #D_IDLE]
    mov x0, x20
    mov x1, x21
    bl Lmove                            ; close to an end that goes first
    cbnz w0, 6f
    ldr w10, [x19, #W_FACES]
    mov w25, #1
    cmp w10, #6
    b.lo 31f
    sub w9, w26, #1
    tst w24, w9
    b.ne 4f
    b 3f
31: ldr w9, [x19, #W_SHOWN]             ; he has just come through and there was no picture of the side he left: all of it at once
    cmp w9, #2
    mov w9, #6
    sub w9, w9, w10
    csel w25, w9, w25, eq
3:  mov x0, x20
    mov x1, x21
    mov w2, #0
    mov w3, #0
    bl Lface
    subs w25, w25, #1
    b.ne 3b
4:  ldr s0, [x22, #D_M]
    fcmp s0, #0.0
    b.eq 6f
    ldr w10, [x19, #W_SHOWN]            ; before that the portal itself would be in it
    cmp w10, #2
    b.ne 6f
    ldr w10, [x22, #D_FACES]
    mov w25, #6                         ; in the first frame all of them
    subs w25, w25, w10
    b.hi 5f
    mov w25, #1
    sub w9, w26, #1
    and w9, w24, w9
    cmp w9, w26, lsr #1
    b.ne 6f
5:  mov x0, x20
    mov x1, x21
    mov w2, #1
    mov w3, #0
    bl Lface
    subs w25, w25, #1
    b.ne 5b
6:  mov x0, x21
    bl Lmouth
    cbz w0, 9f
    ldr s0, [x22, #D_M]
    fcmp s0, #0.0
    b.eq 61f
    bl Lunbent                          ; the frame is drawn as without a mouth
    str w0, [x22, #D_IDLE]
    cbnz w0, 9f
61: mov x0, x20
    bl Lpaths
    str w0, [x22, #D_SHOWS]
    cbz w0, 9f
    ldr s0, [x22, #D_M]
    fcmp s0, #0.0
    b.ne 62f
    mov x0, x20                         ; it is drawn in the middle of the frame: the last one's
    bl Lnow
    b 9f
62:
    ; Space around it is bent: the world goes into a picture that can be read, _wh_compose draws the frame from that
    add x0, x23, #O_PASS
    bl _gfx_pass
    ldp w9, w10, [x23, #O_SCENEW]
    cmp w9, w0
    ccmp w10, w1, #0, eq
    b.eq 7f
    stp w0, w1, [x23, #O_SCENEW]
    mov x20, x23
    DROP O_SCENE
    DROP O_SCENEZ
    DROP O_SOLID
7:  add x0, x23, #O_SCENE
    mov w1, #2
    mov w2, #1
    ldp w3, w4, [x23, #O_SCENEW]
    bl pictures
    cbz w0, 9f                          ; no memory: unbent
    ldr x0, [x23, #O_PASS+8]
    MSG "texture"
    str x0, [x23, #O_KEPT]
    ldr x0, [x23, #O_PASS+8]
    ldr x2, [x23, #O_SCENE]
    MSG "setTexture:"
    ADR x9, _hr_on                      ; with rays the depth is there before the pass begins: it stays, and _wh_compose has the other one
    ldr w9, [x9]
    cbnz w9, 8f
    ldr x0, [x23, #O_PASS+16]
    ldr x2, [x23, #O_SCENEZ]
    MSG "setTexture:"
    ldr x0, [x23, #O_PASS+16]
    mov x2, #1
    MSG "setStoreAction:"
8:
    mov w9, #1
    str w9, [x22, #D_SPLIT]
9:  LEAVE

; Lbind(x0 encoder, x1 pipeline): what both draws of the mouth read
Lbind:
    ENTER
    mov x20, x0
    ADR x22, obj
    ADR x23, mouth
    mov x2, x1
    MSG "setRenderPipelineState:"
    mov x0, x20
    mov x2, x23
    mov x3, #WM_SIZE
    mov x4, #6
    MSG "setVertexBytes:length:atIndex:"
    mov x0, x20
    mov x2, x23
    mov x3, #WM_SIZE
    mov x4, #6
    MSG "setFragmentBytes:length:atIndex:"
    ldr x9, [x23, #WM_LIGHT]
    cbz x9, 1f
    mov x0, x20
    ldr x2, [x22, #O_LIGHT]
    mov x3, #1
    mov x4, #2
    MSG "useResource:usage:stages:"
1:
    mov x0, x20
    ldr x2, [x22, #O_PATHS]
    mov x3, #8
    MSG "setFragmentTexture:atIndex:"
    mov x0, x20
    ldr x2, [x22, #O_CUBE]
    mov x3, #12
    MSG "setFragmentTexture:atIndex:"
    mov x0, x20
    ldr x2, [x22, #O_CUBEZ]
    mov x3, #13
    MSG "setFragmentTexture:atIndex:"
    LEAVE

; SCENEZ r: the depth of the world without the mouth, of the two there are. x22 = obj
.macro SCENEZ r, other=0
    ADR x9, _hr_on
    ldr w9, [x9]
    cmp w9, #0
    ldr \r, [x22, #O_SCENEZ]
    ldr x9, [x22, #O_PASS+24]
.if \other
    csel \r, \r, x9, ne
.else
    csel \r, x9, \r, ne
.endif
.endm
FN _wh_draw
    ADR x9, on
    ldr w9, [x9]
    ADR x10, dr
    ldp w10, w11, [x10, #D_SHOWS]       ; D_SPLIT
    cmp w9, #2
    ccmp w10, #0, #4, eq
    b.ne 1f
    mov x0, #0
    ret
1:  ENTER
    mov x20, x0
    ADR x22, obj
    cbnz w11, 2f
    ldr x1, [x22, #O_PIPE]
    bl Lbind
    mov x0, x20
    ldr x2, [x22, #O_WRITE]
    MSG "setDepthStencilState:"
    mov x0, x20
    mov x2, #3
    mov x3, #0
    mov x4, #36
    MSG "drawPrimitives:vertexStart:vertexCount:"
    mov x0, x20
    LEAVE
2:  ; _wh_compose draws it. It has to know then what is solid before the mouth and what is only water: the depth as it is now, unless all
    ; of the translucent terrain is farther away
    mov x21, x2
    ldr w9, [x1, #FP_NTDRAWS]
    ldr x10, [x1, #FP_TDRAWS]
    cbz x10, 8f
    ADR x11, mouth
    ldp s0, s1, [x11, #WM_CENTRE]
    ldr s2, [x11, #WM_CENTRE+8]
    fmul s0, s0, s0
    fmadd s0, s1, s1, s0
    fmadd s0, s2, s2, s0
    fsqrt s0, s0
    fmov s1, #14.0                      ; from the middle of a section to its corner
    fadd s0, s0, s1
    fmul s0, s0, s0
    fmov s5, #8.0
3:  cbz w9, 8f
    ldp s1, s2, [x10, #DR_X]
    ldr s3, [x10, #DR_Z]
    fadd s1, s1, s5
    fadd s2, s2, s5
    fadd s3, s3, s5
    fmul s1, s1, s1
    fmadd s1, s2, s2, s1
    fmadd s1, s3, s3, s1
    fcmp s1, s0
    b.ls 4f
    add x10, x10, #DR_SIZE
    sub w9, w9, #1
    b 3b
4:  ldr x0, [x22, #O_SOLID]
    cbnz x0, 5f
    mov w0, #252
    mov w1, #2
    mov w2, #1
    mov w3, #5
    mov w4, #2
    ldp w5, w6, [x22, #O_SCENEW]
    bl texture
    str x0, [x22, #O_SOLID]
    cbz x0, 8f
5:  mov x0, x20
    MSG "endEncoding"
    mov x0, x21
    MSG "blitCommandEncoder"
    mov x23, x0
    SCENEZ x2
    ldr x3, [x22, #O_SOLID]
    MSG "copyFromTexture:toTexture:"
    mov x0, x23
    MSG "endEncoding"
.macro LOADS color, depth
    ldr x0, [x22, #O_PASS+8]
    mov x2, \color
    MSG "setLoadAction:"
    ldr x0, [x22, #O_PASS+16]
    mov x2, \depth
    MSG "setLoadAction:"
.endm
    LOADS #1, #1
    mov x0, x21
    ldr x2, [x22, #O_PASS]
    MSG "renderCommandEncoderWithDescriptor:"
    mov x20, x0
    ADR x9, _hr_on
    ldr w9, [x9]
    cmp w9, #0
    mov w9, #2                          ; as before: clear, with rays nothing and what is there
    csel w23, wzr, w9, ne
    csinc w24, w9, wzr, eq
    LOADS x23, x24
    CSTR x0, "wormhole: no encoder"
    cbz x20, 9f
    ADR x9, dr
    mov w10, #1
    str w10, [x9, #D_SOLID]
    mov x0, x20
    LEAVE
8:  mov x0, #0
    LEAVE
9:  bl _rt_panic

FN _wh_compose
    ADR x9, on
    ldr w9, [x9]
    ADR x10, dr
    ldr w11, [x10, #D_SPLIT]
    cmp w9, #2
    ccmp w11, #0, #4, eq
    b.ne 1f
    mov x0, #0
    ret
1:  ENTER
    str wzr, [x10, #D_SPLIT]
    mov x20, x0
    mov x21, x2
    ADR x22, obj
    MSG "endEncoding"
    mov x0, x21
    bl Lnow
    ldr x0, [x22, #O_PASS+8]
    ldr x2, [x22, #O_KEPT]
    MSG "setTexture:"
    ldr x0, [x22, #O_PASS+8]
    mov x2, #0                          ; every pixel is written
    MSG "setLoadAction:"
    ldr x0, [x22, #O_PASS+16]
    SCENEZ x2, 1
    MSG "setTexture:"
    ldr x0, [x22, #O_PASS+16]
    mov x2, #0
    MSG "setStoreAction:"
    ldr x0, [x22, #O_PASS+16]
    mov x2, #2
    MSG "setLoadAction:"
    mov x0, x21
    ldr x2, [x22, #O_PASS]
    MSG "renderCommandEncoderWithDescriptor:"
    mov x20, x0
    ADR x9, _hr_on
    ldr w23, [x9]
    cbnz w23, 11f
    ldr x0, [x22, #O_PASS+8]
    mov x2, #2                          ; clear, as before
    MSG "setLoadAction:"
    b 12f
11: ldr x0, [x22, #O_PASS+16]           ; the world's own pass: its depth is there before it begins, and is kept
    ldr x2, [x22, #O_PASS+24]
    MSG "setTexture:"
    ldr x0, [x22, #O_PASS+16]
    mov x2, #1
    MSG "setLoadAction:"
    ldr x0, [x22, #O_PASS+16]
    mov x2, #1
    MSG "setStoreAction:"
12: str xzr, [x22, #O_KEPT]
    CSTR x9, "wormhole: no encoder"
    cbz x20, 8f
    mov x0, x20
    ldr x1, [x22, #O_LENS]
    bl Lbind
.macro PICTURE o, n
    mov x0, x20
    ldr x2, [x22, #\o]
    mov x3, #\n
    MSG "setFragmentTexture:atIndex:"
.endm
.macro DEEP n
    mov x0, x20
    SCENEZ x2
    mov x3, #\n
    MSG "setFragmentTexture:atIndex:"
.endm
    PICTURE O_SCENE, 10
    DEEP 11
    ADR x9, dr
    ldr w9, [x9, #D_SOLID]
    cbz w9, 2f
    PICTURE O_SOLID, 9
    b 3f
2:  DEEP 9
3:  PICTURE O_OWN, 14
    PICTURE O_OWNZ, 15
    mov x0, x20
    ldr x2, [x22, #O_WRITE]
    MSG "setDepthStencilState:"
    mov x0, x20
    mov x2, #3
    mov x3, #0
    mov x4, #3
    MSG "drawPrimitives:vertexStart:vertexCount:"
    mov x0, x20
    LEAVE
8:  mov x0, x9
    bl _rt_panic
