; Hardware ray tracing: what the rays meet, and the pipelines that send them. docs/RAYTRACING.md. Only with MCASM_RT=1: without it
; _hr_on stays 0, nothing here runs but _hr_init's look at the environment, and no shader is compiled.
;
; What the rays meet. Each mesh of opaque and cutout quads (_gfx_mesh_upload) gets an acceleration structure over its own vertices,
; which are read as they are. Solid and cutout quads are two geometries in it, so that only the second kind asks the pictures for
; holes. The top level holds all meshes of the chunks that are drawn, also those behind the camera: _stream_solid, never the lists
; of a frame, which leave out what the camera cannot see.
;
; Lifetime. Shaders reach meshes and structures by address, so no command buffer holds them. Whatever is given up stays until the
; frames that may use it are done: _gfx_frame waits for the third frame back. A structure is never built a second time. The top
; level is, but in a ring of four, and only when something has changed. Main thread.
;
; Mobs, things and chests (_cl_ents) move: their quads get a structure each frame, one of four. All four are in the top level from the
; start, each with a bit of its own in the mask, so nothing but their insides changes, and refitting a copy of the top level for the
; frame is enough: 0.05 ms where building it anew takes 0.45.
.include "macros.inc"
.include "contract.inc"
.include "sky.inc"
.include "lod.inc"

.set MAXE, 65536                    ; meshes with a structure; number 0 is none
.set HEADS_LOG, 14
.set MAXR, 1 << 18                  ; things waiting for their release: three for each mesh fit
.set MAXB, 1024                     ; structures built in a frame, at most
.set BUDGET, 24576                  ; quads of them in a frame: about a millisecond
.set STATIC_QUADS, 32768            ; most quads of a mesh
.set LIST_QUADS, 16383              ; most quads u16 indices reach
.set MESH_USAGE, 0                  ; MTLAccelerationStructureUsage
.set TOP_USAGE, 1                   ; it can be refitted
.set KEEP, 3                        ; frames given to the GPU before what is given up may go
.set RING, 4

; A mesh with its structure
.set E_KEY, 0                       ; its handle
.set E_NEXT, 8                      ; u32 next of the same place in `heads`, or of the unused ones
.set E_QUADS, 12
.set E_BLAS, 16
.set E_ID, 24                       ; its MTLResourceID
.set E_VERTS, 32                    ; GPU address of the vertices ...
.set E_SOLID, 40                    ; ... and of the two lists, 0: triangle n belongs to quad n / 2. As RS
.set E_CUTOUT, 48
.set E_LIST, 56                     ; the buffer with both lists or NULL
.set E_SHIFT, 6

; SM: an entry of _stream_solid
.set SM_BUF, 0
.set SM_QUADS, 8
.set SM_X, 12                       ; i32 block x, y, z of the lowest corner
.set SM_Y, 16
.set SM_Z, 20
.set SM_SIZE, 24

; RS: what the shader knows of an instance (RtSection)
.set RS_SIZE, 32
; MTLIndirectAccelerationStructureInstanceDescriptor
.set IN_MATRIX, 0                   ; f32[4][3]
.set IN_OPTIONS, 48
.set IN_MASK, 52
.set IN_TABLE, 56
.set IN_USER, 60
.set IN_AS, 64
.set IN_SIZE, 72

; One top level
.set RG_TOP, 0
.set RG_SCRATCH, 8
.set RG_INST, 16                    ; its instances, then their number
.set RG_INSTP, 24
.set RG_SECS, 32
.set RG_SECSP, 40
.set RG_CAP, 48
.set RG_LAMPS, 56                   ; its lamps: RtLamps
.set RG_LAMPSP, 64
.set RG_BYTES, 72                   ; size of the structure
.set RG_BEINGS, 80                  ; u32 1 = the four of the beings are in it, before all others
.set RG_SHIFT, 7

; Beings: H_B
.set BE_AS, 0                       ; four structures, their MTLResourceIDs
.set BE_ID, 32
.set BE_SCRATCH, 64
.set BE_MOVE, 72                    ; buffer: a matrix each, camera to anchor. 256 bytes apart
.set BE_MOVEP, 80
.set BE_QUADS, 88                   ; this frame's quads: buffer, offset, u32 how many
.set BE_OFFSET, 96
.set BE_COUNT, 104
.set BE_THERE, 108                  ; u32 1 = the four exist; 1 = none of them is built yet
.set BE_FRESH, 112
.set BE_SELF, 116                    ; u32 the first of them, which nobody sees
.set BE_TOPS, 128                   ; four copies of the top level: structure, its room
.set BE_SIZE, 192
.set PANE_MASK, 32                  ; the bit of glass, behind those of the beings; that of glass with a colour; and what its instances have in their number: RT_PANE
.set STAIN_MASK, 64
.set PANE_USER, 1 << 22
.set BE_MOST, 16384                 ; quads, as QUADS of client.s
.set BE_USER, 0xffffff              ; RT_BEING of rtworld.metal
.set NBE, 4

; RtLamps: the lamps about the camera, by cells of 8x8x8 blocks, 32 of them each way
.set LP_COUNTS, 0                   ; u8[32][32][32] by z, y, x
.set LP_LAMPS, 32768                ; {f32[3] place from the anchor, u8 kind, u8 level, u16 how many blocks}
.set LP_MOST, 16384
.set LP_CELLS, LP_LAMPS + LP_MOST*16    ; u16[32] each: numbers of lamps
.set LP_ROOM, 32
.set LP_BLOCKS, LP_CELLS + 32768*64 ; u64 each: as LM_BLOCKS of rtlamp.s
.set LP_SIZE, LP_BLOCKS + LP_MOST*8
.set LP_FAR, 112                    ; sections farther away than that keep the game's light of lamps

; RU: RtUniforms
.set RU_CAM, 0
.set RU_LIGHT, 16
.set RU_WORLD, 32
.set RU_SUN, 48
.set RU_STEP, 64
.set RU_MORE, 80                    ; 1 = square ripples; 1 = a sky exists; 1 = the eye is in water
.set RU_BEINGS, 96                  ; u64 address of the beings' quads, u32 mask of rays
.set RU_MASK, 104
.set RU_PIC, 112                    ; f32 size of the inner picture and of the full one
.set RU_SHIFT, 128                  ; f32 how far this frame's picture is moved, x and y; corners of the last frame's quads
.set RU_REACH, 108                  ; u32 how far RtLand reaches in blocks | chunks each way that the rays meet << 16
.set RU_LAND, 144                   ; f32 the camera, x and z less a multiple of 1024; how high all land ends
.set RU_PANES, 160                  ; f32 between which corners all stained glass is, from the anchor; w: 1 = there is some, and as in RtUniforms
.set RU_STAINS, 240                 ; the same for meshes with a colour among their glass
.set RU_FAR, 192                    ; u64 addresses: heights of distant terrain, RtDistant of lod.s, and RtLand
.set RU_HEIGHTS, 200
.set RU_BASE, 208                   ; i32 the camera's block x and z, a multiple of 128 below; f32 how far it is from there
.set RU_PART, 216
.set RU_FARTOP, 224                 ; f32 how high all of distant terrain ends; u32 1 = this frame has it
.set RU_FARON, 228
.set RU_WITHIN, 232                 ; f32 how far he has come through a wormhole's throat since the last frame, in its radii
.set RU_CLEAR, 272                  ; of clear glass near the eye, the only one that throws the shadow of its frame. w: 1 = there is some; how far that goes
.set RU_SIZE, 304
.set AIR_BYTES, 1 << 21             ; RtAir with its places in the world, and room
.set PROBE_RAYS, 48                 ; as in rtframe.metal: a thread each
.set PROBES, 256                    ; places worked out in a frame
.set PROBES1, 8192                  ; in the first ones
.set AIR_EXPOSED, 124              ; its field `glow`.w; wormhole.s knows it too
.set AIR_OPEN, 160                  ; its field `open`
.set SKY_W, 256                     ; the table of the air
.set SKY_H, 128
.set PF_HDR, 115                    ; RGBA16Float: the world's picture and its glow
.set EYE_AIR, 512                   ; the air's fog ends farther away only in the open (as in lod.s)

.set UNIFORM_BYTES, 2048             ; as gfx.s
.set U_SKY, 240
.set NUM_ALL, 29                    ; pipelines and kernels
.set NUM_PICS, 17

.set H_DEV, 0
.set H_IB, 8                        ; u32 indices 0 1 2 0 2 3 of STATIC_QUADS quads
.set H_SET, 16                      ; residency set
.set H_FENCE, 24
.set H_NOW, 32                      ; the ring's element the frame uses, or NULL
.set H_TURN, 40                     ; u32 top levels built so far
.set H_NINST, 44                    ; u32 instances in it
.set H_AIR, 48                      ; buffer: RtAir
.set H_SKY, 56                      ; the table of the air
.set H_SEEN, 64                     ; u32 _hr_gen, i32 chunk x and z of the last list
.set H_PENDING, 76                  ; u32 1 = the last list was not all built
.set H_ANCHOR, 80                   ; i32[3] block
.set H_BUDGET, 92
.set H_UNUSED, 96                   ; u32 first unused E, 0 none
.set H_NEXTE, 100                   ; u32 E never used so far
.set H_RHEAD, 104                   ; u32 counts of `retired`
.set H_RTAIL, 108
.set H_DIRTY, 112                   ; u32 the residency set has changed
.set H_BSCR, 128                    ; scratch memory for structures: buffer and size, by frame
.set H_NLAMPS, 192                  ; u32 lamps in the list under way
.set H_W, 196                       ; u32 size of what is shown
.set H_H, 200
.set H_IW, 204                      ; and of what the world is drawn in
.set H_IH, 208
.set H_INNER, 212                   ; u32 its height as asked for, or 0
.set H_ODD, 216                     ; u32 which of the two full pictures this frame writes
.set H_OLDQ, 224                    ; last frame's quads of beings: buffer, offset
.set H_OLDAT, 232
.set H_PIPES, 240                   ; those of pipe_list, then of kernel_list
.set H_PICS, H_PIPES + NUM_ALL*8    ; the pictures: PIC_*
.set H_OPEN, H_PICS + NUM_PICS*8    ; pass descriptors: what one sees, what one sees through
.set H_FORWARD, H_OPEN + 8
.set H_UNI, H_OPEN + 16             ; buffer: the uniforms of four frames, moved by RU_SHIFT; its memory
.set H_UNIP, H_OPEN + 24
.set H_UNIAT, H_OPEN + 32           ; this frame's
.set H_FP, H_OPEN + 40              ; FP, whose matrix is moved until _hr_finish; as it was
.set H_VP, H_OPEN + 48
.set H_LAST, H_OPEN + 112           ; f32 the time of the last frame
.set H_FRAMES, H_OPEN + 116         ; u32
.set H_TOP, H_OPEN + 120            ; the top level of this frame
.set H_U, H_OPEN + 128
.set H_RINGS, H_U + RU_SIZE
.set H_B, H_RINGS + (RING << RG_SHIFT)
.set H_LAND, (H_B + BE_SIZE + 15) & ~15 ; buffer: how high the land is, RtLand; its memory
.set H_LANDP, H_LAND + 8
.set H_LANDAT, H_LAND + 16          ; u32 where _stream_heights goes on
.set H_NEAR, H_LAND + 20            ; u32 so many chunks each way get structures
.set H_DIM, H_LAND + 24             ; u32 the dimension all this is of
.set H_NOGLASS, H_LAND + 28         ; u32 1 = rays do not know glass
.set H_FARBUF, H_LAND + 32           ; the buffer of lod.s that is in the residency set
.set H_PANESW, H_LAND + 40          ; u32 as many threads across and down has the part of the picture where glass can be, 0: nowhere
.set H_SIDES, H_LAND + 48           ; the other side of a wormhole: its RtAir and table of the air, or 0
.set H_KEPT, H_LAND + 64            ; what _hr_side has changed: H_AIR, H_SKY, H_ANCHOR to H_ANCHOR+8, H_LAST, H_FRAMES, RU
.set H_STAINS, H_KEPT + 32 + RU_SIZE ; u32 1 = light through coloured glass can fall on something in the picture
.set H_GLASSK, H_STAINS + 4         ; u32 the kernels from HK_PANE on: 0 nobody has asked, else 1 + how many are there
.set H_HAVE, H_STAINS + 8           ; f32 what the instances of now say of RU_PANES+12 and RU_STAINS+12
.set H_CLEAR, H_STAINS + 16         ; f32 corners of all glass about as far as RU_CLEAR may reach until the next list, as RU_PANES
.set H_WARM, H_CLEAR + 32            ; u32 frames without glass when all about was built, to WARM_AT: then the kernels for glass were made once, for macOS to keep
.set WARM_AT, 60
.set GLASS_WARM, 256
.set H_SIZE, H_WARM + 16
.set LAND_MOST, 2 << 20             ; RtLand: s16[1024*1024], then s16[64*64]
.set LAND_SIZE, LAND_MOST + 8192
.set LAND_CHUNKS, 32                ; brought up to date in a frame
.set NEAR, 6

.comm _hr_on, 4, 2
.comm _hr_live, 4, 2                ; u32 1 = _hr_init went well. _hr_on is 0 beside it while rays pause (rtmend.s)
.comm _hr_self, 4, 2                ; quads of the player's own body, the first of the frame's: rays meet them, nobody sees them (client.s)
.comm _dim_player, 4, 2               ; save.s
.comm _hr_gen, 4, 2                 ; u32 changes when a mesh comes or goes
.comm _hr_library, 8, 3             ; the shaders, also those of distant terrain (lod.s)
.comm _wh_in, 4, 2                       ; whcross.s: 1 while he is in the throat, and where: n, l
.comm _wh_at, 16, 4
.zerofill __DATA,__bss,lastat,32,4      ; both of the last frame
.zerofill __DATA,__bss,through,4,2      ; _hr_exchange has been called since the last frame
.comm _lod_land, 32, 3               ; heights of distant terrain (lod.s): LAN_*
.comm _gfx_world_format, 4, 2       ; MTLPixelFormat of all that draws the world, 0: BGRA8 as the screen
.globl _hr_stats
.zerofill __DATA,__bss,_hr_stats,16,3 ; u32 structures, quads in them, instances, builds of the last frame that built
.zerofill __DATA,__bss,hr,H_SIZE,6
.zerofill __DATA,__bss,heads,4 << HEADS_LOG,6
.zerofill __DATA,__bss,meshes,MAXE << E_SHIFT,6
.zerofill __DATA,__bss,mesh_lamps,MAXE*8,6      ; what _hl_scan found in it, by number
.zerofill __DATA,__bss,mesh_box,MAXE*16,6       ; of glass: out of _hp_glass
.zerofill __DATA,__bss,retired,MAXR << 4,6      ; {object, u32 _gfx_submits then, u32 1 = in the residency set}
.zerofill __DATA,__bss,found,MAXE*SM_SIZE,6
.zerofill __DATA,__bss,todo,MAXB*24,6           ; {structure, descriptor, offset of its scratch memory}

.section __TEXT,__const
rt_source:
    .incbin "src/shaders/world.metal"
    .incbin "src/shaders/rtworld.metal"
    .incbin "src/shaders/rtframe.metal"
    .incbin "src/shaders/lod.metal"
    .incbin "src/shaders/rtlod.metal"
    .byte 0
.p2align 4
c_scale: .long 0x3b800000, 0, 0, 0              ; 1/256
n_vs:     .asciz "terrain_rt_vs"
n_fs:     .asciz "terrain_g_fs"
n_trans:  .asciz "translucent_rt_fs"
n_skyvs:  .asciz "sky_rt_vs"
n_skyfs:  .asciz "sky_rt_fs"
n_wavs:   .asciz "water_g_vs"
n_wafs:   .asciz "water_g_fs"
n_bevs:   .asciz "being_rt_vs"
n_befs:   .asciz "being_g_fs"
n_whole:  .asciz "post_vs"               ; these two of world.metal
n_entity: .asciz "entity_vs"
n_blit:   .asciz "blit_fs"
n_begin:  .asciz "rt_begin_fs"
n_final:  .asciz "rt_final_fs"
n_mouth:  .asciz "mouth_rt_fs"
n_after:  .asciz "after_fs"
n_wxvs:   .asciz "weather_vs"
n_wxfs:   .asciz "weather_rt_fs"
n_sky:    .asciz "rt_sky_cs"
n_air:    .asciz "rt_air_cs"
n_bright: .asciz "rt_bright_cs"
n_light:  .asciz "rt_light_cs"
n_water:  .asciz "rt_water_cs"
n_probe:  .asciz "rt_probe_cs"
n_open:   .asciz "rt_open_cs"
n_up:     .asciz "rt_up_cs"
n_around: .asciz "rt_around_cs"
n_halo:   .asciz "rt_halo_cs"
n_first:    .asciz "rt_first_cs"
n_pane:   .asciz "rt_pane_cs"
n_farw:   .asciz "rt_far_water_cs"
.section __DATA,__const
.p2align 3
.set HP_TERRAIN, 0                  ; pipelines: vertex and fragment function, what they draw into
.set HP_TRANS, 1
.set HP_SKY, 2
.set HP_WATER, 3
.set HP_BEGIN, 4
.set HP_FINAL, 5
.set HP_BEING, 6
.set HP_AFTER, 7
.set HP_BLIT, 8
.set HP_WEATHER, 9
.set HP_MOUTH, 10                   ; terrain in the pictures of a wormhole's mouth, and what is translucent there
.set HP_MOUTHW, 11
.set NUM_HP, 12
.set INTO_WORLD, 0                  ; the picture of the world
.set INTO_G, 1                      ; colour, light, normals, motion
.set INTO_NEAR, 2                   ; how near water is, beside those: the largest stays
.set INTO_SCREEN, 3
.set INTO_BLEND, 4                  ; the screen, by alpha
.set INTO_MOUTH, 5                  ; as INTO_WORLD, by alpha
pipe_list:
    .quad n_vs, n_fs, INTO_G
    .quad n_vs, n_trans, INTO_WORLD
    .quad n_skyvs, n_skyfs, INTO_WORLD
    .quad n_wavs, n_wafs, INTO_NEAR
    .quad n_whole, n_begin, INTO_WORLD
    .quad n_whole, n_final, INTO_SCREEN
    .quad n_bevs, n_befs, INTO_G
    .quad n_entity, n_after, INTO_BLEND
    .quad n_whole, n_blit, INTO_BLEND
    .quad n_wxvs, n_wxfs, INTO_WORLD
    .quad n_vs, n_mouth, INTO_WORLD
    .quad n_vs, n_mouth, INTO_MOUTH
.set HK_SKY, 12                      ; kernels
.set HK_AIR, 13
.set HK_BRIGHT, 14
.set HK_LIGHT, 15
.set HK_WATER, 16
.set HK_PROBE, 17
.set HK_OPEN, 18
.set HK_UP, 19
.set HK_AROUND, 20
.set HK_HALO, 21
.set HK_FIRST, 22
.set HK_FARW, 23
.set HK_PANE, 24                     ; from here on made with GLASS, and only when there is glass about: this one and four of those above once more
.set HK_GLASS_FIRST, 25
.set HK_GLASS_LIGHT, 26
.set HK_GLASS_WATER, 27
.set HK_GLASS_PROBE, 28
kernel_list:
    .quad n_sky, n_air, n_bright, n_light, n_water, n_probe, n_open, n_up, n_around, n_halo, n_first, n_farw
    .quad n_pane, n_first, n_light, n_water, n_probe
; The pictures: MTLPixelFormat, usage (1 read, 2 write, 4 target), size: 0 inner, 1 half of it, 2 full, 5 a quarter of that, 3 the same with all levels
.set PIC_COLOR, 0
.set PIC_MOTION, 3
.set PIC_WATER, 4
.set PIC_DEPTH, 5
.set PIC_LIT, 6
.set PIC_MIRROR, 7
.set PIC_WORLD, 8
.set PIC_FULL, 9                    ; two
.set PIC_GLOW, 11
.set PIC_MEAN, 12
.set PIC_WIDE, PIC_LIT              ; whose light is in the world's picture by then
.set PIC_HALO, 13
.set PIC_SUN, 14
.set PIC_NAMED, 15
.set PIC_PANE, 16
.set NUM_G, 5                       ; the first ones are drawn together
pic_list:
    .long 70, 5, 0                  ; RGBA8Unorm: colour, what it is
    .long 70, 5, 0                  ; sky light, lamp light, corners
    .long 72, 5, 0                  ; RGBA8Snorm: normal of the face, with relief
    .long 65, 5, 0                  ; RG16Float: motion
    .long 55, 5, 0                  ; R32Float: depth of the water
    .long 252, 5, 0                 ; Depth32Float
    .long PF_HDR, 3, 0              ; light on what is solid
    .long PF_HDR, 3, 1              ; what water mirrors
    .long PF_HDR, 5, 0              ; the world
    .long 90, 3, 2                  ; RGB10A2Unorm, as rt_pack: the same at full size, this frame's and the last one's
    .long 90, 3, 2
    .long PF_HDR, 7, 3              ; its glow
    .long PF_HDR, 3, 0              ; what colours are about each pixel, and where it was: the mean. How wide: PIC_WIDE
    .long PF_HDR, 3, 5              ; all levels of the glow in one
    .long 65, 3, 1                  ; whether the sun reaches one pixel of four, how far that is
    .long 113, 3, 1                 ; RGBA16Uint: which lamps are near it, whether their light gets there
    .long 113, 3, 1                 ; only with glass about: the colour of that light, then what glass mirrors and how far away that glass is
; how far from the eye clear glass throws a shadow, in blocks. It fades over the last eight
.section __DATA,__data
.p2align 2
clear_far: .float 24.0
.section __DATA,__const
; Where in a pixel the frames look: Halton's sequence to the bases 2 and 3, less a half
.p2align 2
shifts:
    .float 0.000000, -0.166667, -0.250000, 0.166667, 0.250000, -0.388889, -0.375000, -0.055556
    .float 0.125000, 0.277778, -0.125000, -0.277778, 0.375000, 0.055556, -0.437500, 0.388889
    .float 0.062500, -0.462963, -0.187500, -0.129630, 0.312500, 0.203704, -0.312500, -0.351852
    .float 0.187500, -0.018519, -0.062500, 0.314815, 0.437500, -0.240741, -0.468750, 0.092593
    .float 0.031250, 0.425926, -0.218750, -0.425926, 0.281250, -0.092593, -0.343750, 0.240741
    .float 0.156250, -0.314815, -0.093750, 0.018519, 0.406250, 0.351852, -0.406250, -0.203704
    .float 0.093750, 0.129630, -0.156250, 0.462963, 0.343750, -0.487654, -0.281250, -0.154321
    .float 0.218750, 0.179012, -0.031250, -0.376543, 0.468750, -0.043210, -0.484375, 0.290123
.text

; ---------------------------------------------------------------- start

; hr_function(cstr) -> function of the library x22, retained
.p2align 2
hr_function:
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

; hr_kernel(cstr, w1 GLASS of rtworld.metal) -> as hr_function
.p2align 2
hr_kernel:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    strb w1, [sp, #32]
    CLS x9, NSString
    mov x2, x0
    mov x0, x9
    MSG "stringWithUTF8String:"
    mov x19, x0
    CLS x0, MTLFunctionConstantValues
    MSG "new"
    mov x20, x0
    add x2, sp, #32
    mov x3, #53                     ; MTLDataTypeBool
    mov x4, #0
    MSG "setConstantValue:type:atIndex:"
    mov x0, x22
    mov x2, x19
    mov x3, x20
    mov x4, #0
    MSG "newFunctionWithName:constantValues:error:"
    mov x19, x0
    mov x0, x20
    bl _objc_release
    mov x0, x19
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; _hr_init(x0 device, x1 queue): looks at MCASM_RT, and with it compiles the pipelines and sets _hr_on. Main thread, in a pool
FN _hr_init
    ENTER 32
    ADR x28, hr
    mov x20, x0
    mov x21, x1
.ifdef HARNESS
    CSTR x0, "MCASM_RT_CLEAR"       ; clear_far, to compare
    bl _getenv
    cbz x0, 90f
    bl _atoi
    scvtf s0, w0
    ADR x9, clear_far
    str s0, [x9]
90:
.endif
    CSTR x0, "MCASM_RT"
    bl _getenv
    cbz x0, 9f
    ldrb w9, [x0]
    cbz w9, 9f
    cmp w9, #'0'
    b.eq 9f
    mov x0, x20
    MSG "supportsRaytracing"
    CSTR x9, "ray tracing: this Mac's GPU cannot do it, the light stays as it is\n"
    tst w0, #0xff
    b.eq 7f
    str x20, [x28, #H_DEV]
    MOV32 w9, BUDGET
    str w9, [x28, #H_BUDGET]
    CSTR x0, "MCASM_RT_WAIT"        ; for pictures: each frame builds as much as it can
    bl _getenv
    cbz x0, 1f
    MOV32 w9, 0x7fffffff
    str w9, [x28, #H_BUDGET]
1:  CSTR x0, "MCASM_RT_WATER"       ; 1: ripples as square as the blocks
    bl _getenv
    cbz x0, 12f
    ldrb w9, [x0]
    cmp w9, #'1'
    b.ne 12f
    fmov s0, #1.0
    add x9, x28, #H_U
    str s0, [x9, #RU_MORE]
12: mov w9, #1
    str w9, [x28, #H_NEXTE]
    str w9, [x28, #H_PENDING]       ; the first frame makes a top level, also without a world
    CSTR x0, "MCASM_RT_INNER"       ; how high the picture is that the world is drawn in
    bl _getenv
    cbz x0, 13f
    bl _atoi
    str w0, [x28, #H_INNER]
13: mov w9, #NEAR
    str w9, [x28, #H_NEAR]
    CSTR x0, "MCASM_RT_NEAR"        ; how many chunks each way the rays meet block by block
    bl _getenv
    cbz x0, 14f
    bl _atoi
    str w0, [x28, #H_NEAR]
14: CSTR x0, "MCASM_RT_GLASS"       ; 0: rays go through stained glass as if it were not there
    bl _getenv
    cbz x0, 15f
    ldrb w9, [x0]
    cmp w9, #'0'
    cset w9, eq
    str w9, [x28, #H_NOGLASS]
15: ; the pipelines
    CLS x0, NSString
    ADR x2, rt_source
    MSG "stringWithUTF8String:"
    mov x22, x0
    CLS x0, MTLCompileOptions
    MSG "new"
    mov x23, x0
    mov x0, x20
    mov x2, x22
    mov x3, x23
    str xzr, [sp]
    mov x4, sp
    MSG "newLibraryWithSource:options:error:"
    mov x22, x0
    mov x0, x23
    bl _objc_release
    mov x0, x22
    CSTR x9, "ray tracing: the shaders do not compile\n"
    cbz x0, 8f
    mov x22, x0
    ADR x9, _hr_library
    str x0, [x9]
    ADR x26, pipe_list
    mov w23, #0
2:  CLS x0, MTLRenderPipelineDescriptor
    MSG "new"
    mov x24, x0
    ldr x0, [x26]
    bl hr_function
    mov x25, x0
    mov x2, x0
    mov x0, x24
    MSG "setVertexFunction:"
    mov x0, x25
    bl _objc_release
    ldr x0, [x26, #8]
    bl hr_function
    mov x25, x0
    mov x2, x0
    mov x0, x24
    MSG "setFragmentFunction:"
    mov x0, x25
    bl _objc_release
    mov x0, x24
    mov x2, #252                    ; Depth32Float
    MSG "setDepthAttachmentPixelFormat:"
    mov x0, x24
    MSG "colorAttachments"
    mov x27, x0
    ldr x9, [x26, #16]
    cmp x9, #INTO_G
    b.eq 21f
    cmp x9, #INTO_NEAR
    b.ne 23f
21: mov w19, #0
22: mov x0, x27
    mov x2, x19
    MSG "objectAtIndexedSubscript:"
    mov x25, x0
    ADR x9, pic_list
    mov w10, #12
    umull x10, w19, w10
    ldr w2, [x9, x10]
    MSG "setPixelFormat:"
    ldr x9, [x26, #16]              ; terrain and beings leave the water alone, and it leaves the rest
    cmp x9, #INTO_NEAR
    cset w10, eq
    cmp w19, #PIC_WATER
    cset w11, eq
    cmp w10, w11
    mov w2, #15
    csel w2, w2, wzr, eq
    mov x0, x25
    MSG "setWriteMask:"
    add w19, w19, #1
    cmp w19, #NUM_G
    b.ne 22b
    ldr x9, [x26, #16]
    cmp x9, #INTO_NEAR
    b.ne 25f
    mov x0, x25
    mov w2, #1
    MSG "setBlendingEnabled:"
    mov x0, x25
    mov x2, #4                      ; max
    MSG "setRgbBlendOperation:"
    mov x0, x25
    mov x2, #4
    MSG "setAlphaBlendOperation:"
    b 25f
23: mov x0, x27
    mov x2, #0
    MSG "objectAtIndexedSubscript:"
    mov x25, x0
    ldr x9, [x26, #16]
    cmp x9, #INTO_WORLD
    ccmp x9, #INTO_MOUTH, #4, ne
    mov w2, #PF_HDR
    mov w10, #80
    csel w2, w2, w10, eq
    MSG "setPixelFormat:"
    ldr x9, [x26, #16]
    cmp x9, #INTO_BLEND
    b.lo 25f
    mov x0, x25                     ; as gfx.s
    mov w2, #1
    MSG "setBlendingEnabled:"
    mov x0, x25
    mov x2, #4
    MSG "setSourceRGBBlendFactor:"
    mov x0, x25
    mov x2, #5
    MSG "setDestinationRGBBlendFactor:"
    mov x0, x25
    mov x2, #14
    MSG "setWriteMask:"
25:
    mov x0, x20
    mov x2, x24
    str xzr, [sp]
    mov x3, sp
    MSG "newRenderPipelineStateWithDescriptor:error:"
    CSTR x9, "ray tracing: no pipeline\n"
    cbz x0, 8f
    add x9, x28, #H_PIPES
    str x0, [x9, w23, uxtw #3]
    mov x0, x24
    bl _objc_release
    add x26, x26, #24
    add w23, w23, #1
    cmp w23, #NUM_HP
    b.ne 2b
    ADR x26, kernel_list
3:  ldr x0, [x26], #8
    mov w1, #0
    bl hr_kernel
    mov x25, x0
    mov x2, x0
    mov x0, x20
    str xzr, [sp]
    mov x3, sp
    MSG "newComputePipelineStateWithFunction:error:"
    CSTR x9, "ray tracing: no kernel\n"
    cbz x0, 8f
    add x9, x28, #H_PIPES
    str x0, [x9, w23, uxtw #3]
    mov x0, x25
    bl _objc_release
    add w23, w23, #1
    cmp w23, #HK_PANE               ; the others: glass_ready
    b.ne 3b
    mov x0, x20
    MOV32 w2, 4*UNIFORM_BYTES
    mov x3, #0
    MSG "newBufferWithLength:options:"
    CSTR x9, "ray tracing: no memory\n"
    cbz x0, 8f
    str x0, [x28, #H_UNI]
    MSG "contents"
    str x0, [x28, #H_UNIP]
    ; what the air is worked out into
    mov x0, x20
    MOV32 w2, AIR_BYTES
    mov x3, #0
    MSG "newBufferWithLength:options:"
    CSTR x9, "ray tracing: no memory\n"
    cbz x0, 8f
    str x0, [x28, #H_AIR]
    mov w0, #SKY_W
    mov w1, #SKY_H
    mov w2, #0
    mov w3, #3                      ; read and write
    mov w4, #PF_HDR
    bl picture
    CSTR x9, "ray tracing: no memory\n"
    cbz x0, 8f
    str x0, [x28, #H_SKY]
    ; indices for meshes of one kind of quads
    mov x0, x20
    MOV32 w2, STATIC_QUADS*24
    mov x3, #0
    MSG "newBufferWithLength:options:"
    CSTR x9, "ray tracing: no memory\n"
    cbz x0, 8f
    str x0, [x28, #H_IB]
    MSG "contents"
    mov w9, #0
    MOV32 w13, STATIC_QUADS*4
4:  add w10, w9, #1
    add w11, w9, #2
    add w12, w9, #3
    stp w9, w10, [x0]
    stp w11, w9, [x0, #8]
    stp w11, w12, [x0, #16]
    add x0, x0, #24
    add w9, w9, #4
    cmp w9, w13
    b.ne 4b
    ; what every command buffer of the queue may use by address
    CLS x0, MTLResidencySetDescriptor
    MSG "new"
    mov x24, x0
    mov x2, #MAXE/2
    MSG "setInitialCapacity:"
    mov x0, x20
    mov x2, x24
    str xzr, [sp]
    mov x3, sp
    MSG "newResidencySetWithDescriptor:error:"
    CSTR x9, "ray tracing: no residency set\n"
    cbz x0, 8f
    str x0, [x28, #H_SET]
    mov x2, x0
    mov x0, x21
    MSG "addResidencySet:"
    mov x0, x24
    bl _objc_release
    mov x0, x20
    MSG "newFence"
    str x0, [x28, #H_FENCE]
    ADR x9, _hr_on
    mov w10, #1
    str w10, [x9]
    ADR x9, _hr_live
    str w10, [x9]
    ADR x9, _gfx_world_format
    mov w10, #PF_HDR
    str w10, [x9]
    b 9f
8:  mov x19, x9                     ; not without a word, and the game goes on as without it
    ldr x0, [sp]
    cbz x0, 81f
    MSG "localizedDescription"
    MSG "UTF8String"
    bl _rt_log
81: mov x9, x19
7:  mov x0, x9
    bl _rt_log
9:  LEAVE

; picture(w0 width, w1 height, w2 1 = with all levels, w3 usage, w4 format) -> texture of the GPU's own, retained, or NULL. x28 = hr
.p2align 2
picture:
    ENTER
    mov w19, w3
    mov w9, w4
    mov w3, w0
    mov w4, w1
    mov w5, w2
    CLS x0, MTLTextureDescriptor
    mov w2, w9
    MSG "texture2DDescriptorWithPixelFormat:width:height:mipmapped:"
    mov x20, x0
    mov x2, #2                      ; private
    MSG "setStorageMode:"
    mov x0, x20
    mov w2, w19
    MSG "setUsage:"
    ldr x0, [x28, #H_DEV]
    mov x2, x20
    MSG "newTextureWithDescriptor:"
    LEAVE

; ---------------------------------------------------------------- meshes

; HEAD t, key: t = address of the place in `heads`. Clobbers x17
.macro HEAD t, key
    MOV64 \t, 0x9e3779b97f4a7c15
    mul \t, \t, \key
    lsr \t, \t, #64-HEADS_LOG
    ADR x17, heads
    add \t, x17, \t, lsl #2
.endm

; retire(x0 object or NULL, w1 1 = in the residency set): gives it up once the frames so far are done. Leaf, x9-x13
.p2align 2
retire:
    cbz x0, 1f
    ADR x9, hr
    ldr w10, [x9, #H_RHEAD]
    add w11, w10, #1
    str w11, [x9, #H_RHEAD]
    and w10, w10, #MAXR-1
    ADR x12, retired
    add x12, x12, x10, lsl #4
    ADR x13, _gfx_submits
    ldr w13, [x13]
    str x0, [x12]
    stp w13, w1, [x12, #8]
1:  ret

; _hr_free(x0 handle or NULL): _gfx_mesh_free while _hr_live
FN _hr_free
    cbz x0, 9f
    HEAD x9, x0
    ADR x15, meshes
1:  ldr w10, [x9]                   ; x9 = where the number stands
    cbz w10, 8f
    add x11, x15, x10, lsl #E_SHIFT
    ldr x12, [x11, #E_KEY]
    cmp x12, x0
    b.eq 2f
    add x9, x11, #E_NEXT
    b 1b
2:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x11
    ldr w12, [x11, #E_NEXT]
    str w12, [x9]
    ADR x20, hr
    ldr w12, [x20, #H_UNUSED]
    str w12, [x11, #E_NEXT]
    str w10, [x20, #H_UNUSED]
    str xzr, [x11, #E_KEY]
    ADR x9, _hr_gen
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ldr x14, [x11, #E_BLAS]         ; none: water without glass
    cbz x14, 3f
    ADR x9, _hr_stats
    ldp w10, w12, [x9]
    ldr w13, [x11, #E_QUADS]
    sub w10, w10, #1
    sub w12, w12, w13
    stp w10, w12, [x9]
3:  cmp x14, #0
    cset w1, ne
    bl retire                       ; the mesh itself
    ldr x0, [x19, #E_BLAS]
    bl retire
    ldr x0, [x19, #E_LIST]
    bl retire
    ADR x9, meshes
    sub x9, x19, x9
    lsr x9, x9, #E_SHIFT-3
    ADR x10, mesh_lamps
    add x10, x10, x9
    ldr x0, [x10]
    str xzr, [x10]
    bl _free
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
9:  ret
8:  b _objc_release                 ; never seen here: command buffers hold what they draw

; release_old(): what no frame can use any more. x28 = hr
.p2align 2
release_old:
    ENTER
    ADR x9, _gfx_submits
    ldr w19, [x9]
    ADR x20, retired
1:  ldp w9, w10, [x28, #H_RHEAD]
    cmp w9, w10
    b.eq 9f
    and w11, w10, #MAXR-1
    add x21, x20, x11, lsl #4
    ldp w11, w12, [x21, #8]
    sub w11, w19, w11
    cmp w11, #KEEP
    b.lt 9f
    add w10, w10, #1
    str w10, [x28, #H_RTAIL]
    cbz w12, 2f
    ldr x2, [x21]
    ldr x0, [x28, #H_SET]
    MSG "removeAllocation:"
    mov w9, #1
    str w9, [x28, #H_DIRTY]
2:  ldr x0, [x21]
    bl _objc_release
    b 1b
9:  LEAVE

; _hr_rest(): a frame while rays pause (rtmend.s)
FN _hr_rest
    ENTER
    ADR x28, hr
    bl release_old
    bl settle
    LEAVE

; _hr_queue(x0 MTLCommandQueue): the frames go there from now on
FN _hr_queue
    ENTER
    ADR x28, hr
    ldr x2, [x28, #H_SET]
    MSG "addResidencySet:"
    ldr x0, [x28, #H_FENCE]
    mov w1, #0
    bl retire
    ldr x0, [x28, #H_DEV]
    MSG "newFence"
    str x0, [x28, #H_FENCE]
    LEAVE

; _hr_forget(): what rays meet, and all that is known of the frame before: a frame that was given up may have left any of it half made. The
; next frames build it anew. Only when no frame with rays is on its way
FN _hr_forget
    ENTER
    ADR x28, hr
    mov w19, #1
1:  ldr w9, [x28, #H_NEXTE]
    cmp w19, w9
    b.hs 4f
    ADR x20, meshes
    add x20, x20, x19, lsl #E_SHIFT
    ldr x21, [x20, #E_KEY]
    cbz x21, 3f
    str xzr, [x20, #E_KEY]
    ldr x22, [x20, #E_BLAS]
    cbz x22, 2f
    ldr x0, [x28, #H_SET]           ; the mesh itself lives on
    mov x2, x21
    MSG "removeAllocation:"
    ldr x0, [x28, #H_SET]
    mov x2, x22
    MSG "removeAllocation:"
    ldr x2, [x20, #E_LIST]
    cbz x2, 2f
    ldr x0, [x28, #H_SET]
    MSG "removeAllocation:"
2:  mov x0, x22
    bl _objc_release
    ldr x0, [x20, #E_LIST]
    bl _objc_release
    ADR x9, mesh_lamps
    ldr x0, [x9, x19, lsl #3]
    str xzr, [x9, x19, lsl #3]
    bl _free
3:  add w19, w19, #1
    b 1b
4:  ADR x0, heads
    mov x1, #4 << HEADS_LOG
    bl _bzero
    ADR x9, _hr_stats
    str xzr, [x9]
    str wzr, [x28, #H_UNUSED]
    mov w9, #1
    str w9, [x28, #H_NEXTE]
    str w9, [x28, #H_DIRTY]
    str w9, [x28, #H_PENDING]
    str xzr, [x28, #H_NOW]
    mov w10, #-1
    str w10, [x28, #H_DIM]          ; land() finds another dimension then: its heights and all that is eased begin anew
    ADR x9, through                 ; also if he has just come through a wormhole
    str wzr, [x9]
    add x9, x28, #H_B
    ldr w10, [x9, #BE_THERE]
    str w10, [x9, #BE_FRESH]
    str xzr, [x9, #BE_QUADS]        ; the quads of a frame long gone
    str wzr, [x9, #BE_COUNT]
    LEAVE

; geometry(x0 mesh, x1 index buffer, x2 offset in it, w3 1 = u32 indices, w4 quads, w5 1 = solid) -> descriptor of the pool
.p2align 2
geometry:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    CLS x0, MTLAccelerationStructureTriangleGeometryDescriptor
    MSG "descriptor"
    mov x25, x0
    mov x2, x19
    MSG "setVertexBuffer:"
    mov x0, x25
    mov x2, #17                     ; Short3: MV_X, MV_Y, MV_Z
    MSG "setVertexFormat:"
    mov x0, x25
    mov x2, #MV_SIZE
    MSG "setVertexStride:"
    mov x0, x25
    mov x2, x20
    MSG "setIndexBuffer:"
    mov x0, x25
    mov x2, x21
    MSG "setIndexBufferOffset:"
    mov x0, x25
    mov w2, w22
    MSG "setIndexType:"
    mov x0, x25
    lsl w2, w23, #1
    MSG "setTriangleCount:"
    mov x0, x25
    mov w2, w24
    MSG "setOpaque:"
    mov x0, x25
    LEAVE

; make_mesh(x0 handle, w1 quads, x2 out {structure, descriptor}, w3 0, or 1 + how many quads _hp_glass has marked: only these) -> w0 its
; number, x1 scratch bytes; w0 = 0 without memory. Without any marked quad it gets a number and no structure. x28 = hr
.p2align 2
make_mesh:
    ENTER 64                        ; geometries [0], sizes [16], solid address [40], cutout address [48]
    mov x19, x0
    MOV32 w9, STATIC_QUADS
    cmp w1, w9
    csel w20, w1, w9, lo
    mov x27, x2
    str w3, [sp, #56]
    ; an entry
    ldr w21, [x28, #H_UNUSED]
    ADR x9, meshes
    cbz w21, 1f
    add x22, x9, x21, lsl #E_SHIFT
    ldr w10, [x22, #E_NEXT]
    str w10, [x28, #H_UNUSED]
    b 2f
1:  ldr w21, [x28, #H_NEXTE]
    MOV32 w10, MAXE
    cmp w21, w10
    b.hs 8f
    add x22, x9, x21, lsl #E_SHIFT
    add w10, w21, #1
    str w10, [x28, #H_NEXTE]
2:  stp xzr, xzr, [x22, #E_SOLID]
    stp xzr, xzr, [sp]
    str xzr, [x22, #E_LIST]
    str xzr, [x22, #E_BLAS]
    str w20, [x22, #E_QUADS]
    ldr w24, [sp, #56]
    cbnz w24, Lmesh_glass
    ; how many cutouts
    mov x0, x19
    MSG "contents"
    mov x23, x0
    mov w24, #0
    mov w9, w20
    add x10, x0, #MV_FLAGS
3:  ldrb w11, [x10], #4*MV_SIZE
    ubfx w11, w11, #3, #1           ; MVF_CUTOUT
    add w24, w24, w11
    subs w9, w9, #1
    b.ne 3b
    mov w26, #1                     ; geometries
    cbz w24, 5f
    cmp w24, w20
    b.eq 5f
    mov w9, #LIST_QUADS
    cmp w20, w9
    b.hi 5f                         ; all asked for holes: right, only slower
    ; both kinds: a list of its own, the solid ones first
    ldr x0, [x28, #H_DEV]
    add w2, w20, w20, lsl #1
    lsl w2, w2, #2
    mov x3, #0
    MSG "newBufferWithLength:options:"
    cbz x0, 7f
    str x0, [x22, #E_LIST]
    MSG "contents"
    sub w9, w20, w24
    add w9, w9, w9, lsl #1
    lsl w25, w9, #2                 ; where the cutouts begin
    add x10, x0, x25
    add x12, x23, #MV_FLAGS
    movi v1.8h, #4
    ADR x9, quad_ix
    ldr q0, [x9]
    mov w13, w20
4:  ldrb w11, [x12], #4*MV_SIZE
    tst w11, #MVF_CUTOUT
    csel x14, x10, x0, ne
    str d0, [x14]
    mov v2.s[0], v0.s[2]
    str s2, [x14, #8]
    add x15, x14, #12
    csel x10, x15, x10, ne
    csel x0, x0, x15, ne
    add v0.8h, v0.8h, v1.8h
    subs w13, w13, #1
    b.ne 4b
    ldr x0, [x22, #E_LIST]
    MSG "gpuAddress"
    add x9, x0, x25
    stp x0, x9, [x22, #E_SOLID]
    mov x0, x19
    ldr x1, [x22, #E_LIST]
    mov x2, #0
    mov w3, #0
    sub w4, w20, w24
    mov w5, #1
    bl geometry
    str x0, [sp]
    mov x0, x19
    ldr x1, [x22, #E_LIST]
    mov x2, x25
    mov w3, #0
    mov w4, w24
    mov w5, #0
    bl geometry
    str x0, [sp, #8]
    mov w26, #2
    b 6f
5:  mov x0, x19
    ldr x1, [x28, #H_IB]
    mov x2, #0
    mov w3, #1
    mov w4, w20
    cmp w24, #0
    cset w5, eq
    bl geometry
    str x0, [sp]
6:  CLS x0, NSArray
    mov x2, sp
    mov x3, x26
    MSG "arrayWithObjects:count:"
    mov x23, x0
    CLS x0, MTLPrimitiveAccelerationStructureDescriptor
    MSG "descriptor"
    mov x24, x0
    mov x2, x23
    MSG "setGeometryDescriptors:"
    mov x0, x24
    mov x2, #MESH_USAGE
    MSG "setUsage:"
    ldr x0, [x28, #H_DEV]
    mov x2, x24
    add x8, sp, #16
    MSG "accelerationStructureSizesWithDescriptor:"
    ldr x0, [x28, #H_DEV]
    ldr x2, [sp, #16]
    MSG "newAccelerationStructureWithSize:"
    cbz x0, 7f
    str x0, [x22, #E_BLAS]
    stp x0, x24, [x27]
    MSG "gpuResourceID"
    str x0, [x22, #E_ID]
    mov x0, x19
    MSG "gpuAddress"
    str x0, [x22, #E_VERTS]
    ; all three may be used by address from now on. The frame that lists the mesh holds its structure, the stream the mesh
    ldr x0, [x28, #H_SET]
    mov x2, x19
    MSG "addAllocation:"
    ldr x0, [x28, #H_SET]
    ldr x2, [x22, #E_BLAS]
    MSG "addAllocation:"
    ldr x2, [x22, #E_LIST]
    cbz x2, 61f
    ldr x0, [x28, #H_SET]
    MSG "addAllocation:"
61: mov w9, #1
    str w9, [x28, #H_DIRTY]
    str x19, [x22, #E_KEY]
    HEAD x9, x19
    ldr w10, [x9]
    str w10, [x22, #E_NEXT]
    str w21, [x9]
    ADR x9, _hr_stats
    ldp w10, w11, [x9]
    add w10, w10, #1
    add w11, w11, w20
    stp w10, w11, [x9]
    mov w0, w21
    ldr x1, [sp, #24]               ; buildScratchBufferSize is the second of the three
    LEAVE
Lmesh_glass:
    subs w24, w24, #1
    b.eq 74f
    str w24, [x22, #E_QUADS]
    mov w20, w24
    ldr x0, [x28, #H_DEV]
    add w2, w24, w24, lsl #1
    lsl w2, w2, #2
    mov x3, #0
    MSG "newBufferWithLength:options:"
    cbz x0, 7f
    str x0, [x22, #E_LIST]
    MSG "contents"
    mov x23, x0
    mov x0, x19
    MSG "contents"
    add x12, x0, #3*MV_SIZE+MV_TINT
    movi v1.8h, #4
    ADR x9, quad_ix
    ldr q0, [x9]
    mov w13, w24
71: ldrb w11, [x12], #4*MV_SIZE
    sub w11, w11, #6 << 5           ; a mark of glass, and not 255
    cmp w11, #63
    b.hs 72f
    str d0, [x23], #8
    st1 {v0.s}[2], [x23], #4
    subs w13, w13, #1
    b.eq 73f
72: add v0.8h, v0.8h, v1.8h
    b 71b
73: ldr x0, [x22, #E_LIST]
    MSG "gpuAddress"
    str x0, [x22, #E_SOLID]
    mov x0, x19
    ldr x1, [x22, #E_LIST]
    mov x2, #0
    mov w3, #0
    mov w4, w24
    mov w5, #0
    bl geometry
    str x0, [sp]
    mov w2, #0                      ; or the light goes through some of it twice
    MSG "setAllowDuplicateIntersectionFunctionInvocation:"
    mov w26, #1
    b 6b
74: str x19, [x22, #E_KEY]          ; so that nobody looks for glass there again
    HEAD x9, x19
    ldr w10, [x9]
    str w10, [x22, #E_NEXT]
    str w21, [x9]
    mov w0, w21
    mov x1, #0
    LEAVE
7:  ldr x0, [x22, #E_LIST]
    bl _objc_release
    ldr w9, [x28, #H_UNUSED]
    str w9, [x22, #E_NEXT]
    str w21, [x28, #H_UNUSED]
8:  mov w0, #0
    LEAVE
.section __TEXT,__const
.p2align 4
quad_ix: .short 0, 1, 2, 0, 2, 3, 0, 0
.text

; ---------------------------------------------------------------- a frame

; room(x0 RG*, w1 instances): makes it large enough. -> w0 0 without memory. x28 = hr
.p2align 2
room:
    ENTER 32
    mov x19, x0
    orr w1, w1, #1                  ; for none too: their number is written behind them
    mov w20, w1
    ldr x9, [x19, #RG_LAMPS]
    cbnz x9, 1f
    ldr x0, [x28, #H_DEV]
    MOV32 w2, LP_SIZE
    mov x3, #0
    MSG "newBufferWithLength:options:"
    cbz x0, 9f
    str x0, [x19, #RG_LAMPS]
    MSG "contents"
    str x0, [x19, #RG_LAMPSP]
1:  mov w1, w20
    ldr w9, [x19, #RG_CAP]
    cmp w1, w9
    b.ls 8f
    add w20, w1, w1, lsr #2
    add w20, w20, #4095
    and w20, w20, #~4095
    ; the old ones may be in use. The top level and its data are not in the residency set: each frame binds them
    ldr x0, [x19, #RG_TOP]
    mov w1, #0
    bl retire
    ldr x0, [x19, #RG_SCRATCH]
    bl retire
    ldr x0, [x19, #RG_INST]
    bl retire
    ldr x0, [x19, #RG_SECS]
    bl retire
    stp xzr, xzr, [x19, #RG_TOP]
    stp xzr, xzr, [x19, #RG_INST]
    stp xzr, xzr, [x19, #RG_SECS]
    str wzr, [x19, #RG_CAP]
    ldr x0, [x28, #H_DEV]
    mov w9, #IN_SIZE
    umull x2, w20, w9
    add x2, x2, #16
    mov x3, #0
    MSG "newBufferWithLength:options:"
    cbz x0, 9f
    str x0, [x19, #RG_INST]
    MSG "contents"
    str x0, [x19, #RG_INSTP]
    ldr x0, [x28, #H_DEV]
    lsl x2, x20, #5                 ; RS_SIZE
    mov x3, #0
    MSG "newBufferWithLength:options:"
    cbz x0, 9f
    str x0, [x19, #RG_SECS]
    MSG "contents"
    str x0, [x19, #RG_SECSP]
    mov x0, x19
    mov w1, w20
    bl top_descriptor
    mov x2, x0
    ldr x0, [x28, #H_DEV]
    mov x8, sp
    MSG "accelerationStructureSizesWithDescriptor:"
    ldr x0, [x28, #H_DEV]
    ldr x2, [sp]
    str x2, [x19, #RG_BYTES]
    MSG "newAccelerationStructureWithSize:"
    cbz x0, 9f
    str x0, [x19, #RG_TOP]
    ldr x0, [x28, #H_DEV]
    ldp x2, x9, [sp, #8]            ; to build it, to refit it
    cmp x2, x9
    csel x2, x2, x9, hs
    mov x3, #32                     ; private
    MSG "newBufferWithLength:options:"
    cbz x0, 9f
    str x0, [x19, #RG_SCRATCH]
    str w20, [x19, #RG_CAP]
8:  mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; top_descriptor(x0 RG*, w1 its room) -> descriptor of the pool
.p2align 2
top_descriptor:
    ENTER
    mov x19, x0
    mov w20, w1
    CLS x0, MTLIndirectInstanceAccelerationStructureDescriptor
    MSG "descriptor"
    mov x21, x0
    mov x2, #TOP_USAGE
    MSG "setUsage:"
    mov x0, x21
    ldr x2, [x19, #RG_INST]
    MSG "setInstanceDescriptorBuffer:"
    mov x0, x21
    mov x2, #IN_SIZE
    MSG "setInstanceDescriptorStride:"
    mov x0, x21
    mov x2, #3                      ; indirect: structures by their id
    MSG "setInstanceDescriptorType:"
    mov x0, x21
    mov w2, w20
    MSG "setMaxInstanceCount:"
    mov x0, x21
    ldr x2, [x19, #RG_INST]
    MSG "setInstanceCountBuffer:"
    mov x0, x21
    mov w9, #IN_SIZE
    umull x2, w20, w9
    MSG "setInstanceCountBufferOffset:"
    mov x0, x21
    LEAVE

; being_make(): the four structures of the beings and what they need, once. w0 0 without memory. x28 = hr
.p2align 2
being_make:
    ENTER 32
    add x20, x28, #H_B
    ldr x0, [x28, #H_DEV]
    mov x2, #NBE*256
    mov x3, #0
    MSG "newBufferWithLength:options:"
    cbz x0, 9f
    str x0, [x20, #BE_MOVE]
    MSG "contents"
    str x0, [x20, #BE_MOVEP]
    mov w0, #BE_MOST
    mov w1, #0
    bl being_descriptor
    mov x2, x0
    ldr x0, [x28, #H_DEV]
    mov x8, sp
    MSG "accelerationStructureSizesWithDescriptor:"
    ldr x0, [x28, #H_DEV]
    ldr x2, [sp, #8]
    add x2, x2, #255
    and x2, x2, #~255
    str x2, [sp, #8]
    lsl x2, x2, #2                  ; the first time all four at once
    mov x3, #32
    MSG "newBufferWithLength:options:"
    cbz x0, 9f
    str x0, [x20, #BE_SCRATCH]
    mov w21, #0
1:  ldr x0, [x28, #H_DEV]
    ldr x2, [sp]
    MSG "newAccelerationStructureWithSize:"
    cbz x0, 9f
    str x0, [x20, x21, lsl #3]
    mov x22, x0
    MSG "gpuResourceID"
    add x9, x20, #BE_ID
    str x0, [x9, x21, lsl #3]
    ldr x0, [x28, #H_SET]
    mov x2, x22
    MSG "addAllocation:"
    add w21, w21, #1
    cmp w21, #NBE
    b.ne 1b
    mov w9, #1
    str w9, [x28, #H_DIRTY]
    str w9, [x28, #H_PENDING]       ; the top level has to be made anew
    stp w9, w9, [x20, #BE_THERE]
9:  LEAVE

; being_descriptor(w0 quads, w1 which of the four) -> descriptor of the pool. x28 = hr
.p2align 2
being_descriptor:
    ENTER 16
    mov w20, w0
    mov w21, w1
    CLS x0, MTLAccelerationStructureTriangleGeometryDescriptor
    MSG "descriptor"
    mov x19, x0
    add x22, x28, #H_B
    ldr x2, [x22, #BE_QUADS]
    MSG "setVertexBuffer:"
    mov x0, x19
    ldr x2, [x22, #BE_OFFSET]
    MSG "setVertexBufferOffset:"
    mov x0, x19
    mov x2, #30                     ; Float3
    MSG "setVertexFormat:"
    mov x0, x19
    mov x2, #EV_SIZE
    MSG "setVertexStride:"
    mov x0, x19
    ldr x2, [x28, #H_IB]
    MSG "setIndexBuffer:"
    mov x0, x19
    mov x2, #1
    MSG "setIndexType:"
    mov x0, x19
    lsl w2, w20, #1
    MSG "setTriangleCount:"
    mov x0, x19
    mov w2, #0                      ; pictures with holes
    MSG "setOpaque:"
    ldr x2, [x22, #BE_MOVE]
    cbz x2, 1f
    mov x0, x19
    MSG "setTransformationMatrixBuffer:"
    mov x0, x19
    lsl w2, w21, #8
    MSG "setTransformationMatrixBufferOffset:"
1:  str x19, [sp]
    CLS x0, NSArray
    mov x2, sp
    mov x3, #1
    MSG "arrayWithObjects:count:"
    mov x20, x0
    CLS x0, MTLPrimitiveAccelerationStructureDescriptor
    MSG "descriptor"
    mov x19, x0
    mov x2, x20
    MSG "setGeometryDescriptors:"
    mov x0, x19
    mov x2, #2                      ; quick to build
    MSG "setUsage:"
    mov x0, x19
    LEAVE

; being_build(): this frame's structure of them, if there are any. x19 = command buffer, x20 = const FP*, x28 = hr
.p2align 2
being_build:
    add x9, x28, #H_B
    ldr w10, [x9, #BE_COUNT]
    ldr w11, [x9, #BE_THERE]
    cbz w10, 9f
    cbz w11, 9f
    ENTER 16
    add x21, x28, #H_B
    bl settle
    ADR x9, _gfx_submits
    ldr w9, [x9]
    and w22, w9, #NBE-1             ; the last, or only one
    mov w23, w22
    ldr w9, [x21, #BE_FRESH]
    cbz w9, 1f
    mov w22, #NBE-1
    mov w23, #0
    str wzr, [x21, #BE_FRESH]
1:  mov x0, x19
    MSG "accelerationStructureCommandEncoder"
    mov x24, x0
    ldr x2, [x28, #H_FENCE]
    MSG "waitForFence:"
2:  ; from the camera to the anchor
    ldp w9, w10, [x28, #H_ANCHOR]
    ldr w11, [x28, #H_ANCHOR+8]
    ldp d0, d1, [x20, #FP_CAMX]
    ldr d2, [x20, #FP_CAMZ]
    scvtf d3, w9
    scvtf d4, w10
    scvtf d5, w11
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fcvt s0, d0
    fcvt s1, d1
    fcvt s2, d2
    ldr x9, [x21, #BE_MOVEP]
    add x9, x9, x23, lsl #8
    movi v3.2d, #0
    fmov s4, #1.0
    stp q3, q3, [x9]
    str s4, [x9]
    str s4, [x9, #16]
    str s4, [x9, #32]
    stp s0, s1, [x9, #36]
    str s2, [x9, #44]
    ldr w0, [x21, #BE_COUNT]
    mov w1, w23
    bl being_descriptor
    mov x3, x0
    ldr x2, [x21, x23, lsl #3]
    ldr x4, [x21, #BE_SCRATCH]
    mov x0, x4
    str x2, [sp]
    str x3, [sp, #8]
    MSG "length"
    lsr x5, x0, #2
    mul x5, x5, x23
    mov x0, x24
    ldp x2, x3, [sp]
    ldr x4, [x21, #BE_SCRATCH]
    MSG "buildAccelerationStructure:descriptor:scratchBuffer:scratchBufferOffset:"
    add w23, w23, #1
    cmp w23, w22
    b.ls 2b
    mov x0, x24
    ldr x2, [x28, #H_FENCE]
    MSG "updateFence:"
    mov x0, x24
    MSG "endEncoding"
    LEAVE
9:  ret

; being_top(): the frame's top level: that of H_NOW, or with beings a copy refitted to them. x19 = command buffer, x28 = hr
.p2align 2
being_top:
    ENTER
    str xzr, [x28, #H_TOP]
    add x21, x28, #H_B
    mov w25, #1
    ldr x22, [x28, #H_NOW]
    cbz x22, 9f
    ldr x9, [x22, #RG_TOP]
    str x9, [x28, #H_TOP]
    ldr w9, [x21, #BE_COUNT]
    ldr w10, [x22, #RG_BEINGS]
    cmp w9, #0
    ccmp w10, #0, #4, ne
    b.eq 9f
    ADR x9, _gfx_submits
    ldr w9, [x9]
    and w23, w9, #NBE-1
    add x26, x21, #BE_TOPS
    add x26, x26, x23, lsl #4
    ldr x9, [x26, #8]
    ldr x10, [x22, #RG_BYTES]
    cmp x9, x10
    b.hs 1f
    ldr x0, [x26]
    mov w1, #0
    bl retire
    stp xzr, xzr, [x26]
    ldr x0, [x28, #H_DEV]
    ldr x2, [x22, #RG_BYTES]
    MSG "newAccelerationStructureWithSize:"
    cbz x0, 9f
    ldr x9, [x22, #RG_BYTES]
    stp x0, x9, [x26]
1:  mov x0, x19
    MSG "accelerationStructureCommandEncoder"
    mov x24, x0
    ldr x2, [x28, #H_FENCE]
    MSG "waitForFence:"
    mov x0, x22
    ldr w1, [x22, #RG_CAP]
    bl top_descriptor
    mov x3, x0
    mov x0, x24
    ldp x2, x5, [x22, #RG_TOP]      ; and RG_SCRATCH
    ldr x4, [x26]
    mov x6, #0
    MSG "refitAccelerationStructure:descriptor:destination:scratchBuffer:scratchBufferOffset:"
    mov x0, x24
    ldr x2, [x28, #H_FENCE]
    MSG "updateFence:"
    mov x0, x24
    MSG "endEncoding"
    ldr x9, [x26]
    str x9, [x28, #H_TOP]
    mov w9, #2
    lsl w9, w9, w23
    orr w25, w25, w9
9:  add x9, x28, #H_U
    str w25, [x9, #RU_MASK]
    LEAVE

; _hr_prepass(x0 command buffer, x1 const FP*, x2 nothing, x3 the frame's buffer, x4 where in it the quads of FP_ENT are,
; w5 how many): brings the structures up to date, works out the frame's light. After _hr_begin and before the frame's encoder, while _hr_on
FN _hr_prepass
    ENTER 64                        ; of the entries of `found` so many are glass, the last ones [44]; out of _hp_glass [48]
    ADR x28, hr
    mov x19, x0
    mov x20, x1
    str wzr, [sp, #40]              ; the beings have their structure
    add x9, x28, #H_B
    mov w10, #BE_MOST
    cmp w5, w10
    csel w5, w5, w10, lo
    ; the last frame's, where they were
    ldp x10, x11, [x9, #BE_QUADS]
    ldr w12, [x9, #BE_COUNT]
    ldr w13, [x9, #BE_SELF]
    add x11, x11, x13, lsl #7
    subs w12, w12, w13
    csel w12, wzr, w12, ls
    cmp x10, #0
    csel x10, x3, x10, eq
    csel w12, wzr, w12, eq
    csel x11, xzr, x11, eq
    stp x10, x11, [x28, #H_OLDQ]
    lsl w12, w12, #2
    ucvtf s0, w12
    str s0, [x28, #H_U+RU_SHIFT+8]
    ADR x10, _hr_self
    ldr w10, [x10]
    str w10, [x9, #BE_SELF]
    stp x3, x4, [x9, #BE_QUADS]
    str w5, [x9, #BE_COUNT]
    mov x21, x4
    mov x0, x3
    MSG "gpuAddress"
    add x0, x0, x21
    add x9, x28, #H_U
    str x0, [x9, #RU_BEINGS]
    bl release_old
    add x9, x28, #H_B
    ldr w10, [x9, #BE_COUNT]
    ldr w11, [x9, #BE_THERE]
    cbz w10, 10f
    cbnz w11, 10f
    bl being_make
10:
    ldr d0, [x20, #FP_CAMX]
    ldr d1, [x20, #FP_CAMZ]
    fcvtms w9, d0
    fcvtms w10, d1
    asr w21, w9, #4
    asr w22, w10, #4
    ADR x9, _hr_gen
    ldr w23, [x9]
    ldp w9, w10, [x28, #H_SEEN]
    ldp w11, w12, [x28, #H_SEEN+8]  ; and H_PENDING
    cmp w9, w23
    ccmp w10, w21, #0, eq
    ccmp w11, w22, #0, eq
    ccmp w12, #0, #0, eq
    b.ne 13f
    ldr d0, [x20, #FP_CAMY]         ; or he has risen or fallen far within a chunk: the cells of lamps reach 128 blocks from the anchor, and
    fcvtms w9, d0                   ; lamps count to 100 from the camera, so it may be at most 28 above or below. From -8 on, below 24
    ldr w10, [x28, #H_ANCHOR+4]
    sub w9, w9, w10
    add w9, w9, #8
    cmp w9, #32
    b.lo Lpre_light
13: stp w23, w21, [x28, #H_SEEN]
    stp w22, wzr, [x28, #H_SEEN+8]
    ADR x0, found
    MOV32 w1, MAXE-1
    ldr w2, [x28, #H_NEAR]
    mov w3, #0
    bl _stream_solid
    mov w24, w0
    str wzr, [sp, #44]
    ldr w9, [x28, #H_NOGLASS]
    cbnz w9, 1f
    ADR x0, found
    mov w9, #SM_SIZE
    umaddl x0, w24, w9, x0
    MOV32 w1, MAXE-1
    sub w1, w1, w24
    ldr w2, [x28, #H_NEAR]
    mov w3, #1
    bl _stream_solid
    str w0, [sp, #44]
    add w24, w24, w0
1:
    ldr w9, [x28, #H_TURN]
    add w9, w9, #1
    and w9, w9, #RING-1
    add x25, x28, #H_RINGS
    add x25, x25, x9, lsl #RG_SHIFT
    mov x0, x25
    add w1, w24, #NBE
    bl room
    CSTR x9, "ray tracing: no memory for the instances"
    cbz w0, Lpre_panic
    ; The anchor: the camera's chunk, and its height in whole sections
    ldr d0, [x20, #FP_CAMY]
    fcvtms w9, d0
    and w9, w9, #~15
    lsl w10, w21, #4
    lsl w11, w22, #4
    stp w10, w9, [sp]
    str w11, [sp, #8]
    ldr x26, [x25, #RG_INSTP]
    ldr x27, [x25, #RG_SECSP]
    ADR x23, found
    mov w21, #0                     ; instances
    mov w22, #0                     ; builds
    str xzr, [sp, #16]              ; scratch bytes of them
    ldr w9, [x28, #H_BUDGET]
    str w9, [sp, #12]
    ldr x0, [x25, #RG_LAMPSP]
    mov x1, #LP_LAMPS
    bl _bzero
    str wzr, [x28, #H_NLAMPS]
    MOV32 w9, 0x4e6e6b28            ; 1e9: no glass yet
    dup v0.4s, w9
    fneg v1.4s, v0.4s
    mov v0.s[3], wzr
    add x9, x28, #H_U+RU_PANES
    stp q0, q1, [x9]
    add x9, x28, #H_U+RU_STAINS
    stp q0, q1, [x9]
    add x9, x28, #H_CLEAR
    stp q0, q1, [x9]
    ldr w9, [x28, #H_B+BE_THERE]
    str w9, [x25, #RG_BEINGS]
    cbz w9, 12f
    mov w9, #0
11: movi v0.2d, #0                  ; the four of the beings, in their place already
    fmov s1, #1.0
    stp q0, q0, [x26]
    stp q0, q0, [x26, #32]
    str s1, [x26]
    str s1, [x26, #16]
    str s1, [x26, #32]
    mov w10, #2
    lsl w10, w10, w9
    str w10, [x26, #IN_MASK]
    MOV32 w10, BE_USER
    str w10, [x26, #IN_USER]
    add x10, x28, #H_B+BE_ID
    ldr x10, [x10, x9, lsl #3]
    str x10, [x26, #IN_AS]
    add x26, x26, #IN_SIZE
    add w9, w9, #1
    cmp w9, #NBE
    b.ne 11b
12: cbz w24, Lpre_listed
Lpre_mesh:
    ldr x0, [x23, #SM_BUF]
    HEAD x9, x0
    ADR x15, meshes
    ldr w10, [x9]
1:  cbz w10, 2f
    add x11, x15, x10, lsl #E_SHIFT
    ldr x12, [x11, #E_KEY]
    cmp x12, x0
    b.eq 3f
    ldr w10, [x11, #E_NEXT]
    b 1b
2:  ; new: built now, if the frame has not enough to do already
    ldr w9, [sp, #12]
    cmp w22, #MAXB
    ccmp w9, #0, #4, lo
    b.gt 21f
    mov w9, #1
    str w9, [x28, #H_PENDING]
    b Lpre_next
21: ldr w1, [x23, #SM_QUADS]
    sub w9, w9, w1
    str w9, [sp, #12]
    MSG "contents"
    ldp w1, w2, [x23, #SM_QUADS]
    ldp w3, w4, [x23, #SM_Y]
    ldr w9, [sp, #44]
    cmp w24, w9
    b.ls 23f
    bl _hp_mark
    mov w3, #0
    b 24f
23: mov w9, #LIST_QUADS             ; glass. More than the indices reach: as if there were none
    cmp w1, w9
    b.hi 26f
    add x5, sp, #48
    bl _hp_glass
    add w3, w0, #1
    b 24f
26: mov w3, #1
24: ldr x0, [x23, #SM_BUF]
    ldr w1, [x23, #SM_QUADS]
    ADR x2, todo
    mov w9, #24
    umaddl x2, w22, w9, x2
    str x2, [sp, #24]
    bl make_mesh
    cbz w0, Lpre_next
    ADR x9, meshes
    add x11, x9, x0, lsl #E_SHIFT
    ldr x9, [x11, #E_BLAS]
    cbz x9, Lpre_next
    ldr x2, [sp, #24]
    ldr x9, [sp, #16]
    str x9, [x2, #16]
    add x9, x9, x1
    add x9, x9, #255
    and x9, x9, #~255
    str x9, [sp, #16]
    add w22, w22, #1
    ldr w9, [sp, #44]
    cmp w24, w9
    b.hi 25f
    ADR x9, mesh_box                ; its lamps have been found with the solid ones
    ldr q0, [sp, #48]
    str q0, [x9, x0, lsl #4]
    mov w10, w0
    b 3f
25: str w0, [sp, #24]
    ldp w0, w1, [x23, #SM_X]
    ldr w2, [x23, #SM_Z]
    bl _hl_scan
    ldr w10, [sp, #24]
    ADR x11, mesh_lamps
    str x0, [x11, x10, lsl #3]
    ADR x11, meshes
    add x11, x11, x10, lsl #E_SHIFT
3:  ldr x9, [x11, #E_BLAS]
    cbz x9, Lpre_next
    ADR x9, mesh_lamps
    ldr x0, [x9, x10, lsl #3]
    cbz x0, 31f
    str x11, [sp, #24]
    mov x1, x25
    ldp w9, w10, [sp]
    ldr w11, [sp, #8]
    ldp w2, w3, [x23, #SM_X]
    ldr w4, [x23, #SM_Z]
    sub w2, w2, w9
    sub w3, w3, w10
    sub w4, w4, w11
    bl gather
    ldr x11, [sp, #24]
31: ; the instance: a mesh in 1/256 block, moved to its place from the anchor
    ADR x9, c_scale
    ldr q0, [x9]
    str q0, [x26]                   ; the columns x, y, z of three floats
    stur q0, [x26, #16]
    str q0, [x26, #32]
    ldp w12, w13, [x23, #SM_X]
    ldr w14, [x23, #SM_Z]
    ldp w9, w10, [sp]
    sub w12, w12, w9
    sub w13, w13, w10
    ldr w9, [sp, #8]
    sub w14, w14, w9
    scvtf s1, w12
    scvtf s2, w13
    scvtf s3, w14
    stp s1, s2, [x26, #36]
    str s3, [x26, #44]
    mov w9, #1
    mov w10, w21
    ldr w12, [sp, #44]
    cmp w24, w12
    b.hi 32f
    mov w9, #PANE_MASK
    orr w10, w21, #PANE_USER
    ADR x14, meshes
    ADR x12, meshes                 ; its corners join those of all glass
    sub x12, x11, x12
    lsr x12, x12, #E_SHIFT-4
    ADR x13, mesh_box
    ldr q4, [x13, x12]
    sshll v5.4s, v4.4h, #0
    sshll2 v6.4s, v4.8h, #0
    scvtf v5.4s, v5.4s, #8
    scvtf v6.4s, v6.4s, #8
    mov v1.s[1], v2.s[0]
    mov v1.s[2], v3.s[0]
    mov v1.s[3], wzr
    fadd v5.4s, v5.4s, v1.4s
    fadd v6.4s, v6.4s, v1.4s
    add x12, x28, #H_U+RU_PANES
    ldp q2, q3, [x12]
    fmin v2.4s, v2.4s, v5.4s
    fmax v3.4s, v3.4s, v6.4s
    fmov s4, #1.0
    mov v2.s[3], v4.s[0]
    stp q2, q3, [x12]
    ADR x13, clear_far              ; near his chunk: also what is clear throws a shadow. He may go to its edge before the next list
    ldr s16, [x13]
    fcmp s16, #0.0
    b.eq 33f
    fmov s17, #16.0
    fadd s17, s17, s16
    fneg s16, s16
    fcmp s5, s17
    fccmp s6, s16, #8, le
    b.lt 33f
    mov s18, v5.s[2]
    mov s19, v6.s[2]
    fcmp s18, s17
    fccmp s19, s16, #8, le
    b.lt 33f
    orr w9, w9, #STAIN_MASK
    add x12, x28, #H_CLEAR
    ldp q2, q3, [x12]
    fmin v2.4s, v2.4s, v5.4s
    fmax v3.4s, v3.4s, v6.4s
    mov v2.s[3], v4.s[0]
    stp q2, q3, [x12]
33: ADR x13, mesh_box
    sub x14, x11, x14
    lsr x14, x14, #E_SHIFT-4
    add x13, x13, x14
    ldrh w13, [x13, #6]
    cmp w13, #512
    b.ne 32f
    orr w9, w9, #STAIN_MASK         ; and those of glass with a colour
    add x12, x28, #H_U+RU_STAINS
    ldp q2, q3, [x12]
    fmin v2.4s, v2.4s, v5.4s
    fmax v3.4s, v3.4s, v6.4s
    mov v2.s[3], v4.s[0]
    stp q2, q3, [x12]
32: stp wzr, w9, [x26, #IN_OPTIONS]
    stp wzr, w10, [x26, #IN_TABLE]
    ldr x9, [x11, #E_ID]
    str x9, [x26, #IN_AS]
    ldp x9, x10, [x11, #E_VERTS]
    ldr x12, [x11, #E_CUTOUT]
    stp x9, x10, [x27]
    stp x12, xzr, [x27, #16]
    add x26, x26, #IN_SIZE
    add x27, x27, #RS_SIZE
    add w21, w21, #1
Lpre_next:
    add x23, x23, #SM_SIZE
    subs w24, w24, #1
    b.ne Lpre_mesh
Lpre_listed:
    ldr s0, [x28, #H_U+RU_PANES+12]
    ldr s1, [x28, #H_U+RU_STAINS+12]
    add x9, x28, #H_HAVE
    stp s0, s1, [x9]
    str w21, [x28, #H_NINST]
    ADR x9, _hr_stats
    str w21, [x9, #8]
    ldr x9, [x25, #RG_INSTP]
    ldr w10, [x25, #RG_CAP]
    mov w11, #IN_SIZE
    umaddl x9, w10, w11, x9
    ldr w10, [x25, #RG_BEINGS]
    add w10, w21, w10, lsl #2       ; NBE
    str w10, [x9]
    cbz w22, Lpre_top
    ; build them. Scratch memory by frame, four sets
    ADR x9, _hr_stats
    str w22, [x9, #12]
    ADR x9, _gfx_submits
    ldr w9, [x9]
    and w9, w9, #RING-1
    add x23, x28, #H_BSCR
    add x23, x23, x9, lsl #4
    ldr x24, [sp, #16]
    ldr x9, [x23, #8]
    cmp x24, x9
    b.ls 5f
    ldr x0, [x23]
    mov w1, #0
    bl retire
    add x24, x24, x24, lsr #2
    ldr x0, [x28, #H_DEV]
    mov x2, x24
    mov x3, #32
    MSG "newBufferWithLength:options:"
    stp x0, x24, [x23]
    CSTR x9, "ray tracing: no memory to build with"
    cbz x0, Lpre_panic
5:  bl settle
    mov x0, x19
    MSG "accelerationStructureCommandEncoder"
    mov x24, x0
    ldr x2, [x28, #H_FENCE]         ; or updateFence below forgets the frame before: what follows waits for this encoder alone
    MSG "waitForFence:"
    ADR x26, todo
6:  mov x0, x24
    ldp x2, x3, [x26]
    ldr x4, [x23]
    ldr x5, [x26, #16]
    MSG "buildAccelerationStructure:descriptor:scratchBuffer:scratchBufferOffset:"
    add x26, x26, #24
    subs w22, w22, #1
    b.ne 6b
    mov x0, x24
    ldr x2, [x28, #H_FENCE]
    MSG "updateFence:"
    mov x0, x24
    MSG "endEncoding"
Lpre_top:
    ldr d0, [sp]
    ldr w9, [sp, #8]
    str d0, [x28, #H_ANCHOR]
    str w9, [x28, #H_ANCHOR+8]
    bl being_build
    mov w9, #1
    str w9, [sp, #40]
    mov x0, x19
    MSG "accelerationStructureCommandEncoder"
    mov x24, x0
    ldr x2, [x28, #H_FENCE]
    MSG "waitForFence:"
    mov x0, x25
    ldr w1, [x25, #RG_CAP]
    bl top_descriptor
    mov x3, x0
    mov x0, x24
    ldp x2, x4, [x25, #RG_TOP]
    mov x5, #0
    MSG "buildAccelerationStructure:descriptor:scratchBuffer:scratchBufferOffset:"
    mov x0, x24
    ldr x2, [x28, #H_FENCE]
    MSG "updateFence:"
    mov x0, x24
    MSG "endEncoding"
    str x25, [x28, #H_NOW]
    ldr w9, [x28, #H_TURN]
    add w9, w9, #1
    str w9, [x28, #H_TURN]
Lpre_light:
    bl settle
    bl glass_ready
    ldr w9, [sp, #40]
    cbnz w9, 1f
    bl being_build
1:  bl being_top
    bl land
    bl within
    mov x0, x20
    bl light
    bl air
    LEAVE
Lpre_panic:
    mov x0, x9
    bl _rt_panic

; glass_ready(): the kernels for glass take about 50 MB, and over 2 s to compile the first time. macOS keeps what is compiled, and from then on they are
; there at once. So they are made and thrown away when it is clear that there is no glass about, without haste, and made to stay when glass comes
; near. Until all are there it is as if there were no glass. x28 = hr
.p2align 2
glass_ready:
    add x9, x28, #H_HAVE
    ldp s0, s1, [x9]
    ldr w9, [x28, #H_NOGLASS]
    cbnz w9, 2f
    add x9, x28, #H_GLASSK
    ldar w10, [x9]
    cmp w10, #1 + NUM_ALL - HK_PANE
    b.eq 2f
    add x11, x28, #H_WARM
    ldr w12, [x11]
    fcmp s0, #0.0
    movi d0, #0
    movi d1, #0
    b.eq 3f
    cbnz w10, 2f
    mov w10, #1
    str w10, [x9]
    mov w12, #WARM_AT
    str w12, [x11]
    mov x0, #25                     ; QOS_CLASS_USER_INITIATED
    mov w1, #HK_PANE
    b 4f
3:  ldr w13, [x28, #H_PENDING]
    cbnz w13, 2f
    cmp w12, #WARM_AT
    b.hs 2f
    add w12, w12, #1
    str w12, [x11]
    cmp w12, #WARM_AT
    b.ne 2f
    mov x0, #17                     ; QOS_CLASS_UTILITY
    mov w1, #HK_PANE | GLASS_WARM
4:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov w20, w1
    mov x1, #0
    bl _dispatch_get_global_queue
    mov x19, x0
1:  mov x0, x19
    mov w1, w20
    ADR x2, glass_kernel
    bl _dispatch_async_f
    add w20, w20, #1
    and w9, w20, #GLASS_WARM - 1
    cmp w9, #NUM_ALL
    b.ne 1b
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    movi d0, #0
    movi d1, #0
2:  str s0, [x28, #H_U+RU_PANES+12]
    str s1, [x28, #H_U+RU_STAINS+12]
    ret

; glass_kernel(x0 its number, + GLASS_WARM: not to stay): on a thread of dispatch
.p2align 2
glass_kernel:
    ENTER
    and w23, w0, #GLASS_WARM - 1
    and w24, w0, #GLASS_WARM
    bl _objc_autoreleasePoolPush
    mov x27, x0
    ADR x28, hr
    ldr x20, [x28, #H_DEV]
    ADR x9, _hr_library
    ldr x22, [x9]
    ADR x9, kernel_list
    sub w10, w23, #HK_SKY
    ldr x0, [x9, w10, uxtw #3]
    mov w1, #1
    bl hr_kernel
    cbz x0, 2f
    mov x25, x0
    mov x2, x0
    mov x0, x20
    mov x3, #0
    MSG "newComputePipelineStateWithFunction:error:"
    mov x21, x0
    mov x0, x25
    bl _objc_release
    cbz x21, 2f
    cbz w24, 1f
    mov x0, x21
    bl _objc_release
    b 3f
1:  add x9, x28, #H_PIPES
    str x21, [x9, w23, uxtw #3]
    add x9, x28, #H_GLASSK
    mov w10, #1
    ldaddal w10, w10, [x9]
    b 3f
2:  CSTR x0, "ray tracing: a kernel for glass is missing, it has no colour\n"
    bl _rt_log
3:  mov x0, x27
    bl _objc_autoreleasePoolPop
    LEAVE

; gather(x0 a section's lamps as of _hl_scan, x1 RG*, w2, w3, w4 its corner from the anchor): puts them into the cells they reach.
; Leaf but for the stack. x28 = hr
.p2align 2
gather:
.irp r, 2, 3, 4                     ; -LP_FAR <= corner < LP_FAR
    add w9, w\r, #LP_FAR
    cmp w9, #2*LP_FAR
    b.hs 9f
.endr
    stp x19, x20, [sp, #-32]!
    stp x21, x22, [sp, #16]
    ldr x1, [x1, #RG_LAMPSP]
    add x19, x1, #LP_LAMPS
    MOV32 w9, LP_CELLS
    add x20, x1, x9
    ldr w5, [x0], #8
    lsl w2, w2, #4                  ; everything in 1/16 block
    lsl w3, w3, #4
    lsl w4, w4, #4
    MOV32 w6, 0x3d800000
    fmov s16, w6
    ldr w6, [x28, #H_NLAMPS]
1:  mov w9, #LP_MOST
    cmp w6, w9
    b.hs 8f
    ldrb w9, [x0]
    ldrb w10, [x0, #1]
    ldrb w11, [x0, #2]
    ldrb w12, [x0, #3]              ; kind
    ldrb w13, [x0, #4]              ; level
    ldrb w14, [x0, #5]              ; many
    ldr x15, [x0, #8]
    MOV32 w16, LP_BLOCKS
    add x16, x1, x16
    str x15, [x16, x6, lsl #3]
    add x0, x0, #16
    add w9, w9, w2
    add w10, w10, w3
    add w11, w11, w4
    scvtf s0, w9
    scvtf s1, w10
    scvtf s2, w11
    fmul s0, s0, s16
    fmul s1, s1, s16
    fmul s2, s2, s16
    add x15, x19, x6, lsl #4
    stp s0, s1, [x15]
    str s2, [x15, #8]
    orr w12, w12, w13, lsl #8
    orr w12, w12, w14, lsl #16
    str w12, [x15, #12]
    ; reach, as rt_reach: 3/4 block a level, two more for many. In 1/16 block, then the cells: 128 of these each
    lsl w13, w13, #3
    add w13, w13, w13, lsr #1
    cmp w14, #1
    add w12, w13, #32
    csel w13, w12, w13, hi
.irp r, 9, 10, 11
    add w\r, w\r, #16*128           ; from the corner of all cells
.endr
.macro CELLS lo, hi, at
    subs \lo, \at, w13
    csel \lo, wzr, \lo, mi
    lsr \lo, \lo, #7
    add \hi, \at, w13
    lsr \hi, \hi, #7
    cmp \hi, #31
    mov w12, #31
    csel \hi, \hi, w12, lo
.endm
    CELLS w14, w15, w9
    CELLS w16, w17, w10
    CELLS w7, w8, w11
2:  mov w21, w16                    ; z in w7, y in w21, x in w22
3:  mov w22, w14
4:  orr w12, w22, w21, lsl #5
    orr w12, w12, w7, lsl #10
    ldrb w9, [x1, x12]
    cmp w9, #LP_ROOM
    b.hs 5f
    add w10, w9, #1
    strb w10, [x1, x12]
    add x11, x20, x12, lsl #6
    strh w6, [x11, x9, lsl #1]
5:  add w22, w22, #1
    cmp w22, w15
    b.ls 4b
    add w21, w21, #1
    cmp w21, w17
    b.ls 3b
    add w7, w7, #1
    cmp w7, w8
    b.ls 2b
    add w6, w6, #1
    subs w5, w5, #1
    b.ne 1b
8:  str w6, [x28, #H_NLAMPS]
    ldp x21, x22, [sp, #16]
    ldp x19, x20, [sp], #32
9:  ret

; settle(): commits what changed in the residency set. x28 = hr
.p2align 2
settle:
    ldr w9, [x28, #H_DIRTY]
    cbnz w9, 1f
    ret
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    str wzr, [x28, #H_DIRTY]
    ldr x0, [x28, #H_SET]
    MSG "commit"
    ldp x29, x30, [sp], #16
    ret

; within(): RU_WITHIN. The camera of the frame stands still there while he goes on (whcross.s). x28 = hr. Leaf
within:
    ADR x9, _wh_in
    ldr w9, [x9]
    ADR x10, _wh_at
    ldr q0, [x10]
    ADR x10, lastat
    ldr q1, [x10]
    ldr w11, [x10, #16]
    str q0, [x10]
    str w9, [x10, #16]
    and w11, w11, w9
    fsub v0.4s, v0.4s, v1.4s
    fmul v0.4s, v0.4s, v0.4s
    faddp v0.4s, v0.4s, v0.4s
    faddp s0, v0.2s
    fsqrt s0, s0
    movi d1, #0
    cmp w11, #0
    fcsel s0, s0, s1, ne
    str s0, [x28, #H_U+RU_WITHIN]
    ret

; land(): the heights, a few chunks of them. x28 = hr
.p2align 2
land:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w3, #LAND_CHUNKS
    ldr w9, [x28, #H_BUDGET]
    MOV32 w10, BUDGET
    cmp w9, w10
    mov w9, #MAP_DIM*MAP_DIM
    csel w3, w3, w9, ls             ; for pictures: all
    ADR x10, _dim_player
    ldr w10, [x10]
    ldr w11, [x28, #H_DIM]
    cmp w10, w11
    b.eq 7f
    str w10, [x28, #H_DIM]          ; another dimension, perhaps from one frame to the next: neither its land nor its light is that of before
    mov w3, w9
    mov w10, #-1
    str w10, [x28, #H_LANDAT]
    ADR x10, through
    ldr w9, [x10]
    str wzr, [x10]
    cbnz w9, 7f                     ; but for its light: _hr_exchange
    str wzr, [x28, #H_FRAMES]
7:  ldr x0, [x28, #H_LANDP]
    cbnz x0, 2f
    ldr x0, [x28, #H_DEV]
    MOV32 w2, LAND_SIZE
    mov x3, #0
    MSG "newBufferWithLength:options:"
    cbz x0, 8f
    str x0, [x28, #H_LAND]
    MSG "gpuAddress"                ; what is drawn asks for it by address (rtlod.metal)
    str x0, [x28, #H_U+RU_HEIGHTS]
    ldr x0, [x28, #H_SET]
    ldr x2, [x28, #H_LAND]
    MSG "addAllocation:"
    mov w9, #1
    str w9, [x28, #H_DIRTY]
    ldr x0, [x28, #H_LAND]
    MSG "contents"
    str x0, [x28, #H_LANDP]
    add x9, x0, #LAND_MOST          ; nothing yet
    movi v0.8h, #0x80, lsl #8
    mov w10, #512
1:  str q0, [x9], #16
    subs w10, w10, #1
    b.ne 1b
    mov w3, #MAP_DIM*MAP_DIM
2:  add x1, x0, #LAND_MOST
    add x2, x28, #H_LANDAT
    bl _stream_heights
    ldr w9, [x28, #H_NEAR]
    orr w0, w0, w9, lsl #16
    str w0, [x28, #H_U+RU_REACH]
    ldr x0, [x28, #H_LANDP]
    bl _wh_heights                  ; a portal that a wormhole has taken the place of throws no shadow
    ldr x9, [x28, #H_LANDP]
    add x9, x9, #LAND_MOST
    movi v0.8h, #0x80, lsl #8
    mov w10, #256
3:  ldp q1, q2, [x9], #32
    smax v0.8h, v0.8h, v1.8h
    smax v0.8h, v0.8h, v2.8h
    subs w10, w10, #1
    b.ne 3b
    smaxv h0, v0.8h
    smov w9, v0.h[0]
    scvtf s0, w9
    str s0, [x28, #H_U+RU_LAND+12]
    ; and those of distant terrain
    ADR x9, _lod_land
    ldr x2, [x9, #LAN_BUF]
    ldr w10, [x9, #LAN_ON]
    ldr s0, [x9, #LAN_HIGH]
    cmp x2, #0
    csel w10, w10, wzr, ne
    str s0, [x28, #H_U+RU_FARTOP]
    str w10, [x28, #H_U+RU_FARON]
    ldr x10, [x28, #H_FARBUF]
    cmp x2, x10
    b.eq 8f
    str x2, [x28, #H_FARBUF]        ; it comes once and stays
    ldr x0, [x28, #H_SET]
    MSG "addAllocation:"
    mov w9, #1
    str w9, [x28, #H_DIRTY]
    ldr x0, [x28, #H_FARBUF]
    MSG "gpuAddress"
    str x0, [x28, #H_U+RU_FAR]
8:  bl settle
    ldp x29, x30, [sp], #16
    ret

; light(x0 const FP*): fills RU. x28 = hr. Leaf
.p2align 2
light:
    add x1, x28, #H_U
    ldp d0, d1, [x0, #FP_CAMX]
    ldr d2, [x0, #FP_CAMZ]
    ldp w9, w10, [x28, #H_ANCHOR]
    ldr w11, [x28, #H_ANCHOR+8]
    scvtf d3, w9
    scvtf d4, w10
    scvtf d5, w11
    fsub d3, d0, d3
    fsub d4, d1, d4
    fsub d5, d2, d5
    fcvt s3, d3
    fcvt s4, d4
    fcvt s5, d5
    ldr s6, [x0, #FP_TIME]
    stp s3, s4, [x1, #RU_CAM]
    stp s5, s6, [x1, #RU_CAM+8]
    ; the time since the last frame, at most a tenth of a second
    ldr s7, [x28, #H_LAST]
    str s6, [x28, #H_LAST]
    fabd s7, s6, s7
    MOV32 w9, 0x3dcccccd
    fmov s16, w9
    fminnm s7, s7, s16
    ldr w9, [x28, #H_FRAMES]
    add w10, w9, #1
    str w10, [x28, #H_FRAMES]
    cmp w9, #8                      ; nothing is there yet to ease from
    cset w10, lo
    scvtf s16, w10
    ucvtf s17, w9
    stp s7, s16, [x1, #RU_STEP]
    str s17, [x1, #RU_STEP+12]
    ; the place in the world, a multiple of 256 taken away
    mov x9, #256
    scvtf d7, x9
.irp r, 0, 1, 2
    fdiv d3, d\r, d7
    frintm d3, d3
    fmsub d3, d3, d7, d\r
    fcvt s3, d3
    str s3, [x1, #RU_WORLD+4*\r]
.endr
    mov x9, #1024                   ; and for the heights
    scvtf d7, x9
.irp r, 0, 2
    fdiv d3, d\r, d7
    frintm d3, d3
    fmsub d3, d3, d7, d\r
    fcvt s3, d3
    str s3, [x1, #RU_LAND+4*\r]
.endr
    fcvt s3, d1
    str s3, [x1, #RU_LAND+4]
    fcvtms w9, d0
    fcvtms w10, d2
    and w9, w9, #~127
    and w10, w10, #~127
    stp w9, w10, [x1, #RU_BASE]
    scvtf d3, w9
    scvtf d4, w10
    fsub d3, d0, d3
    fsub d4, d2, d4
    fcvt s3, d3
    fcvt s4, d4
    stp s3, s4, [x1, #RU_PART]
    ; sun or moon, whichever is up
    ldr q0, [x0, #FP_SUNDIR]
    mov s1, v0.s[1]
    mov v6.16b, v0.16b
    fcmp s1, #0.0
    cset w9, ge
    fneg v2.4s, v0.4s
    fabs s1, s1                     ; how high
    b.ge 1f
    mov v0.16b, v2.16b
1:  scvtf s2, w9
    str s2, [x1, #RU_STEP+8]
    movi d3, #0                     ; no sky of the open air: the Nether, the End, in water or lava
    movi d5, #0
    movi d16, #0
    str xzr, [x1, #RU_MORE+4]
    ldr x10, [x0, #FP_SKY]
    cbz x10, 2f
    ldr w11, [x10, #SK_DRAW]
    tst w11, #DRAW_DISC
    b.eq 2f
    ldr s3, [x10, #SK_BODY]
    mov v5.16b, v3.16b
    fmov s4, #16.0                  ; all of it from 1/16 on: the air itself dims a low sun
    fmul s4, s4, s1
    fmov s7, #1.0
    fminnm s4, s4, s7
    fmul s3, s3, s4
    fmov s7, #1.0
    str s7, [x1, #RU_MORE+4]
    ldr s4, [x10, #SK_DIST]         ; the fog of water starts behind the eye
    fmov s17, #-8.0
    fcmp s4, s17
    fcsel s4, s7, s16, eq
    str s4, [x1, #RU_MORE+8]
    ldr s4, [x10, #SK_DIST+4]
    mov w11, #EYE_AIR
    scvtf s7, w11
    fcmp s4, s7
    fmov s7, #1.0
    fcsel s16, s7, s16, ge
2:  mov v0.s[3], v3.s[0]
    str q0, [x1, #RU_LIGHT]
    str s16, [x1, #RU_WORLD+12]
    ; the sun has jumped (/time set, a night slept through): nothing of before holds, as in the first frames
    ldr q18, [x1, #RU_SUN]
    fmul v18.4s, v18.4s, v6.4s
    fmul v19.4s, v6.4s, v6.4s
    mov v18.s[3], wzr
    mov v19.s[3], wzr
    faddp v18.4s, v18.4s, v19.4s
    faddp v18.4s, v18.4s, v18.4s    ; how far they agree, and whether there is one
    MOV32 w9, 0x3f7fdf3b            ; 0.9995
    fmov s16, w9
    mov s19, v18.s[1]
    fcmp s19, #0.0
    fccmp s18, s16, #0b0010, gt     ; none: as if they agreed
    b.pl 3f
    str wzr, [x28, #H_FRAMES]
3:  mov v6.s[3], v5.s[0]
    str q6, [x1, #RU_SUN]
    ret

; KERNEL n: the encoder x24 goes on with it
.macro KERNEL n
    mov x0, x24
    ldr x2, [x28, #H_PIPES + \n*8]
    MSG "setComputePipelineState:"
.endm
; KERNEL2 n, g, flag: n, or g when that is not 0. The way to it alone makes kernels slower, so those
; without have none of it
.macro KERNEL2 n, g, flag
    ldr w9, [x28, #\flag]
    ldr x2, [x28, #H_PIPES + \n*8]
    ldr x10, [x28, #H_PIPES + \g*8]
    cmp w9, #0
    csel x2, x2, x10, eq
    mov x0, x24
    MSG "setComputePipelineState:"
.endm
; TEX p, at: a picture for it
.macro TEX p, at
    mov x0, x24
    ldr x2, [x28, #\p]
    mov x3, #\at
    MSG "setTexture:atIndex:"
.endm

; run(w0 width, w1 height): a thread each, in groups of 8 by 8. x24 = encoder
.p2align 2
run:
    cmp w0, #1
    mov w12, #8
    csinc w12, w12, wzr, ne
    mov w13, w12
    b 1f
run_wide:                           ; w12 in a group, one below the other none
    mov w13, #1
1:  stp x29, x30, [sp, #-64]!
    mov x29, sp
    mov w9, w0
    mov w10, w1
    mov w11, #1
    stp x9, x10, [sp, #16]
    str x11, [sp, #32]
    stp x12, x13, [sp, #40]
    str x11, [sp, #56]
    mov x0, x24
    add x2, sp, #16
    add x3, sp, #40
    MSG "dispatchThreads:threadsPerThreadgroup:"
    ldp x29, x30, [sp], #64
    ret

; quarter(w0, w1 a full size): as run, for a quarter of it
.p2align 2
quarter:
    add w0, w0, #3
    lsr w0, w0, #2
    add w1, w1, #3
    lsr w1, w1, #2
    b run

; air(): the table of the air, the colours of the light. x19 = command buffer, x28 = hr
.p2align 2
air:
    ENTER
    mov x0, x19
    MSG "computeCommandEncoder"
    mov x24, x0
    add x2, x28, #H_U
    mov x3, #RU_SIZE
    mov x4, #5
    MSG "setBytes:length:atIndex:"
    mov x0, x24
    ldr x2, [x28, #H_AIR]
    mov x3, #0
    mov x4, #6
    MSG "setBuffer:offset:atIndex:"
    mov x0, x24
    ldr x2, [x28, #H_UNI]
    ldr x3, [x28, #H_UNIAT]
    mov x4, #1
    MSG "setBuffer:offset:atIndex:"
    TEX H_SKY, 0
    KERNEL HK_SKY
    mov w0, #SKY_W
    mov w1, #SKY_H
    bl run
    KERNEL HK_AIR
    mov w0, #1
    mov w1, #1
    bl run
    mov x0, x24
    MSG "endEncoding"
    LEAVE

; target(x0 colour attachment): the pictures, as large as its own asks for. x28 = hr
.p2align 2
target:
    ENTER 16
    MSG "texture"
    mov x20, x0
    MSG "width"
    mov w21, w0
    mov x0, x20
    MSG "height"
    mov w22, w0
    ldp w9, w10, [x28, #H_W]
    cmp w9, w21
    ccmp w10, w22, #0, eq
    b.ne 1f
    LEAVE
1:  stp w21, w22, [x28, #H_W]
    str wzr, [x28, #H_FRAMES]       ; there is no last picture
    ; the inner size: as asked for, or half from 2000 lines on, two thirds from 1200 on, all of it below. Even numbers
    ldr w23, [x28, #H_INNER]
    cbnz w23, 2f
    lsr w23, w22, #1
    cmp w22, #2000
    b.hs 2f
    lsl w9, w22, #1
    mov w10, #3
    udiv w23, w9, w10
    cmp w22, #1200
    csel w23, w23, w22, hs
2:  cmp w23, w22
    csel w23, w23, w22, lo
    umull x9, w21, w23
    udiv x9, x9, x22
    add w9, w9, #1
    and w24, w9, #~1
    add w23, w23, #1
    and w23, w23, #~1
    stp w24, w23, [x28, #H_IW]
    ucvtf s0, w24
    ucvtf s1, w23
    ucvtf s2, w21
    ucvtf s3, w22
    add x9, x28, #H_U+RU_PIC
    stp s0, s1, [x9]
    stp s2, s3, [x9, #8]
    ADR x26, pic_list
    mov w25, #0
3:  add x9, x28, #H_PICS
    ldr x0, [x9, w25, uxtw #3]      ; command buffers hold what they use
    bl _objc_release
    ldp w4, w3, [x26]
    ldr w9, [x26, #8]
    add x26, x26, #12
    mov w0, w24
    mov w1, w23
    cmp w9, #2
    csel w0, w0, w21, lo
    csel w1, w1, w22, lo
    tst w9, #1
    mov w10, #1
    csel w10, w10, wzr, ne          ; halves: once ...
    cmp w9, #3
    cinc w10, w10, eq               ; ... or twice, with all levels
    cset w2, eq
    cmp w9, #5
    cinc w10, w10, eq
    mov w11, #1
    lsl w11, w11, w10
    sub w11, w11, #1
    add w0, w0, w11
    add w1, w1, w11
    lsr w0, w0, w10
    lsr w1, w1, w10
    bl picture
    CSTR x9, "ray tracing: no memory for the pictures"
    cbz x0, Lpre_panic
    add x9, x28, #H_PICS
    str x0, [x9, w25, uxtw #3]
    add w25, w25, #1
    cmp w25, #NUM_PICS
    b.ne 3b
    ; the two passes
    ldr x0, [x28, #H_OPEN]
    bl _objc_release
    ldr x0, [x28, #H_FORWARD]
    bl _objc_release
    CLS x0, MTLRenderPassDescriptor
    MSG "new"
    str x0, [x28, #H_OPEN]
    MSG "colorAttachments"
    mov x20, x0
    mov w25, #0
4:  mov x0, x20
    mov x2, x25
    MSG "objectAtIndexedSubscript:"
    mov x26, x0
    add x9, x28, #H_PICS
    ldr x2, [x9, w25, uxtw #3]
    MSG "setTexture:"
    mov x0, x26
    mov x2, #2                      ; clear
    MSG "setLoadAction:"
    mov x0, x26
    mov x2, #1                      ; store
    MSG "setStoreAction:"
    mov w9, #100                    ; no motion of its own: STILL of rtframe.metal
    cmp w25, #PIC_MOTION
    csel w9, w9, wzr, eq
    ucvtf d0, w9
    movi d1, #0
    movi d2, #0
    movi d3, #0
    mov x0, x26
    MSG "setClearColor:"
    add w25, w25, #1
    cmp w25, #NUM_G
    b.ne 4b
    ldr x0, [x28, #H_OPEN]
    mov x1, #2
    bl depth_of
    CLS x0, MTLRenderPassDescriptor
    MSG "new"
    str x0, [x28, #H_FORWARD]
    MSG "colorAttachments"
    mov x2, #0
    MSG "objectAtIndexedSubscript:"
    mov x26, x0
    ldr x2, [x28, #H_PICS+PIC_WORLD*8]
    MSG "setTexture:"
    mov x0, x26
    mov x2, #0                      ; all of it is written
    MSG "setLoadAction:"
    mov x0, x26
    mov x2, #1
    MSG "setStoreAction:"
    ldr x0, [x28, #H_FORWARD]
    mov x1, #1                      ; load
    bl depth_of
    LEAVE
; depth_of(x0 pass descriptor, x1 load action): the depth picture for it, kept. x28 = hr
depth_of:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x20, x1
    MSG "depthAttachment"
    mov x19, x0
    ldr x2, [x28, #H_PICS+PIC_DEPTH*8]
    MSG "setTexture:"
    mov x0, x19
    mov x2, x20
    MSG "setLoadAction:"
    mov x0, x19
    mov x2, #1
    MSG "setStoreAction:"
    mov x0, x19
    movi d0, #0
    MSG "setClearDepth:"
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; moved(x0 f32[16] matrix): what it draws goes by s8, s9. Leaf
.p2align 2
moved:
    mov w9, #4
1:  ldp s0, s1, [x0]
    ldr s2, [x0, #12]
    fmadd s0, s8, s2, s0
    fmadd s1, s9, s2, s1
    stp s0, s1, [x0], #16
    subs w9, w9, #1
    b.ne 1b
    ret

; _hr_begin(x0 FP*, x1 the frame's uniforms, x2 colour attachment): the first of a frame, while _hr_on. Moves the picture by a part of a
; pixel, another in each frame: the matrix of FP until _hr_finish, and a copy of the uniforms. Those of the frame stay as they are
FN _hr_begin
    ENTER
    ADR x28, hr
    mov x19, x0
    mov x20, x1
    mov x0, x2
    bl target
    ldr w9, [x28, #H_FRAMES]
    and w10, w9, #31
    ADR x11, shifts
    ldr d0, [x11, x10, lsl #3]
    ldp s2, s3, [x28, #H_IW]
    ucvtf s2, s2
    ucvtf s3, s3
    mov s1, v0.s[1]
    fadd s0, s0, s0
    fadd s1, s1, s1
    fdiv s8, s0, s2
    fdiv s9, s1, s3
    add x9, x28, #H_U+RU_SHIFT
    stp s8, s9, [x9]
    str x19, [x28, #H_FP]
    ldp q0, q1, [x19, #FP_VIEWPROJ]
    ldp q2, q3, [x19, #FP_VIEWPROJ+32]
    add x9, x28, #H_VP
    stp q0, q1, [x9]
    stp q2, q3, [x9, #32]
    ADR x9, _gfx_submits
    ldr w9, [x9]
    and w9, w9, #3
    lsl x9, x9, #11                 ; UNIFORM_BYTES
    str x9, [x28, #H_UNIAT]
    ldr x21, [x28, #H_UNIP]
    add x21, x21, x9
    mov x0, x21
    mov x1, x20
    mov x2, #UNIFORM_BYTES
    bl _memcpy
    mov x0, x21
    bl moved
.irp m, SK_SUNVP, SK_MOONVP, SK_STARVP
    add x0, x21, #U_SKY+\m
    bl moved
.endr
    add x0, x19, #FP_VIEWPROJ
    bl moved
    LEAVE

; _hr_open(x0 command buffer) -> x0 render encoder for what is solid, instead of the frame's. While _hr_on
FN _hr_open
    ADR x9, hr
    ldr x2, [x9, #H_OPEN]
    b "_objc_msgSend$renderCommandEncoderWithDescriptor:"

; PIC p, at: one of the pictures for the encoder x24
.macro PIC p, at
    mov x0, x24
    ldr x2, [x28, #H_PICS+\p*8]
    mov x3, #\at
    MSG "setTexture:atIndex:"
.endm
; CBUF field, at: a buffer for the encoder x24
.macro CBUF at
    mov x0, x24
    mov x3, #0
    mov x4, #\at
    MSG "setBuffer:offset:atIndex:"
.endm
; BARRIER: what follows sees what the kernels before it have written. x24 = encoder of begun
.macro BARRIER
    mov x0, x24
    mov x2, #3                      ; buffers, textures
    MSG "memoryBarrierWithScope:"
.endm
; stains_seen(): H_STAINS, and RU_CLEAR: the box of clear glass as far as it is near enough to the eye to throw a shadow. x28 = hr
.p2align 2
stains_seen:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    str wzr, [x28, #H_STAINS]
    add x9, x28, #H_U
    str wzr, [x9, #RU_CLEAR+12]
    ldr q0, [x9, #RU_STAINS]
    ldr q1, [x9, #RU_STAINS+16]
    mov w10, v0.s[3]
    cbz w10, 1f
    bl light_seen
    str w0, [x28, #H_STAINS]
1:  add x9, x28, #H_U
    ldr w10, [x9, #RU_PANES+12]     ; 0 also while the kernels are being made
    cbz w10, 9f
    add x10, x28, #H_CLEAR
    ldp q0, q1, [x10]
    mov w11, v0.s[3]
    cbz w11, 9f
    ldr q2, [x9]                    ; RU_CAM
    ADR x10, clear_far
    ldr s3, [x10]
    dup v4.4s, v3.s[0]
    fsub v5.4s, v2.4s, v4.4s
    fadd v6.4s, v2.4s, v4.4s
    fmax v0.4s, v0.4s, v5.4s
    fmin v1.4s, v1.4s, v6.4s
    fcmgt v7.4s, v0.4s, v1.4s
    mov v7.s[3], wzr
    umaxv s7, v7.4s
    fmov w10, s7
    cbnz w10, 9f                    ; none so near
    fmov s4, #1.0
    mov v0.s[3], v4.s[0]
    mov v1.s[3], v3.s[0]
    str q0, [x9, #RU_CLEAR]
    str q1, [x9, #RU_CLEAR+16]
    bl light_seen
    ldr w9, [x28, #H_STAINS]
    orr w9, w9, w0
    str w9, [x28, #H_STAINS]
9:  ldp x29, x30, [sp], #16
    ret

; light_seen(v0, v1 corners of a box of glass) -> w0 1: its light can fall on something in the picture. That of lamps comes 16 blocks far at
; most, that of the sun goes on: the box, wider by 16, and the same 512 blocks farther from the sun. Not in the picture when all of that is
; on the outer side of one of its edges. x28 = hr. Leaf
.p2align 2
light_seen:
    add x9, x28, #H_U
    ldp q2, q3, [x9]                ; RU_CAM, RU_LIGHT
    fmov v16.4s, #16.0
    fsub v0.4s, v0.4s, v2.4s
    fsub v1.4s, v1.4s, v2.4s
    fsub v0.4s, v0.4s, v16.4s
    fadd v1.4s, v1.4s, v16.4s
    MOV32 w9, 0x44000000            ; 512
    dup v16.4s, w9
    fmul v3.4s, v3.4s, v16.4s
    add x9, x28, #H_VP
    ldp q4, q5, [x9]
    ldp q6, q7, [x9, #32]
    movi v17.16b, #255              ; outside on the left, below ...; on the right, above, for all corners so far
    movi v18.16b, #255
    mov w11, #0
1:  tst w11, #1
    fcsel s20, s0, s1, eq
    mov s21, v0.s[1]
    mov s22, v1.s[1]
    tst w11, #2
    fcsel s21, s21, s22, eq
    mov s22, v0.s[2]
    mov s23, v1.s[2]
    tst w11, #4
    fcsel s22, s22, s23, eq
    tbz w11, #3, 2f
    fsub s20, s20, s3
    mov s23, v3.s[1]
    fsub s21, s21, s23
    mov s23, v3.s[2]
    fsub s22, s22, s23
2:  mov v24.16b, v7.16b
    fmla v24.4s, v4.4s, v20.s[0]
    fmla v24.4s, v5.4s, v21.s[0]
    fmla v24.4s, v6.4s, v22.s[0]
    dup v25.4s, v24.s[3]
    fcmgt v26.4s, v24.4s, v25.4s    ; x > w, y > w
    fneg v25.4s, v25.4s
    fcmgt v25.4s, v25.4s, v24.4s    ; x < -w, y < -w; and w < -w: behind the eye
    and v17.16b, v17.16b, v25.16b
    and v18.16b, v18.16b, v26.16b
    add w11, w11, #1
    cmp w11, #16
    b.ne 1b
    orr v18.16b, v18.16b, v17.16b
    mov v18.s[2], wzr               ; not the depth
    umaxv s18, v18.4s
    fmov w9, s18
    cmp w9, #0
    cset w0, eq
    ret

; panes_seen(): in which part of the picture the box of all glass is: H_PANESW, and where that begins in the w of its second corner. A thread
; of rt_pane_cs is for 4 x 2 pixels. x28 = hr. Leaf
.p2align 2
panes_seen:
    str xzr, [x28, #H_PANESW]
    add x9, x28, #H_U+RU_PANES
    ldp q0, q1, [x9]
    mov w10, v0.s[3]
    cbz w10, 9f
    ldur q2, [x9, #RU_CAM-RU_PANES]
    fsub v0.4s, v0.4s, v2.4s        ; as seen from the eye
    fsub v1.4s, v1.4s, v2.4s
    add x9, x28, #H_VP
    ldp q4, q5, [x9]
    ldp q6, q7, [x9, #32]
    MOV32 w9, 0x4e6e6b28            ; 1e9
    dup v16.2s, w9
    fneg v17.2s, v16.2s
    MOV32 w9, 0x3d4ccccd            ; 0.05
    fmov s18, w9
    mov w10, #0                     ; corners before the eye
    mov w11, #0
1:  tst w11, #1
    fcsel s20, s0, s1, eq
    mov s21, v0.s[1]
    mov s22, v1.s[1]
    tst w11, #2
    fcsel s21, s21, s22, eq
    mov s22, v0.s[2]
    mov s23, v1.s[2]
    tst w11, #4
    fcsel s22, s22, s23, eq
    mov v24.16b, v7.16b
    fmla v24.4s, v4.4s, v20.s[0]
    fmla v24.4s, v5.4s, v21.s[0]
    fmla v24.4s, v6.4s, v22.s[0]
    mov s25, v24.s[3]
    fcmp s25, s18
    b.le 2f
    add w10, w10, #1
    dup v25.2s, v25.s[0]
    fdiv v24.2s, v24.2s, v25.2s
    fmin v16.2s, v16.2s, v24.2s
    fmax v17.2s, v17.2s, v24.2s
2:  add w11, w11, #1
    cmp w11, #8
    b.ne 1b
    cbz w10, 9f                     ; all behind it
    ldp w12, w13, [x28, #H_IW]
    ucvtf s20, w12
    ucvtf s21, w13
    mov w2, #0
    mov w3, #0
    cmp w10, #8
    b.ne 3f                         ; around the eye: everywhere
    fmov s22, #0.5
    fmov s23, #8.0                  ; and so many pixels more, for the shift of the frame and the neighbours
    mov s24, v16.s[1]
    mov s25, v17.s[1]
    fmul s16, s16, s22              ; from left to right 0..1, from the top down
    fadd s16, s16, s22
    fmul s17, s17, s22
    fadd s17, s17, s22
    fmsub s25, s25, s22, s22
    fmsub s24, s24, s22, s22
    fnmsub s16, s16, s20, s23
    fnmsub s25, s25, s21, s23
    fmadd s17, s17, s20, s23
    fmadd s24, s24, s21, s23
    fcvtzu w2, s16                  ; below 0: 0
    fcvtzu w3, s25
    fcvtzu w4, s17
    fcvtzu w5, s24
    cmp w4, w12
    csel w12, w4, w12, lo
    cmp w5, w13
    csel w13, w5, w13, lo
3:  lsr w2, w2, #2
    lsr w3, w3, #1
    lsr w12, w12, #2
    lsr w13, w13, #1
    subs w12, w12, w2
    b.ls 9f
    subs w13, w13, w3
    b.ls 9f
    add x9, x28, #H_PANESW
    stp w12, w13, [x9]
    add w2, w2, w3, lsl #12
    ucvtf s0, w2
    str s0, [x28, #H_U+RU_PANES+28]
9:  ret

; begun(): x24 = a compute encoder of the command buffer x19 with what all kernels ask for
.p2align 2
begun:
    ENTER
    mov x0, x19
    mov x2, #1                      ; all at once but for BARRIER
    MSG "computeCommandEncoderWithDispatchType:"
    mov x27, x0
    mov x24, x0
    add x2, x28, #H_U
    mov x3, #RU_SIZE
    mov x4, #5
    MSG "setBytes:length:atIndex:"
    ldr x2, [x28, #H_AIR]
    CBUF 6
.irp i, 0, 1, 2, 3, 4, 5            ; colour, light, normals, motion, water, depth
    PIC \i, 11+\i
.endr
    mov x0, x27
    LEAVE

; _hr_light(x0 encoder of _hr_open, x1 command buffer) -> x0 encoder for all that comes after: the light on what has been drawn is in
; its picture, and its depth. While _hr_on
FN _hr_light
    ENTER
    ADR x28, hr
    mov x19, x1
    MSG "endEncoding"
    bl panes_seen
    bl stains_seen
    bl begun
    mov x24, x0
    ldr x2, [x28, #H_FENCE]
    MSG "waitForFence:"
    mov x0, x24
    ldr x2, [x28, #H_UNI]
    ldr x3, [x28, #H_UNIAT]
    mov x4, #1
    MSG "setBuffer:offset:atIndex:"
    mov x0, x24
    ldr x2, [x28, #H_TOP]
    mov x3, #3
    MSG "setAccelerationStructure:atBufferIndex:"
    ldr x21, [x28, #H_NOW]
    ldr x2, [x21, #RG_SECS]
    CBUF 4
    ldr x2, [x21, #RG_LAMPS]
    CBUF 7
    ldr x2, [x28, #H_AIR]
    CBUF 8                          ; the same, to write
    ldr x2, [x28, #H_LAND]
    CBUF 9
    mov x0, x24
    GOT x16, _gfx_pictures
    blr x16
    TEX H_SKY, 10
    PIC PIC_LIT, 17
    PIC PIC_MIRROR, 18
    KERNEL HK_OPEN
    mov w0, #1
    mov w1, #1
    bl run
    PIC PIC_SUN, 19
    PIC PIC_NAMED, 20
    PIC PIC_PANE, 21
    KERNEL2 HK_FIRST, HK_GLASS_FIRST, H_STAINS
    ldp w0, w1, [x28, #H_IW]
    lsr w0, w0, #1
    lsr w1, w1, #1
    bl run
    BARRIER
    KERNEL2 HK_PROBE, HK_GLASS_PROBE, H_U+RU_STAINS+12
    mov x0, x24
    mov x2, #PROBE_RAYS*16
    mov x3, #0
    MSG "setThreadgroupMemoryLength:atIndex:"
    mov x0, x24
    mov x2, #32
    mov x3, #1
    MSG "setThreadgroupMemoryLength:atIndex:"
    mov w0, #PROBES*PROBE_RAYS
    MOV32 w9, PROBES1*PROBE_RAYS
    ldr s0, [x28, #H_U+RU_STEP+4]
    fcmp s0, #0.0
    csel w0, w0, w9, eq
    mov w1, #1
    mov w12, #PROBE_RAYS
    bl run_wide
    KERNEL2 HK_LIGHT, HK_GLASS_LIGHT, H_STAINS
    ldp w0, w1, [x28, #H_IW]
    bl run
    BARRIER
    KERNEL2 HK_WATER, HK_GLASS_WATER, H_U+RU_PANES+12
    ldp w0, w1, [x28, #H_IW]
    lsr w0, w0, #2
    lsr w1, w1, #1
    bl run
    ldr w9, [x28, #H_U+RU_FARON]
    cbz w9, 2f
    BARRIER                         ; into the same picture: where the near water has nothing to say
    KERNEL HK_FARW
    ldp w0, w1, [x28, #H_IW]
    lsr w0, w0, #1
    lsr w1, w1, #1
    bl run
2:  ldr w9, [x28, #H_PANESW]
    cbz w9, 1f                      ; no glass in sight
    KERNEL HK_PANE
    add x9, x28, #H_PANESW
    ldp w0, w1, [x9]
    bl run
1:
    mov x0, x24
    ldr x2, [x28, #H_FENCE]         ; the next frame builds the player's body again: not while these rays may still meet what is there
    MSG "updateFence:"
    mov x0, x24
    MSG "endEncoding"
    mov x0, x19
    ldr x2, [x28, #H_FORWARD]
    MSG "renderCommandEncoderWithDescriptor:"
    mov x24, x0
    ldr x2, [x28, #H_PICS+PIC_LIT*8]
    mov x3, #17
    MSG "setFragmentTexture:atIndex:"
    mov w9, #HP_BEGIN
    bl whole
    mov x0, x24
    LEAVE

; _hr_pass(x0 out u64[4]) -> w0, w1: as _gfx_pass, for the pass that _hr_light begins. While _hr_on, after _hr_begin
FN _hr_pass
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x28, [sp, #16]
    ADR x28, hr
    mov x19, x0
    ldr x0, [x28, #H_FORWARD]
    str x0, [x19]
    MSG "colorAttachments"
    mov x2, #0
    MSG "objectAtIndexedSubscript:"
    str x0, [x19, #8]
    ldr x0, [x28, #H_FORWARD]
    MSG "depthAttachment"
    ldr x9, [x28, #H_PICS+PIC_DEPTH*8]
    stp x0, x9, [x19, #16]
    ldp w0, w1, [x28, #H_IW]
    ldp x19, x28, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; whole(w9 HP_*): a triangle over all of the picture. x24 = encoder, x28 = hr
.p2align 2
whole:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x10, x28, #H_PIPES
    ldr x2, [x10, w9, uxtw #3]
    mov x0, x24
    MSG "setRenderPipelineState:"
    mov x0, x24
    mov x2, #3
    mov x3, #0
    mov x4, #3
    MSG "drawPrimitives:vertexStart:vertexCount:"
    ldp x29, x30, [sp], #16
    ret

; _hr_finish(x0 render encoder, x1 command buffer, x2 pass descriptor, x3 its colour attachment) -> x0 the encoder that goes on, on the
; frame's own picture: ends the world, which is brought to the full size, gets its glow and then what a screen can show. While _hr_on
FN _hr_finish
    ENTER
    ADR x28, hr
    mov x19, x1
    mov x20, x2
    MSG "endEncoding"
    ldr x9, [x28, #H_FP]
    add x10, x28, #H_VP
    ldp q0, q1, [x10]
    ldp q2, q3, [x10, #32]
    stp q0, q1, [x9, #FP_VIEWPROJ]
    stp q2, q3, [x9, #FP_VIEWPROJ+32]
    ldr w9, [x28, #H_ODD]
    eor w9, w9, #1
    str w9, [x28, #H_ODD]
    add x10, x28, #H_PICS+PIC_FULL*8
    ldr x22, [x10, x9, lsl #3]      ; this frame's
    eor w9, w9, #1
    ldr x23, [x10, x9, lsl #3]
    bl begun
    mov x24, x0
    KERNEL HK_HALO                  ; out of the last frame's glow: this one's levels are made while the screen is drawn
    PIC PIC_GLOW, 0
    PIC PIC_HALO, 2
    ldp w0, w1, [x28, #H_W]
    bl quarter
    KERNEL HK_AROUND
    PIC PIC_WORLD, 0
    PIC PIC_MEAN, 2
    PIC PIC_WIDE, 3
    ldp w0, w1, [x28, #H_IW]
    bl run
    BARRIER
    KERNEL HK_UP
    mov x0, x24
    mov x2, x23
    mov x3, #1
    MSG "setTexture:atIndex:"
    mov x0, x24
    mov x2, x22
    mov x3, #2
    MSG "setTexture:atIndex:"
    PIC PIC_MEAN, 3
    PIC PIC_WIDE, 4
    ldp w0, w1, [x28, #H_W]
    bl run
    BARRIER
    KERNEL HK_BRIGHT
    mov x0, x24
    mov x2, x22
    mov x3, #0
    MSG "setTexture:atIndex:"
    PIC PIC_GLOW, 1
    ldp w0, w1, [x28, #H_W]
    bl quarter
    mov x0, x24
    MSG "endEncoding"
    mov x0, x19
    MSG "blitCommandEncoder"
    mov x24, x0
    ldr x2, [x28, #H_PICS+PIC_GLOW*8]
    MSG "generateMipmapsForTexture:"
    mov x0, x24
    MSG "endEncoding"
    mov x0, x19
    mov x2, x20
    MSG "renderCommandEncoderWithDescriptor:"
    mov x24, x0
    mov x2, x22
    mov x3, #0
    MSG "setFragmentTexture:atIndex:"
    mov x0, x24
    ldr x2, [x28, #H_PICS+PIC_HALO*8]
    mov x3, #1
    MSG "setFragmentTexture:atIndex:"
    mov w9, #HP_FINAL
    bl whole
    mov x0, x24
    LEAVE

; _hr_sky(x0 render encoder, w1 DRAW_*) -> w0 what of it the game still draws, bit 31: without the sun. While _hr_on
FN _hr_sky
    ADR x9, hr
    ldr s0, [x9, #H_U+RU_WORLD+12]
    ldr s1, [x9, #H_U+RU_MORE+8]
    fcmp s0, #0.0
    b.ne 1f
    fcmp s1, #0.0                   ; in water: more water everywhere, and nothing of the game's own sky before it
    b.ne 1f
    mov w0, w1
    ret
1:  ENTER
    fmov s8, s1
    ADR x28, hr
    mov x24, x0
    mov w20, w1
    ldr x2, [x28, #H_PIPES + HP_SKY*8]
    MSG "setRenderPipelineState:"
    mov x0, x24
    mov x2, #3
    mov x3, #0
    mov x4, #3
    MSG "drawPrimitives:vertexStart:vertexCount:"
    ldr s0, [x28, #H_U+RU_SUN+4]    ; stars: not before the sun is well below the horizon
    MOV32 w9, 0xbdcccccd            ; -0.1
    fmov s1, w9
    fcmp s0, s1
    b.lt 2f
    and w20, w20, #~DRAW_STARS
2:  and w0, w20, #~(DRAW_DISC|DRAW_FAN)
    and w0, w0, #~DRAW_DARK
    orr w0, w0, #0x80000000
    fcmp s8, #0.0
    csel w0, w0, wzr, eq
    LEAVE

; _hr_side(x0 command buffer, x1 const FP*, x2 const SK*, x3 f64[3], w4 1 = his own side): until it is called with 0, _hr_bind and _hr_sky
; give the light as it is there, for a picture seen from x3. The other side has an air and an exposure of its own. While _hr_on
FN _hr_side
    ENTER FP_SIZE
    ADR x28, hr
    cbz x0, 5f
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov w23, w4
    mov x0, sp
    mov x2, #FP_SIZE
    bl _memcpy
    ldp d0, d1, [x22]
    ldr d2, [x22, #16]
    stp d0, d1, [sp, #FP_CAMX]
    str d2, [sp, #FP_CAMZ]
    str x21, [sp, #FP_SKY]
    ldr q0, [x21, #SK_TURN+16]      ; as _sky_frame
    str q0, [sp, #FP_SUNDIR]
    add x9, x28, #H_KEPT
    ldr x10, [x28, #H_AIR]
    ldr x11, [x28, #H_SKY]
    stp x10, x11, [x9]
    ldr x10, [x28, #H_ANCHOR]
    ldr w11, [x28, #H_ANCHOR+8]
    str x10, [x9, #16]
    ldr w12, [x28, #H_LAST]
    ldr w13, [x28, #H_FRAMES]
    str w11, [x9, #24]
    stp w12, w13, [sp, #-16]!
    add x0, x9, #32
    add x1, x28, #H_U
    mov x2, #RU_SIZE
    bl _memcpy
    cbnz w23, 3f
    add x9, x28, #H_SIDES
    ldp x9, x10, [x9]
    cbnz x10, 2f
    cbnz x9, 1f
    ldr x0, [x28, #H_DEV]
    MOV32 w2, AIR_BYTES
    mov x3, #0
    MSG "newBufferWithLength:options:"
    cbz x0, 3f                      ; no memory: his own
    str x0, [x28, #H_SIDES]
    MSG "contents"
    fmov v0.4s, #1.0
    str q0, [x0, #AIR_OPEN]         ; seen from under the open sky
1:  mov w0, #SKY_W
    mov w1, #SKY_H
    mov w2, #0
    mov w3, #3
    mov w4, #PF_HDR
    bl picture
    cbz x0, 3f
    str x0, [x28, #H_SIDES+8]
    ldr x9, [x28, #H_SIDES]
    mov x10, x0
2:  str x9, [x28, #H_AIR]
    str x10, [x28, #H_SKY]
    add x9, sp, #16                 ; places are told from here
    ldp d0, d1, [x9, #FP_CAMX]
    ldr d2, [x9, #FP_CAMZ]
    fcvtms w10, d0
    fcvtms w11, d1
    fcvtms w12, d2
    stp w10, w11, [x28, #H_ANCHOR]
    str w12, [x28, #H_ANCHOR+8]
3:  mov w9, #64                     ; not the first frames
    str w9, [x28, #H_FRAMES]
    add x0, sp, #16
    bl light
    str xzr, [x28, #H_U+RU_SHIFT]
    cbnz w23, 4f
    strh wzr, [x28, #H_U+RU_REACH]      ; the heights kept are those of his own side
    str wzr, [x28, #H_U+RU_FARON]
4:  ldp w12, w13, [sp], #16
    str w12, [x28, #H_LAST]
    str w13, [x28, #H_FRAMES]
    cbnz w23, 9f
    add x9, x28, #H_SIDES
    ldp x9, x10, [x9]
    cbz x10, 9f
    bl air
9:  LEAVE
5:  add x9, x28, #H_KEPT
    ldp x10, x11, [x9]
    str x10, [x28, #H_AIR]
    str x11, [x28, #H_SKY]
    ldr x10, [x9, #16]
    ldr w11, [x9, #24]
    str x10, [x28, #H_ANCHOR]
    str w11, [x28, #H_ANCHOR+8]
    add x0, x28, #H_U
    add x1, x9, #32
    mov x2, #RU_SIZE
    bl _memcpy
    LEAVE

; _hr_airs() -> x0 the RtAir in place, x1 that of the other side, or 0. At AIR_EXPOSED how much light the eye lets in. Leaf
FN _hr_airs
    ADR x9, hr
    ldr x0, [x9, #H_AIR]
    ldr x1, [x9, #H_SIDES]
    ret

; _hr_exchange(): he has come through a wormhole, after _dim_swap. The other side's air is his and his the other side's, so that his eyes are used to the
; light here as the picture was that he has seen of it, and what has been found out about light that comes back stays with its world. Leaf
FN _hr_exchange
    ADR x9, hr
    add x10, x9, #H_SIDES
    ldp x11, x12, [x10]
    cbz x12, 9f                         ; there was none: as after any other trip
    ldr x13, [x9, #H_AIR]
    ldr x14, [x9, #H_SKY]
    stp x13, x14, [x10]
    str x11, [x9, #H_AIR]
    str x12, [x9, #H_SKY]
    ADR x10, through
    mov w11, #1
    str w11, [x10]
9:  ret

; _hr_bind(x0 render encoder, w1): 2 after an encoder of _hr_open or _hr_light has begun: what the shaders of the world ask for. Otherwise
; a pipeline in place of the game's: 0 opaque and cutout terrain, 1 all that one can see through, 3 the surface of the water, 6 beings,
; 9 rain and snow; 10 and 11 terrain and what is translucent for _gfx_terrain;
; after _hr_finish 7 for names and hands, 8 for the outline of what glows. While _hr_on
FN _hr_bind
    ENTER
    ADR x28, hr
    mov x19, x0
    mov w20, w1
    cmp w20, #2
    b.eq 2f
    add x9, x28, #H_PIPES
    ldr x2, [x9, w20, uxtw #3]
    MSG "setRenderPipelineState:"
    cmp w20, #HP_BEING
    b.ne 9f
    mov x0, x19
    ldp x2, x3, [x28, #H_OLDQ]
    mov x4, #7
    MSG "setVertexBuffer:offset:atIndex:"
9:  LEAVE
2:
.irp k, Vertex, Fragment
    mov x0, x19
    ldr x2, [x28, #H_UNI]
    ldr x3, [x28, #H_UNIAT]
    mov x4, #1
    MSG "set\k\()Buffer:offset:atIndex:"
    mov x0, x19
    add x2, x28, #H_U
    mov x3, #RU_SIZE
    mov x4, #5
    MSG "set\k\()Bytes:length:atIndex:"
    mov x0, x19
    ldr x2, [x28, #H_AIR]
    mov x3, #0
    mov x4, #6
    MSG "set\k\()Buffer:offset:atIndex:"
.endr
    mov x0, x19
    ldr x2, [x28, #H_SKY]
    mov x3, #10
    MSG "setFragmentTexture:atIndex:"
    mov x0, x19
    ldr x2, [x28, #H_PICS+PIC_LIT*8]
    mov x3, #17
    MSG "setFragmentTexture:atIndex:"
    mov x0, x19
    ldr x2, [x28, #H_PICS+PIC_MIRROR*8]
    mov x3, #18
    MSG "setFragmentTexture:atIndex:"
    mov x0, x19
    ldr x2, [x28, #H_PICS+PIC_PANE*8]
    mov x3, #19
    MSG "setFragmentTexture:atIndex:"
    LEAVE
